import SwiftUI

enum SocialTests {
  @MainActor static func run() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = Store(root: root)
    let site = Site.all[0]
    let post = Post(
      "content/blog/example.md",
      """
      ---
      title: A survey
      private: internal
      ---
      A weekly task used to fill the morning.
      I asked 40 marketers how they were using AI.
      | Tool | Share |
      | --- | --- |
      | Research | 65% |
      | Writing | 42% |

      ![Graph](https://example.com/graph.png)
      Here is what I changed about the process.
      """)
    let context = SocialPlan.scaffold(
      Post("test.md", "I surveyed 40 people in engineering.\n37 of them built their own tools."))
    precondition(context[0].copy.contains("40 people") && context[0].copy.contains("37 of them"))
    for i in 0..<5 {
      let theta = (CGFloat(i) + 0.5) * 2 * CGFloat.pi / 5
      let point = CGPoint(x: 42 + sin(theta) * 32, y: 42 - cos(theta) * 32)
      precondition(SocialWheel.segment(point) == i)
    }
    precondition(SocialWheel.segment(CGPoint(x: 42, y: 42)) == nil)
    var plan = try SocialPlan.load(store, site, post)
    precondition(plan.canCheckAutomatically(site, post))
    var custom = plan
    custom.link = "https://example.com/post"
    precondition(!custom.canCheckAutomatically(site, post))
    custom.checkedLink = custom.link
    precondition(custom.canCheckAutomatically(site, post))
    custom.link = "https://example.com/another-post"
    precondition(!custom.canCheckAutomatically(site, post))
    plan.items = SocialPlan.scaffold(post)
    precondition(plan.items.count == 4 && plan.items[0].copy.contains("40"))
    precondition(!plan.items.contains(where: { $0.copy.contains("internal") }))
    precondition(plan.items[0].date < plan.items[1].date && plan.items[3].date > plan.items[2].date)
    precondition(SocialPlan.images(post.body) == ["https://example.com/graph.png"])
    let chart = SocialChart.parse(plan.items[2].chart)!
    precondition(chart.percent && chart.bars.count == 2)
    for bad in ["Title\nx|3%\ny|4", "Title\nx|0\ny|0", "Title\nx|nan\ny|1", "Title\nx|-3\ny|2"] {
      precondition(SocialChart.parse(bad) == nil)
    }
    let png = try SocialGraphic(chart: chart, look: .midnight).png()
    let bitmap = NSBitmapImageRep(data: png)!
    precondition(bitmap.pixelsWide == 1200 && bitmap.pixelsHigh == 630)
    plan.link = "https://example.com/post"
    var item = plan.items[2]
    let channel = BufferChannel(id: "x", organization: "o", label: "Example · Tester", network: .x)
    item.channel = channel
    precondition(item.problem(plan) != nil)
    plan.live = true
    plan.reviewed = true
    precondition(item.problem(plan) == nil)
    item.network = .linkedin
    precondition(item.problem(plan) != nil)
    item.network = .x
    plan.items[2] = item
    try store.save(plan, SocialPlan.file(site, post))
    let restored = try SocialPlan.load(store, site, post)
    precondition(restored == plan)
    let changed = try SocialPlan.load(store, site, Post(post.path, post.text + " revised"))
    let isolated = try SocialPlan.load(store, Site.all[1], post)
    precondition(
      !changed.live && !changed.reviewed && changed.items == plan.items && isolated.items.isEmpty)
    try SocialPlan.markReviewed(store, site, post)
    let reviewed = try SocialPlan.load(store, site, post)
    precondition(reviewed.reviewed && reviewed.items == plan.items)
    precondition(SocialPlan.matchesPage("<h1>A <em>survey</em></h1>", title: post.title))
    precondition(!SocialPlan.matchesPage("<title>Page not found</title>", title: post.title))
    precondition(
      SocialPlan.matchesPage(
        "<title>Building a social habit | Blog</title>", title: "Building a social habit"))
    var verified = changed
    verified.publication(true, unchanged: false)
    precondition(verified.live && !verified.reviewed)
    verified.publication(true, unchanged: true)
    precondition(verified.reviewed)
    verified.publication(false, unchanged: true)
    precondition(!verified.live && !verified.reviewed)
    verified.manualReview = false
    verified.publication(true, unchanged: true)
    precondition(!verified.reviewed)
    verified.manualLive = true
    verified.publication(false, unchanged: true)
    precondition(verified.live)
    for network in ShareNetwork.allCases {
      let bytes = try network.prepareGraphic(png)
      let photo = NSBitmapImageRep(data: bytes)!
      precondition(photo.pixelsWide == (network == .x ? 1600 : 1200))
      precondition(photo.pixelsHigh == (network == .x ? 900 : 627))
    }
    plan.goal = "Invite readers to submit examples"
    let prompt = plan.request(item, post: post, instruction: "Keep the numbers")
    precondition(
      prompt.contains(post.body) && prompt.contains(plan.objective)
        && !prompt.contains("private: internal"))
    let entries = [
      ["angle": "Observation", "copy": "Lead"],
      ["angle": "Backstory", "copy": "Why"],
      ["angle": "Method", "copy": "First\n---\nSecond\n---\nThird"],
      ["angle": "Discussion", "copy": "Question"],
    ]
    for count in [3, 4] {
      let json = String(
        decoding: try JSONEncoder().encode(Array(entries.prefix(count))), as: UTF8.self)
      let week = try SocialPlan.story(json, post: post, count: count)
      precondition(week.count == count && week[2].isThread && !week[2].attach)
      precondition(week[2].messages(plan.link) == ["First", "Second", "Third\n\n" + plan.link])
      precondition((try? SocialPlan.story(json, post: post, count: count == 3 ? 4 : 3)) == nil)
    }
    var thread = ShareDraft(
      network: .x, angle: "Tips", copy: "First\n---\nSecond", date: Date(), thread: true,
      channel: channel)
    let threadClient = BufferClient(key: "fixture") { request in
      let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! Object
      let input = (body["variables"] as! Object)["input"] as! Object
      let meta = (input["metadata"] as! Object)["twitter"] as! Object
      let parts = meta["thread"] as! [[String: String]]
      precondition(input["text"] as? String == "First" && parts.count == 2)
      precondition(
        parts.first?["text"] == "First"
          && parts.last?["text"] == "Second\n\nhttps://example.com/post")
      let data = try JSONSerialization.data(withJSONObject: [
        "data": ["createPost": ["post": ["id": "thread", "status": "scheduled"]]]
      ])
      return (
        data,
        HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
      )
    }
    _ = try await threadClient.publish(thread, plan: plan, now: true, png: nil)
    thread.copy += String(repeating: "a", count: 275)
    precondition(thread.problem(plan) != nil)
    thread.copy = "One post"
    precondition(thread.problem(plan) != nil)
    plan.picks = [SocialPick(angle: "Opening", model: "A", compared: ["A", "B", "C"], blind: true)]
    plan.graphicStyle = "Deep blue"
    try store.save(plan, SocialPlan.file(site, post))
    let savedPlan = try SocialPlan.load(store, site, post)
    precondition(savedPlan.picks == plan.picks && savedPlan.graphicStyle == plan.graphicStyle)
    var calls = 0
    let client = BufferClient(key: "test") { req in
      calls += 1
      precondition(req.value(forHTTPHeaderField: "Authorization") == "Bearer test")
      let http = HTTPURLResponse(
        url: req.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
      func respond(_ object: Object) throws -> (Data, HTTPURLResponse) {
        (try JSONSerialization.data(withJSONObject: object), http)
      }
      if req.url == BufferClient.uploads {
        precondition(
          req.httpBody == png && req.value(forHTTPHeaderField: "Tus-Resumable") == "1.0.0")
        return try respond(["id": "asset", "status": "ready", "type": "image"])
      }
      precondition(req.url == BufferClient.api)
      let payload = try JSONSerialization.jsonObject(with: req.httpBody!) as! Object
      let query = payload["query"] as! String
      if query.contains("organizations") {
        return try respond([
          "data": ["account": ["organizations": [["name": "Example", "id": "o"]]]]
        ])
      }
      if query.contains("channels") {
        return try respond([
          "data": [
            "channels": [
              ["name": "Tester", "id": "x", "service": "twitter"],
              ["name": "Test", "id": "ig", "service": "instagram"],
            ]
          ]
        ])
      }
      if query.contains("mutation") {
        let vars = payload["variables"] as! Object
        let input = vars["input"] as! Object
        precondition(input["channelId"] as? String == "x")
        if input["mode"] as? String == "customScheduled" {
          precondition(input["dueAt"] != nil)
          let image = (input["assets"] as! [Object])[0]["image"] as! Object
          precondition(image["id"] as? String == "asset")
        } else {
          precondition(
            input["mode"] as? String == (calls == 7 ? "addToQueue" : "shareNow")
              && input["dueAt"] == nil)
        }
        return try respond(["data": ["createPost": ["post": ["id": "abc", "status": "scheduled"]]]])
      }
      let metrics: [Object] = [
        ["type": "clicks", "value": 0], ["type": "impressions", "value": 300],
      ]
      let data: Object = ["id": "abc", "status": "sent", "metrics": metrics]
      return try respond(["data": ["post": data]])
    }
    let found = try await client.channels()
    precondition(found == [channel])
    let receipt = try await client.publish(item, plan: plan, now: false, png: png)
    let refreshed = try await client.refresh(receipt.id)
    precondition(
      refreshed.metrics["clicks"] == 0 && refreshed.metrics["comments"] == nil
        && refreshed.metrics["impressions"] == 300)
    plan.items[0].receipt = refreshed
    precondition(
      plan.totals.contains("300 impressions") && plan.totals.contains("0 clicks")
        && !plan.totals.contains("comments"))
    item.attach = false
    _ = try await client.publish(item, plan: plan, now: true, png: nil)
    _ = try await client.publish(item, plan: plan, now: false, png: nil, nextSlot: true)
    var queued = item
    queued.receipt = receipt
    precondition(queued.section == .queue)
    var sent = plan.items[0]
    precondition(sent.section == .sent)
    precondition(plan.stages(written: true).allSatisfy { $0 })
    let report = SocialInsights([("Example", [sent, queued, item]), ("Duplicate", [sent])])
    precondition(
      report.entries.count == 1 && report.total("clicks") == 0 && report.total("comments") == nil)
    sent.network = .linkedin
    sent.receipt = BufferReceipt(id: "def", status: "sent", metrics: ["impressions": 400])
    let rows = [("Example", [plan.items[0], sent])]
    precondition(SocialInsights(rows).ranked("impressions").first?.0.id == "def")
    precondition(SocialInsights(rows).total("impressions") == 700)
    precondition(SocialInsights(rows, network: .linkedin).total("impressions") == 400)
    item.pending = true
    precondition(item.section == .attention)
    do {
      _ = try await client.publish(item, plan: plan, now: true, png: nil)
      preconditionFailure()
    } catch is Failure {}
    precondition(calls == 7)
    item.pending = false
    let timeout = BufferClient(key: "fake") { _ in throw URLError(.timedOut) }
    do {
      _ = try await timeout.publish(item, plan: plan, now: true, png: nil)
      preconditionFailure()
    } catch is BufferClient.Unconfirmed {}
    print(
      "Social plans, article isolation, charts, Buffer schedules, analytics and duplicate protection passed"
    )
  }
}
