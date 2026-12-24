//
//  ChimpionConfiguration.swift
//  MyToolLibrary
//
//  可替代 QMUIConfiguration 的全局配置中心（纯 UIKit，不依赖 QMUIKit）。
//  业务在 didFinishLaunching 中设置一次，供 Chimpion 系列组件读取。
//

#if canImport(UIKit)
import UIKit

public final class ChimpionConfiguration {

    /// 全局唯一配置实例
    public static let shared = ChimpionConfiguration()

    /// 兼容 QMUIConfiguration.sharedInstance() 风格的访问入口
    public static func sharedInstance() -> ChimpionConfiguration { shared }

    private init() {}

    // MARK: - 导航栏外观（对齐 QMUIConfiguration 常用属性）

    /// 导航栏 barStyle，默认 .default（系统样式）
    public var navBarStyle: UIBarStyle = .default

    /// 返回按钮是否显示文字，默认 false
    public var needsBackBarButtonItemTitle: Bool = false

    /// 导航栏按钮字体
    public var navBarButtonFont: UIFont?

    /// 导航栏按钮粗体字体
    public var navBarButtonFontBold: UIFont?

    /// 导航栏标题颜色
    public var navBarTitleColor: UIColor?

    /// 导航栏背景色
    public var navBarBarTintColor: UIColor?

    /// 导航栏按钮 / 图标 tintColor
    public var navBarTintColor: UIColor?

    /// 返回指示图
    public var navBarBackIndicatorImage: UIImage?

    /// 将当前配置应用到系统 UINavigationBar（仅覆盖已设置的项，保留系统/业务自定义部分）
    public func apply(to navigationBar: UINavigationBar) {
        navigationBar.barStyle = navBarStyle
        if let barTintColor = navBarBarTintColor {
            navigationBar.barTintColor = barTintColor
        }
        if let tintColor = navBarTintColor {
            navigationBar.tintColor = tintColor
        }
        if let titleColor = navBarTitleColor {
            var attrs = navigationBar.titleTextAttributes ?? [:]
            attrs[.foregroundColor] = titleColor
            navigationBar.titleTextAttributes = attrs
        }
        if let backIndicator = navBarBackIndicatorImage {
            navigationBar.backIndicatorImage = backIndicator
            navigationBar.backIndicatorTransitionMaskImage = backIndicator
        }
    }
}
#endif
