# Integration Guide

`libfuzz` is intentionally renderer-agnostic: it returns structured `MatchSpan` and `HighlightSegment` values and has no terminal or ANSI dependency.

## `libcolr` / `libitea` Styled Highlight Painting

Paint matched and unmatched runs with any `libcolr::Style` in one loop:

```fol
use libcolr: pkg = {"libcolr"};
use libfuzz: pkg = {"libfuzz"};

pro[exp] highlight_spans(
    s: str,
    spans[bor]: vec[libfuzz::MatchSpan],
    base_st[bor]: libcolr::Style,
    match_st[bor]: libcolr::Style,
    pol[bor]: libcolr::ColorPolicy,
): str = {
    var segs: vec[libfuzz::HighlightSegment] = libfuzz::split_highlight_segments(s, spans);
    var[mut] out: str = "";
    var[mut] i: int = 0;
    while (i < .len(segs)) {
        if (segs[i].matched) {
            out = out + libcolr::style_paint_with(match_st, segs[i].text, pol);
        } else {
            out = out + libcolr::style_paint_with(base_st, segs[i].text, pol);
        };
        i = i + 1;
    };
    return out;
};
```

## `libftui` Interactive Picker Widget

Store a single `libfuzz::Matcher` inside the picker widget state so every keypress reuses the same DP scratch arena:

```fol
use libfuzz: pkg = {"libfuzz"};

pro[] update_picker(
    m[mut, bor]: libfuzz::Matcher,
    query_str: str,
    items[bor]: vec[str],
    visible_rows: int,
): vec[libfuzz::RankedItem] = {
    return libfuzz::rank_top_k(m, query_str, items, visible_rows, true);
};
```

During rendering, call `libfuzz::split_highlight_segments(items[row.index], [bor]row.spans)` for only the visible rows and advance terminal columns using `libunic::width::str_width(seg.text)`.

## `oslo`-Style Shell Completion & History Finder

### Tab Completion (4-Tier Escalation)

```fol
use libfuzz: pkg = {"libfuzz"};

pro[] tab_complete(
    m[mut, bor]: libfuzz::Matcher,
    stem: str,
    candidates[bor]: vec[str],
    preset: libfuzz::MatchPreset,
    case_sensitive: bol,
): libfuzz::EscalationResult = {
    return libfuzz::escalate_items(m, stem, candidates, preset, case_sensitive, true);
};
```

### History Finder (`QualityFirst` + Frecency)

```fol
use libfuzz: pkg = {"libfuzz"};

pro[] search_history(
    typed: str,
    commands[bor]: vec[str],
    runs[bor]: vec[int],
    ages_hours[bor]: vec[flt],
    limit: int,
): vec[libfuzz::RankedItem] = {
    var[mut] m: libfuzz::Matcher = libfuzz::matcher_new(libfuzz::config_history());
    var q: libfuzz::Query = libfuzz::parse_query(typed, m.cfg);
    var[mut] offsets: vec[int] = {};
    var[mut] i: int = 0;
    while (i < .len(commands)) {
        offsets.push(libfuzz::frecency_bonus(runs[i], ages_hours[i], 16.0));
        i = i + 1;
    };
    return libfuzz::rank_top_k_with_offsets([mut, bor]m, [bor]q, commands, [bor]offsets, limit, true);
};
```

## Choosing a `FuzzConfig`

- **General command palettes / menus:** `libfuzz::config_default()` (`MatchScheme::Default`, `RankOrder::ScoreFirst`).
- **File pickers:** `libfuzz::config_path()` (`MatchScheme::Path`, path separator bonus `10` + filename basename boost `+6`).
- **Shell history & dropdowns:** `libfuzz::config_history()` (`MatchScheme::History`, `prefer_prefix = true`, `RankOrder::QualityFirst`).
