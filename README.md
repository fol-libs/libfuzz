# libfuzz

A pure-FOL (`fol` 0.11.1 or newer, `fol_model = "memo"`, `kind = "lib"`) Unicode-aware fuzzy matching, optimal Smith-Waterman scoring, extended query parsing, 4-tier completion escalation, frecency ranking, and UTF-8 highlight span library.

## Features

- **Optimal Smith-Waterman DP (`fzf` v2 / `nucleo`):** O(N) forward/backward prefilter, rolling 1D score-only DP, 4-bit-per-cell exact affine-gap traceback, scheme-aware bonuses (`Default`, `Path`, `History`), and bounded DoS greedy fallback.
- **Zero-Allocation Hot Loop:** Reusable `Matcher` scratch arena holds all DP rows, trace buffers, decoded scalars, byte-offset maps, and bonuses across candidates.
- **Full Unicode 16.0.0 Support (`libunic@v0.1.1`):** O(1) static 256-byte ASCII lookup table on the hot path, with Unicode properties, simple case folding, and NFC/NFD diacritic normalization preserving exact UTF-8 byte spans (combining marks stay attached).
- **Extended Query Grammar:** Space-separated AND atoms, `|` OR clauses, `'substring`, `^prefix`, `suffix$`, `^exact$`, `!negation` (`!`, `!'`, `!^`, `!$`, `!^$`), per-atom smart-case, and backslash escapes (`\ `, `\^`, `\'`, `\!`, `\|`, `\$`, `\\`).
- **`oslo`-Grade Completion & Ranking:** 4-tier first-non-empty-wins escalation (`Exact` -> `CaseFold` -> `Piece` -> `Fuzzy`), 6-level `Quality` tiers with flag-dash-transparent acronyms, `O(N log k)` bounded min-heap `rank_top_k`, and `runs / (1 + ln(1 + age_hours))` frecency blending.
- **Formally Verified Invariants:** 9 Lean-checked `thm[exp]` theorems (zero `admit;`) verified automatically by `fol code check`.

## Dependency

Add `libfuzz` to your `build.fol`:

```fol
build.add_dep({
    alias = "libfuzz",
    source = "git",
    target = "git+https://github.com/fol-libs/libfuzz.git",
    version = "tag:v0.1.1",
});
```

## Quickstart

### One-Shot Matching (`pro[exp]`)

`quick_score`, `quick_match`, `matcher_score_str`, and `matcher_match_str` match a **single literal fuzzy needle** (no extended operators). Use `parse_query`, `matcher_score_query`, `matcher_match_query`, `matched_byte_spans`, `rank_items`, or `rank_top_k` for the full extended query grammar (`AND`, `|`, `'`, `^`, `$`, `!`).

```fol
use libfuzz: pkg = {"libfuzz"};

pro[] example_quick(): non = {
    var score: opt[int] = libfuzz::quick_score("cargo build --release", "cbr");
    var res: opt[libfuzz::MatchResult] = libfuzz::quick_match_with(
        "src/matcher.fol", "match", libfuzz::config_path()
    );
    return;
};
```

### Zero-Alloc Top-K Picker Loop

```fol
use libfuzz: pkg = {"libfuzz"};

pro[] filter_files(items[bor]: vec[str], query_str: str): vec[libfuzz::RankedItem] = {
    var[mut] m: libfuzz::Matcher = libfuzz::matcher_new(libfuzz::config_path());
    return libfuzz::rank_top_k([mut, bor]m, query_str, items, 20, true);
};
```

### 4-Tier Shell Completion Escalation

```fol
use libfuzz: pkg = {"libfuzz"};

pro[] complete(candidates[bor]: vec[str], stem: str): libfuzz::EscalationResult = {
    var[mut] m: libfuzz::Matcher = libfuzz::matcher_default();
    return libfuzz::escalate_items(
        [mut, bor]m, stem, candidates, libfuzz::MatchPreset::Smart, false, true
    );
};
```

### Highlight Segments (Renderer-Agnostic)

```fol
use libfuzz: pkg = {"libfuzz"};

fun[] highlight(text: str, spans[bor]: vec[libfuzz::MatchSpan]): vec[libfuzz::HighlightSegment] = {
    return libfuzz::split_highlight_segments(text, spans);
};
```

## Development Commands

Build recipes live in `.make.lua` for [oslo](https://github.com/termworks/oslo):

```sh
oslo make fmt        # format all .fol sources
oslo make fmt-check  # fail if any file is unformatted
oslo make check      # typecheck and verify all Lean theorems
oslo make test       # run all test suites
oslo make verify     # fmt-check + check + test
oslo make build      # build static library liblibfuzz.a
```

## Documentation & Credits

- Full reference book: [`book/`](book/src/SUMMARY.md) (build with `mdbook build book`)
- Upstream attributions: [`ACKNOWLEDGMENT.md`](ACKNOWLEDGMENT.md)
- License: MIT ([`LICENSE`](LICENSE))
