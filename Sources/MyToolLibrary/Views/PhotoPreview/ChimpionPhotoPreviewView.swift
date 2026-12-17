//
//  ChimpionPhotoPreviewView.swift
//  igather
//
//  自定义图片预览组件 - 横向分页视图
//  纯 UIKit 实现（UICollectionView + 分页布局），cell 复用 ChimpionZoomImageView。
//

import Foundation
import UIKit

public protocol ChimpionPhotoPreviewViewDelegate: AnyObject {
    /// 图片总数
    func numberOfPhotos(in previewView: ChimpionPhotoPreviewView) -> Int
    /// 渲染指定下标的图片
    func photoPreviewView(_ previewView: ChimpionPhotoPreviewView, render zoomImageView: ChimpionZoomImageView, at index: Int)
    /// 滚动到某张（左右滑动停止时触发）
    func photoPreviewView(_ previewView: ChimpionPhotoPreviewView, didScrollTo index: Int)
}

extension ChimpionPhotoPreviewViewDelegate {
    public func photoPreviewView(_ previewView: ChimpionPhotoPreviewView, didScrollTo index: Int) {}
}

public final class ChimpionPhotoPreviewView: UIView {

    public weak var delegate: ChimpionPhotoPreviewViewDelegate?

    /// 当前图片下标
    public private(set) var currentImageIndex: Int = 0

    /// present 前 setCurrentImageIndex 时 collectionView 尚无数据，scrollToItem 会失效；
    /// reloadData 后置位，待布局完成（layoutSubviews）再补一次定位
    private var needsInitialScroll = false

    private static let cellIdentifier = "ChimpionPhotoPreviewCell"

    private lazy var flowLayout: UICollectionViewFlowLayout = {
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0
        layout.sectionInset = .zero
        return layout
    }()

    private lazy var collectionView: UICollectionView = {
        let view = UICollectionView(frame: .zero, collectionViewLayout: flowLayout)
        view.backgroundColor = .clear
        view.isPagingEnabled = true
        view.showsHorizontalScrollIndicator = false
        view.showsVerticalScrollIndicator = false
        view.dataSource = self
        view.delegate = self
        view.register(ChimpionPhotoPreviewCell.self, forCellWithReuseIdentifier: Self.cellIdentifier)
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setupSubviews()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setupSubviews()
    }

    private func setupSubviews() {
        backgroundColor = .black
        addSubview(collectionView)
        NSLayoutConstraint.activate([
            collectionView.topAnchor.constraint(equalTo: topAnchor),
            collectionView.leftAnchor.constraint(equalTo: leftAnchor),
            collectionView.rightAnchor.constraint(equalTo: rightAnchor),
            collectionView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    public override func layoutSubviews() {
        super.layoutSubviews()
        // collectionView 的 itemSize 依赖自身尺寸，布局变化时更新并避免旧 offset 错位
        let size = bounds.size
        guard size.width > 0, size.height > 0 else { return }
        if flowLayout.itemSize != size {
            flowLayout.itemSize = size
            flowLayout.invalidateLayout()
        }
        // 补做首次定位：collectionView 已有正确 itemSize 后再滚到目标下标
        if needsInitialScroll {
            needsInitialScroll = false
            collectionView.scrollToItem(
                at: IndexPath(item: currentImageIndex, section: 0),
                at: .centeredHorizontally,
                animated: false
            )
        }
    }

    // MARK: - 对外接口

    public func reloadData() {
        collectionView.reloadData()
        // 首次 reload 后若目标下标非 0，标记待定位（present 前的 scrollToItem 因无数据失效）
        needsInitialScroll = currentImageIndex > 0
    }

    public func setCurrentImageIndex(_ index: Int, animated: Bool = false) {
        let count = delegate?.numberOfPhotos(in: self) ?? 0
        guard count > 0 else { return }
        let safeIndex = max(0, min(index, count - 1))
        currentImageIndex = safeIndex
        // collectionView 可能尚未加载/无数据，先记下待定位；有数据时直接滚动
        if collectionView.numberOfItems(inSection: 0) > 0 {
            needsInitialScroll = false
            collectionView.scrollToItem(
                at: IndexPath(item: safeIndex, section: 0),
                at: .centeredHorizontally,
                animated: animated
            )
        } else {
            needsInitialScroll = safeIndex > 0
        }
    }

    /// 获取指定下标的缩放视图（若当前不可见则返回 nil）
    public func zoomImageView(at index: Int) -> ChimpionZoomImageView? {
        guard let cell = collectionView.cellForItem(at: IndexPath(item: index, section: 0)) as? ChimpionPhotoPreviewCell else {
            return nil
        }
        return cell.zoomImageView
    }

    /// 当前可见的缩放视图
    public var currentZoomImageView: ChimpionZoomImageView? {
        zoomImageView(at: currentImageIndex)
    }
}

// MARK: - UICollectionViewDataSource

extension ChimpionPhotoPreviewView: UICollectionViewDataSource {
    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        delegate?.numberOfPhotos(in: self) ?? 0
    }

    public func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(
            withReuseIdentifier: Self.cellIdentifier,
            for: indexPath
        ) as! ChimpionPhotoPreviewCell
        // 复用时先重置缩放，避免上一张的放大状态残留
        cell.zoomImageView.revertZooming()
        delegate?.photoPreviewView(self, render: cell.zoomImageView, at: indexPath.item)
        return cell
    }
}

// MARK: - UICollectionViewDelegateFlowLayout

extension ChimpionPhotoPreviewView: UICollectionViewDelegateFlowLayout {
    public func collectionView(_ collectionView: UICollectionView,
                        layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        bounds.size
    }

    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        updateCurrentIndex(scrollView)
    }

    public func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        updateCurrentIndex(scrollView)
    }

    private func updateCurrentIndex(_ scrollView: UIScrollView) {
        guard scrollView.bounds.width > 0 else { return }
        let index = Int(round(scrollView.contentOffset.x / scrollView.bounds.width))
        let count = delegate?.numberOfPhotos(in: self) ?? 0
        guard index != currentImageIndex, index >= 0, index < count else { return }
        currentImageIndex = index
        delegate?.photoPreviewView(self, didScrollTo: index)
    }
}

// MARK: - Cell

private final class ChimpionPhotoPreviewCell: UICollectionViewCell {

    public let zoomImageView: ChimpionZoomImageView = {
        let view = ChimpionZoomImageView()
        view.translatesAutoresizingMaskIntoConstraints = false
        return view
    }()

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.addSubview(zoomImageView)
        NSLayoutConstraint.activate([
            zoomImageView.topAnchor.constraint(equalTo: contentView.safeAreaLayoutGuide.topAnchor),
            zoomImageView.leftAnchor.constraint(equalTo: contentView.safeAreaLayoutGuide.leftAnchor),
            zoomImageView.rightAnchor.constraint(equalTo: contentView.safeAreaLayoutGuide.rightAnchor),
            zoomImageView.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func prepareForReuse() {
        super.prepareForReuse()
        zoomImageView.revertZooming()
        zoomImageView.setPhoto(nil)
    }
}
