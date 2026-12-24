# Proof Ledger: StdlibCompatGoMoreB

**File:** `formal/XDesign/StdlibCompatGoMoreB.lean`
**Namespace:** `XDesign.Stdlib.CompatGoMoreB` (subnamespaces `GoEmbed`, `GoQuick`,
`GoScan`, `GoImporter`, `GoIoTest`, `Gobx`, `GoRegexp`, `GoConstraint`)
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatGoMoreB.lean
```
**Check result:** exit 0, no errors and no warnings. **49** `theorem`
declarations (`grep -c theorem` and `grep -c '^theorem '` both report 49);
no `sorry`, `admit`, custom `axiom`, or `native_decide`; no `List.set` or
`split_ifs` (case splits use `by_cases` with `ite_eq_left`/`ite_eq_right`,
arithmetic uses `omega`).  `#print axioms` on five representative theorems
reports only subsets of `[propext, Classical.choice, Quot.sound]` (details
below; checked via a temporary copy under `C:/Users/ixion/workspace/tmp/`,
outside the repository).

Only the two deliverables named above were created.  `formal/XDesign.lean`,
existing `formal/` proofs and ledgers, and `stdlib/` sources were not modified;
no commit or push was made.

## Source under proof

All sources are X modules under `stdlib/ext/compat-go/`.  Coverage already
present in `StdlibCompatGo2.lean` / `StdlibCompatGoMore.lean` was inspected and
not duplicated; this file targets remaining deterministic pure helpers and
result-classification contracts.

- `goembed.x` (283 lines) — records `GoEmbedEntry`/`GoEmbedFS`/`GoEmbedFile`
  (`:21-36`), constructor helpers `goembed_entry`/`goembed_dir` (`:38-44`),
  entry validation `goembed_new` (`:46-58`, invalid guard and exact
  `goembed: invalid entry name: ...` message at `:51-53`), implied-directory
  test `goembed_is_implied_dir` (`:64-74`), lookup `goembed_find` (`:76-85`),
  `goembed_fs_open` (`:111-138`; invalid path `:112-116`, dot directory
  `:117-119`, found directory/file `:120-128`, implied directory `:130-132`,
  missing `:133-135`), and `goembed_fs_read_file` (`:140-167`; directory error
  `:148-153`, non-directory success `:154`, implied-directory error
  `:156-161`, missing `:162-164`).  Existing Go2 already covers last-slash
  split/base/parent, implied directories, entry search and bounded file reads,
  so those laws are not repeated here.
- `goquick.x` (277 lines) — records `GoQuickCheckError`/`GoQuickCheckEqualError`/
  `GoQuickSetupError` (`:33-46`), `goquick_any_string`/`goquick_values_string`
  (`:84-101`), error formatters `goquick_check_error_string` (`:103-105`),
  `goquick_check_equal_error_string` (`:107-109`), `goquick_setup_error_string`
  (`:111-113`), the `goquick_check` loop (`:193-221`, including the panic
  message `:212-213` and false-property failure `:215-217`), and
  `goquick_setup_error` (`:275-277`).  Existing Go2 covers `MaxCount` handling,
  quick values/equality and value-list formatting; those theorems are not
  duplicated.
- `goscan.x` (404 lines) — records `GoScanPosition`/`GoScanner` (`:36-57`),
  `goscan_peek` (`:103-113`), `goscan_next` (`:115-134`), character predicates
  `goscan_is_ident_start`/`goscan_is_ident_continue`/`goscan_is_decimal`/
  `goscan_is_hex` (`:144-166`), and the full scanner (`:168-309`).  Existing
  Go2 covers whitespace masks, BOM/position stepping and token-name strings;
  this file models cursor state transitions, peek idempotence and ASCII
  character classes.
- `goimporter.x` (306 lines) — records `GoImporter`/`GoImporterToken`
  (`:23-34`), bracket predicates `goimporter_is_open`/`goimporter_is_close`
  (`:84-90`), `goimporter_skip_spec` (`:94-115`: top-level semicolon/RPAREN
  stop `:99-101`, line-break keyword stop `:102-106`, bracket depth update
  `:107-111`), grouping skip `goimporter_skip_group_spec` (`:136-151`),
  `goimporter_package_name` (`:175-184`), and the input-validation portion of
  `goimporter_build_package` (`:240-249`: empty-source not-found `:241-243`,
  missing package clause invalid-data `:246-248`).  Existing Go2 covers
  open/close predicates, bracket stepping and package-name extraction; these
  are not repeated.
- `goiotest.x` (354 lines) — records `GoIotestReadResult` and readers/writers
  (`:30-42`), `goiotest_result`/`goiotest_error_result` (`:44-50`),
  `goiotest_writer_to_bytes` (`:82-88`, append + return data length), reader
  adapters `goiotest_one_byte_reader` (`:106-114`) and
  `goiotest_half_reader` (`:116-125`), write-logger clipping in
  `goiotest_new_write_logger` (`:279-298`, clip to `min count len` at
  `:283-287` and error log of empty bytes at `:290-292`), and
  `goiotest_test_reader` (`:302-354`, Read(0) precheck and exact message at
  `:303-310`).  Existing Go2 covers request sizes, `from_bytes` reads,
  timeout/truncate steps; this file covers the remaining pure pieces.
- `gobx.x` (384 lines) — `GobValue` choice (`:21-30`), varint writing/reading
  (`:107-118`), `gobx_append_value` (`:120-174`: tags `0..7`, bool byte,
  integer decimal payload, 8-byte float payload, length-prefixed
  string/bytes, list count + recursive values, field count + key-length/key +
  value), and `gobx_parse_value` tag dispatch (`:176-305`, end-of-stream check
  `:177-179`, tag extraction `:180-181`, unknown-tag error `:304`).  Existing
  Go2 covers tags, null/bool/string/bytes append helpers, tag parsing, registry
  and remaining count; this file adds full frame lengths and header
  classification.
- `goregexp.x` (268 lines) — `Regexp2` (`:15-18`), `goregexp_subexp_names`
  (`:131-140`), `goregexp_subexp_index` (`:142-145`), accessors
  `goregexp_longest`/`string`/`copy`/`marshal_text`/`unmarshal_text`
  (`:147-165`), `goregexp_append_text` (`:188-190`), and
  `goregexp_expand_string` (`:226-268`: `$` at end literal, `$$` collapse,
  name scan `:237-240`, empty/name index selection `:242-244`, numeric
  fallback `:245-259`).  Existing Go2 covers `splitKeep`, `hasMeta`,
  literal prefix and `numSubexp`; these are not repeated.
- `goconstraint.x` (885 lines, not covered in Go2/GoMore) — `ConstraintNode`
  (`:27-32`), node constructors (`:34-48`), line recognisers
  `goconstraint_is_go_build` (`:50-78`) and `goconstraint_is_plus_build`
  (`:80-116`), tag validation `goconstraint_is_tag_char`/`is_valid_tag`
  (`:158-174`), `goconstraint_op_prec`/`combine` (`:176-187`), evaluation
  `goconstraint_eval` (`:565-599`), negation normalisation
  `goconstraint_push_not` (`:601-649`), conjunct/disjunct splitting
  `goconstraint_split_or`/`split_and` (`:651-699`), `is_literal` (`:701-712`),
  and version helpers `goconstraint_go_version`/`min_version` (`:795-885`).
  Parser/printer/`plus_build_lines`/`split_*_build` are left out (gaps below).

## Model conventions and assumptions

- **Shared:** strings/bytes are `List Nat` of code points/bytes; `strC`
  converts Lean string literals (`s.toList.map Char.toNat`).  `natDigits`
  renders naturals in base 10 via `Nat.toDigits 10` mapped to `Nat`; `intDigits`
  prepends ASCII `'-'` (45) for negative integers.  `startsWithL pre text` is
  `decide (text.take pre.length = pre)`.
- **`goembed.x`:** `EmbedEntry`/`EmbedFile` mirror the source records.
  `iofs.valid_path` is supplied as an explicit predicate `vp`; the dot guard is
  concrete (`dotPath = [46]`).  `checkEntries vp` scans entries left to right,
  accepts valid entries, and stops at the first invalid entry with
  `.invalid (invalidEntryPrefix ++ e.name)` (the source calls `_runtime_fail`);
  this models the pure accept/reject outcome, not process termination.
  `fsOpenModel` and `fsReadFileModel` take abstract `find`, `implied` and `vp`
  arguments and return explicit `ok`/`error` variants with the source messages
  (`invalidPathMsg`, `dirMsg`, `notFoundMsg`).  `copyFile`/byte copying is
  identity on the modelled list.  Missing/clamping file-read arithmetic is
  covered by Go2's `fileRead`.
- **`goquick.x`:** `QuickStep` abstracts one call to the property
  (`ok`, `failed`, or `panicked msg`).  `quickCheckLoop step start n` iterates
  indices `start .. start+n-1`; all `ok` yields `none`, `failed` yields
  `some { count := idx + 1, inValues := [] }`, and `panicked msg` yields
  `some { count := idx + 1, inValues := [panicMessage idx msg] }` where
  `panicMessage` is `"#" ++ digits (idx+1) ++ ": failed on input []: panic: " ++ msg`
  (matching `goquick_check` at `start = 0`).  `valuesStringModel` renders
  pre-rendered `List Nat` elements as `'['` space-separated `']'`; arbitrary
  runtime `any` rendering (`goquick_any_string`) is not modelled beyond this
  abstract element text.  Error-string models reproduce the source format
  strings and include `" Output 1: "` / `" Output 2: "` for equal errors;
  `quickSetupErrorString` returns the message.
- **`goscan.x`:** `ScanState { text, offset, line, column, peek : Option Nat }`
  consolidates source `peek_char`/`has_peek` into an optional buffered peek.
  `scanInv st` requires `offset ≤ text.length` and, when `peek = some c`,
  `text[offset]? = some c`.  `scanPeek` returns/records the buffered char or
  returns `none` past the end; `scanNext` consumes the peek or current char,
  advances `offset`, and updates `line`/`column` by `advPos` (newline `10`:
  `line+1`, column `1`; otherwise column `+1`), returning `none` unchanged at
  EOF.  `scanCharClasses_iff` models the ASCII branches of ident start/continue
  and decimal/hex tests; Unicode `is_letter`/`is_decimal_digit` are explicit
  callback parameters `letter`/`digit`, not concrete Unicode tables.  Full
  `goscan_scan` tokenization, comments, literal scanning and number modes are
  not modelled.
- **`goimporter.x`:** `ImpTok` mirrors `GoImporterToken` (`tok`, `lit`, `line`).
  Token constants used are `57` semicolon, `54` RPAREN, `49/50/51` open
  delimiters, `54/55/56` close delimiters, `71/84/85/64/75` FUNC/TYPE/VAR/
  CONST/IMPORT.  `skipSpecFrom start prevLine depth i` replays the
  `goimporter_skip_spec` while loop: at depth zero it stops at `;`/`)` or, for
  `i > start`, when the line advanced and the token is a declaration keyword;
  otherwise it steps bracket depth (floored at zero) and recurses.  `skipSpec`
  applies this after `tokens.drop start`.  `buildPackageModel` abstracts
  `goimporter_tokenize` and `packageNameTokens`; it models only the two input
  validation failures (empty sources and missing package clause) with exact
  messages, not declaration registration, `scan_decls`, `import`, filesystem
  loading, or `gotypes` construction.
- **`goiotest.x`:** `ReadResult` mirrors the result record.  `writerToBytesWrite`
  returns `(append data, ok |data|)`, modelling `goiotest_writer_to_bytes`
  appending and returning the input length.  Reader adapters are modelled for
  `Nat` request sizes only (zero returns empty/non-EOF; positive delegates
  `oneByteRead` with 1 and `halfRead` with `(max+1)/2`); negative integer
  requests (`max_bytes <= 0` in source) and actual stored mutable closures are
  not modelled.  `loggerPreview count data = data.take (min count data.length)`
  models the write-logger's clipping; the error branch logs empty bytes.
  `testReaderZeroPrecheck` models the Read(0) precondition of `TestReader`
  (only when content length > 0) with the exact error text; the full TestReader
  loop, accumulated comparison and post-EOF check are not modelled.
- **`gobx.x`:** `GobVal` mirrors the eight `GobValue` constructors.  Wire
  framing uses a tag byte followed by a length prefix modelled as a single
  byte (`(intDigits n).length`, `s.length`, `xs.length`, `fs.length`) —
  i.e. the single-byte varint range (lengths `< 128`), not multi-byte LEB128
  `binary.encode_varint`.  Integer payloads are decimal code points
  (`intDigits`), float payloads are modelled as an opaque 8-byte slot (all
  zero, not IEEE-754), strings/bytes are length + code units, lists are
  count + concatenated value frames, fields are count + concatenated
  `key-length + key + value` frames; `totalLen` sums frame lengths.
  `parseHead data offset` classifies the first byte: `.eof` past the end,
  `.known t` for `t < 8`, `.unknown t` for `t ≥ 8`, corresponding to the
  parser's end-of-stream and unknown-tag guards.  Full recursive `parse_value`
  (varint decoding, byte-to-string decoding, `parse.integer`, float decode,
  cursor mutation, detailed error kinds) and registry interning (Go2) are not
  modelled.
- **`goregexp.x`:** `RegexpM { pattern, program }` abstracts the compiled
  regex program as an uninterpreted `Nat` (`compileModel` sets it to 0);
  accessor/append models return the original pattern and abstract compilation.
  `subexpNames n` is `[[]]` plus `n` pushes of `[]` (length `n+1`, all empty);
  `subexpIndex` returns `0` for the empty name and `-1` otherwise, matching the
  X source's limited name table.  `expandString` models
  `goregexp_expand_string` on templates: trailing `$` is literal; `$$` yields
  one `$`; `$` followed by name characters `[0-9A-Za-z_]` consumes the name
  (or a single non-name char when the name is empty, selecting match 0);
  all-digit names select that numbered match when in range, other names are
  dropped.  Termination is by template length; `splitName` and `digitsVal` are
  models of the source's name/digit scans.  Regex compilation, `find`,
  `split`, `replace`, callback replacement, and pattern-derived substitution
  counts (covered partially in Go2) are not modelled.
- **`goconstraint.x`:** `CNode` is a well-formed inductive normalisation of
  `ConstraintNode` (`tag`, `not`, `and`, `or`), eliding the integer `kind` and
  optional child records (parse-produced trees are well-formed; malformed
  optional-child cases are not modelled).  `tagChar` implements the ASCII
  branches of `is_tag_char` (letters, digits, `_`, `.`); Unicode
  `is_letter`/`is_decimal_digit` are not modelled, so non-ASCII tags are
  treated as invalid.  `isValidTag` requires nonempty and all tag chars.
  `opPrec` maps `"||"` to 1, `"&&"` to 2 and other operators to 3; `combine`
  builds `and` only for `"&&"` and `or` otherwise.  `cEval` recursively
  evaluates `tag` via an oracle `ok`, with `not`/`and`/`or` Boolean connectives.
  `pushNot` is the de Morgan normaliser (for `.not x` it recurses with negated
  flag; the source's special-case returning `.not tag` under `negate = false`
  is extensionally identical, and `eval_pushNot` proves the general evaluation
  law).  `splitOr`/`splitAnd` flatten nested `or`/`and`; proven evaluation
  characterisations relate the root value to the split lists.  `tagVersion`
  accepts `"go1"` as 0 and `"go1."` + decimal digits without multi-digit
  leading zero, else `-1`; `minVersion` follows the source's sign-inverted
  min/max rules for `and`/`or` and explicit negation; `goVersion` formats
  negative as empty, zero as `"go1"`, positive as `"go1."` + digits.
  Build-line recognisers strip at most one trailing newline, reject any
  remaining newline, and enforce the exact `//go:build` / `+build` prefix and
  delimiter rules (space, tab, CR); for `+build`, spaces/tabs after `//` are
  skipped.  The parser (`parse_expr`, `parse_plus_build_expr`, `parse`),
  `expr_string`, `split_*_build` (`strings.trim`-based body extraction),
  `plus_build_lines`, and `strings.split`/`strings.fields` integration are not
  modelled.

## Theorem list (49)

**`goembed.x` entry validation and open/read classification (6):**
`goembedNew_ok_iff`, `goembedNew_invalid_entry`, `goembedNew_dot_rejected`,
`fsOpen_path_and_dot`, `fsOpen_lookup_spec`, `fsReadFile_spec`.

**`goquick.x` check loop and error formatting (5):**
`quickCheckLoop_none_of_all_ok`, `quickCheckLoop_failed`,
`quickCheckLoop_panicked`, `quickCheckLoop_some_bounds`,
`quickErrorStrings`.

**`goscan.x` cursor state and character classes (6):**
`scanPeek_laws`, `scanNext_hasPeek`, `scanNext_char`, `scanNext_eof`,
`scanNext_preserves_inv`, `scanCharClasses_iff`.

**`goimporter.x` token skip scan and package validation (5):**
`skipSpecFrom_bounds`, `skipSpecFrom_stop`, `skipSpecFrom_bracket_example`,
`skipSpec_out_of_bounds`, `buildPackage_validation`.

**`goiotest.x` result constructors, adapters, logger and precheck (5):**
`iotestResult_constructors`, `iotestWriterToBytes`, `iotestReaderWrappers`,
`iotestLoggerPreview`, `iotestTestReaderPrecheck`.

**`gobx.x` wire framing and header parsing (6):**
`gobxEncodeValue_head`, `gobxEncodeInt_frame`,
`gobxEncodeStringBytes_frames`, `gobxEncodeList_length`,
`gobxEncodeFields_frame`, `gobxParseHead_spec`.

**`goregexp.x` subexpressions, accessors and template expansion (6):**
`regexpAccessors`, `subexpNames_spec`, `subexpIndex_iff`,
`expandString_plain`, `expandString_dollar_dollar`,
`expandString_empty_name`.

**`goconstraint.x` literals, tags, operators, evaluation, versions and build
lines (10):** `isLiteral_spec`, `isValidTag_spec`, `constraintOp_laws`,
`eval_pushNot`, `eval_splitOr_iff`, `eval_splitAnd_iff`,
`tagVersion_examples`, `minVersion_spec`, `goVersion_examples`,
`buildLine_spec`.

## Key laws

- **Embed validation (`GoEmbed`):** `goembedNew_ok_iff` characterises success
  of `checkEntries` as exactly all entries satisfying `validEntry` and returns
  the original list; `goembedNew_invalid_entry` gives the exact
  `goembed: invalid entry name: ` prefix with the offending name;
  `goembedNew_dot_rejected` proves a `.` entry is always rejected with message
  suffix `[46]`.  `fsOpen_path_and_dot` proves the invalid-path error and the
  special `.` directory result; `fsOpen_lookup_spec` covers found
  directory/file (copied file, zero offset, `isDir=false`), implied directory
  and missing-entry `notFound`; `fsReadFile_spec` covers invalid path,
  directory-as-read error, successful file bytes, implied-directory error and
  missing-file error with exact messages.
- **Quick check loop (`GoQuick`):** `quickCheckLoop_none_of_all_ok` proves all
  passing steps yield `none`; `quickCheckLoop_failed` and
  `quickCheckLoop_panicked` give the exact one-based failure count and input
  list (empty for a false property, `[panicMessage]` for a panic);
  `quickCheckLoop_some_bounds` bounds every returned failure count within
  `(start, start+n]`; `quickErrorStrings` gives the exact decompositions of
  check/equal/setup error strings and the empty values rendering `[91, 93]`.
- **Scanner cursor (`GoScan`):** `scanPeek_laws` gives the three peek cases
  (buffered char unchanged, in-bounds char stored, EOF unchanged) plus
  idempotence of both result char and state; `scanNext_hasPeek` and
  `scanNext_char` prove returned char, offset `+1`, and line/column advance by
  `advPos`; `scanNext_eof` proves EOF is a no-op; `scanNext_preserves_inv`
  preserves `scanInv` across every next step; `scanCharClasses_iff` proves the
  exact decimal/hex ranges and ASCII identifier start/continue ranges.
- **Importer skipping (`GoImporter`):** `skipSpecFrom_bounds` proves the scan
  result stays in `[i, i + length]`; `skipSpecFrom_stop` proves top-level `;`
  and `)` stop at the current index; `skipSpecFrom_bracket_example` checks
  that `)` inside a bracket pair does not stop while a later top-level `;`
  does, and that a line-advanced declaration keyword stops; `skipSpec_out_of_bounds`
  returns `start` when start is past the end; `buildPackage_validation` gives
  the exact no-sources `notFound` and missing-package-clause `invalidData`
  errors.
- **I/O test helpers (`GoIoTest`):** `iotestResult_constructors` fixes all
  result fields; `iotestWriterToBytes` proves append semantics and returned
  length; `iotestReaderWrappers` proves zero-request empty results and positive
  delegation (with half-size positivity and bound); `iotestLoggerPreview`
  proves clipped length `min count |data|`, prefix property, saturation when
  data fits and zero preview empty; `iotestTestReaderPrecheck` classifies the
  Read(0) precondition with the exact error message.
- **Gob framing (`Gobx`):** `gobxEncodeValue_head` proves every value frame
  starts with its tag byte; `gobxEncodeInt_frame` and
  `gobxEncodeStringBytes_frames` give exact byte shapes and lengths;
  `gobxEncodeList_length` proves list frame length `2 + totalLen` of encoded
  items; `gobxEncodeFields_frame` proves field frame shape and the analogous
  fields length; `gobxParseHead_spec` characterises eof (`offset ≥ length`),
  known tags (`tag < 8`) and unknown tags (`tag ≥ 8`) together with the source
  tag byte.
- **Regexp helpers (`GoRegexp`):** `regexpAccessors` records string/marshal
  pattern projections, `longest`/`copy` identity, unmarshal recompilation and
  append order; `subexpNames_spec` proves length `n+1` with all empty names;
  `subexpIndex_iff` proves index `0` iff the name is empty and `-1` otherwise;
  `expandString_plain` proves templates without `$` are unchanged;
  `expandString_dollar_dollar` collapses `$$`; `expandString_empty_name`
  proves `$` followed by a non-name, non-`$` character inserts match 0 and
  leaves the character for subsequent processing.
- **Constraint algebra (`GoConstraint`):** `isLiteral_spec` characterises
  literals as tag or negated tag; `isValidTag_spec` proves the nonempty/all-tag-
  chars iff and concrete valid/invalid tags; `constraintOp_laws` gives exact
  precedence and combine branch laws; `eval_pushNot` proves
  `eval ok (pushNot x neg) = if neg then !eval ok x else eval ok x`;
  `eval_splitOr_iff` and `eval_splitAnd_iff` prove root evaluation matches
  existential-over-OR-parts and universal-over-AND-parts; `minVersion_spec`
  proves negation flips sign, double negation cancels, tag sign rules and
  positive-sign AND max / OR min; `tagVersion_examples` and
  `goVersion_examples` pin down version parsing/formatting; `buildLine_spec`
  proves the `//go:build` and `+build` prefix/delimiter recognition examples
  and rejects any embedded newline in both recognisers.

## Axiom audit

`#print axioms` was run on a temporary copy outside the repository for five
representative theorems:

- `GoEmbed.goembedNew_ok_iff` — `[propext, Classical.choice, Quot.sound]`
- `GoScan.scanNext_preserves_inv` — `[propext, Classical.choice, Quot.sound]`
- `Gobx.gobxParseHead_spec` — `[propext, Classical.choice, Quot.sound]`
- `GoRegexp.expandString_plain` — `[propext, Classical.choice, Quot.sound]`
- `GoConstraint.eval_pushNot` — `[propext]`

All results are subsets of `[propext, Classical.choice, Quot.sound]`; no
`sorryAx`, `Lean.ofReduceBool`/`native_decide`, or custom axioms occur.

## Gaps / simplifications (honest)

- **`goembed.x`:** actual `iofs.valid_path` string rules (modelled as an
  arbitrary predicate `vp`), `bytes.copy` identity, real `goembed_find` /
  `goembed_is_implied_dir` (shared with Go2 models), `goembed_fs_read_dir`
  including sorting and implicit child directories, and `goembed_file_read`
  offset arithmetic (covered in Go2) are not re-verified here.  Error types are
  reduced to kind/message pairs; runtime failure/panic termination and
  filesystem effects are not modelled.
- **`goquick.x`:** arbitrary `any` rendering in `goquick_any_string`, the
  concrete `GoQuickConfig`/generator/random-state machinery,
  `goquick_check_equal`'s two-callback panic/equality loop, `goquick_value`
  support tables and exception/stack-trace capture are not modelled.  The loop
  model takes an abstract step oracle and does not prove termination of real
  callbacks or randomness quality; `valuesStringModel` assumes elements are
  already rendered.
- **`goscan.x`:** Unicode `is_letter`/`is_decimal_digit` tables are parameters,
  not verified; `goscan_new` BOM handling is covered in Go2; no model of
  `goscan_error`/error count, `goscan_scan` comment/string/number modes,
  `goscan_scan_number` hex/binary/octal/float scanning, token slicing or
  `goscan_position_string` formatting.  Model state records line/column but
  only `advPos` transition laws are proved, not full scan scenarios.
- **`goimporter.x`:** `goimporter_tokenize` (goscanner), `goimporter_register`,
  `goimporter_parse_names`, `goimporter_skip_group_spec`,
  `goimporter_parse_group`, `goimporter_scan_decls`, `goimporter_import`,
  `gobuild`/filesystem reads and `gotypes` scope mutation are not modelled.
  `packageNameTokens` is only used to state source validation; the model does
  not prove full package construction or handling of repeated/irregular
  clauses beyond the two error guards.  Token numeric constants are encoded
  in the model rather than derived from `gotoken`.
- **`goiotest.x`:** actual closure/mutable-buffer aliasing, negative request
  integers, `goiotest_from_bytes` (Go2), `goiotest_data_err_reader` buffering,
  `goiotest_err_reader`/`timeout_reader` state, `goiotest_truncate_writer`
  state (Go2 steps), logging to stderr (`io.write_all`), hex encoding, and the
  full `TestReader` read-loop/content/post-EOF comparison are not modelled;
  constructors/error kinds are simplified to pure records/messages.
- **`gobx.x`:** real `binary.encode_varint`/`decode_varint` multi-byte LEB128,
  `binary.encode_f64`/`decode_f64` IEEE-754 bytes (opaque 8-zero slot),
  `_runtime_bytes_get`, `bytes.from_string`/`to_string` decoding,
  `parse.integer`, recursive `gobx_parse_value` state/cursor updates and error
  propagation, `gobx_encoder_encode_value` registration id framing,
  `GobEncoder`/`GobDecoder` callbacks, and global registry mutation (Go2
  functional registry model) are not verified.  Length prefixes are single-byte
  varints only.
- **`goregexp.x`:** `regex.compile`/engine semantics, `find`/`find_all`,
  `replace`, `split_string` specifics (Go2's splitKeep model exists), callback
  `replace_all_string_func`, `match_string`/`find_string` extraction,
  `subexp_num` pattern parsing (Go2), and named subexpression support (the X
  model returns `-1` for nonempty names) are not modelled; `expandString`
  models only template substitution over supplied matches, not regex
  matching itself.  `RegexpM.program` is an opaque `Nat`.
- **`goconstraint.x`:** `goconstraint_parse_expr`, `parse_plus_build_expr`,
  `parse`, `split_go_build`, `split_plus_build` (`strings.trim`/split), node
  `expr_string` formatting, `goconstraint_plus_build_lines` error branches,
  and `strings`/`unicode` helper semantics are not modelled; `ConstraintNode`'s
  optional malformed children and integer `kind`/tag constants are normalised
  into the inductive `CNode`; Unicode tag characters are omitted (ASCII-only
  tag predicate).  `minVersion`/`goVersion` overflow and `Int` bounds are not
  modelled (arbitrary-precision `Int`), and version strings with leading zeros
  inside multi-digit components beyond the first digit are handled by the
  `allDigits`/leading-zero model only as stated.
- **General:** runtime FFI (bytes/strings/filesystem/io/hex/errors/regex),
  mutable aliasing, process-failing panics, exceptions, GC and concurrency are
  not modelled; all proofs are pure-functional contracts over `Init`.
