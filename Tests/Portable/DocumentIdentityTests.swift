import Foundation

private enum DocumentTestFailure: Error { case failed(String) }
private func require(_ condition: @autoclosure () -> Bool, _ label: String) throws {
    guard condition() else { throw DocumentTestFailure.failed(label) }
}

#if canImport(ObjectiveC)
private final class MockDocumentProxy: NSObject {
    var identifier: AnyObject?
    @objc func documentIdentifier() -> AnyObject? { identifier }
}
#endif

@main
struct DocumentIdentityTests {
    static func main() throws {
        // Startup/unavailable identity must not even read text context.
        var reads = 0
        func snapshot(_ id: UUID?) -> ProxySnapshot? {
            ProxySnapshot.capture(document: id) {
                reads += 1
                return ("hello", "", "")
            }
        }
        try require(snapshot(nil) == nil && reads == 0,
                    "no document: no capture, no access to user text")

        let firstID = UUID()
        let secondID = UUID()
        let first = snapshot(firstID)
        try require(first?.document == firstID && first?.selected == nil && reads == 1,
                    "available identity captures context and normalizes empty selection")
        try require(snapshot(firstID) == first, "same live document and context")
        try require(snapshot(secondID) != first, "same text in a different document is not the same target")
        try require(snapshot(nil) != first && reads == 3,
                    "missing identity invalidates previous anchor and reads no text")
        try require(snapshot(secondID)?.document == secondID, "capture can recover when the host reconnects")

        // Alternative selection and continuation plan regressions.
        let selected = ProxySnapshot(document: firstID, before: "Earlier ", after: " Elsewhere", selected: "Fictional text.")
        let alternatives = ["First replacement.", "Second replacement."]
        let chosen = CandidateEditPlan.select(anchor: selected, current: selected, source: "Fictional text.",
                                                candidates: alternatives, index: 1, appendOnly: false)
        try require(chosen?.original == "Fictional text." && chosen?.replacement == alternatives[1],
                    "applies exactly selected candidate, never a different row")
        try require(CandidateEditPlan.select(anchor: selected, current: selected, source: "Fictional text.",
                    candidates: alternatives, index: 2, appendOnly: false) == nil, "invalid row rejected")
        try require(CandidateEditPlan.select(anchor: selected, current: nil, source: "Fictional text.",
                    candidates: alternatives, index: 0, appendOnly: false) == nil, "missing identity rejects apply")
        let cursor = ProxySnapshot(document: firstID, before: "Earlier Fictional text.", after: nil, selected: nil)
        let suffix = " Then more.\n"
        let continuation = CandidateEditPlan.select(anchor: cursor, current: cursor, source: "Fictional text.",
                                                   candidates: [suffix], index: 0, appendOnly: true)
        try require(continuation?.original == "" && continuation?.replacement == suffix,
                    "continuation is empty deletion range with exact suffix")
        let appended = ProxySnapshot(document: firstID, before: "Earlier Fictional text." + suffix, after: nil, selected: nil)
        try require(continuation?.canRememberUndo(current: appended) == true, "undo records only appended suffix")
        try require(continuation?.canRememberUndo(current: ProxySnapshot(document: firstID, before: suffix, after: nil, selected: nil)) == false,
                    "undo fails closed without original visible passage")
        try require(continuation?.canRememberUndo(current: ProxySnapshot(document: secondID, before: appended.before, after: nil, selected: nil)) == false,
                    "different document rejects undo")
        let combiningCursor = ProxySnapshot(document: firstID, before: "Cafe", after: nil, selected: nil)
        let combiningSuffix = "\u{0301} outside."
        let combining = CandidateEditPlan.select(anchor: combiningCursor, current: combiningCursor,
            source: "Cafe", candidates: [combiningSuffix], index: 0, appendOnly: true)
        let combiningAfter = ProxySnapshot(document: firstID, before: "Cafe" + combiningSuffix, after: nil, selected: nil)
        try require(combining != nil && combining?.canRememberUndo(current: combiningAfter) == false,
                    "append may join graphemes but undo must not remove the original")
        try require(CandidateEditPlan.select(anchor: selected, current: selected, source: "Fictional text.",
                    candidates: [suffix], index: 0, appendOnly: true) == nil, "continue cannot replace selection")
        let inside = ProxySnapshot(document: firstID, before: "Fictional text.", after: "more", selected: nil)
        try require(CandidateEditPlan.select(anchor: inside, current: inside, source: "Fictional text.",
                    candidates: [suffix], index: 0, appendOnly: true) == nil, "do not continue into existing text")
        try require(CandidateEditPlan.select(anchor: cursor, current: inside, source: "Fictional text.",
                    candidates: [suffix], index: 0, appendOnly: true) == nil, "changed cursor prevents continuation")

        #if canImport(ObjectiveC)
        let proxy = MockDocumentProxy()
        try require(DocumentIdentity.read(from: proxy) == nil,
                    "nullable Objective-C getter during startup does not trap")
        proxy.identifier = firstID as NSUUID
        try require(DocumentIdentity.read(from: proxy) == firstID,
                    "non-null NSUUID safely converts to Swift UUID")
        proxy.identifier = nil
        try require(DocumentIdentity.read(from: proxy) == nil,
                    "detached proxy loses identity without reusing stale UUID")
        proxy.identifier = "invalid identifier" as NSString
        try require(DocumentIdentity.read(from: proxy) == nil,
                    "wrong Objective-C return type fails closed")
        try require(DocumentIdentity.read(from: NSObject()) == nil,
                    "missing public getter fails closed")
        proxy.identifier = secondID as NSUUID
        try require(DocumentIdentity.read(from: proxy) == secondID,
                    "reconnected host provides its real new identity")
        print("Objective-C nullable document identifier regression tests passed.")
        #else
        print("Objective-C runtime tests require macOS/iOS; not run on this platform.")
        #endif
        print("Document snapshot regression tests passed.")
    }
}
