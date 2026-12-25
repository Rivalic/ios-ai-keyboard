import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

enum WritingAction: String, CaseIterable {
    case grammar, rewrite, tone, translate
}

/// Version 2 returns one batch of genuinely distinct suggestions per chosen mode.
enum RewriteMode: String, CaseIterable {
    case general, casual, formal, shorten, expand
    case continueWriting = "continue"

    var title: String {
        switch self {
        case .general: return "General"
        case .casual: return "Casual"
        case .formal: return "Formal"
        case .shorten: return "Shorten"
        case .expand: return "Expand"
        case .continueWriting: return "Continue writing"
        }
    }
    var appendOnly: Bool { self == .continueWriting }
}

enum WritingApproval { case syntheticDemo, paidExcerpt }

struct WritingConfiguration {
    let bridge: BridgeConfiguration?
    let approval: WritingApproval?
    let hasFullAccess: Bool
}

struct WritingResult: Equatable {
    enum Source: Equatable { case offline, remote }
    let text: String
    let source: Source
}

enum WritingServiceError: LocalizedError {
    case emptyText
    case textTooLong
    case invalidParameter
    case cloudUnavailable
    case invalidEndpoint
    case unauthorized, confirmationRejected, throttled, providerUnavailable
    case badResponse, noSuggestions
    case responseTooLarge
    case networkUnavailable

    var errorDescription: String? {
        // Generic, actionable messages only: don't surface URL text, typed
        // content, provider response bodies or other private details in errors.
        switch self {
        case .emptyText: return "Choose some text first."
        case .textTooLong: return "Choose a shorter passage to edit."
        case .invalidParameter: return "Choose a tone or target language."
        case .cloudUnavailable: return "Advanced writing needs your enabled cloud endpoint, permission and keyboard Full Access."
        case .invalidEndpoint: return "Configure a valid HTTPS writing endpoint in the app."
        case .unauthorized: return "Your keyboard token is invalid or expired. Replace it in the companion app and pair again."
        case .confirmationRejected: return "The bridge rejected this confirmation. Check that the free-demo or paid mode matches the server."
        case .throttled: return "The writing service reached its request limit. Try again later."
        case .providerUnavailable: return "The bridge could not reach Gemini or its server configuration is incomplete."
        case .noSuggestions: return "No complete, distinct suggestions were available. Try a shorter passage or another mode."
        case .badResponse: return "The writing endpoint returned an unsupported response."
        case .responseTooLarge: return "The writing endpoint returned too much text. Try a shorter passage."
        case .networkUnavailable: return "Cloud writing is unavailable. Check your connection and endpoint."
        }
    }
}

/// Injection point for deterministic tests; implementations return only a capped JSON body.
protocol WritingTransport {
    func send(_ request: URLRequest) async throws -> Data
}

/// User-initiated, preview-only writing helper. No auto-send, no timer,
/// no third-party SDK, no embedded API key and no document mutation.
struct WritingService {
    static let maximumInputBytes = 8_192
    static let maximumOutputBytes = 16_384
    static let maximumResponseBytes = 65_536
    static let maximumCandidateCount = 10
    static let maximumBatchTextBytes = 40_000
    static let batchRequestTimeout: TimeInterval = 18
    private let engine: AIEngine
    private let transport: WritingTransport

    init(engine: AIEngine = AIEngine(), transport: WritingTransport = HTTPSWritingTransport()) {
        self.engine = engine
        self.transport = transport
    }

    static func validatedEndpoint(_ url: URL?) -> URL? {
        url.flatMap { BridgeConfiguration.validatedEndpoint($0.absoluteString) }
    }


    /// V1 and V2 authenticate and attest the same way. No token can appear
    /// outside the Authorization header, and no network call happens here.
    private func authorizedRequest(configuration: WritingConfiguration, timeout: TimeInterval) throws -> URLRequest {
        guard configuration.hasFullAccess, let bridge = configuration.bridge,
              let approval = configuration.approval,
              (bridge.mode == .demo && approval == .syntheticDemo) ||
              (bridge.mode == .paid && approval == .paidExcerpt) else {
            throw WritingServiceError.cloudUnavailable
        }
        var request = URLRequest(url: bridge.endpoint, cachePolicy: .reloadIgnoringLocalCacheData,
                                 timeoutInterval: timeout)
        request.httpMethod = "POST"
        request.setValue("Bearer \(bridge.token)", forHTTPHeaderField: "Authorization")
        request.setValue("yes", forHTTPHeaderField: "X-AK-User-Confirmed")
        if approval == .syntheticDemo {
            request.setValue("synthetic-only", forHTTPHeaderField: "X-AK-Demo-Text")
        }
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        return request
    }

    /// One model request, no parallel per-candidate calls or automatic retries.
    /// Never pad the server's actual suggestions to ten.
    func alternatives(for mode: RewriteMode, text: String,
                      configuration: WritingConfiguration) async throws -> [String] {
        try Task.checkCancellation()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WritingServiceError.emptyText
        }
        guard text.count <= 800, text.utf8.count <= 3_000 else {
            throw WritingServiceError.textTooLong
        }
        struct Body: Encodable { let version = 2; let action: String; let text: String }
        do {
            var request = try authorizedRequest(configuration: configuration, timeout: Self.batchRequestTimeout)
            request.httpBody = try JSONEncoder().encode(Body(action: mode.rawValue, text: text))
            try Task.checkCancellation()
            let data = try await transport.send(request)
            try Task.checkCancellation()
            return try Self.decodeAlternatives(data, mode: mode, original: text)
        } catch {
            try Task.checkCancellation()
            if error is CancellationError { throw CancellationError() }
            if let error = error as? WritingServiceError { throw error }
            throw WritingServiceError.networkUnavailable
        }
    }

    /// Validate untrusted server responses independently. Normalize only for
    /// comparisons; preserve exact candidate bytes/spacing for preview and apply.
    static func decodeAlternatives(_ data: Data, mode: RewriteMode, original: String) throws -> [String] {
        struct Batch: Decodable { let version: Int; let candidates: [String] }
        guard data.count <= maximumResponseBytes else { throw WritingServiceError.responseTooLarge }
        guard let batch = try? JSONDecoder().decode(Batch.self, from: data), batch.version == 2,
              batch.candidates.count <= maximumCandidateCount
        else { throw WritingServiceError.badResponse }
        guard batch.candidates.reduce(0, { $0 + $1.utf8.count }) <= maximumBatchTextBytes,
              batch.candidates.allSatisfy({ $0.count <= 1_000 && $0.utf8.count <= 5_000 })
        else { throw WritingServiceError.responseTooLarge }

        func comparable(_ value: String) -> String {
            value.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
                .precomposedStringWithCompatibilityMapping.lowercased()
        }
        let originalKey = comparable(original)
        let originalLength = original.trimmingCharacters(in: .whitespacesAndNewlines).count
        var seen = Set<String>(), result: [String] = []
        for candidate in batch.candidates {
            let key = comparable(candidate)
            guard !key.isEmpty, key != originalKey, !seen.contains(key),
                  !candidate.unicodeScalars.contains(where: {
                      // Keep meaningful ZWJ, Indic joins and direction marks.
                      switch $0.value {
                      case 0...8, 11...12, 14...31, 127...159: return true
                      default: return false
                      }
                  }) else { continue }
            let length = candidate.trimmingCharacters(in: .whitespacesAndNewlines).count
            if mode == .shorten, length >= originalLength { continue }
            if mode == .expand, length <= originalLength { continue }
            // A continuation that repeats the full source is not a suffix.
            if mode.appendOnly, key.hasPrefix(originalKey) { continue }
            seen.insert(key); result.append(candidate)
        }
        guard !result.isEmpty else { throw WritingServiceError.noSuggestions }
        return result
    }

    /// Call only after the person requests a specific action and confirms what
    /// text will be sent. Configuration must be captured for that request.
    func suggestion(for action: WritingAction, text: String, parameter: String? = nil,
                    configuration: WritingConfiguration) async throws -> WritingResult {
        try Task.checkCancellation()
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw WritingServiceError.emptyText
        }
        // Reject oversized selections instead of silently truncating and
        // accidentally replacing text the model never saw.
        guard text.count <= 2_000, text.utf8.count <= Self.maximumInputBytes else {
            throw WritingServiceError.textTooLong
        }

        func offline() -> WritingResult {
            WritingResult(text: engine.grammarCorrected(text), source: .offline)
        }

        guard var request = try? authorizedRequest(configuration: configuration, timeout: 12) else {
            if action == .grammar { return offline() }
            throw WritingServiceError.cloudUnavailable
        }
        let chosenParameter: String?
        switch action {
        case .tone, .translate:
            guard let value = parameter?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty, value.count <= 80, value.utf8.count <= 320 else {
                throw WritingServiceError.invalidParameter
            }
            chosenParameter = value
        case .grammar, .rewrite:
            chosenParameter = nil
        }

        struct RequestBody: Encodable {
            let action: String
            let text: String
            let parameter: String?
        }
        struct ResponseBody: Decodable { let text: String }

        do {
            try Task.checkCancellation()
            request.httpBody = try JSONEncoder().encode(
                RequestBody(action: action.rawValue, text: text, parameter: chosenParameter))
            let data = try await transport.send(request)
            try Task.checkCancellation()
            guard data.count <= Self.maximumResponseBytes else {
                throw WritingServiceError.responseTooLarge
            }
            guard let response = try? JSONDecoder().decode(ResponseBody.self, from: data),
                  !response.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw WritingServiceError.badResponse
            }
            guard response.text.count <= 4_000,
                  response.text.utf8.count <= Self.maximumOutputBytes else {
                throw WritingServiceError.responseTooLarge
            }
            return WritingResult(text: response.text, source: .remote)
        } catch {
            // Cancellation means discard the operation, not a late fallback preview.
            try Task.checkCancellation()
            if error is CancellationError { throw CancellationError() }
            if action == .grammar { return offline() }
            if let specific = error as? WritingServiceError { throw specific }
            throw WritingServiceError.networkUnavailable
        }
    }
}

struct HTTPSWritingTransport: WritingTransport {
    func send(_ request: URLRequest) async throws -> Data {
        // Keep this validation at the network boundary too, in case future
        // callers use the transport directly.
        guard WritingService.validatedEndpoint(request.url) != nil else {
            throw WritingServiceError.invalidEndpoint
        }
        return try await BoundedHTTPSRequest(limit: WritingService.maximumResponseBytes)
            .perform(request)
    }
}

/// Ephemeral single-request delegate. Caps actual response bytes as they
/// arrive (not just the stated Content-Length); no cookies, on-disk cache,
/// credentials, redirects or custom TLS trust overrides. Thread-safe because
/// URLSession delegate and Swift task cancellation can arrive concurrently.
private final class BoundedHTTPSRequest: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let lock = NSLock()
    private let limit: Int
    private var continuation: CheckedContinuation<Data, Error>?
    private var session: URLSession?
    private var data = Data()
    private var cancelled = false

    init(limit: Int) { self.limit = limit }

    func perform(_ request: URLRequest) async throws -> Data {
        try await withTaskCancellationHandler(operation: {
            try await withCheckedThrowingContinuation { continuation in
                self.lock.lock()
                if self.cancelled {
                    self.lock.unlock()
                    continuation.resume(throwing: CancellationError())
                    return
                }
                let configuration = URLSessionConfiguration.ephemeral
                configuration.urlCache = nil
                configuration.httpCookieStorage = nil
                configuration.urlCredentialStorage = nil
                configuration.httpShouldSetCookies = false
                configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
                // V2 allows one longer, bounded batch; V1 keeps its prior limit.
                let batch = request.timeoutInterval == WritingService.batchRequestTimeout
                configuration.timeoutIntervalForRequest = batch ? 18 : 12
                configuration.timeoutIntervalForResource = batch ? 24 : 18
                let session = URLSession(configuration: configuration,
                                         delegate: self, delegateQueue: nil)
                self.session = session
                self.continuation = continuation
                session.dataTask(with: request).resume()
                self.lock.unlock()
            }
        }, onCancel: { self.cancel() })
    }

    private func cancel() {
        lock.lock()
        cancelled = true
        lock.unlock()
        finish(.failure(CancellationError()))
    }

    private func finish(_ result: Result<Data, Error>) {
        lock.lock()
        let continuation = self.continuation
        self.continuation = nil
        let session = self.session
        self.session = nil
        data.removeAll(keepingCapacity: false)
        lock.unlock()
        session?.invalidateAndCancel()
        continuation?.resume(with: result)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        // Never send the entered text to a different location via redirects.
        completionHandler(nil)
        finish(.failure(WritingServiceError.badResponse))
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive response: URLResponse,
                    completionHandler: @escaping (URLSession.ResponseDisposition) -> Void) {
        guard let http = response as? HTTPURLResponse else {
            completionHandler(.cancel); finish(.failure(WritingServiceError.badResponse)); return
        }
        if !(200..<300).contains(http.statusCode) || http.mimeType?.lowercased() != "application/json" {
            let error: WritingServiceError
            switch http.statusCode {
            case 401: error = .unauthorized
            case 403: error = .confirmationRejected
            case 429: error = .throttled
            case 422: error = .noSuggestions
            case 500...599: error = .providerUnavailable
            default: error = .badResponse
            }
            completionHandler(.cancel); finish(.failure(error)); return
        }
        if response.expectedContentLength > Int64(limit) {
            completionHandler(.cancel)
            finish(.failure(WritingServiceError.responseTooLarge))
        } else {
            completionHandler(.allow)
        }
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask,
                    didReceive incoming: Data) {
        lock.lock()
        guard continuation != nil else { lock.unlock(); return }
        if incoming.count > limit - data.count {
            lock.unlock()
            finish(.failure(WritingServiceError.responseTooLarge))
        } else {
            data.append(incoming)
            lock.unlock()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    didCompleteWithError error: Error?) {
        if error != nil {
            finish(.failure(WritingServiceError.networkUnavailable))
        } else {
            lock.lock()
            let result = data
            lock.unlock()
            finish(.success(result))
        }
    }
}
