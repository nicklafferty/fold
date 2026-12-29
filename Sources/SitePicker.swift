import SwiftUI
import ImageIO

// Keep display names separate from Site, which keys drafts, chats and history.
extension Model {
  func displayName(_ site: Site) -> String {
    siteNames[site.slug.lowercased()] ?? site.name
  }

  func renameSite(_ site: Site, to input: String) {
    guard sites.contains(site) else { return }
    let name = input.trimmingCharacters(in: .whitespacesAndNewlines)
    siteNames[site.slug.lowercased()] = name.isEmpty || name == site.name ? nil : name
    connections.defaults.set(siteNames, forKey: "fold.siteNames")
  }
}

enum SiteIcon {
  static func thumbnail(_ site: Site) -> CGImage? {
    guard !site.offline, site != .empty else { return nil }
    // Imported libraries can be sparse Git clones with no working tree.
    let git = Git(site)
    let directories = ["public/", "static/", "static/img/", "", "assets/", "src/app/", "app/", "docs/", "website/public/"]
    let files = ["favicon-32x32.png", "favicon.png", "favicon.ico", "apple-touch-icon.png", "icon.png", "favicon.svg"]
    let repoName = site.slug.split(separator: "/").last.map(String.init) ?? ""
    let candidates = directories.flatMap { dir in files.map { dir + $0 } }
      + directories.map { $0 + repoName + ".png" }
    guard let tree = try? git.run(["ls-tree", "-z", git.ref, "--"] + candidates) else { return nil }
    var blobs: [String: String] = [:]
    for entry in tree.split(separator: "\0") where entry.hasPrefix("100644 blob ") || entry.hasPrefix("100755 blob ") {
      let parts = entry.split(separator: "\t", maxSplits: 1)
      guard parts.count == 2, let oid = parts[0].split(separator: " ").last else { continue }
      blobs[String(parts[1])] = String(oid)
    }
    for oid in candidates.compactMap({ blobs[$0] }).prefix(3) {
      guard !Task.isCancelled, let raw = try? git.run(["cat-file", "-s", oid]),
        let size = Int(raw.trimmingCharacters(in: .whitespacesAndNewlines)), size <= 1_048_576,
        let data = try? git.bytes(["cat-file", "blob", oid]),
        let source = CGImageSourceCreateWithData(data as CFData, nil),
        let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceThumbnailMaxPixelSize: 40,
          kCGImageSourceShouldCacheImmediately: true
        ] as CFDictionary)
      else { continue }
      return image
    }
    return nil
  }
}

struct SiteBadge: View {
  let site: Site
  let model: Model
  @State private var icon: CGImage?
  var body: some View {
    Group {
      if let icon {
        Image(decorative: icon, scale: 2).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 3))
      } else {
        Image(systemName: site.offline ? "laptopcomputer" : "globe").foregroundStyle(.secondary)
      }
    }.frame(width: 17, height: 17).accessibilityHidden(true)
      .task(id: site) {
        if let cached = model.siteIcons[site] { icon = cached; return }
        guard !site.offline, !model.missingSiteIcons.contains(site) else { return }
        let image = await Task.detached(priority: .utility) { SiteIcon.thumbnail(site) }.value
        guard !Task.isCancelled else { return }
        if image == nil { model.missingSiteIcons.insert(site) }
        model.siteIcons[site] = image
        icon = image
      }
  }
}
