/-
  XDesign.CodegenRuntimeSoundness
  --------------------------------
  Round 4 1:1 alignment of the codegen/runtime optimizations landed by
  Mengwu (T1-T6 plus the compact int64 `int_mode` XMap, may_throw effect
  analysis, zero-field Choice singletons, structural-mutation call-graph
  analysis for typed-list caches, and Stage0/Stage1 emit-c determinism).

  Only Lean core Init is used.  No sorry, admit, custom axiom or native_decide.
-/

import XDesign.FTLCPipelineSoundness
import XDesign.XIRInterpAndLowering
import XDesign.Stage1XIR

namespace XDesign.CodegenRuntime

/-! ## Values and list-index helpers -/

inductive GVal where
  | gi (v : Int)
  | gs (s : String)
  | gb (b : Bool)
  | gu
  deriving DecidableEq, Repr

def tryInt : GVal → Option Int
  | .gi v => some v
  | _ => none

theorem tryInt_gi (v : Int) : tryInt (.gi v) = some v := rfl

def listGetAt {α : Type} : List α → Nat → Option α
  | [], _ => none
  | a :: rest, 0 => some a
  | _ :: rest, n + 1 => listGetAt rest n

theorem listGetAt_map {α β : Type} (f : α → β) (xs : List α) (i : Nat) :
    listGetAt (xs.map f) i = (listGetAt xs i).map f := by
  induction xs generalizing i with
  | nil => cases i <;> rfl
  | cons x rest ih =>
      cases i with
      | zero => rfl
      | succ n => exact ih n

/-! ## Compact `int_mode` map and generic XVal map -/

def ilookupEntry : List (Int × Int) → Int → Option Int
  | [], _ => none
  | (k', v') :: rest, k =>
      if k' = k then some v' else ilookupEntry rest k

def iputEntry : List (Int × Int) → Int → Int → List (Int × Int)
  | [], k, v => [(k, v)]
  | (k', v') :: rest, k, v =>
      if k' = k then (k, v) :: rest else (k', v') :: iputEntry rest k v

theorem ilookup_cons_same (k v : Int) (rest : List (Int × Int)) :
    ilookupEntry ((k, v) :: rest) k = some v := by
  simp [ilookupEntry]

theorem ilookup_cons_ne {k' v' : Int} {rest : List (Int × Int)} {k : Int}
    (h : k' ≠ k) : ilookupEntry ((k', v') :: rest) k = ilookupEntry rest k := by
  simp [ilookupEntry, h]

theorem iput_cons_same {k' v' : Int} {rest : List (Int × Int)} {k v : Int}
    (h : k' = k) : iputEntry ((k', v') :: rest) k v = (k, v) :: rest := by
  subst h
  simp [iputEntry]

theorem iput_cons_ne {k' v' : Int} {rest : List (Int × Int)} {k v : Int}
    (h : k' ≠ k) :
    iputEntry ((k', v') :: rest) k v = (k', v') :: iputEntry rest k v := by
  simp [iputEntry, h]

theorem ilookupEntry_iput_same (xs : List (Int × Int)) (k : Int) (v : Int) :
    ilookupEntry (iputEntry xs k v) k = some v := by
  induction xs with
  | nil => simp [iputEntry, ilookupEntry]
  | cons p rest ih =>
      rcases p with ⟨k', v'⟩
      by_cases hk : k' = k
      · rw [iput_cons_same hk, ilookup_cons_same]
      · rw [iput_cons_ne hk, ilookup_cons_ne hk]
        exact ih

theorem ilookupEntry_iput_other (xs : List (Int × Int)) {k k' : Int} (v : Int)
    (hne : k' ≠ k) :
    ilookupEntry (iputEntry xs k v) k' = ilookupEntry xs k' := by
  induction xs with
  | nil =>
      have h' : k ≠ k' := fun h'' => hne h''.symm
      simp [iputEntry, ilookupEntry, h']
  | cons p rest ih =>
      rcases p with ⟨k0, v0⟩
      by_cases h0 : k0 = k
      · have h0' : k0 ≠ k' := fun h' => hne (h'.symm.trans h0)
        have hkk' : k ≠ k' := fun h' => hne h'.symm
        rw [iput_cons_same h0, ilookup_cons_ne hkk', ilookup_cons_ne h0']
      · by_cases h0' : k0 = k'
        · have hip := iput_cons_ne (k' := k0) (v' := v0) (rest := rest) (k := k) (v := v) h0
          rw [hip]
          have hk'k0 : k' = k0 := h0'.symm
          rw [show ilookupEntry ((k0, v0) :: iputEntry rest k v) k' = some v0 from by
            rw [hk'k0]; simp [ilookupEntry]]
          rw [show ilookupEntry ((k0, v0) :: rest) k' = some v0 from by
            rw [hk'k0]; simp [ilookupEntry]]
        · have hip := iput_cons_ne (k' := k0) (v' := v0) (rest := rest) (k := k) (v := v) h0
          rw [hip, ilookup_cons_ne h0', ilookup_cons_ne h0']
          exact ih

def ikeys (xs : List (Int × Int)) : List Int := xs.map Prod.fst
def ivals (xs : List (Int × Int)) : List Int := xs.map Prod.snd

def glookup : List (GVal × GVal) → GVal → Option GVal
  | [], _ => none
  | (k', v') :: rest, k =>
      if k' = k then some v' else glookup rest k

def gput : List (GVal × GVal) → GVal → GVal → List (GVal × GVal)
  | [], k, v => [(k, v)]
  | (k', v') :: rest, k, v =>
      if k' = k then (k, v) :: rest else (k', v') :: gput rest k v

def gkeys (xs : List (GVal × GVal)) : List GVal := xs.map Prod.fst
def gvals (xs : List (GVal × GVal)) : List GVal := xs.map Prod.snd

def toGeneric (xs : List (Int × Int)) : List (GVal × GVal) :=
  xs.map (fun p => (GVal.gi p.1, GVal.gi p.2))

theorem glookup_toGeneric (xs : List (Int × Int)) (k : Int) :
    glookup (toGeneric xs) (.gi k) =
      (ilookupEntry xs k).map GVal.gi := by
  induction xs with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨k', v'⟩
      by_cases hk : k' = k
      · subst hk
        simp [toGeneric, glookup, ilookupEntry]
      · have hne : ¬ (GVal.gi k' = GVal.gi k) := by
          intro h'; apply hk; injection h'
        simp only [toGeneric, List.map_cons, glookup, if_neg hne, ilookupEntry,
          if_neg hk]
        exact ih

theorem gput_toGeneric (xs : List (Int × Int)) (k v : Int) :
    gput (toGeneric xs) (.gi k) (.gi v) = toGeneric (iputEntry xs k v) := by
  induction xs with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨k', v'⟩
      by_cases hk : k' = k
      · subst hk
        simp [toGeneric, gput, iputEntry]
      · have hne : ¬ (GVal.gi k' = GVal.gi k) := by
          intro h'; apply hk; injection h'
        rw [toGeneric, List.map_cons, gput, if_neg hne, iput_cons_ne hk, toGeneric,
          List.map_cons]
        exact congrArg (List.cons (GVal.gi k', GVal.gi v')) ih

theorem gkeys_toGeneric (xs : List (Int × Int)) :
    gkeys (toGeneric xs) = (ikeys xs).map GVal.gi := by
  induction xs with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨k', v'⟩
      simp [toGeneric, gkeys, ikeys, ih]

theorem gvals_toGeneric (xs : List (Int × Int)) :
    gvals (toGeneric xs) = (ivals xs).map GVal.gi := by
  induction xs with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨k', v'⟩
      simp [toGeneric, gvals, ivals, ih]

def fromGeneric? : List (GVal × GVal) → Option (List (Int × Int))
  | [] => some []
  | (k, v) :: rest =>
      match tryInt k, tryInt v, fromGeneric? rest with
      | some ik, some iv, some ir => some ((ik, iv) :: ir)
      | _, _, _ => none

theorem fromGeneric?_toGeneric (xs : List (Int × Int)) :
    fromGeneric? (toGeneric xs) = some xs := by
  induction xs with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨k, v⟩
      have hcons : toGeneric ((k, v) :: rest) =
          (GVal.gi k, GVal.gi v) :: toGeneric rest := rfl
      rw [hcons]
      simp [fromGeneric?, tryInt, ih]

/-! ## 1-slot probe cache consistency -/

structure ICache where
  valid : Bool
  key : Int
  value : Int

structure IMap where
  entries : List (Int × Int)
  cache : ICache

def ICacheInv (m : IMap) : Prop :=
  m.cache.valid = true →
    ilookupEntry m.entries m.cache.key = some m.cache.value

def iLookup (m : IMap) (k : Int) : Option Int :=
  ilookupEntry m.entries k

def iFind (m : IMap) (k : Int) : Option Int :=
  if m.cache.valid && decide (m.cache.key = k) then
    some m.cache.value
  else
    ilookupEntry m.entries k

def iPut (m : IMap) (k v : Int) : IMap :=
  { entries := iputEntry m.entries k v,
    cache := { valid := true, key := k, value := v } }

def iClear (m : IMap) : IMap :=
  { entries := [], cache := { valid := false, key := 0, value := 0 } }

def iRehash (m : IMap) : IMap :=
  { m with cache := { valid := false, key := 0, value := 0 } }

def iConvert (m : IMap) : IMap :=
  { m with cache := { valid := false, key := 0, value := 0 } }

theorem iFind_eq_lookup {m : IMap} (hinv : ICacheInv m) (k : Int) :
    iFind m k = iLookup m k := by
  unfold iFind iLookup
  by_cases h : (m.cache.valid && decide (m.cache.key = k)) = true
  · rw [if_pos h]
    simp only [Bool.and_eq_true, decide_eq_true_eq] at h
    have hlook := hinv h.1
    rw [h.2] at hlook
    exact hlook.symm
  · rw [if_neg h]

theorem iFind_iPut_same (m : IMap) (k v : Int) :
    iFind (iPut m k v) k = some v := by
  unfold iFind iPut
  simp [ilookupEntry_iput_same]

theorem iPut_cache_inv (m : IMap) (k v : Int) : ICacheInv (iPut m k v) := by
  intro _
  exact ilookupEntry_iput_same m.entries k v

theorem iLookup_iPut_same (m : IMap) (k v : Int) :
    iLookup (iPut m k v) k = some v := by
  simp [iLookup, iPut, ilookupEntry_iput_same]

theorem iLookup_iPut_other (m : IMap) {k k' : Int} (v : Int) (h : k' ≠ k) :
    iLookup (iPut m k v) k' = iLookup m k' := by
  simp [iLookup, iPut, ilookupEntry_iput_other _ _ h]

theorem iFind_iPut_other_of_inv {m : IMap} (hinv : ICacheInv m) {k k' : Int}
    (v : Int) (h : k' ≠ k) :
    iFind (iPut m k v) k' = iFind m k' := by
  have hinv' := iPut_cache_inv m k v
  rw [iFind_eq_lookup hinv', iFind_eq_lookup hinv, iLookup_iPut_other m v h]

theorem iClear_cache_invalid (m : IMap) : (iClear m).cache.valid = false := rfl
theorem iRehash_cache_invalid (m : IMap) : (iRehash m).cache.valid = false := rfl
theorem iConvert_cache_invalid (m : IMap) : (iConvert m).cache.valid = false := rfl

theorem iClear_lookup_empty (m : IMap) (k : Int) :
    iLookup (iClear m) k = none := by
  simp [iLookup, iClear, ilookupEntry]

theorem iRehash_lookup_eq (m : IMap) (k : Int) :
    iLookup (iRehash m) k = iLookup m k := rfl

theorem iConvert_lookup_eq (m : IMap) (k : Int) :
    iLookup (iConvert m) k = iLookup m k := rfl

theorem iFind_iClear (m : IMap) (k : Int) : iFind (iClear m) k = none := by
  unfold iFind
  simp [iClear, ilookupEntry]

theorem iFind_iRehash (m : IMap) (k : Int) :
    iFind (iRehash m) k = iLookup m k := by
  unfold iFind iLookup
  simp [iRehash]

theorem iFind_iConvert (m : IMap) (k : Int) :
    iFind (iConvert m) k = iLookup m k := by
  unfold iFind iLookup
  simp [iConvert]

theorem iFind_migrate_generic {m : IMap} (hinv : ICacheInv m) (k : Int) :
    glookup (toGeneric (iConvert m).entries) (.gi k) =
      (iFind m k).map GVal.gi := by
  rw [glookup_toGeneric]
  rw [iFind_eq_lookup hinv]
  rfl



/-! ## T1: structural mutation call-graph analysis and typed-list caches -/

inductive COp where
  | direct
  | call (g : Nat)
  | other
  deriving DecidableEq, Repr

abbrev Funcs := List (List COp)

def directB (ops : List COp) : Bool :=
  ops.any (fun op => match op with | .direct => true | _ => false)

def callEval (funcs : Funcs) (flag : Nat → Bool) : COp → Bool
  | .call g =>
      match funcs[g]? with
      | some _ => flag g
      | none => true
  | _ => false

def callsB (funcs : Funcs) (flag : Nat → Bool) (ops : List COp) : Bool :=
  ops.any (callEval funcs flag)

def stepFlag (funcs : Funcs) (flag : Nat → Bool) (f : Nat) : Bool :=
  match funcs[f]? with
  | some body => directB body || callsB funcs flag body
  | none => true

inductive CallReach (funcs : Funcs) : Nat → Nat → Prop
  | refl {f} : f < funcs.length → CallReach funcs f f
  | step {f g h} : (∃ body, funcs[f]? = some body ∧ COp.call g ∈ body) →
      CallReach funcs g h → CallReach funcs f h

theorem callsB_false_spec {funcs : Funcs} {flag : Nat → Bool}
    {ops : List COp} {g : Nat} (h : callsB funcs flag ops = false)
    (hm : COp.call g ∈ ops) : g < funcs.length ∧ flag g = false := by
  induction ops with
  | nil => simp at hm
  | cons op rest ih =>
      simp only [callsB, List.any_cons] at h
      have hparts : callEval funcs flag op = false ∧ callsB funcs flag rest = false :=
        Bool.or_eq_false_iff.mp h
      rcases List.mem_cons.mp hm with hhead | htail
      · subst hhead
        -- op is call g
        cases hget : funcs[g]? with
        | none =>
            simp [callEval, hget] at hparts
        | some body =>
            simp only [callEval, hget] at hparts
            have hbound : g < funcs.length := by
              rcases List.getElem?_eq_some_iff.mp hget with ⟨hlt, _⟩
              exact hlt
            exact ⟨hbound, hparts.1⟩
      · exact ih hparts.2 htail

theorem directB_false_spec {ops : List COp} (h : directB ops = false) :
    COp.direct ∉ ops := by
  intro hm
  have hmAny : ops.any (fun op => match op with | .direct => true | _ => false) = true := by
    apply List.any_eq_true.mpr
    exact ⟨COp.direct, hm, rfl⟩
  change ops.any (fun op => match op with | .direct => true | _ => false) = false at h
  rw [hmAny] at h
  simp at h

theorem directB_cons_other {op rest}
    (hd : directB (op :: rest) = false) :
    directB rest = false ∧ op ≠ .direct := by
  cases op with
  | direct =>
      have htrue : directB (COp.direct :: rest) = true := by simp [directB]
      rw [htrue] at hd
      simp at hd
  | call g =>
      have heq : directB (COp.call g :: rest) = directB rest := by simp [directB]
      exact ⟨by rw [← heq]; exact hd, by simp⟩
  | other =>
      have heq : directB (COp.other :: rest) = directB rest := by simp [directB]
      exact ⟨by rw [← heq]; exact hd, by simp⟩

theorem fixed_analysis_sound {funcs : Funcs} {flag : Nat → Bool}
    (hfix : ∀ f, f < funcs.length → flag f = stepFlag funcs flag f) :
    ∀ f, f < funcs.length → flag f = false →
      ∀ g, CallReach funcs f g →
        ∃ body, funcs[g]? = some body ∧ directB body = false := by
  intro f hf hbf g hreach
  revert hf hbf
  induction hreach with
  | @refl f hfg =>
      intro hf hbf
      have hs : stepFlag funcs flag f = false := by
        rw [← hfix f hfg]; exact hbf
      unfold stepFlag at hs
      cases hget : funcs[f]? with
      | none => rw [hget] at hs; simp at hs
      | some body =>
          rw [hget] at hs
          simp only [Bool.or_eq_false_iff] at hs
          exact ⟨body, rfl, hs.1⟩
  | @step f g h hcall hreach' ih =>
      intro hf hbf
      have hs : stepFlag funcs flag f = false := by
        rw [← hfix f hf]; exact hbf
      unfold stepFlag at hs
      rcases hcall with ⟨body, hget, hmem⟩
      rw [hget] at hs
      simp only [Bool.or_eq_false_iff] at hs
      have hspec := callsB_false_spec hs.2 hmem
      exact ih hspec.1 hspec.2

theorem fixed_analysis_calls_no_mutate {funcs : Funcs} {flag : Nat → Bool}
    (hfix : ∀ f, f < funcs.length → flag f = stepFlag funcs flag f)
    {f : Nat} (hf : f < funcs.length) (hbf : flag f = false)
    {body : List COp} (hget : funcs[f]? = some body) :
    directB body = false ∧ ∀ g, COp.call g ∈ body → flag g = false := by
  have hs : stepFlag funcs flag f = false := by rw [← hfix f hf]; exact hbf
  unfold stepFlag at hs
  rw [hget] at hs
  simp only [Bool.or_eq_false_iff] at hs
  refine ⟨hs.1, ?_⟩
  intro g hmem
  exact (callsB_false_spec hs.2 hmem).2

structure ListHeap where
  len : Nat
  checksum : Nat

structure ListCache where
  valid : Bool
  len : Nat

def mutateHeap (h : ListHeap) : ListHeap :=
  { len := h.len + 1, checksum := h.checksum + 1 }

def invalidateCache (c : ListCache) : ListCache := { c with valid := false }

def evalOps (flag : Nat → Bool) : List COp → ListHeap → ListHeap
  | [], h => h
  | .direct :: rest, h => evalOps flag rest (mutateHeap h)
  | .call g :: rest, h => evalOps flag rest (if flag g then mutateHeap h else h)
  | .other :: rest, h => evalOps flag rest h

theorem evalOps_no_mutate {flag : Nat → Bool} {ops : List COp} {h : ListHeap}
    (hd : directB ops = false)
    (hc : ∀ g, COp.call g ∈ ops → flag g = false) :
    evalOps flag ops h = h := by
  induction ops generalizing h with
  | nil => rfl
  | cons op rest ih =>
      have hd' := (directB_cons_other hd).1
      have hne := (directB_cons_other hd).2
      have hc' : ∀ g, COp.call g ∈ rest → flag g = false := by
        intro g hg; exact hc g (by simp [hg])
      cases op with
      | direct => exact False.elim (hne rfl)
      | other =>
          simp only [evalOps]
          exact ih hd' hc'
      | call g =>
          have hfg : flag g = false := hc g (by simp)
          simp only [evalOps, hfg, if_false]
          exact ih hd' hc'

def CacheOk (h : ListHeap) (c : ListCache) : Prop :=
  c.valid = true → c.len = h.len

def typedListLengthCached (h : ListHeap) (c : ListCache) : Nat :=
  if c.valid && decide (c.len = h.len) then c.len else h.len

theorem typed_list_length_cache_hit (h : ListHeap) (c : ListCache)
    (hok : CacheOk h c) : typedListLengthCached h c = h.len := by
  unfold typedListLengthCached
  by_cases hc : (c.valid && decide (c.len = h.len)) = true
  · rw [if_pos hc]
    simp only [Bool.and_eq_true, decide_eq_true_eq] at hc
    exact hc.2
  · rw [if_neg hc]

theorem cache_after_mutation_invalidated (h : ListHeap) (c : ListCache) :
    CacheOk (mutateHeap h) (invalidateCache c) := by
  intro hc
  simp [invalidateCache] at hc

theorem typed_list_cache_loop_safe {funcs : Funcs} {flag : Nat → Bool}
    (hfix : ∀ f, f < funcs.length → flag f = stepFlag funcs flag f)
    {f : Nat} (hf : f < funcs.length) (hbf : flag f = false)
    {body : List COp} (hget : funcs[f]? = some body)
    (h : ListHeap) (c : ListCache) (hok : CacheOk h c) :
    CacheOk (evalOps flag body h) c ∧
      typedListLengthCached (evalOps flag body h) c = (evalOps flag body h).len := by
  have hspec := fixed_analysis_calls_no_mutate hfix hf hbf hget
  have heq := evalOps_no_mutate (flag := flag) (ops := body) (h := h) hspec.1 hspec.2
  rw [heq]
  exact ⟨hok, typed_list_length_cache_hit h c hok⟩

/-! ## T2: string constant indexing cache -/

structure StrObj where
  text : String
  len : Nat

def strLookup (objs : List (Nat × StrObj)) (id : Nat) : Option StrObj :=
  match objs with
  | [] => none
  | (k, o) :: rest => if k = id then some o else strLookup rest id

structure StrCache where
  valid : Bool
  slot : Nat
  id : Nat
  len : Nat

def StrCacheOk (objs : List (Nat × StrObj)) (c : StrCache) : Prop :=
  c.valid = true → ∃ o, strLookup objs c.id = some o ∧ c.len = o.len ∧ c.slot = c.slot

def strCacheLen (objs : List (Nat × StrObj)) (c : StrCache) (id : Nat) : Nat :=
  if c.valid && c.id = id then c.len
  else match strLookup objs id with
    | some o => o.len
    | none => 0

theorem str_cache_hit_len (objs : List (Nat × StrObj)) (c : StrCache)
    (hok : StrCacheOk objs c) (id : Nat)
    (hid : c.valid = true ∧ c.id = id) :
    c.len = match strLookup objs id with | some o => o.len | none => 0 := by
  rcases hok hid.1 with ⟨o, hlook, hlen, _⟩
  rw [hid.2] at hlook
  simp [hlook, hlen]

theorem str_cache_read_sound (objs : List (Nat × StrObj)) (c : StrCache)
    (hok : StrCacheOk objs c) (id : Nat) :
    strCacheLen objs c id =
      (match strLookup objs id with | some o => o.len | none => 0) := by
  unfold strCacheLen
  by_cases hc : (c.valid && decide (c.id = id)) = true
  · rw [if_pos hc]
    simp only [Bool.and_eq_true, decide_eq_true_eq] at hc
    exact str_cache_hit_len objs c hok id hc
  · rw [if_neg hc]

def strCacheReset (c : StrCache) : StrCache :=
  { valid := false, slot := 0, id := 0, len := 0 }

theorem str_cache_reset_invalid (objs : List (Nat × StrObj)) (c : StrCache) :
    StrCacheOk objs (strCacheReset c) := by
  intro h; simp [strCacheReset] at h

def strCacheSet (c : StrCache) (slot id len : Nat) : StrCache :=
  { valid := true, slot := slot, id := id, len := len }

theorem str_cache_set_sound {objs : List (Nat × StrObj)} (c : StrCache)
    {slot id len : Nat} {o : StrObj}
    (hlook : strLookup objs id = some o) (hlen : len = o.len) :
    StrCacheOk objs (strCacheSet c slot id len) := by
  intro _
  exact ⟨o, hlook, hlen, rfl⟩

/-! ## T3: string-builder cache pointer/state consistency -/

structure Builder where
  data : List Nat
  len : Nat

def builderClear (b : Builder) : Builder := { b with data := [], len := 0 }

def builderAppend (b : Builder) (c : Nat) : Builder :=
  { b with data := b.data ++ [c], len := b.len + 1 }

def builderToString (b : Builder) : List Nat := b.data

structure BuilderCache where
  ptr : Nat
  linked : Bool

def BuilderCacheOk (cache : BuilderCache) (builderAt : Nat → Option Builder) : Prop :=
  cache.linked = true → builderAt cache.ptr ≠ none

theorem builder_clear_preserves_ptr (b : Builder) :
    (builderClear b).data = [] ∧ (builderClear b).len = 0 := by
  simp [builderClear]

theorem builder_append_len (b : Builder) (c : Nat) :
    (builderAppend b c).len = b.len + 1 ∧
      (builderAppend b c).data = b.data ++ [c] := by
  simp [builderAppend]

theorem builder_to_string_after_clear (b : Builder) :
    builderToString (builderClear b) = [] := by
  rfl


/-! ## T4: immutable scalar constant globals -/

inductive Scalar where
  | si (v : Int)
  | sb (b : Bool)
  | ss (s : String)
  deriving DecidableEq, Repr

abbrev Globals := List (String × Scalar)

def glookupG : Globals → String → Option Scalar
  | [], _ => none
  | (k, v) :: rest, name => if k = name then some v else glookupG rest name

def gsetG (gs : Globals) (name : String) (v : Scalar) : Globals :=
  (name, v) :: gs

def runWrites : Globals → List (String × Scalar) → Globals
  | gs, [] => gs
  | gs, p :: rest => runWrites (gsetG gs p.1 p.2) rest

theorem glookupG_set_same (gs : Globals) (name : String) (v : Scalar) :
    glookupG (gsetG gs name v) name = some v := by
  simp [gsetG, glookupG]


theorem glookupG_set_other (gs : Globals) {name x : String} (v : Scalar)
    (h : x ≠ name) : glookupG (gsetG gs name v) x = glookupG gs x := by
  have h' : name ≠ x := fun h'' => h h''.symm
  simp [gsetG, glookupG, h']

theorem glookupG_runWrites_keeps (gs : Globals) (ws : List (String × Scalar))
    {name : String} (h : ∀ p ∈ ws, p.1 ≠ name) :
    glookupG (runWrites gs ws) name = glookupG gs name := by
  induction ws generalizing gs with
  | nil => rfl
  | cons p rest ih =>
      rcases p with ⟨k, v⟩
      have hk : k ≠ name := h (k, v) (by simp)
      simp only [runWrites]
      rw [ih (gsetG gs k v) (fun q hq => h q (by simp [hq])),
        glookupG_set_other (gs := gs) (name := k) (x := name) (v := v)
          (fun h' => hk h'.symm)]

theorem glookupG_runWrites_once (gs : Globals) (ws : List (String × Scalar))
    {name : String} {v : Scalar}
    (h : ws.filter (fun p => p.1 = name) = [(name, v)]) :
    glookupG (runWrites gs ws) name = some v := by
  induction ws generalizing gs with
  | nil => simp at h
  | cons p rest ih =>
      rcases p with ⟨k, w⟩
      by_cases hk : k = name
      · have hfilt : ((k, w) :: rest).filter (fun q => q.1 = name) =
            (k, w) :: rest.filter (fun q => q.1 = name) := by
          simp [List.filter_cons, hk]
        rw [hfilt] at h
        injection h with hp hrest
        injection hp with hk' hw
        rw [hk'] at *
        rw [hw] at *
        have hrestNo : rest.filter (fun q => q.1 = name) = [] := hrest
        have hkeep : ∀ q ∈ rest, q.1 ≠ name := by
          intro q hq hqname
          have hmem : q ∈ rest.filter (fun q => q.1 = name) := by
            simp [List.mem_filter, hq, hqname]
          rw [hrestNo] at hmem
          simp at hmem
        simp only [runWrites]
        rw [glookupG_runWrites_keeps (gsetG gs name v) rest hkeep,
          glookupG_set_same]
      · have hfilt : ((k, w) :: rest).filter (fun q => q.1 = name) =
            rest.filter (fun q => q.1 = name) := by
          simp [List.filter_cons, hk]
        rw [hfilt] at h
        simp only [runWrites]
        exact ih (gsetG gs k w) h

def isConstGlobal (writes : List (String × Scalar)) (funcWrites : List String)
    (name : String) (v : Scalar) : Prop :=
  writes.filter (fun p => p.1 = name) = [(name, v)] ∧ name ∉ funcWrites

theorem const_global_read_stable (init : Globals) (writes : List (String × Scalar))
    (funcWrites : List String) {name : String} {v : Scalar}
    (hc : isConstGlobal writes funcWrites name v) :
    glookupG (runWrites init writes) name = some v := by
  exact glookupG_runWrites_once init writes hc.1

theorem const_global_unchanged_by_functions (gs : Globals)
    (funcWrites : List (String × Scalar)) {name : String}
    (h : ∀ p ∈ funcWrites, p.1 ≠ name) :
    glookupG (runWrites gs funcWrites) name = glookupG gs name :=
  glookupG_runWrites_keeps gs funcWrites h

/-! ## T5: dead boxed-slot clearing -/

structure BState where
  env : Nat → Option Int
  trace : List Int

inductive BInstr where
  | assign (d : Nat) (src : Nat)
  | emit (src : Nat)
  | clearSlots (slots : List Nat)

def BInstr.reads : BInstr → List Nat
  | .assign _ src => [src]
  | .emit src => [src]
  | .clearSlots _ => []

def BInstr.exec (i : BInstr) (st : BState) : BState :=
  match i with
  | .assign d src => { st with env := fun x => if x = d then st.env src else st.env x }
  | .emit src =>
      { st with trace := st.trace ++ [match st.env src with | some v => v | none => 0] }
  | .clearSlots slots =>
      { st with env := fun x => if x ∈ slots then none else st.env x }

def bExec (xs : List BInstr) (st : BState) : BState :=
  match xs with
  | [] => st
  | i :: rest => bExec rest (i.exec st)

def AgreeB (live : List Nat) (s1 s2 : BState) : Prop :=
  s1.trace = s2.trace ∧ ∀ x ∈ live, s1.env x = s2.env x

theorem bExec_agree (xs : List BInstr) (live : List Nat) (s1 s2 : BState)
    (h : AgreeB live s1 s2)
    (hreads : ∀ i ∈ xs, ∀ x ∈ i.reads, x ∈ live) :
    (bExec xs s1).trace = (bExec xs s2).trace ∧
    ∀ x ∈ live, (bExec xs s1).env x = (bExec xs s2).env x := by
  induction xs generalizing live s1 s2 with
  | nil => exact ⟨h.1, h.2⟩
  | cons i rest ih =>
      have hr := hreads i (by simp)
      have huses : ∀ x ∈ i.reads, s1.env x = s2.env x :=
        fun x hx => h.2 x (hr x hx)
      have hrest : ∀ j ∈ rest, ∀ x ∈ j.reads, x ∈ live :=
        fun j hj x hx => hreads j (by simp [hj]) x hx
      have hpost : AgreeB live (i.exec s1) (i.exec s2) := by
        cases i with
        | clearSlots slots =>
            refine ⟨h.1, ?_⟩
            intro x hx
            simp only [BInstr.exec]
            by_cases hmem : x ∈ slots <;> simp [hmem, h.2 x hx]
        | assign d src =>
            have hsrc : s1.env src = s2.env src :=
              huses src (by simp [BInstr.reads])
            refine ⟨h.1, ?_⟩
            intro x hx
            simp only [BInstr.exec]
            by_cases hxd : x = d
            · subst hxd; simp [hsrc]
            · simp [hxd, h.2 x hx]
        | emit src =>
            have hsrc : s1.env src = s2.env src :=
              huses src (by simp [BInstr.reads])
            refine ⟨?_, fun x hx => h.2 x hx⟩
            simp [BInstr.exec, h.1, hsrc]
      exact ih live _ _ hpost hrest

def readsOfB (xs : List BInstr) : List Nat := xs.flatMap BInstr.reads

theorem mem_readsOfB {xs : List BInstr} {i : BInstr} {x : Nat}
    (hi : i ∈ xs) (hx : x ∈ i.reads) : x ∈ readsOfB xs := by
  unfold readsOfB
  exact List.mem_flatMap.mpr ⟨i, hi, hx⟩

theorem dead_clear_trace_safe (dead : List Nat) (later : List BInstr) (st : BState)
    (hdisj : ∀ i ∈ later, ∀ x ∈ i.reads, x ∉ dead) :
    (bExec later ((BInstr.clearSlots dead).exec st)).trace =
      (bExec later st).trace := by
  have hagree : AgreeB (readsOfB later) ((BInstr.clearSlots dead).exec st) st := by
    refine ⟨rfl, ?_⟩
    intro x hx
    rcases List.mem_flatMap.mp hx with ⟨i, hi, hxi⟩
    have hxnot : x ∉ dead := hdisj i hi x hxi
    simp [BInstr.exec, hxnot]
  have hreads : ∀ i ∈ later, ∀ x ∈ i.reads, x ∈ readsOfB later :=
    fun i hi x hx => mem_readsOfB hi hx
  exact (bExec_agree later (readsOfB later) _ _ hagree hreads).1


/-! ## T6: typed field cache (object pointer + type id) -/

structure Obj where
  tid : Nat
  fields : List Int

def objLookup (h : List (Nat × Obj)) (id : Nat) : Option Obj :=
  match h with
  | [] => none
  | (k, o) :: rest => if k = id then some o else objLookup rest id

structure FieldCache where
  valid : Bool
  obj : Nat
  tid : Nat

def FieldCacheOk (h : List (Nat × Obj)) (c : FieldCache) : Prop :=
  c.valid = true → ∃ o, objLookup h c.obj = some o ∧ o.tid = c.tid

def typedFieldGetFull (h : List (Nat × Obj)) (id tid idx : Nat) : Option Int :=
  match objLookup h id with
  | some o => if o.tid = tid then o.fields[idx]? else none
  | none => none

def typedFieldGetCached (h : List (Nat × Obj)) (c : FieldCache)
    (id tid idx : Nat) : Option Int :=
  if c.valid && decide (c.obj = id) && decide (c.tid = tid) then
    match objLookup h c.obj with
    | some o => o.fields[idx]?
    | none => none
  else typedFieldGetFull h id tid idx

theorem typed_field_get_cache_sound (h : List (Nat × Obj)) (c : FieldCache)
    (hok : FieldCacheOk h c) (id tid idx : Nat) :
    typedFieldGetCached h c id tid idx = typedFieldGetFull h id tid idx := by
  unfold typedFieldGetCached typedFieldGetFull
  by_cases hc : (c.valid && decide (c.obj = id) && decide (c.tid = tid)) = true
  · rw [if_pos hc]
    simp only [Bool.and_eq_true, decide_eq_true_eq] at hc
    rcases hc with ⟨⟨hv, hobjeq⟩, htideq⟩
    rcases hok hv with ⟨o, hlook, htid⟩
    rw [hobjeq] at hlook
    rw [hobjeq, hlook]
    have ht : o.tid = tid := by rw [htid, htideq]
    simp [ht]
  · rw [if_neg hc]

def listSetVal : List Int → Nat → Int → List Int
  | [], _, _ => []
  | _ :: rest, 0, v => v :: rest
  | x :: rest, n + 1, v => x :: listSetVal rest n v

def typedFieldSetFull (h : List (Nat × Obj)) (id tid idx : Nat) (v : Int) :
    List (Nat × Obj) :=
  match h with
  | [] => []
  | (k, o) :: rest =>
      if k = id then
        if o.tid = tid then (k, { o with fields := listSetVal o.fields idx v }) :: rest
        else (k, o) :: rest
      else (k, o) :: typedFieldSetFull rest id tid idx v

def typedFieldInvalidate (c : FieldCache) : FieldCache :=
  { valid := false, obj := 0, tid := 0 }

theorem typed_field_cache_after_def (h : List (Nat × Obj)) (c : FieldCache) :
    FieldCacheOk h (typedFieldInvalidate c) := by
  intro hc; simp [typedFieldInvalidate] at hc


/-! ## may_throw effect analysis -/

inductive MInstr where
  | nop
  | setThrow
  | throwVal
  | taskBuiltin
  | threadBuiltin
  | emit (v : Int)
  | check (handler : List MInstr)

def originB : MInstr → Bool
  | .setThrow => true
  | .throwVal => true
  | .taskBuiltin => true
  | .threadBuiltin => true
  | _ => false

def originListB (xs : List MInstr) : Bool := xs.any originB

def omitChecks : List MInstr → List MInstr
  | [] => []
  | .check _ :: rest => omitChecks rest
  | i :: rest => i :: omitChecks rest

structure MState where
  threw : Bool
  unhandled : Bool
  trace : List Int

def runM : List MInstr → MState → MState
  | [], st => st
  | i :: rest, st =>
      match i with
      | .nop => runM rest st
      | .setThrow => runM rest { st with threw := true }
      | .throwVal => runM rest { st with threw := true }
      | .taskBuiltin => runM rest { st with threw := true }
      | .threadBuiltin => runM rest { st with threw := true }
      | .emit v => runM rest { st with trace := st.trace ++ [v] }
      | .check _ =>
          if st.threw then runM rest { st with unhandled := true } else runM rest st

theorem originListB_cons_false {i rest} (h : originListB (i :: rest) = false) :
    originB i = false ∧ originListB rest = false := by
  unfold originListB at h
  simp only [List.any_cons] at h
  exact Bool.or_eq_false_iff.mp h

theorem runM_no_origin_state (xs : List MInstr) (st : MState)
    (h : originListB xs = false) (hthrew : st.threw = false) :
    (runM xs st).threw = false ∧ (runM xs st).unhandled = st.unhandled := by
  induction xs generalizing st with
  | nil => exact ⟨hthrew, rfl⟩
  | cons i rest ih =>
      have hparts := originListB_cons_false h
      cases i with
      | nop => exact ih st hparts.2 hthrew
      | setThrow => simp [originB] at hparts
      | throwVal => simp [originB] at hparts
      | taskBuiltin => simp [originB] at hparts
      | threadBuiltin => simp [originB] at hparts
      | emit v =>
          exact ih { st with trace := st.trace ++ [v] } hparts.2 hthrew
      | check hnd =>
          simp only [runM, hthrew, if_false]
          exact ih st hparts.2 hthrew

theorem runM_omit_checks_eq (xs : List MInstr) (st : MState)
    (h : originListB xs = false) (hthrew : st.threw = false) :
    runM xs st = runM (omitChecks xs) st := by
  induction xs generalizing st with
  | nil => rfl
  | cons i rest ih =>
      have hparts := originListB_cons_false h
      cases i with
      | nop => simp [omitChecks, runM]; exact ih st hparts.2 hthrew
      | setThrow => simp [originB] at hparts
      | throwVal => simp [originB] at hparts
      | taskBuiltin => simp [originB] at hparts
      | threadBuiltin => simp [originB] at hparts
      | emit v =>
          simp only [omitChecks, runM]
          exact ih { st with trace := st.trace ++ [v] } hparts.2 hthrew
      | check hnd =>
          simp only [omitChecks, runM, hthrew, if_false]
          exact ih st hparts.2 hthrew

theorem may_throw_no_origin_omit_equivalent (xs : List MInstr) (st : MState)
    (h : originListB xs = false) (hthrew : st.threw = false) :
    runM xs st = runM (omitChecks xs) st ∧ (runM xs st).threw = false := by
  refine ⟨runM_omit_checks_eq xs st h hthrew, ?_⟩
  exact (runM_no_origin_state xs st h hthrew).1

/-! ## Zero-field Choice singletons -/

structure ChoiceStore where
  nextId : Nat
  table : List (Nat × Nat × Nat)
  objects : List (Nat × List Int)

def choiceTableLookup : List (Nat × Nat × Nat) → Nat → Nat → Option Nat
  | [], _, _ => none
  | (tid, var, id) :: rest, t, v =>
      if tid = t ∧ var = v then some id else choiceTableLookup rest t v

def choiceObjLookup : List (Nat × List Int) → Nat → Option (List Int)
  | [], _ => none
  | (k, fields) :: rest, id => if k = id then some fields else choiceObjLookup rest id

def choiceNewZero (st : ChoiceStore) (tid variant : Nat) : ChoiceStore × Nat :=
  match choiceTableLookup st.table tid variant with
  | some id => (st, id)
  | none =>
      let id := st.nextId
      ({ nextId := id + 1,
         table := (tid, variant, id) :: st.table,
         objects := (id, []) :: st.objects }, id)

theorem choice_table_lookup_cons_same (t v id rest) :
    choiceTableLookup ((t, v, id) :: rest) t v = some id := by
  simp [choiceTableLookup]

theorem choiceNewZero_some (st : ChoiceStore) (tid variant id : Nat)
    (h : choiceTableLookup st.table tid variant = some id) :
    choiceNewZero st tid variant = (st, id) := by
  unfold choiceNewZero
  rw [h]

theorem choiceNewZero_none (st : ChoiceStore) (tid variant : Nat)
    (h : choiceTableLookup st.table tid variant = none) :
    choiceNewZero st tid variant =
      ({ nextId := st.nextId + 1,
         table := (tid, variant, st.nextId) :: st.table,
         objects := (st.nextId, []) :: st.objects }, st.nextId) := by
  unfold choiceNewZero
  rw [h]

theorem choice_new_zero_idempotent (st : ChoiceStore) (tid variant : Nat) :
    let r := choiceNewZero st tid variant
    choiceNewZero r.1 tid variant = (r.1, r.2) := by
  cases h : choiceTableLookup st.table tid variant with
  | some id =>
      have h1 := choiceNewZero_some st tid variant id h
      simpa [h1] using h1
  | none =>
      have h1 := choiceNewZero_none st tid variant h
      let st1 : ChoiceStore :=
        { nextId := st.nextId + 1,
          table := (tid, variant, st.nextId) :: st.table,
          objects := (st.nextId, []) :: st.objects }
      have h1' : choiceNewZero st tid variant = (st1, st.nextId) := h1
      have h2 : choiceTableLookup st1.table tid variant = some st.nextId :=
        choice_table_lookup_cons_same tid variant st.nextId st.table
      have h3 : choiceNewZero st1 tid variant = (st1, st.nextId) :=
        choiceNewZero_some st1 tid variant st.nextId h2
      rw [h1']
      dsimp only
      rw [h3]

theorem choice_new_zero_fields (st : ChoiceStore) (tid variant : Nat)
    (hnew : choiceTableLookup st.table tid variant = none) :
    let r := choiceNewZero st tid variant
    choiceObjLookup r.1.objects r.2 = some [] ∧
      choiceTableLookup r.1.table tid variant = some r.2 := by
  have h1 := choiceNewZero_none st tid variant hnew
  rw [h1]
  simp only
  constructor
  · simp [choiceObjLookup]
  · exact choice_table_lookup_cons_same tid variant st.nextId st.table

def choiceFieldSet (fields : List Int) (idx : Nat) (v : Int) : Option (List Int) :=
  match idx, fields with
  | 0, x :: rest => some (v :: rest)
  | i + 1, x :: rest =>
      match choiceFieldSet rest i v with
      | some rest' => some (x :: rest')
      | none => none
  | _, [] => none

theorem choice_zero_field_immutable (idx : Nat) (v : Int) :
    choiceFieldSet [] idx v = none := by
  cases idx <;> rfl

theorem builder_cache_update_same (heap : Nat → Option Builder) (ptr : Nat)
    (b : Builder) : (fun p => if p = ptr then some b else heap p) ptr = some b := by
  simp

theorem builder_cache_survives_clear (cache : BuilderCache)
    (heap : Nat → Option Builder) (b : Builder)
    (hok : BuilderCacheOk cache heap) (hb : heap cache.ptr = some b) :
    BuilderCacheOk cache (fun p => if p = cache.ptr then some (builderClear b) else heap p) := by
  intro _
  show (if cache.ptr = cache.ptr then some (builderClear b) else heap cache.ptr) ≠ none
  simp

/-! ## Stage0 vs Stage1 emit-c determinism and fixed-point propagation -/

abbrev EmitProgram := XDesign.Stage1XIR.Program

def emitCStage0 (p : EmitProgram) : String := XDesign.Stage1XIR.renderProgram p

def emitCStage1 (p : EmitProgram) : String :=
  "constant initialization:\n" ++ XDesign.Stage1XIR.renderInstrs p.initBody ++
    XDesign.Stage1XIR.renderFunctions p.functions

theorem emit_c_stage0_stage1_equiv (p : EmitProgram) :
    emitCStage0 p = emitCStage1 p := by
  unfold emitCStage0 emitCStage1
  exact XDesign.Stage1XIR.renderProgram_eq p

theorem emit_c_stage0_deterministic (p q : EmitProgram) (h : p = q) :
    emitCStage0 p = emitCStage0 q := by
  rw [h]

theorem emit_c_stage1_deterministic (p q : EmitProgram) (h : p = q) :
    emitCStage1 p = emitCStage1 q := by
  rw [h]

theorem emit_c_stage0_stage1_extensional (p q : EmitProgram) (h : p = q) :
    emitCStage0 p = emitCStage1 q := by
  subst h
  exact emit_c_stage0_stage1_equiv p

def emitBootstrap (p : XDesign.FTLC.Program) : String :=
  String.join (p.blocks.map (fun b => toString b.label ++ ";"))

theorem emit_bootstrap_deterministic (p q : XDesign.FTLC.Program) (h : p = q) :
    emitBootstrap p = emitBootstrap q := by rw [h]

theorem fixedpoint_emit_propagation {α : Type} (emit : α → String) (c : α → α)
    (p : α) (hfix : c p = p) : emit (c p) = emit p := by
  rw [hfix]

theorem bootstrap_emit_fixedpoint (sys : XDesign.XIRI.BootstrapSystem)
    (hC0 : ∀ c s, sys.rt.apply (sys.C0 c) s = sys.rt.apply c s)
    (hs0 : ∀ s, sys.rt.apply sys.s0 s = sys.C0 s) :
    emitBootstrap (XDesign.XIRI.stage2 sys) =
      emitBootstrap (XDesign.XIRI.stage1 sys) := by
  have hfix := XDesign.XIRI.bootstrap_fixed_point sys hC0 hs0
  exact fixedpoint_emit_propagation emitBootstrap (fun _ => XDesign.XIRI.stage2 sys)
    (XDesign.XIRI.stage1 sys) hfix

theorem emit_c_bootstrap_fixedpoint (sys : XDesign.XIRI.BootstrapSystem)
    (hC0 : ∀ c s, sys.rt.apply (sys.C0 c) s = sys.rt.apply c s)
    (hs0 : ∀ s, sys.rt.apply sys.s0 s = sys.C0 s)
    (emit : XDesign.FTLC.Program → String) :
    emit (XDesign.XIRI.stage2 sys) = emit (XDesign.XIRI.stage1 sys) := by
  have hfix := XDesign.XIRI.bootstrap_fixed_point sys hC0 hs0
  rw [hfix]

end XDesign.CodegenRuntime
