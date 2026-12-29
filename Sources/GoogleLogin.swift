import AppKit
import CryptoKit
import Network

enum GoogleLogin {
  struct Client: Decodable {
    struct Installed: Decodable { let client_id, client_secret: String }
    let installed: Installed

    static func desktop(_ data: Data) -> Installed? {
      guard let client = try? JSONDecoder().decode(Self.self, from: data).installed,
        client.client_id.hasSuffix(".apps.googleusercontent.com"), !client.client_secret.isEmpty
      else { return nil }
      return client
    }

    static var bundled: Installed? {
      guard let url = Bundle.main.url(forResource: "FoldGoogle", withExtension: "json"),
        let data = try? Data(contentsOf: url) else { return nil }
      return desktop(data)
    }
  }
  struct Token: Decodable { let refresh_token, scope: String }
  static func code(_ line: String, state: String) -> String? {
    let fields = line.split(separator: " ")
    guard fields.count == 3, fields[0] == "GET", fields[1].hasPrefix("/?"),
      let items = URLComponents(string: String(fields[1]))?.queryItems,
      items.first(where: { $0.name == "state" })?.value == state
    else { return nil }
    return items.first(where: { $0.name == "code" })?.value
  }
  static func denied(_ line: String, state: String) -> Bool {
    let fields = line.split(separator: " ")
    guard fields.count == 3, fields[0] == "GET", fields[1].hasPrefix("/?"),
      let items = URLComponents(string: String(fields[1]))?.queryItems
    else { return false }
    return items.contains { $0.name == "state" && $0.value == state }
      && items.contains { $0.name == "error" }
  }
  static func authorizationURL(clientID: String, redirect: String, state: String, challenge: String) -> URL {
    var auth = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
    auth.queryItems = [
      "client_id": clientID, "redirect_uri": redirect, "response_type": "code",
      "scope": SearchPerformance.scope, "access_type": "offline",
      "prompt": "select_account consent",
      "state": state,
      "code_challenge": challenge, "code_challenge_method": "S256",
    ].map { URLQueryItem(name: $0.key, value: $0.value) }
    return auth.url!
  }

  static func connect(_ client: Client.Installed,
    present: @MainActor @Sendable (URL?) -> Void
  ) async throws -> SearchPerformance.Credentials {
    let state = UUID().uuidString
    let verifier = UUID().uuidString + UUID().uuidString
    let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64EncodedString()
      .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
    let params = NWParameters.tcp
    params.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
    let server = try NWListener(using: params)
    let queue = DispatchQueue(label: "Fold.GoogleLogin")
    let (events, output) = AsyncThrowingStream<String, Error>.makeStream()
    server.stateUpdateHandler = { status in
      if case .ready = status, let port = server.port { output.yield("http://127.0.0.1:\(port)/") }
      if case .failed(let error) = status { output.finish(throwing: error) }
    }
    server.newConnectionHandler = { connection in
      connection.start(queue: queue)
      queue.asyncAfter(deadline: .now() + 5) { connection.cancel() }
      connection.receive(minimumIncompleteLength: 1, maximumLength: 16384) { data, _, _, _ in
        guard let data,
          let line = String(decoding: data, as: UTF8.self).components(separatedBy: "\r\n").first,
          let code = code(line, state: state) ?? (denied(line, state: state) ? "" : nil)
        else {
          connection.cancel()
          return
        }
        let response =
          "HTTP/1.1 200 OK\r\nConnection: close\r\nContent-Type: text/plain\r\nCache-Control: no-store\r\n\r\nReturn to Fold to finish connecting."
        connection.send(
          content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
        output.yield(code)
        output.finish()
      }
    }
    defer {
      server.cancel()
      output.finish()
    }
    server.start(queue: queue)
    queue.asyncAfter(deadline: .now() + 180) {
      output.finish(throwing: Failure("Google sign-in timed out."))
    }
    var iterator = events.makeAsyncIterator()
    guard let redirect = try await iterator.next() else { throw CancellationError() }
    let address = authorizationURL(clientID: client.client_id, redirect: redirect,
      state: state, challenge: challenge)
    try Task.checkCancellation()
    await present(address)
    guard let token = try await iterator.next() else { throw CancellationError() }
    await present(nil)
    guard !token.isEmpty else {
      throw Failure("Sign-in canceled. Allow read-only access to continue.")
    }
    let result: Token = try await SearchPerformance.post(
      SearchPerformance.tokenRequest(
        [
          "client_id": client.client_id, "client_secret": client.client_secret, "code": token,
          "code_verifier": verifier, "redirect_uri": redirect, "grant_type": "authorization_code",
        ]))
    guard result.scope == SearchPerformance.scope else {
      throw Failure("Use a dedicated read-only login.")
    }
    try Task.checkCancellation()
    return .init(
      client_id: client.client_id, client_secret: client.client_secret,
      refresh_token: result.refresh_token)
  }
}
