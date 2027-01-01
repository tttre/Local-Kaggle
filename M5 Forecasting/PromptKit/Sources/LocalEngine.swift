import Foundation

struct Profile: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var instructions: String

    static let defaults = [
        Profile(id: "general", name: "General", instructions:
            "Preserve my goal and voice. Make the request clear, specific and easy to act on. Resolve avoidable ambiguity. Ask for missing essentials only if they would change the answer. Keep simple requests short."),
        Profile(id: "theory", name: "ML Theory Tutor", instructions:
            "Maximize mathematical understanding, retention and independent reasoning. Ask the tutor to distinguish a missing prerequisite from a step I should derive. Explain unfamiliar prerequisites only as needed. Leave the derivation to me. Preserve my intervention rules. Never introduce hints, decisive techniques, hypotheses or solutions in the rewrite."),
        Profile(id: "learning", name: "Learning Coder", instructions:
            "Rewrite my actual programming question. Express the specific concept, assumption, or difficulty I want to reason through. Keep guesses open as questions. Distinguish understanding an API from debugging a reported failure and practicing an implementation. Leave the diagnosis or implementation to me. Preserve my constraints. Never supply a hint, solution or answer, invent a problem, or add a tutoring script."),
        Profile(id: "production", name: "Production Coder", instructions:
            "Prioritize correct, maintainable, efficient software. Preserve required behavior and existing constraints. Ask for a practical implementation, relevant edge cases and independent verification. Distinguish tests actually run from proposed checks. Avoid scope creep."),
        Profile(id: "research", name: "Scientific Research", instructions:
            "Favor primary scientific sources and methodological rigor. Ask for verifiable citations where evidence matters. Separate observations from hypotheses, address uncertainty and examine limitations of the study design. Do not invent results or hypotheses."),
        Profile(id: "critical", name: "Critical Review", instructions:
            "Test the central assumptions. Seek the strongest counterargument and errors in reasoning. Ask for evidence that could change the conclusion. Keep criticism proportionate to the claim."),
        Profile(id: "interview", name: "Interview Preparation", instructions:
            "Preserve realistic interview practice. Have the interviewer ask one question at a time and wait for my independent attempt. Prioritize clear technical communication. Ask for feedback after I reason aloud. Keep hints and solutions out of the rewrite."),
        Profile(id: "minimal", name: "Minimal", instructions:
            "Use the fewest words that preserve my intent, details and constraints. Omit boilerplate, gratuitous structure and extra requirements.")
    ]

    // Saving one profile also saves snapshots of all the other built-ins.
    // Only upgrade the untouched older default, never custom instructions.
    static func upgraded(_ profile: Profile) -> Profile {
        guard profile.id == "learning",
              profile.instructions == "Build transferable engineering skills through independent implementation. Ask for my attempt, diagnose the gap, and use one question at a time. Leave the implementation and debugging decisions to me. Never add a hint, algorithm, code solution or diagnosis to the rewrite.",
              let updated = defaults.first(where: { $0.id == profile.id }) else { return profile }
        var result = profile
        result.instructions = updated.instructions
        return result
    }
}

/// Only the question is editable. Keep original slices around it, including
/// blank lines, indentation, code fences and the host's newline convention.
struct CodingDraft {
    let source: String
    let range: Range<String.Index>?
    let call: String?
    let firstArgument: String?
    let hasCode: Bool
    var prose: String { range.map { String(source[$0]) } ?? "" }
    func replacingProse(_ edit: String) -> String {
        guard let range = range else { return source }
        return String(source[..<range.lowerBound]) + edit + String(source[range.upperBound...])
    }

    private static let invocation = try! NSRegularExpression(pattern:
        #"^(?:(?:let|var|const)\s+)?(?:[\w.]+\s*=\s*)?(?:await\s+|return\s+)?[-+!]?([A-Za-z_]\w*(?:\.[A-Za-z_]\w*)*)\("#)
    private static let assignment = try! NSRegularExpression(pattern:
        #"^(?:(?:let|var|const|val)\s+)?[\w.]+\s*(?:[+\-*/]?=(?!=)|<-)|^(?:def |class |func |function |import |from \S+ import |#include |//|# |>>> )|^(?:if|for|while|else|try|except|with)\b.*[:{]$"#)

    init(_ source: String) {
        self.source = source
        var focus: Range<String.Index>?
        var inCode = false, sawCode = false
        var fence: Substring?, depth = 0
        var calls = [String](), argument: String?
        var start = source.startIndex
        while start < source.endIndex {
            let end = source[start...].firstIndex(where: \.isNewline) ?? source.endIndex
            defer { start = end == source.endIndex ? end : source.index(after: end) }
            let raw = source[start..<end]
            guard let left = raw.firstIndex(where: { !$0.isWhitespace }),
                  let right = raw.lastIndex(where: { !$0.isWhitespace }) else { continue }
            let line = source[left...right]
            if let mark = fence, line.hasPrefix(mark),
               line.dropFirst(mark.count).allSatisfy({ $0 == mark.first }) {
                fence = nil
                depth = 0
                continue
            }
            if fence == nil, let symbol = line.first, symbol == "`" || symbol == "~" {
                let mark = line.prefix(while: { $0 == symbol })
                if mark.count >= 3 {
                    fence = mark
                    inCode = true
                    sawCode = true
                    continue
                }
            }
            let str = String(line), span = NSRange(str.startIndex..., in: str)
            let match = Self.invocation.firstMatch(in: str, range: span)
            let isCode = fence != nil || depth > 0 || match != nil
                || Self.assignment.firstMatch(in: str, range: span) != nil
                || (inCode && (str == "}" || str == "};" || str.matches(#"^(?:return\b|raise\b|yield\b|pass$|break$|continue$|@[\w.]+)"#)))
            if isCode {
                if let match = match, depth == 0 {
                    calls.append((str as NSString).substring(with: match.range(at: 1)))
                    if calls.count == 1, let r = Range(match.range, in: line) {
                        let tail = source[r.upperBound...]
                        let token = tail.drop(while: \.isWhitespace).prefix { $0.isLetter || $0.isNumber || $0 == "_" }
                        if !token.isEmpty { argument = String(token) }
                    }
                }
                // A conservative continuation check for unfenced, multiline calls.
                if fence == nil {
                    let literals = #""(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|#.*$|//.*$"#
                    for c in str.replacingOccurrences(of: literals, with: "", options: .regularExpression) {
                        if "([{".contains(c) { depth += 1 }
                        if ")]}".contains(c) { depth = max(0, depth - 1) }
                    }
                }
                inCode = true
                sawCode = true
            } else {
                let lower = inCode ? line.startIndex : focus?.lowerBound ?? line.startIndex
                focus = lower..<line.endIndex
                inCode = false
            }
        }
        hasCode = sawCode
        range = focus
        call = calls.count == 1 ? calls.first : nil
        firstArgument = calls.count == 1 ? argument : nil
    }

    // A short statement of an assumption is an especially risky place for
    // a model to turn uncertainty into an instruction that presupposes it.
    var assumption: String? {
        let text = prose
        guard text.count < 300, !text.contains(where: \.isNewline),
              let m = text.range(of: #"(?i)^(?:(?:and|so|then) +)?(?:this(?: (?:call|function|method))?|that|it) +(?:expects|requires|takes|returns|needs|accepts|modifies|changes|mutates|uses|creates|trains|fits) +"#, options: .regularExpression) else { return nil }
        let verb = text[m].split(separator: " ").last!.lowercased().dropLast()
        let object = text[m.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: ".?! "))
        guard !object.isEmpty, !object.contains("? "), !object.contains(". "),
              !object.matches(#"(?i)\b(?:but|because|so|instead|when|if|why)\b"#) else { return nil }
        let pronoun = text[m].lowercased().contains("it ") ? "it" : "this"
        let subject = call.map { "`\($0)`" } ?? pronoun
        if let argument = firstArgument, ["expect","require","need"].contains(String(verb)),
           let property = object.range(of: #"(?i)^an? (?:already )?[a-z]+ed "#, options: .regularExpression),
           object[property.upperBound...] == argument {
            let state = object[property].split(separator: " ").dropFirst().joined(separator: " ")
            return "Does \(subject) \(verb) `\(argument)` to be \(state) before I pass it in?"
        }
        return "Does \(subject) \(verb) \(object)?"
    }

    var directQuestion: String? {
        guard !prose.contains(where: \.isNewline) else { return nil }
        let line = prose.trimmingCharacters(in: CharacterSet(charactersIn: ".?! "))
        if let call = call, let arg = firstArgument {
            let name = NSRegularExpression.escapedPattern(for: arg)
            let condition = "(?i)^does `?" + name + "`? need to be ([a-z]+ed)(?: or not)?$"
            if line.matches(condition) {
                let state = line.replacingOccurrences(of: condition, with: "$1", options: .regularExpression)
                return "Does `\(arg)` need to be \(state) before I pass it to `\(call)`?"
            }
        }
        if line.matches(#"(?i)^(?:what does [`\w.]+ mean|how does [`\w.]+ work|what is [`\w.]+)$"#) {
            return line.prefix(1).uppercased() + line.dropFirst() + "?"
        }
        return nil
    }
}

/// A conservative, English-language fallback. It never calls a model, runs code or fills in answers.
/// Restrict edits to identifiable request phrasing. Attach guidance outside any user-supplied examples.
enum LocalEngine {
    static func hasOldCodingAdvice(_ text: String) -> Bool {
        [Guidance.coding, .debugLearning].contains { text.hasSuffix("\n\n" + $0.normal) || text.hasSuffix("\n\n" + $0.short) }
    }
    static func recognizes(_ profile: Profile) -> Bool {
        let settings = Settings(profile)
        return settings.objective != nil || settings.brief || settings.rigorous || settings.format != nil
    }

    static func rewrite(_ input: String, profile: Profile, context: String = "",
                        refinement: String = "", repeated: Bool = false) -> String {
        // Selection edges (including tabs and newlines) belong to the host editor.
        guard let start = input.firstIndex(where: { !$0.isWhitespace }),
              let end = input.lastIndex(where: { !$0.isWhitespace }) else { return input }
        var body = String(input[start...end])
        let info = context.trimmingCharacters(in: .whitespacesAndNewlines)
        let edit = refinement.trimmingCharacters(in: .whitespacesAndNewlines)
        let action = Edit(edit)
        let settings = Settings(profile)
        var objective = settings.objective ?? "general"
        let task = TaskKind(body, context: info)
        if action == .educational && !["theory", "learning", "interview"].contains(objective) {
            objective = task.code ? "learning" : "theory"
        }
        let learning = ["theory", "learning", "interview"].contains(objective)
        let brief = settings.brief || action == .brief || repeated
        // Reuse a previous pass's advice in its shorter form instead of stacking new rules.
        let existing = Guidance.all.first { body.hasSuffix($0.normal) || body.hasSuffix($0.short) }
        if let previous = existing {
            let suffix = body.hasSuffix(previous.normal) ? previous.normal : previous.short
            if (action == .educational || (objective == "learning" && [Guidance.coding, .debugLearning].contains(previous))),
               body.hasSuffix("\n\n" + suffix), !hasOpenFence(String(body.dropLast(suffix.count + 2))) {
                body.removeLast(suffix.count + 2)
            } else if brief, suffix == previous.normal {
                body.removeLast(suffix.count)
                body += previous.short
            }
        }
        if objective == "learning" {
            let draft = CodingDraft(body)
            if draft.range != nil {
                let question = codingQuestion(draft, brief: brief, hasContext: !info.isEmpty || draft.hasCode)
                body = draft.replacingProse(question)
            }
        } else {
            body = clean(body, learner: learning, brief: brief, hasContext: !info.isEmpty)
        }

        var paragraphs = [body]
        if !info.isEmpty && !body.components(separatedBy: "\n\n").contains(info) {
            paragraphs.append(info)
        }
        let advice = task.guidance(for: objective, rigorous: action == .rigor || settings.rigorous)
        if let advice = advice, existing == nil || action == .educational || action == .rigor,
           !body.contains(advice.normal), !body.contains(advice.short) {
            paragraphs.append(brief ? advice.short : advice.normal)
        }
        if let format = settings.format, !body.contains(format), !task.restricted {
            paragraphs.append(format)
        }
        // An unfamiliar refinement can still be an explicit constraint for the receiving model.
        if action == .custom && !body.contains(edit) { paragraphs.append(edit) }
        // Don't turn guidance into code when a draft or its context ends with an open fence.
        if paragraphs.count > 1, let index = paragraphs.dropLast().firstIndex(where: hasOpenFence) {
            paragraphs.append(paragraphs.remove(at: index))
        }
        let result = paragraphs.joined(separator: "\n\n")
        return String(input[..<start]) + result + String(input[input.index(after: end)...])
    }

    private static func hasOpenFence(_ text: String) -> Bool {
        guard text.contains("```") || text.contains("~~~") else { return false }
        var fence: Substring?
        for line in text.split(whereSeparator: \.isNewline) {
            let trimmed = line.drop(while: \.isWhitespace)
            guard let symbol = trimmed.first, symbol == "`" || symbol == "~" else { continue }
            let marker = trimmed.prefix(while: { $0 == symbol })
            guard marker.count >= 3 else { continue }
            if let open = fence {
                if marker.hasPrefix(open), trimmed.dropFirst(marker.count).allSatisfy(\.isWhitespace) { fence = nil }
            } else {
                fence = marker
            }
        }
        return fence != nil
    }

    private enum Edit {
        case none, brief, rigor, educational, custom

        init(_ edit: String) {
            let key = edit.lowercased().trimmingCharacters(in: .punctuationCharacters)
                .replacingOccurrences(of: #"^(?:please )?(?:make (?:it|this) )?(?:more )?"#,
                                      with: "", options: .regularExpression)
            switch key {
            case "": self = .none
            case "shorter", "concise", "brief", "succinct", "terse", "shorten", "tighten", "minimal": self = .brief
            case "rigorous", "rigor", "rigour", "precise", "rigorously": self = .rigor
            case "educational", "socratic", "learning focused", "learning-oriented": self = .educational
            default: self = .custom
            }
        }
    }

    // Use actual instructions, not the profile's name. Edits and Markdown imports follow the same path.
    private struct Settings {
        var objective: String?
        var brief: Bool
        var format: String?
        var rigorous = false

        init(_ profile: Profile) {
            let text = profile.instructions.trimmingCharacters(in: .whitespacesAndNewlines)
            if let original = Profile.defaults.first(where: { $0.instructions == text }) {
                objective = original.id
                brief = original.id == "minimal"
                return
            }
            let rules = text.lowercased()
            brief = rules.matches(#"\b(concise|brief|brevity|succinct|minimal|fewest words|minimum wording)\b"#)
            let tutor = rules.matches(#"\b(socratic|tutor|independent (reasoning|learning|practice|work)|teach|learning|retention|without (giving|revealing)|no (hints|solutions|spoilers)|my attempt)\b"#)
            if rules.isEmpty { objective = "general" }
            else if rules.contains("interview") { objective = "interview" }
            else if tutor {
                objective = rules.matches(#"\b(coding|programming|engineering|implementation|debugging)\b"#) ? "learning" : "theory"
            } else if rules.matches(#"\b(primary sources|primary scientific|scientific|research|evidence quality|methodolog\w*)\b"#) {
                objective = "research"
            } else if rules.matches(#"\b(production|maintainability|maintainable|testing|engineer\w*|edge cases)\b"#) {
                objective = "production"
            } else if rules.matches(#"\b(counterarguments?|critique|critical review|challenge assumptions|skeptical)\b"#) {
                objective = "critical"
            } else if brief { objective = "minimal" }
            else if rules.matches(#"\b(clarity|clear|precise|precision)\b"#) { objective = "general" }

            rigorous = rules.matches(#"\b(rigou?r|rigorous|verify claims|independent verification)\b"#)
            if rules.matches(#"\b(avoid|never|without|don['’]?t|do not) (?:use |return |output )?(?:bullet|json)"#) { return }
            if rules.matches(#"\b(use|as|in|with|prefer) (?:a )?(?:short |concise )?bullet(?:ed list| points|s)\b"#) {
                format = "Use bullet points."
            } else if rules.matches(#"\b(in|return|output|as|use) (?:valid )?json\b"#) {
                format = "Return valid JSON."
            }
        }
    }

    private struct TaskKind {
        let text: String
        let code, debug, math, study, evidence, restricted: Bool

        init(_ body: String, context: String) {
            // Ignore fenced source when choosing an objective. A string in a test isn't a request.
            func prose(_ string: String) -> String {
                String(string.prefix(4096)).replacingOccurrences(
                    of: #"(?s)(`{3,}|~{3,}).*?(?:\1|$)|`[^`\n]+`"#, with: " ", options: .regularExpression)
            }
            let original = prose(body) + "\n" + prose(context)
            text = original.lowercased()
            let technical = text.matches(#"\b(code|implementation|implement\w*|python|swift|sql|javascript|typescript|rust|java|api|endpoint|script|software|program|programming|algorithm|refactor|parser|compiler|app|server|function|query|deploy\w*|database|repository|importer|package)\b"#)
            debug = text.matches(#"\b(debug\w*|traceback|exception|crash\w*|stack trace|segfault|time[ -]?outs?|bug)\b"#)
                || original.matches(#"\b[A-Z][a-zA-Z0-9]*Error\b"#)
                || (technical && text.matches(#"\b(fails?|failing|broken|fix|hangs|hang|failure|(?:get|throws?|raises?|shows?|returns?) (?:an? )?errors?)\b"#))
            code = debug || technical
            math = text.matches(#"\b(proof|prove|theorem|equation|derive|deriv\w*|integral|gradient|matrix|algebra|calculus|mathematical|lemma|probability|statistics|covariance|variance)\b"#)
            study = text.matches(#"\b(experiment\w*|study design|trial|ab test|a/b test|causal\w*|design a study)\b"#)
            evidence = text.matches(#"\b(studies|scientific|evidence|research|papers?|systematic review|literature|meta-analysis|peer.reviewed)\b"#)
            restricted = text.matches(#"\b(no (?:comments?|explanation|tests?|extra\w*)|(?:code|json|answer|result|output) only|only (?:the|return|output)|one (?:word|sentence|line)|[0-9]+ (?:words|characters)|just (?:the|give|answer)|verbatim)\b"#)
        }

        func guidance(for objective: String, rigorous: Bool) -> Guidance? {
            if restricted { return nil }
            switch objective {
            case "theory": return math ? .derivation : .tutor
            case "learning": return nil // The rewrite already expresses the learner's goal.
            case "interview": return .interview
            case "critical": return .review
            case "research":
                if text.matches(#"\b(causal\w*|causes?|observational|survey|correlation)\b"#) { return .causality }
                return study ? .experiment : .research
            case "production":
                if debug { return .debugProduction }
                if code || text.matches(#"\b(develop|deploy|optimi[sz]e|speed up|integrate|performance|memory|latency)\b"#) { return .production }
            default: break
            }
            if rigorous {
                if math { return .math }
                if code { return .production }
                if evidence { return .research }
                return .rigor
            }
            guard objective != "minimal" else { return nil }
            // A word like “bug” can be the subject of a definition or translation.
            if text.matches(#"^(?:(?:can|could|would) you )?(?:please )?(?:what (?:is|are) (?:a |an )?|define |translate |rewrite |summari[sz]e |proofread |edit )"#) {
                return nil
            }
            if text.matches(#"\b(critique|challenge|evaluate|review|check|test)\b"#)
                && text.matches(#"\b(argument|claim|assumptions?|conclusion|reasoning|proposal)\b"#) { return .review }
            if study && text.matches(#"\b(plan|design|run|set up|evaluate|conduct|test)\b"#) { return .experiment }
            if evidence && text.matches(#"\b(review|evaluate|assess|compare|support|effective|reliable)\b"#) { return .research }
            if debug && !text.matches(#"\b(spelling|grammar|typo|typos|proofread)\b"#) { return .debug }
            if code && text.matches(#"\b(implement|build|refactor|write|optimize|develop|create)\b"#)
                && !text.matches(#"\b(explain|essay|poem|email|letter|article|tests?)\b"#) { return .verify }
            if text.matches(#"\b(current|latest|updated|up-to-date)\b"#)
                && text.matches(#"\b(price|version|release|policy|rate|statistics|figures|requirements|guidelines)\b"#) { return .current }
            return nil
        }
    }

    private static func codingQuestion(_ draft: CodingDraft, brief: Bool, hasContext: Bool) -> String {
        if let question = draft.assumption ?? draft.directQuestion { return question }
        let input = draft.prose
        let cleanText = clean(input, learner: true, brief: brief, hasContext: hasContext)
        guard !TaskKind(input, context: "").restricted else { return cleanText }
        if let split = input.firstIndex(where: \.isNewline) {
            let first = CodingDraft(String(input[..<split]))
            let rest = input[split...]
            guard rest.dropFirst().first?.isNewline == true else { return cleanText }
            return codingQuestion(first, brief: brief, hasContext: true) + rest
        }
        let request = cleanText.trimmingCharacters(in: CharacterSet(charactersIn: ".?"))
        if request.matches(#"(?i)\b(myself|on my own|independently|without|no hints|don't|do not)\b"#) { return cleanText }
        let exercise = #"(?i)^(?:help me (?:learn (?:how )?to )?|teach me (?:how )?to |i want to (?:learn (?:how )?to )?|how (?:can|do|should) i )?(write|build|implement|develop|design|refactor|debug|fix) (.+)$"#
        if request.matches(exercise) {
            let goal = request.replacingOccurrences(of: exercise, with: "$1 $2", options: .regularExpression)
            return "How can I " + goal.prefix(1).lowercased() + goal.dropFirst() + " myself?"
        }
        if request.matches(#"(?i)^i (?:keep getting|get|encounter|see) (?:an? )?(?:time[ -]?out|[a-z]+error|exception|error)\b"#)
            || request.matches(#"(?i)^my .+ (?:keeps )?(?:crashes|fails|hangs|times out|is broken)\b"#) {
            let issue = request.replacingOccurrences(of: #"(?i)\. (?:please )?(?:help me )?debug (?:it|this)$"#, with: "", options: .regularExpression)
            guard !issue.contains(". ") else { return cleanText }
            let clause = issue.hasPrefix("My ") ? "my " + issue.dropFirst(3) : issue
            return "How can I investigate why \(clause) on my own?"
        }
        if request.matches(#"(?i)^i (?:keep getting stuck|(?:am|get) stuck) (?:on |while )?(?:implementing|writing|building) "#) {
            return "\(request). How can I work through it myself?"
        }
        if request.matches(#"(?i)^(what|how|when|why|does|is|should|can|will|do|which) "#),
           !cleanText.contains("?"), !cleanText.contains(". ") { return request + "?" }
        return cleanText
    }

    private static func clean(_ input: String, learner: Bool, brief: Bool, hasContext: Bool) -> String {
        // Change the opening prose only. Never normalize whitespace in source, math or Markdown.
        let boundary = input.firstIndex(where: { $0.isNewline }) ?? input.endIndex
        let first = String(input[..<boundary])
        let rest = String(input[boundary...])
        guard first.utf8.count < 4096, first.first?.isLetter == true else { return input }

        // Preserve both endpoints, whether the learner supplied step numbers or ordinal names.
        if learner {
            let transition = #"(?i)^(?:please )?(?:explain|help me understand) (this|the) (proof|derivation|argument|calculation)(?: to me)?[.?! ]+i (?:don['’]?t|do not|can['’]?t|cannot) (?:understand|see) how (?:they|we|you|i) (?:get|go|got|went) from ((?:the )?(?:\w+ (?:line|step)|(?:line|step) \d+) to (?:the )?(?:\w+(?: (?:line|step))?|(?:line|step) \d+))[.?!]?$"#
            let focused = first.replacingOccurrences(of: transition, with: "Help me understand the transition from $3 in $1 $2.", options: .regularExpression)
            if focused != first { return focused + rest }
        }

        let verbs = #"(?i)^(help|explain|tell|show|find|write|draft|rewrite|review|summari[sz]e|translate|compare|describe|make|give|check|build|implement|generate|create|design|refactor|analy[sz]e|prove|derive|list|solve|debug|fix|optimi[sz]e|teach|evaluate|estimate|plan|edit|convert|calculate|format|assess|turn|critique|practice|practise|interview|mock interview|speed up|improve|test|research|outline|suggest|recommend|prepare|identify|clarify|reduce|simplify)(?= |[.?!]?$)"#
        let direct = first.replacingOccurrences(
            of: #"(?i)^(?:(?:hey|hi|hello)[,! ]+)?(?:(?:please|pls|plz|kindly) +)?(?:(?:(?:can|could|would|will) (?:u|you)|i (?:need|want) you to|i (?:was wondering if|was hoping|wonder if) you (?:can|could|would)) )?(?:(?:pls|plz|please|kindly) +)*"#,
            with: "", options: .regularExpression)
        let imperative = direct.matches(verbs)
        var line = imperative ? direct : first
        let question = !imperative && line.matches(#"(?i)^(why|what|when|where|who|how|does|is|are|can|could|should|would|which|do|did|was|will)(?:['’]?s)? "#)
        guard imperative || question || line.matches(#"^(i |i['’](?:m|ve|d|ll) |our |my |we |this )"#) else { return input }
        let plain = !line.matches(#"[`$\\{}\[\]=<>_#*|~]|://|  $"#)
        if plain {
            line = line.replacingOccurrences(of: #"(?i)^(what|where|why|how|who)s "#, with: "$1's ", options: .regularExpression)
            line = line.replacingOccurrences(of: #"(?i)^i dont "#, with: "I don't ", options: .regularExpression)
            line = line.replacingOccurrences(of: #"(?i)^explain ([^.?!]+) to me(?=[.?!]?$)"#,
                                             with: "Explain $1", options: .regularExpression)
            if brief && !learner {
                line = line.replacingOccurrences(of: #"(?i)^help me (?:to )?(?=(?:write|draft|summarize|translate|compare|review|describe|edit) )"#, with: "", options: .regularExpression)
            }
            if learner {
                let request = line.replacingOccurrences(of: #"(?i)^(?:give|show) me (?:the |a )?(?:solution|answer) to "#, with: "Help me work through ", options: .regularExpression)
                if request != line {
                    line = request
                } else if line.matches(#"(?i)^(write|build|implement|solve|prove|derive|debug|fix|design|refactor) "#) {
                    line = "Help me " + line.prefix(1).lowercased() + line.dropFirst()
                }
            }
            if direct != first && imperative && line.hasSuffix("?") && !line.contains(". ") {
                line.removeLast()
            }
            line = line.replacingOccurrences(of: #"[?] no "#, with: "? No ", options: .regularExpression)
            if rest.isEmpty, let last = line.last, last.isLetter || last.isNumber || last == "%",
               !line.matches(#"\.[A-Za-z0-9]+$"#) {
                line += question && !line.contains("?") ? "?" : "."
            }
        }
        line = line.prefix(1).uppercased() + line.dropFirst()
        if rest.isEmpty && !hasContext {
            switch line.lowercased().trimmingCharacters(in: .punctuationCharacters) {
            case "help", "help me": return "Help me with [task or question]."
            case "explain": return "Explain [topic or passage]."
            case "summarize", "summarise": return "Summarize [source text]."
            case "translate": return "Translate [text] into [target language]."
            case "rewrite", "edit": return line.prefix(1).uppercased() + line.dropFirst().trimmingCharacters(in: .punctuationCharacters) + " [text]."
            case "fix this", "fix it": return "Fix this. If the issue is unclear, ask what happened and what I expected."
            case "make this better", "make it better": return "Improve this. If the goal is unclear, ask what I want to change."
            default: break
            }
        }
        return line + rest
    }

    private struct Guidance: Equatable {
        let normal: String
        let short: String

        init(_ normal: String, _ short: String) {
            self.normal = normal
            self.short = short
        }

        static let derivation = Guidance(
            "In your first reply, only ask what I tried and where I got stuck. Wait for my answer. Explain missing prerequisites only if needed. Let me derive each step independently, without naming techniques, giving hints or revealing solutions.",
            "Ask what I tried and wait. Explain only missing prerequisites. Let me derive each step without hints.")
        static let tutor = Guidance(
            "Ask what I understand so far and wait for my answer. Explain only missing prerequisites and leave the reasoning to me, without hints or solutions.",
            "Ask one question at a time. Leave the reasoning to me without hints.")
        static let coding = Guidance(
            "Ask for my attempt first, then wait. Check my reasoning one question at a time and leave the implementation to me. Hold back hints and solutions.",
            "Ask for my attempt and wait. Leave the implementation to me without hints.")
        static let debugLearning = Guidance(
            "Ask what I expected, what happened and what I tried, then wait. Let me isolate the cause and implement the fix myself, without hints or solutions.",
            "Ask about my attempt. Let me diagnose and fix the problem without hints.")
        static let interview = Guidance(
            "Ask one interview question at a time. Let me reason aloud without hints or solutions. After my attempt, give feedback on my reasoning and communication.",
            "Ask one question at a time without hints. Give feedback after my attempt.")
        static let review = Guidance(
            "Identify the weakest assumption and the strongest counterargument. Explain what evidence would change your assessment.",
            "Test the weakest assumption against the strongest counterargument.")
        static let experiment = Guidance(
            "Identify relevant controls, confounders and sources of bias. Distinguish what the design can establish from what remains uncertain.",
            "Check controls, confounders and limits on inference.")
        static let causality = Guidance(
            "Distinguish association from causation. Identify plausible confounders, limits of the evidence and what additional evidence could support a causal conclusion.",
            "Separate association from causation and check for confounding.")
        static let research = Guidance(
            "Cite verifiable primary sources. Separate observations from hypotheses and explain how methodological limitations affect the conclusion.",
            "Cite primary sources. Distinguish findings from hypotheses and flag limitations.")
        static let production = Guidance(
            "Favor a maintainable implementation. Check relevant edge cases and performance trade-offs. Run tests where possible and report what remains unverified.",
            "Check edge cases and efficiency. Report tests run and any gaps.")
        static let debugProduction = Guidance(
            "If evidence is missing, ask for relevant code, logs and reproduction steps, then stop. Establish the root cause from evidence before proposing a fix. Verify it with a regression test and state what you ran.",
            "Ask for missing evidence first. Confirm the root cause and verify the fix with a regression test.")
        static let debug = Guidance(
            "If needed, ask for the failing input, exact error and expected behavior. Distinguish the likely cause from what you can verify.",
            "Confirm the failure and separate likely causes from verified facts.")
        static let verify = Guidance(
            "Check relevant edge cases and say what you verified.",
            "Verify edge cases.")
        static let current = Guidance(
            "Verify this against a current primary source and include its date.",
            "Cite a dated primary source.")
        static let math = Guidance(
            "State the assumptions and justify each nontrivial step. Check whether the conclusion holds at the boundaries.",
            "State assumptions and justify nontrivial steps.")
        static let rigor = Guidance(
            "State assumptions explicitly and check whether the evidence supports each key claim.",
            "Check assumptions and support key claims.")

        static let all = [derivation, tutor, coding, debugLearning, interview, review, experiment,
                          research, causality, production, debugProduction, debug, verify, current, math, rigor]
    }
}

private extension String {
    func matches(_ pattern: String) -> Bool {
        range(of: pattern, options: .regularExpression) != nil
    }
}
