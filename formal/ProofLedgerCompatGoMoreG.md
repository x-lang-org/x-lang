# Proof Ledger: StdlibCompatGoMoreG

**File:** `formal/XDesign/StdlibCompatGoMoreG.lean`
**Namespace:** `XDesign.Stdlib.CompatGoMoreG`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatGoMoreG.lean
```
**Check result:** exit 0, no output (no errors, no warnings). The file sets
`linter.defProp`, `linter.unusedVariables` and `linter.unusedSimpArgs` to
`false`; all contract theorems themselves are verified without warnings.
**Checks:** 115 `theorem` declarations (all named below); no `sorry`, `admit`,
custom `axiom`, `native_decide`, `List.set`, or `split_ifs` in code. UTF-8
without BOM, LF line endings, trailing newline. A temporary copy with
`#print axioms` on all 11 theorems reported only subsets of
`[propext, Classical.choice, Quot.sound]`:
- 53 `[propext, Classical.choice, Quot.sound]`
- 2 `[propext, Quot.sound]`
- 35 `[propext]`
- 6 `[propext, Classical.choice]`
- 19 with no axioms
No `sorryAx` or user axioms occurred. Representative results:
- `goslices_compact_contract`: `[propext, Classical.choice, Quot.sound]`
- `goslices_concat_contract`: `[propext, Quot.sound]`
- `goslices_equal_contract`: `[propext]`
- `golog_quote_contract`: `[propext, Classical.choice, Quot.sound]`
- `golog_sprint_sprintln_contract`: `[propext]`

## Scope and status

This ledger covers six families in `stdlib/ext/compat-go/`: list/slice
helpers (`goslices.x`), log quoting/formatting helpers (`golog.x`),
Go lexical token helpers (`gotoken.x`: token name table, literal/operator/keyword
predicates, precedence, keyword lookup, position validity, file offset clamping,
line-table validation, line insertion and line-start computation),
string-conversion helpers (`gostrconv.x`: bool formatting/parsing, signed range
checking, hex digit encoding/decoding, backquote eligibility and simple escape
decoding), Go toolchain version helpers (`goversion.x`: version parsing,
decimal/kind comparison, suffix stripping, validity, comparison and `go1.N`
language reduction), and Go strings helper models (`gostrings.x`: reader
remaining-length accounting, UTF-8 continuation-byte boundary scanning,
alternating-pair string replacement and SpecialCase map dispatch).
It is a partial `CompatGoMoreG` module: other Go compatibility families that
were originally planned for this slot (path helpers, and other remaining
`compat-go`/system helpers) are **not** modeled here and remain honest gaps.

Earlier Go compatibility ledgers inspected for non-duplication:
`StdlibCompatGo2`, `StdlibCompatPure`, `StdlibCompatGoMore` through `F`,
`StdlibCompatGoReflectMore`, `StdlibCompatGoReflectMoreB`,
`StdlibSysDebugMore`, `StdlibSystemMoreB`.

## Source under proof

All sources are under `stdlib/ext/compat-go/`:

- `goslices.x` (551 lines):
  - `goslices_compact` (95-111): adjacent duplicate compaction.
  - `goslices_compare` (131-150): lexicographic comparison.
  - `goslices_concat` (174-187): concatenation of slice parts.
  - `goslices_contains` (189-198) and `goslices_index` (279-288): linear
    search and index lookup.
  - `goslices_equal` (243-255): element-wise equality.
  - `goslices_is_sorted` (332-341): adjacent-order check.
  - `goslices_repeat` (415-430): repetition of a slice.
  - `goslices_reverse` (463-473): in-place reversal.
  - `goslices_min_integer` (546-551): integer minimum helper.
- `golog.x` (386+ lines):
  - `golog_quote` (78-101): Go-style quoted string escaping.
  - `golog_format_message` (103-139): printf-style message formatting.
  - `golog_sprint` (141-156) and `golog_sprintln` (158-169): operand
    spacing with string/non-string distinction.
- `gotoken.x` (705 lines):
  - `gotoken_token_string` (133-157): 89-entry token spelling table.
  - `gotoken_token_is_literal` (158-160), `gotoken_token_is_operator`
    (162-164), `gotoken_token_is_keyword` (166-168): token category predicates.
  - `gotoken_token_precedence` (170-177): operator precedence mapping.
  - `gotoken_lookup` (179-206), `gotoken_is_keyword_name` (208-210):
    keyword lookup.
  - `gotoken_pos_is_valid` (237-239), `gotoken_position_is_valid` (243-245):
    position validity predicates.
  - `gotoken_file_fix_offset` (294-298), `gotoken_file_pos` (300-302),
    `gotoken_file_offset` (304-306): offset clamping and file position
    conversion.
  - `gotoken_file_add_line` (384-392): conditional line insertion.
  - `gotoken_file_set_lines` (406-422): line table validation.
  - `gotoken_file_set_lines_for_content` (424-439): line-start computation
    from content bytes.
  - `gotoken_file_line_start` (441-450): line start lookup.
- `gostrconv.x` (591 lines):
  - `gostrconv_format_bool` (45-48): boolean formatting.
  - `gostrconv_range_check` (74-80): signed bit-size range check.
  - `gostrconv_parse_bool` (120-128): accepted true/false spellings.
  - `gostrconv_hex_digit` (173-178): hex digit encoding.
  - `gostrconv_can_backquote` (381-392): backquote eligibility scan.
  - `gostrconv_hex_val` (419-426): hex digit decoding.
  - `gostrconv_unquote_char_at` simple-escape prefix (427-460):
    `\a`/`\b`/`\f`/`\n`/`\r`/`\t`/`\v`/`\\`/`\"`/`\'` codes.
- `goversion.x` (184 lines):
  - `goversion_cut_int` (20-33): supported substring is the leading decimal
    field with leading-zero rejection.
  - `goversion_parse_body` (35-86): major/minor/patch/kind/pre parser and the
    `minor < "21"` patch-`"0"` branch.
  - `_goversion_decimal_cmp` (88-102), `_goversion_kind_rank` (104-110).
  - `goversion_strip` (112-122), `goversion_compare` (124-160),
    `goversion_is_valid` (162-167), `goversion_lang` (169-177).
- `gostrings.x` (318 lines):
  - `gostrings_reader_len` (29-33), `gostrings_reader_size` (35-37):
    remaining/size accounting.
  - `gostrings_reader_boundary` (40-49): largest offset ≤ offset that starts
    a UTF-8 scalar boundary.
  - `gostrings_new_replacer` (208-210), `gostrings_replacer_replace` (212-234),
    `gostrings_replacer_write_string` (236-238): alternating old/new string
    replacement.
  - `gostrings_map_special` (276-293), `gostrings_to_lower_special` (295-297),
    `gostrings_to_upper_special` (299-301), `gostrings_to_title_special`
    (303-306): per-code-point SpecialCase dispatch.

## Model conventions and simplifications

- Generic X type parameters `T` are represented by `Nat` element lists; lists
  of `Nat` stand for code points or small integers. `strC` converts a Lean
  string literal to `List Nat` code points.
- `goslices_compact`, `goslices_compare`, `goslices_contains`,
  `goslices_index?`, `goslices_equal`, `goslices_is_sorted`, `goslices_repeat`
  and `goslices_reverse` are written as structural Lean functions over
  `List Nat`; the imperative `mutable` array mutation, `lists.truncate` and
  index panics of the X runtime are abstracted away.
- `gsContains` is a boolean membership scan; `gsIndex?` returns
  `Option Nat` with the first matching index, while the source returns `-1`
  for "not found".
- `gsCompare` returns `Int` (`-1`, `0`, `1`) matching the source's
  `goslices_compare` sign convention.
- `gsIsSorted` checks the pairwise ordering used by `goslices_is_sorted`
  (non-decreasing, based on the `Min`/`Max` element helpers).
- `glFormatAux` abstracts the source's `any` stringification: arguments are
  already-rendered `List Nat` texts. Only the `%s`, `%v`, `%d`, `%f`, `%q`
  verbs and `%%` escape are modeled; flags, widths, precisions and numeric
  conversions are not.
- `glSprint`/`glSprintln` use the `GlVal` carrier to distinguish string
  operands from non-string operands, matching Go's "insert a space only
  between two adjacent non-string operands" rule for `Sprint`.

## Theorems

### `GoSlicesMoreG` (8)

- `goslices_compact_contract` (l : List Nat) (z : Nat):
  concrete compaction examples (`gsCompact [] = []`, `gsCompact [z] = [z]`,
  `gsCompact [1, 1, 2, 2, 1] = [1, 2, 1]`, `gsCompact [1, 1, 1] = [1]`,
  `gsCompact [1, 2, 3] = [1, 2, 3]`), membership preservation
  (`z ∈ gsCompact l ↔ z ∈ l`), length bound
  (`(gsCompact l).length ≤ l.length`), and `GsNoAdj (gsCompact l)`
  (no two adjacent equal elements) plus `GsNoAdj []` / `GsNoAdj [z]`.
- `goslices_compare_contract` (a b : List Nat) (x y : Nat) (xs ys : List Nat):
  `gsCompare [] [] = 0`, `gsCompare [] (x :: xs) = -1`,
  `gsCompare (x :: xs) [] = 1`,
  `gsCompare (x :: xs) (y :: ys) = (if x < y then -1 else if y < x then 1 else gsCompare xs ys)`,
  `(gsCompare a b = 0 ↔ a = b)`, `gsCompare a a = 0`, concrete comparison
  examples, and `gsMinInt` examples (`gsMinInt 3 5 = 3`, `gsMinInt 5 3 = 3`).
- `goslices_concat_contract` (parts : List (List Nat)) (p : List Nat):
  `gsConcat [] = []`, `gsConcat (p :: ps) = p ++ gsConcat ps`,
  a concrete concatenation example, membership
  `(z ∈ gsConcat parts ↔ ∃ q, q ∈ parts ∧ z ∈ q)`, and length
  `(gsConcat parts).length = gsSum (parts.map List.length)`.
- `goslices_contains_index_contract` (l : List Nat) (t i : Nat):
  `gsContains l t = true` iff `t ∈ l`; `gsIndex? l t = none` iff
  `t ∉ l`; `isSomeOpt (gsIndex? l t) = true` iff `t ∈ l`;
  `gsIndex? l t = some i` implies `i < l.length ∧ lnth? l i = some t`;
  concrete `gsContains`/`gsIndex?`/`lnth?` examples including
  `gsIndex? [1, 2, 1] 1 = some 0` and `lnth? [10, 20, 30] 3 = none`.
- `goslices_equal_contract` (a b : List Nat):
  `gsEqual a b = true` iff `a = b`; structural equalities for concrete
  lists; reflexivity/symmetry/transitivity consequences.
- `goslices_is_sorted_contract` (x y : Nat) (rest : List Nat):
  `gsIsSorted [] = true`, `gsIsSorted [x] = true`,
  `gsIsSorted (x :: y :: rest) = true` iff `x ≤ y ∧ gsIsSorted (y :: rest)`.
- `goslices_repeat_contract` (items : List Nat) (n : Nat) (z : Nat):
  `gsRepeat items 0 = []`, `gsRepeat items 1 = items`,
  `gsRepeat [1, 2] 2 = [1, 2, 1, 2]`,
  `(z ∈ gsRepeat items n ↔ n > 0 ∧ z ∈ items)`,
  `(gsRepeat items n).length = n * items.length`, and
  `gsRepeat [] n = []`.
- `goslices_reverse_contract` (l : List Nat) (z : Nat):
  `gsRev [] = []`, `gsRev [1, 2, 3] = [3, 2, 1]`, membership
  preservation (`z ∈ gsRev l ↔ z ∈ l`), length preservation
  (`(gsRev l).length = l.length`), and involution `gsRev (gsRev l) = l`.

### `GoLogMoreG` (3)

- `golog_quote_contract`:
  concrete quote/escape outputs: `glQuote [] = [34, 34]`,
  `glQuote [97, 98, 99] = [34, 97, 98, 99, 34]`,
  `glQuote [34] = [34, 92, 34, 34]`,
  `glQuote [92] = [34, 92, 92, 34]`,
  `glQuote [10] = [34, 92, 110, 34]`,
  `glQuote [13] = [34, 92, 114, 34]`,
  `glQuote [9] = [34, 92, 116, 34]`,
  `glQuote [65, 10, 66] = [34, 65, 92, 110, 66, 34]`,
  and per-character length bound `1 ≤ (glQuoteChar c).length ≤ 2`.
- `golog_format_message_contract` (fmt : List Nat)
  (args : List (List Nat)) (a b s1 s2 : List Nat):
  empty input, percent-free passthrough
  (`37 ∉ fmt → glFormatAux fmt args = fmt`), `%%` collapse, `%s`/`%v`/`%d`/
  `%f` argument substitution, `%q` quoting via `glQuote`, `%s` with missing
  argument emitting `[37, 33, 115]`, unknown verbs preserved, trailing `%`
  preserved, and extra arguments ignored.
- `golog_sprint_sprintln_contract` (x y : List Nat):
  `glSprint [] = []`, `glSprint [x] = x`, adjacent non-string operands get
  a space (`x ++ [32] ++ y`), any adjacent string operand suppresses the
  space (`x ++ y`), `glSprintln [] = []`, `glSprintln [x] = x`, and
  `glSprintln` puts a space between every adjacent operand pair regardless
  of string-ness (concrete two-operand cases).

### `GoTokenMoreG` (42)

- Token name table:
  - `gotoken_token_name_table_contract` (length 89 and 24 representative
    named entries including `IDENT`, `STRING`, `:=`, `...`, `{`, `}`, `break`,
    `fallthrough`, `var`, `~`),
  - `gotoken_token_name_unnamed_contract` (the seven unnamed indices
    `3, 10, 11, 59, 60, 86, 87` return `none`),
  - `gotoken_token_name_out_of_range` (`89 ≤ tok → gtName? tok = none`).
- Token categories and precedence:
  - `gotoken_token_is_literal_contract` (`gtIsLiteral tok = true ↔ 3 < tok ∧ tok < 10`),
  - `gotoken_token_is_operator_contract` (`gtIsOperator tok = true ↔ (11 < tok ∧ tok < 59) ∨ tok = 88`),
  - `gotoken_token_is_keyword_contract` (`gtIsKeyword tok = true ↔ 60 < tok ∧ tok < 86`),
  - `gotoken_token_categories_examples` (boundary and sample tokens),
  - `gotoken_token_categories_disjoint` (literal/operator/keyword pairwise disjoint),
  - `gotoken_token_precedence_examples` (all precedence levels and non-operators),
  - `gotoken_token_precedence_bound` (`gtPrecedence tok ≤ 5`).
- Keyword lookup:
  - `gotoken_lookup_contract` (all 25 Go keywords map to their token codes),
  - `gotoken_lookup_unknown` (non-keywords return `IDENT = 4`; direct code-point list check),
  - `gotoken_is_keyword_name_examples` and
    `gotoken_is_keyword_name_iff` (`gtIsKeywordName name = true ↔ gtLookup name ≠ 4`).
- Positions and offset clamping:
  - `gotoken_pos_is_valid_contract`, `gotoken_pos_is_valid_examples`,
    `gotoken_position_is_valid_contract`,
  - `gotoken_file_fix_offset_bounds`, `gotoken_file_fix_offset_in_range`,
    `gotoken_file_fix_offset_negative`, `gotoken_file_fix_offset_above`,
    `gotoken_file_fix_offset_idempotent`, `gotoken_file_fix_offset_examples`,
  - `gotoken_file_pos_bounds`, `gotoken_file_pos_offset_roundtrip`,
    `gotoken_file_offset_pos_roundtrip`.
- Line table validation and insertion:
  - `gotoken_file_set_lines_valid_contract`, `gotoken_file_set_lines_contract`,
    `gotoken_file_set_lines_examples`,
  - `gotoken_file_add_line_contract`, `gotoken_file_add_line_noop`,
    `gotoken_file_add_line_examples`, `gotoken_file_add_line_length`.
- Line starts:
  - `gotoken_line_starts_examples`,
    `gotoken_line_starts_aux_no_newline_none`,
    `gotoken_line_starts_aux_no_newline_cons`,
    `gotoken_line_starts_no_newline`, `gotoken_line_starts_zero_mem`,
  - `gotoken_file_line_start_contract`,
    `gotoken_file_line_start_invalid_low`,
    `gotoken_file_line_start_invalid_high`,
    `gotoken_file_line_start_examples`.

### `GoStrconvMoreG` (22)

- Boolean formatting/parsing:
  - `gostrconv_format_bool_contract` (`true -> "true"`, `false -> "false"`),
  - `gostrconv_parse_bool_true_contract` (all six true spellings),
    `gostrconv_parse_bool_false_contract` (all six false spellings),
    `gostrconv_parse_bool_invalid_contract` (empty/`yes`/`no`/`"True "`/
    `tRuE`/`2` all `none`),
    `gostrconv_parse_bool_none_iff` (general characterization of `none`).
- Signed range checking:
  - `gostrconv_range_check_zero`, `gostrconv_range_check_64`,
    `gostrconv_range_check_invalid_bits` (bits 1–7 and >64 false),
    `gostrconv_range_check_bounded_iff` (bits 8–63 bounded by
    `-2^(bit-1) ≤ v < 2^(bit-1)`), `gostrconv_range_check_examples`
    (8/16/64-bit boundaries and invalid widths).
- Hex digits:
  - `gostrconv_hex_digit_examples`, `gostrconv_hex_digit_bound`
    (`< 103`), `gostrconv_hex_digit_range` (digit/uppercase/lowercase
    ASCII ranges), `gostrconv_hex_digit_add16` (period 16),
    `gostrconv_hex_digit_roundtrip_examples` (all 16 upper values and key
    lower values),
  - `gostrconv_hex_val_examples`, `gostrconv_hex_val_invalid_examples`,
    `gostrconv_hex_val_range` (range `[0,16)` iff ASCII hex digit).
- Backquote eligibility and escapes:
  - `gostrconv_can_backquote_char_contract` (bad-character predicate),
    `gostrconv_can_backquote_contract` (list characterization:
    `canBackquote cs = true ↔ ∀ c ∈ cs, bad c = false`),
    `gostrconv_can_backquote_examples` (tab allowed; newline, backtick, CR,
    DEL, U+FFFD and control chars rejected),
  - `gostrconv_simple_escape_contract` (`\a`/`\b`/`\f`/`\n`/`\r`/`\t`/
    `\v`/`\\`/`\"`/`\'` codes; unknown escapes `none`).

### `GoVersionMoreG` (16)

- `goversion_list_lt_irrefl` (lexicographic `<` is irreflexive),
  `goversion_cut_int_contract` (leading decimal split, single-digit `"0"`,
  leading-zero rejection, delimiter stop),
  `goversion_decimal_cmp_self` (`cmp a a = 0`),
  `goversion_decimal_cmp_length_shorter` and
  `goversion_decimal_cmp_length_longer` (length ordering),
  `goversion_decimal_cmp_examples`,
  `goversion_kind_rank_contract` (`"" = 4`, `alpha = 1`, `beta = 2`,
  `rc = 3`, unknown `0`, and `alpha < beta < rc < release`),
  `goversion_strip_contract` (`go` prefix and `-` suffix stripping),
  `goversion_parse_body_valid_contract` (versionless, `.20`/`.21` patch
  quirk, patch, `rc`/`beta`/`alpha`/unknown-kind prerelease forms),
  `goversion_parse_body_invalid_contract` (leading zeros, missing fields,
  uppercase/underscore/space kinds, trailing characters, `go` prefix
  rejected by body parser),
  `goversion_compare_examples` (numeric major/minor/patch, prerelease
  ordering `alpha < beta < rc < release`, decimal field lengths, custom
  suffix stripping, invalid/empty strips, and source quirks),
  `goversion_is_valid_contract` (`go` prefix requirement and suffix
  acceptance),
  `goversion_lang_contract` (`go1.N` reduction, `go1.0* -> go1` quirk,
  major `2` preserved, invalid inputs -> `""`),
  `goversion_compare_self` (`compare x x = 0`),
  `goversion_lang_of_valid` (valid parts always yield a non-empty language),
  `goversion_lang_valid_nonempty` (valid toolchain name always yields a
  non-empty `Lang` result).

Notable source quirks captured by the contract: `"1.21"` parses with
`patch = ""` while `"1.20"` parses with `patch = "0"` (minor `< "21"`
branch), so `Compare("go1.21.0","go1.21") = 1`; an unknown lowercase prerelease
kind ranks `0`, below release rank `4`, so `Compare("go1.21","go1.21x") = 1`;
`Lang("go1.0.1") = "go1"`; a versionless name parses as minor `"0"`; the
`minor = []` branch in `Lang` is unreachable for body-produced parts (still
modeled faithfully).

### `GoStringsMoreG` (24)

- Reader accounting:
  - `gostrings_reader_len_nonneg_le`, `gostrings_reader_len_exhausted`,
    `gostrings_reader_len_remaining`, `gostrings_reader_len_examples`,
    `gostrings_reader_size_contract` (`size = total` and
    `remaining + min index total = total`).
- UTF-8 boundary scan:
  - `gostrings_reader_boundary_at_le`, `gostrings_reader_boundary_zero`,
    `gostrings_reader_boundary_past_end`, `gostrings_reader_boundary_le`,
    `gostrings_reader_boundary_at_stop` (stops at a non-continuation byte),
    `gostrings_reader_boundary_start` (an offset at a non-continuation byte
    below `total` is returned unchanged), `gostrings_reader_boundary_examples`
    (ASCII, 2-byte `é`, 3-byte `€`, mixed content, past-end clamping).
- Replacer:
  - `gostrings_replacer_no_pairs_aux`, `gostrings_replacer_no_pairs`
    (empty pair list is identity), `gostrings_replacer_empty_string`,
    `gostrings_replacer_examples` (first-match precedence, skipping empty old
    strings, overlapping matches, non-overlapping left-to-right scanning,
    replacement with empty result).
- SpecialCase map:
  - `gostrings_map_special_dispatch` (`which = 0/1/other -> up/low/title`),
    `gostrings_map_codes_id`, `gostrings_map_codes_length`,
    `gostrings_map_special_empty`, `gostrings_map_special_length`,
    `gostrings_map_codes_congr`, `gostrings_map_special_id`,
    `gostrings_map_special_examples`.

Model conventions: `gReaderBoundary` mirrors the source index semantics
(`bytes[pos] & 192 == 128` while `pos > 0`, after the early `offset <= 0` and
`offset >= total` returns); the byte access at `pos = k + 1` is represented by
`data[k + 1]?`. The replacer takes the source's alternating flat list of
`List Nat` strings and models the mutable builder as pure append; fuel is
`s.length + 1`. `gMapSpecial` takes any three `Nat → Nat` maps for the
SpecialCase upper/lower/title tables, so the actual `unicode_casetables`
mapping contents are abstracted.

## Honest gaps

- **`gostrings.x` remainder:** `gostrings_new_reader`, `reader_read`,
  `reader_read_at`, `reader_read_byte`, `reader_read_rune` (UTF-8 decoding and
  invalid-sequence U+FFFD branches), `reader_reset`, `reader_seek`,
  `reader_unread_byte`, `reader_unread_rune`, `reader_write_to`,
  `builder_len`/`reset`/`string`/`write`/`write_byte`/`write_rune`/
  `write_string`/`cap`/`grow` (StringBuilder mutation, negative grow panic),
  and the real `unicode_casetables` mapping functions are not modeled.
  `gReaderBoundary` does not prove a general "result is a scalar start or 0"
  characterization beyond the stop/le/idempotent-style lemmas and examples;
  the replacer fuel model does not prove general non-overlap/length bounds
  for arbitrary pair lists beyond the empty-pairs identity and concrete
  cases.
- **`goversion.x` remainder:** `goversion_parse_body`'s leading-zero rejection is
  captured on concrete cases and `gvCutInt` examples; the `start` offset
  parameter of the source `goversion_cut_int` is modeled only for parsing from
  the start of a suffix list. Invalid-UTF-8 and code-unit-vs-code-point
  details of X strings are outside the `List Nat` model. No theorem proves
  `goversion_compare` is a total order for arbitrary valid versions (only
  reflexivity on all lists and concrete antisymmetry/order examples);
  `gvDecimalCmp` after equal-length lexicographic comparison is modeled for
  digit strings and not proven total on arbitrary non-digit lists. The
  `minor = []` `Lang` branch and `valid = false` parser branches are covered
  by the general `lang_valid_nonempty` theorem but not by a standalone
  reachability theorem.
- **`gostrconv.x` remainder:** `gostrconv_num_error_string`,
  `gostrconv_num_error_unwrap`, `gostrconv_format_int`/`format_uint`/`itoa`,
  `gostrconv_atoi`, `gostrconv_parse_int`/`parse_uint`, `gostrconv_parse_float`/
  `format_float`, `gostrconv_is_print`/`is_graphic`, `gostrconv_append_*`
  escape/quote builders (octal, `\x`/`\u`/`\U`, surrogate checks,
  graphic-only/ascii-only branches), `gostrconv_quote*`/`append_quoted*`,
  `gostrconv_quoted_prefix`, `gostrconv_unquote_char_at` non-simple escape
  branches and `gostrconv_unquote`, `gostrconv_parse_complex`/
  `format_complex`, and error message text are not modeled. `gostrconv_format_bool`
  and `gostrconv_parse_bool` models use Lean `String`; token/byte helpers use
  `Nat` code-point lists.
- **`gotoken.x` remainder:** `gotoken_is_exported` and
  `gotoken_is_identifier` (Unicode predicates), `gotoken_position_string`
  (decimal rendering), `gotoken_search_ints` and
  `gotoken_search_line_infos` (binary-search loop invariants),
  `gotoken_file_unpack`, `gotoken_file_position_for`, `gotoken_file_position`,
  `gotoken_file_line`, `gotoken_file_name`, `gotoken_file_base`,
  `gotoken_file_size`, `gotoken_file_end`, `gotoken_file_string`,
  `gotoken_file_line_count`, `gotoken_file_lines`, `gotoken_file_merge_line`
  (mutation/panic checks), `gotoken_file_add_line_column_info`,
  `gotoken_file_add_line_info`, and the full mutable `GoFile` state are not
  modeled. `gotoken_token_string` out-of-range formatting (`token(N)`) is not
  modeled; negative token integers are outside the `Nat` model. The
  `gotoken_file_fix_offset_*` bounds/idempotence lemmas assume `0 ≤ size`;
  the source's negative-size edge branches are not modeled.
- **`goslices.x` remainder:** `goslices_all`, `values`, `backward`,
  `collect`, `append_seq`, `chunk`, `clip`, `clone`, `compact_func`,
  `compare_func`, `contains_func`, `delete`, `delete_func`, `equal_func`,
  `grow`, `index_func`, `insert`, `is_sorted_func`, `max`, `max_func`,
  `min`, `min_func`, `replace`, `sort`, `sort_func`, `sort_stable_func`,
  `sorted`, `sorted_func`, `sorted_stable_func`, `binary_search`,
  `binary_search_func` are not modeled. Integer overflow, negative indices
  and out-of-range panics are unmodeled.
- **`golog.x` remainder:** logger handle/flags/prefix/output, `golog_header`,
  `golog_format_line`, `golog_logger_*`, default/global logger wrappers,
  and writer I/O are not modeled. Format flags (`+`, `-`, `#`, `0`, ` `),
  width/precision, numeric/float formatting, and `any` dispatch are
  unmodeled.
- **Other Go compatibility modules:** `goerrors`, `gofmt`, `goreflect`,
  `goast`, and the remaining `compat-go`/`system` families are not modeled in
  this file; earlier ledgers cover a subset of them.
- **Axioms:** every theorem is an ordinary kernel proof; the `#print axioms`
  sweep found only subsets of `[propext, Classical.choice, Quot.sound]`, with
  no `sorryAx` or user axioms.
