import SwiftUI

struct PostTitle: View {
  let post: Post
  let site: Site
  let color: Color
  @State private var copied: UUID?

  static func address(_ post: Post, site: Site) -> URL? {
    guard !site.offline, !post.path.isEmpty else { return nil }
    let origin =
      site.personal ? "https://nicklafferty.com" : site.growth ? "https://growthcircuit.club" : nil
    for key in ["url", "permalink"] {
      guard let value = LinkPlan.field(key, post), !value.isEmpty else { continue }
      if let url = URL(string: value), ["https", "http"].contains(url.scheme?.lowercased() ?? ""),
        url.host != nil, url.user == nil, url.password == nil
      {
        return url
      }
      guard let origin, value.hasPrefix("/"), !value.hasPrefix("//") else { return nil }
      return URL(string: origin + value)
    }
    guard let origin else { return nil }
    var path = LinkPlan.route(site, post)
    if site.personal {
      path = path.lowercased().replacingOccurrences(of: " ", with: "-")
        .replacingOccurrences(of: "'", with: "")
    }
    guard !path.isEmpty, !path.contains("//"), !path.contains("..") else { return nil }
    return URL(string: origin + path)
  }

  @MainActor static func copy(_ url: URL, to board: NSPasteboard) -> Bool {
    board.clearContents()
    return board.setString(url.absoluteString, forType: .string)
  }

  var body: some View {
    let url = Self.address(post, site: site)
    let label = Text(verbatim: post.title).font(.system(size: 13, weight: .medium))
      .foregroundStyle(color).lineLimit(1).truncationMode(.tail).padding(.horizontal, 8)
    if let url {
      Button {
        if Self.copy(url, to: .general) { copied = UUID() }
      } label: {
        label.opacity(copied == nil ? 1 : 0).overlay {
          if copied != nil { Label("Copied", systemImage: "checkmark").font(.caption).fixedSize() }
        }.frame(height: 30).contentShape(Rectangle())
      }.buttonStyle(.plain).actionPointer()
        .help(post.title + "\nCopy " + url.absoluteString)
        .accessibilityLabel("Copy post URL, " + post.title)
        .task(id: copied) {
          guard copied != nil else { return }
          do { try await Task.sleep(for: .seconds(1.2)) } catch { return }
          copied = nil
        }.onChange(of: url) { copied = nil }
    } else {
      label.help(post.title).accessibilityLabel("Current post, " + post.title)
    }
  }
}
