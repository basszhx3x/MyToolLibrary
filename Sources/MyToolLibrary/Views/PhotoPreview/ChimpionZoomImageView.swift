//
//  ChimpionZoomImageView.swift
//  igather
//
//  自定义图片预览组件 - 可缩放图片视图
//  纯 UIKit 实现（UIScrollView），支持：aspectFit 显示、双击缩放、捏合缩放、
//  单击回调、拖拽回调（用于下滑关闭）、loading 占位、缩放重置。
//

import Foundation
import UIKit
import Kingfisher

public protocol ChimpionZoomImageViewDelegate: AnyObject {
    /// 单击图片视图；isOnImage 表示点击是否落在图片实际显示区域内（否＝点在空白区）
    func zoomImageViewDidSingleTap(_ zoomImageView: ChimpionZoomImageView, isOnImage: Bool)
    /// 拖拽手势状态变化（通常用于交互式下滑关闭）
    func zoomImageView(_ zoomImageView: ChimpionZoomImageView, didPan gesture: UIPanGestureRecognizer)
}

extension ChimpionZoomImageViewDelegate {
    public func zoomImageViewDidSingleTap(_ zoomImageView: ChimpionZoomImageView, isOnImage: Bool) {}
    public func zoomImageView(_ zoomImageView: ChimpionZoomImageView, didPan gesture: UIPanGestureRecognizer) {}
}

public final class ChimpionZoomImageView: UIView {

    public weak var delegate: ChimpionZoomImageViewDelegate?

    /// 最大缩放倍数
    public var maximumZoomScale: CGFloat = 4 {
        didSet { scrollView.maximumZoomScale = maximumZoomScale }
    }

    /// 图片占位的 loading 颜色
    public var loadingColor: UIColor = .white {
        didSet { activityIndicator.color = loadingColor }
    }

    /// 当前图片
    public private(set) var photo: ChimpionPhoto?

    // MARK: - 子视图

    private lazy var scrollView: UIScrollView = {
        let view = UIScrollView()
        view.delegate = self
        view.minimumZoomScale = 1
        view.maximumZoomScale = maximumZoomScale
        view.showsHorizontalScrollIndicator = false
        view.showsVerticalScrollIndicator = false
        view.backgroundColor = .clear
        view.clipsToBounds = true
        return view
    }()

    /// 承载图片的容器（缩放/转场动画都作用于它）
    private lazy var contentView: UIView = {
        let view = UIView()
        view.backgroundColor = .clear
        return view
    }()

    private lazy var imageView: UIImageView = {
        let view = UIImageView()
        view.contentMode = .scaleAspectFit
        view.clipsToBounds = true
        return view
    }()

    private lazy var activityIndicator: UIActivityIndicatorView = {
        let view = UIActivityIndicatorView(style: .medium)
        view.hidesWhenStopped = true
        view.color = loadingColor
        return view
    }()

    /// 上一次布局的宽度，用于检测横竖屏/分屏变化（变化时重新适配并重置缩放）
    private var lastLayoutWidth: CGFloat = 0

    // MARK: - 初始化

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupSubviews()
        setupGestures()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupSubviews()
        setupGestures()
    }

    private func setupSubviews() {
        backgroundColor = .clear
        addSubview(scrollView)
        scrollView.addSubview(contentView)
        contentView.addSubview(imageView)
        addSubview(activityIndicator)

        scrollView.translatesAutoresizingMaskIntoConstraints = false
        activityIndicator.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scrollView.topAnchor.constraint(equalTo: topAnchor),
            scrollView.leftAnchor.constraint(equalTo: leftAnchor, constant: 16),
            scrollView.rightAnchor.constraint(equalTo: rightAnchor, constant: -16),
            scrollView.bottomAnchor.constraint(equalTo: bottomAnchor),
            activityIndicator.centerXAnchor.constraint(equalTo: centerXAnchor),
            activityIndicator.centerYAnchor.constraint(equalTo: centerYAnchor)
        ])
    }

    private func setupGestures() {
        let singleTap = UITapGestureRecognizer(target: self, action: #selector(handleSingleTap(_:)))
        singleTap.delegate = self
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        singleTap.require(toFail: doubleTap)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.delegate = self

        scrollView.addGestureRecognizer(singleTap)
        scrollView.addGestureRecognizer(doubleTap)
        addGestureRecognizer(pan)
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        let width = bounds.width
        guard width > 0 else { return }
        if abs(width - lastLayoutWidth) > 0.5 {
            lastLayoutWidth = width
            layoutImageView(resetZoom: true)
        }
    }

    // MARK: - 对外接口

    /// 显示一张图片（本地直接显示，网络图用 Kingfisher 加载）
    public func setPhoto(_ photo: ChimpionPhoto?, placeholder: UIImage? = nil) {
        self.photo = photo
        guard let photo = photo else {
            imageView.image = nil
            activityIndicator.stopAnimating()
            return
        }

        if let image = photo.image {
            activityIndicator.stopAnimating()
            apply(image: image)
        } else if let url = photo.url {
            imageView.image = placeholder
            activityIndicator.startAnimating()
            KingfisherManager.shared.retrieveImage(with: url) { [weak self] result in
                guard let self = self else { return }
                self.activityIndicator.stopAnimating()
                if case .success(let value) = result {
                    // 只响应当前仍在展示的图，避免复用时旧请求覆盖新图
                    guard self.photo?.url == url else { return }
                    self.apply(image: value.image)
                }
            }
        }
    }

    /// 重置缩放状态（回到适合屏幕）
    public func revertZooming(animated: Bool = false) {
        scrollView.setZoomScale(1, animated: animated)
        contentView.transform = .identity
        // 拖拽下滑关闭 / zoom 转场会把变换施加在视图自身，这里一并复位，
        // 否则关闭后 transform 残留，下次打开图片仍停在拖动后的位置
        transform = .identity
    }

    /// 当前图片视图在整个 self 坐标系里的实际显示 rect（含缩放），供转场动画使用
    public func contentRectInSelf() -> CGRect {
        contentView.convert(contentView.bounds, to: self)
    }

    /// 承载图片的容器视图（供转场动画做 transform / 圆角 mask）
    public var displayContentView: UIView { contentView }

    /// 当前显示的图片（可能尚未加载完成则为 nil）
    public var displayedImage: UIImage? { imageView.image }

    // MARK: - 布局

    private func apply(image: UIImage) {
        imageView.image = image
        layoutImageView(resetZoom: true)
    }

    private func layoutImageView(resetZoom: Bool) {
        guard let image = imageView.image else { return }
        let bounds = scrollView.bounds
        guard bounds.width > 0, bounds.height > 0, image.size.width > 0, image.size.height > 0 else { return }

        let widthRatio = bounds.width / image.size.width
        let heightRatio = bounds.height / image.size.height
        let ratio = min(widthRatio, heightRatio)
        let fitSize = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)

        contentView.bounds = CGRect(origin: .zero, size: fitSize)
        contentView.center = CGPoint(x: bounds.width / 2, y: bounds.height / 2)
        imageView.frame = contentView.bounds
        scrollView.contentSize = bounds.size

        if resetZoom {
            scrollView.zoomScale = 1
            scrollView.setContentOffset(.zero, animated: false)
        }
        centerContentView()
    }

    /// 缩放后保持图片居中
    private func centerContentView() {
        let offsetX = max((scrollView.bounds.width - scrollView.contentSize.width) * 0.5, 0)
        let offsetY = max((scrollView.bounds.height - scrollView.contentSize.height) * 0.5, 0)
        contentView.center = CGPoint(
            x: scrollView.contentSize.width * 0.5 + offsetX,
            y: scrollView.contentSize.height * 0.5 + offsetY
        )
    }

    // MARK: - 手势

    @objc private func handleSingleTap(_ gesture: UITapGestureRecognizer) {
        let location = gesture.location(in: self)
        let isOnImage = contentRectInSelf().contains(location)
        delegate?.zoomImageViewDidSingleTap(self, isOnImage: isOnImage)
    }

    @objc private func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
        if scrollView.zoomScale > 1.01 {
            scrollView.setZoomScale(1, animated: true)
        } else {
            let pointInContent = contentView.convert(gesture.location(in: scrollView), from: scrollView)
            let scale = min(maximumZoomScale, 2.5)
            let zoomRect = CGRect(
                x: pointInContent.x - scrollView.bounds.width / (2 * scale),
                y: pointInContent.y - scrollView.bounds.height / (2 * scale),
                width: scrollView.bounds.width / scale,
                height: scrollView.bounds.height / scale
            )
            scrollView.zoom(to: zoomRect, animated: true)
        }
    }

    @objc private func handlePan(_ gesture: UIPanGestureRecognizer) {
        // 仅在未放大时把拖拽交给外部做下滑关闭；放大状态下交给 scrollView 平移
        guard scrollView.zoomScale <= 1.01 else { return }
        delegate?.zoomImageView(self, didPan: gesture)
    }
}

// MARK: - UIScrollViewDelegate

extension ChimpionZoomImageView: UIScrollViewDelegate {
    public func viewForZooming(in scrollView: UIScrollView) -> UIView? { contentView }

    public func scrollViewDidZoom(_ scrollView: UIScrollView) { centerContentView() }
}

// MARK: - UIGestureRecognizerDelegate

extension ChimpionZoomImageView: UIGestureRecognizerDelegate {
    public func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldRecognizeSimultaneouslyWith otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // 允许自定义 pan 与 scrollView 自带 pan 共存（scale=1 时 scrollView 不滚动，无副作用）
        true
    }

    public override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer is UITapGestureRecognizer { return true }
        // pan 只在竖直方向位移更大时启动，避免干扰横向翻页
        if let pan = gestureRecognizer as? UIPanGestureRecognizer {
            let translation = pan.translation(in: self)
            return abs(translation.y) > abs(translation.x)
        }
        return true
    }
}
