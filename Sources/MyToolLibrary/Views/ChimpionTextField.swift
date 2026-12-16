#if canImport(UIKit)
import UIKit

// MARK: - Delegate

/// 对标 QMUITextFieldDelegate，在系统 UITextFieldDelegate 基础上补充 maximumTextLength 相关回调。
/// 与 QMUI 一致，所有方法均为可选实现（`@objc optional`）。
@objc public protocol ChimpionTextFieldDelegate: UITextFieldDelegate {
    /// 在 QMUI 内部逻辑允许输入（未超过 maximumTextLength）后再次询问业务是否允许本次输入。
    /// 若业务在此返回 false，则输入被拦截，且不会触发 `textField(_:didPreventTextChangeInRange:replacementString:)`。
    @objc optional func textField(_ textField: ChimpionTextField,
                                  shouldChangeCharactersIn range: NSRange,
                                  replacementString string: String?,
                                  originalValue: Bool) -> Bool

    /// 配合 `maximumTextLength` 使用，在输入文字超过限制被截断时回调。
    /// - Note: 由 `editingChanged` 触发截断时，`range` 为截断后的选区范围、`replacementString` 为 nil。
    @objc optional func textField(_ textField: ChimpionTextField,
                                  didPreventTextChangeInRange range: NSRange,
                                  replacementString: String?)
}

// MARK: - ChimpionTextField

/// 对标 QMUITextField 的自定义输入框，纯 UIKit 实现，不依赖 QMUIKit。
///
/// 支持特性：
/// 1. 自定义 placeholderColor；
/// 2. 自定义文字 padding（textInsets）及 clearButton 位置微调；
/// 3. 限制输入最大长度（maximumTextLength，支持非 ASCII 字符按 2 计）。
/// 4. 通过代码修改 text / attributedText 时自动派发 editingChanged 与通知；
/// 5. 修复中文输入超宽后删除文字下掉的系统问题（与 QMUI 一致）。
///
/// - Note: 显式指定 ObjC 类名，方便在 XIB / Storyboard 中使用。
@objc(ChimpionTextField)
open class ChimpionTextField: UITextField {

    // MARK: - Public Properties

    /// 修改 placeholder 的颜色，默认 RGB(196, 200, 208)（与 QMUI 默认一致）。
    @IBInspectable
    open var placeholderColor: UIColor? {
        didSet {
            updateAttributedPlaceholderIfNeeded()
        }
    }

    /// 文字在输入框内的 padding。如果出现 clearButton，则 textInsets.right 会控制 clearButton 的右边距。
    /// 默认 UIEdgeInsets(top: 0, left: 7, bottom: 0, right: 7)。
    open var textInsets: UIEdgeInsets = UIEdgeInsets(top: 0, left: 7, bottom: 0, right: 7)

    /// clearButton 在默认位置上的偏移。
    open var clearButtonPositionAdjustment: UIOffset = .zero

    /// 通过 `text`、`attributedText` 等方式修改文字时，是否自动触发 editingChanged 事件及通知。
    /// 默认为 true（系统 UITextField 默认不触发）。
    @IBInspectable
    open var shouldResponseToProgrammaticallyTextChanges: Bool = true

    /// 允许输入的最大文字长度，默认 Int.max（不限制）。
    @IBInspectable
    open var maximumTextLength: Int = Int.max

    /// 计算 maximumTextLength 时是否把非 ASCII 字符按 2 计算，默认 false。
    @IBInspectable
    open var shouldCountingNonASCIICharacterAsTwo: Bool = false

    /// 控制输入框是否出现「粘贴」菜单。
    /// - Parameters:
    ///   - sender: 触发本次询问的来源
    ///   - superReturnValue: `super.canPerformAction(_:withSender:)` 的返回值
    open var canPerformPasteActionBlock: ((_ sender: Any?, _ superReturnValue: Bool) -> Bool)?

    /// 接管「粘贴」事件响应，返回 true 表示执行完 block 后继续调用系统默认实现。
    open var pasteBlock: ((_ sender: Any?) -> Bool)?

    // MARK: - Internal

    /// 内部代理，始终作为系统 UITextField 的 delegate，负责长度拦截与向业务 delegate 转发。
    private let proxy = ChimpionTextFieldProxy()

    /// 业务侧设置的 delegate（弱引用）。
    private weak var userDelegate: UITextFieldDelegate?

    /// 覆写 delegate：系统始终只看到内部 proxy；业务赋值保存到 userDelegate 由 proxy 转发。
    open override var delegate: UITextFieldDelegate? {
        get { proxy }
        set { userDelegate = newValue }
    }

    // MARK: - Init

    public override init(frame: CGRect) {
        super.init(frame: frame)
        didInitialize()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        didInitialize()
    }

    open func didInitialize() {
        proxy.textField = self
        super.delegate = proxy
        addTarget(self, action: #selector(handleEditingChanged), for: .editingChanged)

        placeholderColor = UIColor(red: 196.0 / 255.0, green: 200.0 / 255.0, blue: 208.0 / 255.0, alpha: 1.0)
        textInsets = UIEdgeInsets(top: 0, left: 7, bottom: 0, right: 7)
        shouldResponseToProgrammaticallyTextChanges = true
        maximumTextLength = Int.max
    }

    // MARK: - Placeholder

    open override var placeholder: String? {
        didSet {
            if placeholderColor != nil {
                updateAttributedPlaceholderIfNeeded()
            }
        }
    }

    private func updateAttributedPlaceholderIfNeeded() {
        guard let placeholderColor, let placeholder else { return }
        attributedPlaceholder = NSAttributedString(string: placeholder, attributes: [.foregroundColor: placeholderColor])
    }

    // MARK: - Programmatic text changes

    open override var text: String? {
        didSet {
            if shouldResponseToProgrammaticallyTextChanges, oldValue != text {
                fireTextDidChangeEvent()
            }
        }
    }

    open override var attributedText: NSAttributedString? {
        didSet {
            if shouldResponseToProgrammaticallyTextChanges, oldValue != attributedText {
                fireTextDidChangeEvent()
            }
        }
    }

    /// 手动派发文字变化事件（editingChanged + UITextFieldTextDidChangeNotification）。
    func fireTextDidChangeEvent() {
        sendActions(for: .editingChanged)
        NotificationCenter.default.post(name: UITextField.textDidChangeNotification, object: self)
    }

    // MARK: - Layout

    open override func layoutSubviews() {
        super.layoutSubviews()

        // 与 QMUI 一致：修复系统 UITextField 输入中文超过宽度后删除文字下掉的 bug，
        // 仅当内部 scrollView 尚无 delegate 时接管。
        guard let scrollView = subviews.first as? UIScrollView, scrollView.delegate == nil else { return }
        scrollView.delegate = proxy
    }

    open override func textRect(forBounds bounds: CGRect) -> CGRect {
        super.textRect(forBounds: bounds.inset(by: textInsets))
    }

    open override func editingRect(forBounds bounds: CGRect) -> CGRect {
        super.editingRect(forBounds: bounds.inset(by: textInsets))
    }

    open override func clearButtonRect(forBounds bounds: CGRect) -> CGRect {
        let rect = super.clearButtonRect(forBounds: bounds.inset(by: textInsets))
        return rect.offsetBy(dx: clearButtonPositionAdjustment.horizontal, dy: clearButtonPositionAdjustment.vertical)
    }

    // MARK: - Paste action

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

    // MARK: - Text Length

    /// 按当前 `shouldCountingNonASCIICharacterAsTwo` 规则计算字符串长度。
    func length(of string: String) -> Int {
        shouldCountingNonASCIICharacterAsTwo ? string.chimpion_lengthWhenCountingNonASCIICharacterAsTwo : string.utf16.count
    }

    /// 等价于 QMUI 的 qmui_selectedRange
    var chimpionSelectedRange: NSRange {
        get {
            guard let range = selectedTextRange else { return NSRange(location: 0, length: 0) }
            let location = offset(from: beginningOfDocument, to: range.start)
            let length = offset(from: range.start, to: range.end)
            return NSRange(location: location, length: length)
        }
        set {
            let textLength = (text ?? "").utf16.count
            guard newValue.location != NSNotFound, newValue.location <= textLength else {
                selectedTextRange = nil
                return
            }
            let clampedLength = min(newValue.length, textLength - newValue.location)
            let beginning = beginningOfDocument
            guard let start = position(from: beginning, offset: newValue.location),
                  let end = position(from: beginning, offset: newValue.location + clampedLength) else { return }
            selectedTextRange = textRange(from: start, to: end)
        }
    }

    /// 等价于 QMUI 的 qmui_convertUITextRangeFromNSRange:
    func convertUITextRange(from range: NSRange) -> UITextRange? {
        let textLength = (text ?? "").utf16.count
        guard range.location != NSNotFound, NSMaxRange(range) <= textLength else { return nil }
        let beginning = beginningOfDocument
        guard let start = position(from: beginning, offset: range.location),
              let end = position(from: beginning, offset: NSMaxRange(range)) else { return nil }
        return textRange(from: start, to: end)
    }

    /// 在 editingChanged 之后兜底截断（中文输入法选词、三指撤销等场景）。
    @objc private func handleEditingChanged() {
        // 系统的三指撤销/重做在达到最大长度时可能引发 crash
        if maximumTextLength < Int.max, undoManager?.isUndoing == true || undoManager?.isRedoing == true {
            return
        }
        guard markedTextRange == nil else { return }

        let currentText = text ?? ""
        guard length(of: currentText) > maximumTextLength else { return }

        let selected = chimpionSelectedRange
        let lastLength = currentText.utf16.count - NSMaxRange(selected)
        let newText: String
        if lastLength > 0 {
            // 光标在中间就触发了最长文本限制，要从前面截断，不影响光标后面的原始文本
            let lastText = (currentText as NSString).substring(from: NSMaxRange(selected))
            let lastLengthInCount = length(of: lastText)
            let preLength = maximumTextLength - lastLengthInCount
            let preText = currentText.chimpion_substringAvoidBreakingUpCharacterSequences(
                toIndex: preLength,
                lessValue: true,
                countingNonASCIICharacterAsTwo: shouldCountingNonASCIICharacterAsTwo
            )
            newText = preText + lastText
        } else {
            newText = currentText.chimpion_substringAvoidBreakingUpCharacterSequences(
                withRange: NSRange(location: 0, length: maximumTextLength),
                lessValue: true,
                countingNonASCIICharacterAsTwo: shouldCountingNonASCIICharacterAsTwo
            )
        }
        text = newText
        let newLength = (text ?? "").utf16.count
        let cursorLocation = max(0, newLength - lastLength)
        chimpionSelectedRange = NSRange(location: cursorLocation, length: 0)
        (userDelegate as? ChimpionTextFieldDelegate)?.textField?(
            self,
            didPreventTextChangeInRange: NSRange(location: cursorLocation, length: 0),
            replacementString: nil
        )
    }
}

// MARK: - Proxy

/// 内部代理：作为 ChimpionTextField 的系统 delegate，负责 maximumTextLength 拦截，
/// 其余未实现的 UITextFieldDelegate / UIScrollViewDelegate 方法转发给业务 delegate。
private final class ChimpionTextFieldProxy: NSObject, ChimpionTextFieldDelegate, UIScrollViewDelegate {

    weak var textField: ChimpionTextField?
    weak var userDelegate: UITextFieldDelegate?

    private var chimpionDelegate: ChimpionTextFieldDelegate? {
        userDelegate as? ChimpionTextFieldDelegate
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

    // MARK: UITextFieldDelegate

    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        guard let field = self.textField ?? (textField as? ChimpionTextField) else { return true }

        if field.maximumTextLength < Int.max {
            // 中文输入法输入拼音过程中（markedTextRange 非 nil）不限制字数，改在 editingChanged 兜底截断
            if field.markedTextRange != nil {
                return true
            }

            let currentText = field.text ?? ""
            var range = range

            if NSMaxRange(range) > currentText.utf16.count {
                // range 越界时继续返回 YES 会造成 crash：本次返回 NO，并把越界部分裁掉后手动替换
                range = NSRange(location: range.location, length: max(0, range.length - (NSMaxRange(range) - currentText.utf16.count)))
                if range.length > 0 {
                    if let textRange = field.convertUITextRange(from: range) {
                        field.replace(textRange, withText: string)
                    }
                }
                return false
            }

            if string.isEmpty, range.length > 0 {
                // 允许删除
                return true
            }

            let rangeLength = field.shouldCountingNonASCIICharacterAsTwo
                ? (currentText as NSString).substring(with: range).chimpion_lengthWhenCountingNonASCIICharacterAsTwo
                : range.length
            if field.length(of: currentText) - rangeLength + field.length(of: string) > field.maximumTextLength {
                let substringLength = field.maximumTextLength - field.length(of: currentText) + rangeLength
                if substringLength > 0, field.length(of: string) > substringLength {
                    let allowedText = string.chimpion_substringAvoidBreakingUpCharacterSequences(
                        withRange: NSRange(location: 0, length: substringLength),
                        lessValue: true,
                        countingNonASCIICharacterAsTwo: field.shouldCountingNonASCIICharacterAsTwo
                    )
                    if field.length(of: allowedText) <= substringLength {
                        let shouldChange = chimpionDelegate?.textField?(
                            field,
                            shouldChangeCharactersIn: range,
                            replacementString: allowedText,
                            originalValue: true
                        ) ?? true
                        if !shouldChange {
                            return false
                        }
                        field.text = (currentText as NSString).replacingCharacters(in: range, with: allowedText)
                        // 通过代码 setText: 修改后光标默认在开头，这里异步移到插入文字末尾（避免被系统下一个 runloop 覆盖）
                        DispatchQueue.main.async { [weak field] in
                            guard let field else { return }
                            field.chimpionSelectedRange = NSRange(location: range.location + allowedText.utf16.count, length: 0)
                        }
                        if !field.shouldResponseToProgrammaticallyTextChanges {
                            field.fireTextDidChangeEvent()
                        }
                    }
                }

                chimpionDelegate?.textField?(field, didPreventTextChangeInRange: range, replacementString: string)
                return false
            }
        }

        if let result = chimpionDelegate?.textField?(
            field,
            shouldChangeCharactersIn: range,
            replacementString: string,
            originalValue: true
        ) {
            return result
        }
        return true
    }

    // MARK: UIScrollViewDelegate (修复中文输入超宽后删除文字下掉)

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard let field = textField, scrollView === field.subviews.first else { return }
        var lineHeight: CGFloat = 0
        if let style = field.defaultTextAttributes[.paragraphStyle] as? NSParagraphStyle {
            lineHeight = style.minimumLineHeight
        }
        if lineHeight == 0, let font = field.defaultTextAttributes[.font] as? UIFont {
            lineHeight = font.lineHeight
        }
        if scrollView.contentSize.height > ceil(lineHeight), scrollView.contentOffset.y < 0 {
            scrollView.contentOffset = CGPoint(x: scrollView.contentOffset.x, y: 0)
        }
    }
}
#endif
