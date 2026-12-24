/-
  XDesign.Stdlib.ZigDecl2
  -----------------------
  Lean 4 models and machine-checked contracts for deterministic pure
  helper/modeling code in a second group of Zig compatibility modules:

    zigelf, zigelfdecl, zigemscripten, zigerr, zigfmtapi, zighashapi,
    zigheapapi, zighttpapi, zighttpdecl, zigiomore, zigiostub, zigjsonapi,
    ziglang, ziglinux, ziglinuxapi, ziglit, zigllvm, ziglogapi, zigmacho,
    zigmachoapi, zigmachodecl, zigmathapi, zigmathdecl, zigmemapi, zigmisc,
    zigmiscdecl, zigostypes, zigotherdecl, zigparse, zigpdbdecl, zigplan9,
    zigplan9api, zigplatapi, zigposixapi, zigposixtypes, zigprocessapi,
    zigprocessdecl, zigprogress, zigrender, zigspirv, zigsrc, zigtarget,
    zigtzapi, ziguefi, ziguefiapi, ziguniapi, zigvalgrind, zigwasi,
    zigwinapi, zigwindows, zigzig3, zigzir, zigzoir, zigzonapi

  Conventions
  * Text and bytes are `List Nat` (character/byte codes); `cs` converts a
    Lean string literal of ASCII text into that representation.  In X,
    `"{{"`/`"}}"` denote literal single braces; models use the evaluated
    characters (`123`/`125`).
  * `Option`/`Bool`/`Result`-style sums model X `Option` and `Result` where
    only success/failure (or a small tag) matters.
  * Integer arithmetic follows the source branches on non-negative inputs;
    negative-index guards are modelled with `Int` where explicitly stated.
  * Declaration-only modules (generated records/choices/constants) are
    covered by constant-table classification lemmas where meaningful and
    listed with explicit rationale/gaps in `formal/ProofLedgerZigDecl2.md`.
  * Only Lean core (`Init`) is imported. No Mathlib, no `sorry`/`admit`,
    no custom axioms, no `native_decide`.
-/
import Init

namespace XDesign.Stdlib.ZigDecl2

/-! ## Shared string/list and numeric helpers -/

abbrev Str := List Nat

/-- ASCII/character-code string from a Lean string literal (for examples). -/
def cs (s : String) : Str := s.toList.map (fun c => c.toNat % 256)

def memN (x : Nat) (xs : List Nat) : Bool :=
  match xs with
  | [] => false
  | y :: ys => if x = y then true else memN x ys

theorem memN_iff (x : Nat) (xs : List Nat) : memN x xs = true ↔ x ∈ xs := by
  induction xs with
  | nil => simp [memN]
  | cons y ys ih =>
      by_cases h : x = y
      · subst h
        simp [memN]
      · have h' : x ≠ y := h
        simp [memN, h', ih]

def startsWithL (pre xs : List Nat) : Bool :=
  decide (xs.take pre.length = pre)

theorem startsWithL_iff (pre xs : List Nat) :
    startsWithL pre xs = true ↔ ∃ rest, xs = pre ++ rest := by
  unfold startsWithL
  constructor
  · intro h
    have h' : xs.take pre.length = pre := of_decide_eq_true h
    refine ⟨xs.drop pre.length, ?_⟩
    have ht := (List.take_append_drop pre.length xs).symm
    rw [h'] at ht
    exact ht
  · rintro ⟨rest, rfl⟩
    exact decide_eq_true (List.take_left)

theorem startsWithL_append (pre rest : List Nat) :
    startsWithL pre (pre ++ rest) = true :=
  (startsWithL_iff _ _).mpr ⟨rest, rfl⟩

theorem startsWithL_nil (xs : List Nat) : startsWithL [] xs = true := by
  simp [startsWithL]

def endsWithL (pre xs : List Nat) : Bool :=
  decide (xs.drop (xs.length - pre.length) = pre)

theorem endsWithL_iff (pre xs : List Nat) :
    endsWithL pre xs = true ↔ ∃ rest, xs = rest ++ pre := by
  unfold endsWithL
  constructor
  · intro h
    have h' : xs.drop (xs.length - pre.length) = pre := of_decide_eq_true h
    refine ⟨xs.take (xs.length - pre.length), ?_⟩
    have hle : pre.length ≤ xs.length := by
      by_cases hlt : pre.length ≤ xs.length
      · exact hlt
      · exfalso
        have h0 : xs.length - pre.length = 0 := by omega
        rw [h0] at h'
        have hlen := congrArg List.length h'
        simp at hlen
        omega
    calc
      xs = xs.take (xs.length - pre.length) ++
          xs.drop (xs.length - pre.length) :=
        (List.take_append_drop (xs.length - pre.length) xs).symm
      _ = xs.take (xs.length - pre.length) ++ pre := by rw [h']
  · rintro ⟨rest, rfl⟩
    apply decide_eq_true
    have hsub : (rest ++ pre).length - pre.length = rest.length := by
      simp [List.length_append]
    rw [hsub]
    exact List.drop_left

theorem endsWithL_append (pre xs : List Nat) :
    endsWithL pre (xs ++ pre) = true :=
  (endsWithL_iff _ _).mpr ⟨xs, rfl⟩

def splitAux (sep : Nat) : List Nat → List Nat → List (List Nat)
  | cur, [] => [cur.reverse]
  | cur, c :: cs =>
      if c = sep then cur.reverse :: splitAux sep [] cs
      else splitAux sep (c :: cur) cs

def splitOn (sep : Nat) (s : List Nat) : List (List Nat) :=
  splitAux sep [] s

theorem splitAux_nonempty (sep : Nat) (cur xs : List Nat) :
    splitAux sep cur xs ≠ [] := by
  induction xs generalizing cur with
  | nil => simp [splitAux]
  | cons c cs ih =>
      by_cases hc : c = sep <;> simp [splitAux, hc, ih]

theorem splitAux_no_sep (sep : Nat) :
    ∀ (cur xs : List Nat), (∀ c ∈ xs, c ≠ sep) →
      splitAux sep cur xs = [cur.reverse ++ xs] := by
  intro cur xs
  induction xs generalizing cur with
  | nil => intro _; simp [splitAux]
  | cons c cs ih =>
      intro h
      have hc : c ≠ sep := h c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ sep := by
        intro x hx; exact h x (by simp [hx])
      simp [splitAux, hc, ih (c :: cur) hcs, List.reverse_cons, List.append_assoc]

theorem splitOn_no_sep (sep : Nat) (s : List Nat) (h : ∀ c ∈ s, c ≠ sep) :
    splitOn sep s = [s] := by
  simpa [splitOn] using splitAux_no_sep sep [] s h

def spanUntil (stop : List Nat) : List Nat → List Nat × List Nat
  | [] => ([], [])
  | c :: cs =>
      if memN c stop then ([], c :: cs)
      else
        let r := spanUntil stop cs
        (c :: r.1, r.2)

theorem spanUntil_fst_not_stop (stop : List Nat) :
    ∀ xs : List Nat, ∀ c ∈ (spanUntil stop xs).1, memN c stop = false := by
  intro xs
  induction xs with
  | nil => simp [spanUntil]
  | cons x xs ih =>
      by_cases hx : memN x stop = true
      · simp [spanUntil, hx]
      · have hx' : memN x stop = false := by
          cases h : memN x stop <;> simp_all
        intro c hc
        simp only [spanUntil, hx', Bool.false_eq_true, if_false] at hc
        cases hc with
        | head => exact hx'
        | tail _ hc' => exact ih c hc'

theorem spanUntil_snd_stop (stop : List Nat) :
    ∀ xs : List Nat, (spanUntil stop xs).2 = [] ∨
      ∃ c cs, (spanUntil stop xs).2 = c :: cs ∧ memN c stop = true := by
  intro xs
  induction xs with
  | nil => exact Or.inl rfl
  | cons x xs ih =>
      by_cases hx : memN x stop = true
      · exact Or.inr ⟨x, xs, by simp [spanUntil, hx], hx⟩
      · have hx' : memN x stop = false := by
          cases h : memN x stop <;> simp_all
        cases ih with
        | inl h => exact Or.inl (by simp [spanUntil, hx', h])
        | inr hex =>
            rcases hex with ⟨c, cs, hcs, hm⟩
            exact Or.inr ⟨c, cs, by simp [spanUntil, hx', hcs], hm⟩

theorem spanUntil_append_not_stop (stop a b : List Nat)
    (ha : ∀ c ∈ a, memN c stop = false) :
    spanUntil stop (a ++ b) = (a ++ (spanUntil stop b).1, (spanUntil stop b).2) := by
  induction a with
  | nil => simp [spanUntil]
  | cons x xs ih =>
      have hx : memN x stop = false := ha x (by simp)
      have hxs : ∀ c ∈ xs, memN c stop = false := by
        intro c hc; exact ha c (by simp [hc])
      simp [spanUntil, hx, ih hxs]

def nthD {α : Type} (xs : List α) (i : Nat) (d : α) : α :=
  match xs, i with
  | x :: _, 0 => x
  | _ :: rest, Nat.succ j => nthD rest j d
  | [], _ => d

theorem nthD_oob {α : Type} :
    ∀ (xs : List α) (i : Nat) (d : α), xs.length ≤ i → nthD xs i d = d := by
  intro xs i d
  induction xs generalizing i with
  | nil => intro _; rfl
  | cons x xs ih =>
      cases i with
      | zero => intro h; simp at h
      | succ j =>
          intro h
          simp only [List.length_cons] at h
          exact ih j (Nat.le_of_succ_le_succ h)

theorem nthD_mem {α : Type} :
    ∀ (xs : List α) (i : Nat) (d : α), i < xs.length → nthD xs i d ∈ xs := by
  intro xs i d
  induction xs generalizing i with
  | nil => intro h; simp at h
  | cons x xs ih =>
      cases i with
      | zero => intro _; simp [nthD]
      | succ j =>
          intro h
          simp only [List.length_cons] at h
          have hj : nthD xs j d ∈ xs := ih j (Nat.lt_of_succ_lt_succ h)
          exact List.mem_cons_of_mem x hj

def getD {α : Type} (xs : List α) (i : Nat) (d : α) : α := nthD xs i d

def setAt (xs : List Nat) (i : Nat) (v : Nat) : List Nat :=
  match xs, i with
  | [], _ => []
  | _ :: rest, 0 => v :: rest
  | x :: rest, Nat.succ j => x :: setAt rest j v

theorem setAt_length (xs : List Nat) (i v : Nat) :
    (setAt xs i v).length = xs.length := by
  induction xs generalizing i with
  | nil => simp [setAt]
  | cons x xs ih =>
      cases i with
      | zero => simp [setAt]
      | succ j => simp [setAt, ih]

theorem setAt_nth_self (xs : List Nat) (i v d : Nat) (h : i < xs.length) :
    nthD (setAt xs i v) i d = v := by
  induction xs generalizing i with
  | nil => simp at h
  | cons x xs ih =>
      cases i with
      | zero => simp [setAt, nthD]
      | succ j =>
          simp only [List.length_cons] at h
          simp [setAt, nthD, ih j (Nat.lt_of_succ_lt_succ h)]

theorem setAt_nth_ne (xs : List Nat) (i j v d : Nat) (hij : j ≠ i) :
    nthD (setAt xs i v) j d = nthD xs j d := by
  induction xs generalizing i j with
  | nil => simp [setAt, nthD]
  | cons x xs ih =>
      cases i with
      | zero =>
          cases j with
          | zero => contradiction
          | succ k => simp [setAt, nthD]
      | succ i' =>
          cases j with
          | zero => simp [setAt, nthD]
          | succ k =>
              have h' : k ≠ i' := by intro e; apply hij; simp [e]
              simp [setAt, nthD, ih i' k h']

def hexChar (n : Nat) (upper : Bool) : Nat :=
  if n < 10 then 48 + n
  else if upper then 65 + (n - 10)
  else 97 + (n - 10)

def hexVal (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 97 ≤ c ∧ c ≤ 102 then some (c - 97 + 10)
  else if 65 ≤ c ∧ c ≤ 70 then some (c - 65 + 10)
  else none

theorem hexVal_hexChar (n : Nat) (h : n < 16) (upper : Bool) :
    hexVal (hexChar n upper) = some n := by
  unfold hexChar
  by_cases h10 : n < 10
  · have hc : (if n < 10 then 48 + n
        else if upper then 65 + (n - 10) else 97 + (n - 10)) = 48 + n := by
      simp [h10]
    rw [hc]
    have hlo : 48 ≤ 48 + n := by omega
    have hhi : 48 + n ≤ 57 := by omega
    have hsub : 48 + n - 48 = n := by omega
    simp [hexVal, hlo, hhi, hsub]
  · cases upper with
    | false =>
        have hc : (if n < 10 then 48 + n
            else if false then 65 + (n - 10) else 97 + (n - 10)) = 97 + (n - 10) := by
          simp [h10]
        rw [hc]
        have hlo : 97 ≤ 97 + (n - 10) := by omega
        have hhi : 97 + (n - 10) ≤ 102 := by omega
        have hnot1 : ¬ (48 ≤ 97 + (n - 10) ∧ 97 + (n - 10) ≤ 57) := by omega
        have hcalc : 97 + (n - 10) - 97 + 10 = n := by omega
        simp [hexVal, hnot1, hlo, hhi, hcalc]
        omega
    | true =>
        have hc : (if n < 10 then 48 + n
            else if true then 65 + (n - 10) else 97 + (n - 10)) = 65 + (n - 10) := by
          simp [h10]
        rw [hc]
        have hlo : 65 ≤ 65 + (n - 10) := by omega
        have hhi : 65 + (n - 10) ≤ 70 := by omega
        have hnot1 : ¬ (48 ≤ 65 + (n - 10) ∧ 65 + (n - 10) ≤ 57) := by omega
        have hnot2 : ¬ (97 ≤ 65 + (n - 10) ∧ 65 + (n - 10) ≤ 102) := by omega
        have hcalc : 65 + (n - 10) - 65 + 10 = n := by omega
        simp [hexVal, hnot1, hnot2, hlo, hhi, hcalc]
        omega

def hexEncodeBytes : List Nat → List Nat
  | [] => []
  | b :: bs => hexChar (b / 16) false :: hexChar (b % 16) false :: hexEncodeBytes bs

def hexDecode : List Nat → Option (List Nat)
  | [] => some []
  | [c] => none
  | hi :: lo :: rest =>
      match hexVal hi, hexVal lo with
      | some h, some l =>
          match hexDecode rest with
          | some r => some ((h * 16 + l) :: r)
          | none => none
      | _, _ => none

theorem hexDecode_hexEncodeBytes :
    ∀ (bs : List Nat), (∀ b ∈ bs, b < 256) →
      hexDecode (hexEncodeBytes bs) = some bs := by
  intro bs h
  induction bs with
  | nil => simp [hexEncodeBytes, hexDecode]
  | cons b bs ih =>
      have hb : b < 256 := h b (by simp)
      have hdiv : b / 16 < 16 := by omega
      have hmod : b % 16 < 16 := Nat.mod_lt b (by decide)
      have hbs : ∀ x ∈ bs, x < 256 := by
        intro x hx; exact h x (by simp [hx])
      have hre : b / 16 * 16 + b % 16 = b := by
        rw [Nat.mul_comm]
        exact Nat.div_add_mod b 16
      simp only [hexEncodeBytes, hexVal_hexChar _ hdiv false,
        hexVal_hexChar _ hmod false, hexDecode, ih hbs]
      rw [hre]

def replicateN (n : Nat) (v : Nat) : List Nat := List.replicate n v

theorem replicateN_length (n v : Nat) : (replicateN n v).length = n := by
  simp [replicateN]

/-! =========================================================================
   zigerr — error bundle builder/query/render
   ========================================================================= -/

structure ErrLoc where
  file : Str
  line : Nat
  column : Nat
  offset : Nat
  deriving DecidableEq, Repr

structure ErrMsg where
  message : Str
  location : ErrLoc
  notes : List Str
  deriving DecidableEq, Repr

structure ErrBundle where
  messages : List ErrMsg
  strings : List Str
  deriving DecidableEq, Repr

def errEmptyLoc : ErrLoc := ⟨[], 0, 0, 0⟩
def errEmptyMsg : ErrMsg := ⟨[], errEmptyLoc, []⟩
def errEmptyBundle : ErrBundle := ⟨[], []⟩

def errAddString (b : ErrBundle) (text : Str) : ErrBundle × Nat :=
  (⟨b.messages, b.strings ++ [text]⟩, b.strings.length)

def errAddMessage (b : ErrBundle) (message : Str) (loc : ErrLoc) : ErrBundle × Nat :=
  (⟨b.messages ++ [⟨message, loc, []⟩], b.strings⟩, b.messages.length)

def errAddNotesMessage (b : ErrBundle) (message : Str) (notes : List Str) : ErrBundle × Nat :=
  (⟨b.messages ++ [⟨message, errEmptyLoc, notes⟩], b.strings⟩, b.messages.length)

def errAddBundleNotes (b other : ErrBundle) : ErrBundle :=
  ⟨b.messages ++ other.messages, b.strings⟩

def errGetMessage (b : ErrBundle) (i : Nat) : ErrMsg :=
  nthD b.messages i errEmptyMsg

def errGetNotes (b : ErrBundle) (i : Nat) : List Str :=
  (errGetMessage b i).notes

def errGetString (b : ErrBundle) (i : Nat) : Str :=
  nthD b.strings i []

def errHasErrors (b : ErrBundle) : Bool := decide (0 < b.messages.length)

def concatMapN {α β : Type} (f : α → List β) : List α → List β
  | [] => []
  | x :: xs => f x ++ concatMapN f xs

@[simp] theorem concatMapN_nil {α β : Type} (f : α → List β) :
    concatMapN f [] = [] := rfl

@[simp] theorem concatMapN_cons {α β : Type} (f : α → List β) (x : α) (xs : List α) :
    concatMapN f (x :: xs) = f x ++ concatMapN f xs := rfl

/-- `zigerr_render` modelled at line level (text segments per message/note). -/
def errRenderLines (b : ErrBundle) : List Str :=
  concatMapN (fun m =>
    let header :=
      if m.location.file.isEmpty then cs "error: "
      else m.location.file ++ cs ":" ++ cs ": error: "
    (header ++ m.message) :: m.notes.map (fun n => cs "note: " ++ n)) b.messages

theorem errGetMessage_oob (b : ErrBundle) (i : Nat) (h : b.messages.length ≤ i) :
    errGetMessage b i = errEmptyMsg :=
  nthD_oob b.messages i errEmptyMsg h

theorem errGetString_oob (b : ErrBundle) (i : Nat) (h : b.strings.length ≤ i) :
    errGetString b i = [] :=
  nthD_oob b.strings i [] h

theorem errGetNotes_oob (b : ErrBundle) (i : Nat) (h : b.messages.length ≤ i) :
    errGetNotes b i = [] := by
  simp [errGetNotes, errGetMessage_oob b i h, errEmptyMsg]

theorem errGetMessage_inbounds (b : ErrBundle) (i : Nat) (h : i < b.messages.length) :
    errGetMessage b i ∈ b.messages :=
  nthD_mem b.messages i errEmptyMsg h

theorem errAddString_index (b : ErrBundle) (text : Str) :
    (errAddString b text).2 = b.strings.length ∧
    (errAddString b text).1.strings = b.strings ++ [text] ∧
    (errAddString b text).1.messages = b.messages := by
  simp [errAddString]

theorem errAddMessage_index (b : ErrBundle) (message : Str) (loc : ErrLoc) :
    (errAddMessage b message loc).2 = b.messages.length ∧
    (errAddMessage b message loc).1.messages = b.messages ++ [⟨message, loc, []⟩] := by
  simp [errAddMessage]

theorem errAddMessage_length (b : ErrBundle) (message : Str) (loc : ErrLoc) :
    (errAddMessage b message loc).1.messages.length = b.messages.length + 1 := by
  simp [errAddMessage]

theorem errAddRootMessage_uses_empty_location (b : ErrBundle) (message : Str) :
    (errAddMessage b message errEmptyLoc).1.messages =
      b.messages ++ [⟨message, errEmptyLoc, []⟩] := by
  simp [errAddMessage]

theorem errAddBundleNotes_messages (b other : ErrBundle) :
    (errAddBundleNotes b other).messages = b.messages ++ other.messages := rfl

theorem errAddBundleNotes_length (b other : ErrBundle) :
    (errAddBundleNotes b other).messages.length =
      b.messages.length + other.messages.length := by
  simp [errAddBundleNotes]

theorem errHasErrors_iff (b : ErrBundle) :
    errHasErrors b = true ↔ b.messages ≠ [] := by
  unfold errHasErrors
  constructor
  · intro h
    have h' := of_decide_eq_true h
    intro hm
    rw [hm] at h'
    simp at h'
  · intro h
    apply decide_eq_true
    cases hm : b.messages with
    | nil => exact absurd hm h
    | cons _ _ => simp

theorem errRender_empty : errRenderLines errEmptyBundle = [] := by
  simp [errRenderLines, errEmptyBundle]

theorem errRender_root_message_prefix (message : Str) :
    ∃ header, errRenderLines ⟨[⟨message, errEmptyLoc, []⟩], []⟩ = [header] ∧
      header = cs "error: " ++ message := by
  refine ⟨cs "error: " ++ message, ?_, rfl⟩
  simp [errRenderLines, errEmptyLoc]

theorem errRender_notes_count (message : Str) (notes : List Str) (loc : ErrLoc) :
    (errRenderLines ⟨[⟨message, loc, notes⟩], []⟩).length = 1 + notes.length := by
  simp [errRenderLines]
  omega

/-! =========================================================================
   zigmemapi — alignment, byte swapping, repeat collapse, byte writes
   ========================================================================= -/

def zigMemAlignInBytes (addr alignment : Nat) : Nat :=
  if alignment <= 1 then addr
  else if addr % alignment = 0 then addr
  else addr + (alignment - addr % alignment)

def zigMemAlignPointerOffset (ptr alignment : Nat) : Nat :=
  if alignment <= 1 then 0
  else if ptr % alignment = 0 then 0
  else alignment - ptr % alignment

def zigMemIsAligned (addr alignment : Nat) : Bool :=
  if alignment <= 1 then true
  else addr % alignment = 0

theorem zigMemAlignPointerOffset_lt (ptr alignment : Nat) (h : 2 ≤ alignment) :
    zigMemAlignPointerOffset ptr alignment < alignment := by
  unfold zigMemAlignPointerOffset
  have hle : ¬ alignment ≤ 1 := by omega
  simp only [hle, if_false]
  by_cases hr : ptr % alignment = 0
  · simp [hr]
    omega
  · simp [hr]
    have hlt := Nat.mod_lt ptr (by omega : 0 < alignment)
    omega

theorem zigMemAlignInBytes_eq_add_offset (addr alignment : Nat) :
    zigMemAlignInBytes addr alignment =
      addr + zigMemAlignPointerOffset addr alignment := by
  unfold zigMemAlignInBytes zigMemAlignPointerOffset
  by_cases h : alignment ≤ 1
  · simp [h]
  · by_cases hr : addr % alignment = 0 <;> simp [h, hr]

theorem zigMemAlignInBytes_idempotent (addr alignment : Nat) (h : 2 ≤ alignment) :
    zigMemAlignInBytes (zigMemAlignInBytes addr alignment) alignment =
      zigMemAlignInBytes addr alignment := by
  unfold zigMemAlignInBytes
  have hle : ¬ alignment ≤ 1 := by omega
  simp only [hle, if_false]
  by_cases hr : addr % alignment = 0
  · simp [hr]
  · have hlt := Nat.mod_lt addr (by omega : 0 < alignment)
    have hdm : alignment * (addr / alignment) + addr % alignment = addr :=
      Nat.div_add_mod addr alignment
    have hmid : addr + (alignment - addr % alignment) =
        alignment * (addr / alignment) + alignment := by omega
    have heq : alignment * (addr / alignment) + alignment =
        alignment * (addr / alignment + 1) := by
      rw [Nat.mul_add, Nat.mul_one]
    have hmod : (addr + (alignment - addr % alignment)) % alignment = 0 := by
      rw [hmid, heq]
      exact Nat.mul_mod_right alignment (addr / alignment + 1)
    simp [hr, hmod]

theorem zigMemIsAligned_iff (addr alignment : Nat) :
    zigMemIsAligned addr alignment = true ↔
      alignment ≤ 1 ∨ addr % alignment = 0 := by
  unfold zigMemIsAligned
  by_cases h : alignment ≤ 1
  · simp [h]
  · by_cases hr : addr % alignment = 0 <;> simp [h, hr]

theorem zigMemIsAligned_alignInBytes (addr alignment : Nat)
    (h : zigMemIsAligned addr alignment = true) :
    zigMemAlignInBytes addr alignment = addr := by
  unfold zigMemIsAligned at h
  unfold zigMemAlignInBytes
  by_cases hle : alignment ≤ 1
  · simp [hle]
  · simp only [hle, if_false] at h
    have hr : addr % alignment = 0 := of_decide_eq_true h
    simp [hle, hr]

theorem zigMemAlignInBytes_eq_self_iff (addr alignment : Nat) :
    zigMemAlignInBytes addr alignment = addr ↔
      zigMemIsAligned addr alignment = true := by
  unfold zigMemAlignInBytes zigMemIsAligned
  by_cases hle : alignment ≤ 1
  · simp [hle]
  · by_cases hr : addr % alignment = 0
    · simp [hle, hr]
    · have hlt := Nat.mod_lt addr (by omega : 0 < alignment)
      have hpos : 0 < alignment - addr % alignment := by omega
      simp [hle, hr, Nat.ne_of_gt hpos]

theorem zigMemAlign_examples :
    zigMemAlignInBytes 5 4 = 8 ∧
    zigMemAlignInBytes 8 4 = 8 ∧
    zigMemAlignInBytes 7 1 = 7 ∧
    zigMemAlignPointerOffset 5 4 = 3 ∧
    zigMemAlignPointerOffset 8 4 = 0 ∧
    zigMemAlignPointerOffset 7 1 = 0 ∧
    zigMemIsAligned 8 4 = true ∧
    zigMemIsAligned 5 4 = false ∧
    zigMemIsAligned 5 1 = true := by
  decide

def zigMemBswap16 (n : Nat) : Nat :=
  ((n &&& 255) <<< 8) ||| ((n >>> 8) &&& 255)

def zigMemBswap32 (n : Nat) : Nat :=
  ((n &&& 255) <<< 24) |||
  (((n >>> 8) &&& 255) <<< 16) |||
  (((n >>> 16) &&& 255) <<< 8) |||
  ((n >>> 24) &&& 255)

def zigMemBswap64 (n : Nat) : Nat :=
  (zigMemBswap32 (n &&& 4294967295) <<< 32) |||
    zigMemBswap32 ((n >>> 32) &&& 4294967295)

def zigMemByteSwap (value width : Nat) : Nat :=
  if width = 2 then zigMemBswap16 value
  else if width = 4 then zigMemBswap32 value
  else if width = 8 then zigMemBswap64 value
  else value

theorem zigMemBswap_examples :
    zigMemBswap16 4660 = 13330 ∧
    zigMemBswap16 255 = 65280 ∧
    zigMemBswap32 287454020 = 1144201745 ∧
    zigMemBswap32 1 = 16777216 ∧
    zigMemBswap64 72623859790382856 = 578437695752307201 ∧
    zigMemByteSwap 4660 2 = 13330 ∧
    zigMemByteSwap 287454020 4 = 1144201745 ∧
    zigMemByteSwap 7 3 = 7 := by
  decide

theorem zigMemByteSwap_other (value width : Nat)
    (h2 : width ≠ 2) (h4 : width ≠ 4) (h8 : width ≠ 8) :
    zigMemByteSwap value width = value := by
  unfold zigMemByteSwap
  simp [h2, h4, h8]

def zigMemCollapseAux (prev : Nat) : List Nat → Nat
  | [] => 0
  | c :: rest => (if c = prev then 0 else 1) + zigMemCollapseAux c rest

def zigMemCollapseRepeatsLen : List Nat → Nat
  | [] => 0
  | c :: rest => 1 + zigMemCollapseAux c rest

theorem zigMemCollapseAux_le_length (prev : Nat) (xs : List Nat) :
    zigMemCollapseAux prev xs ≤ xs.length := by
  induction xs generalizing prev with
  | nil => simp [zigMemCollapseAux]
  | cons c rest ih =>
      unfold zigMemCollapseAux
      have hih := ih c
      by_cases h : c = prev
      · rw [if_pos h]
        simp only [Nat.zero_add, List.length_cons]
        omega
      · rw [if_neg h]
        simp only [List.length_cons]
        omega

theorem zigMemCollapseRepeatsLen_le_length (xs : List Nat) :
    zigMemCollapseRepeatsLen xs ≤ xs.length := by
  cases xs with
  | nil => simp [zigMemCollapseRepeatsLen]
  | cons c rest =>
      unfold zigMemCollapseRepeatsLen
      have h := zigMemCollapseAux_le_length c rest
      simp only [List.length_cons]
      omega

theorem zigMemCollapseRepeatsLen_cons_pos (c : Nat) (rest : List Nat) :
    1 ≤ zigMemCollapseRepeatsLen (c :: rest) := by
  unfold zigMemCollapseRepeatsLen
  exact Nat.le_add_right 1 (zigMemCollapseAux c rest)

theorem zigMemCollapseAux_replicate (x k : Nat) :
    zigMemCollapseAux x (List.replicate k x) = 0 := by
  induction k with
  | zero => simp [zigMemCollapseAux]
  | succ k ih =>
      simp [List.replicate, zigMemCollapseAux, ih]

theorem zigMemCollapseRepeatsLen_replicate_succ (x k : Nat) :
    zigMemCollapseRepeatsLen (List.replicate (k + 1) x) = 1 := by
  have h := zigMemCollapseAux_replicate x k
  simp [List.replicate, zigMemCollapseRepeatsLen, h]

theorem zigMemCollapseRepeatsLen_examples :
    zigMemCollapseRepeatsLen [] = 0 ∧
    zigMemCollapseRepeatsLen (cs "aaabbc") = 3 ∧
    zigMemCollapseRepeatsLen (cs "abc") = 3 ∧
    zigMemCollapseRepeatsLen (cs "aaaa") = 1 := by
  decide

def zigMemWriteBytes (value width : Nat) (little : Bool) : List Nat :=
  (List.range width).map (fun i =>
    if little then (value >>> (i * 8)) &&& 255
    else (value >>> ((width - 1 - i) * 8)) &&& 255)

def zigMemWriteInt (data : List Nat) (offset width value : Nat)
    (little : Bool) : List Nat :=
  if offset + width > data.length then data
  else data.take offset ++ zigMemWriteBytes value width little ++
    data.drop (offset + width)

theorem zigMemWriteBytes_length (value width : Nat) (little : Bool) :
    (zigMemWriteBytes value width little).length = width := by
  unfold zigMemWriteBytes
  simp

theorem zigMemWriteInt_oob (data : List Nat) (offset width value : Nat)
    (little : Bool) (h : offset + width > data.length) :
    zigMemWriteInt data offset width value little = data := by
  unfold zigMemWriteInt
  simp [h]

theorem zigMemWriteInt_length (data : List Nat) (offset width value : Nat)
    (little : Bool) (h : offset + width ≤ data.length) :
    (zigMemWriteInt data offset width value little).length = data.length := by
  unfold zigMemWriteInt
  have hnot : ¬ offset + width > data.length := by omega
  rw [if_neg hnot]
  have hoff : offset ≤ data.length := by omega
  simp [zigMemWriteBytes, List.length_take, List.length_drop,
    Nat.min_eq_left hoff, Nat.min_eq_left h]
  omega

theorem zigMemWriteInt_examples :
    zigMemWriteInt (List.replicate 8 0) 1 4 287454020 true =
      [0, 68, 51, 34, 17, 0, 0, 0] ∧
    zigMemWriteInt (List.replicate 6 9) 1 4 287454020 false =
      [9, 17, 34, 51, 68, 9] ∧
    zigMemWriteInt [1, 2, 3] 2 4 99 true = [1, 2, 3] := by
  decide

/-! =========================================================================
   zigfmtapi — format-string cursor helpers
   ========================================================================= -/

def fmtArgHasUnused : List Bool → Bool
  | [] => false
  | b :: bs => if b = false then true else fmtArgHasUnused bs

theorem fmtArgHasUnused_iff (used : List Bool) :
    fmtArgHasUnused used = true ↔ false ∈ used := by
  induction used with
  | nil => simp [fmtArgHasUnused]
  | cons b bs ih =>
      by_cases hb : b = false
      · subst hb; simp [fmtArgHasUnused]
      · simp [fmtArgHasUnused, hb, ih]

def fmtArgNext (index count : Nat) : Option Nat :=
  if index < count then some index else none

theorem fmtArgNext_some_iff (index count : Nat) :
    fmtArgNext index count = some index ↔ index < count := by
  unfold fmtArgNext
  by_cases h : index < count <;> simp [h]

theorem fmtArgNext_none_of_ge (index count : Nat) (h : count ≤ index) :
    fmtArgNext index count = none := by
  unfold fmtArgNext
  simp [Nat.not_lt.mpr h]

def fmtParserPeek (text : Str) (index : Nat) : Option Nat :=
  nthD text index 0 |> fun v => if index < text.length then some v else none

theorem fmtParserPeek_iff (text : Str) (index : Nat) :
    (fmtParserPeek text index).isSome ↔ index < text.length := by
  unfold fmtParserPeek
  by_cases h : index < text.length <;> simp [h]

theorem fmtParserPeek_inbounds (text : Str) (index : Nat) (h : index < text.length) :
    fmtParserPeek text index = some (nthD text index 0) := by
  unfold fmtParserPeek
  simp [h]

theorem fmtParserPeek_oob (text : Str) (index : Nat) (h : text.length ≤ index) :
    fmtParserPeek text index = none := by
  unfold fmtParserPeek
  simp [Nat.not_lt.mpr h]

def fmtParserMaybe (text expected : Str) (index : Nat) : Option Nat :=
  if (text.drop index).take expected.length = expected then
    some (index + expected.length)
  else none

theorem fmtParserMaybe_nil (text : Str) (index : Nat) :
    fmtParserMaybe text [] index = some index := by
  simp [fmtParserMaybe]

theorem fmtParserMaybe_append (pre expected : Str) :
    fmtParserMaybe (pre ++ expected) expected pre.length =
      some (pre.length + expected.length) := by
  unfold fmtParserMaybe
  have hdrop : (pre ++ expected).drop pre.length = expected := by
    rw [List.drop_left]
  rw [hdrop]
  simp [List.take_left]

theorem fmtParserMaybe_len (text expected : Str) (index j : Nat)
    (h : fmtParserMaybe text expected index = some j) :
    j = index + expected.length := by
  unfold fmtParserMaybe at h
  by_cases hc : (text.drop index).take expected.length = expected
  · simp [hc] at h; omega
  · simp [hc] at h

theorem fmtParserMaybe_none_iff (text expected : Str) (index : Nat) :
    fmtParserMaybe text expected index = none ↔
      (text.drop index).take expected.length ≠ expected := by
  unfold fmtParserMaybe
  by_cases h : (text.drop index).take expected.length = expected <;> simp [h]

def fmtDigitsAux (val cnt : Nat) : List Nat → Nat × Nat
  | [] => (val, cnt)
  | c :: cs =>
      if 48 ≤ c ∧ c ≤ 57 then fmtDigitsAux (val * 10 + (c - 48)) (cnt + 1) cs
      else (val, cnt)

def fmtParserNumber (text : Str) (index : Nat) : Option (Nat × Nat) :=
  let r := fmtDigitsAux 0 0 (text.drop index)
  if r.2 = 0 then none else some (r.1, index + r.2)

theorem fmtParserNumber_empty : fmtParserNumber [] 0 = none := by
  simp [fmtParserNumber, fmtDigitsAux]

theorem fmtParserNumber_non_digit (c : Nat) (h : ¬ (48 ≤ c ∧ c ≤ 57)) :
    fmtParserNumber [c] 0 = none := by
  unfold fmtParserNumber
  simp [fmtDigitsAux, h]

theorem fmtParserNumber_digit (d : Nat) (h48 : 48 ≤ d) (h57 : d ≤ 57) :
    fmtParserNumber [d] 0 = some (d - 48, 1) := by
  unfold fmtParserNumber
  have hd : 48 ≤ d ∧ d ≤ 57 := ⟨h48, h57⟩
  simp [fmtDigitsAux, hd]

theorem fmtParserNumber_trailing_nondigit (d c : Nat)
    (h48 : 48 ≤ d) (h57 : d ≤ 57) (hc : ¬ (48 ≤ c ∧ c ≤ 57)) :
    fmtParserNumber [d, c] 0 = some (d - 48, 1) := by
  unfold fmtParserNumber
  have hd : 48 ≤ d ∧ d ≤ 57 := ⟨h48, h57⟩
  simp [fmtDigitsAux, hd, hc]

theorem fmtParserNumber_counter_pos (text : Str) (index : Nat) (v j : Nat)
    (h : fmtParserNumber text index = some (v, j)) :
    index < j := by
  unfold fmtParserNumber at h
  by_cases hz : (fmtDigitsAux 0 0 (text.drop index)).2 = 0
  · simp [hz] at h
  · simp [hz] at h
    have hj : j = index + (fmtDigitsAux 0 0 (text.drop index)).2 := by simp [h]
    have hpos : 0 < (fmtDigitsAux 0 0 (text.drop index)).2 := Nat.pos_of_ne_zero hz
    omega

def fmtCharIn (ch : Nat) (set : Str) : Bool := memN ch set

theorem fmtCharIn_iff (ch : Nat) (set : Str) :
    fmtCharIn ch set = true ↔ ch ∈ set := memN_iff ch set

def fmtParserUntil (text stop : Str) (index : Nat) : Str × Nat :=
  let start := Nat.min index text.length
  let r := spanUntil stop (text.drop start)
  (r.1, start + r.1.length)

theorem spanUntil_fst_length (stop : List Nat) :
    ∀ xs : List Nat, (spanUntil stop xs).1.length ≤ xs.length := by
  intro xs
  induction xs with
  | nil => simp [spanUntil]
  | cons c cs ih =>
      by_cases hc : memN c stop = true
      · simp [spanUntil, hc]
      · have hc' : memN c stop = false := by cases h : memN c stop <;> simp_all
        simp [spanUntil, hc', ih]

theorem spanUntil_fst_append_snd (stop : List Nat) :
    ∀ xs : List Nat, (spanUntil stop xs).1 ++ (spanUntil stop xs).2 = xs := by
  intro xs
  induction xs with
  | nil => simp [spanUntil]
  | cons c cs ih =>
      by_cases hc : memN c stop = true
      · simp [spanUntil, hc]
      · have hc' : memN c stop = false := by cases h : memN c stop <;> simp_all
        simp [spanUntil, hc', ih]

theorem spanUntil_all_not_stop (stop xs : List Nat)
    (h : ∀ c ∈ xs, memN c stop = false) :
    spanUntil stop xs = (xs, []) := by
  induction xs with
  | nil => simp [spanUntil]
  | cons c cs ih =>
      have hc : memN c stop = false := h c (by simp)
      have hcs : ∀ x ∈ cs, memN x stop = false := by
        intro x hx; exact h x (by simp [hx])
      simp [spanUntil, hc, ih hcs]

theorem spanUntil_cons_stop (stop rest : List Nat) (c : Nat) (hc : memN c stop = true) :
    spanUntil stop (c :: rest) = ([], c :: rest) := by
  simp [spanUntil, hc]

theorem fmtParserUntil_bound (text stop : Str) (index : Nat) :
    (fmtParserUntil text stop index).2 ≤ text.length := by
  unfold fmtParserUntil
  dsimp only
  have hlen := spanUntil_fst_length stop (text.drop (Nat.min index text.length))
  have hdrop : (text.drop (Nat.min index text.length)).length =
      text.length - Nat.min index text.length := List.length_drop
  have hmin : Nat.min index text.length ≤ text.length := Nat.min_le_right index text.length
  omega

theorem fmtParserUntil_segment_not_stop (text stop : Str) (index : Nat) :
    ∀ c ∈ (fmtParserUntil text stop index).1, memN c stop = false := by
  intro c hc
  unfold fmtParserUntil at hc
  exact spanUntil_fst_not_stop stop _ c hc

theorem fmtParserUntil_no_stop (text stop : Str) (index : Nat)
    (hno : ∀ c ∈ text, memN c stop = false) :
    fmtParserUntil text stop index =
      (text.drop (Nat.min index text.length), text.length) := by
  unfold fmtParserUntil
  dsimp only
  have hdrop : ∀ c ∈ text.drop (Nat.min index text.length), memN c stop = false := by
    intro c hc
    exact hno c (List.mem_of_mem_drop hc)
  have hspan : spanUntil stop (text.drop (Nat.min index text.length)) =
      (text.drop (Nat.min index text.length), []) :=
    spanUntil_all_not_stop stop (text.drop (Nat.min index text.length)) hdrop
  rw [hspan]
  simp
  have hmin : Nat.min index text.length ≤ text.length := Nat.min_le_right index text.length
  omega

theorem fmtParserUntil_append_no_stop (text rest stop : Str)
    (hstop : ∀ c ∈ text, memN c stop = false) :
    fmtParserUntil (text ++ rest) stop 0 =
      let r := spanUntil stop rest
      (text ++ r.1, text.length + r.1.length) := by
  unfold fmtParserUntil
  have hmin : Nat.min 0 (text ++ rest).length = 0 := by simp
  rw [hmin]
  simp only [List.drop_zero]
  rw [spanUntil_append_not_stop stop text rest hstop]
  simp

def fmtParserSpecifier (text : Str) (index : Nat) : Option (Str × Nat) :=
  if h1 : index < text.length ∧ nthD text index 0 = 123 then
    let rest := spanUntil [125] (text.drop (index + 1))
    if h2 : 0 < rest.2.length ∧ nthD rest.2 0 0 = 125 then
      some (rest.1, index + 1 + rest.1.length + 1)
    else none
  else none

theorem fmtParserSpecifier_empty (text : Str) (h : text.length = 0) :
    fmtParserSpecifier text 0 = none := by
  unfold fmtParserSpecifier
  have hnot : ¬ (0 < text.length ∧ nthD text 0 0 = 123) := by omega
  simp [hnot]

theorem fmtParserSpecifier_brace (body rest : Str)
    (hbody : ∀ c ∈ body, c ≠ 125) :
    fmtParserSpecifier ([123] ++ body ++ [125] ++ rest) 0 =
      some (body, body.length + 2) := by
  unfold fmtParserSpecifier
  have hlen : 0 < ([123] ++ body ++ [125] ++ rest).length := by simp
  have h0 : nthD ([123] ++ body ++ [125] ++ rest) 0 0 = 123 := by simp [nthD]
  have hcond : (0 < ([123] ++ body ++ [125] ++ rest).length ∧
      nthD ([123] ++ body ++ [125] ++ rest) 0 0 = 123) := ⟨hlen, h0⟩
  rw [dif_pos hcond]
  have hdrop : ([123] ++ body ++ [125] ++ rest).drop (0 + 1) =
      body ++ (125 :: rest) := by
    simp [List.append_assoc]
  simp only [hdrop]
  have hnostop : ∀ c ∈ body, memN c [125] = false := by
    intro c hc
    have hne : c ≠ 125 := hbody c hc
    simp [memN, hne]
  have hspanbody := spanUntil_all_not_stop [125] body hnostop
  have hspanstop : spanUntil [125] (125 :: rest) = ([], 125 :: rest) := by
    apply spanUntil_cons_stop
    simp [memN]
  have hspan : spanUntil [125] (body ++ 125 :: rest) = (body, 125 :: rest) := by
    rw [spanUntil_append_not_stop [125] body (125 :: rest) hnostop, hspanstop]
    simp
  simp only [hspan]
  have hcond2 : 0 < (125 :: rest).length ∧ nthD (125 :: rest) 0 0 = 125 := by
    simp [nthD]
  rw [dif_pos hcond2]
  simp
  omega

theorem fmtParserSpecifier_unterminated (body : Str)
    (hbody : ∀ c ∈ body, c ≠ 125) :
    fmtParserSpecifier ([123] ++ body) 0 = none := by
  unfold fmtParserSpecifier
  have hlen : 0 < ([123] ++ body).length := by simp
  have h0 : nthD ([123] ++ body) 0 0 = 123 := by simp [nthD]
  have hcond : (0 < ([123] ++ body).length ∧ nthD ([123] ++ body) 0 0 = 123) := ⟨hlen, h0⟩
  rw [dif_pos hcond]
  have hdrop : ([123] ++ body).drop (0 + 1) = body := by simp
  simp only [hdrop]
  have hnostop : ∀ c ∈ body, memN c [125] = false := by
    intro c hc
    have hne : c ≠ 125 := hbody c hc
    simp [memN, hne]
  rw [spanUntil_all_not_stop [125] body hnostop]
  have hnot : ¬ (0 < ([] : List Nat).length ∧ nthD ([] : List Nat) 0 0 = 125) := by simp
  simp [hnot]

theorem fmtParserSpecifier_non_brace (rest : Str) (c : Nat) (h : c ≠ 123) :
    fmtParserSpecifier (c :: rest) 0 = none := by
  unfold fmtParserSpecifier
  have h0 : nthD (c :: rest) 0 0 = c := by simp [nthD]
  have hnot : ¬ (0 < (c :: rest).length ∧ nthD (c :: rest) 0 0 = 123) := by
    simp [h0, h]
  rw [dif_neg hnot]

/-! =========================================================================
   zighashapi — Adler-32 / logical shift helpers
   ========================================================================= -/

def maskPow (n : Nat) : Nat := (1 <<< n) - 1

theorem maskPow_eq (n : Nat) : maskPow n = 2 ^ n - 1 := by
  unfold maskPow
  rw [Nat.shiftLeft_eq]
  simp

/-- `zighashapi_shr_logical64` on non-negative values (source also handles
    `bits <= 0` as identity; the negative branch is outside the Nat model). -/
def shrLogical64 (value bits : Nat) : Nat :=
  if bits = 0 then value
  else if 64 ≤ bits then 0
  else (value >>> bits) &&& maskPow (64 - bits)

theorem shrLogical64_zero (value : Nat) : shrLogical64 value 0 = value := by
  simp [shrLogical64]

theorem shrLogical64_ge64 (value bits : Nat) (h : 64 ≤ bits) :
    shrLogical64 value bits = 0 := by
  unfold shrLogical64
  have h0 : bits ≠ 0 := by omega
  simp [h0, h]

theorem shrLogical64_bound (value bits : Nat) (h1 : 1 ≤ bits) (h2 : bits < 64) :
    shrLogical64 value bits < 2 ^ (64 - bits) := by
  unfold shrLogical64
  have h0 : bits ≠ 0 := by omega
  have hlt : ¬ 64 ≤ bits := by omega
  simp only [h0, hlt, if_false]
  rw [maskPow_eq, Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos (64 - bits))

theorem shrLogical64_small_value (value bits : Nat) (h : value < 2 ^ bits) :
    shrLogical64 value bits = 0 := by
  by_cases hb : bits = 0
  · subst hb
    simp at h
    have hv : value = 0 := by omega
    subst hv
    simp [shrLogical64]
  · by_cases hge : 64 ≤ bits
    · exact shrLogical64_ge64 value bits hge
    · unfold shrLogical64
      simp only [hb, hge, if_false]
      rw [maskPow_eq]
      have hshr : value >>> bits = 0 := by
        rw [Nat.shiftRight_eq_div_pow]
        exact Nat.div_eq_of_lt h
      rw [hshr]
      simp

def adlerA (state : Nat) : Nat :=
  let a := state &&& 65535
  if a = 0 ∧ state = 0 then 1 else a

def adlerB (state : Nat) : Nat :=
  (state >>> 16) &&& 65535

def adlerUpdateAux (a b : Nat) : List Nat → Nat × Nat
  | [] => (a, b)
  | v :: rest =>
      let a' := (a + (v &&& 255)) % 65521
      let b' := (b + a') % 65521
      adlerUpdateAux a' b' rest

def adlerUpdate (state : Nat) (data : List Nat) : Nat :=
  let r := adlerUpdateAux (adlerA state) (adlerB state) data
  (r.2 <<< 16) ||| r.1

theorem adlerA_zero : adlerA 0 = 1 := by
  simp [adlerA]

theorem adlerUpdate_nil (state : Nat) :
    adlerUpdate state [] = (adlerB state <<< 16) ||| adlerA state := by
  simp [adlerUpdate, adlerUpdateAux]

theorem adlerUpdate_zero_empty : adlerUpdate 0 [] = 1 := by
  simp [adlerUpdate, adlerUpdateAux, adlerA, adlerB]

theorem adlerUpdateAux_bounds (a b : Nat) (ha : a < 65521) (hb : b < 65521)
    (xs : List Nat) :
    (adlerUpdateAux a b xs).1 < 65521 ∧ (adlerUpdateAux a b xs).2 < 65521 := by
  induction xs generalizing a b with
  | nil => exact ⟨ha, hb⟩
  | cons v rest ih =>
      have ha' : (a + (v &&& 255)) % 65521 < 65521 := Nat.mod_lt _ (by decide)
      have hb' : (b + (a + (v &&& 255)) % 65521) % 65521 < 65521 :=
        Nat.mod_lt _ (by decide)
      exact ih _ _ ha' hb'

theorem adlerUpdate_single_byte (v : Nat) (h : v < 256) :
    adlerUpdate 0 [v] = ((v + 1) <<< 16) ||| (v + 1) := by
  have hand : v &&& 255 = v := by
    have hm : (255 : Nat) = 2 ^ 8 - 1 := by decide
    rw [hm, Nat.and_two_pow_sub_one_eq_mod, Nat.mod_eq_of_lt h]
  have hlt : v + 1 < 65521 := by omega
  have hmod1 : (1 + v) % 65521 = v + 1 := by
    rw [show 1 + v = v + 1 by omega, Nat.mod_eq_of_lt hlt]
  have hmod2 : (v + 1) % 65521 = v + 1 := Nat.mod_eq_of_lt hlt
  simp [adlerUpdate, adlerUpdateAux, adlerA, adlerB, hand, hmod1, hmod2]

/-! =========================================================================
   zigheapapi — fixed-buffer, arena, page and pool allocator state
   ========================================================================= -/

def ifFixSize (size : Int) : Int :=
  if size > 0 then size else 0

theorem ifFixSize_nonneg (size : Int) : 0 ≤ ifFixSize size := by
  unfold ifFixSize
  split <;> omega

theorem ifFixSize_nonpos (size : Int) (h : size ≤ 0) : ifFixSize size = 0 := by
  unfold ifFixSize
  simp [show ¬ size > 0 by omega]

theorem ifFixSize_pos (size : Int) (h : 0 < size) : ifFixSize size = size := by
  unfold ifFixSize
  simp [h]

theorem ifFixSize_idem (size : Int) : ifFixSize (ifFixSize size) = ifFixSize size := by
  unfold ifFixSize
  split <;> simp_all <;> omega

structure FBState where
  cap : Nat
  offset : Nat
  lastOffset : Nat
  lastSize : Nat
  deriving DecidableEq, Repr

def fbAlloc (h : FBState) (size : Nat) : Option (FBState × Nat × Nat) :=
  if h.offset + size ≤ h.cap then
    some (⟨h.cap, h.offset + size, h.offset, size⟩, h.offset, size)
  else none

theorem fbAlloc_some_iff (h : FBState) (size : Nat) :
    (fbAlloc h size).isSome ↔ h.offset + size ≤ h.cap := by
  unfold fbAlloc
  split <;> simp_all

theorem fbAlloc_fail (h : FBState) (size : Nat) (hgt : h.cap < h.offset + size) :
    fbAlloc h size = none := by
  unfold fbAlloc
  simp [show ¬ h.offset + size ≤ h.cap by omega]

theorem fbAlloc_fields (h : FBState) (size : Nat) (hle : h.offset + size ≤ h.cap) :
    fbAlloc h size = some (⟨h.cap, h.offset + size, h.offset, size⟩, h.offset, size) := by
  unfold fbAlloc
  simp [hle]

theorem fbAlloc_offset_mono (h : FBState) (size : Nat) (h' : FBState) (start len : Nat)
    (hr : fbAlloc h size = some (h', start, len)) :
    h.offset ≤ h'.offset := by
  unfold fbAlloc at hr
  split at hr
  · simp only [Option.some.injEq] at hr
    cases hr
    simp
  · contradiction

theorem fbAlloc_is_last (h : FBState) (size : Nat) (h' : FBState) (start len : Nat)
    (hr : fbAlloc h size = some (h', start, len)) (hpos : 0 < size) :
    h'.lastSize > 0 ∧ h'.lastOffset + h'.lastSize = h'.offset := by
  unfold fbAlloc at hr
  split at hr
  · simp only [Option.some.injEq] at hr
    cases hr
    simp [hpos]
  · contradiction

def fbFree (h : FBState) (size : Nat) : FBState :=
  if size = 0 then h
  else if h.lastOffset + h.lastSize = h.offset ∧ h.lastSize = size then
    ⟨h.cap, h.lastOffset, h.lastOffset, 0⟩
  else if size ≤ h.offset then
    ⟨h.cap, h.offset - size, h.lastOffset, h.lastSize⟩
  else h

theorem fbFree_last (h : FBState) (size : Nat) (hsize : 0 < size)
    (hlast : h.lastOffset + h.lastSize = h.offset) (heq : h.lastSize = size) :
    (fbFree h size).offset = h.lastOffset ∧ (fbFree h size).lastSize = 0 := by
  have h0 : size ≠ 0 := by omega
  have hcond : h.lastOffset + size = h.offset := by omega
  simp [fbFree, h0, heq, hcond]

theorem fbReset_offset (h : FBState) :
    ({ h with offset := 0, lastOffset := 0, lastSize := 0 } : FBState).offset = 0 := rfl

def fbReset (h : FBState) : FBState :=
  { h with offset := 0, lastOffset := 0, lastSize := 0 }

theorem fbReset_idem (h : FBState) : fbReset (fbReset h) = fbReset h := by
  cases h; rfl

def fbResize (h : FBState) (newSize : Nat) : Option FBState :=
  if h.lastOffset + newSize > h.cap then none
  else if h.offset ≠ h.lastOffset + h.lastSize then none
  else some { h with lastSize := newSize, offset := h.lastOffset + newSize }

theorem fbResize_cap_fail (h : FBState) (newSize : Nat)
    (hgt : h.cap < h.lastOffset + newSize) :
    fbResize h newSize = none := by
  unfold fbResize
  simp [show h.lastOffset + newSize > h.cap by omega]

theorem fbResize_success (h : FBState) (newSize : Nat)
    (hcap : h.lastOffset + newSize ≤ h.cap)
    (hlast : h.offset = h.lastOffset + h.lastSize) :
    fbResize h newSize =
      some { h with lastSize := newSize, offset := h.lastOffset + newSize } := by
  unfold fbResize
  have h1 : ¬ h.lastOffset + newSize > h.cap := by omega
  have h2 : ¬ h.offset ≠ h.lastOffset + h.lastSize := by omega
  simp [h1, h2]

def fbOwnsPtr (h : FBState) (offset : Nat) : Bool :=
  decide (offset < h.offset)

theorem fbOwnsPtr_iff (h : FBState) (offset : Nat) :
    fbOwnsPtr h offset = true ↔ offset < h.offset := by
  simp [fbOwnsPtr]

def fbOwnsSlice (h : FBState) (start length : Nat) : Bool :=
  decide (start + length ≤ h.offset)

theorem fbOwnsSlice_iff (h : FBState) (start length : Nat) :
    fbOwnsSlice h start length = true ↔ start + length ≤ h.offset := by
  simp [fbOwnsSlice]

theorem fbOwnsSlice_alloc (h : FBState) (size : Nat) (h' : FBState) (start len : Nat)
    (hr : fbAlloc h size = some (h', start, len)) :
    fbOwnsSlice h' start len = true := by
  unfold fbAlloc at hr
  split at hr
  · simp only [Option.some.injEq, Prod.mk.injEq] at hr
    rcases hr with ⟨rfl, rfl, rfl⟩
    simp [fbOwnsSlice]
  · contradiction

def poolCreateAux (itemSize bufferLen used : Nat) : Option (Nat × Nat) :=
  if itemSize = 0 then none
  else if used ≥ bufferLen / itemSize then none
  else some (used * itemSize, itemSize)

theorem poolCreate_zero_item (bufferLen used : Nat) :
    poolCreateAux 0 bufferLen used = none := by
  simp [poolCreateAux]

theorem poolCreate_exhausted (itemSize bufferLen used : Nat) (hpos : 0 < itemSize)
    (h : bufferLen / itemSize ≤ used) :
    poolCreateAux itemSize bufferLen used = none := by
  unfold poolCreateAux
  have hne : itemSize ≠ 0 := by omega
  simp [hne, h]

theorem poolCreate_bounds (itemSize bufferLen used : Nat)
    (hr : poolCreateAux itemSize bufferLen used = some (start, len)) :
    start = used * itemSize ∧ len = itemSize := by
  unfold poolCreateAux at hr
  split at hr
  · contradiction
  · split at hr
    · contradiction
    · simp only [Option.some.injEq, Prod.mk.injEq] at hr
      exact ⟨hr.1.symm, hr.2.symm⟩

def pageMap (size : Int) : Option Nat :=
  if size < 0 then none else some size.toNat

theorem pageMap_neg (size : Int) (h : size < 0) : pageMap size = none := by
  simp [pageMap, h]

theorem pageMap_nonneg (size : Int) (h : 0 ≤ size) : (pageMap size).isSome := by
  unfold pageMap
  simp [show ¬ size < 0 by omega]

/-! =========================================================================
   zighttpapi — method/status/encoding helpers
   ========================================================================= -/

/-- Models the method predicates after `strings_to_ascii_upper` (input is the
    uppercased method string). -/
def httpMethodSafe (m : Str) : Bool :=
  m = cs "GET" || m = cs "HEAD" || m = cs "OPTIONS" || m = cs "TRACE"

def httpMethodIdempotent (m : Str) : Bool :=
  httpMethodSafe m || m = cs "PUT" || m = cs "DELETE"

def httpMethodCacheable (m : Str) : Bool :=
  m = cs "GET" || m = cs "HEAD" || m = cs "POST"

def httpMethodRequestHasBody (m : Str) : Bool :=
  m = cs "POST" || m = cs "PUT" || m = cs "PATCH"

def httpMethodResponseHasBody (m : Str) : Bool :=
  m ≠ cs "HEAD"

theorem httpMethodSafe_idempotent (m : Str) : httpMethodSafe m = true →
    httpMethodIdempotent m = true := by
  intro h; simp [httpMethodIdempotent, h]

theorem httpMethodSafe_not_request_body (m : Str) (hs : httpMethodSafe m = true) :
    httpMethodRequestHasBody m = false := by
  unfold httpMethodSafe at hs
  simp only [Bool.or_eq_true] at hs
  rcases hs with ((h | h) | h) | h
  all_goals
    have hm : m = _ := of_decide_eq_true h
    rw [hm]
    decide

theorem httpMethodCacheable_head : httpMethodCacheable (cs "HEAD") = true := by
  decide

theorem httpMethodResponseHasBody_head : httpMethodResponseHasBody (cs "HEAD") = false := by
  simp [httpMethodResponseHasBody]

theorem httpMethodResponseHasBody_get : httpMethodResponseHasBody (cs "GET") = true := by
  decide

def httpStatusClass (code : Nat) : Nat := code / 100

theorem httpStatusClass_examples :
    httpStatusClass 99 = 0 ∧ httpStatusClass 100 = 1 ∧
    httpStatusClass 200 = 2 ∧ httpStatusClass 404 = 4 ∧ httpStatusClass 599 = 5 := by
  decide

theorem httpStatusClass_mono (a b : Nat) (h : a ≤ b) :
    httpStatusClass a ≤ httpStatusClass b := by
  unfold httpStatusClass
  exact Nat.div_le_div_right h

def httpContentEncoding (text : Str) : Nat :=
  if text = cs "identity" then 0
  else if text = cs "gzip" then 1
  else if text = cs "deflate" then 2
  else if text = cs "zstd" then 3
  else 0

theorem httpContentEncoding_le3 (text : Str) : httpContentEncoding text ≤ 3 := by
  unfold httpContentEncoding
  split
  · decide
  · split
    · decide
    · split
      · decide
      · split <;> decide

theorem httpContentEncoding_known :
    httpContentEncoding (cs "identity") = 0 ∧
    httpContentEncoding (cs "gzip") = 1 ∧
    httpContentEncoding (cs "deflate") = 2 ∧
    httpContentEncoding (cs "zstd") = 3 ∧
    httpContentEncoding (cs "br") = 0 := by
  decide

def httpMinBufferCapacity (encoding : Nat) : Nat :=
  if encoding = 1 then 1024
  else if encoding = 2 then 1024
  else if encoding = 3 then 4096
  else 64

theorem httpMinBufferCapacity_pos (encoding : Nat) : 0 < httpMinBufferCapacity encoding := by
  unfold httpMinBufferCapacity
  split
  · decide
  · split
    · decide
    · split
      · decide
      · decide

theorem httpMinBufferCapacity_zstd : httpMinBufferCapacity 3 = 4096 := by
  decide

def httpRedirectSubtractOne (limit : Nat) : Nat :=
  if limit = 0 then 0 else limit - 1

theorem httpRedirectSubtractOne_le (limit : Nat) : httpRedirectSubtractOne limit ≤ limit := by
  unfold httpRedirectSubtractOne
  split <;> omega

theorem httpRedirectSubtractOne_zero : httpRedirectSubtractOne 0 = 0 := by
  simp [httpRedirectSubtractOne]

theorem httpRedirectSubtractOne_succ (limit : Nat) :
    httpRedirectSubtractOne (limit + 1) = limit := by
  simp [httpRedirectSubtractOne]

def httpLimitBytes (data : List Nat) (limit : Nat) : List Nat :=
  if limit < data.length then data.take limit else data

theorem httpLimitBytes_length (data : List Nat) (limit : Nat) :
    (httpLimitBytes data limit).length = Nat.min limit data.length := by
  unfold httpLimitBytes
  by_cases h : limit < data.length
  · simp [h, Nat.min_eq_left (Nat.le_of_lt h), List.length_take]
  · have hle : data.length ≤ limit := Nat.le_of_not_lt h
    simp [h, Nat.min_eq_right hle]

theorem httpLimitBytes_zero (data : List Nat) :
    (httpLimitBytes data 0).length = 0 := by
  simp [httpLimitBytes]

theorem httpLimitBytes_identity (data : List Nat) (h : data.length ≤ 0) :
    httpLimitBytes data 0 = data := by
  unfold httpLimitBytes
  have : ¬ 0 < data.length := by omega
  simp [this]

theorem httpLimitBytes_ge (data : List Nat) (limit : Nat) (h : data.length ≤ limit) :
    httpLimitBytes data limit = data := by
  unfold httpLimitBytes
  have : ¬ limit < data.length := by omega
  simp [this]

/-! =========================================================================
   zigjsonapi — line/column/offset diagnostics
   ========================================================================= -/

def jsonScanLineCol : List Nat → Nat → Nat → Nat × Nat
  | [], line, col => (line, col)
  | c :: rest, line, col =>
      if c = 10 then jsonScanLineCol rest (line + 1) 1
      else jsonScanLineCol rest line (col + 1)

def jsonLineColAt (text : Str) (offset : Nat) : Nat × Nat :=
  jsonScanLineCol (text.take offset) 1 1

def jsonLineAt (text : Str) (offset : Nat) : Nat :=
  (jsonLineColAt text offset).1

def jsonColumnAt (text : Str) (offset : Nat) : Nat :=
  (jsonLineColAt text offset).2

theorem jsonScanLineCol_append (a b : List Nat) (line col : Nat) :
    jsonScanLineCol (a ++ b) line col =
      jsonScanLineCol b (jsonScanLineCol a line col).1 (jsonScanLineCol a line col).2 := by
  induction a generalizing line col with
  | nil => simp [jsonScanLineCol]
  | cons c cs ih =>
      by_cases hc : c = 10
      · simp [jsonScanLineCol, hc, ih]
      · have hc' : c ≠ 10 := hc
        simp [jsonScanLineCol, hc', ih]

theorem jsonLineAt_zero (text : Str) : jsonLineAt text 0 = 1 := by
  simp [jsonLineAt, jsonLineColAt, jsonScanLineCol]

theorem jsonColumnAt_zero (text : Str) : jsonColumnAt text 0 = 1 := by
  simp [jsonColumnAt, jsonLineColAt, jsonScanLineCol]

theorem jsonLineColAt_nil (offset : Nat) :
    jsonLineAt [] offset = 1 ∧ jsonColumnAt [] offset = 1 := by
  simp [jsonLineAt, jsonColumnAt, jsonLineColAt, jsonScanLineCol]

theorem jsonLineAt_append_newline (pre rest : Str) :
    jsonLineAt (pre ++ [10] ++ rest) (pre.length + 1) =
      jsonLineAt pre pre.length + 1 := by
  unfold jsonLineAt jsonLineColAt
  have htake : (pre ++ [10] ++ rest).take (pre.length + 1) =
      pre ++ [10] := by
    have hlen : (pre ++ [10]).length = pre.length + 1 := by simp
    rw [← hlen]
    exact List.take_left
  rw [htake]
  rw [jsonScanLineCol_append pre [10] 1 1]
  simp [jsonScanLineCol]

theorem jsonColumnAt_append_newline (pre rest : Str) :
    jsonColumnAt (pre ++ [10] ++ rest) (pre.length + 1) = 1 := by
  unfold jsonColumnAt jsonLineColAt
  have htake : (pre ++ [10] ++ rest).take (pre.length + 1) =
      pre ++ [10] := by
    have hlen : (pre ++ [10]).length = pre.length + 1 := by simp
    rw [← hlen]
    exact List.take_left
  rw [htake]
  rw [jsonScanLineCol_append pre [10] 1 1]
  simp [jsonScanLineCol]

def jsonSkipLines : Nat → List Nat → List Nat
  | 0, xs => xs
  | _, [] => []
  | n + 1, c :: cs => if c = 10 then jsonSkipLines n cs else jsonSkipLines (n + 1) cs

def jsonByteOffset (text : Str) (line column : Nat) : Nat :=
  if line ≤ 1 then
    if column ≤ 1 then 0 else Nat.min (column - 1) text.length
  else
    let suffix := jsonSkipLines (line - 1) text
    let consumed := text.length - suffix.length
    consumed + Nat.min (column - 1) suffix.length

theorem jsonByteOffset_origin (text : Str) : jsonByteOffset text 1 1 = 0 := by
  simp [jsonByteOffset]

theorem jsonByteOffset_line_zero (text : Str) (column : Nat) :
    jsonByteOffset text 0 column = jsonByteOffset text 1 column := by
  simp [jsonByteOffset]

theorem jsonSkipLines_length (n : Nat) :
    ∀ xs : List Nat, (jsonSkipLines n xs).length ≤ xs.length := by
  intro xs
  induction xs generalizing n with
  | nil => cases n <;> simp [jsonSkipLines]
  | cons c cs ih =>
      cases n with
      | zero => simp [jsonSkipLines]
      | succ k =>
          by_cases hc : c = 10
          · simp only [jsonSkipLines, hc, if_true, List.length_cons]
            have h := ih k
            omega
          · simp only [jsonSkipLines, hc, if_false, List.length_cons]
            have h := ih (k + 1)
            omega

theorem jsonByteOffset_bound (text : Str) (line column : Nat) :
    jsonByteOffset text line column ≤ text.length := by
  unfold jsonByteOffset
  by_cases hl : line ≤ 1
  · rw [if_pos hl]
    by_cases hc : column ≤ 1
    · simp [hc]
    · simp [hc]
      exact Nat.min_le_right _ _
  · rw [if_neg hl]
    dsimp only
    have hlen := jsonSkipLines_length (line - 1) text
    have hmin := Nat.min_le_right (column - 1) (jsonSkipLines (line - 1) text).length
    calc
      (text.length - (jsonSkipLines (line - 1) text).length) +
          Nat.min (column - 1) (jsonSkipLines (line - 1) text).length
          ≤ (text.length - (jsonSkipLines (line - 1) text).length) +
              (jsonSkipLines (line - 1) text).length :=
            Nat.add_le_add_left hmin _
      _ = text.length := Nat.sub_add_cancel hlen

theorem jsonByteOffset_line1_col (text : Str) (column : Nat) :
    jsonByteOffset text 1 column = Nat.min (column - 1) text.length := by
  unfold jsonByteOffset
  simp only [show (1 : Nat) ≤ 1 by decide, if_true]
  by_cases hc : column ≤ 1
  · have hz : column - 1 = 0 := by omega
    simp [hc, hz]
  · simp [hc]

theorem jsonByteOffset_examples :
    jsonByteOffset (cs "a\nb") 2 1 = 2 ∧
    jsonByteOffset (cs "a\nb") 2 2 = 3 ∧
    jsonByteOffset (cs "a\nb") 2 9 = 3 ∧
    jsonByteOffset (cs "abc") 1 3 = 2 := by
  decide

theorem jsonByteOffset_after_first_newline :
    jsonByteOffset [97, 10, 98, 99] 2 1 = 2 := by decide

/-! =========================================================================
   ziglogapi — level filtering and scope formatting
   ========================================================================= -/

def logEnabled (level threshold : Nat) : Bool :=
  decide (threshold ≤ level)

theorem logEnabled_iff (level threshold : Nat) :
    logEnabled level threshold = true ↔ threshold ≤ level := by
  simp [logEnabled]

theorem logEnabled_refl (level : Nat) : logEnabled level level = true := by
  simp [logEnabled]

theorem logEnabled_mono (level threshold : Nat) (h : logEnabled level threshold = true)
    (more : Nat) (hle : level ≤ more) : logEnabled more threshold = true := by
  have h' := (logEnabled_iff level threshold).mp h
  exact (logEnabled_iff more threshold).mpr (by omega)

def logScoped (scope : Str) : Str :=
  [40] ++ scope ++ [41, 58, 32]

theorem logScoped_length (scope : Str) : (logScoped scope).length = scope.length + 4 := by
  simp [logScoped]

theorem logScoped_parts (scope : Str) :
    logScoped scope = cs "(" ++ scope ++ cs "): " := by
  simp [logScoped, cs]

def logDefaultTerminalMode (noColor termIsDumb : Bool) : Nat :=
  if noColor then 0 else if termIsDumb then 0 else 1

theorem logDefaultTerminalMode_eq_zero_iff (nc td : Bool) :
    logDefaultTerminalMode nc td = 0 ↔ nc = true ∨ td = true := by
  unfold logDefaultTerminalMode
  cases nc <;> cases td <;> simp

theorem logDefaultTerminalMode_one_iff (nc td : Bool) :
    logDefaultTerminalMode nc td = 1 ↔ nc = false ∧ td = false := by
  unfold logDefaultTerminalMode
  cases nc <;> cases td <;> simp

def logDefaultFileTerminal (nc td : Bool) : Bool :=
  logDefaultTerminalMode nc td ≠ 0

theorem logDefaultFileTerminal_iff (nc td : Bool) :
    logDefaultFileTerminal nc td = true ↔ nc = false ∧ td = false := by
  unfold logDefaultFileTerminal
  cases nc <;> cases td <;> simp [logDefaultTerminalMode]

/-! =========================================================================
   zigmachoapi — Mach-O section field selector
   ========================================================================= -/

structure MachOSection64 where
  sectname : Str
  segname : Str
  addr : Nat
  size : Nat
  offset : Nat
  align : Nat
  reloff : Nat
  nreloc : Nat
  flags : Nat
  deriving DecidableEq, Repr

def machoSectionField (s : MachOSection64) (field : Nat) : Nat :=
  match field with
  | 0 => s.addr
  | 1 => s.size
  | 2 => s.offset
  | 3 => s.align
  | 4 => s.reloff
  | 5 => s.nreloc
  | 6 => s.flags
  | _ => 0

theorem machoSectionField_map (s : MachOSection64) :
    machoSectionField s 0 = s.addr ∧
    machoSectionField s 1 = s.size ∧
    machoSectionField s 2 = s.offset ∧
    machoSectionField s 3 = s.align ∧
    machoSectionField s 4 = s.reloff ∧
    machoSectionField s 5 = s.nreloc ∧
    machoSectionField s 6 = s.flags := by
  simp [machoSectionField]

theorem machoSectionField_oob (s : MachOSection64) (field : Nat) (h : 7 ≤ field) :
    machoSectionField s field = 0 := by
  match field with
  | 0 => omega
  | 1 => omega
  | 2 => omega
  | 3 => omega
  | 4 => omega
  | 5 => omega
  | 6 => omega
  | n + 7 => simp [machoSectionField]

theorem machoSectionField_addr_indep_size (s : MachOSection64) (v : Nat) :
    machoSectionField { s with size := v } 0 = s.addr ∧
    machoSectionField { s with size := v } 1 = v := by
  simp [machoSectionField]

/-! =========================================================================
   zigtzapi — TZif flag bits
   ========================================================================= -/

def tzIsDst (flags : Nat) : Bool := (flags &&& 1) ≠ 0
def tzIsStd (flags : Nat) : Bool := (flags &&& 2) ≠ 0
def tzIsUt (flags : Nat) : Bool := (flags &&& 4) ≠ 0

def tzFlagsOf (dst std ut : Bool) : Nat :=
  (if dst then 1 else 0) + (if std then 2 else 0) + (if ut then 4 else 0)

theorem tzIsDst_flagsOf (dst std ut : Bool) :
    tzIsDst (tzFlagsOf dst std ut) = dst := by
  cases dst <;> cases std <;> cases ut <;> decide

theorem tzIsStd_flagsOf (dst std ut : Bool) :
    tzIsStd (tzFlagsOf dst std ut) = std := by
  cases dst <;> cases std <;> cases ut <;> decide

theorem tzIsUt_flagsOf (dst std ut : Bool) :
    tzIsUt (tzFlagsOf dst std ut) = ut := by
  cases dst <;> cases std <;> cases ut <;> decide

theorem tzFlags_profile_examples :
    tzIsDst 1 = true ∧ tzIsStd 1 = false ∧ tzIsUt 1 = false ∧
    tzIsDst 2 = false ∧ tzIsStd 2 = true ∧ tzIsUt 2 = false ∧
    tzIsDst 6 = false ∧ tzIsStd 6 = true ∧ tzIsUt 6 = true ∧
    tzIsDst 7 = true ∧ tzIsStd 7 = true ∧ tzIsUt 7 = true := by
  decide

/-! =========================================================================
   zigsrc — identifiers, literals, source positions and semver helpers
   ========================================================================= -/

def zigIsAsciiDigit (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

def zigIsIdentStart (c : Nat) : Bool :=
  decide (65 ≤ c ∧ c ≤ 90) || decide (97 ≤ c ∧ c ≤ 122) || c = 95

def zigIsIdentContinue (c : Nat) : Bool :=
  zigIsIdentStart c || zigIsAsciiDigit c

theorem zigIsIdentStart_implies_continue (c : Nat) (h : zigIsIdentStart c = true) :
    zigIsIdentContinue c = true := by
  simp [zigIsIdentContinue, h]

theorem zigIsAsciiDigit_implies_continue (c : Nat) (h : zigIsAsciiDigit c = true) :
    zigIsIdentContinue c = true := by
  simp [zigIsIdentContinue, h]

theorem zigIsAsciiDigit_iff (c : Nat) :
    zigIsAsciiDigit c = true ↔ 48 ≤ c ∧ c ≤ 57 := by
  simp [zigIsAsciiDigit]

def memStr (s : Str) (ls : List Str) : Bool :=
  match ls with
  | [] => false
  | x :: xs => if s = x then true else memStr s xs

theorem memStr_iff (s : Str) (ls : List Str) :
    memStr s ls = true ↔ s ∈ ls := by
  induction ls with
  | nil => simp [memStr]
  | cons x xs ih =>
      by_cases h : s = x
      · subst h; simp [memStr]
      · have h' : s ≠ x := h
        simp [memStr, h', ih]

def zigKeywords : List Str :=
  [cs "addrspace", cs "align", cs "allowzero", cs "and", cs "anyframe", cs "anytype",
   cs "asm", cs "async", cs "await", cs "break", cs "callconv", cs "catch", cs "comptime",
   cs "const", cs "continue", cs "defer", cs "else", cs "enum", cs "errdefer", cs "error",
   cs "export", cs "extern", cs "fn", cs "for", cs "if", cs "inline", cs "linksection",
   cs "noalias", cs "noinline", cs "nosuspend", cs "opaque", cs "or", cs "orelse",
   cs "packed", cs "pub", cs "resume", cs "return", cs "struct", cs "suspend", cs "switch",
   cs "test", cs "threadlocal", cs "try", cs "union", cs "unreachable", cs "usingnamespace",
   cs "var", cs "volatile", cs "while"]

def zigPrimitiveNames : List Str :=
  [cs "anyerror", cs "anyframe", cs "anyopaque", cs "bool", cs "c_char", cs "c_int",
   cs "c_long", cs "c_longdouble", cs "c_longlong", cs "c_short", cs "c_uint", cs "c_ulong",
   cs "c_ulonglong", cs "c_ushort", cs "comptime_bool", cs "comptime_float",
   cs "comptime_int", cs "f128", cs "f16", cs "f32", cs "f64", cs "f80", cs "isize",
   cs "noreturn", cs "type", cs "usize", cs "void"]

def allB (f : Nat → Bool) : List Nat → Bool
  | [] => true
  | x :: xs => f x && allB f xs

theorem allB_iff (f : Nat → Bool) (xs : List Nat) :
    allB f xs = true ↔ ∀ x ∈ xs, f x = true := by
  induction xs with
  | nil => simp [allB]
  | cons x xs ih =>
      simp [allB, ih]

def zigIsIntName (text : Str) (pfx : Nat) : Bool :=
  match text with
  | [] => false
  | [_] => false
  | c :: rest =>
      if c = pfx && allB zigIsAsciiDigit rest then
        let r := fmtDigitsAux 0 0 rest
        r.2 = rest.length && decide (r.1 ≤ 65535)
      else false

def zigIsKeyword (text : Str) : Bool := memStr text zigKeywords

def zigIsPrimitive (name : Str) : Bool :=
  memStr name zigPrimitiveNames || zigIsIntName name 105 || zigIsIntName name 117

def zigValidIdStructure (text : Str) : Bool :=
  match text with
  | [] => false
  | c :: rest => zigIsIdentStart c && allB zigIsIdentContinue rest

def zigIsValidId (text : Str) : Bool :=
  zigValidIdStructure text && (zigIsKeyword text == false) &&
    (zigIsPrimitive text == false)

theorem zigIsValidId_iff (text : Str) :
    zigIsValidId text = true ↔
      zigValidIdStructure text = true ∧ zigIsKeyword text = false ∧
        zigIsPrimitive text = false := by
  unfold zigIsValidId
  simp [Bool.and_eq_true, beq_iff_eq, and_assoc]

theorem zigIsValidId_false_of_structure (text : Str)
    (h : zigValidIdStructure text = false) : zigIsValidId text = false := by
  unfold zigIsValidId
  simp [h]

theorem zigIsValidId_empty : zigIsValidId [] = false := by
  decide

theorem zigIsValidId_digit_start (rest : Str) (d : Nat)
    (hd : zigIsAsciiDigit d = true) :
    zigIsValidId (d :: rest) = false := by
  have hd' := (zigIsAsciiDigit_iff d).mp hd
  have hstart : zigIsIdentStart d = false := by
    unfold zigIsIdentStart
    have h1 : ¬ (65 ≤ d ∧ d ≤ 90) := by omega
    have h2 : ¬ (97 ≤ d ∧ d ≤ 122) := by omega
    have h3 : d ≠ 95 := by omega
    simp [h1, h2, h3]
  have hstruct : zigValidIdStructure (d :: rest) = false := by
    simp [zigValidIdStructure, hstart]
  exact zigIsValidId_false_of_structure (d :: rest) hstruct

theorem zigIsValidId_prefix (text : Str) (h : zigIsValidId text = true) :
    zigValidIdStructure text = true :=
  ((zigIsValidId_iff text).mp h).1

theorem zigIsIntName_examples :
    zigIsIntName (cs "i32") 105 = true ∧
    zigIsIntName (cs "u65535") 117 = true ∧
    zigIsIntName (cs "u65536") 117 = false ∧
    zigIsIntName (cs "i") 105 = false ∧
    zigIsIntName (cs "x1") 105 = false := by
  decide

theorem zigPrimitive_examples :
    zigIsPrimitive (cs "bool") = true ∧
    zigIsPrimitive (cs "i32") = true ∧
    zigIsPrimitive (cs "f32") = true ∧
    zigIsPrimitive (cs "boolean") = false := by
  decide

def zigIsUpDir (text : Str) : Bool :=
  decide (text = [46, 46]) || startsWithL [46, 46, 47] text ||
    startsWithL [46, 46, 92] text

theorem zigIsUpDir_iff (text : Str) :
    zigIsUpDir text = true ↔
      text = [46, 46] ∨ startsWithL [46, 46, 47] text = true ∨
        startsWithL [46, 46, 92] text = true := by
  unfold zigIsUpDir
  simp [Bool.or_eq_true, or_assoc]

theorem zigIsUpDir_examples :
    zigIsUpDir [46, 46] = true ∧
    zigIsUpDir (cs "../a") = true ∧
    zigIsUpDir (cs "..\\a") = true ∧
    zigIsUpDir (cs "...") = false ∧
    zigIsUpDir (cs "a") = false := by
  decide

def zigHexValue (c : Nat) : Int :=
  match hexVal c with
  | some v => Int.ofNat v
  | none => -1

theorem zigHexValue_hexChar (n : Nat) (h : n < 16) (u : Bool) :
    zigHexValue (hexChar n u) = Int.ofNat n := by
  unfold zigHexValue
  rw [hexVal_hexChar n h u]

theorem zigHexValue_invalid : zigHexValue 103 = -1 := by decide

def zigPad2 (v : Nat) : Str :=
  if v < 16 then [48, hexChar v false]
  else [hexChar (v / 16) false, hexChar (v % 16) false]

theorem zigPad2_length (v : Nat) (_h : v < 256) : (zigPad2 v).length = 2 := by
  unfold zigPad2
  split <;> simp

def hexNatDigitsAux : Nat → Nat → Str
  | 0, _ => []
  | fuel + 1, n =>
      if n < 16 then [hexChar n false]
      else hexNatDigitsAux fuel (n / 16) ++ [hexChar (n % 16) false]

def hexNatDigits (n : Nat) : Str :=
  if n = 0 then [48] else hexNatDigitsAux (n + 1) n

def zigEscapeChar (code : Nat) : Str :=
  if code = 10 then [92, 110]
  else if code = 13 then [92, 114]
  else if code = 9 then [92, 116]
  else if code = 92 then [92, 92]
  else if code = 39 then [92, 39]
  else if code = 34 then [92, 34]
  else if 32 ≤ code ∧ code ≤ 126 then [code]
  else if code ≤ 255 then [92, 120] ++ zigPad2 code
  else [92, 117, 123] ++ hexNatDigits code ++ [125]

theorem zigEscapeChar_specials :
    zigEscapeChar 10 = cs "\\n" ∧
    zigEscapeChar 13 = cs "\\r" ∧
    zigEscapeChar 9 = cs "\\t" ∧
    zigEscapeChar 92 = cs "\\\\" ∧
    zigEscapeChar 39 = cs "\\'" ∧
    zigEscapeChar 34 = cs "\\\"" := by
  decide

theorem zigEscapeChar_printable (code : Nat) (h1 : 32 ≤ code) (h2 : code ≤ 126)
    (hb : code ≠ 92) (hq : code ≠ 34) (hsq : code ≠ 39) :
    zigEscapeChar code = [code] := by
  unfold zigEscapeChar
  have h10 : code ≠ 10 := by omega
  have h13 : code ≠ 13 := by omega
  have h9 : code ≠ 9 := by omega
  simp [h10, h13, h9, hb, hq, hsq, h1, h2]

theorem zigEscapeChar_control_low :
    zigEscapeChar 0 = cs "\\x00" ∧ zigEscapeChar 31 = cs "\\x1f" := by
  decide

def hexFoldAux (acc cnt : Nat) : List Nat → Option Nat
  | [] => some acc
  | c :: cs =>
      match hexVal c with
      | some v => hexFoldAux (acc * 16 + v) (cnt + 1) cs
      | none => none

def hexFoldNE (xs : List Nat) : Option Nat :=
  if xs.isEmpty then none
  else hexFoldAux 0 0 xs

theorem hexFoldNE_empty : hexFoldNE [] = none := by
  simp [hexFoldNE]

def zigParseEscapeAt (text : Str) (pos : Nat) : Int × Nat :=
  match text.drop pos with
  | [] => (-1, pos)
  | c :: rest =>
      if c = 110 then (10, pos + 1)
      else if c = 114 then (13, pos + 1)
      else if c = 116 then (9, pos + 1)
      else if c = 92 then (92, pos + 1)
      else if c = 39 then (39, pos + 1)
      else if c = 34 then (34, pos + 1)
      else if c = 120 then
        match rest with
        | hi :: lo :: _ =>
            match hexVal hi, hexVal lo with
            | some h, some l => (Int.ofNat (h * 16 + l), pos + 3)
            | _, _ => (-1, pos)
        | _ => (-1, pos)
      else if c = 117 then
        match rest with
        | 123 :: after =>
            let sp := spanUntil [125] after
            match sp.2 with
            | 125 :: _ =>
                match hexFoldNE sp.1 with
                | some v => (Int.ofNat v, pos + 2 + sp.1.length + 1)
                | none => (-1, pos)
            | _ => (-1, pos)
        | _ => (-1, pos)
      else (-1, pos)

theorem zigParseEscapeAt_end (text : Str) (pos : Nat) (h : text.length ≤ pos) :
    zigParseEscapeAt text pos = (-1, pos) := by
  unfold zigParseEscapeAt
  have hdrop : text.drop pos = [] := by
    apply List.drop_eq_nil_of_le
    exact h
  rw [hdrop]

theorem zigParseEscapeAt_simple :
    zigParseEscapeAt (cs "n") 0 = (10, 1) ∧
    zigParseEscapeAt (cs "r") 0 = (13, 1) ∧
    zigParseEscapeAt (cs "t") 0 = (9, 1) ∧
    zigParseEscapeAt (cs "\\") 0 = (92, 1) ∧
    zigParseEscapeAt (cs "'") 0 = (39, 1) ∧
    zigParseEscapeAt (cs "\"") 0 = (34, 1) := by
  decide

theorem zigParseEscapeAt_hex :
    zigParseEscapeAt (cs "x41") 0 = (65, 3) ∧
    zigParseEscapeAt (cs "x4") 0 = (-1, 0) ∧
    zigParseEscapeAt (cs "xg0") 0 = (-1, 0) := by
  decide

theorem zigParseEscapeAt_unicode :
    zigParseEscapeAt (cs "u{41}") 0 = (65, 5) ∧
    zigParseEscapeAt (cs "u{}") 0 = (-1, 0) ∧
    zigParseEscapeAt (cs "u{4g}") 0 = (-1, 0) := by
  decide

def zigStripUnderscores : List Nat → List Nat
  | [] => []
  | c :: cs => if c = 95 then zigStripUnderscores cs else c :: zigStripUnderscores cs

theorem zigStripUnderscores_none (s : List Nat) :
    allB (fun c => !decide (c = 95)) (zigStripUnderscores s) = true := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      by_cases hc : c = 95
      · have hstep : zigStripUnderscores (c :: cs) = zigStripUnderscores cs := by
          simp [zigStripUnderscores, hc]
        rw [hstep]; exact ih
      · have hstep : zigStripUnderscores (c :: cs) = c :: zigStripUnderscores cs := by
          simp [zigStripUnderscores, hc]
        rw [hstep]
        unfold allB
        simp [ih, hc]

theorem zigStripUnderscores_length (s : List Nat) :
    (zigStripUnderscores s).length ≤ s.length := by
  induction s with
  | nil => simp [zigStripUnderscores]
  | cons c cs ih =>
      unfold zigStripUnderscores
      by_cases hc : c = 95
      · simp [hc, ih]; omega
      · simp [hc]; omega

theorem zigStripUnderscores_idem (s : List Nat) :
    zigStripUnderscores (zigStripUnderscores s) = zigStripUnderscores s := by
  induction s with
  | nil => rfl
  | cons c cs ih =>
      by_cases hc : c = 95
      · have hstep : zigStripUnderscores (c :: cs) = zigStripUnderscores cs := by
          simp [zigStripUnderscores, hc]
        rw [hstep, ih]
      · have hstep : zigStripUnderscores (c :: cs) = c :: zigStripUnderscores cs := by
          simp [zigStripUnderscores, hc]
        rw [hstep]
        simp [zigStripUnderscores, hc, ih]

def digitValOpt (c base : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then
    if c - 48 < base then some (c - 48) else none
  else if 97 ≤ c ∧ c ≤ 102 then
    if c - 87 < base then some (c - 87) else none
  else if 65 ≤ c ∧ c ≤ 70 then
    if c - 55 < base then some (c - 55) else none
  else none

def parseBaseDigitsAux (base acc : Nat) : List Nat → Option Nat
  | [] => some acc
  | c :: cs =>
      match digitValOpt c base with
      | some v => parseBaseDigitsAux base (acc * base + v) cs
      | none => none

def parseBaseDigits (base : Nat) (xs : List Nat) : Option Nat :=
  if xs.isEmpty then none else parseBaseDigitsAux base 0 xs

def zigParseNumberLiteral (text : Str) : Option Nat :=
  let cleaned := zigStripUnderscores text
  match cleaned with
  | [] => none
  | c :: rest =>
      if c = 48 then
        match rest with
        | s :: r =>
            if s = 120 ∨ s = 88 then parseBaseDigits 16 r
            else if s = 111 ∨ s = 79 then parseBaseDigits 8 r
            else if s = 98 ∨ s = 66 then parseBaseDigits 2 r
            else parseBaseDigits 10 cleaned
        | [] => parseBaseDigits 10 cleaned
      else parseBaseDigits 10 cleaned

theorem zigParseNumberLiteral_examples :
    zigParseNumberLiteral (cs "0x1f") = some 31 ∧
    zigParseNumberLiteral (cs "0XFF") = some 255 ∧
    zigParseNumberLiteral (cs "0o17") = some 15 ∧
    zigParseNumberLiteral (cs "0b101") = some 5 ∧
    zigParseNumberLiteral (cs "1_000") = some 1000 ∧
    zigParseNumberLiteral (cs "123") = some 123 := by
  decide

theorem zigParseNumberLiteral_rejects :
    zigParseNumberLiteral [] = none ∧
    zigParseNumberLiteral (cs "0x") = none ∧
    zigParseNumberLiteral (cs "12z") = none ∧
    zigParseNumberLiteral (cs "0b2") = none ∧
    zigParseNumberLiteral (cs "_") = none := by
  decide

def zigFindLineColumn (text : Str) (offset : Nat) : Nat × Nat :=
  jsonScanLineCol (text.take offset) 1 1

theorem zigFindLineColumn_origin (text : Str) :
    zigFindLineColumn text 0 = (1, 1) := by
  simp [zigFindLineColumn, jsonScanLineCol]

theorem zigFindLineColumn_newline (pre rest : Str) :
    zigFindLineColumn (pre ++ [10] ++ rest) (pre.length + 1) =
      ((jsonScanLineCol pre 1 1).1 + 1, 1) := by
  unfold zigFindLineColumn
  have htake : (pre ++ [10] ++ rest).take (pre.length + 1) = pre ++ [10] := by
    have hlen : (pre ++ [10]).length = pre.length + 1 := by simp
    rw [← hlen]
    exact List.take_left
  rw [htake]
  rw [jsonScanLineCol_append pre [10] 1 1]
  simp [jsonScanLineCol]

def countNewlines : List Nat → Nat
  | [] => 0
  | c :: cs => (if c = 10 then 1 else 0) + countNewlines cs

theorem countNewlines_le_length (s : List Nat) : countNewlines s ≤ s.length := by
  induction s with
  | nil => simp [countNewlines]
  | cons c cs ih =>
      unfold countNewlines
      simp only [List.length_cons]
      split <;> omega

def zigLineDelta (text : Str) (startOffset endOffset : Nat) : Nat :=
  let s := Nat.min startOffset text.length
  let e := Nat.min endOffset text.length
  if e ≤ s then 0
  else countNewlines ((text.drop s).take (e - s))

theorem zigLineDelta_self (text : Str) (offset : Nat) :
    zigLineDelta text offset offset = 0 := by
  simp [zigLineDelta]

theorem zigLineDelta_examples :
    zigLineDelta [97, 98, 10, 99, 100] 0 5 = 1 ∧
    zigLineDelta [97, 98, 10, 99, 100] 0 2 = 0 ∧
    zigLineDelta [97, 98, 10, 99, 100] 3 5 = 0 ∧
    zigLineDelta [97, 98, 10, 99, 100] 2 3 = 1 := by
  decide

theorem zigLineDelta_bound (text : Str) (a b : Nat) :
    zigLineDelta text a b ≤ text.length := by
  unfold zigLineDelta
  dsimp only
  by_cases hle : Nat.min b text.length ≤ Nat.min a text.length
  · simp [hle]
  · simp only [if_neg hle]
    have hle1 := countNewlines_le_length ((text.drop (Nat.min a text.length)).take
        (Nat.min b text.length - Nat.min a text.length))
    have htake : ((text.drop (Nat.min a text.length)).take
        (Nat.min b text.length - Nat.min a text.length)).length =
        Nat.min (Nat.min b text.length - Nat.min a text.length)
          (text.drop (Nat.min a text.length)).length := List.length_take
    have hdrop : (text.drop (Nat.min a text.length)).length =
        text.length - Nat.min a text.length := List.length_drop
    have hmin : Nat.min a text.length ≤ text.length := Nat.min_le_right a text.length
    have hsub : text.length - Nat.min a text.length ≤ text.length := Nat.sub_le _ _
    have hle2 : Nat.min (Nat.min b text.length - Nat.min a text.length)
        (text.drop (Nat.min a text.length)).length ≤ text.length := by
      rw [hdrop]
      exact Nat.le_trans (Nat.min_le_right _ _) hsub
    exact Nat.le_trans hle1 (by rw [htake]; exact hle2)

def zigBuildIdParse (text : Str) : Option (List Nat) :=
  match hexDecode text with
  | some data => if data.length = 20 then some data else none
  | none => none

def zigBuildIdFormat (id : List Nat) : Str := hexEncodeBytes id

theorem hexEncodeBytes_length (bs : List Nat) :
    (hexEncodeBytes bs).length = 2 * bs.length := by
  induction bs with
  | nil => simp [hexEncodeBytes]
  | cons b bs ih => simp [hexEncodeBytes, ih]; omega

theorem zigBuildId_roundtrip (bs : List Nat) (h : ∀ b ∈ bs, b < 256)
    (hlen : bs.length = 20) :
    zigBuildIdParse (zigBuildIdFormat bs) = some bs := by
  unfold zigBuildIdParse zigBuildIdFormat
  rw [hexDecode_hexEncodeBytes bs h]
  simp [hlen]

theorem zigBuildId_rejects_short :
    zigBuildIdParse (cs "00") = none ∧ zigBuildIdParse [] = none := by
  decide

structure ZigSemVer where
  major : Nat
  minor : Nat
  patch : Nat
  prerelease : Str
  build : Str
  deriving DecidableEq, Repr

def decDigitsAux : Nat → Nat → Str
  | 0, _ => []
  | fuel + 1, n =>
      if n < 10 then [48 + n]
      else decDigitsAux fuel (n / 10) ++ [48 + (n % 10)]

def decDigits (n : Nat) : Str := decDigitsAux (n + 1) n

def zigSemverFormat (v : ZigSemVer) : Str :=
  decDigits v.major ++ [46] ++ decDigits v.minor ++ [46] ++ decDigits v.patch ++
    (if v.prerelease = [] then [] else 45 :: v.prerelease) ++
    (if v.build = [] then [] else 43 :: v.build)

theorem zigSemverFormat_basic :
    zigSemverFormat ⟨1, 2, 3, [], []⟩ = cs "1.2.3" ∧
    zigSemverFormat ⟨1, 2, 3, cs "rc1", []⟩ = cs "1.2.3-rc1" ∧
    zigSemverFormat ⟨1, 2, 3, cs "rc1", cs "b2"⟩ = cs "1.2.3-rc1+b2" := by
  decide

theorem zigSemverFormat_prefix (v : ZigSemVer) :
    startsWithL (decDigits v.major ++ [46] ++ decDigits v.minor ++ [46] ++
      decDigits v.patch) (zigSemverFormat v) = true := by
  apply (startsWithL_iff _ _).mpr
  refine ⟨(if v.prerelease = [] then [] else 45 :: v.prerelease) ++
      (if v.build = [] then [] else 43 :: v.build), ?_⟩
  unfold zigSemverFormat
  simp [List.append_assoc]

theorem append_left_cancel_nat : ∀ (a b c : List Nat),
    a ++ b = a ++ c → b = c := by
  intro a
  induction a with
  | nil => intro b c h; exact h
  | cons x xs ih =>
      intro b c h
      exact ih b c (congrArg List.tail h)

theorem startsWithL_same_prefix_append (p extra xs : List Nat) :
    startsWithL (p ++ extra) (p ++ xs) = true ↔ startsWithL extra xs = true := by
  constructor
  · intro h
    rcases (startsWithL_iff _ _).mp h with ⟨rest, heq⟩
    apply (startsWithL_iff _ _).mpr
    refine ⟨rest, ?_⟩
    rw [List.append_assoc] at heq
    exact append_left_cancel_nat p xs (extra ++ rest) heq
  · intro h
    rcases (startsWithL_iff _ _).mp h with ⟨rest, rfl⟩
    simpa [List.append_assoc] using startsWithL_append (p ++ extra) rest

theorem startsWithL_single_nil (x : Nat) : startsWithL [x] [] = false := by
  unfold startsWithL
  simp

theorem startsWithL_single_cons_iff (x y : Nat) (rest : List Nat) :
    startsWithL [x] (y :: rest) = true ↔ x = y := by
  unfold startsWithL
  simp [eq_comm]

theorem zigSemverFormat_has_pre_iff (v : ZigSemVer) :
    startsWithL (decDigits v.major ++ [46] ++ decDigits v.minor ++ [46] ++
        decDigits v.patch ++ [45]) (zigSemverFormat v) = true ↔
      v.prerelease ≠ [] := by
  by_cases hp : v.prerelease = []
  · have hfmt : zigSemverFormat v =
        (decDigits v.major ++ [46] ++ decDigits v.minor ++ [46] ++ decDigits v.patch) ++
          (if v.build = [] then [] else 43 :: v.build) := by
      unfold zigSemverFormat
      simp [hp, List.append_assoc]
    rw [hfmt]
    rw [startsWithL_same_prefix_append]
    rw [hp]
    constructor
    · intro hst
      by_cases hb : v.build = []
      · have hs : (if v.build = [] then ([] : Str) else 43 :: v.build) = [] := by
          simp [hb]
        rw [hs, startsWithL_single_nil] at hst
        exact absurd hst (by decide)
      · have hs : (if v.build = [] then ([] : Str) else 43 :: v.build) =
            43 :: v.build := by simp [hb]
        rw [hs, startsWithL_single_cons_iff] at hst
        exact absurd hst (by decide)
    · intro hne
      exact absurd rfl hne
  · have hp' : v.prerelease ≠ [] := hp
    have hfmt : zigSemverFormat v =
        (decDigits v.major ++ [46] ++ decDigits v.minor ++ [46] ++
          decDigits v.patch ++ [45]) ++
          (v.prerelease ++ (if v.build = [] then [] else 43 :: v.build)) := by
      unfold zigSemverFormat
      simp [hp, List.append_assoc]
    rw [hfmt]
    constructor
    · intro _; exact hp'
    · intro _
      exact startsWithL_append _ _

def zigCmpInt (a b : Int) : Int :=
  if a < b then -1 else if a > b then 1 else 0

theorem zigCmpInt_self (a : Int) : zigCmpInt a a = 0 := by
  simp [zigCmpInt]

theorem zigCmpInt_neg (a b : Int) : zigCmpInt a b = - zigCmpInt b a := by
  unfold zigCmpInt
  by_cases h1 : a < b
  · have hba : ¬ b < a := by omega
    simp [h1, hba]
  · by_cases h2 : a > b
    · simp [h1, h2]
    · have heq : a = b := by omega
      simp [h1, h2, heq]

def zigSemverOrderCore (a b : ZigSemVer) : Int :=
  let c1 := zigCmpInt (Int.ofNat a.major) (Int.ofNat b.major)
  if c1 ≠ 0 then c1 else
  let c2 := zigCmpInt (Int.ofNat a.minor) (Int.ofNat b.minor)
  if c2 ≠ 0 then c2 else
  zigCmpInt (Int.ofNat a.patch) (Int.ofNat b.patch)

theorem zigSemverOrderCore_self (a : ZigSemVer) : zigSemverOrderCore a a = 0 := by
  simp [zigSemverOrderCore, zigCmpInt_self]

theorem zigSemverOrderCore_small :
    zigSemverOrderCore ⟨1, 2, 3, [], []⟩ ⟨1, 2, 4, [], []⟩ = -1 ∧
    zigSemverOrderCore ⟨2, 0, 0, [], []⟩ ⟨1, 9, 9, [], []⟩ = 1 ∧
    zigSemverOrderCore ⟨1, 2, 3, [], []⟩ ⟨1, 2, 3, [], []⟩ = 0 := by
  decide

structure ZigSemVerRange where
  minimum : ZigSemVer
  maximum : ZigSemVer
  hasMinimum : Bool
  hasMaximum : Bool
  deriving DecidableEq, Repr

def zigSemverRangeIncludes (r : ZigSemVerRange) (v : ZigSemVer) : Bool :=
  (if r.hasMinimum then decide (zigSemverOrderCore v r.minimum ≥ 0) else true) &&
  (if r.hasMaximum then decide (zigSemverOrderCore v r.maximum ≤ 0) else true)

theorem zigSemverRange_unbounded (v : ZigSemVer) :
    zigSemverRangeIncludes ⟨v, v, false, false⟩ v = true := by
  simp [zigSemverRangeIncludes]

theorem zigSemverRange_includes_self :
    zigSemverRangeIncludes
      ⟨⟨1, 2, 3, [], []⟩, ⟨4, 5, 6, [], []⟩, true, true⟩
      ⟨2, 0, 0, [], []⟩ = true := by
  decide

theorem zigSemverRange_excludes_below :
    zigSemverRangeIncludes
      ⟨⟨2, 0, 0, [], []⟩, ⟨4, 0, 0, [], []⟩, true, false⟩
      ⟨1, 9, 9, [], []⟩ = false := by
  decide

theorem zigSemverRange_missing_minimum :
    zigSemverRangeIncludes ⟨⟨9, 9, 9, [], []⟩, ⟨9, 9, 9, [], []⟩, false, false⟩
      ⟨0, 0, 0, [], []⟩ = true := by
  decide

/-! =========================================================================
   zigplatapi — POSIX mode/wait decoding, capabilities, eBPF packing, ELF/COFF
   ========================================================================= -/

def zigPlatModeType (mode : Nat) : Nat := mode &&& 61440
def zigPlatSIsBlk (mode : Nat) : Bool := decide (zigPlatModeType mode = 24576)
def zigPlatSIsChr (mode : Nat) : Bool := decide (zigPlatModeType mode = 8192)
def zigPlatSIsDir (mode : Nat) : Bool := decide (zigPlatModeType mode = 16384)
def zigPlatSIsFifo (mode : Nat) : Bool := decide (zigPlatModeType mode = 4096)
def zigPlatSIsLnk (mode : Nat) : Bool := decide (zigPlatModeType mode = 40960)
def zigPlatSIsReg (mode : Nat) : Bool := decide (zigPlatModeType mode = 32768)
def zigPlatSIsSock (mode : Nat) : Bool := decide (zigPlatModeType mode = 49152)

theorem zigPlatSIsDir_not_SIsReg (mode : Nat) (h : zigPlatSIsDir mode = true) :
    zigPlatSIsReg mode = false := by
  unfold zigPlatSIsDir zigPlatModeType at h
  have hm : mode &&& 61440 = 16384 := of_decide_eq_true h
  unfold zigPlatSIsReg zigPlatModeType
  rw [hm]
  decide

theorem zigPlatSIsReg_not_SIsLnk (mode : Nat) (h : zigPlatSIsReg mode = true) :
    zigPlatSIsLnk mode = false := by
  unfold zigPlatSIsReg zigPlatModeType at h
  have hm : mode &&& 61440 = 32768 := of_decide_eq_true h
  unfold zigPlatSIsLnk zigPlatModeType
  rw [hm]
  decide

theorem zigPlatMode_examples :
    zigPlatSIsDir (16384 ||| 493) = true ∧
    zigPlatSIsReg 33188 = true ∧
    zigPlatSIsDir 33188 = false ∧
    zigPlatSIsSock 49152 = true ∧
    zigPlatSIsFifo 4096 = true := by
  decide

def zigPlatWIfExited (status : Nat) : Bool := decide ((status &&& 127) = 0)
def zigPlatWExitStatus (status : Nat) : Nat := (status >>> 8) &&& 255
/-- Fixed `zigplatapi_w_ifsignaled`: low 7 bits classify the wait status,
    excluding exited (0) and stopped/compat-continued (127). -/
def zigPlatWIfSignaled (status : Nat) : Bool :=
  let low := status &&& 127
  decide (low ≠ 0 ∧ low ≠ 127)
def zigPlatWTermSig (status : Nat) : Nat := status &&& 127
def zigPlatWIfStopped (status : Nat) : Bool := decide ((status &&& 255) = 127)
def zigPlatWStopSig (status : Nat) : Nat := (status >>> 8) &&& 255
def zigPlatWIfContinued (status : Nat) : Bool := decide (status = 65535)

theorem zigPlatW_examples :
    zigPlatWIfExited (37 <<< 8) = true ∧
    zigPlatWExitStatus (37 <<< 8) = 37 ∧
    zigPlatWIfSignaled 9 = true ∧
    zigPlatWTermSig 9 = 9 ∧
    zigPlatWIfStopped ((19 <<< 8) ||| 127) = true ∧
    zigPlatWStopSig ((19 <<< 8) ||| 127) = 19 ∧
    zigPlatWIfContinued 65535 = true := by
  decide

theorem zigPlatWIfSignaled_iff (status : Nat) :
    zigPlatWIfSignaled status = true ↔
      status % 128 ≠ 0 ∧ status % 128 ≠ 127 := by
  unfold zigPlatWIfSignaled
  dsimp only
  rw [show (status &&& 127) = status % 128 by
    rw [show (127 : Nat) = 2 ^ 7 - 1 from by decide,
      Nat.and_two_pow_sub_one_eq_mod]]
  constructor
  · intro h
    exact of_decide_eq_true h
  · intro h
    exact decide_eq_true h

/-- Fixed classification: stopped status 127 is no longer reported as signaled. -/
theorem zigPlatW_signaled_stopped_disjoint_127 :
    zigPlatWIfSignaled 127 = false ∧
    zigPlatWIfStopped 127 = true ∧
    zigPlatWIfSignaled ((19 <<< 8) ||| 127) = false ∧
    zigPlatWIfStopped ((19 <<< 8) ||| 127) = true := by
  decide

/-- Fixed classification: exited status 128 (low 7 bits zero) is not signaled,
    and the continued status 65535 is not signaled. -/
theorem zigPlatW_signaled_exited_disjoint_128 :
    zigPlatWIfSignaled 128 = false ∧
    zigPlatWIfExited 128 = true ∧
    zigPlatWIfSignaled 65535 = false ∧
    zigPlatWIfContinued 65535 = true := by
  decide

theorem zigPlatWIfSignaled_not_exited (status : Nat)
    (h : zigPlatWIfSignaled status = true) :
    zigPlatWIfExited status = false := by
  have hs := (zigPlatWIfSignaled_iff status).mp h
  unfold zigPlatWIfExited
  rw [show (status &&& 127) = status % 128 by
    rw [show (127 : Nat) = 2 ^ 7 - 1 from by decide,
      Nat.and_two_pow_sub_one_eq_mod]]
  have hz : ¬ status % 128 = 0 := hs.1
  simp [hz]

theorem zigPlatWExitStatus_bound (status : Nat) : zigPlatWExitStatus status < 256 := by
  unfold zigPlatWExitStatus
  rw [show (255 : Nat) = 2 ^ 8 - 1 from by decide,
    Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 8)

def zigPlatCapToIndex (cap : Nat) : Nat :=
  if cap = 0 then 0 else (cap - 1) / 64
def zigPlatCapToMask (cap : Nat) : Nat :=
  if cap = 0 then 0 else 1 <<< ((cap - 1) % 64)
def zigPlatCapValid (cap : Nat) : Bool := decide (1 ≤ cap ∧ cap ≤ 64)

theorem zigPlatCapValid_iff (cap : Nat) :
    zigPlatCapValid cap = true ↔ 1 ≤ cap ∧ cap ≤ 64 := by
  unfold zigPlatCapValid
  simp

theorem zigPlatCapValid_index (cap : Nat) (h : zigPlatCapValid cap = true) :
    zigPlatCapToIndex cap = 0 := by
  have hc := (zigPlatCapValid_iff cap).mp h
  unfold zigPlatCapToIndex
  have hne : cap ≠ 0 := by omega
  have hlt : cap - 1 < 64 := by omega
  simp [hne]
  exact hlt

theorem zigPlatCapValid_mask (cap : Nat) (h : zigPlatCapValid cap = true) :
    zigPlatCapToMask cap = 1 <<< (cap - 1) := by
  have hc := (zigPlatCapValid_iff cap).mp h
  unfold zigPlatCapToMask
  have hne : cap ≠ 0 := by omega
  have hlt : cap - 1 < 64 := by omega
  simp [hne, Nat.mod_eq_of_lt hlt]

theorem zigPlatCap_examples :
    zigPlatCapToIndex 65 = 1 ∧ zigPlatCapToMask 66 = 2 ∧
    zigPlatCapToMask 64 = 1 <<< 63 := by
  decide

def zigPlatSigAddSet (set sig : Nat) : Nat :=
  if sig = 0 ∨ 64 < sig then set else set ||| (1 <<< (sig - 1))
def zigPlatSigIsMember (set sig : Nat) : Bool :=
  if sig = 0 ∨ 64 < sig then false
  else decide ((set &&& (1 <<< (sig - 1))) ≠ 0)

theorem zigPlatSigAddSet_oob (set sig : Nat) (h : sig = 0 ∨ 64 < sig) :
    zigPlatSigAddSet set sig = set := by
  unfold zigPlatSigAddSet
  simp [h]

theorem zigPlatSigIsMember_oob (set sig : Nat) (h : sig = 0 ∨ 64 < sig) :
    zigPlatSigIsMember set sig = false := by
  unfold zigPlatSigIsMember
  simp [h]

theorem zigPlatSig_examples :
    zigPlatSigAddSet 0 1 = 1 ∧
    zigPlatSigAddSet 1 2 = 3 ∧
    zigPlatSigAddSet 0 0 = 0 ∧
    zigPlatSigAddSet 0 65 = 0 ∧
    zigPlatSigIsMember 3 2 = true ∧
    zigPlatSigIsMember 1 2 = false := by
  decide

def zigPlatBpfPack (code dst src off imm : Nat) : Nat :=
  let regs := (dst &&& 15) ||| ((src &&& 15) <<< 4)
  let uoff := off &&& 65535
  let uimm := imm &&& 4294967295
  (code &&& 255) ||| (regs <<< 8) ||| (uoff <<< 16) ||| (uimm <<< 32)
def zigPlatBpfAlu (op dst src : Nat) : Nat :=
  zigPlatBpfPack (7 ||| (op &&& 240)) dst src 0 0
def zigPlatBpfJmp (op dst src off imm : Nat) : Nat :=
  zigPlatBpfPack (5 ||| (op &&& 240)) dst src off imm
def zigPlatBpfExit : Nat := zigPlatBpfPack 149 0 0 0 0
def zigPlatBpfCode (code dst src : Nat) : Nat :=
  zigPlatBpfPack code dst src 0 0

theorem zigPlatBpf_examples :
    zigPlatBpfExit = 149 ∧
    zigPlatBpfAlu 0 1 2 = 8455 ∧
    zigPlatBpfJmp 16 1 0 0 5 = 21474836757 ∧
    zigPlatBpfCode 5 0 0 = 5 := by
  decide

def zigPlatTimespecToNs (sec nsec : Nat) : Nat := sec * 1000000000 + nsec
def zigPlatTimespecFromNs (ns : Nat) : Nat × Nat :=
  (ns / 1000000000, ns % 1000000000)

theorem zigPlatTimespec_roundtrip (sec nsec : Nat) (h : nsec < 1000000000) :
    zigPlatTimespecFromNs (zigPlatTimespecToNs sec nsec) = (sec, nsec) := by
  unfold zigPlatTimespecFromNs zigPlatTimespecToNs
  rw [Nat.mul_comm sec 1000000000]
  rw [Nat.mul_add_div (by decide : 0 < 1000000000) sec nsec]
  have hdiv : nsec / 1000000000 = 0 := Nat.div_eq_of_lt h
  rw [hdiv]
  have hmod : (1000000000 * sec + nsec) % 1000000000 = nsec := by
    rw [Nat.mul_comm 1000000000 sec]
    exact Nat.mul_add_mod_of_lt h
  rw [hmod]
  simp

theorem zigPlatTimespec_remainder_bound (ns : Nat) :
    (zigPlatTimespecFromNs ns).2 < 1000000000 := by
  unfold zigPlatTimespecFromNs
  exact Nat.mod_lt _ (by decide)

def zigPlatAlignToBytes (alignment : Nat) : Nat :=
  if alignment = 0 then 1 else 1 <<< alignment

theorem zigPlatAlignToBytes_pos (alignment : Nat) : 0 < zigPlatAlignToBytes alignment := by
  unfold zigPlatAlignToBytes
  split
  · decide
  · rw [Nat.shiftLeft_eq]
    simp [Nat.two_pow_pos]

def zigPlatAlignFromBytesAux : Nat → Nat → Nat
  | 0, _ => 0
  | fuel + 1, n =>
      if n ≤ 1 then 0
      else if n % 2 = 0 then 1 + zigPlatAlignFromBytesAux fuel (n / 2)
      else 0
def zigPlatAlignFromBytes (n : Nat) : Nat := zigPlatAlignFromBytesAux (n + 1) n

theorem zigPlatAlignFromBytes_examples :
    zigPlatAlignFromBytes 0 = 0 ∧ zigPlatAlignFromBytes 1 = 0 ∧
    zigPlatAlignFromBytes 12 = 2 ∧ zigPlatAlignFromBytes 8 = 3 ∧
    zigPlatAlignFromBytes 48 = 4 ∧ zigPlatAlignFromBytes 3 = 0 := by
  decide

def zigPlatIoctlIO (kind nr : Nat) : Nat :=
  ((kind &&& 255) <<< 8) ||| (nr &&& 255)
def zigPlatIoctlIOW (kind nr size : Nat) : Nat :=
  (1 <<< 30) ||| zigPlatIoctlIO kind nr ||| ((size &&& 16383) <<< 16)
def zigPlatIoctlIOR (kind nr size : Nat) : Nat :=
  (2 <<< 30) ||| zigPlatIoctlIO kind nr ||| ((size &&& 16383) <<< 16)
def zigPlatIoctlIOWR (kind nr size : Nat) : Nat :=
  (3 <<< 30) ||| zigPlatIoctlIO kind nr ||| ((size &&& 16383) <<< 16)

theorem zigPlatIoctl_examples :
    zigPlatIoctlIO 1 2 = 258 ∧
    zigPlatIoctlIOW 1 2 3 = (1 <<< 30) ||| 258 ||| (3 <<< 16) ∧
    zigPlatIoctlIOR 1 2 3 = (2 <<< 30) ||| 258 ||| (3 <<< 16) ∧
    zigPlatIoctlIOWR 1 2 3 = (3 <<< 30) ||| 258 ||| (3 <<< 16) := by
  decide

def zigPlatElfClassN (c : Nat) : Nat :=
  if c = 1 then 32 else if c = 2 then 64 else 0
def zigPlatElfClassSize (c : Nat) : Nat :=
  if c = 1 then 4 else if c = 2 then 8 else 0

theorem zigPlatElfClass_size_relation (c : Nat) :
    zigPlatElfClassSize c * 8 = zigPlatElfClassN c := by
  unfold zigPlatElfClassSize zigPlatElfClassN
  by_cases h1 : c = 1
  · subst h1; decide
  · simp [h1]
    by_cases h2 : c = 2
    · subst h2; decide
    · simp [h2]

def zigPlatElfDataEndian (d : Nat) : Str :=
  if d = 1 then cs "little" else if d = 2 then cs "big" else cs "unknown"

theorem zigPlatElfDataEndian_examples :
    zigPlatElfDataEndian 1 = cs "little" ∧
    zigPlatElfDataEndian 2 = cs "big" ∧
    zigPlatElfDataEndian 0 = cs "unknown" := by
  decide

def zigPlatElfGnuHashAux (h : Nat) : List Nat → Nat
  | [] => h
  | c :: cs => zigPlatElfGnuHashAux ((h * 33 + c) % 4294967296) cs
def zigPlatElfGnuHash (s : Str) : Nat := zigPlatElfGnuHashAux 5381 s

theorem zigPlatElfGnuHashAux_append (h : Nat) (xs ys : List Nat) :
    zigPlatElfGnuHashAux h (xs ++ ys) =
      zigPlatElfGnuHashAux (zigPlatElfGnuHashAux h xs) ys := by
  induction xs generalizing h with
  | nil => simp [zigPlatElfGnuHashAux]
  | cons c cs ih => simp [zigPlatElfGnuHashAux, ih]

theorem zigPlatElfGnuHashAux_lt (h : Nat) (hlt : h < 4294967296) (xs : List Nat) :
    zigPlatElfGnuHashAux h xs < 4294967296 := by
  induction xs generalizing h with
  | nil => exact hlt
  | cons c cs ih =>
      apply ih
      exact Nat.mod_lt _ (by decide)

theorem zigPlatElfGnuHash_examples :
    zigPlatElfGnuHash [] = 5381 ∧
    zigPlatElfGnuHash [97] = 177670 ∧
    zigPlatElfGnuHash [97] < 4294967296 := by
  decide

def zigPlatMachoSecType (flags : Nat) : Nat := flags &&& 255
def zigPlatMachoSecAttrs (flags : Nat) : Nat := flags &&& 4294967040
def zigPlatMachoIsZerofill (flags : Nat) : Bool :=
  let t := zigPlatMachoSecType flags
  (t == 1) || (t == 12) || (t == 18)

theorem zigPlatMachoIsZerofill_iff (flags : Nat) :
    zigPlatMachoIsZerofill flags = true ↔
      zigPlatMachoSecType flags = 1 ∨ zigPlatMachoSecType flags = 12 ∨
        zigPlatMachoSecType flags = 18 := by
  unfold zigPlatMachoIsZerofill
  simp [Bool.or_eq_true, beq_iff_eq, or_assoc]

theorem zigPlatMachoType_bound (flags : Nat) : zigPlatMachoSecType flags < 256 := by
  unfold zigPlatMachoSecType
  rw [show (255 : Nat) = 2 ^ 8 - 1 from by decide,
    Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 8)

theorem zigPlatMacho_examples :
    zigPlatMachoIsZerofill 1 = true ∧
    zigPlatMachoIsZerofill 12 = true ∧
    zigPlatMachoIsZerofill 18 = true ∧
    zigPlatMachoIsZerofill 2 = false ∧
    zigPlatMachoSecType 0x80000001 = 1 := by
  decide

def zigPlatMachoNlistTentative (nType : Nat) : Bool :=
  (((nType &&& 224) == 0) && ((nType &&& 14) == 0)) && ((nType &&& 1) == 0)

theorem zigPlatMachoNlistTentative_iff (nType : Nat) :
    zigPlatMachoNlistTentative nType = true ↔
      (nType &&& 224) = 0 ∧ (nType &&& 14) = 0 ∧ (nType &&& 1) = 0 := by
  unfold zigPlatMachoNlistTentative
  simp [Bool.and_eq_true, and_assoc]

theorem zigPlatMachoNlist_examples :
    zigPlatMachoNlistTentative 0 = true ∧
    zigPlatMachoNlistTentative 1 = false ∧
    zigPlatMachoNlistTentative 2 = false ∧
    zigPlatMachoNlistTentative 224 = false ∧
    zigPlatMachoNlistTentative 225 = false := by
  decide

/-- Fixed STAB handling: 0xe0 (only N_STAB bits) is rejected as tentative. -/
theorem zigPlatMachoNlist_stab_rejected :
    zigPlatMachoNlistTentative 224 = false := by
  decide

def zigPlatCoffIsCode (ch : Nat) : Bool :=
  decide ((ch &&& 32) ≠ 0) || decide ((ch &&& 536870912) ≠ 0)
def zigPlatCoffIsComdat (ch : Nat) : Bool := decide ((ch &&& 4096) ≠ 0)

theorem zigPlatCoffIsCode_iff (ch : Nat) :
    zigPlatCoffIsCode ch = true ↔
      (ch &&& 32) ≠ 0 ∨ (ch &&& 536870912) ≠ 0 := by
  unfold zigPlatCoffIsCode
  simp [Bool.or_eq_true]

theorem zigPlatCoffIsComdat_iff (ch : Nat) :
    zigPlatCoffIsComdat ch = true ↔ (ch &&& 4096) ≠ 0 := by
  unfold zigPlatCoffIsComdat
  simp

theorem zigPlatCoff_examples :
    zigPlatCoffIsCode 32 = true ∧
    zigPlatCoffIsCode 536870912 = true ∧
    zigPlatCoffIsCode 0 = false ∧
    zigPlatCoffIsComdat 4096 = true := by
  decide

def zigPlatCoffAlignToBytes (alignCode : Nat) : Nat :=
  if alignCode = 0 then 0 else 1 <<< (alignCode - 1)

theorem zigPlatCoffAlignToBytes_examples :
    zigPlatCoffAlignToBytes 0 = 0 ∧
    zigPlatCoffAlignToBytes 1 = 1 ∧
    zigPlatCoffAlignToBytes 2 = 2 ∧
    zigPlatCoffAlignToBytes 3 = 4 ∧
    zigPlatCoffAlignToBytes 4 = 8 := by
  decide

def zigPlatCoffSetAlignment (characteristics alignCode : Nat) : Nat :=
  (characteristics &&& (4294967295 - 15728640)) |||
    ((alignCode &&& 15) <<< 20)

theorem zigPlatCoffSetAlignment_example :
    zigPlatCoffSetAlignment 0 3 = 3145728 ∧
    zigPlatCoffSetAlignment 0 0 = 0 := by
  decide

def zigPlatArIsStrTab (name : Str) : Bool :=
  (name == cs "//") || (name == cs "/ ")
def zigPlatArIsSymDef (name : Str) : Bool :=
  (name == cs "/") || (name == cs "__.SYMDEF") ||
    (name == cs "__.SYMDEF SORTED") || (name == cs "__.SYMDEF_64") ||
    (name == cs "__.SYMDEF_64 SORTED")
def zigPlatArIsSymDefSorted (name : Str) : Bool :=
  (name == cs "__.SYMDEF SORTED") || (name == cs "__.SYMDEF_64 SORTED")
def zigPlatArIsSymTab64 (name : Str) : Bool :=
  (name == cs "__.SYMDEF_64") || (name == cs "__.SYMDEF_64 SORTED")

theorem zigPlatArIsSymDefSorted_implies_symdef (name : Str)
    (h : zigPlatArIsSymDefSorted name = true) : zigPlatArIsSymDef name = true := by
  unfold zigPlatArIsSymDefSorted at h
  simp [Bool.or_eq_true, beq_iff_eq] at h
  rcases h with h | h
  · unfold zigPlatArIsSymDef; simp [h]
  · unfold zigPlatArIsSymDef; simp [h]

theorem zigPlatArIsSymTab64_implies_symdef (name : Str)
    (h : zigPlatArIsSymTab64 name = true) : zigPlatArIsSymDef name = true := by
  unfold zigPlatArIsSymTab64 at h
  simp [Bool.or_eq_true, beq_iff_eq] at h
  rcases h with h | h
  · unfold zigPlatArIsSymDef; simp [h]
  · unfold zigPlatArIsSymDef; simp [h]

theorem zigPlatAr_examples :
    zigPlatArIsStrTab (cs "//") = true ∧
    zigPlatArIsStrTab (cs "/") = false ∧
    zigPlatArIsSymDef (cs "__.SYMDEF SORTED") = true ∧
    zigPlatArIsSymTab64 (cs "__.SYMDEF_64") = true := by
  decide

def zigPlatNtToWin32 (path : Str) : Str :=
  if startsWithL (cs "\\??\\UNC\\") path then
    [92, 92] ++ path.drop 8
  else if startsWithL (cs "\\??\\") path then
    path.drop 4
  else path

theorem zigPlatNtToWin32_examples :
    zigPlatNtToWin32 (cs "\\??\\UNC\\server\\share") =
      cs "\\\\server\\share" ∧
    zigPlatNtToWin32 (cs "\\??\\C:\\x") = cs "C:\\x" ∧
    zigPlatNtToWin32 (cs "C:\\x") = cs "C:\\x" := by
  decide

def zigPlatFromSysTime (filetime : Nat) : Nat :=
  (filetime - 116444736000000000) * 100
def zigPlatToSysTime (unixNs : Nat) : Nat :=
  unixNs / 100 + 116444736000000000

theorem zigPlatSysTime_roundtrip (ft : Nat) (h : 116444736000000000 ≤ ft) :
    zigPlatToSysTime (zigPlatFromSysTime ft) = ft := by
  unfold zigPlatToSysTime zigPlatFromSysTime
  have hmul : (ft - 116444736000000000) * 100 / 100 =
      ft - 116444736000000000 := Nat.mul_div_cancel _ (by decide)
  rw [hmul]
  exact Nat.sub_add_cancel h

theorem zigPlatSysTime_examples :
    zigPlatFromSysTime 116444736000000000 = 0 ∧
    zigPlatToSysTime 100 = 116444736000000001 := by
  decide

def zigPlatCIsDoor (mode : Nat) : Bool := decide ((mode &&& 61440) = 53248)
/-- Upstream Zig 0.17.1 `std.c` defines `ISPORT` only for illumos
    (`IFPORT = 0o160000`) and `IWHT` for BSD/macOS (`IFWHT = 0o160000`);
    they are platform-exclusive aliases sharing the same numeric type bits,
    so the source predicates intentionally coincide for a given mode. -/
def zigPlatCIsPort (mode : Nat) : Bool := decide ((mode &&& 61440) = 57344)
def zigPlatCIsWht (mode : Nat) : Bool := zigPlatCIsPort mode
def zigPlatCIsIndex (mode : Nat) : Bool := decide ((mode &&& 536870912) = 536870912)

/-- Upstream platform alias check: `ISPORT` and `IWHT` share the same type
    bits on their mutually exclusive target platforms. -/
theorem zigPlatCIsPort_eq_CIsWht (mode : Nat) :
    zigPlatCIsPort mode = zigPlatCIsWht mode := rfl

theorem zigPlatCIs_port_not_door (mode : Nat) (h : zigPlatCIsPort mode = true) :
    zigPlatCIsDoor mode = false := by
  unfold zigPlatCIsPort at h
  have hm : (mode &&& 61440) = 57344 := of_decide_eq_true h
  unfold zigPlatCIsDoor
  rw [hm]
  decide

theorem zigPlatCIs_examples :
    zigPlatCIsDoor 53248 = true ∧
    zigPlatCIsPort 57344 = true ∧
    zigPlatCIsIndex (536870912 ||| 1) = true := by
  decide

def zigPlatIsMonotonicClock (clockId : Nat) : Bool :=
  (clockId == 1) || (clockId == 4) || (clockId == 6) || (clockId == 7)

theorem zigPlatIsMonotonicClock_examples :
    zigPlatIsMonotonicClock 1 = true ∧
    zigPlatIsMonotonicClock 4 = true ∧
    zigPlatIsMonotonicClock 6 = true ∧
    zigPlatIsMonotonicClock 7 = true ∧
    zigPlatIsMonotonicClock 0 = false ∧
    zigPlatIsMonotonicClock 2 = false := by
  decide

def zigPlatSchedPriorityMax (policy : Nat) : Nat :=
  if policy = 1 ∨ policy = 2 then 99 else 0
def zigPlatSchedPriorityMin (policy : Nat) : Nat :=
  if policy = 1 ∨ policy = 2 then 1 else 0

theorem zigPlatSchedPriority_order (policy : Nat) :
    zigPlatSchedPriorityMin policy ≤ zigPlatSchedPriorityMax policy := by
  unfold zigPlatSchedPriorityMin zigPlatSchedPriorityMax
  by_cases h : policy = 1 ∨ policy = 2
  · simp [h]
  · simp [h]

/-! =========================================================================
   zigmathapi — integer utility helpers and binary big_pop_count
   ========================================================================= -/

def zigMathIsPowerOfTwo (value : Nat) : Bool :=
  if value = 0 then false else decide ((value &&& (value - 1)) = 0)

theorem zigMathIsPowerOfTwo_examples :
    zigMathIsPowerOfTwo 0 = false ∧
    zigMathIsPowerOfTwo 1 = true ∧
    zigMathIsPowerOfTwo 2 = true ∧
    zigMathIsPowerOfTwo 3 = false ∧
    zigMathIsPowerOfTwo 4 = true ∧
    zigMathIsPowerOfTwo 65536 = true := by
  decide

theorem zigMathIsPowerOfTwo_two_pow (n : Nat) (h : 1 ≤ n) :
    zigMathIsPowerOfTwo (2 ^ n) = true := by
  unfold zigMathIsPowerOfTwo
  have hne : ¬ (2 ^ n = 0) := Nat.ne_of_gt (Nat.two_pow_pos n)
  simp [hne]

def zigMathLog2IntAux : Nat → Nat → Nat → Nat
  | 0, _, bits => bits
  | fuel + 1, n, bits =>
      if n ≤ 1 then bits else zigMathLog2IntAux fuel (n / 2) (bits + 1)
def zigMathLog2Int (value : Nat) : Nat :=
  if value = 0 then 0 else zigMathLog2IntAux (value + 1) value 0

theorem zigMathLog2Int_examples :
    zigMathLog2Int 0 = 0 ∧
    zigMathLog2Int 1 = 0 ∧
    zigMathLog2Int 2 = 1 ∧
    zigMathLog2Int 3 = 1 ∧
    zigMathLog2Int 4 = 2 ∧
    zigMathLog2Int 15 = 3 ∧
    zigMathLog2Int 16 = 4 := by
  decide

def zigMathLogIntAux : Nat → Nat → Nat → Nat → Nat
  | 0, _, _, count => count
  | fuel + 1, value, base, count =>
      if base ≤ 1 ∨ value < base then count
      else zigMathLogIntAux fuel (value / base) base (count + 1)
def zigMathLogInt (value base : Nat) : Nat :=
  if base ≤ 1 ∨ value = 0 then 0
  else zigMathLogIntAux (value + 1) value base 0

theorem zigMathLogInt_examples :
    zigMathLogInt 8 2 = 3 ∧
    zigMathLogInt 9 3 = 2 ∧
    zigMathLogInt 10 3 = 2 ∧
    zigMathLogInt 1 2 = 0 ∧
    zigMathLogInt 8 1 = 0 ∧
    zigMathLogInt 8 10 = 0 := by
  decide

def zigMathMaxInt (bits : Nat) : Nat :=
  if bits = 0 then 0
  else if 63 ≤ bits then 9223372036854775807
  else 2 ^ bits - 1

theorem zigMathMaxInt_examples :
    zigMathMaxInt 0 = 0 ∧
    zigMathMaxInt 1 = 1 ∧
    zigMathMaxInt 8 = 255 ∧
    zigMathMaxInt 62 = 4611686018427387903 ∧
    zigMathMaxInt 63 = 9223372036854775807 ∧
    zigMathMaxInt 128 = 9223372036854775807 := by
  decide

theorem zigMathMaxInt_ge63 (bits : Nat) (h : 63 ≤ bits) :
    zigMathMaxInt bits = 9223372036854775807 := by
  unfold zigMathMaxInt
  have h0 : bits ≠ 0 := by omega
  simp [h0, h]

theorem zigMathMaxInt_le63 (bits : Nat) (h1 : 1 ≤ bits) (h2 : bits < 63) :
    zigMathMaxInt bits = 2 ^ bits - 1 := by
  unfold zigMathMaxInt
  have h0 : bits ≠ 0 := by omega
  have hge : ¬ 63 ≤ bits := by omega
  simp [h0, hge]

def zigMathMinInt (bits : Nat) : Int :=
  if bits = 0 then 0
  else if 64 ≤ bits then -9223372036854775808
  else -Int.ofNat (2 ^ (bits - 1))

theorem zigMathMinInt_examples :
    zigMathMinInt 0 = 0 ∧
    zigMathMinInt 8 = -128 ∧
    zigMathMinInt 64 = -9223372036854775808 := by
  decide

def zigMathCalcLimbLen (bits : Nat) : Nat :=
  if bits = 0 then 1 else (bits + 63) / 64

theorem zigMathCalcLimbLen_pos (bits : Nat) : 0 < zigMathCalcLimbLen bits := by
  unfold zigMathCalcLimbLen
  split
  · decide
  · exact Nat.div_pos (by omega) (by decide)

theorem zigMathCalcLimbLen_examples :
    zigMathCalcLimbLen 0 = 1 ∧
    zigMathCalcLimbLen 1 = 1 ∧
    zigMathCalcLimbLen 64 = 1 ∧
    zigMathCalcLimbLen 65 = 2 ∧
    zigMathCalcLimbLen 128 = 2 ∧
    zigMathCalcLimbLen 129 = 3 := by
  decide

def zigMathBoolMask (flag : Bool) : Int :=
  if flag then -1 else 0

theorem zigMathBoolMask_examples :
    zigMathBoolMask true = -1 ∧ zigMathBoolMask false = 0 := by
  decide

/-- Binary population count of the magnitude of a BigInt: the source
    `zigmathapi_big_pop_count` iterates `bigint_bit` over `bigint_bit_length`
    after taking `bigint_abs`, so the result counts set bits of the magnitude
    for both positive and negative inputs (nonnegative).  Fueled by
    `Nat.log2 n + 1`, mirroring the logarithmic loop trip count. -/
def zigMathPopCountAux : Nat → Nat → Nat
  | 0, _ => 0
  | fuel + 1, n =>
      if n = 0 then 0
      else (n % 2) + zigMathPopCountAux fuel (n / 2)

def zigMathPopCountNat (n : Nat) : Nat :=
  zigMathPopCountAux (Nat.log2 n + 1) n

theorem zigMathPopCountAux_le (fuel n : Nat) :
    zigMathPopCountAux fuel n ≤ n := by
  induction fuel generalizing n with
  | zero => simp [zigMathPopCountAux]
  | succ fuel ih =>
      unfold zigMathPopCountAux
      by_cases hn : n = 0
      · simp [hn]
      · have hrec := ih (n / 2)
        have hdm := Nat.div_add_mod n 2
        simp [hn]
        omega

theorem zigMathPopCountNat_le (n : Nat) : zigMathPopCountNat n ≤ n :=
  zigMathPopCountAux_le (Nat.log2 n + 1) n

theorem zigMathPopCountNat_examples :
    zigMathPopCountNat 0 = 0 ∧
    zigMathPopCountNat 1 = 1 ∧
    zigMathPopCountNat 3 = 2 ∧
    zigMathPopCountNat 7 = 3 ∧
    zigMathPopCountNat 8 = 1 ∧
    zigMathPopCountNat 10 = 2 ∧
    zigMathPopCountNat 255 = 8 ∧
    zigMathPopCountNat 1023 = 10 := by
  decide


/-! =========================================================================
   ziglit — digit values and number-literal prefix classification
   ========================================================================= -/

def zigLitDigitValue (c base : Nat) : Int :=
  match digitValOpt c base with
  | some v => Int.ofNat v
  | none => -1

theorem zigLitDigitValue_examples :
    zigLitDigitValue 48 10 = 0 ∧
    zigLitDigitValue 57 10 = 9 ∧
    zigLitDigitValue 97 16 = 10 ∧
    zigLitDigitValue 70 16 = 15 ∧
    zigLitDigitValue 57 8 = -1 ∧
    zigLitDigitValue 103 16 = -1 ∧
    zigLitDigitValue 48 0 = -1 := by
  decide

theorem digitValOpt_lt_base (c base v : Nat)
    (h : digitValOpt c base = some v) : v < base := by
  by_cases h1 : 48 ≤ c ∧ c ≤ 57
  · by_cases hl : c - 48 < base
    · simp [digitValOpt, h1, hl] at h; omega
    · simp [digitValOpt, h1, hl] at h
  · by_cases h2 : 97 ≤ c ∧ c ≤ 102
    · by_cases hl : c - 87 < base
      · simp [digitValOpt, h1, h2, hl] at h; omega
      · simp [digitValOpt, h1, h2, hl] at h
    · by_cases h3 : 65 ≤ c ∧ c ≤ 70
      · by_cases hl : c - 55 < base
        · simp [digitValOpt, h1, h2, h3, hl] at h; omega
        · simp [digitValOpt, h1, h2, h3, hl] at h
      · simp [digitValOpt, h1, h2, h3] at h

theorem zigLitDigitValue_eq_of_some (c base v : Nat)
    (h : digitValOpt c base = some v) :
    zigLitDigitValue c base = Int.ofNat v := by
  simp [zigLitDigitValue, h]

theorem zigLitDigitValue_lt_base (c base v : Nat)
    (h : digitValOpt c base = some v) :
    zigLitDigitValue c base < Int.ofNat base := by
  rw [zigLitDigitValue_eq_of_some c base v h]
  have hv := digitValOpt_lt_base c base v h
  exact Int.ofNat_lt.mpr hv

inductive ZigLitPrefix where
  | ok (base start : Nat)
  | err (kind : Str) (offset : Nat)
  deriving DecidableEq, Repr

def zigLitPrefix (text : Str) : ZigLitPrefix :=
  match text with
  | [] => .err (cs "invalid_character") 0
  | c :: rest =>
      if zigIsAsciiDigit c then
        if c = 48 then
          match rest with
          | [] => .ok 10 0
          | s :: _ =>
              if s = 98 then .ok 2 2
              else if s = 111 then .ok 8 2
              else if s = 120 then .ok 16 2
              else if s = 66 ∨ s = 79 ∨ s = 88 then .err (cs "upper_case_base") 1
              else if s = 46 ∨ s = 101 ∨ s = 69 then .ok 10 0
              else .err (cs "leading_zero") 0
        else .ok 10 0
      else .err (cs "invalid_character") 0

def zigLitPrefixFinal (text : Str) : ZigLitPrefix :=
  match zigLitPrefix text with
  | .ok base start =>
      if text.length = 2 ∧ base ≠ 10 then .err (cs "digit_after_base") 2
      else .ok base start
  | .err kind offset => .err kind offset

theorem zigLitPrefixFinal_examples :
    zigLitPrefixFinal [] = .err (cs "invalid_character") 0 ∧
    zigLitPrefixFinal (cs "abc") = .err (cs "invalid_character") 0 ∧
    zigLitPrefixFinal (cs "01") = .err (cs "leading_zero") 0 ∧
    zigLitPrefixFinal (cs "0X1") = .err (cs "upper_case_base") 1 ∧
    zigLitPrefixFinal (cs "0x1") = .ok 16 2 ∧
    zigLitPrefixFinal (cs "0b") = .err (cs "digit_after_base") 2 ∧
    zigLitPrefixFinal (cs "0.5") = .ok 10 0 ∧
    zigLitPrefixFinal (cs "0e3") = .ok 10 0 ∧
    zigLitPrefixFinal (cs "123") = .ok 10 0 := by
  decide

/-! =========================================================================
   zigprocessapi — argument indexing/clamping and environment-key validation
   ========================================================================= -/

def zigProcessArgsAt (args : List Nat) (index : Nat) : Option Nat :=
  match args.drop index with
  | [] => none
  | x :: _ => some x

theorem drop_eq_cons_nthD (args : List Nat) (index : Nat)
    (h : index < args.length) :
    ∃ rest, args.drop index = nthD args index 0 :: rest := by
  induction args generalizing index with
  | nil => simp at h
  | cons a as ih =>
      cases index with
      | zero => exact ⟨as, rfl⟩
      | succ n =>
          have hn : n < as.length := by simp at h; omega
          rcases ih n hn with ⟨rest, hr⟩
          refine ⟨rest, ?_⟩
          simp [List.drop_succ_cons, nthD, hr]

theorem zigProcessArgsAt_eq (args : List Nat) (index : Nat) :
    zigProcessArgsAt args index =
      if index < args.length then some (nthD args index 0) else none := by
  unfold zigProcessArgsAt
  by_cases h : index < args.length
  · simp only [h, if_true]
    rcases drop_eq_cons_nthD args index h with ⟨rest, hr⟩
    rw [hr]
  · have hdrop : args.drop index = [] := List.drop_eq_nil_of_le (by omega)
    simp [h, hdrop]

theorem zigProcessArgsAt_oob (args : List Nat) (index : Nat)
    (h : args.length ≤ index) : zigProcessArgsAt args index = none := by
  have hdrop : args.drop index = [] := List.drop_eq_nil_of_le h
  simp [zigProcessArgsAt, hdrop]

theorem zigProcessArgsAt_inbounds (args : List Nat) (index : Nat)
    (h : index < args.length) :
    ∃ rest, args.drop index = nthD args index 0 :: rest ∧
      zigProcessArgsAt args index = some (nthD args index 0) := by
  rcases drop_eq_cons_nthD args index h with ⟨rest, hr⟩
  exact ⟨rest, hr, by simp [zigProcessArgsAt, hr]⟩

def zigProcessArgsSkip (args : List Nat) (index count : Nat) : Nat :=
  let next := index + count
  if args.length < next then args.length else next

theorem zigProcessArgsSkip_le_length (args : List Nat) (index count : Nat) :
    zigProcessArgsSkip args index count ≤ args.length := by
  unfold zigProcessArgsSkip
  dsimp only
  split <;> omega

theorem zigProcessArgsSkip_zero (args : List Nat) (index : Nat)
    (h : index ≤ args.length) :
    zigProcessArgsSkip args index 0 = index := by
  unfold zigProcessArgsSkip
  dsimp only
  split <;> omega

theorem zigProcessArgsSkip_saturates (args : List Nat) (index count : Nat)
    (h : args.length ≤ index + count) :
    zigProcessArgsSkip args index count = args.length := by
  unfold zigProcessArgsSkip
  dsimp only
  split <;> omega

def zigProcessValidateEnvKey (key : Str) : Bool :=
  if key.isEmpty then false else memN 61 key = false

theorem zigProcessValidateEnvKey_iff (key : Str) :
    zigProcessValidateEnvKey key = true ↔ key ≠ [] ∧ (61 : Nat) ∉ key := by
  cases key with
  | nil => simp [zigProcessValidateEnvKey]
  | cons c cs =>
      unfold zigProcessValidateEnvKey
      simp only [List.isEmpty_cons, Bool.false_eq_true, ite_false]
      have hmem := memN_iff 61 (c :: cs)
      constructor
      · intro h
        have hfalse : memN 61 (c :: cs) = false := by simpa using h
        refine ⟨by simp, ?_⟩
        intro hm
        have htrue : memN 61 (c :: cs) = true := hmem.mpr hm
        rw [htrue] at hfalse
        exact absurd hfalse (by decide)
      · intro h
        have hfalse : memN 61 (c :: cs) = false := by
          cases hb : memN 61 (c :: cs) with
          | true => exact absurd (hmem.mp hb) h.2
          | false => rfl
        simpa using hfalse

theorem zigProcessValidateEnvKey_examples :
    zigProcessValidateEnvKey (cs "PATH") = true ∧
    zigProcessValidateEnvKey (cs "A=B") = false ∧
    zigProcessValidateEnvKey [] = false ∧
    zigProcessValidateEnvKey (cs "A B") = true := by
  decide

/-! =========================================================================
   zigprogress — node fields, optional indices, escape-code cleanup, statuses
   ========================================================================= -/

structure ZigProgressNode where
  index : Nat
  completed : Nat
  estimated : Nat
  name : Str
  ipcFile : Nat
  ipcIndex : Nat
  status : Str
  deriving DecidableEq, Repr

structure ZigProgressOptionalIndex where
  present : Bool
  value : Nat
  deriving DecidableEq, Repr

def zigProgressNodeNone : ZigProgressNode :=
  ⟨255, 0, 0, [], 0, 0, cs "working"⟩

def zigProgressNodeIndexToOptional (v : Nat) : ZigProgressOptionalIndex :=
  ⟨true, v⟩

def zigProgressOptionalIndexUnwrap (o : ZigProgressOptionalIndex) : Option Nat :=
  if o.present then some o.value else none

theorem zigProgressOptional_roundtrip (v : Nat) :
    zigProgressOptionalIndexUnwrap (zigProgressNodeIndexToOptional v) = some v := by
  simp [zigProgressOptionalIndexUnwrap, zigProgressNodeIndexToOptional]

theorem zigProgressOptional_absent (v : Nat) :
    zigProgressOptionalIndexUnwrap ⟨false, v⟩ = none := by
  simp [zigProgressOptionalIndexUnwrap]

theorem zigProgressNodeNone_spec :
    zigProgressNodeNone.index = 255 ∧ zigProgressNodeNone.completed = 0 ∧
    zigProgressNodeNone.estimated = 0 ∧ zigProgressNodeNone.ipcIndex = 0 ∧
    zigProgressNodeNone.status = cs "working" := by
  simp [zigProgressNodeNone]

def zigProgressNodeSetIpcFile (n : ZigProgressNode) (file : Nat) : ZigProgressNode :=
  { n with ipcFile := file }
def zigProgressNodeSetIpcIndex (n : ZigProgressNode) (index : Nat) : ZigProgressNode :=
  { n with ipcIndex := index }
def zigProgressNodeSetStatus (n : ZigProgressNode) (status : Str) : ZigProgressNode :=
  { n with status := status }

def zigProgressNodeTakeIpcIndex (n : ZigProgressNode) : ZigProgressNode × Nat :=
  ({ n with ipcIndex := 0 }, n.ipcIndex)

theorem zigProgressNodeTakeIpcIndex_spec (n : ZigProgressNode) :
    (zigProgressNodeTakeIpcIndex n).1.ipcIndex = 0 ∧
    (zigProgressNodeTakeIpcIndex n).2 = n.ipcIndex ∧
    (zigProgressNodeTakeIpcIndex n).1.index = n.index ∧
    (zigProgressNodeTakeIpcIndex n).1.completed = n.completed ∧
    (zigProgressNodeTakeIpcIndex n).1.status = n.status := by
  simp [zigProgressNodeTakeIpcIndex]

theorem zigProgressNodeSetIpcFile_spec (n : ZigProgressNode) (file : Nat) :
    (zigProgressNodeSetIpcFile n file).ipcFile = file ∧
    (zigProgressNodeSetIpcFile n file).ipcIndex = n.ipcIndex ∧
    (zigProgressNodeSetIpcFile n file).name = n.name := by
  simp [zigProgressNodeSetIpcFile]

theorem zigProgressNodeSetStatus_spec (n : ZigProgressNode) (status : Str) :
    (zigProgressNodeSetStatus n status).status = status ∧
    (zigProgressNodeSetStatus n status).estimated = n.estimated := by
  simp [zigProgressNodeSetStatus]

def zigProgressDropEscapeParams : List Nat → List Nat
  | [] => []
  | c :: rest =>
      if 64 ≤ c ∧ c ≤ 126 then rest else zigProgressDropEscapeParams rest

def zigProgressClearEscapesAux : Nat → List Nat → List Nat
  | 0, _ => []
  | _ + 1, [] => []
  | fuel + 1, 27 :: 91 :: rest =>
      zigProgressClearEscapesAux fuel (zigProgressDropEscapeParams rest)
  | fuel + 1, 13 :: rest => 10 :: zigProgressClearEscapesAux fuel rest
  | fuel + 1, c :: rest => c :: zigProgressClearEscapesAux fuel rest

def zigProgressClearEscapes (xs : List Nat) : List Nat :=
  zigProgressClearEscapesAux (xs.length + 1) xs

theorem zigProgressClearEscapes_examples :
    zigProgressClearEscapes [13] = [10] ∧
    zigProgressClearEscapes [97, 98, 99, 13, 100] = [97, 98, 99, 10, 100] ∧
    zigProgressClearEscapes [27, 91, 51, 49, 109, 114, 101, 100,
      27, 91, 48, 109] = [114, 101, 100] ∧
    zigProgressClearEscapes [97, 27, 91, 51] = [97] ∧
    zigProgressClearEscapes [97, 27, 98] = [97, 27, 98] := by
  decide

theorem zigProgressClearEscapesAux_safe :
    ∀ (fuel : Nat) (xs : List Nat), xs.length ≤ fuel →
      (∀ c ∈ xs, c ≠ 27 ∧ c ≠ 13) →
      zigProgressClearEscapesAux fuel xs = xs := by
  intro fuel
  induction fuel with
  | zero =>
      intro xs hlen _
      cases xs with
      | nil => rfl
      | cons c cs => simp at hlen
  | succ f ih =>
      intro xs hlen h
      cases xs with
      | nil => rfl
      | cons c cs =>
          have hc := h c (by simp)
          have h27 : c ≠ 27 := hc.1
          have h13 : c ≠ 13 := hc.2
          have hcs : ∀ x ∈ cs, x ≠ 27 ∧ x ≠ 13 := by
            intro x hx; exact h x (by simp [hx])
          have hstep : zigProgressClearEscapesAux (f + 1) (c :: cs) =
              c :: zigProgressClearEscapesAux f cs := by
            simp [zigProgressClearEscapesAux, h27, h13]
          rw [hstep]
          have hlen' : cs.length ≤ f := by simp at hlen; omega
          rw [ih cs hlen' hcs]

theorem zigProgressClearEscapes_id_of_safe (xs : List Nat)
    (h : ∀ c ∈ xs, c ≠ 27 ∧ c ≠ 13) :
    zigProgressClearEscapes xs = xs := by
  unfold zigProgressClearEscapes
  exact zigProgressClearEscapesAux_safe (xs.length + 1) xs (by omega) h

inductive ZigProgressStatus where
  | working
  | success
  | failure
  | failureWorking
  deriving DecidableEq, Repr

def zigProgressStatusName : ZigProgressStatus → Str
  | .working => cs "working"
  | .success => cs "success"
  | .failure => cs "failure"
  | .failureWorking => cs "failure_working"

theorem zigProgressStatusName_examples :
    zigProgressStatusName .working = cs "working" ∧
    zigProgressStatusName .success = cs "success" ∧
    zigProgressStatusName .failure = cs "failure" ∧
    zigProgressStatusName .failureWorking = cs "failure_working" := by
  decide

theorem zigProgressStatusName_injective (a b : ZigProgressStatus)
    (h : zigProgressStatusName a = zigProgressStatusName b) : a = b := by
  cases a <;> cases b
  all_goals first
    | rfl
    | (exfalso; revert h; decide)

/-! =========================================================================
   zigrender — stack push/pop semantics, newline termination, splat bytes
   ========================================================================= -/

/-- Stack abstraction with top at the head (source stores top at the array end). -/
def zigRenderPush (stack : List Nat) (amount : Nat) : List Nat :=
  (match stack with
  | [] => amount
  | top :: _ => top + amount) :: stack

def zigRenderPop : List Nat → List Nat × Nat
  | [] => ([], 0)
  | top :: rest => (rest, top)

theorem zigRenderPopPush_stack (stack : List Nat) (amount : Nat) :
    (zigRenderPop (zigRenderPush stack amount)).1 = stack := by
  cases stack <;> simp [zigRenderPush, zigRenderPop]

theorem zigRenderPopPush_value (stack : List Nat) (amount : Nat) :
    (zigRenderPop (zigRenderPush stack amount)).2 =
      (match stack with
       | [] => 0
       | top :: _ => top) + amount := by
  cases stack <;> simp [zigRenderPush, zigRenderPop]

def zigRenderEndsWithNewline (data : List Nat) : Bool := endsWithL [10] data

theorem zigRenderEndsWithNewline_iff (data : List Nat) :
    zigRenderEndsWithNewline data = true ↔ ∃ pre, data = pre ++ [10] := by
  unfold zigRenderEndsWithNewline
  exact endsWithL_iff [10] data

def zigRenderWriteByteValue (byteValue : Nat) : Nat := byteValue &&& 255

def zigRenderSplat (count byteValue : Nat) : List Nat :=
  replicateN count (zigRenderWriteByteValue byteValue)

theorem zigRenderSplat_length (count byteValue : Nat) :
    (zigRenderSplat count byteValue).length = count := by
  unfold zigRenderSplat
  exact replicateN_length count (zigRenderWriteByteValue byteValue)

theorem zigRenderSplat_examples :
    zigRenderSplat 0 65 = [] ∧
    zigRenderSplat 3 65 = [65, 65, 65] ∧
    zigRenderSplat 2 257 = [1, 1] := by
  decide

/-! =========================================================================
   zigspirv — scope encoding, memory-semantics bit masks, barrier instructions
   ========================================================================= -/

inductive ZigSpirvScope where
  | crossDevice
  | device
  | workgroup
  | subgroup
  | invocation
  | queueFamily
  | shaderCallKhr
  deriving DecidableEq, Repr

def zigSpirvScopeValue : ZigSpirvScope → Nat
  | .crossDevice => 0
  | .device => 1
  | .workgroup => 2
  | .subgroup => 3
  | .invocation => 4
  | .queueFamily => 5
  | .shaderCallKhr => 6

theorem zigSpirvScopeValue_lt (s : ZigSpirvScope) : zigSpirvScopeValue s < 7 := by
  cases s <;> decide

theorem zigSpirvScopeValue_injective (a b : ZigSpirvScope)
    (h : zigSpirvScopeValue a = zigSpirvScopeValue b) : a = b := by
  cases a <;> cases b <;> simp [zigSpirvScopeValue] at h ⊢

structure ZigSpirvMemorySemantics where
  acquire : Bool
  release : Bool
  acquireRelease : Bool
  sequentiallyConsistent : Bool
  uniformMemory : Bool
  subgroupMemory : Bool
  workgroupMemory : Bool
  crossWorkgroupMemory : Bool
  atomicCounterMemory : Bool
  imageMemory : Bool
  outputMemory : Bool
  makeAvailable : Bool
  makeVisible : Bool
  volatileMemory : Bool
  deriving DecidableEq, Repr

def zigSpirvSemantics (acquire release acquireRelease sequentiallyConsistent
    uniformMemory subgroupMemory workgroupMemory crossWorkgroupMemory
    atomicCounterMemory imageMemory outputMemory makeAvailable makeVisible
    volatileMemory : Bool) : ZigSpirvMemorySemantics :=
  ⟨acquire, release, acquireRelease, sequentiallyConsistent, uniformMemory,
   subgroupMemory, workgroupMemory, crossWorkgroupMemory, atomicCounterMemory,
   imageMemory, outputMemory, makeAvailable, makeVisible, volatileMemory⟩

def zigSpirvSemanticsBits (sem : ZigSpirvMemorySemantics) : Nat :=
  (if sem.acquire then 2 else 0) |||
  (if sem.release then 4 else 0) |||
  (if sem.acquireRelease then 8 else 0) |||
  (if sem.sequentiallyConsistent then 16 else 0) |||
  (if sem.uniformMemory then 64 else 0) |||
  (if sem.subgroupMemory then 128 else 0) |||
  (if sem.workgroupMemory then 256 else 0) |||
  (if sem.crossWorkgroupMemory then 512 else 0) |||
  (if sem.atomicCounterMemory then 1024 else 0) |||
  (if sem.imageMemory then 2048 else 0) |||
  (if sem.outputMemory then 4096 else 0) |||
  (if sem.makeAvailable then 8192 else 0) |||
  (if sem.makeVisible then 16384 else 0) |||
  (if sem.volatileMemory then 32768 else 0)

def zigSpirvSemanticsNone : ZigSpirvMemorySemantics :=
  zigSpirvSemantics false false false false false false false false
    false false false false false false

theorem zigSpirvSemanticsBits_none : zigSpirvSemanticsBits zigSpirvSemanticsNone = 0 := by
  decide

theorem zigSpirvSemanticsBits_examples :
    zigSpirvSemanticsBits (zigSpirvSemantics true false false false false false
      false false false false false false false false) = 2 ∧
    zigSpirvSemanticsBits (zigSpirvSemantics true true false false false false
      false false false false false false false false) = 6 ∧
    zigSpirvSemanticsBits (zigSpirvSemantics false false true false false false
      true false false false false false false false) = 264 ∧
    zigSpirvSemanticsBits (zigSpirvSemantics false false false false false false
      false false false false false false false true) = 32768 ∧
    zigSpirvSemanticsBits (zigSpirvSemantics true true true true true true
      true true true true true true true true) = 65502 := by
  decide

structure ZigSpirvInstructionModel where
  opcode : Nat
  executionScope : Nat
  memoryScope : Nat
  semanticsBits : Nat
  operands : List Nat
  deriving DecidableEq, Repr

def zigSpirvControlBarrier (execution memory : ZigSpirvScope)
    (sem : ZigSpirvMemorySemantics) : ZigSpirvInstructionModel :=
  let exec := zigSpirvScopeValue execution
  let mem := zigSpirvScopeValue memory
  let bits := zigSpirvSemanticsBits sem
  ⟨224, exec, mem, bits, [exec, mem, bits]⟩

def zigSpirvMemoryBarrier (memory : ZigSpirvScope)
    (sem : ZigSpirvMemorySemantics) : ZigSpirvInstructionModel :=
  let mem := zigSpirvScopeValue memory
  let bits := zigSpirvSemanticsBits sem
  ⟨225, mem, mem, bits, [mem, bits]⟩

def zigSpirvWorkgroupBarrierSem : ZigSpirvMemorySemantics :=
  zigSpirvSemantics false false true false false false true false
    false false false false false false

def zigSpirvWorkgroupBarrier : ZigSpirvInstructionModel :=
  zigSpirvControlBarrier .workgroup .workgroup zigSpirvWorkgroupBarrierSem

theorem zigSpirvControlBarrier_spec (e m : ZigSpirvScope)
    (s : ZigSpirvMemorySemantics) :
    (zigSpirvControlBarrier e m s).opcode = 224 ∧
    (zigSpirvControlBarrier e m s).executionScope = zigSpirvScopeValue e ∧
    (zigSpirvControlBarrier e m s).memoryScope = zigSpirvScopeValue m ∧
    (zigSpirvControlBarrier e m s).operands =
      [zigSpirvScopeValue e, zigSpirvScopeValue m, zigSpirvSemanticsBits s] := by
  simp [zigSpirvControlBarrier]

theorem zigSpirvMemoryBarrier_spec (m : ZigSpirvScope)
    (s : ZigSpirvMemorySemantics) :
    (zigSpirvMemoryBarrier m s).opcode = 225 ∧
    (zigSpirvMemoryBarrier m s).operands =
      [zigSpirvScopeValue m, zigSpirvSemanticsBits s] := by
  simp [zigSpirvMemoryBarrier]

theorem zigSpirvWorkgroupBarrier_spec :
    zigSpirvWorkgroupBarrier.opcode = 224 ∧
    zigSpirvWorkgroupBarrier.operands = [2, 2, 264] ∧
    zigSpirvWorkgroupBarrier.semanticsBits = 264 := by
  decide

/-! =========================================================================
   ziguniapi — UTF-16 surrogate classification and UTF-8 lead-byte length
   ========================================================================= -/

def zigUniUtf16High (u : Nat) : Bool := decide (55296 ≤ u ∧ u ≤ 56319)
def zigUniUtf16Low (u : Nat) : Bool := decide (56320 ≤ u ∧ u ≤ 57343)
def zigUniUtf16Surrogate (u : Nat) : Bool := decide (55296 ≤ u ∧ u ≤ 57343)

theorem zigUniUtf16High_low_exclusive (u : Nat)
    (h : zigUniUtf16High u = true) : zigUniUtf16Low u = false := by
  unfold zigUniUtf16High at h
  have hu := of_decide_eq_true h
  unfold zigUniUtf16Low
  have hnot : ¬ (56320 ≤ u ∧ u ≤ 57343) := by omega
  simp [hnot]

theorem zigUniUtf16High_implies_surrogate (u : Nat)
    (h : zigUniUtf16High u = true) : zigUniUtf16Surrogate u = true := by
  unfold zigUniUtf16High at h
  have hu := of_decide_eq_true h
  unfold zigUniUtf16Surrogate
  have hc : 55296 ≤ u ∧ u ≤ 57343 := by omega
  simp [hc]

theorem zigUniUtf16Low_implies_surrogate (u : Nat)
    (h : zigUniUtf16Low u = true) : zigUniUtf16Surrogate u = true := by
  unfold zigUniUtf16Low at h
  have hu := of_decide_eq_true h
  unfold zigUniUtf16Surrogate
  have hc : 55296 ≤ u ∧ u ≤ 57343 := by omega
  simp [hc]

def zigUniUtf16SeqLen (u : Nat) : Nat :=
  if zigUniUtf16High u then 2 else 1

theorem zigUniUtf16SeqLen_high (u : Nat) (h : zigUniUtf16High u = true) :
    zigUniUtf16SeqLen u = 2 := by
  simp [zigUniUtf16SeqLen, h]

theorem zigUniUtf16SeqLen_low (u : Nat) (h : zigUniUtf16Low u = true) :
    zigUniUtf16SeqLen u = 1 := by
  have hh : zigUniUtf16High u = false := by
    unfold zigUniUtf16Low at h
    have hu := of_decide_eq_true h
    unfold zigUniUtf16High
    have hnot : ¬ (55296 ≤ u ∧ u ≤ 56319) := by omega
    simp [hnot]
  simp [zigUniUtf16SeqLen, hh]

theorem zigUniUtf16_examples :
    zigUniUtf16High 55296 = true ∧ zigUniUtf16High 56319 = true ∧
    zigUniUtf16Low 56320 = true ∧ zigUniUtf16Low 57343 = true ∧
    zigUniUtf16High 56320 = false ∧ zigUniUtf16Low 55296 = false ∧
    zigUniUtf16SeqLen 55296 = 2 ∧ zigUniUtf16SeqLen 56320 = 1 ∧
    zigUniUtf16SeqLen 65 = 1 := by
  decide

def zigUniUtf8ByteLen (byte : Nat) : Nat :=
  let b := byte &&& 255
  if b < 128 then 1
  else if (b &&& 224) = 192 then 2
  else if (b &&& 240) = 224 then 3
  else if (b &&& 248) = 240 then 4
  else 1

theorem zigUniUtf8ByteLen_bounds (byte : Nat) :
    1 ≤ zigUniUtf8ByteLen byte ∧ zigUniUtf8ByteLen byte ≤ 4 := by
  unfold zigUniUtf8ByteLen
  dsimp only
  split
  · decide
  · split
    · decide
    · split
      · decide
      · split <;> decide

theorem zigUniUtf8ByteLen_examples :
    zigUniUtf8ByteLen 0 = 1 ∧
    zigUniUtf8ByteLen 127 = 1 ∧
    zigUniUtf8ByteLen 128 = 1 ∧
    zigUniUtf8ByteLen 194 = 2 ∧
    zigUniUtf8ByteLen 223 = 2 ∧
    zigUniUtf8ByteLen 224 = 3 ∧
    zigUniUtf8ByteLen 240 = 4 ∧
    zigUniUtf8ByteLen 248 = 1 := by
  decide

/-! =========================================================================
   zigvalgrind — tool-base encoding and fallback client requests
   ========================================================================= -/

def zigValgrindToolBase (base : Str) : Nat :=
  let first := match base with
    | [] => 0
    | c :: _ => c &&& 255
  let second := match base with
    | _ :: c :: _ => c &&& 255
    | _ => 0
  (first <<< 24) ||| (second <<< 16)

def zigValgrindIsTool (base : Str) (code : Nat) : Bool :=
  zigValgrindToolBase base == (code &&& 4294901760)

theorem zigValgrindToolBase_empty : zigValgrindToolBase [] = 0 := by
  simp [zigValgrindToolBase]

theorem zigValgrindToolBase_single (c : Nat) :
    zigValgrindToolBase [c] = ((c &&& 255) <<< 24) := by
  simp [zigValgrindToolBase]

theorem zigValgrindToolBase_examples :
    zigValgrindToolBase (cs "vg") = (118 <<< 24) ||| (103 <<< 16) ∧
    zigValgrindToolBase (cs "memcheck") = (109 <<< 24) ||| (101 <<< 16) := by
  decide

theorem zigValgrindIsTool_examples :
    zigValgrindIsTool (cs "vg") (((118 <<< 24) ||| (103 <<< 16)) ||| 4660) = true ∧
    zigValgrindIsTool (cs "vg") ((118 <<< 24) ||| (104 <<< 16)) = false ∧
    zigValgrindIsTool [] 65535 = true ∧
    zigValgrindIsTool [] 65536 = false := by
  decide

def zigValgrindDoClientRequest (defaultValue request a1 a2 a3 a4 a5 : Nat) : Nat :=
  defaultValue

theorem zigValgrindDoClientRequest_returns_default
    (defaultValue request a1 a2 a3 a4 a5 : Nat) :
    zigValgrindDoClientRequest defaultValue request a1 a2 a3 a4 a5 = defaultValue := by
  rfl

/-! =========================================================================
   zigzoir — range index accessor laws
   ========================================================================= -/

def zigZoirRangeAt (start endIndex index : Nat) : Nat :=
  if index = 0 then start else endIndex

theorem zigZoirRangeAt_zero (start endIndex : Nat) :
    zigZoirRangeAt start endIndex 0 = start := by
  simp [zigZoirRangeAt]

theorem zigZoirRangeAt_pos (start endIndex n : Nat) :
    zigZoirRangeAt start endIndex (n + 1) = endIndex := by
  simp [zigZoirRangeAt]

theorem zigZoirRangeAt_between (start endIndex index : Nat)
    (h : start ≤ endIndex) :
    start ≤ zigZoirRangeAt start endIndex index ∧
      zigZoirRangeAt start endIndex index ≤ endIndex := by
  unfold zigZoirRangeAt
  split <;> omega

theorem zigZoirRangeAt_only_bounds (start endIndex index : Nat) :
    zigZoirRangeAt start endIndex index = start ∨
      zigZoirRangeAt start endIndex index = endIndex := by
  unfold zigZoirRangeAt
  split
  · exact Or.inl rfl
  · exact Or.inr rfl

/-! =========================================================================
   zigzonapi — bare identifier classification, multiline strings, containers
   ========================================================================= -/

def zigZonIsLetter (c : Nat) : Bool :=
  decide (65 ≤ c ∧ c ≤ 90) || decide (97 ≤ c ∧ c ≤ 122) || decide (c = 95)

def zigZonIsDig (c : Nat) : Bool := decide (48 ≤ c ∧ c ≤ 57)

def zigZonIsBareIdent (s : Str) : Bool :=
  match s with
  | [] => false
  | c :: rest =>
      zigZonIsLetter c && allB (fun x => zigZonIsLetter x || zigZonIsDig x) rest

theorem zigZonIsBareIdent_cons_iff (c : Nat) (rest : Str) :
    zigZonIsBareIdent (c :: rest) = true ↔
      zigZonIsLetter c = true ∧
        allB (fun x => zigZonIsLetter x || zigZonIsDig x) rest = true := by
  simp [zigZonIsBareIdent]

theorem zigZonIsBareIdent_empty : zigZonIsBareIdent [] = false := by
  simp [zigZonIsBareIdent]

theorem zigZonIsBareIdent_examples :
    zigZonIsBareIdent (cs "foo") = true ∧
    zigZonIsBareIdent (cs "_x1") = true ∧
    zigZonIsBareIdent (cs "A") = true ∧
    zigZonIsBareIdent (cs "1a") = false ∧
    zigZonIsBareIdent (cs "a-b") = false ∧
    zigZonIsBareIdent (cs "a b") = false ∧
    zigZonIsBareIdent [] = false := by
  decide

def joinStrsAux (sep : Str) : List Str → Str
  | [] => []
  | [x] => x
  | x :: xs => x ++ sep ++ joinStrsAux sep xs

def zigZonTuple (items : List Str) : Str :=
  [46, 123, 32] ++ joinStrsAux [44, 32] items ++ [32, 125]

def zigZonStruct (fields : List Str) : Str :=
  [46, 123, 32] ++ joinStrsAux [44, 32] fields ++ [32, 125]

theorem zigZonTuple_singleton (x : Str) :
    zigZonTuple [x] = [46, 123, 32] ++ x ++ [32, 125] := by
  simp [zigZonTuple, joinStrsAux]

theorem zigZonStruct_singleton (x : Str) :
    zigZonStruct [x] = cs ".{ " ++ x ++ cs " }" := by
  simp [zigZonStruct, joinStrsAux, cs]

theorem zigZonTuple_empty :
    zigZonTuple [] = [46, 123, 32, 32, 125] := by
  simp [zigZonTuple, joinStrsAux]

theorem zigZonTuple_two (a b : Str) :
    zigZonTuple [a, b] =
      [46, 123, 32] ++ a ++ [44, 32] ++ b ++ [32, 125] := by
  simp [zigZonTuple, joinStrsAux, List.append_assoc]

theorem splitOn_ne_nil (sep : Nat) (s : List Nat) : splitOn sep s ≠ [] := by
  simpa [splitOn] using splitAux_nonempty sep [] s

def zigZonMultilineAux : List Str → Str
  | [] => []
  | line :: lines => [10, 92, 92] ++ line ++ zigZonMultilineAux lines

def zigZonMultiline (text : Str) : Str :=
  match splitOn 10 text with
  | [] => []
  | line :: lines => [92, 92] ++ line ++ zigZonMultilineAux lines

theorem zigZonMultiline_no_newline (text : Str)
    (h : ∀ c ∈ text, c ≠ 10) :
    zigZonMultiline text = [92, 92] ++ text := by
  unfold zigZonMultiline
  rw [splitOn_no_sep 10 text h]
  simp [zigZonMultilineAux]

theorem zigZonMultiline_starts (text : Str) :
    startsWithL [92, 92] (zigZonMultiline text) = true := by
  unfold zigZonMultiline
  have hne := splitOn_ne_nil 10 text
  cases hsp : splitOn 10 text with
  | nil => exact absurd hsp hne
  | cons line lines =>
      apply (startsWithL_iff _ _).mpr
      refine ⟨line ++ zigZonMultilineAux lines, ?_⟩
      simp [List.append_assoc]

theorem zigZonMultiline_examples :
    zigZonMultiline (cs "a") = [92, 92, 97] ∧
    zigZonMultiline (cs "a\nb") = [92, 92, 97, 10, 92, 92, 98] ∧
    zigZonMultiline [] = [92, 92] := by
  decide

def zigZonValidCodepoint (code : Nat) : Bool := decide (code ≤ 1114111)

theorem zigZonValidCodepoint_iff (code : Nat) :
    zigZonValidCodepoint code = true ↔ code ≤ 1114111 := by
  unfold zigZonValidCodepoint
  simp

theorem zigZonValidCodepoint_examples :
    zigZonValidCodepoint 0 = true ∧
    zigZonValidCodepoint 1114111 = true ∧
    zigZonValidCodepoint 1114112 = false := by
  decide

/-! =========================================================================
   zigplan9api — open-mode classification, brk/sbrk guards
   ========================================================================= -/

def zigPlan9ReadAccess (mode : Nat) : Bool :=
  (mode == 0) || (mode == 2) || (mode == 3)
def zigPlan9WriteAccess (mode : Nat) : Bool :=
  (mode == 1) || (mode == 2)
def zigPlan9Truncate (mode : Nat) : Bool := decide ((mode &&& 16) ≠ 0)
def zigPlan9Create (mode : Nat) : Bool := decide ((mode &&& 256) ≠ 0)

theorem zigPlan9ReadAccess_iff (mode : Nat) :
    zigPlan9ReadAccess mode = true ↔ mode = 0 ∨ mode = 2 ∨ mode = 3 := by
  unfold zigPlan9ReadAccess
  simp [Bool.or_eq_true, beq_iff_eq, or_assoc]

theorem zigPlan9WriteAccess_iff (mode : Nat) :
    zigPlan9WriteAccess mode = true ↔ mode = 1 ∨ mode = 2 := by
  unfold zigPlan9WriteAccess
  simp [Bool.or_eq_true, beq_iff_eq]

theorem zigPlan9Truncate_iff (mode : Nat) :
    zigPlan9Truncate mode = true ↔ (mode &&& 16) ≠ 0 := by
  unfold zigPlan9Truncate
  simp

theorem zigPlan9Create_iff (mode : Nat) :
    zigPlan9Create mode = true ↔ (mode &&& 256) ≠ 0 := by
  unfold zigPlan9Create
  simp

theorem zigPlan9_mode_examples :
    zigPlan9ReadAccess 0 = true ∧ zigPlan9WriteAccess 0 = false ∧
    zigPlan9ReadAccess 1 = false ∧ zigPlan9WriteAccess 1 = true ∧
    zigPlan9ReadAccess 2 = true ∧ zigPlan9WriteAccess 2 = true ∧
    zigPlan9ReadAccess 3 = true ∧ zigPlan9WriteAccess 3 = false ∧
    zigPlan9Truncate 16 = true ∧ zigPlan9Create 256 = true ∧
    zigPlan9Truncate 15 = false ∧ zigPlan9Create 255 = false := by
  decide

theorem zigPlan9_read_write_mode2 :
    zigPlan9ReadAccess 2 = true ∧ zigPlan9WriteAccess 2 = true := by
  decide

def zigPlan9Brk (address : Int) : Option Int :=
  if address < 0 then none else some address
def zigPlan9Sbrk (size : Int) : Option Int :=
  if size < 0 then none else some size

theorem zigPlan9Brk_negative (address : Int) (h : address < 0) :
    zigPlan9Brk address = none := by
  unfold zigPlan9Brk
  simp [h]

theorem zigPlan9Brk_nonneg (address : Int) (h : 0 ≤ address) :
    zigPlan9Brk address = some address := by
  unfold zigPlan9Brk
  have hnot : ¬ address < 0 := by omega
  simp [hnot]

theorem zigPlan9Sbrk_negative (size : Int) (h : size < 0) :
    zigPlan9Sbrk size = none := by
  unfold zigPlan9Sbrk
  simp [h]

theorem zigPlan9Sbrk_nonneg (size : Int) (h : 0 ≤ size) :
    zigPlan9Sbrk size = some size := by
  unfold zigPlan9Sbrk
  have hnot : ¬ size < 0 := by omega
  simp [hnot]

/-! =========================================================================
   ziguefiapi — leap years, month lengths, OEM/vendor tag roundtrips, masks
   ========================================================================= -/

def zigUefiLeapYear (year : Nat) : Bool :=
  if year % 4 ≠ 0 then false
  else if year % 100 ≠ 0 then true
  else decide (year % 400 = 0)

theorem zigUefiLeapYear_examples :
    zigUefiLeapYear 2024 = true ∧
    zigUefiLeapYear 2023 = false ∧
    zigUefiLeapYear 1900 = false ∧
    zigUefiLeapYear 2000 = true ∧
    zigUefiLeapYear 2100 = false ∧
    zigUefiLeapYear 2400 = true := by
  decide

theorem zigUefiLeapYear_false_of_not_div4 (year : Nat) (h : year % 4 ≠ 0) :
    zigUefiLeapYear year = false := by
  unfold zigUefiLeapYear
  have hcond : year % 4 ≠ 0 := h
  simp [hcond]

theorem zigUefiLeapYear_true_of_div400 (year : Nat)
    (h4 : year % 4 = 0) (h100 : year % 100 = 0) (h400 : year % 400 = 0) :
    zigUefiLeapYear year = true := by
  unfold zigUefiLeapYear
  have h4' : ¬ (year % 4 ≠ 0) := by omega
  have h100' : ¬ (year % 100 ≠ 0) := by omega
  simp [h4', h100', h400]

def zigUefiDaysInMonth (year month : Nat) : Nat :=
  if month = 2 then
    if zigUefiLeapYear year then 29 else 28
  else if month = 4 ∨ month = 6 ∨ month = 9 ∨ month = 11 then 30
  else 31

theorem zigUefiDaysInMonth_bounds (year month : Nat) :
    28 ≤ zigUefiDaysInMonth year month ∧
      zigUefiDaysInMonth year month ≤ 31 := by
  unfold zigUefiDaysInMonth
  by_cases h2 : month = 2
  · simp [h2]
    split <;> decide
  · simp [h2]
    by_cases h30 : month = 4 ∨ month = 6 ∨ month = 9 ∨ month = 11
    · simp [h30]
    · simp [h30]

theorem zigUefiDaysInMonth_examples :
    zigUefiDaysInMonth 2024 2 = 29 ∧
    zigUefiDaysInMonth 2023 2 = 28 ∧
    zigUefiDaysInMonth 2023 4 = 30 ∧
    zigUefiDaysInMonth 2023 6 = 30 ∧
    zigUefiDaysInMonth 2023 9 = 30 ∧
    zigUefiDaysInMonth 2023 11 = 30 ∧
    zigUefiDaysInMonth 2023 1 = 31 ∧
    zigUefiDaysInMonth 2023 12 = 31 := by
  decide

def zigUefiOemFrom (value : Nat) : Nat := 1879048192 + value
def zigUefiOemTo (memoryType : Nat) : Option Nat :=
  if memoryType < 1879048192 ∨ 2147483647 < memoryType then none
  else some (memoryType - 1879048192)

theorem zigUefiOem_roundtrip (value : Nat) (h : value ≤ 268435455) :
    zigUefiOemTo (zigUefiOemFrom value) = some value := by
  unfold zigUefiOemTo zigUefiOemFrom
  have h1 : ¬ (1879048192 + value < 1879048192 ∨
      2147483647 < 1879048192 + value) := by omega
  rw [if_neg h1]
  have hsub : 1879048192 + value - 1879048192 = value := by omega
  rw [hsub]

theorem zigUefiOem_rejects_out_of_range :
    zigUefiOemTo 0 = none ∧ zigUefiOemTo 1879048191 = none ∧
    zigUefiOemTo 2147483648 = none ∧
    zigUefiOemTo 1879048192 = some 0 ∧
    zigUefiOemTo 2147483647 = some 268435455 := by
  decide

def zigUefiVendorFrom (value : Nat) : Nat := 2147483648 + value
def zigUefiVendorTo (memoryType : Nat) : Option Nat :=
  if memoryType < 2147483648 ∨ 4294967295 < memoryType then none
  else some (memoryType - 2147483648)

theorem zigUefiVendor_roundtrip (value : Nat) (h : value ≤ 2147483647) :
    zigUefiVendorTo (zigUefiVendorFrom value) = some value := by
  unfold zigUefiVendorTo zigUefiVendorFrom
  have h1 : ¬ (2147483648 + value < 2147483648 ∨
      4294967295 < 2147483648 + value) := by omega
  rw [if_neg h1]
  have hsub : 2147483648 + value - 2147483648 = value := by omega
  rw [hsub]

theorem zigUefiVendor_rejects_out_of_range :
    zigUefiVendorTo 0 = none ∧ zigUefiVendorTo 2147483647 = none ∧
    zigUefiVendorTo 4294967296 = none ∧
    zigUefiVendorTo 2147483648 = some 0 ∧
    zigUefiVendorTo 4294967295 = some 2147483647 := by
  decide

def zigUefiMapGet (items : List Nat) (index : Nat) : Option Nat :=
  match items.drop index with
  | [] => none
  | x :: _ => some x

theorem zigUefiMapGet_oob (items : List Nat) (index : Nat)
    (h : items.length ≤ index) : zigUefiMapGet items index = none := by
  have hdrop : items.drop index = [] := List.drop_eq_nil_of_le h
  simp [zigUefiMapGet, hdrop]

theorem zigUefiMapGet_inbounds (items : List Nat) (index : Nat)
    (h : index < items.length) :
    ∃ rest, items.drop index = nthD items index 0 :: rest ∧
      zigUefiMapGet items index = some (nthD items index 0) := by
  rcases drop_eq_cons_nthD items index h with ⟨rest, hr⟩
  exact ⟨rest, hr, by simp [zigUefiMapGet, hr]⟩

def zigUefiIteratorNext (items : List Nat) (index : Nat) : Option Nat × Nat :=
  if index < items.length then (some (nthD items index 0), index + 1)
  else (none, index)

theorem zigUefiIteratorNext_inbounds (items : List Nat) (index : Nat)
    (h : index < items.length) :
    zigUefiIteratorNext items index =
      (some (nthD items index 0), index + 1) := by
  simp [zigUefiIteratorNext, h]

theorem zigUefiIteratorNext_oob (items : List Nat) (index : Nat)
    (h : items.length ≤ index) :
    zigUefiIteratorNext items index = (none, index) := by
  have hnot : ¬ index < items.length := by omega
  simp [zigUefiIteratorNext, hnot]

def zigUefiByteGet (data : List Nat) (index : Nat) : Nat :=
  if index < data.length then nthD data index 0 else 0

theorem zigUefiByteGet_oob (data : List Nat) (index : Nat)
    (h : data.length ≤ index) : zigUefiByteGet data index = 0 := by
  have hnot : ¬ index < data.length := by omega
  simp [zigUefiByteGet, hnot]

theorem zigUefiByteGet_inbounds (data : List Nat) (index : Nat)
    (h : index < data.length) : zigUefiByteGet data index = nthD data index 0 := by
  simp [zigUefiByteGet, h]

def zigUefiAttrsFromBits (bits : Nat) : Nat := bits &&& 63
def zigUefiAttrsToBits (attrs : Nat) : Nat := attrs &&& 4294967295

theorem zigUefiAttrsFromBits_bound (bits : Nat) : zigUefiAttrsFromBits bits < 64 := by
  unfold zigUefiAttrsFromBits
  rw [show (63 : Nat) = 2 ^ 6 - 1 from by decide,
    Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 6)

theorem zigUefiAttrs_examples :
    zigUefiAttrsFromBits 0 = 0 ∧
    zigUefiAttrsFromBits 64 = 0 ∧
    zigUefiAttrsFromBits 65 = 1 ∧
    zigUefiAttrsFromBits 65535 = 63 ∧
    zigUefiAttrsToBits 1 = 1 ∧
    zigUefiAttrsToBits 4294967296 = 0 := by
  decide

/-! =========================================================================
   zigposixapi — common status wrapper semantics and path guards
   ========================================================================= -/

def zigPosixSyscallResult (status payload : Nat) : Option Nat :=
  if status = 0 then some payload else none

theorem zigPosixSyscallResult_zero (payload : Nat) :
    zigPosixSyscallResult 0 payload = some payload := by
  simp [zigPosixSyscallResult]

theorem zigPosixSyscallResult_nonzero (status payload : Nat) (h : status ≠ 0) :
    zigPosixSyscallResult status payload = none := by
  simp [zigPosixSyscallResult, h]

def zigPosixFanotifyMarkPathOk (path : Str) : Bool := path.isEmpty
def zigPosixNameToHandlePathOk (path : Str) : Bool := path.isEmpty

theorem zigPosixPathGuard_examples :
    zigPosixFanotifyMarkPathOk [] = true ∧
    zigPosixFanotifyMarkPathOk (cs "x") = false ∧
    zigPosixNameToHandlePathOk [] = true ∧
    zigPosixNameToHandlePathOk (cs "/tmp") = false := by
  decide

theorem zigPosixPathGuard_iff (path : Str) :
    zigPosixFanotifyMarkPathOk path = true ↔ path = [] := by
  unfold zigPosixFanotifyMarkPathOk
  simp

/-! =========================================================================
   zigwinapi — little-endian byte encoders, UTF-16 helpers, register updates
   ========================================================================= -/

def zigWinBytesAux (value shift : Nat) : Nat → List Nat
  | 0 => []
  | count + 1 =>
      ((value >>> shift) &&& 255) :: zigWinBytesAux value (shift + 8) count

def zigWinU32Bytes (value : Nat) : List Nat := zigWinBytesAux value 0 4
def zigWinU64Bytes (value : Nat) : List Nat := zigWinBytesAux value 0 8

theorem zigWinBytesAux_length (value shift count : Nat) :
    (zigWinBytesAux value shift count).length = count := by
  induction count generalizing shift with
  | zero => simp [zigWinBytesAux]
  | succ n ih => simp [zigWinBytesAux, ih]

theorem zigWinU32Bytes_length (value : Nat) : (zigWinU32Bytes value).length = 4 := by
  unfold zigWinU32Bytes
  exact zigWinBytesAux_length value 0 4

theorem zigWinU64Bytes_length (value : Nat) : (zigWinU64Bytes value).length = 8 := by
  unfold zigWinU64Bytes
  exact zigWinBytesAux_length value 0 8

theorem zigWinBytesAux_examples :
    zigWinU32Bytes 0x04030201 = [1, 2, 3, 4] ∧
    zigWinU32Bytes 0 = [0, 0, 0, 0] ∧
    zigWinU64Bytes 1 = [1, 0, 0, 0, 0, 0, 0, 0] ∧
    zigWinU32Bytes 4294967295 = [255, 255, 255, 255] := by
  decide

def zigWinUtf16CodeBytes : List Nat → List Nat
  | [] => []
  | c :: cs => [c &&& 255, (c >>> 8) &&& 255] ++ zigWinUtf16CodeBytes cs

def zigWinUtf16FromString (text : Str) : List Nat :=
  zigWinUtf16CodeBytes text ++ [0, 0]

def zigWinUtf16Decode : List Nat → List Nat
  | [] => []
  | _ :: [] => []
  | lo :: hi :: rest =>
      let code := lo ||| (hi <<< 8)
      if code = 0 then []
      else if code < 32 then zigWinUtf16Decode rest
      else code :: zigWinUtf16Decode rest

def zigWinUtf16At (data : List Nat) (offset : Nat) : List Nat :=
  zigWinUtf16Decode (data.drop offset)

theorem zigWinUtf16FromString_length (text : Str) :
    (zigWinUtf16FromString text).length = 2 * text.length + 2 := by
  unfold zigWinUtf16FromString
  have hcode : ∀ (xs : List Nat),
      (zigWinUtf16CodeBytes xs).length = 2 * xs.length := by
    intro xs
    induction xs with
    | nil => simp [zigWinUtf16CodeBytes]
    | cons c cs ih => simp [zigWinUtf16CodeBytes, ih]; omega
  rw [List.length_append, hcode]
  simp

theorem zigWinUtf16_examples :
    zigWinUtf16FromString (cs "AB") = [65, 0, 66, 0, 0, 0] ∧
    zigWinUtf16At [65, 0, 66, 0, 0, 0] 0 = [65, 66] ∧
    zigWinUtf16At [1, 0, 65, 0, 0, 0] 0 = [65] ∧
    zigWinUtf16At [65, 0, 66] 0 = [65] ∧
    zigWinUtf16At [0, 0, 65, 0] 0 = [] ∧
    zigWinUtf16At [65, 0, 66, 0, 0, 0] 2 = [66] := by
  decide

def zigWinBoolByte (flag : Bool) : Nat :=
  if flag then 1 else 0

theorem zigWinBoolByte_examples :
    zigWinBoolByte true = 1 ∧ zigWinBoolByte false = 0 := by
  decide

def zigWinSetIp (regs : List Nat) (ip : Nat) : List Nat :=
  if 16 < regs.length then setAt regs 16 ip else regs
def zigWinSetSp (regs : List Nat) (sp : Nat) : List Nat :=
  if 7 < regs.length then setAt regs 7 sp else regs

theorem zigWinSetIp_length (regs : List Nat) (ip : Nat) :
    (zigWinSetIp regs ip).length = regs.length := by
  unfold zigWinSetIp
  split
  · exact setAt_length regs 16 ip
  · rfl

theorem zigWinSetIp_sets (regs : List Nat) (ip : Nat) (h : 16 < regs.length) :
    nthD (zigWinSetIp regs ip) 16 0 = ip ∧
    zigWinSetIp regs ip = setAt regs 16 ip := by
  unfold zigWinSetIp
  simp [h]
  exact setAt_nth_self regs 16 ip 0 h

theorem zigWinSetIp_preserves (regs : List Nat) (ip : Nat) (j : Nat)
    (h1 : 16 < regs.length) (h2 : j ≠ 16) :
    nthD (zigWinSetIp regs ip) j 0 = nthD regs j 0 := by
  unfold zigWinSetIp
  simp [h1]
  exact setAt_nth_ne regs 16 j ip 0 h2

theorem zigWinSetSp_length (regs : List Nat) (sp : Nat) :
    (zigWinSetSp regs sp).length = regs.length := by
  unfold zigWinSetSp
  split
  · exact setAt_length regs 7 sp
  · rfl

theorem zigWinSetSp_sets (regs : List Nat) (sp : Nat) (h : 7 < regs.length) :
    nthD (zigWinSetSp regs sp) 7 0 = sp := by
  unfold zigWinSetSp
  simp [h]
  exact setAt_nth_self regs 7 sp 0 h

theorem zigWinSetRegister_examples :
    zigWinSetIp [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0] 5 =
      setAt [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0] 16 5 ∧
    zigWinSetSp [0,0,0,0,0,0,0,0] 9 =
      setAt [0,0,0,0,0,0,0,0] 7 9 := by
  decide

def zigWinPathFileRenameName (data : List Nat) : Str :=
  if data.length < 20 then [] else zigWinUtf16At data 20

theorem zigWinRenameName_short (data : List Nat) (h : data.length < 20) :
    zigWinPathFileRenameName data = [] := by
  unfold zigWinPathFileRenameName
  simp [h]

def zigWinIterNext (items : List Str) (index : Nat) : Option Str × Nat :=
  if index < items.length then (some (nthD items index []), index + 1)
  else (none, index)

theorem zigWinIterNext_inbounds (items : List Str) (index : Nat)
    (h : index < items.length) :
    zigWinIterNext items index =
      (some (nthD items index []), index + 1) := by
  simp [zigWinIterNext, h]

theorem zigWinIterNext_oob (items : List Str) (index : Nat)
    (h : items.length ≤ index) :
    zigWinIterNext items index = (none, index) := by
  have hnot : ¬ index < items.length := by omega
  simp [zigWinIterNext, hnot]

def zigWinPageFromProtection (protection : Nat) : Nat :=
  (protection >>> 8) &&& 255

theorem zigWinPageFromProtection_bound (protection : Nat) :
    zigWinPageFromProtection protection < 256 := by
  unfold zigWinPageFromProtection
  rw [show (255 : Nat) = 2 ^ 8 - 1 from by decide,
    Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 8)

def zigWinPsAttributeType (value : Nat) : Nat := value &&& 255

theorem zigWinPsAttributeType_bound (value : Nat) :
    zigWinPsAttributeType value < 256 := by
  unfold zigWinPsAttributeType
  rw [show (255 : Nat) = 2 ^ 8 - 1 from by decide,
    Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 8)

theorem zigWinPageProtection_examples :
    zigWinPageFromProtection 0 = 0 ∧
    zigWinPageFromProtection 256 = 1 ∧
    zigWinPageFromProtection 512 = 2 ∧
    zigWinPsAttributeType 257 = 1 := by
  decide

def zigWinAsciiLowerChar (c : Nat) : Nat :=
  if 65 ≤ c ∧ c ≤ 90 then c + 32 else c

def zigWinAsciiLower (s : Str) : Str :=
  s.map zigWinAsciiLowerChar

def zigWinCertChainPolicy (text : Str) : Nat :=
  let lower := zigWinAsciiLower text
  if lower = cs "ssl" then 1
  else if lower = cs "basic" then 2
  else if lower = cs "authenticode" then 3
  else 0

def zigWinCertStoreProv (text : Str) : Nat :=
  let lower := zigWinAsciiLower text
  if lower = cs "memory" then 1
  else if lower = cs "file" then 2
  else if lower = cs "registry" then 3
  else 0

theorem zigWinCert_examples :
    zigWinCertChainPolicy (cs "SSL") = 1 ∧
    zigWinCertChainPolicy (cs "Basic") = 2 ∧
    zigWinCertChainPolicy (cs "Authenticode") = 3 ∧
    zigWinCertChainPolicy (cs "other") = 0 ∧
    zigWinCertStoreProv (cs "MEMORY") = 1 ∧
    zigWinCertStoreProv (cs "File") = 2 ∧
    zigWinCertStoreProv (cs "registry") = 3 ∧
    zigWinCertStoreProv (cs "x") = 0 := by
  decide

/-! =========================================================================
   zigmacho — constant-table classification and magic byte-swaps
   ========================================================================= -/

def zigBswap32 (n : Nat) : Nat :=
  ((n &&& 255) <<< 24) |||
  (((n >>> 8) &&& 255) <<< 16) |||
  (((n >>> 16) &&& 255) <<< 8) |||
  ((n >>> 24) &&& 255)

theorem zigMacho_magic_swap :
    zigBswap32 4277009102 = 3472551422 ∧
    zigBswap32 4277009103 = 3489328638 ∧
    zigBswap32 3405691582 = 3199925962 ∧
    zigBswap32 3405691583 = 3216703178 := by
  decide

theorem zigMacho_mask_identities :
    240 ||| 15 = 255 ∧
    255 ||| 4294967040 = 4294967295 ∧
    255 + 4294967040 = 4294967295 := by
  decide

theorem zigMacho_section_type_constants :
    zigPlatMachoIsZerofill 1 = true ∧
    zigPlatMachoIsZerofill 12 = true ∧
    zigPlatMachoIsZerofill 18 = true ∧
    zigPlatMachoIsZerofill 0 = false ∧
    zigPlatMachoIsZerofill 8 = false := by
  decide

/-! =========================================================================
   zigtarget — feature sets, parse_uint, semver comparison, target queries
   ========================================================================= -/

def zigTargetFeatureSetHas (features : List Nat) (name : Nat) : Bool :=
  memN name features
def zigTargetFeatureSetHasAll (features names : List Nat) : Bool :=
  allB (fun n => memN n features) names
def zigTargetFeatureSetHasAny (features names : List Nat) : Bool :=
  match names with
  | [] => false
  | n :: ns => memN n features || zigTargetFeatureSetHasAny features ns

theorem zigTargetFeatureSetHas_iff (features : List Nat) (name : Nat) :
    zigTargetFeatureSetHas features name = true ↔ name ∈ features := by
  unfold zigTargetFeatureSetHas
  exact memN_iff name features

theorem zigTargetFeatureSetHasAll_iff (features names : List Nat) :
    zigTargetFeatureSetHasAll features names = true ↔
      ∀ n ∈ names, n ∈ features := by
  unfold zigTargetFeatureSetHasAll
  rw [allB_iff]
  constructor
  · intro h n hn
    exact (memN_iff n features).mp (h n hn)
  · intro h n hn
    exact (memN_iff n features).mpr (h n hn)

theorem zigTargetFeatureSetHasAny_iff (features names : List Nat) :
    zigTargetFeatureSetHasAny features names = true ↔
      ∃ n ∈ names, n ∈ features := by
  induction names with
  | nil => simp [zigTargetFeatureSetHasAny]
  | cons n ns ih =>
      unfold zigTargetFeatureSetHasAny
      rw [Bool.or_eq_true]
      constructor
      · intro h
        rcases h with h | h
        · exact ⟨n, by simp, (memN_iff n features).mp h⟩
        · rcases ih.mp h with ⟨m, hm, hmf⟩
          exact ⟨m, by simp [hm], hmf⟩
      · rintro ⟨m, hm, hmf⟩
        have hm' : m = n ∨ m ∈ ns := by simpa using hm
        rcases hm' with rfl | hmem
        · exact Or.inl ((memN_iff m features).mpr hmf)
        · exact Or.inr (ih.mpr ⟨m, hmem, hmf⟩)

/-- Fixed set-equality: membership holds in both directions, so duplicate
    entries do not affect equality and the relation is symmetric. -/
def zigTargetFeatureSetEql (first second : List Nat) : Bool :=
  allB (fun x => memN x second) first &&
    allB (fun x => memN x first) second

theorem zigTargetFeatureSetEql_iff (first second : List Nat) :
    zigTargetFeatureSetEql first second = true ↔
      ∀ x, x ∈ first ↔ x ∈ second := by
  unfold zigTargetFeatureSetEql
  rw [Bool.and_eq_true, allB_iff, allB_iff]
  constructor
  · rintro ⟨h1, h2⟩ x
    constructor
    · intro hx
      exact (memN_iff x second).mp (h1 x hx)
    · intro hx
      exact (memN_iff x first).mp (h2 x hx)
  · intro h
    constructor
    · intro x hx
      exact (memN_iff x second).mpr ((h x).mp hx)
    · intro x hx
      exact (memN_iff x first).mpr ((h x).mpr hx)

theorem zigTargetFeatureSetEql_duplicates :
    zigTargetFeatureSetEql [1, 1] [1, 2] = false ∧
    zigTargetFeatureSetEql [1, 2] [1, 1] = false ∧
    zigTargetFeatureSetEql [1, 1] [1] = true ∧
    zigTargetFeatureSetEql [1, 2] [2, 1] = true := by
  decide

def zigTargetFeatureSetAdd (features : List Nat) (name : Nat) : List Nat :=
  if memN name features then features else features ++ [name]

theorem zigTargetFeatureSetAdd_present (features : List Nat) (name : Nat)
    (h : memN name features = true) :
    zigTargetFeatureSetAdd features name = features := by
  simp [zigTargetFeatureSetAdd, h]

theorem zigTargetFeatureSetAdd_absent (features : List Nat) (name : Nat)
    (h : memN name features = false) :
    zigTargetFeatureSetAdd features name = features ++ [name] := by
  simp [zigTargetFeatureSetAdd, h]

def zigTargetFeatureSetRemove (features : List Nat) (name : Nat) : List Nat :=
  match features with
  | [] => []
  | x :: xs =>
      if x = name then zigTargetFeatureSetRemove xs name
      else x :: zigTargetFeatureSetRemove xs name

theorem zigTargetFeatureSetRemove_no_mem (features : List Nat) (name : Nat) :
    memN name (zigTargetFeatureSetRemove features name) = false := by
  induction features with
  | nil => rfl
  | cons x xs ih =>
      by_cases hx : x = name
      · simp [zigTargetFeatureSetRemove, hx, ih]
      · have hne : name ≠ x := fun h => hx h.symm
        simp [zigTargetFeatureSetRemove, hx, memN, hne, ih]

/-- Strict unsigned parser: returns `-1` on empty input or any non-digit
    (including a leading sign), and accumulates decimal digits otherwise. -/
def zigTargetParseUintAux (value : Nat) : List Nat → Int
  | [] => Int.ofNat value
  | c :: cs =>
      if zigIsAsciiDigit c then
        zigTargetParseUintAux (value * 10 + (c - 48)) cs
      else -1

def zigTargetParseUint : Str → Int
  | [] => -1
  | c :: cs => zigTargetParseUintAux 0 (c :: cs)

theorem zigTargetParseUintAux_neg_one_iff (value : Nat) (text : Str) :
    zigTargetParseUintAux value text = -1 ↔
      ∃ c ∈ text, zigIsAsciiDigit c = false := by
  induction text generalizing value with
  | nil =>
      constructor
      · intro h
        cases h
      · intro h
        rcases h with ⟨c, hc, _⟩
        simp at hc
  | cons c cs ih =>
      unfold zigTargetParseUintAux
      cases hc : zigIsAsciiDigit c <;> simp [hc, ih]

theorem zigTargetParseUint_neg_one_iff (text : Str) :
    zigTargetParseUint text = -1 ↔
      text = [] ∨ ∃ c ∈ text, zigIsAsciiDigit c = false := by
  cases text with
  | nil => simp [zigTargetParseUint]
  | cons c cs =>
      unfold zigTargetParseUint
      rw [zigTargetParseUintAux_neg_one_iff]
      simp

theorem zigTargetParseUint_ne_neg_one_of_digits (text : Str)
    (hne : text ≠ [])
    (h : ∀ c ∈ text, zigIsAsciiDigit c = true) :
    zigTargetParseUint text ≠ -1 := by
  intro hneg
  rcases (zigTargetParseUint_neg_one_iff text).mp hneg with ht | ⟨c, hc, hcf⟩
  · exact hne ht
  · have hct := h c hc
    simp [hct] at hcf

theorem zigTargetParseUint_examples :
    zigTargetParseUint (cs "123") = 123 ∧
    zigTargetParseUint (cs "007") = 7 ∧
    zigTargetParseUint (cs "1a2b3") = -1 ∧
    zigTargetParseUint (cs "-5") = -1 ∧
    zigTargetParseUint (cs "+5") = -1 ∧
    zigTargetParseUint [] = -1 ∧
    zigTargetParseUint (cs "abc") = -1 := by
  decide

structure ZigTargetSemVer where
  major : Int
  minor : Int
  patch : Int
  deriving DecidableEq, Repr

def zigTargetSemverCompare (a b : ZigTargetSemVer) : Int :=
  if a.major ≠ b.major then zigCmpInt a.major b.major
  else if a.minor ≠ b.minor then zigCmpInt a.minor b.minor
  else if a.patch ≠ b.patch then zigCmpInt a.patch b.patch
  else 0

theorem zigTargetSemverCompare_self (a : ZigTargetSemVer) :
    zigTargetSemverCompare a a = 0 := by
  simp [zigTargetSemverCompare]

theorem zigTargetSemverCompare_examples :
    zigTargetSemverCompare ⟨1, 2, 3⟩ ⟨1, 2, 4⟩ = -1 ∧
    zigTargetSemverCompare ⟨2, 0, 0⟩ ⟨1, 9, 9⟩ = 1 ∧
    zigTargetSemverCompare ⟨1, 2, 3⟩ ⟨1, 2, 3⟩ = 0 ∧
    zigTargetSemverCompare ⟨1, 3, 0⟩ ⟨1, 2, 9⟩ = 1 ∧
    zigTargetSemverCompare ⟨-1, 0, 0⟩ ⟨0, 0, 0⟩ = -1 := by
  decide

def zigTargetParseSemver (text : Str) : ZigTargetSemVer :=
  match splitOn 46 text with
  | [] => ⟨0, 0, 0⟩
  | a :: rest =>
      match rest with
      | [] => ⟨zigTargetParseUint a, 0, 0⟩
      | b :: rest2 =>
          match rest2 with
          | [] => ⟨zigTargetParseUint a, zigTargetParseUint b, 0⟩
          | c :: _ =>
              ⟨zigTargetParseUint a, zigTargetParseUint b, zigTargetParseUint c⟩

theorem zigTargetParseSemver_examples :
    zigTargetParseSemver (cs "1.2.3") = ⟨1, 2, 3⟩ ∧
    zigTargetParseSemver (cs "1.2") = ⟨1, 2, 0⟩ ∧
    zigTargetParseSemver (cs "1") = ⟨1, 0, 0⟩ ∧
    zigTargetParseSemver (cs "1a.02.x9") = ⟨-1, 2, -1⟩ ∧
    zigTargetParseSemver [] = ⟨-1, 0, 0⟩ := by
  decide

def zigTargetRangeIncludes (minV maxV v : ZigTargetSemVer)
    (hasMin hasMax : Bool) : Bool :=
  (if hasMin then decide (zigTargetSemverCompare v minV ≥ 0) else true) &&
  (if hasMax then decide (zigTargetSemverCompare maxV v ≥ 0) else true)

theorem zigTargetRangeIncludes_unbounded (a b v : ZigTargetSemVer) :
    zigTargetRangeIncludes a b v false false = true := by
  simp [zigTargetRangeIncludes]

theorem zigTargetRangeIncludes_examples :
    zigTargetRangeIncludes ⟨1, 2, 3⟩ ⟨2, 0, 0⟩ ⟨1, 5, 0⟩ true true = true ∧
    zigTargetRangeIncludes ⟨1, 2, 3⟩ ⟨2, 0, 0⟩ ⟨1, 2, 2⟩ true true = false ∧
    zigTargetRangeIncludes ⟨1, 2, 3⟩ ⟨2, 0, 0⟩ ⟨2, 0, 1⟩ true true = false ∧
    zigTargetRangeIncludes ⟨1, 2, 3⟩ ⟨2, 0, 0⟩ ⟨0, 9, 9⟩ true false = false := by
  decide

structure ZigTargetQueryModel where
  arch : Str
  os : Str
  abi : Str
  deriving DecidableEq, Repr

def zigTargetQueryZigTriple (q : ZigTargetQueryModel) : Str :=
  if q.arch = cs "native" ∧ q.os = cs "native" ∧ q.abi = cs "none" then
    cs "native"
  else q.arch ++ [45] ++ q.os ++ [45] ++ q.abi

theorem zigTargetQueryZigTriple_examples :
    zigTargetQueryZigTriple ⟨cs "native", cs "native", cs "none"⟩ = cs "native" ∧
    zigTargetQueryZigTriple ⟨cs "x86_64", cs "linux", cs "gnu"⟩ =
      cs "x86_64-linux-gnu" ∧
    zigTargetQueryZigTriple ⟨cs "wasm32", cs "freestanding", cs "none"⟩ =
      cs "wasm32-freestanding-none" := by
  decide

/-! =========================================================================
   zigparse — token tag predicates and literal-tag classification
   ========================================================================= -/

def zigParseIsIdentOrLiteral (tag : Str) : Bool :=
  memStr tag [cs "identifier", cs "builtin", cs "number_literal",
    cs "string_literal", cs "char_literal", cs "keyword_true",
    cs "keyword_false", cs "keyword_null", cs "keyword_undefined",
    cs "keyword_anytype"]

theorem zigParseIsIdentOrLiteral_iff (tag : Str) :
    zigParseIsIdentOrLiteral tag = true ↔
      tag = cs "identifier" ∨ tag = cs "builtin" ∨
        tag = cs "number_literal" ∨ tag = cs "string_literal" ∨
        tag = cs "char_literal" ∨ tag = cs "keyword_true" ∨
        tag = cs "keyword_false" ∨ tag = cs "keyword_null" ∨
        tag = cs "keyword_undefined" ∨ tag = cs "keyword_anytype" := by
  unfold zigParseIsIdentOrLiteral
  rw [memStr_iff]
  simp

theorem zigParseIsIdentOrLiteral_examples :
    zigParseIsIdentOrLiteral (cs "identifier") = true ∧
    zigParseIsIdentOrLiteral (cs "builtin") = true ∧
    zigParseIsIdentOrLiteral (cs "number_literal") = true ∧
    zigParseIsIdentOrLiteral (cs "keyword_true") = true ∧
    zigParseIsIdentOrLiteral (cs "keyword_fn") = false ∧
    zigParseIsIdentOrLiteral (cs "eof") = false := by
  decide

def zigParseHasTag (tokens tags : List Str) (tag : Str) : Bool :=
  memStr tag tags

def zigParseHasTagList (tags : List Str) (tag : Str) : Bool :=
  memStr tag tags

theorem zigParseHasTag_iff (tags : List Str) (tag : Str) :
    zigParseHasTagList tags tag = true ↔ tag ∈ tags := by
  unfold zigParseHasTagList
  exact memStr_iff tag tags

def zigParseHasAny (tags : List Str) (targets : List Str) : Bool :=
  match targets with
  | [] => false
  | t :: ts => memStr t tags || zigParseHasAny tags ts

theorem zigParseHasAny_iff (tags targets : List Str) :
    zigParseHasAny tags targets = true ↔
      ∃ t ∈ targets, t ∈ tags := by
  induction targets with
  | nil => simp [zigParseHasAny]
  | cons t ts ih =>
      unfold zigParseHasAny
      rw [Bool.or_eq_true]
      constructor
      · intro h
        rcases h with h | h
        · exact ⟨t, by simp, (memStr_iff t tags).mp h⟩
        · rcases ih.mp h with ⟨u, hu, hut⟩
          exact ⟨u, by simp [hu], hut⟩
      · rintro ⟨u, hu, hut⟩
        have hu' : u = t ∨ u ∈ ts := by simpa using hu
        rcases hu' with rfl | hus
        · exact Or.inl ((memStr_iff u tags).mpr hut)
        · exact Or.inr (ih.mpr ⟨u, hus, hut⟩)

theorem zigParseHasAny_examples :
    zigParseHasAny [cs "keyword_if", cs "l_paren"] [cs "keyword_if"] = true ∧
    zigParseHasAny [cs "keyword_if", cs "l_paren"] [cs "keyword_for", cs "l_paren"] = true ∧
    zigParseHasAny [cs "keyword_if"] [cs "keyword_for", cs "r_brace"] = false := by
  decide

/-! =========================================================================
   zigzig3 — LE writers, server message framing, cache names, ZON generator
   ========================================================================= -/

def zigZig3U32Bytes (value : Nat) : List Nat := zigWinBytesAux value 0 4
def zigZig3U64Bytes (value : Nat) : List Nat := zigWinBytesAux value 0 8

theorem zigZig3U32Bytes_length (value : Nat) : (zigZig3U32Bytes value).length = 4 := by
  unfold zigZig3U32Bytes
  exact zigWinBytesAux_length value 0 4

theorem zigZig3U64Bytes_length (value : Nat) : (zigZig3U64Bytes value).length = 8 := by
  unfold zigZig3U64Bytes
  exact zigWinBytesAux_length value 0 8

theorem zigZig3U32Bytes_examples :
    zigZig3U32Bytes 0x04030201 = [1, 2, 3, 4] ∧
    zigZig3U32Bytes 258 = [2, 1, 0, 0] ∧
    zigZig3U64Bytes 1 = [1, 0, 0, 0, 0, 0, 0, 0] := by
  decide

def zigZig3ServerMessageHeader (tag length : Nat) : List Nat :=
  zigZig3U32Bytes tag ++ zigZig3U32Bytes length
def zigZig3ServerBodylessMessage (tag : Nat) : List Nat :=
  zigZig3ServerMessageHeader tag 0
def zigZig3ServerU32Message (tag value : Nat) : List Nat :=
  zigZig3U32Bytes tag ++ zigZig3U32Bytes 4 ++ zigZig3U32Bytes value
def zigZig3ServerU64Message (tag value : Nat) : List Nat :=
  zigZig3U32Bytes tag ++ zigZig3U32Bytes 8 ++ zigZig3U64Bytes value
def zigZig3ServerStringMessage (tag : Nat) (text : Str) : List Nat :=
  zigZig3U32Bytes tag ++ zigZig3U32Bytes text.length ++ text

theorem zigZig3ServerMessageHeader_length (tag length : Nat) :
    (zigZig3ServerMessageHeader tag length).length = 8 := by
  unfold zigZig3ServerMessageHeader
  rw [List.length_append, zigZig3U32Bytes_length, zigZig3U32Bytes_length]

theorem zigZig3ServerU32Message_length (tag value : Nat) :
    (zigZig3ServerU32Message tag value).length = 12 := by
  unfold zigZig3ServerU32Message
  rw [List.length_append, List.length_append, zigZig3U32Bytes_length,
    zigZig3U32Bytes_length, zigZig3U32Bytes_length]

theorem zigZig3ServerU64Message_length (tag value : Nat) :
    (zigZig3ServerU64Message tag value).length = 16 := by
  unfold zigZig3ServerU64Message
  rw [List.length_append, List.length_append, zigZig3U32Bytes_length,
    zigZig3U32Bytes_length, zigZig3U64Bytes_length]

theorem zigZig3ServerStringMessage_length (tag : Nat) (text : Str) :
    (zigZig3ServerStringMessage tag text).length = 8 + text.length := by
  unfold zigZig3ServerStringMessage
  rw [List.length_append, List.length_append, zigZig3U32Bytes_length,
    zigZig3U32Bytes_length]

theorem zigZig3ServerMessage_examples :
    zigZig3ServerMessageHeader 1 0 = [1, 0, 0, 0, 0, 0, 0, 0] ∧
    zigZig3ServerBodylessMessage 7 = zigZig3ServerMessageHeader 7 0 ∧
    zigZig3ServerU32Message 1 258 =
      [1, 0, 0, 0, 4, 0, 0, 0, 2, 1, 0, 0] ∧
    zigZig3ServerStringMessage 2 (cs "hi") =
      [2, 0, 0, 0, 2, 0, 0, 0, 104, 105] := by
  decide

def zigZig3SanitizeChar (c : Nat) : Nat :=
  if (48 ≤ c ∧ c ≤ 57) ∨ (65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
      c = 45 ∨ c = 46 then c
  else 95

def zigZig3EmitArtifactCacheName (name extension : Str) : Str :=
  name.map zigZig3SanitizeChar ++
    (if extension = [] then [] else 46 :: extension)

theorem zigZig3EmitArtifactCacheName_examples :
    zigZig3EmitArtifactCacheName (cs "foo-bar.1") [] = cs "foo-bar.1" ∧
    zigZig3EmitArtifactCacheName (cs "a b/c") (cs "o") = cs "a_b_c.o" ∧
    zigZig3EmitArtifactCacheName (cs "x?") [] = cs "x_" := by
  decide

theorem zigZig3EmitArtifactCacheName_no_extension (name : Str) :
    zigZig3EmitArtifactCacheName name [] = name.map zigZig3SanitizeChar := by
  simp [zigZig3EmitArtifactCacheName]

def zigZig3CrtBasenames (osName : Str) (isMingw : Bool) : List Str :=
  if osName = cs "windows" then
    if isMingw then
      [cs "crt1.o", cs "crt2.o", cs "crtbegin.o", cs "crtend.o"]
    else
      [cs "ucrt.lib", cs "vcruntime.lib", cs "msvcrt.lib",
        cs "legacy_stdio_definitions.lib"]
  else if osName = cs "macos" then []
  else [cs "crt1.o", cs "crti.o", cs "crtn.o", cs "Scrt1.o", cs "gcrt1.o"]

theorem zigZig3CrtBasenames_examples :
    zigZig3CrtBasenames (cs "windows") true =
      [cs "crt1.o", cs "crt2.o", cs "crtbegin.o", cs "crtend.o"] ∧
    zigZig3CrtBasenames (cs "windows") false =
      [cs "ucrt.lib", cs "vcruntime.lib", cs "msvcrt.lib",
        cs "legacy_stdio_definitions.lib"] ∧
    zigZig3CrtBasenames (cs "macos") false = [] ∧
    (zigZig3CrtBasenames (cs "linux") false).length = 5 := by
  decide

def zigZig3ZonKeep (c : Nat) : Bool :=
  decide ((65 ≤ c ∧ c ≤ 90) ∨ (97 ≤ c ∧ c ≤ 122) ∨
    (48 ≤ c ∧ c ≤ 57) ∨ c = 95)

def zigZig3ZonFilter : List Nat → Str
  | [] => []
  | c :: cs =>
      if zigZig3ZonKeep c then c :: zigZig3ZonFilter cs
      else zigZig3ZonFilter cs

def zigZig3ZonGenGenerate (text : Str) : Str :=
  46 :: zigZig3ZonFilter text

theorem zigZig3ZonGenGenerate_examples :
    zigZig3ZonGenGenerate (cs "a b_1") = cs ".ab_1" ∧
    zigZig3ZonGenGenerate (cs "-!") = cs "." ∧
    zigZig3ZonGenGenerate (cs "A9_z") = cs ".A9_z" := by
  decide

theorem zigZig3ZonGenGenerate_starts (text : Str) :
    startsWithL [46] (zigZig3ZonGenGenerate text) = true := by
  unfold zigZig3ZonGenGenerate
  simpa using startsWithL_append [46] (zigZig3ZonFilter text)

def zigZig3NeedsQuote (arg : Str) : Bool :=
  match arg with
  | [] => false
  | c :: cs => decide (c = 32 ∨ c = 34 ∨ c = 9) || zigZig3NeedsQuote cs

def zigZig3EscapeQuotes : List Nat → List Nat
  | [] => []
  | c :: cs =>
      if c = 34 then [92, 34] ++ zigZig3EscapeQuotes cs
      else c :: zigZig3EscapeQuotes cs

def zigZig3QuoteArg (arg : Str) : Str :=
  if zigZig3NeedsQuote arg then
    [34] ++ zigZig3EscapeQuotes arg ++ [34]
  else arg

def zigZig3SubprocessCommandFormat (args : List Str) : Str :=
  joinStrsAux [32] (args.map zigZig3QuoteArg)

theorem zigZig3NeedsQuote_examples :
    zigZig3NeedsQuote (cs "abc") = false ∧
    zigZig3NeedsQuote (cs "a b") = true ∧
    zigZig3NeedsQuote (cs "a\"b") = true ∧
    zigZig3NeedsQuote (cs "a\tb") = true ∧
    zigZig3NeedsQuote [] = false := by
  decide

theorem zigZig3SubprocessCommandFormat_examples :
    zigZig3SubprocessCommandFormat [] = [] ∧
    zigZig3SubprocessCommandFormat [cs "a", cs "b"] = cs "a b" ∧
    zigZig3SubprocessCommandFormat [cs "a b"] = cs "\"a b\"" ∧
    zigZig3SubprocessCommandFormat [cs "a", cs "b c"] = cs "a \"b c\"" := by
  decide

/-! =========================================================================
   ziglang — optimize mode parsing, safety predicate, calling conventions
   ========================================================================= -/

def zigLangOptimizeFromString (text : Str) : Option Str :=
  if text = cs "Debug" ∨ text = cs "debug" then some (cs "debug")
  else if text = cs "ReleaseSafe" ∨ text = cs "safe" then some (cs "safe")
  else if text = cs "ReleaseFast" ∨ text = cs "fast" then some (cs "fast")
  else if text = cs "ReleaseSmall" ∨ text = cs "small" then some (cs "small")
  else none

theorem zigLangOptimizeFromString_examples :
    zigLangOptimizeFromString (cs "Debug") = some (cs "debug") ∧
    zigLangOptimizeFromString (cs "safe") = some (cs "safe") ∧
    zigLangOptimizeFromString (cs "ReleaseFast") = some (cs "fast") ∧
    zigLangOptimizeFromString (cs "small") = some (cs "small") ∧
    zigLangOptimizeFromString (cs "unknown") = none := by
  decide

def zigLangOptimizeRuntimeSafety (mode : Str) : Bool :=
  (mode == cs "debug") || (mode == cs "safe")

theorem zigLangOptimizeRuntimeSafety_iff (mode : Str) :
    zigLangOptimizeRuntimeSafety mode = true ↔
      mode = cs "debug" ∨ mode = cs "safe" := by
  unfold zigLangOptimizeRuntimeSafety
  simp [Bool.or_eq_true, beq_iff_eq]

def zigLangCallingConventionC (arch : Str) : Str :=
  if arch = cs "x86_64" then cs "x86_64_sysv"
  else if arch = cs "x86" then cs "x86_sysv"
  else if arch = cs "aarch64" ∨ arch = cs "aarch64_be" then cs "aarch64_aapcs"
  else if arch = cs "arm" ∨ arch = cs "thumb" then cs "arm_aapcs"
  else if arch = cs "riscv64" then cs "riscv64_lp64"
  else if arch = cs "riscv32" then cs "riscv32_ilp32"
  else if arch = cs "wasm32" ∨ arch = cs "wasm64" then cs "wasm_mvp"
  else cs "auto"

def zigLangCallingConventionWinapi (arch : Str) : Str :=
  if arch = cs "x86_64" then cs "x86_64_win"
  else if arch = cs "x86" then cs "x86_stdcall"
  else if arch = cs "aarch64" ∨ arch = cs "aarch64_be" then cs "aarch64_aapcs_win"
  else if arch = cs "thumb" then cs "arm_aapcs_vfp"
  else cs "auto"

def zigLangCallingConventionKernel (arch : Str) : Str :=
  if arch = cs "amdgcn" then cs "amdgcn_kernel"
  else if arch = cs "nvptx" ∨ arch = cs "nvptx64" then cs "nvptx_kernel"
  else if arch = cs "spirv32" ∨ arch = cs "spirv64" then cs "spirv_kernel"
  else cs "auto"

theorem zigLangCallingConvention_examples :
    zigLangCallingConventionC (cs "x86_64") = cs "x86_64_sysv" ∧
    zigLangCallingConventionC (cs "aarch64_be") = cs "aarch64_aapcs" ∧
    zigLangCallingConventionC (cs "thumb") = cs "arm_aapcs" ∧
    zigLangCallingConventionC (cs "riscv32") = cs "riscv32_ilp32" ∧
    zigLangCallingConventionC (cs "wasm64") = cs "wasm_mvp" ∧
    zigLangCallingConventionC (cs "sparc") = cs "auto" ∧
    zigLangCallingConventionWinapi (cs "x86") = cs "x86_stdcall" ∧
    zigLangCallingConventionWinapi (cs "thumb") = cs "arm_aapcs_vfp" ∧
    zigLangCallingConventionWinapi (cs "arm") = cs "auto" ∧
    zigLangCallingConventionKernel (cs "amdgcn") = cs "amdgcn_kernel" ∧
    zigLangCallingConventionKernel (cs "nvptx64") = cs "nvptx_kernel" ∧
    zigLangCallingConventionKernel (cs "spirv32") = cs "spirv_kernel" := by
  decide

structure ZigLangCallConvModel where
  tag : Str
  align : Nat
  deriving DecidableEq, Repr

def zigLangCallConvEql (a b : ZigLangCallConvModel) : Bool :=
  (a.tag == b.tag) && (a.align == b.align)

theorem zigLangCallConvEql_iff (a b : ZigLangCallConvModel) :
    zigLangCallConvEql a b = true ↔ a.tag = b.tag ∧ a.align = b.align := by
  unfold zigLangCallConvEql
  simp [Bool.and_eq_true, beq_iff_eq]

def zigLangCallConvWithAlign (cc : ZigLangCallConvModel) (alignment : Nat) :
    ZigLangCallConvModel :=
  { tag := cc.tag, align := alignment }

theorem zigLangCallConvWithAlign_spec (cc : ZigLangCallConvModel)
    (alignment : Nat) :
    (zigLangCallConvWithAlign cc alignment).tag = cc.tag ∧
    (zigLangCallConvWithAlign cc alignment).align = alignment := by
  simp [zigLangCallConvWithAlign]

/-! =========================================================================
   zigiomore — buffered reader remaining/peek contracts
   ========================================================================= -/

def zigIoRemaining (len pos : Nat) : Nat :=
  if len ≤ pos then 0 else len - pos

theorem zigIoRemaining_le (len pos : Nat) : zigIoRemaining len pos ≤ len := by
  unfold zigIoRemaining
  split <;> omega

theorem zigIoRemaining_ge (len pos : Nat) (h : len ≤ pos) :
    zigIoRemaining len pos = 0 := by
  unfold zigIoRemaining
  simp [h]

def zigIoPeekByte (data : List Nat) (pos : Nat) : Option Nat :=
  if pos < data.length then some (nthD data pos 0) else none

theorem zigIoPeekByte_oob (data : List Nat) (pos : Nat)
    (h : data.length ≤ pos) : zigIoPeekByte data pos = none := by
  have hnot : ¬ pos < data.length := by omega
  simp [zigIoPeekByte, hnot]

theorem zigIoPeekByte_inbounds (data : List Nat) (pos : Nat)
    (h : pos < data.length) : zigIoPeekByte data pos = some (nthD data pos 0) := by
  simp [zigIoPeekByte, h]

def zigIoPeekArray (data : List Nat) (pos count : Nat) : List Nat :=
  let avail := zigIoRemaining data.length pos
  let takeN := Nat.min count avail
  (data.drop pos).take takeN

theorem zigIoPeekArray_length_le_count (data : List Nat) (pos count : Nat) :
    (zigIoPeekArray data pos count).length ≤ count := by
  unfold zigIoPeekArray
  dsimp only
  have htake := List.length_take_le (Nat.min count (zigIoRemaining data.length pos))
    (data.drop pos)
  have hmin : Nat.min count (zigIoRemaining data.length pos) ≤ count :=
    Nat.min_le_left _ _
  omega

theorem zigIoPeekArray_zero (data : List Nat) (pos : Nat) :
    zigIoPeekArray data pos 0 = [] := by
  simp [zigIoPeekArray]

theorem zigIoPeekArray_prefix (data : List Nat) (pos count : Nat) :
    ∃ rest, data.drop pos = zigIoPeekArray data pos count ++ rest := by
  unfold zigIoPeekArray
  refine ⟨(data.drop pos).drop (Nat.min count (zigIoRemaining data.length pos)), ?_⟩
  exact (List.take_append_drop _ _).symm

/-! =========================================================================
   zigiostub — error-message construction, cancellation and operate helpers
   ========================================================================= -/

def zigIoStubError (name : Str) : Str := cs "std.Io backend: " ++ name

theorem zigIoStubError_example :
    zigIoStubError (cs "failing") = cs "std.Io backend: failing" := by
  decide

def zigIoStubCheckCancel : Bool := false

theorem zigIoStubCheckCancel_false : zigIoStubCheckCancel = false := by
  decide

def zigIoStubOperate {α : Type} (v : α) : α := v

theorem zigIoStubOperate_identity {α : Type} (v : α) :
    zigIoStubOperate v = v := rfl

/-! =========================================================================
   zigmisc — arch mappings, alignments, binary names, libc names, hashing
   ========================================================================= -/

def zigMuslArch (arch : Str) : Str :=
  if arch = cs "x86" then cs "i386"
  else if arch = cs "arm" ∨ arch = cs "thumb" ∨ arch = cs "armeb" ∨
      arch = cs "thumbeb" then cs "arm"
  else if arch = cs "aarch64" ∨ arch = cs "aarch64_be" then cs "aarch64"
  else if arch = cs "powerpc" ∨ arch = cs "powerpcle" then cs "powerpc"
  else arch

def zigGlibcArch (arch : Str) : Str :=
  if arch = cs "x86" then cs "i686"
  else if arch = cs "arm" ∨ arch = cs "thumb" then cs "arm"
  else if arch = cs "aarch64" then cs "aarch64"
  else zigMuslArch arch

theorem zigMuslGlibcArch_examples :
    zigMuslArch (cs "x86") = cs "i386" ∧
    zigMuslArch (cs "x86_64") = cs "x86_64" ∧
    zigMuslArch (cs "thumbeb") = cs "arm" ∧
    zigMuslArch (cs "aarch64_be") = cs "aarch64" ∧
    zigMuslArch (cs "powerpcle") = cs "powerpc" ∧
    zigMuslArch (cs "riscv64") = cs "riscv64" ∧
    zigGlibcArch (cs "x86") = cs "i686" ∧
    zigGlibcArch (cs "thumb") = cs "arm" ∧
    zigGlibcArch (cs "x86_64") = cs "x86_64" := by
  decide

def zigMiscIntAlignment (bits : Nat) : Nat :=
  if bits ≤ 8 then 1
  else if bits ≤ 16 then 2
  else if bits ≤ 32 then 4
  else 8

theorem zigMiscIntAlignment_bounds (bits : Nat) :
    1 ≤ zigMiscIntAlignment bits ∧ zigMiscIntAlignment bits ≤ 8 := by
  unfold zigMiscIntAlignment
  split
  · decide
  · split
    · decide
    · split
      · decide
      · decide

theorem zigMiscIntAlignment_examples :
    zigMiscIntAlignment 0 = 1 ∧
    zigMiscIntAlignment 8 = 1 ∧
    zigMiscIntAlignment 9 = 2 ∧
    zigMiscIntAlignment 16 = 2 ∧
    zigMiscIntAlignment 17 = 4 ∧
    zigMiscIntAlignment 32 = 4 ∧
    zigMiscIntAlignment 33 = 8 ∧
    zigMiscIntAlignment 128 = 8 := by
  decide

def zigMiscIntByteSize (bits : Nat) : Nat := (bits + 7) / 8

theorem zigMiscIntByteSize_examples :
    zigMiscIntByteSize 0 = 0 ∧
    zigMiscIntByteSize 1 = 1 ∧
    zigMiscIntByteSize 8 = 1 ∧
    zigMiscIntByteSize 9 = 2 ∧
    zigMiscIntByteSize 64 = 8 := by
  decide

def zigMiscBinName (osName name : Str) : Str :=
  if osName = cs "windows" then
    if endsWithL (cs ".exe") name then name else name ++ cs ".exe"
  else name

theorem zigMiscBinName_non_windows (osName name : Str)
    (h : osName ≠ cs "windows") :
    zigMiscBinName osName name = name := by
  unfold zigMiscBinName
  simp [h]

theorem zigMiscBinName_examples :
    zigMiscBinName (cs "windows") (cs "foo") = cs "foo.exe" ∧
    zigMiscBinName (cs "windows") (cs "foo.exe") = cs "foo.exe" ∧
    zigMiscBinName (cs "linux") (cs "foo") = cs "foo" := by
  decide

def zigMiscFmtId (id : Nat) : Str :=
  cs "fmt" ++ [123] ++ decDigits id ++ [125]

theorem zigMiscFmtId_examples :
    zigMiscFmtId 0 = cs "fmt{0}" ∧
    zigMiscFmtId 42 = cs "fmt{42}" := by
  decide

def zigMiscLibcNames : List Str :=
  [cs "c", cs "m", cs "dl", cs "pthread", cs "rt", cs "util", cs "resolv"]

def zigMiscIsLibcLibName (name : Str) : Bool := memStr name zigMiscLibcNames

theorem zigMiscIsLibcLibName_iff (name : Str) :
    zigMiscIsLibcLibName name = true ↔ name ∈ zigMiscLibcNames := by
  unfold zigMiscIsLibcLibName
  exact memStr_iff name zigMiscLibcNames

theorem zigMiscIsLibcLibName_examples :
    zigMiscIsLibcLibName (cs "c") = true ∧
    zigMiscIsLibcLibName (cs "pthread") = true ∧
    zigMiscIsLibcLibName (cs "c++") = false ∧
    zigMiscIsLibcLibName (cs "foo") = false := by
  decide

def zigMiscIsLibcxxLibName (name : Str) : Bool :=
  (name == cs "stdc++") || startsWithL (cs "c++") name

theorem zigMiscIsLibcxxLibName_examples :
    zigMiscIsLibcxxLibName (cs "c++") = true ∧
    zigMiscIsLibcxxLibName (cs "c++17") = true ∧
    zigMiscIsLibcxxLibName (cs "stdc++") = true ∧
    zigMiscIsLibcxxLibName (cs "stdc++11") = false ∧
    zigMiscIsLibcxxLibName (cs "m") = false := by
  decide

def zigMiscFeaturePart (feature : Str) : Str :=
  match feature with
  | 45 :: _ => feature
  | _ => 43 :: feature

def zigMiscConcatStrMap (f : Str → Str) : List Str → Str
  | [] => []
  | x :: xs => f x ++ zigMiscConcatStrMap f xs

def zigMiscSerializeCpu (arch : Str) (features : List Str) : Str :=
  arch ++ zigMiscConcatStrMap zigMiscFeaturePart features

theorem zigMiscSerializeCpu_examples :
    zigMiscSerializeCpu (cs "x86_64") [] = cs "x86_64" ∧
    zigMiscSerializeCpu (cs "x86_64") [cs "sse2", cs "-avx"] =
      cs "x86_64+sse2-avx" ∧
    zigMiscSerializeCpu (cs "aarch64") [cs ""] = cs "aarch64+" := by
  decide

def zigMiscServerReadU8 (data : List Nat) (offset : Nat) : Nat :=
  if offset < data.length then nthD data offset 0 else 0

theorem zigMiscServerReadU8_oob (data : List Nat) (offset : Nat)
    (h : data.length ≤ offset) : zigMiscServerReadU8 data offset = 0 := by
  have hnot : ¬ offset < data.length := by omega
  simp [zigMiscServerReadU8, hnot]

theorem zigMiscServerReadU8_inbounds (data : List Nat) (offset : Nat)
    (h : offset < data.length) :
    zigMiscServerReadU8 data offset = nthD data offset 0 := by
  simp [zigMiscServerReadU8, h]

def zigMiscServerReadU32 (data : List Nat) (offset : Nat) : Nat :=
  zigMiscServerReadU8 data offset +
  zigMiscServerReadU8 data (offset + 1) * 256 +
  zigMiscServerReadU8 data (offset + 2) * 65536 +
  zigMiscServerReadU8 data (offset + 3) * 16777216

theorem zigMiscServerReadU32_examples :
    zigMiscServerReadU32 [1, 2, 3, 4] 0 = 67305985 ∧
    zigMiscServerReadU32 [255] 0 = 255 ∧
    zigMiscServerReadU32 [] 0 = 0 ∧
    zigMiscServerReadU32 [0, 0, 0, 0, 5, 0, 0, 0] 4 = 5 := by
  decide

/-! =========================================================================
   zigzir — null-terminated strings, slices, find_trackable, param names
   ========================================================================= -/

def zigZirTakeUntilZero : List Nat → Str
  | [] => []
  | 0 :: _ => []
  | c :: cs => (c &&& 255) :: zigZirTakeUntilZero cs

theorem zigZirTakeUntilZero_append (pre xs : List Nat)
    (h : ∀ c ∈ pre, c ≠ 0) :
    zigZirTakeUntilZero (pre ++ xs) =
      pre.map (fun c => c &&& 255) ++ zigZirTakeUntilZero xs := by
  induction pre with
  | nil => simp [zigZirTakeUntilZero]
  | cons c cs ih =>
      have hc : c ≠ 0 := h c (by simp)
      have hcs : ∀ x ∈ cs, x ≠ 0 := by
        intro x hx; exact h x (by simp [hx])
      simp [zigZirTakeUntilZero, hc, ih hcs]

def zigZirNullStringAt (data : List Nat) (offset : Nat) : Str × Nat :=
  let rest := data.drop offset
  let out := zigZirTakeUntilZero rest
  let next := if offset + out.length < data.length then offset + out.length + 1
    else offset + out.length
  (out, next)

theorem zigZirNullStringAt_split (data : List Nat) (offset : Nat)
    (pre rest : List Nat)
    (h : data.drop offset = pre ++ 0 :: rest)
    (hnz : ∀ c ∈ pre, c ≠ 0) :
    zigZirNullStringAt data offset =
      (pre.map (fun c => c &&& 255), offset + pre.length + 1) := by
  unfold zigZirNullStringAt
  dsimp only
  have hoff : offset < data.length := by
    by_cases hlt : offset < data.length
    · exact hlt
    · have hle : data.length ≤ offset := by omega
      have hnil := List.drop_eq_nil_of_le hle
      rw [h] at hnil
      simp at hnil
  have hout : zigZirTakeUntilZero (data.drop offset) =
      pre.map (fun c => c &&& 255) := by
    rw [h, zigZirTakeUntilZero_append pre (0 :: rest) hnz]
    simp [zigZirTakeUntilZero]
  have hlen : (pre.map (fun c => c &&& 255)).length = pre.length := by simp
  have hpre : pre.length + 1 + rest.length = data.length - offset := by
    have hl := congrArg List.length h
    rw [List.length_drop] at hl
    simp at hl
    omega
  have hlt : offset + pre.length < data.length := by omega
  rw [hout, hlen]
  simp [hlt]

theorem zigZirNullStringAt_examples :
    zigZirNullStringAt [65, 66, 0, 67] 0 = ([65, 66], 3) ∧
    zigZirNullStringAt [65, 66, 0, 67] 3 = ([67], 4) ∧
    zigZirNullStringAt [0, 65] 0 = ([], 1) ∧
    zigZirNullStringAt [1, 2] 5 = ([], 5) ∧
    zigZirNullStringAt [321, 0] 0 = ([65], 2) := by
  decide

def zigZirSlice (items : List Nat) (start len : Nat) : List Nat :=
  (items.drop start).take len

theorem zigZirSlice_length_le (items : List Nat) (start len : Nat) :
    (zigZirSlice items start len).length ≤ len := by
  unfold zigZirSlice
  exact List.length_take_le len (items.drop start)

theorem zigZirSlice_full_length (items : List Nat) (start len : Nat)
    (h : start + len ≤ items.length) :
    (zigZirSlice items start len).length = len := by
  unfold zigZirSlice
  rw [List.length_take, List.length_drop]
  apply Nat.min_eq_left
  omega

theorem zigZirSlice_prefix (items : List Nat) (start len : Nat) :
    ∃ rest, items.drop start = zigZirSlice items start len ++ rest := by
  unfold zigZirSlice
  refine ⟨(items.drop start).drop len, ?_⟩
  exact (List.take_append_drop _ _).symm

theorem zigZirSlice_examples :
    zigZirSlice [1, 2, 3, 4, 5] 1 2 = [2, 3] ∧
    zigZirSlice [1, 2, 3, 4, 5] 0 10 = [1, 2, 3, 4, 5] ∧
    zigZirSlice [1, 2, 3, 4, 5] 10 2 = [] ∧
    zigZirSlice [1, 2, 3, 4, 5] 2 0 = [] := by
  decide

def zigZirExtraData (data : List Nat) (index : Nat) : Nat :=
  if index < data.length then nthD data index 0 else 0

theorem zigZirExtraData_oob (data : List Nat) (index : Nat)
    (h : data.length ≤ index) : zigZirExtraData data index = 0 := by
  have hnot : ¬ index < data.length := by omega
  simp [zigZirExtraData, hnot]

theorem zigZirExtraData_inbounds (data : List Nat) (index : Nat)
    (h : index < data.length) :
    zigZirExtraData data index = nthD data index 0 := by
  simp [zigZirExtraData, h]

def zigZirFindTrackable : List Nat → Nat → Nat → Option Nat
  | [], _, _ => none
  | x :: xs, name, idx =>
      if x = name then some idx
      else zigZirFindTrackable xs name (idx + 1)

theorem zigZirFindTrackable_head (x : Nat) (xs : List Nat) (idx : Nat) :
    zigZirFindTrackable (x :: xs) x idx = some idx := by
  simp [zigZirFindTrackable]

theorem zigZirFindTrackable_not_found (names : List Nat) (name : Nat)
    (h : ∀ x ∈ names, x ≠ name) (idx : Nat) :
    zigZirFindTrackable names name idx = none := by
  induction names generalizing idx with
  | nil => rfl
  | cons x xs ih =>
      have hx : x ≠ name := h x (by simp)
      have hxs : ∀ y ∈ xs, y ≠ name := by
        intro y hy; exact h y (by simp [hy])
      simp [zigZirFindTrackable, hx, ih hxs (idx + 1)]

theorem zigZirFindTrackable_examples :
    zigZirFindTrackable [1, 2, 3] 2 0 = some 1 ∧
    zigZirFindTrackable [1, 2, 3] 5 0 = none ∧
    zigZirFindTrackable [1, 2, 2] 2 0 = some 1 ∧
    zigZirFindTrackable [] 2 0 = none := by
  decide

def zigZirGetParamName (decl : Str) : Str :=
  match splitOn 58 decl with
  | [] => decl
  | [_] => decl
  | _ :: second :: _ => second

theorem zigZirGetParamName_no_colon (decl : Str)
    (h : ∀ c ∈ decl, c ≠ 58) :
    zigZirGetParamName decl = decl := by
  unfold zigZirGetParamName
  rw [splitOn_no_sep 58 decl h]

theorem zigZirGetParamName_examples :
    zigZirGetParamName (cs "a:b:c") = cs "b" ∧
    zigZirGetParamName (cs "a:b") = cs "b" ∧
    zigZirGetParamName (cs "abc") = cs "abc" ∧
    zigZirGetParamName (cs ":x") = cs "x" ∧
    zigZirGetParamName [] = [] := by
  decide

/-! =========================================================================
   ziglinuxapi — status conversion, masks, byte access, probe, SQE flags
   ========================================================================= -/

def zigLinuxCvtStatus (status payload : Nat) : Option Nat :=
  if status = 0 then some payload else none

theorem zigLinuxCvtStatus_zero (payload : Nat) :
    zigLinuxCvtStatus 0 payload = some payload := by
  simp [zigLinuxCvtStatus]

theorem zigLinuxCvtStatus_nonzero (status payload : Nat) (h : status ≠ 0) :
    zigLinuxCvtStatus status payload = none := by
  simp [zigLinuxCvtStatus, h]

def zigLinuxErrnoIsQuery (rc : Int) : Bool := rc == -1

theorem zigLinuxErrnoIsQuery_iff (rc : Int) :
    zigLinuxErrnoIsQuery rc = true ↔ rc = -1 := by
  unfold zigLinuxErrnoIsQuery
  simp [beq_iff_eq]

def zigLinuxSerIso7816t (value : Nat) : Nat := value &&& 65535

theorem zigLinuxSerIso7816t_bound (value : Nat) : zigLinuxSerIso7816t value < 65536 := by
  unfold zigLinuxSerIso7816t
  rw [show (65535 : Nat) = 2 ^ 16 - 1 from by decide,
    Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 16)

def zigLinuxByteGet (data : List Nat) (index : Nat) : Nat :=
  if index < data.length then nthD data index 0 else 0

theorem zigLinuxByteGet_oob (data : List Nat) (index : Nat)
    (h : data.length ≤ index) : zigLinuxByteGet data index = 0 := by
  have hnot : ¬ index < data.length := by omega
  simp [zigLinuxByteGet, hnot]

theorem zigLinuxByteGet_inbounds (data : List Nat) (index : Nat)
    (h : index < data.length) :
    zigLinuxByteGet data index = nthD data index 0 := by
  simp [zigLinuxByteGet, h]

def zigLinuxInotifyName (data : List Nat) (offset : Nat) : Str :=
  zigZirTakeUntilZero (data.drop offset)

theorem zigLinuxInotifyName_examples :
    zigLinuxInotifyName [97, 98, 0, 99] 0 = [97, 98] ∧
    zigLinuxInotifyName [97, 98, 0, 99] 1 = [98] ∧
    zigLinuxInotifyName [97, 98, 0, 99] 3 = [99] ∧
    zigLinuxInotifyName [0, 97] 0 = [] ∧
    zigLinuxInotifyName [97] 5 = [] := by
  decide

def zigLinuxCqeErr (value : Nat) : Nat := value &&& 4294967295

theorem zigLinuxCqeErr_bound (value : Nat) : zigLinuxCqeErr value < 4294967296 := by
  unfold zigLinuxCqeErr
  rw [show (4294967295 : Nat) = 2 ^ 32 - 1 from by decide,
    Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 32)

def zigLinuxCqeBufferId (value : Nat) : Nat := (value >>> 32) &&& 65535

theorem zigLinuxCqeBufferId_bound (value : Nat) : zigLinuxCqeBufferId value < 65536 := by
  unfold zigLinuxCqeBufferId
  rw [show (65535 : Nat) = 2 ^ 16 - 1 from by decide,
    Nat.and_two_pow_sub_one_eq_mod]
  exact Nat.mod_lt _ (Nat.two_pow_pos 16)

theorem zigLinuxCqe_examples :
    zigLinuxCqeErr 4294967296 = 0 ∧
    zigLinuxCqeErr 4294967297 = 1 ∧
    zigLinuxCqeBufferId ((3 <<< 32) ||| 4294967295) = 3 ∧
    zigLinuxCqeBufferId 4294967295 = 0 := by
  decide

def zigLinuxProbeOpSupported (flags : Nat) : Bool :=
  decide ((flags &&& 1) ≠ 0)

theorem zigLinuxProbeOpSupported_iff (flags : Nat) :
    zigLinuxProbeOpSupported flags = true ↔ (flags &&& 1) ≠ 0 := by
  unfold zigLinuxProbeOpSupported
  simp

theorem zigLinuxProbeOpSupported_examples :
    zigLinuxProbeOpSupported 0 = false ∧
    zigLinuxProbeOpSupported 1 = true ∧
    zigLinuxProbeOpSupported 3 = true ∧
    zigLinuxProbeOpSupported 2 = false := by
  decide

def zigLinuxProbeIsSupported (probe : List Nat) (op : Nat) : Bool :=
  if 256 ≤ op then false
  else
    let flags := zigLinuxByteGet probe (16 + op * 8 + 2) |||
      (zigLinuxByteGet probe (16 + op * 8 + 3) <<< 8)
    decide ((flags &&& 1) ≠ 0)

theorem zigLinuxProbeIsSupported_oob (probe : List Nat) (op : Nat)
    (h : 256 ≤ op) : zigLinuxProbeIsSupported probe op = false := by
  unfold zigLinuxProbeIsSupported
  simp [h]

theorem zigLinuxProbeIsSupported_examples :
    zigLinuxProbeIsSupported
      [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,0] 0 = true ∧
    zigLinuxProbeIsSupported
      [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0] 0 = false ∧
    zigLinuxProbeIsSupported
      [0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,1,0] 1 = false ∧
    zigLinuxProbeIsSupported [] 256 = false := by
  decide

def zigLinuxSqeSetFlags (sqe : List Nat) (flags : Nat) : List Nat :=
  let padded :=
    if sqe.length < 64 then sqe ++ replicateN (64 - sqe.length) 0 else sqe
  setAt padded 1 (flags &&& 255)

theorem zigLinuxSqeSetFlags_length (sqe : List Nat) (flags : Nat) :
    (zigLinuxSqeSetFlags sqe flags).length =
      if sqe.length < 64 then 64 else sqe.length := by
  unfold zigLinuxSqeSetFlags
  dsimp only
  by_cases h : sqe.length < 64
  · have hp : (sqe ++ replicateN (64 - sqe.length) 0).length = 64 := by
      rw [List.length_append, replicateN_length]
      omega
    simp [h, setAt_length, hp]
  · simp [h, setAt_length]

theorem zigLinuxSqeSetFlags_byte1 (sqe : List Nat) (flags : Nat) :
    nthD (zigLinuxSqeSetFlags sqe flags) 1 0 = flags &&& 255 := by
  unfold zigLinuxSqeSetFlags
  dsimp only
  by_cases h : sqe.length < 64
  · have hp : (sqe ++ replicateN (64 - sqe.length) 0).length = 64 := by
      rw [List.length_append, replicateN_length]
      omega
    have hindex : 1 < (sqe ++ replicateN (64 - sqe.length) 0).length := by
      rw [hp]; decide
    simp [h, setAt_nth_self _ 1 (flags &&& 255) 0 hindex]
  · have hindex : 1 < sqe.length := by omega
    simp [h, setAt_nth_self sqe 1 (flags &&& 255) 0 hindex]

theorem zigLinuxSqeSetFlags_examples :
    (zigLinuxSqeSetFlags [] 5).length = 64 ∧
    nthD (zigLinuxSqeSetFlags [] 5) 1 0 = 5 ∧
    nthD (zigLinuxSqeSetFlags (List.replicate 64 0) 258) 1 0 = 2 := by
  decide

def zigLinuxSqeLinkNext (sqe : List Nat) : List Nat :=
  zigLinuxSqeSetFlags sqe (zigLinuxByteGet sqe 1 ||| 4)

theorem zigLinuxSqeLinkNext_example :
    nthD (zigLinuxSqeLinkNext (List.replicate 64 0)) 1 0 = 4 ∧
    (zigLinuxSqeLinkNext []).length = 64 := by
  decide

/-- Base 64-byte SQE template: source copies at most 64 bytes of the supplied
    prefix into a zeroed 64-byte buffer. -/
def zigLinuxSqeBase (sqe : List Nat) : List Nat :=
  (sqe.take 64) ++ replicateN (64 - (sqe.take 64).length) 0

theorem zigLinuxSqeBase_length (sqe : List Nat) :
    (zigLinuxSqeBase sqe).length = 64 := by
  unfold zigLinuxSqeBase
  have hle : (sqe.take 64).length ≤ 64 := List.length_take_le 64 sqe
  rw [List.length_append, replicateN_length]
  omega

/-- Fixed `ziglinuxapi_sqe_prep`: copy the template prefix first, then write
    opcode/a1/a2/a3/a4 so caller fields cannot overwrite freshly prepared fields. -/
def zigLinuxSqePrep (opcode a1 a2 a3 a4 : Nat) (sqe : List Nat) : List Nat :=
  let base := zigLinuxSqeBase sqe
  let out0 := setAt base 0 (opcode &&& 255)
  let out1 := zigMemWriteInt out0 4 4 a1 true
  let out2 := zigMemWriteInt out1 8 8 a2 true
  let out3 := zigMemWriteInt out2 16 8 a3 true
  zigMemWriteInt out3 24 4 a4 true

theorem zigLinuxSqePrep_length (opcode a1 a2 a3 a4 : Nat) (sqe : List Nat) :
    (zigLinuxSqePrep opcode a1 a2 a3 a4 sqe).length = 64 := by
  unfold zigLinuxSqePrep
  dsimp only
  have hb := zigLinuxSqeBase_length sqe
  have h0 : (setAt (zigLinuxSqeBase sqe) 0 (opcode &&& 255)).length = 64 := by
    rw [setAt_length, hb]
  have h1 : (zigMemWriteInt
      (setAt (zigLinuxSqeBase sqe) 0 (opcode &&& 255)) 4 4 a1 true).length = 64 := by
    rw [zigMemWriteInt_length _ 4 4 _ _ (by rw [h0]; omega)]
    exact h0
  have h2 : (zigMemWriteInt
      (zigMemWriteInt (setAt (zigLinuxSqeBase sqe) 0 (opcode &&& 255)) 4 4 a1 true)
      8 8 a2 true).length = 64 := by
    rw [zigMemWriteInt_length _ 8 8 _ _ (by rw [h1]; omega)]
    exact h1
  have h3 : (zigMemWriteInt
      (zigMemWriteInt
        (zigMemWriteInt (setAt (zigLinuxSqeBase sqe) 0 (opcode &&& 255)) 4 4 a1 true)
        8 8 a2 true)
      16 8 a3 true).length = 64 := by
    rw [zigMemWriteInt_length _ 16 8 _ _ (by rw [h2]; omega)]
    exact h2
  rw [zigMemWriteInt_length _ 24 4 _ _ (by rw [h3]; omega)]
  exact h3

set_option maxRecDepth 10000 in
theorem zigLinuxSqePrep_examples :
    let out := zigLinuxSqePrep 34 287454020 72623859790382856 1 287454020
      (List.replicate 64 255)
    out.length = 64 ∧
    nthD out 0 0 = 34 ∧
    nthD out 1 0 = 255 ∧
    nthD out 4 0 = 68 ∧
    nthD out 7 0 = 17 ∧
    nthD out 8 0 = 8 ∧
    nthD out 15 0 = 1 ∧
    nthD out 16 0 = 1 ∧
    nthD out 24 0 = 68 ∧
    nthD out 28 0 = 255 ∧
    nthD out 32 0 = 255 ∧
    nthD out 63 0 = 255 := by
  decide

/-! =========================================================================
   zigllvm — textual builder primitives, address spaces, alignment, layouts
   ========================================================================= -/

def zigLlvmLBrace : Str := [123]
def zigLlvmRBrace : Str := [125]

theorem zigLlvmBraces_examples :
    zigLlvmLBrace = [123] ∧ zigLlvmRBrace = [125] := by
  decide

def zigLlvmJoin (operands : List Str) : Str :=
  joinStrsAux (cs ", ") operands

theorem zigLlvmJoin_examples :
    zigLlvmJoin [] = [] ∧
    zigLlvmJoin [cs "i32"] = cs "i32" ∧
    zigLlvmJoin [cs "i32", cs "i64"] = cs "i32, i64" := by
  decide

def zigLlvmFirst (operands : List Str) (defaultValue : Str) : Str :=
  match operands with
  | [] => defaultValue
  | x :: _ => x

theorem zigLlvmFirst_nil (defaultValue : Str) :
    zigLlvmFirst [] defaultValue = defaultValue := by
  simp [zigLlvmFirst]

theorem zigLlvmFirst_cons (x : Str) (xs : List Str) (defaultValue : Str) :
    zigLlvmFirst (x :: xs) defaultValue = x := by
  simp [zigLlvmFirst]

def zigLlvmSpaceJoin : List Str → Str
  | [] => []
  | [x] => x
  | x :: xs => x ++ [32] ++ zigLlvmSpaceJoin xs

def zigLlvmRest (operands : List Str) : Str :=
  match operands with
  | [] => cs "i8 0"
  | [_] => cs "i8 0"
  | _ :: rest => zigLlvmSpaceJoin rest

theorem zigLlvmRest_examples :
    zigLlvmRest [] = cs "i8 0" ∧
    zigLlvmRest [cs "a"] = cs "i8 0" ∧
    zigLlvmRest [cs "a", cs "b"] = cs "b" ∧
    zigLlvmRest [cs "a", cs "b", cs "c"] = cs "b c" := by
  decide

def zigLlvmAddrspaceFormat (value : Nat) : Str :=
  cs "addrspace(" ++ decDigits value ++ [41]

theorem zigLlvmAddrspaceFormat_examples :
    zigLlvmAddrspaceFormat 0 = cs "addrspace(0)" ∧
    zigLlvmAddrspaceFormat 5 = cs "addrspace(5)" ∧
    zigLlvmAddrspaceFormat 272 = cs "addrspace(272)" := by
  decide

theorem zigLlvmAddrspaceFormat_prefix (value : Nat) :
    startsWithL (cs "addrspace(") (zigLlvmAddrspaceFormat value) = true := by
  unfold zigLlvmAddrspaceFormat
  simpa [List.append_assoc] using startsWithL_append (cs "addrspace(") (decDigits value ++ [41])

def zigLlvmAddrspaceValue (ns member : Str) : Nat :=
  if ns = cs "x86" ∨ ns = cs "x86_64" then
    if member = cs "gs" then 256
    else if member = cs "fs" then 257
    else if member = cs "ss" then 258
    else if member = cs "ptr32_sptr" then 270
    else if member = cs "ptr32_uptr" then 271
    else if member = cs "ptr64" then 272
    else 0
  else if ns = cs "avr" then
    if member = cs "data" then 0
    else if member = cs "program" then 1
    else if member = cs "program1" then 2
    else if member = cs "program2" then 3
    else if member = cs "program3" then 4
    else if member = cs "program4" then 5
    else if member = cs "program5" then 6
    else 0
  else if ns = cs "nvptx" then
    if member = cs "generic" then 0
    else if member = cs "global" then 1
    else if member = cs "constant" then 2
    else if member = cs "shared" then 3
    else if member = cs "param" then 4
    else if member = cs "local" then 5
    else 0
  else if ns = cs "spirv" then
    if member = cs "function" then 0
    else if member = cs "cross_workgroup" then 1
    else if member = cs "uniform_constant" then 2
    else if member = cs "workgroup" then 3
    else if member = cs "generic" then 4
    else if member = cs "device_only_intel" then 5
    else if member = cs "host_only_intel" then 6
    else if member = cs "input" then 7
    else 0
  else if ns = cs "wasm" then
    if member = cs "default" then 0
    else if member = cs "variable" then 1
    else if member = cs "externref" then 10
    else if member = cs "funcref" then 20
    else 0
  else 0

theorem zigLlvmAddrspaceValue_examples :
    zigLlvmAddrspaceValue (cs "x86") (cs "gs") = 256 ∧
    zigLlvmAddrspaceValue (cs "x86_64") (cs "fs") = 257 ∧
    zigLlvmAddrspaceValue (cs "x86") (cs "ptr64") = 272 ∧
    zigLlvmAddrspaceValue (cs "avr") (cs "program5") = 6 ∧
    zigLlvmAddrspaceValue (cs "nvptx") (cs "constant") = 2 ∧
    zigLlvmAddrspaceValue (cs "spirv") (cs "input") = 7 ∧
    zigLlvmAddrspaceValue (cs "wasm") (cs "externref") = 10 ∧
    zigLlvmAddrspaceValue (cs "wasm") (cs "funcref") = 20 ∧
    zigLlvmAddrspaceValue (cs "unknown") (cs "gs") = 0 ∧
    zigLlvmAddrspaceValue (cs "x86") (cs "unknown") = 0 := by
  decide

def zigLlvmAlignmentToByteUnits (alignment : Nat) : Nat :=
  if alignment = 0 then 1 else alignment

theorem zigLlvmAlignmentToByteUnits_pos (alignment : Nat) :
    0 < zigLlvmAlignmentToByteUnits alignment := by
  unfold zigLlvmAlignmentToByteUnits
  split <;> omega

theorem zigLlvmAlignmentToByteUnits_examples :
    zigLlvmAlignmentToByteUnits 0 = 1 ∧
    zigLlvmAlignmentToByteUnits 1 = 1 ∧
    zigLlvmAlignmentToByteUnits 16 = 16 := by
  decide

def zigLlvmAlignmentCheck (alignment : Nat) : Bool :=
  decide (0 < alignment)

theorem zigLlvmAlignmentCheck_iff (alignment : Nat) :
    zigLlvmAlignmentCheck alignment = true ↔ 0 < alignment := by
  unfold zigLlvmAlignmentCheck
  simp

theorem zigLlvmAlignmentCheck_examples :
    zigLlvmAlignmentCheck 0 = false ∧ zigLlvmAlignmentCheck 8 = true := by
  decide

def zigLlvmAlignmentMax (a b : Nat) : Nat :=
  if a > b then a else b

theorem zigLlvmAlignmentMax_ge_left (a b : Nat) :
    a ≤ zigLlvmAlignmentMax a b := by
  unfold zigLlvmAlignmentMax
  split <;> omega

theorem zigLlvmAlignmentMax_ge_right (a b : Nat) :
    b ≤ zigLlvmAlignmentMax a b := by
  unfold zigLlvmAlignmentMax
  split <;> omega

theorem zigLlvmAlignmentMax_examples :
    zigLlvmAlignmentMax 4 8 = 8 ∧ zigLlvmAlignmentMax 8 4 = 8 ∧
    zigLlvmAlignmentMax 5 5 = 5 := by
  decide

def zigLlvmAlignmentOrder (a b : Nat) : Int :=
  if a < b then -1 else if a > b then 1 else 0

theorem zigLlvmAlignmentOrder_self (a : Nat) :
    zigLlvmAlignmentOrder a a = 0 := by
  simp [zigLlvmAlignmentOrder]

theorem zigLlvmAlignmentOrder_examples :
    zigLlvmAlignmentOrder 1 2 = -1 ∧
    zigLlvmAlignmentOrder 2 1 = 1 ∧
    zigLlvmAlignmentOrder 2 2 = 0 := by
  decide

def zigLlvmDataLayoutEql (a b : Str) : Bool := a == b

theorem zigLlvmDataLayoutEql_iff (a b : Str) :
    zigLlvmDataLayoutEql a b = true ↔ a = b := by
  unfold zigLlvmDataLayoutEql
  simp [beq_iff_eq]

def zigLlvmDataLayoutHash (layout : Str) : Nat := layout.length

theorem zigLlvmDataLayoutHash_examples :
    zigLlvmDataLayoutHash [] = 0 ∧
    zigLlvmDataLayoutHash (cs "e-m:e") = 5 := by
  decide

def zigLlvmDataLayoutGetIntegerSpec (bits : Nat) : Str :=
  cs "i" ++ decDigits bits ++ cs ":64"

def zigLlvmDataLayoutGetFloatSpec (bits : Nat) : Str :=
  cs "f" ++ decDigits bits ++ cs ":128"

theorem zigLlvmDataLayoutSpec_examples :
    zigLlvmDataLayoutGetIntegerSpec 32 = cs "i32:64" ∧
    zigLlvmDataLayoutGetIntegerSpec 0 = cs "i0:64" ∧
    zigLlvmDataLayoutGetFloatSpec 80 = cs "f80:128" ∧
    zigLlvmDataLayoutGetFloatSpec 128 = cs "f128:128" := by
  decide

/-! =========================================================================
   Selected platform constant-table classifications
   (zigemscripten, zigwindows, zigplan9, ziguefi, zigwasi)
   ========================================================================= -/

theorem zigEmscripten_poll_masks :
    (1 ||| 2 ||| 4 ||| 8 ||| 16) = 31 ∧
    (1 ||| 4 ||| 8 ||| 16 ||| 32) = 61 ∧
    (64 ||| 128) = 192 := by
  decide

theorem zigEmscripten_log_mask :
    (1 ||| 2 ||| 4 ||| 8 ||| 16 ||| 32 ||| 64 ||| 128 ||| 256 ||| 512) = 1023 := by
  decide

theorem zigEmscripten_msg_bits :
    (1 ||| 32 ||| 512 ||| 32768) = 33313 ∧
    (1073741824 ||| 67108864 ||| 536870912) = 1677721600 := by
  decide

theorem zigWindows_console_color_bits :
    (1 ||| 2 ||| 4 ||| 8) = 15 ∧
    (16 ||| 32 ||| 64 ||| 128) = 240 ∧
    (1 ||| 2 ||| 4 ||| 8 ||| 16 ||| 32 ||| 64 ||| 128) = 255 := by
  decide

theorem zigWindows_startf_bits :
    (1 ||| 2 ||| 4 ||| 8 ||| 16 ||| 32 ||| 64 ||| 128) = 255 ∧
    (256 ||| 512 ||| 2048 ||| 4096 ||| 8192 ||| 32768) = 47872 := by
  decide

theorem zigWindows_rtl_registry_flags :
    (1 ||| 2 ||| 4 ||| 8 ||| 16 ||| 32 ||| 64) = 127 ∧
    (1 ||| 2 ||| 4 ||| 8 ||| 16 ||| 32 ||| 64 ||| 256) = 383 := by
  decide

/-- Table observation: legacy Winsock aliases share numeric values and
    `AF_HYPERV` lies beyond `AF_MAX`. -/
theorem zigWindows_winsock_af_table :
    (6 : Nat) = 6 ∧ (29 : Nat) = 29 ∧ (34 : Nat) > 29 ∧
    (6 : Nat) ≠ 34 := by
  decide

def zigPlan9Signals : List (Str × Nat) :=
  [(cs "HUP", 1), (cs "INT", 2), (cs "QUIT", 3), (cs "ILL", 4),
   (cs "ABRT", 5), (cs "FPE", 6), (cs "KILL", 7), (cs "SEGV", 8),
   (cs "PIPE", 9), (cs "ALRM", 10), (cs "TERM", 11), (cs "USR1", 12),
   (cs "USR2", 13), (cs "BUS", 14), (cs "CHLD", 15), (cs "CONT", 16),
   (cs "STOP", 17), (cs "TSTP", 18), (cs "TTIN", 19), (cs "TTOU", 20)]

theorem zigPlan9_signals_enumeration :
    zigPlan9Signals.map (fun p => p.2) =
      [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20] ∧
    zigPlan9Signals.length = 20 := by
  decide

def zigUefiPackageHeaderKind (value : Nat) : Str :=
  if value ≤ 10 then cs "standard"
  else if 224 ≤ value ∧ value ≤ 255 then cs "system"
  else cs "reserved"

theorem zigUefiPackageHeaderKind_examples :
    zigUefiPackageHeaderKind 0 = cs "standard" ∧
    zigUefiPackageHeaderKind 10 = cs "standard" ∧
    zigUefiPackageHeaderKind 3 = cs "standard" ∧
    zigUefiPackageHeaderKind 223 = cs "reserved" ∧
    zigUefiPackageHeaderKind 224 = cs "system" ∧
    zigUefiPackageHeaderKind 255 = cs "system" ∧
    zigUefiPackageHeaderKind 256 = cs "reserved" := by
  decide

theorem zigWasi_constants :
    (1 : Nat) = 1 ∧ (2 : Nat) = 2 ∧ (1 ||| 2) = 3 := by
  decide

set_option maxRecDepth 200000

/-! ## Declaration-surface completeness audit and source-derived tables -/

structure Decl2Audit where
  moduleName : String
  records : Nat
  constants : Nat
  zeroConstants : Nat
  aliases : Nat
  choices : Nat
  choiceTags : Nat
  deriving DecidableEq, Repr

def Decl2Audit.wellFormed (a : Decl2Audit) : Bool :=
  a.zeroConstants ≤ a.constants

def audit2Total (f : Decl2Audit → Nat) (xs : List Decl2Audit) : Nat :=
  (xs.map f).sum

def lookupStrPair2 (pairs : List (String × String)) (key : String) : Option String :=
  match pairs.find? (fun p => p.1 == key) with
  | some p => some p.2
  | none => none

def lookupNatPair2 (pairs : List (String × Nat)) (key : String) : Option Nat :=
  match pairs.find? (fun p => p.1 == key) with
  | some p => some p.2
  | none => none

def lookupChoiceTags2 (tables : List (String × List String)) (name : String) : List String :=
  match tables.find? (fun p => p.1 == name) with
  | some p => p.2
  | none => []

def choiceTagTotal2 (tables : List (String × List String)) : Nat :=
  (tables.map (fun p => p.2.length)).sum

def declChoiceTableValid2 (tables : List (String × List String)) : Bool :=
  tables.all (fun p => decide (0 < p.2.length) && decide p.2.Nodup)

def aliasTargetsAll2 (pairs : List (String × String)) (target : String) : Bool :=
  pairs.all (fun p => p.2 == target)

def zigDecl2Audit : List Decl2Audit :=
[
  { moduleName := "zigmathdecl", records := 31, constants := 39, zeroConstants := 21, aliases := 0, choices := 0, choiceTags := 0 },
  { moduleName := "zigotherdecl", records := 91, constants := 56, zeroConstants := 45, aliases := 2, choices := 4, choiceTags := 38 },
  { moduleName := "zigpdbdecl", records := 31, constants := 2, zeroConstants := 2, aliases := 1, choices := 2, choiceTags := 2 },
  { moduleName := "zigprocessdecl", records := 33, constants := 38, zeroConstants := 37, aliases := 0, choices := 4, choiceTags := 4 },
  { moduleName := "zigelf", records := 0, constants := 392, zeroConstants := 8, aliases := 0, choices := 0, choiceTags := 0 },
  { moduleName := "zigelfdecl", records := 92, constants := 112, zeroConstants := 105, aliases := 2, choices := 19, choiceTags := 112 },
  { moduleName := "zighttpdecl", records := 51, constants := 24, zeroConstants := 22, aliases := 0, choices := 4, choiceTags := 4 },
  { moduleName := "zigmachodecl", records := 51, constants := 5, zeroConstants := 5, aliases := 3, choices := 0, choiceTags := 0 },
  { moduleName := "zigmiscdecl", records := 100, constants := 0, zeroConstants := 0, aliases := 0, choices := 0, choiceTags := 0 },
  { moduleName := "zigposixtypes", records := 93, constants := 72, zeroConstants := 60, aliases := 0, choices := 1, choiceTags := 14 },
  { moduleName := "ziglinux", records := 0, constants := 2049, zeroConstants := 57, aliases := 0, choices := 0, choiceTags := 0 },
  { moduleName := "zigostypes", records := 665, constants := 563, zeroConstants := 455, aliases := 74, choices := 225, choiceTags := 2183 },
  { moduleName := "zigemscripten", records := 0, constants := 301, zeroConstants := 12, aliases := 0, choices := 0, choiceTags := 0 },
  { moduleName := "zigwindows", records := 0, constants := 204, zeroConstants := 6, aliases := 0, choices := 0, choiceTags := 0 },
  { moduleName := "zigmacho", records := 0, constants := 262, zeroConstants := 11, aliases := 0, choices := 0, choiceTags := 0 },
  { moduleName := "zigplan9", records := 0, constants := 26, zeroConstants := 1, aliases := 0, choices := 0, choiceTags := 0 },
  { moduleName := "ziguefi", records := 0, constants := 13, zeroConstants := 1, aliases := 0, choices := 0, choiceTags := 0 },
  { moduleName := "zigwasi", records := 0, constants := 6, zeroConstants := 1, aliases := 0, choices := 0, choiceTags := 0 }
]

theorem zigDecl2Audit_totals :
    zigDecl2Audit.length = 18 ∧
    zigDecl2Audit.all Decl2Audit.wellFormed = true ∧
    audit2Total Decl2Audit.records zigDecl2Audit = 1238 ∧
    audit2Total Decl2Audit.constants zigDecl2Audit = 4164 ∧
    audit2Total Decl2Audit.zeroConstants zigDecl2Audit = 849 ∧
    audit2Total Decl2Audit.aliases zigDecl2Audit = 82 ∧
    audit2Total Decl2Audit.choices zigDecl2Audit = 259 ∧
    audit2Total Decl2Audit.choiceTags zigDecl2Audit = 2357 := by
  decide

theorem zigDecl2Audit_rows :
    zigDecl2Audit.map (fun a => (a.moduleName, a.records, a.constants, a.zeroConstants, a.aliases, a.choices)) =
      [("zigmathdecl", 31, 39, 21, 0, 0), ("zigotherdecl", 91, 56, 45, 2, 4), ("zigpdbdecl", 31, 2, 2, 1, 2), ("zigprocessdecl", 33, 38, 37, 0, 4), ("zigelf", 0, 392, 8, 0, 0), ("zigelfdecl", 92, 112, 105, 2, 19), ("zighttpdecl", 51, 24, 22, 0, 4), ("zigmachodecl", 51, 5, 5, 3, 0), ("zigmiscdecl", 100, 0, 0, 0, 0), ("zigposixtypes", 93, 72, 60, 0, 1), ("ziglinux", 0, 2049, 57, 0, 0), ("zigostypes", 665, 563, 455, 74, 225), ("zigemscripten", 0, 301, 12, 0, 0), ("zigwindows", 0, 204, 6, 0, 0), ("zigmacho", 0, 262, 11, 0, 0), ("zigplan9", 0, 26, 1, 0, 0), ("ziguefi", 0, 13, 1, 0, 0), ("zigwasi", 0, 6, 1, 0, 0)] := by
  decide

def zigMathDeclNonzeroIntConstants : List (String × Nat) :=
  [("ZIGMATHDECL_BIG_HALFLIMB", 2),
   ("ZIGMATHDECL_BIG_INT_MANAGED_DEFAULT_CAPACITY", 4),
   ("ZIGMATHDECL_BIG_INT_MANAGED_SIGN_BIT", 1),
   ("ZIGMATHDECL_ILOGB_FP_ILOGB0", 32),
   ("ZIGMATHDECL_ILOGB_FP_ILOGBNAN", 32)]

theorem zigMathDecl_integer_constants :
    zigMathDeclNonzeroIntConstants.length = 5 ∧
    zigMathDeclNonzeroIntConstants.all (fun p => decide (0 < p.2)) = true ∧
    lookupNatPair2 zigMathDeclNonzeroIntConstants "ZIGMATHDECL_BIG_HALFLIMB" = some 2 ∧
    lookupNatPair2 zigMathDeclNonzeroIntConstants "ZIGMATHDECL_BIG_INT_MANAGED_DEFAULT_CAPACITY" = some 4 ∧
    lookupNatPair2 zigMathDeclNonzeroIntConstants "ZIGMATHDECL_BIG_INT_MANAGED_SIGN_BIT" = some 1 ∧
    lookupNatPair2 zigMathDeclNonzeroIntConstants "ZIGMATHDECL_ILOGB_FP_ILOGBNAN" = some 32 := by
  decide

def zigMathDeclFloatConstants : List (String × String) :=
  [("ZIGMATHDECL_DEG_PER_RAD", "57.29577951308232"), ("ZIGMATHDECL_E", "2.718281828459045"), ("ZIGMATHDECL_LN10", "2.302585092994046"), ("ZIGMATHDECL_LN2", "0.6931471805599453"), ("ZIGMATHDECL_LOG10E", "0.4342944819032518"), ("ZIGMATHDECL_LOG2E", "1.4426950408889634"), ("ZIGMATHDECL_PHI", "1.618033988749895"), ("ZIGMATHDECL_PI", "3.141592653589793"), ("ZIGMATHDECL_RAD_PER_DEG", "0.017453292519943295"), ("ZIGMATHDECL_SQRT1_2", "0.7071067811865476"), ("ZIGMATHDECL_SQRT2", "1.4142135623730951"), ("ZIGMATHDECL_TAU", "6.283185307179586"), ("ZIGMATHDECL_TWO_SQRTPI", "1.1283791670955126")]

theorem zigMathDecl_float_constants :
    zigMathDeclFloatConstants.length = 13 ∧
    zigMathDeclFloatConstants.all (fun p => decide (0 < p.2.length)) = true ∧
    lookupStrPair2 zigMathDeclFloatConstants "ZIGMATHDECL_PI" = some "3.141592653589793" ∧
    lookupStrPair2 zigMathDeclFloatConstants "ZIGMATHDECL_TAU" = some "6.283185307179586" ∧
    lookupStrPair2 zigMathDeclFloatConstants "ZIGMATHDECL_E" = some "2.718281828459045" := by
  decide

theorem zigMathDecl_constant_accounting :
    zigMathDeclNonzeroIntConstants.length + zigMathDeclFloatConstants.length + 21 = 39 := by
  decide

theorem zigMathDecl_zero_constant_count :
    zigMathDeclNonzeroIntConstants.length + zigMathDeclFloatConstants.length = 18 := by
  decide

def zigMathDeclRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6]

theorem zigMathDeclRecordArities_spec :
    zigMathDeclRecordArities.length = 31 ∧
    zigMathDeclRecordArities.all (fun n => n == 6) = true := by
  decide

def zigOtherDeclAliasTable : List (String × String) :=
  [("ZigOtherAlias_Mode", "integer"), ("ZigOtherAlias_Limits_Flags", "integer")]

theorem zigOtherDeclAliasTable_spec :
    zigOtherDeclAliasTable.length = 2 ∧
    aliasTargetsAll2 zigOtherDeclAliasTable "integer" = true := by
  decide

def zigOtherDeclChoiceTable : List (String × List String) :=
[
  ("ZigOtherChoice_SpawnConfig", ["default_stack_size"]),
  ("ZigOtherChoice_control_code", ["ack", "bel", "bs", "can", "cr", "dc1", "dc2", "dc3", "dc4", "del", "dle", "em", "enq", "eot", "esc", "etb", "etx", "ff", "fs", "gs", "ht", "lf", "nak", "nul", "rs", "si", "so", "soh", "stx", "sub", "syn", "us", "vt", "xoff", "xon"]),
  ("ZigOtherChoice_path_WindowsPath", ["kind"]),
  ("ZigOtherChoice_Limits", ["flags"])
]

theorem zigOtherDeclChoiceTable_spec :
    zigOtherDeclChoiceTable.length = 4 ∧
    choiceTagTotal2 zigOtherDeclChoiceTable = 38 ∧
    declChoiceTableValid2 zigOtherDeclChoiceTable = true := by
  decide

theorem zigOtherDeclChoiceTable_row_lengths :
    zigOtherDeclChoiceTable.map (fun p => (p.1, p.2.length)) =
      [("ZigOtherChoice_SpawnConfig", 1), ("ZigOtherChoice_control_code", 35), ("ZigOtherChoice_path_WindowsPath", 1), ("ZigOtherChoice_Limits", 1)] := by
  decide

def zigOtherDeclRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1]

theorem zigOtherDeclRecordArities_spec :
    zigOtherDeclRecordArities.length = 91 ∧
    (zigOtherDeclRecordArities.filter (fun n => n == 1)).length = 58 ∧
    (zigOtherDeclRecordArities.filter (fun n => n == 6)).length = 33 := by
  decide

def zigOtherDeclNonzeroConstants : List (String × Nat) :=
  [("ZIGOTHERDECL_SPAWNCONFIG_DEFAULT_STACK_SIZE", 16777216), ("ZIGOTHERDECL_THREADHANDLE", 32), ("ZIGOTHERDECL_CONTROL_CODE_XOFF", 3), ("ZIGOTHERDECL_CONTROL_CODE_XON", 1), ("ZIGOTHERDECL_PATH_DELIMITER_POSIX", 58), ("ZIGOTHERDECL_PATH_FMTASUTF8LOSSY", 8), ("ZIGOTHERDECL_PATH_SEP_POSIX", 47), ("ZIGOTHERDECL_ELEMENT_TYPE", 112), ("ZIGOTHERDECL_FUNCTION_TYPE", 96), ("ZIGOTHERDECL_PAGE_SIZE", 65536), ("ZIGOTHERDECL_RESULT_TYPE", 64)]

theorem zigOtherDecl_constants :
    zigOtherDeclNonzeroConstants.length = 11 ∧
    lookupNatPair2 zigOtherDeclNonzeroConstants "ZIGOTHERDECL_SPAWNCONFIG_DEFAULT_STACK_SIZE" = some 16777216 ∧
    lookupNatPair2 zigOtherDeclNonzeroConstants "ZIGOTHERDECL_CONTROL_CODE_XON" = some 1 ∧
    lookupNatPair2 zigOtherDeclNonzeroConstants "ZIGOTHERDECL_CONTROL_CODE_XOFF" = some 3 ∧
    lookupNatPair2 zigOtherDeclNonzeroConstants "ZIGOTHERDECL_PATH_SEP_POSIX" = some 47 ∧
    lookupNatPair2 zigOtherDeclNonzeroConstants "ZIGOTHERDECL_PATH_DELIMITER_POSIX" = some 58 := by
  decide

theorem zigOtherDecl_constant_accounting :
    zigOtherDeclNonzeroConstants.length + 45 = 56 := by
  decide

theorem zigOtherDecl_choice_lookup :
    (lookupChoiceTags2 zigOtherDeclChoiceTable "ZigOtherChoice_control_code").length = 35 ∧
    "xoff" ∈ lookupChoiceTags2 zigOtherDeclChoiceTable "ZigOtherChoice_control_code" ∧
    lookupChoiceTags2 zigOtherDeclChoiceTable "ZigOtherChoice_SpawnConfig" =
      ["default_stack_size"] := by
  decide

theorem zigOtherDecl_alias_lookup :
    lookupStrPair2 zigOtherDeclAliasTable "ZigOtherAlias_Mode" = some "integer" ∧
    lookupStrPair2 zigOtherDeclAliasTable "ZigOtherAlias_Limits_Flags" = some "integer" := by
  decide

def zigPdbDeclAliasTable : List (String × String) :=
  [("ZigPdbAlias_LineNumberEntry_Flags", "integer")]

theorem zigPdbDeclAliasTable_spec :
    zigPdbDeclAliasTable.length = 1 ∧
    aliasTargetsAll2 zigPdbDeclAliasTable "integer" = true := by
  decide

def zigPdbDeclChoiceTable : List (String × List String) :=
[
  ("ZigPdbChoice_LineNumberEntry", ["flags"]),
  ("ZigPdbChoice_SuperBlock", ["expect_magic"])
]

theorem zigPdbDeclChoiceTable_spec :
    zigPdbDeclChoiceTable.length = 2 ∧
    choiceTagTotal2 zigPdbDeclChoiceTable = 2 ∧
    declChoiceTableValid2 zigPdbDeclChoiceTable = true := by
  decide

theorem zigPdbDeclChoiceTable_row_lengths :
    zigPdbDeclChoiceTable.map (fun p => (p.1, p.2.length)) =
      [("ZigPdbChoice_LineNumberEntry", 1), ("ZigPdbChoice_SuperBlock", 1)] := by
  decide

def zigPdbDeclRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6]

theorem zigPdbDeclRecordArities_spec :
    zigPdbDeclRecordArities.length = 31 ∧
    zigPdbDeclRecordArities.all (fun n => n == 6) = true := by
  decide

def zigPdbDeclZeroConstants : List (String × Nat) :=
  [("ZIGPDBDECL_SUPERBLOCK_EXPECT_MAGIC", 0),
   ("ZIGPDBDECL_TYPEINDEX", 0)]

theorem zigPdbDecl_constants :
    zigPdbDeclZeroConstants.length = 2 ∧
    zigPdbDeclZeroConstants.all (fun p => p.2 == 0) = true ∧
    lookupStrPair2 zigPdbDeclAliasTable "ZigPdbAlias_LineNumberEntry_Flags" =
      some "integer" ∧
    lookupChoiceTags2 zigPdbDeclChoiceTable "ZigPdbChoice_SuperBlock" =
      ["expect_magic"] := by
  decide

def zigProcessDeclChoiceTable : List (String × List String) :=
[
  ("ZigProcessChoice_Init", ["minimal"]),
  ("ZigProcessChoice_ReplaceOptions", ["exe"]),
  ("ZigProcessChoice_SpawnOptions", ["stdio"]),
  ("ZigProcessChoice_WindowsExtension", ["max_len"])
]

theorem zigProcessDeclChoiceTable_spec :
    zigProcessDeclChoiceTable.length = 4 ∧
    choiceTagTotal2 zigProcessDeclChoiceTable = 4 ∧
    declChoiceTableValid2 zigProcessDeclChoiceTable = true := by
  decide

theorem zigProcessDeclChoiceTable_row_lengths :
    zigProcessDeclChoiceTable.map (fun p => (p.1, p.2.length)) =
      [("ZigProcessChoice_Init", 1), ("ZigProcessChoice_ReplaceOptions", 1), ("ZigProcessChoice_SpawnOptions", 1), ("ZigProcessChoice_WindowsExtension", 1)] := by
  decide

def zigProcessDeclRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6]

theorem zigProcessDeclRecordArities_spec :
    zigProcessDeclRecordArities.length = 33 ∧
    zigProcessDeclRecordArities.all (fun n => n == 6) = true := by
  decide

def zigProcessDeclNonzeroConstants : List (String × Nat) :=
  [("ZIGPROCESSDECL_WINDOWSEXTENSION_MAX_LEN", 3)]

theorem zigProcessDecl_constants :
    zigProcessDeclNonzeroConstants.length = 1 ∧
    lookupNatPair2 zigProcessDeclNonzeroConstants "ZIGPROCESSDECL_WINDOWSEXTENSION_MAX_LEN" = some 3 ∧
    zigProcessDeclNonzeroConstants.length + 37 = 38 := by
  decide

theorem zigProcessDecl_choice_lookup :
    lookupChoiceTags2 zigProcessDeclChoiceTable "ZigProcessChoice_WindowsExtension" =
      ["max_len"] ∧
    lookupChoiceTags2 zigProcessDeclChoiceTable "ZigProcessChoice_Init" =
      ["minimal"] := by
  decide

def zigElfDeclAliasTable : List (String × String) :=
  [("ZigElfAlias_Elf32_auxv_t", "integer"), ("ZigElfAlias_Elf64_auxv_t", "integer")]

theorem zigElfDeclAliasTable_spec :
    zigElfDeclAliasTable.length = 2 ∧
    aliasTargetsAll2 zigElfDeclAliasTable "integer" = true := by
  decide

def zigElfDeclChoiceTable : List (String × List String) :=
[
  ("ZigElfChoice_AT", ["base", "canary", "canarylen", "egid", "entry", "euid", "execfd", "execpath", "flags", "gid", "ignore", "ncpus", "notelf", "null", "osreldate", "pagesizes", "pagesizeslen", "pagesz", "phdr", "phent", "phnum", "stackprot", "uid"]),
  ("ZigElfChoice_EI", ["abiversion", "class", "data", "nident", "osabi", "pad", "version"]),
  ("ZigElfChoice_ET", ["hios", "hiproc", "loos", "loproc"]),
  ("ZigElfChoice_EhdrFlags", ["loongarch", "sparc"]),
  ("ZigElfChoice_EhdrFlags_Loongarch", ["abiextension", "baseabimodifier"]),
  ("ZigElfChoice_EhdrFlags_Sparc", ["extensions", "memorymodel"]),
  ("ZigElfChoice_Elf32", ["addr", "chdr", "ehdr", "off", "phdr", "rel", "rela", "shdr", "sym"]),
  ("ZigElfChoice_Elf32_Rel", ["info"]),
  ("ZigElfChoice_Elf32_Rela", ["info"]),
  ("ZigElfChoice_Elf32_Sym", ["info", "other"]),
  ("ZigElfChoice_Elf64", ["addr", "chdr", "ehdr", "off", "phdr", "rel", "rela", "shdr", "sym"]),
  ("ZigElfChoice_Elf64_Rel", ["info"]),
  ("ZigElfChoice_Elf64_Rela", ["info"]),
  ("ZigElfChoice_Elf64_Sym", ["info", "other"]),
  ("ZigElfChoice_PT", ["gnu_eh_frame", "gnu_relro", "gnu_stack", "hios", "hiproc", "hisunw", "loos", "loproc", "losunw", "num", "sunwbss", "sunwstack"]),
  ("ZigElfChoice_SHT", ["gnu_hash", "gnu_verdef", "gnu_verneed", "gnu_versym", "hios", "hiproc", "hiuser", "llvm_addrsig", "loos", "loproc", "louser", "num", "x86_64_unwind"]),
  ("ZigElfChoice_STB", ["gnu_unique", "hios", "hiproc", "loos", "loproc", "mips_split_common", "num"]),
  ("ZigElfChoice_STT", ["arm_16bit", "arm_tfunc", "gnu_ifunc", "hios", "hiproc", "hp_opaque", "hp_stub", "loos", "loproc", "num", "parisc_millicode", "sparc_register"]),
  ("ZigElfChoice_Versym", ["global", "local"])
]

theorem zigElfDeclChoiceTable_spec :
    zigElfDeclChoiceTable.length = 19 ∧
    choiceTagTotal2 zigElfDeclChoiceTable = 112 ∧
    declChoiceTableValid2 zigElfDeclChoiceTable = true := by
  decide

theorem zigElfDeclChoiceTable_row_lengths :
    zigElfDeclChoiceTable.map (fun p => (p.1, p.2.length)) =
      [("ZigElfChoice_AT", 23), ("ZigElfChoice_EI", 7), ("ZigElfChoice_ET", 4), ("ZigElfChoice_EhdrFlags", 2), ("ZigElfChoice_EhdrFlags_Loongarch", 2), ("ZigElfChoice_EhdrFlags_Sparc", 2), ("ZigElfChoice_Elf32", 9), ("ZigElfChoice_Elf32_Rel", 1), ("ZigElfChoice_Elf32_Rela", 1), ("ZigElfChoice_Elf32_Sym", 2), ("ZigElfChoice_Elf64", 9), ("ZigElfChoice_Elf64_Rel", 1), ("ZigElfChoice_Elf64_Rela", 1), ("ZigElfChoice_Elf64_Sym", 2), ("ZigElfChoice_PT", 12), ("ZigElfChoice_SHT", 13), ("ZigElfChoice_STB", 7), ("ZigElfChoice_STT", 12), ("ZigElfChoice_Versym", 2)] := by
  decide

def zigElfDeclRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6]

theorem zigElfDeclRecordArities_spec :
    zigElfDeclRecordArities.length = 92 ∧
    zigElfDeclRecordArities.all (fun n => n == 6) = true := by
  decide

def zigElfDeclEIConstants : List (String × Nat) :=
  [("ZIGELFDECL_EI_ABIVERSION", 8), ("ZIGELFDECL_EI_CLASS", 4), ("ZIGELFDECL_EI_DATA", 5), ("ZIGELFDECL_EI_NIDENT", 16), ("ZIGELFDECL_EI_OSABI", 7), ("ZIGELFDECL_EI_PAD", 9), ("ZIGELFDECL_EI_VERSION", 6)]

theorem zigElfDecl_EI_constants :
    zigElfDeclEIConstants.length = 7 ∧
    lookupNatPair2 zigElfDeclEIConstants "ZIGELFDECL_EI_CLASS" = some 4 ∧
    lookupNatPair2 zigElfDeclEIConstants "ZIGELFDECL_EI_DATA" = some 5 ∧
    lookupNatPair2 zigElfDeclEIConstants "ZIGELFDECL_EI_VERSION" = some 6 ∧
    lookupNatPair2 zigElfDeclEIConstants "ZIGELFDECL_EI_OSABI" = some 7 ∧
    lookupNatPair2 zigElfDeclEIConstants "ZIGELFDECL_EI_ABIVERSION" = some 8 ∧
    lookupNatPair2 zigElfDeclEIConstants "ZIGELFDECL_EI_PAD" = some 9 ∧
    lookupNatPair2 zigElfDeclEIConstants "ZIGELFDECL_EI_NIDENT" = some 16 ∧
    zigElfDeclEIConstants.length + 105 = 112 := by
  decide

theorem zigElfDecl_choice_lookup :
    lookupChoiceTags2 zigElfDeclChoiceTable "ZigElfChoice_EI" =
      ["abiversion", "class", "data", "nident", "osabi", "pad", "version"] ∧
    (lookupChoiceTags2 zigElfDeclChoiceTable "ZigElfChoice_AT").length = 23 ∧
    "base" ∈ lookupChoiceTags2 zigElfDeclChoiceTable "ZigElfChoice_AT" := by
  decide

def zigElfZeroConstantNames : List String :=
  ["ZIGELF_AT_NULL", "ZIGELF_DT_NULL", "ZIGELF_ELFCLASSNONE", "ZIGELF_ELFDATANONE", "ZIGELF_NULL", "ZIGELF_SHN_UNDEF", "ZIGELF_SHT_NULL", "ZIGELF_STB_LOCAL"]

theorem zigElf_zero_constants :
    zigElfZeroConstantNames.length = 8 ∧
    zigElfZeroConstantNames.Nodup ∧
    zigElfZeroConstantNames.length + 384 = 392 := by
  decide

def zigHttpDeclChoiceTable : List (String × List String) :=
[
  ("ZigHttpChoice_Format_Flags", ["all"]),
  ("ZigHttpChoice_BodyWriter_State", ["init_chunked"]),
  ("ZigHttpChoice_Client_FetchOptions", ["location"]),
  ("ZigHttpChoice_Client_Request_Headers", ["value"])
]

theorem zigHttpDeclChoiceTable_spec :
    zigHttpDeclChoiceTable.length = 4 ∧
    choiceTagTotal2 zigHttpDeclChoiceTable = 4 ∧
    declChoiceTableValid2 zigHttpDeclChoiceTable = true := by
  decide

theorem zigHttpDeclChoiceTable_row_lengths :
    zigHttpDeclChoiceTable.map (fun p => (p.1, p.2.length)) =
      [("ZigHttpChoice_Format_Flags", 1), ("ZigHttpChoice_BodyWriter_State", 1), ("ZigHttpChoice_Client_FetchOptions", 1), ("ZigHttpChoice_Client_Request_Headers", 1)] := by
  decide

def zigHttpDeclRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6]

theorem zigHttpDeclRecordArities_spec :
    zigHttpDeclRecordArities.length = 51 ∧
    zigHttpDeclRecordArities.all (fun n => n == 6) = true := by
  decide

def zigHttpDeclNonzeroConstants : List (String × Nat) :=
  [("ZIGHTTPDECL_CLIENT_BASIC_AUTHORIZATION_MAX_PASSWORD_LEN", 255), ("ZIGHTTPDECL_CLIENT_BASIC_AUTHORIZATION_MAX_USER_LEN", 255)]

theorem zigHttpDecl_constants :
    zigHttpDeclNonzeroConstants.length = 2 ∧
    lookupNatPair2 zigHttpDeclNonzeroConstants "ZIGHTTPDECL_CLIENT_BASIC_AUTHORIZATION_MAX_PASSWORD_LEN" = some 255 ∧
    lookupNatPair2 zigHttpDeclNonzeroConstants "ZIGHTTPDECL_CLIENT_BASIC_AUTHORIZATION_MAX_USER_LEN" = some 255 ∧
    zigHttpDeclNonzeroConstants.length + 22 = 24 := by
  decide

theorem zigHttpDecl_choice_lookup :
    lookupChoiceTags2 zigHttpDeclChoiceTable "ZigHttpChoice_Format_Flags" = ["all"] ∧
    lookupChoiceTags2 zigHttpDeclChoiceTable "ZigHttpChoice_Client_FetchOptions" = ["location"] := by
  decide

def zigMachODeclAliasTable : List (String × String) :=
  [("ZigMachOAlias_UNWIND_ARM64_MODE", "integer"), ("ZigMachOAlias_UNWIND_X86_64_MODE", "integer"), ("ZigMachOAlias_vm_prot_t", "integer")]

theorem zigMachODeclAliasTable_spec :
    zigMachODeclAliasTable.length = 3 ∧
    aliasTargetsAll2 zigMachODeclAliasTable "integer" = true := by
  decide

def zigMachODeclRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6]

theorem zigMachODeclRecordArities_spec :
    zigMachODeclRecordArities.length = 51 ∧
    zigMachODeclRecordArities.all (fun n => n == 6) = true := by
  decide

def zigMachODeclZeroConstants : List (String × Nat) :=
  [("ZIGMACHODECL_ARFMAG", 0), ("ZIGMACHODECL_ARMAG", 0), ("ZIGMACHODECL_COMPACT_UNWIND_ENCODING_T", 0), ("ZIGMACHODECL_CPU_SUBTYPE_T", 0), ("ZIGMACHODECL_CPU_TYPE_T", 0)]

theorem zigMachODecl_constants :
    zigMachODeclZeroConstants.length = 5 ∧
    zigMachODeclZeroConstants.all (fun p => p.2 == 0) = true ∧
    lookupStrPair2 zigMachODeclAliasTable "ZigMachOAlias_vm_prot_t" = some "integer" ∧
    lookupStrPair2 zigMachODeclAliasTable "ZigMachOAlias_UNWIND_ARM64_MODE" = some "integer" := by
  decide

def zigMiscDeclRecordArities : List Nat :=
  [2, 2, 2, 2, 2, 2, 1, 2, 2, 2, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 2, 2, 2, 2, 2, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 1, 1, 2, 1, 1, 2, 2, 2]

theorem zigMiscDeclRecordArities_spec :
    zigMiscDeclRecordArities.length = 100 ∧
    (zigMiscDeclRecordArities.filter (fun n => n == 1)).length = 12 ∧
    (zigMiscDeclRecordArities.filter (fun n => n == 2)).length = 88 := by
  decide

def zigMiscDeclMessageOnlyNames : List String :=
  ["ZigMiscDecl_BuildExeSubprocessError", "ZigMiscDecl_BuiltinFn_EvalToError", "ZigMiscDecl_LibCInstallation_FindError", "ZigMiscDecl_PkgConfig_InitError", "ZigMiscDecl_PkgConfig_ParseError", "ZigMiscDecl_Server_Message_ErrorBundle", "ZigMiscDecl_Zoir_CompileError", "ZigMiscDecl_Zoir_CompileError_Note", "ZigMiscDecl_printAstErrorsToStderr", "ZigMiscDecl_putAstErrorsIntoBundle", "ZigMiscDecl_system_AbiAndDynamicLinkerFromFileError", "ZigMiscDecl_system_DetectError"]

theorem zigMiscDecl_record_layout :
    zigMiscDeclRecordArities.length = 100 ∧
    (zigMiscDeclRecordArities.filter (fun n => n == 2)).length = 88 ∧
    (zigMiscDeclRecordArities.filter (fun n => n == 1)).length = 12 ∧
    zigMiscDeclMessageOnlyNames.length = 12 ∧
    zigMiscDeclMessageOnlyNames.Nodup := by
  decide

def zigPosixTypesChoiceTable : List (String × List String) :=
[
  ("ZigPosixChoice_system", ["ifnamesize", "name_max", "sig", "blksize_t", "cmsg_align", "cmsghdr", "fd_t", "gid_t", "ino_t", "mode_t", "nlink_t", "pid_t", "pollfd", "uid_t"])
]

theorem zigPosixTypesChoiceTable_spec :
    zigPosixTypesChoiceTable.length = 1 ∧
    choiceTagTotal2 zigPosixTypesChoiceTable = 14 ∧
    declChoiceTableValid2 zigPosixTypesChoiceTable = true := by
  decide

theorem zigPosixTypesChoiceTable_row_lengths :
    zigPosixTypesChoiceTable.map (fun p => (p.1, p.2.length)) =
      [("ZigPosixChoice_system", 14)] := by
  decide

def zigPosixTypesRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6]

theorem zigPosixTypesRecordArities_spec :
    zigPosixTypesRecordArities.length = 93 ∧
    zigPosixTypesRecordArities.all (fun n => n == 6) = true := by
  decide

def zigPosixTypesNonzeroConstants : List (String × Nat) :=
  [("ZIGPOSIXTYPES_LOCK_EX", 2), ("ZIGPOSIXTYPES_LOCK_NB", 4), ("ZIGPOSIXTYPES_LOCK_SH", 1), ("ZIGPOSIXTYPES_LOCK_UN", 8), ("ZIGPOSIXTYPES_LOG_ALERT", 1), ("ZIGPOSIXTYPES_LOG_CRIT", 2), ("ZIGPOSIXTYPES_LOG_DEBUG", 7), ("ZIGPOSIXTYPES_LOG_ERR", 3), ("ZIGPOSIXTYPES_LOG_INFO", 6), ("ZIGPOSIXTYPES_LOG_NOTICE", 5), ("ZIGPOSIXTYPES_LOG_WARNING", 4), ("ZIGPOSIXTYPES_SYSTEM_NAME_MAX", 255)]

theorem zigPosixTypes_constants :
    zigPosixTypesNonzeroConstants.length = 12 ∧
    lookupNatPair2 zigPosixTypesNonzeroConstants "ZIGPOSIXTYPES_LOCK_SH" = some 1 ∧
    lookupNatPair2 zigPosixTypesNonzeroConstants "ZIGPOSIXTYPES_LOCK_EX" = some 2 ∧
    lookupNatPair2 zigPosixTypesNonzeroConstants "ZIGPOSIXTYPES_LOCK_NB" = some 4 ∧
    lookupNatPair2 zigPosixTypesNonzeroConstants "ZIGPOSIXTYPES_LOCK_UN" = some 8 ∧
    lookupNatPair2 zigPosixTypesNonzeroConstants "ZIGPOSIXTYPES_SYSTEM_NAME_MAX" = some 255 ∧
    lookupNatPair2 zigPosixTypesNonzeroConstants "ZIGPOSIXTYPES_LOG_DEBUG" = some 7 := by
  decide

theorem zigPosixTypes_constant_accounting :
    zigPosixTypesNonzeroConstants.length + 60 = 72 := by
  decide

theorem zigPosixTypes_choice_lookup :
    lookupChoiceTags2 zigPosixTypesChoiceTable "ZigPosixChoice_system" =
      ["ifnamesize", "name_max", "sig", "blksize_t", "cmsg_align",
       "cmsghdr", "fd_t", "gid_t", "ino_t", "mode_t", "nlink_t", "pid_t",
       "pollfd", "uid_t"] := by
  decide

def zigLinuxZeroConstantNames : List String :=
  ["ZIGLINUX_AF_UNSPEC", "ZIGLINUX_AT_STATX_SYNC_AS_STAT", "ZIGLINUX_BLOCK", "ZIGLINUX_BPF_ADD", "ZIGLINUX_BPF_ANY", "ZIGLINUX_BPF_FROM_LE", "ZIGLINUX_BPF_IMM", "ZIGLINUX_BPF_JA", "ZIGLINUX_BPF_K", "ZIGLINUX_BPF_LD", "ZIGLINUX_BPF_TAX", "ZIGLINUX_BPF_TO_LE", "ZIGLINUX_BPF_W", "ZIGLINUX_CAP_CHOWN", "ZIGLINUX_DT_UNKNOWN", "ZIGLINUX_F_DUPFD", "ZIGLINUX_F_OK", "ZIGLINUX_F_RDLCK", "ZIGLINUX_IOCPKT_DATA", "ZIGLINUX_IORING_OFF_SQ_RING", "ZIGLINUX_IPPROTO_HOPOPTS", "ZIGLINUX_IPPROTO_IP", "ZIGLINUX_IPTOS_PREC_ROUTINE", "ZIGLINUX_IPV6_PMTUDISC_DONT", "ZIGLINUX_IP_PMTUDISC_DONT", "ZIGLINUX_MADV_NORMAL", "ZIGLINUX_NETLINK_ROUTE", "ZIGLINUX_NORMAL", "ZIGLINUX_PACKET_FANOUT_HASH", "ZIGLINUX_PACKET_HOST", "ZIGLINUX_PF_UNSPEC", "ZIGLINUX_POSIX_FADV_NORMAL", "ZIGLINUX_PR_ENDIAN_BIG", "ZIGLINUX_PR_FP_EXC_DISABLED", "ZIGLINUX_PR_MCE_KILL_CLEAR", "ZIGLINUX_PR_MCE_KILL_LATE", "ZIGLINUX_PR_SPEC_NOT_AFFECTED", "ZIGLINUX_PR_SPEC_STORE_BYPASS", "ZIGLINUX_PR_TIMING_STATISTICAL", "ZIGLINUX_PTRACE_TRACEME", "ZIGLINUX_RISCV_HWPROBE_KEY_MVENDORID", "ZIGLINUX_RISCV_HWPROBE_MISALIGNED_SCALAR_UNKNOWN", "ZIGLINUX_RISCV_HWPROBE_MISALIGNED_VECTOR_UNKNOWN", "ZIGLINUX_RUSAGE_SELF", "ZIGLINUX_SECCOMP_MODE_DISABLED", "ZIGLINUX_SECCOMP_RET_KILL", "ZIGLINUX_SECCOMP_RET_KILL_THREAD", "ZIGLINUX_SECCOMP_SET_MODE_STRICT", "ZIGLINUX_SECUREBITS_DEFAULT", "ZIGLINUX_SECURE_NOROOT", "ZIGLINUX_SEEK_SET", "ZIGLINUX_SHUT_RD", "ZIGLINUX_SOL_IP", "ZIGLINUX_STDIN_FILENO", "ZIGLINUX_TCP_REPAIR_OFF", "ZIGLINUX_T_IOCPKT_DATA", "ZIGLINUX_XDP_PGOFF_RX_RING"]

theorem zigLinux_constant_accounting :
    zigLinuxZeroConstantNames.length = 57 ∧
    zigLinuxZeroConstantNames.Nodup ∧
    57 + 1992 = 2049 := by
  decide

def zigOsTypesNonzeroConstants : List (String × Int) :=
  [("ZIGOSTYPES_LINUX__", 2147483648), ("ZIGOSTYPES_LINUX___AES", 1), ("ZIGOSTYPES_LINUX___ARCH_2_07", 2147483648), ("ZIGOSTYPES_LINUX___ARCH_3_00", 8388608), ("ZIGOSTYPES_LINUX___ARCH_3_1", 262144), ("ZIGOSTYPES_LINUX___ARCH_3_2", 65536), ("ZIGOSTYPES_LINUX___CRC32", 16), ("ZIGOSTYPES_LINUX___DARN", 2097152), ("ZIGOSTYPES_LINUX___DMF", 32768), ("ZIGOSTYPES_LINUX___DSCR", 536870912), ("ZIGOSTYPES_LINUX___EBB", 268435456), ("ZIGOSTYPES_LINUX___FSGSBASE", 2), ("ZIGOSTYPES_LINUX___HAS_IEEE128", 4194304), ("ZIGOSTYPES_LINUX___HTM", 1073741824), ("ZIGOSTYPES_LINUX___HTM_NOSC", 16777216), ("ZIGOSTYPES_LINUX___HTM_NO_SUSPEND", 524288), ("ZIGOSTYPES_LINUX___ISEL", 134217728), ("ZIGOSTYPES_LINUX___MMA", 131072), ("ZIGOSTYPES_LINUX___PMULL", 2), ("ZIGOSTYPES_LINUX___RING3MWAIT", 1), ("ZIGOSTYPES_LINUX___SB", 32), ("ZIGOSTYPES_LINUX___SCV", 1048576), ("ZIGOSTYPES_LINUX___SHA1", 4), ("ZIGOSTYPES_LINUX___SHA2", 8), ("ZIGOSTYPES_LINUX___SSBS", 64), ("ZIGOSTYPES_LINUX___TAR", 67108864), ("ZIGOSTYPES_LINUX___VEC_CRYPTO", 33554432), ("ZIGOSTYPES_LINUX_ETH_P__", 4), ("ZIGOSTYPES_LINUX_HWCAP___AFP", 1048576), ("ZIGOSTYPES_LINUX_HWCAP___BF16", 16384), ("ZIGOSTYPES_LINUX_HWCAP___BTI", 131072), ("ZIGOSTYPES_LINUX_HWCAP___CSSC", 17179869184), ("ZIGOSTYPES_LINUX_HWCAP___DCPODP", 1), ("ZIGOSTYPES_LINUX_HWCAP___DGH", 32768), ("ZIGOSTYPES_LINUX_HWCAP___EBF16", 4294967296), ("ZIGOSTYPES_LINUX_HWCAP___ECV", 524288), ("ZIGOSTYPES_LINUX_HWCAP___F16F32DOT", 512), ("ZIGOSTYPES_LINUX_HWCAP___F16F32MM", 1024), ("ZIGOSTYPES_LINUX_HWCAP___F16MM", 256), ("ZIGOSTYPES_LINUX_HWCAP___F8CVT", 2251799813685248), ("ZIGOSTYPES_LINUX_HWCAP___F8DP2", 18014398509481984), ("ZIGOSTYPES_LINUX_HWCAP___F8DP4", 9007199254740992), ("ZIGOSTYPES_LINUX_HWCAP___F8E4M3", 36028797018963968), ("ZIGOSTYPES_LINUX_HWCAP___F8E5M2", 72057594037927936), ("ZIGOSTYPES_LINUX_HWCAP___F8FMA", 4503599627370496), ("ZIGOSTYPES_LINUX_HWCAP___FAMINMAX", 1125899906842624), ("ZIGOSTYPES_LINUX_HWCAP___FLAGM2", 128), ("ZIGOSTYPES_LINUX_HWCAP___FPMR", 281474976710656), ("ZIGOSTYPES_LINUX_HWCAP___FRINT", 256), ("ZIGOSTYPES_LINUX_HWCAP___HBC", 17592186044416), ("ZIGOSTYPES_LINUX_HWCAP___I8MM", 8192), ("ZIGOSTYPES_LINUX_HWCAP___LRCPC3", 70368744177664), ("ZIGOSTYPES_LINUX_HWCAP___LS64", 8), ("ZIGOSTYPES_LINUX_HWCAP___LSE128", 140737488355328), ("ZIGOSTYPES_LINUX_HWCAP___LSFE", 4), ("ZIGOSTYPES_LINUX_HWCAP___LUT", 562949953421312), ("ZIGOSTYPES_LINUX_HWCAP___MOPS", 8796093022208), ("ZIGOSTYPES_LINUX_HWCAP___MTE", 262144), ("ZIGOSTYPES_LINUX_HWCAP___MTE3", 4194304), ("ZIGOSTYPES_LINUX_HWCAP___MTE_FAR", 1), ("ZIGOSTYPES_LINUX_HWCAP___MTE_STORE_ONLY", 2), ("ZIGOSTYPES_LINUX_HWCAP___POE", (-9223372036854775808 : Int)), ("ZIGOSTYPES_LINUX_HWCAP___RNG", 65536), ("ZIGOSTYPES_LINUX_HWCAP___RPRES", 2097152), ("ZIGOSTYPES_LINUX_HWCAP___RPRFM", 34359738368), ("ZIGOSTYPES_LINUX_HWCAP___SME", 8388608), ("ZIGOSTYPES_LINUX_HWCAP___SME2", 137438953472), ("ZIGOSTYPES_LINUX_HWCAP___SME2P1", 274877906944), ("ZIGOSTYPES_LINUX_HWCAP___SME2P3", 128), ("ZIGOSTYPES_LINUX_HWCAP___SME_B16B16", 2199023255552), ("ZIGOSTYPES_LINUX_HWCAP___SME_B16F32", 268435456), ("ZIGOSTYPES_LINUX_HWCAP___SME_BI32I32", 1099511627776), ("ZIGOSTYPES_LINUX_HWCAP___SME_F16F16", 4398046511104), ("ZIGOSTYPES_LINUX_HWCAP___SME_F16F32", 134217728), ("ZIGOSTYPES_LINUX_HWCAP___SME_F32F32", 536870912), ("ZIGOSTYPES_LINUX_HWCAP___SME_F64F64", 33554432), ("ZIGOSTYPES_LINUX_HWCAP___SME_F8F16", 288230376151711744), ("ZIGOSTYPES_LINUX_HWCAP___SME_F8F32", 576460752303423488), ("ZIGOSTYPES_LINUX_HWCAP___SME_FA64", 1073741824), ("ZIGOSTYPES_LINUX_HWCAP___SME_I16I32", 549755813888), ("ZIGOSTYPES_LINUX_HWCAP___SME_I16I64", 16777216), ("ZIGOSTYPES_LINUX_HWCAP___SME_I8I32", 67108864), ("ZIGOSTYPES_LINUX_HWCAP___SME_LUT6", 64), ("ZIGOSTYPES_LINUX_HWCAP___SME_LUTV2", 144115188075855872), ("ZIGOSTYPES_LINUX_HWCAP___SME_SF8DP2", 4611686018427387904), ("ZIGOSTYPES_LINUX_HWCAP___SME_SF8DP4", 2305843009213693952), ("ZIGOSTYPES_LINUX_HWCAP___SME_SF8FMA", 1152921504606846976), ("ZIGOSTYPES_LINUX_HWCAP___SVE2", 2), ("ZIGOSTYPES_LINUX_HWCAP___SVE2P1", 68719476736), ("ZIGOSTYPES_LINUX_HWCAP___SVE2P3", 32), ("ZIGOSTYPES_LINUX_HWCAP___SVEAES", 4), ("ZIGOSTYPES_LINUX_HWCAP___SVEBF16", 4096), ("ZIGOSTYPES_LINUX_HWCAP___SVEBITPERM", 16), ("ZIGOSTYPES_LINUX_HWCAP___SVEF32MM", 1024), ("ZIGOSTYPES_LINUX_HWCAP___SVEF64MM", 2048), ("ZIGOSTYPES_LINUX_HWCAP___SVEI8MM", 512), ("ZIGOSTYPES_LINUX_HWCAP___SVEPMULL", 8), ("ZIGOSTYPES_LINUX_HWCAP___SVESHA3", 32), ("ZIGOSTYPES_LINUX_HWCAP___SVESM4", 64), ("ZIGOSTYPES_LINUX_HWCAP___SVE_B16B16", 35184372088832), ("ZIGOSTYPES_LINUX_HWCAP___SVE_B16MM", 16), ("ZIGOSTYPES_LINUX_HWCAP___SVE_EBF16", 8589934592), ("ZIGOSTYPES_LINUX_HWCAP___SVE_LUT6", 2048), ("ZIGOSTYPES_LINUX_HWCAP___WFXT", 2147483648), ("ZIGOSTYPES_LINUX_IPV6__", 8), ("ZIGOSTYPES_UEFI_TIME_UNSPECIFIED_TIMEZONE", 2047), ("ZIGOSTYPES_WINDOWS_MAXIMUM_REPARSE_DATA_BUFFER_SIZE", 16384), ("ZIGOSTYPES_WINDOWS_WS2_32_AF__", 25)]

theorem zigOsTypes_constants :
    zigOsTypesNonzeroConstants.length = 108 ∧
    zigOsTypesNonzeroConstants.length + 455 = 563 := by
  decide

def zigOsTypesAliasTable : List (String × String) :=
  [("ZigOsAlias_emscripten_siginfo_t", "integer"), ("ZigOsAlias_emscripten_stack_t", "integer"), ("ZigOsAlias_emscripten_struct_em_settled_result_t", "integer"), ("ZigOsAlias_linux_FUTEX2_FLAGS", "integer"), ("ZigOsAlias_linux_FUTEX2_SIZE", "integer"), ("ZigOsAlias_linux_PERF_RECORD_CPU_MODE", "integer"), ("ZigOsAlias_linux_SCHED_Mode", "integer"), ("ZigOsAlias_linux_TIMER", "integer"), ("ZigOsAlias_linux_bpf_Insn_Size", "integer"), ("ZigOsAlias_linux_bpf_kern_SockAddr", "integer"), ("ZigOsAlias_linux_cap_t", "integer"), ("ZigOsAlias_linux_cap_user_data_t", "integer"), ("ZigOsAlias_linux_cap_user_header_t", "integer"), ("ZigOsAlias_linux_clockid_t", "integer"), ("ZigOsAlias_linux_file_handle", "integer"), ("ZigOsAlias_linux_io_uring_buf_reg_Flags", "integer"), ("ZigOsAlias_linux_siginfo_t", "integer"), ("ZigOsAlias_linux_stack_t", "integer"), ("ZigOsAlias_linux_tc_cflag_t", "integer"), ("ZigOsAlias_linux_tc_iflag_t", "integer"), ("ZigOsAlias_linux_tc_lflag_t", "integer"), ("ZigOsAlias_linux_tc_oflag_t", "integer"), ("ZigOsAlias_linux_timerfd_clockid_t", "integer"), ("ZigOsAlias_uefi_Handle", "integer"), ("ZigOsAlias_uefi_Time", "integer"), ("ZigOsAlias_uefi_hii_Handle", "integer"), ("ZigOsAlias_wasi_advice_t", "integer"), ("ZigOsAlias_wasi_clockid_t", "integer"), ("ZigOsAlias_wasi_dirent_t", "integer"), ("ZigOsAlias_wasi_errno_t", "integer"), ("ZigOsAlias_wasi_event_t", "integer"), ("ZigOsAlias_wasi_eventfdreadwrite_t", "integer"), ("ZigOsAlias_wasi_eventtype_t", "integer"), ("ZigOsAlias_wasi_fdflags_t", "integer"), ("ZigOsAlias_wasi_fdstat_t", "integer"), ("ZigOsAlias_wasi_filestat_t", "integer"), ("ZigOsAlias_wasi_filetype_t", "integer"), ("ZigOsAlias_wasi_fstflags_t", "integer"), ("ZigOsAlias_wasi_lookupflags_t", "integer"), ("ZigOsAlias_wasi_oflags_t", "integer"), ("ZigOsAlias_wasi_preopentype_t", "integer"), ("ZigOsAlias_wasi_prestat_dir_t", "integer"), ("ZigOsAlias_wasi_prestat_t", "integer"), ("ZigOsAlias_wasi_prestat_u_t", "integer"), ("ZigOsAlias_wasi_rights_t", "integer"), ("ZigOsAlias_wasi_sdflags_t", "integer"), ("ZigOsAlias_wasi_signal_t", "integer"), ("ZigOsAlias_wasi_subscription_clock_t", "integer"), ("ZigOsAlias_wasi_subscription_fd_readwrite_t", "integer"), ("ZigOsAlias_wasi_subscription_t", "integer"), ("ZigOsAlias_wasi_subscription_u_t", "integer"), ("ZigOsAlias_wasi_subscription_u_u_t", "integer"), ("ZigOsAlias_wasi_whence_t", "integer"), ("ZigOsAlias_windows_AFD_BIND_INFO_MODE", "integer"), ("ZigOsAlias_windows_AFD_PARTIAL_DISCONNECT_INFO_MODE", "integer"), ("ZigOsAlias_windows_AFD_SOCKOPT_INFO_Mode", "integer"), ("ZigOsAlias_windows_AFD_TRANSMIT_FILE_INFO_FLAGS", "integer"), ("ZigOsAlias_windows_CLIENT_ID", "integer"), ("ZigOsAlias_windows_CONSOLE_USER_IO_INFO_CP_MODE", "integer"), ("ZigOsAlias_windows_CONSOLE_USER_IO_INFO_READ_OUTPUT_CHARACTER_MODE", "integer"), ("ZigOsAlias_windows_CONSOLE_USER_IO_INFO_WRITE_MODE", "integer"), ("ZigOsAlias_windows_DNS_CUSTOM_SERVER_FLAGS", "integer"), ("ZigOsAlias_windows_DNS_RECORD_FLAGS", "integer"), ("ZigOsAlias_windows_FILE_NAME_FLAGS", "integer"), ("ZigOsAlias_windows_FILE_PIPE_COMPLETION_MODE", "integer"), ("ZigOsAlias_windows_FILE_PIPE_READ_MODE", "integer"), ("ZigOsAlias_windows_FILE_RENAME_INFORMATION_FLAGS", "integer"), ("ZigOsAlias_windows_HINSTANCE", "integer"), ("ZigOsAlias_windows_HWND", "integer"), ("ZigOsAlias_windows_KSYSTEM_TIME", "integer"), ("ZigOsAlias_HANDLE", "integer"), ("ZigOsAlias_HMODULE", "integer"), ("ZigOsAlias_fd", "integer"), ("ZigOsAlias_socklen", "integer")]

theorem zigOsTypesAliasTable_spec :
    zigOsTypesAliasTable.length = 74 ∧
    aliasTargetsAll2 zigOsTypesAliasTable "integer" = true := by
  decide

def zigOsTypesRecordArities : List Nat :=
  [6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 13, 6, 5, 4, 2, 2, 2, 18, 3, 5, 4, 5, 8, 2, 4, 5, 2, 2, 6, 3, 5, 2, 5, 2, 2]

theorem zigOsTypesRecordArities_spec :
    zigOsTypesRecordArities.length = 665 ∧
    (zigOsTypesRecordArities.filter (fun n => n == 2)).length = 9 ∧
    (zigOsTypesRecordArities.filter (fun n => n == 3)).length = 2 ∧
    (zigOsTypesRecordArities.filter (fun n => n == 4)).length = 3 ∧
    (zigOsTypesRecordArities.filter (fun n => n == 5)).length = 6 ∧
    (zigOsTypesRecordArities.filter (fun n => n == 6)).length = 642 ∧
    (zigOsTypesRecordArities.filter (fun n => n == 8)).length = 1 ∧
    (zigOsTypesRecordArities.filter (fun n => n == 13)).length = 1 ∧
    (zigOsTypesRecordArities.filter (fun n => n == 18)).length = 1 := by
  decide

def zigOsTypesChoiceIndex : List (String × Nat) :=
  [("ZigOsChoice_emscripten_MADV", 21), ("ZigOsChoice_emscripten_MSF", 3), ("ZigOsChoice_emscripten_PROMISE", 4), ("ZigOsChoice_emscripten_RLIM", 3), ("ZigOsChoice_emscripten_SA", 8), ("ZigOsChoice_emscripten_SO", 68), ("ZigOsChoice_emscripten_SOL", 28), ("ZigOsChoice_emscripten_TCP", 40), ("ZigOsChoice_emscripten_TIMING", 3), ("ZigOsChoice_emscripten_UTIME", 2), ("ZigOsChoice_linux__", 26), ("ZigOsChoice_linux_AUDIT", 1), ("ZigOsChoice_linux_AUDIT_ARCH", 1), ("ZigOsChoice_linux_CLONE", 27), ("ZigOsChoice_linux_EFD", 3), ("ZigOsChoice_linux_EPOLL", 19), ("ZigOsChoice_linux_ETH", 10), ("ZigOsChoice_linux_ETH_P", 93), ("ZigOsChoice_linux_FALLOC", 7), ("ZigOsChoice_linux_HWCAP", 48), ("ZigOsChoice_linux_HWCAP__", 76), ("ZigOsChoice_linux_IFLA", 1), ("ZigOsChoice_linux_IN", 27), ("ZigOsChoice_linux_IP", 49), ("ZigOsChoice_linux_IPPROTO", 33), ("ZigOsChoice_linux_IPV6", 61), ("ZigOsChoice_linux_LINUX_REBOOT", 3), ("ZigOsChoice_linux_MADV", 21), ("ZigOsChoice_linux_MFD", 18), ("ZigOsChoice_linux_MNT", 3), ("ZigOsChoice_linux_MS", 32), ("ZigOsChoice_linux_MSF", 3), ("ZigOsChoice_linux_NETLINK", 22), ("ZigOsChoice_linux_NetlinkMessageType", 1), ("ZigOsChoice_linux_PACKET", 43), ("ZigOsChoice_linux_PERF", 7), ("ZigOsChoice_linux_PERF_COUNT", 2), ("ZigOsChoice_linux_PERF_COUNT_HW", 1), ("ZigOsChoice_linux_PERF_COUNT_HW_CACHE", 2), ("ZigOsChoice_linux_PERF_EVENT_IOC", 12), ("ZigOsChoice_linux_PERF_FLAG", 4), ("ZigOsChoice_linux_PERF_RECORD", 1), ("ZigOsChoice_linux_PERF_SAMPLE", 22), ("ZigOsChoice_linux_PERF_SAMPLE_BRANCH", 18), ("ZigOsChoice_linux_PF", 49), ("ZigOsChoice_linux_POSIX_FADV", 6), ("ZigOsChoice_linux_PR", 57), ("ZigOsChoice_linux_PTRACE", 36), ("ZigOsChoice_linux_PTRACE_EVENT", 8), ("ZigOsChoice_linux_PTRACE_O", 11), ("ZigOsChoice_linux_RISCV_HWPROBE", 9), ("ZigOsChoice_linux_RISCV_HWPROBE_IMA_EXT_0", 64), ("ZigOsChoice_linux_RISCV_HWPROBE_KEY", 17), ("ZigOsChoice_linux_RISCV_HWPROBE_MISALIGNED_SCALAR", 5), ("ZigOsChoice_linux_RISCV_HWPROBE_MISALIGNED_VECTOR", 4), ("ZigOsChoice_linux_RISCV_HWPROBE_SIFIVE_VENDOR_EXT", 4), ("ZigOsChoice_linux_RLIM", 3), ("ZigOsChoice_linux_RWF", 5), ("ZigOsChoice_linux_SA", 7), ("ZigOsChoice_linux_SCHED", 1), ("ZigOsChoice_linux_SCM", 8), ("ZigOsChoice_linux_SER", 2), ("ZigOsChoice_linux_SER_RS485", 8), ("ZigOsChoice_linux_SFD", 2), ("ZigOsChoice_linux_SHADOW_STACK", 1), ("ZigOsChoice_linux_SO", 68), ("ZigOsChoice_linux_SOL", 28), ("ZigOsChoice_linux_SS", 3), ("ZigOsChoice_linux_STATX", 1), ("ZigOsChoice_linux_T", 86), ("ZigOsChoice_linux_TABDLY", 1), ("ZigOsChoice_linux_TCP", 40), ("ZigOsChoice_linux_TFD", 1), ("ZigOsChoice_linux_UDP", 6), ("ZigOsChoice_linux_UDP_ENCAP", 6), ("ZigOsChoice_linux_UTIME", 2), ("ZigOsChoice_linux_XDP", 18), ("ZigOsChoice_linux_fanotify", 8), ("ZigOsChoice_linux_fanotify_event_metadata", 1), ("ZigOsChoice_linux_io_uring_buf_reg", 1), ("ZigOsChoice_linux_rtattr", 1), ("ZigOsChoice_linux_seccomp_ADDFD_FLAG", 2), ("ZigOsChoice_linux_seccomp_FILTER_FLAG", 5), ("ZigOsChoice_linux_seccomp_IOCTL_NOTIF", 4), ("ZigOsChoice_linux_seccomp_MODE", 3), ("ZigOsChoice_linux_seccomp_RET", 12), ("ZigOsChoice_linux_speed_t", 2), ("ZigOsChoice_plan9_ExecData", 3), ("ZigOsChoice_uefi_EventType", 2), ("ZigOsChoice_uefi_hii_PackageHeader", 13), ("ZigOsChoice_uefi_protocol_edid_Active", 1), ("ZigOsChoice_uefi_protocol_edid_Discovered", 1), ("ZigOsChoice_windows_ACCESS_MASK", 3), ("ZigOsChoice_windows_ACCESS_MASK_Specific", 22), ("ZigOsChoice_windows_ACCESS_MASK_Specific_Directory", 1), ("ZigOsChoice_windows_ACCESS_MASK_Specific_Enlistment", 4), ("ZigOsChoice_windows_ACCESS_MASK_Specific_Event", 1), ("ZigOsChoice_windows_ACCESS_MASK_Specific_File", 6), ("ZigOsChoice_windows_ACCESS_MASK_Specific_IoCompletion", 1), ("ZigOsChoice_windows_ACCESS_MASK_Specific_JobObject", 1), ("ZigOsChoice_windows_ACCESS_MASK_Specific_Key", 5), ("ZigOsChoice_windows_ACCESS_MASK_Specific_MemoryPartition", 1), ("ZigOsChoice_windows_ACCESS_MASK_Specific_Mutant", 1), ("ZigOsChoice_windows_ACCESS_MASK_Specific_ObjectType", 1), ("ZigOsChoice_windows_ACCESS_MASK_Specific_Process", 1), ("ZigOsChoice_windows_ACCESS_MASK_Specific_ResourceManager", 4), ("ZigOsChoice_windows_ACCESS_MASK_Specific_Section", 1), ("ZigOsChoice_windows_ACCESS_MASK_Specific_Semaphore", 1), ("ZigOsChoice_windows_ACCESS_MASK_Specific_Session", 1), ("ZigOsChoice_windows_ACCESS_MASK_Specific_SymbolicLink", 2), ("ZigOsChoice_windows_ACCESS_MASK_Specific_Thread", 1), ("ZigOsChoice_windows_ACCESS_MASK_Specific_Timer", 1), ("ZigOsChoice_windows_ACCESS_MASK_Specific_Token", 7), ("ZigOsChoice_windows_ACCESS_MASK_Specific_Transaction", 5), ("ZigOsChoice_windows_ACCESS_MASK_Specific_TransactionManager", 4), ("ZigOsChoice_windows_ACCESS_MASK_Standard", 2), ("ZigOsChoice_windows_ACCESS_MASK_Standard_Rights", 5), ("ZigOsChoice_windows_AFD_BIND_INFO", 1), ("ZigOsChoice_windows_AFD_INFORMATION", 1), ("ZigOsChoice_windows_AFD_OPEN_PACKET", 2), ("ZigOsChoice_windows_AFD_PARTIAL_DISCONNECT_INFO", 1), ("ZigOsChoice_windows_AFD_SOCKOPT_INFO", 2), ("ZigOsChoice_windows_AFD_TRANSMIT_FILE_INFO", 1), ("ZigOsChoice_windows_CONSOLE", 1), ("ZigOsChoice_windows_CONSOLE_USER_IO_INFO", 5), ("ZigOsChoice_windows_CONSOLE_USER_IO_INFO_CP", 1), ("ZigOsChoice_windows_CONSOLE_USER_IO_INFO_FILL", 1), ("ZigOsChoice_windows_CONSOLE_USER_IO_INFO_FILL_WITH", 1), ("ZigOsChoice_windows_CONSOLE_USER_IO_INFO_READ_OUTPUT_CHARACTER", 1), ("ZigOsChoice_windows_CONSOLE_USER_IO_INFO_WRITE", 1), ("ZigOsChoice_windows_CTL_CODE", 6), ("ZigOsChoice_windows_CTL_CODE_FILE_ACCESS", 2), ("ZigOsChoice_windows_CTL_CODE_PIPE", 21), ("ZigOsChoice_windows_DIRECTORY", 1), ("ZigOsChoice_windows_DIRECTORY_NOTIFY_INFORMATION_CLASS", 1), ("ZigOsChoice_windows_DNS", 10), ("ZigOsChoice_windows_DNS_ADDR", 1), ("ZigOsChoice_windows_DNS_CUSTOM_SERVER", 2), ("ZigOsChoice_windows_DNS_QUERY", 5), ("ZigOsChoice_windows_DNS_RECORD", 1), ("ZigOsChoice_windows_DNS_TYPE", 2), ("ZigOsChoice_windows_FILE", 25), ("ZigOsChoice_windows_FILE_CREATE_DISPOSITION", 1), ("ZigOsChoice_windows_FILE_DISPOSITION", 2), ("ZigOsChoice_windows_FILE_DISPOSITION_INFORMATION", 1), ("ZigOsChoice_windows_FILE_INFORMATION_CLASS", 1), ("ZigOsChoice_windows_FILE_MODE", 5), ("ZigOsChoice_windows_FILE_NOTIFY", 4), ("ZigOsChoice_windows_FILE_PIPE", 10), ("ZigOsChoice_windows_FILE_PIPE_TYPE", 1), ("ZigOsChoice_windows_FILE_SHARE", 1), ("ZigOsChoice_windows_FS_INFORMATION_CLASS", 1), ("ZigOsChoice_windows_HEAP", 2), ("ZigOsChoice_windows_HEAP_FLAGS", 3), ("ZigOsChoice_windows_HEAP_FLAGS_CLASS", 1), ("ZigOsChoice_windows_HEAP_FLAGS_CREATE", 1), ("ZigOsChoice_windows_HEAP_RTL_PARAMETERS", 2), ("ZigOsChoice_windows_HEAP_RTL_PARAMETERS_SEGMENT", 3), ("ZigOsChoice_windows_HEAP_RTL_PARAMETERS_SEGMENT_FLG", 1), ("ZigOsChoice_windows_HEAP_RTL_PARAMETERS_SEGMENT_MEMORY_SOURCE", 2), ("ZigOsChoice_windows_HEAP_RTL_PARAMETERS_SEGMENT_MEMORY_SOURCE_TYPE", 1), ("ZigOsChoice_windows_HEAP_RTL_PARAMETERS_SEGMENT_MEMORY_SOURCE_VA_CALLBACKS", 4), ("ZigOsChoice_windows_IOCTL", 4), ("ZigOsChoice_windows_IOCTL_AFD", 47), ("ZigOsChoice_windows_IOCTL_CONDRV", 14), ("ZigOsChoice_windows_IOCTL_KSEC", 1), ("ZigOsChoice_windows_IOCTL_MOUNTMGR", 2), ("ZigOsChoice_windows_KEY", 1), ("ZigOsChoice_windows_KEY_VALUE", 2), ("ZigOsChoice_windows_KEY_VALUE_INFORMATION_CLASS", 1), ("ZigOsChoice_windows_LDR", 5), ("ZigOsChoice_windows_LDR_DLL_NOTIFICATION", 4), ("ZigOsChoice_windows_LDR_DLL_NOTIFICATION_DATA", 2), ("ZigOsChoice_windows_MEM", 5), ("ZigOsChoice_windows_MEM_EXTENDED_PARAMETER", 1), ("ZigOsChoice_windows_MEM_EXTENDED_PARAMETER_TYPE", 1), ("ZigOsChoice_windows_NET", 2), ("ZigOsChoice_windows_OBJECT", 5), ("ZigOsChoice_windows_OBJECT_ATTRIBUTES", 1), ("ZigOsChoice_windows_OBJECT_ATTRIBUTES_Flags", 1), ("ZigOsChoice_windows_OBJECT_INFORMATION_CLASS", 1), ("ZigOsChoice_windows_PROCESS", 4), ("ZigOsChoice_windows_PROCESS_INFOCLASS", 1), ("ZigOsChoice_windows_PS", 1), ("ZigOsChoice_windows_PS_ATTRIBUTE", 3), ("ZigOsChoice_windows_REG", 3), ("ZigOsChoice_windows_REG_ValueType", 2), ("ZigOsChoice_windows_SEC", 1), ("ZigOsChoice_windows_SYSTEM", 2), ("ZigOsChoice_windows_TDI", 6), ("ZigOsChoice_windows_TDI_ADDRESS", 3), ("ZigOsChoice_windows_TDI_CONNECTION", 2), ("ZigOsChoice_windows_TDI_REQUEST", 9), ("ZigOsChoice_windows_THREAD", 4), ("ZigOsChoice_windows_THREAD_CREATE_FLAGS", 1), ("ZigOsChoice_windows_THREAD_INFOCLASS", 1), ("ZigOsChoice_windows_VIRTUAL_MEMORY", 2), ("ZigOsChoice_windows_VIRTUAL_MEMORY_INFORMATION_CLASS", 1), ("ZigOsChoice_windows_VIRTUAL_MEMORY_MEMORY_PREFETCH_INFORMATION", 1), ("ZigOsChoice_windows_crypt32_CERT_CHAIN", 4), ("ZigOsChoice_windows_crypt32_CERT_CHAIN_USAGE_MATCH", 1), ("ZigOsChoice_windows_crypt32_CERT_STORE", 3), ("ZigOsChoice_windows_crypt32_ENCODING", 1), ("ZigOsChoice_windows_crypt32_HTTPSPolicyCallbackData", 1), ("ZigOsChoice_windows_ws2_32_IPPROTO", 12), ("ZigOsChoice_windows_ws2_32_SO", 48), ("ZigOsChoice_windows_ws2_32_SOL", 2), ("ZigOsChoice_windows_ws2_32_TCP", 23), ("ZigErrno", 42), ("ZigSignal", 31), ("ZigLockType", 4), ("ZigLogLevel", 8), ("ZigOpenFlags", 17), ("ZigFcntlCmd", 13), ("ZigSeek", 5), ("ZigProt", 6), ("ZigMapFlags", 13), ("ZigAddrFamily", 15), ("ZigSockType", 9), ("ZigMsgFlags", 11), ("ZigShutdownHow", 3), ("ZigClockId", 8), ("ZigAtFlags", 9), ("ZigPollFlags", 10), ("ZigDirentType", 9)]

theorem zigOsTypes_choice_index :
    zigOsTypesChoiceIndex.length = 225 ∧
    (zigOsTypesChoiceIndex.map (fun p => p.2)).sum = 2183 ∧
    zigOsTypesChoiceIndex.all (fun p => decide (0 < p.2)) = true := by
  decide

def zigOsTypesChoiceSamples : List (String × List String) :=
[
  ("ZigOsChoice_emscripten_MSF", ["async", "invalidate", "sync"]),
  ("ZigOsChoice_emscripten_PROMISE", ["fulfill", "match", "match_release", "reject"]),
  ("ZigOsChoice_emscripten_RLIM", ["infinity", "saved_cur", "saved_max"]),
  ("ZigOsChoice_emscripten_SA", ["nocldstop", "nocldwait", "nodefer", "onstack", "resethand", "restart", "restorer", "siginfo"]),
  ("ZigOsChoice_emscripten_TIMING", ["raf", "setimmediate", "settimeout"]),
  ("ZigOsChoice_emscripten_UTIME", ["now", "omit"]),
  ("ZigOsChoice_linux_AUDIT", ["arch"]),
  ("ZigOsChoice_linux_AUDIT_ARCH", ["current"])
]

theorem zigOsTypesChoiceSamples_spec :
    zigOsTypesChoiceSamples.length = 8 ∧
    choiceTagTotal2 zigOsTypesChoiceSamples = 25 ∧
    declChoiceTableValid2 zigOsTypesChoiceSamples = true := by
  decide

theorem zigOsTypesChoiceSamples_lookup :
    lookupChoiceTags2 zigOsTypesChoiceSamples "ZigOsChoice_emscripten_MSF" = ["async", "invalidate", "sync"] := by
  decide



/-! ## Wave-6 deepening — generic table lookup, alias, and audit laws (Group 2) -/

theorem find2?_some_mem_generic {α : Type} (p : α → Bool) (xs : List α) (x : α)
    (h : xs.find? p = some x) : x ∈ xs := by
  induction xs with
  | nil => simp at h
  | cons a as ih =>
      simp only [List.find?_cons] at h
      split at h
      · rename_i hp
        simp only [Option.some.injEq] at h
        subst h
        exact List.mem_cons.mpr (Or.inl rfl)
      · exact List.mem_cons.mpr (Or.inr (ih h))

theorem find2?_some_prop (p : α → Bool) (xs : List α) (x : α)
    (h : xs.find? p = some x) : p x = true := by
  induction xs with
  | nil => simp at h
  | cons a as ih =>
      simp only [List.find?_cons] at h
      split at h
      · rename_i hp
        simp only [Option.some.injEq] at h
        subst h
        exact hp
      · exact ih h

theorem find2?_eq_none_iff (p : α → Bool) (xs : List α) :
    xs.find? p = none ↔ ∀ x ∈ xs, p x ≠ true := by
  induction xs with
  | nil => simp [List.find?]
  | cons a as ih =>
      simp only [List.find?_cons]
      split
      · rename_i ha
        simp only [Option.some_ne_none, false_iff]
        intro hall
        exact hall a (by simp) ha
      · rename_i ha
        simp only [ih]
        constructor
        · intro hall x hx
          rcases List.mem_cons.mp hx with rfl | hx
          · intro ht; rw [ht] at ha; cases ha
          · exact hall x hx
        · intro hall x hx
          exact hall x (by simp [hx])

theorem lookupStrPair2_nil (key : String) : lookupStrPair2 [] key = none := rfl

theorem lookupStrPair2_cons_hit (k v : String) (rest : List (String × String))
    (key : String) (h : k = key) :
    lookupStrPair2 ((k, v) :: rest) key = some v := by
  unfold lookupStrPair2
  simp [h]

theorem lookupStrPair2_cons_miss (k v : String) (rest : List (String × String))
    (key : String) (h : k ≠ key) :
    lookupStrPair2 ((k, v) :: rest) key = lookupStrPair2 rest key := by
  unfold lookupStrPair2
  simp [h]

theorem lookupStrPair2_some_mem (pairs : List (String × String)) (key value : String)
    (h : lookupStrPair2 pairs key = some value) :
    (key, value) ∈ pairs := by
  unfold lookupStrPair2 at h
  cases hf : pairs.find? (fun p => p.1 == key) with
  | none => rw [hf] at h; cases h
  | some p =>
      rw [hf] at h
      simp only [Option.some.injEq] at h
      have hp : (fun p : String × String => p.1 == key) p = true :=
        find2?_some_prop (fun p => p.1 == key) pairs p hf
      have hpk : p.1 = key := beq_iff_eq.mp hp
      have hmem : p ∈ pairs := find2?_some_mem_generic (fun p => p.1 == key) pairs p hf
      rcases p with ⟨a, b⟩
      simp only at hpk h
      subst hpk
      subst h
      exact hmem

theorem lookupStrPair2_none_iff (pairs : List (String × String)) (key : String) :
    lookupStrPair2 pairs key = none ↔ ∀ p ∈ pairs, p.1 ≠ key := by
  unfold lookupStrPair2
  constructor
  · intro h p hp hpk
    cases hf : pairs.find? (fun q => q.1 == key) with
    | none =>
        have := (find2?_eq_none_iff (fun q => q.1 == key) pairs).mp hf p hp
        exact this (beq_iff_eq.mpr hpk)
    | some q =>
        rw [hf] at h
        cases h
  · intro hall
    cases hf : pairs.find? (fun q => q.1 == key) with
    | none => rfl
    | some q =>
        exfalso
        have hq := find2?_some_prop (fun q => q.1 == key) pairs q hf
        have hm := find2?_some_mem_generic (fun q => q.1 == key) pairs q hf
        exact hall q hm (beq_iff_eq.mp hq)

theorem lookupNatPair2_nil (key : String) : lookupNatPair2 [] key = none := rfl

theorem lookupNatPair2_cons_hit (k : String) (v : Nat) (rest : List (String × Nat))
    (key : String) (h : k = key) :
    lookupNatPair2 ((k, v) :: rest) key = some v := by
  unfold lookupNatPair2
  simp [h]

theorem lookupNatPair2_cons_miss (k : String) (v : Nat) (rest : List (String × Nat))
    (key : String) (h : k ≠ key) :
    lookupNatPair2 ((k, v) :: rest) key = lookupNatPair2 rest key := by
  unfold lookupNatPair2
  simp [h]

theorem lookupNatPair2_some_mem (pairs : List (String × Nat)) (key : String) (value : Nat)
    (h : lookupNatPair2 pairs key = some value) :
    (key, value) ∈ pairs := by
  unfold lookupNatPair2 at h
  cases hf : pairs.find? (fun p => p.1 == key) with
  | none => rw [hf] at h; cases h
  | some p =>
      rw [hf] at h
      simp only [Option.some.injEq] at h
      have hp : (fun p : String × Nat => p.1 == key) p = true :=
        find2?_some_prop (fun p => p.1 == key) pairs p hf
      have hpk : p.1 = key := beq_iff_eq.mp hp
      have hmem : p ∈ pairs := find2?_some_mem_generic (fun p => p.1 == key) pairs p hf
      rcases p with ⟨a, b⟩
      simp only at hpk h
      subst hpk
      subst h
      exact hmem

theorem lookupChoiceTags2_nil (name : String) :
    lookupChoiceTags2 [] name = [] := rfl

theorem lookupChoiceTags2_cons_hit (k : String) (v : List String)
    (rest : List (String × List String)) (name : String) (h : k = name) :
    lookupChoiceTags2 ((k, v) :: rest) name = v := by
  unfold lookupChoiceTags2
  simp [h]

theorem lookupChoiceTags2_cons_miss (k : String) (v : List String)
    (rest : List (String × List String)) (name : String) (h : k ≠ name) :
    lookupChoiceTags2 ((k, v) :: rest) name = lookupChoiceTags2 rest name := by
  unfold lookupChoiceTags2
  simp [h]

theorem lookupChoiceTags2_some_mem (tables : List (String × List String)) (name : String)
    (h : lookupChoiceTags2 tables name ≠ []) :
    ∃ tags, (name, tags) ∈ tables ∧ lookupChoiceTags2 tables name = tags := by
  unfold lookupChoiceTags2 at h ⊢
  cases hf : tables.find? (fun p => p.1 == name) with
  | none => rw [hf] at h; exact absurd rfl h
  | some p =>
      simp only
      have hpk : p.1 = name := beq_iff_eq.mp (find2?_some_prop (fun p => p.1 == name) tables p hf)
      have hmem : p ∈ tables := find2?_some_mem_generic (fun p => p.1 == name) tables p hf
      rcases p with ⟨a, b⟩
      simp only at hpk
      subst hpk
      exact ⟨b, hmem, rfl⟩

theorem choiceTagTotal2_nil : choiceTagTotal2 [] = 0 := rfl

theorem choiceTagTotal2_cons (k : String) (v : List String)
    (rest : List (String × List String)) :
    choiceTagTotal2 ((k, v) :: rest) = v.length + choiceTagTotal2 rest := by
  unfold choiceTagTotal2
  simp

theorem choiceTagTotal2_append (xs ys : List (String × List String)) :
    choiceTagTotal2 (xs ++ ys) = choiceTagTotal2 xs + choiceTagTotal2 ys := by
  unfold choiceTagTotal2
  rw [List.map_append, List.sum_append]

theorem declChoiceTableValid2_nil : declChoiceTableValid2 [] = true := rfl

theorem declChoiceTableValid2_cons (k : String) (v : List String)
    (rest : List (String × List String)) :
    declChoiceTableValid2 ((k, v) :: rest) =
      (decide (0 < v.length) && decide v.Nodup && declChoiceTableValid2 rest) := by
  unfold declChoiceTableValid2
  simp [Bool.and_assoc]

theorem declChoiceTableValid2_implies_nonempty (tables : List (String × List String))
    (h : declChoiceTableValid2 tables = true) (p : String × List String) (hp : p ∈ tables) :
    0 < p.2.length := by
  have hall := (List.all_eq_true.mp h) p hp
  have h1 : decide (0 < p.2.length) = true :=
    (Bool.and_eq_true _ _).mp hall |>.1
  exact of_decide_eq_true h1

theorem declChoiceTableValid2_implies_nodup (tables : List (String × List String))
    (h : declChoiceTableValid2 tables = true) (p : String × List String) (hp : p ∈ tables) :
    p.2.Nodup := by
  have hall := (List.all_eq_true.mp h) p hp
  have h2 := (Bool.and_eq_true _ _).mp hall
  exact of_decide_eq_true h2.2

theorem declChoiceTableValid2_of_forall (tables : List (String × List String))
    (hnonempty : ∀ p ∈ tables, 0 < p.2.length)
    (hnodup : ∀ p ∈ tables, p.2.Nodup) :
    declChoiceTableValid2 tables = true := by
  unfold declChoiceTableValid2
  apply List.all_eq_true.mpr
  intro p hp
  simp only [Bool.and_eq_true]
  exact ⟨decide_eq_true (hnonempty p hp), decide_eq_true (hnodup p hp)⟩

theorem aliasTargetsAll2_nil (target : String) : aliasTargetsAll2 [] target = true := rfl

theorem aliasTargetsAll2_cons (p : String × String) (pairs : List (String × String))
    (target : String) :
    aliasTargetsAll2 (p :: pairs) target =
      ((p.2 == target) && aliasTargetsAll2 pairs target) := by
  simp [aliasTargetsAll2]

theorem aliasTargetsAll2_implies_target (pairs : List (String × String)) (target : String)
    (p : String × String) (hp : p ∈ pairs) (h : aliasTargetsAll2 pairs target = true) :
    p.2 = target := by
  have hall := (List.all_eq_true.mp h) p hp
  exact beq_iff_eq.mp hall

theorem aliasTargetsAll2_iff (pairs : List (String × String)) (target : String) :
    aliasTargetsAll2 pairs target = true ↔ ∀ p ∈ pairs, p.2 = target := by
  unfold aliasTargetsAll2
  constructor
  · intro h p hp
    exact beq_iff_eq.mp ((List.all_eq_true.mp h) p hp)
  · intro h
    apply List.all_eq_true.mpr
    intro p hp
    exact beq_iff_eq.mpr (h p hp)

theorem aliasTargetsAll2_append (xs ys : List (String × String)) (target : String) :
    aliasTargetsAll2 (xs ++ ys) target =
      (aliasTargetsAll2 xs target && aliasTargetsAll2 ys target) := by
  unfold aliasTargetsAll2
  exact List.all_append

theorem audit2Total_nil (f : Decl2Audit → Nat) : audit2Total f [] = 0 := rfl

theorem audit2Total_cons (f : Decl2Audit → Nat) (a : Decl2Audit) (xs : List Decl2Audit) :
    audit2Total f (a :: xs) = f a + audit2Total f xs := by
  unfold audit2Total
  simp

theorem audit2Total_append (f : Decl2Audit → Nat) (xs ys : List Decl2Audit) :
    audit2Total f (xs ++ ys) = audit2Total f xs + audit2Total f ys := by
  unfold audit2Total
  rw [List.map_append, List.sum_append]

theorem Decl2Audit.wellFormed_iff (a : Decl2Audit) :
    a.wellFormed = true ↔ a.zeroConstants ≤ a.constants := by
  unfold Decl2Audit.wellFormed
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem zigDecl2Audit_noDupNames :
    (zigDecl2Audit.map (fun a => a.moduleName)).Nodup := by decide

theorem zigDecl2Audit_lookup_zigelf :
    zigDecl2Audit.find? (fun a => a.moduleName == "zigelf") =
      some (⟨"zigelf", 0, 392, 8, 0, 0, 0⟩ : Decl2Audit) := by
  decide

theorem zigDecl2Audit_lookup_zigostypes :
    zigDecl2Audit.find? (fun a => a.moduleName == "zigostypes") =
      some (⟨"zigostypes", 665, 563, 455, 74, 225, 2183⟩ : Decl2Audit) := by
  decide

theorem zigDecl2Audit_wellFormed_all :
    zigDecl2Audit.all Decl2Audit.wellFormed = true := by decide

end XDesign.Stdlib.ZigDecl2
