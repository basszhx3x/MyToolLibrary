#if canImport(UIKit)
import UIKit

/// 可替代 QMUIEmptyView 的空界面控件，纯 UIKit 实现，不依赖 QMUIKit。
/// 布局顺序从上到下：imageView、loadingView、textLabel、detailTextLabel、actionButton。
/// 接口命名对齐 QMUI，业务侧可直接把 QMUIEmptyView 替换为 ChimpionEmptyView。
@objc(ChimpionEmptyView)
open class ChimpionEmptyView: UIView {

    // MARK: - 子视图

    /// loading 视图，默认 UIActivityIndicatorView。业务通过 loadingView.isHidden 控制显隐。
    open var loadingView: UIView = {
        let indicator = UIActivityIndicatorView(style: .medium)
        indicator.hidesWhenStopped = false
        return indicator
    }() {
        didSet {
            guard oldValue !== loadingView else { return }
            oldValue.removeFromSuperview()
            addSubview(loadingView)
            setNeedsLayout()
        }
    }

    open private(set) lazy var imageView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .center
        return view
    }()

    open private(set) lazy var textLabel: UILabel = {
        let label = UILabel()
        label.font = textLabelFont
        label.textColor = textLabelTextColor
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()

    open private(set) lazy var detailTextLabel: UILabel = {
        let label = UILabel()
        label.font = detailTextLabelFont
        label.textColor = detailTextLabelTextColor
        label.textAlignment = .center
        label.numberOfLines = 0
        return label
    }()

    open private(set) lazy var actionButton: UIButton = {
        let button = UIButton(type: .custom)
        button.titleLabel?.font = actionButtonFont
        button.setTitleColor(actionButtonTitleColor, for: .normal)
        return button
    }()

    // MARK: - 样式

    open var imageViewInsets = UIEdgeInsets(top: 0, left: 0, bottom: 36, right: 0)
    open var loadingViewInsets = UIEdgeInsets(top: 0, left: 0, bottom: 36, right: 0)
    open var textLabelInsets = UIEdgeInsets(top: 0, left: 0, bottom: 10, right: 0)
    open var detailTextLabelInsets = UIEdgeInsets(top: 0, left: 0, bottom: 10, right: 0)
    open var actionButtonInsets = UIEdgeInsets.zero
    /// 内容整体垂直偏移，默认 -30（比居中略偏上）
    open var verticalOffset: CGFloat = -30

    open var textLabelFont: UIFont = .systemFont(ofSize: 15) {
        didSet { textLabel.font = textLabelFont; setNeedsLayout() }
    }
    open var detailTextLabelFont: UIFont = .systemFont(ofSize: 14) {
        didSet { detailTextLabel.font = detailTextLabelFont; setNeedsLayout() }
    }
    open var actionButtonFont: UIFont = .systemFont(ofSize: 15) {
        didSet { actionButton.titleLabel?.font = actionButtonFont; setNeedsLayout() }
    }
    open var textLabelTextColor: UIColor = UIColor(red: 93/255, green: 100/255, blue: 110/255, alpha: 1) {
        didSet { textLabel.textColor = textLabelTextColor }
    }
    open var detailTextLabelTextColor: UIColor = UIColor(red: 133/255, green: 140/255, blue: 150/255, alpha: 1) {
        didSet { detailTextLabel.textColor = detailTextLabelTextColor }
    }
    open var actionButtonTitleColor: UIColor = .systemBlue {
        didSet { actionButton.setTitleColor(actionButtonTitleColor, for: .normal) }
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
        addSubview(imageView)
        addSubview(loadingView)
        addSubview(textLabel)
        addSubview(detailTextLabel)
        addSubview(actionButton)
        imageView.isHidden = true
        textLabel.isHidden = true
        detailTextLabel.isHidden = true
        actionButton.isHidden = true
        loadingView.isHidden = true
    }

    // MARK: - 对接口径（对齐 QMUI）

    /// 显示或隐藏 loading；显示时自动调用 loadingView 的 startAnimating（若支持）
    open func setLoadingViewHidden(_ hidden: Bool) {
        loadingView.isHidden = hidden
        if !hidden, let animatable = loadingView as? UIActivityIndicatorView {
            animatable.startAnimating()
        }
        setNeedsLayout()
    }

    open func setImage(_ image: UIImage?) {
        imageView.image = image
        imageView.isHidden = (image == nil)
        setNeedsLayout()
    }

    open func setTextLabelText(_ text: String?) {
        textLabel.text = text
        textLabel.isHidden = (text == nil)
        setNeedsLayout()
    }

    open func setDetailTextLabelText(_ text: String?) {
        detailTextLabel.text = text
        detailTextLabel.isHidden = (text == nil)
        setNeedsLayout()
    }

    open func setActionButtonTitle(_ title: String?) {
        actionButton.setTitle(title, for: .normal)
        actionButton.isHidden = (title == nil)
        setNeedsLayout()
    }

    /// 恰好容纳所有子视图的大小
    open func sizeThatContentViewFits() -> CGSize {
        var totalHeight: CGFloat = 0
        var maxWidth: CGFloat = 0

        func append(_ view: UIView, insets: UIEdgeInsets) {
            guard !view.isHidden else { return }
            let size = view.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude))
            maxWidth = max(maxWidth, size.width + insets.left + insets.right)
            totalHeight += size.height + insets.top + insets.bottom
        }

        append(imageView, insets: imageViewInsets)
        append(loadingView, insets: loadingViewInsets)
        append(textLabel, insets: textLabelInsets)
        append(detailTextLabel, insets: detailTextLabelInsets)
        append(actionButton, insets: actionButtonInsets)
        return CGSize(width: ceil(maxWidth), height: ceil(totalHeight))
    }

    // MARK: - 布局

    open override func layoutSubviews() {
        super.layoutSubviews()
        let fitting = sizeThatContentViewFits()
        let contentWidth = min(bounds.width, max(fitting.width, 0))
        let startY = bounds.midY - fitting.height / 2 + verticalOffset
        var y = startY

        func place(_ view: UIView, insets: UIEdgeInsets) {
            guard !view.isHidden else { return }
            let size = view.sizeThatFits(CGSize(width: contentWidth, height: CGFloat.greatestFiniteMagnitude))
            let x = bounds.midX - size.width / 2 + (insets.left - insets.right) / 2
            view.frame = CGRect(x: x, y: y + insets.top, width: size.width, height: size.height)
            y += size.height + insets.top + insets.bottom
        }

        place(imageView, insets: imageViewInsets)
        place(loadingView, insets: loadingViewInsets)
        place(textLabel, insets: textLabelInsets)
        place(detailTextLabel, insets: detailTextLabelInsets)
        place(actionButton, insets: actionButtonInsets)
    }
}
#endif
