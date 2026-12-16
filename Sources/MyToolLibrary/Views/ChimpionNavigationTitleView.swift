#if canImport(UIKit)
import UIKit

// MARK: - Delegate

/// 与 QMUINavigationTitleViewDelegate 等价的协议，方法签名保持一致，便于业务侧直接替换遵循声明。
public protocol ChimpionNavigationTitleViewDelegate: AnyObject {
    /// 点击 titleView 后回调（需设置 titleView.isUserInteractionEnabled = true）
    func didTouch(_ titleView: ChimpionNavigationTitleView!, isActive active: Bool)
    /// active 状态变化时回调（setActive 被调用时）
    func didChangedActive(_ active: Bool, for titleView: ChimpionNavigationTitleView!)
}

/// 提供默认空实现，使两个方法均为可选实现，与 QMUI 的 @optional 行为一致。
public extension ChimpionNavigationTitleViewDelegate {
    func didTouch(_ titleView: ChimpionNavigationTitleView!, isActive active: Bool) {}
    func didChangedActive(_ active: Bool, for titleView: ChimpionNavigationTitleView!) {}
}

// MARK: - ChimpionNavigationTitleView

/// 可替代 QMUINavigationTitleView 的导航栏标题控件，纯 UIKit 实现，不依赖 QMUIKit。
/// 支持主标题、副标题、右侧 accessoryView、active 状态及点击回调，接口命名对齐 QMUI 以便业务平滑迁移。
/// - Note: 显式指定 ObjC 类名，方便在 XIB / Storyboard 中使用。
@objc(ChimpionNavigationTitleView)
open class ChimpionNavigationTitleView: UIControl {

    // MARK: - Delegate / 状态

    open weak var delegate: ChimpionNavigationTitleViewDelegate?

    private var _active = false
    /// 是否处于活跃状态（等价于 QMUI 的 isActive）
    open var isActive: Bool {
        get { _active }
        set { setActive(newValue) }
    }

    /// QMUI 属性 `active` 的别名，与 isActive 指向同一状态（QMUI 中 getter 为 isActive，业务两种写法均有使用）
    open var active: Bool {
        get { _active }
        set { setActive(newValue) }
    }

    private func setActive(_ newValue: Bool) {
        guard newValue != _active else { return }
        _active = newValue
        updateAccessoryForActiveState()
        delegate?.didChangedActive(newValue, for: self)
    }

    // MARK: - 布局相关

    /// 内容内边距，默认 .zero
    open var padding: UIEdgeInsets = .zero {
        didSet { invalidateIntrinsicContentSize(); setNeedsLayout() }
    }

    /// 标题的上下左右间距，默认 .zero
    open var titleEdgeInsets: UIEdgeInsets = .zero {
        didSet { invalidateIntrinsicContentSize(); setNeedsLayout() }
    }

    /// 最大宽度，0 表示不限制
    open var maximumWidth: CGFloat = 0 {
        didSet { invalidateIntrinsicContentSize(); setNeedsLayout() }
    }

    /// 水平布局下标题字体，默认 17pt medium（导航栏标题默认样式）
    open var horizontalTitleFont: UIFont = .systemFont(ofSize: 17, weight: .medium) {
        didSet { titleLabel.font = horizontalTitleFont; invalidateIntrinsicContentSize() }
    }

    // MARK: - Titles

    /// 主标题 Label（readonly，供业务访问 frame / SnapKit 约束）
    open private(set) var titleLabel: UILabel = {
        let label = UILabel()
        label.textAlignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.backgroundColor = .clear
        return label
    }()

    /// 主标题文本
    open var title: String? {
        get { titleLabel.text }
        set {
            titleLabel.text = newValue
            titleLabel.isHidden = (newValue == nil)
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    /// 副标题 Label（readonly）
    open private(set) var subtitleLabel: UILabel = {
        let label = UILabel()
        label.textAlignment = .center
        label.lineBreakMode = .byTruncatingTail
        label.backgroundColor = .clear
        label.isHidden = true
        return label
    }()

    /// 副标题文本
    open var subtitle: String? {
        get { subtitleLabel.text }
        set {
            subtitleLabel.text = newValue
            subtitleLabel.isHidden = (newValue == nil)
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    // MARK: - Accessory

    /// 右侧自定义视图（如箭头），设置后 accessoryType 失效
    open var accessoryView: UIView? {
        didSet {
            guard oldValue !== accessoryView else { return }
            oldValue?.removeFromSuperview()
            if let accessoryView {
                addSubview(accessoryView)
            }
            invalidateIntrinsicContentSize()
            setNeedsLayout()
        }
    }

    /// accessoryView 的位置微调
    open var accessoryViewOffset: CGPoint = .zero {
        didSet { setNeedsLayout() }
    }

    // MARK: - Loading

    /// 左侧 loading（项目当前未直接使用，保留接口以兼容 QMUI）
    open private(set) lazy var loadingView: UIActivityIndicatorView = {
        let indicator = UIActivityIndicatorView(style: .medium)
        indicator.hidesWhenStopped = false
        indicator.isHidden = true
        return indicator
    }()

    open var needsLoadingView: Bool = false {
        didSet { updateLoadingState(); invalidateIntrinsicContentSize(); setNeedsLayout() }
    }

    open var loadingViewHidden: Bool = true {
        didSet { updateLoadingState() }
    }

    private func updateLoadingState() {
        let shouldShow = needsLoadingView && !loadingViewHidden
        if shouldShow {
            if loadingView.superview == nil { insertSubview(loadingView, at: 0) }
            loadingView.isHidden = false
            loadingView.startAnimating()
        } else {
            loadingView.isHidden = true
            loadingView.stopAnimating()
        }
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

    private func didInitialize() {
        backgroundColor = .clear
        addSubview(titleLabel)
        addSubview(subtitleLabel)
        titleLabel.font = horizontalTitleFont
        subtitleLabel.font = .systemFont(ofSize: 12, weight: .regular)
        subtitleLabel.textColor = .gray
    }

    // MARK: - 点击

    open override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        super.touchesEnded(touches, with: event)
        // 仅当自身可交互时响应点击（与 QMUI 行为一致）
        if isUserInteractionEnabled, let touch = touches.first, bounds.contains(touch.location(in: self)) {
            // 与 QMUI handleTouchTitleViewEvent 时序一致：先回调 didTouch 传入目标状态，再切换 active 触发 didChangedActive
            let nextActive = !_active
            delegate?.didTouch(self, isActive: nextActive)
            setActive(nextActive)
        }
    }

    // MARK: - 布局

    private func updateAccessoryForActiveState() {
        // QMUI 在 accessoryType 为 disclosureIndicator 时会旋转箭头；业务使用自定义 accessoryView 时，
        // 由 didChangedActive 回调自行处理（项目中即如此），这里仅做通用占位。
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        let availableWidth = max(0, size.width - padding.left - padding.right)
        let titleSize = titleLabel.sizeThatFits(CGSize(width: availableWidth, height: CGFloat.greatestFiniteMagnitude))
        let subtitleSize = subtitleLabel.isHidden ? .zero : subtitleLabel.sizeThatFits(CGSize(width: availableWidth, height: CGFloat.greatestFiniteMagnitude))
        let loadingWidth: CGFloat = (needsLoadingView && !loadingViewHidden) ? loadingViewSize.width + loadingViewMarginRight : 0
        let accessoryWidth = accessoryView.map { $0.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)).width + accessoryViewOffset.x } ?? 0

        var width = max(titleSize.width, subtitleSize.width) + loadingWidth + accessoryWidth
            + titleEdgeInsets.left + titleEdgeInsets.right + padding.left + padding.right
        if maximumWidth > 0 {
            width = min(width, maximumWidth)
        }
        let textHeight = max(titleSize.height, subtitleSize.height)
        let height = textHeight + padding.top + padding.bottom
        return CGSize(width: ceil(width), height: ceil(height))
    }

    open override var intrinsicContentSize: CGSize {
        sizeThatFits(CGSize(width: UIView.noIntrinsicMetric, height: UIView.noIntrinsicMetric))
    }

    open var loadingViewSize: CGSize = CGSize(width: 20, height: 20) {
        didSet { invalidateIntrinsicContentSize(); setNeedsLayout() }
    }

    open var loadingViewMarginRight: CGFloat = 6 {
        didSet { invalidateIntrinsicContentSize(); setNeedsLayout() }
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let contentRect = bounds.inset(by: padding)
        guard contentRect.width > 0, contentRect.height > 0 else { return }

        let titleSize = titleLabel.sizeThatFits(CGSize(width: contentRect.width, height: contentRect.height))
        let subtitleSize = subtitleLabel.isHidden
            ? .zero
            : subtitleLabel.sizeThatFits(CGSize(width: contentRect.width, height: contentRect.height))

        let loadingShowing = needsLoadingView && !loadingViewHidden
        let loadingWidth: CGFloat = loadingShowing ? loadingViewSize.width + loadingViewMarginRight : 0
        let accessoryWidth = accessoryView.map { $0.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: contentRect.height)).width + accessoryViewOffset.x } ?? 0

        // 标题与副标题整体在剩余空间内居中，accessory 贴右侧，loading 贴左侧
        let leftInset = loadingWidth
        let rightInset = accessoryWidth
        let availableWidth = max(0, contentRect.width - leftInset - rightInset)
        let titleTextWidth = min(titleSize.width, availableWidth)
        let titleX = contentRect.minX + leftInset + (availableWidth - titleTextWidth) / 2 + titleEdgeInsets.left
        let titleY = contentRect.midY - titleSize.height / 2 - (subtitleLabel.isHidden ? 0 : subtitleSize.height / 2)
        titleLabel.frame = CGRect(x: titleX, y: titleY, width: titleTextWidth, height: titleSize.height)

        if !subtitleLabel.isHidden {
            let subtitleWidth = min(subtitleSize.width, availableWidth)
            let subtitleX = contentRect.minX + leftInset + (availableWidth - subtitleWidth) / 2
            let subtitleY = titleLabel.frame.maxY
            subtitleLabel.frame = CGRect(x: subtitleX, y: subtitleY, width: subtitleWidth, height: subtitleSize.height)
        }

        if loadingShowing {
            loadingView.frame = CGRect(
                x: contentRect.minX,
                y: contentRect.midY - loadingViewSize.height / 2,
                width: loadingViewSize.width,
                height: loadingViewSize.height
            )
        }

        if let accessoryView, !accessoryView.isHidden {
            let accSize = accessoryView.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: contentRect.height))
            accessoryView.frame = CGRect(
                x: contentRect.maxX - accSize.width + accessoryViewOffset.x,
                y: contentRect.midY - accSize.height / 2 + accessoryViewOffset.y,
                width: accSize.width,
                height: accSize.height
            )
        }
    }
}
#endif
