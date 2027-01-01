import Foundation
import Security

/// Optional, explicitly authorized hosted inference. There is no automatic network fallback.
enum Cloud {
    // The default macOS Keychain query excludes synchronizable items. This also works
    // for a locally signed build without a provisioned Keychain access group.
    private static var item: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "local.promptkit.openai",
         kSecAttrAccount as String: "OpenAI API key"]
    }

    static var hasKey: Bool {
        // Existence only. Never retrieve the password when displaying settings.
        SecItemCopyMatching(item as CFDictionary, nil) == errSecSuccess
    }

    static func saveKey(_ value: String) throws {
        let key = try validatedKey(value)
        let data = [kSecValueData as String: Data(key.utf8)]
        var status = SecItemUpdate(item as CFDictionary, data as CFDictionary)
        if status == errSecItemNotFound {
            var entry = item
            entry[kSecValueData as String] = Data(key.utf8)
            entry[kSecAttrLabel as String] = "PromptKit OpenAI API key"
            status = SecItemAdd(entry as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw RewriteError("Keychain could not save the API key.") }
    }

    static func removeKey() throws {
        let status = SecItemDelete(item as CFDictionary)
        guard status == errSecSuccess || status == errSecItemNotFound else {
            throw RewriteError("Keychain could not remove the API key.")
        }
    }

    private static func readKey() throws -> String {
        var query = item
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data,
              let key = String(data: data, encoding: .utf8) else {
            throw RewriteError("Check the OpenAI API key in settings and allow Keychain access.")
        }
        return try validatedKey(key)
    }

    static func validatedKey(_ value: String) throws -> String {
        let key = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty, key.utf8.allSatisfy({ (33...126).contains($0) }) else {
            throw RewriteError("Enter an API key without spaces or control characters.")
        }
        return key
    }

    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse,
                        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    static func makeRequest(_ rewrite: Rewrite) throws -> URLRequest {
        let body: [String: Any] = [
            "model": "gpt-5.4-mini", "instructions": rewrite.directive, "input": rewrite.message,
            "reasoning": ["effort": "none"], "max_output_tokens": 4096,
            "stream": true, "store": false, "tools": [String](), "tool_choice": "none"
        ]
        var request = URLRequest(url: URL(string: "https://api.openai.com/v1/responses")!)
        request.httpMethod = "POST"
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        return request
    }

    static func generate(_ request: Rewrite, authorized: Bool,
                         progress: @escaping (Int) -> Void) async throws -> String {
        guard authorized else { throw RewriteError("Enable external processing before using OpenAI.") }
        try Task.checkCancellation()
        var post = try makeRequest(request)
        post.setValue("Bearer " + (try readKey()), forHTTPHeaderField: "Authorization")
        try Task.checkCancellation()

        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.timeoutIntervalForRequest = 20
        config.timeoutIntervalForResource = 60
        let session = URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        let (bytes, response) = try await session.bytes(for: post)
        guard let http = response as? HTTPURLResponse,
              http.url == post.url, http.statusCode == 200, http.mimeType == "text/event-stream" else {
            switch (response as? HTTPURLResponse)?.statusCode {
            case 401, 403: throw RewriteError("Check the API key and access to GPT-5.4 mini.")
            case 429: throw RewriteError("OpenAI rate limit reached. Check API billing and usage limits.")
            default: throw RewriteError("OpenAI could not start a rewrite. Try again or select an offline engine.")
            }
        }
        var stream = Stream()
        for try await line in bytes.lines {
            try Task.checkCancellation()
            if let result = try stream.receive(line, progress: progress) { return result }
        }
        throw RewriteError("The OpenAI stream ended before completion.")
    }

    /// Only a count reaches the UI while generating. Reject partial messages, refusals,
    /// tool calls and contradictory final output. Never echo remote errors or prompt text.
    struct Stream {
        private var text = ""
        private var count = 0
        private var done = false
        private let invalid = RewriteError("OpenAI did not return a complete text rewrite.")

        mutating func receive(_ line: String, progress: (Int) -> Void) throws -> String? {
            guard line.hasPrefix("data:") else { return nil } // SSE comments and event names
            guard line.utf8.count <= 2 * 1024 * 1024,
                  let event = try? JSONSerialization.jsonObject(with: Data(line.dropFirst(5).utf8)) as? [String: Any],
                  let type = event["type"] as? String else { throw invalid }
            switch type {
            case "response.created", "response.queued", "response.in_progress",
                 "response.output_item.added", "response.output_item.done",
                 "response.content_part.added", "response.content_part.done":
                break
            case "response.output_text.delta":
                guard !done, let delta = event["delta"] as? String,
                      text.utf8.count + delta.utf8.count <= 512 * 1024 else { throw invalid }
                if !delta.isEmpty {
                    text += delta
                    count += 1
                    progress(count)
                }
            case "response.output_text.done":
                guard !done, let output = event["text"] as? String,
                      text.utf8.elementsEqual(output.utf8) else { throw invalid }
                done = true
            case "response.completed":
                guard let response = event["response"] as? [String: Any],
                      response["status"] as? String == "completed",
                      response["error"] == nil || response["error"] is NSNull,
                      response["incomplete_details"] == nil || response["incomplete_details"] is NSNull,
                      let items = response["output"] as? [[String: Any]] else { throw invalid }
                let visible = items.filter { $0["type"] as? String != "reasoning" }
                guard visible.count == 1, let message = visible.first,
                      message["type"] as? String == "message", message["role"] as? String == "assistant",
                      message["status"] as? String == "completed",
                      let parts = message["content"] as? [[String: Any]], parts.count == 1,
                      parts[0]["type"] as? String == "output_text", let final = parts[0]["text"] as? String,
                      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                      text.utf8.elementsEqual(final.utf8) else { throw invalid }
                return final
            default:
                throw invalid
            }
            return nil
        }
    }
}
