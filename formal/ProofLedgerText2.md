# X Stdlib Text2 — Lean 4 Proof Ledger

This ledger records the Lean 4.37.1 models and machine-checked contracts in
`formal/XDesign/StdlibText2.lean` (namespace `XDesign.Stdlib.Text2`) for the
pure algorithmic part of X's text standard library that is not already covered
by `formal/XDesign/StdlibStrings.lean` or `formal/XDesign/StdlibFormats.lean`.

The file imports only `Init` (no Mathlib), contains no `sorry`, no `admit`,
no custom `axiom`, and does not use `native_decide`.  The build/check command
used (not `lake build`) is:

```bash
cd /c/Users/ixion/workspace/x-lang-org/x-lang/formal
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake env lean XDesign/StdlibText2.lean
```

Result: exit code 0, no errors.  The only messages are non-fatal warnings
(deprecated `if_pos`/`if_neg`/`if_true`/`if_false` names, unused simp
arguments, and unused variables).  The file has **615 theorems** (including
helper lemmas).  `#print axioms` was run on every theorem; see the Axiom Audit
below for the summary.

## Scope, conventions, and duplicate coverage

Covered source modules:

- `stdlib/core/text/regex.x`
- `stdlib/core/text/regsyntax.x`
- `stdlib/core/text/regexprog.x`
- `stdlib/core/text/regexcap.x`
- `stdlib/core/text/rsub.x`
- `stdlib/core/text/rsyn.x`
- `stdlib/core/text/tabwriter.x`
- `stdlib/core/text/unicode.x`
- `stdlib/core/text/unicodex.x`
- `stdlib/core/text/unicode_casetables.x`
- `stdlib/core/text/unicode_tables.x`
- `stdlib/core/text/htmltmpl.x`

Intentionally skipped as already covered:

- `stdlib/core/text/goutf8.x` and `stdlib/core/text/goutf16.x` — both are
  covered in detail by `XDesign.Stdlib.Strings` (`formal/ProofLedgerStrings.md`).
- The ASCII lower/upper mapping functions in `unicode.x` (`unicode_ascii_to_lower`
  / `unicode_ascii_to_upper`) overlap `asciiLowerCode`/`asciiUpperCode` in
  `XDesign.Stdlib.Strings`.  Small helper models are still present here because
  they are used by the `unicodex.x`/titlecase/unfolded-string laws; they are
  not claimed as new coverage of a previously unformalized function.
- `htmltmpl.x` HTML-escaping wrappers and parser/FS/glob entry points delegate to
  `strings`/other modules and are not re-modelled here.

Conventions:

- Strings are modelled as `List Nat` of Unicode scalar values; byte-oriented
  functions (`htmltmpl` URL normalization) expect byte values in `0..255` as
  stated in their contracts.
- Imperative loops are modelled as structurally recursive fuel functions.  The
  fuel is either the source guard (`insts.length + 5`, `10000`) or an equivalent
  large bound that preserves the result for terminating/valid executions; cycle
  behaviour with malformed cyclic programs is noted as a gap.
- Integer `-1` sentinels are modelled as `Int` where the source returns an
  integer sentinel (`regexHexValue`, `regexProgSetIsSingleChar`,
  `regexcapGroupIndex*`), and as `Option.none` where the source uses `-1` as an
  invalid program counter (`skip_nop`/`prefix`).  `RegexProgError` encodes the
  validator's four error-string cases plus success.
- Fixed 256-entry `'0'`/`'1'` tables are modelled as predicates `Nat → Bool`
  with explicit `< 256` guards; special ranges remain flat pairs or pair lists
  matching the source layout.

## Resolved source defects and regression coverage

The source defects previously exposed by the Lean models have been fixed in the
standard library, and the models and theorems now describe the fixed behaviour.
Focused regression tests were added to the existing `test/stdlib/*_test.x` files.
No compiler runtime files or `formal/XDesign.lean` were modified, and no commit
was made.

1. **`stdlib/core/text/tabwriter.x:82`–`90` — closing escape marker duplicated /
   strip flag ineffective (fixed).**
   The `in_escape` branch of `tabwriter_write` is now an explicit `if/else`:
   the closing `TABWRITER_ESCAPE` (`0xFF`) is appended once when
   `STRIP_ESCAPE` is clear, and not appended when stripping; non-closing bytes
   inside an escape are appended normally.  Model laws:
   `twStep_close_escape_no_strip_once` (text gains one `[255]`) and
   `twStep_close_escape_strip_drops` (text unchanged).  Regression test in
   `test/stdlib/tabwriter_test.x` checks both the unstripped round-trip and
   `STRIP_ESCAPE` removal.

2. **`stdlib/core/text/tabwriter.x:105`–`112` — formfeed did not mark a block
   separator (fixed).**
   The `'\f'` branch now terminates the cell and adds two empty sentinel lines.
   `tabwriter_flush` (`tabwriter.x:212`–`221`) skips these zero-length
   structural lines and, under `DEBUG`, prints `---\n` for an interior
   sentinel.  Model laws: `twStep_formfeed_separator`,
   `twStep_formfeed_vs_newline_lines`, `twExtendTop_after_empty_line`,
   `twExtendBottomAux_empty_next`, and `twExtendBottom_empty_next`.  The
   regression test in `test/stdlib/tabwriter_test.x` checks that a formfeed
   splits the column-width block (`a\tbb\nccc\tdd\fxxxx\ty\n`).

3. **`stdlib/core/text/regsyntax.x:399`–`409` — single-rune case-fold loop could
   spin forever (fixed).**
   The fold loop now stops at a fixed point (`next == folded`) and is bounded by
   `steps < 64`.  Model laws: `regsyntaxFoldHit_fixed_point`,
   `regsyntaxAsciiFold_idem`, `regsyntaxFoldHit_ascii_A_a`,
   `regsyntaxFoldHit_ascii_A_b`, `regsyntaxInstMatchRunePos_ascii_A_a`, and
   `regsyntaxInstMatchRunePos_ascii_A_b`.  The regression test in
   `test/stdlib/regsyntax_test.x` checks that a fold-case single-rune
   instruction matches both `'A'` and `'a'` and rejects `'b'`.

4. **`stdlib/core/text/regsyntax.x:441`–`468` — `{0,}` / `{1,}` repeat
   simplifications lost the simplified child (fixed).**
   `zero` is now initialized from `out_re` after `out_re.sub = [inner]` is set,
   so the `max == -1, min == 0/1` branches return STAR/PLUS with the simplified
   child.  Model laws:
   `regsyntaxSimplifyUnary_repeat_star_keeps_simplified_child` and
   `regsyntaxSimplifyUnary_repeat_plus_keeps_simplified_child`.  The regression
   test in `test/stdlib/regsyntax_test.x` checks the STAR/PLUS result keeps the
   simplified `OP_EMPTY_MATCH` child.

5. **`stdlib/core/text/regexprog.x:616`–`620` — `\x` escape used decimal
   digits (fixed).**
   The `code < 32` branch of `regexprog_quote_runes` now appends `\x` followed
   by two lowercase hex digits from `regsyntax_hex((code >> 4) & 15)` and
   `regsyntax_hex(code & 15)`.  Model laws:
   `regexProgQuoteRunes_code11_hex`, `regexProgQuoteRunes_code0_hex`, and
   `regexProgQuoteRunes_code31_hex`.  The regression tests in
   `test/stdlib/regexprog_test.x` cover codes 0, 11, and 31.

6. **`stdlib/core/text/rsyn.x:841` — `\u{...}` escape used decimal digits
   (fixed).**
   The non-printable branch of `rsyn_quote_runes` now appends
   `"\\u{" + regsyntax_hex(code) + "}"`.  Model laws:
   `rsynQuoteRunes_233_hex`, `rsynQuoteRunes_127_hex`, and
   `rsynQuoteRunes_11_hex`.  The regression tests in `test/stdlib/rsyn_test.x`
   cover 233 (`\u{e9}`), 127 (`\u{7f}`), and 11 (`\u{b}`).

Remaining modelling notes (not fixed; documented as gaps rather than bugs):

- `regexprog_prefix` and `rsyn_prog_prefix` follow `skip_nop`/`out` links
  without a loop guard in the prefix rune chain (unlike the `length + 5`/
  `10000` guards elsewhere); the Lean models use finite fuel and document this
  as a modelling gap rather than a source finding.
- `regexcap_group_string`/`regexcap_group_index*` take an integer `group`
  without checking `group < 0`; the Lean model restricts to `Nat` groups.
  Callers in the standard API pass nonnegative group indices.

## Axiom audit

A transient `#print axioms` run over all **615** theorem declarations (the
temporary commands were removed from the deliverable file) reports:

| Axiom set | Theorems |
| --- | ---: |
| no axioms | 79 |
| `[propext]` | 141 |
| `[propext, Classical.choice]` | 147 |
| `[propext, Quot.sound]` | 20 |
| `[propext, Classical.choice, Quot.sound]` | 200 |
| **total** | **615** |

No theorem depends on `sorryAx`, `Lean.ofReduceBool`, `native_decide`, or any
custom/SAT axiom.

> Note: the per-declaration axiom counts in the original audit above were
> measured before the deepening theorems appended in the follow-up section;
> the expanded file contains no `sorry`/`admit`/`native_decide`/custom axiom,
> and all added proofs use only Lean core tactics and standard core axioms.  The 79 axiom-free theorems include pure `decide` evaluations,
definitional equations, and simple propositional helper facts (for example
`regexQuote_examples`, `regsyntaxPrecedence_*`, `unicodeFoldCategoryTable_lookup`,
`htmlIsSafeUrl_examples`, `rsynQuoteRunes_233_hex`,
`regexcapWordChar_examples`).  Standard core
axioms `propext`, `Classical.choice`, and `Quot.sound` arise from Lean's
`by_cases`/`decide`/`omega` proof terms and are the same standard foundation
reported by the existing `StdlibStrings`/`StdlibFormats` ledgers.

## Coverage summary

| # | Module / area | Target functions | Theorems | Main contracts |
| --- | --- | --- | ---: | --- |
| 1 | `regex.x` | sets, shorthands, hex, constructors, braces, class range/finalize, table union, node-first, should-try, advance, quote | 80 | membership iff, table algebra, prefilter/advance laws, parser helpers |
| 2 | `regsyntax.x` | empty-op context, word char, precedence, empty width, hex, rune matching, simplify branches | 72 | exact mask/zero-width/rune laws; fold fixed-point/termination; preserved simplified child |
| 3 | `unicode.x`, `unicodex.x` | category/ASCII predicates, category names, scalar validation/from-code, title/fold/blank, case dispatch | 80 | classification iff/disjointness, scalar bounds/round-trip, fold/title/blank laws |
| 4 | `unicode_casetables.x` | bisect, case delta, apply case, special-to, lookup, fold tables | 37 | sorted bisect spec, delta/sentinel parity, apply/special bounds, lookup laws |
| 5 | `unicode_tables.x` | range contains, binary search is16/is32, table contains/is/in/is_one_of, graphic/print/ascii-hex tables | 31 | containment/search soundness+completeness, membership iff, name sets |
| 6 | `tabwriter.x` | init flags, cell/line state, write step, pad, padding, width block, block scans | 58 | escape/flag/width/discard laws; fixed escape/formfeed and sentinel block laws |
| 7 | `htmltmpl.x` | hex char/digit, safe URL scan, URL keep/normalize, srcset split | 30 | hex mask/validity, URL scheme safety, keep/encode length + examples |
| 8 | `regexprog.x` | set single-char/dot/ranges, append patches, validate, skip/normalize/prefix/start-cond, quote runes | 88 | scan/dot/ranges specs, validator state laws, prefix/start-cond examples, hex-quote laws |
| 9 | `rsyn.x` | digit/parse number, negate/sort-merge ranges, shorthand ranges, quote runes, prog helpers, AST accessors | 82 | range examples/round-trips, merge laws, shorthand membership, hex quote laws, prefix laws |
| 10 | `regexcap.x`, `rsub.x` | word-char, group string/index/end, result lengths, rsub digit/parse number | 29 | slice bounds/length, index sentinel, parser bounds/examples |
| | **Total** | | **615** | |

All theorem names grouped by module follow below (generated from the Lean file;
the count in each heading matches the fenced list).


## 1. `regex.x` — character sets, classes, braces, first-sets, quoting (80 theorems)

Modeled source functions (lines in `stdlib/core/text/regex.x`):

- `regex_blank_flags` (123–131), `regex_build_set` (157–173),
  `regex_make_set` (175–177), `regex_flags_to_table` semantics abstracted via
  `RegexSetModel.table`.
- `regex_set_single` (179–189), `regex_set_dot` (191–202),
  `regex_set_shorthand` (204–241), `regex_set_matches` (243–260),
  `regex_is_shorthand` (262–265), `regex_hex_value` (267–279).
- `regex_make_concat` (281–289), `regex_make_alt` (291–299),
  `regex_make_repeat` (301–309).
- `regex_parse_braces` (509–556) via `RegexBraceModel`, `regexScanDigits`,
  `regexParseBrace`.
- `regex_add_class_range` (435–458) and the finalization logic of
  `regex_parse_class` (497–505) via `regexClassFinalize`.
- `regex_table_union` (649–661), `regex_node_first` (663–724, including the
  concat 678–695 and alternate 696–713 loops), `regex_should_try` (1021–1033),
  the post-match position advance shared by `regex_count`/`regex_replace`/
  `regex_find_all`/`regex_split` (1075, 1100, 1128, 1162), and `regex_quote`
  (1176–1198).

Key laws checked:

- Exact low/high membership characterizations for `regexBuildSet`,
  `regexSetSingle`, `regexSetDot`, and every shorthand (`d/D/w/W/s/S`), plus the
  source's `else` fallback to the whitespace class for any other character.
- `regexHexValue` digit/upper/lower ranges and `-1` on invalid characters.
- `regexMakeConcat`/`Alt`/`Repeat` constructor and normalization laws.
- Brace parser invalid cases, field equations, and concrete examples.
- Class-range swapping (`first > second`), special-range coverage, flag/specials
  invariants, and class finalization laws.
- `regexTableUnion` commutativity, associativity, idempotence, and zero laws.
- First-set operations: nullability, high-code, and union laws; `regexShouldTry`
  nullable/past-end/ASCII/high-code and iff characterization; `regexAdvance`
  zero-length/positive/gt/iff laws.
- Quote-special membership, length bounds, and concrete examples.

Not modelled / gaps: the recursive pattern parser (`regex_parse_escape_node`,
`regex_parse_class_item`, class/atom/sequence/alternation scans), compiler
emission/patching and the backtracking VM `regex_match_from`, `find`/`count`/
`replace`/`find_all`/`split` output assembly, and string-rendering details of
`regex_quote`.  `regex_parse_braces` covers the brace field validation and
numeric scan, not its integration into a complete parse; table predicates use
`Nat → Bool` instead of a 256-character string.

### `regex.x` theorem names (80)

```text
regexSetMatches_buildSet_lt, regexSetMatches_buildSet_ge, regexSetMatches_single_lt, regexSetMatches_single_iff,
regexSetMatches_dot_lt, regexSetMatches_dot_ge, regexSetMatches_dot_iff, regexSetShorthand_D_high,
regexSetShorthand_d_high, regexSetShorthand_digit_iff, regexSetShorthand_D_iff, regexSetShorthand_word_iff,
regexSetShorthand_W_iff, regexSetShorthand_space_iff, regexSetShorthand_S_iff, regexSetShorthand_other_eq,
regexIsShorthand_true_iff, regexHexValue_digit, regexHexValue_upper, regexHexValue_lower,
regexHexValue_ascii_valid_iff, regexHexValue_invalid, regexHexValue_digit_bounds, regexHexValue_examples,
regexMakeConcat_nil, regexMakeConcat_single, regexMakeConcat_many, regexMakeAlt_nil,
regexMakeAlt_single, regexMakeAlt_many, regexMakeRepeat_zero, regexMakeRepeat_one,
regexMakeRepeat_general, regexBraceInvalid_fields, regexParseBrace_examples, regexAddClassRange_flags_swap,
regexAddClassRange_specials_swap, regexAddClassRange_flags_iff, regexAddClassRange_no_special_below, regexAddClassRange_full_special,
regexClassFinalize_no_high, regexClassFinalize_high, regexTableUnion_comm, regexTableUnion_assoc,
regexTableUnion_idem, regexTableUnion_zero_left, regexTableUnion_zero_right, regexFirstConcat_nil_fields,
regexFirstConcat_nullable_true_all, regexFirstConcat_nullable_false_imp, regexFirstConcat_head_nonnullable, regexFirstConcat_head_nullable,
regexFirstConcat_high_imp, regexFirstAlt_nil_fields, regexFirstAlt_nullable_iff, regexFirstAlt_high_iff,
regexFirstAlt_union, regexFirstSet_props, regexFirstRepeat_nullable_iff, regexFirstRepeat_star_nullable,
regexFirstRepeat_plus_nullable, regexFirstRepeat_preserves_table, regexFirstRepeat_preserves_high, regexShouldTry_nullable,
regexShouldTry_past_end, regexShouldTry_ascii, regexShouldTry_high, regexShouldTry_iff,
regexAdvance_zero_length, regexAdvance_positive_length, regexAdvance_gt, regexAdvance_iff,
regexQuoteChar_length, regexQuoteChar_mem_iff, regexQuoteChar_nonspecial, regexQuoteChar_special_head,
regexQuote_length, regexQuote_special_contains, regexQuote_nonspecial_contains, regexQuote_examples,
```

## 2. `regsyntax.x` — empty-width context, rune matching, precedence, simplify (72 theorems)

Modeled source functions (lines in `stdlib/core/text/regsyntax.x`):

- `regsyntax_is_word_char` (136–138), `regsyntax_empty_op_context` (113–134).
- `regsyntax_precedence` (274–279).
- `regsyntax_inst_match_empty_width` (371–391).
- `regsyntax_hex` (258–268), as a fuel model with decimal/hex digit checks.
- `regsyntax_inst_match_rune_pos` (393–434), including the single-rune fold
  loop (399–409), multi-range direct scan (412–420), and fold fallback
  (421–432).
- `regsyntax_simplify` unary/concat/alternate branches (440–515) over `SynRe`
  and opcode constants 1..19, with helper `regsyntaxSimplifyUnary/Concat/Alt`.

Key laws checked:

- Word-character iff and examples; all empty-op-context branches (word/word,
  word/newline, word/negative, word/other, newline/word, negative/word,
  plain, newline/newline, negative/negative, mixed word/plain) with exact
  mask answers.
- Precedence values for alternate/concat/star/plus/quest/repeat and literal
  default/bounds.
- Empty-width assertion branches, unknown op, and word-boundary complement.
- Hex renderer zero/digit validity, nonzero non-empty, valid digit bounds, and
  examples.
- Range-pair scan nil/single/hit/second-hit and membership iff.
- Rune-position matching: empty/single exact/single miss without fold/single
  fixed position/multi direct/miss without fold/fold fallback.
- Simplify branches: repeat `{0,0}`, `{1,1}`, star/plus, general; capture,
  concat drop/all-empty/keep/order, alternate drop/all-no-match/keep.  STAR and
  PLUS repeat simplifications preserve the simplified child
  (`regsyntaxSimplifyUnary_repeat_star_keeps_simplified_child`,
  `regsyntaxSimplifyUnary_repeat_plus_keeps_simplified_child`).
- Fold loop: the fixed-point stopping rule (`regsyntaxFoldHit_fixed_point`),
  ASCII-fold idempotence (`regsyntaxAsciiFold_idem`), and `'A'`/`'a'`/`'b'`
  match witnesses (`regsyntaxFoldHit_ascii_A_a/b`,
  `regsyntaxInstMatchRunePos_ascii_A_a/b`).

Not modelled / gaps: the fold-loop fuel parameter represents the source's
64-step bound (`fuel = 64` for the concrete source guard); `regsyntax_error_string`,
`regsyntax_op_string`,
`regsyntax_inst_op_string`, `regsyntax_regexp_is_literal`,
`regsyntax_regexp_max_cap`, `regsyntax_regexp_cap_names`/`collect_cap_names`,
`regsyntax_regexp_equal`, `regsyntax_escape_rune`, `regsyntax_regexp_string`,
`regsyntax_node_string`, `regsyntax_write_regexp`, and recursive composition
of `regsyntax_simplify` over nested subtrees (the branch models take the
already-simplified child as input).  The runtime Unicode category table is not
reproduced; word-char matching is the ASCII predicate used by the source.

### `regsyntax.x` theorem names (72)

```text
regsyntaxIsWordChar_iff, regsyntaxIsWordChar_examples, regsyntaxEmptyOpContext_word_word, regsyntaxEmptyOpContext_word_newline,
regsyntaxEmptyOpContext_word_neg, regsyntaxEmptyOpContext_word_other, regsyntaxEmptyOpContext_newline_word, regsyntaxEmptyOpContext_neg_word,
regsyntaxEmptyOpContext_plain, regsyntaxEmptyOpContext_newline_newline, regsyntaxEmptyOpContext_neg_neg, regsyntaxEmptyOpContext_mixed_word_plain,
regsyntaxPrecedence_alternate, regsyntaxPrecedence_concat, regsyntaxPrecedence_star, regsyntaxPrecedence_plus,
regsyntaxPrecedence_quest, regsyntaxPrecedence_repeat, regsyntaxPrecedence_literal, regsyntaxPrecedence_bounds,
regsyntaxInstMatchEmptyWidth_beginLine, regsyntaxInstMatchEmptyWidth_endLine, regsyntaxInstMatchEmptyWidth_beginText, regsyntaxInstMatchEmptyWidth_endText,
regsyntaxInstMatchEmptyWidth_wordBoundary, regsyntaxInstMatchEmptyWidth_noWordBoundary, regsyntaxInstMatchEmptyWidth_unknown, regsyntaxInstMatchEmptyWidth_word_complement,
regsyntaxHex_zero, regsyntaxHexDigit_valid, regsyntaxHexFuel_chars_valid, regsyntaxHex_chars_valid,
regsyntaxHexFuel_nonzero_nonempty, regsyntaxHex_nonzero_nonempty, regsyntaxHex_examples, regsyntaxRangePosPairs_nil,
regsyntaxRangePosPairs_single_none, regsyntaxRangePosPairs_single_hit, regsyntaxRangePosPairs_second_hit, regsyntaxRangePosPairs_iff,
regsyntaxFoldHit_fixed_point, regsyntaxInstMatchRunePos_empty, regsyntaxInstMatchRunePos_single_exact, regsyntaxInstMatchRunePos_single_miss_noFold,
regsyntaxInstMatchRunePos_single_fixed, regsyntaxInstMatchRunePos_single_fold_first, regsyntaxAsciiFold_upper, regsyntaxAsciiFold_other,
regsyntaxAsciiFold_idem, regsyntaxFoldHit_ascii_A_a, regsyntaxFoldHit_ascii_A_b, regsyntaxInstMatchRunePos_ascii_A_a,
regsyntaxInstMatchRunePos_ascii_A_b, regsyntaxInstMatchRunePos_multi_direct, regsyntaxInstMatchRunePos_multi_miss_noFold, regsyntaxInstMatchRunePos_multi_fold_fallback,
regsyntaxSimplifyUnary_repeat_zero_repeat, regsyntaxSimplifyUnary_repeat_one, regsyntaxSimplifyUnary_repeat_star_keeps_simplified_child, regsyntaxSimplifyUnary_repeat_plus_keeps_simplified_child,
regsyntaxSimplifyUnary_repeat_general, regsyntaxSimplifyUnary_capture, regsyntaxSimplifyUnary_star, regsyntaxSimplifyConcat_empty,
regsyntaxSimplifyConcat_drop_empty, regsyntaxSimplifyConcat_all_empty, regsyntaxSimplifyConcat_keeps_two, regsyntaxSimplifyConcat_drops_middle,
regsyntaxSimplifyAlt_empty, regsyntaxSimplifyAlt_drop_nomatch, regsyntaxSimplifyAlt_all_nomatch, regsyntaxSimplifyAlt_keeps_two,
```

## 3. `unicode.x` and `unicodex.x` — classification, scalars, title/fold helpers (80 theorems)

Modeled source functions (lines in `stdlib/core/text/unicode.x` and
`unicodex.x`):

- Category-code predicates for `unicode_is_letter`, `mark`, `number`,
  `decimal_digit`, `punctuation`, `symbol`, `separator`, `control`,
  `is_printable`, `is_graphic` (122–174, 200–212), parameterized by the
  runtime category code.
- `unicode_category_name` mapping (88–120) over codes 0..28 and `"Cn"` default.
- ASCII predicates (`unicode_is_ascii`, upper/lower/letter/digit/hex/alnum/
  whitespace/punct/alphanumeric/control/graphic/printable/punctuation/octal)
  (214–405).
- `unicode_is_valid_scalar` (287–295) and `unicode_from_code` (434–438).
- `unicode_to_title` (341–357, fallback `unicode_to_upper` abstracted),
  `unicode_to_title_text` (361–370).
- `unicode_simple_fold` (301–316; ASCII branch exact, non-ASCII runtime
  `case_fold`/`to_lower` abstracted via a parameter).
- `unicode_equal_fold` (322–335), `unicode_is_blank` (443–448).
- `unicode_ascii_to_lower`/`upper` (409–426) and `unicodex_to`
  (`unicodex.x:19–23`).

Key laws checked:

- Category predicate iff characterizations, disjointness implications, and
  graphic/printable inclusion (space separator is printable but not graphic).
- Category-name table length 29 and concrete name/default lookups.
- ASCII predicate iff/examples and cross-predicate relationships.
- Scalar validity bounds (`0..1114111`, surrogate exclusion), `unicode_from_code`
  some/none/round-trip/valid-nat laws.
- Title mapping: Latin digraph ranges, Georgian unchanged, Greek `0x1F80`/
  `0x1F90`/`0x1FA0` specials, `0x1FB3`/`0x1FC3`/`0x1FF3`, and upper fallback.
- `unicode_equal_fold`: length agreement, nil laws, reflexivity, symmetry,
  transitivity, and examples.
- ASCII case conversion range/idempotence/swap laws; blank = tab, space, or
  category `Zs`; `unicodex_to` case dispatch.

Not modelled / gaps: the pure-X Unicode 16.0.0 data tables in
`stdlib/core/text/unicode_data16.x` (category ranges, whitespace, simple
upper/lower/fold mappings and multi-scalar case-fold text expansions) which
replaced the runtime `_runtime_unicode_*` tables after this model was written;
full `unicode_to_upper`/`unicode_to_lower`/`case_fold` tables and their UTF-8
expansion, `unicode_to_title_text`/full text case folding for multi-scalar
expansions, and category predicates `unicode_is_upper`/`lower`/`titlecase`
beyond the code-level predicates modelled here.  The title fallback and
non-ASCII simple-fold branch are abstract parameters, not concrete Unicode
table data; the pure-X tables and `unicode.x`/`strings.x` migration are
differentially tested against the historical runtime primitives by
`test/stdlib/unicode_diff_test.x`.

### `unicode.x` theorem names (80)

```text
uniIsLetterCode_iff, uniIsMarkCode_iff, uniIsNumberCode_iff, uniIsPunctuationCode_iff,
uniIsSymbolCode_iff, uniIsSeparatorCode_iff, uniIsControlCode_iff, uniIsLetter_disjoint_mark,
uniIsLetter_disjoint_number, uniIsPunctuation_disjoint_symbol, uniIsSymbol_disjoint_separator, uniIsPrintable_iff,
uniIsGraphic_iff, uniGraphic_imp_printable, uniPrintable_not_graphic_iff_space, unicodeCategoryNames_length,
unicodeCategoryNameOf_examples, uniIsAsciiLetter_iff, uniIsAsciiLetter_upper_or_lower, uniIsAsciiUpper_lower_disjoint,
uniIsAsciiHexDigit_iff, uniIsAsciiDigit_imp_hex, uniIsAsciiAlnum_iff, uniIsAsciiWhitespace_iff,
uniIsAsciiWhitespace_examples, uniIsAsciiPrintable_iff, uniIsAsciiGraphic_iff, uniIsAsciiPrintable_graphic_space,
uniAsciiControl_printable_complement, uniIsAsciiPunctuation_iff, uniIsAsciiPunctuation_examples, uniIsAsciiOctalDigit_iff,
uniIsAsciiOctal_imp_digit, uniAsciiToLower_upper, uniAsciiToUpper_lower, uniAsciiToLower_idem,
uniAsciiToUpper_idem, uniAsciiToLower_toUpper, uniAsciiToUpper_toLower, uniAsciiToLower_range,
uniAsciiToLower_fixes_nonupper, uniIsValidScalar_iff, uniIsValidScalar_boundaries, uniFromCode_some_iff,
uniFromCode_invalid_none, uniFromCode_valid_bounds, uniFromCode_roundtrip, uniFromCode_of_valid_nat,
uniTitleModel_digraph1, uniTitleModel_digraph2, uniTitleModel_digraph3, uniTitleModel_georgian,
uniTitleModel_greek_1F80, uniTitleModel_greek_1F90, uniTitleModel_greek_1FA0, uniTitleModel_specials,
uniTitleModel_default, uniTitleModel_ascii_fallback, uniTitleTextModel_length, uniTitleTextModel_nil,
uniSimpleFoldModel_upper, uniSimpleFoldModel_lower, uniSimpleFoldModel_ascii_other, uniSimpleFoldModel_nonascii,
uniSimpleFoldModel_idem_ascii, uniEqualFoldList_nil, uniEqualFoldList_nil_left, uniEqualFoldList_nil_right,
uniEqualFoldList_length_eq, uniEqualFoldList_refl, uniEqualFoldList_symm, uniEqualFoldList_trans,
uniEqualFoldList_examples, uniIsBlank_tab, uniIsBlank_space, uniIsBlank_category,
unicodexTo_upper, unicodexTo_lower, unicodexTo_title, unicodexTo_other,
```

## 4. `unicode_casetables.x` — binary search, case deltas, apply/lookup (37 theorems)

Modeled source functions (lines in `stdlib/core/text/unicode_casetables.x`):

- `unicode_casetables_bisect` (91–103) as `caseBisectFuel`/`caseBisect` over
  a sorted list of `CaseRangeModel`.
- `unicode_casetables_case_delta` (105–135), including the `UPPER_LOWER =
  1114112` sentinel parity/range logic.
- `unicode_casetables_apply_case` (137–144).
- `unicode_casetables_special_to_upper/lower/title` (146–162).
- `unicode_casetables_lookup` (259–268), `unicode_casetables_fold_category`
  (271–273), `unicode_casetables_fold_script` (275–277).

Key laws checked:

- Binary search specification: returned index bounds, exact partition
  characterization (`caseBisect_spec`), sortedness-driven monotonicity,
  `caseBisect_eq_n_iff`, and high-bound lemmas; fuel bound never exceeds
  `high`.
- Case-delta: outside-range/singleton hit/miss cases, upper/lower parity for
  normal ranges and the sentinel, delta zero when all entries are below code.
- Apply-case: out-of-range unchanged, no-delta unchanged, in-range result
  bounds; special-to mapping changed/unchanged/zero-delta laws.
- Table lookup nil/head-hit/head-miss, some-membership, none/some iff, and
  examples; fold-category/fold-script table lookup examples.

Not modelled / gaps: the actual large generated `CASETABLES`/Turkish/Azeri data
arrays and runtime table construction are not embedded (algorithms operate on
abstract supplied range/table lists); only representative fold-category/script
table entries are checked.  Any other runtime case-table conversion helpers
outside these functions are out of scope.

### `unicode_casetables.x` theorem names (37)

```text
caseBisectFuel_spec, caseBisectFuel_le_high, caseBisect_spec, caseBisect_le_of_hi_ge,
caseBisect_eq_n_iff, caseBisect_index_hi, caseDeltaOfRange_before, caseDeltaOfRange_singleton_hit,
caseDeltaOfRange_singleton_miss, caseDeltaOfRange_singleton_upper, caseDeltaOfRange_singleton_lower, caseDeltaOfRange_singleton_title,
caseDeltaOfRange_upper_normal, caseDeltaOfRange_lower_normal, caseDeltaOfRange_title, caseDeltaOfRange_upper_parity_even,
caseDeltaOfRange_upper_parity_odd, caseDeltaOfRange_lower_parity_even, caseDeltaOfRange_lower_parity_odd, caseDelta_of_index,
caseDelta_zero_when_all_below, caseApply_bounds, caseApply_no_delta, caseApply_out_of_range,
caseApply_in_range, caseSpecialTo_changed, caseSpecialTo_unchanged, caseSpecialTo_zero_delta,
tableLookup_nil, tableLookup_head_hit, tableLookup_head_miss, tableLookup_some_mem,
tableLookup_none_iff, tableLookup_some_iff_mem, tableLookup_examples, unicodeFoldCategoryTable_lookup,
unicodeFoldScriptTable_lookup,
```

## 5. `unicode_tables.x` — range containment, binary search, table membership (31 theorems)

Modeled source functions (lines in `stdlib/core/text/unicode_tables.x`):

- `unicode_tables_range_contains` (3663–3671) with stride handling.
- `unicode_tables_is16` (3673–3688), `unicode_tables_is32` (3690–3705) and
  the shared binary-search loop (modelled as `uSearchFuel`/`uSearch`).
- `unicode_tables_table_contains` (3707–3718), `unicode_tables_is` (3720–3722),
  `unicode_tables_char_is` (3739–3742), `unicode_tables_in` (3724–3733),
  `unicode_tables_is_one_of` (3735–3737).
- `unicode_tables_graphic_ranges` (3744–3746), `unicode_tables_print_ranges`
  (3748–3750), and `unicode_tables_ascii_hex_digit` (33–40, membership tables).

Key laws checked:

- Range containment iff, lower/upper out-of-range false, stride-1 convenience,
  and strided membership characterization.
- Search loop soundness and completeness under sortedness/non-emptiness;
  `uSearch` true iff membership; `is16` and `is32` agree.
- Table membership guards (negative/large/low/high), `is`/`char_is`,
  `in`/`is_one_of` nil/cons/singleton/iff laws.
- `graphic_ranges` names `L,M,N,P,S,Zs` and `print_ranges` `L,M,N,P,S`:
  lengths, subset relation, extra space-separator case, and membership
  implications.
- `ascii_hex_digit` range table bounds/sortedness, nil table false, and exact
  membership iff for code values 0..127 (digit/upper/lower hex ranges).

Not modelled / gaps: the full generated Unicode range data tables (thousands of
ranges) are not re-encoded; the models treat range lists/tables as inputs and
check the algorithms.  Only the small `ascii_hex_digit` table is given concrete
membership content, plus the graphic/print table-name lists.

### `unicode_tables.x` theorem names (31)

```text
uRangeContains_iff, uRangeContains_bounds, uRangeContains_stride1, uRangeContains_out,
uRangeContains_in, uRangeContains_stride_member, uListRangeAt_zero, uListRangeAt_one,
uListRangeAt_two, uIs16_eq_uIs32, uSearchFuel_sound, uSearchFuel_complete,
uSearch_true_iff, uTableContains_negative, uTableContains_large, uTableContains_low,
uTableContains_high, uTableContains_is, uTableContains_char_is, uTablesIn_nil,
uTablesIn_cons, uIsOneOf_eq, uTablesIn_true_iff, uPrintNames_subset_graphic,
uGraphicNames_space_extra, uGraphicNames_lengths, uPrintTable_imp_graphic, uAsciiHexDigit_r16_bounds,
uAsciiHexDigit_r16_sorted, uIs32_cons_nil_false, uAsciiHexDigit_membership,
```

## 6. `tabwriter.x` — flags, escape/cell state, padding, width blocks (58 theorems)

Modeled source functions (lines in `stdlib/core/text/tabwriter.x`):

- `tabwriter_init` (43–51) flag clearing when `padchar == '\t'`.
- `tabwriter_terminate_cell` (62–71), `tabwriter_add_line` (73–76).
- `tabwriter_write` (78–119) character step including escape state, tab,
  newline, formfeed, and return length.
- `tabwriter_pad_string` (121–132), `tabwriter_write_padding` (134–154).
- `tabwriter_width_for` (156–183): top/bottom block scans (156–164), width
  fold/minwidth/padding/discard-empty logic (165–182).

Key laws checked:

- Flag clamping: with `padchar='\t'` only bit 2 (`ALIGN_RIGHT`) is cleared and
  other bits preserved; non-tab padchar leaves flags unchanged.
- Cell termination appends to last line, creates a line when empty, appends
  buffer text, clears cell text; cell counts and lengths.
- Escape transitions: normal char, open escape with/without strip flag,
  escaped content and delimiters; closing escape emits `0xFF` once when strip
  is clear and drops it when stripping (`twStep_close_escape_no_strip_once`,
  `twStep_close_escape_strip_drops`).
- Tab/vtab/newline/formfeed transitions and `block_tab_pos`; formfeed adds two
  empty sentinel lines (`twStep_formfeed_separator`,
  `twStep_formfeed_vs_newline_lines`), and an empty sentinel line stops the
  upward/downward column-block scans (`twExtendTop_after_empty_line`,
  `twExtendBottomAux_empty_next`, `twExtendBottom_empty_next`).
- Write loop returns input length; pad-string length/all chars; ceil-division
  laws; tab padding rounding, zero-width, success/failure/length laws;
  pad-mode length.
- Width fold >= accumulator and >= any cell; discardable iff every cell has
  width 0 and `htab=false`; width-for-cells min/cell/discard/not-discard/empty
  flag laws; top/bottom block extension bounds and length bounds.

Not modelled / gaps: `tabwriter_format_line_widths` iteration assembly,
`tabwriter_flush` output layout/line joining/alignment output loop
(`out = out + cell.text`, newline placement), debug/`TAB_INDENT` formatting
path, and runtime `_runtime_fail` on invalid inputs.  The source's flush-side
skipping of empty structural sentinel lines and `---\n` debug marker
(`tabwriter.x:212`–`221`) is covered by the regression test but not modelled
as a Lean function; the width/block helpers are modelled on cells/lines lists,
and mutable writer output fields are not modelled beyond the state used by
`write`.

### `tabwriter.x` theorem names (58)

```text
twInitFlags_other, twInitFlags_pad_tab_align_cleared, twInitFlags_pad_tab_other_bits, twAppendLastCell_nil,
twAppendLastCell_nonempty, twAppendLastCell_count, twAppendLastCell_length, twMakeCell_fields,
twTerminateCell_cellText_empty, twTerminateCell_buf_length, twTerminateCell_count, twTerminateCell_lines_nonempty,
twStep_normal, twStep_open_escape_no_strip, twStep_open_escape_strip, twStep_close_escape_no_strip_once,
twStep_close_escape_strip_drops, twStep_escape_content, twStep_escape_delimiters_not_special, twStep_tab,
twCellCount_append_empty_line, twStep_newline, twStep_formfeed_separator, twStep_formfeed_vs_newline_lines,
twWrite_returns_length, twWriteAux_nil, twPadString_zero, twPadString_length,
twPadString_all, twCeilDiv_mul_ge, twCeilDiv_zero, twCeilDiv_pos,
twWritePadding_padchar, twWritePadding_useTabs, twWritePaddingTabs_zero_width, twWritePaddingTabs_ok,
twWritePaddingTabs_fail, twWritePaddingTabs_succeeds, twWritePaddingTabs_length, twWritePadding_pad_length,
twWidthFold_ge_acc, twWidthFold_ge_mem, twDiscardable_iff, twWidthForCells_ge_min,
twWidthForCells_ge_cell, twWidthForCells_discard, twWidthForCells_not_discard, twWidthForCells_empty_flag,
twExtendTop_le, twExtendTop_self, twExtendTop_after_empty_line, twExtendBottomAux_empty_next,
twExtendBottom_empty_next, twExtendBottomAux_ge, twExtendBottom_ge, twExtendBottomAux_le,
twExtendBottomAux_lt_len, twExtendBottom_le_len,
```

## 7. `htmltmpl.x` — hex digits, safe-URL scan, URL normalization, srcset split (30 theorems)

Modeled source functions (lines in `stdlib/core/text/htmltmpl.x`):

- `htmltmpl_is_hex_char` (85–87), `htmltmpl_hex_digit` (104–107) bitwise
  `value & 15`.
- First-occurrence scan and `htmltmpl_is_safe_url` (89–102): colon/slash
  positions, lowercased scheme check for `http`/`https`/`mailto`.
- `htmltmpl_url_normalize` (117–147) keep predicate and percent-encoding loop
  using `>> 4` / `& 15`, unreserved/alphanumeric/percent-hex/punctuation rules.
- First part of `htmltmpl_srcset_filter` (150–173; URL/meta split loop
  157–163) as `htmlUrlMetaSplit`.

Key laws checked:

- Hex character iff/examples; hex digit validity, low-nibble mask/mod
  equivalence, examples.
- First-occurrence search: nil, none iff absent, found index < length,
  `getD` at found index.
- Safe URL: no colon true; slash before colon true; scheme-check reduction when
  no earlier slash; scheme lowercase iff; concrete safe/unsafe examples
  including uppercase HTTPS, mailto, relative slash, javascript/ftp/leading
  colon rejection.
- URL keep predicate: unreserved, alphanumeric, allowed punctuation, percent
  iff (valid `%` + two hex digits), full true iff; normalize length <= 3x input
  length; exact keep/non-keep step equations; examples (space `%20`, valid
  `%2F` preserved, invalid `%2G` becomes `%252G`).
- Srcset split: join prefix+meta equals input; meta empty or begins with
  space/tab.

Not modelled / gaps: `htmltmpl_error_string`, escaping wrappers and parser/glob/
FS entry points (delegated), `htmltmpl_url_filter` wrapper, and the rest of
`htmltmpl_srcset_filter` after the URL/meta split (comma splitting, width/
density metadata validation, output assembly).  Scheme lowering uses ASCII
lowering (`uniAsciiToLower`), which is exact for ASCII scheme names; arbitrary
Unicode scheme lowering is out of scope.  URL normalization assumes byte input
values `0..255` (the source operates on byte strings).

### `htmltmpl.x` theorem names (30)

```text
htmlIsHexChar_iff, htmlIsHexChar_examples, htmlHexDigit_valid, htmlHexDigit_mask_eq_mod,
htmlHexDigit_examples, htmlFindFirst_nil, htmlFindFirst_none_iff, htmlFindFirst_some_lt,
htmlFindFirst_some_get, htmlIsSafeUrl_no_colon, htmlIsSafeUrl_slash_before_colon, htmlIsSafeUrl_scheme_check,
htmlIsSafeUrl_scheme_ok, htmlSchemeOk_lowercase, htmlIsSafeUrl_examples, htmlUrlKeep_unreserved,
htmlUrlKeep_alnum, htmlUrlKeep_punct, htmlUrlKeep_percent_iff, htmlUrlKeep_true_iff,
htmlUrlNormalize_nil, htmlUrlNormalizeAux_length_le, htmlUrlNormalize_length_le, htmlUrlNormalizeAux_cons,
htmlUrlNormalizeAux_nonkeep_encoded, htmlUrlNormalizeAux_keep, htmlUrlNormalize_examples, htmlUrlMetaSplitAux_join,
htmlUrlMetaSplit_join, htmlUrlMetaSplitAux_meta_empty_or_delim,
```

## 8. `regexprog.x` — set classifiers, validator, program helpers, quoting (88 theorems)

Modeled source functions (lines in `stdlib/core/text/regexprog.x`):

- `regexprog_set_is_single_char` (306–321), `regexprog_set_is_dot` (323–334),
  `regexprog_set_ranges` (336–363).
- `regexprog_append_patches` (70–84).
- `regexprog_validate` (483–510) state machine (`parens`, `in_class`, `escaped`).
- `regexprog_skip_nop` (533–547), `regexprog_inst_op_normalized` (549–554),
  `regexprog_prefix` (556–582), `regexprog_start_cond` (584–603),
  `regexprog_quote_runes` (605–625).

Key laws checked:

- Table scan specification: single-char scan counts/finds codes, skip-false
  lemma, unique-match theorem, negated/specials `-1`, all-false `-1`, single
  set code equality; dot checker soundness/completeness/iff; examples.
- Ranges: special-flat membership and even length, scan even length, set-ranges
  even length and special membership decomposition.
- Append-patches length/membership/nil laws.
- Validator: nil/plain digits, unmatched/extra parens, missing bracket/paren,
  trailing backslash priority, escaped pairs, class/escape interactions.
- Skip-nop: bounded result index, invalid -> none, stop at non-skip op, chain
  examples; normalization maps rune1/any/anyNotNl to rune, idempotence, iff;
  prefix examples (two runes, rune-then-fail, capture skip, fold stop, match
  first, rune1, class stop, empty); start-condition examples (fail=255, width
  OR, nop/capture skip, rune stop, invalid target).
- Quote-runes model: empty, length >= 2, escapes, printable examples, and
  fixed hex `\x` laws for codes 11 (`\x0b`), 0 (`\x00`), 31 (`\x1f`).

Not modelled / gaps: fragment construction (`regexprog_fail_frag`, `inst`,
`patch`, `concat_frag`, `alt_frag`, `quest_frag`, `loop_frag`, `star_frag`,
`plus_frag`, `cap_frag`, `rune_frag`, `compile_ast`, `compile`),
`regexprog_parse`/`from_cap`, `dump_inst`/`inst_string`/`prog_string` text
rendering, and byte-level parser details.  Program helpers use a `ProgInst`
record with out/arg/rune, finite fuel guards, and `Option` for invalid PCs;
malformed cyclic rune chains in `prefix` are not modelled for nontermination
beyond the guard/fuel.

### `regexprog.x` theorem names (88)

```text
regexProgScanSingleAux_zero, regexProgScanSingleAux_succ, regexProgScanSingleAux_none, regexProgScanSingleAux_skip,
regexProgScanSingleAux_one, regexProgScanSingle_eq_one, regexProgSetIsSingleChar_negated, regexProgSetIsSingleChar_specials,
regexProgSetIsSingleChar_single, regexProgSetIsSingleChar_all_false, regexProgSetIsSingleChar_singleSet, regexProgDotCheckFuel_succ,
regexProgDotCheckFuel_ok, regexProgDotCheckFuel_true_spec, regexProgDotCheckFuel_iff, regexProgSetIsDot_not_negated,
regexProgSetIsDot_specials, regexProgSetIsDot_true_iff, regexProgSetIsDot_dot, regexProgRangesScanFuel_succ,
regexProgSpecialsFlat_length_even, regexProgSpecialsFlat_mem, regexProgRangesScanFuel_length_even, regexProgSetRanges_length_even,
regexProgSetRanges_mem_nonneg_specials, regexProgAppendPatches_length, regexProgAppendPatches_mem, regexProgAppendPatches_nil_left,
regexProgAppendPatches_nil_right, regexProgValidate_nil, regexProgValidate_single_backslash, regexProgValidate_trailing_escape_priority,
regexProgValidate_missing_bracket, regexProgValidate_missing_paren, regexProgValidate_unexpected_paren, regexProgValidate_balanced_parens,
regexProgValidate_extra_close, regexProgValidate_escaped_paren_is_literal, regexProgValidate_escaped_backslash_then_close, regexProgValidate_paren_in_class_ignored,
regexProgValidate_escaped_close_in_class, regexProgValidate_escape_pair_always_ok, regexProgValidate_digits_ok, regexProgSkipNopFuel_zero,
regexProgSkipNopFuel_succ, regexProgSkipNopFuel_some_lt, regexProgSkipNopFuel_stop, regexProgSkipNopFuel_invalid,
regexProgSkipNop_empty, regexProgSkipNop_invalid, regexProgSkipNop_chain, regexProgSkipNop_from_capture,
regexProgSkipNop_stops_at_rune, regexProgSkipNop_bad_target, regexProgInstOpNormalized_rune1, regexProgInstOpNormalized_runeAny,
regexProgInstOpNormalized_runeAnyNotNl, regexProgInstOpNormalized_rune, regexProgInstOpNormalized_alt, regexProgInstOpNormalized_idempotent,
regexProgInstOpNormalized_eq_rune_iff, regexProgPrefix_two_runes, regexProgPrefix_one_rune, regexProgPrefix_rune_then_fail,
regexProgPrefix_rune_then_capture_match, regexProgPrefix_skips_nop, regexProgPrefix_fold_rune_stops, regexProgPrefix_match_first,
regexProgPrefix_rune1_ok, regexProgPrefix_multi_rune_class_stops, regexProgPrefix_empty_prog, regexProgStartCondAux_succ,
regexProgStartCondAux_invalid, regexProgStartCond_invalid, regexProgStartCond_empty, regexProgStartCond_fail,
regexProgStartCond_empty_width_begin_line, regexProgStartCond_or_two_widths, regexProgStartCond_nop_capture_skip, regexProgStartCond_fail_after_width,
regexProgStartCond_rune_stops, regexProgStartCond_bad_nop_target, regexProgQuoteRunes_empty, regexProgQuoteRunes_length_ge_two,
regexProgQuoteRunes_special_examples, regexProgQuoteRunes_code11_hex, regexProgQuoteRunes_code0_hex, regexProgQuoteRunes_code31_hex,
```

## 9. `rsyn.x` — range algebra, shorthands, quoting, program helpers, AST accessors (82 theorems)

Modeled source functions (lines in `stdlib/core/text/rsyn.x`):

- `rsyn_is_digit` (52–55), `rsyn_parse_number` (57–64).
- `rsyn_negate_ranges` (66–85).
- `rsyn_sort_merge_ranges` (87–127): selection sort, swap, merge, and flat
  representation conversion.
- `rsyn_shorthand_ranges` (129–157).
- `rsyn_quote_runes` (829–846).
- `rsyn_prog_start_cond` (869–891), `rsyn_prog_prefix` (893–947).
- `rsyn_regexp_rune0` (967–974), `rsyn_regexp_sub0` (976–979).

Key laws checked:

- Digit predicate iff/examples; number parser bounds (`pos <= newPos <= length`
  when `pos <= length`), concrete stop/zero/leading-zero/empty cases.
- Range negation: empty/full/middle/boundary/odd-tail examples; range
  membership predicate nil/pair/cons iff.
- Pair/flat round-trips, flatten length = 2x pairs; selection-sort+merge
  concrete laws (sorting, adjacent/overlap/nested/three-range merge, disjoint
  preservation, word shorthand unchanged), output even length; merge two-pair
  adjacent/nested/disjoint general laws.
- Shorthand exact outputs for `d/D/w/W/s/S` and unknown-character fallback;
  contain characterizations for `d`, `D`, `w`.
- Quote-runes: empty, length >= 2, escapes/examples, and fixed hex `\u{...}`
  laws for 233 (`\u{e9}`), 127 (`\u{7f}`), 11 (`\u{b}`).
- Program helpers: invalid/empty start cond; fail/width OR/nop-capture/rune-stop
  examples; prefix empty/invalid, one/two runes, rune1, fold stop, match first,
  nop skip, rune-then-fail, capture skip, multi-rune class stop.
- AST accessors: `rsynRegexpRune0` other/empty/single/pair/take-2/length<=2;
  `rsynRegexpSub0` none iff empty, head, some-membership.

Not modelled / gaps: `rsyn_parse_escape_char` and all parser functions
(class/atom/repeat/sequence/alternation/parse), compiler emit/patch/fragment/
`compile_node`/`compile`, `rsyn_inst_string`/`rsyn_prog_string`, and full
recursive AST string rendering.  `rsyn_sort_merge_ranges` mirrors selection
sort and merge with list functions rather than in-place array mutation;
malformed cyclic programs in `prog_prefix`/`prog_start_cond` are approximated
by the 10000-step guard.

### `rsyn.x` theorem names (82)

```text
rsynIsDigit_iff, rsynIsDigit_examples, rsynParseNumberAux_zero, rsynParseNumberAux_succ,
rsynParseNumber_examples, rsynParseNumberAux_pos_ge, rsynParseNumber_pos_ge, rsynParseNumberAux_pos_le,
rsynParseNumber_pos_le, rsynNegateRangesAux_nil, rsynNegateRangesAux_single, rsynNegateRangesAux_cons,
rsynNegateRanges_empty, rsynNegateRanges_full, rsynNegateRanges_examples, rsynRangesContain_nil,
rsynRangesContain_pair, rsynRangesContain_cons, rsynPairsOf_flattenPairs, rsynFlattenPairs_pairsOf_flatten,
rsynFlattenPairs_length, rsynSortMergeRanges_empty, rsynSortMergeRanges_single, rsynSortMergeRanges_unsorted,
rsynSortMergeRanges_adjacent, rsynSortMergeRanges_overlap, rsynSortMergeRanges_nested, rsynSortMergeRanges_three_merge,
rsynSortMergeRanges_disjoint, rsynSortMergeRanges_word_shorthand, rsynSortMergeRanges_length_even, rsynMergePairsAux_nil,
rsynMergePairsAux_cons_nil, rsynMergePairsAux_cons_one, rsynMergePairs_single, rsynMergePairs_two_adjacent,
rsynMergePairs_two_nested, rsynMergePairs_two_disjoint, rsynShorthandRanges_d, rsynShorthandRanges_D,
rsynShorthandRanges_w, rsynShorthandRanges_W, rsynShorthandRanges_s, rsynShorthandRanges_S,
rsynShorthandRanges_other, rsynShorthandRanges_d_contain, rsynShorthandRanges_D_contain, rsynShorthandRanges_w_contain,
rsynQuoteRunes_empty, rsynQuoteRunes_length_ge_two, rsynQuoteRunes_special_examples, rsynQuoteRunes_233_hex,
rsynQuoteRunes_127_hex, rsynQuoteRunes_11_hex, rsynRegexpRune0_other, rsynRegexpRune0_empty,
rsynRegexpRune0_single, rsynRegexpRune0_pair, rsynRegexpRune0_eq_take_two, rsynRegexpRune0_length_le_two,
rsynRegexpSub0_none_iff, rsynRegexpSub0_head, rsynRegexpSub0_some_mem, rsynProgStartCondAux_succ,
rsynProgStartCondAux_invalid, rsynProgStartCond_invalid, rsynProgStartCond_fail, rsynProgStartCond_widths,
rsynProgStartCond_nop_capture_skip, rsynProgStartCond_fail_after_width, rsynProgStartCond_rune_stops, rsynProgPrefix_empty,
rsynProgPrefix_invalid, rsynProgPrefix_one_rune, rsynProgPrefix_two_runes, rsynProgPrefix_rune1_ok,
rsynProgPrefix_fold_first_stops, rsynProgPrefix_match_first, rsynProgPrefix_skips_nop, rsynProgPrefix_rune_then_fail,
rsynProgPrefix_rune_then_capture_match, rsynProgPrefix_multi_rune_class_stops,
```

## 10. `regexcap.x` and `rsub.x` — group slicing and number parsing (29 theorems)

Modeled source functions (lines in `stdlib/core/text/regexcap.x`,
`stdlib/core/text/rsub.x`):

- `regexcap_word_char` (95–100).
- `regexcap_group_string` (524–531), `regexcap_group_index` (533–537),
  `regexcap_group_index_end` (539–543), `regexcap_result_strings` and
  `regexcap_result_indices` (545–563).
- `rsub_is_digit` (`rsub.x:189–192`), `rsub_parse_number` (194–202).

Key laws checked:

- Word-char iff predicate, equality with `regexWordClass` truth, examples.
- Group slicing: out-of-range slot -> `[]`, negative start/end, backwards
  range, past-end range, valid slice equals `(text.drop s).take (e - s)` and
  length `e - s`; seven concrete examples including full group/empty group.
- Group index start/end: out-of-range -> `-1`, valid -> `caps.getD` slot,
  examples with two groups.
- Result assembly length: strings count = `numGroups`; indices length =
  `2 * numGroups`; concrete indices example.
- `rsub` digit iff/equality with `rsynIsDigit`/examples; number parser
  examples and position monotonic/bounded laws.

Not modelled / gaps: the whole `regexcap` parser/node tree/compiler/execution
engine and `Find*` APIs, `regexcap_bytes_to_text`/bytes conversion and string
hit arrays; `rsub_parse_atom` and the full `rsub` parser/compiler/engine.  Group
indices are nonnegative `Nat` in the model (the source API's negative-group
behaviour is not specified/guarded and is not modelled); `regexcap_result_strings`
and `regexcap_result_indices` model only their output shapes/lengths, not the
program object fields (`num_groups` is passed explicitly).

### `regexcap.x` theorem names (29)

```text
regexcapWordChar_iff, regexcapWordChar_iff_regexWordClass, regexcapWordChar_examples, regexcapGroupString_oob,
regexcapGroupString_neg_start, regexcapGroupString_neg_end, regexcapGroupString_backwards, regexcapGroupString_past_end,
regexcapGroupString_valid_eq, regexcapGroupString_valid_length, regexcapGroupString_examples, regexcapGroupIndex_oob,
regexcapGroupIndex_valid, regexcapGroupIndexEnd_oob, regexcapGroupIndexEnd_valid, regexcapGroupIndex_examples,
regexcapResultStrings_length, regexcapResultIndices_length, regexcapResultIndices_example, rsubIsDigit_iff,
rsubIsDigit_eq_rsyn, rsubIsDigit_examples, rsubParseNumberAux_zero, rsubParseNumberAux_succ,
rsubParseNumber_examples, rsubParseNumberAux_pos_ge, rsubParseNumber_pos_ge, rsubParseNumberAux_pos_le,
rsubParseNumber_pos_le,
```

## 11. Deepened regex/engine, tabwriter and Unicode contracts (28 new theorems)

Added to `XDesign/StdlibText2.lean` beyond the earlier 615 theorems:

- Regex syntax/engine helpers: single-character escape decoder
  `txt2RegexEscape`/`txt2ParseEscapeNode` (examples), class-item head scanner
  `txt2ClassItemChar` (examples), bytecode step/run models
  `Txt2Inst`/`Txt2State`/`txt2StepInst`/`txt2RunFuel`/`txt2Run` with immediate
  match, CHAR success/failure/EOF step laws and literal-word example, and a
  scan loop `txt2FindFromFuel`/`txt2FindFrom` with exact return law and
  examples. These cover small-step instruction control and leftmost start
  scanning; backtracking stack/trail/loop-op instructions remain gaps.
- Tabwriter column math: `twLineWidths`/`twLineWidths_length` (widths count =
  cells - 1), `twAlignCell` left/right concatenation and length laws,
  `twLineCells`/length/nil, `twExtendBottom_self_le`, single-cell
  `twWidthForCells_single`, and `twLineWidths_nil`/`twLineWidths_nil_pad`.
- Unicode/case tables/folding: text fold map length and ASCII-uppercase /
  non-ASCII maps (`uniFoldTextModel_length`,
  `uniSimpleFoldModel_text_upper`, `uniSimpleFoldModel_text_nonascii`), exact
  `unicode_is_space` set model with iff/examples (`txt2UniIsSpace_iff`),
  category-name length positivity for all 0..28 category codes
  (`uniCatNameLen_positive`), `tableLookup_append_head`, exhaustive
  `unicodexTo_exhaustive`, and `uniIsBlank_non_blank_code`.

New theorem names (28):

```text
txt2ParseEscapeNode_examples, txt2ClassItemChar_examples,
txt2Run_immediate_match, txt2Run_char_ok, txt2Run_char_fail, txt2Run_char_eof,
txt2Run_literal_word, txt2FindFrom_exact, txt2FindFrom_examples,
twLineWidths_length, twLineWidths_nil, twLineWidths_nil_pad,
twAlignCell_left, twAlignCell_right, twAlignCell_length, twLineCells_length,
twLineCells_nil, twExtendBottom_self_le, twWidthForCells_single,
uniFoldTextModel_length, uniSimpleFoldModel_text_upper,
uniSimpleFoldModel_text_nonascii, txt2UniIsSpace_examples,
txt2UniIsSpace_iff, uniCatNameLen_positive, tableLookup_append_head,
unicodexTo_exhaustive, uniIsBlank_non_blank_code
```

Remaining honest gaps: full regex AST parser/simplifier/compiler, backtracking
engine with split/star/mark/check/trail state, match-from/full-match/find-all/
replace/split loops; tabwriter flush full output assembly and byte-level
width/escape interactions; generated Unicode tables beyond named ranges and
non-ASCII case-fold/case-range data (tables remain modelled abstractly with
examples); full `unicodex_to` Unicode case dispatch and `unicode_to_upper/lower`
non-ASCII mappings.

