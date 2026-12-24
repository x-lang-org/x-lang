import Init

/-!
# Compat-Rust and adjacent stdlib: complementary Lean 4 contract models

Pure contract models for uncovered surface of
`stdlib/ext/compat-rust/{opsx,cellx,rc,rc2x,netaddr,bstr,taskx,vecx}.x`.
See `formal/ProofLedgerCompatRustMore.md` for source locations, model
conventions, the theorem inventory and the list of unmodelled effects.
-/

namespace XDesign.Stdlib.CompatRustMore

/-! ## `opsx.x`: operator wrappers, assignment slots and control flow -/

namespace OpsMore

def opsAdd (a b : Int) : Int := a + b
def opsMul (a b : Int) : Int := a * b
def opsNeg (a : Int) : Int := 0 - a

theorem opsAdd_assoc (a b c : Int) :
    opsAdd (opsAdd a b) c = opsAdd a (opsAdd b c) := by
  unfold opsAdd
  omega

theorem opsNeg_add (a b : Int) :
    opsNeg (opsAdd a b) = opsAdd (opsNeg a) (opsNeg b) := by
  unfold opsNeg opsAdd
  omega

theorem opsMul_left_distrib (a b c : Int) :
    opsMul a (opsAdd b c) = opsAdd (opsMul a b) (opsMul a c) := by
  unfold opsMul opsAdd
  rw [Int.mul_add]

/-- Slot-update view of `opsx_add_assign`: only the stored value is observable. -/
def opsAddAssignState (s v : Int) : Int := s + v

theorem opsAddAssign_commute (s a b : Int) :
    opsAddAssignState (opsAddAssignState s a) b =
      opsAddAssignState (opsAddAssignState s b) a := by
  unfold opsAddAssignState
  omega

inductive ControlFlowM (β γ : Type) where
  | cont (value : γ)
  | brk (value : β)

def controlIsBreakM : ControlFlowM Int Int → Bool
  | .brk _ => true
  | .cont _ => false

def controlBreakValueM : ControlFlowM Int Int → Option Int
  | .brk v => some v
  | .cont _ => none

def controlContinueValueM : ControlFlowM Int Int → Option Int
  | .brk _ => none
  | .cont v => some v

def controlMapBreakM (f : Int → Int) : ControlFlowM Int Int → ControlFlowM Int Int
  | .brk v => .brk (f v)
  | .cont v => .cont v

def controlMapContinueM (f : Int → Int) : ControlFlowM Int Int → ControlFlowM Int Int
  | .brk v => .brk v
  | .cont v => .cont (f v)

theorem controlMapBreak_mapContinue_comm (f g : Int → Int)
    (flow : ControlFlowM Int Int) :
    controlMapBreakM f (controlMapContinueM g flow) =
      controlMapContinueM g (controlMapBreakM f flow) := by
  cases flow with
  | brk v => rfl
  | cont v => rfl

theorem controlBreakValue_continueValue_disjoint (flow : ControlFlowM Int Int) :
    ¬ ((controlBreakValueM flow).isSome ∧
        (controlContinueValueM flow).isSome) := by
  cases flow with
  | brk v => simp [controlBreakValueM, controlContinueValueM]
  | cont v => simp [controlBreakValueM, controlContinueValueM]

end OpsMore

/-! ## `cellx.x`: cell updates, RefCell guard lifecycles and Pin -/

namespace CellMore

def cellSetM {α : Type} (_c : Option α) (v : α) : Option α := some v

def cellUpdateState {α : Type} (c : Option α) (f : α → α) : Option α :=
  match c with
  | some x => some (f x)
  | none => none

theorem cellUpdateState_comp {α : Type} (c : Option α) (f g : α → α) :
    cellUpdateState (cellUpdateState c f) g =
      cellUpdateState c (fun x => g (f x)) := by
  cases c with
  | none => rfl
  | some x => rfl

/-- `cellx_cell_replace`: returns the old value and stores the new one.
    An empty cell has no old value (runtime failure) but still stores `v`. -/
def cellReplaceOld {α : Type} (c : Option α) (v : α) : Option α × Option α :=
  match c with
  | some old => (some old, some v)
  | none => (none, some v)

theorem cellReplaceOld_after_set {α : Type} (c : Option α) (v w : α) :
    (cellReplaceOld (cellSetM c v) w).1 = some v ∧
      (cellReplaceOld (cellSetM c v) w).2 = some w := by
  unfold cellSetM cellReplaceOld
  exact ⟨rfl, rfl⟩

def refBorrowStep (s : Int) : Option Int :=
  if s < 0 then none else some (s + 1)

def refBorrowMutStep (s : Int) : Option Int :=
  if s = 0 then some (-1) else none

def refDropStep (s : Int) : Int := s - 1

theorem refBorrow2_blocksMut :
    refBorrowStep 0 = some 1 ∧ refBorrowStep 1 = some 2 ∧
      refBorrowMutStep 2 = none := by
  decide

theorem refBorrow2_dropAllowsMut :
    refDropStep (refDropStep 2) = 0 ∧
      refBorrowMutStep (refDropStep (refDropStep 2)) = some (-1) := by
  decide

structure PinM (α : Type) where
  value : α
  hooked : Bool

def pinMapM {α β : Type} (p : PinM α) (f : α → β) : β := f p.value

theorem pinMapM_ignores_hook {α β : Type} (v : α) (f : α → β)
    (hooked : Bool) :
    pinMapM { value := v, hooked := hooked } f = f v := rfl

end CellMore

/-! ## `rc.x`: Arc mapping and strong/weak lifecycle -/

namespace RcMore

structure HandleM where
  value : Nat
  strong : Int
  weak : Int

def handleNew (v : Nat) : HandleM := { value := v, strong := 1, weak := 0 }

def handleDowngrade (h : HandleM) : HandleM :=
  { h with weak := h.weak + 1 }

def handleDrop (h : HandleM) : HandleM :=
  if 0 < h.strong then { h with strong := h.strong - 1 } else h

def handleWeakDrop (h : HandleM) : HandleM :=
  if 0 < h.weak then { h with weak := h.weak - 1 } else h

def handleUpgrade (h : HandleM) : Option HandleM :=
  if h.strong ≤ 0 then none else some { h with strong := h.strong + 1 }

/-- `rc_arc_map`: new cell value, shared strong/weak counters. -/
def arcMapM (h : HandleM) (f : Nat → Nat) : HandleM :=
  { h with value := f h.value }

inductive MapOutcomeM where
  | ok (h : HandleM)
  | err (h : HandleM)

/-- `rc_arc_try_map`: on `some` build a new value over the same counters,
    on `none` return the original handle unchanged. -/
def arcTryMapM (h : HandleM) (f : Nat → Option Nat) : MapOutcomeM :=
  match f h.value with
  | some u => .ok { h with value := u }
  | none => .err h

theorem arcMapM_counts (h : HandleM) (f : Nat → Nat) :
    (arcMapM h f).strong = h.strong ∧ (arcMapM h f).weak = h.weak :=
  ⟨rfl, rfl⟩

theorem arcMapM_comp (h : HandleM) (f g : Nat → Nat) :
    arcMapM (arcMapM h g) f = arcMapM h (fun x => f (g x)) := rfl

theorem arcTryMapM_some (h : HandleM) (f : Nat → Option Nat) (u : Nat)
    (happly : f h.value = some u) :
    arcTryMapM h f = .ok { h with value := u } := by
  unfold arcTryMapM
  rw [happly]

theorem arcTryMapM_none (h : HandleM) (f : Nat → Option Nat)
    (happly : f h.value = none) :
    arcTryMapM h f = .err h := by
  unfold arcTryMapM
  rw [happly]

theorem rcLifecycle_expires (v : Nat) :
    let h := handleDrop (handleDowngrade (handleNew v))
    h.strong = 0 ∧ h.weak = 1 ∧ handleUpgrade h = none ∧
      (handleWeakDrop h).weak = 0 := by
  simp [handleNew, handleDowngrade, handleDrop, handleWeakDrop, handleUpgrade]

end RcMore

/-! ## `rc2x.x`: raw-pointer handoffs and path-less wrappers -/

namespace Rc2xMore

structure PtrM where
  items : List Nat
  pos : Nat

structure BoxM where
  value : Nat

structure ArcM where
  value : Nat
  strong : Int
  weak : Int

structure RcM where
  value : Nat
  strong : Int
  weak : Int

structure WeakM where
  cells : List Nat
  strong : Int
  weak : Int

def ptrNew (xs : List Nat) : PtrM := { items := xs, pos := 0 }

def boxAsPtr (b : BoxM) : PtrM := ptrNew [b.value]

def boxIntoRaw (b : BoxM) : PtrM := boxAsPtr b

def boxFromRaw (p : PtrM) : Option BoxM :=
  match p.items[p.pos]? with
  | some v => some { value := v }
  | none => none

theorem boxFromRaw_boxIntoRaw (b : BoxM) :
    boxFromRaw (boxIntoRaw b) = some b := by
  unfold boxFromRaw boxIntoRaw boxAsPtr ptrNew
  simp

def arcNewM (v : Nat) : ArcM := { value := v, strong := 1, weak := 0 }

def arcIntoRaw (a : ArcM) : PtrM := ptrNew [a.value]

def arcFromRaw (p : PtrM) : Option ArcM :=
  match p.items[p.pos]? with
  | some v => some (arcNewM v)
  | none => none

theorem arcFromRaw_arcIntoRaw (a : ArcM) :
    arcFromRaw (arcIntoRaw a) = some (arcNewM a.value) := by
  unfold arcFromRaw arcIntoRaw ptrNew arcNewM
  simp

def rcNewM (v : Nat) : RcM := { value := v, strong := 1, weak := 0 }

def rcIntoRaw (r : RcM) : PtrM := ptrNew [r.value]

def rcFromRaw (p : PtrM) : Option RcM :=
  match p.items[p.pos]? with
  | some v => some (rcNewM v)
  | none => none

theorem rcFromRaw_rcIntoRaw (r : RcM) :
    rcFromRaw (rcIntoRaw r) = some (rcNewM r.value) := by
  unfold rcFromRaw rcIntoRaw ptrNew rcNewM
  simp

def weakFromRaw (p : PtrM) : WeakM :=
  { cells := p.items, strong := 1, weak := 0 }

def weakIntoRaw (w : WeakM) : Int := w.strong

theorem weakFromRaw_roundtrip (p : PtrM) :
    (weakFromRaw p).cells = p.items ∧ (weakFromRaw p).strong = 1 ∧
      (weakFromRaw p).weak = 0 ∧ weakIntoRaw (weakFromRaw p) = 1 := by
  unfold weakFromRaw weakIntoRaw
  exact ⟨rfl, rfl, rfl, rfl⟩

end Rc2xMore

/-! ## `netaddr.x`: IPv4/IPv6 pure helpers, bit packing and socket records -/

namespace NetAddrMore

/-- `netaddr_ipv4_new`: validates all four octets before canonical parses.  The
    network parser's result is represented by the validated octet list. -/
def ipv4NewM (a b c d : Int) : Option (List Nat) :=
  if 0 ≤ a ∧ a ≤ 255 then
    if 0 ≤ b ∧ b ≤ 255 then
      if 0 ≤ c ∧ c ≤ 255 then
        if 0 ≤ d ∧ d ≤ 255 then
          some [a.toNat, b.toNat, c.toNat, d.toNat]
        else none
      else none
    else none
  else none

theorem ipv4NewM_some_iff (a b c d : Int) (out : List Nat) :
    ipv4NewM a b c d = some out ↔
      (0 ≤ a ∧ a ≤ 255) ∧ (0 ≤ b ∧ b ≤ 255) ∧
        (0 ≤ c ∧ c ≤ 255) ∧ (0 ≤ d ∧ d ≤ 255) ∧
        out = [a.toNat, b.toNat, c.toNat, d.toNat] := by
  unfold ipv4NewM
  by_cases ha : (0 ≤ a ∧ a ≤ 255)
  · rw [ite_eq_left ha]
    by_cases hb : (0 ≤ b ∧ b ≤ 255)
    · rw [ite_eq_left hb]
      by_cases hc : (0 ≤ c ∧ c ≤ 255)
      · rw [ite_eq_left hc]
        by_cases hd : (0 ≤ d ∧ d ≤ 255)
        · rw [ite_eq_left hd]
          constructor
          · intro h
            injection h with hEq
            exact ⟨ha, hb, hc, hd, hEq.symm⟩
          · rintro ⟨_, _, _, _, hEq⟩
            rw [hEq]
        · rw [ite_eq_right hd]
          simp [hd]
      · rw [ite_eq_right hc]
        simp [hc]
    · rw [ite_eq_right hb]
      simp [hb]
  · rw [ite_eq_right ha]
    simp [ha]

/-- `netaddr_ipv4_from_octets`: exactly the four-element list pattern enters
    the octet validator; every other list length is rejected. -/
def ipv4FromOctetsM : List Int → Option (List Nat)
  | [a, b, c, d] => ipv4NewM a b c d
  | _ => none

abbrev ipv4UnspecifiedM (a b c d : Nat) : Prop :=
  a = 0 ∧ b = 0 ∧ c = 0 ∧ d = 0

abbrev ipv4LoopbackM (a : Nat) : Prop := a = 127

abbrev ipv4BroadcastM (a b c d : Nat) : Prop :=
  a = 255 ∧ b = 255 ∧ c = 255 ∧ d = 255

abbrev ipv4MulticastM (a : Nat) : Prop := 224 ≤ a ∧ a ≤ 239

abbrev ipv4PrivateM (a b : Nat) : Prop :=
  a = 10 ∨ (a = 172 ∧ 16 ≤ b ∧ b ≤ 31) ∨ (a = 192 ∧ b = 168)

abbrev ipv4LinkLocalM (a b : Nat) : Prop := a = 169 ∧ b = 254

abbrev ipv4DocumentationM (a b c : Nat) : Prop :=
  (a = 192 ∧ b = 0 ∧ c = 2) ∨ (a = 198 ∧ b = 51 ∧ c = 100) ∨
    (a = 203 ∧ b = 0 ∧ c = 113)

abbrev ipv4BenchmarkingM (a b : Nat) : Prop := a = 198 ∧ (b = 18 ∨ b = 19)

abbrev ipv4SharedM (a b : Nat) : Prop := a = 100 ∧ 64 ≤ b ∧ b ≤ 127

abbrev ipv4ReservedM (a : Nat) : Prop := 240 ≤ a

/-- `netaddr_ipv4_is_global`: the ordered exclusion chain from the source. -/
def ipv4GlobalM (a b c d : Nat) : Bool :=
  if ipv4UnspecifiedM a b c d then false
  else if ipv4LoopbackM a then false
  else if ipv4BroadcastM a b c d then false
  else if ipv4MulticastM a then false
  else if ipv4PrivateM a b then false
  else if ipv4LinkLocalM a b then false
  else if ipv4DocumentationM a b c then false
  else if ipv4BenchmarkingM a b then false
  else if ipv4SharedM a b then false
  else if ipv4ReservedM a then false
  else true

theorem ipv4GlobalM_iff (a b c d : Nat) :
    ipv4GlobalM a b c d = true ↔
      ¬ ipv4UnspecifiedM a b c d ∧ ¬ ipv4LoopbackM a ∧
        ¬ ipv4BroadcastM a b c d ∧ ¬ ipv4MulticastM a ∧
        ¬ ipv4PrivateM a b ∧ ¬ ipv4LinkLocalM a b ∧
        ¬ ipv4DocumentationM a b c ∧ ¬ ipv4BenchmarkingM a b ∧
        ¬ ipv4SharedM a b ∧ ¬ ipv4ReservedM a := by
  unfold ipv4GlobalM
  by_cases h1 : ipv4UnspecifiedM a b c d
  · rw [ite_eq_left h1]; simp [h1]
  · rw [ite_eq_right h1]
    by_cases h2 : ipv4LoopbackM a
    · rw [ite_eq_left h2]; simp [h2]
    · rw [ite_eq_right h2]
      by_cases h3 : ipv4BroadcastM a b c d
      · rw [ite_eq_left h3]; simp [h3]
      · rw [ite_eq_right h3]
        by_cases h4 : ipv4MulticastM a
        · rw [ite_eq_left h4]; simp [h4]
        · rw [ite_eq_right h4]
          by_cases h5 : ipv4PrivateM a b
          · rw [ite_eq_left h5]; simp [h5]
          · rw [ite_eq_right h5]
            by_cases h6 : ipv4LinkLocalM a b
            · rw [ite_eq_left h6]; simp [h6]
            · rw [ite_eq_right h6]
              by_cases h7 : ipv4DocumentationM a b c
              · rw [ite_eq_left h7]; simp [h7]
              · rw [ite_eq_right h7]
                by_cases h8 : ipv4BenchmarkingM a b
                · rw [ite_eq_left h8]; simp [h8]
                · rw [ite_eq_right h8]
                  by_cases h9 : ipv4SharedM a b
                  · rw [ite_eq_left h9]
                    simp [h9]
                  · rw [ite_eq_right h9]
                    by_cases h10 : ipv4ReservedM a
                    · rw [ite_eq_left h10]
                      simp [h10]
                    · rw [ite_eq_right h10]
                      simp [h1, h2, h3, h4, h5, h6, h7, h8, h9, h10]

/-- `netaddr_ipv6_is_multicast`: only an eight-segment list is in range, and
    then the first segment must be `0xff00`..`0xffff`. -/
def ipv6MulticastM : List Nat → Bool
  | [s0, _, _, _, _, _, _, _] => decide (65280 ≤ s0 ∧ s0 ≤ 65535)
  | _ => false

theorem ipv6MulticastM_iff (s0 s1 s2 s3 s4 s5 s6 s7 : Nat) :
    ipv6MulticastM [s0, s1, s2, s3, s4, s5, s6, s7] = true ↔
      65280 ≤ s0 ∧ s0 ≤ 65535 := by
  unfold ipv6MulticastM
  rw [decide_eq_true_iff]

/-- `netaddr_ipv6_is_unicast` is the boolean negations of multicast. -/
def ipv6UnicastM (segs : List Nat) : Bool := !ipv6MulticastM segs

theorem ipv6UnicastM_iff (segs : List Nat) :
    ipv6UnicastM segs = true ↔ ipv6MulticastM segs = false := by
  unfold ipv6UnicastM
  cases h : ipv6MulticastM segs <;> simp

/-- `netaddr_ipv4_to_bits` / `netaddr_ipv4_from_bits` on nonnegative bit
    patterns: packing four bounded octets then unpacking returns them. -/
def ipv4ToBitsM (a b c d : Nat) : Nat :=
  a * 16777216 + b * 65536 + c * 256 + d

def ipv4FromBitsM (bits : Nat) : List Nat :=
  [(bits / 16777216) % 256, (bits / 65536) % 256, (bits / 256) % 256,
    bits % 256]

theorem ipv4FromBitsM_toBitsM (a b c d : Nat)
    (ha : a < 256) (hb : b < 256) (hc : c < 256) (hd : d < 256) :
    ipv4FromBitsM (ipv4ToBitsM a b c d) = [a, b, c, d] := by
  unfold ipv4FromBitsM ipv4ToBitsM
  have htop : (a * 16777216 + b * 65536 + c * 256 + d) / 16777216 = a := by
    have heq : a * 16777216 + b * 65536 + c * 256 + d
        = (b * 65536 + c * 256 + d) + 16777216 * a := by omega
    rw [heq, Nat.add_mul_div_left _ _ (by decide)]
    have hlt : b * 65536 + c * 256 + d < 16777216 := by omega
    rw [Nat.div_eq_of_lt hlt]
    omega
  have hmid : (a * 16777216 + b * 65536 + c * 256 + d) / 65536
      = a * 256 + b := by
    have heq : a * 16777216 + b * 65536 + c * 256 + d
        = (c * 256 + d) + 65536 * (a * 256 + b) := by omega
    rw [heq, Nat.add_mul_div_left _ _ (by decide)]
    have hlt : c * 256 + d < 65536 := by omega
    rw [Nat.div_eq_of_lt hlt]
    omega
  have hlow : (a * 16777216 + b * 65536 + c * 256 + d) / 256
      = a * 65536 + b * 256 + c := by
    have heq : a * 16777216 + b * 65536 + c * 256 + d
        = d + 256 * (a * 65536 + b * 256 + c) := by omega
    rw [heq, Nat.add_mul_div_left _ _ (by decide)]
    rw [Nat.div_eq_of_lt hd]
    omega
  have hmod2 : (a * 256 + b) % 256 = b := by
    have heq : a * 256 + b = b + 256 * a := by omega
    rw [heq, Nat.add_mul_mod_self_left]
    exact Nat.mod_eq_of_lt hb
  have hmod3 : (a * 65536 + b * 256 + c) % 256 = c := by
    have heq : a * 65536 + b * 256 + c = c + 256 * (a * 256 + b) := by omega
    rw [heq, Nat.add_mul_mod_self_left]
    exact Nat.mod_eq_of_lt hc
  have hmod4 : (a * 16777216 + b * 65536 + c * 256 + d) % 256 = d := by
    have heq : a * 16777216 + b * 65536 + c * 256 + d
        = d + 256 * (a * 65536 + b * 256 + c) := by omega
    rw [heq, Nat.add_mul_mod_self_left]
    exact Nat.mod_eq_of_lt hd
  rw [htop, hmid, hlow, hmod4, Nat.mod_eq_of_lt ha, hmod2, hmod3]

/-- `netaddr_ipv6_from_octets` packs byte pairs big-endian into segments and
    `netaddr_ipv6_octets` splits each segment back; a byte pair roundtrips. -/
def pairToSegmentM (a b : Nat) : Nat := a * 256 + b

def segmentToOctetsM (s : Nat) : List Nat := [s / 256, s % 256]

theorem segmentToOctets_pairToSegment (a b : Nat) (hb : b < 256) :
    segmentToOctetsM (pairToSegmentM a b) = [a, b] := by
  unfold segmentToOctetsM pairToSegmentM
  have hdiv : (a * 256 + b) / 256 = a := by
    have heq : a * 256 + b = b + 256 * a := by omega
    rw [heq, Nat.add_mul_div_left _ _ (by decide)]
    rw [Nat.div_eq_of_lt hb]
    omega
  have hmod : (a * 256 + b) % 256 = b := by
    have heq : a * 256 + b = b + 256 * a := by omega
    rw [heq, Nat.add_mul_mod_self_left]
    exact Nat.mod_eq_of_lt hb
  rw [hdiv, hmod]

def segmentsToOctetsM : List Nat → List Nat
  | [] => []
  | s :: ss => segmentToOctetsM s ++ segmentsToOctetsM ss

theorem segmentsToOctetsM_length (segs : List Nat) :
    (segmentsToOctetsM segs).length = 2 * segs.length := by
  induction segs with
  | nil => rfl
  | cons s ss ih =>
    unfold segmentsToOctetsM segmentToOctetsM
    simp only [List.length_append, List.length_cons, List.length_nil, ih]
    omega

structure SocketM where
  ip : List Nat
  port : Nat

def socketSetIpM (s : SocketM) (ip : List Nat) : SocketM :=
  { s with ip := ip }

def socketSetPortM (s : SocketM) (port : Nat) : SocketM :=
  { s with port := port }

theorem socketSetIpPortM_commute (s : SocketM) (ip : List Nat) (port : Nat) :
    socketSetPortM (socketSetIpM s ip) port =
      socketSetIpM (socketSetPortM s port) ip := rfl

/-- `netaddr_split_nonempty`: the nonempty substrings of a split. -/
def splitNonemptyM {α : Type} (parts : List (List α)) : List (List α) :=
  parts.filter (fun p => !p.isEmpty)

theorem splitNonemptyM_mem_ne_nil {α : Type} (parts : List (List α))
    (p : List α) (h : p ∈ splitNonemptyM parts) : p ≠ [] := by
  unfold splitNonemptyM at h
  have hp := (List.mem_filter.mp h).2
  intro hpNil
  rw [hpNil] at hp
  simp at hp

end NetAddrMore

/-! ## `bstr.x`: bracketed replacement, filters, byte popping and splitting -/

namespace BStrMore

/-- `bstr_string_replace_range`: bounds-checked replacement, where invalid
    ranges are represented by `none` (source: runtime failure). -/
def replaceRangeM {α : Type} (xs : List α) (start stop : Nat)
    (rep : List α) : Option (List α) :=
  if start ≤ stop ∧ stop ≤ xs.length then
    some (xs.take start ++ rep ++ xs.drop stop)
  else none

theorem replaceRangeM_valid {α : Type} (xs : List α) (start stop : Nat)
    (rep : List α) (h1 : start ≤ stop) (h2 : stop ≤ xs.length) :
    replaceRangeM xs start stop rep =
      some (xs.take start ++ rep ++ xs.drop stop) := by
  unfold replaceRangeM
  rw [ite_eq_left (show start ≤ stop ∧ stop ≤ xs.length from ⟨h1, h2⟩)]

theorem replaceRangeM_invalid {α : Type} (xs : List α) (start stop : Nat)
    (rep : List α) (h : xs.length < stop) :
    replaceRangeM xs start stop rep = none := by
  unfold replaceRangeM
  have hbad : ¬ (start ≤ stop ∧ stop ≤ xs.length) := by
    intro hc
    omega
  rw [ite_eq_right hbad]

theorem replaceRangeM_length {α : Type} (xs : List α) (start stop : Nat)
    (rep : List α) (h1 : start ≤ stop) (h2 : stop ≤ xs.length) :
    ∃ out : List α, replaceRangeM xs start stop rep = some out ∧
      out.length = start + rep.length + (xs.length - stop) := by
  refine ⟨xs.take start ++ rep ++ xs.drop stop, ?_, ?_⟩
  · exact replaceRangeM_valid xs start stop rep h1 h2
  · simp only [List.length_append, List.length_take, List.length_drop]
    have hmin : min start xs.length = start := Nat.min_eq_left (by omega)
    rw [hmin]

/-- `bstr_string_retain`: keep characters satisfying the predicate. -/
def retainM {α : Type} (xs : List α) (p : α → Bool) : List α :=
  xs.filter p

theorem retainM_length_le {α : Type} (xs : List α) (p : α → Bool) :
    (retainM xs p).length ≤ xs.length := by
  unfold retainM
  exact List.length_filter_le p xs

theorem retainM_mem {α : Type} (xs : List α) (p : α → Bool) (x : α) :
    x ∈ retainM xs p ↔ x ∈ xs ∧ p x = true := by
  unfold retainM
  exact List.mem_filter

/-- `bstr_pop_byte`: byte-list model that reads and removes the final byte. -/
def popByteM : List Nat → List Nat × Option Nat
  | [] => ([], none)
  | x :: xs =>
      match popByteM xs with
      | (pre, some last) => (x :: pre, some last)
      | (_, none) => ([], some x)

theorem popByteM_append (xs : List Nat) (b : Nat) :
    popByteM (xs ++ [b]) = (xs, some b) := by
  induction xs with
  | nil => rfl
  | cons x xs ih =>
      simp only [List.cons_append]
      unfold popByteM
      rw [ih]

/-- `bstr_pop_byte_if`: pop only when the last byte satisfies the predicate;
    otherwise leave the list untouched and return `none`. -/
def popByteIfM (xs : List Nat) (p : Nat → Bool) : List Nat × Option Nat :=
  match popByteM xs with
  | (pre, some b) => if p b = true then (pre, some b) else (xs, none)
  | (_, none) => ([], none)

theorem popByteIfM_true (xs : List Nat) (b : Nat) (p : Nat → Bool)
    (hp : p b = true) :
    popByteIfM (xs ++ [b]) p = (xs, some b) := by
  unfold popByteIfM
  rw [popByteM_append]
  change (if p b = true then (xs, some b) else (xs ++ [b], none)) =
    (xs, some b)
  rw [ite_eq_left hp]

theorem popByteIfM_false (xs : List Nat) (b : Nat) (p : Nat → Bool)
    (hp : p b = false) :
    popByteIfM (xs ++ [b]) p = (xs ++ [b], none) := by
  unfold popByteIfM
  rw [popByteM_append]
  change (if p b = true then (xs, some b) else (xs ++ [b], none)) =
    (xs ++ [b], none)
  have hnot : ¬ (p b = true) := by
    rw [hp]
    decide
  rw [ite_eq_right hnot]

/-- `bstr_split_at_checked_bytes`: in-range split returns both halves, and
    the halves recombine to the original list. -/
def splitAtM {α : Type} (xs : List α) (idx : Nat) :
    Option (List α × List α) :=
  if idx ≤ xs.length then some (xs.take idx, xs.drop idx) else none

theorem splitAtM_roundtrip {α : Type} (xs : List α) (idx : Nat)
    (l r : List α) (h : splitAtM xs idx = some (l, r)) :
    l = xs.take idx ∧ r = xs.drop idx ∧ l ++ r = xs := by
  simp only [splitAtM] at h
  by_cases hle : idx ≤ xs.length
  · rw [ite_eq_left hle] at h
    injection h with hpair
    injection hpair with hl hr
    subst hl
    subst hr
    exact ⟨rfl, rfl, List.take_append_drop idx xs⟩
  · rw [ite_eq_right hle] at h
    simp at h

/-- `bstr_resize_bytes` length contract: truncation or appending a repeated
    fill byte always yields the requested length. -/
def resizeBytesM (xs : List Nat) (n v : Nat) : List Nat :=
  if n ≤ xs.length then xs.take n
  else xs ++ List.replicate (n - xs.length) v

theorem resizeBytesM_length (xs : List Nat) (n v : Nat) :
    (resizeBytesM xs n v).length = n := by
  unfold resizeBytesM
  by_cases h : n ≤ xs.length
  · rw [ite_eq_left h]
    simp only [List.length_take]
    exact Nat.min_eq_left h
  · rw [ite_eq_right h]
    simp only [List.length_append, List.length_replicate]
    omega

end BStrMore

/-! ## `taskx.x`: `Poll::map_ok` and poll-result state -/

namespace TaskMore

inductive ResultM (α β : Type) where
  | ok (value : α)
  | err (error : β)

inductive PollResM (α β : Type) where
  | ready (value : ResultM α β)
  | pending

/-- `taskx_poll_map_ok`: transform the `ok` payload of a ready poll while
    leaving an error payload or a pending poll untouched. -/
def pollMapOkM {α β : Type} (f : α → α) :
    PollResM α β → PollResM α β
  | .ready (.ok v) => .ready (.ok (f v))
  | .ready (.err e) => .ready (.err e)
  | .pending => .pending

theorem pollMapOkM_pending {α β : Type} (f : α → α) :
    pollMapOkM f (.pending : PollResM α β) = .pending := rfl

theorem pollMapOkM_ok {α β : Type} (f : α → α) (v : α) :
    pollMapOkM f (.ready (.ok v) : PollResM α β) =
      (.ready (.ok (f v)) : PollResM α β) := rfl

theorem pollMapOkM_err {α β : Type} (f : α → α) (e : β) :
    pollMapOkM f (.ready (.err e) : PollResM α β) =
      (.ready (.err e) : PollResM α β) := rfl

theorem pollMapOkM_comp {α β : Type} (f g : α → α) (p : PollResM α β) :
    pollMapOkM f (pollMapOkM g p) = pollMapOkM (fun x => f (g x)) p := by
  cases p with
  | pending => rfl
  | ready r =>
      cases r with
      | ok v => rfl
      | err e => rfl

end TaskMore

/-! ## `vecx.x`: fallible capacity construction, indexed reads and `from_fn` -/

namespace VecMore

structure VecM (α : Type) where
  items : List α
  capacity : Nat

/-- `vecx_try_with_capacity_in`: negative capacities become `none`, otherwise
    an empty vector with the requested capacity. -/
def tryWithCapacityM {α : Type} (cap : Int) : Option (VecM α) :=
  if cap < 0 then none else some { items := [], capacity := cap.toNat }

theorem tryWithCapacityM_negative {α : Type} (cap : Int) (h : cap < 0) :
    tryWithCapacityM (α := α) cap = none := by
  unfold tryWithCapacityM
  rw [ite_eq_left h]

theorem tryWithCapacityM_nonneg {α : Type} (cap : Int) (h : ¬ cap < 0) :
    tryWithCapacityM (α := α) cap =
      some ({ items := [], capacity := cap.toNat } : VecM α) := by
  unfold tryWithCapacityM
  rw [ite_eq_right h]

/-- `vecx_get`: nonnegative indices read `items`, negative indices are absent. -/
def vecGetM {α : Type} (v : VecM α) (idx : Int) : Option α :=
  if 0 ≤ idx then v.items[idx.toNat]? else none

theorem vecGetM_negative {α : Type} (v : VecM α) (idx : Int)
    (h : idx < 0) : vecGetM v idx = none := by
  unfold vecGetM
  have hnot : ¬ (0 ≤ idx) := by omega
  rw [ite_eq_right hnot]

theorem vecGetM_some_of_lt {α : Type} (v : VecM α) (idx : Int)
    (h0 : 0 ≤ idx) (h : idx.toNat < v.items.length) :
    vecGetM v idx = some (v.items[idx.toNat]'h) := by
  unfold vecGetM
  rw [ite_eq_left h0]
  exact List.getElem?_eq_getElem h

/-- `vecx_from_fn`: the loop produces `count` items `gen i` and a capacity
    equal to the initial `with_capacity(count)`. -/
def fromFnM {α : Type} (count : Nat) (gen : Nat → α) : VecM α :=
  { items := (List.range count).map gen, capacity := count }

theorem fromFnM_length {α : Type} (count : Nat) (gen : Nat → α) :
    (fromFnM count gen).items.length = count := by
  unfold fromFnM
  simp only [List.length_map, List.length_range]

theorem fromFnM_getElem? {α : Type} (count : Nat) (gen : Nat → α) (i : Nat)
    (hi : i < count) :
    (fromFnM count gen).items[i]? = some (gen i) := by
  unfold fromFnM
  simp only [List.getElem?_map, List.getElem?_range hi, Option.map_some]

end VecMore

end XDesign.Stdlib.CompatRustMore
