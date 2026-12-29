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
  let alternatives: [String]
  let index: Int
  let select: (Int) -> Void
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
      if !alternatives.isEmpty {
        HStack {
          Button { select((index + alternatives.count - 1) % alternatives.count) } label: {
            Image(systemName:"chevron.left")
          }.help("Previous rewrite")
          Spacer()
          Menu {
            ForEach(alternatives.indices, id: \.self) { i in Button(alternatives[i]) { select(i) } }
          } label: {
            Text(alternatives[index] + "  ·  " + String(index + 1) + " of " + String(alternatives.count)).lineLimit(1)
          }.menuStyle(.borderlessButton).fixedSize(horizontal:false,vertical:true)
          Spacer()
          Button { select((index + 1) % alternatives.count) } label: {
            Image(systemName:"chevron.right")
          }.help("Next rewrite")
        }.buttonStyle(.plain).font(.system(size:13,weight:.semibold)).foregroundStyle(look.accent)
          .padding(10).layoutPriority(2)
      }
      ViewThatFits(in: .vertical) {
        rows
        ScrollView { rows }
      }
      HStack(spacing: 14) {
        if alternatives.isEmpty {
          Button("Refine…", action: refine).foregroundStyle(look.accent).actionPointer()
            .help("Ask for another version without changing your draft")
        }
        Spacer(minLength: 0)
        Button(alternatives.isEmpty ? "Reject" : "Skip", action: reject).actionPointer().foregroundStyle(look.text)
        Button(action: accept) {
          Text(alternatives.isEmpty ? "Accept" : "Pick & apply").fontWeight(.semibold).foregroundStyle(look.canvas)
            .padding(.horizontal, 12).padding(.vertical, 5)
            .background(look.accent, in: RoundedRectangle(cornerRadius: 6))
        }.actionPointer()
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
    let round = model.chat.evaluation
    let comparing = round?.current?.id == turn.id
    let names = comparing ? round!.entries.indices.map { round!.name($0) } : []
    let card = InlineEdit(change: block, look: look, alternatives: names, index: round?.index ?? 0,
      select: { [weak chat = model.chat] index in
        guard chat?.evaluation?.current?.id == turn.id else { return }
        chat?.evaluation?.index = index
      }, accept: { [weak model] in
        if comparing { model?.pickEval(turn) } else { model?.accept(turn) }
      }, reject: { [weak chat = model.chat] in
        if comparing { chat?.skipEval() } else { chat?.decide(turn, .declined) }
      }, refine: { [weak model] in model?.refine(turn) })
    let ideal = NSHostingView(rootView: card.frame(width: width).fixedSize(horizontal: false, vertical: true))
    let h = min(height, ceil(ideal.intrinsicContentSize.height))
    let panel = NSHostingView(rootView: card.frame(width: width, height: h))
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
