# Unicode & Highlight Spans

`libfuzz` achieves full Unicode 16.0.0 correctness via `libunic@v0.1.0` while keeping pure-ASCII inputs on a zero-`libunic` fast path.

## Diacritic & Case Normalization

When `cfg.normalize_diacritics == true` (the default):

- **Precomposed NFC scalars** (`é`, `ï`, `Ü`, `É`) are decomposed with `libunic::norm::canonical_decompose_cp` into `Matcher.decomp_buf` (zero heap allocation after warmup) and mapped to their base scalar (`e`, `i`, `U`, `E`) before optional simple case folding.
- **Hangul syllables** (`U+AC00..U+D7A3`) are preserved intact rather than truncated to their leading jamo.
- **Decomposed NFD combining marks** (`Gc::Mn` and `Gc::Me`, such as `e` + `U+0301`) do not emit a separate matchable scalar during haystack preparation; instead they extend the preceding character's `hay_byte_ends`.

As a result, `"cafe"`, `"café"`, and `"cafe\u0301"` all match one another symmetrically, and:
- Matching `"cafe"` against NFC `"café au lait"` yields `MatchSpan { byte_start = 0, byte_end = 5, char_start = 0, char_end = 4 }` -> `"café"`.
- Matching `"cafe"` against NFD `"cafe\u0301 au lait"` yields `MatchSpan { byte_start = 0, byte_end = 6, char_start = 0, char_end = 4 }` -> `"café"` (the combining accent is never split away from its base letter).

## Multi-Byte & Malformed UTF-8 Safety

- 3-byte CJK scalars (`"東京タワー"`) and 4-byte emoji scalars (`"🚀 rocket 🔥"`) record exact UTF-8 byte offsets in `hay_byte_starts` and `hay_byte_ends`.
- Malformed byte sequences are decoded lossily via `libunic::utf8::decode_at` using WHATWG maximal-subpart replacement lengths without panicking or emitting out-of-bounds spans.

## Span Helpers (`src/highlight.fol`)

| Function | Behavior |
|---|---|
| `span_is_valid(sp, byte_len)` | Checks `0 <= byte_start < byte_end <= byte_len` |
| `merge_spans([bor]spans)` | Filters empty/invalid spans, sorts by `(byte_start, byte_end)`, and coalesces adjacent/overlapping spans (`next.byte_start <= cur.byte_end`) |
| `indices_to_byte_spans([bor]indices, [bor]starts, [bor]ends)` | Deduplicates/sorts normalized char indices, drops OOB entries, and coalesces contiguous byte runs |
| `split_highlight_segments(text, [bor]spans)` | Clamps spans to `[0, .len(text)]`, rejects spans landing inside a UTF-8 codepoint (`libunic::utf8::is_char_boundary`), merges them, and emits alternating `HighlightSegment { text, matched, byte_start, byte_end }` slices whose concatenation always equals `text` |

```fol
use libfuzz: pkg = {"libfuzz"};

pro[] demo_segments(text: str, query_str: str): vec[libfuzz::HighlightSegment] = {
    var[mut] m: libfuzz::Matcher = libfuzz::matcher_default();
    var spans: vec[libfuzz::MatchSpan] = libfuzz::matched_byte_spans([mut, bor]m, text, query_str);
    return libfuzz::split_highlight_segments(text, [bor]spans);
};
```
