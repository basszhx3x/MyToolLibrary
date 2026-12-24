#if canImport(UIKit)
import UIKit

/// 可替代 QMUIFloatLayoutView 的流式布局视图（纯 UIKit，不依赖 QMUIKit）。
/// 类似 CSS 的 float:left，通过 `addSubview(_:)` 添加子视图即可自动换行排布。
/// 支持 `contentMode = .left / .right` 控制对齐方式，默认左对齐。
@objc(ChimpionFloatLayoutView)
open class ChimpionFloatLayoutView: UIView {

    /// 与 QMUI 的 QMUIFloatLayoutViewAutomaticalMaximumItemSize 一致：
    /// 表示 item 的最大宽高根据当前视图内容大小自动调整，避免内容溢出。
    public static let automaticalMaximumItemSize = CGSize(width: -1, height: -1)

    // MARK: - 公开属性

    /// 内部 padding，默认 .zero
    open var padding: UIEdgeInsets = .zero {
        didSet { setNeedsLayout(); invalidateIntrinsicContentSize() }
    }

    /// item 的最小宽高，默认 .zero（不限制）
    @IBInspectable open var minimumItemSize: CGSize = .zero {
        didSet { setNeedsLayout(); invalidateIntrinsicContentSize() }
    }

    /// item 的最大宽高，默认自动计算
    @IBInspectable open var maximumItemSize: CGSize = ChimpionFloatLayoutView.automaticalMaximumItemSize {
        didSet { setNeedsLayout(); invalidateIntrinsicContentSize() }
    }

    /// item 之间的间距，默认 .zero。
    /// 注意：边缘的 item 布局时不会考虑对应的 top/bottom/left/right 边距。
    open var itemMargins: UIEdgeInsets = .zero {
        didSet { setNeedsLayout(); invalidateIntrinsicContentSize() }
    }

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
        contentMode = .left
    }

    // MARK: - 自定高度

    /// 支持通过 `frame.size.height = ChimpionViewSelfSizingHeight` 让高度按内容自适应，
    /// 与 QMUIKit 的 UIView (QMUI_Layout) 行为一致，移除 QMUIKit 后仍可正常工作。
    open override var frame: CGRect {
        get { super.frame }
        set {
            var newFrame = newValue
            if newFrame.size.width > 0, newFrame.size.height.isInfinite {
                let fittingSize = sizeThatFits(CGSize(width: newFrame.size.width, height: CGFloat.greatestFiniteMagnitude))
                newFrame.size.height = round(fittingSize.height * UIScreen.main.scale) / UIScreen.main.scale
            }
            super.frame = newFrame
        }
    }

    // MARK: - 布局

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        layoutSubviews(with: size, shouldLayout: false)
    }

    open override var intrinsicContentSize: CGSize {
        let width = bounds.width > 0 ? bounds.width : CGFloat.greatestFiniteMagnitude
        return sizeThatFits(CGSize(width: width, height: CGFloat.greatestFiniteMagnitude))
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        _ = layoutSubviews(with: bounds.size, shouldLayout: true)
    }

    @discardableResult
    private func layoutSubviews(with size: CGSize, shouldLayout: Bool) -> CGSize {
        let visibleItems = subviews.filter { !$0.isHidden }
        let horizontalPadding = padding.left + padding.right
        let verticalPadding = padding.top + padding.bottom

        guard !visibleItems.isEmpty else {
            return CGSize(width: horizontalPadding, height: verticalPadding)
        }

        let alignRight = contentMode == .right
        var itemOrigin = CGPoint(
            x: alignRight ? size.width - padding.right : padding.left,
            y: padding.top
        )
        var currentRowMaxY = itemOrigin.y

        let automaticMax = maximumItemSize == Self.automaticalMaximumItemSize
        var maximumItemSize = automaticMax
            ? CGSize(width: size.width - horizontalPadding, height: size.height - verticalPadding)
            : self.maximumItemSize
        if maximumItemSize.width.isInfinite { maximumItemSize.width = CGFloat.greatestFiniteMagnitude }
        if maximumItemSize.height.isInfinite { maximumItemSize.height = CGFloat.greatestFiniteMagnitude }
        maximumItemSize.width = max(0, maximumItemSize.width)
        maximumItemSize.height = max(0, maximumItemSize.height)

        var line = -1
        for (index, itemView) in visibleItems.enumerated() {
            var itemViewSize = itemView.sizeThatFits(maximumItemSize)
            itemViewSize.width = min(maximumItemSize.width, max(minimumItemSize.width, itemViewSize.width))
            itemViewSize.height = min(maximumItemSize.height, max(minimumItemSize.height, itemViewSize.height))

            let shouldBreakline: Bool
            if index == 0 {
                shouldBreakline = true
            } else {
                shouldBreakline = alignRight
                    ? itemOrigin.x - itemMargins.right - itemViewSize.width - padding.left < 0
                    : itemOrigin.x + itemMargins.left + itemViewSize.width + padding.right > size.width
            }

            let itemViewFrame: CGRect
            if shouldBreakline {
                line += 1
                if line > 0 { currentRowMaxY += itemMargins.top }
                itemViewFrame = CGRect(
                    x: alignRight ? size.width - padding.right - itemViewSize.width : padding.left,
                    y: currentRowMaxY,
                    width: itemViewSize.width,
                    height: itemViewSize.height
                )
                itemOrigin.y = itemViewFrame.minY
            } else {
                itemViewFrame = CGRect(
                    x: alignRight ? itemOrigin.x - itemMargins.right - itemViewSize.width : itemOrigin.x + itemMargins.left,
                    y: itemOrigin.y,
                    width: itemViewSize.width,
                    height: itemViewSize.height
                )
            }

            itemOrigin.x = alignRight
                ? itemViewFrame.minX - itemMargins.left
                : itemViewFrame.maxX + itemMargins.right
            currentRowMaxY = max(currentRowMaxY, itemViewFrame.maxY + itemMargins.bottom)

            if shouldLayout {
                itemView.frame = itemViewFrame
            }
        }

        // 最后一行不需要考虑 itemMargins.bottom
        currentRowMaxY -= itemMargins.bottom
        return CGSize(width: size.width, height: currentRowMaxY + padding.bottom)
    }
}
#endif
