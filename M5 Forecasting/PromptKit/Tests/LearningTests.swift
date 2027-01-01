import Foundation

@main
struct LearningTests {
    static func main() {
        var checks = 0, failures = 0
        func check(_ condition: Bool, _ label: String, line: Int = #line) {
            checks += 1
            if !condition {
                print("LearningTests.swift:\(line) failed: \(label)")
                failures += 1
            }
        }
        func run(_ draft: String, repeated: Bool = false) -> String {
            Rewrite(text: draft, profile: Profile.defaults[2], repeated: repeated).instant
        }
        func matches(_ text: String, _ pattern: String) -> Bool {
            text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
        }
        let debugging = #"what (?:I|you) (?:expected|tried)|what (?:actually )?happened|isolate the cause|implement the fix|debug this"#
        let screenshot = """
        scores = -cross_val_score(

        model,

        X_train,

        y_train,

        cv=cv,

        scoring="neg_root_mean_squared_error"
        )
        """
        let single = "score = evaluate(model, X_train)"
        let fenced = "```python\n\(single)\n```"
        let indented = "loss = compute_loss(\r\n\tmodel,\r\n\tfeatures\r\n)"
        let claim = "and this expects a trained model"
        let cases = [
            (screenshot, "cross_val_score", screenshot + "\n" + claim),
            (single, "evaluate", single + "\n\n" + claim),
            (fenced, "evaluate", claim + "\n\n" + fenced),
            (indented, "compute_loss", indented + "\r\n\r\n" + claim)
        ]
        for (code, name, draft) in cases {
            check(run(code).utf8.elementsEqual(code.utf8), "\(name) standalone code")
            let first = run(draft)
            for (pass, output) in [first, run(first, repeated: true)].enumerated() {
                let label = "\(name) pass \(pass + 1)"
                let parts = output.components(separatedBy: code)
                check(parts.count == 2, "\(label) preserve the entire snippet once")
                let prose = parts.joined(separator: " ")
                check(prose.filter { $0 == "?" }.count == 1 && matches(prose, name) && matches(prose, #"train|fit"#),
                      "\(label) ask about the named call's training requirement")
                check(!matches(prose, claim + "|" + debugging), "\(label) rewrite the claim without assuming failure")
                check(!matches(prose, #"\b(?:clones?|fits|trains|refits) (?:a|the|its|each)\b|the answer is"#),
                      "\(label) leave the question open")
            }
        }
        let metric = run("what does neg_root_mean_squared_error mean")
        check(matches(metric, "neg_root_mean_squared_error") && metric.contains("?") && !matches(metric, debugging),
              "A metric name is not a failure report")
        let bug = run("I get a timeout when calling fetchBatch(). Help me debug this")
        check(matches(bug, "timeout") && matches(bug, "fetchBatch") && matches(bug, #"myself|my own|I tried|my attempt|independent"#),
              "Keep the observed failure and let the learner investigate")
        let task = run("write a Python script to count words")
        check(matches(task, "Python") && matches(task, "words") && matches(task, #"help me|myself|my attempt|my own"#)
              && !matches(task, debugging + "|```"), "Guide implementation without writing the script")

        let learning = Profile.defaults[2]
        let raw = screenshot + "\n" + claim
        let query = Rewrite(text: raw, profile: learning)
        let revised = "Does `cross_val_score` expect `model` to be trained before I pass it in?"
        check(query.simple && query.instant == screenshot + "\n" + revised, "Exact screenshot on the fast route")
        let legacy = raw + "\n\nAsk what I expected, what happened and what I tried, then wait. Let me isolate the cause and implement the fix myself, without hints or solutions."
        check(run(legacy) == query.instant, "Repair the previous output")
        check(!query.message.contains("neg_root_mean_squared_error") && query.message.contains(claim), "Model gets only the prose")
        check(query.checked(revised) == query.instant, "Reattach code verbatim after generation")
        check(query.checked("My model isn't trained. How should I train it?") == nil, "No presupposed answer")
        check(query.checked("Does this crash? Ask me what I expected.") == nil, "Reject a debugging script")
        check(query.checked("Yes, it does.") == nil, "Reject a direct answer")
        check(query.checked(screenshot + "\n" + revised) == nil, "Reject a second copy of the code")
        check(query.checked("How should I fit my model?") == nil, "Do not change whether to how")
        check(run("does model need to be fitted or not\n" + single) == "Does `model` need to be fitted before I pass it to `evaluate`?\n" + single, "Ground a question in the call")
        check(run("a = encode(data)\nand this expects a sorted data structure") == "a = encode(data)\nDoes `encode` expect a sorted data structure?", "Keep an unmatched object intact")
        check(run("def score(y):\n    return mean_squared_error(y)") == "def score(y):\n    return mean_squared_error(y)", "Bare function")
        let flexible = Rewrite(text: "so is it like changing my original list or what\n\n" + fenced, profile: learning)
        check(!flexible.simple && flexible.message.contains("original list") && !flexible.message.contains(single), "Use the model for ambiguous questions")
        check(flexible.checked("Does this change my original list?") == "Does this change my original list?\n\n" + fenced, "Preserve a trailing code block")
        let metricRequest = Rewrite(text: "tell me about neg_log_loss", profile: learning)
        check(metricRequest.checked("What is a loss function?") == nil, "Protect bare technical identifiers")
        check(!Rewrite(text: raw, profile: learning, context: "I'm learning statistics.").simple, "Use one-time context")
        check(!Rewrite(text: raw, profile: learning, regenerate: true).simple, "Regeneration can request new wording")
        let special = Profile(id: "learning", name: "Learning Coder", instructions: "Keep it concise.")
        check(Profile.upgraded(special) == special && !Rewrite(text: raw, profile: special).simple, "Respect an edited profile")
        let general = Rewrite(text: raw, profile: Profile.defaults[0]).instant
        check(!general.contains("failing input"), "An error metric alone cannot trigger debugging")
        check(Rewrite(text: "my script raises ValueError", profile: Profile.defaults[0]).instant.contains("failing input"), "Real exception signal")

        print("Learning Coder: \(checks - failures)/\(checks) checks passed")
        exit(failures == 0 ? 0 : 1)
    }
}
