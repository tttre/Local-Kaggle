import Foundation

@main struct LearningBenchmark {
  static func main() async throws {
    signal(SIGPIPE, SIG_IGN)
    let exe = URL(fileURLWithPath: ".build/PromptKit.app/Contents/MacOS/LocalModel")
    let worker = LocalWorker(executable: exe)
    defer { worker.stop() }
    let profile = Profile.defaults[2]
    let code = """
    scores = -cross_val_score(

    model,

    X_train,

    y_train,

    cv=cv,

    scoring="neg_root_mean_squared_error"
    )
    """
    let question = "and this expects a trained model"
    let input = code + "\n" + question
    let examples = [
        input,code.replacingOccurrences(of:"\n\n",with:"\n")+"\n"+question,
        "is this going to change my original list or not",
        "what is the difference between fit and transform",
        "help me debug this function without giving me a solution\n\n```python\nfor i in range(len(xs)):\n    print(xs[i + 1])\n```",
        "```python\n"+code+"\n```\n" + question,
        "i want to learn how to implement a linked list in rust",
        "mse = mean_squared_error(y_test, pred)\nso lower is better?",
        "model.fit(X,y)\ndoes it expect labels as ints here",
        "how do I write this for loop in Python if I don't know where to start",
        "i keep getting stuck implementing binary search in Rust",
        "teach me to implement gradient descent from scratch in NumPy",
        "how does cross_val_score work",
        "my function returns None when the input is empty instead of []",
        "why does this even need to be a dataframe instead of a list",
        "what does neg_root_mean_squared_error mean",
        "df.sort_values(\"age\")\nso it like changes my df then?",
        "does model need to be fitted or not\n"+code,
        "I get a timeout when calling fetchBatch(). Help me debug this",
        "Help me debug this without giving me the fix.\n\n```python\nfor i in range(len(xs)):\n    print(xs[i + 1])\n```",
    ]
    var durations = [Double]()
    for example in examples {
       let req = Rewrite(text: example, profile: profile)
       let begin = ProcessInfo.processInfo.systemUptime
       let d = CodingDraft(example)
       let simple = req.simple
       let r = simple ? "" : try await worker.generate(req.chat) { _ in }
       let checked = simple ? nil : req.checked(r)
       let out = checked ?? req.instant
       let elapsed = ProcessInfo.processInfo.systemUptime - begin
       durations.append(elapsed)
       let result = CodingDraft(out)
       let protected = d.replacingProse(result.prose).utf8.elementsEqual(out.utf8)
       let route = simple ? "Instant" : (checked == nil ? "Fallback" : "Qwen")
       print(String(format: "%.3f", elapsed), route, d.prose, "=>", result.prose)
       precondition(protected)
       fflush(stdout)
    }
    durations.sort()
    let mid = durations.count / 2
    let p95 = Int(ceil(0.95 * Double(durations.count))) - 1
    print("Seconds, median", (durations[(durations.count-1)/2] + durations[mid])/2, "p95", durations[p95])
    var times = [Double]()
    for _ in 0..<100 {
       let t = ProcessInfo.processInfo.systemUptime
       let req = Rewrite(text: input, profile: profile)
       precondition(req.simple)
       let result = req.instant
       times.append(1000*(ProcessInfo.processInfo.systemUptime - t))
       precondition(result.hasPrefix(code) && result.hasSuffix("before I pass it in?"))
    }
    times.sort()
    print("100 repeats ms median", (times[49]+times[50])/2, "p95",times[94])
  }
}
