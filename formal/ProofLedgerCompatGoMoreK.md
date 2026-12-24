# Proof Ledger: StdlibCompatGoMoreK

**File:** `formal/XDesign/StdlibCompatGoMoreK.lean`
**Namespace:** `XDesign.Stdlib.CompatGoMoreK`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCompatGoMoreK.lean
```
**Check result:** exit 0, no output (no errors, no warnings). The file sets
`linter.defProp`, `linter.unusedVariables` and `linter.unusedSimpArgs` to
`false`.
**Checks:** 24 top-level `theorem` declarations (all named below); no `sorry`,
`admit`, custom `axiom`, `native_decide`, `List.set`, `split_ifs`,
`if_pos`/`if_neg` in code. UTF-8 without BOM, LF line endings, trailing newline.
A temporary copy with `#print axioms` on all 24 theorems reported only subsets
of `[propext, Classical.choice, Quot.sound]`:
- 13 `[propext, Classical.choice, Quot.sound]`
- 3 `[propext, Quot.sound]`
- 6 `[propext]`
- 2 with no axioms
No `sorryAx` or user axioms occurred. Representative results:
- `goquick_equal_reflexive`: `[propext]` (via `simp`)
- `goquick_value_supported_contract`: `[propext, Classical.choice, Quot.sound]`
- `goembed_last_slash_none_iff`: `[propext]`
- `goembed_prefix_spec`: `[propext]`
- `goembed_find_iff`: `[propext]`
- `goembed_file_read_dir`, `goembed_file_read_examples`: no axioms

## Source under proof

- `stdlib/ext/compat-go/goquick.x` (277 lines):
  - `goquick_equal` (120-142): typed `any` equality.
  - `goquick_config_get_max_count` (69-82): max-count resolution.
  - `goquick_value` (186-191): supported kind dispatch.
- `stdlib/ext/compat-go/goembed.x` (283 lines):
  - `goembed_base_name` (87-97), `goembed_parent_name` (99-109).
  - `goembed_is_implied_dir` (64-74), `goembed_find` (76-85).
  - `goembed_file_read` (262-279): offset/max_bytes slice read.

## Model conventions and simplifications

- `GQVal` is an inductive model of the five scalar `any` kinds (`int`, `str`,
  `boolean`, `float`, `char`) plus `other`. `gQEqual` compares matching scalar
  kinds by `==`, returns `false` for any mixed scalar/scalar and scalar/other
  pair (matching the source's `a is T or b is T` fallthrough guards), and
  compares `other` values by their `List Nat` payload (standing in for the
  source's `goquick_any_string` fallback).
- `gQGetMaxCount` takes `(maxCount : Nat, scalePos : Bool, scaled : Nat)`
  representing `max_count`, whether `max_count_scale > 0`, and the truncated
  `max_count_scale * 100.0` integer value; it mirrors the source branch order.
- `gQContains`/`gQSupportedKinds` model `goquick_value`'s supported-kind table
  with the exact 17 kind names.
- `GoEmbedMoreK` models strings as code-point lists; `gELastSlash` is the
  last index of `/` (47); `gEBaseName`/`gEParentName` drop/take around it.
  `gEPrefix`/`gEAnyPrefix` implement `strings.starts_with`/entry scan for
  implied directories; `gEFindName` returns the first matching entry name.
- `gEFileRead` mirrors `goembed_file_read`'s bounds checks and slice result:
  early `([] , offset)` when `offset ≥ data.length` or `maxBytes = 0`, else
  `((data.drop offset).take maxBytes, offset + part.length)`.
  `gEFileReadChecked` adds the `is_dir` error guard as `none`.

## Theorems

### `GoQuickMoreK` (10)

- `goquick_equal_reflexive`, `goquick_equal_examples`.
- `goquick_max_count_positive`, `goquick_max_count_default`,
  `goquick_max_count_scaled_pos`, `goquick_max_count_scaled_zero`,
  `goquick_max_count_examples`.
- `goquick_contains_iff`, `goquick_value_supported_contract`,
  `goquick_value_supported_examples`.

### `GoEmbedMoreK` (14)

- `goembed_last_slash_none_iff`, `goembed_base_parent_no_slash`,
  `goembed_base_name_examples`, `goembed_parent_name_examples`.
- `goembed_prefix_spec`, `goembed_any_prefix_contract`,
  `goembed_is_implied_dir_iff`, `goembed_is_implied_dir_examples`.
- `goembed_find_iff`, `goembed_find_examples`.
- `goembed_file_read_zero_or_past`, `goembed_file_read_dir`,
  `goembed_file_read_not_dir`, `goembed_file_read_examples`.

## Honest gaps

- `goquick`: `goquick_equal_symmetric`/transitivity is not proved (only
  reflexivity and concrete cases); `goquick_any_string`/`goquick_values_string`
  formatting, error strings, `goquick_generator_generate`,
  `goquick_config_get_rand`, `goquick_value_default` (randomized values),
  `goquick_check`/`check_equal` multi-iteration loops and `any` runtime type
  descriptors are not modelled. `gQGetMaxCount` abstracts float truncation
  into `(scalePos, scaled)`.
- `goembed`: `goembed_new` validation/panic, `goembed_entry`/`dir`,
  `goembed_error`, `goembed_fs_open`/`read_file`/`read_dir`, directory-entry
  construction/child-name collection, file-open state and `file_close` are not
  modelled. `gEFindName` tracks only names (not `GoEmbedEntry` data/dir
  flags); `gEFileRead` models byte data as `List Nat` and does not model
  negative `max_bytes` (source `<= 0` branch is represented by `maxBytes = 0`
  only; negative integers are outside the `Nat` model).
- Axioms: every theorem is an ordinary kernel proof; the `#print axioms` sweep
  found only subsets of `[propext, Classical.choice, Quot.sound]`, with no
  `sorryAx` or user axioms.
