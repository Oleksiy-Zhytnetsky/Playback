//
//  PlaybackError.swift
//  Playback
//
//  Created by Oleksiy Zhytnetsky on 29.11.2026.
//

import Foundation

/// An error originating from Playback rather than the underlying network transport.
///
/// Errors thrown by `URLSession`, including transport failures, are propagated unchanged.
/// Storage errors retain their original underlying errors for inspection.
public enum PlaybackError: LocalizedError, Sendable {
    /// The supplied storage URL is not a local file URL designating a file.
    case invalidStorageURL

    /// The request is not a supported HTTP or HTTPS data request.
    ///
    /// The associated reason describes the validation failure.
    case invalidRequest(reason: String)

    /// No recording matches the request in replay mode.
    case recordingNotFound

    /// The live transport returned a response that is not a valid HTTP response with a URL.
    case nonHTTPResponse

    /// The recording file uses an unsupported schema version.
    ///
    /// The associated integer is the version found in the file.
    case unsupportedStorageVersion(Int)

    /// Reading, decoding, or validating the recording file failed.
    ///
    /// The associated error identifies the original failure.
    case storageReadFailed(underlying: any Error)

    /// Encoding or atomically writing the recording file failed.
    ///
    /// The associated error identifies the original failure.
    case storageWriteFailed(underlying: any Error)

    /// A localized-error description of the failure, including the underlying error when applicable.
    ///
    /// Underlying Foundation errors can contain file paths. Avoid logging these descriptions
    /// to untrusted destinations.
    public var errorDescription: String? {
        switch self {
        case .invalidStorageURL:
            return "Playback storage must be a local file URL designating a file."
        case .invalidRequest(let reason):
            return "Invalid Playback request: \(reason)"
        case .recordingNotFound:
            return "No recording matches the request."
        case .nonHTTPResponse:
            return "The transport did not return an HTTP response with a URL."
        case .unsupportedStorageVersion(let version):
            return "Unsupported Playback recording format version: \(version)."
        case .storageReadFailed(let underlying):
            return "Could not read Playback recordings: \(underlying.localizedDescription)"
        case .storageWriteFailed(let underlying):
            return "Could not save Playback recordings: \(underlying.localizedDescription)"
        }
    }
}
