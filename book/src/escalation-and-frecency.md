# Escalation, Quality & Frecency

`libfuzz` embeds `oslo`'s completion escalation pipeline, 6-level `Quality` model, deterministic ranking orders, and frecency blending.

## 4-Tier Completion Escalation (`escalate_items`)

Interactive tab-completion should never pollute exact prefix hits with fuzzy matches. `escalate_items` runs up to four tiers in strict order and stops at the **first tier yielding at least one match**:

1. **`EscalationTier::Exact`:** exact byte-level prefix (`starts_with_exact`). If `case_sensitive = true` and this tier is empty, escalation stops immediately and returns `EscalationTier::None`.
2. **`EscalationTier::CaseFold`:** zero-allocation scalar-by-scalar Unicode `fold_simple` prefix (`starts_with_ignore_case`).
3. **`EscalationTier::Piece`:** separator-delimited piece prefix (`piece_match` / `piece_match_spans`), splitting on `/`, `-`, `_`, `.`, `;`, and `:`. Requires at least one separator in `stem` (`"f-b"` -> `"foo-bar"`, `"d-c"` -> `"docker-compose"`, `"/u/s/b"` -> `"/usr/share/bin"`, `"s/m.f"` -> `"src/matcher.fol"`).
4. **`EscalationTier::Fuzzy`:** runs `parse_query_preset(stem, preset, eff_cfg)` + `rank_items_query` when `preset != MatchPreset::Off`.

### `MatchPreset` Modes

| Preset | Tier 4 Behavior | Case Mode |
|---|---|---|
| `MatchPreset::Off` | Disabled (stops after Tier 3) | `Smart` |
| `MatchPreset::Tight` | Contiguous substring (`'` toggles fuzzy) | `Smart` |
| `MatchPreset::Smart` | Optimal fuzzy matching | `Smart` |
| `MatchPreset::Loose` | Optimal fuzzy matching | `Ignore` |

Helper functions: `preset_from_str` (accepting `"off"`/`"false"`/`"none"`, `"tight"`, `"smart"`/`"true"`/`"on"`, `"loose"` case-insensitively), `preset_name`, `preset_next`, and `config_for_preset`.

## 6-Level `Quality` Classification

`classify_quality` and `classify_quality_cps` classify any candidate/needle pair into six strictly ordered tiers (`quality_rank` `0..5`):

| Rank | Tier | Rule | Example |
|---:|---|---|---|
| `0` | `Quality::Exact` | Case-folded full equality | `"cargo"` on `"cargo"` |
| `1` | `Quality::Prefix` | Candidate starts with needle | `"cargo"` on `"cargo-build"` |
| `2` | `Quality::Acronym` | Consecutive word initials from word 0 (`len >= 2`, flag dashes skipped) | `"cbr"` on `"cargo build --release"`, `"gca"` on `"git commit --amend"` |
| `3` | `Quality::WordPrefix` | Any word after `/ - _ . <space> : @ =` starts with needle | `"example"` on `"cargo run --example"` |
| `4` | `Quality::Substring` | Contiguous substring anywhere in candidate | `"argo"` on `"cargo"` |
| `5` | `Quality::Scattered` | Subsequence with gaps (or empty needle) | `"cgo"` on `"cargo"` |

Because flag dashes (`-`) are word separators and non-alphanumeric characters are skipped when collecting initials, `"cbr"` classifies as `Quality::Acronym` on `"cargo build --release"`, while `"gio"` does not skip `"checkout"` on `"git checkout origin"` (`Quality::Scattered`).

## Ranking Orders, Top-K & Frecency

- **`RankOrder::ScoreFirst` (default for file finders / palettes):** `total_score` desc -> `quality_rank` asc -> byte length asc -> lexicographical asc -> original index asc.
- **`RankOrder::QualityFirst` (`config_history()`):** `quality_rank` asc -> `total_score` desc -> byte length asc -> lexicographical asc -> original index asc.
- **Bounded Top-K (`rank_top_k` / `rank_top_k_with_offsets`):** Phase 1 scores all `N` items with zero DP traceback into a bounded worst-on-top min-heap of size `k` (`O(N log k)`). Phase 2 runs traceback only on the `<= k` winners, producing bit-for-bit identical output to `rank_items(...)[0..k]`.
- **Frecency (`frecency_score` / `frecency_bonus`):**
  ```text
  frecency(runs, age_hours) = runs / (1 + ln(1 + max(0, age_hours)))
  ```
  Pass per-item integer offsets via `rank_top_k_with_offsets` or `rank_items_with_offsets`. Under `RankOrder::QualityFirst`, frecency breaks ties within each `Quality` tier without letting a frequently run scattered hit jump ahead of an exact, prefix, or acronym match.
