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
#endif
