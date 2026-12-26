import SwiftUI
import UniformTypeIdentifiers

struct ComposerField: UIViewRepresentable {
    let placeholder: String
    @Binding var text: String
    @Binding var focused: Bool
    let takesImages: Bool
    let onScreen: Bool
    let onImages: ([UIImage]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(text: $text, focused: $focused) }

    func makeUIView(context: Context) -> ComposerTextView {
        let view = ComposerTextView()
        view.delegate = context.coordinator
        return view
    }

    func updateUIView(_ view: ComposerTextView, context: Context) {
        context.coordinator.text = $text
        context.coordinator.focused = $focused
        view.isHidden = !onScreen
        view.takesImages = takesImages
        view.onImages = onImages
        view.placeholder = placeholder
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(context.environment.dynamicTypeSize))
        let base = UIFont(name: HF.uiName, size: 17) ?? .systemFont(ofSize: 17)
        let font = UIFontMetrics(forTextStyle: .body).scaledFont(for: base, compatibleWith: traits)
        if view.font != font { view.font = font }
        if view.text != text { view.replaceText(text) }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView view: ComposerTextView, context: Context) -> CGSize? {
        guard let width = proposal.width, width.isFinite, width > 0, let line = view.font?.lineHeight else { return nil }
        let height = view.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: width, height: min(max(height, line), line * 6).rounded(.up))
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var text: Binding<String>
        var focused: Binding<Bool>
        init(text: Binding<String>, focused: Binding<Bool>) { self.text = text; self.focused = focused }
        func textViewDidBeginEditing(_ view: UITextView) { focused.wrappedValue = true }
        func textViewDidEndEditing(_ view: UITextView) { focused.wrappedValue = false }
        func textViewDidChange(_ view: UITextView) {
            text.wrappedValue = view.text
            view.setNeedsLayout()
        }
    }
}

final class ComposerTextView: UITextView {
    var takesImages = false
    var onImages: ([UIImage]) -> Void = { _ in }
    var placeholder = "" {
        didSet {
            placeholderLabel.text = placeholder
            accessibilityLabel = placeholder
        }
    }
    private let placeholderLabel = UILabel()

    init() {
        super.init(frame: .zero, textContainer: nil)
        backgroundColor = .clear
        textColor = .herdr("foreground")
        textContainerInset = .zero
        textContainer.lineFragmentPadding = 0
        accessibilityIdentifier = "composer"
        placeholderLabel.textColor = .herdr("muted")
        placeholderLabel.isAccessibilityElement = false
        addSubview(placeholderLabel)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func layoutSubviews() {
        super.layoutSubviews()
        placeholderLabel.font = font
        placeholderLabel.isHidden = hasText
        placeholderLabel.frame = CGRect(x: 0, y: 0, width: bounds.width, height: font?.lineHeight ?? 0)
        if contentSize.height <= bounds.height, contentOffset != .zero { contentOffset = .zero }
    }

    func replaceText(_ new: String) {
        let caret = selectedRange.location
        let atEnd = caret >= textStorage.length
        text = new
        let end = textStorage.length
        selectedRange = NSRange(location: atEnd ? end : min(caret, end), length: 0)
        setNeedsLayout()
    }

    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(paste(_:)), takesImages, !Self.imageTypes(.general).allSatisfy(\.isEmpty) { return true }
        return super.canPerformAction(action, withSender: sender)
    }

    override func paste(_ sender: Any?) {
        let board = UIPasteboard.general
        let images = takesImages ? Self.images(board) : []
        guard !images.isEmpty else { super.paste(sender); return }
        onImages(images)
        let words = (board.strings ?? []).filter { !$0.isEmpty && !Self.isURL($0) }
        if !words.isEmpty { insertText(words.joined(separator: "\n")) }
    }

    private static func imageTypes(_ board: UIPasteboard) -> [[String]] {
        (board.types(forItemSet: nil) ?? []).map { $0.filter { UTType($0)?.conforms(to: .image) == true } }
    }

    private static func images(_ board: UIPasteboard) -> [UIImage] {
        imageTypes(board).enumerated().compactMap { index, types in
            types.lazy.compactMap { board.data(forPasteboardType: $0, inItemSet: IndexSet(integer: index))?.first.flatMap(UIImage.init(data:)) }.first
        }
    }

    private static func isURL(_ text: String) -> Bool {
        let word = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !word.contains(where: \.isWhitespace), let scheme = URL(string: word)?.scheme?.lowercased() else { return false }
        return ["http", "https", "data"].contains(scheme)
    }
}
