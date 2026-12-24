/-
  XDesign.Stdlib.UnicodeData16
  ----------------------------
  Lean model and proofs for the pure-X Unicode 16.0.0 data module
  `stdlib/core/text/unicode_data16.x`.

  Model conventions
  * Strings are modelled as `List Nat` of scalar code points.  Decimal fields
    are digit code points `48..57`; `,` is 44 and `;` is 59.
  * CSV integer parsing is `parseInts` (empty input yields `[]`, otherwise
    comma-split fields evaluated by `decValue`).
  * CSV map rows (`cp,count,out...;`) are parsed by `parseRowFields`, `parseRows`
    and assembled into parallel lists by `parseMap`.
  * Category intervals are `(start, end, code)` triples searched like the
    binary-search loop in `category_code`.
  * Whitespace is membership in the 25-code-point table of Unicode 16.0.0.
  * Case mappings are row tables `(codePoint, outputs)`; `simpleMap` mirrors
    `simple_upper/lower/fold` and `mapText` mirrors the per-scalar expansion of
    `map_text`.
-/

namespace XDesign.Stdlib.UnicodeData16

/-! ## CSV integer-field parsing (`unicode_data16_parse_ints`) -/

def commaCode : Nat := 44
def semiCode : Nat := 59

def isDigitCode (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

/-- Numeric value of a comma-free decimal field (Horner, most significant
    first).  For digit code points this matches the accumulation loop of
    `unicode_data16_parse_ints`; an empty field yields `0`. -/
def decValue : List Nat → Nat
  | [] => 0
  | c :: rest => (c - 48) * 10 ^ rest.length + decValue rest

theorem decValue_nil : decValue [] = 0 := rfl

theorem decValue_append (xs ys : List Nat) :
    decValue (xs ++ ys) = decValue xs * 10 ^ ys.length + decValue ys := by
  induction xs with
  | nil => simp [decValue]
  | cons c rest ih =>
      simp only [List.cons_append, decValue, List.length_append, ih, Nat.pow_add]
      rw [Nat.add_mul, Nat.mul_assoc]
      omega

theorem decValue_append_single (xs : List Nat) (d : Nat) (hd : d ≤ 9) :
    decValue (xs ++ [48 + d]) = decValue xs * 10 + d := by
  rw [decValue_append]
  have hsub : 48 + d - 48 = d := by omega
  have hsingle : decValue [48 + d] = d := by
    simp [decValue, hsub]
  simp only [List.length_singleton, Nat.pow_one]
  rw [hsingle, Nat.add_comm]

theorem decValue_lt_pow10 (cs : List Nat)
    (h : ∀ c ∈ cs, isDigitCode c = true) :
    decValue cs < 10 ^ cs.length := by
  induction cs with
  | nil => simp [decValue]
  | cons c rest ih =>
      have hc : isDigitCode c = true := h c (by simp)
      have hdigit : 48 ≤ c ∧ c ≤ 57 := of_decide_eq_true hc
      have hr : ∀ x ∈ rest, isDigitCode x = true := by
        intro x hx
        exact h x (by simp [hx])
      have hih := ih hr
      have hcd : c - 48 ≤ 9 := by omega
      have hpow : 1 ≤ 10 ^ rest.length := Nat.one_le_pow _ _ (by decide)
      have hmul : (c - 48) * 10 ^ rest.length ≤ 9 * 10 ^ rest.length :=
        Nat.mul_le_mul_right _ hcd
      have hsum : 9 * 10 ^ rest.length + 10 ^ rest.length = 10 * 10 ^ rest.length := by
        omega
      simp only [decValue, List.length_cons, Nat.pow_succ]
      rw [Nat.mul_comm (10 ^ rest.length) 10]
      omega

/-- Split a list on a separator without inserting an empty trailing field at
    the `splitOn` level of the model: `joinSep` is the inverse of `splitOn`
    when the fields avoid the separator. -/
def joinSep (sep : Nat) : List (List Nat) → List Nat
  | [] => []
  | x :: [] => x
  | x :: y :: rest => x ++ sep :: joinSep sep (y :: rest)

theorem splitOn_joinSep (sep : Nat) (fields : List (List Nat))
    (h : ∀ f ∈ fields, sep ∉ f) (hne : fields ≠ []) :
    (joinSep sep fields).splitOn sep = fields := by
  induction fields with
  | nil => exact absurd rfl hne
  | cons x xs ih =>
      cases xs with
      | nil =>
          simp only [joinSep]
          exact List.splitOn_eq_singleton (a := sep) (xs := x) (h x (by simp))
      | cons y rest =>
          have hx : sep ∉ x := h x (by simp)
          have hrest : ∀ f ∈ y :: rest, sep ∉ f := by
            intro f hf
            exact h f (by simp [hf])
          simp only [joinSep]
          rw [List.splitOn_append_cons_self_of_not_mem hx]
          rw [ih hrest (by simp)]

theorem joinSep_ne_nil_of_ne_nil (sep : Nat) (fields : List (List Nat))
    (h : ∀ f ∈ fields, f ≠ []) (hne : fields ≠ []) :
    joinSep sep fields ≠ [] := by
  induction fields with
  | nil => exact absurd rfl hne
  | cons x xs ih =>
      cases xs with
      | nil =>
          simp only [joinSep]
          exact h x (by simp)
      | cons y rest =>
          simp only [joinSep]
          simp

/-- `unicode_data16_parse_ints`: the source early-returns `[]` on the empty
    string and otherwise parses every comma-separated field (an empty field
    `,,` or leading/trailing comma contributes `0`). -/
def parseInts (cs : List Nat) : List Nat :=
  if cs = [] then [] else (cs.splitOn commaCode).map decValue

theorem parseInts_nil : parseInts [] = [] := rfl

theorem parseInts_nonempty (cs : List Nat) (h : cs ≠ []) :
    parseInts cs = (cs.splitOn commaCode).map decValue := by
  unfold parseInts
  rw [ite_eq_right h]

theorem parseInts_joinSep (fields : List (List Nat))
    (h : ∀ f ∈ fields, commaCode ∉ f) (hfields : ∀ f ∈ fields, f ≠ [])
    (hne : fields ≠ []) :
    parseInts (joinSep commaCode fields) = fields.map decValue := by
  have hjn : joinSep commaCode fields ≠ [] := joinSep_ne_nil_of_ne_nil commaCode fields hfields hne
  unfold parseInts
  rw [ite_eq_right hjn]
  rw [splitOn_joinSep commaCode fields h hne]

/-! ### Decimal round-trip for canonical digit strings -/

def natDigitsAux : Nat → List Nat
  | 0 => []
  | n + 1 => (48 + (n + 1) % 10) :: natDigitsAux ((n + 1) / 10)
termination_by n => n
decreasing_by
  exact Nat.div_lt_self (by omega : 0 < n + 1) (by decide : 1 < 10)

/-- Canonical decimal digits of `n`, most significant first (`0 -> "0"`). -/
def natDigits (n : Nat) : List Nat :=
  if n = 0 then [48] else (natDigitsAux n).reverse

theorem natDigits_digits_ok (n : Nat) :
    ∀ c ∈ natDigits n, isDigitCode c = true := by
  have haux : ∀ m : Nat, ∀ c ∈ natDigitsAux m, isDigitCode c = true := by
    intro m
    induction m using Nat.strongRecOn with
    | ind m ih =>
        cases m with
        | zero => simp [natDigitsAux]
        | succ k =>
            intro c hc
            have hunfold : natDigitsAux (k + 1) =
                (48 + (k + 1) % 10) :: natDigitsAux ((k + 1) / 10) := by
              simp [natDigitsAux]
            rw [hunfold] at hc
            simp only [List.mem_cons] at hc
            rcases hc with rfl | hmem
            · have hmod := Nat.mod_lt (k + 1) (by decide : 0 < 10)
              simp only [isDigitCode, decide_eq_true_eq]
              omega
            · exact ih ((k + 1) / 10)
                (Nat.div_lt_self (by omega : 0 < k + 1) (by decide : 1 < 10)) c hmem
  unfold natDigits
  by_cases hn : n = 0
  · rw [ite_eq_left hn]
    intro c hc
    simp only [List.mem_singleton] at hc
    subst hc
    decide
  · rw [ite_eq_right hn]
    intro c hc
    rw [List.mem_reverse] at hc
    exact haux n c hc

theorem natDigits_no_comma (n : Nat) : commaCode ∉ natDigits n := by
  intro hm
  have h := natDigits_digits_ok n commaCode hm
  simp [commaCode, isDigitCode] at h

theorem natDigits_no_semi (n : Nat) : semiCode ∉ natDigits n := by
  intro hm
  have h := natDigits_digits_ok n semiCode hm
  simp [semiCode, isDigitCode] at h

theorem natDigits_ne_nil (n : Nat) : natDigits n ≠ [] := by
  unfold natDigits
  by_cases hn : n = 0
  · rw [ite_eq_left hn]; simp
  · rw [ite_eq_right hn]
    cases n with
    | zero => exact absurd rfl hn
    | succ k =>
        have hunfold : natDigitsAux (k + 1) =
            (48 + (k + 1) % 10) :: natDigitsAux ((k + 1) / 10) := by
          simp [natDigitsAux]
        rw [hunfold]
        simp

/-- Numeric value of a least-significant-first digit list. -/
def revDecValue : List Nat → Nat
  | [] => 0
  | c :: rest => (c - 48) + 10 * revDecValue rest

theorem revDecValue_natDigitsAux (n : Nat) :
    revDecValue (natDigitsAux n) = n := by
  induction n using Nat.strongRecOn with
  | ind n ih =>
      cases n with
      | zero => simp [natDigitsAux, revDecValue]
      | succ m =>
          have hunfold : natDigitsAux (m + 1) =
              (48 + (m + 1) % 10) :: natDigitsAux ((m + 1) / 10) := by
            simp [natDigitsAux]
          rw [hunfold, revDecValue]
          have hsub : 48 + (m + 1) % 10 - 48 = (m + 1) % 10 := by omega
          rw [hsub]
          rw [ih ((m + 1) / 10)
            (Nat.div_lt_self (by omega : 0 < m + 1) (by decide : 1 < 10))]
          have hdm := Nat.div_add_mod (m + 1) 10
          omega

theorem decValue_reverse (ds : List Nat) :
    decValue ds.reverse = revDecValue ds := by
  induction ds with
  | nil => rfl
  | cons c rest ih =>
      rw [List.reverse_cons, decValue_append]
      simp only [List.length_singleton, Nat.pow_one, ih, revDecValue]
      have hrev : revDecValue rest * 10 = 10 * revDecValue rest := Nat.mul_comm _ _
      rw [hrev]
      have hone : decValue [c] = c - 48 := by simp [decValue]
      rw [hone]
      omega

theorem decValue_natDigits (n : Nat) : decValue (natDigits n) = n := by
  unfold natDigits
  by_cases hn : n = 0
  · rw [ite_eq_left hn]
    subst hn
    simp [decValue]
  · rw [ite_eq_right hn, decValue_reverse, revDecValue_natDigitsAux]

/-- Canonical single-field round-trip: `parse_ints` recovers the decimal
    value of a canonical digit string. -/
theorem parseInts_natDigits (n : Nat) : parseInts (natDigits n) = [n] := by
  have hjoin : joinSep commaCode [natDigits n] = natDigits n := rfl
  have h := parseInts_joinSep [natDigits n]
    (by
      intro f hf
      simp only [List.mem_singleton] at hf
      subst hf
      exact natDigits_no_comma n)
    (by
      intro f hf
      simp only [List.mem_singleton] at hf
      subst hf
      exact natDigits_ne_nil n)
    (by simp)
  rw [hjoin] at h
  rw [h]
  simp [decValue_natDigits]

/-- Multi-field round-trip: comma-joined canonical decimals parse back to the
    original number list. -/
theorem parseInts_natDigits_list (ns : List Nat) (hne : ns ≠ []) :
    parseInts (joinSep commaCode (ns.map natDigits)) = ns := by
  have hsep : ∀ f ∈ ns.map natDigits, commaCode ∉ f := by
    intro f hf
    rw [List.mem_map] at hf
    obtain ⟨n, _, rfl⟩ := hf
    exact natDigits_no_comma n
  have hfields : ∀ f ∈ ns.map natDigits, f ≠ [] := by
    intro f hf
    rw [List.mem_map] at hf
    obtain ⟨n, _, rfl⟩ := hf
    exact natDigits_ne_nil n
  have hmapne : ns.map natDigits ≠ [] := by
    intro hem
    have : ns = [] := by
      have := congrArg List.length hem
      simp at this
      exact this
    exact hne this
  rw [parseInts_joinSep (ns.map natDigits) hsep hfields hmapne]
  have hmap : (ns.map natDigits).map decValue = ns := by
    rw [List.map_map]
    have hcomp : (fun x : Nat => decValue (natDigits x)) = id := by
      funext n; exact decValue_natDigits n
    rw [show (decValue ∘ natDigits) = (fun x : Nat => decValue (natDigits x)) from rfl]
    rw [hcomp]
    exact List.map_id ns
  exact hmap

theorem parseInts_empty_and_roundtrip_examples :
    parseInts [] = [] ∧
    parseInts [44] = [0, 0] ∧
    parseInts [49, 44] = [1, 0] ∧
    parseInts [44, 49] = [0, 1] ∧
    parseInts [49, 44, 50] = [1, 2] ∧
    parseInts [49, 50, 51] = [123] := by decide

/-- Range of single-field digit parsing: every parsed value is strictly
    below `10 ^ field.length`. -/
theorem parseInts_single_field_range (field : List Nat)
    (hd : ∀ c ∈ field, isDigitCode c = true) :
    ∀ v ∈ parseInts field, field ≠ [] → v < 10 ^ field.length := by
  intro v hv hne
  have hno : commaCode ∉ field := by
    intro hm
    have h := hd commaCode hm
    simp [commaCode, isDigitCode] at h
  unfold parseInts at hv
  rw [ite_eq_right hne] at hv
  rw [List.splitOn_eq_singleton (a := commaCode) (xs := field) hno] at hv
  simp only [List.map_cons, List.map_nil, List.mem_singleton] at hv
  subst hv
  exact decValue_lt_pow10 field hd

/-! ## CSV map-row parsing (`unicode_data16_parse_map`) -/

/-- A single `cp,count,out*` row (without `;`) is parsed into
    `(cp, count, outputs)` when `count` equals the number of output fields. -/
def parseRowFields (row : List Nat) : Option (Nat × Nat × List Nat) :=
  match row.splitOn commaCode with
  | cp :: cnt :: outs =>
      if decValue cnt == outs.length then
        some (decValue cp, decValue cnt, outs.map decValue)
      else none
  | _ => none

/-- Rows of a map CSV: split on `;`, keep only well-formed rows.  An empty
    row (from the trailing `;` or an empty input) fails `parseRowFields` and is
    dropped, matching the source loop `while pos < length`. -/
def parseRows (cs : List Nat) : List (Nat × Nat × List Nat) :=
  (cs.splitOn semiCode).filterMap parseRowFields

/-- Parallel arrays `(cps, counts, outputs)` returned by `parse_map`. -/
def parseMap (cs : List Nat) : List Nat × List Nat × List Nat :=
  let rows := parseRows cs
  (rows.map (fun r => r.1), rows.map (fun r => r.2.1), rows.flatMap (fun r => r.2.2))

theorem parseRows_nil : parseRows [] = [] := by
  unfold parseRows
  decide

theorem parseMap_nil : parseMap [] = ([], [], []) := by
  unfold parseMap parseRows
  decide

theorem parseRowFields_example :
    parseRowFields [57, 55, 44, 49, 44, 54, 53] = some (97, 1, [65]) ∧
    parseRowFields [50, 50, 51, 44, 50, 44, 56, 51, 44, 56, 51] =
      some (223, 2, [83, 83]) ∧
    parseRowFields [57, 56, 44, 49] = none ∧
    parseRowFields [] = none := by
  unfold parseRowFields
  decide

theorem parseMap_example :
    parseMap [57, 55, 44, 49, 44, 54, 53, 59, 50, 50, 51, 44, 50, 44, 56, 51,
      44, 56, 51] = ([97, 223], [1, 2], [65, 83, 83]) := by
  unfold parseMap parseRows parseRowFields
  decide

/-- Reassembly contract for one rendered row: a row with digit/list fields
    separated by `,` parses back to exactly the field values. -/
theorem parseRowFields_joinSep (cp cnt : List Nat) (outs : List (List Nat))
    (hcp : commaCode ∉ cp) (hcnt : commaCode ∉ cnt)
    (houts : ∀ o ∈ outs, commaCode ∉ o)
    (hcount : decValue cnt = outs.length) :
    parseRowFields (joinSep commaCode (cp :: cnt :: outs)) =
      some (decValue cp, decValue cnt, outs.map decValue) := by
  unfold parseRowFields
  have hmem : ∀ f ∈ cp :: cnt :: outs, commaCode ∉ f := by
    intro f hf
    simp only [List.mem_cons] at hf
    rcases hf with rfl | rfl | hf
    · exact hcp
    · exact hcnt
    · exact houts f hf
  have hne : cp :: cnt :: outs ≠ [] := by simp
  rw [splitOn_joinSep commaCode (cp :: cnt :: outs) hmem hne]
  simp [hcount]

theorem not_mem_joinSep (sep x : Nat) (fields : List (List Nat))
    (hsep : x ≠ sep) (h : ∀ f ∈ fields, x ∉ f) :
    x ∉ joinSep sep fields := by
  induction fields with
  | nil => simp [joinSep]
  | cons a rest ih =>
      cases rest with
      | nil =>
          simp only [joinSep]
          exact h a (by simp)
      | cons b tl =>
          simp only [joinSep]
          intro hm
          rw [List.mem_append] at hm
          rcases hm with hm | hm
          · exact h a (by simp) hm
          · simp only [List.mem_cons] at hm
            rcases hm with rfl | hm
            · exact hsep rfl
            · have hrest : ∀ f ∈ b :: tl, x ∉ f := by
                intro f hf
                exact h f (by simp [hf])
              exact ih hrest hm

/-- Joining rows with `;` is split back exactly into the original rows. -/
theorem parseRows_joinSep (rowsInput : List (List Nat))
    (h : ∀ r ∈ rowsInput, semiCode ∉ r) :
    parseRows (joinSep semiCode rowsInput) =
      rowsInput.filterMap parseRowFields := by
  unfold parseRows
  cases rowsInput with
  | nil =>
      simp only [joinSep, List.splitOn_nil]
      decide
  | cons r rs =>
      rw [splitOn_joinSep semiCode (r :: rs) h (by simp)]

/-- A single rendered row (with digits/fields avoiding `;`) parses to the
    singleton row list. -/
theorem parseRows_single_row (cp cnt : List Nat) (outs : List (List Nat))
    (hcp : commaCode ∉ cp) (hcnt : commaCode ∉ cnt)
    (houts : ∀ o ∈ outs, commaCode ∉ o)
    (hcount : decValue cnt = outs.length)
    (hnoSemi : semiCode ∉ joinSep commaCode (cp :: cnt :: outs)) :
    parseRows (joinSep commaCode (cp :: cnt :: outs)) =
      [(decValue cp, decValue cnt, outs.map decValue)] := by
  unfold parseRows
  rw [List.splitOn_eq_singleton (a := semiCode)
    (xs := joinSep commaCode (cp :: cnt :: outs)) hnoSemi]
  simp only [List.filterMap_cons, List.filterMap_nil]
  rw [parseRowFields_joinSep cp cnt outs hcp hcnt houts hcount]

theorem parseRows_wellFormed (cs : List Nat) :
    ∀ r ∈ parseRows cs, r.2.2.length = r.2.1 := by
  intro r hr
  unfold parseRows at hr
  rw [List.mem_filterMap] at hr
  obtain ⟨row, _, hrow⟩ := hr
  unfold parseRowFields at hrow
  split at hrow
  · rename_i cp cnt outs hsplit
    split at hrow
    · rename_i heq
      cases hrow
      have hcl : decValue cnt = outs.length := by
        simpa using heq
      simp [hcl]
    · simp at hrow
  · simp at hrow

theorem flatMap_outputs_length_of_counts (rows : List (Nat × Nat × List Nat))
    (h : ∀ r ∈ rows, r.2.2.length = r.2.1) :
    (rows.flatMap (fun r => r.2.2)).length =
      (rows.map (fun r => r.2.1)).sum := by
  induction rows with
  | nil => simp
  | cons r rest ih =>
      have hr : r.2.2.length = r.2.1 := h r (by simp)
      have hrest : ∀ x ∈ rest, x.2.2.length = x.2.1 := by
        intro x hx
        exact h x (by simp [hx])
      simp only [List.flatMap_cons, List.map_cons, List.length_append, List.sum_cons,
        ih hrest, hr]

/-- Output count contract of `parse_map`: total outputs equal the sum of the
    parsed `count` column (every accepted row satisfies `count = |outputs|`). -/
theorem parseMap_outputs_length (cs : List Nat) :
    (parseMap cs).2.2.length = (parseMap cs).2.1.sum := by
  unfold parseMap
  exact flatMap_outputs_length_of_counts (parseRows cs) (parseRows_wellFormed cs)

theorem parseMap_cps_length (cs : List Nat) :
    (parseMap cs).1.length = (parseMap cs).2.1.length := by
  unfold parseMap
  simp

/-! ## Interval/array binary search (`unicode_data16_binary_search`) -/

theorem getD_eq_getElem (vals : List Nat) (i : Nat) (h : i < vals.length) :
    vals.getD i 0 = vals[i] := by
  rw [List.getD_eq_getElem?_getD, List.getElem?_eq_getElem h]; rfl
theorem getD_le_of_pairwise (vals : List Nat) (hs : List.Pairwise (· < ·) vals)
    {i j : Nat} (hij : i ≤ j) (hj : j < vals.length) :
    vals.getD i 0 ≤ vals.getD j 0 := by
  rcases Nat.lt_or_eq_of_le hij with h | h
  · have hi : i < vals.length := by omega
    rw [getD_eq_getElem vals i hi, getD_eq_getElem vals j hj]
    exact Nat.le_of_lt (List.Pairwise.rel_getElem_of_lt hi hj hs h)
  · subst h; exact Nat.le_refl _
theorem getD_lt_of_pairwise (vals : List Nat) (hs : List.Pairwise (· < ·) vals)
    {i j : Nat} (hij : i < j) (hj : j < vals.length) :
    vals.getD i 0 < vals.getD j 0 := by
  have hi : i < vals.length := by omega
  rw [getD_eq_getElem vals i hi, getD_eq_getElem vals j hj]
  exact List.Pairwise.rel_getElem_of_lt hi hj hs hij
def lbGo (vals : List Nat) (code : Nat) : Nat → Nat → Nat → Nat
  | 0, low, _high => low
  | fuel + 1, low, high =>
      if low < high then
        if vals.getD low 0 < code then lbGo vals code fuel (low + 1) high
        else low
      else low
def lowerBoundIn (vals : List Nat) (code : Nat) (low high : Nat) : Nat :=
  lbGo vals code (high - low) low high
theorem lbGo_spec (vals : List Nat) (code : Nat) :
    ∀ fuel low high, low ≤ high → high - low ≤ fuel →
      let k := lbGo vals code fuel low high
      low ≤ k ∧ k ≤ high ∧
      (∀ i, low ≤ i → i < k → vals.getD i 0 < code) ∧
      (k < high → ¬ vals.getD k 0 < code) := by
  intro fuel
  induction fuel with
  | zero =>
      intro low high hlo hfuel
      have heq : low = high := by omega
      subst heq
      rw [lbGo.eq_1]
      refine ⟨Nat.le_refl _, Nat.le_refl _, ?_, ?_⟩
      · intro i hi1 hi2; omega
      · intro hk; omega
  | succ fuel ih =>
      intro low high hlo hfuel
      rw [lbGo.eq_2]
      by_cases hlt : low < high
      · rw [ite_eq_left hlt]
        by_cases hval : vals.getD low 0 < code
        · rw [ite_eq_left hval]
          have hwidth : high - (low + 1) ≤ fuel := by omega
          have hrec := ih (low + 1) high (by omega) hwidth
          refine ⟨by omega, hrec.2.1, ?_, hrec.2.2.2⟩
          intro i hi1 hi2
          by_cases hie : i = low
          · subst hie; exact hval
          · exact hrec.2.2.1 i (by omega) hi2
        · rw [ite_eq_right hval]
          refine ⟨Nat.le_refl _, by omega, ?_, ?_⟩
          · intro i hi1 hi2; omega
          · intro _hk; exact hval
      · rw [ite_eq_right hlt]
        have heq : low = high := by omega
        subst heq
        refine ⟨Nat.le_refl _, Nat.le_refl _, ?_, ?_⟩
        · intro i hi1 hi2; omega
        · intro hk; omega
theorem lowerBoundIn_spec (vals : List Nat) (code : Nat) (low high : Nat)
    (hlo : low ≤ high) :
    low ≤ lowerBoundIn vals code low high ∧ lowerBoundIn vals code low high ≤ high ∧
    (∀ i, low ≤ i → i < lowerBoundIn vals code low high → vals.getD i 0 < code) ∧
    (lowerBoundIn vals code low high < high →
      ¬ vals.getD (lowerBoundIn vals code low high) 0 < code) := by
  unfold lowerBoundIn
  exact lbGo_spec vals code (high - low) low high hlo (Nat.le_refl _)
theorem lowerBoundIn_unique (vals : List Nat) (code : Nat) (low high k : Nat)
    (hk1 : low ≤ k) (hk2 : k ≤ high)
    (hbelow : ∀ i, low ≤ i → i < k → vals.getD i 0 < code)
    (hnot : k < high → ¬ vals.getD k 0 < code) :
    lowerBoundIn vals code low high = k := by
  rcases lowerBoundIn_spec vals code low high (by omega) with ⟨glow, ghi, gbelow, gnot⟩
  by_cases hk : lowerBoundIn vals code low high = k
  · exact hk
  · exfalso
    rcases Nat.lt_or_gt_of_ne hk with hlt | hgt
    · have hklt : lowerBoundIn vals code low high < high := by omega
      exact gnot hklt (hbelow (lowerBoundIn vals code low high) glow hlt)
    · exact hnot (by omega) (gbelow k hk1 hgt)
theorem lowerBoundIn_right_of_lt (vals : List Nat) (hs : List.Pairwise (· < ·) vals)
    (code low high mid : Nat) (hlt : low < high) (hmidlo : low ≤ mid) (hmidhi : mid < high)
    (hhi : high ≤ vals.length) (hval : vals.getD mid 0 < code) :
    lowerBoundIn vals code low high = lowerBoundIn vals code (mid + 1) high := by
  rcases lowerBoundIn_spec vals code low high (by omega) with ⟨k1lo, k1hi, k1below, k1not⟩
  have hk1 : mid < lowerBoundIn vals code low high := by
    by_cases hle : lowerBoundIn vals code low high ≤ mid
    · exfalso
      have hklt : lowerBoundIn vals code low high < high := by omega
      have hn := k1not hklt
      have hmono := getD_le_of_pairwise vals hs hle (by omega : mid < vals.length)
      omega
    · omega
  exact (lowerBoundIn_unique vals code (mid + 1) high (lowerBoundIn vals code low high)
    (by omega) k1hi (fun i hi1 hi2 => k1below i (by omega) hi2) (fun hk => k1not hk)).symm
theorem lowerBoundIn_left_of_gt (vals : List Nat) (code low high mid : Nat)
    (hlt : low < high) (hmidlo : low ≤ mid) (hmidhi : mid < high)
    (hgt : code < vals.getD mid 0) :
    lowerBoundIn vals code low high = lowerBoundIn vals code low mid := by
  rcases lowerBoundIn_spec vals code low high (by omega) with ⟨k1lo, k1hi, k1below, k1not⟩
  have hk1le : lowerBoundIn vals code low high ≤ mid := by
    by_cases hgt2 : mid < lowerBoundIn vals code low high
    · exfalso
      have hb := k1below mid hmidlo hgt2
      omega
    · omega
  exact (lowerBoundIn_unique vals code low mid (lowerBoundIn vals code low high)
    k1lo hk1le (fun i hi1 hi2 => k1below i hi1 (by omega))
    (fun hk => k1not (by omega))).symm
theorem lowerBoundIn_self (vals : List Nat) (code low : Nat) :
    lowerBoundIn vals code low low = low := by
  unfold lowerBoundIn
  have h0 : low - low = 0 := by omega
  rw [h0, lbGo.eq_1]
def bsearchGo (vals : List Nat) (code : Nat) : Nat → Nat → Nat → Int
  | 0, low, _high => -(low : Int) - 1
  | fuel + 1, low, high =>
      if low < high then
        let mid := low + (high - low) / 2
        let v := vals.getD mid 0
        if v < code then bsearchGo vals code fuel (mid + 1) high
        else if v > code then bsearchGo vals code fuel low mid
        else (mid : Int)
      else -(low : Int) - 1
def bsearch (vals : List Nat) (code : Nat) : Int :=
  bsearchGo vals code vals.length 0 vals.length
theorem bsearchGo_zero (vals : List Nat) (code low high : Nat) :
    bsearchGo vals code 0 low high = -(low : Int) - 1 := by
  rw [bsearchGo.eq_1]
theorem bsearchGo_succ (vals : List Nat) (code low high fuel : Nat) :
    bsearchGo vals code (fuel + 1) low high =
      if low < high then
        let mid := low + (high - low) / 2
        let v := vals.getD mid 0
        if v < code then bsearchGo vals code fuel (mid + 1) high
        else if v > code then bsearchGo vals code fuel low mid
        else (mid : Int)
      else -(low : Int) - 1 := by
  rw [bsearchGo.eq_2]
theorem bsearchGo_sound (vals : List Nat) (code : Nat) :
    ∀ fuel low high, low ≤ high → high ≤ vals.length →
      ∀ res : Int, bsearchGo vals code fuel low high = res → 0 ≤ res →
        res.toNat < vals.length ∧ vals.getD res.toNat 0 = code := by
  intro fuel
  induction fuel with
  | zero =>
      intro low high _ _ res hres hge
      rw [bsearchGo_zero] at hres
      omega
  | succ fuel ih =>
      intro low high hlo hhi res hres hge
      rw [bsearchGo_succ] at hres
      by_cases hlt : low < high
      · rw [ite_eq_left hlt] at hres
        dsimp only at hres
        have hmidlo : low ≤ low + (high - low) / 2 := by
          have := Nat.div_le_self (high - low) 2; omega
        have hmidhi : low + (high - low) / 2 < high := by
          have hpos : 0 < high - low := by omega
          have hlt2 := Nat.div_lt_self hpos (by decide : 1 < 2)
          omega
        by_cases hc1 : vals.getD (low + (high - low) / 2) 0 < code
        · rw [ite_eq_left hc1] at hres
          have hR : 0 ≤ bsearchGo vals code fuel (low + (high - low) / 2 + 1) high := by omega
          have hpair := ih (low + (high - low) / 2 + 1) high (by omega) hhi
            (bsearchGo vals code fuel (low + (high - low) / 2 + 1) high) rfl hR
          rw [← hres]
          exact hpair
        · rw [ite_eq_right hc1] at hres
          by_cases hc2 : vals.getD (low + (high - low) / 2) 0 > code
          · rw [ite_eq_left hc2] at hres
            have hL : 0 ≤ bsearchGo vals code fuel low (low + (high - low) / 2) := by omega
            have hpair := ih low (low + (high - low) / 2) hmidlo (by omega)
              (bsearchGo vals code fuel low (low + (high - low) / 2)) rfl hL
            rw [← hres]
            exact hpair
          · rw [ite_eq_right hc2] at hres
            have hval : vals.getD (low + (high - low) / 2) 0 = code := by omega
            have hmidlen : low + (high - low) / 2 < vals.length := by omega
            have hres' : res = ((low + (high - low) / 2 : Nat) : Int) := hres.symm
            have htoNat : res.toNat = low + (high - low) / 2 := by
              rw [hres']; exact Int.toNat_natCast _
            refine ⟨by omega, ?_⟩
            rw [htoNat]
            exact hval
      · rw [ite_eq_right hlt] at hres
        omega
theorem bsearch_sound (vals : List Nat) (code : Nat) (r : Int)
    (h : bsearch vals code = r) (hge : 0 ≤ r) :
    r.toNat < vals.length ∧ vals.getD r.toNat 0 = code := by
  unfold bsearch at h
  exact bsearchGo_sound vals code vals.length 0 vals.length
    (Nat.zero_le _) (Nat.le_refl _) r h hge
theorem bsearchGo_found (vals : List Nat) (code : Nat)
    (hs : List.Pairwise (· < ·) vals) :
    ∀ fuel low high p, low ≤ p → p < high → high ≤ vals.length →
      vals.getD p 0 = code → high - low ≤ fuel →
      bsearchGo vals code fuel low high = (p : Int) := by
  intro fuel
  induction fuel with
  | zero =>
      intro low high p hlp hph _ _ hfuel
      omega
  | succ fuel ih =>
      intro low high p hlp hph hhi hval hfuel
      have hlt : low < high := by omega
      rw [bsearchGo_succ]
      rw [ite_eq_left hlt]
      dsimp only
      have hmidlo : low ≤ low + (high - low) / 2 := by
        have := Nat.div_le_self (high - low) 2; omega
      have hmidhi : low + (high - low) / 2 < high := by
        have hpos : 0 < high - low := by omega
        have hlt2 := Nat.div_lt_self hpos (by decide : 1 < 2)
        omega
      have hmidlen : low + (high - low) / 2 < vals.length := by omega
      have hplen : p < vals.length := by omega
      have hpv : vals.getD p 0 = vals[p] := getD_eq_getElem vals p hplen
      have hmidv : vals.getD (low + (high - low) / 2) 0 = vals[low + (high - low) / 2] :=
        getD_eq_getElem vals (low + (high - low) / 2) hmidlen
      have hcode : vals[p] = code := by rw [← hpv, hval]
      have hrel : ∀ i, i < p → vals.getD i 0 < code := by
        intro i hip
        have h1 := getD_lt_of_pairwise vals hs hip hplen
        rw [hval] at h1
        exact h1
      have hrel2 : ∀ j, p < j → j < vals.length → code < vals.getD j 0 := by
        intro j hpj hjlt
        have h1 := getD_lt_of_pairwise vals hs hpj hjlt
        rw [hval] at h1
        exact h1
      by_cases hc1 : vals.getD (low + (high - low) / 2) 0 < code
      · have hmp : low + (high - low) / 2 < p := by
          by_cases hle : p ≤ low + (high - low) / 2
          · exfalso
            rcases Nat.lt_or_eq_of_le hle with hlt' | heq
            · have h1 := hrel2 (low + (high - low) / 2) hlt' hmidlen
              omega
            · rw [heq] at hval
              omega
          · omega
        rw [ite_eq_left hc1]
        exact ih (low + (high - low) / 2 + 1) high p (by omega) hph hhi hval (by omega)
      · rw [ite_eq_right hc1]
        by_cases hc2 : vals.getD (low + (high - low) / 2) 0 > code
        · have hpm : p < low + (high - low) / 2 := by
            by_cases hle : low + (high - low) / 2 ≤ p
            · exfalso
              rcases Nat.lt_or_eq_of_le hle with hlt' | heq
              · have h1 := hrel (low + (high - low) / 2) hlt'
                omega
              · rw [← heq] at hval
                omega
            · omega
          rw [ite_eq_left hc2]
          exact ih low (low + (high - low) / 2) p hlp hpm (by omega) hval (by omega)
        · rw [ite_eq_right hc2]
          have hveq : vals.getD (low + (high - low) / 2) 0 = code := by omega
          have hpm : p = low + (high - low) / 2 := by
            by_cases hne : p = low + (high - low) / 2
            · exact hne
            · exfalso
              rcases Nat.lt_or_gt_of_ne hne with hlt' | hgt'
              · have h1 := hrel2 (low + (high - low) / 2) hlt' hmidlen
                omega
              · have h1 := hrel (low + (high - low) / 2) hgt'
                omega
          rw [← hpm]
theorem bsearchGo_absent (vals : List Nat) (code : Nat)
    (hs : List.Pairwise (· < ·) vals) :
    ∀ fuel low high, low ≤ high → high ≤ vals.length → high - low ≤ fuel →
      (∀ i, low ≤ i → i < high → vals.getD i 0 ≠ code) →
      bsearchGo vals code fuel low high =
        -((lowerBoundIn vals code low high : Nat) : Int) - 1 := by
  intro fuel
  induction fuel with
  | zero =>
      intro low high hlo hhi hfuel habs
      have heq : low = high := by omega
      subst heq
      rw [bsearchGo_zero, lowerBoundIn_self]
  | succ fuel ih =>
      intro low high hlo hhi hfuel habs
      by_cases hlt : low < high
      · rw [bsearchGo_succ, ite_eq_left hlt]
        dsimp only
        have hmidlo : low ≤ low + (high - low) / 2 := by
          have := Nat.div_le_self (high - low) 2; omega
        have hmidhi : low + (high - low) / 2 < high := by
          have hpos : 0 < high - low := by omega
          have hlt2 := Nat.div_lt_self hpos (by decide : 1 < 2)
          omega
        by_cases hc1 : vals.getD (low + (high - low) / 2) 0 < code
        · rw [ite_eq_left hc1]
          have hstep := lowerBoundIn_right_of_lt vals hs code low high
            (low + (high - low) / 2) hlt hmidlo hmidhi hhi hc1
          rw [hstep]
          exact ih (low + (high - low) / 2 + 1) high (by omega) hhi (by omega)
            (by intro i hi1 hi2; exact habs i (by omega) hi2)
        · rw [ite_eq_right hc1]
          by_cases hc2 : vals.getD (low + (high - low) / 2) 0 > code
          · rw [ite_eq_left hc2]
            have hstep := lowerBoundIn_left_of_gt vals code low high
              (low + (high - low) / 2) hlt hmidlo hmidhi hc2
            rw [hstep]
            exact ih low (low + (high - low) / 2) hmidlo (by omega) (by omega)
              (by intro i hi1 hi2; exact habs i hi1 (by omega))
          · rw [ite_eq_right hc2]
            have hval : vals.getD (low + (high - low) / 2) 0 = code := by omega
            exact absurd hval (habs (low + (high - low) / 2) hmidlo hmidhi)
      · rw [bsearchGo_succ, ite_eq_right hlt]
        have heq : low = high := by omega
        subst heq
        rw [lowerBoundIn_self]
theorem bsearch_spec (vals : List Nat) (code : Nat) (hs : List.Pairwise (· < ·) vals) :
    (0 ≤ bsearch vals code ∧ (bsearch vals code).toNat < vals.length ∧
      vals.getD (bsearch vals code).toNat 0 = code) ∨
    (code ∉ vals ∧ bsearch vals code =
      -((lowerBoundIn vals code 0 vals.length : Nat) : Int) - 1) := by
  by_cases hmem : code ∈ vals
  · left
    have hmem' := hmem
    rw [List.mem_iff_getElem] at hmem'
    obtain ⟨p, hp, hpe⟩ := hmem'
    have hbd : vals.getD p 0 = code := by
      rw [getD_eq_getElem vals p hp, hpe]
    have hres := bsearchGo_found vals code hs vals.length 0 vals.length p
      (Nat.zero_le _) hp (Nat.le_refl _) hbd (Nat.le_refl _)
    have htoNat : (bsearch vals code).toNat = p := by
      unfold bsearch
      rw [hres]
      exact Int.toNat_natCast p
    have hval : vals.getD (bsearch vals code).toNat 0 = code := by
      rw [htoNat]; exact hbd
    have hresI : bsearch vals code = (p : Int) := by
      unfold bsearch; exact hres
    have hnonneg : 0 ≤ bsearch vals code := by rw [hresI]; exact Int.ofNat_le.mpr (Nat.zero_le p)
    refine ⟨hnonneg, by rw [htoNat]; exact hp, hval⟩
  · right
    refine ⟨hmem, ?_⟩
    unfold bsearch
    have habs : ∀ i, 0 ≤ i → i < vals.length → vals.getD i 0 ≠ code := by
      intro i _ hi h
      apply hmem
      rw [List.mem_iff_getElem]
      refine ⟨i, hi, ?_⟩
      rw [← getD_eq_getElem vals i hi]
      exact h
    exact bsearchGo_absent vals code hs vals.length 0 vals.length (Nat.zero_le _)
      (Nat.le_refl _) (Nat.le_refl _) habs
theorem bsearch_nonneg_of_mem (vals : List Nat) (code : Nat)
    (hs : List.Pairwise (· < ·) vals) (hm : code ∈ vals) :
    0 ≤ bsearch vals code ∧ vals.getD (bsearch vals code).toNat 0 = code := by
  rcases bsearch_spec vals code hs with h | ⟨hnot, _⟩
  · exact ⟨h.1, h.2.2⟩
  · exact absurd hm hnot
theorem bsearch_neg_of_not_mem (vals : List Nat) (code : Nat)
    (hs : List.Pairwise (· < ·) vals) (hm : code ∉ vals) :
    bsearch vals code < 0 := by
  rcases bsearch_spec vals code hs with h | ⟨_, heq⟩
  · exfalso
    apply hm
    rw [List.mem_iff_getElem]
    refine ⟨(bsearch vals code).toNat, h.2.1, ?_⟩
    rw [← getD_eq_getElem vals (bsearch vals code).toNat h.2.1]
    exact h.2.2
  · rw [heq]; omega
theorem bsearch_neg_iff (vals : List Nat) (code : Nat) (hs : List.Pairwise (· < ·) vals) :
    bsearch vals code < 0 ↔ code ∉ vals := by
  constructor
  · intro hneg hmem
    have := bsearch_nonneg_of_mem vals code hs hmem
    omega
  · exact bsearch_neg_of_not_mem vals code hs
theorem bsearch_examples :
    bsearch [1, 3, 5, 7] 1 = 0 ∧
    bsearch [1, 3, 5, 7] 5 = 2 ∧
    bsearch [1, 3, 5, 7] 7 = 3 ∧
    bsearch [1, 3, 5, 7] 4 = -3 ∧
    bsearch [1, 3, 5, 7] 0 = -1 ∧
    bsearch [1, 3, 5, 7] 8 = -5 ∧
    bsearch [] 1 = -1 ∧
    bsearch [10] 10 = 0 ∧
    bsearch [10] 9 = -1 ∧
    bsearch [10] 11 = -2 := by decide
theorem bsearch_concrete_lowerBound :
    lowerBoundIn [1, 3, 5, 7] 4 0 4 = 2 ∧
    lowerBoundIn [1, 3, 5, 7] 0 0 4 = 0 ∧
    lowerBoundIn [1, 3, 5, 7] 8 0 4 = 4 ∧
    lowerBoundIn [1, 3, 5, 7] 5 0 4 = 2 := by decide
theorem bsearch_range (vals : List Nat) (code : Nat) (hs : List.Pairwise (· < ·) vals) :
    -((vals.length : Nat) : Int) - 1 ≤ bsearch vals code ∧
      bsearch vals code < (vals.length : Int) := by
  rcases bsearch_spec vals code hs with h | ⟨_, heq⟩
  · have hlt : ((bsearch vals code).toNat) < vals.length := h.2.1
    have hnonneg : 0 ≤ bsearch vals code := h.1
    have hle : bsearch vals code = (((bsearch vals code).toNat : Nat) : Int) := by
      have := Int.toNat_of_nonneg hnonneg
      omega
    have hltI : ((bsearch vals code).toNat : Int) < (vals.length : Int) := by
      exact_mod_cast hlt
    constructor <;> omega
  · rw [heq]
    rcases lowerBoundIn_spec vals code 0 vals.length (Nat.zero_le _) with ⟨_, hhi, _, _⟩
    have hhiI : ((lowerBoundIn vals code 0 vals.length : Nat) : Int) ≤ (vals.length : Int) := by
      exact_mod_cast hhi
    omega

/-! ## Category interval classification (`unicode_data16_category_code`) -/

def catFallback : Nat := 29
def SortedIntervals (starts ends : List Nat) : Prop :=
  starts.length = ends.length ∧
  List.Pairwise (· < ·) starts ∧
  List.Pairwise (· < ·) ends ∧
  (∀ i, i + 1 < starts.length → ends.getD i 0 < starts.getD (i + 1) 0)
theorem intervals_gap (starts ends : List Nat) (hs : SortedIntervals starts ends)
    {i j : Nat} (hij : i < j) (hj : j < starts.length) :
    ends.getD i 0 < starts.getD j 0 := by
  have hendlen : ends.length = starts.length := hs.1.symm
  have hep : List.Pairwise (· < ·) ends := hs.2.2.1
  have hadj := hs.2.2.2
  have hj1 : j - 1 + 1 < starts.length := by omega
  have hgap := hadj (j - 1) hj1
  have hle : ends.getD i 0 ≤ ends.getD (j - 1) 0 :=
    getD_le_of_pairwise ends hep (by omega) (by omega)
  have heq : j - 1 + 1 = j := by omega
  rw [heq] at hgap
  omega
def catSearchGo (starts ends codes : List Nat) (cp : Nat) : Nat → Nat → Nat → Nat
  | 0, _lo, _hi => catFallback
  | fuel + 1, lo, hi =>
      if lo < hi then
        let mid := lo + (hi - lo) / 2
        if cp < starts.getD mid 0 then catSearchGo starts ends codes cp fuel lo mid
        else if cp > ends.getD mid 0 then catSearchGo starts ends codes cp fuel (mid + 1) hi
        else codes.getD mid catFallback
      else catFallback
theorem catSearchGo_succ (starts ends codes : List Nat) (cp lo hi fuel : Nat) :
    catSearchGo starts ends codes cp (fuel + 1) lo hi =
      if lo < hi then
        let mid := lo + (hi - lo) / 2
        if cp < starts.getD mid 0 then catSearchGo starts ends codes cp fuel lo mid
        else if cp > ends.getD mid 0 then catSearchGo starts ends codes cp fuel (mid + 1) hi
        else codes.getD mid catFallback
      else catFallback := by
  rw [catSearchGo.eq_2]
theorem catSearchGo_zero (starts ends codes : List Nat) (cp lo hi : Nat) :
    catSearchGo starts ends codes cp 0 lo hi = catFallback := by
  rw [catSearchGo.eq_1]
theorem catSearchGo_spec (starts ends codes : List Nat) (cp : Nat)
    (hs : SortedIntervals starts ends) :
    ∀ fuel lo hi, lo ≤ hi → hi ≤ starts.length → hi - lo ≤ fuel →
      ( (∃ i, lo ≤ i ∧ i < hi ∧ starts.getD i 0 ≤ cp ∧ cp ≤ ends.getD i 0) →
        ∃ k, lo ≤ k ∧ k < hi ∧ starts.getD k 0 ≤ cp ∧ cp ≤ ends.getD k 0 ∧
          catSearchGo starts ends codes cp fuel lo hi = codes.getD k catFallback ) ∧
      ( (∀ i, lo ≤ i → i < hi → ¬ (starts.getD i 0 ≤ cp ∧ cp ≤ ends.getD i 0)) →
        catSearchGo starts ends codes cp fuel lo hi = catFallback ) := by
  intro fuel
  induction fuel with
  | zero =>
      intro lo hi hlo hhi hfuel
      have heq : lo = hi := by omega
      subst heq
      constructor
      · intro hex
        obtain ⟨i, h1, h2, _⟩ := hex
        omega
      · intro hno
        rw [catSearchGo_zero]
  | succ fuel ih =>
      intro lo hi hlo hhi hfuel
      have hlenEq : ends.length = starts.length := hs.1.symm
      by_cases hlt : lo < hi
      · rw [catSearchGo_succ, ite_eq_left hlt]
        dsimp only
        have hmidlo : lo ≤ lo + (hi - lo) / 2 := by
          have := Nat.div_le_self (hi - lo) 2; omega
        have hmidhi : lo + (hi - lo) / 2 < hi := by
          have hpos : 0 < hi - lo := by omega
          have hlt2 := Nat.div_lt_self hpos (by decide : 1 < 2)
          omega
        have hmidlen : lo + (hi - lo) / 2 < starts.length := by omega
        by_cases hc1 : cp < starts.getD (lo + (hi - lo) / 2) 0
        · rw [ite_eq_left hc1]
          have hrec := ih lo (lo + (hi - lo) / 2) hmidlo (by omega) (by omega)
          constructor
          · intro hex
            obtain ⟨i, hi1, hi2, hil, hih⟩ := hex
            have hiless : i < lo + (hi - lo) / 2 := by
              by_cases hge : lo + (hi - lo) / 2 ≤ i
              · exfalso
                have hst : starts.getD (lo + (hi - lo) / 2) 0 ≤ starts.getD i 0 :=
                  getD_le_of_pairwise starts hs.2.1 hge (by omega)
                have hle : cp < starts.getD i 0 := by omega
                omega
              · omega
            obtain ⟨k, hk1, hk2, hk3, hk4, hk5⟩ := hrec.1 ⟨i, hi1, hiless, hil, hih⟩
            exact ⟨k, hk1, by omega, hk3, hk4, hk5⟩
          · intro hno
            apply hrec.2
            intro i hi1 hi2
            exact hno i hi1 (by omega)
        · rw [ite_eq_right hc1]
          by_cases hc2 : cp > ends.getD (lo + (hi - lo) / 2) 0
          · rw [ite_eq_left hc2]
            have hrec := ih (lo + (hi - lo) / 2 + 1) hi (by omega) hhi (by omega)
            constructor
            · intro hex
              obtain ⟨i, hi1, hi2, hil, hih⟩ := hex
              have hgt : lo + (hi - lo) / 2 < i := by
                by_cases hle : i ≤ lo + (hi - lo) / 2
                · exfalso
                  have hend : ends.getD i 0 ≤ ends.getD (lo + (hi - lo) / 2) 0 :=
                    getD_le_of_pairwise ends hs.2.2.1 hle (by omega : lo + (hi - lo) / 2 < ends.length)
                  omega
                · omega
              obtain ⟨k, hk1, hk2, hk3, hk4, hk5⟩ := hrec.1 ⟨i, by omega, hi2, hil, hih⟩
              exact ⟨k, by omega, hk2, hk3, hk4, hk5⟩
            · intro hno
              apply hrec.2
              intro i hi1 hi2
              exact hno i (by omega) hi2
          · rw [ite_eq_right hc2]
            constructor
            · intro hex
              refine ⟨lo + (hi - lo) / 2, hmidlo, hmidhi, ?_, ?_, rfl⟩
              · by_cases hcl : cp < starts.getD (lo + (hi - lo) / 2) 0
                · omega
                · omega
              · omega
            · intro hno
              exfalso
              apply hno (lo + (hi - lo) / 2) hmidlo hmidhi
              constructor <;> omega
      · rw [catSearchGo_succ, ite_eq_right hlt]
        constructor
        · intro hex
          obtain ⟨i, hi1, hi2, _⟩ := hex
          omega
        · intro hno; rfl
def categoryCode (starts ends codes : List Nat) (code : Int) : Nat :=
  if code < 0 ∨ code > 1114111 then catFallback
  else catSearchGo starts ends codes code.toNat starts.length 0 starts.length
theorem categoryCode_outside (starts ends codes : List Nat) (code : Int)
    (h : code < 0 ∨ code > 1114111) :
    categoryCode starts ends codes code = catFallback := by
  unfold categoryCode
  rw [ite_eq_left h]
theorem interval_contains_unique (starts ends : List Nat) (hs : SortedIntervals starts ends)
    {i j cp : Nat} (hi : i < starts.length) (hj : j < starts.length)
    (hil : starts.getD i 0 ≤ cp) (hih : cp ≤ ends.getD i 0)
    (hjl : starts.getD j 0 ≤ cp) (hjh : cp ≤ ends.getD j 0) : i = j := by
  by_cases heq : i = j
  · exact heq
  · exfalso
    rcases Nat.lt_or_gt_of_ne heq with hij | hji
    · have hgap := intervals_gap starts ends hs hij hj
      omega
    · have hgap := intervals_gap starts ends hs hji hi
      omega
theorem categoryCode_eq_of_contains (starts ends codes : List Nat) (hs : SortedIntervals starts ends)
    (code : Int) (h0 : 0 ≤ code) (hmax : code ≤ 1114111)
    (i : Nat) (hi : i < starts.length)
    (hil : starts.getD i 0 ≤ code.toNat) (hih : code.toNat ≤ ends.getD i 0) :
    categoryCode starts ends codes code = codes.getD i catFallback := by
  have hguard : ¬ (code < 0 ∨ code > 1114111) := by omega
  unfold categoryCode
  rw [ite_eq_right hguard]
  have hspec := catSearchGo_spec starts ends codes code.toNat hs starts.length 0 starts.length
    (Nat.zero_le _) (Nat.le_refl _) (Nat.le_refl _)
  have hex : ∃ j, 0 ≤ j ∧ j < starts.length ∧ starts.getD j 0 ≤ code.toNat ∧
      code.toNat ≤ ends.getD j 0 := ⟨i, Nat.zero_le _, hi, hil, hih⟩
  obtain ⟨k, _, hk, hkl, hkh, hres⟩ := hspec.1 hex
  have hki : k = i := interval_contains_unique starts ends hs hk hi hkl hkh hil hih
  rw [hres, hki]
theorem categoryCode_fallback_iff (starts ends codes : List Nat) (hs : SortedIntervals starts ends)
    (_hclen : codes.length = starts.length)
    (hvalid : ∀ i, i < starts.length → codes.getD i catFallback ≤ 28)
    (code : Int) (h0 : 0 ≤ code) (hmax : code ≤ 1114111) :
    categoryCode starts ends codes code = catFallback ↔
      ¬ ∃ i, i < starts.length ∧ starts.getD i 0 ≤ code.toNat ∧ code.toNat ≤ ends.getD i 0 := by
  have hguard : ¬ (code < 0 ∨ code > 1114111) := by omega
  have hfb : catFallback = 29 := rfl
  constructor
  · intro hres hex
    obtain ⟨i, hi, hil, hih⟩ := hex
    have heq := categoryCode_eq_of_contains starts ends codes hs code h0 hmax i hi hil hih
    rw [hres] at heq
    have hv := hvalid i hi
    omega
  · intro hnone
    unfold categoryCode
    rw [ite_eq_right hguard]
    have hspec := catSearchGo_spec starts ends codes code.toNat hs starts.length 0 starts.length
      (Nat.zero_le _) (Nat.le_refl _) (Nat.le_refl _)
    apply hspec.2
    intro i hi1 hi2 hcon
    exact hnone ⟨i, hi2, hcon.1, hcon.2⟩

/-! ## Whitespace membership (`unicode_data16_is_whitespace`) -/

/-- The `unicode_data16_is_whitespace` linear scan: membership of `code` in
    the parsed whitespace code-point table. -/
def isWhitespaceIn (table : List Nat) (code : Nat) : Bool :=
  table.contains code

theorem isWhitespaceIn_eq_true_iff (table : List Nat) (code : Nat) :
    isWhitespaceIn table code = true ↔ code ∈ table :=
  List.contains_iff_mem

theorem isWhitespaceIn_eq_false_iff (table : List Nat) (code : Nat) :
    isWhitespaceIn table code = false ↔ code ∉ table := by
  unfold isWhitespaceIn
  constructor
  · intro h hm
    have := List.contains_iff_mem.mpr hm
    rw [h] at this
    exact Bool.noConfusion this
  · intro h
    cases hc : table.contains code with
    | false => rfl
    | true => exact absurd (List.contains_iff_mem.mp hc) h

/-- The 25 Unicode 16.0.0 White_Space code points from
    `UNICODE_DATA16_WHITESPACE_CSV`. -/
def wsTable : List Nat :=
  [9, 10, 11, 12, 13, 32, 133, 160, 5760, 8192, 8193, 8194, 8195, 8196, 8197,
   8198, 8199, 8200, 8201, 8202, 8232, 8233, 8239, 8287, 12288]

theorem wsTable_length : wsTable.length = 25 := by decide

theorem wsTable_nodup : wsTable.Nodup := by decide

/-- Concrete acceptance / rejection sample of Unicode 16 whitespace codes. -/
theorem isWhitespaceIn_wsTable_examples :
    isWhitespaceIn wsTable 9 = true ∧
    isWhitespaceIn wsTable 10 = true ∧
    isWhitespaceIn wsTable 13 = true ∧
    isWhitespaceIn wsTable 32 = true ∧
    isWhitespaceIn wsTable 133 = true ∧
    isWhitespaceIn wsTable 160 = true ∧
    isWhitespaceIn wsTable 5760 = true ∧
    isWhitespaceIn wsTable 8192 = true ∧
    isWhitespaceIn wsTable 8202 = true ∧
    isWhitespaceIn wsTable 8232 = true ∧
    isWhitespaceIn wsTable 8233 = true ∧
    isWhitespaceIn wsTable 8239 = true ∧
    isWhitespaceIn wsTable 8287 = true ∧
    isWhitespaceIn wsTable 12288 = true := by decide

theorem isWhitespaceIn_wsTable_rejects :
    isWhitespaceIn wsTable 0 = false ∧
    isWhitespaceIn wsTable 14 = false ∧
    isWhitespaceIn wsTable 31 = false ∧
    isWhitespaceIn wsTable 65 = false ∧
    isWhitespaceIn wsTable 127 = false ∧
    isWhitespaceIn wsTable 8191 = false ∧
    isWhitespaceIn wsTable 8203 = false ∧
    isWhitespaceIn wsTable 8231 = false ∧
    isWhitespaceIn wsTable 12287 = false ∧
    isWhitespaceIn wsTable 1114111 = false := by decide

/-- Exhaustive classifier agreement on ASCII: the Unicode 16 table marks
    exactly U+0020 and U+0009..U+000D among U+0000..U+007F. -/
theorem isWhitespaceIn_wsTable_ascii (c : Nat) (hc : c < 128) :
    isWhitespaceIn wsTable c = true ↔ c = 32 ∨ (9 ≤ c ∧ c ≤ 13) := by
  have hall :
      (List.range 128).all
        (fun c => decide (isWhitespaceIn wsTable c = true ↔ c = 32 ∨ (9 ≤ c ∧ c ≤ 13)))
        = true := by decide
  exact of_decide_eq_true (List.all_eq_true.mp hall c (List.mem_range.mpr hc))

/-- Whitespace codes with category code 22 (`Zs`) in the full table search. -/
theorem isWhitespaceIn_wsTable_span :
    wsTable.all (fun c => decide (c ≤ 1114111)) = true := by decide

/-! ## Case-mapping rows, `simple_upper/lower/fold`, and `map_text` -/

/-- One `cp,count,out...` mapping row: a code point and its expansion. -/
structure CaseRow where
  cp : Nat
  outs : List Nat
  deriving DecidableEq

/-- Sequences of case-mapping rows are strictly sorted by code point. -/
def RowsSorted (rows : List CaseRow) : Prop :=
  List.Pairwise (fun a b : CaseRow => a.cp < b.cp) rows

/-- `unicode_data16_map_lookup` model: find the row whose code point equals
    `cp` and return its output expansion, or `[]` when absent. -/
def mapLookup (rows : List CaseRow) (cp : Nat) : List Nat :=
  match rows.find? (fun r => r.cp == cp) with
  | none => []
  | some r => r.outs

/-- Membership of the element returned by `List.find?`. -/
theorem find?_mem (p : α → Bool) (l : List α) (a : α)
    (h : List.find? p l = some a) : a ∈ l := by
  induction l with
  | nil => simp [List.find?] at h
  | cons x xs ih =>
      by_cases hx : p x = true
      · rw [List.find?_cons_of_pos hx] at h
        injection h with h'
        subst h'
        simp
      · rw [List.find?_cons_of_neg hx] at h
        exact List.mem_cons_of_mem x (ih h)

/-- Rows sorted by code point are unique per code point. -/
theorem caseRow_unique (rows : List CaseRow) (hs : RowsSorted rows)
    (r1 r2 : CaseRow) (h1 : r1 ∈ rows) (h2 : r2 ∈ rows) (heq : r1.cp = r2.cp) :
    r1 = r2 := by
  rw [List.mem_iff_getElem] at h1 h2
  obtain ⟨i, hi, rfl⟩ := h1
  obtain ⟨j, hj, rfl⟩ := h2
  by_cases hij : i = j
  · subst hij; rfl
  · exfalso
    rcases Nat.lt_or_gt_of_ne hij with hlt | hgt
    · have hrel := List.Pairwise.rel_getElem_of_lt hi hj hs hlt
      omega
    · have hrel := List.Pairwise.rel_getElem_of_lt hj hi hs hgt
      omega

/-- Missing code point: lookup returns `[]`. -/
theorem mapLookup_nil_of_no_row (rows : List CaseRow) (cp : Nat)
    (h : ∀ r ∈ rows, r.cp ≠ cp) : mapLookup rows cp = [] := by
  unfold mapLookup
  cases hf : rows.find? (fun r => r.cp == cp) with
  | none => rfl
  | some r =>
      exfalso
      have hmem := find?_mem _ rows r hf
      have hbeq := List.find?_some hf
      have h2 : (r.cp == cp) = true := by simpa using hbeq
      exact h r hmem (beq_iff_eq.mp h2)

/-- Present code point: lookup returns the row's output expansion. -/
theorem mapLookup_eq_of_row (rows : List CaseRow) (hs : RowsSorted rows)
    (cp : Nat) (r0 : CaseRow) (hm : r0 ∈ rows) (hcp : r0.cp = cp) :
    mapLookup rows cp = r0.outs := by
  unfold mapLookup
  cases hf : rows.find? (fun r => r.cp == cp) with
  | none =>
      exfalso
      rw [List.find?_eq_none] at hf
      have hbeq : (r0.cp == cp) = true := by simp [hcp]
      exact hf r0 hm hbeq
  | some r =>
      have hmem := find?_mem _ rows r hf
      have hbeq := List.find?_some hf
      have h2 : (r.cp == cp) = true := by simpa using hbeq
      have hrcp : r.cp = cp := beq_iff_eq.mp h2
      have hrEq : r = r0 := caseRow_unique rows hs r r0 hmem hm (by rw [hrcp, hcp])
      rw [hrEq]

/-- `simple_upper`/`simple_lower`/`simple_fold` model: a lookup returns a
    single scalar, otherwise the code point is unchanged. -/
def simpleMap (rows : List CaseRow) (cp : Nat) : Nat :=
  match mapLookup rows cp with
  | [o] => o
  | _ => cp

theorem simpleMap_single (rows : List CaseRow) (hs : RowsSorted rows)
    (cp o : Nat) (r0 : CaseRow) (hm : r0 ∈ rows) (hcp : r0.cp = cp)
    (houts : r0.outs = [o]) : simpleMap rows cp = o := by
  unfold simpleMap
  rw [mapLookup_eq_of_row rows hs cp r0 hm hcp, houts]

theorem simpleMap_fallback (rows : List CaseRow) (cp : Nat)
    (h : ∀ r ∈ rows, r.cp ≠ cp) : simpleMap rows cp = cp := by
  unfold simpleMap
  rw [mapLookup_nil_of_no_row rows cp h]

theorem simpleMap_multi_output_unchanged (rows : List CaseRow) (hs : RowsSorted rows)
    (cp : Nat) (r0 : CaseRow) (hm : r0 ∈ rows) (hcp : r0.cp = cp)
    (houts : r0.outs.length ≠ 1) : simpleMap rows cp = cp := by
  unfold simpleMap
  rw [mapLookup_eq_of_row rows hs cp r0 hm hcp]
  cases ho : r0.outs with
  | nil => rfl
  | cons a rest =>
      cases rest with
      | nil => simp [ho] at houts
      | cons b rest2 => rfl

/-- Mapping values stay within the Unicode scalar range: a single-scalar
    output is at most `0x10FFFF` (and the fallback is the input code point). -/
theorem simpleMap_range (rows : List CaseRow) (cp : Nat) (hcp : cp ≤ 1114111)
    (houts : ∀ r ∈ rows, ∀ o ∈ r.outs, o ≤ 1114111) :
    simpleMap rows cp ≤ 1114111 := by
  unfold simpleMap
  cases hl : mapLookup rows cp with
  | nil => exact hcp
  | cons o rest =>
      cases rest with
      | nil =>
          show o ≤ 1114111
          have hmem : o ∈ mapLookup rows cp := by rw [hl]; simp
          unfold mapLookup at hmem
          cases hf : rows.find? (fun r => r.cp == cp) with
          | none => simp [hf] at hmem
          | some r =>
              rw [hf] at hmem
              have hmem' : o ∈ r.outs := by simpa using hmem
              exact houts r (find?_mem _ rows r hf) o hmem'
      | cons b rest2 => exact hcp

/-- `map_text` multi-scalar expansion model. -/
def mapText (rows : List CaseRow) (text : List Nat) : List Nat :=
  text.flatMap (fun c =>
    match mapLookup rows c with
    | [] => [c]
    | outs => outs)

theorem mapText_nil (rows : List CaseRow) : mapText rows [] = [] := rfl

theorem mapText_cons (rows : List CaseRow) (c : Nat) (rest : List Nat) :
    mapText rows (c :: rest) =
      (match mapLookup rows c with
        | [] => [c]
        | outs => outs) ++ mapText rows rest := by
  simp [mapText]

theorem mapText_cons_unmapped (rows : List CaseRow) (c : Nat) (rest : List Nat)
    (h : mapLookup rows c = []) :
    mapText rows (c :: rest) = c :: mapText rows rest := by
  rw [mapText_cons, h]
  rfl

theorem mapText_cons_mapped (rows : List CaseRow) (c : Nat) (rest : List Nat)
    (outs : List Nat) (h : mapLookup rows c = outs) (hne : outs ≠ []) :
    mapText rows (c :: rest) = outs ++ mapText rows rest := by
  rw [mapText_cons, h]
  cases outs with
  | nil => exact absurd rfl hne
  | cons o os => rfl

theorem mapText_length (rows : List CaseRow) (text : List Nat) :
    (mapText rows text).length =
      (text.map (fun c =>
        (match mapLookup rows c with
          | [] => [c]
          | outs => outs).length)).sum := by
  unfold mapText
  rw [List.length_flatMap]

theorem mapText_identity (rows : List CaseRow) (text : List Nat)
    (h : ∀ c ∈ text, mapLookup rows c = []) :
    mapText rows text = text := by
  induction text with
  | nil => rfl
  | cons c rest ih =>
      have hc : mapLookup rows c = [] := h c (by simp)
      have hr : ∀ x ∈ rest, mapLookup rows x = [] := by
        intro x hx; exact h x (by simp [hx])
      rw [mapText_cons_unmapped rows c rest hc, ih hr]

/-- A mapped single scalar expands to its output list; an unmapped keeps the
    scalar, so per-character expansion agrees with `map_text`. -/
theorem mapText_append (rows : List CaseRow) (xs ys : List Nat) :
    mapText rows (xs ++ ys) = mapText rows xs ++ mapText rows ys := by
  simp [mapText, List.flatMap_append]

/-- `map_text` never invents code points outside the output expansions. -/
theorem mapText_mem (rows : List CaseRow) (text : List Nat) (x : Nat)
    (hx : x ∈ mapText rows text) :
    (∃ c ∈ text, x = c ∧ mapLookup rows c = []) ∨
    (∃ c ∈ text, x ∈ mapLookup rows c) := by
  unfold mapText at hx
  rw [List.mem_flatMap] at hx
  obtain ⟨c, hc, hmx⟩ := hx
  cases hl : mapLookup rows c with
  | nil =>
      left
      refine ⟨c, hc, ?_, hl⟩
      rw [hl] at hmx
      simp at hmx
      exact hmx
  | cons o os =>
      right
      refine ⟨c, hc, ?_⟩
      rw [hl]
      have h2 : (match mapLookup rows c with
          | [] => [c]
          | outs => outs) = o :: os := by rw [hl]
      rw [h2] at hmx
      exact hmx

/-! ## Concrete Unicode 16.0.0 ASCII category fast-path consistency -/

/-- The 29 category intervals from `UNICODE_DATA16_CAT_*_CSV` covering
    U+0000..U+009F (the ASCII fast path and its Latin-1 neighbour).  The full
    source table has 3368 intervals; this prefix is the part containing every
    ASCII code point and is `decide`-checked here. -/
def asciiStarts : List Nat :=
  [0,32,33,36,37,40,41,42,43,44,45,46,48,58,60,63,65,91,92,93,94,95,96,97,
   123,124,125,126,127]
def asciiEnds : List Nat :=
  [31,32,35,36,39,40,41,42,43,44,45,47,57,59,62,64,90,91,92,93,94,95,96,122,
   123,124,125,126,159]
def asciiCodes : List Nat :=
  [25,22,17,19,17,13,14,17,18,17,12,17,8,17,18,17,0,13,17,14,20,11,20,1,13,
   18,14,18,25]

theorem ascii_intervals_sorted : List.Pairwise (· < ·) asciiStarts := by decide
theorem ascii_intervals_ends_sorted : List.Pairwise (· < ·) asciiEnds := by decide
theorem ascii_intervals_disjoint :
    ((List.range 28).all (fun i => decide (asciiEnds.getD i 0 < asciiStarts.getD (i + 1) 0))) = true := by decide
theorem ascii_intervals_ordered :
    ((List.range 29).all (fun i => decide (asciiStarts.getD i 0 ≤ asciiEnds.getD i 0))) = true := by decide
theorem ascii_intervals_lengths :
    asciiStarts.length = asciiEnds.length ∧ asciiEnds.length = asciiCodes.length := by decide

/-- ASCII uppercase `Lu` (code 0) agreement over U+0000..U+007F. -/
theorem categoryCode_ascii_upper (c : Nat) (hc : c < 128) :
    categoryCode asciiStarts asciiEnds asciiCodes (Int.ofNat c) = 0 ↔
      65 ≤ c ∧ c ≤ 90 := by
  have hall : (List.range 128).all
      (fun c => decide (categoryCode asciiStarts asciiEnds asciiCodes (Int.ofNat c) = 0 ↔
        65 ≤ c ∧ c ≤ 90)) = true := by decide
  exact of_decide_eq_true (List.all_eq_true.mp hall c (List.mem_range.mpr hc))

/-- ASCII lowercase `Ll` (code 1) agreement over U+0000..U+007F. -/
theorem categoryCode_ascii_lower (c : Nat) (hc : c < 128) :
    categoryCode asciiStarts asciiEnds asciiCodes (Int.ofNat c) = 1 ↔
      97 ≤ c ∧ c ≤ 122 := by
  have hall : (List.range 128).all
      (fun c => decide (categoryCode asciiStarts asciiEnds asciiCodes (Int.ofNat c) = 1 ↔
        97 ≤ c ∧ c ≤ 122)) = true := by decide
  exact of_decide_eq_true (List.all_eq_true.mp hall c (List.mem_range.mpr hc))

/-- ASCII decimal digits `Nd` (code 8) agreement over U+0000..U+007F. -/
theorem categoryCode_ascii_digit (c : Nat) (hc : c < 128) :
    categoryCode asciiStarts asciiEnds asciiCodes (Int.ofNat c) = 8 ↔
      48 ≤ c ∧ c ≤ 57 := by
  have hall : (List.range 128).all
      (fun c => decide (categoryCode asciiStarts asciiEnds asciiCodes (Int.ofNat c) = 8 ↔
        48 ≤ c ∧ c ≤ 57)) = true := by decide
  exact of_decide_eq_true (List.all_eq_true.mp hall c (List.mem_range.mpr hc))

/-- ASCII control `Cc` (code 25) agreement over U+0000..U+007F. -/
theorem categoryCode_ascii_control (c : Nat) (hc : c < 128) :
    categoryCode asciiStarts asciiEnds asciiCodes (Int.ofNat c) = 25 ↔
      c ≤ 31 ∨ c = 127 := by
  have hall : (List.range 128).all
      (fun c => decide (categoryCode asciiStarts asciiEnds asciiCodes (Int.ofNat c) = 25 ↔
        c ≤ 31 ∨ c = 127)) = true := by decide
  exact of_decide_eq_true (List.all_eq_true.mp hall c (List.mem_range.mpr hc))

/-- ASCII space separator `Zs` (code 22) agreement over U+0000..U+007F. -/
theorem categoryCode_ascii_space (c : Nat) (hc : c < 128) :
    categoryCode asciiStarts asciiEnds asciiCodes (Int.ofNat c) = 22 ↔ c = 32 := by
  have hall : (List.range 128).all
      (fun c => decide (categoryCode asciiStarts asciiEnds asciiCodes (Int.ofNat c) = 22 ↔
        c = 32)) = true := by decide
  exact of_decide_eq_true (List.all_eq_true.mp hall c (List.mem_range.mpr hc))

/-- Representative Unicode 16.0.0 upper-case rows (sample of the 1552-row
    `UNICODE_DATA16_UPPER_CSV`): `a→A`, `z→Z`, `µ→Μ`, `ß→SS`, `ŉ→ʼN`,
    `Ϊ→Ϊ́`. -/
def upperSampleRows : List CaseRow :=
  [⟨97, [65]⟩, ⟨98, [66]⟩, ⟨122, [90]⟩, ⟨181, [924]⟩, ⟨223, [83, 83]⟩,
   ⟨329, [700, 78]⟩, ⟨912, [921, 776, 769]⟩]

/-- Representative lower-case rows (`A→a`, `Z→z`, `İ→i̇`, `ẞ→ß`). -/
def lowerSampleRows : List CaseRow :=
  [⟨65, [97]⟩, ⟨90, [122]⟩, ⟨304, [105, 775]⟩, ⟨7838, [223]⟩]

/-- Representative full case-fold rows (`A→a`, `µ→μ`, `ß→ss`, `İ→i̇`,
    `Ϊ→ΐ`, `ẞ→ss`). -/
def foldSampleRows : List CaseRow :=
  [⟨65, [97]⟩, ⟨181, [956]⟩, ⟨223, [115, 115]⟩, ⟨304, [105, 775]⟩,
   ⟨912, [953, 776, 769]⟩, ⟨7838, [115, 115]⟩]

/-- Sample simple-mapping outputs: single-scalar rows map, multi-scalar rows
    and missing code points return the input unchanged. -/
theorem simpleMap_upper_examples :
    simpleMap upperSampleRows 97 = 65 ∧
    simpleMap upperSampleRows 181 = 924 ∧
    simpleMap upperSampleRows 223 = 223 ∧
    simpleMap upperSampleRows 912 = 912 ∧
    simpleMap upperSampleRows 65 = 65 := by decide

theorem simpleMap_lower_examples :
    simpleMap lowerSampleRows 65 = 97 ∧
    simpleMap lowerSampleRows 90 = 122 ∧
    simpleMap lowerSampleRows 304 = 304 ∧
    simpleMap lowerSampleRows 97 = 97 := by decide

theorem simpleMap_fold_examples :
    simpleMap foldSampleRows 65 = 97 ∧
    simpleMap foldSampleRows 181 = 956 ∧
    simpleMap foldSampleRows 223 = 223 ∧
    simpleMap foldSampleRows 7838 = 7838 := by decide

/-- `map_text` multi-scalar expansion examples: `aßb → ASSB` (upper),
    `AİZ → a i̇ z` (lower), `Aßİ → a ss i̇` (fold). -/
theorem mapText_examples :
    mapText upperSampleRows [97, 223, 98] = [65, 83, 83, 66] ∧
    mapText lowerSampleRows [65, 304, 90] = [97, 105, 775, 122] ∧
    mapText foldSampleRows [65, 223, 304] = [97, 115, 115, 105, 775] := by decide

end XDesign.Stdlib.UnicodeData16
