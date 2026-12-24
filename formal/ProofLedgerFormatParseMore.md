# Proof Ledger: StdlibFormatParseMore

**File:** `formal/XDesign/StdlibFormatParseMore.lean`
**Namespace:** `XDesign.Stdlib.FormatParseMore`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibFormatParseMore.lean
```
**Check result:** exit 0, no errors and no linter warnings (clean compile). The file imports only existing XDesign modules: `XDesign.StdlibFormats`, `XDesign.StdlibErrors`, `XDesign.StdlibFloattext`, `XDesign.StdlibStrings`.
**Checks:** 50 `theorem` declarations (`grep -cE '^\s*theorem '`); no `sorry`, `admit`, custom `axiom`, `native_decide`, `List.set`, or `split_ifs`. `#print axioms` on representative theorems (`formatInteger_digitOf_range`, `parseIntegerRes_ok_iff`, `parseIntegerModel_examples`, `parseBooleanResult_roundtrip`, `parseFloatModel_grammar_valid`, `floatSyntax_eq_floatLiteralOk`) reports only subsets of `[propext, Classical.choice, Quot.sound]`. A full audit of all 50 theorems yields: 9 with no axioms, 2 with `[propext]`, 5 with `[propext, Classical.choice]`, and 34 with `[propext, Classical.choice, Quot.sound]`.

## Source under proof

`stdlib/core/text/format.x` (module `format`, 64 lines) — locale-independent numeric
formatting; only `_runtime_fail` is needed from the runtime:

- `format_integer` (`format.x:8-38`): base guard `base < 2 or base > 36`
  (`:9-11`), zero case (`:12-14`), lowercase alphabet
  `"0123456789abcdefghijklmnopqrstuvwxyz"` (`:15`), sign/negated-magnitude loop
  (`:16-27`), builder output (`:28-37`).
- `format_fixed<T>` / `format_scientific<T>` (`:40-45`, `:47-52`):
  digit-count guard `digits < 0 or digits > 1000` (`:41-43`, `:48-50`) then
  delegation to `floattext.fixed` / `floattext.scientific`.
- `format_padded_integer` (`:54-56`): `strings_pad_left(format_integer(value, base), width, pad)`
  with defaults `pad = "0"`, `base = 10`.
- `format_boolean` (`:58-64`): `"true"` / `"false"`.

`stdlib/core/lang/parse.x` (module `parse`, 118 lines) — strict, `Result`-returning
text parsing:

- `parse_integer` (`parse.x:10-86`): base guard `base != 0 and (base < 2 or base > 36)`
  (`:11-13`), optional `strings_trim` when `allow_whitespace` (`:14-17`), empty
  input error `invalid_input` (`:18-21`), optional `'+'`/`'-'` sign (`:22-30`),
  `base == 0` prefixes `0x`/`0o`/`0b` (case-insensitive, `:31-49`), no-digits
  error (`:50-52`), digit loop (`:53-75`) with digit decoding (`:55-65`),
  invalid-digit `invalid_input` (`:66-68`), overflow guard
  `acc < (INTEGER_MIN + digit) / radix` -> `out_of_range` (`:69-71`), sign
  return and positive `INTEGER_MIN` rejection (`:76-85`).
- `parse_float` (`:88-101`): optional trim (`:89-92`), `floattext.parse(source)`
  status/value (`:93`), status `0` -> `ok` (`:94-96`), status `2` ->
  `out_of_range` (`:97-99`), all other statuses -> `invalid_input` (`:100`).
- `parse_boolean` (`:103-111`): only `"true"`/`"false"`; else `invalid_input`.
- `parse_character` (`:113-118`): exactly one character, else `invalid_input`.

Related models used, not re-proved here:

- `strings_pad_left` (`stdlib/core/text/strings.x:169-195`, width/pad guards at
  `:170-176`, cyclic pad loop at `:177-194`) is modelled on `List Char` by
  `XDesign.Stdlib.Formats.padLeft`; `strings_trim` (`strings.x:241-274`) uses
  the scalar whitespace set `strings_is_space` (`strings.x:28-43`), which is
  `XDesign.Stdlib.Strings.isSpace`.
- `floattext.parse` (`stdlib/core/text/floattext.x:394+`, status `0/1/2`) and
  its strict decimal grammar classifier `XDesign.Stdlib.Floattext.floatLiteralOk`
  (`StdlibFloattext.lean:226-262`) are used for the parse-float grammar bridge.
- `errors.new` / `ErrorKind` / `kindCode` (`stdlib/core/lang/errors.x`) are
  modelled in `XDesign.StdlibErrors`.

## Model conventions and assumptions

- X strings are sequences of Unicode scalars; the module works on `List Char`
  as in `StdlibFormats`. `formatInteger`, `parsePrefix`, `parseDigits`,
  `parseIntegerCore`, `parseBooleanModel`, `parseCharacterModel`, `padLeft`,
  `digitOf`, `alphaChar`, `natDigits`, `IMIN`, `IMAX`, `M63`, and
  `parseFloatDispatch` are reused from `XDesign.Stdlib.Formats` instead of
  being redefined.
- `_runtime_fail` branches are totalized as explicit outcome constructors:
  `FormatOutcome.runtimeFail` / `IntParseResult.runtimeFail` carry the source's
  exact message string (or a guard predicate records the same condition).
  Process abort and exit codes are not modelled.
- `formatIntegerChecked` / `formatPaddedChecked` / `formatDigitsChecked` mirror
  the source's base and digit-count guards and argument order: the
  `format_integer` base guard is checked before `strings_pad_left`'s width and
  empty-pad guards. `format_fixed` / `format_scientific` are modelled up to the
  digit guard and delegation to an abstract renderer (`Int → List Char`).
- `IntParseResult` carries `ok value`, `error (errors_new ...)` (a real
  `XDesign.Stdlib.Errors.Error`), or `runtimeFail`. `IntParseErr` enumerates
  the four source error causes in order (`emptyInput`, `noDigits`,
  `invalidDigit`, `outOfRange`), with exact `ErrorKind` and message mappings.
  The source's `digits == 0` after-loop check is omitted because
  `parsePrefix` guarantees a nonempty digit list whenever it returns `some`;
  this is documented as a model abstraction, not proved separately.
- `trimChar` applies `XDesign.Stdlib.Strings.trim` with
  `XDesign.Stdlib.Strings.isSpace` to `cs.map Char.toNat`, then maps
  `Char.ofNat` back (using `Char.ofNat_toNat`). `strings_trim` itself is
  `trim_end(trim_start(text))` and is modelled by the existing `trim` model.
- `parse_float` parameterises the `floattext.parse(source)` call as an
  abstract scanner `parseFn : List Char → Int × Float`; `parseFloatStatusRes`
  maps the status/value pair to `Result Float Error`. The scanner's numeric
  rounding and range decision are not re-proved here.
- `formatInteger` in `StdlibFormats` requires only `hb : 2 ≤ b`; the upper
  bound `b ≤ 36` and invalid-base rejection are enforced in
  `formatBaseOk` / `formatIntegerChecked`, matching `format.x:9-11`.

## Theorem list (50)

**`format_integer` output laws and base guard (12):**
`formatBaseOk_iff`, `natDigits_ne_nil_of_pos`, `natDigits_head_ne_zero`,
`formatInteger_eq_of_ne_zero`, `formatInteger_length_eq`,
`formatInteger_chars_mem_alphabet`, `formatInteger_digitOf_range`,
`formatInteger_head_minus_iff`, `formatInteger_head_ne_zero`,
`formatInteger_neg_eq`, `formatIntegerChecked_runtimeFail_iff`,
`formatIntegerChecked_valid`.

**Padding, `format_padded_integer`, fixed/scientific guards (12):**
`padLeft_eq_of_le`, `padLeft_prefix`, `padLeft_single_char`, `padLeft_idem`,
`formatPaddedInteger_eq_of_le`, `formatPaddedInteger_prefix`,
`formatPaddedInteger_examples`, `formatPaddedChecked_failures`,
`formatPaddedChecked_valid`, `formatDigitsOk_iff`,
`formatDigitsChecked_iff`, `formatFixedScientific_examples`.

**`parse_integer` result/error-kind refinement (12):**
`parseDigitsRes_ok_iff`, `parseDigitsRes_error_iff`,
`parseDigitsRes_ok_digits_valid`, `parseDigitsRes_head_errors`,
`parseIntegerRes_not_runtimeFail_of_valid`, `parseIntegerRes_ok_iff`,
`parseIntegerRes_runtimeFail_iff`, `parseIntegerRes_error_iff`,
`parseIntegerRes_empty_sign`, `parseIntegerRes_examples`,
`intParseErr_kindCode`, `intParseErr_message`.

**`allow_whitespace` / `strings_trim` model (5):**
`trimChar_nil`, `trimChar_length_le`, `trimChar_idem`,
`parseIntegerModel_idem`, `parseIntegerModel_examples`.

**`parse_boolean` result model (3):**
`parseBooleanResult_ok_iff`, `parseBooleanResult_error_iff`,
`parseBooleanResult_roundtrip`.

**`parse_character` result model (1):**
`parseCharacterResult_spec`.

**`parse_float` result model and floattext grammar bridge (5):**
`parseFloatStatus_contract`, `parseFloatModel_grammar_reject`,
`parseFloatModel_grammar_valid`, `parseFloatModel_examples`,
`floatSyntax_eq_floatLiteralOk`.

## Key laws

- **`format_integer` output alphabet and digits:** every emitted character is
  `'-'` or in the lowercase 36-character `alphabet`
  (`formatInteger_chars_mem_alphabet`); for bases `2..36`, every non-sign
  output character decodes to a digit in `[0, b)` (`formatInteger_digitOf_range`).
- **`format_integer` shape:** exact length
  `natDigits.length + (if v < 0 then 1 else 0)` for nonzero values
  (`formatInteger_length_eq`); head is `'-'` iff `v < 0`
  (`formatInteger_head_minus_iff`); nonzero values have no leading `'0'`
  (`formatInteger_head_ne_zero`); `formatInteger v = '-' :: formatInteger (-v)`
  for `v < 0` (`formatInteger_neg_eq`); explicit nonzero branch in terms of
  `natDigits` (`formatInteger_eq_of_ne_zero`).
- **`format_integer` base guard:** `formatBaseOk` iff `2 ≤ base ≤ 36`; checked
  model returns `.runtimeFail "format.integer: base must be between 2 and 36"`
  exactly on invalid bases and `.ok (formatInteger ...)` on valid bases
  (`formatIntegerChecked_runtimeFail_iff`, `formatIntegerChecked_valid`).
- **Padding content:** `padLeft` is a no-op when `width ≤ length`; it is always
  `pre ++ text` with `pre.length = width - text.length` for nonempty `pad`
  (`padLeft_prefix`); a single-character pad is `List.replicate`; padding is
  idempotent (`padLeft_idem`). `formatPaddedInteger` keeps `formatInteger` as
  a suffix with the same prefix-length law (`formatPaddedInteger_prefix`).
- **Padding examples / guards:** concrete outputs
  `"00042"`, `"00-42"` (left padding is applied before the `'-'` sign, a
  source-behaviour quirk), `"42"` (no padding), `"000"`, `"000ff"`
  (`formatPaddedInteger_examples`). Checked padding enforces the
  `format.integer` base guard first and then `strings_pad_left`'s
  `"width must not be negative"` and `"pad must not be empty"` failures
  (`formatPaddedChecked_failures`, `formatPaddedChecked_valid`).
- **`format_fixed` / `format_scientific` guard:** digit counts `0..1000` are
  accepted and pass through to the renderer; counts `< 0` or `> 1000` return
  the exact `"format.fixed: digit count must be between 0 and 1000"` /
  `"format.scientific: digit count must be between 0 and 1000"` failure
  (`formatDigitsOk_iff`, `formatDigitsChecked_iff`,
  `formatFixedScientific_examples`).
- **`parse_integer` refined error semantics:** the refined digit loop agrees
  with `parseDigits` on success and on `none`; successful digits are all valid
  digits `< radix`; the source checks digit validity before overflow
  (`parseDigitsRes_ok_iff`, `parseDigitsRes_error_iff`,
  `parseDigitsRes_ok_digits_valid`, `parseDigitsRes_head_errors`). The full
  refined result succeeds with exactly the values of `parseIntegerCore`
  (`parseIntegerRes_ok_iff`), is never `runtimeFail` for valid bases
  (`parseIntegerRes_not_runtimeFail_of_valid`), fails at runtime exactly on
  invalid bases with the exact message (`parseIntegerRes_runtimeFail_iff`), and
  reports an error exactly when the base is valid and `parseIntegerCore = none`
  (`parseIntegerRes_error_iff`). Empty input gives `empty_input`; sign-only
  inputs give `no_digits` (`parseIntegerRes_empty_sign`).
- **Error formatting:** `Invalid_input` code is `3`, `out_of_range` code is
  `5` (`intParseErr_kindCode`); exact messages are
  `"parse.integer: empty input"`, `"parse.integer: no digits"`,
  `"parse.integer: invalid digit"`, `"parse.integer: integer out of range"`
  (`intParseErr_message`). Concrete 21-case outcome table covers signs,
  `-0`, `+0`, base-0 prefixes, whitespace rejection without trimming, invalid
  digits, 64-bit bounds, overflow, invalid bases, uppercase hex
  (`parseIntegerRes_examples`).
- **Whitespace trimming:** `trimChar` maps to the `StdlibStrings.trim` model
  over `isSpace`; nil, length bound, and idempotence hold
  (`trimChar_nil`, `trimChar_length_le`, `trimChar_idem`). The integer model's
  `allow_whitespace` path is idempotent under trimming
  (`parseIntegerModel_idem`) and concrete examples show `" 42 "` accepted only
  with trimming, tab/newline trimming, whitespace-only input -> `empty_input`,
  and interior whitespace rejection (`parseIntegerModel_examples`).
- **Boolean / character result models:** `parse_boolean` succeeds with `b`
  exactly for `format_boolean b` (round-trip in both directions) and rejects
  all other inputs with `invalid_input` and the source message
  (`parseBooleanResult_ok_iff`, `parseBooleanResult_error_iff`,
  `parseBooleanResult_roundtrip`). `parse_character` returns a singleton
  scalar iff `text = [c]`, errors iff `text.length ≠ 1` with the exact
  `invalid_input` error, and agrees with `parseCharacterModel` via
  `result_ok` (`parseCharacterResult_spec`).
- **Float status dispatch / grammar:** status `0` -> `ok`, `2` ->
  `out_of_range` with `"parse.float: number out of range"`, every other status
  -> `invalid_input` with `"parse.float: invalid number"`
  (`parseFloatStatus_contract`). Under a scanner that returns status `1` on
  grammar rejection, a source rejected by `floatLiteralOk` yields the
  `invalid_input` error; under a scanner that returns only `0`/`2` on accepted
  grammar, accepted sources never yield `invalid input`
  (`parseFloatModel_grammar_reject`, `parseFloatModel_grammar_valid`).
  `parseFloatModel_examples` shows `allow_whitespace` trimming selecting the
  scanner source. `floatSyntax_eq_floatLiteralOk` proves extensional equality
  of the former runtime `floatSyntax` grammar (with `dropDigits`/`allDigits`/
  `expTailOk`/`mantExpOk`) and the pure-X `floattext_parse` grammar
  (`takeDigits`/`expTailOkF`/`mantissaOk`/`floatLiteralOk`).

## Gaps / simplifications (honest)

- `_runtime_fail` abort behaviour (process exit, stderr formatting) is
  represented by `.runtimeFail` outcome constructors / guard predicates; no
  process semantics are modelled.
- `format_fixed` and `format_scientific` value formatting itself (the
  `floattext.fixed` / `floattext.scientific` decimal conversion) is abstracted
  as an arbitrary renderer; only the digit-count guard and delegation
  contracts are proved here. `StdlibFloattext` models the digit rounding laws
  and grammar classifier, not the full `floattext_fixed`/`floattext_scientific`
  output pipeline.
- `parse_float` numeric value, IEEE rounding, overflow/underflow boundary, and
  the status code returned by `floattext_parse` for accepted inputs are taken
  from an abstract scanner `parseFn`. The grammar bridge proves
  `floatSyntax = floatLiteralOk`, but does not prove that `floattext_parse`
  returns status `1` exactly on grammar rejection or status `2` exactly on
  range overflow; those are explicit hypotheses of
  `parseFloatModel_grammar_reject` / `parseFloatModel_grammar_valid`.
- In the `parse_integer` refined model, the source's post-loop `digits == 0`
  error branch is omitted because `parsePrefix` returns `some` only with a
  nonempty digit remainder; this nonemptiness is an inspection-level claim,
  not a separate theorem in this file. `_runtime_fail` on invalid base is
  modelled by `IntParseResult.runtimeFail` rather than a panic.
- `parse_character` is modelled by matching `[c]` instead of ``length() == 1``
  then `text[0]`; `parseCharacterResult_spec` proves both the singleton
  acceptance and the `length ≠ 1` error characterisation.
- `parseBooleanResult` and `parseCharacterResult` use `errors_new` with its
  default `code = 0`; the error `code` field is not otherwise analysed beyond
  the `kindCode` values (`3`/`5`) proved for `parse_integer` causes.
- Whitespace trimming is on Unicode scalars through
  `StdlibStrings.isSpace`/`trim`; UTF-8 byte lengths and normalization forms
  are not considered (strings are `List Char` scalars as elsewhere in the
  format/parse models).
- Padding character membership is characterised by prefix/suffix and the
  source's exact cyclic selection in `padLeft`; no separate theorem states
  "every output character comes from `pad` or `text`", although it follows
  from the `padLeft_prefix` / `padLeft_single_char` equations. The
  `"00-42"` zero-padding-before-sign output is proved as an example; the
  corresponding non-acceptance by `parse_integer` of such a padded negative
  string is not separately proved (it is visible from
  `parseIntegerRes_examples` rejecting embedded signs, e.g. `"1 2"`).
- Mutable string-builder / digit-array mutation in `format_integer`,
  allocation failure, and error-message construction via string concatenation
  are not modelled; `formatInteger` and `parseIntegerCore` reuse the
  `StdlibFormats` pure models.
- Cross-check with earlier `StdlibCompatLang.lean` (`parseIntegerModel` with
  an ASCII 4-character trim and custom error enum): this file is independent;
  it uses the full `StdlibStrings.isSpace` set, exact `Errors.Error` payloads,
  and adds format.x guards/padding and the float grammar bridge. No existing
  files or ledgers were modified.
