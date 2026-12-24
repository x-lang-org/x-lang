# Proof Ledger: StdlibCompatGoMore

**File:** `formal/XDesign/StdlibCompatGoMore.lean`
**Namespace:** `XDesign.Stdlib.CompatGoMore` (subnamespaces `GoFmtSrc`,
`GoStructs`, `GoWeak`, `GoUnique`, `GoExtra`, `GoIter`)
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatGoMore.lean
```
**Check result:** exit 0, no errors and no warnings. **49** `theorem`
declarations; no `sorry`, `admit`, custom `axiom`, or `native_decide`;
no `List.set` or `split_ifs` (conditional proofs use `by_cases` with
`ite_eq_left`/`ite_eq_right`, arithmetic uses `omega`).  `#print axioms` on
eight representative theorems reports only subsets of
`[propext, Classical.choice, Quot.sound]` (details below; temporary checker
file was placed under `C:/Users/ixion/workspace/tmp/` and removed).

Only the two deliverables were created; `formal/XDesign.lean`, existing
`formal/` files and ledgers, and `stdlib/` sources were not modified.

## Source under proof

All six sources are X modules under `stdlib/ext/compat-go/`:

- `gofmtsrc.x` (30 lines) — `gofmtsrc_source` (`gofmtsrc.x:14-30`): decode
  with `bytes.to_string` (`:15`), parse with `goparser.parse_file(0, "", text, 0)`
  (`:17`), wrap AST with `GoAstNode.node_file` (`:19`), print with
  `goprinter.print` (`:20`), convert back with `bytes.from_string` (`:21`);
  parser errors become `invalid_input` with `"format: " + e.message`
  (`:23-25`); decode errors pass through unchanged (`:28`).
- `gostructs.x` (17 lines) — `record GoHostLayout { reserved: integer }`
  (`:11-13`) and `gostructs_host_layout` returning `reserved: 0` (`:15-17`).
- `goweak.x` (34 lines) — `GoWeakPointer { value: any, present: boolean }`
  (`:16-19`), `goweak_make` (`:21-23`), `goweak_pointer_value` (`:25-30`),
  `goweak_pointer_clear` (`:32-34`).  The header (`:1-10`) states that the X
  runtime has no weak references/ephemerons, so this is a strong-retention
  handle with explicit deferred collection.
- `gounique.x` (74 lines) — `GoUniqueHandle` (`:18-20`), `GoUniqueRegistry`
  (`:22-24`), process-wide `GOUNIQUE_REGISTRY` (`:26`), scalar key encoding
  `gounique_key` (`:28-46`: string `:29-31`, integer `:32-34`, boolean
  `:35-37`, character `:38-41`, float `:42-44`, other `:45`),
  `gounique_registry_put` (`:48-50`), `gounique_make` (`:52-70`), and
  `gounique_handle_value` (`:72-74`).
- `goextra.x` (51 lines) — unsafe pointer alias (`:14`),
  `goextra_buffer_available_buffer` (`:16-22`), `goextra_builder_cap`
  (`:24-26`), `goextra_builder_grow` (`:28-33`), `goextra_with_handle`
  (`:35-47`), and `goextra_set_global_random` (`:49-51`).
- `goiter.x` (85 lines) — `GoIterSeq` / `GoIterSeq2` (`:16-22`),
  `goiter_seq`/`goiter_seq2` (`:24-30`), `goiter_items`/`goiter_pairs`
  (`:32-38`), `goiter_empty`/`goiter_empty2` (`:40-46`), `goiter_pull`
  (`:48-67`), and `goiter_pull2` (`:69-85`).

## Model conventions and assumptions

- **Shared strings/bytes:** `List Nat` of code points/bytes; `strC` converts
  Lean string literals to code-point lists.  UTF-8 validation and non-ASCII
  Unicode classes are not modelled.
- **`gofmtsrc.x`:** `fmtSourceModel` takes abstract decode, parse and print
  functions (`Stage`/`FmtOut`).  Decode failure is `.error e` unchanged;
  parse failure is `.error { kind := .invalidInput, message := fmtErrPrefix ++ e.message }`
  with `fmtErrPrefix = strC "format: "`; success is `.ok (print ast)`.  The
  AST is abstracted as `List Nat`; bytes output is modelled as `List Nat`.
  Runtime parser/printer/bytes behaviour and exact formatted bytes are not
  modelled.
- **`gostructs.x`:** `HostLayout.reserved : Int`; `hostLayoutDefault` has
  `reserved := 0`; `hostLayoutIsDefault` is `decide (h.reserved = 0)`.  The
  marker has no modelled runtime or layout effect.
- **`goweak.x`:** `AnyVal` is a tag/payload value; `isAny` is constantly
  `true`, reflecting that `value is any` holds for a value of type `any`.
  `WeakPtr { value : AnyVal, present : Bool }`; `weakMake` sets `present` to
  `isAny v` (true); `weakPointerValue` returns `some value` iff `present` and
  `isAny value`; `weakPointerClear` sets only `present := false`, retaining
  `value` (the deliberate strong-retention divergence).
- **`gounique.x`:** `UniqueVal` has constructors `str`, `intV`, `boolV`,
  `charV`, `floatV`, `other`.  `natDigits n` is the decimal character list
  `(Nat.toDigits 10 n).map Char.toNat`; `digitsValFold` interprets digit
  bytes `48..57` as base 10 and `digitsValFold_natDigits` proves it recovers
  `n`.  `intDigits` prefixes negative values with `'-'` (45) and otherwise
  uses `natDigits n.toNat`.  Keys are `prefixedKey tag payload = tag :: 58 :: payload`
  with ASCII tags `s` (115), `i` (105), `b` (98), `c` (99), `f` (102) and
  bool payloads `"true"`/`"false"`; `other` has no key.  Float payload is
  abstracted through `intDigits`, so only prefix/injectivity laws are claimed
  for floats.  The registry is a functional store `entries : List (key × handle)`
  plus `nextId`; `regLookup` searches left-to-right; `regPut` replaces the
  first equal key or prepends a new entry; `uniqueMake` returns an existing
  handle on hit without changing state, inserts a fresh handle with current
  `nextId` on miss and increments `nextId`, and allocates a fresh uninterned
  handle for `other` while incrementing `nextId` (the model's `id` is
  bookkeeping for handle identity; source `GoUniqueHandle` stores only
  `value`).
- **`goextra.x`:** `bufferAvailableBuffer _` is `[]`, modelling the observable
  zero-length result of `bytes.new(0)`.  `Builder { len, cap }` with
  `builderInv b := b.len ≤ b.cap`; `builderCap b := b.cap`;
  `builderGrow b n` returns `none` for `n < 0` and otherwise
  `some { len := b.len, cap := max b.cap (b.len + n.toNat) }`, abstracting the
  runtime reserve contract as capacity at least `len + n`.  `ExecCmd` models
  `started`, `finished`, `handle`; `withHandle` tests `started = false`, then
  `finished = true`, else returns `.ok handle`, using the exact source error
  messages via `strC`.
- **`goiter.x`:** `PullState α { items, index, stopped }` is the captured
  mutable cursor state of a pull closure; `pullNext` returns `(none, st)` when
  stopped or `items[index]? = none`, otherwise `(some x, {st with index := index+1})`;
  `pullStop` sets `stopped := true`; `pullCollect n st` repeats `next` for up
  to `n` steps.  `goiter_pull2` is represented by the same state machine on
  `List (K × V)` for `GoIterSeq2`; sequence record wrappers are concrete
  records.  Closure allocation, captured-variable aliasing and concurrency are
  not modelled.

## Theorem list (49)

**`gofmtsrc.x` pipeline outcome mapping (5):** `fmtSource_decode_error`,
`fmtSource_parse_error`, `fmtSource_parse_error_prefix`, `fmtSource_ok`,
`fmtSource_ok_iff`.

**`gostructs.x` HostLayout marker (3):** `hostLayoutDefault_reserved`,
`hostLayout_eq_iff_reserved`, `hostLayoutIsDefault_iff`.

**`goweak.x` weak-pointer handle (7):** `weakMake_present`,
`weakPointerValue_make`, `weakPointerValue_clear`,
`weakPointerValue_some_iff`, `weakPointerValue_none_iff`,
`weakPointerClear_idempotent`, `weakPointerClear_value`.

**`gounique.x` decimal keys, injectivity and interning (15):**
`digitsValFold_append`, `digitsValFold_natDigits`, `natDigits_injective`,
`natDigits_head_ge_48`, `intDigits_injective`, `uniqueKey_none_iff`,
`uniqueKey_scalar_injective`, `uniqueKey_cross_ne`, `regLookup_put_same`,
`regLookup_put_ne`, `uniqueMake_other`, `uniqueMake_hit`, `uniqueMake_miss`,
`uniqueMake_miss_preserves`, `uniqueMake_twice_same`.

**`goextra.x` buffer, builder and handle helpers (9):**
`bufferAvailableBuffer_length_zero`, `builderCap_ge_len`,
`builderGrow_negative_rejected`, `builderGrow_some_iff`,
`builderGrow_cap_ge`, `builderGrow_preserves_inv`, `withHandle_not_started`,
`withHandle_finished`, `withHandle_ok_iff`.

**`goiter.x` pull iterator and sequence wrappers (10):** `pullNext_stopped`,
`pullNext_oob_none`, `pullNext_in_bounds`, `pullNext_some_mem`,
`pullStop_next_none`, `pullStop_idempotent`, `pullCollect_from_index`,
`pullCollect_drain`, `pullNext_after_drain_none`, `goiter_wrappers`.

## Key laws

- **Formatting outcomes (`GoFmtSrc`):** `fmtSource_decode_error` preserves a
  decode error unchanged; `fmtSource_parse_error` classifies parse failure as
  `invalidInput` with `"format: "` prefix;
  `fmtSource_parse_error_prefix` gives the prefix decomposition;
  `fmtSource_ok` reduces a successful decode/parse to the printed AST; and
  `fmtSource_ok_iff` characterizes `.ok out` by the existence of decoded
  text, parsed AST and matching print result.
- **Marker uniqueness (`GoStructs`):** the default marker has `reserved = 0`;
  a marker equals the default exactly when its reserved field is zero; and
  `hostLayoutIsDefault` is true exactly on the default record.
- **Weak handle semantics (`GoWeak`):** `weakMake` sets `present = true`;
  `weakPointerValue (weakMake v) = some v`; clearing yields `none`; value
  projection is `some v` iff `present = true` and `value = v`, and `none` iff
  `present = false`; clearing is idempotent and retains the stored value
  (`weakPointerClear_value`, the strong-retention contract).
- **Decimal digit encodings (`GoUnique`):**
  `digitsValFold_append` (fold over append), `digitsValFold_natDigits`
  (digit evaluation recovers the number), `natDigits_injective`,
  `natDigits_head_ge_48` (leading digit is at least ASCII `'0'`), and
  `intDigits_injective` (signed decimal text distinguishes negative,
  nonnegative and magnitudes).
- **Unique keys (`GoUnique`):** `uniqueKey_none_iff` says only `other` has no
  key; `uniqueKey_scalar_injective` proves injectivity for string, integer,
  boolean, character and float scalar kinds (as a five-way conjunction);
  `uniqueKey_cross_ne` shows non-`other` values with different kind tags have
  different keys (prefix bytes distinguish all scalar kinds).
- **Registry and `uniqueMake` (`GoUnique`):** `regLookup_put_same` and
  `regLookup_put_ne` give the lookup-after-put laws; `uniqueMake_hit` returns
  the existing handle and leaves state unchanged; `uniqueMake_miss` returns a
  fresh handle, stores it under the key, and increments `nextId`;
  `uniqueMake_miss_preserves` keeps all other keys unchanged;
  `uniqueMake_other` allocates uninterned fresh handles with incrementing
  `nextId`; `uniqueMake_twice_same` shows a repeated call for the same scalar
  value returns the same handle and state (canonicalization).
- **Builder and handle contracts (`GoExtra`):**
  `bufferAvailableBuffer_length_zero` (observable available buffer is empty);
  `builderCap_ge_len` (capacity dominates length under the invariant);
  `builderGrow_negative_rejected` (negative growth fails);
  `builderGrow_some_iff` characterizes success and the exact resulting
  builder; `builderGrow_cap_ge` proves new capacity is at least both the old
  capacity and `len + n`; `builderGrow_preserves_inv` preserves `len ≤ cap`;
  and `withHandle_not_started` / `withHandle_finished` / `withHandle_ok_iff`
  exactly classify the two `invalid_input` guards and the `ok` case with
  `started = true ∧ finished = false ∧ handle = h`.
- **Iterator state machine (`GoIter`):** stopped state yields
  `(none, st)`; past-the-end yields `(none, st)`; in-bounds yields the element
  at `index` and increments `index`; `pullNext_some_mem` proves yielded
  elements belong to `items` and records field updates; `pullStop_next_none`
  and `pullStop_idempotent` give stop semantics; `pullCollect_from_index`
  proves draining from index `k` yields exactly `items.drop k` with final
  index `items.length`; `pullCollect_drain` is the full-drain roundtrip;
  `pullNext_after_drain_none` shows the drained iterator is exhausted; and
  `goiter_wrappers` records the `seq`/`items`, `seq2`/`pairs`, and
  `empty`/`empty2` constructor roundtrips.

## Axiom audit

`#print axioms` was run on a temporary copy outside the repository for:

- `GoFmtSrc.fmtSource_decode_error` — `[propext, Classical.choice, Quot.sound]`
- `GoFmtSrc.fmtSource_ok_iff` — `[propext, Classical.choice, Quot.sound]`
- `GoWeak.weakPointerValue_some_iff` — no axioms
- `GoUnique.uniqueKey_scalar_injective` — `[propext, Classical.choice, Quot.sound]`
- `GoUnique.uniqueMake_twice_same` — `[propext]`
- `GoExtra.builderGrow_preserves_inv` — `[propext]`
- `GoIter.pullCollect_drain` — `[propext, Classical.choice, Quot.sound]`
- `GoIter.pullNext_some_mem` — `[propext, Classical.choice, Quot.sound]`

All results are subsets of `[propext, Classical.choice, Quot.sound]`; no
`sorryAx`, `Lean.ofReduceBool`/`native_decide`, or custom axioms occur.

## Gaps / simplifications (honest)

- **Formatting pipeline (`gofmtsrc.x`):** the actual `bytes.to_string`,
  `goparser.parse_file`, AST construction, `goprinter.print`, and
  `bytes.from_string` pipeline and exact formatted bytes are not verified;
  only the pure result mapping (decode error pass-through, parse error
  prefix/kind, success iff) is modelled.
- **Host marker (`gostructs.x`):** `GoHostLayout`'s documentation-only
  embedding and any ABI/memory-layout implications are not modelled; the
  model proves only the zero-reserved marker laws.  The `GoUnsafePointer`
  alias in `goextra.x` and `goextra_set_global_random` (`random.from_seed`)
  are not given separate models (external/runtime concerns).
- **Weak pointers (`goweak.x`):** the model is deliberately stronger than
  Go: `clear` retains the stored value and there is no collection, ephemeron,
  finalizer, resurrection, concurrency, or liveness timing.  `value is any`
  is abstracted as constantly true; `any` values are represented by
  tag/payload rather than the full X runtime value hierarchy.
- **Unique/interning (`gounique.x`):** no global mutable process-wide
  registry, thread safety, hash/oracle, or runtime map performance is
  modelled; registry state is functional (state in/out).  Records, lists,
  maps and `Bytes` are intentionally `other` (not interned), matching the
  source, so their `uniqueMake` behavior is only the uninterned allocation
  law.  Float key text is abstracted through an integer payload
  (`intDigits`) and only prefix/injectivity/distinctness laws are claimed;
  actual float formatting, decimal conversion of `integer`/`float` runtime
  values, and character-to-integer code conversion are not verified.
  Registry duplicate-key behavior for states with pre-existing duplicate
  keys is not characterized beyond first-match lookup; handle identity uses a
  model id whereas source `GoUniqueHandle` has only `value`.
- **Builder/handle helpers (`goextra.x`):** `_runtime_builder_capacity`,
  `_runtime_builder_reserve`, and `_runtime_fail` are runtime primitives and
  are not verified; negative `Grow` is modelled as `none` rather than a
  process-failing panic, and actual allocation/copying/capacity growth policy
  is abstracted by `max cap (len + n)`.  `bytes.Buffer.AvailableBuffer`'s
  spare-capacity view is not representable in `Bytes`; only the zero-length
  observable result is modelled.  `goextra_with_handle` models the pure state
  guard and handle forwarding; real OS process handle values, process state
  transitions, and errors are not modelled.  `goextra_set_global_random` is a
  thin wrapper over external `random.from_seed` and is left unmodelled.
- **Iterators (`goiter.x`):** pull closures are modelled as pure state
  transitions; actual closure allocation, captured mutable aliasing, stop/next
  concurrency, iterator error propagation, and `slices` integration
  (`Collect`/`AppendSeq`/`Sorted`) are not modelled.  `goiter_pull2` is
  represented generically on pairs; concrete closure identities and
  re-entrancy are out of scope.
- **General:** runtime panics/errors as process exits, FFI, aliasing, GC,
  and concurrency are not modelled; all proofs are pure-functional contracts
  over `Init`.
