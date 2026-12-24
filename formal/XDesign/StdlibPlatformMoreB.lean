/-
  XDesign.Stdlib.PlatformMoreB
  ----------------------------
  Lean 4 core-only (`Init`) contract models for additional previously
  unmodeled pure families in the platform/ext standard library:

    * `stdlib/ext/database/sql.x` — `sql_tokenize` (whitespace skipping,
      identifier scanner, number scanner with one optional decimal point and
      negative-number lookahead, single-quoted strings with doubled-quote
      escapes and unterminated errors, `?` parameters, six single-character
      symbols, unexpected-character errors, and tokenizer examples).
      Namespace `XDesign.Stdlib.PlatformMoreB` (top level).
    * `stdlib/platform/net/netip.x` — actual octet-level prefix masking,
      containment, overlap and comparison, plus `incRev`/`decRev` successor
      and predecessor algebra with `nextRaw`/`prevRaw` overflow and inverse
      laws.  Namespace `XDesign.Stdlib.PlatformMoreB.NetIpMore`.
    * `stdlib/platform/net/net.x` — IPv4 mask constructor validation, IP/mask
      bytewise application, classful default mask, and `net_ipnet_contains`
      masking/equality laws with examples.  Namespace
      `XDesign.Stdlib.PlatformMoreB.NetXMore`.

  Complements `StdlibPlatformNetSync`, `StdlibNetPath`,
  `StdlibPlatformNetPathMore`, `StdlibNetOsDebugMore`,
  `StdlibTLSSQLDebugMoreB`, `StdlibTLSSQLUnicodeMore`, `StdlibPathMore`,
  `StdlibDebugPlatformMore` and the other `Stdlib*` ledgers; already-proved
  laws are not repeated.  Runtime FFI, OS effects, full IPv6 text parsing,
  CIDR parsing and mutable byte buffers are abstracted or left as documented
  gaps in `formal/ProofLedgerPlatformMoreB.md`.  Every proof is complete and
  kernel-checked with core Lean tactics; see the ledger for the hygiene
  checklist and dependency summary.
-/
import Init

namespace XDesign.Stdlib.PlatformMoreB


abbrev Str := List Nat

def lit (s : String) : Str := s.toList.map (fun c => c.toNat)

/-! ### SQL tokenizer model (`sql_tokenize`) -/

abbrev IsSpaceC (c : Nat) : Prop := c = 32 ∨ c = 9 ∨ c = 10 ∨ c = 13
abbrev IsIdentStartC (c : Nat) : Prop :=
  (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨ c = 95
abbrev IsIdentCharC (c : Nat) : Prop := IsIdentStartC c ∨ (48 ≤ c ∧ c ≤ 57)
abbrev IsDigitC (c : Nat) : Prop := 48 ≤ c ∧ c ≤ 57
abbrev IsSymbolC (c : Nat) : Prop :=
  c = 42 ∨ c = 40 ∨ c = 41 ∨ c = 44 ∨ c = 59 ∨ c = 61

def isSpaceC (c : Nat) : Bool := decide (IsSpaceC c)
def isIdentStartC (c : Nat) : Bool := decide (IsIdentStartC c)
def isIdentCharC (c : Nat) : Bool := decide (IsIdentCharC c)
def isDigitC (c : Nat) : Bool := decide (IsDigitC c)
def isSymbolC (c : Nat) : Bool := decide (IsSymbolC c)

theorem isSpaceC_true_iff (c : Nat) : isSpaceC c = true ↔ IsSpaceC c := by simp [isSpaceC]
theorem isIdentStartC_true_iff (c : Nat) :
    isIdentStartC c = true ↔ IsIdentStartC c := by simp [isIdentStartC]
theorem isIdentCharC_true_iff (c : Nat) :
    isIdentCharC c = true ↔ IsIdentCharC c := by simp [isIdentCharC]
theorem isDigitC_true_iff (c : Nat) : isDigitC c = true ↔ IsDigitC c := by simp [isDigitC]
theorem isSymbolC_true_iff (c : Nat) : isSymbolC c = true ↔ IsSymbolC c := by
  simp [isSymbolC]

theorem bool_eq_false_of_ne_true {b : Bool} (h : b ≠ true) : b = false := by
  cases b <;> simp_all

/-! #### Identifier scanner -/

def takeIdent : Str → Str × Str
  | [] => ([], [])
  | c :: cs =>
      if isIdentCharC c then
        let r := takeIdent cs
        (c :: r.1, r.2)
      else ([], c :: cs)

theorem takeIdent_spec (s : Str) :
    ((takeIdent s).1 ++ (takeIdent s).2 = s) ∧
    (∀ x ∈ (takeIdent s).1, isIdentCharC x = true) ∧
    (∀ {c : Nat} {cs : Str}, (takeIdent s).2 = c :: cs → isIdentCharC c = false) ∧
    ((∀ x ∈ s, isIdentCharC x = true) → takeIdent s = (s, [])) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · induction s with
    | nil => rfl
    | cons c cs ih =>
        by_cases hc : isIdentCharC c = true
        · rw [takeIdent.eq_2, ite_eq_left hc]
          simp [ih]
        · have hc' : isIdentCharC c = false := bool_eq_false_of_ne_true hc
          have hnc : ¬ (isIdentCharC c = true) := by simp [hc']
          rw [takeIdent.eq_2, ite_eq_right hnc]
          rfl
  · induction s with
    | nil => intro x hx; simp [takeIdent] at hx
    | cons c cs ih =>
        by_cases hc : isIdentCharC c = true
        · rw [takeIdent.eq_2, ite_eq_left hc]
          intro x hx
          simp only [List.mem_cons] at hx
          rcases hx with rfl | hx
          · exact hc
          · exact ih x hx
        · have hc' : isIdentCharC c = false := bool_eq_false_of_ne_true hc
          have hnc : ¬ (isIdentCharC c = true) := by simp [hc']
          rw [takeIdent.eq_2, ite_eq_right hnc]
          intro x hx
          simp at hx
  · induction s with
    | nil => intro c cs h; simp [takeIdent] at h
    | cons x xs ih =>
        intro c cs h
        by_cases hx : isIdentCharC x = true
        · rw [takeIdent.eq_2, ite_eq_left hx] at h
          exact ih h
        · have hx' : isIdentCharC x = false := bool_eq_false_of_ne_true hx
          have hnx : ¬ (isIdentCharC x = true) := by simp [hx']
          rw [takeIdent.eq_2, ite_eq_right hnx] at h
          simp at h
          rcases h with ⟨rfl, rfl⟩
          exact hx'
  · intro h
    induction s with
    | nil => rfl
    | cons c cs ih =>
        have hc : isIdentCharC c = true := h c (by simp)
        have hcs : ∀ y ∈ cs, isIdentCharC y = true := by
          intro y hy
          exact h y (by simp [hy])
        rw [takeIdent.eq_2, ite_eq_left hc, ih hcs]

theorem takeIdent_ident_rest_length_lt {c : Nat} {cs : Str}
    (h : isIdentCharC c = true) :
    (takeIdent (c :: cs)).2.length < (c :: cs).length := by
  have hcat := congrArg List.length (takeIdent_spec (c :: cs)).1
  simp only [List.length_append] at hcat
  have hne : (takeIdent (c :: cs)).1 ≠ [] := by
    rw [takeIdent.eq_2, ite_eq_left h]
    simp
  have hpos : 0 < (takeIdent (c :: cs)).1.length := by
    cases hp : (takeIdent (c :: cs)).1 with
    | nil => exact absurd hp hne
    | cons x xs => simp
  omega

/-! #### Number scanner -/

def dotCount : Str → Nat
  | [] => 0
  | c :: cs => (if c = 46 then 1 else 0) + dotCount cs

def takeNumAux (seenDot : Bool) : Str → Str × Str
  | [] => ([], [])
  | c :: cs =>
      if isDigitC c then
        let r := takeNumAux seenDot cs
        (c :: r.1, r.2)
      else if c = 46 ∧ seenDot = false then
        let r := takeNumAux true cs
        (c :: r.1, r.2)
      else ([], c :: cs)

theorem takeNumAux_spec (seenDot : Bool) (s : Str) :
    ((takeNumAux seenDot s).1 ++ (takeNumAux seenDot s).2 = s) ∧
    (∀ x ∈ (takeNumAux seenDot s).1, isDigitC x = true ∨ x = 46) ∧
    (dotCount (takeNumAux seenDot s).1 ≤ (if seenDot then 0 else 1)) ∧
    ((∀ x ∈ s, isDigitC x = true) → takeNumAux seenDot s = (s, [])) ∧
    (∀ cs : Str, takeNumAux true (46 :: cs) = ([], 46 :: cs)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · induction s generalizing seenDot with
    | nil => rfl
    | cons c cs ih =>
        by_cases hd : isDigitC c = true
        · rw [takeNumAux.eq_2, ite_eq_left hd]
          simp [ih]
        · have hd' : isDigitC c = false := bool_eq_false_of_ne_true hd
          have hnd : ¬ (isDigitC c = true) := by simp [hd']
          by_cases hdot : c = 46 ∧ seenDot = false
          · rw [takeNumAux.eq_2, ite_eq_right hnd, ite_eq_left hdot]
            simp [ih]
          · rw [takeNumAux.eq_2, ite_eq_right hnd, ite_eq_right hdot]
            rfl
  · induction s generalizing seenDot with
    | nil => intro x hx; simp [takeNumAux] at hx
    | cons c cs ih =>
        by_cases hd : isDigitC c = true
        · rw [takeNumAux.eq_2, ite_eq_left hd]
          intro x hx
          simp only [List.mem_cons] at hx
          rcases hx with rfl | hx
          · exact Or.inl hd
          · exact ih seenDot x hx
        · have hd' : isDigitC c = false := bool_eq_false_of_ne_true hd
          have hnd : ¬ (isDigitC c = true) := by simp [hd']
          by_cases hdot : c = 46 ∧ seenDot = false
          · rw [takeNumAux.eq_2, ite_eq_right hnd, ite_eq_left hdot]
            intro x hx
            simp only [List.mem_cons] at hx
            rcases hx with rfl | hx
            · exact Or.inr hdot.1
            · exact ih true x hx
          · rw [takeNumAux.eq_2, ite_eq_right hnd, ite_eq_right hdot]
            intro x hx
            simp at hx
  · induction s generalizing seenDot with
    | nil =>
        rw [takeNumAux.eq_1]
        simp [dotCount]
    | cons c cs ih =>
        by_cases hd : isDigitC c = true
        · have hcne : c ≠ 46 := by
            have hc : IsDigitC c := (isDigitC_true_iff c).mp hd
            omega
          rw [takeNumAux.eq_2, ite_eq_left hd]
          simp only [dotCount, hcne, ite_false, Nat.zero_add]
          exact ih seenDot
        · have hd' : isDigitC c = false := bool_eq_false_of_ne_true hd
          have hnd : ¬ (isDigitC c = true) := by simp [hd']
          by_cases hdot : c = 46 ∧ seenDot = false
          · rcases hdot with ⟨rfl, rfl⟩
            have hd46 : isDigitC 46 = false := by decide
            have hnd46 : ¬ (isDigitC 46 = true) := by simp [hd46]
            have hcond : (46 : Nat) = 46 ∧ (false : Bool) = false := ⟨rfl, rfl⟩
            rw [takeNumAux.eq_2, ite_eq_right hnd46, ite_eq_left hcond]
            have hle0 : dotCount (takeNumAux true cs).1 = 0 := by
              have hle := ih true
              simp at hle
              exact hle
            simp [hle0, dotCount]
          · rw [takeNumAux.eq_2, ite_eq_right hnd, ite_eq_right hdot]
            simp only [dotCount]
            by_cases hs : seenDot = true
            · simp [hs]
            · simp [hs]
  · intro h
    induction s generalizing seenDot with
    | nil => rfl
    | cons c cs ih =>
        have hc : isDigitC c = true := h c (by simp)
        have hcs : ∀ y ∈ cs, isDigitC y = true := by
          intro y hy
          exact h y (by simp [hy])
        rw [takeNumAux.eq_2, ite_eq_left hc, ih seenDot hcs]
  · intro cs
    have hd46 : isDigitC 46 = false := by decide
    have hnd46 : ¬ (isDigitC 46 = true) := by simp [hd46]
    have hcond : ¬ ((46 : Nat) = 46 ∧ (true : Bool) = false) := by
      intro h; simp at h
    rw [takeNumAux.eq_2, ite_eq_right hnd46, ite_eq_right hcond]

theorem takeNumAux_digit_rest_length_lt (seenDot : Bool) {c : Nat} {cs : Str}
    (h : isDigitC c = true) :
    (takeNumAux seenDot (c :: cs)).2.length < (c :: cs).length := by
  have hcat := congrArg List.length (takeNumAux_spec seenDot (c :: cs)).1
  simp only [List.length_append] at hcat
  have hne : (takeNumAux seenDot (c :: cs)).1 ≠ [] := by
    rw [takeNumAux.eq_2, ite_eq_left h]
    simp
  have hpos : 0 < (takeNumAux seenDot (c :: cs)).1.length := by
    cases hp : (takeNumAux seenDot (c :: cs)).1 with
    | nil => exact absurd hp hne
    | cons x xs => simp
  omega

/-! #### String scanner -/

def scanStrAux : Str → Option (Str × Str)
  | [] => none
  | c :: cs =>
      match c with
      | 39 =>
          match cs with
          | [] => some ([], [])
          | 39 :: cs2 =>
              match scanStrAux cs2 with
              | some r => some (39 :: r.1, r.2)
              | none => none
          | d :: ds => some ([], d :: ds)
      | _ =>
          match scanStrAux cs with
          | some r => some (c :: r.1, r.2)
          | none => none

theorem scanStrAux_basic (s : Str) :
    ((∀ x ∈ s, x ≠ 39) → scanStrAux s = none) ∧
    ((∀ x ∈ s, x ≠ 39) → scanStrAux (s ++ [39]) = some (s, [])) ∧
    (∀ content rest : Str, scanStrAux s = some (content, rest) →
      scanStrAux (39 :: 39 :: s) = some (39 :: content, rest)) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    induction s with
    | nil => rfl
    | cons c cs ih =>
        have hc : c ≠ 39 := h c (by simp)
        have hcs : ∀ y ∈ cs, y ≠ 39 := by
          intro y hy
          exact h y (by simp [hy])
        rw [scanStrAux.eq_5 c cs hc, ih hcs]
  · intro h
    induction s with
    | nil => rfl
    | cons c cs ih =>
        have hc : c ≠ 39 := h c (by simp)
        have hcs : ∀ y ∈ cs, y ≠ 39 := by
          intro y hy
          exact h y (by simp [hy])
        rw [List.cons_append, scanStrAux.eq_5 c (cs ++ [39]) hc]
        show (match scanStrAux (cs ++ [39]) with
          | some r => some (c :: r.1, r.2)
          | none => none) = some (c :: cs, [])
        rw [ih hcs]
  · intro content rest h
    rw [scanStrAux.eq_3 s, h]

theorem scanStrAux_some_length_lt (s content rest : Str)
    (h : scanStrAux s = some (content, rest)) : rest.length < s.length := by
  have aux : ∀ n : Nat, ∀ (t : Str), t.length ≤ n → ∀ (ct rt : Str),
      scanStrAux t = some (ct, rt) → rt.length < t.length := by
    intro n
    induction n with
    | zero =>
        intro t ht ct rt h
        cases t with
        | nil =>
            rw [scanStrAux.eq_1] at h
            simp at h
        | cons c cs => simp at ht
    | succ n ih =>
        intro t ht ct rt h
        cases t with
        | nil =>
            rw [scanStrAux.eq_1] at h
            simp at h
        | cons c cs =>
            by_cases hq : c = 39
            · subst hq
              cases cs with
              | nil =>
                  rw [scanStrAux.eq_2] at h
                  simp at h
                  rcases h with ⟨_, rfl⟩
                  simp
              | cons d ds =>
                  by_cases hd : d = 39
                  · subst hd
                    rw [scanStrAux.eq_3 ds] at h
                    cases hrec : scanStrAux ds with
                    | none => simp [hrec] at h
                    | some r =>
                        rcases r with ⟨ct', rt'⟩
                        simp [hrec] at h
                        rcases h with ⟨rfl, rfl⟩
                        have hlen : ds.length ≤ n := by
                          simp only [List.length_cons] at ht
                          omega
                        have := ih ds hlen ct' rt' hrec
                        simp only [List.length_cons]
                        omega
                  · have hd' : d ≠ 39 := hd
                    rw [scanStrAux.eq_4 d ds hd'] at h
                    simp at h
                    rcases h with ⟨_, rfl⟩
                    simp only [List.length_cons]
                    omega
            · have hq' : c ≠ 39 := hq
              rw [scanStrAux.eq_5 c cs hq'] at h
              cases hrec : scanStrAux cs with
              | none => simp [hrec] at h
              | some r =>
                  rcases r with ⟨ct', rt'⟩
                  simp [hrec] at h
                  rcases h with ⟨rfl, rfl⟩
                  have hlen : cs.length ≤ n := by
                    simp only [List.length_cons] at ht
                    omega
                  have := ih cs hlen ct' rt' hrec
                  simp only [List.length_cons]
                  omega
  exact aux s.length s (Nat.le_refl _) content rest h

theorem identStart_imp_char (c : Nat) (h : isIdentStartC c = true) :
    isIdentCharC c = true := by
  have hs : IsIdentStartC c := (isIdentStartC_true_iff c).mp h
  exact (isIdentCharC_true_iff c).mpr (Or.inl hs)

/-! #### Tokenizer -/

inductive SqlTokKind where
  | id | number | str | param | symbol
deriving DecidableEq, Repr

structure SqlToken where
  kind : SqlTokKind
  text : Str
deriving DecidableEq, Repr

abbrev ekInvalidInput : Nat := 3
def msgUnterminated : Str := lit "sql: unterminated string literal"
def msgUnexpected : Str := lit "sql: unexpected character in query"

inductive SqlTokResult where
  | ok (tokens : List SqlToken)
  | err (kind : Nat) (msg : Str)
deriving DecidableEq, Repr

def prepend (t : SqlToken) : SqlTokResult → SqlTokResult
  | .ok ts => .ok (t :: ts)
  | .err k m => .err k m

def tokenize : Str → SqlTokResult
  | [] => .ok []
  | c :: cs =>
      if isSpaceC c = true then
        tokenize cs
      else if isIdentStartC c = true then
        let r := takeIdent (c :: cs)
        prepend ⟨SqlTokKind.id, r.1⟩ (tokenize r.2)
      else if isDigitC c = true then
        let r := takeNumAux false (c :: cs)
        prepend ⟨SqlTokKind.number, r.1⟩ (tokenize r.2)
      else if c = 45 then
        match cs with
        | d :: ds =>
            if isDigitC d = true then
              let r := takeNumAux false (d :: ds)
              prepend ⟨SqlTokKind.number, 45 :: r.1⟩ (tokenize r.2)
            else .err ekInvalidInput msgUnexpected
        | [] => .err ekInvalidInput msgUnexpected
      else if c = 39 then
        match _hscan : scanStrAux cs with
        | some r => prepend ⟨SqlTokKind.str, r.1⟩ (tokenize r.2)
        | none => .err ekInvalidInput msgUnterminated
      else if c = 63 then
        prepend ⟨SqlTokKind.param, [63]⟩ (tokenize cs)
      else if isSymbolC c = true then
        prepend ⟨SqlTokKind.symbol, [c]⟩ (tokenize cs)
      else .err ekInvalidInput msgUnexpected
termination_by s => s.length
decreasing_by
  all_goals simp_wf
  · have hstart : isIdentStartC c = true := by assumption
    have hlt := takeIdent_ident_rest_length_lt (c := c) (cs := cs) (identStart_imp_char c hstart)
    simp only [List.length_cons] at hlt ⊢
    omega
  · have hdig : isDigitC c = true := by assumption
    have hlt := takeNumAux_digit_rest_length_lt false (c := c) (cs := cs) hdig
    simp only [List.length_cons] at hlt ⊢
    omega
  · have hdig : isDigitC d = true := by assumption
    have hlt := takeNumAux_digit_rest_length_lt false (c := d) (cs := ds) hdig
    simp only [List.length_cons] at hlt ⊢
    omega
  · have hlt := scanStrAux_some_length_lt cs r.1 r.2 _hscan
    omega



theorem sql_predicate_exclusions (c : Nat) :
    (isIdentStartC c = true → ¬ (isSpaceC c = true)) ∧
    (isDigitC c = true → ¬ (isSpaceC c = true) ∧ ¬ (isIdentStartC c = true)) ∧
    (isSymbolC c = true → ¬ (isSpaceC c = true) ∧ ¬ (isIdentStartC c = true) ∧
      ¬ (isDigitC c = true) ∧ c ≠ 45 ∧ c ≠ 39 ∧ c ≠ 63) := by
  refine ⟨?_, ?_, ?_⟩
  · intro h hs
    have hi := (isIdentStartC_true_iff c).mp h
    have hsp := (isSpaceC_true_iff c).mp hs
    unfold IsIdentStartC at hi
    unfold IsSpaceC at hsp
    omega
  · intro h
    have hd := (isDigitC_true_iff c).mp h
    constructor
    · intro hs
      have hsp := (isSpaceC_true_iff c).mp hs
      unfold IsDigitC at hd
      unfold IsSpaceC at hsp
      omega
    · intro hi
      have his := (isIdentStartC_true_iff c).mp hi
      unfold IsDigitC at hd
      unfold IsIdentStartC at his
      omega
  · intro h
    rcases (isSymbolC_true_iff c).mp h with rfl | rfl | rfl | rfl | rfl | rfl <;> decide

theorem sql_tokenize_nil : tokenize [] = .ok [] := tokenize.eq_1

theorem sql_tokenize_space {c : Nat} {cs : Str} (h : isSpaceC c = true) :
    tokenize (c :: cs) = tokenize cs := by
  cases cs with
  | nil => rw [tokenize.eq_3, ite_eq_left h]
  | cons d ds => rw [tokenize.eq_2, ite_eq_left h]

theorem sql_tokenize_ident {c : Nat} {cs : Str} (h : isIdentStartC c = true) :
    tokenize (c :: cs) =
      prepend ⟨SqlTokKind.id, (takeIdent (c :: cs)).1⟩ (tokenize (takeIdent (c :: cs)).2) := by
  have hns : ¬ (isSpaceC c = true) := (sql_predicate_exclusions c).1 h
  cases cs with
  | nil => rw [tokenize.eq_3, ite_eq_right hns, ite_eq_left h]
  | cons d ds => rw [tokenize.eq_2, ite_eq_right hns, ite_eq_left h]

theorem sql_tokenize_number {c : Nat} {cs : Str} (h : isDigitC c = true) :
    tokenize (c :: cs) =
      prepend ⟨SqlTokKind.number, (takeNumAux false (c :: cs)).1⟩
        (tokenize (takeNumAux false (c :: cs)).2) := by
  have hex := (sql_predicate_exclusions c).2.1 h
  cases cs with
  | nil => rw [tokenize.eq_3, ite_eq_right hex.1, ite_eq_right hex.2, ite_eq_left h]
  | cons d ds => rw [tokenize.eq_2, ite_eq_right hex.1, ite_eq_right hex.2, ite_eq_left h]

theorem sql_tokenize_negative {d : Nat} {ds : Str} (h : isDigitC d = true) :
    tokenize (45 :: d :: ds) =
      prepend ⟨SqlTokKind.number, 45 :: (takeNumAux false (d :: ds)).1⟩
        (tokenize (takeNumAux false (d :: ds)).2) := by
  have hsp : ¬ (isSpaceC 45 = true) := by decide
  have his : ¬ (isIdentStartC 45 = true) := by decide
  have hdig : ¬ (isDigitC 45 = true) := by decide
  rw [tokenize.eq_2, ite_eq_right hsp, ite_eq_right his, ite_eq_right hdig,
    ite_eq_left (by decide : (45 : Nat) = 45)]
  simp only
  rw [ite_eq_left h]

theorem sql_tokenize_negative_non_digit {d : Nat} {ds : Str} (h : isDigitC d = false) :
    tokenize (45 :: d :: ds) = .err ekInvalidInput msgUnexpected := by
  have hsp : ¬ (isSpaceC 45 = true) := by decide
  have his : ¬ (isIdentStartC 45 = true) := by decide
  have hdig : ¬ (isDigitC 45 = true) := by decide
  have hnd : ¬ (isDigitC d = true) := by simp [h]
  rw [tokenize.eq_2, ite_eq_right hsp, ite_eq_right his, ite_eq_right hdig,
    ite_eq_left (by decide : (45 : Nat) = 45)]
  simp only
  rw [ite_eq_right hnd]

theorem sql_tokenize_dash_end :
    tokenize [45] = .err ekInvalidInput msgUnexpected := by
  have hsp : ¬ (isSpaceC 45 = true) := by decide
  have his : ¬ (isIdentStartC 45 = true) := by decide
  have hdig : ¬ (isDigitC 45 = true) := by decide
  rw [tokenize.eq_3, ite_eq_right hsp, ite_eq_right his, ite_eq_right hdig,
    ite_eq_left (by decide : (45 : Nat) = 45)]

theorem sql_tokenize_string {cs content rest : Str}
    (h : scanStrAux cs = some (content, rest)) :
    tokenize (39 :: cs) =
      prepend ⟨SqlTokKind.str, content⟩ (tokenize rest) := by
  have hsp : ¬ (isSpaceC 39 = true) := by decide
  have his : ¬ (isIdentStartC 39 = true) := by decide
  have hdig : ¬ (isDigitC 39 = true) := by decide
  have hne : ¬ (39 : Nat) = 45 := by decide
  cases cs with
  | nil =>
      rw [scanStrAux.eq_1] at h
      simp at h
  | cons d ds =>
      rw [tokenize.eq_2, ite_eq_right hsp, ite_eq_right his, ite_eq_right hdig,
        ite_eq_right (by simp [hne]), ite_eq_left (by decide : (39 : Nat) = 39)]
      show (match _h : scanStrAux (d :: ds) with
        | some r => prepend ⟨SqlTokKind.str, r.1⟩ (tokenize r.2)
        | none => .err ekInvalidInput msgUnterminated) =
        prepend ⟨SqlTokKind.str, content⟩ (tokenize rest)
      rw [h]

theorem sql_tokenize_unterminated {cs : Str} (h : scanStrAux cs = none) :
    tokenize (39 :: cs) = .err ekInvalidInput msgUnterminated := by
  have hsp : ¬ (isSpaceC 39 = true) := by decide
  have his : ¬ (isIdentStartC 39 = true) := by decide
  have hdig : ¬ (isDigitC 39 = true) := by decide
  have hne : ¬ (39 : Nat) = 45 := by decide
  cases cs with
  | nil =>
      rw [tokenize.eq_3, ite_eq_right hsp, ite_eq_right his, ite_eq_right hdig,
        ite_eq_right (by simp [hne]), ite_eq_left (by decide : (39 : Nat) = 39)]
      show (match _h : scanStrAux [] with
        | some r => prepend ⟨SqlTokKind.str, r.1⟩ (tokenize r.2)
        | none => .err ekInvalidInput msgUnterminated) = .err ekInvalidInput msgUnterminated
      rw [h]
  | cons d ds =>
      rw [tokenize.eq_2, ite_eq_right hsp, ite_eq_right his, ite_eq_right hdig,
        ite_eq_right (by simp [hne]), ite_eq_left (by decide : (39 : Nat) = 39)]
      show (match _h : scanStrAux (d :: ds) with
        | some r => prepend ⟨SqlTokKind.str, r.1⟩ (tokenize r.2)
        | none => .err ekInvalidInput msgUnterminated) = .err ekInvalidInput msgUnterminated
      rw [h]

theorem sql_tokenize_param {cs : Str} :
    tokenize (63 :: cs) = prepend ⟨SqlTokKind.param, [63]⟩ (tokenize cs) := by
  have hsp : ¬ (isSpaceC 63 = true) := by decide
  have his : ¬ (isIdentStartC 63 = true) := by decide
  have hdig : ¬ (isDigitC 63 = true) := by decide
  have hne45 : ¬ (63 : Nat) = 45 := by decide
  have hne39 : ¬ (63 : Nat) = 39 := by decide
  cases cs with
  | nil =>
      rw [tokenize.eq_3, ite_eq_right hsp, ite_eq_right his, ite_eq_right hdig,
        ite_eq_right (by simp [hne45]), ite_eq_right (by simp [hne39]),
        ite_eq_left (by decide : (63 : Nat) = 63)]
  | cons d ds =>
      rw [tokenize.eq_2, ite_eq_right hsp, ite_eq_right his, ite_eq_right hdig,
        ite_eq_right (by simp [hne45]), ite_eq_right (by simp [hne39]),
        ite_eq_left (by decide : (63 : Nat) = 63)]

theorem sql_tokenize_symbol {c : Nat} {cs : Str} (h : isSymbolC c = true) :
    tokenize (c :: cs) = prepend ⟨SqlTokKind.symbol, [c]⟩ (tokenize cs) := by
  have hex := (sql_predicate_exclusions c).2.2 h
  have hne45 : ¬ c = 45 := hex.2.2.2.1
  have hne39 : ¬ c = 39 := hex.2.2.2.2.1
  have hne63 : ¬ c = 63 := hex.2.2.2.2.2
  cases cs with
  | nil =>
      rw [tokenize.eq_3, ite_eq_right hex.1, ite_eq_right hex.2.1, ite_eq_right hex.2.2.1,
        ite_eq_right (by simp [hne45]), ite_eq_right (by simp [hne39]),
        ite_eq_right (by simp [hne63]), ite_eq_left h]
  | cons d ds =>
      rw [tokenize.eq_2, ite_eq_right hex.1, ite_eq_right hex.2.1, ite_eq_right hex.2.2.1,
        ite_eq_right (by simp [hne45]), ite_eq_right (by simp [hne39]),
        ite_eq_right (by simp [hne63]), ite_eq_left h]

theorem sql_tokenize_unexpected {c : Nat} {cs : Str}
    (hsp : ¬ (isSpaceC c = true)) (his : ¬ (isIdentStartC c = true))
    (hdig : ¬ (isDigitC c = true)) (hdash : c ≠ 45) (hq : c ≠ 39)
    (hparam : c ≠ 63) (hsym : ¬ (isSymbolC c = true)) :
    tokenize (c :: cs) = .err ekInvalidInput msgUnexpected := by
  cases cs with
  | nil =>
      rw [tokenize.eq_3, ite_eq_right hsp, ite_eq_right his, ite_eq_right hdig,
        ite_eq_right (by simp [hdash]), ite_eq_right (by simp [hq]),
        ite_eq_right (by simp [hparam]), ite_eq_right hsym]
  | cons d ds =>
      rw [tokenize.eq_2, ite_eq_right hsp, ite_eq_right his, ite_eq_right hdig,
        ite_eq_right (by simp [hdash]), ite_eq_right (by simp [hq]),
        ite_eq_right (by simp [hparam]), ite_eq_right hsym]

theorem sql_tokenize_examples :
    tokenize [] = .ok [] ∧
    tokenize [97] = .ok [⟨SqlTokKind.id, [97]⟩] ∧
    tokenize [49, 46, 53] = .ok [⟨SqlTokKind.number, [49, 46, 53]⟩] ∧
    tokenize (45 :: [49, 50]) = .ok [⟨SqlTokKind.number, [45, 49, 50]⟩] ∧
    tokenize [63] = .ok [⟨SqlTokKind.param, [63]⟩] ∧
    tokenize [42] = .ok [⟨SqlTokKind.symbol, [42]⟩] ∧
    tokenize [64] = .err ekInvalidInput msgUnexpected ∧
    tokenize (39 :: [97, 39]) = .ok [⟨SqlTokKind.str, [97]⟩] ∧
    tokenize (39 :: [97]) = .err ekInvalidInput msgUnterminated := by
  have hid : isIdentStartC 97 = true := by decide
  have hidTake : takeIdent [97] = ([97], []) := by
    have hchars : ∀ x ∈ ([97] : Str), isIdentCharC x = true := by
      intro x hx
      simp at hx
      subst hx
      decide
    exact (takeIdent_spec [97]).2.2.2 hchars
  have hnum : isDigitC 49 = true := by decide
  have hnumTake : takeNumAux false [49, 46, 53] = ([49, 46, 53], []) := by decide
  have hneg : isDigitC 49 = true := by decide
  have hnegTake : takeNumAux false [49, 50] = ([49, 50], []) := by decide
  have hquoteNone : scanStrAux [97] = none := by
    exact (scanStrAux_basic [97]).1 (by
      intro x hx
      simp at hx
      omega)
  have hquoteSome : scanStrAux [97, 39] = some ([97], []) := by
    have h := (scanStrAux_basic [97]).2.1 (by
      intro x hx
      simp at hx
      omega)
    simpa using h
  refine ⟨sql_tokenize_nil, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · rw [sql_tokenize_ident hid, hidTake]
    simp [sql_tokenize_nil, prepend]
  · rw [sql_tokenize_number hnum, hnumTake]
    simp [sql_tokenize_nil, prepend]
  · rw [sql_tokenize_negative hneg, hnegTake]
    simp [sql_tokenize_nil, prepend]
  · rw [sql_tokenize_param]
    simp [sql_tokenize_nil, prepend]
  · rw [sql_tokenize_symbol (c := 42) (by decide)]
    simp [sql_tokenize_nil, prepend]
  · rw [sql_tokenize_unexpected (c := 64) (cs := []) (by decide) (by decide) (by decide)
      (by decide) (by decide) (by decide) (by decide)]
  · rw [sql_tokenize_string hquoteSome]
    simp [sql_tokenize_nil, prepend]
  · rw [sql_tokenize_unterminated hquoteNone]


/-! ## NetIP actual prefix / address successor model (`netip.x`) -/

namespace NetIpMore

abbrev Str := List Nat
abbrev Bytes := List Nat

structure RawAddr where
  valid : Bool
  is6 : Bool
  octets : Bytes
  zone : Str
deriving DecidableEq, Repr

structure PrefixM where
  addr : RawAddr
  bits : Int
  valid : Bool
deriving DecidableEq, Repr

def invalidRaw : RawAddr :=
  { valid := false, is6 := false, octets := [], zone := [] }

def invalidPrefix : PrefixM :=
  { addr := invalidRaw, bits := -1, valid := false }

def rawBitLength (r : RawAddr) : Int :=
  if r.valid then (if r.is6 then 128 else 32) else 0

def prefixIsValid (p : PrefixM) : Bool :=
  p.valid && p.addr.valid && decide (0 ≤ p.bits ∧ p.bits ≤ rawBitLength p.addr)

def maskByteTop (kept b : Nat) : Nat :=
  if kept = 0 then 0
  else if kept ≥ 8 then b % 256
  else (b % 256 / 2 ^ (8 - kept)) * 2 ^ (8 - kept)

def keepAt (bits i : Nat) : Nat :=
  if bits ≤ i * 8 then 0
  else if (i + 1) * 8 ≤ bits then 8
  else bits - i * 8

def maskOctetsAux (bits : Nat) : Nat → Bytes → Bytes
  | _, [] => []
  | i, b :: bs => maskByteTop (keepAt bits i) b :: maskOctetsAux bits (i + 1) bs

def maskOctets (bits : Nat) (bs : Bytes) : Bytes :=
  maskOctetsAux bits 0 bs

def prefixMasked (p : PrefixM) : PrefixM :=
  if !prefixIsValid p then invalidPrefix
  else
    let r := p.addr
    let out := maskOctets p.bits.toNat r.octets
    { addr := { valid := true, is6 := r.is6, octets := out, zone := [] },
      bits := p.bits, valid := true }

theorem netip_mask_octets_laws :
    (∀ kept b : Nat, maskByteTop kept b < 256) ∧
    (∀ kept b : Nat, maskByteTop kept (maskByteTop kept b) = maskByteTop kept b) ∧
    (∀ (bits : Nat) (bs : Bytes), (maskOctets bits bs).length = bs.length) ∧
    (∀ (bits : Nat) (bs : Bytes), ∀ x ∈ maskOctets bits bs, x < 256) := by
  have hlt : ∀ kept b : Nat, maskByteTop kept b < 256 := by
    intro kept b
    unfold maskByteTop
    by_cases h0 : kept = 0
    · simp [h0]
    · by_cases h8 : kept ≥ 8
      · simp [h0, h8, Nat.mod_lt _ (by decide : 0 < 256)]
      · simp only [h0, h8, ite_false]
        have hb : b % 256 < 256 := Nat.mod_lt _ (by decide : 0 < 256)
        have hp : 0 < 2 ^ (8 - kept) := Nat.pow_pos (by decide)
        have hle : b % 256 / 2 ^ (8 - kept) * 2 ^ (8 - kept) ≤ b % 256 :=
          Nat.div_mul_le_self _ _
        omega
  have hidem : ∀ kept b : Nat, maskByteTop kept (maskByteTop kept b) = maskByteTop kept b := by
    intro kept b
    unfold maskByteTop
    by_cases h0 : kept = 0
    · simp [h0]
    · by_cases h8 : kept ≥ 8
      · simp [h0, h8]
      · simp only [h0, h8, ite_false]
        have hp : 0 < 2 ^ (8 - kept) := Nat.pow_pos (by decide)
        have hxlt : b % 256 < 256 := Nat.mod_lt _ (by decide : 0 < 256)
        have hprod : b % 256 / 2 ^ (8 - kept) * 2 ^ (8 - kept) ≤ b % 256 :=
          Nat.div_mul_le_self _ _
        have hprodlt : b % 256 / 2 ^ (8 - kept) * 2 ^ (8 - kept) < 256 := by omega
        rw [Nat.mod_eq_of_lt hprodlt]
        rw [Nat.mul_div_cancel _ hp]
  have hlenAux : ∀ (bits : Nat) (i : Nat) (bs : Bytes),
      (maskOctetsAux bits i bs).length = bs.length := by
    intro bits i bs
    induction bs generalizing bits i with
    | nil => rfl
    | cons b bs ih =>
        unfold maskOctetsAux
        simp [ih]
  have hmemAux : ∀ (bits : Nat) (i : Nat) (bs : Bytes),
      ∀ x ∈ maskOctetsAux bits i bs, x < 256 := by
    intro bits i bs
    induction bs generalizing bits i with
    | nil => intro x hx; simp [maskOctetsAux] at hx
    | cons b bs ih =>
        unfold maskOctetsAux
        intro x hx
        simp only [List.mem_cons] at hx
        rcases hx with rfl | hx
        · exact hlt _ b
        · exact ih bits (i + 1) x hx
  refine ⟨hlt, hidem, ?_, ?_⟩
  · intro bits bs
    exact hlenAux bits 0 bs
  · intro bits bs
    exact hmemAux bits 0 bs

theorem netip_prefix_masked_invalid (p : PrefixM) (h : prefixIsValid p = false) :
    prefixMasked p = invalidPrefix := by
  simp [prefixMasked, h]

theorem netip_prefix_masked_valid_fields (p : PrefixM) (h : prefixIsValid p = true) :
    (prefixMasked p).valid = true ∧
    (prefixMasked p).addr.valid = true ∧
    (prefixMasked p).addr.is6 = p.addr.is6 ∧
    (prefixMasked p).addr.zone = [] ∧
    (prefixMasked p).bits = p.bits ∧
    (prefixMasked p).addr.octets.length = p.addr.octets.length := by
  have hspec : prefixIsValid p = true := h
  have hfalse : (!prefixIsValid p) = false := by simp [h]
  simp [prefixMasked, hfalse]
  exact (netip_mask_octets_laws).2.2.1 p.bits.toNat p.addr.octets

theorem netip_prefix_masked_idempotent (p : PrefixM) (h : prefixIsValid p = true) :
    prefixMasked (prefixMasked p) = prefixMasked p := by
  have hpy : (prefixMasked p).valid = true := (netip_prefix_masked_valid_fields p h).1
  have hav : (prefixMasked p).addr.valid = true := (netip_prefix_masked_valid_fields p h).2.1
  have hbits : (prefixMasked p).bits = p.bits := (netip_prefix_masked_valid_fields p h).2.2.2.2.1
  have his6 : (prefixMasked p).addr.is6 = p.addr.is6 := (netip_prefix_masked_valid_fields p h).2.2.1
  have hspec : p.valid = true ∧ p.addr.valid = true ∧ 0 ≤ p.bits ∧ p.bits ≤ rawBitLength p.addr := by
    have hh := h
    unfold prefixIsValid at hh
    simp only [Bool.and_eq_true, decide_eq_true_eq] at hh
    rcases hh with ⟨⟨hpv, hpa⟩, hb⟩
    exact ⟨hpv, hpa, hb.1, hb.2⟩
  have hraw : rawBitLength (prefixMasked p).addr = rawBitLength p.addr := by
    unfold rawBitLength
    simp [hav, his6, hspec.2.1]
  have hvalid : prefixIsValid (prefixMasked p) = true := by
    unfold prefixIsValid
    simp [hpy, hav, hraw, hbits, hspec.2.2.1, hspec.2.2.2]
  have hfalse : (!prefixIsValid p) = false := by simp [h]
  have hidemAux : ∀ (bits : Nat) (i : Nat) (bs : Bytes),
      maskOctetsAux bits i (maskOctetsAux bits i bs) = maskOctetsAux bits i bs := by
    intro bits i bs
    induction bs generalizing bits i with
    | nil => rfl
    | cons b bs ih =>
        change maskByteTop (keepAt bits i) (maskByteTop (keepAt bits i) b) ::
          maskOctetsAux bits (i + 1) (maskOctetsAux bits (i + 1) bs) =
          maskByteTop (keepAt bits i) b :: maskOctetsAux bits (i + 1) bs
        rw [(netip_mask_octets_laws).2.1 (keepAt bits i) b, ih bits (i + 1)]
  have hvm : prefixMasked p =
      PrefixM.mk (RawAddr.mk true p.addr.is6
        (maskOctets p.bits.toNat p.addr.octets) []) p.bits true := by
    unfold prefixMasked
    simp only [hfalse, Bool.false_eq_true, ite_false]
  rw [hvm] at hvalid ⊢
  unfold prefixMasked
  simp only [hvalid, Bool.not_true, Bool.false_eq_true, ite_false]
  simp only [maskOctets, hidemAux]

def prefixContains (p : PrefixM) (ip : RawAddr) : Bool :=
  prefixIsValid p &&
  ip.valid &&
  decide (ip.zone = []) &&
  decide (p.addr.is6 = ip.is6) &&
  decide (rawBitLength p.addr = rawBitLength ip) &&
  decide (maskOctets p.bits.toNat p.addr.octets = maskOctets p.bits.toNat ip.octets)

theorem netip_prefix_contains_rejects (p : PrefixM) (ip : RawAddr) :
    (prefixIsValid p = false → prefixContains p ip = false) ∧
    (ip.valid = false → prefixContains p ip = false) ∧
    (ip.zone ≠ [] → prefixContains p ip = false) ∧
    (p.addr.is6 ≠ ip.is6 → prefixContains p ip = false) ∧
    (rawBitLength p.addr ≠ rawBitLength ip → prefixContains p ip = false) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;> intro h
  · simp [prefixContains, h]
  · simp [prefixContains, h]
  · simp [prefixContains, h]
  · simp [prefixContains, h]
  · simp [prefixContains, h]

theorem netip_prefix_contains_self (p : PrefixM) (h : prefixIsValid p = true)
    (hz : p.addr.zone = []) : prefixContains p p.addr = true := by
  have hspec : p.addr.valid = true := by
    unfold prefixIsValid at h
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h
    exact h.1.2
  simp [prefixContains, h, hspec, hz]

theorem netip_prefix_contains_iff_mask (p : PrefixM) (ip : RawAddr)
    (hval : prefixIsValid p = true) (hipv : ip.valid = true) (hz : ip.zone = [])
    (hf : p.addr.is6 = ip.is6) (hl : rawBitLength p.addr = rawBitLength ip) :
    prefixContains p ip = true ↔
      maskOctets p.bits.toNat p.addr.octets = maskOctets p.bits.toNat ip.octets := by
  simp [prefixContains, hval, hipv, hz, hf, hl]

def prefixOverlaps (p q : PrefixM) : Bool :=
  prefixIsValid p && prefixIsValid q &&
  decide (p.addr.is6 = q.addr.is6) &&
  decide (maskOctets (Nat.min p.bits.toNat q.bits.toNat) p.addr.octets =
          maskOctets (Nat.min p.bits.toNat q.bits.toNat) q.addr.octets)

theorem netip_prefix_overlaps_laws :
    (∀ p q : PrefixM, prefixOverlaps p q = prefixOverlaps q p) ∧
    (∀ p q : PrefixM, prefixIsValid p = false → prefixOverlaps p q = false) ∧
    (∀ p q : PrefixM, prefixIsValid q = false → prefixOverlaps p q = false) ∧
    (∀ p : PrefixM, prefixIsValid p = true → prefixOverlaps p p = true) ∧
    (∀ p q : PrefixM, p.addr.is6 ≠ q.addr.is6 → prefixOverlaps p q = false) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro p q
    unfold prefixOverlaps
    have hmin : p.bits.toNat.min q.bits.toNat = q.bits.toNat.min p.bits.toNat :=
      Nat.min_comm p.bits.toNat q.bits.toNat
    rw [hmin]
    simp [Bool.and_comm, Bool.and_left_comm, eq_comm]
  · intro p q h
    simp [prefixOverlaps, h]
  · intro p q h
    simp [prefixOverlaps, h]
  · intro p h
    simp [prefixOverlaps, h]
  · intro p q h
    simp [prefixOverlaps, h]

def prefixBitsInt (p : PrefixM) : Int := if p.valid then p.bits else -1

def prefixCompare (addrCmp : RawAddr → RawAddr → Int) (p q : PrefixM) : Int :=
  let c := addrCmp (prefixMasked p).addr (prefixMasked q).addr
  if c ≠ 0 then c
  else
    let bp := prefixBitsInt p
    let bq := prefixBitsInt q
    if bp < bq then -1
    else if bq < bp then 1
    else addrCmp p.addr q.addr

theorem netip_prefix_compare_laws (addrCmp : RawAddr → RawAddr → Int)
    (hrefl : ∀ r : RawAddr, addrCmp r r = 0) :
    (∀ p q : PrefixM,
      addrCmp (prefixMasked p).addr (prefixMasked q).addr ≠ 0 →
      prefixCompare addrCmp p q = addrCmp (prefixMasked p).addr (prefixMasked q).addr) ∧
    (∀ p q : PrefixM,
      addrCmp (prefixMasked p).addr (prefixMasked q).addr = 0 →
      prefixBitsInt p < prefixBitsInt q → prefixCompare addrCmp p q = -1) ∧
    (∀ p q : PrefixM,
      addrCmp (prefixMasked p).addr (prefixMasked q).addr = 0 →
      prefixBitsInt q < prefixBitsInt p → prefixCompare addrCmp p q = 1) ∧
    (∀ p q : PrefixM,
      addrCmp (prefixMasked p).addr (prefixMasked q).addr = 0 →
      prefixBitsInt p = prefixBitsInt q →
      prefixCompare addrCmp p q = addrCmp p.addr q.addr) ∧
    (∀ p : PrefixM, prefixCompare addrCmp p p = 0) := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · intro p q h
    unfold prefixCompare
    simp [h]
  · intro p q hm hlt
    unfold prefixCompare
    simp [hm, hlt]
  · intro p q hm hgt
    unfold prefixCompare
    have hnotlt : ¬ prefixBitsInt p < prefixBitsInt q := by omega
    simp [hm, hnotlt, hgt]
  · intro p q hm hb
    unfold prefixCompare
    have hnotlt : ¬ prefixBitsInt p < prefixBitsInt q := by omega
    have hnotgt : ¬ prefixBitsInt q < prefixBitsInt p := by omega
    simp [hm, hnotlt, hnotgt]
  · intro p
    unfold prefixCompare
    have hz : addrCmp (prefixMasked p).addr (prefixMasked p).addr = 0 := hrefl _
    rw [hz]
    simp only [ne_eq, not_true_eq_false, ite_false]
    cases hv : p.valid with
    | false => simp [prefixBitsInt, hv, hrefl p.addr]
    | true => simp [prefixBitsInt, hv, hrefl p.addr]


def incRev : Bytes → Option Bytes
  | [] => none
  | x :: xs =>
      if x % 256 < 255 then some ((x % 256 + 1) :: xs)
      else
        match incRev xs with
        | some rest => some (0 :: rest)
        | none => none

def decRev : Bytes → Option Bytes
  | [] => none
  | x :: xs =>
      if 0 < x % 256 then some ((x % 256 - 1) :: xs)
      else
        match decRev xs with
        | some rest => some (255 :: rest)
        | none => none

theorem netip_incRev_laws :
    (∀ bs : Bytes, incRev bs = none ↔ ∀ b ∈ bs, b % 256 = 255) ∧
    (∀ bs out : Bytes, incRev bs = some out → out.length = bs.length) ∧
    (∀ bs out : Bytes, incRev bs = some out → (∀ b ∈ bs, b < 256) → ∀ b ∈ out, b < 256) ∧
    (∀ bs out : Bytes, incRev bs = some out → (∀ b ∈ bs, b < 256) → decRev out = some bs) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro bs
    induction bs with
    | nil => simp [incRev]
    | cons x xs ih =>
        by_cases hx : x % 256 < 255
        · have hxne : x % 256 ≠ 255 := by omega
          constructor
          · intro h
            rw [incRev.eq_2, ite_eq_left hx] at h
            simp at h
          · intro hall
            have := hall x (by simp)
            omega
        · have hx255 : x % 256 = 255 := by
            have hlt := Nat.mod_lt x (by decide : 0 < 256)
            omega
          rw [incRev.eq_2, ite_eq_right hx]
          constructor
          · intro h
            cases hrec : incRev xs with
            | none =>
                simp only [hrec] at h
                intro b hb
                simp only [List.mem_cons] at hb
                rcases hb with rfl | hb
                · exact hx255
                · exact ih.mp hrec b hb
            | some rest => simp [hrec] at h
          · intro hall
            have htail : ∀ b ∈ xs, b % 256 = 255 := fun b hb => hall b (by simp [hb])
            rw [ih.mpr htail]
  · intro bs out h
    induction bs generalizing out with
    | nil =>
        rw [incRev.eq_1] at h
        simp at h
    | cons x xs ih =>
        by_cases hx : x % 256 < 255
        · rw [incRev.eq_2, ite_eq_left hx] at h
          simp only [Option.some.injEq] at h
          subst out
          simp
        · rw [incRev.eq_2, ite_eq_right hx] at h
          cases hrec : incRev xs with
          | none => simp [hrec] at h
          | some rest =>
              simp only [hrec, Option.some.injEq] at h
              subst out
              have := ih rest hrec
              simp [this]
  · intro bs out h hb
    induction bs generalizing out with
    | nil =>
        rw [incRev.eq_1] at h
        simp at h
    | cons x xs ih =>
        have hxlt : x < 256 := hb x (by simp)
        have htail : ∀ b ∈ xs, b < 256 := fun b hbm => hb b (by simp [hbm])
        by_cases hx : x % 256 < 255
        · rw [incRev.eq_2, ite_eq_left hx] at h
          simp only [Option.some.injEq] at h
          subst out
          intro b hbm
          simp only [List.mem_cons] at hbm
          rcases hbm with rfl | hbm
          · omega
          · exact htail b hbm
        · rw [incRev.eq_2, ite_eq_right hx] at h
          cases hrec : incRev xs with
          | none => simp [hrec] at h
          | some rest =>
              simp only [hrec, Option.some.injEq] at h
              subst out
              intro b hbm
              simp only [List.mem_cons] at hbm
              rcases hbm with rfl | hbm
              · decide
              · exact ih rest hrec htail b hbm
  · intro bs out h hb
    induction bs generalizing out with
    | nil =>
        rw [incRev.eq_1] at h
        simp at h
    | cons x xs ih =>
        have hxlt : x < 256 := hb x (by simp)
        have hxmod : x % 256 = x := Nat.mod_eq_of_lt hxlt
        have htail : ∀ b ∈ xs, b < 256 := fun b hbm => hb b (by simp [hbm])
        by_cases hx : x % 256 < 255
        · rw [incRev.eq_2, ite_eq_left hx] at h
          simp only [Option.some.injEq] at h
          subst out
          have hyval : (x % 256 + 1) % 256 = x % 256 + 1 :=
            Nat.mod_eq_of_lt (by omega : x % 256 + 1 < 256)
          have hypos : 0 < (x % 256 + 1) % 256 := by omega
          rw [decRev.eq_2, ite_eq_left hypos]
          have hsub : (x % 256 + 1) % 256 - 1 = x := by
            rw [hyval, hxmod]
            omega
          rw [hsub]
        · have hx255 : x % 256 = 255 := by
            have hlt := Nat.mod_lt x (by decide : 0 < 256)
            omega
          rw [incRev.eq_2, ite_eq_right hx] at h
          cases hrec : incRev xs with
          | none => simp [hrec] at h
          | some rest =>
              simp only [hrec, Option.some.injEq] at h
              subst out
              rw [decRev.eq_2, ite_eq_right (by decide : ¬ (0 : Nat) < 0 % 256)]
              show (match decRev rest with
                | some r => some (255 :: r)
                | none => none) = some (x :: xs)
              rw [ih rest hrec htail]
              have hxeq : x = 255 := by omega
              rw [hxeq]


theorem netip_decRev_laws :
    (∀ bs : Bytes, decRev bs = none ↔ ∀ b ∈ bs, b % 256 = 0) ∧
    (∀ bs out : Bytes, decRev bs = some out → out.length = bs.length) ∧
    (∀ bs out : Bytes, decRev bs = some out → (∀ b ∈ bs, b < 256) → ∀ b ∈ out, b < 256) ∧
    (∀ bs out : Bytes, decRev bs = some out → (∀ b ∈ bs, b < 256) → incRev out = some bs) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro bs
    induction bs with
    | nil => simp [decRev]
    | cons x xs ih =>
        by_cases hx : 0 < x % 256
        · have hxne : x % 256 ≠ 0 := by omega
          constructor
          · intro h
            rw [decRev.eq_2, ite_eq_left hx] at h
            simp at h
          · intro hall
            have := hall x (by simp)
            omega
        · have hx0 : x % 256 = 0 := by
            have hlt := Nat.mod_lt x (by decide : 0 < 256)
            omega
          rw [decRev.eq_2, ite_eq_right hx]
          constructor
          · intro h
            cases hrec : decRev xs with
            | none =>
                simp only [hrec] at h
                intro b hb
                simp only [List.mem_cons] at hb
                rcases hb with rfl | hb
                · exact hx0
                · exact ih.mp hrec b hb
            | some rest => simp [hrec] at h
          · intro hall
            have htail : ∀ b ∈ xs, b % 256 = 0 := fun b hb => hall b (by simp [hb])
            rw [ih.mpr htail]
  · intro bs out h
    induction bs generalizing out with
    | nil =>
        rw [decRev.eq_1] at h
        simp at h
    | cons x xs ih =>
        by_cases hx : 0 < x % 256
        · rw [decRev.eq_2, ite_eq_left hx] at h
          simp only [Option.some.injEq] at h
          subst out
          simp
        · rw [decRev.eq_2, ite_eq_right hx] at h
          cases hrec : decRev xs with
          | none => simp [hrec] at h
          | some rest =>
              simp only [hrec, Option.some.injEq] at h
              subst out
              have := ih rest hrec
              simp [this]
  · intro bs out h hb
    induction bs generalizing out with
    | nil =>
        rw [decRev.eq_1] at h
        simp at h
    | cons x xs ih =>
        have hxlt : x < 256 := hb x (by simp)
        have htail : ∀ b ∈ xs, b < 256 := fun b hbm => hb b (by simp [hbm])
        by_cases hx : 0 < x % 256
        · rw [decRev.eq_2, ite_eq_left hx] at h
          simp only [Option.some.injEq] at h
          subst out
          intro b hbm
          simp only [List.mem_cons] at hbm
          rcases hbm with rfl | hbm
          · have hlt := Nat.mod_lt x (by decide : 0 < 256)
            omega
          · exact htail b hbm
        · rw [decRev.eq_2, ite_eq_right hx] at h
          cases hrec : decRev xs with
          | none => simp [hrec] at h
          | some rest =>
              simp only [hrec, Option.some.injEq] at h
              subst out
              intro b hbm
              simp only [List.mem_cons] at hbm
              rcases hbm with rfl | hbm
              · decide
              · exact ih rest hrec htail b hbm
  · intro bs out h hb
    induction bs generalizing out with
    | nil =>
        rw [decRev.eq_1] at h
        simp at h
    | cons x xs ih =>
        have hxlt : x < 256 := hb x (by simp)
        have hxmod : x % 256 = x := Nat.mod_eq_of_lt hxlt
        have htail : ∀ b ∈ xs, b < 256 := fun b hbm => hb b (by simp [hbm])
        by_cases hx : 0 < x % 256
        · rw [decRev.eq_2, ite_eq_left hx] at h
          simp only [Option.some.injEq] at h
          subst out
          have hxge : 1 ≤ x := by omega
          have hsublt : x % 256 - 1 < 255 := by omega
          have hmodsub : (x % 256 - 1) % 256 = x % 256 - 1 := Nat.mod_eq_of_lt (by omega : x % 256 - 1 < 256)
          rw [incRev.eq_2, ite_eq_left (by omega : (x % 256 - 1) % 256 < 255)]
          have hadd : (x % 256 - 1) % 256 + 1 = x := by
            rw [hmodsub, hxmod]
            omega
          rw [hadd]
        · have hx0 : x % 256 = 0 := by
            have hlt := Nat.mod_lt x (by decide : 0 < 256)
            omega
          rw [decRev.eq_2, ite_eq_right hx] at h
          cases hrec : decRev xs with
          | none => simp [hrec] at h
          | some rest =>
              simp only [hrec, Option.some.injEq] at h
              subst out
              have h0 : (255 % 256 < 255) = False := by decide
              rw [incRev.eq_2, ite_eq_right (by decide : ¬ (255 % 256 < 255))]
              show (match incRev rest with
                | some r => some (0 :: r)
                | none => none) = some (x :: xs)
              rw [ih rest hrec htail]
              have hxeq : x = 0 := by omega
              rw [hxeq]


def nextRaw (r : RawAddr) : RawAddr :=
  if !r.valid then r
  else
    match incRev r.octets.reverse with
    | some out => { r with octets := out.reverse }
    | none => invalidRaw

def prevRaw (r : RawAddr) : RawAddr :=
  if !r.valid then r
  else
    match decRev r.octets.reverse with
    | some out => { r with octets := out.reverse }
    | none => invalidRaw

theorem netip_addr_next_laws (r : RawAddr) :
    (r.valid = false → nextRaw r = r) ∧
    (r.valid = true → (∀ b ∈ r.octets, b % 256 = 255) → nextRaw r = invalidRaw) ∧
    (r.valid = true → (∀ b ∈ r.octets, b < 256) →
      (¬ ∀ b ∈ r.octets, b % 256 = 255) →
      (nextRaw r).valid = true ∧ (nextRaw r).is6 = r.is6 ∧
      (nextRaw r).zone = r.zone ∧ (nextRaw r).octets.length = r.octets.length ∧
      (∀ b ∈ (nextRaw r).octets, b < 256) ∧ prevRaw (nextRaw r) = r) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hv
    simp [nextRaw, hv]
  · intro hv hall
    have hnone : incRev r.octets.reverse = none := by
      exact ((netip_incRev_laws).1 r.octets.reverse).mpr (by
        intro b hb
        exact hall b (by simpa using hb))
    simp [nextRaw, hv, hnone]
  · intro hv hbytes hnotall
    have hnotnone : incRev r.octets.reverse ≠ none := by
      intro h
      apply hnotall
      intro b hb
      exact (netip_incRev_laws).1 r.octets.reverse |>.mp h b (by simpa using hb)
    cases hrec : incRev r.octets.reverse with
    | none => exact absurd hrec hnotnone
    | some out =>
        have hlen := (netip_incRev_laws).2.1 r.octets.reverse out hrec
        have houts := (netip_incRev_laws).2.2.1 r.octets.reverse out hrec
          (by intro b hb; exact hbytes b (by simpa using hb))
        have hdec := (netip_incRev_laws).2.2.2 r.octets.reverse out hrec
          (by intro b hb; exact hbytes b (by simpa using hb))
        have hnext : nextRaw r = { r with octets := out.reverse } := by
          simp [nextRaw, hv, hrec]
        have hnextvalid : (nextRaw r).valid = true := by simp [hnext, hv]
        have hnext6 : (nextRaw r).is6 = r.is6 := by simp [hnext]
        have hnextzone : (nextRaw r).zone = r.zone := by simp [hnext]
        have hnextlen : (nextRaw r).octets.length = r.octets.length := by
          simp [hnext, hlen, List.length_reverse]
        have hnextbytes : ∀ b ∈ (nextRaw r).octets, b < 256 := by
          intro b hb
          have hb' : b ∈ out.reverse := by simpa [hnext] using hb
          have hb'' : b ∈ out := by simpa using hb'
          exact houts b hb''
        have hprev : prevRaw (nextRaw r) = r := by
          have hnotv : (!(nextRaw r).valid) = false := by simp [hnextvalid]
          unfold prevRaw
          simp only [hnotv, Bool.false_eq_true, ite_false]
          have hrev : (nextRaw r).octets.reverse = out := by
            simp [hnext, List.reverse_reverse]
          rw [hrev, hdec]
          simp only [List.reverse_reverse]
          cases r with
          | mk rv r6 ro rz => simp_all
        exact ⟨hnextvalid, hnext6, hnextzone, hnextlen, hnextbytes, hprev⟩

theorem netip_addr_prev_laws (r : RawAddr) :
    (r.valid = false → prevRaw r = r) ∧
    (r.valid = true → (∀ b ∈ r.octets, b % 256 = 0) → prevRaw r = invalidRaw) ∧
    (r.valid = true → (∀ b ∈ r.octets, b < 256) →
      (¬ ∀ b ∈ r.octets, b % 256 = 0) →
      (prevRaw r).valid = true ∧ (prevRaw r).is6 = r.is6 ∧
      (prevRaw r).zone = r.zone ∧ (prevRaw r).octets.length = r.octets.length ∧
      (∀ b ∈ (prevRaw r).octets, b < 256) ∧ nextRaw (prevRaw r) = r) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hv
    simp [prevRaw, hv]
  · intro hv hall
    have hnone : decRev r.octets.reverse = none := by
      exact ((netip_decRev_laws).1 r.octets.reverse).mpr (by
        intro b hb
        exact hall b (by simpa using hb))
    simp [prevRaw, hv, hnone]
  · intro hv hbytes hnotall
    have hnotnone : decRev r.octets.reverse ≠ none := by
      intro h
      apply hnotall
      intro b hb
      exact (netip_decRev_laws).1 r.octets.reverse |>.mp h b (by simpa using hb)
    cases hrec : decRev r.octets.reverse with
    | none => exact absurd hrec hnotnone
    | some out =>
        have hlen := (netip_decRev_laws).2.1 r.octets.reverse out hrec
        have houts := (netip_decRev_laws).2.2.1 r.octets.reverse out hrec
          (by intro b hb; exact hbytes b (by simpa using hb))
        have hinc := (netip_decRev_laws).2.2.2 r.octets.reverse out hrec
          (by intro b hb; exact hbytes b (by simpa using hb))
        have hprev : prevRaw r = { r with octets := out.reverse } := by
          simp [prevRaw, hv, hrec]
        have hprevvalid : (prevRaw r).valid = true := by simp [hprev, hv]
        have hprev6 : (prevRaw r).is6 = r.is6 := by simp [hprev]
        have hprevzone : (prevRaw r).zone = r.zone := by simp [hprev]
        have hprevlen : (prevRaw r).octets.length = r.octets.length := by
          simp [hprev, hlen, List.length_reverse]
        have hprevbytes : ∀ b ∈ (prevRaw r).octets, b < 256 := by
          intro b hb
          have hb' : b ∈ out.reverse := by simpa [hprev] using hb
          have hb'' : b ∈ out := by simpa using hb'
          exact houts b hb''
        have hnext : nextRaw (prevRaw r) = r := by
          have hnotv : (!(prevRaw r).valid) = false := by simp [hprevvalid]
          unfold nextRaw
          simp only [hnotv, Bool.false_eq_true, ite_false]
          have hrev : (prevRaw r).octets.reverse = out := by
            simp [hprev, List.reverse_reverse]
          rw [hrev, hinc]
          simp only [List.reverse_reverse]
          cases r with
          | mk rv r6 ro rz => simp_all
        exact ⟨hprevvalid, hprev6, hprevzone, hprevlen, hprevbytes, hnext⟩


end NetIpMore


/-! ## Net address mask / network model (`net.x`) -/

namespace NetXMore

abbrev Str := List Nat
abbrev Bytes := List Nat

structure IpM where
  is6 : Bool
  octets : Bytes
deriving DecidableEq, Repr

def zipAnd : Bytes → Bytes → Bytes
  | [], _ => []
  | _, [] => []
  | a :: as, b :: bs => (a &&& (b % 256)) :: zipAnd as bs

theorem zipAnd_laws :
    (∀ a b : Bytes, a.length = b.length → (zipAnd a b).length = a.length) ∧
    (∀ a b : Bytes, (∀ x ∈ b, x < 256) → ∀ x ∈ zipAnd a b, x < 256) ∧
    (∀ a b : Bytes, zipAnd (zipAnd a b) b = zipAnd a b) := by
  refine ⟨?_, ?_, ?_⟩
  · intro a b h
    induction a generalizing b with
    | nil => cases b <;> simp [zipAnd]
    | cons x xs ih =>
        cases b with
        | nil => simp at h
        | cons y ys =>
            have htail : xs.length = ys.length := by simpa using h
            simp [zipAnd, ih ys htail]
  · intro a b hb
    induction a generalizing b with
    | nil => intro x hx; simp [zipAnd] at hx
    | cons y ys ih =>
        cases b with
        | nil => intro x hx; simp [zipAnd] at hx
        | cons z zs =>
            intro x hx
            simp only [zipAnd, List.mem_cons] at hx
            rcases hx with rfl | hx
            · have hz : z < 256 := hb z (by simp)
              have hmodlt : z % 256 < 256 := Nat.mod_lt z (by decide : 0 < 256)
              have hle := Nat.and_le_right (n := y) (m := z % 256)
              omega
            · exact ih zs (fun b hb2 => hb b (by simp [hb2])) x hx
  · intro a b
    induction a generalizing b with
    | nil => cases b <;> rfl
    | cons x xs ih =>
        cases b with
        | nil => rfl
        | cons y ys =>
            simp only [zipAnd]
            rw [Nat.and_assoc, Nat.and_self]
            simp only [ih ys]

def ipMaskM (ip : IpM) (mask : Bytes) : Option IpM :=
  if mask.length ≠ ip.octets.length then none
  else if ip.octets.length = 4 then
    some { is6 := false, octets := zipAnd ip.octets mask }
  else if ip.octets.length = 16 then
    some { is6 := true, octets := zipAnd ip.octets mask }
  else none

def ipv4MaskM (a b c d : Int) : Option Bytes :=
  if 0 ≤ a ∧ a ≤ 255 ∧ 0 ≤ b ∧ b ≤ 255 ∧ 0 ≤ c ∧ c ≤ 255 ∧ 0 ≤ d ∧ d ≤ 255 then
    some [a.toNat, b.toNat, c.toNat, d.toNat]
  else none

def defaultMaskM (ip : IpM) : Option Bytes :=
  if ip.is6 then none
  else if ip.octets.length ≠ 4 then none
  else
    let first := ip.octets.getD 0 0 % 256
    if first < 128 then some [255, 0, 0, 0]
    else if first < 192 then some [255, 255, 0, 0]
    else if first < 224 then some [255, 255, 255, 0]
    else none

def ipnetContainsM (netIp : IpM) (mask : Bytes) (ip : IpM) : Bool :=
  match ipMaskM ip mask with
  | none => false
  | some m => decide (m = netIp)

theorem net_ipv4_mask_accept (a b c d : Int)
    (ha0 : 0 ≤ a) (ha1 : a ≤ 255)
    (hb0 : 0 ≤ b) (hb1 : b ≤ 255)
    (hc0 : 0 ≤ c) (hc1 : c ≤ 255)
    (hd0 : 0 ≤ d) (hd1 : d ≤ 255) :
    ipv4MaskM a b c d = some [a.toNat, b.toNat, c.toNat, d.toNat] := by
  simp [ipv4MaskM, ha0, ha1, hb0, hb1, hc0, hc1, hd0, hd1]

theorem net_ipv4_mask_reject (a b c d : Int)
    (h : a < 0 ∨ 255 < a ∨ b < 0 ∨ 255 < b ∨ c < 0 ∨ 255 < c ∨ d < 0 ∨ 255 < d) :
    ipv4MaskM a b c d = none := by
  have hnc : ¬ (0 ≤ a ∧ a ≤ 255 ∧ 0 ≤ b ∧ b ≤ 255 ∧
      0 ≤ c ∧ c ≤ 255 ∧ 0 ≤ d ∧ d ≤ 255) := by
    intro hc
    rcases h with h | h | h | h | h | h | h | h <;> omega
  simp [ipv4MaskM, hnc]

theorem net_ipv4_mask_examples :
    ipv4MaskM 255 255 0 0 = some [255, 255, 0, 0] ∧
    ipv4MaskM 255 255 255 0 = some [255, 255, 255, 0] ∧
    ipv4MaskM 255 256 0 0 = none ∧
    ipv4MaskM 0 0 0 0 = some [0, 0, 0, 0] := by
  decide

theorem net_ip_mask_laws :
    (∀ ip : IpM, ∀ mask : Bytes, mask.length ≠ ip.octets.length → ipMaskM ip mask = none) ∧
    (∀ ip : IpM, ∀ mask : Bytes, ∀ out : IpM,
      ipMaskM ip mask = some out → out.octets.length = ip.octets.length) ∧
    (∀ ip : IpM, ∀ mask : Bytes, ∀ out : IpM,
      ipMaskM ip mask = some out → (∀ b ∈ mask, b < 256) →
      ∀ b ∈ out.octets, b < 256) := by
  refine ⟨?_, ?_, ?_⟩
  · intro ip mask h
    unfold ipMaskM
    rw [ite_eq_left h]
  · intro ip mask out h
    unfold ipMaskM at h
    by_cases h1 : mask.length ≠ ip.octets.length
    · rw [ite_eq_left h1] at h
      simp at h
    · rw [ite_eq_right h1] at h
      have hlen : mask.length = ip.octets.length := by omega
      by_cases h4 : ip.octets.length = 4
      · rw [ite_eq_left h4] at h
        simp only [Option.some.injEq] at h
        subst out
        exact (zipAnd_laws).1 ip.octets mask hlen.symm
      · rw [ite_eq_right h4] at h
        by_cases h16 : ip.octets.length = 16
        · rw [ite_eq_left h16] at h
          simp only [Option.some.injEq] at h
          subst out
          exact (zipAnd_laws).1 ip.octets mask hlen.symm
        · rw [ite_eq_right h16] at h
          simp at h
  · intro ip mask out h hb
    unfold ipMaskM at h
    by_cases h1 : mask.length ≠ ip.octets.length
    · rw [ite_eq_left h1] at h
      simp at h
    · rw [ite_eq_right h1] at h
      by_cases h4 : ip.octets.length = 4
      · rw [ite_eq_left h4] at h
        simp only [Option.some.injEq] at h
        subst out
        exact (zipAnd_laws).2.1 ip.octets mask hb
      · rw [ite_eq_right h4] at h
        by_cases h16 : ip.octets.length = 16
        · rw [ite_eq_left h16] at h
          simp only [Option.some.injEq] at h
          subst out
          exact (zipAnd_laws).2.1 ip.octets mask hb
        · rw [ite_eq_right h16] at h
          simp at h

theorem net_ip_mask_double_idempotent (ip : IpM) (mask : Bytes) (out : IpM)
    (h : ipMaskM ip mask = some out) :
    ipMaskM out mask = some out := by
  unfold ipMaskM at h
  by_cases h1 : mask.length ≠ ip.octets.length
  · rw [ite_eq_left h1] at h
    simp at h
  · rw [ite_eq_right h1] at h
    have hlen : mask.length = ip.octets.length := by omega
    by_cases h4 : ip.octets.length = 4
    · rw [ite_eq_left h4] at h
      simp only [Option.some.injEq] at h
      subst out
      have hzlen : (zipAnd ip.octets mask).length = 4 := by
        rw [(zipAnd_laws).1 ip.octets mask hlen.symm, h4]
      have hnot : ¬ mask.length ≠ (zipAnd ip.octets mask).length := by omega
      unfold ipMaskM
      rw [ite_eq_right hnot, ite_eq_left hzlen]
      simp only [(zipAnd_laws).2.2]
    · rw [ite_eq_right h4] at h
      by_cases h16 : ip.octets.length = 16
      · rw [ite_eq_left h16] at h
        simp only [Option.some.injEq] at h
        subst out
        have hzlen : (zipAnd ip.octets mask).length = 16 := by
          rw [(zipAnd_laws).1 ip.octets mask hlen.symm, h16]
        have hnot : ¬ mask.length ≠ (zipAnd ip.octets mask).length := by omega
        unfold ipMaskM
        rw [ite_eq_right hnot, ite_eq_right (by omega : ¬ (zipAnd ip.octets mask).length = 4),
          ite_eq_left hzlen]
        simp only [(zipAnd_laws).2.2]
      · rw [ite_eq_right h16] at h
        simp at h

theorem net_ip_default_mask_laws :
    (∀ ip : IpM, ip.is6 = true → defaultMaskM ip = none) ∧
    (∀ ip : IpM, ip.is6 = false → ip.octets.length ≠ 4 → defaultMaskM ip = none) ∧
    (∀ (a : Nat) (rest : Bytes), a < 256 → rest.length = 3 →
      ((a < 128 → defaultMaskM (IpM.mk false (a :: rest)) = some [255, 0, 0, 0]) ∧
       (128 ≤ a ∧ a < 192 → defaultMaskM (IpM.mk false (a :: rest)) = some [255, 255, 0, 0]) ∧
       (192 ≤ a ∧ a < 224 → defaultMaskM (IpM.mk false (a :: rest)) = some [255, 255, 255, 0]) ∧
       (224 ≤ a → defaultMaskM (IpM.mk false (a :: rest)) = none))) ∧
    defaultMaskM (IpM.mk false [10, 0, 0, 1]) = some [255, 0, 0, 0] ∧
    defaultMaskM (IpM.mk false [172, 16, 0, 1]) = some [255, 255, 0, 0] ∧
    defaultMaskM (IpM.mk false [192, 168, 1, 1]) = some [255, 255, 255, 0] ∧
    defaultMaskM (IpM.mk false [224, 0, 0, 1]) = none := by
  refine ⟨?_, ?_, ?_, by decide, by decide, by decide, by decide⟩
  · intro ip h
    unfold defaultMaskM
    rw [ite_eq_left h]
  · intro ip h6 hlen
    unfold defaultMaskM
    rw [ite_eq_right (by simp [h6])]
    have hne : ip.octets.length ≠ 4 := hlen
    rw [ite_eq_left hne]
  · intro a rest ha hrest
    have hlen4 : (a :: rest).length = 4 := by simp [hrest]
    have hget : (a :: rest).getD 0 0 % 256 = a := by
      simp [Nat.mod_eq_of_lt ha]
    have ha128 : a < 128 → defaultMaskM (IpM.mk false (a :: rest)) = some [255, 0, 0, 0] := by
      intro hlt
      unfold defaultMaskM
      rw [ite_eq_right (by decide : ¬ (false : Bool) = true)]
      rw [ite_eq_right (by intro he; exact he hlen4)]
      simp only [hget, hlt, ite_eq_left]
    have ha192 : 128 ≤ a ∧ a < 192 →
        defaultMaskM (IpM.mk false (a :: rest)) = some [255, 255, 0, 0] := by
      intro hb
      unfold defaultMaskM
      rw [ite_eq_right (by decide : ¬ (false : Bool) = true)]
      rw [ite_eq_right (by intro he; exact he hlen4)]
      have h1 : ¬ a < 128 := by omega
      have h2 : a < 192 := hb.2
      simp only [hget]
      rw [ite_eq_right h1, ite_eq_left h2]
    have ha224 : 192 ≤ a ∧ a < 224 →
        defaultMaskM (IpM.mk false (a :: rest)) = some [255, 255, 255, 0] := by
      intro hb
      unfold defaultMaskM
      rw [ite_eq_right (by decide : ¬ (false : Bool) = true)]
      rw [ite_eq_right (by intro he; exact he hlen4)]
      have h1 : ¬ a < 128 := by omega
      have h2 : ¬ a < 192 := by omega
      have h3 : a < 224 := hb.2
      simp only [hget]
      rw [ite_eq_right h1, ite_eq_right h2, ite_eq_left h3]
    have hge : 224 ≤ a → defaultMaskM (IpM.mk false (a :: rest)) = none := by
      intro hb
      unfold defaultMaskM
      rw [ite_eq_right (by decide : ¬ (false : Bool) = true)]
      rw [ite_eq_right (by intro he; exact he hlen4)]
      have h1 : ¬ a < 128 := by omega
      have h2 : ¬ a < 192 := by omega
      have h3 : ¬ a < 224 := by omega
      simp only [hget]
      rw [ite_eq_right h1, ite_eq_right h2, ite_eq_right h3]
    exact ⟨ha128, ha192, ha224, hge⟩

theorem net_ipnet_contains_laws (netIp ip : IpM) (mask : Bytes) :
    (ipMaskM ip mask = none → ipnetContainsM netIp mask ip = false) ∧
    (ipnetContainsM netIp mask ip = true ↔ ipMaskM ip mask = some netIp) := by
  constructor
  · intro h
    unfold ipnetContainsM
    rw [h]
  · unfold ipnetContainsM
    cases h : ipMaskM ip mask with
    | none => simp
    | some m => simp

theorem net_ipnet_contains_examples :
    ipnetContainsM (IpM.mk false [192, 168, 1, 0]) [255, 255, 255, 0]
      (IpM.mk false [192, 168, 1, 42]) = true ∧
    ipnetContainsM (IpM.mk false [192, 168, 1, 0]) [255, 255, 255, 0]
      (IpM.mk false [192, 168, 2, 42]) = false ∧
    ipnetContainsM (IpM.mk false [10, 0, 0, 0]) [255, 0, 0, 0]
      (IpM.mk false [10, 20, 30, 40]) = true ∧
    ipnetContainsM (IpM.mk false [10, 0, 0, 0]) [255, 0, 0, 0, 0]
      (IpM.mk false [10, 20, 30, 40]) = false := by
  decide

end NetXMore

end XDesign.Stdlib.PlatformMoreB
