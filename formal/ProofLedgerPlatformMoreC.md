# Proof Ledger: StdlibPlatformMoreC

**File:** `formal/XDesign/StdlibPlatformMoreC.lean`
**Namespace:** `XDesign.Stdlib.PlatformMoreC`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibPlatformMoreC.lean
```
**Check result:** exit 0, no output (no errors, no warnings). The file sets
`linter.defProp`, `linter.unusedVariables` and `linter.unusedSimpArgs` to
`false`.
**Checks:** 47 top-level `theorem` declarations (all named below); no `sorry`,
`admit`, custom `axiom`, `native_decide`, `List.set`, `split_ifs`,
`if_pos`/`if_neg` in code (the header comment only states these are absent).
UTF-8 without BOM, LF line endings, trailing newline. A temporary copy with
`#print axioms` on all 47 theorems reported only subsets of
`[propext, Classical.choice, Quot.sound]`:
- 16 `[propext, Classical.choice, Quot.sound]`
- 1 `[propext, Quot.sound]`
- 18 `[propext]`
- 4 `[propext, Classical.choice]`
- 8 with no axioms
No `sorryAx` or user axioms occurred. Representative results:
- `iofs_has_meta_contract`: `[propext, Quot.sound]`
- `iofs_glob_root_no_slash`: `[propext, Classical.choice]`
- `iofs_mode_perm_le`: `[propext, Classical.choice, Quot.sound]`
- `zigdebug_uleb_decode`: `[propext, Classical.choice, Quot.sound]`
- `zigdebug_write_addr_length`: `[propext]`
- `zigdebug_u8_u16_u32_examples`: no axioms
- `iofs_meta_char_contract`: `[propext]`

## Source under proof

All sources are under `stdlib/`:

- `platform/io/iofs.x` (420 lines):
  - `iofs_valid_path` (26-45): slash path validation, `.` special case,
    leading/trailing slash rejection and segment checks.
  - `iofs_meta_char` (48-50), `iofs_has_meta` (52-60): glob meta-character
    detection for `*`, `?`, `[`.
  - `iofs_normalize_slashes` (63-65): backslash-to-slash replacement.
  - `iofs_glob_root` (67-100): longest literal prefix extraction before the
    first meta segment, stopping before the last segment.
  - `iofs_file_mode_is_dir` (329-331), `iofs_file_mode_is_regular` (333-335),
    `iofs_file_mode_perm` (337-339), `iofs_file_mode_type` (341-343),
    `iofs_file_mode_string` (345-373): mode bit predicates and rendered
    `ls`-style string.
- `ext/debug/zigdebug.x` (988 lines):
  - `zigdebug_expr_append_u8` (153-155), `append_u16` (156-159),
    `append_u32` (160-166): little-endian byte append.
  - `zigdebug_expr_append_uleb` (167-178), `append_sleb` (180-192):
    unsigned/signed LEB128 encoders.
  - `zigdebug_expr_write_*` (194-278): opcode wrappers (opcode/addr/addrx/bra/
    breg/bregx/call/call_ref/const/const_type/constx/convert/deref_size/
    deref_type/entry_value/fbreg/implicit_value/literal).

## Model conventions and simplifications

- `IofsPolicy` uses `List Nat` code-point strings (`strC` converts literals);
  the source's mutable string builder, `strings.split` and `strings.replace`
  are modelled by structural list functions `gSplitSlash`, `gAllGood`,
  `gIofsNormalize`.
- `gIofsValidPath` mirrors the source statement order: empty -> false,
  literal `.` -> true, leading `/` -> false, trailing `/` -> false, else all
  slash segments must be nonempty and not `.` or `..` (`gBadSegment`).
- `gGlobRootScan` mirrors `iofs_glob_root`'s loop bound (`index < parts - 1`)
  and early stop on a meta segment; `first` tracks the index-0 empty segment
  that sets `absolute`.
- File modes are modelled as `Nat` bitmasks with `&&&` and `<<<`; the source's
  signed 64-bit `integer` domain is restricted to nonnegative masks. The
  13-entry flag prefix is `"dalTLDpSugct?"` (bits 31..19) and the 9-entry
  permission body is `"rwxrwxrwx"` (bits 8..0); `gModePrefix` yields `"-"`
  when no flag bit is set.
- `ZigDebugExprMoreC` models the mutable `DebugExprBuilder.data` as pure
  `List Nat` values. `gZBytesLE count value` emits `count` little-endian base
  256 digits for a `Nat` (matching `(value >> (i*8)) & 255` for nonnegative
  `value`).
- `gZAppendUleb` / `gZAppendSlebNonneg` use structural fuel `v + 1` over
  `gZAppendUlebAux` / `gZAppendSlebAux`; the proofs show the fuel is adequate
  via the invariant `v < n`. `gZAppendUlebDecode` decodes low-group-first
  LEB128 values and also serves as the decoder for the nonnegative SLEB
  subset (`[192,0]` for 64, etc.).
- Wrapper functions `gZWrite*` mirror the source opcode byte and payload
  order; notably `write_bregx` uses a ULEB offset (while `write_breg` uses
  SLEB), matching the source.

## Theorems

### `IofsPolicy` (25)

- Path validation and splitting:
  - `iofs_valid_path_examples` (16 concrete valid/invalid paths including
    `.`, `..`, `...`, `.hidden`, double slash, `.`/`..` segments),
  - `iofs_valid_path_nil` (`gIofsValidPath [] = false`),
  - `iofs_valid_path_leading_slash` (any `47 :: rest` -> false),
  - `gLastCode?_snoc` (`gLastCode? (pre ++ [c]) = some c`),
  - `iofs_valid_path_trailing_slash` (any `pre ++ [47]` -> false),
  - `gBadSegment_contract` (`gBadSegment p = true ↔ p = [] ∨ p = [46] ∨
    p = [46,46]`),
  - `gAllGood_cons`, `gAllGood_nil` (segment-list conjunction),
  - `iofs_split_slash_examples` (splitting `a/b`, empty, `/`, `a/`, `a//b`).
- Meta characters:
  - `iofs_meta_char_contract` (meta iff code 42, 63, 91),
  - `iofs_has_meta_contract` (`gIofsHasMeta cs = true ↔ ∃ c ∈ cs,
    gIofsMetaChar c = true`),
  - `iofs_has_meta_examples`.
- Backslash normalization:
  - `iofs_normalize_slashes_length`,
  - `iofs_normalize_slashes_idempotent`,
  - `iofs_normalize_slashes_no_backslash` (`92 ∉` output),
  - `iofs_normalize_slashes_examples`.
- Glob root:
  - `iofs_glob_root_examples` (relative/absolute/meta/last-segment/empty/
    double-slash quirks including `//a -> /`),
  - `gSplitSlashAux_no_slash`, `iofs_glob_root_no_slash`
    (`47 ∉ s → gGlobRoot s = "."`).
- File modes:
  - `iofs_mode_predicate_examples` (`is_dir`/`is_regular` bit tests),
  - `iofs_mode_bits_examples` (perm/type masks),
  - `iofs_mode_perm_le` (`(mode &&& 511) ≤ 511`),
  - `iofs_mode_string_examples` (`0`, `493 = 0o755`, dir bit, dir+perm,
    sticky/flag combination, all-bits),
  - `gModeRwxChars_length`, `iofs_mode_string_rwx_length` (permission part
    always 9 characters).

### `ZigDebugExprMoreC` (22)

- Little-endian bytes:
  - `zigdebug_bytes_le_length` (length = count),
  - `zigdebug_bytes_le_bounds` (every emitted byte `< 256`),
  - `zigdebug_bytes_le_nil`, `zigdebug_bytes_le_succ` (definitional
    unfolding),
  - `zigdebug_u8_u16_u32_examples`.
- LEB128:
  - `zigdebug_uleb_examples`, `zigdebug_sleb_examples`,
  - `zigdebug_uleb_aux_decode` (`v < n` fuel correctness),
  - `zigdebug_uleb_decode` (round-trip for all `Nat`),
  - `zigdebug_sleb_aux_decode`, `zigdebug_sleb_decode_nonneg` (round-trip
    for nonnegative SLEB values),
  - `zigdebug_uleb_nonempty`, `zigdebug_sleb_nonempty` (output always
    nonempty).
- Wrappers:
  - `zigdebug_write_examples` (all 18 wrappers on representative values),
  - `zigdebug_write_addr_length` (9 bytes), `zigdebug_write_call_length`
    (3), `zigdebug_write_call_ref_length` (5),
    `zigdebug_write_bregx_length` (`1 + len(uleb reg) + len(uleb offset)`),
  - `zigdebug_write_breg_small` (`reg < 32 -> 112 + reg :: sleb offset`),
    `zigdebug_write_breg_large` (`146 :: uleb reg ++ sleb offset`),
  - `zigdebug_write_literal_small` (`< 31 -> 48 + v` as one byte),
    `zigdebug_write_literal_large` (`16 :: uleb v`).

## Honest gaps

- **`iofs.x` remainder:** `iofs_match_path` (delegates to `path.match_style`),
  `iofs_glob`, `iofs_format_file_info`, `iofs_format_dir_entry`,
  `iofs_file_info_to_dir_entry`, `iofs_resolve`, `iofs_sub`, `iofs_sub_path`,
  all `iofs_sub_*`/`iofs_dir_fs_*` filesystem operations, `iofs_localize`,
  `PathError` constructors/strings/timeouts, `iofs_dir_entry_type`,
  `iofs_file_info_*`, `iofs_dir_entry_info*`, and byte-level UTF-8/string
  representation details are not modelled. `iofs_valid_path` general
  characterization is covered by examples and the leading/trailing-slash
  lemmas, not by a full iff theorem over arbitrary segment lists. File-mode
  masks are modelled as unsigned `Nat` bit patterns; negative/signed 64-bit
  values and permission formatting beyond the 22-bit flag+rwx view are not
  modelled.
- **`zigdebug.x` remainder:** negative signed values in
  `zigdebug_expr_append_sleb` (two's-complement arithmetic right shift and
  infinite sign extension), `append_u8/u16/u32` wrap-around for negative
  `integer` values, all other debug structures (configurable trace, coverage,
  safety lock, source locations, symbols, etc.) and mutable builder
  aliasing/aliasing panics are not modelled. ULEB decoder correctness is
  proven only against the fuel-based encoder defined here; the actual Go/zig
  debug expression parser is out of scope. Wrapper semantics beyond opcode
  prefix/byte-length and the listed concrete cases are not modelled.
- **Axioms:** every theorem is an ordinary kernel proof; the `#print axioms`
  sweep found only subsets of `[propext, Classical.choice, Quot.sound]`, with
  no `sorryAx` or user axioms.
