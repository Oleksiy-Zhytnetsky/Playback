//
//  RecordingStore.swift
//  Playback
//
//  Created by Oleksiy Zhytnetsky on 29.11.2026.
//

import Foundation

internal actor RecordingStore {
    // One coordinator prevents lost read-modify-write updates across sessions in this process.
    static let shared = RecordingStore()

    private struct VersionEnvelope: Decodable {
        let version: Int
    }

    nonisolated static func validate(_ url: URL) throws {
        guard url.isFileURL, !url.hasDirectoryPath,
              url.host == nil || url.host == "" || url.host == "localhost" else {
            throw PlaybackError.invalidStorageURL
        }
        _ = try Self.load(url)
    }

    func lookup(_ key: RequestKey, in url: URL) throws -> RecordedResponse? {
        try Task.checkCancellation()
        return try Self.load(url).recordings.first { $0.request == key }?.response
    }

    func save(_ response: RecordedResponse, for key: RequestKey, in url: URL) throws {
        try Task.checkCancellation()
        var file = try Self.load(url)
        let recording = Recording(request: key, response: response)
        if let index = file.recordings.firstIndex(where: { $0.request == key }) {
            file.recordings[index] = recording
        } else {
            file.recordings.append(recording)
        }

        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            let data = try encoder.encode(file)
            try Task.checkCancellation()
            try data.write(to: url, options: .atomic)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw PlaybackError.storageWriteFailed(underlying: error)
        }
    }

    private nonisolated static func load(_ url: URL) throws -> RecordingFile {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return RecordingFile()
        } catch {
            throw PlaybackError.storageReadFailed(underlying: error)
        }

        do {
            let decoder = JSONDecoder()
            let envelope = try decoder.decode(VersionEnvelope.self, from: data)
            guard envelope.version == RecordingFile.currentVersion else {
                throw PlaybackError.unsupportedStorageVersion(envelope.version)
            }
            let file = try decoder.decode(RecordingFile.self, from: data)
            try file.validate()
            return file
        } catch let error as PlaybackError {
            throw error
        } catch {
            throw PlaybackError.storageReadFailed(underlying: error)
        }
    }
}
