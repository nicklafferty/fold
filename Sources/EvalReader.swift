import SwiftUI

// Keep the original editor mounted so applying a winner goes through TextKit undo.
struct EvalLayer: ViewModifier {
  @ObservedObject var model: Model
  @ObservedObject var chat: Conversation
  let look: Look
  func body(content: Content) -> some View {
    let round = chat.evaluation
    let visible = (model.mode.writing || model.mode == .source) && round?.current.map(model.canApply) == true
    content.allowsHitTesting(!visible).accessibilityHidden(visible)
      .overlay {
        if visible, let round, let turn = round.current, let target = turn.target,
           let range = Range(target.range, in: turn.snapshot) {
          EvalReader(model:model, chat:chat, round:round, look:look,
                     before:String(turn.snapshot[..<range.lowerBound]),
                     after:String(turn.snapshot[range.upperBound...]))
            .id(round.id)
        }
      }
  }
}

private struct EvalReader: View {
  @ObservedObject var model: Model
  @ObservedObject var chat: Conversation
  let round: EditEval
  let look: Look
  let before, after: String
  @State private var original = false
  @FocusState private var focused: Bool
  private var all: Bool { round.showAll }
  private func select(_ i:Int) {
    guard chat.evaluation?.id == round.id else { return }
    original = false
    chat.evaluation?.index = i
  }
  private func apply(_ i:Int) {
    guard chat.evaluation?.id == round.id else { return }
    select(i)
    model.pickEval(round.entries[i])
  }
  private var options: some View {
    HStack(spacing: 3) {
      Button("Original") { original = true }
        .foregroundStyle(original ? look.accent : look.subtle)
        .padding(.horizontal,9).padding(.vertical,6)
        .background(original ? look.canvas : Color.clear,in:RoundedRectangle(cornerRadius:6))
      if round.entries.count <= (round.blind ? 6 : 3) {
        ForEach(round.entries.indices,id:\.self) { i in
          let active = !original && round.index == i
          Button { select(i) } label: {
            Text(round.name(i)).lineLimit(1).truncationMode(.middle)
              .foregroundStyle(active ? look.accent : look.text)
              .padding(.horizontal,10).padding(.vertical,6)
              .background(active ? look.canvas : Color.clear,in:RoundedRectangle(cornerRadius:6))
          }.help(round.name(i))
        }
      } else {
        Menu(round.name(round.index)) {
          ForEach(round.entries.indices,id:\.self) { i in Button(round.name(i)) { select(i) } }
        }.menuStyle(.borderlessButton).frame(maxWidth:300)
      }
    }.buttonStyle(.plain).fontWeight(.medium).padding(3)
      .background(look.rail,in:RoundedRectangle(cornerRadius:9))
  }
  private func pick(_ i:Int) -> some View {
    Button(all ? "Pick " + round.letter(i) : "Pick & apply") {
      apply(i)
    }.buttonStyle(.foldPrimary).accessibilityLabel("Pick and apply " + round.name(i))
  }
  private func prose(_ text:String) -> some View {
    Text(verbatim:text).font(Font(look.font)).lineSpacing(7).textSelection(.enabled)
      .fixedSize(horizontal:false,vertical:true).frame(maxWidth:.infinity,alignment:.leading)
  }
  fileprivate var comparison: some View {
    LazyVGrid(columns:[GridItem(.adaptive(minimum:300),spacing:28,alignment:.top)],alignment:.leading,spacing:28) {
      ForEach(round.entries.indices,id:\.self) { i in
        VStack(alignment:.leading,spacing:13) {
          HStack {
            Text(round.name(i)).fontWeight(.semibold).foregroundStyle(look.accent)
            Spacer()
            pick(i)
          }.font(.system(size:14))
          Divider()
          prose(round.entries[i].replacement)
        }
      }
    }
  }
  var body: some View {
    VStack(spacing:0) {
      HStack(spacing:14) {
        Button {
          chat.evaluation?.showAll.toggle()
          original = false
        } label: {
          Label("All versions",systemImage:"rectangle.split.3x1")
            .padding(.horizontal,9).padding(.vertical,7)
            .background(all ? look.selection : Color.clear,in:RoundedRectangle(cornerRadius:7))
        }.foregroundStyle(all ? look.accent : look.text).accessibilityValue(all ? "On" : "Off")
        Spacer(minLength:0)
        if all {
          Button(original ? "Hide original" : "Show original") { original.toggle() }
            .foregroundStyle(look.accent)
        } else { options }
        Spacer(minLength:0)
        Button("Skip") { chat.skipEval() }
        if !all { pick(round.index).disabled(original) }
      }.buttonStyle(.plain).font(.system(size:13)).padding(.horizontal,18).frame(height:53)
      Divider()
      ScrollViewReader { proxy in
        ScrollView {
          VStack(alignment:.leading,spacing:0) {
            VStack(alignment:.leading,spacing:18) {
              Text(model.post.title).font(.system(size:26,weight:.semibold))
              if !before.isEmpty { prose(before).foregroundStyle(look.subtle) }
            }.frame(maxWidth:740,alignment:.leading)
            VStack(alignment:.leading,spacing:18) {
              if original, let text = round.current?.target?.text { prose(text).foregroundStyle(look.subtle) }
              if all { comparison }
              else if !original, let turn = round.current {
                prose(turn.replacement).overlay(alignment:.leading) {
                  Capsule().fill(look.accent.opacity(0.7)).frame(width:3).offset(x:-17)
                }
              }
            }.frame(maxWidth:all ? .infinity : 740,alignment:.leading).id("selection")
            if !after.isEmpty { prose(after).frame(maxWidth:740).foregroundStyle(look.subtle) }
          }.frame(maxWidth:all ? .infinity : 740,alignment:.leading)
            .padding(.horizontal,36).padding(.vertical,30).frame(maxWidth:.infinity)
        }.onAppear {
          if before.utf16.count > 400 { proxy.scrollTo("selection",anchor:.top) }
          focused = true
        }.onChange(of: all) { proxy.scrollTo("selection",anchor:.top) }
      }
    }.frame(maxWidth:.infinity,maxHeight:.infinity).background(look.canvas)
      .focusable().focusEffectDisabled().focused($focused)
      .onKeyPress(keys:[.leftArrow,.rightArrow]) { event in
        guard !all else { return .ignored }
        let n = round.entries.count
        select((round.index + (event.key == .leftArrow ? n-1 : 1)) % n)
        return .handled
      }
  }
}

#if VISUAL_TESTS
@MainActor func galleryVersions(_ model: Model, _ round: EditEval) -> some View {
  EvalReader(model:model,chat:model.chat,round:round,look:.midnight,before:"",after:"")
    .comparison.foregroundStyle(Look.midnight.text).padding(.horizontal,28)
}
#endif
