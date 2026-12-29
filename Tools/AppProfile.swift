import SwiftUI

@main struct AppProfile {
  @MainActor static func main() async throws {
    _ = NSApplication.shared
    setbuf(stdout,nil)
    let folder = PreviewWorkspace.temporary()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes: [.posixPermissions:0o700])
    defer { try? FileManager.default.removeItem(at:folder) }
    let m = Model(), site = Site.all[0]
    m.store = Store(root:folder)
    m.sites = [site]
    let w = NSWindow(contentRect:NSRect(x:0,y:0,width:1280,height:820),styleMask:.borderless,backing:.buffered,defer:false)
    let view = NSHostingView(rootView:Desk(m:m))
    func flush() { view.layoutSubtreeIfNeeded(); w.displayIfNeeded(); CATransaction.flush() }
    func ms(_ date:Date) -> Double { Date().timeIntervalSince(date)*1000 }
    func report(_ name:String,_ list:[Double]) {
      let v=list.sorted()
      print(name,v.count,"median",v[v.count/2],"p95",v[Int(Double(v.count-1)*0.95)])
    }
    let start = Date()
    w.contentView=view
    w.orderBack(nil)
    m.load(site)
    while m.busy || m.editor == nil {
      if ms(start)>10000 {throw Failure("Editor failed to mount")}
      try await Task.sleep(for:.milliseconds(2))
    }
    flush()
    print("window to first editor",ms(start))
    let posts = m.posts.filter {site.isArticle($0.path)}
    let longest = posts.max{$0.body.utf8.count<$1.body.utf8.count}!
    var opens=[Double](), keys=[Double](), saves=[Double]()
    let initial = DeciderStatus.footprint(getpid())!
    for p in posts.prefix(50) {
      let t=Date()
      m.open(p)
      flush()
      opens.append(ms(t))
      try await Task.sleep(for:.milliseconds(32))
    }
    report("switch",opens)
    print("footprint before / after 50 opens",initial,DeciderStatus.footprint(getpid())!, "threads",m.threads.count)
    m.open(longest)
    try await Task.sleep(for:.milliseconds(200))
    let editor=m.editor!
    precondition(editor.string == longest.body)
    for i in 1...60 {
      let t=Date()
      editor.insertText("x",replacementRange:NSRange(location:editor.string.utf16.count,length:0))
      flush()
      keys.append(ms(t))
      if i%3 == 0 {
        let checkpoint=Date()
        precondition(m.save(true))
        flush()
        saves.append(ms(checkpoint))
        try await Task.sleep(for:.milliseconds(70))
      }
      try await Task.sleep(for:.milliseconds(15))
    }
    report("key",keys)
    report("save",saves)
    try await Task.sleep(for:.milliseconds(600))
    let revisions=try m.store.history()
    precondition(revisions.count==20 && m.post.body==longest.body+String(repeating:"x",count:60))
    print("footprint end",DeciderStatus.footprint(getpid())!)
    w.orderOut(nil)
    w.contentView=nil
  }
}
