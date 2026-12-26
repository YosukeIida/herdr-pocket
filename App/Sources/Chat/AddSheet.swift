import HerdrKit
import Photos
import PhotosUI
import SwiftUI

struct AddSheet: View {
    typealias Photo = () async -> UIImage?
    let onPhotos: ([Photo]) -> Void
    let onFiles: ([URL]) -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(AppStore.self) private var store
    @State private var recent: [PHAsset] = []
    @State private var chosen: [PHAsset] = []
    @State private var picked: [PhotosPickerItem] = []
    @State private var showCamera = false
    @State private var showPhotos = false
    @State private var showFiles = false

    private var hasCamera: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if hasCamera || !recent.isEmpty { strip }
                    SheetCard {
                        row("All photos", symbol: "photo.on.rectangle") { showPhotos = true }
                        SheetDivider()
                        row("Files", symbol: "doc") { showFiles = true }
                    }
                }
                .padding(16)
            }
            .safeAreaInset(edge: .bottom) { if !chosen.isEmpty { addButton } }
            .background(HC.canvas)
            .navigationTitle("Add to message")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { SheetClose() }
        }
        .tint(HC.fg)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .task { await loadRecent() }
        .photosPicker(isPresented: $showPhotos, selection: $picked, matching: .images)
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            finish { onPhotos(items.map { item in { (try? await item.loadTransferable(type: Data.self)).flatMap(UIImage.init(data:)) } }) }
        }
        .fileImporter(isPresented: $showFiles, allowedContentTypes: [.data], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): if !urls.isEmpty { finish { onFiles(urls) } }
            case .failure(let error): dismiss(); store.toast("Couldn't open the file", body: error.localizedDescription, level: "error")
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            Camera { image in
                showCamera = false
                if let image { finish { onPhotos([{ image }]) } }
            }
            .ignoresSafeArea()
        }
    }

    private var strip: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 8) {
                if hasCamera {
                    Button { showCamera = true } label: {
                        VStack(spacing: 7) {
                            Image(systemName: "camera").font(.system(size: 22, weight: .medium))
                            Text("Camera").font(HF.ui(15))
                        }
                        .foregroundStyle(HC.fg)
                        .frame(width: 100, height: 100)
                        .background(HC.popover, in: .rect(cornerRadius: 26))
                    }
                    .buttonStyle(.plain)
                }
                ForEach(Array(recent.enumerated()), id: \.element.localIdentifier) { i, asset in
                    RecentPhoto(asset: asset, number: i + 1, chosen: chosen.contains(asset)) {
                        if let at = chosen.firstIndex(of: asset) { chosen.remove(at: at) } else { chosen.append(asset) }
                    }
                }
            }
            .frame(height: 100)
        }
        .scrollIndicators(.hidden)
        .scrollClipDisabled()
    }

    private var addButton: some View {
        Button { finish { onPhotos(chosen.map { asset in { await asset.image(side: 2048) } }) } } label: {
            Text("Add \(chosen.count) photo\(chosen.count == 1 ? "" : "s")")
                .font(HF.ui(17, .semibold)).foregroundStyle(HC.solidFg)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(HC.solid, in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 16).padding(.bottom, 8)
        .accessibilityIdentifier("addPhotos")
    }

    private func row(_ title: String, symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: symbol).font(.system(size: 17, weight: .medium)).frame(width: 26)
                Text(title).font(HF.ui(17, .medium))
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(HC.dim)
            }
            .foregroundStyle(HC.fg)
            .padding(.horizontal, 20).padding(.vertical, 12)
            .frame(minHeight: 52)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func finish(_ add: () -> Void) {
        add()
        dismiss()
    }

    private func loadRecent() async {
        guard [.authorized, .limited].contains(await PHPhotoLibrary.requestAuthorization(for: .readWrite)) else { return }
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        options.fetchLimit = 30
        let found = PHAsset.fetchAssets(with: .image, options: options)
        recent = found.objects(at: IndexSet(0..<found.count))
    }
}

private struct RecentPhoto: View {
    let asset: PHAsset
    let number: Int
    let chosen: Bool
    let toggle: () -> Void
    @State private var image: UIImage?

    var body: some View {
        Button(action: toggle) {
            HC.popover
                .frame(width: 100, height: 100)
                .overlay { if let image { Image(uiImage: image).resizable().scaledToFill() } }
                .clipShape(.rect(cornerRadius: 26))
                .overlay(alignment: .topTrailing) {
                    if chosen {
                        Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(HC.accentFg)
                            .frame(width: 24, height: 24)
                            .background(HC.accent, in: .circle)
                            .padding(8)
                    }
                }
                .contentShape(.rect(cornerRadius: 26))
        }
        .buttonStyle(.plain)
        .task { image = await asset.image(side: 300, crop: true) }
        .accessibilityLabel("Recent photo \(number)")
        .accessibilityValue(asset.creationDate?.formatted(date: .abbreviated, time: .shortened) ?? "")
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

private extension PHAsset {
    func image(side: CGFloat, crop: Bool = false) async -> UIImage? {
        let options = PHImageRequestOptions()
        options.deliveryMode = .highQualityFormat
        options.isNetworkAccessAllowed = true
        return await withCheckedContinuation { done in
            PHImageManager.default().requestImage(for: self, targetSize: CGSize(width: side, height: side),
                                                  contentMode: crop ? .aspectFill : .aspectFit, options: options) { image, _ in done.resume(returning: image) }
        }
    }
}

private struct Camera: UIViewControllerRepresentable {
    let done: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(done: done) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let done: (UIImage?) -> Void
        init(done: @escaping (UIImage?) -> Void) { self.done = done }
        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            done(info[.originalImage] as? UIImage)
        }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { done(nil) }
    }
}
