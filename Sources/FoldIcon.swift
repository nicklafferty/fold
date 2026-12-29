import AppKit

enum FoldIcon: String, CaseIterable {
  case midnight = "Midnight"
  case paper = "Paper"
  case studio = "Studio"
  // Original folded F, in a 320-point coordinate system with the origin at the top left.
  private func color(_ n: Int) -> CGColor {
    CGColor(
      red: CGFloat(n >> 16) / 255, green: CGFloat(n >> 8 & 255) / 255, blue: CGFloat(n & 255) / 255,
      alpha: 1)
  }
  func image(_ pixels: Int, tile: Bool = true, ribbonLayer: Int? = nil) -> CGImage {
    let finish = self
    func tones(_ midnight: [Int], _ paper: [Int], _ studio: [Int]) -> [Int] {
      switch finish {
      case .midnight: return midnight
      case .paper: return paper
      case .studio: return studio
      }
    }
    let space = CGColorSpaceCreateDeviceRGB()
    let c = CGContext(
      data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(pixels) / (tile ? 390 : 320)
    c.translateBy(x: 0, y: CGFloat(pixels))
    c.scaleBy(x: scale, y: -scale)
    var layer = 0
    func paint(_ palette: [Int], _ x: CGFloat, _ y: CGFloat, _ x2: CGFloat, _ y2: CGFloat) {
      if !tile {
        defer { layer += 1 }
        if let ribbonLayer, ribbonLayer != layer { c.beginPath(); return }
      }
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
    func curve(
      _ ax: CGFloat, _ ay: CGFloat, _ bx: CGFloat, _ by: CGFloat, _ x: CGFloat, _ y: CGFloat
    ) {
      c.addCurve(
        to: CGPoint(x: x, y: y), control1: CGPoint(x: ax, y: ay), control2: CGPoint(x: bx, y: by))
    }
    if tile {
      c.translateBy(x: 35, y: 35)
      let path = CGPath(
        roundedRect: CGRect(x: 0, y: 0, width: 320, height: 320), cornerWidth: 71, cornerHeight: 71,
        transform: nil)
      c.saveGState()
      c.setShadow(
        offset: CGSize(width: 0, height: -5), blur: 7, color: CGColor(gray: 0, alpha: 0.36))
      c.addPath(path)
      c.setFillColor(color(0x15151c))
      c.fillPath()
      c.restoreGState()
      c.addPath(path)
      paint(
        tones(
          [0x20202b, 0x15151f, 0x101018], [0xfffef9, 0xf9f2e2, 0xe9dac1],
          [0xffffff, 0xf3f7ff, 0xd4dfef]), 0, 0, 280, 320)
      c.addPath(path)
      c.setStrokeColor(color(finish == .midnight ? 0x343441 : 0xffffff))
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
    paint(
      tones(
        [0x554199, 0x9076dc, 0xc1b2ff], [0x672410, 0xb84e26, 0xe88550],
        [0x0a2879, 0x245dcb, 0x689eff]), 115, 217, 129, 280)
    start(67, 145)
    curve(62, 164, 70, 174, 95, 185)
    line(134, 201)
    line(186, 158)
    line(102, 122)
    paint(
      tones(
        [0x8066d6, 0x55419e, 0x372979], [0xbc542b, 0x87351a, 0x542110],
        [0x3774dd, 0x163e9f, 0x081f62]), 65, 172, 173, 140)
    start(66, 151)
    line(78, 105)
    curve(85, 77, 103, 65, 133, 61)
    line(237, 48)
    curve(257, 46, 269, 59, 264, 79)
    curve(260, 97, 248, 107, 228, 110)
    line(143, 121)
    curve(105, 126, 77, 134, 66, 151)
    paint(
      tones(
        [0xe0d9ff, 0xc2b6ff, 0xa095fc], [0xf19762, 0xc15b30, 0x994426],
        [0x72adff, 0x3678ec, 0x2054ba]), 76, 94, 247, 62)
    start(89, 255)
    line(91, 219)
    curve(93, 179, 112, 163, 149, 157)
    line(214, 147)
    curve(229, 145, 237, 152, 233, 166)
    line(229, 181)
    curve(225, 196, 218, 203, 200, 206)
    line(158, 213)
    curve(121, 219, 95, 232, 89, 255)
    paint(
      tones(
        [0xd8ccff, 0xb7a8ff, 0x9d89f4], [0xea8851, 0xba5127, 0x963815],
        [0x5a96ff, 0x3068dd, 0x1b46ae]), 98, 201, 238, 164)
    return c.makeImage()!
  }
}
