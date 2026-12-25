import Foundation

/// A local suggestion describes the edit; it never edits the host document.
struct KeyboardSuggestion: Equatable {
    enum Kind: Equatable {
        /// Replace only the exact captured trailing prefix, not preceding words.
        case completion
        /// Insert a new word (adding a separator if necessary).
        case nextWord
    }

    let text: String
    let kind: Kind
    let replacementPrefix: String
}

/// Small, deterministic English writing assistance. No network, personal dictionary,
/// model downloads or typed-text persistence. This is deliberately not an LLM.
struct AIEngine {
    // Ordered by approximate utility rather than by random Set iteration.
    // These general-purpose words are bundled, not learned from user typing.
    private static let lexicon = (
        "the to and a of in is it you that for I we are with on have not as this " +
        "be at by from or an they your was my can all will one would there " +
        "what so up out if about who get which when make like time just know " +
        "take people into good some could them see other than then now look " +
        "only come work also need think back want use first well way even new " +
        "these give day most us hello help here hey how hope home happy thanks " +
        "thank today tomorrow together world writing write writer written " +
        "keyboard message messages meeting morning afternoon evening night " +
        "please project really review ready reply remember reason research " +
        "professional personal information important improve interest interesting " +
        "language learning learn life love live little long later let " +
        "quick question questions answer available around another anything " +
        "something everything everyone someone anyone better best because before " +
        "between believe being both bring business build building " +
        "great grammar going gone getting group growth plan planning " +
        "clear clarify clarity clean simple service support send sentence " +
        "short should show share change check choose communication communicate " +
        "complete continue conversation creative create current " +
        "under understand understanding university using useful update " +
        "different design detail develop development developer direct " +
        "email example excellent experience explain explore effective " +
        "feel find fine follow friend free full future " +
        "honest helpful high idea ideas include issue information " +
        "maybe mean meaningful meet method month more much " +
        "next news nice note number open option order " +
        "positive possible practical prefer process progress prove provide " +
        "response result right real request respect return " +
        "safe secure security solution start still stop story study student " +
        "sure system talk team tell test text think thought translate " +
        "translation true trust try understand until very version view " +
        "week welcome where why while which without words word would yes " +
        "yesterday you're we've don't can't I'll I'm"
    ).split(separator: " ").map(String.init)

    private static let next: [String: [String]] = [
        "i": ["am", "have", "will", "can", "think"],
        "you": ["are", "can", "have", "will"],
        "we": ["are", "can", "will", "have"],
        "they": ["are", "have", "will", "can"],
        "it": ["is", "was", "will", "has"],
        "is": ["the", "a", "not", "very"],
        "are": ["the", "you", "we", "going"],
        "the": ["first", "best", "new", "next", "same"],
        "this": ["is", "will", "has", "can"],
        "that": ["is", "was", "will", "would"],
        "to": ["be", "the", "do", "make", "see"],
        "for": ["the", "you", "a", "this"],
        "of": ["the", "a", "this", "your"],
        "in": ["the", "a", "this", "my"],
        "and": ["the", "I", "you", "then"],
        "with": ["the", "you", "a", "my"],
        "please": ["let", "send", "check", "help"],
        "thank": ["you"],
        "thanks": ["for", "again"],
        "hello": ["there", "everyone", "world"],
        "good": ["morning", "afternoon", "evening", "night"],
        "how": ["are", "can", "do", "is"],
        "can": ["you", "I", "we", "be"],
        "let": ["me", "us"],
        "hope": ["you", "this", "to"],
        "have": ["a", "been", "to", "the"],
        "will": ["be", "do", "have", "go"],
        "would": ["like", "be", "you", "have"],
        "need": ["to", "a", "your", "the"],
        "want": ["to", "a", "the"]
    ]

    private static let phrases: [String: [String]] = [
        "how are": ["you"],
        "thank you": ["for", "again"],
        "i am": ["happy", "ready", "sorry", "writing"],
        "i will": ["be", "do", "send", "try"],
        "can you": ["help", "please", "tell", "send"],
        "would you": ["like", "please", "prefer"],
        "let me": ["know", "check", "explain"],
        "i hope": ["you", "this"],
        "good to": ["see", "hear", "know"]
    ]

    func suggestions(for context: String) -> [KeyboardSuggestion] {
        // Bound work even when a host returns an unusually long context.
        let recent = String(context.suffix(480))
        let prefix = String(recent.reversed().prefix(while: Self.isWordCharacter).reversed())
        let prior = String(recent.dropLast(prefix.count))
        if !prefix.isEmpty {
            guard prefix.utf8.count <= 80 else { return [] }
            let lower = prefix.lowercased()
            // Contextual candidates come first, then the ordered general list.
            let candidates = nextCandidates(in: prior) + Self.lexicon
            let completions = unique(candidates).filter {
                $0.lowercased().hasPrefix(lower) && $0.count > prefix.count
            }.prefix(3).map { candidate in
                // Keep exact typed capitalization and graphemes. The view may append
                // just this suffix; it should never delete a previous complete word.
                let suffix = String(candidate.dropFirst(prefix.count))
                return KeyboardSuggestion(text: prefix + suffix, kind: .completion,
                                          replacementPrefix: prefix)
            }
            if !completions.isEmpty { return Array(completions) }
            // Don't guess after an unknown/incomplete word. A known full word can
            // receive next-word suggestions without replacing that word.
            let known = Self.lexicon.contains { $0.lowercased() == lower } || Self.next[lower] != nil
            guard known else { return [] }
        }
        return unique(nextCandidates(in: recent)).prefix(3).map {
            KeyboardSuggestion(text: $0, kind: .nextWord, replacementPrefix: "")
        }
    }

    private func nextCandidates(in text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed.last.map({ ".!?".contains($0) }) == true {
            return ["I", "The", "It"]
        }
        let tokens = trimmed.split(whereSeparator: { !Self.isWordCharacter($0) })
            .map { $0.lowercased() }
        var candidates: [String] = []
        if tokens.count >= 2 {
            candidates += Self.phrases[tokens.suffix(2).joined(separator: " ")] ?? []
        }
        if let last = tokens.last { candidates += Self.next[last] ?? [] }
        return candidates.isEmpty ? ["the", "and", "to"] : candidates
    }

    private func unique(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0.lowercased()).inserted }
    }

    private static func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "'" || character == "’"
    }

    /// Basic, conservative English typography: repeated interior spaces and
    /// ASCII lowercase at sentence starts only. No broad spelling/grammar claims.
    /// A UI should show the exact result as a preview before any replacement.
    func grammarCorrected(_ text: String) -> String {
        guard !text.isEmpty else { return text }
        var corrected = text.replacingOccurrences(
            of: #"([^\s]) {2,}(?=[^\s])"#, with: "$1 ",
            options: .regularExpression)
        guard let expression = try? NSRegularExpression(
            pattern: #"(^[ \t]*|[.!?][ \t]+)([a-z])"#
        ) else { return corrected }

        // Capture ranges against the original string, then rebuild from UTF-16
        // ranges in reverse to avoid invalidating preceding offsets.
        let original = corrected
        let matches = expression.matches(
            in: original, range: NSRange(original.startIndex..., in: original))
        let mutable = NSMutableString(string: original)
        for match in matches.reversed() {
            let letterRange = match.range(at: 2)
            guard let range = Range(letterRange, in: original) else { continue }
            if match.range(at: 1).location > 0,
               Self.followsCommonAbbreviation(original, location: letterRange.location) {
                continue
            }
            mutable.replaceCharacters(in: letterRange, with: String(original[range]).uppercased())
        }
        corrected = mutable as String
        return corrected
    }

    private static func followsCommonAbbreviation(_ text: String, location: Int) -> Bool {
        let previous = (text as NSString).substring(to: location)
            .trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let abbreviations = ["mr.", "mrs.", "ms.", "dr.", "prof.", "e.g.", "i.e.", "vs.", "etc."]
        return abbreviations.contains { abbreviation in
            guard previous.hasSuffix(abbreviation) else { return false }
            let prefix = previous.dropLast(abbreviation.count)
            return prefix.isEmpty || prefix.last?.isLetter == false
        }
    }
}
