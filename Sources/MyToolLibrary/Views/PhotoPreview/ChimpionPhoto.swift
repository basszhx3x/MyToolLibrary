//
//  ChimpionPhoto.swift
//  igather
//
//  自定义图片预览组件 - 数据源模型
//  统一描述「本地 UIImage」与「网络 URL」两种图片来源。
//

import Foundation
import UIKit
import Kingfisher

/// 一张可预览的图片：本地图或网络图二选一
public struct ChimpionPhoto {

    /// 本地图片（优先使用）
    public var image: UIImage?
    /// 网络图片地址（image 为 nil 时用 Kingfisher 加载）
    public var url: URL?

    public init(image: UIImage) {
        self.image = image
        self.url = nil
    }

    public init(url: URL) {
        self.image = nil
        self.url = url
    }

    public init(urlString: String) {
        self.image = nil
        self.url = URL(string: urlString)
    }

    /// 是否已有可直接显示的本地图
    public var hasLocalImage: Bool { image != nil }
}

extension ChimpionPhoto {

    /// 由本地图数组构造
    public static func local(_ images: [UIImage]) -> [ChimpionPhoto] {
        images.map { ChimpionPhoto(image: $0) }
    }

    /// 由网络地址数组构造
    public static func remote(_ urlStrings: [String]) -> [ChimpionPhoto] {
        urlStrings.compactMap { URL(string: $0) }.map { ChimpionPhoto(url: $0) }
    }
}
