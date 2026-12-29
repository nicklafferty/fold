import SwiftUI
import UniformTypeIdentifiers
import ImageIO

enum ArtKind: String, Identifiable, CaseIterable {
  case hero = "Hero", social = "Social"
  var id: String { rawValue }
  var width: Int { self == .hero ? 1600 : 1200 }
  var height: Int { self == .hero ? 900 : 630 }
  var size: String { "\(width) × \(height)" }
  var field: String { self == .hero ? "heroImage" : "socialImage" }

  func crop(_ data: Data) throws -> Data {
    guard let src = CGImageSourceCreateWithData(data as CFData, nil),
      let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: 3200
      ] as CFDictionary),
      let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    else { throw Failure("Choose a readable PNG, JPEG or WebP image.") }
    let bounds = CGRect(x: 0, y: 0, width: width, height: height)
    ctx.setFillColor(gray: 1, alpha: 1)
    ctx.fill(bounds)
    let scale = max(bounds.width / CGFloat(cg.width), bounds.height / CGFloat(cg.height))
    let w = CGFloat(cg.width) * scale, h = CGFloat(cg.height) * scale
    ctx.interpolationQuality = .high
    ctx.draw(cg, in: CGRect(x: (bounds.width-w)/2, y: (bounds.height-h)/2, width: w, height: h))
    guard let result = ctx.makeImage(), let jpeg = NSBitmapImageRep(cgImage: result)
      .representation(using: .jpeg, properties: [.compressionFactor: 0.89])
    else { throw Failure("Could not prepare the crop.") }
    return jpeg
  }
}

extension Store {
  func artURL(_ id: UUID) -> URL {
    root.appendingPathComponent("Artwork/" + id.uuidString + ".jpg")
  }
}

enum PostArt {
  static func value(_ post: Post, _ key: String, cover: Bool = false) -> String? {
    let toml = post.meta.hasPrefix("+++")
    var section = ""
    for line in post.meta.components(separatedBy: .newlines) {
      if toml && line.hasPrefix("[") { section = line.trimmingCharacters(in: .whitespaces) }
      guard section == (cover ? "[cover]" : ""), !line.hasPrefix(" ") else { continue }
      let parts = line.split(separator: toml ? "=" : ":", maxSplits: 1)
      if parts.count == 2 && parts[0].trimmingCharacters(in: .whitespaces) == key {
        return parts[1].trimmingCharacters(in: .whitespaces)
      }
    }
    return nil
  }
  static func path(_ post: Post, _ kind: ArtKind) -> String? {
    let v = post.meta.hasPrefix("+++")
      ? value(post, "image", cover: true) ?? (kind == .social ? value(post, "images") : nil)
      : value(post, kind.field)
    return v?.trimmingCharacters(in: CharacterSet(charactersIn: "[] \"'")).components(separatedBy: "\",").first
  }
  static func assetPath(_ post: Post, site: Site, id: UUID) throws -> String {
    guard SiteSnapshot.supports(site, post) else { throw Failure("Unsupported image folder for this post.") }
    let slug = ((post.path as NSString).lastPathComponent as NSString).deletingPathExtension
    guard site.personal || slug.range(of: "^[a-zA-Z0-9_-]+$", options: .regularExpression) != nil
    else { throw Failure("Use a URL-safe blog slug before applying artwork.") }
    return (site.personal ? "/uploads/" : "/blog/" + slug + "/img/") + "fold-" + id.uuidString.lowercased() + ".jpg"
  }
  static func update(_ post: Post, site: Site, kind: ArtKind, id: UUID, alt: String) throws -> (String, String) {
    let toml = post.meta.hasPrefix("+++")
    guard (site.personal && toml) || (site.growth && post.meta.hasPrefix("---")),
      SiteSnapshot.supports(site, post)
    else { throw Failure("Export this image for your template. Apply supports Growth Circuit YAML and nicklafferty.com TOML blog posts.") }
    let path = try assetPath(post, site: site, id: id)
    let nl = post.meta.contains("\r\n") ? "\r\n" : "\n"
    var lines = post.meta.components(separatedBy: nl)
    let quoted = String(decoding: try JSONEncoder().encode(alt), as: UTF8.self)
      .replacingOccurrences(of: "\\/", with: "/")
    let marker = toml ? "+++" : "---"
    guard let end = lines.lastIndex(of: marker), end > 0 else { throw Failure("Check the front matter delimiters.") }
    let cover = toml && kind == .hero
    let header = lines.firstIndex { $0.trimmingCharacters(in: .whitespaces) == "[cover]" }
    if toml && !cover && header != nil {
      throw Failure("Hugo uses the cover as the social image. Edit the hero or export this crop separately.")
    }
    if toml && lines.contains(where: { $0.hasPrefix("cover.") || $0.hasPrefix("cover =") }) {
      throw Failure("Convert the inline cover to a [cover] table before applying.")
    }
    let start = cover ? (header.map { $0 + 1 } ?? end) : 1
    var stop = toml ? (start..<end).first { lines[$0].hasPrefix("[") } ?? end : end
    if cover && header == nil { lines.insert("[cover]", at: stop); stop += 1 }
    let fields: [(String, String)]
    if cover {
      fields = [("image", "\"\(path)\""), ("alt", quoted), ("hero", "true"), ("hidden", "false"), ("relative", "false")]
    } else if toml {
      if let images = value(post, "images"), !images.hasSuffix("]") || images.contains(",") {
        throw Failure("Review the existing image list in Source before replacing it.")
      }
      fields = [("images", "[\"\(path)\"]")]
    } else {
      fields = [(kind.field, "\"\(path)\""), (kind.field + "Alt", quoted)]
    }
    let separator = toml ? " = " : ": "
    for (key, val) in fields {
      let line = key + separator + val
      if let index = (start..<stop).first(where: {
        lines[$0].range(of: "^" + key + (toml ? "\\s*=" : "\\s*:"), options: .regularExpression) != nil
      }) {
        if index + 1 < stop && lines[index + 1].hasPrefix(" ") {
          throw Failure("Use Source to edit multiline image fields.")
        }
        lines[index] = line
      } else {
        lines.insert(line, at: stop)
        stop += 1
      }
    }
    return (lines.joined(separator: nl) + post.body, (toml ? "static" : "public") + path)
  }

  static func local(_ path: String, site: Site) -> URL? {
    guard path.hasPrefix("/"), !path.contains("..") else { return nil }
    let root = site.repo.resolvingSymlinksInPath()
    let file = root.appendingPathComponent((site.personal ? "static" : "public") + path)
      .standardizedFileURL.resolvingSymlinksInPath()
    guard file.path.hasPrefix(root.path + "/"), ["jpg","jpeg","png","webp"].contains(file.pathExtension.lowercased()),
      FileManager.default.fileExists(atPath: file.path) else { return nil }
    return file
  }
}

extension Model {
  var pendingArtwork: [String: UUID] { approvedArtwork(draft, post) }
  func approvedArtwork(_ draft: Draft, _ post: Post) -> [String: UUID] {
    guard let images = draft.artwork else { return [:] }
    let prefix = site.personal ? "static" : "public"
    return images.filter { path, id in
      path.hasPrefix(prefix + "/") && path.hasSuffix("fold-" + id.uuidString.lowercased() + ".jpg")
        && post.text.contains(String(path.dropFirst(prefix.count)))
    }
  }
  func applyArtwork(_ bytes: Data, kind: ArtKind, alt: String) throws {
    guard !busy, !conflict, save(true) else { throw Failure("Finish the current edit or resolve the conflict first.") }
    let id = UUID()
    let (text, path) = try PostArt.update(post, site: site, kind: kind, id: id, alt: alt)
    let file = store.artURL(id)
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(),
      withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try bytes.write(to: file, options: .atomic)
    draft.artwork = (draft.artwork ?? [:]).merging([path: id]) { _, new in new }
    prepared.artwork[path] = file
    edit(text)
    prefix = post.meta
    guard save(true) else { throw Failure("Unable to save artwork to the draft.") }
    analyze()
  }
}

struct ArtworkPanel: View {
  @ObservedObject var m: Model
  @Environment(\.dismiss) var dismiss
  @State private var kind: ArtKind
  @State private var alt = ""
  @State private var result: Data?
  @State private var problem = ""
  @State private var existing: [ArtKind: NSImage] = [:]
  @AppStorage("folioLook") private var look = Look.midnight
  init(m: Model, initial: ArtKind) { self.m = m; _kind = State(initialValue: initial) }
  private var sharedCover: Bool { m.site.personal && PostArt.path(m.post, .hero) != nil }
  private func load() {
    for k in ArtKind.allCases {
      guard let path = PostArt.path(m.post, k) else { continue }
      let local = m.pendingArtwork[(m.site.personal ? "static" : "public") + path].map(m.store.artURL)
      if let url = local ?? PostArt.local(path, site: m.site) {
        existing[k] = NSImage(contentsOf: url)
      }
    }
  }
  private func choose() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.png, .jpeg, .webP]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    do { result = try kind.crop(Data(contentsOf: url)); problem = "" }
    catch { problem = error.localizedDescription }
  }
  private func export(_ bytes: Data) {
    let panel = NSSavePanel()
    panel.allowedContentTypes = [.jpeg]
    panel.nameFieldStringValue = kind.rawValue.lowercased() + ".jpg"
    if panel.runModal() == .OK, let file = panel.url {
      do { try bytes.write(to: file, options: .atomic) } catch { problem = error.localizedDescription }
    }
  }
  #if VISUAL_TESTS
  static func review(_ model: Model, image: Data) -> Self {
    var panel = Self(m: model, initial: .social)
    panel._result = State(initialValue: image)
    panel._alt = State(initialValue: "A draft in Fold with sentence and adverb highlights.")
    return panel
  }
  #endif
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text("Post images").font(.title2.bold())
        Spacer()
        Picker("Image", selection: $kind) {
          ForEach(ArtKind.allCases) { k in Text(k == .hero ? "Hero" : "Social / OG").tag(k) }
        }.labelsHidden().pickerStyle(.segmented).fixedSize().disabled(result != nil)
      }
      ZStack {
        RoundedRectangle(cornerRadius: 10).fill(look.rail)
        if let image = result.flatMap({ NSImage(data: $0) }) ?? existing[kind] {
          Image(nsImage: image).resizable().scaledToFit()
        } else {
          Label("No custom image", systemImage: "photo").foregroundStyle(look.subtle)
        }
      }.frame(height: 190).frame(maxWidth: .infinity).clipShape(RoundedRectangle(cornerRadius: 10))
      HStack {
        Text(result == nil ? m.site.name : "Proposed crop").lineLimit(1)
        Spacer()
        Text(kind.size + "  ·  JPEG").monospacedDigit()
      }.font(.caption).foregroundStyle(look.subtle)
      if let result {
        TextField("Describe the image for screen readers", text: $alt)
        if m.site.personal {
          Text(kind == .hero ? "Hugo also uses this cover for social previews." :
            sharedCover ? "Your Hugo cover controls social sharing. Export this card or change the hero." :
            "Hugo uses the images list for sharing when there’s no cover.").font(.callout)
        } else if m.site.growth && kind == .hero {
          Text("Updates heroImage and its alt text. Growth Circuit controls where the cover appears.").font(.callout)
        }
        HStack {
          Button("Discard") { self.result = nil; problem = ""; alt = "" }
          Button("Export…") { export(result) }
          Button("Apply to draft") {
            do { try m.applyArtwork(result, kind: kind, alt: alt); dismiss() }
            catch { problem = error.localizedDescription }
          }.buttonStyle(.foldPrimary)
            .disabled(alt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
              (sharedCover && kind == .social) || !(m.site.personal || m.site.growth))
        }
      } else {
        Label("Choose a finished image to preview its crop and add it to this draft.",systemImage:"photo")
          .padding(.vertical,18)
      }
      if !problem.isEmpty { Text(problem).font(.callout).foregroundStyle(.orange).lineLimit(3) }
      if result == nil {
        HStack {
          Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
          Spacer()
          Button("Import…") { choose() }.buttonStyle(.foldPrimary)
        }
      }
    }.padding(22).frame(width: 560).background(look.canvas).foregroundStyle(look.text)

      .onAppear { load() }
  }
}
