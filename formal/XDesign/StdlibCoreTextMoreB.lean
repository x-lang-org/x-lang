/-
  XDesign.Stdlib.CoreTextMoreB
  ----------------------------
  Lean 4 core-only (`Init`) contract models for additional pure
  surfaces of low-coverage standard library modules:

  * `stdlib/core/encoding/ascii85.x` — Go-style `z` zero-group
    shorthand, length formulas, block encoding, scanner error offsets,
    streaming encoder/decoder state;
  * `stdlib/core/encoding/base32.x` — alphabet/padding validation,
    encoded/decoded length formulas, case-sensitive lookup, newline
    stripping, block lengths and padding branch rules;
  * `stdlib/core/data/lists.x` — split, pop/push, replace, sum,
    min/max, predicate contains/index, integer comparison and
    pop-first/last-if helpers;
  * `stdlib/core/algorithms/sort.x` — NaN-aware float comparator,
    `sort_is_sorted_by`, NaN suffix invariant and binary-search
    soundness/bounds.

  See `formal/ProofLedgerCoreTextMoreB.md` for source line references,
  complementarity with existing ledgers, model conventions and honest
  gaps.  Only Lean 4 core `Init` is imported.
-/
import Init

namespace XDesign.Stdlib.CoreTextMoreB

/-! ## 1. `stdlib/core/encoding/ascii85.x` — Go-style encode/decode, stream encoder/decoder -/

def a85IsSpace (b : Nat) : Bool := decide (b ≤ 32)

theorem ascii85_is_space_iff (b : Nat) : a85IsSpace b = true ↔ b ≤ 32 := by
  unfold a85IsSpace
  constructor
  · exact of_decide_eq_true
  · exact decide_eq_true

def a85EncodedLen (n : Nat) : Nat := ((n + 3) / 4) * 5

def a85MaxEncodedLen (n : Int) : Int :=
  if n < 0 then 0 else ((n + 3) / 4) * 5

theorem ascii85_length_contracts (n : Int) (m : Nat) :
    (n < 0 → a85MaxEncodedLen n = 0) ∧
    (0 ≤ n → a85MaxEncodedLen n = ((n + 3) / 4) * 5) ∧
    a85EncodedLen m = ((m + 3) / 4) * 5 ∧
    a85EncodedLen 0 = 0 ∧
    a85EncodedLen (m + 4) = a85EncodedLen m + 5 := by
  unfold a85MaxEncodedLen a85EncodedLen
  constructor
  · intro h; rw [ite_eq_left h]
  constructor
  · intro h; rw [ite_eq_right (by omega : ¬ n < 0)]
  constructor
  · rfl
  constructor
  · rfl
  · have h : m + 4 + 3 = m + 3 + 4 := by omega
    rw [h, Nat.add_div_right _ (by decide : 0 < 4)]
    omega

def a85Digit (v i : Nat) : Nat := ((v / 85 ^ i) % 85) + 33

def a85Digits (v : Nat) : List Nat :=
  [a85Digit v 4, a85Digit v 3, a85Digit v 2, a85Digit v 1, a85Digit v 0]

theorem a85_digits_spec (v : Nat) :
    (a85Digits v).length = 5 ∧
    (∀ x ∈ a85Digits v, 33 ≤ x ∧ x ≤ 117) := by
  constructor
  · rfl
  · intro x hx
    have hdigit : ∀ i, 33 ≤ a85Digit v i ∧ a85Digit v i ≤ 117 := by
      intro i
      unfold a85Digit
      have h := Nat.mod_lt (v / 85 ^ i) (by decide : 0 < 85)
      omega
    simp only [a85Digits, List.mem_cons, List.not_mem_nil, or_false] at hx
    rcases hx with rfl | rfl | rfl | rfl | rfl
    · exact hdigit 4
    · exact hdigit 3
    · exact hdigit 2
    · exact hdigit 1
    · exact hdigit 0

def a85Pack4 (b0 b1 b2 b3 : Nat) : Nat :=
  (((b0 % 256) * 256 + b1 % 256) * 256 + b2 % 256) * 256 + b3 % 256

def a85PartialValue : List Nat → Nat
  | [] => 0
  | [b0] => (b0 % 256) * 256 ^ 3
  | [b0, b1] => (b0 % 256) * 256 ^ 3 + (b1 % 256) * 256 ^ 2
  | [b0, b1, b2] => (b0 % 256) * 256 ^ 3 + (b1 % 256) * 256 ^ 2 + (b2 % 256) * 256
  | _ => 0

def a85EncodeBlock (bs : List Nat) : List Nat :=
  match bs with
  | [b0, b1, b2, b3] =>
      let v := a85Pack4 b0 b1 b2 b3
      if v = 0 then [122] else a85Digits v
  | [b0] => (a85Digits (a85PartialValue [b0])).take 2
  | [b0, b1] => (a85Digits (a85PartialValue [b0, b1])).take 3
  | [b0, b1, b2] => (a85Digits (a85PartialValue [b0, b1, b2])).take 4
  | _ => []

def a85EncodeBytes : List Nat → List Nat
  | [] => []
  | b0 :: b1 :: b2 :: b3 :: rest =>
      a85EncodeBlock [b0, b1, b2, b3] ++ a85EncodeBytes rest
  | bs => a85EncodeBlock bs

theorem a85_encode_block_spec :
    (a85EncodeBlock [0, 0, 0, 0] = [122]) ∧
    (a85EncodeBlock [77, 97, 110, 32] = [57, 106, 113, 111, 94]) ∧
    (∀ b0 b1 b2 b3, a85Pack4 b0 b1 b2 b3 ≠ 0 →
        (a85EncodeBlock [b0, b1, b2, b3]).length = 5) ∧
    (a85EncodeBlock [0, 0, 0, 0]).length = 1 ∧
    (∀ b0, (a85EncodeBlock [b0]).length = 2) ∧
    (∀ b0 b1, (a85EncodeBlock [b0, b1]).length = 3) ∧
    (∀ b0 b1 b2, (a85EncodeBlock [b0, b1, b2]).length = 4) := by
  refine ⟨by decide, by decide, ?_, by decide, ?_, ?_, ?_⟩
  · intro b0 b1 b2 b3 h
    unfold a85EncodeBlock
    dsimp only
    rw [ite_eq_right h]
    rfl
  · intro b0
    unfold a85EncodeBlock a85PartialValue a85Digits
    simp [List.take]
  · intro b0 b1
    unfold a85EncodeBlock a85PartialValue a85Digits
    simp [List.take]
  · intro b0 b1 b2
    unfold a85EncodeBlock a85PartialValue a85Digits
    simp [List.take]

private theorem a85EncodeBlock_len_le_5 (bs : List Nat) (h : bs.length ≤ 4) :
    (a85EncodeBlock bs).length ≤ 5 := by
  match bs with
  | [] => simp [a85EncodeBlock]
  | [b0] => unfold a85EncodeBlock a85PartialValue a85Digits; simp [List.take]
  | [b0, b1] => unfold a85EncodeBlock a85PartialValue a85Digits; simp [List.take]
  | [b0, b1, b2] => unfold a85EncodeBlock a85PartialValue a85Digits; simp [List.take]
  | [b0, b1, b2, b3] =>
      unfold a85EncodeBlock
      dsimp only
      by_cases hz : a85Pack4 b0 b1 b2 b3 = 0
      · rw [ite_eq_left hz]; simp
      · rw [ite_eq_right hz]; exact Nat.le_refl 5

theorem a85_encode_bytes_length_le (bs : List Nat) :
    (a85EncodeBytes bs).length ≤ a85EncodedLen bs.length := by
  let P : Nat → Prop := fun n =>
    ∀ (l : List Nat), l.length = n → (a85EncodeBytes l).length ≤ a85EncodedLen l.length
  have hP : ∀ n, P n := by
    intro n
    induction n using Nat.strongRecOn with
    | ind n ih =>
        intro l hl
        match l with
        | [] => simp [a85EncodeBytes, a85EncodedLen]
        | [b0] =>
            have hb := a85EncodeBlock_len_le_5 [b0] (by simp)
            simpa [a85EncodeBytes, a85EncodedLen] using hb
        | [b0, b1] =>
            have hb := a85EncodeBlock_len_le_5 [b0, b1] (by simp)
            simpa [a85EncodeBytes, a85EncodedLen] using hb
        | [b0, b1, b2] =>
            have hb := a85EncodeBlock_len_le_5 [b0, b1, b2] (by simp)
            simpa [a85EncodeBytes, a85EncodedLen] using hb
        | b0 :: b1 :: b2 :: b3 :: tl =>
            have htl : tl.length < n := by
              rw [← hl]; simp; omega
            have ih' := ih tl.length htl tl rfl
            have hblock := a85EncodeBlock_len_le_5 [b0, b1, b2, b3] (by simp)
            have hlen : (b0 :: b1 :: b2 :: b3 :: tl).length = tl.length + 4 := by simp
            rw [hlen]
            have henc := congrArg (fun m => a85EncodedLen m)
              (show tl.length + 4 = tl.length + 4 from rfl)
            have hadd := (ascii85_length_contracts 0 tl.length).2.2.2.2
            have hrew : a85EncodeBytes (b0 :: b1 :: b2 :: b3 :: tl) =
                a85EncodeBlock [b0, b1, b2, b3] ++ a85EncodeBytes tl := rfl
            rw [hrew, List.length_append]
            rw [hadd]
            omega
  exact hP bs.length bs rfl


structure A85Encoder where
  out : List Nat
  buf : List Nat

def a85EncoderNew : A85Encoder := { out := [], buf := [] }

def a85Feed (buf : List Nat) : List Nat → List Nat × List Nat
  | [] => ([], buf)
  | b :: rest =>
      let cur := buf ++ [b % 256]
      if cur.length = 4 then
        let tail := a85Feed [] rest
        (a85EncodeBlock cur ++ tail.1, tail.2)
      else
        let tail := a85Feed cur rest
        (tail.1, tail.2)

theorem a85Feed_rem_spec (data : List Nat) :
    ∀ (buf : List Nat), buf.length < 4 →
      (a85Feed buf data).2.length < 4 ∧
      (a85Feed buf data).2.length = (buf.length + data.length) % 4 := by
  induction data with
  | nil =>
      intro buf hbuf
      unfold a85Feed
      exact ⟨hbuf, by simp [Nat.mod_eq_of_lt hbuf]⟩
  | cons b rest ih =>
      intro buf hbuf
      have hcurle : (buf ++ [b % 256]).length ≤ 4 := by
        simp only [List.length_append, List.length_cons, List.length_nil]
        omega
      by_cases hcur : (buf ++ [b % 256]).length = 4
      · have hbuf3 : buf.length = 3 := by
          simp only [List.length_append, List.length_cons, List.length_nil] at hcur
          omega
        have htail := ih [] (by decide)
        have hraw : a85Feed buf (b :: rest) =
            let cur := buf ++ [b % 256]
            if cur.length = 4 then
              let tail := a85Feed [] rest
              (a85EncodeBlock cur ++ tail.1, tail.2)
            else
              let tail := a85Feed cur rest
              (tail.1, tail.2) := rfl
        have hres : a85Feed buf (b :: rest) =
            (a85EncodeBlock (buf ++ [b % 256]) ++ (a85Feed [] rest).1,
              (a85Feed [] rest).2) := by
          rw [hraw]
          dsimp only
          rw [ite_eq_left hcur]
        have hrem : (a85Feed buf (b :: rest)).2 = (a85Feed [] rest).2 := by
          rw [hres]
        constructor
        · rw [hrem]; exact htail.1
        · rw [hrem, htail.2]
          simp only [List.length_cons, List.length_nil]
          rw [show 0 + rest.length = rest.length by omega]
          rw [show buf.length + (rest.length + 1) = rest.length + 4 by omega]
          rw [Nat.add_mod_right]
      · have hcurlt : (buf ++ [b % 256]).length < 4 := by omega
        have htail := ih (buf ++ [b % 256]) hcurlt
        have hraw : a85Feed buf (b :: rest) =
            let cur := buf ++ [b % 256]
            if cur.length = 4 then
              let tail := a85Feed [] rest
              (a85EncodeBlock cur ++ tail.1, tail.2)
            else
              let tail := a85Feed cur rest
              (tail.1, tail.2) := rfl
        have hres : a85Feed buf (b :: rest) = a85Feed (buf ++ [b % 256]) rest := by
          rw [hraw]
          dsimp only
          rw [ite_eq_right hcur]
        constructor
        · rw [hres]; exact htail.1
        · rw [hres, htail.2]
          simp only [List.length_append, List.length_cons, List.length_nil,
            List.length_append, List.length_cons, List.length_nil]
          rw [show buf.length + 1 + rest.length = buf.length + (rest.length + 1) by omega]

def a85EncoderWrite (e : A85Encoder) (data : List Nat) : A85Encoder × Nat :=
  let r := a85Feed e.buf data
  ({ out := e.out ++ r.1, buf := r.2 }, data.length)

def a85EncoderClose (e : A85Encoder) : A85Encoder × List Nat :=
  if e.buf = [] then (e, e.out)
  else
    let out := e.out ++ a85EncodeBlock e.buf
    ({ out := out, buf := [] }, out)

theorem a85_encode_stream_write_spec (e : A85Encoder) (data : List Nat)
    (hb : e.buf.length < 4) :
    (a85EncoderWrite e data).2 = data.length ∧
    (a85EncoderWrite e data).1.buf.length < 4 ∧
    (a85EncoderWrite e data).1.buf.length = (e.buf.length + data.length) % 4 ∧
    (a85EncoderWrite e data).1.out = e.out ++ (a85Feed e.buf data).1 := by
  have hfeed := a85Feed_rem_spec data e.buf hb
  have hmodlt : (e.buf.length + data.length) % 4 < 4 :=
    Nat.mod_lt _ (by decide : 0 < 4)
  simp [a85EncoderWrite, hfeed.2, hmodlt]

theorem a85_encode_stream_close_spec (e : A85Encoder) :
    (e.buf = [] → a85EncoderClose e = (e, e.out)) ∧
    (e.buf ≠ [] →
      a85EncoderClose e =
        ({ out := e.out ++ a85EncodeBlock e.buf, buf := [] },
          e.out ++ a85EncodeBlock e.buf)) ∧
    (a85EncoderClose (a85EncoderClose e).1).1.out =
      (a85EncoderClose e).1.out ∧
    (a85EncoderClose (a85EncoderClose e).1).2 = (a85EncoderClose e).2 := by
  have hnil : ∀ (x : A85Encoder), x.buf = [] → a85EncoderClose x = (x, x.out) := by
    intro x hx
    unfold a85EncoderClose
    rw [ite_eq_left hx]
  have hne : ∀ (x : A85Encoder), x.buf ≠ [] →
      a85EncoderClose x =
        ({ out := x.out ++ a85EncodeBlock x.buf, buf := [] },
          x.out ++ a85EncodeBlock x.buf) := by
    intro x hx
    unfold a85EncoderClose
    rw [ite_eq_right hx]
  constructor
  · exact hnil e
  constructor
  · exact hne e
  · by_cases h : e.buf = []
    · have h1 := hnil e h
      rw [h1]
      rw [h1]
      exact ⟨rfl, rfl⟩
    · have h1 := hne e h
      have h2 := hnil { out := e.out ++ a85EncodeBlock e.buf, buf := [] } rfl
      rw [h1]
      rw [h2]
      exact ⟨rfl, rfl⟩

def a85PadSteps (v : Nat) : Nat → Nat
  | 0 => v
  | k + 1 => a85PadSteps ((v * 85 + 84) % 2 ^ 32) k

def a85WordBytes (v : Nat) : List Nat :=
  [(v / 2 ^ 24) % 256, (v / 2 ^ 16) % 256, (v / 256) % 256, v % 256]

def a85EmitPrefix (k v : Nat) (out : List Nat) : List Nat :=
  out ++ (a85WordBytes v).take k

def a85FlushWord (v : Nat) (out : List Nat) : List Nat :=
  out ++ a85WordBytes v

def a85ScanGo (flush : Bool) (total : Nat) :
    List Nat → Nat → Nat → Nat → List Nat → List Nat × Int
  | [], _idx, v, nb, out =>
      if flush ∧ nb > 0 then
        if nb = 1 then ([], Int.ofNat total)
        else
          let v' := a85PadSteps v (5 - nb)
          (a85EmitPrefix (nb - 1) v' out, -1)
      else (out, -1)
  | b :: tl, idx, v, nb, out =>
      if b ≤ 32 then
        a85ScanGo flush total tl (idx + 1) v nb out
      else if b = 122 ∧ nb = 0 then
        a85ScanGo flush total tl (idx + 1) 0 0 (out ++ [0, 0, 0, 0])
      else if 33 ≤ b ∧ b ≤ 117 then
        let v2 := (v * 85 + (b - 33)) % 2 ^ 32
        let nb2 := nb + 1
        if nb2 = 5 then
          a85ScanGo flush total tl (idx + 1) 0 0 (a85FlushWord v2 out)
        else
          a85ScanGo flush total tl (idx + 1) v2 nb2 out
      else
        ([], Int.ofNat idx)

def a85DecodeRaw (raw : List Nat) (flush : Bool) : List Nat × Int :=
  a85ScanGo flush raw.length raw 0 0 0 []

theorem a85ScanGo_steps (flush : Bool) (total b : Nat) (tl : List Nat)
    (idx v nb : Nat) (out : List Nat) :
    (b ≤ 32 →
      a85ScanGo flush total (b :: tl) idx v nb out =
        a85ScanGo flush total tl (idx + 1) v nb out) ∧
    (¬ b ≤ 32 → ¬ (b = 122 ∧ nb = 0) → ¬ (33 ≤ b ∧ b ≤ 117) →
      a85ScanGo flush total (b :: tl) idx v nb out = ([], Int.ofNat idx)) ∧
    (¬ b ≤ 32 → b = 122 →
      a85ScanGo flush total (b :: tl) idx v 0 out =
        a85ScanGo flush total tl (idx + 1) 0 0 (out ++ [0, 0, 0, 0])) ∧
    (¬ b ≤ 32 → ¬ (b = 122 ∧ nb = 0) → 33 ≤ b → b ≤ 117 → nb + 1 ≠ 5 →
      a85ScanGo flush total (b :: tl) idx v nb out =
        a85ScanGo flush total tl (idx + 1)
          ((v * 85 + (b - 33)) % 2 ^ 32) (nb + 1) out) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro hb
    simp only [a85ScanGo]
    rw [ite_eq_left hb]
  · intro h1 h2 h3
    simp only [a85ScanGo]
    rw [ite_eq_right h1, ite_eq_right h2, ite_eq_right h3]
  · intro h1 hb
    simp only [a85ScanGo]
    rw [ite_eq_right h1]
    have hcond : b = 122 ∧ True := ⟨hb, trivial⟩
    rw [ite_eq_left hcond]
  · intro h1 h2 h3 h4 h5
    simp only [a85ScanGo]
    rw [ite_eq_right h1, ite_eq_right h2]
    have hd : 33 ≤ b ∧ b ≤ 117 := ⟨h3, h4⟩
    rw [ite_eq_left hd]
    rw [ite_eq_right h5]

private theorem a85ScanGo_spaces (flush : Bool) (total k : Nat) (rest : List Nat)
    (idx v nb : Nat) (out : List Nat) :
    a85ScanGo flush total (List.replicate k 32 ++ rest) idx v nb out =
      a85ScanGo flush total rest (idx + k) v nb out := by
  induction k generalizing idx with
  | zero => simp
  | succ k ih =>
      have hrep : List.replicate (k + 1) 32 ++ rest = 32 :: (List.replicate k 32 ++ rest) := rfl
      rw [hrep]
      rw [(a85ScanGo_steps flush total 32 (List.replicate k 32 ++ rest) idx v nb out).1 (by omega)]
      rw [ih (idx + 1)]
      rw [show idx + 1 + k = idx + (k + 1) by omega]

theorem a85_decode_error_contracts :
    (∀ b, 33 ≤ b → b ≤ 117 →
      a85DecodeRaw [b] true = ([], 1) ∧ a85DecodeRaw [b] false = ([], -1)) ∧
    (∀ k, a85DecodeRaw (List.replicate k 32 ++ [118]) true = ([], Int.ofNat k)) := by
  constructor
  · intro b h33 h117
    have hle : ¬ b ≤ 32 := by omega
    have hnb : ¬ (b = 122 ∧ (0 : Nat) = 0) := by omega
    constructor
    · unfold a85DecodeRaw
      change a85ScanGo true 1 [b] 0 0 0 [] = ([], 1)
      rw [(a85ScanGo_steps true 1 b [] 0 0 0 []).2.2.2 hle hnb h33 h117 (by omega)]
      simp [a85ScanGo]
    · unfold a85DecodeRaw
      change a85ScanGo false 1 [b] 0 0 0 [] = ([], -1)
      rw [(a85ScanGo_steps false 1 b [] 0 0 0 []).2.2.2 hle hnb h33 h117 (by omega)]
      simp [a85ScanGo]
  · intro k
    unfold a85DecodeRaw
    have hlen : (List.replicate k 32 ++ [118]).length = k + 1 := by simp
    rw [hlen]
    rw [a85ScanGo_spaces true (k + 1) k [118] 0 0 0 []]
    rw [show 0 + k = k by omega]
    rw [(a85ScanGo_steps true (k + 1) 118 [] k 0 0 []).2.1
      (by omega) (by omega) (by omega)]

theorem a85_decode_examples :
    a85DecodeRaw [122] true = ([0, 0, 0, 0], -1) ∧
    a85DecodeRaw [118] true = ([], 0) ∧
    a85DecodeRaw [32, 118] true = ([], 1) ∧
    a85DecodeRaw [57, 106, 113, 111, 94] true = ([77, 97, 110, 32], -1) ∧
    a85DecodeRaw (a85EncodeBlock [77, 97, 110, 32]) true = ([77, 97, 110, 32], -1) ∧
    a85DecodeRaw (a85EncodeBlock [77]) true = ([77], -1) := by
  decide

structure A85Decoder where
  out : List Nat
  buf : List Nat
  finished : Bool
  err : Int

def a85DecoderNew : A85Decoder :=
  { out := [], buf := [], finished := false, err := -1 }

inductive A85DRes (α : Type) where
  | ok (value : α)
  | error (message : String) (code : Int)
  deriving DecidableEq

def a85DecoderWrite (d : A85Decoder) (data : List Nat) : A85DRes Nat × A85Decoder :=
  if d.finished then
    (.error "ascii85: decoder is closed" (-1), d)
  else if d.err ≥ 0 then
    (.error "illegal ascii85 data" d.err, d)
  else
    (.ok data.length,
      { d with buf := d.buf ++ data.map (fun b => b % 256) })

def a85DecoderFinish (d : A85Decoder) : A85DRes (List Nat) × A85Decoder :=
  if d.err ≥ 0 then
    (.error "illegal ascii85 data" d.err, d)
  else
    let r := a85DecodeRaw d.buf true
    if r.2 ≥ 0 then
      (.error "illegal ascii85 data" r.2, { d with err := r.2, finished := true })
    else
      (.ok r.1, { d with out := d.out ++ r.1, buf := [], finished := true })

theorem a85_decoder_contracts (d : A85Decoder) (data : List Nat) :
    (d.finished = true →
      (a85DecoderWrite d data).1 = .error "ascii85: decoder is closed" (-1) ∧
      (a85DecoderWrite d data).2 = d) ∧
    (d.finished = false → d.err ≥ 0 →
      (a85DecoderWrite d data).1 = .error "illegal ascii85 data" d.err ∧
      (a85DecoderWrite d data).2 = d) ∧
    (d.finished = false → d.err < 0 →
      (a85DecoderWrite d data).1 = .ok data.length ∧
      (a85DecoderWrite d data).2 =
        { d with buf := d.buf ++ data.map (fun b => b % 256) }) ∧
    (d.err ≥ 0 →
      (a85DecoderFinish d).1 = .error "illegal ascii85 data" d.err ∧
      (a85DecoderFinish d).2 = d) ∧
    (∀ (r : List Nat × Int), d.err < 0 → a85DecodeRaw d.buf true = r →
      r.2 ≥ 0 →
      (a85DecoderFinish d).1 = .error "illegal ascii85 data" r.2 ∧
      (a85DecoderFinish d).2 = { d with err := r.2, finished := true }) ∧
    (∀ (r : List Nat × Int), d.err < 0 → a85DecodeRaw d.buf true = r →
      r.2 < 0 →
      (a85DecoderFinish d).1 = .ok r.1 ∧
      (a85DecoderFinish d).2 =
        { d with out := d.out ++ r.1, buf := [], finished := true }) := by
  constructor
  · unfold a85DecoderWrite
    intro hf
    rw [ite_eq_left hf]
    exact ⟨rfl, rfl⟩
  constructor
  · unfold a85DecoderWrite
    intro hf herr
    rw [ite_eq_right (by simp [hf])]
    rw [ite_eq_left herr]
    exact ⟨rfl, rfl⟩
  constructor
  · unfold a85DecoderWrite
    intro hf herr
    rw [ite_eq_right (by simp [hf])]
    rw [ite_eq_right (by omega : ¬ d.err ≥ 0)]
    exact ⟨rfl, rfl⟩
  constructor
  · unfold a85DecoderFinish
    intro herr
    rw [ite_eq_left herr]
    exact ⟨rfl, rfl⟩
  constructor
  · unfold a85DecoderFinish
    intro r herr hr hcode
    rw [ite_eq_right (by omega : ¬ d.err ≥ 0)]
    dsimp only
    rw [hr]
    rw [ite_eq_left hcode]
    exact ⟨rfl, rfl⟩
  · unfold a85DecoderFinish
    intro r herr hr hcode
    rw [ite_eq_right (by omega : ¬ d.err ≥ 0)]
    dsimp only
    rw [hr]
    have hneg : ¬ r.2 ≥ 0 := by omega
    rw [ite_eq_right hneg]
    exact ⟨rfl, rfl⟩

theorem a85_stream_examples :
    (a85EncoderWrite a85EncoderNew [77, 97, 110, 32]).1.out = [57, 106, 113, 111, 94] ∧
    (a85EncoderWrite a85EncoderNew [77, 97, 110, 32]).1.buf = [] ∧
    (a85EncoderWrite a85EncoderNew [77, 97, 110, 32]).2 = 4 ∧
    (a85EncoderClose (a85EncoderWrite a85EncoderNew [77]).1).2 = a85EncodeBlock [77] ∧
    (a85DecoderFinish a85DecoderNew).1 = .ok [] ∧
    (a85DecoderFinish a85DecoderNew).2.finished = true ∧
    (a85DecoderFinish (a85DecoderWrite a85DecoderNew
      [57, 106, 113, 111, 94]).2).1 = .ok [77, 97, 110, 32] ∧
    (a85DecoderWrite (a85DecoderFinish a85DecoderNew).2 []).1 =
      .error "ascii85: decoder is closed" (-1) := by
  decide

/-! ## 2. `stdlib/core/encoding/base32.x` — encoding validation, lengths, lookup, newline strip, encode block and padding rules -/

inductive B32ErrKind
  | invalidInput
  | invalidData
  | invalidState
  deriving DecidableEq

structure B32Error where
  kind : B32ErrKind
  message : String
  code : Int

inductive B32Result (α : Type) where
  | ok (value : α)
  | error (err : B32Error)

structure B32Encoding where
  alphabet : List Nat
  pad : Int
  deriving DecidableEq

def b32StdAlphabet : List Nat :=
  [65,66,67,68,69,70,71,72,73,74,75,76,77,78,79,80,81,82,83,84,85,86,87,88,89,90,
   50,51,52,53,54,55]

def b32HexAlphabet : List Nat :=
  [48,49,50,51,52,53,54,55,56,57,65,66,67,68,69,70,71,72,73,74,75,76,77,78,79,80,
   81,82,83,84,85,86]

def b32BadNewline (b : Nat) : Bool := decide (b = 10 ∨ b = 13)

private theorem b32_any_bad_newline_iff (alpha : List Nat) :
    alpha.any b32BadNewline = true ↔ ∃ b, b ∈ alpha ∧ (b = 10 ∨ b = 13) := by
  rw [List.any_eq_true]
  constructor
  · rintro ⟨b, hb, hbad⟩
    exact ⟨b, hb, of_decide_eq_true hbad⟩
  · rintro ⟨b, hb, hbad⟩
    exact ⟨b, hb, decide_eq_true hbad⟩

def b32NewEncoding (alpha : List Nat) : B32Result B32Encoding :=
  if alpha.length ≠ 32 then
    .error { kind := .invalidInput, message := "encoding alphabet is not 32-bytes long", code := 0 }
  else if alpha.any b32BadNewline = true then
    .error { kind := .invalidInput, message := "encoding alphabet contains newline character", code := 0 }
  else if ¬ alpha.Nodup then
    .error { kind := .invalidInput, message := "encoding alphabet includes duplicate symbols", code := 0 }
  else
    .ok { alphabet := alpha, pad := 61 }

theorem b32_new_encoding_accepts (alpha : List Nat)
    (hlen : alpha.length = 32)
    (hno : ¬ ∃ b, b ∈ alpha ∧ (b = 10 ∨ b = 13))
    (hnd : alpha.Nodup) :
    b32NewEncoding alpha = .ok { alphabet := alpha, pad := 61 } := by
  unfold b32NewEncoding
  rw [ite_eq_right (by omega : ¬ alpha.length ≠ 32)]
  have hany : alpha.any b32BadNewline = false := by
    cases h : alpha.any b32BadNewline with
    | false => rfl
    | true => exact absurd ((b32_any_bad_newline_iff alpha).mp h) hno
  rw [ite_eq_right (by simp [hany])]
  rw [ite_eq_right (by intro h; exact h hnd : ¬ ¬ alpha.Nodup)]

theorem b32_new_encoding_rejects (alpha : List Nat) :
    (alpha.length ≠ 32 →
      ∃ e, b32NewEncoding alpha = .error e ∧ e.kind = .invalidInput ∧
        e.message = "encoding alphabet is not 32-bytes long" ∧ e.code = 0) ∧
    (alpha.length = 32 → alpha.any b32BadNewline = true →
      ∃ e, b32NewEncoding alpha = .error e ∧ e.kind = .invalidInput ∧
        e.message = "encoding alphabet contains newline character" ∧ e.code = 0) ∧
    (alpha.length = 32 → alpha.any b32BadNewline = false → ¬ alpha.Nodup →
      ∃ e, b32NewEncoding alpha = .error e ∧ e.kind = .invalidInput ∧
        e.message = "encoding alphabet includes duplicate symbols" ∧ e.code = 0) := by
  constructor
  · intro hlen
    unfold b32NewEncoding
    rw [ite_eq_left hlen]
    exact ⟨_, rfl, rfl, rfl, rfl⟩
  constructor
  · intro hlen hany
    unfold b32NewEncoding
    rw [ite_eq_right (by omega : ¬ alpha.length ≠ 32)]
    rw [ite_eq_left hany]
    exact ⟨_, rfl, rfl, rfl, rfl⟩
  · intro hlen hany hnd
    unfold b32NewEncoding
    rw [ite_eq_right (by omega : ¬ alpha.length ≠ 32)]
    have hnot : ¬ (alpha.any b32BadNewline = true) := by rw [hany]; decide
    rw [ite_eq_right hnot]
    rw [ite_eq_left hnd]
    exact ⟨_, rfl, rfl, rfl, rfl⟩

def b32AlphaContainsPad (alpha : List Nat) (pad : Int) : Bool :=
  alpha.any (fun b => decide (pad = Int.ofNat b))

def b32WithPadding (enc : B32Encoding) (pad : Int) : Option B32Encoding :=
  if pad < -1 ∨ pad > 255 ∨ pad = 10 ∨ pad = 13 then none
  else if pad ≠ -1 ∧ b32AlphaContainsPad enc.alphabet pad = true then none
  else some { enc with pad := pad }

theorem b32_with_padding_contract (enc : B32Encoding) (pad : Int) :
    (-1 ≤ pad → pad ≤ 255 → pad ≠ 10 → pad ≠ 13 →
      (pad = -1 ∨ b32AlphaContainsPad enc.alphabet pad = false) →
      b32WithPadding enc pad = some { enc with pad := pad }) ∧
    (pad < -1 ∨ pad > 255 → b32WithPadding enc pad = none) ∧
    (pad = 10 ∨ pad = 13 → b32WithPadding enc pad = none) ∧
    (pad ≠ -1 → b32AlphaContainsPad enc.alphabet pad = true →
      b32WithPadding enc pad = none) ∧
    b32WithPadding enc (-1) = some { enc with pad := -1 } := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro hlo hhi h10 h13 hcont
    unfold b32WithPadding
    have hguard : ¬ (pad < -1 ∨ pad > 255 ∨ pad = 10 ∨ pad = 13) := by omega
    rw [ite_eq_right hguard]
    have hsecond : ¬ (pad ≠ -1 ∧ b32AlphaContainsPad enc.alphabet pad = true) := by
      rcases hcont with h | h
      · intro hc; exact hc.1 h
      · intro hc; rw [h] at hc; cases hc.2
    rw [ite_eq_right hsecond]
  · intro h
    unfold b32WithPadding
    have hguard : pad < -1 ∨ pad > 255 ∨ pad = 10 ∨ pad = 13 := by
      rcases h with h | h
      · exact Or.inl h
      · exact Or.inr (Or.inl h)
    rw [ite_eq_left hguard]
  · intro h
    unfold b32WithPadding
    have hguard : pad < -1 ∨ pad > 255 ∨ pad = 10 ∨ pad = 13 := by
      rcases h with h | h
      · exact Or.inr (Or.inr (Or.inl h))
      · exact Or.inr (Or.inr (Or.inr h))
    rw [ite_eq_left hguard]
  · intro hne hcont
    unfold b32WithPadding
    by_cases hguard : pad < -1 ∨ pad > 255 ∨ pad = 10 ∨ pad = 13
    · rw [ite_eq_left hguard]
    · rw [ite_eq_right hguard]
      rw [ite_eq_left ⟨hne, hcont⟩]
  · unfold b32WithPadding
    have hguard : ¬ ((-1 : Int) < -1 ∨ (-1 : Int) > 255 ∨ (-1 : Int) = 10 ∨ (-1 : Int) = 13) := by decide
    rw [ite_eq_right hguard]
    have hsecond : ¬ ((-1 : Int) ≠ -1 ∧ b32AlphaContainsPad enc.alphabet (-1) = true) := by
      intro h; exact h.1 rfl
    rw [ite_eq_right hsecond]

-- length helpers
def b32EncodedLenPadded (len : Int) : Int :=
  if len < 0 then 0 else ((len + 4) / 5) * 8

def b32EncodedLenUnpadded (len : Int) : Int :=
  if len < 0 then 0 else (len / 5) * 8 + ((len % 5) * 8 + 4) / 5

def b32DecodedLenPadded (len : Int) : Int :=
  if len < 0 then 0 else (len / 8) * 5

def b32DecodedLenUnpadded (len : Int) : Int :=
  if len < 0 then 0 else (len / 8) * 5 + ((len % 8) * 5) / 8

theorem b32_length_contracts (len : Int) :
    (len < 0 → b32EncodedLenPadded len = 0 ∧ b32EncodedLenUnpadded len = 0) ∧
    (0 ≤ len → b32EncodedLenPadded len = ((len + 4) / 5) * 8) ∧
    (0 ≤ len → b32EncodedLenUnpadded len =
      (len / 5) * 8 + ((len % 5) * 8 + 4) / 5) ∧
    b32EncodedLenPadded 1 = 8 ∧ b32EncodedLenPadded 5 = 8 ∧
    b32EncodedLenPadded 6 = 16 ∧
    b32EncodedLenUnpadded 1 = 2 ∧ b32EncodedLenUnpadded 4 = 7 ∧
    b32EncodedLenUnpadded 5 = 8 ∧ b32EncodedLenUnpadded 6 = 10 ∧
    (len < 0 → b32DecodedLenPadded len = 0 ∧ b32DecodedLenUnpadded len = 0) ∧
    (0 ≤ len → b32DecodedLenPadded len = (len / 8) * 5) ∧
    (0 ≤ len → b32DecodedLenUnpadded len =
      (len / 8) * 5 + ((len % 8) * 5) / 8) ∧
    b32DecodedLenPadded 2 = 0 ∧ b32DecodedLenPadded 8 = 5 ∧
    b32DecodedLenPadded 16 = 10 ∧
    b32DecodedLenUnpadded 2 = 1 ∧ b32DecodedLenUnpadded 4 = 2 ∧
    b32DecodedLenUnpadded 8 = 5 ∧ b32DecodedLenUnpadded 12 = 7 := by
  unfold b32EncodedLenPadded b32EncodedLenUnpadded
  unfold b32DecodedLenPadded b32DecodedLenUnpadded
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro h; rw [ite_eq_left h, ite_eq_left h]; exact ⟨rfl, rfl⟩
  · intro h; rw [ite_eq_right (by omega : ¬ len < 0)]
  · intro h; rw [ite_eq_right (by omega : ¬ len < 0)]
  · decide
  · decide
  · decide
  · decide
  · decide
  · decide
  · decide
  · intro h; rw [ite_eq_left h, ite_eq_left h]; exact ⟨rfl, rfl⟩
  · intro h; rw [ite_eq_right (by omega : ¬ len < 0)]
  · intro h; rw [ite_eq_right (by omega : ¬ len < 0)]
  · decide
  · decide
  · decide
  · decide
  · decide
  · decide
  · decide

-- alphabet lookup
def b32FindIdx (code : Nat) : List Nat → Option Nat
  | [] => none
  | b :: rest =>
      if b % 256 = code % 256 then some 0
      else (b32FindIdx code rest).map (fun i => i + 1)

def b32DecodeInput (alpha : List Nat) (code : Nat) : Option Nat :=
  if code ≥ 256 then none else b32FindIdx code alpha

private theorem b32_find_idx_none_iff (code : Nat) (alpha : List Nat) :
    b32FindIdx code alpha = none ↔ ∀ b ∈ alpha, b % 256 ≠ code % 256 := by
  induction alpha with
  | nil => simp [b32FindIdx]
  | cons b rest ih =>
      unfold b32FindIdx
      by_cases hb : b % 256 = code % 256
      · rw [ite_eq_left hb]
        constructor
        · intro h; cases h
        · intro h; exact absurd hb (h b (List.mem_cons_self ..))
      · rw [ite_eq_right hb]
        simp only [Option.map_eq_none_iff]
        rw [ih]
        constructor
        · intro h x hx
          cases hx with
          | head => exact hb
          | tail _ hmem => exact h x hmem
        · intro h x hx
          exact h x (List.mem_cons_of_mem b hx)

private theorem b32_find_idx_some_bounds (code : Nat) (alpha : List Nat) (i : Nat)
    (h : b32FindIdx code alpha = some i) :
    i < alpha.length ∧ ∃ b, b ∈ alpha ∧ b % 256 = code % 256 := by
  induction alpha generalizing i with
  | nil => simp [b32FindIdx] at h
  | cons b rest ih =>
      unfold b32FindIdx at h
      by_cases hb : b % 256 = code % 256
      · rw [ite_eq_left hb] at h
        injection h with hi
        subst hi
        exact ⟨by simp, b, List.mem_cons_self .., hb⟩
      · rw [ite_eq_right hb] at h
        cases hrest : b32FindIdx code rest with
        | none =>
            rw [hrest] at h
            cases h
        | some j =>
            rw [hrest] at h
            simp only [Option.map_some, Option.some.injEq] at h
            subst h
            obtain ⟨hlen, c, hmem, hmatch⟩ := ih j hrest
            exact ⟨by simp; omega, c, List.mem_cons_of_mem b hmem, hmatch⟩

theorem b32_decode_input_contract (alpha : List Nat) (code : Nat) :
    (code ≥ 256 → b32DecodeInput alpha code = none) ∧
    (code < 256 → (b32DecodeInput alpha code = none ↔ ∀ b ∈ alpha, b % 256 ≠ code % 256)) ∧
    (∀ i, b32DecodeInput alpha code = some i →
      i < alpha.length ∧ ∃ b, b ∈ alpha ∧ b % 256 = code % 256) ∧
    (b32DecodeInput b32StdAlphabet 65 = some 0 ∧
      b32DecodeInput b32StdAlphabet 97 = none ∧
      b32DecodeInput b32HexAlphabet 48 = some 0 ∧
      b32DecodeInput b32HexAlphabet 86 = some 31) := by
  unfold b32DecodeInput
  constructor
  · intro h; rw [ite_eq_left h]
  constructor
  · intro h
    rw [ite_eq_right (by omega : ¬ code ≥ 256)]
    exact b32_find_idx_none_iff code alpha
  constructor
  · intro i h
    by_cases hc : code ≥ 256
    · rw [ite_eq_left hc] at h
      cases h
    · rw [ite_eq_right hc] at h
      exact b32_find_idx_some_bounds code alpha i h
  · decide

def b32StripNewlines : List Nat → List Nat
  | [] => []
  | b :: rest =>
      let x := b % 256
      if x = 10 ∨ x = 13 then b32StripNewlines rest else x :: b32StripNewlines rest

theorem b32_strip_newlines_spec (l : List Nat) :
    (b32StripNewlines l).length ≤ l.length ∧
    (∀ x ∈ b32StripNewlines l, x < 256 ∧ x ≠ 10 ∧ x ≠ 13) ∧
    b32StripNewlines (b32StripNewlines l) = b32StripNewlines l ∧
    ((∀ b ∈ l, b < 256 ∧ b ≠ 10 ∧ b ≠ 13) → b32StripNewlines l = l) := by
  induction l with
  | nil => simp [b32StripNewlines]
  | cons b rest ih =>
      have hstep : b32StripNewlines (b :: rest) =
          (let x := b % 256
           if x = 10 ∨ x = 13 then b32StripNewlines rest
           else x :: b32StripNewlines rest) := rfl
      rw [hstep]
      dsimp only
      by_cases hx : b % 256 = 10 ∨ b % 256 = 13
      · rw [ite_eq_left hx]
        obtain ⟨ihlen, ihmem, ihidem, ihsimp⟩ := ih
        refine ⟨by simp only [List.length_cons]; omega, ihmem, ihidem, ?_⟩
        intro hpres
        have hb := hpres b (List.mem_cons_self ..)
        have hbmod : b % 256 = b := Nat.mod_eq_of_lt hb.1
        rcases hx with h | h <;> omega
      · rw [ite_eq_right hx]
        obtain ⟨ihlen, ihmem, ihidem, ihsimp⟩ := ih
        have hmodlt : b % 256 < 256 := Nat.mod_lt b (by decide : 0 < 256)
        refine ⟨?_, ?_, ?_, ?_⟩
        · simp only [List.length_cons]; omega
        · intro x hxmem
          simp only [List.mem_cons] at hxmem
          rcases hxmem with rfl | hxmem
          · exact ⟨hmodlt, by intro h; apply hx; left; exact h,
              by intro h; apply hx; right; exact h⟩
          · exact ihmem x hxmem
        · have hx' : ¬ (b % 256 = 10 ∨ b % 256 = 13) := hx
          have hstep2 : b32StripNewlines (b % 256 :: b32StripNewlines rest) =
              (b % 256) :: b32StripNewlines (b32StripNewlines rest) := by
            -- step with head b%256: x = (b%256)%256 = b%256
            show (let x := (b % 256) % 256
                  if x = 10 ∨ x = 13 then b32StripNewlines (b32StripNewlines rest)
                  else x :: b32StripNewlines (b32StripNewlines rest)) = _
            have hmodmod : (b % 256) % 256 = b % 256 := Nat.mod_mod b 256
            rw [hmodmod, ite_eq_right hx']
          rw [hstep2, ihidem]
        · intro hpres
          have hb := hpres b (List.mem_cons_self ..)
          have hbmod : b % 256 = b := Nat.mod_eq_of_lt hb.1
          rw [hbmod]
          have hpres' : ∀ c ∈ rest, c < 256 ∧ c ≠ 10 ∧ c ≠ 13 := by
            intro c hc; exact hpres c (List.mem_cons_of_mem b hc)
          rw [ihsimp hpres']

def b32PackBytes (bs : List Nat) : Nat :=
  bs.foldl (fun acc b => acc * 256 + b % 256) 0

def b32PackHigh (bs : List Nat) : Nat :=
  b32PackBytes bs * 2 ^ (8 * (5 - bs.length))

def b32DigitAt (v i : Nat) : Nat := (v / 2 ^ (35 - 5 * i)) % 32

def b32Digits8 (v : Nat) : List Nat :=
  (List.range 8).map (fun i => b32DigitAt v i)

def b32AlphabetByte (enc : B32Encoding) (idx : Nat) : Nat :=
  enc.alphabet.getD idx 0

def b32EncodeBlock (enc : B32Encoding) (bs : List Nat) : List Nat :=
  let v := b32PackHigh bs
  let emitted := (bs.length * 8 + 4) / 5
  let mapped := ((b32Digits8 v).take emitted).map (fun idx => b32AlphabetByte enc idx)
  if bs.length > 0 ∧ bs.length < 5 ∧ enc.pad ≠ -1 then
    mapped ++ List.replicate (8 - emitted) (Int.toNat enc.pad)
  else mapped

private theorem b32_digits8_spec (v : Nat) :
    (b32Digits8 v).length = 8 ∧ ∀ x ∈ b32Digits8 v, x < 32 := by
  constructor
  · simp [b32Digits8]
  · intro x hx
    simp only [b32Digits8, List.mem_map] at hx
    rcases hx with ⟨i, hi, rfl⟩
    unfold b32DigitAt
    exact Nat.mod_lt _ (by decide : 0 < 32)

theorem b32_encode_block_lengths (enc : B32Encoding) (bs : List Nat)
    (hlen : bs.length ≤ 5) :
    (bs.length = 0 → b32EncodeBlock enc bs = []) ∧
    (bs.length = 5 → (b32EncodeBlock enc bs).length = 8) ∧
    (1 ≤ bs.length → bs.length ≤ 4 → enc.pad = -1 →
      (b32EncodeBlock enc bs).length = (bs.length * 8 + 4) / 5) ∧
    (1 ≤ bs.length → bs.length ≤ 4 → enc.pad ≠ -1 →
      (b32EncodeBlock enc bs).length = 8) := by
  constructor
  · intro h0
    unfold b32EncodeBlock
    rw [h0]
    simp
  constructor
  · intro h5
    unfold b32EncodeBlock
    have hkeep : ¬ (bs.length > 0 ∧ bs.length < 5 ∧ enc.pad ≠ -1) := by omega
    rw [ite_eq_right hkeep]
    have htake : (b32Digits8 (b32PackHigh bs)).take ((bs.length * 8 + 4) / 5) =
        b32Digits8 (b32PackHigh bs) := by
      rw [h5]
      have hlen8 := (b32_digits8_spec (b32PackHigh bs)).1
      apply List.take_of_length_le
      rw [hlen8]
      decide
    rw [htake, List.length_map]
    exact (b32_digits8_spec (b32PackHigh bs)).1
  constructor
  · intro h1 h4 hpad
    unfold b32EncodeBlock
    have hkeep : ¬ (bs.length > 0 ∧ bs.length < 5 ∧ enc.pad ≠ -1) := by omega
    rw [ite_eq_right hkeep]
    rw [List.length_map, List.length_take, (b32_digits8_spec (b32PackHigh bs)).1]
    have hle : (bs.length * 8 + 4) / 5 ≤ 8 := by omega
    exact Nat.min_eq_left hle
  · intro h1 h4 hpad
    unfold b32EncodeBlock
    have hkeep : bs.length > 0 ∧ bs.length < 5 ∧ enc.pad ≠ -1 := by omega
    rw [ite_eq_left hkeep]
    have hle : (bs.length * 8 + 4) / 5 ≤ 8 := by omega
    have hmapped : (((b32Digits8 (b32PackHigh bs)).take
        ((bs.length * 8 + 4) / 5)).map (fun idx => b32AlphabetByte enc idx)).length =
        (bs.length * 8 + 4) / 5 := by
      rw [List.length_map, List.length_take, (b32_digits8_spec (b32PackHigh bs)).1]
      exact Nat.min_eq_left hle
    rw [List.length_append, hmapped, List.length_replicate]
    omega

inductive B32PadOutcome where
  | corrupt (offset : Int)
  | complete (dlen : Nat)
  deriving DecidableEq

def b32PadScanBad (padByte : Nat) (rest : List Nat) : Nat → Option Nat
  | 0 => none
  | k + 1 =>
      let prev := b32PadScanBad padByte rest k
      match rest[k]? with
      | some b => if b = padByte then prev else some k
      | none => prev

private theorem b32PadScanBad_none_of_all_pad (padByte : Nat) (rest : List Nat) (need : Nat)
    (h : ∀ k, k < need → rest[k]? = some padByte) :
    b32PadScanBad padByte rest need = none := by
  induction need with
  | zero => rfl
  | succ k ih =>
      have hstep : b32PadScanBad padByte rest (k + 1) =
          (let prev := b32PadScanBad padByte rest k
           match rest[k]? with
           | some b => if b = padByte then prev else some k
           | none => prev) := rfl
      rw [hstep]
      dsimp only
      have hk := h k (by omega)
      rw [hk]
      dsimp only
      rw [ite_eq_left rfl]
      exact ih (fun j hj => h j (by omega))

private theorem b32PadScanBad_first_bad (padByte bad : Nat) (tl : List Nat) (k : Nat)
    (hbad : bad ≠ padByte) (htl : ∀ j, j < k → tl[j]? = some padByte) :
    b32PadScanBad padByte (bad :: tl) (k + 1) = some 0 := by
  induction k with
  | zero =>
      have hstep : b32PadScanBad padByte (bad :: tl) (0 + 1) =
          (let prev := b32PadScanBad padByte (bad :: tl) 0
           match (bad :: tl)[0]? with
           | some b => if b = padByte then prev else some 0
           | none => prev) := rfl
      rw [hstep]
      dsimp only
      have h0 : (bad :: tl)[0]? = some bad := rfl
      rw [h0]
      dsimp only
      rw [ite_eq_right hbad]
  | succ k ih =>
      have hstep : b32PadScanBad padByte (bad :: tl) (k + 1 + 1) =
          (let prev := b32PadScanBad padByte (bad :: tl) (k + 1)
           match (bad :: tl)[k + 1]? with
           | some b => if b = padByte then prev else some (k + 1)
           | none => prev) := rfl
      rw [hstep]
      dsimp only
      have hidx : (bad :: tl)[k + 1]? = tl[k]? := by simp
      rw [hidx, htl k (by omega)]
      dsimp only
      rw [ite_eq_left rfl]
      exact ih (fun j hj => htl j (by omega))

def b32PadCheck (padByte : Nat) (j : Nat) (rest : List Nat)
    (padIndex : Nat) (n : Nat) : B32PadOutcome :=
  if j < 2 then .corrupt (Int.ofNat padIndex)
  else if rest.length + j < 7 then .corrupt (Int.ofNat n)
  else
    match b32PadScanBad padByte rest (7 - j) with
    | some idx => .corrupt (Int.ofNat (padIndex + idx))
    | none =>
        if j = 1 ∨ j = 3 ∨ j = 6 then .corrupt (Int.ofNat padIndex)
        else .complete j

theorem b32_pad_check_contract (padByte j rest padIndex n) :
    (j < 2 → b32PadCheck padByte j rest padIndex n = .corrupt (Int.ofNat padIndex)) ∧
    (2 ≤ j → rest.length + j < 7 →
      b32PadCheck padByte j rest padIndex n = .corrupt (Int.ofNat n)) ∧
    (2 ≤ j → j ≤ 7 → rest.length + j ≥ 7 →
      (∀ k, k < 7 - j → rest[k]? = some padByte) →
      (j = 2 ∨ j = 4 ∨ j = 5 ∨ j = 7) →
      b32PadCheck padByte j rest padIndex n = .complete j) ∧
    (2 ≤ j → j ≤ 7 → rest.length + j ≥ 7 →
      (∀ k, k < 7 - j → rest[k]? = some padByte) →
      (j = 3 ∨ j = 6) →
      b32PadCheck padByte j rest padIndex n = .corrupt (Int.ofNat padIndex)) ∧
    (2 ≤ j → j ≤ 6 → rest.length + j ≥ 7 → (bad : Nat) → (tl : List Nat) → rest = bad :: tl →
      bad ≠ padByte →
      (∀ k, k < 7 - j - 1 → tl[k]? = some padByte) →
      b32PadCheck padByte j rest padIndex n = .corrupt (Int.ofNat padIndex)) := by
  constructor
  · intro hj
    unfold b32PadCheck
    rw [ite_eq_left hj]
  constructor
  · intro hj hshort
    unfold b32PadCheck
    rw [ite_eq_right (by omega : ¬ j < 2)]
    rw [ite_eq_left hshort]
  constructor
  · intro hj hj7 hlong hall hvalid
    unfold b32PadCheck
    rw [ite_eq_right (by omega : ¬ j < 2)]
    rw [ite_eq_right (by omega : ¬ rest.length + j < 7)]
    rw [b32PadScanBad_none_of_all_pad padByte rest (7 - j) hall]
    have hnot : ¬ (j = 1 ∨ j = 3 ∨ j = 6) := by omega
    rw [ite_eq_right hnot]
  constructor
  · intro hj hj7 hlong hall hillegal
    unfold b32PadCheck
    rw [ite_eq_right (by omega : ¬ j < 2)]
    rw [ite_eq_right (by omega : ¬ rest.length + j < 7)]
    rw [b32PadScanBad_none_of_all_pad padByte rest (7 - j) hall]
    have hil : j = 1 ∨ j = 3 ∨ j = 6 := by omega
    rw [ite_eq_left hil]
  · intro hj hj6 hlong bad tl hrest hbad htl
    rw [hrest] at hlong
    have hlong' : (bad :: tl).length + j ≥ 7 := hlong
    have hneed : 7 - j = (7 - j - 1) + 1 := by omega
    have hscan : b32PadScanBad padByte (bad :: tl) (7 - j) = some 0 := by
      rw [hneed]
      exact b32PadScanBad_first_bad padByte bad tl (7 - j - 1) hbad htl
    rw [hrest]
    unfold b32PadCheck
    rw [ite_eq_right (by omega : ¬ j < 2)]
    rw [ite_eq_right (by omega : ¬ (bad :: tl).length + j < 7)]
    rw [hscan]
    simp

/-! ## 3. `stdlib/core/data/lists.x` — split/pop/replace/sum/min-max/predicate-search/compare helpers -/

def listGetAt {α : Type} : List α → Nat → Option α
  | [], _ => none
  | x :: _, 0 => some x
  | _ :: xs, i + 1 => listGetAt xs i

def listSplitAt {α : Type} (l : List α) (k : Nat) : List α × List α :=
  (l.take k, l.drop k)

theorem lists_split_at_spec {α : Type} (l : List α) (k : Nat) :
    (listSplitAt l k).1.length ≤ l.length ∧
    (listSplitAt l k).1 ++ (listSplitAt l k).2 = l ∧
    (k ≤ l.length → (listSplitAt l k).1.length = k ∧
      (listSplitAt l k).2.length = l.length - k) := by
  unfold listSplitAt
  constructor
  · rw [List.length_take]; exact Nat.min_le_right k l.length
  constructor
  · exact List.take_append_drop k l
  · intro hk
    constructor
    · rw [List.length_take, Nat.min_eq_left hk]
    · rw [List.length_drop]

def listSplitFirst {α : Type} : List α → Option (α × List α)
  | [] => none
  | x :: xs => some (x, xs)

theorem lists_split_first_spec {α : Type} (l : List α) :
    (l = [] ↔ listSplitFirst l = none) ∧
    (∀ x xs, listSplitFirst l = some (x, xs) → l = x :: xs ∧ xs.length + 1 = l.length) := by
  cases l with
  | nil => simp [listSplitFirst]
  | cons x xs =>
      constructor
      · constructor
        · intro h; cases h
        · intro h; cases h
      · intro y ys h
        simp only [listSplitFirst, Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨rfl, rfl⟩
        exact ⟨rfl, by simp⟩

def listPopLast {α : Type} (l : List α) : Option (List α × α) :=
  match l.getLast? with
  | some v => some (l.dropLast, v)
  | none => none

def listSplitLast {α : Type} (l : List α) : Option (α × List α) :=
  match l.getLast? with
  | some v => some (v, l.dropLast)
  | none => none

private theorem listPopLast_laws {α : Type} (l : List α) :
    (listPopLast l = none ↔ l = []) ∧
    (∀ (pre : List α) (v : α), listPopLast (pre ++ [v]) = some (pre, v)) ∧
    (∀ (pre : List α) (x : α), listPopLast l = some (pre, x) → l = pre ++ [x]) := by
  constructor
  · unfold listPopLast
    cases hl : l.getLast? with
    | none =>
        constructor
        · intro _; exact List.getLast?_eq_none_iff.mp hl
        · intro h; subst h; rfl
    | some v =>
        constructor
        · intro h; cases h
        · intro h; subst h; simp at hl
  constructor
  · intro pre v
    unfold listPopLast
    rw [List.getLast?_append]
    simp only [List.getLast?_singleton, Option.or]
    rw [List.dropLast_concat]
  · intro pre x h
    unfold listPopLast at h
    cases hl : l.getLast? with
    | none => rw [hl] at h; cases h
    | some w =>
        rw [hl] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨hpre, hw⟩
        subst hw
        obtain ⟨ys, hys⟩ := List.getLast?_eq_some_iff.mp hl
        rw [hys] at hpre
        rw [List.dropLast_concat] at hpre
        rw [hys, ← hpre]

theorem lists_split_last_spec {α : Type} (l : List α) :
    (l = [] ↔ listSplitLast l = none) ∧
    (∀ v pre, listSplitLast l = some (v, pre) →
      l = pre ++ [v] ∧ pre.length + 1 = l.length) := by
  constructor
  · constructor
    · intro h; rw [h]; simp [listSplitLast]
    · intro h
      unfold listSplitLast at h
      cases hl : l.getLast? with
      | none => exact List.getLast?_eq_none_iff.mp hl
      | some w => rw [hl] at h; cases h
  · intro v pre h
    unfold listSplitLast at h
    cases hl : l.getLast? with
    | none => rw [hl] at h; cases h
    | some w =>
        rw [hl] at h
        simp only [Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨rfl, rfl⟩
        obtain ⟨ys, hys⟩ := List.getLast?_eq_some_iff.mp hl
        have hdrop : l.dropLast = ys := by rw [hys]; exact List.dropLast_concat
        refine ⟨?_, ?_⟩
        · rw [hdrop, hys]
        · rw [hdrop, hys]; simp

def listPush {α : Type} (l : List α) (v : α) : List α := l ++ [v]

theorem lists_pop_push_spec {α : Type} (l : List α) (v : α) :
    listPopLast (listPush l v) = some (l, v) ∧
    (listPopLast l = none ↔ l = []) ∧
    (∀ pre x, listPopLast l = some (pre, x) → listPush pre x = l) := by
  constructor
  · exact (listPopLast_laws l).2.1 l v
  constructor
  · exact (listPopLast_laws l).1
  · intro pre x h
    exact ((listPopLast_laws l).2.2 pre x h).symm

def listReplace {α : Type} (l : List α) (start end_ : Nat) (repl : List α) : List α :=
  l.take start ++ repl ++ l.drop end_

theorem lists_replace_spec {α : Type} (l : List α) (start end_ : Nat) (repl : List α)
    (h1 : start ≤ end_) (h2 : end_ ≤ l.length) :
    (listReplace l start end_ repl).length =
      start + repl.length + (l.length - end_) ∧
    (∀ x, x ∈ listReplace l start end_ repl ↔
      x ∈ l.take start ∨ x ∈ repl ∨ x ∈ l.drop end_) ∧
    (listReplace l 0 l.length repl = repl) := by
  unfold listReplace
  constructor
  · rw [List.length_append, List.length_append, List.length_take, List.length_drop]
    rw [Nat.min_eq_left (by omega : start ≤ l.length)]
  constructor
  · intro x
    simp only [List.mem_append, or_assoc]
  · simp

def listSumInts : List Int → Int
  | [] => 0
  | x :: xs => x + listSumInts xs

theorem lists_sum_integers_laws (l m : List Int) :
    listSumInts [] = 0 ∧
    (∀ x xs, listSumInts (x :: xs) = x + listSumInts xs) ∧
    listSumInts (l ++ m) = listSumInts l + listSumInts m := by
  constructor
  · rfl
  constructor
  · intro x xs; rfl
  · induction l with
    | nil => simp [listSumInts]
    | cons x xs ih => simp [listSumInts, ih]; omega

def optMinNat (a b : Nat) : Nat := if a ≤ b then a else b

def optMaxNat (a b : Nat) : Nat := if a ≤ b then b else a

def listMinNat : List Nat → Option Nat
  | [] => none
  | x :: xs => some (xs.foldl optMinNat x)

def listMaxNat : List Nat → Option Nat
  | [] => none
  | x :: xs => some (xs.foldl optMaxNat x)

private theorem optMinMaxNat_laws (a b : Nat) :
    optMinNat a b ≤ a ∧ optMinNat a b ≤ b ∧
    (optMinNat a b = a ∨ optMinNat a b = b) ∧
    a ≤ optMaxNat a b ∧ b ≤ optMaxNat a b ∧
    (optMaxNat a b = a ∨ optMaxNat a b = b) := by
  unfold optMinNat optMaxNat
  by_cases h : a ≤ b
  · rw [ite_eq_left h, ite_eq_left h]
    exact ⟨Nat.le_refl a, h, Or.inl rfl, h, Nat.le_refl b, Or.inr rfl⟩
  · rw [ite_eq_right h, ite_eq_right h]
    exact ⟨by omega, Nat.le_refl b, Or.inr rfl, Nat.le_refl a, by omega, Or.inl rfl⟩

private theorem foldl_optMinMax_spec (a : Nat) (xs : List Nat) :
    ((xs.foldl optMinNat a) ≤ a ∧
     (∀ y, y ∈ xs → (xs.foldl optMinNat a) ≤ y) ∧
     ((xs.foldl optMinNat a) = a ∨ (xs.foldl optMinNat a) ∈ xs)) ∧
    (a ≤ (xs.foldl optMaxNat a) ∧
     (∀ y, y ∈ xs → y ≤ (xs.foldl optMaxNat a)) ∧
     ((xs.foldl optMaxNat a) = a ∨ (xs.foldl optMaxNat a) ∈ xs)) := by
  induction xs generalizing a with
  | nil => simp [List.foldl]
  | cons head tail ih =>
      simp only [List.foldl_cons]
      obtain ⟨hle, hall, hmem⟩ := (ih (optMinNat a head)).1
      obtain ⟨hge, hallmax, hmemmax⟩ := (ih (optMaxNat a head)).2
      constructor
      · refine ⟨Nat.le_trans hle (optMinMaxNat_laws a head).1, ?_, ?_⟩
        · intro z hz
          simp only [List.mem_cons] at hz
          rcases hz with hz | hz
          · rw [hz]
            exact Nat.le_trans hle (optMinMaxNat_laws a head).2.1
          · exact hall z hz
        · rcases hmem with heq | hin
          · rcases (optMinMaxNat_laws a head).2.2.1 with ha | hh
            · left; rw [heq, ha]
            · right; rw [heq, hh]; simp
          · right; simp [hin]
      · refine ⟨Nat.le_trans (optMinMaxNat_laws a head).2.2.2.1 hge, ?_, ?_⟩
        · intro z hz
          simp only [List.mem_cons] at hz
          rcases hz with hz | hz
          · rw [hz]
            exact Nat.le_trans (optMinMaxNat_laws a head).2.2.2.2.1 hge
          · exact hallmax z hz
        · rcases hmemmax with heq | hin
          · rcases (optMinMaxNat_laws a head).2.2.2.2.2 with ha | hh
            · left; rw [heq, ha]
            · right; rw [heq, hh]; simp
          · right; simp [hin]

theorem lists_min_max_integers_spec (l : List Nat) (x y : Nat) :
    (listMinNat l = none ↔ l = []) ∧
    (listMaxNat l = none ↔ l = []) ∧
    (listMinNat l = some x → x ∈ l ∧ ∀ z ∈ l, x ≤ z) ∧
    (listMaxNat l = some y → y ∈ l ∧ ∀ z ∈ l, y ≥ z) ∧
    (l ≠ [] → ∃ m, listMinNat l = some m) ∧
    (l ≠ [] → ∃ m, listMaxNat l = some m) := by
  cases l with
  | nil =>
      simp [listMinNat, listMaxNat]
  | cons a rest =>
      have hmin := (foldl_optMinMax_spec a rest).1
      have hmax := (foldl_optMinMax_spec a rest).2
      refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
      · constructor; intro h; cases h; intro h; cases h
      · constructor; intro h; cases h; intro h; cases h
      · intro hx
        simp only [listMinNat, Option.some.injEq] at hx
        subst hx
        refine ⟨?_, ?_⟩
        · rcases hmin.2.2 with heq | hin
          · rw [heq]; exact List.mem_cons_self ..
          · exact List.mem_cons_of_mem a hin
        · intro z hz
          simp only [List.mem_cons] at hz
          rcases hz with rfl | hz
          · exact hmin.1
          · exact hmin.2.1 z hz
      · intro hy
        simp only [listMaxNat, Option.some.injEq] at hy
        subst hy
        refine ⟨?_, ?_⟩
        · rcases hmax.2.2 with heq | hin
          · rw [heq]; exact List.mem_cons_self ..
          · exact List.mem_cons_of_mem a hin
        · intro z hz
          simp only [List.mem_cons] at hz
          rcases hz with rfl | hz
          · exact hmax.1
          · exact hmax.2.1 z hz
      · intro hne
        exact ⟨rest.foldl optMinNat a, rfl⟩
      · intro hne
        exact ⟨rest.foldl optMaxNat a, rfl⟩

def listContainsFunc {α : Type} (p : α → Bool) (l : List α) : Bool :=
  l.any p

def listIndexFuncAux {α : Type} (p : α → Bool) (idx : Nat) : List α → Option Nat
  | [] => none
  | x :: xs =>
      if p x = true then some idx else listIndexFuncAux p (idx + 1) xs

def listIndexFunc {α : Type} (p : α → Bool) (l : List α) : Option Nat :=
  listIndexFuncAux p 0 l

private theorem listIndexFuncAux_spec {α : Type} (p : α → Bool) (idx : Nat) (l : List α) :
    (listIndexFuncAux p idx l = none ↔ ∀ x ∈ l, p x = false) ∧
    (∀ i, listIndexFuncAux p idx l = some i →
      idx ≤ i ∧ i < idx + l.length ∧
      ∃ x, listGetAt l (i - idx) = some x ∧ p x = true) := by
  induction l generalizing idx with
  | nil =>
      constructor
      · simp [listIndexFuncAux]
      · intro i h; simp [listIndexFuncAux] at h
  | cons x xs ih =>
      have hstep : listIndexFuncAux p idx (x :: xs) =
          (if p x = true then some idx else listIndexFuncAux p (idx + 1) xs) := rfl
      rw [hstep]
      by_cases hpx : p x = true
      · rw [ite_eq_left hpx]
        constructor
        · constructor
          · intro h; cases h
          · intro hall; exact absurd hpx (by simpa using hall x (List.mem_cons_self ..))
        · intro i hi
          injection hi with hi'
          subst hi'
          refine ⟨Nat.le_refl idx, by simp, x, ?_, hpx⟩
          simp [listGetAt]
      · rw [ite_eq_right hpx]
        obtain ⟨ihnone, ihsome⟩ := ih (idx + 1)
        have hpxfalse : p x = false := by
          cases h : p x with
          | false => rfl
          | true => exact absurd h hpx
        constructor
        · constructor
          · intro h z hz
            simp only [List.mem_cons] at hz
            rcases hz with rfl | hz
            · exact hpxfalse
            · exact ihnone.mp h z hz
          · intro hall
            exact ihnone.mpr (fun z hz => hall z (List.mem_cons_of_mem x hz))
        · intro i hi
          obtain ⟨hle, hlt, z, hget, hz⟩ := ihsome i hi
          refine ⟨by omega, by simp; omega, z, ?_, hz⟩
          rw [show i - idx = (i - (idx + 1)) + 1 by omega]
          change listGetAt xs (i - (idx + 1)) = some z
          exact hget

theorem lists_contains_index_func_spec {α : Type} (p : α → Bool) (l : List α) :
    (listContainsFunc p l = true ↔ ∃ x ∈ l, p x = true) ∧
    (listIndexFunc p l = none ↔ ∀ x ∈ l, p x = false) ∧
    (∀ i, listIndexFunc p l = some i →
      i < l.length ∧ ∃ x, listGetAt l i = some x ∧ p x = true) := by
  constructor
  · unfold listContainsFunc
    exact List.any_eq_true
  constructor
  · unfold listIndexFunc
    exact (listIndexFuncAux_spec p 0 l).1
  · intro i hi
    unfold listIndexFunc at hi
    obtain ⟨hle, hlt, x, hget, hpx⟩ := (listIndexFuncAux_spec p 0 l).2 i hi
    simp only [Nat.zero_add, Nat.sub_zero] at hget hlt
    exact ⟨hlt, x, hget, hpx⟩

def listCmpInts : List Int → List Int → Int
  | [], [] => 0
  | [], _ :: _ => -1
  | _ :: _, [] => 1
  | a :: as, b :: bs =>
      if a < b then -1 else if a > b then 1 else listCmpInts as bs

theorem lists_compare_integers_spec (a b : List Int) :
    (listCmpInts a a = 0) ∧
    (listCmpInts a b = 0 ↔ a = b) := by
  constructor
  · induction a with
    | nil => rfl
    | cons x xs ih =>
        simp only [listCmpInts]
        have h1 : ¬ x < x := by omega
        have h2 : ¬ x > x := by omega
        rw [ite_eq_right h1, ite_eq_right h2]
        exact ih
  · induction a generalizing b with
    | nil =>
        cases b with
        | nil => simp [listCmpInts]
        | cons y ys => simp [listCmpInts]
    | cons x xs ih =>
        cases b with
        | nil => simp [listCmpInts]
        | cons y ys =>
            simp only [listCmpInts]
            by_cases hlt : x < y
            · rw [ite_eq_left hlt]
              constructor
              · intro h; cases h
              · intro heq; cases heq; omega
            · rw [ite_eq_right hlt]
              by_cases hgt : x > y
              · rw [ite_eq_left hgt]
                constructor
                · intro h; cases h
                · intro heq; cases heq; omega
              · rw [ite_eq_right hgt]
                have hxy : x = y := by omega
                subst hxy
                rw [ih ys]
                constructor
                · intro h; rw [h]
                · intro h; cases h; rfl

def listPopFirst {α : Type} : List α → Option (α × List α)
  | [] => none
  | x :: xs => some (x, xs)

def listPopIfLast {α : Type} (p : α → Bool) (l : List α) : Option (List α × α) :=
  match listPopLast l with
  | none => none
  | some (pre, v) => if p v = true then some (pre, v) else none

theorem lists_pop_first_last_if_spec {α : Type} (p : α → Bool) (l : List α) :
    (l = [] ↔ listPopFirst l = none) ∧
    (∀ x xs, listPopFirst l = some (x, xs) → l = x :: xs) ∧
    (∀ pre v, listPopIfLast p l = some (pre, v) →
      l = pre ++ [v] ∧ p v = true) ∧
    (∀ pre v, l = pre ++ [v] → p v = true → listPopIfLast p l = some (pre, v)) ∧
    (∀ pre v, l = pre ++ [v] → p v = false → listPopIfLast p l = none) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · cases l <;> simp [listPopFirst]
  · intro x xs h
    cases l with
    | nil => simp [listPopFirst] at h
    | cons y ys =>
        simp only [listPopFirst, Option.some.injEq, Prod.mk.injEq] at h
        rcases h with ⟨rfl, rfl⟩; rfl
  · intro pre v h
    unfold listPopIfLast at h
    cases hp : listPopLast l with
    | none => rw [hp] at h; cases h
    | some q =>
        rcases q with ⟨pre', w⟩
        rw [hp] at h
        dsimp only at h
        by_cases hpv : p w = true
        · rw [ite_eq_left hpv] at h
          simp only [Option.some.injEq, Prod.mk.injEq] at h
          rcases h with ⟨rfl, rfl⟩
          -- use append relation from popLast value via push spec
          have hpush : listPush pre' w = l := by
            have := lists_pop_push_spec l w
            exact this.2.2 pre' w hp
          refine ⟨hpush.symm, hpv⟩
        · rw [ite_eq_right hpv] at h; cases h
  · intro pre v hl hpv
    unfold listPopIfLast
    rw [hl, (listPopLast_laws pre).2.1 pre v]
    dsimp only
    rw [ite_eq_left hpv]
  · intro pre v hl hpv
    unfold listPopIfLast
    rw [hl, (listPopLast_laws pre).2.1 pre v]
    dsimp only
    have hnot : ¬ (p v = true) := by rw [hpv]; decide
    rw [ite_eq_right hnot]

/-! ## 4. `stdlib/core/algorithms/sort.x` — NaN comparator, sorted check, NaN suffix and binary-search soundness -/

inductive FloatSortVal where
  | nan
  | finite (x : Int)
  deriving DecidableEq

def sortFloatLess : FloatSortVal → FloatSortVal → Bool
  | .nan, _ => false
  | .finite _, .nan => true
  | .finite a, .finite b => decide (a < b)

theorem sort_float_less_contract :
    (∀ a, sortFloatLess .nan a = false) ∧
    (∀ x, sortFloatLess (.finite x) .nan = true) ∧
    (∀ x y, sortFloatLess (.finite x) (.finite y) = true ↔ x < y) ∧
    (∀ a, sortFloatLess a a = false) ∧
    (∀ a b, sortFloatLess a b = true → sortFloatLess b a = false) ∧
    (∀ a b c, sortFloatLess a b = true → sortFloatLess b c = true →
      sortFloatLess a c = true) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro a; cases a <;> simp [sortFloatLess]
  · intro x; simp [sortFloatLess]
  · intro x y; simp [sortFloatLess, decide_eq_true_eq]
  · intro a; cases a with
    | nan => simp [sortFloatLess]
    | finite x =>
        have hx : ¬ x < x := by omega
        simp [sortFloatLess, hx]
  · intro a b h
    cases a with
    | nan => simp [sortFloatLess] at h
    | finite x =>
        cases b with
        | nan => simp [sortFloatLess]
        | finite y =>
            simp [sortFloatLess, decide_eq_true_eq] at h ⊢
            omega
  · intro a b c hab hbc
    cases a with
    | nan => simp [sortFloatLess] at hab
    | finite x =>
        cases b with
        | nan => simp [sortFloatLess] at hbc
        | finite y =>
            cases c with
            | nan => simp [sortFloatLess]
            | finite z =>
                simp [sortFloatLess, decide_eq_true_eq] at hab hbc ⊢
                omega

def AdjSorted {α : Type} (lt : α → α → Bool) : List α → Prop
  | [] => True
  | x :: rest =>
      match rest with
      | [] => True
      | y :: _more => lt y x = false ∧ AdjSorted lt rest

def isSortedBy {α : Type} (lt : α → α → Bool) : List α → Bool
  | [] => true
  | [_] => true
  | x :: y :: rest => (!lt y x) && isSortedBy lt (y :: rest)

theorem is_sorted_by_spec {α : Type} (lt : α → α → Bool) (l : List α) :
    isSortedBy lt l = true ↔ AdjSorted lt l := by
  induction l with
  | nil => simp [isSortedBy, AdjSorted]
  | cons x xs ih =>
      cases xs with
      | nil => simp [isSortedBy, AdjSorted]
      | cons y ys =>
          cases h : lt y x with
          | false =>
              simp [isSortedBy, AdjSorted, h, ih]
          | true =>
              simp [isSortedBy, AdjSorted, h]

theorem sorted_float_nan_suffix (pre suf : List FloatSortVal) (x : FloatSortVal)
    (h : AdjSorted sortFloatLess (pre ++ FloatSortVal.nan :: x :: suf)) : x = FloatSortVal.nan := by
  have hadj : ∀ (pre : List FloatSortVal) (a b : FloatSortVal) (suf : List FloatSortVal),
      AdjSorted sortFloatLess (pre ++ a :: b :: suf) → sortFloatLess b a = false := by
    intro pre
    induction pre with
    | nil =>
        intro a b suf h
        simp only [List.nil_append, AdjSorted] at h
        exact h.1
    | cons c cs ih =>
        intro a b suf h
        cases cs with
        | nil =>
            simp only [List.cons_append, List.nil_append, AdjSorted] at h
            have htail : AdjSorted sortFloatLess (a :: b :: suf) := h.2
            simp only [AdjSorted] at htail
            exact htail.1
        | cons d ds =>
            have hrw : (c :: d :: ds) ++ a :: b :: suf = c :: d :: (ds ++ a :: b :: suf) := rfl
            rw [hrw] at h
            simp only [AdjSorted] at h
            exact ih a b suf h.2
  have hf := hadj pre FloatSortVal.nan x suf h
  cases x with
  | nan => rfl
  | finite n => simp [sortFloatLess] at hf

def bsearchGo {α : Type} (items : List α) (compare : α → Int) :
    Nat → Nat → Nat → Option Nat
  | 0, _, _ => none
  | fuel + 1, low, high =>
      if low < high then
        let mid := low + (high - low) / 2
        match items[mid]? with
        | none => none
        | some x =>
            let ord := compare x
            if ord < 0 then bsearchGo items compare fuel (mid + 1) high
            else if ord > 0 then bsearchGo items compare fuel low mid
            else some mid
      else none

def sortBinarySearchBy {α : Type} (items : List α) (compare : α → Int) : Option Nat :=
  bsearchGo items compare (items.length + 1) 0 items.length

private theorem bsearchGo_sound {α : Type} (items : List α) (compare : α → Int) :
    ∀ (fuel low high i : Nat), high ≤ items.length →
      bsearchGo items compare fuel low high = some i →
      i < items.length ∧ ∃ x, items[i]? = some x ∧ compare x = 0 := by
  intro fuel
  induction fuel with
  | zero =>
      intro low high i hhi h
      simp [bsearchGo] at h
  | succ f ih =>
      intro low high i hhi h
      by_cases hlt : low < high
      · rw [show bsearchGo items compare (f + 1) low high =
            (if low < high then
               let mid := low + (high - low) / 2
               match items[mid]? with
               | none => none
               | some x =>
                   let ord := compare x
                   if ord < 0 then bsearchGo items compare f (mid + 1) high
                   else if ord > 0 then bsearchGo items compare f low mid
                   else some mid
             else none) from rfl] at h
        rw [ite_eq_left hlt] at h
        dsimp only at h
        have hmid : low ≤ low + (high - low) / 2 ∧ low + (high - low) / 2 < high := by
          have hsub : 0 < high - low := by omega
          have hdiv : (high - low) / 2 < high - low := Nat.div_lt_self hsub (by decide)
          omega
        cases hget : items[low + (high - low) / 2]? with
        | none => rw [hget] at h; cases h
        | some x =>
            rw [hget] at h
            dsimp only at h
            by_cases hneg : compare x < 0
            · rw [ite_eq_left hneg] at h
              exact ih (low + (high - low) / 2 + 1) high i hhi h
            · rw [ite_eq_right hneg] at h
              by_cases hpos : compare x > 0
              · rw [ite_eq_left hpos] at h
                exact ih low (low + (high - low) / 2) i (by omega) h
              · rw [ite_eq_right hpos] at h
                injection h with hi'
                subst hi'
                refine ⟨by omega, x, hget, ?_⟩
                omega
      · rw [show bsearchGo items compare (f + 1) low high = none from by
            simp only [bsearchGo]
            rw [ite_eq_right hlt]] at h
        cases h

theorem sort_binary_search_by_sound {α : Type} (items : List α) (compare : α → Int) :
    (sortBinarySearchBy items compare = none ∨
      ∃ i, sortBinarySearchBy items compare = some i) ∧
    (∀ i, sortBinarySearchBy items compare = some i →
      i < items.length ∧ ∃ x, items[i]? = some x ∧ compare x = 0) ∧
    (∀ (compare : Int → Int), sortBinarySearchBy ([] : List Int) compare = none) ∧
    sortBinarySearchBy [5] (fun x => if x < 5 then -1 else if x > 5 then 1 else 0) = some 0 ∧
    sortBinarySearchBy [3, 5, 7] (fun x => if x < 5 then -1 else if x > 5 then 1 else 0) = some 1 := by
  constructor
  · cases h : sortBinarySearchBy items compare with
    | none => exact Or.inl rfl
    | some i => exact Or.inr ⟨i, rfl⟩
  constructor
  · intro i hi
    exact bsearchGo_sound items compare (items.length + 1) 0 items.length i
      (Nat.le_refl _) hi
  constructor
  · intro compare; rfl
  · decide

end XDesign.Stdlib.CoreTextMoreB
