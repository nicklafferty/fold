import JavaScriptCore
import SwiftUI
import UniformTypeIdentifiers
import WebKit

enum Mark: Int, CaseIterable {
  case long, passive, adverb, filler, tells
  var name: String { ["Long sentence", "Possible passive", "Adverb", "Filler", "AI tells"][rawValue] }
  var rule: String? {
    if self == .tells { return nil }
    return [
      #"[^.!?\n]+"#,
      #"(?i)\b(?:am|are|is|was|were|be|been|being)\s+(?:\w+ed|written|made|built|given|seen|done|taken|sent|shown|known)\b"#,
      #"(?i)\b(?!(?:only|family|early|friendly|likely|monthly|weekly|daily|reply|apply|supply|comply|imply|multiply|butterfly|assembly|holly|molly|polly|sally|kelly|emily|lilly|billy|dolly|kimberly|beverly)\b)[a-z]{3,}ly\b"#,
      #"(?i)\b(?:very|really|just|in order to|kind of|sort of|a little bit|quite)\b"#,
    ][rawValue]
  }
}
struct Analysis {
  var words = 0
  var marks: [Mark: [NSRange]] = [:]
  private var detected = [VoiceCleanup.Hit]()
  private var customPhrases: Set<String>?
  var tells = [VoiceCleanup.Hit]()
  mutating func filterTells(in body: String, keeping kept: Set<String>?, custom: Set<String>? = nil) {
    if custom != customPhrases {
      customPhrases = custom
      detected = VoiceCleanup.scan(body, custom: VoiceCleanup.customMatcher(custom))
    }
    tells = VoiceCleanup.filtered(detected, in: body, keeping: kept)
    marks[.tells] = tells.map(\.range)
  }
  static let rules = Mark.allCases.map { $0.rule.map { try! NSRegularExpression(pattern: $0) } }
  static let ignore = try! NSRegularExpression(
    pattern: "(?ms)^```.*?^```[^\\n]*|^#+ [^\\n]*|`[^`\\n]*`|(?i:https?://|www\\.)[^\\s)]+|\\]\\(\\s*<?[^\\s)>]+|(?<![\\w:])(?:\\.{1,2})?/[^\\s)]+")
  init(_ s: String, custom: Set<String>? = nil) {
    let ns = s as NSString
    let range = NSRange(location: 0, length: ns.length)
    let skip = Self.ignore.matches(in: s, range: range).map { $0.range }
    words = s.split(whereSeparator: { $0.isWhitespace }).count
    for mark in Mark.allCases {
      guard let rule = Self.rules[mark.rawValue] else {
        customPhrases = custom
        detected = VoiceCleanup.scan(s, custom: VoiceCleanup.customMatcher(custom))
        filterTells(in: s, keeping: nil, custom: custom)
        continue
      }
      var cursor = 0
      marks[mark] = rule.matches(in: s, range: range).compactMap {
        let r = $0.range
        while cursor < skip.count && NSMaxRange(skip[cursor]) <= r.location { cursor += 1 }
        if cursor < skip.count, skip[cursor].location <= r.location, NSMaxRange(skip[cursor]) >= NSMaxRange(r) {
          return nil
        }
        if mark == .long
          && ns.substring(with: r).split(whereSeparator: { $0.isWhitespace }).count < 25
        {
          return nil
        }
        return r
      }
    }
  }
}

func face(_ size: CGFloat, bold: Bool = false) -> NSFont {
  let f = NSFont(name: "InterVariable", size: size) ?? NSFont.systemFont(ofSize: size)
  return bold ? NSFontManager.shared.convert(f, toHaveTrait: .boldFontMask) : f
}

// AppKit fills the whole line fragment, including the space below the text.
// Keep the sentence tint there, but stop word fills at the underline.
final class WritingLayoutManager: NSLayoutManager {
  var sentenceTint: NSColor?
  var wordColors: [NSColor] = []
  override func fillBackgroundRectArray(
    _ rectArray: UnsafePointer<NSRect>, count rectCount: Int,
    forCharacterRange charRange: NSRange, color: NSColor
  ) {
    guard rectCount > 0, charRange.length > 0,
      wordColors.contains(color)
    else {
      super.fillBackgroundRectArray(rectArray, count: rectCount, forCharacterRange: charRange, color: color)
      return
    }
    let underlined = temporaryAttribute(
      .underlineStyle, atCharacterIndex: charRange.location, effectiveRange: nil) != nil
    if underlined, let sentenceTint {
      // AppKit uses the current fill color when painting the supplied rectangles.
      sentenceTint.setFill()
      super.fillBackgroundRectArray(rectArray, count: rectCount, forCharacterRange: charRange, color: sentenceTint)
      color.setFill()
    }
    let glyph = glyphIndexForCharacter(at: charRange.location)
    let height = location(forGlyphAt: glyph).y + (underlined ? 2 : 3)
    for index in 0..<rectCount {
      var rect = rectArray[index]
      rect.size.height = min(rect.height, height)
      super.fillBackgroundRectArray(&rect, count: 1, forCharacterRange: charRange, color: color)
    }
  }
}

// AppKit still interprets keys, including custom bindings, selection and input methods.
class WritingView: NSTextView {
  private var markScroll: Task<Void, Never>?
  private var markHalo: CAShapeLayer?
  private var markSelection: NSRange?
  private var normalSelection: [NSAttributedString.Key: Any]?

  func clearMarkFocus() {
    markScroll?.cancel()
    markScroll = nil
    markHalo?.removeFromSuperlayer()
    markHalo = nil
    markSelection = nil
    if let normalSelection {
      self.normalSelection = nil
      selectedTextAttributes = normalSelection
    }
  }

  func selectionMoved() {
    if let markSelection, selectedRange() != markSelection { clearMarkFocus() }
  }

  func focusMark(_ range: NSRange, mark: Mark, style: HighlightStyle) {
    guard range.length > 0, NSMaxRange(range) <= (string as NSString).length,
      let layout = layoutManager, let container = textContainer,
      let scroll = enclosingScrollView else { return }
    clearMarkFocus()
    stopGlide()
    window?.makeFirstResponder(self)
    let paint = style.color(mark)
    normalSelection = selectedTextAttributes
    selectedTextAttributes = [.backgroundColor: paint, .foregroundColor: style.ink(mark)]
    setSelectedRange(range)
    markSelection = range
    layout.ensureLayout(forCharacterRange: range)
    let glyphs = layout.glyphRange(forCharacterRange: range, actualCharacterRange: nil)
    let origin = textContainerOrigin
    let path = CGMutablePath()
    layout.enumerateEnclosingRects(forGlyphRange: glyphs, withinSelectedGlyphRange: glyphs, in: container) {
      rect, _ in
      let box = rect.offsetBy(dx: origin.x, dy: origin.y).insetBy(dx: -3, dy: -1)
      path.addRoundedRect(in: box, cornerWidth: 4, cornerHeight: 4)
    }
    guard !path.isEmpty else { return }
    let target = path.boundingBox
    let clip = scroll.contentView
    let viewport = clip.bounds
    let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    let y = Self.focusOffset(target, viewport: viewport, height: bounds.height)
    let distance = y - viewport.minY
    let duration = reduced || abs(distance) < 1 ? 0 : min(0.62, 0.32 + abs(distance) / max(1, viewport.height) * 0.07)
    if duration == 0 {
      if abs(distance) >= 1 { clip.scroll(to: NSPoint(x: viewport.minX, y: y)); scroll.reflectScrolledClipView(clip) }
    } else {
      // Follow the actual clip position so a wheel gesture or another jump can take over.
      markScroll = Task { @MainActor [weak self, weak scroll] in
        let start = CACurrentMediaTime()
        var last = viewport.minY
        while !Task.isCancelled, let self, let scroll, self.selectedRange() == range {
          let clip = scroll.contentView
          guard clip.bounds.size == viewport.size, abs(clip.bounds.minY - last) < 1 else { return }
          let t = min(1, (CACurrentMediaTime() - start) / duration)
          let offset = viewport.minY + distance * t * t * (3 - 2 * t)
          clip.scroll(to: NSPoint(x: viewport.minX, y: offset))
          scroll.reflectScrolledClipView(clip)
          last = clip.bounds.minY
          if t >= 1 { break }
          try? await Task.sleep(for: .milliseconds(16))
        }
      }
    }
    // Only the surround fades. Text stays at its original size and baseline.
    let halo = CAShapeLayer()
    halo.path = path
    halo.strokeColor = paint.cgColor
    halo.fillColor = nil
    halo.lineWidth = 4
    halo.opacity = reduced ? 0.55 : 0.28
    layer?.addSublayer(halo)
    markHalo = halo
    if !reduced {
      let fade = CAKeyframeAnimation(keyPath: "opacity")
      fade.values = [0, 0.85, 0.85, 0.28]
      fade.keyTimes = [0, 0.24, 0.46, 1]
      fade.duration = 1.45
      fade.beginTime = halo.convertTime(CACurrentMediaTime(), from: nil) + duration * 0.75
      fade.fillMode = .backwards
      halo.add(fade, forKey: "focus")
    }
  }

  static func focusOffset(_ target: NSRect, viewport: NSRect, height: CGFloat) -> CGFloat {
    if target.minY >= viewport.minY && target.maxY <= viewport.maxY { return viewport.minY }
    let room = max(0, viewport.height - target.height)
    return min(max(0, height - viewport.height), max(0, target.minY - min(room / 2, viewport.height * 0.35)))
  }

  private var glide: CALayer?
  private var savedInk: NSColor?
  private func stopGlide() {
    glide?.removeFromSuperlayer()
    glide = nil
    if let savedInk {
      insertionPointColor = savedInk
      self.savedInk = nil
    }
  }
  override func didChangeText() {
    super.didChangeText()
    // AppKit can paint the new glyphs before updating its cached insertion rect.
    if !hasMarkedText(), selectedRange().length == 0 {
      updateInsertionPointStateAndRestartTimer(true)
    }
  }

  override func setNeedsDisplay(_ rect: NSRect) {
    // Include the 1.5 pt end gap and 1.5 pt stroke when blinking or erasing
    // the caret. AppKit can invalidate as little as one point.
    var dirty = rect
    if !dirty.isEmpty { dirty.size.width += 3 }
    super.setNeedsDisplay(dirty)
  }

  // AppKit includes paragraph spacing in the insertion rect. Keep the ink
  // within the font's line and leave the text layout and hit testing alone.
  func writingCaret(in rect: NSRect) -> NSRect {
    guard !hasMarkedText(), rect.height > 0,
      let face = (typingAttributes[.font] as? NSFont) ?? font else { return rect }
    let height = min(rect.height, ceil(face.pointSize))
    let line = min(rect.height, ceil(face.ascender - face.descender))
    let index = selectedRange().location
    guard let text = textStorage?.mutableString else { return rect }
    let atEnd = index == text.length || (index < text.length && text.character(at: index) == 10)
    let gap: CGFloat = atEnd && index > 0 && text.character(at: index - 1) != 10 ? 1.5 : 0
    let scale = window?.backingScaleFactor ?? 1
    return NSRect(x: ((rect.minX + gap) * scale).rounded() / scale,
                  y: rect.minY + max(0, floor((line - height) / 2)),
                  width: 1.5, height: height)
  }

  override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
    super.drawInsertionPoint(in: writingCaret(in: rect), color: color, turnedOn: flag)
  }

  private func caretRect() -> NSRect? {
    guard let window, selectedRange().length == 0, selectedRanges.count == 1, !hasMarkedText()
    else { return nil }
    let screen = firstRect(forCharacterRange: selectedRange(), actualRange: nil)
    let rect = convert(window.convertFromScreen(screen), from: nil)
    guard rect.height > 0, visibleRect.contains(rect.origin) else { return nil }
    return writingCaret(in: NSRect(x: rect.minX, y: rect.minY, width: 2, height: rect.height))
  }
  override func performKeyEquivalent(with event: NSEvent) -> Bool {
    // Override Use Selection for Find only when the manuscript has focus.
    if window?.firstResponder === self,
       event.modifierFlags.intersection([.command, .shift, .control, .option]) == .command,
       event.charactersIgnoringModifiers?.lowercased() == "e",
       let model = (delegate as? Manuscript.Delegate)?.owner.model, model.editor === self {
      if !event.isARepeat { model.comparePassage() }
      return true
    }
    return super.performKeyEquivalent(with: event)
  }
  override func keyDown(with event: NSEvent) {
    clearMarkFocus()
    let animate =
      (123...126).contains(event.keyCode) && !event.modifierFlags.contains(.shift)
      && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    let previous = animate ? glide?.presentation()?.frame ?? caretRect() : nil
    let origin = visibleRect.origin
    stopGlide()
    super.keyDown(with: event)
    guard let previous, let next = caretRect(), origin == visibleRect.origin, let layer,
      window?.firstResponder === self
    else { return }
    let distance = hypot(previous.minX - next.minX, previous.minY - next.minY)
    guard distance > 3, distance < 480, abs(previous.minY - next.minY) < next.height * 2.5 else {
      return
    }
    let bar = CALayer()
    bar.frame = next
    bar.cornerRadius = next.width / 2
    bar.backgroundColor = insertionPointColor.cgColor
    savedInk = insertionPointColor
    insertionPointColor = .clear
    glide = bar
    layer.addSublayer(bar)
    let motion = CABasicAnimation(keyPath: "position")
    motion.fromValue = CGPoint(x: previous.midX, y: previous.midY)
    motion.toValue = bar.position
    motion.duration = min(0.105, 0.047 + distance / 3400)
    motion.timingFunction = CAMediaTimingFunction(controlPoints: 0.18, 0.78, 0.27, 1)
    CATransaction.begin()
    CATransaction.setCompletionBlock { [weak self, weak bar] in
      guard let self, let bar, self.glide === bar else { return }
      self.stopGlide()
    }
    bar.add(motion, forKey: "jump")
    CATransaction.commit()
  }
  override func setFrameSize(_ size: NSSize) {
    if markSelection != nil && size.width != frame.width { clearMarkFocus() }
    super.setFrameSize(size)
  }
  override func scrollWheel(with event: NSEvent) {
    markScroll?.cancel()
    super.scrollWheel(with: event)
  }
  override func mouseDown(with event: NSEvent) {
    clearMarkFocus()
    stopGlide()
    super.mouseDown(with: event)
    guard event.clickCount == 1, selectedRange().length == 0,
      let owner = (delegate as? Manuscript.Delegate)?.owner, !owner.source,
      owner.model.editor === self else { return }
    let m = owner.model, location = selectedRange().location
    if owner.highlight, owner.style.shows(.tells), let custom = owner.style.customPhrases, !custom.isEmpty,
       let hit = owner.stats.tells.first(where: { NSLocationInRange(location, $0.range) }),
       owner.analyzed.utf8.elementsEqual(string.utf8) {
      let phrase = VoiceCleanup.phrase((string as NSString).substring(with: hit.range))
      if custom.contains(phrase) {
        let popover = NSPopover()
        popover.behavior = .transient
        popover.contentViewController = NSHostingController(rootView: CutHint(store: m.store, site: m.site,
          phrase: phrase, style: owner.style) { [weak popover, weak m] in
            popover?.close()
            m?.perform(.cleanup)
          })
        let point = convert(event.locationInWindow, from: nil)
        popover.show(relativeTo: NSRect(origin: point, size: NSSize(width: 1, height: 6)), of: self, preferredEdge: .minY)
        return
      }
    }
    guard !m.reviewMarks.isEmpty else { return }
    owner.model.inspectMark(at:selectedRange().location)
  }
  override func resignFirstResponder() -> Bool {
    clearMarkFocus()
    stopGlide()
    return super.resignFirstResponder()
  }
}

struct Manuscript: NSViewRepresentable {
  @Binding var text: String
  let source: Bool
  let model: Model
  @ObservedObject var chat: Conversation
  let look: Look
  let highlight: Bool
  let style: HighlightStyle
  let stats: Analysis
  let analyzed: String
  @MainActor class Delegate: NSObject, NSTextViewDelegate, @MainActor NSTextStorageDelegate {
    // AppKit may insert a paragraph with its own spacing, even in plain text.
    // Normalize it before layout so the lines never jump while analysis is pending.
    let paragraph: NSParagraphStyle
    func textStorage(_ storage: NSTextStorage, willProcessEditing mask: NSTextStorageEditActions,
                     range edited: NSRange, changeInLength delta: Int) {
      guard mask.contains(.editedCharacters), storage.length > 0 else { return }
      let paragraphs = (storage.string as NSString).paragraphRange(for: edited)
      guard paragraphs.length > 0 else { return }
      var needsStyle = false
      storage.enumerateAttribute(.paragraphStyle, in: paragraphs) { value, _, stop in
        if (value as? NSParagraphStyle) != paragraph {
          needsStyle = true
          stop.pointee = true
        }
      }
      if needsStyle { storage.addAttribute(.paragraphStyle, value: paragraph, range: paragraphs) }
    }

    private let inline = InlinePlacement()
    private var placed: UUID?
    @objc func resized(_ note: Notification) {
      guard let scroll = note.object as? NSScrollView, let view = scroll.documentView as? NSTextView else { return }
      place(view)
    }
    func place(_ view: NSTextView) {
      let m = owner.model
      let turn = owner.chat.evaluation?.pending == true ? nil : m.inlineProposal(in: owner.chat)
      if turn?.id != placed {
        placed = turn?.id
        mapped = nil
      }
      inline.update(view, turn: turn, model: m, look: owner.look,
                    offset: owner.source ? m.post.meta.utf16.count : 0)
    }
    var session: UUID?
    var lastLook: Look?
    // Only headings and strong emphasis affect fonts. Both are line-local.
    // Track the edited paragraphs until analysis catches up.
    var changedLines: NSRange?
    var lastStyled: String?
    var lastHighlight: Bool?
    var lastStyle: HighlightStyle?
    var marked = [UUID]()
    var owner: Manuscript
    init(_ owner: Manuscript) {
      self.owner = owner
      let style = NSMutableParagraphStyle()
      style.lineSpacing = owner.source ? 4 : 7
      paragraph = style.copy() as! NSParagraphStyle
    }
    private var lastY: CGFloat?
    private var scheduled = false
    private var lastSize = NSSize.zero
    private var mapped: String?
    private weak var mappedPage: WKWebView?
    private weak var mappedSnapshot: SiteSnapshot?
    @objc func scrolled(_ note: Notification) {
      guard let clip = note.object as? NSClipView, clip.bounds.minY != lastY else { return }
      lastY = clip.bounds.minY
      guard owner.model.mode == .split, owner.model.syncScroll, !scheduled else { return }
      scheduled = true
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak self] in
        self?.scheduled = false
        self?.sync()
      }
    }
    func sync() {
      let model = owner.model
      guard model.mode == .split, model.syncScroll, let web = model.previewWeb, web.window != nil,
        !web.isLoading,
        let view = model.editor, let clip = view.enclosingScrollView?.contentView,
        let layout = view.layoutManager, view.textContainer != nil
      else { return }
      let span = view.bounds.height - clip.bounds.height
      guard span > 1 else { return }
      let position = max(0, min(span, clip.bounds.minY))
      var args: [String: Any] = ["y": Double(position), "span": Double(span)]
      if mapped != view.string || mappedPage !== web
        || mappedSnapshot !== model.prepared.queue.value || lastSize != view.bounds.size
      {
        let ns = view.string as NSString
        var i = 0
        var points = [[String: Any]]()
        while i < ns.length {
          let range = ns.paragraphRange(for: NSRange(location: i, length: 0))
          i = NSMaxRange(range)
          let line = ns.substring(with: range).trimmingCharacters(in: .whitespacesAndNewlines)
          if line.isEmpty { continue }
          let g = layout.glyphIndexForCharacter(at: range.location)
          let y =
            layout.lineFragmentRect(forGlyphAt: g, effectiveRange: nil).minY
            + view.textContainerOrigin.y
          points.append(["text": String(line.prefix(150)), "y": Double(y)])
        }
        args["points"] = points
        lastSize = view.bounds.size
        mapped = view.string
        mappedSnapshot = model.prepared.queue.value
        mappedPage = web
      }
      web.callAsyncJavaScript(
        "window.folioScroll?.(data)", arguments: ["data": args], in: nil, in: .defaultClient,
        completionHandler: nil)
    }
    private var selectionPending = false
    func textViewDidChangeSelection(_ notification: Notification) {
      (notification.object as? WritingView)?.selectionMoved()
      guard owner.model.mode == .split, !selectionPending else { return }
      selectionPending = true
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.016) { [weak self] in
        guard let self else { return }
        self.selectionPending = false
        let model = self.owner.model
        if let web = model.previewWeb { PreviewSelection.mirror(model, in: web) }
      }
    }
    private var edit: [String: Any]?
    func textView(_ view: NSTextView, shouldChangeTextIn range: NSRange, replacementString: String?) -> Bool {
      edit = nil
      if let value = replacementString, range.location != NSNotFound,
         NSMaxRange(range) <= view.string.utf16.count, lastStyled != nil {
        let length = value.utf16.count
        if let dirty = changedLines {
          let start = min(dirty.location,range.location)
          let end = max(NSMaxRange(dirty),NSMaxRange(range)) + length - range.length
          changedLines = NSRange(location:start,length:end-start)
        } else { changedLines = NSRange(location:range.location,length:length) }
      } else { changedLines = nil; lastStyled = nil }
      guard owner.model.mode == .split, let value = replacementString, !view.hasMarkedText(),
        !value.contains(where: \.isNewline) else { return true }
      let ns = view.string as NSString
      guard range.location != NSNotFound, NSMaxRange(range) <= ns.length else { return true }
      let line = ns.lineRange(for: range)
      let old = ns.substring(with: line).trimmingCharacters(in: .newlines)
      let offset = range.location - line.location
      guard offset + range.length <= old.utf16.count, !old.contains(where: \.isNewline) else { return true }
      edit = ["line": old, "offset": offset, "count": range.length, "value": value]
      return true
    }
    func textDidChange(_ note: Notification) {
      guard let view = note.object as? NSTextView else { return }
      if let edit, owner.model.mode == .split, let web = owner.model.previewWeb, !web.isLoading {
        web.callAsyncJavaScript("window.foldEdit?.(line,offset,count,value)", arguments: edit,
          in: nil, in: .defaultClient, completionHandler: nil)
      }
      edit = nil
      let body = Manuscript.snapshot(view)
      if owner.text != body { owner.text = body }
    }
  }
  // TextKit can bridge a document as a noncontiguous NSString. Copy its UTF-8
  // in bulk before joining the body to front matter or comparing its bytes.
  static func snapshot(_ view: NSTextView) -> String {
    let text = view.string
    return text.isContiguousUTF8 ? text : String(decoding: text.utf8, as: UTF8.self)
  }
  func makeCoordinator() -> Delegate { Delegate(self) }
  func makeNSView(context: Context) -> NSScrollView {
    let scroll = WritingView.scrollableTextView()
    let view = scroll.documentView as! NSTextView
    // Use the same insertion-point drawing path in Source and Write.
    view.textContainer?.replaceLayoutManager(source ? NSLayoutManager() : WritingLayoutManager())
    view.wantsLayer = true
    view.isRichText = false
    view.allowsUndo = true
    view.usesFindBar = true
    view.isAutomaticQuoteSubstitutionEnabled = false
    view.isAutomaticDashSubstitutionEnabled = false
    view.isAutomaticTextReplacementEnabled = false
    view.isAutomaticSpellingCorrectionEnabled = false
    view.textContainerInset = NSSize(width: 4, height: 14)
    view.backgroundColor = .white
    view.textColor = NSColor(white: 0.1, alpha: 1)
    view.font = source ? .monospacedSystemFont(ofSize: 14, weight: .regular) : look.font
    view.defaultParagraphStyle = context.coordinator.paragraph
    view.typingAttributes[.paragraphStyle] = context.coordinator.paragraph
    view.textStorage?.delegate = context.coordinator
    view.string = text
    view.delegate = context.coordinator
    scroll.contentView.postsBoundsChangedNotifications = true
    NotificationCenter.default.addObserver(
      context.coordinator, selector: #selector(Delegate.scrolled(_:)),
      name: NSView.boundsDidChangeNotification, object: scroll.contentView)
    scroll.postsFrameChangedNotifications = true
    NotificationCenter.default.addObserver(context.coordinator, selector: #selector(Delegate.resized(_:)),
      name: NSView.frameDidChangeNotification, object: scroll)
    model.editor = view
    return scroll
  }
  func updateNSView(_ scroll: NSScrollView, context: Context) {
    let view = scroll.documentView as! NSTextView
    context.coordinator.owner = self
    let switched = context.coordinator.session != model.session
    if switched || context.coordinator.lastLook != look || context.coordinator.lastStyle != style {
      (view as? WritingView)?.clearMarkFocus()
    }
    if switched {
      context.coordinator.session = model.session
      context.coordinator.lastStyled = nil
      if view.hasMarkedText() { view.unmarkText() }
      view.breakUndoCoalescing()
      view.undoManager?.removeAllActions()
      view.setSelectedRange(NSRange(location:0,length:0))
      scroll.contentView.scroll(to:.zero)
    }
    if context.coordinator.lastLook != look {
      view.backgroundColor = NSColor(look.canvas)
      view.insertionPointColor = NSColor(look.accent)
      view.textColor = NSColor(look.text)
      scroll.backgroundColor = NSColor(look.canvas)
      context.coordinator.lastLook = look
      context.coordinator.lastStyled = nil
    }
    if !switched, source, view.string != text, !view.hasMarkedText(),
       ModifiedDate.stamp(view.string, base: model.draft.base, site: model.site, path: model.post.path) == text {
      // Change just the automatic date, leaving the source editor's selection and undo history intact.
      let before = Post("", view.string).meta
      let after = Post("", text).meta
      let start = before.commonPrefix(with: after, options: .literal)
      let tail = zip(before.dropFirst(start.count).reversed(), after.dropFirst(start.count).reversed())
        .prefix { $0 == $1 }.reduce(0) { $0 + String($1.0).utf16.count }
      let range = NSRange(location: start.utf16.count, length: before.utf16.count - start.utf16.count - tail)
      let value = (after as NSString).substring(with: NSRange(location: range.location,
        length: after.utf16.count - range.location - tail))
      if view.shouldChangeText(in: range, replacementString: value) {
        view.textStorage?.replaceCharacters(in: range, with: value)
        view.didChangeText()
      }
    }
    if !Self.snapshot(view).utf8.elementsEqual(text.utf8) {
      (view as? WritingView)?.clearMarkFocus()
      context.coordinator.lastStyled = nil
      view.string = text
      view.undoManager?.removeAllActions()
    }
    defer { context.coordinator.place(view) }
    guard !source, let layout = view.layoutManager else { return }
    let current = analyzed.utf8.elementsEqual(text.utf8)
    guard current || switched else { return }
    let delegate = context.coordinator
    let ids = model.reviewMarks.map(\.id)
    guard delegate.lastStyled != text || delegate.lastHighlight != highlight || delegate.marked != ids
      || delegate.lastStyle != style else { return }
    delegate.lastStyle = style
    delegate.marked = ids
    delegate.lastHighlight = current ? highlight : nil
    let range = NSRange(location: 0, length: (text as NSString).length)
    layout.removeTemporaryAttribute(.underlineStyle, forCharacterRange: range)
    layout.removeTemporaryAttribute(.underlineColor, forCharacterRange: range)
    layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: range)
    if delegate.lastStyled != text, !view.hasMarkedText(), let storage = view.textStorage {
      var fontRange = range
      if delegate.lastStyled != nil, let changed = delegate.changedLines,
         NSMaxRange(changed) <= range.length {
        fontRange = (text as NSString).lineRange(for:changed)
      }
      delegate.changedLines = nil
      delegate.lastStyled = text
      storage.beginEditing()
      storage.addAttribute(.font, value: look.font, range: fontRange)
      for match in (try! NSRegularExpression(pattern: #"(?m)^#{1,6} .+$|\*\*[^*\n]+\*\*"#)).matches(
        in: text, range: fontRange)
      {
        let heading = (text as NSString).character(at: match.range.location) == 35
        storage.addAttribute(
          .font,
          value: NSFontManager.shared.convert(
            heading ? NSFontManager.shared.convert(look.font, toSize: 23) : look.font,
            toHaveTrait: .boldFontMask), range: match.range)
      }
      storage.endEditing()
    }
    layout.removeTemporaryAttribute(.foregroundColor, forCharacterRange: range)
    let links = try! NSRegularExpression(pattern: #"\[([^\]\n]+)\](\([^\n)]*\))"#)
    for match in links.matches(in: text, range: range) {
      layout.addTemporaryAttribute(
        .foregroundColor, value: NSColor(look.accent), forCharacterRange: match.range(at: 1))
      layout.addTemporaryAttribute(
        .foregroundColor, value: NSColor(look.subtle), forCharacterRange: match.range(at: 2))
    }
    if current && highlight {
      let tint = style.tint(look)
      (layout as? WritingLayoutManager)?.wordColors = Mark.allCases.filter { $0 != .long && style.shows($0) }.map(style.color)
      (layout as? WritingLayoutManager)?.sentenceTint = style.shows(.long) ? tint : nil
      for m in Mark.allCases where style.shows(m) {
        let paint = style.color(m), ink = style.ink(m)
        for r in stats.marks[m] ?? [] {
          if m == .long {
            layout.addTemporaryAttributes(
              [
                .backgroundColor: tint,
                .underlineStyle: NSUnderlineStyle.thick.rawValue,
                .underlineColor: paint.withAlphaComponent(0.9),
              ], forCharacterRange: r)
          } else {
            layout.addTemporaryAttributes(
              [.backgroundColor: paint, .foregroundColor: ink],
              forCharacterRange: r)
          }
        }
      }
    }
    for row in model.reviewMarks {
      guard let q = row.quote, q.matches(text) else { continue }
      layout.addTemporaryAttributes([
        .underlineStyle: NSUnderlineStyle.single.union(.patternDash).rawValue,
        .underlineColor: NSColor(look.accent)
      ],forCharacterRange:q.range)
    }
  }
}

enum Renderer {
  static func page(_ post: Post) -> String {
    let js = JSContext()!
    guard let url = Bundle.main.url(forResource: "marked.min", withExtension: "js"),
      let lib = try? String(contentsOf: url, encoding: .utf8)
    else { return "Preview renderer unavailable" }
    js.evaluateScript(lib)
    js.setObject(post.body, forKeyedSubscript: "body" as NSString)
    let html = js.evaluateScript("marked.parse(body)")?.toString() ?? ""
    let title = post.title.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(
      of: "<", with: "&lt;")
    return """
      <!doctype html><meta charset=utf-8><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline'; img-src data: folio-asset:; base-uri 'none'; form-action 'none'">
      <style>body{max-width:680px;margin:42px auto;padding:0 38px 120px;color:#18181a;font:17px/1.72 Inter,-apple-system,sans-serif;overflow-wrap:anywhere}h1,h2,h3{line-height:1.18;letter-spacing:-.025em}h1{font-size:34px}h2{margin-top:1.8em}blockquote{margin:1em 0;padding:0 20px;border-left:3px solid #ccc}pre,code{background:#f5f5f5;font-size:14px}pre{overflow:auto;padding:16px}a{color:#205bbe}table{border-collapse:collapse}td,th{border:1px solid #ddd;padding:6px}img{max-width:100%}</style>
      <h1>\(title)</h1>\(html)
      """
  }
}
final class LocalAssets: NSObject, WKURLSchemeHandler {
  let root: URL
  init(_ site: Site) {
    root = site.repo.appendingPathComponent(
      FileManager.default.fileExists(atPath: site.repo.appendingPathComponent("static").path)
        ? "static" : "public"
    )
    .resolvingSymlinksInPath()
  }
  func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
    guard let url = task.request.url, url.host == "site" else {
      task.didFailWithError(URLError(.badURL))
      return
    }
    let file = root.appendingPathComponent(url.path).standardizedFileURL.resolvingSymlinksInPath()
    guard file.path.hasPrefix(root.path + "/"),
      ["jpeg", "jpg", "png", "webp", "gif", "avif"].contains(file.pathExtension.lowercased()),
      let mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType,
      let data = try? Data(contentsOf: file, options: .mappedIfSafe)
    else {
      task.didFailWithError(URLError(.fileDoesNotExist))
      return
    }
    task.didReceive(
      URLResponse(
        url: url, mimeType: mime, expectedContentLength: data.count, textEncodingName: nil))
    task.didReceive(data)
    task.didFinish()
  }
  func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}
struct Preview: NSViewRepresentable {
  let site: Site
  let post: Post
  var model: Model? = nil
  class Delegate: NSObject, WKNavigationDelegate {
    weak var model: Model?
    var requested: String?
    var offset = 0.0
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
      if offset > 0 {
        webView.evaluateJavaScript("window.scrollTo(0,\(offset))", completionHandler: nil)
      }
      if let model { PreviewSelection.mirror(model, in: webView) }
    }
    func webView(
      _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
      decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
      decisionHandler(
        (action.request.url?.absoluteString == "about:blank"
          || action.request.url?.absoluteString == "folio-asset://site/")
          && action.navigationType == .other ? .allow : .cancel)
    }
  }
  func makeCoordinator() -> Delegate { Delegate() }
  func makeNSView(context: Context) -> WKWebView {
    let config = WKWebViewConfiguration()
    config.defaultWebpagePreferences.allowsContentJavaScript = false
    config.setURLSchemeHandler(LocalAssets(site), forURLScheme: "folio-asset")
    config.websiteDataStore = .nonPersistent()
    PreviewSelection.install(config)
    let web = WKWebView(frame: .zero, configuration: config)
    context.coordinator.model = model
    model?.previewWeb = web
    web.navigationDelegate = context.coordinator
    return web
  }
  func updateNSView(_ web: WKWebView, context: Context) {
    let handler = context.coordinator
    guard handler.requested != post.text else { return }
    let first = handler.requested == nil
    handler.requested = post.text
    func load() {
      web.loadHTMLString(Renderer.page(post), baseURL: URL(string: "folio-asset://site/"))
    }
    if first { load(); return }
    web.evaluateJavaScript("window.scrollY") { y, _ in
      guard handler.requested == post.text else { return }
      handler.offset = y as? Double ?? 0
      load()
    }
  }
}
