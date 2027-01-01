import Foundation

private struct Task: Decodable {
    let profile: String
    let input: String
    let context: String?
}

private struct Sample: Encodable {
    let output: String
    var nanoseconds: [UInt64]
}

private struct Report: Encodable {
    let firstCall: UInt64
    let samples: [Sample]
    let longInputBytes: Int
    let longTimings: [UInt64]
}

@main enum Measure {
    static func main() throws {
        let data = try Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1]))
        let tasks = try JSONDecoder().decode([Task].self, from: data)
        let profiles = Dictionary(uniqueKeysWithValues: Profile.defaults.map { ($0.id, $0) })
        let knownProfiles = tasks.map { profiles[$0.profile]! }

        @inline(never) func timed(_ task: Task, _ profile: Profile) -> (text: String, ns: UInt64) {
            let start = DispatchTime.now().uptimeNanoseconds
            let text = LocalEngine.rewrite(task.input, profile: profile, context: task.context ?? "",
                                           refinement: "", repeated: false)
            let duration = DispatchTime.now().uptimeNanoseconds - start
            return (text, duration)
        }

        let first = timed(tasks[0], knownProfiles[0])
        var records = tasks.indices.map { i in
            Sample(output: timed(tasks[i], knownProfiles[i]).text, nanoseconds: [])
        }
        precondition(first.text == records[0].output)
        // Rotate the starting index on each pass to distribute time-dependent drift.
        for pass in 0..<100 {
            for step in tasks.indices {
                let i = (pass + step) % tasks.count
                let result = timed(tasks[i], knownProfiles[i])
                precondition(result.text == records[i].output, "Non-deterministic local output")
                records[i].nanoseconds.append(result.ns)
            }
        }

        let code = "```swift\n" + (0..<320).map { "let value\($0) = compute(\($0))" }
            .joined(separator: "\n") + "\n```"
        let probe = Task(profile: "production", input: "Review this code.\n\n" + code, context: nil)
        let profile = profiles[probe.profile]!
        let expected = timed(probe, profile).text
        precondition(expected.contains(code), "Changed a fenced code sample")
        var longTimings: [UInt64] = []
        for _ in 0..<100 {
            let result = timed(probe, profile)
            precondition(result.text == expected)
            longTimings.append(result.ns)
        }
        let report = Report(firstCall: first.ns, samples: records,
                            longInputBytes: probe.input.utf8.count, longTimings: longTimings)
        FileHandle.standardOutput.write(try JSONEncoder().encode(report))
    }
}
