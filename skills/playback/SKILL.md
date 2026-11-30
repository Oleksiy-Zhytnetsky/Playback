---
name: playback
description: Record and replay HTTP API responses in Swift with Playback for iOS and macOS. Use when adding deterministic offline unit or integration tests, network fixtures, CI tests without a live backend, or hybrid recording and replay to a Foundation URLSession-based client.
license: MIT
compatibility: Swift 6, Xcode 16 or later, iOS 18 or later, macOS 15 (Sequoia) or later. Live recording requires access to the target HTTP API.
metadata:
  version: "v1.0.0"
---

# Playback

Playback is a Swift package wrapping Foundation's asynchronous HTTP data requests. It stores request-response pairs in a caller-selected JSON file and can replay them without contacting the server. It is not a `URLSession` subclass, a global interceptor, or a production HTTP cache.

## 1. Add the dependency

- Xcode: **File > Add Package Dependencies > Add Local**, select the Playback directory containing `Package.swift`, and link the `Playback` product to the consuming target. For a hosted iOS unit-test target, link it to the test target only if production code does not use Playback.
- For a remote package, use the actual repository URL and select exact version `1.0.0` (the `v1.0.0` release). Do not invent a repository URL; obtain it from the user or existing project configuration.
- In an SPM consumer, merge these entries into the existing manifest; adjust the local path relative to that manifest:

```swift
// Package-level dependencies:
.package(path: "../Playback")

// Consuming target's dependencies:
.product(name: "Playback", package: "Playback")
```

For a remote dependency, replace the local declaration with `.package(url: playbackRepositoryURL, exact: "1.0.0")`, where `playbackRepositoryURL` is the actual repository URL string. Use its package identity in the product dependency.

Use Swift 6 and minimum deployment targets iOS 18 / macOS 15. Import `Foundation` and `Playback` in consuming Swift files. Playback uses Foundation at runtime; its released manifest also declares `SwiftLintPlugins` for build-time linting, which SPM may need to resolve and Xcode may ask to authorize. Offline HTTP replay does not guarantee offline dependency resolution.

## 2. Public API

The complete explicitly declared public API consists of three `Sendable` types:

```swift
public enum PlaybackMode: Sendable {
    case record
    case replay
    case hybrid
}

public final class PlaybackSession: Sendable {
    public let mode: PlaybackMode
    public convenience init(mode: PlaybackMode, storageURL: URL) throws
    public func data(for request: URLRequest) async throws -> (Data, URLResponse)
    public func data(from url: URL) async throws -> (Data, URLResponse)
}

public enum PlaybackError: LocalizedError, Sendable {
    case invalidStorageURL
    case invalidRequest(reason: String)
    case recordingNotFound
    case nonHTTPResponse
    case unsupportedStorageVersion(Int)
    case storageReadFailed(underlying: any Error)
    case storageWriteFailed(underlying: any Error)
    public var errorDescription: String? { get }
}
```

These are signatures, not replacement implementations. The initializer is synchronous and throwing; the data methods are asynchronous and throwing. Successful calls return an `HTTPURLResponse` exposed as `URLResponse` and complete body `Data`. `data(from:)` constructs a GET request. The session's mode is immutable; create a new session to change modes. Storage URL, transport injection initializer, and storage/matching models are not public API.

## 3. Choose a mode explicitly

| Mode | Existing match | Missing match | Writes |
| --- | --- | --- | --- |
| `.record` | Fetch live and replace | Fetch live | Save every valid live response |
| `.replay` | Return stored response | Throw `PlaybackError.recordingNotFound` | Never |
| `.hybrid` | Return stored response | Fetch live and save | Only live misses |

Use `.replay` for strict offline tests and routine CI. Use `.record` to deliberately capture or refresh fixtures, and `.hybrid` only when live fallback is permitted. Invalid or unreadable storage is an error in every mode, not a miss; `.record` also validates the file before networking. Transport failures are thrown unchanged and never recorded. HTTP 4xx/5xx are normal responses and are recorded and replayed.

Before making live requests, confirm the intended endpoint, credentials and permission to perform the operation. Recording or hybrid misses can execute real mutations (POST, PUT, PATCH, DELETE); use an authorized test backend. Never silently enable live fallback to fix a failed offline test.

## 4. Record and replay

Use a writable local file URL with an existing parent directory. The following helper deliberately records one request and verifies that a fresh session can replay it; call it only during an authorized live capture, supplying your real test endpoint and fixture path.

```swift
import Foundation
import Playback

func captureAndReplay(endpoint: URL, file: URL) async throws -> Bool {
    let request = URLRequest(url: endpoint)
    let recorder = try PlaybackSession(mode: .record, storageURL: file)
    let (original, liveResponse) = try await recorder.data(for: request)

    let replay = try PlaybackSession(mode: .replay, storageURL: file)
    let (saved, replayResponse) = try await replay.data(for: request)

    return original == saved
        && (liveResponse as? HTTPURLResponse)?.statusCode
            == (replayResponse as? HTTPURLResponse)?.statusCode
}
```

The live call returns only after saving succeeds. For hybrid behaviour, create a session with `.hybrid` and call the same data methods. A missing file is an empty collection, not an initialization failure. The first successful live save creates it; replay never creates it.

For temporary writable test storage:

```swift
let directory = FileManager.default.temporaryDirectory
    .appendingPathComponent(UUID().uuidString, isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: directory) }
let file = directory.appendingPathComponent("recordings.json")
// Use file with PlaybackSession inside this scope.
```

For committed fixtures, add the JSON file to the test target's resources. In an Xcode XCTest bundle, use `Bundle(for: SomeTestCase.self)`; in an SPM test target, declare `.copy("Fixtures/recordings.json")` and use `Bundle.module`. Resolve the actual resource URL and fail explicitly if missing. Use the resource directly for replay; copy it to writable storage before recording or testing hybrid misses.

## 5. Integrate with a networking client

Prefer dependency injection rather than duplicating application code or trying to substitute a `PlaybackSession` for a property typed `URLSession`. The following is a consumer-owned transport abstraction, not Playback API:

```swift
import Foundation
import Playback

typealias HTTPTransport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

func liveTransport() -> HTTPTransport {
    let session = URLSession(configuration: .ephemeral)
    return { request in try await session.data(for: request) }
}

func replayTransport(file: URL) throws -> HTTPTransport {
    let session = try PlaybackSession(mode: .replay, storageURL: file)
    return { request in try await session.data(for: request) }
}
```

Inject either closure into the same client, keeping request construction, response decoding, status handling and assertions identical. The client should check HTTP status codes and decode response bodies itself. Playback does not throw merely because the status is outside 2xx.

For example, in an existing XCTest test target (add `recordings.json` to its bundle and use the exact URL recorded in it):

```swift
import Foundation
import Playback
import XCTest

final class OfflineAPITests: XCTestCase {
    func testRecordedResponse() async throws {
        let file = try XCTUnwrap(Bundle(for: Self.self).url(
            forResource: "recordings", withExtension: "json"
        ))
        let session = try PlaybackSession(mode: .replay, storageURL: file)
        let endpoint = try XCTUnwrap(URL(string: "https://example.invalid/items"))
        let (data, response) = try await session.data(from: endpoint)
        let http = try XCTUnwrap(response as? HTTPURLResponse)
        XCTAssertEqual(http.statusCode, 200)
        XCTAssertFalse(data.isEmpty)
    }
}
```

The endpoint and assertions are illustrative; capture the equivalent request against an actual test API and use that URL and expected response. Keep XCTest or Swift Testing imports in test targets, not ordinary iOS app source files. Prefer the project's existing test framework. On newer Xcode projects, resolve default MainActor isolation issues in networking types/test helpers explicitly; do not suppress Swift 6 concurrency checks.

## 6. Match requests consistently

Playback matches only:

- HTTP method as supplied by Foundation (GET if absent).
- Absolute URL string with the fragment removed. No extra normalization of host casing, default port, path, escaping or query parameter order.
- Exact in-memory `httpBody` bytes. Nil and empty bodies differ when Foundation preserves the distinction.

Headers (including Authorization, cookies, Accept and Content-Type), timeouts and cache policies do not participate. JSON is not canonicalized. When building a JSON request, make serialization stable in both capture and replay:

```swift
import Foundation

struct Search: Encodable {
    let query: String
}

func searchRequest(endpoint: URL, query: String) throws -> URLRequest {
    var request = URLRequest(url: endpoint)
    request.httpMethod = "POST"
    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    request.httpBody = try encoder.encode(Search(query: query))
    return request
}
```

Keep query ordering, encoding, base URLs and body generation consistent. For time-dependent fields or random IDs, inject deterministic test values. Use separate fixtures for different users, locales, authorization contexts or other header-dependent responses. Replay is not an authorization check.

Only absolute HTTP(S) URLs with a host and nonempty methods are supported. Use `httpBody`, not `httpBodyStream`. Upload/download task APIs, streaming, WebSockets, delegates, background sessions and custom URLSession configuration are not exposed.

## 7. Storage, safety and concurrency

- Each file contains schema `version: 1` and a `recordings` array. Schema version 1 is separate from framework version v1.0.0. Request keys contain method, URL and optional body; responses contain final URL, status code, headers and body. Data is Base64 encoded. Prefer generating fixtures through the public API over depending on this internal schema.
- Use a local file URL, not a directory or remote URL. Create the parent directory yourself. Existing files are validated at initialization and reloaded for operations. Empty files are invalid JSON; a nonexistent file represents an empty collection.
- A repeated identical request has one stored response; a new recording replaces it. There is no response sequence, expiration, public deletion API or configurable matching/redaction.
- Sessions are immutable and `Sendable`; an internal shared actor serializes disk operations, with atomic writes, across sessions in one process. Independent processes, external writers and concurrent test runners must coordinate separately. Prefer unique writable fixture paths per test/process and never edit active files.
- Independent network requests can run concurrently. Identical simultaneous hybrid misses can each contact the server; the last successful save wins. No request coalescing is guaranteed.
- Cancellation is checked before network work and before committing recordings. An already-started atomic write may finish. Do not swallow cancellation or assume a cancelled/failed write undoes a live server operation.
- Recording files are unencrypted. URLs, bodies, response headers and redirect destinations can contain secrets or personal data. Request headers are omitted, but Base64 is not encryption. Use test credentials, review/sanitize fixtures before sharing or committing, and keep sensitive captures out of version control and logs. Playback has no automatic redaction or retention policy.
- Live transport uses an ephemeral Foundation `URLSession` with local response caching disabled. Replay reconstructs the final HTTP response and delivered body bytes, not wire-level headers/order/multiplicity, intermediate redirects, protocol version, timing, authentication challenges, TLS state, cookie side effects or transport errors. Do not claim replay validates the current backend, networking stack or security behaviour.
- Entire JSON files are loaded for lookups and rewritten for saves. Use reasonably sized test fixtures, not production caching or large archives.

## 8. Diagnose failures without changing the API

| Symptom | Action |
| --- | --- |
| `recordingNotFound` | Verify file exists and compare method, URL (including query order) and body bytes. Capture intentionally in a separate live run; retain replay for offline tests. |
| `invalidStorageURL` | Supply a local file URL designating a file, not a directory or network address. |
| `invalidRequest(reason:)` | Inspect the reason; ensure HTTP(S), a host, a nonempty method and no streamed body. |
| `nonHTTPResponse` | Check the transport/endpoint; Playback needs a valid HTTP response with a URL. |
| `unsupportedStorageVersion` | Use a v1 schema fixture; do not simply edit its version field. |
| `storageReadFailed` | Inspect underlying error, JSON structure, permissions and duplicate/invalid entries. Do not silently delete the fixture or fall back to live traffic. |
| `storageWriteFailed` | Inspect underlying error; create the parent directory, check permissions, and avoid writing to a read-only test bundle. The server may already have processed the request. |
| `URLError` or cancellation | Handle the original transport/cancellation error. These are not persisted; use a separate client-owned stub for deterministic transport-failure tests. |
| HTTP 4xx/5xx | Inspect `HTTPURLResponse.statusCode`; test the client's error mapping. They are not `PlaybackError`s. |
| Missing fixture resource | Check test target membership, Copy Bundle Resources or SPM resources, and bundle lookup/subdirectory. |
| Live HTTP blocked by ATS | For iOS test hosts, use HTTPS or an appropriate narrowly scoped Info.plist exception for the authorized test endpoint. Do not disable ATS globally. |
| `No such module Playback` | Resolve the package and link its product to the actual consuming target. |

`PlaybackError` conforms to `LocalizedError`; inspect associated underlying errors for storage failures and avoid exposing sensitive file paths. For example:

```swift
do {
    _ = try await session.data(for: request)
} catch PlaybackError.recordingNotFound {
    // Report a missing fixture; do not retry live implicitly.
    throw PlaybackError.recordingNotFound
} catch PlaybackError.storageReadFailed(let underlying) {
    // Inspect underlying locally, then preserve it when propagating.
    throw PlaybackError.storageReadFailed(underlying: underlying)
}
```

This fragment assumes existing `session` and `request` variables inside an async throwing scope; other errors propagate naturally.

## 9. Test and verify

1. Confirm the installed API is v1.0.0 and the package product is linked to the intended target.
2. Capture required responses with `.record` against an authorized test API, including relevant HTTP error statuses and distinct request bodies. Review fixtures for sensitive content.
3. Run equivalent assertions with a fresh `.replay` session and the server stopped or inaccessible. Include an unrecorded request and assert `PlaybackError.recordingNotFound`.
4. If hybrid is required, test a known hit offline, then an intentional live miss with a writable copy. Verify that a new replay session reads the added entry.
5. Run client tests with the project's existing test runner (`swift test` for SPM, Xcode Test or `xcodebuild test` for an app). Keep live capture/integration tests opt-in and separate from offline CI. Dependency setup and Apple SDK requirements remain separate from HTTP replay.

## Repository sources of truth

When working in the Playback repository, inspect `Package.swift`, `Sources/Playback/Public/PlaybackSession.swift`, `Sources/Playback/Public/PlaybackMode.swift` and `Sources/Playback/Public/PlaybackError.swift` for the exact released API. The DocC articles under `Sources/Playback/Playback.docc/` explain getting started, matching and storage; `Tests/PlaybackTests/PlaybackTests.swift` demonstrates framework behaviour. Internal test hooks and types are not available to consuming projects. Do not modify public API to solve an integration problem.
