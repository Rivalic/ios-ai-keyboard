import UIKit

private enum EditTargetKind {
    case selection
    case suffix
}

private struct EditTarget {
    let anchor: ProxySnapshot
    let original: String
    let kind: EditTargetKind
}

private struct SuggestionProposal {
    let label: String
    let target: EditTarget
    let replacement: String
}

private struct UndoEdit {
    let target: EditTarget
    let original: String
}

private enum CloudOperation {
    case single(WritingAction, String?)
    case alternatives(RewriteMode)
}

private struct CloudRequest {
    let target: EditTarget
    let operation: CloudOperation
    let bridge: BridgeConfiguration
}

private enum CloudResponse {
    case single(WritingResult)
    case alternatives([String])
}

private struct ToolChoice {
    let title: String
    let value: String
}

private enum WritingPanel {
    case none
    case setup, pairing(BridgeTransfer)
    case choices(target: EditTarget, action: WritingAction, options: [ToolChoice])
    case confirm(CloudRequest)
    case loading(CloudRequest, UUID)
    case candidates(request: CloudRequest, options: [String])
    case candidatePreview(request: CloudRequest, options: [String], index: Int)
    case preview(target: EditTarget, replacement: String)
    case message

    var anchor: ProxySnapshot? {
        switch self {
        case .choices(let target, _, _), .preview(let target, _): return target.anchor
        case .confirm(let request), .loading(let request, _), .candidates(let request, _), .candidatePreview(let request, _, _):
            return request.target.anchor
        case .none, .message, .setup, .pairing: return nil
        }
    }
}

final class KeyboardViewController: UIInputViewController {
    private let engine = AIEngine()
    private let settings = KeyboardSettingsManager.shared
    private let feedback = UIImpactFeedbackGenerator(style: .light)
    private var keyboardView: KeyboardView!
    private var heightConstraint: NSLayoutConstraint?
    private var lastSnapshot: ProxySnapshot?
    private var proposals: [SuggestionProposal] = []
    private var undoEdit: UndoEdit?
    private var writingPanel: WritingPanel = .none
    private var requestTask: Task<Void, Never>?
    private var mutatingDocument = false
    private var isKeyboardActive = false

    override func loadView() {
        let keyboard = KeyboardView()
        keyboardView = keyboard
        keyboard.delegate = self
        view = keyboard
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        // The system decides width and its required height constraints win.
        // A lower-priority preferred height permits iPad/landscape resizing.
        let preferredHeight = keyboardView.heightAnchor.constraint(equalToConstant: 300)
        preferredHeight.priority = .defaultHigh
        preferredHeight.isActive = true
        heightConstraint = preferredHeight
        // UIKit can load an input view before the host has a document.
        // Render normal keys first; do not query document identity here.
        updateAppearance()
        renderUnavailableContext()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        isKeyboardActive = true
        refresh()
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Some host apps attach the text proxy only after appearance.
        isKeyboardActive = true
        refresh()
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let preferred: CGFloat = traitCollection.verticalSizeClass == .compact ? 240 : 300
        if heightConstraint?.constant != preferred { heightConstraint?.constant = preferred }
        updateTraits()
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        isKeyboardActive = false
        // iOS may keep this extension alive after dismissal. Do not keep
        // the typed context, preview or async request after it leaves view.
        clearPanel()
        proposals.removeAll()
        undoEdit = nil
        lastSnapshot = nil
        keyboardView.updateSuggestions([])
    }

    override func textWillChange(_ textInput: UITextInput?) {
        super.textWillChange(textInput)
        if isViewLoaded && isKeyboardActive && !mutatingDocument { updateTraits() }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        if isViewLoaded && isKeyboardActive && !mutatingDocument { contextDidChange() }
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        if isViewLoaded && isKeyboardActive && !mutatingDocument { contextDidChange() }
    }

    private func capture() -> ProxySnapshot? {
        guard isKeyboardActive else { return nil }
        let proxy = textDocumentProxy
        // The imported UUID getter is declared non-nullable, but a host can
        // temporarily return nil. Read the public Objective-C getter safely.
        // No identity means no context reads, no suggestions and no edits.
        return ProxySnapshot.capture(document: DocumentIdentity.read(from: proxy)) {
            (proxy.documentContextBeforeInput, proxy.documentContextAfterInput, proxy.selectedText)
        }
    }

    private var supportsWriting: Bool {
        guard isKeyboardActive else { return false }
        let proxy = textDocumentProxy
        guard !(proxy.isSecureTextEntry ?? false) else { return false }
        // Never offer remote writing in structured or credential-like fields.
        if proxy.textContentType == UITextContentType.password || proxy.textContentType == UITextContentType.newPassword ||
            proxy.textContentType == UITextContentType.oneTimeCode || proxy.textContentType == UITextContentType.creditCardNumber ||
            proxy.textContentType == UITextContentType.telephoneNumber || proxy.textContentType == UITextContentType.emailAddress {
            return false
        }
        switch proxy.keyboardType ?? .default {
        case .default, .asciiCapable, .twitter, .webSearch:
            return true
        default:
            return false
        }
    }

    private func updateTraits() {
        guard isViewLoaded, isKeyboardActive else { return }
        let proxy = textDocumentProxy
        let returnEnabled = !(proxy.enablesReturnKeyAutomatically ?? false) || proxy.hasText
        keyboardView.updateInputTraits(type: proxy.keyboardType ?? .default,
                                       returnKey: proxy.returnKeyType ?? .default,
                                       returnEnabled: returnEnabled,
                                       needsGlobe: needsInputModeSwitchKey)
    }

    private func contextDidChange() {
        let current = capture()
        if let anchor = writingPanel.anchor, anchor != current {
            clearPanel()
            refresh(snapshot: current, status: "Text changed. Start the writing action again.")
            return
        }
        refresh(snapshot: current)
    }

    private func updateAppearance() {
        keyboardView.updateAppearance(dark: settings.isDarkMode, accent: settings.selectedAccent)
        keyboardView.clicksEnabled = settings.keyClickSound
    }

    private func renderUnavailableContext(status: String? = nil) {
        // Fail closed for contextual actions, without affecting direct typing.
        // In particular, never create a synthetic document UUID or retain a
        // preview/undo record when the real document identity is unavailable.
        // Connection setup reads no document and remains available before a host attaches.
        switch writingPanel { case .setup, .pairing: break; default: clearPanel() }
        proposals.removeAll()
        undoEdit = nil
        if lastSnapshot != nil { keyboardView.resetShift() }
        lastSnapshot = nil
        keyboardView.updateAutomaticShift(false)
        keyboardView.updateTools(grammar: false, advanced: false, undoAvailable: false)
        keyboardView.updateSuggestions([], status: status ?? "Type freely")
    }

    private func refresh(status: String? = nil) {
        guard isViewLoaded, isKeyboardActive, !mutatingDocument else { return }
        refresh(snapshot: capture(), status: status)
    }

    private func refresh(snapshot: ProxySnapshot?, status: String? = nil) {
        guard isViewLoaded, isKeyboardActive, !mutatingDocument else { return }
        updateTraits()
        updateAppearance()
        guard let now = snapshot else {
            renderUnavailableContext(status: status)
            return
        }
        let previous = lastSnapshot
        if previous?.document != now.document {
            keyboardView.resetShift()
            undoEdit = nil
        }
        if let undo = undoEdit, undo.target.anchor != now { undoEdit = nil }
        keyboardView.updateTools(grammar: supportsWriting && settings.enableGrammarCheck,
                                 advanced: supportsWriting && settings.enableTextGeneration,
                                 undoAvailable: undoEdit != nil)
        if now != previous { updateCapitalization(for: now) }
        lastSnapshot = now

        if let status = status {
            proposals.removeAll()
            keyboardView.updateSuggestions([], status: status)
        } else {
            rebuildSuggestions(for: now)
        }
    }

    private func updateCapitalization(for snapshot: ProxySnapshot) {
        guard settings.autoCapitalization, supportsWriting else {
            keyboardView.updateAutomaticShift(false)
            return
        }
        let preceding = snapshot.before
        let needed: Bool
        switch textDocumentProxy.autocapitalizationType ?? .sentences {
        case .none: needed = false
        case .allCharacters: needed = true
        case .words: needed = !textDocumentProxy.hasText || preceding?.last?.isWhitespace == true
        case .sentences:
            if !textDocumentProxy.hasText {
                needed = true
            } else if let preceding = preceding, !preceding.isEmpty,
                      preceding.last?.isNewline == true {
                needed = true
            } else if let preceding = preceding, preceding.last?.isWhitespace == true {
                let last = preceding.trimmingCharacters(in: .whitespacesAndNewlines).last
                needed = last.map { ".!?".contains($0) } ?? true
            } else {
                needed = false
            }
        @unknown default: needed = false
        }
        keyboardView.updateAutomaticShift(needed)
    }

    // MARK: - Local suggestions

    private func isWordCharacter(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "'" || character == "’"
    }

    private func rebuildSuggestions(for snapshot: ProxySnapshot) {
        proposals.removeAll()
        guard supportsWriting, settings.enablePredictions || settings.enableAutocomplete else {
            keyboardView.updateSuggestions([], status: "Type freely")
            return
        }
        guard snapshot.selected == nil else {
            keyboardView.updateSuggestions([], status: "Select Improve or a writing tool")
            return
        }
        // We never guess completion at a cursor within an existing word.
        guard snapshot.after?.first.map({ isWordCharacter($0) }) != true else {
            keyboardView.updateSuggestions([], status: "Move to the end of a word for suggestions")
            return
        }
        guard let preceding = snapshot.before ?? (textDocumentProxy.hasText ? nil : "") else {
            keyboardView.updateSuggestions([], status: "No context available")
            return
        }

        let trailing = snapshot.after?.first
        // Leave existing separators and punctuation alone.
        let spaceAfter = trailing.map { !$0.isWhitespace && !$0.isPunctuation } ?? true
        let ending = spaceAfter ? " " : ""
        for suggestion in engine.suggestions(for: preceding) {
            guard !suggestion.text.isEmpty, suggestion.text.count <= 120 else { continue }
            switch suggestion.kind {
            case .completion:
                guard settings.enableAutocomplete, !suggestion.replacementPrefix.isEmpty,
                      preceding.hasSuffix(suggestion.replacementPrefix) else { continue }
                let prefix = suggestion.replacementPrefix
                // The engine preserves exact typed graphemes, so a genuine
                // completion inserts only what's missing, with zero deletes.
                if suggestion.text.hasPrefix(prefix) {
                    let remainder = String(suggestion.text.dropFirst(prefix.count))
                    let insertion = remainder + ending
                    if !insertion.isEmpty {
                        proposals.append(SuggestionProposal(label: suggestion.text,
                            target: EditTarget(anchor: snapshot, original: "", kind: .suffix),
                            replacement: insertion))
                    }
                } else {
                    // A future explicit correction is allowed only for the
                    // exact prefix that we can verify in this document.
                    proposals.append(SuggestionProposal(label: suggestion.text,
                        target: EditTarget(anchor: snapshot, original: prefix, kind: .suffix),
                        replacement: suggestion.text + ending))
                }

            case .nextWord:
                guard settings.enablePredictions, suggestion.replacementPrefix.isEmpty else { continue }
                let separator = preceding.last.map { !$0.isWhitespace } == true ? " " : ""
                let insertion = separator + suggestion.text + ending
                // Never erase a preceding completed word when predicting the next.
                proposals.append(SuggestionProposal(label: suggestion.text,
                    target: EditTarget(anchor: snapshot, original: "", kind: .suffix),
                    replacement: insertion))
            }
        }
        proposals = Array(proposals.prefix(3))
        keyboardView.updateSuggestions(proposals.map { $0.label })
    }

    // MARK: - Writing tool state and privacy gates

    private func targetForWriting(appendOnly: Bool = false) -> EditTarget? {
        guard supportsWriting, let snapshot = capture() else { return nil }
        if appendOnly, snapshot.selected != nil || snapshot.after?.isEmpty == false { return nil }
        if let selection = snapshot.selected {
            // Do not silently truncate a selection; the reviewed text must
            // be exactly what is sent and exactly what may be replaced.
            guard selection.count <= 800, selection.utf8.count <= 3_000,
                  !selection.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return nil
            }
            return EditTarget(anchor: snapshot, original: selection, kind: .selection)
        }

        guard let before = snapshot.before, !before.isEmpty,
              snapshot.after?.first.map({ isWordCharacter($0) }) != true else { return nil }

        // In the absence of a selection, propose only the visible current
        // paragraph tail (max 220 graphemes). The exact suffix is previewed
        // before sending or applying; the host may not expose an entire draft.
        let line = String(before.reversed().prefix(while: { !$0.isNewline }).reversed())
        var suffix = String(line.suffix(220))
        if suffix.count < line.count {
            // Drop a possibly clipped initial word from the bounded suffix.
            if let boundary = suffix.firstIndex(where: { $0.isWhitespace }) {
                suffix = String(suffix[suffix.index(after: boundary)...])
            } else { return nil }
        }
        while suffix.first?.isWhitespace == true { suffix.removeFirst() }
        guard !suffix.isEmpty, suffix.utf8.count <= 3_000, before.hasSuffix(suffix) else { return nil }
        return EditTarget(anchor: snapshot, original: suffix, kind: .suffix)
    }

    private func actionTitle(_ action: WritingAction) -> String {
        switch action {
        case .grammar: return "Improve"
        case .rewrite: return "Rewrite"
        case .tone: return "Change tone"
        case .translate: return "Translate"
        }
    }

    private func message(_ title: String, _ body: String) {
        requestTask?.cancel()
        requestTask = nil
        writingPanel = .message
        keyboardView.showPanel(title: title, body: body, actions: ["Back to keyboard"])
    }

    private func clearPanel() {
        requestTask?.cancel()
        requestTask = nil
        writingPanel = .none
        keyboardView.showKeys()
    }

    private func preview(target: EditTarget, replacement: String, source: String) {
        guard capture() == target.anchor else {
            message("Text changed", "No suggestion was applied. Start again from the current selection.")
            return
        }
        guard replacement != target.original else {
            message(source, "No changes suggested. Nothing was replaced.")
            return
        }
        guard !replacement.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              replacement.count <= 1_000, replacement.utf8.count <= 5_000 else {
            message("No usable suggestion", "The result was empty or too long. No text was changed.")
            return
        }
        writingPanel = .preview(target: target, replacement: replacement)
        keyboardView.showPanel(title: source,
            body: "Original text:\n\(target.original)\n\nSuggested text:\n\(replacement)\n\nApply only if this suggestion is right for you.",
            actions: ["Apply", "Cancel"])
    }

    private func configuredBridge() -> BridgeConfiguration? {
        guard isKeyboardActive, hasFullAccess else { return nil }
        return BridgeVault.read()
    }

    private func showSetup(status: String? = nil) {
        clearPanel()
        writingPanel = .setup
        let saved = BridgeVault.read()
        let current = saved.map { "\($0.endpoint.absoluteString)\n\($0.mode.label)" } ?? "Not connected."
        keyboardView.showPanel(title: "Gemini setup",
            body: [status, current, "In AI Keyboard → Settings, save your bridge, then copy setup. Paste only the setup you just copied from your own app. This action does not send any typing."].compactMap { $0 }.joined(separator: "\n\n"),
            actions: ["Paste setup", "Disconnect", "Back"])
    }

    /// Called only by the visibly labeled Paste setup button. iOS may ask for
    /// paste permission. Never read ordinary text, poll, or paste into a field.
    private func pasteSetup() {
        guard isKeyboardActive, hasFullAccess else {
            showSetup(status: "Allow Full Access in iOS Settings to connect."); return
        }
        let pb = UIPasteboard.general
        let stamp = pb.changeCount
        guard let data = pb.data(forPasteboardType: BridgeTransfer.pasteType),
              let transfer = BridgeTransfer.read(data) else {
            showSetup(status: "No current setup found. Copy again in the app and allow paste if iOS asks."); return
        }
        // Only clear the same inspected credential item, not newer clipboard contents.
        if pb.changeCount == stamp { pb.items = [] }
        writingPanel = .pairing(transfer)
        let bridge = transfer.configuration
        keyboardView.showPanel(title: "Connect this keyboard?",
            body: "\(bridge.endpoint.absoluteString)\n\(bridge.mode.label)\n\nOnly connect a bridge you trust. Future requests send the exact excerpt you approve to this bridge and Google Gemini. Connecting now sends nothing.",
            actions: ["Connect", "Cancel"])
    }

    private func beginCloud(target: EditTarget, action: WritingAction, parameter: String? = nil) {
        beginCloud(target: target, operation: .single(action, parameter))
    }

    private func beginCloud(target: EditTarget, operation: CloudOperation) {
        guard capture() == target.anchor, supportsWriting else {
            message("Text changed", "Choose the writing action again in the current text field.")
            return
        }
        guard settings.enableTextGeneration, let bridge = configuredBridge() else {
            message("Optional AI is not connected",
                    "Improve is offline. To use Gemini Rewrite, enable Full Access, copy setup in the companion app’s Settings, and tap Setup → Paste setup on this keyboard. No text was sent.")
            return
        }
        let request = CloudRequest(target: target, operation: operation, bridge: bridge)
        writingPanel = .confirm(request)
        let description: String
        switch operation {
        case .single(let action, let parameter):
            let parameterText = parameter.map { "\nOption: \($0)" } ?? ""
            description = actionTitle(action) + parameterText
        case .alternatives(let mode):
            description = "\(mode.title) • up to 10 distinct suggestions in one request." +
                (mode.appendOnly ? "\nYou will append only the selected continuation." : "")
        }
        let isDemo = bridge.mode == .demo
        let notice = isDemo
            ? "Free demo: only made-up, non-sensitive sample text. Google may use it to improve products and human reviewers may see it. Confirm this is fictional and contains no personal, sensitive or confidential information."
            : "Paid API mode: send only text you are authorized to share with this bridge and Google Gemini. Never send passwords or secrets."
        keyboardView.showPanel(title: isDemo ? "Send fictional sample?" : "Send excerpt to Gemini?",
            body: "Action: \(description)\nDestination: \(bridge.endpoint.absoluteString) → Google Gemini\n\n\(notice)\n\nExact text:\n\(target.original)\n\nYou can review or discard the result before replacing anything.",
            actions: [isDemo ? "Fictional • send" : "Send excerpt", "Cancel"])
    }

    private func send(_ request: CloudRequest) {
        // This is the only network-entry path, reachable after the visible
        // confirmation button. Revalidate consent, exact endpoint, Full Access
        // and the current field immediately before sending.
        guard supportsWriting, settings.enableTextGeneration, capture() == request.target.anchor,
              configuredBridge() == request.bridge else {
            message("Request cancelled", "The text, access permission or endpoint setting changed. No text was sent by this action.")
            return
        }
        let token = UUID()
        writingPanel = .loading(request, token)
        let loadingMessage: String
        switch request.operation {
        case .single: loadingMessage = "Waiting for Gemini. Your text will not be replaced."
        case .alternatives: loadingMessage = "Gemini is creating up to 10 distinct suggestions in one request. This can take a few seconds. Cancel at any time. Your text will not be replaced."
        }
        keyboardView.showPanel(title: "Preparing suggestions", body: loadingMessage,
                               actions: ["Cancel"])
        let configuration = WritingConfiguration(bridge: request.bridge,
            approval: request.bridge.mode == .demo ? .syntheticDemo : .paidExcerpt,
            hasFullAccess: hasFullAccess)
        requestTask = Task { [weak self] in
            guard !Task.isCancelled, self?.requestStillMatches(request) == true else {
                if let self = self, case .loading(_, let active) = self.writingPanel, active == token {
                    self.message("Request cancelled", "The original field or writing permission changed before sending.")
                }
                return
            }
            do {
                let response: CloudResponse
                switch request.operation {
                case .single(let action, let parameter):
                    response = .single(try await WritingService().suggestion(for: action,
                        text: request.target.original, parameter: parameter, configuration: configuration))
                case .alternatives(let mode):
                    response = .alternatives(try await WritingService().alternatives(for: mode,
                        text: request.target.original, configuration: configuration))
                }
                guard !Task.isCancelled, let self = self,
                      case .loading(_, let active) = self.writingPanel, active == token else { return }
                self.requestTask = nil
                guard self.requestStillMatches(request) else {
                    self.message("Request discarded", "The text or access setting changed. No edit was applied.")
                    return
                }
                switch (request.operation, response) {
                case (.single(let action, _), .single(let result)):
                    let label = result.source == .offline ? "Basic improvement (offline)" : "\(self.actionTitle(action)) preview"
                    self.preview(target: request.target, replacement: result.text, source: label)
                case (.alternatives, .alternatives(let options)):
                    self.showCandidates(request: request, options: options)
                default:
                    self.message("No suggestion received", "The response did not match this writing action.")
                }
            } catch {
                guard !Task.isCancelled, let self = self,
                      case .loading(_, let active) = self.writingPanel, active == token else { return }
                self.requestTask = nil
                let detail = (error as? WritingServiceError)?.errorDescription ?? "The writing service was unavailable."
                self.message("No suggestion received", detail + " No text was changed.")
            }
        }
    }


    private func requestStillMatches(_ request: CloudRequest) -> Bool {
        supportsWriting && settings.enableTextGeneration &&
            capture() == request.target.anchor && configuredBridge() == request.bridge
    }

    private func showCandidates(request: CloudRequest, options: [String]) {
        guard requestStillMatches(request), case .alternatives(let mode) = request.operation else {
            message("Suggestions discarded", "The field, access permission or writing setup changed. Start again."); return
        }
        guard !options.isEmpty else { message("No distinct suggestions", "Try a shorter excerpt or another mode."); return }
        writingPanel = .candidates(request: request, options: options)
        keyboardView.showCandidates(title: "\(mode.title) · \(options.count) suggestion\(options.count == 1 ? "" : "s")",
                                    original: request.target.original, candidates: options, appendOnly: mode.appendOnly)
    }

    private func previewCandidate(request: CloudRequest, options: [String], index: Int) {
        guard requestStillMatches(request), case .alternatives(let mode) = request.operation,
              let plan = CandidateEditPlan.select(anchor: request.target.anchor, current: capture(),
                  source: request.target.original, candidates: options, index: index, appendOnly: mode.appendOnly) else {
            message("Candidate unavailable", "The suggestion or text field changed. Start again."); return
        }
        writingPanel = .candidatePreview(request: request, options: options, index: index)
        // Exact original and exact chosen text: whitespace in a continuation
        // is meaningful and must not be trimmed, joined or auto-expanded.
        let body = mode.appendOnly
            ? "Text stays unchanged:\n\(plan.source)\n\nAppend exactly:\n\(plan.replacement)\n\nResult:\n\(plan.source + plan.replacement)"
            : "Original text:\n\(plan.source)\n\nSelected suggestion:\n\(plan.replacement)"
        keyboardView.showPanel(title: "\(mode.title) \(index + 1)/\(options.count)", body: body,
            actions: [mode.appendOnly ? "Append" : "Apply", "Other options", "Cancel"])
    }

    private func applyCandidate(request: CloudRequest, options: [String], index: Int) {
        guard requestStillMatches(request), case .alternatives(let mode) = request.operation,
              let plan = CandidateEditPlan.select(anchor: request.target.anchor, current: capture(),
                  source: request.target.original, candidates: options, index: index, appendOnly: mode.appendOnly) else {
            message("Text changed", "Nothing was applied. Start again in the current text field."); return
        }
        undoEdit = nil
        // Empty original + suffix kind is a pure insertion in applyEdit.
        // The selected continuation never passes through a delete/replace path.
        let target = EditTarget(anchor: plan.anchor, original: plan.original,
                                kind: plan.appendOnly ? .suffix : request.target.kind)
        let success = applyEdit(target, with: plan.replacement)
        clearPanel()
        if success {
            if let context = capture(), plan.canRememberUndo(current: context) {
                undoEdit = UndoEdit(target: EditTarget(anchor: context, original: plan.replacement, kind: .suffix),
                                    original: plan.original)
            }
            refresh(status: undoEdit != nil ? "Applied. Undo is available." : "Applied. Host context prevents undo.")
        } else {
            refresh(status: "Couldn't safely finish the edit. Please review your text.")
        }
    }

    // MARK: - Guarded proxy edits and one-level undo

    /// Compares the visible suffix after a deletion. A host can reveal more
    /// preceding context when the cursor moves, so longer matching context is
    /// fine; an absent or shorter unexpected suffix is not.
    private func expectedContext(_ actual: String?, equalsSuffix expected: String) -> Bool {
        if expected.isEmpty { return actual?.isEmpty != false }
        return actual?.hasSuffix(expected) == true
    }

    /// Apply a selection or a verified suffix. Deletes use extended grapheme
    /// clusters, not UTF-8 byte counts or Unicode scalar counts. Each step
    /// checks the same field and known remaining context; no blind retry.
    @discardableResult
    private func applyEdit(_ target: EditTarget, with replacement: String) -> Bool {
        guard !mutatingDocument, capture() == target.anchor else { return false }
        mutatingDocument = true
        defer { mutatingDocument = false }
        let proxy = textDocumentProxy

        switch target.kind {
        case .selection:
            // UIKit handles replacement of the actual host selection.
            proxy.insertText(replacement)
            return true

        case .suffix:
            guard target.anchor.selected == nil else { return false }
            if target.original.isEmpty {
                proxy.insertText(replacement)
                return true
            }
            guard let knownBefore = target.anchor.before,
                  knownBefore.hasSuffix(target.original) else { return false }
            let base = String(knownBefore.dropLast(target.original.count))
            var remaining = target.original
            var deleted = ""

            while let last = remaining.last {
                guard let now = capture(),
                      now.document == target.anchor.document, now.selected == nil,
                      now.after == target.anchor.after,
                      expectedContext(now.before, equalsSuffix: base + remaining) else {
                    // Unexpected host/cursor change: never continue deleting.
                    return false
                }

                proxy.deleteBackward()
                remaining.removeLast()
                deleted = String(last) + deleted

                // If identity disappeared after deletion, do not attempt any
                // further mutation or restoration in an ambiguous document.
                guard let observed = capture() else { return false }
                let expected = base + remaining
                let visibleDeletion = expectedContext(observed.before, equalsSuffix: expected)
                    || (expected.isEmpty && observed.before != now.before)
                guard observed.document == target.anchor.document, observed.selected == nil,
                      observed.after == target.anchor.after, visibleDeletion else {
                    // If the host did NOT perform this last deletion, the
                    // known earlier deletions can be restored only when the
                    // exact pre-step state is still visible in the same field.
                    let preStep = expected + String(last)
                    let alreadyDeleted = String(deleted.dropFirst())
                    if observed.document == target.anchor.document, observed.selected == nil,
                       observed.after == target.anchor.after,
                       expectedContext(observed.before, equalsSuffix: preStep),
                       !alreadyDeleted.isEmpty {
                        proxy.insertText(alreadyDeleted)
                    }
                    return false
                }
            }
            if !replacement.isEmpty { proxy.insertText(replacement) }
            return true
        }
    }

    private func rememberUndo(afterReplacing original: String, with replacement: String,
                              document: UUID) {
        guard let current = capture(),
              current.document == document, current.selected == nil,
              !replacement.isEmpty, current.before?.hasSuffix(replacement) == true else {
            undoEdit = nil
            return
        }
        undoEdit = UndoEdit(target: EditTarget(anchor: current, original: replacement, kind: .suffix),
                            original: original)
    }

    private func undoLast() {
        guard let edit = undoEdit, capture() == edit.target.anchor else {
            undoEdit = nil
            refresh(status: "Undo unavailable: the text or cursor changed")
            return
        }
        undoEdit = nil
        let applied = applyEdit(edit.target, with: edit.original)
        refresh(status: applied ? "Last edit undone" : "Host changed the text. Please check your document.")
    }

    private func provideFeedback() {
        if settings.keyClickSound { UIDevice.current.playInputClick() }
        if settings.hapticFeedback { feedback.impactOccurred() }
    }
}

extension KeyboardViewController: KeyboardViewDelegate {
    func keyboardView(_ view: KeyboardView, configureInputModeButton button: UIButton) {
        button.removeTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
        button.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)
    }

    func keyboardView(_ view: KeyboardView, didTapKey key: KeyboardKey) {
        switch key {
        case .shift: view.toggleShift(); return
        case .letters: view.switchToLetters(); return
        case .numbers: view.switchToNumbers(); return
        case .symbols: view.switchToSymbols(); return
        case .nextKeyboard: return // native chooser target handles this key
        default: break
        }
        clearPanel()
        undoEdit = nil
        mutatingDocument = true
        let proxy = textDocumentProxy
        switch key {
        case .character(let character):
            proxy.insertText(view.output(for: character))
            view.consumedCharacter()
        case .space: proxy.insertText(" ")
        case .delete: proxy.deleteBackward()
        case .returnKey: proxy.insertText("\n")
        default: break
        }
        mutatingDocument = false
        provideFeedback()
        refresh()
    }

    func keyboardView(_ view: KeyboardView, didSelectSuggestionAt index: Int) {
        guard proposals.indices.contains(index) else { return }
        let proposal = proposals[index]
        guard capture() == proposal.target.anchor else {
            refresh(status: "Suggestions updated. Try again.")
            return
        }
        undoEdit = nil
        let success = applyEdit(proposal.target, with: proposal.replacement)
        if success {
            view.consumedCharacter()
            rememberUndo(afterReplacing: proposal.target.original, with: proposal.replacement,
                         document: proposal.target.anchor.document)
            provideFeedback()
            refresh()
        } else {
            refresh(status: "Couldn't safely apply. Please check your text.")
        }
    }

    func keyboardView(_ view: KeyboardView, didTapTool tool: KeyboardTool) {
        if tool == .setup { showSetup(); return }
        if tool == .rewrite { keyboardView(view, didChooseRewriteMode: .general); return }
        if tool == .continueWriting { keyboardView(view, didChooseRewriteMode: .continueWriting); return }
        if tool == .undo {
            undoLast()
            return
        }
        clearPanel()
        guard supportsWriting, let target = targetForWriting() else {
            message("Choose text",
                    "Select a short passage in the host app, or put the cursor at the end of a line of text. Overlong selections and restricted fields aren't processed.")
            return
        }

        switch tool {
        case .improve:
            guard settings.enableGrammarCheck else { return }
            // On-device spacing and capitalization only; never an automatic
            // text replacement and never a network call.
            preview(target: target, replacement: engine.grammarCorrected(target.original),
                    source: "Basic improve (offline)")

        case .tone, .translate:
            let action: WritingAction = tool == .tone ? .tone : .translate
            let options: [ToolChoice] = tool == .tone
                ? [ToolChoice(title: "Professional", value: "professional"),
                   ToolChoice(title: "Casual", value: "casual"),
                   ToolChoice(title: "Friendly", value: "friendly")]
                : [ToolChoice(title: "English", value: "English"),
                   ToolChoice(title: "Hindi", value: "Hindi"),
                   ToolChoice(title: "Spanish", value: "Spanish")]
            writingPanel = .choices(target: target, action: action, options: options)
            keyboardView.showPanel(title: tool == .tone ? "Choose the tone" : "Translate into",
                body: "Choose an option. You'll review exactly what text will be sent before requesting a suggestion.",
                actions: options.map { $0.title } + ["Cancel"])
        case .undo, .setup, .rewrite, .continueWriting: break
        }
    }

    func keyboardView(_ view: KeyboardView, didChooseRewriteMode mode: RewriteMode) {
        clearPanel()
        guard supportsWriting, let target = targetForWriting(appendOnly: mode.appendOnly) else {
            message(mode.appendOnly ? "Move to the end" : "Choose text",
                    mode.appendOnly
                        ? "Remove the selection and place the cursor at the end of a passage. Continue writing appends new text without replacing the existing passage."
                        : "Select a short passage, or place the cursor at the end of a line. Restricted fields or unavailable document context cannot be processed.")
            return
        }
        beginCloud(target: target, operation: .alternatives(mode))
    }

    func keyboardView(_ view: KeyboardView, didChooseCandidateAt index: Int) {
        guard case .candidates(let request, let options) = writingPanel else { return }
        previewCandidate(request: request, options: options, index: index)
    }

    func keyboardView(_ view: KeyboardView, didChoosePanelAction index: Int) {
        switch writingPanel {
        case .none: break
        case .setup:
            switch index {
            case 0: pasteSetup()
            case 1:
                do { try BridgeVault.remove(); showSetup(status: "Disconnected. Offline typing and Improve still work.") }
                catch { showSetup(status: "Could not remove the local setup. Disable Full Access to stop network access.") }
            default: clearPanel(); refresh()
            }
        case .pairing(let transfer):
            guard index == 0, isKeyboardActive, hasFullAccess, transfer.valid() else {
                showSetup(status: "Connection not changed. If the setup expired, copy it again."); return
            }
            do { try BridgeVault.save(transfer.configuration); clearPanel(); refresh(status: "Gemini connected. Select a sample and tap Rewrite.") }
            catch { showSetup(status: "Setup could not be saved to this keyboard’s Keychain. No text was sent.") }
        case .message, .loading:
            clearPanel()
            refresh()
        case .choices(let target, let action, let options):
            guard options.indices.contains(index) else {
                clearPanel(); refresh(); return
            }
            beginCloud(target: target, action: action, parameter: options[index].value)

        case .confirm(let request):
            if index == 0 { send(request) }
            else { clearPanel(); refresh() }

        case .candidates:
            clearPanel(); refresh()
        case .candidatePreview(let request, let options, let selected):
            if index == 0 { applyCandidate(request: request, options: options, index: selected) }
            else if index == 1 { showCandidates(request: request, options: options) }
            else { clearPanel(); refresh() }
        case .preview(let target, let replacement):
            guard index == 0 else {
                clearPanel(); refresh(); return
            }
            guard capture() == target.anchor else {
                message("Text changed", "Nothing was replaced. Review a suggestion from the current selection instead.")
                return
            }
            undoEdit = nil
            let success = applyEdit(target, with: replacement)
            clearPanel()
            if success {
                rememberUndo(afterReplacing: target.original, with: replacement, document: target.anchor.document)
                refresh(status: undoEdit != nil ? "Applied. Undo is available." : "Applied. Host context prevents undo.")
            } else {
                refresh(status: "Couldn't safely finish the edit. Please review your text.")
            }
        }
    }
}
