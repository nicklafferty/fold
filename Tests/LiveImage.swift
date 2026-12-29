import AppKit

// Opt in with FOLD_LIVE_IMAGE=1 ./test.sh. Sends only this synthetic graph to Codex.
@main struct LiveImage {
  @MainActor static func main() async throws {
    setbuf(stdout,nil)
    _ = NSApplication.shared
    let root = PreviewWorkspace.temporary()
    defer { try? FileManager.default.removeItem(at: root) }
    let m = Model()
    m.site = Site.all[0]
    m.store = Store(root:root)
    let md = "![Quarterly data](/uploads/example.png)"
    let post = Post("content/blog/example.md","+++\ntitle = \"Example\"\n+++\n\(md)\n\nSecond chart\n\n\(md)")
    m.open(post)
    let quote = Quote(text:md,range:(post.body as NSString).range(of:md,options:.backwards))
    let prompt = "Change only the headline of this graph from ‘Weekly reports’ to ‘Quarterly reports’. Leave all four bars, values and quarter labels exactly as shown."
    precondition(ImageIntent.matches(prompt,imageOnly:true))
    let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:1200,pixelsHigh:800,bitsPerSample:8,
      samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)
    NSColor.white.setFill()
    NSRect(x:0,y:0,width:1200,height:800).fill()
    func label(_ text:String,_ x:Int,_ y:Int,_ size:CGFloat) {
      (text as NSString).draw(at:NSPoint(x:x,y:y),withAttributes:[.font:NSFont.boldSystemFont(ofSize:size),.foregroundColor:NSColor.black])
    }
    label("Weekly reports",80,660,64)
    for (i,value) in [20,40,30,50].enumerated() {
      let x = 120 + 260*i
      NSColor(srgbRed:0.39,green:0.29,blue:0.75,alpha:1).setFill()
      NSRect(x:x,y:120,width:180,height:value*9).fill()
      label("Q\(i+1)",x+59,54,38)
      label(String(value),x+64,134+value*9,40)
    }
    NSGraphicsContext.restoreGraphicsState()
    let path = "/uploads/example.png"
    let source = try testPNG(rep)
    let image = ChatImage(id:"static"+path,data:source,markdownPath:path)
    let edit = try ImageEdit(image, quotes:[quote],model:m)
    let out = URL(fileURLWithPath:".build/live-image-"+UUID().uuidString)
    try FileManager.default.createDirectory(at:out,withIntermediateDirectories:true)
    try source.write(to:out.appendingPathComponent("before.png"))
    print("Test output",out.path)
    let start = Date()
    let job = StreamJob()
    let result = try await Task.detached {
      try ImageEdit.generate(image,prompt:prompt,engine:EngineChoice(),task:job)
    }.value
    print("Received",result.count,"bytes in",Int(Date().timeIntervalSince(start)),"seconds")
    if let bytes = job.artwork, let raw = PixelSize.read(bytes) {
      print("Codex returned",raw.label,"saved",PixelSize.read(result)!.label)
      try bytes.write(to:out.appendingPathComponent("raw.png"))
    }
    precondition(PixelSize.read(result) == PixelSize(width:1200,height:800))
    try result.write(to:out.appendingPathComponent("after.jpg"))
    precondition(m.post.body == post.body && m.pendingArtwork.isEmpty)
    try edit.apply(result,to:m)
    let expected = md + "\n\nSecond chart\n\n![Quarterly data](/uploads/fold-" + edit.id.uuidString.lowercased() + ".jpg)"
    let saved = try Data(contentsOf:m.store.artURL(edit.id))
    precondition(saved == result && m.pendingArtwork.count == 1 && m.post.body == expected)
    print("Preview isolation, targeted link and saved JPEG passed")
  }
  static func testPNG(_ rep:NSBitmapImageRep) throws -> Data {
    guard let png = rep.representation(using:.png,properties:[:]), let bytes = ChatImage.normalize(png)
    else { throw Failure("Could not make the test graph.") }
    return bytes
  }
}
