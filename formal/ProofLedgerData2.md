# X Stdlib Data Proof Ledger (Lean 4.37.1)

Machine-checked Lean 4 models and proofs for a second group of pure
algorithmic modules in X's data standard library, in:

- `formal/XDesign/StdlibData2.lean` (namespace `XDesign.Stdlib.Data2`,
  **463 theorems/lemmas**, 279 definitions, 3 abbreviations, 7 structures)

Target X sources:

- `stdlib/core/data/xml.x`
- `stdlib/core/data/xmltok.x`
- `stdlib/core/data/jsoncore.x`
- `stdlib/core/data/jsontext.x`
- `stdlib/core/data/jsoncompat.x`
- `stdlib/core/data/jsonv2.x`
- `stdlib/core/data/jsonx.x`
- `stdlib/core/data/csvio.x`
- `stdlib/core/data/maphash.x`
- `stdlib/core/data/hash.x` (wrappers/constants; complements `StdlibCrypto.lean`)
- `stdlib/core/data/hashx.x`
- `stdlib/core/data/hash2x.x`

Follow-up source fixes are included in this revision (see the per-module
sections): XML text `]]>` and attribute separation, JSON trailing backslash and
pointer validation, CSV comment/EOF handling, and MapHash seed/state updates.
No Mathlib; no `sorry`, `admit`, custom `axiom`, or `native_decide`. The file
uses only Lean 4 core (`import Init`) and was checked with Lean 4.37.1. No
compiler runtime file, `formal/XDesign.lean`, or build root was edited; no
commit/push was made.

## Build and axiom check

Exact check command (from `formal/`):

```
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake env lean XDesign/StdlibData2.lean
```

Result: **exit code 0, no errors**. Only style warnings are emitted
(deprecation hints for `if_pos`/`if_neg`/`if_true`/`if_false`, and some unused
`simp` arguments). `lake build` was not run. A local
`set_option maxRecDepth 20000 in` is used only on four finite vector theorems
in the hash sections; this is a reduction-depth option, not an axiom or
`native_decide`.

Axiom check: a temporary file outside the repository appended `#print axioms`
for all 463 theorem declarations. Results:

- 37 declarations report no axiom dependencies.
- The remaining 357 depend only on subsets of Lean's standard logical axioms
  `[propext, Classical.choice, Quot.sound]` (175 use all three, 83 use
  `propext`+`Classical.choice`, 37 use `propext`+`Quot.sound`, and 62 use
  `propext` only).
- No theorem depends on `sorryAx`, a custom axiom, or any other nonstandard
  axiom.

> Note: the per-declaration axiom counts in the original audit above were
> measured before the deepening theorems appended in the follow-up section;
> the expanded file contains no `sorry`/`admit`/`native_decide`/custom axiom,
> and all added proofs use only Lean core tactics and standard core axioms. Axiom-free examples include `xmlCodePointIsValid_eq`,
  `xmlIsValidChar_boundaries`, `xmlFoldDigits_decimal_123`,
  `ptrIsValid_not_vacuous`, `csvValidDelim_examples`,
  `csvReaderDelimsValid_examples`, `maphashSetSeed_count`,
  `xmltokEscapeText_cons`, and `hash2xRandomStateNew_seed`.

## Model conventions

- Characters, bytes, and strings are `List Nat` (`abbrev Str`); concrete
  examples use `cs : String → Str` over `String.toList` code points.
- `Result<T, E>` success/error is modeled as `Option` (`some`/`none`) with
  error payloads erased.
- Index/mutable loops are structural recursion, `List.foldl`, or `Nat.rec`
  with explicit state; variable-consumption loops use structural fuel
  `s.length + 1` where needed.
- 32-bit operations mask with `2^32 - 1`; 64-bit signed patterns use unsigned
  residues mod `2^64` (wrapping multiply = multiply then `&&&` mask).
- Byte-range facts (`b < 256`) are explicit theorem premises where needed.
- Mutable records (`MHash`, `MComparer`, `SipHasher`, ...) are pure structures;
  a one-element `[integer]` state array is a single `Nat`.
- `by decide` is used only on finite concrete examples/vectors; general laws
  are proved symbolically.

## 1. XML (`xml.x`) and XML token helpers (`xmltok.x`)

### Modeled functions and source lines (updated after fixes)

- Classes/normalization: `xmlIsSpace` (`xml_is_space`, `xml.x:54-57`),
  `xmlIsValidChar` (`xml_is_valid_character`, `xml.x:59-74`),
  `xmlCodePointIsValid` (`xml_code_point_is_valid`, `xml.x:159-173`),
  `xmlCanon`, `xmlStripBom`, `xmlNormalizeAux`, `xmlNormalize`
  (`xml_normalize_input`, `xml.x:76-98`).
- Prefix matching: `xmlMatchAux`, `xmlMatches` (`xml_matches`,
  `xml.x:100-112`).
- Entities: `xmlSplitEntity`, `xmlHexVal`, `xmlDecVal`, `xmlFoldDigits`,
  `xmlNamedEntity`, `xmlDecodeEntityBody`, `xmlParseReferenceRaw`
  (`xml_parse_reference`, `xml.x:175-244`).
- Attribute values: `xmlAttrNormChar`, `xmlParseAttrAuxGo` (fuel),
  `xmlParseAttrAux`, `xmlParseAttr` (`xml_parse_attribute_value`,
  `xml.x:308-343`; quotes, `<` rejection, entities, newline/tab folding).
- Comments/CDATA/PI: `xmlCommentAux`, `xmlParseComment`
  (`xml.x:246-267`); `xmlCdataAux`, `xmlParseCdata` (`xml.x:269-287`);
  `xmlPIAux`, `xmlSkipPI` (`xml.x:289-306`).
- Names/duplicates: `xmlNameStart` (`xml.x:120-125`), `xmlNameContinue`
  (`xml.x:127-142`), `xmlSpanContinue`, `xmlParseNameWith`
  (`xml_parse_name`, `xml.x:144-157`), `xmlAttrDup`
  (`xml_attribute_duplicate`, `xml.x:345-354`).
- Fixed start-tag/text checks (section 1.7): `xmlSkipSpacesStr`,
  `xmlStartTagSepOk` mirror the `had_space` guard in `xml_parse_element`
  (`xml.x:373-397`); `xmlScanTextAux` mirrors the text loop scanning for
  `<`, `&`, and rejecting literal `]]>` anywhere (`xml.x:497-510`).
- `xmltok`: `xmltokNameString` (`xmltok.x:50-55`), `xmltokNameEqual`
  (`xmltok.x:92-94`), `xmltokAttrValue` (`xmltok.x:96-105`),
  `xmltokEscapeChar`, `xmltokEscapeText` (`xmltok.x:107-128`),
  `xmltokSafeChar`, `xmltokPlainChar`, `xmltokAttrsFromPairs`
  (`xmltok_new_start_element`, `xmltok.x:189-200`).

### Key laws proved

- UTF-8/XML validity and normalization: class iff/boundaries; normalize
  some/none iff, rejects surrogates and values above max, BOM handling and
  two-BOM example; CR removal, idempotence, non-expansion, CRLF/CR text.
- Prefix match iff (`xmlMatchAux_true_iff`, `xmlMatches_true_iff`,
  `xmlMatches_nil_iff`).
- Entity split/fold/decode specifications, valid decoding and rejection
  theorems, decimal/hex/named examples; reference scanner soundness and
  validity.
- Attribute scanner rejection of bad quoting/`<`/unterminated input and
  newline/tab/entity examples; exact comment/CDATA/PI step and concatenation
  specs with examples.
- Name scanner spec/none iff/ASCII examples; duplicate attribute iff.
- Fixed XML checks: `xmlStartTagSepOk` returns false for a glued attribute
  name, true for whitespace/end-tag/self-closing forms, rejects whitespace-only
  EOF, and concrete examples include glued `y="2"/>`; `xmlScanTextAux` rejects
  `abc]]>def` and `]]>`, still splits at `<`/`&`, accepts `]]&gt;` as a
  separator point, and concrete examples cover mid-chunk delimiters.
- `xmltok` names, equality, attribute lookup membership; escape special
  table, output-safe set, length growth, identity on safe/plain text, and
  attribute-list construction membership/nil/example laws.

### Source findings / deviations observed (fixed in this revision)

- **`xml.x:497-510`:** the text branch now checks `xml_matches(..., "]]>")`
  on every scanned character before incrementing, so `abc]]>def` is rejected
  wherever the delimiter occurs; `]]&gt;` remains valid because entity
  boundaries stop the raw chunk scan. Regression tests in `xml_test.x`.
- **`xml.x:373-397`:** the start-tag loop tracks `had_space` from
  `xml_skip_space` and rejects a non-`>`/non-`/` character without preceding
  whitespace (e.g. `<a x="1"y="2"/>`), while accepting spaced attributes,
  whitespace before `>`, and `/>`.
- No remaining concrete XML parser defect from the original report is known;
  the full parser/element state machine remains outside this model's scope.

### Not modeled / gaps

- Stateful document/element parser (`xml_parse_element`, `xml_parse`, tag
  matching/depth/children/end tags, `xml_skip_space` state) is not modeled
  end-to-end; only the repaired text scan and start-tag separation guard are
  modeled by helpers.
- `xml_escape_text`, `xml_escape_attribute`, `xml_write_cdata`,
  `xml_stringify*`, accessors, decoder/unmarshal helpers
  (`xml.x:590-968`) are not modeled here (HTML/serialization covered
  elsewhere).
- `xmltok` copy/record helpers, `xmltok_start_end`, namespace/local
  accessors, `xmltok_escape` alias, constructors, error helpers
  (`xmltok.x:57-105,130-181`) are unmodeled.
- Raw UTF-8 byte decoding to code points is abstracted; only code-point
  validity is modeled (byte UTF-8 decoding is covered in the strings ledger).

### Theorem names (81)

**1.1 Character classes and input normalization (`xml.x:54-98`) (17)**

  `xmlIsSpace_iff`, `xmlCodePointIsValid_eq`, `xmlIsValidChar_iff`, `xmlIsValidChar_boundaries`,
  `xmlCanon_no_cr`, `xmlCanon_length_le`, `xmlCanon_idem`, `xmlCanon_crlf`, `xmlCanon_cr`,
  `xmlCanon_cr_in_text`, `xmlNormalize_eq_some_iff`, `xmlNormalize_none_iff`, `xmlNormalize_bom_ok`,
  `xmlNormalize_rejects_surrogate`, `xmlNormalize_rejects_above_max`, `xmlNormalize_two_boms`,
  `xmlNormalize_crlf_text`

**1.2 Prefix matching (`xml.x:100-112`) (3)**

  `xmlMatchAux_true_iff`, `xmlMatches_true_iff`, `xmlMatches_nil_iff`

**1.3 Entity references (`xml.x:175-244`) (17)**

  `xmlSplitEntity_spec`, `xmlSplitEntity_none_iff`, `xmlHexVal_lt`, `xmlDecVal_lt`,
  `xmlFoldDigits_none_iff`, `xmlFoldDigits_isSome`, `xmlNamedEntity_valid`,
  `xmlDecodeEntityBody_valid`, `xmlParseReferenceRaw_spec`, `xmlParseReferenceRaw_valid`,
  `xmlParseReferenceRaw_named_examples`, `xmlParseReferenceRaw_numeric_examples`,
  `xmlParseReferenceRaw_rejects`, `xmlFoldDigits_decimal_123`,
  `xmlFoldDigits_hex_4a_case_insensitive`, `xmlDecVal_none_iff`, `xmlHexVal_none_of_non_hex`

**1.4 Attribute values, comments, CDATA, processing instructions (11)**

  `xmlParseAttr_not_quote`, `xmlParseAttr_examples`, `xmlCommentAux_step`, `xmlCommentAux_spec`,
  `xmlParseComment_examples`, `xmlCdataAux_step`, `xmlCdataAux_spec`, `xmlParseCdata_examples`,
  `xmlPIAux_step`, `xmlPIAux_spec`, `xmlSkipPI_examples`

**1.5 Name scanning and duplicate attributes (7)**

  `xmlNameContinue_of_start`, `xmlSpanContinue_spec`, `xmlParseNameWith_none_iff`,
  `xmlParseNameWith_spec`, `xmlParseNameWith_ascii_examples`, `xmlAttrDup_true_iff`,
  `xmlAttrDup_false_iff`

**1.6 `xmltok.x` helpers (18)**

  `xmltokNameString_empty_space`, `xmltokNameString_nonempty_space`, `xmltokNameString_length`,
  `xmltokNameEqual_true_iff`, `xmltokAttrValue_some_mem`, `xmltokAttrValue_none_iff`,
  `xmltokEscapeChar_specials`, `xmltokEscapeChar_length_pos`, `xmltokEscapeChar_safe`,
  `xmltokEscapeChar_of_safe`, `xmltokEscapeText_cons`, `xmltokEscapeText_nil`,
  `xmltokEscapeText_length_ge`, `xmltokEscapeText_forbidden_free`, `xmltokEscapeText_id_of_safe`,
  `xmltokAttrsFromPairs_mem_iff`, `xmltokAttrsFromPairs_space_nil`, `xmltokAttrsFromPairs_example`

**1.7 Fixed start-tag separation and text `]]>` checks (`xml.x:373-509`) (8)**

  `xmlStartTagSepOk_glued_false`, `xmlStartTagSepOk_spaced_true`, `xmlStartTagSepOk_gt_true`,
  `xmlStartTagSepOk_slash_true`, `xmlStartTagSepOk_examples`, `xmlScanTextAux_nil`,
  `xmlScanTextAux_examples`, `xmlScanTextAux_rejects_mid_delim`

## 2. JSON core/JS escaping, unquote, `jsonx`, `jsontext`, `jsoncompat`, `jsonv2`

### Modeled functions and source lines (updated after fixes)

- `jsoncore_escape_for_js` (`jsoncore.x:119-151`): `jsHexDigit`, `jsHexVal`,
  `jsEscapeChar`, `jsEscapeText`, `jsOutputSafe`, inverse `jsUnescape`
  (literal two-char escapes and `\uXXXX`).
- `jsoncore_unquote` (`jsoncore.x:178-241`): `jsonUnescapeChar`,
  `jsonStripQuotes`, `jsonUnquoteBodyAux` (including `\uXXXX`, rejecting a
  trailing body backslash), `jsonUnquoteModel`.
- `jsonx` (`jsonx.x:8-41`): `jsonxIsDigit`, `jsonxUnsignedInteger`,
  `jsonxIntegerLike`.
- `jsontext` JSON Pointer (`jsontext.x:199-349`): `ptrEscape` (257),
  `ptrUnescape` (235), `ptrSplitAux`, `ptrString` (269),
  `ptrFromString` (203, with raw `~` escape validation at 216-223),
  `ptrTokenRawOk`/`ptrAllRawOk`, `ptrParent` (318), `ptrAppend` (312),
  `ptrLast` (331), `ptrContains` (338), `ptrCharValid`/`ptrTokenValid`/
  `ptrIsValid` (`jsontext_pointer_token_is_valid` 279 and
  `jsontext_pointer_is_valid` 291).
- JSON kinds/options: `jtKindValid` (line 127), `jtKindScalar` (131),
  `jtTokenBool` (139), `jtHasOption`/`jtAddOption` (77-90).
- Shared option helpers (`jsoncompat.x:46-68`, `jsonv2.x:47-105`):
  `flagHas`, `flagAdd`, `flagFoldl`, `joinFlags`; aliases
  `compatAddOption`, `compatHasOption`, `v2AddFlag`, `v2GetOption`,
  `v2JoinOptions`; `v2DefaultFlags`; `v2JoinMarshalers`/`v2JoinUnmarshalers`
  (`jsonv2.x:108-123`).

### Key laws proved

- JS escaping: hex digit/value round-trip and nibble combine; output safety;
  `jsUnescape (jsEscapeText s) = some s` via `jsUnescape_escapeChar`/
  `jsUnescape_escapeText`; injectivity; forbidden-character freedom; length
  growth; exact specials.
- Unquote: strip-quote concatenation; examples for `\b`, `\f`, `\n`,
  `\r`, `\t`, `\"`, `\\`, `\/`, `\uXXXX`; malformed escapes rejected;
  trailing backslash rejected by `jsonUnquoteBodyAux [92] = none` and
  `jsonUnquoteModel [34,92,34] = none`; unknown-escape step equation remains.
- `jsonx`: exact iff characterizations, leading-zero rejection, single-digit
  iff, positive/negative examples.
- JSON Pointer: raw escape validation `ptrTokenRawOk`/`ptrAllRawOk`, with
  `ptrTokenRawOk_escape` and `ptrAllRawOk_map_escape` proving canonical
  escaped tokens pass validation; escape/unescape round-trip for all token
  strings; splitter laws; full left-inverse
  `ptrFromString_ptrString` for all token lists despite the new raw-syntax
  check; pointer examples and rejection of `/a~2b`, `/a~`, `/~x`; parent/append/
  last/contains laws including `ptrContains_true_iff` (exists suffix),
  reflexivity, antisymmetry; `ptrIsValid` iff all tokens/chars satisfy
  `ptrCharValid` (rejects surrogates, >U+10FFFF, and U+FFFD), with nonvacuous
  example `ptrIsValid_not_vacuous`.
- Kinds/tokens: valid iff, scalar subset, token-bool some/none iff.
- Options: membership iff, insertion-if-absent membership, self-membership,
  idempotence, fixed-point iff, length bounds; fold/join membership and
  nil/idempotence laws; `jsoncompat`/`jsonv2` wrappers and concrete default
  flags; marshaler/unmarshaler length/membership/nil; no-dedup behavior of
  `jsontext_add_option`.

### Source findings / deviations observed (fixed in this revision)

- **`jsoncore.x:184-190` (`jsoncore_unquote`):** a backslash now requires a
  following body character; `i + 1 >= text.length() - 1` returns an
  `invalid_input` error, so `"\` (`[34,92,34]`) is rejected instead of
  yielding one backslash. `\u` also checks four digits before the closing
  quote (`i + 4 >= text.length() - 1`). Regression tests in `jsoncore_test.x`.
- **`jsontext.x:203-233`:** `pointer_from_string` validates raw `~` escapes
  before unescaping; malformed sequences such as `~2`, trailing `~`, and `~x`
  return `invalid_input`.
- **`jsontext.x:279-300`:** `pointer_is_valid` is no longer vacuous
  (`tokens.length() >= 0`); it loops over every token/character and rejects
  out-of-range scalars, surrogates, and U+FFFD. Because `JsonTextPointer`
  stores decoded tokens, raw escape syntax is checked by `pointer_from_string`;
  the token validator also conservatively rejects the U+FFFD replacement
  marker, so literal U+FFFD tokens are rejected rather than distinguished from
  invalid UTF-8 input. `ptrIsValid_not_vacuous` records a false case.
- Remaining documented behavior (unchanged): `jsoncore_quote`
  (`jsoncore.x:153-176`) only escapes `"`, `\`, LF, CR, tab and emits other
  control characters raw; `\uXXXX` handling is per-code-unit and neither
  combines surrogate pairs nor rejects lone surrogates in `jsoncore_unquote`
  (higher-level JSON parsing handles validation independently).

### Not modeled / gaps

- `jsoncore` error strings, `jsoncore_escape_for_html`, quote printing,
  append/buffer/marshal helpers (`jsoncore.x:62-116,153-176,243-292`) are not
  newly modeled (HTML/quote are covered elsewhere).
- `jsontext` option copy/indent/prefix helpers, `kind_string`, token
  conversions, value format/kind extraction, encoder/decoder state machines,
  token decode/peek, syntactic errors, marshal/unmarshal wrappers
  (`jsontext.x:63-196,302-660`) are not modeled. Pointer round-trip is proved
  as `ptrFromString (ptrString p) = some p`; arbitrary raw strings remain
  rejected when they lack `/` or contain malformed `~` escapes.
- `jsoncompat` decoder/encoder structs, individual option wrappers,
  RawMessage/number/error-string helpers (`jsoncompat.x:71-185`) are
  unmodeled beyond shared flag semantics.
- `jsonv2` individual flag wrappers share `flagAdd`; `with_marshalers`/
  `with_unmarshalers` and marshal/unmarshal IO wrappers
  (`jsonv2.x:126-181`) are not modeled; marshaler/unmarshaler lists are
  opaque integers with only concatenation length/membership/nil proved.
- No full JSON parser, float parser, UTF-8 byte decoder, or index-based
  `jsoncore` loop is modeled; integer lexical helpers are the only number work.

### Theorem names (95)

**2.1 `jsoncore_escape_for_js` and literal unescaping (`jsoncore.x:119-151`) (22)**

  `jsHexVal_lt`, `jsHexDigit_val`, `jsHexVal_48`, `and15_eq`, `shiftRight4_eq`, `jsNibble_combine`,
  `jsEscapeChar_length_pos`, `jsHexDigit_output_safe`, `jsHexDigit_safe_bounds`,
  `jsEscapeChar_output_safe`, `jsUnescape_quote`, `jsUnescape_backslash`, `jsUnescape_n`,
  `jsUnescape_r`, `jsUnescape_t`, `jsUnescape_u_step`, `jsUnescape_other`, `jsUnescape_escapeChar`,
  `jsUnescape_escapeText`, `jsEscapeText_injective`, `jsEscapeText_forbidden_free`,
  `jsEscapeText_length_ge`

**2.2 `jsoncore_unquote` including `\uXXXX` and trailing-backslash rejection (7)**

  `jsonStripQuotes_append`, `jsonUnquoteModel_quoted`, `jsonUnquoteModel_examples`,
  `jsonUnquoteModel_rejects`, `jsonUnquoteBodyAux_trailing_backslash_rejected`,
  `jsonUnquoteBodyAux_unknown_escape`, `jsonUnquoteModel_quoted_42`

**2.3 `jsonx` integer-form number lexer (`jsonx.x:8-41`) (6)**

  `jsonxUnsignedInteger_true_iff`, `jsonxIntegerLike_true_iff`,
  `jsonxUnsignedInteger_leading_zero_extra`, `jsonx_integer_examples`, `jsonxSingleDigit_iff`,
  `jsonx_leading_zero_rejected`

**2.4 `jsontext` JSON Pointer, kinds, and option flags (`jsontext.x`, (60)**

  `ptrUnescape_60`, `ptrUnescape_61`, `ptrUnescape_other`, `ptrUnescape_escape`,
  `ptrEscape_injective`, `ptrEscape_no_slash`, `ptrTokenRawOk_escape`, `ptrAllRawOk_map_escape`,
  `ptrSplitAux_append_no_slash`, `ptrSplitAux_jtJoinAfter`, `ptrSplitAux_ptrString_tail`,
  `ptrFromString_ptrString`, `ptrFromString_examples`, `ptrFromString_reject_no_slash`,
  `ptrParent_append`, `ptrParent_nil`, `ptrParent_append_token`, `ptrAppend_mem_iff`,
  `ptrAppend_length`, `ptrLast_append_token`, `ptrContains_true_iff`, `ptrContains_append`,
  `ptrContains_refl`, `ptrContains_antisymm`, `ptrCharValid_iff`, `ptrTokenValid_true_iff`,
  `ptrIsValid_true_iff`, `ptrIsValid_char_iff`, `ptrIsValid_examples`, `ptrIsValid_not_vacuous`,
  `jtKindValid_iff`, `jtKindScalar_true_iff`, `jtKindScalar_valid`, `jtTokenBool_true_iff`,
  `jtTokenBool_false_iff`, `jtTokenBool_none_iff`, `flagHas_iff`, `flagAdd_mem_iff`,
  `flagHas_add_iff`, `flagAdd_has_self`, `flagAdd_idem`, `flagAdd_eq_self_iff`, `flagAdd_length_le`,
  `flagFoldl_mem_iff`, `flagFoldl_step_mem_iff`, `flagFoldl_eq_of_forall_mem`, `joinFlags_has_iff`,
  `joinFlags_nil_right`, `joinFlags_idem`, `compatAddOption_mem_iff`, `compatHasOption_add_self`,
  `v2GetOption_add_iff`, `v2JoinOptions_has_iff`, `v2DefaultFlags_examples`,
  `v2JoinMarshalers_length`, `v2JoinMarshalers_mem_iff`, `v2JoinUnmarshalers_length`,
  `v2JoinUnmarshalers_nil_right`, `jtAddOption_mem_iff`, `jtHasOption_append`

## 3. CSV I/O (`csvio.x`)

### Modeled functions and source lines (updated after fixes)

- `csvValidDelim` (`csvio_valid_delim`, `csvio.x:49-51`): excludes NUL, `"`,
  CR, LF, U+FFFD.
- `csvReaderDelimsValid` (`csvio.x:67-70`): validates comma, and validates
  comment when nonzero plus `comment != comma` (Go-compatible delimiter rule).
- `csvTrimLeading` (`csvio_trim_leading`, `csvio.x:224-230`): strips ASCII
  space/tab.
- Writer helpers (`csvio_writer_write`, `csvio.x:247-293`):
  `csvNeedsQuote`, `csvEscapeQuotes`, `csvFormatField`, `csvJoinAfter`,
  `csvJoinFields`, `csvFormatLine`, `csvWriteResult`.
- Reader field-branch models (`csvio_reader_read`, `csvio.x:67-222`):
  `csvScanQuotedBody` (strict closing, `""` doubling), `csvScanBare`
  (comma/LF/CRLF terminators, bare-quote failure).
- Comment skipping and EOF (`csvio.x:88-103`): `csvDropLine`,
  `csvSkipCommentLinesGo` (fuel), `csvSkipCommentLines`, and
  `csvReaderEofAfterSkip` (modeling the post-skip EOF check).
- Field position lookup (`csvio_reader_field_pos`, `csvio.x:232-237`):
  `csvFieldPos`.

### Key laws proved

- Delimiter iff/examples; reader delimiter combination iff/examples covering
  valid disabled/valid comment, invalid comment classes, comma reuse, and
  invalid comma.
- Trim leading space/tab, stability on non-whitespace head, idempotence,
  output-head non-whitespace, examples.
- Need-quote iff (contains `"`, delimiter, LF, CR), examples; quote-doubling
  length lower bound; quoted scanner recoverability
  `csvScanQuotedBody (csvEscapeQuotes s ++ [34]) = some (s, [])` and
  missing-close `none`; field bare/quoted/sound forms and examples.
- Bare clean-field recovery; line nil/newline existence/length formulas;
  write-result delimiter guard (`some` iff valid, `none` iff invalid);
  comment-skip stop/examples/comment-only fixed point; post-skip EOF model
  `csvReader_comment_only_eof` (comment-only inputs true, comment plus record
  false); field-position out-of-range and example.

### Source findings / deviations observed (fixed in this revision)

- **`csvio.x:88-103`:** the source now performs its EOF check both before and
  after comment skipping. Comment-only input (`#comment`, `#comment\n`,
  multiple comment lines) returns an EOF `CsvParseError` instead of an empty
  field record; a comment followed by `a,b` still reads the record.
  Regression tests in `csvio_test.x`.
- **`csvio.x:68-70`:** reader validation now checks `r.comment` when nonzero
  and rejects `r.comment == r.comma`, matching the "field or comment
  delimiter" error path; invalid quote/LF/CR/U+FFFD and comma-reuse comment
  settings are rejected with kind `"invalid delimiter"`.
- No remaining concrete CSV delimiter/EOF defect from the original report.

### Not modeled / gaps

- Full reader state machine: line/column/offset, `field_positions`
  construction, `fields_per_record`, `reuse_record`, `trailing_comma`,
  `InputOffset`, CRLF line counting, comments after records, lazy quotes/junk
  after quote, exact error kinds/messages.
- `csvio_parse_error_string`, constructors, reader input offset, writer
  flush/error accessors (`csvio.x:53-65,239-245,295-301`) are not modeled.
- Writer state accumulation (`output`, `wrote`, `error_text`) abstracted to
  one-line formatting + `csvWriteResult`; return count/error text omitted.
- Writer↔reader round-trip is proved only at the quoted-body and clean-bare
  scanner level, not for a full multi-field record.

### Theorem names (32)

**3. `csvio` delimiter, trimming, quoting, and line helpers (`csvio.x`) (32)**

  `csvValidDelim_iff`, `csvValidDelim_examples`, `csvReaderDelimsValid_iff`,
  `csvReaderDelimsValid_examples`, `csvTrimLeading_space`, `csvTrimLeading_tab`,
  `csvTrimLeading_stable`, `csvTrimLeading_idempotent`, `csvTrimLeading_head`,
  `csvTrimLeading_examples`, `csvNeedsQuote_true_iff`, `csvNeedsQuote_examples`,
  `csvEscapeQuotes_length_ge`, `csvScanQuotedBody_other`, `csvScanQuotedBody_escape`,
  `csvScanQuotedBody_none_of_no_quote`, `csvFormatField_bare`, `csvFormatField_quoted`,
  `csvFormatField_sound`, `csvFormatField_examples`, `csvScanBare_clean`, `csvFormatLine_nil`,
  `csvFormatLine_last_newline`, `csvFormatLine_length`, `csvWriteResult_none_iff`,
  `csvWriteResult_valid`, `csvSkipCommentLines_stop`, `csvSkipCommentLines_examples`,
  `csvReader_comment_only_eof`, `csvSkipCommentLines_comment_only`, `csvFieldPos_out_of_range`,
  `csvFieldPos_example`

## 4. MapHash (`maphash.x`)

### Modeled functions and source lines (updated after fixes)

- Default seed `0x5bd1e995` = 1540483477, multiplier `1099511628211`,
  `maphashSeedDefault`, `maphashBytes` (`maphash.x:27-29`),
  `maphashComparable` (`maphash.x:35-37`), FNV-1a 64 model `fnv1a64Go`/
  `fnv1a64`.
- `MHash` (`MapHash`): `maphashNew` (lines 39-41), `maphashWrite` (lines
  43-47: masked xor state, length count), `maphashWriteString` (49-51),
  `maphashWriteByte` (53-57: `value & 255`), `maphashSum64` (59-61),
  `maphashSumBytesGo`/`maphashSumBytes` (63-73 little-endian 8 bytes),
  `maphashReset` (75-78), `maphashSize`/`maphashBlockSize` (80-81),
  `maphashSetSeed` (`maphash_set_seed`, 83-87: resets seed, state, **count**),
  `maphashClone` (124-126).
- Comparable/hasher helpers (`maphash.x:88-146`): `MComparable`,
  `maphashComparableHasher` (99-101), `maphashComparableHash` (103-105),
  `maphashComparableEqual` (107-109), `MHasher`, `maphashHasherNew`
  (111-113), `maphashHasherHash` (115-118: **folds into current state**),
  `maphashHasherEqual` (120-122), wrapper functions (`maphashComparableBytes`,
  `maphashBytesHash`, `maphashString`, `maphashStringHash`,
  `maphashWriteComparable`, `maphashComparableHasherEqual`).

### Key laws proved

- XOR cancellation, mask identities, FNV-1a 64 fold nil/cons/append and
  2^64 bound, singleton step.
- Seed injectivity for bytes/comparable; comparable(,0)=seed.
- Write projections, state `< 2^63`, count monotonic/additive, byte count +1;
  sum-byte length 8/all bytes `< 256`/head low byte; little-endian decode
  round-trip for states `< 2^63`.
- Reset fields/idempotence, set-seed fields/state/seed/**count=0**, set-seed
  twice, reset-after-set-seed identity; clone fields/idempotence; size/block
  constants.
- Comparable equality iff/reflexive/symmetric; wrapper equalities; hasher
  fields, hash state/seed, accumulation law `maphashHasherHash_accumulates`,
  cancellation-after-same-value `maphashHasherHash_same_twice`, new-hasher
  value equals `maphashComparable`, equality iff.

### Source findings / deviations observed (fixed in this revision)

- **`maphash.x:83-87` (`maphash_set_seed`):** now sets `h.seed`, `h.state`,
  and `h.count = 0`, matching `maphash_reset`'s count reset. Regression test
  verifies `write` after `set_seed` returns count 1.
- **`maphash.x:115-118` (`maphash_hasher_hash`):** now computes
  `h.state = h.state ^ (value * 1099511628211)`, accumulating into the
  existing state instead of overwriting from the seed. Regression tests in
  `partb_extra_test.x` verify first value equality with comparable seed xor,
  successive accumulation, and same-value cancellation.
- Remaining assumptions: `maphash_sum` little-endian decode and write state
  invariants are modeled in unsigned residue arithmetic.

### Not modeled / gaps

- Runtime `Bytes`/`String` conversions and runtime getters abstracted as
  `List Nat`; strings are code points, not UTF-8 bytes.
- `maphash_make_seed_with`/`maphash_seed_of` trivial wrappers not separately
  named; `maphash_make_seed` is the constant.
- Real random-seed/crypto source unmodeled (source is deterministic).
- Signed integer semantics beyond masked unsigned residues unmodeled; the
  hasher accumulation is modeled as natural XOR without an extra mask because
  the source update has no mask.

### Theorem names (56)

**4. `maphash` seed/state/count and comparable-hasher steps (`maphash.x`) (56)**

  `mask64_eq`, `mask63_eq`, `xor_cancel_right`, `fnv1a64Go_nil`, `fnv1a64Go_cons`, `fnv1a64_append`,
  `fnv1a64Go_lt`, `fnv1a64_lt`, `fnv1a64_singleton`, `maphashBytes_def`,
  `maphashBytes_seed_injective`, `maphashComparable_zero`, `maphashComparable_seed_injective`,
  `maphashNew_fields`, `maphashWrite_state`, `maphashWrite_count`, `maphashWrite_seed`,
  `maphashWrite_state_lt`, `maphashWrite_count_ge`, `maphashWrite_count_add`, `maphashWriteString_eq`,
  `maphashWriteByte_count`, `maphashWriteByte_state`, `maphashSumBytesGo_length`,
  `maphashSumBytes_length`, `and255_lt`, `maphashSumBytesGo_lt`, `maphashSumBytes_lt`,
  `maphashSumBytes_head`, `maphashSumBytesGo_decode_small`, `maphashSumBytes_decode_lt63`,
  `maphashReset_fields`, `maphashReset_idem`, `maphashSetSeed_state`, `maphashSetSeed_seed`,
  `maphashSetSeed_count`, `maphashSetSeed_fields`, `maphashSetSeed_twice`, `maphashReset_setSeed`,
  `maphashClone_fields`, `maphashClone_idem`, `maphashSize_eq`, `maphashBlockSize_eq`,
  `maphashComparableHash_hasher`, `maphashComparableEqual_true_iff`, `maphashComparableEqual_refl`,
  `maphashComparableEqual_symm`, `maphashWrappers_eq`, `maphashStringHash_eq`,
  `maphashHasherHash_state`, `maphashHasherHash_seed`, `maphashHasherHash_accumulates`,
  `maphashHasherHash_same_twice`, `maphashHasherHash_new`, `maphashHasherEqual_true_iff`,
  `maphashComparableHasherEqual_def`

## 5. Hash wrappers and generic combinators (`hash.x`)

### Modeled functions and source lines

- `hashShiftRightLogical` (`hash_shift_right_logical`, `hash.x:13-20`,
  `INTEGER_MAX = 2^63 - 1`) with `integerMaxValue`.
- CRC-32 family (`hash_crc32` lines 21-39, `hash_crc32c` 115-134,
  `hash_crc32_koopman` 136-155): `crc32Bit`, `crc32Bits`, `crc32List`,
  `crc32Poly`, `crc32Update`, wrappers `hashCrc32`, `hashCrc32c`,
  `hashCrc32Koopman`, `hashCrc32Update`, `hashCrc32cUpdate`.
- CRC-64/XZ (`hash_crc64`, 82-102): `crc64Bit`, `crc64Bits`, `crc64List`,
  `crc64Poly`, `hashCrc64`.
- FNV-1a 32/64 (`hash_fnv1a_32` 56-67, `hash_fnv1a_64` 69-80):
  `fnv1a32Go`, `fnv1a32`, `hashFnv1a32`, `hashFnv1a64`.
- `hash_bytes` (104-113): `fmix64Const1/2`, `fmix64Step`, `fmix64Mul`,
  `fmix64`, `hashBytesModel`.

### Key laws proved

- Shift helper: zero identity, shift-by-1/33 equal logical Nat shift for
  values `< 2^64`, shift-33 bound `< 2^64`.
- CRC-32 bit/loop/list/poly bounds; append decomposition
  `crc32List_append`; empty 0; update monoid (`crc32Update_nil`,
  `crc32Update_append`, `crc32Update_model_append`); ISO/Castagnoli wrapper
  bounds/update laws; vectors `"123456789"` CRC-32 `3421780262`, CRC-32C
  `3808858755`, Koopman `759025838`.
- CRC-64 bounds `< 2^64`, empty 0, wrapper, vector
  `"123456789" = 11051210869376104954`.
- FNV-32/64 fold nil/cons/append/bounds, wrapper bounds/empty/append, vectors
  `hashFnv1a32 "123456789" = 3146166556`,
  `hashFnv1a64 "123456789" = 492395637191921148`.
- `hash_bytes` finalizer bounds and empty/`"123456789"` vectors
  (`17280346270528514342`, `14365979149110617061`).

### Findings / assumptions

- 64-bit signed constants represented as unsigned residues: CRC-64 polynomial
  14514072000185962306, FNV offset 14695981039346656037, finalizer constants
  18397679294719823053 / 14181476777654086739; masks explicit.
- `hashShiftRightLogical` equals logical shift proved only for `bits=1`
  (CRC-64) and `bits=33` (`hash_bytes`) under value `< 2^64`; general bits
  and signed arithmetic shifts not proved.
- CRC algorithms structurally mirror the source loops (supplement, not
  duplicate, existing `StdlibCrypto.lean` theory); `hash_adler32`
  (`hash.x:42-54`) is not re-modeled (already covered by `StdlibCrypto.lean`).

### Not modeled / gaps

- `hash_adler32` (existing coverage), mathematical CRC polynomial-division
  equivalence beyond the bit-loop model, no CRC-64 update wrapper (source has
  none), no signed-overflow semantics beyond residues.
- No separate MurmurHash3 finalizer spec beyond the exact staged model; no
  injectivity claim for `hash_bytes`.

### Theorem names (54)

**5. `hash` shift helper, CRC wrappers, FNV, and 64-bit finalizer (`hash.x`) (54)**

  `integerMaxValue_eq`, `hashShiftRightLogical_zero`, `hashShiftRightLogical_one`,
  `hashShiftRightLogical_33`, `hashShiftRightLogical_33_lt`, `mask64_and_lt`, `xor_xor_same`,
  `shiftRight1_lt_of_lt_pow`, `crc32Bit_lt`, `crc32Bits_lt`, `crc32List_lt`, `crc32List_append`,
  `crc32Poly_lt`, `crc32Poly_nil`, `crc32Update_nil`, `crc32Update_append`, `crc32Poly_eq_update`,
  `crc32Update_model_append`, `hashCrc32_lt`, `hashCrc32c_lt`, `hashCrc32Koopman_lt`,
  `hashCrc32_empty`, `hashCrc32c_empty`, `hashCrc32Koopman_empty`, `hashCrc32_update_nil`,
  `hashCrc32c_update_nil`, `hashCrc32_update_append`, `hashCrc32c_update_append`, `hashCrc32_vectors`,
  `crc64Bit_lt`, `crc64Bits_lt`, `crc64List_lt`, `crc64Poly_lt`, `crc64Poly_nil`, `hashCrc64_lt`,
  `hashCrc64_empty`, `hashCrc64_vector`, `fnv1a32Go_nil`, `fnv1a32Go_cons`, `fnv1a32Go_lt`,
  `fnv1a32_lt`, `fnv1a32_append`, `hashFnv1a32_lt`, `hashFnv1a64_lt`, `hashFnv1a32_empty`,
  `hashFnv1a64_empty`, `hashFnv1a32_append`, `hashFnv1a64_append`, `hashFnv_vectors`, `fmix64Step_lt`,
  `fmix64Mul_lt`, `fmix64_lt`, `hashBytesModel_lt`, `hashBytesModel_vectors`

## 6. MurmurHash2 / MurmurHash3 (`hashx.x`)

### Modeled functions and source lines

- Helpers (`hashx.x:15-45`): `hashxByte`, `hashxLoadLe32`, `hashxMul32`,
  `hashxAdd32`, `hashxRotr32`, `hashxRotl32`; mask32 and default seed
  `0xc70f6907` = 3339675911.
- Murmur2 (`hashx.x:48-128`): `murmur2MixK`, `murmur2MixH`,
  `murmur2Blocks`, `murmur2Finish`, `murmur2Tail`,
  `hashxMurmur2_32_seed`/`hashxMurmur2_32`,
  `hashxMurmur2_uint32_seed`/`uint32`,
  `hashxMurmur2_uint64_seed`/`uint64`.
- Murmur3 (`hashx.x:130-219`): `murmur3MixK`, `murmur3MixH`,
  `murmur3FmixStep`/`murmur3FmixMid`/`murmur3Fmix`,
  `murmur3BlockStep`/`murmur3BlocksState`/`murmur3Blocks`,
  `murmur3TailFinish`/`murmur3TailCore`/`murmur3Tail`,
  `hashxMurmur3_32_seed`/`32`,
  `hashxMurmur3_uint32_seed`/`uint32`,
  `hashxMurmur3_uint64_seed`/`uint64`.

### Key laws proved

- 32-bit operation bounds, byte-shift bounds, little-endian load bound under
  `< 256` byte hypotheses, mul/add commutativity, rotation example vector.
- Murmur2 mix/finish/block/tail/default/uint32/uint64 bounds.
- Murmur3 mix/fmix/block/tail/default/uint32/uint64 bounds; block zero/succ
  laws; concrete `murmur3Fmix 0 = 0`.

### Findings / assumptions and gaps

- Bytes and signed shifts are modeled by `List Nat` and logical Nat shifts;
  `hashxLoadLe32` uses `getD` 0 out-of-range, whereas runtime getter is
  assumed in-range.
- uint64 seed forms use `value >>> 32`/low masks for nonnegative 64-bit bit
  patterns; signed arithmetic shifts for negative X integers are not modeled.
- Rotation counts intended `{0..32}`; Nat `32 - count` truncates negative
  counts at 0; counts > 32 not separately specified.
- No machine-checked byte-list vs integer-form equivalence
  (`murmur2_32_seed` vs `murmur2_uint32_seed`); both branches modeled/bounded.
  Standard Murmur vectors are not asserted in Lean (only rotation and
  fmix-zero examples); bounds are universal.
- `hashx_byte` out-of-range/error behavior and other endianness helpers are
  not modeled.

### Theorem names (41)

**6. `hashx` 32-bit MurmurHash2 / MurmurHash3 helpers (`hashx.x`) (41)**

  `hashxMask32_eq`, `hashxAndMask32_lt`, `hashxShift8_lt`, `hashxShift16_lt`, `hashxShift24_lt`,
  `hashxLoadLe32_lt`, `hashxMul32_lt`, `hashxAdd32_lt`, `hashxRotr32_lt`, `hashxRotl32_lt`,
  `hashxMul32_comm`, `hashxAdd32_comm`, `hashxRotl32_example`, `murmur2MixK_lt`, `murmur2MixH_lt`,
  `murmur2Finish_lt`, `murmur2Blocks_lt`, `murmur2Tail_lt`, `hashxMurmur2_32_seed_lt`,
  `hashxMurmur2_32_lt`, `hashxMurmur2_uint32_seed_lt`, `hashxMurmur2_uint32_lt`,
  `hashxMurmur2_uint64_seed_lt`, `hashxMurmur2_uint64_lt`, `murmur3Blocks_zero`, `murmur3Blocks_succ`,
  `murmur3MixK_lt`, `murmur3MixH_lt`, `murmur3FmixStep_lt`, `murmur3FmixMid_lt`, `murmur3Fmix_lt`,
  `murmur3Blocks_lt`, `murmur3TailFinish_lt`, `murmur3Tail_lt`, `hashxMurmur3_32_seed_lt`,
  `hashxMurmur3_32_lt`, `hashxMurmur3_uint32_seed_lt`, `hashxMurmur3_uint32_lt`,
  `hashxMurmur3_uint64_seed_lt`, `hashxMurmur3_uint64_lt`, `murmur3Fmix_zero`

## 7. FNV fold, SipHasher state, and builder helpers (`hash2x.x`)

### Modeled functions and source lines

- `hash2xFold` (`hash2x.x:31-35`; offset 2166136261, prime 16777619),
  `hash2xFoldList`, `hash2xHashSlice` (`hash2x_hash_slice`, 147-155).
- Finish/shift: `hash2xShiftRight32`, `hash2xHasherFinish`
  (`hash2x_hasher_finish`, 66-69).
- Records/constructors: `DefaultHasher`/`hash2xDefaultHasherNew` (39-42),
  `SipHasher`/`hash2xSipHasherNew`/`hash2xSipHasherNewWithKeys` (44-52),
  `BuildHasherDefault`/`hash2xBuildHasherDefaultNew` (133-135),
  `RandomState`/`hash2xRandomStateNew` (37).
- Writers: `hash2xHasherWrite` (60), `hash2xHasherWriteByte` (54), all
  integer-width wrappers `hash2xHasherWriteI8..Usize` (71-127),
  `hash2xWriteStrState`/`hash2xHasherWriteStr` (119-131),
  `hash2xHasherWriteLengthPrefix` (129).
- Builder: `hash2xBuildHasherDefaultBuildHasher` (137),
  `hash2xBuildHasherDefaultHashOne` (141-145).

### Key laws proved

- Fold bound `< 2^32` and exact equality with one FNV-1a 32 step for
  accumulator `< 2^32`, byte `< 256`.
- Fold-list nil/cons/append/bound; hash-slice nil/append/bound and
  `[1,2,3] = 1456420779`.
- Finish identity on 32-bit state (`s >>> 32 = 0`, xor-zero), finish after
  write/byte-write equals fold result, finish bound.
- SipHasher constructor fields and zero-zero equality; byte write equals write
  for values `< 256`; state bounds; string writer equals fold over masked
  characters (`hash2xWriteStrState_eq_foldList`) and preserves bounds;
  length-prefix state; all integer writer wrapper state equations; builder
  state law, hash-one equals fold of `(offset ^^^ seed)` and bound; random
  state seed 0.

### Findings / assumptions and gaps

- Source `SipHasher.state` is a one-element `[integer]` array; model uses a
  single `Nat` state (only element 0 is read/written), with pure updated
  records instead of mutation.
- `hash2x_hasher_finish` source uses `value ^ (value >> 32)`; model proves
  `finish = state` for 32-bit states (all post-write states), while arbitrary
  states use logical Nat shift, not signed arithmetic shift of negatives.
- `hash2x_siphasher_new_with_keys` does not mask state in source; model
  preserves `2166136261 ^^^ key0 ^^^ key1`. No cryptographic SipHash rounds
  are claimed (source is a rolling FNV fold, modeled as written).
- Not modeled: byte serialization beyond `c &&& 255` per code point,
  `DefaultHasher` methods other than constructor (none in source), random seed
  generation beyond 0, hash quality/injectivity of `hash2xFold`.

### Theorem names (35)

**7. `hash2x` fold combinators, SipHasher state, and builder helpers (`hash2x.x`) (35)**

  `hash2xOffsetBasis_eq`, `hash2xPrime_eq`, `hash2xFold_lt`, `hash2xFold_byte_eq_fnv1a32Step`,
  `hash2xFoldList_nil`, `hash2xFoldList_cons`, `hash2xFoldList_append`, `hash2xFoldList_lt`,
  `hash2xHashSlice_nil`, `hash2xHashSlice_append`, `hash2xHashSlice_lt`, `hash2xHashSlice_example`,
  `hash2xShiftRight32_zero`, `hash2xFinish_of_lt32`, `hash2xDefaultHasherNew_state`,
  `hash2xSipHasherNew_fields`, `hash2xSipHasherNewWithKeys_fields`,
  `hash2xSipHasherNewWithKeys_zero_zero`, `hash2xHasherWrite_state`, `hash2xHasherWriteByte_state`,
  `hash2xHasherWriteByte_eq_write`, `hash2xHasherWrite_state_lt`, `hash2xHasherWriteByte_state_lt`,
  `hash2xHasherFinish_of_lt32`, `hash2xHasherFinish_write`, `hash2xHasherFinish_writeByte`,
  `hash2xWriteStrState_eq_foldList`, `hash2xWriteStrState_lt`, `hash2xHasherWriteStr_state_lt`,
  `hash2xHasherWriteLengthPrefix_state`, `hash2xIntegerWriterWrappers`,
  `hash2xBuildHasherDefaultBuildHasher_state`, `hash2xBuildHasherDefaultHashOne_eq`,
  `hash2xBuildHasherDefaultHashOne_lt`, `hash2xRandomStateNew_seed`

## 8. Deepened XML/JSON shared helper coverage (69 new theorems)

Added genuine models/theorems beyond the earlier 394:

- XML escaping and serialization (`xml.x:590-717`): `xmlEscapeChar`/`xmlEscapeText`
  (special-only expansions, no raw `<`/`>`, length growth, identity on safe text,
  concrete examples), `xmlEscapeAttrChar`/`xmlEscapeAttr` (quote/`<` freedom,
  length growth, safe-text identity, tab/CR/LF numeric entities), the reverse
  `]]>` finder `xmlFindCdataAux`/`xmlFindCdata` with split soundness
  (`xmlFindCdataAux_spec`, `xmlFindCdata_spec`), CDATA body rewriting
  (`xmlCdataBodyFuel` with no-delimiter equation and examples),
  `xmlAttrLookup` membership/none iff, `xmlOpenTag` start/length, and XML token
  extras (`xmltokNameLocal_cons`, `xmltokNameSpace_cons`, escape quote/whitespace
  examples, length growth, plain-character identity, header length).

- Shared JSON parser/printer/state loops (`json.x`, `jsonio.x`):
  `jsonSkipWS` (whitespace skipping, identity, idempotence, length bound),
  `jsonHexDigit` examples/bounds, `jsonHexCode` lower-hex range, per-character
  `jsonWriteChar` and `jsonWriteStringModel` (length growth, quote framing,
  safe-character identity, control/NUL escapes, examples), `jsonHex4Value`
  aggregation law, `jsonPrefixMatch` exact iff, `jsonEscapeHtml` helper
  (markup-free output, length growth, examples), surrogate pair boundary and
  combination (`jsonCombineSurrogate_bounds/example`), JSON number digit
  scanning (`jsonScanDigits` length/all-consumed laws, `jsonDigitsNonempty_true_iff`),
  token-boundary predicate (`jsonTokenBoundary_past_end/at_digit`), plus option
  order and JSON-text kind range consequences
  (`v2DefaultFlags_order`, `jtKind_valid_range`, `jtKind_scalar_bounds`).

New theorem names (69):

```text
xmlEscapeChar_length_pos, xmlEscapeChar_no_markup, xmlEscapeChar_of_no_special,
xmlEscapeText_length_ge, xmlEscapeText_no_markup, xmlEscapeText_eq_self_of_no_special,
xmlEscapeText_examples, xmlEscapeAttrChar_length_pos, xmlEscapeAttrChar_no_quote,
xmlEscapeAttrChar_no_lt, xmlEscapeAttr_no_quote, xmlEscapeAttr_no_lt,
xmlEscapeAttr_length_ge, xmlEscapeAttr_eq_self_of_safe, xmlEscapeAttr_examples,
xmlFindCdataAux_spec, xmlFindCdata_spec, xmlFindCdata_examples,
xmlCdataBodyFuel_no_delim, xmlWriteCdataModel_no_delim, xmlWriteCdataModel_examples,
xmlAttrLookup_some_mem, xmlAttrLookup_none_iff, xmlOpenTag_starts_lt,
xmlOpenTag_length_ge, xmlAttrLookup_examples, xmltokEscapeText_quote_example,
xmltokEscapeText_whitespace_example, xmltokEscapeText_length_ge_cons,
xmltokEscapeText_nospace, xmltokNameLocal_cons, xmltokNameSpace_cons,
xmltokNameString_append_example, xmltokHeader_example_length, jsonSkipWS_cons_ws,
jsonSkipWS_eq_self_of_no_ws, jsonSkipWS_idempotent, jsonSkipWS_length_le,
jsonHexDigit_examples, jsonHexDigit_bounds, jsonHexCode_lower_hex,
jsonWriteChar_length_pos, jsonWriteChar_of_safe, getLast?_append_single_nat,
jsonWriteStringModel_quotes, jsonWriteStringModel_length_ge,
jsonWriteStringModel_examples, jsonHex4Value_decomp, jsonHex4Value_examples,
jsonPrefixMatch_true_iff, jsonPrefixMatch_examples, jsonWriteChar_control_escaped,
jsonWriteChar_nul_escape, jsonEscapeHtmlChar_length_pos, jsonEscapeHtml_length_ge,
jsonEscapeHtml_no_markup, jsonEscapeHtml_examples, jsonCombineSurrogate_bounds,
jsonCombineSurrogate_example, jsonScanDigits_length_le, jsonScanDigits_all_consumed,
jsonDigitsNonempty_true_iff, jsonScanDigits_examples, jsonTokenBoundary_past_end,
jsonTokenBoundary_at_digit, jsonioSkipSpace_eq_jsonSkipWS, v2DefaultFlags_order,
jtKind_valid_range, jtKind_scalar_bounds
```

Honest remaining gaps: stateful XML element/document parser depth/children/end
tag matching, decoder/encoder capability records, a full JSON value parser with
state/index offsets, JSON string decode (`json_parse_string`) general fuel
theorem, pretty/indent writer assembly, JSON array/object parsers, float parser,
UTF-8 byte decoder, full JSON pointer arbitrary-string accepting grammar, and
source error message/kind equivalences; CSV reader/writer state fields beyond
the modelled scanners/line formatting and MapHash runtime byte/string
conversions remain unmodeled as before.

## Regression tests and changed files

Changed source files (authorized follow-up fixes):

- `stdlib/core/data/xml.x`: reject literal `]]>` anywhere in text; require
  whitespace between attributes.
- `stdlib/core/data/jsoncore.x`: reject trailing backslash before the closing
  quote in `jsoncore_unquote`; tighten `\u` digit bounds.
- `stdlib/core/data/jsontext.x`: validate raw pointer escapes in
  `jsontext_pointer_from_string`; replace vacuous `pointer_is_valid` with
  token scalar validation (`jsontext_pointer_token_is_valid`).
- `stdlib/core/data/csvio.x`: validate comment delimiter and comma/comment
  distinctness; recheck EOF after comment skipping.
- `stdlib/core/data/maphash.x`: reset `count` in `maphash_set_seed`; accumulate
  state in `maphash_hasher_hash`.

Regression tests added/updated:

- `test/stdlib/xml_test.x`: mid-text `]]>`, `]]&gt;`, glued attributes,
  spaced attributes.
- `test/stdlib/jsoncore_test.x`: trailing backslash bodies rejected.
- `test/stdlib/jsontext_test.x`: `pointer_is_valid` true for valid pointer,
  invalid escape `/a~2b` rejected, U+FFFD token rejected.
- `test/stdlib/csvio_test.x`: comment-only EOF (including multiple comment
  lines), invalid quote comment, comment equal to comma.
- `test/stdlib/partb_extra_test.x`: updated hasher accumulation expectations;
  added `set_seed` count reset and count-after-write checks.

Targeted test command used:

```
compiler/_build/default/bin/x.exe run test/stdlib/<test>.x
```

Passed (exit 0): `xml_test`, `jsoncore_test`, `jsontext_test`, `csvio_test`,
`partb_extra_test`; also re-ran related `xmltok_test`, `jsonio_test`,
`jsonx_test`, `csv_json_test`, and `partb_json_test` (all exit 0).

Formal/build files updated: `formal/XDesign/StdlibData2.lean` and this ledger
only. No existing formal model outside these, `formal/XDesign.lean`, compiler
runtime, or source/build root was edited; no commit/push was made.

## Cross-module notes

- Only `formal/XDesign/StdlibData2.lean`, this ledger, the five fixed source
  files, and the five focused test files were touched in this follow-up.
- `StdlibSerialization.lean` already covers Base32/Ascii85, `csv.x`,
  `json.x`/`jsoncore.x` basic quote/unquote (without `\u`), HTML escaping,
  number grammar, and PEM; `StdlibCrypto.lean` covers generic CRC/FNV/Adler.
  This file complements those with XML/JSON-token/text/CSV scanners and
  option/hash combinators listed above.
