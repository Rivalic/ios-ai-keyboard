import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

private enum TestFailure: Error { case failed(String) }

private func expect(_ condition: @autoclosure () -> Bool, _ label: String) throws {
    guard condition() else { throw TestFailure.failed(label) }
}

private func expectResult(_ expression: () throws -> [String], equals: [String], _ label: String) throws {
    let result = try expression()
    try expect(result == equals, label)
}

private struct StubTransport: WritingTransport {
    let handler: (URLRequest) async throws -> Data
    func send(_ request: URLRequest) async throws -> Data { try await handler(request) }
}

@main
struct WritingTests {
    static func main() async throws {
        let engine = AIEngine()
        let prefix = engine.suggestions(for: "hel")
        try expect(!prefix.isEmpty, "prefix suggestions")
        try expect(prefix.allSatisfy {
            $0.kind == .completion && $0.replacementPrefix == "hel" &&
                $0.text.hasPrefix("hel") && $0.text.count > 3
        }, "completion describes exact prefix replacement")
        try expect(prefix == engine.suggestions(for: "hel"), "deterministic order")
        let mixedCase = engine.suggestions(for: "hEL")
        try expect(!mixedCase.isEmpty && mixedCase.allSatisfy {
            $0.text.hasPrefix("hEL") && $0.replacementPrefix == "hEL"
        }, "preserve exact typed capitalization")

        let next = engine.suggestions(for: "hello ")
        try expect(!next.isEmpty && next.first?.text == "there", "ordered next-word candidates")
        try expect(next.allSatisfy { $0.kind == .nextWord && $0.replacementPrefix.isEmpty },
                   "next-word never replaces prior word")
        let phrase = engine.suggestions(for: "how are ")
        try expect(phrase.first?.text == "you", "phrase context")
        try expect(engine.suggestions(for: "unknownqzx").isEmpty, "do not guess after unknown prefix")
        try expect(engine.suggestions(for: "𐐷").isEmpty, "Unicode prefix safely handled")
        try expect(engine.suggestions(for: String(repeating: "a", count: 600)).isEmpty,
                   "bounded suggestion context")
        try expect(engine.grammarCorrected("hello  world. how are you?") ==
                   "Hello world. How are you?", "basic grammar")
        try expect(engine.grammarCorrected("meet Dr. smith at 8.") ==
                   "Meet Dr. smith at 8.", "do not treat common abbreviation as sentence start")
        try expect(engine.grammarCorrected("👨‍👩‍👧‍👦  hello\n    café!") ==
                   "👨‍👩‍👧‍👦 hello\n    café!", "preserve composed emoji, accents, newlines, indentation")

        let endpoint = URL(string: "https://example.invalid/api/write")!
        try expect(WritingService.validatedEndpoint(endpoint) == endpoint, "valid HTTPS")
        for value in ["http://example.invalid/writing", "https://user:password@example.invalid/",
                      "https://example.invalid/?token=secret", "https://example.invalid/#x",
                      "file:///tmp/input", "https:///path"] {
            try expect(WritingService.validatedEndpoint(URL(string: value)) == nil,
                       "reject unsafe endpoint")
        }
        // Synthetic fixture, never a deployable credential.
        let token = String(repeating: "z", count: 43)
        let demo = BridgeConfiguration(address: endpoint.absoluteString, token: token, mode: .demo)!
        let paid = BridgeConfiguration(address: endpoint.absoluteString, token: token, mode: .paid)!
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let envelope = try JSONEncoder().encode(BridgeTransfer(demo, now: now))
        try expect(BridgeTransfer.read(envelope, now: now.addingTimeInterval(2))?.configuration == demo, "setup roundtrip")
        try expect(BridgeTransfer.read(envelope, now: now.addingTimeInterval(60)) == nil, "setup expired")
        try expect(BridgeTransfer.read(envelope, now: now.addingTimeInterval(-65)) == nil, "future setup rejected")
        try expect(BridgeTransfer.read(Data(repeating: 1, count: 1025), now: now) == nil, "oversized envelope")
        var forged = try JSONSerialization.jsonObject(with: envelope) as! [String: Any]
        forged["configuration"] = ["endpoint":"https://new.invalid/other", "token":token, "mode":"paid"]
        let forgedData = try JSONSerialization.data(withJSONObject: forged)
        try expect(BridgeTransfer.read(forgedData, now: now) == nil, "decoding validates the pasted endpoint")
        for invalid in ["short", String(repeating:"/", count:43), String(repeating:"z", count:44), token + "\n"] {
            try expect(BridgeConfiguration(address: endpoint.absoluteString, token: invalid, mode: .demo) == nil, "reject invalid token")
        }
        for invalid in ["https://example.invalid/api/write?token=" + token, "https://user@example.invalid/api/write",
                        "https://example.invalid/api/%77rite", "https://example.invalid/api/write/",
                        "https://example.invalid:8443/api/write", "https://example.invalid/api/write#fragment"] {
            try expect(BridgeConfiguration(address: invalid, token: token, mode: .demo) == nil, "reject ambiguous destination")
        }
        let never = StubTransport { _ in fatalError("forbidden transport invocation") }
        let local = WritingService(transport: never)
        let closedConfigs = [
            WritingConfiguration(bridge: demo, approval: nil, hasFullAccess: true),
            WritingConfiguration(bridge: demo, approval: .syntheticDemo, hasFullAccess: false),
            WritingConfiguration(bridge: nil, approval: .syntheticDemo, hasFullAccess: true),
            WritingConfiguration(bridge: demo, approval: .paidExcerpt, hasFullAccess: true),
            WritingConfiguration(bridge: paid, approval: .syntheticDemo, hasFullAccess: true)
        ]
        for config in closedConfigs {
            let offline = try await local.suggestion(for: .grammar, text: "hello  world",
                                                     configuration: config)
            try expect(offline == WritingResult(text: "Hello world", source: .offline),
                       "offline grammar works without network permissions")
            do {
                _ = try await local.suggestion(for: .rewrite, text: "hello", configuration: config)
                throw TestFailure.failed("advanced action should be disabled")
            } catch WritingServiceError.cloudUnavailable {
                // Correct: request was never made.
            } catch WritingServiceError.invalidEndpoint {
                // Correct: request was never made.
            }
        }

        let open = WritingConfiguration(bridge: demo, approval: .syntheticDemo, hasFullAccess: true)
        let mock = StubTransport { request in
            try expect(request.url == endpoint && request.httpMethod == "POST", "request target")
            try expect(request.value(forHTTPHeaderField: "Cache-Control") == "no-store", "no-store")
            try expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer " + token, "bridge bearer")
            try expect(request.value(forHTTPHeaderField: "X-AK-User-Confirmed") == "yes", "per-action confirmation")
            try expect(request.value(forHTTPHeaderField: "X-AK-Demo-Text") == "synthetic-only", "demo attestation")
            guard let body = request.httpBody,
                  let object = try JSONSerialization.jsonObject(with: body) as? [String: String] else {
                throw TestFailure.failed("invalid request JSON")
            }
            try expect(Set(object.keys) == Set(["action", "text", "parameter"]), "minimal JSON")
            try expect(object["action"] == "translate" && object["text"] == "Hello world" &&
                       object["parameter"] == "Hindi", "only approved request fields")
            return Data(#"{"text":"नमस्ते दुनिया"}"#.utf8)
        }
        let remote = try await WritingService(transport: mock).suggestion(
            for: .translate, text: "Hello world", parameter: "Hindi", configuration: open)
        try expect(remote == WritingResult(text: "नमस्ते दुनिया", source: .remote), "remote preview")

        do {
            _ = try await local.suggestion(for: .tone, text: "hello", parameter: "", configuration: open)
            throw TestFailure.failed("empty parameter accepted")
        } catch WritingServiceError.invalidParameter {}
        do {
            _ = try await local.suggestion(for: .grammar, text: String(repeating: "a", count: 2_001),
                                           configuration: open)
            throw TestFailure.failed("oversized request accepted")
        } catch WritingServiceError.textTooLong {}

        let paidTransport = StubTransport { req in
            try expect(req.value(forHTTPHeaderField: "X-AK-Demo-Text") == nil, "no false demo attestation in paid mode")
            try expect(req.value(forHTTPHeaderField: "X-AK-User-Confirmed") == "yes", "paid per-request confirmation")
            try expect(req.value(forHTTPHeaderField: "Authorization") == "Bearer " + token, "paid bearer")
            return Data(#"{"text":"Edited sample"}"#.utf8)
        }
        _ = try await WritingService(transport: paidTransport).suggestion(for: .rewrite, text: "Sample",
            configuration: WritingConfiguration(bridge: paid, approval: .paidExcerpt, hasFullAccess: true))

        // V2: one request per chosen mode, exact wire data, actual candidate
        // count, no fake padding, no v1 fallback/retry.
        for mode in RewriteMode.allCases {
            let input = "A fictional little bird takes a walk."
            let sample: [String] = mode == .shorten ? ["A bird walks."] :
                mode == .expand ? ["A fictional little bird takes a walk through a colorful garden."] :
                mode == .continueWriting ? [" Then it sings.", " Then it flies."] : ["The fictional bird strolls."]
            var requestCount = 0
            let mock = StubTransport { request in
                requestCount += 1
                try expect(request.url == endpoint && request.httpMethod == "POST", "batch HTTPS request")
                try expect(request.timeoutInterval == 18, "batch request budget")
                try expect(request.value(forHTTPHeaderField: "Authorization") == "Bearer " + token, "batch auth")
                try expect(request.value(forHTTPHeaderField: "X-AK-User-Confirmed") == "yes", "batch confirmation")
                try expect(request.value(forHTTPHeaderField: "X-AK-Demo-Text") == "synthetic-only", "batch demo flag")
                let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
                try expect(Set(body.keys) == Set(["version", "action", "text"]), "minimal V2 body")
                try expect(body["version"] as? Int == 2 && body["action"] as? String == mode.rawValue &&
                           body["text"] as? String == input, "v2 action/schema")
                return try JSONSerialization.data(withJSONObject: ["version": 2, "candidates":sample])
            }
            let options = try await WritingService(transport: mock).alternatives(for: mode, text: input, configuration: open)
            try expect(options == sample && requestCount == 1, "one batch preserves actual ordered candidate count")
        }
        for config in closedConfigs {
            do {
                _ = try await local.alternatives(for: .general, text: "Fictional sample", configuration: config)
                throw TestFailure.failed("unapproved batch invoked")
            } catch WritingServiceError.cloudUnavailable {}
        }
        let paidBatch = StubTransport { req in
            try expect(req.value(forHTTPHeaderField: "X-AK-Demo-Text") == nil, "paid batch must not falsely attest synthetic text")
            try expect(req.value(forHTTPHeaderField: "X-AK-User-Confirmed") == "yes", "paid batch approval")
            return Data(#"{"version":2,"candidates":["Better fictional sample."]}"#.utf8)
        }
        _ = try await WritingService(transport: paidBatch).alternatives(for: .general, text: "Fiction",
            configuration: WritingConfiguration(bridge: paid, approval: .paidExcerpt, hasFullAccess: true))
        do {
            _ = try await local.alternatives(for: .general, text: String(repeating:"a",count:801), configuration: open)
            throw TestFailure.failed("oversized V2 source accepted")
        } catch WritingServiceError.textTooLong {}
        var failCalls = 0
        let rejected = StubTransport { _ in
            failCalls += 1; throw WritingServiceError.noSuggestions
        }
        do {
            _ = try await WritingService(transport: rejected).alternatives(for: .general, text: "Sample", configuration: open)
            throw TestFailure.failed("failed V2 request produced candidates")
        } catch WritingServiceError.noSuggestions {}
        try expect(failCalls == 1, "V2 error never triggers a second request")
        let slowBatch = StubTransport { _ in
            try await Task.sleep(nanoseconds: 2_000_000_000)
            return Data(#"{"version":2,"candidates":["Late sample."]}"#.utf8)
        }
        let cancelledBatch = Task {
            try await WritingService(transport: slowBatch).alternatives(for: .general, text: "Sample", configuration: open)
        }
        cancelledBatch.cancel()
        do {
            _ = try await cancelledBatch.value
            throw TestFailure.failed("cancelled batch returned late candidates")
        } catch is CancellationError {}
        func batch(_ strings: [String]) throws -> Data {
            try JSONSerialization.data(withJSONObject: ["version": 2, "candidates":strings])
        }
        let ten = (1...10).map { "Fictional option \($0)" }
        try expectResult({ try WritingService.decodeAlternatives(batch(ten), mode: .general, original: "Test") }, equals: ten, "ten real options pass")
        let unicode = try WritingService.decodeAlternatives(
            batch(["FIRST", "ＦＩＲＳＴ", "A family 👩‍👩‍👦 takes a walk.", "Unsafe\u{0000}control"]),
            mode: .general, original: "A fictional story.")
        try expect(unicode == ["FIRST", "A family 👩‍👩‍👦 takes a walk."], "NFKC duplicate filtering, preserve ZWJ, reject C0")
        let mixed = try WritingService.decodeAlternatives(batch(["Sample", " ", "Fictional first", "  fictional FIRST ", "Fictional second"]),
                                                           mode: .general, original: "Sample")
        try expect(mixed == ["Fictional first", "Fictional second"], "distinct original content, no invented fillers")
        try expectResult({ try WritingService.decodeAlternatives(batch(["Story starts. Next part", " Next part\n"]),
                   mode: .continueWriting, original: "Story starts.") }, equals: [" Next part\n"], "suffix only, exact whitespace")
        try expectResult({ try WritingService.decodeAlternatives(batch(["Tiny.", "I am longer than original."]),
                   mode: .shorten, original: "Short story.") }, equals: ["Tiny."], "shorten length")
        try expectResult({ try WritingService.decodeAlternatives(batch(["Tiny.", "I am longer than original."]),
                   mode: .expand, original: "Short story.") }, equals: ["I am longer than original."], "expand length")
        for malformed in [Data(#"{"text":"v1 result"}"#.utf8), Data(#"{"version":3,"candidates":["other"]}"#.utf8),
                          Data(#"{"version":2,"candidates":[1]}"#.utf8), try batch(ten + ["too many"])] {
            do {
                _ = try WritingService.decodeAlternatives(malformed, mode: .general, original: "Original")
                throw TestFailure.failed("invalid batch accepted")
            } catch WritingServiceError.badResponse {}
        }
        do {
            _ = try WritingService.decodeAlternatives(batch(["Original", "  ORIGINAL  "]), mode: .general, original: "Original")
            throw TestFailure.failed("unchanged only batch accepted")
        } catch WritingServiceError.noSuggestions {}
        do {
            _ = try WritingService.decodeAlternatives(batch([String(repeating:"x",count:1_001)]), mode: .general, original: "Original")
            throw TestFailure.failed("overlong candidate")
        } catch WritingServiceError.responseTooLarge {}
        do {
            _ = try WritingService.decodeAlternatives(batch((1...10).map { String(repeating:"🧪",count:998) + "\($0)" }), mode: .general, original: "Original")
            // Exactly under 40k bytes is allowed; explicit over-limit data below.
        } catch WritingServiceError.responseTooLarge { throw TestFailure.failed("valid bounds should pass") }
        do {
            let aggregate = (0..<10).map { String(repeating:"e\u{0301}\u{0301}",count:999) + "\($0)" }
            _ = try WritingService.decodeAlternatives(batch(aggregate), mode: .general, original: "Original")
            throw TestFailure.failed("oversized aggregate accepted")
        } catch WritingServiceError.responseTooLarge {}
        do {
            _ = try WritingService.decodeAlternatives(Data(repeating:1,count:65_537), mode: .general, original: "Original")
            throw TestFailure.failed("oversized response accepted")
        } catch WritingServiceError.responseTooLarge {}

        let malformed = StubTransport { _ in Data(#"{"notText":"oops"}"#.utf8) }
        do {
            _ = try await WritingService(transport: malformed).suggestion(
                for: .rewrite, text: "hello", configuration: open)
            throw TestFailure.failed("malformed response accepted")
        } catch WritingServiceError.badResponse {}
        let oversized = StubTransport { _ in Data(repeating: 0x41, count: 65_537) }
        do {
            _ = try await WritingService(transport: oversized).suggestion(
                for: .rewrite, text: "hello", configuration: open)
            throw TestFailure.failed("oversized response accepted")
        } catch WritingServiceError.responseTooLarge {}
        let tooLong = StubTransport { _ in
            try JSONEncoder().encode(["text": String(repeating: "a", count: 4_001)])
        }
        do {
            _ = try await WritingService(transport: tooLong).suggestion(
                for: .rewrite, text: "hello", configuration: open)
            throw TestFailure.failed("oversized output accepted")
        } catch WritingServiceError.responseTooLarge {}

        let fails = StubTransport { _ in throw WritingServiceError.networkUnavailable }
        let fallback = try await WritingService(transport: fails).suggestion(
            for: .grammar, text: "hello  world", configuration: open)
        try expect(fallback == WritingResult(text: "Hello world", source: .offline),
                   "network failure gives honest offline grammar fallback")
        let slow = StubTransport { _ in
            try await Task.sleep(nanoseconds: 2_000_000_000)
            return Data(#"{"text":"Result"}"#.utf8)
        }
        let task = Task {
            try await WritingService(transport: slow).suggestion(
                for: .grammar, text: "hello", configuration: open)
        }
        task.cancel()
        do {
            _ = try await task.value
            throw TestFailure.failed("cancelled action returned late preview")
        } catch is CancellationError {}
        print("Portable writing tests passed.")
    }
}
