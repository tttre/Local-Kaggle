import Foundation

@main struct Inference {
    static func main() async throws {
        signal(SIGPIPE, SIG_IGN)
        let worker = LocalWorker(executable: URL(fileURLWithPath: ".build/PromptKit.app/Contents/MacOS/LocalModel"))
        defer { worker.stop() }
        let extra = CommandLine.arguments.contains("--extra")
        let cases = try JSONSerialization.jsonObject(with: Data(contentsOf: URL(fileURLWithPath: extra ? "Evaluation/Additional.json" : "Evaluation/Cases.json"))) as! [[String: Any]]
        var data = [[String: Any]]()
        var prompts = [String: String]()
        for row in cases {
            let req = Rewrite(text: row["input"] as! String, profile: Profile.defaults.first { $0.id == row["profile"] as! String }!, context: row["context"] as? String ?? "", refinement: row["refinement"] as? String ?? "", repeated: row["repeat"] as? Bool ?? false)
            let id = row["id"] as! String
            let begin = ProcessInfo.processInfo.systemUptime
            var first = 0.0
            var engine = req.simple ? "Instant" : "Qwen"
            var value = "", raw = ""
            if req.simple { value = req.instant }
            else {
                raw = try await worker.generate(req.chat) { _ in
                    if first == 0 { first = ProcessInfo.processInfo.systemUptime - begin }
                }
                if let checked = req.checked(raw) { value = checked }
                else { value = req.instant; engine = "Rejected" }
            }
            let duration = ProcessInfo.processInfo.systemUptime - begin
            let timing: [String: Any] = ["id": id, "engine": engine, "first_ms": (first == 0 ? duration : first)*1000, "total_ms": duration*1000, "prompt": value]
            prompts[id] = value
            data.append(timing)
            print(id, engine, duration, value, engine == "Rejected" ? raw : ""); fflush(stdout)
            try JSONSerialization.data(withJSONObject: prompts, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: extra ? ".build/more.json" : ".build/rewrites.json"), options: .atomic)
            try JSONSerialization.data(withJSONObject: data, options: [.prettyPrinted, .sortedKeys]).write(to: URL(fileURLWithPath: extra ? "Evaluation/AdditionalResults.json" : "Evaluation/Inference.json"), options: .atomic)
        }
    }
}
