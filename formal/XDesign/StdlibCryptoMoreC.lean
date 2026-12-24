/-
  XDesign.Stdlib.CryptoMoreC
  --------------------------
  Additional Lean 4 contract models for pure DER/ASN.1 byte helpers in
  `stdlib/ext/crypto/asn1.x`:

  * safe byte access (`asn1_u8`);
  * DER length octets and TLV marshaling (`asn1_append_length`,
    `asn1_marshal_tlv`, boolean/octet-string/null helpers);
  * base-128 high-tag-number decoding (`asn1_parse_base128`);
  * definite-length decoding (`asn1_parse_length`);
  * bit-string bit access (`asn1_bit_string_at`).

  Earlier ledgers inspected: `StdlibCrypto*`, `StdlibTLSSQLDebugMoreB`,
  `StdlibCoreDataMore`, and `StdlibTLSSQLUnicodeMore`.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`, no `List.set`, no `split_ifs`.
-/
import Init

set_option linter.defProp false
set_option linter.unusedVariables false
set_option linter.unusedSimpArgs false

namespace XDesign.Stdlib.CryptoMoreC

def strC (s : String) : List Nat := s.toList.map Char.toNat


namespace Asn1CoreMoreC

def gAsnU8 (data : List Nat) (offset : Nat) : Nat :=
  match data[offset]? with
  | some b => b % 256
  | none => 0

theorem asn1_u8_in_range (data : List Nat) (offset b : Nat)
    (h : data[offset]? = some b) : gAsnU8 data offset = b % 256 := by
  unfold gAsnU8
  rw [h]

theorem asn1_u8_out_of_range (data : List Nat) (offset : Nat)
    (h : data.length ≤ offset) : gAsnU8 data offset = 0 := by
  unfold gAsnU8
  rw [List.getElem?_eq_none h]

theorem asn1_u8_examples :
    gAsnU8 [1, 2, 3] 0 = 1 ∧ gAsnU8 [1, 2, 3] 2 = 3 ∧
    gAsnU8 [1, 2, 3] 3 = 0 ∧ gAsnU8 [] 0 = 0 ∧
    gAsnU8 [300] 0 = 44 := by decide

def gAsnLengthBytes (length : Nat) : List Nat :=
  if length < 128 then [length % 128]
  else if length < 256 then [129, length % 256]
  else [130, (length / 256) % 256, length % 256]

theorem asn1_length_bytes_short (length : Nat) (h : length < 128) :
    gAsnLengthBytes length = [length] := by
  unfold gAsnLengthBytes
  have hmod : length % 128 = length := Nat.mod_eq_of_lt h
  simp [h, hmod]

theorem asn1_length_bytes_medium (length : Nat) (h1 : 128 ≤ length) (h2 : length < 256) :
    gAsnLengthBytes length = [129, length] := by
  unfold gAsnLengthBytes
  have hnot : ¬ length < 128 := by omega
  have hmod : length % 256 = length := Nat.mod_eq_of_lt h2
  simp [hnot, h2, hmod]

theorem asn1_length_bytes_long (length : Nat) (h : 256 ≤ length) :
    gAsnLengthBytes length =
      [130, (length / 256) % 256, length % 256] := by
  unfold gAsnLengthBytes
  have h1 : ¬ length < 128 := by omega
  have h2 : ¬ length < 256 := by omega
  simp [h1, h2]

theorem asn1_length_bytes_examples :
    gAsnLengthBytes 0 = [0] ∧
    gAsnLengthBytes 127 = [127] ∧
    gAsnLengthBytes 128 = [129, 128] ∧
    gAsnLengthBytes 255 = [129, 255] ∧
    gAsnLengthBytes 256 = [130, 1, 0] ∧
    gAsnLengthBytes 300 = [130, 1, 44] ∧
    gAsnLengthBytes 65535 = [130, 255, 255] ∧
    gAsnLengthBytes 65536 = [130, 0, 0] := by decide

def gAsnMarshalTlv (tag : Nat) (content : List Nat) : List Nat :=
  (tag % 256) :: (gAsnLengthBytes content.length ++ content)

theorem asn1_marshal_tlv_tag_byte (tag : Nat) (content : List Nat) :
    (gAsnMarshalTlv tag content).head? = some (tag % 256) := rfl

theorem asn1_marshal_tlv_examples :
    gAsnMarshalTlv 5 [] = [5, 0] ∧
    gAsnMarshalTlv 2 [1, 2, 3] = [2, 3, 1, 2, 3] ∧
    gAsnMarshalTlv 300 [9] = [44, 1, 9] := by decide

def gAsnMarshalBool (flag : Bool) : List Nat :=
  gAsnMarshalTlv 1 (if flag then [255] else [0])

theorem asn1_marshal_boolean_contract :
    gAsnMarshalBool true = [1, 1, 255] ∧
    gAsnMarshalBool false = [1, 1, 0] := by decide

def gAsnMarshalOctetString (data : List Nat) : List Nat := gAsnMarshalTlv 4 data

theorem asn1_marshal_octet_string_contract (data : List Nat) :
    gAsnMarshalOctetString data =
      (4 :: (gAsnLengthBytes data.length ++ data)) := rfl

theorem asn1_marshal_octet_string_examples :
    gAsnMarshalOctetString [] = [4, 0] ∧
    gAsnMarshalOctetString [1, 2, 3] = [4, 3, 1, 2, 3] := by decide

def gAsnNullBytes : List Nat := [5, 0]

theorem asn1_null_bytes_contract : gAsnNullBytes = [5, 0] := rfl

def gAsnParseBase128Go (fuel : Nat) (data : List Nat) (pos count value : Nat) :
    Option (Nat × Nat) :=
  match fuel with
  | 0 => none
  | f + 1 =>
      if pos ≥ data.length ∨ count > 4 then none
      else
        let b := gAsnU8 data pos
        let value' := value * 128 + (b % 128)
        if b < 128 then some (value', pos + 1)
        else gAsnParseBase128Go f data (pos + 1) (count + 1) value'

def gAsnParseBase128 (data : List Nat) (offset : Nat) : Option (Nat × Nat) :=
  gAsnParseBase128Go 5 data offset 0 0

theorem asn1_parse_base128_examples :
    gAsnParseBase128 [] 0 = none ∧
    gAsnParseBase128 [127] 0 = some (127, 1) ∧
    gAsnParseBase128 [129, 0] 0 = some (128, 2) ∧
    gAsnParseBase128 [129, 1] 0 = some (129, 2) ∧
    gAsnParseBase128 [128, 1] 0 = some (1, 2) ∧
    gAsnParseBase128 [1, 2, 3] 2 = some (3, 3) ∧
    gAsnParseBase128 [1, 2, 3] 3 = none ∧
    gAsnParseBase128 [129, 129, 129, 129, 129, 1] 0 = none := by decide

theorem asn1_parse_base128_short (data : List Nat) (offset b : Nat)
    (hget : data[offset]? = some b) (hb : b < 128) :
    gAsnParseBase128 data offset = some (b % 128, offset + 1) := by
  unfold gAsnParseBase128 gAsnParseBase128Go
  have hlen : offset < data.length := by
    by_cases h : offset < data.length
    · exact h
    · have hn := List.getElem?_eq_none (by omega : data.length ≤ offset)
      rw [hn] at hget
      simp at hget
  have hpos : ¬ offset ≥ data.length := by omega
  have hb256 : b % 256 = b := Nat.mod_eq_of_lt (by omega)
  have hb128 : b % 256 < 128 := by omega
  simp [hpos, gAsnU8, hget, hb, hb128, hb256]

theorem asn1_parse_base128_overflow (data : List Nat) (offset : Nat)
    (h : data.length ≤ offset) : gAsnParseBase128 data offset = none := by
  unfold gAsnParseBase128 gAsnParseBase128Go
  simp [h]

def gAsnReadBE (data : List Nat) : Nat → Nat → Nat
  | _, 0 => 0
  | pos, k + 1 => gAsnReadBE data pos k * 256 + gAsnU8 data (pos + k)

def gAsnParseLength (data : List Nat) (offset : Nat) : Option (Nat × Nat) :=
  if offset ≥ data.length then none
  else
    let first := gAsnU8 data offset
    let pos := offset + 1
    if first < 128 then some (first, pos)
    else
      let count := first % 128
      if count = 0 ∨ count > 4 ∨ pos + count > data.length then none
      else some (gAsnReadBE data pos count, pos + count)

theorem asn1_read_be_examples :
    gAsnReadBE [1, 2, 3] 0 1 = 1 ∧
    gAsnReadBE [1, 2, 3] 0 2 = 258 ∧
    gAsnReadBE [1, 2, 3] 1 2 = 515 ∧
    gAsnReadBE [1, 2, 3] 0 0 = 0 := by decide

theorem asn1_parse_length_examples :
    gAsnParseLength [] 0 = none ∧
    gAsnParseLength [5] 0 = some (5, 1) ∧
    gAsnParseLength [127, 9] 0 = some (127, 1) ∧
    gAsnParseLength [5] 1 = none ∧
    gAsnParseLength [129, 128] 0 = some (128, 2) ∧
    gAsnParseLength [130, 1, 44] 0 = some (300, 3) ∧
    gAsnParseLength [130, 0, 255] 0 = some (255, 3) ∧
    gAsnParseLength [131, 1, 0, 0] 0 = some (65536, 4) ∧
    gAsnParseLength [128, 5] 0 = none ∧
    gAsnParseLength [130, 1] 0 = none ∧
    gAsnParseLength [133, 1, 2, 3, 4, 5] 0 = none ∧
    gAsnParseLength [132, 1, 2, 3, 4] 0 = some (16909060, 5) := by decide

theorem asn1_parse_length_out_of_range (data : List Nat) (offset : Nat)
    (h : data.length ≤ offset) : gAsnParseLength data offset = none := by
  unfold gAsnParseLength
  simp [h]

theorem asn1_parse_length_short (data : List Nat) (offset b : Nat)
    (hget : data[offset]? = some b) (hb : b < 128) :
    gAsnParseLength data offset = some (b % 256, offset + 1) := by
  unfold gAsnParseLength
  have hlen : offset < data.length := by
    by_cases h : offset < data.length
    · exact h
    · have hn := List.getElem?_eq_none (by omega : data.length ≤ offset)
      rw [hn] at hget; simp at hget
  have hpos : ¬ offset ≥ data.length := by omega
  have hb256 : b < 256 := by omega
  have hbmod : b % 256 = b := Nat.mod_eq_of_lt hb256
  have hb128 : b % 256 < 128 := by omega
  have hbnot : ¬ 128 ≤ b := by omega
  simp [hpos, gAsnU8, hget, hb, hb128, hbmod, hbnot]

def gAsnBitStringAt (bytes : List Nat) (bitLength i : Nat) : Nat :=
  if i ≥ bitLength then 0
  else
    let byteIndex := i / 8
    let byteValue := gAsnU8 bytes byteIndex
    (byteValue / (2 ^ (7 - (i % 8)))) % 2

theorem asn1_bit_string_at_out_of_range (bytes : List Nat) (bitLength i : Nat)
    (h : bitLength ≤ i) : gAsnBitStringAt bytes bitLength i = 0 := by
  unfold gAsnBitStringAt
  simp [h]

theorem asn1_bit_string_at_examples :
    gAsnBitStringAt [177] 8 0 = 1 ∧
    gAsnBitStringAt [177] 8 1 = 0 ∧
    gAsnBitStringAt [177] 8 2 = 1 ∧
    gAsnBitStringAt [177] 8 3 = 1 ∧
    gAsnBitStringAt [177] 8 4 = 0 ∧
    gAsnBitStringAt [177] 8 5 = 0 ∧
    gAsnBitStringAt [177] 8 6 = 0 ∧
    gAsnBitStringAt [177] 8 7 = 1 ∧
    gAsnBitStringAt [177] 8 8 = 0 ∧
    gAsnBitStringAt [177] 4 3 = 1 ∧
    gAsnBitStringAt [] 8 0 = 0 := by decide

end Asn1CoreMoreC

end XDesign.Stdlib.CryptoMoreC
