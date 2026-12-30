import SwiftUI

enum SocialTests {
  @MainActor static func run() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = Store(root: root)
    let site = Site.all[0]
    let post = Post(
      "blog/example.md",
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
    var plan = try SocialPlan.load(store, site, post)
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
