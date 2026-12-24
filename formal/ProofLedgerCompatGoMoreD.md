# Proof Ledger: StdlibCompatGoMoreD

**File:** `formal/XDesign/StdlibCompatGoMoreD.lean`
**Namespace:** `XDesign.Stdlib.CompatGoMoreD` (subnamespaces `GoSort`, `GoLog`,
`GoBytesX`, `GoStrConv`, `GoRand`)
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatGoMoreD.lean
```
**Check result:** exit 0, no errors and no warnings. **50** `theorem`
declarations (`grep -c theorem` and `grep -c '^theorem '` both report 50);
no `sorry`, `admit`, custom `axiom`, or `native_decide`; no `List.set` or
`split_ifs` in the Lean file (structural list updates are used, conditional
proofs use `by_cases` with `ite_eq_left`/`ite_eq_right`, arithmetic uses
`omega`).  `#print axioms` on six representative theorems reports only subsets
of `[propext, Classical.choice, Quot.sound]` (details below; the temporary
checker was placed under `C:/Users/ixion/workspace/tmp/` and removed).

Only the two deliverables named above were created.  `formal/XDesign.lean`,
existing `formal/` proofs and ledgers, and `stdlib/` sources were not modified;
no commit or push was made.

## Existing coverage checked (not duplicated)

Before writing this file, the existing Go compatibility ledgers/models were
inspected so that only uncovered pure contracts are added:

- `StdlibCompatGo2.lean` (`GoLog`) already proves laws for `quoteL`,
  `formatMsg`, `sprint`/`sprintln`, `ensureNewline`, log flag bit helpers
  (`golog_flag_values`, `needTimeFlag`, `prefixAfterFlag`).  Its `GoRand`
  already models `normStep`, `seedState`, `int31Of`/`uint32Of`/`uint64Of`,
  `pow2_mask_lt`, `intnModel`, `zipfValid`, `iota`, `permModel` and
  `readWordDraws`.  Those laws are not repeated here.
- `StdlibCompatPure.lean` already models `GoSort` insertion/sortedness and
  binary search/find, `GoStrConv` bool/range/parse-int/parse-uint validation,
  `can_backquote`, hex digits, `code_to_string`, escaping/quote models and
  quoted-prefix scanning, and `GoBytesX` capacity-doubling/ensure/len/cap/
  available/grow/reset/read/read-at/bytes/peek/truncate/write/read-byte/unread/
  delimiter-search/reader state machine.  Those laws are not repeated here.
- `StdlibCompatGoMore.lean` and `StdlibCompatGoMoreB.lean` were checked as
  well; neither targets these five modules except the shared helper patterns.

## Source under proof

All five sources are X modules under `stdlib/ext/compat-go/`:

- `gosort.x` (409 lines) — slice wrapper records (`:17-33`), int/float64/string
  slice constructors/len/less/swap/search/sort (`:37-113`), interface adapters
  `gosort_interface_from_*_slice` (`:117-136`) and accessors
  `gosort_interface_len`/`_less`/`_swap` (`:138-151`), `gosort_sift_down`
  (`:155-175`), `gosort_sort` (`:177-190`), stable insertion sort
  `gosort_stable` (`:192-203`), `gosort_is_sorted` (`:205-215`),
  `gosort_reverse` (`:217-226`), `gosort_slice` (`:230-285`),
  `gosort_slice_stable` (`:287-300`), `gosort_slice_is_sorted` (`:302-312`),
  scalar helpers (`:316-338`), and `gosort_search`/`gosort_find` plus sorted
  search helpers (`:340-409`).  This file models wrappers, the reverse
  adapter, the swap operation, the sift-down step machine, and the stable
  insertion sort contract; CompatPure's insertion/search laws are not
  repeated.
- `golog.x` (388 lines) — flag constants (`:25-32`), logger record/default
  (`:34-40`), accessors/setters `golog_new`, `logger_flags`,
  `logger_set_flags`, `logger_prefix`, `logger_set_prefix`, `logger_writer`,
  `logger_set_output` (`:44-70`), formatting helpers (`:74-173`), header
  formatting `golog_header` (`:175-230`), line formatting `golog_format_line`
  (`:232-247`), output wrapper (`:251-258`), print/printf/println
  (`:260-282`), fatal/panic families (`:284-318`), and package-level
  wrappers (`:322-388`).  Go2 already covers quote/message/sprint/newline
  helpers, so this file targets accessors, flag/date/time header structure,
  prefix placement and fatal/panic control flow.
- `gobytesx.x` (374 lines) — constants (`:14-15`), buffer/reader records
  (`:17-30`), `buffer_ensure` (`:32-40`), `new_buffer`/`new_buffer_string`
  (`:42-50`), length/capacity/available/grow (`:52-70`), `buffer_bytes`/
  `buffer_string` (`:72-83`), reset (`:85-90`), write/write_byte/
  write_string/write_rune (`:92-122`), read/read_at/read_byte/read_rune/
  read_bytes/read_string/read_from/next/peek/truncate (`:124-213`),
  unread_byte/unread_rune (`:215-228`), `buffer_write_to` (`:230-236`),
  `GoBytesReader` state machine (`:240-339`), special-case wrappers
  `gobytesx_to_lower/upper/title_special` (`:343-365`) and
  `buffer_available_buffer` (`:372-374`).  This file adds the construction,
  write-string/write-rune, read-rune/read-string, buffer-string, write-to and
  special-case wrappers left open by CompatPure.
- `gostrconv.x` (591 lines) — constants/records (`:16-35`), `num_error_*`
  (`:37-43`), bool/int/uint format helpers (`:45-63`), `atoi` (`:65-72`),
  `range_check` (`:74-80`), `parse_int`/`parse_uint` (`:82-118`),
  `parse_bool` (`:120-128`), `parse_float` (`:130-137`), `format_float`
  (`:139-161`), `is_print`/`is_graphic` (`:163-171`), hex digit
  (`:173-178`), append helpers (`:180-234`), quote/quote-rune constructors
  (`:236-330`), `append_int/uint/bool/float` (`:332-379`),
  `can_backquote` (`:381-391`), `quoted_prefix` (`:393-417`), `hex_val`
  (`:419-425`), `unquote_char_at` (`:427-486`), `unquote_char` (`:488-499`),
  `unquote` (`:501-535`), `parse_complex` (`:537-578`) and
  `format_complex` (`:580-591`).  This file adds format dispatch/error
  wrappers, bool/quote append structure, hex/Unicode/octal unquoting and
  complex parse/format structure.
- `gorand.x` (334 lines) — records/default (`:18-47`), source constructors
  and seed/int63/int64 helpers (`:51-77`), `gorand_new`/`rand_seed`
  (`:81-89`), integer draws (`:93-150`), float draws (`:154-161`), normal and
  exponential draws (`:164-186`), read/perm/shuffle (`:190-214`), Zipf
  `gorand_zipf_h`/`hinv`/`new_zipf`/`zipf_uint64` (`:218-268`), and
  package-level wrappers (`:272-334`).  This file adds source/seed state and
  cache clearing, draw bit decomposition, Int31n dispatch, Zipf h/hinv
  duality and constructor fields, and byte extraction.

## Model conventions and assumptions

- **Shared:** strings/bytes are `List Nat` of code points/bytes; `strC`
  converts Lean string literals to code-point lists.  All models are pure
  functional over Lean core `Init`; mutating X operations are represented as
  state-in/state-out functions.  Concrete examples use `by decide`; no
  `native_decide` is used.
- **`gosort.x` (`GoSort`):** `getAt`/`setAt` are structural list primitives
  (`setAt` stops at `[]` for out-of-range indices).  `swapAt?` matches
  `l[i]?`/`l[j]?` and returns `some` only on in-range swaps (`none` stands for
  the source panic path).  `SliceInterface α` holds `len`, index comparator
  `less`, and swap function; `sliceInterface lt l` builds fields from
  `l.length`, `ltAt lt l` (matches `l[i]?`/`l[j]?`) and `swapOrSelf`.
  `intSliceInterface` uses `decide (a < b)` on `Int`; `stringSliceInterface`
  uses `lexLt` on code-point lists; float slices are represented by the
  generic parametric constructor (ordering predicate not fixed).  `reverseInterface`
  keeps `len`/`swap` and swaps the two `less` arguments.  `siftStep` models one
  `gosort_sift_down` iteration with `child = 2*r+1`, optional right-child
  comparison, and `siftSwap` implemented with `setAt`/`getAt` (default value
  `d` outside bounds); `siftDownAux` iterates with an explicit fuel bound.
  `insertStable` sorts `Nat × Nat` records `(key, tag)` left-to-right using
  strict key comparison `p.1 < y.1`, inserting after existing equal keys;
  `stableSortModel` folds over the input; `SortedKeys` is
  `List.Pairwise (fun a b => a.1 <= b.1)`; stability is expressed with
  `List.filter (keyIs k)` for `keyIs k q := decide (q.1 = k)`.
- **`golog.x` (`GoLog`):** `hasFlag flags bit := decide ((flags &&& bit) != 0)`
  models the source `flags & CONST != 0` tests (bits 1/2/4/8/16/32/64).
  `TimeParts` supplies abstract `year/month/day/hour/minute/second/nanos`
  values in place of `_runtime_time_wall_ns` and the UTC/local part runtime
  calls.  `padNum v width` zero-pads the decimal digits of `v` to `width`
  (model of `format.padded_integer(value, width, "0")`).  `datePart` emits
  `yyyy/mm/dd `, `timePart` emits `hh:mm:ss` plus `.uuuuuu` when bit 4 is set
  and trailing space, `pickTimeParts` chooses `utc` when bit 32 is set and
  `loc` otherwise, and `headerModel` concatenates date/time only when their
  flag-driven parts are requested.  `Logger` mirrors the record; `defaultLogger`
  has handle `3`, empty prefix and flags `3`; setters return updated records.
  `newlineSuffix` adds `[10]` unless the message already ends with `10`.
  `formatLineLead`/`formatLineModel` place the prefix before the header by
  default and after the header when bit 64 is set, and append the message and
  newline suffix.  `LogFlow`/`LogEffect`/`emitEffect` represent the write
  callback result and the normal/fatal(1)/panic(message) control-flow tags
  without modelling process exit or exceptions.
- **`gobytesx.x` (`GoBytesX`):** `BBuffer` mirrors `data/off/capacity/lastOp/
  lastRuneSize`.  `ensureCapModel cap needed := Nat.max cap needed` abstracts
  the final capacity guarantee (CompatPure already proves the doubling
  policy); `ensureB` updates only capacity.  `newBuffer`/`newBufferString`
  copy/encode data with `off=0`, capacity `data.length`, last fields `0`.
  `writeStringModel enc b s` takes an abstract string encoder `enc` (model of
  `bytes.from_string`), returns encoded length, ensures capacity for the new
  length, appends encoded bytes and sets `lastOp=0`.  `writeRuneModel encRune
  width` takes abstract `goutf8.encode_rune` bytes and returned width;
  theorems assume `(encRune r).length = width r`.  `readRuneModel dec` takes
  an abstract decoder returning `(rune, size)`; `size=0` yields `none`
  without state change, otherwise `off += size`, `lastOp=2`,
  `lastRuneSize=size`.  `scanDelim`/`readUntilEnd` scan to the delimiter
  inclusive starting at `off` with fuel `data.length`; `bufferReadBytesModel`
  slices the read bytes and advances `off` to the end; `readStringModel dec`
  decodes the bytes and returns `s` or `[]` while preserving the advanced
  state.  `bufferUnreadSlice`/`bufferStringModel dec` decode the unread suffix
  without consuming.  `writeToModel` appends `data.drop off` to `dst`, returns
  its length, clears buffer data and resets `off`/`lastOp`/`lastRuneSize`
  while preserving capacity.  `specialCaseModel` applies decode -> map ->
  encode on success and returns the input bytes unchanged on decode error;
  the three wrappers instantiate lower/upper/title maps.
- **`gostrconv.x` (`GoStrConv`):** `ConvResult α` is `ok value | error
  message`.  `ComplexVal` uses `Int` fields (floats abstracted; only zero and
  sign tests are used).  `formatFloatModel` takes abstract scientific, fixed,
  show and upper-case callbacks plus a generic value, selects the branch from
  the first verb code point (empty verb treated as `f`), and `precDefault`
  maps negative precision to `6`.  `atoiModel`/`parseFloatModel` take an
  abstract integer/float parser returning `ConvResult Int` and a quote
  function `q`, wrapper errors with the source message prefix.  `unicodeGuard
  pred r` rejects `Int` outside `0..1114111` and otherwise applies `pred
  r.toNat` (models the `is_print`/`is_graphic` guards with abstract Unicode
  predicates).  `boolBytes`/`appendBoolModel` append canonical true/false
  bytes.  `quoteWrap esc s q ascii graphic` wraps `esc` output with quote code
  `q`.  `hexValN` and `parseHexN n` parse `n` hexadecimal code points,
  accumulating `h * 16^n + v`; `parseHexN_spec` proves value bound and suffix
  preservation.  `UErrKind` has `emptyInput`/`invalidSyntax`; `UnquoteRes`
  holds `value/multibyte/tail`; `unquoteEscape`/`unquoteCharAt0` implement the
  0-based decoding of `gostrconv_unquote_char_at` (simple escapes `a b f n r
  t v \ " '`, `\xHH`, `\uHHHH`, `\UHHHHHHHH`, three octal digits with `<=255`
  check, plain non-backslash code points with `multibyte := code > 127`).
  `unquoteCharModel quote` checks that a nonempty tail starts with `quote`
  (or is empty) and otherwise reports `invalidSyntax`.  `unquoteLoopF` has an
  explicit fuel; `unquoteLoop` starts fuel at `input.length`; `unquoteModel`
  validates length >= 2 and matching first/last quote, returns the middle for
  backtick quotes, and otherwise decodes with `unquoteLoop`; a `0` split
  sentinel in `lastSign` corresponds to the source's `-1` because valid split
  indices are at least 1.  `parseComplexModel` trims ASCII whitespace, strips
  one pair of enclosing parentheses when present (length >= 2), handles
  `i`/`+i`/`-i`, delegates non-`i`-suffixed text to an abstract float parser,
  splits the imag body at the last `+`/`-` not immediately after `e`/`E`, and
  uses real text `"0"` when no split is found.  `formatComplexModel` takes an
  abstract field formatter, formats real/imag fields, emits `(` imag `i)` when
  real is zero, and otherwise inserts `+` only when the imag text does not
  start with `-`.
- **`gorand.x` (`GoRand`):** `RSource state : Nat` (and `RSource64`) abstract
  the opaque `Random` runtime state; constructors/seed setters set that state
  to the seed.  `GRand` holds `source/normHas/normValue`; `newRand` clears the
  cached normal value and `randSeed` reseeds and clears it; `defaultRand` is
  the record literal from source (seed 1, cache cleared).  `int31FromInt63 v
  := v / 2^32`, `uint32FromInt63 v := (v / 2^31) % 2^32`,
  `uint64FromParts hi lo := hi * 2^32 + lo`, and `float64Parts v := (v,
  9223372036854775808)` model the shift/mask/divide-width compositions without
  IEEE floats.  `int31nModel n draw31 rej` mirrors the `Int` guards of
  `gorand_rand_int31n` (`n<=0` fail with message, `n<=1` zero, `n & (n-1) == 0`
  mask branch, otherwise an abstract rejection result); `DrawResult` is
  `ok Nat | fail List Nat`.  `zipfH`/`zipfHinv` use abstract `expL`/`logL`
  functions on `Int` with algebraic composition.  `ZipfHead`/`newZipfModel`
  abstract the exponential/log-derived `hxm`/`hinv` computations through
  parameters `hxmF`/`hinvF`, keep the validation guard and copied fields
  `r/imax/q/omq/omqinv/sField` (with `Int` division).  `readByteAt word
  index := (word / 2^(8*(index % 8))) % 256` models the word-shift extraction
  in `gorand_rand_read`.

## Theorem list (50)

**`gosort.x` (`GoSort`) (12):** `setAt_length`, `get?_setAt_self`,
`get?_setAt_ne`, `swapAt?_spec`, `sliceInterface_contract`,
`reverseInterface_contract`, `siftStep_spec`, `siftDownAux_length`,
`insertStable_sorted`, `insertStable_filter_spec`, `stableSort_filter`,
`stableSort_sorted`.

**`golog.x` (`GoLog`) (7):** `header_structure`, `header_examples`,
`logger_accessor_contract`, `formatLine_prefix_placement`,
`formatLine_newline_contract`, `formatLine_order_example`,
`fatal_panic_effect_contract`.

**`gobytesx.x` (`GoBytesX`) (8):** `newBuffer_contract`,
`writeString_contract`, `writeRune_contract`, `readRune_contract`,
`readString_contract`, `bufferString_spec`, `writeTo_contract`,
`specialCase_wrappers`.

**`gostrconv.x` (`GoStrConv`) (17):** `formatFloat_dispatch`, `atoi_spec`,
`parseFloat_spec`, `unicodeGuard_spec`, `appendBool_spec`,
`quoteWrap_contract`, `parseHexN_spec`, `unquoteCharAt0_plain`,
`unquoteCharAt0_concrete`, `unquoteCharAt0_hex_unicode`,
`unquoteCharModel_spec`, `unquote_short_mismatch`,
`unquote_backtick_identity`, `unquote_plain_roundtrip`,
`parseComplex_special_forms`, `parseComplex_split_behavior`,
`formatComplex_contract`.

**`gorand.x` (`GoRand`) (6):** `rand_seed_contract`, `draw_bit_contract`,
`int31n_contract`, `zipfHinv_H`, `newZipf_fields`, `readByte_contract`.

## Key laws

- **Structural list update and swap (`GoSort`):** `setAt_length` preserves
  list length; `get?_setAt_self`/`get?_setAt_ne` give self and other-index
  read-back; `swapAt?_spec` proves on a successful `swapAt? l i j = some l'`
  that length is unchanged, `l'[i]? = l[j]?`, `l'[j]? = l[i]?`, and swapping
  again restores `some l`.
- **Slice/interface wrappers (`GoSort`):** `sliceInterface_contract` proves
  `(sliceInterface lt l).len = l.length` and, for in-range indices,
  `(sliceInterface lt l).less i j = lt l[i] l[j]`; its concrete wrapper
  clauses check int `[3,1,2]` (`less 1 2 = true`, `less 0 1 = false`) and
  string code-point lists (`lexLt [98] [97] = false`, prefix ordering, etc.).
  `reverseInterface_contract` proves length and swap are preserved, every
  comparator query is swapped (`less i j = old.less j i`), and applying
  reverse twice restores comparator queries and length.
- **Heap step and stable order (`GoSort`):** `siftStep_spec` proves for
  `r < high` that the returned root is `< high`, length is preserved, and
  either the result is exactly `(r, l)` or the root strictly advances;
  `siftDownAux_length` proves the fuel-bounded sift-down length equals the
  input length.  `insertStable_sorted` proves insertion into a key-sorted list
  stays key-sorted; `insertStable_filter_spec` gives the filter-by-key law
  (`k = p.key` appends `p`; otherwise filter unchanged); `stableSort_filter`
  proves `filter (keyIs k) (stableSort l) = filter (keyIs k) l` for every
  key, i.e. equal-key records keep input order; `stableSort_sorted` proves
  adjacent keys are nondecreasing.
- **Log header/prefix (`GoLog`):** `header_structure` classifies every flag
  combination: with bits 1,2,4 all clear the header is `[]`; date-only is
  `datePart`; time-only and micro-only are `timePart` (micro includes the
  fractional part and implies time); date+time concatenates date then time;
  bit 32 selects UTC parts else local parts.  `header_examples` computes exact
  bytes for flags 0, 1, 33, 3, 4 with concrete date/time parts, including
  `"2024/03/05 "`, `"1999/12/31 23:59:58 "` and `"23:59:58.765432 "`.
  `logger_accessor_contract` covers constructor fields, setter read-back and
  field preservation, and the default `handle=3`, empty prefix, `flags=3`.
- **Log line/prefix ordering and flow (`GoLog`):**
  `formatLine_prefix_placement` proves prefix-before-header without bit 64,
  header-before-prefix with bit 64 (when prefix nonempty), and omission of an
  empty prefix; `formatLine_newline_contract` proves every line ends in
  `10` and that a message already ending in `10` gets no extra newline.
  `formatLine_order_example` checks exact line bytes for flags 1 vs 65:
  `"M:1999/12/31 hi\n"` vs `"1999/12/31 M:hi\n"`.
  `fatal_panic_effect_contract` links the emitted line to the write callback
  and proves fatal flow code `1` and panic flow message payload.
- **Buffer construction/writes (`GoBytesX`):** `newBuffer_contract` gives
  initial fields/capacity for both constructors; `writeString_contract`
  proves returned count, appended encoded bytes, capacity
  `max old (len + |enc s|)`, capacity sufficient, preserved off/last rune
  size, `lastOp=0`, and length growth; `writeRune_contract` proves the same
  for rune encoding with required capacity `len + 4`, returned width (given
  encoder length equals width), and length growth by width.
- **Buffer reads and string conversion (`GoBytesX`):**
  `readRune_contract` covers end-of-buffer (no change), zero-size decoder
  (no change), and successful decoding (advance `off` by size, `lastOp=2`,
  `lastRuneSize=size`, return rune; bound preserved); `readString_contract`
  proves success returns decoded text and failure returns `[]`, with the
  buffer in both cases advanced to the delimiter scan end with `off=end`,
  `lastOp=1`, `lastRuneSize=0`; `bufferString_spec` returns the decoded
  unread slice on success and `[]` on decode failure; `writeTo_contract`
  returns `len - off`, appends `data.drop off` to `dst`, clears data and resets
  `off`/`lastOp`/`lastRuneSize` while keeping capacity; `specialCase_wrappers`
  proves all three case wrappers map `enc (map s)` on decode success and
  preserve input bytes on decode failure.
- **Numeric parse/format dispatch (`GoStrConv`):** `formatFloat_dispatch`
  proves every verb branch: `e`/`E` use scientific with `precDefault` (E
  upper-cases), empty/`f`/`F` use fixed with `precDefault` (F not uppercased),
  `g`/`G` use the show formatter (G upper-cases), other verbs use the show
  formatter, extra verb characters are ignored, and negative precision maps to
  `6`.  `atoi_spec` and `parseFloat_spec` prove ok passthrough and the exact
  error prefix `"strconv.Atoi: parsing "` / `"strconv.ParseFloat: parsing "`
  with quoted input and underlying message.  `unicodeGuard_spec` proves the
  `0..1114111` guard rejects otherwise and delegates to the predicate on
  `r.toNat` in range.  `appendBool_spec` gives exact true/false bytes and
  lengths; `quoteWrap_contract` proves nonempty, length `esc + 2`, and final
  quote code.
- **Hex and unquoting (`GoStrConv`):** `parseHexN_spec` proves successful
  n-digit hex parsing yields a value `< 16^n` and tail equal to `l.drop n`.
  `unquoteCharAt0_plain` gives non-backslash plain decoding (value, multibyte
  iff code > 127, tail); `unquoteCharAt0_concrete` checks empty input, lone
  backslash, all ten short escapes, unknown escape, `\x41`, short/invalid hex,
  `\u0041`, `\U0001F600` (128512), octal `\377` (255), octal with tail,
  octal > 255 (`\400`), and non-octal octal digit (`\388`);
  `unquoteCharAt0_hex_unicode` generalizes hex/Unicode branches from
  `parseHexN`.  `unquoteCharModel_spec` classifies quote-tail acceptance,
  mismatch error and error pass-through; `unquote_short_mismatch` rejects
  empty/single/mismatched quote inputs; `unquote_backtick_identity` strips
  surrounding backticks; `unquote_plain_roundtrip` proves no-backslash loop
  accumulation and double/single quote roundtrips.
- **Complex numbers (`GoStrConv`):** `parseComplex_special_forms` proves empty
  input error, `i`/`+i` -> `(0,1)`, `-i` -> `(0,-1)`, and real-only
  parse delegation/error propagation; `parseComplex_split_behavior` proves
  concrete split results for `1+2i` (imag token includes sign), `1-2i`,
  `1e+2i` (plus after e is not a split; zero real, full exponent token as
  imag) and `2i`; `formatComplex_contract` proves zero-real parentheses,
  negative imag without leading plus, and nonnegative imag with leading plus.
- **Rand seeding and bit decomposition (`GoRand`):** `rand_seed_contract`
  proves source/seed state assignment, new-rand cache clear, reseed and cache
  clear, and default fields; `draw_bit_contract` proves for `v < 2^63` that
  uint32-from-int63 equals `v / 2^31` and is `< 2^32`, its relation to int31,
  quotient/remainder decomposition of `uint64FromParts`, 64-bit range, and
  float64 numerator/denominator ordering; `int31n_contract` proves zero and
  negative failures with the exact `gorand: Int31n requires n > 0` message,
  `n=1` zero, and for `n=2^k` (`k>=1`) the mask branch returns
  `draw31 &&& (2^k - 1) < 2^k`; `zipfHinv_H` proves `zipfHinv` is a left
  inverse of `zipfH` under log/exp inverse hypotheses and `omq * invq = 1`;
  `newZipf_fields` proves invalid threshold rejection and accepted field
  equations; `readByte_contract` proves extracted bytes are `< 256`, gives
  the mod-8 shift formula, checks `258 -> [2,1]`, and periodicity at indices
  8/9.

## Axiom audit

`#print axioms` was run via a temporary copy under
`C:/Users/ixion/workspace/tmp/` for:

- `GoSort.stableSort_filter` — `[propext, Classical.choice, Quot.sound]`
- `GoSort.sliceInterface_contract` — `[propext, Classical.choice]`
- `GoLog.formatLine_prefix_placement` — `[propext, Classical.choice]`
- `GoBytesX.readRune_contract` — `[propext, Classical.choice, Quot.sound]`
- `GoStrConv.unquoteCharAt0_concrete` — `[propext, Classical.choice]`
- `GoRand.zipfHinv_H` — `[propext, Classical.choice, Quot.sound]`

All results are subsets of `[propext, Classical.choice, Quot.sound]`; no
`sorryAx`, `Lean.ofReduceBool`/`native_decide`, or custom axioms occur.

## Gaps / simplifications (honest)

- **GoSort:** the complete heap-sort loops (`gosort_sort`/`gosort_slice`,
  heap invariant, final sortedness/permutation) are not verified; only the
  single `siftStep` transition/length/advance laws and fuel-bounded length
  preservation are modelled.  Interface/slice operations assume a pure
  comparator and in-range indices; out-of-range swaps return `none` instead
  of modelling the runtime panic.  Scalar helpers (`sort.integers/floats/
  strings`), `gosort_is_sorted` scan, and binary search/find are not
  re-modelled here (binary search/find and insertion sortedness/length/
  membership are in CompatPure).  The stability model uses `Nat` keys and
  records `(key, tag)`, not arbitrary element types, floating-point NaNs or
  total-order assumptions.  Mutable aliasing/slice views and closure identity
  are not modelled.
- **GoLog:** actual wall-clock time (`_runtime_time_wall_ns`), UTC/local
  civil calendar conversion and timezone offsets are abstracted as
  `TimeParts`; `padNum` only formats nonnegative `Nat` values with leading
  zeroes; the runtime `format.padded_integer` implementation itself is not
  re-verified.  `golog_any_string` rendering of arbitrary `any` values,
  actual `io.write_all`, `_runtime_bytes_from_string`, and process
  exit/exception mechanics are abstracted through the write callback and
  `LogFlow` tags; package-level mutable `GOLOG_DEFAULT` mutations are not
  modelled beyond the default record value.  No log "level" exists in this
  module (it uses flag bits); structured logging is not in this source.
- **GoBytesX:** string/byte encoding (`bytes.from_string`/`bytes.to_string`)
  and rune encoding/decoding (`goutf8.encode_rune`/`decode_rune`) are abstract
  `enc`/`dec` parameters; UTF-8 validity, replacement, surrogate and Unicode
  tables are not verified here.  Capacity growth is abstracted as `max cap
  needed` (the doubling policy is covered separately in CompatPure);
  overflow/allocation failure and mutable byte aliasing are not modelled.
  `scanDelim` is used for the read-string state contract; its complete
  boundary characterization, `read_from`/`next` delegation wrappers, reader
  state machine, `read_byte`, unread, peek/truncate and other already-covered
  functions are not re-proved.  `writeToModel` uses `data.drop off` for the
  unread slice and does not model out-of-range slice panics.  Special-case
  Unicode mapping tables/case ranges are abstract map functions.
- **GoStrConv:** `parse.integer`, `parse.float`, `format.integer`,
  `format.scientific`, `format.fixed`, `strings.to_upper`,
  `unicode.is_printable`/`is_graphic`, `gostrconv_quote` and
  `gostrconv_code_to_string` are abstract callbacks/predicates; digit
  scanning, exact `ErrorKind` distinctions (beyond message prefixes) and
  IEEE float/NaN/Inf behavior are not modelled.  `format_float` models branch
  selection with generic formatter callbacks and `prec<0 -> 6`;
  `unicodeGuard` models only the numeric range guard.  `append_escaped_char`
  escaping tables, `append_quote*` families, `append_int/uint/float`,
  `num_error_string`/`num_error_unwrap`, `itoa`/`format_int/uint` wrappers,
  and already-covered `parse_bool`/`parse_int`/`parse_uint`/`range_check`/
  `can_backquote`/`hex_digit`/`code_to_string`/`quoted_prefix` are not
  re-proved here.  `unquote_char_at` is modelled at start index 0 (the
  `unquote` loop applies it to suffix lists); error payloads are reduced to
  `emptyInput`/`invalidSyntax` kinds rather than full error messages.
  `parse_complex`/`format_complex` abstract float parsing/formatting to `Int`
  values and test only zero/sign structure; the source's possible
  negative-index access for empty stripped text is avoided by treating it as
  real-only parse (unmodelled panic edge).  `bit_size` arguments are ignored
  in the abstract float model.
- **GoRand:** the actual PRNG (`random.from_seed`, reseed, next_u63/u64,
  next_below_wide, perm, shuffle) is not verified; `RSource.state : Nat` is
  an abstract state and the explicit-seed contract is pure state assignment.
  Normal/exponential draw math, Float32 casts, `rand_int63`/`rand_int`/
  rejection loops, `intn` dispatch (already in Go2), `rand_perm`/`shuffle`,
  `zipf_uint64` rejection-inversion loop and package-level mutable global
  state are not modelled.  `int31n_contract` covers only the guard edges and
  power-of-two mask branch, not the rejection remainder loop.
  `float64Parts` is a numerator/denominator pair rather than IEEE-754
  arithmetic.  `zipfH`/`zipfHinv` use abstract `expL`/`logL` on `Int`;
  `newZipfModel` abstracts the exponential/log-derived `hxm`/`hinv` values
  and uses `Int` division for `oneminusqinv`, so only validation and field
  wiring are proved, not numerical accuracy.  `rand_read` models only the
  per-byte word-shift extraction; the word refill loop count is covered in
  Go2 and full buffer write/aliasing is not modelled.
- **General:** runtime panics/failures (`_runtime_fail`, `_runtime_os_exit`),
  FFI, mutable aliasing, GC, concurrency, OS entropy, and compiler/runtime
  consistency are not modelled; all proofs are pure-functional contracts over
  `Init`.
