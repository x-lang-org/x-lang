/-
  XDesign.Stdlib.CompatZigMoreM
  -----------------------------
  Additional Lean 4 contract models for pure bit-set helpers in the Zig
  collections compatibility module `stdlib/ext/compat-zig/zigcollapi.x`:

  * byte-backed bitset sizing/capacity/byte access/bit predicates and pure
    set/unset/toggle/all operations (`ZigCollMoreM`);
  * 63-bit integer bitset operations (`is_set`, `set`, `unset`, `toggle`,
    popcount loop, first/last-set scans, toggle-first, complemented masked
    value, union/intersect/difference/xor/subset/superset/set-all);
  * concrete examples and out-of-range contracts.

  Earlier Zig ledgers inspected: `StdlibZigAlg`, `StdlibCompatZigMoreA`
  through `CompatZigMoreL`, and `StdlibCompatZig*` supporting modules.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`, no `List.set`, no `split_ifs`.
-/
import Init

set_option linter.defProp false
set_option linter.unusedVariables false
set_option linter.unusedSimpArgs false

namespace XDesign.Stdlib.CompatZigMoreM

def strC (s : String) : List Nat := s.toList.map Char.toNat


namespace ZigCollMoreM

def gZcBitsetBytes (cap : Nat) : Nat :=
  if cap = 0 then 0 else (cap + 7) / 8

def gZcBitsetCapacity (bits : List Nat) : Nat := bits.length * 8

def gZcBitsetByte (bits : List Nat) (idx : Nat) : Nat :=
  match bits[idx]? with
  | some v => v % 256
  | none => 0

def gZcIsSet (bits : List Nat) (index : Nat) : Bool :=
  let bi := index / 8
  if bi ≥ bits.length then false
  else ((gZcBitsetByte bits bi) &&& (1 <<< (index % 8))) ≠ 0

def gZcUpdateByte (bits : List Nat) (target : Nat) (f : Nat → Nat) : List Nat :=
  match bits with
  | [] => []
  | b :: rest =>
      if target = 0 then (f b % 256) :: rest
      else b :: gZcUpdateByte rest (target - 1) f

def gZcSet (bits : List Nat) (index : Nat) : List Nat :=
  if index / 8 ≥ bits.length then bits
  else gZcUpdateByte bits (index / 8) (fun v => v ||| (1 <<< (index % 8)))

def gZcUnset (bits : List Nat) (index : Nat) : List Nat :=
  if index / 8 ≥ bits.length then bits
  else gZcUpdateByte bits (index / 8)
    (fun v => v - (v &&& (1 <<< (index % 8))))

def gZcToggle (bits : List Nat) (index : Nat) : List Nat :=
  if index / 8 ≥ bits.length then bits
  else gZcUpdateByte bits (index / 8) (fun v => v ^^^ (1 <<< (index % 8)))

def gZcSetAll (n : Nat) : List Nat := List.replicate n 255
def gZcUnsetAll (n : Nat) : List Nat := List.replicate n 0

def gZcToggleAll (bits : List Nat) : List Nat :=
  bits.map (fun v => (255 - (v % 256)) % 256)

def gZcIntIsSet (value index : Nat) : Bool :=
  if index ≥ 63 then false else (value &&& (1 <<< index)) ≠ 0

def gZcIntSet (value index : Nat) : Nat :=
  if index ≥ 63 then value else value ||| (1 <<< index)

def gZcIntUnset (value index : Nat) : Nat :=
  if index ≥ 63 then value
  else value - (value &&& (1 <<< index))

def gZcIntToggle (value index : Nat) : Nat :=
  if index ≥ 63 then value else value ^^^ (1 <<< index)

def gZcPopcountAux (fuel v : Nat) : Nat :=
  match fuel with
  | 0 => 0
  | f + 1 => if v = 0 then 0 else 1 + gZcPopcountAux f (v &&& (v - 1))

def gZcPopcount (v : Nat) : Nat := gZcPopcountAux (v + 1) v

def gZcFindFirstAux (v : Nat) : Nat → Nat → Option Nat
  | 0, _ => none
  | f + 1, i =>
      if i ≥ 63 then none
      else if (v &&& (1 <<< i)) ≠ 0 then some i
      else gZcFindFirstAux v f (i + 1)

def gZcFindFirst (v : Nat) : Option Nat :=
  if v = 0 then none else gZcFindFirstAux v 63 0

def gZcFindLastAux (v : Nat) : Nat → Nat → Option Nat
  | 0, _ => none
  | f + 1, j =>
      if j ≥ 63 then none
      else
        let bit := 62 - j
        if (v &&& (1 <<< bit)) ≠ 0 then some bit
        else gZcFindLastAux v f (j + 1)

def gZcFindLast (v : Nat) : Option Nat := gZcFindLastAux v 63 0

def gZcToggleFirst (v : Nat) : Nat :=
  match gZcFindFirst v with
  | none => v
  | some i => gZcIntUnset v i

def gZcMax63 : Nat := 9223372036854775807

def gZcIntComplement (value cap : Nat) : Nat :=
  let mask := if cap = 0 then 0
    else if cap ≥ 63 then gZcMax63
    else (1 <<< cap) - 1
  mask - (value &&& mask)

def gZcIntUnion (a b : Nat) : Nat := a ||| b
def gZcIntIntersect (a b : Nat) : Nat := a &&& b
def gZcIntDifference (a b : Nat) : Nat := a - (a &&& b)
def gZcIntXor (a b : Nat) : Nat := a ^^^ b
def gZcIntSubset (a b : Nat) : Bool := (a - (a &&& b)) = 0
def gZcIntSuperset (a b : Nat) : Bool := gZcIntSubset b a
def gZcIntSetAll (cap : Nat) : Nat :=
  if cap = 0 then 0
  else if cap ≥ 63 then gZcMax63
  else (1 <<< cap) - 1

theorem zigcollapi_bitset_bytes_examples :
    gZcBitsetBytes 0 = 0 ∧ gZcBitsetBytes 1 = 1 ∧
    gZcBitsetBytes 7 = 1 ∧ gZcBitsetBytes 8 = 1 ∧
    gZcBitsetBytes 9 = 2 ∧ gZcBitsetBytes 16 = 2 := by decide

theorem zigcollapi_bitset_capacity_contract (bits : List Nat) :
    gZcBitsetCapacity bits = bits.length * 8 := rfl

theorem zigcollapi_bitset_is_set_out_of_range (bits : List Nat) (index : Nat)
    (h : bits.length * 8 ≤ index) : gZcIsSet bits index = false := by
  unfold gZcIsSet
  have hbi : bits.length ≤ index / 8 := by omega
  simp [hbi]

theorem zigcollapi_bitset_examples :
    gZcBitsetByte [161, 2] 0 = 161 ∧
    gZcBitsetByte [161, 2] 5 = 0 ∧
    gZcIsSet [161] 0 = true ∧ gZcIsSet [161] 1 = false ∧
    gZcIsSet [161] 5 = true ∧ gZcIsSet [161] 7 = true ∧
    gZcIsSet [161] 8 = false ∧
    gZcSet [0] 0 = [1] ∧
    gZcSet [0] 1 = [2] ∧
    gZcSet [0] 7 = [128] ∧
    gZcSet [1] 0 = [1] ∧
    gZcUnset [255] 0 = [254] ∧
    gZcUnset [1] 1 = [1] ∧
    gZcToggle [0] 0 = [1] ∧
    gZcToggle [1] 0 = [0] ∧
    gZcToggleAll [0, 255, 161] = [255, 0, 94] ∧
    gZcSetAll 3 = [255, 255, 255] ∧
    gZcUnsetAll 3 = [0, 0, 0] ∧
    gZcSet [1, 2] 8 = [1, 3] ∧
    gZcSet [1, 2] 20 = [1, 2] := by decide

theorem zigcollapi_int_is_set_examples :
    gZcIntIsSet 13 0 = true ∧ gZcIntIsSet 13 1 = false ∧
    gZcIntIsSet 13 2 = true ∧ gZcIntIsSet 13 3 = true ∧
    gZcIntIsSet 13 4 = false ∧ gZcIntIsSet 13 63 = false ∧
    gZcIntSet 0 0 = 1 ∧ gZcIntSet 0 2 = 4 ∧
    gZcIntSet 13 1 = 15 ∧ gZcIntSet 13 63 = 13 ∧
    gZcIntUnset 13 0 = 12 ∧ gZcIntUnset 13 1 = 13 ∧
    gZcIntUnset 13 63 = 13 ∧
    gZcIntToggle 13 1 = 15 ∧ gZcIntToggle 13 0 = 12 ∧
    gZcIntToggle 13 63 = 13 := by decide

theorem zigcollapi_int_oob (value : Nat) (index : Nat) (h : 63 ≤ index) :
    gZcIntIsSet value index = false ∧
    gZcIntSet value index = value ∧
    gZcIntUnset value index = value ∧
    gZcIntToggle value index = value := by
  unfold gZcIntIsSet gZcIntSet gZcIntUnset gZcIntToggle
  simp [show index ≥ 63 by omega]

theorem zigcollapi_popcount_examples :
    gZcPopcount 0 = 0 ∧ gZcPopcount 1 = 1 ∧ gZcPopcount 13 = 3 ∧
    gZcPopcount 255 = 8 ∧ gZcPopcount 256 = 1 := by decide

theorem zigcollapi_find_first_examples :
    gZcFindFirst 0 = none ∧ gZcFindFirst 1 = some 0 ∧
    gZcFindFirst 8 = some 3 ∧ gZcFindFirst 13 = some 0 ∧
    gZcFindFirst (1 <<< 62) = some 62 ∧
    gZcFindFirst (1 <<< 63) = none := by decide

theorem zigcollapi_find_last_examples :
    gZcFindLast 0 = none ∧ gZcFindLast 1 = some 0 ∧
    gZcFindLast 8 = some 3 ∧ gZcFindLast 13 = some 3 ∧
    gZcFindLast (1 <<< 62) = some 62 ∧
    gZcFindLast (1 <<< 63) = none := by decide

theorem zigcollapi_toggle_first_examples :
    gZcToggleFirst 0 = 0 ∧ gZcToggleFirst 1 = 0 ∧
    gZcToggleFirst 8 = 0 ∧ gZcToggleFirst 13 = 12 := by decide

theorem zigcollapi_complement_examples :
    gZcIntComplement 0 8 = 255 ∧
    gZcIntComplement 15 8 = 240 ∧
    gZcIntComplement 255 8 = 0 ∧
    gZcIntComplement 5 0 = 0 ∧
    gZcIntComplement 0 64 = gZcMax63 ∧
    gZcIntComplement 1 64 = gZcMax63 - 1 := by decide

theorem zigcollapi_set_all_examples :
    gZcIntSetAll 0 = 0 ∧ gZcIntSetAll 4 = 15 ∧
    gZcIntSetAll 63 = gZcMax63 ∧ gZcIntSetAll 64 = gZcMax63 := by decide

theorem zigcollapi_int_set_algebra_examples :
    gZcIntUnion 12 10 = 14 ∧
    gZcIntIntersect 12 10 = 8 ∧
    gZcIntDifference 12 10 = 4 ∧
    gZcIntXor 12 10 = 6 ∧
    gZcIntSubset 8 10 = true ∧
    gZcIntSubset 12 10 = false ∧
    gZcIntSubset 10 10 = true ∧
    gZcIntSuperset 10 8 = true ∧
    gZcIntSuperset 10 12 = false := by decide

theorem zigcollapi_int_xor_comm (a b : Nat) :
    gZcIntXor a b = gZcIntXor b a := by
  unfold gZcIntXor
  exact Nat.xor_comm a b

end ZigCollMoreM

end XDesign.Stdlib.CompatZigMoreM
