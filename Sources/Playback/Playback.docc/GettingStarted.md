# Getting started

Create a session, record a response, and reuse the recording without network access.

## Add Playback

Add the Playback package to your Xcode project's package dependencies and link the
Playback library product to your test or application target. Import `Playback`
and `Foundation` wherever you use the library.

Choose a writable local file URL when recording. Its parent directory must exist.
For replay, the URL can point to a read-only fixture bundled with a test target.

## Record a response

The following snippet assumes you have a file URL named `recordingsURL` and an
HTTP or HTTPS URL named `endpoint` pointing at your API.

```swift
import Foundation
import Playback

let recorder = try PlaybackSession(mode: .record, storageURL: recordingsURL)
let (data, response) = try await recorder.data(from: endpoint)
```

A record session always contacts the server, including when the request has an
existing recording. The call returns only after the response is saved.

## Replay a response

```swift
let replay = try PlaybackSession(mode: .replay, storageURL: recordingsURL)
let (data, response) = try await replay.data(from: endpoint)
```

Replay never starts a live request. A miss throws
``PlaybackError/recordingNotFound``. This makes replay the appropriate mode for
tests that must be entirely independent of the network.

Use ``PlaybackMode/hybrid`` when you explicitly want to allow a live request on a
miss. Do not use hybrid mode for tests that require a strict offline guarantee.

## Inspect HTTP errors

An HTTP response with a 4xx or 5xx status is still a successful data operation
from Playback's perspective. Inspect the status code just as you would with
Foundation. Network transport errors are thrown unchanged and are not recorded.
