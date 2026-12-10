import Foundation

enum ClasseVivaAPIError: LocalizedError {
    case invalidURL
    case invalidCredentials
    case multipleProfilesNotSupported([LoginChoice])
    case unauthorized
    case serverError(Int, String)
    case decodingError(Error)
    case networkError(Error)

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "URL API non valido."
        case .invalidCredentials:
            return "Credenziali non valide. Controlla nome utente e password."
        case .multipleProfilesNotSupported:
            return "Account multi-profilo rilevato. Seleziona uno studente."
        case .unauthorized:
            return "Sessione scaduta o non autorizzata."
        case .serverError(let code, let message):
            return "Errore server ClasseViva (\(code)): \(message)"
        case .decodingError(let error):
            return "Errore lettura risposta ClasseViva: \(error.localizedDescription)"
        case .networkError(let error):
            return "Errore di rete: \(error.localizedDescription)"
        }
    }
}

final class ClasseVivaAPI {
    static let shared = ClasseVivaAPI()

    private let baseURL = "https://web.spaggiari.eu/rest/v1"
    private let devApiKey = "Tg1NWEwNGIgIC0K"
    private let userAgent = "CVVS/std/4.1.7 Android/10"
    private let session: URLSession

    private init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 30
        config.httpAdditionalHeaders = [
            "User-Agent": userAgent,
            "Z-Dev-ApiKey": devApiKey,
            "Accept": "application/json"
        ]
        self.session = URLSession(configuration: config)
    }

    func login(uid: String, password: String, ident: String? = nil) async throws -> StudentSession {
        guard let url = URL(string: "\(baseURL)/auth/login") else {
            throw ClasseVivaAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        applyCommonHeaders(to: &request)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let payload = LoginRequest(ident: ident, pass: password, uid: uid)
        request.httpBody = try JSONEncoder().encode(payload)

        let (data, httpResponse) = try await perform(request)

        if httpResponse.statusCode == 401 || httpResponse.statusCode == 422 {
            throw ClasseVivaAPIError.invalidCredentials
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw ClasseVivaAPIError.serverError(httpResponse.statusCode, body)
        }

        let loginResponse: LoginResponse
        do {
            loginResponse = try JSONDecoder().decode(LoginResponse.self, from: data)
        } catch {
            throw ClasseVivaAPIError.decodingError(error)
        }

        if let choices = loginResponse.choices, !choices.isEmpty, loginResponse.token == nil {
            if let first = choices.first {
                return try await login(uid: uid, password: password, ident: first.ident)
            }
            throw ClasseVivaAPIError.multipleProfilesNotSupported(choices)
        }

        guard let token = loginResponse.token, let resolvedIdent = loginResponse.ident else {
            throw ClasseVivaAPIError.invalidCredentials
        }

        let studentId = resolvedIdent.filter(\.isNumber)
        let firstName = (loginResponse.firstName ?? "").localizedCapitalized
        let lastName = (loginResponse.lastName ?? "").localizedCapitalized
        let fullName = [firstName, lastName]
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        let expireDate = loginResponse.expire.flatMap { ClasseVivaDateParser.parse($0) }

        return StudentSession(
            uid: uid,
            ident: resolvedIdent,
            studentId: studentId.isEmpty ? resolvedIdent : studentId,
            fullName: fullName.isEmpty ? uid : fullName,
            token: token,
            tokenExpireDate: expireDate
        )
    }

    func fetchAgenda(
        session studentSession: StudentSession,
        from startDate: Date,
        to endDate: Date
    ) async throws -> [AgendaItem] {
        let startStr = ClasseVivaDateParser.apiDayString(from: startDate)
        let endStr = ClasseVivaDateParser.apiDayString(from: endDate)

        let v1Items = try await fetchAgendaEndpoint(
            path: "students/\(studentSession.studentId)/agenda/all/\(startStr)/\(endStr)",
            token: studentSession.token
        )
        if !v1Items.isEmpty {
            return v1Items
        }

        if let v2Items = try? await fetchAgendaEndpoint(
            path: "students/\(studentSession.studentId)/agendav2/all/\(startStr)/\(endStr)",
            token: studentSession.token
        ) {
            return v2Items
        }

        return v1Items
    }

    private func fetchAgendaEndpoint(path: String, token: String) async throws -> [AgendaItem] {
        guard let url = URL(string: "\(baseURL)/\(path)") else {
            throw ClasseVivaAPIError.invalidURL
        }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        applyCommonHeaders(to: &request)
        request.setValue(token, forHTTPHeaderField: "Z-Auth-Token")

        let (data, httpResponse) = try await perform(request)

        if httpResponse.statusCode == 401 || httpResponse.statusCode == 422 {
            throw ClasseVivaAPIError.unauthorized
        }

        guard (200...299).contains(httpResponse.statusCode) else {
            let body = String(data: data, encoding: .utf8) ?? ""
            throw ClasseVivaAPIError.serverError(httpResponse.statusCode, body)
        }

        do {
            let decoded = try JSONDecoder().decode(AgendaResponse.self, from: data)
            return decoded.agenda
        } catch {
            throw ClasseVivaAPIError.decodingError(error)
        }
    }

    private func applyCommonHeaders(to request: inout URLRequest) {
        request.setValue(devApiKey, forHTTPHeaderField: "Z-Dev-ApiKey")
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
    }

    private func perform(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        do {
            let (data, response) = try await session.data(for: request)
            guard let httpResponse = response as? HTTPURLResponse else {
                throw ClasseVivaAPIError.serverError(-1, "Risposta HTTP non valida")
            }
            return (data, httpResponse)
        } catch let error as ClasseVivaAPIError {
            throw error
        } catch {
            throw ClasseVivaAPIError.networkError(error)
        }
    }
}
