# Extended Query Syntax

`parse_query` and `parse_query_preset` implement the `fzf` / `skim` / `nucleo` extended query grammar without regular expression overhead.

## Operators

| Syntax | `AtomKind` | Negated | Meaning |
|---|---|---:|---|
| `foo` | `Fuzzy` | `false` | Subsequence fuzzy match (in `MatchPreset::Tight`, defaults to `Substring`) |
| `'foo` | `Substring` | `false` | Highest-scoring contiguous substring (in `MatchPreset::Tight`, toggles back to `Fuzzy`) |
| `^foo` | `Prefix` | `false` | Must match at the beginning of the candidate |
| `foo$` | `Suffix` | `false` | Must match at the end of the candidate |
| `^foo$` | `Exact` | `false` | Whole candidate must equal `foo` |
| `!foo` | `Substring` | `true` | Candidate must NOT contain contiguous substring `foo` |
| `!'foo` | `Substring` | `true` | Explicit inverse substring |
| `!^foo` | `Prefix` | `true` | Candidate must NOT start with `foo` |
| `!foo$` | `Suffix` | `true` | Candidate must NOT end with `foo` |
| `!^foo$` | `Exact` | `true` | Candidate must NOT equal `foo` |
| `a b` | AND | — | Both `a` and `b` must match |
| `a \| b` | OR | — | At least one alternative must match (highest-scoring positive winner contributes score and highlights) |

## Escaping Rules

Backslash escapes suppress operator meaning at the escaped byte position while preserving non-operator Windows paths (such as `C:\Users\name`):

- `\ ` / `\	` — literal space or tab inside a token (`'git\ commit` matches `"git commit"`, rejecting `"git x commit"`)
- `\^`, `\'`, `\!`, `\|`, `\$`, `\\` — literal operator character (`\^foo` matches literal `^foo`, `foo\$` matches literal `foo$`, `\|` matches literal `|`)

## Smart-Case Per Atom

Case sensitivity is resolved independently per atom via `resolve_ignore_case(atom.raw, cfg.case_mode)`:

- `CaseMode::Smart` (default): case-insensitive unless the atom contains an ASCII or Unicode uppercase/titlecase scalar (`"foo BAR"` matches `"FOO_BAR"` and rejects `"foo_bar"`).
- `CaseMode::Ignore`: always case-insensitive.
- `CaseMode::Respect`: strictly case-sensitive.

## Interactive Typing Safety

Incomplete or malformed queries typed mid-keystroke (`""`, `"   "`, `"!"`, `"^"`, `"$"`, `"'"`, `"^$"`, `"!^"`, `"|"`, `"a |"`, `"| b"`, `"foo\\"`) never panic:

- Blank queries produce `q.empty == true`, returning score `0` with empty highlight spans so pickers display all candidates unhighlighted.
- Empty atoms after stripping modifiers and stray `|` tokens are ignored cleanly.
- Negation-only queries (such as `"!test"`) return score `0` without subtracting `leftover_penalty`.

## Example

```fol
use libfuzz: pkg = {"libfuzz"};

pro[] search_sources(paths[bor]: vec[str]): vec[libfuzz::RankedItem] = {
    var[mut] m: libfuzz::Matcher = libfuzz::matcher_new(libfuzz::config_path());
    var q: libfuzz::Query = libfuzz::parse_query("^src/ .fol$ | .rs$ !test", m.cfg);
    return libfuzz::rank_items_query([mut, bor]m, [bor]q, paths, true);
};
```
