# Request matching

Understand what makes two HTTP requests equivalent to Playback.

## Matching key

Playback derives a key from the method string (GET if unspecified), the absolute
URL string with its fragment removed, and the optional in-memory request body.
It compares URL strings as Foundation supplies them, without additional
normalization of host casing, default ports, escaping, trailing slashes or query
parameter order. Body bytes must match exactly. A missing body and an empty body
are distinct when Foundation preserves that distinction.

HTTP headers, cache policy, timeout, and other request settings do not participate
in matching. JSON is not canonicalized. Reordered JSON keys, whitespace changes,
and changed query parameter order can all cause replay misses.

## Limitations

Playback supports HTTP and HTTPS data requests, including requests with an
in-memory binary body. Requests with a body stream are rejected rather than read
or silently treated as empty. It does not implement uploads, downloads, streams,
WebSockets, delegates or background sessions.

If a server varies responses by a request header, cookie, or other unrecorded
context, use separate recording files for those contexts. Matching ignores headers
including authorization and content negotiation. A recording is not proof of
identity or authorization.

