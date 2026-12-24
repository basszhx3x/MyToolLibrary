//
//  ChimpionNavigationController.swift
//  MyToolLibrary
//
//  依照 QMUIKit 的 QMUINavigationController 自建的导航控制器基类（纯 UIKit，不依赖 QMUIKit）。
//

#if canImport(UIKit)
import UIKit

/// 依照 QMUINavigationController 自建的导航控制器。
///
/// QMUINavigationController 的主类本身没有声明，真正的行为来自它的实现与分类：
/// 1. 通过独立的 delegator 转发 UINavigationControllerDelegate 的 willShow/didShow，并提供子类 hook；
/// 2. 将状态栏样式/隐藏、HomeIndicator、屏幕旋转的决定权转发给栈顶/可见控制器；
/// 3. 在 viewWillAppear/viewDidAppear 补一次 willShow/didShow（dismiss 回来不会走 nav delegate）。
///
/// 本组件保留上述核心行为，去掉 QMUI 的配置表、转场、外观代理等侵入式机制（项目未使用）。
open class ChimpionNavigationController: UINavigationController {

    /// 独立的 delegate 对象。基类不直接遵循 UINavigationControllerDelegate，
    /// 避免子类声明遵循时产生重复遵循冲突（与 QMUI 的 delegator 思路一致）。
    private lazy var chimpionDelegator = ChimpionNavigationControllerDelegator()

    open override func viewDidLoad() {
        super.viewDidLoad()
        ChimpionConfiguration.shared.apply(to: navigationBar)
        if delegate == nil {
            delegate = chimpionDelegator
        }
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        if let top = topViewController {
            willShowViewController(top, animated: animated)
        }
    }

    open override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if let top = topViewController {
            didShowViewController(top, animated: animated)
        }
    }

    deinit {
        if delegate === chimpionDelegator {
            delegate = nil
        }
    }

    // MARK: - 子类 hooks（对齐 QMUINavigationController (UISubclassingHooks)）

    /// 界面即将展示时调用，子类可重写。
    @objc open func willShowViewController(_ viewController: UIViewController, animated: Bool) {}

    /// 界面已展示时调用，子类可重写。
    @objc open func didShowViewController(_ viewController: UIViewController, animated: Bool) {}

    // MARK: - 状态栏（转发给栈顶控制器，对齐 QMUI）

    open override var childForStatusBarStyle: UIViewController? { topViewController }

    open override var childForStatusBarHidden: UIViewController? { topViewController }

    /// iOS 13 半屏 present / UISearchController 进入搜索状态时，系统仍可能直接询问 self，
    /// 这里做保护：优先返回栈顶控制器的样式（与 QMUI 的保护逻辑一致）。
    open override var preferredStatusBarStyle: UIStatusBarStyle {
        if let child = childForStatusBarStyle {
            return child.preferredStatusBarStyle
        }
        return super.preferredStatusBarStyle
    }

    // MARK: - HomeIndicator（对齐 QMUI）

    open override var childForHomeIndicatorAutoHidden: UIViewController? {
        topViewController
    }

    // MARK: - 屏幕旋转（转发给可见控制器，对齐 QMUI）

    open override var shouldAutorotate: Bool {
        guard let vc = rotatingViewController else { return true }
        return vc.shouldAutorotate
    }

    open override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        guard let vc = rotatingViewController else { return super.supportedInterfaceOrientations }
        return vc.supportedInterfaceOrientations
    }

    /// 参与旋转决策的控制器：优先可见控制器，正在 dismiss 或为 UIAlertController 时回退到栈顶，
    /// 避免 UIAlertController 的 supportedInterfaceOrientations 递归问题（与 QMUI 处理一致）。
    private var rotatingViewController: UIViewController? {
        var vc = visibleViewController ?? topViewController
        if let candidate = vc, candidate.isBeingDismissed || candidate is UIAlertController {
            vc = topViewController
        }
        return vc
    }
}

/// UINavigationControllerDelegate 的转发代理：把 willShow/didShow 转给导航控制器的子类 hook。
private final class ChimpionNavigationControllerDelegator: NSObject, UINavigationControllerDelegate {

    func navigationController(_ navigationController: UINavigationController,
                              willShow viewController: UIViewController,
                              animated: Bool) {
        (navigationController as? ChimpionNavigationController)?
            .willShowViewController(viewController, animated: animated)
    }

    func navigationController(_ navigationController: UINavigationController,
                              didShow viewController: UIViewController,
                              animated: Bool) {
        (navigationController as? ChimpionNavigationController)?
            .didShowViewController(viewController, animated: animated)
    }
}

#endif
