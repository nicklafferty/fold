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
  // Position once per presentation. Switching candidates or scrolling stays under the reader’s control.
  @State private var positionedAll: Bool?
  @State private var placement: Placement?
  private struct Placement: Equatable {
    let all: Bool
    let fits: Bool
  }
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
  private var activeIndex: Int { original ? -1 : round.index }
  private func version(_ i: Int, compact: Bool) -> some View {
    let active = activeIndex == i
    let name = i < 0 ? "Original" : round.name(i)
    let shape = RoundedRectangle(cornerRadius:7)
    return Button {
      if i < 0 { original = true } else { select(i) }
    } label: {
      VStack(spacing:2) {
        if compact && !round.blind && i >= 0 {
          Text(round.letter(i) + " · " + round.entries[i].provider.rawValue)
          Text(round.entries[i].choice.label).font(.system(size:12,weight:.medium))
        } else {
          Text(name)
        }
      }.font(.system(size:14,weight:.semibold))
        .padding(.horizontal,21).frame(minWidth:56,minHeight:compact && !round.blind ? 46 : 34)
        .overlay(alignment:.leading) {
          if active {
            Image(systemName:"checkmark").font(.system(size:10,weight:.bold))
              .padding(.leading,6).accessibilityHidden(true)
          }
        }
        .foregroundStyle(active ? look.canvas : look.text)
        .background(active ? look.accent : look.canvas,in:shape)
        .overlay(shape.strokeBorder(look.accent.opacity(active ? 0 : 0.46)))
        .contentShape(Rectangle())
    }.actionPointer().accessibilityAddTraits(active ? .isSelected : [])
      .accessibilityLabel(i < 0 ? name : "Version " + name)
      .help(name).fixedSize().id(i)
  }
  private func options(compact: Bool = false) -> some View {
    HStack(spacing:6) {
      version(-1,compact:compact)
      ForEach(round.entries.indices,id:\.self) { version($0,compact:compact) }
    }.fixedSize()
  }
  private var heading: some View {
    Label(round.blind ? "Blind eval" : "Model eval",systemImage:"rectangle.split.3x1")
      .font(.system(size:13,weight:.semibold)).foregroundStyle(look.accent).fixedSize()
  }
  private var actions: some View {
    HStack(spacing:12) {
      Button(all ? "Single view" : "All versions") {
        chat.evaluation?.showAll.toggle()
        original = false
      }.buttonStyle(.foldSecondary)
      if all {
        Button(original ? "Hide original" : "Show original") { original.toggle() }
          .foregroundStyle(look.accent)
      }
      Button("Skip") { chat.skipEval() }
      if !all { pick(round.index).disabled(original) }
    }.fixedSize()
  }
  private var header: some View {
    ViewThatFits(in:.horizontal) {
      HStack(spacing:14) {
        heading
        Spacer(minLength:0)
        if !all { options() }
        Spacer(minLength:0)
        actions
      }
      VStack(spacing:10) {
        ViewThatFits(in:.horizontal) {
          HStack { heading; Spacer(); actions }
          VStack(spacing:8) { heading; actions }
        }
        if !all {
          ViewThatFits(in:.horizontal) {
            options()
            options(compact:true)
            ScrollViewReader { proxy in
              ScrollView(.horizontal) { options(compact:true).padding(.bottom,4) }
                .frame(height:round.blind ? 42 : 54)
                .onAppear { proxy.scrollTo(activeIndex,anchor:.center) }
                .onChange(of:activeIndex) { proxy.scrollTo(activeIndex,anchor:.center) }
            }
          }
        }
      }
    }.buttonStyle(.plain).font(.system(size:13))
      .padding(.horizontal,16).padding(.vertical,11)
      .frame(maxWidth:.infinity).background(look.accent.opacity(0.10))
      .overlay(alignment:.bottom) { Rectangle().fill(look.accent.opacity(0.34)).frame(height:1) }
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
      header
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
            }.frame(maxWidth:all ? .infinity : 740,alignment:.leading)
              .padding(.vertical, 16)
              .id("selection")
              .onGeometryChange(for: Placement?.self) { geometry in
                guard let height = geometry.bounds(of: .scrollView)?.height,
                  height > 0, geometry.size.height > 0 else { return nil }
                return Placement(all: all, fits: geometry.size.height <= height)
              } action: { placement = $0 }
            if !after.isEmpty { prose(after).frame(maxWidth:740).foregroundStyle(look.subtle) }
          }.frame(maxWidth:all ? .infinity : 740,alignment:.leading)
            .padding(.horizontal,36).padding(.vertical,30).frame(maxWidth:.infinity)
        }.onAppear { focused = true }
          .onChange(of: placement) { _, target in
            guard let target, target.all == all, positionedAll != all else { return }
            positionedAll = all
            proxy.scrollTo("selection", anchor: target.fits ? .center : .top)
          }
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
@MainActor func galleryVersions(_ model: Model, _ round: EditEval, look: Look) -> some View {
  EvalReader(model:model,chat:model.chat,round:round,look:look,before:"",after:"")
    .comparison.foregroundStyle(look.text).padding(.horizontal,28)
}
#endif
