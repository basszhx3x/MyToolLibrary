//
//  ChimpionPhotoPreviewTransition.swift
//  igather
//
//  自定义图片预览组件 - 转场动画
//  纯 UIKit 实现：fade（渐现渐隐）/ zoom（从来源图位置缩放进出）两种转场，
//  以及支持拖拽下滑关闭的交互式控制器。
//

import Foundation
import UIKit

/// 转场样式
public enum ChimpionPhotoPreviewStyle {
    case fade
    case zoom
}

/// 转场动画所需信息的来源（由预览控制器实现）
public protocol ChimpionPhotoPreviewAnimatable: AnyObject {
    /// 预览控制器根视图（用于坐标系转换）
    var animationReferenceView: UIView { get }
    /// 预览界面背景色（黑色）
    var backgroundOverlayColor: UIColor { get }
    /// 当前正在显示的图片容器视图（zoom 动画作用于它）
    var currentDisplayView: UIView? { get }
    /// 当前图片在 previewView 坐标系里的实际显示 rect（用于计算缩放比例）
    var currentImageRectInPreview: CGRect? { get }
    /// 来源图在 previewView 坐标系里的 rect（zoom 动画起点/终点）
    var sourceImageRect: CGRect? { get }
    /// 来源图圆角
    var sourceCornerRadius: CGFloat { get }
}

// MARK: - 转场动画

public final class ChimpionPhotoPreviewAnimator: NSObject, UIViewControllerAnimatedTransitioning {

    enum Direction {
        case present
        case dismiss
    }

    private let direction: Direction
    private let style: ChimpionPhotoPreviewStyle
    private weak var animatable: ChimpionPhotoPreviewAnimatable?

    private let duration: TimeInterval = 0.3

    init(direction: Direction, style: ChimpionPhotoPreviewStyle, animatable: ChimpionPhotoPreviewAnimatable) {
        self.direction = direction
        self.style = style
        self.animatable = animatable
    }

    public func transitionDuration(using transitionContext: UIViewControllerContextTransitioning?) -> TimeInterval {
        duration
    }

    public func animateTransition(using transitionContext: UIViewControllerContextTransitioning) {
        guard let animatable = animatable else {
            transitionContext.completeTransition(false)
            return
        }

        let containerView = transitionContext.containerView
        let fromView = transitionContext.view(forKey: .from)
        let toView = transitionContext.view(forKey: .to)

        // 强制布局一次，避免 present 时目标还没走到 viewDidLayoutSubviews 导致尺寸错误
        fromView?.setNeedsLayout()
        fromView?.layoutIfNeeded()
        toView?.setNeedsLayout()
        toView?.layoutIfNeeded()

        let isPresenting = direction == .present

        if isPresenting {
            guard let toView = toView else {
                transitionContext.completeTransition(false)
                return
            }
            toView.frame = containerView.bounds
            containerView.addSubview(toView)
        } else {
            if let fromView = fromView, let toView = toView {
                containerView.insertSubview(toView, belowSubview: fromView)
            }
        }

        // zoom 需要有效的来源 rect 和当前图片视图，否则降级为 fade（来源 view 未布局时 bounds 为 zero）
        let sourceRect = animatable.sourceImageRect
        let canZoom = style == .zoom
            && (sourceRect?.width ?? 0) > 0
            && (sourceRect?.height ?? 0) > 0
            && animatable.currentDisplayView != nil
            && (animatable.currentDisplayView?.bounds.width ?? 0) > 0

        if canZoom {
            animateZoom(using: transitionContext, animatable: animatable, containerView: containerView,
                        fromView: fromView, toView: toView, isPresenting: isPresenting)
        } else {
            animateFade(using: transitionContext, containerView: containerView,
                        fromView: fromView, toView: toView, isPresenting: isPresenting,
                        animatable: animatable)
        }
    }

    // MARK: fade

    private func animateFade(using context: UIViewControllerContextTransitioning,
                             containerView: UIView,
                             fromView: UIView?,
                             toView: UIView?,
                             isPresenting: Bool,
                             animatable: ChimpionPhotoPreviewAnimatable) {
        if isPresenting {
            toView?.alpha = 0
        }
        UIView.animate(withDuration: duration, delay: 0, options: .curveEaseInOut, animations: {
            if isPresenting {
                toView?.alpha = 1
            } else {
                fromView?.alpha = 0
            }
        }) { _ in
            fromView?.alpha = 1
            toView?.alpha = 1
            // dismiss 后复位拖拽残留在图片视图上的 transform，避免下次打开定位错误
            if !isPresenting {
                animatable.currentDisplayView?.transform = .identity
            }
            context.completeTransition(!context.transitionWasCancelled)
        }
    }

    // MARK: zoom

    private func animateZoom(using context: UIViewControllerContextTransitioning,
                             animatable: ChimpionPhotoPreviewAnimatable,
                             containerView: UIView,
                             fromView: UIView?,
                             toView: UIView?,
                             isPresenting: Bool) {
        guard let displayView = animatable.currentDisplayView,
              let sourceRectInPreview = animatable.sourceImageRect else {
            context.completeTransition(false)
            return
        }

        let sourceRect = animatable.animationReferenceView.convert(sourceRectInPreview, to: containerView)
        // 缩放比例基于图片实际显示区域，而不是整个铺满的缩放视图
        let displayFrame: CGRect
        if let imageRect = animatable.currentImageRectInPreview {
            displayFrame = animatable.animationReferenceView.convert(imageRect, to: containerView)
        } else {
            displayFrame = displayView.convert(displayView.bounds, to: containerView)
        }
        guard displayFrame.width > 0, displayFrame.height > 0,
              sourceRect.width > 0, sourceRect.height > 0 else {
            context.completeTransition(false)
            return
        }

        // 缩放比例：取较大者，确保缩放到来源图时能完整覆盖（与 QMUI 一致）
        let horizontalRatio = sourceRect.width / displayFrame.width
        let verticalRatio = sourceRect.height / displayFrame.height
        let finalRatio = max(horizontalRatio, verticalRatio)

        // transform 作用于铺满屏幕的 zoomImageView，缩放基准是屏幕中心（= containerView 中心）。
        // 图片中心相对屏幕中心的偏移会在缩放后被放大 ratio 倍，需按 QMUI 公式换算后再平移到来源图中心。
        let containerCenter = CGPoint(x: containerView.bounds.midX, y: containerView.bounds.midY)
        let displayCenter = CGPoint(x: displayFrame.midX, y: displayFrame.midY)
        let scaledCenter = CGPoint(
            x: containerCenter.x + (displayCenter.x - containerCenter.x) * finalRatio,
            y: containerCenter.y + (displayCenter.y - containerCenter.y) * finalRatio
        )
        let translation = CGPoint(
            x: sourceRect.midX - scaledCenter.x,
            y: sourceRect.midY - scaledCenter.y
        )
        let sourceTransform = CGAffineTransform(scaleX: finalRatio, y: finalRatio)
            .concatenating(CGAffineTransform(translationX: translation.x, y: translation.y))

        let previewView = animatable.animationReferenceView
        // 来源圆角换算到缩放前坐标系
        let cornerRadius = min(max(animatable.sourceCornerRadius, 0), 40) / max(finalRatio, 0.001)

        // 初始状态
        if isPresenting {
            displayView.transform = sourceTransform
            displayView.layer.cornerRadius = cornerRadius
            displayView.layer.masksToBounds = true
            previewView.backgroundColor = .clear
        } else {
            // dismiss：保留图片当前 transform（可能正被拖拽），从当前位置平滑缩回来源图
            displayView.layer.cornerRadius = 0
            previewView.backgroundColor = animatable.backgroundOverlayColor
        }

        UIView.animate(withDuration: duration, delay: 0, options: .curveEaseInOut, animations: {
            if isPresenting {
                displayView.transform = .identity
                displayView.layer.cornerRadius = 0
                previewView.backgroundColor = animatable.backgroundOverlayColor
            } else {
                displayView.transform = sourceTransform
                displayView.layer.cornerRadius = cornerRadius
                previewView.backgroundColor = .clear
            }
        }) { _ in
            // 清理：无论 present/dismiss，最终都回到稳定状态
            displayView.transform = .identity
            displayView.layer.cornerRadius = 0
            displayView.layer.masksToBounds = true
            previewView.backgroundColor = animatable.backgroundOverlayColor
            fromView?.alpha = 1
            toView?.alpha = 1
            context.completeTransition(!context.transitionWasCancelled)
        }
    }
}

// MARK: - 交互式控制器（拖拽下滑关闭）

public final class ChimpionPhotoPreviewInteractionController: UIPercentDrivenInteractiveTransition {

    public private(set) var isInteracting = false
    private var startPoint: CGPoint = .zero

    public func beginInteractive(from point: CGPoint) {
        isInteracting = true
        startPoint = point
    }

    /// 根据拖拽位移更新进度（视图高度的一半作为完成阈值距离）
    public func updateInteractive(with translation: CGPoint, in view: UIView) {
        let threshold = max(view.bounds.height / 2, 1)
        let progress = min(max(translation.y / threshold, 0), 1)
        update(progress)
    }

    public func finishInteractive() {
        isInteracting = false
        finish()
    }

    public func cancelInteractive() {
        isInteracting = false
        cancel()
    }
}
