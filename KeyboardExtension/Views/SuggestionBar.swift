import UIKit

protocol SuggestionBarDelegate: AnyObject {
    func suggestionBar(_ bar: SuggestionBar, didSelectSuggestionAt index: Int)
}

/// A reusable, accessible row. Button identities are positions, never their
/// displayed text, so the controller can validate the original edit intent.
final class SuggestionBar: UIView {
    weak var delegate: SuggestionBarDelegate?

    private let stack = UIStackView()
    private let placeholder = UILabel()
    private var buttons: [UIButton] = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        setup()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setup()
    }

    private func setup() {
        backgroundColor = GlassInk.card
        GlassInk.edge(self, radius: 9, traits: traitCollection)
        directionalLayoutMargins = NSDirectionalEdgeInsets(top: 2, leading: 4, bottom: 2, trailing: 4)

        stack.axis = .horizontal
        stack.alignment = .fill
        stack.distribution = .fillEqually
        stack.spacing = 5
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        placeholder.font = .preferredFont(forTextStyle: .footnote)
        placeholder.adjustsFontForContentSizeCategory = true
        placeholder.textAlignment = .center
        placeholder.textColor = GlassInk.muted
        placeholder.numberOfLines = 2
        placeholder.translatesAutoresizingMaskIntoConstraints = false
        placeholder.isAccessibilityElement = true
        addSubview(placeholder)

        let margins = layoutMarginsGuide
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: margins.topAnchor),
            stack.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
            stack.bottomAnchor.constraint(equalTo: margins.bottomAnchor),
            placeholder.topAnchor.constraint(equalTo: margins.topAnchor),
            placeholder.leadingAnchor.constraint(equalTo: margins.leadingAnchor),
            placeholder.trailingAnchor.constraint(equalTo: margins.trailingAnchor),
            placeholder.bottomAnchor.constraint(equalTo: margins.bottomAnchor)
        ])

        for index in 0..<3 {
            let button = UIButton(type: .custom)
            button.tag = index
            button.setTitleColor(GlassInk.ink, for: .normal)
            button.setTitleColor(GlassInk.muted, for: .highlighted)
            button.titleLabel?.font = UIFont.preferredFont(forTextStyle: .subheadline)
            button.titleLabel?.adjustsFontForContentSizeCategory = true
            button.titleLabel?.adjustsFontSizeToFitWidth = true
            button.titleLabel?.minimumScaleFactor = 0.65
            button.titleLabel?.lineBreakMode = .byTruncatingTail
            button.backgroundColor = GlassInk.utility
            GlassInk.edge(button, radius: 7, traits: traitCollection)
            button.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            button.addTarget(self, action: #selector(suggestionTapped(_:)), for: .touchUpInside)
            buttons.append(button)
            stack.addArrangedSubview(button)
        }
        updateSuggestions([])
    }

    func refreshChrome() {
        GlassInk.edge(self, radius: 9, traits: traitCollection)
        for button in buttons {
            GlassInk.edge(button, radius: 7, traits: traitCollection)
        }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection)
            || traitCollection.accessibilityContrast != previousTraitCollection?.accessibilityContrast {
            refreshChrome()
        }
    }

    func updateSuggestions(_ suggestions: [String], status: String = "Suggestions appear as you type") {
        let displayed = Array(suggestions.prefix(3))
        placeholder.text = status
        placeholder.accessibilityLabel = status
        placeholder.isHidden = !displayed.isEmpty
        stack.isHidden = displayed.isEmpty

        for (index, button) in buttons.enumerated() {
            let text = displayed.indices.contains(index) ? displayed[index] : nil
            button.setTitle(text, for: .normal)
            button.accessibilityLabel = text.map { "Suggestion: \($0)" }
            button.accessibilityHint = "Double tap to apply the suggestion"
            button.isHidden = text == nil
            button.isEnabled = text != nil
        }
    }

    @objc private func suggestionTapped(_ sender: UIButton) {
        guard !sender.isHidden, sender.isEnabled else { return }
        delegate?.suggestionBar(self, didSelectSuggestionAt: sender.tag)
    }
}
