import PhotosUI
import SwiftData
import SwiftUI

// Progress photos. They are kept in the app folder, which is left out of iCloud backups
enum PhotoFiles {
    static func url(_ name: String) -> URL { Store.folder.appending(path: name) }

    // Drawing the photo again makes it smaller and drops its location and other hidden details
    static func save(_ image: UIImage) throws -> String {
        let scale = min(1, 1600 / max(image.size.width, image.size.height))
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        guard let data = small.jpegData(compressionQuality: 0.85) else { throw CocoaError(.fileWriteUnknown) }
        let name = "photo-\(UUID().uuidString).jpg"
        try data.write(to: url(name), options: [.atomic, .completeFileProtection])
        return name
    }
}

struct PhotosCard: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PhotoEntry.date, order: .reverse) private var photos: [PhotoEntry]
    @State private var picked: PhotosPickerItem?
    @State private var showCamera = false
    @State private var failed = false

    var body: some View {
        Card {
            Text("Photos").font(.headline).accessibilityAddTraits(.isHeader)
            Note("Take one every 2 to 4 weeks if you like. Photos you add here stay on this phone.")
            if !photos.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(photos) { photo in
                            NavigationLink { PhotoPage(photo: photo) } label: { Thumbnail(name: photo.fileName) }
                                .accessibilityLabel("Photo from \(photo.date.formatted(date: .long, time: .omitted))")
                        }
                    }
                }
            }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Take a photo") { showCamera = true }.buttonStyle(TonalButton())
            }
            PhotosPicker("Choose a photo", selection: $picked, matching: .images).buttonStyle(TonalButton())
        }
        .onChange(of: picked) {
            guard let item = picked else { return }
            picked = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                    add(image)
                } else { failed = true }
            }
        }
        .fullScreenCover(isPresented: $showCamera) { Camera(onPhoto: add).ignoresSafeArea() }
        .alert("The photo could not be saved. Try again.", isPresented: $failed) {}
    }

    private func add(_ image: UIImage) {
        do {
            let name = try PhotoFiles.save(image)
            context.insert(PhotoEntry(fileName: name))
            do { try context.save() } catch {
                context.rollback()
                try? FileManager.default.removeItem(at: PhotoFiles.url(name))
                throw error
            }
        } catch { failed = true }
    }
}

private struct Thumbnail: View {
    let name: String
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image { Image(uiImage: image).resizable().scaledToFill() } else { Color.line.opacity(0.2) }
        }
        .frame(width: 96, height: 128)
        .clipShape(.rect(cornerRadius: 12))
        .task {
            image = await UIImage(contentsOfFile: PhotoFiles.url(name).path)?
                .byPreparingThumbnail(ofSize: CGSize(width: 288, height: 384))
        }
    }
}

private struct PhotoPage: View {
    let photo: PhotoEntry
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var asking = false
    @State private var failed = false

    var body: some View {
        Page {
            Title(photo.date.formatted(date: .long, time: .omitted))
            if let image = UIImage(contentsOfFile: PhotoFiles.url(photo.fileName).path) {
                Image(uiImage: image).resizable().scaledToFit().clipShape(.rect(cornerRadius: 16))
                    .accessibilityLabel("Progress photo")
            } else {
                Text("This photo could not be opened.")
            }
            ShareLink(item: PhotoFiles.url(photo.fileName)).buttonStyle(TonalButton())
            Button("Delete photo") { asking = true }.buttonStyle(TonalButton())
        }
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete this photo?", isPresented: $asking, titleVisibility: .visible) {
            Button("Delete photo", role: .destructive, action: delete)
        }
        .alert("The photo could not be deleted. Try again.", isPresented: $failed) {}
    }

    private func delete() {
        let url = PhotoFiles.url(photo.fileName)
        do {
            if FileManager.default.fileExists(atPath: url.path) { try FileManager.default.removeItem(at: url) }
            context.delete(photo)
            try context.save()
            dismiss()
        } catch {
            context.rollback()
            failed = true
        }
    }
}

private struct Camera: UIViewControllerRepresentable {
    let onPhoto: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ picker: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let camera: Camera
        init(_ camera: Camera) { self.camera = camera }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { camera.onPhoto(image) }
            camera.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { camera.dismiss() }
    }
}
