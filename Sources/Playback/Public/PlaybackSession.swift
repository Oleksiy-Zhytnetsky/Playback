//
//  PlaybackSession.swift
//  Playback
//
//  Created by Oleksiy Zhytnetsky on 29.11.2026.
//

import Foundation

/// A concurrency-safe HTTP data session that records and replays network responses.
///
/// Playback wraps Foundation's `URLSession` instead of subclassing it. Use the familiar
/// asynchronous data methods to perform requests in the session's fixed ``mode``.
/// Matching uses the method, URL without its fragment, and exact body bytes, not headers.
///
/// Recordings are stored in a single caller-selected JSON file. Sessions can share that
/// file within one process; writes are serialized and atomic. Concurrent hybrid misses
/// can perform independent live requests. No cross-process write coordination is provided.
///
/// - Important: Recording files may contain credentials and other sensitive data.
///   Playback does not automatically redact URLs, bodies, or response headers.
public final class PlaybackSession: Sendable {
    /// The operating mode selected when the session was created.
    public let mode: PlaybackMode

    private let storageURL: URL
    private let transport: Transport?

    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    /// Creates a session with an immutable mode and a caller-selected JSON recording file.
    ///
    /// An existing file is read and validated immediately. A missing file represents an
    /// empty collection and is created only after a successful live response is saved.
    /// The parent directory must already exist when writing. Replay never writes the file.
    /// Live requests use an ephemeral Foundation session with local response caching disabled.
    ///
    /// - Parameters:
    ///   - mode: How the session obtains responses.
    ///   - storageURL: A local file URL for the JSON recording collection.
    /// - Throws: ``PlaybackError/invalidStorageURL``, ``PlaybackError/storageReadFailed(underlying:)``,
    ///   or ``PlaybackError/unsupportedStorageVersion(_:)`` if the storage cannot be opened or validated.
    public convenience init(mode: PlaybackMode, storageURL: URL) throws {
        let transport: Transport?
        switch mode {
        case .replay:
            transport = nil
        case .record, .hybrid:
            let configuration = URLSessionConfiguration.ephemeral
            configuration.urlCache = nil
            configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
            let session = URLSession(configuration: configuration)
            transport = { request in
                try await session.data(for: request)
            }
        }
        try self.init(mode: mode, storageURL: storageURL, transport: transport)
    }

    init(mode: PlaybackMode, storageURL: URL, transport: Transport?) throws {
        let url = storageURL.absoluteURL
        try RecordingStore.validate(url)
        self.mode = mode
        self.storageURL = url
        self.transport = transport
    }

    /// Obtains the complete data and HTTP response for a request according to ``mode``.
    ///
    /// Supports HTTP and HTTPS requests with in-memory bodies. HTTP error status codes
    /// are returned and recorded normally, not thrown as errors. A replay reconstructs an
    /// `HTTPURLResponse` from the recorded final URL, status code, and exposed headers.
    ///
    /// - Parameter request: The request to record or match against stored recordings.
    /// - Returns: The complete response body and its response metadata. The response is
    ///   always an `HTTPURLResponse` on success, exposed as `URLResponse` for familiarity.
    /// - Throws: A ``PlaybackError`` on invalid requests, missing replay recordings,
    ///   invalid responses or storage failures; underlying network errors are propagated
    ///   unchanged. Cancellation may throw `CancellationError` or a transport cancellation error.
    ///   A live response is returned only after its recording has been saved successfully.
    public func data(for request: URLRequest) async throws -> (Data, URLResponse) {
        try Task.checkCancellation()
        let key = try RequestKey(request)

        switch self.mode {
        case .record:
            // Revalidate before making a live request if the file has changed since initialization.
            _ = try await RecordingStore.shared.lookup(key, in: self.storageURL)
        case .replay, .hybrid:
            if let recording = try await RecordingStore.shared.lookup(key, in: self.storageURL) {
                try Task.checkCancellation()
                do {
                    return (recording.body, try recording.makeResponse())
                } catch {
                    throw PlaybackError.storageReadFailed(underlying: error)
                }
            }
            if case .replay = self.mode {
                try Task.checkCancellation()
                throw PlaybackError.recordingNotFound
            }
        }

        try Task.checkCancellation()
        guard let transport else {
            preconditionFailure("A live Playback session requires a valid transport.")
        }
        let (data, response) = try await transport(request)
        try Task.checkCancellation()
        let recording = try RecordedResponse(data: data, response: response)
        try await RecordingStore.shared.save(recording, for: key, in: self.storageURL)
        return (data, response)
    }

    /// Obtains data and an HTTP response for a GET request to the specified URL.
    ///
    /// This convenience method uses a standard `URLRequest` without a request body.
    ///
    /// - Parameter url: The absolute HTTP or HTTPS URL to request.
    /// - Returns: The complete response body and its HTTP response metadata.
    /// - Throws: A ``PlaybackError`` on invalid requests, missing replay recordings,
    ///   invalid responses or storage failures; underlying network errors are propagated
    ///   unchanged. Cancellation may throw `CancellationError` or a transport cancellation error.
    ///   A live response is returned only after its recording has been saved successfully.
    public func data(from url: URL) async throws -> (Data, URLResponse) {
        try await data(for: URLRequest(url: url))
    }
}
