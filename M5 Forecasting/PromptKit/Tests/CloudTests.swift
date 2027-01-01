import Foundation

/// No credentials, Keychain calls or network requests. Fixtures exercise the same
/// request builder and stream parser used by the client.
@main
struct CloudTests {
    static func main() async throws {
        var checks = 0
        func check(_ condition: Bool, _ message: String, line: Int = #line) {
            checks += 1
            if !condition { fatalError("CloudTests.swift:\(line) \(message)") }
        }

        let rewrite = Rewrite(text: "Explain this code\n`x = 1`", profile: Profile.defaults[0],
                              context: "Beginner", refinement: "More concise", repeated: true)
        do {
            _ = try await Cloud.generate(rewrite, authorized: false) { _ in fatalError("Unexpected progress") }
            fatalError("Missing consent was accepted")
        } catch {
            check(error.localizedDescription.contains("external processing"), "Consent must precede key access")
        }
        for invalid in ["", "\n ", "two words", "x\r\nX-Header: value", "nonascii🔥", "null\0byte"] {
            check((try? Cloud.validatedKey(invalid)) == nil, "Invalid header content")
        }

        let post = try Cloud.makeRequest(rewrite)
        check(post.url?.absoluteString == "https://api.openai.com/v1/responses", "Fixed endpoint")
        check(post.httpMethod == "POST", "Use POST")
        check(post.value(forHTTPHeaderField: "Accept") == "text/event-stream", "Use SSE")
        check(post.value(forHTTPHeaderField: "Content-Type") == "application/json", "JSON request")
        check(post.value(forHTTPHeaderField: "Authorization") == nil, "Builder must be independent of credentials")
        let body = try JSONSerialization.jsonObject(with: post.httpBody!) as! [String: Any]
        check(body["input"] as? String == rewrite.message, "Draft, context and direction")
        check(body["instructions"] as? String == rewrite.directive, "Editing directive")
        check(body["model"] as? String == "gpt-5.4-mini", "Model")
        check((body["reasoning"] as? [String: String])?["effort"] == "none", "Reasoning effort")
        check(body["max_output_tokens"] as? Int == 4096, "Output cap")
        check(body["store"] as? Bool == false && body["stream"] as? Bool == true, "Storage and streaming")
        check((body["tools"] as? [Any])?.isEmpty == true && body["tool_choice"] as? String == "none", "No tools")
        check(body.count == 9, "No unrelated fields")

        let start = #"data: {"type":"response.output_text.delta","delta":"Explain "}"#
        let end = #"data: {"type":"response.output_text.delta","delta":"Ω.\nKeep `x`."}"#
        let done = #"data: {"type":"response.output_text.done","text":"Explain Ω.\nKeep `x`."}"#
        let completed = #"data: {"type":"response.completed","response":{"status":"completed","error":null,"incomplete_details":null,"output":[{"type":"message","status":"completed","role":"assistant","content":[{"type":"output_text","text":"Explain Ω.\nKeep `x`."}]}]}}"#
        var stream = Cloud.Stream()
        var progress: [Int] = []
        for line in [": comment", "", "event: response.created", #"data: {"type":"response.created"}"#, start, end, done] {
            check(try stream.receive(line) { progress.append($0) } == nil, "No partial output")
        }
        let answer = try stream.receive(completed) { progress.append($0) }
        check(answer == "Explain Ω.\nKeep `x`.", "Completed output preserves exact text")
        check(progress == [1, 2], "Count only nonempty deltas")

        func rejects(_ lines: [String]) -> Bool {
            var stream = Cloud.Stream()
            do {
                for line in lines {
                    if try stream.receive(line, progress: { _ in }) != nil { return false }
                }
                return false
            } catch {
                return !error.localizedDescription.contains("never echo")
            }
        }
        for missing in ["data: [DONE]", "data: broken", "data: []", #"data: {"response":{}}"#,
                        #"data: {"type":"error","message":"never echo"}"#,
                        #"data: {"type":"response.failed"}"#,
                        #"data: {"type":"response.incomplete"}"#,
                        #"data: {"type":"response.refusal.delta","delta":"never echo"}"#,
                        #"data: {"type":"response.function_call_arguments.delta"}"#,
                        #"data: {"type":"response.completed","response":{"status":"completed","output":[]}}"#] {
            check(rejects([start, missing]), "Invalid or incomplete event")
        }
        for (source, replacement) in [
            ("Ω", "X"), ("assistant", "user"), ("output_text", "refusal"), ("message", "function_call"),
            (#""status":"completed""#, #""status":"in_progress""#),
            (#""error":null"#, #""error":{"message":"never echo"}"#),
            (#""incomplete_details":null"#, #""incomplete_details":{"reason":"max_output_tokens"}"#),
            (#""output":["#, #""output":[{"type":"tool_call"},"#)
        ] {
            let malformed = completed.replacingOccurrences(of: source, with: replacement)
            check(rejects([start, end, malformed]), "Reject inconsistent final response")
        }
        check(rejects([completed]), "A completion cannot stand in for the stream")
        check(rejects([start, done]), "Mismatched done text")
        check(rejects([start, end, done, start]), "No further deltas after done")
        check(rejects(["data: " + String(repeating: "a", count: 2 * 1024 * 1024)]), "Oversized event")
        print("Cloud client: \(checks) offline checks passed")
    }
}
