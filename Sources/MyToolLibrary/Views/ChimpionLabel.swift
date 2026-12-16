#if canImport(UIKit)
import UIKit

/// 可替代 QMUILabel 的 UILabel 子类。
/// 支持内容内边距、尾部折叠视图、长按复制及高亮背景色。
/// - Note: 显式指定 ObjC 类名，方便在 XIB / Storyboard 中直接使用 ChimpionLabel。
@objc(ChimpionLabel)
open class ChimpionLabel: UILabel {

    // MARK: - 公开属性

    /// 文本区域的内边距，默认 .zero
    open var contentEdgeInsets: UIEdgeInsets = .zero {
        didSet {
            invalidateIntrinsicContentSize()
            setNeedsDisplay()
            setNeedsLayout()
        }
    }

    /// 文本被截断时显示在尾部的视图，通常用于「展开更多」入口
    open var truncatingTailView: UIView? {
        didSet {
            guard oldValue !== truncatingTailView else { return }
            oldValue?.removeFromSuperview()
            if let truncatingTailView {
                truncatingTailView.isHidden = true
                addSubview(truncatingTailView)
            }
            setNeedsLayout()
        }
    }

    /// 是否允许长按复制文本，默认 false
    @IBInspectable open var canPerformCopyAction: Bool = false {
        didSet {
            updateCopySupport()
        }
    }

    /// 复制菜单标题，nil 时使用系统默认的「复制」
    @IBInspectable open var menuItemTitleForCopyAction: String?

    /// 高亮时的背景色。UITableViewCell 高亮或长按复制时生效
    @IBInspectable open var highlightedBackgroundColor: UIColor? {
        didSet {
            updateHighlightedBackgroundColor()
        }
    }

    /// 点击复制后的回调
    open var didCopyBlock: ((ChimpionLabel, String) -> Void)?

    /// 正常状态下的背景色。高亮时不直接写入 layer，避免复制菜单显示期间颜色闪烁
    open override var backgroundColor: UIColor? {
        get { normalBackgroundColor ?? super.backgroundColor }
        set {
            normalBackgroundColor = newValue
            if !isHighlighted {
                super.backgroundColor = newValue
            }
        }
    }

    open override var isHighlighted: Bool {
        didSet {
            updateHighlightedBackgroundColor()
        }
    }

    // MARK: - 私有属性

    private var normalBackgroundColor: UIColor?
    private var longPressGestureRecognizer: UILongPressGestureRecognizer?
    private var userInteractionEnabledBeforeCopy = true
    private var editMenuInteraction: Any?

    // MARK: - 初始化

    public convenience init() {
        self.init(frame: .zero)
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required public init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        normalBackgroundColor = super.backgroundColor
    }

    // MARK: - 布局与绘制

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        let horizontalInsets = contentEdgeInsets.left + contentEdgeInsets.right
        let verticalInsets = contentEdgeInsets.top + contentEdgeInsets.bottom
        let availableSize = CGSize(
            width: max(0, size.width - horizontalInsets),
            height: max(0, size.height - verticalInsets)
        )
        var fittedSize = super.sizeThatFits(availableSize)
        fittedSize.width += horizontalInsets
        fittedSize.height += verticalInsets
        return fittedSize
    }

    open override var intrinsicContentSize: CGSize {
        let preferredWidth = preferredMaxLayoutWidth > 0 ? preferredMaxLayoutWidth : CGFloat.greatestFiniteMagnitude
        return sizeThatFits(CGSize(width: preferredWidth, height: CGFloat.greatestFiniteMagnitude))
    }

    open override func textRect(forBounds bounds: CGRect, limitedToNumberOfLines numberOfLines: Int) -> CGRect {
        super.textRect(forBounds: bounds.inset(by: contentEdgeInsets), limitedToNumberOfLines: numberOfLines)
    }

    open override func drawText(in rect: CGRect) {
        var contentRect = rect.inset(by: contentEdgeInsets)
        // 与单行换行模式下的系统绘制行为保持一致，避免上下边距导致文字裁切
        if numberOfLines == 1 && (lineBreakMode == .byWordWrapping || lineBreakMode == .byCharWrapping) {
            contentRect.size.height += contentEdgeInsets.top * 2
        }
        super.drawText(in: contentRect)
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        guard let truncatingTailView else { return }

        bringSubviewToFront(truncatingTailView)
        let contentRect = bounds.inset(by: contentEdgeInsets)
        let lineHeight = max(font.lineHeight, 1)
        let tailSize = truncatingTailView.sizeThatFits(CGSize(width: contentRect.width, height: lineHeight))
        truncatingTailView.frame = CGRect(
            x: contentRect.maxX - tailSize.width,
            y: contentRect.maxY - lineHeight,
            width: tailSize.width,
            height: lineHeight
        )
        truncatingTailView.isHidden = !isTextTruncated(in: contentRect.size)
    }

    private func isTextTruncated(in size: CGSize) -> Bool {
        guard numberOfLines != 0, size.width > 0, size.height > 0 else { return false }
        let fittedSize = super.sizeThatFits(CGSize(width: size.width, height: CGFloat.greatestFiniteMagnitude))
        return fittedSize.height > size.height + 1
    }

    // MARK: - 高亮背景色

    private func updateHighlightedBackgroundColor() {
        let targetColor = isHighlighted ? (highlightedBackgroundColor ?? normalBackgroundColor) : normalBackgroundColor
        super.backgroundColor = targetColor
    }

    // MARK: - 长按复制

    private func updateCopySupport() {
        if canPerformCopyAction {
            guard longPressGestureRecognizer == nil else { return }
            userInteractionEnabledBeforeCopy = isUserInteractionEnabled
            isUserInteractionEnabled = true

            let recognizer = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
            longPressGestureRecognizer = recognizer
            addGestureRecognizer(recognizer)

            if #available(iOS 16.0, *) {
                // iOS 16+ 使用 UIEditMenuInteraction，菜单关闭回调在代理方法中处理
            } else {
                NotificationCenter.default.addObserver(
                    self,
                    selector: #selector(handleMenuWillHide(_:)),
                    name: UIMenuController.willHideMenuNotification,
                    object: nil
                )
            }
        } else {
            guard let recognizer = longPressGestureRecognizer else { return }
            removeGestureRecognizer(recognizer)
            longPressGestureRecognizer = nil
            isUserInteractionEnabled = userInteractionEnabledBeforeCopy

            if #available(iOS 16.0, *) {
                (editMenuInteraction as? UIEditMenuInteraction)?.dismissMenu()
                editMenuInteraction = nil
            } else {
                NotificationCenter.default.removeObserver(self, name: UIMenuController.willHideMenuNotification, object: nil)
            }
        }
    }

    open override var canBecomeFirstResponder: Bool {
        canPerformCopyAction
    }

    open override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if canPerformCopyAction && (action == #selector(copyTextFromMenu) || action == #selector(copy(_:))) {
            return true
        }
        return super.canPerformAction(action, withSender: sender)
    }

    open override func copy(_ sender: Any?) {
        copyText()
    }

    @objc private func copyTextFromMenu() {
        copyText()
    }

    private func copyText() {
        guard canPerformCopyAction, let text, !text.isEmpty else { return }
        UIPasteboard.general.string = text
        didCopyBlock?(self, text)
    }

    @objc private func handleLongPress(_ recognizer: UILongPressGestureRecognizer) {
        guard canPerformCopyAction else { return }

        switch recognizer.state {
        case .began:
            isHighlighted = true
            let location = recognizer.location(in: self)
            if #available(iOS 16.0, *) {
                let interaction = makeEditMenuInteraction()
                let configuration = UIEditMenuConfiguration(
                    identifier: "com.chimpiontools.label.copy" as NSString,
                    sourcePoint: location
                )
                interaction.presentEditMenu(with: configuration)
            } else {
                becomeFirstResponder()
                let title = menuItemTitleForCopyAction ?? "复制"
                UIMenuController.shared.menuItems = [UIMenuItem(title: title, action: #selector(copyTextFromMenu))]
                UIMenuController.shared.showMenu(from: self, rect: bounds)
            }
        case .ended, .cancelled, .failed:
            isHighlighted = false
        default:
            break
        }
    }

    @objc private func handleMenuWillHide(_ notification: Notification) {
        isHighlighted = false
    }

    @available(iOS 16.0, *)
    private func makeEditMenuInteraction() -> UIEditMenuInteraction {
        if let interaction = editMenuInteraction as? UIEditMenuInteraction {
            return interaction
        }
        let interaction = UIEditMenuInteraction(delegate: self)
        addInteraction(interaction)
        editMenuInteraction = interaction
        return interaction
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }
}

// MARK: - UIEditMenuInteractionDelegate

@available(iOS 16.0, *)
extension ChimpionLabel: UIEditMenuInteractionDelegate {

    public func editMenuInteraction(
        _ interaction: UIEditMenuInteraction,
        menuFor configuration: UIEditMenuConfiguration,
        suggestedActions: [UIMenuElement]
    ) -> UIMenu? {
        let title = menuItemTitleForCopyAction ?? "复制"
        let copyAction = UIAction(title: title, image: UIImage(systemName: "doc.on.doc")) { [weak self] _ in
            self?.copyText()
        }
        return UIMenu(title: "", children: [copyAction])
    }

    public func editMenuInteraction(
        _ interaction: UIEditMenuInteraction,
        willDismissMenuFor configuration: UIEditMenuConfiguration,
        animator: any UIEditMenuInteractionAnimating
    ) {
        isHighlighted = false
    }
}
#endif
