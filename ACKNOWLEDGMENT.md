# Acknowledgments

`libfuzz` is a pure-FOL (`fol` 0.11.1 or newer) fuzzy matching, extended query parsing, completion escalation, and ranking library. Its algorithms, scoring weights, and ranking ergonomics build directly on the design of the following upstream open-source projects:

## [`helix-editor/nucleo`](https://github.com/helix-editor/nucleo) (`nucleo-matcher`)
- Optimal dual-matrix Smith-Waterman dynamic programming architecture and core scoring weights (`SCORE_MATCH = 16`, `PENALTY_GAP_START = 3`, `PENALTY_GAP_EXTENSION = 1`, `BONUS_BOUNDARY = 8`, `BONUS_CONSECUTIVE = 4`).
- Character class transition bonus matrix, prefix preference, path delimiter weighting, Unicode diacritic normalization, and reusable `Matcher` scratch arena design.

## [`junegunn/fzf`](https://github.com/junegunn/fzf) (`src/algo/algo.go` & extended search)
- fzf v2 Smith-Waterman recurrence including `BONUS_FIRST_CHAR_MULTIPLIER = 2`, `BONUS_CAMEL = 7`, `BONUS_BOUNDARY_WHITE = 10`, and `BONUS_BOUNDARY_DELIMITER = 9`.
- `Default`, `Path`, and `History` scoring schemes, forward/backward subsequence windowing, and the extended search grammar (`'exact`, `^prefix`, `suffix$`, `^exact$`, `!negation`, `|` OR clauses, smart-case, and backslash escapes).

## [`skim-rs/skim`](https://github.com/skim-rs/skim) (`fuzzy-matcher` SkimV2)
- Multi-atom highlight span coalescing, path basename preference behavior, and extended-query ergonomic conventions.

## [`jhawthorn/fzy`](https://github.com/jhawthorn/fzy)
- Reference baseline for gap-versus-boundary ranking invariants and tight-alignment preference verification tests.

## [`oslo`](https://github.com/termworks/oslo) (`oslo-ui`)
- 4-tier first-non-empty-wins completion escalation (`Exact` -> `CaseFold` -> `Piece` -> `Fuzzy`), `MatchPreset` (`Off`, `Tight`, `Smart`, `Loose`), and separator-delimited piece prefix matching (`f-b` -> `foo-bar`, `d-c` -> `docker-compose`).
- 6-level coarse `Quality` classification (`Exact` < `Prefix` < `Acronym` < `WordPrefix` < `Substring` < `Scattered`) with flag-dash-transparent acronyms (`cbr` -> `cargo build --release`), capped leftover-tail tie-breaking (`min(extra, 40) / 4`), and `runs / (1 + ln(1 + age_hours))` frecency blending.

## [`fol-libs/libunic`](https://github.com/fol-libs/libunic) (`libunic@v0.1.1`)
- Pure-FOL Unicode 16.0.0 UTF-8 decoding, scalar boundary checks, general category properties, simple case folding, and canonical NFD decomposition powering all non-ASCII paths in `libfuzz`.
