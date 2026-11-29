//
//  Recording.swift
//  Playback
//
//  Created by Oleksiy Zhytnetsky on 29.11.2026.
//

import Foundation

internal struct Recording: Codable, Sendable {
    let request: RequestKey
    let response: RecordedResponse
}

internal struct RecordedResponse: Codable, Sendable {
    let url: URL
    let statusCode: Int
    let headers: [String: String]
    let body: Data

    init(data: Data, response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse,
              let url = http.url, RequestKey.isHTTP(url),
              (100...999).contains(http.statusCode) else {
            throw PlaybackError.nonHTTPResponse
        }
        self.url = url
        self.statusCode = http.statusCode
        self.headers = http.allHeaderFields.reduce(into: [:]) { result, field in
            result[String(describing: field.key)] = String(describing: field.value)
        }
        self.body = data
    }

    func makeResponse() throws -> HTTPURLResponse {
        guard RequestKey.isHTTP(url),
              (100...999).contains(self.statusCode),
              let response = HTTPURLResponse(
                url: self.url,
                statusCode: self.statusCode,
                httpVersion: nil,
                headerFields: self.headers
              ) else {
            throw InvalidRecording.response
        }
        return response
    }
}

internal struct RecordingFile: Codable, Sendable {
    static let currentVersion = 1

    let version: Int
    var recordings: [Recording]

    init() {
        version = Self.currentVersion
        recordings = []
    }

    func validate() throws {
        var keys = Set<RequestKey>()
        for recording in self.recordings {
            let key = recording.request
            guard !key.method.isEmpty, !key.url.contains("#"),
                  let url = URL(string: key.url), RequestKey.isHTTP(url) else {
                throw InvalidRecording.request
            }
            guard keys.insert(key).inserted else {
                throw InvalidRecording.duplicateRequest
            }
            _ = try recording.response.makeResponse()
        }
    }
}

internal enum InvalidRecording: LocalizedError {
    case request
    case response
    case duplicateRequest

    var errorDescription: String? {
        switch self {
        case .request: return "The file contains an invalid request key."
        case .response: return "The file contains an invalid HTTP response."
        case .duplicateRequest: return "The file contains duplicate request keys."
        }
    }
}
