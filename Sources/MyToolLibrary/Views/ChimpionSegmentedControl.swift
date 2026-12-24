//
//  ChimpionSegmentedControl.swift
//  MyToolLibrary
//
//  参照 QMUISegmentedControl 实现的分段控件，纯 UIKit，不依赖 QMUIKit。
//

import UIKit

/// 对标 QMUISegmentedControl：继承 UISegmentedControl，额外维护 segmentItems 并提供快捷样式设置方法。
open class ChimpionSegmentedControl: UISegmentedControl {

    /// 当前所有 segmentItem，可能包含 String、UIImage 或 UIAction（iOS 14+）。
    public private(set) var segmentItems: [Any] = []

    // MARK: - Init

    public override init(items: [Any]?) {
        super.init(items: items)
        segmentItems = items ?? []
    }

    public override init(frame: CGRect) {
        super.init(frame: frame)
    }

    public required init?(coder: NSCoder) {
        super.init(coder: coder)
        var restored: [Any] = []
        for index in 0..<numberOfSegments {
            if let title = titleForSegment(at: index) {
                restored.append(title)
            } else if let image = imageForSegment(at: index) {
                restored.append(image)
            } else if let action = actionForSegment(at: index) {
                restored.append(action)
            }
        }
        segmentItems = restored
    }

    /// 使用标题数组快速构造。
    public convenience init(titles: [String]) {
        self.init(items: titles)
    }

    // MARK: - Segment 维护

    open override func insertSegment(withTitle title: String?, at segment: Int, animated: Bool) {
        super.insertSegment(withTitle: title, at: segment, animated: animated)
        if let title {
            segmentItems.insert(title, at: min(max(segment, 0), segmentItems.count))
        }
    }

    open override func insertSegment(with image: UIImage?, at segment: Int, animated: Bool) {
        super.insertSegment(with: image, at: segment, animated: animated)
        if let image {
            segmentItems.insert(image, at: min(max(segment, 0), segmentItems.count))
        }
    }

    @available(iOS 14.0, *)
    open override func insertSegment(action: UIAction, at segment: Int, animated: Bool) {
        super.insertSegment(action: action, at: segment, animated: animated)
        segmentItems.insert(action, at: min(max(segment, 0), segmentItems.count))
    }

    open override func removeSegment(at segment: Int, animated: Bool) {
        super.removeSegment(at: segment, animated: animated)
        if segmentItems.indices.contains(segment) {
            segmentItems.remove(at: segment)
        }
    }

    open override func removeAllSegments() {
        super.removeAllSegments()
        segmentItems.removeAll()
    }

    open override func setTitle(_ title: String?, forSegmentAt segment: Int) {
        super.setTitle(title, forSegmentAt: segment)
        if let title, segmentItems.indices.contains(segment) {
            segmentItems[segment] = title
        }
    }

    open override func setImage(_ image: UIImage?, forSegmentAt segment: Int) {
        super.setImage(image, forSegmentAt: segment)
        if let image, segmentItems.indices.contains(segment) {
            segmentItems[segment] = image
        }
    }

    @available(iOS 14.0, *)
    open override func setAction(_ action: UIAction, forSegmentAt segment: Int) {
        super.setAction(action, forSegmentAt: segment)
        if segmentItems.indices.contains(segment) {
            segmentItems[segment] = action
        }
    }

    // MARK: - 样式

    /// 参照 QMUISegmentedControl.updateSegmentedUIWithTintColor:selectedTextColor:fontSize:
    public func updateSegmentedUI(tintColor: UIColor?, selectedTextColor: UIColor?, font: UIFont) {
        self.tintColor = tintColor
        setTitleTextAttributes(textColor: tintColor, selectedTextColor: selectedTextColor, font: font)
    }

    /// 参照 QMUISegmentedControl.setBackgroundWithNormalImage:...
    public func setBackground(normalImage: UIImage,
                              selectedImage: UIImage,
                              dividerImage00: UIImage,
                              dividerImage01: UIImage,
                              dividerImage10: UIImage,
                              textColor: UIColor,
                              selectedTextColor: UIColor,
                              font: UIFont) {
        setTitleTextAttributes(textColor: textColor, selectedTextColor: selectedTextColor, font: font)

        let capInsets = UIEdgeInsets(top: 12, left: 20, bottom: 12, right: 20)
        setBackgroundImage(normalImage.resizableImage(withCapInsets: capInsets), for: .normal, barMetrics: .default)
        setBackgroundImage(selectedImage.resizableImage(withCapInsets: capInsets), for: .selected, barMetrics: .default)

        let dividerWidth = dividerImage00.size.width
        let dividerCapInsets = UIEdgeInsets(top: 12, left: dividerWidth / 2, bottom: 12, right: dividerWidth / 2)
        setDividerImage(dividerImage00.resizableImage(withCapInsets: dividerCapInsets),
                        forLeftSegmentState: .normal, rightSegmentState: .normal, barMetrics: .default)
        setDividerImage(dividerImage10.resizableImage(withCapInsets: dividerCapInsets),
                        forLeftSegmentState: .selected, rightSegmentState: .normal, barMetrics: .default)
        setDividerImage(dividerImage01.resizableImage(withCapInsets: dividerCapInsets),
                        forLeftSegmentState: .normal, rightSegmentState: .selected, barMetrics: .default)

        let offset = (12 - dividerWidth) / 2
        setContentPositionAdjustment(UIOffset(horizontal: -offset, vertical: 0), forSegmentType: .left, barMetrics: .default)
        setContentPositionAdjustment(UIOffset(horizontal: offset, vertical: 0), forSegmentType: .right, barMetrics: .default)
    }

    private func setTitleTextAttributes(textColor: UIColor?,
                                        selectedTextColor: UIColor?,
                                        font: UIFont) {
        var normal: [NSAttributedString.Key: Any] = [.font: font]
        if let textColor { normal[.foregroundColor] = textColor }
        setTitleTextAttributes(normal, for: .normal)

        var selected: [NSAttributedString.Key: Any] = [.font: font]
        if let selectedTextColor { selected[.foregroundColor] = selectedTextColor }
        setTitleTextAttributes(selected, for: .selected)
    }
}
