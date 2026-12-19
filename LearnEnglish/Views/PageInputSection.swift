import LessonCore
import PhotosUI
import SwiftUI
import VisionKit

/// 開啟相機的請求。由編輯頁統一呈現：掛在 Form 的 Section 上會套用到每一列，
/// 同時開啟多個相機而互相關閉。
struct CameraRequest: Identifiable {
    let id = UUID()
    let onFinish: ([UIImage]) -> Void
    let onError: (Error) -> Void
}

/// 一種語言的輸入區：拍照或選照片，辨識後可直接修改文字。
struct PageInputSection: View {
    let title: String
    let language: LessonLanguage
    @Binding var text: String
    /// 進行中的辨識數量，與另一個輸入區共用。
    @Binding var recognizing: Int
    @Binding var camera: CameraRequest?

    @State private var photos: [PhotosPickerItem] = []
    @State private var isWorking = false
    @State private var message: String?

    var body: some View {
        Section {
            HStack(spacing: 12) {
                if VNDocumentCameraViewController.isSupported {
                    Button { openCamera() } label: {
                        Label("拍照", systemImage: "camera").frame(maxWidth: .infinity)
                    }
                }
                PhotosPicker(selection: $photos, selectionBehavior: .ordered, matching: .images) {
                    Label("從相簿選", systemImage: "photo.on.rectangle").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .disabled(isWorking)
            .onChange(of: photos) { _, items in
                guard !items.isEmpty else { return }
                photos = []
                Task { await load(items) }
            }

            if isWorking {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("正在辨識文字…").foregroundStyle(.secondary)
                }
            }
            if let message {
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }

            TextEditor(text: $text)
                .frame(minHeight: 160, maxHeight: 320)
                .accessibilityLabel(title)
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text("拍照後文字會出現在這裡，也可以直接貼上")
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                            .padding(.leading, 5)
                            .allowsHitTesting(false)
                    }
                }
        } header: {
            HStack {
                Text(title)
                Spacer()
                if !text.isEmpty { Button("清除") { text = "" }.font(.caption).disabled(isWorking) }
            }
        }
    }

    private func openCamera() {
        camera = CameraRequest { images in
            guard !images.isEmpty else { return }
            Task { await recognize(images) }
        } onError: { error in
            message = "無法使用相機：\(error.localizedDescription)"
        }
    }

    private func load(_ items: [PhotosPickerItem]) async {
        isWorking = true
        recognizing += 1
        defer { recognizing -= 1 }
        var images: [UIImage] = []
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                images.append(image)
            }
        }
        await recognize(images, requested: items.count)
    }

    /// 依序辨識每一頁，接在現有文字之後。
    private func recognize(_ images: [UIImage], requested: Int? = nil) async {
        isWorking = true
        recognizing += 1
        message = nil
        defer {
            isWorking = false
            recognizing -= 1
        }
        var pages: [String] = []
        for image in images {
            guard let cgImage = image.cgImage else { continue }
            let page = try? await TextRecognizer.recognize(
                cgImage, orientation: .init(image.imageOrientation), language: language
            )
            if let page, !page.isBlank { pages.append(page) }
        }
        let failed = (requested ?? images.count) - pages.count
        if failed > 0 { message = "有 \(failed) 張照片讀不到文字，請在光線充足處重拍。" }
        text = TextJoiner.joinPages([text] + pages, language: language)
    }
}

private extension CGImagePropertyOrientation {
    init(_ orientation: UIImage.Orientation) {
        switch orientation {
        case .up: self = .up
        case .upMirrored: self = .upMirrored
        case .down: self = .down
        case .downMirrored: self = .downMirrored
        case .left: self = .left
        case .leftMirrored: self = .leftMirrored
        case .right: self = .right
        case .rightMirrored: self = .rightMirrored
        @unknown default: self = .up
        }
    }
}
