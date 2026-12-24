# Proof Ledger: StdlibBytesMore

**File:** `formal/XDesign/StdlibBytesMore.lean`
**Namespace:** `XDesign.Stdlib.BytesMore` (opens `XDesign.Stdlib.Bytes`)
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibBytesMore.lean
```
**Check result:** exit 0, no errors, no warnings. 50 `theorem` declarations; no
`sorry`, `admit`, custom `axiom`, or `native_decide`. `#print axioms` on ten
representative theorems (`findSub_some_iff_min`, `findSub_none_iff`,
`bcompare_trans_lt`, `bcompare_eq_zero_iff`, `bcompare_prefix_cancel`,
`cutPrefix_some_decomp`, `countSub_zero_iff`, `countSub_mul_le`,
`toLower_idempotent`, `bjoin_length`) reports only subsets of
`[propext, Classical.choice, Quot.sound]` (`findSub_none_iff` and
`bcompare_prefix_cancel` use `[propext]` alone; all others use
`[propext, Classical.choice, Quot.sound]`).

## Source under proof

`stdlib/core/data/bytes.x` (module `bytes`, 854 lines), deepening the partial
model in `formal/XDesign/StdlibBytes.lean` (78 theorems, namespace
`XDesign.Stdlib.Bytes`). Functions covered here:

- `bytes_find` (lines 73–100): nested-loop search with empty-needle early
  return, `needle_length > data_length` early return, and `limit = length -
  needle_length`. Model: `matchAt`/`findSub` from `StdlibBytes.lean`; new
  proofs give completeness and minimality.
- `bytes_compare` (lines 118–144): common-prefix loop returning `-1`/`1` on
  the first differing byte, then comparing lengths. Model: `bcompare`.
- `bytes_count` (lines 388–408): empty needle returns `length + 1`; otherwise
  greedy non-overlapping occurrences via `bytes_internal_find_from` starting at
  `position + needle_length`. Model: `countGo`/`countSub`.
- `bytes_join` (lines 560–571): separator between items. Definition `bjoin`
  already exists in `StdlibBytes.lean` without laws; new laws proved here.
- `bytes_contains` (lines 187–193): `bytes_find` returns `some`/`none`.
  Model: `(findSub data needle).isSome`.
- `bytes_starts_with` / `bytes_ends_with` (lines 164–185) and
  `bytes_cut_prefix` (lines 440–445): model `endsWith`, `cutPrefix`.
- `bytes_trim_left_func` / `bytes_trim_right_func` (lines 525–541),
  `bytes_trim_space` (lines 512–523), `bytes_internal_space` (lines 508–510):
  model `trimLeft`, `trimRight`, `trimSpace`, `isSpaceByte`.
- `bytes_equal_fold` (lines 745–762), `bytes_to_lower` (lines 764–775),
  `bytes_to_upper` (lines 777–788): model `beqFold`, `toLowerBytes`,
  `toUpperBytes` via ASCII byte maps `foldAscii`/`upperAscii`.

## Model conventions and assumptions

- Conventions from `StdlibBytes.lean` are inherited: byte lists are `List Nat`,
  indices are `Nat`, mutating buffer capacity/panics/FFI/GC/NUL termination are
  abstracted away.  Derived helpers operate directly on their byte-list payload.
- `bcompare : List Nat → List Nat → Int` mirrors the common-prefix loop by
  structural recursion: `[] vs y::ys → -1`, `x::xs vs [] → 1`, equal heads
  recurse, `x < y → -1`, `x > y → 1`.  Outputs are restricted to `-1, 0, 1`.
- `countSub needle data`: for `needle = []` it is `data.length + 1`.  For
  nonempty `needle`, `countGo needle fuel data` searches with `findSub`, then
  recurses on `data.drop (i + needle.length)` with structurally decreasing
  `fuel`; `countSub` supplies `fuel = data.length`.  This is the greedy
  non-overlapping count matching the X `start = position + needle_length` loop;
  `bytes_internal_find_from(data, needle, start)` is modelled as `findSub` on
  the suffix starting at `start` (argument shift, no separate `findFrom`
  function is defined).
- `trimLeft p` drops leading bytes satisfying `p`; `trimRight p l` is
  `(trimLeft p l.reverse).reverse`; `trimSpace l` is `trimRight isSpaceByte
  (trimLeft isSpaceByte l)` with `isSpaceByte` true for 32, 9, 10, 11, 12, 13
  (exactly `bytes_internal_space`).  Predicates are `Nat → Bool`.
- `endsWith data suffix` is `startsWith data.reverse suffix.reverse`
  (equivalent to the tail-comparison loop); `cutPrefix data pre` returns
  `some (data.drop pre.length)` when `startsWith data pre` and `none`
  otherwise.
- `foldAscii` maps 65..90 to `+32`; `upperAscii` maps 97..122 to `-32`;
  `toLowerBytes`/`toUpperBytes` map these over the list; `beqFold a b` is
  `beq (a.map foldAscii) (b.map foldAscii)` using the base `beq` model.
- `bjoin sep xs` is the base-model join with `[] → []`, `[x] → x`,
  `x :: rest → x ++ sep ++ bjoin sep rest` (no trailing separator).

## Theorem list (50)

**`bytes_find` completeness/minimality (11):** `matchAt_nil_needle`,
`matchAt_zero_cons`, `matchAt_succ_cons`, `findSub_cons_eq`,
`findSub_none_iff`, `findSub_some_match`, `findSub_minimal`,
`findSub_some_iff_min`, `findSub_some_of_match`, `findSub_some_le_of_match`,
`findSub_none_of_length_gt`.

**`bytes_compare` ordering laws (18):** `bcompare_nil_nil`,
`bcompare_nil_cons`, `bcompare_cons_nil`, `bcompare_cons_cons`,
`bcompare_cons_neg_iff`, `bcompare_cons_pos_iff`,
`bcompare_cons_zero_iff`, `bcompare_self`, `bcompare_eq_zero_iff`,
`bcompare_eq_zero_iff_beq`, `bcompare_antisymm`, `bcompare_trichotomy`,
`bcompare_trans_neg`, `bcompare_trans_lt`, `bcompare_lt_iff_gt_swap`,
`bcompare_lt_irrefl`, `bcompare_prefix_cancel`, `bcompare_prefix_lt`.

**Derived: join, containment, ASCII case folding (8):** `bjoin_length`,
`bjoin_bytes_lt`, `containsSub_true_iff`, `beqFold_true_iff`,
`toLower_length`, `toLower_idempotent`, `toLower_toUpper`,
`toUpper_toLower`.

**Derived: trim / ends-with / cut-prefix (9):** `trimLeft_length_le`,
`trimLeft_subset`, `trimLeft_idempotent`, `trimRight_length_le`,
`trimSpace_length_le`, `endsWith_true_iff`, `cutPrefix_some_iff`,
`cutPrefix_some_decomp`, `cutPrefix_length`.

**Derived: `bytes_count` (4):** `countSub_empty_needle`,
`countSub_zero_iff`, `countSub_pos_iff`, `countSub_mul_le`.

## Key laws

- **Search completeness and minimality:** `findSub_none_iff` — `findSub data
  needle = none` iff `matchAt data needle pos = false` for every offset.
  `findSub_some_match` / `findSub_minimal` — a returned `some i` is a real match
  and no smaller offset matches.  `findSub_some_iff_min` packages both as an
  exact earliest-match characterization; `findSub_some_of_match` and
  `findSub_some_le_of_match` state completeness (an occurrence at `pos` gives a
  result `i ≤ pos`); `findSub_none_of_length_gt` matches X's early exit when the
  needle is longer than the data.  `containsSub_true_iff` gives the
  `bytes_contains` boolean contract.
- **Lexicographic order:** `bcompare_eq_zero_iff` (`bcompare a b = 0 ↔ a = b`),
  `bcompare_eq_zero_iff_beq` (agrees with the `beq`/`bytes_equal` model),
  `bcompare_self`, `bcompare_antisymm` (`bcompare a b = - bcompare b a`),
  `bcompare_trichotomy` (values lie in `{-1, 0, 1}`), `bcompare_trans_neg` /
  `bcompare_trans_lt` (transitivity of `<`), `bcompare_lt_iff_gt_swap`,
  `bcompare_lt_irrefl`, plus `bcompare_prefix_cancel` (common prefixes cancel)
  and `bcompare_prefix_lt`.  The `bcompare_cons_*_iff` lemmas characterize the
  head-equality/head-order cases used by the order proofs.
- **Join:** `bjoin_length` — exact length
  `sum(map length xs) + (xs.length - 1) * sep.length`; `bjoin_bytes_lt` — byte
  validity (`< 256`) is preserved when separator and every item are valid.
- **Case folding:** `beqFold_true_iff` (folded-map equality);
  `toLower_length`; `toLower_idempotent`; `toLower_toUpper` and
  `toUpper_toLower` (case folding absorbs the opposite conversion:
  lowering after uppering is lowering, and uppering after lowering is uppering).
- **Trim:** `trimLeft_length_le`, `trimLeft_subset` (result is a subsequence of
  the input), `trimLeft_idempotent`, `trimRight_length_le`,
  `trimSpace_length_le`.
- **Ends-with / cut-prefix:** `endsWith_true_iff` (`data = pre ++ suffix`);
  `cutPrefix_some_iff`; `cutPrefix_some_decomp` (a successful cut yields
  `data = prefix ++ rest`); `cutPrefix_length` (remainder no longer than input).
- **Count:** `countSub_empty_needle` (`data.length + 1`, matching lines 390–392);
  `countSub_zero_iff` (zero iff `findSub` finds nothing); `countSub_pos_iff`
  (positive iff some valid offset matches); `countSub_mul_le` (non-overlapping
  bound `count * needle.length ≤ data.length`, which also holds trivially for
  the empty needle since the product is zero).

## Gaps / simplifications (honest)

- `findSub` is the byte-list search model only; it does not model `Buf`
  capacity/indices or panic paths.  `bytes_find`'s early `needle_length >
  data_length` branch is captured by the extensional theorem
  `findSub_none_of_length_gt`, not by separate control-flow modelling.
- `bytes_internal_find_from` (lines 216–249) is not a named Lean definition:
  its `start` offset and negative-clamp behaviour are not modelled.  `countSub`
  uses `findSub` on suffixes and represents the X loop with a structural fuel
  argument; no theorem proves the fuel-invariance/stabilization beyond the
  proven `data.length ≤ fuel` lemmas, and no `bytes_internal_find_from`
  completeness theorem is stated.
- Not modelled from the derived surface: `bytes_last_index_byte`,
  `bytes_last_index`, `bytes_index_byte`, `bytes_index_func`,
  `bytes_last_index_func`, `bytes_contains_func`, `bytes_index_any`,
  `bytes_last_index_any`, `bytes_contains_any`, `bytes_cut`, `bytes_cut_last`,
  `bytes_cut_suffix`, `bytes_trim_prefix`, `bytes_trim_suffix`,
  `bytes_trim_left_set`, `bytes_trim_right_set`, `bytes_trim_set`,
  `bytes_trim_func` (the predicate-based `bytes_trim_left_func` /
  `bytes_trim_right_func` are represented generically by `trimLeft` /
  `trimRight`), `bytes_repeat` (base `brepeat` has length/validity only),
  `bytes_join`'s exact loop stack, `bytes_split*`, `bytes_replace*`,
  `bytes_fields*`, `bytes_lines`, `bytes_to_title`, `bytes_map` iteration,
  `bytes_append_ints`, `bytes_append_byte_times`, `bytes_index_rune` /
  `bytes_contains_rune`.
- Negative integer arguments in X (`index < 0`, `start < 0`, `count = -1`,
  repeat count < 0 with `_runtime_fail`) are outside the `Nat`-indexed model;
  `countSub` corresponds to the unlimited (`count < 0` / `bytes_count`) path,
  not to `timeout`/count-limited split/replace loops.
- `trimLeft`/`trimRight` are generic Bool-predicate models of the func-trim
  loops; `trimSpace` models the space/set loop via `isSpaceByte`, but
  idempotence of `trimRight`/`trimSpace`, subset laws for `trimRight`/
  `trimSpace`, and `trim` composition laws are not separately proved.
- `endsWith` is modelled through `reverse`/`startsWith` rather than the
  right-to-left index loop; symmetry lemmas (`endsWith_nil`, `endsWith_append`)
  and `cutSuffix` are not included.
- Case helpers cover ASCII byte mapping only (`A-Z`/`a-z` ranges as in the X
  loop); `toUpper_length` is not separately stated, and byte-validity
  (`< 256`) preservation theorems for `toLowerBytes`/`toUpperBytes` are not
  stated (though `foldAscii`/`upperAscii` keep bytes `< 256`).
- `bcompare` is proved as an equivalent recursive lexicographic model; no
  theorem directly relates it to loop-index state, and no `bcompare_trans_le`
  or append non-prefix interaction laws are stated beyond
  `bcompare_prefix_cancel`/`bcompare_prefix_lt`.
- `bjoin` laws cover length and byte validity; separator-item membership
  characterization and associativity/identity laws are not included.
- As in `StdlibBytes.lean`: `x_builtin_bytes_*` C runtime bodies, aliasing
  between handles, GC movement, allocation failure/growth policy, FFI, and the
  runtime NUL terminator byte are not modelled.
