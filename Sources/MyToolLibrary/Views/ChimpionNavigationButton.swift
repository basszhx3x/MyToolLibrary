#if canImport(UIKit)
import UIKit

/// 可替代 QMUINavigationButton 的导航栏按钮（纯 UIKit，不依赖 QMUIKit）。
/// 既可直接作为 `UIBarButtonItem(customView:)` 的自定义视图，也可配合
/// `UIBarButtonItem.chimpion_item(with:target:action:)` 使用。
/// - Note: 显式指定 ObjC 类名，方便在 XIB / Storyboard 中直接使用。
@objc(ChimpionNavigationButton)
open class ChimpionNavigationButton: UIButton {

    // MARK: - 按钮类型

    /// 对应 QMUINavigationButtonType
    public enum ButtonType: Int {
        /// 普通导航栏文字按钮
        case normal
        /// 导航栏加粗文字按钮
        case bold
        /// 图标按钮
        case image
        /// 自定义返回按钮（可同时带有 title）
        case back
    }

    // MARK: - 公开属性

    /// 当前按钮的类型（UIButton 已占用 buttonType，故命名为 navButtonType）
    public let navButtonType: ButtonType

    /// 图片是否自动使用 AlwaysTemplate 模式跟随 tintColor 渲染，默认 true。
    /// 置为 false 后图片按原始渲染模式显示，但高亮 / 禁用时仍会自动降低透明度，与 UIBarButtonItem 保持一致。
    open var adjustsImageTintColorAutomatically: Bool = true {
        didSet {
            guard oldValue != adjustsImageTintColorAutomatically else { return }
            applyNormalImage()
        }
    }

    /// 高亮状态下的透明度（对齐 QMUI 的 NavBarHighlightedAlpha 默认值）
    open var highlightedAlpha: CGFloat = 0.2 {
        didSet { applyNormalImage() }
    }

    /// 禁用状态下的透明度（对齐 QMUI 的 NavBarDisabledAlpha 默认值）
    open var disabledAlpha: CGFloat = 0.2 {
        didSet { applyNormalImage() }
    }

    // MARK: - 私有属性

    /// 业务设置的原始 normal 图片（未做 template / alpha 处理）
    private var normalOriginalImage: UIImage?
    /// 自动生成的高亮图 / 禁用图，用于区分业务主动设置的图片
    private var defaultHighlightedImage: UIImage?
    private var defaultDisabledImage: UIImage?
    /// 业务是否主动设置过 normal 标题颜色
    private var hasCustomNormalTitleColor = false
    private var isApplyingTitleColors = false

    // MARK: - 初始化

    /// 指定初始化方法，对应 QMUINavigationButton(type:title:)
    public init(type: ButtonType, title: String? = nil) {
        self.navButtonType = type
        super.init(frame: .zero)
        setTitle(title, for: .normal)
        renderButtonStyle()
        sizeToFit()
    }

    /// 对应 QMUINavigationButton(image:)
    public convenience init(image: UIImage?) {
        self.init(type: .image)
        setImage(image, for: .normal)
        sizeToFit()
    }

    public override init(frame: CGRect) {
        self.navButtonType = .normal
        super.init(frame: frame)
        renderButtonStyle()
    }

    required public init?(coder: NSCoder) {
        self.navButtonType = .normal
        super.init(coder: coder)
        renderButtonStyle()
    }

    // MARK: - 样式

    private func renderButtonStyle() {
        let configuration = ChimpionConfiguration.shared
        if let font = configuration.navBarButtonFont {
            titleLabel?.font = font
        }
        titleLabel?.backgroundColor = .clear
        titleLabel?.lineBreakMode = .byTruncatingTail
        contentMode = .center
        contentHorizontalAlignment = .center
        contentVerticalAlignment = .center

        // 与 UIBarButtonItem 保持一致：高亮/禁用用透明度表达，而不是系统默认的换色
        adjustsImageWhenHighlighted = false
        adjustsImageWhenDisabled = false

        switch navButtonType {
        case .normal:
            break
        case .bold:
            if let font = configuration.navBarButtonFontBold {
                titleLabel?.font = font
            }
        case .image:
            break
        case .back:
            let tintColor: UIColor = configuration.navBarTintColor ?? self.tintColor ?? .systemBlue
            let backIndicator: UIImage? = {
                if let image = configuration.navBarBackIndicatorImage {
                    return image
                }
                let symbolConfiguration = UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
                return UIImage(systemName: "chevron.left", withConfiguration: symbolConfiguration)?
                    .withTintColor(tintColor, renderingMode: .alwaysOriginal)
            }()
            adjustsImageTintColorAutomatically = false
            contentHorizontalAlignment = .left
            titleEdgeInsets = UIEdgeInsets(top: 0, left: 6, bottom: 0, right: -6)
            if let backIndicator {
                setImage(backIndicator, for: .normal)
            }
        }

        if !hasCustomNormalTitleColor {
            applyTitleColors()
        }
    }

    // MARK: - 图片处理

    open override func setImage(_ image: UIImage?, for state: UIControl.State) {
        // 仅接管 normal 状态图片：自动生成高亮/禁用图并处理 template 渲染
        if state == .normal {
            if let image, image !== defaultHighlightedImage, image !== defaultDisabledImage {
                normalOriginalImage = image
                applyNormalImage()
            } else if image == nil {
                normalOriginalImage = nil
                defaultHighlightedImage = nil
                defaultDisabledImage = nil
                super.setImage(nil, for: .normal)
                super.setImage(nil, for: .highlighted)
                super.setImage(nil, for: .disabled)
            }
            return
        }
        // 非 normal 状态：业务主动设置时直接透传
        if let image, image !== defaultHighlightedImage, image !== defaultDisabledImage {
            if state != .highlighted, self.image(for: .highlighted) === defaultHighlightedImage {
                defaultHighlightedImage = nil
                super.setImage(nil, for: .highlighted)
            }
            if state != .disabled, self.image(for: .disabled) === defaultDisabledImage {
                defaultDisabledImage = nil
                super.setImage(nil, for: .disabled)
            }
        }
        super.setImage(image, for: state)
    }

    private func applyNormalImage() {
        guard let original = normalOriginalImage else { return }

        let normal: UIImage
        if adjustsImageTintColorAutomatically {
            normal = original.withRenderingMode(.alwaysTemplate)
        } else {
            normal = original.withRenderingMode(.alwaysOriginal)
        }

        let highlighted = original.chimpion_imageWithAlpha(highlightedAlpha, renderingMode: normal.renderingMode)
        let disabled = original.chimpion_imageWithAlpha(disabledAlpha, renderingMode: normal.renderingMode)
        defaultHighlightedImage = highlighted
        defaultDisabledImage = disabled

        super.setImage(normal, for: .normal)
        super.setImage(highlighted, for: .highlighted)
        super.setImage(disabled, for: .disabled)
    }

    // MARK: - 文字颜色

    open override func setTitleColor(_ color: UIColor?, for state: UIControl.State) {
        if !isApplyingTitleColors, state == .normal {
            // 业务主动设置过 normal 标题颜色后，不再被 tintColorDidChange 覆盖
            hasCustomNormalTitleColor = color != nil
        }
        super.setTitleColor(color, for: state)
    }

    open override func tintColorDidChange() {
        super.tintColorDidChange()
        guard !hasCustomNormalTitleColor else { return }
        applyTitleColors()
    }

    private func applyTitleColors() {
        isApplyingTitleColors = true
        defer { isApplyingTitleColors = false }
        let color = tintColor ?? .systemBlue
        setTitleColor(color, for: .normal)
        setTitleColor(color.withAlphaComponent(highlightedAlpha), for: .highlighted)
        setTitleColor(color.withAlphaComponent(disabledAlpha), for: .disabled)
    }

    // MARK: - 点击区域

    /// 扩大点击热区，弥补未使用 contentEdgeInsets 造成的可点击区域偏小
    open override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        guard !bounds.isEmpty, isUserInteractionEnabled, !isHidden, alpha > 0.01 else {
            return super.point(inside: point, with: event)
        }
        let expanded = bounds.insetBy(dx: -10, dy: -10)
        return expanded.contains(point)
    }
}

// MARK: - 图片透明度处理

private extension UIImage {
    func chimpion_imageWithAlpha(_ alpha: CGFloat, renderingMode: UIImage.RenderingMode) -> UIImage {
        guard alpha < 1 else { return withRenderingMode(renderingMode) }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        format.opaque = false
        let rendered = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: size), blendMode: .normal, alpha: alpha)
        }
        return rendered.withRenderingMode(renderingMode)
    }
}
#endif
