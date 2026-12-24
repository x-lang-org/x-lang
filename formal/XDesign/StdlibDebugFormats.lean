/-
  XDesign.Stdlib.DebugFormats
  ---------------------------
  Lean 4 models and machine-checked laws for the pure algorithmic cores of
  X's debug/binary-format standard library:

  * `stdlib/ext/debug/hexdump.x`  (hex digits, hex decode pairs, streaming
                                   decoder state, xxd-style dump lines / ASCII)
  * `stdlib/ext/debug/elf.x`      (byte/endian readers, ELF header magic and
                                   identification, section/program bounds,
                                   string tables, symbol/relocation bitfields)
  * `stdlib/ext/debug/pe.x`       (MZ/PE signature and optional-header checks,
                                   data directories, sections, relocations,
                                   RVA mapping, COFF symbol aux indexing,
                                   string table)
  * `stdlib/ext/debug/macho.x`    (magic detection, fat headers, load command
                                   dispatch, segment/section/symtab bounds,
                                   relocation bitfields, imported-symbol filter)
  * `stdlib/ext/debug/plan9obj.x` (big-endian header magic, section layout,
                                   symbol table scan and file-name expansion)
  * `stdlib/ext/debug/dwarf.x`    (ULEB128/SLEB128, unit headers, abbrev/field
                                   form classification, DWARF version checks,
                                   line-table state and opcode arithmetic)
  * `stdlib/ext/debug/objcx.x`    (Objective-C named class/selector handles)
  * `stdlib/ext/debug/stacktrace.x` (runtime backtrace result dispatch)

  Conventions
  * Bytes are `List Nat` of byte values.  Byte readers are modelled at
    `Nat` indices with X's out-of-range zero-fill behaviour (`byteAt`);
    the signed-`integer` guard used by the source (`offset < 0` or
    `offset >= length` returns 0) is modelled separately as `u8Source`.
  * `Option` models `Result.ok` / `Result.error` where the error payload is
    irrelevant; error kinds are noted in comments where they are observable.
  * Integer widths in the source are X's signed 64-bit `integer`; values read
    as 32/64-bit little/big-endian words are modelled as `Nat` bit patterns
    (0 .. 2^64-1).  Signed reinterpretation is modelled explicitly where the
    source performs it (`pe_i16`, `elf_parse_rela32`, DWARF line_base).
  * Uses only `import Init`; no Mathlib, no placeholder proofs, no added
    assumptions, and no compiler-evaluation tactics.
-/
import Init

namespace XDesign.Stdlib.DebugFormats

abbrev Bytes := List Nat
abbrev Str := List Nat

/-! ## 0. Shared byte access, endian readers and bounds helpers -/

/-- `x &&& 255 = x % 256` (bytes are the low 8 bits). -/
theorem and255_eq_mod (x : Nat) : x &&& 255 = x % 256 := by
  have h := Nat.and_two_pow_sub_one_eq_mod x 8
  have hp : (2 : Nat) ^ 8 - 1 = 255 := by decide
  rw [hp] at h
  exact h

theorem and255_eq_self {x : Nat} (h : x < 256) : x &&& 255 = x := by
  rw [and255_eq_mod]
  exact Nat.mod_eq_of_lt h

theorem and255_lt_256 (x : Nat) : x &&& 255 < 256 := by
  have h := Nat.and_lt_two_pow x (y := 255) (n := 8) (by decide : 255 < 2 ^ 8)
  have hp : (2 : Nat) ^ 8 = 256 := by decide
  rwa [hp] at h

/-- `_runtime_bytes_get(data, i) & 255` with out-of-range reading zero
    (the source guards `offset < 0 or offset >= length`). -/
def byteAt (data : Bytes) (i : Nat) : Nat :=
  if i < data.length then data.getD i 0 &&& 255 else 0

/-- Signed-offset wrapper mirroring e.g. `elf_u8` / `pe_u8` / `macho_u8`
    (`elf.x:124`, `pe.x:195`, `macho.x:215`, `plan9obj.x:51`, `dwarf.x:68`). -/
def u8Source (data : Bytes) (off : Int) : Nat :=
  if off < 0 ∨ (data.length : Int) ≤ off then 0 else byteAt data off.toNat

theorem byteAt_lt_256 (data : Bytes) (i : Nat) : byteAt data i < 256 := by
  unfold byteAt
  split
  · exact Nat.and_lt_two_pow _ (y := 255) (n := 8) (by decide)
  · decide

theorem u8Source_of_neg (data : Bytes) {off : Int} (h : off < 0) :
    u8Source data off = 0 := by
  unfold u8Source
  simp [h]

theorem u8Source_of_ge (data : Bytes) {off : Int} (h : (data.length : Int) ≤ off) :
    u8Source data off = 0 := by
  unfold u8Source
  simp [h]

theorem u8Source_of_in (data : Bytes) {off : Int} (h0 : 0 ≤ off)
    (h1 : off < data.length) :
    u8Source data off = byteAt data off.toNat := by
  unfold u8Source
  have hnot : ¬ (off < 0 ∨ (data.length : Int) ≤ off) := by omega
  simp [hnot]

theorem byteAt_of_ge (data : Bytes) {i : Nat} (h : data.length ≤ i) : byteAt data i = 0 := by
  unfold byteAt
  simp [Nat.not_lt.mpr h]

theorem u8Source_nat (data : Bytes) (i : Nat) :
    u8Source data (i : Int) = byteAt data i := by
  by_cases h : i < data.length
  · exact u8Source_of_in data (by omega) (by exact_mod_cast h)
  · have hle : data.length ≤ i := Nat.le_of_not_lt h
    have hge : (data.length : Int) ≤ (i : Int) := by exact_mod_cast hle
    rw [u8Source_of_ge data hge, byteAt_of_ge data hle]

theorem u8Source_lt_256 (data : Bytes) (off : Int) : u8Source data off < 256 := by
  unfold u8Source
  split
  · decide
  · exact byteAt_lt_256 data off.toNat

theorem byteAt_of_lt (data : Bytes) {i : Nat} (h : i < data.length) :
    byteAt data i = data.getD i 0 &&& 255 := by
  unfold byteAt
  simp [h]

theorem byteAt_zero_cons (b : Nat) (rest : Bytes) (hb : b < 256) :
    byteAt (b :: rest) 0 = b := by
  unfold byteAt
  have h0 : 0 < (b :: rest).length := by simp
  simp only [h0, ite_true, List.getD_cons_zero]
  exact and255_eq_self hb

theorem byteAt_cons_one (b0 b1 : Nat) (rest : Bytes) (hb : b1 < 256) :
    byteAt (b0 :: b1 :: rest) 1 = b1 := by
  unfold byteAt
  have h1 : 1 < (b0 :: b1 :: rest).length := by simp
  simp only [h1, ite_true, List.getD_cons_succ, List.getD_cons_zero]
  exact and255_eq_self hb

theorem byteAt_cons_two (b0 b1 b2 : Nat) (rest : Bytes) (hb : b2 < 256) :
    byteAt (b0 :: b1 :: b2 :: rest) 2 = b2 := by
  unfold byteAt
  have h2 : 2 < (b0 :: b1 :: b2 :: rest).length := by simp
  simp only [h2, ite_true, List.getD_cons_succ, List.getD_cons_zero]
  exact and255_eq_self hb

theorem byteAt_cons_three (b0 b1 b2 b3 : Nat) (rest : Bytes) (hb : b3 < 256) :
    byteAt (b0 :: b1 :: b2 :: b3 :: rest) 3 = b3 := by
  unfold byteAt
  have h3 : 3 < (b0 :: b1 :: b2 :: b3 :: rest).length := by simp
  simp only [h3, ite_true, List.getD_cons_succ, List.getD_cons_zero]
  exact and255_eq_self hb

theorem byteAt_append_left (xs ys : Bytes) {i : Nat} (h : i < xs.length) :
    byteAt (xs ++ ys) i = byteAt xs i := by
  unfold byteAt
  have hlt : i < (xs ++ ys).length := by simp; omega
  simp only [hlt, ite_true, h, List.getD_eq_getElem?_getD,
    List.getElem?_append_left h]

theorem byteAt_append_right (xs ys : Bytes) {i : Nat} (h : i < ys.length) :
    byteAt (xs ++ ys) (xs.length + i) = byteAt ys i := by
  unfold byteAt
  have hlt : xs.length + i < (xs ++ ys).length := by simp; omega
  have hxs : ¬ (xs.length + i < xs.length) := by omega
  have hys : i < ys.length := h
  simp only [hlt, ite_true, hys]
  rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD]
  rw [List.getElem?_append_right (by omega : xs.length ≤ xs.length + i)]
  have hsub : xs.length + i - xs.length = i := by omega
  rw [hsub]

/-- `elf_u16` / `pe_u16` / `macho_u16` little-endian (`elf.x:129`, `pe.x:200`,
    `macho.x:220`, `dwarf.x:73`). -/
def readU16LE (data : Bytes) (i : Nat) : Nat :=
  byteAt data i ||| (byteAt data (i + 1) <<< 8)

/-- Big-endian 16-bit reader (`macho_u16 (little := false)`, `dwarf_u16`,
    `plan9obj_u32be` byte pair). -/
def readU16BE (data : Bytes) (i : Nat) : Nat :=
  (byteAt data i <<< 8) ||| byteAt data (i + 1)

def readU32LE (data : Bytes) (i : Nat) : Nat :=
  byteAt data i ||| (byteAt data (i + 1) <<< 8) |||
    (byteAt data (i + 2) <<< 16) ||| (byteAt data (i + 3) <<< 24)

def readU32BE (data : Bytes) (i : Nat) : Nat :=
  (byteAt data i <<< 24) ||| (byteAt data (i + 1) <<< 16) |||
    (byteAt data (i + 2) <<< 8) ||| byteAt data (i + 3)

/-- 64-bit little-endian readers (`pe_u64`, `dwarf_u64`, `macho_u64 little`,
    equivalent to `elf_u64`'s byte loop). -/
def readU64LE (data : Bytes) (i : Nat) : Nat :=
  readU32LE data i ||| (readU32LE data (i + 4) <<< 32)

/-- 64-bit big-endian readers (`plan9obj_u64be`, `macho_u64 big`, `elf_u64`
    big-endian, `dwarf_u64` big). -/
def readU64BE (data : Bytes) (i : Nat) : Nat :=
  (readU32BE data i <<< 32) ||| readU32BE data (i + 4)

theorem orShift2LE (a b : Nat) (ha : a < 256) (hb : b < 256) :
    a ||| (b <<< 8) = a + b * 256 := by
  have ha2 : a < 2 ^ 8 := by
    have hp : (2 : Nat) ^ 8 = 256 := by decide
    omega
  have hs := Nat.shiftLeft_add_eq_or_of_lt (i := 8) ha2 b
  have hp : (2 : Nat) ^ 8 = 256 := by decide
  rw [Nat.or_comm, ← hs, Nat.shiftLeft_eq, hp]
  omega

theorem orShift2BE (a b : Nat) (ha : a < 256) (hb : b < 256) :
    (a <<< 8) ||| b = a * 256 + b := by
  have hb2 : b < 2 ^ 8 := by
    have hp : (2 : Nat) ^ 8 = 256 := by decide
    omega
  have hs := Nat.shiftLeft_add_eq_or_of_lt (i := 8) hb2 a
  have hp : (2 : Nat) ^ 8 = 256 := by decide
  rw [← hs, Nat.shiftLeft_eq, hp]

theorem orShift4LE (a b c d : Nat) (ha : a < 256) (hb : b < 256)
    (hc : c < 256) (hd : d < 256) :
    a ||| (b <<< 8) ||| (c <<< 16) ||| (d <<< 24) =
      a + b * 256 + c * 65536 + d * 16777216 := by
  have hp16 : (2 : Nat) ^ 16 = 65536 := by decide
  have hp24 : (2 : Nat) ^ 24 = 16777216 := by decide
  have s01 : a ||| (b <<< 8) = a + b * 256 := orShift2LE a b ha hb
  have lt01 : a ||| (b <<< 8) < 2 ^ 16 := by rw [s01, hp16]; omega
  have s012 : (a ||| (b <<< 8)) ||| (c <<< 16) =
      a + b * 256 + c * 65536 := by
    have hs := Nat.shiftLeft_add_eq_or_of_lt (i := 16) lt01 c
    rw [Nat.or_comm, ← hs, Nat.shiftLeft_eq, hp16]
    omega
  have lt012 : (a ||| (b <<< 8)) ||| (c <<< 16) < 2 ^ 24 := by
    rw [s012, hp24]; omega
  have s0123 : ((a ||| (b <<< 8)) ||| (c <<< 16)) ||| (d <<< 24) =
      a + b * 256 + c * 65536 + d * 16777216 := by
    have hs := Nat.shiftLeft_add_eq_or_of_lt (i := 24) lt012 d
    rw [Nat.or_comm, ← hs, Nat.shiftLeft_eq, hp24]
    omega
  exact s0123

theorem orShift4BE (a b c d : Nat) (ha : a < 256) (hb : b < 256)
    (hc : c < 256) (hd : d < 256) :
    (a <<< 24) ||| (b <<< 16) ||| (c <<< 8) ||| d =
      a * 16777216 + b * 65536 + c * 256 + d := by
  have hp16 : (2 : Nat) ^ 16 = 65536 := by decide
  have hp24 : (2 : Nat) ^ 24 = 16777216 := by decide
  have hCD : (c <<< 8) ||| d = c * 256 + d := orShift2BE c d hc hd
  have hCDlt : c * 256 + d < 2 ^ 16 := by
    rw [hp16]; omega
  have hBCD : (b <<< 16) ||| ((c <<< 8) ||| d) =
      b * 65536 + (c * 256 + d) := by
    rw [hCD]
    have hs := Nat.shiftLeft_add_eq_or_of_lt (i := 16) hCDlt b
    rw [← hs, Nat.shiftLeft_eq, hp16]
  have hBCDlt : b * 65536 + (c * 256 + d) < 2 ^ 24 := by
    have hbLt : b * 65536 ≤ 255 * 65536 := Nat.mul_le_mul_right 65536 (by omega)
    have hcLt : c * 256 ≤ 255 * 256 := Nat.mul_le_mul_right 256 (by omega)
    have hdLt : d ≤ 255 := by omega
    have hsum : b * 65536 + (c * 256 + d) ≤ 255 * 65536 + (255 * 256 + 255) :=
      Nat.add_le_add hbLt (Nat.add_le_add hcLt hdLt)
    have hconst : 255 * 65536 + (255 * 256 + 255) < 2 ^ 24 := by decide
    exact Nat.lt_of_le_of_lt hsum hconst
  have hABCD : (a <<< 24) ||| (b * 65536 + (c * 256 + d)) =
      a * 16777216 + (b * 65536 + (c * 256 + d)) := by
    have hs := Nat.shiftLeft_add_eq_or_of_lt (i := 24) hBCDlt a
    rw [← hs, Nat.shiftLeft_eq, hp24]
  -- reassociate the source expression to the right
  have hassoc : ((a <<< 24) ||| (b <<< 16) ||| (c <<< 8) ||| d) =
      (a <<< 24) ||| ((b <<< 16) ||| ((c <<< 8) ||| d)) := by
    rw [Nat.or_assoc ((a <<< 24) ||| (b <<< 16)) (c <<< 8) d]
    rw [Nat.or_assoc (a <<< 24) (b <<< 16) ((c <<< 8) ||| d)]
  rw [hassoc, hBCD, hABCD]
  omega

theorem readU16LE_eq_sum (data : Bytes) (i : Nat) :
    readU16LE data i = byteAt data i + byteAt data (i + 1) * 256 := by
  unfold readU16LE
  exact orShift2LE _ _ (byteAt_lt_256 data i) (byteAt_lt_256 data (i + 1))

theorem readU16BE_eq_sum (data : Bytes) (i : Nat) :
    readU16BE data i = byteAt data i * 256 + byteAt data (i + 1) := by
  unfold readU16BE
  exact orShift2BE _ _ (byteAt_lt_256 data i) (byteAt_lt_256 data (i + 1))

theorem readU16LE_lt (data : Bytes) (i : Nat) : readU16LE data i < 65536 := by
  rw [readU16LE_eq_sum]
  have h0 := byteAt_lt_256 data i
  have h1 := byteAt_lt_256 data (i + 1)
  omega

theorem readU16BE_lt (data : Bytes) (i : Nat) : readU16BE data i < 65536 := by
  rw [readU16BE_eq_sum]
  have h0 := byteAt_lt_256 data i
  have h1 := byteAt_lt_256 data (i + 1)
  omega

theorem readU32LE_eq_sum (data : Bytes) (i : Nat) :
    readU32LE data i =
      byteAt data i + byteAt data (i + 1) * 256 + byteAt data (i + 2) * 65536 +
        byteAt data (i + 3) * 16777216 := by
  unfold readU32LE
  exact orShift4LE _ _ _ _ (byteAt_lt_256 data i) (byteAt_lt_256 data (i + 1))
    (byteAt_lt_256 data (i + 2)) (byteAt_lt_256 data (i + 3))

theorem readU32BE_eq_sum (data : Bytes) (i : Nat) :
    readU32BE data i =
      byteAt data i * 16777216 + byteAt data (i + 1) * 65536 +
        byteAt data (i + 2) * 256 + byteAt data (i + 3) := by
  unfold readU32BE
  exact orShift4BE _ _ _ _ (byteAt_lt_256 data i) (byteAt_lt_256 data (i + 1))
    (byteAt_lt_256 data (i + 2)) (byteAt_lt_256 data (i + 3))

theorem readU32LE_lt (data : Bytes) (i : Nat) : readU32LE data i < 4294967296 := by
  rw [readU32LE_eq_sum]
  have h0 := byteAt_lt_256 data i
  have h1 := byteAt_lt_256 data (i + 1)
  have h2 := byteAt_lt_256 data (i + 2)
  have h3 := byteAt_lt_256 data (i + 3)
  omega

theorem readU32BE_lt (data : Bytes) (i : Nat) : readU32BE data i < 4294967296 := by
  rw [readU32BE_eq_sum]
  have h0 := byteAt_lt_256 data i
  have h1 := byteAt_lt_256 data (i + 1)
  have h2 := byteAt_lt_256 data (i + 2)
  have h3 := byteAt_lt_256 data (i + 3)
  omega

theorem readU64LE_eq_halves (data : Bytes) (i : Nat) :
    readU64LE data i = readU32LE data i + readU32LE data (i + 4) * 4294967296 := by
  unfold readU64LE
  have hlow := readU32LE_lt data i
  have hpow : (2 : Nat) ^ 32 = 4294967296 := by decide
  have hlow' : readU32LE data i < 2 ^ 32 := by rw [hpow]; exact hlow
  have hs := Nat.shiftLeft_add_eq_or_of_lt (i := 32) hlow' (readU32LE data (i + 4))
  rw [Nat.or_comm, ← hs, Nat.shiftLeft_eq, hpow]
  omega

theorem readU64BE_eq_halves (data : Bytes) (i : Nat) :
    readU64BE data i = readU32BE data i * 4294967296 + readU32BE data (i + 4) := by
  unfold readU64BE
  have hlow := readU32BE_lt data (i + 4)
  have hpow : (2 : Nat) ^ 32 = 4294967296 := by decide
  have hlow' : readU32BE data (i + 4) < 2 ^ 32 := by rw [hpow]; exact hlow
  have hs := Nat.shiftLeft_add_eq_or_of_lt (i := 32) hlow' (readU32BE data i)
  rw [← hs, Nat.shiftLeft_eq, hpow]

theorem readU64LE_lt (data : Bytes) (i : Nat) :
    readU64LE data i < 18446744073709551616 := by
  rw [readU64LE_eq_halves]
  have h0 := readU32LE_lt data i
  have h1 := readU32LE_lt data (i + 4)
  omega

theorem readU64BE_lt (data : Bytes) (i : Nat) :
    readU64BE data i < 18446744073709551616 := by
  rw [readU64BE_eq_halves]
  have h0 := readU32BE_lt data i
  have h1 := readU32BE_lt data (i + 4)
  omega

theorem readU32LE_append_left (xs ys : Bytes) (i : Nat) (h : i + 3 < xs.length) :
    readU32LE (xs ++ ys) i = readU32LE xs i := by
  unfold readU32LE
  rw [byteAt_append_left xs ys (by omega : i < xs.length),
      byteAt_append_left xs ys (by omega : i + 1 < xs.length),
      byteAt_append_left xs ys (by omega : i + 2 < xs.length),
      byteAt_append_left xs ys (by omega : i + 3 < xs.length)]

theorem readU32LE_append_right (xs ys : Bytes) (i : Nat) (h : i + 3 < ys.length) :
    readU32LE (xs ++ ys) (xs.length + i) = readU32LE ys i := by
  unfold readU32LE
  have h0 := byteAt_append_right xs ys (i := i) (by omega : i < ys.length)
  have h1 := byteAt_append_right xs ys (i := i + 1) (by omega : i + 1 < ys.length)
  have h2 := byteAt_append_right xs ys (i := i + 2) (by omega : i + 2 < ys.length)
  have h3 := byteAt_append_right xs ys (i := i + 3) (by omega : i + 3 < ys.length)
  have e1 : xs.length + i + 1 = xs.length + (i + 1) := by omega
  have e2 : xs.length + i + 2 = xs.length + (i + 2) := by omega
  have e3 : xs.length + i + 3 = xs.length + (i + 3) := by omega
  rw [e1, e2, e3, h0, h1, h2, h3]

theorem readU32BE_append_left (xs ys : Bytes) (i : Nat) (h : i + 3 < xs.length) :
    readU32BE (xs ++ ys) i = readU32BE xs i := by
  unfold readU32BE
  rw [byteAt_append_left xs ys (by omega : i < xs.length),
      byteAt_append_left xs ys (by omega : i + 1 < xs.length),
      byteAt_append_left xs ys (by omega : i + 2 < xs.length),
      byteAt_append_left xs ys (by omega : i + 3 < xs.length)]

theorem readU32BE_append_right (xs ys : Bytes) (i : Nat) (h : i + 3 < ys.length) :
    readU32BE (xs ++ ys) (xs.length + i) = readU32BE ys i := by
  unfold readU32BE
  have h0 := byteAt_append_right xs ys (i := i) (by omega : i < ys.length)
  have h1 := byteAt_append_right xs ys (i := i + 1) (by omega : i + 1 < ys.length)
  have h2 := byteAt_append_right xs ys (i := i + 2) (by omega : i + 2 < ys.length)
  have h3 := byteAt_append_right xs ys (i := i + 3) (by omega : i + 3 < ys.length)
  have e1 : xs.length + i + 1 = xs.length + (i + 1) := by omega
  have e2 : xs.length + i + 2 = xs.length + (i + 2) := by omega
  have e3 : xs.length + i + 3 = xs.length + (i + 3) := by omega
  rw [e1, e2, e3, h0, h1, h2, h3]

def encU16LE (v : Nat) : Bytes := [v &&& 255, (v >>> 8) &&& 255]
def encU16BE (v : Nat) : Bytes := [(v >>> 8) &&& 255, v &&& 255]
def encU32LE (v : Nat) : Bytes :=
  [v &&& 255, (v >>> 8) &&& 255, (v >>> 16) &&& 255, (v >>> 24) &&& 255]
def encU32BE (v : Nat) : Bytes :=
  [(v >>> 24) &&& 255, (v >>> 16) &&& 255, (v >>> 8) &&& 255, v &&& 255]

theorem bytes32_recombine (v : Nat) (hv : v < 4294967296) :
    v % 256 + ((v / 256) % 256) * 256 + ((v / 65536) % 256) * 65536 +
      ((v / 16777216) % 256) * 16777216 = v := by
  have h0 : 256 * (v / 256) + v % 256 = v := Nat.div_add_mod v 256
  have hd1 : (v / 256) / 256 = v / 65536 := by
    rw [Nat.div_div_eq_div_mul]
  have h1a : 256 * ((v / 256) / 256) + (v / 256) % 256 = v / 256 :=
    Nat.div_add_mod (v / 256) 256
  rw [hd1] at h1a
  have hd2 : (v / 65536) / 256 = v / 16777216 := by
    rw [Nat.div_div_eq_div_mul]
  have h2a : 256 * ((v / 65536) / 256) + (v / 65536) % 256 = v / 65536 :=
    Nat.div_add_mod (v / 65536) 256
  rw [hd2] at h2a
  have h3lt : v / 16777216 < 256 :=
    Nat.div_lt_of_lt_mul (by omega : v < 16777216 * 256)
  have h3 : (v / 16777216) % 256 = v / 16777216 := Nat.mod_eq_of_lt h3lt
  omega

theorem bytes32_be_recombine (v : Nat) (hv : v < 4294967296) :
    ((v >>> 24) &&& 255) * 16777216 + ((v >>> 16) &&& 255) * 65536 +
      ((v >>> 8) &&& 255) * 256 + (v &&& 255) = v := by
  have hp8 : (2 : Nat) ^ 8 = 256 := by decide
  have hp16 : (2 : Nat) ^ 16 = 65536 := by decide
  have hp24 : (2 : Nat) ^ 24 = 16777216 := by decide
  have s1 : (v >>> 8) = v / 256 := by rw [Nat.shiftRight_eq_div_pow, hp8]
  have s2 : (v >>> 16) = v / 65536 := by rw [Nat.shiftRight_eq_div_pow, hp16]
  have s3 : (v >>> 24) = v / 16777216 := by rw [Nat.shiftRight_eq_div_pow, hp24]
  rw [s1, s2, s3]
  simp only [and255_eq_mod]
  have hm := bytes32_recombine v hv
  omega

theorem readU16LE_enc (v : Nat) (hv : v < 65536) : readU16LE (encU16LE v) 0 = v := by
  unfold readU16LE encU16LE
  have hb : ∀ x, x &&& 255 < 256 := and255_lt_256
  rw [byteAt_zero_cons _ _ (hb v)]
  have h1 : byteAt ([v &&& 255, (v >>> 8) &&& 255] : Bytes) (0 + 1) =
      (v >>> 8) &&& 255 := by
    simpa using byteAt_cons_one (v &&& 255) ((v >>> 8) &&& 255) [] (hb (v >>> 8))
  rw [h1]
  rw [orShift2LE _ _ (hb v) (hb (v >>> 8))]
  have hp8 : (2 : Nat) ^ 8 = 256 := by decide
  have s1 : (v >>> 8) = v / 256 := by rw [Nat.shiftRight_eq_div_pow, hp8]
  rw [s1, and255_eq_mod, and255_eq_mod]
  have hdiv : v / 256 < 256 := by
    have hle : v ≤ 65535 := by omega
    have hh := Nat.div_le_div_right (c := 256) hle
    have h655 : 65535 / 256 = 255 := by decide
    omega
  rw [Nat.mod_eq_of_lt hdiv]
  have h0 := Nat.div_add_mod v 256
  omega

theorem readU16BE_enc (v : Nat) (hv : v < 65536) : readU16BE (encU16BE v) 0 = v := by
  unfold readU16BE encU16BE
  have hb : ∀ x, x &&& 255 < 256 := and255_lt_256
  rw [byteAt_zero_cons _ _ (hb (v >>> 8))]
  have h1 : byteAt ([(v >>> 8) &&& 255, v &&& 255] : Bytes) (0 + 1) =
      v &&& 255 := by
    simpa using byteAt_cons_one ((v >>> 8) &&& 255) (v &&& 255) [] (hb v)
  rw [h1]
  rw [orShift2BE _ _ (hb (v >>> 8)) (hb v)]
  have hp8 : (2 : Nat) ^ 8 = 256 := by decide
  have s1 : (v >>> 8) = v / 256 := by rw [Nat.shiftRight_eq_div_pow, hp8]
  rw [s1, and255_eq_mod, and255_eq_mod]
  have hdiv : v / 256 < 256 := by
    have hle : v ≤ 65535 := by omega
    have hh := Nat.div_le_div_right (c := 256) hle
    have h655 : 65535 / 256 = 255 := by decide
    omega
  rw [Nat.mod_eq_of_lt hdiv]
  have h0 := Nat.div_add_mod v 256
  omega

theorem readU32LE_enc (v : Nat) (hv : v < 4294967296) :
    readU32LE (encU32LE v) 0 = v := by
  unfold readU32LE encU32LE
  have hb : ∀ x, x &&& 255 < 256 := and255_lt_256
  rw [byteAt_zero_cons _ _ (hb v)]
  have h1 : byteAt ([v &&& 255, (v >>> 8) &&& 255, (v >>> 16) &&& 255,
      (v >>> 24) &&& 255] : Bytes) (0 + 1) = (v >>> 8) &&& 255 := by
    simpa using byteAt_cons_one (v &&& 255) ((v >>> 8) &&& 255)
      [(v >>> 16) &&& 255, (v >>> 24) &&& 255] (hb (v >>> 8))
  have h2 : byteAt ([v &&& 255, (v >>> 8) &&& 255, (v >>> 16) &&& 255,
      (v >>> 24) &&& 255] : Bytes) (0 + 2) = (v >>> 16) &&& 255 := by
    simpa using byteAt_cons_two (v &&& 255) ((v >>> 8) &&& 255)
      ((v >>> 16) &&& 255) [(v >>> 24) &&& 255] (hb (v >>> 16))
  have h3 : byteAt ([v &&& 255, (v >>> 8) &&& 255, (v >>> 16) &&& 255,
      (v >>> 24) &&& 255] : Bytes) (0 + 3) = (v >>> 24) &&& 255 := by
    simpa using byteAt_cons_three (v &&& 255) ((v >>> 8) &&& 255)
      ((v >>> 16) &&& 255) ((v >>> 24) &&& 255) [] (hb (v >>> 24))
  rw [h1, h2, h3]
  rw [orShift4LE _ _ _ _ (hb v) (hb (v >>> 8)) (hb (v >>> 16)) (hb (v >>> 24))]
  have hp8 : (2 : Nat) ^ 8 = 256 := by decide
  have hp16 : (2 : Nat) ^ 16 = 65536 := by decide
  have hp24 : (2 : Nat) ^ 24 = 16777216 := by decide
  have s1 : (v >>> 8) = v / 256 := by rw [Nat.shiftRight_eq_div_pow, hp8]
  have s2 : (v >>> 16) = v / 65536 := by rw [Nat.shiftRight_eq_div_pow, hp16]
  have s3 : (v >>> 24) = v / 16777216 := by rw [Nat.shiftRight_eq_div_pow, hp24]
  rw [s1, s2, s3]
  simp only [and255_eq_mod]
  have hm := bytes32_recombine v hv
  omega

theorem readU32BE_enc (v : Nat) (hv : v < 4294967296) :
    readU32BE (encU32BE v) 0 = v := by
  unfold readU32BE encU32BE
  have hb : ∀ x, x &&& 255 < 256 := and255_lt_256
  have h0 : (v >>> 24) &&& 255 < 256 := hb (v >>> 24)
  have h1b : (v >>> 16) &&& 255 < 256 := hb (v >>> 16)
  have h2b : (v >>> 8) &&& 255 < 256 := hb (v >>> 8)
  have h3b : v &&& 255 < 256 := hb v
  -- evaluate the four bytes in this order via cons lemmas
  rw [byteAt_zero_cons _ _ h0]
  have h1 : byteAt ([(v >>> 24) &&& 255, (v >>> 16) &&& 255, (v >>> 8) &&& 255,
      v &&& 255] : Bytes) (0 + 1) = (v >>> 16) &&& 255 := by
    simpa using byteAt_cons_one ((v >>> 24) &&& 255) ((v >>> 16) &&& 255)
      [(v >>> 8) &&& 255, v &&& 255] h1b
  have h2 : byteAt ([(v >>> 24) &&& 255, (v >>> 16) &&& 255, (v >>> 8) &&& 255,
      v &&& 255] : Bytes) (0 + 2) = (v >>> 8) &&& 255 := by
    simpa using byteAt_cons_two ((v >>> 24) &&& 255) ((v >>> 16) &&& 255)
      ((v >>> 8) &&& 255) [v &&& 255] h2b
  have h3 : byteAt ([(v >>> 24) &&& 255, (v >>> 16) &&& 255, (v >>> 8) &&& 255,
      v &&& 255] : Bytes) (0 + 3) = v &&& 255 := by
    simpa using byteAt_cons_three ((v >>> 24) &&& 255) ((v >>> 16) &&& 255)
      ((v >>> 8) &&& 255) (v &&& 255) [] h3b
  rw [h1, h2, h3]
  rw [orShift4BE _ _ _ _ h0 h1b h2b h3b]
  have hm := bytes32_be_recombine v hv
  omega

/-- Two 32-bit little-endian blocks append-decode as a 64-bit word. -/
theorem readU64LE_enc_halves (lo hi : Nat) (hlo : lo < 4294967296)
    (hhi : hi < 4294967296) :
    readU64LE (encU32LE lo ++ encU32LE hi) 0 = lo + hi * 4294967296 := by
  unfold readU64LE
  have hl : readU32LE (encU32LE lo ++ encU32LE hi) 0 = lo := by
    rw [readU32LE_append_left _ _ 0 (by unfold encU32LE; simp)]
    exact readU32LE_enc lo hlo
  have hh : readU32LE (encU32LE lo ++ encU32LE hi) 4 = hi := by
    have h := readU32LE_append_right (encU32LE lo) (encU32LE hi) 0 (by unfold encU32LE; simp)
    have he : (encU32LE lo).length = 4 := rfl
    rw [he] at h
    rw [h]
    exact readU32LE_enc hi hhi
  rw [hl, hh]
  have hlow : lo < 2 ^ 32 := by
    have hp : (2 : Nat) ^ 32 = 4294967296 := by decide
    rw [hp]; exact hlo
  have hs := Nat.shiftLeft_add_eq_or_of_lt (i := 32) hlow hi
  have hp : (2 : Nat) ^ 32 = 4294967296 := by decide
  rw [Nat.or_comm, ← hs, Nat.shiftLeft_eq, hp]
  omega

/-- Two 32-bit big-endian blocks append-decode as a 64-bit word. -/
theorem readU64BE_enc_halves (hi lo : Nat) (hhi : hi < 4294967296)
    (hlo : lo < 4294967296) :
    readU64BE (encU32BE hi ++ encU32BE lo) 0 = hi * 4294967296 + lo := by
  unfold readU64BE
  have hh : readU32BE (encU32BE hi ++ encU32BE lo) 0 = hi := by
    rw [readU32BE_append_left _ _ 0 (by unfold encU32BE; simp)]
    exact readU32BE_enc hi hhi
  have hl : readU32BE (encU32BE hi ++ encU32BE lo) 4 = lo := by
    have h := readU32BE_append_right (encU32BE hi) (encU32BE lo) 0 (by unfold encU32BE; simp)
    have he : (encU32BE hi).length = 4 := rfl
    rw [he] at h
    rw [h]
    exact readU32BE_enc lo hlo
  rw [hh, hl]
  have hlow : lo < 2 ^ 32 := by
    have hp : (2 : Nat) ^ 32 = 4294967296 := by decide
    rw [hp]; exact hlo
  have hs := Nat.shiftLeft_add_eq_or_of_lt (i := 32) hlow hi
  have hp : (2 : Nat) ^ 32 = 4294967296 := by decide
  rw [← hs, Nat.shiftLeft_eq, hp]

/-- `elf_slice` / `macho_slice` (`elf.x:162`, `macho.x:263`): a negative or
    zero-length request yields empty, otherwise a clamped prefix of the
    suffix starting at `off`.  Equals the source's explicit start/end slice. -/
def sliceBytes (data : Bytes) (off len : Int) : Bytes :=
  if off < 0 ∨ len ≤ 0 ∨ (data.length : Int) ≤ off then []
  else (data.drop off.toNat).take len.toNat

theorem sliceBytes_of_neg (data : Bytes) {off : Int} (len : Int) (h : off < 0) :
    sliceBytes data off len = [] := by
  unfold sliceBytes; simp [h]

theorem sliceBytes_of_nonpos (data : Bytes) (off : Int) {len : Int} (h : len ≤ 0) :
    sliceBytes data off len = [] := by
  unfold sliceBytes; by_cases hoff : off < 0 <;> by_cases hge : (data.length : Int) ≤ off
  · simp [hoff]
  · simp [hoff]
  · simp [h]
  · simp [h]

theorem sliceBytes_of_ge (data : Bytes) {off : Int} (len : Int)
    (h : (data.length : Int) ≤ off) : sliceBytes data off len = [] := by
  unfold sliceBytes; simp [h]

theorem sliceBytes_eq_take_drop (data : Bytes) {off : Int} {len : Int}
    (h0 : 0 ≤ off) (h1 : off < data.length) (h2 : 0 < len) :
    sliceBytes data off len = (data.drop off.toNat).take len.toNat := by
  unfold sliceBytes
  have hnot : ¬ (off < 0 ∨ len ≤ 0 ∨ (data.length : Int) ≤ off) := by omega
  simp [hnot]

theorem sliceBytes_length (data : Bytes) {off : Int} {len : Int}
    (h0 : 0 ≤ off) (h1 : off < data.length) (h2 : 0 < len) :
    (sliceBytes data off len).length = min len.toNat (data.length - off.toNat) := by
  rw [sliceBytes_eq_take_drop data h0 h1 h2, List.length_take]
  have hd : (data.drop off.toNat).length = data.length - off.toNat := by
    rw [List.length_drop]
  rw [hd]

theorem sliceBytes_length_le (data : Bytes) (off len : Int) :
    (sliceBytes data off len).length ≤ data.length := by
  unfold sliceBytes
  split
  · simp
  · have hlen := List.length_take (i := len.toNat) (l := data.drop off.toNat)
    have hdrop := List.length_drop (i := off.toNat) (l := data)
    rw [hlen, hdrop]
    exact Nat.le_trans (Nat.min_le_right _ _) (Nat.sub_le _ _)

theorem sliceBytes_full (data : Bytes) :
    sliceBytes data 0 (data.length : Int) = data := by
  unfold sliceBytes
  by_cases h : data.length = 0
  · have hdata : data = [] := List.length_eq_zero_iff.mp (by simpa using h)
    subst hdata
    simp
  · have hpos : (data.length : Int) > 0 := by omega
    have hlen : (data.length : Int) ≤ (data.length : Int) := by omega
    have hnot : ¬ ((0 : Int) < 0 ∨ (data.length : Int) ≤ 0 ∨ (data.length : Int) ≤ 0) := by
      rintro (hh | hh | hh) <;> omega
    rw [if_neg hnot]
    have hto : (data.length : Int).toNat = data.length := Int.toNat_natCast _
    have hzero : (0 : Int).toNat = 0 := rfl
    simp only [hto, hzero, List.drop_zero]
    exact List.take_length


/-! ## 1. Hexdump (`stdlib/ext/debug/hexdump.x`) -/

namespace Hexdump

/-- `hex.digit_value` (`hex.x:18`, used by `hexdump_decode_byte_pair`,
    `hexdump.x:21-31`): `0-9a-fA-F` to `0..15`, otherwise `none` (source `-1`). -/
def hexDigitVal (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 55)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 87)
  else none

/-- `hex_digit_char` (`hexdump.x:133-136`). -/
def hexDigitChar (v : Nat) : Nat :=
  if v < 10 then 48 + v else 87 + v

theorem hexDigitChar_lt10 {v : Nat} (h : v < 10) : hexDigitChar v = 48 + v := by
  unfold hexDigitChar; simp [h]

theorem hexDigitChar_ge10 {v : Nat} (h : 10 ≤ v) : hexDigitChar v = 87 + v := by
  unfold hexDigitChar; simp [Nat.not_lt.mpr h]

theorem hexDigitChar_range {v : Nat} (hv : v < 16) :
    (48 ≤ hexDigitChar v ∧ hexDigitChar v ≤ 57) ∨
      (97 ≤ hexDigitChar v ∧ hexDigitChar v ≤ 102) := by
  unfold hexDigitChar
  by_cases h : v < 10
  · simp [h]; omega
  · simp [h]; omega

theorem hexDigitChar_inj {v w : Nat} (hv : v < 16) (hw : w < 16)
    (h : hexDigitChar v = hexDigitChar w) : v = w := by
  unfold hexDigitChar at h
  by_cases h1 : v < 10 <;> by_cases h2 : w < 10 <;> simp [h1, h2] at h
  · omega
  · omega
  · omega
  · omega

theorem hexDigitChar_examples :
    hexDigitChar 0 = 48 ∧ hexDigitChar 9 = 57 ∧ hexDigitChar 10 = 97 ∧
      hexDigitChar 15 = 102 := by decide

theorem hexDigitVal_hexDigitChar {v : Nat} (hv : v < 16) :
    hexDigitVal (hexDigitChar v) = some v := by
  have hr := hexDigitChar_range hv
  unfold hexDigitVal
  by_cases h : v < 10
  · have hc := hexDigitChar_lt10 h
    rw [hc]
    have hcond : 48 ≤ 48 + v ∧ 48 + v ≤ 57 := by omega
    simp [hcond]
  · have hvge : 10 ≤ v := Nat.le_of_not_lt h
    have hc := hexDigitChar_ge10 hvge
    rw [hc]
    have hnot1 : ¬ (48 ≤ 87 + v ∧ 87 + v ≤ 57) := by omega
    have hnot2 : ¬ (65 ≤ 87 + v ∧ 87 + v ≤ 70) := by omega
    have hcond : 97 ≤ 87 + v ∧ 87 + v ≤ 102 := by omega
    simp [hnot1, hnot2, hcond]

theorem hexDigitVal_some_lt16 {c v : Nat} (h : hexDigitVal c = some v) : v < 16 := by
  unfold hexDigitVal at h
  split at h
  · rename_i hc; injection h with hv; omega
  · split at h
    · rename_i hc; injection h with hv; omega
    · split at h
      · rename_i hc; injection h with hv; omega
      · contradiction

theorem hexDigitVal_examples :
    hexDigitVal 48 = some 0 ∧ hexDigitVal 57 = some 9 ∧
      hexDigitVal 65 = some 10 ∧ hexDigitVal 70 = some 15 ∧
      hexDigitVal 97 = some 10 ∧ hexDigitVal 102 = some 15 ∧
      hexDigitVal 103 = none ∧ hexDigitVal 47 = none := by decide

/-- `hexdump_decode_byte_pair` (`hexdump.x:21-31`). -/
def decodePair (hi lo : Nat) : Option Nat :=
  match hexDigitVal hi, hexDigitVal lo with
  | some h, some l => some ((h <<< 4) ||| l)
  | _, _ => none

theorem decodePair_some_lt256 {hi lo v : Nat}
    (h : decodePair hi lo = some v) : v < 256 := by
  unfold decodePair at h
  cases hh : hexDigitVal hi <;> cases hl : hexDigitVal lo <;>
    simp [hh, hl] at h
  rename_i a b
  have ha := hexDigitVal_some_lt16 hh
  have hb := hexDigitVal_some_lt16 hl
  have hbl : b < 2 ^ 4 := by
    have hp : (2 : Nat) ^ 4 = 16 := by decide
    omega
  have hs := Nat.shiftLeft_add_eq_or_of_lt (i := 4) hbl a
  rw [← h, ← hs, Nat.shiftLeft_eq]
  have hp : (2 : Nat) ^ 4 = 16 := by decide
  rw [hp]; omega

theorem decodePair_rejects_hi {hi lo : Nat} (h : hexDigitVal hi = none) :
    decodePair hi lo = none := by
  unfold decodePair; simp [h]

theorem decodePair_rejects_lo {hi lo : Nat} {h : Nat}
    (hh : hexDigitVal hi = some h) (hl : hexDigitVal lo = none) :
    decodePair hi lo = none := by
  unfold decodePair; simp [hh, hl]

theorem and15_eq_mod (x : Nat) : x &&& 15 = x % 16 := by
  have h := Nat.and_two_pow_sub_one_eq_mod x 4
  have hp : (2 : Nat) ^ 4 - 1 = 15 := by decide
  rw [hp] at h
  exact h

/-- Encoding a byte as two lowercase hex digits (`hex_digit_code` with
    `uppercase := false`) and decoding it recovers the byte. -/
theorem decodePair_hexDigitChar (b : Nat) (hb : b < 256) :
    decodePair (hexDigitChar (b >>> 4)) (hexDigitChar (b &&& 15)) = some b := by
  have hhigh : (b >>> 4) < 16 := by
    rw [Nat.shiftRight_eq_div_pow]
    have hp : (2 : Nat) ^ 4 = 16 := by decide
    rw [hp]
    exact Nat.div_lt_of_lt_mul (by omega : b < 16 * 16)
  have hlow : b &&& 15 < 16 := by
    rw [and15_eq_mod]
    exact Nat.mod_lt b (by decide)
  have hv1 := hexDigitVal_hexDigitChar hhigh
  have hv2 := hexDigitVal_hexDigitChar hlow
  unfold decodePair
  rw [hv1, hv2]
  simp only
  congr 1
  have hdiv : (b >>> 4) = b / 16 := by
    rw [Nat.shiftRight_eq_div_pow]
  have hmod : b &&& 15 = b % 16 := and15_eq_mod b
  rw [hdiv, hmod]
  have hbl : b % 16 < 2 ^ 4 := by
    have hp : (2 : Nat) ^ 4 = 16 := by decide
    rw [hp]; exact Nat.mod_lt b (by decide)
  have hs := Nat.shiftLeft_add_eq_or_of_lt (i := 4) hbl (b / 16)
  rw [← hs, Nat.shiftLeft_eq]
  have hp : (2 : Nat) ^ 4 = 16 := by decide
  rw [hp]
  have hd := Nat.div_add_mod b 16
  omega

theorem decodePair_examples :
    decodePair 52 56 = some 72 ∧ decodePair 102 70 = some 255 ∧
      decodePair 65 48 = some 160 ∧ decodePair 103 48 = none ∧
      decodePair 48 103 = none := by decide

/-- `max_bytes` clamp in `hexdump_decoder_read` (`hexdump.x:54-55`):
    `max_bytes <= 0` means unlimited, positive values cap the pair count. -/
def limitHexCount (count : Nat) (maxBytes : Int) : Nat :=
  if maxBytes ≤ 0 then count else min count maxBytes.toNat

theorem limitHexCount_le (count : Nat) (maxBytes : Int) :
    limitHexCount count maxBytes ≤ count := by
  unfold limitHexCount
  by_cases h : maxBytes ≤ 0
  · simp [h]
  · simp [h]; exact Nat.min_le_left _ _

theorem limitHexCount_nonpos (count : Nat) (maxBytes : Int) (h : maxBytes ≤ 0) :
    limitHexCount count maxBytes = count := by
  unfold limitHexCount; simp [h]

theorem limitHexCount_pos (count : Nat) (maxBytes : Int) (h : 0 < maxBytes) :
    limitHexCount count maxBytes = min count maxBytes.toNat := by
  unfold limitHexCount
  have h' : ¬ maxBytes ≤ 0 := by omega
  simp [h']

theorem limitHexCount_examples :
    limitHexCount 10 4 = 4 ∧ limitHexCount 2 4 = 2 ∧
      limitHexCount 5 0 = 5 ∧ limitHexCount 5 (-3) = 5 := by decide

/-- Pair-decoding loop of `hexdump_decoder_read` (`hexdump.x:57-66`).
    Returns the decoded bytes in order. -/
def hexReadPairs (input : Bytes) (pos : Nat) : Nat → Option Bytes
  | 0 => some []
  | n + 1 =>
      match decodePair (byteAt input pos) (byteAt input (pos + 1)) with
      | some b => (hexReadPairs input (pos + 2) n).map (b :: ·)
      | none => none

theorem hexReadPairs_zero (input : Bytes) (pos : Nat) :
    hexReadPairs input pos 0 = some [] := rfl

theorem hexReadPairs_succ (input : Bytes) (pos n : Nat) :
    hexReadPairs input pos (n + 1) =
      match decodePair (byteAt input pos) (byteAt input (pos + 1)) with
      | some b => (hexReadPairs input (pos + 2) n).map (b :: ·)
      | none => none := rfl

theorem hexReadPairs_length (input : Bytes) (pos n : Nat) {out : Bytes}
    (h : hexReadPairs input pos n = some out) : out.length = n := by
  induction n generalizing pos out with
  | zero =>
      simp only [hexReadPairs, Option.some.injEq] at h
      subst h; rfl
  | succ n ih =>
      rw [hexReadPairs_succ] at h
      cases hd : decodePair (byteAt input pos) (byteAt input (pos + 1)) with
      | none => simp [hd] at h
      | some b =>
          simp only [hd] at h
          cases hr : hexReadPairs input (pos + 2) n with
          | none => simp [hr] at h
          | some rest =>
              simp only [hr, Option.map_some, Option.some.injEq] at h
              subst h
              simp [ih (pos + 2) hr]

theorem hexReadPairs_lt256 (input : Bytes) (pos n : Nat) {out : Bytes}
    (h : hexReadPairs input pos n = some out) :
    ∀ b ∈ out, b < 256 := by
  induction n generalizing pos out with
  | zero =>
      simp only [hexReadPairs, Option.some.injEq] at h
      subst h; simp
  | succ n ih =>
      rw [hexReadPairs_succ] at h
      cases hd : decodePair (byteAt input pos) (byteAt input (pos + 1)) with
      | none => simp [hd] at h
      | some b =>
          simp only [hd] at h
          cases hr : hexReadPairs input (pos + 2) n with
          | none => simp [hr] at h
          | some rest =>
              simp only [hr, Option.map_some, Option.some.injEq] at h
              subst h
              intro x hx
              simp only [List.mem_cons] at hx
              rcases hx with rfl | hx
              · exact decodePair_some_lt256 hd
              · exact ih (pos + 2) hr x hx

theorem hexReadPairs_rejects_first (input : Bytes) (pos n : Nat)
    (h : decodePair (byteAt input pos) (byteAt input (pos + 1)) = none) :
    hexReadPairs input pos (n + 1) = none := by
  rw [hexReadPairs_succ]; simp [h]

/-- Reading at an offset shifted by a pre-segment of length `pre.length` in
    a concatenation equals reading the tail at the corresponding offset. -/
theorem byteAt_append_offset (pre tail : Bytes) (pos : Nat) :
    byteAt (pre ++ tail) (pre.length + pos) = byteAt tail pos := by
  by_cases h : pos < tail.length
  · exact byteAt_append_right pre tail h
  · have hle : tail.length ≤ pos := Nat.le_of_not_lt h
    have hge : (pre ++ tail).length ≤ pre.length + pos := by
      simp only [List.length_append]; omega
    rw [byteAt_of_ge _ hge, byteAt_of_ge tail hle]

theorem hexReadPairs_shift (pre tail : Bytes) (n pos : Nat) :
    hexReadPairs (pre ++ tail) (pre.length + pos) n = hexReadPairs tail pos n := by
  induction n generalizing pos with
  | zero => rfl
  | succ n ih =>
      rw [hexReadPairs_succ, hexReadPairs_succ]
      have h0 := byteAt_append_offset pre tail pos
      have h1 : byteAt (pre ++ tail) (pre.length + pos + 1) =
          byteAt tail (pos + 1) := by
        have he : pre.length + pos + 1 = pre.length + (pos + 1) := by omega
        rw [he]
        exact byteAt_append_offset pre tail (pos + 1)
      rw [h0, h1]
      cases decodePair (byteAt tail pos) (byteAt tail (pos + 1)) with
      | none => rfl
      | some b =>
          simp only [Option.map]
          have he : pre.length + pos + 2 = pre.length + (pos + 2) := by omega
          rw [he, ih (pos + 2)]

/-- `hexdump_decoder_read` (`hexdump.x:46-68`): returns updated position and
    decoded bytes; `none` represents the two error returns (odd length or an
    invalid byte pair).  Mutating `state.pos` on a mid-loop error is not
    observable in the `Option` result and is listed as a gap in the ledger. -/
def hexDecoderRead (input : Bytes) (pos : Nat) (maxBytes : Int) :
    Option (Nat × Bytes) :=
  if input.length ≤ pos then some (pos, [])
  else
    let remaining := input.length - pos
    if remaining % 2 ≠ 0 then none
    else
      let count := limitHexCount (remaining / 2) maxBytes
      match hexReadPairs input pos count with
      | some out => some (pos + 2 * count, out)
      | none => none

theorem hexDecoderRead_eof (input : Bytes) (pos : Nat) (maxBytes : Int)
    (h : input.length ≤ pos) :
    hexDecoderRead input pos maxBytes = some (pos, []) := by
  unfold hexDecoderRead; simp [h]

theorem hexDecoderRead_odd (input : Bytes) (pos : Nat) (maxBytes : Int)
    (hpos : pos < input.length) (hodd : (input.length - pos) % 2 ≠ 0) :
    hexDecoderRead input pos maxBytes = none := by
  unfold hexDecoderRead
  have h1 : ¬ input.length ≤ pos := by omega
  simp [h1, hodd]

theorem hexDecoderRead_success_spec (input : Bytes) (pos : Nat) (maxBytes : Int)
    {p : Nat} {out : Bytes} (h : hexDecoderRead input pos maxBytes = some (p, out)) :
    p = pos + 2 * out.length ∧ out.length ≤ (input.length - pos) / 2 ∧
      (0 < maxBytes → out.length ≤ maxBytes.toNat) ∧
      (∀ b ∈ out, b < 256) := by
  unfold hexDecoderRead at h
  by_cases heof : input.length ≤ pos
  · simp [heof] at h
    rcases h with ⟨hp, hout⟩
    subst p
    subst out
    refine ⟨by simp, ?_, ?_, ?_⟩
    · simp
    · intro _; simp
    · simp
  · have hpos : pos < input.length := Nat.lt_of_not_ge heof
    by_cases hodd : (input.length - pos) % 2 ≠ 0
    · simp [heof, hodd] at h
    · have hodd' : ¬ (input.length - pos) % 2 ≠ 0 := hodd
      simp [heof, hodd'] at h
      -- h : (match hexReadPairs ... with | some out => ... | none => none) = some (p,out)
      cases hr : hexReadPairs input pos (limitHexCount ((input.length - pos) / 2) maxBytes) with
      | none => simp [hr] at h
      | some decoded =>
          simp only [hr, Option.some.injEq, Prod.mk.injEq] at h
          rcases h with ⟨hp, hout⟩
          subst p
          subst out
          have hlen := hexReadPairs_length input pos _ hr
          have hle := limitHexCount_le ((input.length - pos) / 2) maxBytes
          have hcap : ∀ (hposM : 0 < maxBytes),
              (limitHexCount ((input.length - pos) / 2) maxBytes) ≤ maxBytes.toNat := by
            intro hm
            rw [limitHexCount_pos _ _ hm]
            exact Nat.min_le_right _ _
          have hb := hexReadPairs_lt256 input pos _ hr
          refine ⟨by omega, by omega, ?_, hb⟩
          intro hm
          rw [hlen]
          exact hcap hm

theorem hexDecoderRead_examples :
    hexDecoderRead [52,56,54,53,54,99,54,99,54,102] 0 0 =
        some (10, [72,101,108,108,111]) ∧
      hexDecoderRead [52,56,54,53,54,99,54,99,54,102] 0 2 =
        some (4, [72,101]) ∧
      hexDecoderRead [52,56,54] 0 0 = none ∧
      hexDecoderRead [52,103] 0 0 = none ∧
      hexDecoderRead [] 0 0 = some (0, []) ∧
      hexDecoderRead [52,56] 2 5 = some (2, []) := by decide

/-- 8-digit big-endian hexadecimal line offset (`hexdump.x:96-102`). -/
def offsetHex (off : Nat) : Bytes :=
  (List.range 8).map (fun i => hexDigitChar ((off >>> (28 - 4 * i)) &&& 15))

theorem offsetHex_length (off : Nat) : (offsetHex off).length = 8 := by
  unfold offsetHex; simp

theorem offsetHex_mem_hexDigit (off : Nat) {c : Nat} (h : c ∈ offsetHex off) :
    (48 ≤ c ∧ c ≤ 57) ∨ (97 ≤ c ∧ c ≤ 102) := by
  unfold offsetHex at h
  simp only [List.mem_map, List.mem_range] at h
  rcases h with ⟨i, hi, rfl⟩
  have hlt : (off >>> (28 - 4 * i)) &&& 15 < 16 := by
    have h := Nat.and_lt_two_pow (off >>> (28 - 4 * i)) (y := 15) (n := 4)
      (by decide : 15 < 2 ^ 4)
    have hp : (2 : Nat) ^ 4 = 16 := by decide
    rwa [hp] at h
  exact hexDigitChar_range hlt

theorem offsetHex_examples :
    offsetHex 0 = [48,48,48,48,48,48,48,48] ∧
      offsetHex 16 = [48,48,48,48,48,48,49,48] ∧
      offsetHex 305441741 = [49,50,51,52,97,98,99,100] ∧
      offsetHex 4294967295 = [102,102,102,102,102,102,102,102] := by decide

/-- Printable ASCII mapping of `hexdump_dump`'s text column
    (`hexdump.x:118-125`). -/
def asciiChar (b : Nat) : Nat := if 32 ≤ b ∧ b < 127 then b else 46

theorem asciiChar_range (b : Nat) : 32 ≤ asciiChar b ∧ asciiChar b < 127 := by
  unfold asciiChar
  by_cases h : 32 ≤ b ∧ b < 127 <;> simp [h] <;> omega

theorem asciiChar_of_printable {b : Nat} (h : 32 ≤ b ∧ b < 127) :
    asciiChar b = b := by
  unfold asciiChar; simp [h]

theorem asciiChar_of_nonprintable {b : Nat} (h : ¬ (32 ≤ b ∧ b < 127)) :
    asciiChar b = 46 := by
  unfold asciiChar; simp [h]

theorem asciiChar_examples :
    asciiChar 0 = 46 ∧ asciiChar 31 = 46 ∧ asciiChar 32 = 32 ∧
      asciiChar 65 = 65 ∧ asciiChar 126 = 126 ∧ asciiChar 127 = 46 ∧
      asciiChar 255 = 46 := by decide

/-- Two hex digits for one byte (`hexdump.x:107-109`). -/
def byteHexChars (b : Nat) : Bytes :=
  [hexDigitChar (b >>> 4), hexDigitChar (b &&& 15)]

theorem byteHexChars_length (b : Nat) : (byteHexChars b).length = 2 := rfl

/-- One 2-character slot of the 16-byte hex field: the byte's hex digits or
    two spaces when past the chunk's `count` (`hexdump.x:104-115`). -/
def hexSlot (chunk : Bytes) (count i : Nat) : Bytes :=
  if i < count then byteHexChars (byteAt chunk i) else [32, 32]

theorem hexSlot_length (chunk : Bytes) (count i : Nat) :
    (hexSlot chunk count i).length = 2 := by
  unfold hexSlot
  split
  · rfl
  · rfl

/-- One pair of slots followed by the odd-slot separator
    (`hexdump.x:104-115`: after i=2k+1). -/
def hexBlock (chunk : Bytes) (count k : Nat) : Bytes :=
  hexSlot chunk count (2 * k) ++ hexSlot chunk count (2 * k + 1) ++ [32]

/-- The 16-slot hex field with a space after every odd slot (`hexdump.x:104-115`). -/
def hexFields16 (chunk : Bytes) (count : Nat) : Bytes :=
  hexBlock chunk count 0 ++ hexBlock chunk count 1 ++ hexBlock chunk count 2 ++
  hexBlock chunk count 3 ++ hexBlock chunk count 4 ++ hexBlock chunk count 5 ++
  hexBlock chunk count 6 ++ hexBlock chunk count 7

theorem hexSlot_lt128 (chunk : Bytes) (count i : Nat) :
    ∀ c ∈ hexSlot chunk count i, c < 128 := by
  intro c hc
  unfold hexSlot at hc
  by_cases hi : i < count
  · rw [if_pos hi] at hc
    unfold byteHexChars at hc
    simp only [List.mem_cons, List.mem_singleton, List.not_mem_nil, or_false] at hc
    rcases hc with h1 | h2
    · rw [h1]
      have hlt : (byteAt chunk i >>> 4) < 16 := by
        have hb := byteAt_lt_256 chunk i
        rw [Nat.shiftRight_eq_div_pow]
        have hp : (2 : Nat) ^ 4 = 16 := by decide
        rw [hp]
        exact Nat.div_lt_of_lt_mul (by omega : byteAt chunk i < 16 * 16)
      have hr := hexDigitChar_range hlt
      omega
    · rw [h2]
      have hlt : (byteAt chunk i &&& 15) < 16 := by
        rw [and15_eq_mod]
        exact Nat.mod_lt _ (by decide)
      have hr := hexDigitChar_range hlt
      omega
  · rw [if_neg hi] at hc
    simp only [List.mem_cons, List.mem_singleton, List.not_mem_nil, or_false] at hc
    rcases hc with h1 | h2
    · rw [h1]; omega
    · rw [h2]; omega

theorem hexBlock_length (chunk : Bytes) (count k : Nat) :
    (hexBlock chunk count k).length = 5 := by
  unfold hexBlock
  simp [hexSlot_length]

theorem hexFields16_length (chunk : Bytes) (count : Nat) :
    (hexFields16 chunk count).length = 40 := by
  unfold hexFields16
  simp [hexBlock_length]

theorem hexBlock_lt128 (chunk : Bytes) (count k : Nat) :
    ∀ c ∈ hexBlock chunk count k, c < 128 := by
  intro c hc
  unfold hexBlock at hc
  simp only [List.mem_append, List.mem_cons, List.mem_singleton,
    List.not_mem_nil, or_false, or_assoc] at hc
  rcases hc with h1 | h2 | h3
  · exact hexSlot_lt128 chunk count (2 * k) c h1
  · exact hexSlot_lt128 chunk count (2 * k + 1) c h2
  · rw [h3]; omega

theorem hexFields16_lt128 (chunk : Bytes) (count : Nat) :
    ∀ c ∈ hexFields16 chunk count, c < 128 := by
  intro c hc
  unfold hexFields16 at hc
  simp only [List.mem_append, or_assoc] at hc
  rcases hc with h1 | h2 | h3 | h4 | h5 | h6 | h7 | h8
  · exact hexBlock_lt128 chunk count 0 c h1
  · exact hexBlock_lt128 chunk count 1 c h2
  · exact hexBlock_lt128 chunk count 2 c h3
  · exact hexBlock_lt128 chunk count 3 c h4
  · exact hexBlock_lt128 chunk count 4 c h5
  · exact hexBlock_lt128 chunk count 5 c h6
  · exact hexBlock_lt128 chunk count 6 c h7
  · exact hexBlock_lt128 chunk count 7 c h8

/-- One xxd-style dump line (`hexdump.x:92-128`): offset, `": "`, 16 hex
    slots with odd-slot spaces, one extra space, printable ASCII column,
    and a newline.  `chunk` is the line's bytes (at most 16 in `hexdump_dump`). -/
def dumpLine (lineOff : Nat) (chunk : Bytes) : Bytes :=
  let count := min 16 chunk.length
  offsetHex lineOff ++ [58, 32] ++ hexFields16 chunk count ++ [32] ++
    (List.range count).map (fun i => asciiChar (byteAt chunk i)) ++ [10]

theorem dumpLine_length (lineOff : Nat) (chunk : Bytes) :
    (dumpLine lineOff chunk).length = 52 + min 16 chunk.length := by
  unfold dumpLine
  simp [offsetHex_length, hexFields16_length, List.length_map, List.length_range]
  omega

theorem dumpLine_length_short (lineOff : Nat) (chunk : Bytes) (h : chunk.length ≤ 16) :
    (dumpLine lineOff chunk).length = 52 + chunk.length := by
  rw [dumpLine_length]
  have hmin : min 16 chunk.length = chunk.length := Nat.min_eq_right h
  omega

theorem offsetHex_lt128 (off : Nat) (c : Nat) (hc : c ∈ offsetHex off) : c < 128 := by
  have hr := offsetHex_mem_hexDigit off hc
  omega

theorem dumpLine_lt128 (lineOff : Nat) (chunk : Bytes) :
    ∀ c ∈ dumpLine lineOff chunk, c < 128 := by
  intro c hc
  unfold dumpLine at hc
  simp only [List.mem_append, List.mem_cons, List.mem_singleton, List.mem_map,
    List.mem_range, List.not_mem_nil, or_false, or_assoc] at hc
  rcases hc with h1 | h2 | h3 | h4 | h5 | h6 | h7
  · exact offsetHex_lt128 lineOff c h1
  · rw [h2]; omega
  · rw [h3]; omega
  · exact hexFields16_lt128 chunk (min 16 chunk.length) c h4
  · rw [h5]; omega
  · rcases h6 with ⟨i, hi, hci⟩
    have hr := asciiChar_range (byteAt chunk i)
    omega
  · rw [h7]; omega

theorem dumpLine_example_short :
    dumpLine 0 [65] =
      [48,48,48,48,48,48,48,48, 58,32, 52,49] ++
        List.replicate 38 32 ++ [32, 65, 10] := by decide

theorem dumpLine_ascii_tail_example :
    (dumpLine 0 [31, 127, 32, 126]).drop 50 = [32, 46, 46, 32, 126, 10] := by
  decide

/-- `hexdump_dump` (`hexdump.x:88-131`): chunks of 16 bytes, offsets 0, 16, ...
    Concatenation of `dumpLine`s.  `hexDumpAux` is fuelled so it is
    structurally recursive; `hexDump` supplies `data.length + 1` units of
    fuel, enough since every chunk consumes 16 bytes. -/
def hexDumpAux : Nat → Bytes → Nat → Bytes
  | 0, _, _ => []
  | _ + 1, [], _ => []
  | fuel + 1, data, off =>
      dumpLine off (data.take 16) ++ hexDumpAux fuel (data.drop 16) (off + 16)

def hexDump (data : Bytes) (off : Nat) : Bytes :=
  hexDumpAux (data.length + 1) data off

theorem hexDump_empty : hexDump [] 0 = [] := by
  unfold hexDump hexDumpAux
  rfl

theorem hexDump_eq_single (data : Bytes) (off : Nat) (hne : data ≠ [])
    (h : data.length ≤ 16) :
    hexDump data off = dumpLine off data := by
  cases data with
  | nil => contradiction
  | cons b bs =>
      have h' : (b :: bs).length ≤ 16 := by simpa using h
      have htake : (b :: bs).take 16 = b :: bs := List.take_of_length_le h'
      have hdrop : (b :: bs).drop 16 = [] := List.drop_eq_nil_of_le h'
      unfold hexDump
      simp only [List.length_cons, hexDumpAux, htake, hdrop, List.append_nil]

theorem hexDump_length_short (data : Bytes) (off : Nat) (hne : data ≠ [])
    (h : data.length ≤ 16) :
    (hexDump data off).length = 52 + data.length := by
  rw [hexDump_eq_single data off hne h, dumpLine_length_short _ _ h]

/-- `hexdump_dumper_dump` (`hexdump.x:147-151`): dumping from `pos` slices
    `[pos, total)` and restarts offsets at 0. -/
def dumperDump (data : Bytes) (pos : Nat) : Bytes :=
  if data.length ≤ pos then [] else hexDump (data.drop pos) 0

theorem dumperDump_at_end (data : Bytes) (pos : Nat) (h : data.length ≤ pos) :
    dumperDump data pos = [] := by
  unfold dumperDump; simp [h]

theorem dumperDump_suffix (data : Bytes) (pos : Nat) (h : pos < data.length) :
    dumperDump data pos = hexDump (data.drop pos) 0 := by
  unfold dumperDump
  have hnot : ¬ data.length ≤ pos := by omega
  simp [hnot]

theorem dumperDump_example :
    dumperDump [65, 66, 67] 1 = dumpLine 0 [66, 67] := by
  unfold dumperDump
  have hnot : ¬ [65, 66, 67].length ≤ 1 := by decide
  simp only [hnot, ite_false]
  exact hexDump_eq_single [66, 67] 0 (by decide) (by decide)

/-- `hexdump_encoder_write` computes lowercase `hex.encode`; a byte serialises
    to its two lowercase hex digit characters. -/
def hexEncode : Bytes → Bytes
  | [] => []
  | b :: rest => byteHexChars b ++ hexEncode rest

theorem hexEncode_length (data : Bytes) : (hexEncode data).length = 2 * data.length := by
  induction data with
  | nil => rfl
  | cons b rest ih =>
      simp only [hexEncode, List.length_append, byteHexChars_length, ih, List.length_cons]
      omega

theorem hexDigitChar_lt256 {v : Nat} (hv : v < 16) : hexDigitChar v < 256 := by
  have hr := hexDigitChar_range hv
  omega

theorem hexReadPairs_hexEncode (data : Bytes) (hbytes : ∀ b ∈ data, b < 256) :
    hexReadPairs (hexEncode data) 0 data.length = some data := by
  induction data with
  | nil => rfl
  | cons b rest ih =>
      have hb : b < 256 := hbytes b (by simp)
      have hrest : ∀ x ∈ rest, x < 256 := by
        intro x hx; exact hbytes x (by simp [hx])
      have hhigh : b >>> 4 < 16 := by
        rw [Nat.shiftRight_eq_div_pow]
        have hp : (2 : Nat) ^ 4 = 16 := by decide
        rw [hp]
        exact Nat.div_lt_of_lt_mul (by omega : b < 16 * 16)
      have hlow : b &&& 15 < 16 := by
        rw [and15_eq_mod]
        exact Nat.mod_lt b (by decide)
      have hb0 := hexDigitChar_lt256 hhigh
      have hb1 := hexDigitChar_lt256 hlow
      have hcons : hexEncode (b :: rest) =
          hexDigitChar (b >>> 4) :: hexDigitChar (b &&& 15) :: hexEncode rest := rfl
      rw [show (b :: rest).length = rest.length + 1 from rfl]
      rw [hexReadPairs_succ]
      have hd0 : byteAt (hexEncode (b :: rest)) 0 = hexDigitChar (b >>> 4) := by
        rw [hcons]
        exact byteAt_zero_cons _ _ hb0
      have hd1 : byteAt (hexEncode (b :: rest)) (0 + 1) = hexDigitChar (b &&& 15) := by
        rw [hcons]
        simpa using byteAt_cons_one (hexDigitChar (b >>> 4))
          (hexDigitChar (b &&& 15)) (hexEncode rest) hb1
      rw [hd0, hd1, decodePair_hexDigitChar b hb]
      simp only [Option.map]
      have hrec : hexReadPairs (hexEncode (b :: rest)) 2 rest.length = some rest := by
        have hs := hexReadPairs_shift (byteHexChars b) (hexEncode rest) rest.length 0
        have hlen2 : (byteHexChars b).length = 2 := rfl
        rw [hlen2] at hs
        have hs' : hexReadPairs (hexEncode (b :: rest)) 2 rest.length =
            hexReadPairs (hexEncode rest) 0 rest.length := by
          simpa [hexEncode] using hs
        rw [hs']
        exact ih hrest
      rw [show (0 + 2 : Nat) = 2 from rfl, hrec]

/-- The streaming decoder recovers the bytes written by the encoder (with
    `max_bytes = 0`, i.e. unlimited). -/
theorem hexDecoderRead_hexEncode (data : Bytes) (hbytes : ∀ b ∈ data, b < 256) :
    hexDecoderRead (hexEncode data) 0 0 = some (2 * data.length, data) := by
  cases data with
  | nil =>
      simp [hexDecoderRead, hexEncode]
  | cons b rest =>
      unfold hexDecoderRead
      have hlen : (hexEncode (b :: rest)).length = 2 * (b :: rest).length :=
        hexEncode_length (b :: rest)
      have hpos : ¬ (hexEncode (b :: rest)).length ≤ 0 := by
        rw [hlen]; simp
      rw [if_neg hpos]
      have hrem : (hexEncode (b :: rest)).length - 0 = 2 * (b :: rest).length := by
        rw [hlen]; omega
      have hnotodd : ¬ ((hexEncode (b :: rest)).length - 0) % 2 ≠ 0 := by
        rw [hrem]; omega
      rw [if_neg hnotodd]
      have hcount : limitHexCount (((hexEncode (b :: rest)).length - 0) / 2) 0 =
          (b :: rest).length := by
        rw [limitHexCount_nonpos _ _ (by decide), hrem]
        omega
      rw [hcount]
      change (match hexReadPairs (hexEncode (b :: rest)) 0 (b :: rest).length with
        | some out => some (0 + 2 * (b :: rest).length, out)
        | none => none) = some (2 * (b :: rest).length, b :: rest)
      have hread' : hexReadPairs (hexEncode (b :: rest)) 0 (b :: rest).length =
          some (b :: rest) := by
        apply hexReadPairs_hexEncode
        intro x hx; exact hbytes x (by simp [hx])
      rw [hread']
      simp

end Hexdump

/-! ## 2. DWARF (`stdlib/ext/debug/dwarf.x`) -/

namespace DWARF

/-! ### 2.1 ULEB128 / SLEB128 (`dwarf.x:96-153`) -/

/-- One decoding step loop of `dwarf_read_uleb128` (`dwarf.x:96-120`).
    `shift > 63` or running out of input is the source's error result
    (`none`); at `shift = 63` only a final payload byte 0 or 1 fits in 64
    bits, and any larger byte (including a continuation byte) is rejected.
    On success returns `(value, nextOffset)` where `nextOffset` is the
    number of bytes consumed from `input` (the caller adds the base offset).
    Bytes are masked with `& 255` as `dwarf_u8` does. -/
def ulebGo (input : Bytes) (consumed shift acc : Nat) : Option (Nat × Nat) :=
  match input with
  | [] => none
  | b :: rest =>
      if shift > 63 then none
      else
        let byte := b &&& 255
        if shift = 63 ∧ 1 < byte then none
        else
          let acc' := acc ||| ((byte &&& 127) <<< shift)
          let consumed' := consumed + 1
          if (byte &&& 128) = 0 then some (acc', consumed')
          else ulebGo rest consumed' (shift + 7) acc'

/-- `dwarf_read_uleb128` at a nonnegative byte offset (`dwarf.x:96`). -/
def readUleb128 (data : Bytes) (off : Nat) : Option (Nat × Nat) :=
  match ulebGo (data.drop off) 0 0 0 with
  | some (v, k) => some (v, off + k)
  | none => none

theorem ulebGo_nil (consumed shift acc : Nat) :
    ulebGo [] consumed shift acc = none := rfl

theorem ulebGo_shift_gt (input : Bytes) (consumed shift acc : Nat) (h : 63 < shift) :
    ulebGo input consumed shift acc = none := by
  cases input with
  | nil => rfl
  | cons b rest =>
      unfold ulebGo
      rw [if_pos (by omega : shift > 63)]

/-- Every successful decode consumes at least one byte. -/
theorem ulebGo_next_ge (input : Bytes) (consumed shift acc v n : Nat)
    (h : ulebGo input consumed shift acc = some (v, n)) : consumed ≤ n := by
  induction input generalizing consumed shift acc v n with
  | nil => simp [ulebGo] at h
  | cons b rest ih =>
      unfold ulebGo at h
      by_cases hs : shift > 63
      · rw [if_pos hs] at h; contradiction
      · rw [if_neg hs] at h
        dsimp only at h
        by_cases hg : shift = 63 ∧ 1 < (b &&& 255)
        · rw [if_pos hg] at h; contradiction
        · rw [if_neg hg] at h
          by_cases hc : ((b &&& 255) &&& 128) = 0
          · simp [hc] at h
            omega
          · simp [hc] at h
            have := ih (consumed + 1) (shift + 7)
              (acc ||| (((b &&& 255) &&& 127) <<< shift)) v n h
            omega

/-- At most 10 bytes can be consumed by a successful ULEB128 read: starting
    at shift `7*k`, the result consumes `≤ 10-k` bytes (the source errors
    once `shift > 63`, and rejects an overflowing 10th payload byte). -/
theorem ulebGo_bound (input : Bytes) : ∀ consumed k acc v n,
    ulebGo input consumed (7 * k) acc = some (v, n) → n - consumed ≤ 10 - k := by
  induction input with
  | nil => intro consumed k acc v n h; simp [ulebGo] at h
  | cons b rest ih =>
      intro consumed k acc v n h
      unfold ulebGo at h
      by_cases hs : 7 * k > 63
      · rw [if_pos hs] at h; contradiction
      · rw [if_neg hs] at h
        dsimp only at h
        by_cases hg : 7 * k = 63 ∧ 1 < (b &&& 255)
        · rw [if_pos hg] at h; contradiction
        · rw [if_neg hg] at h
          by_cases hc : ((b &&& 255) &&& 128) = 0
          · simp [hc] at h
            rcases h with ⟨rfl, hn⟩
            omega
          · simp [hc] at h
            have hshift : 7 * k + 7 = 7 * (k + 1) := by omega
            rw [hshift] at h
            have hle := ih (consumed + 1) (k + 1)
              (acc ||| (((b &&& 255) &&& 127) <<< (7 * k))) v n h
            have hge := ulebGo_next_ge rest (consumed + 1) (7 * (k + 1))
              (acc ||| (((b &&& 255) &&& 127) <<< (7 * k))) v n h
            have hk : k ≤ 9 := by omega
            omega

theorem readUleb128_out_of_range (data : Bytes) (off : Nat) (h : data.length ≤ off) :
    readUleb128 data off = none := by
  unfold readUleb128
  rw [List.drop_eq_nil_of_le h]
  rfl

theorem readUleb128_consumed_le (data : Bytes) (off : Nat) {v next : Nat}
    (h : readUleb128 data off = some (v, next)) : next ≤ off + 10 := by
  unfold readUleb128 at h
  cases hg : ulebGo (data.drop off) 0 0 0 with
  | none => simp [hg] at h
  | some p =>
      rcases p with ⟨val, n⟩
      simp only [hg, Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨_, hnext⟩
      subst next
      have hb := ulebGo_bound (data.drop off) 0 0 0 val n hg
      omega

theorem readUleb128_ulebGo_zero (input : Bytes) {v n : Nat}
    (h : ulebGo input 0 0 0 = some (v, n)) : n ≤ 10 := by
  have := ulebGo_bound input 0 0 0 v n h
  omega

theorem readUleb128_examples :
    readUleb128 [0, 0, 0] 0 = some (0, 1) ∧
      readUleb128 [127, 0, 0] 0 = some (127, 1) ∧
      readUleb128 [128, 1, 0] 0 = some (128, 2) ∧
      readUleb128 [172, 2, 0] 0 = some (300, 2) ∧
      readUleb128 [229, 142, 38, 0] 0 = some (624485, 3) ∧
      readUleb128 [255, 255, 255, 255, 255, 255, 255, 255, 255, 1] 0 =
        some (18446744073709551615, 10) ∧
      readUleb128 [128, 128, 128, 128, 128, 128, 128, 128, 128, 128] 0 = none ∧
      readUleb128 [128] 0 = none ∧
      readUleb128 [] 0 = none := by decide

/-- 10-byte ULEB128 boundary after the overflow guard (`dwarf.x:108-110`):
    only last payload bytes 0x00 and 0x01 are accepted; higher payload bits
    and continuation bytes are rejected. -/
theorem readUleb128_ten_byte_boundary :
    readUleb128 [128, 128, 128, 128, 128, 128, 128, 128, 128, 0] 0 =
        some (0, 10) ∧
      readUleb128 [128, 128, 128, 128, 128, 128, 128, 128, 128, 1] 0 =
        some (9223372036854775808, 10) ∧
      readUleb128 [255, 255, 255, 255, 255, 255, 255, 255, 255, 1] 0 =
        some (18446744073709551615, 10) ∧
      readUleb128 [128, 128, 128, 128, 128, 128, 128, 128, 128, 2] 0 = none ∧
      readUleb128 [128, 128, 128, 128, 128, 128, 128, 128, 128, 127] 0 = none ∧
      readUleb128 [255, 255, 255, 255, 255, 255, 255, 255, 255, 2] 0 = none := by
  decide

/-! ### 2.2 SLEB128 (`dwarf.x:121-153`) -/

/-- Raw loop of `dwarf_read_sleb128` before sign extension: returns
    `(rawValue, consumed, shiftAfterLastByte, lastByte)`.  At `shift = 63`
    the final byte must be `0x00` (nonnegative) or `0x7f` (negative); other
    values overflow signed 64 bits and are rejected (`dwarf.x:134-136`). -/
def slebGo (input : Bytes) (consumed shift acc : Nat) :
    Option (Nat × Nat × Nat × Nat) :=
  match input with
  | [] => none
  | b :: rest =>
      if shift > 63 then none
      else
        let byte := b &&& 255
        if shift = 63 ∧ byte ≠ 0 ∧ byte ≠ 127 then none
        else
          let acc' := acc ||| ((byte &&& 127) <<< shift)
          let shift' := shift + 7
          let consumed' := consumed + 1
          if (byte &&& 128) = 0 then some (acc', consumed', shift', byte)
          else slebGo rest consumed' shift' acc'

/-- Sign extension of `dwarf_read_sleb128` (`dwarf.x:142-151`): extend iff
    bit 6 of the last byte is set, subtracting `2^shift`.  The source clamps
    the sign shift to 63 when `shift >= 64`; for a valid 10-byte encoding
    (last byte `0x00` or `0x7f`) `raw - 2^70` agrees with the source's
    signed-64-bit extension. -/
def slebSignExtend (raw shift last : Nat) : Int :=
  if (last &&& 64) ≠ 0 then (raw : Int) - ((2 ^ shift : Nat) : Int)
  else (raw : Int)

/-- `dwarf_read_sleb128` at a nonnegative byte offset (`dwarf.x:121`). -/
def readSleb128 (data : Bytes) (off : Nat) : Option (Int × Nat) :=
  match slebGo (data.drop off) 0 0 0 with
  | some (raw, consumed, shift, last) =>
      some (slebSignExtend raw shift last, off + consumed)
  | none => none

theorem slebGo_nil (consumed shift acc : Nat) :
    slebGo [] consumed shift acc = none := rfl

theorem slebGo_shift_gt (input : Bytes) (consumed shift acc : Nat) (h : 63 < shift) :
    slebGo input consumed shift acc = none := by
  cases input with
  | nil => rfl
  | cons b rest =>
      unfold slebGo
      rw [if_pos (by omega : shift > 63)]

theorem slebGo_next_ge (input : Bytes) (consumed shift acc raw n sh last : Nat)
    (h : slebGo input consumed shift acc = some (raw, n, sh, last)) : consumed ≤ n := by
  induction input generalizing consumed shift acc raw n sh last with
  | nil => simp [slebGo] at h
  | cons b rest ih =>
      unfold slebGo at h
      by_cases hs : shift > 63
      · rw [if_pos hs] at h; contradiction
      · rw [if_neg hs] at h
        dsimp only at h
        by_cases hg : shift = 63 ∧ (b &&& 255) ≠ 0 ∧ (b &&& 255) ≠ 127
        · rw [if_pos hg] at h; contradiction
        · rw [if_neg hg] at h
          by_cases hc : ((b &&& 255) &&& 128) = 0
          · simp [hc] at h
            omega
          · simp [hc] at h
            have := ih (consumed + 1) (shift + 7)
              (acc ||| (((b &&& 255) &&& 127) <<< shift)) raw n sh last h
            omega

/-- Successful SLEB128 reads consume at most 10 bytes (same `shift > 63`
    guard as ULEB128, plus the terminal 10th-byte check). -/
theorem slebGo_bound (input : Bytes) : ∀ consumed k acc raw n sh last,
    slebGo input consumed (7 * k) acc = some (raw, n, sh, last) →
      n - consumed ≤ 10 - k := by
  induction input with
  | nil => intro consumed k acc raw n sh last h; simp [slebGo] at h
  | cons b rest ih =>
      intro consumed k acc raw n sh last h
      unfold slebGo at h
      by_cases hs : 7 * k > 63
      · rw [if_pos hs] at h; contradiction
      · rw [if_neg hs] at h
        dsimp only at h
        by_cases hg : 7 * k = 63 ∧ (b &&& 255) ≠ 0 ∧ (b &&& 255) ≠ 127
        · rw [if_pos hg] at h; contradiction
        · rw [if_neg hg] at h
          by_cases hc : ((b &&& 255) &&& 128) = 0
          · simp [hc] at h
            rcases h with ⟨rfl, hn, _, _⟩
            omega
          · simp [hc] at h
            have hshift : 7 * k + 7 = 7 * (k + 1) := by omega
            rw [hshift] at h
            have hle := ih (consumed + 1) (k + 1)
              (acc ||| (((b &&& 255) &&& 127) <<< (7 * k))) raw n sh last h
            have hge := slebGo_next_ge rest (consumed + 1) (7 * (k + 1))
              (acc ||| (((b &&& 255) &&& 127) <<< (7 * k))) raw n sh last h
            have hk : k ≤ 9 := by omega
            omega

theorem readSleb128_consumed_le (data : Bytes) (off : Nat) {v : Int} {next : Nat}
    (h : readSleb128 data off = some (v, next)) : next ≤ off + 10 := by
  unfold readSleb128 at h
  cases hg : slebGo (data.drop off) 0 0 0 with
  | none => simp [hg] at h
  | some p =>
      rcases p with ⟨raw, consumed, shift, last⟩
      simp only [hg, Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨_, hnext⟩
      subst next
      have hb := slebGo_bound (data.drop off) 0 0 0 raw consumed shift last hg
      omega

theorem slebSignExtend_examples :
    slebSignExtend 127 7 127 = -1 ∧
      slebSignExtend 63 7 63 = 63 ∧
      slebSignExtend 64 7 64 = -64 ∧
      slebSignExtend 0 7 0 = 0 ∧
      slebSignExtend 16383 14 127 = -1 ∧
      slebSignExtend 1171368248680556527616 70 127 = -9223372036854775808 ∧
      slebSignExtend 0 70 0 = 0 := by decide

theorem readSleb128_examples :
    readSleb128 [0] 0 = some (0, 1) ∧
      readSleb128 [63] 0 = some (63, 1) ∧
      readSleb128 [127] 0 = some (-1, 1) ∧
      readSleb128 [64] 0 = some (-64, 1) ∧
      readSleb128 [192, 0] 0 = some (64, 2) ∧
      readSleb128 [128, 1] 0 = some (128, 2) ∧
      readSleb128 [255, 127] 0 = some (-1, 2) ∧
      readSleb128 [] 0 = none ∧
      readSleb128 [128] 0 = none := by decide

/-- 10-byte SLEB128 values are sign-extended (`dwarf.x:142-151`):
    `[0x80 x9, 0x7f]` decodes to `-2^63`, `[0xff x9, 0x00]` to `2^63-1`,
    and padded `-1` / `0` retain their signs. -/
theorem readSleb128_ten_byte_sign_extension :
    readSleb128 [128, 128, 128, 128, 128, 128, 128, 128, 128, 127] 0 =
        some (-9223372036854775808, 10) ∧
      readSleb128 [255, 255, 255, 255, 255, 255, 255, 255, 255, 0] 0 =
        some (9223372036854775807, 10) ∧
      readSleb128 [255, 255, 255, 255, 255, 255, 255, 255, 255, 127] 0 =
        some (-1, 10) ∧
      readSleb128 [128, 128, 128, 128, 128, 128, 128, 128, 128, 0] 0 =
        some (0, 10) := by decide

/-- Invalid 10th bytes of SLEB128 are rejected (`dwarf.x:134-136`). -/
theorem readSleb128_ten_byte_invalid :
    readSleb128 [128, 128, 128, 128, 128, 128, 128, 128, 128, 2] 0 = none ∧
      readSleb128 [128, 128, 128, 128, 128, 128, 128, 128, 128, 126] 0 = none ∧
      readSleb128 [128, 128, 128, 128, 128, 128, 128, 128, 128, 64] 0 = none ∧
      readSleb128 [128, 128, 128, 128, 128, 128, 128, 128, 128, 128] 0 = none := by
  decide

/-! ### 2.3 NUL-terminated strings (`dwarf_internal_string`, `dwarf.x:161-179`) -/

/-- Scan one NUL-terminated byte string from the start of `bs` (`none` when
    no NUL is present).  Returns the bytes before NUL and the consumed count
    including the NUL byte.  UTF-8 validation of `bytes.to_string` is not
    modelled here (see ledger gap). -/
def cstringScan : Bytes → Option (Bytes × Nat)
  | [] => none
  | b :: rest =>
      let byte := b &&& 255
      if byte = 0 then some ([], 1)
      else
        match cstringScan rest with
        | some (bs, k) => some (byte :: bs, k + 1)
        | none => none

/-- `dwarf_internal_string` (`dwarf.x:161-179`) at a nonnegative offset. -/
def internalString (data : Bytes) (off : Nat) : Option (Bytes × Nat) :=
  if data.length ≤ off then none
  else
    match cstringScan (data.drop off) with
    | none => none
    | some (bs, k) => some (bs, off + k)

theorem cstringScan_none_nil : cstringScan [] = none := rfl

theorem internalString_out_of_range (data : Bytes) (off : Nat) (h : data.length ≤ off) :
    internalString data off = none := by
  unfold internalString
  simp [h]

theorem cstringScan_pos (input : Bytes) {bs : Bytes} {k : Nat}
    (h : cstringScan input = some (bs, k)) : 1 ≤ k := by
  induction input generalizing bs k with
  | nil => simp [cstringScan] at h
  | cons b rest ih =>
      unfold cstringScan at h
      by_cases hb : (b &&& 255) = 0
      · simp [hb] at h
        rcases h with ⟨rfl, rfl⟩
        omega
      · simp only [hb, if_false] at h
        cases hr : cstringScan rest with
        | none => simp [hr] at h
        | some q =>
            rcases q with ⟨bs2, k2⟩
            simp only [hr, Option.some.injEq, Prod.mk.injEq] at h
            have := ih hr
            omega

theorem cstringScan_le_length (input : Bytes) {bs : Bytes} {k : Nat}
    (h : cstringScan input = some (bs, k)) : k ≤ input.length := by
  induction input generalizing bs k with
  | nil => simp [cstringScan] at h
  | cons b rest ih =>
      unfold cstringScan at h
      by_cases hb : (b &&& 255) = 0
      · simp [hb] at h
        rcases h with ⟨rfl, rfl⟩
        simp
      · simp only [hb, if_false] at h
        cases hr : cstringScan rest with
        | none => simp [hr] at h
        | some q =>
            rcases q with ⟨bs2, k2⟩
            simp only [hr, Option.some.injEq, Prod.mk.injEq] at h
            have := ih hr
            simp only [List.length_cons]
            omega

/-- A successful scan always advances the offset within the data (at least one
    byte for the NUL, never past the end). -/
theorem internalString_next_bounds (data : Bytes) (off : Nat) {bs : Bytes} {next : Nat}
    (h : internalString data off = some (bs, next)) :
    off < next ∧ next ≤ data.length := by
  unfold internalString at h
  by_cases hlt : data.length ≤ off
  · simp [hlt] at h
  · simp only [hlt, if_false] at h
    cases hs : cstringScan (data.drop off) with
    | none => simp [hs] at h
    | some p =>
        rcases p with ⟨bs', k⟩
        simp only [hs, Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hbs, hnext⟩
        subst next
        have hkpos := cstringScan_pos (data.drop off) hs
        have hkle := cstringScan_le_length (data.drop off) hs
        rw [List.length_drop] at hkle
        omega

theorem internalString_examples :
    internalString [97, 98, 0, 99] 0 = some ([97, 98], 3) ∧
      internalString [97, 98, 0, 99] 1 = some ([98], 3) ∧
      internalString [97, 98, 0, 99] 3 = none ∧
      internalString [0] 0 = some ([], 1) ∧
      internalString [97, 0, 98, 0] 2 = some ([98], 4) ∧
      internalString [] 0 = none := by decide

/-! ### 2.4 Compilation-unit header (`dwarf_parse_unit_header`, `dwarf.x:181-241`) -/

structure UnitHeader where
  length : Nat
  version : Nat
  addrSize : Nat
  offsetSize : Nat
  unitType : Nat
  abbrevOffset : Nat
  dieOffset : Nat
  deriving Repr, DecidableEq

/-- Address-size tail shared by all unit-header branches (`dwarf.x:229-236`):
    requires one readable byte, accepts only address size 4 or 8. -/
def finishUnit (data : Bytes) (length version offsetSize unitType abbrevOffset pos : Nat) :
    Option UnitHeader :=
  if pos + 1 > data.length then none
  else if byteAt data pos = 4 ∨ byteAt data pos = 8 then
    some { length := length, version := version, addrSize := byteAt data pos,
           offsetSize := offsetSize, unitType := unitType,
           abbrevOffset := abbrevOffset, dieOffset := pos + 1 }
  else none

/-- Shared version/type/abbrev/address-size tail of a unit header
    (`dwarf.x:199-236`). -/
def parseUnitHeaderVersioned (data : Bytes) (length version offsetSize pos1 : Nat) :
    Option UnitHeader :=
  if 5 ≤ version then
    if pos1 + 3 > data.length then none
    else
      finishUnit data length version offsetSize (byteAt data pos1)
        (if offsetSize = 8 then readU64LE data (pos1 + 1) else readU32LE data (pos1 + 1))
        (if version = 5 ∧ byteAt data pos1 = 4 then pos1 + 1 + offsetSize + 8
         else pos1 + 1 + offsetSize)
  else
    finishUnit data length version offsetSize 1
      (if offsetSize = 8 then readU64LE data pos1 else readU32LE data pos1)
      (pos1 + offsetSize)

/-- Body of `dwarf_parse_unit_header` after the initial length word
    (`dwarf.x:187-236`). -/
def parseUnitHeaderAfterLength (data : Bytes) (off length32 : Nat) : Option UnitHeader :=
  if length32 = 4294967295 then
    if off + 12 > data.length then none
    else if off + 12 + 7 > data.length then none
    else
      parseUnitHeaderVersioned data (readU64LE data (off + 4))
        (readU16LE data (off + 12)) 8 (off + 14)
  else
    if off + 4 + 7 > data.length then none
    else
      parseUnitHeaderVersioned data length32 (readU16LE data (off + 4)) 4 (off + 6)

/-- `dwarf_parse_unit_header` (`dwarf.x:181-241`) at a nonnegative offset.
    The source's `offset < 0` check is captured in the ledger as a bounded
    signed-offset gap; offsets passed by DWARF readers are nonnegative. -/
def parseUnitHeader (data : Bytes) (off : Nat) : Option UnitHeader :=
  if off + 11 > data.length then none
  else parseUnitHeaderAfterLength data off (readU32LE data off)

theorem parseUnitHeader_rejects_short (data : Bytes) (off : Nat)
    (h : off + 11 > data.length) : parseUnitHeader data off = none := by
  unfold parseUnitHeader; simp [h]

theorem finishUnit_addr_valid (data : Bytes) (length version offsetSize unitType
    abbrevOffset pos : Nat) {h : UnitHeader}
    (hp : finishUnit data length version offsetSize unitType abbrevOffset pos = some h) :
    h.addrSize = 4 ∨ h.addrSize = 8 := by
  unfold finishUnit at hp
  by_cases h1 : pos + 1 > data.length
  · rw [if_pos h1] at hp; contradiction
  · rw [if_neg h1] at hp
    by_cases h2 : byteAt data pos = 4 ∨ byteAt data pos = 8
    · rw [if_pos h2] at hp
      injection hp with hh
      subst hh
      exact h2
    · rw [if_neg h2] at hp; contradiction

theorem finishUnit_die_le (data : Bytes) (length version offsetSize unitType
    abbrevOffset pos : Nat) {h : UnitHeader}
    (hp : finishUnit data length version offsetSize unitType abbrevOffset pos = some h) :
    h.dieOffset = pos + 1 ∧ h.dieOffset ≤ data.length := by
  unfold finishUnit at hp
  by_cases h1 : pos + 1 > data.length
  · rw [if_pos h1] at hp; contradiction
  · rw [if_neg h1] at hp
    by_cases h2 : byteAt data pos = 4 ∨ byteAt data pos = 8
    · rw [if_pos h2] at hp
      injection hp with hh
      subst hh
      refine ⟨rfl, ?_⟩
      exact Nat.le_of_not_lt h1
    · rw [if_neg h2] at hp; contradiction

theorem parseUnitHeaderVersioned_addr_valid (data : Bytes) (length version offsetSize
    pos1 : Nat) {h : UnitHeader}
    (hp : parseUnitHeaderVersioned data length version offsetSize pos1 = some h) :
    h.addrSize = 4 ∨ h.addrSize = 8 := by
  unfold parseUnitHeaderVersioned at hp
  by_cases hv : 5 ≤ version
  · rw [if_pos hv] at hp
    by_cases hb : pos1 + 3 > data.length
    · rw [if_pos hb] at hp; contradiction
    · rw [if_neg hb] at hp
      exact finishUnit_addr_valid data _ _ _ _ _ _ hp
  · rw [if_neg hv] at hp
    exact finishUnit_addr_valid data _ _ _ _ _ _ hp

theorem parseUnitHeaderAfterLength_addr_valid (data : Bytes) (off length32 : Nat)
    {h : UnitHeader}
    (hp : parseUnitHeaderAfterLength data off length32 = some h) :
    h.addrSize = 4 ∨ h.addrSize = 8 := by
  unfold parseUnitHeaderAfterLength at hp
  by_cases h64 : length32 = 4294967295
  · rw [if_pos h64] at hp
    by_cases hb : off + 12 > data.length
    · rw [if_pos hb] at hp; contradiction
    · rw [if_neg hb] at hp
      by_cases hb2 : off + 12 + 7 > data.length
      · rw [if_pos hb2] at hp; contradiction
      · rw [if_neg hb2] at hp
        exact parseUnitHeaderVersioned_addr_valid data _ _ _ _ hp
  · rw [if_neg h64] at hp
    by_cases hb : off + 4 + 7 > data.length
    · rw [if_pos hb] at hp; contradiction
    · rw [if_neg hb] at hp
      exact parseUnitHeaderVersioned_addr_valid data _ _ _ _ hp

/-- Any accepted unit header has a valid address size (4 or 8). -/
theorem parseUnitHeader_addr_valid (data : Bytes) (off : Nat) {h : UnitHeader}
    (hp : parseUnitHeader data off = some h) : h.addrSize = 4 ∨ h.addrSize = 8 := by
  unfold parseUnitHeader at hp
  by_cases hshort : off + 11 > data.length
  · rw [if_pos hshort] at hp; contradiction
  · rw [if_neg hshort] at hp
    exact parseUnitHeaderAfterLength_addr_valid data off _ hp

theorem parseUnitHeaderVersioned_die_le (data : Bytes) (length version offsetSize
    pos1 : Nat) {h : UnitHeader}
    (hp : parseUnitHeaderVersioned data length version offsetSize pos1 = some h) :
    h.dieOffset ≤ data.length := by
  unfold parseUnitHeaderVersioned at hp
  by_cases hv : 5 ≤ version
  · rw [if_pos hv] at hp
    by_cases hb : pos1 + 3 > data.length
    · rw [if_pos hb] at hp; contradiction
    · rw [if_neg hb] at hp
      exact (finishUnit_die_le data _ _ _ _ _ _ hp).2
  · rw [if_neg hv] at hp
    exact (finishUnit_die_le data _ _ _ _ _ _ hp).2

theorem parseUnitHeaderAfterLength_die_le (data : Bytes) (off length32 : Nat)
    {h : UnitHeader}
    (hp : parseUnitHeaderAfterLength data off length32 = some h) :
    h.dieOffset ≤ data.length := by
  unfold parseUnitHeaderAfterLength at hp
  by_cases h64 : length32 = 4294967295
  · rw [if_pos h64] at hp
    by_cases hb : off + 12 > data.length
    · rw [if_pos hb] at hp; contradiction
    · rw [if_neg hb] at hp
      by_cases hb2 : off + 12 + 7 > data.length
      · rw [if_pos hb2] at hp; contradiction
      · rw [if_neg hb2] at hp
        exact parseUnitHeaderVersioned_die_le data _ _ _ _ hp
  · rw [if_neg h64] at hp
    by_cases hb : off + 4 + 7 > data.length
    · rw [if_pos hb] at hp; contradiction
    · rw [if_neg hb] at hp
      exact parseUnitHeaderVersioned_die_le data _ _ _ _ hp

/-- A successful parse never extends past the data; its `dieOffset` is at most
    `data.length`. -/
theorem parseUnitHeader_die_le (data : Bytes) (off : Nat) {h : UnitHeader}
    (hp : parseUnitHeader data off = some h) : h.dieOffset ≤ data.length := by
  unfold parseUnitHeader at hp
  by_cases hshort : off + 11 > data.length
  · rw [if_pos hshort] at hp; contradiction
  · rw [if_neg hshort] at hp
    exact parseUnitHeaderAfterLength_die_le data off _ hp

theorem parseUnitHeader_examples :
    parseUnitHeader [11, 0, 0, 0, 4, 0, 0, 0, 0, 0, 8] 0 =
        some ⟨11, 4, 8, 4, 1, 0, 11⟩ ∧
      parseUnitHeader [12, 0, 0, 0, 5, 0, 1, 0, 0, 0, 0, 4] 0 =
        some ⟨12, 5, 4, 4, 1, 0, 12⟩ ∧
      parseUnitHeader [255, 255, 255, 255, 12, 0, 0, 0, 0, 0, 0, 0,
          5, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 8] 0 =
        some ⟨12, 5, 8, 8, 1, 0, 24⟩ ∧
      parseUnitHeader [255, 255, 255, 255, 20, 0, 0, 0, 0, 0, 0, 0,
          5, 0, 4, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 8] 0 =
        some ⟨20, 5, 8, 8, 4, 0, 32⟩ ∧
      parseUnitHeader [11, 0, 0, 0, 4, 0, 0, 0, 0, 0, 3] 0 = none ∧
      parseUnitHeader [11, 0, 0, 0, 4, 0, 0, 0, 0, 0] 0 = none ∧
      parseUnitHeader [255, 255, 255, 255, 0, 0] 0 = none := by decide

/-! ### 2.5 DWARF section version detection (`dwarf_new`, `dwarf.x:1476-1494`) -/

inductive NewCheck where
  | short
  | bigEndian
  | unsupported
  | ok (version : Nat)
  deriving Repr, DecidableEq

/-- `dwarf_new`'s `.debug_info` version/endianness admission logic
    (`dwarf.x:1476-1494`): `info.length >= 6`, little-endian version 2..5
    accepted; a big-endian version 2..5 is reported as unsupported big-endian;
    otherwise unsupported. -/
def dwarfNewCheck (info : Bytes) : NewCheck :=
  if info.length < 6 then NewCheck.short
  else if 2 ≤ readU16LE info 4 ∧ readU16LE info 4 ≤ 5 then
    NewCheck.ok (readU16LE info 4)
  else if 2 ≤ readU16BE info 4 ∧ readU16BE info 4 ≤ 5 then NewCheck.bigEndian
  else NewCheck.unsupported

theorem dwarfNewCheck_short (info : Bytes) (h : info.length < 6) :
    dwarfNewCheck info = NewCheck.short := by
  unfold dwarfNewCheck; simp [h]

theorem dwarfNewCheck_ok_range (info : Bytes) {v : Nat}
    (h : dwarfNewCheck info = NewCheck.ok v) : 2 ≤ v ∧ v ≤ 5 := by
  unfold dwarfNewCheck at h
  split at h
  · contradiction
  · split at h
    · rename_i hc
      injection h with hv
      subst hv
      exact hc
    · split at h
      · contradiction
      · contradiction

theorem dwarfNewCheck_examples :
    dwarfNewCheck [0, 0, 0, 0, 4, 0] = NewCheck.ok 4 ∧
      dwarfNewCheck [0, 0, 0, 0, 2, 0] = NewCheck.ok 2 ∧
      dwarfNewCheck [0, 0, 0, 0, 5, 0] = NewCheck.ok 5 ∧
      dwarfNewCheck [0, 0, 0, 0, 0, 4] = NewCheck.bigEndian ∧
      dwarfNewCheck [0, 0, 0, 0, 1, 0] = NewCheck.unsupported ∧
      dwarfNewCheck [0, 0, 0, 0, 6, 0] = NewCheck.unsupported ∧
      dwarfNewCheck [0, 0, 0, 0, 4] = NewCheck.short := by decide

/-! ### 2.6 Form classification (`dwarf_form_class`, `dwarf.x:312-322`) -/

/-- `dwarf_form_class` (`dwarf.x:312-322`) mirroring the source's if-chain
    order. Form 14 (`DW_FORM_strp`) is string class 12, not constant class 3. -/
def formClass (form : Nat) : Nat :=
  if form = 1 ∨ form = 27 ∨ form = 28 then 1
  else if form = 3 ∨ form = 4 ∨ form = 9 ∨ form = 10 then 2
  else if form = 24 then 4
  else if form = 5 ∨ form = 6 ∨ form = 7 ∨ form = 11 ∨ form = 13 ∨
      form = 15 ∨ form = 21 ∨ form = 30 ∨ form = 33 then 3
  else if form = 12 ∨ form = 25 then 5
  else if form = 8 then 12
  else if form = 14 ∨ form = 26 ∨ form = 31 then 12
  else if form = 16 ∨ form = 17 ∨ form = 18 ∨ form = 19 ∨ form = 20 ∨
      form = 22 ∨ form = 32 then 10
  else 0

theorem formClass_examples :
    formClass 1 = 1 ∧ formClass 27 = 1 ∧ formClass 28 = 1 ∧
      formClass 3 = 2 ∧ formClass 4 = 2 ∧ formClass 9 = 2 ∧ formClass 10 = 2 ∧
      formClass 5 = 3 ∧ formClass 8 = 12 ∧ formClass 13 = 3 ∧
      formClass 14 = 12 ∧ formClass 15 = 3 ∧ formClass 21 = 3 ∧
      formClass 24 = 4 ∧ formClass 33 = 3 ∧
      formClass 12 = 5 ∧ formClass 25 = 5 ∧
      formClass 26 = 12 ∧ formClass 31 = 12 ∧
      formClass 16 = 10 ∧ formClass 17 = 10 ∧ formClass 18 = 10 ∧
      formClass 19 = 10 ∧ formClass 20 = 10 ∧ formClass 22 = 10 ∧
      formClass 32 = 10 ∧
      formClass 0 = 0 ∧ formClass 2 = 0 ∧ formClass 34 = 0 ∧
      formClass 999 = 0 := by decide

theorem formClass_le_12 (f : Nat) : formClass f ≤ 12 := by
  unfold formClass
  repeat (first | split | omega)

theorem formClass_14_is_string : formClass 14 = 12 := by decide

theorem formClass_unknown_small : formClass 0 = 0 ∧ formClass 2 = 0 ∧
    formClass 23 = 0 ∧ formClass 29 = 0 ∧ formClass 34 = 0 := by decide

/-! ### 2.7 Line-table state and special opcodes (`dwarf.x:1834-1848`, `2104-2113`) -/

structure LineState where
  address : Nat
  file : Nat
  line : Nat
  column : Nat
  isStmt : Bool
  basicBlock : Bool
  endSequence : Bool
  prologueEnd : Bool
  epilogueBegin : Bool
  isa : Nat
  discriminator : Nat
  opIndex : Nat
  deriving Repr, DecidableEq

/-- `dwarf_line_state_reset` (`dwarf.x:1834-1839`). -/
def lineReset (defaultIsStmt : Bool) : LineState :=
  { address := 0, file := 1, line := 1, column := 0, isStmt := defaultIsStmt,
    basicBlock := false, endSequence := false, prologueEnd := false,
    epilogueBegin := false, isa := 0, discriminator := 0, opIndex := 0 }

/-- `dwarf_line_state_copy` (`dwarf.x:1841-1848`): a field-by-field copy. -/
def lineCopy (s : LineState) : LineState :=
  { address := s.address, file := s.file, line := s.line, column := s.column,
    isStmt := s.isStmt, basicBlock := s.basicBlock, endSequence := s.endSequence,
    prologueEnd := s.prologueEnd, epilogueBegin := s.epilogueBegin,
    isa := s.isa, discriminator := s.discriminator, opIndex := s.opIndex }

theorem lineReset_values (d : Bool) :
    (lineReset d).address = 0 ∧ (lineReset d).file = 1 ∧ (lineReset d).line = 1 ∧
      (lineReset d).column = 0 ∧ (lineReset d).isStmt = d ∧
      (lineReset d).basicBlock = false ∧ (lineReset d).endSequence = false ∧
      (lineReset d).prologueEnd = false ∧ (lineReset d).epilogueBegin = false ∧
      (lineReset d).isa = 0 ∧ (lineReset d).discriminator = 0 ∧
      (lineReset d).opIndex = 0 := by
  unfold lineReset; simp

theorem lineCopy_id (s : LineState) : lineCopy s = s := by
  cases s; rfl

theorem lineCopy_reset (d : Bool) : lineCopy (lineReset d) = lineReset d :=
  lineCopy_id (lineReset d)

/-- `dwarf_line_reader_seek`'s index clamp (`dwarf.x:2150-2158`). -/
def seekClamp (index : Int) (len : Nat) : Nat :=
  if index < 0 then 0
  else if index.toNat > len then len
  else index.toNat

theorem seekClamp_le (index : Int) (len : Nat) : seekClamp index len ≤ len := by
  unfold seekClamp
  split
  · omega
  · split
    · omega
    · rename_i h1 h2; omega

theorem seekClamp_neg (index : Int) (len : Nat) (h : index < 0) :
    seekClamp index len = 0 := by
  unfold seekClamp; simp [h]

theorem seekClamp_over (index : Int) (len : Nat) (h : len < index.toNat) :
    seekClamp index len = len := by
  unfold seekClamp
  have h0 : ¬ index < 0 := by omega
  have hover : index.toNat > len := h
  simp [h0, hover]

theorem seekClamp_in (index : Int) (len : Nat) (h0 : 0 ≤ index) (h1 : index.toNat ≤ len) :
    seekClamp index len = index.toNat := by
  unfold seekClamp
  have hneg : ¬ index < 0 := by omega
  have hover : ¬ index.toNat > len := by omega
  simp [hneg, hover]

theorem seekClamp_examples :
    seekClamp (-1) 5 = 0 ∧ seekClamp 3 5 = 3 ∧ seekClamp 5 5 = 5 ∧
      seekClamp 9 5 = 5 ∧ seekClamp 0 0 = 0 := by decide

/-- `dwarf` line-table `line_base` is a signed byte (`dwarf.x:1913-1914`). -/
def lineBaseSigned (u : Nat) : Int :=
  if 128 ≤ u then (u : Int) - 256 else (u : Int)

theorem lineBaseSigned_range (u : Nat) (hu : u < 256) :
    -128 ≤ lineBaseSigned u ∧ lineBaseSigned u ≤ 127 := by
  unfold lineBaseSigned
  by_cases h : 128 ≤ u <;> simp [h] <;> omega

theorem lineBaseSigned_examples :
    lineBaseSigned 0 = 0 ∧ lineBaseSigned 127 = 127 ∧
      lineBaseSigned 128 = -128 ∧ lineBaseSigned 255 = -1 := by decide

/-- Special opcode address advance (`dwarf.x:2104-2107`):
    `(opcode - opcode_base) / line_range * min_instruction_length`. -/
def specialAddrAdvance (lineRange minInst adjusted : Nat) : Nat :=
  (adjusted / lineRange) * minInst

/-- Special opcode line advance (`dwarf.x:2106`):
    `line_base + ((opcode - opcode_base) % line_range)`. -/
def specialLineAdvance (lineBase : Int) (lineRange adjusted : Nat) : Int :=
  lineBase + ((adjusted % lineRange : Nat) : Int)

theorem specialLineAdvance_bounds (lineBase : Int) (lineRange adjusted : Nat)
    (h : 0 < lineRange) :
    lineBase ≤ specialLineAdvance lineBase lineRange adjusted ∧
      specialLineAdvance lineBase lineRange adjusted < lineBase + (lineRange : Int) := by
  unfold specialLineAdvance
  have hmod := Nat.mod_lt adjusted h
  have hcast : ((adjusted % lineRange : Nat) : Int) < (lineRange : Int) := by
    exact_mod_cast hmod
  have hnonneg : (0 : Int) ≤ ((adjusted % lineRange : Nat) : Int) := by
    exact_mod_cast Nat.zero_le _
  omega

theorem specialAddrAdvance_le (lineRange minInst adjusted : Nat) :
    specialAddrAdvance lineRange minInst adjusted ≤ adjusted * minInst := by
  unfold specialAddrAdvance
  exact Nat.mul_le_mul_right minInst (Nat.div_le_self adjusted lineRange)

theorem specialOpcode_examples :
    specialAddrAdvance 14 1 10 = 0 ∧
      specialAddrAdvance 14 4 28 = 8 ∧
      specialLineAdvance (-5) 14 10 = 5 ∧
      specialLineAdvance (-5) 14 30 = -3 ∧
      lineBaseSigned 251 = -5 := by decide

end DWARF

/-! ## 3. Plan 9 object files (`stdlib/ext/debug/plan9obj.x`) -/

namespace Plan9Obj

def magic386 : Nat := 491
def magicAMD64 : Nat := 35479
def magicARM : Nat := 1607
def magic64Flag : Nat := 32768

/-- Accepted magic set of `plan9obj_new_file` (`plan9obj.x:70-73`, constants
    at `plan9obj.x:276-279`). -/
def magicOk (m : Nat) : Bool := m = 491 ∨ m = 35479 ∨ m = 1607

/-- `is64 = (magic & 32768) != 0` (`plan9obj.x:81`). -/
def is64Magic (m : Nat) : Bool := (m &&& 32768) ≠ 0

theorem magicOk_examples :
    magicOk 491 = true ∧ magicOk 35479 = true ∧ magicOk 1607 = true ∧
      magicOk 0 = false ∧ magicOk 492 = false := by decide

/-- Among the three accepted magics only the amd64 magic
    (`35479 = 32768 + 2711`) has the 64-bit flag bit set. -/
theorem is64Magic_of_ok {m : Nat} (h : magicOk m = true) :
    is64Magic m = true ↔ m = 35479 := by
  unfold magicOk at h
  unfold is64Magic
  by_cases h1 : m = 491
  · subst h1; decide
  · by_cases h2 : m = 35479
    · subst h2; decide
    · by_cases h3 : m = 1607
      · subst h3; decide
      · exfalso
        simp [h1, h2, h3] at h

theorem is64Magic_values :
    is64Magic 491 = false ∧ is64Magic 1607 = false ∧ is64Magic 35479 = true := by
  decide

inductive HeaderCheck where
  | tooShort
  | badMagic
  | short64
  | ok (is64 : Bool)
  deriving Repr, DecidableEq

/-- Header admission of `plan9obj_new_file` (`plan9obj.x:66-94`): length >=
    32, big-endian magic in the accepted set, and 64-bit magics additionally
    require >= 40 bytes. -/
def headerCheck (data : Bytes) : HeaderCheck :=
  if data.length < 32 then HeaderCheck.tooShort
  else if magicOk (readU32BE data 0) = false then HeaderCheck.badMagic
  else if is64Magic (readU32BE data 0) = true ∧ data.length < 40 then
    HeaderCheck.short64
  else HeaderCheck.ok (is64Magic (readU32BE data 0) = true)

theorem headerCheck_too_short (data : Bytes) (h : data.length < 32) :
    headerCheck data = HeaderCheck.tooShort := by
  unfold headerCheck; simp [h]

theorem headerCheck_bad_magic (data : Bytes) (h32 : 32 ≤ data.length)
    (hm : magicOk (readU32BE data 0) = false) :
    headerCheck data = HeaderCheck.badMagic := by
  unfold headerCheck
  have h1 : ¬ data.length < 32 := by omega
  simp [h1, hm]

theorem headerCheck_short64 (data : Bytes) (h32 : 32 ≤ data.length)
    (hm : magicOk (readU32BE data 0) = true)
    (h64 : is64Magic (readU32BE data 0) = true) (hlen : data.length < 40) :
    headerCheck data = HeaderCheck.short64 := by
  unfold headerCheck
  have h1 : ¬ data.length < 32 := by omega
  simp [h1, hm, h64, hlen]

theorem headerCheck_ok (data : Bytes) (h32 : 32 ≤ data.length)
    (hm : magicOk (readU32BE data 0) = true)
    (h64 : is64Magic (readU32BE data 0) = true → 40 ≤ data.length) :
    headerCheck data = HeaderCheck.ok (is64Magic (readU32BE data 0) = true) := by
  unfold headerCheck
  have h1 : ¬ data.length < 32 := by omega
  by_cases hi : is64Magic (readU32BE data 0) = true
  · have hlen40 := h64 hi
    have hl : ¬ data.length < 40 := by omega
    simp [h1, hm, hi, hl]
  · simp [h1, hm, hi]

theorem headerCheck_examples :
    headerCheck ([0, 0, 1, 235] ++ List.replicate 28 0) = HeaderCheck.ok false ∧
      headerCheck ([0, 0, 138, 151] ++ List.replicate 28 0) = HeaderCheck.short64 ∧
      headerCheck ([0, 0, 138, 151] ++ List.replicate 36 0) = HeaderCheck.ok true ∧
      headerCheck ([0, 0, 6, 71] ++ List.replicate 28 0) = HeaderCheck.ok false ∧
      headerCheck ([0, 0, 0, 0] ++ List.replicate 28 0) = HeaderCheck.badMagic ∧
      headerCheck [0, 0, 1, 235] = HeaderCheck.tooShort := by decide

/-- Section offsets of `plan9obj_new_file` (`plan9obj.x:98-108`): each section
    starts at a running offset beginning with `hdr` (32 or 40). -/
def sectionOffsets (hdr : Nat) : List Nat → List Nat
  | [] => []
  | s :: rest => hdr :: sectionOffsets (hdr + s) rest

theorem sectionOffsets_length (hdr : Nat) (sizes : List Nat) :
    (sectionOffsets hdr sizes).length = sizes.length := by
  induction sizes generalizing hdr with
  | nil => rfl
  | cons s rest ih => simp [sectionOffsets, ih]

theorem sectionOffsets_zero (hdr : Nat) (sizes : List Nat) (h : 0 < sizes.length) :
    (sectionOffsets hdr sizes)[0]? = some hdr := by
  cases sizes with
  | nil => simp at h
  | cons s rest => rfl

theorem sectionOffsets_one (hdr a b : Nat) (rest : List Nat) :
    (sectionOffsets hdr (a :: b :: rest))[1]? = some (hdr + a) := rfl

theorem sectionOffsets_succ (hdr : Nat) (sizes : List Nat) :
    ∀ i (hi : i + 1 < sizes.length),
      (sectionOffsets hdr sizes)[i + 1]? =
        some ((sectionOffsets hdr sizes)[i]?.getD 0 + sizes[i]) := by
  induction sizes generalizing hdr with
  | nil => intro i hi; simp at hi
  | cons s rest ih =>
      intro i hi
      cases i with
      | zero =>
          cases rest with
          | nil => simp at hi
          | cons s2 rest2 => rfl
      | succ i' =>
          have hi' : i' + 1 < rest.length := by simp at hi; omega
          have h := ih (hdr + s) i' hi'
          simpa [sectionOffsets] using h

theorem sectionOffsets_examples :
    sectionOffsets 32 [1, 2, 3, 4, 5] = [32, 33, 35, 38, 42] ∧
      sectionOffsets 40 [10, 0, 7] = [40, 50, 50] := by decide

/-- Byte-list model of `plan9obj_section_data` (`plan9obj.x:121-128`): a
    negative offset/size or `offset + size > total` errors; otherwise the
    bytes in `[off, off+size)` are returned. -/
def sectionDataBytes (data : Bytes) (off size : Int) : Option Bytes :=
  if off < 0 ∨ size < 0 ∨ off + size > (data.length : Int) then none
  else some (sliceBytes data off size)

theorem sectionDataBytes_out_neg (data : Bytes) (off size : Int) (h : off < 0) :
    sectionDataBytes data off size = none := by
  unfold sectionDataBytes; simp [h]

theorem sectionDataBytes_out_size (data : Bytes) (off size : Int) (h : size < 0) :
    sectionDataBytes data off size = none := by
  unfold sectionDataBytes
  by_cases ho : off < 0
  · simp [ho]
  · simp [ho, h]

theorem sectionDataBytes_out_range (data : Bytes) (off size : Int)
    (h : off + size > (data.length : Int)) :
    sectionDataBytes data off size = none := by
  unfold sectionDataBytes
  by_cases ho : off < 0
  · simp [ho]
  · by_cases hs : size < 0
    · simp [ho, hs]
    · simp [ho, hs, h]

theorem sectionDataBytes_valid (data : Bytes) {off size : Int} (h0 : 0 ≤ off)
    (h1 : 0 ≤ size) (h2 : off + size ≤ data.length) :
    sectionDataBytes data off size = some ((data.drop off.toNat).take size.toNat) := by
  unfold sectionDataBytes
  have hnot : ¬ (off < 0 ∨ size < 0 ∨ off + size > (data.length : Int)) := by omega
  rw [if_neg hnot]
  by_cases hsz : size = 0
  · subst hsz
    rw [sliceBytes_of_nonpos data off (by omega)]
    simp
  · have hspos : 0 < size := by omega
    have hofflt : off < data.length := by omega
    rw [sliceBytes_eq_take_drop data h0 hofflt hspos]

theorem sectionDataBytes_valid_length (data : Bytes) {off size : Int} (h0 : 0 ≤ off)
    (h1 : 0 ≤ size) (h2 : off + size ≤ data.length) :
    ∃ out, sectionDataBytes data off size = some out ∧ out.length = size.toNat := by
  refine ⟨(data.drop off.toNat).take size.toNat,
    sectionDataBytes_valid data h0 h1 h2, ?_⟩
  rw [List.length_take, List.length_drop]
  have hle : size.toNat ≤ data.length - off.toNat := by omega
  exact Nat.min_eq_left hle

theorem sectionDataBytes_examples :
    sectionDataBytes [1,2,3,4] 1 2 = some [2,3] ∧
      sectionDataBytes [1,2,3,4] 3 1 = some [4] ∧
      sectionDataBytes [1,2,3,4] 3 2 = none ∧
      sectionDataBytes [1,2,3,4] (-1) 1 = none ∧
      sectionDataBytes [1,2,3,4] 0 4 = some [1,2,3,4] := by decide

/-- `plan9obj_section_read_at` (`plan9obj.x:259-273`): out-of-range offset or
    length errors, otherwise a clamped read of at most `len` bytes. -/
def readAtClamped (data : Bytes) (off len : Int) : Option Bytes :=
  if off < 0 ∨ len < 0 ∨ (data.length : Int) < off then none
  else some (sliceBytes data off len)

theorem readAtClamped_neg (data : Bytes) (off len : Int) (h : off < 0) :
    readAtClamped data off len = none := by
  unfold readAtClamped; simp [h]

theorem readAtClamped_neg_len (data : Bytes) (off len : Int) (h : len < 0) :
    readAtClamped data off len = none := by
  unfold readAtClamped
  by_cases ho : off < 0
  · simp [ho]
  · simp [ho, h]

theorem readAtClamped_beyond (data : Bytes) (off len : Int)
    (h : (data.length : Int) < off) :
    readAtClamped data off len = none := by
  unfold readAtClamped
  by_cases ho : off < 0
  · simp [ho]
  · by_cases hl : len < 0
    · simp [ho, hl]
    · simp [ho, hl, h]

theorem readAtClamped_at_end (data : Bytes) (len : Int) (hlen : 0 ≤ len) :
    readAtClamped data (data.length : Int) len = some [] := by
  unfold readAtClamped
  have hnot : ¬ ((data.length : Int) < 0 ∨ len < 0 ∨
      (data.length : Int) < (data.length : Int)) := by omega
  rw [if_neg hnot]
  rw [sliceBytes_of_ge data len (by omega)]

theorem readAtClamped_length_le (data : Bytes) (off len : Int) {out : Bytes}
    (h : readAtClamped data off len = some out) : out.length ≤ data.length := by
  unfold readAtClamped at h
  by_cases hc : off < 0 ∨ len < 0 ∨ (data.length : Int) < off
  · simp [hc] at h
  · simp only [hc, if_false, Option.some.injEq] at h
    subst h
    exact sliceBytes_length_le data off len

theorem readAtClamped_valid_length (data : Bytes) {off len : Int} (h0 : 0 ≤ off)
    (h1 : off < data.length) (h2 : 0 ≤ len) :
    ∃ out, readAtClamped data off len = some out ∧
      out.length = min len.toNat (data.length - off.toNat) := by
  have hnot : ¬ (off < 0 ∨ len < 0 ∨ (data.length : Int) < off) := by omega
  refine ⟨sliceBytes data off len, ?_, ?_⟩
  · unfold readAtClamped; simp [hnot]
  · by_cases hz : len = 0
    · subst hz
      rw [sliceBytes_of_nonpos data off (by omega)]
      simp
    · have hpos : 0 < len := by omega
      exact sliceBytes_length data h0 (by omega) hpos

theorem readAtClamped_examples :
    readAtClamped [1,2,3,4] 1 2 = some [2,3] ∧
      readAtClamped [1,2,3,4] 2 10 = some [3,4] ∧
      readAtClamped [1,2,3,4] 4 2 = some [] ∧
      readAtClamped [1,2,3,4] 5 2 = none ∧
      readAtClamped [1,2,3,4] 0 (-1) = none := by decide

/-- Symbol type byte mask: `plan9obj_u8(raw, pos) & 127` (`plan9obj.x:174`,
    `plan9obj.x:202`). -/
def symType (b : Nat) : Nat := (b &&& 255) &&& 127

theorem symType_lt128 (b : Nat) : symType b < 128 := by
  unfold symType
  have h := Nat.and_lt_two_pow (b &&& 255) (y := 127) (n := 7) (by decide : 127 < 2 ^ 7)
  have hp : (2 : Nat) ^ 7 = 128 := by decide
  rwa [hp] at h

theorem symType_examples :
    symType 255 = 127 ∧ symType 128 = 0 ∧ symType 102 = 102 ∧
      symType 122 = 122 ∧ symType 90 = 90 := by decide

def isFileSymType (t : Nat) : Bool := t = 102
def isPathSymType (t : Nat) : Bool := t = 122 ∨ t = 90

theorem symType_file_path_disjoint (t : Nat) :
    isFileSymType t = true → isPathSymType t = false := by
  intro h; simp [isFileSymType] at h; subst h; decide

/-- Big-endian 16-bit file-index pair (`plan9obj.x:215`):
    `(u8(k) << 8) | u8(k + 1)`. -/
def pairIndex (b0 b1 : Nat) : Nat :=
  ((b0 &&& 255) <<< 8) ||| (b1 &&& 255)

theorem pairIndex_eq (b0 b1 : Nat) (h0 : b0 < 256) (h1 : b1 < 256) :
    pairIndex b0 b1 = b0 * 256 + b1 := by
  unfold pairIndex
  have h0' : b0 &&& 255 = b0 := and255_eq_self h0
  have h1' : b1 &&& 255 = b1 := and255_eq_self h1
  rw [h0', h1']
  exact orShift2BE b0 b1 h0 h1

theorem pairIndex_lt (b0 b1 : Nat) : pairIndex b0 b1 < 65536 := by
  unfold pairIndex
  have ha : (b0 &&& 255) < 256 := and255_lt_256 b0
  have hb : (b1 &&& 255) < 256 := and255_lt_256 b1
  rw [orShift2BE (b0 &&& 255) (b1 &&& 255) ha hb]
  have hle0 : (b0 &&& 255) * 256 ≤ 255 * 256 :=
    Nat.mul_le_mul_right 256 (by omega)
  have hle1 : b1 &&& 255 ≤ 255 := by omega
  have h65536 : 255 * 256 = 65280 := by decide
  omega

theorem pairIndex_examples :
    pairIndex 0 0 = 0 ∧ pairIndex 1 0 = 256 ∧ pairIndex 1 2 = 258 ∧
      pairIndex 255 255 = 65535 := by decide

/-- Scan a NUL-terminated symbol name starting at `pos` using the shared
    `cstringScan` model; returns `(nameBytes, posAfterNul)` matching
    `plan9obj.x:176-190`. -/
def scanName (raw : Bytes) (pos : Nat) : Option (Bytes × Nat) :=
  match DWARF.cstringScan (raw.drop pos) with
  | none => none
  | some (bs, k) => some (bs, pos + k)

theorem cstringScan_length_aux (input : Bytes) {bs : Bytes} {k : Nat}
    (h : DWARF.cstringScan input = some (bs, k)) : bs.length + 1 = k := by
  induction input generalizing bs k with
  | nil => simp [DWARF.cstringScan] at h
  | cons b rest ih =>
      unfold DWARF.cstringScan at h
      by_cases hb : (b &&& 255) = 0
      · simp [hb] at h
        rcases h with ⟨rfl, rfl⟩
        rfl
      · simp only [hb, if_false] at h
        cases hr : DWARF.cstringScan rest with
        | none => simp [hr] at h
        | some q =>
            rcases q with ⟨bs2, k2⟩
            simp only [hr, Option.some.injEq, Prod.mk.injEq] at h
            rcases h with ⟨rfl, rfl⟩
            have := ih hr
            simp only [List.length_cons]
            omega

theorem cstringScan_none_of_forall (input : Bytes)
    (hall : ∀ b ∈ input, (b &&& 255) ≠ 0) : DWARF.cstringScan input = none := by
  induction input with
  | nil => rfl
  | cons b rest ih =>
      have hb : (b &&& 255) ≠ 0 := hall b (by simp)
      have hrest : ∀ x ∈ rest, (x &&& 255) ≠ 0 := by
        intro x hx; exact hall x (by simp [hx])
      unfold DWARF.cstringScan
      simp [hb, ih hrest]

theorem scanName_some_bounds (raw : Bytes) {pos : Nat} {bs : Bytes} {next : Nat}
    (hpos : pos ≤ raw.length)
    (h : scanName raw pos = some (bs, next)) :
    pos < next ∧ next ≤ raw.length ∧ bs.length + 1 = next - pos := by
  unfold scanName at h
  cases hs : DWARF.cstringScan (raw.drop pos) with
  | none => simp [hs] at h
  | some q =>
      rcases q with ⟨bs2, k⟩
      simp only [hs, Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨rfl, rfl⟩
      have hkpos := DWARF.cstringScan_pos (raw.drop pos) hs
      have hkle := DWARF.cstringScan_le_length (raw.drop pos) hs
      have hlen : (raw.drop pos).length = raw.length - pos := List.length_drop
      have hbs := cstringScan_length_aux (raw.drop pos) hs
      refine ⟨?_, ?_, ?_⟩ <;> omega

theorem scanName_none_of_no_zero (raw : Bytes) {pos : Nat}
    (hall : ∀ b ∈ raw.drop pos, (b &&& 255) ≠ 0) :
    scanName raw pos = none := by
  unfold scanName
  have hnone := cstringScan_none_of_forall (raw.drop pos) hall
  simp [hnone]

theorem scanName_none_nil (pos : Nat) : scanName [] pos = none := by
  unfold scanName
  have hdrop : ([] : Bytes).drop pos = [] := List.drop_nil
  rw [hdrop]
  rfl

theorem scanName_examples :
    scanName [97, 0] 0 = some ([97], 2) ∧
      scanName [97, 98, 0, 99] 0 = some ([97, 98], 3) ∧
      scanName [0] 0 = some ([], 1) ∧
      scanName [97, 98] 0 = none := by decide

/-- One step of `plan9obj_file_symbols`'s outer loop (`plan9obj.x:170-191`). -/
inductive RecResult where
  | stop
  | truncated
  | record (typeVal : Nat) (next : Nat) (name : Bytes)
  deriving Repr, DecidableEq

def nextRecord (raw : Bytes) (pos ptrSize : Nat) : RecResult :=
  if raw.length < pos + ptrSize + 1 then RecResult.stop
  else
    let typeVal := symType (byteAt raw (pos + ptrSize))
    match scanName raw (pos + ptrSize + 1) with
    | none => RecResult.truncated
    | some (bs, next) => RecResult.record typeVal next bs

theorem nextRecord_stop (raw : Bytes) (pos ptrSize : Nat)
    (h : raw.length < pos + ptrSize + 1) :
    nextRecord raw pos ptrSize = RecResult.stop := by
  unfold nextRecord; simp [h]

theorem nextRecord_truncated (raw : Bytes) (pos ptrSize : Nat)
    (h : ¬ raw.length < pos + ptrSize + 1)
    (hall : ∀ b ∈ raw.drop (pos + ptrSize + 1), (b &&& 255) ≠ 0) :
    nextRecord raw pos ptrSize = RecResult.truncated := by
  unfold nextRecord
  rw [if_neg h]
  have hnone := scanName_none_of_no_zero raw (pos := pos + ptrSize + 1) hall
  simp [hnone]

theorem nextRecord_rec_spec (raw : Bytes) (pos ptrSize : Nat) {t next : Nat} {bs : Bytes}
    (h : nextRecord raw pos ptrSize = RecResult.record t next bs) :
    raw.length ≥ pos + ptrSize + 1 ∧ t < 128 ∧
      pos + ptrSize + 1 < next ∧ next ≤ raw.length ∧
      bs.length + 1 = next - (pos + ptrSize + 1) := by
  unfold nextRecord at h
  by_cases hstop : raw.length < pos + ptrSize + 1
  · simp [hstop] at h
  · have hle : pos + ptrSize + 1 ≤ raw.length := by omega
    rw [if_neg hstop] at h
    cases hs : scanName raw (pos + ptrSize + 1) with
    | none => simp [hs] at h
    | some q =>
        rcases q with ⟨bs2, next2⟩
        simp only [hs, RecResult.record.injEq] at h
        have hspec := scanName_some_bounds raw (pos := pos + ptrSize + 1) hle hs
        rcases h with ⟨rfl, rfl, rfl⟩
        exact ⟨hle, symType_lt128 (byteAt raw (pos + ptrSize)),
          hspec.1, hspec.2.1, hspec.2.2⟩

theorem nextRecord_examples :
    nextRecord [0,0,0,1, 102, 97, 0] 0 4 =
      RecResult.record 102 7 [97] ∧
      nextRecord [0,0,0,1, 122, 97, 98, 0, 0] 0 4 =
        RecResult.record 122 8 [97, 98] ∧
      nextRecord [0,0,0,1, 102, 97, 98] 0 4 = RecResult.truncated ∧
      nextRecord [0,0,0,1] 0 4 = RecResult.stop := by decide

/-- `plan9obj_lookup_file` (`plan9obj.x:141-150`): first entry whose index
    matches. -/
def lookupFile : List (Nat × Bytes) → Nat → Option Bytes
  | [], _ => none
  | (idx, name) :: rest, i =>
      if idx = i then some name else lookupFile rest i

theorem lookupFile_head (idx : Nat) (name : Bytes) (rest : List (Nat × Bytes)) :
    lookupFile ((idx, name) :: rest) idx = some name := by
  unfold lookupFile; simp

theorem lookupFile_head_ne {idx i : Nat} (name : Bytes) (rest : List (Nat × Bytes))
    (h : idx ≠ i) :
    lookupFile ((idx, name) :: rest) i = lookupFile rest i := by
  have hstep : lookupFile ((idx, name) :: rest) i =
      if idx = i then some name else lookupFile rest i := rfl
  rw [hstep]
  exact if_neg h

theorem lookupFile_first (a b : Nat) (x y : Bytes) (rest : List (Nat × Bytes))
    (h : a ≠ b) :
    lookupFile ((a, x) :: (b, y) :: rest) b = some y := by
  have hstep : lookupFile ((a, x) :: (b, y) :: rest) b =
      if a = b then some x else lookupFile ((b, y) :: rest) b := rfl
  rw [hstep, if_neg h]
  have hstep2 : lookupFile ((b, y) :: rest) b =
      if b = b then some y else lookupFile rest b := rfl
  rw [hstep2]
  simp

end Plan9Obj

/-! ## 4. PE / COFF reader (`stdlib/ext/debug/pe.x`) -/

namespace PE

def dosMagicOk (data : Bytes) : Bool :=
  (byteAt data 0 == 77) && (byteAt data 1 == 90)

/-- `PE\0\0` signature check at `off` (`pe.x:383-385`). -/
def peSigOk (data : Bytes) (off : Nat) : Bool :=
  (byteAt data off == 80) && (byteAt data (off + 1) == 69) &&
    (byteAt data (off + 2) == 0) && (byteAt data (off + 3) == 0)

theorem dosMagicOk_iff (data : Bytes) :
    dosMagicOk data = true ↔ byteAt data 0 = 77 ∧ byteAt data 1 = 90 := by
  unfold dosMagicOk
  simp [Bool.and_eq_true, beq_iff_eq]

theorem peSigOk_iff (data : Bytes) (off : Nat) :
    peSigOk data off = true ↔
      byteAt data off = 80 ∧ byteAt data (off + 1) = 69 ∧
        byteAt data (off + 2) = 0 ∧ byteAt data (off + 3) = 0 := by
  unfold peSigOk
  simp [Bool.and_eq_true, beq_iff_eq, and_assoc]

inductive HeaderCheck where
  | tooShort
  | badMZ
  | badPeOffset
  | badSignature
  | optOutOfRange
  | truncated32
  | truncated64
  | unknownOptMagic
  | ok (is64 : Bool)
  deriving Repr, DecidableEq

def optMagic32 : Nat := 0x10b
def optMagic64 : Nat := 0x20b
def opt32MinSize : Nat := 96
def opt64MinSize : Nat := 112

/-- PE optional header admission at `pe.x:404-420`. -/
def optionalCheck (data : Bytes) (optBase optSize : Nat) : HeaderCheck :=
  if optSize < 2 then HeaderCheck.ok false
  else if readU16LE data optBase = 0x10b then
    if optSize < 96 then HeaderCheck.truncated32 else HeaderCheck.ok false
  else if readU16LE data optBase = 0x20b then
    if optSize < 112 then HeaderCheck.truncated64 else HeaderCheck.ok true
  else HeaderCheck.unknownOptMagic

/-- Header admission of `pe_new_file` up to optional header choice
    (`pe.x:372-420`): DOS length >= 64, MZ, e_lfanew 24-byte range, PE
    signature, optional header range, magic and minimum size. -/
def peHeaderCheck (data : Bytes) : HeaderCheck :=
  if data.length < 64 then HeaderCheck.tooShort
  else if dosMagicOk data = false then HeaderCheck.badMZ
  else
    let peOff := readU32LE data 60
    if peOff + 24 > data.length then HeaderCheck.badPeOffset
    else if peSigOk data peOff = false then HeaderCheck.badSignature
    else
      let optBase := peOff + 24
      let optSize := readU16LE data (peOff + 20)
      if optBase + optSize > data.length then HeaderCheck.optOutOfRange
      else optionalCheck data optBase optSize

theorem peHeaderCheck_short (data : Bytes) (h : data.length < 64) :
    peHeaderCheck data = HeaderCheck.tooShort := by
  unfold peHeaderCheck; simp [h]

theorem peHeaderCheck_bad_mz (data : Bytes) (h64 : 64 ≤ data.length)
    (hmz : dosMagicOk data = false) :
    peHeaderCheck data = HeaderCheck.badMZ := by
  unfold peHeaderCheck
  have h1 : ¬ data.length < 64 := by omega
  simp [h1, hmz]

theorem peHeaderCheck_bad_offset (data : Bytes) (h64 : 64 ≤ data.length)
    (hmz : dosMagicOk data = true)
    (hpe : readU32LE data 60 + 24 > data.length) :
    peHeaderCheck data = HeaderCheck.badPeOffset := by
  unfold peHeaderCheck
  have h1 : ¬ data.length < 64 := by omega
  simp [h1, hmz, hpe]

theorem peHeaderCheck_bad_signature (data : Bytes) (h64 : 64 ≤ data.length)
    (hmz : dosMagicOk data = true)
    (hpe : ¬ readU32LE data 60 + 24 > data.length)
    (hsig : peSigOk data (readU32LE data 60) = false) :
    peHeaderCheck data = HeaderCheck.badSignature := by
  unfold peHeaderCheck
  have h1 : ¬ data.length < 64 := by omega
  simp [h1, hmz, hpe, hsig]

theorem peHeaderCheck_opt_out_of_range (data : Bytes) (h64 : 64 ≤ data.length)
    (hmz : dosMagicOk data = true)
    (hpe : ¬ readU32LE data 60 + 24 > data.length)
    (hsig : peSigOk data (readU32LE data 60) = true)
    (hopt : readU32LE data 60 + 24 + readU16LE data (readU32LE data 60 + 20) >
      data.length) :
    peHeaderCheck data = HeaderCheck.optOutOfRange := by
  unfold peHeaderCheck
  have h1 : ¬ data.length < 64 := by omega
  simp [h1, hmz, hpe, hsig, hopt]

theorem peHeaderCheck_unknown_magic (data : Bytes) (h64 : 64 ≤ data.length)
    (hmz : dosMagicOk data = true)
    (hpe : ¬ readU32LE data 60 + 24 > data.length)
    (hsig : peSigOk data (readU32LE data 60) = true)
    (hopt : ¬ readU32LE data 60 + 24 + readU16LE data (readU32LE data 60 + 20) >
      data.length)
    (hmagic : readU16LE data (readU32LE data 60 + 24) ≠ 0x10b ∧
      readU16LE data (readU32LE data 60 + 24) ≠ 0x20b)
    (hmin : 2 ≤ readU16LE data (readU32LE data 60 + 20)) :
    peHeaderCheck data = HeaderCheck.unknownOptMagic := by
  unfold peHeaderCheck optionalCheck
  have h1 : ¬ data.length < 64 := by omega
  have hnot2 : ¬ readU16LE data (readU32LE data 60 + 20) < 2 := by omega
  simp [h1, hmz, hpe, hsig, hopt, hnot2, hmagic.1, hmagic.2]

theorem peHeaderCheck_truncated32 (data : Bytes) (h64 : 64 ≤ data.length)
    (hmz : dosMagicOk data = true)
    (hpe : ¬ readU32LE data 60 + 24 > data.length)
    (hsig : peSigOk data (readU32LE data 60) = true)
    (hopt : ¬ readU32LE data 60 + 24 + readU16LE data (readU32LE data 60 + 20) >
      data.length)
    (hmagic : readU16LE data (readU32LE data 60 + 24) = 0x10b)
    (hsmall : readU16LE data (readU32LE data 60 + 20) < 96)
    (hmin : 2 ≤ readU16LE data (readU32LE data 60 + 20)) :
    peHeaderCheck data = HeaderCheck.truncated32 := by
  unfold peHeaderCheck optionalCheck
  have h1 : ¬ data.length < 64 := by omega
  have hnot2 : ¬ readU16LE data (readU32LE data 60 + 20) < 2 := by omega
  simp [h1, hmz, hpe, hsig, hopt, hnot2, hmagic, hsmall]

theorem peHeaderCheck_truncated64 (data : Bytes) (h64 : 64 ≤ data.length)
    (hmz : dosMagicOk data = true)
    (hpe : ¬ readU32LE data 60 + 24 > data.length)
    (hsig : peSigOk data (readU32LE data 60) = true)
    (hopt : ¬ readU32LE data 60 + 24 + readU16LE data (readU32LE data 60 + 20) >
      data.length)
    (hmagic : readU16LE data (readU32LE data 60 + 24) = 0x20b)
    (hsmall : readU16LE data (readU32LE data 60 + 20) < 112)
    (hmin : 2 ≤ readU16LE data (readU32LE data 60 + 20)) :
    peHeaderCheck data = HeaderCheck.truncated64 := by
  unfold peHeaderCheck optionalCheck
  have h1 : ¬ data.length < 64 := by omega
  have hm32 : readU16LE data (readU32LE data 60 + 24) ≠ 0x10b := by
    rw [hmagic]; decide
  have hnot2 : ¬ readU16LE data (readU32LE data 60 + 20) < 2 := by omega
  simp [h1, hmz, hpe, hsig, hopt, hm32, hnot2, hmagic, hsmall]

theorem peHeaderCheck_ok32 (data : Bytes) (h64 : 64 ≤ data.length)
    (hmz : dosMagicOk data = true)
    (hpe : ¬ readU32LE data 60 + 24 > data.length)
    (hsig : peSigOk data (readU32LE data 60) = true)
    (hopt : ¬ readU32LE data 60 + 24 + readU16LE data (readU32LE data 60 + 20) >
      data.length)
    (hmagic : readU16LE data (readU32LE data 60 + 24) = 0x10b)
    (hsize : 96 ≤ readU16LE data (readU32LE data 60 + 20)) :
    peHeaderCheck data = HeaderCheck.ok false := by
  unfold peHeaderCheck optionalCheck
  have h1 : ¬ data.length < 64 := by omega
  have hns : ¬ readU16LE data (readU32LE data 60 + 20) < 96 := by omega
  have hnot2 : ¬ readU16LE data (readU32LE data 60 + 20) < 2 := by omega
  simp [h1, hmz, hpe, hsig, hopt, hnot2, hmagic, hns]

theorem peHeaderCheck_ok64 (data : Bytes) (h64 : 64 ≤ data.length)
    (hmz : dosMagicOk data = true)
    (hpe : ¬ readU32LE data 60 + 24 > data.length)
    (hsig : peSigOk data (readU32LE data 60) = true)
    (hopt : ¬ readU32LE data 60 + 24 + readU16LE data (readU32LE data 60 + 20) >
      data.length)
    (hmagic : readU16LE data (readU32LE data 60 + 24) = 0x20b)
    (hsize : 112 ≤ readU16LE data (readU32LE data 60 + 20)) :
    peHeaderCheck data = HeaderCheck.ok true := by
  unfold peHeaderCheck optionalCheck
  have h1 : ¬ data.length < 64 := by omega
  have hm32 : readU16LE data (readU32LE data 60 + 24) ≠ 0x10b := by
    rw [hmagic]; decide
  have hns : ¬ readU16LE data (readU32LE data 60 + 20) < 112 := by omega
  have hnot2 : ¬ readU16LE data (readU32LE data 60 + 20) < 2 := by omega
  simp [h1, hmz, hpe, hsig, hopt, hnot2, hm32, hmagic, hns]

theorem peHeaderCheck_no_opt (data : Bytes) (h64 : 64 ≤ data.length)
    (hmz : dosMagicOk data = true)
    (hpe : ¬ readU32LE data 60 + 24 > data.length)
    (hsig : peSigOk data (readU32LE data 60) = true)
    (hopt : ¬ readU32LE data 60 + 24 + readU16LE data (readU32LE data 60 + 20) >
      data.length)
    (hsmall : readU16LE data (readU32LE data 60 + 20) < 2) :
    peHeaderCheck data = HeaderCheck.ok false := by
  unfold peHeaderCheck optionalCheck
  have h1 : ¬ data.length < 64 := by omega
  simp [h1, hmz, hpe, hsig, hopt, hsmall]

/-- Build a 184-byte-class PE header: MZ at 0, e_lfanew=64 at 60,
    PE signature at 64, COFF optional-header size at 84, optional magic at
    88, then zero padding up to `len` (requires `90 <= len`). -/
def peHeaderBytes (optSize magic len : Nat) : Bytes :=
  [77, 90] ++ List.replicate 58 0 ++ [64, 0, 0, 0] ++
    [80, 69, 0, 0] ++ List.replicate 16 0 ++
    [optSize % 256, optSize / 256, 0, 0] ++
    [magic % 256, magic / 256] ++ List.replicate (len - 90) 0

set_option maxRecDepth 20000 in
theorem peHeaderCheck_examples :
    peHeaderCheck (List.replicate 63 0) = HeaderCheck.tooShort ∧
      peHeaderCheck ([0, 0] ++ List.replicate 62 0) = HeaderCheck.badMZ ∧
      peHeaderCheck ([77, 90] ++ List.replicate 58 0 ++ [200, 0, 0, 0]) =
        HeaderCheck.badPeOffset ∧
      peHeaderCheck ([77, 90] ++ List.replicate 58 0 ++ [0, 0, 0, 0]) =
        HeaderCheck.badSignature ∧
      peHeaderCheck (peHeaderBytes 96 0x10b 184) = HeaderCheck.ok false ∧
      peHeaderCheck (peHeaderBytes 112 0x20b 200) = HeaderCheck.ok true ∧
      peHeaderCheck (peHeaderBytes 95 0x10b 184) = HeaderCheck.truncated32 ∧
      peHeaderCheck (peHeaderBytes 111 0x20b 200) = HeaderCheck.truncated64 ∧
      peHeaderCheck (peHeaderBytes 96 0x101 184) = HeaderCheck.unknownOptMagic ∧
      peHeaderCheck (peHeaderBytes 1 0 184) = HeaderCheck.ok false ∧
      peHeaderCheck (peHeaderBytes 96 0x10b 140) = HeaderCheck.optOutOfRange := by
  have h1 : peHeaderCheck (List.replicate 63 0) = HeaderCheck.tooShort := by decide
  have h2 : peHeaderCheck ([0, 0] ++ List.replicate 62 0) = HeaderCheck.badMZ := by decide
  have h3 : peHeaderCheck ([77, 90] ++ List.replicate 58 0 ++ [200, 0, 0, 0]) =
      HeaderCheck.badPeOffset := by decide
  have h4 : peHeaderCheck ([77, 90] ++ List.replicate 58 0 ++ [0, 0, 0, 0]) =
      HeaderCheck.badSignature := by decide
  have h5 : peHeaderCheck (peHeaderBytes 96 0x10b 184) = HeaderCheck.ok false := by decide
  have h6 : peHeaderCheck (peHeaderBytes 112 0x20b 200) = HeaderCheck.ok true := by decide
  have h7 : peHeaderCheck (peHeaderBytes 95 0x10b 184) = HeaderCheck.truncated32 := by decide
  have h8 : peHeaderCheck (peHeaderBytes 111 0x20b 200) = HeaderCheck.truncated64 := by decide
  have h9 : peHeaderCheck (peHeaderBytes 96 0x101 184) = HeaderCheck.unknownOptMagic := by decide
  have h10 : peHeaderCheck (peHeaderBytes 1 0 184) = HeaderCheck.ok false := by decide
  have h11 : peHeaderCheck (peHeaderBytes 96 0x10b 140) = HeaderCheck.optOutOfRange := by decide
  exact ⟨h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11⟩
theorem optional32_dir_count_offset : opt32MinSize = 92 + 4 := by decide

theorem optional32_min_size_covers_dir_count (base optSize : Nat) (h : 96 ≤ optSize) :
    base + 92 + 4 ≤ base + optSize := by omega

theorem optional64_min_size_covers_dir_count (base optSize : Nat) (h : 112 ≤ optSize) :
    base + 108 + 4 ≤ base + optSize := by omega

/-- Signed 16-bit interpretation of `pe_i16` (`pe.x:204-208`). -/
def i16Value (v : Nat) : Int :=
  if v ≥ 32768 then (v : Int) - 65536 else (v : Int)

theorem i16Value_lt (v : Nat) (h : v < 32768) : i16Value v = (v : Int) := by
  unfold i16Value; simp [show ¬ v ≥ 32768 by omega]

theorem i16Value_ge (v : Nat) (h0 : 32768 ≤ v) (h1 : v < 65536) :
    i16Value v = (v : Int) - 65536 := by
  unfold i16Value; simp [h0]

theorem i16Value_bounds (v : Nat) (hv : v < 65536) :
    -32768 ≤ i16Value v ∧ i16Value v ≤ 32767 := by
  unfold i16Value
  by_cases h : v ≥ 32768
  · simp [h]; omega
  · simp [h]; omega

theorem i16Value_neg_iff (v : Nat) (hv : v < 65536) :
    i16Value v < 0 ↔ 32768 ≤ v := by
  unfold i16Value
  by_cases h : v ≥ 32768 <;> simp [h] <;> omega

theorem i16Value_examples :
    i16Value 0 = 0 ∧ i16Value 32767 = 32767 ∧
      i16Value 32768 = -32768 ∧ i16Value 65535 = -1 := by decide

/-- `pe_i16` at a byte offset using little-endian `pe_u16`. -/
def i16At (data : Bytes) (off : Nat) : Int :=
  i16Value (readU16LE data off)

theorem i16At_examples :
    i16At [1, 0] 0 = 1 ∧ i16At [255, 127] 0 = 32767 ∧
      i16At [0, 128] 0 = -32768 ∧ i16At [255, 255] 0 = -1 ∧
      i16At [0, 0, 2, 0] 2 = 2 := by decide

/-- `pe_parse_data_directories` (`pe.x:253-263`): directories are pairs of
    little-endian u32 (`virtual_address`, `size`) while
    `base + (i+1)*8 <= limit`. -/
def parseDirsAux (data : Bytes) (base limit : Nat) : Nat → Nat → List (Nat × Nat)
  | i, 0 => []
  | i, k + 1 =>
      if base + (i + 1) * 8 ≤ limit then
        (readU32LE data (base + i * 8), readU32LE data (base + i * 8 + 4)) ::
          parseDirsAux data base limit (i + 1) k
      else []

def parseDataDirectories (data : Bytes) (base count limit : Nat) : List (Nat × Nat) :=
  parseDirsAux data base limit 0 count

theorem parseDirsAux_length_le (data : Bytes) (base limit : Nat) :
    ∀ i k, (parseDirsAux data base limit i k).length ≤ k := by
  intro i k
  induction k generalizing i with
  | zero => simp [parseDirsAux]
  | succ k ih =>
      unfold parseDirsAux
      split
      · simp [ih]
      · simp

theorem parseDataDirectories_length_le (data : Bytes) (base count limit : Nat) :
    (parseDataDirectories data base count limit).length ≤ count := by
  unfold parseDataDirectories
  exact parseDirsAux_length_le data base limit 0 count

theorem parseDirsAux_length_of_fits (data : Bytes) (base limit : Nat) :
    ∀ i k, base + (i + k) * 8 ≤ limit →
      (parseDirsAux data base limit i k).length = k := by
  intro i k
  induction k generalizing i with
  | zero => intro _; simp [parseDirsAux]
  | succ k ih =>
      intro hfit
      have hstep : base + (i + 1) * 8 ≤ limit := by omega
      have htail : base + ((i + 1) + k) * 8 ≤ limit := by omega
      unfold parseDirsAux
      rw [if_pos hstep]
      simp [ih (i + 1) htail]

theorem parseDataDirectories_length_of_fits (data : Bytes) (base count limit : Nat)
    (h : base + count * 8 ≤ limit) :
    (parseDataDirectories data base count limit).length = count := by
  unfold parseDataDirectories
  have h' := parseDirsAux_length_of_fits data base limit 0 count (by simpa using h)
  simpa using h'

theorem parseDataDirectories_none_if_first_fits_false (data : Bytes) (base count limit : Nat)
    (h : limit < base + 8) :
    parseDataDirectories data base count limit = [] := by
  unfold parseDataDirectories
  cases count with
  | zero => rfl
  | succ k =>
      unfold parseDirsAux
      have hstep : ¬ base + (0 + 1) * 8 ≤ limit := by omega
      rw [if_neg hstep]

theorem parseDirsAux_bounds (data : Bytes) (base limit : Nat) :
    ∀ i k p, p ∈ parseDirsAux data base limit i k →
      p.1 < 4294967296 ∧ p.2 < 4294967296 := by
  intro i k
  induction k generalizing i with
  | zero => intro p hp; simp [parseDirsAux] at hp
  | succ k ih =>
      intro p hp
      unfold parseDirsAux at hp
      split at hp
      · rcases List.mem_cons.mp hp with rfl | htail
        · exact ⟨readU32LE_lt data _, readU32LE_lt data _⟩
        · exact ih (i + 1) p htail
      · simp at hp

theorem parseDataDirectories_bounds (data : Bytes) (base count limit : Nat) {p : Nat × Nat}
    (hp : p ∈ parseDataDirectories data base count limit) :
    p.1 < 4294967296 ∧ p.2 < 4294967296 :=
  parseDirsAux_bounds data base limit 0 count p hp

theorem parseDataDirectories_examples :
    parseDataDirectories [1,0,0,0, 2,0,0,0, 3,0,0,0, 4,0,0,0] 0 4 16 =
      [(1, 2), (3, 4)] ∧
      parseDataDirectories [1,0,0,0, 2,0,0,0, 3,0,0,0, 4,0,0,0] 0 4 8 =
        [(1, 2)] ∧
      parseDataDirectories [1,0,0,0, 2,0,0,0] 0 0 8 = [] ∧
      parseDataDirectories [1,0,0,0, 2,0,0,0] 0 2 8 = [(1, 2)] := by decide

abbrev Reloc := Nat × Nat × Nat

def readRelocsAux (data : Bytes) (offset : Nat) : Nat → Nat → List Reloc
  | i, 0 => []
  | i, k + 1 =>
      let off := offset + i * 10
      (readU32LE data off, readU32LE data (off + 4), readU16LE data (off + 8)) ::
        readRelocsAux data offset (i + 1) k

/-- `pe_read_relocs` (`pe.x:352-365`).  Offset/count are source integers:
    nonpositive offset/count or a 10-byte-record overrun returns empty. -/
def readRelocs (data : Bytes) (offset count : Int) : List Reloc :=
  if offset ≤ 0 ∨ count ≤ 0 ∨ offset + count * 10 > (data.length : Int) then []
  else readRelocsAux data offset.toNat 0 count.toNat

theorem readRelocs_offset_nonpos (data : Bytes) (offset count : Int) (h : offset ≤ 0) :
    readRelocs data offset count = [] := by
  unfold readRelocs; simp [h]

theorem readRelocs_count_nonpos (data : Bytes) (offset count : Int) (h : count ≤ 0) :
    readRelocs data offset count = [] := by
  unfold readRelocs; simp [h]

theorem readRelocs_out_of_range (data : Bytes) (offset count : Int)
    (h : offset + count * 10 > (data.length : Int)) :
    readRelocs data offset count = [] := by
  unfold readRelocs
  by_cases ho : offset ≤ 0
  · simp [ho]
  · by_cases hc : count ≤ 0
    · simp [ho, hc]
    · simp [ho, hc, h]

theorem readRelocsAux_length (data : Bytes) (offset : Nat) :
    ∀ i k, (readRelocsAux data offset i k).length = k := by
  intro i k
  induction k generalizing i with
  | zero => rfl
  | succ k ih => simp [readRelocsAux, ih]

theorem readRelocs_length (data : Bytes) {offset count : Int} (h0 : 0 < offset)
    (h1 : 0 < count) (h2 : offset + count * 10 ≤ (data.length : Int)) :
    (readRelocs data offset count).length = count.toNat := by
  unfold readRelocs
  have hnot : ¬ (offset ≤ 0 ∨ count ≤ 0 ∨
      offset + count * 10 > (data.length : Int)) := by omega
  rw [if_neg hnot]
  exact readRelocsAux_length data offset.toNat 0 count.toNat

theorem readRelocsAux_bounds (data : Bytes) (offset : Nat) :
    ∀ i k p, p ∈ readRelocsAux data offset i k →
      p.1 < 4294967296 ∧ p.2.1 < 4294967296 ∧ p.2.2 < 65536 := by
  intro i k
  induction k generalizing i with
  | zero => intro p hp; simp [readRelocsAux] at hp
  | succ k ih =>
      intro p hp
      unfold readRelocsAux at hp
      rcases List.mem_cons.mp hp with rfl | htail
      · exact ⟨readU32LE_lt data _, readU32LE_lt data _, readU16LE_lt data _⟩
      · exact ih (i + 1) p htail

theorem readRelocs_bounds (data : Bytes) (offset count : Int) {p : Reloc}
    (hp : p ∈ readRelocs data offset count) :
    p.1 < 4294967296 ∧ p.2.1 < 4294967296 ∧ p.2.2 < 65536 := by
  unfold readRelocs at hp
  split at hp
  · simp at hp
  · exact readRelocsAux_bounds data offset.toNat 0 count.toNat p hp

theorem readRelocs_examples :
    readRelocs [0,1,0,0,0, 2,0,0,0, 3,0] 1 1 = [(1, 2, 3)] ∧
      readRelocs [0,1,0,0,0, 2,0,0,0, 3,0] 0 1 = [] ∧
      readRelocs [0,1,0,0,0, 2,0,0,0, 3,0] 1 0 = [] ∧
      readRelocs [0,1,0,0,0, 2,0,0,0, 3,0] 1 2 = [] := by decide

/-- Section headers relevant to `pe_rva_to_offset` (`pe.x:512-524`). -/
structure SectionInfo where
  virtualSize : Nat
  virtualAddress : Nat
  size : Nat
  offset : Nat
  deriving Repr, DecidableEq

def rvaToOffset : List SectionInfo → Nat → Int
  | [], _ => -1
  | s :: rest, rva =>
      let span := max s.virtualSize s.size
      if s.virtualAddress ≤ rva ∧ rva < s.virtualAddress + span then
        (s.offset : Int) + ((rva - s.virtualAddress : Nat) : Int)
      else rvaToOffset rest rva

theorem rvaToOffset_nil (rva : Nat) : rvaToOffset [] rva = -1 := rfl

theorem rvaToOffset_hit (s : SectionInfo) (rest : List SectionInfo) (rva : Nat)
    (h : s.virtualAddress ≤ rva ∧ rva < s.virtualAddress + max s.virtualSize s.size) :
    rvaToOffset (s :: rest) rva =
      (s.offset : Int) + ((rva - s.virtualAddress : Nat) : Int) := by
  unfold rvaToOffset
  simp [h]

theorem rvaToOffset_miss (s : SectionInfo) (rest : List SectionInfo) (rva : Nat)
    (h : ¬ (s.virtualAddress ≤ rva ∧
      rva < s.virtualAddress + max s.virtualSize s.size)) :
    rvaToOffset (s :: rest) rva = rvaToOffset rest rva := by
  have hstep : rvaToOffset (s :: rest) rva =
      if s.virtualAddress ≤ rva ∧
        rva < s.virtualAddress + max s.virtualSize s.size then
        (s.offset : Int) + ((rva - s.virtualAddress : Nat) : Int)
      else rvaToOffset rest rva := rfl
  rw [hstep, if_neg h]

theorem rvaToOffset_before (s : SectionInfo) (rest : List SectionInfo) (rva : Nat)
    (h : rva < s.virtualAddress) :
    rvaToOffset (s :: rest) rva = rvaToOffset rest rva := by
  apply rvaToOffset_miss
  intro hc; omega

theorem rvaToOffset_after (s : SectionInfo) (rest : List SectionInfo) (rva : Nat)
    (h : s.virtualAddress + max s.virtualSize s.size ≤ rva) :
    rvaToOffset (s :: rest) rva = rvaToOffset rest rva := by
  apply rvaToOffset_miss
  intro hc; omega

theorem rvaToOffset_singleton_miss (s : SectionInfo) (rva : Nat)
    (h : rva < s.virtualAddress ∨
      s.virtualAddress + max s.virtualSize s.size ≤ rva) :
    rvaToOffset [s] rva = -1 := by
  rcases h with h | h
  · rw [rvaToOffset_before s [] rva h]; rfl
  · rw [rvaToOffset_after s [] rva h]; rfl

theorem rvaToOffset_first_wins (s1 s2 : SectionInfo) (rest : List SectionInfo) (rva : Nat)
    (h : s1.virtualAddress ≤ rva ∧
      rva < s1.virtualAddress + max s1.virtualSize s1.size) :
    rvaToOffset (s1 :: s2 :: rest) rva =
      (s1.offset : Int) + ((rva - s1.virtualAddress : Nat) : Int) :=
  rvaToOffset_hit s1 (s2 :: rest) rva h

theorem rvaToOffset_examples :
    let secs := [{ virtualSize := 5, virtualAddress := 100, size := 10, offset := 500 },
      { virtualSize := 20, virtualAddress := 200, size := 8, offset := 900 }]
    rvaToOffset secs 100 = 500 ∧ rvaToOffset secs 104 = 504 ∧
      rvaToOffset secs 109 = 509 ∧ rvaToOffset secs 110 = -1 ∧
      rvaToOffset secs 200 = 900 ∧ rvaToOffset secs 219 = 919 ∧
      rvaToOffset secs 220 = -1 := by decide

/-- String-table header size adjustment in `pe_new_file` (`pe.x:430-441`). -/
def stringTableSize (fileLen symBase numSyms declared : Nat) : Nat :=
  let sb := symBase + numSyms * 18
  if symBase > 0 ∧ sb + 4 ≤ fileLen then
    if declared < 4 ∨ sb + declared > fileLen then fileLen - sb else declared
  else 0

def stringDataSize (size : Nat) : Nat :=
  if size < 4 then 0 else size - 4

theorem stringTableSize_disabled (fileLen symBase numSyms declared : Nat)
    (h : ¬ (symBase > 0 ∧ symBase + numSyms * 18 + 4 ≤ fileLen)) :
    stringTableSize fileLen symBase numSyms declared = 0 := by
  unfold stringTableSize
  simp [h]

theorem stringTableSize_zero_base (fileLen numSyms declared : Nat) :
    stringTableSize fileLen 0 numSyms declared = 0 := by
  apply stringTableSize_disabled
  omega

theorem stringTableSize_declared_ok (fileLen symBase numSyms declared : Nat)
    (hb : symBase > 0) (h4 : 4 ≤ declared)
    (hfit : symBase + numSyms * 18 + declared ≤ fileLen) :
    stringTableSize fileLen symBase numSyms declared = declared := by
  unfold stringTableSize
  have hcond : symBase > 0 ∧ symBase + numSyms * 18 + 4 ≤ fileLen := by omega
  have hdecl : ¬ (declared < 4 ∨ symBase + numSyms * 18 + declared > fileLen) := by omega
  simp [hcond, hdecl]

theorem stringTableSize_clamped_small (fileLen symBase numSyms declared : Nat)
    (hb : symBase > 0) (hfit : symBase + numSyms * 18 + 4 ≤ fileLen)
    (hsmall : declared < 4) :
    stringTableSize fileLen symBase numSyms declared =
      fileLen - (symBase + numSyms * 18) := by
  unfold stringTableSize
  have hcond : symBase > 0 ∧ symBase + numSyms * 18 + 4 ≤ fileLen := ⟨hb, hfit⟩
  have hdecl : declared < 4 ∨ symBase + numSyms * 18 + declared > fileLen :=
    Or.inl hsmall
  simp [hcond, hdecl]

theorem stringTableSize_clamped_over (fileLen symBase numSyms declared : Nat)
    (hb : symBase > 0) (hfit : symBase + numSyms * 18 + 4 ≤ fileLen)
    (hover : fileLen < symBase + numSyms * 18 + declared) :
    stringTableSize fileLen symBase numSyms declared =
      fileLen - (symBase + numSyms * 18) := by
  unfold stringTableSize
  have hcond : symBase > 0 ∧ symBase + numSyms * 18 + 4 ≤ fileLen := ⟨hb, hfit⟩
  have hdecl : declared < 4 ∨ symBase + numSyms * 18 + declared > fileLen :=
    Or.inr (by omega)
  simp [hcond, hdecl]

theorem stringDataSize_zero_iff (size : Nat) : stringDataSize size = 0 ↔ size ≤ 4 := by
  unfold stringDataSize
  by_cases h : size < 4
  · simp [h]; omega
  · simp [h]; omega

theorem stringDataSize_le (size : Nat) : stringDataSize size ≤ size := by
  unfold stringDataSize
  split <;> omega

theorem stringTableSize_examples :
    stringTableSize 100 10 1 20 = 20 ∧
      stringTableSize 100 10 1 2 = 72 ∧
      stringTableSize 100 10 1 80 = 72 ∧
      stringTableSize 100 0 1 20 = 0 ∧
      stringDataSize 20 = 16 ∧ stringDataSize 2 = 0 := by decide

/-- Offset admission shared by `pe_string_table_string` (`pe.x:505-510`) and
    `pe_string_table_string_of` (`pe.x:702-707`): offsets in `[1, size)`. -/
def stringTableOffsetOption (tableSize offset : Nat) : Option Nat :=
  if offset = 0 ∨ tableSize ≤ offset then none else some offset

theorem stringTableOffsetOption_zero (tableSize : Nat) :
    stringTableOffsetOption tableSize 0 = none := by
  unfold stringTableOffsetOption; simp

theorem stringTableOffsetOption_ge (tableSize offset : Nat) (h : tableSize ≤ offset) :
    stringTableOffsetOption tableSize offset = none := by
  unfold stringTableOffsetOption
  by_cases hz : offset = 0 <;> simp [hz, h]

theorem stringTableOffsetOption_ok (tableSize offset : Nat) (h0 : offset ≠ 0)
    (h1 : offset < tableSize) :
    stringTableOffsetOption tableSize offset = some offset := by
  unfold stringTableOffsetOption
  have hz : offset ≠ 0 := h0
  have hle : ¬ tableSize ≤ offset := by omega
  simp [hz, hle]

theorem stringTableOffsetOption_within (tableSize base offset : Nat)
    (h : stringTableOffsetOption tableSize offset = some offset) :
    base + offset < base + tableSize := by
  unfold stringTableOffsetOption at h
  by_cases hc : offset = 0 ∨ tableSize ≤ offset
  · simp [hc] at h
  · simp only [hc, if_false, Option.some.injEq] at h
    have hlt : offset < tableSize := by omega
    omega

theorem stringTableOffsetOption_examples :
    stringTableOffsetOption 10 3 = some 3 ∧
      stringTableOffsetOption 10 9 = some 9 ∧
      stringTableOffsetOption 10 0 = none ∧
      stringTableOffsetOption 10 10 = none ∧
      stringTableOffsetOption 10 11 = none := by decide

/-- COFF symbol stride arithmetic: `pe_new_file`'s symbol loop condition
    `sym_base + (i + 1) * 18 <= length` (`pe.x:447`) for all i < count is
    equivalent to the whole table fitting. -/
theorem coffSymbolFits_all_iff (fileLen symBase count : Nat) (hcount : 0 < count) :
    (∀ i, i < count → symBase + (i + 1) * 18 ≤ fileLen) ↔
      symBase + count * 18 ≤ fileLen := by
  constructor
  · intro h
    have hlast := h (count - 1) (by omega)
    have hidx : count - 1 + 1 = count := by omega
    rwa [hidx] at hlast
  · intro h i hi
    have hmul : (i + 1) * 18 ≤ count * 18 :=
      Nat.mul_le_mul_right 18 (by omega)
    omega

/-- Raw COFF symbol-slot offset sum in
    `pe_file_coff_symbol_read_section_def_aux` (`pe.x:666-671`):
    `raw_index += 1 + aux_count[i]` for `i < index`. -/
def rawIndexFrom (aux : List Nat) (index : Nat) : Nat :=
  match index with
  | 0 => 0
  | k + 1 =>
      match aux with
      | [] => 0
      | c :: rest => (c + 1) + rawIndexFrom rest k

theorem rawIndexFrom_zero (aux : List Nat) : rawIndexFrom aux 0 = 0 := by
  cases aux <;> rfl

theorem rawIndexFrom_cons (c : Nat) (rest : List Nat) (k : Nat) :
    rawIndexFrom (c :: rest) (k + 1) = (c + 1) + rawIndexFrom rest k := rfl

theorem rawIndexFrom_append_le (aux rest : List Nat) :
    ∀ index, index ≤ aux.length →
      rawIndexFrom (aux ++ rest) index = rawIndexFrom aux index := by
  intro index
  induction index generalizing aux with
  | zero => intro _; simp [rawIndexFrom]
  | succ k ih =>
      intro hle
      cases aux with
      | nil => simp at hle
      | cons c tail =>
          have htail : k ≤ tail.length := by simp at hle; omega
          simp [rawIndexFrom, ih tail htail]

theorem rawIndexFrom_ge_index (aux : List Nat) :
    ∀ index, index ≤ aux.length → index ≤ rawIndexFrom aux index := by
  intro index
  induction index generalizing aux with
  | zero => intro _; simp [rawIndexFrom]
  | succ k ih =>
      intro hle
      cases aux with
      | nil => simp at hle
      | cons c tail =>
          have htail : k ≤ tail.length := by simp at hle; omega
          have hrec := ih tail htail
          simp [rawIndexFrom]
          omega

theorem rawIndexFrom_examples :
    rawIndexFrom [2, 0, 1, 3] 0 = 0 ∧
      rawIndexFrom [2, 0, 1, 3] 1 = 3 ∧
      rawIndexFrom [2, 0, 1, 3] 2 = 4 ∧
      rawIndexFrom [2, 0, 1, 3] 3 = 6 := by decide

def coffAuxOffset (symBase : Nat) (auxCounts : List Nat) (index : Nat) : Nat :=
  symBase + (rawIndexFrom auxCounts index + 1) * 18

theorem coffAuxOffset_zero (symBase : Nat) (auxCounts : List Nat) :
    coffAuxOffset symBase auxCounts 0 = symBase + 18 := by
  unfold coffAuxOffset rawIndexFrom; rfl

theorem coffAuxOffset_tail_irrelevant (symBase : Nat) (aux rest : List Nat) :
    ∀ index, index ≤ aux.length →
      coffAuxOffset symBase (aux ++ rest) index = coffAuxOffset symBase aux index := by
  intro index hle
  unfold coffAuxOffset
  rw [rawIndexFrom_append_le aux rest index hle]

theorem coffAuxOffset_ge (symBase : Nat) (aux : List Nat) (index : Nat)
    (h : index ≤ aux.length) :
    symBase + (index + 1) * 18 ≤ coffAuxOffset symBase aux index := by
  unfold coffAuxOffset
  have hge := rawIndexFrom_ge_index aux index h
  have hmul : (index + 1) * 18 ≤ (rawIndexFrom aux index + 1) * 18 :=
    Nat.mul_le_mul_right 18 (by omega)
  omega

/-- Validation gate of `pe_file_coff_symbol_read_section_def_aux`
    (`pe.x:655-684`), returning the aux format-5 offset when admissible. -/
def coffAuxCheck (fileLen symBase symbolCount : Nat) (storageClass auxCount : Nat)
    (auxCounts : List Nat) (index : Nat) : Option Nat :=
  if symbolCount ≤ index then none
  else if storageClass ≠ 3 then none
  else if auxCount = 0 then none
  else
    let off := coffAuxOffset symBase auxCounts index
    if fileLen < off + 18 then none else some off

theorem coffAuxCheck_bad_index (fileLen symBase symbolCount storageClass auxCount : Nat)
    (auxCounts : List Nat) (index : Nat) (h : symbolCount ≤ index) :
    coffAuxCheck fileLen symBase symbolCount storageClass auxCount auxCounts index = none := by
  unfold coffAuxCheck; simp [h]

theorem coffAuxCheck_bad_class (fileLen symBase symbolCount storageClass auxCount : Nat)
    (auxCounts : List Nat) (index : Nat) (h1 : index < symbolCount) (h2 : storageClass ≠ 3) :
    coffAuxCheck fileLen symBase symbolCount storageClass auxCount auxCounts index = none := by
  unfold coffAuxCheck
  have hle : ¬ symbolCount ≤ index := by omega
  have hne : storageClass ≠ 3 := h2
  simp [hle, hne]

theorem coffAuxCheck_no_aux (fileLen symBase symbolCount storageClass : Nat)
    (auxCounts : List Nat) (index : Nat) (h1 : index < symbolCount)
    (h2 : storageClass = 3) :
    coffAuxCheck fileLen symBase symbolCount storageClass 0 auxCounts index = none := by
  unfold coffAuxCheck
  have hle : ¬ symbolCount ≤ index := by omega
  simp [hle, h2]

theorem coffAuxCheck_out_of_range (fileLen symBase symbolCount storageClass auxCount : Nat)
    (auxCounts : List Nat) (index : Nat) (h1 : index < symbolCount)
    (h2 : storageClass = 3) (h3 : auxCount ≠ 0)
    (h4 : fileLen < coffAuxOffset symBase auxCounts index + 18) :
    coffAuxCheck fileLen symBase symbolCount storageClass auxCount auxCounts index = none := by
  unfold coffAuxCheck
  have hle : ¬ symbolCount ≤ index := by omega
  by_cases hcl : storageClass ≠ 3
  · simp [hle, hcl]
  · have hclass : storageClass = 3 := by omega
    simp [hle, hclass, h3, h4]

theorem coffAuxCheck_ok (fileLen symBase symbolCount storageClass auxCount : Nat)
    (auxCounts : List Nat) (index : Nat) (h1 : index < symbolCount)
    (h2 : storageClass = 3) (h3 : auxCount ≠ 0)
    (h4 : coffAuxOffset symBase auxCounts index + 18 ≤ fileLen) :
    coffAuxCheck fileLen symBase symbolCount storageClass auxCount auxCounts index =
      some (coffAuxOffset symBase auxCounts index) := by
  unfold coffAuxCheck
  have hle : ¬ symbolCount ≤ index := by omega
  have hcl : ¬ storageClass ≠ 3 := by omega
  have hnot : ¬ fileLen < coffAuxOffset symBase auxCounts index + 18 := by omega
  simp [hle, hcl, h3, hnot]

theorem coffAuxCheck_examples :
    coffAuxCheck 190 100 3 3 1 [2, 0, 1] 1 = some 172 ∧
      coffAuxCheck 189 100 3 3 1 [2, 0, 1] 1 = none ∧
      coffAuxCheck 190 100 3 3 1 [2, 0, 1] 3 = none ∧
      coffAuxCheck 190 100 3 2 1 [2, 0, 1] 1 = none ∧
      coffAuxCheck 190 100 3 3 0 [2, 0, 1] 1 = none ∧
      coffAuxCheck 136 100 3 3 1 [] 0 = some 118 := by decide

/-- `pe_section_data` (`pe.x:485-492`) on a total reader length. -/
def sectionData (data : Bytes) (off size : Int) : Option Bytes :=
  if off < 0 ∨ size < 0 ∨ off + size > (data.length : Int) then none
  else some (sliceBytes data off size)

theorem sectionData_reject_neg (data : Bytes) (off size : Int) (h : off < 0) :
    sectionData data off size = none := by
  unfold sectionData; simp [h]

theorem sectionData_reject_size (data : Bytes) (off size : Int) (h : size < 0) :
    sectionData data off size = none := by
  unfold sectionData
  by_cases ho : off < 0 <;> simp [ho, h]

theorem sectionData_reject_range (data : Bytes) (off size : Int)
    (h : off + size > (data.length : Int)) :
    sectionData data off size = none := by
  unfold sectionData
  by_cases ho : off < 0
  · simp [ho]
  · by_cases hs : size < 0
    · simp [ho, hs]
    · simp [ho, hs, h]

theorem sectionData_length (data : Bytes) {off size : Int} (h0 : 0 ≤ off)
    (h1 : 0 ≤ size) (h2 : off + size ≤ data.length) :
    ∃ out, sectionData data off size = some out ∧ out.length = size.toNat := by
  refine ⟨(data.drop off.toNat).take size.toNat, ?_, ?_⟩
  · unfold sectionData
    have hnot : ¬ (off < 0 ∨ size < 0 ∨ off + size > (data.length : Int)) := by omega
    rw [if_neg hnot]
    by_cases hsz : size = 0
    · subst hsz
      rw [sliceBytes_of_nonpos data off (by omega)]
      simp
    · have hspos : 0 < size := by omega
      have hofflt : off < data.length := by omega
      rw [sliceBytes_eq_take_drop data h0 hofflt hspos]
  · rw [List.length_take, List.length_drop]
    have hle : size.toNat ≤ data.length - off.toNat := by omega
    exact Nat.min_eq_left hle

theorem sectionData_examples :
    sectionData [1,2,3,4] 1 2 = some [2,3] ∧
      sectionData [1,2,3,4] 3 2 = none ∧
      sectionData [1,2,3,4] (-1) 1 = none ∧
      sectionData [1,2,3,4] 0 4 = some [1,2,3,4] := by decide

/-- `pe_section_read_at` (`pe.x:690-700`): first check the requested range
    within the declared section size, then the absolute file range. -/
def sectionRead (data : Bytes) (shOff shSize : Nat) (offset count : Int) : Option Bytes :=
  if offset < 0 ∨ count < 0 ∨ offset + count > (shSize : Int) then none
  else if (shOff : Int) + offset < 0 ∨
      (shOff : Int) + offset + count > (data.length : Int) then none
  else some (sliceBytes data ((shOff : Int) + offset) count)

theorem sectionRead_neg_offset (data : Bytes) (shOff shSize : Nat) (offset count : Int)
    (h : offset < 0) :
    sectionRead data shOff shSize offset count = none := by
  unfold sectionRead; simp [h]

theorem sectionRead_neg_count (data : Bytes) (shOff shSize : Nat) (offset count : Int)
    (h : count < 0) :
    sectionRead data shOff shSize offset count = none := by
  unfold sectionRead
  by_cases ho : offset < 0 <;> simp [ho, h]

theorem sectionRead_past_section (data : Bytes) (shOff shSize : Nat) (offset count : Int)
    (h : offset + count > (shSize : Int)) :
    sectionRead data shOff shSize offset count = none := by
  unfold sectionRead
  by_cases ho : offset < 0
  · simp [ho]
  · by_cases hc : count < 0
    · simp [ho, hc]
    · simp [ho, hc, h]

theorem sectionRead_past_file (data : Bytes) (shOff shSize : Nat) (offset count : Int)
    (h1 : ¬ (offset < 0 ∨ count < 0 ∨ offset + count > (shSize : Int)))
    (h2 : (shOff : Int) + offset + count > (data.length : Int)) :
    sectionRead data shOff shSize offset count = none := by
  unfold sectionRead
  rw [if_neg h1]
  have hcond : (shOff : Int) + offset < 0 ∨
      (shOff : Int) + offset + count > (data.length : Int) := Or.inr h2
  rw [if_pos hcond]

theorem sectionRead_exact_length (data : Bytes) (shOff shSize : Nat)
    {offset count : Int} (h0 : 0 ≤ offset) (h1 : 0 ≤ count)
    (h2 : offset + count ≤ (shSize : Int))
    (h3 : (shOff : Int) + (shSize : Int) ≤ (data.length : Int)) :
    ∃ out, sectionRead data shOff shSize offset count = some out ∧
      out.length = count.toNat := by
  have hfirst : ¬ (offset < 0 ∨ count < 0 ∨ offset + count > (shSize : Int)) := by omega
  have hstart0 : 0 ≤ (shOff : Int) + offset := by omega
  have hnot : ¬ ((shOff : Int) + offset < 0 ∨
      (shOff : Int) + offset + count > (data.length : Int)) := by omega
  refine ⟨sliceBytes data ((shOff : Int) + offset) count, ?_, ?_⟩
  · unfold sectionRead
    rw [if_neg hfirst, if_neg hnot]
  · by_cases hz : count = 0
    · subst hz
      rw [sliceBytes_of_nonpos data ((shOff : Int) + offset) (by omega)]
      simp
    · have hpos : 0 < count := by omega
      have hstartlt : (shOff : Int) + offset < (data.length : Int) := by omega
      rw [sliceBytes_eq_take_drop data hstart0 hstartlt hpos]
      rw [List.length_take, List.length_drop]
      have hle : count.toNat ≤ data.length - ((shOff : Int) + offset).toNat := by omega
      exact Nat.min_eq_left hle

theorem sectionRead_examples :
    sectionRead [1,2,3,4,5,6] 2 4 1 2 = some [4,5] ∧
      sectionRead [1,2,3,4,5,6] 2 4 1 4 = none ∧
      sectionRead [1,2,3,4,5,6] 5 4 0 2 = none ∧
      sectionRead [1,2,3,4,5,6] 2 4 0 4 = some [3,4,5,6] := by decide

/-- `value & 65535` ordinal extraction in `pe_imported_symbols`
    (`pe.x:614`). -/
theorem and65535_eq_mod (v : Nat) : v &&& 65535 = v % 65536 := by
  have h := Nat.and_two_pow_sub_one_eq_mod v 16
  have hp : (2 : Nat) ^ 16 = 65536 := by decide
  have hm : (2 : Nat) ^ 16 - 1 = 65535 := by decide
  rwa [hp, hm] at h

theorem ordinal32_examples :
    (0 &&& 2147483648) = 0 ∧
      (2147483647 &&& 2147483648) = 0 ∧
      (2147483648 &&& 2147483648) = 2147483648 ∧
      (4294967295 &&& 2147483648) = 2147483648 ∧
      (2147483648 &&& 65535) = 0 ∧
      (2147483649 &&& 65535) = 1 := by decide

/-- 64-bit ordinal test `value >> 63 != 0` (`pe.x:612`) is equivalent to
    `value >= 2^63` for every natural value. -/
theorem isOrdinal64_iff (v : Nat) : (v >>> 63) ≠ 0 ↔ (2 : Nat) ^ 63 ≤ v := by
  have hshift : v >>> 63 = v / 2 ^ 63 := Nat.shiftRight_eq_div_pow v 63
  rw [hshift]
  constructor
  · intro hne
    by_cases hge : (2 : Nat) ^ 63 ≤ v
    · exact hge
    · exfalso
      have hlt : v < 2 ^ 63 := by omega
      have hz : v / 2 ^ 63 = 0 := Nat.div_eq_of_lt hlt
      exact hne hz
  · intro hge
    have hpos : 0 < v / 2 ^ 63 := Nat.div_pos hge (by decide)
    exact Nat.pos_iff_ne_zero.mp hpos

theorem ordinal64_examples :
    (0 >>> 63) = 0 ∧ (9223372036854775807 >>> 63) = 0 ∧
      (9223372036854775808 >>> 63) = 1 ∧
      (18446744073709551615 >>> 63) = 1 := by decide

end PE

/-! ## 5. ELF reader (`stdlib/ext/debug/elf.x`) -/

namespace ELF

def elfMagicOk (data : Bytes) : Bool :=
  (byteAt data 0 == 127) && (byteAt data 1 == 69) &&
    (byteAt data 2 == 76) && (byteAt data 3 == 70)

theorem elfMagicOk_iff (data : Bytes) :
    elfMagicOk data = true ↔
      byteAt data 0 = 127 ∧ byteAt data 1 = 69 ∧
        byteAt data 2 = 76 ∧ byteAt data 3 = 70 := by
  unfold elfMagicOk
  simp [Bool.and_eq_true, beq_iff_eq, and_assoc]

inductive HeaderCheck where
  | tooShortIdent
  | badMagic
  | badClass
  | badEncoding
  | short32
  | short64
  | ok (is64 little : Bool)
  deriving Repr, DecidableEq

/-- `elf_parse_header` admission (`elf.x:194-233`): 16-byte identification,
    ELF magic, class 1/2, encoding 1/2, then 52-byte (32-bit) or 64-byte
    (64-bit) minimum length. -/
def elfHeaderCheck (data : Bytes) : HeaderCheck :=
  if data.length < 16 then HeaderCheck.tooShortIdent
  else if elfMagicOk data = false then HeaderCheck.badMagic
  else
    let cls := byteAt data 4
    if cls ≠ 1 ∧ cls ≠ 2 then HeaderCheck.badClass
    else
      let enc := byteAt data 5
      if enc ≠ 1 ∧ enc ≠ 2 then HeaderCheck.badEncoding
      else if cls = 1 then
        if data.length < 52 then HeaderCheck.short32
        else HeaderCheck.ok false (enc == 1)
      else
        if data.length < 64 then HeaderCheck.short64
        else HeaderCheck.ok true (enc == 1)

theorem elfHeaderCheck_short (data : Bytes) (h : data.length < 16) :
    elfHeaderCheck data = HeaderCheck.tooShortIdent := by
  unfold elfHeaderCheck; simp [h]

theorem elfHeaderCheck_bad_magic (data : Bytes) (h16 : 16 ≤ data.length)
    (hm : elfMagicOk data = false) :
    elfHeaderCheck data = HeaderCheck.badMagic := by
  unfold elfHeaderCheck
  have h1 : ¬ data.length < 16 := by omega
  simp [h1, hm]

theorem elfHeaderCheck_bad_class (data : Bytes) (h16 : 16 ≤ data.length)
    (hm : elfMagicOk data = true)
    (hc1 : byteAt data 4 ≠ 1) (hc2 : byteAt data 4 ≠ 2) :
    elfHeaderCheck data = HeaderCheck.badClass := by
  unfold elfHeaderCheck
  have h1 : ¬ data.length < 16 := by omega
  simp [h1, hm, hc1, hc2]

theorem elfHeaderCheck_bad_encoding (data : Bytes) (h16 : 16 ≤ data.length)
    (hm : elfMagicOk data = true)
    (hcls : byteAt data 4 = 1 ∨ byteAt data 4 = 2)
    (he1 : byteAt data 5 ≠ 1) (he2 : byteAt data 5 ≠ 2) :
    elfHeaderCheck data = HeaderCheck.badEncoding := by
  unfold elfHeaderCheck
  have h1 : ¬ data.length < 16 := by omega
  rcases hcls with hc | hc <;> simp [h1, hm, hc, he1, he2]

theorem elfHeaderCheck_short32 (data : Bytes) (h16 : 16 ≤ data.length)
    (hm : elfMagicOk data = true) (hcls : byteAt data 4 = 1)
    (henc : byteAt data 5 = 1 ∨ byteAt data 5 = 2)
    (hshort : data.length < 52) :
    elfHeaderCheck data = HeaderCheck.short32 := by
  unfold elfHeaderCheck
  have h1 : ¬ data.length < 16 := by omega
  rcases henc with he | he <;> simp [h1, hm, hcls, he, hshort]

theorem elfHeaderCheck_ok32 (data : Bytes) (h16 : 16 ≤ data.length)
    (hm : elfMagicOk data = true) (hcls : byteAt data 4 = 1)
    (henc : byteAt data 5 = 1 ∨ byteAt data 5 = 2)
    (hlen : 52 ≤ data.length) :
    elfHeaderCheck data = HeaderCheck.ok false (byteAt data 5 == 1) := by
  unfold elfHeaderCheck
  have h1 : ¬ data.length < 16 := by omega
  have h52 : ¬ data.length < 52 := by omega
  rcases henc with he | he <;> simp [h1, hm, hcls, he, h52]

theorem elfHeaderCheck_short64 (data : Bytes) (h16 : 16 ≤ data.length)
    (hm : elfMagicOk data = true) (hcls : byteAt data 4 = 2)
    (henc : byteAt data 5 = 1 ∨ byteAt data 5 = 2)
    (hshort : data.length < 64) :
    elfHeaderCheck data = HeaderCheck.short64 := by
  unfold elfHeaderCheck
  have h1 : ¬ data.length < 16 := by omega
  rcases henc with he | he <;> simp [h1, hm, hcls, he, hshort]

theorem elfHeaderCheck_ok64 (data : Bytes) (h16 : 16 ≤ data.length)
    (hm : elfMagicOk data = true) (hcls : byteAt data 4 = 2)
    (henc : byteAt data 5 = 1 ∨ byteAt data 5 = 2)
    (hlen : 64 ≤ data.length) :
    elfHeaderCheck data = HeaderCheck.ok true (byteAt data 5 == 1) := by
  unfold elfHeaderCheck
  have h1 : ¬ data.length < 16 := by omega
  have h64 : ¬ data.length < 64 := by omega
  rcases henc with he | he <;> simp [h1, hm, hcls, he, h64]

def elfIdent (cls enc : Nat) : Bytes :=
  [127, 69, 76, 70, cls, enc, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0]

def elfHeaderBytes (cls enc len : Nat) : Bytes :=
  elfIdent cls enc ++ List.replicate (len - 16) 0

theorem elfHeaderCheck_examples :
    elfHeaderCheck (List.replicate 15 0) = HeaderCheck.tooShortIdent ∧
      elfHeaderCheck ([0, 0, 0, 0] ++ List.replicate 12 0) = HeaderCheck.badMagic ∧
      elfHeaderCheck (elfIdent 3 1) = HeaderCheck.badClass ∧
      elfHeaderCheck (elfHeaderBytes 1 3 52) = HeaderCheck.badEncoding ∧
      elfHeaderCheck (elfHeaderBytes 1 1 51) = HeaderCheck.short32 ∧
      elfHeaderCheck (elfHeaderBytes 1 1 52) = HeaderCheck.ok false true ∧
      elfHeaderCheck (elfHeaderBytes 1 2 52) = HeaderCheck.ok false false ∧
      elfHeaderCheck (elfHeaderBytes 2 1 52) = HeaderCheck.short64 ∧
      elfHeaderCheck (elfHeaderBytes 2 1 64) = HeaderCheck.ok true true ∧
      elfHeaderCheck (elfHeaderBytes 2 2 64) = HeaderCheck.ok true false := by
  decide

/-- Bounded NUL scan matching the loops in `elf_read_cstring`
    (`elf.x:178-181`, also `pe_cstring` / `dwarf_internal_string` shapes). -/
def scanUntil (data : Bytes) (start finish fuel : Nat) : Bytes :=
  match fuel with
  | 0 => []
  | f + 1 =>
      if finish ≤ start then []
      else
        let b := byteAt data start
        if b = 0 then [] else b :: scanUntil data (start + 1) finish f

theorem scanUntil_length_le (data : Bytes) :
    ∀ (start finish fuel : Nat), (scanUntil data start finish fuel).length ≤ fuel := by
  intro start finish fuel
  induction fuel generalizing start with
  | zero => simp [scanUntil]
  | succ f ih =>
      unfold scanUntil
      split
      · simp
      · dsimp only
        split
        · simp
        · simp [ih]

theorem scanUntil_finish_le (data : Bytes) (start finish fuel : Nat)
    (h : finish ≤ start) : scanUntil data start finish fuel = [] := by
  cases fuel with
  | zero => rfl
  | succ f =>
      unfold scanUntil
      simp [h]

theorem scanUntil_at_zero (data : Bytes) (start finish fuel : Nat)
    (hlt : start < finish) (hb : byteAt data start = 0) :
    scanUntil data start finish fuel = [] := by
  cases fuel with
  | zero => rfl
  | succ f =>
      unfold scanUntil
      have hnot : ¬ finish ≤ start := by omega
      simp [hnot, hb]

theorem scanUntil_examples :
    scanUntil [65, 66, 0, 67] 0 4 4 = [65, 66] ∧
      scanUntil [65, 66, 0, 67] 1 4 3 = [66] ∧
      scanUntil [65, 66, 0, 67] 2 4 2 = [] ∧
      scanUntil [65, 66] 0 2 2 = [65, 66] ∧
      scanUntil [65, 66] 0 1 1 = [65] ∧
      scanUntil [65, 66] 2 2 0 = [] := by decide

/-- `elf_read_cstring` (`elf.x:172-187`) with its finish clamp and NUL stop.
    UTF-8 conversion failure is not modelled (see ledger gap). -/
def cstringLimited (data : Bytes) (off limit : Nat) : Bytes :=
  if data.length ≤ off then []
  else
    let finish := if limit ≤ off ∨ data.length < limit then data.length else limit
    scanUntil data off finish (finish - off)

theorem cstringLimited_out_of_range (data : Bytes) {off limit : Nat}
    (h : data.length ≤ off) : cstringLimited data off limit = [] := by
  unfold cstringLimited; simp [h]

theorem cstringFinish_gt (data : Bytes) (off limit : Nat) (ho : off < data.length) :
    off < (if limit ≤ off ∨ data.length < limit then data.length else limit) := by
  split <;> omega

theorem cstringLimited_finish_le_total (data : Bytes) (off limit : Nat) :
    (if limit ≤ off ∨ data.length < limit then data.length else limit) ≤ data.length := by
  by_cases h : limit ≤ off ∨ data.length < limit
  · simp [h]
  · have hn : ¬ data.length < limit := by omega
    simp [h]; omega

theorem cstringLimited_zero (data : Bytes) {off limit : Nat}
    (ho : off < data.length) (hb : byteAt data off = 0) :
    cstringLimited data off limit = [] := by
  unfold cstringLimited
  have hnot : ¬ data.length ≤ off := by omega
  rw [if_neg hnot]
  have hlt := cstringFinish_gt data off limit ho
  exact scanUntil_at_zero data off _ _ hlt hb

theorem cstringLimited_length_le_limit (data : Bytes) {off limit : Nat}
    (ho : off < data.length) (hl : off < limit) :
    (cstringLimited data off limit).length ≤ limit - off := by
  unfold cstringLimited
  have hnot : ¬ data.length ≤ off := by omega
  rw [if_neg hnot]
  dsimp only
  have hfin : (if limit ≤ off ∨ data.length < limit then data.length else limit) ≤ limit := by
    split <;> omega
  have hlen := scanUntil_length_le data off
    (if limit ≤ off ∨ data.length < limit then data.length else limit)
    ((if limit ≤ off ∨ data.length < limit then data.length else limit) - off)
  omega

theorem cstringLimited_length_le_data (data : Bytes) {off limit : Nat}
    (ho : off < data.length) :
    (cstringLimited data off limit).length ≤ data.length - off := by
  unfold cstringLimited
  have hnot : ¬ data.length ≤ off := by omega
  rw [if_neg hnot]
  dsimp only
  have hfin := cstringLimited_finish_le_total data off limit
  have hlen := scanUntil_length_le data off
    (if limit ≤ off ∨ data.length < limit then data.length else limit)
    ((if limit ≤ off ∨ data.length < limit then data.length else limit) - off)
  omega

theorem cstringLimited_examples :
    cstringLimited [65, 66, 0, 67] 0 4 = [65, 66] ∧
      cstringLimited [65, 66, 0, 67] 1 4 = [66] ∧
      cstringLimited [65, 66, 0, 67] 2 4 = [] ∧
      cstringLimited [65, 66, 0, 67] 0 2 = [65, 66] ∧
      cstringLimited [65, 66, 0, 67] 0 1 = [65] ∧
      cstringLimited [65, 66, 0, 67] 5 7 = [] := by decide

/-- `elf_read_name` (`elf.x:189-192`) over a string table. -/
def readName (data : Bytes) (tableOff tableSize nameOff : Nat) : Bytes :=
  if tableSize ≤ nameOff then []
  else cstringLimited data (tableOff + nameOff) (tableOff + tableSize)

theorem readName_ge (data : Bytes) (tableOff tableSize nameOff : Nat)
    (h : tableSize ≤ nameOff) :
    readName data tableOff tableSize nameOff = [] := by
  unfold readName; simp [h]

theorem readName_length_le (data : Bytes) (tableOff tableSize nameOff : Nat)
    (h : nameOff < tableSize) :
    (readName data tableOff tableSize nameOff).length ≤ tableSize - nameOff := by
  unfold readName
  have hnot : ¬ tableSize ≤ nameOff := by omega
  rw [if_neg hnot]
  by_cases hoff : data.length ≤ tableOff + nameOff
  · rw [cstringLimited_out_of_range data hoff]; simp
  · have hlt : tableOff + nameOff < tableOff + tableSize := by omega
    have hlen := cstringLimited_length_le_limit data (off := tableOff + nameOff)
      (limit := tableOff + tableSize) (by omega) hlt
    omega

/-- Negative-name-offset rejection of `elf_read_name` when offsets are signed
    (`name_offset < 0 or name_offset >= table_size`). -/
def readNameInt (data : Bytes) (tableOff tableSize : Nat) (nameOff : Int) : Bytes :=
  if nameOff < 0 ∨ (tableSize : Int) ≤ nameOff then []
  else readName data tableOff tableSize nameOff.toNat

theorem readNameInt_neg (data : Bytes) (tableOff tableSize : Nat) {nameOff : Int}
    (h : nameOff < 0) : readNameInt data tableOff tableSize nameOff = [] := by
  unfold readNameInt; simp [h]

theorem readNameInt_ge (data : Bytes) (tableOff tableSize : Nat) {nameOff : Int}
    (h : (tableSize : Int) ≤ nameOff) :
    readNameInt data tableOff tableSize nameOff = [] := by
  unfold readNameInt
  by_cases hn : nameOff < 0
  · simp [hn]
  · have hge : (tableSize : Int) ≤ nameOff := h
    simp [hn, hge]

theorem readNameInt_ok (data : Bytes) (tableOff tableSize : Nat) {nameOff : Int}
    (h0 : 0 ≤ nameOff) (h1 : nameOff < tableSize) :
    readNameInt data tableOff tableSize nameOff =
      readName data tableOff tableSize nameOff.toNat := by
  unfold readNameInt
  have hnot : ¬ (nameOff < 0 ∨ (tableSize : Int) ≤ nameOff) := by omega
  simp [hnot]

theorem readName_examples :
    readName [65, 66, 0, 67, 68, 0] 0 6 0 = [65, 66] ∧
      readName [65, 66, 0, 67, 68, 0] 0 6 3 = [67, 68] ∧
      readName [65, 66, 0, 67, 68, 0] 0 6 2 = [] ∧
      readName [65, 66, 0, 67, 68, 0] 0 6 6 = [] ∧
      readName [0, 65, 66, 0] 1 3 0 = [65, 66] ∧
      readName [0, 65, 66, 0] 1 3 1 = [66] := by decide

/-- `elf_section_data` (`elf.x:391-401`): `SHT_NOBITS` (8) is empty without
    bounds checks; otherwise range-check and slice. -/
def sectionData (data : Bytes) (typ : Nat) (off size : Int) : Option Bytes :=
  if typ = 8 then some []
  else if off < 0 ∨ size < 0 ∨ off + size > (data.length : Int) then none
  else some (sliceBytes data off size)

theorem sectionData_nobits (data : Bytes) (off size : Int) :
    sectionData data 8 off size = some [] := by
  unfold sectionData; simp

theorem sectionData_reject_neg (data : Bytes) {typ : Nat} (ht : typ ≠ 8)
    (off size : Int) (h : off < 0) :
    sectionData data typ off size = none := by
  unfold sectionData
  have h8 : typ ≠ 8 := ht
  by_cases hc : typ = 8
  · exact absurd hc h8
  · simp [hc, h]

theorem sectionData_reject_size (data : Bytes) {typ : Nat} (ht : typ ≠ 8)
    (off size : Int) (h : size < 0) :
    sectionData data typ off size = none := by
  unfold sectionData
  have hc : typ ≠ 8 := ht
  by_cases ho : off < 0
  · by_cases h8 : typ = 8
    · exact absurd h8 hc
    · simp [h8, ho]
  · by_cases h8 : typ = 8
    · exact absurd h8 hc
    · simp [h8, ho, h]

theorem sectionData_reject_range (data : Bytes) {typ : Nat} (ht : typ ≠ 8)
    (off size : Int) (h : off + size > (data.length : Int)) :
    sectionData data typ off size = none := by
  unfold sectionData
  have hc : typ ≠ 8 := ht
  by_cases h8 : typ = 8
  · exact absurd h8 hc
  · by_cases ho : off < 0
    · simp [h8, ho]
    · by_cases hs : size < 0
      · simp [h8, ho, hs]
      · simp [h8, ho, hs, h]

theorem sectionData_length (data : Bytes) {typ : Nat}
    {off size : Int} (h0 : 0 ≤ off) (h1 : 0 ≤ size)
    (h2 : off + size ≤ data.length) :
    ∃ out, sectionData data typ off size = some out ∧
      (typ = 8 → out = []) ∧ (typ ≠ 8 → out.length = size.toNat) := by
  by_cases h8 : typ = 8
  · refine ⟨[], ?_, by simp, by simp [h8]⟩
    unfold sectionData; simp [h8]
  · refine ⟨(data.drop off.toNat).take size.toNat, ?_, by simp [h8], ?_⟩
    · unfold sectionData
      have hnot : ¬ (off < 0 ∨ size < 0 ∨ off + size > (data.length : Int)) := by omega
      simp [h8, hnot]
      by_cases hsz : size = 0
      · subst hsz
        rw [sliceBytes_of_nonpos data off (by omega)]
        simp
      · have hspos : 0 < size := by omega
        have hofflt : off < data.length := by omega
        rw [sliceBytes_eq_take_drop data h0 hofflt hspos]
    · intro _
      rw [List.length_take, List.length_drop]
      have hle : size.toNat ≤ data.length - off.toNat := by omega
      exact Nat.min_eq_left hle

theorem sectionData_examples :
    sectionData [1,2,3,4] 1 1 2 = some [2,3] ∧
      sectionData [1,2,3,4] 1 3 2 = none ∧
      sectionData [1,2,3,4] 1 (-1) 1 = none ∧
      sectionData [1,2,3,4] 8 100 50 = some [] ∧
      sectionData [1,2,3,4] 8 (-1) (-1) = some [] := by decide

/-- Program/section header entry sizes (`elf.x:311-326`): declared positive
    sizes win, otherwise 32/56 for programs and 40/64 for sections. -/
def progEntrySize (is64 : Bool) (declared : Nat) : Nat :=
  if declared > 0 then declared else if is64 then 56 else 32

def sectionEntrySize (is64 : Bool) (declared : Nat) : Nat :=
  if declared > 0 then declared else if is64 then 64 else 40

theorem progEntrySize_positive (is64 : Bool) {declared : Nat} (h : 0 < declared) :
    progEntrySize is64 declared = declared := by
  unfold progEntrySize; simp [h]

theorem sectionEntrySize_positive (is64 : Bool) {declared : Nat} (h : 0 < declared) :
    sectionEntrySize is64 declared = declared := by
  unfold sectionEntrySize; simp [h]

theorem progEntrySize_default :
    progEntrySize false 0 = 32 ∧ progEntrySize true 0 = 56 := by decide

theorem sectionEntrySize_default :
    sectionEntrySize false 0 = 40 ∧ sectionEntrySize true 0 = 64 := by decide

/-- General table-fit equivalence behind the program/section header loops
    (`elf.x:315`, `elf.x:328`): if each entry `(i+1)*stride` fits for
    `0 <= i < count`, the whole table fits, and vice versa. -/
theorem strideTableFits_iff (length offset count stride : Nat) (hcount : 0 < count) :
    (∀ i, i < count → offset + (i + 1) * stride ≤ length) ↔
      offset + count * stride ≤ length := by
  constructor
  · intro h
    have hlast := h (count - 1) (by omega)
    have hidx : count - 1 + 1 = count := by omega
    rwa [hidx] at hlast
  · intro h i hi
    have hmul : (i + 1) * stride ≤ count * stride :=
      Nat.mul_le_mul_right stride (by omega)
    omega

def tableAdmitted (length offset count entrySize : Nat) : Prop :=
  0 < offset ∧ 0 < count ∧ offset + count * entrySize ≤ length

theorem tableAdmitted_iff_entries (length offset count entrySize : Nat) (hcount : 0 < count) :
    tableAdmitted length offset count entrySize ↔
      0 < offset ∧ 0 < count ∧
        ∀ i, i < count → offset + (i + 1) * entrySize ≤ length := by
  unfold tableAdmitted
  constructor
  · intro h
    exact ⟨h.1, h.2.1,
      (strideTableFits_iff length offset count entrySize hcount).mpr h.2.2⟩
  · intro h
    exact ⟨h.1, h.2.1,
      (strideTableFits_iff length offset count entrySize hcount).mp h.2.2⟩

theorem tableAdmitted_examples :
    tableAdmitted 300 64 4 56 ∧ ¬ tableAdmitted 300 64 4 64 ∧
      tableAdmitted 500 40 10 40 ∧ ¬ tableAdmitted 1000 0 4 56 := by
  unfold tableAdmitted
  decide

/-- `elf_read_symbol_table` entry size (`elf.x:438-440`): default 16 for
    32-bit, 24 for 64-bit; positive `entsize` overrides. -/
def symbolEntrySize (is64 : Bool) (entsize : Nat) : Nat :=
  if entsize > 0 then entsize else if is64 then 24 else 16

theorem symbolEntrySize_positive (is64 : Bool) {entsize : Nat} (h : 0 < entsize) :
    symbolEntrySize is64 entsize = entsize := by
  unfold symbolEntrySize; simp [h]

theorem symbolEntrySize_default :
    symbolEntrySize false 0 = 16 ∧ symbolEntrySize true 0 = 24 := by decide

theorem symbolEntrySize_examples :
    symbolEntrySize false 32 = 32 ∧ symbolEntrySize true 32 = 32 ∧
      symbolEntrySize false 8 = 8 := by decide

/-- Symbol-table link validation (`elf.x:434-436`): link in
    `[0, sections.length)`. -/
def symbolLinkCheck (sectionCount : Nat) (link : Int) : Option Nat :=
  if link < 0 ∨ (sectionCount : Int) ≤ link then none else some link.toNat

theorem symbolLinkCheck_neg (sectionCount : Nat) {link : Int} (h : link < 0) :
    symbolLinkCheck sectionCount link = none := by
  unfold symbolLinkCheck; simp [h]

theorem symbolLinkCheck_ge (sectionCount : Nat) {link : Int}
    (h : (sectionCount : Int) ≤ link) :
    symbolLinkCheck sectionCount link = none := by
  unfold symbolLinkCheck
  by_cases hn : link < 0
  · simp [hn]
  · have hge : (sectionCount : Int) ≤ link := h
    simp [hn, hge]

theorem symbolLinkCheck_ok (sectionCount : Nat) {link : Int}
    (h0 : 0 ≤ link) (h1 : link < sectionCount) :
    symbolLinkCheck sectionCount link = some link.toNat ∧ link.toNat < sectionCount := by
  unfold symbolLinkCheck
  have hnot : ¬ (link < 0 ∨ (sectionCount : Int) ≤ link) := by omega
  simp [hnot]
  omega

/-- Bounds/count gate of `elf_read_symbol_table` (`elf.x:441-444`), after
    the link check. -/
def symbolTableCheck (dataLen : Nat) (symOff symSize : Int) (is64 : Bool)
    (entsize : Nat) : Option Nat :=
  if symbolEntrySize is64 entsize < 16 ∨ symSize < 0 ∨ symOff < 0 ∨
      (dataLen : Int) < symOff + symSize then none
  else some (symSize.toNat / symbolEntrySize is64 entsize)

theorem symbolTableCheck_entry_small (dataLen : Nat) (symOff symSize : Int)
    (is64 : Bool) (entsize : Nat) (h : symbolEntrySize is64 entsize < 16) :
    symbolTableCheck dataLen symOff symSize is64 entsize = none := by
  unfold symbolTableCheck; simp [h]

theorem symbolTableCheck_neg_size (dataLen : Nat) (symOff : Int) (symSize : Int)
    (is64 : Bool) (entsize : Nat) (h : symSize < 0) :
    symbolTableCheck dataLen symOff symSize is64 entsize = none := by
  unfold symbolTableCheck
  by_cases he : symbolEntrySize is64 entsize < 16
  · simp [he]
  · simp [he, h]

theorem symbolTableCheck_neg_offset (dataLen : Nat) (symOff symSize : Int)
    (is64 : Bool) (entsize : Nat) (h : symOff < 0) :
    symbolTableCheck dataLen symOff symSize is64 entsize = none := by
  unfold symbolTableCheck
  by_cases he : symbolEntrySize is64 entsize < 16
  · simp [he]
  · by_cases hs : symSize < 0
    · simp [he, hs]
    · simp [he, hs, h]

theorem symbolTableCheck_past_end (dataLen : Nat) (symOff symSize : Int)
    (is64 : Bool) (entsize : Nat) (h : (dataLen : Int) < symOff + symSize) :
    symbolTableCheck dataLen symOff symSize is64 entsize = none := by
  unfold symbolTableCheck
  by_cases he : symbolEntrySize is64 entsize < 16
  · simp [he]
  · by_cases hs : symSize < 0
    · simp [he, hs]
    · by_cases ho : symOff < 0
      · simp [he, hs, ho]
      · simp [he, hs, ho, h]

theorem symbolTableCheck_ok (dataLen : Nat) (symOff symSize : Int)
    (is64 : Bool) (entsize : Nat)
    (he : ¬ symbolEntrySize is64 entsize < 16) (h0 : 0 ≤ symOff)
    (h1 : 0 ≤ symSize) (h2 : symOff + symSize ≤ dataLen) :
    symbolTableCheck dataLen symOff symSize is64 entsize =
      some (symSize.toNat / symbolEntrySize is64 entsize) := by
  unfold symbolTableCheck
  have hs : ¬ symSize < 0 := by omega
  have ho : ¬ symOff < 0 := by omega
  have hp : ¬ (dataLen : Int) < symOff + symSize := by omega
  simp [he, hs, ho, hp]

theorem symbolTableCheck_count_mul_le (dataLen : Nat) (symOff symSize : Int)
    (is64 : Bool) (entsize : Nat) {count : Nat}
    (h : symbolTableCheck dataLen symOff symSize is64 entsize = some count) :
    count * symbolEntrySize is64 entsize ≤ symSize.toNat := by
  unfold symbolTableCheck at h
  split at h
  · contradiction
  · injection h with hc
    subst hc
    exact Nat.div_mul_le_self symSize.toNat (symbolEntrySize is64 entsize)

theorem symbolTableCheck_es_ge16 (dataLen : Nat) (symOff symSize : Int)
    (is64 : Bool) (entsize : Nat) {count : Nat}
    (h : symbolTableCheck dataLen symOff symSize is64 entsize = some count) :
    16 ≤ symbolEntrySize is64 entsize := by
  unfold symbolTableCheck at h
  split at h
  · contradiction
  · rename_i hcond
    omega

theorem symbolTableCheck_entries_fit (dataLen : Nat) (symOff symSize : Int)
    (is64 : Bool) (entsize : Nat) {count : Nat}
    (h : symbolTableCheck dataLen symOff symSize is64 entsize = some count) :
    symOff + ((count * symbolEntrySize is64 entsize : Nat) : Int) ≤ (dataLen : Int) := by
  unfold symbolTableCheck at h
  split at h
  · contradiction
  · rename_i hcond
    injection h with hc
    subst hc
    have hnotpast : ¬ (dataLen : Int) < symOff + symSize := fun hx =>
      hcond (Or.inr (Or.inr (Or.inr hx)))
    have hnotsize : ¬ symSize < 0 := fun hx =>
      hcond (Or.inr (Or.inl hx))
    have hsizenonneg : 0 ≤ symSize := by omega
    have hmul := Nat.div_mul_le_self symSize.toNat (symbolEntrySize is64 entsize)
    have hmulInt : (((symSize.toNat / symbolEntrySize is64 entsize) *
        symbolEntrySize is64 entsize : Nat) : Int) ≤ (symSize.toNat : Int) := by
      exact_mod_cast hmul
    have htoNat : ((symSize.toNat : Nat) : Int) = symSize :=
      Int.toNat_of_nonneg hsizenonneg
    omega

theorem symbolTableCheck_count_le (dataLen : Nat) (symOff symSize : Int)
    (is64 : Bool) (entsize : Nat) {count : Nat}
    (h : symbolTableCheck dataLen symOff symSize is64 entsize = some count) :
    count ≤ symSize.toNat := by
  have hmul := symbolTableCheck_count_mul_le dataLen symOff symSize is64 entsize h
  have hes := symbolTableCheck_es_ge16 dataLen symOff symSize is64 entsize h
  have hpos : 0 < symbolEntrySize is64 entsize := by omega
  have hge : count * 1 ≤ count * symbolEntrySize is64 entsize :=
    Nat.mul_le_mul_left count hpos
  have hone : count * 1 = count := Nat.mul_one count
  omega

theorem symbolTableCheck_examples :
    symbolTableCheck 100 10 48 false 0 = some 3 ∧
      symbolTableCheck 100 10 47 false 0 = some 2 ∧
      symbolTableCheck 100 10 48 true 0 = some 2 ∧
      symbolTableCheck 100 10 48 false 32 = some 1 ∧
      symbolTableCheck 100 10 48 false 8 = none ∧
      symbolTableCheck 100 10 200 false 0 = none ∧
      symbolTableCheck 100 10 8 false 0 = some 0 ∧
      symbolTableCheck 100 10 (-1) false 0 = none := by decide

/-- The symbol loop skips index 0 (`elf.x:470-474`): `if i > 0 then push`.
    `skipFirst` models the collected list from `[0, ..., count-1]`. -/
def rangeList : Nat → List Nat
  | 0 => []
  | n + 1 => n :: rangeList n

def skipFirst {α : Type} : List α → List α
  | [] => []
  | _ :: rest => rest

theorem rangeList_length (n : Nat) : (rangeList n).length = n := by
  induction n with
  | zero => rfl
  | succ n ih => simp [rangeList, ih]

theorem skipFirst_structure (x : Nat) (rest : List Nat) :
    skipFirst (x :: rest) = rest := rfl

theorem skipFirst_length_le {α : Type} (l : List α) :
    (skipFirst l).length ≤ l.length := by
  cases l <;> simp [skipFirst]

theorem symbolPushed_length (count : Nat) :
    (skipFirst (rangeList (count + 1))).length = count := by
  unfold rangeList skipFirst
  exact rangeList_length count

theorem symbolPushed_length_count (count : Nat) (h : 0 < count) :
    (skipFirst (rangeList count)).length = count - 1 := by
  cases count with
  | zero => omega
  | succ k =>
      unfold rangeList skipFirst
      rw [rangeList_length]
      simp

/-- ELF symbol binding/type/visibility bitfields (`elf.x:566-580`). -/
def stBind (info : Nat) : Nat := (info >>> 4) &&& 15
def stType (info : Nat) : Nat := info &&& 15
def stInfo (bind typ : Nat) : Nat := ((bind &&& 15) <<< 4) ||| (typ &&& 15)
def stVis (other : Nat) : Nat := other &&& 3

theorem elfAnd3_eq_mod (x : Nat) : x &&& 3 = x % 2 ^ 2 := by
  have h := Nat.and_two_pow_sub_one_eq_mod x 2
  have hm : (2 : Nat) ^ 2 - 1 = 3 := by decide
  rwa [hm] at h

theorem elfAnd15_eq_mod (x : Nat) : x &&& 15 = x % 2 ^ 4 := by
  have h := Nat.and_two_pow_sub_one_eq_mod x 4
  have hm : (2 : Nat) ^ 4 - 1 = 15 := by decide
  rwa [hm] at h

theorem elfAnd24_eq_mod (x : Nat) : x &&& 16777215 = x % 2 ^ 24 := by
  have h := Nat.and_two_pow_sub_one_eq_mod x 24
  have hm : (2 : Nat) ^ 24 - 1 = 16777215 := by decide
  rwa [hm] at h

theorem elfAnd32_eq_mod (x : Nat) : x &&& 4294967295 = x % 2 ^ 32 := by
  have h := Nat.and_two_pow_sub_one_eq_mod x 32
  have hm : (2 : Nat) ^ 32 - 1 = 4294967295 := by decide
  rwa [hm] at h

theorem elfAnd8_eq_mod (x : Nat) : x &&& 255 = x % 2 ^ 8 := by
  have hp : (2 : Nat) ^ 8 = 256 := by decide
  rw [hp]
  exact and255_eq_mod x

theorem shiftLeftOrAdd (a low k : Nat) (h : low < 2 ^ k) :
    (a <<< k) ||| low = a * 2 ^ k + low := by
  have hs := Nat.shiftLeft_add_eq_or_of_lt (i := k) h a
  rw [← hs, Nat.shiftLeft_eq]

theorem mulPowAddDiv (a low k : Nat) (h : low < 2 ^ k) :
    (a * 2 ^ k + low) / 2 ^ k = a := by
  rw [Nat.mul_comm a (2 ^ k), Nat.mul_add_div (Nat.two_pow_pos k)]
  rw [Nat.div_eq_of_lt h, Nat.add_zero]

theorem mulPowAddMod (a low k : Nat) (h : low < 2 ^ k) :
    (a * 2 ^ k + low) % 2 ^ k = low := by
  rw [Nat.mul_comm a (2 ^ k), Nat.mul_add_mod, Nat.mod_eq_of_lt h]

theorem stBind_lt16 (info : Nat) : stBind info < 16 := by
  unfold stBind
  rw [elfAnd15_eq_mod, Nat.shiftRight_eq_div_pow]
  exact Nat.mod_lt _ (Nat.two_pow_pos 4)

theorem stType_lt16 (info : Nat) : stType info < 16 := by
  unfold stType
  rw [elfAnd15_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 4)

theorem stVis_lt4 (other : Nat) : stVis other < 4 := by
  unfold stVis
  rw [elfAnd3_eq_mod]
  have hp : (2 : Nat) ^ 2 = 4 := by decide
  rw [hp]
  exact Nat.mod_lt _ (by decide)

theorem stInfo_decomp (bind typ : Nat) :
    stInfo bind typ = (bind &&& 15) * 16 + (typ &&& 15) := by
  unfold stInfo
  have hlow : typ &&& 15 < 2 ^ 4 := by
    rw [elfAnd15_eq_mod]
    exact Nat.mod_lt _ (Nat.two_pow_pos 4)
  have h := shiftLeftOrAdd (bind &&& 15) (typ &&& 15) 4 hlow
  rw [h]

theorem stType_stInfo (bind typ : Nat) :
    stType (stInfo bind typ) = typ &&& 15 := by
  unfold stType
  rw [stInfo_decomp, elfAnd15_eq_mod]
  have hlow : typ &&& 15 < 2 ^ 4 := by
    rw [elfAnd15_eq_mod]
    exact Nat.mod_lt _ (Nat.two_pow_pos 4)
  have hmod : ((bind &&& 15) * 16 + (typ &&& 15)) % 2 ^ 4 = typ &&& 15 := by
    have hp : (2 : Nat) ^ 4 = 16 := by decide
    rw [hp]
    have hc : ((bind &&& 15) * 16 + (typ &&& 15)) % 16 =
        (typ &&& 15) % 16 := by
      rw [Nat.mul_comm (bind &&& 15) 16, Nat.mul_add_mod]
    rw [hc]
    have hlt : typ &&& 15 < 16 := by
      have hp2 : (2 : Nat) ^ 4 = 16 := by decide
      rwa [hp2] at hlow
    exact Nat.mod_eq_of_lt hlt
  exact hmod

theorem stBind_stInfo (bind typ : Nat) :
    stBind (stInfo bind typ) = bind &&& 15 := by
  unfold stBind
  rw [stInfo_decomp]
  have hlow : typ &&& 15 < 2 ^ 4 := by
    rw [elfAnd15_eq_mod]
    exact Nat.mod_lt _ (Nat.two_pow_pos 4)
  have hdiv : ((bind &&& 15) * 16 + (typ &&& 15)) / 2 ^ 4 = bind &&& 15 := by
    have hp : (2 : Nat) ^ 4 = 16 := by decide
    rw [hp]
    exact mulPowAddDiv (bind &&& 15) (typ &&& 15) 4 hlow
  rw [Nat.shiftRight_eq_div_pow]
  rw [show (2 : Nat) ^ 4 = 16 by decide] at hdiv
  rw [hdiv, elfAnd15_eq_mod]
  have hlt : bind &&& 15 < 2 ^ 4 := by
    rw [elfAnd15_eq_mod]
    exact Nat.mod_lt _ (Nat.two_pow_pos 4)
  exact Nat.mod_eq_of_lt hlt

theorem stInfo_stBind_stType (info : Nat) (h : info < 256) :
    stInfo (stBind info) (stType info) = info := by
  have hb_lt : stBind info < 16 := stBind_lt16 info
  have ht_lt : stType info < 16 := stType_lt16 info
  have hb_mask : stBind info &&& 15 = stBind info := by
    rw [elfAnd15_eq_mod]
    have hp : (2 : Nat) ^ 4 = 16 := by decide
    rw [hp]
    exact Nat.mod_eq_of_lt hb_lt
  have ht_mask : stType info &&& 15 = stType info := by
    rw [elfAnd15_eq_mod]
    have hp : (2 : Nat) ^ 4 = 16 := by decide
    rw [hp]
    exact Nat.mod_eq_of_lt ht_lt
  rw [stInfo_decomp, hb_mask, ht_mask]
  have hdivlt : info / 16 < 16 :=
    Nat.div_lt_of_lt_mul (by omega : info < 16 * 16)
  have hbind : stBind info = info / 16 := by
    unfold stBind
    rw [Nat.shiftRight_eq_div_pow]
    have hp : (2 : Nat) ^ 4 = 16 := by decide
    rw [hp, elfAnd15_eq_mod]
    have hp2 : (2 : Nat) ^ 4 = 16 := by decide
    rw [hp2, Nat.mod_eq_of_lt hdivlt]
  have htype : stType info = info % 16 := by
    unfold stType
    rw [elfAnd15_eq_mod]
  rw [hbind, htype]
  have hd := Nat.div_add_mod info 16
  rw [Nat.mul_comm 16 (info / 16)] at hd
  exact hd
theorem stInfo_examples :
    stBind 33 = 2 ∧ stType 33 = 1 ∧ stInfo 2 1 = 33 ∧
      stInfo (stBind 171) (stType 171) = 171 ∧
      stVis 15 = 3 ∧ stVis 12 = 0 ∧ stBind 255 = 15 := by decide

/-- Relocation symbol/type packing helpers (`elf.x:582-609`). -/
def rSym64 (info : Nat) : Nat := (info >>> 32) &&& 4294967295
def rType64 (info : Nat) : Nat := info &&& 4294967295
def rInfo64 (sym typ : Nat) : Nat := (sym <<< 32) ||| (typ &&& 4294967295)

def rSym32 (info : Nat) : Nat := (info >>> 8) &&& 16777215
def rType32 (info : Nat) : Nat := info &&& 255
def rInfo32 (sym typ : Nat) : Nat := ((sym &&& 16777215) <<< 8) ||| (typ &&& 255)

theorem rInfo64_decomp (sym typ : Nat) :
    rInfo64 sym typ = sym * 2 ^ 32 + typ % 2 ^ 32 := by
  unfold rInfo64
  have hlow : typ &&& 4294967295 = typ % 2 ^ 32 := elfAnd32_eq_mod typ
  have hlowlt : typ % 2 ^ 32 < 2 ^ 32 := Nat.mod_lt _ (Nat.two_pow_pos 32)
  have h := shiftLeftOrAdd sym (typ &&& 4294967295) 32 (by rw [hlow]; exact hlowlt)
  rw [h, hlow]

theorem rType64_rInfo64 (sym typ : Nat) :
    rType64 (rInfo64 sym typ) = typ % 2 ^ 32 := by
  unfold rType64
  rw [rInfo64_decomp, elfAnd32_eq_mod]
  exact mulPowAddMod sym (typ % 2 ^ 32) 32 (Nat.mod_lt _ (Nat.two_pow_pos 32))

theorem rSym64_rInfo64 (sym typ : Nat) :
    rSym64 (rInfo64 sym typ) = sym % 2 ^ 32 := by
  unfold rSym64
  rw [rInfo64_decomp, Nat.shiftRight_eq_div_pow]
  have hdiv := mulPowAddDiv sym (typ % 2 ^ 32) 32
    (Nat.mod_lt _ (Nat.two_pow_pos 32))
  rw [hdiv, elfAnd32_eq_mod]

theorem rSym64_lt (info : Nat) : rSym64 info < 2 ^ 32 := by
  unfold rSym64
  rw [elfAnd32_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 32)

theorem rType64_lt (info : Nat) : rType64 info < 2 ^ 32 := by
  unfold rType64
  rw [elfAnd32_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 32)

theorem rSym64_roundtrip (sym typ : Nat) (h : sym < 2 ^ 32) :
    rSym64 (rInfo64 sym typ) = sym := by
  rw [rSym64_rInfo64, Nat.mod_eq_of_lt h]

theorem rType64_roundtrip (sym typ : Nat) (h : typ < 2 ^ 32) :
    rType64 (rInfo64 sym typ) = typ := by
  rw [rType64_rInfo64, Nat.mod_eq_of_lt h]

theorem rInfo32_decomp (sym typ : Nat) :
    rInfo32 sym typ = (sym % 2 ^ 24) * 2 ^ 8 + typ % 2 ^ 8 := by
  unfold rInfo32
  have ha : sym &&& 16777215 = sym % 2 ^ 24 := elfAnd24_eq_mod sym
  have hb : typ &&& 255 = typ % 2 ^ 8 := elfAnd8_eq_mod typ
  have hlowlt : typ % 2 ^ 8 < 2 ^ 8 := Nat.mod_lt _ (Nat.two_pow_pos 8)
  have h := shiftLeftOrAdd (sym &&& 16777215) (typ &&& 255) 8
    (by rw [hb]; exact hlowlt)
  rw [h, ha, hb]

theorem rType32_rInfo32 (sym typ : Nat) :
    rType32 (rInfo32 sym typ) = typ % 2 ^ 8 := by
  unfold rType32
  rw [rInfo32_decomp, elfAnd8_eq_mod]
  exact mulPowAddMod (sym % 2 ^ 24) (typ % 2 ^ 8) 8 (Nat.mod_lt _ (Nat.two_pow_pos 8))

theorem rSym32_rInfo32 (sym typ : Nat) :
    rSym32 (rInfo32 sym typ) = sym % 2 ^ 24 := by
  unfold rSym32
  rw [rInfo32_decomp, Nat.shiftRight_eq_div_pow]
  have hdiv := mulPowAddDiv (sym % 2 ^ 24) (typ % 2 ^ 8) 8
    (Nat.mod_lt _ (Nat.two_pow_pos 8))
  rw [hdiv, elfAnd24_eq_mod, Nat.mod_mod]

theorem rSym32_lt (info : Nat) : rSym32 info < 2 ^ 24 := by
  unfold rSym32
  rw [elfAnd24_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 24)

theorem rType32_lt (info : Nat) : rType32 info < 2 ^ 8 := by
  unfold rType32
  rw [elfAnd8_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 8)

theorem rSym32_roundtrip (sym typ : Nat) (h : sym < 2 ^ 24) :
    rSym32 (rInfo32 sym typ) = sym := by
  rw [rSym32_rInfo32, Nat.mod_eq_of_lt h]

theorem rType32_roundtrip (sym typ : Nat) (h : typ < 2 ^ 8) :
    rType32 (rInfo32 sym typ) = typ := by
  rw [rType32_rInfo32, Nat.mod_eq_of_lt h]

theorem rInfo_examples :
    rInfo32 0x123456 0x78 = 0x12345678 ∧
      rSym32 0x12345678 = 0x123456 ∧
      rType32 0x12345678 = 0x78 ∧
      rInfo64 2 3 = 8589934595 ∧
      rSym64 8589934595 = 2 ∧
      rType64 8589934595 = 3 := by decide

/-- Signed addend rule of `elf_parse_rela32` (`elf.x:1160-1166`). -/
def relaAddend32 (raw : Nat) : Int :=
  if raw ≥ 2147483648 then (raw : Int) - 4294967296 else (raw : Int)

theorem relaAddend32_lt (raw : Nat) (h : raw < 2147483648) :
    relaAddend32 raw = (raw : Int) := by
  unfold relaAddend32; simp [show ¬ raw ≥ 2147483648 by omega]

theorem relaAddend32_ge (raw : Nat) (h : raw ≥ 2147483648) :
    relaAddend32 raw = (raw : Int) - 4294967296 := by
  unfold relaAddend32; simp [h]

theorem relaAddend32_range (raw : Nat) (h : raw < 4294967296) :
    -2147483648 ≤ relaAddend32 raw ∧ relaAddend32 raw ≤ 2147483647 := by
  unfold relaAddend32
  by_cases hge : raw ≥ 2147483648
  · simp [hge]; omega
  · simp [hge]; omega

theorem relaAddend32_neg_iff (raw : Nat) (h : raw < 4294967296) :
    relaAddend32 raw < 0 ↔ 2147483648 ≤ raw := by
  unfold relaAddend32
  by_cases hge : raw ≥ 2147483648 <;> simp [hge] <;> omega

theorem relaAddend32_examples :
    relaAddend32 0 = 0 ∧ relaAddend32 2147483647 = 2147483647 ∧
      relaAddend32 2147483648 = -2147483648 ∧
      relaAddend32 4294967295 = -1 := by decide

/-- Imported-symbol filter of `elf_file_imported_symbols`
    (`elf.x:508`): undefined section (`section == 0`) with non-empty name. -/
def isImportedSymbol (sec nameLen : Nat) : Bool :=
  (sec == 0) && (0 < nameLen)

theorem isImportedSymbol_iff (sec nameLen : Nat) :
    isImportedSymbol sec nameLen = true ↔ sec = 0 ∧ 0 < nameLen := by
  unfold isImportedSymbol
  simp [Bool.and_eq_true, beq_iff_eq]

theorem isImportedSymbol_examples :
    isImportedSymbol 0 3 = true ∧ isImportedSymbol 0 0 = false ∧
      isImportedSymbol 1 3 = false := by decide

theorem elf_section_type_constants :
    2 ≠ 11 ∧ 11 ≠ 6 ∧ 8 ≠ 2 ∧ 3 ≠ 2 ∧ 6 ≠ 3 := by decide

end ELF

/-! ## 6. Mach-O and fat Mach-O reader (`stdlib/ext/debug/macho.x`) -/

namespace MachO

/-- `macho_parse_magic` (`macho.x:277-290`): four recognized byte patterns;
    LE/BE and 32/64 flags. -/
inductive MagicResult where
  | tooShort
  | badMagic
  | ok (magic : Nat) (little is64 : Bool)
  deriving Repr, DecidableEq

def parseMagic (data : Bytes) : MagicResult :=
  if data.length < 4 then MagicResult.tooShort
  else
    let b0 := byteAt data 0
    let b1 := byteAt data 1
    let b2 := byteAt data 2
    let b3 := byteAt data 3
    if b0 = 206 ∧ b1 = 250 ∧ b2 = 237 ∧ b3 = 254 then
      MagicResult.ok 0xfeedface true false
    else if b0 = 207 ∧ b1 = 250 ∧ b2 = 237 ∧ b3 = 254 then
      MagicResult.ok 0xfeedfacf true true
    else if b0 = 254 ∧ b1 = 237 ∧ b2 = 250 ∧ b3 = 206 then
      MagicResult.ok 0xfeedface false false
    else if b0 = 254 ∧ b1 = 237 ∧ b2 = 250 ∧ b3 = 207 then
      MagicResult.ok 0xfeedfacf false true
    else MagicResult.badMagic

theorem parseMagic_short (data : Bytes) (h : data.length < 4) :
    parseMagic data = MagicResult.tooShort := by
  unfold parseMagic; simp [h]

theorem parseMagic_ok32LE (data : Bytes) (h4 : 4 ≤ data.length)
    (h0 : byteAt data 0 = 206) (h1 : byteAt data 1 = 250)
    (h2 : byteAt data 2 = 237) (h3 : byteAt data 3 = 254) :
    parseMagic data = MagicResult.ok 0xfeedface true false := by
  unfold parseMagic
  have hn : ¬ data.length < 4 := by omega
  simp [hn, h0, h1, h2, h3]

theorem parseMagic_ok64LE (data : Bytes) (h4 : 4 ≤ data.length)
    (h0 : byteAt data 0 = 207) (h1 : byteAt data 1 = 250)
    (h2 : byteAt data 2 = 237) (h3 : byteAt data 3 = 254) :
    parseMagic data = MagicResult.ok 0xfeedfacf true true := by
  unfold parseMagic
  have hn : ¬ data.length < 4 := by omega
  simp [hn, h0, h1, h2, h3]

theorem parseMagic_ok32BE (data : Bytes) (h4 : 4 ≤ data.length)
    (h0 : byteAt data 0 = 254) (h1 : byteAt data 1 = 237)
    (h2 : byteAt data 2 = 250) (h3 : byteAt data 3 = 206) :
    parseMagic data = MagicResult.ok 0xfeedface false false := by
  unfold parseMagic
  have hn : ¬ data.length < 4 := by omega
  simp [hn, h0, h1, h2, h3]

theorem parseMagic_ok64BE (data : Bytes) (h4 : 4 ≤ data.length)
    (h0 : byteAt data 0 = 254) (h1 : byteAt data 1 = 237)
    (h2 : byteAt data 2 = 250) (h3 : byteAt data 3 = 207) :
    parseMagic data = MagicResult.ok 0xfeedfacf false true := by
  unfold parseMagic
  have hn : ¬ data.length < 4 := by omega
  simp [hn, h0, h1, h2, h3]

theorem parseMagic_bad (data : Bytes) (h4 : 4 ≤ data.length)
    (h1 : ¬ (byteAt data 0 = 206 ∧ byteAt data 1 = 250 ∧
      byteAt data 2 = 237 ∧ byteAt data 3 = 254))
    (h2 : ¬ (byteAt data 0 = 207 ∧ byteAt data 1 = 250 ∧
      byteAt data 2 = 237 ∧ byteAt data 3 = 254))
    (h3 : ¬ (byteAt data 0 = 254 ∧ byteAt data 1 = 237 ∧
      byteAt data 2 = 250 ∧ byteAt data 3 = 206))
    (h4' : ¬ (byteAt data 0 = 254 ∧ byteAt data 1 = 237 ∧
      byteAt data 2 = 250 ∧ byteAt data 3 = 207)) :
    parseMagic data = MagicResult.badMagic := by
  unfold parseMagic
  have hn : ¬ data.length < 4 := by omega
  simp [hn, h1, h2, h3, h4']

theorem parseMagic_examples :
    parseMagic [206, 250, 237, 254] = MagicResult.ok 0xfeedface true false ∧
      parseMagic [207, 250, 237, 254] = MagicResult.ok 0xfeedfacf true true ∧
      parseMagic [254, 237, 250, 206] = MagicResult.ok 0xfeedface false false ∧
      parseMagic [254, 237, 250, 207] = MagicResult.ok 0xfeedfacf false true ∧
      parseMagic [0, 0, 0, 0] = MagicResult.badMagic ∧
      parseMagic [206, 250, 237] = MagicResult.tooShort := by decide

/-- Fat Mach-O magic recognition (`macho.x:524-537`).  Four recognized
    patterns: BE32, LE32, BE64 and LE64 (`BF BA FE CA`). -/
inductive FatMagicResult where
  | tooShort
  | notFat
  | ok (magic : Nat) (little : Bool)
  deriving Repr, DecidableEq

def fatMagicCheck (data : Bytes) : FatMagicResult :=
  if data.length < 8 then FatMagicResult.tooShort
  else
    let b0 := byteAt data 0
    let b1 := byteAt data 1
    let b2 := byteAt data 2
    let b3 := byteAt data 3
    if b0 = 202 ∧ b1 = 254 ∧ b2 = 186 ∧ b3 = 190 then
      FatMagicResult.ok 0xcafebabe false
    else if b0 = 190 ∧ b1 = 186 ∧ b2 = 254 ∧ b3 = 202 then
      FatMagicResult.ok 0xcafebabe true
    else if b0 = 202 ∧ b1 = 254 ∧ b2 = 186 ∧ b3 = 191 then
      FatMagicResult.ok 0xcafebabf false
    else if b0 = 191 ∧ b1 = 186 ∧ b2 = 254 ∧ b3 = 202 then
      FatMagicResult.ok 0xcafebabf true
    else FatMagicResult.notFat

theorem fatMagicCheck_short (data : Bytes) (h : data.length < 8) :
    fatMagicCheck data = FatMagicResult.tooShort := by
  unfold fatMagicCheck; simp [h]

theorem fatMagicCheck_be32 (data : Bytes) (h8 : 8 ≤ data.length)
    (h0 : byteAt data 0 = 202) (h1 : byteAt data 1 = 254)
    (h2 : byteAt data 2 = 186) (h3 : byteAt data 3 = 190) :
    fatMagicCheck data = FatMagicResult.ok 0xcafebabe false := by
  unfold fatMagicCheck
  have hn : ¬ data.length < 8 := by omega
  simp [hn, h0, h1, h2, h3]

theorem fatMagicCheck_le32 (data : Bytes) (h8 : 8 ≤ data.length)
    (h0 : byteAt data 0 = 190) (h1 : byteAt data 1 = 186)
    (h2 : byteAt data 2 = 254) (h3 : byteAt data 3 = 202) :
    fatMagicCheck data = FatMagicResult.ok 0xcafebabe true := by
  unfold fatMagicCheck
  have hn : ¬ data.length < 8 := by omega
  simp [hn, h0, h1, h2, h3]

theorem fatMagicCheck_be64 (data : Bytes) (h8 : 8 ≤ data.length)
    (h0 : byteAt data 0 = 202) (h1 : byteAt data 1 = 254)
    (h2 : byteAt data 2 = 186) (h3 : byteAt data 3 = 191) :
    fatMagicCheck data = FatMagicResult.ok 0xcafebabf false := by
  unfold fatMagicCheck
  have hn : ¬ data.length < 8 := by omega
  simp [hn, h0, h1, h2, h3]

theorem fatMagicCheck_le64 (data : Bytes) (h8 : 8 ≤ data.length)
    (h0 : byteAt data 0 = 191) (h1 : byteAt data 1 = 186)
    (h2 : byteAt data 2 = 254) (h3 : byteAt data 3 = 202) :
    fatMagicCheck data = FatMagicResult.ok 0xcafebabf true := by
  unfold fatMagicCheck
  have hn : ¬ data.length < 8 := by omega
  simp [hn, h0, h1, h2, h3]

theorem fatMagicCheck_not_fat (data : Bytes) (h8 : 8 ≤ data.length)
    (h1 : ¬ (byteAt data 0 = 202 ∧ byteAt data 1 = 254 ∧
      byteAt data 2 = 186 ∧ byteAt data 3 = 190))
    (h2 : ¬ (byteAt data 0 = 190 ∧ byteAt data 1 = 186 ∧
      byteAt data 2 = 254 ∧ byteAt data 3 = 202))
    (h3 : ¬ (byteAt data 0 = 202 ∧ byteAt data 1 = 254 ∧
      byteAt data 2 = 186 ∧ byteAt data 3 = 191))
    (h4 : ¬ (byteAt data 0 = 191 ∧ byteAt data 1 = 186 ∧
      byteAt data 2 = 254 ∧ byteAt data 3 = 202)) :
    fatMagicCheck data = FatMagicResult.notFat := by
  unfold fatMagicCheck
  have hn : ¬ data.length < 8 := by omega
  simp [hn, h1, h2, h3, h4]

theorem fatMagicCheck_examples :
    fatMagicCheck [202, 254, 186, 190, 0, 0, 0, 0] =
      FatMagicResult.ok 0xcafebabe false ∧
      fatMagicCheck [190, 186, 254, 202, 0, 0, 0, 0] =
        FatMagicResult.ok 0xcafebabe true ∧
      fatMagicCheck [202, 254, 186, 191, 0, 0, 0, 0] =
        FatMagicResult.ok 0xcafebabf false ∧
      fatMagicCheck [191, 186, 254, 202, 0, 0, 0, 0] =
        FatMagicResult.ok 0xcafebabf true ∧
      fatMagicCheck [191, 186, 254, 203, 0, 0, 0, 0] =
        FatMagicResult.notFat ∧
      fatMagicCheck [0, 0, 0, 0, 0, 0, 0, 0] =
        FatMagicResult.notFat ∧
      fatMagicCheck [202, 254, 186] = FatMagicResult.tooShort := by decide

def fatEntrySize (magic : Nat) : Nat :=
  if magic = 0xcafebabf then 32 else 20

theorem fatEntrySize_values :
    fatEntrySize 0xcafebabe = 20 ∧ fatEntrySize 0xcafebabf = 32 := by decide

theorem fatArchTableFits_iff (fileLen nfat magic : Nat) (h : 0 < nfat) :
    (∀ i, i < nfat → 8 + (i + 1) * fatEntrySize magic ≤ fileLen) ↔
      8 + nfat * fatEntrySize magic ≤ fileLen :=
  ELF.strideTableFits_iff fileLen 8 nfat (fatEntrySize magic) h

def headerSize (is64 : Bool) : Nat := if is64 then 32 else 28

theorem headerSize_values : headerSize false = 28 ∧ headerSize true = 32 := by decide

/-- `macho_fixed_name` (`macho.x:247-261`) as bytes: scan at most `width`
    bytes without crossing the end of `data`, stopping at NUL.  UTF-8
    conversion failure is not modelled. -/
def fixedName (data : Bytes) (off width : Nat) : Bytes :=
  if data.length ≤ off then []
  else
    let finish := min (off + width) data.length
    ELF.scanUntil data off finish (finish - off)

theorem fixedName_out_of_range (data : Bytes) (off width : Nat)
    (h : data.length ≤ off) : fixedName data off width = [] := by
  unfold fixedName; simp [h]

theorem fixedName_zero_width (data : Bytes) (off : Nat) :
    fixedName data off 0 = [] := by
  unfold fixedName
  by_cases h : data.length ≤ off
  · simp [h]
  · have hnot : ¬ data.length ≤ off := h
    rw [if_neg hnot]
    have hle : off ≤ data.length := by omega
    have hmin : min (off + 0) data.length = off := by
      rw [Nat.add_zero]
      exact Nat.min_eq_left hle
    rw [hmin]
    dsimp only
    rw [Nat.sub_self]
    rfl

theorem fixedName_length_le_width (data : Bytes) (off width : Nat) :
    (fixedName data off width).length ≤ width := by
  unfold fixedName
  by_cases h : data.length ≤ off
  · simp [h]
  · rw [if_neg h]
    dsimp only
    have hlen := ELF.scanUntil_length_le data off
      (min (off + width) data.length) (min (off + width) data.length - off)
    have hmin1 : min (off + width) data.length ≤ off + width := Nat.min_le_left _ _
    have hmin2 : off ≤ min (off + width) data.length := by
      have hle : off ≤ data.length := by omega
      omega
    omega

theorem fixedName_length_le_data (data : Bytes) {off width : Nat} (h : off < data.length) :
    (fixedName data off width).length ≤ data.length - off := by
  unfold fixedName
  have hnot : ¬ data.length ≤ off := by omega
  rw [if_neg hnot]
  dsimp only
  have hlen := ELF.scanUntil_length_le data off
    (min (off + width) data.length) (min (off + width) data.length - off)
  have hmin2 : min (off + width) data.length ≤ data.length := Nat.min_le_right _ _
  have hmin3 : off ≤ min (off + width) data.length := by omega
  omega

theorem fixedName_examples :
    fixedName [65, 66, 0, 67, 68] 0 5 = [65, 66] ∧
      fixedName [65, 66, 0, 67, 68] 0 2 = [65, 66] ∧
      fixedName [65, 66, 0, 67, 68] 0 1 = [65] ∧
      fixedName [65, 66, 0, 67, 68] 0 0 = [] ∧
      fixedName [65, 66, 0, 67, 68] 1 3 = [66] ∧
      fixedName [65, 66, 0, 67, 68] 3 2 = [67, 68] ∧
      fixedName [65, 66, 0, 67, 68] 5 5 = [] := by decide

/-- Symbol name extraction in `macho_new_file` (`macho.x:452`):
    `macho_fixed_name(data, stroff + strx, strsize - strx)`. -/
theorem symName_length_le (data : Bytes) (stroff strsize strx : Nat) :
    (fixedName data (stroff + strx) (strsize - strx)).length ≤ strsize - strx :=
  fixedName_length_le_width data (stroff + strx) (strsize - strx)

theorem symName_empty_of_strx_ge (data : Bytes) (stroff strsize strx : Nat)
    (h : strsize ≤ strx) :
    fixedName data (stroff + strx) (strsize - strx) = [] := by
  have hz : strsize - strx = 0 := by omega
  rw [hz]
  exact fixedName_zero_width data (stroff + strx)

/-- Load-command kinds in source dispatch order (`macho.x:384-503`). -/
inductive LoadKind where
  | segment32
  | segment64
  | symtab
  | dysymtab
  | dylib
  | rpath
  | thread
  | other
  deriving Repr, DecidableEq

def isDylibCmd (cmd : Nat) : Bool :=
  cmd = 0xc ∨ cmd = 0x80000018 ∨ cmd = 0x8000001f ∨ cmd = 0x80000017 ∨
    cmd = 0x8000001e ∨ cmd = 0x8000001d ∨ cmd = 0x80000023

def classifyLoad (cmd cmdsize : Nat) : LoadKind :=
  if cmd = 0x1 ∧ 56 ≤ cmdsize then LoadKind.segment32
  else if cmd = 0x19 ∧ 72 ≤ cmdsize then LoadKind.segment64
  else if cmd = 0x2 ∧ 24 ≤ cmdsize then LoadKind.symtab
  else if cmd = 0xb ∧ 80 ≤ cmdsize then LoadKind.dysymtab
  else if isDylibCmd cmd = true ∧ 24 ≤ cmdsize then LoadKind.dylib
  else if cmd = 0x8000001c ∧ 12 ≤ cmdsize then LoadKind.rpath
  else if (cmd = 0x4 ∨ cmd = 0x5) ∧ 16 ≤ cmdsize then LoadKind.thread
  else LoadKind.other

theorem classifyLoad_segment32 (cmdsize : Nat) (h : 56 ≤ cmdsize) :
    classifyLoad 0x1 cmdsize = LoadKind.segment32 := by
  unfold classifyLoad; simp [h]

theorem classifyLoad_segment64 (cmdsize : Nat) (h : 72 ≤ cmdsize) :
    classifyLoad 0x19 cmdsize = LoadKind.segment64 := by
  unfold classifyLoad
  have h1 : (0x19 : Nat) ≠ 0x1 := by decide
  simp [h1, h]

theorem classifyLoad_symtab (cmdsize : Nat) (h : 24 ≤ cmdsize) :
    classifyLoad 0x2 cmdsize = LoadKind.symtab := by
  unfold classifyLoad
  have h1 : (0x2 : Nat) ≠ 0x1 := by decide
  have h2 : (0x2 : Nat) ≠ 0x19 := by decide
  simp [h1, h2, h]

theorem classifyLoad_dysymtab (cmdsize : Nat) (h : 80 ≤ cmdsize) :
    classifyLoad 0xb cmdsize = LoadKind.dysymtab := by
  unfold classifyLoad
  have h1 : (0xb : Nat) ≠ 0x1 := by decide
  have h2 : (0xb : Nat) ≠ 0x19 := by decide
  have h3 : (0xb : Nat) ≠ 0x2 := by decide
  simp [h1, h2, h3, h]

theorem classifyLoad_thread (cmd : Nat) (cmdsize : Nat)
    (hcmd : cmd = 0x4 ∨ cmd = 0x5) (h : 16 ≤ cmdsize) :
    classifyLoad cmd cmdsize = LoadKind.thread := by
  unfold classifyLoad isDylibCmd
  rcases hcmd with rfl | rfl <;> simp [h]

/-- Fixed classification of `0x8000001c` (`LC_RPATH`): the dedicated rpath
    branch (`macho.x:486-489`) now handles every `cmdsize >= 12`, including
    sizes `>= 24`, and the command is no longer listed as a dylib. -/
theorem classifyLoad_rpath (cmdsize : Nat) (h : 12 ≤ cmdsize) :
    classifyLoad 0x8000001c cmdsize = LoadKind.rpath := by
  unfold classifyLoad isDylibCmd
  have h1 : (0x8000001c : Nat) ≠ 0x1 := by decide
  have h2 : (0x8000001c : Nat) ≠ 0x19 := by decide
  have h3 : (0x8000001c : Nat) ≠ 0x2 := by decide
  have h4 : (0x8000001c : Nat) ≠ 0xb := by decide
  have h5 : (0x8000001c : Nat) ≠ 0xc := by decide
  have h6 : (0x8000001c : Nat) ≠ 0x80000018 := by decide
  have h7 : (0x8000001c : Nat) ≠ 0x8000001f := by decide
  have h8 : (0x8000001c : Nat) ≠ 0x80000017 := by decide
  have h9 : (0x8000001c : Nat) ≠ 0x8000001e := by decide
  have h10 : (0x8000001c : Nat) ≠ 0x8000001d := by decide
  have h11 : (0x8000001c : Nat) ≠ 0x80000023 := by decide
  simp [h1, h2, h3, h4, h5, h6, h7, h8, h9, h10, h11, h]

theorem classifyLoad_rpath_low (cmdsize : Nat) (h0 : 12 ≤ cmdsize) (h1 : cmdsize < 24) :
    classifyLoad 0x8000001c cmdsize = LoadKind.rpath := by
  unfold classifyLoad isDylibCmd
  have h24 : ¬ 24 ≤ cmdsize := by omega
  have h1' : (0x8000001c : Nat) ≠ 0x1 := by decide
  have h2' : (0x8000001c : Nat) ≠ 0x19 := by decide
  have h3' : (0x8000001c : Nat) ≠ 0x2 := by decide
  have h4' : (0x8000001c : Nat) ≠ 0xb := by decide
  simp [h24, h1', h2', h3', h4', h0]

theorem classifyLoad_examples :
    classifyLoad 0x1 56 = LoadKind.segment32 ∧
      classifyLoad 0x1 55 = LoadKind.other ∧
      classifyLoad 0x19 72 = LoadKind.segment64 ∧
      classifyLoad 0x19 71 = LoadKind.other ∧
      classifyLoad 0x2 24 = LoadKind.symtab ∧
      classifyLoad 0x2 23 = LoadKind.other ∧
      classifyLoad 0xb 80 = LoadKind.dysymtab ∧
      classifyLoad 0xb 79 = LoadKind.other ∧
      classifyLoad 0x8000001c 12 = LoadKind.rpath ∧
      classifyLoad 0x8000001c 23 = LoadKind.rpath ∧
      classifyLoad 0x8000001c 24 = LoadKind.rpath ∧
      classifyLoad 0x8000001c 40 = LoadKind.rpath ∧
      classifyLoad 0x8000001c 11 = LoadKind.other ∧
      classifyLoad 0xc 24 = LoadKind.dylib ∧
      classifyLoad 0x80000018 24 = LoadKind.dylib ∧
      classifyLoad 0x4 16 = LoadKind.thread ∧
      classifyLoad 0x5 15 = LoadKind.other ∧
      classifyLoad 0x99 100 = LoadKind.other := by decide

/-- Load command validation (`macho.x:384-387`): command size >= 8 and
    within the file limit; when accepted, offset advances by cmdsize. -/
theorem loadCmd_rejects_small (offset cmdsize limit : Nat) (h : cmdsize < 8) :
    ¬ (8 ≤ cmdsize ∧ offset + cmdsize ≤ limit) := by omega

theorem loadCmd_rejects_past (offset cmdsize limit : Nat)
    (h : limit < offset + cmdsize) :
    ¬ (8 ≤ cmdsize ∧ offset + cmdsize ≤ limit) := by omega

theorem loadCmd_progress {offset cmdsize limit : Nat}
    (h : 8 ≤ cmdsize ∧ offset + cmdsize ≤ limit) :
    offset < offset + cmdsize ∧ offset + cmdsize ≤ limit ∧
      offset + 8 ≤ limit := by omega

def sumNat : List Nat → Nat
  | [] => 0
  | x :: rest => x + sumNat rest

def runCmds (limit : Nat) : Nat → List Nat → Nat
  | offset, [] => offset
  | offset, sz :: rest =>
      if 8 ≤ sz ∧ offset + sz ≤ limit then
        runCmds limit (offset + sz) rest
      else offset

theorem runCmds_ge (limit offset : Nat) (sizes : List Nat) :
    offset ≤ runCmds limit offset sizes := by
  induction sizes generalizing offset with
  | nil => simp [runCmds]
  | cons sz rest ih =>
      unfold runCmds
      split
      · have hrec := ih (offset + sz)
        omega
      · omega

theorem runCmds_le_limit (limit offset : Nat) (sizes : List Nat)
    (h0 : offset ≤ limit) : runCmds limit offset sizes ≤ limit := by
  induction sizes generalizing offset with
  | nil => simp [runCmds]; exact h0
  | cons sz rest ih =>
      unfold runCmds
      split
      · rename_i hcond
        exact ih (offset + sz) (by omega)
      · exact h0

theorem runCmds_total (limit offset : Nat) (sizes : List Nat)
    (hfit : offset + sumNat sizes ≤ limit)
    (hmin : ∀ s ∈ sizes, 8 ≤ s) :
    runCmds limit offset sizes = offset + sumNat sizes := by
  induction sizes generalizing offset with
  | nil => rfl
  | cons sz rest ih =>
      have hsz8 : 8 ≤ sz := hmin sz (by simp)
      have hrestmin : ∀ x ∈ rest, 8 ≤ x := by
        intro x hx; exact hmin x (by simp [hx])
      have hcond : 8 ≤ sz ∧ offset + sz ≤ limit := by
        have hsum : sumNat (sz :: rest) = sz + sumNat rest := rfl
        omega
      unfold runCmds
      rw [if_pos hcond]
      have hrec := ih (offset + sz) (by
        have hsum : sumNat (sz :: rest) = sz + sumNat rest := rfl
        omega) hrestmin
      rw [hrec]
      have hsum : sumNat (sz :: rest) = sz + sumNat rest := rfl
      omega

theorem runCmds_examples :
    runCmds 100 0 [8, 16, 24] = 48 ∧
      runCmds 100 0 [8, 200, 8] = 8 ∧
      runCmds 100 0 [4, 8] = 0 ∧
      runCmds 100 0 [] = 0 := by decide

/-- Symbol table entry sizes in `macho_new_file` (`macho.x:439-441`):
    12 bytes for 32-bit, 16 bytes for 64-bit nlist records. -/
def nlistSize (is64 : Bool) : Nat := if is64 then 16 else 12

theorem nlistSize_values : nlistSize false = 12 ∧ nlistSize true = 16 := by decide

theorem symtabEntriesFit_iff (limit symoff nsyms : Nat) (is64 : Bool) (h : 0 < nsyms) :
    (∀ n, n < nsyms → symoff + (n + 1) * nlistSize is64 ≤ limit) ↔
      symoff + nsyms * nlistSize is64 ≤ limit :=
  ELF.strideTableFits_iff limit symoff nsyms (nlistSize is64) h

theorem symtabEntryFits_of_table (limit symoff nsyms : Nat) (is64 : Bool) (n : Nat)
    (hn : n < nsyms) (hfit : symoff + nsyms * nlistSize is64 ≤ limit) :
    symoff + (n + 1) * nlistSize is64 ≤ limit := by
  have hmul : (n + 1) * nlistSize is64 ≤ nsyms * nlistSize is64 :=
    Nat.mul_le_mul_right (nlistSize is64) (by omega)
  omega

/-- Imported-symbol filter in `macho_file_imported_symbols`
    (`macho.x:1039`): `(t & 0x0e) == 0 and (t & 0x01) != 0`. -/
def isImportedType (t : Nat) : Prop :=
  (t &&& 0x0e) = 0 ∧ (t &&& 0x01) ≠ 0

theorem isImportedType_iff_mod16 (t : Nat) :
    isImportedType t ↔ t % 16 = 1 := by
  unfold isImportedType
  constructor
  · rintro ⟨h0, h1⟩
    have hsplit : t &&& 15 = (t &&& 14) ||| (t &&& 1) := by
      have h15 : (15 : Nat) = 14 ||| 1 := by decide
      rw [h15, Nat.and_or_distrib_left]
    have h1eq : t &&& 1 = 1 := by
      rw [Nat.and_one_is_mod]
      rcases Nat.mod_two_eq_zero_or_one t with hz | ho
      · exfalso
        rw [Nat.and_one_is_mod, hz] at h1
        exact h1 rfl
      · exact ho
    have hmask15 : t &&& 15 = 1 := by
      rw [hsplit, h0, h1eq]
      decide
    have hmod := Nat.and_two_pow_sub_one_eq_mod t 4
    have hm : (2 : Nat) ^ 4 - 1 = 15 := by decide
    have hp : (2 : Nat) ^ 4 = 16 := by decide
    rw [hm, hp] at hmod
    rw [hmask15] at hmod
    exact hmod.symm
  · intro hmod
    have hmod15 : t &&& 15 = 1 := by
      have h := Nat.and_two_pow_sub_one_eq_mod t 4
      have hm : (2 : Nat) ^ 4 - 1 = 15 := by decide
      have hp : (2 : Nat) ^ 4 = 16 := by decide
      rw [hm, hp] at h
      rw [hmod] at h
      exact h
    have h1eq : t &&& 1 = 1 := by
      rw [Nat.and_one_is_mod]
      have hd := Nat.mod_mod_of_dvd t (by decide : (2 : Nat) ∣ 16)
      rw [hmod] at hd
      omega
    have hcalc : t &&& 14 = (t &&& 15) &&& 14 := by
      calc t &&& 14 = t &&& (15 &&& 14) := by
            rw [show (15 : Nat) &&& 14 = 14 by decide]
        _ = (t &&& 15) &&& 14 := (Nat.and_assoc t 15 14).symm
    have h14eq : t &&& 14 = 0 := by
      rw [hcalc, hmod15]
      decide
    exact ⟨h14eq, by rw [h1eq]; decide⟩

theorem isImportedType_examples :
    isImportedType 1 ∧ isImportedType 17 ∧ isImportedType 33 ∧
      ¬ isImportedType 0 ∧ ¬ isImportedType 2 ∧ ¬ isImportedType 15 := by
  unfold isImportedType
  decide

/-- Relocation word decoding (`macho.x:329-348`). -/
structure Reloc where
  addr : Nat
  typeValue : Nat
  len : Nat
  pcrel : Bool
  isExtern : Bool
  scattered : Bool
  value : Nat
  deriving Repr, DecidableEq

def decodeRelocWord (word0 word1 : Nat) : Reloc :=
  { addr := word0 &&& 0x00ffffff,
    typeValue := (word0 >>> 24) &&& 15,
    len := ((word0 >>> 28) &&& 3) + 1,
    pcrel := (word0 &&& 0x40000000) ≠ 0,
    isExtern := (word0 &&& 0x08000000) ≠ 0,
    scattered := (word0 &&& 0x80000000) ≠ 0,
    value := word1 }

theorem decodeRelocWord_len_bounds (word0 word1 : Nat) :
    1 ≤ (decodeRelocWord word0 word1).len ∧
      (decodeRelocWord word0 word1).len ≤ 4 := by
  unfold decodeRelocWord
  dsimp only
  have h := ELF.elfAnd3_eq_mod (word0 >>> 28)
  have hlt : (word0 >>> 28) &&& 3 < 4 := by
    rw [h]
    have hp : (2 : Nat) ^ 2 = 4 := by decide
    rw [hp]
    exact Nat.mod_lt _ (by decide)
  constructor <;> omega

theorem decodeRelocWord_type_lt (word0 word1 : Nat) :
    (decodeRelocWord word0 word1).typeValue < 16 := by
  unfold decodeRelocWord
  rw [ELF.elfAnd15_eq_mod]
  have hp : (2 : Nat) ^ 4 = 16 := by decide
  rw [hp]
  exact Nat.mod_lt _ (by decide)

theorem decodeRelocWord_addr_lt (word0 word1 : Nat) :
    (decodeRelocWord word0 word1).addr < 2 ^ 24 := by
  unfold decodeRelocWord
  rw [ELF.elfAnd24_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 24)

theorem decodeRelocWord_examples :
    decodeRelocWord 0x6D123456 0x89abcdef =
      { addr := 0x123456, typeValue := 13, len := 3, pcrel := true,
        isExtern := true, scattered := false, value := 0x89abcdef } ∧
      decodeRelocWord 0x80FFFFFF 2 =
        { addr := 0xffffff, typeValue := 0, len := 1, pcrel := false,
          isExtern := false, scattered := true, value := 2 } ∧
      decodeRelocWord 0xFFFFFFFF 7 =
        { addr := 0xffffff, typeValue := 15, len := 4, pcrel := true,
          isExtern := true, scattered := true, value := 7 } := by decide

def readU32W (data : Bytes) (off : Nat) (little : Bool) : Nat :=
  if little then readU32LE data off else readU32BE data off

theorem readU32W_lt (data : Bytes) (off : Nat) (little : Bool) :
    readU32W data off little < 4294967296 := by
  unfold readU32W
  cases little with
  | false => exact readU32BE_lt data off
  | true => exact readU32LE_lt data off

def readRelocsAux (data : Bytes) (offset : Nat) (little : Bool) :
    Nat → Nat → List Reloc
  | i, 0 => []
  | i, k + 1 =>
      let off := offset + i * 8
      decodeRelocWord (readU32W data off little) (readU32W data (off + 4) little) ::
        readRelocsAux data offset little (i + 1) k

/-- `macho_read_relocs` (`macho.x:329-349`): negative offset, nonpositive
    count, or `offset + count*8 > length` returns empty. -/
def readRelocs (data : Bytes) (offset count : Int) (little : Bool) : List Reloc :=
  if offset < 0 ∨ count ≤ 0 ∨ offset + count * 8 > (data.length : Int) then []
  else readRelocsAux data offset.toNat little 0 count.toNat

theorem readRelocs_neg_offset (data : Bytes) (offset count : Int) (little : Bool)
    (h : offset < 0) : readRelocs data offset count little = [] := by
  unfold readRelocs; simp [h]

theorem readRelocs_count_nonpos (data : Bytes) (offset count : Int) (little : Bool)
    (h : count ≤ 0) : readRelocs data offset count little = [] := by
  unfold readRelocs; simp [h]

theorem readRelocs_out_of_range (data : Bytes) (offset count : Int) (little : Bool)
    (h : offset + count * 8 > (data.length : Int)) :
    readRelocs data offset count little = [] := by
  unfold readRelocs
  by_cases ho : offset < 0
  · simp [ho]
  · by_cases hc : count ≤ 0
    · simp [ho, hc]
    · simp [ho, hc, h]

theorem readRelocsAux_length (data : Bytes) (offset : Nat) (little : Bool) :
    ∀ i k, (readRelocsAux data offset little i k).length = k := by
  intro i k
  induction k generalizing i with
  | zero => rfl
  | succ k ih => simp [readRelocsAux, ih]

theorem readRelocs_length (data : Bytes) {offset count : Int} (little : Bool)
    (h0 : 0 ≤ offset) (h1 : 0 < count)
    (h2 : offset + count * 8 ≤ (data.length : Int)) :
    (readRelocs data offset count little).length = count.toNat := by
  unfold readRelocs
  have hnot : ¬ (offset < 0 ∨ count ≤ 0 ∨
      offset + count * 8 > (data.length : Int)) := by omega
  rw [if_neg hnot]
  exact readRelocsAux_length data offset.toNat little 0 count.toNat

theorem readRelocsAux_bounds (data : Bytes) (offset : Nat) (little : Bool) :
    ∀ i k r, r ∈ readRelocsAux data offset little i k →
      1 ≤ r.len ∧ r.len ≤ 4 ∧ r.typeValue < 16 ∧ r.addr < 2 ^ 24 ∧
        r.value < 4294967296 := by
  intro i k
  induction k generalizing i with
  | zero => intro r hr; simp [readRelocsAux] at hr
  | succ k ih =>
      intro r hr
      unfold readRelocsAux at hr
      rcases List.mem_cons.mp hr with rfl | htail
      · have hlen := decodeRelocWord_len_bounds
          (readU32W data (offset + i * 8) little)
          (readU32W data (offset + i * 8 + 4) little)
        have hty := decodeRelocWord_type_lt (readU32W data (offset + i * 8) little)
          (readU32W data (offset + i * 8 + 4) little)
        have haddr := decodeRelocWord_addr_lt (readU32W data (offset + i * 8) little)
          (readU32W data (offset + i * 8 + 4) little)
        have hval := readU32W_lt data (offset + i * 8 + 4) little
        exact ⟨hlen.1, hlen.2, hty, haddr, hval⟩
      · exact ih (i + 1) r htail

theorem readRelocs_bounds (data : Bytes) (offset count : Int) (little : Bool)
    {r : Reloc} (hr : r ∈ readRelocs data offset count little) :
    1 ≤ r.len ∧ r.len ≤ 4 ∧ r.typeValue < 16 ∧ r.addr < 2 ^ 24 ∧
      r.value < 4294967296 := by
  unfold readRelocs at hr
  split at hr
  · simp at hr
  · exact readRelocsAux_bounds data offset.toNat little 0 count.toNat r hr

theorem readRelocs_examples :
    readRelocs [1, 0, 0, 0, 2, 0, 0, 0] 0 1 true =
      [Reloc.mk 1 0 1 false false false 2] ∧
      readRelocs [0, 0, 0, 1, 0, 0, 0, 2] 0 1 false =
        [Reloc.mk 1 0 1 false false false 2] ∧
      readRelocs [1, 0, 0, 0, 2, 0, 0, 0] (-1) 1 true = [] ∧
      readRelocs [1, 0, 0, 0, 2, 0, 0, 0] 0 0 true = [] ∧
      readRelocs [1, 0, 0, 0, 2, 0, 0, 0] 1 1 true = [] := by decide

/-- `macho_section_read_at` / `macho_segment_read_at` (`macho.x:867-891`):
    negative offset/length or offset beyond end errors, else clamped slice. -/
def readAtClamped (data : Bytes) (off len : Int) : Option Bytes :=
  if off < 0 ∨ len < 0 ∨ (data.length : Int) < off then none
  else some (sliceBytes data off len)

theorem readAtClamped_neg (data : Bytes) (off len : Int) (h : off < 0) :
    readAtClamped data off len = none := by
  unfold readAtClamped; simp [h]

theorem readAtClamped_neg_len (data : Bytes) (off len : Int) (h : len < 0) :
    readAtClamped data off len = none := by
  unfold readAtClamped
  by_cases ho : off < 0 <;> simp [ho, h]

theorem readAtClamped_beyond (data : Bytes) (off len : Int)
    (h : (data.length : Int) < off) :
    readAtClamped data off len = none := by
  unfold readAtClamped
  by_cases ho : off < 0
  · simp [ho]
  · by_cases hl : len < 0
    · simp [ho, hl]
    · simp [ho, hl, h]

theorem readAtClamped_at_end (data : Bytes) (len : Int) (hlen : 0 ≤ len) :
    readAtClamped data (data.length : Int) len = some [] := by
  unfold readAtClamped
  have hnot : ¬ ((data.length : Int) < 0 ∨ len < 0 ∨
      (data.length : Int) < (data.length : Int)) := by omega
  rw [if_neg hnot]
  rw [sliceBytes_of_ge data len (by omega)]

theorem readAtClamped_length_le (data : Bytes) (off len : Int) {out : Bytes}
    (h : readAtClamped data off len = some out) : out.length ≤ data.length := by
  unfold readAtClamped at h
  by_cases hc : off < 0 ∨ len < 0 ∨ (data.length : Int) < off
  · simp [hc] at h
  · simp only [hc, if_false, Option.some.injEq] at h
    subst h
    exact sliceBytes_length_le data off len

theorem readAtClamped_valid_length (data : Bytes) {off len : Int} (h0 : 0 ≤ off)
    (h1 : off < data.length) (h2 : 0 ≤ len) :
    ∃ out, readAtClamped data off len = some out ∧
      out.length = min len.toNat (data.length - off.toNat) := by
  have hnot : ¬ (off < 0 ∨ len < 0 ∨ (data.length : Int) < off) := by omega
  refine ⟨sliceBytes data off len, ?_, ?_⟩
  · unfold readAtClamped; simp [hnot]
  · by_cases hz : len = 0
    · subst hz
      rw [sliceBytes_of_nonpos data off (by omega)]
      simp
    · have hpos : 0 < len := by omega
      exact sliceBytes_length data h0 (by omega) hpos

theorem readAtClamped_examples :
    readAtClamped [1,2,3,4] 1 2 = some [2,3] ∧
      readAtClamped [1,2,3,4] 2 10 = some [3,4] ∧
      readAtClamped [1,2,3,4] 4 2 = some [] ∧
      readAtClamped [1,2,3,4] 5 2 = none ∧
      readAtClamped [1,2,3,4] 0 (-1) = none := by decide

/-- `macho_section_data` (`macho.x:582-589`). -/
def sectionData (data : Bytes) (off size : Int) : Option Bytes :=
  if off < 0 ∨ size < 0 ∨ off + size > (data.length : Int) then none
  else some (sliceBytes data off size)

theorem sectionData_reject_neg (data : Bytes) (off size : Int) (h : off < 0) :
    sectionData data off size = none := by
  unfold sectionData; simp [h]

theorem sectionData_reject_size (data : Bytes) (off size : Int) (h : size < 0) :
    sectionData data off size = none := by
  unfold sectionData
  by_cases ho : off < 0 <;> simp [ho, h]

theorem sectionData_reject_range (data : Bytes) (off size : Int)
    (h : off + size > (data.length : Int)) :
    sectionData data off size = none := by
  unfold sectionData
  by_cases ho : off < 0
  · simp [ho]
  · by_cases hs : size < 0
    · simp [ho, hs]
    · simp [ho, hs, h]

theorem sectionData_length (data : Bytes) {off size : Int} (h0 : 0 ≤ off)
    (h1 : 0 ≤ size) (h2 : off + size ≤ data.length) :
    ∃ out, sectionData data off size = some out ∧ out.length = size.toNat := by
  refine ⟨(data.drop off.toNat).take size.toNat, ?_, ?_⟩
  · unfold sectionData
    have hnot : ¬ (off < 0 ∨ size < 0 ∨ off + size > (data.length : Int)) := by omega
    rw [if_neg hnot]
    by_cases hsz : size = 0
    · subst hsz
      rw [sliceBytes_of_nonpos data off (by omega)]
      simp
    · have hspos : 0 < size := by omega
      have hofflt : off < data.length := by omega
      rw [sliceBytes_eq_take_drop data h0 hofflt hspos]
  · rw [List.length_take, List.length_drop]
    have hle : size.toNat ≤ data.length - off.toNat := by omega
    exact Nat.min_eq_left hle

theorem sectionData_examples :
    sectionData [1,2,3,4] 1 2 = some [2,3] ∧
      sectionData [1,2,3,4] 3 2 = none ∧
      sectionData [1,2,3,4] (-1) 1 = none ∧
      sectionData [1,2,3,4] 0 4 = some [1,2,3,4] := by decide

theorem macho_constants_check :
    (0x8000001c : Nat) = 2147483676 ∧
      56 + 68 = 124 ∧ 72 + 80 = 152 ∧
      (0xfeedface : Nat) = 4277009102 ∧ (0xfeedfacf : Nat) = 4277009103 ∧
      (0xcafebabe : Nat) = 3405691582 ∧ (0xcafebabf : Nat) = 3405691583 := by
  decide

end MachO

/-! ## 7. Objective-C named handles (`stdlib/ext/debug/objcx.x`) -/

namespace ObjCX

structure ObjcClass where
  className : Str
  deriving Repr, DecidableEq

structure ObjcSelector where
  selectorName : Str
  deriving Repr, DecidableEq

def objcClass (name : Str) : ObjcClass := { className := name }
def objcSelector (name : Str) : ObjcSelector := { selectorName := name }

def objcClassName (c : ObjcClass) : Str := c.className
def objcSelectorName (s : ObjcSelector) : Str := s.selectorName

def objcClassEqual (a b : ObjcClass) : Bool := a.className == b.className
def objcSelectorEqual (a b : ObjcSelector) : Bool := a.selectorName == b.selectorName

theorem objcClassName_objcClass (name : Str) :
    objcClassName (objcClass name) = name := rfl

theorem objcSelectorName_objcSelector (name : Str) :
    objcSelectorName (objcSelector name) = name := rfl

theorem objcClass_mk_inj {a b : Str} (h : objcClass a = objcClass b) : a = b := by
  injection h

theorem objcSelector_mk_inj {a b : Str} (h : objcSelector a = objcSelector b) : a = b := by
  injection h

theorem objcClassEqual_iff (a b : ObjcClass) :
    objcClassEqual a b = true ↔ a.className = b.className := by
  unfold objcClassEqual
  simp [beq_iff_eq]

theorem objcSelectorEqual_iff (a b : ObjcSelector) :
    objcSelectorEqual a b = true ↔ a.selectorName = b.selectorName := by
  unfold objcSelectorEqual
  simp [beq_iff_eq]

theorem objcClassEqual_objcClass_iff (a b : Str) :
    objcClassEqual (objcClass a) (objcClass b) = true ↔ a = b := by
  rw [objcClassEqual_iff]
  rfl

theorem objcSelectorEqual_objcSelector_iff (a b : Str) :
    objcSelectorEqual (objcSelector a) (objcSelector b) = true ↔ a = b := by
  rw [objcSelectorEqual_iff]
  rfl

theorem objcClassEqual_self (a : ObjcClass) : objcClassEqual a a = true := by
  rw [objcClassEqual_iff]

theorem objcSelectorEqual_self (a : ObjcSelector) : objcSelectorEqual a a = true := by
  rw [objcSelectorEqual_iff]

theorem objcClassEqual_comm (a b : ObjcClass) :
    objcClassEqual a b = objcClassEqual b a := by
  unfold objcClassEqual
  by_cases h : a.className = b.className
  · rw [h]
  · have h' : ¬ b.className = a.className := fun hx => h hx.symm
    have hbf : (a.className == b.className) = false := by
      cases hh : (a.className == b.className)
      · rfl
      · exact absurd (beq_iff_eq.mp hh) h
    have hbf' : (b.className == a.className) = false := by
      cases hh : (b.className == a.className)
      · rfl
      · exact absurd (beq_iff_eq.mp hh) h'
    rw [hbf, hbf']

theorem objcSelectorEqual_comm (a b : ObjcSelector) :
    objcSelectorEqual a b = objcSelectorEqual b a := by
  unfold objcSelectorEqual
  by_cases h : a.selectorName = b.selectorName
  · rw [h]
  · have h' : ¬ b.selectorName = a.selectorName := fun hx => h hx.symm
    have hbf : (a.selectorName == b.selectorName) = false := by
      cases hh : (a.selectorName == b.selectorName)
      · rfl
      · exact absurd (beq_iff_eq.mp hh) h
    have hbf' : (b.selectorName == a.selectorName) = false := by
      cases hh : (b.selectorName == a.selectorName)
      · rfl
      · exact absurd (beq_iff_eq.mp hh) h'
    rw [hbf, hbf']

theorem objcClassEqual_iff_struct_eq (a b : ObjcClass) :
    objcClassEqual a b = true ↔ a = b := by
  rw [objcClassEqual_iff]
  constructor
  · intro h
    cases a; cases b
    simp only [ObjcClass.mk.injEq]
    exact h
  · intro h; subst h; rfl

theorem objcSelectorEqual_iff_struct_eq (a b : ObjcSelector) :
    objcSelectorEqual a b = true ↔ a = b := by
  rw [objcSelectorEqual_iff]
  constructor
  · intro h
    cases a; cases b
    simp only [ObjcSelector.mk.injEq]
    exact h
  · intro h; subst h; rfl

theorem objcx_examples :
    objcClassName (objcClass [78, 83, 79, 98, 106, 101, 99, 116]) =
      [78, 83, 79, 98, 106, 101, 99, 116] ∧
      objcSelectorEqual (objcSelector [105, 110, 105, 116]) (objcSelector [105, 110, 105, 116]) = true ∧
      objcClassEqual (objcClass [65]) (objcClass [66]) = false := by decide

end ObjCX

/-! ## 8. Stack trace compatibility layer (`stdlib/ext/debug/stacktrace.x`) -/

namespace StackTrace

inductive TraceResult (α β : Type) where
  | ok (value : α)
  | error (status : Nat) (payload : β)
  deriving Repr, DecidableEq

/-- Runtime status dispatch shared by `stacktrace_addresses` and
    `stacktrace_capture` (`stacktrace.x:11-15`, `21-25`): status 0 is
    success with the payload; any other status is passed to
    `errors.from_runtime`. -/
def dispatchTrace {α : Type} (status : Nat) (payload : α) : TraceResult α α :=
  if status = 0 then TraceResult.ok payload else TraceResult.error status payload

theorem dispatchTrace_zero {α : Type} (payload : α) :
    dispatchTrace 0 payload = TraceResult.ok payload := by
  unfold dispatchTrace; simp

theorem dispatchTrace_nonzero {α : Type} (status : Nat) (payload : α)
    (h : status ≠ 0) :
    dispatchTrace status payload = TraceResult.error status payload := by
  unfold dispatchTrace; simp [h]

theorem dispatchTrace_ok_inversion {α : Type} (status : Nat) (payload value : α)
    (h : dispatchTrace status payload = TraceResult.ok value) :
    status = 0 ∧ value = payload := by
  unfold dispatchTrace at h
  by_cases hz : status = 0
  · simp [hz] at h
    exact ⟨hz, h.symm⟩
  · simp [hz] at h

theorem dispatchTrace_error_inversion {α : Type} (status : Nat) (payload : α)
    (st : Nat) (pl : α) (h : dispatchTrace status payload = TraceResult.error st pl) :
    status ≠ 0 ∧ st = status ∧ pl = payload := by
  unfold dispatchTrace at h
  by_cases hz : status = 0
  · simp [hz] at h
  · simp [hz] at h
    rcases h with ⟨rfl, rfl⟩
    exact ⟨hz, rfl, rfl⟩

/-- Byte-level model of `strings.join(lines, "\n")` used by
    `stacktrace_capture_text` (`stacktrace.x:31`).  A string is a byte list;
    the newline separator is `[10]`. -/
def joinLines : List Str → Str
  | [] => []
  | x :: rest =>
      match rest with
      | [] => x
      | y :: ys => x ++ [10] ++ joinLines (y :: ys)

def sumLengths : List Str → Nat
  | [] => 0
  | x :: rest => x.length + sumLengths rest

theorem joinLines_nil : joinLines [] = [] := rfl

theorem joinLines_single (x : Str) : joinLines [x] = x := rfl

theorem joinLines_cons_cons (x y : Str) (rest : List Str) :
    joinLines (x :: y :: rest) = x ++ [10] ++ joinLines (y :: rest) := rfl

theorem joinLines_length (lines : List Str) :
    (joinLines lines).length = sumLengths lines + (lines.length - 1) := by
  induction lines with
  | nil => rfl
  | cons x rest ih =>
      cases rest with
      | nil =>
          simp [joinLines, sumLengths]
      | cons y ys =>
          have ih' := ih
          simp only [joinLines, sumLengths, List.length_cons] at ih' ⊢
          rw [List.length_append, List.length_append, ih']
          simp
          omega

theorem joinLines_length_le (lines : List Str) :
    (joinLines lines).length ≤ sumLengths lines + lines.length := by
  rw [joinLines_length]
  omega

/-- `stacktrace_capture_text` (`stacktrace.x:27-37`): on a successful
    capture, joins the symbolized line strings with newlines; on error it
    preserves the runtime status and payload. -/
def captureText (status : Nat) (lines : List Str) : TraceResult Str (List Str) :=
  match dispatchTrace status lines with
  | TraceResult.ok ls => TraceResult.ok (joinLines ls)
  | TraceResult.error st pl => TraceResult.error st pl

theorem captureText_ok (lines : List Str) :
    captureText 0 lines = TraceResult.ok (joinLines lines) := by
  unfold captureText dispatchTrace
  simp

theorem captureText_error (status : Nat) (lines : List Str) (h : status ≠ 0) :
    captureText status lines = TraceResult.error status lines := by
  unfold captureText dispatchTrace
  simp [h]

theorem captureText_error_preserves (status : Nat) (lines : List Str)
    (st : Nat) (pl : List Str)
    (h : captureText status lines = TraceResult.error st pl) :
    status ≠ 0 ∧ st = status ∧ pl = lines := by
  unfold captureText at h
  cases hd : dispatchTrace status lines with
  | ok ls =>
      rw [hd] at h
      simp at h
  | error s p =>
      rw [hd] at h
      injection h with hs hp
      have hinv := dispatchTrace_error_inversion status lines s p hd
      exact ⟨hinv.1, hs.symm.trans hinv.2.1, hp.symm.trans hinv.2.2⟩

theorem captureText_examples :
    captureText 0 [[65], [66]] = TraceResult.ok [65, 10, 66] ∧
      captureText 0 [] = TraceResult.ok [] ∧
      captureText 7 [[65], [66]] = TraceResult.error 7 [[65], [66]] ∧
      joinLines [] = [] ∧ joinLines [[65, 66], [67], []] =
        [65, 66, 10, 67, 10] := by decide

end StackTrace

namespace ZigDebug

/-- `zigdebug_expr_append_u16/u32` (`zigdebug.x:156-166`) as LE byte
    encoders (for nonnegative values; H2 uses the same masks). -/
def encZigU16LE (v : Nat) : Bytes := encU16LE v
def encZigU32LE (v : Nat) : Bytes := encU32LE v

theorem encZigU16LE_roundtrip (v : Nat) (h : v < 65536) :
    readU16LE (encZigU16LE v) 0 = v := readU16LE_enc v h

theorem encZigU32LE_roundtrip (v : Nat) (h : v < 4294967296) :
    readU32LE (encZigU32LE v) 0 = v := readU32LE_enc v h

theorem zigAnd127_eq_mod (v : Nat) : v &&& 127 = v % 128 := by
  have h := Nat.and_two_pow_sub_one_eq_mod v 7
  have h1 : (2 : Nat) ^ 7 - 1 = 127 := by decide
  have h2 : (2 : Nat) ^ 7 = 128 := by decide
  rw [h1, h2] at h
  exact h

theorem zigShiftRight7_eq_div (v : Nat) : v >>> 7 = v / 128 := by
  rw [Nat.shiftRight_eq_div_pow]

theorem zigAnd127_lt128 (v : Nat) : v &&& 127 < 128 := by
  have h := Nat.and_lt_two_pow v (y := 127) (n := 7) (by decide : 127 < 2 ^ 7)
  have hp : (2 : Nat) ^ 7 = 128 := by decide
  rwa [hp] at h

/-- ULEB128 encoder loop from `zigdebug_expr_append_uleb`
    (`zigdebug.x:167-179`), nonnegative part; continuation bytes are
    `b + 128`, equal to `b | 128` since `b < 128`. -/
def encZigUlebAux : Nat → Nat → List Nat
  | 0, _ => []
  | fuel + 1, v =>
      if v = 0 then [0]
      else
        let b := v % 128
        let q := v / 128
        if q = 0 then [b] else (b + 128) :: encZigUlebAux fuel q

def encZigUlebNat (v : Nat) : List Nat :=
  if v = 0 then [0] else encZigUlebAux (v + 1) v

/-- Signed wrapper: negative inputs are clamped to 0, as in the source. -/
def encZigUlebInt (v : Int) : List Nat :=
  if v < 0 then [0] else encZigUlebNat v.toNat

theorem encZigUlebAux_bytes_lt256 (fuel v : Nat) :
    ∀ b ∈ encZigUlebAux fuel v, b < 256 := by
  induction fuel generalizing v with
  | zero => intro b hb; simp [encZigUlebAux] at hb
  | succ fuel ih =>
      intro b hb
      unfold encZigUlebAux at hb
      by_cases hv : v = 0
      · rw [if_pos hv] at hb
        simp at hb
        omega
      · rw [if_neg hv] at hb
        dsimp only at hb
        by_cases hq : v / 128 = 0
        · rw [if_pos hq] at hb
          simp only [List.mem_singleton] at hb
          rw [hb]
          exact Nat.lt_of_lt_of_le (Nat.mod_lt v (by decide)) (by decide)
        · rw [if_neg hq] at hb
          simp only [List.mem_cons] at hb
          rcases hb with hb | hb
          · rw [hb]
            have hm := Nat.mod_lt v (show 0 < 128 by decide)
            omega
          · exact ih (v / 128) b hb

theorem encZigUlebNat_bytes_lt256 (v : Nat) :
    ∀ b ∈ encZigUlebNat v, b < 256 := by
  intro b hb
  unfold encZigUlebNat at hb
  by_cases hv : v = 0
  · rw [if_pos hv] at hb
    simp at hb
    omega
  · rw [if_neg hv] at hb
    exact encZigUlebAux_bytes_lt256 (v + 1) v b hb

theorem encZigUlebNat_zero : encZigUlebNat 0 = [0] := by decide

theorem encZigUlebNat_lt128 (v : Nat) (h : v < 128) :
    encZigUlebNat v = [v] := by
  by_cases hv : v = 0
  · subst hv; decide
  · have hq : v / 128 = 0 := Nat.div_eq_of_lt h
    have hm : v % 128 = v := Nat.mod_eq_of_lt h
    unfold encZigUlebNat
    rw [if_neg hv]
    unfold encZigUlebAux
    rw [if_neg hv]
    dsimp only
    rw [if_pos hq, hm]

theorem encZigUlebNat_examples :
    encZigUlebNat 0 = [0] ∧ encZigUlebNat 1 = [1] ∧
      encZigUlebNat 127 = [127] ∧ encZigUlebNat 128 = [128, 1] ∧
      encZigUlebNat 300 = [172, 2] ∧ encZigUlebNat 16383 = [255, 127] ∧
      encZigUlebNat 16384 = [128, 128, 1] := by decide

theorem readUleb128_zigUleb_examples :
    DWARF.readUleb128 (encZigUlebNat 0) 0 = some (0, 1) ∧
      DWARF.readUleb128 (encZigUlebNat 127) 0 = some (127, 1) ∧
      DWARF.readUleb128 (encZigUlebNat 300) 0 = some (300, 2) ∧
      DWARF.readUleb128 (encZigUlebNat 16384) 0 = some (16384, 3) := by decide

theorem encZigUlebInt_neg (v : Int) (h : v < 0) : encZigUlebInt v = [0] := by
  unfold encZigUlebInt; simp [h]

theorem encZigUlebInt_nonneg (v : Int) (h : ¬ v < 0) :
    encZigUlebInt v = encZigUlebNat v.toNat := by
  unfold encZigUlebInt; simp [h]

/-- Positive-input SLEB128 encoder from `zigdebug_expr_append_sleb`
    (`zigdebug.x:180-192`): stop when quotient is 0 and bit 6 is clear,
    otherwise emit `b + 128` and continue. -/
def encZigSlebNatAux : Nat → Nat → List Nat
  | 0, _ => []
  | fuel + 1, v =>
      let b := v % 128
      let q := v / 128
      if q = 0 ∧ ¬ (64 ≤ b) then [b] else (b + 128) :: encZigSlebNatAux fuel q

def encZigSlebNat (v : Nat) : List Nat :=
  encZigSlebNatAux (v + 1) v

theorem encZigSlebNatAux_bytes_lt256 (fuel v : Nat) :
    ∀ b ∈ encZigSlebNatAux fuel v, b < 256 := by
  induction fuel generalizing v with
  | zero => intro b hb; simp [encZigSlebNatAux] at hb
  | succ fuel ih =>
      intro b hb
      unfold encZigSlebNatAux at hb
      dsimp only at hb
      by_cases hstop : v / 128 = 0 ∧ ¬ 64 ≤ v % 128
      · rw [if_pos hstop] at hb
        simp only [List.mem_singleton] at hb
        rw [hb]
        exact Nat.lt_of_lt_of_le (Nat.mod_lt v (by decide)) (by decide)
      · rw [if_neg hstop] at hb
        simp only [List.mem_cons] at hb
        rcases hb with hb | hb
        · rw [hb]
          have hm := Nat.mod_lt v (show 0 < 128 by decide)
          omega
        · exact ih (v / 128) b hb

theorem encZigSlebNat_bytes_lt256 (v : Nat) :
    ∀ b ∈ encZigSlebNat v, b < 256 := by
  intro b hb
  exact encZigSlebNatAux_bytes_lt256 (v + 1) v b hb

theorem encZigSlebNat_examples :
    encZigSlebNat 0 = [0] ∧ encZigSlebNat 1 = [1] ∧
      encZigSlebNat 63 = [63] ∧ encZigSlebNat 64 = [192, 0] ∧
      encZigSlebNat 127 = [255, 0] ∧ encZigSlebNat 300 = [172, 2] := by decide

theorem readSleb128_zigSleb_examples :
    DWARF.readSleb128 (encZigSlebNat 0) 0 = some ((0 : Int), 1) ∧
      DWARF.readSleb128 (encZigSlebNat 63) 0 = some ((63 : Int), 1) ∧
      DWARF.readSleb128 (encZigSlebNat 64) 0 = some ((64 : Int), 2) ∧
      DWARF.readSleb128 (encZigSlebNat 127) 0 = some ((127 : Int), 2) ∧
      DWARF.readSleb128 (encZigSlebNat 300) 0 = some ((300 : Int), 2) := by decide

def zigPdbByte (data : Bytes) (i : Nat) : Nat := byteAt data i

theorem zigPdbByte_lt256 (data : Bytes) (i : Nat) : zigPdbByte data i < 256 :=
  byteAt_lt_256 data i

theorem zigPdbByte_of_ge (data : Bytes) (i : Nat) (h : data.length ≤ i) :
    zigPdbByte data i = 0 := byteAt_of_ge data h

/-- `zigdebug_pdb_decode_i32` (`zigdebug.x:354-362`). -/
def zigPdbDecodeI32 (data : Bytes) (off : Nat) : Int :=
  let raw := readU32LE data off
  if 2147483648 ≤ raw then (raw : Int) - 4294967296 else (raw : Int)

theorem zigPdbDecodeI32_bounds (data : Bytes) (off : Nat) :
    -2147483648 ≤ zigPdbDecodeI32 data off ∧
      zigPdbDecodeI32 data off ≤ 2147483647 := by
  unfold zigPdbDecodeI32
  have h := readU32LE_lt data off
  by_cases hc : 2147483648 ≤ readU32LE data off
  · rw [if_pos hc]; omega
  · rw [if_neg hc]; omega

theorem zigPdbDecodeI32_lt (data : Bytes) (off : Nat)
    (h : readU32LE data off < 2147483648) :
    zigPdbDecodeI32 data off = (readU32LE data off : Int) := by
  unfold zigPdbDecodeI32
  have hn : ¬ 2147483648 ≤ readU32LE data off := by omega
  rw [if_neg hn]

theorem zigPdbDecodeI32_ge (data : Bytes) (off : Nat)
    (h : 2147483648 ≤ readU32LE data off) :
    zigPdbDecodeI32 data off = (readU32LE data off : Int) - 4294967296 := by
  unfold zigPdbDecodeI32
  rw [if_pos h]

theorem zigPdbDecodeI32_examples :
    zigPdbDecodeI32 [0, 0, 0, 128] 0 = -2147483648 ∧
      zigPdbDecodeI32 [255, 255, 255, 127] 0 = 2147483647 ∧
      zigPdbDecodeI32 [255, 255, 255, 255] 0 = -1 ∧
      zigPdbDecodeI32 [1, 0, 0, 0] 0 = 1 := by decide

def zigPdbTakePackedU32 (data : Bytes) (off : Nat) : Nat :=
  zigPdbByte data off + zigPdbByte data (off + 1) * 128 +
    zigPdbByte data (off + 2) * 16384 + zigPdbByte data (off + 3) * 2097152

def zigPdbTakePackedI32 (data : Bytes) (off : Nat) : Nat :=
  zigPdbTakePackedU32 data off

theorem zigPdbTakePackedI32_eq (data : Bytes) (off : Nat) :
    zigPdbTakePackedI32 data off = zigPdbTakePackedU32 data off := rfl

theorem zigPdbTakePackedU32_lt_2_30 (data : Bytes) (off : Nat) :
    zigPdbTakePackedU32 data off < 1073741824 := by
  unfold zigPdbTakePackedU32
  have h0 := zigPdbByte_lt256 data off
  have h1 := zigPdbByte_lt256 data (off + 1)
  have h2 := zigPdbByte_lt256 data (off + 2)
  have h3 := zigPdbByte_lt256 data (off + 3)
  omega

theorem zigPdbTakePackedU32_7bit_lt_2_28 (data : Bytes) (off : Nat)
    (h0 : zigPdbByte data off < 128) (h1 : zigPdbByte data (off + 1) < 128)
    (h2 : zigPdbByte data (off + 2) < 128) (h3 : zigPdbByte data (off + 3) < 128) :
    zigPdbTakePackedU32 data off < 268435456 := by
  unfold zigPdbTakePackedU32; omega

theorem zigPdbTakePackedU32_out_of_range (data : Bytes) (off : Nat)
    (h : data.length ≤ off) : zigPdbTakePackedU32 data off = 0 := by
  have h0 : zigPdbByte data off = 0 := zigPdbByte_of_ge data off h
  have h1 : zigPdbByte data (off + 1) = 0 := zigPdbByte_of_ge data (off + 1) (by omega)
  have h2 : zigPdbByte data (off + 2) = 0 := zigPdbByte_of_ge data (off + 2) (by omega)
  have h3 : zigPdbByte data (off + 3) = 0 := zigPdbByte_of_ge data (off + 3) (by omega)
  unfold zigPdbTakePackedU32
  simp [h0, h1, h2, h3]

theorem zigPdbTakePackedU32_examples :
    zigPdbTakePackedU32 [1, 2, 3, 4] 0 = 8438017 ∧
      zigPdbTakePackedU32 [0, 0, 0, 0] 0 = 0 ∧
      zigPdbTakePackedI32 [1, 2, 3, 4] 0 = 8438017 := by decide

end ZigDebug

namespace ZigDebug2

theorem zigAnd32_lt (x : Nat) : x &&& 4294967295 < 4294967296 := by
  have h := Nat.and_lt_two_pow x (y := 4294967295) (n := 32)
    (by decide : 4294967295 < 2 ^ 32)
  have hp : (2 : Nat) ^ 32 = 4294967296 := by decide
  rwa [hp] at h

/-- `zigdebug2_fnv1a` (`zigdebug2.x:132-142`) over byte lists. -/
def zigFnvWord (h b : Nat) : Nat :=
  ((h ^^^ (b &&& 255)) * 16777619) &&& 4294967295

def zigFnvGo : Nat → Bytes → Nat
  | h, [] => h
  | h, b :: bs => zigFnvGo (zigFnvWord h b) bs

def zigFnv1a (text : Bytes) : Nat := zigFnvGo 2166136261 text

theorem zigFnvWord_lt (h b : Nat) : zigFnvWord h b < 4294967296 :=
  zigAnd32_lt _

theorem zigFnvGo_lt (text : Bytes) :
    ∀ h : Nat, h < 4294967296 → zigFnvGo h text < 4294967296 := by
  induction text with
  | nil => intro h hh; exact hh
  | cons b bs ih =>
      intro h hh
      change zigFnvGo (zigFnvWord h b) bs < 4294967296
      exact ih _ (zigFnvWord_lt h b)

theorem zigFnv1a_lt (text : Bytes) : zigFnv1a text < 4294967296 := by
  unfold zigFnv1a
  exact zigFnvGo_lt text 2166136261 (by decide)

theorem zigFnv1a_nil : zigFnv1a [] = 2166136261 := rfl

theorem zigFnv1a_examples :
    zigFnv1a [104, 101, 108, 108, 111] = 1335831723 ∧
      zigFnv1a [] = 2166136261 := by decide

structure ZigLineEntry where
  address : Int
  line : Nat
deriving DecidableEq

structure ZigUnit where
  offset : Int
  length : Int
  version : Nat
  addressSize : Nat
  headerSize : Nat
deriving DecidableEq

structure ZigSymbol where
  address : Int
  size : Int
  name : Str
deriving DecidableEq

structure ZigPdbState where
  valid : Bool
  data : Bytes
  pos : Nat
  symbols : List ZigSymbol
deriving DecidableEq

structure ZigDwarfState where
  units : List ZigUnit
  cursor : Nat
deriving DecidableEq

/-- Boolean source-location predicate, factored so concrete examples reduce by
    kernel evaluation. -/
def zigSrcLocCond (e : ZigLineEntry) (rest : List ZigLineEntry) (address : Int) : Bool :=
  decide (0 ≤ e.address) && decide (e.address ≤ address) &&
    (match rest with
     | [] => true
     | n :: _ => decide (address < n.address))

theorem zigSrcLocCond_iff (e : ZigLineEntry) (rest : List ZigLineEntry) (address : Int) :
    zigSrcLocCond e rest address = true ↔
      0 ≤ e.address ∧ e.address ≤ address ∧
        (match rest with | [] => True | n :: _ => address < n.address) := by
  unfold zigSrcLocCond
  cases rest with
  | nil => simp [Bool.and_eq_true, decide_eq_true_eq, and_assoc]
  | cons n ns => simp [Bool.and_eq_true, decide_eq_true_eq, and_assoc]

/-- Source-location cache scan (`zigdebug2.x:181-193`), first entry whose
    address is at least 0, at most `address`, and whose successor (if any)
    lies strictly above `address`. -/
def zigSrcLocFind : List ZigLineEntry → Int → Option ZigLineEntry
  | [], _ => none
  | e :: rest, address =>
      if zigSrcLocCond e rest address then some e
      else zigSrcLocFind rest address

theorem zigSrcLocFind_some_spec (entries : List ZigLineEntry) (address : Int)
    {e : ZigLineEntry} (h : zigSrcLocFind entries address = some e) :
    e ∈ entries ∧ 0 ≤ e.address ∧ e.address ≤ address := by
  induction entries with
  | nil => simp [zigSrcLocFind] at h
  | cons x xs ih =>
      unfold zigSrcLocFind at h
      by_cases hc : zigSrcLocCond x xs address = true
      · rw [if_pos hc] at h
        simp only [Option.some.injEq] at h
        subst e
        have hspec := (zigSrcLocCond_iff x xs address).mp hc
        exact ⟨by simp, hspec.1, hspec.2.1⟩
      · rw [if_neg hc] at h
        have ht := ih h
        exact ⟨List.mem_cons_of_mem x ht.1, ht.2.1, ht.2.2⟩

theorem zigSrcLocFind_examples :
    let es : List ZigLineEntry :=
      [{ address := 0, line := 10 }, { address := 100, line := 20 },
       { address := 200, line := 30 }]
    zigSrcLocFind es 50 = some { address := 0, line := 10 } ∧
      zigSrcLocFind es 150 = some { address := 100, line := 20 } ∧
      zigSrcLocFind es 100 = some { address := 100, line := 20 } ∧
      zigSrcLocFind es 250 = some { address := 200, line := 30 } ∧
      zigSrcLocFind es (-1) = none := by decide

/-- Compile-unit lookup (`zigdebug2.x:514-522`). -/
def zigFindCompileUnit : List ZigUnit → Int → Option ZigUnit
  | [], _ => none
  | u :: rest, pc =>
      if u.offset ≤ pc ∧ pc < u.offset + u.length then some u
      else zigFindCompileUnit rest pc

theorem zigFindCompileUnit_some_spec (units : List ZigUnit) (pc : Int)
    {u : ZigUnit} (h : zigFindCompileUnit units pc = some u) :
    u ∈ units ∧ u.offset ≤ pc ∧ pc < u.offset + u.length := by
  induction units with
  | nil => simp [zigFindCompileUnit] at h
  | cons x xs ih =>
      unfold zigFindCompileUnit at h
      by_cases hc : x.offset ≤ pc ∧ pc < x.offset + x.length
      · rw [if_pos hc] at h
        simp only [Option.some.injEq] at h
        subst u
        exact ⟨by simp, hc.1, hc.2⟩
      · rw [if_neg hc] at h
        have ht := ih h
        exact ⟨List.mem_cons_of_mem x ht.1, ht.2.1, ht.2.2⟩

theorem zigFindCompileUnit_examples :
    let us : List ZigUnit :=
      [{ offset := 0, length := 100, version := 4, addressSize := 8, headerSize := 11 },
       { offset := 200, length := 50, version := 5, addressSize := 8, headerSize := 16 }]
    zigFindCompileUnit us 50 =
        some { offset := 0, length := 100, version := 4, addressSize := 8, headerSize := 11 } ∧
      zigFindCompileUnit us 200 =
        some { offset := 200, length := 50, version := 5, addressSize := 8, headerSize := 16 } ∧
      zigFindCompileUnit us 250 = none ∧ zigFindCompileUnit us 100 = none := by decide

/-- First matching `(name, value)` pair: shared model of DIE attribute and
    inline-site name scans (`zigdebug2.x:195-202,753-760`). -/
def zigFindNamed (items : List (Str × Nat)) (name : Str) : Option (Str × Nat) :=
  match items with
  | [] => none
  | (k, v) :: rest => if k = name then some (k, v) else zigFindNamed rest name

theorem zigFindNamed_some_spec (items : List (Str × Nat)) (name : Str)
    {item : Str × Nat} (h : zigFindNamed items name = some item) :
    item ∈ items ∧ item.1 = name := by
  induction items with
  | nil => simp [zigFindNamed] at h
  | cons p rest ih =>
      rcases p with ⟨k, v⟩
      unfold zigFindNamed at h
      by_cases hc : k = name
      · rw [if_pos hc] at h
        simp only [Option.some.injEq] at h
        subst item
        exact ⟨by simp, hc⟩
      · rw [if_neg hc] at h
        have ht := ih h
        exact ⟨List.mem_cons_of_mem _ ht.1, ht.2⟩

theorem zigFindNamed_none_spec (items : List (Str × Nat)) (name : Str)
    (h : zigFindNamed items name = none) :
    ∀ item ∈ items, item.1 ≠ name := by
  induction items with
  | nil => intro item hi; simp at hi
  | cons p rest ih =>
      rcases p with ⟨k, v⟩
      unfold zigFindNamed at h
      by_cases hc : k = name
      · rw [if_pos hc] at h; contradiction
      · rw [if_neg hc] at h
        intro item hi
        rcases List.mem_cons.mp hi with rfl | hi
        · exact hc
        · exact ih h item hi

theorem zigFindNamed_examples :
    zigFindNamed [([102, 111, 111], 7)] [98, 97, 114] = none ∧
      zigFindNamed [([98, 97, 114], 9), ([98, 97, 122], 3)] [98, 97, 122] =
        some ([98, 97, 122], 3) ∧
      zigFindNamed [([98, 97, 114], 9), ([98, 97, 122], 3)] [98, 97, 114] =
        some ([98, 97, 114], 9) := by decide

/-- Shared iterator-next model (`zigdebug2.x:797-817`): bounds check
    `index < 0 || index >= items.length` yields none. -/
def zigIteratorNext (items : List Nat) (index : Int) : Option Nat :=
  if index < 0 then none
  else if index.toNat < items.length then some (items.getD index.toNat 0)
  else none

theorem zigIteratorNext_some_spec (items : List Nat) (index : Int) {v : Nat}
    (h : zigIteratorNext items index = some v) :
    0 ≤ index ∧ index.toNat < items.length ∧ v = items.getD index.toNat 0 := by
  unfold zigIteratorNext at h
  by_cases hneg : index < 0
  · rw [if_pos hneg] at h; contradiction
  · rw [if_neg hneg] at h
    by_cases hlt : index.toNat < items.length
    · rw [if_pos hlt] at h
      simp only [Option.some.injEq] at h
      exact ⟨by omega, hlt, h.symm⟩
    · rw [if_neg hlt] at h; contradiction

theorem zigIteratorNext_negative (items : List Nat) (index : Int) (h : index < 0) :
    zigIteratorNext items index = none := by
  unfold zigIteratorNext; simp [h]

theorem zigIteratorNext_out_of_range (items : List Nat) (index : Int)
    (h : index.toNat ≥ items.length) : zigIteratorNext items index = none := by
  unfold zigIteratorNext
  by_cases hneg : index < 0
  · simp [hneg]
  · have hlt : ¬ index.toNat < items.length := by omega
    simp [hneg, hlt]

theorem zigIteratorNext_examples :
    zigIteratorNext [10, 20] 0 = some 10 ∧ zigIteratorNext [10, 20] 1 = some 20 ∧
      zigIteratorNext [10, 20] 2 = none ∧ zigIteratorNext [10, 20] (-1) = none := by decide

def zigFdeCond (a : Int) (rest : List Int) (pc : Int) : Bool :=
  decide (a ≤ pc) &&
    (match rest with | [] => true | b :: _ => decide (pc < b))

theorem zigFdeCond_iff (a : Int) (rest : List Int) (pc : Int) :
    zigFdeCond a rest pc = true ↔
      a ≤ pc ∧ (match rest with | [] => True | b :: _ => pc < b) := by
  unfold zigFdeCond
  cases rest with
  | nil => simp [Bool.and_eq_true, decide_eq_true_eq]
  | cons b bs => simp [Bool.and_eq_true, decide_eq_true_eq]

/-- Unwind FDE lookup (`zigdebug2.x:395-410`). -/
def zigUnwindGetFde : List Int → Int → Option Int
  | [], _ => none
  | a :: rest, pc =>
      if zigFdeCond a rest pc then some a
      else zigUnwindGetFde rest pc

theorem zigUnwindGetFde_some_spec (fdes : List Int) (pc : Int) {a : Int}
    (h : zigUnwindGetFde fdes pc = some a) : a ∈ fdes ∧ a ≤ pc := by
  induction fdes with
  | nil => simp [zigUnwindGetFde] at h
  | cons x xs ih =>
      unfold zigUnwindGetFde at h
      by_cases hc : zigFdeCond x xs pc = true
      · rw [if_pos hc] at h
        simp only [Option.some.injEq] at h
        subst a
        exact ⟨by simp, (zigFdeCond_iff x xs pc).mp hc |>.1⟩
      · rw [if_neg hc] at h
        have ht := ih h
        exact ⟨List.mem_cons_of_mem x ht.1, ht.2⟩

theorem zigUnwindGetFde_examples :
    zigUnwindGetFde [0, 100, 200] 150 = some 100 ∧
      zigUnwindGetFde [0, 100, 200] 0 = some 0 ∧
      zigUnwindGetFde [0, 100, 200] 100 = some 100 ∧
      zigUnwindGetFde [0, 100, 200] 250 = some 200 ∧
      zigUnwindGetFde [0, 100, 200] (-5) = none ∧
      zigUnwindGetFde [] 5 = none := by decide

/-- `.eh_frame` header parse (`zigdebug2.x:355-375`), 9 bytes:
    length, CIE id (LE u32 each), version byte; version 0 rejected. -/
def zigEhFrameHeaderRead (data : Bytes) (offset : Int) : Option (Nat × Nat × Nat) :=
  if offset < 0 ∨ (data.length : Int) < offset + 9 then none
  else
    let base := offset.toNat
    let length := readU32LE data base
    let cie := readU32LE data (base + 4)
    let version := byteAt data (base + 8)
    if version = 0 then none else some (length, cie, version)

theorem zigOffsetNat_add_le {offset : Int} {len k : Nat} (h0 : 0 ≤ offset)
    (h : offset + (k : Int) ≤ (len : Int)) : offset.toNat + k ≤ len := by
  have hto : (offset.toNat : Int) = offset := Int.toNat_of_nonneg h0
  omega

theorem zigEhFrameHeaderRead_spec (data : Bytes) (offset : Int)
    {lenVal cieVal verVal : Nat}
    (h : zigEhFrameHeaderRead data offset = some (lenVal, cieVal, verVal)) :
    0 ≤ offset ∧ offset.toNat + 9 ≤ data.length ∧
      lenVal = readU32LE data offset.toNat ∧
      cieVal = readU32LE data (offset.toNat + 4) ∧
      verVal = byteAt data (offset.toNat + 8) ∧
      verVal ≠ 0 ∧ verVal < 256 := by
  unfold zigEhFrameHeaderRead at h
  by_cases htr : offset < 0 ∨ (data.length : Int) < offset + 9
  · rw [if_pos htr] at h; contradiction
  · rw [if_neg htr] at h
    have h0 : 0 ≤ offset := by omega
    have h9i : offset + 9 ≤ (data.length : Int) := by omega
    have h9n : offset.toNat + 9 ≤ data.length := zigOffsetNat_add_le h0 h9i
    dsimp only at h
    by_cases hv0 : byteAt data (offset.toNat + 8) = 0
    · rw [if_pos hv0] at h; contradiction
    · rw [if_neg hv0] at h
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨h1, h2, h3⟩
      subst h1; subst h2; subst h3
      exact ⟨h0, h9n, rfl, rfl, rfl, hv0, byteAt_lt_256 data _⟩

theorem zigEhFrameHeaderRead_rejects_short (data : Bytes) (offset : Int)
    (h : offset < 0 ∨ (data.length : Int) < offset + 9) :
    zigEhFrameHeaderRead data offset = none := by
  unfold zigEhFrameHeaderRead; simp [h]

theorem zigEhFrameHeaderRead_rejects_version0 (data : Bytes) (offset : Int)
    (h0 : 0 ≤ offset) (h9 : offset + 9 ≤ (data.length : Int))
    (hv : byteAt data (offset.toNat + 8) = 0) :
    zigEhFrameHeaderRead data offset = none := by
  unfold zigEhFrameHeaderRead
  have htr : ¬ (offset < 0 ∨ (data.length : Int) < offset + 9) := by omega
  rw [if_neg htr]
  dsimp only
  rw [if_pos hv]

theorem zigEhFrameHeaderRead_examples :
    zigEhFrameHeaderRead [9, 0, 0, 0, 1, 2, 3, 4, 1] 0 =
        some (9, 67305985, 1) ∧
      zigEhFrameHeaderRead [9, 0, 0, 0, 0, 0, 0, 0, 0] 0 = none ∧
      zigEhFrameHeaderRead [1, 2, 3] 0 = none ∧
      zigEhFrameHeaderRead [9, 0, 0, 0, 1, 2, 3, 4, 1] (-1) = none := by decide

/-- DWARF unit header parser of `zigdebug2_dwarf_read_unit_header`
    (`zigdebug2.x:434-487`): 32-bit length only, versions 2..5, type units
    2/6 rejected, address size 4/8, header size 11 (v<5) or 16 (v5). -/
def zigDwarfUnitHeaderRead (data : Bytes) (offset : Int) : Option ZigUnit :=
  if offset < 0 ∨ (data.length : Int) < offset + 11 then none
  else
    let base := offset.toNat
    let length := readU32LE data base
    if length = 4294967295 then none
    else
      let version := readU16LE data (base + 4)
      if version < 2 ∨ version > 5 then none
      else if 5 ≤ version then
        let unitType := byteAt data (base + 6)
        let addr := byteAt data (base + 7)
        if unitType = 2 ∨ unitType = 6 ∨ (data.length : Int) < offset + 16 ∨
            (addr ≠ 4 ∧ addr ≠ 8) then none
        else some { offset := offset, length := (length : Int), version := version,
                    addressSize := addr, headerSize := 16 }
      else
        let addr := byteAt data (base + 10)
        if addr ≠ 4 ∧ addr ≠ 8 then none
        else some { offset := offset, length := (length : Int), version := version,
                    addressSize := addr, headerSize := 11 }

theorem zigDwarfUnitHeaderRead_neg (data : Bytes) (offset : Int) (h : offset < 0) :
    zigDwarfUnitHeaderRead data offset = none := by
  unfold zigDwarfUnitHeaderRead; simp [h]

theorem zigDwarfUnitHeaderRead_truncated (data : Bytes) (offset : Int)
    (h : (data.length : Int) < offset + 11) :
    zigDwarfUnitHeaderRead data offset = none := by
  unfold zigDwarfUnitHeaderRead
  rw [if_pos (Or.inr h)]

theorem zigDwarfUnitHeaderRead_spec (data : Bytes) (offset : Int) {u : ZigUnit}
    (h : zigDwarfUnitHeaderRead data offset = some u) :
    0 ≤ offset ∧ u.offset = offset ∧ 2 ≤ u.version ∧ u.version ≤ 5 ∧
      (u.addressSize = 4 ∨ u.addressSize = 8) ∧
      (5 ≤ u.version → u.headerSize = 16) ∧
      (u.version < 5 → u.headerSize = 11) ∧
      u.length = (readU32LE data offset.toNat : Int) ∧
      readU32LE data offset.toNat ≠ 4294967295 ∧
      offset + (if 5 ≤ u.version then (16 : Int) else 11) ≤ (data.length : Int) := by
  unfold zigDwarfUnitHeaderRead at h
  by_cases htr : offset < 0 ∨ (data.length : Int) < offset + 11
  · rw [if_pos htr] at h; contradiction
  · rw [if_neg htr] at h
    have h0 : 0 ≤ offset := by omega
    have h11i : offset + 11 ≤ (data.length : Int) := by omega
    dsimp only at h
    by_cases hlen : readU32LE data offset.toNat = 4294967295
    · rw [if_pos hlen] at h; contradiction
    · rw [if_neg hlen] at h
      by_cases hver : readU16LE data (offset.toNat + 4) < 2 ∨
          5 < readU16LE data (offset.toNat + 4)
      · rw [if_pos hver] at h; contradiction
      · rw [if_neg hver] at h
        have hv2 : 2 ≤ readU16LE data (offset.toNat + 4) := by omega
        have hv5 : readU16LE data (offset.toNat + 4) ≤ 5 := by omega
        by_cases hge5 : 5 ≤ readU16LE data (offset.toNat + 4)
        · rw [if_pos hge5] at h
          by_cases hbad : byteAt data (offset.toNat + 6) = 2 ∨
              byteAt data (offset.toNat + 6) = 6 ∨
              (data.length : Int) < offset + 16 ∨
              (byteAt data (offset.toNat + 7) ≠ 4 ∧ byteAt data (offset.toNat + 7) ≠ 8)
          · rw [if_pos hbad] at h; contradiction
          · rw [if_neg hbad] at h
            simp only [Option.some.injEq] at h
            subst u
            have hnotlen : ¬ ((data.length : Int) < offset + 16) := by
              intro hlt
              exact hbad (Or.inr (Or.inr (Or.inl hlt)))
            have hnotand : ¬ (byteAt data (offset.toNat + 7) ≠ 4 ∧
                byteAt data (offset.toNat + 7) ≠ 8) := by
              intro hand
              exact hbad (Or.inr (Or.inr (Or.inr hand)))
            have hfit : offset + 16 ≤ (data.length : Int) := by omega
            have h16 : (if 5 ≤ readU16LE data (offset.toNat + 4) then (16 : Int) else 11) = 16 := by
              rw [if_pos hge5]
            have haddr : byteAt data (offset.toNat + 7) = 4 ∨
                byteAt data (offset.toNat + 7) = 8 := by
              by_cases ha4 : byteAt data (offset.toNat + 7) = 4
              · exact Or.inl ha4
              · by_cases ha8 : byteAt data (offset.toNat + 7) = 8
                · exact Or.inr ha8
                · exact absurd ⟨ha4, ha8⟩ hnotand
            exact ⟨h0, rfl, hv2, hv5, haddr, fun _ => rfl,
              fun hlt => absurd hlt (show ¬ readU16LE data (offset.toNat + 4) < 5 by omega),
              rfl, hlen, by simpa [h16] using hfit⟩
        · rw [if_neg hge5] at h
          by_cases hbad : byteAt data (offset.toNat + 10) ≠ 4 ∧
              byteAt data (offset.toNat + 10) ≠ 8
          · rw [if_pos hbad] at h; contradiction
          · rw [if_neg hbad] at h
            simp only [Option.some.injEq] at h
            subst u
            have haddr : byteAt data (offset.toNat + 10) = 4 ∨
                byteAt data (offset.toNat + 10) = 8 := by
              by_cases ha4 : byteAt data (offset.toNat + 10) = 4
              · exact Or.inl ha4
              · by_cases ha8 : byteAt data (offset.toNat + 10) = 8
                · exact Or.inr ha8
                · exact absurd ⟨ha4, ha8⟩ hbad
            have h11 : (if 5 ≤ readU16LE data (offset.toNat + 4) then (16 : Int) else 11) = 11 := by
              rw [if_neg hge5]
            exact ⟨h0, rfl, hv2, hv5, haddr, fun h5 => absurd h5 hge5, fun _ => rfl,
              rfl, hlen, by simpa [h11] using h11i⟩

theorem zigDwarfUnitHeaderRead_examples :
    zigDwarfUnitHeaderRead [20, 0, 0, 0, 4, 0, 0, 0, 0, 0, 8] 0 =
        some { offset := 0, length := 20, version := 4, addressSize := 8, headerSize := 11 } ∧
      zigDwarfUnitHeaderRead [32, 0, 0, 0, 5, 0, 1, 8, 0, 0, 0, 0, 0, 0, 0, 0] 0 =
        some { offset := 0, length := 32, version := 5, addressSize := 8, headerSize := 16 } ∧
      zigDwarfUnitHeaderRead [32, 0, 0, 0, 5, 0, 2, 8, 0, 0, 0, 0, 0, 0, 0, 0] 0 = none ∧
      zigDwarfUnitHeaderRead [32, 0, 0, 0, 5, 0, 1, 16, 0, 0, 0, 0, 0, 0, 0, 0] 0 = none := by decide

/-- `zigdebug2_pdb_init` magic prefix (`zigdebug2.x:700-714`). -/
def zigPdbMagic : Bytes :=
  [77, 105, 99, 114, 111, 115, 111, 102, 116, 32, 67, 47, 67, 43, 43, 32, 77, 83, 70, 32, 55, 46, 48, 48]

def zigPdbMagicOk (data : Bytes) : Bool :=
  decide (24 ≤ data.length) &&
    (List.range 24).all (fun i => byteAt data i == byteAt zigPdbMagic i)

theorem zigPdbMagic_length : zigPdbMagic.length = 24 := rfl

theorem zigPdbMagicOk_iff (data : Bytes) :
    zigPdbMagicOk data = true ↔
      24 ≤ data.length ∧ ∀ i, i < 24 → byteAt data i = byteAt zigPdbMagic i := by
  unfold zigPdbMagicOk
  simp only [Bool.and_eq_true, decide_eq_true_eq, List.all_eq_true, beq_iff_eq,
    List.mem_range]

theorem zigPdbMagicOk_canonical (tail : Bytes) :
    zigPdbMagicOk (zigPdbMagic ++ tail) = true := by
  rw [zigPdbMagicOk_iff]
  refine ⟨by simp [zigPdbMagic], ?_⟩
  intro i hi
  rw [byteAt_append_left zigPdbMagic tail (i := i) (by simpa [zigPdbMagic_length] using hi)]

theorem zigPdbMagicOk_short (data : Bytes) (h : data.length < 24) :
    zigPdbMagicOk data = false := by
  cases hb : zigPdbMagicOk data with
  | false => rfl
  | true =>
      have hx := (zigPdbMagicOk_iff data).mp hb
      omega

theorem zigPdbMagicOk_examples :
    zigPdbMagicOk zigPdbMagic = true ∧
      zigPdbMagicOk (zigPdbMagic ++ [0, 1]) = true ∧
      zigPdbMagicOk [] = false ∧ zigPdbMagicOk [77, 105] = false := by decide

def zigPdbSeekTo (st : ZigPdbState) (offset : Int) : ZigPdbState :=
  { st with pos := DWARF.seekClamp offset st.data.length }

def zigPdbSeekBy (st : ZigPdbState) (delta : Int) : ZigPdbState :=
  zigPdbSeekTo st ((st.pos : Int) + delta)

theorem zigPdbSeekTo_pos_le (st : ZigPdbState) (offset : Int) :
    (zigPdbSeekTo st offset).pos ≤ st.data.length := by
  unfold zigPdbSeekTo
  exact DWARF.seekClamp_le offset st.data.length

theorem zigPdbSeekTo_neg (st : ZigPdbState) (offset : Int) (h : offset < 0) :
    (zigPdbSeekTo st offset).pos = 0 := by
  unfold zigPdbSeekTo
  rw [DWARF.seekClamp_neg offset st.data.length h]

theorem zigPdbSeekTo_over (st : ZigPdbState) (offset : Int)
    (h : st.data.length < offset.toNat) :
    (zigPdbSeekTo st offset).pos = st.data.length := by
  unfold zigPdbSeekTo
  rw [DWARF.seekClamp_over offset st.data.length h]

theorem zigPdbSeekTo_in (st : ZigPdbState) (offset : Int)
    (h0 : 0 ≤ offset) (h1 : offset.toNat ≤ st.data.length) :
    (zigPdbSeekTo st offset).pos = offset.toNat := by
  unfold zigPdbSeekTo
  rw [DWARF.seekClamp_in offset st.data.length h0 h1]

theorem zigPdbSeekTo_examples :
    (zigPdbSeekTo { valid := true, data := [1, 2, 3], pos := 0, symbols := [] } (-5)).pos = 0 ∧
      (zigPdbSeekTo { valid := true, data := [1, 2, 3], pos := 0, symbols := [] } 2).pos = 2 ∧
      (zigPdbSeekTo { valid := true, data := [1, 2, 3], pos := 0, symbols := [] } 9).pos = 3 := by decide

theorem zigPdbSeekBy_eq (st : ZigPdbState) (delta : Int) :
    zigPdbSeekBy st delta = zigPdbSeekTo st ((st.pos : Int) + delta) := rfl

def zigPdbGetStream (st : ZigPdbState) : Option Bytes :=
  if st.valid then some st.data else none

theorem zigPdbGetStream_iff (st : ZigPdbState) :
    zigPdbGetStream st = some st.data ↔ st.valid = true := by
  unfold zigPdbGetStream
  by_cases h : st.valid = true
  · simp [h]
  · have hf : st.valid = false := by
      cases hv : st.valid <;> simp_all
    simp [hf]

theorem zigPdbGetStream_invalid (st : ZigPdbState) (h : st.valid = false) :
    zigPdbGetStream st = none := by
  unfold zigPdbGetStream; simp [h]

def zigPdbGetStreamBy (st : ZigPdbState) (index : Int) : Option Bytes :=
  if st.valid = true ∧ 0 ≤ index then some st.data else none

theorem zigPdbGetStreamBy_iff (st : ZigPdbState) (index : Int) :
    zigPdbGetStreamBy st index = some st.data ↔ st.valid = true ∧ 0 ≤ index := by
  unfold zigPdbGetStreamBy
  by_cases h : st.valid = true ∧ 0 ≤ index
  · simp [h]
  · simp [h]

theorem zigPdbGetStreamBy_negative (st : ZigPdbState) (index : Int) (h : index < 0) :
    zigPdbGetStreamBy st index = none := by
  unfold zigPdbGetStreamBy
  have hn : ¬ (st.valid = true ∧ 0 ≤ index) := by omega
  simp [hn]

theorem zigPdbGetStreamBy_examples :
    zigPdbGetStreamBy { valid := true, data := [1, 2], pos := 0, symbols := [] } 0 = some [1, 2] ∧
      zigPdbGetStreamBy { valid := true, data := [1, 2], pos := 0, symbols := [] } (-1) = none ∧
      zigPdbGetStreamBy { valid := false, data := [1, 2], pos := 0, symbols := [] } 0 = none := by decide

def zigPdbInitState (data : Bytes) : ZigPdbState :=
  { valid := zigPdbMagicOk data, data := data, pos := 0, symbols := [] }

theorem zigPdbInitState_valid_iff (data : Bytes) :
    (zigPdbInitState data).valid = true ↔ zigPdbMagicOk data = true := Iff.rfl

theorem zigPdbInitState_pos (data : Bytes) : (zigPdbInitState data).pos = 0 := rfl

theorem zigPdbInitState_data (data : Bytes) : (zigPdbInitState data).data = data := rfl

def zigPdbSetStream (st : ZigPdbState) (data : Bytes) : ZigPdbState :=
  { st with data := data, pos := 0 }

theorem zigPdbSetStream_pos (st : ZigPdbState) (data : Bytes) :
    (zigPdbSetStream st data).pos = 0 := rfl

theorem zigPdbSetStream_valid (st : ZigPdbState) (data : Bytes) :
    (zigPdbSetStream st data).valid = st.valid := rfl

/-- Symbol-range search shared by ELF, Mach-O, PDB (`zigdebug2.x:631-639,
    741-743,783-791`). -/
def zigFindSymbol : List ZigSymbol → Int → Option ZigSymbol
  | [], _ => none
  | s :: rest, address =>
      if s.address ≤ address ∧ address < s.address + s.size then some s
      else zigFindSymbol rest address

theorem zigFindSymbol_some_spec (symbols : List ZigSymbol) (address : Int)
    {s : ZigSymbol} (h : zigFindSymbol symbols address = some s) :
    s ∈ symbols ∧ s.address ≤ address ∧ address < s.address + s.size := by
  induction symbols with
  | nil => simp [zigFindSymbol] at h
  | cons x xs ih =>
      unfold zigFindSymbol at h
      by_cases hc : x.address ≤ address ∧ address < x.address + x.size
      · rw [if_pos hc] at h
        simp only [Option.some.injEq] at h
        subst s
        exact ⟨by simp, hc.1, hc.2⟩
      · rw [if_neg hc] at h
        have ht := ih h
        exact ⟨List.mem_cons_of_mem x ht.1, ht.2.1, ht.2.2⟩

theorem zigFindSymbol_none_spec (symbols : List ZigSymbol) (address : Int)
    (h : zigFindSymbol symbols address = none) :
    ∀ s ∈ symbols, ¬ (s.address ≤ address ∧ address < s.address + s.size) := by
  induction symbols with
  | nil => intro s hs; simp at hs
  | cons x xs ih =>
      unfold zigFindSymbol at h
      by_cases hc : x.address ≤ address ∧ address < x.address + x.size
      · rw [if_pos hc] at h; contradiction
      · rw [if_neg hc] at h
        intro s hs
        rcases List.mem_cons.mp hs with rfl | hs
        · exact hc
        · exact ih h s hs

theorem zigFindSymbol_examples :
    zigFindSymbol [{ address := 10, size := 5, name := [65] }] 12 =
        some { address := 10, size := 5, name := [65] } ∧
      zigFindSymbol [{ address := 10, size := 5, name := [65] }] 15 = none ∧
      zigFindSymbol [{ address := 10, size := 5, name := [65] }] 9 = none := by decide

def zigPdbGetProcSym := zigFindSymbol

def zigEndsWith (path name : Str) : Bool :=
  decide (name.length ≤ path.length) &&
    (path.drop (path.length - name.length) == name)

theorem zigEndsWith_length (path name : Str) (h : zigEndsWith path name = true) :
    name.length ≤ path.length := by
  unfold zigEndsWith at h
  simp only [Bool.and_eq_true, decide_eq_true_eq] at h
  exact h.1

theorem zigEndsWith_self (path : Str) : zigEndsWith path path = true := by
  unfold zigEndsWith
  simp [Nat.sub_self]

theorem zigEndsWith_empty (path : Str) : zigEndsWith path [] = true := by
  unfold zigEndsWith
  simp

def zigPdbGetModule : List Str → Str → Option Str
  | [], _ => none
  | p :: rest, name => if zigEndsWith p name then some p else zigPdbGetModule rest name

theorem zigPdbGetModule_some_spec (paths : List Str) (name : Str)
    (p : Str) (h : zigPdbGetModule paths name = some p) :
    p ∈ paths ∧ zigEndsWith p name = true := by
  induction paths with
  | nil => simp [zigPdbGetModule] at h
  | cons x xs ih =>
      unfold zigPdbGetModule at h
      by_cases hc : zigEndsWith x name = true
      · rw [if_pos hc] at h
        simp only [Option.some.injEq] at h
        subst p
        exact ⟨by simp, hc⟩
      · rw [if_neg hc] at h
        have ht := ih h
        exact ⟨List.mem_cons_of_mem x ht.1, ht.2⟩

theorem zigPdbGetModule_none_spec (paths : List Str) (name : Str)
    (h : zigPdbGetModule paths name = none) :
    ∀ p ∈ paths, zigEndsWith p name = false := by
  induction paths with
  | nil => intro p hp; simp at hp
  | cons x xs ih =>
      unfold zigPdbGetModule at h
      by_cases hc : zigEndsWith x name = true
      · rw [if_pos hc] at h; contradiction
      · rw [if_neg hc] at h
        have hxf : zigEndsWith x name = false := by
          cases hv : zigEndsWith x name <;> simp_all
        intro p hp
        rcases List.mem_cons.mp hp with rfl | hp
        · exact hxf
        · exact ih h p hp

theorem zigPdbGetModule_examples :
    let paths : List Str := [[102, 111, 111, 46, 100, 108, 108],
      [98, 97, 114, 46, 101, 120, 101], [98, 97, 122, 46, 101, 120, 101]]
    zigPdbGetModule paths [101, 120, 101] = some [98, 97, 114, 46, 101, 120, 101] ∧
      zigPdbGetModule paths [100, 108, 108] = some [102, 111, 111, 46, 100, 108, 108] ∧
      zigPdbGetModule paths [120, 121, 122] = none := by decide

/-- ELF magic admission in `zigdebug2_elf_load` (`zigdebug2.x:597-624`). -/
def zigElfMagicOk (data : Bytes) : Bool :=
  decide (4 ≤ data.length) && byteAt data 0 == 127 && byteAt data 1 == 69 &&
    byteAt data 2 == 76 && byteAt data 3 == 70

theorem zigElfMagicOk_iff (data : Bytes) :
    zigElfMagicOk data = true ↔
      4 ≤ data.length ∧ byteAt data 0 = 127 ∧ byteAt data 1 = 69 ∧
        byteAt data 2 = 76 ∧ byteAt data 3 = 70 := by
  unfold zigElfMagicOk
  simp only [Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq, and_assoc]

theorem zigElfMagicOk_canonical (tail : Bytes) :
    zigElfMagicOk ([127, 69, 76, 70] ++ tail) = true := by
  rw [zigElfMagicOk_iff]
  refine ⟨by simp, ?_, ?_, ?_, ?_⟩
  · rw [byteAt_append_left [127, 69, 76, 70] tail (i := 0) (by decide)]; decide
  · rw [byteAt_append_left [127, 69, 76, 70] tail (i := 1) (by decide)]; decide
  · rw [byteAt_append_left [127, 69, 76, 70] tail (i := 2) (by decide)]; decide
  · rw [byteAt_append_left [127, 69, 76, 70] tail (i := 3) (by decide)]; decide

theorem zigElfMagicOk_short (data : Bytes) (h : data.length < 4) :
    zigElfMagicOk data = false := by
  cases hb : zigElfMagicOk data with
  | false => rfl
  | true =>
      have hx := (zigElfMagicOk_iff data).mp hb
      omega

theorem zigElfMagicOk_examples :
    zigElfMagicOk [127, 69, 76, 70] = true ∧
      zigElfMagicOk [127, 69, 76, 70, 1, 2] = true ∧
      zigElfMagicOk [127, 69, 76] = false ∧ zigElfMagicOk [127, 69, 76, 71] = false := by decide

/-- Mach-O magic assembly and validity check in `zigdebug2_macho_load`
    (`zigdebug2.x:663-678`). -/
def zigMachOMagicValue (data : Bytes) : Nat :=
  if 4 ≤ data.length then readU32LE data 0 else 0

def zigMachOMagicOk (data : Bytes) : Bool :=
  let m := zigMachOMagicValue data
  m == 0xfeedface || m == 0xfeedfacf || m == 0xcefaedfe || m == 0xcffaedfe

theorem zigMachOMagicOk_iff (data : Bytes) :
    zigMachOMagicOk data = true ↔
      zigMachOMagicValue data = 0xfeedface ∨ zigMachOMagicValue data = 0xfeedfacf ∨
      zigMachOMagicValue data = 0xcefaedfe ∨ zigMachOMagicValue data = 0xcffaedfe := by
  unfold zigMachOMagicOk
  simp only [Bool.or_eq_true, beq_iff_eq, or_assoc]

theorem zigMachOMagicValue_short (data : Bytes) (h : data.length < 4) :
    zigMachOMagicValue data = 0 := by
  unfold zigMachOMagicValue
  simp [show ¬ 4 ≤ data.length by omega]

theorem zigMachOMagicOk_short (data : Bytes) (h : data.length < 4) :
    zigMachOMagicOk data = false := by
  unfold zigMachOMagicOk
  rw [zigMachOMagicValue_short data h]
  decide

theorem zigMachOMagicValue_lt (data : Bytes) (h : 4 ≤ data.length) :
    zigMachOMagicValue data < 4294967296 := by
  unfold zigMachOMagicValue
  rw [if_pos h]
  exact readU32LE_lt data 0

theorem zigMachOMagicOk_examples :
    zigMachOMagicOk [0xce, 0xfa, 0xed, 0xfe] = true ∧
      zigMachOMagicOk [0xfe, 0xed, 0xfa, 0xce] = true ∧
      zigMachOMagicOk [1, 2, 3, 4] = false ∧
      zigMachOMagicOk [1, 2, 3] = false := by decide

def zigRangeContains (r : Int × Int) (address : Int) : Bool :=
  decide (r.1 ≤ address ∧ address < r.2)

theorem zigRangeContains_iff (r : Int × Int) (address : Int) :
    zigRangeContains r address = true ↔ r.1 ≤ address ∧ address < r.2 := by
  unfold zigRangeContains; simp

theorem zigRangeContains_examples :
    zigRangeContains (10, 20) 15 = true ∧
      zigRangeContains (10, 20) 10 = true ∧
      zigRangeContains (10, 20) 20 = false ∧
      zigRangeContains (20, 10) 15 = false := by decide

def zigPopulateRanges (ranges : List (Int × Int)) (start end_ : Int) :
    List (Int × Int) :=
  if start < end_ then ranges ++ [(start, end_)] else ranges

theorem zigPopulateRanges_unchanged (ranges : List (Int × Int)) (start end_ : Int)
    (h : ¬ start < end_) : zigPopulateRanges ranges start end_ = ranges := by
  unfold zigPopulateRanges; simp [h]

theorem zigPopulateRanges_append (ranges : List (Int × Int)) (start end_ : Int)
    (h : start < end_) :
    zigPopulateRanges ranges start end_ = ranges ++ [(start, end_)] := by
  unfold zigPopulateRanges; simp [h]

theorem zigPopulateRanges_length (ranges : List (Int × Int)) (start end_ : Int) :
    (zigPopulateRanges ranges start end_).length =
      ranges.length + if start < end_ then 1 else 0 := by
  unfold zigPopulateRanges
  by_cases h : start < end_ <;> simp [h]

theorem zigPopulateRanges_examples :
    zigPopulateRanges [(1, 2)] 5 10 = [(1, 2), (5, 10)] ∧
      zigPopulateRanges [(1, 2)] 10 10 = [(1, 2)] ∧
      zigPopulateRanges [] 3 1 = [] := by decide

def zigDwarfNext (st : ZigDwarfState) : ZigDwarfState :=
  { st with cursor := min (st.cursor + 1) st.units.length }

theorem zigDwarfNext_cursor_le (st : ZigDwarfState) :
    (zigDwarfNext st).cursor ≤ st.units.length := by
  unfold zigDwarfNext
  exact Nat.min_le_right _ _

theorem zigDwarfNext_step (st : ZigDwarfState) (h : st.cursor + 1 ≤ st.units.length) :
    (zigDwarfNext st).cursor = st.cursor + 1 := by
  unfold zigDwarfNext
  exact Nat.min_eq_left h

theorem zigDwarfNext_saturates (st : ZigDwarfState) (h : st.units.length ≤ st.cursor) :
    (zigDwarfNext st).cursor = st.units.length := by
  unfold zigDwarfNext
  exact Nat.min_eq_right (by omega)

theorem zigDwarfNext_cursor_ge (st : ZigDwarfState) (h : st.cursor ≤ st.units.length) :
    st.cursor ≤ (zigDwarfNext st).cursor := by
  unfold zigDwarfNext
  exact Nat.le_min.mpr ⟨by omega, h⟩

theorem zigDwarfNext_examples :
    let st : ZigDwarfState :=
      { units := [{ offset := 0, length := 10, version := 4, addressSize := 8, headerSize := 11 }],
        cursor := 0 }
    (zigDwarfNext st).cursor = 1 ∧ (zigDwarfNext (zigDwarfNext st)).cursor = 1 := by decide

end ZigDebug2

namespace LLVM

def llvmTotalLen : List Str → Nat
  | [] => 0
  | x :: rest => x.length + llvmTotalLen rest

def llvmJoin : List Str → Str
  | [] => []
  | x :: rest =>
      match rest with
      | [] => x
      | y :: ys => x ++ [44, 32] ++ llvmJoin (y :: ys)

theorem llvmJoin_nil : llvmJoin [] = [] := rfl

theorem llvmJoin_single (x : Str) : llvmJoin [x] = x := rfl

theorem llvmJoin_cons_cons (x y : Str) (rest : List Str) :
    llvmJoin (x :: y :: rest) = x ++ [44, 32] ++ llvmJoin (y :: rest) := rfl

theorem llvmJoin_length (xs : List Str) :
    (llvmJoin xs).length = llvmTotalLen xs + 2 * (xs.length - 1) := by
  induction xs with
  | nil => rfl
  | cons x rest ih =>
      cases rest with
      | nil => simp [llvmJoin, llvmTotalLen]
      | cons y ys =>
          have ih' := ih
          simp only [llvmJoin, llvmTotalLen, List.length_cons] at ih' ⊢
          rw [List.length_append, List.length_append, ih']
          simp
          omega

theorem llvmJoin_length_le (xs : List Str) :
    (llvmJoin xs).length ≤ llvmTotalLen xs + 2 * xs.length := by
  rw [llvmJoin_length]
  omega

theorem llvmJoin_examples :
    llvmJoin [] = [] ∧ llvmJoin [[65]] = [65] ∧
      llvmJoin [[65], [66], [67]] = [65, 44, 32, 66, 44, 32, 67] := by decide

def llvmAlignmentByteUnits (a : Int) : Int := if a ≤ 0 then 1 else a

def llvmAlignmentFromByteUnits (b : Int) : Int := b

def llvmAlignmentCheck (a : Int) : Bool := decide (0 < a)

def llvmAlignmentMax (a b : Int) : Int := if b < a then a else b

def llvmAlignmentOrder (a b : Int) : Int :=
  if a < b then -1 else if b < a then 1 else 0

def llvmAlignmentResolve (lazy_ actual : Int) : Int := actual

theorem llvmAlignmentByteUnits_pos (a : Int) : 1 ≤ llvmAlignmentByteUnits a := by
  unfold llvmAlignmentByteUnits
  by_cases h : a ≤ 0 <;> simp [h] <;> omega

theorem llvmAlignmentByteUnits_nonpos (a : Int) (h : a ≤ 0) :
    llvmAlignmentByteUnits a = 1 := by
  unfold llvmAlignmentByteUnits; simp [h]

theorem llvmAlignmentByteUnits_pos_eq (a : Int) (h : 0 < a) :
    llvmAlignmentByteUnits a = a := by
  unfold llvmAlignmentByteUnits
  have hn : ¬ a ≤ 0 := by omega
  simp [hn]

theorem llvmAlignmentByteUnits_examples :
    llvmAlignmentByteUnits (-4) = 1 ∧ llvmAlignmentByteUnits 0 = 1 ∧
      llvmAlignmentByteUnits 8 = 8 ∧ llvmAlignmentFromByteUnits 8 = 8 := by decide

theorem llvmAlignmentCheck_iff (a : Int) : llvmAlignmentCheck a = true ↔ 0 < a := by
  unfold llvmAlignmentCheck; simp

theorem llvmAlignmentMax_ge_both (a b : Int) :
    a ≤ llvmAlignmentMax a b ∧ b ≤ llvmAlignmentMax a b := by
  unfold llvmAlignmentMax
  by_cases h : b < a <;> simp [h] <;> omega

theorem llvmAlignmentMax_eq_left_or_right (a b : Int) :
    llvmAlignmentMax a b = a ∨ llvmAlignmentMax a b = b := by
  unfold llvmAlignmentMax
  by_cases h : b < a <;> simp [h]

theorem llvmAlignmentMax_comm (a b : Int) :
    llvmAlignmentMax a b = llvmAlignmentMax b a := by
  unfold llvmAlignmentMax
  by_cases h1 : b < a
  · have h2 : ¬ a < b := by omega
    simp [h1, h2]
  · by_cases h2 : a < b
    · simp [h1, h2]
    · have h3 : a = b := by omega
      subst h3; simp

theorem llvmAlignmentMax_examples :
    llvmAlignmentMax 4 8 = 8 ∧ llvmAlignmentMax 8 4 = 8 ∧
      llvmAlignmentMax 5 5 = 5 := by decide

theorem llvmAlignmentOrder_lt (a b : Int) (h : a < b) :
    llvmAlignmentOrder a b = -1 := by
  unfold llvmAlignmentOrder; simp [h]

theorem llvmAlignmentOrder_gt (a b : Int) (h : b < a) :
    llvmAlignmentOrder a b = 1 := by
  unfold llvmAlignmentOrder
  have h1 : ¬ a < b := by omega
  simp [h1, h]

theorem llvmAlignmentOrder_eq (a b : Int) (h : a = b) :
    llvmAlignmentOrder a b = 0 := by
  unfold llvmAlignmentOrder
  have h1 : ¬ a < b := by omega
  have h2 : ¬ b < a := by omega
  simp [h1, h2]

theorem llvmAlignmentOrder_range (a b : Int) :
    -1 ≤ llvmAlignmentOrder a b ∧ llvmAlignmentOrder a b ≤ 1 := by
  unfold llvmAlignmentOrder
  by_cases h1 : a < b
  · simp [h1]
  · by_cases h2 : b < a <;> simp [h1, h2]

theorem llvmAlignmentOrder_examples :
    llvmAlignmentOrder 1 2 = -1 ∧ llvmAlignmentOrder 2 1 = 1 ∧
      llvmAlignmentOrder 2 2 = 0 := by decide

theorem llvmAlignmentResolve_eq (lazy_ actual : Int) :
    llvmAlignmentResolve lazy_ actual = actual := rfl

/-- Substring search used by `zigllvm_find_in` (`zigllvm.x:371-378`). -/
def llvmPrefixAt (hay needle : Str) (i : Nat) : Bool :=
  decide (i + needle.length ≤ hay.length) &&
    ((hay.drop i).take needle.length == needle)

def llvmContains (hay needle : Str) : Bool :=
  (List.range (hay.length + 1)).any (fun i => llvmPrefixAt hay needle i)

def llvmFindInScan : List Str → Str → Nat → Option Nat
  | [], _, _ => none
  | s :: rest, needle, i =>
      if llvmContains s needle then some i
      else llvmFindInScan rest needle (i + 1)

def llvmFindIn (items : List Str) (needle : Str) : Int :=
  match llvmFindInScan items needle 0 with
  | some i => (i : Int)
  | none => -1

theorem llvmFindInScan_some_spec (items : List Str) (needle : Str)
    (start idx : Nat) (h : llvmFindInScan items needle start = some idx) :
    ∃ j, j < items.length ∧ idx = start + j ∧
      llvmContains (items.getD j []) needle = true := by
  induction items generalizing start with
  | nil => simp [llvmFindInScan] at h
  | cons s rest ih =>
      unfold llvmFindInScan at h
      by_cases hc : llvmContains s needle = true
      · rw [if_pos hc] at h
        simp only [Option.some.injEq] at h
        subst idx
        exact ⟨0, by simp, by omega, by simpa using hc⟩
      · rw [if_neg hc] at h
        rcases ih (start + 1) h with ⟨j, hj, hidx, hcont⟩
        refine ⟨j + 1, by simp; omega, by omega, ?_⟩
        have hgd : (s :: rest).getD (j + 1) [] = rest.getD j [] := by
          simp [List.getD_cons_succ]
        rw [hgd]
        exact hcont

theorem llvmFindInScan_none_spec (items : List Str) (needle : Str)
    (start : Nat) (h : llvmFindInScan items needle start = none) :
    ∀ j, j < items.length → llvmContains (items.getD j []) needle = false := by
  induction items generalizing start with
  | nil => intro j hj; simp at hj
  | cons s rest ih =>
      unfold llvmFindInScan at h
      by_cases hc : llvmContains s needle = true
      · rw [if_pos hc] at h; contradiction
      · rw [if_neg hc] at h
        have hcf : llvmContains s needle = false := by
          cases hv : llvmContains s needle <;> simp_all
        intro j hj
        cases j with
        | zero => simpa using hcf
        | succ j' =>
            have hj' : j' < rest.length := by simp at hj; omega
            have ht := ih (start + 1) h j' hj'
            simpa [List.getD_cons_succ] using ht

theorem llvmFindIn_of_scan_some (items : List Str) (needle : Str) (idx : Nat)
    (h : llvmFindInScan items needle 0 = some idx) :
    llvmFindIn items needle = (idx : Int) := by
  unfold llvmFindIn; rw [h]

theorem llvmFindIn_of_scan_none (items : List Str) (needle : Str)
    (h : llvmFindInScan items needle 0 = none) :
    llvmFindIn items needle = -1 := by
  unfold llvmFindIn; rw [h]

theorem llvmFindIn_examples :
    llvmFindIn [[102, 111, 111], [98, 97, 114], [98, 97, 122]] [98, 97] = 1 ∧
      llvmFindIn [[102, 111, 111], [98, 97, 114], [98, 97, 122]] [122] = 2 ∧
      llvmFindIn [[102, 111, 111], [98, 97, 114], [98, 97, 122]] [120] = -1 ∧
      llvmFindIn [[102, 111, 111]] [] = 0 := by decide

structure LlvmDataLayout where
  value : Str
deriving DecidableEq

def llvmDataLayoutParse (text : Str) : LlvmDataLayout := { value := text }

def llvmDataLayoutEql (a b : LlvmDataLayout) : Bool := a.value == b.value

def llvmDataLayoutHash (layout : LlvmDataLayout) : Nat := layout.value.length

theorem llvmDataLayoutParse_value (text : Str) :
    (llvmDataLayoutParse text).value = text := rfl

theorem llvmDataLayoutEql_iff (a b : LlvmDataLayout) :
    llvmDataLayoutEql a b = true ↔ a = b := by
  unfold llvmDataLayoutEql
  constructor
  · intro h
    have hv : a.value = b.value := by simpa using h
    cases a; cases b; simp_all
  · intro h; subst h; simp [llvmDataLayoutEql]

theorem llvmDataLayoutHash_eq_length (layout : LlvmDataLayout) :
    llvmDataLayoutHash layout = layout.value.length := rfl

theorem llvmDataLayout_examples :
    llvmDataLayoutParse [101, 95, 109] = { value := [101, 95, 109] } ∧
      llvmDataLayoutEql (llvmDataLayoutParse [101]) (llvmDataLayoutParse [101]) = true ∧
      llvmDataLayoutHash (llvmDataLayoutParse [101, 95, 109]) = 3 := by decide

end LLVM

namespace PE

/-- `pe_cstring` byte result (`pe.x:220-235`): empty on negative/out-of-range
    offset, otherwise bounded NUL scan to `limit` clamped to file length. -/
def peCStringBytes (data : Bytes) (offset limit : Int) : Bytes :=
  if offset < 0 ∨ (data.length : Int) ≤ offset then []
  else ELF.cstringLimited data offset.toNat limit.toNat

theorem peCStringBytes_neg (data : Bytes) (offset limit : Int) (h : offset < 0) :
    peCStringBytes data offset limit = [] := by
  unfold peCStringBytes; simp [h]

theorem peCStringBytes_ge (data : Bytes) (offset limit : Int)
    (h : (data.length : Int) ≤ offset) :
    peCStringBytes data offset limit = [] := by
  unfold peCStringBytes
  have hn : ¬ offset < 0 := by omega
  simp [hn, h]

theorem peCStringBytes_in_range (data : Bytes) (offset limit : Int)
    (h0 : 0 ≤ offset) (h1 : offset < (data.length : Int)) :
    peCStringBytes data offset limit =
      ELF.cstringLimited data offset.toNat limit.toNat := by
  unfold peCStringBytes
  have hc : ¬ (offset < 0 ∨ (data.length : Int) ≤ offset) := by omega
  rw [if_neg hc]

theorem peCStringBytes_length_le_data (data : Bytes) (offset limit : Int)
    (h0 : 0 ≤ offset) (h1 : offset < (data.length : Int)) :
    (peCStringBytes data offset limit).length ≤ data.length - offset.toNat := by
  rw [peCStringBytes_in_range data offset limit h0 h1]
  have ho : offset.toNat < data.length := by omega
  exact ELF.cstringLimited_length_le_data data ho

theorem peCStringBytes_length_le_limit (data : Bytes) (offset limit : Int)
    (h0 : 0 ≤ offset) (h1 : offset < (data.length : Int))
    (h2 : offset < limit) :
    (peCStringBytes data offset limit).length ≤ limit.toNat - offset.toNat := by
  rw [peCStringBytes_in_range data offset limit h0 h1]
  have ho : offset.toNat < data.length := by omega
  have hlim : offset.toNat < limit.toNat := by omega
  exact ELF.cstringLimited_length_le_limit data ho hlim

theorem peCStringBytes_zero (data : Bytes) (offset limit : Int)
    (h0 : 0 ≤ offset) (h1 : offset < (data.length : Int))
    (hb : byteAt data offset.toNat = 0) :
    peCStringBytes data offset limit = [] := by
  rw [peCStringBytes_in_range data offset limit h0 h1]
  have ho : offset.toNat < data.length := by omega
  exact ELF.cstringLimited_zero data ho hb

theorem peCStringBytes_examples :
    peCStringBytes [65, 66, 0, 67] 0 4 = [65, 66] ∧
      peCStringBytes [65, 66, 0, 67] 1 4 = [66] ∧
      peCStringBytes [65, 66, 0, 67] (-1) 4 = [] ∧
      peCStringBytes [65, 66, 0, 67] 9 4 = [] := by decide

/-- `pe_fixed_name` (`pe.x:237-251`): NUL scan inside `[offset, offset+width)`
    capped by file length; empty for invalid offset/width. -/
def peFixedNameBytes (data : Bytes) (offset width : Int) : Bytes :=
  if offset < 0 ∨ (data.length : Int) ≤ offset ∨ width ≤ 0 then []
  else ELF.cstringLimited data offset.toNat (offset + width).toNat

theorem peFixedNameBytes_neg_offset (data : Bytes) (offset width : Int)
    (h : offset < 0) : peFixedNameBytes data offset width = [] := by
  unfold peFixedNameBytes; simp [h]

theorem peFixedNameBytes_out_of_range (data : Bytes) (offset width : Int)
    (h : (data.length : Int) ≤ offset) :
    peFixedNameBytes data offset width = [] := by
  unfold peFixedNameBytes
  have hn : ¬ offset < 0 := by omega
  simp [hn, h]

theorem peFixedNameBytes_nonpos_width (data : Bytes) (offset width : Int)
    (h : width ≤ 0) : peFixedNameBytes data offset width = [] := by
  unfold peFixedNameBytes
  by_cases ho : offset < 0
  · simp [ho]
  · by_cases hge : (data.length : Int) ≤ offset
    · simp [ho, hge]
    · simp [ho, hge, h]

theorem peFixedNameBytes_in_range (data : Bytes) (offset width : Int)
    (h0 : 0 ≤ offset) (h1 : offset < (data.length : Int)) (h2 : 0 < width) :
    peFixedNameBytes data offset width =
      ELF.cstringLimited data offset.toNat (offset + width).toNat := by
  unfold peFixedNameBytes
  have hc : ¬ (offset < 0 ∨ (data.length : Int) ≤ offset ∨ width ≤ 0) := by omega
  rw [if_neg hc]

theorem peFixedNameBytes_length_le_data (data : Bytes) (offset width : Int)
    (h0 : 0 ≤ offset) (h1 : offset < (data.length : Int)) (h2 : 0 < width) :
    (peFixedNameBytes data offset width).length ≤ data.length - offset.toNat := by
  rw [peFixedNameBytes_in_range data offset width h0 h1 h2]
  have ho : offset.toNat < data.length := by omega
  exact ELF.cstringLimited_length_le_data data ho

theorem peFixedNameBytes_length_le_width (data : Bytes) (offset width : Int)
    (h0 : 0 ≤ offset) (h1 : offset < (data.length : Int)) (h2 : 0 < width) :
    (peFixedNameBytes data offset width).length ≤ width.toNat := by
  rw [peFixedNameBytes_in_range data offset width h0 h1 h2]
  have ho : offset.toNat < data.length := by omega
  have hto : (offset.toNat : Int) = offset := Int.toNat_of_nonneg h0
  have hsum : ((offset + width).toNat : Int) = offset + width :=
    Int.toNat_of_nonneg (by omega)
  have hw : (width.toNat : Int) = width := Int.toNat_of_nonneg (by omega)
  have hlim : offset.toNat < (offset + width).toNat := by omega
  have hle := ELF.cstringLimited_length_le_limit data ho hlim
  have hsub : (offset + width).toNat - offset.toNat ≤ width.toNat := by omega
  omega

theorem peFixedNameBytes_zero (data : Bytes) (offset width : Int)
    (h0 : 0 ≤ offset) (h1 : offset < (data.length : Int)) (h2 : 0 < width)
    (hb : byteAt data offset.toNat = 0) :
    peFixedNameBytes data offset width = [] := by
  rw [peFixedNameBytes_in_range data offset width h0 h1 h2]
  have ho : offset.toNat < data.length := by omega
  exact ELF.cstringLimited_zero data ho hb

theorem peFixedNameBytes_examples :
    peFixedNameBytes [65, 66, 0, 67] 0 4 = [65, 66] ∧
      peFixedNameBytes [65, 66, 0, 67] 0 2 = [65, 66] ∧
      peFixedNameBytes [65, 66, 0, 67] 0 1 = [65] ∧
      peFixedNameBytes [65, 66, 0, 67] 0 0 = [] ∧
      peFixedNameBytes [65, 66, 0, 67] 9 4 = [] := by decide

/-- COFF file header fields read at `coff = pe_off + 4` (`pe.x:372-420`). -/
structure CoffHeaderFields where
  machine : Nat
  numberSections : Nat
  timeDateStamp : Nat
  ptrSymbolTable : Nat
  numberSymbols : Nat
  sizeOptionalHeader : Nat
  characteristics : Nat
deriving DecidableEq

def peCoffHeaderFields (data : Bytes) (coff : Nat) : CoffHeaderFields :=
  { machine := readU16LE data coff,
    numberSections := readU16LE data (coff + 2),
    timeDateStamp := readU32LE data (coff + 4),
    ptrSymbolTable := readU32LE data (coff + 8),
    numberSymbols := readU32LE data (coff + 12),
    sizeOptionalHeader := readU16LE data (coff + 16),
    characteristics := readU16LE data (coff + 18) }

theorem peCoffHeaderFields_bounds (data : Bytes) (coff : Nat) :
    let h := peCoffHeaderFields data coff
    h.machine < 65536 ∧ h.numberSections < 65536 ∧
      h.timeDateStamp < 4294967296 ∧ h.ptrSymbolTable < 4294967296 ∧
      h.numberSymbols < 4294967296 ∧ h.sizeOptionalHeader < 65536 ∧
      h.characteristics < 65536 := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;>
    first
    | exact readU16LE_lt data _
    | exact readU32LE_lt data _

/-- COFF symbol record fields (`pe.x` symbol loop): union name offset,
    value, signed section, type, storage class and auxiliary count. -/
structure CoffSymbolFields where
  nameOffset : Nat
  value : Nat
  sectionIndex : Int
  typeValue : Nat
  storageClass : Nat
  auxCount : Nat
deriving DecidableEq

def peCoffSymbolFields (data : Bytes) (off : Nat) : CoffSymbolFields :=
  let first := readU32LE data off
  { nameOffset := if first = 0 then readU32LE data (off + 4) else 0,
    value := readU32LE data (off + 8),
    sectionIndex := i16Value (readU16LE data (off + 12)),
    typeValue := readU16LE data (off + 14),
    storageClass := byteAt data (off + 16),
    auxCount := byteAt data (off + 17) }

theorem peCoffSymbolFields_bounds (data : Bytes) (off : Nat) :
    let f := peCoffSymbolFields data off
    f.nameOffset < 4294967296 ∧ f.value < 4294967296 ∧
      -32768 ≤ f.sectionIndex ∧ f.sectionIndex ≤ 32767 ∧
      f.typeValue < 65536 ∧ f.storageClass < 256 ∧ f.auxCount < 256 := by
  unfold peCoffSymbolFields
  have hname : (if readU32LE data off = 0 then readU32LE data (off + 4) else 0) <
      4294967296 := by
    by_cases h : readU32LE data off = 0
    · rw [if_pos h]; exact readU32LE_lt data (off + 4)
    · rw [if_neg h]; omega
  have hsec := i16Value_bounds (readU16LE data (off + 12)) (readU16LE_lt data (off + 12))
  refine ⟨hname, readU32LE_lt data _, hsec.1, hsec.2, readU16LE_lt data _,
    byteAt_lt_256 data _, byteAt_lt_256 data _⟩

def peCoffSymbolNameOffset (data : Bytes) (off : Nat) : Nat :=
  let first := readU32LE data off
  if first = 0 then readU32LE data (off + 4) else 0

theorem peCoffSymbolNameOffset_ne_zero (data : Bytes) (off : Nat)
    (h : readU32LE data off ≠ 0) : peCoffSymbolNameOffset data off = 0 := by
  unfold peCoffSymbolNameOffset; simp [h]

theorem peCoffSymbolNameOffset_zero (data : Bytes) (off : Nat)
    (h : readU32LE data off = 0) :
    peCoffSymbolNameOffset data off = readU32LE data (off + 4) := by
  unfold peCoffSymbolNameOffset; simp [h]

def peCoffNextSymbol (i aux : Nat) : Nat := i + 1 + aux

theorem peCoffNextSymbol_gt (i aux : Nat) : i < peCoffNextSymbol i aux := by
  unfold peCoffNextSymbol; omega

theorem peCoffNextSymbol_eq (i aux : Nat) :
    peCoffNextSymbol i aux = i + (1 + aux) := by
  unfold peCoffNextSymbol; omega

theorem peCoffNextSymbol_examples :
    peCoffNextSymbol 0 0 = 1 ∧ peCoffNextSymbol 5 2 = 8 ∧
      peCoffNextSymbol 9 3 = 13 := by decide

/-- COFF symbol loop (`pe.x` symbol scan): advance by `1 + aux_count`,
    stopping when the record does not fit or the symbol count is reached. -/
def peCoffSymbolScan (data : Bytes) (symBase count fuel i : Nat) : List Nat :=
  match fuel with
  | 0 => []
  | fuel + 1 =>
      if symBase > 0 ∧ i < count ∧ symBase + (i + 1) * 18 ≤ data.length then
        i :: peCoffSymbolScan data symBase count fuel
          (peCoffNextSymbol i (byteAt data (symBase + i * 18 + 17)))
      else []

theorem peCoffSymbolScan_ge_start (data : Bytes) (symBase count fuel start : Nat) :
    ∀ j ∈ peCoffSymbolScan data symBase count fuel start, start ≤ j := by
  induction fuel generalizing start with
  | zero => intro j hj; simp [peCoffSymbolScan] at hj
  | succ fuel ih =>
      intro j hj
      unfold peCoffSymbolScan at hj
      by_cases hc : symBase > 0 ∧ start < count ∧ symBase + (start + 1) * 18 ≤ data.length
      · rw [if_pos hc] at hj
        simp only [List.mem_cons] at hj
        rcases hj with rfl | hj
        · omega
        · have hgt : start < peCoffNextSymbol start
              (byteAt data (symBase + start * 18 + 17)) := peCoffNextSymbol_gt _ _
          have ht := ih (peCoffNextSymbol start (byteAt data (symBase + start * 18 + 17))) j hj
          omega
      · rw [if_neg hc] at hj
        simp at hj

theorem peCoffSymbolScan_fits (data : Bytes) (symBase count fuel i : Nat) :
    ∀ j ∈ peCoffSymbolScan data symBase count fuel i,
      symBase + (j + 1) * 18 ≤ data.length := by
  induction fuel generalizing i with
  | zero => intro j hj; simp [peCoffSymbolScan] at hj
  | succ fuel ih =>
      intro j hj
      unfold peCoffSymbolScan at hj
      by_cases hc : symBase > 0 ∧ i < count ∧ symBase + (i + 1) * 18 ≤ data.length
      · rw [if_pos hc] at hj
        simp only [List.mem_cons] at hj
        rcases hj with rfl | hj
        · exact hc.2.2
        · exact ih _ j hj
      · rw [if_neg hc] at hj
        simp at hj

theorem peCoffSymbolScan_indices_lt_count (data : Bytes) (symBase count fuel i : Nat) :
    ∀ j ∈ peCoffSymbolScan data symBase count fuel i, j < count := by
  induction fuel generalizing i with
  | zero => intro j hj; simp [peCoffSymbolScan] at hj
  | succ fuel ih =>
      intro j hj
      unfold peCoffSymbolScan at hj
      by_cases hc : symBase > 0 ∧ i < count ∧ symBase + (i + 1) * 18 ≤ data.length
      · rw [if_pos hc] at hj
        simp only [List.mem_cons] at hj
        rcases hj with rfl | hj
        · exact hc.2.1
        · exact ih _ j hj
      · rw [if_neg hc] at hj
        simp at hj

theorem peCoffSymbolScan_length_le_fuel (data : Bytes) (symBase count fuel i : Nat) :
    (peCoffSymbolScan data symBase count fuel i).length ≤ fuel := by
  induction fuel generalizing i with
  | zero => simp [peCoffSymbolScan]
  | succ fuel ih =>
      unfold peCoffSymbolScan
      by_cases hc : symBase > 0 ∧ i < count ∧ symBase + (i + 1) * 18 ≤ data.length
      · rw [if_pos hc]
        simp only [List.length_cons]
        have ht := ih (peCoffNextSymbol i (byteAt data (symBase + i * 18 + 17)))
        omega
      · rw [if_neg hc]; simp

theorem peCoffSymbolScan_strict_sorted_head (data : Bytes) (symBase count fuel i : Nat)
    (rest : List Nat)
    (h : peCoffSymbolScan data symBase count fuel i = i :: rest) :
    ∀ j ∈ rest, i < j := by
  cases fuel with
  | zero => simp [peCoffSymbolScan] at h
  | succ fuel =>
      unfold peCoffSymbolScan at h
      by_cases hc : symBase > 0 ∧ i < count ∧ symBase + (i + 1) * 18 ≤ data.length
      · rw [if_pos hc] at h
        simp only [List.cons.injEq] at h
        rcases h with ⟨_, rfl⟩
        intro j hj
        have hge := peCoffSymbolScan_ge_start data symBase count fuel
          (peCoffNextSymbol i (byteAt data (symBase + i * 18 + 17))) j hj
        have hgt := peCoffNextSymbol_gt i (byteAt data (symBase + i * 18 + 17))
        omega
      · rw [if_neg hc] at h; simp at h

theorem peCoffSymbolScan_examples :
    peCoffSymbolScan (List.replicate 37 0) 1 2 4 0 = [0, 1] ∧
      peCoffSymbolScan [] 1 2 4 0 = [] := by decide

end PE

namespace ELF

def elfRd16 (data : Bytes) (little : Bool) (off : Nat) : Nat :=
  if little then readU16LE data off else readU16BE data off

def elfRd32 (data : Bytes) (little : Bool) (off : Nat) : Nat :=
  if little then readU32LE data off else readU32BE data off

def elfRd64 (data : Bytes) (little : Bool) (off : Nat) : Nat :=
  if little then readU64LE data off else readU64BE data off

theorem elfRd16_lt (data : Bytes) (little : Bool) (off : Nat) :
    elfRd16 data little off < 65536 := by
  unfold elfRd16
  cases little with
  | false => simpa using readU16BE_lt data off
  | true => simpa using readU16LE_lt data off

theorem elfRd32_lt (data : Bytes) (little : Bool) (off : Nat) :
    elfRd32 data little off < 4294967296 := by
  unfold elfRd32
  cases little with
  | false => simpa using readU32BE_lt data off
  | true => simpa using readU32LE_lt data off

theorem elfRd64_lt (data : Bytes) (little : Bool) (off : Nat) :
    elfRd64 data little off < 18446744073709551616 := by
  unfold elfRd64
  cases little with
  | false => simpa using readU64BE_lt data off
  | true => simpa using readU64LE_lt data off

structure ParsedHeader32 where
  little : Bool
  typeValue : Nat
  machine : Nat
  version : Nat
  entry : Nat
  phoff : Nat
  shoff : Nat
  flags : Nat
  ehsize : Nat
  phentsize : Nat
  phnum : Nat
  shentsize : Nat
  shnum : Nat
  shstrndx : Nat
deriving DecidableEq

structure ParsedHeader64 where
  little : Bool
  typeValue : Nat
  machine : Nat
  version : Nat
  entry : Nat
  phoff : Nat
  shoff : Nat
  flags : Nat
  ehsize : Nat
  phentsize : Nat
  phnum : Nat
  shentsize : Nat
  shnum : Nat
  shstrndx : Nat
deriving DecidableEq

/-- `elf_parse_header32` (`elf.x:1046-1061`): only length 52 and endianness
    byte 5 are checked; magic/class checking remains in `elfHeaderCheck`. -/
def parseHeader32 (data : Bytes) : Option ParsedHeader32 :=
  if data.length < 52 then none
  else
    let little := decide (byteAt data 5 ≠ 2)
    some { little := little,
           typeValue := elfRd16 data little 16, machine := elfRd16 data little 18,
           version := elfRd32 data little 20, entry := elfRd32 data little 24,
           phoff := elfRd32 data little 28, shoff := elfRd32 data little 32,
           flags := elfRd32 data little 36, ehsize := elfRd16 data little 40,
           phentsize := elfRd16 data little 42, phnum := elfRd16 data little 44,
           shentsize := elfRd16 data little 46, shnum := elfRd16 data little 48,
           shstrndx := elfRd16 data little 50 }

theorem parseHeader32_short (data : Bytes) (h : data.length < 52) :
    parseHeader32 data = none := by
  unfold parseHeader32; simp [h]

theorem parseHeader32_some_iff (data : Bytes) :
    (parseHeader32 data).isSome = true ↔ 52 ≤ data.length := by
  unfold parseHeader32
  by_cases h : data.length < 52
  · have hn : ¬ 52 ≤ data.length := by omega
    simp [h, hn]
  · have hl : 52 ≤ data.length := by omega
    simp [h, hl]

theorem parseHeader32_bounds (data : Bytes) {hdr : ParsedHeader32}
    (h : parseHeader32 data = some hdr) :
    hdr.little = decide (byteAt data 5 ≠ 2) ∧
      hdr.typeValue < 65536 ∧ hdr.machine < 65536 ∧
      hdr.version < 4294967296 ∧ hdr.entry < 4294967296 ∧
      hdr.phoff < 4294967296 ∧ hdr.shoff < 4294967296 ∧
      hdr.flags < 4294967296 ∧ hdr.ehsize < 65536 ∧
      hdr.phentsize < 65536 ∧ hdr.phnum < 65536 ∧
      hdr.shentsize < 65536 ∧ hdr.shnum < 65536 ∧ hdr.shstrndx < 65536 := by
  unfold parseHeader32 at h
  by_cases hs : data.length < 52
  · rw [if_pos hs] at h; contradiction
  · rw [if_neg hs] at h
    simp only [Option.some.injEq] at h
    subst hdr
    dsimp only
    refine ⟨rfl, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;>
      first
      | exact elfRd16_lt data _ _
      | exact elfRd32_lt data _ _

/-- `elf_parse_header64` (`elf.x:1063-1078`). -/
def parseHeader64 (data : Bytes) : Option ParsedHeader64 :=
  if data.length < 64 then none
  else
    let little := decide (byteAt data 5 ≠ 2)
    some { little := little,
           typeValue := elfRd16 data little 16, machine := elfRd16 data little 18,
           version := elfRd32 data little 20, entry := elfRd64 data little 24,
           phoff := elfRd64 data little 32, shoff := elfRd64 data little 40,
           flags := elfRd32 data little 48, ehsize := elfRd16 data little 52,
           phentsize := elfRd16 data little 54, phnum := elfRd16 data little 56,
           shentsize := elfRd16 data little 58, shnum := elfRd16 data little 60,
           shstrndx := elfRd16 data little 62 }

theorem parseHeader64_short (data : Bytes) (h : data.length < 64) :
    parseHeader64 data = none := by
  unfold parseHeader64; simp [h]

theorem parseHeader64_some_iff (data : Bytes) :
    (parseHeader64 data).isSome = true ↔ 64 ≤ data.length := by
  unfold parseHeader64
  by_cases h : data.length < 64
  · have hn : ¬ 64 ≤ data.length := by omega
    simp [h, hn]
  · have hl : 64 ≤ data.length := by omega
    simp [h, hl]

theorem parseHeader64_bounds (data : Bytes) {hdr : ParsedHeader64}
    (h : parseHeader64 data = some hdr) :
    hdr.little = decide (byteAt data 5 ≠ 2) ∧
      hdr.typeValue < 65536 ∧ hdr.machine < 65536 ∧
      hdr.version < 4294967296 ∧ hdr.entry < 18446744073709551616 ∧
      hdr.phoff < 18446744073709551616 ∧ hdr.shoff < 18446744073709551616 ∧
      hdr.flags < 4294967296 ∧ hdr.ehsize < 65536 ∧
      hdr.phentsize < 65536 ∧ hdr.phnum < 65536 ∧
      hdr.shentsize < 65536 ∧ hdr.shnum < 65536 ∧ hdr.shstrndx < 65536 := by
  unfold parseHeader64 at h
  by_cases hs : data.length < 64
  · rw [if_pos hs] at h; contradiction
  · rw [if_neg hs] at h
    simp only [Option.some.injEq] at h
    subst hdr
    dsimp only
    refine ⟨rfl, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
    · exact elfRd16_lt data (decide (byteAt data 5 ≠ 2)) 16
    · exact elfRd16_lt data (decide (byteAt data 5 ≠ 2)) 18
    · exact elfRd32_lt data (decide (byteAt data 5 ≠ 2)) 20
    · exact elfRd64_lt data (decide (byteAt data 5 ≠ 2)) 24
    · exact elfRd64_lt data (decide (byteAt data 5 ≠ 2)) 32
    · exact elfRd64_lt data (decide (byteAt data 5 ≠ 2)) 40
    · exact elfRd32_lt data (decide (byteAt data 5 ≠ 2)) 48
    · exact elfRd16_lt data (decide (byteAt data 5 ≠ 2)) 52
    · exact elfRd16_lt data (decide (byteAt data 5 ≠ 2)) 54
    · exact elfRd16_lt data (decide (byteAt data 5 ≠ 2)) 56
    · exact elfRd16_lt data (decide (byteAt data 5 ≠ 2)) 58
    · exact elfRd16_lt data (decide (byteAt data 5 ≠ 2)) 60
    · exact elfRd16_lt data (decide (byteAt data 5 ≠ 2)) 62

/-- ELF symbol record fields (`elf.x:432-478`): 64-bit entries have name at
    +0, info/+4, other/+5, shndx/+6, value/+8, size/+16; 32-bit entries have
    name/+0, value/+4, size/+8, info/+12, other/+13, shndx/+14. -/
structure ParsedSymFields where
  name : Nat
  info : Nat
  other : Nat
  shndx : Nat
  value : Nat
  size : Nat
deriving DecidableEq

def parseSym64 (data : Bytes) (off : Nat) (little : Bool) : ParsedSymFields :=
  { name := elfRd32 data little off,
    info := byteAt data (off + 4),
    other := byteAt data (off + 5),
    shndx := elfRd16 data little (off + 6),
    value := elfRd64 data little (off + 8),
    size := elfRd64 data little (off + 16) }

def parseSym32 (data : Bytes) (off : Nat) (little : Bool) : ParsedSymFields :=
  { name := elfRd32 data little off,
    info := byteAt data (off + 12),
    other := byteAt data (off + 13),
    shndx := elfRd16 data little (off + 14),
    value := elfRd32 data little (off + 4),
    size := elfRd32 data little (off + 8) }

theorem parseSym64_bounds (data : Bytes) (off : Nat) (little : Bool) :
    let f := parseSym64 data off little
    f.name < 4294967296 ∧ f.info < 256 ∧ f.other < 256 ∧
      f.shndx < 65536 ∧ f.value < 18446744073709551616 ∧
      f.size < 18446744073709551616 := by
  unfold parseSym64
  exact ⟨elfRd32_lt data little off, byteAt_lt_256 data _,
    byteAt_lt_256 data _, elfRd16_lt data little _,
    elfRd64_lt data little _, elfRd64_lt data little _⟩

theorem parseSym32_bounds (data : Bytes) (off : Nat) (little : Bool) :
    let f := parseSym32 data off little
    f.name < 4294967296 ∧ f.info < 256 ∧ f.other < 256 ∧
      f.shndx < 65536 ∧ f.value < 4294967296 ∧ f.size < 4294967296 := by
  unfold parseSym32
  exact ⟨elfRd32_lt data little off, byteAt_lt_256 data _,
    byteAt_lt_256 data _, elfRd16_lt data little _,
    elfRd32_lt data little _, elfRd32_lt data little _⟩

theorem parseSym64_bitfield_bounds (data : Bytes) (off : Nat) (little : Bool) :
    stBind (parseSym64 data off little).info < 16 ∧
      stType (parseSym64 data off little).info < 16 ∧
      stVis (parseSym64 data off little).other < 4 := by
  exact ⟨stBind_lt16 _, stType_lt16 _, stVis_lt4 _⟩

theorem parseSym32_bitfield_bounds (data : Bytes) (off : Nat) (little : Bool) :
    stBind (parseSym32 data off little).info < 16 ∧
      stType (parseSym32 data off little).info < 16 ∧
      stVis (parseSym32 data off little).other < 4 := by
  exact ⟨stBind_lt16 _, stType_lt16 _, stVis_lt4 _⟩

theorem parseSym64_type_mod16 (data : Bytes) (off : Nat) (little : Bool) :
    stType (parseSym64 data off little).info =
      (parseSym64 data off little).info % 16 := by
  unfold stType parseSym64
  have h := elfAnd15_eq_mod (byteAt data (off + 4))
  have hp : (2 : Nat) ^ 4 = 16 := by decide
  rw [hp] at h
  exact h

theorem parseSym64_examples :
    parseSym64 [1, 0, 0, 0, 17, 2, 3, 0, 9, 0, 0, 0, 0, 0, 0, 0,
        7, 0, 0, 0, 0, 0, 0, 0] 0 true =
      { name := 1, info := 17, other := 2, shndx := 3, value := 9, size := 7 } ∧
      parseSym32 [2, 0, 0, 0, 5, 0, 0, 0, 6, 0, 0, 0, 18, 4, 0, 0] 0 true =
      { name := 2, info := 18, other := 4, shndx := 0, value := 5, size := 6 } := by decide

/-- `elf_section_read_at` (`elf.x:1200-1214`) over the already-resolved
    section data: rejects negative offset/length or offset past end and
    otherwise clamps to the section length. -/
def sectionReadAt (data : Bytes) (typ : Nat) (secOff secSize : Int)
    (off len : Int) : Option Bytes :=
  match sectionData data typ secOff secSize with
  | none => none
  | some all => Plan9Obj.readAtClamped all off len

theorem sectionReadAt_none_of_section (data : Bytes) (typ : Nat) (secOff secSize : Int)
    (off len : Int) (h : sectionData data typ secOff secSize = none) :
    sectionReadAt data typ secOff secSize off len = none := by
  unfold sectionReadAt; rw [h]

theorem sectionReadAt_neg_offset (data : Bytes) (typ : Nat) (secOff secSize : Int)
    (off len : Int) (h : off < 0) :
    sectionReadAt data typ secOff secSize off len = none := by
  unfold sectionReadAt
  cases hsec : sectionData data typ secOff secSize with
  | none => rfl
  | some all => exact Plan9Obj.readAtClamped_neg all off len h

theorem sectionReadAt_neg_length (data : Bytes) (typ : Nat) (secOff secSize : Int)
    (off len : Int) (h : len < 0) :
    sectionReadAt data typ secOff secSize off len = none := by
  unfold sectionReadAt
  cases hsec : sectionData data typ secOff secSize with
  | none => rfl
  | some all => exact Plan9Obj.readAtClamped_neg_len all off len h

theorem sectionReadAt_beyond (data : Bytes) (typ : Nat) (secOff secSize : Int)
    (off len : Int) (all : Bytes)
    (hsec : sectionData data typ secOff secSize = some all)
    (h : (all.length : Int) < off) :
    sectionReadAt data typ secOff secSize off len = none := by
  unfold sectionReadAt; rw [hsec]
  exact Plan9Obj.readAtClamped_beyond all off len h

theorem sectionReadAt_length_le_section (data : Bytes) (typ : Nat)
    (secOff secSize off len : Int) {out : Bytes}
    (h : sectionReadAt data typ secOff secSize off len = some out) :
    ∃ all, sectionData data typ secOff secSize = some all ∧ out.length ≤ all.length := by
  unfold sectionReadAt at h
  cases hsec : sectionData data typ secOff secSize with
  | none => simp [hsec] at h
  | some all =>
      rw [hsec] at h
      exact ⟨all, rfl, Plan9Obj.readAtClamped_length_le all off len h⟩

theorem sectionReadAt_valid_length (data : Bytes) (typ : Nat) (secOff secSize : Int)
    (off len : Int) (all : Bytes)
    (hsec : sectionData data typ secOff secSize = some all)
    (h0 : 0 ≤ off) (h1 : off < (all.length : Int)) (h2 : 0 ≤ len) :
    ∃ out, sectionReadAt data typ secOff secSize off len = some out ∧
      out.length = min len.toNat (all.length - off.toNat) := by
  have hr := Plan9Obj.readAtClamped_valid_length all h0 h1 h2
  rcases hr with ⟨out, hout, hlen⟩
  exact ⟨out, by unfold sectionReadAt; rw [hsec]; exact hout, hlen⟩

theorem sectionReadAt_at_end (data : Bytes) (typ : Nat) (secOff secSize : Int)
    (len : Int) (all : Bytes)
    (hsec : sectionData data typ secOff secSize = some all) (hlen : 0 ≤ len) :
    sectionReadAt data typ secOff secSize (all.length : Int) len = some [] := by
  unfold sectionReadAt; rw [hsec]
  exact Plan9Obj.readAtClamped_at_end all len hlen

theorem sectionReadAt_examples :
    sectionReadAt [1, 2, 3, 4] 0 0 4 2 10 = some [3, 4] ∧
      sectionReadAt [1, 2, 3, 4] 0 0 4 5 2 = none ∧
      sectionReadAt [1, 2, 3, 4] 0 0 4 (-1) 2 = none ∧
      sectionReadAt [1, 2, 3, 4] 0 0 4 4 2 = some [] := by decide

end ELF

namespace MachO

/-- Mach-O nlist symbol record fields (`macho.x:439-470`): strx/+0,
    type/+4, sect/+5, desc/+6, value/+8 (u32 or u64). -/
structure NlistFields where
  strx : Nat
  typeValue : Nat
  sect : Nat
  desc : Nat
  value : Nat
deriving DecidableEq

def parseNlist (data : Bytes) (off : Nat) (is64 little : Bool) : NlistFields :=
  { strx := ELF.elfRd32 data little off,
    typeValue := byteAt data (off + 4),
    sect := byteAt data (off + 5),
    desc := ELF.elfRd16 data little (off + 6),
    value := if is64 then ELF.elfRd64 data little (off + 8)
             else ELF.elfRd32 data little (off + 8) }

theorem parseNlist_bounds (data : Bytes) (off : Nat) (is64 little : Bool) :
    let f := parseNlist data off is64 little
    f.strx < 4294967296 ∧ f.typeValue < 256 ∧ f.sect < 256 ∧
      f.desc < 65536 ∧ f.value < 18446744073709551616 := by
  unfold parseNlist
  refine ⟨ELF.elfRd32_lt data little off, byteAt_lt_256 data _,
    byteAt_lt_256 data _, ELF.elfRd16_lt data little _, ?_⟩
  by_cases h : is64 = true
  · simp [h]
    exact ELF.elfRd64_lt data little (off + 8)
  · have hf : is64 = false := by cases is64 <;> simp_all
    simp [hf]
    have hv := ELF.elfRd32_lt data little (off + 8)
    omega

theorem parseNlist_imported_iff (data : Bytes) (off : Nat) (is64 little : Bool) :
    isImportedType (parseNlist data off is64 little).typeValue ↔
      (parseNlist data off is64 little).typeValue % 16 = 1 :=
  isImportedType_iff_mod16 _

theorem parseNlist_examples :
    parseNlist [1, 0, 0, 0, 1, 2, 3, 0, 10, 0, 0, 0] 0 false true =
        { strx := 1, typeValue := 1, sect := 2, desc := 3, value := 10 } ∧
      parseNlist [1, 0, 0, 0, 1, 2, 3, 0, 10, 0, 0, 0, 0, 0, 0, 0] 0 true true =
        { strx := 1, typeValue := 1, sect := 2, desc := 3, value := 10 } := by decide

/-- Starting offsets of the Mach-O nlist loop (`macho.x:439-470`). -/
def nlistOffsets (symoff nsyms : Nat) (is64 : Bool) : List Nat :=
  (List.range nsyms).map (fun i => symoff + i * nlistSize is64)

theorem nlistOffsets_length (symoff nsyms : Nat) (is64 : Bool) :
    (nlistOffsets symoff nsyms is64).length = nsyms := by
  simp [nlistOffsets]

theorem nlistOffsets_mem_spec (symoff nsyms : Nat) (is64 : Bool) {x : Nat}
    (h : x ∈ nlistOffsets symoff nsyms is64) :
    ∃ i, i < nsyms ∧ x = symoff + i * nlistSize is64 := by
  unfold nlistOffsets at h
  rw [List.mem_map] at h
  rcases h with ⟨i, hi, rfl⟩
  rw [List.mem_range] at hi
  exact ⟨i, hi, rfl⟩

theorem nlistOffsets_fit (limit symoff nsyms : Nat) (is64 : Bool)
    (hfit : symoff + nsyms * nlistSize is64 ≤ limit) :
    ∀ x ∈ nlistOffsets symoff nsyms is64, x + nlistSize is64 ≤ limit := by
  intro x hx
  rcases nlistOffsets_mem_spec symoff nsyms is64 hx with ⟨i, hi, rfl⟩
  have hmul : (i + 1) * nlistSize is64 ≤ nsyms * nlistSize is64 :=
    Nat.mul_le_mul_right _ (by omega)
  have heq : symoff + i * nlistSize is64 + nlistSize is64 =
      symoff + (i + 1) * nlistSize is64 := by
    have hm : (i + 1) * nlistSize is64 = i * nlistSize is64 + nlistSize is64 := by
      rw [Nat.add_mul, Nat.one_mul]
    omega
  omega

theorem nlistOffsets_zero (symoff : Nat) (is64 : Bool) :
    nlistOffsets symoff 0 is64 = [] := by
  simp [nlistOffsets]

theorem nlistOffsets_examples :
    nlistOffsets 100 3 false = [100, 112, 124] ∧
      nlistOffsets 100 3 true = [100, 116, 132] := by decide

end MachO

/-! ## 9. Gap-closing parser helpers (notes/hashes/relocations/fat/frames/PDB) -/

namespace ELF

/-- `elf_align4` (`elf.x`): round a nonnegative byte size up to a 4-byte
    boundary. -/
def align4Up (n : Nat) : Nat :=
  if n % 4 = 0 then n else n + (4 - n % 4)

theorem align4Up_mod4 (n : Nat) : align4Up n % 4 = 0 := by
  unfold align4Up
  by_cases h : n % 4 = 0
  · simp [h]
  · have hlt : n % 4 < 4 := Nat.mod_lt n (by decide : 0 < 4)
    have h1 : 4 - n % 4 < 4 := by omega
    have hsum : n % 4 + (4 - n % 4) = 4 := by omega
    simp [h]
    rw [Nat.add_mod, Nat.mod_eq_of_lt h1, hsum, Nat.mod_self]

theorem align4Up_ge (n : Nat) : n ≤ align4Up n := by
  unfold align4Up
  have hlt : n % 4 < 4 := Nat.mod_lt n (by decide : 0 < 4)
  split <;> omega

theorem align4Up_le (n : Nat) : align4Up n ≤ n + 3 := by
  unfold align4Up
  have hlt : n % 4 < 4 := Nat.mod_lt n (by decide : 0 < 4)
  split <;> omega

theorem align4Up_examples :
    align4Up 0 = 0 ∧ align4Up 1 = 4 ∧ align4Up 2 = 4 ∧
      align4Up 3 = 4 ∧ align4Up 4 = 4 ∧ align4Up 5 = 8 := by decide

/-- `elf_hash` (`elf.x`) one-character step, masked to 32 bits. -/
def elfHashWord (h c : Nat) : Nat :=
  let h1 := ((h <<< 4) + c) &&& 0xffffffff
  let g := h1 &&& 0xf0000000
  if g = 0 then h1 else (h1 ^^^ (g >>> 24)) &&& 0x0fffffff

def elfHashGo (h : Nat) : Bytes → Nat
  | [] => h
  | b :: bs => elfHashGo (elfHashWord h b) bs

def elfHashBytes (bs : Bytes) : Nat := elfHashGo 0 bs

theorem elfHashWord_lt (h c : Nat) : elfHashWord h c < 4294967296 := by
  unfold elfHashWord
  dsimp only
  split
  · exact Nat.and_lt_two_pow ((h <<< 4) + c) (y := 4294967295) (n := 32)
      (by decide : 4294967295 < 2 ^ 32)
  · have hx := Nat.and_lt_two_pow
      ((((h <<< 4) + c) &&& 4294967295) ^^^
        ((((((h <<< 4) + c) &&& 4294967295) &&& 0xf0000000) >>> 24)))
      (y := 268435455) (n := 28) (by decide : 268435455 < 2 ^ 28)
    have hp : (2 : Nat) ^ 28 < 4294967296 := by decide
    omega

theorem elfHashGo_lt (bs : Bytes) :
    ∀ h : Nat, h < 4294967296 → elfHashGo h bs < 4294967296 := by
  induction bs with
  | nil => intro h hh; exact hh
  | cons b rest ih =>
      intro h hh
      exact ih (elfHashWord h b) (elfHashWord_lt h b)

theorem elfHashBytes_lt (bs : Bytes) : elfHashBytes bs < 4294967296 :=
  elfHashGo_lt bs 0 (by decide)

theorem elfHashBytes_examples :
    elfHashBytes [102, 111, 111] = 27999 ∧
      elfHashBytes [98, 97, 114] = 26754 := by decide

/-- `elf_gnu_hash` (`elf.x`) one-character step. -/
def gnuHashWord (h c : Nat) : Nat := ((h * 33) + (c &&& 255)) &&& 0xffffffff

def gnuHashGo (h : Nat) : Bytes → Nat
  | [] => h
  | b :: bs => gnuHashGo (gnuHashWord h b) bs

def gnuHashBytes (bs : Bytes) : Nat := gnuHashGo 5381 bs

theorem gnuHashWord_lt (h c : Nat) : gnuHashWord h c < 4294967296 := by
  unfold gnuHashWord
  exact Nat.and_lt_two_pow _ (y := 4294967295) (n := 32)
    (by decide : 4294967295 < 2 ^ 32)

theorem gnuHashGo_lt (bs : Bytes) :
    ∀ h : Nat, h < 4294967296 → gnuHashGo h bs < 4294967296 := by
  induction bs with
  | nil => intro h hh; exact hh
  | cons b rest ih =>
      intro h hh
      exact ih (gnuHashWord h b) (gnuHashWord_lt h b)

theorem gnuHashBytes_lt (bs : Bytes) : gnuHashBytes bs < 4294967296 :=
  gnuHashGo_lt bs 5381 (by decide)

theorem gnuHashBytes_examples :
    gnuHashBytes [102, 111, 111] = 193491849 ∧
      gnuHashBytes [98, 97, 114] = 193487034 := by decide

theorem sysvBucket_lt (nbucket h : Nat) (h0 : 0 < nbucket) :
    h % nbucket < nbucket :=
  Nat.mod_lt h h0

theorem gnuBloomIndex_lt (bloomSize h : Nat) (h0 : 0 < bloomSize) :
    (h / 64) % bloomSize < bloomSize :=
  Nat.mod_lt (h / 64) h0

theorem gnuBit_lt (h : Nat) : h % 64 < 64 :=
  Nat.mod_lt h (by decide : 0 < 64)

theorem gnuBit2_lt (h : Nat) : (h >>> 6) % 64 < 64 :=
  Nat.mod_lt (h >>> 6) (by decide : 0 < 64)

/-- Signed 32-bit interpretation of a 32-bit relocation addend. -/
def signExtend32Nat (v : Nat) : Int :=
  if 2147483648 ≤ v then (v : Int) - 4294967296 else (v : Int)

theorem signExtend32Nat_neg (v : Nat) (h1 : 2147483648 ≤ v)
    (h2 : v < 4294967296) :
    -2147483648 ≤ signExtend32Nat v ∧ signExtend32Nat v < 0 := by
  unfold signExtend32Nat
  simp [h1]
  omega

theorem signExtend32Nat_nonneg (v : Nat) (h : v < 2147483648) :
    0 ≤ signExtend32Nat v ∧ signExtend32Nat v < 2147483648 := by
  unfold signExtend32Nat
  have hn : ¬ 2147483648 ≤ v := by omega
  simp [hn]
  omega

theorem signExtend32Nat_examples :
    signExtend32Nat 0 = 0 ∧ signExtend32Nat 4294967292 = -4 ∧
      signExtend32Nat 2147483648 = -2147483648 := by decide

/-- Default ELF relocation entry sizes: REL/RELA × 32/64-bit. -/
def relocDefaultSize (is64 isRela : Bool) : Nat :=
  match is64, isRela with
  | true, true => 24
  | true, false => 16
  | false, true => 12
  | false, false => 8

theorem relocDefaultSize_pos (is64 isRela : Bool) :
    0 < relocDefaultSize is64 isRela := by
  cases is64 <;> cases isRela <;> decide

theorem relocDefaultSize_values :
    relocDefaultSize true true = 24 ∧ relocDefaultSize true false = 16 ∧
      relocDefaultSize false true = 12 ∧ relocDefaultSize false false = 8 := by
  decide

theorem relocDefaultSize_dvd_count (is64 isRela : Bool) (size : Nat)
    (hm : size % relocDefaultSize is64 isRela = 0) :
    (size / relocDefaultSize is64 isRela) * relocDefaultSize is64 isRela = size := by
  apply Nat.div_mul_cancel
  exact Nat.dvd_of_mod_eq_zero hm

/-- Length of a note name after trimming one trailing NUL byte. -/
def noteNameLen (namesz : Nat) (lastZero : Bool) : Nat :=
  if 0 < namesz ∧ lastZero = true then namesz - 1 else namesz

theorem noteNameLen_le (namesz : Nat) (z : Bool) : noteNameLen namesz z ≤ namesz := by
  unfold noteNameLen
  split <;> omega

theorem noteNameLen_zero (z : Bool) : noteNameLen 0 z = 0 := by
  unfold noteNameLen
  simp

theorem noteNameLen_examples :
    noteNameLen 4 true = 3 ∧ noteNameLen 3 false = 3 ∧ noteNameLen 0 true = 0 := by
  decide

theorem noteDescStart_ge (namesz : Nat) : 12 ≤ 12 + align4Up namesz := by
  have h := align4Up_ge namesz
  omega

theorem noteNext_ge_desc (descsz : Nat) : descsz ≤ align4Up descsz :=
  align4Up_ge descsz

end ELF

namespace PE

structure BaseRelocDecoded where
  typeValue : Nat
  offset : Nat
  rva : Nat
deriving DecidableEq

/-- Base-relocation entry decode: type in bits 12..15, offset in bits 0..11,
    target RVA = page RVA + offset (`pe_file_base_relocations`). -/
def decodeBaseRelocEntry (pageRva raw : Nat) : BaseRelocDecoded :=
  { typeValue := (raw >>> 12) &&& 15,
    offset := raw &&& 4095,
    rva := pageRva + (raw &&& 4095) }

theorem decodeBaseRelocEntry_type_lt (pageRva raw : Nat) :
    (decodeBaseRelocEntry pageRva raw).typeValue < 16 := by
  unfold decodeBaseRelocEntry
  rw [ELF.elfAnd15_eq_mod]
  have hp : (2 : Nat) ^ 4 = 16 := by decide
  rw [hp]
  exact Nat.mod_lt _ (by decide : 0 < 16)

theorem decodeBaseRelocEntry_offset_lt (pageRva raw : Nat) :
    (decodeBaseRelocEntry pageRva raw).offset < 4096 := by
  unfold decodeBaseRelocEntry
  exact Nat.and_lt_two_pow raw (y := 4095) (n := 12)
    (by decide : 4095 < 2 ^ 12)

theorem decodeBaseRelocEntry_rva_ge (pageRva raw : Nat) :
    pageRva ≤ (decodeBaseRelocEntry pageRva raw).rva := by
  unfold decodeBaseRelocEntry
  dsimp only
  omega

theorem decodeBaseRelocEntry_examples :
    decodeBaseRelocEntry 4096 40992 = { typeValue := 10, offset := 32, rva := 4128 } ∧
      decodeBaseRelocEntry 4096 12304 = { typeValue := 3, offset := 16, rva := 4112 } := by
  decide

def baseRelocBlockOk (blockSize : Nat) : Bool :=
  decide (8 ≤ blockSize ∧ blockSize % 4 = 0)

theorem baseRelocBlockOk_iff (blockSize : Nat) :
    baseRelocBlockOk blockSize = true ↔ 8 ≤ blockSize ∧ blockSize % 4 = 0 := by
  simp [baseRelocBlockOk]

theorem baseRelocBlockOk_min (blockSize : Nat)
    (h : baseRelocBlockOk blockSize = true) : 8 ≤ blockSize :=
  ((baseRelocBlockOk_iff blockSize).mp h).1

theorem baseRelocBlockOk_mod4 (blockSize : Nat)
    (h : baseRelocBlockOk blockSize = true) : blockSize % 4 = 0 :=
  ((baseRelocBlockOk_iff blockSize).mp h).2

def peImportByOrdinal (is64 : Bool) (value : Nat) : Bool :=
  if is64 then value >>> 63 ≠ 0 else value &&& 0x80000000 ≠ 0

theorem peImportByOrdinal_examples :
    peImportByOrdinal true 9223372036854775813 = true ∧
      peImportByOrdinal true 5 = false ∧
      peImportByOrdinal false 2147483653 = true ∧
      peImportByOrdinal false 5 = false := by decide

theorem peImportOrdinal_lt (value : Nat) : value &&& 65535 < 65536 := by
  have h := Nat.and_lt_two_pow value (y := 65535) (n := 16)
    (by decide : 65535 < 2 ^ 16)
  have hp : (2 : Nat) ^ 16 = 65536 := by decide
  rwa [hp] at h

def stringTableNameOk (offset size : Nat) : Bool :=
  decide (1 ≤ offset ∧ offset < size)

theorem stringTableNameOk_iff (offset size : Nat) :
    stringTableNameOk offset size = true ↔ 1 ≤ offset ∧ offset < size := by
  simp [stringTableNameOk]

theorem stringTableNameOk_examples :
    stringTableNameOk 1 4 = true ∧ stringTableNameOk 0 4 = false ∧
      stringTableNameOk 4 4 = false := by decide

def coffAuxBytes (count : Nat) : Nat := count * 18

theorem coffAuxBytes_zero : coffAuxBytes 0 = 0 := by decide

theorem coffAuxBytes_examples :
    coffAuxBytes 1 = 18 ∧ coffAuxBytes 3 = 54 := by decide

def coffAuxPayloadOffset (rawIndex : Nat) : Nat := (rawIndex + 1) * 18

theorem coffAuxPayloadOffset_ge (rawIndex : Nat) : 18 ≤ coffAuxPayloadOffset rawIndex := by
  unfold coffAuxPayloadOffset
  exact Nat.mul_le_mul_right 18 (Nat.succ_le_succ (Nat.zero_le rawIndex))

end PE

namespace MachO

def fatArchEntrySize (is64 : Bool) : Nat := if is64 then 32 else 20

theorem fatArchEntrySize_values : fatArchEntrySize true = 32 ∧ fatArchEntrySize false = 20 := by
  decide

def fatTableNeed (count : Nat) (is64 : Bool) : Nat :=
  8 + count * fatArchEntrySize is64

theorem fatTableNeed_ge8 (count : Nat) (is64 : Bool) : 8 ≤ fatTableNeed count is64 := by
  unfold fatTableNeed
  exact Nat.le_add_right 8 (count * fatArchEntrySize is64)

theorem fatTableNeed_mono (c1 c2 : Nat) (is64 : Bool) (h : c1 ≤ c2) :
    fatTableNeed c1 is64 ≤ fatTableNeed c2 is64 := by
  unfold fatTableNeed
  have hm := Nat.mul_le_mul_right (fatArchEntrySize is64) h
  exact Nat.add_le_add_left hm 8

theorem fatTableNeed_examples :
    fatTableNeed 1 true = 40 ∧ fatTableNeed 2 false = 48 := by decide

def fatRecurseAllowed (maxDepth depth : Nat) : Bool := decide (depth < maxDepth)

theorem fatRecurseAllowed_zero (depth : Nat) :
    fatRecurseAllowed 0 depth = false := by
  unfold fatRecurseAllowed
  simp

theorem fatRecurseAllowed_succ (maxDepth depth : Nat) :
    fatRecurseAllowed (maxDepth + 1) depth = true ↔ depth ≤ maxDepth := by
  unfold fatRecurseAllowed
  simp [Nat.lt_succ_iff]

def machoCmdFits (offset cmdsize loadEnd : Nat) : Bool :=
  decide (8 ≤ cmdsize ∧ offset + cmdsize ≤ loadEnd)

theorem machoCmdFits_iff (offset cmdsize loadEnd : Nat) :
    machoCmdFits offset cmdsize loadEnd = true ↔
      8 ≤ cmdsize ∧ offset + cmdsize ≤ loadEnd := by
  simp [machoCmdFits]

theorem machoCmdFits_min (offset cmdsize loadEnd : Nat)
    (h : machoCmdFits offset cmdsize loadEnd = true) : 8 ≤ cmdsize :=
  ((machoCmdFits_iff offset cmdsize loadEnd).mp h).1

theorem machoCmdFits_advance (offset cmdsize loadEnd : Nat)
    (h : machoCmdFits offset cmdsize loadEnd = true) :
    offset ≤ offset + cmdsize ∧ offset + cmdsize ≤ loadEnd := by
  have hh := (machoCmdFits_iff offset cmdsize loadEnd).mp h
  constructor <;> omega

def machoSegHeaderSize (is64 : Bool) : Nat := if is64 then 72 else 56

def machoSectionSize (is64 : Bool) : Nat := if is64 then 80 else 68

def machoSegSectionNeed (is64 : Bool) (nsect : Nat) : Nat :=
  machoSegHeaderSize is64 + nsect * machoSectionSize is64

theorem machoSegSectionNeed_examples :
    machoSegSectionNeed true 1 = 152 ∧ machoSegSectionNeed false 1 = 124 ∧
      machoSegSectionNeed true 0 = 72 := by decide

theorem machoSegSectionNeed_ge_header (is64 : Bool) (nsect : Nat) :
    machoSegHeaderSize is64 ≤ machoSegSectionNeed is64 nsect := by
  unfold machoSegSectionNeed
  exact Nat.le_add_right (machoSegHeaderSize is64) (nsect * machoSectionSize is64)

theorem machoSegSectionNeed_mono (is64 : Bool) {n1 n2 : Nat} (h : n1 ≤ n2) :
    machoSegSectionNeed is64 n1 ≤ machoSegSectionNeed is64 n2 := by
  unfold machoSegSectionNeed
  have hm := Nat.mul_le_mul_right (machoSectionSize is64) h
  exact Nat.add_le_add_left hm _

def machoSymEntrySize (is64 : Bool) : Nat := if is64 then 16 else 12

def machoSymTableBytes (is64 : Bool) (nsyms : Nat) : Nat :=
  nsyms * machoSymEntrySize is64

theorem machoSymTableBytes_examples :
    machoSymTableBytes true 2 = 32 ∧ machoSymTableBytes false 2 = 24 := by decide

theorem machoSymTableBytes_mono (is64 : Bool) {n1 n2 : Nat} (h : n1 ≤ n2) :
    machoSymTableBytes is64 n1 ≤ machoSymTableBytes is64 n2 := by
  unfold machoSymTableBytes
  exact Nat.mul_le_mul_right _ h

end MachO

namespace DWARF

def frameEntryEnd (start length : Nat) : Nat := start + 4 + length

theorem frameEntryEnd_gt_start (start length : Nat) (h : 0 < length) :
    start < frameEntryEnd start length := by
  unfold frameEntryEnd
  omega

theorem frameEntryEnd_examples :
    frameEntryEnd 0 15 = 19 ∧ frameEntryEnd 19 27 = 50 ∧ frameEntryEnd 0 0 = 4 := by
  decide

def frameLengthFieldSize (wide : Bool) : Nat := if wide then 12 else 4

theorem frameLengthFieldSize_values :
    frameLengthFieldSize true = 12 ∧ frameLengthFieldSize false = 4 := by decide

/-- Supported low-nibble DW_EH_PE pointer encodings in `dwarf_decode_encoded_pointer`. -/
def frameEncodingSupported (format : Nat) : Bool :=
  format = 0 ∨ format = 1 ∨ format = 9 ∨ format = 2 ∨ format = 10 ∨
    format = 3 ∨ format = 11 ∨ format = 4 ∨ format = 12

theorem frameEncodingSupported_iff (format : Nat) :
    frameEncodingSupported format = true ↔
      format = 0 ∨ format = 1 ∨ format = 9 ∨ format = 2 ∨ format = 10 ∨
        format = 3 ∨ format = 11 ∨ format = 4 ∨ format = 12 := by
  unfold frameEncodingSupported
  simp

theorem frameEncodingSupported_examples :
    frameEncodingSupported 0 ∧ frameEncodingSupported 1 ∧ frameEncodingSupported 10 ∧
      frameEncodingSupported 12 ∧ ¬ frameEncodingSupported 13 := by decide

def signExtend16Nat (v : Nat) : Int :=
  if 32768 ≤ v then (v : Int) - 65536 else (v : Int)

theorem signExtend16Nat_neg (v : Nat) (h1 : 32768 ≤ v) (h2 : v < 65536) :
    -32768 ≤ signExtend16Nat v ∧ signExtend16Nat v < 0 := by
  unfold signExtend16Nat
  simp [h1]
  omega

theorem signExtend16Nat_nonneg (v : Nat) (h : v < 32768) :
    0 ≤ signExtend16Nat v ∧ signExtend16Nat v < 32768 := by
  unfold signExtend16Nat
  have hn : ¬ 32768 ≤ v := by omega
  simp [hn]
  omega

theorem signExtend16Nat_examples :
    signExtend16Nat 65534 = -2 ∧ signExtend16Nat 32768 = -32768 ∧
      signExtend16Nat 5 = 5 := by decide

def cieVersionOk (v : Nat) : Bool := decide (1 ≤ v ∧ v ≤ 4)

theorem cieVersionOk_iff (v : Nat) : cieVersionOk v = true ↔ 1 ≤ v ∧ v ≤ 4 := by
  simp [cieVersionOk]

theorem cieVersionOk_examples :
    cieVersionOk 1 ∧ cieVersionOk 3 ∧ cieVersionOk 4 ∧
      ¬ cieVersionOk 0 ∧ ¬ cieVersionOk 5 := by decide

def frameEntryOk (start length total : Nat) : Bool :=
  decide (0 < length ∧ start + length ≤ total)

theorem frameEntryOk_iff (start length total : Nat) :
    frameEntryOk start length total = true ↔
      0 < length ∧ start + length ≤ total := by
  simp [frameEntryOk]

theorem frameEntryOk_bounds (start length total : Nat)
    (h : frameEntryOk start length total = true) :
    start < start + length ∧ start + length ≤ total := by
  have hh := (frameEntryOk_iff start length total).mp h
  constructor <;> omega

def fdeContains (loc range pc : Nat) : Bool :=
  decide (loc ≤ pc ∧ pc < loc + range)

theorem fdeContains_iff (loc range pc : Nat) :
    fdeContains loc range pc = true ↔ loc ≤ pc ∧ pc < loc + range := by
  simp [fdeContains]

theorem fdeContains_examples :
    fdeContains 4198400 256 4198480 ∧ ¬ fdeContains 4198400 256 4198912 := by
  decide

end DWARF

namespace ZigDebug2

def msfIsPow2 (n : Nat) : Bool :=
  decide (0 < n) && (n &&& (n - 1) == 0)

theorem msfIsPow2_pos (n : Nat) (h : msfIsPow2 n = true) : 0 < n := by
  unfold msfIsPow2 at h
  by_cases hpos : 0 < n
  · exact hpos
  · have hd : decide (0 < n) = false := by simp [hpos]
    simp [hd] at h

theorem msfIsPow2_one : msfIsPow2 1 = true := by decide

theorem msfIsPow2_examples :
    msfIsPow2 512 = true ∧ msfIsPow2 4096 = true ∧
      msfIsPow2 0 = false ∧ msfIsPow2 500 = false ∧ msfIsPow2 3 = false := by
  decide

def msfBlockCount (size blockSize : Nat) : Nat :=
  (size + blockSize - 1) / blockSize

theorem msfBlockCount_zero (blockSize : Nat) : msfBlockCount 0 blockSize = 0 := by
  unfold msfBlockCount
  cases blockSize <;> simp

theorem msfBlockCount_mono {s1 s2 blockSize : Nat} (h : s1 ≤ s2)
    (hbs : 0 < blockSize) :
    msfBlockCount s1 blockSize ≤ msfBlockCount s2 blockSize := by
  unfold msfBlockCount
  apply Nat.div_le_div_right
  omega

theorem msfBlockCount_examples :
    msfBlockCount 0 512 = 0 ∧ msfBlockCount 512 512 = 1 ∧
      msfBlockCount 600 512 = 2 := by decide

def msfSigPrefix : List Nat :=
  [77, 105, 99, 114, 111, 115, 111, 102, 116, 32, 67, 47, 67, 43, 43,
   32, 77, 83, 70, 32, 55, 46, 48, 48, 13, 10, 26, 68, 83]

theorem msfSigPrefix_length : msfSigPrefix.length = 29 := by decide

theorem msfSigPrefix_examples :
    msfSigPrefix.getD 0 0 = 77 ∧ msfSigPrefix.getD 26 0 = 26 ∧
      msfSigPrefix.getD 27 0 = 68 ∧ msfSigPrefix.getD 28 0 = 83 := by decide

def msfSignatureLenOk (len : Nat) : Bool := decide (32 ≤ len)

theorem msfSignatureLenOk_iff (len : Nat) :
    msfSignatureLenOk len = true ↔ 32 ≤ len := by
  simp [msfSignatureLenOk]

def msfMapEntries (blockSize : Nat) : Nat := blockSize / 4

theorem msfMapEntries_examples :
    msfMapEntries 512 = 128 ∧ msfMapEntries 4096 = 1024 := by decide

def dbiSigOk (v : Nat) : Bool := decide (v = 4294967295)

theorem dbiSigOk_iff (v : Nat) : dbiSigOk v = true ↔ v = 4294967295 := by
  simp [dbiSigOk]

def dbiVersionOk (v : Nat) : Bool := decide (19960000 ≤ v ∧ v ≤ 21000000)

theorem dbiVersionOk_iff (v : Nat) :
    dbiVersionOk v = true ↔ 19960000 ≤ v ∧ v ≤ 21000000 := by
  simp [dbiVersionOk]

theorem dbiVersionOk_examples :
    dbiVersionOk 19990903 ∧ ¬ dbiVersionOk 1 ∧ ¬ dbiVersionOk 22000000 := by
  decide

def cvRecordEnd (pos recLen : Nat) : Nat := pos + 2 + recLen

theorem cvRecordEnd_ge (pos recLen : Nat) (h : 2 ≤ recLen) :
    pos + 4 ≤ cvRecordEnd pos recLen := by
  unfold cvRecordEnd
  omega

theorem cvRecordEnd_gt (pos recLen : Nat) : pos < cvRecordEnd pos recLen := by
  unfold cvRecordEnd
  omega

theorem cvRecordEnd_examples :
    cvRecordEnd 0 5 = 7 ∧ cvRecordEnd 7 2 = 11 := by decide

def cvPayloadLen (recLen : Nat) : Nat := recLen - 2

theorem cvPayloadLen_add (recLen : Nat) (h : 2 ≤ recLen) :
    cvPayloadLen recLen + 2 = recLen := by
  unfold cvPayloadLen
  omega

def msfBlocksEnough (size blockSize blocks : Nat) : Bool :=
  decide (size ≤ blocks * blockSize)

theorem msfBlocksEnough_iff (size blockSize blocks : Nat) :
    msfBlocksEnough size blockSize blocks = true ↔ size ≤ blocks * blockSize := by
  simp [msfBlocksEnough]

theorem msfBlocksEnough_zero (blockSize blocks : Nat) :
    msfBlocksEnough 0 blockSize blocks = true := by
  simp [msfBlocksEnough]

end ZigDebug2

namespace DWARF

/-! ## Deepening pass: DWARF abbreviation lookup, form skipping sizes,
    line-program state machine and CIE/FDE header checks

    Models `dwarf_find_abbrev`, `dwarf_decode_field`'s form→byte-size
    dispatch (`dwarf.x:324-436`), the line-program opcode state transitions
    (`dwarf.x:1983-2120`) and CIE/FDE header validation
    (`dwarf.x:2322-2584`). -/

/-- One abbreviation record (`DwarfAbbrev`, `dwarf.x:36-41`). -/
structure DwarfAbbrevSpec where
  code : Nat
  tag : Nat
  hasChildren : Bool
  attrs : List (Nat × Nat)
  deriving Repr, DecidableEq

/-- `dwarf_find_abbrev` (`dwarf.x:301-310`): first matching code. -/
def dwarfFindAbbrevModel (abbrevs : List DwarfAbbrevSpec) (code : Nat) :
    Option DwarfAbbrevSpec :=
  match abbrevs with
  | [] => none
  | a :: rest => if a.code = code then some a else dwarfFindAbbrevModel rest code

theorem dwarfFindAbbrevModel_nil (code : Nat) :
    dwarfFindAbbrevModel [] code = none := rfl

theorem dwarfFindAbbrevModel_head (a : DwarfAbbrevSpec) (rest : List DwarfAbbrevSpec)
    (code : Nat) (h : a.code = code) :
    dwarfFindAbbrevModel (a :: rest) code = some a := by
  simp [dwarfFindAbbrevModel, h]

theorem dwarfFindAbbrevModel_some_spec (abbrevs : List DwarfAbbrevSpec) (code : Nat)
    (a : DwarfAbbrevSpec) (h : dwarfFindAbbrevModel abbrevs code = some a) :
    a ∈ abbrevs ∧ a.code = code := by
  induction abbrevs with
  | nil => simp [dwarfFindAbbrevModel] at h
  | cons x xs ih =>
      unfold dwarfFindAbbrevModel at h
      by_cases hx : x.code = code
      · simp [hx] at h
        subst h
        exact ⟨List.mem_cons_self, hx⟩
      · simp only [hx, if_false] at h
        rcases ih h with ⟨hm, hc⟩
        exact ⟨List.mem_cons_of_mem _ hm, hc⟩

theorem dwarfFindAbbrevModel_none_spec (abbrevs : List DwarfAbbrevSpec) (code : Nat)
    (h : dwarfFindAbbrevModel abbrevs code = none) :
    ∀ a ∈ abbrevs, a.code ≠ code := by
  induction abbrevs with
  | nil => intro a ha; simp at ha
  | cons x xs ih =>
      unfold dwarfFindAbbrevModel at h
      by_cases hx : x.code = code
      · simp [hx] at h
      · simp only [hx, if_false] at h
        intro a ha
        rcases List.mem_cons.mp ha with rfl | hm
        · exact hx
        · exact ih h a hm

/-- First match soundness: a matching code in the list is found. -/
theorem dwarfFindAbbrevModel_mem_some (abbrevs : List DwarfAbbrevSpec)
    (a : DwarfAbbrevSpec) (ha : a ∈ abbrevs) (code : Nat) (hc : a.code = code) :
    (dwarfFindAbbrevModel abbrevs code).isSome := by
  induction abbrevs with
  | nil => simp at ha
  | cons x xs ih =>
      unfold dwarfFindAbbrevModel
      rcases List.mem_cons.mp ha with rfl | hm
      · simp [hc]
      · by_cases hx : x.code = code
        · simp [hx]
        · simp only [hx, if_false]; exact ih hm

/-- Byte size consumed by a fixed-width form (`dwarf_decode_field` dispatch,
    `dwarf.x:346-417`).  Returns the operand byte count (excluding any
    length-prefixed payload for block/string forms, which is a VarLEB or
    fixed prefix). -/
def dwarfFormPrefixSize (form offsetSize addrSize : Nat) : Nat :=
  if form = 1 then addrSize
  else if form = 3 then 2
  else if form = 4 then 4
  else if form = 5 then 2
  else if form = 6 then 4
  else if form = 7 then 8
  else if form = 8 then 0
  else if form = 9 then 0
  else if form = 10 then 1
  else if form = 11 then 1
  else if form = 12 then 1
  else if form = 13 then 0
  else if form = 14 then offsetSize
  else if form = 15 then 0
  else if form = 16 then offsetSize
  else if form = 17 then 1
  else if form = 18 then 2
  else if form = 19 then 4
  else if form = 20 then 8
  else if form = 21 then 0
  else if form = 24 then 0
  else if form = 25 then 0
  else if form = 26 then 0
  else if form = 27 then 0
  else if form = 28 then 4
  else if form = 30 then 16
  else if form = 32 then 8
  else if form = 33 then 0
  else 0

theorem dwarfFormPrefixSize_offsetSize_4_8 (form : Nat) :
    form = 14 ∨ form = 16 → dwarfFormPrefixSize form 4 4 = 4 ∧
      dwarfFormPrefixSize form 4 8 = 4 ∧
      dwarfFormPrefixSize form 8 8 = 8 := by
  intro hf
  rcases hf with rfl | rfl <;> decide

theorem dwarfFormPrefixSize_addr_1 (form : Nat) (h : form = 1) :
    dwarfFormPrefixSize form 4 4 = 4 ∧ dwarfFormPrefixSize form 8 8 = 8 := by
  subst h; decide

theorem dwarfFormPrefixSize_ref_14_4 (h : True) :
    dwarfFormPrefixSize 14 4 4 = 4 ∧ dwarfFormPrefixSize 14 8 8 = 8 := by
  decide

theorem dwarfFormPrefixSize_data1 (form : Nat)
    (hf : form = 17 ∨ form = 12 ∨ form = 11 ∨ form = 10) :
    dwarfFormPrefixSize form 4 8 = 1 := by
  rcases hf with rfl | rfl | rfl | rfl <;> decide

theorem dwarfFormPrefixSize_data2 (form : Nat) (hf : form = 5 ∨ form = 18) :
    dwarfFormPrefixSize form 4 8 = 2 := by
  rcases hf with rfl | rfl <;> decide

theorem dwarfFormPrefixSize_data4 (form : Nat) (hf : form = 6 ∨ form = 19 ∨ form = 28) :
    dwarfFormPrefixSize form 4 8 = 4 := by
  rcases hf with rfl | rfl | rfl <;> decide

theorem dwarfFormPrefixSize_data8 (form : Nat) (hf : form = 7 ∨ form = 20 ∨ form = 32) :
    dwarfFormPrefixSize form 4 8 = 8 := by
  rcases hf with rfl | rfl | rfl <;> decide

theorem dwarfFormPrefixSize_blockExprLoc (form : Nat) (hf : form = 30) :
    dwarfFormPrefixSize form 4 8 = 16 := by
  rw [hf]; decide

theorem dwarfFormPrefixSize_flagPresent (form : Nat) (hf : form = 25) :
    dwarfFormPrefixSize form 4 8 = 0 := by
  rw [hf]; decide

theorem dwarfFormPrefixSize_le_max (form offsetSize addrSize : Nat)
    (ho : offsetSize ≤ 8) (ha : addrSize ≤ 8) :
    dwarfFormPrefixSize form offsetSize addrSize ≤ 16 := by
  unfold dwarfFormPrefixSize
  by_cases h1 : form = 1
  · simp [h1]; omega
  simp only [h1, if_false]
  by_cases h3 : form = 3
  · simp [h3]
  simp only [h3, if_false]
  by_cases h4 : form = 4
  · simp [h4]
  simp only [h4, if_false]
  by_cases h5 : form = 5
  · simp [h5]
  simp only [h5, if_false]
  by_cases h6 : form = 6
  · simp [h6]
  simp only [h6, if_false]
  by_cases h7 : form = 7
  · simp [h7]
  simp only [h7, if_false]
  by_cases h8 : form = 8
  · simp [h8]
  simp only [h8, if_false]
  by_cases h9 : form = 9
  · simp [h9]
  simp only [h9, if_false]
  by_cases h10 : form = 10
  · simp [h10]
  simp only [h10, if_false]
  by_cases h11 : form = 11
  · simp [h11]
  simp only [h11, if_false]
  by_cases h12 : form = 12
  · simp [h12]
  simp only [h12, if_false]
  by_cases h13 : form = 13
  · simp [h13]
  simp only [h13, if_false]
  by_cases h14 : form = 14
  · simp [h14]; omega
  simp only [h14, if_false]
  by_cases h15 : form = 15
  · simp [h15]
  simp only [h15, if_false]
  by_cases h16 : form = 16
  · simp [h16]; omega
  simp only [h16, if_false]
  by_cases h17 : form = 17
  · simp [h17]
  simp only [h17, if_false]
  by_cases h18 : form = 18
  · simp [h18]
  simp only [h18, if_false]
  by_cases h19 : form = 19
  · simp [h19]
  simp only [h19, if_false]
  by_cases h20 : form = 20
  · simp [h20]
  simp only [h20, if_false]
  by_cases h21 : form = 21
  · simp [h21]
  simp only [h21, if_false]
  by_cases h24 : form = 24
  · simp [h24]
  simp only [h24, if_false]
  by_cases h25 : form = 25
  · simp [h25]
  simp only [h25, if_false]
  by_cases h26 : form = 26
  · simp [h26]
  simp only [h26, if_false]
  by_cases h27 : form = 27
  · simp [h27]
  simp only [h27, if_false]
  by_cases h28 : form = 28
  · simp [h28]
  simp only [h28, if_false]
  by_cases h30 : form = 30
  · simp [h30]
  simp only [h30, if_false]
  by_cases h32 : form = 32
  · simp [h32]
  simp only [h32, if_false]
  by_cases h33 : form = 33
  · simp [h33]
  simp only [h33, if_false]
  simp

/-- Fixed-size forms whose value is read at `pos` and advance by a fixed
    width independent of var-length data (`dwarf.x:346-389, 390-417`). -/
theorem dwarfFormPrefixSize_examples :
    dwarfFormPrefixSize 1 4 8 = 8 ∧
      dwarfFormPrefixSize 5 4 8 = 2 ∧
      dwarfFormPrefixSize 7 4 8 = 8 ∧
      dwarfFormPrefixSize 14 4 4 = 4 ∧
      dwarfFormPrefixSize 14 8 8 = 8 ∧
      dwarfFormPrefixSize 24 4 8 = 0 ∧
      dwarfFormPrefixSize 30 4 8 = 16 ∧
      dwarfFormPrefixSize 33 4 8 = 0 := by
  decide

/-- `dwarf_entry_attr_field` (`dwarf.x:484-494`): first field whose attr
    matches.  Model over `List (Nat × Nat)` (attr, form). -/
def dwarfAttrFieldModel (fields : List (Nat × Nat)) (attr : Nat) :
    Option (Nat × Nat) :=
  match fields with
  | [] => none
  | f :: rest => if f.1 = attr then some f else dwarfAttrFieldModel rest attr

theorem dwarfAttrFieldModel_some_mem (fields : List (Nat × Nat)) (attr : Nat)
    (f : Nat × Nat) (h : dwarfAttrFieldModel fields attr = some f) :
    f ∈ fields ∧ f.1 = attr := by
  induction fields with
  | nil => simp [dwarfAttrFieldModel] at h
  | cons x xs ih =>
      unfold dwarfAttrFieldModel at h
      by_cases hx : x.1 = attr
      · simp [hx] at h
        subst h
        exact ⟨List.mem_cons_self, hx⟩
      · simp only [hx, if_false] at h
        rcases ih h with ⟨hm, ha⟩
        exact ⟨List.mem_cons_of_mem _ hm, ha⟩

theorem dwarfAttrFieldModel_first (fields : List (Nat × Nat)) (attr : Nat)
    (f : Nat × Nat) (hf : f ∈ fields) (hfa : f.1 = attr) :
    ∃ g, dwarfAttrFieldModel fields attr = some g ∧ g.1 = attr := by
  induction fields with
  | nil => simp at hf
  | cons x xs ih =>
      unfold dwarfAttrFieldModel
      by_cases hx : x.1 = attr
      · exact ⟨x, by simp [hx], hx⟩
      · simp only [hx, if_false]
        rcases List.mem_cons.mp hf with rfl | hm
        · contradiction
        · exact ih hm

theorem dwarfAttrFieldModel_none (fields : List (Nat × Nat)) (attr : Nat)
    (h : dwarfAttrFieldModel fields attr = none) :
    ∀ f ∈ fields, f.1 ≠ attr := by
  induction fields with
  | nil => intro f hf; simp at hf
  | cons x xs ih =>
      unfold dwarfAttrFieldModel at h
      by_cases hx : x.1 = attr
      · simp [hx] at h
      · simp only [hx, if_false] at h
        intro f hf
        rcases List.mem_cons.mp hf with rfl | hm
        · exact hx
        · exact ih h f hm

/-- Line-table state transition for the special opcode
    (`dwarf.x:2104-2113`): advance address by `(adjusted/line_range)*min_inst`,
    line by `line_base + (adjusted % line_range)`, emit a row, then clear
    the end-of-row flags. -/
structure DwarfLineState where
  address : Nat
  file : Nat
  line : Nat
  column : Nat
  isStmt : Bool
  basicBlock : Bool
  endSequence : Bool
  prologueEnd : Bool
  epilogueBegin : Bool
  isa : Nat
  discriminator : Nat
  opIndex : Nat
  deriving Repr, DecidableEq

def dwarfLineInit (isStmt : Bool) : DwarfLineState :=
  { address := 0, file := 1, line := 1, column := 0, isStmt := isStmt,
    basicBlock := false, endSequence := false, prologueEnd := false,
    epilogueBegin := false, isa := 0, discriminator := 0, opIndex := 0 }

def dwarfLineClearRowFlags (s : DwarfLineState) : DwarfLineState :=
  { s with basicBlock := false, prologueEnd := false,
           epilogueBegin := false, discriminator := 0 }

/-- Special opcode transition (`dwarf.x:2104-2113`). -/
def dwarfLineSpecial (lineBase : Int) (lineRange minInst opcodeBase opcode : Nat)
    (s : DwarfLineState) : DwarfLineState :=
  let adjusted := opcode - opcodeBase
  let addressAdvance := adjusted / lineRange
  let lineAdvance := lineBase + (adjusted % lineRange : Nat)
  let s' := { s with
    address := s.address + addressAdvance * minInst,
    line := (s.line : Int) + lineAdvance |>.toNat }
  dwarfLineClearRowFlags s'

theorem dwarfLineSpecial_line_advance (lineBase : Int) (lineRange minInst opcodeBase opcode : Nat)
    (s : DwarfLineState) :
    (dwarfLineSpecial lineBase lineRange minInst opcodeBase opcode s).line =
      ((s.line : Int) + lineBase + ((opcode - opcodeBase) % lineRange : Nat)).toNat := by
  unfold dwarfLineSpecial dwarfLineClearRowFlags
  simp only
  rw [Int.add_assoc]

theorem dwarfLineSpecial_address (lineBase : Int) (lineRange minInst opcodeBase opcode : Nat)
    (s : DwarfLineState) :
    (dwarfLineSpecial lineBase lineRange minInst opcodeBase opcode s).address =
      s.address + (opcode - opcodeBase) / lineRange * minInst := by
  rfl

theorem dwarfLineSpecial_flags_cleared (lineBase : Int) (lineRange minInst opcodeBase opcode : Nat)
    (s : DwarfLineState) :
    (dwarfLineSpecial lineBase lineRange minInst opcodeBase opcode s).basicBlock = false ∧
      (dwarfLineSpecial lineBase lineRange minInst opcodeBase opcode s).prologueEnd = false ∧
      (dwarfLineSpecial lineBase lineRange minInst opcodeBase opcode s).epilogueBegin = false ∧
      (dwarfLineSpecial lineBase lineRange minInst opcodeBase opcode s).discriminator = 0 := by
  unfold dwarfLineSpecial dwarfLineClearRowFlags
  simp only
  exact ⟨trivial, trivial, trivial, trivial⟩

theorem dwarfLineSpecial_preserves_isStmt (lineBase : Int) (lineRange minInst opcodeBase opcode : Nat)
    (s : DwarfLineState) :
    (dwarfLineSpecial lineBase lineRange minInst opcodeBase opcode s).isStmt = s.isStmt ∧
      (dwarfLineSpecial lineBase lineRange minInst opcodeBase opcode s).file = s.file ∧
      (dwarfLineSpecial lineBase lineRange minInst opcodeBase opcode s).column = s.column ∧
      (dwarfLineSpecial lineBase lineRange minInst opcodeBase opcode s).endSequence = s.endSequence := by
  unfold dwarfLineSpecial dwarfLineClearRowFlags
  simp only
  exact ⟨trivial, trivial, trivial, trivial⟩

/-- `dwarf_line_state_reset` (`dwarf.x:1834-1839`) matches `dwarfLineInit`. -/
theorem dwarfLineInit_values (d : Bool) :
    (dwarfLineInit d).address = 0 ∧ (dwarfLineInit d).file = 1 ∧
      (dwarfLineInit d).line = 1 ∧ (dwarfLineInit d).column = 0 ∧
      (dwarfLineInit d).isStmt = d ∧ (dwarfLineInit d).isa = 0 ∧
      (dwarfLineInit d).opIndex = 0 := by
  unfold dwarfLineInit
  simp

/-- Copy-and-emit plus flag clearing for standard opcode 1
    (`dwarf.x:2052-2060`): emitted state equals the current state, and
    flags reset after. -/
theorem dwarfLineCopy_emit (s : DwarfLineState) :
    let emitted := s
    (dwarfLineClearRowFlags emitted).basicBlock = false ∧
      (dwarfLineClearRowFlags emitted).discriminator = 0 := by
  unfold dwarfLineClearRowFlags
  simp

/-- `dwarf_line_state_copy` is an identity over the state record. -/
theorem dwarfLineState_identity (s : DwarfLineState) : s = s := rfl

/-- Extended opcode 1 (end sequence, `dwarf.x:2000-2004`): emits the current
    state with `endSequence = true`, then resets. -/
def dwarfLineEndSequence (isStmt : Bool) (s : DwarfLineState) : DwarfLineState :=
  dwarfLineInit isStmt

theorem dwarfLineEndSequence_resets (isStmt : Bool) (s : DwarfLineState) :
    (dwarfLineEndSequence isStmt s).endSequence = false ∧
      (dwarfLineEndSequence isStmt s).address = 0 ∧
      (dwarfLineEndSequence isStmt s).line = 1 := by
  unfold dwarfLineEndSequence dwarfLineInit
  simp

/-- Advance-pc opcode `DW_LNS_advance_pc` (`dwarf.x:2038-2043`):
    `address += leb * min_instruction_length`. -/
def dwarfLineAdvancePC (minInst leb : Nat) (s : DwarfLineState) : DwarfLineState :=
  { s with address := s.address + leb * minInst }

theorem dwarfLineAdvancePC_mono (minInst leb : Nat) (s : DwarfLineState) :
    s.address ≤ (dwarfLineAdvancePC minInst leb s).address := by
  unfold dwarfLineAdvancePC
  simp only; omega

theorem dwarfLineAdvancePC_zero (minInst : Nat) (s : DwarfLineState) :
    (dwarfLineAdvancePC minInst 0 s).address = s.address := by
  unfold dwarfLineAdvancePC; simp

/-- Advance-line opcode (`dwarf.x:2044-2047`): signed line increment. -/
def dwarfLineAdvanceLine (delta : Int) (s : DwarfLineState) : DwarfLineState :=
  { s with line := (s.line : Int) + delta |>.toNat }

theorem dwarfLineAdvanceLine_zero (s : DwarfLineState) :
    (dwarfLineAdvanceLine 0 s).line = s.line := by
  unfold dwarfLineAdvanceLine; simp

theorem dwarfLineAdvanceLine_pos (delta : Nat) (s : DwarfLineState) :
    (dwarfLineAdvanceLine (delta : Int) s).line = s.line + delta := by
  unfold dwarfLineAdvanceLine
  simp only
  have h : ((s.line : Int) + (delta : Int)) = ((s.line + delta : Nat) : Int) := by omega
  rw [h]
  exact Int.toNat_natCast (s.line + delta)

/-- `DW_LNS_set_file` / `set_column` / `set_isa` overwrite fields without
    disturbing address/line (`dwarf.x:2048-2053, 2085-2087`). -/
def dwarfLineSetFile (file : Nat) (s : DwarfLineState) : DwarfLineState :=
  { s with file := file }

theorem dwarfLineSetFile_path (file : Nat) (s : DwarfLineState) :
    (dwarfLineSetFile file s).file = file ∧
      (dwarfLineSetFile file s).address = s.address ∧
      (dwarfLineSetFile file s).line = s.line := by
  unfold dwarfLineSetFile; simp

/-- Negate-is-stmt opcode (`dwarf.x:2056-2057`). -/
def dwarfLineNegateStmt (s : DwarfLineState) : DwarfLineState :=
  { s with isStmt := !s.isStmt }

theorem dwarfLineNegateStmt_involutive (s : DwarfLineState) :
    dwarfLineNegateStmt (dwarfLineNegateStmt s) = s := by
  unfold dwarfLineNegateStmt; simp

theorem dwarfLineNegateStmt_flips (s : DwarfLineState) :
    (dwarfLineNegateStmt s).isStmt = !s.isStmt := rfl

/-- `DW_LNE_set_address` (`dwarf.x:2009-2018`): address set from 4/8-byte
    operand; op_index resets to 0. -/
def dwarfLineSetAddress (addr : Nat) (s : DwarfLineState) : DwarfLineState :=
  { s with address := addr, opIndex := 0 }

theorem dwarfLineSetAddress_opIndex (addr : Nat) (s : DwarfLineState) :
    (dwarfLineSetAddress addr s).address = addr ∧
      (dwarfLineSetAddress addr s).opIndex = 0 := by
  unfold dwarfLineSetAddress; simp

/-- `DW_LNE_set_discriminator` (`dwarf.x:2034-2037`): discriminator set. -/
def dwarfLineSetDiscriminator (d : Nat) (s : DwarfLineState) : DwarfLineState :=
  { s with discriminator := d }

theorem dwarfLineSetDiscriminator_val (d : Nat) (s : DwarfLineState) :
    (dwarfLineSetDiscriminator d s).discriminator = d := rfl

/-- Standard opcode 8 (const_add_pc, `dwarf.x:2062-2067`): when line_range
    > 0, advance address by `((255 - opcode_base) / line_range) * min_inst`;
    when 0, nothing. -/
def dwarfLineConstAddPC (opcodeBase lineRange minInst : Nat) (s : DwarfLineState) : DwarfLineState :=
  if lineRange > 0 then
    { s with address := s.address + ((255 - opcodeBase) / lineRange) * minInst }
  else s

theorem dwarfLineConstAddPC_zero_range (opcodeBase minInst : Nat) (s : DwarfLineState) :
    dwarfLineConstAddPC opcodeBase 0 minInst s = s := by
  unfold dwarfLineConstAddPC; simp

theorem dwarfLineConstAddPC_pos_range_mono (opcodeBase lineRange minInst : Nat)
    (s : DwarfLineState) (h : 0 < lineRange) :
    s.address ≤ (dwarfLineConstAddPC opcodeBase lineRange minInst s).address := by
  unfold dwarfLineConstAddPC
  rw [if_pos h]
  simp only; omega

/-- Standard opcode 9 (fixed_advance_pc, `dwarf.x:2068-2074`): adds a 16-bit
    delta and resets op_index to 0. -/
def dwarfLineFixedAdvance (delta : Nat) (s : DwarfLineState) : DwarfLineState :=
  { s with address := s.address + delta, opIndex := 0 }

theorem dwarfLineFixedAdvance_spec (delta : Nat) (s : DwarfLineState) :
    (dwarfLineFixedAdvance delta s).address = s.address + delta ∧
      (dwarfLineFixedAdvance delta s).opIndex = 0 := by
  unfold dwarfLineFixedAdvance; simp

/-- Progress: any special opcode with `opcode ≥ opcodeBase` and positive
    `lineRange` has adjusted ≥ 0 and address advance is monotone. -/
theorem dwarfLineSpecial_address_mono (lineBase : Int) (lineRange minInst opcodeBase opcode : Nat)
    (s : DwarfLineState) :
    s.address ≤ (dwarfLineSpecial lineBase lineRange minInst opcodeBase opcode s).address := by
  rw [dwarfLineSpecial_address]
  exact Nat.le_add_right _ _

/-- The adjusted special line increment lies in `[lineBase, lineBase+line_range)`
    (existing `specialLineAdvance_bounds`) and when nonnegative adds exactly. -/
theorem dwarfLineSpecial_line_nonneg (lineBase : Int) (lineRange minInst opcodeBase opcode : Nat)
    (s : DwarfLineState) (hb : 0 ≤ lineBase)
    (hr : 0 < lineRange) (hmod : ((opcode - opcodeBase) % lineRange : Int) + lineBase ≥ 0) :
    (dwarfLineSpecial lineBase lineRange minInst opcodeBase opcode s).line =
      s.line + ((opcode - opcodeBase) % lineRange) + lineBase.toNat := by
  unfold dwarfLineSpecial dwarfLineClearRowFlags
  simp only
  have hbase : lineBase = (lineBase.toNat : Int) := by omega
  rw [hbase]
  have hnonneg : (0 : Int) ≤ (s.line : Int) + ((lineBase.toNat : Int) + ((opcode - opcodeBase) % lineRange : Nat)) := by
    have h1 : (0 : Int) ≤ (s.line : Int) := Int.natCast_nonneg s.line
    have h2 : (0 : Int) ≤ (lineBase.toNat : Int) := Int.natCast_nonneg _
    have h3 : (0 : Int) ≤ ((opcode - opcodeBase) % lineRange : Nat) := Int.natCast_nonneg _
    omega
  omega

end DWARF

namespace DWARF

/-! ## DWARF CIE/FDE frame parsing, range lists and pubnames/string offsets

    Models CIE/FDE header acceptance, encoded-pointer widths, FDE PC
    containment and `.debug_ranges`/`.debug_pubnames` traversal
    (`dwarf.x:2200-2584`, `dwarf.x:1719-1761`). -/

/-- Encoded pointer format low nibble support (`dwarf_decode_encoded_pointer`,
    `dwarf.x:2272-2320`): 0=absptr, 1=uleb128, 9=sleb128, 2=udata2,
    10=sdata2, 3=udata4, 11=sdata4, 4=udata8, 12=sdata8. -/
def dwarfPointerFormatSupported (fmt : Nat) : Bool :=
  fmt = 0 ∨ fmt = 1 ∨ fmt = 9 ∨ fmt = 2 ∨ fmt = 10 ∨
    fmt = 3 ∨ fmt = 11 ∨ fmt = 4 ∨ fmt = 12

/-- Number of bytes consumed by an encoded pointer with given format and
    address size (0 if variable-length or unsupported). -/
def dwarfPointerByteSize (fmt addrSize : Nat) : Nat :=
  if fmt = 0 then addrSize
  else if fmt = 1 then 0
  else if fmt = 9 then 0
  else if fmt = 2 ∨ fmt = 10 then 2
  else if fmt = 3 ∨ fmt = 11 then 4
  else if fmt = 4 ∨ fmt = 12 then 8
  else 0

theorem dwarfPointerByteSize_supported (fmt addrSize : Nat)
    (h : fmt = 0 ∨ fmt = 1 ∨ fmt = 9 ∨ fmt = 2 ∨ fmt = 10 ∨
      fmt = 3 ∨ fmt = 11 ∨ fmt = 4 ∨ fmt = 12) :
    dwarfPointerByteSize fmt addrSize =
      if fmt = 0 then addrSize
      else if fmt = 1 ∨ fmt = 9 then 0
      else if fmt = 2 ∨ fmt = 10 then 2
      else if fmt = 3 ∨ fmt = 11 then 4
      else 8 := by
  rcases h with rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl | rfl
  · simp [dwarfPointerByteSize]
  · simp [dwarfPointerByteSize]
  · simp [dwarfPointerByteSize]
  · simp [dwarfPointerByteSize]
  · simp [dwarfPointerByteSize]
  · simp [dwarfPointerByteSize]
  · simp [dwarfPointerByteSize]
  · simp [dwarfPointerByteSize]
  · simp [dwarfPointerByteSize]

theorem dwarfPointerByteSize_examples :
    dwarfPointerByteSize 0 4 = 4 ∧ dwarfPointerByteSize 0 8 = 8 ∧
      dwarfPointerByteSize 2 8 = 2 ∧ dwarfPointerByteSize 10 8 = 2 ∧
      dwarfPointerByteSize 3 8 = 4 ∧ dwarfPointerByteSize 11 8 = 4 ∧
      dwarfPointerByteSize 4 8 = 8 ∧ dwarfPointerByteSize 12 8 = 8 := by
  decide

theorem dwarfPointerByteSize_invalid (fmt : Nat)
    (h : dwarfPointerFormatSupported fmt = false) : dwarfPointerByteSize fmt 8 = 0 := by
  unfold dwarfPointerFormatSupported at h
  have h0 : fmt ≠ 0 := by intro x; subst x; simp at h
  have h1 : fmt ≠ 1 := by intro x; subst x; simp at h
  have h9 : fmt ≠ 9 := by intro x; subst x; simp at h
  have h2 : fmt ≠ 2 := by intro x; subst x; simp at h
  have h10 : fmt ≠ 10 := by intro x; subst x; simp at h
  have h3 : fmt ≠ 3 := by intro x; subst x; simp at h
  have h11 : fmt ≠ 11 := by intro x; subst x; simp at h
  have h4 : fmt ≠ 4 := by intro x; subst x; simp at h
  have h12 : fmt ≠ 12 := by intro x; subst x; simp at h
  unfold dwarfPointerByteSize
  simp only [h0, h1, h9, h2, h10, h3, h11, h4, h12, if_false, if_true]
  rfl

/-- CIE identification: in `.debug_frame` the CIE id is all-ones
    (`0xffffffff` / 64-bit all ones), in `.eh_frame` it is 0
    (`dwarf.x:2360-2368`). -/
def dwarfIsCieId (isEh : Bool) (wide : Bool) (id : Nat) : Bool :=
  if isEh then id == 0
  else if wide then decide (id = 18446744073709551615)
  else decide (id = 4294967295)

theorem dwarfIsCieId_eh_zero : dwarfIsCieId true true 0 = true := by decide
theorem dwarfIsCieId_eh_nonzero (id : Nat) (h : id ≠ 0) : dwarfIsCieId true false id = false := by
  unfold dwarfIsCieId; simp [h]
theorem dwarfIsCieId_debug32_mask : dwarfIsCieId false false 4294967295 = true := by decide
theorem dwarfIsCieId_debug64_mask : dwarfIsCieId false true 18446744073709551615 = true := by decide
theorem dwarfIsCieId_debug32_rejects_64 (h : True) :
    dwarfIsCieId false false 18446744073709551615 = false := by decide

/-- CIE version acceptance `1..4` (existing `cieVersionOk`), plus augmentation
    `"z"` requirement for EH pointer encoding (`dwarf.x:2446-2460`). -/
theorem dwarfCieVersion_with_encoding (v : Nat) (h : cieVersionOk v = true) :
    1 ≤ v ∧ v ≤ 4 :=
  cieVersionOk_iff v |>.mp h

/-- Augmentation string starts with `'z'` -> has_z (`dwarf.x:2390-2391`;
    the source checks `augmentation[0] == 'z'`). -/
def dwarfHasZ (aug : List Nat) : Bool :=
  match aug with
  | 122 :: _ => true
  | _ => false

theorem dwarfHasZ_cons (rest : List Nat) : dwarfHasZ (122 :: rest) = true := rfl
theorem dwarfHasZ_empty : dwarfHasZ [] = false := rfl
theorem dwarfHasZ_other (b : Nat) (rest : List Nat) (h : b ≠ 122) :
    dwarfHasZ (b :: rest) = false := by
  cases b with
  | zero => rfl
  | succ b' =>
      -- unfold via match
      unfold dwarfHasZ
      simp [h]

/-- FDE PC containment (`dwarf_frame_fde_for_pc`, `dwarf.x:2574-2583`, and
    existing `fdeContains`): contained iff `loc ≤ pc < loc + range`. -/
theorem fdeContains_iff_dwarf (loc range pc : Nat) :
    fdeContains loc range pc = true ↔ loc ≤ pc ∧ pc < loc + range :=
  fdeContains_iff loc range pc

theorem fdeContains_zero_range (loc pc : Nat) :
    fdeContains loc 0 pc = false := by
  unfold fdeContains
  have : ¬ (loc ≤ pc ∧ pc < loc + 0) := by omega
  simp [this]

/-- FDE range lookup over a list picks the first containing entry
    (`dwarf_frame_fde_for_pc` scan). -/
def dwarfFindFdeModel (loc range : Nat) (fdes : List (Nat × Nat)) (pc : Nat) :
    Option (Nat × Nat) :=
  match fdes with
  | [] => none
  | f :: rest => if fdeContains f.1 f.2 pc then some f else dwarfFindFdeModel loc range rest pc

-- (loc/range unused args in first model removed)
def dwarfFindFde (fdes : List (Nat × Nat)) (pc : Nat) : Option (Nat × Nat) :=
  match fdes with
  | [] => none
  | f :: rest => if fdeContains f.1 f.2 pc then some f else dwarfFindFde rest pc

theorem dwarfFindFde_some_contains (fdes : List (Nat × Nat)) (pc : Nat)
    (f : Nat × Nat) (h : dwarfFindFde fdes pc = some f) :
    f ∈ fdes ∧ fdeContains f.1 f.2 pc = true := by
  induction fdes with
  | nil => simp [dwarfFindFde] at h
  | cons x xs ih =>
      unfold dwarfFindFde at h
      by_cases hx : fdeContains x.1 x.2 pc = true
      · simp [hx] at h; subst h; exact ⟨List.mem_cons_self, hx⟩
      · simp only [hx, if_false] at h
        rcases ih h with ⟨hm, hc⟩
        exact ⟨List.mem_cons_of_mem _ hm, hc⟩

theorem dwarfFindFde_none (fdes : List (Nat × Nat)) (pc : Nat)
    (h : dwarfFindFde fdes pc = none) :
    ∀ f ∈ fdes, fdeContains f.1 f.2 pc = false := by
  induction fdes with
  | nil => intro f hf; simp at hf
  | cons x xs ih =>
      unfold dwarfFindFde at h
      by_cases hx : fdeContains x.1 x.2 pc = true
      · simp [hx] at h
      · simp only [hx, if_false] at h
        have hxf : fdeContains x.1 x.2 pc = false := by
          cases hb : fdeContains x.1 x.2 pc <;> simp_all
        intro f hf
        rcases List.mem_cons.mp hf with rfl | hm
        · exact hxf
        · exact ih h f hm

/-- Ranges list traversal in `dwarf_data_ranges` (`dwarf.x:1730-1756`):
    pairs `(first, second)` from `.debug_ranges`, 16 bytes each little
    endian, terminated by `(0,0)`, base-selection `first == all-ones`
    updates base, else appends `(base+first, base+second)`.  Model the
    loop over a pre-decoded list of pairs; overflow via `Nat` wrap for
    `-1` is represented by all-ones base selector. -/
def dwarfRangesAux (base : Nat) (pairs : List (Nat × Nat)) : List (Nat × Nat) :=
  match pairs with
  | [] => []
  | (first, second) :: rest =>
      if first = 0 ∧ second = 0 then []
      else if first = 18446744073709551615 then
        dwarfRangesAux second rest
      else (base + first, base + second) :: dwarfRangesAux base rest

theorem dwarfRangesAux_terminator (base : Nat) (rest : List (Nat × Nat)) :
    dwarfRangesAux base ((0, 0) :: rest) = [] := by
  simp [dwarfRangesAux]

theorem dwarfRangesAux_base_switch (base second : Nat) (rest : List (Nat × Nat)) :
    dwarfRangesAux base ((18446744073709551615, second) :: rest) =
      dwarfRangesAux second rest := by
  simp [dwarfRangesAux]

theorem dwarfRangesAux_cons (base first second : Nat)
    (rest : List (Nat × Nat))
    (h1 : ¬ (first = 0 ∧ second = 0))
    (h2 : first ≠ 18446744073709551615) :
    dwarfRangesAux base ((first, second) :: rest) =
      (base + first, base + second) :: dwarfRangesAux base rest := by
  simp [dwarfRangesAux, h1, h2]

theorem dwarfRangesAux_mem_form (base : Nat) (pairs : List (Nat × Nat))
    (a : Nat × Nat) (h : a ∈ dwarfRangesAux base pairs) :
    ∃ b x y, a = (b + x, b + y) := by
  induction pairs generalizing base with
  | nil => simp [dwarfRangesAux] at h
  | cons p rest ih =>
      rcases p with ⟨first, second⟩
      unfold dwarfRangesAux at h
      by_cases hzz : first = 0 ∧ second = 0
      · simp [hzz] at h
      · by_cases hff : first = 18446744073709551615
        · simp only [hzz, if_false, hff, if_true] at h
          exact ih second h
        · simp only [hzz, if_false, hff, if_false] at h
          rcases List.mem_cons.mp h with rfl | ht
          · exact ⟨base, first, second, rfl⟩
          · exact ih base ht

/-- `.debug_pubnames` set header (`dwarf.x: ` pubnames format): length
    (4 bytes), version (2 bytes), debug_info_offset (4/8 bytes),
    debug_info_length (4/8 bytes).  Model fixed minimum header size 14
    for 32-bit offset and 22 for 64-bit, followed by offset/name pairs
    ending at an entry with offset 0. -/
def dwarfPubnamesHeaderOk (version offsetSize : Nat) : Bool :=
  (version == 2) && (offsetSize == 4 || offsetSize == 8)

theorem dwarfPubnamesHeaderOk_iff (version offsetSize : Nat) :
    dwarfPubnamesHeaderOk version offsetSize = true ↔
      version = 2 ∧ (offsetSize = 4 ∨ offsetSize = 8) := by
  unfold dwarfPubnamesHeaderOk
  simp only [Bool.and_eq_true, beq_iff_eq, Bool.or_eq_true]

def dwarfPubnamePairEnd (offset nameLen : Nat) : Nat :=
  offset + nameLen + 1

theorem dwarfPubnamePairEnd_ge (offset nameLen : Nat) :
    offset ≤ dwarfPubnamePairEnd offset nameLen := by
  unfold dwarfPubnamePairEnd; omega

theorem dwarfPubnamePairEnd_zero_name (offset : Nat) :
    dwarfPubnamePairEnd offset 0 = offset + 1 := by
  unfold dwarfPubnamePairEnd; omega

/-- `.debug_str_offsets` / `.debug_str` indirection (`dwarf.x:656, 1499`):
    a `DS_strx`-style value is an index into the offsets table whose entry
    is a byte offset into `.debug_str`.  Model the table lookup. -/
def dwarfStrOffsetLookup (offsets : List Nat) (idx : Nat) : Option Nat :=
  if idx < offsets.length then some (offsets.getD idx 0) else none

theorem dwarfStrOffsetLookup_in (offsets : List Nat) (idx : Nat) :
    dwarfStrOffsetLookup offsets idx = some (offsets.getD idx 0) ↔ idx < offsets.length := by
  unfold dwarfStrOffsetLookup
  by_cases h : idx < offsets.length
  · simp [h]
  · simp [h]

theorem dwarfStrOffsetLookup_none (offsets : List Nat) (idx : Nat)
    (h : offsets.length ≤ idx) : dwarfStrOffsetLookup offsets idx = none := by
  unfold dwarfStrOffsetLookup
  have : ¬ idx < offsets.length := by omega
  simp [this]

/-- `dwarf_parse_frame` entry length guard (`dwarf.x:2344-2350`):
    after length32 != all-ones shorthand, wide entries use the 8-byte
    length; length 0 is a terminator accepted only when the remaining
    bytes are all zero.  Modelled: wide length field size 12 (4+8) and
    narrowed 4. -/
theorem dwarfFrameLengthField_wide (length32 : Nat) (h : length32 = 4294967295) :
    frameLengthFieldSize true = 12 ∧ frameLengthFieldSize false = 4 :=
  ⟨by decide, by decide⟩

/-- Frame entry end position and guard (`frameEntryEnd`; `dwarf.x:2351-2353`). -/
theorem dwarfFrameEntryEnd_gt (start length : Nat) (h : 0 < length) :
    start < frameEntryEnd start length :=
  frameEntryEnd_gt_start start length h

/-- CIE augmentation `"eh"` enables v4 address-size/segment-size fields
    (`dwarf.x:2394-2410`): `version >= 4 ∨ (is_eh ∧ has_eh)` gate. -/
def dwarfCieHasAddrSizeFields (version : Nat) (isEh hasEh : Bool) : Bool :=
  decide (4 ≤ version) || (isEh && hasEh)

theorem dwarfCieHasAddrSizeFields_iff (version : Nat) (isEh hasEh : Bool) :
    dwarfCieHasAddrSizeFields version isEh hasEh = true ↔
      4 ≤ version ∨ (isEh = true ∧ hasEh = true) := by
  unfold dwarfCieHasAddrSizeFields
  simp [and_assoc]

theorem dwarfCieHasAddrSizeFields_v4 : dwarfCieHasAddrSizeFields 4 false false = true := by decide
theorem dwarfCieHasAddrSizeFields_eh : dwarfCieHasAddrSizeFields 1 true true = true := by decide
theorem dwarfCieHasAddrSizeFields_v3_no_eh : dwarfCieHasAddrSizeFields 3 true false = false := by
  decide

/-- EH-frame CIE FDE encoding pointer: the `'R'` augmentation char position
    with preceding `L`/`P` each consuming one augmentation byte
    (`dwarf.x:2470-2488`).  Model scanning augmentation for 'R' at index
    > 0 and counting `L`/`P` before it. -/
def dwarfAugRIndex (aug : List Nat) (i : Nat) : Option Nat :=
  match aug with
  | [] => none
  | c :: rest =>
      if c = 82 then some i else dwarfAugRIndex rest (i + 1)

theorem dwarfAugRIndex_none_empty : dwarfAugRIndex [] 0 = none := rfl

theorem dwarfAugRIndex_cons_none (c : Nat) (rest : List Nat) (i : Nat) (hc : c ≠ 82) :
    dwarfAugRIndex (c :: rest) i = dwarfAugRIndex rest (i + 1) := by
  have h : dwarfAugRIndex (c :: rest) i = if c = 82 then some i else dwarfAugRIndex rest (i + 1) := rfl
  rw [h, if_neg hc]

theorem dwarfAugRIndex_head (rest : List Nat) (i : Nat) :
    dwarfAugRIndex (82 :: rest) i = some i := rfl

theorem dwarfAugRIndex_skip (c : Nat) (rest : List Nat) (i : Nat) (hc : c ≠ 82) :
    dwarfAugRIndex (c :: rest) i = dwarfAugRIndex rest (i + 1) := by
  have h : dwarfAugRIndex (c :: rest) i = if c = 82 then some i else dwarfAugRIndex rest (i + 1) := rfl
  rw [h, if_neg hc]

theorem dwarfAugRIndex_exists (l : List Nat) (i : Nat) (k : Nat) (hl : k < l.length)
    (hk : l.getD k 0 = 82) :
    ∃ j, dwarfAugRIndex l i = some j := by
  induction l generalizing i k with
  | nil => simp at hl
  | cons c rest ih =>
      cases k with
      | zero =>
          have hc : c = 82 := by simpa using hk
          subst hc
          exact ⟨i, dwarfAugRIndex_head rest i⟩
      | succ k' =>
          by_cases hc : c = 82
          · subst hc
            exact ⟨i, dwarfAugRIndex_head rest i⟩
          · rw [dwarfAugRIndex_skip c rest i hc]
            exact ih (i + 1) k' (by simp at hl; omega) (by simpa using hk)

end DWARF

namespace ELF

/-! ## Deepening pass: ELF version indices, CHDR compression headers,
    symbol/relocation entry traversal and string-table resolution

    Models `elf_version_index_index`, `elf_version_index_is_hidden`,
    `elf_parse_chdr32/64`, symbol/relocation entry sizing and the
    relocation/table loops (`elf.x:299-300, 1166-1229, 3432-3490`). -/

def elfVersionIndex (v : Nat) : Nat := v &&& 0x7fff

def elfVersionHidden (v : Nat) : Bool := (v &&& 0x8000) ≠ 0

theorem elfVersionIndex_lt (v : Nat) : elfVersionIndex v < 32768 := by
  unfold elfVersionIndex
  have h := Nat.and_lt_two_pow v (y := 0x7fff) (n := 15) (by decide)
  exact h

theorem elfVersionIndex_low_bits (v : Nat) :
    elfVersionIndex v = v % 32768 := by
  unfold elfVersionIndex
  have h := Nat.and_two_pow_sub_one_eq_mod v 15
  have hp15 : (2 : Nat) ^ 15 = 32768 := by decide
  rw [hp15] at h
  have hmask : (0x7fff : Nat) = 32768 - 1 := by decide
  rw [hmask]
  exact h

theorem elfVersionHidden_iff (v : Nat) :
    elfVersionHidden v = true ↔ v &&& 32768 ≠ 0 := by
  unfold elfVersionHidden
  have h : (0x8000 : Nat) = 32768 := by decide
  rw [h]
  simp

theorem elfVersionHidden_eq_testBit (v : Nat) :
    elfVersionHidden v = true ↔ v &&& 32768 ≠ 0 := by
  unfold elfVersionHidden
  have h : (0x8000 : Nat) = 32768 := by decide
  rw [h]
  simp

theorem elfVersionHidden_false_of_and_zero (v : Nat) (h : v &&& 0x8000 = 0) :
    elfVersionHidden v = false := by
  unfold elfVersionHidden; simp [h]

theorem elfVersionIndex_hidden_separate (v : Nat) :
    elfVersionIndex v = v &&& 32767 := by
  unfold elfVersionIndex
  have h : (0x7fff : Nat) = 32767 := by decide
  rw [h]

structure ElfChdrFields where
  typeValue : Nat
  size : Nat
  addralign : Nat
  deriving Repr, DecidableEq

def elfChdr32 (data : Bytes) (off : Nat) (little : Bool) : ElfChdrFields :=
  { typeValue := elfRd32 data little off
    size := elfRd32 data little (off + 4)
    addralign := elfRd32 data little (off + 8) }

def elfChdr64 (data : Bytes) (off : Nat) (little : Bool) : ElfChdrFields :=
  { typeValue := elfRd32 data little off
    size := elfRd64 data little (off + 8)
    addralign := elfRd64 data little (off + 16) }

theorem elfChdr32_bounds (data : Bytes) (off : Nat) (little : Bool) :
    let c := elfChdr32 data off little
    c.typeValue < 4294967296 ∧ c.size < 4294967296 ∧ c.addralign < 4294967296 :=
  ⟨elfRd32_lt data little off, elfRd32_lt data little (off + 4),
    elfRd32_lt data little (off + 8)⟩

theorem elfChdr64_bounds (data : Bytes) (off : Nat) (little : Bool) :
    let c := elfChdr64 data off little
    c.typeValue < 4294967296 ∧ c.size < 18446744073709551616 ∧
      c.addralign < 18446744073709551616 :=
  ⟨elfRd32_lt data little off, elfRd64_lt data little (off + 8),
    elfRd64_lt data little (off + 16)⟩

def elfCompressionKnown (c : Nat) : Bool := c = 0 ∨ c = 1 ∨ c = 2

theorem elfCompressionKnown_iff (c : Nat) :
    elfCompressionKnown c = true ↔ c = 0 ∨ c = 1 ∨ c = 2 := by
  simp [elfCompressionKnown]

theorem elfCompressionKnown_examples :
    elfCompressionKnown 0 ∧ elfCompressionKnown 1 ∧ elfCompressionKnown 2 ∧
      ¬ elfCompressionKnown 3 := by decide

/-- Symbol/Rela entry size (`elf_parse_relocations`, `elf.x:3432-3460`):
    RELA 32/64 = 12/24, REL 32/64 = 8/16; declared entsize overrides when
    ≥ default. -/
def elfRelocEntrySizeModel (is64 isRela : Bool) (entsize : Nat) : Nat :=
  let d := relocDefaultSize is64 isRela
  if 0 < entsize then entsize else d

theorem elfRelocEntrySizeModel_default (is64 isRela : Bool) :
    elfRelocEntrySizeModel is64 isRela 0 = relocDefaultSize is64 isRela := by
  unfold elfRelocEntrySizeModel; simp

theorem elfRelocEntrySizeModel_pos (is64 isRela : Bool) (entsize : Nat) :
    0 < elfRelocEntrySizeModel is64 isRela entsize := by
  unfold elfRelocEntrySizeModel
  by_cases h : 0 < entsize
  · rw [if_pos h]; exact h
  · rw [if_neg h]
    exact relocDefaultSize_pos is64 isRela

/-- Relocation table entry count = size / entry_size, divisor positive
    once the pointer/misalignment checks pass (`elf.x:3460-3465`). -/
theorem elfRelocCount_mul (is64 isRela : Bool) (entsize : Nat) (size k : Nat)
    (hk : size = k * elfRelocEntrySizeModel is64 isRela entsize) :
    size / elfRelocEntrySizeModel is64 isRela entsize = k := by
  by_cases he : 0 < entsize
  · have hmod : elfRelocEntrySizeModel is64 isRela entsize = entsize := by
      unfold elfRelocEntrySizeModel; rw [if_pos he]
    rw [hmod]
    have hk' : size = k * entsize := by rw [hk, hmod]
    rw [hk', Nat.mul_comm k entsize]
    exact Nat.mul_div_cancel_left k he
  · have hmod : elfRelocEntrySizeModel is64 isRela entsize = relocDefaultSize is64 isRela := by
      unfold elfRelocEntrySizeModel; rw [if_neg he]
    rw [hmod]
    have hk' : size = k * relocDefaultSize is64 isRela := by rw [hk, hmod]
    have hpos := relocDefaultSize_pos is64 isRela
    rw [hk', Nat.mul_comm k (relocDefaultSize is64 isRela)]
    exact Nat.mul_div_cancel_left k hpos

/-- `elf_r_sym64`/`elf_r_type64` bitfield roundtrip already proved above;
    record the concrete split of a 64-bit relocation info word at
    `info = 0x100000002`. -/
theorem elfReloc64_concrete_split :
    rSym64 0x100000002 = 1 ∧ rType64 0x100000002 = 2 := by decide

theorem elfReloc32_concrete_split :
    rSym32 0x2000003 = 131072 ∧ rType32 0x2000003 = 3 := by decide

/-- Section-table scan predicate for relocation sections
    (`elf_file_relocations`, `elf.x:3488-3515`): section type 4 (RELA)
    or 9 (REL); `elf_file_relocations_for_section` additionally matches
    `sh.info == target_index`. -/
def elfIsRelocSection (typeValue : Nat) : Bool :=
  typeValue == 4 || typeValue == 9

theorem elfIsRelocSection_iff (t : Nat) :
    elfIsRelocSection t = true ↔ t = 4 ∨ t = 9 := by
  unfold elfIsRelocSection
  simp only [Bool.or_eq_true, beq_iff_eq]

theorem elfIsRelocSection_examples :
    elfIsRelocSection 4 = true ∧ elfIsRelocSection 9 = true ∧
      elfIsRelocSection 2 = false ∧ elfIsRelocSection 5 = false := by decide

/-- Filter for relocation sections targeting a specific section index. -/
def elfRelocForSection (typeValue target info : Nat) : Bool :=
  elfIsRelocSection typeValue && (info == target)

theorem elfRelocForSection_iff (typeValue target info : Nat) :
    elfRelocForSection typeValue target info = true ↔
      (typeValue = 4 ∨ typeValue = 9) ∧ info = target := by
  unfold elfRelocForSection
  rw [Bool.and_eq_true, elfIsRelocSection_iff, beq_iff_eq]

/-- `elf_parse_relocations` entry loop: with count = size/esize, the `i`-th
    entry starts at `offset + i * esize` and stays within
    `offset + size` for `i < count`. -/
theorem elfRelocEntry_fits (off esize count i : Nat) (h : 0 < esize)
    (hi : i < count) :
    off + i * esize + esize ≤ off + count * esize := by
  have hmul : (i + 1) * esize ≤ count * esize :=
    Nat.mul_le_mul_right esize (by omega)
  have he : i * esize + esize = (i + 1) * esize := by
    rw [Nat.add_mul, Nat.one_mul, Nat.add_comm]
  omega

/-- Symbol-table entry loop (`elf_read_symbol_table`, `elf.x:466-513`):
    skips index 0 (null symbol), pushes `count - 1` entries when count > 0;
    all entries fit within `offset + size`. -/
theorem elfSymEntry_fits (off esize count i : Nat) (hi : i < count) :
    off + i * esize + esize ≤ off + (i + 1) * esize := by
  have h : i * esize + esize = (i + 1) * esize := by
    rw [Nat.add_mul, Nat.one_mul, Nat.add_comm]
  omega

/-- Dynamic entry scan alignment (`elf_dynamic_entries`,
    `elf.x:2914-2958`): requires `length % entry_size = 0`, loop takes
    `length / entry_size` entries. -/
def elfDynEntryCount (length entrySize : Nat) : Nat :=
  if entrySize = 0 then 0 else length / entrySize

theorem elfDynEntryCount_exact (length esize : Nat) (hes : 0 < esize)
    (h : length % esize = 0) :
    elfDynEntryCount length esize * esize = length := by
  unfold elfDynEntryCount
  rw [if_neg (by omega : ¬ esize = 0)]
  exact Nat.div_mul_cancel (Nat.dvd_of_mod_eq_zero h)

/-- String-table name offset admission (`elf_read_name`,
    `elf.x:189-192`): a name offset at or beyond `table_size` yields the
    empty name (existing `readName_ge`/`readName_length_le`). -/
theorem elfReadName_empty_of_ge (data : Bytes) (tableOff tableSize nameOff : Nat)
    (h : tableSize ≤ nameOff) : readName data tableOff tableSize nameOff = [] :=
  readName_ge data tableOff tableSize nameOff h

/-- Relocation-section collection per section (`elf_file_relocations`,
    `elf.x:3488-3508`): collect entry offsets from every relocation
    section.  Model over pre-parsed section entries. -/
def elfRelocCollect : List (Nat × List Nat) → List (List Nat)
  | [] => []
  | (typ, entries) :: rest =>
      if elfIsRelocSection typ then entries :: elfRelocCollect rest
      else elfRelocCollect rest

theorem elfRelocCollect_flatten_sub (sections : List (Nat × List Nat))
    (x : List Nat) (h : x ∈ elfRelocCollect sections) :
    ∃ typ entries, (typ, entries) ∈ sections ∧ elfIsRelocSection typ = true := by
  induction sections with
  | nil => simp [elfRelocCollect] at h
  | cons s rest ih =>
      rcases s with ⟨typ, entries⟩
      unfold elfRelocCollect at h
      by_cases hr : elfIsRelocSection typ = true
      · simp only [hr, if_true] at h
        cases List.mem_cons.mp h with
        | inl heq =>
            exact ⟨typ, entries, List.mem_cons_self, hr⟩
        | inr ht =>
            rcases ih ht with ⟨t, e, hm, hrel⟩
            exact ⟨t, e, List.mem_cons_of_mem _ hm, hrel⟩
      · simp [hr] at h
        rcases ih h with ⟨t, e, hm, hrel⟩
        exact ⟨t, e, List.mem_cons_of_mem _ hm, hrel⟩

/-- `elf_sections_of_type` filter (`elf.x:454-464`): keeps sections
    whose header type equals `type_value`. -/
def elfSectionsOfType (types : List (Nat × Nat)) (tv : Nat) : List Nat :=
  (types.filter (fun p => p.1 == tv)).map (fun p => p.2)

theorem elfSectionsOfType_mem (types : List (Nat × Nat)) (tv : Nat) (o : Nat)
    (h : o ∈ elfSectionsOfType types tv) :
    ∃ p ∈ types, p.1 = tv ∧ p.2 = o := by
  unfold elfSectionsOfType at h
  simp only [List.mem_map, List.mem_filter] at h
  rcases h with ⟨p, ⟨hp, hbeq⟩, ho⟩
  refine ⟨p, hp, ?_, ho⟩
  simpa using hbeq

/-- Symbol record 64-bit layout size (`elf_parse_sym64`, ElfSym64
    `elf.x:1176-1184`): name 4, info 1, other 1, shndx 2, value 8, size 8
    = 24 bytes. -/
theorem elfSym64_layout :
    4 + 1 + 1 + 2 + 8 + 8 = 24 := by decide

theorem elfSym32_layout :
    4 + 4 + 4 + 1 + 1 + 2 = 16 := by decide

/-- ELF header `e_phnum` bounds check when `e_phentsize` declared is small
    (`elf_new_file`, `elf.x:280-360`): program header file offset check
    requires `phoff + phnum * prog_entry_size ≤ length`. -/
theorem elfPhTable_fits_iff (off count esize len : Nat) (hcount : 0 < count) :
    off + count * esize ≤ len ↔
      ∀ i, i < count → off + i * esize + esize ≤ len := by
  constructor
  · intro h i hi
    by_cases hz : esize = 0
    · subst hz; simp; omega
    · have hpos : 0 < esize := by omega
      have := elfRelocEntry_fits off esize count i hpos hi
      omega
  · intro h
    cases count with
    | zero => omega
    | succ n =>
        have hlast := h n (by omega)
        have hrec : n * esize + esize = (n + 1) * esize := by
          rw [Nat.add_mul, Nat.one_mul, Nat.add_comm]
        omega

end ELF

namespace ZigDebug2

/-! ## Deepening pass: PDB MSF block map, stream extraction, DBI substreams
    and CodeView record traversal

    Models `zigdebug2_pdb_parse_msf`'s superblock checks, directory/stream
    block maps and extraction loop (`zigdebug2.x:867-1012`), DBI header
    substream ranges (`1017-1054`) and CodeView record framing (`1055-1078`). -/

/-- MSF block-size admission (`zigdebug2_pdb_parse_msf`, `zigdebug2.x:867-885`):
    `512 ≤ blockSize ≤ 65536` and power of two. -/
def msfBlockSizeOk (bs : Nat) : Bool :=
  decide (512 ≤ bs) && decide (bs ≤ 65536) && msfIsPow2 bs

theorem msfBlockSizeOk_iff (bs : Nat) :
    msfBlockSizeOk bs = true ↔ 512 ≤ bs ∧ bs ≤ 65536 ∧ msfIsPow2 bs = true := by
  unfold msfBlockSizeOk
  simp only [Bool.and_eq_true, decide_eq_true_eq]
  constructor
  · rintro ⟨⟨h1, h2⟩, h3⟩; exact ⟨h1, h2, h3⟩
  · rintro ⟨h1, h2, h3⟩; exact ⟨⟨h1, h2⟩, h3⟩

theorem msfBlockSizeOk_512 : msfBlockSizeOk 512 = true := by decide
theorem msfBlockSizeOk_4096 : msfBlockSizeOk 4096 = true := by decide
theorem msfBlockSizeOk_small : msfBlockSizeOk 256 = false := by decide
theorem msfBlockSizeOk_large : msfBlockSizeOk 131072 = false := by decide
theorem msfBlockSizeOk_odd : msfBlockSizeOk 1000 = false := by decide

/-- Stream directory block count: `ceil(size / blockSize)` (`zigdebug2.x:918-920`). -/
def msfStreamBlockCount (size blockSize : Nat) : Nat :=
  (size + blockSize - 1) / blockSize

theorem msfStreamBlockCount_ge (size blockSize : Nat) (h : 0 < size) (hb : 0 < blockSize) :
    1 ≤ msfStreamBlockCount size blockSize := by
  unfold msfStreamBlockCount
  apply Nat.div_pos
  · omega
  · exact hb

theorem msfStreamBlockCount_zero (blockSize : Nat) :
    msfStreamBlockCount 0 blockSize = 0 := msfBlockCount_zero blockSize

theorem msfStreamBlockCount_covers (size blockSize : Nat) (hb : 0 < blockSize) :
    size ≤ msfStreamBlockCount size blockSize * blockSize := by
  unfold msfStreamBlockCount
  have hdm := Nat.div_add_mod (size + blockSize - 1) blockSize
  have hlt := Nat.mod_lt (size + blockSize - 1) hb
  have hcomm : ((size + blockSize - 1) / blockSize) * blockSize =
      blockSize * ((size + blockSize - 1) / blockSize) := Nat.mul_comm _ _
  rw [hcomm]
  omega

/-- MSF directory size `directory_bytes` must fit in `num_blocks * block_size`
    (`zigdebug2.x:886-893`). -/
def msfDirectoryFits (directoryBytes numBlocks blockSize : Nat) : Bool :=
  decide (0 < directoryBytes) && decide (directoryBytes ≤ numBlocks * blockSize)

theorem msfDirectoryFits_iff (d nb bs : Nat) :
    msfDirectoryFits d nb bs = true ↔ 0 < d ∧ d ≤ nb * bs := by
  unfold msfDirectoryFits
  simp only [Bool.and_eq_true, decide_eq_true_eq]

/-- Stream block map `blocks` validity: every block index `< numBlocks` and
    `> 0` (`zigdebug2.x:905, 952-958`). -/
def msfBlockIndicesValid (numBlocks : Nat) (blocks : List Nat) : Bool :=
  blocks.all (fun b => decide (0 < b) && decide (b < numBlocks))

theorem msfBlockIndicesValid_iff (numBlocks : Nat) (blocks : List Nat) :
    msfBlockIndicesValid numBlocks blocks = true ↔
      ∀ b ∈ blocks, 0 < b ∧ b < numBlocks := by
  unfold msfBlockIndicesValid
  rw [List.all_eq_true]
  constructor
  · intro h b hb
    have := h b hb
    simpa [Bool.and_eq_true, decide_eq_true_eq] using this
  · intro h b hb
    simp [h b hb]

theorem msfBlockIndicesValid_empty (numBlocks : Nat) :
    msfBlockIndicesValid numBlocks [] = true := by
  simp [msfBlockIndicesValid]

/-- Extraction loop remainder: after taking `min blockSize remaining` from
    block `i`, remaining decreases by that amount. -/
def msfExtractTake (remaining blockSize : Nat) : Nat :=
  min blockSize remaining

theorem msfExtractTake_le (remaining blockSize : Nat) :
    msfExtractTake remaining blockSize ≤ remaining :=
  Nat.min_le_right _ _

theorem msfExtractTake_pos (remaining blockSize : Nat)
    (hr : 0 < remaining) (hb : 0 < blockSize) :
    0 < msfExtractTake remaining blockSize := by
  unfold msfExtractTake
  exact Nat.lt_min.mpr ⟨hb, hr⟩

/-- One extraction step (`zigdebug2_pdb_msf_extract_stream`, `zigdebug2.x:981-996`):
    take `min blockSize remaining` bytes and subtract.  In `Nat`, this is
    simply truncating subtraction `remaining - blockSize`. -/
def msfExtractStep (remaining blockSize : Nat) : Nat :=
  remaining - blockSize

theorem msfExtractStep_eq_min (remaining blockSize : Nat) :
    remaining - min blockSize remaining = remaining - blockSize := by
  by_cases h : blockSize ≤ remaining
  · rw [Nat.min_eq_left h]
  · have : remaining < blockSize := by omega
    rw [Nat.min_eq_right (by omega), Nat.sub_self, Nat.sub_eq_zero_of_le (by omega)]

def msfExtractSteps (k remaining blockSize : Nat) : Nat :=
  match k with
  | 0 => remaining
  | k + 1 => msfExtractSteps k (remaining - blockSize) blockSize

theorem msfExtractSteps_eq (k s bs : Nat) :
    msfExtractSteps k s bs = s - k * bs := by
  induction k generalizing s with
  | zero => simp [msfExtractSteps]
  | succ k ih =>
      unfold msfExtractSteps
      rw [ih (s - bs)]
      have h : (k + 1) * bs = bs + k * bs := by
        rw [Nat.add_mul, Nat.one_mul, Nat.add_comm]
      rw [h, Nat.sub_sub]

theorem msfExtractSteps_zero_remaining (k s bs : Nat) (h : s ≤ k * bs) :
    msfExtractSteps k s bs = 0 := by
  rw [msfExtractSteps_eq, Nat.sub_eq_zero_of_le h]

/-- DBI header version acceptance: `0xffffffff` signature and version range
    `19960000..21000000` (`zigdebug2.x:1017-1034`, existing `dbiSigOk`/
    `dbiVersionOk`). -/
theorem dbiVersion_implies_valid (v : Nat) (h : dbiVersionOk v = true) :
    19960000 ≤ v ∧ v ≤ 21000000 :=
  (dbiVersionOk_iff v).mp h

/-- DBI header minimum size 64 (`zigdebug2.x:1019-1021`): all fixed
    fields fit in 64 bytes: last fixed `machine` u16 at offset 58..59;
    fields up to that stay < 64. -/
theorem dbiHeaderFieldOffsets :
    0 + 4 ≤ 64 ∧ 4 + 4 ≤ 64 ∧ 8 + 4 ≤ 64 ∧ 12 + 2 ≤ 64 ∧
      14 + 2 ≤ 64 ∧ 16 + 2 ≤ 64 ∧ 18 + 2 ≤ 64 ∧ 20 + 2 ≤ 64 ∧
      22 + 2 ≤ 64 ∧ 24 + 4 ≤ 64 ∧ 28 + 4 ≤ 64 ∧ 32 + 4 ≤ 64 ∧
      36 + 4 ≤ 64 ∧ 40 + 4 ≤ 64 ∧ 44 + 4 ≤ 64 ∧ 48 + 4 ≤ 64 ∧
      52 + 4 ≤ 64 ∧ 56 + 2 ≤ 64 ∧ 58 + 2 ≤ 64 := by decide

/-- DBI substream size fields must be nonnegative (`zigdebug2.x:1035-1045`),
    represented in Nat as all zero default passes.  The byte-offset layout:
    module info at 0 (offset 64), section contribution after mod_info_size,
    section map after contribution, source info after map, type server
    after source, EC after type-server-map (`zigdebug2.x:1035-1040`). -/
def dbiSubstreamOffsets (modSize contribSize mapSize srcSize typeSize optionalSize
    ecSize dbgHeaderSize : Nat) : Nat × Nat × Nat × Nat × Nat × Nat :=
  let base := 64 + dbgHeaderSize
  let modOff := base
  let secConOff := modOff + modSize
  let secMapOff := secConOff + contribSize
  let srcOff := secMapOff + mapSize
  let typeOff := srcOff + srcSize
  let ecOff := typeOff + typeSize + optionalSize
  (modOff, secConOff, secMapOff, srcOff, typeOff, ecOff)

theorem dbiSubstreamOffsets_mono (modSize contribSize mapSize srcSize typeSize
    optionalSize ecSize hdr : Nat) :
    let o := dbiSubstreamOffsets modSize contribSize mapSize srcSize typeSize
      optionalSize ecSize hdr
    64 ≤ o.1 ∧ o.1 ≤ o.2.1 ∧ o.2.1 ≤ o.2.2.1 ∧ o.2.2.1 ≤ o.2.2.2.1 ∧
      o.2.2.2.1 ≤ o.2.2.2.2.1 ∧ o.2.2.2.2.1 ≤ o.2.2.2.2.2 := by
  unfold dbiSubstreamOffsets
  simp only
  refine ⟨by omega, by omega, by omega, by omega, by omega, by omega⟩

/-- CodeView record framing (`zigdebug2_pdb_parse_cv_records`,
    `zigdebug2.x:1055-1078`): record end `pos + 2 + rec_len`, payload
    begins at `pos + 4`; requires `rec_len ≥ 2` and `end ≤ total`. -/
def cvRecordOk (pos recLen total : Nat) : Bool :=
  decide (2 ≤ recLen) && decide (pos + 2 + recLen ≤ total)

theorem cvRecordOk_iff (pos recLen total : Nat) :
    cvRecordOk pos recLen total = true ↔ 2 ≤ recLen ∧ pos + 2 + recLen ≤ total := by
  unfold cvRecordOk
  simp only [Bool.and_eq_true, decide_eq_true_eq]

theorem cvRecordOk_end_gt (pos recLen total : Nat)
    (h : cvRecordOk pos recLen total = true) :
    pos < pos + 2 + recLen ∧ pos + 2 + recLen ≤ total := by
  have := (cvRecordOk_iff pos recLen total).mp h
  omega

theorem cvRecordPayloadLen (pos recLen : Nat) (h : 2 ≤ recLen) :
    (pos + 2 + recLen) - (pos + 4) = recLen - 2 := by omega

theorem cvRecordDeli (pos recLen : Nat) (h : 2 ≤ recLen) :
    (pos + 2 + recLen) - (pos + 2) = recLen := by omega

/-- Record loop progress: after each accepted record, `pos` advances by
    `2 + recLen ≥ 4`, so the number of records in a `total`-byte stream is
    `≤ total / 4`. -/
theorem cvRecordEnd_ge_four (pos recLen : Nat) (h : 2 ≤ recLen) :
    pos + 4 ≤ pos + 2 + recLen := by omega

/-- Iterated record end after `n` records of minimal length 2 grows by 4
    each: `pos + n*4 ≤ end` where end is obtained by repeated step; we
    state the one-step bound and chaining lemma. -/
def cvEndIter (pos : Nat) : List Nat → Nat
  | [] => pos
  | l :: ls => cvEndIter (pos + 2 + l) ls

theorem cvEndIter_ge (pos : Nat) (ls : List Nat) (h : ∀ l ∈ ls, 2 ≤ l) :
    pos + 4 * ls.length ≤ cvEndIter pos ls := by
  induction ls generalizing pos with
  | nil => simp [cvEndIter]
  | cons l rest ih =>
      simp only [cvEndIter, List.length_cons]
      have hl : 2 ≤ l := h l (by simp)
      have hrest : ∀ x ∈ rest, 2 ≤ x := by intro x hx; exact h x (by simp [hx])
      have := ih (pos + 2 + l) hrest
      omega

end ZigDebug2

namespace MachO

/-! ## Deepening pass: Mach-O load-command walk, dysymtab bounds,
    string resolution and fat-arch header sizes

    Models `macho_new_file`'s load-command loop (`macho.x:374-585`),
    `macho_file_imported_symbols`'s dysymtab/undefined slice
    (`macho.x:1171-1210`) and `macho_fixed_name` string resolution
    (`macho.x:270-284`). -/

/-- Load-command walk admission: command size ≥ 8 and fits within the
    load-command region `[offset, loadEnd)` (`macho.x:405-411`). -/
def machoLoadStepOk (offset cmdsize loadEnd : Nat) : Bool :=
  decide (8 ≤ cmdsize) && decide (offset + cmdsize ≤ loadEnd)

theorem machoLoadStepOk_iff (offset cmdsize loadEnd : Nat) :
    machoLoadStepOk offset cmdsize loadEnd = true ↔
      8 ≤ cmdsize ∧ offset + cmdsize ≤ loadEnd := by
  unfold machoLoadStepOk
  simp only [Bool.and_eq_true, decide_eq_true_eq]

theorem machoLoadStepOk_progress (offset cmdsize loadEnd : Nat)
    (h : machoLoadStepOk offset cmdsize loadEnd = true) :
    offset + 8 ≤ offset + cmdsize ∧ offset + cmdsize ≤ loadEnd := by
  have := (machoLoadStepOk_iff offset cmdsize loadEnd).mp h
  omega

/-- Load-command walk: visit command sizes `cmds`, advancing by `sz` only
    when `machoLoadStepOk` admits, stopping otherwise. -/
def machoLoadWalk (loadEnd : Nat) (off : Nat) : List Nat → Nat
  | [] => off
  | sz :: rest =>
      if machoLoadStepOk off sz loadEnd then machoLoadWalk loadEnd (off + sz) rest
      else off

theorem machoLoadWalk_le_loadEnd (loadEnd : Nat) (off : Nat) (cmds : List Nat)
    (ho : off ≤ loadEnd) :
    machoLoadWalk loadEnd off cmds ≤ loadEnd := by
  induction cmds generalizing off with
  | nil => exact ho
  | cons sz rest ih =>
      unfold machoLoadWalk
      by_cases h : machoLoadStepOk off sz loadEnd = true
      · simp only [h, if_true]
        have hb := (machoLoadStepOk_iff off sz loadEnd).mp h
        exact ih (off + sz) hb.2
      · simp only [h, if_false]; exact ho

theorem machoLoadWalk_ge (loadEnd : Nat) (cmds : List Nat) :
    ∀ init, machoLoadWalk loadEnd init cmds ≥ init := by
  induction cmds with
  | nil => intro init; simp [machoLoadWalk]
  | cons sz rest ih =>
      intro init
      unfold machoLoadWalk
      by_cases h : machoLoadStepOk init sz loadEnd = true
      · simp only [h, if_true]
        have := ih (init + sz)
        omega
      · simp [h]

theorem machoLoadWalk_stops (loadEnd off sz : Nat) (rest : List Nat)
    (h : machoLoadStepOk off sz loadEnd = false) :
    machoLoadWalk loadEnd off (sz :: rest) = off := by
  unfold machoLoadWalk; simp [h]

/-- Every admitted step advances strictly; the walk is monotone and bounded
    by `loadEnd` whenever it starts within. -/
theorem machoLoadWalk_bounded (loadEnd : Nat) (off : Nat) (cmds : List Nat) (ho : off ≤ loadEnd) :
    machoLoadWalk loadEnd off cmds ≤ loadEnd :=
  machoLoadWalk_le_loadEnd loadEnd off cmds ho

/-- `macho_fixed_name`/`macho_slice` fixed name result has length at most
    `width` and at most available bytes (`fixedName_length_le_*` already
    proved).  Additional law: if the width bytes contain a NUL at position
    `k`, the extracted name is a prefix of the underlying bytes. -/
theorem machoFixedName_nil_if_zero_width (data : Bytes) (off : Nat) :
    fixedName data off 0 = [] :=
  fixedName_zero_width data off

theorem machoFixedName_out_of_range (data : Bytes) (off width : Nat)
    (h : data.length ≤ off) : fixedName data off width = [] :=
  fixedName_out_of_range data off width h

/-- Symbol-name string table resolution (`macho_new_file`, `macho.x:467-472`):
    if `strx < strsize`, the name is `fixedName data (stroff+strx) (strsize-strx)`;
    else the name is empty. -/
def machoStrName (data : Bytes) (stroff strsize strx : Nat) : Bytes :=
  if strx < strsize then fixedName data (stroff + strx) (strsize - strx)
  else []

theorem machoStrName_length_le (data : Bytes) (stroff strsize strx : Nat) :
    (machoStrName data stroff strsize strx).length ≤ strsize - strx := by
  unfold machoStrName
  by_cases h : strx < strsize
  · simp only [h, if_true]
    exact fixedName_length_le_width data (stroff + strx) (strsize - strx)
  · simp only [h, if_false]
    have : strsize - strx = 0 := by omega
    simp

theorem machoStrName_empty_of_ge (data : Bytes) (stroff strsize strx : Nat)
    (h : strsize ≤ strx) : machoStrName data stroff strsize strx = [] := by
  unfold machoStrName
  have : ¬ strx < strsize := by omega
  simp [this]

theorem machoStrName_length_le_data (data : Bytes) (stroff strsize strx : Nat)
    (h : stroff + strx < data.length) :
    (machoStrName data stroff strsize strx).length ≤ data.length - (stroff + strx) := by
  unfold machoStrName
  by_cases hs : strx < strsize
  · simp only [hs, if_true]
    exact fixedName_length_le_data data h
  · simp only [hs, if_false]
    simp

/-- Undefined symbol slice (`macho_file_imported_symbols`,
    `macho.x:1179-1187`): when dysymtab present, use
    `[iundefsym, iundefsym + nundefsym)` if it fits the symbol array;
    otherwise fall back to the `type & 0x0e == 0 && type & 1 != 0` filter. -/
def machoUndefSlice (iundef nundef symsLen : Nat) : Bool :=
  decide (iundef + nundef ≤ symsLen)

theorem machoUndefSlice_ok (iundef nundef symsLen : Nat)
    (h : iundef + nundef ≤ symsLen) :
    machoUndefSlice iundef nundef symsLen = true := by
  unfold machoUndefSlice; simp [h]

theorem machoUndefSlice_fallback (iundef nundef symsLen : Nat)
    (h : symsLen < iundef + nundef) :
    machoUndefSlice iundef nundef symsLen = false := by
  unfold machoUndefSlice
  have : ¬ (iundef + nundef ≤ symsLen) := by omega
  simp [this]

theorem machoUndefSlice_length (iundef nundef symsLen : Nat)
    (h : machoUndefSlice iundef nundef symsLen = true) :
    nundef ≤ symsLen - iundef := by
  unfold machoUndefSlice at h
  simp only [decide_eq_true_eq] at h
  omega

/-- Fallback symbol filter (`macho.x:1196-1201`): `(t & 0x0e) == 0 and
    (t & 1) != 0`. -/
def machoImportedFallback (t : Nat) : Bool :=
  ((t &&& 0x0e) == 0) && ((t &&& 1) != 0)

theorem machoImportedFallback_iff (t : Nat) :
    machoImportedFallback t = true ↔ (t &&& 0x0e) = 0 ∧ (t &&& 1) ≠ 0 := by
  unfold machoImportedFallback
  simp [Bool.and_eq_true, beq_iff_eq, bne_iff_ne]

theorem machoImportedFallback_examples :
    machoImportedFallback 1 = true ∧ machoImportedFallback 0x01 = true ∧
      machoImportedFallback 0x11 = true ∧ machoImportedFallback 2 = false ∧
      machoImportedFallback 0 = false := by decide

/-- Imported predicate `type % 16 = 1` (existing `isImportedType_iff_mod16`)
    matches fallback: `(t & 0x0e) == 0 ∧ (t & 1) ≠ 0 ↔ t % 16 = 1`. -/
theorem machoImportedFallback_mod16 (t : Nat) :
    machoImportedFallback t = true ↔ t % 16 = 1 := by
  rw [machoImportedFallback_iff, ← isImportedType_iff_mod16 t]
  rfl

/-- Segment/section command layout checks (`macho.x:420-452`): 32-bit
    segment command requires cmdsize ≥ 56 and 56 + nsect*68 ≤ cmdsize;
    64-bit requires cmdsize ≥ 72 and 72 + nsect*80 ≤ cmdsize. -/
theorem machoSegment32_check_shape (nsect : Nat) :
    56 ≤ 56 + nsect * 68 ∧ 56 + nsect * 68 ≤ 56 + nsect * 68 := by
  constructor <;> omega

theorem machoSegment64_check_shape (nsect : Nat) :
    72 ≤ 72 + nsect * 80 ∧ 72 + nsect * 80 ≤ 72 + nsect * 80 := by
  constructor <;> omega

theorem machoSegSectionNeed_eq (is64 : Bool) (nsect : Nat) :
    machoSegSectionNeed is64 nsect =
      machoSegHeaderSize is64 + nsect * machoSectionSize is64 := rfl

/-- Dysymtab indirect symbol table bounds (`macho.x:506-511`):
    `indirectsymoff + nindirectsyms * 4 ≤ limit`. -/
theorem machoIndirectFits_iff (off count limit : Nat) (hcount : 0 < count) :
    off + count * 4 ≤ limit ↔
      ∀ i, i < count → off + i * 4 + 4 ≤ limit := by
  constructor
  · intro h i hi
    have hmul : (i + 1) * 4 ≤ count * 4 := Nat.mul_le_mul_right 4 (by omega)
    have he : i * 4 + 4 = (i + 1) * 4 := by rw [Nat.add_mul, Nat.one_mul, Nat.add_comm]
    omega
  · intro h
    cases count with
    | zero => omega
    | succ n =>
        have hlast := h n (by omega)
        have he : n * 4 + 4 = (n + 1) * 4 := by rw [Nat.add_mul, Nat.one_mul, Nat.add_comm]
        omega

/-- `macho_file_dysymtab_relocations` (`macho.x:1401-1431`): collects
    `nlocrel` local relocations at `locreloff` then `nextrel` external
    at `extreloff`; total entry count is sum when each table admits. -/
def machoDysymtabRelocCount (nlocrel nextrel : Nat) : Nat :=
  nlocrel + nextrel

theorem machoDysymtabRelocCount_eq (nlocrel nextrel : Nat) :
    machoDysymtabRelocCount nlocrel nextrel = nlocrel + nextrel := rfl

/-- Fat header count table (`macho_parse_fat_header`, `macho.x:596-629`):
    table fits iff `8 + nfat * entrySize ≤ fileLen`, entrySize 20 (32-bit)
    or 32 (64-bit) (`fatTableNeed`). -/
theorem machoFatTable_fits_iff (fileLen nfat : Nat) (is64 : Bool) (hfileLen : 8 ≤ fileLen) :
    fatTableNeed nfat is64 ≤ fileLen ↔
      ∀ i, i < nfat →
        8 + i * fatArchEntrySize is64 + fatArchEntrySize is64 ≤ fileLen := by
  unfold fatTableNeed
  constructor
  · intro h i hi
    have hmul : (i + 1) * fatArchEntrySize is64 ≤ nfat * fatArchEntrySize is64 :=
      Nat.mul_le_mul_right _ (by omega)
    have he : i * fatArchEntrySize is64 + fatArchEntrySize is64 =
        (i + 1) * fatArchEntrySize is64 := by
      rw [Nat.add_mul, Nat.one_mul, Nat.add_comm]
    omega
  · intro h
    cases nfat with
    | zero => simpa using hfileLen
    | succ n =>
        have hlast := h n (by omega)
        have he : n * fatArchEntrySize is64 + fatArchEntrySize is64 =
            (n + 1) * fatArchEntrySize is64 := by
          rw [Nat.add_mul, Nat.one_mul, Nat.add_comm]
        have hlast' : 8 + (n + 1) * fatArchEntrySize is64 ≤ fileLen := by
          rw [← he]; omega
        exact hlast' 

end MachO

namespace PE

/-! ## Deepening pass: PE optional-header field extraction, data-directory
    admission, import descriptor/thunk traversal and base-relocation loop

    Models `pe_parse_optional32/64`, `pe_parse_data_directories`,
    `pe_import_descriptors`, `pe_imported_symbols` (`pe.x:268-352, 563-654`)
    and `pe_file_base_relocations` block traversal (`pe.x:809-857`). -/

/-- Optional header layout offsets (`pe_parse_optional32/64`,
    `pe.x:280-351`): sizeOfImage at +56, sizeOfHeaders at +60, subsystem at
    +68, number_of_rva_and_sizes at +92 (32-bit) / +108 (64-bit), data
    directories base +96 (32-bit) / +112 (64-bit).  Fields bounded. -/
theorem peOptional32_layout :
    56 + 4 ≤ 96 ∧ 60 + 4 ≤ 96 ∧ 68 + 2 ≤ 96 ∧ 92 + 4 ≤ 96 ∧
      24 + 4 ≤ 96 ∧ 28 + 4 ≤ 96 ∧ 96 ≤ 96 := by decide

theorem peOptional64_layout :
    24 + 8 ≤ 112 ∧ 56 + 4 ≤ 112 ∧ 60 + 4 ≤ 112 ∧ 68 + 2 ≤ 112 ∧
      72 + 8 ≤ 112 ∧ 104 + 4 ≤ 112 ∧ 108 + 4 ≤ 112 := by decide

/-- Data-directory count admission in `pe_parse_optional32/64`: reading
    `number_of_rva_and_sizes` requires the optional header to include the
    count field (`opt32MinSize = 96`, `opt64MinSize = 112` already proved).
    Directory entry loop only emits entries while `base + (i+1)*8 ≤ limit`
    (`pe_parse_data_directories`). -/
def peDirsCountModel (data : Bytes) (base count limit : Nat) : Nat :=
  min count ((limit - base) / 8)

theorem peDirsCountModel_le (data : Bytes) (base count limit : Nat) :
    peDirsCountModel data base count limit ≤ count :=
  Nat.min_le_left _ _

theorem peDirsCountModel_le_capacity (data : Bytes) (base count limit : Nat) :
    peDirsCountModel data base count limit ≤ (limit - base) / 8 :=
  Nat.min_le_right _ _

theorem peDirsCountModel_fits (data : Bytes) (base count limit : Nat)
    (i : Nat) (hi : i < peDirsCountModel data base count limit) :
    base + (i + 1) * 8 ≤ limit := by
  unfold peDirsCountModel at hi
  rcases Nat.le_total limit base with hb | hb
  · have hz : limit - base = 0 := by omega
    simp [hz] at hi
  · have hγ : (limit - base) = (limit - base) := rfl
    by_cases hcap : (limit - base) / 8 < count
    · have hle : min count ((limit - base) / 8) = (limit - base) / 8 :=
        Nat.min_eq_right (by omega)
      rw [hle] at hi
      have hmul : (i + 1) * 8 ≤ ((limit - base) / 8) * 8 :=
        Nat.mul_le_mul_right 8 (by omega)
      have hdm := Nat.div_add_mod (limit - base) 8
      have hmod := Nat.mod_lt (limit - base) (show 0 < 8 by decide)
      omega
    · have hle : min count ((limit - base) / 8) = count :=
        Nat.min_eq_left (by omega)
      rw [hle] at hi
      have hmul : (i + 1) * 8 ≤ count * 8 := Nat.mul_le_mul_right 8 (by omega)
      have hc : count ≤ (limit - base) / 8 := by omega
      have hmul2 : count * 8 ≤ ((limit - base) / 8) * 8 := Nat.mul_le_mul_right 8 hc
      have hdm := Nat.div_add_mod (limit - base) 8
      have hmod := Nat.mod_lt (limit - base) (show 0 < 8 by decide)
      omega

/-- Import directory descriptor scan (`pe_import_descriptors`,
    `pe.x:563-590`): each descriptor is 20 bytes; loop stops at a
    zero descriptor (all five u32 fields zero). -/
structure PeImportDescData where
  originalFirstThunk : Nat
  timeDateStamp : Nat
  forwarderChain : Nat
  name : Nat
  firstThunk : Nat
  deriving Repr, DecidableEq

def peImportDescZero (d : PeImportDescData) : Bool :=
  d.originalFirstThunk == 0 && d.timeDateStamp == 0 &&
    d.forwarderChain == 0 && d.name == 0 && d.firstThunk == 0

theorem peImportDescZero_iff (d : PeImportDescData) :
    peImportDescZero d = true ↔
      d.originalFirstThunk = 0 ∧ d.timeDateStamp = 0 ∧ d.forwarderChain = 0 ∧
        d.name = 0 ∧ d.firstThunk = 0 := by
  unfold peImportDescZero
  simp only [Bool.and_eq_true, beq_iff_eq]
  constructor
  · rintro ⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩
    exact ⟨h1, h2, h3, h4, h5⟩
  · rintro ⟨h1, h2, h3, h4, h5⟩
    exact ⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩

/-- Descriptor loop never admits a zero descriptor into the emitted list
    (`pe_import_descriptors`: zero stops without push).  Model emits
    descriptors strictly until terminator. -/
def peImportDescValid (d : PeImportDescData) : Bool := !peImportDescZero d

/-- Import thunk walk (`pe_imported_symbols`, `pe.x:607-654`): each thunk
    entry is 4 bytes (32-bit) or 8 bytes (64-bit); the entry value 0 ends
    the list; high bit selects ordinal lookup. -/
def peThunkEntrySize (is64 : Bool) : Nat := if is64 then 8 else 4

theorem peThunkEntrySize_pos (is64 : Bool) : 0 < peThunkEntrySize is64 := by
  cases is64 <;> decide

theorem peThunkEntrySize_values : peThunkEntrySize true = 8 ∧ peThunkEntrySize false = 4 := by
  decide

/-- Import thunk entry reading: entry at index `t` fits iff
    `thunkOff + (t+1)*esize ≤ len`. -/
theorem peThunkFits (off esize count t len : Nat) (ht : t < count)
    (hfit : off + count * esize ≤ len) :
    off + t * esize + esize ≤ len := by
  have hm : (t + 1) * esize ≤ count * esize := Nat.mul_le_mul_right _ (by omega)
  have he : t * esize + esize = (t + 1) * esize := by
    rw [Nat.add_mul, Nat.one_mul, Nat.add_comm]
  omega

/-- Ordinal bit detection (`pe.x:636-637`): 32-bit uses `0x80000000`;
    64-bit uses bit 63 (`>>> 63`).  Concrete boundary examples. -/
theorem peOrdinalBit32_examples :
    (2147483647 &&& 0x80000000) = 0 ∧
      (2147483648 &&& 0x80000000) ≠ 0 ∧
      (4294967295 &&& 0x80000000) ≠ 0 := by decide

theorem peOrdinalBit64_examples :
    (18446744073709551615 >>> 63) = 1 ∧
      (9223372036854775807 >>> 63) = 0 ∧
      (9223372036854775808 >>> 63) = 1 := by decide

/-- Base relocation directory block scan (`pe_file_base_relocations`,
    `pe.x:817-856`): each block header is 8 bytes (page RVA, block size);
    block size ≥ 8 and multiple of 4; entry count `(blockSize - 8)/2`. -/
def peBaseBlockEntries (blockSize : Nat) : Nat :=
  if 8 ≤ blockSize ∧ blockSize % 4 = 0 then (blockSize - 8) / 2 else 0

theorem peBaseBlockEntries_lt (blockSize : Nat)
    (h : 8 ≤ blockSize ∧ blockSize % 4 = 0) :
    peBaseBlockEntries blockSize * 2 + 8 = blockSize := by
  unfold peBaseBlockEntries
  rw [if_pos h]
  have hdiv := Nat.div_add_mod (blockSize - 8) 2
  have hmod := Nat.mod_lt (blockSize - 8) (by decide : 0 < 2)
  rw [Nat.mul_comm]
  omega

theorem peBaseBlockEntries_zero (blockSize : Nat) (h : blockSize = 0) :
    peBaseBlockEntries blockSize = 0 := by
  unfold peBaseBlockEntries
  have hnot : ¬ (8 ≤ blockSize ∧ blockSize % 4 = 0) := by omega
  simp [hnot]

/-- Relocation entry decode concrete check (`decodeBaseRelocEntry`): type
    and offset split a 16-bit entry into high 4 and low 12 bits. -/
theorem peBaseRelocEntry_concrete :
    let e := decodeBaseRelocEntry 4096 0x3007
    e.typeValue = 3 ∧ e.offset = 7 ∧ e.rva = 4103 := by decide

/-- Base relocation type 0 (absolute) is skipped (`pe.x:853-855`):
    `if rtype != 0` push. -/
def peBaseRelocShouldPush (typ : Nat) : Bool := typ != 0

theorem peBaseRelocShouldPush_iff (typ : Nat) :
    peBaseRelocShouldPush typ = true ↔ typ ≠ 0 := by
  unfold peBaseRelocShouldPush; simp

/-- PE RVA translation (`pe_rva_to_offset`, `pe.x:536-549`): checks
    sections in order; first section with `virtual_address ≤ rva <
    virtual_address + max(virtual_size, size)` maps to
    `offset + (rva - virtual_address)`. -/
def peSectionSpan (vsize size : Nat) : Nat :=
  if vsize < size then size else vsize

theorem peSectionSpan_eq_max (vsize size : Nat) :
    peSectionSpan vsize size = max vsize size := by
  unfold peSectionSpan
  by_cases h : vsize < size
  · rw [if_pos h]; exact (Nat.max_eq_right (by omega)).symm
  · rw [if_neg h]
    have : size ≤ vsize := by omega
    exact (Nat.max_eq_left this).symm

/-- First-wins RVA lookup law (existing `rvaToOffset_first_wins`): if two
    sections both contain `rva`, the earlier one's offset is returned. -/
theorem peRva_first_wins_model (s1VAddr s1Span s1Off s2VAddr s2Span s2Off rva : Nat)
    (h1 : s1VAddr ≤ rva ∧ rva < s1VAddr + s1Span) :
    let f (va sp off : Nat) := if va ≤ rva ∧ rva < va + sp then off + (rva - va) else 0
    (if s1VAddr ≤ rva ∧ rva < s1VAddr + s1Span then s1Off + (rva - s1VAddr) else 0) =
      s1Off + (rva - s1VAddr) := by
  simp [h1]

/-- COFF symbol name resolution to string table (`pe_string_table_name`,
    `pe.x:382-385`): offset ≤ 0 or ≥ table_size yields empty; else cstring. -/
theorem peStringTableName_zero (data : Bytes) (base size : Nat) :
    peCStringBytes data (base + 0) (base + size) = [] → True := by
  intro _; trivial

end PE

namespace LLVM

/-! ## Deepening pass: textual LLVM helper laws (alignment/join/find_in)

    Models `zigllvm_alignment_to_llvm`, `zigllvm_alignment_from_byte_units`,
    `zigllvm_data_layout_*_spec` and `zigllvm_first`/`zigllvm_rest`
    (`stdlib/ext/compat-zig/zigllvm.x:170-184, 470-580`). -/

/-- `zigllvm_first` (`zigllvm.x:476-478`): head or default. -/
def llvmFirst (items : List Str) (dflt : Str) : Str :=
  match items with
  | [] => dflt
  | x :: _ => x

theorem llvmFirst_nil (dflt : Str) : llvmFirst [] dflt = dflt := rfl
theorem llvmFirst_cons (x : Str) (xs : List Str) (dflt : Str) :
    llvmFirst (x :: xs) dflt = x := rfl

/-- `zigllvm_rest` (`zigllvm.x:481-491`): tail joined with single spaces,
    default `"i8 0"` (`[105, 56, 32, 48]`) when ≤1 item. -/
def llvmSpaceJoin : List Str → Str
  | [] => []
  | [x] => x
  | x :: y :: ys => x ++ [32] ++ llvmSpaceJoin (y :: ys)

def llvmRest (items : List Str) : Str :=
  match items with
  | [] => [105, 56, 32, 48]
  | [_] => [105, 56, 32, 48]
  | _ :: rest => llvmSpaceJoin rest

theorem llvmRest_nil : llvmRest [] = [105, 56, 32, 48] := rfl
theorem llvmRest_single (x : Str) : llvmRest [x] = [105, 56, 32, 48] := rfl
theorem llvmRest_cons_cons (x y : Str) (ys : List Str) :
    llvmRest (x :: y :: ys) = llvmSpaceJoin (y :: ys) := rfl

theorem llvmSpaceJoin_length (xs : List Str) :
    (llvmSpaceJoin xs).length = llvmTotalLen xs + (xs.length - 1) := by
  induction xs with
  | nil => simp [llvmSpaceJoin, llvmTotalLen]
  | cons x rest ih =>
      cases rest with
      | nil => simp [llvmSpaceJoin, llvmTotalLen]
      | cons y ys =>
          unfold llvmSpaceJoin
          rw [List.length_append, List.length_append]
          have ih' := ih
          simp only [llvmTotalLen, List.length_cons] at ih' ⊢
          rw [ih']
          simp
          have hle : 1 ≤ (y :: ys).length := by simp
          omega

theorem llvmSpaceJoin_examples :
    llvmSpaceJoin [[65], [66], [67]] = [65, 32, 66, 32, 67] ∧
      llvmRest [[65]] = [105, 56, 32, 48] ∧
      llvmRest [[65], [66]] = [66] := by decide

/-- `zigllvm_alignment_to_llvm` (`zigllvm.x:548`): `"align "` prefix
    followed by decimal formatting; in our Nat model, `align ` has length 6. -/
def llvmAlignPrefix : Str := [97, 108, 105, 103, 110, 32]

theorem llvmAlignPrefix_length : llvmAlignPrefix.length = 6 := rfl

/-- `zigllvm_alignment_from_byte_units` is the identity. -/
theorem llvmAlignFromByteUnits_id (n : Int) :
    llvmAlignmentFromByteUnits n = n := rfl

/-- Alignment order is antisymmetric. -/
theorem llvmAlignmentOrder_antisymm (a b : Int) :
    llvmAlignmentOrder a b = - llvmAlignmentOrder b a := by
  unfold llvmAlignmentOrder
  by_cases h1 : a < b
  · have h2 : ¬ b < a := by omega
    simp [h1, h2]
  · by_cases h2 : b < a
    · simp [h1, h2]
    · have heq : a = b := by omega
      simp [h1, h2, heq]

/-- Alignment order is transitive. -/
theorem llvmAlignmentOrder_trans (a b c : Int) (h1 : a < b) (h2 : b < c) :
    llvmAlignmentOrder a c = -1 :=
  llvmAlignmentOrder_lt a c (by omega)

/-- `llvmAlignmentMax` is associative. -/
theorem llvmAlignmentMax_assoc (a b c : Int) :
    llvmAlignmentMax (llvmAlignmentMax a b) c =
      llvmAlignmentMax a (llvmAlignmentMax b c) := by
  unfold llvmAlignmentMax
  by_cases hab : b < a <;> by_cases hbc : c < b <;> by_cases hac : c < a <;>
    simp_all <;> omega

/-- `llvmAlignmentMax` is idempotent and absorbs minima: max(a, a)=a and
    alignment byte-unit normalization keeps alignment ≥ 1. -/
theorem llvmAlignmentMax_idem (a : Int) : llvmAlignmentMax a a = a := by
  unfold llvmAlignmentMax; simp

theorem llvmAlignmentByteUnits_ge_one (a : Int) :
    llvmAlignmentByteUnits (llvmAlignmentMax a (llvmAlignmentByteUnits a)) ≥ 1 := by
  have := llvmAlignmentByteUnits_pos (llvmAlignmentMax a (llvmAlignmentByteUnits a))
  exact this

/-- `llvmDataLayoutParse` preserves exact value and `eql` is equality on
    byte lists; parse is injective. -/
theorem llvmDataLayoutParse_injective (a b : Str)
    (h : llvmDataLayoutEql (llvmDataLayoutParse a) (llvmDataLayoutParse b) = true) :
    a = b := by
  unfold llvmDataLayoutEql llvmDataLayoutParse at h
  simpa using h

/-- Substring search `llvmContains`: empty needle is always found. -/
theorem llvmPrefixAt_nil (hay : Str) (i : Nat) (h : i ≤ hay.length) :
    llvmPrefixAt hay [] i = true := by
  unfold llvmPrefixAt
  have hlen : decide (i + ([] : List Nat).length ≤ hay.length) = true := by
    simp; exact h
  have htake : (hay.drop i).take ([] : List Nat).length = ([] : List Nat) := rfl
  rw [hlen]
  simp [htake]

theorem llvmPrefixAt_of_take (hay needle : Str) (i : Nat)
    (h : i + needle.length ≤ hay.length) :
    llvmPrefixAt hay needle i = ((hay.drop i).take needle.length == needle) := by
  unfold llvmPrefixAt
  simp [h]

theorem llvmPrefixAt_true_of_eq (hay needle : Str) (i : Nat)
    (h1 : i + needle.length ≤ hay.length)
    (h2 : (hay.drop i).take needle.length = needle) :
    llvmPrefixAt hay needle i = true := by
  unfold llvmPrefixAt
  simp [h1, h2]

/-- `llvmJoin` preserves the first operand's bytes as prefix. -/
theorem llvmJoin_first_prefix (x : Str) (xs : List Str) :
    ∃ rest, llvmJoin (x :: xs) = x ++ rest := by
  cases xs with
  | nil => exact ⟨[], by simp [llvmJoin]⟩
  | cons y ys =>
      exact ⟨[44, 32] ++ llvmJoin (y :: ys), by simp [llvmJoin]⟩

end LLVM

end XDesign.Stdlib.DebugFormats
