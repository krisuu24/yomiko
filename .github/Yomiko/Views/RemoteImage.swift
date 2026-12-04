import SwiftUI
import UIKit

enum ImgCache {
    static let cache = NSCache<NSString, UIImage>()
}

func fetchUIImage(_ s: String, headers: [String: String]) async -> UIImage? {
    if let c = ImgCache.cache.object(forKey: s as NSString) { return c }
    guard let url = URL(string: s) else { return nil }
    do {
        let data: Data
        if url.isFileURL {
            data = try Data(contentsOf: url)
        } else {
            var req = URLRequest(url: url)
            req.setValue(defaultUserAgent, forHTTPHeaderField: "User-Agent")
            for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
            let (d, _) = try await URLSession.shared.data(for: req)
            data = d
        }
        guard let img = UIImage(data: data) else { return nil }
        ImgCache.cache.setObject(img, forKey: s as NSString)
        return img
    } catch {
        return nil
    }
}

@MainActor
final class ImageLoader: ObservableObject {
    @Published var image: UIImage?

    func load(_ s: String, headers: [String: String]) async {
        if let c = ImgCache.cache.object(forKey: s as NSString) { image = c; return }
        image = nil
        image = await fetchUIImage(s, headers: headers)
    }
}

struct RemoteImage: View {
    let url: String?
    var headers: [String: String] = [:]
    var mode: ContentMode = .fit
    @StateObject private var loader = ImageLoader()

    var body: some View {
        Group {
            if let img = loader.image {
                Image(uiImage: img).resizable().aspectRatio(contentMode: mode)
            } else {
                Rectangle().fill(Color.gray.opacity(0.15)).frame(minHeight: mode == .fit ? 300 : 0)
            }
        }
        .task(id: url) {
            if let url = url { await loader.load(url, headers: headers) }
        }
    }
}

struct CoverCell: View {
    let title: String
    let cover: String?
    var headers: [String: String] = [:]
    var badge: Int = 0
    var isNew: Bool = false
    var chapters: Int? = nil
    var locked: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Color.clear
                .aspectRatio(2/3, contentMode: .fit)
                .overlay(RemoteImage(url: cover, headers: headers, mode: .fill))
                .clipped()
                .cornerRadius(8)
                .overlay(alignment: .topTrailing) {
                    if isNew {
                        Text("NEW").font(.system(size: 9, weight: .heavy)).padding(.horizontal, 5).padding(.vertical, 2)
                            .background(Color.green).foregroundColor(.black).cornerRadius(5).padding(4)
                    }
                }
                .overlay(alignment: .bottomLeading) {
                    if let c = chapters {
                        Text("CH \(c)")
                            .font(.system(size: 10, weight: .bold))
                            .padding(.horizontal, 5).padding(.vertical, 2)
                            .background(Color.black.opacity(0.78)).foregroundColor(.white)
                            .cornerRadius(4).padding(4)
                    }
                }
                .overlay(alignment: .bottomTrailing) {
                    if locked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 10))
                            .padding(4)
                            .background(Color.black.opacity(0.78)).foregroundColor(.yellow)
                            .cornerRadius(4).padding(4)
                    }
                }
                .overlay(alignment: .topLeading) {
                    if badge > 0 {
                        Text("\(badge)").font(.caption2).bold().padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.blue).foregroundColor(.white).cornerRadius(6).padding(4)
                    }
                }
            Text(title).font(.caption).lineLimit(2).foregroundColor(.primary)
        }
    }
}
