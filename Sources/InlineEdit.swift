import SwiftUI

extension Model {
  func refine(_ turn: Turn) {
    guard canApply(turn), !turn.quotes.isEmpty,
          chat.active == nil, chat.evaluation?.pending != true else { return }
    assistant = true
    guard chat.quotes.isEmpty || chat.refiningID == turn.id else {
      chat.notice = "Remove the current quotes before refining another suggestion."
      return
    }
    chat.notice = ""
    chat.refiningID = turn.id
    chat.quotes = turn.quotes
    chat.quotes[0].capturedBody = turn.snapshot
    chat.excludedImages = turn.omittedImages
    chat.rewrite = true
    chat.focus = UUID()
  }

  func inlineProposal(in conversation: Conversation) -> Turn? {
    guard conversation === chat else { return nil }
    if let eval = conversation.evaluation, eval.pending {
      guard let t = eval.current, canApply(t) else { return nil }
      return t
    }
    let earlier = Set(conversation.turns.compactMap { $0.hasChange ? $0.refinedFrom : nil })
    return conversation.turns.last { turn in
      guard !earlier.contains(turn.id) else { return false }
      return !turn.quotes.isEmpty && turn.quotes.first?.id == turn.target?.id && canApply(turn)
    }
  }
}

private struct InlineEdit: View {
  let change: RevisionDiff.Block
  let look: Look
  let accept: () -> Void
  let reject: () -> Void
  let refine: () -> Void

  func row(_ tokens: [RevisionDiff.Block.Token], removing: Bool) -> some View {
    let color = removing ? look.tone(0xA3283C, 0xA3283C, 0xFFA09A)
      : look.tone(0x12613B, 0x12613B, 0x80E3AE)
    var words = AttributedString()
    for token in tokens {
      var part = AttributedString(token.text)
      if token.changed {
        part.foregroundColor = color
        part.backgroundColor = color.opacity(0.15)
        if removing { part.strikethroughStyle = .single }
      }
      words.append(part)
    }
    return HStack(alignment: .firstTextBaseline, spacing: 10) {
      Text(removing ? "−" : "+").fontWeight(.bold).foregroundStyle(color)
      Text(words).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }.font(Font(look.font)).foregroundStyle(look.text)
      .padding(.horizontal, 12).padding(.vertical, 8).background(color.opacity(0.08))
      .accessibilityElement(children: .combine)
      .accessibilityLabel((removing ? "Original, " : "Suggested, ") + String(words.characters))
  }
  var body: some View {
    VStack(spacing: 0) {
      ViewThatFits(in: .vertical) {
        rows
        ScrollView { rows }
      }
      HStack(spacing: 14) {
        Button("Refine…", action: refine).foregroundStyle(look.accent).actionPointer()
            .help("Ask for another version without changing your draft")
        Spacer(minLength: 0)
        Button("Reject", action: reject).actionPointer().foregroundStyle(look.text)
        Button("Accept",action:accept).buttonStyle(.foldPrimary)
      }.font(.system(size: 13)).buttonStyle(.plain).padding(.horizontal, 12).padding(.vertical, 8)
        .fixedSize(horizontal: false, vertical: true).layoutPriority(1)
    }.background(look.rail).clipShape(RoundedRectangle(cornerRadius: 9))
      .overlay(RoundedRectangle(cornerRadius: 9).stroke(look.subtle.opacity(0.22)))
  }
  private var rows: some View {
    VStack(spacing: 0) {
      row(change.oldTokens, removing: true)
      row(change.newTokens, removing: false)
    }.fixedSize(horizontal: false, vertical: true)
  }
}

// Reserve space in TextKit layout only. The suggestion never enters the text
// storage, undo stack, clipboard, autosave or live site preview.
@MainActor final class InlinePlacement: NSObject, @MainActor NSLayoutManagerDelegate {
  private var anchor = NSNotFound
  private var gap: CGFloat = 0
  func layoutManager(_ layoutManager: NSLayoutManager,
    shouldSetLineFragmentRect rect: UnsafeMutablePointer<NSRect>,
    lineFragmentUsedRect used: UnsafeMutablePointer<NSRect>,
    baselineOffset: UnsafeMutablePointer<CGFloat>, in container: NSTextContainer,
    forGlyphRange range: NSRange) -> Bool {
    guard NSLocationInRange(anchor, range) else { return false }
    rect.pointee.size.height += gap
    used.pointee.size.height += gap
    return true
  }
  private var host: NSView?
  private var key: Key?
  private struct Key: Equatable {
    let id: UUID
    let width, height: CGFloat
    let look: Look
    let range: NSRange
  }
  func update(_ view: NSTextView, turn: Turn?, model: Model, look: Look, offset: Int) {
    guard let layout = view.layoutManager else { return }
    let all = NSRange(location: 0, length: (view.string as NSString).length)
    guard let turn, let target = turn.target, let scroll = view.enclosingScrollView,
          !view.hasMarkedText() else {
      if host != nil {
        host?.removeFromSuperview()
        host = nil
        key = nil
        layout.delegate = nil
        layout.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil)
      }
      return
    }
    let range = NSRange(location: target.range.location + offset, length: target.range.length)
    let width = floor(view.bounds.width - 20)
    let height = floor(max(120, scroll.contentSize.height * 0.55))
    let next = Key(id: turn.id, width: width, height: height, look: look, range: range)
    guard next != key, width > 150, range.length > 0,
      NSMaxRange(range) <= (view.string as NSString).length else { return }
    let reveal = key?.id != turn.id
    key = next
    host?.removeFromSuperview()
    let block = RevisionDiff.Block(0..<2, [
      .init(old: 1, new: nil, text: target.text),
      .init(old: nil, new: 1, text: turn.replacement)
    ])
    let card = InlineEdit(change:block,look:look,
      accept:{ [weak model] in model?.accept(turn) },
      reject:{ [weak chat = model.chat] in chat?.decide(turn,.declined) },
      refine:{ [weak model] in model?.refine(turn) })
    let panel = NSHostingView(rootView: card.frame(width:width))
    let h = min(height,ceil(panel.intrinsicContentSize.height))
    panel.sizingOptions = []
    panel.identifier = NSUserInterfaceItemIdentifier("InlineEdit")
    anchor = layout.glyphIndexForCharacter(at: NSMaxRange(range) - 1)
    gap = h + 16
    layout.delegate = self
    layout.invalidateLayout(forCharacterRange: all, actualCharacterRange: nil)
    layout.ensureLayout(forCharacterRange: range)
    let y = layout.lineFragmentRect(forGlyphAt: anchor, effectiveRange: nil).maxY - gap
    panel.frame = NSRect(x: 10, y: view.textContainerOrigin.y + y + 8, width: width, height: h)
    view.addSubview(panel)
    host = panel
    if reveal { view.scrollToVisible(panel.frame.insetBy(dx: 0, dy: -25)) }
  }
}

#if VISUAL_TESTS
@MainActor func galleryDiff(_ turn: Turn) -> some View {
  let block = RevisionDiff.Block(0..<2, [
    .init(old: 1, new: nil, text: turn.target!.text),
    .init(old: nil, new: 1, text: turn.replacement)
  ])
  return InlineEdit(change:block,look:.midnight,accept:{},reject:{},refine:{})
    .foregroundStyle(Look.midnight.text).padding(.horizontal,28)
}
#endif
