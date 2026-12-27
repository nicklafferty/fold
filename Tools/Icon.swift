import AppKit

// Original folded F, in a 320-point coordinate system with the origin at the top left.
func color(_ n: Int) -> CGColor {
  CGColor(
    red: CGFloat(n >> 16) / 255, green: CGFloat(n >> 8 & 255) / 255, blue: CGFloat(n & 255) / 255,
    alpha: 1)
}
func draw(_ pixels: Int, _ file: String, tile: Bool = true) throws {
  let space = CGColorSpaceCreateDeviceRGB()
  let c = CGContext(
    data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
  let scale = CGFloat(pixels) / (tile ? 390 : 320)
  c.translateBy(x: 0, y: CGFloat(pixels))
  c.scaleBy(x: scale, y: -scale)
  func paint(_ palette: [Int], _ x: CGFloat, _ y: CGFloat, _ x2: CGFloat, _ y2: CGFloat) {
    c.saveGState()
    c.closePath()
    c.clip()
    let fill = CGGradient(
      colorsSpace: space, colors: palette.map(color) as CFArray, locations: nil)!
    c.drawLinearGradient(
      fill, start: CGPoint(x: x, y: y), end: CGPoint(x: x2, y: y2),
      options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    c.restoreGState()
  }
  func start(_ x: CGFloat, _ y: CGFloat) { c.move(to: CGPoint(x: x, y: y)) }
  func line(_ x: CGFloat, _ y: CGFloat) { c.addLine(to: CGPoint(x: x, y: y)) }
  func curve(_ ax: CGFloat, _ ay: CGFloat, _ bx: CGFloat, _ by: CGFloat, _ x: CGFloat, _ y: CGFloat)
  {
    c.addCurve(
      to: CGPoint(x: x, y: y), control1: CGPoint(x: ax, y: ay), control2: CGPoint(x: bx, y: by))
  }
  if tile {
    c.translateBy(x: 35, y: 35)
    let path = CGPath(
      roundedRect: CGRect(x: 0, y: 0, width: 320, height: 320), cornerWidth: 71, cornerHeight: 71,
      transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -5), blur: 7, color: CGColor(gray: 0, alpha: 0.36))
    c.addPath(path)
    c.setFillColor(color(0x15151c))
    c.fillPath()
    c.restoreGState()
    c.addPath(path)
    paint([0x20202b, 0x15151f, 0x101018], 0, 0, 280, 320)
    c.addPath(path)
    c.setStrokeColor(color(0x343441))
    c.setLineWidth(0.8)
    c.strokePath()
  } else {
    c.translateBy(x: -42, y: -49)
    c.scaleBy(x: 1.22, y: 1.22)
  }
  start(88, 286)
  line(91, 227)
  line(149, 209)
  line(147, 246)
  curve(146, 259, 138, 264, 126, 270)
  line(95, 285)
  curve(92, 286, 90, 286, 88, 286)
  paint([0x554199, 0x9076dc, 0xc1b2ff], 115, 217, 129, 280)
  start(67, 145)
  curve(62, 164, 70, 174, 95, 185)
  line(134, 201)
  line(186, 158)
  line(102, 122)
  paint([0x8066d6, 0x55419e, 0x372979], 65, 172, 173, 140)
  start(66, 151)
  line(78, 105)
  curve(85, 77, 103, 65, 133, 61)
  line(237, 48)
  curve(257, 46, 269, 59, 264, 79)
  curve(260, 97, 248, 107, 228, 110)
  line(143, 121)
  curve(105, 126, 77, 134, 66, 151)
  paint([0xe0d9ff, 0xc2b6ff, 0xa095fc], 76, 94, 247, 62)
  start(89, 255)
  line(91, 219)
  curve(93, 179, 112, 163, 149, 157)
  line(214, 147)
  curve(229, 145, 237, 152, 233, 166)
  line(229, 181)
  curve(225, 196, 218, 203, 200, 206)
  line(158, 213)
  curve(121, 219, 95, 232, 89, 255)
  paint([0xd8ccff, 0xb7a8ff, 0x9d89f4], 98, 201, 238, 164)
  let rep = NSBitmapImageRep(cgImage: c.makeImage()!)
  try rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: file))
}
let folder = CommandLine.arguments[1]
for size in [16, 32, 128, 256, 512] {
  let name = folder + "/icon_\(size)x\(size)"
  try draw(size, name + ".png")
  try draw(size * 2, name + "@2x.png")
}
try draw(512, "Previews/Folio-09.png")
try draw(128, "Resources/FolioMark.png", tile: false)
