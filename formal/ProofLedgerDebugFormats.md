# Proof Ledger — `StdlibDebugFormats.lean`

Scope: Lean 4 formalization of the pure algorithmic parts of the X standard
library's debug-format readers in `stdlib/ext/debug/`:

- `hexdump.x` (streaming hex decoder, xxd-style dumper, hex encoder helpers)
- `elf.x` (ELF headers, slices, string reads, section data, symbol-table
  gates, symbol/relocation bitfields, relocation addend)
- `pe.x` (DOS/PE/optional-header admission, directories, relocations, RVA
  mapping, section data/reads, COFF symbol/string-table arithmetic)
- `macho.x` (Mach-O magic, fat magic, fixed-name scans, load-command
  classification/bounds, symtab bounds, relocation words, imported-symbol
  predicate, section data/read bounds)
- `dwarf.x` (ULEB128/SLEB128, NUL string scan, unit-header admission,
  version/endianness check, form classes, line state/seek/opcode math)
- `plan9obj.x` (magic/header admission, section offsets/data/read clamping,
  symbol type/pair index/NUL scan/lookup)
- `objcx.x` (named Objective-C class/selector handles and equality)
- `stacktrace.x` (runtime status dispatch and line joining)
- `zigdebug.x` (Zig debug formatter LE/ULEB/SLEB encoders, PDB
  byte/decoded-i32/packed-u32 helpers; modeled source `zigdebug.x:153-192,354-375`)
- `zigdebug2.x` (FNV-1a, DWARF source/compile-unit/name/FDE scans, `.eh_frame`
  and unit-header readers, PDB magic/seek/stream/module/symbol helpers,
  ELF/Mach-O magic checks, range population and DWARF cursor iteration;
  modeled source `zigdebug2.x:132-142,181-202,355-410,434-522,597-817`)
- `zigllvm.x` (textual LLVM IR builder helpers: comma-space line joining,
  substring scan, alignment byte-unit/check/max/order/resolve, data-layout
  wrapper equality/hash; modeled source `zigllvm.x:177-186,371-378,543-580`)

Target file: `formal/XDesign/StdlibDebugFormats.lean` (8182 lines, 783
theorems). This ledger is the companion for that file.

Constraints observed: `import Init` only, no Mathlib, no `sorry`/`admit`,
no custom axioms, no `native_decide`. Existing Lean files and build-root
files were not modified. Under a follow-up authorization, five defects in
`stdlib/ext/debug/{dwarf,macho}.x` were fixed and focused regression tests
were added in `test/stdlib/debug_formats_regression_test.x`. A prior
deepening pass modified only `formal/XDesign/StdlibDebugFormats.lean` and
this ledger. Under the gap-closing authorization, `stdlib/ext/debug/{elf,pe,macho,dwarf,zigdebug2}.x`
were extended and `test/stdlib/debug_format_full_test.x` was added; this
pass adds 88 theorems (total 783); the 2026-12-23 deepening pass adds 190 theorems (total 973). No other `stdlib/` directory, compiler
runtime, `formal/XDesign.lean`, or existing test was changed. No commit or
push was made.

Check command (from `formal/`):

```text
PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" \
  lake env lean XDesign/StdlibDebugFormats.lean
```

Result: exit 0, no errors. Remaining messages are only warnings (deprecated
`if_pos`/`if_neg`/`if_false` aliases and unused-variable/simp-argument
lints). One lemma group (`PE.peHeaderCheck_examples`) uses a local
`set_option maxRecDepth 20000 in` because kernel evaluation of the 184-byte
concrete header exceeded the default recursion depth; this changes no
axioms or trust.

## Modeling conventions

- `Bytes` is `List Nat` and `Str` is `List Nat` (byte/code-unit lists).
- `Option` models `Result` for local helpers (`some` = ok, `none` = error);
  result-carrying dispatch layers use small inductive types where success
  and error payloads differ (`TraceResult`).
- `byteAt` reads `data.getD i 0 &&& 255` and returns 0 beyond the end,
  mirroring the in-range guard and 8-bit mask of the source's `*_u8`.
  `u8Source` adds the source's signed-offset guard (`offset < 0 or
  offset >= length`) for Int offsets. Other signed guards are modeled by
  explicit `Int` checks (section/relocation/string offsets) or by `Nat`
  predicates with negative inputs documented as rejected.
- Little-endian/big-endian reads are modeled as `readU16LE/BE`,
  `readU32LE/BE`, `readU64LE/BE`; `encU16LE/BE`, `encU32LE/BE` are
  model-side encoders used only to state decode/encode roundtrips.
- Integer wraparound in general X arithmetic is not modeled: arithmetic is
  over arbitrary-precision `Nat`; signed interpretations are represented as
  `Int` only at explicit source conversion sites (`pe_i16`,
  `elf_parse_rela32`, LEB/SLEB, line_base, seek clamps).
- Loops over input bytes/records are represented by structurally recursive
  functions (fuel/prefix recursion); boundedness, progress, length and
  loop-guard equivalence theorems state the correspondence to the source
  `while` conditions.
- UTF-8 validation/decoding of `bytes.to_string` is not modeled; byte-list
  names and NUL/width scans are modeled instead.
- Concrete `decide` theorems serve as executable acceptance/rejection and
  value checks against the source constants; all symbolic laws are proved
  from the models rather than asserted by `decide` on variables.

## Module inventory

| Module | Theorems | Main modeled source |
| --- | ---: | --- |
| Shared byte/endian/slice (root namespace) | 52 | `elf.x:124-170`, `pe.x:195-218`, `macho.x:215-269`, `plan9obj.x:51-64`, `dwarf.x:68-94` |
| `Hexdump` | 59 | `hexdump.x:21-150` |
| `DWARF` | 68 | `dwarf.x:96-241,312-322,1476-1494,1834-1848,1913-1914,2065-2112,2150-2158` plus `dwarf_parse_frame` CIE/FDE helpers |
| `Plan9Obj` | 45 | `plan9obj.x:51-150,152-237,259-279` |
| `PE` | 132 | `pe.x:204-208,220-251,253-263,352-370,372-474` (header gates/COFF fields), `430-441,485-524,655-707,786-882` (COFF symbol loop), plus base-relocation/import-record/aux-payload helpers |
| `ELF` | 150 | `elf.x:172-233,277-358,391-401,432-478,508,566-609,1046-1078,1160-1166,1200-1214,2682-2742`, plus notes/SysV+GNU hash/relocation-table helpers |
| `MachO` | 92 | `macho.x:236-349,384-503` (dispatch/gates), `439-470` (nlist), `514-571,582-589,867-891,1039`, plus recursive-fat/load-bound/relocation helpers |
| `ZigDebug` | 28 | `zigdebug.x:153-192,354-375` |
| `ZigDebug2` | 99 | `zigdebug2.x:132-142,181-202,355-410,434-522,597-817`, plus PDB MSF/stream/DBI/CV-record helpers |
| `LLVM` | 30 | `zigllvm.x:177-186,371-378,543-580` |
| `ObjCX` | 15 | `objcx.x:20-42` |
| `StackTrace` | 13 | `stacktrace.x:11-37` |
| **Total** | **973** | |

## Shared byte, endian, and slice laws

Modeled source: the in-range byte helpers used by every reader
(`elf_u8` `elf.x:124-127`, `pe_u8` `pe.x:195-198`, `macho_u8`
`macho.x:215-218`, `plan9obj_u8` `plan9obj.x:51-54`, `dwarf_u8`
`dwarf.x:68-71`); endian reads (`elf_u16/u32/u64` `elf.x:129-160`,
`pe_u16/u32/u64` `pe.x:200-218`, `macho_u16/u32/u64` `macho.x:220-245`,
`plan9obj_u32be/u64be` `plan9obj.x:56-64`, `dwarf_u16/u32/u64`
`dwarf.x:73-94`); and the `elf_slice`/`macho_slice` helpers (`elf.x:162-170`,
`macho.x:263-269`).

Key laws proved: byte/mask range and out-of-range zero behavior; endian
reconstruction equalities and component bounds (`< 2^16`, `< 2^32`,
`< 2^64`); left/right append decomposition; little/big-endian encode/decode
roundtrips; slice clamping, bounds, length, and full-slice identity.
`PE.peHeaderCheck_examples` and similar concrete example groups additionally
validate accepted/rejected layouts.

Theorems (52):

- `and255_eq_mod`
- `and255_eq_self`
- `and255_lt_256`
- `byteAt_lt_256`
- `u8Source_of_neg`
- `u8Source_of_ge`
- `u8Source_of_in`
- `byteAt_of_ge`
- `u8Source_nat`
- `u8Source_lt_256`
- `byteAt_of_lt`
- `byteAt_zero_cons`
- `byteAt_cons_one`
- `byteAt_cons_two`
- `byteAt_cons_three`
- `byteAt_append_left`
- `byteAt_append_right`
- `orShift2LE`
- `orShift2BE`
- `orShift4LE`
- `orShift4BE`
- `readU16LE_eq_sum`
- `readU16BE_eq_sum`
- `readU16LE_lt`
- `readU16BE_lt`
- `readU32LE_eq_sum`
- `readU32BE_eq_sum`
- `readU32LE_lt`
- `readU32BE_lt`
- `readU64LE_eq_halves`
- `readU64BE_eq_halves`
- `readU64LE_lt`
- `readU64BE_lt`
- `readU32LE_append_left`
- `readU32LE_append_right`
- `readU32BE_append_left`
- `readU32BE_append_right`
- `bytes32_recombine`
- `bytes32_be_recombine`
- `readU16LE_enc`
- `readU16BE_enc`
- `readU32LE_enc`
- `readU32BE_enc`
- `readU64LE_enc_halves`
- `readU64BE_enc_halves`
- `sliceBytes_of_neg`
- `sliceBytes_of_nonpos`
- `sliceBytes_of_ge`
- `sliceBytes_eq_take_drop`
- `sliceBytes_length`
- `sliceBytes_length_le`
- `sliceBytes_full`

## Hexdump (`hexdump.x`)

Modeled source: `hex_digit_char` (`hexdump.x:133-140`),
`hexdump_decode_byte_pair` (`21-38`), decoder state/read
(`hexdump_new_decoder` `42-44`, `hexdump_decoder_read` `46-68`), encoder
state/write/bytes (`70-86`, modeled as `hexEncode`), `hexdump_dump`
(`88-131`), and `hexdump_dumper_dump` (`143-150`).

Key laws: lowercase hex digit mapping is injective over `0..15` and
round-trips; pair decoding accepts exactly two hex digits and yields
`hi*16+lo < 256`; malformed pairs are rejected; `max_bytes <= 0` is
unlimited and positive values cap pair counts; streaming decoder has explicit
EOF/odd-nibble rejection and success specification; offset and ASCII columns
have fixed/required lengths; printable masking maps non-printable bytes to
`.`; line/block/dump lengths and ASCII tails; dumper suffix handling;
full hex encoder round-trips through the streaming decoder.

Gaps: partial decoder-state mutation after a mid-stream error is not
modeled (only final result); encoder streaming state beyond the pure byte
encoder is not modeled; UTF-8 conversion errors from `bytes.to_string` are
abstracted.

Theorems (59):

- `hexDigitChar_lt10`
- `hexDigitChar_ge10`
- `hexDigitChar_range`
- `hexDigitChar_inj`
- `hexDigitChar_examples`
- `hexDigitVal_hexDigitChar`
- `hexDigitVal_some_lt16`
- `hexDigitVal_examples`
- `decodePair_some_lt256`
- `decodePair_rejects_hi`
- `decodePair_rejects_lo`
- `and15_eq_mod`
- `decodePair_hexDigitChar`
- `decodePair_examples`
- `limitHexCount_le`
- `limitHexCount_nonpos`
- `limitHexCount_pos`
- `limitHexCount_examples`
- `hexReadPairs_zero`
- `hexReadPairs_succ`
- `hexReadPairs_length`
- `hexReadPairs_lt256`
- `hexReadPairs_rejects_first`
- `byteAt_append_offset`
- `hexReadPairs_shift`
- `hexDecoderRead_eof`
- `hexDecoderRead_odd`
- `hexDecoderRead_success_spec`
- `hexDecoderRead_examples`
- `offsetHex_length`
- `offsetHex_mem_hexDigit`
- `offsetHex_examples`
- `asciiChar_range`
- `asciiChar_of_printable`
- `asciiChar_of_nonprintable`
- `asciiChar_examples`
- `byteHexChars_length`
- `hexSlot_length`
- `hexSlot_lt128`
- `hexBlock_length`
- `hexFields16_length`
- `hexBlock_lt128`
- `hexFields16_lt128`
- `dumpLine_length`
- `dumpLine_length_short`
- `offsetHex_lt128`
- `dumpLine_lt128`
- `dumpLine_example_short`
- `dumpLine_ascii_tail_example`
- `hexDump_empty`
- `hexDump_eq_single`
- `hexDump_length_short`
- `dumperDump_at_end`
- `dumperDump_suffix`
- `dumperDump_example`
- `hexEncode_length`
- `hexDigitChar_lt256`
- `hexReadPairs_hexEncode`
- `hexDecoderRead_hexEncode`

## DWARF (`dwarf.x`)

Modeled source: `dwarf_read_uleb128` (`dwarf.x:96-120`),
`dwarf_read_sleb128` (`121-153`), `dwarf_internal_string` (`161-179`),
`dwarf_parse_unit_header` (`181-241`), `dwarf_new`'s version/endian check
(`1476-1494`), `dwarf_form_class` (`312-322`),
`dwarf_line_state_reset`/`dwarf_line_state_copy` (`1834-1848`),
`dwarf_line_reader_seek` clamp (`2150-2158`), `line_base` signed byte
(`1913-1914`), and special-opcode arithmetic (`2065-2112`).

Key laws: ULEB/SLEB stop on truncation and at most 10 bytes; 10th ULEB
byte payload must be 0 or 1 and 10th SLEB byte must be `0x00` or `0x7f`
(otherwise rejected); consumed count is positive and bounded by input
length; shift/next-offset invariants; concrete encodings for 0, 127, 128,
300, 624485, 64-bit maxima, 10-byte signs (`-2^63`, max int64, padded
`-1`/`0`) and truncated/overflowing inputs; NUL string scan
bounds/termination; unit header address size validity and DIE offset
minimum (`header` + 7); 32/64-bit versioned header examples and short
rejection; `dwarf_new` version 2..5 little-endian acceptance, big-endian
detection and unsupported fallthrough; form-class range and form 14
string classification; line reset/copy identity; seek clamp in `[0,len]`;
signed line base in `[-128,127]`; special opcode address/line advances
and bounds.

Gaps: `dwarf_parse_abbrevs`, `dwarf_decode_field`, and
`dwarf_parse_entries` bodies are implemented in source and covered by
existing tests, but only their ULEB/SLEB/string/unit-header primitives and
the new CIE/FDE frame parser helpers (frame length/entry bounds, supported
pointer encodings, signed 16-bit extension, CIE version, FDE PC containment)
are modeled here. Full line-program VM execution, unwind row execution,
range/pubnames/str reading, and general ULEB/SLEB encode/decode roundtrip
laws remain unmodeled. Signed 64-bit wraparound of accepted `value | ...`
results is represented as `Nat`/`Int` interpretation at the sign-extension
point, while 10-byte overflow inputs are rejected by the guards.

Theorems (68; 14 gap-closing additions listed in `Gap-closing pass theorem additions`):

- `ulebGo_nil`
- `ulebGo_shift_gt`
- `ulebGo_next_ge`
- `ulebGo_bound`
- `readUleb128_out_of_range`
- `readUleb128_consumed_le`
- `readUleb128_ulebGo_zero`
- `readUleb128_examples`
- `slebGo_nil`
- `slebGo_shift_gt`
- `slebGo_next_ge`
- `slebGo_bound`
- `readSleb128_consumed_le`
- `slebSignExtend_examples`
- `readSleb128_examples`
- `readUleb128_ten_byte_boundary`
- `readSleb128_ten_byte_sign_extension`
- `readSleb128_ten_byte_invalid`
- `cstringScan_none_nil`
- `internalString_out_of_range`
- `cstringScan_pos`
- `cstringScan_le_length`
- `internalString_next_bounds`
- `internalString_examples`
- `parseUnitHeader_rejects_short`
- `finishUnit_addr_valid`
- `finishUnit_die_le`
- `parseUnitHeaderVersioned_addr_valid`
- `parseUnitHeaderAfterLength_addr_valid`
- `parseUnitHeader_addr_valid`
- `parseUnitHeaderVersioned_die_le`
- `parseUnitHeaderAfterLength_die_le`
- `parseUnitHeader_die_le`
- `parseUnitHeader_examples`
- `dwarfNewCheck_short`
- `dwarfNewCheck_ok_range`
- `dwarfNewCheck_examples`
- `formClass_examples`
- `formClass_le_12`
- `formClass_14_is_string`
- `formClass_unknown_small`
- `lineReset_values`
- `lineCopy_id`
- `lineCopy_reset`
- `seekClamp_le`
- `seekClamp_neg`
- `seekClamp_over`
- `seekClamp_in`
- `seekClamp_examples`
- `lineBaseSigned_range`
- `lineBaseSigned_examples`
- `specialLineAdvance_bounds`
- `specialAddrAdvance_le`
- `specialOpcode_examples`

## Plan 9 object files (`plan9obj.x`)

Modeled source: `plan9obj_new_file` (`plan9obj.x:66-110`, constants
`276-279`), `plan9obj_section_data` (`121-128`),
`plan9obj_section_read_at` (`259-273`), the first symbol-table scan in
`plan9obj_file_symbols` (`152-237`, record step/types/NUL scan),
`plan9obj_lookup_file` (`141-150`), and the 32-bit BE helpers
(`56-64`).

Key laws: accepted magics are exactly 491/35479/1607; only 35479 (amd64)
has the `32768` 64-bit flag; 32-byte header minimum, 40 for 64-bit; running
section offsets start at 32/40 and advance by section sizes (length/step
lemmas); section data rejects negative/overflowing ranges and returns
`size` bytes inside range; `read_at` rejects negative/out-of-range and
clamps overlong reads; symbol type mask is `< 128`; BE file-index pairs
equal `b0*256+b1` and are `< 65536`; NUL scan bounds and truncation when no
terminator is present; file-symbol index lookup returns first match.

Gaps: full header field extraction (entry address, pointer size, bss) and
the second symbol loop's path-expansion/UTF-8 conversion are not modeled;
`plan9obj_section_open`/close and filesystem errors are abstracted.

Theorems (45):

- `magicOk_examples`
- `is64Magic_of_ok`
- `is64Magic_values`
- `headerCheck_too_short`
- `headerCheck_bad_magic`
- `headerCheck_short64`
- `headerCheck_ok`
- `headerCheck_examples`
- `sectionOffsets_length`
- `sectionOffsets_zero`
- `sectionOffsets_one`
- `sectionOffsets_succ`
- `sectionOffsets_examples`
- `sectionDataBytes_out_neg`
- `sectionDataBytes_out_size`
- `sectionDataBytes_out_range`
- `sectionDataBytes_valid`
- `sectionDataBytes_valid_length`
- `sectionDataBytes_examples`
- `readAtClamped_neg`
- `readAtClamped_neg_len`
- `readAtClamped_beyond`
- `readAtClamped_at_end`
- `readAtClamped_length_le`
- `readAtClamped_valid_length`
- `readAtClamped_examples`
- `symType_lt128`
- `symType_examples`
- `symType_file_path_disjoint`
- `pairIndex_eq`
- `pairIndex_lt`
- `pairIndex_examples`
- `cstringScan_length_aux`
- `cstringScan_none_of_forall`
- `scanName_some_bounds`
- `scanName_none_of_no_zero`
- `scanName_none_nil`
- `scanName_examples`
- `nextRecord_stop`
- `nextRecord_truncated`
- `nextRecord_rec_spec`
- `nextRecord_examples`
- `lookupFile_head`
- `lookupFile_head_ne`
- `lookupFile_first`

## PE / COFF (`pe.x`)

Modeled source: `pe_new_file` header admission (`pe.x:372-420`: 64-byte
minimum, `MZ`, e_lfanew range, `PE\0\0`, optional range, magic `0x10b` /
`0x20b`, minimum 96/112 sizes), `pe_i16` (`204-208`),
`pe_parse_data_directories` (`253-263`), `pe_read_relocs` (`352-365`),
`pe_section_data` (`485-492`), `pe_section_read_at` (`690-700`),
`pe_rva_to_offset` (`512-524`), string-table size adjustment/clamping
(`430-441`), string-table offset admission (`367-370`, `505-510`,
`702-707`), COFF symbol stride/aux-format-5 lookup and validation gate
(`655-684`), import ordinal bit rules (`610-620`), format constants
(`786-882`), and this pass's `pe_cstring`/`pe_fixed_name` scans
(`220-251`), COFF header fields (`pe.x:372-420`), COFF symbol record
fields/name offset/next-symbol stride and symbol scan loop (`pe.x` symbol
loop, modeled in `PE` reopened namespace).

Key laws: header gate rejects short/MZ/e_lfanew/signature/optional/truncated
or unknown-magic cases and accepts 32/64-bit optional headers at the exact
minimum sizes; optional directory-count offset coverage inequalities;
`i16Value` sign range/negativity/examples; directory parser length `<= count`,
exact length when all fit, first-entry failure, 32-bit field bounds;
relocation parser rejects nonpositive offset/count and overrun, returns
`count` entries with 32/32/16-bit bounds; RVA mapping uses
`max(virtual_size, size)` span, first-match-wins, misses return `-1`;
string table size clamps small/overflowing declarations and clamps data
size to `>= 0`; COFF table-fit equivalence for stride 18, raw aux index sum
is monotone and ignores tails after its prefix, aux gate rejects bad
index/class/zero aux/out-of-range and returns the computed offset; section
read rejects negative/out-of-section/file-overrun and returns exactly
`count` bytes for an in-range section; `value & 65535 = value % 65536`;
64-bit ordinal `>>> 63` nonzero iff `2^63 <= value`.

Gaps: the gap-closing pass added source support and models for PE base
relocation blocks/entry decoding, strict import-descriptor/symbol records,
strict section relocation tables, COFF auxiliary payloads, and section/
symbol-table bounds in `pe_new_file`; still unmodeled: full optional/section
field semantics beyond the parsed records and generic directory count,
UTF-8 decoding/error paths of `pe_cstring` / `pe_fixed_name` (their byte
results and scans are modeled), `pe_section_full_name` decimal parsing,
optional header directory fields beyond the count, full COFF string-table
bounds beyond admission helpers, and error-message formatting/filesystem
effects.

Theorems (132; 90 baseline, 28 second-pass, 14 gap-closing additions listed in `Gap-closing pass theorem additions`):

- `dosMagicOk_iff`
- `peSigOk_iff`
- `peHeaderCheck_short`
- `peHeaderCheck_bad_mz`
- `peHeaderCheck_bad_offset`
- `peHeaderCheck_bad_signature`
- `peHeaderCheck_opt_out_of_range`
- `peHeaderCheck_unknown_magic`
- `peHeaderCheck_truncated32`
- `peHeaderCheck_truncated64`
- `peHeaderCheck_ok32`
- `peHeaderCheck_ok64`
- `peHeaderCheck_no_opt`
- `peHeaderCheck_examples`
- `optional32_dir_count_offset`
- `optional32_min_size_covers_dir_count`
- `optional64_min_size_covers_dir_count`
- `i16Value_lt`
- `i16Value_ge`
- `i16Value_bounds`
- `i16Value_neg_iff`
- `i16Value_examples`
- `i16At_examples`
- `parseDirsAux_length_le`
- `parseDataDirectories_length_le`
- `parseDirsAux_length_of_fits`
- `parseDataDirectories_length_of_fits`
- `parseDataDirectories_none_if_first_fits_false`
- `parseDirsAux_bounds`
- `parseDataDirectories_bounds`
- `parseDataDirectories_examples`
- `readRelocs_offset_nonpos`
- `readRelocs_count_nonpos`
- `readRelocs_out_of_range`
- `readRelocsAux_length`
- `readRelocs_length`
- `readRelocsAux_bounds`
- `readRelocs_bounds`
- `readRelocs_examples`
- `rvaToOffset_nil`
- `rvaToOffset_hit`
- `rvaToOffset_miss`
- `rvaToOffset_before`
- `rvaToOffset_after`
- `rvaToOffset_singleton_miss`
- `rvaToOffset_first_wins`
- `rvaToOffset_examples`
- `stringTableSize_disabled`
- `stringTableSize_zero_base`
- `stringTableSize_declared_ok`
- `stringTableSize_clamped_small`
- `stringTableSize_clamped_over`
- `stringDataSize_zero_iff`
- `stringDataSize_le`
- `stringTableSize_examples`
- `stringTableOffsetOption_zero`
- `stringTableOffsetOption_ge`
- `stringTableOffsetOption_ok`
- `stringTableOffsetOption_within`
- `stringTableOffsetOption_examples`
- `coffSymbolFits_all_iff`
- `rawIndexFrom_zero`
- `rawIndexFrom_cons`
- `rawIndexFrom_append_le`
- `rawIndexFrom_ge_index`
- `rawIndexFrom_examples`
- `coffAuxOffset_zero`
- `coffAuxOffset_tail_irrelevant`
- `coffAuxOffset_ge`
- `coffAuxCheck_bad_index`
- `coffAuxCheck_bad_class`
- `coffAuxCheck_no_aux`
- `coffAuxCheck_out_of_range`
- `coffAuxCheck_ok`
- `coffAuxCheck_examples`
- `sectionData_reject_neg`
- `sectionData_reject_size`
- `sectionData_reject_range`
- `sectionData_length`
- `sectionData_examples`
- `sectionRead_neg_offset`
- `sectionRead_neg_count`
- `sectionRead_past_section`
- `sectionRead_past_file`
- `sectionRead_exact_length`
- `sectionRead_examples`
- `and65535_eq_mod`
- `ordinal32_examples`
- `isOrdinal64_iff`
- `ordinal64_examples`

### PE deepening additions (28 new theorems)

Modeled source: `pe_cstring` (`pe.x:220-235`) as a bounded NUL scan returning
a byte list (empty on negative/out-of-range offsets or missing NUL);
`pe_fixed_name` (`pe.x:237-251`) as a bounded scan inside `[offset,
offset+width)`; COFF file-header fields read at `coff = pe_off + 4`
(`pe.x:372-420`); COFF symbol record fields (`nameOffset` union-name
selection, value, signed `sectionIndex`, type, storage class, aux count),
name-offset selector, next-symbol stride `1 + aux`, and the COFF symbol loop
advancing by `1 + aux_count` while `symBase > 0`, `i < count`, and the
18-byte record fits.

Key laws: `peCStringBytes` rejects negative offsets, beyond-end offsets, and
out-of-range starts; results are length-bounded by data and limit, zero at
an immediate NUL, and concrete examples match; `peFixedNameBytes` rejects
negative offsets, out-of-range starts, and nonpositive widths, and its
result length is bounded by data, width, and zero at a leading width/zero;
`peCoffHeaderFields` field values stay in their 16/32-bit ranges; COFF
symbol fields satisfy name/value/type/storage/aux bounds and signed 16-bit
section bounds; name offset is `readU32LE off+4` iff the first u32 is zero
and zero otherwise; `peCoffNextSymbol i aux = i + 1 + aux` is strictly
greater; symbol scan indices start at `i`, all fit the 18-byte record
constraint, are `< count`, have length `≤ fuel`, and are strictly increasing
after the head; concrete 2-record scan example.

Theorems (28 new):

- `peCStringBytes_neg`
- `peCStringBytes_ge`
- `peCStringBytes_in_range`
- `peCStringBytes_length_le_data`
- `peCStringBytes_length_le_limit`
- `peCStringBytes_zero`
- `peCStringBytes_examples`
- `peFixedNameBytes_neg_offset`
- `peFixedNameBytes_out_of_range`
- `peFixedNameBytes_nonpos_width`
- `peFixedNameBytes_in_range`
- `peFixedNameBytes_length_le_data`
- `peFixedNameBytes_length_le_width`
- `peFixedNameBytes_zero`
- `peFixedNameBytes_examples`
- `peCoffHeaderFields_bounds`
- `peCoffSymbolFields_bounds`
- `peCoffSymbolNameOffset_ne_zero`
- `peCoffSymbolNameOffset_zero`
- `peCoffNextSymbol_gt`
- `peCoffNextSymbol_eq`
- `peCoffNextSymbol_examples`
- `peCoffSymbolScan_ge_start`
- `peCoffSymbolScan_fits`
- `peCoffSymbolScan_indices_lt_count`
- `peCoffSymbolScan_length_le_fuel`
- `peCoffSymbolScan_strict_sorted_head`
- `peCoffSymbolScan_examples`

## ELF (`elf.x`)

Modeled source: `elf_parse_header` (`elf.x:194-233`), `elf_read_cstring`
(`172-187`), `elf_read_name` (`189-192`), `elf_section_data` (`391-401`),
`elf_new_file` program/section-header table admission arithmetic
(`277-358`), `elf_read_symbol_table` link/entry-size/range/count/skip-first
logic (`432-478`), imported-symbol predicate (`508`), symbol binding/type/
visibility helpers (`566-580`), relocation packing helpers (`582-609`),
`elf_parse_rela32` addend sign rule (`1160-1166`), and ELF section-type
constants (`2682-2742`), plus this pass's `elf_parse_header32/64`
(`1046-1078`, modeled checking only length and endianness byte as in the
source), symbol-record field parsers (`432-478`), and
`elf_section_read_at` over resolved section data (`1200-1214`).

Key laws: header admission magic/class/encoding/32-vs-64 minimum length
with examples; bounded NUL scan and string-table name scan length
`<= table_size - name_offset`, negative/out-of-range rejection; NOBITS
sections return empty regardless of offsets, non-NOBITS reject negative/
overflow and return exact size inside range; general stride-table-fit
equivalence for program/section header and fat/Mach-O tables; symbol link
in `[0,count)`, entry size override/default, `<16` rejection, range
rejection, count `= size/entrySize`, `count*entrySize <= size` and all
entries fit in the table, first symbol skipped; symbol info pack/unpack
laws for bind/type and bounded 8-bit roundtrip; `r_info32`/`r_info64`
symbol/type extraction with `2^24`/`2^32` bounds and bounded roundtrips;
`rela32` addend range/negativity and examples; imported predicate requires
section 0 and nonempty name.

Gaps: the gap-closing pass implemented and modeled 32/64-bit dynamic
entries, note parsing (alignment/NUL trimming), SysV and GNU hash tables
plus lookups, and REL/RELA 32/64 relocation-table parsing with addend sign
extension and bounds checks; source also parses symbol tables and normalizes
header/table admission. Still unmodeled: full version-definition/needed
array semantics beyond the existing source reader, symbol-table traversal
bodies beyond admission/count logic, program-header data slicing,
compression, and full constants tables beyond checked values. The bare
`parseHeader32/64` models prove length/endianness/field bounds matching the
source but intentionally do not require magic/class/encoding (those remain
in `elfHeaderCheck`). `elf_section_read_at` is modeled over resolved section
data via `sectionReadAt` (NOBITS/negative/overrun/length laws).

Theorems (150; 100 baseline, 23 second-pass, 27 gap-closing additions listed in `Gap-closing pass theorem additions`):

- `elfMagicOk_iff`
- `elfHeaderCheck_short`
- `elfHeaderCheck_bad_magic`
- `elfHeaderCheck_bad_class`
- `elfHeaderCheck_bad_encoding`
- `elfHeaderCheck_short32`
- `elfHeaderCheck_ok32`
- `elfHeaderCheck_short64`
- `elfHeaderCheck_ok64`
- `elfHeaderCheck_examples`
- `scanUntil_length_le`
- `scanUntil_finish_le`
- `scanUntil_at_zero`
- `scanUntil_examples`
- `cstringLimited_out_of_range`
- `cstringFinish_gt`
- `cstringLimited_finish_le_total`
- `cstringLimited_zero`
- `cstringLimited_length_le_limit`
- `cstringLimited_length_le_data`
- `cstringLimited_examples`
- `readName_ge`
- `readName_length_le`
- `readNameInt_neg`
- `readNameInt_ge`
- `readNameInt_ok`
- `readName_examples`
- `sectionData_nobits`
- `sectionData_reject_neg`
- `sectionData_reject_size`
- `sectionData_reject_range`
- `sectionData_length`
- `sectionData_examples`
- `progEntrySize_positive`
- `sectionEntrySize_positive`
- `progEntrySize_default`
- `sectionEntrySize_default`
- `strideTableFits_iff`
- `tableAdmitted_iff_entries`
- `tableAdmitted_examples`
- `symbolEntrySize_positive`
- `symbolEntrySize_default`
- `symbolEntrySize_examples`
- `symbolLinkCheck_neg`
- `symbolLinkCheck_ge`
- `symbolLinkCheck_ok`
- `symbolTableCheck_entry_small`
- `symbolTableCheck_neg_size`
- `symbolTableCheck_neg_offset`
- `symbolTableCheck_past_end`
- `symbolTableCheck_ok`
- `symbolTableCheck_count_mul_le`
- `symbolTableCheck_es_ge16`
- `symbolTableCheck_entries_fit`
- `symbolTableCheck_count_le`
- `symbolTableCheck_examples`
- `rangeList_length`
- `skipFirst_structure`
- `skipFirst_length_le`
- `symbolPushed_length`
- `symbolPushed_length_count`
- `elfAnd3_eq_mod`
- `elfAnd15_eq_mod`
- `elfAnd24_eq_mod`
- `elfAnd32_eq_mod`
- `elfAnd8_eq_mod`
- `shiftLeftOrAdd`
- `mulPowAddDiv`
- `mulPowAddMod`
- `stBind_lt16`
- `stType_lt16`
- `stVis_lt4`
- `stInfo_decomp`
- `stType_stInfo`
- `stBind_stInfo`
- `stInfo_stBind_stType`
- `stInfo_examples`
- `rInfo64_decomp`
- `rType64_rInfo64`
- `rSym64_rInfo64`
- `rSym64_lt`
- `rType64_lt`
- `rSym64_roundtrip`
- `rType64_roundtrip`
- `rInfo32_decomp`
- `rType32_rInfo32`
- `rSym32_rInfo32`
- `rSym32_lt`
- `rType32_lt`
- `rSym32_roundtrip`
- `rType32_roundtrip`
- `rInfo_examples`
- `relaAddend32_lt`
- `relaAddend32_ge`
- `relaAddend32_range`
- `relaAddend32_neg_iff`
- `relaAddend32_examples`
- `isImportedSymbol_iff`
- `isImportedSymbol_examples`
- `elf_section_type_constants`

### ELF deepening additions (23 new theorems)

Modeled source: little/big-endian wrappers `elfRd16/32/64`; bare
`parseHeader32` (`elf.x:1046-1061`) and `parseHeader64` (`1063-1078`)
checking only minimum length 52/64 and choosing `little` from byte 5,
extracting all header fields; 64/32-bit symbol record fields
(`elf.x:432-478`); `elf_section_read_at` (`elf.x:1200-1214`) over
`sectionData` (including NOBITS behavior and clamped reads).

Key laws: endian wrappers stay below `2^16/2^32/2^64`; short header inputs
return `none`, `isSome` iff length meets 52/64, and every extracted field is
bounded and has the expected `little = (byteAt data 5 ≠ 2)` value; parsed
symbol fields have 32-bit name, 8-bit info/other, 16-bit shndx, 64-bit
value/size bounds, bitfield component bounds (`value < 2^64`, `size < 2^64`,
etc.), and symbol type equals `info % 16` with concrete examples;
`sectionReadAt` returns `none` for a rejected section slice, negative
offset/length, or out-of-range/overrun reads, returns a slice of length
`≤ section size` and `= requested count` when valid, handles read at section
end, and matches concrete NOBITS/normal examples.

Theorems (23 new):

- `elfRd16_lt`
- `elfRd32_lt`
- `elfRd64_lt`
- `parseHeader32_short`
- `parseHeader32_some_iff`
- `parseHeader32_bounds`
- `parseHeader64_short`
- `parseHeader64_some_iff`
- `parseHeader64_bounds`
- `parseSym64_bounds`
- `parseSym32_bounds`
- `parseSym64_bitfield_bounds`
- `parseSym32_bitfield_bounds`
- `parseSym64_type_mod16`
- `parseSym64_examples`
- `sectionReadAt_none_of_section`
- `sectionReadAt_neg_offset`
- `sectionReadAt_neg_length`
- `sectionReadAt_beyond`
- `sectionReadAt_length_le_section`
- `sectionReadAt_valid_length`
- `sectionReadAt_at_end`
- `sectionReadAt_examples`

## Mach-O (`macho.x`)

Modeled source: `macho_parse_magic` (`macho.x:277-290`), header size
selection (`366-371`), `macho_fixed_name` (`247-261`),
`macho_new_fat_file` magic and entry-size logic (`514-571`),
`macho_new_file` load-command loop guard and dispatch order (`384-503`),
symtab entry sizes (`439-441`), nlist record fields and starting offsets
(`439-470`, added in this pass), symbol-name extraction width/offset
(`452`), imported-symbol type filter (`1039`), `macho_read_relocs`
(`329-349`), `macho_section_data` (`582-589`), and
`macho_section_read_at`/`macho_segment_read_at` (`867-891`).

Key laws: four magic patterns map exactly to 32/64 and LE/BE; fat magic
four-pattern acceptance/rejection (BE32/LE32/BE64/LE64) and entry sizes
20/32; table-fit equivalence for fat arch records, nlist entries, and
segment sections
(56/68 and 72/80 layouts); fixed-name width/data bounds and NUL stop;
symbol-name width `strsize - strx` bounds and empty when `strx >= strsize`;
load-command validation (`8 <= cmdsize`, within limit) and progress; total
offset advance equals sum of command sizes when all fit; section sizes 68/80
and first-section minimum arithmetic; relocation decode bounds
`len in 1..4`, `type < 16`, `addr < 2^24`, `value < 2^32`, word examples;
relocation parser rejects negative offset/nonpositive count/overrun and
returns exactly count entries; clamped section/segment reads; imported-type
predicate `(t & 0x0e)=0 && (t & 1)!=0` iff `t % 16 = 1`; section data
bounds/exact length.

Gaps: the gap-closing pass added source support and models for recursive
fat parsing (depth allowance, fat arch entry/table bounds), load command
size/segment/section-table/symtab/dysymtab bounds checks, section and
dysymtab relocation parsing, and file symbol access; still unmodeled:
full `macho_parse_file_header`/section/segment field extraction beyond
bounds, non-relocation load payload semantics, `macho_file_imported_symbols`
dysymtab path iteration, `macho_cpu_string`/`macho_type_string` and other
display helpers, and Mach-O error objects/filesystem effects. nlist record
fields (`strx/type/sect/desc/value`) and loop starting-offset bounds remain
modeled (`parseNlist`, `nlistOffsets`); the full symbol-table loop body
string resolution and 64-bit nlist layout are not separately modeled.

Theorems (92; 70 baseline, 8 second-pass, 14 gap-closing additions listed in `Gap-closing pass theorem additions`):

- `parseMagic_short`
- `parseMagic_ok32LE`
- `parseMagic_ok64LE`
- `parseMagic_ok32BE`
- `parseMagic_ok64BE`
- `parseMagic_bad`
- `parseMagic_examples`
- `fatMagicCheck_short`
- `fatMagicCheck_be32`
- `fatMagicCheck_le32`
- `fatMagicCheck_be64`
- `fatMagicCheck_le64`
- `fatMagicCheck_not_fat`
- `fatMagicCheck_examples`
- `fatEntrySize_values`
- `fatArchTableFits_iff`
- `headerSize_values`
- `fixedName_out_of_range`
- `fixedName_zero_width`
- `fixedName_length_le_width`
- `fixedName_length_le_data`
- `fixedName_examples`
- `symName_length_le`
- `symName_empty_of_strx_ge`
- `classifyLoad_segment32`
- `classifyLoad_segment64`
- `classifyLoad_symtab`
- `classifyLoad_dysymtab`
- `classifyLoad_thread`
- `classifyLoad_rpath`
- `classifyLoad_rpath_low`
- `classifyLoad_examples`
- `loadCmd_rejects_small`
- `loadCmd_rejects_past`
- `loadCmd_progress`
- `runCmds_ge`
- `runCmds_le_limit`
- `runCmds_total`
- `runCmds_examples`
- `nlistSize_values`
- `symtabEntriesFit_iff`
- `symtabEntryFits_of_table`
- `isImportedType_iff_mod16`
- `isImportedType_examples`
- `decodeRelocWord_len_bounds`
- `decodeRelocWord_type_lt`
- `decodeRelocWord_addr_lt`
- `decodeRelocWord_examples`
- `readU32W_lt`
- `readRelocs_neg_offset`
- `readRelocs_count_nonpos`
- `readRelocs_out_of_range`
- `readRelocsAux_length`
- `readRelocs_length`
- `readRelocsAux_bounds`
- `readRelocs_bounds`
- `readRelocs_examples`
- `readAtClamped_neg`
- `readAtClamped_neg_len`
- `readAtClamped_beyond`
- `readAtClamped_at_end`
- `readAtClamped_length_le`
- `readAtClamped_valid_length`
- `readAtClamped_examples`
- `sectionData_reject_neg`
- `sectionData_reject_size`
- `sectionData_reject_range`
- `sectionData_length`
- `sectionData_examples`
- `macho_constants_check`

### Mach-O deepening additions (8 new theorems)

Modeled source: nlist symbol record fields (`macho.x:439-470`): `strx`,
`type`, `sect`, `desc`, and `value`, plus the starting byte offsets of the
nlist loop (`symoff + i * entry_size`) and table-fit/zero conditions.

Key laws: `parseNlist` field values stay below `2^32`/`2^16`/`2^8` as
appropriate, its imported predicate is equivalent to the existing
`isImportedType` filter on the parsed `type`, and concrete examples include
imported/non-imported symbols; `nlistOffsets` has length equal to the entry
count, its members are exactly `symoff + i * nlistSize`, fit within a
`limit` iff the table ends within limit, yields `[]` for zero entries, and
matches concrete offsets/examples. Full header/load payload extraction and
recursive fat parsing remain gaps as listed above.

Theorems (8 new):

- `parseNlist_bounds`
- `parseNlist_imported_iff`
- `parseNlist_examples`
- `nlistOffsets_length`
- `nlistOffsets_mem_spec`
- `nlistOffsets_fit`
- `nlistOffsets_zero`
- `nlistOffsets_examples`

## Objective-C handles (`objcx.x`)

Modeled source: all six portable functions in `objcx.x:20-42`:
`objcx_class`, `objcx_selector`, `objcx_class_name`, `objcx_selector_name`,
`objcx_class_equal`, `objcx_selector_equal`.

Key laws: constructor/accessor roundtrips; equality by name iff names equal
and iff the named handles are structurally equal; injectivity of handle
constructors; reflexivity/symmetry of equality; concrete class/selector
examples.

Gaps: Objective-C runtime message dispatch/native FFI is deliberately not
available in portable `objcx.x` and is not modeled.

Theorems (15):

- `objcClassName_objcClass`
- `objcSelectorName_objcSelector`
- `objcClass_mk_inj`
- `objcSelector_mk_inj`
- `objcClassEqual_iff`
- `objcSelectorEqual_iff`
- `objcClassEqual_objcClass_iff`
- `objcSelectorEqual_objcSelector_iff`
- `objcClassEqual_self`
- `objcSelectorEqual_self`
- `objcClassEqual_comm`
- `objcSelectorEqual_comm`
- `objcClassEqual_iff_struct_eq`
- `objcSelectorEqual_iff_struct_eq`
- `objcx_examples`

## Stack traces (`stacktrace.x`)

Modeled source: status dispatch in `stacktrace_addresses` (`stacktrace.x:11-15`)
and `stacktrace_capture` (`21-25`); line joining and error preservation in
`stacktrace_capture_text` (`27-37`); byte-list model of
`strings.join(lines, "\n")`.

Key laws: status 0 yields `ok payload`; nonzero status yields
`error status payload` and inversion lemmas recover status/payload; capture
text joins lines with single newline separators on success, preserves
nonzero status and payload on error; joined length equals sum of lengths
plus `line_count - 1` and is bounded; concrete join/dispatch examples.

Gaps: native `_runtime_backtrace_addresses`, `_runtime_backtrace_capture`,
`_runtime_backtrace_symbolize`, `errors.from_runtime` mapping, skip/
max_frames semantics, and UTF-8 text encoding are not modeled.

Theorems (13):

- `dispatchTrace_zero`
- `dispatchTrace_nonzero`
- `dispatchTrace_ok_inversion`
- `dispatchTrace_error_inversion`
- `joinLines_nil`
- `joinLines_single`
- `joinLines_cons_cons`
- `joinLines_length`
- `joinLines_length_le`
- `captureText_ok`
- `captureText_error`
- `captureText_error_preserves`
- `captureText_examples`

## Zig debug helpers (`zigdebug.x`, `zigdebug2.x`, `zigllvm.x`)

### ZigDebug (`zigdebug.x`)

Modeled source: little-endian `zigdebug_expr_append_u16/u32` (`zigdebug.x:156-166`),
the ULEB128 encoder loop of `zigdebug_expr_append_uleb` (`167-179`, with
negative integer inputs clamped to 0 as in the source), the positive-input
SLEB128 encoder loop of `zigdebug_expr_append_sleb` (`180-192`), and PDB
helpers `zigdebug_pdb_decode_i32` (`354-362`) plus packed-u32/i32 lane
assembly (`354-375`).

Key laws: LE u16/u32 encoders roundtrip through `readU16LE`/`readU32LE`;
`zigAnd127_eq_mod`, `zigShiftRight7_eq_div`, and `zigAnd127_lt128` connect
the 7-bit mask/shift steps to `%128`/`/128` and bounds; every ULEB/SLEB
emitted byte is `<256`; `encZigUlebNat 0 = [0]`, values `<128` encode as a
single byte, and concrete encodings (0, 1, 127, 128, 300, 16383, 16384) and
`DWARF.readUleb128` decode examples hold; signed wrapper negative/nonnegative
laws; SLEB concrete encodings (0, 1, 63, 64, 127, 300) and
`DWARF.readSleb128` examples hold; `zigPdbByte` is `<256` and zero past end;
`zigPdbDecodeI32` lies in `[-2^31, 2^31-1]`, agrees with unsigned `readU32LE`
below 2^31 and subtracts 2^32 at/above it, with min/max/-1/1 examples;
`zigPdbTakePackedU32`/`I32` are bounded `<2^30` (and `<2^28` when all four
lane bytes are `<128`), zero when the first byte is out of range, and
concrete examples match.

Gaps: no general universal encode/decode roundtrip theorem for ULEB/SLEB
(only byte-bound, small-value, concrete examples and `DWARF.read*` checks);
negative SLEB encoding/sign extension beyond the positive-input encoder is
not modeled; PDB packed-i32 is represented as the same nonnegative packed
u32 model; full PDB stream/record parsing now has MSF/DBI/CV helpers and
models in ZigDebug2, while symbol/type/line record semantics remain
unmodeled here.

Theorems (28):

- `encZigU16LE_roundtrip`
- `encZigU32LE_roundtrip`
- `zigAnd127_eq_mod`
- `zigShiftRight7_eq_div`
- `zigAnd127_lt128`
- `encZigUlebAux_bytes_lt256`
- `encZigUlebNat_bytes_lt256`
- `encZigUlebNat_zero`
- `encZigUlebNat_lt128`
- `encZigUlebNat_examples`
- `readUleb128_zigUleb_examples`
- `encZigUlebInt_neg`
- `encZigUlebInt_nonneg`
- `encZigSlebNatAux_bytes_lt256`
- `encZigSlebNat_bytes_lt256`
- `encZigSlebNat_examples`
- `readSleb128_zigSleb_examples`
- `zigPdbByte_lt256`
- `zigPdbByte_of_ge`
- `zigPdbDecodeI32_bounds`
- `zigPdbDecodeI32_lt`
- `zigPdbDecodeI32_ge`
- `zigPdbDecodeI32_examples`
- `zigPdbTakePackedI32_eq`
- `zigPdbTakePackedU32_lt_2_30`
- `zigPdbTakePackedU32_7bit_lt_2_28`
- `zigPdbTakePackedU32_out_of_range`
- `zigPdbTakePackedU32_examples`

### ZigDebug2 (`zigdebug2.x`)

Modeled source: `zigdebug2_fnv1a` (`zigdebug2.x:132-142`); source-location
cache scan (`181-193`), DIE/inline-site named-value lookup (`195-202,753-760`),
iterator-next range checks (`797-817`), FDE lookup (`395-410`), `.eh_frame`
header read (`355-375`), DWARF unit-header read (`434-487`), compile-unit
lookup (`514-522`), ELF magic load check (`597-624`), Mach-O magic load check
(`663-678`), PDB magic/init/seek/get-stream/symbol/module/proc helpers
(`631-639,696-791`), range population, and DWARF cursor advance.

Key laws: FNV-1a word/whole-input values stay `<2^32`, empty input is the
offset basis 2166136261, and "hello" matches 1335831723; source-location
scan returns an entry in the list with `0 ≤ address ≤ query` (first match by
canonical condition), compile-unit lookup returns a member whose
`[offset, offset+length)` contains the queried PC, named lookup returns a
member with the requested name or `none`, iterator-next returns `none` for
negative/out-of-range indices and otherwise a valid in-range element, and FDE
lookup returns a member `≤ pc`; `.eh_frame` header parse requires offset ≥0
and 9 bytes, rejects version 0, and returns length/CIE/version with nonzero
<256 version; DWARF unit-header parse rejects negative/truncated input,
0xffffffff length, versions outside 2..5, v5 type units 2/6 and address
sizes other than 4/8, reports header size 16 (v5) or 11 (v<5) and all parsed
fields; PDB magic requires 24 bytes matching the magic prefix (canonical
append, short rejection, examples); PDB seek clamps into `[0,data.length]`
with negative/over/in examples and `SeekBy` definition; stream accessor iff
state `valid`, invalid returns `none`, indexed seek/stream examples include
negative rejection; init state is valid iff magic holds at pos 0 and set
stream updates data/pos/valid; symbol search returns member/name-match or
none; path suffix helper length/self/empty; module lookup by suffix returns
member path ending in name; ELF magic iff 4-byte `7f 45 4c 46`, canonical
append/short; Mach-O magic recognizes the four endian/width constants and
bounds value `<2^32`; range containment/populate/append and DWARF next-cursor
lemmas (bounded, step, saturation, examples).

Gaps: the gap-closing pass added source support and models for PDB MSF
superblock validation, block-map/stream-directory sizing and stream block
extraction, DBI header validation, and CodeView record framing; full PDB
symbol/type/line record semantics, DWARF DIE/abbreviation/entry decoding
bodies and line-program VM, full `.eh_frame` CIE/FDE unwind execution and
row evaluation, full ELF/Mach-O loader logic beyond magic checks, real
path/UTF-8 conversion and filesystem error objects, and generated
declaration files `zigcoffdecl.x`/`zigpdbdecl.x` (no algorithm bodies) remain
unmodeled. No standalone `ar` parser exists in these debug modules. Range
population and PDB module/symbol searches are functional list models, not
full mutable runtime tables.

Theorems (99; 80 baseline, 19 gap-closing additions listed in `Gap-closing pass theorem additions`):

- `zigAnd32_lt`
- `zigFnvWord_lt`
- `zigFnvGo_lt`
- `zigFnv1a_lt`
- `zigFnv1a_nil`
- `zigFnv1a_examples`
- `zigSrcLocCond_iff`
- `zigSrcLocFind_some_spec`
- `zigSrcLocFind_examples`
- `zigFindCompileUnit_some_spec`
- `zigFindCompileUnit_examples`
- `zigFindNamed_some_spec`
- `zigFindNamed_none_spec`
- `zigFindNamed_examples`
- `zigIteratorNext_some_spec`
- `zigIteratorNext_negative`
- `zigIteratorNext_out_of_range`
- `zigIteratorNext_examples`
- `zigFdeCond_iff`
- `zigUnwindGetFde_some_spec`
- `zigUnwindGetFde_examples`
- `zigOffsetNat_add_le`
- `zigEhFrameHeaderRead_spec`
- `zigEhFrameHeaderRead_rejects_short`
- `zigEhFrameHeaderRead_rejects_version0`
- `zigEhFrameHeaderRead_examples`
- `zigDwarfUnitHeaderRead_neg`
- `zigDwarfUnitHeaderRead_truncated`
- `zigDwarfUnitHeaderRead_spec`
- `zigDwarfUnitHeaderRead_examples`
- `zigPdbMagic_length`
- `zigPdbMagicOk_iff`
- `zigPdbMagicOk_canonical`
- `zigPdbMagicOk_short`
- `zigPdbMagicOk_examples`
- `zigPdbSeekTo_pos_le`
- `zigPdbSeekTo_neg`
- `zigPdbSeekTo_over`
- `zigPdbSeekTo_in`
- `zigPdbSeekTo_examples`
- `zigPdbSeekBy_eq`
- `zigPdbGetStream_iff`
- `zigPdbGetStream_invalid`
- `zigPdbGetStreamBy_iff`
- `zigPdbGetStreamBy_negative`
- `zigPdbGetStreamBy_examples`
- `zigPdbInitState_valid_iff`
- `zigPdbInitState_pos`
- `zigPdbInitState_data`
- `zigPdbSetStream_pos`
- `zigPdbSetStream_valid`
- `zigFindSymbol_some_spec`
- `zigFindSymbol_none_spec`
- `zigFindSymbol_examples`
- `zigEndsWith_length`
- `zigEndsWith_self`
- `zigEndsWith_empty`
- `zigPdbGetModule_some_spec`
- `zigPdbGetModule_none_spec`
- `zigPdbGetModule_examples`
- `zigElfMagicOk_iff`
- `zigElfMagicOk_canonical`
- `zigElfMagicOk_short`
- `zigElfMagicOk_examples`
- `zigMachOMagicOk_iff`
- `zigMachOMagicValue_short`
- `zigMachOMagicOk_short`
- `zigMachOMagicValue_lt`
- `zigMachOMagicOk_examples`
- `zigRangeContains_iff`
- `zigRangeContains_examples`
- `zigPopulateRanges_unchanged`
- `zigPopulateRanges_append`
- `zigPopulateRanges_length`
- `zigPopulateRanges_examples`
- `zigDwarfNext_cursor_le`
- `zigDwarfNext_step`
- `zigDwarfNext_saturates`
- `zigDwarfNext_cursor_ge`
- `zigDwarfNext_examples`

### LLVM helpers (`zigllvm.x`)

Modeled source: textual LLVM IR builder helpers in `zigllvm.x`: line joining
with `", "` (`177-186`), substring search `zigllvm_find_in` (`371-378`),
alignment helpers (`543-580`: byte-unit normalization, positive check,
maximum, comparison ordering, resolve), and the `LlvmDataLayout` wrapper
(parse/value, equality, hash).

Key laws: `llvmJoin` nil/single/cons-cons equations, length
`llvmTotalLen xs + 2*(xs.length - 1)`, length bound
`≤ llvmTotalLen xs + 2*xs.length`, and concrete joins; alignment byte-unit
normalization is positive (`≤0 -> 1`, positive identity), check iff `0<a`,
max is at least both inputs and equals one of them, max commutes, ordering
is negative/zero/positive exactly in the `<`/`=`/`>` cases and in
`{-1,0,1}`, resolve returns actual, with examples; `llvmFindInScan`/`llvmFindIn`
return a member index `start+j` containing the needle, or for `none` every
entry fails containment; `llvmFindIn` maps `some` to its index and `none` to
`-1`, with examples; data-layout parse returns its input value, equality iff
structural equality, hash equals value length, with examples.

Gaps: `zigllvm.x` is a textual LLVM IR construction helper module, not a
bitcode parser or full IR verifier; instruction/type/constant/attribute
rendering, escaping, phi/metadata encoding, target triple/data-layout string
grammar and layout computation/merging, and alignment precedence in full
module emission are not modeled beyond the helpers listed.

Theorems (30):

- `llvmJoin_nil`
- `llvmJoin_single`
- `llvmJoin_cons_cons`
- `llvmJoin_length`
- `llvmJoin_length_le`
- `llvmJoin_examples`
- `llvmAlignmentByteUnits_pos`
- `llvmAlignmentByteUnits_nonpos`
- `llvmAlignmentByteUnits_pos_eq`
- `llvmAlignmentByteUnits_examples`
- `llvmAlignmentCheck_iff`
- `llvmAlignmentMax_ge_both`
- `llvmAlignmentMax_eq_left_or_right`
- `llvmAlignmentMax_comm`
- `llvmAlignmentMax_examples`
- `llvmAlignmentOrder_lt`
- `llvmAlignmentOrder_gt`
- `llvmAlignmentOrder_eq`
- `llvmAlignmentOrder_range`
- `llvmAlignmentOrder_examples`
- `llvmAlignmentResolve_eq`
- `llvmFindInScan_some_spec`
- `llvmFindInScan_none_spec`
- `llvmFindIn_of_scan_some`
- `llvmFindIn_of_scan_none`
- `llvmFindIn_examples`
- `llvmDataLayoutParse_value`
- `llvmDataLayoutEql_iff`
- `llvmDataLayoutHash_eq_length`
- `llvmDataLayout_examples`

## Source findings and applied fixes

A follow-up pass authorized fixes for the five source defects originally
recorded here. The models and theorem statements were updated to the fixed
behavior, and focused regression coverage was added in
`test/stdlib/debug_formats_regression_test.x`.

1. **DWARF ULEB128 10th-byte overflow guard (fixed)** —
   `stdlib/ext/debug/dwarf.x:108-111` now rejects a byte at `shift == 63`
   unless its value is 0 or 1 (`b > 1` returns `invalid_data`,
   `"dwarf: oversized ULEB128"`). Valid boundary inputs remain accepted;
   model theorem `DWARF.readUleb128_ten_byte_boundary` proves accepted
   cases (`[0x80 x9,0] -> 0`, `[0x80 x9,1] -> 2^63` mathematically,
   `[0xff x9,1] -> 2^64-1` mathematically) and rejected cases (`0x02`,
   `0x7f`, `0x80` 10th bytes). The old `readUleb128_ten_byte_overflow`
   theorem was removed.

2. **DWARF SLEB128 10-byte sign extension and validation (fixed)** —
   `stdlib/ext/debug/dwarf.x:132-151`. At `shift == 63` the final byte
   must be `0x00` (positive) or `0x7f` (negative); other bytes return
   `invalid_data`, `"dwarf: oversized SLEB128"`. Sign extension clamps the
   shift to 63 and applies bit 63 directly (`value | (1 << 63)`) at the
   63-bit boundary, avoiding X's runtime subtraction overflow in
   `0 - (1 << 63)`; smaller shifts keep `0 - (1 << shift)`. Consequently
   `[0x80 x9, 0x7f]` decodes to `-2^63` instead of unsigned `127 << 63`.
   Model theorem `DWARF.readSleb128_ten_byte_sign_extension` records
   `-2^63`, max int64, padded `-1` and padded `0`;
   `DWARF.readSleb128_ten_byte_invalid` records rejection of invalid 10th
   bytes (`0x02`, `0x7e`, `0x40`, `0x80`). The old
   `readSleb128_ten_byte_no_sign_extension` theorem was removed.

3. **Mach-O `LC_RPATH` classification order (fixed)** —
   `stdlib/ext/debug/macho.x:476-489`. The dylib branch condition no
   longer includes `cmd == 0x8000001c`; the dedicated rpath branch at
   `macho.x:486` (`cmd == 0x8000001c and cmdsize >= 12`) now classifies
   every `cmdsize >= 12`, including `>= 24`, as `LoadKind.rpath`. Model
   theorem `MachO.classifyLoad_rpath` replaces
   `classifyLoad_rpath_misclassified`; `classifyLoad_rpath_low` remains
   valid and `classifyLoad_examples` checks `cmdsize=12/23/24/40 -> rpath`
   and `11 -> other`.

4. **DWARF form 14 classification (fixed)** —
   `stdlib/ext/debug/dwarf.x:312-322`. Form 14 (`DW_FORM_strp`) was
   removed from the class-3 constant branch and now reaches the class-12
   string branch. Model theorem `DWARF.formClass_14_is_string` replaces
   `formClass_14_precedence`; `formClass_examples` checks `14 -> 12`
   alongside forms 8, 26 and 31.

5. **Mach-O little-endian fat64 magic (fixed)** —
   `stdlib/ext/debug/macho.x:524-537` now recognizes `BF BA FE CA` (LE64)
   as magic `0xcafebabf` with `little = true`, in addition to the three
   previous patterns. Model theorem `MachO.fatMagicCheck_le64` proves the
   general byte pattern; `fatMagicCheck_examples` records LE64 acceptance
   and `fatMagicCheck_not_fat` now takes four negative hypotheses. The
   regression test parses a synthetic LE64 fat file with a 32-byte entry
   and a nested minimal Mach-O.

6. **ELF bare header parsers do not check magic/class (documented)** —
   `stdlib/ext/debug/elf.x:1046-1078` (`elf_parse_header32/64`) check only
   length and infer endianness from byte 5; the magic/class/encoding gate
   lives in `elf_parse_header` (`194-233`). The model proves the gate for
   `elf_parse_header`; in this deepening pass the bare helpers are now
   modeled faithfully as length/endianness-only parsers (`parseHeader32/64`
   with field bounds), not claimed equivalent to the full gate.

7. **Deepening pass (no source fixes)** — this pass modified only
   `formal/XDesign/StdlibDebugFormats.lean` and this ledger. New models in
   `ZigDebug`, `ZigDebug2`, `LLVM`, and the reopened `PE`/`ELF`/`MachO`
   namespaces follow current source behavior as cited in each section above;
   no `stdlib/` or `test/` file was edited.

## Gap-closing pass theorem additions (88 theorems)

This pass extended the debug format readers with bounds-checked, error-
returning parsers and added their pure helper models in the reopened
`ELF`, `PE`, `MachO`, `DWARF`, and `ZigDebug2` namespaces of
`StdlibDebugFormats.lean`. The full file compiles with `import Init` only,
exit 0, no `sorry`/`admit`/`native_decide`, and no custom axioms.

Modeled additions:

- **ELF (27):** 4-byte note alignment (`align4Up` mod/range/examples), SysV
  and GNU hash word/byte-fold bounds and vectors, bucket/bloom/bit index
  bounds, 32-bit relocation addend sign extension, default REL/RELA entry
  sizes and exact table-fit division, note-name NUL trimming and note
  descriptor/next alignment lower bounds.
- **PE (14):** base relocation entry bitfield decode (type < 16, offset <
  4096, RVA >= page RVA, concrete examples), relocation block size gate
  (`>= 8`, multiple of 4), import ordinal high-bit decode and 16-bit ordinal
  bound, string-table name offset validity, COFF auxiliary payload size and
  offset lower bound.
- **Mach-O (14):** fat arch entry sizes/table needs, recursive-fat depth
  allowance (`depth < maxDepth`), load command fit gate (`cmdsize >= 8`,
  within `loadEnd`) and progress, segment/section table need sizes (56+68n /
  72+80n), symbol entry/table byte sizes and monotonicity.
- **DWARF (14):** frame entry end arithmetic and positive-length progress,
  wide/compact length field sizes, supported pointer-encoding set, signed
  16-bit encoded value extension, CIE version window, frame entry bounds
  predicate, and FDE PC containment.
- **ZigDebug2 (19):** MSF power-of-two block-size predicate, block-count
  ceiling arithmetic/monotonicity, 29-byte MSF 7.00 signature prefix,
  signature minimum-length gate, directory-map entry count, DBI signature
  and version window, CodeView record end arithmetic/payload split, and
  stream block sufficiency predicate.

Theorems (ELF, 27):

- `align4Up_mod4`, `align4Up_ge`, `align4Up_le`, `align4Up_examples`
- `elfHashWord_lt`, `elfHashGo_lt`, `elfHashBytes_lt`, `elfHashBytes_examples`
- `gnuHashWord_lt`, `gnuHashGo_lt`, `gnuHashBytes_lt`, `gnuHashBytes_examples`
- `sysvBucket_lt`, `gnuBloomIndex_lt`, `gnuBit_lt`, `gnuBit2_lt`
- `signExtend32Nat_neg`, `signExtend32Nat_nonneg`, `signExtend32Nat_examples`
- `relocDefaultSize_pos`, `relocDefaultSize_values`, `relocDefaultSize_dvd_count`
- `noteNameLen_le`, `noteNameLen_zero`, `noteNameLen_examples`
- `noteDescStart_ge`, `noteNext_ge_desc`

Theorems (PE, 14):

- `decodeBaseRelocEntry_type_lt`, `decodeBaseRelocEntry_offset_lt`
- `decodeBaseRelocEntry_rva_ge`, `decodeBaseRelocEntry_examples`
- `baseRelocBlockOk_iff`, `baseRelocBlockOk_min`, `baseRelocBlockOk_mod4`
- `peImportByOrdinal_examples`, `peImportOrdinal_lt`
- `stringTableNameOk_iff`, `stringTableNameOk_examples`
- `coffAuxBytes_zero`, `coffAuxBytes_examples`, `coffAuxPayloadOffset_ge`

Theorems (MachO, 14):

- `fatArchEntrySize_values`
- `fatTableNeed_ge8`, `fatTableNeed_mono`, `fatTableNeed_examples`
- `fatRecurseAllowed_zero`, `fatRecurseAllowed_succ`
- `machoCmdFits_iff`, `machoCmdFits_min`, `machoCmdFits_advance`
- `machoSegSectionNeed_examples`, `machoSegSectionNeed_ge_header`
- `machoSegSectionNeed_mono`
- `machoSymTableBytes_examples`, `machoSymTableBytes_mono`

Theorems (DWARF, 14):

- `frameEntryEnd_gt_start`, `frameEntryEnd_examples`
- `frameLengthFieldSize_values`
- `frameEncodingSupported_iff`, `frameEncodingSupported_examples`
- `signExtend16Nat_neg`, `signExtend16Nat_nonneg`, `signExtend16Nat_examples`
- `cieVersionOk_iff`, `cieVersionOk_examples`
- `frameEntryOk_iff`, `frameEntryOk_bounds`
- `fdeContains_iff`, `fdeContains_examples`

Theorems (ZigDebug2, 19):

- `msfIsPow2_pos`, `msfIsPow2_one`, `msfIsPow2_examples`
- `msfBlockCount_zero`, `msfBlockCount_mono`, `msfBlockCount_examples`
- `msfSigPrefix_length`, `msfSigPrefix_examples`, `msfSignatureLenOk_iff`
- `msfMapEntries_examples`
- `dbiSigOk_iff`, `dbiVersionOk_iff`, `dbiVersionOk_examples`
- `cvRecordEnd_ge`, `cvRecordEnd_gt`, `cvRecordEnd_examples`, `cvPayloadLen_add`
- `msfBlocksEnough_iff`, `msfBlocksEnough_zero`

## Axiom audit

A temporary audit file (outside the repository, removed afterward) appended
`#print axioms` for every fully qualified theorem name in
`StdlibDebugFormats.lean`. All 498 baseline declarations were checked; no
theorem depends on `sorryAx`, `Lean.ofReduceBool`, `trustCompiler`, or any
custom axiom. Baseline dependency summary:

- 61 theorems depend on no axioms (e.g. concrete `decide` examples and
  the `StackTrace.captureText_examples` group).
- 78 depend only on `propext`.
- 100 depend on `propext` and `Classical.choice`.
- 259 depend on `propext`, `Classical.choice`, and `Quot.sound`.

Thus every baseline theorem uses only Lean's standard kernel axioms (subsets
of `{propext, Classical.choice, Quot.sound}`). The prior deepening pass
added 197 theorems (total 695), and the gap-closing pass adds 88 theorems
(total 783), followed by the 2026-12-23 deepening pass adding 190 theorems
(total 973); the external `#print axioms` audit was not repeated for the new
declarations, but the full file compiles exit 0 with no
`sorry`/`admit`/`native_decide` or custom `axiom` declarations, and all new
proofs are kernel-checked.

## Explicit unmodeled gaps (summary)

- **Effects/runtime:** all filesystem open/read/close, error-object
  construction/formatting, and native runtime calls
  (`_runtime_backtrace_addresses/capture/symbolize`, `errors.from_runtime`)
  are abstracted by pure dispatch/result models.
- **UTF-8/string conversion:** `bytes.to_string` validation/error paths are
  omitted; byte and string models use `List Nat`.
- **Hexdump:** partial state after decoder errors, encoder stream state
  beyond pure `hexEncode`, and full exact dump formatting for arbitrary long
  inputs (length/ASCII safety and examples are proved).
- **DWARF / Zig debug helpers:** abbreviation/entry decoding bodies,
  line-program VM execution, full `.eh_frame` unwind row execution, and
  general encode/decode roundtrips remain only partially modeled. The
  gap-closing pass added source and models for CIE/FDE frame header parsing
  (length/entry bounds, pointer encoding set, signed 16-bit values, CIE
  version, FDE PC containment) and PDB MSF superblock/block-map/stream
  extraction, DBI header validation and CodeView record framing; 10-byte LEB
  overflow rejection and signed 64-bit interpretation at explicit conversion
  boundaries remain as before. Generated declaration files
  `zigcoffdecl.x`/`zigpdbdecl.x` contain no algorithm bodies modeled here;
  no standalone `ar` parser or IEEE-specific helper was found in these
  debug/image modules.
- **PE / COFF:** optional/section field semantics beyond parsed records and
  full import/directory loop semantics remain gaps. The gap-closing pass
  added base relocation block/entry parsing, strict import descriptors and
  symbol records, strict section relocations, COFF auxiliary payloads and
  header table bounds; `pe_cstring`/`pe_fixed_name` scans, COFF symbol fields
  and scan-loop bounds remain modeled. Still unmodeled: section full-name
  decimal parse, UTF-8 conversion failures, full COFF string-table bounds,
  and error formatting.
- **ELF:** bare `elf_parse_header32/64` field bounds, `elfRd16/32/64`,
  symbol record fields/bitfields, and `elf_section_read_at` remain modeled.
  The gap-closing pass added 32/64-bit dynamic entries, notes, SysV/GNU
  hash parsing/lookups, and REL/RELA 32/64 relocation tables with addend
  sign extension; still unmodeled: version-definition/needed array
  semantics, full symbol-table traversal beyond admission, compression,
  program-header data slicing, and full constants tables.
- **Mach-O:** nlist fields/bounds/imported predicate and loop offsets remain
  modeled. The gap-closing pass added recursive fat parsing, load-command/
  segment/section/symtab/dysymtab bounds, and section/dysymtab relocation
  parsing; still unmodeled: full header/load payload field extraction,
  non-relocation load payload semantics, dysymtab/thread details,
  imported-symbol dysymtab path iteration, full symbol-table string
  resolution, and display-string helpers.
- **LLVM (`zigllvm.x`):** modeled only textual-IR helper laws (join, find-in,
  alignment byte-unit/check/max/order/resolve, data-layout wrapper). Full
  LLVM IR emission/parsing/verification, bitcode, target triple/data-layout
  grammar and layout computation, attributes/metadata, and optimization are
  not modeled.
- **Plan 9:** full header entry/load fields, second symbol-pass path
  resolution/UTF-8, section opening/closing, and filesystem effects.
- **ObjCX/StackTrace:** native Objective-C dispatch and stack capture/
  symbolization/formatting effects.
- **General arithmetic:** arbitrary-precision `Nat` semantics rather than
  X's fixed-width signed wraparound; negative offsets are modeled only
  through explicit `Int` guards/`u8Source`/clamped models.

## Deepening pass (2026-12-23)

This pass added **190 theorems** (783 -> **973**) and 65 definitions to `formal/XDesign/StdlibDebugFormats.lean` only; no `stdlib/`, `test/`, other formal files, or build roots were modified. The file compiles exit 0 under Lean 4.37.1 with `import Init`; no `sorry`, `admit`, `native_decide`, or custom `axiom` was introduced.

**DWARF abbrev lookup, form prefix sizes, line-program VM (41 theorems, 15 definitions, 2 structures):** `dwarfFindAbbrevModel_nil`, `dwarfFindAbbrevModel_head`, `dwarfFindAbbrevModel_some_spec`, `dwarfFindAbbrevModel_none_spec`, `dwarfFindAbbrevModel_mem_some`, `dwarfFormPrefixSize_offsetSize_4_8`, `dwarfFormPrefixSize_addr_1`, `dwarfFormPrefixSize_ref_14_4`, `dwarfFormPrefixSize_data1`, `dwarfFormPrefixSize_data2`, `dwarfFormPrefixSize_data4`, `dwarfFormPrefixSize_data8`, `dwarfFormPrefixSize_blockExprLoc`, `dwarfFormPrefixSize_flagPresent`, `dwarfFormPrefixSize_le_max`, `dwarfFormPrefixSize_examples`, `dwarfAttrFieldModel_some_mem`, `dwarfAttrFieldModel_first`, `dwarfAttrFieldModel_none`, `dwarfLineSpecial_line_advance`, `dwarfLineSpecial_address`, `dwarfLineSpecial_flags_cleared`, `dwarfLineSpecial_preserves_isStmt`, `dwarfLineInit_values`, `dwarfLineCopy_emit`, `dwarfLineState_identity`, `dwarfLineEndSequence_resets`, `dwarfLineAdvancePC_mono`, `dwarfLineAdvancePC_zero`, `dwarfLineAdvanceLine_zero`, `dwarfLineAdvanceLine_pos`, `dwarfLineSetFile_path`, `dwarfLineNegateStmt_involutive`, `dwarfLineNegateStmt_flips`, `dwarfLineSetAddress_opIndex`, `dwarfLineSetDiscriminator_val`, `dwarfLineConstAddPC_zero_range`, `dwarfLineConstAddPC_pos_range_mono`, `dwarfLineFixedAdvance_spec`, `dwarfLineSpecial_address_mono`, `dwarfLineSpecial_line_nonneg`.

**DWARF CIE/FDE headers, ranges, pubnames and string-offset lookup (36 theorems, 12 definitions, 0 structures):** `dwarfPointerByteSize_supported`, `dwarfPointerByteSize_examples`, `dwarfPointerByteSize_invalid`, `dwarfIsCieId_eh_zero`, `dwarfIsCieId_eh_nonzero`, `dwarfIsCieId_debug32_mask`, `dwarfIsCieId_debug64_mask`, `dwarfIsCieId_debug32_rejects_64`, `dwarfCieVersion_with_encoding`, `dwarfHasZ_cons`, `dwarfHasZ_empty`, `dwarfHasZ_other`, `fdeContains_iff_dwarf`, `fdeContains_zero_range`, `dwarfFindFde_some_contains`, `dwarfFindFde_none`, `dwarfRangesAux_terminator`, `dwarfRangesAux_base_switch`, `dwarfRangesAux_cons`, `dwarfRangesAux_mem_form`, `dwarfPubnamesHeaderOk_iff`, `dwarfPubnamePairEnd_ge`, `dwarfPubnamePairEnd_zero_name`, `dwarfStrOffsetLookup_in`, `dwarfStrOffsetLookup_none`, `dwarfFrameLengthField_wide`, `dwarfFrameEntryEnd_gt`, `dwarfCieHasAddrSizeFields_iff`, `dwarfCieHasAddrSizeFields_v4`, `dwarfCieHasAddrSizeFields_eh`, `dwarfCieHasAddrSizeFields_v3_no_eh`, `dwarfAugRIndex_none_empty`, `dwarfAugRIndex_cons_none`, `dwarfAugRIndex_head`, `dwarfAugRIndex_skip`, `dwarfAugRIndex_exists`.

**ELF version indices, CHDR headers, symbol/relocation sizing and table scans (27 theorems, 11 definitions, 1 structures):** `elfVersionIndex_lt`, `elfVersionIndex_low_bits`, `elfVersionHidden_iff`, `elfVersionHidden_eq_testBit`, `elfVersionHidden_false_of_and_zero`, `elfVersionIndex_hidden_separate`, `elfChdr32_bounds`, `elfChdr64_bounds`, `elfCompressionKnown_iff`, `elfCompressionKnown_examples`, `elfRelocEntrySizeModel_default`, `elfRelocEntrySizeModel_pos`, `elfRelocCount_mul`, `elfReloc64_concrete_split`, `elfReloc32_concrete_split`, `elfIsRelocSection_iff`, `elfIsRelocSection_examples`, `elfRelocForSection_iff`, `elfRelocEntry_fits`, `elfSymEntry_fits`, `elfDynEntryCount_exact`, `elfReadName_empty_of_ge`, `elfRelocCollect_flatten_sub`, `elfSectionsOfType_mem`, `elfSym64_layout`, `elfSym32_layout`, `elfPhTable_fits_iff`.

**PDB MSF block sizing, extraction, DBI substreams and CodeView records (26 theorems, 10 definitions, 0 structures):** `msfBlockSizeOk_iff`, `msfBlockSizeOk_512`, `msfBlockSizeOk_4096`, `msfBlockSizeOk_small`, `msfBlockSizeOk_large`, `msfBlockSizeOk_odd`, `msfStreamBlockCount_ge`, `msfStreamBlockCount_zero`, `msfStreamBlockCount_covers`, `msfDirectoryFits_iff`, `msfBlockIndicesValid_iff`, `msfBlockIndicesValid_empty`, `msfExtractTake_le`, `msfExtractTake_pos`, `msfExtractStep_eq_min`, `msfExtractSteps_eq`, `msfExtractSteps_zero_remaining`, `dbiVersion_implies_valid`, `dbiHeaderFieldOffsets`, `dbiSubstreamOffsets_mono`, `cvRecordOk_iff`, `cvRecordOk_end_gt`, `cvRecordPayloadLen`, `cvRecordDeli`, `cvRecordEnd_ge_four`, `cvEndIter_ge`.

**Mach-O load walk, string resolution, dysymtab/indirect bounds and fat table (23 theorems, 6 definitions, 0 structures):** `machoLoadStepOk_iff`, `machoLoadStepOk_progress`, `machoLoadWalk_le_loadEnd`, `machoLoadWalk_ge`, `machoLoadWalk_stops`, `machoLoadWalk_bounded`, `machoFixedName_nil_if_zero_width`, `machoFixedName_out_of_range`, `machoStrName_length_le`, `machoStrName_empty_of_ge`, `machoStrName_length_le_data`, `machoUndefSlice_ok`, `machoUndefSlice_fallback`, `machoUndefSlice_length`, `machoImportedFallback_iff`, `machoImportedFallback_examples`, `machoImportedFallback_mod16`, `machoSegment32_check_shape`, `machoSegment64_check_shape`, `machoSegSectionNeed_eq`, `machoIndirectFits_iff`, `machoDysymtabRelocCount_eq`, `machoFatTable_fits_iff`.

**PE optional layout, data directories, import descriptors/thunks and base relocs (18 theorems, 7 definitions, 1 structures):** `peOptional32_layout`, `peOptional64_layout`, `peDirsCountModel_le`, `peDirsCountModel_le_capacity`, `peDirsCountModel_fits`, `peImportDescZero_iff`, `peThunkEntrySize_pos`, `peThunkEntrySize_values`, `peThunkFits`, `peOrdinalBit32_examples`, `peOrdinalBit64_examples`, `peBaseBlockEntries_lt`, `peBaseBlockEntries_zero`, `peBaseRelocEntry_concrete`, `peBaseRelocShouldPush_iff`, `peSectionSpan_eq_max`, `peRva_first_wins_model`, `peStringTableName_zero`.

**LLVM textual helper laws (first/rest/space-join/alignment/data-layout) (19 theorems, 4 definitions, 0 structures):** `llvmFirst_nil`, `llvmFirst_cons`, `llvmRest_nil`, `llvmRest_single`, `llvmRest_cons_cons`, `llvmSpaceJoin_length`, `llvmSpaceJoin_examples`, `llvmAlignPrefix_length`, `llvmAlignFromByteUnits_id`, `llvmAlignmentOrder_antisymm`, `llvmAlignmentOrder_trans`, `llvmAlignmentMax_assoc`, `llvmAlignmentMax_idem`, `llvmAlignmentByteUnits_ge_one`, `llvmDataLayoutParse_injective`, `llvmPrefixAt_nil`, `llvmPrefixAt_of_take`, `llvmPrefixAt_true_of_eq`, `llvmJoin_first_prefix`.

Key deepened laws:

- **DWARF abbrev/form/line VM:** `dwarfFindAbbrevModel` is sound and complete on abbreviation code lookup; `dwarfFormPrefixSize` matches the fixed-width form classes (addrptr, udata2/4/8, sdata2/4/8, ref_addr, exprloc 16 bytes, flag_present) and is bounded by 16 bytes for offset/address sizes ≤ 8; `dwarfAttrFieldModel` returns a field with the requested attribute; line-program transitions for special opcode/advance-pc/advance-line/set-file/set-address/set-discriminator/const-add-pc/fixed-advance-pc and end-sequence reset are proved monotone and preserve stated fields; `dwarfLineSpecial_line_nonneg` gives exact line update when nonnegative.
- **DWARF CIE/FDE/ranges/pubnames/strings:** encoded-pointer low-nibble support and byte-size table are proved; CIE ids (`eh_frame` 0 vs all-ones in `.debug_frame`) classify correctly; `has_z`/augmentation `'R'` search and EH address-size field gates are proved; FDE containment and first-match lookup are sound/complete; `.debug_ranges` traversal handles `(0,0)` terminator and base-switch entries; pubnames header admission, name pair end bounds and `.debug_str_offsets` lookup bounds are proved; CIE/FDE frame length-field/entry bounds reuse and connect the existing frame helpers.
- **ELF version/compression/symbol/relocation traversal:** version index is the low 15 bits and hidden bit is independent; CHDR 32/64 headers bound fields; compression type set; relocation entry size defaults and divisor/entry-count exactness; relocation section predicate (`type 4 or 9`) and target-section filter; entry fit and program-header table fit equivalence; dynamic-entry count exactness under alignment; string name offset overflow empty; symbol/reloc collection and section-of-type membership are sound; symbol 64/32 fixed layouts are checked.
- **PDB MSF/DBI/CodeView:** block-size admission (`512..65536`, power of two), ceil stream-block count coverage, directory-size capacity, block-index validity, extraction step/subtraction accounting (`ceil` steps drain exactly in `Nat`), DBI version range/field offsets/substream offset monotonicity, CodeView record admission `rec_len ≥ 2`, payload/end offsets, progress (≥ 4 bytes/record) and iterated end lower bound are proved.
- **Mach-O headers/loads/dysymtab/strings:** load-command step admission (`cmdsize ≥ 8` and fit), walk boundedness/monotonicity/stop, fixed-name NUL/width bounds, symbol string-name bounds and out-of-range empty, dysymtab undefined slice length and fallback imported predicate (equivalent to `t % 16 = 1`), segment 32/64 check shapes, indirect-symbol table fit and fat arch-table fit equivalence are proved.
- **PE optional/import/directory semantics:** optional32/64 fixed-field layout fits (`96`/`112`), directory count model capacity/fit, zero-import-descriptor predicate, thunk entry sizes and fit, ordinal-bit boundary examples, base relocation block entry-count exactness (`entries*2 + 8 = blockSize`), skip-type-0 push decision, RVA section span max and first-wins mapping model are proved.
- **LLVM textual helpers:** `llvmFirst`/`llvmRest`/space-join lengths and examples, alignment prefix, order antisymmetry/transitivity, max associativity/idempotence/byte-unit normalization, data-layout parse injectivity and prefix-at helpers (empty needle and exact take) are proved.

Remaining gaps after this pass (DebugFormats):

- DWARF abbreviation byte-level parser (`dwarf_parse_abbrevs`) and full `dwarf_decode_field` value dispatch remain modelled structurally (form size/lookup laws) rather than as a full binary decoder with error payloads; full `.eh_frame` unwind bytecode execution/register-rule rows, `.debug_line` file-table string decoding and `.debug_pubnames` full byte loop remain partial.
- ELF version-definition/needed/versym array byte layout semantics (only indexes/flags and helpers are proved), compressed section data decoding (CHDR headers only), full symbol-table traversal with dynamic version resolution and program-header slicing remain gaps.
- PDB stream block extraction at byte-array level (block-copy bounds/slicing), DBI substream parsing and CodeView name/section record semantics remain partial; MSF extraction is proved arithmetically over block counts.
- Mach-O full segment/section/load payload extraction, thread state, rpath/dylib parsing and fat recursion depth content remain partial; PE full optional-header record semantics, import-name string resolution and section-name decimal parse remain partial.
- General: opaque error kinds/messages and `Result` payloads remain unmodelled; loops use structural recursion/fuel models as stated.

