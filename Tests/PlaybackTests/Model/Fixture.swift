//
//  Fixture.swift
//  Playback
//
//  Created by Oleksiy Zhytnetsky on 29.11.2026.
//

import Foundation

internal struct Fixture {
    let directory: URL
    let file: URL

    init() throws {
        self.directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: self.directory, withIntermediateDirectories: true)
        self.file = self.directory.appendingPathComponent("playback_recordings.json")
    }

    func cleanUp() {
        try? FileManager.default.removeItem(at: self.directory)
    }
}
