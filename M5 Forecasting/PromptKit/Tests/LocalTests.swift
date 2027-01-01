import Foundation

@main
struct LocalTests {
    static func main() throws {
        var checks = 0
        var failures = 0
        let profiles = Dictionary(uniqueKeysWithValues: Profile.defaults.map { ($0.id, $0) })

        func check(_ condition: @autoclosure () -> Bool, _ message: String, line: Int = #line) {
            checks += 1
            if !condition() {
                print("LocalTests.swift:\(line) failed: \(message)")
                failures += 1
            }
        }
        func run(_ input: String, _ id: String = "general", context: String = "",
                 edit: String = "", repeated: Bool = false) -> String {
            LocalEngine.rewrite(input, profile: profiles[id]!, context: context, refinement: edit, repeated: repeated)
        }

        check(profiles.count == 8 && profiles.values.allSatisfy(LocalEngine.recognizes), "Built-in profiles")
        let exported = try JSONEncoder().encode(Profile.defaults)
        let decoded = try JSONDecoder().decode([Profile].self, from: exported)
        check(decoded == Profile.defaults, "Profiles round-trip")

        // Short requests stay short. Existing constraints and exact notation survive.
        check(run("  \n\t") == "  \n\t", "No content")
        check(run("What is 5 + 3?") == "What is 5 + 3?", "No answer")
        check(run("could you please write a haiku about rain?") == "Write a haiku about rain.", "Direct request")
        check(run("I was hoping you could please translate this to German", "minimal") == "Translate this to German.", "Minimal")
        check(run("what is an API") == "What is an API?", "No code guidance for a definition")
        check(run("what is a bug?") == "What is a bug?", "Distinguish a definition from debugging")
        check(run("pls can u explain the constraints") == "Explain the constraints.", "Informal drafting")
        check(run("whats the difference") == "What's the difference?", "Contraction")
        check(run("i dont know how to start") == "I don't know how to start.", "Opening grammar")
        check(run("How do I solve this in one sentence?", "production") == "How do I solve this in one sentence?", "Scope")
        check(run("please explain the story to me") == "Explain the story.", "Preserve articles")
        check(run("translate").contains("[target language]"), "Missing critical details")
        check(!run("summarize", context: "A supplied report.").contains("["), "Supplied source")
        check(run("  please edit this\t\r\n") == "  Edit this.\t\r\n", "Selection boundary")
        check(run("¿Cuál es la capital de Perú?", "minimal") == "¿Cuál es la capital de Perú?", "Other language")
        check(run("🌒  一, ٻ \n \t", "minimal") == "🌒  一, ٻ \n \t", "Unicode")

        let block = "```swift\nlet q = \"Please explain  x  to me\"\n\tprint(q)\n```"
        let draft = "debug this function\n\n" + block
        let rewritten = run(draft, "production")
        check(rewritten.contains(block), "Code must stay exact")
        check(rewritten.contains("root cause") && rewritten.contains("regression test"), "Diagnosis and verification")
        check(rewritten.contains("evidence") && rewritten.contains("logs") && rewritten.contains("then stop"), "Avoid guessing causes")
        check(run("list(map(int, xs))") == "list(map(int, xs))", "Built-in function")
        check(run("```\nfix this error in Python\n```") == "```\nfix this error in Python\n```", "No instructions from quoted code")
        let partial = "```js\nconsole.log(5)"
        check(run("Write Python code\n" + partial, "production").hasSuffix(partial), "Unclosed fence")
        check(run("Build a Swift app", "production", context: partial).hasSuffix(partial), "Unclosed contextual fence")
        check(run("Build a Swift app", "production", context: "~~~~\n~~~\ntext").hasSuffix("~~~\ntext"), "Nested fences")
        let detail = "## Notes\r\n* Keep **this** \t\r\n> $a^2 + b^2$\r\n\r\n" + block
        check(run(detail, "minimal") == detail, "Markdown, tabs and line endings")
        check(run("write a Python script, code only", "production") == "Write a Python script, code only.", "Output constraint")
        check(run("please review the current release guidelines").contains("primary source"), "Fresh facts")
        check(run("my code fails on an empty input").contains("failing input"), "Debugging")
        check(run("write a database query").contains("edge cases"), "Implementation")

        let transition = run("Explain this proof to me. I don't understand how they got from the second line to the third.", "theory")
        check(transition.hasPrefix("Help me understand the transition from the second line to the third in this proof."), "Learning intent")
        check(transition.contains("prerequisite") && transition.contains("independently"), "Proof pedagogy")
        check(transition.contains("Wait for my answer") && transition.contains("without naming techniques"), "First-turn learning boundary")
        let derivation = run("Help me understand the derivation. I cannot see how we get from step 11 to step 12.", "theory")
        check(derivation.contains("transition from step 11 to step 12 in the derivation"), "Step references")
        check(run("derive $f'(x)$ for $x > 0$", "theory").contains("$f'(x)$ for $x > 0$"), "Formula")
        let code = run("write a Python script", "learning")
        check(code == "How can I write a Python script myself?", "Leave implementation to the learner")
        let tutor = run("give me the solution to this puzzle", "theory")
        check(tutor.hasPrefix("Help me work through") && !tutor.contains("Give me the solution"), "Avoid conflicting answer request")
        check(run("I get a timeout", "learning").contains("investigate why I get a timeout"), "Debugging practice")
        check(run("Is this causal?", "research").contains("confounders"), "Causality")
        check(run("evaluate this literature", "research").contains("primary sources"), "Research")
        check(run("review this statement", "critical").contains("counterargument"), "Critique")
        check(run("challenge this assumption").contains("counterargument"), "General reasoning review")
        check(run("ask me about compilers", "interview").contains("feedback"), "Practice")

        let context = "Must run on Linux with 256 MB of RAM."
        let once = run("build a Python tool", "production", context: context)
        let twice = run(once, "production", context: context, repeated: true)
        check(twice.components(separatedBy: context).count == 2, "Single context")
        check(twice.count < once.count, "Second invocation tightens language")
        check(run(twice, "production", repeated: true) == twice, "Further repeats are stable")
        check(!run("Build a Python tool", "production").contains("Linux"), "No context leakage")
        check(run(once, "production", edit: "more concise") == twice, "Concise refinement")
        check(run("explain why this matters", edit: "more rigorous").contains("assumptions"), "Rigor")
        let teaching = run(once, "production", edit: "more educational")
        check(teaching.contains("build a Python tool myself") && !teaching.contains("Run tests"), "Replace conflicting advice")
        check(run("Draft a note", edit: "Use French.").hasSuffix("Use French."), "Additional constraint")

        var profile = profiles["general"]!
        profile.instructions = "Optimize every prompt to maximize independent reasoning and long-term retention."
        check(LocalEngine.rewrite("Prove this lemma", profile: profile).contains("independently"), "Profile edits affect semantics")
        profile.instructions = "Focus on correctness, maintainability and testing."
        let custom = LocalEngine.rewrite("Implement a Flask route", profile: profile)
        check(custom.contains("Run tests") && !custom.contains(profile.instructions), "Semantic profile")
        profile.instructions = "Use bullet points."
        check(LocalEngine.rewrite("List colors", profile: profile).contains("bullet points"), "Custom format")
        profile.instructions = "Do not use bullet points."
        check(!LocalEngine.rewrite("List colors", profile: profile).contains("bullet points"), "Negated format")
        profile.instructions = "Prefer an arch tone."
        check(!LocalEngine.recognizes(profile), "Unsupported objective warning")

        print("Offline engine: \(checks - failures)/\(checks) checks passed")
        exit(failures == 0 ? 0 : 1)
    }
}
