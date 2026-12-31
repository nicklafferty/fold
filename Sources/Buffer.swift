import Foundation
import Security

struct BufferChannel: Codable, Hashable, Identifiable {
  let id, organization, label: String
  let network: ShareNetwork
}
struct BufferReceipt: Codable, Equatable {
  let id: String
  var status: String
  var metrics: [String: Double] = [:]
  var updated: String?
  var url: String?
  var due: String?
  var timestamp: Date? {
    guard let due else { return nil }
    return (try? Date(due, strategy: .iso8601))
      ?? (try? Date(due, strategy: .iso8601.time(includingFractionalSeconds: true)))
  }
  static func parse(_ post: Object) throws -> Self {
    guard let id = post["id"] as? String, !id.isEmpty else {
      throw Failure("No post ID returned. Check Buffer before retrying.")
    }
    var result = Self(id: id, status: post["status"] as? String ?? "Submitted")
    result.updated = post["metricsUpdatedAt"] as? String
    result.url = post["externalLink"] as? String
    result.due = (post["sentAt"] as? String) ?? (post["dueAt"] as? String)
    for item in post["metrics"] as? [Object] ?? [] {
      if let type = item["type"] as? String, let n = item["value"] as? Double {
        result.metrics[type.lowercased()] = n
      }
    }
    return result
  }
}

enum BufferKey {
  static var query: Object {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: "com.nicklafferty.Folio.buffer", kSecAttrAccount as String: "api",
    ]
  }
  static func load() throws -> String {
    var q = query
    q[kSecReturnData as String] = true
    var value: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &value) == errSecSuccess,
      let data = value as? Data, let key = String(data: data, encoding: .utf8)
    else { throw Failure("Connect Buffer with an API key first.") }
    return key
  }
  static func store(_ key: String) throws {
    var q = query
    q[kSecValueData as String] = Data(key.utf8)
    q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    var code = SecItemAdd(q as CFDictionary, nil)
    if code == errSecDuplicateItem {
      code = SecItemUpdate(
        query as CFDictionary, [kSecValueData as String: Data(key.utf8)] as CFDictionary)
    }
    guard code == errSecSuccess else { throw Failure("Could not save Buffer key in Keychain.") }
  }
  static func remove() throws {
    let code = SecItemDelete(query as CFDictionary)
    guard code == errSecSuccess || code == errSecItemNotFound else {
      throw Failure("Could not remove the Buffer key.")
    }
  }
}

private final class BufferNoRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    completionHandler(nil)
  }
}

struct BufferClient {
  let key: String
  var transport: (URLRequest) async throws -> (Data, HTTPURLResponse) = { request in
    let session = URLSession(
      configuration: .ephemeral, delegate: BufferNoRedirect(), delegateQueue: nil)
    defer { session.finishTasksAndInvalidate() }
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse else { throw Failure("No response from Buffer.") }
    return (data, http)
  }
  static let api = URL(string: "https://api.buffer.com")!
  static let uploads = URL(string: "https://uploads.buffer.com/uploads")!
  func request(_ url: URL, _ payload: Object) throws -> URLRequest {
    var req = URLRequest(url: url, timeoutInterval: 45)
    req.httpMethod = "POST"
    req.setValue("Bearer " + key, forHTTPHeaderField: "Authorization")
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.httpBody = try JSONSerialization.data(withJSONObject: payload)
    return req
  }
  func send(_ req: URLRequest) async throws -> (Data, HTTPURLResponse) {
    let (data, response) = try await transport(req)
    switch response.statusCode {
    case 200...299: return (data, response)
    case 401, 403: throw Failure("Check your Buffer key and permissions for this channel.")
    case 429: throw Failure("Buffer’s request limit was reached. Wait before refreshing.")
    default: throw Failure("Buffer returned HTTP \(response.statusCode).")
    }
  }
  func query(_ text: String, _ variables: Object = [:]) async throws -> Object {
    let (data, _) = try await send(request(Self.api, ["query": text, "variables": variables]))
    guard let result = try JSONSerialization.jsonObject(with: data) as? Object,
      result["errors"] == nil, let body = result["data"] as? Object
    else {
      throw Failure(
        "Buffer couldn’t read these results. Check API permissions and the selected account.")
    }
    return body
  }
  func channels() async throws -> [BufferChannel] {
    let account = try await query("{ account { organizations { id name } } }")["account"] as? Object
    var items: [BufferChannel] = []
    for org in account?["organizations"] as? [Object] ?? [] {
      guard let id = org["id"] as? String, let name = org["name"] as? String else { continue }
      let result = try await query(
        "query($id: OrganizationId!) { channels(input:{organizationId:$id}) { id name service isDisconnected } }",
        ["id": id])
      for channel in result["channels"] as? [Object] ?? [] {
        guard let channelID = channel["id"] as? String, let handle = channel["name"] as? String,
          let service = channel["service"] as? String, let network = ShareNetwork(service: service),
          channel["isDisconnected"] as? Bool != true
        else { continue }
        items.append(
          .init(id: channelID, organization: id, label: name + " · " + handle, network: network))
      }
    }
    guard !items.isEmpty else {
      throw Failure("Connect an X or LinkedIn channel in Buffer, then try again.")
    }
    return items
  }
  func refresh(_ id: String) async throws -> BufferReceipt {
    let data = try await query(
      "query($input: PostInput!) { post(input:$input) { id status sentAt dueAt externalLink metricsUpdatedAt metrics { type value } } }",
      ["input": ["id": id]])
    let receipt = try BufferReceipt.parse(data["post"] as? Object ?? [:])
    guard receipt.id == id else { throw Failure("Unexpected Buffer post.") }
    return receipt
  }

  func upload(_ channel: BufferChannel, png: Data?, imageURL: String) async throws -> String {
    var req: URLRequest
    if let png {
      req = try request(Self.uploads, [:])
      req.httpBody = png
      req.setValue("1.0.0", forHTTPHeaderField: "Tus-Resumable")
      req.setValue("application/offset+octet-stream", forHTTPHeaderField: "Content-Type")
      req.setValue(String(png.count), forHTTPHeaderField: "Upload-Length")
      let name = Data("chart.png".utf8).base64EncodedString()
      let org = Data(channel.organization.utf8).base64EncodedString()
      req.setValue(
        "filename " + name + ",organizationId " + org, forHTTPHeaderField: "Upload-Metadata")
    } else {
      guard let url = SocialPlan.web(imageURL) else { throw Failure("Enter a public image URL.") }
      req = try request(
        Self.uploads.appendingPathComponent("url"),
        [
          "url": imageURL,
          "metadata": ["filename": url.lastPathComponent, "organizationId": channel.organization],
        ])
      req.setValue("wait=30", forHTTPHeaderField: "Prefer")
    }
    let (data, _) = try await send(req)
    guard let body = try JSONSerialization.jsonObject(with: data) as? Object,
      let id = body["id"] as? String, body["status"] as? String == "ready",
      body["type"] as? String == "image"
    else {
      throw Failure("Buffer couldn’t prepare this image. No post was created.")
    }
    return id
  }

  struct Unconfirmed: LocalizedError {
    var errorDescription: String? {
      "Delivery unconfirmed. Check Buffer’s queue and sent posts before retrying."
    }
  }
  func publish(_ item: ShareDraft, plan: SocialPlan, now: Bool, png: Data?, nextSlot: Bool = false)
    async throws
    -> BufferReceipt
  {
    if let issue = item.problem(plan) { throw Failure(issue) }
    guard let channel = item.channel, (item.attach || item.graphic != nil) == (png != nil) else {
      throw Failure("Check the channel and attached image.")
    }
    var args: Object = [
      "channelId": channel.id, "schedulingType": "automatic",
      "mode": now ? "shareNow" : (nextSlot ? "addToQueue" : "customScheduled"),
      "text": item.message(plan.link),
    ]
    if item.isThread {
      let posts = item.messages(plan.link)
      args["text"] = posts[0]
      args["metadata"] = ["twitter": ["thread": posts.map { ["text": $0] }]]
    }
    if !now && !nextSlot {
      guard item.date > Date() else { throw Failure("Choose a future date.") }
      args["dueAt"] = ISO8601DateFormatter().string(from: item.date)
    }
    if png != nil || !item.imageURL.isEmpty {
      var image: Object = ["id": try await upload(channel, png: png, imageURL: item.imageURL)]
      if item.attach, let chart = SocialChart.parse(item.chart) {
        image["metadata"] = ["altText": chart.description]
      }
      if item.graphic != nil, let alt = item.alt, !alt.isEmpty {
        image["metadata"] = ["altText": alt]
      }
      args["assets"] = [["image": image]]
    }
    let mutation = """
      mutation Send($input:CreatePostInput!) {
        createPost(input:$input) {
          ... on PostActionSuccess { post { id status externalLink dueAt sentAt } }
          ... on MutationError { message }
        }
      }
      """
    let req = try request(Self.api, ["query": mutation, "variables": ["input": args]])
    let result: Object
    do {
      let (data, response) = try await transport(req)
      if [401, 403, 429].contains(response.statusCode) {
        throw Failure("Buffer declined the request. Check permissions and request limits.")
      }
      guard response.statusCode == 200,
        let json = try JSONSerialization.jsonObject(with: data) as? Object,
        let body = json["data"] as? Object, let payload = body["createPost"] as? Object
      else { throw Unconfirmed() }
      result = payload
    } catch let error as Failure { throw error } catch { throw Unconfirmed() }
    if let message = result["message"] as? String { throw Failure(String(message.prefix(300))) }
    guard let saved = result["post"] as? Object, let receipt = try? BufferReceipt.parse(saved)
    else { throw Unconfirmed() }
    return receipt
  }
}
