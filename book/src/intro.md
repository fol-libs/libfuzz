# Introduction

`libfuzz` is a pure-FOL (`fol` 0.11.1 or newer, `fol_model = "memo"`, `kind = "lib"`) fuzzy matching, extended query parsing, completion escalation, and ranking library with only `std` and `libunic@v0.1.0` as dependencies.

## Design Goals

1. **Zero panics on any input:** empty needles, empty haystacks, malformed UTF-8 sequences, huge lines, incomplete live-typing queries, and `k <= 0` top-K requests all return deterministic, safe values.
2. **Zero per-candidate allocations on the hot loop:** `Matcher` owns reusable `vec` scratch arenas (`hay_cps_ci`, `hay_cps_cs`, `hay_byte_starts`, `hay_byte_ends`, `hay_classes`, `hay_bonuses`, `first_pos`, `last_pos`, rolling DP rows, `trace_buf`, `decomp_buf`, and index scratch vectors) cleared via `.clear()` across candidates.
3. **Exact UTF-8 byte-span integrity:** every `MatchSpan` satisfies `0 <= byte_start < byte_end <= .len(text)` on valid UTF-8 scalar boundaries, keeping combining marks attached to their base character.
4. **Bounded DoS protection:** `FuzzConfig` caps `max_haystack_len` (`4096`), `max_needle_len` (`256`), and `max_dp_cells` (`65536`), gracefully falling back to O(N) boundary-aware greedy scoring when `M * W > max_dp_cells`.
5. **Formally verified invariants:** `fol code check` verifies 9 `thm[exp]` theorems (zero `admit;`) covering bonus clamping, live `bonus_for` output bounds, scoring weight ordering, leftover-tail penalty bounds, span ordering, live `span_is_valid` ordering, 2D DP flat cell indexing, `Quality` rank ordering, and positive single-character match scores.

## API Layers (`fun[exp]` vs `pro[exp]`)

FOL `0.8.x` enforces a strict purity boundary between `fun` (pure functions) and `pro` (procedures that mutate `[mut, bor]` scratch arenas or invoke `pro` routines like `libunic::norm::canonical_decompose_cp`):

| Layer | Qualifier | Key Exports |
|---|---|---|
| **Config, parsing, classification, quality, spans & frecency** | `fun[exp]` | `config_default`, `config_path`, `config_history`, `config_for_preset`, `matcher_new`, `matcher_default`, `classify_ascii`, `classify_cp`, `bonus_for`, `parse_query`, `parse_query_preset`, `starts_with_exact`, `starts_with_ignore_case`, `piece_match`, `piece_match_spans`, `classify_quality`, `classify_quality_cps`, `quality_rank`, `merge_spans`, `indices_to_byte_spans`, `split_highlight_segments`, `frecency_score`, `frecency_bonus` |
| **Reusable `Matcher`, ranking, escalation & one-shots** | `pro[exp]` | `matcher_set_config`, `matcher_prepare_haystack`, `matcher_eval_atom`, `matcher_score_str`, `matcher_match_str`, `matcher_score_query`, `matcher_match_query`, `matched_byte_spans`, `matched_char_indices`, `rank_items`, `rank_items_query`, `rank_items_with_offsets`, `rank_top_k`, `rank_top_k_query`, `rank_top_k_with_offsets`, `escalate_items`, `quick_score`, `quick_score_with`, `quick_match`, `quick_match_with` |

## Literal Needle vs Extended Query APIs

- **Single literal fuzzy needle (no query operators):** `quick_score`, `quick_score_with`, `quick_match`, `quick_match_with`, `matcher_score_str`, `matcher_match_str`.
- **Full extended query grammar (`AND`, `|`, `'`, `^`, `$`, `!`, escapes):** `parse_query`, `parse_query_preset`, `matcher_score_query`, `matcher_match_query`, `matched_byte_spans`, `matched_char_indices`, `rank_items`, `rank_items_query`, `rank_items_with_offsets`, `rank_top_k`, `rank_top_k_query`, `rank_top_k_with_offsets`.

## Package Architecture

All modules live as flat sibling files under `src/` sharing the single `libfuzz::*` package namespace with zero `ali[exp]` wrapper types:

- `src/types.fol` — Canonical enums, records, scoring constants, config constructors, and proofs.
- `src/classify.fol` — Static 256-byte ASCII lookup table, `libunic::props` Unicode fallback, transition bonus matrix, and diacritic/case normalization.
- `src/prefilter.fol` — O(N) forward/backward subsequence windowing and bounded greedy fallback.
- `src/sw.fol` — Optimal dual-matrix Smith-Waterman DP and 4-bit-per-cell affine-gap traceback.
- `src/highlight.fol` — Span validation, sorting/coalescing, index mapping, and UTF-8 segment splitting.
- `src/matcher.fol` — Reusable `Matcher` scratch arena, UTF-8 haystack preparation, and all 5 `AtomKind` evaluators.
- `src/query.fol` — Extended `fzf`/`skim`/`nucleo` parser and multi-atom AND/OR evaluator.
- `src/escalate.fol` — Piece prefix matcher, 6-level `Quality` classifier, `MatchPreset` helpers, and 4-tier escalation.
- `src/rank.fol` — Deterministic ranking, `O(N log k)` bounded min-heap top-K selection, and frecency helpers.
- `src/lib.fol` — Package imports and `quick_*` one-shot facade helpers.
