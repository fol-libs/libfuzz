# Scoring Model & Smith-Waterman

`libfuzz` implements the `nucleo` / `fzf` v2 dual-matrix Smith-Waterman alignment model over an O(N) prefiltered window.

## Scoring Weights

| Constant | Value | Meaning |
|---|---:|---|
| `SCORE_MATCH` | `16` | Base points per matched character |
| `PENALTY_GAP_START` | `3` | Penalty for opening a gap between matched characters |
| `PENALTY_GAP_EXTENSION` | `1` | Penalty per additional skipped character in a gap |
| `BONUS_BOUNDARY` | `8` | Word boundary after non-word punctuation (`-`, `_`, `.`, `@`, `=`) |
| `BONUS_NON_WORD` | `8` | Non-word character following whitespace |
| `BONUS_CAMEL` | `7` | CamelCase transition (`aB`) or non-digit to digit (`v2`) |
| `BONUS_CONSECUTIVE` | `4` | Minimum bonus for adjacent matched characters |
| `BONUS_FIRST_CHAR_MULTIPLIER` | `2` | Multiplier applied to the first matched character's boundary bonus |
| `BONUS_BOUNDARY_WHITE` | `10` | Word boundary after whitespace or start-of-string (`Default`/`History`) |
| `BONUS_BOUNDARY_DELIMITER` | `9` | Word boundary after structural delimiter (`/`, `\`, `:`, `;`, `\|`, `,`) in `Default` |
| `BONUS_PATH_DELIMITER` | `10` | Word boundary after `/` or `\` in `MatchScheme::Path` |
| `BONUS_PATH_FILENAME` | `6` | Extra bonus at the first character of the basename in `MatchScheme::Path` |
| `BONUS_PREFIX_MAX` | `4` | Early-position boost (`max(0, 4 - idx)`) when `prefer_prefix = true` |

## Character Classes & Transition Matrix

ASCII bytes `0..255` are classified in O(1) via a static 256-byte lookup table (`CC_WHITE`, `CC_NON_WORD`, `CC_DELIM`, `CC_PATH_SEP`, `CC_LOWER`, `CC_UPPER`, `CC_DIGIT`), falling back to `libunic::props` for codepoints `>= 128`.

`bonus_for(prev, cur, scheme)` specializes transitions for the three built-in schemes:

| Transition (`prev -> cur`) | `Default` | `Path` | `History` |
|---|---:|---:|---:|
| `cur == CC_WHITE` | `0` | `0` | `0` |
| `CC_WHITE -> word` | `10` | `8` | `10` |
| `CC_PATH_SEP -> word` | `9` | `10` | `8` |
| `CC_DELIM -> word` | `9` | `8` | `8` |
| `CC_NON_WORD -> word` | `8` | `8` | `8` |
| `CC_LOWER -> CC_UPPER` (CamelCase) | `7` | `7` | `7` |
| `non-digit -> CC_DIGIT` | `7` | `7` | `7` |
| `CC_WHITE -> non-word/delim/sep` | `8` | `8` | `8` |
| Mid-word continuation | `0` | `0` | `0` |

Under `MatchScheme::Path`, `matcher_prepare_haystack` also locates the final path separator (ignoring trailing slashes) and adds `+BONUS_PATH_FILENAME` (`+6`) at the start of the basename plus `+1` inside the basename so `dir/main.fol` decisively outranks `main/dir.fol` for `"main"`.

## Prefilter, Rolling DP & Exact Affine-Gap Traceback

1. **O(N) Windowing (`compute_window_bounds`):** A forward pass finds `first_pos[0..M-1]` (rejecting non-matches immediately) and a backward pass finds `last_pos[0..M-1]`. Every optimal alignment lies strictly inside `W = last_idx - first_idx + 1`.
2. **Single-Character Fast Path (`M == 1`):** Picks the earliest occurrence with maximum `SCORE_MATCH + bonus[hi] * 2 + prefix_bonus` with zero DP table work.
3. **Dual-Matrix Recurrence:** Tracks `D[i][j]` (alignment ending with a match), `M[i][j]` (best alignment ending in a match or gap), `C[i][j]` (propagated consecutive bonus `max(4, prev_c, B[j])`), and a scalar `cur_gap` per row.
   - Score-only evaluation (`sw_score_only`, Phase 1 of `rank_top_k`) uses only two alternating 1D rows (`6 * W` ints total).
   - Index recovery (`sw_score_and_indices`) records 4 bits per cell in a compact `vec[u8]` (`TRACE_D_CONSEC`, `TRACE_D_GAP`, `TRACE_M_TAKE_D`, `TRACE_G_START`) distinguishing Match (`D`), Best (`M`), and Gap (`G`) states during traceback for exact affine-gap reconstruction.
4. **DoS Guard:** When `M * W > cfg.max_dp_cells` (default `65536`), the engine falls back to `greedy_fallback_match`, which scans within backward-verified bounds using the same scoring weights so scores remain comparable in O(N) time.

## Leftover-Tail Tie-Breaker

Positive matches subtract `leftover_penalty(hay_len, needle_len, cfg.leftover_penalty_cap)`:

```text
penalty = min(max(0, hay_len - needle_len), cap) / 4
```

With the default `cap = 40`, the penalty is capped at `10`, ensuring `"cargo"` strictly beats `"cargo-nextest-runner"` for `"cargo"` without overriding stronger boundary alignments. Set `leftover_penalty_cap = 0` to disable it.
