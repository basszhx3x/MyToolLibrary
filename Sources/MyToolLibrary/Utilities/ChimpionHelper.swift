//
//  ChimpionHelper.swift
//  MyToolLibrary
//
//  可替代 QMUIHelper 的设备与环境判断工具（纯 UIKit，不依赖 QMUIKit）。
//

#if canImport(UIKit)
import UIKit

public final class ChimpionHelper {

    /// 单例入口（兼容 QMUIHelper.sharedInstance() 风格）
    public static let shared = ChimpionHelper()

    /// 兼容 QMUIHelper.sharedInstance() 调用
    public static func sharedInstance() -> ChimpionHelper { shared }

    private init() {}

    // MARK: - 设备 / 运行环境

    /// 是否 iPad（包含 iPad 模拟器），与 QMUIHelper.isIPad 一致，使用 userInterfaceIdiom 判断
    public static var isIPad: Bool {
        UIDevice.current.userInterfaceIdiom == .pad
    }

    /// 是否 iOS 模拟器（对应 TARGET_OS_SIMULATOR）
    public static var isSimulator: Bool {
        #if targetEnvironment(simulator)
        return true
        #else
        return false
        #endif
    }

    /// 是否运行在 Mac 上（iOS App on Mac 或 Mac Catalyst）
    public static var isMac: Bool {
        if #available(iOS 14.0, *) {
            return ProcessInfo.processInfo.isiOSAppOnMac || ProcessInfo.processInfo.isMacCatalystApp
        }
        return ProcessInfo.processInfo.isMacCatalystApp
    }

    // MARK: - 实例访问兼容（支持 ChimpionHelper.shared.isIPad 等写法）

    public var isIPad: Bool { Self.isIPad }
    public var isSimulator: Bool { Self.isSimulator }
    public var isMac: Bool { Self.isMac }
}
#endif
