/-
  XDesign.Stdlib.HTTP2
  --------------------
  Lean model and machine-checked laws for the pure algorithmic / state-machine
  parts of the HTTP/2 and HTTP/1.1 additions in
  `stdlib/ext/http/nethttp.x`:

  * HPACK prefix-integer encoding/decoding (RFC 7541 §5.1)
  * HPACK string Huffman selection, byte-length ceiling and padding, plus the
    embedded RFC 7541 Appendix B code/length table and helper bounds
  * HPACK dynamic-table size accounting, FIFO eviction, insertion,
    encoder size growth up to SETTINGS_HEADER_TABLE_SIZE, and
    table-size-update rejection/ordering rules
  * HTTP/2 connection/stream flow-control windows: chunk admission,
    WINDOW_UPDATE replenishment, SETTINGS initial-window adjustment and
    multi-stream initial-window synchronization
  * HTTP/2 connection-pool key isolation/reuse/eviction, GOAWAY last-stream
    handling, SETTINGS_MAX_CONCURRENT_STREAMS admission, future-stream frame
    stashing, server ready-stream dispatch, and multiplexed stream tables,
    frame routing, concurrent admission/flow accounting, GOAWAY/RST/shutdown
    stream failure, lease-based pool release, and shutdown lifecycle
  * HPACK canonical Huffman classes: prefix-freeness and code uniqueness from
    the embedded table, all-ones padding non-membership, and a bounded
    symbol-match decoder with soundness, completeness, and uniqueness
  * HTTP/2 wire frames: 9-octet frame headers with 24-bit length and 31-bit
    stream id, header/frame parse-encode roundtrips, SETTINGS entry lists,
    WINDOW_UPDATE (31-bit increment, zero rejection), RST_STREAM, GOAWAY,
    pad-length/priority payload slicing, PING acknowledgement echo, and flag
    bit operations
  * HPACK literal header-block codec: cursor prefix integers, raw strings,
    literal-without-indexing fields, and ordered block roundtrips
  * HEADERS/CONTINUATION fragment accumulation: ordered reassembly and
    END_HEADERS collection-state laws
  * HTTP/1.1 chunked-body prefix scanner: CRLF search, hex chunk-size parsing
    with extensions/OWS and size bounds, data-CRLF and trailer scanning,
    malformed/truncated outcomes, and stability of complete/bad decisions
    under appended pipelined bytes
  * HTTP/1.1 pipelined consume boundaries: exact remainder after a chunked
    body, including a next message appended after the body end
  * Multiplex lifecycle: active-stream count monotonicity under frame routing,
    unknown/inactive/RST frame no-ops, graceful drain preserving accepted
    streams and failing above-GOAWAY streams, and shutdown freezing the stream
    table with new-stream admission refused

  Model conventions
  * Byte sequences/strings are `List Nat` character codes (`< 256`).
  * Arithmetic bit operations of the X source on non-negative values are
    modelled with `/ 2^k` and `% 2^k`.
  * `Option` models `Result` where the error payload is irrelevant; a `none`
    wire parse conflates malformed and truncated input.
  * The embedded Huffman table covers the 256 octet symbols used by the X
    source (the EOS slot is omitted there); kernel reduction verifies table
    sizes, length/code bounds, code uniqueness, Kraft sum and known vector bit
    totals.  Canonical class cover/order checks prove the embedded codes are
    prefix-free and uniquely decodable at the code level; byte-vector Huffman
    encoding/decoding roundtrips and the full decoder tree remain tested by the
    X vectors rather than proved here.
  * Chunked scanning is fuel-bounded: `complete`/`bad` decisions are stable
    under appended bytes, while `incomplete` means the scan ran out of bytes or
    fuel.  The model scans framing only (it does not decode chunk data) and is
    connected to `Http1Persistent.consumeMessage` for pipelined remainders.
  * All proofs are in Lean core/Init only: no Mathlib, no `sorry`, no custom
    axioms, no `native_decide`.
-/
import Init

namespace XDesign.Stdlib.HTTP2

-- ===========================================================================
-- 1. HPACK integer representation (RFC 7541 §5.1)
-- ===========================================================================

/-- An `N`-bit prefix maximum: `2^N - 1`. -/
def prefixMax (bits : Nat) : Nat := 2 ^ bits - 1

/-- Continuation bytes of the HPACK integer encoding:
    least-significant 7-bit groups first, high bit set on continuation bytes. -/
def encodeCont (v : Nat) : List Nat :=
  if v < 128 then [v]
  else (128 + v % 128) :: encodeCont (v / 128)
termination_by v
decreasing_by
  exact Nat.div_lt_self (by omega) (by decide)

/-- Decode the continuation bytes of a prefix integer. -/
def decodeCont : List Nat → Option Nat
  | [] => none
  | b :: rest =>
      if b < 128 then some b
      else
        match decodeCont rest with
        | some r => some (b % 128 + 128 * r)
        | none => none

/-- Full HPACK integer encoding (`nethttp_hpack_append_int`):
    `first` holds the representation flag bits in the prefix positions
    (callers pass a multiple of `2^bits`, so `first + value` equals the
    source's bitwise OR for disjoint bits). -/
def encodeInt (bits first value : Nat) : List Nat :=
  let mx := prefixMax bits
  if value < mx then [first + value]
  else (first + mx) :: encodeCont (value - mx)

theorem encodeInt_of_lt (bits first value : Nat)
    (h : value < prefixMax bits) :
    encodeInt bits first value = [first + value] := by
  unfold encodeInt
  simp [h]

theorem encodeInt_of_ge (bits first value : Nat)
    (h : ¬ value < prefixMax bits) :
    encodeInt bits first value =
      (first + prefixMax bits) :: encodeCont (value - prefixMax bits) := by
  unfold encodeInt
  simp [h]

/-- Prefix-integer decoder (`nethttp_hpack_decode_int`) for one representation. -/
def decodeIntPrefix (bits : Nat) (bytes : List Nat) : Option Nat :=
  match bytes with
  | [] => none
  | b :: rest =>
      let mx := prefixMax bits
      let low := b % 2 ^ bits
      if low < mx then some low
      else
        match decodeCont rest with
        | some r => some (mx + r)
        | none => none

theorem decodeCont_encodeCont (v : Nat) : decodeCont (encodeCont v) = some v := by
  induction v using Nat.strongRecOn with
  | ind v ih =>
    by_cases hv : v < 128
    · have he : encodeCont v = [v] := by
        rw [encodeCont.eq_1]
        simp [hv]
      rw [he]
      simp [decodeCont, hv]
    · have hdiv : v / 128 < v := Nat.div_lt_self (by omega) (by decide)
      have hrec := ih (v / 128) hdiv
      have he : encodeCont v = (128 + v % 128) :: encodeCont (v / 128) := by
        rw [encodeCont.eq_1]
        simp [hv]
      rw [he]
      have hmodlt : v % 128 < 128 := Nat.mod_lt v (by decide)
      have hbig : ¬ (128 + v % 128 < 128) := by omega
      have hmod : (128 + v % 128) % 128 = v % 128 := by
        rw [Nat.add_mod]
        have : 128 % 128 = 0 := by decide
        rw [this]
        simp [Nat.mod_eq_of_lt hmodlt]
      simp [decodeCont, hbig, hrec, hmod]
      have hdm := Nat.div_add_mod v 128
      omega

theorem encodeCont_lt_256 (v : Nat) : ∀ b ∈ encodeCont v, b < 256 := by
  induction v using Nat.strongRecOn with
  | ind v ih =>
    intro b hb
    by_cases hv : v < 128
    · have he : encodeCont v = [v] := by
        rw [encodeCont.eq_1]
        simp [hv]
      rw [he] at hb
      simp at hb
      omega
    · have hdiv : v / 128 < v := Nat.div_lt_self (by omega) (by decide)
      have he : encodeCont v = (128 + v % 128) :: encodeCont (v / 128) := by
        rw [encodeCont.eq_1]
        simp [hv]
      rw [he] at hb
      simp at hb
      cases hb with
      | inl hhead =>
          have hmodlt : v % 128 < 128 := Nat.mod_lt v (by decide)
          omega
      | inr htail => exact ih (v / 128) hdiv b htail

theorem prefixMax_lt_pow (bits : Nat) (h : 0 < bits) :
    prefixMax bits < 2 ^ bits := by
  unfold prefixMax
  have hpos : 0 < 2 ^ bits := Nat.two_pow_pos bits
  exact Nat.sub_lt hpos (by decide)

theorem add_mod_of_dvd_pow (a b bits : Nat)
    (ha : a % 2 ^ bits = 0) (hb : b < 2 ^ bits) :
    (a + b) % 2 ^ bits = b := by
  rw [Nat.add_mod, ha, Nat.zero_add]
  rw [Nat.mod_eq_of_lt hb]
  exact Nat.mod_eq_of_lt hb

theorem decodeIntPrefix_encodeInt (bits first value : Nat)
    (hbits : 0 < bits) (hfirst : first % 2 ^ bits = 0) :
    decodeIntPrefix bits (encodeInt bits first value) = some value := by
  unfold decodeIntPrefix
  by_cases hv : value < prefixMax bits
  · have he := encodeInt_of_lt bits first value hv
    rw [he]
    simp only
    have hpow : value < 2 ^ bits := by
      have := prefixMax_lt_pow bits hbits
      omega
    have hlow : (first + value) % 2 ^ bits = value :=
      add_mod_of_dvd_pow first value bits hfirst hpow
    have hlt : value < prefixMax bits := hv
    simp [hlow, hlt]
  · have he := encodeInt_of_ge bits first value hv
    rw [he]
    simp only
    have hpre : prefixMax bits < 2 ^ bits := prefixMax_lt_pow bits hbits
    have hmx_lt : prefixMax bits < 2 ^ bits := hpre
    have hlow : (first + prefixMax bits) % 2 ^ bits = prefixMax bits :=
      add_mod_of_dvd_pow first (prefixMax bits) bits hfirst hpre
    have hnlt : ¬ (prefixMax bits < prefixMax bits) := by omega
    have hrec := decodeCont_encodeCont (value - prefixMax bits)
    simp [hlow, hnlt, hrec]
    have hv_ge : prefixMax bits ≤ value := by omega
    omega

theorem encodeInt_bytes_lt_256 (bits first value : Nat)
    (hhead : first + prefixMax bits < 256) :
    ∀ b ∈ encodeInt bits first value, b < 256 := by
  intro b hb
  by_cases hv : value < prefixMax bits
  · rw [encodeInt_of_lt bits first value hv] at hb
    simp at hb
    omega
  · rw [encodeInt_of_ge bits first value hv] at hb
    simp at hb
    cases hb with
    | inl h => omega
    | inr h => exact encodeCont_lt_256 (value - prefixMax bits) b h

-- ===========================================================================
-- 2. HPACK string Huffman selection and padding (RFC 7541 §5.2, §5.2.1)
-- ===========================================================================

/-- Sum of Huffman code lengths for the symbols of `data`. -/
def sumLens (lens : Nat → Nat) : List Nat → Nat
  | [] => 0
  | b :: rest => lens b + sumLens lens rest

/-- Number of octets needed to hold `bits` bits: `(bits + 7) / 8`. -/
def huffmanByteLen (bits : Nat) : Nat := (bits + 7) / 8

/-- The encoder uses Huffman only when it is strictly shorter (`<` in source). -/
def chooseHuffman (rawLen huffBits : Nat) : Bool :=
  huffmanByteLen huffBits < rawLen

/-- Resulting string byte length of `nethttp_hpack_append_string_auto`. -/
def encodedStringLen (rawLen huffBits : Nat) : Nat :=
  if chooseHuffman rawLen huffBits then huffmanByteLen huffBits else rawLen

theorem encodedStringLen_le (rawLen huffBits : Nat) :
    encodedStringLen rawLen huffBits ≤ rawLen := by
  unfold encodedStringLen chooseHuffman
  by_cases h : huffmanByteLen huffBits < rawLen
  · simp [h]
    omega
  · simp [h]

theorem huffmanByteLen_ge_bits (bits : Nat) :
    bits ≤ 8 * huffmanByteLen bits := by
  unfold huffmanByteLen
  have h := Nat.div_add_mod (bits + 7) 8
  have hmod : (bits + 7) % 8 < 8 := Nat.mod_lt (bits + 7) (by decide)
  omega

/-- Final partial-byte padding from `nethttp_h2_huffman_encode`:
    `acc` holds `nbits` bits; pad low positions with 1 bits up to 8. -/
def padBits (acc nbits : Nat) : Nat :=
  if nbits = 0 then acc
  else acc * 2 ^ (8 - nbits) + (2 ^ (8 - nbits) - 1)

theorem padBits_tail_ones (acc nbits : Nat)
    (h1 : 1 ≤ nbits) (h2 : nbits ≤ 7) :
    padBits acc nbits % 2 ^ (8 - nbits) = 2 ^ (8 - nbits) - 1 := by
  have hn0 : ¬ (nbits = 0) := by omega
  unfold padBits
  rw [if_neg hn0]
  have hpos : 0 < 2 ^ (8 - nbits) := Nat.two_pow_pos (8 - nbits)
  have hsmall : 2 ^ (8 - nbits) - 1 < 2 ^ (8 - nbits) :=
    Nat.sub_lt hpos (by decide)
  have h := Nat.add_mul_mod_self_right (2 ^ (8 - nbits) - 1) acc (2 ^ (8 - nbits))
  rw [Nat.add_comm (acc * 2 ^ (8 - nbits)) (2 ^ (8 - nbits) - 1), h]
  exact Nat.mod_eq_of_lt hsmall

theorem padBits_full_ones (nbits : Nat) (h1 : 1 ≤ nbits) (h2 : nbits ≤ 7) :
    padBits (2 ^ nbits - 1) nbits = 255 := by
  have hn0 : ¬ (nbits = 0) := by omega
  unfold padBits
  rw [if_neg hn0]
  have hadd : nbits + (8 - nbits) = 8 := by omega
  have hpow : 2 ^ nbits * 2 ^ (8 - nbits) = 256 := by
    rw [← Nat.pow_add, hadd]
  have hsub : (2 ^ nbits - 1) * 2 ^ (8 - nbits) =
      2 ^ nbits * 2 ^ (8 - nbits) - 2 ^ (8 - nbits) := by
    rw [Nat.mul_sub_right_distrib]
    simp
  have hle : 2 ^ (8 - nbits) ≤ 2 ^ nbits * 2 ^ (8 - nbits) := by
    rw [hpow]
    have h2 : 2 ^ (8 - nbits) ≤ 2 ^ 8 :=
      Nat.pow_le_pow_right (by decide) (by omega)
    have h256 : 2 ^ 8 = 256 := by decide
    rwa [h256] at h2
  have hpos : 0 < 2 ^ (8 - nbits) := Nat.two_pow_pos (8 - nbits)
  rw [hsub, hpow]
  omega

theorem padBits_lt_256 (acc nbits : Nat)
    (hacc : acc < 2 ^ nbits) (h2 : nbits ≤ 7) :
    padBits acc nbits < 256 := by
  by_cases hn0 : nbits = 0
  · have hacc0 : acc = 0 := by
      rw [hn0] at hacc
      simp at hacc
      omega
    subst hacc0
    simp [padBits, hn0]
  · have hn0' : ¬ (nbits = 0) := hn0
    unfold padBits
    rw [if_neg hn0']
    have hpow : 2 ^ nbits * 2 ^ (8 - nbits) = 256 := by
      rw [← Nat.pow_add]
      have hadd : nbits + (8 - nbits) = 8 := by omega
      rw [hadd]
    have hle1 : (acc + 1) * 2 ^ (8 - nbits) ≤ 2 ^ nbits * 2 ^ (8 - nbits) :=
      Nat.mul_le_mul_right (2 ^ (8 - nbits)) (by omega)
    have hmul : (acc + 1) * 2 ^ (8 - nbits) =
        acc * 2 ^ (8 - nbits) + 2 ^ (8 - nbits) := by
      rw [Nat.add_mul]
      simp
    have hle2 : acc * 2 ^ (8 - nbits) + 2 ^ (8 - nbits) ≤ 256 := by
      rw [← hpow]
      rwa [hmul] at hle1
    have hpos : 0 < 2 ^ (8 - nbits) := Nat.two_pow_pos (8 - nbits)
    omega

-- ===========================================================================
-- 2b. RFC 7541 Appendix B Huffman table (embedded) and helper laws
-- ===========================================================================

/-- RFC 7541 Appendix B Huffman code lengths, indexed by octet value 0..255. -/
def huffLengths : List Nat := [
  13, 23, 28, 28, 28, 28, 28, 28, 28, 24, 30, 28, 28, 30, 28, 28,
  28, 28, 28, 28, 28, 28, 30, 28, 28, 28, 28, 28, 28, 28, 28, 28,
  6, 10, 10, 12, 13, 6, 8, 11, 10, 10, 8, 11, 8, 6, 6, 6,
  5, 5, 5, 6, 6, 6, 6, 6, 6, 6, 7, 8, 15, 6, 12, 10,
  13, 6, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7, 7,
  7, 7, 7, 7, 7, 7, 7, 7, 8, 7, 8, 13, 19, 13, 14, 6,
  15, 5, 6, 5, 6, 5, 6, 6, 6, 5, 7, 7, 6, 6, 6, 5,
  6, 7, 6, 5, 5, 6, 7, 7, 7, 7, 7, 15, 11, 14, 13, 28,
  20, 22, 20, 20, 22, 22, 22, 23, 22, 23, 23, 23, 23, 23, 24, 23,
  24, 24, 22, 23, 24, 23, 23, 23, 23, 21, 22, 23, 22, 23, 23, 24,
  22, 21, 20, 22, 22, 23, 23, 21, 23, 22, 22, 24, 21, 22, 23, 23,
  21, 21, 22, 21, 23, 22, 23, 23, 20, 22, 22, 22, 23, 22, 22, 23,
  26, 26, 20, 19, 22, 23, 22, 25, 26, 26, 26, 27, 27, 26, 24, 25,
  19, 21, 26, 27, 27, 26, 27, 24, 21, 21, 26, 26, 28, 27, 27, 27,
  20, 24, 20, 21, 22, 21, 21, 23, 22, 22, 25, 25, 24, 24, 26, 23,
  26, 27, 26, 26, 27, 27, 27, 27, 27, 28, 27, 27, 27, 27, 27, 26]

/-- RFC 7541 Appendix B Huffman codes, indexed by octet value 0..255. -/
def huffCodes : List Nat := [
  8184, 8388568, 268435426, 268435427, 268435428, 268435429, 268435430, 268435431,
  268435432, 16777194, 1073741820, 268435433, 268435434, 1073741821, 268435435, 268435436,
  268435437, 268435438, 268435439, 268435440, 268435441, 268435442, 1073741822, 268435443,
  268435444, 268435445, 268435446, 268435447, 268435448, 268435449, 268435450, 268435451,
  20, 1016, 1017, 4090, 8185, 21, 248, 2042,
  1018, 1019, 249, 2043, 250, 22, 23, 24,
  0, 1, 2, 25, 26, 27, 28, 29,
  30, 31, 92, 251, 32764, 32, 4091, 1020,
  8186, 33, 93, 94, 95, 96, 97, 98,
  99, 100, 101, 102, 103, 104, 105, 106,
  107, 108, 109, 110, 111, 112, 113, 114,
  252, 115, 253, 8187, 524272, 8188, 16380, 34,
  32765, 3, 35, 4, 36, 5, 37, 38,
  39, 6, 116, 117, 40, 41, 42, 7,
  43, 118, 44, 8, 9, 45, 119, 120,
  121, 122, 123, 32766, 2044, 16381, 8189, 268435452,
  1048550, 4194258, 1048551, 1048552, 4194259, 4194260, 4194261, 8388569,
  4194262, 8388570, 8388571, 8388572, 8388573, 8388574, 16777195, 8388575,
  16777196, 16777197, 4194263, 8388576, 16777198, 8388577, 8388578, 8388579,
  8388580, 2097116, 4194264, 8388581, 4194265, 8388582, 8388583, 16777199,
  4194266, 2097117, 1048553, 4194267, 4194268, 8388584, 8388585, 2097118,
  8388586, 4194269, 4194270, 16777200, 2097119, 4194271, 8388587, 8388588,
  2097120, 2097121, 4194272, 2097122, 8388589, 4194273, 8388590, 8388591,
  1048554, 4194274, 4194275, 4194276, 8388592, 4194277, 4194278, 8388593,
  67108832, 67108833, 1048555, 524273, 4194279, 8388594, 4194280, 33554412,
  67108834, 67108835, 67108836, 134217694, 134217695, 67108837, 16777201, 33554413,
  524274, 2097123, 67108838, 134217696, 134217697, 67108839, 134217698, 16777202,
  2097124, 2097125, 67108840, 67108841, 268435453, 134217699, 134217700, 134217701,
  1048556, 16777203, 1048557, 2097126, 4194281, 2097127, 2097128, 8388595,
  4194282, 4194283, 33554414, 33554415, 16777204, 16777205, 67108842, 8388596,
  67108843, 134217702, 67108844, 67108845, 134217703, 134217704, 134217705, 134217706,
  134217707, 268435454, 134217708, 134217709, 134217710, 134217711, 134217712, 67108846]

def huffLength (b : Nat) : Nat := huffLengths.getD b 0

def huffCode (b : Nat) : Nat := huffCodes.getD b 0

set_option maxRecDepth 20000 in
theorem huffLengths_length : huffLengths.length = 256 := by decide

set_option maxRecDepth 20000 in
theorem huffCodes_length : huffCodes.length = 256 := by decide

theorem getD_eq_getElem_of_lt (l : List Nat) (i d : Nat) (hi : i < l.length) :
    l.getD i d = l[i] := by
  induction l generalizing i with
  | nil => simp at hi
  | cons x xs ih =>
      cases i with
      | zero => simp [List.getD_cons_zero]
      | succ n =>
          have hlt : n < xs.length := Nat.lt_of_succ_lt_succ hi
          rw [List.getD_cons_succ, List.getElem_cons_succ x xs n hi]
          exact ih n hlt

set_option maxRecDepth 20000 in
theorem huffLength_bounds_check :
    huffLengths.all (fun n => decide (5 ≤ n ∧ n ≤ 30)) = true := by decide

theorem huffLength_bounds (b : Nat) (hb : b < 256) :
    5 ≤ huffLength b ∧ huffLength b ≤ 30 := by
  unfold huffLength
  have hb_len : b < huffLengths.length := by simpa [huffLengths_length] using hb
  rw [getD_eq_getElem_of_lt huffLengths b 0 hb_len]
  exact of_decide_eq_true (List.all_eq_true.mp huffLength_bounds_check huffLengths[b] (List.getElem_mem hb_len))

set_option maxRecDepth 20000 in
theorem huffCodeFits_check :
    (List.range 256).all (fun i => decide (huffCode i < 2 ^ huffLength i)) = true := by decide

theorem huffCode_fits (b : Nat) (hb : b < 256) :
    huffCode b < 2 ^ huffLength b := by
  exact of_decide_eq_true (List.all_eq_true.mp huffCodeFits_check b (List.mem_range.mpr hb))

set_option maxRecDepth 20000 in
theorem huffCodes_nodup : huffCodes.Nodup := by decide

def kraftSum : List Nat → Nat
  | [] => 0
  | l :: rest => 2 ^ (30 - l) + kraftSum rest

set_option maxRecDepth 20000 in
theorem huffLengths_kraft_sum : kraftSum huffLengths = 1073741823 := by decide

set_option maxRecDepth 20000 in
/-- Bit totals for the RFC 7541 Appendix C Huffman vectors (`www.example.com`,
    `no-cache`, `custom-key`, `custom-value`). -/
theorem huff_known_vector_bits :
    sumLens huffLength [119, 119, 119, 46, 101, 120, 97, 109, 112, 108, 101, 46, 99, 111, 109] = 89 ∧
    sumLens huffLength [110, 111, 45, 99, 97, 99, 104, 101] = 43 ∧
    sumLens huffLength [99, 117, 115, 116, 111, 109, 45, 107, 101, 121] = 57 ∧
    sumLens huffLength [99, 117, 115, 116, 111, 109, 45, 118, 97, 108, 117, 101] = 67 := by decide

set_option maxRecDepth 20000 in
theorem huff_known_vector_byte_lengths :
    huffmanByteLen 89 = 12 ∧ huffmanByteLen 43 = 6 ∧
    huffmanByteLen 57 = 8 ∧ huffmanByteLen 67 = 9 := by decide

/-- Append `len` bits of `code` to an accumulator holding `nbits` bits. -/
def pushBits (acc nbits code len : Nat) : Nat × Nat :=
  (acc * 2 ^ len + code, nbits + len)

theorem pushBits_bound (acc nbits code len : Nat)
    (hacc : acc < 2 ^ nbits) (hcode : code < 2 ^ len) :
    (pushBits acc nbits code len).1 < 2 ^ (nbits + len) := by
  unfold pushBits
  rw [Nat.pow_add]
  have h1 : (acc + 1) * 2 ^ len ≤ 2 ^ nbits * 2 ^ len :=
    Nat.mul_le_mul_right (2 ^ len) (by omega)
  have h2 : (acc + 1) * 2 ^ len = acc * 2 ^ len + 2 ^ len := by
    rw [Nat.add_mul]
    simp
  have h3 : acc * 2 ^ len + code < acc * 2 ^ len + 2 ^ len :=
    Nat.add_lt_add_left hcode (acc * 2 ^ len)
  omega

/-- Feed actual table symbol `b` into the encoder bit accumulator. -/
def pushSymbol (acc nbits b : Nat) : Nat × Nat :=
  pushBits acc nbits (huffCode b) (huffLength b)

theorem pushSymbol_bound (acc nbits b : Nat)
    (hacc : acc < 2 ^ nbits) (hb : b < 256) :
    (pushSymbol acc nbits b).1 < 2 ^ (nbits + huffLength b) :=
  pushBits_bound acc nbits (huffCode b) (huffLength b) hacc (huffCode_fits b hb)

-- ===========================================================================
-- 3. HPACK dynamic table state (RFC 7541 §4.1-§4.3)
-- ===========================================================================

structure Entry where
  nameLen : Nat
  valueLen : Nat

def Entry.size (e : Entry) : Nat := e.nameLen + e.valueLen + 32

def entriesSize : List Entry → Nat
  | [] => 0
  | e :: rest => e.size + entriesSize rest

def dropLast : List Entry → List Entry
  | [] => []
  | [_] => []
  | e :: rest@(_ :: _) => e :: dropLast rest

theorem dropLast_length_lt (es : List Entry) (hne : es ≠ []) :
    (dropLast es).length < es.length := by
  induction es with
  | nil => contradiction
  | cons e rest ih =>
    cases rest with
    | nil => simp [dropLast]
    | cons f rest2 =>
      have hrest : (f :: rest2) ≠ [] := by simp
      have hlt := ih hrest
      simp [dropLast] at hlt ⊢
      omega

theorem dropLast_cons_of_ne_nil (e : Entry) (rest : List Entry)
    (h : rest ≠ []) :
    dropLast (e :: rest) = e :: dropLast rest := by
  cases rest with
  | nil => contradiction
  | cons f rest2 => simp [dropLast]

theorem entriesSize_dropLast_le : (es : List Entry) →
    entriesSize (dropLast es) ≤ entriesSize es
  | [] => by simp [dropLast, entriesSize]
  | [e] => by simp [dropLast, entriesSize]
  | e :: f :: rest => by
      have hne : (f :: rest) ≠ [] := by simp
      rw [dropLast_cons_of_ne_nil e (f :: rest) hne]
      exact Nat.add_le_add_left (entriesSize_dropLast_le (f :: rest)) e.size

/-- Fueled eviction loop matching `nethttp_hpack_evict`: remove entries from
    the oldest end until the total size fits `maxSize`. -/
def evictFuel (maxSize : Nat) : Nat → List Entry → List Entry
  | 0, es => es
  | fuel + 1, es =>
      if entriesSize es ≤ maxSize then es
      else evictFuel maxSize fuel (dropLast es)

def evict (maxSize : Nat) (es : List Entry) : List Entry :=
  evictFuel maxSize es.length es

theorem evictFuel_size_le (maxSize : Nat) (fuel : Nat) (es : List Entry)
    (hlen : es.length ≤ fuel) :
    entriesSize (evictFuel maxSize fuel es) ≤ maxSize := by
  induction fuel generalizing es with
  | zero =>
    cases es with
    | nil => simp [evictFuel, entriesSize]
    | cons e rest => simp at hlen
  | succ fuel ih =>
    unfold evictFuel
    split
    · assumption
    · rename_i hgt
      have hne : es ≠ [] := by
        intro h
        subst h
        simp [entriesSize] at hgt
      have hlt := dropLast_length_lt es hne
      exact ih (dropLast es) (by omega)

theorem evict_size_le (maxSize : Nat) (es : List Entry) :
    entriesSize (evict maxSize es) ≤ maxSize :=
  evictFuel_size_le maxSize es.length es (Nat.le_refl _)

theorem evict_of_le (maxSize : Nat) (es : List Entry)
    (h : entriesSize es ≤ maxSize) :
    evict maxSize es = es := by
  cases es with
  | nil => simp [evict, evictFuel]
  | cons e rest =>
    simp [evict, evictFuel, h]

/-- Insert at the newest end and evict; an entry larger than the table clears
    the table, matching `nethttp_hpack_add_dynamic` / encoder insertion. -/
def addEntry (maxSize : Nat) (e : Entry) (es : List Entry) : List Entry :=
  if e.size > maxSize then [] else evict maxSize (e :: es)

theorem addEntry_size_le (maxSize : Nat) (e : Entry) (es : List Entry) :
    entriesSize (addEntry maxSize e es) ≤ maxSize := by
  unfold addEntry
  split
  · simp [entriesSize]
  · exact evict_size_le maxSize (e :: es)

theorem evictFuel_head (maxSize : Nat) (e : Entry) (es : List Entry)
    (hfit : e.size ≤ maxSize) (fuel : Nat) :
    (evictFuel maxSize fuel (e :: es)).head? = some e := by
  induction fuel generalizing es with
  | zero => simp [evictFuel]
  | succ fuel ih =>
    unfold evictFuel
    by_cases hle : entriesSize (e :: es) ≤ maxSize
    · simp [hle]
    · have hne : es ≠ [] := by
        intro h
        subst h
        simp [entriesSize] at hle
        omega
      have hdrop := dropLast_cons_of_ne_nil e es hne
      simp [hle, hdrop, ih (dropLast es)]

theorem addEntry_head_of_fits (maxSize : Nat) (e : Entry) (es : List Entry)
    (hfit : e.size ≤ maxSize) :
    (addEntry maxSize e es).head? = some e := by
  unfold addEntry
  have hnot : ¬ e.size > maxSize := by omega
  simp only [hnot, if_false]
  exact evictFuel_head maxSize e es hfit (e :: es).length

theorem mem_of_mem_dropLast {x : Entry} {ys : List Entry}
    (h : x ∈ dropLast ys) : x ∈ ys := by
  induction ys with
  | nil => simp [dropLast] at h
  | cons e rest ih =>
    cases rest with
    | nil => simp [dropLast] at h
    | cons f rest2 =>
      simp [dropLast] at h
      cases h with
      | inl heq => simp [heq]
      | inr hmem => simp [ih hmem]

theorem evictFuel_mem (maxSize : Nat) (fuel : Nat) (es : List Entry) (x : Entry)
    (h : x ∈ evictFuel maxSize fuel es) : x ∈ es := by
  induction fuel generalizing es x with
  | zero => exact h
  | succ fuel ih =>
    unfold evictFuel at h
    split at h
    · exact h
    · exact mem_of_mem_dropLast (ih (dropLast es) x h)

theorem evict_mem_old (maxSize : Nat) (es : List Entry) (x : Entry)
    (hmem : x ∈ evict maxSize es) : x ∈ es := by
  unfold evict at hmem
  exact evictFuel_mem maxSize es.length es x hmem

-- ===========================================================================
-- 4. Table-size updates and decoder ordering (RFC 7541 §4.2, §6.3)
-- ===========================================================================

def applyTableSizeUpdate (allowed newMax : Nat) (es : List Entry) :
    Option (List Entry × Nat) :=
  if newMax > allowed then none
  else some (evict newMax es, newMax)

theorem applyTableSizeUpdate_rejects (allowed newMax : Nat) (es : List Entry)
    (h : newMax > allowed) :
    applyTableSizeUpdate allowed newMax es = none := by
  simp [applyTableSizeUpdate, h]

theorem applyTableSizeUpdate_fits (allowed newMax : Nat) (es : List Entry)
    (result : List Entry × Nat)
    (h : applyTableSizeUpdate allowed newMax es = some result) :
    entriesSize result.1 ≤ result.2 := by
  unfold applyTableSizeUpdate at h
  split at h
  · contradiction
  · simp only [Option.some.injEq] at h
    rw [← h]
    exact evict_size_le newMax es

structure DecoderBlock where
  sawField : Bool

def stepField (s : DecoderBlock) : DecoderBlock :=
  { sawField := true }

/-- Decoder block-level size update: rejected after any header field and when
    the new maximum exceeds the allowed maximum. -/
def stepSizeUpdate (s : DecoderBlock) (allowed newMax : Nat)
    (es : List Entry) : Option (List Entry × Nat) :=
  if s.sawField then none
  else applyTableSizeUpdate allowed newMax es

theorem stepField_sawField (s : DecoderBlock) :
    (stepField s).sawField = true := rfl

theorem stepSizeUpdate_after_field (s : DecoderBlock)
    (h : s.sawField = true) (allowed newMax : Nat) (es : List Entry) :
    stepSizeUpdate s allowed newMax es = none := by
  simp [stepSizeUpdate, h]

theorem stepSizeUpdate_after_stepField (s : DecoderBlock)
    (allowed newMax : Nat) (es : List Entry) :
    stepSizeUpdate (stepField s) allowed newMax es = none := by
  simp [stepSizeUpdate, stepField]

theorem stepSizeUpdate_over_limit (s : DecoderBlock)
    (h : s.sawField = false) (allowed newMax : Nat) (es : List Entry)
    (hgt : newMax > allowed) :
    stepSizeUpdate s allowed newMax es = none := by
  simp [stepSizeUpdate, h, applyTableSizeUpdate, hgt]

theorem stepSizeUpdate_fits (s : DecoderBlock) (allowed newMax : Nat)
    (es : List Entry) (result : List Entry × Nat)
    (h : stepSizeUpdate s allowed newMax es = some result) :
    entriesSize result.1 ≤ result.2 := by
  unfold stepSizeUpdate at h
  split at h
  · contradiction
  · exact applyTableSizeUpdate_fits allowed newMax es result h

/-- HTTP/2 dynamic header index offset: static table has 61 entries, so the
    newest dynamic entry is index 62. -/
def staticTableSize : Nat := 61

def dynamicHeaderIndex (i : Nat) : Nat := staticTableSize + 1 + i

theorem dynamicHeaderIndex_zero : dynamicHeaderIndex 0 = 62 := by decide

theorem dynamicHeaderIndex_gt_static (i : Nat) :
    dynamicHeaderIndex i > staticTableSize := by
  unfold dynamicHeaderIndex
  omega

-- ===========================================================================
-- 5. HTTP/2 flow-control window state
-- ===========================================================================

structure FlowState where
  connWindow : Nat
  streamWindow : Nat
deriving DecidableEq

/-- Send one DATA frame of `n` bytes if both connection and stream windows
    permit it (`nethttp_h2_client_send_body` / `nethttp_h2_server_send_body`). -/
def sendChunk (w : FlowState) (n : Nat) : Option FlowState :=
  if n ≤ w.connWindow ∧ n ≤ w.streamWindow then
    some { connWindow := w.connWindow - n, streamWindow := w.streamWindow - n }
  else none

theorem sendChunk_spec (w : FlowState) (n : Nat) (w' : FlowState)
    (h : sendChunk w n = some w') :
    n ≤ w.connWindow ∧ n ≤ w.streamWindow ∧
    w'.connWindow + n = w.connWindow ∧ w'.streamWindow + n = w.streamWindow := by
  unfold sendChunk at h
  split at h
  · rename_i hle
    simp only [Option.some.injEq] at h
    subst h
    refine ⟨hle.1, hle.2, ?_, ?_⟩
    · exact Nat.sub_add_cancel hle.1
    · exact Nat.sub_add_cancel hle.2
  · contradiction

theorem sendChunk_le (w : FlowState) (n : Nat) (w' : FlowState)
    (h : sendChunk w n = some w') :
    w'.connWindow ≤ w.connWindow ∧ w'.streamWindow ≤ w.streamWindow := by
  have hs := sendChunk_spec w n w' h
  constructor <;> omega

theorem sendChunk_none_exceeds (w : FlowState) (n : Nat)
    (h : ¬ (n ≤ w.connWindow ∧ n ≤ w.streamWindow)) :
    sendChunk w n = none := by
  simp [sendChunk, h]

theorem sendChunk_blocked_conn (w : FlowState) (n : Nat)
    (hconn : w.connWindow = 0) (hn : 0 < n) :
    sendChunk w n = none := by
  apply sendChunk_none_exceeds
  intro hle
  omega

theorem sendChunk_blocked_stream (w : FlowState) (n : Nat)
    (hstream : w.streamWindow = 0) (hn : 0 < n) :
    sendChunk w n = none := by
  apply sendChunk_none_exceeds
  intro hle
  omega

theorem sendChunk_succeeds (w : FlowState) (n : Nat)
    (h : n ≤ w.connWindow ∧ n ≤ w.streamWindow) :
    ∃ w', sendChunk w n = some w' := by
  refine ⟨{ connWindow := w.connWindow - n, streamWindow := w.streamWindow - n }, ?_⟩
  simp [sendChunk, h]

def addConn (w : FlowState) (inc : Nat) : FlowState :=
  { w with connWindow := w.connWindow + inc }

def addStream (w : FlowState) (inc : Nat) : FlowState :=
  { w with streamWindow := w.streamWindow + inc }

/-- Sending `n` bytes, then receiving WINDOW_UPDATE increments of `n` on both
    connection and stream, restores the original windows. -/
theorem sendChunk_then_replenish (w : FlowState) (n : Nat) (w' : FlowState)
    (h : sendChunk w n = some w') :
    addStream (addConn w' n) n = w := by
  have hs := sendChunk_spec w n w' h
  have hc : w'.connWindow + n = w.connWindow := hs.2.2.1
  have hsw : w'.streamWindow + n = w.streamWindow := hs.2.2.2
  unfold addStream addConn
  cases w
  cases w'
  simp only at hc hsw
  rw [hc, hsw]

/-- Checked WINDOW_UPDATE on the connection (increment must be non-zero). -/
def updateConn (w : FlowState) (inc : Nat) : Option FlowState :=
  if inc = 0 then none else some (addConn w inc)

/-- Checked WINDOW_UPDATE on a stream (increment must be non-zero). -/
def updateStream (w : FlowState) (inc : Nat) : Option FlowState :=
  if inc = 0 then none else some (addStream w inc)

theorem updateConn_rejects_zero (w : FlowState) :
    updateConn w 0 = none := by simp [updateConn]

theorem updateStream_rejects_zero (w : FlowState) :
    updateStream w 0 = none := by simp [updateStream]

theorem updateConn_increases (w : FlowState) (inc : Nat) (w' : FlowState)
    (h : updateConn w inc = some w') :
    w.connWindow < w'.connWindow ∧ w'.streamWindow = w.streamWindow := by
  unfold updateConn at h
  split at h
  · contradiction
  · rename_i hne
    simp only [Option.some.injEq] at h
    subst h
    unfold addConn
    constructor
    · have hpos : 0 < inc := by omega
      simp
      omega
    · rfl

theorem updateStream_increases (w : FlowState) (inc : Nat) (w' : FlowState)
    (h : updateStream w inc = some w') :
    w.streamWindow < w'.streamWindow ∧ w'.connWindow = w.connWindow := by
  unfold updateStream at h
  split at h
  · contradiction
  · rename_i hne
    simp only [Option.some.injEq] at h
    subst h
    unfold addStream
    constructor
    · have hpos : 0 < inc := by omega
      simp
      omega
    · rfl

/-- Applying SETTINGS_INITIAL_WINDOW_SIZE delta to the stream send window
    (source: `ss.send_window += conn.peer_initial_window - old_window`). -/
def applySettingsWindow (w : FlowState) (old new : Nat) : FlowState :=
  { w with streamWindow := w.streamWindow + new - old }

theorem applySettingsWindow_stream (w : FlowState) (old new : Nat) :
    (applySettingsWindow w old new).streamWindow = w.streamWindow + new - old := rfl

theorem applySettingsWindow_ge (w : FlowState) (old new : Nat)
    (h : old ≤ new) :
    w.streamWindow ≤ (applySettingsWindow w old new).streamWindow := by
  rw [applySettingsWindow_stream]
  have hle : old ≤ w.streamWindow + new := by omega
  have hsub : w.streamWindow + new - old = w.streamWindow + (new - old) := by
    omega
  rw [hsub]
  omega

theorem applySettingsWindow_equation (w : FlowState) (old new : Nat)
    (h : old ≤ new) :
    (applySettingsWindow w old new).streamWindow + old = w.streamWindow + new := by
  rw [applySettingsWindow_stream]
  have hle : old ≤ w.streamWindow + new := by omega
  rw [Nat.sub_add_cancel hle]

theorem applySettingsWindow_conn (w : FlowState) (old new : Nat) :
    (applySettingsWindow w old new).connWindow = w.connWindow := by
  rfl

theorem sendChunk_after_stream_update (w : FlowState) (inc n : Nat)
    (h : 0 < inc) (hn : n ≤ inc) (hconn : n ≤ w.connWindow) :
    sendChunk (addStream w inc) n ≠ none := by
  unfold sendChunk addStream
  simp
  constructor
  · exact hconn
  · omega

/-- With both windows replenished by WINDOW_UPDATE, a blocked sender can make
    progress again. -/
theorem replenished_send_progress (w : FlowState) (n : Nat)
    (h : 0 < n) :
    ∃ w', sendChunk (addStream (addConn w n) n) n = some w' := by
  apply sendChunk_succeeds
  constructor <;> simp [addConn, addStream] <;> omega

/-- A frame sequence that sends `n` then receives SETTINGS increasing the
    initial window from `old` to `new` keeps the stream window consistent:
    the delta is added after the send. -/
theorem send_then_settings_window (w : FlowState) (n old new : Nat)
    (w' : FlowState) (h : sendChunk w n = some w') (hge : old ≤ new) :
    (applySettingsWindow w' old new).streamWindow =
      w.streamWindow - n + (new - old) := by
  have hs := sendChunk_spec w n w' h
  rw [applySettingsWindow_stream]
  have hle : old ≤ w'.streamWindow + new := by omega
  have hsub : w'.streamWindow + new - old = w'.streamWindow + (new - old) := by
    omega
  rw [hsub]
  have hsw : w'.streamWindow + n = w.streamWindow := hs.2.2.2
  omega


-- ===========================================================================
-- 6. HPACK encoder dynamic-table size growth (nethttp_hpack_encoder_*)
-- ===========================================================================

structure EncoderState where
  table : List Entry
  maxSize : Nat
  allowed : Nat
  pending : Bool

def EncoderState.wellFormed (s : EncoderState) : Prop :=
  s.maxSize ≤ s.allowed ∧ entriesSize s.table ≤ s.maxSize

/-- `nethttp_hpack_encoder_new_with_limit`: begin at the peer's ceiling
    rather than hard-capping at 4096, announcing sizes other than the RFC
    initial 4096 at the start of the first header block. -/
def newEncoderWithLimit (limit : Nat) : EncoderState :=
  { table := [], maxSize := limit, allowed := limit, pending := decide (limit ≠ 4096) }

theorem newEncoderWithLimit_max (limit : Nat) :
    (newEncoderWithLimit limit).maxSize = limit := rfl

theorem newEncoderWithLimit_allowed (limit : Nat) :
    (newEncoderWithLimit limit).allowed = limit := rfl

theorem newEncoderWithLimit_wellFormed (limit : Nat) :
    (newEncoderWithLimit limit).wellFormed := by
  unfold EncoderState.wellFormed newEncoderWithLimit entriesSize
  exact ⟨Nat.le_refl limit, Nat.zero_le limit⟩

theorem newEncoderWithLimit_pending_of_ne (limit : Nat) (h : limit ≠ 4096) :
    (newEncoderWithLimit limit).pending = true := by
  simp [newEncoderWithLimit, h]

theorem newEncoderWithLimit_pending_4096 :
    (newEncoderWithLimit 4096).pending = false := by decide

theorem newEncoderWithLimit_large (limit : Nat) (h : 4096 < limit) :
    (newEncoderWithLimit limit).maxSize = limit ∧
    (newEncoderWithLimit limit).allowed = limit ∧
    (newEncoderWithLimit limit).pending = true := by
  have hne : limit ≠ 4096 := by omega
  exact ⟨rfl, rfl, newEncoderWithLimit_pending_of_ne limit hne⟩

/-- `nethttp_hpack_encoder_set_max_size`: reject updates above the peer's
    allowed maximum and evict when accepted. -/
def setMaxSize (s : EncoderState) (size : Nat) : Option EncoderState :=
  if size ≤ s.allowed then
    some { table := evict size s.table, maxSize := size, allowed := s.allowed, pending := true }
  else none

theorem setMaxSize_rejects (s : EncoderState) (size : Nat) (h : s.allowed < size) :
    setMaxSize s size = none := by
  have hnot : ¬ size ≤ s.allowed := by omega
  simp [setMaxSize, hnot]

theorem setMaxSize_accepts_fields (s : EncoderState) (size : Nat) (r : EncoderState)
    (h : setMaxSize s size = some r) :
    r.table = evict size s.table ∧ r.maxSize = size ∧
    r.allowed = s.allowed ∧ r.pending = true := by
  unfold setMaxSize at h
  split at h
  · simp only [Option.some.injEq] at h
    subst h
    exact ⟨rfl, rfl, rfl, rfl⟩
  · contradiction

theorem setMaxSize_accepts_fits (s : EncoderState) (size : Nat) (r : EncoderState)
    (h : setMaxSize s size = some r) :
    entriesSize r.table ≤ r.maxSize := by
  have hf := setMaxSize_accepts_fields s size r h
  rw [hf.1, hf.2.1]
  exact evict_size_le size s.table

theorem setMaxSize_accepts_mem_old (s : EncoderState) (size : Nat) (r : EncoderState)
    (h : setMaxSize s size = some r) (x : Entry) (hx : x ∈ r.table) : x ∈ s.table := by
  have hf := setMaxSize_accepts_fields s size r h
  rw [hf.1] at hx
  exact evict_mem_old size s.table x hx

/-- `nethttp_hpack_encoder_sync_limit`: shrink/evict on a smaller peer limit,
    grow up to a larger peer limit when the encoder was using the previous
    allowance, and otherwise only adjust the recorded allowance. -/
def syncLimit (s : EncoderState) (newAllowed : Nat) : EncoderState :=
  if s.maxSize > newAllowed then
    { s with table := evict newAllowed s.table, maxSize := newAllowed,
             allowed := newAllowed, pending := true }
  else if newAllowed > s.maxSize ∧ newAllowed > s.allowed ∧ s.maxSize = s.allowed then
    { s with maxSize := newAllowed, allowed := newAllowed, pending := true }
  else
    { s with allowed := newAllowed }

theorem syncLimit_wellFormed (s : EncoderState) (newAllowed : Nat)
    (h : s.wellFormed) : (syncLimit s newAllowed).wellFormed := by
  rcases h with ⟨hmax, hentries⟩
  by_cases hgt : s.maxSize > newAllowed
  · have hs : syncLimit s newAllowed =
        { table := evict newAllowed s.table, maxSize := newAllowed,
          allowed := newAllowed, pending := true } := by
      simp [syncLimit, hgt]
    rw [hs]
    change newAllowed ≤ newAllowed ∧ entriesSize (evict newAllowed s.table) ≤ newAllowed
    exact ⟨Nat.le_refl newAllowed, evict_size_le newAllowed s.table⟩
  · by_cases hgrow : newAllowed > s.maxSize ∧ newAllowed > s.allowed ∧ s.maxSize = s.allowed
    · have hstop : ¬ newAllowed < s.allowed := by omega
      have hs : syncLimit s newAllowed =
          { s with maxSize := newAllowed, allowed := newAllowed, pending := true } := by
        simp [syncLimit, hgt, hgrow, hstop]
      rw [hs]
      change newAllowed ≤ newAllowed ∧ entriesSize s.table ≤ newAllowed
      exact ⟨Nat.le_refl newAllowed, by omega⟩
    · have hs : syncLimit s newAllowed = { s with allowed := newAllowed } := by
        simp [syncLimit, hgt, hgrow]
      rw [hs]
      change s.maxSize ≤ newAllowed ∧ entriesSize s.table ≤ s.maxSize
      exact ⟨by omega, hentries⟩

theorem syncLimit_shrinks (s : EncoderState) (newAllowed : Nat)
    (hgt : s.maxSize > newAllowed) :
    (syncLimit s newAllowed).table = evict newAllowed s.table ∧
    (syncLimit s newAllowed).maxSize = newAllowed ∧
    (syncLimit s newAllowed).allowed = newAllowed ∧
    (syncLimit s newAllowed).pending = true := by
  unfold syncLimit
  simp [hgt]

theorem syncLimit_shrink_mem_old (s : EncoderState) (newAllowed : Nat)
    (hgt : s.maxSize > newAllowed) (x : Entry)
    (hx : x ∈ (syncLimit s newAllowed).table) : x ∈ s.table := by
  have hf := syncLimit_shrinks s newAllowed hgt
  rw [hf.1] at hx
  exact evict_mem_old newAllowed s.table x hx

theorem syncLimit_grows (s : EncoderState) (newAllowed : Nat)
    (hgt : newAllowed > s.maxSize) (hallow : newAllowed > s.allowed)
    (heq : s.maxSize = s.allowed) :
    (syncLimit s newAllowed).table = s.table ∧
    (syncLimit s newAllowed).maxSize = newAllowed ∧
    (syncLimit s newAllowed).allowed = newAllowed ∧
    (syncLimit s newAllowed).pending = true := by
  have hnot : ¬ s.maxSize > newAllowed := by omega
  have hstop : ¬ newAllowed < s.allowed := by omega
  have hg : newAllowed > s.maxSize ∧ newAllowed > s.allowed ∧ s.maxSize = s.allowed :=
    ⟨hgt, hallow, heq⟩
  have hs : syncLimit s newAllowed =
      { table := s.table, maxSize := newAllowed, allowed := newAllowed, pending := true } := by
    simp [syncLimit, hnot, hg, hstop]
  rw [hs]
  exact ⟨rfl, rfl, rfl, rfl⟩

theorem syncLimit_grows_from_4096 (newAllowed : Nat) (h : 4096 < newAllowed) :
    (syncLimit (newEncoderWithLimit 4096) newAllowed).maxSize = newAllowed ∧
    (syncLimit (newEncoderWithLimit 4096) newAllowed).pending = true := by
  have hgt : newAllowed > (newEncoderWithLimit 4096).maxSize := by
    change newAllowed > 4096
    exact h
  have hallow : newAllowed > (newEncoderWithLimit 4096).allowed := by
    change newAllowed > 4096
    exact h
  have hg := syncLimit_grows (newEncoderWithLimit 4096) newAllowed hgt hallow rfl
  exact ⟨hg.2.1, hg.2.2.2⟩

theorem syncLimit_not_capped_at_4096 :
    (syncLimit (newEncoderWithLimit 4096) 16384).maxSize = 16384 :=
  (syncLimit_grows_from_4096 16384 (by decide)).1

theorem syncLimit_idempotent (s : EncoderState) (a : Nat) :
    syncLimit (syncLimit s a) a = syncLimit s a := by
  by_cases hgt : s.maxSize > a
  · have h1 : syncLimit s a =
        { s with table := evict a s.table, maxSize := a, allowed := a, pending := true } := by
      simp [syncLimit, hgt]
    rw [h1]
    have h2 : syncLimit
        { s with table := evict a s.table, maxSize := a, allowed := a, pending := true } a =
        { s with table := evict a s.table, maxSize := a, allowed := a, pending := true } := by
      simp [syncLimit]
    exact h2
  · by_cases hg : a > s.maxSize ∧ a > s.allowed ∧ s.maxSize = s.allowed
    · have hstop : ¬ a < s.allowed := by omega
      have h1 : syncLimit s a =
          { s with maxSize := a, allowed := a, pending := true } := by
        simp [syncLimit, hgt, hg, hstop]
      rw [h1]
      have h2 : syncLimit { s with maxSize := a, allowed := a, pending := true } a =
          { s with maxSize := a, allowed := a, pending := true } := by
        simp [syncLimit]
      exact h2
    · have hstop : ¬ a < s.maxSize := by omega
      have h1 : syncLimit s a = { s with allowed := a } := by
        simp [syncLimit, hgt, hg]
      rw [h1]
      have h2 : syncLimit { s with allowed := a } a = { s with allowed := a } := by
        simp [syncLimit, hgt, hstop]
      exact h2

/-- Emit a pending dynamic-table size update at the start of a header block
    (mirrors `nethttp_hpack_encoder_encode_headers`). -/
def takePending (s : EncoderState) : Option Nat × EncoderState :=
  if s.pending then (some s.maxSize, { s with pending := false }) else (none, s)

theorem takePending_emits (s : EncoderState) (h : s.pending = true) :
    (takePending s).1 = some s.maxSize ∧
    (takePending s).2.pending = false ∧
    (takePending s).2.maxSize = s.maxSize := by
  simp [takePending, h]

theorem takePending_no_emit (s : EncoderState) (h : s.pending = false) :
    (takePending s).1 = none := by
  simp [takePending, h]

theorem takePending_idempotent (s : EncoderState) :
    (takePending (takePending s).2).1 = none := by
  by_cases h : s.pending <;> simp [takePending, h]

theorem addEntry_oversized_clears (maxSize : Nat) (e : Entry) (es : List Entry)
    (h : e.size > maxSize) : addEntry maxSize e es = [] := by
  simp [addEntry, h]

theorem addEntry_large_fits_grown_table (e : Entry)
    (_h1 : 4096 < e.size) (h2 : e.size ≤ 16384) :
    (addEntry 16384 e []).head? = some e :=
  addEntry_head_of_fits 16384 e [] h2


-- ===========================================================================
-- 7. HTTP/2 connection pooling, key isolation, and session eviction
-- ===========================================================================

structure ConnKey where
  scheme : Nat
  host : Nat
  port : Nat
  isTls : Bool
  protocol : Nat
deriving DecidableEq

structure PoolSession where
  key : ConnKey
  closed : Bool
  goawayReceived : Bool
  goawaySent : Bool
  activeStreams : Nat
deriving DecidableEq

/-- Mirrors `nethttp_h2_pool_take`/`put` usability: closed connections, any
    GOAWAY connection, and sessions with an active stream are not pooled. -/
def PoolSession.reusable (s : PoolSession) : Bool :=
  (!s.closed) && (!s.goawayReceived) && (!s.goawaySent) && (s.activeStreams == 0)

theorem reusable_iff (s : PoolSession) :
    s.reusable = true ↔ s.closed = false ∧ s.goawayReceived = false ∧
      s.goawaySent = false ∧ s.activeStreams = 0 := by
  unfold PoolSession.reusable
  cases s.closed <;> cases s.goawayReceived <;> cases s.goawaySent <;>
    simp [beq_iff_eq]

theorem not_reusable_of_closed (s : PoolSession) (h : s.closed = true) :
    s.reusable = false := by
  have hiff := reusable_iff s
  cases hr : s.reusable with
  | false => rfl
  | true =>
      have hc := hiff.mp hr
      rw [h] at hc
      simp at hc

theorem not_reusable_of_goawayReceived (s : PoolSession)
    (h : s.goawayReceived = true) : s.reusable = false := by
  have hiff := reusable_iff s
  cases hr : s.reusable with
  | false => rfl
  | true =>
      have hg := hiff.mp hr
      rw [h] at hg
      simp at hg

theorem not_reusable_of_goawaySent (s : PoolSession)
    (h : s.goawaySent = true) : s.reusable = false := by
  have hiff := reusable_iff s
  cases hr : s.reusable with
  | false => rfl
  | true =>
      have hg := hiff.mp hr
      rw [h] at hg
      simp at hg

theorem not_reusable_of_activeStreams (s : PoolSession)
    (h : s.activeStreams ≠ 0) : s.reusable = false := by
  have hiff := reusable_iff s
  cases hr : s.reusable with
  | false => rfl
  | true =>
      have ha := hiff.mp hr
      have hfalse : False := h ha.2.2.2
      exact hfalse.elim

/-- First matching usable session in a pool list, returning the remaining
    entries in original order (mirrors `nethttp_h2_pool_take`). -/
def takeSession (key : ConnKey) : List PoolSession → Option (PoolSession × List PoolSession)
  | [] => none
  | s :: rest =>
      if s.key = key ∧ s.reusable = true then
        some (s, rest)
      else
        match takeSession key rest with
        | none => none
        | some (picked, rest') => some (picked, s :: rest')

theorem takeSession_some_props (key : ConnKey) (ss : List PoolSession)
    (s : PoolSession) (rest : List PoolSession)
    (h : takeSession key ss = some (s, rest)) :
    s.key = key ∧ s.reusable = true := by
  induction ss generalizing s rest with
  | nil => simp [takeSession] at h
  | cons x xs ih =>
      by_cases hc : x.key = key ∧ x.reusable = true
      · have hstep : takeSession key (x :: xs) = some (x, xs) := by
          simp [takeSession, hc]
        rw [hstep] at h
        simp only [Option.some.injEq] at h
        cases h
        exact hc
      · have hstep : takeSession key (x :: xs) =
            (match takeSession key xs with
             | none => none
             | some (picked, rest') => some (picked, x :: rest')) := by
          simp [takeSession, hc]
        rw [hstep] at h
        cases hx : takeSession key xs with
        | none => simp [hx] at h
        | some pair =>
            cases pair with
            | mk picked rest' =>
                simp only [hx] at h
                simp only [Option.some.injEq] at h
                have hrec := ih picked rest' hx
                cases h
                exact hrec

theorem takeSession_some_key (key ss s rest)
    (h : takeSession key ss = some (s, rest)) : s.key = key :=
  (takeSession_some_props key ss s rest h).1

theorem takeSession_some_reusable (key ss s rest)
    (h : takeSession key ss = some (s, rest)) : s.reusable = true :=
  (takeSession_some_props key ss s rest h).2

theorem takeSession_never_closed (key ss s rest)
    (h : takeSession key ss = some (s, rest)) : s.closed = false := by
  have hr := takeSession_some_reusable key ss s rest h
  have hc := (reusable_iff s).mp hr
  exact hc.1

theorem takeSession_never_goawayReceived (key ss s rest)
    (h : takeSession key ss = some (s, rest)) : s.goawayReceived = false := by
  have hr := takeSession_some_reusable key ss s rest h
  have hc := (reusable_iff s).mp hr
  exact hc.2.1

theorem takeSession_never_goawaySent (key ss s rest)
    (h : takeSession key ss = some (s, rest)) : s.goawaySent = false := by
  have hr := takeSession_some_reusable key ss s rest h
  have hc := (reusable_iff s).mp hr
  exact hc.2.2.1

theorem takeSession_idle (key ss s rest)
    (h : takeSession key ss = some (s, rest)) : s.activeStreams = 0 := by
  have hr := takeSession_some_reusable key ss s rest h
  have hc := (reusable_iff s).mp hr
  exact hc.2.2.2

theorem takeSession_protocol_isolated (key ss s rest)
    (h : takeSession key ss = some (s, rest)) : s.key.protocol = key.protocol := by
  have hk := takeSession_some_key key ss s rest h
  rw [hk]

theorem takeSession_preserves_mem (key ss s rest)
    (h : takeSession key ss = some (s, rest)) :
    s ∈ ss ∧ ∀ x, x ∈ rest → x ∈ ss := by
  induction ss generalizing s rest with
  | nil => simp [takeSession] at h
  | cons x xs ih =>
      by_cases hc : x.key = key ∧ x.reusable = true
      · have hstep : takeSession key (x :: xs) = some (x, xs) := by
          simp [takeSession, hc]
        rw [hstep] at h
        simp only [Option.some.injEq] at h
        cases h
        exact ⟨by simp, by intro y hy; exact List.mem_cons_of_mem x hy⟩
      · have hstep : takeSession key (x :: xs) =
            (match takeSession key xs with
             | none => none
             | some (picked, rest') => some (picked, x :: rest')) := by
          simp [takeSession, hc]
        rw [hstep] at h
        cases hx : takeSession key xs with
        | none => simp [hx] at h
        | some pair =>
            cases pair with
            | mk picked rest' =>
                simp only [hx] at h
                simp only [Option.some.injEq] at h
                have hrec := ih picked rest' hx
                cases h
                constructor
                · exact List.mem_cons_of_mem x hrec.1
                · intro y hy
                  simp only [List.mem_cons] at hy
                  cases hy with
                  | inl hyx => rw [hyx]; simp
                  | inr hymem => exact List.mem_cons_of_mem x (hrec.2 y hymem)

theorem takeSession_some_of_reusable (key : ConnKey) (ss : List PoolSession)
    (x : PoolSession) (hx : x ∈ ss) (hkey : x.key = key) (hreuse : x.reusable = true) :
    ∃ s rest, takeSession key ss = some (s, rest) := by
  induction ss with
  | nil => simp at hx
  | cons y ys ih =>
      simp only [List.mem_cons] at hx
      cases hx with
      | inl hyx =>
          have hykey : y.key = key := by rw [← hyx]; exact hkey
          have hyreuse : y.reusable = true := by rw [← hyx]; exact hreuse
          refine ⟨y, ys, ?_⟩
          simp [takeSession, hykey, hyreuse]
      | inr htail =>
          by_cases hc : y.key = key ∧ y.reusable = true
          · exact ⟨y, ys, by simp [takeSession, hc]⟩
          · have hrec := ih htail
            rcases hrec with ⟨s, rest, heq⟩
            have hstep : takeSession key (y :: ys) =
                (match takeSession key ys with
                 | none => none
                 | some (picked, rest') => some (picked, y :: rest')) := by
              simp [takeSession, hc]
            refine ⟨s, y :: rest, ?_⟩
            rw [hstep]
            simp [heq]

theorem takeSession_none_no_reusable (key : ConnKey) (ss : List PoolSession)
    (h : takeSession key ss = none) :
    ∀ x, x ∈ ss → ¬ (x.key = key ∧ x.reusable = true) := by
  intro x hx hcond
  rcases takeSession_some_of_reusable key ss x hx hcond.1 hcond.2 with ⟨s, rest, hs⟩
  rw [h] at hs
  contradiction

/-- Pool cleanup: discard closed, GOAWAY, and non-idle sessions. -/
def evictUnusable : List PoolSession → List PoolSession
  | [] => []
  | s :: rest =>
      if s.reusable = true then s :: evictUnusable rest else evictUnusable rest

theorem evictUnusable_mem_old (ss : List PoolSession) (x : PoolSession)
    (h : x ∈ evictUnusable ss) : x ∈ ss := by
  induction ss with
  | nil => simp [evictUnusable] at h
  | cons s rest ih =>
      unfold evictUnusable at h
      split at h
      · rename_i hre
        simp only [List.mem_cons] at h
        cases h with
        | inl hx => rw [hx]; simp
        | inr htail => exact List.mem_cons_of_mem s (ih htail)
      · exact List.mem_cons_of_mem s (ih h)

theorem evictUnusable_reusable (ss : List PoolSession) :
    ∀ x, x ∈ evictUnusable ss → x.reusable = true := by
  induction ss with
  | nil => intro x h; simp [evictUnusable] at h
  | cons s rest ih =>
      intro x h
      unfold evictUnusable at h
      split at h
      · rename_i hre
        simp only [List.mem_cons] at h
        cases h with
        | inl hx => rw [hx]; exact hre
        | inr htail => exact ih x htail
      · exact ih x h

theorem evictUnusable_closed_false (ss : List PoolSession) (x : PoolSession)
    (h : x ∈ evictUnusable ss) : x.closed = false :=
  ((reusable_iff x).mp (evictUnusable_reusable ss x h)).1

theorem evictUnusable_goaway_false (ss : List PoolSession) (x : PoolSession)
    (h : x ∈ evictUnusable ss) :
    x.goawayReceived = false ∧ x.goawaySent = false := by
  have hr := (reusable_iff x).mp (evictUnusable_reusable ss x h)
  exact ⟨hr.2.1, hr.2.2.1⟩

theorem evictUnusable_idle (ss : List PoolSession) (x : PoolSession)
    (h : x ∈ evictUnusable ss) : x.activeStreams = 0 :=
  ((reusable_iff x).mp (evictUnusable_reusable ss x h)).2.2.2

-- ===========================================================================
-- 8. GOAWAY last-stream handling (RFC 9113 §6.8)
-- ===========================================================================

/-- Subsequent GOAWAY frames can only lower the last-stream-id. -/
def applyGoAwayLast : Option Nat → Nat → Option Nat
  | none, last => some last
  | some prev, last => some (Nat.min prev last)

theorem applyGoAwayLast_some_le_last (prev : Option Nat) (last : Nat) :
    ∃ q, applyGoAwayLast prev last = some q ∧ q ≤ last := by
  cases prev with
  | none => exact ⟨last, rfl, Nat.le_refl last⟩
  | some p => exact ⟨Nat.min p last, rfl, Nat.min_le_right p last⟩

theorem applyGoAwayLast_none (last : Nat) :
    applyGoAwayLast none last = some last := rfl

theorem applyGoAwayLast_le_prev (prev last q : Nat)
    (h : applyGoAwayLast (some prev) last = some q) : q ≤ prev := by
  unfold applyGoAwayLast at h
  simp only [Option.some.injEq] at h
  rw [← h]
  exact Nat.min_le_left prev last

theorem applyGoAwayLast_le_payload (prev last q : Nat)
    (h : applyGoAwayLast (some prev) last = some q) : q ≤ last := by
  unfold applyGoAwayLast at h
  simp only [Option.some.injEq] at h
  rw [← h]
  exact Nat.min_le_right prev last

/-- Whether stream `streamId` is at or below a received GOAWAY last-stream-id
    and may still complete; with no GOAWAY every stream is accepted. -/
def streamAccepted (last : Option Nat) (streamId : Nat) : Bool :=
  match last with
  | none => true
  | some l => decide (streamId ≤ l)

theorem streamAccepted_none (streamId : Nat) :
    streamAccepted none streamId = true := rfl

theorem streamAccepted_some_eq (last streamId : Nat) :
    streamAccepted (some last) streamId = decide (streamId ≤ last) := rfl

theorem streamAccepted_some_true_iff (last streamId : Nat) :
    streamAccepted (some last) streamId = true ↔ streamId ≤ last := by
  rw [streamAccepted_some_eq]
  simp

theorem streamAccepted_of_le (last streamId : Nat) (h : streamId ≤ last) :
    streamAccepted (some last) streamId = true :=
  (streamAccepted_some_true_iff last streamId).mpr h

theorem streamAccepted_false_of_gt (last streamId : Nat) (h : last < streamId) :
    streamAccepted (some last) streamId = false := by
  have hnot : ¬ streamId ≤ last := by omega
  unfold streamAccepted
  simp [hnot]

theorem streamAccepted_mono (streamId l l' : Nat) (h : l ≤ l')
    (hacc : streamAccepted (some l) streamId = true) :
    streamAccepted (some l') streamId = true := by
  have hle := (streamAccepted_some_true_iff l streamId).mp hacc
  exact (streamAccepted_some_true_iff l' streamId).mpr (by omega)

theorem streamAccepted_antitone (streamId l l' : Nat) (h : l ≤ l')
    (hnot : streamAccepted (some l') streamId = false) :
    streamAccepted (some l) streamId = false := by
  cases hacc : streamAccepted (some l) streamId with
  | false => rfl
  | true =>
      have := streamAccepted_mono streamId l l' h hacc
      rw [hnot] at this
      contradiction

/-- A GOAWAY frame evicts the connection from the idle pool even if the
    in-flight stream at or below last-stream-id is allowed to finish. -/
theorem goaway_session_not_reusable (s : PoolSession)
    (h : s.goawayReceived = true) : s.reusable = false :=
  not_reusable_of_goawayReceived s h

-- ===========================================================================
-- 9. SETTINGS_MAX_CONCURRENT_STREAMS enforcement
-- ===========================================================================

def canOpenStream (active max : Nat) : Bool := decide (active < max)

def openStream (active max : Nat) : Option Nat :=
  if active < max then some (active + 1) else none

def closeStream (active : Nat) : Nat := active - 1

theorem canOpenStream_true_iff (active max : Nat) :
    canOpenStream active max = true ↔ active < max := by
  unfold canOpenStream
  simp

theorem openStream_none_of_ge (active max : Nat) (h : max ≤ active) :
    openStream active max = none := by
  have hnot : ¬ active < max := by omega
  simp [openStream, hnot]

theorem openStream_some_of_lt (active max : Nat) (h : active < max) :
    openStream active max = some (active + 1) := by
  simp [openStream, h]

theorem openStream_some_props (active max next : Nat)
    (h : openStream active max = some next) :
    next = active + 1 ∧ next ≤ max := by
  unfold openStream at h
  split at h
  · rename_i hlt
    simp only [Option.some.injEq] at h
    subst h
    exact ⟨rfl, Nat.succ_le_of_lt hlt⟩
  · contradiction

theorem openStream_increases (active max next : Nat)
    (h : openStream active max = some next) : active < next := by
  have hp := openStream_some_props active max next h
  omega

theorem openStream_le_max (active max next : Nat)
    (h : openStream active max = some next) : next ≤ max :=
  (openStream_some_props active max next h).2

theorem openStream_zero_max (active : Nat) : openStream active 0 = none :=
  openStream_none_of_ge active 0 (Nat.zero_le active)

theorem openStream_at_limit (max : Nat) : openStream max max = none :=
  openStream_none_of_ge max max (Nat.le_refl max)

theorem closeStream_le (active : Nat) : closeStream active ≤ active := by
  unfold closeStream
  exact Nat.sub_le active 1

theorem closeStream_after_open (active : Nat) :
    closeStream (active + 1) = active := by
  unfold closeStream
  omega


-- ===========================================================================
-- 10. Frame stashing (client/server future-stream buffering)
-- ===========================================================================

structure StreamFrame where
  streamId : Nat
  kind : Nat
deriving DecidableEq

/-- Frames on stream 0 (connection control) or the active target stream are
    handled now; all other stream frames are deferred/stashed. -/
def isTargetFrame (target : Nat) (f : StreamFrame) : Bool :=
  decide (f.streamId = 0 ∨ f.streamId = target)

theorem isTargetFrame_true_iff (target : Nat) (f : StreamFrame) :
    isTargetFrame target f = true ↔ f.streamId = 0 ∨ f.streamId = target := by
  unfold isTargetFrame
  simp

def partitionFrames (target : Nat) : List StreamFrame → List StreamFrame × List StreamFrame
  | [] => ([], [])
  | f :: rest =>
      let p := partitionFrames target rest
      if isTargetFrame target f then (f :: p.1, p.2) else (p.1, f :: p.2)

theorem partitionFrames_fst_target (target : Nat) :
    ∀ (fs : List StreamFrame) (f : StreamFrame),
      f ∈ (partitionFrames target fs).1 → f.streamId = 0 ∨ f.streamId = target := by
  intro fs
  induction fs with
  | nil => intro f h; simp [partitionFrames] at h
  | cons x xs ih =>
      intro f h
      unfold partitionFrames at h
      split at h
      · rename_i hx
        simp only [List.mem_cons] at h
        cases h with
        | inl hfx => rw [hfx]; exact (isTargetFrame_true_iff target x).mp hx
        | inr htail => exact ih f htail
      · exact ih f h

theorem partitionFrames_snd_other (target : Nat) :
    ∀ (fs : List StreamFrame) (f : StreamFrame),
      f ∈ (partitionFrames target fs).2 →
        f.streamId ≠ 0 ∧ f.streamId ≠ target := by
  intro fs
  induction fs with
  | nil => intro f h; simp [partitionFrames] at h
  | cons x xs ih =>
      intro f h
      unfold partitionFrames at h
      split at h
      · rename_i hx
        exact ih f h
      · rename_i hx
        simp only [List.mem_cons] at h
        cases h with
        | inl hfx =>
            rw [hfx]
            constructor
            · intro h0
              have htrue : isTargetFrame target x = true :=
                (isTargetFrame_true_iff target x).mpr (Or.inl h0)
              rw [htrue] at hx
              contradiction
            · intro ht
              have htrue : isTargetFrame target x = true :=
                (isTargetFrame_true_iff target x).mpr (Or.inr ht)
              rw [htrue] at hx
              contradiction
        | inr htail => exact ih f htail

theorem partitionFrames_length (target : Nat) (fs : List StreamFrame) :
    (partitionFrames target fs).1.length + (partitionFrames target fs).2.length = fs.length := by
  induction fs with
  | nil => rfl
  | cons x xs ih =>
      unfold partitionFrames
      split <;> simp [ih, Nat.add_assoc, Nat.add_comm, Nat.add_left_comm]

theorem partitionFrames_mem (target : Nat) (fs : List StreamFrame) (f : StreamFrame) :
    f ∈ fs ↔ f ∈ (partitionFrames target fs).1 ∨ f ∈ (partitionFrames target fs).2 := by
  induction fs with
  | nil => simp [partitionFrames]
  | cons x xs ih =>
      unfold partitionFrames
      split <;> simp [ih, or_assoc, or_left_comm, or_comm]

/-- Sequential server multiplex queue: remove the first fully buffered ready
    stream for dispatch while preserving every other queued stream. -/
structure QueuedStream where
  streamId : Nat
  ready : Bool
deriving DecidableEq

def popFirstReady : List QueuedStream → Option (QueuedStream × List QueuedStream)
  | [] => none
  | s :: rest =>
      if s.ready = true then some (s, rest)
      else
        match popFirstReady rest with
        | none => none
        | some (picked, rest') => some (picked, s :: rest')

theorem popFirstReady_some_props (qss : List QueuedStream) (s : QueuedStream)
    (rest : List QueuedStream) (h : popFirstReady qss = some (s, rest)) :
    s.ready = true ∧ s ∈ qss ∧ (∀ x, x ∈ rest → x ∈ qss) ∧ rest.length + 1 = qss.length := by
  induction qss generalizing s rest with
  | nil => simp [popFirstReady] at h
  | cons x xs ih =>
      by_cases hc : x.ready = true
      · have hstep : popFirstReady (x :: xs) = some (x, xs) := by
          simp [popFirstReady, hc]
        rw [hstep] at h
        simp only [Option.some.injEq] at h
        cases h
        exact ⟨hc, by simp, by intro y hy; exact List.mem_cons_of_mem x hy, by simp⟩
      · have hstep : popFirstReady (x :: xs) =
            (match popFirstReady xs with
             | none => none
             | some (picked, rest') => some (picked, x :: rest')) := by
          simp [popFirstReady, hc]
        rw [hstep] at h
        cases hx : popFirstReady xs with
        | none => simp [hx] at h
        | some pair =>
            cases pair with
            | mk picked rest' =>
                simp only [hx] at h
                simp only [Option.some.injEq] at h
                have hrec := ih picked rest' hx
                have hu : picked = s := congrArg Prod.fst h
                have hr : x :: rest' = rest := congrArg Prod.snd h
                refine ⟨?_, ?_, ?_, ?_⟩
                · rw [← hu]; exact hrec.1
                · rw [← hu]; exact List.mem_cons_of_mem x hrec.2.1
                · intro y hy
                  rw [← hr] at hy
                  simp only [List.mem_cons] at hy
                  cases hy with
                  | inl hyx => rw [hyx]; simp
                  | inr hymem => exact List.mem_cons_of_mem x (hrec.2.2.1 y hymem)
                · have hlen := hrec.2.2.2
                  rw [← hr]
                  simp only [List.length_cons]
                  omega

theorem popFirstReady_some_ready (qss s rest)
    (h : popFirstReady qss = some (s, rest)) : s.ready = true :=
  (popFirstReady_some_props qss s rest h).1

theorem popFirstReady_some_mem (qss s rest)
    (h : popFirstReady qss = some (s, rest)) : s ∈ qss :=
  (popFirstReady_some_props qss s rest h).2.1

theorem popFirstReady_some_rest_mem (qss s rest)
    (h : popFirstReady qss = some (s, rest)) :
    ∀ x, x ∈ rest → x ∈ qss :=
  (popFirstReady_some_props qss s rest h).2.2.1

theorem popFirstReady_some_removes_one (qss s rest)
    (h : popFirstReady qss = some (s, rest)) : rest.length + 1 = qss.length :=
  (popFirstReady_some_props qss s rest h).2.2.2

theorem popFirstReady_some_of_ready (qss : List QueuedStream) (x : QueuedStream)
    (hx : x ∈ qss) (hr : x.ready = true) :
    ∃ s rest, popFirstReady qss = some (s, rest) := by
  induction qss with
  | nil => simp at hx
  | cons y ys ih =>
      simp only [List.mem_cons] at hx
      cases hx with
      | inl hyx =>
          have hyready : y.ready = true := by rw [← hyx]; exact hr
          exact ⟨y, ys, by simp [popFirstReady, hyready]⟩
      | inr htail =>
          by_cases hc : y.ready = true
          · exact ⟨y, ys, by simp [popFirstReady, hc]⟩
          · have hrec := ih htail
            rcases hrec with ⟨s, rest, heq⟩
            have hstep : popFirstReady (y :: ys) =
                (match popFirstReady ys with
                 | none => none
                 | some (picked, rest') => some (picked, y :: rest')) := by
              simp [popFirstReady, hc]
            refine ⟨s, y :: rest, ?_⟩
            rw [hstep]
            simp [heq]

theorem popFirstReady_none_not_ready (qss : List QueuedStream)
    (h : popFirstReady qss = none) :
    ∀ x, x ∈ qss → x.ready = false := by
  intro x hx
  cases hr : x.ready with
  | false => rfl
  | true =>
      rcases popFirstReady_some_of_ready qss x hx hr with ⟨s, rest, hs⟩
      rw [h] at hs
      contradiction

-- ===========================================================================
-- 11. Multi-stream SETTINGS_INITIAL_WINDOW_SIZE synchronization
-- ===========================================================================

/-- Update a stream's send window when the connection's initial stream window
    changes; the `initialUsed` marker makes repeated synchronization
    idempotent (mirrors the server queue's per-stream window sync). -/
def syncInitialWindow (initialUsed sendWindow newInitial : Nat) : Nat × Nat :=
  if initialUsed = newInitial then (sendWindow, initialUsed)
  else (sendWindow + newInitial - initialUsed, newInitial)

theorem syncInitialWindow_idempotent (initialUsed sendWindow newInitial : Nat) :
    let p := syncInitialWindow initialUsed sendWindow newInitial
    syncInitialWindow p.2 p.1 newInitial = p := by
  unfold syncInitialWindow
  by_cases h : initialUsed = newInitial
  · simp [h]
  · simp [h]

theorem syncInitialWindow_increase (old new sendWindow : Nat) (h : old ≤ new) :
    (syncInitialWindow old sendWindow new).2 = new ∧
    (syncInitialWindow old sendWindow new).1 = sendWindow + (new - old) := by
  unfold syncInitialWindow
  by_cases heq : old = new
  · simp [heq]
  · have hsub : sendWindow + new - old = sendWindow + (new - old) := by omega
    simp [heq, hsub]

theorem syncInitialWindow_increases (old new sendWindow : Nat) (h : old ≤ new) :
    sendWindow ≤ (syncInitialWindow old sendWindow new).1 := by
  have hi := syncInitialWindow_increase old new sendWindow h
  rw [hi.2]
  omega

def syncStreamList (newInitial : Nat) (streams : List (Nat × Nat)) : List (Nat × Nat) :=
  streams.map (fun p => syncInitialWindow p.2 p.1 newInitial)

theorem syncStreamList_length (newInitial : Nat) (streams : List (Nat × Nat)) :
    (syncStreamList newInitial streams).length = streams.length := by
  unfold syncStreamList
  exact List.length_map _

theorem syncStreamList_all_updated (newInitial : Nat) (streams : List (Nat × Nat)) :
    ∀ p, p ∈ syncStreamList newInitial streams → p.2 = newInitial := by
  intro p hp
  unfold syncStreamList at hp
  rw [List.mem_map] at hp
  rcases hp with ⟨q, hq, rfl⟩
  unfold syncInitialWindow
  by_cases h : q.2 = newInitial
  · simp [h]
  · simp [h]

theorem syncStreamList_idempotent (newInitial : Nat) (streams : List (Nat × Nat)) :
    syncStreamList newInitial (syncStreamList newInitial streams) =
      syncStreamList newInitial streams := by
  unfold syncStreamList
  rw [List.map_map]
  apply List.map_congr_left
  intro p hp
  rcases p with ⟨sw, used⟩
  dsimp only [Function.comp]
  exact syncInitialWindow_idempotent used sw newInitial

-- ===========================================================================
-- 12. Multiplexed stream tables, frame routing, and concurrent admission /
--     flow accounting
-- ===========================================================================

/-- Per-stream state in a multiplexed HTTP/2 session: lifecycle flags, send
    window accounting, response accumulation, and stream error status. -/
structure MuxStream where
  streamId : Nat
  active : Bool
  done : Bool
  sawByte : Bool
  sendWindow : Nat
  initialWindowUsed : Nat
  respBodyLen : Nat
  respEnded : Bool
  errorCode : Option Nat
deriving DecidableEq

def findStream (id : Nat) : List MuxStream → Option MuxStream
  | [] => none
  | s :: rest => if s.streamId = id then some s else findStream id rest

def updateMuxStream (id : Nat) (f : MuxStream → MuxStream) :
    List MuxStream → List MuxStream
  | [] => []
  | s :: rest =>
      if s.streamId = id then f s :: rest else s :: updateMuxStream id f rest

theorem updateMuxStream_length (id : Nat) (f : MuxStream → MuxStream)
    (ss : List MuxStream) :
    (updateMuxStream id f ss).length = ss.length := by
  induction ss with
  | nil => rfl
  | cons s rest ih =>
      by_cases hc : s.streamId = id
      · simp [updateMuxStream, hc, ih]
      · simp [updateMuxStream, hc, ih]

theorem updateMuxStream_map_id (id : Nat) (f : MuxStream → MuxStream)
    (ss : List MuxStream) (hf : ∀ s, (f s).streamId = s.streamId) :
    (updateMuxStream id f ss).map MuxStream.streamId = ss.map MuxStream.streamId := by
  induction ss with
  | nil => rfl
  | cons s rest ih =>
      by_cases hc : s.streamId = id
      · simp [updateMuxStream, hc, hf s, ih]
      · simp [updateMuxStream, hc, ih]

theorem updateMuxStream_find_target (id : Nat) (f : MuxStream → MuxStream)
    (ss : List MuxStream) (hf : ∀ s, (f s).streamId = s.streamId) :
    findStream id (updateMuxStream id f ss) = (findStream id ss).map f := by
  induction ss with
  | nil => rfl
  | cons s rest ih =>
      by_cases hc : s.streamId = id
      · simp [updateMuxStream, findStream, hc, hf s]
      · simp [updateMuxStream, findStream, hc, ih]

theorem updateMuxStream_find_other (j id : Nat) (f : MuxStream → MuxStream)
    (ss : List MuxStream) (h : j ≠ id)
    (hf : ∀ s, (f s).streamId = s.streamId) :
    findStream j (updateMuxStream id f ss) = findStream j ss := by
  induction ss with
  | nil => rfl
  | cons s rest ih =>
      by_cases hc : s.streamId = id
      · have hne_id : id ≠ j := Ne.symm h
        have hne_f : (f s).streamId ≠ j := by
          rw [hf s, hc]
          exact hne_id
        simp [updateMuxStream, findStream, hc, hne_id, hne_f]
      · simp [updateMuxStream, findStream, hc, ih]

theorem updateMuxStream_idem (id : Nat) (f g : MuxStream → MuxStream)
    (ss : List MuxStream)
    (hgid : ∀ s, (g s).streamId = s.streamId)
    (hfg : ∀ s, f (g s) = g s) :
    updateMuxStream id f (updateMuxStream id g ss) = updateMuxStream id g ss := by
  induction ss with
  | nil => rfl
  | cons s rest ih =>
      by_cases hc : s.streamId = id
      · simp [updateMuxStream, hc, hgid s, hfg s]
      · simp [updateMuxStream, hc, ih]

/-- Routing of one incoming stream frame to its stream entry.
    `kind`: 0 = DATA, 1 = response HEADERS, 2 = RST_STREAM, 3 = END_STREAM. -/
def applyFrame (kind payload : Nat) (s : MuxStream) : MuxStream :=
  if s.active = false then s
  else
    match kind with
    | 0 =>
        { s with
          respBodyLen := s.respBodyLen + payload
          sawByte := s.sawByte || decide (payload > 0) }
    | 1 => { s with respEnded := true }
    | 2 => { s with active := false, done := true, errorCode := some payload }
    | 3 => { s with done := true, respEnded := true }
    | _ => s

theorem applyFrame_preserves_id (kind payload : Nat) (s : MuxStream) :
    (applyFrame kind payload s).streamId = s.streamId := by
  unfold applyFrame
  by_cases ha : s.active = false
  · simp [ha]
  · simp [ha]
    split <;> rfl

theorem applyFrame_inactive_noop (kind payload : Nat) (s : MuxStream)
    (h : s.active = false) : applyFrame kind payload s = s := by
  simp [applyFrame, h]

theorem applyFrame_data_active (payload : Nat) (s : MuxStream)
    (h : s.active = true) :
    (applyFrame 0 payload s).active = true ∧
    (applyFrame 0 payload s).respBodyLen = s.respBodyLen + payload ∧
    (applyFrame 0 payload s).sawByte = (s.sawByte || decide (payload > 0)) := by
  simp [applyFrame, h]

theorem applyFrame_reset_active (code : Nat) (s : MuxStream)
    (h : s.active = true) :
    (applyFrame 2 code s).active = false ∧
    (applyFrame 2 code s).done = true ∧
    (applyFrame 2 code s).errorCode = some code := by
  simp [applyFrame, h]

theorem applyFrame_reset_inactive (code : Nat) (s : MuxStream) :
    (applyFrame 2 code s).active = false := by
  by_cases ha : s.active = false
  · simp [applyFrame, ha]
  · simp [applyFrame, ha]

theorem applyFrame_data_after_reset (code payload : Nat) (s : MuxStream) :
    applyFrame 0 payload (applyFrame 2 code s) = applyFrame 2 code s :=
  applyFrame_inactive_noop 0 payload (applyFrame 2 code s)
    (applyFrame_reset_inactive code s)

/-- Connection-level (`sid = 0`) frames leave the stream table untouched;
    stream frames update only the matching stream entry. -/
def routeFrame (sid kind payload : Nat) (ss : List MuxStream) : List MuxStream :=
  if sid = 0 then ss else updateMuxStream sid (applyFrame kind payload) ss

theorem routeFrame_control (kind payload : Nat) (ss : List MuxStream) :
    routeFrame 0 kind payload ss = ss := by
  simp [routeFrame]

theorem routeFrame_length (sid kind payload : Nat) (ss : List MuxStream) :
    (routeFrame sid kind payload ss).length = ss.length := by
  unfold routeFrame
  by_cases h0 : sid = 0
  · simp [h0]
  · simp [h0, updateMuxStream_length]

theorem routeFrame_map_id (sid kind payload : Nat) (ss : List MuxStream) :
    (routeFrame sid kind payload ss).map MuxStream.streamId =
      ss.map MuxStream.streamId := by
  unfold routeFrame
  by_cases h0 : sid = 0
  · simp [h0]
  · simp [h0, updateMuxStream_map_id sid (applyFrame kind payload) ss
      (applyFrame_preserves_id kind payload)]

theorem routeFrame_find_target (sid kind payload : Nat) (ss : List MuxStream)
    (h : sid ≠ 0) :
    findStream sid (routeFrame sid kind payload ss) =
      (findStream sid ss).map (applyFrame kind payload) := by
  unfold routeFrame
  rw [if_neg h]
  exact updateMuxStream_find_target sid (applyFrame kind payload) ss
    (applyFrame_preserves_id kind payload)

theorem routeFrame_find_other (j sid kind payload : Nat) (ss : List MuxStream)
    (h : j ≠ sid) :
    findStream j (routeFrame sid kind payload ss) = findStream j ss := by
  unfold routeFrame
  by_cases h0 : sid = 0
  · simp [h0]
  · rw [if_neg h0]
    exact updateMuxStream_find_other j sid (applyFrame kind payload) ss h
      (applyFrame_preserves_id kind payload)

theorem routeFrame_data_after_reset (sid code payload : Nat)
    (ss : List MuxStream) (h : sid ≠ 0) :
    routeFrame sid 0 payload (routeFrame sid 2 code ss) =
      routeFrame sid 2 code ss := by
  unfold routeFrame
  simp only [if_neg h]
  apply updateMuxStream_idem sid (applyFrame 0 payload) (applyFrame 2 code) ss
  · exact applyFrame_preserves_id 2 code
  · intro s
    exact applyFrame_data_after_reset code payload s

/-- Concurrent admission of `n` streams under a peer concurrency limit. -/
def openN (active max : Nat) : Nat → Option Nat
  | 0 => some active
  | n + 1 =>
      match openStream active max with
      | none => none
      | some a => openN a max n

theorem openN_some_eq (active max n a : Nat) (hle : active ≤ max)
    (h : openN active max n = some a) :
    a = active + n ∧ active + n ≤ max := by
  induction n generalizing active a with
  | zero =>
      simp [openN] at h
      subst a
      exact ⟨by omega, by omega⟩
  | succ n ih =>
      unfold openN at h
      cases hopen : openStream active max with
      | none => simp [hopen] at h
      | some a0 =>
          simp only [hopen] at h
          have hp := openStream_some_props active max a0 hopen
          have hrec := ih a0 a hp.2 h
          omega

theorem openN_complete_of_le (active max n : Nat)
    (h : active + n ≤ max) : openN active max n = some (active + n) := by
  induction n generalizing active with
  | zero => simp [openN]
  | succ n ih =>
      have hlt : active < max := by omega
      unfold openN
      rw [openStream_some_of_lt active max hlt]
      have hrec : openN (active + 1) max n = some (active + 1 + n) := by
        apply ih
        omega
      simpa [Nat.add_assoc, Nat.add_comm, Nat.add_left_comm] using hrec

theorem openN_none_of_exceeds (active max n : Nat) (hle : active ≤ max)
    (h : max < active + n) : openN active max n = none := by
  induction n generalizing active with
  | zero =>
      exfalso
      omega
  | succ n ih =>
      by_cases hge : max ≤ active
      · have hnone := openStream_none_of_ge active max hge
        simp [openN, hnone]
      · have hlt : active < max := by omega
        have hle' : active + 1 ≤ max := by omega
        simp [openN, openStream_some_of_lt active max hlt]
        apply ih (active + 1) hle'
        omega

def closeN (active : Nat) : Nat → Nat
  | 0 => active
  | n + 1 => closeN (closeStream active) n

theorem closeN_eq_of_le (active n : Nat) (h : n ≤ active) :
    closeN active n = active - n := by
  induction n generalizing active with
  | zero => simp [closeN]
  | succ n ih =>
      unfold closeN
      have hcs : closeStream active = active - 1 := rfl
      rw [hcs]
      rw [ih (active - 1) (by omega)]
      omega

theorem openN_then_closeN (active max n : Nat) (h : active + n ≤ max) :
    (openN active max n).map (fun a => closeN a n) = some active := by
  rw [openN_complete_of_le active max n h]
  simp only [Option.map_some]
  rw [closeN_eq_of_le (active + n) n (by omega)]
  rw [Nat.add_sub_cancel active n]

/-- Session admission state: active count, peer limit, and next client stream
    id. Concurrent request threads serialize admission through the session
    state lock; this model proves the accounting of that critical section. -/
structure StreamAdmission where
  active : Nat
  maxStreams : Nat
  nextStreamId : Nat
deriving DecidableEq

def admitOne (m : StreamAdmission) : Option (StreamAdmission × Nat) :=
  match openStream m.active m.maxStreams with
  | none => none
  | some a =>
      some ({ m with
        active := a
        nextStreamId := m.nextStreamId + 2 }, m.nextStreamId)

theorem admitOne_some_props (m m' : StreamAdmission) (sid : Nat)
    (h : admitOne m = some (m', sid)) :
    m'.active = m.active + 1 ∧
    m'.active ≤ m.maxStreams ∧
    m'.maxStreams = m.maxStreams ∧
    sid = m.nextStreamId ∧
    m'.nextStreamId = m.nextStreamId + 2 := by
  unfold admitOne at h
  cases hopen : openStream m.active m.maxStreams with
  | none => simp [hopen] at h
  | some a =>
      simp only [hopen] at h
      simp only [Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨hm', hsid⟩
      have hp := openStream_some_props m.active m.maxStreams a hopen
      cases hm'
      cases hsid
      exact ⟨hp.1, hp.2, rfl, rfl, rfl⟩

theorem admitOne_none_at_limit (m : StreamAdmission)
    (h : m.maxStreams ≤ m.active) : admitOne m = none := by
  unfold admitOne
  rw [openStream_none_of_ge m.active m.maxStreams h]

theorem admitTwo_some_props (m m1 m2 : StreamAdmission) (s1 s2 : Nat)
    (h1 : admitOne m = some (m1, s1))
    (h2 : admitOne m1 = some (m2, s2)) :
    s1 ≠ s2 ∧ m2.active = m.active + 2 ∧ m2.active ≤ m.maxStreams ∧
      s1 = m.nextStreamId ∧ s2 = m.nextStreamId + 2 := by
  rcases admitOne_some_props m m1 s1 h1 with ⟨ha1, _, hmax1, hs1, hn1⟩
  rcases admitOne_some_props m1 m2 s2 h2 with ⟨ha2, hle2, _, hs2, _⟩
  refine ⟨?_, ?_, ?_, hs1, ?_⟩
  · omega
  · omega
  · rw [hmax1] at hle2
    exact hle2
  · omega

/-- Send a request-body chunk on stream `id`, consuming both the shared
    connection window and that stream's own send window. -/
def sendChunkMux (connWindow : Nat) (ss : List MuxStream) (id n : Nat) :
    Option (Nat × List MuxStream) :=
  match findStream id ss with
  | none => none
  | some s =>
      if s.active = true ∧ n ≤ connWindow ∧ n ≤ s.sendWindow then
        some (connWindow - n,
          updateMuxStream id (fun x => { x with sendWindow := x.sendWindow - n }) ss)
      else none

theorem sendChunkMux_some_eq (conn : Nat) (ss : List MuxStream) (id n : Nat)
    (c' : Nat) (ss' : List MuxStream)
    (h : sendChunkMux conn ss id n = some (c', ss')) :
    ∃ s, findStream id ss = some s ∧ s.active = true ∧ n ≤ conn ∧
      n ≤ s.sendWindow ∧
      c' = conn - n ∧
      ss' = updateMuxStream id
        (fun x => { x with sendWindow := x.sendWindow - n }) ss := by
  unfold sendChunkMux at h
  cases hfind : findStream id ss with
  | none => simp [hfind] at h
  | some s =>
      simp only [hfind] at h
      by_cases hcond : s.active = true ∧ n ≤ conn ∧ n ≤ s.sendWindow
      · rw [if_pos hcond] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hc', hss'⟩
        exact ⟨s, rfl, hcond.1, hcond.2.1, hcond.2.2, hc'.symm, hss'.symm⟩
      · rw [if_neg hcond] at h
        simp at h

theorem sendChunkMux_some_props (conn : Nat) (ss : List MuxStream) (id n : Nat)
    (c' : Nat) (ss' : List MuxStream)
    (h : sendChunkMux conn ss id n = some (c', ss')) :
    c' + n = conn ∧ ss'.length = ss.length ∧
      ∃ s, findStream id ss = some s ∧ s.active = true ∧ n ≤ conn ∧
        n ≤ s.sendWindow ∧
        findStream id ss' = some { s with sendWindow := s.sendWindow - n } := by
  rcases sendChunkMux_some_eq conn ss id n c' ss' h with
    ⟨s, hfind, hact, hle1, hle2, hc, hss⟩
  refine ⟨by omega, ?_, ?_⟩
  · rw [hss]
    exact updateMuxStream_length id
      (fun x => { x with sendWindow := x.sendWindow - n }) ss
  · refine ⟨s, hfind, hact, hle1, hle2, ?_⟩
    rw [hss]
    rw [updateMuxStream_find_target id
      (fun x => { x with sendWindow := x.sendWindow - n }) ss (by intro x; rfl), hfind]
    rfl

theorem sendChunkMux_find_other (conn : Nat) (ss : List MuxStream) (id n : Nat)
    (c' : Nat) (ss' : List MuxStream) (j : Nat)
    (h : sendChunkMux conn ss id n = some (c', ss')) (hj : j ≠ id) :
    findStream j ss' = findStream j ss := by
  rcases sendChunkMux_some_eq conn ss id n c' ss' h with
    ⟨s, hfind, hact, hle1, hle2, hc, hss⟩
  rw [hss]
  exact updateMuxStream_find_other j id
    (fun x => { x with sendWindow := x.sendWindow - n }) ss hj (by intro x; rfl)

theorem sendChunkMux_none_of_conn_lt (conn : Nat) (ss : List MuxStream)
    (id n : Nat) (h : conn < n) : sendChunkMux conn ss id n = none := by
  unfold sendChunkMux
  cases hfind : findStream id ss with
  | none => rfl
  | some s =>
      have hnot : ¬ (s.active = true ∧ n ≤ conn ∧ n ≤ s.sendWindow) := by
        intro hc
        omega
      simp [hfind, hnot]

theorem sendChunkMux_none_of_stream_lt (conn : Nat) (ss : List MuxStream)
    (id n : Nat) (s : MuxStream) (hfind : findStream id ss = some s)
    (h : s.sendWindow < n) : sendChunkMux conn ss id n = none := by
  unfold sendChunkMux
  rw [hfind]
  have hnot : ¬ (s.active = true ∧ n ≤ conn ∧ n ≤ s.sendWindow) := by
    intro hc
    omega
  simp [hnot]

theorem sendChunkMux_after_reset (conn : Nat) (ss : List MuxStream)
    (id n code : Nat) (h0 : id ≠ 0) (hfind : ∃ s, findStream id ss = some s) :
    sendChunkMux conn (routeFrame id 2 code ss) id n = none := by
  rcases hfind with ⟨s, hs⟩
  have hres : findStream id (routeFrame id 2 code ss) =
      some (applyFrame 2 code s) := by
    rw [routeFrame_find_target id 2 code ss h0, hs]
    rfl
  have hinact := applyFrame_reset_inactive code s
  simp [sendChunkMux, hres, hinact]

/-- Two concurrent streams sending body chunks share the connection window but
    consume only their own stream windows. -/
theorem sendChunkMux_sequence (conn : Nat) (ss : List MuxStream)
    (a b n1 n2 c1 c2 : Nat) (ss1 ss2 : List MuxStream)
    (hab : a ≠ b)
    (h1 : sendChunkMux conn ss a n1 = some (c1, ss1))
    (h2 : sendChunkMux c1 ss1 b n2 = some (c2, ss2)) :
    c2 + (n1 + n2) = conn ∧ n1 + n2 ≤ conn ∧
      ss2.length = ss.length ∧
      (∃ sa, findStream a ss = some sa ∧
        findStream a ss2 = some { sa with sendWindow := sa.sendWindow - n1 }) ∧
      (∃ sb, findStream b ss = some sb ∧
        findStream b ss2 = some { sb with sendWindow := sb.sendWindow - n2 }) := by
  rcases sendChunkMux_some_props conn ss a n1 c1 ss1 h1 with
    ⟨hc1, hlen1, rest1⟩
  rcases rest1 with ⟨sa, hfa, hacta, hlea1, hlea2, hfssa1⟩
  rcases sendChunkMux_some_props c1 ss1 b n2 c2 ss2 h2 with
    ⟨hc2, hlen2, rest2⟩
  rcases rest2 with ⟨sb, hfb1, hactb, hleb1, hleb2, hfssb2⟩
  have hother1 := sendChunkMux_find_other conn ss a n1 c1 ss1 b h1 hab.symm
  have hb_orig : findStream b ss = some sb := by
    rw [← hother1]
    exact hfb1
  have hother2 := sendChunkMux_find_other c1 ss1 b n2 c2 ss2 a h2 hab
  have ha_ss2 : findStream a ss2 =
      some { sa with sendWindow := sa.sendWindow - n1 } := by
    rw [hother2]
    exact hfssa1
  have hsum : c2 + (n1 + n2) = conn := by omega
  refine ⟨hsum, by omega, by rw [hlen2, hlen1], ?_, ?_⟩
  · exact ⟨sa, hfa, ha_ss2⟩
  · exact ⟨sb, hb_orig, hfssb2⟩

def chunkTotal : List (Nat × Nat) → Nat
  | [] => 0
  | (_, n) :: rest => n + chunkTotal rest

def sendChunksMux (conn : Nat) (ss : List MuxStream) :
    List (Nat × Nat) → Option (Nat × List MuxStream)
  | [] => some (conn, ss)
  | (id, n) :: rest =>
      match sendChunkMux conn ss id n with
      | none => none
      | some (c', ss') => sendChunksMux c' ss' rest

/-- A whole batch of per-stream sends can never consume more than the shared
    connection window; the remaining connection window equals the initial
    window minus the sum of all admitted chunks. -/
theorem sendChunksMux_some_conn (conn : Nat) (ss : List MuxStream)
    (chunks : List (Nat × Nat)) (c' : Nat) (ss' : List MuxStream)
    (h : sendChunksMux conn ss chunks = some (c', ss')) :
    c' + chunkTotal chunks = conn ∧ chunkTotal chunks ≤ conn := by
  induction chunks generalizing conn ss c' ss' with
  | nil =>
      simp only [sendChunksMux, Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨hc, _⟩
      rw [← hc]
      simp [chunkTotal]
  | cons p rest ih =>
      rcases p with ⟨id, n⟩
      unfold sendChunksMux at h
      cases hs : sendChunkMux conn ss id n with
      | none => simp [hs] at h
      | some pair =>
          rcases pair with ⟨c1, ss1⟩
          simp only [hs] at h
          have hp := sendChunkMux_some_props conn ss id n c1 ss1 hs
          have hrec := ih c1 ss1 c' ss' h
          have hconn : c1 + n = conn := hp.1
          have hsum : c' + (n + chunkTotal rest) = conn := by
            have hrec1 : c' + chunkTotal rest = c1 := hrec.1
            omega
          constructor
          · simpa [chunkTotal] using hsum
          · simp only [chunkTotal]
            omega

-- ===========================================================================
-- 13. Per-stream initial-window synchronization under multiplexing
-- ===========================================================================

def syncMuxStream (newInitial : Nat) (s : MuxStream) : MuxStream :=
  let p := syncInitialWindow s.initialWindowUsed s.sendWindow newInitial
  { s with sendWindow := p.1, initialWindowUsed := p.2 }

def syncMuxStreams (newInitial : Nat) (ss : List MuxStream) : List MuxStream :=
  ss.map (syncMuxStream newInitial)

theorem syncInitialWindow_used_eq (old sendWindow newInitial : Nat) :
    (syncInitialWindow old sendWindow newInitial).2 = newInitial := by
  unfold syncInitialWindow
  by_cases h : old = newInitial <;> simp [h]

theorem syncMuxStream_preserves_id (newInitial : Nat) (s : MuxStream) :
    (syncMuxStream newInitial s).streamId = s.streamId := rfl

theorem syncMuxStream_sendWindow_ge (newInitial : Nat) (s : MuxStream)
    (h : s.initialWindowUsed ≤ newInitial) :
    s.sendWindow ≤ (syncMuxStream newInitial s).sendWindow := by
  unfold syncMuxStream
  exact syncInitialWindow_increases s.initialWindowUsed newInitial s.sendWindow h

theorem syncMuxStream_idempotent (newInitial : Nat) (s : MuxStream) :
    syncMuxStream newInitial (syncMuxStream newInitial s) =
      syncMuxStream newInitial s := by
  unfold syncMuxStream
  dsimp only
  rw [syncInitialWindow_idempotent]

theorem syncMuxStreams_length (newInitial : Nat) (ss : List MuxStream) :
    (syncMuxStreams newInitial ss).length = ss.length := by
  unfold syncMuxStreams
  exact List.length_map _

theorem syncMuxStreams_all_updated (newInitial : Nat) (ss : List MuxStream)
    (x : MuxStream) (hx : x ∈ syncMuxStreams newInitial ss) :
    x.initialWindowUsed = newInitial := by
  unfold syncMuxStreams at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨s, hs, rfl⟩
  simpa [syncMuxStream] using
    syncInitialWindow_used_eq s.initialWindowUsed s.sendWindow newInitial

theorem syncMuxStreams_map_id (newInitial : Nat) (ss : List MuxStream) :
    (syncMuxStreams newInitial ss).map MuxStream.streamId =
      ss.map MuxStream.streamId := by
  unfold syncMuxStreams
  rw [List.map_map]
  apply List.map_congr_left
  intro s hs
  dsimp [Function.comp]
  exact syncMuxStream_preserves_id newInitial s

theorem syncMuxStreams_idempotent (newInitial : Nat) (ss : List MuxStream) :
    syncMuxStreams newInitial (syncMuxStreams newInitial ss) =
      syncMuxStreams newInitial ss := by
  unfold syncMuxStreams
  rw [List.map_map]
  apply List.map_congr_left
  intro s hs
  dsimp [Function.comp]
  exact syncMuxStream_idempotent newInitial s

-- ===========================================================================
-- 14. GOAWAY stream rejection and shutdown of all in-flight streams
-- ===========================================================================

def failAboveOne (last code : Nat) (s : MuxStream) : MuxStream :=
  if last < s.streamId then
    { s with active := false, done := true, errorCode := some code }
  else s

theorem failAboveOne_accepted (last code : Nat) (s : MuxStream)
    (h : s.streamId ≤ last) : failAboveOne last code s = s := by
  have hnot : ¬ last < s.streamId := by omega
  simp [failAboveOne, hnot]

theorem failAboveOne_above (last code : Nat) (s : MuxStream)
    (h : last < s.streamId) :
    (failAboveOne last code s).active = false ∧
    (failAboveOne last code s).done = true ∧
    (failAboveOne last code s).errorCode = some code := by
  simp [failAboveOne, h]

theorem failAboveOne_preserves_id (last code : Nat) (s : MuxStream) :
    (failAboveOne last code s).streamId = s.streamId := by
  unfold failAboveOne
  split <;> rfl

theorem failAboveOne_idempotent (last code : Nat) (s : MuxStream) :
    failAboveOne last code (failAboveOne last code s) =
      failAboveOne last code s := by
  by_cases h : last < s.streamId
  · simp [failAboveOne, h]
  · simp [failAboveOne, h]

def failStreamsAbove (last code : Nat) (ss : List MuxStream) : List MuxStream :=
  ss.map (failAboveOne last code)

theorem failStreamsAbove_length (last code : Nat) (ss : List MuxStream) :
    (failStreamsAbove last code ss).length = ss.length := by
  unfold failStreamsAbove
  exact List.length_map _

theorem failStreamsAbove_map_id (last code : Nat) (ss : List MuxStream) :
    (failStreamsAbove last code ss).map MuxStream.streamId =
      ss.map MuxStream.streamId := by
  unfold failStreamsAbove
  rw [List.map_map]
  apply List.map_congr_left
  intro s hs
  dsimp [Function.comp]
  exact failAboveOne_preserves_id last code s

theorem failStreamsAbove_accepted_mem (last code : Nat) (ss : List MuxStream)
    (x : MuxStream) (hx : x ∈ failStreamsAbove last code ss)
    (hle : x.streamId ≤ last) : x ∈ ss := by
  unfold failStreamsAbove at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨s, hs, rfl⟩
  by_cases hgt : last < s.streamId
  · exfalso
    have hid := failAboveOne_preserves_id last code s
    rw [hid] at hle
    omega
  · rw [failAboveOne_accepted last code s (by omega)]
    exact hs

theorem failStreamsAbove_above_closed (last code : Nat) (ss : List MuxStream)
    (x : MuxStream) (hx : x ∈ failStreamsAbove last code ss)
    (hgt : last < x.streamId) :
    x.active = false ∧ x.done = true ∧ x.errorCode = some code := by
  unfold failStreamsAbove at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨s, hs, rfl⟩
  have hsgt : last < s.streamId := by
    have hid := failAboveOne_preserves_id last code s
    rw [hid] at hgt
    exact hgt
  exact failAboveOne_above last code s hsgt

theorem failStreamsAbove_idempotent (last code : Nat) (ss : List MuxStream) :
    failStreamsAbove last code (failStreamsAbove last code ss) =
      failStreamsAbove last code ss := by
  unfold failStreamsAbove
  rw [List.map_map]
  apply List.map_congr_left
  intro s hs
  dsimp [Function.comp]
  exact failAboveOne_idempotent last code s

def closeOneStream (code : Nat) (s : MuxStream) : MuxStream :=
  { s with
    active := false
    done := true
    errorCode :=
      match s.errorCode with
      | some c => some c
      | none => some code }

def closeAllStreams (code : Nat) (ss : List MuxStream) : List MuxStream :=
  ss.map (closeOneStream code)

theorem closeOneStream_preserves_id (code : Nat) (s : MuxStream) :
    (closeOneStream code s).streamId = s.streamId := rfl

theorem closeOneStream_idempotent (code : Nat) (s : MuxStream) :
    closeOneStream code (closeOneStream code s) = closeOneStream code s := by
  unfold closeOneStream
  cases hs : s.errorCode with
  | none => simp
  | some c => simp

theorem closeAllStreams_length (code : Nat) (ss : List MuxStream) :
    (closeAllStreams code ss).length = ss.length := by
  unfold closeAllStreams
  exact List.length_map _

theorem closeAllStreams_map_id (code : Nat) (ss : List MuxStream) :
    (closeAllStreams code ss).map MuxStream.streamId =
      ss.map MuxStream.streamId := by
  unfold closeAllStreams
  rw [List.map_map]
  apply List.map_congr_left
  intro s hs
  dsimp [Function.comp]
  exact closeOneStream_preserves_id code s

theorem closeAllStreams_all_closed (code : Nat) (ss : List MuxStream)
    (x : MuxStream) (hx : x ∈ closeAllStreams code ss) :
    x.active = false ∧ x.done = true ∧ x.errorCode ≠ none := by
  unfold closeAllStreams at hx
  rw [List.mem_map] at hx
  rcases hx with ⟨s, hs, rfl⟩
  unfold closeOneStream
  refine ⟨rfl, rfl, ?_⟩
  cases hs : s.errorCode with
  | none => simp
  | some c => simp

theorem closeAllStreams_idempotent (code : Nat) (ss : List MuxStream) :
    closeAllStreams code (closeAllStreams code ss) =
      closeAllStreams code ss := by
  unfold closeAllStreams
  rw [List.map_map]
  apply List.map_congr_left
  intro s hs
  dsimp [Function.comp]
  exact closeOneStream_idempotent code s

-- ===========================================================================
-- 15. Lease-based pooled connection reuse and deferred shutdown
-- ===========================================================================

structure PoolEntry where
  entryId : Nat
  leases : Nat
  closeRequested : Bool
  closed : Bool
deriving DecidableEq

def entryReusable (e : PoolEntry) : Bool :=
  decide (e.closed = false ∧ e.closeRequested = false ∧ e.leases = 0)

theorem entryReusable_true_iff (e : PoolEntry) :
    entryReusable e = true ↔
      e.closed = false ∧ e.closeRequested = false ∧ e.leases = 0 := by
  unfold entryReusable
  simp

theorem not_reusable_of_closed_entry (e : PoolEntry) (h : e.closed = true) :
    entryReusable e = false := by
  unfold entryReusable
  have hcond : ¬ (e.closed = false ∧ e.closeRequested = false ∧ e.leases = 0) := by
    intro hc
    rw [h] at hc
    exact Bool.noConfusion hc.1
  simp [hcond]

theorem not_reusable_of_closeRequested_entry (e : PoolEntry)
    (h : e.closeRequested = true) : entryReusable e = false := by
  unfold entryReusable
  have hcond : ¬ (e.closed = false ∧ e.closeRequested = false ∧ e.leases = 0) := by
    intro hc
    rw [h] at hc
    exact Bool.noConfusion hc.2.1
  simp [hcond]

theorem not_reusable_of_leased_entry (e : PoolEntry) (h : e.leases ≠ 0) :
    entryReusable e = false := by
  unfold entryReusable
  have hcond : ¬ (e.closed = false ∧ e.closeRequested = false ∧ e.leases = 0) := by
    intro hc
    exact h hc.2.2
  simp [hcond]

def findEntry (id : Nat) : List PoolEntry → Option PoolEntry
  | [] => none
  | e :: rest => if e.entryId = id then some e else findEntry id rest

def updateEntry (id : Nat) (f : PoolEntry → PoolEntry) :
    List PoolEntry → List PoolEntry
  | [] => []
  | e :: rest =>
      if e.entryId = id then f e :: rest else e :: updateEntry id f rest

theorem updateEntry_length (id : Nat) (f : PoolEntry → PoolEntry)
    (es : List PoolEntry) :
    (updateEntry id f es).length = es.length := by
  induction es with
  | nil => rfl
  | cons e rest ih =>
      by_cases hc : e.entryId = id
      · simp [updateEntry, hc, ih]
      · simp [updateEntry, hc, ih]

theorem updateEntry_map_id (id : Nat) (f : PoolEntry → PoolEntry)
    (es : List PoolEntry) (hf : ∀ e, (f e).entryId = e.entryId) :
    (updateEntry id f es).map PoolEntry.entryId =
      es.map PoolEntry.entryId := by
  induction es with
  | nil => rfl
  | cons e rest ih =>
      by_cases hc : e.entryId = id
      · simp [updateEntry, hc, hf e, ih]
      · simp [updateEntry, hc, ih]

theorem updateEntry_find_target (id : Nat) (f : PoolEntry → PoolEntry)
    (es : List PoolEntry) (hf : ∀ e, (f e).entryId = e.entryId) :
    findEntry id (updateEntry id f es) = (findEntry id es).map f := by
  induction es with
  | nil => rfl
  | cons e rest ih =>
      by_cases hc : e.entryId = id
      · simp [updateEntry, findEntry, hc, hf e]
      · simp [updateEntry, findEntry, hc, ih]

theorem updateEntry_find_other (j id : Nat) (f : PoolEntry → PoolEntry)
    (es : List PoolEntry) (h : j ≠ id)
    (hf : ∀ e, (f e).entryId = e.entryId) :
    findEntry j (updateEntry id f es) = findEntry j es := by
  induction es with
  | nil => rfl
  | cons e rest ih =>
      by_cases hc : e.entryId = id
      · have hne_id : id ≠ j := Ne.symm h
        have hne_f : (f e).entryId ≠ j := by
          rw [hf e, hc]
          exact hne_id
        simp [updateEntry, findEntry, hc, hne_id, hne_f]
      · simp [updateEntry, findEntry, hc, ih]

def acquireLease (id : Nat) (es : List PoolEntry) : Option (List PoolEntry) :=
  match findEntry id es with
  | none => none
  | some e =>
      if e.closed = true ∨ e.closeRequested = true then none
      else some (updateEntry id (fun x => { x with leases := x.leases + 1 }) es)

theorem acquireLease_some_props (id : Nat) (es es' : List PoolEntry)
    (h : acquireLease id es = some es') :
    ∃ e, findEntry id es = some e ∧ e.closed = false ∧ e.closeRequested = false ∧
      es' = updateEntry id (fun x => { x with leases := x.leases + 1 }) es := by
  unfold acquireLease at h
  cases hfind : findEntry id es with
  | none => simp [hfind] at h
  | some e =>
      simp only [hfind] at h
      by_cases hbad : e.closed = true ∨ e.closeRequested = true
      · rw [if_pos hbad] at h
        simp at h
      · rw [if_neg hbad] at h
        simp only [Option.some.injEq] at h
        have hc0 : e.closed = false := by
          cases hc : e.closed <;> simp_all
        have hr0 : e.closeRequested = false := by
          cases hr : e.closeRequested <;> simp_all
        exact ⟨e, rfl, hc0, hr0, h.symm⟩

theorem acquireLease_none_of_closed (id : Nat) (es : List PoolEntry)
    (e : PoolEntry) (hfind : findEntry id es = some e) (h : e.closed = true) :
    acquireLease id es = none := by
  simp [acquireLease, hfind, h]

theorem acquireLease_none_of_closeRequested (id : Nat) (es : List PoolEntry)
    (e : PoolEntry) (hfind : findEntry id es = some e)
    (h : e.closeRequested = true) : acquireLease id es = none := by
  simp [acquireLease, hfind, h]

theorem acquireLease_length (id : Nat) (es es' : List PoolEntry)
    (h : acquireLease id es = some es') :
    es'.length = es.length := by
  rcases acquireLease_some_props id es es' h with ⟨e, hfind, hc, hr, hes⟩
  rw [hes]
  exact updateEntry_length id (fun x => { x with leases := x.leases + 1 }) es

theorem acquireLease_leases (id : Nat) (es es' : List PoolEntry)
    (h : acquireLease id es = some es') :
    ∃ e e', findEntry id es = some e ∧ findEntry id es' = some e' ∧
      e'.leases = e.leases + 1 ∧ e'.entryId = e.entryId := by
  rcases acquireLease_some_props id es es' h with ⟨e, hfind, hc, hr, hes⟩
  rw [hes]
  refine ⟨e, { e with leases := e.leases + 1 }, hfind, ?_, rfl, rfl⟩
  rw [updateEntry_find_target id
    (fun x => { x with leases := x.leases + 1 }) es (by intro x; rfl), hfind]
  rfl

theorem acquireLease_other_entry (id : Nat) (es es' : List PoolEntry)
    (j : Nat) (h : acquireLease id es = some es') (hj : j ≠ id) :
    findEntry j es' = findEntry j es := by
  rcases acquireLease_some_props id es es' h with ⟨e, hfind, hc, hr, hes⟩
  rw [hes]
  exact updateEntry_find_other j id
    (fun x => { x with leases := x.leases + 1 }) es hj (by intro x; rfl)

def decrementLease (e : PoolEntry) : PoolEntry :=
  if e.leases = 0 then e else { e with leases := e.leases - 1 }

def settleRelease (e : PoolEntry) : PoolEntry :=
  if (decrementLease e).leases = 0 ∧ (decrementLease e).closeRequested = true then
    { decrementLease e with closed := true }
  else decrementLease e

theorem decrementLease_fields (e : PoolEntry) :
    (decrementLease e).leases = e.leases - 1 ∧
    (decrementLease e).entryId = e.entryId ∧
    (decrementLease e).closeRequested = e.closeRequested ∧
    (decrementLease e).closed = e.closed := by
  unfold decrementLease
  by_cases h0 : e.leases = 0
  · simp [h0]
  · simp [h0]

theorem settleRelease_preserves_id (e : PoolEntry) :
    (settleRelease e).entryId = e.entryId := by
  unfold settleRelease
  have hd := decrementLease_fields e
  split
  · simp [hd.2.1]
  · exact hd.2.1

theorem settleRelease_leases (e : PoolEntry) :
    (settleRelease e).leases = e.leases - 1 := by
  unfold settleRelease
  have hd := decrementLease_fields e
  split
  · simp [hd.1]
  · exact hd.1

theorem settleRelease_active_keeps_closed (e : PoolEntry)
    (h : 2 ≤ e.leases) :
    (settleRelease e).leases = e.leases - 1 ∧
    (settleRelease e).closed = e.closed ∧
    (settleRelease e).closeRequested = e.closeRequested := by
  unfold settleRelease
  have hd := decrementLease_fields e
  have hne : (decrementLease e).leases ≠ 0 := by
    rw [hd.1]
    omega
  have hcond : ¬ ((decrementLease e).leases = 0 ∧
      (decrementLease e).closeRequested = true) := by
    intro hc
    exact hne hc.1
  simp only [if_neg hcond]
  exact ⟨hd.1, hd.2.2.2, hd.2.2.1⟩

theorem settleRelease_last_closes (e : PoolEntry)
    (hleases : e.leases = 1) (hreq : e.closeRequested = true) :
    (settleRelease e).leases = 0 ∧ (settleRelease e).closed = true := by
  unfold settleRelease
  have hd := decrementLease_fields e
  have hd0 : (decrementLease e).leases = 0 := by
    rw [hd.1, hleases]
  have hdr : (decrementLease e).closeRequested = true := by
    rw [hd.2.2.1, hreq]
  have hcond : (decrementLease e).leases = 0 ∧
      (decrementLease e).closeRequested = true := ⟨hd0, hdr⟩
  rw [if_pos hcond]
  simp [hd0]

theorem settleRelease_last_open (e : PoolEntry)
    (hleases : e.leases = 1) (hreq : e.closeRequested = false) :
    (settleRelease e).leases = 0 ∧ (settleRelease e).closed = e.closed := by
  unfold settleRelease
  have hd := decrementLease_fields e
  have hd0 : (decrementLease e).leases = 0 := by
    rw [hd.1, hleases]
  have hcond : ¬ ((decrementLease e).leases = 0 ∧
      (decrementLease e).closeRequested = true) := by
    intro hc
    have htrue : e.closeRequested = true := by
      rw [← hd.2.2.1]
      exact hc.2
    rw [hreq] at htrue
    exact Bool.false_ne_true htrue
  rw [if_neg hcond]
  exact ⟨hd0, hd.2.2.2⟩

theorem settleRelease_last_closes_not_reusable (e : PoolEntry)
    (hleases : e.leases = 1) (hreq : e.closeRequested = true) :
    (settleRelease e).leases = 0 ∧ (settleRelease e).closed = true ∧
      entryReusable (settleRelease e) = false := by
  have hcl := settleRelease_last_closes e hleases hreq
  exact ⟨hcl.1, hcl.2, not_reusable_of_closed_entry (settleRelease e) hcl.2⟩

theorem settleRelease_two_leases_still_leased (e : PoolEntry)
    (hleases : e.leases = 2) (hreq : e.closeRequested = true) :
    (settleRelease e).leases = 1 ∧ (settleRelease e).closed = e.closed ∧
      (settleRelease e).closeRequested = true := by
  have h := settleRelease_active_keeps_closed e (by omega)
  refine ⟨?_, h.2.1, ?_⟩
  · rw [h.1, hleases]
  · rw [h.2.2]
    exact hreq

def releaseLease (id : Nat) (es : List PoolEntry) : List PoolEntry :=
  updateEntry id settleRelease es

theorem releaseLease_find (id : Nat) (es : List PoolEntry) (e : PoolEntry)
    (hfind : findEntry id es = some e) :
    findEntry id (releaseLease id es) = some (settleRelease e) := by
  unfold releaseLease
  rw [updateEntry_find_target id settleRelease es settleRelease_preserves_id, hfind]
  rfl

theorem releaseLease_length (id : Nat) (es : List PoolEntry) :
    (releaseLease id es).length = es.length := by
  unfold releaseLease
  exact updateEntry_length id settleRelease es

theorem releaseLease_other_entry (id : Nat) (es : List PoolEntry) (j : Nat)
    (hj : j ≠ id) :
    findEntry j (releaseLease id es) = findEntry j es := by
  unfold releaseLease
  exact updateEntry_find_other j id settleRelease es hj settleRelease_preserves_id

-- ===========================================================================
-- 16. Concurrent server ready-stream extraction and shutdown lifecycle
-- ===========================================================================

def splitReady : List QueuedStream → List QueuedStream × List QueuedStream
  | [] => ([], [])
  | s :: rest =>
      let p := splitReady rest
      if s.ready = true then (s :: p.1, p.2) else (p.1, s :: p.2)

theorem splitReady_fst_ready : ∀ (qss : List QueuedStream) (s : QueuedStream),
    s ∈ (splitReady qss).1 → s.ready = true := by
  intro qss
  induction qss with
  | nil => intro s h; simp [splitReady] at h
  | cons x xs ih =>
      intro s h
      by_cases hx : x.ready = true
      · have hstep : splitReady (x :: xs) =
            (x :: (splitReady xs).1, (splitReady xs).2) := by
          simp [splitReady, hx]
        rw [hstep] at h
        simp only [List.mem_cons] at h
        cases h with
        | inl hs => rw [hs]; exact hx
        | inr ht => exact ih s ht
      · have hstep : splitReady (x :: xs) =
            ((splitReady xs).1, x :: (splitReady xs).2) := by
          simp [splitReady, hx]
        rw [hstep] at h
        exact ih s h

theorem splitReady_snd_not_ready : ∀ (qss : List QueuedStream) (s : QueuedStream),
    s ∈ (splitReady qss).2 → s.ready = false := by
  intro qss
  induction qss with
  | nil => intro s h; simp [splitReady] at h
  | cons x xs ih =>
      intro s h
      by_cases hx : x.ready = true
      · have hstep : splitReady (x :: xs) =
            (x :: (splitReady xs).1, (splitReady xs).2) := by
          simp [splitReady, hx]
        rw [hstep] at h
        exact ih s h
      · have hstep : splitReady (x :: xs) =
            ((splitReady xs).1, x :: (splitReady xs).2) := by
          simp [splitReady, hx]
        rw [hstep] at h
        simp only [List.mem_cons] at h
        cases h with
        | inl hs =>
            rw [hs]
            cases hr : x.ready <;> simp_all
        | inr ht => exact ih s ht

theorem splitReady_length (qss : List QueuedStream) :
    (splitReady qss).1.length + (splitReady qss).2.length = qss.length := by
  induction qss with
  | nil => rfl
  | cons x xs ih =>
      unfold splitReady
      split <;> simp [ih, Nat.add_assoc, Nat.add_comm, Nat.add_left_comm]

theorem splitReady_mem (qss : List QueuedStream) (s : QueuedStream) :
    s ∈ qss ↔ s ∈ (splitReady qss).1 ∨ s ∈ (splitReady qss).2 := by
  induction qss with
  | nil => simp [splitReady]
  | cons x xs ih =>
      unfold splitReady
      split <;> simp [ih, or_assoc, or_left_comm, or_comm]

/-- Session shutdown lifecycle: idempotent guard plus joined reader/workers
    and destroyed synchronization handles. -/
structure MuxLifecycle where
  shutdownDone : Bool
  readerJoined : Bool
  workers : Nat
  activeStreams : Nat
  syncHandles : Nat
deriving DecidableEq

def shutdownMux (l : MuxLifecycle) : MuxLifecycle :=
  if l.shutdownDone = true then l
  else
    { shutdownDone := true
      readerJoined := true
      workers := 0
      activeStreams := 0
      syncHandles := 0 }

theorem shutdownMux_idempotent (l : MuxLifecycle) :
    shutdownMux (shutdownMux l) = shutdownMux l := by
  unfold shutdownMux
  by_cases h : l.shutdownDone = true
  · simp [h]
  · simp [h]

theorem shutdownMux_final_of_not_done (l : MuxLifecycle)
    (h : l.shutdownDone = false) :
    (shutdownMux l).shutdownDone = true ∧
    (shutdownMux l).readerJoined = true ∧
    (shutdownMux l).workers = 0 ∧
    (shutdownMux l).activeStreams = 0 ∧
    (shutdownMux l).syncHandles = 0 := by
  unfold shutdownMux
  simp [h]

theorem shutdownMux_done_unchanged (l : MuxLifecycle)
    (h : l.shutdownDone = true) : shutdownMux l = l := by
  unfold shutdownMux
  simp [h]


/-! ## HTTP/1.1 persistent connections and pipelining (http.x HttpStreamReader) -/

namespace Http1Persistent

abbrev Bytes := List Nat

/-- Remainder split: after consuming a message of `consumed` bytes from a
buffer, the buffered remainder is the suffix from `consumed`.  Mirrors
http_stream_reader_consume's slice/clear/append sequence. -/
def remainderAfter (buf : Bytes) (consumed : Nat) : Bytes :=
  if consumed ≤ buf.length then buf.drop consumed else []

theorem remainderAfter_eq_drop (buf : Bytes) (consumed : Nat)
    (h : consumed ≤ buf.length) :
    remainderAfter buf consumed = buf.drop consumed := by
  unfold remainderAfter
  simp [h]

theorem remainderAfter_length_le (buf : Bytes) (consumed : Nat) :
    (remainderAfter buf consumed).length ≤ buf.length := by
  unfold remainderAfter
  split
  · rw [List.length_drop]; omega
  · simp

theorem remainderAfter_consume_all (buf : Bytes) :
    remainderAfter buf buf.length = [] := by
  unfold remainderAfter
  simp

theorem remainderAfter_consume_prefix_append (buf rest : Bytes) :
    remainderAfter (buf ++ rest) buf.length = rest := by
  unfold remainderAfter
  simp

/-- Reassembling two pipelined messages in one buffer: consuming message one
of length m leaves message two untouched when the buffer is msg1 ++ msg2. -/
theorem remainderAfter_pipelined (msg1 msg2 : Bytes) :
    remainderAfter (msg1 ++ msg2) msg1.length = msg2 := by
  unfold remainderAfter
  simp

/-- Connection: header token parsing over comma-separated lists: leading and
trailing ASCII spaces/tabs are trimmed and tokens compared case-insensitively
over ASCII (models http_connection_header_has_token). -/
def trimStartOws : List Nat → List Nat
  | 32 :: rest => trimStartOws rest
  | 9 :: rest => trimStartOws rest
  | l => l

def trimEndOws (l : List Nat) : List Nat := (trimStartOws l.reverse).reverse

def trimOws (l : List Nat) : List Nat := trimStartOws (trimEndOws l)

def lowerByte (b : Nat) : Nat :=
  if 65 ≤ b % 256 ∧ b % 256 ≤ 90 then b % 256 + 32 else b % 256

def splitComma : List Nat → List (List Nat)
  | [] => [[]]
  | b :: rest =>
      let parts := splitComma rest
      match parts with
      | p :: ps => if b = 44 then [] :: p :: ps else (b :: p) :: ps
      | [] => []

def normTokens (values : List (List Nat)) : List (List Nat) :=
  (values.flatMap splitComma).map (fun t => (trimOws t).map lowerByte)

def hasConnectionToken (values : List (List Nat)) (wanted : List Nat) : Bool :=
  (normTokens values).contains wanted

theorem hasConnectionToken_close_single :
    hasConnectionToken [[99, 108, 111, 115, 101]] [99, 108, 111, 115, 101] = true := by decide

theorem hasConnectionToken_close_uppercase :
    hasConnectionToken [[67, 76, 79, 83, 69]] [99, 108, 111, 115, 101] = true := by decide

theorem hasConnectionToken_keepalive_list :
    hasConnectionToken [[75, 101, 101, 112, 45, 65, 108, 105, 118, 101, 44, 32, 85, 112, 103, 114, 97, 100, 101]]
      [107, 101, 101, 112, 45, 97, 108, 105, 118, 101] = true := by decide

theorem hasConnectionToken_absent :
    hasConnectionToken [[107, 101, 101, 112, 45, 97, 108, 105, 118, 101]] [99, 108, 111, 115, 101] = false := by decide

/-- HTTP version-aware persistent request rule from http_request_keep_alive:
Connection: close always closes; HTTP/1.0 requires explicit keep-alive;
HTTP/1.1 defaults to persistent. -/
def requestKeepAlive (hasClose hasKeepAlive : Bool) (version : String) : Bool :=
  if hasClose then false
  else if version = "HTTP/1.0" then hasKeepAlive
  else true

theorem requestKeepAlive_close (hka : Bool) (v : String) :
    requestKeepAlive true hka v = false := by simp [requestKeepAlive]

theorem requestKeepAlive_http10_default (hclose : Bool) :
    requestKeepAlive hclose false "HTTP/1.0" = false := by
  unfold requestKeepAlive; simp

theorem requestKeepAlive_http10_explicit :
    requestKeepAlive false true "HTTP/1.0" = true := by decide

theorem requestKeepAlive_http11_default :
    requestKeepAlive false false "HTTP/1.1" = true := by decide

theorem requestKeepAlive_close_dominates_http10 :
    requestKeepAlive true true "HTTP/1.0" = false := by decide

/-- Response persistence rule from http_response_keep_alive: bodyless
responses (HEAD, 204, 304, 1xx) may be persistent without framing headers;
other responses need Content-Length or Transfer-Encoding unless close.
HTTP/1.0 requires an explicit keep-alive token. -/
def responseKeepAlive (hasClose hasLength hasTransfer keepAlive : Bool)
    (bodyless : Bool) (version : String) : Bool :=
  if hasClose then false
  else if !bodyless && !hasLength && !hasTransfer then false
  else if version = "HTTP/1.0" then keepAlive
  else true

theorem responseKeepAlive_close (hl ht ka bodyless : Bool) (v : String) :
    responseKeepAlive true hl ht ka bodyless v = false := by
  simp [responseKeepAlive]

theorem responseKeepAlive_unframed_body (v : String) (ka : Bool) :
    responseKeepAlive false false false ka false v = false := by
  unfold responseKeepAlive; simp

theorem responseKeepAlive_204_persistent :
    responseKeepAlive false false false false true "HTTP/1.1" = true := by decide

theorem responseKeepAlive_head_persistent :
    responseKeepAlive false true false false true "HTTP/1.1" = true := by decide

theorem responseKeepAlive_length_persistent :
    responseKeepAlive false true false false false "HTTP/1.1" = true := by decide

theorem responseKeepAlive_http10_needs_keepalive :
    responseKeepAlive false true false false false "HTTP/1.0" = false ∧
    responseKeepAlive false true false true false "HTTP/1.0" = true := by decide

/-- Interim (1xx except 101) responses are consumed before the final
response in a persistent stream. -/
def statusIsInterim (code : Nat) : Bool :=
  decide (100 ≤ code ∧ code < 200) && decide (code ≠ 101)

/-- Bodyless response predicate from http_stream_reader_read_response. -/
def statusBodyless (code : Nat) (headOnly : Bool) : Bool :=
  headOnly || decide (code = 204) || decide (code = 304) || decide (100 ≤ code ∧ code < 200)

theorem statusIsInterim_continue : statusIsInterim 100 = true := by decide

theorem statusIsInterim_switching_protocols_excluded : statusIsInterim 101 = false := by decide

theorem statusBodyless_head (code : Nat) : statusBodyless code true = true := by
  unfold statusBodyless; simp

theorem statusBodyless_204 : statusBodyless 204 false = true := by decide

theorem statusBodyless_304 : statusBodyless 304 false = true := by decide

theorem statusBodyless_200 : statusBodyless 200 false = false := by decide

theorem statusIsInterim_implies_bodyless (code : Nat) (h : statusIsInterim code = true) :
    statusBodyless code false = true := by
  unfold statusIsInterim at h
  have hparts : decide (100 ≤ code ∧ code < 200) = true ∧ decide (code ≠ 101) = true := by
    simpa [Bool.and_eq_true] using h
  have hdec : decide (100 ≤ code ∧ code < 200) = true := hparts.1
  unfold statusBodyless
  simp [hdec]

/-- Chunked-body prefix scan completeness markers: an empty trailer line
terminates the chunked body at the offset after its CRLF, and pipelined bytes
following it are accepted as trailing buffer content. -/
def chunkedEndAfterTrailer (pos : Nat) : Nat := pos + 2

theorem chunkedEndAfterTrailer_pos (pos : Nat) :
    chunkedEndAfterTrailer pos = pos + 2 := rfl

theorem chunkedEndAfterTrailer_example :
    chunkedEndAfterTrailer 100 = 102 := rfl

/-- read_request/read_response message framing: the buffer is split at the
exact message end; the reader buffer becomes the suffix and the next message
starts at offset zero (pipelining order preservation). -/
structure ReaderState where
  buf : Bytes
deriving DecidableEq, Repr

def consumeMessage (st : ReaderState) (consumed : Nat) : ReaderState :=
  { buf := remainderAfter st.buf consumed }

theorem consumeMessage_pipelined (msg1 msg2 : Bytes) :
    (consumeMessage ⟨msg1 ++ msg2⟩ msg1.length).buf = msg2 := by
  unfold consumeMessage
  exact remainderAfter_pipelined msg1 msg2

theorem consumeMessage_twice_pipelined (msg1 msg2 msg3 : Bytes) :
    (consumeMessage (consumeMessage ⟨msg1 ++ msg2 ++ msg3⟩ msg1.length) msg2.length).buf = msg3 := by
  unfold consumeMessage
  have h1 : remainderAfter (msg1 ++ msg2 ++ msg3) msg1.length = msg2 ++ msg3 := by
    unfold remainderAfter
    simp
  rw [h1]
  exact remainderAfter_pipelined msg2 msg3

theorem consumeMessage_le (st : ReaderState) (consumed : Nat) :
    (consumeMessage st consumed).buf.length ≤ st.buf.length :=
  remainderAfter_length_le st.buf consumed

end Http1Persistent



-- ===========================================================================
-- 17. HPACK Huffman prefix-free codes, uniqueness, and decode lookups
-- ===========================================================================

namespace HuffCanon

/-- Canonical length-grouped layout of the embedded RFC 7541 Appendix B
    table: for each code length, the lowest code value and the number of
    consecutive code values assigned (`lo .. lo+count-1`). -/
structure HuffClass where
  len : Nat
  lo : Nat
  count : Nat
deriving DecidableEq, Repr

def huffClassTable : List HuffClass := [
  ⟨5, 0, 10⟩, ⟨6, 20, 26⟩, ⟨7, 92, 32⟩, ⟨8, 248, 6⟩,
  ⟨10, 1016, 5⟩, ⟨11, 2042, 3⟩, ⟨12, 4090, 2⟩, ⟨13, 8184, 6⟩,
  ⟨14, 16380, 2⟩, ⟨15, 32764, 3⟩, ⟨19, 524272, 3⟩, ⟨20, 1048550, 8⟩,
  ⟨21, 2097116, 13⟩, ⟨22, 4194258, 26⟩, ⟨23, 8388568, 29⟩, ⟨24, 16777194, 12⟩,
  ⟨25, 33554412, 4⟩, ⟨26, 67108832, 15⟩, ⟨27, 134217694, 19⟩,
  ⟨28, 268435426, 29⟩, ⟨30, 1073741820, 3⟩]

def huffClassMaps (c : HuffClass) (b : Nat) : Bool :=
  (c.len == huffLength b) && decide (c.lo ≤ huffCode b) &&
    decide (huffCode b < c.lo + c.count)

set_option maxRecDepth 20000 in
def huffClassCoverCheck : Bool :=
  (List.range 256).all (fun b => huffClassTable.any (huffClassMaps · b))

set_option maxRecDepth 20000 in
def huffClassOrderCheck : Bool :=
  huffClassTable.all (fun c1 =>
    huffClassTable.all (fun c2 =>
      if c1.len < c2.len then
        decide ((c1.lo + c1.count) * 2 ^ (c2.len - c1.len) ≤ c2.lo)
      else true))

set_option maxRecDepth 20000 in
theorem huffClassCoverCheck_true : huffClassCoverCheck = true := by decide

set_option maxRecDepth 20000 in
theorem huffClassOrderCheck_true : huffClassOrderCheck = true := by decide

/-- Every embedded symbol's (length, code) pair lies inside one canonical
    length class. -/
theorem huffClassCovered (b : Nat) (hb : b < 256) :
    ∃ c ∈ huffClassTable, c.len = huffLength b ∧ c.lo ≤ huffCode b ∧
      huffCode b < c.lo + c.count := by
  have htrue : huffClassCoverCheck = true := huffClassCoverCheck_true
  have hb' : b ∈ List.range 256 := List.mem_range.mpr hb
  have hall : ∀ x ∈ List.range 256, (huffClassTable.any (fun c => huffClassMaps c x)) = true :=
    List.all_eq_true.mp htrue
  have hx := hall b hb'
  obtain ⟨c, hc, hcm⟩ := List.any_eq_true.mp hx
  refine ⟨c, hc, ?_⟩
  unfold huffClassMaps at hcm
  simp only [Bool.and_eq_true, beq_iff_eq, decide_eq_true_eq] at hcm
  exact ⟨hcm.1.1, hcm.1.2, hcm.2⟩

/-- Code intervals of distinct lengths are ordered and disjoint: every code
    of a shorter length class lies strictly below every code of a longer
    class scaled to 30 bits. -/
theorem huffClassOrdered (c1 c2 : HuffClass) (h1 : c1 ∈ huffClassTable)
    (h2 : c2 ∈ huffClassTable) (hlt : c1.len < c2.len) :
    (c1.lo + c1.count) * 2 ^ (c2.len - c1.len) ≤ c2.lo := by
  have htrue : huffClassOrderCheck = true := huffClassOrderCheck_true
  have h1' := List.all_eq_true.mp htrue c1 h1
  have h2' := List.all_eq_true.mp h1' c2 h2
  simp only [hlt, if_true] at h2'
  exact of_decide_eq_true h2'

/-- Prefix-freeness of the embedded RFC 7541 Appendix B codes: a shorter code
    is never the high-order prefix of a longer code. -/
theorem huffCode_prefix_free (a b : Nat) (ha : a < 256) (hb : b < 256)
    (hlt : huffLength a < huffLength b) :
    huffCode b / 2 ^ (huffLength b - huffLength a) ≠ huffCode a := by
  obtain ⟨ca, hca, lena, loa, hia⟩ := huffClassCovered a ha
  obtain ⟨cb, hcb, lenb, lob, hib⟩ := huffClassCovered b hb
  have hlenab : ca.len < cb.len := by omega
  have hord := huffClassOrdered ca cb hca hcb hlenab
  rw [lena, lenb] at hord
  have hpow : 0 < 2 ^ (huffLength b - huffLength a) := Nat.two_pow_pos _
  have h1 : huffCode a + 1 ≤ ca.lo + ca.count := by omega
  have h2 : (huffCode a + 1) * 2 ^ (huffLength b - huffLength a) ≤
      (ca.lo + ca.count) * 2 ^ (huffLength b - huffLength a) :=
    Nat.mul_le_mul_right _ h1
  have hge : huffCode b ≥ (huffCode a + 1) * 2 ^ (huffLength b - huffLength a) := by omega
  have hdiv : huffCode a + 1 ≤ huffCode b / 2 ^ (huffLength b - huffLength a) := by
    rw [Nat.le_div_iff_mul_le hpow]
    omega
  omega

/-- Equal (length, code) pairs identify the same symbol. -/
theorem huffCode_unique (a b : Nat) (ha : a < 256) (hb : b < 256)
    (hlen : huffLength a = huffLength b) (hcode : huffCode a = huffCode b) :
    a = b := by
  have hla : a < huffCodes.length := by rw [huffCodes_length]; exact ha
  have hlb : b < huffCodes.length := by rw [huffCodes_length]; exact hb
  have hgeta : huffCodes[a] = huffCode a := by
    unfold huffCode
    rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hla]
    rfl
  have hgetb : huffCodes[b] = huffCode b := by
    unfold huffCode
    rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem hlb]
    rfl
  have heq : huffCodes[a] = huffCodes[b] := by rw [hgeta, hgetb, hcode]
  exact (List.Nodup.getElem_inj huffCodes_nodup (hi := hla) (hj := hlb)).mp heq

/-- Every symbol code length is at least 5 bits. -/
theorem huffLength_ge5 (b : Nat) (hb : b < 256) : 5 ≤ huffLength b :=
  (huffLength_bounds b hb).1

set_option maxRecDepth 20000 in
def allOnesMissingCheck : Bool :=
  (List.range 256).all (fun b =>
    let l := huffLength b
    if l ≤ 7 then decide (huffCode b ≠ 2 ^ l - 1) else true)

set_option maxRecDepth 20000 in
/-- No code of length at most 7 is all ones, so the decoder's all-ones
    padding check can never be confused with a real short symbol. -/
theorem allOnesMissingCheck_true : allOnesMissingCheck = true := by decide

theorem huffCode_not_allOnes_short (b : Nat) (hb : b < 256)
    (hl : huffLength b ≤ 7) : huffCode b ≠ 2 ^ huffLength b - 1 := by
  have htrue : allOnesMissingCheck = true := allOnesMissingCheck_true
  have hb' : b ∈ List.range 256 := List.mem_range.mpr hb
  have hall := List.all_eq_true.mp htrue b hb'
  simp only [hl, if_true] at hall
  exact of_decide_eq_true hall

/-- Bounded symbol match mirroring the linear scan of
    `nethttp_h2_huffman_decode`: find a symbol whose length and code equal
    the accumulated `nbits`/`cur` pair. -/
def huffMatch? (nbits cur : Nat) : Option Nat :=
  (List.range 256).find? (fun s => (huffLength s == nbits) && (huffCode s == cur))

theorem find?_exists_of_mem_true {α : Type} {p : α → Bool} {x : α}
    {l : List α} (hx : x ∈ l) (hp : p x = true) :
    ∃ y, l.find? p = some y := by
  induction l with
  | nil => simp at hx
  | cons a as ih =>
      cases hpa : p a with
      | true => exact ⟨a, List.find?_cons_of_pos hpa⟩
      | false =>
          have hneg : ¬ p a = true := by rw [hpa]; decide
          rw [List.find?_cons_of_neg hneg]
          simp only [List.mem_cons] at hx
          cases hx with
          | inl hxa => rw [hxa] at hp; rw [hpa] at hp; simp at hp
          | inr hta => exact ih hta

theorem huffMatch?_sound (nbits cur s : Nat)
    (h : huffMatch? nbits cur = some s) :
    huffLength s = nbits ∧ huffCode s = cur := by
  have hp := List.find?_some h
  have hmem : s ∈ List.range 256 := List.mem_of_find?_eq_some h
  have hlt : s < 256 := List.mem_range.mp hmem
  simp only [Bool.and_eq_true, beq_iff_eq] at hp
  exact ⟨hp.1, hp.2⟩

theorem huffMatch?_complete (nbits cur s : Nat) (hs : s < 256)
    (hlen : huffLength s = nbits) (hcode : huffCode s = cur) :
    huffMatch? nbits cur = some s := by
  have hmem : s ∈ List.range 256 := List.mem_range.mpr hs
  have hp : ((huffLength s == nbits) && (huffCode s == cur)) = true := by
    simp [hlen, hcode]
  obtain ⟨y, hy⟩ := find?_exists_of_mem_true (p := fun s => (huffLength s == nbits) && (huffCode s == cur)) hmem hp
  have hys : huffLength y = nbits ∧ huffCode y = cur := huffMatch?_sound nbits cur y hy
  have hymem : y ∈ List.range 256 := List.mem_of_find?_eq_some hy
  have hylt : y < 256 := List.mem_range.mp hymem
  have hyeq : y = s := huffCode_unique y s hylt hs (by rw [hys.1, hlen]) (by rw [hys.2, hcode])
  rwa [hyeq] at hy

theorem huffMatch?_unique (nbits cur a b : Nat) (hs : a < 256) (ht : b < 256)
    (ha : huffMatch? nbits cur = some a) (hb : huffMatch? nbits cur = some b) :
    a = b := by
  have hsa := huffMatch?_sound nbits cur a ha
  have hsb := huffMatch?_sound nbits cur b hb
  exact huffCode_unique a b hs ht (by rw [hsa.1, hsb.1]) (by rw [hsa.2, hsb.2])

/-- No shorter prefix of a real symbol code matches any symbol: the greedy
    bit-by-bit decoder can never fire early. -/
theorem huffMatch?_none_prefix (s k : Nat) (hs : s < 256) (hk : k < huffLength s) :
    huffMatch? k (huffCode s / 2 ^ (huffLength s - k)) = none := by
  cases hm : huffMatch? k (huffCode s / 2 ^ (huffLength s - k)) with
  | none => rfl
  | some t =>
      exfalso
      have hmem : t ∈ List.range 256 := List.mem_of_find?_eq_some hm
      have hlt : t < 256 := List.mem_range.mp hmem
      have hst : huffLength t = k ∧ huffCode t = huffCode s / 2 ^ (huffLength s - k) :=
    huffMatch?_sound k _ t hm
      have hpre := huffCode_prefix_free t s hlt hs (by omega)
      have hcode : huffCode t = huffCode s / 2 ^ (huffLength s - huffLength t) := by
        rw [hst.2, hst.1]
      exact hpre hcode.symm

/-- The all-ones trailing byte padding (at most 7 bits) never matches a
    symbol, matching the decoder's final padding validation. -/
theorem huffMatch?_none_allOnes (k : Nat) (hk1 : 1 ≤ k) (hk7 : k ≤ 7) :
    huffMatch? k (2 ^ k - 1) = none := by
  cases hm : huffMatch? k (2 ^ k - 1) with
  | none => rfl
  | some t =>
      exfalso
      have hmem : t ∈ List.range 256 := List.mem_of_find?_eq_some hm
      have hlt : t < 256 := List.mem_range.mp hmem
      have hst : huffLength t = k ∧ huffCode t = 2 ^ k - 1 := huffMatch?_sound k (2 ^ k - 1) t hm
      have hno := huffCode_not_allOnes_short t hlt (by omega)
      apply hno
      rw [hst.1, hst.2]

theorem huffMatch?_none_zero :
    huffMatch? 0 0 = none := by
  cases hm : huffMatch? 0 0 with
  | none => rfl
  | some t =>
      exfalso
      have hmem : t ∈ List.range 256 := List.mem_of_find?_eq_some hm
      have hlt : t < 256 := List.mem_range.mp hmem
      have hst : huffLength t = 0 ∧ huffCode t = 0 := huffMatch?_sound 0 0 t hm
      have hbounds := huffLength_bounds t hlt
      omega

end HuffCanon

-- ===========================================================================
-- 18. HTTP/2 frame wire parsing and serialization (RFC 9113 §4, §6)
-- ===========================================================================

namespace HttpWire

abbrev WireBytes := List Nat

/-- Byte at index `i`, or `0` when out of range (mirrors `_runtime_bytes_get`
    after the reader has ensured the buffer length). -/
def getByte (data : WireBytes) (i : Nat) : Nat := data.getD i 0

theorem getByte_eq_getElem (data : WireBytes) (i : Nat) (h : i < data.length) :
    getByte data i = data[i] := by
  unfold getByte
  rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem h]
  rfl

/-- 16-bit big-endian encoding (setting identifiers). -/
def put16 (n : Nat) : WireBytes := [(n / 256) % 256, n % 256]

/-- 24-bit big-endian encoding (frame payload length). -/
def put24 (n : Nat) : WireBytes :=
  [(n / 65536) % 256, (n / 256) % 256, n % 256]

/-- 32-bit big-endian encoding (stream id, settings value, error code). -/
def put32 (n : Nat) : WireBytes :=
  [(n / 16777216) % 256, (n / 65536) % 256, (n / 256) % 256, n % 256]

theorem put16_length (n : Nat) : (put16 n).length = 2 := rfl

theorem put24_length (n : Nat) : (put24 n).length = 3 := rfl

theorem put32_length (n : Nat) : (put32 n).length = 4 := rfl

theorem put16_id_of_lt (n : Nat) (h : n < 65536) :
    ((n / 256) % 256) * 256 + n % 256 = n := by
  have h1 := Nat.div_add_mod n 256
  have h2 := Nat.div_add_mod (n / 256) 256
  omega

theorem put24_reconstruct_mod (n : Nat) :
    ((n / 65536) % 256) * 65536 + ((n / 256) % 256) * 256 + n % 256 =
      n % 16777216 := by
  have h1 := Nat.div_add_mod n 65536
  have h2 := Nat.div_add_mod (n / 65536) 256
  have h3 := Nat.div_add_mod (n / 256) 256
  have h4 := Nat.div_add_mod n 256
  omega

theorem put24_id_of_lt (n : Nat) (h : n < 16777216) :
    ((n / 65536) % 256) * 65536 + ((n / 256) % 256) * 256 + n % 256 = n := by
  rw [put24_reconstruct_mod n, Nat.mod_eq_of_lt h]

theorem put32_reconstruct_mod (n : Nat) :
    ((n / 16777216) % 256) * 16777216 + ((n / 65536) % 256) * 65536 +
      ((n / 256) % 256) * 256 + n % 256 = n % 4294967296 := by
  have h1 := Nat.div_add_mod n 16777216
  have h2 := Nat.div_add_mod (n / 16777216) 256
  have h3 := Nat.div_add_mod (n / 65536) 256
  have h4 := Nat.div_add_mod (n / 256) 256
  omega

theorem put32_id_of_lt (n : Nat) (h : n < 4294967296) :
    ((n / 16777216) % 256) * 16777216 + ((n / 65536) % 256) * 65536 +
      ((n / 256) % 256) * 256 + n % 256 = n := by
  rw [put32_reconstruct_mod n, Nat.mod_eq_of_lt h]

theorem put32_low31_id_of_lt (n : Nat) (h : n < 2147483648) :
    ((n / 16777216) % 128) * 16777216 + ((n / 65536) % 256) * 65536 +
      ((n / 256) % 256) * 256 + n % 256 = n := by
  have h1 := Nat.div_add_mod n 16777216
  have h2 := Nat.div_add_mod (n / 16777216) 256
  have h3 := Nat.div_add_mod (n / 65536) 256
  have h4 := Nat.div_add_mod (n / 256) 256
  have hm : n / 16777216 < 128 := Nat.div_lt_of_lt_mul (by omega)
  have hlt := Nat.mod_lt (n / 16777216) (show 0 < 256 by decide)
  omega

/-- HTTP/2 frame header (9 octets): 24-bit payload length, 8-bit type,
    8-bit flags, and a 31-bit stream identifier whose reserved high bit is
    ignored on parse and cleared on write (`nethttp_h2_write_frame` /
    `nethttp_h2_read_frame`). -/
structure FrameHeader where
  length : Nat
  frameType : Nat
  flags : Nat
  streamId : Nat
deriving DecidableEq, Repr

def encodeFrameHeader (h : FrameHeader) : WireBytes :=
  put24 (h.length % 16777216) ++ [h.frameType % 256, h.flags % 256] ++
    put32 (h.streamId % 2147483648)

def parseFrameHeader : WireBytes → Option (FrameHeader × WireBytes)
  | b0 :: b1 :: b2 :: b3 :: b4 :: s0 :: s1 :: s2 :: s3 :: rest =>
      some ({ length := b0 * 65536 + b1 * 256 + b2
              frameType := b3
              flags := b4
              streamId := (s0 % 128) * 16777216 + s1 * 65536 + s2 * 256 + s3 }, rest)
  | _ => none

theorem encodeFrameHeader_length (h : FrameHeader) :
    (encodeFrameHeader h).length = 9 := by
  unfold encodeFrameHeader put24 put32
  simp

theorem parseFrameHeader_none_of_short (bs : WireBytes) (h : bs.length < 9) :
    parseFrameHeader bs = none := by
  match bs with
  | [] | [_] | [_, _] | [_, _, _] | [_, _, _, _] | [_, _, _, _, _]
  | [_, _, _, _, _, _] | [_, _, _, _, _, _, _] | [_, _, _, _, _, _, _, _] =>
      simp [parseFrameHeader]
  | _ :: _ :: _ :: _ :: _ :: _ :: _ :: _ :: _ :: _ :: rest =>
      simp at h
      omega

theorem parseFrameHeader_cons_rest (bs : WireBytes) (hdr : FrameHeader)
    (rest : WireBytes) (h : parseFrameHeader bs = some (hdr, rest)) :
    ∃ (b0 b1 b2 b3 b4 s0 s1 s2 s3 : Nat) (tail : WireBytes),
      bs = b0 :: b1 :: b2 :: b3 :: b4 :: s0 :: s1 :: s2 :: s3 :: tail ∧
      hdr.length = b0 * 65536 + b1 * 256 + b2 ∧
      hdr.frameType = b3 ∧
      hdr.flags = b4 ∧
      hdr.streamId = (s0 % 128) * 16777216 + s1 * 65536 + s2 * 256 + s3 ∧
      rest = tail ∧ bs.length = 9 + tail.length := by
  match bs with
  | [] | [_] | [_, _] | [_, _, _] | [_, _, _, _] | [_, _, _, _, _]
  | [_, _, _, _, _, _] | [_, _, _, _, _, _, _] | [_, _, _, _, _, _, _, _] =>
      simp [parseFrameHeader] at h
  | b0 :: b1 :: b2 :: b3 :: b4 :: s0 :: s1 :: s2 :: s3 :: tail =>
      simp only [parseFrameHeader, Option.some.injEq, Prod.mk.injEq] at h
      rcases h with ⟨hmk, hrest⟩
      subst hrest
      refine ⟨b0, b1, b2, b3, b4, s0, s1, s2, s3, tail, rfl, ?_, ?_, ?_, ?_, rfl, ?_⟩
      · rw [← hmk]
      · rw [← hmk]
      · rw [← hmk]
      · rw [← hmk]
      · simp only [List.length_cons]
        omega

/-- Round-trip of frame header encoding for in-range header fields. -/
theorem parseFrameHeader_encodeFrameHeader (h : FrameHeader)
    (hl : h.length < 16777216) (ht : h.frameType < 256)
    (hf : h.flags < 256) (hs : h.streamId < 2147483648) :
    parseFrameHeader (encodeFrameHeader h) = some (h, []) := by
  have hlen := put24_id_of_lt h.length hl
  have hs0lt : (h.streamId / 16777216) % 256 < 128 := by
    have hmul : h.streamId < 128 * 16777216 := by omega
    have hlt2 : h.streamId / 16777216 < 128 := Nat.div_lt_of_lt_mul hmul
    have := Nat.mod_lt (h.streamId / 16777216) (show 0 < 256 by decide)
    omega
  have hmod : ((h.streamId / 16777216) % 256) % 128 = (h.streamId / 16777216) % 256 :=
    Nat.mod_eq_of_lt hs0lt
  have hl1 : h.length % 16777216 = h.length := Nat.mod_eq_of_lt hl
  have ht1 : h.frameType % 256 = h.frameType := Nat.mod_eq_of_lt ht
  have hf1 : h.flags % 256 = h.flags := Nat.mod_eq_of_lt hf
  have hs1 : h.streamId % 2147483648 = h.streamId := Nat.mod_eq_of_lt hs
  have hs32 := put32_id_of_lt h.streamId (by omega)
  rw [encodeFrameHeader, hl1, ht1, hf1, hs1]
  unfold parseFrameHeader put24 put32
  simp only [List.cons_append, List.nil_append]
  rw [hmod, hlen, hs32]

theorem parseFrameHeader_encodeFrameHeader_append (h : FrameHeader)
    (rest : WireBytes)
    (hl : h.length < 16777216) (ht : h.frameType < 256)
    (hf : h.flags < 256) (hs : h.streamId < 2147483648) :
    parseFrameHeader (encodeFrameHeader h ++ rest) = some (h, rest) := by
  have hlen := put24_id_of_lt h.length hl
  have hs0lt : (h.streamId / 16777216) % 256 < 128 := by
    have hmul : h.streamId < 128 * 16777216 := by omega
    have hlt2 : h.streamId / 16777216 < 128 := Nat.div_lt_of_lt_mul hmul
    have := Nat.mod_lt (h.streamId / 16777216) (show 0 < 256 by decide)
    omega
  have hmod : ((h.streamId / 16777216) % 256) % 128 = (h.streamId / 16777216) % 256 :=
    Nat.mod_eq_of_lt hs0lt
  have hl1 : h.length % 16777216 = h.length := Nat.mod_eq_of_lt hl
  have ht1 : h.frameType % 256 = h.frameType := Nat.mod_eq_of_lt ht
  have hf1 : h.flags % 256 = h.flags := Nat.mod_eq_of_lt hf
  have hs1 : h.streamId % 2147483648 = h.streamId := Nat.mod_eq_of_lt hs
  have hs32 := put32_id_of_lt h.streamId (by omega)
  rw [encodeFrameHeader, hl1, ht1, hf1, hs1]
  unfold parseFrameHeader put24 put32
  simp only [List.cons_append, List.nil_append]
  rw [hmod, hlen, hs32]

/-- A complete frame with its payload, mirroring `NethttpH2Frame`. -/
structure H2Frame where
  frameType : Nat
  flags : Nat
  streamId : Nat
  payload : WireBytes
deriving DecidableEq, Repr

def H2Frame.header (f : H2Frame) : FrameHeader :=
  { length := f.payload.length, frameType := f.frameType,
    flags := f.flags, streamId := f.streamId }

def encodeFrame (f : H2Frame) : WireBytes :=
  encodeFrameHeader (H2Frame.header f) ++ f.payload

/-- Parse one complete frame and split the following bytes, mirroring the
    length-driven buffer slicing of `nethttp_h2_read_frame`. -/
def splitFramePayload (hdr : FrameHeader) (rest : WireBytes) :
    Option (WireBytes × WireBytes) :=
  if hdr.length ≤ rest.length then
    some (rest.take hdr.length, rest.drop hdr.length)
  else none

def parseFrameWire (bs : WireBytes) : Option (H2Frame × WireBytes) :=
  match parseFrameHeader bs with
  | none => none
  | some (hdr, rest) =>
      match splitFramePayload hdr rest with
      | none => none
      | some (payload, rest') =>
          some ({ frameType := hdr.frameType, flags := hdr.flags,
                  streamId := hdr.streamId, payload := payload }, rest')

theorem splitFramePayload_eq (hdr : FrameHeader) (payload rest : WireBytes)
    (h : hdr.length = payload.length) :
    splitFramePayload hdr (payload ++ rest) = some (payload, rest) := by
  unfold splitFramePayload
  have hle : hdr.length ≤ (payload ++ rest).length := by
    rw [h, List.length_append]; omega
  rw [if_pos hle]
  rw [h, List.take_left, List.drop_left]

theorem parseFrameWire_encodeFrame (f : H2Frame) (rest : WireBytes)
    (hl : (f.payload ++ rest).length < 16777216)
    (ht : f.frameType < 256) (hf : f.flags < 256)
    (hs : f.streamId < 2147483648) :
    parseFrameWire (encodeFrame f ++ rest) = some (f, rest) := by
  unfold encodeFrame parseFrameWire
  have hlen_f : (H2Frame.header f).length < 16777216 := by
    unfold H2Frame.header
    simp only
    have h1 : f.payload.length ≤ (f.payload ++ rest).length := by
      rw [List.length_append]; omega
    omega
  have hparse := parseFrameHeader_encodeFrameHeader_append (H2Frame.header f) (f.payload ++ rest)
    hlen_f ht hf hs
  have hparse' : parseFrameHeader (encodeFrameHeader (H2Frame.header f) ++ f.payload ++ rest) =
      some (H2Frame.header f, f.payload ++ rest) := by
    simpa [List.append_assoc] using hparse
  rw [hparse']
  have hsplit := splitFramePayload_eq (H2Frame.header f) f.payload rest rfl
  simp only [hsplit]
  rfl

end HttpWire


-- ===========================================================================
-- 19. HTTP/2 control-frame payload codecs and padded HEADERS/DATA slicing
-- ===========================================================================

namespace HttpWire

/-- Bit test mirroring `(flags & 2^k) != 0`. -/
def hasBit (flags k : Nat) : Bool := decide ((flags / 2 ^ k) % 2 = 1)


theorem getByte_append_left_eq (a b : WireBytes) (i : Nat) (ha : i < a.length) :
    getByte (a ++ b) i = getByte a i := by
  unfold getByte
  rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD,
    List.getElem?_append_left ha]

theorem getByte_append_right_eq (a b : WireBytes) (i : Nat) (ha : a.length ≤ i) :
    getByte (a ++ b) i = getByte b (i - a.length) := by
  unfold getByte
  rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD,
    List.getElem?_append_right ha]

/-- Payload octet value as produced by `_runtime_bytes_get` (always < 256). -/
def byteAt (data : WireBytes) (i : Nat) : Nat := getByte data i % 256

/-- 31-bit WINDOW_UPDATE increment payload: value masked to 31 bits; zero
    increments are rejected (RFC 9113 §6.9). -/
def encodeWindowUpdate (inc : Nat) : WireBytes := put32 (inc % 2147483648)

def parseWindowUpdate (payload : WireBytes) : Option Nat :=
  if 4 ≤ payload.length then
    let inc := (byteAt payload 0 % 128) * 16777216 +
      byteAt payload 1 * 65536 + byteAt payload 2 * 256 + byteAt payload 3
    if inc = 0 then none else some inc
  else none

theorem encodeWindowUpdate_length (inc : Nat) : (encodeWindowUpdate inc).length = 4 :=
  put32_length _

theorem parseWindowUpdate_encodeWindowUpdate (inc : Nat)
    (h1 : 1 ≤ inc) (h2 : inc < 2147483648) :
    parseWindowUpdate (encodeWindowUpdate inc) = some inc := by
  unfold parseWindowUpdate encodeWindowUpdate
  have hlen : (put32 (inc % 2147483648)).length = 4 := put32_length _
  rw [if_pos (by omega)]
  have hmod : inc % 2147483648 = inc := Nat.mod_eq_of_lt h2
  rw [hmod]
  unfold put32 byteAt getByte
  have h0 : ((((inc / 16777216) % 256) :: (inc / 65536) % 256 ::
      (inc / 256) % 256 :: inc % 256 :: []).getD 0 0 % 256 % 128) =
      ((inc / 16777216) % 256) % 128 := by simp
  have h1' : ((((inc / 16777216) % 256) :: (inc / 65536) % 256 ::
      (inc / 256) % 256 :: inc % 256 :: []).getD 1 0 % 256) =
      (inc / 65536) % 256 := by simp
  have h2' : ((((inc / 16777216) % 256) :: (inc / 65536) % 256 ::
      (inc / 256) % 256 :: inc % 256 :: []).getD 2 0 % 256) =
      (inc / 256) % 256 := by simp
  have h3' : ((((inc / 16777216) % 256) :: (inc / 65536) % 256 ::
      (inc / 256) % 256 :: inc % 256 :: []).getD 3 0 % 256) = inc % 256 := by simp
  simp only [h0, h1', h2', h3']
  have hid := put32_low31_id_of_lt inc h2
  have hne : inc ≠ 0 := by omega
  simp [hid, hne]

theorem parseWindowUpdate_none_of_short (payload : WireBytes)
    (h : payload.length < 4) : parseWindowUpdate payload = none := by
  unfold parseWindowUpdate
  have : ¬ 4 ≤ payload.length := by omega
  simp [this]

theorem parseWindowUpdate_none_of_zero (payload : WireBytes)
    (h4 : 4 ≤ payload.length)
    (h0 : byteAt payload 0 % 128 = 0) (h1 : byteAt payload 1 = 0)
    (h2 : byteAt payload 2 = 0) (h3 : byteAt payload 3 = 0) :
    parseWindowUpdate payload = none := by
  unfold parseWindowUpdate
  simp [h4, h0, h1, h2, h3]

/-- Successful WINDOW_UPDATE parse yields a positive 31-bit increment. -/
theorem parseWindowUpdate_some_props (payload : WireBytes) (inc : Nat)
    (h : parseWindowUpdate payload = some inc) :
    1 ≤ inc ∧ inc < 2147483648 ∧ 4 ≤ payload.length := by
  unfold parseWindowUpdate at h
  by_cases hl : 4 ≤ payload.length
  · simp only [hl, if_pos] at h
    split at h
    · contradiction
    · rename_i hne
      simp only [Option.some.injEq] at h
      subst h
      refine ⟨?_, ?_, hl⟩
      · omega
      · have b0 : byteAt payload 0 % 128 < 128 := Nat.mod_lt _ (by decide)
        have b1 : byteAt payload 1 < 256 := Nat.mod_lt _ (by decide)
        have b2 : byteAt payload 2 < 256 := Nat.mod_lt _ (by decide)
        have b3 : byteAt payload 3 < 256 := Nat.mod_lt _ (by decide)
        omega
  · simp only [hl, if_false] at h
    contradiction

/-- RST_STREAM payload: 32-bit error code. -/
def encodeRstStream (code : Nat) : WireBytes := put32 code

def parseRstStream (payload : WireBytes) : Option Nat :=
  if payload.length = 4 then
    some (byteAt payload 0 * 16777216 + byteAt payload 1 * 65536 +
      byteAt payload 2 * 256 + byteAt payload 3)
  else none

theorem parseRstStream_encodeRstStream (code : Nat) (h : code < 4294967296) :
    parseRstStream (encodeRstStream code) = some code := by
  unfold parseRstStream encodeRstStream
  have hlen : (put32 code).length = 4 := put32_length _
  rw [if_pos hlen]
  unfold put32 byteAt getByte
  have h0 : ((((code / 16777216) % 256) :: (code / 65536) % 256 ::
      (code / 256) % 256 :: code % 256 :: []).getD 0 0 % 256) =
      (code / 16777216) % 256 := by simp
  have h1 : ((((code / 16777216) % 256) :: (code / 65536) % 256 ::
      (code / 256) % 256 :: code % 256 :: []).getD 1 0 % 256) =
      (code / 65536) % 256 := by simp
  have h2 : ((((code / 16777216) % 256) :: (code / 65536) % 256 ::
      (code / 256) % 256 :: code % 256 :: []).getD 2 0 % 256) =
      (code / 256) % 256 := by simp
  have h3 : ((((code / 16777216) % 256) :: (code / 65536) % 256 ::
      (code / 256) % 256 :: code % 256 :: []).getD 3 0 % 256) = code % 256 := by simp
  simp only [h0, h1, h2, h3]
  rw [put32_id_of_lt code h]

theorem parseRstStream_some_width (payload : WireBytes) (code : Nat)
    (h : parseRstStream payload = some code) :
    code < 4294967296 ∧ payload.length = 4 := by
  unfold parseRstStream at h
  by_cases hl : payload.length = 4
  · simp only [hl, if_pos] at h
    simp only [Option.some.injEq] at h
    refine ⟨?_, hl⟩
    subst h
    have b0 : byteAt payload 0 < 256 := Nat.mod_lt _ (by decide)
    have b1 : byteAt payload 1 < 256 := Nat.mod_lt _ (by decide)
    have b2 : byteAt payload 2 < 256 := Nat.mod_lt _ (by decide)
    have b3 : byteAt payload 3 < 256 := Nat.mod_lt _ (by decide)
    omega
  · simp only [hl, if_false] at h
    contradiction

/-- GOAWAY payload (RFC 9113 §6.8): 31-bit last-stream-id then 32-bit error
    code; optional debug data is not modelled. -/
def encodeGoAway (last errorCode : Nat) : WireBytes :=
  put32 (last % 2147483648) ++ put32 errorCode

def parseGoAwayLast (payload : WireBytes) : Nat :=
  if 8 ≤ payload.length then
    (byteAt payload 0 % 128) * 16777216 + byteAt payload 1 * 65536 +
      byteAt payload 2 * 256 + byteAt payload 3
  else 0

def parseGoAwayError (payload : WireBytes) : Nat :=
  if 8 ≤ payload.length then
    byteAt payload 4 * 16777216 + byteAt payload 5 * 65536 +
      byteAt payload 6 * 256 + byteAt payload 7
  else 0

theorem encodeGoAway_length (last errorCode : Nat) :
    (encodeGoAway last errorCode).length = 8 := by
  unfold encodeGoAway
  have h1 : (put32 (last % 2147483648)).length = 4 := put32_length _
  have h2 : (put32 errorCode).length = 4 := put32_length _
  simp [h1, h2]

theorem parseGoAway_encodeGoAway (last errorCode : Nat)
    (hl : last < 2147483648) (he : errorCode < 4294967296) :
    parseGoAwayLast (encodeGoAway last errorCode) = last ∧
    parseGoAwayError (encodeGoAway last errorCode) = errorCode := by
  unfold parseGoAwayLast parseGoAwayError encodeGoAway
  have hlen : 8 ≤ (put32 (last % 2147483648) ++ put32 errorCode).length := by
    have h1 : (put32 (last % 2147483648)).length = 4 := put32_length _
    have h2 : (put32 errorCode).length = 4 := put32_length _
    simp [h1, h2]
  simp only [hlen, if_pos]
  have hmod : last % 2147483648 = last := Nat.mod_eq_of_lt hl
  rw [hmod]
  have hb0 : byteAt (put32 last ++ put32 errorCode) 0 = (last / 16777216) % 256 := by
    unfold byteAt put32
    rw [getByte_append_left_eq _ _ 0 (by simp [put32])]
    simp [getByte]
  have hb1 : byteAt (put32 last ++ put32 errorCode) 1 = (last / 65536) % 256 := by
    unfold byteAt put32
    rw [getByte_append_left_eq _ _ 1 (by simp [put32])]
    simp [getByte]
  have hb2 : byteAt (put32 last ++ put32 errorCode) 2 = (last / 256) % 256 := by
    unfold byteAt put32
    rw [getByte_append_left_eq _ _ 2 (by simp [put32])]
    simp [getByte]
  have hb3 : byteAt (put32 last ++ put32 errorCode) 3 = last % 256 := by
    unfold byteAt put32
    rw [getByte_append_left_eq _ _ 3 (by simp [put32])]
    simp [getByte]
  have hb4 : byteAt (put32 last ++ put32 errorCode) 4 = (errorCode / 16777216) % 256 := by
    unfold byteAt put32
    rw [getByte_append_right_eq _ _ 4 (by simp [put32])]
    simp [getByte]
  have hb5 : byteAt (put32 last ++ put32 errorCode) 5 = (errorCode / 65536) % 256 := by
    unfold byteAt put32
    rw [getByte_append_right_eq _ _ 5 (by simp [put32])]
    simp [getByte]
  have hb6 : byteAt (put32 last ++ put32 errorCode) 6 = (errorCode / 256) % 256 := by
    unfold byteAt put32
    rw [getByte_append_right_eq _ _ 6 (by simp [put32])]
    simp [getByte]
  have hb7 : byteAt (put32 last ++ put32 errorCode) 7 = errorCode % 256 := by
    unfold byteAt put32
    rw [getByte_append_right_eq _ _ 7 (by simp [put32])]
    simp [getByte]
  rw [hb0, hb1, hb2, hb3, hb4, hb5, hb6, hb7]
  constructor
  · have hm : last / 16777216 < 128 := Nat.div_lt_of_lt_mul (by omega)
    have hmm : (last / 16777216) % 256 = last / 16777216 := by
      have := Nat.mod_lt (last / 16777216) (show 0 < 256 by decide)
      omega
    have hmm128 : (last / 16777216) % 128 = last / 16777216 :=
      Nat.mod_eq_of_lt hm
    rw [hmm, hmm128]
    have h1 := Nat.div_add_mod last 16777216
    have h2 := Nat.div_add_mod (last / 16777216) 256
    have h3 := Nat.div_add_mod (last / 65536) 256
    have h4 := Nat.div_add_mod (last / 256) 256
    omega
  · exact put32_id_of_lt errorCode he

theorem parseGoAwayLast_lt (payload : WireBytes) :
    parseGoAwayLast payload < 2147483648 := by
  unfold parseGoAwayLast
  split
  · have b0 : byteAt payload 0 % 128 < 128 := Nat.mod_lt _ (by decide)
    have b1 : byteAt payload 1 < 256 := Nat.mod_lt _ (by decide)
    have b2 : byteAt payload 2 < 256 := Nat.mod_lt _ (by decide)
    have b3 : byteAt payload 3 < 256 := Nat.mod_lt _ (by decide)
    omega
  · omega

theorem parseGoAwayLast_none_of_short (payload : WireBytes)
    (h : payload.length < 8) : parseGoAwayLast payload = 0 := by
  unfold parseGoAwayLast
  have : ¬ 8 ≤ payload.length := by omega
  simp [this]

/-- SETTINGS entry: 16-bit identifier and 32-bit value. -/
structure Setting where
  key : Nat
  value : Nat
deriving DecidableEq, Repr

def settingPrefix (s : Setting) : WireBytes :=
  [((s.key % 65536) / 256) % 256, (s.key % 65536) % 256,
   ((s.value % 4294967296) / 16777216) % 256,
   ((s.value % 4294967296) / 65536) % 256,
   ((s.value % 4294967296) / 256) % 256,
   (s.value % 4294967296) % 256]

theorem settingPrefix_length (s : Setting) : (settingPrefix s).length = 6 := rfl

/-- Byte of a 6-element literal `settingPrefix` at a fixed index. -/
theorem settingPrefix_byte0 (s : Setting) :
    byteAt (settingPrefix s) 0 = ((s.key % 65536) / 256) % 256 := by
  unfold byteAt getByte settingPrefix; simp

theorem settingPrefix_byte1 (s : Setting) :
    byteAt (settingPrefix s) 1 = (s.key % 65536) % 256 := by
  unfold byteAt getByte settingPrefix; simp

theorem settingPrefix_byte2 (s : Setting) :
    byteAt (settingPrefix s) 2 = ((s.value % 4294967296) / 16777216) % 256 := by
  unfold byteAt getByte settingPrefix; simp

theorem settingPrefix_byte3 (s : Setting) :
    byteAt (settingPrefix s) 3 = ((s.value % 4294967296) / 65536) % 256 := by
  unfold byteAt getByte settingPrefix; simp

theorem settingPrefix_byte4 (s : Setting) :
    byteAt (settingPrefix s) 4 = ((s.value % 4294967296) / 256) % 256 := by
  unfold byteAt getByte settingPrefix; simp

theorem settingPrefix_byte5 (s : Setting) :
    byteAt (settingPrefix s) 5 = (s.value % 4294967296) % 256 := by
  unfold byteAt getByte settingPrefix; simp

def encodeSettings : List Setting → WireBytes
  | [] => []
  | s :: rest => settingPrefix s ++ encodeSettings rest

def parseSettingsAux (data : WireBytes) (pos fuel : Nat) : List Setting :=
  match fuel with
  | 0 => []
  | fuel + 1 =>
      if pos + 6 ≤ data.length then
        { key := byteAt data pos * 256 + byteAt data (pos + 1)
          value := byteAt data (pos + 2) * 16777216 + byteAt data (pos + 3) * 65536 +
            byteAt data (pos + 4) * 256 + byteAt data (pos + 5) } ::
          parseSettingsAux data (pos + 6) fuel
      else []

def parseSettings (data : WireBytes) : List Setting :=
  parseSettingsAux data 0 (data.length / 6 + 1)

theorem parseSettingsAux_cons (data : WireBytes) (pos fuel : Nat)
    (h : pos + 6 ≤ data.length) :
    parseSettingsAux data pos (fuel + 1) =
      { key := byteAt data pos * 256 + byteAt data (pos + 1)
        value := byteAt data (pos + 2) * 16777216 + byteAt data (pos + 3) * 65536 +
          byteAt data (pos + 4) * 256 + byteAt data (pos + 5) } ::
        parseSettingsAux data (pos + 6) fuel := by
  simp [parseSettingsAux, h]

theorem parseSettingsAux_nil (data : WireBytes) (pos fuel : Nat)
    (h : ¬ pos + 6 ≤ data.length) :
    parseSettingsAux data pos (fuel + 1) = [] := by
  simp [parseSettingsAux, h]

theorem byteAt_append_left (a b : WireBytes) (i : Nat) (ha : i < a.length) :
    byteAt (a ++ b) i = byteAt a i := by
  unfold byteAt
  rw [getByte_append_left_eq a b i ha]

theorem byteAt_append_right (a b : WireBytes) (i : Nat) (ha : a.length ≤ i) :
    byteAt (a ++ b) i = byteAt b (i - a.length) := by
  unfold byteAt
  rw [getByte_append_right_eq a b i ha]

theorem parseSettingsAux_append_shift (a b : WireBytes) :
    ∀ (k fuel : Nat), k ≤ b.length →
      parseSettingsAux (a ++ b) (a.length + k) fuel =
        parseSettingsAux b k fuel := by
  intro k fuel
  induction fuel generalizing a b k with
  | zero => intro _; rfl
  | succ fuel ih =>
      intro hk
      have hlen : (a ++ b).length = a.length + b.length := List.length_append
      by_cases h : k + 6 ≤ b.length
      · have hge : a.length + k + 6 ≤ (a ++ b).length := by omega
        rw [parseSettingsAux_cons (a ++ b) (a.length + k) fuel hge]
        rw [parseSettingsAux_cons b k fuel h]
        have e0 : byteAt (a ++ b) (a.length + k) = byteAt b k := by
          have := byteAt_append_right a b (a.length + k) (by omega)
          have hsub : a.length + k - a.length = k := by omega
          rwa [hsub] at this
        have e1 : byteAt (a ++ b) (a.length + k + 1) = byteAt b (k + 1) := by
          have := byteAt_append_right a b (a.length + k + 1) (by omega)
          have hsub : a.length + k + 1 - a.length = k + 1 := by omega
          rwa [hsub] at this
        have e2 : byteAt (a ++ b) (a.length + k + 2) = byteAt b (k + 2) := by
          have := byteAt_append_right a b (a.length + k + 2) (by omega)
          have hsub : a.length + k + 2 - a.length = k + 2 := by omega
          rwa [hsub] at this
        have e3 : byteAt (a ++ b) (a.length + k + 3) = byteAt b (k + 3) := by
          have := byteAt_append_right a b (a.length + k + 3) (by omega)
          have hsub : a.length + k + 3 - a.length = k + 3 := by omega
          rwa [hsub] at this
        have e4 : byteAt (a ++ b) (a.length + k + 4) = byteAt b (k + 4) := by
          have := byteAt_append_right a b (a.length + k + 4) (by omega)
          have hsub : a.length + k + 4 - a.length = k + 4 := by omega
          rwa [hsub] at this
        have e5 : byteAt (a ++ b) (a.length + k + 5) = byteAt b (k + 5) := by
          have := byteAt_append_right a b (a.length + k + 5) (by omega)
          have hsub : a.length + k + 5 - a.length = k + 5 := by omega
          rwa [hsub] at this
        rw [e0, e1, e2, e3, e4, e5]
        have htail := ih a b (k + 6) (by omega)
        have hpos : a.length + k + 6 = a.length + (k + 6) := by omega
        rw [hpos, htail]
      · have hn : ¬ a.length + k + 6 ≤ (a ++ b).length := by omega
        rw [parseSettingsAux_nil (a ++ b) (a.length + k) fuel hn]
        rw [parseSettingsAux_nil b k fuel (by omega)]

/-- Encoded SETTINGS entries parse back to the same list when keys fit
    16 bits, values fit 32 bits, and fewer than 6 trailing octets remain. -/
theorem parseSettingsAux_encode_aux (ss : List Setting) (rest : WireBytes)
    (hk : ∀ s ∈ ss, s.key < 65536) (hv : ∀ s ∈ ss, s.value < 4294967296)
    (hrest : rest.length < 6) :
    ∀ fuel, ss.length ≤ fuel →
      parseSettingsAux (encodeSettings ss ++ rest) 0 fuel = ss := by
  intro fuel
  induction fuel generalizing ss with
  | zero =>
      intro hle
      cases ss with
      | nil => rfl
      | cons s ss => simp at hle
  | succ fuel ih =>
      intro hle
      cases ss with
      | nil =>
          have hnot : ¬ 0 + 6 ≤ (encodeSettings [] ++ rest).length := by
            simp [encodeSettings]; omega
          rw [parseSettingsAux_nil _ 0 fuel hnot]
      | cons s ss =>
          have hk0 : s.key < 65536 := hk s (by simp)
          have hv0 : s.value < 4294967296 := hv s (by simp)
          have hkrest : ∀ x ∈ ss, x.key < 65536 := by
            intro x hx; exact hk x (by simp [hx])
          have hvrest : ∀ x ∈ ss, x.value < 4294967296 := by
            intro x hx; exact hv x (by simp [hx])
          have hpref : encodeSettings (s :: ss) = settingPrefix s ++ encodeSettings ss := rfl
          have hsplit : encodeSettings (s :: ss) ++ rest =
              settingPrefix s ++ (encodeSettings ss ++ rest) := by
            rw [hpref]
            simp [List.append_assoc]
          have hlen : (encodeSettings (s :: ss) ++ rest).length =
              6 + (encodeSettings ss ++ rest).length := by
            rw [hsplit]
            simp only [List.length_append, settingPrefix_length]
          have hge : 0 + 6 ≤ (encodeSettings (s :: ss) ++ rest).length := by omega
          rw [parseSettingsAux_cons _ 0 fuel hge]
          have hkmod : s.key % 65536 = s.key := Nat.mod_eq_of_lt hk0
          have hvmod : s.value % 4294967296 = s.value := Nat.mod_eq_of_lt hv0
          have hb0 : byteAt (encodeSettings (s :: ss) ++ rest) 0 =
              byteAt (settingPrefix s) 0 := by
            rw [hsplit]
            exact byteAt_append_left _ _ 0 (by rw [settingPrefix_length]; decide)
          have hb1 : byteAt (encodeSettings (s :: ss) ++ rest) 1 =
              byteAt (settingPrefix s) 1 := by
            rw [hsplit]
            exact byteAt_append_left _ _ 1 (by rw [settingPrefix_length]; decide)
          have hb2 : byteAt (encodeSettings (s :: ss) ++ rest) 2 =
              byteAt (settingPrefix s) 2 := by
            rw [hsplit]
            exact byteAt_append_left _ _ 2 (by rw [settingPrefix_length]; decide)
          have hb3 : byteAt (encodeSettings (s :: ss) ++ rest) 3 =
              byteAt (settingPrefix s) 3 := by
            rw [hsplit]
            exact byteAt_append_left _ _ 3 (by rw [settingPrefix_length]; decide)
          have hb4 : byteAt (encodeSettings (s :: ss) ++ rest) 4 =
              byteAt (settingPrefix s) 4 := by
            rw [hsplit]
            exact byteAt_append_left _ _ 4 (by rw [settingPrefix_length]; decide)
          have hb5 : byteAt (encodeSettings (s :: ss) ++ rest) 5 =
              byteAt (settingPrefix s) 5 := by
            rw [hsplit]
            exact byteAt_append_left _ _ 5 (by rw [settingPrefix_length]; decide)
          rw [hb0, hb1, hb2, hb3, hb4, hb5,
            settingPrefix_byte0, settingPrefix_byte1, settingPrefix_byte2,
            settingPrefix_byte3, settingPrefix_byte4, settingPrefix_byte5,
            hkmod, hvmod]
          have hkey : (s.key / 256) % 256 * 256 + s.key % 256 = s.key :=
            put16_id_of_lt s.key hk0
          have hval : (s.value / 16777216) % 256 * 16777216 +
              (s.value / 65536) % 256 * 65536 + (s.value / 256) % 256 * 256 +
              s.value % 256 = s.value := put32_id_of_lt s.value hv0
          have htail : parseSettingsAux (encodeSettings (s :: ss) ++ rest) 6 fuel =
              parseSettingsAux (encodeSettings ss ++ rest) 0 fuel := by
            rw [hsplit]
            have h := parseSettingsAux_append_shift (settingPrefix s) (encodeSettings ss ++ rest)
              0 fuel (by omega)
            rw [settingPrefix_length] at h
            exact h
          rw [hkey, hval, htail]
          have hlen_ss : ss.length ≤ fuel := by simp at hle; omega
          rw [ih ss hkrest hvrest hlen_ss]

theorem encodeSettings_length (ss : List Setting) :
    (encodeSettings ss).length = 6 * ss.length := by
  induction ss with
  | nil => rfl
  | cons s rest ih =>
      have hpref : encodeSettings (s :: rest) = settingPrefix s ++ encodeSettings rest := rfl
      rw [hpref]
      simp only [List.length_append, settingPrefix_length, ih, List.length_cons]
      omega

/-- SETTINGS payload round-trip for a list of in-range settings. -/
theorem parseSettings_encodeSettings (ss : List Setting)
    (hk : ∀ s ∈ ss, s.key < 65536) (hv : ∀ s ∈ ss, s.value < 4294967296) :
    parseSettings (encodeSettings ss) = ss := by
  unfold parseSettings
  have hlen := encodeSettings_length ss
  have hmul : (6 * ss.length) / 6 = ss.length := Nat.mul_div_right ss.length (by decide)
  have hfuel : ss.length ≤ (encodeSettings ss).length / 6 + 1 := by
    rw [hlen, hmul]; omega
  have h := parseSettingsAux_encode_aux ss [] hk hv (by simp)
    (fuel := (encodeSettings ss).length / 6 + 1) hfuel
  have heq : encodeSettings ss ++ [] = encodeSettings ss := List.append_nil _
  rw [heq] at h
  exact h

/-- SETTINGS payload round-trip with fewer than 6 trailing octets. -/
theorem parseSettings_encodeSettings_rest (ss : List Setting) (rest : WireBytes)
    (hk : ∀ s ∈ ss, s.key < 65536) (hv : ∀ s ∈ ss, s.value < 4294967296)
    (hrest : rest.length < 6) :
    parseSettings (encodeSettings ss ++ rest) = ss := by
  unfold parseSettings
  apply parseSettingsAux_encode_aux ss rest hk hv hrest
  have hlen := encodeSettings_length ss
  have hle : 6 * ss.length ≤ (encodeSettings ss ++ rest).length := by
    rw [List.length_append, hlen]
    omega
  have hdiv : (6 * ss.length) / 6 ≤ (encodeSettings ss ++ rest).length / 6 :=
    Nat.div_le_div_right hle
  rw [Nat.mul_div_right ss.length (by decide)] at hdiv
  omega

end HttpWire

namespace HttpWire
/-- Leading slice offset for padded HEADERS/DATA: 1-octet pad length when
    PADDED is set, plus a 5-octet priority field prefix when PRIORITY is set. -/
def padStart (flags : Nat) : Nat :=
  (if hasBit flags 3 then 1 else 0) + (if hasBit flags 5 then 5 else 0)

/-- Trailing slice boundary before subtracting the pad length. -/
def padEnd (flags : Nat) (payload : WireBytes) : Nat :=
  if hasBit flags 3 then
    match payload with
    | p :: _ => payload.length - p
    | [] => payload.length
  else payload.length

/-- Padded HEADERS/DATA payload slice as computed in the client and server
    receive paths; rejects `end < start` as malformed. -/
def padSlice (flags : Nat) (payload : WireBytes) : Option (Nat × Nat) :=
  if padEnd flags payload < padStart flags then none
  else some (padStart flags, padEnd flags payload)

theorem padSlice_unpadded (flags : Nat) (payload : WireBytes)
    (hno : hasBit flags 3 = false) (hprio : hasBit flags 5 = false) :
    padSlice flags payload = some (0, payload.length) := by
  unfold padSlice padStart padEnd
  simp [hno, hprio]

theorem padSlice_none_when_short_priority (flags : Nat)
    (payload : WireBytes) (hno : hasBit flags 3 = false)
    (hp : hasBit flags 5 = true) (hlen : payload.length < 5) :
    padSlice flags payload = none := by
  unfold padSlice padStart padEnd
  simp [hno, hp]
  omega

/-- A padded payload with pad length `p` and enough body so that the closing
    boundary is after the start yields the exact `(start, length - p)` slice. -/
theorem padSlice_padded_bounds (flags : Nat) (p : Nat) (rest : WireBytes)
    (hp : hasBit flags 3 = true)
    (hlen : 1 + rest.length ≥ 1 + p + (if hasBit flags 5 then 5 else 0)) :
    ∃ sl, padSlice flags (p :: rest) = some sl ∧
      sl.1 = 1 + (if hasBit flags 5 then 5 else 0) ∧
      sl.2 = (p :: rest).length - p := by
  refine ⟨(1 + (if hasBit flags 5 then 5 else 0), (p :: rest).length - p), ?_, rfl, rfl⟩
  unfold padSlice padStart padEnd
  simp only [hp, if_true]
  have hlen' : (p :: rest).length - p = 1 + (rest.length - p) := by
    simp only [List.length_cons]; omega
  rw [hlen']
  have hok : ¬ 1 + (rest.length - p) < 1 + (if hasBit flags 5 then 5 else 0) := by omega
  simp [hok]

/-- Unpadded payload with PRIORITY flag: the caller advances by 5 octets and
    the payload is accepted as long as it is at least 5 octets long. -/
theorem padSlice_unpadded_priority_ok (flags : Nat) (payload : WireBytes)
    (hno : hasBit flags 3 = false) (hp : hasBit flags 5 = true)
    (hlen : 5 ≤ payload.length) :
    padSlice flags payload = some (5, payload.length) := by
  unfold padSlice padStart padEnd
  simp [hno, hp]
  omega

theorem padSlice_never_increases_count (flags : Nat) (payload : WireBytes)
    (sl : Nat × Nat) (h : padSlice flags payload = some sl) :
    sl.1 ≤ sl.2 ∧ sl.2 ≤ payload.length := by
  unfold padSlice at h
  have hle : ¬ padEnd flags payload < padStart flags := by
    intro hlt
    rw [if_pos hlt] at h
    cases h
  rw [if_neg hle] at h
  simp only [Option.some.injEq] at h
  subst h
  constructor
  · exact Nat.le_of_not_gt hle
  · unfold padEnd at *
    split
    · cases payload with
      | nil => simp
      | cons x xs =>
          simp only [List.length_cons]; omega
    · exact Nat.le_refl _

/-- Padded HEADERS with zero-length payload is rejected (client `end < 1`). -/
theorem padSlice_padded_empty_none (flags : Nat)
    (hp : hasBit flags 3 = true) :
    padSlice flags [] = none := by
  unfold padSlice padStart padEnd
  simp [hp]

/-- Pad-length byte round-trip: payload `p :: (body ++ padding)` where
    `padding.length = p` yields boundaries `(1, 1 + body.length)`, i.e. the
    retained block is exactly `body`. -/
theorem padSlice_padded_exact (flags : Nat) (p : Nat) (body padding : WireBytes)
    (hp : hasBit flags 3 = true)
    (hlen : padding.length = p)
    (hprio : hasBit flags 5 = false) :
    padSlice flags (p :: (body ++ padding)) = some (1, 1 + body.length) := by
  unfold padSlice padStart padEnd
  simp only [hp, hprio, if_true, Bool.false_eq_true, if_false, Nat.add_zero]
  have hlenall : (p :: (body ++ padding)).length = 1 + (body.length + padding.length) := by
    simp [List.length_append]; omega
  have hsub : (p :: (body ++ padding)).length - p = 1 + body.length := by
    rw [hlenall, hlen]; omega
  rw [hsub]
  have hok : ¬ 1 + body.length < 1 := by omega
  simp [hok]

end HttpWire

-- ===========================================================================
-- 20. HPACK header-block literal encoding and decoding
-- ===========================================================================

namespace HpackBlock

abbrev HBytes := List Nat

/-- Cursor form of continuation decoding: returns the decoded integer together
    with the bytes following the integer. -/
def decodeContCursor : HBytes → Option (Nat × HBytes)
  | [] => none
  | b :: rest =>
      if b < 128 then some (b, rest)
      else
        match decodeContCursor rest with
        | some (r, rest') => some (b % 128 + 128 * r, rest')
        | none => none

/-- Cursor prefix-integer decoder mirroring `nethttp_hpack_decode_int`. -/
def decodeIntCursor (bits : Nat) (bytes : HBytes) : Option (Nat × HBytes) :=
  match bytes with
  | [] => none
  | b :: rest =>
      let mx := prefixMax bits
      let low := b % 2 ^ bits
      if low < mx then some (low, rest)
      else
        match decodeContCursor rest with
        | some (r, rest') => some (mx + r, rest')
        | none => none

theorem decodeContCursor_encodeCont_append (v : Nat) (rest : HBytes) :
    decodeContCursor (encodeCont v ++ rest) = some (v, rest) := by
  induction v using Nat.strongRecOn with
  | ind v ih =>
    by_cases hv : v < 128
    · have he : encodeCont v = [v] := by rw [encodeCont.eq_1]; simp [hv]
      rw [he]
      simp [decodeContCursor, hv]
    · have hdiv : v / 128 < v := Nat.div_lt_self (by omega) (by decide)
      have he : encodeCont v = (128 + v % 128) :: encodeCont (v / 128) := by
        rw [encodeCont.eq_1]; simp [hv]
      have hmodlt : v % 128 < 128 := Nat.mod_lt v (by decide)
      have hbig : ¬ (128 + v % 128 < 128) := by omega
      have hmod : (128 + v % 128) % 128 = v % 128 := by
        rw [Nat.add_mod]
        have : 128 % 128 = 0 := by decide
        rw [this]
        simp [Nat.mod_eq_of_lt hmodlt]
      rw [he]
      simp only [List.cons_append, decodeContCursor, hbig, if_false]
      have hrec := ih (v / 128) hdiv
      rw [hrec]
      simp only [hmod]
      have hdm := Nat.div_add_mod v 128
      have hres : v % 128 + 128 * (v / 128) = v := by omega
      rw [hres]

theorem decodeIntCursor_encodeInt_append (bits first value : Nat) (rest : HBytes)
    (hbits : 0 < bits) (hfirst : first % 2 ^ bits = 0)
    (hhead : first + prefixMax bits < 256) :
    decodeIntCursor bits (encodeInt bits first value ++ rest) = some (value, rest) := by
  unfold decodeIntCursor
  by_cases hv : value < prefixMax bits
  · have he := encodeInt_of_lt bits first value hv
    rw [he]
    simp only [List.cons_append]
    have hpow : value < 2 ^ bits := by
      have := prefixMax_lt_pow bits hbits
      omega
    have hlow : (first + value) % 2 ^ bits = value :=
      add_mod_of_dvd_pow first value bits hfirst hpow
    have hlt : value < prefixMax bits := hv
    simp [hlow, hlt]
  · have he := encodeInt_of_ge bits first value hv
    rw [he]
    simp only [List.cons_append]
    have hpre : prefixMax bits < 2 ^ bits := prefixMax_lt_pow bits hbits
    have hlow : (first + prefixMax bits) % 2 ^ bits = prefixMax bits :=
      add_mod_of_dvd_pow first (prefixMax bits) bits hfirst hpre
    have hnlt : ¬ (prefixMax bits < prefixMax bits) := by omega
    have hrec := decodeContCursor_encodeCont_append (value - prefixMax bits) rest
    simp [hlow, hnlt, hrec]
    have hv_ge : prefixMax bits ≤ value := by omega
    omega

theorem decodeIntCursor_0 (bits value : Nat) (rest : HBytes)
    (hbits : 0 < bits) (hhead : prefixMax bits < 256) :
    decodeIntCursor bits (encodeInt bits 0 value ++ rest) = some (value, rest) := by
  have h := decodeIntCursor_encodeInt_append bits 0 value rest hbits (by simp) (by omega)
  exact h

/-- Raw (non-Huffman) HPACK string: 7-bit prefix length then literal octets. -/
def encodeRawString (s : HBytes) : HBytes :=
  encodeInt 7 0 s.length ++ s

/-- Decode one raw string at the cursor. -/
def decodeRawString (bytes : HBytes) : Option (HBytes × HBytes) :=
  match decodeIntCursor 7 bytes with
  | none => none
  | some (len, rest) =>
      if len ≤ rest.length then
        some (rest.take len, rest.drop len)
      else none

theorem decodeRawString_encodeRawString_append (s rest : HBytes) :
    decodeRawString (encodeRawString s ++ rest) = some (s, rest) := by
  have h : decodeIntCursor 7 (encodeInt 7 0 s.length ++ (s ++ rest)) =
      some (s.length, s ++ rest) :=
    decodeIntCursor_0 7 s.length (s ++ rest) (by decide) (by decide)
  have hsq : encodeRawString s ++ rest =
      encodeInt 7 0 s.length ++ (s ++ rest) := by
    unfold encodeRawString
    simp [List.append_assoc]
  unfold decodeRawString
  rw [hsq, h]
  have hle : s.length ≤ (s ++ rest).length := by
    rw [List.length_append]; omega
  simp [hle, List.take_left, List.drop_left]

/-- Literal header field with new name, without indexing (RFC 7541 §6.2.2:
    `0000` prefix with name index 0, raw name string, raw value string). -/
def encodeRawLiteral (name value : HBytes) : HBytes :=
  encodeInt 4 0 0 ++ encodeRawString name ++ encodeRawString value

def decodeRawLiteral (bytes : HBytes) : Option ((HBytes × HBytes) × HBytes) :=
  match decodeIntCursor 4 bytes with
  | none => none
  | some (idx, rest) =>
      if idx = 0 then
        match decodeRawString rest with
        | none => none
        | some (name, rest') =>
            match decodeRawString rest' with
            | none => none
            | some (value, rest'') => some ((name, value), rest'')
      else none

theorem decodeRawLiteral_encodeRawLiteral_append (name value rest : HBytes) :
    decodeRawLiteral (encodeRawLiteral name value ++ rest) =
      some ((name, value), rest) := by
  have hsq : encodeRawLiteral name value ++ rest =
      encodeInt 4 0 0 ++ (encodeRawString name ++ (encodeRawString value ++ rest)) := by
    unfold encodeRawLiteral
    simp [List.append_assoc]
  unfold decodeRawLiteral
  rw [hsq]
  have h0 : decodeIntCursor 4 (encodeInt 4 0 0 ++
      (encodeRawString name ++ (encodeRawString value ++ rest))) =
      some (0, encodeRawString name ++ (encodeRawString value ++ rest)) :=
    decodeIntCursor_0 4 0 _ (by decide) (by decide)
  rw [h0]
  have h1 := decodeRawString_encodeRawString_append name (encodeRawString value ++ rest)
  have h2 := decodeRawString_encodeRawString_append value rest
  simp only [if_true, h1, h2]

/-- Encode a list of literal header fields (flattened into one header block). -/
def encodeRawFields : List (HBytes × HBytes) → HBytes
  | [] => []
  | f :: fs => encodeRawLiteral f.1 f.2 ++ encodeRawFields fs

/-- Decode exactly `fuel` literal fields, returning the remaining block bytes. -/
def decodeRawFields (fuel : Nat) (bytes : HBytes) :
    Option (List (HBytes × HBytes) × HBytes) :=
  match fuel with
  | 0 => some ([], bytes)
  | fuel + 1 =>
      match decodeRawLiteral bytes with
      | none => none
      | some (f, rest) =>
          match decodeRawFields fuel rest with
          | none => none
          | some (fs, rest') => some (f :: fs, rest')

theorem decodeRawFields_encodeRawFields_append (fs : List (HBytes × HBytes))
    (rest : HBytes) :
    decodeRawFields fs.length (encodeRawFields fs ++ rest) = some (fs, rest) := by
  induction fs with
  | nil =>
      simp [encodeRawFields, decodeRawFields]
  | cons f fs ih =>
      unfold encodeRawFields
      have hstep : encodeRawLiteral f.1 f.2 ++ encodeRawFields fs ++ rest =
          encodeRawLiteral f.1 f.2 ++ (encodeRawFields fs ++ rest) := by
        simp [List.append_assoc]
      rw [hstep]
      unfold decodeRawFields
      simp only [List.length_cons]
      have h1 := decodeRawLiteral_encodeRawLiteral_append f.1 f.2
        (encodeRawFields fs ++ rest)
      rw [h1]
      simp only
      rw [ih]

/-- Header block round-trip for literal-without-indexing fields. -/
theorem decodeRawFields_encodeRawFields (fs : List (HBytes × HBytes)) :
    decodeRawFields fs.length (encodeRawFields fs) = some (fs, []) := by
  have h := decodeRawFields_encodeRawFields_append fs []
  simpa using h

/-- Decoding a positive number of literal fields never succeeds on empty input
    (the prefix integer cursor fails immediately). -/
theorem decodeRawFields_succ_not_empty (fuel : Nat) (bytes : HBytes)
    (fs : List (HBytes × HBytes)) (rest : HBytes)
    (h : decodeRawFields (fuel + 1) bytes = some (fs, rest)) :
    bytes ≠ [] := by
  intro hnil
  subst hnil
  simp [decodeRawFields, decodeRawLiteral, decodeIntCursor] at h

end HpackBlock

-- ===========================================================================
-- 21. HTTP/1.1 chunked-body prefix scanning and pipelined boundaries
-- ===========================================================================

namespace Http1Chunked

/-- Byte sequences (octet codes) used by the chunked scanner. -/
abbrev CBytes := List Nat

/-- Find the first CRLF at or after `pos` in `suf`, where `suf` is the suffix
    that starts at absolute offset `pos`.  Returns the absolute offset of the
    CR.  Mirrors `http_find_crlf_from`. -/
def findCRLFRec : CBytes → Nat → Option Nat
  | [], _ => none
  | [_], _ => none
  | b :: c :: rest, pos =>
      if b = 13 ∧ c = 10 then some pos else findCRLFRec (c :: rest) (pos + 1)

/-- A found CRLF stays found when bytes are appended after the scanned buffer. -/
theorem findCRLFRec_append_some (suf extra : CBytes) (pos cr : Nat)
    (h : findCRLFRec suf pos = some cr) :
    findCRLFRec (suf ++ extra) pos = some cr := by
  induction suf generalizing pos with
  | nil => simp [findCRLFRec] at h
  | cons b rest ih =>
      cases rest with
      | nil => simp [findCRLFRec] at h
      | cons c rest2 =>
          simp only [List.cons_append] at h ⊢
          simp only [findCRLFRec] at h ⊢
          split at h
          · rename_i hpt
            rw [if_pos hpt]
            exact h
          · rename_i hpt
            rw [if_neg hpt]
            exact ih (pos + 1) h

/-- Bounds for a found CRLF: it starts at or after the scan start and its two
    bytes fit in the scanned suffix plus the starting offset. -/
theorem findCRLFRec_some_bounds (suf : CBytes) (pos cr : Nat)
    (h : findCRLFRec suf pos = some cr) :
    pos ≤ cr ∧ cr + 2 ≤ pos + suf.length := by
  induction suf generalizing pos with
  | nil => simp [findCRLFRec] at h
  | cons b rest ih =>
      cases rest with
      | nil => simp [findCRLFRec] at h
      | cons c rest2 =>
          simp only [findCRLFRec] at h
          split at h
          · rename_i hpt
            simp only [Option.some.injEq] at h
            subst h
            simp only [List.length_cons]
            omega
          · rename_i hpt
            have hb := ih (pos + 1) h
            simp only [List.length_cons] at hb ⊢
            omega

/-- A CRLF found in `buf.drop pos` ends inside `buf`. -/
theorem findCRLFRec_some_end_le (buf : CBytes) (pos cr : Nat)
    (h : findCRLFRec (buf.drop pos) pos = some cr) :
    cr + 2 ≤ buf.length := by
  have hb := findCRLFRec_some_bounds (buf.drop pos) pos cr h
  have hdrop : (buf.drop pos).length = buf.length - pos := List.length_drop ..
  omega

/-- A CRLF found in `buf.drop pos` means the scan start is inside `buf`. -/
theorem findCRLFRec_some_start_le (buf : CBytes) (pos cr : Nat)
    (h : findCRLFRec (buf.drop pos) pos = some cr) : pos ≤ buf.length := by
  have h1 : cr + 2 ≤ buf.length := findCRLFRec_some_end_le buf pos cr h
  have h2 := findCRLFRec_some_bounds (buf.drop pos) pos cr h
  omega

/-- Hex digit value, accepting upper- and lower-case ASCII digits. -/
def hexVal (b : Nat) : Option Nat :=
  if 48 ≤ b ∧ b ≤ 57 then some (b - 48)
  else if 65 ≤ b ∧ b ≤ 70 then some (b - 55)
  else if 97 ≤ b ∧ b ≤ 102 then some (b - 87)
  else none

theorem hexVal_some_le {b v : Nat} (h : hexVal b = some v) : v ≤ 15 := by
  unfold hexVal at h
  split at h
  · simp at h; omega
  · split at h
    · simp at h; omega
    · split at h
      · simp at h; omega
      · cases h

/-- Lower-case hex digit character of `v % 16`. -/
def hexDigitChar (v : Nat) : Nat :=
  if v % 16 < 10 then 48 + v % 16 else 87 + v % 16

theorem hexVal_hexDigitChar (v : Nat) :
    hexVal (hexDigitChar v) = some (v % 16) := by
  unfold hexDigitChar hexVal
  split
  · have h1 : 48 ≤ 48 + v % 16 := by omega
    have h2 : 48 + v % 16 ≤ 57 := by omega
    simp [h1, h2]
  · have h10 : 10 ≤ v % 16 := by omega
    have h15 : v % 16 ≤ 15 := by
      have := Nat.mod_lt v (by decide : 0 < 16)
      omega
    have h1 : ¬(48 ≤ 87 + v % 16 ∧ 87 + v % 16 ≤ 57) := by omega
    have h2 : ¬(65 ≤ 87 + v % 16 ∧ 87 + v % 16 ≤ 70) := by omega
    have h3 : 97 ≤ 87 + v % 16 := by omega
    have h4 : 87 + v % 16 ≤ 102 := by omega
    simp [h1, h2, h3, h4]

/-- Horner fold of hex digits with the `http_parse_hex_size` overflow guard
    checked before each multiply. -/
def parseHexFold : CBytes → Nat → Option Nat
  | [], acc => some acc
  | b :: rest, acc =>
      if 268435455 < acc then none
      else
        match hexVal b with
        | none => none
        | some v => parseHexFold rest (acc * 16 + v)

/-- Chunk-size parser: 1..8 hex digits, as in `http_parse_hex_size`. -/
def parseHexSize (digits : CBytes) : Option Nat :=
  if digits.length = 0 ∨ digits.length > 8 then none
  else parseHexFold digits 0

/-- Every accepted chunk size fits in 32 bits. -/
theorem parseHexFold_some_le (digits : CBytes) (acc r : Nat)
    (hacc : acc ≤ 268435455)
    (h : parseHexFold digits acc = some r) : r ≤ 4294967295 := by
  induction digits generalizing acc with
  | nil =>
      simp only [parseHexFold] at h
      simp only [Option.some.injEq] at h
      subst h
      omega
  | cons b rest ih =>
      cases rest with
      | nil =>
          simp only [parseHexFold] at h
          split at h
          · cases h
          · split at h
            · cases h
            · rename_i v hv
              simp only [Option.some.injEq] at h
              subst h
              have hvle := hexVal_some_le hv
              omega
      | cons c rest2 =>
          simp only [parseHexFold] at h
          split at h
          · cases h
          · split at h
            · cases h
            · rename_i v hv
              have h0 : parseHexFold (c :: rest2) (acc * 16 + v) = some r := h
              have hnot : ¬ 268435455 < acc * 16 + v := by
                intro hgt
                have hnone : parseHexFold (c :: rest2) (acc * 16 + v) = none := by
                  simp only [parseHexFold]
                  rw [if_pos hgt]
                rw [hnone] at h0
                cases h0
              have hguard : acc * 16 + v ≤ 268435455 := Nat.le_of_not_gt hnot
              exact ih (acc * 16 + v) hguard h0

theorem parseHexSize_some_le (digits : CBytes) (r : Nat)
    (h : parseHexSize digits = some r) : r ≤ 4294967295 := by
  unfold parseHexSize at h
  split at h
  · cases h
  · exact parseHexFold_some_le digits 0 r (by decide) h

theorem parseHexSize_some_length_le (digits : CBytes) (r : Nat)
    (h : parseHexSize digits = some r) : digits.length ≤ 8 := by
  unfold parseHexSize at h
  split at h
  · cases h
  · rename_i hcond
    omega

theorem parseHexSize_some_nonempty (digits : CBytes) (r : Nat)
    (h : parseHexSize digits = some r) : digits ≠ [] := by
  intro hnil
  unfold parseHexSize at h
  rw [hnil] at h
  simp at h

theorem parseHexSize_25 : parseHexSize [50, 53] = some 37 := by decide

theorem parseHexSize_ff : parseHexSize [102, 102] = some 255 := by decide

theorem parseHexSize_max8 :
    parseHexSize [102, 102, 102, 102, 102, 102, 102, 102] = some 4294967295 := by
  decide

theorem parseHexSize_nine_digits :
    parseHexSize [49, 48, 48, 48, 48, 48, 48, 48, 48] = none := by decide

theorem parseHexSize_bad_digit : parseHexSize [48, 122] = none := by decide

theorem parseHexSize_empty : parseHexSize [] = none := by decide

/-- The part of a chunk-size line before the first semicolon (the chunk
    extensions are ignored by the size parser). -/
def beforeSemicolon : CBytes → CBytes
  | [] => []
  | b :: rest => if b = 59 then [] else b :: beforeSemicolon rest

/-- Appending an extension after the first semicolon does not change the
    size part. -/
theorem beforeSemicolon_append_semicolon (line extra : CBytes) :
    beforeSemicolon (line ++ 59 :: extra) = beforeSemicolon line := by
  induction line with
  | nil => rfl
  | cons b rest ih =>
      simp only [List.cons_append, beforeSemicolon]
      split
      · rfl
      · rw [ih]

/-- `http_chunk_size_from_line`: split at `;`, trim OWS, parse hex. -/
def chunkSizeFromLine (line : CBytes) : Option Nat :=
  parseHexSize (Http1Persistent.trimOws (beforeSemicolon line))

/-- Chunk extensions after `;` are ignored by size parsing. -/
theorem chunkSizeFromLine_append_extension (line extra : CBytes) :
    chunkSizeFromLine (line ++ 59 :: extra) = chunkSizeFromLine line := by
  unfold chunkSizeFromLine
  rw [beforeSemicolon_append_semicolon]

theorem chunkSizeFromLine_25 : chunkSizeFromLine [50, 53] = some 37 := by decide

theorem chunkSizeFromLine_ext :
    chunkSizeFromLine [50, 53, 59, 97] = some 37 := by decide

theorem chunkSizeFromLine_ows :
    chunkSizeFromLine [32, 50, 53, 32] = some 37 := by decide

theorem chunkSizeFromLine_zero : chunkSizeFromLine [48] = some 0 := by decide

theorem chunkSizeFromLine_bad : chunkSizeFromLine [122] = none := by decide

theorem chunkSizeFromLine_empty : chunkSizeFromLine [] = none := by decide

/-- Chunked-body prefix scan result: not enough bytes, malformed framing, or
    the absolute end offset of the chunked body. -/
inductive ChunkScan where
  | incomplete : ChunkScan
  | bad : ChunkScan
  | complete (endPos : Nat) : ChunkScan
deriving DecidableEq, Repr

/-- Byte access with an explicit default, used only after bounds checks. -/
def byteAt (buf : CBytes) (i : Nat) : Nat := buf.getD i 0

theorem byteAt_append_left (buf extra : CBytes) (i : Nat) (h : i < buf.length) :
    byteAt (buf ++ extra) i = byteAt buf i := by
  unfold byteAt
  rw [List.getD_eq_getElem?_getD, List.getD_eq_getElem?_getD]
  rw [List.getElem?_append_left h]

/-- The bytes from `start` up to `stop` (the chunk-size line). -/
def lineBetween (buf : CBytes) (start stop : Nat) : CBytes :=
  (buf.drop start).take (stop - start)

theorem lineBetween_append (buf extra : CBytes) (start stop : Nat)
    (hstart : start ≤ buf.length)
    (hstop : stop - start ≤ (buf.drop start).length) :
    lineBetween (buf ++ extra) start stop = lineBetween buf start stop := by
  unfold lineBetween
  rw [List.drop_append_of_le_length hstart]
  rw [List.take_append_of_le_length hstop]

/-- Trailer scan after the terminating zero chunk: each line is skipped until
    an empty line, whose CRLF ends the chunked body. -/
def scanTrailers (buf : CBytes) (pos fuel : Nat) : ChunkScan :=
  match fuel with
  | 0 => .incomplete
  | fuel + 1 =>
      match findCRLFRec (buf.drop pos) pos with
      | none => .incomplete
      | some cr =>
          if cr = pos then .complete (pos + 2)
          else scanTrailers buf (cr + 2) fuel

theorem scanTrailers_complete_bounds (buf : CBytes) (pos fuel e : Nat)
    (h : scanTrailers buf pos fuel = .complete e) : e ≤ buf.length := by
  induction fuel generalizing pos with
  | zero => simp [scanTrailers] at h
  | succ fuel ih =>
      simp only [scanTrailers] at h
      split at h
      · cases h
      · rename_i cr hcr
        split at h
        · rename_i heq
          simp only [ChunkScan.complete.injEq] at h
          subst h
          have hle := findCRLFRec_some_end_le buf pos cr hcr
          omega
        · rename_i hne
          exact ih (cr + 2) h

/-- The trailer scanner never produces a malformed result. -/
theorem scanTrailers_never_bad (buf : CBytes) (pos fuel : Nat) :
    scanTrailers buf pos fuel ≠ .bad := by
  induction fuel generalizing pos with
  | zero => simp [scanTrailers]
  | succ fuel ih =>
      simp only [scanTrailers]
      split
      · simp
      · rename_i cr hcr
        split
        · simp
        · exact ih (cr + 2)

/-- A complete trailer scan is stable under appended pipelined bytes. -/
theorem scanTrailers_complete_stable (buf extra : CBytes) (pos fuel e : Nat)
    (h : scanTrailers buf pos fuel = .complete e) :
    scanTrailers (buf ++ extra) pos fuel = .complete e := by
  induction fuel generalizing pos with
  | zero => simp [scanTrailers] at h
  | succ fuel ih =>
      simp only [scanTrailers] at h ⊢
      split at h
      · cases h
      · rename_i cr hcr
        have hpos : pos ≤ buf.length := findCRLFRec_some_start_le buf pos cr hcr
        have hfind : findCRLFRec ((buf ++ extra).drop pos) pos = some cr := by
          rw [List.drop_append_of_le_length hpos]
          exact findCRLFRec_append_some (buf.drop pos) extra pos cr hcr
        simp [hfind]
        split at h
        · rename_i heq
          rw [if_pos heq]
          exact h
        · rename_i hne
          rw [if_neg hne]
          exact ih (cr + 2) h

/-- Chunked-body prefix scanner: find a size line, parse the size, skip the
    chunk data and trailing CRLF, and repeat; a zero size switches to trailer
    scanning.  `fuel` bounds the number of lines examined. -/
def scanChunks (buf : CBytes) (pos fuel : Nat) : ChunkScan :=
  match fuel with
  | 0 => .incomplete
  | fuel + 1 =>
      match findCRLFRec (buf.drop pos) pos with
      | none => .incomplete
      | some cr =>
          match chunkSizeFromLine (lineBetween buf pos cr) with
          | none => .bad
          | some size =>
              if size = 0 then scanTrailers buf (cr + 2) fuel
              else
                if cr + 2 + size + 2 > buf.length then .incomplete
                else if byteAt buf (cr + 2 + size) = 13 ∧
                        byteAt buf (cr + 2 + size + 1) = 10 then
                  scanChunks buf (cr + 2 + size + 2) fuel
                else .bad

/-- A complete chunked scan is stable under appended pipelined bytes: the
    body end offset is determined by the prefix alone. -/
theorem scanChunks_complete_stable (buf extra : CBytes) (pos fuel e : Nat)
    (h : scanChunks buf pos fuel = .complete e) :
    scanChunks (buf ++ extra) pos fuel = .complete e := by
  induction fuel generalizing pos with
  | zero => simp [scanChunks] at h
  | succ fuel ih =>
      simp only [scanChunks] at h ⊢
      split at h
      · cases h
      · rename_i cr hcr
        have hpos : pos ≤ buf.length := findCRLFRec_some_start_le buf pos cr hcr
        have hfind : findCRLFRec ((buf ++ extra).drop pos) pos = some cr := by
          rw [List.drop_append_of_le_length hpos]
          exact findCRLFRec_append_some (buf.drop pos) extra pos cr hcr
        have hstop : cr - pos ≤ (buf.drop pos).length := by
          have hb := findCRLFRec_some_bounds (buf.drop pos) pos cr hcr
          omega
        have hline : lineBetween (buf ++ extra) pos cr = lineBetween buf pos cr :=
          lineBetween_append buf extra pos cr hpos hstop
        simp [hfind, hline]
        split at h
        · cases h
        · rename_i size hsize
          split at h
          · rename_i hzero
            rw [if_pos hzero]
            exact scanTrailers_complete_stable buf extra (cr + 2) fuel e h
          · rename_i hnzero
            rw [if_neg hnzero]
            split at h
            · cases h
            · rename_i hbound
              rw [if_neg (by omega : ¬ List.length buf + List.length extra <
                cr + 2 + size + 2)]
              have hi0 : cr + 2 + size < buf.length := by omega
              have hi1 : cr + 2 + size + 1 < buf.length := by omega
              have hb0 : byteAt (buf ++ extra) (cr + 2 + size) =
                  byteAt buf (cr + 2 + size) :=
                byteAt_append_left buf extra _ hi0
              have hb1 : byteAt (buf ++ extra) (cr + 2 + size + 1) =
                  byteAt buf (cr + 2 + size + 1) :=
                byteAt_append_left buf extra _ hi1
              rw [hb0, hb1]
              split at h
              · rename_i hbytes
                rw [if_pos hbytes]
                exact ih (cr + 2 + size + 2) h
              · cases h

/-- A malformed chunked framing decision is stable under appended bytes: the
    bad prefix cannot be repaired by more data. -/
theorem scanChunks_bad_stable (buf extra : CBytes) (pos fuel : Nat)
    (h : scanChunks buf pos fuel = .bad) :
    scanChunks (buf ++ extra) pos fuel = .bad := by
  induction fuel generalizing pos with
  | zero => simp [scanChunks] at h
  | succ fuel ih =>
      simp only [scanChunks] at h ⊢
      split at h
      · cases h
      · rename_i cr hcr
        have hpos : pos ≤ buf.length := findCRLFRec_some_start_le buf pos cr hcr
        have hfind : findCRLFRec ((buf ++ extra).drop pos) pos = some cr := by
          rw [List.drop_append_of_le_length hpos]
          exact findCRLFRec_append_some (buf.drop pos) extra pos cr hcr
        have hstop : cr - pos ≤ (buf.drop pos).length := by
          have hb := findCRLFRec_some_bounds (buf.drop pos) pos cr hcr
          omega
        have hline : lineBetween (buf ++ extra) pos cr = lineBetween buf pos cr :=
          lineBetween_append buf extra pos cr hpos hstop
        simp [hfind, hline]
        split at h
        · rename_i hnone
          exact h
        · rename_i size hsize
          split at h
          · rename_i hzero
            exact absurd h (scanTrailers_never_bad buf (cr + 2) fuel)
          · rename_i hnzero
            rw [if_neg hnzero]
            split at h
            · cases h
            · rename_i hbound
              rw [if_neg (by omega : ¬ List.length buf + List.length extra <
                cr + 2 + size + 2)]
              have hi0 : cr + 2 + size < buf.length := by omega
              have hi1 : cr + 2 + size + 1 < buf.length := by omega
              have hb0 : byteAt (buf ++ extra) (cr + 2 + size) =
                  byteAt buf (cr + 2 + size) :=
                byteAt_append_left buf extra _ hi0
              have hb1 : byteAt (buf ++ extra) (cr + 2 + size + 1) =
                  byteAt buf (cr + 2 + size + 1) :=
                byteAt_append_left buf extra _ hi1
              rw [hb0, hb1]
              split at h
              · rename_i hbytes
                rw [if_pos hbytes]
                exact ih (cr + 2 + size + 2) h
              · rename_i hbad
                rw [if_neg hbad]

/-- A complete chunked body ends within the scanned buffer. -/
theorem scanChunks_complete_bounds (buf : CBytes) (pos fuel e : Nat)
    (h : scanChunks buf pos fuel = .complete e) : e ≤ buf.length := by
  induction fuel generalizing pos with
  | zero => simp [scanChunks] at h
  | succ fuel ih =>
      simp only [scanChunks] at h
      split at h
      · cases h
      · rename_i cr hcr
        split at h
        · cases h
        · rename_i size hsize
          split at h
          · rename_i hzero
            exact scanTrailers_complete_bounds buf (cr + 2) fuel e h
          · rename_i hnzero
            split at h
            · cases h
            · rename_i hbound
              split at h
              · rename_i hbytes
                exact ih (cr + 2 + size + 2) h
              · cases h

/-- A malformed chunked scan starts inside the buffer. -/
theorem scanChunks_bad_bounds (buf : CBytes) (pos fuel : Nat)
    (h : scanChunks buf pos fuel = .bad) : pos ≤ buf.length := by
  induction fuel generalizing pos with
  | zero => simp [scanChunks] at h
  | succ fuel ih =>
      simp only [scanChunks] at h
      split at h
      · cases h
      · rename_i cr hcr
        exact findCRLFRec_some_start_le buf pos cr hcr

/-- `5\r\nhello\r\n0\r\n\r\n`. -/
def helloChunked : CBytes :=
  [53, 13, 10, 104, 101, 108, 108, 111, 13, 10, 48, 13, 10, 13, 10]

/-- `2;foo=bar\r\nAB\r\n0\r\n\r\n`. -/
def extChunked : CBytes :=
  [50, 59, 102, 111, 111, 61, 98, 97, 114, 13, 10, 65, 66, 13, 10,
   48, 13, 10, 13, 10]

/-- `0\r\nX: y\r\n\r\n`. -/
def trailerChunked : CBytes :=
  [48, 13, 10, 88, 58, 32, 121, 13, 10, 13, 10]

/-- A pipelined next message following a chunked body. -/
def chunkPipelinedNext : CBytes := [71, 69, 84, 32, 47]

theorem helloChunked_length : helloChunked.length = 15 := by decide

theorem extChunked_length : extChunked.length = 20 := by decide

theorem trailerChunked_length : trailerChunked.length = 11 := by decide

theorem scanChunks_hello_complete :
    scanChunks helloChunked 0 4 = .complete 15 := by decide

theorem scanChunks_hello_prefix_incomplete :
    scanChunks (helloChunked.take 14) 0 4 = .incomplete := by decide

theorem scanChunks_hello_ext_stable :
    scanChunks (helloChunked ++ chunkPipelinedNext) 0 4 = .complete 15 := by decide

theorem scanChunks_extension_complete :
    scanChunks extChunked 0 4 = .complete 20 := by decide

theorem scanChunks_trailer_complete :
    scanChunks trailerChunked 0 4 = .complete 11 := by decide

theorem scanChunks_bad_size_line :
    scanChunks [122, 13, 10] 0 4 = .bad := by decide

theorem scanChunks_bad_chunk_crlf :
    scanChunks [49, 13, 10, 65, 66, 13, 10, 48, 13, 10, 13, 10] 0 4 = .bad := by
  decide

theorem scanChunks_start_offset_complete :
    scanChunks ([104, 116, 116, 112] ++ helloChunked) 4 4 = .complete 19 := by decide

/-- Consuming a complete chunked body from `buf ++ extra` leaves the bytes of
    `buf` after the body followed by the pipelined `extra`. -/
theorem scanChunks_pipelined_remainder (buf extra : CBytes) (pos fuel e : Nat)
    (h : scanChunks buf pos fuel = .complete e) :
    (Http1Persistent.consumeMessage ⟨buf ++ extra⟩ e).buf = buf.drop e ++ extra := by
  unfold Http1Persistent.consumeMessage Http1Persistent.remainderAfter
  have he : e ≤ buf.length := scanChunks_complete_bounds buf pos fuel e h
  have hle : e ≤ (buf ++ extra).length := by simp; omega
  rw [if_pos hle]
  exact List.drop_append_of_le_length he

/-- If the chunked body ends exactly at the buffered end, the pipelined next
    message becomes the reader's complete remainder. -/
theorem scanChunks_pipelined_exact (buf extra : CBytes) (pos fuel : Nat)
    (h : scanChunks buf pos fuel = .complete buf.length) :
    (Http1Persistent.consumeMessage ⟨buf ++ extra⟩ buf.length).buf = extra := by
  rw [scanChunks_pipelined_remainder buf extra pos fuel buf.length h]
  simp

/-- Combined boundary law for pipelining: appending bytes does not move the
    chunked body end, and consuming that end leaves the remaining buffered
    bytes in order. -/
theorem scanChunks_pipelined_boundary (buf extra : CBytes) (pos fuel e : Nat)
    (h : scanChunks buf pos fuel = .complete e) :
    scanChunks (buf ++ extra) pos fuel = .complete e ∧
      (Http1Persistent.consumeMessage ⟨buf ++ extra⟩ e).buf = buf.drop e ++ extra :=
  ⟨scanChunks_complete_stable buf extra pos fuel e h,
   scanChunks_pipelined_remainder buf extra pos fuel e h⟩

theorem scanChunks_hello_pipelined_remainder :
    (Http1Persistent.consumeMessage ⟨helloChunked ++ chunkPipelinedNext⟩ 15).buf =
      chunkPipelinedNext := by
  have h : scanChunks helloChunked 0 4 = .complete helloChunked.length := by
    rw [helloChunked_length]
    exact scanChunks_hello_complete
  have := scanChunks_pipelined_exact helloChunked chunkPipelinedNext 0 4 h
  simpa [helloChunked_length] using this

end Http1Chunked

-- ===========================================================================
-- 22. Multiplex lifecycle: active-stream counts, drain and shutdown routing
-- ===========================================================================

namespace Http2MuxLifecycle

/-- Number of streams still active in the table. -/
def countActive : List MuxStream → Nat
  | [] => 0
  | s :: rest => (if s.active = true then 1 else 0) + countActive rest

/-- Every lookup result carries the id that was searched for. -/
theorem findStream_some_id (id : Nat) (ss : List MuxStream) (s : MuxStream)
    (h : findStream id ss = some s) : s.streamId = id := by
  induction ss with
  | nil => simp [findStream] at h
  | cons x rest ih =>
      simp only [findStream] at h
      by_cases hc : x.streamId = id
      · rw [if_pos hc] at h
        simp only [Option.some.injEq] at h
        subst h
        exact hc
      · rw [if_neg hc] at h
        exact ih h

theorem countActive_le_length (ss : List MuxStream) :
    countActive ss ≤ ss.length := by
  induction ss with
  | nil => simp [countActive]
  | cons s rest ih =>
      simp only [countActive, List.length_cons]
      split <;> omega

/-- A map that never turns an inactive stream active cannot increase the
    active-stream count. -/
theorem countActive_map_le (f : MuxStream → MuxStream) (ss : List MuxStream)
    (hf : ∀ s, (f s).active = true → s.active = true) :
    countActive (ss.map f) ≤ countActive ss := by
  induction ss with
  | nil => simp [countActive]
  | cons s rest ih =>
      simp only [List.map, countActive]
      have hs := hf s
      by_cases ha : s.active = true
      · by_cases hfa : (f s).active = true
        · simp [ha, hfa]
          omega
        · simp [ha, hfa]
          omega
      · have hfa : (f s).active ≠ true := by
          intro h
          exact ha (hf s h)
        simp [ha, hfa]
        omega

/-- A map that makes every stream inactive zeroes the active-stream count. -/
theorem countActive_map_inactive (f : MuxStream → MuxStream) (ss : List MuxStream)
    (hf : ∀ s, (f s).active = false) : countActive (ss.map f) = 0 := by
  induction ss with
  | nil => rfl
  | cons s rest ih =>
      simp only [List.map, countActive]
      rw [hf s]
      simp [ih]

/-- Updating one stream with an id-preserving, non-activating function cannot
    increase the active-stream count. -/
theorem countActive_updateMuxStream_le (id : Nat) (f : MuxStream → MuxStream)
    (ss : List MuxStream)
    (hfid : ∀ s, (f s).streamId = s.streamId)
    (hact : ∀ s, (f s).active = true → s.active = true) :
    countActive (updateMuxStream id f ss) ≤ countActive ss := by
  induction ss with
  | nil => simp [updateMuxStream, countActive]
  | cons s rest ih =>
      simp only [updateMuxStream, countActive]
      by_cases hc : s.streamId = id
      · rw [if_pos hc]
        simp only [countActive]
        by_cases ha : s.active = true
        · by_cases hfa : (f s).active = true
          · simp [ha, hfa]
          · simp [ha, hfa]
        · have hfa : (f s).active ≠ true := by
            intro h
            exact ha (hact s h)
          simp [ha, hfa]
      · rw [if_neg hc]
        simp only [countActive]
        omega

/-- Frame application can never turn an inactive stream active. -/
theorem applyFrame_active_imp (kind payload : Nat) (s : MuxStream)
    (h : (applyFrame kind payload s).active = true) : s.active = true := by
  by_cases ha : s.active = false
  · unfold applyFrame at h
    simp [ha] at h
  · have htrue : s.active = true := by
      cases hs : s.active <;> simp_all
    exact htrue

theorem countActive_routeFrame_control (kind payload : Nat)
    (ss : List MuxStream) :
    countActive (routeFrame 0 kind payload ss) = countActive ss := by
  rw [routeFrame_control]

/-- Routing one stream frame cannot increase the number of active streams. -/
theorem countActive_routeFrame_le (sid kind payload : Nat)
    (ss : List MuxStream) :
    countActive (routeFrame sid kind payload ss) ≤ countActive ss := by
  unfold routeFrame
  by_cases h0 : sid = 0
  · rw [if_pos h0]
    omega
  · rw [if_neg h0]
    exact countActive_updateMuxStream_le sid (applyFrame kind payload) ss
      (applyFrame_preserves_id kind payload)
      (fun s => applyFrame_active_imp kind payload s)

theorem countActive_closeAllStreams (code : Nat) (ss : List MuxStream) :
    countActive (closeAllStreams code ss) = 0 := by
  unfold closeAllStreams
  apply countActive_map_inactive
  intro s
  unfold closeOneStream
  rfl

theorem countActive_failStreamsAbove_le (last code : Nat)
    (ss : List MuxStream) :
    countActive (failStreamsAbove last code ss) ≤ countActive ss := by
  unfold failStreamsAbove
  apply countActive_map_le
  intro s h
  unfold failAboveOne at h
  by_cases hgt : last < s.streamId
  · simp [hgt] at h
  · simp [hgt] at h
    exact h

/-- A second RST_STREAM on the same stream is a no-op after the first. -/
theorem applyFrame_reset_reset (code1 code2 : Nat) (s : MuxStream) :
    applyFrame 2 code2 (applyFrame 2 code1 s) = applyFrame 2 code1 s :=
  applyFrame_inactive_noop 2 code2 (applyFrame 2 code1 s)
    (applyFrame_reset_inactive code1 s)

theorem routeFrame_reset_twice (sid code1 code2 : Nat) (ss : List MuxStream)
    (h0 : sid ≠ 0) :
    routeFrame sid 2 code2 (routeFrame sid 2 code1 ss) =
      routeFrame sid 2 code1 ss := by
  unfold routeFrame
  rw [if_neg h0, if_neg h0]
  exact updateMuxStream_idem sid (applyFrame 2 code2) (applyFrame 2 code1) ss
    (applyFrame_preserves_id 2 code1)
    (fun s => applyFrame_reset_reset code1 code2 s)

/-- Updating with a function that is the identity on every table entry leaves
    the table unchanged. -/
theorem updateMuxStream_noop_mem (id : Nat) (f : MuxStream → MuxStream)
    (ss : List MuxStream) (h : ∀ s, s ∈ ss → f s = s) :
    updateMuxStream id f ss = ss := by
  induction ss with
  | nil => rfl
  | cons s rest ih =>
      simp only [updateMuxStream]
      have hrest : ∀ x, x ∈ rest → f x = x := by
        intro x hx
        exact h x (by simp [hx])
      by_cases hc : s.streamId = id
      · rw [if_pos hc]
        rw [h s (by simp)]
      · rw [if_neg hc]
        rw [ih hrest]

/-- When every stream is inactive, a routed stream frame is ignored. -/
theorem routeFrame_all_inactive (sid kind payload : Nat) (ss : List MuxStream)
    (h : ∀ s, s ∈ ss → s.active = false) :
    routeFrame sid kind payload ss = ss := by
  unfold routeFrame
  by_cases h0 : sid = 0
  · rw [if_pos h0]
  · rw [if_neg h0]
    apply updateMuxStream_noop_mem
    intro s hs
    exact applyFrame_inactive_noop kind payload s (h s hs)

/-- After closing all streams, subsequent stream frames do not mutate the
    table: shutdown freezes stream routing. -/
theorem routeFrame_after_closeAllStreams (sid kind payload code : Nat)
    (ss : List MuxStream) :
    routeFrame sid kind payload (closeAllStreams code ss) =
      closeAllStreams code ss := by
  apply routeFrame_all_inactive
  intro s hs
  exact (closeAllStreams_all_closed code ss s hs).1

/-- Updating a table that has no matching stream id is the identity. -/
theorem updateMuxStream_no_find (id : Nat) (f : MuxStream → MuxStream)
    (ss : List MuxStream) (h : findStream id ss = none) :
    updateMuxStream id f ss = ss := by
  induction ss with
  | nil => rfl
  | cons s rest ih =>
      simp only [updateMuxStream]
      by_cases hc : s.streamId = id
      · have hsome : findStream id (s :: rest) = some s := by
          simp [findStream, hc]
        rw [hsome] at h
        cases h
      · have htail : findStream id (s :: rest) = findStream id rest := by
          simp [findStream, hc]
        rw [htail] at h
        rw [if_neg hc, ih h]

/-- A frame addressed to an unknown stream is ignored. -/
theorem routeFrame_unknown_stream (sid kind payload : Nat)
    (ss : List MuxStream) (h0 : sid ≠ 0)
    (h : findStream sid ss = none) :
    routeFrame sid kind payload ss = ss := by
  unfold routeFrame
  rw [if_neg h0]
  exact updateMuxStream_no_find sid (applyFrame kind payload) ss h

/-- Updating with a function that is the identity on the stream found by the
    id leaves the table unchanged. -/
theorem updateMuxStream_noop_of_find (id : Nat) (f : MuxStream → MuxStream)
    (ss : List MuxStream)
    (h : ∀ s, findStream id ss = some s → f s = s) :
    updateMuxStream id f ss = ss := by
  induction ss with
  | nil => rfl
  | cons s rest ih =>
      simp only [updateMuxStream]
      by_cases hc : s.streamId = id
      · rw [if_pos hc]
        have hsome : findStream id (s :: rest) = some s := by
          simp [findStream, hc]
        rw [h s hsome]
      · rw [if_neg hc]
        have hrest : ∀ x, findStream id rest = some x → f x = x := by
          intro x hx
          apply h x
          simp [findStream, hc, hx]
        rw [ih hrest]

/-- A frame for a stream that is already inactive is ignored. -/
theorem routeFrame_inactive_target_eq (sid kind payload : Nat)
    (ss : List MuxStream) (h0 : sid ≠ 0) (s : MuxStream)
    (hfind : findStream sid ss = some s) (hinact : s.active = false) :
    routeFrame sid kind payload ss = ss := by
  unfold routeFrame
  rw [if_neg h0]
  apply updateMuxStream_noop_of_find
  intro s' hfind'
  have hs' : s' = s := by
    rw [hfind] at hfind'
    exact (Option.some.inj hfind').symm
  rw [hs']
  exact applyFrame_inactive_noop kind payload s hinact

/-- After RST_STREAM, the target id is no longer active. -/
theorem routeFrame_reset_target_inactive (sid code : Nat) (ss : List MuxStream)
    (h0 : sid ≠ 0) (s : MuxStream)
    (hfind : findStream sid (routeFrame sid 2 code ss) = some s) :
    s.active = false := by
  have htarget := routeFrame_find_target sid 2 code ss h0
  rw [htarget] at hfind
  cases horig : findStream sid ss with
  | none =>
      rw [horig] at hfind
      simp at hfind
  | some s0 =>
      rw [horig] at hfind
      simp only [Option.map_some] at hfind
      have hs : applyFrame 2 code s0 = s := Option.some.inj hfind
      rw [← hs]
      exact applyFrame_reset_inactive code s0

/-- Looking up a stream after mapping a table is the same as mapping the
    original lookup. -/
theorem findStream_map (f : MuxStream → MuxStream) (ss : List MuxStream)
    (id : Nat) (hfid : ∀ s, (f s).streamId = s.streamId) :
    findStream id (ss.map f) = (findStream id ss).map f := by
  induction ss with
  | nil => rfl
  | cons s rest ih =>
      simp only [List.map, findStream]
      by_cases hc : s.streamId = id
      · have hfc : (f s).streamId = id := by
          rw [hfid s, hc]
        rw [if_pos hfc, if_pos hc]
        simp
      · have hfc : (f s).streamId ≠ id := by
          rw [hfid s]
          exact hc
        rw [if_neg hfc, if_neg hc]
        exact ih

theorem findStream_failStreamsAbove (last code : Nat) (ss : List MuxStream)
    (id : Nat) :
    findStream id (failStreamsAbove last code ss) =
      (findStream id ss).map (failAboveOne last code) := by
  unfold failStreamsAbove
  exact findStream_map (failAboveOne last code) ss id
    (failAboveOne_preserves_id last code)

/-- For a stream id at or below GOAWAY last-stream-id, drain failure leaves
    the lookup unchanged. -/
theorem findStream_failStreamsAbove_of_le (last code : Nat)
    (ss : List MuxStream) (id : Nat) (h : id ≤ last) :
    findStream id (failStreamsAbove last code ss) = findStream id ss := by
  rw [findStream_failStreamsAbove]
  cases hfind : findStream id ss with
  | none => simp
  | some s =>
      have hs : s.streamId = id := findStream_some_id id ss s hfind
      simp only [Option.map_some]
      rw [failAboveOne_accepted last code s (by omega)]

/-- Session state during drain: the stream table, a draining flag, the last
    GOAWAY stream id and a shutdown flag. -/
structure MuxDrainSession where
  streams : List MuxStream
  draining : Bool
  goAwayLast : Option Nat
  closed : Bool
deriving DecidableEq

/-- Begin graceful drain: streams above the advertised last id are failed,
    lower streams continue. -/
def beginDrain (last code : Nat) (st : MuxDrainSession) : MuxDrainSession :=
  { st with
    streams := failStreamsAbove last code st.streams
    draining := true
    goAwayLast := some last }

/-- Hard shutdown: close every stream and mark the session closed. -/
def shutDownSession (code : Nat) (st : MuxDrainSession) : MuxDrainSession :=
  { streams := closeAllStreams code st.streams
    draining := true
    goAwayLast := st.goAwayLast
    closed := true }

/-- New-stream admission gate: refused while draining or closed, and for
    stream id zero. -/
def admitNew (st : MuxDrainSession) (sid : Nat) : Bool :=
  (!st.draining) && (!st.closed) && decide (sid ≠ 0)

theorem beginDrain_fields (last code : Nat) (st : MuxDrainSession) :
    (beginDrain last code st).draining = true ∧
    (beginDrain last code st).goAwayLast = some last ∧
    (beginDrain last code st).closed = st.closed := by
  unfold beginDrain
  simp

theorem beginDrain_find_of_le (last code : Nat) (st : MuxDrainSession)
    (id : Nat) (h : id ≤ last) :
    findStream id (beginDrain last code st).streams =
      findStream id st.streams := by
  unfold beginDrain
  dsimp only
  exact findStream_failStreamsAbove_of_le last code st.streams id h

theorem beginDrain_find_above_props (last code : Nat) (st : MuxDrainSession)
    (id : Nat) (h : last < id) (s : MuxStream)
    (hfind : findStream id (beginDrain last code st).streams = some s) :
    s.active = false ∧ s.done = true ∧ s.errorCode = some code := by
  unfold beginDrain at hfind
  dsimp only at hfind
  rw [findStream_failStreamsAbove] at hfind
  cases horig : findStream id st.streams with
  | none =>
      rw [horig] at hfind
      simp at hfind
  | some s0 =>
      rw [horig] at hfind
      simp only [Option.map_some] at hfind
      have hs : failAboveOne last code s0 = s := Option.some.inj hfind
      rw [← hs]
      have hs0 : s0.streamId = id := findStream_some_id id st.streams s0 horig
      exact failAboveOne_above last code s0 (by omega)

theorem beginDrain_idempotent (last code : Nat) (st : MuxDrainSession) :
    beginDrain last code (beginDrain last code st) = beginDrain last code st := by
  unfold beginDrain
  simp only
  rw [failStreamsAbove_idempotent]

theorem beginDrain_activeCount_le (last code : Nat) (st : MuxDrainSession) :
    countActive (beginDrain last code st).streams ≤ countActive st.streams := by
  unfold beginDrain
  dsimp only
  exact countActive_failStreamsAbove_le last code st.streams

theorem shutDownSession_fields (code : Nat) (st : MuxDrainSession) :
    (shutDownSession code st).streams = closeAllStreams code st.streams ∧
    (shutDownSession code st).draining = true ∧
    (shutDownSession code st).closed = true := by
  unfold shutDownSession
  simp

theorem shutDownSession_activeCount_zero (code : Nat) (st : MuxDrainSession) :
    countActive (shutDownSession code st).streams = 0 := by
  unfold shutDownSession
  dsimp only
  exact countActive_closeAllStreams code st.streams

theorem shutDownSession_idempotent (code : Nat) (st : MuxDrainSession) :
    shutDownSession code (shutDownSession code st) = shutDownSession code st := by
  unfold shutDownSession
  simp only
  rw [closeAllStreams_idempotent]

theorem shutDownSession_all_closed (code : Nat) (st : MuxDrainSession)
    (x : MuxStream) (hx : x ∈ (shutDownSession code st).streams) :
    x.active = false ∧ x.done = true ∧ x.errorCode ≠ none := by
  unfold shutDownSession at hx
  dsimp only at hx
  exact closeAllStreams_all_closed code st.streams x hx

/-- After shutdown, routing any stream frame leaves the stream table frozen. -/
theorem routeFrame_after_shutDown (sid kind payload code : Nat)
    (st : MuxDrainSession) :
    routeFrame sid kind payload (shutDownSession code st).streams =
      (shutDownSession code st).streams := by
  unfold shutDownSession
  dsimp only
  exact routeFrame_after_closeAllStreams sid kind payload code st.streams

theorem admitNew_true_iff (st : MuxDrainSession) (sid : Nat) :
    admitNew st sid = true ↔
      st.draining = false ∧ st.closed = false ∧ sid ≠ 0 := by
  unfold admitNew
  by_cases hd : st.draining = true
  · simp [hd]
  · have hdf : st.draining = false := by
      cases hb : st.draining with
      | false => rfl
      | true => exact absurd hb hd
    by_cases hc : st.closed = true
    · simp [hd, hc]
    · have hcf : st.closed = false := by
        cases hb : st.closed with
        | false => rfl
        | true => exact absurd hb hc
      by_cases hs : sid = 0
      · simp [hd, hc, hs]
      · simp [hd, hc, hs, hdf, hcf]

theorem admitNew_draining (st : MuxDrainSession) (sid : Nat)
    (h : st.draining = true) : admitNew st sid = false := by
  unfold admitNew
  simp [h]

theorem admitNew_closed (st : MuxDrainSession) (sid : Nat)
    (h : st.closed = true) : admitNew st sid = false := by
  unfold admitNew
  simp [h]

theorem admitNew_zero (st : MuxDrainSession) : admitNew st 0 = false := by
  unfold admitNew
  simp

theorem admitNew_beginDrain_false (last code : Nat) (st : MuxDrainSession)
    (sid : Nat) : admitNew (beginDrain last code st) sid = false := by
  unfold admitNew beginDrain
  simp

theorem admitNew_shutDown_false (code : Nat) (st : MuxDrainSession)
    (sid : Nat) : admitNew (shutDownSession code st) sid = false := by
  unfold admitNew shutDownSession
  simp

/-- A representative stream with all counters zero except id/active. -/
def mkStream (id : Nat) (active : Bool) : MuxStream :=
  { streamId := id
    active := active
    done := false
    sawByte := false
    sendWindow := 0
    initialWindowUsed := 0
    respBodyLen := 0
    respEnded := false
    errorCode := none }

def threeStreams : List MuxStream :=
  [mkStream 1 true, mkStream 3 true, mkStream 5 false]

def sampleDrainSession : MuxDrainSession :=
  { streams := threeStreams, draining := false, goAwayLast := none, closed := false }

theorem countActive_threeStreams : countActive threeStreams = 2 := by decide

theorem countActive_routeFrame_control_sample :
    countActive (routeFrame 0 0 5 threeStreams) = 2 := by decide

theorem countActive_routeFrame_data_sample :
    countActive (routeFrame 1 0 5 threeStreams) = 2 := by decide

theorem countActive_routeFrame_reset_sample :
    countActive (routeFrame 1 2 7 threeStreams) = 1 := by decide

theorem routeFrame_unknown_sample :
    routeFrame 99 0 5 threeStreams = threeStreams := by decide

theorem beginDrain_sample_accepted_active :
    (findStream 1 (beginDrain 3 8 sampleDrainSession).streams).map
      (fun s => s.active) = some true := by decide

theorem beginDrain_sample_above_inactive :
    (findStream 5 (beginDrain 3 8 sampleDrainSession).streams).map
      (fun s => s.active) = some false := by decide

theorem beginDrain_sample_above_error :
    (findStream 5 (beginDrain 3 8 sampleDrainSession).streams).map
      (fun s => s.errorCode) = some (some 8) := by decide

theorem shutDown_sample_count_zero :
    countActive (shutDownSession 8 sampleDrainSession).streams = 0 := by decide

theorem shutDown_sample_frozen :
    routeFrame 1 0 3 (shutDownSession 8 sampleDrainSession).streams =
      (shutDownSession 8 sampleDrainSession).streams := by decide

theorem shutDown_sample_admit_false :
    admitNew (shutDownSession 8 sampleDrainSession) 7 = false := by decide

end Http2MuxLifecycle

-- ===========================================================================
-- 23. HTTP/2 flag semantics, PING acknowledgement, and HEADERS fragment
--     reassembly
-- ===========================================================================

namespace Http2WireExtra

open HttpWire

abbrev XBytes := List Nat

/-- Bit `bit` of an octet-valued flags field. -/
def hasFlag (flags bit : Nat) : Bool :=
  decide ((flags / 2 ^ bit) % 2 = 1)

theorem hasFlag_zero (flags : Nat) :
    hasFlag flags 0 = decide (flags % 2 = 1) := by
  unfold hasFlag
  simp

theorem hasFlag_false_zero : hasFlag 0 0 = false := by decide

theorem hasFlag_endStream : hasFlag 1 0 = true := by decide

theorem hasFlag_endHeaders : hasFlag 4 2 = true := by decide

theorem hasFlag_endHeaders_with_endStream : hasFlag 5 2 = true := by decide

theorem hasFlag_absent : hasFlag 4 1 = false := by decide

theorem hasFlag_high_bit : hasFlag 255 7 = true := by decide

/-- Set the PING/SETTINGS ACK flag (bit zero). -/
def setAck (flags : Nat) : Nat :=
  if hasFlag flags 0 then flags else flags + 1

/-- Setting ACK always yields an ACK-flagged byte. -/
theorem setAck_ack (flags : Nat) : hasFlag (setAck flags) 0 = true := by
  unfold setAck
  by_cases h : hasFlag flags 0 = true
  · simp [h]
  · rcases Nat.mod_two_eq_zero_or_one flags with h0 | h1
    · have hone : (flags + 1) % 2 = 1 := by omega
      unfold hasFlag
      simp [h0, hone]
    · exact absurd (by unfold hasFlag; simp [h1]) h

/-- The PING payload is eight opaque octets, preserved verbatim. -/
def parsePingPayload (payload : XBytes) : Option XBytes :=
  if payload.length = 8 then some payload else none

theorem parsePingPayload_some (payload q : XBytes)
    (h : parsePingPayload payload = some q) :
    payload.length = 8 ∧ q = payload := by
  unfold parsePingPayload at h
  split at h
  · simp only [Option.some.injEq] at h
    exact ⟨by assumption, h.symm⟩
  · cases h

theorem parsePingPayload_eight (payload : XBytes) (h : payload.length = 8) :
    parsePingPayload payload = some payload := by
  unfold parsePingPayload
  simp [h]

theorem parsePingPayload_short (payload : XBytes) (h : payload.length ≠ 8) :
    parsePingPayload payload = none := by
  unfold parsePingPayload
  simp [h]

/-- An ACK response to an unacknowledged eight-octet PING on stream zero. -/
def pingAckFrame (f : H2Frame) : Option H2Frame :=
  if f.frameType = 6 ∧ f.streamId = 0 ∧ f.payload.length = 8 ∧
      hasFlag f.flags 0 = false then
    some { f with flags := setAck f.flags }
  else none

/-- The generated PING ACK echoes the payload, targets stream zero, and carries
    the ACK flag. -/
theorem pingAckFrame_some_props (f a : H2Frame)
    (h : pingAckFrame f = some a) :
    a.frameType = 6 ∧ a.streamId = 0 ∧ a.payload = f.payload ∧
      a.flags = setAck f.flags ∧ a.payload.length = 8 ∧
      hasFlag a.flags 0 = true := by
  unfold pingAckFrame at h
  split at h
  · rename_i hcond
    simp only [Option.some.injEq] at h
    subst h
    rcases hcond with ⟨ht, hs, hl, ha⟩
    refine ⟨ht, hs, rfl, rfl, hl, ?_⟩
    rw [setAck_ack f.flags]
  · cases h

theorem pingAckFrame_none_of_ack (f : H2Frame)
    (h : hasFlag f.flags 0 = true) : pingAckFrame f = none := by
  unfold pingAckFrame
  have hnot : ¬(f.frameType = 6 ∧ f.streamId = 0 ∧ f.payload.length = 8 ∧
      hasFlag f.flags 0 = false) := by
    intro hc
    rcases hc with ⟨_, _, _, ha⟩
    rw [h] at ha
    cases ha
  simp [hnot]

/-- A PING that already has ACK set is never acknowledged again. -/
theorem pingAckFrame_ack_none (f : H2Frame) :
    pingAckFrame { f with flags := setAck f.flags } = none :=
  pingAckFrame_none_of_ack _ (setAck_ack f.flags)

/-- Slice `payload` by `(start, stop)` bounds. -/
def sliceBounds (payload : XBytes) (sl : Nat × Nat) : XBytes :=
  (payload.drop sl.1).take (sl.2 - sl.1)

/-- DATA/HEADERS body after stripping optional padding and priority fields. -/
def frameBody (flags : Nat) (payload : XBytes) : Option XBytes :=
  (padSlice flags payload).map (sliceBounds payload)

theorem frameBody_unpadded (flags : Nat) (payload : XBytes)
    (hno : hasBit flags 3 = false) (hprio : hasBit flags 5 = false) :
    frameBody flags payload = some payload := by
  unfold frameBody
  rw [padSlice_unpadded flags payload hno hprio]
  simp [sliceBounds]

/-- A padded DATA payload with the pad-length prefix and exactly matching
    padding yields the original body bytes. -/
theorem frameBody_padded_exact (flags : Nat) (p : Nat) (body padding : XBytes)
    (hp : hasBit flags 3 = true) (hlen : padding.length = p)
    (hprio : hasBit flags 5 = false) :
    frameBody flags (p :: (body ++ padding)) = some body := by
  unfold frameBody
  rw [padSlice_padded_exact flags p body padding hp hlen hprio]
  simp [sliceBounds]

/-- Accumulated HEADERS block and whether a fragment sequence is still
    awaiting END_HEADERS. -/
structure HeaderFragState where
  block : XBytes
  collecting : Bool
deriving DecidableEq, Repr

/-- Append one HEADERS/CONTINUATION fragment; END_HEADERS closes the block. -/
def feedFragment (endHeaders : Bool) (frag : XBytes)
    (st : HeaderFragState) : HeaderFragState :=
  { block := st.block ++ frag, collecting := !endHeaders }

theorem feedFragment_block (endHeaders : Bool) (frag : XBytes)
    (st : HeaderFragState) :
    (feedFragment endHeaders frag st).block = st.block ++ frag := rfl

theorem feedFragment_collecting (endHeaders : Bool) (frag : XBytes)
    (st : HeaderFragState) :
    (feedFragment endHeaders frag st).collecting = !endHeaders := rfl

/-- Wire-order fragment sequence: pairs of END_HEADERS flag and fragment. -/
def feedFragments (frags : List (Bool × XBytes))
    (st : HeaderFragState) : HeaderFragState :=
  match frags with
  | [] => st
  | p :: rest => feedFragments rest (feedFragment p.1 p.2 st)

def flattenFrags (frags : List (Bool × XBytes)) : XBytes :=
  (frags.map (fun p => p.2)).flatten

/-- Fragmentation is lossless: the accumulated block is the buffer prefix
    followed by all fragments in wire order. -/
theorem feedFragments_block (frags : List (Bool × XBytes))
    (st : HeaderFragState) :
    (feedFragments frags st).block = st.block ++ flattenFrags frags := by
  induction frags generalizing st with
  | nil => simp [feedFragments, flattenFrags]
  | cons p rest ih =>
      rcases p with ⟨eh, frag⟩
      change (feedFragments rest (feedFragment eh frag st)).block =
        st.block ++ flattenFrags ((eh, frag) :: rest)
      rw [ih (feedFragment eh frag st)]
      simp [feedFragment, flattenFrags, List.append_assoc]

/-- The collecting flag after a fragment sequence is the negation of the last
    fragment's END_HEADERS flag. -/
theorem feedFragments_collecting_snoc (frags : List (Bool × XBytes))
    (eh : Bool) (frag : XBytes) (st : HeaderFragState) :
    (feedFragments (frags ++ [(eh, frag)]) st).collecting = !eh := by
  induction frags generalizing st with
  | nil => simp [feedFragments, feedFragment]
  | cons p rest ih =>
      rcases p with ⟨eh0, frag0⟩
      simp only [List.cons_append, feedFragments]
      exact ih (feedFragment eh0 frag0 st)

/-- Feeding two sequences in order composes. -/
theorem feedFragments_append (frags1 frags2 : List (Bool × XBytes))
    (st : HeaderFragState) :
    feedFragments (frags1 ++ frags2) st =
      feedFragments frags2 (feedFragments frags1 st) := by
  induction frags1 generalizing st with
  | nil => simp [feedFragments]
  | cons p rest ih =>
      rcases p with ⟨eh, frag⟩
      simp only [List.cons_append, feedFragments]
      exact ih (feedFragment eh frag st)

/-- A fresh HEADERS block begins empty and is not collecting. -/
def feedHeaderFrames (frags : List (Bool × XBytes)) : HeaderFragState :=
  feedFragments frags { block := [], collecting := false }

theorem feedHeaderFrames_block (frags : List (Bool × XBytes)) :
    (feedHeaderFrames frags).block = flattenFrags frags := by
  unfold feedHeaderFrames
  rw [feedFragments_block]
  simp

theorem feedHeaderFrames_empty :
    feedHeaderFrames [] = { block := [], collecting := false } := rfl

/-- END_HEADERS on the final fragment completes the block. -/
theorem feedHeaderFrames_complete (frags : List (Bool × XBytes))
    (frag : XBytes) :
    (feedHeaderFrames (frags ++ [(true, frag)])).collecting = false := by
  unfold feedHeaderFrames
  rw [feedFragments_collecting_snoc]
  rfl

/-- A missing END_HEADERS on the final fragment leaves the block collecting. -/
theorem feedHeaderFrames_continue (frags : List (Bool × XBytes))
    (frag : XBytes) :
    (feedHeaderFrames (frags ++ [(false, frag)])).collecting = true := by
  unfold feedHeaderFrames
  rw [feedFragments_collecting_snoc]
  rfl

/-- A HEADERS frame followed by one CONTINUATION reassembles as concatenation
    of the two fragments, with collection complete at the end. -/
theorem feedHeaderFrames_headers_continuation (b1 b2 : XBytes) :
    (feedHeaderFrames [(false, b1), (true, b2)]).block = b1 ++ b2 ∧
      (feedHeaderFrames [(false, b1), (true, b2)]).collecting = false := by
  constructor
  · rw [feedHeaderFrames_block]
    simp [flattenFrags]
  · unfold feedHeaderFrames
    have h := feedFragments_collecting_snoc [(false, b1)] true b2
      { block := [], collecting := false }
    simpa using h

/-- Three-fragment reassembly is still the ordered concatenation. -/
theorem feedHeaderFrames_three (b1 b2 b3 : XBytes) :
    (feedHeaderFrames [(false, b1), (false, b2), (true, b3)]).block =
      b1 ++ (b2 ++ b3) := by
  rw [feedHeaderFrames_block]
  simp [flattenFrags, List.append_assoc]

theorem feedHeaderFrames_three_complete (b1 b2 b3 : XBytes) :
    (feedHeaderFrames [(false, b1), (false, b2), (true, b3)]).collecting =
      false := by
  unfold feedHeaderFrames
  have h := feedFragments_collecting_snoc [(false, b1), (false, b2)] true b3
    { block := [], collecting := false }
  simpa using h

end Http2WireExtra

end XDesign.Stdlib.HTTP2
