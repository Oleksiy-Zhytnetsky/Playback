//
//  PlaybackMode.swift
//  Playback
//
//  Created by Oleksiy Zhytnetsky on 29.11.2026.
//
//

/// Determines how a ``PlaybackSession`` obtains HTTP responses.
public enum PlaybackMode: Sendable {
    /// Always performs a live request and saves its response, replacing any matching recording.
    case record

    /// Returns a matching recording without performing a network request.
    /// A missing recording causes the request to fail.
    case replay

    /// Returns a matching recording when available; otherwise performs a live request and saves its response.
    case hybrid
}
