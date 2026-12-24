#if canImport(UIKit)
import UIKit

/// 可替代 QMUIGridView 的九宫格布局视图（纯 UIKit，不依赖 QMUIKit）。
/// 通过 `subviews` 排列 item，按列数和行高把每个 item 拉伸到相同大小；
/// 支持在 item 之间绘制占位式分隔线（实线 / 虚线）。
/// - Note: 与库内基于 UICollectionView 的 `ChimpionGridView` 是不同的组件，本类用于替换 `QMUIGridView`。
@objc(ChimpionGridLayoutView)
open class ChimpionGridLayoutView: UIView {

    // MARK: - 公开属性

    /// 列数，默认 0
    @IBInspectable open var columnCount: Int = 0 {
        didSet { setNeedsLayout() }
    }

    /// 每行高度，默认 0
    @IBInspectable open var rowHeight: CGFloat = 0 {
        didSet { invalidateIntrinsicContentSize(); setNeedsLayout() }
    }

    /// 内部 padding，默认 .zero
    open var padding: UIEdgeInsets = .zero {
        didSet { setNeedsLayout() }
    }

    /// item 之间的分隔线宽度，默认 0
    @IBInspectable open var separatorWidth: CGFloat = 0 {
        didSet {
            separatorLayer.lineWidth = separatorWidth
            separatorLayer.isHidden = separatorWidth <= 0
            setNeedsLayout()
        }
    }

    /// item 之间的分隔线颜色
    @IBInspectable open var separatorColor: UIColor? {
        didSet {
            separatorLayer.strokeColor = separatorColor?.cgColor
            setNeedsLayout()
        }
    }

    /// 分隔线是否使用虚线，默认 false
    @IBInspectable open var separatorDashed: Bool = false {
        didSet {
            separatorLayer.lineDashPattern = separatorDashed ? [3, 3] : nil
            setNeedsLayout()
        }
    }

    // MARK: - 私有属性

    private let separatorLayer = CAShapeLayer()

    // MARK: - 初始化

    public convenience init(column: Int, rowHeight: CGFloat) {
        self.init(frame: .zero)
        columnCount = column
        self.rowHeight = rowHeight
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
        separatorLayer.lineDashPattern = nil
        separatorLayer.isHidden = true
        separatorColor = UIColor(white: 0, alpha: 0.2)
        layer.addSublayer(separatorLayer)
    }

    // MARK: - 布局

    private var rowCount: Int {
        guard columnCount > 0 else { return 0 }
        let count = subviews.count
        return (count + columnCount - 1) / columnCount
    }

    private var stretchColumnWidth: CGFloat {
        guard columnCount > 0 else { return 0 }
        let horizontalPadding = padding.left + padding.right
        return floor((bounds.width - horizontalPadding - separatorWidth * CGFloat(columnCount - 1)) / CGFloat(columnCount))
    }

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        let rows = rowCount
        let totalHeight = max(0, CGFloat(rows) * rowHeight + CGFloat(max(0, rows - 1)) * separatorWidth)
            + padding.top + padding.bottom
        var result = size
        result.height = totalHeight
        return result
    }

    open override var intrinsicContentSize: CGSize {
        CGSize(width: UIView.noIntrinsicMetric, height: sizeThatFits(CGSize(width: bounds.width, height: CGFloat.greatestFiniteMagnitude)).height)
    }

    open override func layoutSubviews() {
        super.layoutSubviews()
        let subviewCount = subviews.count
        guard subviewCount > 0, columnCount > 0, !bounds.isEmpty else { return }

        let size = bounds.size
        let columnWidth = stretchColumnWidth
        let rowHeight = self.rowHeight
        let rows = rowCount

        let shouldShowSeparator = separatorWidth > 0
        let lineOffset = shouldShowSeparator ? separatorWidth / 2 : 0
        let separatorPath = shouldShowSeparator ? UIBezierPath() : nil

        for row in 0..<rows {
            for column in 0..<columnCount {
                let index = row * columnCount + column
                guard index < subviewCount else { continue }

                let isLastColumn = column == columnCount - 1
                let isLastRow = row == rows - 1
                let subview = subviews[index]
                var subviewFrame = CGRect(
                    x: columnWidth * CGFloat(column) + separatorWidth * CGFloat(column) + padding.left,
                    y: rowHeight * CGFloat(row) + separatorWidth * CGFloat(row) + padding.top,
                    width: columnWidth,
                    height: rowHeight
                )

                // 每行最后一个 item 占满剩余宽度，避免列宽取整造成右侧留白
                if isLastColumn {
                    subviewFrame.size.width = size.width
                        - (padding.left + padding.right)
                        - columnWidth * CGFloat(columnCount - 1)
                        - separatorWidth * CGFloat(columnCount - 1)
                }
                // 最后一行占满剩余高度，避免计算偏差
                if isLastRow {
                    subviewFrame.size.height = size.height
                        - (padding.top + padding.bottom)
                        - rowHeight * CGFloat(rows - 1)
                        - separatorWidth * CGFloat(rows - 1)
                }

                subview.frame = subviewFrame
                subview.setNeedsLayout()

                if let separatorPath, shouldShowSeparator {
                    let rightTop = CGPoint(x: subviewFrame.maxX + lineOffset, y: subviewFrame.minY)
                    let rightBottom = CGPoint(
                        x: rightTop.x - (isLastColumn ? lineOffset : 0),
                        y: subviewFrame.maxY + (isLastRow ? 0 : lineOffset)
                    )
                    let leftBottom = CGPoint(x: subviewFrame.minX, y: rightBottom.y)

                    if !isLastColumn {
                        separatorPath.move(to: rightTop)
                        separatorPath.addLine(to: rightBottom)
                    }
                    if !isLastRow {
                        separatorPath.move(to: rightBottom)
                        separatorPath.addLine(to: leftBottom)
                    }
                }
            }
        }

        if shouldShowSeparator {
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            separatorLayer.path = separatorPath?.cgPath
            CATransaction.commit()
        }
    }
}
#endif
