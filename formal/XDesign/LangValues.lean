/-
  XDesign.LangValues
  ------------------
  Typed values of the X language surface fragment:

    * value types `integer`, `boolean`, `unit`, `string`, `error`,
      homogeneous lists `[T]`, nominal records `record R`, nominal choice
      types `choice C`, and first-order function signatures
      `function(A, B) -> C` (represented by the `TyList` parameter list);
    * nominal declarations `record R { ... }` and `choice C { tag(field: T), ... }`
      collected in a `TypeEnv`;
    * runtime values `Val` (integers, booleans, unit, strings, error values,
      lists, record values, choice-variant values);
    * the declarative value-typing relation `ValHasType` and its executable
      checker `valHasType?`, proved sound and complete:
      `valHasType?_iff : valHasType? te v t = true ↔ ValHasType te v t`;
    * a scope-aligned value-list relation `ValsHaveType` (used by function
      calls and list literals);
    * the built-in error value `builtinError`.

  This file is the shared foundation for `LangFunctions`, `LangRecords` and
  `LangExceptions`.  It is a strict, first-order value model: functions are
  modelled in `LangFunctions` through a function table (including recursion),
  not as first-class `Val` constructors.
-/
namespace XDesign.Lang.Values

/-
  Value types of the X surface fragment.
-/
mutual
inductive Ty where
  | integer
  | boolean
  | unit
  | string
  | error
  | list (elem : Ty)
  | record (name : String)
  | choice (name : String)
  | func (params : TyList) (ret : Ty)
inductive TyList where
  | nil
  | cons (head : Ty) (tail : TyList)
end

deriving instance Repr for Ty, TyList
deriving instance BEq for Ty, TyList
deriving instance DecidableEq for Ty, TyList

/-- Convert a `TyList` (function-signature parameter list) to a `List Ty`. -/
def TyList.toList : TyList → List Ty
  | .nil => []
  | .cons a as => a :: TyList.toList as

/-- Field declaration `name: ty`, e.g. `name: string` in `record Person`. -/
structure FieldDecl where
  name : String
  ty : Ty
  deriving Repr, BEq, DecidableEq

/-- `record R { f1: T1, f2: T2, ... }` (fields in declaration order). -/
structure RecordDecl where
  name : String
  fields : List FieldDecl
  deriving Repr, BEq, DecidableEq

/-- One variant `tag(field: T, ...)` of a choice declaration. -/
structure VariantDecl where
  tag : String
  fields : List FieldDecl
  deriving Repr, BEq, DecidableEq

/-- `choice C { t1(...), t2(...), ... }`. -/
structure ChoiceDecl where
  name : String
  variants : List VariantDecl
  deriving Repr, BEq, DecidableEq

/-- Nominal type declarations visible to a program. -/
structure TypeEnv where
  records : List RecordDecl := []
  choices : List ChoiceDecl := []
  deriving Repr, BEq, DecidableEq

namespace TypeEnv

/-- Look up `record name`; first match wins (duplicate declarations are
    rejected by a well-formedness assumption on environments). -/
def findRecord (te : TypeEnv) (name : String) : Option RecordDecl :=
  te.records.find? (fun r => decide (r.name = name))

/-- Look up variant `tag` of choice `cname`. -/
def findVariant (te : TypeEnv) (cname tag : String) : Option VariantDecl :=
  match te.choices.find? (fun c => decide (c.name = cname)) with
  | none => none
  | some c => c.variants.find? (fun v => decide (v.tag = tag))

theorem findRecord_mem {te : TypeEnv} {name : String} {rd : RecordDecl}
    (h : te.findRecord name = some rd) : rd ∈ te.records := by
  unfold findRecord at h
  exact List.mem_of_find?_eq_some h

theorem findVariant_mem {te : TypeEnv} {cname tag : String} {vd : VariantDecl}
    (h : te.findVariant cname tag = some vd) :
    ∃ c ∈ te.choices, c.name = cname ∧ vd ∈ c.variants := by
  unfold findVariant at h
  cases hc : te.choices.find? (fun c => decide (c.name = cname)) with
  | none => simp [hc] at h
  | some c =>
      have hcmem : c ∈ te.choices := List.mem_of_find?_eq_some hc
      have hcname : c.name = cname := by
        have := List.find?_some hc
        simpa using this
      simp only [hc] at h
      have hvmem : vd ∈ c.variants := List.mem_of_find?_eq_some h
      exact ⟨c, hcmem, hcname, hvmem⟩

end TypeEnv

/-- Runtime values.  Field/value lists preserve declaration order. -/
inductive Val where
  | vint (n : Int)
  | vbool (b : Bool)
  | vunit
  | vstr (s : String)
  | verror (message : String)
  | vlist (xs : List Val)
  | vrecord (name : String) (fields : List Val)
  | vchoice (name tag : String) (fields : List Val)
  deriving Repr, BEq

/-- The default value thrown by a failed runtime check (`div`, incomplete
    `when`, assignment to an immutable binding). -/
def builtinError : Val := .verror "runtime error"

/- Structural equality on runtime values, defined by recursion so that it
   reduces definitionally on concrete values (the derived `BEq Val` instance
   is opaque to the kernel). -/
mutual
def valEq : Val → Val → Bool
  | .vint a, .vint b => decide (a = b)
  | .vbool a, .vbool b => decide (a = b)
  | .vunit, .vunit => true
  | .vstr a, .vstr b => decide (a = b)
  | .verror a, .verror b => decide (a = b)
  | .vlist xs, .vlist ys => valEqList xs ys
  | .vrecord n1 f1, .vrecord n2 f2 => decide (n1 = n2) && valEqList f1 f2
  | .vchoice n1 t1 f1, .vchoice n2 t2 f2 =>
      decide (n1 = n2) && decide (t1 = t2) && valEqList f1 f2
  | _, _ => false

def valEqList : List Val → List Val → Bool
  | [], [] => true
  | a :: as, b :: bs => valEq a b && valEqList as bs
  | _, _ => false
end

mutual
/-- Structural size of a value (used for well-founded induction). -/
def Val.size : Val → Nat
  | .vint _ => 1
  | .vbool _ => 1
  | .vunit => 1
  | .vstr _ => 1
  | .verror _ => 1
  | .vlist xs => 1 + ValList.size xs
  | .vrecord _ fs => 1 + ValList.size fs
  | .vchoice _ _ fs => 1 + ValList.size fs

def ValList.size : List Val → Nat
  | [] => 0
  | v :: vs => Val.size v + ValList.size vs + 1
end

theorem ValList.size_ge_mem {v : Val} {xs : List Val} (h : v ∈ xs) :
    Val.size v + 1 ≤ ValList.size xs := by
  induction xs with
  | nil => cases h
  | cons x rest ih =>
      simp only [ValList.size]
      rw [List.mem_cons] at h
      rcases h with rfl | hmem
      · omega
      · have := ih hmem; omega

theorem Val.size_mem_list {v : Val} {xs : List Val} (h : v ∈ xs) :
    Val.size v < Val.size (.vlist xs) := by
  simp only [Val.size]
  have := ValList.size_ge_mem h
  omega

theorem Val.size_mem_record {v : Val} {rn : String} {fs : List Val} (h : v ∈ fs) :
    Val.size v < Val.size (.vrecord rn fs) := by
  simp only [Val.size]
  have := ValList.size_ge_mem h
  omega

theorem Val.size_mem_choice {v : Val} {cn tag : String} {fs : List Val} (h : v ∈ fs) :
    Val.size v < Val.size (.vchoice cn tag fs) := by
  simp only [Val.size]
  have := ValList.size_ge_mem h
  omega

/-- Structural induction principle for `Val` whose list/record/choice cases
    provide the induction hypothesis for every element of the nested list.
    It is derived from the kernel's nested-inductive recursor `Val.rec`. -/
theorem Val.induct_mem {motive : Val → Prop}
    (hint : ∀ n, motive (.vint n))
    (hbool : ∀ b, motive (.vbool b))
    (hunit : motive .vunit)
    (hstr : ∀ s, motive (.vstr s))
    (herr : ∀ m, motive (.verror m))
    (hlist : ∀ xs, (∀ x ∈ xs, motive x) → motive (.vlist xs))
    (hrec : ∀ rn fs, (∀ x ∈ fs, motive x) → motive (.vrecord rn fs))
    (hchoice : ∀ cn tag fs, (∀ x ∈ fs, motive x) → motive (.vchoice cn tag fs))
    (v : Val) : motive v :=
  Val.rec (motive_1 := motive) (motive_2 := fun xs => ∀ x ∈ xs, motive x)
    hint hbool hunit hstr herr
    (fun xs ih => hlist xs ih)
    (fun rn fs ih => hrec rn fs ih)
    (fun cn tag fs ih => hchoice cn tag fs ih)
    (fun x hx => by cases hx)
    (fun head tail ihhead ihtail x hx => by
      simp only [List.mem_cons] at hx
      rcases hx with rfl | hx'
      · exact ihhead
      · exact ihtail x hx')
    v

/-
  Declarative value typing relation under a nominal type environment,
  together with the field-list relation and the pointwise list relation.
-/
mutual
inductive ValHasType (te : TypeEnv) : Val → Ty → Prop
  | vint (n : Int) : ValHasType te (.vint n) .integer
  | vbool (b : Bool) : ValHasType te (.vbool b) .boolean
  | vunit : ValHasType te .vunit .unit
  | vstr (s : String) : ValHasType te (.vstr s) .string
  | verror (message : String) : ValHasType te (.verror message) .error
  | vlist {xs t} :
      (∀ x ∈ xs, ValHasType te x t) → ValHasType te (.vlist xs) (.list t)
  | vrecord {rn fs rd} :
      te.findRecord rn = some rd →
      FieldsHaveType te fs rd.fields →
      ValHasType te (.vrecord rn fs) (.record rn)
  | vchoice {cn tag fs vd} :
      te.findVariant cn tag = some vd →
      FieldsHaveType te fs vd.fields →
      ValHasType te (.vchoice cn tag fs) (.choice cn)

/-- All field values match the declared field types, in order. -/
inductive FieldsHaveType (te : TypeEnv) : List Val → List FieldDecl → Prop
  | nil : FieldsHaveType te [] []
  | cons {v vs f fs} :
      ValHasType te v f.ty → FieldsHaveType te vs fs →
      FieldsHaveType te (v :: vs) (f :: fs)

/-- Pointwise value-list typing, used for call arguments and list literals. -/
inductive ValsHaveType (te : TypeEnv) : List Val → List Ty → Prop
  | nil : ValsHaveType te [] []
  | cons {v vs t ts} :
      ValHasType te v t → ValsHaveType te vs ts →
      ValsHaveType te (v :: vs) (t :: ts)
end

/-
  Executable value type checker.  It is total and mirrors `ValHasType`.
-/
mutual
def valHasType? (te : TypeEnv) : Val → Ty → Bool
  | .vint _, .integer => true
  | .vbool _, .boolean => true
  | .vunit, .unit => true
  | .vstr _, .string => true
  | .verror _, .error => true
  | .vlist xs, .list t => xs.all (fun x => valHasType? te x t)
  | .vrecord rn fs, .record tn =>
      decide (rn = tn) &&
      match te.findRecord tn with
      | some rd => fieldsMatch? te fs rd.fields
      | none => false
  | .vchoice cn tag fs, .choice tn =>
      decide (cn = tn) &&
      match te.findVariant tn tag with
      | some vd => fieldsMatch? te fs vd.fields
      | none => false
  | _, _ => false

def fieldsMatch? (te : TypeEnv) : List Val → List FieldDecl → Bool
  | [], [] => true
  | v :: vs, f :: fs => valHasType? te v f.ty && fieldsMatch? te vs fs
  | _, _ => false
end

/-- Executable pointwise check: every value matches the corresponding type. -/
def ValsMatch (te : TypeEnv) : List Val → List Ty → Bool
  | [], [] => true
  | v :: vs, t :: ts => valHasType? te v t && ValsMatch te vs ts
  | _, _ => false

/-- Completeness of `valHasType?` with respect to `ValHasType`, proved by the
    mutual structural recursor of the declarative relations. -/
theorem valHasType?_complete (te : TypeEnv) :
    ∀ (v : Val) (t : Ty), ValHasType te v t → valHasType? te v t = true := by
  intro v t h
  refine ValHasType.rec
    (motive_1 := fun v t _ => valHasType? te v t = true)
    (motive_2 := fun vs flds _ => fieldsMatch? te vs flds = true)
    (motive_3 := fun vs ts _ => ValsMatch te vs ts = true)
    ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ h
  · intro n; simp [valHasType?]
  · intro b; simp [valHasType?]
  · simp [valHasType?]
  · intro s; simp [valHasType?]
  · intro m; simp [valHasType?]
  · intro xs t _ ih
    simp only [valHasType?, List.all_eq_true]
    intro x hx
    exact ih x hx
  · intro rn fs rd hfind hfields ih
    simp only [valHasType?, decide_true, Bool.true_and, hfind]
    exact ih
  · intro cn tag fs vd hfind hfields ih
    simp only [valHasType?, decide_true, Bool.true_and, hfind]
    exact ih
  · simp [fieldsMatch?]
  · intro v vs f fs hv hfs ihv ihfs
    simp only [fieldsMatch?, Bool.and_eq_true]
    exact ⟨ihv, ihfs⟩
  · simp [ValsMatch]
  · intro v vs t ts hv hvs ihv ihvs
    simp only [ValsMatch, Bool.and_eq_true]
    exact ⟨ihv, ihvs⟩

/-- Soundness helper: `fieldsMatch?` implies the declarative field relation,
    assuming soundness for the element values. -/
theorem fieldsMatch?_sound_of (te : TypeEnv) (fs : List Val)
    (IH : ∀ x ∈ fs, ∀ t, valHasType? te x t = true → ValHasType te x t) :
    ∀ (flds : List FieldDecl),
      fieldsMatch? te fs flds = true → FieldsHaveType te fs flds := by
  induction fs with
  | nil =>
      intro flds h
      cases flds with
      | nil => exact FieldsHaveType.nil
      | cons f rest => simp [fieldsMatch?] at h
  | cons v vs ih =>
      intro flds h
      cases flds with
      | nil => simp [fieldsMatch?] at h
      | cons f rest =>
          simp only [fieldsMatch?, Bool.and_eq_true] at h
          refine FieldsHaveType.cons
            (IH v (by simp) f.ty h.1)
            (ih (fun x hx => IH x (by simp [hx])) rest h.2)

/-- Soundness helper for `ValsMatch`. -/
theorem valsMatch_sound_of (te : TypeEnv) (vs : List Val)
    (IH : ∀ x ∈ vs, ∀ t, valHasType? te x t = true → ValHasType te x t) :
    ∀ (ts : List Ty), ValsMatch te vs ts = true → ValsHaveType te vs ts := by
  induction vs with
  | nil =>
      intro ts h
      cases ts with
      | nil => exact ValsHaveType.nil
      | cons t rest => simp [ValsMatch] at h
  | cons v rest ih =>
      intro ts h
      cases ts with
      | nil => simp [ValsMatch] at h
      | cons t ts' =>
          simp only [ValsMatch, Bool.and_eq_true] at h
          refine ValsHaveType.cons (IH v (by simp) t h.1)
            (ih (fun x hx => IH x (by simp [hx])) ts' h.2)

/-- Soundness of `valHasType?` with respect to `ValHasType` and of
    `ValsMatch` with respect to `ValsHaveType`, by structural induction on
    the value lists (`Val.induct_mem` for single values). -/
theorem valHasType?_sound (te : TypeEnv) :
    ∀ (v : Val) (t : Ty), valHasType? te v t = true → ValHasType te v t := by
  intro v
  refine Val.induct_mem
    (motive := fun v => ∀ t, valHasType? te v t = true → ValHasType te v t)
    ?_ ?_ ?_ ?_ ?_ ?_ ?_ ?_ v
  · intro n t h; cases t <;> simp [valHasType?] at h; exact ValHasType.vint n
  · intro b t h; cases t <;> simp [valHasType?] at h; exact ValHasType.vbool b
  · intro t h; cases t <;> simp [valHasType?] at h; exact ValHasType.vunit
  · intro s t h; cases t <;> simp [valHasType?] at h; exact ValHasType.vstr s
  · intro m t h; cases t <;> simp [valHasType?] at h; exact ValHasType.verror m
  · intro xs ih t h
    cases t with
    | list et =>
        simp only [valHasType?, List.all_eq_true] at h
        exact ValHasType.vlist (fun x hx => ih x hx et (h x hx))
    | _ => simp [valHasType?] at h
  · intro rn fs ih t h
    cases t with
    | record tn =>
        simp only [valHasType?, Bool.and_eq_true, decide_eq_true_eq] at h
        obtain ⟨rfl, hf⟩ := h
        cases hfind : te.findRecord rn with
        | none => simp [hfind] at hf
        | some rd =>
            simp only [hfind] at hf
            exact ValHasType.vrecord hfind (fieldsMatch?_sound_of te fs ih rd.fields hf)
    | _ => simp [valHasType?] at h
  · intro cn tag fs ih t h
    cases t with
    | choice tn =>
        simp only [valHasType?, Bool.and_eq_true, decide_eq_true_eq] at h
        obtain ⟨rfl, hf⟩ := h
        cases hfind : te.findVariant cn tag with
        | none => simp [hfind] at hf
        | some vd =>
            simp only [hfind] at hf
            exact ValHasType.vchoice hfind (fieldsMatch?_sound_of te fs ih vd.fields hf)
    | _ => simp [valHasType?] at h

/-- Soundness of `ValsMatch` under the assumption that `valHasType?` is sound
    on each element. -/
theorem valsMatch_sound (te : TypeEnv) :
    ∀ (vs : List Val) (ts : List Ty),
      (∀ x ∈ vs, ∀ t, valHasType? te x t = true → ValHasType te x t) →
      ValsMatch te vs ts = true → ValsHaveType te vs ts :=
  fun vs ts IH => valsMatch_sound_of te vs IH ts

/-- Main value-typing theorem: the executable checker is sound and complete
    for the declarative value-typing relation. -/
theorem valHasType?_iff (te : TypeEnv) (v : Val) (t : Ty) :
    valHasType? te v t = true ↔ ValHasType te v t :=
  ⟨valHasType?_sound te v t, valHasType?_complete te v t⟩

/-
  Note: value typing is *not* unique for the empty list (`[]` belongs to
  every `[T]`), which is why no uniqueness theorem is claimed here.
-/

/-! ### Worked examples over a concrete nominal environment -/

/-- `record Point { x: integer, y: integer }`. -/
def pointDecl : RecordDecl :=
  { name := "Point", fields := [{ name := "x", ty := .integer }, { name := "y", ty := .integer }] }

/-- `choice Shape { circle(radius: integer), empty }`. -/
def shapeDecl : ChoiceDecl :=
  { name := "Shape", variants := [
      { tag := "circle", fields := [{ name := "radius", ty := .integer }] },
      { tag := "empty", fields := [] } ] }

def exampleEnv : TypeEnv := { records := [pointDecl], choices := [shapeDecl] }

example : valHasType? exampleEnv (.vrecord "Point" [.vint 1, .vint 2]) (.record "Point") = true := by
  simp [valHasType?, exampleEnv, TypeEnv.findRecord, pointDecl, fieldsMatch?]

example : valHasType? exampleEnv (.vrecord "Point" [.vint 1]) (.record "Point") = false := by
  simp [valHasType?, exampleEnv, TypeEnv.findRecord, pointDecl, fieldsMatch?]

example : valHasType? exampleEnv (.vchoice "Shape" "circle" [.vint 3]) (.choice "Shape") = true := by
  simp [valHasType?, exampleEnv, TypeEnv.findVariant, shapeDecl, fieldsMatch?]

example : valHasType? exampleEnv (.vchoice "Shape" "empty" []) (.choice "Shape") = true := by
  simp [valHasType?, exampleEnv, TypeEnv.findVariant, shapeDecl, fieldsMatch?]

example : valHasType? exampleEnv (.vchoice "Shape" "circle" []) (.choice "Shape") = false := by
  simp [valHasType?, exampleEnv, TypeEnv.findVariant, shapeDecl, fieldsMatch?]

example : valHasType? exampleEnv (.vlist [.vint 1, .vint 2]) (.list .integer) = true := by
  simp [valHasType?]

example : valHasType? exampleEnv (.vlist [.vint 1, .vbool true]) (.list .integer) = false := by
  simp [valHasType?]

example : ValHasType exampleEnv (.vint 7) .integer :=
  (valHasType?_iff exampleEnv (.vint 7) .integer).mp (by simp [valHasType?])

end XDesign.Lang.Values
