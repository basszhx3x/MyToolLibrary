//
//  ChimpionPhotoPreviewViewController.swift
//  igather
//
//  自定义图片预览组件 - 控制器（纯 UIKit）
//  功能对齐 QMUIImagePreviewViewController：
//  1. 支持本地图与网络图（ChimpionPhoto）
//  2. 横向分页、双击缩放、捏合缩放
//  3. fade / zoom 两种 present & dismiss 转场（zoom 从来源图位置放大/缩回）
//  4. 单击图片外空白处关闭、拖拽下滑关闭、右上角关闭按钮（单击图片本身不关闭）
//  5. 顶部标题栏，随页切换标题
//  6. present 时隐藏状态栏，隐藏 home indicator
//

import Foundation
import UIKit

public final class ChimpionPhotoPreviewViewController: UIViewController {

    // MARK: - 配置

    /// 要预览的图片数组（本地图 / 网络图）
    public var photos: [ChimpionPhoto] = [] {
        didSet {
            if isViewLoaded { previewView.reloadData() }
        }
    }

    /// 标题（顶部中央）
    public var currentTitle: String = "" {
        didSet { titleLabel.text = currentTitle }
    }

    /// 切换页时动态更新标题；返回 nil 时保留 currentTitle
    public var titleForIndex: ((Int) -> String)?

    /// present 动画样式（设置时同步 dismissingStyle，与 QMUI 一致）
    public var presentingStyle: ChimpionPhotoPreviewStyle = .fade {
        didSet { dismissingStyle = presentingStyle }
    }

    /// dismiss 动画样式，默认与 presentingStyle 相同；如需不同请在设置 presentingStyle 之后再设置
    public var dismissingStyle: ChimpionPhotoPreviewStyle = .fade

    /// zoom 动画的来源 rect provider（返回 previewView 坐标系里的 rect）
    public var sourceImageRectProvider: (() -> CGRect)?

    /// zoom 动画的来源视图 provider（返回 nil 则降级为 fade）
    public var sourceImageViewProvider: (() -> UIView?)?

    /// 来源图圆角（zoom 动画使用）
    public var sourceImageCornerRadius: CGFloat = 0

    /// 是否支持手势拖拽退出预览，默认 true
    public var dismissingGestureEnabled = true

    /// 单击图片外空白处是否关闭预览，默认 true（单击图片本身始终不关闭）
    public var dismissOnTapOutsideImage = true

    // MARK: - 子视图

    public lazy var previewView: ChimpionPhotoPreviewView = {
        let view = ChimpionPhotoPreviewView()
        view.delegate = self
        return view
    }()

    private lazy var topView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        return view
    }()
    
    private lazy var topBackView: UIView = {
        let view = UIView()
        view.backgroundColor = .white
        return view
    }()

    private lazy var titleLabel: UILabel = {
        let label = UILabel()
        label.textAlignment = .center
        label.font = .systemFont(ofSize: 16)
        label.textColor = .black
        return label
    }()

    private lazy var closeButton: UIButton = {
        let button = UIButton(type: .custom)
        if #available(iOS 13.0, *) {
            let image = UIImage(systemName: "xmark")?
                .withTintColor(.black, renderingMode: .alwaysOriginal)
            button.setImage(image, for: .normal)
        } else {
            button.setTitle("✕", for: .normal)
            button.setTitleColor(.black, for: .normal)
        }
        button.addTarget(self, action: #selector(closeButtonTapped), for: .touchUpInside)
        return button
    }()

    // MARK: - 内部状态

    private var statusBarHidden = false
    private var panBeganPoint: CGPoint = .zero
    private var panImageView: ChimpionZoomImageView?

    // MARK: - 生命周期

    public override func viewDidLoad() {
        super.viewDidLoad()

        view.backgroundColor = .white
        // 全屏呈现：覆盖整个屏幕（含底部安全区），不使用系统卡片式弹窗
        modalPresentationStyle = .fullScreen
        modalPresentationCapturesStatusBarAppearance = true
        transitioningDelegate = self

        view.addSubview(previewView)
        view.addSubview(topBackView)
        view.addSubview(topView)
        topView.addSubview(titleLabel)
        topView.addSubview(closeButton)

        previewView.translatesAutoresizingMaskIntoConstraints = false
        topBackView.translatesAutoresizingMaskIntoConstraints = false
        topView.translatesAutoresizingMaskIntoConstraints = false
        titleLabel.translatesAutoresizingMaskIntoConstraints = false
        closeButton.translatesAutoresizingMaskIntoConstraints = false

        NSLayoutConstraint.activate([
            previewView.topAnchor.constraint(equalTo: topView.bottomAnchor),
            previewView.leftAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leftAnchor),
            previewView.rightAnchor.constraint(equalTo: view.safeAreaLayoutGuide.rightAnchor),
            previewView.bottomAnchor.constraint(equalTo: view.bottomAnchor),

            topBackView.topAnchor.constraint(equalTo: view.topAnchor),
            topBackView.leftAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leftAnchor),
            topBackView.rightAnchor.constraint(equalTo: view.safeAreaLayoutGuide.rightAnchor),
            topBackView.bottomAnchor.constraint(equalTo: topView.bottomAnchor),
            
            topView.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
            topView.leftAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leftAnchor),
            topView.rightAnchor.constraint(equalTo: view.safeAreaLayoutGuide.rightAnchor),
            topView.heightAnchor.constraint(equalToConstant: 44),

            titleLabel.centerXAnchor.constraint(equalTo: topView.centerXAnchor),
            titleLabel.bottomAnchor.constraint(equalTo: topView.bottomAnchor, constant: -7),
            titleLabel.heightAnchor.constraint(equalToConstant: 30),

            closeButton.rightAnchor.constraint(equalTo: topView.rightAnchor, constant: -16),
            closeButton.bottomAnchor.constraint(equalTo: topView.bottomAnchor, constant: -10),
            closeButton.widthAnchor.constraint(equalToConstant: 30),
            closeButton.heightAnchor.constraint(equalToConstant: 30)
        ])

        titleLabel.text = currentTitle
    }

    public override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // 复位上一次拖拽关闭可能残留的半透明背景
        view.backgroundColor = .white
        // 先 reload + 强制布局，保证 zoom 转场开始时 cell 已经渲染、尺寸正确
        previewView.reloadData()
        view.setNeedsLayout()
        view.layoutIfNeeded()
    }

    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        if isBeingPresented {
            statusBarHidden = true
            setNeedsStatusBarAppearanceUpdate()
        }
    }

    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        statusBarHidden = false
        setNeedsStatusBarAppearanceUpdate()
    }

    public override var prefersStatusBarHidden: Bool { statusBarHidden }
    public override var prefersHomeIndicatorAutoHidden: Bool { true }

    // MARK: - 交互

    @objc private func closeButtonTapped() {
        dismiss(animated: true)
    }

    /// 跳到指定下标（present 之前调用）
    public func setCurrentIndex(_ index: Int, animated: Bool = false) {
        previewView.setCurrentImageIndex(index, animated: animated)
    }
}

// MARK: - ChimpionPhotoPreviewViewDelegate

extension ChimpionPhotoPreviewViewController: ChimpionPhotoPreviewViewDelegate {

    public func numberOfPhotos(in previewView: ChimpionPhotoPreviewView) -> Int {
        photos.count
    }

    public func photoPreviewView(_ previewView: ChimpionPhotoPreviewView,
                          render zoomImageView: ChimpionZoomImageView,
                          at index: Int) {
        guard photos.indices.contains(index) else { return }
        zoomImageView.delegate = self
        zoomImageView.setPhoto(photos[index])
    }

    public func photoPreviewView(_ previewView: ChimpionPhotoPreviewView, didScrollTo index: Int) {
        if let title = titleForIndex?(index) {
            currentTitle = title
        }
    }
}

// MARK: - ChimpionZoomImageViewDelegate

extension ChimpionPhotoPreviewViewController: ChimpionZoomImageViewDelegate {

    public func zoomImageViewDidSingleTap(_ zoomImageView: ChimpionZoomImageView, isOnImage: Bool) {
        // 点在图片上不关闭；点在图片外空白处才关闭
        guard dismissOnTapOutsideImage, !isOnImage else { return }
        dismiss(animated: true)
    }

    public func zoomImageView(_ zoomImageView: ChimpionZoomImageView, didPan gesture: UIPanGestureRecognizer) {
        guard dismissingGestureEnabled, presentingViewController != nil else { return }

        switch gesture.state {
        case .began:
            panBeganPoint = gesture.location(in: view)
            panImageView = zoomImageView

        case .changed:
            let location = gesture.location(in: view)
            var horizontalDistance = location.x - panBeganPoint.x
            var verticalDistance = location.y - panBeganPoint.y
            var ratio: CGFloat = 1

            if verticalDistance > 0 {
                // 下拉：图片缩小，背景变透明，露出背后的界面
                ratio = 1 - verticalDistance / view.bounds.height / 2
                horizontalDistance *= ratio
            } else if verticalDistance < 0 {
                // 上拉：图片不缩小，越往上越拉不动
                let a = panBeganPoint.y + 100
                let b = 1 - pow((a - abs(verticalDistance)) / a, 2)
                let imageHeight = zoomImageView.displayContentView.bounds.height
                let c = (view.bounds.height - imageHeight) / 2
                verticalDistance = -c * b
                horizontalDistance *= ratio
            }

            var transform = CGAffineTransform(translationX: horizontalDistance, y: verticalDistance)
            transform = transform.scaledBy(x: ratio, y: ratio)
            zoomImageView.transform = transform
            view.backgroundColor = UIColor.black.withAlphaComponent(
                max(1 - max(verticalDistance, 0) / view.bounds.height * 1.8, 0)
            )

        case .ended, .cancelled:
            let location = gesture.location(in: view)
            let verticalDistance = location.y - panBeganPoint.y
            let target = panImageView ?? zoomImageView

            if gesture.state == .ended && verticalDistance > view.bounds.height / 6 {
                // 下拉超过阈值，dismiss 时让转场动画从当前拖拽位置继续回到来源图
                dismiss(animated: true)
            } else {
                UIView.animate(withDuration: 0.2, delay: 0, options: .curveEaseInOut, animations: {
                    target.transform = .identity
                    self.view.backgroundColor = .white
                })
            }
            panImageView = nil

        @unknown default:
            break
        }
    }
}

// MARK: - ChimpionPhotoPreviewAnimatable

extension ChimpionPhotoPreviewViewController: ChimpionPhotoPreviewAnimatable {

    public var animationReferenceView: UIView { view }

    public var sourceCornerRadius: CGFloat { sourceImageCornerRadius }

    public var backgroundOverlayColor: UIColor { .black }

    // transform 作用于缩放视图本身，与拖拽手势保持一致
    public var currentDisplayView: UIView? {
        previewView.currentZoomImageView
    }

    // 图片实际显示区域（previewView 坐标系），用于计算缩放比例
    public var currentImageRectInPreview: CGRect? {
        guard let zoomImageView = previewView.currentZoomImageView else { return nil }
        let rectInZoom = zoomImageView.contentRectInSelf()
        return zoomImageView.convert(rectInZoom, to: previewView)
    }

    public var sourceImageRect: CGRect? {
        if let rect = sourceImageRectProvider?() { return rect }
        guard let sourceView = sourceImageViewProvider?() else { return nil }
        return previewView.convert(sourceView.bounds, from: sourceView)
    }
}

// MARK: - UIViewControllerTransitioningDelegate

extension ChimpionPhotoPreviewViewController: UIViewControllerTransitioningDelegate {

    public func animationController(forPresented presented: UIViewController,
                             presenting: UIViewController,
                             source: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        ChimpionPhotoPreviewAnimator(direction: .present, style: presentingStyle, animatable: self)
    }

    public func animationController(forDismissed dismissed: UIViewController) -> UIViewControllerAnimatedTransitioning? {
        ChimpionPhotoPreviewAnimator(direction: .dismiss, style: dismissingStyle, animatable: self)
    }
}
