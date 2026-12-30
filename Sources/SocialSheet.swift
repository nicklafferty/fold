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
  @State private var prompt = ""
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
          if let job { Button("Stop") { job.stop() } }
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
            if section == .insights {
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
              ContentUnavailableView(
                "Plan your first week", systemImage: "calendar",
                description: Text(
                  "Create four editable drafts for X and LinkedIn from this article. You choose what goes out and when."
                ))
              Button("Create four drafts") { scaffold() }.buttonStyle(.foldPrimary).padding(
                .bottom, 100)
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
      .onAppear {
        guard !ready else { return }
        do {
          plan = try SocialPlan.load(store, site, post)
          sourceLines = SocialPlan.suggestions(post)
          images = SocialPlan.images(post.body)
          if section != .insights { show(plan.items.first?.section ?? .drafts) }
          ready = true
        } catch { issue = "Couldn’t read the saved plan. Existing data was left untouched." }
      }
      .onChange(of: plan) { _, _ in _ = persist() }
      .onDisappear { if ready { _ = persist() } }
      .onChange(of: selected) { _, _ in
        timing = "Custom time"
        proposal = ""
        prompt = ""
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
    plan.items += SocialPlan.scaffold(post)
  }
  private func add(_ network: ShareNetwork) {
    section = .drafts
    selected = plan.items.count
    plan.items.append(
      ShareDraft(
        network: network, angle: "New post", copy: "", date: Date().addingTimeInterval(86400)))
  }
  private var sidebar: some View {
    VStack(alignment: .leading, spacing: 12) {
      let stages = plan.stages(written: !post.body.isEmpty)
      HStack(spacing: 16) {
        SocialWheel(stages: stages, look: look)
          .frame(width: 74, height: 74)
        VStack(alignment: .leading, spacing: 4) {
          Text("Flywheel").font(.headline)
          Text(
            stages.allSatisfy { $0 }
              ? "Shared"
              : [
                "Write your post", "Review your post", "Publish the article", "Draft a social post",
                "Share on social",
              ][stages.firstIndex(of: false) ?? 4]
          ).foregroundStyle(look.subtle).fixedSize(horizontal: false, vertical: true)
        }
      }.padding(.vertical, 6)
      Toggle("Reviewed", isOn: $plan.reviewed)
      if let reviewURL {
        Link("Open pull request ↗", destination: reviewURL)
      } else if !site.offline && m.changed {
        Button("Review changes in Push") {
          dismiss()
          DispatchQueue.main.async { m.perform(.push) }
        }
      }
      TextField("Public article URL", text: $plan.link).onChange(of: plan.link) { _, _ in
        plan.live = false
      }
      Toggle("Article is live", isOn: $plan.live)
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
                selected == i ? look.selection : Color.clear, in: RoundedRectangle(cornerRadius: 8)
              ).contentShape(Rectangle())
            }.buttonStyle(.plain)
          }
        }
      }
      Divider()
      if !plan.items.isEmpty {
        Button("Plan a week") { scaffold() }
          .help("Add four local drafts for X and LinkedIn")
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
    timing = "Custom time"
    section = tab
    selected = visible.first ?? 0
    proposal = ""
    prompt = ""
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
      if section == .drafts {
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
                Picker("Network", selection: binding.network) {
                  ForEach(ShareNetwork.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.labelsHidden().pickerStyle(.segmented).frame(width: 170)
                  .onChange(of: item.network) { _, _ in binding.wrappedValue.channel = nil }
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
                Text("~\(item.count(plan.link)) / \(item.network.limit)").monospacedDigit()
                  .foregroundStyle(item.count(plan.link) > item.network.limit ? .red : look.subtle)
              }
              TextEditor(text: binding.copy).font(.system(size: 16)).scrollContentBackground(
                .hidden
              )
              .frame(height: 116).padding(10)
              .background(look.rail, in: RoundedRectangle(cornerRadius: 8)).accessibilityLabel(
                "Social post text")
              Toggle("Include article link", isOn: binding.includeLink)
              HStack {
                TextField("Try a different angle, tone or opening", text: $prompt)
                Button("Suggest with \(provider.rawValue)") { suggest(item) }
              }
              Text(
                "Sends this article, your social draft and writing guidance to \(provider.rawValue)."
              ).font(.caption).foregroundStyle(look.subtle)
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
      }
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
          + (item.attach ? " · Chart attached" : item.imageURL.isEmpty ? "" : " · Image attached")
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
    prompt = ""
    plan.items.remove(at: i)
    show(.drafts)
  }
  private func media(_ binding: Binding<ShareDraft>) -> some View {
    let item = binding.wrappedValue
    return VStack(alignment: .leading, spacing: 10) {
      Toggle("Attach a bar chart", isOn: binding.attach)
      if item.attach {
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
      } else {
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
  private func suggest(_ item: ShareDraft) {
    let engine = provider
    let followup =
      item.previous.map { "Use a distinct angle. Avoid repeating this earlier post: " + $0 } ?? ""
    let request = """
      Write one \(item.network.rawValue) post. \(item.angle). \(prompt)
      Stay within \(item.network == .x ? 245:1200) characters. Use only facts and first-person experiences supported by the supplied article. No invented numbers, URLs, em dashes, hashtags or preamble. Return only the post text. Fold handles the link separately.
      \(followup)
      Draft: \(item.copy)
      Chart: \(item.attach ? item.chart : "")
      Article: \(post.title)
      \(post.body)
      """
    let job = StreamJob()
    self.job = job
    issue = ""
    busy = "Writing a suggestion…"
    Task {
      defer {
        busy = ""
        self.job = nil
      }
      do {
        let guides = try m.settings.plan(site, task: .social, request: item.angle + " " + prompt)
        let system = m.settings.instructions(site, .social, guides)
        proposal = try await Task.detached {
          var result = ""
          try job.run(engine, request, system: system, choice: .saved(engine)) { result += $0 }
          return result.trimmingCharacters(in: .whitespacesAndNewlines)
        }.value
        if proposal.isEmpty { issue = "No suggestion returned." }
      } catch { issue = error.localizedDescription }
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
        if item.attach, let chart = SocialChart.parse(item.chart) {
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
  let stages: [Bool]
  let look: Look
  var body: some View {
    let names = ["Written", "Reviewed", "Published", "Repurposed", "Shared"]
    let count = stages.filter { $0 }.count
    ZStack {
      ForEach(stages.indices, id: \.self) { i in
        Circle().inset(by: 6).trim(from: Double(i) / 5 + 0.012, to: Double(i + 1) / 5 - 0.012)
          .stroke(
            stages[i] ? look.accent : look.subtle.opacity(0.21),
            style: StrokeStyle(lineWidth: 11, lineCap: .butt)
          )
          .rotationEffect(.degrees(-90))
      }
      Text("\(count)/5").font(.headline.monospacedDigit())
    }.animation(.easeInOut(duration: 0.25), value: stages)
      .accessibilityElement(children: .ignore).accessibilityLabel("Article progress")
      .accessibilityValue(
        "\(count) of 5. "
          + names.indices.filter { stages[$0] }.map { names[$0] }.joined(separator: ", ")
      )
      .help(names.indices.map { (stages[$0] ? "✓ " : "○ ") + names[$0] }.joined(separator: "\n"))
  }
}

extension SocialSheet {
  private func postPreview(_ item: ShareDraft) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 16) {
        Text("Post preview").font(.headline)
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
          Text(verbatim: item.copy.isEmpty ? "Start writing to preview your post." : item.copy)
            .lineSpacing(3).textSelection(.enabled)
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
          Picker("Scope", selection: $wholeSite) {
            Text("This article").tag(false)
            Text("Entire site").tag(true)
          }.labelsHidden().pickerStyle(.segmented).frame(width: 225)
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
