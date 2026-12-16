#if canImport(UIKit)
import UIKit

// MARK: - 用于替代 QMUIKit 中 qmui_ 系列扩展方法的等价实现。
// 命名统一使用 chimpion_ 前缀，避免与 QMUIKit 同名扩展产生歧义。
// 仅覆盖 igather 项目中实际调用、且可用系统 UIKit 等价实现的方法；
// 深度依赖 QMUIKit 内部机制（swizzling / cell 绘制 / 导航栏协调）的方法不在此列。

public extension UIView {
    /// 等价于 QMUI 的 qmui_removeAllSubviews
    func chimpion_removeAllSubviews() {
        subviews.forEach { $0.removeFromSuperview() }
    }

    /// 等价于 QMUI 的 qmui_left（frame.minX）
    var chimpion_left: CGFloat {
        get { frame.minX }
        set { frame.origin.x = newValue }
    }

    /// 等价于 QMUI 的 qmui_right（frame.maxX）
    var chimpion_right: CGFloat {
        get { frame.maxX }
        set { frame.origin.x = newValue - frame.width }
    }

    /// 等价于 QMUI 的 qmui_width（frame.width）
    var chimpion_width: CGFloat {
        get { frame.width }
        set { frame.size.width = newValue }
    }

    /// 等价于 QMUI 的 qmui_height（frame.height）
    var chimpion_height: CGFloat {
        get { frame.height }
        set { frame.size.height = newValue }
    }

    /// 等价于 QMUI 的 qmui_size（frame.size）
    var chimpion_size: CGSize {
        get { frame.size }
        set { frame.size = newValue }
    }

    /// 等价于 QMUI 的 qmui_viewController：沿响应链向上找到所在的视图控制器。
    /// QMUI 通过 method swizzling 在 viewDidLoad 时给根 view 绑定控制器，
    /// 这里改用系统响应链 next 遍历，结果一致且不依赖 swizzling。
    var chimpion_viewController: UIViewController? {
        var next: UIResponder? = self
        while let responder = next {
            if let vc = responder as? UIViewController { return vc }
            next = responder.next
        }
        return nil
    }
}

public extension UIControl {
    /// 等价于 QMUI 的 qmui_tapBlock：点击 UIControl 时回调。
    /// 通过关联对象持有 block，addTarget 到 self，避免 QMUI 的 swizzling 实现。
    private static var tapBlockKey: UInt8 = 0

    var chimpion_tapBlock: ((_ sender: UIControl) -> Void)? {
        get {
            objc_getAssociatedObject(self, &UIControl.tapBlockKey) as? (UIControl) -> Void
        }
        set {
            objc_setAssociatedObject(self, &UIControl.tapBlockKey, newValue, .OBJC_ASSOCIATION_COPY_NONATOMIC)
            removeTarget(self, action: #selector(chimpion_handleTap(_:)), for: .touchUpInside)
            if newValue != nil {
                addTarget(self, action: #selector(chimpion_handleTap(_:)), for: .touchUpInside)
            }
        }
    }

    @objc private func chimpion_handleTap(_ sender: UIControl) {
        chimpion_tapBlock?(sender)
    }
}

public extension UIBarButtonItem {
    /// 等价于 QMUI 的 qmui_item(with:target:action:)（customView 重载）：
    /// 用传入的 view 作为自定义视图，并为其添加 touchUpInside 事件。
    static func chimpion_item(with view: UIView, target: Any?, action: Selector?) -> UIBarButtonItem {
        if let control = view as? UIControl, let action {
            control.addTarget(target, action: action, for: .touchUpInside)
        }
        return UIBarButtonItem(customView: view)
    }
}

/// 等价于 QMUI 的 QMUIViewSelfSizingHeight（= INFINITY），用于让发布方按内容自定高度。
public let ChimpionViewSelfSizingHeight: CGFloat = .infinity

// MARK: - UIViewController

public extension UIViewController {
    /// 等价于 QMUI 的 qmui_isPresented()：当前控制器是否以 present 的方式显示。
    /// 若 self 位于 UINavigationController 中且是栈底控制器，则以 navigationController 是否被 present 为判断依据。
    func chimpion_isPresented() -> Bool {
        var viewController: UIViewController = self
        if let navigationController {
            guard navigationController.viewControllers.first === self else { return false }
            viewController = navigationController
        }
        return viewController.presentingViewController?.presentedViewController === viewController
    }

    /// 等价于 QMUI 的 qmui_tabBarSpacingInViewCoordinator：
    /// 底部 UITabBar 在 self.view 坐标系里的占位高度；没有 tabBar / 被隐藏 / 无交集时返回 0。
    var chimpion_tabBarSpacingInViewCoordinator: CGFloat {
        guard isViewLoaded else { return 0 }
        guard let tabBarController else { return 0 }
        let tabBar = tabBarController.tabBar
        guard !tabBar.isHidden else { return 0 }
        if hidesBottomBarWhenPushed, navigationController?.viewControllers.first !== self {
            return 0
        }
        guard let tabBarSuperview = tabBar.superview else { return 0 }
        let tabBarFrame = view.bounds.intersection(view.convert(tabBar.frame, from: tabBarSuperview))
        guard !tabBarFrame.isNull, !tabBarFrame.isInfinite else { return 0 }
        return view.bounds.height - tabBarFrame.minY
    }
}

// MARK: - UIView（自定义导航栏标题标记）

public extension UIView {
    private static var useAsNavigationTitleViewKey: UInt8 = 0

    /// 等价于 QMUI 的 qmui_useAsNavigationTitleView：
    /// 标记当前 view 用作自定义导航栏标题，开启后会修正 UINavigationBar 对 titleView 的尺寸布局。
    var chimpion_useAsNavigationTitleView: Bool {
        get {
            (objc_getAssociatedObject(self, &UIView.useAsNavigationTitleViewKey) as? NSNumber)?.boolValue ?? false
        }
        set {
            objc_setAssociatedObject(self, &UIView.useAsNavigationTitleViewKey, NSNumber(value: newValue), .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
            if newValue {
                UINavigationBar.chimpion_installTitleViewLayoutSwizzleIfNeeded()
            }
        }
    }
}

extension UINavigationBar {
    private static var titleViewLayoutSwizzled = false

    static func chimpion_installTitleViewLayoutSwizzleIfNeeded() {
        guard !titleViewLayoutSwizzled else { return }
        titleViewLayoutSwizzled = true
        let originalSelector = NSSelectorFromString("layoutSubviews")
        let swizzledSelector = #selector(UINavigationBar.chimpion_layoutSubviewsForTitleView)
        guard let originalMethod = class_getInstanceMethod(UINavigationBar.self, originalSelector),
              let swizzledMethod = class_getInstanceMethod(UINavigationBar.self, swizzledSelector)
        else { return }
        method_exchangeImplementations(originalMethod, swizzledMethod)
    }

    @objc private func chimpion_layoutSubviewsForTitleView() {
        // 方法交换后，此次调用即系统原始 layoutSubviews
        chimpion_layoutSubviewsForTitleView()
        guard let titleView = topItem?.titleView, titleView.chimpion_useAsNavigationTitleView else { return }
        let titleViewMaximumWidth = titleView.bounds.width
        var titleViewSize = titleView.sizeThatFits(CGSize(width: titleViewMaximumWidth, height: CGFloat.greatestFiniteMagnitude))
        titleViewSize.height = ceil(titleViewSize.height)
        // 当在 UINavigationBar 里使用自定义 titleView 时，系统不会按 sizeThatFits 更新高度，这里自行修正高度与 y 值
        if titleView.bounds.height != titleViewSize.height {
            let titleViewMinY = titleView.frame.minY - ((titleViewSize.height - titleView.bounds.height) / 2.0)
            titleView.frame = CGRect(x: titleView.frame.minX,
                                     y: titleViewMinY,
                                     width: min(titleViewMaximumWidth, titleViewSize.width),
                                     height: titleViewSize.height)
        }
        if titleView.bounds.width != titleViewSize.width {
            titleView.frame.size.width = titleViewSize.width
        }
    }
}

// MARK: - UITableViewCell（自定义分隔线）

/// 等价于 QMUI 的 QMUITableViewCellSeparatorInsetsNone：返回该值表示不显示分隔线。
public let ChimpionTableViewCellSeparatorInsetsNone = UIEdgeInsets(top: CGFloat.infinity,
                                                                   left: CGFloat.infinity,
                                                                   bottom: CGFloat.infinity,
                                                                   right: CGFloat.infinity)

private final class ChimpionSeparatorInsetsBlockBox {
    let block: (UITableView, UITableViewCell) -> UIEdgeInsets
    init(block: @escaping (UITableView, UITableViewCell) -> UIEdgeInsets) {
        self.block = block
    }
}

public extension UITableViewCell {
    private static var separatorInsetsBlockKey: UInt8 = 0

    /// 等价于 QMUI 的 qmui_separatorInsetsBlock：
    /// 通过 block 返回当前 cell 分隔线的 insets，基于 cell 宽度减去 insets 得到分隔线位置；
    /// 返回 ChimpionTableViewCellSeparatorInsetsNone 时不显示分隔线。
    var chimpion_separatorInsetsBlock: ((UITableView, UITableViewCell) -> UIEdgeInsets)? {
        get {
            (objc_getAssociatedObject(self, &UITableViewCell.separatorInsetsBlockKey) as? ChimpionSeparatorInsetsBlockBox)?.block
        }
        set {
            if let newValue {
                objc_setAssociatedObject(self, &UITableViewCell.separatorInsetsBlockKey,
                                         ChimpionSeparatorInsetsBlockBox(block: newValue),
                                         .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                UITableViewCell.chimpion_installSeparatorLayoutSwizzleIfNeeded()
                setNeedsLayout()
            } else {
                objc_setAssociatedObject(self, &UITableViewCell.separatorInsetsBlockKey, nil, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
                chimpion_customSeparatorLayer?.isHidden = true
                chimpion_restoreSystemSeparatorViews(in: self)
            }
        }
    }
}

extension UITableViewCell {
    private static var customSeparatorLayerKey: UInt8 = 0
    private static var separatorLayoutSwizzled = false

    static func chimpion_installSeparatorLayoutSwizzleIfNeeded() {
        guard !separatorLayoutSwizzled else { return }
        separatorLayoutSwizzled = true
        let originalSelector = NSSelectorFromString("layoutSubviews")
        let swizzledSelector = #selector(UITableViewCell.chimpion_layoutSubviewsForSeparator)
        guard let originalMethod = class_getInstanceMethod(UITableViewCell.self, originalSelector),
              let swizzledMethod = class_getInstanceMethod(UITableViewCell.self, swizzledSelector)
        else { return }
        method_exchangeImplementations(originalMethod, swizzledMethod)
    }

    @objc private func chimpion_layoutSubviewsForSeparator() {
        // 方法交换后，此次调用即系统原始 layoutSubviews
        chimpion_layoutSubviewsForSeparator()
        chimpion_updateCustomSeparatorIfNeeded()
    }

    private var chimpion_customSeparatorLayer: CALayer? {
        objc_getAssociatedObject(self, &UITableViewCell.customSeparatorLayerKey) as? CALayer
    }

    private func chimpion_enclosingTableView() -> UITableView? {
        var view = superview
        while let current = view {
            if let tableView = current as? UITableView { return tableView }
            view = current.superview
        }
        return nil
    }

    private func chimpion_updateCustomSeparatorIfNeeded() {
        guard let box = objc_getAssociatedObject(self, &UITableViewCell.separatorInsetsBlockKey) as? ChimpionSeparatorInsetsBlockBox else { return }
        guard let tableView = chimpion_enclosingTableView(), tableView.separatorStyle != .none else {
            chimpion_setCustomSeparatorHidden(true)
            return
        }
        let insets = box.block(tableView, self)
        if insets == ChimpionTableViewCellSeparatorInsetsNone {
            chimpion_setCustomSeparatorHidden(true)
            return
        }
        // 隐藏系统分隔线，使用自绘 layer 绘制
        chimpion_hideSystemSeparatorViews(in: self)
        let layer = chimpion_separatorLayer()
        let pixel = 1.0 / max(traitCollection.displayScale, 1.0)
        let width = max(0, bounds.width - insets.left - insets.right)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.backgroundColor = (tableView.separatorColor ?? .separator).cgColor
        layer.frame = CGRect(x: insets.left,
                             y: bounds.height - pixel + insets.top - insets.bottom,
                             width: width,
                             height: pixel)
        layer.isHidden = false
        CATransaction.commit()
    }

    private func chimpion_separatorLayer() -> CALayer {
        if let layer = chimpion_customSeparatorLayer { return layer }
        let layer = CALayer()
        layer.name = "chimpion_separator"
        self.layer.addSublayer(layer)
        objc_setAssociatedObject(self, &UITableViewCell.customSeparatorLayerKey, layer, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        return layer
    }

    private func chimpion_setCustomSeparatorHidden(_ hidden: Bool) {
        guard let layer = chimpion_customSeparatorLayer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.isHidden = hidden
        CATransaction.commit()
    }

    private func chimpion_hideSystemSeparatorViews(in view: UIView) {
        for subview in view.subviews {
            if String(describing: type(of: subview)).contains("Separator") {
                subview.isHidden = true
            } else {
                chimpion_hideSystemSeparatorViews(in: subview)
            }
        }
    }

    private func chimpion_restoreSystemSeparatorViews(in view: UIView) {
        for subview in view.subviews {
            if String(describing: type(of: subview)).contains("Separator") {
                subview.isHidden = false
            } else {
                chimpion_restoreSystemSeparatorViews(in: subview)
            }
        }
    }
}
#endif
