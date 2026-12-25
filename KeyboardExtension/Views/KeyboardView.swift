import UIKit

enum KeyboardKey: Equatable {
    case character(String)
    case shift, delete, space, returnKey, letters, numbers, symbols, nextKeyboard
}

enum KeyboardTool: String, CaseIterable {
    case improve, rewrite, tone, translate, undo, setup, continueWriting

    var title: String {
        switch self {
        case .improve: return "Improve"
        case .rewrite: return "Rewrite"
        case .tone: return "Tone"
        case .translate: return "Translate"
        case .undo: return "Undo"
        case .setup: return "Setup"
        case .continueWriting: return "Continue"
        }
    }
}

protocol KeyboardViewDelegate: AnyObject {
    func keyboardView(_ view: KeyboardView, didTapKey key: KeyboardKey)
    func keyboardView(_ view: KeyboardView, didSelectSuggestionAt index: Int)
    func keyboardView(_ view: KeyboardView, didTapTool tool: KeyboardTool)
    func keyboardView(_ view: KeyboardView, didChoosePanelAction index: Int)
    func keyboardView(_ view: KeyboardView, didChooseCandidateAt index: Int)
    func keyboardView(_ view: KeyboardView, didChooseRewriteMode mode: RewriteMode)
    func keyboardView(_ view: KeyboardView, configureInputModeButton button: UIButton)
}

/// Crimson theme tokens.
/// Local keyboard-neutral steps preserve contrast between small keys.
/// All materials are ordinary, static CALayer surfaces: no lens, blur, or
/// filter is allowed to sample adjacent foreground glyphs in an extension.
enum GlassInk {
    static func adaptive(_ night: UInt32, _ day: UInt32) -> UIColor {
        UIColor { $0.userInterfaceStyle == .dark ? rgb(night) : rgb(day) }
    }
    static func rgb(_ n: UInt32) -> UIColor {
        UIColor(red: CGFloat((n >> 16) & 255)/255, green: CGFloat((n >> 8) & 255)/255,
                blue: CGFloat(n & 255)/255, alpha: 1)
    }
    static let base = adaptive(0x030203, 0xE7E1E3)
    static let horizon = adaptive(0x19060B, 0xFFF9F7)
    static let dusk = adaptive(0x0C090A, 0xF2EAEE)
    static let card = adaptive(0x141011, 0xFFFDFC)
    static let key = adaptive(0x302B2D, 0xFFFFFF)
    static let utility = adaptive(0x1C1719, 0xE7DDE0)
    static let line = adaptive(0x61545A, 0xAC9CA1)
    static let ink = adaptive(0xFFFFFF, 0x19060B)
    static let muted = adaptive(0xB8B0B3, 0x5F5055)
    static let railTop = adaptive(0x363136, 0xFFFFFF)
    static let railBase = adaptive(0x141011, 0xF2EAEE)
    static let red = adaptive(0x8F1028, 0x8F1028)
    static let redEdge = adaptive(0xE01835, 0xE01835)
    // The original highlight is used for the thin specular rim; a slightly
    // brighter derived tint keeps tiny numeric labels accessible on carbon.
    static let redInk = adaptive(0xFF8B9C, 0x99162F)
    static let pressed = adaptive(0x4D0714, 0xE4CBD3)
    static let onAccent = UIColor.white
    static func edge(_ view: UIView, radius: CGFloat, traits: UITraitCollection) {
        view.layer.cornerRadius = radius
        view.layer.cornerCurve = .continuous
        view.layer.borderWidth = traits.accessibilityContrast == .high ? 1.5 : 0.7
        view.layer.borderColor = line.resolvedColor(with: traits).cgColor
    }
}

/// Ordinary foreground controls, independent of button configurations that
/// the system might turn into refractive glass. Labels and SF symbols stay
/// opaque in their own subviews, including during selection and dragging.
private final class ModeChip: UIControl {
    private let mark = UIImageView()
    private let caption = UILabel()
    private var picked = false
    private var pickedFill = GlassInk.red
    private var highlight = GlassInk.redEdge

    init(title: String, icon: String) {
        super.init(frame: .zero)
        isAccessibilityElement = true
        mark.image = UIImage(systemName: icon, withConfiguration:
            UIImage.SymbolConfiguration(pointSize: 13, weight: .medium))?.withRenderingMode(.alwaysTemplate)
        mark.contentMode = .scaleAspectFit
        mark.tintColor = GlassInk.ink
        mark.translatesAutoresizingMaskIntoConstraints = false
        mark.widthAnchor.constraint(equalToConstant: 15).isActive = true
        caption.font = UIFontMetrics(forTextStyle: .caption1).scaledFont(
            for: .systemFont(ofSize: 13, weight: .semibold), maximumPointSize: 18)
        caption.adjustsFontForContentSizeCategory = true
        caption.text = title
        caption.textColor = GlassInk.ink
        caption.numberOfLines = 1
        caption.setContentCompressionResistancePriority(.required, for: .horizontal)
        let row = UIStackView(arrangedSubviews: [mark, caption])
        row.translatesAutoresizingMaskIntoConstraints = false
        row.isUserInteractionEnabled = false
        row.axis = .horizontal
        row.spacing = 5
        row.alignment = .center
        addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 9),
            row.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -9),
            row.centerYAnchor.constraint(equalTo: centerYAnchor),
            row.topAnchor.constraint(greaterThanOrEqualTo: topAnchor, constant: 2),
            row.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -2)
        ])
        layer.cornerRadius = 10
        layer.cornerCurve = .continuous
        setContentCompressionResistancePriority(.required, for: .horizontal)
    }
    required init?(coder: NSCoder) { fatalError("Programmatic mode chip") }

    func setAppearance(selected: Bool, fill: UIColor, edge: UIColor) {
        picked = selected
        pickedFill = fill
        highlight = edge
        accessibilityTraits = selected ? [.button, .selected] : [.button]
        paint()
    }

    private func paint() {
        let emphasized = picked || isHighlighted
        backgroundColor = emphasized ? pickedFill : .clear
        caption.textColor = emphasized ? GlassInk.onAccent : GlassInk.ink
        mark.tintColor = emphasized ? GlassInk.onAccent : GlassInk.ink
        layer.borderWidth = emphasized ? 1 : 0
        layer.borderColor = highlight.resolvedColor(with: traitCollection).cgColor
        alpha = 1
    }

    override var isHighlighted: Bool { didSet { paint() } }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        paint()
    }
}

private final class CandidateRow: UIControl {
    init(index: Int, count: Int, text: String, tint: UIColor) {
        super.init(frame: .zero)
        tag = index
        isAccessibilityElement = true
        accessibilityTraits = .button
        accessibilityLabel = "Option \(index + 1) of \(count): \(text)"
        accessibilityHint = "Opens a preview. Your text stays unchanged."
        backgroundColor = GlassInk.utility
        GlassInk.edge(self, radius: 12, traits: traitCollection)
        let number = UILabel()
        number.font = .monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        number.text = String(format: "%02d", index + 1)
        number.textColor = tint
        number.setContentHuggingPriority(.required, for: .horizontal)
        let copy = UILabel()
        copy.text = text
        copy.font = .preferredFont(forTextStyle: .subheadline)
        copy.adjustsFontForContentSizeCategory = true
        copy.textColor = GlassInk.ink
        copy.lineBreakMode = .byTruncatingTail
        copy.numberOfLines = 3
        let arrow = UIImageView(image: UIImage(systemName: "chevron.right", withConfiguration: UIImage.SymbolConfiguration(pointSize: 10, weight: .semibold)))
        arrow.tintColor = GlassInk.muted
        arrow.contentMode = .center
        arrow.setContentHuggingPriority(.required, for: .horizontal)
        let line = UIStackView(arrangedSubviews: [number, copy, arrow])
        line.isUserInteractionEnabled = false
        line.axis = .horizontal
        line.alignment = .center
        line.spacing = 10
        line.translatesAutoresizingMaskIntoConstraints = false
        addSubview(line)
        NSLayoutConstraint.activate([
            heightAnchor.constraint(greaterThanOrEqualToConstant: 46),
            line.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            line.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -12),
            line.topAnchor.constraint(equalTo: topAnchor, constant: 9),
            line.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -9)
        ])
    }
    required init?(coder: NSCoder) { fatalError("Programmatic candidate") }
    override var isHighlighted: Bool { didSet { alpha = isHighlighted ? 0.76 : 1 } }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        GlassInk.edge(self, radius: 12, traits: traitCollection)
    }
}

private final class KeyButton: UIButton {
    let key: KeyboardKey
    // One static highlight. No shadow or blur filter per key.
    private let rim = CALayer()

    init(key: KeyboardKey) {
        self.key = key
        super.init(frame: .zero)
        translatesAutoresizingMaskIntoConstraints = false
        setTitleColor(GlassInk.ink, for: .normal)
        GlassInk.edge(self, radius: 8, traits: traitCollection)
        rim.backgroundColor = UIColor.white.withAlphaComponent(0.28).cgColor
        rim.cornerRadius = 0.5
        layer.addSublayer(rim)
        titleLabel?.adjustsFontSizeToFitWidth = true
        titleLabel?.minimumScaleFactor = 0.55
        titleLabel?.lineBreakMode = .byTruncatingTail
        setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        setContentHuggingPriority(.defaultLow, for: .horizontal)
    }

    required init?(coder: NSCoder) { fatalError("Keyboard keys are programmatic") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rim.frame = CGRect(x: 7, y: 1, width: max(0, bounds.width - 14), height: 0.6)
        CATransaction.commit()
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        GlassInk.edge(self, radius: 8, traits: traitCollection)
    }

    override var isHighlighted: Bool {
        didSet {
            alpha = isHighlighted ? 0.76 : 1
        }
    }
}

/// System-hosted input view. Width is determined exclusively by the host.
/// Weighted horizontal rows keep proportions without width-to-height rules.
final class KeyboardView: UIInputView, UIInputViewAudioFeedback {
    weak var delegate: KeyboardViewDelegate? {
        didSet {
            configurePanelGlobe()
            rebuildRows()
        }
    }

    var clicksEnabled = false
    var enableInputClicksWhenVisible: Bool { clicksEnabled }

    private enum Layout: Equatable { case letters, numbers, symbols }
    private enum Shift: Equatable { case off, automatic, once, locked }

    private var layout: Layout = .letters
    private var shift: Shift = .off
    private var shiftTapTime: TimeInterval?
    private var inputType: UIKeyboardType = .default
    private var returnType: UIReturnKeyType = .default
    private var returnEnabled = true
    private var showsGlobe = false
    private var darkAppearance: Bool?
    private var accentAppearance: String?
    private var letterButtons: [KeyButton] = []
    private var shiftButton: KeyButton?
    private var returnButton: KeyButton?

    private let content = UIStackView()
    private let toolBar = UIStackView()
    private let modeScroll = UIScrollView()
    private let modeRail = UIStackView()
    private let railSpecular = CAGradientLayer()
    private let railShell = UIView()
    private let menuButton = UIButton(type: .custom)
    private let accessibleRailLabel = UILabel()
    private let backdrop = CAGradientLayer()
    private var modeButtons: [ModeChip] = []
    private var selectedModeIndex = 0
    private var grammarAllowed = true
    private var advancedAllowed = true
    private var canUndo = false
    private var ready = false
    private let themeKey = "keyboard.glass.appearance.v1"
    private let accentKey = "keyboard.glass.accent.v2"
    private let modes: [(String, RewriteMode)] = [
        ("General", .general), ("Casual", .casual), ("Formal", .formal),
        ("Shorten", .shorten), ("Expand", .expand), ("Continue", .continueWriting)
    ]
    private let modeIcons = ["sparkles", "bubble.left", "briefcase", "arrow.down.right.and.arrow.up.left",
                             "arrow.up.left.and.arrow.down.right", "text.append"]
    private let candidateScroll = UIScrollView()
    private let candidateStack = UIStackView()
    private var glassAccent: UIColor = GlassInk.red
    private var glassDetail: UIColor = GlassInk.redInk
    private let suggestionBar = SuggestionBar()
    private let keyRows = UIStackView()

    private let panel = UIStackView()
    private let panelTitle = UILabel()
    private let panelBody = UITextView()
    private let panelActions = UIStackView()
    private let panelGlobe = KeyButton(key: .nextKeyboard)

    init() {
        super.init(frame: .zero, inputViewStyle: .keyboard)
        allowsSelfSizing = true
        setup()
    }

    required init?(coder: NSCoder) { fatalError("KeyboardView is programmatic") }

    private func setup() {
        overrideUserInterfaceStyle = .dark
        backgroundColor = GlassInk.base
        backdrop.startPoint = CGPoint(x: 0, y: 0)
        backdrop.endPoint = CGPoint(x: 1, y: 1)
        layer.insertSublayer(backdrop, at: 0)
        directionalLayoutMargins = NSDirectionalEdgeInsets(top: 6, leading: 5, bottom: 6, trailing: 5)

        content.axis = .vertical
        content.spacing = 5
        content.alignment = .fill
        content.distribution = .fill
        content.translatesAutoresizingMaskIntoConstraints = false
        addSubview(content)
        NSLayoutConstraint.activate([
            content.topAnchor.constraint(equalTo: layoutMarginsGuide.topAnchor),
            content.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor),
            content.bottomAnchor.constraint(equalTo: layoutMarginsGuide.bottomAnchor)
        ])

        setupRail()
        content.addArrangedSubview(toolBar)

        suggestionBar.delegate = self
        let suggestionHeight = suggestionBar.heightAnchor.constraint(equalToConstant: 39)
        suggestionHeight.priority = .defaultHigh
        suggestionHeight.isActive = true
        suggestionBar.backgroundColor = GlassInk.card
        content.addArrangedSubview(suggestionBar)

        keyRows.axis = .vertical
        keyRows.spacing = 6
        keyRows.alignment = .fill
        keyRows.distribution = .fillEqually
        content.addArrangedSubview(keyRows)
        rebuildRows()

        setupPanel()
        // A hidden arrangedSubview gets a required zero-height constraint.
        // Keep the panel as a sibling so its fixed controls never conflict
        // with that constraint while the normal four key rows are visible.
        panel.translatesAutoresizingMaskIntoConstraints = false
        addSubview(panel)
        NSLayoutConstraint.activate([
            panel.topAnchor.constraint(equalTo: layoutMarginsGuide.topAnchor),
            panel.bottomAnchor.constraint(equalTo: layoutMarginsGuide.bottomAnchor),
            panel.leadingAnchor.constraint(equalTo: layoutMarginsGuide.leadingAnchor),
            panel.trailingAnchor.constraint(equalTo: layoutMarginsGuide.trailingAnchor)
        ])
        ready = true
        refreshChrome()
        NotificationCenter.default.addObserver(self, selector: #selector(transparencyChanged),
            name: UIAccessibility.reduceTransparencyStatusDidChangeNotification, object: nil)
        showKeys()
    }

    private func setupRail() {
        toolBar.axis = .horizontal
        toolBar.alignment = .fill
        toolBar.spacing = 6
        let height = toolBar.heightAnchor.constraint(equalToConstant: 40)
        height.priority = .defaultHigh
        height.isActive = true
        toolBar.addArrangedSubview(railShell)
        railShell.clipsToBounds = true
        // Insert a static background before adding any controls. Never put
        // a UIView that samples/filters screen pixels above or behind glyphs.
        railSpecular.startPoint = CGPoint(x: 0, y: 0)
        railSpecular.endPoint = CGPoint(x: 0.25, y: 1)
        railSpecular.locations = [0, 0.18, 1]
        railShell.layer.insertSublayer(railSpecular, at: 0)
        modeScroll.backgroundColor = .clear
        modeScroll.contentInsetAdjustmentBehavior = .never
        modeScroll.showsHorizontalScrollIndicator = true
        modeScroll.alwaysBounceHorizontal = false
        modeScroll.scrollsToTop = false
        modeScroll.isDirectionalLockEnabled = true
        modeScroll.accessibilityIdentifier = "rewrite.modes"
        pin(modeScroll, in: railShell)
        modeRail.axis = .horizontal
        modeRail.spacing = 3
        modeRail.alignment = .fill
        modeRail.translatesAutoresizingMaskIntoConstraints = false
        modeScroll.addSubview(modeRail)
        NSLayoutConstraint.activate([
            modeRail.topAnchor.constraint(equalTo: modeScroll.contentLayoutGuide.topAnchor, constant: 3),
            modeRail.bottomAnchor.constraint(equalTo: modeScroll.contentLayoutGuide.bottomAnchor, constant: -3),
            modeRail.leadingAnchor.constraint(equalTo: modeScroll.contentLayoutGuide.leadingAnchor, constant: 3),
            modeRail.trailingAnchor.constraint(equalTo: modeScroll.contentLayoutGuide.trailingAnchor, constant: -3),
            modeRail.heightAnchor.constraint(equalTo: modeScroll.frameLayoutGuide.heightAnchor, constant: -6)
        ])
        for (i, item) in modes.enumerated() {
            let button = ModeChip(title: item.0, icon: modeIcons[i])
            button.tag = i
            button.accessibilityLabel = item.0 == "Continue" ? "Continue writing" : "\(item.0) rewrite"
            button.accessibilityHint = "Review the excerpt before sending it."
            button.accessibilityIdentifier = "rewrite.mode.\(i)"
            button.setContentCompressionResistancePriority(.required, for: .horizontal)
            button.addTarget(self, action: #selector(modeTapped(_:)), for: .touchUpInside)
            modeRail.addArrangedSubview(button)
            modeButtons.append(button)
        }
        accessibleRailLabel.text = "  Writing keyboard"
        accessibleRailLabel.font = .preferredFont(forTextStyle: .subheadline)
        accessibleRailLabel.textColor = GlassInk.muted
        accessibleRailLabel.isHidden = true
        pin(accessibleRailLabel, in: railShell)
        menuButton.accessibilityLabel = "Keyboard tools and appearance"
        menuButton.accessibilityHint = "Improve, undo, connect AI, or change appearance."
        menuButton.accessibilityIdentifier = "keyboard.tools"
        menuButton.setImage(UIImage(systemName: "slider.horizontal.3", withConfiguration:
            UIImage.SymbolConfiguration(pointSize: 19, weight: .semibold)), for: .normal)
        menuButton.showsMenuAsPrimaryAction = true
        menuButton.widthAnchor.constraint(equalToConstant: 45).isActive = true
        toolBar.addArrangedSubview(menuButton)
    }

    private func pin(_ child: UIView, in parent: UIView) {
        child.translatesAutoresizingMaskIntoConstraints = false
        parent.addSubview(child)
        NSLayoutConstraint.activate([child.topAnchor.constraint(equalTo: parent.topAnchor),
            child.leadingAnchor.constraint(equalTo: parent.leadingAnchor),
            child.trailingAnchor.constraint(equalTo: parent.trailingAnchor),
            child.bottomAnchor.constraint(equalTo: parent.bottomAnchor)])
    }

    private func refreshMenu() {
        func tool(_ t: KeyboardTool, _ icon: String, title: String? = nil, enabled: Bool = true) -> UIAction {
            let a = UIAction(title: title ?? t.title, image: UIImage(systemName: icon)) { [weak self] _ in
                guard let self = self else { return }
                self.delegate?.keyboardView(self, didTapTool: t)
            }
            a.attributes = enabled ? [] : .disabled
            return a
        }
        var actions: [UIMenuElement] = []
        if grammarAllowed { actions.append(tool(.improve, "checkmark.circle", title: "Improve offline")) }
        if advancedAllowed {
            actions += [tool(.rewrite, "sparkles", title: "General rewrite"),
                        tool(.continueWriting, "text.append", title: "Continue writing"),
                        tool(.tone, "text.bubble", title: "Change tone"), tool(.translate, "globe", title: "Translate")]
        }
        actions.append(tool(.undo, "arrow.uturn.backward", title: "Undo last edit", enabled: canUndo))
        let current = UserDefaults.standard.string(forKey: themeKey) ?? "preferred"
        let choices: [(String, String, String)] = [("Dark", "dark", "moon"), ("Light", "light", "sun.max"),
                                                  ("Default appearance", "preferred", "circle.lefthalf.filled")]
        let theme = UIMenu(title: "Appearance", image: UIImage(systemName: "circle.lefthalf.filled"),
                           children: choices.map { choice in
            UIAction(title: choice.0, image: UIImage(systemName: choice.2),
                     state: current == choice.1 ? .on : .off) { [weak self] _ in
                guard let self = self else { return }
                if choice.1 == "preferred" { UserDefaults.standard.removeObject(forKey: self.themeKey) }
                else { UserDefaults.standard.set(choice.1, forKey: self.themeKey) }
                self.applyThemeOverride()
                self.refreshChrome()
            }
        })
        let activeAccent = UserDefaults.standard.string(forKey: accentKey) ?? "crimson"
        let accentMenu = UIMenu(title: "Color", image: UIImage(systemName: "paintpalette"),
            children: [("Crimson", "crimson"), ("Use app accent", "app")].map { choice in
                UIAction(title: choice.0, state: activeAccent == choice.1 ? .on : .off) { [weak self] _ in
                    guard let self = self else { return }
                    UserDefaults.standard.set(choice.1, forKey: self.accentKey)
                    self.refreshChrome()
                }
            })
        menuButton.menu = UIMenu(title: "Writing tools", children: [
            UIMenu(title: "", options: .displayInline, children: actions),
            UIMenu(title: "", options: .displayInline, children: [tool(.setup, "link", title: "Setup"), theme, accentMenu])
        ])
    }

    private func applyThemeOverride() {
        let choice = UserDefaults.standard.string(forKey: themeKey)
        let dark = choice == "dark" || (choice != "light" && (darkAppearance ?? true))
        overrideUserInterfaceStyle = dark ? .dark : .light
    }

    private func updateModeSelection() {
        for (index, button) in modeButtons.enumerated() {
            button.setAppearance(selected: index == selectedModeIndex, fill: glassAccent,
                                 edge: GlassInk.redEdge)
        }
    }

    private func refreshChrome() {
        guard ready else { return }
        // Default to the requested studio theme even if a previous install
        // used the old Blue default. Other accents remain opt-in in the menu.
        glassAccent = GlassInk.red
        glassDetail = GlassInk.redInk
        if UserDefaults.standard.string(forKey: accentKey) == "app" {
            switch (accentAppearance ?? "Red").lowercased() {
            case "purple": glassAccent = GlassInk.adaptive(0x6538A0, 0x6538A0); glassDetail = GlassInk.adaptive(0xD5BDFF, 0x6538A0)
            case "pink":   glassAccent = GlassInk.adaptive(0x943257, 0x943257); glassDetail = GlassInk.adaptive(0xFFB6CF, 0x943257)
            case "green":  glassAccent = GlassInk.adaptive(0x226647, 0x226647); glassDetail = GlassInk.adaptive(0x9EE8C1, 0x226647)
            case "orange": glassAccent = GlassInk.adaptive(0x81451A, 0x81451A); glassDetail = GlassInk.adaptive(0xFFCA96, 0x81451A)
            case "teal":   glassAccent = GlassInk.adaptive(0x16655F, 0x16655F); glassDetail = GlassInk.adaptive(0x91E4DB, 0x16655F)
            case "indigo": glassAccent = GlassInk.adaptive(0x4B51A1, 0x4B51A1); glassDetail = GlassInk.adaptive(0xC2C9FF, 0x4B51A1)
            case "blue":   glassAccent = GlassInk.adaptive(0x07527F, 0x07527F); glassDetail = GlassInk.adaptive(0x99DDFF, 0x07527F)
            default: break
            }
        }
        tintColor = glassDetail
        let flat = UIAccessibility.isReduceTransparencyEnabled || traitCollection.accessibilityContrast == .high
        backdrop.isHidden = flat
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backdrop.colors = [GlassInk.horizon.resolvedColor(with: traitCollection).cgColor,
                           GlassInk.dusk.resolvedColor(with: traitCollection).cgColor,
                           GlassInk.base.resolvedColor(with: traitCollection).cgColor]
        railSpecular.isHidden = flat
        railSpecular.colors = [GlassInk.line.resolvedColor(with: traitCollection).cgColor,
                               GlassInk.railTop.resolvedColor(with: traitCollection).cgColor,
                               GlassInk.railBase.resolvedColor(with: traitCollection).cgColor]
        CATransaction.commit()
        railShell.backgroundColor = GlassInk.card
        modeScroll.indicatorStyle = traitCollection.userInterfaceStyle == .dark ? .white : .black
        menuButton.backgroundColor = GlassInk.utility
        menuButton.tintColor = glassDetail
        GlassInk.edge(railShell, radius: 15, traits: traitCollection)
        GlassInk.edge(menuButton, radius: 14, traits: traitCollection)
        GlassInk.edge(panelBody, radius: 13, traits: traitCollection)
        suggestionBar.refreshChrome()
        keyRows.arrangedSubviews.compactMap { $0 as? UIStackView }.forEach { row in
            for case let key as KeyButton in row.arrangedSubviews {
                switch key.key { case .space, .character: key.backgroundColor = keyFill; default: break }
            }
        }
        updateModeSelection()
        updateShiftLabels()
        refreshMenu()
    }

    @objc private func transparencyChanged() { refreshChrome() }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection)
            || traitCollection.accessibilityContrast != previousTraitCollection?.accessibilityContrast {
            refreshChrome()
        }
    }
    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backdrop.frame = bounds
        railSpecular.frame = railShell.bounds
        CATransaction.commit()
    }

    @objc private func modeTapped(_ sender: ModeChip) {
        guard advancedAllowed, modes.indices.contains(sender.tag) else { return }
        selectedModeIndex = sender.tag
        updateModeSelection()
        delegate?.keyboardView(self, didChooseRewriteMode: modes[sender.tag].1)
    }

    private func setupPanel() {
        panel.axis = .vertical
        panel.alignment = .fill
        panel.distribution = .fill
        panel.spacing = 7

        panelTitle.font = .preferredFont(forTextStyle: .headline)
        panelTitle.adjustsFontForContentSizeCategory = true
        panelTitle.adjustsFontSizeToFitWidth = true
        panelTitle.minimumScaleFactor = 0.65
        panelTitle.textColor = GlassInk.ink
        panelTitle.numberOfLines = 1
        panelTitle.accessibilityTraits.insert(.header)

        let headingRow = UIStackView(arrangedSubviews: [panelTitle, panelGlobe])
        headingRow.axis = .horizontal
        headingRow.alignment = .center
        headingRow.spacing = 7
        let panelGlobeWidth = panelGlobe.widthAnchor.constraint(equalToConstant: 45)
        panelGlobeWidth.priority = .defaultHigh
        panelGlobeWidth.isActive = true
        headingRow.heightAnchor.constraint(greaterThanOrEqualToConstant: 32).isActive = true
        panel.addArrangedSubview(headingRow)

        panelBody.isEditable = false
        panelBody.isSelectable = false
        panelBody.isScrollEnabled = true
        panelBody.font = .preferredFont(forTextStyle: .body)
        panelBody.adjustsFontForContentSizeCategory = true
        panelBody.textColor = GlassInk.ink
        panelBody.backgroundColor = GlassInk.card
        panelBody.layer.cornerRadius = 10
        panelBody.textContainerInset = UIEdgeInsets(top: 9, left: 9, bottom: 9, right: 9)
        panelBody.isAccessibilityElement = true
        panelBody.setContentHuggingPriority(.defaultLow, for: .vertical)
        panel.addArrangedSubview(panelBody)
        candidateScroll.scrollsToTop = false
        candidateScroll.alwaysBounceVertical = false
        candidateScroll.accessibilityIdentifier = "rewrite.alternatives"
        candidateScroll.isHidden = true
        candidateStack.axis = .vertical
        candidateStack.spacing = 5
        candidateStack.translatesAutoresizingMaskIntoConstraints = false
        candidateScroll.addSubview(candidateStack)
        NSLayoutConstraint.activate([
            candidateStack.leadingAnchor.constraint(equalTo: candidateScroll.contentLayoutGuide.leadingAnchor),
            candidateStack.trailingAnchor.constraint(equalTo: candidateScroll.contentLayoutGuide.trailingAnchor),
            candidateStack.topAnchor.constraint(equalTo: candidateScroll.contentLayoutGuide.topAnchor),
            candidateStack.bottomAnchor.constraint(equalTo: candidateScroll.contentLayoutGuide.bottomAnchor),
            candidateStack.widthAnchor.constraint(equalTo: candidateScroll.frameLayoutGuide.widthAnchor)
        ])
        panel.addArrangedSubview(candidateScroll)

        panelActions.axis = .horizontal
        panelActions.alignment = .fill
        panelActions.distribution = .fillEqually
        panelActions.spacing = 5
        let actionHeight = panelActions.heightAnchor.constraint(equalToConstant: 44)
        actionHeight.priority = .defaultHigh
        actionHeight.isActive = true
        panel.addArrangedSubview(panelActions)

        configurePanelGlobe()
    }

    private func configurePanelGlobe() {
        style(panelGlobe)
        panelGlobe.isHidden = !showsGlobe
        panelGlobe.removeTarget(nil, action: nil, for: .allEvents)
        delegate?.keyboardView(self, configureInputModeButton: panelGlobe)
    }

    func updateInputTraits(type: UIKeyboardType, returnKey: UIReturnKeyType,
                           returnEnabled: Bool, needsGlobe: Bool) {
        let typeChanged = type != inputType
        let needsRebuild = typeChanged || needsGlobe != showsGlobe
        inputType = type
        returnType = returnKey
        self.returnEnabled = returnEnabled
        showsGlobe = needsGlobe

        if typeChanged {
            switch type {
            case .numberPad, .decimalPad, .phonePad, .asciiCapableNumberPad, .numbersAndPunctuation:
                layout = .numbers
            default:
                layout = .letters
            }
        }
        if needsRebuild {
            rebuildRows()
            configurePanelGlobe()
        }
        updateReturnKey()
    }

    func updateAppearance(dark: Bool, accent: String) {
        guard darkAppearance != dark || accentAppearance != accent else { return }
        darkAppearance = dark
        accentAppearance = accent
        applyThemeOverride()
        refreshChrome()
    }

    func updateTools(grammar: Bool, advanced: Bool, undoAvailable: Bool) {
        guard grammarAllowed != grammar || advancedAllowed != advanced || canUndo != undoAvailable else { return }
        grammarAllowed = grammar
        advancedAllowed = advanced
        canUndo = undoAvailable
        modeScroll.isHidden = !advanced
        accessibleRailLabel.isHidden = advanced
        refreshMenu()
    }

    func updateSuggestions(_ suggestions: [String], status: String = "Suggestions appear as you type") {
        suggestionBar.updateSuggestions(suggestions, status: status)
    }

    func switchToLetters() { setLayout(.letters) }
    func switchToNumbers() { setLayout(.numbers) }
    func switchToSymbols() { setLayout(.symbols) }

    private func setLayout(_ mode: Layout) {
        guard layout != mode else { return }
        shiftTapTime = nil
        layout = mode
        rebuildRows()
    }

    func resetShift() {
        shift = .off
        shiftTapTime = nil
        updateShiftLabels()
    }

    func updateAutomaticShift(_ needed: Bool) {
        switch shift {
        case .locked, .once: return
        case .automatic: if !needed { shift = .off }
        case .off: if needed { shift = .automatic }
        }
        updateShiftLabels()
    }

    /// A second rapid shift tap locks capitals; the next tap unlocks them.
    func toggleShift() {
        let now = ProcessInfo.processInfo.systemUptime
        if shift == .locked {
            shift = .off
            shiftTapTime = nil
        } else if let last = shiftTapTime, now - last <= 0.36 {
            shift = .locked
            shiftTapTime = nil
        } else {
            shift = (shift == .off) ? .once : .off
            shiftTapTime = now
        }
        updateShiftLabels()
    }

    func output(for character: String) -> String {
        guard layout == .letters, shift != .off else { return character }
        return character.uppercased()
    }

    func consumedCharacter() {
        shiftTapTime = nil
        if shift == .once || shift == .automatic {
            shift = .off
            updateShiftLabels()
        }
    }

    private func chars(_ text: String) -> [KeyboardKey] {
        text.map { .character(String($0)) }
    }

    private func rebuildRows() {
        keyRows.arrangedSubviews.forEach {
            keyRows.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
        letterButtons.removeAll()
        shiftButton = nil
        returnButton = nil

        var bottom: [KeyboardKey] = [layout == .letters ? .numbers : .letters]
        if showsGlobe { bottom.append(.nextKeyboard) }
        if layout == .letters {
            if inputType == .emailAddress { bottom.append(.character("@")) }
            if inputType == .URL { bottom.append(.character("/")) }
        }
        bottom.append(contentsOf: [.space, .returnKey])

        var rows: [[KeyboardKey]]
        switch layout {
        case .letters:
            rows = [
                chars("qwertyuiop"),
                chars("asdfghjkl"),
                [.shift] + chars("zxcvbnm") + [.delete],
                bottom
            ]
        case .numbers:
            rows = [
                chars("1234567890"),
                chars("-/:;()$&@\""),
                [.symbols] + chars(".,?!'") + [.delete],
                bottom
            ]
        case .symbols:
            rows = [
                chars("[]{}#%^*+="),
                chars("_\\|~<>€£¥•"),
                [.numbers] + chars(".,?!'") + [.delete],
                bottom
            ]
        }

        for row in rows {
            let stack = UIStackView()
            stack.axis = .horizontal
            stack.alignment = .fill
            stack.distribution = .fill
            stack.spacing = 4
            var reference: KeyButton?
            var referenceWeight: CGFloat = 1

            for key in row {
                let button = KeyButton(key: key)
                style(button)
                if key == .nextKeyboard {
                    // The system handler supports both switching on tap and the
                    // native keyboard chooser on press/hold.
                    delegate?.keyboardView(self, configureInputModeButton: button)
                } else {
                    button.addTarget(self, action: #selector(keyTapped(_:)), for: .touchUpInside)
                }
                stack.addArrangedSubview(button)

                let weight = keyWeight(key)
                if let reference = reference {
                    let proportional = button.widthAnchor.constraint(equalTo: reference.widthAnchor,
                                                                     multiplier: weight / referenceWeight)
                    proportional.priority = UILayoutPriority(999)
                    proportional.isActive = true
                } else {
                    reference = button
                    referenceWeight = weight
                }

                switch key {
                case .character: letterButtons.append(button)
                case .shift: shiftButton = button
                case .returnKey: returnButton = button
                default: break
                }
            }
            keyRows.addArrangedSubview(stack)
        }
        updateShiftLabels()
        updateReturnKey()
    }

    private func keyWeight(_ key: KeyboardKey) -> CGFloat {
        switch key {
        case .space: return 4.4
        case .returnKey: return 1.7
        case .numbers, .letters, .symbols, .delete, .shift: return 1.35
        case .nextKeyboard: return 1.05
        case .character: return 1
        }
    }

    private var keyFill: UIColor {
        let flat = UIAccessibility.isReduceTransparencyEnabled || traitCollection.accessibilityContrast == .high
        return flat ? GlassInk.key : GlassInk.key.withAlphaComponent(0.93)
    }

    private func style(_ button: KeyButton) {
        let text: String
        let accessibility: String
        switch button.key {
        case .character(let character):
            text = character
            accessibility = character
            button.backgroundColor = keyFill
            button.titleLabel?.font = .systemFont(ofSize: 21)
        case .shift:
            text = "⇧"; accessibility = "Shift"
            button.backgroundColor = GlassInk.utility
            button.titleLabel?.font = .systemFont(ofSize: 22)
        case .delete:
            text = "⌫"; accessibility = "Delete"
            button.backgroundColor = GlassInk.utility
            button.titleLabel?.font = .systemFont(ofSize: 20)
        case .letters:
            text = "ABC"; accessibility = "Letters"
            button.backgroundColor = GlassInk.utility
            button.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        case .numbers:
            text = "123"; accessibility = "Numbers"
            button.backgroundColor = GlassInk.utility
            button.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        case .symbols:
            text = "#+="; accessibility = "Symbols"
            button.backgroundColor = GlassInk.utility
            button.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        case .space:
            text = "space"; accessibility = "Space"
            button.backgroundColor = keyFill
            button.titleLabel?.font = .systemFont(ofSize: 15)
        case .returnKey:
            text = returnLabel; accessibility = returnLabel.capitalized
            button.backgroundColor = GlassInk.utility
            button.titleLabel?.font = .systemFont(ofSize: 13, weight: .medium)
        case .nextKeyboard:
            text = "🌐"; accessibility = "Switch keyboard"
            button.backgroundColor = GlassInk.utility
            button.titleLabel?.font = .systemFont(ofSize: 19)
            button.accessibilityHint = "Touch and hold for the keyboard chooser"
        }
        var icon: String?
        switch button.key {
        case .delete: icon = "delete.left"
        case .shift: icon = "shift"
        case .nextKeyboard: icon = "globe"
        default: icon = nil
        }
        if let icon = icon, let image = UIImage(systemName: icon,
            withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)) {
            button.setImage(image, for: .normal)
            button.setTitle(nil, for: .normal)
            button.tintColor = GlassInk.ink
        } else { button.setTitle(text, for: .normal) }
        if button.key == .returnKey {
            button.backgroundColor = glassAccent
            button.setTitleColor(GlassInk.onAccent, for: .normal)
            button.layer.borderColor = GlassInk.redEdge.resolvedColor(with: traitCollection).cgColor
        }
        button.accessibilityLabel = accessibility
        button.accessibilityTraits = .button
    }

    private var returnLabel: String {
        switch returnType {
        case .go: return "go"
        case .join: return "join"
        case .next: return "next"
        case .search, .google, .yahoo: return "search"
        case .send: return "send"
        case .done: return "done"
        case .route: return "route"
        case .continue: return "continue"
        case .emergencyCall: return "call"
        default: return "return"
        }
    }

    private func updateReturnKey() {
        returnButton?.setTitle(returnLabel, for: .normal)
        returnButton?.accessibilityLabel = returnLabel.capitalized
        returnButton?.isEnabled = returnEnabled
        returnButton?.alpha = returnEnabled ? 1 : 0.5
    }

    private func updateShiftLabels() {
        for button in letterButtons {
            guard case .character(let character) = button.key else { continue }
            let value = output(for: character)
            button.setTitle(value, for: .normal)
            button.accessibilityLabel = value
        }
        let icon = shift == .locked ? "capslock.fill" : (shift == .off ? "shift" : "shift.fill")
        shiftButton?.setImage(UIImage(systemName: icon, withConfiguration:
            UIImage.SymbolConfiguration(pointSize: 16, weight: .medium)), for: .normal)
        shiftButton?.tintColor = shift == .off ? GlassInk.ink : GlassInk.onAccent
        shiftButton?.backgroundColor = shift == .off ? GlassInk.utility : glassAccent
        returnButton?.backgroundColor = glassAccent
        returnButton?.layer.borderColor = GlassInk.redEdge.resolvedColor(with: traitCollection).cgColor
        shiftButton?.layer.borderColor = (shift == .off ? GlassInk.line : GlassInk.redEdge)
            .resolvedColor(with: traitCollection).cgColor
        shiftButton?.accessibilityValue = shift == .locked ? "Caps lock on" : (shift == .off ? "Off" : "On")
        shiftButton?.accessibilityHint = "Double tap rapidly for caps lock"
    }

    private func makeActionButton(title: String) -> UIButton {
        let button = UIButton(type: .custom)
        button.setTitle(title, for: .normal)
        button.setTitleColor(GlassInk.ink, for: .normal)
        button.setTitleColor(GlassInk.muted, for: .disabled)
        button.titleLabel?.font = UIFont.preferredFont(forTextStyle: .subheadline)
        button.titleLabel?.adjustsFontForContentSizeCategory = true
        button.titleLabel?.adjustsFontSizeToFitWidth = true
        button.titleLabel?.minimumScaleFactor = 0.65
        button.titleLabel?.lineBreakMode = .byTruncatingTail
        GlassInk.edge(button, radius: 11, traits: traitCollection)
        button.backgroundColor = GlassInk.card
        button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return button
    }

    /// Replaces the typing rows with an in-keyboard, scrollable confirmation or
    /// preview; no alerts or launches of other apps. The native globe remains.
    func showPanel(title: String, body: String, actions: [String]) {
        clearCandidateRows()
        panelBody.isHidden = false
        panelTitle.text = title
        panelBody.text = body
        panelBody.accessibilityLabel = body
        panelBody.setContentOffset(.zero, animated: false)
        panelActions.arrangedSubviews.forEach {
            panelActions.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }

        for (index, title) in actions.enumerated() {
            let button = makeActionButton(title: title)
            button.tag = index
            if index == 0 && actions.count > 1 {
                button.backgroundColor = glassAccent
                button.setTitleColor(GlassInk.onAccent, for: .normal)
            }
            button.addTarget(self, action: #selector(panelActionTapped(_:)), for: .touchUpInside)
            panelActions.addArrangedSubview(button)
        }
        content.isHidden = true
        panel.isHidden = false
        UIAccessibility.post(notification: .screenChanged, argument: panelTitle)
    }

    /// The controller has already filtered the provider's response. Row numbers
    /// are positional: never infer a replacement from rendered/truncated text.
    func showCandidates(title: String, original: String, candidates: [String], appendOnly: Bool) {
        // Drop the previous preview before rendering a new result batch.
        showPanel(title: title, body: "", actions: ["Back to keyboard"])
        panelBody.isHidden = true
        let count = min(candidates.count, 10)
        let lead = UILabel()
        lead.font = .preferredFont(forTextStyle: .footnote)
        lead.adjustsFontForContentSizeCategory = true
        lead.textColor = GlassInk.muted
        lead.numberOfLines = 0
        let kind = appendOnly ? "continuation" : "rewrite"
        lead.text = "\(count) \(kind)\(count == 1 ? "" : "s"). Tap one to preview."
        candidateStack.addArrangedSubview(lead)
        if !original.isEmpty {
            let excerpt = UILabel()
            excerpt.font = .preferredFont(forTextStyle: .footnote)
            excerpt.adjustsFontForContentSizeCategory = true
            excerpt.textColor = GlassInk.muted
            let prefix = appendOnly ? "After" : "Original"
            excerpt.text = "\(prefix): \(original)"
            excerpt.numberOfLines = 2
            excerpt.lineBreakMode = .byTruncatingTail
            candidateStack.addArrangedSubview(excerpt)
        }
        for (index, text) in candidates.prefix(10).enumerated() {
            let row = CandidateRow(index: index, count: count, text: text, tint: glassDetail)
            row.addTarget(self, action: #selector(candidateTapped(_:)), for: .touchUpInside)
            candidateStack.addArrangedSubview(row)
        }
        candidateScroll.isHidden = false
        candidateScroll.setContentOffset(.zero, animated: false)
        // showPanel moves VoiceOver to the panel title.
    }

    @objc private func candidateTapped(_ sender: CandidateRow) {
        guard !candidateScroll.isHidden, !panel.isHidden else { return }
        delegate?.keyboardView(self, didChooseCandidateAt: sender.tag)
    }

    private func clearCandidateRows() {
        candidateScroll.isHidden = true
        candidateStack.arrangedSubviews.forEach {
            candidateStack.removeArrangedSubview($0)
            $0.removeFromSuperview()
        }
    }

    func showKeys() {
        // Do not retain reviewed text in a hidden UITextView after dismissal.
        clearCandidateRows()
        panelBody.text = nil
        panelBody.accessibilityLabel = nil
        panelTitle.text = nil
        panel.isHidden = true
        content.isHidden = false
    }

    @objc private func keyTapped(_ sender: KeyButton) {
        guard sender.isEnabled else { return }
        delegate?.keyboardView(self, didTapKey: sender.key)
    }

    @objc private func panelActionTapped(_ sender: UIButton) {
        delegate?.keyboardView(self, didChoosePanelAction: sender.tag)
    }
}

extension KeyboardView: SuggestionBarDelegate {
    func suggestionBar(_ bar: SuggestionBar, didSelectSuggestionAt index: Int) {
        delegate?.keyboardView(self, didSelectSuggestionAt: index)
    }
}
