import AppKit

extension FoldIcon {
  @MainActor func applyToDock() {
    let image = self == .midnight ? nil : NSImage(cgImage: self.image(1024), size: NSSize(width: 512, height: 512))
    // Finder supplies the pinned icon before launch and after quit. The running
    // icon also works when the app is translocated or installed read-only.
    persist(image, at: Bundle.main.bundleURL, defaults: .standard)
    NSApp.applicationIconImage = image
  }

  @MainActor func persist(_ image: NSImage?, at app: URL, defaults: UserDefaults) {
    let fm = FileManager.default
    guard app.isFileURL, app.pathExtension == "app", !app.path.contains("/AppTranslocation/"),
      (try? fm.attributesOfItem(atPath: app.path)[.ownerAccountID] as? NSNumber)?.uint32Value == getuid()
    else { return }

    // Finder stores a custom folder icon in Icon followed by a carriage return.
    // Only replace icons we installed. A fresh app update has no icon file yet.
    let file = app.appendingPathComponent("Icon\r")
    let key = "fold.dockIcon.v1"
    func stamp() -> String? {
      guard let info = try? fm.attributesOfItem(atPath: file.path),
        let inode = info[.systemFileNumber] as? NSNumber, let date = info[.modificationDate] as? Date
      else { return nil }
      return "\(inode)-\(date.timeIntervalSince1970)"
    }
    if fm.fileExists(atPath: file.path) {
      guard let current = stamp(), let saved = defaults.dictionary(forKey: key),
        saved["stamp"] as? String == current, saved["theme"] as? String != rawValue
      else { return }
    } else if self == .midnight { return }

    guard NSWorkspace.shared.setIcon(image, forFile: app.path, options: []) else { return }
    if let current = stamp(), self != .midnight {
      defaults.set(["stamp": current, "theme": rawValue], forKey: key)
    } else {
      defaults.removeObject(forKey: key)
    }
  }
}
