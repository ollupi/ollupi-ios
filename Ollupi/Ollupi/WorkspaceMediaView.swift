import SwiftUI
import AVKit
import OllupiProtocol

struct WorkspaceMediaView: View {
    @Environment(GatewayController.self) private var controller
    let alt: String
    let source: String
    let workspaceID: String?
    var environmentID: String? = nil
    var threadID: String? = nil
    var attachmentID: String? = nil
    @State private var playRequested = false
    @State private var attempt = 0

    @State private var loadedImage: UIImage?
    @State private var videoPlayer: AVPlayer?
    @State private var failed = false
    @State private var expanded = false

    private var isRemoteURL: Bool {
        guard attachmentID == nil else { return false }
        let lower = source.lowercased()
        return lower.hasPrefix("https://") || lower.hasPrefix("http://")
    }

    private var isVideo: Bool {
        let clean = source.components(separatedBy: CharacterSet(charactersIn: "?#")).first?.lowercased() ?? source.lowercased()
        return [".mp4", ".m4v", ".webm", ".mov"].contains { clean.hasSuffix($0) }
    }

    private var labelText: String {
        alt.isEmpty ? (URL(string: source)?.lastPathComponent ?? source) : alt
    }

    var body: some View {
        Group {
            if isVideo && !playRequested {
                Button { playRequested = true } label: {
                    Label(labelText, systemImage: "play.circle.fill")
                        .padding(12)
                        .background(Color.duskSurface, in: RoundedRectangle(cornerRadius: 12))
                }
            } else if let loadedImage {
                Button {
                    expanded = true
                } label: {
                    Image(uiImage: loadedImage)
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 280)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .accessibilityLabel(labelText)
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $expanded) {
                    NavigationStack {
                        ScrollView([.horizontal, .vertical]) {
                            Image(uiImage: loadedImage)
                                .resizable()
                                .scaledToFit()
                                .padding()
                        }
                        .background(Color.duskGround)
                        .navigationTitle(labelText)
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("完成") { expanded = false }
                            }
                        }
                    }
                }
            } else if let videoPlayer {
                VideoPlayer(player: videoPlayer)
                    .frame(height: 220)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            } else if failed {
                Button { attempt += 1 } label: {
                    HStack { failureView; Text("重试") }
                }
            } else {
                placeholder
            }
        }
        .task(id: [controller.mediaScope, workspaceID, environmentID, threadID, attachmentID,
                    source, String(attempt), String(playRequested), String(controller.isConnected)]) {
            guard !isVideo || playRequested else { return }
            await loadMedia()
        }
        .onDisappear {
            videoPlayer?.pause()
        }
    }

    private var placeholder: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(labelText)
                .font(.caption)
                .foregroundStyle(Color.duskMuted)
                .lineLimit(1)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Color.duskSurface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var failureView: some View {
        Label(labelText, systemImage: isVideo ? "video.slash" : "photo")
            .font(.caption)
            .foregroundStyle(Color.duskMuted)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.duskSurface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private func loadMedia() async {
        guard let scope = controller.mediaScope else { return }
        let request: URLRequest
        if isRemoteURL, let url = URL(string: source) {
            request = URLRequest(url: url)
        } else if let req = controller.profile?.mediaRequest(workspaceID: workspaceID, environmentID: environmentID,
                                                    path: source, threadID: threadID, attachmentID: attachmentID) {
            request = req
        } else {
            failed = true
            return
        }
        if videoPlayer != nil { return }
        failed = false
        do {
            let file = try await MediaCache.shared.file(for: request, scope: scope,
                offline: !controller.isConnected && !isRemoteURL, immutable: attachmentID != nil,
                fileExtension: attachmentID == nil ? nil : (source as NSString).pathExtension)
            guard !Task.isCancelled, controller.mediaScope == scope else { return }
            if isVideo {
                videoPlayer = AVPlayer(url: file)
                videoPlayer?.play()
            } else if let image = UIImage(contentsOfFile: file.path) {
                loadedImage = image
            } else {
                failed = true
            }
        } catch {
            guard !Task.isCancelled, controller.mediaScope == scope else { return }
            if !isVideo, error is CocoaError, controller.isConnected,
               let (bytes, response) = try? await URLSession.shared.data(for: request),
               (response as? HTTPURLResponse)?.statusCode == 200, let image = UIImage(data: bytes),
               !Task.isCancelled, controller.mediaScope == scope {
                loadedImage = image
            } else if isVideo, controller.isConnected, let url = request.url,
               error is CocoaError || (error as? MediaCache.Failure) == .oversized {
                let headers = request.allHTTPHeaderFields ?? [:]
                let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
                videoPlayer = AVPlayer(playerItem: AVPlayerItem(asset: asset))
                videoPlayer?.play()
            } else {
                failed = true
            }
        }
    }

}
