#if canImport(UIKit)
import UIKit

/// 可替代 QMUIBadgeLabel 的角标标签（纯 UIKit，不依赖 QMUIKit）。
/// 默认居中、圆角裁切；单个字符时按圆形计算尺寸，多字符时自适应胶囊形。
/// - Note: 显式指定 ObjC 类名，方便在 XIB / Storyboard 中直接使用 ChimpionBadgeLabel。
@objc(ChimpionBadgeLabel)
open class ChimpionBadgeLabel: ChimpionLabel {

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
        clipsToBounds = true
        textAlignment = .center
        layer.cornerCurve = .continuous
        backgroundColor = .systemRed
        textColor = .white
        font = .boldSystemFont(ofSize: 11)
        contentEdgeInsets = UIEdgeInsets(top: 2, left: 4, bottom: 2, right: 4)
    }

    // MARK: - 尺寸计算

    open override func sizeThatFits(_ size: CGSize) -> CGSize {
        let string = attributedText?.string ?? text
        let isSingleCharacter = string.map { $0.count == 1 } ?? false
        guard isSingleCharacter else {
            return super.sizeThatFits(size)
        }

        // 单字符时以「8」为基准计算，保证不同数字角标都是正圆
        let attributes: [NSAttributedString.Key: Any]
        if let attributedText, attributedText.length > 0 {
            attributes = attributedText.attributes(at: 0, effectiveRange: nil)
        } else {
            var attrs: [NSAttributedString.Key: Any] = [:]
            if let font { attrs[.font] = font }
            if let textColor { attrs[.foregroundColor] = textColor }
            attributes = attrs
        }
        let textRect = ("8" as NSString).boundingRect(
            with: CGSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin],
            attributes: attributes,
            context: nil
        )
        let horizontalInsets = contentEdgeInsets.left + contentEdgeInsets.right
        let verticalInsets = contentEdgeInsets.top + contentEdgeInsets.bottom
        var result = CGSize(
            width: ceil(textRect.width + horizontalInsets),
            height: ceil(textRect.height + verticalInsets)
        )
        result.width = max(result.width, result.height)
        result.height = result.width
        return result
    }

    // MARK: - 布局

    open override func layoutSubviews() {
        super.layoutSubviews()
        layer.cornerRadius = min(bounds.width / 2, bounds.height / 2)
    }
}
#endif
