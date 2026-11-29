import Foundation
import Testing
@testable import Playback

private func request(_ path: String = "/items") -> URLRequest {
    URLRequest(url: URL(string: "https://example.invalid\(path)")!)
}

private func session(_ mode: PlaybackMode, _ file: URL, _ spy: TransportSpy) throws -> PlaybackSession {
    try PlaybackSession(mode: mode, storageURL: file, transport: { try await spy.fetch($0) })
}

private func assertMissing(_ session: PlaybackSession, _ request: URLRequest) async throws {
    do {
        _ = try await session.data(for: request)
        Issue.record("Expected a missing recording")
    } catch PlaybackError.recordingNotFound {
    } catch {
        Issue.record("Unexpected error: \(error)")
    }
}

private struct PlaybackTests {
    @Test
    func recordAndReplayBinaryHTTPError() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let spy = TransportSpy(status: 503)
        let recorder = try session(.record, fixture.file, spy)
        let req = request()
        let (data, original) = try await recorder.data(for: req)
        #expect(await spy.calls == 1)
        #expect((original as? HTTPURLResponse)?.statusCode == 503)
        let before = try Data(contentsOf: fixture.file)
        let replay = try PlaybackSession(mode: .replay, storageURL: fixture.file)
        let (replayed, metadata) = try await replay.data(from: #require(req.url))
        let http = try #require(metadata as? HTTPURLResponse)
        #expect(replayed == data)
        #expect(http.statusCode == 503)
        #expect(http.url == original.url)
        #expect(http.value(forHTTPHeaderField: "X-Playback") == "fixture")
        #expect(try Data(contentsOf: fixture.file) == before)
    }

    @Test
    func hybridUsesNetworkOnlyOnSequentialMisses() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let spy = TransportSpy()
        let hybrid = try session(.hybrid, fixture.file, spy)
        #expect(!FileManager.default.fileExists(atPath: fixture.file.path))
        _ = try await hybrid.data(for: request())
        _ = try await hybrid.data(for: request())
        _ = try await hybrid.data(for: request("/other"))
        #expect(await spy.calls == 2)
        let reopened = try PlaybackSession(mode: .replay, storageURL: fixture.file)
        _ = try await reopened.data(for: request("/other"))
    }

    @Test
    func recordOverwritesWithoutAppendingDuplicate() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let old = TransportSpy(body: Data([1]))
        let new = TransportSpy(body: Data([2]))
        let first = try session(.record, fixture.file, old)
        let second = try session(.record, fixture.file, new)
        _ = try await first.data(for: request())
        _ = try await second.data(for: request())
        #expect(await old.calls == 1)
        #expect(await new.calls == 1)
        let replay = try PlaybackSession(mode: .replay, storageURL: fixture.file)
        #expect(try await replay.data(for: request()).0 == Data([2]))
        let file = try JSONDecoder().decode(RecordingFile.self, from: Data(contentsOf: fixture.file))
        #expect(file.recordings.count == 1)
    }

    @Test
    func matchingUsesMethodURLAndExactBodyButNotHeadersOrFragment() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let spy = TransportSpy()
        var original = request("/items?a=1&b=2#first")
        original.httpMethod = "POST"
        original.httpBody = Data("{\"a\":1}".utf8)
        original.setValue("secret-test-token", forHTTPHeaderField: "Authorization")
        _ = try await session(.record, fixture.file, spy).data(for: original)
        let replay = try PlaybackSession(mode: .replay, storageURL: fixture.file)
        var modified = original
        modified.url = URL(string: "https://example.invalid/items?a=1&b=2#second")!
        modified.setValue("different-token", forHTTPHeaderField: "Authorization")
        _ = try await replay.data(for: modified)
        let json = try String(contentsOf: fixture.file, encoding: .utf8)
        #expect(!json.contains("secret-test-token"))
        #expect(try JSONDecoder().decode(RecordingFile.self, from: Data(json.utf8)).recordings.first?.request.url == "https://example.invalid/items?a=1&b=2")
        modified.httpBody = Data("{ \"a\": 1 }".utf8)
        try await assertMissing(replay, modified)
        modified = original
        modified.httpMethod = "PUT"
        try await assertMissing(replay, modified)
        modified = original
        modified.url = URL(string: "https://example.invalid/items?b=2&a=1")!
        try await assertMissing(replay, modified)
    }

    @Test
    func missingReplayNeverCallsTransportOrCreatesFile() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let spy = TransportSpy()
        let replay = try session(.replay, fixture.file, spy)
        try await assertMissing(replay, request())
        #expect(await spy.calls == 0)
        #expect(!FileManager.default.fileExists(atPath: fixture.file.path))
    }

    @Test
    func concurrentSessionsDoNotLoseDistinctRecordings() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let spy = TransportSpy()
        let first = try session(.record, fixture.file, spy)
        let second = try session(.hybrid, fixture.file, spy)
        try await withThrowingTaskGroup(of: Void.self) { group in
            for index in 0..<16 {
                group.addTask {
                    let selected = index.isMultiple(of: 2) ? first : second
                    _ = try await selected.data(for: request("/items/\(index)"))
                }
            }
            try await group.waitForAll()
        }
        let replay = try PlaybackSession(mode: .replay, storageURL: fixture.file)
        for index in 0..<16 {
            _ = try await replay.data(for: request("/items/\(index)"))
        }
        #expect(await spy.calls == 16)
    }

    @Test
    func transportFailureIsPreservedAndNotRecorded() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let recorder = try PlaybackSession(mode: .record, storageURL: fixture.file) { _ in
            throw URLError(.timedOut)
        }
        do {
            _ = try await recorder.data(for: request())
            Issue.record("Expected the original transport error")
        } catch let error as URLError {
            #expect(error.code == .timedOut)
        }
        #expect(!FileManager.default.fileExists(atPath: fixture.file.path))
    }

    @Test
    func corruptAndUnsupportedStorageNeverTriggerHybridFallback() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let spy = TransportSpy()
        let hybrid = try session(.hybrid, fixture.file, spy)
        try Data("not JSON".utf8).write(to: fixture.file)
        do {
            _ = try await hybrid.data(for: request())
            Issue.record("Expected a decoding failure")
        } catch PlaybackError.storageReadFailed(let underlying) {
            #expect(underlying is DecodingError)
        }
        #expect(await spy.calls == 0)
        try Data("{\"version\":2}".utf8).write(to: fixture.file)
        do {
            _ = try PlaybackSession(mode: .replay, storageURL: fixture.file)
            Issue.record("Expected an unsupported schema version")
        } catch PlaybackError.unsupportedStorageVersion(let version) {
            #expect(version == 2)
        }
    }

    @Test
    func saveFailureRetainsUnderlyingError() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let spy = TransportSpy()
        let missingParent = fixture.directory.appendingPathComponent(
            "missing/playback_recordings.json"
        )
        let recorder = try session(.record, missingParent, spy)
        do {
            _ = try await recorder.data(for: request())
            Issue.record("Expected a write failure")
        } catch PlaybackError.storageWriteFailed(let underlying) {
            #expect((underlying as NSError).domain == NSCocoaErrorDomain)
        }
        #expect(await spy.calls == 1)
    }

    @Test
    func unsupportedRequestsAreRejectedBeforeTransport() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let spy = TransportSpy()
        let recorder = try session(.record, fixture.file, spy)
        var streamed = request()
        streamed.httpMethod = "POST"
        streamed.httpBodyStream = InputStream(data: Data([1]))
        for req in [URLRequest(url: fixture.file), streamed] {
            do {
                _ = try await recorder.data(for: req)
                Issue.record("Expected invalid request")
            } catch PlaybackError.invalidRequest {
            }
        }
        #expect(await spy.calls == 0)
    }

    @Test
    func cancellationBeforeRequestDoesNotUseTransport() async throws {
        let fixture = try Fixture()
        defer { fixture.cleanUp() }
        let spy = TransportSpy()
        let recorder = try session(.record, fixture.file, spy)
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await recorder.data(for: request())
        }
        do {
            _ = try await task.value
            Issue.record("Expected cancellation")
        } catch is CancellationError {
        }
        #expect(await spy.calls == 0)
    }
}
