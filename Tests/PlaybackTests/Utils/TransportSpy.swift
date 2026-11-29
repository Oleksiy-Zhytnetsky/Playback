//
//  TransportSpy.swift
//  Playback
//
//  Created by Oleksiy Zhytnetsky on 29.11.2026.
//

import Foundation
import Testing

internal actor TransportSpy {
    private(set) var calls = 0
    let status: Int
    let body: Data

    init(status: Int = 200, body: Data = Data([0, 255, 128, 42])) {
        self.status = status
        self.body = body
    }

    func fetch(_ request: URLRequest) throws -> (Data, URLResponse) {
        self.calls += 1
        let url = try #require(request.url)
        let response = try #require(HTTPURLResponse(
            url: url, statusCode: self.status, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/octet-stream", "X-Playback": "fixture"]
        ))
        return (self.body, response)
    }
}
