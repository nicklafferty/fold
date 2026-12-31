import SwiftUI
import UniformTypeIdentifiers

struct SocialGraphic: View {
  let chart: SocialChart
  let look: Look
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(chart.title).font(.system(size: 24, weight: .bold)).lineLimit(2).minimumScaleFactor(0.7)
      let maxValue = chart.bars.map(\.value).max() ?? 1
      ForEach(chart.bars.indices, id: \.self) { i in
        let bar = chart.bars[i]
        HStack {
          Text(bar.name).lineLimit(1).minimumScaleFactor(0.65).frame(
            width: 160, alignment: .leading)
          GeometryReader { geo in
            RoundedRectangle(cornerRadius: 4).fill(look.accent).frame(
              width: geo.size.width * bar.value / maxValue)
          }.frame(height: 18)
          Text(bar.value.formatted() + (chart.percent ? "%" : "")).monospacedDigit().lineLimit(1)
            .minimumScaleFactor(0.65).frame(width: 90, alignment: .trailing)
        }.font(.system(size: 16, weight: .medium))
      }
    }.padding(28).frame(width: 600, height: 315, alignment: .leading).background(look.rail)
      .foregroundStyle(look.text)
  }
  @MainActor func png() throws -> Data {
    let renderer = ImageRenderer(content: self)
    renderer.scale = 2
    guard let image = renderer.cgImage,
      let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { throw Failure("Could not render chart.") }
    return data
  }
}

struct SocialSheet: View {
  let m: Model
  let look: Look
  let post: Post
  let site: Site
  let store: Store
  let reviewURL: URL?
  @AppStorage("provider") var provider = Provider.codex
  @Environment(\.dismiss) var dismiss
  @State var plan: SocialPlan
  @State private var selected = 0
  @State var section: SocialSection = .drafts
  @State private var nextSlot = false
  @State private var preview = true
  @State private var timing = "Custom time"
  @State private var metric = "impressions"
  @State private var filter: ShareNetwork?
  @State private var wholeSite = false
  @State private var others: [(String, [ShareDraft])] = []
  @State private var loading = false
  @State private var ready = false
  @State private var issue = ""
  @State private var diskError = ""
  @State private var busy = ""
  @State private var channels: [BufferChannel] = []
  @State private var connecting = false
  @State private var proposal = ""
  @State private var composing: ShareDraft?
  @State private var comparing = false
  @State private var planning = false
  @State private var graphic = false
  @State private var previewImage: NSImage?
  @State private var network = ShareNetwork.x
  @State private var weeklyCount = 4
  @State private var checking = false
  @State private var pageNote = ""
  @State private var hovered: Int?
  @State private var highlightSend = false
  @FocusState private var focusURL: Bool
  @State private var history = false
  @State private var planJob: UUID?
  @State private var checkTask: Task<Void, Never>?
  @State private var confirm = false
  @State private var deleting = false
  @State private var immediate = false
  @State private var job: StreamJob?
  @State private var sourceLines: [String] = []
  @State private var images: [String] = []
  init(m: Model, look: Look) {
    self.m = m
    self.look = look
    post = m.post
    site = m.site
    store = m.store
    reviewURL = m.draft.review.flatMap(SocialPlan.web)
    _plan = State(initialValue: SocialPlan(link: "", source: ""))
  }
  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Label("Social posts", systemImage: "paperplane").font(.headline)
        Text(post.title).lineLimit(1).foregroundStyle(look.subtle)
        Spacer()
        if !busy.isEmpty {
          ProgressView().controlSize(.small)
          Text(busy)
          if let job {
            Button("Stop") {
              job.stop()
              planJob = nil
              self.job = nil
              busy = ""
            }
          }
        } else {
          Button(channels.isEmpty ? "Connect Buffer" : "Buffer · \(channels.count) channels") {
            connecting = true
          }
          Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
        }
      }.padding(16)
      Divider()
      if ready {
        HStack(spacing: 0) {
          sidebar.frame(width: 250).background(look.rail)
          Divider()
          VStack(spacing: 0) {
            sections
            Divider()
            if planning {
              planner
            } else if section == .insights {
              insights
            } else if plan.items.indices.contains(selected), plan.items[selected].section == section
            {
              let item = plan.items[selected]
              editor(
                Binding(
                  get: { plan.items.first(where: { $0.id == item.id }) ?? item },
                  set: { value in
                    if let i = plan.items.firstIndex(where: { $0.id == item.id }) {
                      plan.items[i] = value
                    }
                  })
              ).id(item.id)
            } else if section != .drafts {
              ContentUnavailableView(
                section == .queue ? "Nothing scheduled" : "No posts here yet",
                systemImage: "calendar",
                description: Text("Choose a draft to schedule or publish through Buffer."))
            } else {
              planner
            }
          }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }.disabled(!busy.isEmpty)
      } else {
        Spacer()
      }
      if !issue.isEmpty || !diskError.isEmpty {
        Text(diskError.isEmpty ? issue : diskError).foregroundStyle(.red).textSelection(.enabled)
          .padding(10)
      }
    }.frame(width: 1020, height: 690).background(look.canvas).foregroundStyle(look.text)
      .buttonStyle(.foldSecondary).tint(look.accent).preferredColorScheme(
        look == .midnight ? .dark : .light
      )
      .interactiveDismissDisabled(!busy.isEmpty)
      .sheet(isPresented: $connecting) {
        BufferSetup(look: look) { found in
          for i in plan.items.indices
          where !plan.items[i].locked && !found.contains(where: { $0 == plan.items[i].channel }) {
            plan.items[i].channel = nil
          }
          channels = found
        }
      }
      .sheet(item: $composing) { draft in
        SocialComposer(
          m: m, post: post, site: site, plan: plan, item: draft,
          compare: comparing, look: look,
          use: { text, vote in
            var result = draft
            result.copy = text
            if let i = plan.items.firstIndex(where: { $0.id == draft.id }) {
              guard !plan.items[i].locked else { return }
              plan.items[i] = result
              selected = i
            } else {
              selected = plan.items.count
              plan.items.append(result)
            }
            plan.picks = Array(((plan.picks ?? []) + [vote]).suffix(100))
            section = .drafts
            planning = false
          }, catalog: m.catalog)
      }
      .sheet(isPresented: $history) {
        VStack(alignment: .leading, spacing: 14) {
          HStack {
            Text("Model history").font(.title2.bold())
            Spacer()
            Button("Done") { history = false }
          }
          Text(post.title).foregroundStyle(look.subtle)
          ScrollView {
            ForEach((plan.picks ?? []).reversed()) { pick in
              VStack(alignment: .leading, spacing: 5) {
                Text(pick.angle).bold()
                Text(pick.model).foregroundStyle(look.accent)
                if pick.compared.count > 1 {
                  Text(
                    (pick.blind ? "Blind · " : "Named · ") + pick.compared.joined(separator: ", "))
                }
                Text(pick.date.formatted()).font(.caption).foregroundStyle(look.subtle)
                Divider()
              }.frame(maxWidth: .infinity, alignment: .leading)
            }
          }
        }.padding(20).frame(width: 480, height: 410).background(look.canvas).foregroundStyle(
          look.text
        ).foldControls(look)
      }
      .onAppear {
        guard !ready else { return }
        do {
          plan = try SocialPlan.load(store, site, post)
          sourceLines = SocialPlan.suggestions(post)
          images = SocialPlan.images(post.body)
          if section != .insights { show(plan.items.first?.section ?? .drafts) }
          ready = true
          if !site.offline, plan.canCheckAutomatically(site, post),
            LinkPlan.field("draft", post)?.lowercased() != "true", m.draft.isNew != true,
            plan.manualLive == nil
          {
            checkPage()
          }
        } catch { issue = "Couldn’t read the saved plan. Existing data was left untouched." }
      }
      .onChange(of: plan) { _, _ in _ = persist() }
      .onDisappear {
        checkTask?.cancel()
        job?.stop()
        if ready { _ = persist() }
      }
      .onChange(of: selected) { _, _ in
        timing = "Custom time"
        proposal = ""
        issue = ""
      }
  }
  @discardableResult private func persist() -> Bool {
    guard ready else { return false }
    do {
      try store.save(plan, SocialPlan.file(site, post))
      diskError = ""
      return true
    } catch {
      diskError = "Couldn’t save social posts on this Mac. " + error.localizedDescription
      return false
    }
  }
  private func scaffold() {
    section = .drafts
    selected = plan.items.count
    plan.items += SocialPlan.scaffold(post).prefix(weeklyCount)
    planning = false
  }
  private func add(_ network: ShareNetwork) {
    planning = false
    section = .drafts
    selected = plan.items.count
    plan.items.append(
      ShareDraft(
        network: network, angle: "New post", copy: "", date: Date().addingTimeInterval(86400)))
  }
  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 12) {
      let stages = plan.stages(written: !post.body.isEmpty)
      let next = stages.firstIndex(of: false) ?? 4
      HStack(spacing: 14) {
        SocialWheel(stages: stages, look: look, hovered: $hovered, open: openStage)
          .frame(width: SocialWheel.diameter, height: SocialWheel.diameter)
        VStack(alignment: .leading, spacing: 4) {
          Text(hovered == nil ? "Next step" : "Step \((hovered ?? 0)+1)").font(.caption)
            .foregroundStyle(look.subtle)
          Button(stageName(hovered ?? next)) { openStage(hovered ?? next) }
            .buttonStyle(.plain).foregroundStyle(look.accent).font(.headline)
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        }
      }
      Toggle(
        "Reviewed",
        isOn: Binding(
          get: { plan.reviewed },
          set: {
            plan.reviewed = $0
            plan.manualReview = $0
            plan.inferredReview = nil
          })
      ).toggleStyle(FoldToggle())
      if let reviewURL {
        Link("Open pull request ↗", destination: reviewURL)
      } else if !site.offline && m.changed {
        Button("Review changes in Push") {
          dismiss()
          DispatchQueue.main.async { m.perform(.push) }
        }
      }
      HStack {
        TextField(
          "Public article URL",
          text: Binding(
            get: { plan.link },
            set: { link in
              guard link != plan.link else { return }
              checkTask?.cancel()
              plan.manualLive = nil
              plan.checkedLink = nil
              plan.publication(false, unchanged: false)
              plan.link = link
              pageNote = ""
              checking = false
            })
        ).focused($focusURL).onSubmit { checkPage() }
        Button {
          checkPage()
        } label: {
          Image(systemName: "arrow.clockwise")
        }
        .disabled(checking || SocialPlan.web(plan.link) == nil)
        .help("Check this URL for the article title").accessibilityLabel("Check article URL")
      }
      Toggle(
        "Article is live",
        isOn: Binding(
          get: { plan.live },
          set: { live in
            checkTask?.cancel()
            checking = false
            plan.manualLive = nil
            plan.publication(live, unchanged: !m.changed)
            plan.manualLive = live
            pageNote = "Set manually"
          })
      ).toggleStyle(FoldToggle())
      if checking || !pageNote.isEmpty {
        Text(checking ? "Checking the public page…" : pageNote)
          .font(.caption).foregroundStyle(look.subtle).fixedSize(horizontal: false, vertical: true)
      }
      Divider()
      HStack {
        Text("Posts").font(.headline)
        Spacer()
        Menu {
          ForEach(ShareNetwork.allCases, id: \.self) { network in
            Button("New \(network.rawValue) post") { add(network) }
          }

        } label: {
          Image(systemName: "plus")
        }.fixedSize().accessibilityLabel("Add social posts")
      }
      ScrollView {
        VStack(spacing: 4) {
          ForEach(visible, id: \.self) { i in
            let item = plan.items[i]
            Button {
              planning = false
              highlightSend = false
              selected = i
              section = item.section
            } label: {
              VStack(alignment: .leading, spacing: 5) {
                HStack {
                  Text(item.network.rawValue).fontWeight(.semibold)
                  Spacer()
                  Text(
                    item.receipt?.status.capitalized ?? (item.pending ? "Check Buffer" : "Draft")
                  ).font(.caption).foregroundStyle(look.accent)
                }
                Text(item.angle).lineLimit(1)
                if item.receipt != nil && item.receipt?.timestamp == nil {
                  Text("Time pending").font(.caption)
                } else {
                  Text(
                    (item.receipt?.timestamp ?? item.date).formatted(
                      date: .abbreviated, time: .shortened)
                  ).font(.caption)
                    .foregroundStyle(look.subtle)
                }
              }.padding(.horizontal, 10).padding(.vertical, 7).background(
                !planning && selected == i ? look.selection : Color.clear,
                in: RoundedRectangle(cornerRadius: 8)
              ).contentShape(Rectangle())
            }.buttonStyle(.plain)
          }
        }
      }
      Divider()
      HStack {
        if !plan.items.isEmpty {
          Button(planning ? "Back to drafts" : "Plan a week") {
            let open = !planning
            show(.drafts)
            planning = open
          }
        }
        if plan.picks?.isEmpty == false {
          Button("History") { history = true }.help("Model history for this article")
        }
      }
    }.padding(14)
  }
  private var visible: [Int] {
    plan.items.indices.filter { section == .insights || plan.items[$0].section == section }
      .sorted {
        (plan.items[$0].receipt?.timestamp ?? plan.items[$0].date)
          < (plan.items[$1].receipt?.timestamp ?? plan.items[$1].date)
      }
  }
  private func show(_ tab: SocialSection) {
    planning = false
    highlightSend = false
    timing = "Custom time"
    section = tab
    selected = visible.first ?? 0
    proposal = ""
    issue = ""
  }
  private var sections: some View {
    HStack(spacing: 20) {
      ForEach(SocialSection.allCases, id: \.self) { tab in
        let count = plan.items.filter { $0.section == tab }.count
        if tab != .attention || count > 0 {
          Button {
            show(tab)
          } label: {
            HStack(spacing: 5) {
              if tab == .insights { Image(systemName: "chart.bar") }
              Text(tab.rawValue).fontWeight(.semibold)
              if tab != .insights { Text(count.formatted()).font(.caption.monospacedDigit()) }
            }.foregroundStyle(section == tab ? look.accent : look.subtle)
              .frame(height: 46).overlay(alignment: .bottom) {
                if section == tab { Rectangle().fill(look.accent).frame(height: 2) }
              }
          }.buttonStyle(.plain).accessibilityAddTraits(section == tab ? .isSelected : [])
        }
      }
      Spacer()
      if section == .drafts && !planning && plan.items.indices.contains(selected)
        && !plan.items[selected].locked
      {
        Button {
          preview.toggle()
        } label: {
          Label("Preview", systemImage: "rectangle.split.2x1")
        }.foregroundStyle(preview ? look.accent : look.text)
      } else if plan.items.contains(where: { $0.receipt != nil }) {
        Button("Refresh article") { refresh() }
      }
    }.padding(.horizontal, 20)
  }

  private func editor(_ binding: Binding<ShareDraft>) -> some View {
    let item = binding.wrappedValue
    return VStack(spacing: 0) {
      HStack(spacing: 0) {
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            HStack {
              Text(item.angle).font(.title2.bold())
              Spacer()
              if !item.locked {
                FoldSegments("Network", selection: binding.network, values: ShareNetwork.allCases) {
                  $0.rawValue
                }.frame(width: 170)
                  .disabled(item.graphic != nil || item.isThread)
                  .onChange(of: item.network) { _, _ in
                    binding.wrappedValue.channel = nil
                    proposal = ""
                  }
              }
            }
            if item.locked {
              Text(item.sentText ?? item.message(plan.link)).textSelection(.enabled).font(.body)
              if let receipt = item.receipt {
                results(receipt, item: item)
                if item.attach, let chart = SocialChart.parse(item.chart) {
                  SocialGraphic(chart: chart, look: look)
                }
              } else {
                Text(
                  "Delivery unconfirmed. Check scheduled and sent posts in Buffer before you retry."
                )
                Button("I checked Buffer and this post is missing") {
                  binding.wrappedValue.pending = false
                  section = .drafts
                }
              }
            } else {
              HStack {
                if channels.isEmpty {
                  Button(item.channel?.label ?? "Choose Buffer channel") { connecting = true }
                    .lineLimit(1)
                } else {
                  Picker("Channel", selection: binding.channel) {
                    Text("Choose a channel").tag(BufferChannel?.none)
                    ForEach(channels.filter { $0.network == item.network }) { ch in
                      Text(ch.label).tag(Optional(ch))
                    }
                  }
                }
              }
              HStack {
                Menu("Use an excerpt") {
                  ForEach(Array(sourceLines.prefix(20).enumerated()), id: \.offset) { _, line in
                    Button(String(line.prefix(72))) { proposal = line }
                  }
                }.fixedSize().disabled(sourceLines.isEmpty)
                Spacer()
                Text(
                  (item.isThread ? "Longest " : "")
                    + "~\(item.count(plan.link)) / \(item.network.limit)"
                ).monospacedDigit()
                  .foregroundStyle(item.count(plan.link) > item.network.limit ? .red : look.subtle)
              }
              TextEditor(text: binding.copy).font(.system(size: 16)).scrollContentBackground(
                .hidden
              )
              .frame(height: 116).padding(10)
              .background(look.rail, in: RoundedRectangle(cornerRadius: 8)).accessibilityLabel(
                "Social post text")
              HStack {
                Toggle("Include article link", isOn: binding.includeLink).toggleStyle(FoldToggle())
                if item.network == .x {
                  Toggle(
                    "X thread",
                    isOn: Binding(
                      get: { item.isThread },
                      set: {
                        binding.wrappedValue.thread = $0
                      })
                  ).toggleStyle(FoldToggle())
                }
              }
              if item.isThread {
                Text("Separate posts with --- on its own line. The link goes on the last post.")
                  .font(.caption)
              }
              goal
              generation(item)
              if !proposal.isEmpty {
                Text(proposal).textSelection(.enabled)
                HStack {
                  Button("Use suggestion") {
                    binding.wrappedValue.copy = proposal
                    proposal = ""
                  }.buttonStyle(.foldPrimary)
                  Button("Dismiss") { proposal = "" }
                }
              }
              Divider()
              media(binding)
                .sheet(isPresented: $graphic) {
                  SocialArtwork(
                    post: post, draft: item, look: look, store: store,
                    style: Binding(
                      get: { plan.graphicStyle ?? "" }, set: { plan.graphicStyle = $0 })
                  ) { id, alt in
                    binding.wrappedValue.graphic = id
                    binding.wrappedValue.alt = alt
                    binding.wrappedValue.attach = false
                    binding.wrappedValue.imageURL = ""
                  }
                }
            }
          }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(maxWidth: .infinity)
        if preview && !item.locked {
          Divider()
          postPreview(item).frame(width: 278).background(look.rail)
        }
      }
      if !item.locked {
        Divider()
        VStack(alignment: .leading, spacing: 8) {
          if let hint = item.problem(plan) {
            Text(hint).foregroundStyle(look.accent)
          } else if channels.isEmpty {
            Text("Reconnect Buffer to confirm this channel.").foregroundStyle(look.subtle)
          }
          HStack {
            Button("Copy") {
              _ = NSPasteboard.general.clearContents()
              NSPasteboard.general.setString(item.message(plan.link), forType: .string)
            }
            Button("Remove draft") { deleting = true }
              .alert("Remove this local draft?", isPresented: $deleting) {
                Button("Cancel", role: .cancel) {}
                Button("Remove draft", role: .destructive) { removeDraft() }
              }
            Spacer()
            Picker("When", selection: $timing) {
              ForEach(["Custom time", "Next available", "Publish now"], id: \.self) { Text($0) }
            }.labelsHidden().fixedSize()
            if timing == "Custom time" {
              DatePicker("Publish", selection: binding.date).labelsHidden().fixedSize()
            }
            Button(
              timing == "Publish now"
                ? "Publish…" : timing == "Next available" ? "Add to queue…" : "Schedule…"
            ) {
              immediate = timing == "Publish now"
              nextSlot = timing == "Next available"
              confirm = true
            }.buttonStyle(.foldPrimary).disabled(
              !canSend(item) || (timing == "Custom time" && item.date <= Date()))
          }
          Text(
            timing == "Custom time" && item.date <= Date()
              ? "Choose a future time."
              : "Times in \(TimeZone.current.identifier). Drafts stay on this Mac until you confirm."
          ).font(.caption).foregroundStyle(look.subtle)
        }.padding(.horizontal, 24).padding(.vertical, 14)
          .background(highlightSend ? look.selection : Color.clear)
      }
    }.task(id: item.graphic) {
      previewImage = item.graphic.flatMap { NSImage(contentsOf: store.socialImage($0)) }
    }.alert(
      immediate
        ? "Publish now on \(item.network.rawValue)?" : "Schedule on \(item.network.rawValue)?",
      isPresented: $confirm
    ) {
      Button("Cancel", role: .cancel) {}
      Button(immediate ? "Publish now" : "Schedule") { submit(item) }
    } message: {
      Text(
        (item.channel?.label ?? "") + " · "
          + (immediate ? "Now" : nextSlot ? "Next available Buffer slot" : item.date.formatted())
          + (item.attach
            ? " · Chart attached"
            : item.imageURL.isEmpty && item.graphic == nil ? "" : " · Image attached")
          + "\n\n" + item.message(plan.link))
    }
  }
  private func canSend(_ item: ShareDraft) -> Bool {
    item.problem(plan) == nil && channels.contains(where: { $0 == item.channel })
      && diskError.isEmpty
  }
  private func removeDraft() {
    let i = selected
    selected = max(0, i - 1)
    proposal = ""
    plan.items.remove(at: i)
    show(.drafts)
  }
  private func media(_ binding: Binding<ShareDraft>) -> some View {
    let item = binding.wrappedValue
    return VStack(alignment: .leading, spacing: 10) {
      if !item.isThread || item.graphic != nil {
        HStack {
          Button(item.graphic == nil ? "Generate graphic…" : "View graphic…") { graphic = true }
          if item.graphic != nil {
            Button("Detach") {
              binding.wrappedValue.graphic = nil
              binding.wrappedValue.alt = nil
            }
          }
          Text(item.network.dimensions).font(.caption).foregroundStyle(look.subtle)
        }
      }
      if item.graphic == nil && (!item.isThread || item.attach || !item.imageURL.isEmpty) {
        Toggle("Attach a bar chart", isOn: binding.attach).toggleStyle(FoldToggle())
      }
      if item.graphic != nil {
        Text("Graphic attached. Detach to switch networks.").font(.caption)
      } else if item.attach {
        Text("Enter a title, then 2 to 6 lines like Research | 48%. Use the same unit throughout.")
          .font(.callout).foregroundStyle(look.subtle)
        TextEditor(text: binding.chart).font(.body.monospaced()).frame(height: 94)
          .accessibilityLabel("Chart data")
        if let chart = SocialChart.parse(item.chart) {
          let graphic = SocialGraphic(chart: chart, look: look)
          if !preview { graphic }
          Button("Export PNG…") {
            let panel = NSSavePanel()
            panel.allowedContentTypes = [.png]
            panel.nameFieldStringValue = "chart.png"
            if panel.runModal() == .OK, let url = panel.url {
              do { try graphic.png().write(to: url, options: .atomic) } catch {
                issue = error.localizedDescription
              }
            }
          }
        }
      } else if !item.isThread || !item.imageURL.isEmpty {
        HStack {
          TextField("Optional public image URL", text: binding.imageURL)
          if !images.isEmpty {
            Menu("From article") {
              ForEach(images, id: \.self) { url in
                Button(URL(string: url)?.lastPathComponent ?? url) {
                  binding.wrappedValue.imageURL = url
                }
              }
            }.fixedSize()
          }
        }
      }
    }
  }
  private func results(_ receipt: BufferReceipt, item: ShareDraft) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      Divider()
      Text(
        item.network.rawValue + " · " + (item.channel?.label ?? "") + " · "
          + receipt.status.capitalized
      ).font(.headline)
      if let time = receipt.timestamp { Text(time.formatted()) }
      if let link = receipt.url.flatMap(SocialPlan.web) { Link("View post ↗", destination: link) }
      Text("Buffer ID · " + receipt.id).textSelection(.enabled).foregroundStyle(look.subtle)
      if receipt.metrics.isEmpty {
        Text("No insights yet. Buffer can take a day to report a published post’s results.")
      } else {
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(), alignment: .leading), count: 3),
          alignment: .leading, spacing: 18
        ) {
          ForEach(receipt.metrics.keys.sorted(), id: \.self) { key in
            VStack(alignment: .leading) {
              Text(key == "engagementrate" ? "Engagement rate" : key.capitalized).foregroundStyle(
                look.subtle)
              Text((receipt.metrics[key] ?? 0).formatted() + (key == "engagementrate" ? "%" : ""))
                .font(.title2.bold()).monospacedDigit()
            }
          }
        }
        if let updated = receipt.updated { Text("Buffer updated " + updated).font(.caption) }
        Text("Metrics vary by network. Buffer can report zero for unavailable data.")
          .foregroundStyle(look.subtle)
      }
      Button("Draft a follow-up") {
        let prior = item.copy
        add(item.network)
        plan.items[selected].angle = "Follow up"
        plan.items[selected].copy = sourceLines.first(where: { !prior.contains($0) }) ?? post.title
        plan.items[selected].previous = prior
      }
    }
  }
  private var goal: some View {
    TextField(
      "Goal · \(SocialPlan.defaultGoal)",
      text: Binding(
        get: { plan.goal ?? "" }, set: { plan.goal = $0 })
    )
    .accessibilityLabel("Goal for this article")
  }
  private func generation(_ draft: ShareDraft) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      Button("Generate post in my style") {
        comparing = false
        composing = draft
      }.buttonStyle(.foldPrimary)
      Button("Generate 3 posts in my style") {
        comparing = true
        composing = draft
      }
      Text("Choose one draft or compare three versions. You decide what to keep.")
        .font(.caption).foregroundStyle(look.subtle)
    }
  }
  private var planner: some View {
    let draft = ShareDraft(
      network: network, angle: "Lead with the strongest detail", copy: "",
      date: Date().addingTimeInterval(86400))
    return ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Text("What should readers do next?").font(.title.bold())
        goal
        FoldSegments("Network", selection: $network, values: ShareNetwork.allCases) { $0.rawValue }
          .frame(width: 190)
        generation(draft)
        Divider()
        HStack {
          Text("Plan the first week").font(.title2.bold())
          Spacer()
          FoldSegments("Number of posts", selection: $weeklyCount, values: [3, 4]) { "\($0) posts" }
            .frame(width: 165)
        }
        ForEach(0..<weeklyCount, id: \.self) { i in
          HStack {
            Text(["Day 1 · X", "Day 2 · LinkedIn", "Day 4 · X", "Day 7 · LinkedIn"][i])
              .foregroundStyle(look.accent).frame(width: 135, alignment: .leading)
            Text(
              [
                "Lead with the result and why it matters.",
                "Tell the story behind one hard decision.",
                "Teach the process in a three-part thread.",
                "Address an objection and invite replies.",
              ][i])
          }
        }
        HStack {
          Button("Draft week with \(provider.rawValue)") { generateWeek() }
          Button("Use local excerpts") { scaffold() }
        }
        Text(
          "AI uses this article and your writing guidance. Local excerpts use a chart or takeaway in place of the thread. Both add editable drafts. Nothing is scheduled."
        ).font(.caption).foregroundStyle(look.subtle)
      }.padding(28).frame(maxWidth: .infinity, alignment: .leading)
    }
  }
  private func generateWeek() {
    let engine = provider
    let count = weeklyCount
    let article = post
    let request = SocialPlan.storyRequest(article, goal: plan.objective, count: count)
    let task = StreamJob()
    let id = UUID()
    job = task
    planJob = id
    issue = ""
    busy = "Planning your week…"
    Task {
      defer {
        if planJob == id {
          busy = ""
          job = nil
          planJob = nil
        }
      }
      do {
        let guides = try m.settings.plan(site, task: .social, request: plan.objective)
        let system = m.settings.instructions(site, .social, guides)
        let choice = EngineChoice.saved(engine)
        let drafts = try await Task.detached {
          var response = ""
          try task.run(engine, request, system: system, choice: choice) { response += $0 }
          return try SocialPlan.story(response, post: article, count: count)
        }.value
        guard planJob == id else { return }
        selected = plan.items.count
        plan.items += drafts
        plan.picks = Array(
          ((plan.picks ?? []) + [
            SocialPick(
              angle: "Week · \(count) posts",
              model: EvalModel(provider: engine, choice: choice).label, compared: [], blind: false)
          ]).suffix(100))
        planning = false
        section = .drafts
      } catch { if planJob == id { issue = error.localizedDescription } }
    }
  }
  private func checkPage() {
    guard let url = SocialPlan.web(plan.link) else {
      pageNote = "Enter a public HTTPS address."
      return
    }
    checkTask?.cancel()
    checking = true
    checkTask = Task {
      defer { if !Task.isCancelled { checking = false } }
      do {
        let live = try await SocialPlan.checkPage(url, title: post.title)
        guard !Task.isCancelled else { return }
        plan.manualLive = nil
        plan.checkedLink = plan.link
        plan.publication(live, unchanged: !m.changed)
        pageNote =
          live
          ? (m.changed ? "Live page found. Your local edits may differ." : "Public title verified.")
          : "Page not found."
      } catch {
        if !Task.isCancelled {
          pageNote = "Couldn’t verify this page. Check the URL or mark it manually."
        }
      }
    }
  }
  private func stageName(_ index: Int) -> String {
    switch index {
    case 0: return "Open article"
    case 1: return "Review & Polish"
    case 2:
      if plan.live { return "View live article" }
      if reviewURL != nil { return "Open pull request" }
      return m.changed && !site.offline ? "Review & publish" : "Check article URL"
    case 3: return "Draft social posts"
    default:
      if plan.items.contains(where: { $0.section == .sent }) { return "View insights" }
      if plan.items.contains(where: { $0.section == .queue }) { return "View queue" }
      if plan.items.contains(where: { $0.section == .attention }) { return "Check delivery" }
      return "Share on social"
    }
  }
  private func openStage(_ index: Int) {
    switch index {
    case 0, 1:
      m.afterSocial = index == 0 ? .write : .polish
      dismiss()
    case 2:
      if plan.live, let url = SocialPlan.web(plan.link) {
        NSWorkspace.shared.open(url)
      } else if let reviewURL {
        NSWorkspace.shared.open(reviewURL)
      } else if m.changed && !site.offline {
        m.afterSocial = .push
        dismiss()
      } else {
        focusURL = true
        checkPage()
      }
    case 3:
      show(.drafts)
      planning = true
    default:
      if let tab = [SocialSection.sent, .queue, .attention].first(where: { tab in
        plan.items.contains { $0.section == tab }
      }) {
        show(tab == .sent ? .insights : tab)
      } else {
        if section != .drafts || planning { show(.drafts) }
        if visible.isEmpty {
          planning = true
        } else if !plan.live {
          focusURL = true
          pageNote = "Confirm the article is live first."
        } else if channels.isEmpty {
          connecting = true
        } else {
          highlightSend = true
        }
      }
    }
  }
  private func submit(_ item: ShareDraft) {
    guard canSend(item), busy.isEmpty, plan.items[selected] == item else { return }
    let i = selected
    let snapshot = plan
    let now = immediate
    issue = ""
    plan.items[i].pending = true
    section = .attention
    plan.items[i].sentText = item.message(plan.link)
    guard persist() else {
      plan.items[i].pending = false
      section = .drafts
      return
    }
    busy = "Sending to Buffer…"
    Task {
      defer {
        busy = ""
        _ = persist()
      }
      do {
        let client = BufferClient(key: try BufferKey.load())
        var png: Data?
        if let id = item.graphic {
          png = try Data(contentsOf: store.socialImage(id))
        } else if item.attach, let chart = SocialChart.parse(item.chart) {
          png = try SocialGraphic(chart: chart, look: look).png()
        }
        let saved = try await client.publish(
          item, plan: snapshot, now: now, png: png, nextSlot: nextSlot)
        plan.items[i].receipt = saved
        section = plan.items[i].section
        plan.items[i].pending = false
      } catch {
        plan.items[i].pending = error is BufferClient.Unconfirmed
        section = plan.items[i].section
        issue = error.localizedDescription
      }
    }
  }
  private func refresh() {
    issue = ""
    busy = "Checking Buffer…"
    Task {
      defer { busy = "" }
      do {
        let client = BufferClient(key: try BufferKey.load())
        var missed = 0
        for i in plan.items.indices {
          if let receipt = plan.items[i].receipt {
            do {
              let updated = try await client.refresh(receipt.id)
              plan.items[i].receipt = updated
            } catch { missed += 1 }
          }
        }
        if section != .insights, plan.items.indices.contains(selected) {
          section = plan.items[selected].section
        }
        if missed > 0 {
          issue =
            "Couldn’t refresh \(missed) posts. Kept the last saved results. Check your Buffer key and request limits."
        }
      } catch { issue = error.localizedDescription }
    }
  }
}

struct SocialWheel: View {
  static let diameter: CGFloat = 84
  static func segment(_ point: CGPoint) -> Int? {
    let radius = diameter / 2
    let dx = point.x - radius
    let dy = point.y - radius
    guard (radius - 20...radius).contains(hypot(dx, dy)) else { return nil }
    let turns = atan2(dx, -dy) / (2 * CGFloat.pi)
    return Int((turns < 0 ? turns + 1 : turns) * 5) % 5
  }
  let stages: [Bool]
  let look: Look
  @Binding var hovered: Int?
  let open: (Int) -> Void
  var body: some View {
    let names = ["Write", "Review", "Publish", "Draft social posts", "Share"]
    let count = stages.filter { $0 }.count
    let next = stages.firstIndex(of: false) ?? 4
    ZStack {
      ForEach(stages.indices, id: \.self) { i in
        let arc = Circle().inset(by: 10).trim(
          from: Double(i) / 5 + 0.012, to: Double(i + 1) / 5 - 0.012)
        Button {
          open(i)
        } label: {
          arc.stroke(
            stages[i] || hovered == i ? look.accent : look.subtle.opacity(i == next ? 0.48 : 0.21),
            lineWidth: hovered == i ? 15 : 11
          )
          .contentShape(arc.stroke(style: StrokeStyle(lineWidth: 20)))
        }.buttonStyle(.plain).rotationEffect(.degrees(-90))
          .accessibilityLabel(names[i]).accessibilityValue(stages[i] ? "Complete" : "Pending")
      }
      Button("\(count)/5") { open(next) }.buttonStyle(.plain).font(.headline.monospacedDigit())
        .accessibilityLabel("\(count) of 5 complete. Open next step")
    }.onContinuousHover { phase in
      switch phase {
      case .active(let point): hovered = Self.segment(point)
      case .ended: hovered = nil
      }
    }.animation(.easeInOut(duration: 0.18), value: hovered)
  }
}

extension SocialSheet {
  private func postPreview(_ item: ShareDraft) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        HStack {
          Text("Post preview").font(.headline)
          Spacer()
          if !item.isThread {
            Button {
              graphic = true
            } label: {
              Label(item.graphic == nil ? "Graphic…" : "View…", systemImage: "photo.badge.plus")
            }.help("Generate or export an article graphic")
          }
        }
        VStack(alignment: .leading, spacing: 12) {
          HStack {
            Text(item.network == .x ? "𝕏" : "in").font(.headline).foregroundStyle(.white)
              .frame(width: 32, height: 32).background(
                item.network == .x ? Color.black : Color(red: 0.04, green: 0.39, blue: 0.75),
                in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading) {
              Text(item.channel?.label ?? item.network.rawValue).fontWeight(.semibold).lineLimit(2)
              Text(
                timing == "Custom time"
                  ? item.date.formatted(date: .abbreviated, time: .shortened) : timing
              ).font(.caption).foregroundStyle(look.subtle)
            }
          }
          ForEach(Array(item.parts.enumerated()), id: \.offset) { i, text in
            if item.isThread {
              if i > 0 { Divider() }
              Text("Post \(i+1) of \(item.parts.count)").font(.caption).foregroundStyle(look.subtle)
            }
            Text(verbatim: text.isEmpty ? "Start writing to preview your post." : text)
              .lineSpacing(3).textSelection(.enabled)
          }
          if item.graphic != nil, let image = previewImage {
            Image(nsImage: image).resizable().scaledToFit().accessibilityLabel(
              item.alt ?? "Article graphic")
          }
          if item.includeLink && !plan.link.isEmpty {
            Text(verbatim: plan.link).foregroundStyle(look.accent).textSelection(.enabled)
          }
          if item.attach, let chart = SocialChart.parse(item.chart) {
            SocialGraphic(chart: chart, look: look).scaleEffect(0.35).frame(width: 210, height: 111)
              .clipShape(RoundedRectangle(cornerRadius: 6))
          } else if !item.attach && !item.imageURL.isEmpty {
            Label("Image from URL", systemImage: "photo").foregroundStyle(look.subtle)
          }
        }.padding(14).frame(maxWidth: .infinity, alignment: .leading).background(
          look.canvas, in: RoundedRectangle(cornerRadius: 12))
      }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
    }
  }
  private var insights: some View {
    let data = SocialInsights(
      [(post.title, plan.items)] + (wholeSite ? others : []), network: filter)
    let ranked = data.ranked(metric)
    return ScrollView {
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          FoldSegments("Scope", selection: $wholeSite, values: [false, true]) {
            $0 ? "Entire site" : "This article"
          }.frame(width: 225)
          Spacer()
          Picker("Network", selection: $filter) {
            Text("All networks").tag(ShareNetwork?.none)
            ForEach(ShareNetwork.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
          }.labelsHidden().fixedSize()
        }
        Text("Summary").font(.title2.bold())
        HStack(spacing: 10) {
          ForEach(["impressions", "clicks", "comments", "reactions", "reposts"], id: \.self) {
            key in
            Button {
              metric = key
            } label: {
              VStack(alignment: .leading, spacing: 6) {
                Text(key.capitalized).font(.callout).foregroundStyle(look.subtle)
                Text(data.total(key)?.formatted() ?? "–").font(.title2.bold()).monospacedDigit()
                  .minimumScaleFactor(0.6).lineLimit(1)
              }.padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(
                  key == metric ? look.selection : look.rail, in: RoundedRectangle(cornerRadius: 10)
                )
                .overlay {
                  if key == metric { RoundedRectangle(cornerRadius: 10).stroke(look.accent) }
                }
            }.buttonStyle(.plain).accessibilityAddTraits(key == metric ? .isSelected : [])
          }
        }
        Text(
          "\(ranked.count) of \(data.entries.count) sent posts report \(metric). Based on saved Buffer results for posts shared through Fold."
        ).foregroundStyle(look.subtle)
        if loading {
          ProgressView()
        } else if ranked.isEmpty {
          ContentUnavailableView(
            data.entries.isEmpty ? "No sent posts yet" : "Waiting for \(metric)",
            systemImage: "chart.bar",
            description: Text(
              "Refresh the article after publishing. Buffer can take a day to report results. Available metrics vary by network."
            ))
        } else {
          Text("Top posts by \(metric)").font(.headline)
          ForEach(ranked.prefix(5).map { $0.0 }) { row in
            let value = row.draft.receipt?.metrics[metric] ?? 0
            Button {
              if let i = plan.items.firstIndex(where: { $0.id == row.draft.id }) {
                section = .sent
                selected = i
              } else if let url = row.draft.receipt?.url.flatMap(SocialPlan.web) {
                NSWorkspace.shared.open(url)
              } else {
                issue = "Open " + row.title + " in Fold to see this post’s results."
              }
            } label: {
              VStack(alignment: .leading, spacing: 6) {
                HStack {
                  Text(row.draft.network.rawValue).foregroundStyle(look.accent).bold()
                  Text(row.title).lineLimit(1).foregroundStyle(look.subtle)
                  Spacer()
                  Text(value.formatted()).bold().monospacedDigit()
                }
                Text(verbatim: row.draft.sentText ?? row.draft.copy).lineLimit(2)
                  .multilineTextAlignment(.leading)
                GeometryReader { g in
                  Capsule().fill(look.accent).frame(
                    width: g.size.width * value / max(1, ranked.first?.1 ?? 1))
                }.frame(height: 5).background(look.rail, in: Capsule())
              }.contentShape(Rectangle())
            }.buttonStyle(.plain)
          }
        }
      }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
    }.task(id: wholeSite) {
      guard wholeSite else {
        loading = false
        return
      }
      loading = true
      let posts = m.posts
      let current = post.path
      let storage = store
      let website = site
      let results = await Task.detached(priority: .utility) {
        posts.compactMap { other -> (String, [ShareDraft])? in
          guard other.path != current,
            let data = try? Data(
              contentsOf: storage.root.appendingPathComponent(SocialPlan.file(website, other))),
            let saved = try? JSONDecoder().decode(SocialPlan.self, from: data)
          else { return nil }
          return (other.title, saved.items)
        }
      }.value
      if !Task.isCancelled {
        others = results
        loading = false
      }
    }
  }
}

struct BufferSetup: View {
  let look: Look
  let connected: ([BufferChannel]) -> Void
  @Environment(\.dismiss) var dismiss
  @State private var issue = ""
  @State private var busy = ""
  @State private var secret = ""
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Connect Buffer").font(.title2.bold())
      Text(
        "Create a personal API key in Buffer → Settings → API. Free accounts work too. Request limits vary by plan."
      )
      Text(
        "Allow account read, posts read and write, and assets read and write for charts. Your key stays in this Mac’s Keychain and works across your sites."
      )
      Link(
        "Buffer API setup guide ↗",
        destination: URL(string: "https://developers.buffer.com/guides/authentication.html")!)
      SecureField("Paste a new key or use your saved key", text: $secret)
      if !issue.isEmpty { Text(issue).foregroundStyle(.red) }
      HStack {
        Button("Remove saved key") {
          do {
            try BufferKey.remove()
            connected([])
            secret = ""
            dismiss()
          } catch { issue = error.localizedDescription }
        }
        Spacer()
        Button("Cancel") {
          secret = ""
          dismiss()
        }
        Button(secret.isEmpty ? "Use saved key" : "Connect") { connect() }.buttonStyle(.foldPrimary)
      }.disabled(!busy.isEmpty)
      if !busy.isEmpty { Text(busy) }
    }.padding(24).frame(width: 480).background(look.canvas).interactiveDismissDisabled(
      !busy.isEmpty)
  }
  private func connect() {
    let entered = secret.trimmingCharacters(in: .whitespacesAndNewlines)
    issue = ""
    busy = "Finding channels…"
    Task {
      defer { busy = "" }
      do {
        let key = try entered.isEmpty ? BufferKey.load() : entered
        let found = try await BufferClient(key: key).channels()
        if !entered.isEmpty { try BufferKey.store(key) }
        connected(found)
        secret = ""
        dismiss()
      } catch { issue = error.localizedDescription }
    }
  }
}
