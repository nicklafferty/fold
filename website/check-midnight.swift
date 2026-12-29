import AppKit

// Sample the actual pixels so a Paper capture cannot pass by filename alone.
// Match Midnight canvas and rail colors, allowing for display color profiles.
for path in CommandLine.arguments.dropFirst() {
  guard let data = try? Data(contentsOf: URL(fileURLWithPath:path)), let image = NSBitmapImageRep(data:data) else {
    fputs("Unreadable screenshot: \(path)\n", stderr)
    exit(1)
  }
  var matches = 0
  for y in 0..<40 {
    for x in 0..<40 {
      let px = (2*x+1)*image.pixelsWide/80
      let py = (2*y+1)*image.pixelsHigh/80
      guard let color = image.colorAt(x:px,y:py)?.usingColorSpace(.genericRGB),
            color.alphaComponent > 0.9 else { continue }
      let rgb = [color.redComponent, color.greenComponent, color.blueComponent].map { Int($0 * 255) }
      if [[27,28,34], [21,22,26]].contains(where: { tone in
        zip(rgb,tone).allSatisfy { abs($0 - $1) <= 6 }
      }) { matches += 1 }
    }
  }
  guard matches >= 320 else {
    fputs("Recapture \(path) using Fold’s Midnight theme.\n", stderr)
    exit(1)
  }
}
