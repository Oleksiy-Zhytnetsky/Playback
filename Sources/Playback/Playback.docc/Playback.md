# ``Playback``

Record HTTP responses and replay them deterministically from local JSON files.

## Overview

Playback is a dependency-free Swift 6 library for testing HTTP-based applications.
It provides a small asynchronous wrapper around Foundation networking. Choose a
mode when creating a ``PlaybackSession``: record live responses, replay fixtures
without network access, or combine both approaches in hybrid mode.

Playback supports iOS 18 and macOS 15 (Sequoia) or later. Its public types are
`Sendable`, allowing sessions to be shared across concurrent tasks.

## Topics

### Essentials

- <doc:GettingStarted>
- ``PlaybackSession``
- ``PlaybackMode``
- ``PlaybackError``

### Behaviour

- <doc:RequestMatching>
- <doc:RecordingStorage>

