import AppKit
func draw(_ pixels: Int, _ file: String, tile: Bool = true, finish: FoldIcon = .midnight) throws {
  let rep = NSBitmapImageRep(cgImage: finish.image(pixels, tile: tile))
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

for finish in [FoldIcon.paper, .studio] {
  let directory = "website/public/" + finish.rawValue.lowercased()
  try FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
  try draw(128, directory + "/fold.png", tile: false, finish: finish)
}
