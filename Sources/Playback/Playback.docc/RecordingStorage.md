# Recording storage

Understand persistence, concurrency, and the limits of recorded HTTP responses.

## File format

Each caller-selected file is a JSON object with a schema `version` and an array of
`recordings`. Each entry stores a matching request key and a response containing
the final response URL, HTTP status, exposed header fields, and full body. Data
values use Base64, including JSON or text bodies. Request headers are not stored.

A missing file represents an empty collection. Playback creates it only after a
successful live response is saved. It never creates parent directories. Existing
files are validated at initialization and reloaded for operations. Malformed,
unsupported, or unreadable files fail rather than being treated as cache misses.
Replay is read-only. The schema is versioned, but is not a public Swift API.

## Concurrency and cancellation

Sessions are immutable and `Sendable`. A shared internal actor serializes disk
operations across sessions in the same process, including the read-modify-write
transaction. Writes replace the file atomically. Multiple sessions may safely use
the same file in one process; independent processes and external writers must
coordinate themselves. Do not edit, move, or replace a file during active writes.

Network operations execute concurrently outside the storage actor. Identical
simultaneous hybrid misses can each perform a live request. The last successful
save wins for duplicate keys. Cancellation is checked before the network and
before committing a recording. A write that has already started may complete even
if the calling task is cancelled. Network cancellation is handled by Foundation.

The entire JSON collection is loaded for lookups and rewritten for saves. This
keeps the format and consistency simple but is intended for reasonably sized test
fixtures, not large archives or a high-throughput production cache.

## Response fidelity

A live request uses an ephemeral Foundation `URLSession` with local response
caching disabled. Foundation's normal transport behaviour (including redirects,
TLS and cookie handling) still applies. Replay reconstructs an `HTTPURLResponse`
with the final URL, status and string-valued headers exposed by Foundation, plus
the delivered body bytes. It does not reproduce wire-level header ordering or
multiplicity, intermediate redirects, protocol versions, timing, cookie-jar side
effects, authentication challenges, TLS state, or transport failures. Bodies are
what Foundation delivers, not necessarily the encoded bytes sent over the wire.

## Sensitive information

- Important: Recording files contain unencrypted data. Base64 is not encryption.
  URLs, bodies, response headers (including cookies), and redirect destinations
  may contain credentials, personal information, or proprietary content. Request
  headers are omitted, but that does not make recordings safe to share.

Use test accounts, review and sanitize fixtures before distribution, and keep
sensitive recording paths outside version control. On Apple platforms, choose a
file location permitted by the application sandbox. Playback does not implement
redaction, encryption, access control or retention policies.

