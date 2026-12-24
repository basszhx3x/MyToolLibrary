#if canImport(UIKit)
import UIKit

// MARK: - Delegate

/// 对标 QMUITextViewDelegate，在系统 UITextViewDelegate 基础上补充高度变化、return 键与 maximumTextLength 相关回调。
/// 与 QMUI 一致，所有方法均为可选实现（`@objc optional`）。
@objc public protocol ChimpionTextViewDelegate: UITextViewDelegate {
    /// 输入框高度发生变化时的回调。
    /// 实现该方法后，文字输入过程中会持续计算新内容高度并通知 delegate。
    /// - Note: 仅当内容高度与当前 bounds 高度不一致时才会调用，无需在内部再次判断。
    @objc optional func textView(_ textView: ChimpionTextView, newHeightAfterTextChanged height: CGFloat)

    /// 用户点击键盘 return 按钮时回调（return 本质是插入 "\n"）。
    /// 返回 true 表示拦截本次换行（通常用于「发送」等场景），"\n" 不会被输入；返回 false 则继续走正常输入流程。
    @objc optional func textViewShouldReturn(_ textView: ChimpionTextView) -> Bool

    /// 在内部逻辑允许输入（未超过 maximumTextLength）后再次询问业务是否允许本次输入。
    /// 若业务在此返回 false，则输入被拦截，且不会触发 `textView(_:didPreventTextChangeInRange:replacementText:)`。
    @objc optional func textView(_ textView: ChimpionTextView,
                                 shouldChangeTextIn range: NSRange,
                                 replacementText text: String,
                                 originalValue: Bool) -> Bool

    /// 配合 `maximumTextLength` 使用，在输入文字超过限制被截断时回调。
    /// - Parameters:
    ///   - range: 要变化的文字位置，length > 0 表示被自动裁剪前已有一段文字被选中
    ///   - replacementText: 要变化的文字；若由文字变化通知兜底截断则为被裁掉的后缀
    @objc optional func textView(_ textView: ChimpionTextView,
                                 didPreventTextChangeInRange range: NSRange,
                                 replacementText: String?)
}

// MARK: - ChimpionTextView

/// 对标 QMUITextView 的自定义多行输入框，纯 UIKit 实现，不依赖 QMUIKit。
///
/// 支持特性：
/// 1. 自定义 placeholder 及 placeholderColor，样式自动跟随 typingAttributes / font / textAlignment；
/// 2. 文字变化时计算内容高度并通知 delegate（`newHeightAfterTextChanged`）；
/// 3. 限制最大高度（maximumHeight）；
/// 4. 限制输入文本最大长度（maximumTextLength，支持非 ASCII 字符按 2 计）；
/// 5. 通过代码修改 text / attributedText 时可自动触发 `UITextViewDelegate.textViewDidChange` 与文字变化通知；
/// 6. 修正自然换行时 contentOffset 未考虑 textContainerInset.bottom 的滚动位置问题。
///
/// - Note: 显式指定 ObjC 类名，方便在 XIB / Storyboard 中使用。
@objc(ChimpionTextView)
open class ChimpionTextView: UITextView {

    // MARK: - Public Properties

    /// 通过 `setText:`、`setAttributedText:` 等方式修改文字时，是否自动触发 `textViewDidChange:` 与文字变化通知。
    /// 默认为 true（系统 UITextView 默认为 NO）。
    @IBInspectable
    open var shouldResponseToProgrammaticallyTextChanges: Bool = true

    /// 允许输入的最大文字长度，默认 Int.max（不限制）。
    @IBInspectable
    open var maximumTextLength: Int = Int.max

    /// 计算 maximumTextLength 时是否把非 ASCII 字符按 2 计算，默认 false。
    @IBInspectable
    open var shouldCountingNonASCIICharacterAsTwo: Bool = false

    /// placeholder 文字。
    @IBInspectable
    open var placeholder: String? {
        didSet {
            updatePlaceholderStyle()
        }
    }

    /// placeholder 文字颜色，默认 RGB(196, 200, 208)（与 QMUI 默认一致）。
    @IBInspectable
    open var placeholderColor: UIColor? {
        didSet {
            updatePlaceholderStyle()
        }
    }

    /// placeholder 在默认位置上的偏移（默认位置会自动根据 textContainerInset、contentInset 调整）。
    open var placeholderMargins: UIEdgeInsets = .zero {
        didSet {
            setNeedsLayout()
        }
    }

    /// 最大高度，设置后超过该高度的 frame 不生效。默认 .greatestFiniteMagnitude（无限制）。
    open var maximumHeight: CGFloat = .greatestFiniteMagnitude {
        didSet {
            if frame.height > maximumHeight {
                frame.size.height = maximumHeight
            }
            invalidateIntrinsicContentSize()
        }
    }

    /// 在 `shouldChangeTextIn` 期间是否正在执行删除。
    /// 特别注意：输入框为空时继续点删除也会触发，只能通过该属性区分。
    open var isDeletingDuringTextChange: Bool = false

    /// 控制输入框是否出现「粘贴」菜单。
    open var canPerformPasteActionBlock: ((_ sender: Any?, _ superReturnValue: Bool) -> Bool)?

    /// 接管「粘贴」事件响应，返回 true 表示执行完 block 后继续调用系统默认实现。
    open var pasteBlock: ((_ sender: Any?) -> Bool)?

    // MARK: - Internal

    private let proxy = ChimpionTextViewProxy()
    private weak var userDelegate: UITextViewDelegate?
    private let placeholderLabel = UILabel()
    private var postInitializationMethodCalled = false
    private var shouldRejectSystemScroll = false
    private var isSettingTextByShouldChange = false

    /// 覆写 delegate：系统始终只看到内部 proxy；业务赋值同时同步给 proxy，由 proxy 转发未处理的方法。
    open override var delegate: UITextViewDelegate? {
        get { userDelegate }
        set {
            userDelegate = newValue
            proxy.userDelegate = newValue
        }
    }

    // MARK: - Init

    public override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        didInitialize()
    }

    public convenience init(frame: CGRect) {
        self.init(frame: frame, textContainer: nil)
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        didInitialize()
    }

    open func didInitialize() {
        proxy.textView = self
        super.delegate = proxy

        scrollsToTop = false
        contentInsetAdjustmentBehavior = .never
        placeholderColor = UIColor(red: 196.0 / 255.0, green: 200.0 / 255.0, blue: 208.0 / 255.0, alpha: 1.0)
        placeholderMargins = .zero
        maximumHeight = .greatestFiniteMagnitude
        maximumTextLength = Int.max
        shouldResponseToProgrammaticallyTextChanges = true

        placeholderLabel.font = font ?? UIFont.systemFont(ofSize: 12.0)
        placeholderLabel.textColor = placeholderColor
        placeholderLabel.numberOfLines = 0
        placeholderLabel.backgroundColor = .clear
        placeholderLabel.isUserInteractionEnabled = false
        placeholderLabel.alpha = 0
        addSubview(placeholderLabel)
        sendSubviewToBack(placeholderLabel)

        NotificationCenter.default.addObserver(self,
                                               selector: #selector(handleTextChanged(_:)),
                                               name: UITextView.textDidChangeNotification,
                                               object: self)

        postInitializationMethodCalled = true
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        super.delegate = nil
    }

    // MARK: - Placeholder

    private func updatePlaceholderStyle() {
        guard let placeholder, !placeholder.isEmpty else {
            placeholderLabel.attributedText = nil
            placeholderLabel.alpha = 0
            setNeedsLayout()
            return
        }
        var attributes = typingAttributes
        attributes[.font] = font ?? UIFont.systemFont(ofSize: 12.0)
        attributes[.foregroundColor] = placeholderColor
        placeholderLabel.attributedText = NSAttributedString(string: placeholder, attributes: attributes)
        placeholderLabel.textAlignment = textAlignment
        sendSubviewToBack(placeholderLabel)
        setNeedsLayout()
        updatePlaceholderLabelHidden()
    }

    private func updatePlaceholderLabelHidden() {
        let shouldShow = (text ?? "").isEmpty && (placeholder?.isEmpty == false)
        placeholderLabel.alpha = shouldShow ? 1 : 0
    }

    private var allInsets: UIEdgeInsets {
        let padding = textContainer.lineFragmentPadding
        var containerInset = textContainerInset
        if #available(iOS 17.0, *) {
            containerInset.top = max(containerInset.top, 0)
            containerInset.left = max(containerInset.left, 0)
            containerInset.bottom = max(containerInset.bottom, 0)
            containerInset.right = max(containerInset.right, 0)
        }
        let adjusted = adjustedContentInset
        // lineFragmentPadding 只作用于水平方向，与 QMUI 的 allInsets 保持一致
        return UIEdgeInsets(
            top: containerInset.top + placeholderMargins.top + adjusted.top,
            left: containerInset.left + placeholderMargins.left + padding + adjusted.left,
            bottom: containerInset.bottom + placeholderMargins.bottom + adjusted.bottom,
            right: containerInset.right + placeholderMargins.right + padding + adjusted.right
        )
    }

    private func preferredPlaceholderFrame(with size: CGSize) -> CGRect {
        guard let placeholder, !placeholder.isEmpty else { return .zero }
        let insets = allInsets
        let adjusted = adjustedContentInset
        let labelMargins = UIEdgeInsets(top: insets.top - adjusted.top,
                                        left: insets.left - adjusted.left,
                                        bottom: insets.bottom - adjusted.bottom,
                                        right: insets.right - adjusted.right)
        let limitWidth = size.width - insets.left - insets.right
        let limitHeight = size.height - insets.top - insets.bottom
        guard limitWidth > 0, limitHeight > 0 else { return .zero }

        var labelSize = placeholderLabel.sizeThatFits(CGSize(width: limitWidth, height: limitHeight))
        // 宽高无约束（sizeThatFits 传入 CGSizeZero / 超大值）时取 label 实际内容宽度
        if size.width >= CGFloat.greatestFiniteMagnitude / 2 || limitWidth >= CGFloat.greatestFiniteMagnitude / 2 || limitWidth.isInfinite {
            labelSize.width = min(limitWidth, labelSize.width)
        } else {
            labelSize.width = limitWidth
        }
        labelSize.height = min(limitHeight, labelSize.height)
        return CGRect(x: labelMargins.left, y: labelMargins.top, width: labelSize.width, height: labelSize.height)
    }

    // MARK: - Style Overrides

    open override var font: UIFont? {
        didSet { updatePlaceholderStyle() }
    }

    open override var textColor: UIColor? {
        didSet { updatePlaceholderStyle() }
    }

    open override var textAlignment: NSTextAlignment {
        didSet { updatePlaceholderStyle() }
    }

    open override var typingAttributes: [NSAttributedString.Key: Any] {
        didSet { updatePlaceholderStyle() }
    }

    open override var text: String? {
        didSet {
            guard shouldResponseToProgrammaticallyTextChanges, (oldValue ?? "") != (text ?? "") else { return }
            fireProgrammaticTextChangeIfNeeded()
        }
    }

    open override var attributedText: NSAttributedString? {
        didSet {
            guard shouldResponseToProgrammaticallyTextChanges, (oldValue?.string ?? "") != (attributedText?.string ?? "") else { return }
            fireProgrammaticTextChangeIfNeeded()
        }
    }

    /// 最近一次派发文字变化事件时的文本（空串与 nil 视为同一状态），用于避免 text 与 attributedText 两个 setter 重复派发。
    private var lastFiredText: String?

    private func normalizedTextForNotification() -> String? {
        let current = text ?? ""
        return current.isEmpty ? nil : current
    }

    private func fireProgrammaticTextChangeIfNeeded() {
        guard !isSettingTextByShouldChange else { return }
        let normalized = normalizedTextForNotification()
        guard normalized != lastFiredText else { return }
        lastFiredText = normalized
        userDelegate?.textViewDidChange?(self)
        NotificationCenter.default.post(name: UITextView.textDidChangeNotification, object: self)
    }

    func setTextForShouldChange(_ text: String) {
        isSettingTextByShouldChange = true
        self.text = text
        isSettingTextByShouldChange = false
        // 无论 shouldResponseToProgrammaticallyTextChanges 与否，截断后都需要通知业务并重新计算高度（与 QMUI 一致）
        lastFiredText = normalizedTextForNotification()
        userDelegate?.textViewDidChange?(self)
        NotificationCenter.default.post(name: UITextView.textDidChangeNotification, object: self)
    }

    // MARK: - Layout

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        var fitSize = size
        if fitSize.width <= 0 { fitSize.width = .greatestFiniteMagnitude }
        if fitSize.height <= 0 { fitSize.height = .greatestFiniteMagnitude }

        var result: CGSize
        if let placeholder, !placeholder.isEmpty, (text ?? "").isEmpty {
            let insets = allInsets
            let frame = preferredPlaceholderFrame(with: fitSize)
            result = CGSize(width: frame.width + insets.left + insets.right,
                            height: frame.height + insets.top + insets.bottom)
        } else {
            result = super.sizeThatFits(fitSize)
        }
        result.height = min(result.height, maximumHeight)
        return result
    }

    private func flattenRect(_ rect: CGRect) -> CGRect {
        CGRect(x: floor(rect.origin.x),
               y: floor(rect.origin.y),
               width: floor(rect.size.width),
               height: floor(rect.size.height))
    }

    open override var frame: CGRect {
        get { super.frame }
        set {
            var newFrame = newValue
            if postInitializationMethodCalled {
                newFrame.size.height = min(newFrame.size.height, maximumHeight)
            }
            // 对 frame 取整，避免带小数点的 frame 导致右侧出现细线
            newFrame = flattenRect(newFrame)

            // 系统 UITextView 只要调用 setFrame: 就会触发 setContentOffset，可能引起最后一行输入抖动，这里屏蔽无尺寸变化时的滚动
            let sizeChanged = newFrame.size != super.frame.size
            if !sizeChanged { shouldRejectSystemScroll = true }
            super.frame = newFrame
            if !sizeChanged { shouldRejectSystemScroll = false }
        }
    }

    open override var bounds: CGRect {
        get { super.bounds }
        set { super.bounds = flattenRect(newValue) }
    }

    open override var contentOffset: CGPoint {
        get { super.contentOffset }
        set {
            guard !shouldRejectSystemScroll else { return }
            super.contentOffset = newValue
        }
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        if placeholder?.isEmpty == false {
            placeholderLabel.frame = preferredPlaceholderFrame(with: bounds.size)
        }
        updatePlaceholderLabelHidden()
    }

    open override func draw(_ rect: CGRect) {
        super.draw(rect)
        updatePlaceholderLabelHidden()
    }

    open override func setContentOffset(_ contentOffset: CGPoint, animated: Bool) {
        guard !shouldRejectSystemScroll else { return }
        super.setContentOffset(contentOffset, animated: animated)
    }

    // MARK: - Text Length

    func length(of string: String) -> Int {
        shouldCountingNonASCIICharacterAsTwo ? string.chimpion_lengthWhenCountingNonASCIICharacterAsTwo : string.utf16.count
    }

    func convertUITextRange(from range: NSRange) -> UITextRange? {
        let textLength = (text ?? "").utf16.count
        guard range.location != NSNotFound, NSMaxRange(range) <= textLength else { return nil }
        let beginning = beginningOfDocument
        guard let start = position(from: beginning, offset: range.location),
              let end = position(from: beginning, offset: NSMaxRange(range)) else { return nil }
        return textRange(from: start, to: end)
    }

    private func flatten(_ value: CGFloat) -> CGFloat {
        floor(value * 1000) / 1000
    }

    // MARK: - Handle Text Changed

    @objc private func handleTextChanged(_ sender: Any) {
        if let notification = sender as? Notification, (notification.object as? AnyObject) !== self { return }

        if placeholder?.isEmpty == false {
            updatePlaceholderLabelHidden()
        }
        // 同步最近文本，避免后续程序设置相同文本时重复派发
        lastFiredText = normalizedTextForNotification()

        // 系统三指撤销/重做在达到最大长度限制时可能引发 crash
        if maximumTextLength < Int.max, undoManager?.isUndoing == true || undoManager?.isRedoing == true {
            return
        }

        // 中文输入法选词可能绕过 shouldChangeTextIn，这里兜底截断
        if markedTextRange == nil, let currentText = text, length(of: currentText) > maximumTextLength {
            let finalText = currentText.chimpion_substringAvoidBreakingUpCharacterSequences(
                withRange: NSRange(location: 0, length: maximumTextLength),
                lessValue: true,
                countingNonASCIICharacterAsTwo: shouldCountingNonASCIICharacterAsTwo
            )
            let replacementText = (currentText as NSString).substring(from: finalText.utf16.count)
            isSettingTextByShouldChange = true
            text = finalText
            isSettingTextByShouldChange = false
            lastFiredText = normalizedTextForNotification()
            if ChimpionTextViewProxy.delegate(userDelegate, respondsTo: #selector(ChimpionTextViewDelegate.textView(_:didPreventTextChangeInRange:replacementText:))),
               let chimpionDelegate = userDelegate as? ChimpionTextViewDelegate {
                chimpionDelegate.textView?(self, didPreventTextChangeInRange: selectedRange, replacementText: replacementText)
            }
        }

        guard isEditable else { return }

        if ChimpionTextViewProxy.delegate(userDelegate, respondsTo: #selector(ChimpionTextViewDelegate.textView(_:newHeightAfterTextChanged:))),
           let chimpionDelegate = userDelegate as? ChimpionTextViewDelegate {
            let resultHeight = flatten(sizeThatFits(CGSize(width: bounds.width, height: .greatestFiniteMagnitude)).height)
            if resultHeight != flatten(bounds.height) {
                chimpionDelegate.textView?(self, newHeightAfterTextChanged: resultHeight)
            }
        }

        guard window != nil else { return }
        // 延迟一次，避免被系统换行时自身的滚动覆盖
        DispatchQueue.main.async { [weak self] in
            guard let self, self.window != nil else { return }
            self.shouldRejectSystemScroll = true
            self.scrollRangeToVisible(self.selectedRange)
            self.shouldRejectSystemScroll = false
        }
    }

    // MARK: - Paste Action

    open override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        let superReturnValue = super.canPerformAction(action, withSender: sender)
        if action == #selector(UIResponder.paste(_:)), let canPerformPasteActionBlock {
            return canPerformPasteActionBlock(sender, superReturnValue)
        }
        return superReturnValue
    }

    open override func paste(_ sender: Any?) {
        let shouldCallSuper = pasteBlock?(sender) ?? true
        if shouldCallSuper {
            super.paste(sender)
        }
    }
}

// MARK: - Proxy

/// 内部代理：作为 ChimpionTextView 的系统 UITextViewDelegate，负责 return 拦截、maximumTextLength 限制，
/// 其余未实现的 UITextViewDelegate 方法转发给业务 delegate。
private final class ChimpionTextViewProxy: NSObject, UITextViewDelegate {

    weak var textView: ChimpionTextView?
    weak var userDelegate: UITextViewDelegate?

    private var chimpionDelegate: ChimpionTextViewDelegate? {
        userDelegate as? ChimpionTextViewDelegate
    }

    static func delegate(_ delegate: UITextViewDelegate?, respondsTo selector: Selector) -> Bool {
        guard let delegate else { return false }
        return (delegate as AnyObject).responds(to: selector)
    }

    // MARK: Message forwarding

    override func responds(to aSelector: Selector!) -> Bool {
        if super.responds(to: aSelector) { return true }
        if let delegate = userDelegate, (delegate as AnyObject) !== self, delegate.responds(to: aSelector) {
            return true
        }
        return false
    }

    override func forwardingTarget(for aSelector: Selector!) -> Any? {
        if super.responds(to: aSelector) { return nil }
        if let delegate = userDelegate, (delegate as AnyObject) !== self, delegate.responds(to: aSelector) {
            return delegate
        }
        return nil
    }

    // MARK: UITextViewDelegate

    func textView(_ textView: UITextView, shouldChangeTextIn range: NSRange, replacementText text: String) -> Bool {
        guard let view = self.textView ?? (textView as? ChimpionTextView) else { return true }
        view.isDeletingDuringTextChange = text.isEmpty && range.length > 0
        defer { view.isDeletingDuringTextChange = false }
        return handleShouldChangeText(view: view, range: range, replacementText: text)
    }

    private func handleShouldChangeText(view: ChimpionTextView, range: NSRange, replacementText text: String) -> Bool {
        if text == "\n" {
            let returnSelector = #selector(ChimpionTextViewDelegate.textViewShouldReturn(_:))
            if Self.delegate(chimpionDelegate, respondsTo: returnSelector),
               chimpionDelegate?.textViewShouldReturn?(view) == true {
                return false
            }
        }

        if view.maximumTextLength < Int.max {
            // 中文输入法输入拼音过程中（markedTextRange 非 nil）不限制字数，改在文本变化通知里兜底截断
            if view.markedTextRange != nil {
                return true
            }

            let currentText = view.text ?? ""
            var range = range

            if NSMaxRange(range) > currentText.utf16.count {
                // range 越界时直接返回 YES 会 crash：本次返回 NO，并把越界部分裁掉后手动替换
                range = NSRange(location: range.location, length: max(0, range.length - (NSMaxRange(range) - currentText.utf16.count)))
                if range.length > 0, let textRange = view.convertUITextRange(from: range) {
                    view.replace(textRange, withText: text)
                }
                return false
            }

            if text.isEmpty, range.length > 0 {
                // 允许删除，必须放在越界保护逻辑之后
                return true
            }

            let rangeLength = view.shouldCountingNonASCIICharacterAsTwo
                ? (currentText as NSString).substring(with: range).chimpion_lengthWhenCountingNonASCIICharacterAsTwo
                : range.length
            let willExceed = view.length(of: currentText) - rangeLength + view.length(of: text) > view.maximumTextLength

            if willExceed {
                // 已达最大长度时点击 return（插入 "\n"）直接拦截，避免外界感知不到 return 事件
                if view.length(of: currentText) - rangeLength == view.maximumTextLength && text == "\n" {
                    return false
                }

                let substringLength = view.maximumTextLength - view.length(of: currentText) + rangeLength
                if substringLength > 0, view.length(of: text) > substringLength {
                    let allowedText = text.chimpion_substringAvoidBreakingUpCharacterSequences(
                        withRange: NSRange(location: 0, length: substringLength),
                        lessValue: true,
                        countingNonASCIICharacterAsTwo: view.shouldCountingNonASCIICharacterAsTwo
                    )
                    if view.length(of: allowedText) <= substringLength {
                        if !askDelegate(view: view, range: range, replacementText: text) {
                            return false
                        }
                        view.setTextForShouldChange((currentText as NSString).replacingCharacters(in: range, with: allowedText))
                        let finalSelectedRange = NSRange(location: range.location + allowedText.utf16.count, length: 0)
                        DispatchQueue.main.async { [weak view] in
                            view?.selectedRange = finalSelectedRange
                        }
                    }
                }

                let preventSelector = #selector(ChimpionTextViewDelegate.textView(_:didPreventTextChangeInRange:replacementText:))
                if Self.delegate(chimpionDelegate, respondsTo: preventSelector) {
                    chimpionDelegate?.textView?(view, didPreventTextChangeInRange: range, replacementText: text)
                }
                return false
            }
        }

        return askDelegate(view: view, range: range, replacementText: text)
    }

    private func askDelegate(view: ChimpionTextView, range: NSRange, replacementText text: String) -> Bool {
        let originalValueSelector = #selector(ChimpionTextViewDelegate.textView(_:shouldChangeTextIn:replacementText:originalValue:))
        if Self.delegate(chimpionDelegate, respondsTo: originalValueSelector),
           let result = chimpionDelegate?.textView?(view, shouldChangeTextIn: range, replacementText: text, originalValue: true) {
            return result
        }
        // 业务只实现了系统标准回调时，同样转发过去
        if let result = userDelegate?.textView?(view, shouldChangeTextIn: range, replacementText: text) {
            return result
        }
        return true
    }
}
#endif
