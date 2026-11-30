# Playback

A Swift library for iOS/macOS that records HTTP request–response pairs to local JSON files and replays them for reproducible tests without a live backend.

## Features

- Three operating modes: record, replay and hybrid.
- Familiar asynchronous `URLSession`-style API for HTTP and HTTPS data requests.
- Persistent, versioned JSON recordings, including binary bodies, HTTP status codes and response headers.
- Request matching by HTTP method, URL (excluding the fragment) and exact request body bytes.
- `Sendable` public types and atomic, concurrency-safe file writes within a single process.
- No third-party runtime dependencies.

Playback is designed for development and testing, including offline CI runs. It wraps `URLSession` rather than subclassing it or intercepting network traffic globally. Upload and download tasks, streaming, WebSockets and replay of transport errors are not supported.

## Requirements

- iOS 18.0+ or macOS 15.0+ (Sequoia)
- Swift 6.0+
- Xcode 16.0+ when using Xcode
- Swift Package Manager (SPM)

The package uses SwiftLint as a build-tool plugin. SPM must resolve this dependency, and Xcode may require plugin authorization. It is not a runtime dependency.

## Installation

### Xcode

1. Select **File → Add Package Dependencies…**.
2. Enter the Playback repository URL and select version `1.0.0` (release `v1.0.0`). Alternatively, choose **Add Local…** and select a local Playback directory containing `Package.swift`.
3. Add the `Playback` library product to the consuming target. If only tests use Playback, add it to the unit-test target only.
4. Import `Playback` in the Swift files that use it.

### Swift Package Manager

Add Playback to your existing `Package.swift`.

```swift
// Package dependencies
.package(url: "https://github.com/Oleksiy-Zhytnetsky/Playback.git", exact: "1.0.0")

// Consuming target dependencies
.product(name: "Playback", package: "Playback")
```

For a local checkout, replace the package declaration with:

```swift
.package(path: "../Playback")
```

Adjust the path relative to your `Package.swift` as needed.

## Usage

A `PlaybackSession` has an immutable mode and a caller-selected local JSON file.

| Mode | Matching recording exists | No matching recording |
| --- | --- | --- |
| `.record` | Fetch live and replace the recording | Fetch live and save |
| `.replay` | Return the recorded response | Throw `PlaybackError.recordingNotFound` |
| `.hybrid` | Return the recorded response | Fetch live and save |

### Record and replay

The following example assumes `endpoint` is an HTTP(S) `URL` for your test API and `recordingsURL` is a local file `URL` with an existing, writable parent directory. Run the recording step while the server is available; subsequent replay calls can run independently, including in CI.

```swift
import Foundation
import Playback

let recorder = try PlaybackSession(mode: .record, storageURL: recordingsURL)
let (liveData, liveResponse) = try await recorder.data(from: endpoint)

let player = try PlaybackSession(mode: .replay, storageURL: recordingsURL)
let (savedData, savedResponse) = try await player.data(from: endpoint)
```

### Hybrid mode and custom requests

```swift
var request = URLRequest(url: endpoint)
request.httpMethod = "POST"
request.setValue("application/json", forHTTPHeaderField: "Content-Type")
request.httpBody = Data(#"{"query":"Swift"}"#.utf8)

let session = try PlaybackSession(mode: .hybrid, storageURL: recordingsURL)
let (data, response) = try await session.data(for: request)
```

Both data methods return `(Data, URLResponse)`; the response is an `HTTPURLResponse` on success. HTTP 4xx and 5xx responses are recorded and replayed normally. Transport errors are propagated unchanged and are not recorded.

**Usage notes:**

- Use `.replay` for strictly offline tests. Hybrid misses and record calls perform real network requests, including requests that modify server state.
- Keep URL strings and body bytes consistent between recording and replay. Headers are ignored for matching; use separate fixtures when responses depend on authorization or other headers.
- Missing files are created on the first successful save, not at initialization. Replay is read-only and supports bundled test fixtures. Use writable copies when recording.
- Recording files are unencrypted and may contain sensitive URLs, bodies and response headers. Review and sanitize them before committing or sharing.

## Documentation

All public API symbols are documented with DocC. Open `Package.swift` in Xcode, select the Playback scheme, and choose **Product → Build Documentation** to browse the generated documentation.

The [DocC catalog](Sources/Playback/Playback.docc/) includes [Getting Started](Sources/Playback/Playback.docc/GettingStarted.md), [Request Matching](Sources/Playback/Playback.docc/RequestMatching.md) and [Recording Storage](Sources/Playback/Playback.docc/RecordingStorage.md). The repository also includes a [Swift Package Index configuration](.spi.yml) for DocC hosting.

## AI agents

Playback provides an [Agent Skill](skills/playback/SKILL.md) for v1.0.0, following the [Agent Skills specification](https://agentskills.io/specification). It covers installation, public API, usage rules and troubleshooting.

Copy the entire [`skills/playback`](skills/playback/) directory into your agent's project-level skills directory. For example, run the following from the root of your consuming project, replacing `/path/to/Playback` with the local checkout:

```bash
# Codex
mkdir -p .agents/skills
cp -R /path/to/Playback/skills/playback .agents/skills/

# Claude Code (alternative)
mkdir -p .claude/skills
cp -R /path/to/Playback/skills/playback .claude/skills/
```

For other compatible agents, use their documented skill installation location. Ask the agent to use the `playback` skill when integrating Playback or writing network tests.

## License

Playback is available under the MIT License. See [LICENSE](LICENSE) for details.
