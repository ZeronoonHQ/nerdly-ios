//
//  AppsAPI.swift
//  Nerdly
//
//  One place for the backend config and the calls to our server.
//
//  Data: a Supabase project (schema "nerdly"; self-hosted in production). The anon key is public by design; row-level
//  security keeps each user to their own rows.
//  AI + helpers: apps-api, a small server that holds the Claude / ElevenLabs keys so the app ships none. It takes the OpenAI-style
//  chat request the app always sent (POST /v1/chat/completions) and answers with Claude, plus the /nerdly/... routes
//  (transcribe, OCR, PDF, YouTube, speech, delete account). Every call carries the signed-in user's access token.
//

import Foundation
import Supabase

/// Backend + SDK config, read from Info.plist. Info.plist gets the values from build settings defined in
/// Secrets.xcconfig (gitignored; copy Secrets.example.xcconfig), included by Config.xcconfig.
enum AppConfig {
    static let supabaseURL = url("SUPABASE_URL")
    static let supabaseAnonKey = string("SUPABASE_ANON_KEY")
    static let databaseSchema = "nerdly"
    static let appsAPIURL = url("APPS_API_URL")
    static let revenueCatAPIKey = string("REVENUECAT_API_KEY")
    static let superwallAPIKey = string("SUPERWALL_API_KEY")
    static let vapiPublicKey = string("VAPI_PUBLIC_KEY", required: false)
    static let vapiAssistantID = string("VAPI_ASSISTANT_ID", required: false)
    static let privacyPolicyURL = url("PRIVACY_POLICY_URL")
    static let termsURL = url("TERMS_URL")

    private static func string(_ key: String, required: Bool = true) -> String {
        let value = (Bundle.main.object(forInfoDictionaryKey: key) as? String)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if required && value.isEmpty {
            fatalError("\(key) is not set. Copy Secrets.example.xcconfig to Secrets.xcconfig and fill it in.")
        }
        return value
    }

    private static func url(_ key: String) -> URL {
        guard let url = URL(string: string(key)) else {
            fatalError("\(key) is not a valid URL. Check Secrets.xcconfig (write https:/$()/host, see the example).")
        }
        return url
    }
}

enum AppsAPIError: LocalizedError {
    case notSignedIn
    case server(String)

    var errorDescription: String? {
        switch self {
        case .notSignedIn: return "Please sign in again."
        case .server(let message): return message
        }
    }
}

enum AppsAPI {
    /// A POST request to apps-api carrying the current user's access token (refreshed first if it has expired).
    static func request(_ path: String, timeout: TimeInterval = 180) async throws -> URLRequest {
        let session: Session
        do {
            session = try await supabase.auth.session
        } catch {
            throw AppsAPIError.notSignedIn
        }
        var request = URLRequest(url: AppConfig.appsAPIURL.appendingPathComponent(path))
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("Bearer \(session.accessToken)", forHTTPHeaderField: "Authorization")
        return request
    }

    /// Sends the request; returns the body of a 2xx reply, or throws with the server's message.
    static func send(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(status) else {
            throw AppsAPIError.server(errorMessage(from: data) ?? "Something went wrong (\(status)). Please try again.")
        }
        return data
    }

    /// The message in an error reply: {"error": "..."} or {"error": {"message": "..."}}.
    static func errorMessage(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        if let message = json["error"] as? String { return message }
        if let error = json["error"] as? [String: Any], let message = error["message"] as? String { return message }
        return nil
    }

    /// POST a JSON body to a /nerdly/... route.
    static func postJSON(_ path: String, _ body: [String: Any], timeout: TimeInterval = 180) async throws -> Data {
        var request = try await request(path, timeout: timeout)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        return try await send(request)
    }

    /// POST one file as multipart/form-data to a /nerdly/... route.
    static func upload(_ path: String, field: String, filename: String, mimeType: String, data fileData: Data, timeout: TimeInterval = 300) async throws -> Data {
        var request = try await request(path, timeout: timeout)
        let boundary = "Boundary-\(UUID().uuidString)"
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        var body = Data()
        body.append("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(field)\"; filename=\"\(filename)\"\r\nContent-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
        body.append(fileData)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body
        return try await send(request)
    }

    // MARK: - Chat (OpenAI-shaped request, answered by Claude)

    /// The chat reply as the OpenAI-shaped dictionary the screens already parse; [:] on failure (as before).
    /// `json: true` cleans the reply text down to the JSON value in it (Claude may wrap JSON in ``` fences).
    static func chat(_ body: [String: Any], json: Bool = false) async -> [String: Any] {
        do {
            return try await chatResponse(body, json: json)
        } catch {
            print("AI request error: \(error.localizedDescription)")
            return [:]
        }
    }

    /// The reply text, throwing with a readable message on failure.
    static func chatContent(_ body: [String: Any], json: Bool = false) async throws -> String {
        let response = try await chatResponse(body, json: json)
        guard let choices = response["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw AppsAPIError.server("No reply from the AI. Please try again.")
        }
        return content
    }

    private static func chatResponse(_ body: [String: Any], json: Bool) async throws -> [String: Any] {
        var request = try await request("v1/chat/completions")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let data = try await send(request)
        guard var response = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AppsAPIError.server("Unreadable reply from the AI.")
        }
        if json, var choices = response["choices"] as? [[String: Any]], var message = choices.first?["message"] as? [String: Any],
           let content = message["content"] as? String {
            message["content"] = jsonText(content)
            choices[0]["message"] = message
            response["choices"] = choices
        }
        return response
    }

    /// The JSON object or array inside a model reply: strips ``` fences and any prose around the JSON.
    static func jsonText(_ reply: String) -> String {
        var text = reply.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNewline = text.firstIndex(of: "\n") { text = String(text[text.index(after: firstNewline)...]) }
            if text.hasSuffix("```") { text = String(text.dropLast(3)) }
            text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if isJSON(text) { return text }
        // fall back to the outermost {...} or [...] span
        for (open, close) in [("{", "}"), ("[", "]")] {
            if let start = text.firstIndex(of: Character(open)), let end = text.lastIndex(of: Character(close)), start < end {
                let candidate = String(text[start...end])
                if isJSON(candidate) { return candidate }
            }
        }
        return text
    }

    private static func isJSON(_ text: String) -> Bool {
        guard let data = text.data(using: .utf8) else { return false }
        return (try? JSONSerialization.jsonObject(with: data)) != nil
    }
}
