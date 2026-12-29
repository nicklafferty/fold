import Foundation
import Security

struct SearchReport: Codable {
  struct Row: Codable {
    let keys: [String]
    let clicks, impressions, position: Double
    var ctr: Double { clicks / max(impressions, 1) }
  }
  struct Response: Decodable { var rows: [Row]? }
  struct Page: Codable {
    var path: String
    var clicks = 0, previous = 0, impressions = 0
    var position = 0.0
    var queries = [String]()
    var shared = [String]()
    var loss: Int { previous - clicks }
    var lowCTR: Bool { impressions >= 100 && Double(clicks) / Double(impressions) < 0.02 }
  }
  let property: String
  let fetched: Date
  let end: String
  var pages: [Page]
  var limited: Bool

  static func combine(property: String, current: [Row], prior: [Row], terms: [Row], end: String)
    -> Self
  {
    var pages = [String: Page]()
    for r in prior {
      guard let address = r.keys.first else { continue }
      pages[address, default: Page(path: address)].previous = Int(r.clicks)
    }
    for r in current {
      guard let address = r.keys.first else { continue }
      var page = pages[address] ?? Page(path: address)
      page.clicks = Int(r.clicks)
      page.impressions = Int(r.impressions)
      page.position = r.position
      pages[address] = page
    }
    var other = [String: Set<String>]()
    for r in terms where r.keys.count == 2 && r.impressions >= 5 {
      other[r.keys[1], default: []].insert(r.keys[0])
    }
    for r in terms where r.keys.count == 2 {
      let url = r.keys[0]
      let query = r.keys[1]
      guard var p = pages[url] else { continue }
      if r.position >= 4 && r.position <= 10 && p.queries.count < 8 {
        p.queries.append("\(query) · #\(Int(r.position.rounded()))")
      }
      if let paths = other[query], paths.count > 1, paths.contains(url), p.shared.count < 5 {
        p.shared.append(
          query + " · " + paths.filter { $0 != url }.sorted().prefix(2).joined(separator: ", "))
      }
      pages[url] = p
    }
    return Self(
      property: property, fetched: Date(), end: end,
      pages: pages.values.sorted {
        $0.loss == $1.loss ? $0.impressions > $1.impressions : $0.loss > $1.loss
      }, limited: [current, prior, terms].contains { $0.count == 25000 })
  }
}

enum SearchPerformance {
  static let scope = "https://www.googleapis.com/auth/webmasters.readonly"
  struct Credentials: Codable {
    let client_id, client_secret, refresh_token: String
  }
  struct Access: Decodable {
    let access_token: String
    let scope: String?
  }
  static func key(_ service: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
      kSecAttrAccount as String: "webmasters.readonly",
    ]
  }
  static let own = "com.nicklafferty.Folio.searchconsole"
  static let editorial = "com.nicklafferty.nick-links.searchconsole"
  static func credentialsAsync(_ service: String) async throws -> Credentials {
    try await Task.detached { try credentials(service) }.value
  }
  static func credentials(_ service: String) throws -> Credentials {
    var item = key(service)
    item[kSecReturnData as String] = true
    var value: CFTypeRef?
    guard SecItemCopyMatching(item as CFDictionary, &value) == errSecSuccess,
      let data = value as? Data,
      let creds = try? JSONDecoder().decode(Credentials.self, from: data)
    else {
      throw Failure("No accessible read-only login. Connect Google or allow access in Keychain.")
    }
    return creds
  }
  static func store(_ creds: Credentials, service: String) throws {
    let data = try JSONEncoder().encode(creds)
    var item = key(service)
    item[kSecValueData as String] = data
    item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    let status = SecItemAdd(item as CFDictionary, nil)
    if status == errSecDuplicateItem {
      guard
        SecItemUpdate(key(service) as CFDictionary, [kSecValueData as String: data] as CFDictionary)
          == errSecSuccess
      else { throw Failure("Could not update Keychain.") }
    } else if status != errSecSuccess {
      throw Failure("Could not save the read-only login.")
    }
  }
  static func send(_ request: URLRequest) async throws -> Data {
    let session = URLSession(configuration: .ephemeral)
    defer { session.finishTasksAndInvalidate() }
    let (data, response) = try await session.data(for: request)
    guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
      throw problem(request, status: (response as? HTTPURLResponse)?.statusCode ?? 0, data: data)
    }
    return data
  }
  static func post<T: Decodable>(_ request: URLRequest) async throws -> T {
    try JSONDecoder().decode(T.self, from: await send(request))
  }
  static func tokenRequest(_ fields: [String: String]) -> URLRequest {
    var req = URLRequest(
      url: URL(string: "https://oauth2.googleapis.com/token")!, timeoutInterval: 30)
    req.httpMethod = "POST"
    req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
    let allowed = CharacterSet.alphanumerics
    req.httpBody = Data(
      fields.map {
        $0.key + "=" + ($0.value.addingPercentEncoding(withAllowedCharacters: allowed) ?? "")
      }.joined(separator: "&").utf8)
    return req
  }
  static func problem(_ request: URLRequest, status: Int, data: Data) -> Failure {
    let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    if request.url?.host == "oauth2.googleapis.com" {
      switch payload?["error"] as? String {
      case "invalid_grant":
        return Failure("Google sign-in expired or was revoked. Sign in again with Google.")
      case "invalid_client", "deleted_client", "unauthorized_client":
        return Failure("Google rejected this client. Import a new Desktop app JSON file.")
      default:
        return Failure(
          "Google sign-in failed (\(status)). Check your Desktop app client and try again.")
      }
    }
    if status == 403 {
      let detail = payload?["error"] as? [String: Any]
      if (detail?["message"] as? String)?.localizedCaseInsensitiveContains("disabled") == true {
        return Failure("Enable the Google Search Console API in this client’s project, then retry.")
      }
      return Failure(
        "Check that this Google account can read the property and the Search Console API is enabled."
      )
    }
    if status == 429 { return Failure("Google’s request limit was reached. Try again later.") }
    let stage =
      request.url?.lastPathComponent == "sites" ? "list properties" : "read the search report"
    return Failure("Google couldn’t \(stage) (\(status)). Check property access and try again.")
  }
  static func authorize(_ c: Credentials, transport: (URLRequest) async throws -> Data) async throws
    -> Access
  {
    let access = try JSONDecoder().decode(
      Access.self,
      from: await transport(
        tokenRequest([
          "client_id": c.client_id, "client_secret": c.client_secret,
          "refresh_token": c.refresh_token, "grant_type": "refresh_token",
        ])))
    guard access.scope == scope else {
      throw Failure("Use a dedicated read-only Search Console login.")
    }
    return access
  }

  struct Properties: Decodable {
    struct Entry: Decodable { let siteUrl, permissionLevel: String }
    let siteEntry: [Entry]?
  }
  static func properties(_ c: Credentials, transport: (URLRequest) async throws -> Data = send)
    async throws -> [String]
  {
    let access = try await authorize(c, transport: transport)
    var request = URLRequest(
      url: URL(string: "https://www.googleapis.com/webmasters/v3/sites")!, timeoutInterval: 30)
    request.setValue("Bearer " + access.access_token, forHTTPHeaderField: "Authorization")
    let list = try JSONDecoder().decode(Properties.self, from: await transport(request))
    let values = (list.siteEntry ?? []).filter {
      ["siteOwner", "siteFullUser", "siteRestrictedUser"].contains($0.permissionLevel)
    }.map(\.siteUrl)
    guard !values.isEmpty else {
      throw Failure(
        "No readable properties. Verify a site in Search Console or choose another Google account.")
    }
    return Array(Set(values)).sorted()
  }
  static func read(property: String, service: String) async throws -> SearchReport {
    guard service == editorial || service.hasPrefix(own + ".") else {
      throw Failure("Reconnect Search Console.")
    }
    return try await query(
      property: property, c: credentials(service), now: Date(), transport: send)
  }
  static func query(
    property: String, c: Credentials, now: Date, transport: (URLRequest) async throws -> Data
  ) async throws -> SearchReport {
    guard
      property.hasPrefix("sc-domain:") || property.hasPrefix("https://")
        || property.hasPrefix("http://"),
      let part = property.addingPercentEncoding(withAllowedCharacters: .alphanumerics),
      let endpoint = URL(
        string: "https://www.googleapis.com/webmasters/v3/sites/" + part + "/searchAnalytics/query")
    else {
      throw Failure(
        "Enter sc-domain:example.com or the full URL prefix, including its final slash.")
    }
    let access = try await authorize(c, transport: transport)
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.dateFormat = "yyyy-MM-dd"
    format.timeZone = TimeZone(identifier: "America/Los_Angeles")
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = format.timeZone
    func ago(_ days: Int) -> String {
      format.string(from: calendar.date(byAdding: .day, value: -days, to: now)!)
    }
    func rows(_ start: Int, _ end: Int, _ dimensions: [String]) async throws -> [SearchReport.Row] {
      try Task.checkCancellation()
      var req = URLRequest(url: endpoint, timeoutInterval: 45)
      req.httpMethod = "POST"
      req.setValue("Bearer " + access.access_token, forHTTPHeaderField: "Authorization")
      req.setValue("application/json", forHTTPHeaderField: "Content-Type")
      req.httpBody = try JSONSerialization.data(withJSONObject: [
        "startDate": ago(start), "endDate": ago(end),
        "type": "web", "dimensions": dimensions, "dataState": "final", "rowLimit": 25000,
      ])
      let response = try JSONDecoder().decode(
        SearchReport.Response.self, from: await transport(req))
      return response.rows ?? []
    }
    let current = try await rows(92, 3, ["page"])
    let prior = try await rows(182, 93, ["page"])
    let terms = try await rows(92, 3, ["page", "query"])
    return .combine(property: property, current: current, prior: prior, terms: terms, end: ago(3))
  }
}
