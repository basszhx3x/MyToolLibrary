#if canImport(UIKit)
import UIKit

/// 图片相对于标题的位置
public enum ChimpionButtonImagePosition: Int {
    case top
    case left
    case bottom
    case right
}

/// `cornerRadius` 设为该值时，圆角自动保持为按钮高度的一半
public let ChimpionButtonCornerRadiusAdjustsBounds: CGFloat = -1

/// 可替代 QMUIButton 的 UIButton 子类。
/// 支持图文位置与间距、副标题、tintColor 自动染色、高亮/禁用样式、自动圆角等。
/// - Note: 显式指定 ObjC 类名，方便在 XIB / Storyboard 中直接使用 ChimpionQMUIButton。
@objc(ChimpionQMUIButton)
open class ChimpionQMUIButton: UIButton {

    // MARK: - 公开属性

    /// 副标题，设置后显示在 titleLabel 下方
    open var subtitle: String? {
        didSet {
            customSubtitleLabel.text = subtitle
            if subtitle?.isEmpty == false {
                if customSubtitleLabel.superview == nil { addSubview(customSubtitleLabel) }
            } else {
                customSubtitleLabel.removeFromSuperview()
            }
            setNeedsLayout()
        }
    }

    /// 系统 subtitleLabel 指向内部维护的 label（兼容项目 `button.subtitleLabel` 用法）
    open override var subtitleLabel: UILabel? { customSubtitleLabel }

    /// 副标题相对标题的内边距，默认 (4, 0, 0, 0)
    open var subtitleEdgeInsets: UIEdgeInsets = UIEdgeInsets(top: 4, left: 0, bottom: 0, right: 0) {
        didSet { setNeedsLayout() }
    }

    /// 副标题颜色
    open var subtitleColor: UIColor? {
        didSet { customSubtitleLabel.textColor = subtitleColor }
    }

    /// 文字颜色自动跟随 tintColor，默认 false
    @IBInspectable open var adjustsTitleTintColorAutomatically: Bool = false {
        didSet { updateTitleColorIfNeeded() }
    }

    /// 图片自动跟随 tintColor 染色（alwaysTemplate），默认 false
    @IBInspectable open var adjustsImageTintColorAutomatically: Bool = false {
        didSet { updateImageRenderingModeIfNeeded() }
    }

    /// 同时设置 tintColor 并开启文字/图片自动染色
    @IBInspectable open var tintColorAdjustsTitleAndImage: UIColor? {
        didSet {
            guard let color = tintColorAdjustsTitleAndImage else { return }
            tintColor = color
            adjustsTitleTintColorAutomatically = true
            adjustsImageTintColorAutomatically = true
        }
    }

    /// highlighted 时是否通过 alpha 表现，默认 true
    @IBInspectable open var adjustsButtonWhenHighlighted: Bool = true

    /// disabled 时是否通过 alpha 表现，默认 true
    @IBInspectable open var adjustsButtonWhenDisabled: Bool = true

    /// highlighted 时的背景色。设置后会自动关闭 adjustsButtonWhenHighlighted
    @IBInspectable open var highlightedBackgroundColor: UIColor? {
        didSet {
            if highlightedBackgroundColor != nil { adjustsButtonWhenHighlighted = false }
        }
    }

    /// highlighted 时的边框色。设置后会自动关闭 adjustsButtonWhenHighlighted
    @IBInspectable open var highlightedBorderColor: UIColor? {
        didSet {
            if highlightedBorderColor != nil { adjustsButtonWhenHighlighted = false }
        }
    }

    /// 图文位置，默认 left
    open var imagePosition: ChimpionButtonImagePosition = .left {
        didSet { setNeedsLayout() }
    }

    /// 图文间距，默认 0
    @IBInspectable open var spacingBetweenImageAndTitle: CGFloat = 0 {
        didSet { setNeedsLayout() }
    }

    /// 圆角。设为 ChimpionButtonCornerRadiusAdjustsBounds 时自动保持为高度的一半
    @IBInspectable open var cornerRadius: CGFloat = 0 {
        didSet {
            if cornerRadius != ChimpionButtonCornerRadiusAdjustsBounds {
                layer.cornerRadius = cornerRadius
            }
            setNeedsLayout()
        }
    }

    // MARK: - 私有属性

    private let customSubtitleLabel: UILabel = {
        let label = UILabel()
        label.lineBreakMode = .byTruncatingMiddle
        label.textAlignment = .center
        return label
    }()

    /// highlighted 前记录的边框色
    private var originBorderColor: UIColor?
    /// 用于绘制 highlighted 背景色的 layer
    private var highlightedBackgroundLayer: CALayer?

    // MARK: - 初始化

    public override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required public init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    private func commonInit() {
        // 通过 KVC 访问这几个 iOS 15 起被标记废弃、但在旧式 UIButton 用法下仍然有效的属性，
        // 避免编译警告，同时保留与 UIButton 原生 contentEdgeInsets 的兼容（调用方设置依然生效）。
        setValue(false, forKey: "adjustsImageWhenHighlighted")
        setValue(false, forKey: "adjustsImageWhenDisabled")
        customSubtitleLabel.textColor = subtitleColor
        didInitialize()
    }

    /// contentEdgeInsets 的 KVC 封装（规避 iOS 15 废弃警告，语义与系统属性一致）
    private var buttonContentInsets: UIEdgeInsets {
        get { (value(forKey: "contentEdgeInsets") as? NSValue)?.uiEdgeInsetsValue ?? .zero }
        set { setValue(NSValue(uiEdgeInsets: newValue), forKey: "contentEdgeInsets") }
    }

    /// 子类可重写的初始化钩子，两个 designated init 都会调用
    open func didInitialize() {}

    // MARK: - 布局

    open override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.width > 0, bounds.height > 0 else { return }

        if cornerRadius == ChimpionButtonCornerRadiusAdjustsBounds {
            layer.cornerRadius = bounds.height / 2
        }

        highlightedBackgroundLayer?.frame = bounds
        highlightedBackgroundLayer?.cornerRadius = layer.cornerRadius

        let contentRect = bounds.inset(by: buttonContentInsets)
        guard contentRect.width > 0, contentRect.height > 0 else { return }

        let imageSize = resolvedImageSize()
        let titleSize = currentTitleSize(for: contentRect.size, imageSize: imageSize)
        let subtitleSize = currentSubtitleSize(for: contentRect.size)
        let showSubtitle = customSubtitleLabel.superview != nil && subtitleSize.width > 0 && subtitleSize.height > 0

        // 文本块（主标题 + 可选副标题）作为一个整体参与图文布局。
        let textBlockWidth = max(titleSize.width, showSubtitle ? subtitleSize.width : 0)
        let textBlockHeight = titleSize.height + (showSubtitle ? subtitleEdgeInsets.top + subtitleSize.height + subtitleEdgeInsets.bottom : 0)
        let textBlockSize = CGSize(width: textBlockWidth, height: textBlockHeight)

        let imageFrame: CGRect
        let textFrame: CGRect
        switch imagePosition {
        case .left:
            (imageFrame, textFrame) = horizontalFrames(contentRect: contentRect, imageSize: imageSize, textSize: textBlockSize, imageFirst: true)
        case .right:
            (imageFrame, textFrame) = horizontalFrames(contentRect: contentRect, imageSize: imageSize, textSize: textBlockSize, imageFirst: false)
        case .top:
            (imageFrame, textFrame) = verticalFrames(contentRect: contentRect, imageSize: imageSize, textSize: textBlockSize, imageFirst: true)
        case .bottom:
            (imageFrame, textFrame) = verticalFrames(contentRect: contentRect, imageSize: imageSize, textSize: textBlockSize, imageFirst: false)
        }

        // 主标题只占文本块顶部（真实高度），避免与副标题重叠导致整体看着不居中
        titleLabel?.frame = CGRect(x: textFrame.minX, y: textFrame.minY, width: textBlockWidth, height: titleSize.height)
        titleLabel?.textAlignment = .center

        // 副标题紧随主标题下方，水平居中于文本块
        if showSubtitle {
            customSubtitleLabel.frame = CGRect(
                x: textFrame.minX,
                y: textFrame.minY + titleSize.height + subtitleEdgeInsets.top,
                width: textBlockWidth,
                height: subtitleSize.height
            )
            customSubtitleLabel.textAlignment = .center
        }

        if imageSize.width > 0, imageSize.height > 0 {
            imageView?.frame = imageFrame
        }

        clampImageViewFrame(in: contentRect)
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        let insets = buttonContentInsets
        let horizontalInsets = insets.left + insets.right
        let verticalInsets = insets.top + insets.bottom
        let available = CGSize(width: max(0, size.width - horizontalInsets), height: max(0, size.height - verticalInsets))

        let imageSize = resolvedImageSize()
        let titleSize = currentTitleSize(for: available, imageSize: imageSize)
        let subtitleSize = currentSubtitleSize(for: available)
        let showSubtitle = customSubtitleLabel.superview != nil && subtitleSize.width > 0 && subtitleSize.height > 0
        let textSize = CGSize(
            width: max(titleSize.width, showSubtitle ? subtitleSize.width : 0),
            height: titleSize.height + (showSubtitle ? subtitleEdgeInsets.top + subtitleSize.height + subtitleEdgeInsets.bottom : 0)
        )

        var result: CGSize
        switch imagePosition {
        case .left, .right:
            result = CGSize(
                width: imageSize.width + (imageSize.width > 0 && textSize.width > 0 ? spacingBetweenImageAndTitle : 0) + textSize.width,
                height: max(imageSize.height, textSize.height)
            )
        case .top, .bottom:
            result = CGSize(
                width: max(imageSize.width, textSize.width),
                height: imageSize.height + (imageSize.height > 0 && textSize.height > 0 ? spacingBetweenImageAndTitle : 0) + textSize.height
            )
        }
        result.width += horizontalInsets
        result.height += verticalInsets
        return result
    }

    open override var intrinsicContentSize: CGSize {
        sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude))
    }

    // MARK: - 尺寸计算

    private func resolvedImageSize() -> CGSize {
        guard let image = currentImage, image.size.width > 0, image.size.height > 0 else { return .zero }
        return image.size
    }

    private func currentTitleSize(for container: CGSize, imageSize: CGSize) -> CGSize {
        guard currentTitle != nil || currentAttributedTitle != nil else { return .zero }
        let limit: CGSize
        switch imagePosition {
        case .left, .right:
            limit = CGSize(width: max(0, container.width - imageSize.width - spacingBetweenImageAndTitle), height: container.height)
        case .top, .bottom:
            limit = CGSize(width: container.width, height: max(0, container.height - imageSize.height - spacingBetweenImageAndTitle))
        }
        guard let titleLabel, limit.width > 0, limit.height > 0 else { return .zero }
        var size = titleLabel.sizeThatFits(limit)
        size.width = min(size.width, limit.width)
        size.height = min(size.height, limit.height)
        return size
    }

    private func currentSubtitleSize(for container: CGSize) -> CGSize {
        guard subtitle?.isEmpty == false else { return .zero }
        var size = customSubtitleLabel.sizeThatFits(container)
        size.width = min(size.width, container.width)
        size.height = min(size.height, container.height)
        return size
    }

    // MARK: - 布局实现

    /// 水平排布图片与文本块，返回 (图片 frame, 文本块 frame)。
    /// 水平起点依据 contentHorizontalAlignment，保留调用方设置的左/右/居中对齐意图。
    private func horizontalFrames(contentRect: CGRect, imageSize: CGSize, textSize: CGSize, imageFirst: Bool) -> (CGRect, CGRect) {
        let gap = imageSize.width > 0 && textSize.width > 0 ? spacingBetweenImageAndTitle : 0
        let totalWidth = imageSize.width + gap + textSize.width

        let startX: CGFloat
        switch contentHorizontalAlignment {
        case .left, .leading:
            startX = contentRect.minX
        case .right, .trailing:
            startX = contentRect.maxX - totalWidth
        default:
            startX = contentRect.minX + max((contentRect.width - totalWidth) / 2, 0)
        }
        let centerY = contentRect.midY

        let imageX = imageFirst ? startX : startX + textSize.width + gap
        let titleX = imageFirst ? startX + imageSize.width + gap : startX

        let imageFrame = CGRect(x: imageX, y: centerY - imageSize.height / 2, width: imageSize.width, height: imageSize.height)
        let textFrame = CGRect(x: titleX, y: centerY - textSize.height / 2, width: textSize.width, height: textSize.height)
        return (imageFrame, textFrame)
    }

    /// 垂直排布图片与文本块，返回 (图片 frame, 文本块 frame)。
    private func verticalFrames(contentRect: CGRect, imageSize: CGSize, textSize: CGSize, imageFirst: Bool) -> (CGRect, CGRect) {
        let gap = imageSize.height > 0 && textSize.height > 0 ? spacingBetweenImageAndTitle : 0
        let totalHeight = imageSize.height + gap + textSize.height
        let startY = contentRect.minY + max((contentRect.height - totalHeight) / 2, 0)
        let centerX = contentRect.midX

        let imageY = imageFirst ? startY : startY + textSize.height + gap
        let titleY = imageFirst ? startY + imageSize.height + gap : startY

        let imageFrame = CGRect(x: centerX - imageSize.width / 2, y: imageY, width: imageSize.width, height: imageSize.height)
        let textFrame = CGRect(x: centerX - textSize.width / 2, y: titleY, width: textSize.width, height: textSize.height)
        return (imageFrame, textFrame)
    }

    private func clampImageViewFrame(in contentRect: CGRect) {
        guard currentImage != nil, let imageView, !imageView.frame.isEmpty else { return }
        var rect = imageView.frame
        if rect.width > contentRect.width {
            rect.size.width = contentRect.width
            rect.origin.x = contentRect.minX
        }
        if rect.height > contentRect.height {
            rect.size.height = contentRect.height
            rect.origin.y = contentRect.minY
        }
        imageView.frame = rect
    }

    // MARK: - 状态样式

    open override var isHighlighted: Bool {
        didSet {
            if isHighlighted && originBorderColor == nil {
                originBorderColor = layer.borderColor.map { UIColor(cgColor: $0) }
            }
            updateHighlightedAppearance()
            if isEnabled && adjustsButtonWhenHighlighted {
                alpha = isHighlighted ? 0.5 : 1
            }
        }
    }

    open override var isEnabled: Bool {
        didSet {
            if adjustsButtonWhenDisabled {
                alpha = isEnabled ? 1 : 0.5
            }
        }
    }

    private func updateHighlightedAppearance() {
        if highlightedBackgroundColor != nil {
            if highlightedBackgroundLayer == nil {
                let layer = CALayer()
                layer.frame = bounds
                self.layer.insertSublayer(layer, at: 0)
                highlightedBackgroundLayer = layer
            }
            highlightedBackgroundLayer?.frame = bounds
            highlightedBackgroundLayer?.cornerRadius = layer.cornerRadius
            highlightedBackgroundLayer?.backgroundColor = (isHighlighted ? highlightedBackgroundColor : UIColor.clear)?.cgColor
        }
        if highlightedBorderColor != nil {
            layer.borderColor = (isHighlighted ? highlightedBorderColor : originBorderColor)?.cgColor
        }
    }

    // MARK: - tintColor 处理

    private func updateTitleColorIfNeeded() {
        guard adjustsTitleTintColorAutomatically else { return }
        setTitleColor(tintColor, for: .normal)
        if let attributed = currentAttributedTitle {
            let mutable = NSMutableAttributedString(attributedString: attributed)
            mutable.addAttribute(.foregroundColor, value: tintColor as Any, range: NSRange(location: 0, length: mutable.length))
            setAttributedTitle(mutable, for: .normal)
        }
        subtitleColor = tintColor
    }

    open override func setImage(_ image: UIImage?, for state: UIControl.State) {
        var target = image
        if adjustsImageTintColorAutomatically, let image, image.renderingMode != .alwaysOriginal {
            target = image.withRenderingMode(.alwaysTemplate)
        }
        super.setImage(target, for: state)
    }

    private func updateImageRenderingModeIfNeeded() {
        let states: [UIControl.State] = [.normal, .highlighted, .selected, [.selected, .highlighted], .disabled]
        for state in states {
            guard let current = image(for: state) else { continue }
            if state != .normal && current == image(for: .normal) { continue }
            let resolved = adjustsImageTintColorAutomatically
                ? current.withRenderingMode(.alwaysTemplate)
                : current.withRenderingMode(.alwaysOriginal)
            super.setImage(resolved, for: state)
        }
    }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        updateTitleColorIfNeeded()
        if adjustsImageTintColorAutomatically { updateImageRenderingModeIfNeeded() }
    }
}
#endif
