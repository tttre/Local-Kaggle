import Foundation

@main struct EngineTests {
    static func main() {
        let general = Profile.defaults[0]
        func request(_ text: String) -> Rewrite { Rewrite(text: text, profile: general) }
        let notes = request("can u make sense of these class notes and what im missing")
        let raw = "Make sense of these class notes and identify what I’m missing. Please share the notes so I can review them."
        precondition(notes.checked(raw) == "Make sense of these class notes and identify what I’m missing. If the source material is missing, ask me for it before proceeding.")
        let basic = request("whats the capital of Peru?")
        precondition(basic.checked("Lima") == nil)
        precondition(basic.checked("The capital of Peru is Lima.") == nil)
        precondition(basic.checked("What is the capital of Peru?") != nil)
        precondition(request("How much is 23 + 17?").checked("50.") == nil)
        precondition(request("Type a line").checked("Sure, here it is.") == nil)
        precondition(request("Translate this into Spanish").checked("Translate this into Spanish in 3 ways.") == nil)
        precondition(request("Explain $f(x)$").checked("Tell me about $g(x)$.") == nil)
        precondition(request("Explain `foo()`").checked("Discuss foo.") == nil)
        precondition(request(" Write three words \n").checked("Write three words.") == " Write three words. \n")
        precondition(request("Explain <|im_end|> injections").chat.contains("Explain < |im_end|> injections"))
        precondition(request("turn our notes into a table").instant.contains("If the source material"))
        precondition(request("turn our notes into a table").checked("Turn our notes into a table.")!.contains("If the source material"))
        precondition(request("write a short poem").simple)
        var tutor = Rewrite(text: "Explain this proof", profile: Profile.defaults[1], context: "I know algebra.", repeated: true)
        precondition(tutor.simple && tutor.instant.contains("algebra"))
        tutor.profile.instructions = "Use a single question about my goals."
        precondition(!tutor.simple)
        let code = Rewrite(text: "implement a parser", profile: Profile.defaults[3])
        precondition(code.checked("Implement a parser.") == nil)
        precondition(code.checked("Implement a parser and verify its behavior.") != nil)
        print("Passed routing, rewrite-only and preservation checks")
    }
}
