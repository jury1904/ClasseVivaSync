import XCTest
@testable import ClasseVivaSync

final class ClasseVivaSyncTests: XCTestCase {
    func testAgendaDecodingAndFormatting() throws {
        let json = """
        {
          "agenda": [
            {
              "evtId": 987654,
              "evtCode": "AGHW",
              "evtDatetimeBegin": "2026-12-10T09:00:00+01:00",
              "evtDatetimeEnd": "2026-12-10T10:00:00+01:00",
              "isFullDay": false,
              "notes": "Esercizi p. 45 n. 3, 4, 5",
              "authorName": "ROSSI MARIO",
              "classDesc": "3A",
              "subjectId": 101,
              "subjectDesc": "MATEMATICA",
              "homeworkId": 4455
            }
          ]
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(AgendaResponse.self, from: json)
        XCTAssertEqual(response.agenda.count, 1)

        let item = try XCTUnwrap(response.agenda.first)
        XCTAssertTrue(item.isHomework)
        XCTAssertEqual(item.formattedSubject, "Matematica")
        XCTAssertEqual(item.formattedTeacher, "Rossi Mario")
        XCTAssertEqual(item.cleanedNotes, "Esercizi p. 45 n. 3, 4, 5")
        XCTAssertNotNil(item.beginDate)
        XCTAssertNotNil(item.endDate)
    }

    func testLocalDateTimeParsingWithoutOffset() {
        let parsed = ClasseVivaDateParser.parse("2026-12-10T08:30:00")
        XCTAssertNotNil(parsed)
        XCTAssertNotNil(ClasseVivaDateParser.parse("2026-12-10"))
    }

    func testAgendaV2FlexibleDecoding() throws {
        let json = """
        {
          "agenda": [
            {
              "evtId": "12345678",
              "evtCode": "AGNT",
              "evtDate": "2026-12-11",
              "isAllDay": 1,
              "authorName": "BIANCHI ANNA",
              "notes": "Studiare capitolo 4",
              "subjectId": "12",
              "subjectDesc": "FISICA",
              "type": "Compito"
            }
          ]
        }
        """.data(using: .utf8)!

        let response = try JSONDecoder().decode(AgendaResponse.self, from: json)
        let item = try XCTUnwrap(response.agenda.first)
        XCTAssertEqual(item.evtId, 12345678)
        XCTAssertEqual(item.subjectId, 12)
        XCTAssertTrue(item.isFullDay)
        XCTAssertTrue(item.isHomework)
        XCTAssertNotNil(item.beginDate)
    }

    func testLoginResponseDecoding() throws {
        let json = """
        {
          "ident": "S1234567X",
          "firstName": "LUCA",
          "lastName": "BIANCHI",
          "token": "abc123token",
          "release": "2026-12-09T18:00:00+01:00",
          "expire": "2026-12-09T21:00:00+01:00"
        }
        """.data(using: .utf8)!

        let login = try JSONDecoder().decode(LoginResponse.self, from: json)
        XCTAssertEqual(login.ident, "S1234567X")
        XCTAssertEqual(login.token, "abc123token")
        XCTAssertEqual(login.ident?.filter(\.isNumber), "1234567")
    }
}
