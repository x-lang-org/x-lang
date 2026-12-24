# Proof Ledger: StdlibCryptoMoreC

**File:** `formal/XDesign/StdlibCryptoMoreC.lean`
**Namespace:** `XDesign.Stdlib.CryptoMoreC`
**Toolchain:** Lean 4.37.1 (core/Init only, no Mathlib)
**Check command:**
```
cd formal && PATH="/c/Users/ixion/workspace/tools/lean/toolchain/lean-4.37.1-windows/bin:$PATH" lake env lean XDesign/StdlibCryptoMoreC.lean
```
**Check result:** exit 0, no output (no errors, no warnings). The file sets
`linter.defProp`, `linter.unusedVariables` and `linter.unusedSimpArgs` to
`false`.
**Checks:** 22 top-level `theorem` declarations (all named below); no `sorry`,
`admit`, custom `axiom`, `native_decide`, `List.set`, `split_ifs`,
`if_pos`/`if_neg` in code. UTF-8 without BOM, LF line endings, trailing newline.
A temporary copy with `#print axioms` on all 22 theorems reported only subsets
of `[propext, Classical.choice, Quot.sound]`:
- 5 `[propext, Classical.choice, Quot.sound]`
- 1 `[propext]`
- 9 `[propext, Classical.choice]`
- 7 with no axioms
No `sorryAx` or user axioms occurred. Representative results:
- `asn1_u8_in_range`: `[propext, Classical.choice]`
- `asn1_length_bytes_medium`: `[propext, Classical.choice, Quot.sound]`
- `asn1_marshal_tlv_tag_byte`, `asn1_null_bytes_contract`: no axioms
- `asn1_parse_base128_short`, `asn1_parse_length_short`:
  `[propext, Classical.choice, Quot.sound]`

## Source under proof

`stdlib/ext/crypto/asn1.x` (411 lines):

- `asn1_u8` (80-83): bounds-checked masked byte read.
- `asn1_null_bytes` (85-90): DER NULL encoding `[5, 0]`.
- `asn1_parse_base128` (135-152): high-tag-number base-128 decoder.
- `asn1_parse_length` (154-174): definite-length decoder.
- `asn1_bit_string_at` (269-275): bit accessor.
- `asn1_append_length` (296-307): DER length-octet emitter.
- `asn1_marshal_tlv` (309-315): tag-length-value marshaling.
- `asn1_marshal_octet_string` (360-362), `asn1_marshal_boolean` (364-368).

## Model conventions and simplifications

- Byte buffers are `List Nat`; `gAsnU8` returns `b % 256` for a present byte
  and `0` out of range (negative offsets are outside the `Nat` model).
- `gAsnLengthBytes` mirrors the three DER definite-length branches
  (`< 128`, `128..255`, `>= 256`). The `>= 256` branch keeps only two payload
  bytes (`(length / 256) % 256`, `length % 256`), matching the source's
  16-bit truncation quirk (`65536 -> [130, 0, 0]`).
- `gAsnMarshalTlv tag content` prepends `tag % 256` and the length octets to
  the content; booleans use TRUE `255`/FALSE `0`, octet strings tag `4`, NULL
  is the constant `[5, 0]`.
- `gAsnParseBase128Go` mirrors the source loop with a 5-iteration fuel (the
  source rejects when `count > 4`, i.e. at most five continuation-bearing
  bytes); `value' = value * 128 + (b % 128)` models `(value << 7) | (b & 127)`.
- `gAsnParseLength` mirrors the short/long form checks (`count == 0`,
  `count > 4`, truncation), reading big-endian payload bytes via
  `gAsnReadBE`.
- `gAsnBitStringAt` mirrors the source MSB-first bit index
  `(byte >> (7 - (i % 8))) & 1` with the same `bit_length` and byte-index
  guards.

## Theorems

- `asn1_u8_in_range`, `asn1_u8_out_of_range`, `asn1_u8_examples`.
- `asn1_length_bytes_short`, `asn1_length_bytes_medium`,
  `asn1_length_bytes_long`, `asn1_length_bytes_examples`.
- `asn1_marshal_tlv_tag_byte`, `asn1_marshal_tlv_examples`,
  `asn1_marshal_boolean_contract`, `asn1_marshal_octet_string_contract`,
  `asn1_marshal_octet_string_examples`, `asn1_null_bytes_contract`.
- `asn1_parse_base128_examples`, `asn1_parse_base128_short`,
  `asn1_parse_base128_overflow`, `asn1_read_be_examples`,
  `asn1_parse_length_examples`, `asn1_parse_length_out_of_range`,
  `asn1_parse_length_short`.
- `asn1_bit_string_at_out_of_range`, `asn1_bit_string_at_examples`.

## Honest gaps

- `asn1_parse_tlv` (compound/tag/class flags and content slicing),
  `asn1_parse_integer` (two's-complement stripping/sign), `asn1_parse_oid` and
  OID formatting/equality, `asn1_parse_base128` general overflow/value
  theorems beyond examples, `asn1_bit_string_right_align`, `asn1_marshal_integer`
  (including minimal two's-complement negative encoding), `asn1_marshal_oid`,
  `asn1_marshal_sequence`, `asn1_marshal_with_params_integer` and
  `asn1_marshal_integer_default` are not modelled. Error message texts and
  `Asn1StructuralError`/`Asn1SyntaxError` wrappers are not modelled.
- `gAsnParseBase128Go` uses fuel 5; the source's loop condition ordering is
  captured by examples and the short/overflow lemmas, not a full value bound
  theorem. `gAsnReadBE` is validated on length 0–2 examples.
- Axioms: every theorem is an ordinary kernel proof; the `#print axioms` sweep
  found only subsets of `[propext, Classical.choice, Quot.sound]`, with no
  `sorryAx` or user axioms.
