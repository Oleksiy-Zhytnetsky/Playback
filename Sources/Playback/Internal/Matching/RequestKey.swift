//
//  RequestKey.swift
//  Playback
//
//  Created by Oleksiy Zhytnetsky on 29.11.2026.
//

import Foundation

internal struct RequestKey: Codable, Hashable, Sendable {
    let method: String
    let url: String
    let body: Data?

    init(_ request: URLRequest) throws {
        guard let url = request.url?.absoluteURL,
              Self.isHTTP(url) else {
            throw PlaybackError.invalidRequest(reason: "An absolute HTTP or HTTPS URL with a host is required.")
        }
        guard request.httpBodyStream == nil else {
            throw PlaybackError.invalidRequest(reason: "Streamed request bodies are not supported; use httpBody.")
        }

        let method = request.httpMethod ?? "GET"
        guard !method.isEmpty else {
            throw PlaybackError.invalidRequest(reason: "The HTTP method must not be empty.")
        }

        self.method = method
        self.url = String(url.absoluteString.prefix(while: { $0 != "#" }))
        self.body = request.httpBody
    }

    static func isHTTP(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else {
            return false
        }
        return true
    }
}
