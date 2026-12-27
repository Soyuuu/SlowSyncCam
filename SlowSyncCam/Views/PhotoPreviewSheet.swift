import Photos
import SwiftUI
import UIKit

final class PhotoLibraryBrowser: ObservableObject {
    @Published var authorizationStatus: PHAuthorizationStatus = .notDetermined
    @Published var assets: [PHAsset] = []
    @Published var isLoading = false

    private let imageManager = PHCachingImageManager()

    func loadLibrary() {
        let current = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        if current == .authorized || current == .limited {
            authorizationStatus = current
            fetchAssets()
        } else if current == .notDetermined {
            PHPhotoLibrary.requestAuthorization(for: .readWrite) { [weak self] status in
                DispatchQueue.main.async {
                    self?.authorizationStatus = status
                    if status == .authorized || status == .limited {
                        self?.fetchAssets()
                    }
                }
            }
        } else {
            authorizationStatus = current
        }
    }

    func fetchAssets() {
        isLoading = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let options = PHFetchOptions()
            options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
            options.fetchLimit = 200
            let result = PHAsset.fetchAssets(with: .image, options: options)
            var list: [PHAsset] = []
            list.reserveCapacity(result.count)
            result.enumerateObjects { asset, _, _ in
                list.append(asset)
            }
            DispatchQueue.main.async {
                self?.assets = list
                self?.isLoading = false
            }
        }
    }

    func requestThumbnail(for asset: PHAsset, size: CGSize, completion: @escaping (UIImage?) -> Void) {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        imageManager.requestImage(
            for: asset,
            targetSize: size,
            contentMode: .aspectFill,
            options: options
        ) { image, _ in
            completion(image)
        }
    }

    func requestFullImage(for asset: PHAsset, completion: @escaping (UIImage?) -> Void) {
        let options = PHImageRequestOptions()
        options.deliveryMode = .opportunistic
        options.resizeMode = .fast
        options.isNetworkAccessAllowed = true
        let screenScale = UIScreen.main.scale
        let target = CGSize(width: 1400 * screenScale, height: 1400 * screenScale)
        imageManager.requestImage(
            for: asset,
            targetSize: target,
            contentMode: .aspectFit,
            options: options
        ) { image, _ in
            completion(image)
        }
    }

    func isRAWAsset(_ asset: PHAsset) -> Bool {
        let resources = PHAssetResource.assetResources(for: asset)
        return resources.contains { res in
            res.type == .alternatePhoto
                || res.uniformTypeIdentifier.lowercased().contains("raw")
                || res.originalFilename.lowercased().hasSuffix(".dng")
        }
    }

    func deleteAsset(_ asset: PHAsset, completion: @escaping (Bool) -> Void) {
        PHPhotoLibrary.shared().performChanges({
            PHAssetChangeRequest.deleteAssets([asset] as NSArray)
        }) { [weak self] success, _ in
            DispatchQueue.main.async {
                if success {
                    self?.assets.removeAll { $0.localIdentifier == asset.localIdentifier }
                }
                completion(success)
            }
        }
    }
}

struct PhotoPreviewSheet: View {
    let sessionShots: [CapturedShotInfo]
    @StateObject private var browser = PhotoLibraryBrowser()
    @State private var selectedIndex: Int = 0
    @State private var showGrid = false
    @State private var activeShareImage: UIImage?
    @Environment(\.dismiss) private var dismiss

    private let gridColumns = [
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2),
        GridItem(.flexible(), spacing: 2)
    ]

    var body: some View {
        NavigationStack {
            ZStack {
                Color.black.ignoresSafeArea()

                if browser.authorizationStatus == .authorized || browser.authorizationStatus == .limited {
                    if browser.assets.isEmpty {
                        if browser.isLoading {
                            ProgressView("Memuat Galeri...")
                                .tint(.yellow)
                        } else {
                            emptyView
                        }
                    } else if showGrid {
                        photoGridView
                    } else {
                        photoPagerView
                    }
                } else if !sessionShots.isEmpty {
                    sessionFallbackPagerView
                } else {
                    permissionNeededView
                }
            }
            .navigationTitle(navigationTitleText)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !browser.assets.isEmpty {
                        Button {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                showGrid.toggle()
                            }
                        } label: {
                            Image(systemName: showGrid ? "rectangle.fill" : "square.grid.2x2")
                                .foregroundColor(.yellow)
                        }
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    HStack(spacing: 14) {
                        if !showGrid, let shareImg = activeShareImage {
                            ShareLink(
                                item: Image(uiImage: shareImg),
                                preview: SharePreview("SlowSync Photo", image: Image(uiImage: shareImg))
                            ) {
                                Image(systemName: "square.and.arrow.up")
                            }
                        }

                        if !showGrid, browser.assets.indices.contains(selectedIndex) {
                            Button(role: .destructive) {
                                let asset = browser.assets[selectedIndex]
                                browser.deleteAsset(asset) { deleted in
                                    if deleted && selectedIndex >= browser.assets.count {
                                        selectedIndex = max(0, browser.assets.count - 1)
                                    }
                                }
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundColor(.red)
                            }
                        }

                        Button("Selesai") { dismiss() }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            browser.loadLibrary()
        }
    }

    private var navigationTitleText: String {
        if showGrid {
            return "Semua Foto (\(browser.assets.count))"
        }
        if !browser.assets.isEmpty {
            return "\(selectedIndex + 1) / \(browser.assets.count)"
        }
        if !sessionShots.isEmpty {
            return "Sesi Ini (\(sessionShots.count))"
        }
        return "Galeri"
    }

    // MARK: - Full-Screen Swipeable Pager (Photos Library)
    private var photoPagerView: some View {
        VStack(spacing: 0) {
            TabView(selection: $selectedIndex) {
                ForEach(Array(browser.assets.enumerated()), id: \.element.localIdentifier) { idx, asset in
                    AssetDetailPageView(
                        asset: asset,
                        browser: browser,
                        isSelected: selectedIndex == idx,
                        onImageLoaded: { img in
                            if selectedIndex == idx {
                                activeShareImage = img
                            }
                        }
                    )
                    .tag(idx)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
        }
    }

    // MARK: - 3-Column Grid View
    private var photoGridView: some View {
        ScrollView {
            LazyVGrid(columns: gridColumns, spacing: 2) {
                ForEach(Array(browser.assets.enumerated()), id: \.element.localIdentifier) { idx, asset in
                    AssetGridCell(asset: asset, browser: browser)
                        .onTapGesture {
                            selectedIndex = idx
                            withAnimation(.easeInOut(duration: 0.18)) {
                                showGrid = false
                            }
                        }
                }
            }
            .padding(.top, 4)
        }
    }

    // MARK: - Fallback Session Pager (when full library access isn't granted)
    private var sessionFallbackPagerView: some View {
        VStack(spacing: 10) {
            TabView {
                ForEach(Array(sessionShots.enumerated()), id: \.offset) { _, shot in
                    VStack(spacing: 12) {
                        Spacer()
                        Image(uiImage: shot.image)
                            .resizable()
                            .scaledToFit()
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .padding(.horizontal, 8)
                        Spacer()

                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                metaBadge(shot.lensText, icon: "camera.aperture")
                                metaBadge(shot.shutterText, icon: "timer")
                                metaBadge(shot.isoText, icon: "dial.medium")
                            }
                            HStack(spacing: 8) {
                                metaBadge(shot.syncText, icon: "bolt.fill")
                                metaBadge(shot.formatText, icon: "doc.richtext")
                                metaBadge(shot.timingText, icon: "stopwatch")
                            }
                        }
                        .padding(.bottom, 12)
                    }
                }
            }
            .tabViewStyle(.page)

            Button("Izinkan Akses Semua Foto di Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundColor(.yellow)
            .padding(.bottom, 12)
        }
    }

    private var permissionNeededView: some View {
        VStack(spacing: 14) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 48))
                .foregroundColor(.yellow)
            Text("Akses Galeri Diperlukan")
                .font(.headline)
                .foregroundColor(.white)
            Text("Izinkan akses Photos agar bisa mengecek semua foto sebelumnya langsung dari sini.")
                .font(.caption)
                .foregroundColor(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)
            Button("Buka Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.yellow)
            .foregroundColor(.black)
        }
    }

    private var emptyView: some View {
        VStack(spacing: 10) {
            Image(systemName: "photo")
                .font(.system(size: 44))
                .foregroundColor(.white.opacity(0.45))
            Text("Belum ada foto di Galeri")
                .font(.subheadline)
                .foregroundColor(.white.opacity(0.7))
        }
    }

    private func metaBadge(_ text: String, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundColor(.yellow)
            Text(text)
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.12))
        .clipShape(Capsule())
    }
}

private struct AssetDetailPageView: View {
    let asset: PHAsset
    let browser: PhotoLibraryBrowser
    let isSelected: Bool
    let onImageLoaded: (UIImage) -> Void

    @State private var image: UIImage?
    @State private var isRAW = false

    private static let dateFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateStyle = .medium
        df.timeStyle = .short
        return df
    }()

    var body: some View {
        VStack(spacing: 10) {
            Spacer()
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .padding(.horizontal, 6)
            } else {
                ProgressView()
                    .tint(.yellow)
            }
            Spacer()

            HStack(spacing: 8) {
                if let date = asset.creationDate {
                    badge(Self.dateFormatter.string(from: date), icon: "calendar")
                }
                badge("\(asset.pixelWidth)×\(asset.pixelHeight)", icon: "aspectratio")
                if isRAW {
                    Text("RAW")
                        .font(.system(size: 10, weight: .black))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 4)
                        .background(Color.cyan)
                        .foregroundColor(.black)
                        .clipShape(Capsule())
                }
            }
            .padding(.bottom, 14)
        }
        .onAppear {
            loadImage()
        }
        .onChange(of: isSelected) { _, selected in
            if selected, let image {
                onImageLoaded(image)
            }
        }
    }

    private func loadImage() {
        isRAW = browser.isRAWAsset(asset)
        browser.requestFullImage(for: asset) { loaded in
            guard let loaded else { return }
            DispatchQueue.main.async {
                self.image = loaded
                if self.isSelected {
                    self.onImageLoaded(loaded)
                }
            }
        }
    }

    private func badge(_ text: String, icon: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundColor(.yellow)
            Text(text)
                .font(.caption2.monospacedDigit().weight(.semibold))
                .foregroundColor(.white)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.12))
        .clipShape(Capsule())
    }
}

private struct AssetGridCell: View {
    let asset: PHAsset
    let browser: PhotoLibraryBrowser
    @State private var thumb: UIImage?
    @State private var isRAW = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottomLeading) {
                if let thumb {
                    Image(uiImage: thumb)
                        .resizable()
                        .scaledToFill()
                        .frame(width: geo.size.width, height: geo.size.width)
                        .clipped()
                } else {
                    Color.white.opacity(0.08)
                }

                if isRAW {
                    Text("RAW")
                        .font(.system(size: 8, weight: .black))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .background(Color.cyan.opacity(0.9))
                        .foregroundColor(.black)
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                        .padding(4)
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .onAppear {
            isRAW = browser.isRAWAsset(asset)
            let px = 220 * UIScreen.main.scale
            browser.requestThumbnail(for: asset, size: CGSize(width: px, height: px)) { img in
                if let img {
                    DispatchQueue.main.async {
                        self.thumb = img
                    }
                }
            }
        }
    }
}
