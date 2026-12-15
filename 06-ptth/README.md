# PTTH

Build a C3 library that parses HTTP requests incrementally for C and C++ callers.

## Interface

| Entry point | Description |
| --- | --- |
| `ptth_parser_run` | Feed a parser a buffer pointer and byte count |
| `on_*_part` | Receive a fragment of the method, URL, version, header name or header value |
| `on_*_end` | Signal the end of a field |

## Parsing rules

- Preserve the parsing phase between buffers.
- Propagate callback errors and stop requests to the caller.

## Acceptance test

Feed `GE` followed by `T /test`. The method callbacks must deliver `GE` and `T`, signal completion once, then deliver the URL fragment `/test`.

## Future ideas

- Parse request bodies and test every possible buffer split.
