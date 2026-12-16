//
//  ChimpionTableView.swift
//  MyToolLibrary
//
//  依照 QMUIKit 的 QMUITableView / QMUITableViewDelegate / QMUITableViewDataSource /
//  QMUITableViewCell 自建的表格组件体系（纯 UIKit，不依赖 QMUIKit）。
//

#if canImport(UIKit)
import UIKit

// MARK: - 协议（对齐 QMUITableViewDelegate / QMUITableViewDataSource）

/// 对齐 QMUITableViewDelegate：继承系统 UITableViewDelegate，附带 QMUI 的 touchesShouldCancel hook。
@objc public protocol ChimpionTableViewDelegate: UITableViewDelegate {
    @objc optional func tableView(_ tableView: ChimpionTableView,
                                  touchesShouldCancelInContentView view: UIView) -> Bool
}

/// 对齐 QMUITableViewDataSource：继承系统 UITableViewDataSource。
public protocol ChimpionTableViewDataSource: UITableViewDataSource {}

// MARK: - ChimpionTableView（对齐 QMUITableView）

/// 对齐 QMUITableView。QMUI 的 QMUITableView 仅重新声明了 delegate/dataSource 的协议类型，
/// 行为与系统 UITableView 一致；本组件直接继承系统行为，并在 touchesShouldCancel 处转发 hook。
open class ChimpionTableView: UITableView {

    open override func touchesShouldCancel(in view: UIView) -> Bool {
        if let delegate = delegate as? ChimpionTableViewDelegate,
           let result = delegate.tableView?(self, touchesShouldCancelInContentView: view) {
            return result
        }
        return super.touchesShouldCancel(in: view)
    }
}

// MARK: - ChimpionTableViewCellPosition（对齐 QMUITableViewCellPosition）

/// cell 在 section 中的位置（对齐 QMUITableViewCellPosition）。
public enum ChimpionTableViewCellPosition: Int {
    case isolated = 0
    case top = 1
    case middle = 2
    case bottom = 3
}

// MARK: - ChimpionTableViewCell（对齐 QMUITableViewCell）

/// 对齐 QMUITableViewCell。提供 imageEdgeInsets 等布局偏移、enabled 禁用样式、parentTableView、
/// cellPosition 及两个子类 hook。默认偏移为 0，不重写系统布局，行为与原生 cell 一致。
open class ChimpionTableViewCell: UITableViewCell {

    /// 调整 imageView 位置偏移（对齐 QMUI，仅对 default/subtitle 样式生效）。
    open var imageEdgeInsets: UIEdgeInsets = .zero { didSet { setNeedsLayout() } }

    /// 调整 textLabel 位置偏移（对齐 QMUI，仅对 default/subtitle 样式生效）。
    open var textLabelEdgeInsets: UIEdgeInsets = .zero { didSet { setNeedsLayout() } }

    /// 调整 detailTextLabel 位置偏移（对齐 QMUI）。
    open var detailTextLabelEdgeInsets: UIEdgeInsets = .zero { didSet { setNeedsLayout() } }

    /// 调整右侧 accessoryView 布局偏移（对齐 QMUI）。
    open var accessoryEdgeInsets: UIEdgeInsets = .zero { didSet { setNeedsLayout() } }

    /// 调整右侧 accessoryView 的点击响应区域（对齐 QMUI，默认 (-12,-12,-12,-12)）。
    open var accessoryHitTestEdgeInsets: UIEdgeInsets = UIEdgeInsets(top: -12, left: -12, bottom: -12, right: -12)

    /// 当前 cell 是否可用，setter 内调整子视图样式展示禁用态（对齐 QMUI）。
    open var isEnabled: Bool = true {
        didSet {
            guard isEnabled != oldValue else { return }
            let targetAlpha: CGFloat = isEnabled ? 1 : 0.5
            imageView?.alpha = targetAlpha
            textLabel?.alpha = targetAlpha
            detailTextLabel?.alpha = targetAlpha
        }
    }

    /// 保存对 tableView 的弱引用（对齐 QMUI）。
    open weak var parentTableView: UITableView?

    /// cell 处于 section 中的位置（对齐 QMUI）。
    public private(set) var cellPosition: ChimpionTableViewCellPosition = .isolated

    // MARK: - 初始化

    public override init(style: UITableViewCell.CellStyle, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        currentCellStyle = style
        didInitialize(with: style)
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        currentCellStyle = .default
        didInitialize(with: .default)
    }

    /// 对齐 QMUITableViewCell 的首选初始化方法（OC: initForTableView:withStyle:reuseIdentifier:）。
    /// 必须是 designated init?，业务子类才能用 `override init?(for:withStyle:reuseIdentifier:)` 重写。
    public init?(for tableView: UITableView?,
                 withStyle style: UITableViewCell.CellStyle,
                 reuseIdentifier: String) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        currentCellStyle = style
        self.parentTableView = tableView
        didInitialize(with: style)
    }

    /// 对齐 QMUITableViewCell 的简化初始化方法（OC: initForTableView:withReuseIdentifier:）。
    public init?(for tableView: UITableView?, withReuseIdentifier reuseIdentifier: String) {
        super.init(style: .default, reuseIdentifier: reuseIdentifier)
        currentCellStyle = .default
        self.parentTableView = tableView
        didInitialize(with: .default)
    }

    // MARK: - 子类 hooks（对齐 QMUISubclassingHooks）

    /// 初始化时调用，两个 designated initializer 都会触发（对齐 didInitializeWithStyle:）。
    @objc open func didInitialize(with style: UITableViewCell.CellStyle) {}

    /// 设置 cell 外观，在 cellForRow 中调用。默认实现更新 cellPosition。
    /// 对齐较新 QMUI 版本将 updateCellAppearanceWithIndexPath: 重命名为 updateAppearanceWithIndexPath:，
    /// Swift 导入为 updateAppearance(with:)。
    @objc open func updateAppearance(with indexPath: IndexPath?) {
        guard let indexPath, let tableView = parentTableView else {
            cellPosition = .isolated
            return
        }
        let numberOfRows = tableView.numberOfRows(inSection: indexPath.section)
        if numberOfRows <= 1 {
            cellPosition = .isolated
        } else if indexPath.row == 0 {
            cellPosition = .top
        } else if indexPath.row == numberOfRows - 1 {
            cellPosition = .bottom
        } else {
            cellPosition = .middle
        }
    }

    /// 兼容旧名：转发到 updateAppearance(with:)。
    @objc open func updateCellAppearance(with indexPath: IndexPath?) {
        updateAppearance(with: indexPath)
    }

    // MARK: - 布局

    open override func layoutSubviews() {
        super.layoutSubviews()
        // 仅当系统样式且存在明确偏移时应用，避免影响自定义子视图布局。
        guard let style = currentCellStyle,
              style == .default || style == .subtitle else { return }
        if let imageView = imageView, imageEdgeInsets != .zero {
            imageView.frame = imageView.frame.inset(by: imageEdgeInsets.inverted())
        }
        if let textLabel = textLabel, textLabelEdgeInsets != .zero {
            textLabel.frame = textLabel.frame.inset(by: textLabelEdgeInsets.inverted())
        }
        if let detailTextLabel = detailTextLabel, detailTextLabelEdgeInsets != .zero {
            detailTextLabel.frame = detailTextLabel.frame.inset(by: detailTextLabelEdgeInsets.inverted())
        }
    }

    /// 记录初始化时的系统样式，供 inset 布局判断使用。
    private var currentCellStyle: UITableViewCell.CellStyle?

    open override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if let accessoryView = accessoryView,
           accessoryHitTestEdgeInsets != .zero,
           accessoryView.frame.inset(by: accessoryHitTestEdgeInsets).contains(point) {
            return accessoryView
        }
        return super.hitTest(point, with: event)
    }
}

// MARK: - UIEdgeInsets 取反辅助

private extension UIEdgeInsets {
    func inverted() -> UIEdgeInsets {
        UIEdgeInsets(top: -top, left: -left, bottom: -bottom, right: -right)
    }
}

#endif
