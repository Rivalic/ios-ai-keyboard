import Foundation

/// In-memory text context, available only when the public proxy supplies a
/// genuine document identifier. A missing identity is never replaced by a
/// synthetic UUID or a comparison of text alone.
struct ProxySnapshot: Equatable {
    let document: UUID
    let before: String?
    let after: String?
    let selected: String?

    static func capture(
        document: UUID?,
        readContext: () -> (before: String?, after: String?, selected: String?)
    ) -> ProxySnapshot? {
        guard let document = document else { return nil }
        let context = readContext()
        return ProxySnapshot(
            document: document,
            before: context.before,
            after: context.after,
            selected: context.selected.flatMap { $0.isEmpty ? nil : $0 }
        )
    }
}

#if canImport(ObjectiveC)
enum DocumentIdentity {
    /// UITextDocumentProxy.documentIdentifier is imported as Swift UUID.
    /// On a real iPhone, UIKit supplied nil early in viewDidLoad, trapping
    /// in Foundation's unconditional Objective-C UUID bridge. Calling the
    /// same public Objective-C getter preserves its actual nullable result.
    /// NSObjectProtocol also supports host proxies backed by NSProxy.
    static func read(from proxy: NSObjectProtocol) -> UUID? {
        let getter = NSSelectorFromString("documentIdentifier")
        guard proxy.responds(to: getter),
              let identifier = proxy.perform(getter)?.takeUnretainedValue() as? NSUUID
        else { return nil }
        return identifier as UUID
    }
}
#endif


/// Pure, testable decision for one chosen cloud alternative. A continuation
/// has an empty deletion range and is valid only at an unselected visible end.
struct CandidateEditPlan {
    let anchor: ProxySnapshot
    let source: String
    let original: String
    let replacement: String
    let appendOnly: Bool

    static func select(anchor: ProxySnapshot, current: ProxySnapshot?, source: String,
                       candidates: [String], index: Int, appendOnly: Bool) -> Self? {
        guard current == anchor, candidates.indices.contains(index), !source.isEmpty else { return nil }
        let candidate = candidates[index]
        guard !candidate.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              candidate != source, candidate.count <= 1_000, candidate.utf8.count <= 5_000 else { return nil }
        if appendOnly {
            guard anchor.selected == nil, anchor.after?.isEmpty != false,
                  anchor.before?.hasSuffix(source) == true else { return nil }
            return Self(anchor: anchor, source: source, original: "", replacement: candidate, appendOnly: true)
        }
        if let selection = anchor.selected {
            guard selection == source else { return nil }
        } else {
            guard anchor.before?.hasSuffix(source) == true else { return nil }
        }
        return Self(anchor: anchor, source: source, original: source, replacement: candidate, appendOnly: false)
    }

    /// Never remove anything except the inserted alternative. If the host
    /// withholds the actual joined tail (e.g. its context window is too short),
    /// continuation Undo is unavailable rather than blindly deleting.
    func canRememberUndo(current: ProxySnapshot?) -> Bool {
        guard let current = current, current.document == anchor.document,
              current.selected == nil, let before = current.before else { return false }
        if appendOnly {
            // Combining marks/ZWJ can make the last source character and
            // first suffix characters form a single grapheme. UIKit deletion
            // would then risk removing original text. Explicitly disable Undo.
            return current.after == anchor.after &&
                (source + replacement).count == source.count + replacement.count &&
                before.hasSuffix(source + replacement) && before.hasSuffix(replacement) &&
                String(before.dropLast(replacement.count)).hasSuffix(source)
        }
        return before.hasSuffix(replacement)
    }
}
