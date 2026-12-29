import Foundation
import ImageIO
import JavaScriptCore
import UniformTypeIdentifiers

struct PixelSize: Equatable, Sendable {
  let width, height: Int
  var label: String { "\(width) × \(height) px" }
  var supported: Bool {
    width > 0 && height > 0 && max(width,height) <= 16384 && width * height <= 24_000_000
  }

  static func read(_ data: Data) -> Self? {
    guard let src = CGImageSourceCreateWithData(data as CFData, nil),
          let properties = CGImageSourceCopyPropertiesAtIndex(src,0,nil) as? [CFString:Any],
          let w = properties[kCGImagePropertyPixelWidth] as? Int,
          let h = properties[kCGImagePropertyPixelHeight] as? Int, w > 0, h > 0 else { return nil }
    let orientation = properties[kCGImagePropertyOrientation] as? Int ?? 1
    return (5...8).contains(orientation) ? Self(width:h,height:w) : Self(width:w,height:h)
  }
}

struct ChatImage: Identifiable, Sendable {
  let id: String
  let data: Data
  var markdownPath: String = ""
  // Capture the oriented file dimensions before the attachment is reduced for chat.
  var sourceSize: PixelSize?
  var pixels: PixelSize? { sourceSize ?? PixelSize.read(data) }
  var name: String { (id as NSString).lastPathComponent }

  static func paths(_ quotes: [Quote]) -> [String] {
    guard let url = Bundle.main.url(forResource: "marked.min", withExtension: "js"),
      let lib = try? String(contentsOf: url, encoding: .utf8), let js = JSContext() else { return [] }
    js.evaluateScript(lib)
    js.setObject(quotes.map(\.text), forKeyedSubscript: "quotes" as NSString)
    let code = """
      const paths = new Set();
      for (const q of quotes) {
        marked.walkTokens(marked.lexer(q), t => {
          if (t.type === 'image' && t.href) paths.add(t.href);
        });
      }
      Array.from(paths)
      """
    return js.evaluateScript(code)?.toArray() as? [String] ?? []
  }

  // Only read regular, versioned files from the same Git snapshot as the article.
  // Never follow a symlink, make an HTTP request or read arbitrary working-tree files.
  static func load(_ path: String, site: Site, post: String) -> ChatImage? {
    guard path.utf8.count <= 2048, let parts = URLComponents(string: path),
      parts.scheme == nil || ["https", "http"].contains(parts.scheme?.lowercased() ?? ""),
      parts.host == nil || (site.personal && ["nicklafferty.com","www.nicklafferty.com"].contains(parts.host))
        || (site.growth && ["growthcircuit.club","www.growthcircuit.club"].contains(parts.host))
    else { return nil }
    let file = parts.path
    guard !file.contains("\\"), !file.contains("\0"),
      ["png","jpg","jpeg","webp","gif"].contains((file as NSString).pathExtension.lowercased())
    else { return nil }
    var candidates = [String]()
    if !file.hasPrefix("/") {
      let folder = (post as NSString).deletingLastPathComponent
      let relative = ((folder as NSString).appendingPathComponent(file) as NSString).standardizingPath
      candidates.append(relative)
    }
    let relative = String(file.drop(while: { $0 == "/" }))
    for base in site.growth ? ["public/","static/",""] : ["static/","public/",""] {
      candidates.append(base + relative)
    }
    let git = Git(site)
    for candidate in candidates where !candidate.hasPrefix("/") && !candidate.split(separator: "/").contains(where: { $0 == ".." || $0.hasPrefix(".") }) {
      guard let listing = try? git.run(["--literal-pathspecs","ls-tree","-lz",git.ref,"--",candidate]),
        let tab = listing.firstIndex(of: "\t"), listing[listing.index(after: tab)...] == candidate + "\0" else { continue }
      let fields = listing[..<tab].split(separator: " ")
      guard fields.count == 4, ["100644","100755"].contains(fields[0]), fields[1] == "blob",
        let size = Int(fields[3]), size <= 16_000_000,
        let bytes = try? git.bytes(["cat-file","blob",String(fields[2])]),
        let png = normalize(bytes) else { continue }
      return ChatImage(id: candidate, data: png, markdownPath: path, sourceSize: PixelSize.read(bytes))
    }
    return nil
  }

  static func normalize(_ bytes: Data) -> Data? {
    guard let source = CGImageSourceCreateWithData(bytes as CFData, nil),
      let type = CGImageSourceGetType(source) as String?,
      [UTType.png, .jpeg, .webP, .gif].contains(where: { $0.identifier == type }) else { return nil }
    for limit in [1800, 1100] {
      guard let frame = CGImageSourceCreateThumbnailAtIndex(source, 0, [
        kCGImageSourceCreateThumbnailFromImageAlways: true,
        kCGImageSourceCreateThumbnailWithTransform: true,
        kCGImageSourceThumbnailMaxPixelSize: limit
      ] as CFDictionary) else { return nil }
      let data = NSMutableData()
      guard let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { return nil }
      CGImageDestinationAddImage(destination, frame, nil)
      if CGImageDestinationFinalize(destination), data.length <= 3_500_000 { return data as Data }
    }
    return nil
  }
}

struct ChatAttachments: Sendable {
  var ids: [UUID] = []
  var photos: [ChatImage] = []
  var skipped = 0
  static func prepare(_ quotes: [Quote], site: Site, post: String, pending: [String:URL] = [:]) -> Self {
    let paths = ChatImage.paths(quotes)
    var result = Self(ids: quotes.map(\.id))
    var seen = Set<String>()
    for (i, path) in paths.enumerated() {
      let localKey = (site.personal ? "static" : "public") + path
      guard i < 12, result.photos.count < 4 else { result.skipped += 1; continue }
      if let url = pending[localKey], let bytes = try? Data(contentsOf:url), let png = ChatImage.normalize(bytes) {
        result.photos.append(ChatImage(id:localKey,data:png,markdownPath:path,sourceSize:PixelSize.read(bytes)))
        continue
      }
      guard let photo = ChatImage.load(path, site: site, post: post)
      else { result.skipped += 1; continue }
      if seen.insert(photo.id).inserted { result.photos.append(photo) }
    }
    return result
  }
}
