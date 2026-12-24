# Proof Ledger: Compatibility-Layer Go Modules Part 2 (Lean 4)

This ledger covers the new Lean 4 development `formal/XDesign/StdlibCompatGo2.lean`
(namespace `XDesign.Stdlib.CompatGo2`) and the 32 assigned pure-helper Go
compatibility modules under `stdlib/ext/compat-go/`. The development uses only
Lean core (`import Init`; no Mathlib, no `sorry`/`admit`, no custom axioms,
no `native_decide`). Lean version: 4.37.1.

Primary files:

- `formal/XDesign/StdlibCompatGo2.lean` - definitions, models, and proofs.
- `formal/ProofLedgerCompatGo2.md` - this coverage, assumption, and gap ledger.

A follow-up authorized source-fix pass updated ten Go compatibility modules
(`stdlib/ext/compat-go/goast.x`, `goregexp.x`, `goversion.x`, `gotypes.x`,
`goreflect.x`, `goquick.x`, `goslogtest.x`, `gotmpl.x`, `goscanner.x`,
`gorand2.x`) and added/updated regression tests. A residual pass further fixed
`gotypes.x` struct layout alignment padding/tail padding (`gotypes_align_up`,
`gotypes_sizes_sizeof`, `gotypes_sizes_offsetsof`) with regression cases in
`test/stdlib/residual_fixes_test.x`. A wave-3 formal pass further extended the
`GoTypes` model with `align_up` laws, struct-alignment/offset invariants,
default sizes/accessors, interface/union satisfies and assertable helpers. It
did not modify `formal/XDesign.lean`, the compiler runtime, or the build root.
Models and proofs herein were updated to match the fixed behavior.

## Check result and axiom audit

Checked with the required command (no `lake build`, no build-root edits):

```text
cd formal
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake env lean XDesign/StdlibCompatGo2.lean
```

Result: exit code 0. Lean emitted only linter/deprecation/unused-simp warnings;
there were no errors and no `sorry`/`admit`/`native_decide`/custom-axiom
declarations.

Declaration totals in the Lean file: **1,034 theorems**, 525 definitions/structure/inductive/abbrev declarations (485 `def`, 17 `inductive`, 19 `structure`, 4 `abbrev`).

Axiom audit: a temporary copy outside the repository containing `#print axioms`
for all 823 theorems present at the prior pass was checked with exit code 0.
Results for those 823:

- 144 theorems depend on no axioms.
- 230 depend only on `propext`.
- 91 depend only on `propext, Classical.choice`.
- 21 depend only on `propext, Quot.sound`.
- 337 depend only on `propext, Classical.choice, Quot.sound`.

No `sorryAx`, no `Lean.ofReduceBool`/`native_decide`, and no custom axioms
occurred in that sweep. The two residual-pass theorems (`gotypesAlignUp_ge`,
`gotypesAlignUp_examples`) and the 18 wave-3 `GoTypes` additions are ordinary
kernel proofs (`simp`/`decide`/structural induction) in the same file; the file
recompiles exit 0 with no `sorry`/`admit`/`native_decide`/custom axioms, but
the full axiom distribution was not recomputed for those 20 additions. The
deepening follow-up adds 45 theorems (total **888**); they are ordinary kernel
proofs under `import Init`, and the file recompiles exit 0 with no
`sorry`/`admit`/`native_decide`/custom axioms. The full `#print axioms`
distribution was not recomputed for those 45 additions.

## Scope summary

Every assigned module has a dedicated namespace with a faithful model of its
deterministic pure helpers and explicit contracts (roundtrips, iff/bounds,
preservation, idempotence, acceptance/rejection, examples). Parts already modeled
in `StdlibStrings`, `StdlibFormats`, `StdlibCollections`, `StdlibCompatPure`, or
`StdlibCompatRust2` were not duplicated; this file focuses on the assigned Go
modules and shared byte-list/base-256 helpers. The table below gives file and
namespace coverage.

| Module | Source | Lean namespace | Declarations | Theorems |
| --- | --- | --- | ---: | ---: |
| `goast` | `stdlib/ext/compat-go/goast.x` | `GoAst` | 28 | 54 |
| `gobx` | `stdlib/ext/compat-go/gobx.x` | `Gobx` | 11 | 30 |
| `godoc` | `stdlib/ext/compat-go/godoc.x` | `GoDoc` | 23 | 29 |
| `goembed` | `stdlib/ext/compat-go/goembed.x` | `GoEmbed` | 7 | 16 |
| `goexpvar` | `stdlib/ext/compat-go/goexpvar.x` | `GoExpvar` | 14 | 25 |
| `goextra` | `stdlib/ext/compat-go/goextra.x` | `GoExtra` | 5 | 7 |
| `gofmtsrc` | `stdlib/ext/compat-go/gofmtsrc.x` | `GoFmtSrc` | 2 | 5 |
| `gofmtx` | `stdlib/ext/compat-go/gofmtx.x` | `GoFmtx` | 26 | 66 |
| `gofstest` | `stdlib/ext/compat-go/gofstest.x` | `GoFstest` | 9 | 24 |
| `goimporter` | `stdlib/ext/compat-go/goimporter.x` | `GoImporter` | 5 | 15 |
| `goiotest` | `stdlib/ext/compat-go/goiotest.x` | `GoIoTest` | 7 | 20 |
| `goiter` | `stdlib/ext/compat-go/goiter.x` | `GoIter` | 4 | 7 |
| `golog` | `stdlib/ext/compat-go/golog.x` | `GoLog` | 10 | 32 |
| `goparser` | `stdlib/ext/compat-go/goparser.x` | `GoParser` | 13 | 23 |
| `goprinter` | `stdlib/ext/compat-go/goprinter.x` | `GoPrinter` | 9 | 18 |
| `goquick` | `stdlib/ext/compat-go/goquick.x` | `GoQuick` | 6 | 16 |
| `gorand` | `stdlib/ext/compat-go/gorand.x` | `GoRand` | 10 | 20 |
| `gorand2` | `stdlib/ext/compat-go/gorand2.x` | `GoRand2` | 15 | 28 |
| `goreflect` | `stdlib/ext/compat-go/goreflect.x` | `GoReflect` | 83 | 84 |
| `goregexp` | `stdlib/ext/compat-go/goregexp.x` | `GoRegexp` | 6 | 13 |
| `goscan` | `stdlib/ext/compat-go/goscan.x` | `GoScan` | 22 | 20 |
| `goscanner` | `stdlib/ext/compat-go/goscanner.x` | `GoScanner` | 7 | 17 |
| `goslogtest` | `stdlib/ext/compat-go/goslogtest.x` | `GoSlogTest` | 4 | 14 |
| `gostructs` | `stdlib/ext/compat-go/gostructs.x` | `GoStructs` | 2 | 2 |
| `gosym` | `stdlib/ext/compat-go/gosym.x` | `GoSym` | 32 | 51 |
| `gotmpl` | `stdlib/ext/compat-go/gotmpl.x` | `GoTmpl` | 28 | 53 |
| `gotoken` | `stdlib/ext/compat-go/gotoken.x` | `GoToken` | 18 | 36 |
| `gotparse` | `stdlib/ext/compat-go/gotparse.x` | `GotParse` | 13 | 21 |
| `gotypes` | `stdlib/ext/compat-go/gotypes.x` | `GoTypes` | 72 | 73 |
| `gounique` | `stdlib/ext/compat-go/gounique.x` | `GoUnique` | 3 | 11 |
| `goversion` | `stdlib/ext/compat-go/goversion.x` | `GoVersion` | 13 | 26 |
| `goweak` | `stdlib/ext/compat-go/goweak.x` | `GoWeak` | 4 | 9 |
| shared helpers | - | outer `XDesign.Stdlib.CompatGo2` | 14 | 23 |

## Follow-up source fixes and regression tests

An authorized follow-up pass fixed the previously reported concrete defects in
ten modules; paths below are relative to the repository root. Regression tests
live in `test/stdlib/compat_go_fixes_test.x`, with additional cases added to
`test/stdlib/goast_test.x` and `test/stdlib/goversion_test.x`.

1. `stdlib/ext/compat-go/goast.x:1805-1819` (`goast_is_generated`): the scan now
   compares a 9-byte slice (`j + 9`, `text[from j until j + 9]`) with
   `"Code gene"` at lines 1811-1812 instead of an 8-byte slice, so generated
   comments are detected. Covered by `GoAst.goastHasCodeGen_short`,
   `goastHasCodeGen_examples`, `goastIsGenerated_cons_hit`, and
   `goastIsGenerated_examples`.

2. `stdlib/ext/compat-go/goregexp.x:72-104` (`goregexp_split_string`): positive
   `n` now scans match ranges and preserves matched delimiters in the unsplit
   remainder; `n = 1` returns the whole input text and `n = 0` returns empty.
   Covered by `GoRegexp.joinWithSeps`, `splitKeep`, `splitKeep_one`,
   `splitKeep_one_joins`, and `splitKeep_two_preserves_separator`.

3. `stdlib/ext/compat-go/goversion.x:104-110` (`_goversion_kind_rank`): the
   empty release kind now ranks 4, after alpha/beta/rc ranks 1/2/3, so releases
   compare greater than pre-releases. Covered by `GoVersion.kindRank_examples`,
   `kindRank_ordering`, and `compareVersions_examples`.

4. `stdlib/ext/compat-go/gotypes.x:627-632` (`gotypes_type_string`): array type
   strings now render `gotypes_array_of(t).len` instead of `"?"`. Covered by
   `GoTypes.gotypesTypeString_array_lengths` and regression tests.

5. `stdlib/ext/compat-go/goreflect.x:168-172` (`goreflect_overflow_float32`):
   the upper `MAX_FLOAT64` guard was removed, so every magnitude above
   `MAX_FLOAT32` (including infinities) is reported as overflow. Covered by
   `GoReflect.goreflectOverflowFloat32Model_iff` and the updated examples, and
   tested with finite, infinite, and NaN inputs.

6. `stdlib/ext/compat-go/goquick.x:120-143` (`goquick_equal`): after same-type
   comparisons, primitive kinds now return false when the other operand has a
   different primitive kind, preventing rendered-string collisions such as
   integer 5 versus string `"5"`. Covered by
   `GoQuick.quickEqual_cross_type_false` and `quickEqual_cross_type_distinct`.

7. `stdlib/ext/compat-go/goslogtest.x:63-82` (`goslogtest_validate_output`):
   unknown handler kinds are rejected immediately after the line-count check
   (line 74), before the per-line loop, so empty output cannot bypass validation.
   Covered by `GoSlogTest.slogValidateOutput_unknown_empty_rejected`,
   `slogValidateOutput_unknown_nonempty`, and `slogValidateOutput_ok_kind`.

8. `stdlib/ext/compat-go/gotmpl.x:793-817` (`gotmpl_unquote`): after the
   backtick path, arguments whose first character is not `"` are returned
   unchanged at line 796; only quoted arguments are stripped/unescaped.
   Covered by `GoTmpl.tmplUnquote_unquoted_identity` and updated examples.

9. `stdlib/ext/compat-go/goast.x:1222-1241` (`goast_parse_directive`): the name
   separator loop now skips both spaces and tabs (line 1234), so
   `//go:generate\tgo run x` parses tool `generate`, name `go`, args `run x`.
   Covered by `GoAst.goastParseDirective_tab` and tested in `goast_test.x`.

10. `stdlib/ext/compat-go/goscanner.x:272` (`goscanner_scan_operator`): removed
    the discarded duplicate `goscanner_peek(scanner)` before advancing on the
    `<-` path. Regression test scans `a <- b` and verifies IDENT, ARROW, IDENT,
    EOF.

11. `stdlib/ext/compat-go/gorand2.x:66-80,800-814`: `GoRand2Global` now stores
    `norm_has`/`norm_value`, and package-level `gorand2_norm_float64` persists
    the cached second normal sample across package calls. Covered by
    `GoRand2.gorand2NormStep_hit`, `gorand2NormStep_miss`, and
    `gorand2NormStep_miss_then_hit`; the test compares consecutive package
    `norm_float64` results with an equivalent seeded instance.

12. `stdlib/ext/compat-go/gotypes.x:1137-1225` (`gotypes_align_up`,
    `gotypes_sizes_sizeof`, `gotypes_sizes_offsetsof`): struct layout now
    aligns each field offset up to the field alignment before adding its size,
    rounds the struct total up to struct alignment (tail padding), and
    `offsetsof` reports padded offsets. Alignment remains computed from basic
    kinds, array element alignment, and struct field alignment, clamped to
    `[1, max_align]`. Covered by `GoTypes.gotypesAlignUp`,
    `gotypesAlignUp_ge`, `gotypesAlignUp_examples`, `gotypesFieldAlign`,
    `gotypesStructLayout`, `gotypesSizeofGo`, `gotypesAlignFieldsWith`,
    `gotypesAlignofGo`, `gotypesClampAlign`, `gotypesAlignof_bounds`,
    `gotypesAlignof_examples`, `gotypesSizeof_array_struct_examples`, and
    `gotypesOffsetsof_examples`; regression in
    `test/stdlib/residual_fixes_test.x` and `gotypes_test.x`.

Remaining simplifications are recorded as model gaps rather than active defects;
notably the generated marker scan checks the simplified `Code gene` prefix
rather than the full Go line rule, and `goreflect` float arithmetic uses a
scaled threshold model.

## Shared outer helpers

Modeled definitions: `strC`, `fromBase256`, `toBase256Aux`, `writeBase256BE`, `readBase256BE`, `joinWith`, `splitOnByte`, `repeatByte`, `nonEmptyParts`, `asciiSpaceByte`, `trimLeftAscii`, `trimRightAscii`, `asciiTrim`, `trimNonEmptyParts`.

Key laws: little/big-endian base-256 roundtrips and length/byte bounds,
`joinWith` equations, split/nonempty-part membership and separator-freedom lemmas,
`drop_eq_nil_of_length_le`, and trimmed-part nonemptiness.

Theorems: `fromBase256_toBase256Aux`, `fromBase256_toBase256Aux_val`, `toBase256Aux_length`, `toBase256Aux_mem_lt`, `readBase256BE_writeBase256BE`, `writeBase256BE_length`, `writeBase256BE_mem_lt`, `and_mask_lt`, `joinWith_nil`, `joinWith_single`, `joinWith_cons_cons`, `repeatByte_length`, `splitOnByte_cons_ne`, `splitOnByte_cons_sep`, `splitOnByte_no_sep`, `splitOnByte_nonempty`, `splitOnByte_mem_no_sep`, `nonEmptyParts_nil`, `nonEmptyParts_mem_nonempty`, `nonEmptyParts_mem_no_sep`, `nonEmptyParts_no_sep_input`, `drop_eq_nil_of_length_le`, `trimNonEmptyParts_mem`

## Module details

### 1. `goast.x` (namespace `GoAst`)

Source: `stdlib/ext/compat-go/goast.x`.

Modeled definitions/functions: `goastIsUpperByte`, `goastIsExported`, `goastObjKindString`, `goastCommentOne`, `goastCommentText`, `AstExpr`, `goastUnparen`, `ScopeObj`, `goastScopeInsert`, `goastScopeLookup`, `goastTakeNonBlank`, `goastDropSpaces`, `goastDropBlank`, `goastParseDirective`, `GoSpec`, `goastFilterSpec`, `goastHasCodeGenAux`, `goastHasCodeGen`, `goastIsGenerated`, `GoAstMini`, `goastNotNilFilter`

Key modeled surface: EXPORTED-prefix check (`goastIsExported`, ASCII upper byte model), object-kind names (`goastObjKindString`), comment text stripping (`goastCommentOne`, `goastCommentText`), paren stripping on the `AstExpr` model (`goastUnparen`), scope insertion/lookup (`goastScopeInsert`, `goastScopeLookup`), directive scanning (`goastTakeNonBlank`, `goastDropSpaces`, `goastDropBlank`, `goastParseDirective`), declaration-filter specs (`goastFilterSpec`), non-nil node filter (`goastNotNilFilter`), and the generated-file scan (`goastHasCodeGen`, `goastIsGenerated`).

Key laws: Empty/head characterization of exported names; `goastUnparen` is idempotent and always returns an atom; scope insertion returns the first existing object unchanged and otherwise extends the list with a fresh lookup; filter specs drop imports, keep type specs iff `keep`, keep value specs iff filtered names are nonempty, and preserve membership/keep; directive examples with space and tab separators (`goastParseDirective_examples`, `goastParseDirective_tab`); short generated-marker inputs reject (`goastHasCodeGen_short`), positive marker examples detect, and `goastIsGenerated_cons_hit`/examples show comments containing the 9-byte `Code gene` prefix are detected.

Unmodeled gaps: The full AST node hierarchy, positions/`Walk`/`Inspect`/preorder,
`goast_stringify`/printing, comment map entries/filtering, package export checks,
and general directive argument grammar beyond the quoted/bare scanner remain
unmodeled; `unicode.is_upper` is approximated by ASCII `A-Z`. The deepening pass
adds directive-blank scanning (`isDirectiveBlank`/`dropDirectiveBlanks`:
nil/head/idempotence/append/all-blank laws) and `goast_directive_parse_args`
quoting (`QuotedScanResult`, `scanQuotedArg`, `scanBareArg`, `directiveArgsAux`,
`directiveParseArgsL`) with double-quote escapes, raw backticks, unclosed-quote/
trailing-backslash handling and examples. The generated-file scan checks the
simplified 9-byte `Code gene` prefix rather than enforcing the full Go
`DO NOT EDIT.` line rule.

Theorems: `goastIsExported_nil`, `goastIsExported_cons_iff`, `goastIsExported_examples`, `goastObjKindString_examples`, `goastObjKindString_fallback`, `goastCommentText_nil`, `goastCommentOne_line_no_space`, `goastCommentOne_examples`, `goastCommentText_examples`, `goastUnparen_idempotent`, `goastUnparen_is_atom`, `goastUnparen_examples`, `goastScopeLookup_nil`, `goastScopeLookup_cons_same`, `goastScopeLookup_cons_ne`, `goastScopeInsert_nil`, `goastScopeInsert_hit`, `goastScopeInsert_existing`, `goastScopeInsert_absent_lookup`, `goastScopeInsert_absent_length`, `goastScopeInsert_examples`, `goastTakeNonBlank_nonblank`, `goastDropSpaces_32`, `goastDropSpaces_head`, `goastDropBlank_head`, `goastParseDirective_examples`, `goastParseDirective_tab`, `goastFilterSpec_import`, `goastFilterSpec_type_iff`, `goastFilterSpec_value_none_iff`, `goastFilterSpec_value_some`, `goastFilterSpec_value_mem`, `goastFilterSpec_examples`, `goastHasCodeGen_nil`, `goastHasCodeGen_short`, `goastHasCodeGen_examples`, `goastIsGenerated_cons_hit`, `goastIsGenerated_examples`, `goastNotNilFilter_examples`, dropDirectiveBlanks_nil, dropDirectiveBlanks_head_blank, dropDirectiveBlanks_head_nonspace, dropDirectiveBlanks_idempotent, dropDirectiveBlanks_append_blanks, dropDirectiveBlanks_eq_nil_of_all, scanQuotedArg_empty, scanQuotedArg_closing, scanQuotedArg_escape_double, scanQuotedArg_backtick_backslash, directiveArgsAux_nil, directiveArgsAux_all_blanks, directiveParseArgsL_nil, directiveParseArgsL_space_only, directiveParseArgsL_examples.

### 2. `gobx.x` (namespace `Gobx`)

Source: `stdlib/ext/compat-go/gobx.x`.

Modeled definitions/functions: `GobVal`, `gobTagOf`, `gobxAppendNull`, `gobxAppendBool`, `gobxAppendString`, `gobxAppendBytes`, `gobxParseTag`, `GobRegistryModel`, `gobxInitialRegistry`, `gobxRegisterName`, `gobxRemains`.

Key modeled surface: Gob value tags (`gobTagOf`), wire append helpers for null/bool/string/bytes with byte-list lengths, tag parsing (`gobxParseTag`), initial/registered type-name registry (`gobxInitialRegistry`, `gobxRegisterName`), and remaining-body predicate (`gobxRemains`).

Key laws: Tags are below 8 with the source table; appended payloads have expected lengths and exact wire examples; parsing returns expected tags/nil/out-of-bounds; name registration hits return the existing id and preserve the registry, misses allocate a fresh id and remain ordered; `gobxRemains` is true at end and steps over one byte.

Unmodeled gaps: Full gob encoder/decoder for arbitrary structs, maps, interfaces, floats, type descriptors and wire framing; only headers/tags/registry/string-bytes helpers are modeled.

Theorems: `gobTagOf_lt_eight`, `gobTagOf_null`, `gobTagOf_bool`, `gobTagOf_int`, `gobTagOf_string`, `gobTagOf_list`, `gobxAppendNull_length`, `gobxAppendBool_length`, `gobxAppendString_length`, `gobxAppendBytes_length`, `gobxAppendNull_example`, `gobxAppendBool_true_example`, `gobxAppendBool_false_example`, `gobxParseTag_nil`, `gobxParseTag_oob`, `gobxParseTag_null`, `gobxParseTag_bool_true`, `gobxParseTag_bool_false`, `gobxParseTag_bool_missing`, `gobxParseTag_unknown`, `gobxInitialRegistry_next`, `gobxInitialRegistry_lookup`, `gobxRegisterName_initial`, `gobxRegisterName_hit`, `gobxRegisterName_miss`, `gobxRegisterName_preserves`, `gobxRegisterName_next_ge`, `gobxRegisterName_twice`, `gobxRemains_at_end`, `gobxRemains_step`.

### 3. `godoc.x` (namespace `GoDoc`)

Source: `stdlib/ext/compat-go/godoc.x`.

Modeled definitions/functions: `godocStringsContains`, `godocLast?`, `godocDropLast`, `godocUnquote`, `godocDropStar`, `godocTakeUntilBracket`, `godocBaseTypeName`, `godocIllegalPrefixes`, `godocPredeclaredTypes`, `godocPredeclaredFuncs`, `godocPredeclaredConsts`, `godocIsPredeclared`, `godocTakeUpper`, `godocUntilClose`, `godocNoteAtComment`, `godocExported`, `godocAttachMethod`, `godocAsciiLowerByte`, `godocAsciiLower`, `godocStartsWith`, `godocHasIllegalPrefix`, `godocNormSpaceGo`, `godocSynopsisCore`.

Key modeled surface: String-list containment (`godocStringsContains`), quote/base-type helpers (`godocUnquote`, `godocBaseTypeName`, `godocDropLast`, `godocLast?`), illegal-prefix and predeclared name tables (`godocIllegalPrefixes`, `godocIsPredeclared`), note parsing (`godocNoteAtComment` with upper marker/uid/body), exported check (`godocExported`), method attachment (`godocAttachMethod`), prefix test (`godocStartsWith`) and whitespace/illegal-prefix synopsis core (`godocSynopsisCore`).

Key laws: `godocStringsContains` iff list membership; quote stripping returns the middle for matching double/backtick quotes and leaves non-quotes/short values; base type strips at most one `*` and cuts at the first `[`; predeclared iff membership in the 22 types/18 builtins/4 constants lists; notes accept only `//`, require marker length >= 2, parentheses/nonempty uid, and trim the body; exported iff any head is uppercase; attach-method preserves length and updates the first matching base; startsWith reflexive; synopsis examples collapse whitespace and reject illegal prefixes case-insensitively.

Unmodeled gaps: Full package model building, example extraction, HTML/text/markdown printing, comment scanning, receiver string conversion, and sentence-boundary logic of `godoc_synopsis` (only whitespace collapse and illegal-prefix rejection are modeled); note trimming is ASCII rather than full Unicode whitespace.

Theorems: `godocStringsContains_eq_true_iff`, `godocStringsContains_examples`, `godocLast?_append_single`, `godocDropLast_append_single`, `godocUnquote_double`, `godocUnquote_backtick`, `godocUnquote_examples`, `godocDropStar_no_star`, `godocDropStar_star`, `godocTakeUntilBracket_noBracket`, `godocBaseTypeName_plain`, `godocBaseTypeName_star_plain`, `godocBaseTypeName_examples`, `godocIllegalPrefixes_examples`, `godocIsPredeclared_iff`, `godocPredeclared_counts`, `godocIsPredeclared_examples`, `godocNoteAtComment_examples1`, `godocNoteAtComment_examples2`, `godocNoteAtComment_examples3`, `godocExported_eq_true_iff`, `godocExported_examples`, `godocAttachMethod_hit`, `godocAttachMethod_length`, `godocAttachMethod_notfound`, `godocAttachMethod_examples`, `godocStartsWith_nil_left`, `godocStartsWith_self`, `godocSynopsisCore_examples`.

### 4. `goembed.x` (namespace `GoEmbed`)

Source: `stdlib/ext/compat-go/goembed.x`.

Modeled definitions/functions: `splitLastSlash`, `baseName`, `parentName`, `startsWithL`, `impliedDir`, `findEntry`, `fileRead`.

Key modeled surface: Path splitting/parent/base helpers (`splitLastSlash`, `startsWithL`, `impliedDir`), entry lookup (`findEntry`), and bounded file-read model (`fileRead`).

Key laws: Parent/base recompose without slash; no-slash parent/base specification; startsWith iff prefix; impliedDir nil and examples; `findEntry` is some iff a matching entry exists and returns that entry; `fileRead` returns eof at end, rejects nonpositive sizes, stays within bounds and advances.

Unmodeled gaps: Actual filesystem traversal, embed.FS files/directories/glob expansion, read result error types and full `embed` build behavior.

Theorems: `splitLastSlash_none_spec`, `splitLastSlash_some_spec`, `parent_base_recompose`, `no_slash_parent_base`, `baseName_examples`, `startsWithL_iff`, `impliedDir_iff`, `impliedDir_nil`, `impliedDir_examples`, `findEntry_isSome_iff`, `findEntry_some_eq`, `fileRead_eof`, `fileRead_nonpos`, `fileRead_bounds`, `fileRead_progress`, `fileRead_at_end_zero`.

### 5. `goexpvar.x` (namespace `GoExpvar`)

Source: `stdlib/ext/compat-go/goexpvar.x`.

Modeled definitions/functions: `goexpvarDigitChar`, `goexpvarQuoteByte`, `goexpvarQuoteGo`, `goexpvarQuote`, `goexpvarValidByte`, `goexpvarAllValid`, `goexpvarValidName`, `goexpvarSlot`, `ExpVal`, `ExpMap`, `expMapSet`, `goexpvarMapAdd`, `ExpStore`, `goexpvarStoreAllocId`.

Key modeled surface: JSON quote escaping (`goexpvarQuoteByte`, `goexpvarQuote`, `goexpvarDigitChar`), variable-name validation (`goexpvarValidByte`, `goexpvarAllValid`, `goexpvarValidName`), slot construction (`goexpvarSlot`), functional map set/add (`expMapSet`, `goexpvarMapAdd`) and store id allocation (`goexpvarStoreAllocId`).

Key laws: Digit chars for 0..15; quote starts/ends with `"`, leaves plain bytes unchanged and escapes quote/backslash/control bytes with lowercase hex; valid name iff nonempty and every byte > 32 and not quote/backslash; slot is decimal id + `:` + key with length formula; map get-after-set equals set value and other keys are preserved; add creates delta for absent int, adds to existing int, leaves non-int unchanged, and two absent adds sum; alloc id returns current id and advances by one (consecutive test).

Unmodeled gaps: Global mutable store/registry, map iteration/JSON/HTTP handler, float formatting, and `goexpvar_var_string` for functions/maps; functional map representation abstracts sorted key storage.

Theorems: `goexpvarDigitChar_examples`, `goexpvarDigitChar_lt10`, `goexpvarDigitChar_ge10`, `goexpvarQuote_empty`, `goexpvarQuoteByte_plain`, `goexpvarQuote_head`, `goexpvarQuote_getLast`, `goexpvarQuote_examples`, `goexpvarValidByte_iff`, `goexpvarAllValid_iff`, `goexpvarValidName_iff`, `goexpvarValidName_examples`, `goexpvarSlot_examples`, `goexpvarSlot_length`, `expMapSet_get_same`, `expMapSet_get_ne`, `expMapSet_idempotent`, `goexpvarMapAdd_absent`, `goexpvarMapAdd_int`, `goexpvarMapAdd_nonint`, `goexpvarMapAdd_twice_absent`, `goexpvarMapAdd_preserves_other`, `goexpvarStoreAllocId_returns`, `goexpvarStoreAllocId_advances`, `goexpvarStoreAllocId_consecutive`.

### 6. `goextra.x` (namespace `GoExtra`)

Source: `stdlib/ext/compat-go/goextra.x`.

Modeled definitions/functions: `bufferAvailableBuffer`, `builderGrowAccepts`, `ExecCmdModel`, `HandleOutcome`, `withHandle`.

Key modeled surface: Buffer available-length helper (`buffer_available_length`), grow argument validation (`builderGrow`), and handle-state guard model (`withHandle`).

Key laws: Available length is capacity minus length; grow rejects negative sizes and accepts nonnegative sizes; handle guard is not-started/finished rejection and ok only in the permitted state with iff.

Unmodeled gaps: Actual builder allocation/copying, real file/handle lifetime and OS error details beyond the state guard model.

Theorems: `buffer_available_length`, `builderGrow_negative_rejected`, `builderGrow_nonneg_ok`, `withHandle_not_started`, `withHandle_finished`, `withHandle_ok`, `withHandle_ok_iff`.

### 7. `gofmtsrc.x` (namespace `GoFmtSrc`)

Source: `stdlib/ext/compat-go/gofmtsrc.x`.

Modeled definitions/functions: `FmtSrcOut`, `formatSourceModel`.

Key modeled surface: `formatSource` outcome model: decode error, parse error with prefix, and ok with iff classification.

Key laws: Outcomes distinguish decode/parse/ok and parse error messages carry the expected prefix; `formatSource_ok_iff` characterizes acceptance.

Unmodeled gaps: Actual source decoding, parser/printer pipeline and exact formatted bytes.

Theorems: `formatSource_decode_error`, `formatSource_parse_error`, `formatSource_parse_error_prefix`, `formatSource_ok`, `formatSource_ok_iff`.

### 8. `gofmtx.x` (namespace `GoFmtx`)

Source: `stdlib/ext/compat-go/gofmtx.x`.

Modeled definitions/functions: `fmtNatText`, `fmtFormatString`, `fmtPadText`, `FmtVal`, `fmtParseDigits`, `fmtParseIntText`, `fmtToInteger`, `fmtValueText`, `fmtIsString`, `fmtSprintAux`, `fmtSprint`, `fmtSprintln`, `ScanState`, `scanRead`, `scanReadRune`, `scanUnreadRune`, `fmtIsSpaceByte`, `fmtSkipLeading`, `skipSpacePrefixLen`, `fmtSkipSpaces`, `takeWhileP`, `scanToken`, `FmtScanResult`, `scannerScanModel`, `fmtNormalizeSpace`, `fmtScanTokens`.

Key modeled surface: Decimal text (`fmtNatText`), printf-style format string head/last and no-width cases (`fmtFormatString`), padding (`fmtPadText`), integer conversion (`fmtToInteger`), sprint/sprintln (`fmtSprint`, `fmtSprintln`), scanner state/read/unread/skip-space/scan token models (`scanRead`, `scanReadRune`, `scanUnreadRune`, `fmtSkipSpaces`, `takeWhileP`, `scanToken`, `fmtScanTokens`).

Key laws: Format-string output ends with the verb; pad width/alignment/zero/sign and length laws; integer conversion exact for int/float/bool and parse-limited for strings; sprint and sprintln concatenate/append newline; read/unread roundtrip and idempotent unread; skip-spaces drops a maximal prefix, stops on non-space and is idempotent; scan token field/verb/number cases and token length bounds.

Unmodeled gaps: Floating-point fixed/g formatting, actual scanner mutation/position reporting, detailed scan errors, and printf width/precision corner cases beyond modeled helpers.

Theorems: `fmtBoolFalseOfNeTrue`, `fmtNatText_zero`, `fmtNatText_12`, `fmtFormatString_head`, `fmtFormatString_last`, `fmtFormatString_no_width_precision`, `fmtFormatString_example`, `fmtPadText_no_width`, `fmtPadText_wide`, `fmtPadText_left`, `fmtPadText_right_space`, `fmtPadText_zero_nosign`, `fmtPadText_zero_sign`, `fmtPadText_length`, `fmtToInteger_int`, `fmtToInteger_float`, `fmtToInteger_bool_true`, `fmtToInteger_bool_false`, `fmtToInteger_other`, `fmtToInteger_string_42`, `fmtToInteger_string_bad`, `fmtSprint_nil`, `fmtSprint_one`, `fmtSprint_two_strings`, `fmtSprint_two_ints`, `fmtSprint_int_string`, `fmtSprint_string_int`, `fmtSprintln_nil`, `fmtSprintln_one`, `fmtSprintln_two`, `fmtSprintln_ends_newline`, `fmtSprintln_length_pos`, `scanRead_zero`, `scanRead_at_end`, `scanRead_progress`, `scanRead_advances`, `scanReadRune_eof`, `scanReadRune_some`, `scanUnreadRune_false`, `scanUnreadRune_true`, `scanReadRune_unread`, `scanUnreadRune_idempotent`, `fmtIsSpaceByte_examples`, `skipSpacePrefixLen_le`, `fmtSkipLeading_nonspace`, `skipSpacePrefixLen_skipLeading`, `drop_skipSpacePrefixLen`, `fmtSkipSpaces_ge`, `fmtSkipSpaces_le`, `fmtSkipSpaces_idempotent`, `fmtSkipSpaces_stop`, `takeWhileP_all`, `takeWhileP_stop`, `takeWhileP_length_le`, `scanToken_fields`, `scanToken_all`, `scanToken_length_le`, `scannerScanModel_empty`, `scannerScanModel_string_verb`, `scannerScanModel_unknown_verb`, `scannerScanModel_numeric_error`, `scannerScanModel_ok_nonempty`, `fmtScanTokens_nil`, `fmtScanTokens_example`, `fmtScanTokens_nonempty`, `fmtScanTokens_no_space`.

### 9. `gofstest.x` (namespace `GoFstest`)

Source: `stdlib/ext/compat-go/gofstest.x`.

Modeled definitions/functions: `fstestModeDir`, `fstestModeSymlink`, `fstestDefaultDirMode`, `fstestIsDirMode`, `fstestIsSymlinkMode`, `fstestSplitSlash`, `fstestStartsWith`, `fstestPatternValidAux`, `fstestPatternValid`.

Key modeled surface: File-mode flag models (`fstestDefaultDirMode`, `fstestTextMode`, `fstestSymlinkMode`), slash split (`fstestSplitSlash`), prefix test (`fstestStartsWith`), and bracket/class pattern validator (`fstestPatternValid`, `fstestPatternValidAux`).

Key laws: Mode predicates distinguish dir/symlink/text as in source; splitSlash is nonempty, nil/no-slash/exact cases; startsWith iff prefix and reflexive; pattern validator accepts/rejects empty, class, unclosed/unopened brackets, trailing escape and escaped bracket examples, with auxiliary class-state laws.

Unmodeled gaps: Filesystem temp/golden operations, full `path.Match` regex semantics, and actual test execution; only the pure pattern validator and path helpers are modeled.

Theorems: `fstestDefaultDirMode_is_dir`, `fstestDefaultDirMode_not_symlink`, `fstestTextMode_not_dir`, `fstestTextMode_not_symlink`, `fstestSymlinkMode_is_symlink`, `fstestSymlinkMode_not_dir`, `fstestSplitSlash_nil`, `fstestSplitSlash_no_slash`, `fstestSplitSlash_examples`, `fstestSplitSlash_nonempty`, `fstestStartsWith_iff`, `fstestStartsWith_empty`, `fstestStartsWith_self`, `fstestStartsWith_examples`, `fstestPatternValid_empty`, `fstestPatternValid_abc`, `fstestPatternValid_class`, `fstestPatternValid_empty_class`, `fstestPatternValid_unclosed`, `fstestPatternValid_unopened`, `fstestPatternValid_trailing_escape`, `fstestPatternValid_escaped_bracket`, `fstestPatternValidAux_close_class`, `fstestPatternValidAux_open_in_class`.

### 10. `goimporter.x` (namespace `GoImporter`)

Source: `stdlib/ext/compat-go/goimporter.x`.

Modeled definitions/functions: `ImpTok`, `importerIsOpen`, `importerIsClose`, `importerBracketStep`, `importerPackageName`.

Key modeled surface: Importer open/close predicates (`importerIsOpen`, `importerIsClose`), bracket step (`importerBracketStep`), and package-name extraction from token streams (`importerPackageName`).

Key laws: Open/close are exact complements and disjoint; bracket step increments/decrements/neutral and paired open-close balance; package name is none for nil/non-package, identifies the first IDENT token, skips tokens before it, and returns empty when the package token is missing.

Unmodeled gaps: Actual importer import resolution/caching, file loading, compiler importer integration and error propagation.

Theorems: `importerIsOpen_iff`, `importerIsClose_iff`, `importerOpen_close_disjoint`, `importerIsOpen_examples`, `importerIsClose_examples`, `importerBracketStep_open`, `importerBracketStep_close`, `importerBracketStep_neutral`, `importerBracketStep_open_close`, `importerPackageName_nil`, `importerPackageName_nonpkg`, `importerPackageName_pkg_ident`, `importerPackageName_examples`, `importerPackageName_skip`, `importerPackageName_pkg_no_ident`.

### 11. `goiotest.x` (namespace `GoIoTest`)

Source: `stdlib/ext/compat-go/goiotest.x`.

Modeled definitions/functions: `iotestOneByteRequest`, `iotestHalfRequest`, `iotestFromBytesRead`, `IoReadOutcome`, `IoWriteOutcome`, `iotestTimeoutStep`, `iotestTruncateStep`.

Key modeled surface: Deterministic I/O helper models: one-byte/half reader request sizing (`iotestOneByteRequest`, `iotestHalfRequest`), bytes-read construction (`iotestFromBytesRead`), timeout step (`iotestTimeoutStep`), and truncate step (`iotestTruncateStep`).

Key laws: Request sizes are zero/positive/limited as specified; half request sequence/le bounds; bytes-read spec for zero/eof; timeout steps cycle at expected counts; truncate reports limit/error/ok/total and remaining <= limit.

Unmodeled gaps: Real reader/writer errors, blocking/timeout concurrency, `testing/iotest` full readers and file descriptors.

Theorems: `iotestOneByteRequest_zero`, `iotestOneByteRequest_pos`, `iotestHalfRequest_zero`, `iotestHalfRequest_one`, `iotestHalfRequest_two`, `iotestHalfRequest_three`, `iotestHalfRequest_pos`, `iotestHalfRequest_le`, `iotestFromBytesRead_zero`, `iotestFromBytesRead_eof`, `iotestFromBytesRead_spec`, `iotestTimeoutStep_first`, `iotestTimeoutStep_second`, `iotestTimeoutStep_third`, `iotestTimeoutStep_count`, `iotestTruncateStep_at_limit`, `iotestTruncateStep_ok`, `iotestTruncateStep_error`, `iotestTruncateStep_reports_total`, `iotestTruncateStep_remaining_le`.

### 12. `goiter.x` (namespace `GoIter`)

Source: `stdlib/ext/compat-go/goiter.x`.

Modeled definitions/functions: `PullState`, `pullNext`, `pullStop`, `drainAux`.

Key modeled surface: Iterator pull helpers (`pullNext`, `pullStop`, `drainAux`, `pull_drain_items`).

Key laws: Pull-next on empty/cons/stopped states; stop makes subsequent next none; stop is idempotent; draining collects exactly the pulled items.

Unmodeled gaps: Full coroutine/Seq runtime, stop propagation through real containers, and iterator error handling.

Theorems: `pullNext_empty`, `pullNext_cons`, `pullNext_stopped`, `pullStop_next_none`, `pullStop_idempotent`, `drainAux_items`, `pull_drain_items`.

### 13. `golog.x` (namespace `GoLog`)

Source: `stdlib/ext/compat-go/golog.x`.

Modeled definitions/functions: `quoteChar`, `quoteBody`, `quoteL`, `formatMsg`, `sprintAux`, `sprint`, `sprintlnL`, `ensureNewline`, `needTimeFlag`, `prefixAfterFlag`.

Key modeled surface: Quoted-string helper (`quoteL`), message formatting (`formatMsg` verbs %/d/s/q/missing/unknown), sprint/sprintln (`sprint`, `sprintln`), newline normalization (`ensureNewline`), log flag bits and prefix helpers (`golog_flag_values`, `needTimeFlag`, `prefixAfterFlag`).

Key laws: `quoteL` embeds text with expected escaping; `formatMsg` handles percent/verb/missing/unknown cases and two-argument order; sprintn concatenation/newline/idempotence; flag bit values and needTime/prefixAfterFlag cases.

Unmodeled gaps: Actual slog/log writer, time formatting, caller/source-file attribution, structured attributes, and interface/pointer formatting.

Theorems: `quoteL_empty`, `quoteL_quote`, `quoteL_backslash`, `quoteL_newline`, `quoteL_plain`, `formatMsg_nil`, `formatMsg_percent`, `formatMsg_d`, `formatMsg_s`, `formatMsg_q`, `formatMsg_missing`, `formatMsg_unknown`, `formatMsg_two`, `sprint_nil`, `sprint_one`, `sprint_two_strings`, `sprint_two_nonstrings`, `sprint_mixed`, `sprintln_nil`, `sprintln_one`, `sprintln_two`, `ensureNewline_empty`, `ensureNewline_ends_newline`, `ensureNewline_idempotent`, `ensureNewline_existing`, `golog_flag_values`, `needTimeFlag_std`, `needTimeFlag_date_only`, `needTimeFlag_micro`, `needTimeFlag_utc_only`, `prefixAfterFlag_std`, `prefixAfterFlag_msgprefix`.

### 14. `goparser.x` (namespace `GoParser`)

Source: `stdlib/ext/compat-go/goparser.x`.

Modeled definitions/functions: `parserScanComments`, `parserPackageClauseOnly`, `parserImportsOnly`, `parserPrecedence`, `parserTypeStart`, `parserIsAssignOp`, `ParseFileOutcome`, `parseFileControl`, `ParserTokenModel`, `ParserStateModel`, `parserTokAt`, `parserAdvance`, `parserFail`.

Key modeled surface: Parser mode flag predicates (`parserModeFlags`, `parserScanComments`), token precedence bridge to `GoToken`, type-start/assign-op predicates (`parserTypeStart`, `parserIsAssignOp`), parse-file control flow (`parseFileControl` package/imports/full modes), and parser state cursor/advance/fail (`parserTokAt`, `parserAdvance`, `parserFail`).

Key laws: Mode flags map to the source bits; precedence bounds and examples; type-start and assign-op iff/disjointness; package-only/imports-only/full outcomes and declaration failure; in-bounds token access, advance indexes/eof/oob stays eof; fail sets sticky failed flag and retains the first message.

Unmodeled gaps: Full Go parser recursive descent, AST node production, imports/types/expressions/statements, error recovery and position details.

Theorems: `parserModeFlags_examples`, `parserScanComments_iff`, `parserPrecedence_bounds`, `parserPrecedence_examples`, `parserTypeStart_iff`, `parserTypeStart_examples`, `parserIsAssignOp_iff`, `parserIsAssignOp_examples`, `parserTypeStart_assignOp_disjoint`, `parseFileControl_pkgOnly_ok`, `parseFileControl_pkgOnly_fail`, `parseFileControl_importsOnly_ok`, `parseFileControl_full_ok`, `parseFileControl_full_decl_fail`, `parserTokAt_in_bounds`, `parserTokAt_oob`, `parserAdvance_in_bounds`, `parserAdvance_eof`, `parserAdvance_index`, `parserAdvance_oob_stays_eof`, `parserFail_sets`, `parserFail_sticky`, `parserFail_first_message`.

### 15. `goprinter.x` (namespace `GoPrinter`)

Source: `stdlib/ext/compat-go/goprinter.x`.

Modeled definitions/functions: `PrinterConfigModel`, `printerDefaultConfig`, `printUsesSpaces`, `printRepeatList`, `printUnit`, `printIndent`, `printIdentNames`, `printExprList`, `printImportSpec`.

Key modeled surface: Printer config/default (`PrinterConfigModel`), spacing flag (`printUsesSpaces`), repeat list (`printRepeatList`), unit/indent (`printUnit`, `printIndent`), ident/expression lists (`printIdentNames`, `printExprList`), import specs (`printImportSpec`), and mode flags.

Key laws: Repeat-list length equals repeat count; unit output defaults/spaces/tabs and zero width; indent length equals level times tab width; empty/single/two element list formatting; import spec none/some/examples; mode flags disjoint and space flag uses spaces.

Unmodeled gaps: Full AST pretty-printer, line wrapping, comment attachment/placement, source positions, and actual emitted source strings.

Theorems: `printRepeatList_length`, `printUnit_default`, `printUnit_spaces`, `printUnit_tabs`, `printUnit_zero_width_spaces`, `printIndent_length`, `printIndent_level_zero`, `printIdentNames_nil`, `printIdentNames_one`, `printIdentNames_two`, `printExprList_nil`, `printExprList_one`, `printExprList_two`, `printImportSpec_none`, `printImportSpec_some`, `printImportSpec_examples`, `printerModeFlags_disjoint`, `printUsesSpaces_flag`.

### 16. `goquick.x` (namespace `GoQuick`)

Source: `stdlib/ext/compat-go/goquick.x`.

Modeled definitions/functions: `quickMaxCount`, `intRepr`, `QuickVal`, `quickRepr`, `quickEqual`, `quickValuesString`.

Key modeled surface: Max-count calculation (`quickMaxCount`), integer representation (`intRepr`), equality rejecting cross-type rendered collisions (`quickEqual`), and value-string joining (`quickValuesString`).

Key laws: Max count positive/default/explicit and scaled minimum; intRepr examples; equality reflexive and type-specific iff for int/string/bool; mixed primitive kinds return false (`quickEqual_cross_type_false`) and distinct strings false; values-string nil/one/two examples.

Unmodeled gaps: Random generation (`Quick.Check`), shrinking, reflection/config/function invocation, report formatting and full `quick` runner behavior; same-kind `other` payloads still compare by equality in the model.

Theorems: `quickMaxCount_positive`, `quickMaxCount_explicit`, `quickMaxCount_default`, `quickMaxCount_default_100`, `quickMaxCount_scaled_min`, `quickMaxCount_scaled`, `intRepr_5`, `quickEqual_refl`, `quickEqual_int_iff`, `quickEqual_str_iff`, `quickEqual_bool_iff`, `quickEqual_cross_type_false`, `quickEqual_cross_type_distinct`, `quickValuesString_nil`, `quickValuesString_one`, `quickValuesString_two`.

### 17. `gorand.x` (namespace `GoRand`)

Source: `stdlib/ext/compat-go/gorand.x`.

Modeled definitions/functions: `normStep`, `seedState`, `int31Of`, `uint32Of`, `uint64Of`, `intnModel`, `zipfValid`, `iota`, `permModel`, `readWordDraws`.

Key modeled surface: Normal distribution step transitions (`normStep`), seed reset (`seedState`), width-bounded int/uint helpers (`int31Of`, `uint32Of`, `uint64Of`, `pow2_mask_lt`, `intn_mod_lt`, `intnModel`), zipf validity (`zipfValid`), iota slices (`iota`), permutation model (`permModel`), and word draw counts (`readWordDraws`).

Key laws: Normal step hit/miss/miss-then-hit cache behavior; seed clears state; integer draw bounds; mask powers and modulo bounds; `intnModel` none iff invalid and some < bound; zipf validity iff; iota length; permutation negative/length; word draw counts 0/8/9/bounded.

Unmodeled gaps: Actual PRNG state algorithm beyond these deterministic transitions, top-level globals, full Zipf/permutation generation and concurrency safety.

Theorems: `normStep_hit`, `normStep_miss`, `normStep_miss_then_hit`, `seedState_clears`, `int31Of_lt`, `uint32Of_lt`, `uint64Of_lt`, `pow2_mask_lt`, `intn_mod_lt`, `intnModel_none_iff`, `intnModel_some_lt`, `zipfValid_iff`, `zipfValid_rejects`, `iota_length`, `permModel_negative`, `permModel_length`, `readWordDraws_zero`, `readWordDraws_upto_8`, `readWordDraws_9`, `readWordDraws_bounded`.

### 18. `gorand2.x` (namespace `GoRand2`)

Source: `stdlib/ext/compat-go/gorand2.x`.

Modeled definitions/functions: `u64Modulus`, `i64Min`, `i64Max`, `u64Lt`, `toU64`, `appendU64BE`, `appendU64LE`, `readU64BE`, `readU64LE`, `pcgEncode`, `pcgDecode`, `refillCounter`, `refillBufLen`, `ushrNat`, `gorand2NormStep`.

Key modeled surface: Unsigned 64-bit ordering (`u64Lt`), 64-bit wire append/read (`readU64BE`, `readU64LE`, `appendU64BE`, `appendU64LE`), PCG encode/decode (`pcgEncode`, `pcgDecode`), ChaCha refill counters/buffer length (`refillCounter`, `refillBufLen`, `refill`), unsigned shift model (`ushrNat`), float/int mask constants and bounded draws, and package-level cached normal transition (`gorand2NormStep`).

Key laws: `u64Lt` iff unsigned comparison and irreflexive/asymmetric; read after append roundtrip and append length/byte bounds; PCG decode of encode recovers state and encode length; refill reseeds only at twelve and bounded buffer length; `ushrNat` zero/ge64/le/div-power laws; mask/float bit constants and ranges; package-level normal cache hit/miss transitions (`gorand2NormStep_hit`, `gorand2NormStep_miss`, `gorand2NormStep_miss_then_hit`).

Unmodeled gaps: Full PCG/ChaCha block computation, random distribution algorithms, full package-level global-state ordering, and OS/entropy seeding; the cached normal-sample transition is modeled and package `gorand2_norm_float64` now persists its cache in `GORAND2_GLOBAL`.

Theorems: `u64Lt_iff_unsigned`, `u64Lt_irrefl`, `u64Lt_asymm`, `readU64BE_appendU64BE`, `readU64LE_appendU64LE`, `appendU64BE_length`, `appendU64LE_length`, `appendU64BE_bytes_lt`, `appendU64LE_bytes_lt`, `pcgEncode_length`, `pcgDecode_encode`, `refillCounter_steps`, `refillBufLen_steps`, `refillBufLen_bounds`, `refill_reseed_only_at_twelve`, `ushrNat_zero`, `ushrNat_ge64`, `ushrNat_le`, `ushrNat_eq_div_pow`, `rand_int64_mask_lt`, `rand_float64_bits_lt`, `rand_float32_bits_lt`, `int64_mask_constant`, `float64_mask_constant`, `float32_mask_constant`, `gorand2NormStep_hit`, `gorand2NormStep_miss`, `gorand2NormStep_miss_then_hit`.

### 19. `goreflect.x` (namespace `GoReflect`)

Source: `stdlib/ext/compat-go/goreflect.x`.

Modeled definitions/functions: `goreflectKindNames`, `goreflectKindString`, `goreflectChanDirString`, `goreflectKindIsInteger`, `goreflectKindIsFloat`, `goreflectKindIsComplex`, `goreflectKindIsBasic`, `goreflectOverflowFloat32Model`, `goreflectTakeUntilSlash`, `goreflectPackageName`, `goreflectQuoteTagByte`, `goreflectQuoteTagGo`, `goreflectQuoteTag`, `goreflectHexDigit`, `goreflectMod256Bounds`, `goreflectTruncateInt`, `RType`, `RField`, `RMethod`, `rfName`, `rfPkg`, `rfTag`, `rfAnon`, `rfOffset`, `rfTy`, `goreflectMakeField`, `goreflectDefaultType`, `goreflectKindType`, `goreflectElemOrInvalid`, `goreflectKeyOrInvalid`, `goreflectPointerTo`, `goreflectSliceOf`, `goreflectArrayOf`, `goreflectMapOf`, `goreflectChanOf`, `goreflectFuncOf`, `goreflectElemKind`, `goreflectKeyKind`, `goreflectFieldAlign`, `goreflectAlignUp`, `goreflectLayoutFields`, `goreflectHasLastZero`, `goreflectFinalSize`, `goreflectStructOf`, `goreflectNameExported`, `goreflectFieldStringWith`, `goreflectFieldsStringWith`, `goreflectSigParamsGo`, `goreflectSignatureStringWith`, `goreflectMethodStringWith`, `goreflectInterfaceStringWith`, `goreflectTypeStringGo`, `goreflectTypeString`, `goreflectTypeName`, `goreflectListTypeEqualWith`, `goreflectFieldsIdenticalWith`, `goreflectMethodFoundWith`, `goreflectMethodsFoundWith`, `goreflectTypeFoundWith`, `goreflectEmbeddedsFoundWith`, `goreflectInterfaceIdenticalWith`, `goreflectTypeIdenticalGo`, `goreflectTypeIdentical`, `goreflectTypeCanRangeFunc`, `goreflectTypeCanSeq`, `goreflectTypeCanSeq2`, `goreflectTypeOverflowInt`, `goreflectTypeOverflowUint`.

Key modeled surface: Kind-name table and predicates (`goreflectKindString`, `goreflectChanDirString`, `goreflectKindIsInteger/Float/Complex/Basic`), scaled float32 overflow model, package-name extraction (`goreflectPackageName`), tag quoting (`goreflectQuoteTagByte`, `goreflectQuoteTag`), hex digit (`goreflectHexDigit`), integer truncation (`goreflectTruncateInt`), RType kind table/constructors (`goreflectKindType`, pointer/slice/array/map/chan/func/struct), array/struct layout (`goreflectAlignUp`, `goreflectLayoutFields`, `goreflectStructOf`), type string (`goreflectTypeString`, signature/interface/field helpers), type identity and interface identity (`goreflectTypeIdentical`, `goreflectInterfaceIdenticalWith`), range/seq predicates (`goreflectTypeCanRangeFunc`, `goreflectTypeCanSeq`, `goreflectTypeCanSeq2`), and int/uint overflow checks.

Key laws: Predicate iff characterizations; package-name no-slash and path examples; tag quote escapes and head/last quote; hex digit mapping; truncation bounds and exact wrap examples per signed/unsigned width, identity for other kinds; kindType sizes/aligns/bits/comparability for all kind groups; array len clamp/size formula/alignment/comparable; struct empty, offset/alignment examples including last zero-size bump and field comparability; type strings for basic/named/package/pointer/slice/array/map/chan/struct/func/interface; type identity examples incl. named/pkg and order-insensitive interface lists; can-range and can-seq examples; overflow boundaries including magnitudes above MAX_FLOAT64 (`goreflectOverflowFloat32Model_iff`).

Unmodeled gaps: Real floating-point values/overflow thresholds (scaled prototype
model with threshold 3; fixed behavior flags all magnitudes above MAX_FLOAT32),
`ReflectValue` operations (`deep_equal`, conversion, append/copy, map iterators,
slice operations), full field/method lookup and method sets, reflection
assignable/convertible/implements rules, and zero values; RType fields/methods
use list-of-tuple models rather than full source records. The deepening pass adds
the struct-tag scanner/lookup model (`tagIsBlank`/`tagDropBlanks`,
`tagScalarValid`, hex/octal/unicode scalar escape parsing
`parseTagQuotedAux`/`parseTagQuoted`, `scanTagName`/`parseTagEntries`,
`goreflectStructTagLookup`/`goreflectStructTagGet`) with escapes beyond
quote/hex, malformed rejection and examples.

Theorems: `goreflectKindNames_length`, `goreflectKindString_examples`, `goreflectChanDirString_examples`, `goreflectKindIsInteger_iff`, `goreflectKindIsFloat_iff`, `goreflectKindIsComplex_iff`, `goreflectKindIsBasic_iff`, `goreflectKindPredicate_examples`, `goreflectOverflowFloat32Model_examples`, `goreflectOverflowFloat32Model_above`, `goreflectOverflowFloat32Model_between`, `goreflectOverflowFloat32Model_iff`, `goreflectTakeUntilSlash_no_slash`, `goreflectPackageName_no_slash`, `goreflectPackageName_examples`, `goreflectQuoteTagByte_plain`, `goreflectQuoteTag_examples`, `goreflectQuoteTag_head`, `goreflectQuoteTag_getLast`, `goreflectHexDigit_examples`, `goreflectTruncateInt_int8_eq`, `goreflectTruncateInt_uint8_eq`, `goreflectTruncateInt_int16_eq`, `goreflectTruncateInt_uint16_eq`, `goreflectTruncateInt_int32_eq`, `goreflectTruncateInt_uint32_eq`, `goreflectTruncateInt_other`, `goreflectTruncateInt_int8_bounds`, `goreflectTruncateInt_uint8_bounds`, `goreflectTruncateInt_int16_bounds`, `goreflectTruncateInt_uint16_bounds`, `goreflectTruncateInt_examples`, `goreflectKindType_examples`, `goreflectKindType_composite_examples`, `goreflectElemOrInvalid_some`, `goreflectElemOrInvalid_none`, `goreflectKeyOrInvalid_none`, `goreflectElemKind_pointer`, `goreflectElemKind_slice`, `goreflectElemKind_array`, `goreflectKeyKind_map`, `goreflectElemKind_chan`, `goreflectAlignUp_examples`, `goreflectFieldAlign_zero`, `goreflectFieldAlign_pos`, `goreflectLayoutFields_length`, `goreflectStructOf_fields_length`, `goreflectStructOf_examples`, `goreflectStructOf_layout_examples`, `goreflectPointerSlice_examples`, `goreflectArrayOf_examples`, `goreflectArrayOf_len_neg`, `goreflectArrayOf_len_nonneg`, `goreflectArrayOf_size_formula`, `goreflectArrayOf_comparable`, `goreflectArrayOf_align_pos`, `goreflectArrayOf_align_zero`, `goreflectMapChanFunc_examples`, `goreflectNameExported_examples`, `goreflectTypeString_basic_examples`, `goreflectTypeString_named_pkg_examples`, `goreflectTypeString_chan_examples`, `goreflectTypeString_struct_examples`, `goreflectTypeString_func_interface_examples`, `goreflectTypeName_examples`, `goreflectTypeIdentical_examples`, `goreflectTypeIdentical_named_examples`, `goreflectTypeIdentical_interface_examples`, `goreflectTypeCanRangeFunc_examples`, `goreflectTypeCanSeq_examples`, `goreflectOverflow_examples`, tagDropBlanks_idempotent, scanTagName_nil, scanTagName_stops, scanTagName_plain, parseTagQuoted_empty, parseTagQuoted_closing, tagHexVal_examples, tagTakeHex_examples, tagTakeOctAcc_examples, parseTagQuoted_examples, goreflectStructTagLookup_examples, goreflectStructTagGet_some, goreflectStructTagGet_none.

### 20. `goregexp.x` (namespace `GoRegexp`)

Source: `stdlib/ext/compat-go/goregexp.x`.

Modeled definitions/functions: `joinWithSeps`, `splitKeep`, `hasMeta`, `literalPrefixAux`, `numSubexpAux`, `numSubexp`.

Key modeled surface: Split-taking model (`joinWithSeps`, `splitKeep`) for positive/zero/negative n with delimiter preservation, literal-prefix scan (`literalPrefix`), and subexpression counting (`numSubexp`).

Key laws: `splitKeep` zero/negative/one; `n = 1` reassembles all pieces with delimiters (`splitKeep_one`, `splitKeep_one_joins`); positive n preserves separators in the tail (`splitKeep_two_preserves_separator`); length bound; literal prefix is prefix, complete iff no metachar and plain iff no metachar; numSubexp empty/no-paren/examples.

Unmodeled gaps: Actual regexp compiler/matcher/find/replace engine, character-class and escape parsing beyond subexpression counting, and all pattern syntax; only the pure prefix/split helper contracts are modeled.

Theorems: `splitKeep_zero`, `splitKeep_neg`, `splitKeep_one`, `splitKeep_length_le`, `splitKeep_two_preserves_separator`, `splitKeep_one_joins`, `literalPrefix_prefix`, `literalPrefix_complete_iff`, `literalPrefix_plain`, `literalPrefix_stops_at_meta`, `numSubexp_empty`, `numSubexp_examples`, `numSubexp_no_paren`.

### 21. `goscan.x` (namespace `GoScan`)

Source: `stdlib/ext/compat-go/goscan.x`.

Modeled definitions/functions: `GO_EOF`, `GO_IDENT`, `GO_INT`, `GO_FLOAT`, `GO_CHAR`, `GO_STRING`, `GO_RAW_STRING`, `GO_COMMENT`, `GO_SCAN_IDENTS`, `GO_SCAN_INTS`, `GO_SCAN_FLOATS`, `GO_SCAN_CHARS`, `GO_SCAN_STRINGS`, `GO_SCAN_RAW_STRINGS`, `GO_SCAN_COMMENTS`, `GO_SKIP_COMMENTS`, `GO_TOKENS`, `GO_WHITESPACE`, `scanWhitespace`, `nextPos`, `initialPos`, `tokenString`.

Key modeled surface: Whitespace mask decomposition and bit checks (`whitespace_mask_decomposition`, `goTokens_bits`), position advance (`nextPos` line/column), initial BOM/position (`initialPos`), and token string helpers (`tokenString`).

Key laws: Whitespace characters correspond to expected bits and non-whitespace behavior; GoTokens values and bit without ints; nextPos newline increments line/resets column and other advances column; monotone line/positive column; BOM initial position; tokenString EOF/ident/special distinct.

Unmodeled gaps: Full scanner state machine, comments/strings/numbers/operators, and position formatting beyond these basic helpers.

Theorems: `whitespace_mask_decomposition`, `scanWhitespace_tab`, `scanWhitespace_newline`, `scanWhitespace_return`, `scanWhitespace_space`, `scanWhitespace_non_ws`, `scanWhitespace_ge_63`, `goTokens_bits`, `goTokens_value`, `goTokens_bit_without_ints`, `nextPos_newline`, `nextPos_other`, `nextPos_line_monotone`, `nextPos_column_positive`, `initialPos_bom`, `initialPos_none`, `initialPos_regular`, `tokenString_eof`, `tokenString_ident`, `tokenString_special_distinct`.

### 22. `goscanner.x` (namespace `GoScanner`)

Source: `stdlib/ext/compat-go/goscanner.x`.

Modeled definitions/functions: `isDigit`, `isHex`, `isIdentStart`, `isIdentContinue`, `scanPlus`, `dedupAux`, `dedup`.

Key modeled surface: Digit/hex predicates (`isDigit`, `isHex`), identifier start/continue (`identStart`, `identContinue`), plus-token triage (`scanPlus`), and dedup helpers (`dedupAux`, `dedup`).

Key laws: Digit/hex iff and inclusion; underscore/digit start/continue cases; scanPlus returns INC/ADD_ASSIGN/ADD/EOF based on lookahead; dedup membership iff, nodup result, and length never increases.

Unmodeled gaps: Full Go scanner (operators/keywords/literals/comments/line info) except plus helper; the redundant peek in `< -` handling was removed.

Theorems: `isDigit_iff`, `isHex_iff`, `isDigit_implies_isHex`, `identStart_underscore`, `identStart_digit_false`, `identStart_digit_ne_underscore`, `identContinue_digit`, `scanPlus_inc`, `scanPlus_assign`, `scanPlus_add`, `scanPlus_eof`, `dedupAux_mem_iff`, `dedup_mem_iff`, `dedupAux_nodup`, `dedup_nodup`, `dedupAux_length_le`, `dedup_length_le`.

### 23. `goslogtest.x` (namespace `GoSlogTest`)

Source: `stdlib/ext/compat-go/goslogtest.x`.

Modeled definitions/functions: `slogLines`, `SlogOutcome`, `slogCheckLoop`, `slogValidateOutput`.

Key modeled surface: Line splitting (`slogLines`), output validation stage/error classification (`slogValidateOutput`, `slogCheckLoop`), count/empty/unknown/kind checks, and text/JSON line validation predicates.

Key laws: Line splitting nil/no-newline/examples/nonempty; count mismatch rejects; empty lines ok with valid handler kinds; unknown handler kind is rejected for both empty and nonempty output (`slogValidateOutput_unknown_empty_rejected`, `slogValidateOutput_unknown_nonempty`); text/JSON line validators ok/bad and aggregate ok/count/kind cases (`slogValidateOutput_ok_kind`).

Unmodeled gaps: Temporary file creation, actual handler execution and file I/O, full JSON/text field and attribute verification details beyond modeled predicates.

Theorems: `slogLines_nil`, `slogLines_no_newline`, `slogLines_examples`, `slogLines_nonempty`, `slogValidateOutput_count_mismatch`, `slogValidateOutput_empty_lines`, `slogValidateOutput_unknown_empty_rejected`, `slogLines_x`, `slogValidateOutput_unknown_nonempty`, `slogValidateOutput_text_line_ok`, `slogValidateOutput_text_line_bad`, `slogValidateOutput_json_line_ok`, `slogValidateOutput_ok_count`, `slogValidateOutput_ok_kind`.

### 24. `gostructs.x` (namespace `GoStructs`)

Source: `stdlib/ext/compat-go/gostructs.x`.

Modeled definitions/functions: `HostLayoutModel`, `hostLayoutModel`.

Key modeled surface: Host layout reserved-zero and unique-field models (`hostLayout`).

Key laws: Reserved field is zero and layout fields are unique.

Unmodeled gaps: Full struct layout/embedding/reflection and host ABI details; modeled only the deterministic invariant helper.

Theorems: `hostLayout_reserved_zero`, `hostLayout_unique`.

### 25. `gosym.x` (namespace `GoSym`)

Source: `stdlib/ext/compat-go/gosym.x`.

Modeled definitions/functions: `gosymGetNat`, `gosymU8`, `gosymU32`, `gosymU64`, `gosymWord`, `gosymCStringFrom`, `gosymCString`, `gosymNameWithoutInstGo`, `gosymNameWithoutInst`, `gosymSubstring`, `gosymIndexOfAux`, `gosymIndexOf`, `gosymLastIndexOfAux`, `gosymLastIndexOf`, `gosymSymBaseName`, `gosymStarts`, `gosymSymPackageName`, `gosymSymReceiverName`, `gosymSymStatic`, `SymRecord`, `gosymSymOf`, `SymFunc`, `gosymTablePcToFunc`, `gosymTableLookupFunc`, `gosymTableSymByAddr`, `gosymBestLe`, `gosymTableLookupSymAux`, `gosymTableLookupSym`, `gosymBestValid`, `gosymReadVarintAux`, `gosymReadVarint`, `gosymMagicVersion`.

Key modeled surface: Byte readers (`gosymGetNat`, `gosymU8`, `gosymU32`, `gosymU64`, `gosymWord`), C-string reader (`gosymCString`), generic-instantiation name rewriting (`gosymNameWithoutInst`), substring/index/lastIndex helpers (`gosymSubstring`, `gosymIndexOf`, `gosymLastIndexOf`), symbol name decomposition (`gosymSymBaseName`, `gosymSymPackageName`, `gosymSymReceiverName`), static/sym constructors (`gosymSymStatic`, `gosymSymOf`), line/table lookups (`gosymTablePcToFunc`, `gosymTableLookupFunc`, `gosymTableSymByAddr`, `gosymTableLookupSym`), varint reader (`gosymReadVarint`), and magic version decoder (`gosymMagicVersion`).

Key laws: Byte reads bounds/zero padding, u32/u64 examples and empty zero; C-string stops at zero and no-zero identity; name-without-inst preserves length and bracket/underscore/unbalanced examples; substring full/start-ge/le-start/prefix/length bound; indexOf `!= -1` iff membership in tail; lastIndexOf before zero/examples; symbol-name decomposition examples; static iff >=97; lookup sound/no-match iff and table exactness examples; varint oob/end/examples; magic version precedence examples.

Unmodeled gaps: Full pclntab/line table parsing and file/line lookup, full pcvalue varint delta decode, multi-byte/large varints beyond exercised cases, negative index semantics, invalid-UTF8 byte conversion, method sets/function line tables, errors/close, and table symbol maximum completeness proof (soundness only).

Theorems: `gosymGetNat_oob`, `gosymU8_neg`, `gosymU8_oob`, `gosymU8_lt_256`, `gosymU8_examples`, `gosymU32_empty`, `gosymU32_examples`, `gosymU64_empty`, `gosymU64_examples`, `gosymWord_ptr4`, `gosymWord_ptr8`, `gosymWord_other_ptr`, `gosymCStringFrom_no_zero`, `gosymCString_examples`, `gosymNameWithoutInstGo_length`, `gosymNameWithoutInst_length`, `gosymNameWithoutInst_examples`, `gosymSubstring_full`, `gosymSubstring_start_ge`, `gosymSubstring_le_start`, `gosymSubstring_prefix`, `gosymSubstring_length_le`, `gosymSubstring_examples`, `gosymIndexOfAux_mem`, `gosymIndexOf_ne_neg_one_iff`, `gosymIndexOf_examples`, `gosymLastIndexOf_before_zero`, `gosymLastIndexOf_examples`, `gosymSymBaseName_examples`, `gosymSymPackageName_examples`, `gosymSymReceiverName_examples`, `gosymSymStatic_iff`, `gosymSymStatic_examples`, `gosymSymOf_fields`, `gosymSymOf_static_iff`, `gosymTablePcToFunc_nil`, `gosymTablePcToFunc_head_hit`, `gosymTablePcToFunc_none_iff`, `gosymTablePcToFunc_sound`, `gosymTablePcToFunc_examples`, `gosymTableLookupFunc_none_iff`, `gosymTableLookupFunc_sound`, `gosymTableLookupFunc_examples`, `gosymTableSymByAddr_none_iff`, `gosymTableSymByAddr_examples`, `gosymTableLookupSymAux_props`, `gosymTableLookupSym_sound`, `gosymTableLookupSym_examples`, `gosymReadVarint_oob`, `gosymReadVarint_examples`, `gosymMagicVersion_examples`.

### 26. `gotmpl.x` (namespace `GoTmpl`)

Source: `stdlib/ext/compat-go/gotmpl.x`.

Modeled definitions/functions: `TVal`, `tmplTruth`, `tmplValueString`, `tmplLookupFields`, `tmplValueField`, `tmplHtmlByte`, `tmplEscapeHtml`, `tmplJsByte`, `tmplEscapeJs`, `tmplUrlUnreserved`, `tmplHexUpper`, `tmplUrlByte`, `tmplEscapeUrlQuery`, `tmplHtmlAttrAllowed`, `tmplAttrByte`, `tmplEscapeHtmlAttr`, `tmplIsWordSep`, `tmplFirstWord`, `tmplDropSeps`, `tmplRestAfterWord`, `tmplUnescape`, `tmplUnquote`, `tmplSplitCmdGo`, `tmplSplitCommands`, `tmplSplitArgsGo`, `tmplSplitArgs`, `tmplParseIntDigits`, `tmplParseInt`.

Key modeled surface: Template value truth/string/field lookup (`tmplTruth`, `tmplValueString`, `tmplLookupFields`, `tmplValueField`), escape helpers (`tmplHtmlByte`, `tmplEscapeHtml`, `tmplJsByte`, `tmplEscapeJs`, `tmplUrlByte`, `tmplEscapeUrlQuery`, `tmplAttrByte`, `tmplEscapeHtmlAttr`), word helpers (`tmplIsWordSep`, `tmplFirstWord`, `tmplDropSeps`, `tmplRestAfterWord`), string unescaping/unquoting (`tmplUnescape`, `tmplUnquote`), command/argument splitting (`tmplSplitCommands`, `tmplSplitArgs`), and integer parsing (`tmplParseInt`).

Key laws: Truthiness for none/bool/int/string/list/fields; value string cases; field lookup head/miss/nonfields/field selection skip; escaping concatenation and lengths/examples; URL unreserved/plain/length <=; attr plain/examples; word/rest boundary examples and structural lemmas; unescape identity without backslash and examples; unquote short/backtick/quoted and unquoted identity (`tmplUnquote_unquoted_identity`, updated examples); command/arg split examples and empty; parse int sign/digits/nondigit/minus semantics.

Unmodeled gaps: Full template parser/executor/AST, loops/conditionals/with/templates/function calls, floating value formatting (returns placeholder bytes), parse_float/exponents and full Go template lexer; unquote accepts any double-quoted first character and leaves unquoted input unchanged (fixed source behavior).

Theorems: `tmplTruth_none`, `tmplTruth_bool`, `tmplTruth_int_iff`, `tmplTruth_str_iff`, `tmplTruth_list_iff`, `tmplTruth_fields_iff`, `tmplValueString_str`, `tmplValueString_int`, `tmplValueString_bool_true`, `tmplValueString_bool_false`, `tmplValueString_none`, `tmplValueString_list`, `tmplValueField_head`, `tmplValueField_miss_empty`, `tmplValueField_nonfields`, `tmplValueField_skip`, `tmplEscapeHtml_concat`, `tmplHtmlByte_length_ge`, `tmplEscapeHtml_length_ge`, `tmplEscapeHtml_examples`, `tmplEscapeJs_concat`, `tmplEscapeJs_examples`, `tmplUrlByte_unreserved`, `tmplEscapeUrlQuery_plain`, `tmplUrlByte_length_le`, `tmplEscapeUrlQuery_length_le`, `tmplEscapeUrlQuery_examples`, `tmplEscapeHtmlAttr_plain`, `tmplEscapeHtmlAttr_examples`, `tmplFirstWord_nil`, `tmplFirstWord_head_sep`, `tmplFirstWord_all_nonsep`, `tmplDropSeps_head_nonsep`, `tmplRestAfterWord_head_nonsep`, `tmplFirstWord_examples`, `tmplRestAfterWord_examples`, `tmplUnescape_id_of_no_backslash`, `tmplUnquote_short`, `tmplUnquote_backtick`, `tmplUnquote_quoted_plain`, `tmplUnescape_examples`, `tmplUnquote_examples`, `tmplUnquote_unquoted_identity`, `tmplSplitCommands_examples`, `tmplSplitCommands_empty`, `tmplSplitArgs_empty`, `tmplSplitArgs_spaces`, `tmplSplitArgs_examples`, `tmplParseInt_empty`, `tmplParseInt_123`, `tmplParseInt_neg45`, `tmplParseInt_ignores_nondigits`, `tmplParseInt_double_minus`.

### 27. `gotoken.x` (namespace `GoToken`)

Source: `stdlib/ext/compat-go/gotoken.x`.

Modeled definitions/functions: `tokenIsLiteral`, `tokenIsOperator`, `tokenIsKeyword`, `tokenPrecedence`, `fixOffset`, `linesValidAux`, `linesValid`, `setLines`, `linesLastOk`, `addLine`, `addFileBase`.

Key modeled surface: Token kind predicates (`tokenIsLiteral`, `tokenIsOperator`, `tokenIsKeyword`), precedence table (`tokenPrecedence`), position fix/roundtrip (`fixOffset`, `fileOffset`), line table validation (`setLines`, `linesValid`, `addLine`, `filesetAdd`).

Key laws: Predicate iff and mutual disjointness; precedence groups, bounds and other fallback; fixOffset negative/over/in-bounds/bounds/idempotence; file offset roundtrip; line validity bounds; addLine length/offset/no-op and file set advances.

Unmodeled gaps: Full scanner keyword/operator maps beyond the 25 keywords and
complete FileSet/position formatting and error types remain unmodeled. The
deepening pass adds the complete 89-entry token-name table (`tokenNamesL`,
including source slots 51 `{{`, 56 `}}`, empty slots and `~`),
`tokenNameL`/`tokenStringL` lookup with out-of-bounds `none`/fallback examples,
`keywordTable`, `tokenLookupL`, `isKeywordNameL`, and ASCII `isExportedL` laws.

Theorems: `tokenIsLiteral_iff`, `tokenIsOperator_iff`, `tokenIsKeyword_iff`, `literal_operator_keyword_disjoint`, `precedence_lor`, `precedence_land`, `precedence_cmp`, `precedence_add`, `precedence_mul`, `precedence_other`, `precedence_bounds`, `fixOffset_neg`, `fixOffset_over`, `fixOffset_in`, `fixOffset_bounds`, `fixOffset_idempotent`, `fileOffset_roundtrip`, `setLines_ok_iff`, `linesValid_cons_boundary`, `linesValid_first_bound`, `addLine_length`, `addLine_offset_lt`, `addLine_ge_size_noop`, `fileset_add_advances`, `fileset_new_base`, tokenNamesL_length, tokenNameL_oob, tokenNameL_examples, tokenStringL_examples, keywordTable_length, tokenLookupL_examples, tokenLookupL_nonkeyword_examples, isKeywordNameL_examples, isExportedL_nil, isExportedL_cons_iff, isExportedL_examples.

### 28. `gotparse.x` (namespace `GotParse`)

Source: `stdlib/ext/compat-go/gotparse.x`.

Modeled definitions/functions: `gpNodeTypeOf`, `gotparseBoolNodeTrue`, `gotparseDropLeadingDots`, `gotparseChainField`, `gotparseFirstWord`, `gotparseIdentifierIdent`, `gotparseNumberText`, `gotparseNumberIsComplex`, `gotparseFindSubAux`, `gotparseFindSubstring`, `gotparsePipeIsAssign`, `gotparsePipeCmds`, `gotparsePipeDecl`.

Key modeled surface: Node-type mapping (`gpNodeTypeOf`), boolean node helper (`gotparseBoolNodeTrue`), chain field extraction (`gotparseDropLeadingDots`, `gotparseChainField`), identifier/first-word (`gotparseIdentifierIdent`, `gotparseFirstWord`), number text/complex checks (`gotparseNumberText`, `gotparseNumberIsComplex`), substring search (`gotparseFindSubAux`, `gotparseFindSubstring`), and pipe split/assign/declaration helpers (`gotparsePipeIsAssign`, `gotparsePipeCmds`, `gotparsePipeDecl`).

Key laws: Node type mapping examples; chain field empty/dots/no-empty; identifier/first-word text/empty examples; number text/text-pipeline/complex; substring empty/longer search returns -1 and examples; pipe assign declaration precedence, command split/empty, pipe declaration examples.

Unmodeled gaps: Full parser AST node construction/positions/type/constant parsing, Go expression syntax, and full substring search complexity; only deterministic helper models.

Theorems: `gpNodeTypeOf_examples`, `gotparseBoolNodeTrue_examples`, `gotparseChainField_empty`, `gotparseChainField_dots`, `gotparseChainField_examples`, `gotparseChainField_no_empty`, `gotparseIdentifierIdent_text`, `gotparseIdentifierIdent_empty`, `gotparseFirstWord_examples`, `gotparseNumberText_text`, `gotparseNumberText_pipeline`, `gotparseNumberIsComplex_examples`, `gotparseFindSubstring_empty`, `gotparseFindSubstring_longer`, `gotparseFindSubstring_examples`, `gotparsePipeIsAssign_examples`, `gotparsePipeIsAssign_decl_wins`, `gotparsePipeCmds_nil`, `gotparsePipeCmds_examples`, `gotparsePipeDecl_empty`, `gotparsePipeDecl_examples`.

### 29. `gotypes.x` (namespace `GoTypes`)

Source: `stdlib/ext/compat-go/gotypes.x`.

Modeled definitions/functions: `gotypesIsBoolean`, `gotypesIsInteger`, `gotypesIsUnsigned`, `gotypesIsFloat`, `gotypesIsComplex`, `gotypesIsString`, `gotypesIsUntyped`, `gotypesIsOrdered`, `gotypesIsNumeric`, `gotypesIsConstType`, `gotypesBasicNames`, `gotypesBasicInfos`, `gotypesBasicName`, `gotypesBasicInfo`, `Ty`, `gotypesBasicTy`, `GoTypesField`, `gtFieldName`, `gtFieldTag`, `gtFieldEmbedded`, `gtFieldTy`, `gotypesUnderlying`, `gotypesUnalias`, `gotypesJoinTypes`, `gotypesFieldText`, `gotypesStructText`, `gotypesInterfaceText`, `gotypesUnionText`, `gotypesTupleVars`, `gotypesSignatureText`, `gotypesTypeStringGo`, `gotypesTypeString`, `gotypesListTyEqualWith`, `gotypesFieldsEqualWith`, `gotypesMethodsEqualWith`, `gotypesTermsEqualWith`, `gotypesIdenticalGo`, `gotypesIdentical`, `gotypesFieldsComparableWith`, `gotypesComparableGo`, `gotypesComparable`, `gotypesUntypedAssign`, `gotypesIsNamedNode`, `gotypesAssignableFallback`, `gotypesAssignableTo`, `gotypesConvertibleTo`, `gotypesMethodLookup`, `gotypesMethodSatisfies`, `gotypesMethodsAll`, `gotypesImplementsMethods`, `Sizes`, `gotypesSizesFor`, `gotypesAlignUp`, `gotypesBasicAlign`, `gotypesAlignFieldsWith`, `gotypesAlignofGo`, `gotypesClampAlign`, `gotypesAlignof`, `gotypesFieldAlign`, `gotypesStructLayout`, `gotypesSizeofGo`, `gotypesSizeof`, `gotypesOffsetsofAux`, `gotypesOffsetsof`, `gotypesId`, `gotypesDefaultSizes`, `gotypesSizesWordSize`, `gotypesSizesMaxAlign`, `gotypesIsInterfaceTy`, `gotypesTermIdenticalAny`, `gotypesSatisfies`, `gotypesAssertableTo`

Key modeled surface: Basic info constants and name/info tables (`gotypesBasicName`, `gotypesBasicInfo`), underlying/unalias (`gotypesUnderlying`, `gotypesUnalias`), type string (`gotypesTypeString`), identity (`gotypesIdentical`), comparability (`gotypesComparable`), assignment (`gotypesAssignableTo` incl. untyped rules), conversion (`gotypesConvertibleTo`), method lookup/implements model (`gotypesMethodLookup`, `gotypesImplementsMethods`), sizes/sizeof/alignof/offsets (`gotypesSizesFor`, `gotypesSizeof`, `gotypesAlignof`, `gotypesOffsetsof`), and id concatenation (`gotypesId`).

Key laws: Info flag constants/sum; basic tables length 26 and examples; underlying law for basic/alias/typeparam/named (named not recursive), unalias idempotence; type-string array lengths (`gotypesTypeString_array_lengths`) and compound/signature/interface examples; identity basic/named/typeparam always false; comparable examples; untyped nil assignable to all, identical implies assignable, untyped/comparison/channel/named examples; assignable implies convertible and conversion examples; method lookup none iff and empty implements; size examples by kind/word/array/struct/named/alias, including padded struct offsets and tail alignment (`gotypesAlignUp_ge`, `gotypesAlignUp_examples`, `gotypesSizeof_array_struct_examples`: `(int32,int16)` size 8, `(int8,int32,int8)` size 12); `align_up` zero/align<=1/aligned/idempotent/`< offset+align` laws (`gotypesAlignUp_*`), offsetsof cons/head-alignment and struct sizeof aligned law (`gotypesOffsetsofAux_cons`, `gotypesOffsetsofAux_head_aligned`, `gotypesSizeof_struct_aligned`); default `Sizes` fields, `sizes_for` default for non-386/arm and word/maxAlign accessors (`gotypes_default_sizes_*`, `gotypes_sizes_accessors`); alignof bounds [1,maxAlign] and examples using basic/array/struct alignment (`gotypesAlignof_examples`); offsets length and aligned examples (`gotypesOffsetsof_examples`: `[0,4,8]` for u8/int32/u8 and int8/int32/int8); `gotypesIsInterfaceTy` underlying-interface iff, `gotypesTermIdenticalAny` membership iff, `gotypesSatisfies` interface delegation/union membership/non-interface false, and `gotypesAssertableTo` iff target is interface; id path cases.

Unmodeled gaps: Full types.Scope/Package/Info/checker/method-set/selection/
generics/instantiation/relative supports, object constructors and strings, and
full type writer; `sizeof`/`offsetsof` model per-type alignment padding and tail
rounding for the supported size/alignment rules (unknown named/compound kinds
remain conservatively sized by word alignment), while `alignof` uses per-type
alignment clamped to maxAlign. `gotypesSatisfies` is a reduced pure model
(interface constraints delegate to `gotypesImplementsMethods`, union constraints
test `gotypesTermIdenticalAny`, other constraints are false);
`gotypesAssertableTo` only checks whether the target is an interface; full
method-set/relative/generic satisfiability remains out of scope. The deepening
pass extends the wave-3 alignment model with padding characterizations
(`gotypesAlignUp_eq_self_iff`, `gotypesAlignUp_multiple`,
`gotypesAlignUp_padding_pos`, `gotypesAlignUp_padding_lt`,
`gotypesAlignUp_eq_add_padding`, `gotypesAlignUp_add_padding_ge`).

Theorems: `gotypesInfoConstants`, `gotypesBasicTables`, `gotypesBasic_examples`, `gotypesUnderlying_basic`, `gotypesUnderlying_named`, `gotypesUnderlying_alias`, `gotypesUnderlying_typeParam`, `gotypesUnderlying_alias_chain`, `gotypesUnderlying_named_not_recursive`, `gotypesUnalias_alias_chain`, `gotypesUnalias_named`, `gotypesUnalias_idempotent`, `gotypesTypeString_basic_examples`, `gotypesTypeString_array_lengths`, `gotypesTypeString_compound_examples`, `gotypesTypeString_struct_examples`, `gotypesTypeString_tuple_signature_examples`, `gotypesIdentical_basic`, `gotypesIdentical_named`, `gotypesIdentical_typeParam_false`, `gotypesIdentical_examples`, `gotypesComparable_basic_examples`, `gotypesComparable_compound_examples`, `gotypesAssignableTo_nil`, `gotypesAssignableTo_identical`, `gotypesAssignableTo_examples`, `gotypesConvertibleTo_of_assignable`, `gotypesConvertibleTo_examples`, `gotypesMethodLookup_nil`, `gotypesMethodLookup_cons_same`, `gotypesMethodLookup_none_iff`, `gotypesImplementsMethods_empty`, `gotypesImplementsMethods_noninterface`, `gotypesImplementsMethods_examples`, `gotypesSizesFor_examples`, `gotypesAlignUp_ge`, `gotypesAlignUp_examples`, `gotypesSizeof_basic_examples`, `gotypesSizeof_word_examples`, `gotypesSizeof_array_struct_examples`, `gotypesSizeof_array_formula`, `gotypesAlignof_bounds`, `gotypesAlignof_examples`, `gotypesOffsetsofAux_length`, `gotypesOffsetsof_struct_length`, `gotypesOffsetsof_examples`, `gotypesId_empty_path`, `gotypesId_nonempty_path`, `gotypesId_examples`, `gotypesAlignUp_of_align_le_one`, `gotypesAlignUp_zero`, `gotypesAlignUp_aligned`, `gotypesAlignUp_idempotent`, `gotypesAlignUp_lt_add`, `gotypesOffsetsofAux_cons`, `gotypesOffsetsofAux_head_aligned`, `gotypesSizeof_struct_aligned`, `gotypes_default_sizes_fields`, `gotypes_default_sizes_eq_sizes_for`, `gotypes_sizes_accessors`, `gotypes_default_sizes_accessors`, `gotypes_is_interface_ty_iff`, `gotypesTermIdenticalAny_iff`, `gotypesSatisfies_union_iff`, `gotypesSatisfies_non_interface_union`, `gotypesAssertableTo_eq_is_interface`, `gotypesSatisfies_examples`, gotypesAlignUp_eq_self_iff, gotypesAlignUp_multiple, gotypesAlignUp_padding_pos, gotypesAlignUp_padding_lt, gotypesAlignUp_eq_add_padding, gotypesAlignUp_add_padding_ge

### 30. `gounique.x` (namespace `GoUnique`)

Source: `stdlib/ext/compat-go/gounique.x`.

Modeled definitions/functions: `UniqueVar`, `uniqueKey`, `uniqueMakeWith`.

Key modeled surface: Unique key encoding (`uniqueKey`) and unique-map make/lookup/insert model (`uniqueMakeWith`).

Key laws: Key namespace/head cases and string injectivity/cross-kind distinctness; miss insertion, hit returns existing without changing map, miss preserves entries.

Unmodeled gaps: Global concurrent unique table, handle allocation/hash/oracle, and actual runtime unique package behavior.

Theorems: `uniqueKey_other`, `uniqueKey_str_head`, `uniqueKey_int_head`, `uniqueKey_bool_head`, `uniqueKey_str_injective`, `uniqueKey_str_ne_int`, `uniqueKey_other_none_iff`, `uniqueMakeWith_other`, `uniqueMakeWith_hit`, `uniqueMakeWith_miss`, `uniqueMakeWith_miss_preserves`.

### 31. `goversion.x` (namespace `GoVersion`)

Source: `stdlib/ext/compat-go/goversion.x`.

Modeled definitions/functions: `isDigit`, `takeDigits`, `cutDigits`, `cutIntList`, `lexCmpDigits`, `decimalCmp`, `kindRank`, `strip`, `VParts`, `emptyVParts`, `parseKindAux`, `parseBody`, `compareVersions`.

Key modeled surface: Digit slicing/parsing (`takeDigits`, `cutDigits`, `cutIntList`), lexicographic digit compare (`lexCmpDigits`), decimal compare (`decimalCmp`), release kind ranks (`kindRank`), `-go` stripping (`strip`), body parser (`parseBody`) and version comparator (`compareVersions`).

Key laws: Digit extraction membership/length/take; cut failures for non-digits/leading zero/empty and successes; lex compare antisym/eq iff; decimal compare self/antisym/eq iff/examples; kind ranks with release last (`kindRank_examples`, `kindRank_ordering`: alpha < beta < rc < release 4); strip and parse examples; compare self/invalid/version examples including release greater than prerelease (`compareVersions_examples`).

Unmodeled gaps: Full Go version semantics and all prerelease parsing/comparison edge cases; unknown prerelease kinds still rank 0 and patch comparison precedes kind comparison (source behavior).

Theorems: `takeDigits_mem`, `takeDigits_eq_take_length`, `takeDigits_length_le`, `cutDigits_none_iff`, `cutIntList_none_iff`, `cutIntList_some_facts`, `takeDigits_all_digits_from_cut`, `cutIntList_zero`, `cutIntList_leading_zero_rejected`, `cutIntList_digits_accepted`, `cutIntList_empty`, `cutIntList_non_digit`, `lexCmpDigits_antisym`, `lexCmpDigits_eq_zero_iff`, `decimalCmp_self`, `decimalCmp_antisym`, `decimalCmp_eq_zero_iff`, `decimalCmp_examples`, `kindRank_examples`, `kindRank_ordering`, `strip_examples`, `strip_non_go`, `parseBody_examples`, `compareVersions_self`, `compareVersions_invalid_empty_left`, `compareVersions_examples`.

### 32. `goweak.x` (namespace `GoWeak`)

Source: `stdlib/ext/compat-go/goweak.x`.

Modeled definitions/functions: `WeakPointerModel`, `weakMake`, `weakPointerValue`, `weakPointerClear`.

Key modeled surface: Weak pointer constructors (`weakMake`, `weakPointerValue`, `weakPointerClear`).

Key laws: Make present/value; pointer value make/clear/none/some/iff; clear idempotence and present false/value retention behavior.

Unmodeled gaps: Real GC/weak-reference collection semantics, runtime finalizers, and concurrency; model is deterministic placeholder semantics.

Theorems: `weakMake_present`, `weakMake_value`, `weakPointerValue_make`, `weakPointerValue_clear`, `weakPointerValue_none_iff`, `weakPointerValue_some_iff`, `weakPointerClear_idempotent`, `weakPointerClear_present_false`, `weakPointerClear_value`.

## Deepening follow-up (2026-12-21)

This follow-up modified only `formal/XDesign/StdlibCompatGo2.lean` and this
ledger among the Go2 deliverables (no `stdlib/`, test, other formal file,
`formal/XDesign.lean`, compiler, or git history changes). The file grew from
843 to **888 theorems** (+45) and from 496 to **525 declarations** (485 `def`,
17 `inductive`, 19 `structure`, 4 `abbrev`); the required `lake env lean
XDesign/StdlibCompatGo2.lean` check exits 0 with no
`sorry`/`admit`/`native_decide`/custom axioms.

Added coverage:

- `GoToken` (+11, 25 -> 36): complete 89-entry `tokenNamesL` table (including
  source slots 51 `{{`, 56 `}}`, empty slots and `~`), `tokenNameL`/`tokenStringL`
  lookup with out-of-bounds `none`/fallback examples, 25-entry `keywordTable`,
  `tokenLookupL`/`isKeywordNameL` and ASCII `isExportedL` with nil/cons/examples.
- `GoAst` (+15, 39 -> 54): directive blank scanning (`isDirectiveBlank`,
  `dropDirectiveBlanks`: nil/head/idempotence/append/all-blank laws) and
  `goast_directive_parse_args` model (`QuotedScanResult`, `scanQuotedArg`,
  `scanBareArg`, `directiveArgsAux`, `directiveParseArgsL`) covering double-quote
  escapes, raw backticks, unclosed quotes, trailing backslashes and examples.
- `GoTypes` (+6, 67 -> 73): complete `gotypes_align_up` padding laws
  (`gotypesAlignUp_eq_self_iff`, `gotypesAlignUp_multiple`,
  `gotypesAlignUp_padding_pos`, `gotypesAlignUp_padding_lt`,
  `gotypesAlignUp_eq_add_padding`, `gotypesAlignUp_add_padding_ge`), matching the
  wave-3 alignment fix.
- `GoReflect` (+13, 71 -> 84): struct-tag lookup/get model (`tagIsBlank`,
  `tagDropBlanks`, `tagScalarValid`, hex/octal/unicode scalar escape scanner
  `parseTagQuotedAux`/`parseTagQuoted`, name/entry scanner `scanTagName`/
  `parseTagEntries`, `goreflectStructTagLookup`/`goreflectStructTagGet`) with
  malformed-tag rejection, unicode scalar validation and examples.

Updated module gaps: full AST/printer positions and comment maps (`GoAst`),
general scanner/operator maps and complete FileSet/position formatting
(`GoToken`), full ReflectValue/field/method and generic type reflection beyond
tags (`GoReflect`), and full types Scope/Package/checker/generics/type writer
(`GoTypes`).

## Assumptions and general gaps

- Strings/bytes are modeled as `List Nat` of code points/bytes; UTF-8 validity and
  non-ASCII Unicode character classes are abstracted (ASCII byte predicates are used
  where source helpers test ASCII ranges).
- Fueled recursive models use a fixed fuel (32) for top-level examples and prove
  contracts through fuel-explicit lemmas/examples; this covers all finite widths
  exercised in the source's typical trees (array/struct nesting depth well below 32).
- Mutable source records/maps are modeled functionally (state/data in, value out),
  preserving observable lookup/update laws but not aliasing or mutation order.
- `Float` arithmetic in rand/reflect/quick modules is abstracted to bounded integer
  or scaled threshold models; exact IEEE-754 bit-level operations are not proved.
- Full AST/parser/type-checker/template/runtime layers are explicitly out of scope
  for this pure-helper pass; each module section records its own gaps.

## Verification and hygiene

- Lean check command: exit 0, no errors, no `sorry`/`admit`/`native_decide`;
  updated Lean file has 1,034 theorems.
- Regression tests run with `compiler/_build/default/bin/x.exe run
  test/stdlib/<test>.x`: `compat_go_fixes_test.x`, `residual_fixes_test.x`, `goast_test.x`,
  `goversion_test.x`, `goregexp_test.x`, `goreflect_test.x`,
  `goreflect_extra_test.x`, `gotypes_test.x`, `gotmpl_test.x`,
  `goscanner_test.x`, `go_misc_api_test.x`, and `go_rand_test.x` all passed.
- Follow-up changed ten `stdlib/ext/compat-go/*.x` files (with the residual pass
  further updating `gotypes.x` alignment padding and the wave-3 formal pass
  extending the `GoTypes` models/proofs), added
  `test/stdlib/compat_go_fixes_test.x`, `test/stdlib/residual_fixes_test.x`, and
  updated `test/stdlib/goast_test.x` and `test/stdlib/goversion_test.x`;
  compiler runtime and `formal/XDesign.lean` were not edited. No commit was made.
- All temporary probe/chunk/audit files were removed from the workspace outside the
  repository and no scratch files remain in the repository.
- Both deliverable files are UTF-8 without BOM, LF line endings, and end with a
  trailing newline.


## Deepening follow-up (2026-12-23)

This pass modified only `formal/XDesign/StdlibCompatGo2.lean` and this ledger
among the Go2 deliverables (no `stdlib/`, test, other formal file,
`formal/XDesign.lean`, compiler, or git history changes). The file grew from
888 to **1,034 theorems** (+146) at 10,392 lines; declaration categories remain
525 (485 `def`, 17 `inductive`, 19 `structure`, 4 `abbrev`, no new defs).
The required `lake env lean XDesign/StdlibCompatGo2.lean` check exits 0 with no
`sorry`/`admit`/`native_decide`/custom axioms. Existing module counts were not
changed; the additions below are appended after `-- APPEND_HERE` and are grouped
by namespace.

Added coverage:

- `GoToken` (+16, 36 -> 52): `tokenNameL_some_bounds`, `tokenPrecedence_nonneg`,
  `isExportedL_append`, `fixOffset_monotone`, `fixOffset_le_size`,
  `linesValidAux_lt_mem`/`bound`/`pairwise`, `linesValidAux_of_pairwise`,
  `linesValid_iff` (pairwise + bounds characterization of the line table),
  `linesValid_append_gt`, `addLine_length_iff`, `addLine_keeps_valid`,
  `linesValidAux_cons_none`/`_some` unfolding lemmas.
- `GoScanner` (+8, 17 -> 25): digit/hex bound characterizations
  (`isDigit_lt_ten`, `isDigit_ge_48`), `isIdentStart_letter`,
  `isIdentStart_implies_continue`, `scanPlus_nil`, `scanPlus_other`,
  `dedup_nil`, `dedupAux_nil`.
- `GoScan` (+4, 20 -> 24): numeric mode constants, `nextPos_newline_fields`,
  `nextPos_other_fields`, `nextPos_column_le`.
- `GoVersion` (+4, 26 -> 30): `decimalCmp_le_antisym`, `kindRank_nonneg`,
  `kindRank_le_four`, `cutIntList_nonempty`.
- `GoRand` (+7, 20 -> 27): `iota_succ`, `iota_monotone_length`,
  `permModel_some_iff`, `intnModel_none_zero`, `intnModel_some_ne_zero`,
  `readWordDraws_monotone`, `readWordDraws_le_add`.
- `GoRand2` (+13, 28 -> 41): `toU64_nonneg`/`neg`/`bound`, `u64Lt_trans`,
  `u64Lt_trichotomy`, `pcgDecode_none_iff`, `refillCounter_fst_le`,
  `refillCounter_second_iff`, `refillBufLen_ge_twenty_eight`/`_le_thirty_two`,
  `ushrNat_add_one_le`, `pcgEncode_head_prefix`, `appendU64LE_append_lt`.
- `GoQuick` (+4, 16 -> 20): `quickEqual_symm`, `quickMaxCount_ge_one`,
  `intRepr_zero`, `quickEqual_other_iff`.
- `GoEmbed` (+5, 16 -> 21): `startsWithL_append_left`, `impliedDir_mono`,
  `findEntry_none_iff`, `fileRead_chunk_max`, `fileRead_never_backwards`.
- `GoIter` (+3, 7 -> 10): `pullNext_some_mem`, `pullNext_step_remaining`,
  `drainAux_length_le`.
- `GoLog` (+6, 42 -> 48): `quoteChar_plain`, `quoteBody_nil`,
  `quoteBody_cons_plain`, `ensureNewline_length`, `ensureNewline_preserves_prefix`,
  `sprintln_length`.
- `GoParser` (+5, 23 -> 28): `parserAdvance_tokens_preserved`,
  `parserAdvance_failed_preserved`, `parserFail_idempotent`,
  `parserFail_message_after_fail`, `parserTokAt_eof_default`.
- `GoPrinter` (+5, 18 -> 23): `printRepeatList_zero`/`succ`,
  `printRepeatList_length_le_zero`, `printUnit_length`, `printExprList_cons_nil`.
- `GoSlogTest` (+5, 16 -> 21): `slogCheckLoop_nil`,
  `slogCheckLoop_cons_bad_kind`, `slogCheckLoop_cons_text_ok`/`bad`,
  `slogCheckLoop_ok_forall_lines`.
- `GoAst` (+5, 54 -> 59): `goastIsExported_singleton`/`_append`,
  `goastDropBlank_append_blanks`, `goastScopeInsert_length_ge`,
  `dropDirectiveBlanks_length_le`.
- `GoDoc` (+9, 29 -> 38): `godocStringsContains_append`,
  `godocPredeclared_inventory`, `godocPredeclaredTypes_examples`,
  `godocUnquote_double_append`, `godocBaseTypeName_plain_not_star`,
  `godocSynopsisCore_illegal_prefix_returns_nil`, `godocAsciiLowerByte_lower`/`_upper`,
  `godocAsciiLower_append`.
- `GoExpvar` (+5, 25 -> 30): `goexpvarAllValid_append`, `goexpvarQuoteByte_quote`/`_backslash`,
  `goexpvarQuoteByte_control`, `goexpvarStoreAllocId_strict`.
- `GoSym` (+10, 51 -> 61): `gosymCStringFrom_nil`/`_prefix`,
  `gosymIndexOfAux_cons_eq`, `gosymU8_cons`, `gosymMagicVersion_symm`,
  `gosymU8_mod_bound`, `gosymWord_ne4`, `gosymGetNat_zero_cons`/`nil_zero`,
  `gosymSubstring_full_start0`.
- `GoTmpl` (+14, 53 -> 67): `tmplFirstWord_append`, `tmplUnescape_append_no_backslash`,
  `tmplUnquote_nil`, `tmplTruth_listV_nil`/`fieldsV_nil`/`none_not`,
  `tmplHtmlByte_plain`, `tmplUnescape_nil_eq`/`unknown_escape`/`newline_char_eq`,
  `tmplSplitCommands_nil_eq`, `tmplSplitArgs_nil_eq`, `tmplParseInt_plus_sign`/`lone_minus`.
- `GoTypes` (+7, 73 -> 80): `gotypesBasicInfo_zero_for_unknown`,
  `gotypesClampAlign_le_max`/`ge_one`, `gotypesDefaultSizes_maxAlign`,
  `gotypesSizesFor_386_fields`, `gotypesId_nil_name`,
  `gotypesIdentical_basic_eq`.
- `GoReflect` (+11, 84 -> 95): `goreflectKindIsInteger_ge_two`/`le_twelve`,
  `goreflectKindIsFloat_disjunction`, `goreflectFieldAlign_zero_eq_one`,
  `goreflectAlignUp_zero_left`, `goreflectStructOf_fields_length_eq`,
  `goreflectPointerTo_kind`/`SliceOf_kind`/`ArrayOf_kind`/`MapOf_kind`/`ChanOf_kind`.
- `GoToken` extra keyword/name helpers: folding into the 16 above.

Remaining gaps after this pass: full AST/printer/comment-map construction and
position logic (`GoAst`), complete Go scanner state machines for operators,
numbers, strings and line tables (`GoScanner`/`GoScan`), full version grammar
pre-release edge cases (`GoVersion`), PRNG algorithms and distributions
(`GoRand`/`GoRand2`), full quick/shrinking and reflection values (`GoQuick`,
`GoReflect`), full types checker/scope/method sets (`GoTypes`), full template
engine execution/formatting (`GoTmpl`), and full sym pclntab/pcvalue decoding
(`GoSym`). All new proofs are ordinary kernel proofs (`simp`/`omega`/`decide`/
structural induction); no `sorry`/`admit`/`native_decide`/custom axioms were
introduced.
