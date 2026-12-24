#if canImport(UIKit)
import UIKit

/// 可替代 QMUICommonViewController 的视图控制器基类，纯 UIKit 实现，不依赖 QMUIKit。
/// 提供与 QMUICommonViewController 一致的初始化钩子、subview/导航栏拆分、空界面、屏幕旋转等接口，接口命名对齐以便业务平滑迁移。
open class ChimpionCommonViewController: UIViewController {

    // MARK: - 标题视图

    /// 等价于 QMUICommonViewController.titleView（nullable），在 didInitialize 中创建并挂到 navigationItem.titleView。
    /// 声明为 optional 以保持业务现有的 `titleView?.xxx` 写法零改动。
    public var titleView: ChimpionNavigationTitleView?

    /// 当前界面支持的横竖屏方向，默认 .all
    open var supportedOrientationMask: UIInterfaceOrientationMask = .all

    // MARK: - 空界面

    private var _emptyView: ChimpionEmptyView?

    /// 空列表控件，懒加载（需在 self.view 加载后才会创建）
    public var emptyView: ChimpionEmptyView? {
        if _emptyView == nil, isViewLoaded {
            _emptyView = ChimpionEmptyView(frame: view.bounds)
        }
        return _emptyView
    }

    /// 当前 emptyView 是否显示
    public var isEmptyViewShowing: Bool {
        _emptyView?.superview != nil
    }

    // MARK: - 生命周期 / 初始化

    public override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        didInitialize()
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        didInitialize()
    }

    /// 便捷初始化：本类重写了全部 designated init 后不再自动继承 init()，显式提供以保证子类可直接用 Sub() 创建。
    public convenience init() {
        self.init(nibName: nil, bundle: nil)
    }

    /// 初始化钩子，两个 designated init 都会调用，子类重写这里做初始化（需调用 super）。
    @objc open func didInitialize() {
        extendedLayoutIncludesOpaqueBars = true
        // 与 QMUI didInitialize 一致：创建 titleView 并挂到导航栏（storyboard 可能已带 self.title）
        let titleView = ChimpionNavigationTitleView()
        titleView.title = self.title
        if let titleColor = ChimpionConfiguration.shared.navBarTitleColor {
            titleView.titleLabel.textColor = titleColor
        }
        self.titleView = titleView
        navigationItem.titleView = titleView
        // 动态字体变化通知
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(contentSizeCategoryDidChanged(_:)),
            name: UIContentSizeCategory.didChangeNotification,
            object: nil
        )
    }

    open override func viewDidLoad() {
        super.viewDidLoad()
        initSubviews()
        setupHideKeyboardIfNeeded()
    }

    open override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        setupNavigationItems()
        setupToolbarItems()
    }

    open override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutEmptyView()
    }

    // MARK: - 子类钩子（对齐 QMUICommonViewController (QMUISubclassingHooks)）

    /// 初始化 self.view 的 subviews（只负责 init，布局写在 viewDidLayoutSubviews）
    @objc open func initSubviews() {}

    /// 设置/更新 navigationItem，viewWillAppear 自动调用
    @objc open func setupNavigationItems() {}

    /// 设置/更新 toolbarItem，viewWillAppear 自动调用
    @objc open func setupToolbarItems() {}

    /// 动态字体变化回调，子类可重写
    @objc open func contentSizeCategoryDidChanged(_ notification: Notification) {}

    // MARK: - 屏幕旋转

    open override var shouldAutorotate: Bool { true }

    open override var supportedInterfaceOrientations: UIInterfaceOrientationMask {
        supportedOrientationMask
    }

    // MARK: - 手势返回
    //
    // 注意：不在此声明 forceEnableInteractivePopGestureRecognizer()。
    // 该方法由 QMUIKit 的 UINavigationController (QMUI) 分类提供，配合 QMUINavigationController
    // 的手势返回机制使用（内部通过 respondsToSelector + 直接调用读取）。若在此重复声明，
    // 子类 override 时会同时看到「本基类声明」和「QMUI 分类声明」两个超类声明，
    // 触发 “cannot override more than one superclass declaration” 编译错误。

    // MARK: - 空界面接口（对齐 QMUICommonViewController）

    open func showEmptyView() {
        guard let emptyView else { return }
        if emptyView.superview !== view {
            emptyView.frame = view.bounds
            view.addSubview(emptyView)
        }
    }

    open func showEmptyViewWithLoading() {
        showEmptyView()
        emptyView?.setImage(nil)
        emptyView?.setLoadingViewHidden(false)
        emptyView?.setTextLabelText(nil)
        emptyView?.setDetailTextLabelText(nil)
        emptyView?.setActionButtonTitle(nil)
    }

    open func showEmptyViewWithText(_ text: String?, detailText: String?, buttonTitle: String?, buttonAction action: Selector?) {
        showEmptyViewWithLoading(false, image: nil, text: text, detailText: detailText, buttonTitle: buttonTitle, buttonAction: action)
    }

    open func showEmptyViewWithImage(_ image: UIImage?, text: String?, detailText: String?, buttonTitle: String?, buttonAction action: Selector?) {
        showEmptyViewWithLoading(false, image: image, text: text, detailText: detailText, buttonTitle: buttonTitle, buttonAction: action)
    }

    open func showEmptyViewWithLoading(_ showLoading: Bool, image: UIImage?, text: String?, detailText: String?, buttonTitle: String?, buttonAction action: Selector?) {
        showEmptyView()
        guard let emptyView else { return }
        emptyView.setLoadingViewHidden(!showLoading)
        emptyView.setImage(image)
        emptyView.setTextLabelText(text)
        emptyView.setDetailTextLabelText(detailText)
        emptyView.setActionButtonTitle(buttonTitle)
        emptyView.actionButton.removeTarget(nil, action: nil, for: .touchUpInside)
        if let action {
            emptyView.actionButton.addTarget(self, action: action, for: .touchUpInside)
        }
    }

    open func hideEmptyView() {
        _emptyView?.removeFromSuperview()
    }

    @discardableResult
    open func layoutEmptyView() -> Bool {
        guard let emptyView = _emptyView, emptyView.superview != nil, isViewLoaded else { return false }
        let newSize = emptyView.superview?.bounds.size ?? .zero
        if newSize != emptyView.frame.size {
            emptyView.frame = CGRect(origin: emptyView.frame.origin, size: newSize)
        }
        return true
    }

    // MARK: - 点击空白收键盘

    /// 等价于 QMUI 的 shouldHideKeyboardWhenTouchInView:，子类重写并返回 true 可在点击空白时收起键盘。
    @objc open func shouldHideKeyboardWhenTouch(in view: UIView?) -> Bool { false }

    /// 独立的手势 delegate（不让本类遵循 UIGestureRecognizerDelegate，避免与子类显式遵循该协议冲突）
    private lazy var hideKeyboardGestureDelegate = HideKeyboardGestureDelegate()

    private func setupHideKeyboardIfNeeded() {
        // 仅当子类重写了 shouldHideKeyboardWhenTouch(in:) 时才添加手势（与 QMUI 行为一致）
        let selector = #selector(shouldHideKeyboardWhenTouch(in:))
        guard Self.hasOverride(selector, of: ChimpionCommonViewController.self) else { return }
        let tap = UITapGestureRecognizer(target: self, action: #selector(handleHideKeyboardTap(_:)))
        tap.cancelsTouchesInView = false
        tap.delegate = hideKeyboardGestureDelegate
        view.addGestureRecognizer(tap)
    }

    @objc private func handleHideKeyboardTap(_ gesture: UITapGestureRecognizer) {
        guard let touchedView = gesture.view else { return }
        let location = gesture.location(in: touchedView)
        guard let target = touchedView.hitTest(location, with: nil) else { return }
        // 点击输入框本身不处理
        if target is UITextField || target is UITextView { return }
        if shouldHideKeyboardWhenTouch(in: target) {
            view.endEditing(true)
        }
    }

    /// 判断当前类是否重写了指定方法（相对于 baseClass 层级）
    private static func hasOverride(_ selector: Selector, of baseClass: AnyClass) -> Bool {
        guard let classMethod = class_getInstanceMethod(baseClass, selector),
              let selfMethod = class_getInstanceMethod(self, selector) else { return false }
        return method_getImplementation(classMethod) != method_getImplementation(selfMethod)
    }
}

// MARK: - 收键盘手势的独立 delegate

/// 独立对象，避免让 ChimpionCommonViewController 遵循 UIGestureRecognizerDelegate
/// 而与显式遵循该协议的子类产生 “Redundant conformance” 冲突。
private final class HideKeyboardGestureDelegate: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        true
    }
}
#endif
