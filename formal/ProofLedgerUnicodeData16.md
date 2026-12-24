# X Stdlib UnicodeData16 — Lean 4 Proof Ledger

This ledger records the Lean 4.37.1 model and machine-checked contracts in
`formal/XDesign/StdlibUnicodeData16.lean` (namespace
`XDesign.Stdlib.UnicodeData16`) for the pure-X Unicode 16.0.0 data module
`stdlib/core/text/unicode_data16.x`.

## Scope

- Modeled:
  - CSV integer-field parsing (`unicode_data16_parse_ints`): decimal field
    valuation `decValue`, comma-split parsing (`parseInts`), separator join
    (`joinSep`), canonical decimal digit strings (`natDigits`), round-trip
    (`parseInts_natDigits`, `parseInts_natDigits_list`), empty-input and
    field examples, and single-field range bound (`decValue_lt_pow10`,
    `parseInts_single_field_range`).
  - CSV map-row parsing (`unicode_data16_parse_map`): row splitting
    (`parseRowFields`), well-formed-row filter (`parseRows`), parallel-array
    assembly (`parseMap`), row/table round-trip (`parseRowFields_joinSep`,
    `parseRows_joinSep`, `parseRows_single_row`), rows-outputs length
    invariant (`parseRows_wellFormed`, `parseMap_outputs_length`), and
    concrete rows/table examples.
  - Binary search (`unicode_data16_binary_search`): a fuel-indexed model
    (`bsearchGo`, `bsearch`) over strictly sorted value lists
    (`List.Pairwise (· < ·)`), with the exact specification split
    (`bsearch_spec`): found → in-bounds index holding the code point; absent
    → `-(lowerBoundIn)-1` where `lowerBoundIn` is a linear-search lower-bound
    specification (`lbGo_spec`, `lowerBoundIn_spec`, `lowerBoundIn_unique`,
    `lowerBoundIn_right_of_lt`, `lowerBoundIn_left_of_gt`). Also soundness
    (`bsearch_sound`), completeness (`bsearchGo_found`), absence
    (`bsearchGo_absent`), negative-result iff (`bsearch_neg_iff`), range
    bounds (`bsearch_range`), and concrete examples.
  - Category interval classification (`unicode_data16_category_code`): the
    interval table model (`SortedIntervals` = equal lengths + strictly
    increasing starts/ends + disjoint adjacent gaps), interval search
    (`catSearchGo`, `categoryCode`), out-of-range fallback
    (`categoryCode_outside`), contains-iff (`categoryCode_eq_of_contains`,
    `categoryCode_fallback_iff`), unique containing interval
    (`interval_contains_unique`), and concrete ASCII category examples
    (decided over `List.range 128`).
  - Whitespace membership (`unicode_data16_is_whitespace`): table membership
    (`isWhitespaceIn`), the 25-code-point Unicode 16.0.0 table (`wsTable`),
    length/nodup, accepted/rejected concrete code points, ASCII exhaustive
    agreement (`isWhitespaceIn_wsTable_ascii`), and span bound.
  - Case mappings (`unicode_data16_simple_upper/lower/fold`) and
    `map_text`: sorted row table `CaseRow`/`RowsSorted`, row lookup
    (`mapLookup`), unique row per code point (`caseRow_unique`), lookup
    absence/presence (`mapLookup_nil_of_no_row`, `mapLookup_eq_of_row`),
    simple single-scalar mapping (`simpleMap_single`), fallback on no row
    (`simpleMap_fallback`), multi-output rows unchanged
    (`simpleMap_multi_output_unchanged`), range bound (`simpleMap_range`),
    and the `map_text` flat-map expansion (`mapText_cons`,
    `mapText_cons_unmapped`, `mapText_cons_mapped`, `mapText_length`,
    `mapText_identity`, `mapText_append`, `mapText_mem`).

- Not modeled here:
  - The actual generated CSV string contents (`UNICODE_DATA16_CAT_*_CSV`,
    `UPPER/LOWER/FOLD_CSV`, `WHITESPACE_CSV`) are not re-parsed or
    exhaustively checked character-by-character in Lean; structural
    properties of the tables (strictly sorted starts/ends, disjoint
    intervals, counts, sorted code points) were verified out-of-band with a
    Python analysis of the source CSV strings, and the concrete ASCII
    whitespace/category examples are `decide`d on small tables.
  - The mutable global cache `UNICODE_DATA16_CACHE` / `unicode_data16_load`
    lazy initialization and mutable record updates are not modeled (the
    models assume already-loaded pure lists).
  - X string indexing, UTF-8 scalar storage, string builder append in
    `map_text`, `character` casts, and integer overflow on 64-bit
    accumulation are not modeled; digit fields use unbounded `Nat`.
  - The `unicode.x` consumers of these data functions (category predicates,
    printable/graphic, titlecase, simple fold, etc.) are covered by
    `StdlibText2.lean` / other ledgers, not this ledger.

## Theorems (100)

- CSV integer parsing: `decValue_nil`, `decValue_append`,
  `decValue_append_single`, `decValue_lt_pow10`, `splitOn_joinSep`,
  `joinSep_ne_nil_of_ne_nil`, `parseInts_nil`, `parseInts_nonempty`,
  `parseInts_joinSep`, `natDigits_digits_ok`, `natDigits_no_comma`,
  `natDigits_no_semi`, `natDigits_ne_nil`, `revDecValue_natDigitsAux`,
  `decValue_reverse`, `decValue_natDigits`, `parseInts_natDigits`,
  `parseInts_natDigits_list`, `parseInts_empty_and_roundtrip_examples`,
  `parseInts_single_field_range`.
- CSV map-row parsing: `parseRows_nil`, `parseMap_nil`,
  `parseRowFields_example`, `parseMap_example`, `parseRowFields_joinSep`,
  `not_mem_joinSep`, `parseRows_joinSep`, `parseRows_single_row`,
  `parseRows_wellFormed`, `flatMap_outputs_length_of_counts`,
  `parseMap_outputs_length`, `parseMap_cps_length`.
- Binary search: `getD_eq_getElem`, `getD_le_of_pairwise`,
  `getD_lt_of_pairwise`, `lbGo_spec`, `lowerBoundIn_spec`,
  `lowerBoundIn_unique`, `lowerBoundIn_right_of_lt`,
  `lowerBoundIn_left_of_gt`, `lowerBoundIn_self`, `bsearchGo_zero`,
  `bsearchGo_succ`, `bsearchGo_sound`, `bsearch_sound`, `bsearchGo_found`,
  `bsearchGo_absent`, `bsearch_spec`, `bsearch_nonneg_of_mem`,
  `bsearch_neg_of_not_mem`, `bsearch_neg_iff`, `bsearch_examples`,
  `bsearch_concrete_lowerBound`, `bsearch_range`.
- Category intervals: `intervals_gap`, `catSearchGo_succ`,
  `catSearchGo_zero`, `catSearchGo_spec`, `categoryCode_outside`,
  `interval_contains_unique`, `categoryCode_eq_of_contains`,
  `categoryCode_fallback_iff`.
- Whitespace: `isWhitespaceIn_eq_true_iff`, `isWhitespaceIn_eq_false_iff`,
  `wsTable_length`, `wsTable_nodup`, `isWhitespaceIn_wsTable_examples`,
  `isWhitespaceIn_wsTable_rejects`, `isWhitespaceIn_wsTable_ascii`,
  `isWhitespaceIn_wsTable_span`.
- Concrete Unicode 16.0.0 ASCII fast-path consistency and sample case rows:
  `ascii_intervals_sorted`, `ascii_intervals_ends_sorted`,
  `ascii_intervals_disjoint`, `ascii_intervals_ordered`,
  `ascii_intervals_lengths`; `categoryCode_ascii_upper`
  (`code 0 ↔ 65..90`), `categoryCode_ascii_lower` (`code 1 ↔ 97..122`),
  `categoryCode_ascii_digit` (`code 8 ↔ 48..57`),
  `categoryCode_ascii_control` (`code 25 ↔ c ≤ 31 ∨ c = 127`),
  `categoryCode_ascii_space` (`code 22 ↔ c = 32`), each decided over
  `List.range 128`; `simpleMap_upper_examples`, `simpleMap_lower_examples`,
  `simpleMap_fold_examples`, `mapText_examples` (sample rows from
  `UNICODE_DATA16_UPPER/LOWER/FOLD_CSV`: `a→A`, `µ→Μ`, `ß→SS`, `ŉ→ʼN`,
  `Ϊ→Ϊ́`, `İ→i̇`, `ẞ→ß/ss`, and multi-scalar `map_text` outputs
  `ASSB`/`a i̇ z`/`a ss i̇`).
- Case mapping / `map_text`: `find?_mem`, `caseRow_unique`,
  `mapLookup_nil_of_no_row`, `mapLookup_eq_of_row`, `simpleMap_single`,
  `simpleMap_fallback`, `simpleMap_multi_output_unchanged`,
  `simpleMap_range`, `mapText_nil`, `mapText_cons`,
  `mapText_cons_unmapped`, `mapText_cons_mapped`, `mapText_length`,
  `mapText_identity`, `mapText_append`, `mapText_mem`.

## Build and axiom check

- Build: `cd formal && PATH=/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH lake build`
  → `Build completed successfully (115 jobs)` (Lean 4.37.1).
- No `sorry`, `admit`, `native_decide`, or custom `axiom` in the new file
  (grep-verified).

## Honest gaps

- The CSV parsing model (`parseInts`, `parseRowFields`, `parseRows`) does not
  prove equivalence to the imperative X loops element-by-element over the
  full generated CSV strings; it is a structural CSV model with
  round-trip/reassembly contracts on canonical fields and concrete examples.
  The source `parse_ints`/`parse_map` loops permit empty fields (e.g. `,,`
  yields `0`, trailing comma adds a zero field) and `parse_map` silently
  accepts rows whose `count` differs from the number of outputs; the model
  rejects mismatched rows in `parseRowFields`, so the model is a stricter
  contract than the source for malformed CSVs (the shipped tables are
  well-formed, verified out-of-band).
- `category_code`'s in-place binary search over `(starts, ends)` is modeled
  as `catSearchGo` over three parallel lists; the proof assumes
  `SortedIntervals` (disjoint, strictly increasing intervals) and proves
  search correctness/fallback relative to that invariant, not that the
  embedded CSV constants satisfy it (verified out-of-band in Python:
  starts/ends strictly increasing, disjoint, `ends[i] >= starts[i]`, codes
  0..28, fallback 29).
- `is_whitespace` is modeled as linear membership over a concrete 25-entry
  table; the full CSV parsing path from `UNICODE_DATA16_WHITESPACE_CSV`
  into that table is not proved in Lean.
- `simple_upper/lower/fold` and `map_text` are modeled over abstract sorted
  `CaseRow` tables, not the concrete 1552/1460/1557 generated rows; in
  particular multi-scalar expansions are represented generically by the
  output list, while the source `map_lookup` offset accumulation over
  `counts`/`outputs` arrays is not separately modeled.
- `UNICODE_DATA16_CACHE` mutable state and `unicode_data16_load` cache
  initialization are not modeled.
