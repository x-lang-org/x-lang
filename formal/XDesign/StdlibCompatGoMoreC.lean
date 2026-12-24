/-
  XDesign.Stdlib.CompatGoMoreC
  ----------------------------
  Lean 4 models and machine-checked pure contracts for ten Go compatibility
  modules under `stdlib/ext/compat-go/` and `stdlib/ext/system/` whose
  earlier coverage in `StdlibCompatGo2`, `StdlibCompatGoMore`,
  `StdlibCompatPure`, `StdlibPlatformNetSync`, and `StdlibExtMop` left
  pure algorithms, formatting, layout or guard logic unmodelled:

  * `gorand2.x`     - unsigned shift/range helpers, 64-bit multiply high,
                      Zipf validity guard and permutation initialization,
  * `gotmpl.x`      - printf-like template formatter, node kind mapping,
                      and defined-template merging,
  * `goexpvar.x`    - Var string dispatch, map string rendering, map delete,
                      and HTTP handler fields,
  * `gotoken.x`     - position formatting, big-endian u32 helpers, FileSet
                      add contract and content line-offset extraction,
  * `gosym.x`       - pclntab header version/magic detection, func entry
                      bounds, line-table lookup fallback and error text,
  * `gofmtx.x`      - Sprintf scanner/parser/missing-argument rules and
                      Formatter precision/width behavior,
  * `goconstant.x`  - integer literal cleaning/base parsing, rune/string
                      literal dispatch, parse-decimal reduction and bytes,
  * `gowinffi.x`    - UTF-16 unit accounting, argument selection, C-string
                      scanning and Syscall argument-list truncation,
  * `gosyswin.x`    - StartupInfo/FindData/ProcessEntry32/env-block layouts
                      and Win32 result classification guards,
  * `gosyswin2.x`   - empty account lookup guards, NetAPI pointer guards,
                      capacity-growth policies and registry value guards.

  Strings/bytes are modelled as `List Nat` of code points/bytes.  FFI calls,
  native memory, Win32 handles and runtime/OS primitives are abstracted and
  recorded as gaps in `formal/ProofLedgerCompatGoMoreC.md`.

  Only Lean core (`Init`) is imported.  No Mathlib, no `sorry`/`admit`,
  no custom axioms, no `native_decide`.
-/
import Init

namespace XDesign.Stdlib.CompatGoMoreC

/-- Convert a Lean string literal to a list of code points. -/
def strC (s : String) : List Nat := s.toList.map Char.toNat

/-- Decimal digit code points of a natural number. -/
def natDigits (n : Nat) : List Nat := (Nat.toDigits 10 n).map Char.toNat

/-- Signed decimal digit code points of an integer. -/
def intDigitsL (n : Int) : List Nat :=
  if n < 0 then 45 :: natDigits n.natAbs else natDigits n.toNat

/-! ## `gorand2.x` — unsigned/range helpers and Zipf guard -/

namespace GoRand2More

/-- `gorand2_rand_int32`: `ushr(value, 33)`; for 64-bit nonnegative bit
    patterns this equals `value / 2^33`.  (`gorand2_ushr` itself is already
    covered by Go2's `ushrNat`.) -/
def randInt32M (value : Nat) : Nat := value / 2 ^ 33

/-- `gorand2_rand_uint32`: `(ushr(value, 32)) & 0xffffffff`. -/
def randUint32M (value : Nat) : Nat := (value / 2 ^ 32) % 4294967296

theorem gorand2_rand_width_laws (value : Nat) :
    randUint32M value < 2 ^ 32 ∧
    (value < 2 ^ 64 → randInt32M value < 2 ^ 31) := by
  constructor
  · unfold randUint32M
    have hpow : 4294967296 = 2 ^ 32 := by decide
    rw [hpow]
    exact Nat.mod_lt _ (by decide)
  · intro h
    unfold randInt32M
    apply (Nat.div_lt_iff_lt_mul (by decide : 0 < 2 ^ 33)).mpr
    have hpow : 2 ^ 31 * 2 ^ 33 = 2 ^ 64 := by decide
    rw [hpow]
    exact h

/-- High 64 bits of the unsigned 128-bit product, `floor(x * n / 2^64)`. -/
def mulHi64M (x n : Nat) : Nat := (x * n) / 18446744073709551616

theorem gorand2_mul_hi_lt (x n : Nat) (hx : x < 2 ^ 64) (hn : 0 < n) :
    mulHi64M x n < n := by
  unfold mulHi64M
  have hpow : 18446744073709551616 = 2 ^ 64 := by decide
  rw [hpow]
  apply (Nat.div_lt_iff_lt_mul (by decide : 0 < 2 ^ 64)).mpr
  have hlt := Nat.mul_lt_mul_of_pos_right hx hn
  simpa [Nat.mul_comm] using hlt

/-- Zipf construction guard: rejects `s <= 1`, `v < 1`, or `imax < 0`. -/
def zipfValidM (s v : Float) (imax : Int) : Bool :=
  if s ≤ 1.0 then false
  else if v < 1.0 then false
  else if imax < 0 then false
  else true

theorem gorand2_zipf_valid_iff (s v : Float) (imax : Int) :
    zipfValidM s v imax = true ↔ ¬ (s ≤ 1.0 ∨ v < 1.0 ∨ imax < 0) := by
  unfold zipfValidM
  by_cases h1 : s ≤ 1.0
  · rw [ite_eq_left h1]
    simp [h1]
  · rw [ite_eq_right h1]
    by_cases h2 : v < 1.0
    · rw [ite_eq_left h2]
      simp [h1, h2]
    · rw [ite_eq_right h2]
      by_cases h3 : imax < 0
      · rw [ite_eq_left h3]
        simp [h1, h2, h3]
      · rw [ite_eq_right h3]
        have hnot : ¬ (s ≤ 1.0 ∨ v < 1.0 ∨ imax < 0) := by
          intro h
          rcases h with h | h | h
          · exact h1 h
          · exact h2 h
          · exact h3 h
        simp [hnot]

/-- `gorand2_rand_perm` index initialization `0..n-1`. -/
def permInitM (n : Nat) : List Nat := List.range n

theorem gorand2_perm_init_length (n : Nat) : (permInitM n).length = n := by
  unfold permInitM
  exact List.length_range

end GoRand2More

/-! ## `gotmpl.x` — formatter, node-type table and template merge -/

namespace GoTmplMore

structure TmplValC where
  kind : Nat
  text : List Nat
  deriving DecidableEq, Repr

/- `gotmpl_format` after the first (format) display string has been chosen:
   `%s/%v/%d` consume pre-rendered argument text, `%%` yields `%`, and all
   other characters (including unknown `%x` pairs) are copied literally. -/
mutual
def tmplFmtC : List Nat → List (List Nat) → List Nat
  | [], _ => []
  | c :: rest, args =>
      if c = 37 then tmplPercentC rest args
      else c :: tmplFmtC rest args

def tmplPercentC : List Nat → List (List Nat) → List Nat
  | [], _ => [37]
  | d :: rest, args =>
      if d = 37 then 37 :: tmplFmtC rest args
      else if d = 115 ∨ d = 118 ∨ d = 100 then
        match args with
        | [] => tmplFmtC rest []
        | a :: as => a ++ tmplFmtC rest as
      else 37 :: d :: tmplFmtC rest args
end

/-- `gotmpl_format` dispatch on the first argument kind (`1` is TMPL_STRING). -/
def tmplFormatC (args : List TmplValC) : List Nat :=
  match args with
  | [] => []
  | a :: rest =>
    if a.kind = 1 then tmplFmtC a.text (rest.map (fun x => x.text))
    else a.text

theorem gotmpl_format_dispatch :
    tmplFormatC [] = [] ∧
    (∀ (a : TmplValC) (rest : List TmplValC), a.kind ≠ 1 →
      tmplFormatC (a :: rest) = a.text) ∧
    (∀ (a : TmplValC) (rest : List TmplValC), a.kind = 1 →
      tmplFormatC (a :: rest) = tmplFmtC a.text (rest.map (fun x => x.text))) := by
  refine ⟨rfl, ?_, ?_⟩
  · intro a rest h
    simp [tmplFormatC, h]
  · intro a rest h
    simp [tmplFormatC, h]

theorem gotmpl_format_plain (fmt : List Nat) (rest : List TmplValC)
    (h : ∀ c ∈ fmt, c ≠ 37) :
    tmplFormatC ({ kind := 1, text := fmt } :: rest) = fmt := by
  have hplain : ∀ (args : List (List Nat)),
      tmplFmtC fmt args = fmt := by
    intro args
    induction fmt generalizing args with
    | nil => rw [tmplFmtC.eq_1]
    | cons c more ih =>
      have hc : c ≠ 37 := h c (by simp)
      have hmore : ∀ d ∈ more, d ≠ 37 := by
        intro d hd
        exact h d (by simp [hd])
      rw [tmplFmtC.eq_2]
      simp [hc, ih hmore args]
  have hfmt : tmplFormatC ({ kind := 1, text := fmt } :: rest) =
      tmplFmtC fmt (rest.map (fun x => x.text)) := by
    simp [tmplFormatC]
  rw [hfmt]
  exact hplain _

theorem gotmpl_format_percent_percent (rest : List Nat)
    (args : List (List Nat)) :
    tmplFmtC (37 :: 37 :: rest) args = 37 :: tmplFmtC rest args := by
  rw [tmplFmtC.eq_2]
  simp [tmplPercentC]

theorem gotmpl_format_spec_rules :
    (∀ (rest : List Nat) (a : List Nat) (as : List (List Nat)),
      tmplFmtC (37 :: 115 :: rest) (a :: as) =
        a ++ tmplFmtC rest as) ∧
    (∀ (rest : List Nat) (a : List Nat) (as : List (List Nat)),
      tmplFmtC (37 :: 118 :: rest) (a :: as) =
        a ++ tmplFmtC rest as ∧
      tmplFmtC (37 :: 115 :: rest) [] = tmplFmtC rest []) ∧
    (∀ (rest : List Nat) (a : List Nat) (as : List (List Nat)),
      tmplFmtC (37 :: 100 :: rest) (a :: as) =
        a ++ tmplFmtC rest as) := by
  refine ⟨?_, ?_, ?_⟩
  · intro rest a as
    rw [tmplFmtC.eq_2]
    simp [tmplPercentC]
  · intro rest a as
    constructor
    · rw [tmplFmtC.eq_2]
      simp [tmplPercentC]
    · rw [tmplFmtC.eq_2]
      simp [tmplPercentC]
  · intro rest a as
    rw [tmplFmtC.eq_2]
    simp [tmplPercentC]

/-- `gotmpl_node_type_of`: internal node kind to Go `NodeType` number. -/
def tmplNodeTypeC (kind : Nat) : Nat :=
  if kind = 0 then 0
  else if kind = 1 then 1
  else if kind = 2 then 10
  else if kind = 3 then 15
  else if kind = 4 then 19
  else if kind = 5 then 17
  else if kind = 6 then 17
  else if kind = 7 then 17
  else if kind = 8 then 7
  else if kind = 9 then 6
  else if kind = 10 then 20
  else if kind = 11 then 21
  else if kind = 12 then 22
  else if kind = 13 then 2
  else if kind = 14 then 3
  else if kind = 15 then 4
  else if kind = 16 then 5
  else if kind = 17 then 8
  else if kind = 18 then 9
  else if kind = 19 then 11
  else if kind = 20 then 12
  else if kind = 21 then 13
  else if kind = 22 then 14
  else if kind = 23 then 16
  else if kind = 24 then 18
  else 1

theorem gotmpl_node_type_mappings :
    tmplNodeTypeC 0 = 0 ∧ tmplNodeTypeC 1 = 1 ∧
    tmplNodeTypeC 2 = 10 ∧ tmplNodeTypeC 3 = 15 ∧
    tmplNodeTypeC 4 = 19 ∧ tmplNodeTypeC 5 = 17 ∧
    tmplNodeTypeC 6 = 17 ∧ tmplNodeTypeC 7 = 17 ∧
    tmplNodeTypeC 8 = 7 ∧ tmplNodeTypeC 9 = 6 ∧
    tmplNodeTypeC 10 = 20 ∧ tmplNodeTypeC 11 = 21 ∧
    tmplNodeTypeC 12 = 22 ∧ tmplNodeTypeC 13 = 2 ∧
    tmplNodeTypeC 14 = 3 ∧ tmplNodeTypeC 15 = 4 ∧
    tmplNodeTypeC 16 = 5 ∧ tmplNodeTypeC 17 = 8 ∧
    tmplNodeTypeC 18 = 9 ∧ tmplNodeTypeC 19 = 11 ∧
    tmplNodeTypeC 20 = 12 ∧ tmplNodeTypeC 21 = 13 ∧
    tmplNodeTypeC 22 = 14 ∧ tmplNodeTypeC 23 = 16 ∧
    tmplNodeTypeC 24 = 18 ∧ tmplNodeTypeC 25 = 1 := by decide

structure TmplTemplateC where
  name : List Nat
  defined : List (List Nat)
  rootText : List Nat
  rawText : List Nat
  escaped : Bool
  deriving DecidableEq, Repr

def tmplMergeDefinedC (base other : TmplTemplateC) : TmplTemplateC :=
  { base with defined := base.defined ++ other.defined }

theorem gotmpl_merge_defined_fields (base other : TmplTemplateC) :
    (tmplMergeDefinedC base other).name = base.name ∧
    (tmplMergeDefinedC base other).defined = base.defined ++ other.defined ∧
    (tmplMergeDefinedC base other).defined.length =
      base.defined.length + other.defined.length ∧
    (tmplMergeDefinedC base other).rootText = base.rootText ∧
    (tmplMergeDefinedC base other).rawText = base.rawText ∧
    (tmplMergeDefinedC base other).escaped = base.escaped := by
  simp [tmplMergeDefinedC, List.length_append]

end GoTmplMore


/-! ## `goexpvar.x` — Var string dispatch, map rendering/delete and handler -/

namespace GoExpvarMore

def nullTextM : List Nat := strC "null"

def boxOrNull (box : Option (List Nat)) : List Nat :=
  match box with
  | some s => s
  | none => nullTextM

/-- `goexpvar_var_string`: select the boxed string for the kind tag, or `null`. -/
def expVarStringM (kind : List Nat)
    (intBox floatBox stringBox funcBox mapBox : Option (List Nat)) : List Nat :=
  if kind = strC "int" then boxOrNull intBox
  else if kind = strC "float" then boxOrNull floatBox
  else if kind = strC "string" then boxOrNull stringBox
  else if kind = strC "func" then boxOrNull funcBox
  else if kind = strC "map" then boxOrNull mapBox
  else nullTextM

theorem goexpvar_var_string_int (box : Option (List Nat)) :
    expVarStringM (strC "int") box none none none none = boxOrNull box := by
  simp [expVarStringM]

theorem goexpvar_var_string_unknown
    (kind : List Nat) (intBox floatBox stringBox funcBox mapBox : Option (List Nat))
    (h1 : kind ≠ strC "int") (h2 : kind ≠ strC "float")
    (h3 : kind ≠ strC "string") (h4 : kind ≠ strC "func")
    (h5 : kind ≠ strC "map") :
    expVarStringM kind intBox floatBox stringBox funcBox mapBox = nullTextM := by
  simp [expVarStringM, h1, h2, h3, h4, h5]

/-- Key-list removal matching `lists.index_of`/`lists.remove` in
    `goexpvar_map_delete` (removes the first occurrence, if any). -/
def removeFirstKey (key : List Nat) : List (List Nat) → List (List Nat)
  | [] => []
  | k :: ks => if k = key then ks else k :: removeFirstKey key ks

theorem goexpvar_map_delete_laws :
    (∀ (key : List Nat) (keys : List (List Nat)), key ∉ keys →
      removeFirstKey key keys = keys) ∧
    (∀ (key : List Nat) (keys : List (List Nat)), key ∈ keys →
      (removeFirstKey key keys).length + 1 = keys.length) ∧
    (∀ (key x : List Nat) (keys : List (List Nat)), x ≠ key →
      (x ∈ removeFirstKey key keys ↔ x ∈ keys)) := by
  refine ⟨?_, ?_, ?_⟩
  · intro key keys h
    induction keys generalizing key with
    | nil => rfl
    | cons k ks ih =>
      have hne : k ≠ key := by
        intro heq
        apply h
        exact List.mem_cons.mpr (Or.inl heq.symm)
      have hks : key ∉ ks := by
        intro hm
        apply h
        exact List.mem_cons.mpr (Or.inr hm)
      have hrec := ih key hks
      simp [removeFirstKey, hne, hrec]
  · intro key keys h
    induction keys generalizing key with
    | nil => simp at h
    | cons k ks ih =>
      by_cases hk : k = key
      · have hrec : removeFirstKey key (k :: ks) = ks := by
          simp [removeFirstKey, hk]
        rw [hrec]
        simp
      · have hks : key ∈ ks := by
          rcases List.mem_cons.mp h with h' | h'
          · exact False.elim (hk h'.symm)
          · exact h'
        have hrec := ih key hks
        have hrem : removeFirstKey key (k :: ks) =
            k :: removeFirstKey key ks := by
          simp [removeFirstKey, hk]
        rw [hrem]
        simp [hrec]
  · intro key x keys hne
    induction keys generalizing key with
    | nil => simp [removeFirstKey]
    | cons k ks ih =>
      by_cases hk : k = key
      · have hrem : removeFirstKey key (k :: ks) = ks := by
          simp [removeFirstKey, hk]
        rw [hrem]
        constructor
        · intro hx
          exact List.mem_cons.mpr (Or.inr hx)
        · intro hx
          rcases List.mem_cons.mp hx with hxk | hxks
          · exact False.elim (hne (hxk.trans hk))
          · exact hxks
      · have hrec := ih key hne
        have hrem : removeFirstKey key (k :: ks) =
            k :: removeFirstKey key ks := by
          simp [removeFirstKey, hk]
        rw [hrem]
        constructor
        · intro hx
          rcases List.mem_cons.mp hx with hxk | hxks
          · exact List.mem_cons.mpr (Or.inl hxk)
          · exact List.mem_cons.mpr (Or.inr (hrec.mp hxks))
        · intro hx
          rcases List.mem_cons.mp hx with hxk | hxks
          · exact List.mem_cons.mpr (Or.inl hxk)
          · exact List.mem_cons.mpr (Or.inr (hrec.mpr hxks))

/-- Map string rendering after quotation of keys: comma-space separated
    `"key": value` entries with `null` for missing boxes. -/
def expJoinSep (quote : List Nat → List Nat) :
    Bool → List (List Nat × Option (List Nat)) → List Nat
  | _, [] => []
  | needSep, (k, v) :: rest =>
      (if needSep then [44, 32] else []) ++ quote k ++ [58, 32] ++
        boxOrNull v ++ expJoinSep quote true rest

def expMapStringM (quote : List Nat → List Nat)
    (entries : List (List Nat × Option (List Nat))) : List Nat :=
  [123] ++ expJoinSep quote false entries ++ [125]

theorem goexpvar_map_string_laws (quote : List Nat → List Nat)
    (k : List Nat) (v : Option (List Nat)) :
    expMapStringM quote [] = [123, 125] ∧
    expMapStringM quote [(k, v)] =
      [123] ++ quote k ++ [58, 32] ++ boxOrNull v ++ [125] ∧
    expMapStringM quote [(k, none)] =
      [123] ++ quote k ++ strC ": null" ++ [125] ∧
    expMapStringM quote [(k, v), (k, none)] =
      [123] ++ quote k ++ [58, 32] ++ boxOrNull v ++ [44, 32] ++
        quote k ++ strC ": null" ++ [125] := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp [expMapStringM, expJoinSep]
  · simp [expMapStringM, expJoinSep]
  · have hcolon : strC ": null" = [58, 32] ++ strC "null" := by decide
    simp [expMapStringM, expJoinSep, boxOrNull, nullTextM, hcolon]
  · have hcolon : strC ": null" = [58, 32] ++ strC "null" := by decide
    simp [expMapStringM, expJoinSep, boxOrNull, nullTextM, hcolon]

structure ExpHandlerC where
  status : Nat
  contentType : List Nat
  body : List Nat
  deriving DecidableEq, Repr

def expvarHandlerM (json : List Nat) : ExpHandlerC :=
  { status := 200,
    contentType := strC "application/json; charset=utf-8",
    body := json }

theorem goexpvar_handler_spec (json : List Nat) :
    (expvarHandlerM json).status = 200 ∧
    (expvarHandlerM json).contentType =
      strC "application/json; charset=utf-8" ∧
    (expvarHandlerM json).body = json := by
  simp [expvarHandlerM]

end GoExpvarMore

/-! ## `gotoken.x` — positions, big-endian u32, FileSet add and line offsets -/

theorem natDigits_ne_nil (n : Nat) : natDigits n ≠ [] := by
  unfold natDigits
  induction n using Nat.strongRecOn with
  | ind n ih =>
    by_cases h : n < 10
    · rw [Nat.toDigits_of_lt_base h]
      simp
    · have hb : 10 ≤ n := by omega
      rw [Nat.toDigits_of_base_le (by decide) hb]
      simp

namespace GoTokenMore

def posStringM (filename : List Nat) (line col : Int) : List Nat :=
  let text :=
    if line > 0 then
      (if filename = [] then [] else filename ++ [58]) ++ intDigitsL line ++
        (if col ≠ 0 then [58] ++ intDigitsL col else [])
    else filename
  if text = [] then [45] else text

theorem gotoken_position_string_no_info (filename : List Nat) :
    posStringM filename 0 0 = if filename = [] then [45] else filename := by
  unfold posStringM
  have hnot : ¬ (0 : Int) > 0 := by decide
  simp [hnot]

theorem gotoken_position_string_line_col (filename : List Nat)
    (line col : Int) (hl : 0 < line) (hc : 0 < col) :
    posStringM filename line col =
      (if filename = [] then [] else filename ++ [58]) ++
        natDigits line.toNat ++ [58] ++ natDigits col.toNat := by
  unfold posStringM
  have hlt : line > 0 := hl
  have hln : ¬ line < 0 := by omega
  have hcn : ¬ col < 0 := by omega
  have hcne : col ≠ 0 := by omega
  have hpre : intDigitsL line = natDigits line.toNat := by
    simp [intDigitsL, hln]
  have hcol : intDigitsL col = natDigits col.toNat := by
    simp [intDigitsL, hcn]
  simp [hlt, hcne, hpre, hcol]

def appendU32BEM (out : List Nat) (value : Nat) : List Nat :=
  out ++ [(value / 16777216) % 256, (value / 65536) % 256,
          (value / 256) % 256, value % 256]

def getNatM (data : List Nat) (i : Nat) : Nat :=
  match data[i]? with
  | some b => b
  | none => 0

def readU32BEM (data : List Nat) (off : Nat) : Nat :=
  ((getNatM data off % 256) * 16777216 +
   (getNatM data (off + 1) % 256) * 65536 +
   (getNatM data (off + 2) % 256) * 256 +
   getNatM data (off + 3) % 256)

theorem gotoken_u32_be_laws (out : List Nat) (value : Nat) :
    (appendU32BEM out value).length = out.length + 4 ∧
    (appendU32BEM out value).drop out.length =
      [(value / 16777216) % 256, (value / 65536) % 256,
       (value / 256) % 256, value % 256] ∧
    (∀ b ∈ [(value / 16777216) % 256, (value / 65536) % 256,
       (value / 256) % 256, value % 256], b < 256) ∧
    appendU32BEM [] 305419896 = [18, 52, 86, 120] ∧
    readU32BEM [18, 52, 86, 120] 0 = 305419896 ∧
    readU32BEM [1, 0, 0, 0] 0 = 16777216 ∧
    readU32BEM [] 0 = 0 ∧
    readU32BEM [255, 255, 255, 255] 0 = 4294967295 := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · simp [appendU32BEM]
  · simp [appendU32BEM]
  · intro b hb
    simp only [List.mem_cons, List.mem_nil_iff, or_false] at hb
    rcases hb with rfl | rfl | rfl | rfl <;>
      exact Nat.mod_lt _ (by decide)
  · decide
  · decide
  · decide
  · decide
  · decide

structure FileC where
  name : List Nat
  base : Int
  size : Int
  lines : List Int
  infos : List Nat
  deriving DecidableEq, Repr

structure FileSetC where
  base : Int
  files : List FileC
  deriving DecidableEq, Repr

/-- `gotoken_fileset_add_file` with the source's invalid-base/negative-size
    panic paths represented as `none`. -/
def filesetAddC (fs : FileSetC) (name : List Nat) (base size : Int) :
    Option (FileSetC × FileC) :=
  let actual := if base < 0 then fs.base else base
  if actual < fs.base ∨ size < 0 then none
  else
    let file := { name := name, base := actual, size := size,
                  lines := [0], infos := [] }
    some ({ base := actual + size + 1, files := fs.files ++ [file] }, file)

theorem gotoken_fileset_add_laws (fs : FileSetC) (name : List Nat)
    (base size : Int) (hb0 : 0 ≤ base) (hb : fs.base ≤ base) (hs : 0 ≤ size) :
    filesetAddC fs name base size =
      some ({ base := base + size + 1, files := fs.files ++
          [{ name := name, base := base, size := size,
             lines := [0], infos := [] }] },
        { name := name, base := base, size := size,
          lines := [0], infos := [] }) ∧
    (∀ (negSize : Int), negSize < 0 →
      filesetAddC fs name base negSize = none) := by
  constructor
  · unfold filesetAddC
    have hnb : ¬ base < 0 := by omega
    have hcond : ¬ (base < fs.base ∨ size < 0) := by omega
    simp [hnb, hcond]
  · intro negSize hneg
    unfold filesetAddC
    by_cases hb0 : base < 0 <;> simp [hb0, hneg]

def lineOffsetsAux (pending : Option Nat) (idx : Nat) : List Nat → List Nat
  | [] => []
  | b :: rest =>
      let head := match pending with
        | some p => [p]
        | none => []
      let next := if b = 10 then some (idx + 1) else none
      head ++ lineOffsetsAux next (idx + 1) rest

def lineOffsetsContent (content : List Nat) : List Nat :=
  lineOffsetsAux (some 0) 0 content

theorem gotoken_line_offsets_laws :
    lineOffsetsContent [] = [] ∧
    lineOffsetsContent (strC "a\nb\n") = [0, 2] ∧
    lineOffsetsContent (strC "\n\n") = [0, 1] ∧
    lineOffsetsContent (strC "abc") = [0] ∧
    (∀ (b : Nat) (rest : List Nat),
      ∃ tail, lineOffsetsContent (b :: rest) = 0 :: tail) ∧
    (∀ (pending : Option Nat) (idx : Nat) (content : List Nat),
      (lineOffsetsAux pending idx content).length ≤ content.length) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · decide
  · decide
  · decide
  · decide
  · intro b rest
    unfold lineOffsetsContent lineOffsetsAux
    exact ⟨_, rfl⟩
  · intro pending idx content
    induction content generalizing pending idx with
    | nil => simp [lineOffsetsAux]
    | cons b rest ih =>
      cases pending with
      | none =>
        have hih := ih (if b = 10 then some (idx + 1) else none) (idx + 1)
        simp [lineOffsetsAux]
        omega
      | some p =>
        have hih := ih (if b = 10 then some (idx + 1) else none) (idx + 1)
        simp [lineOffsetsAux]
        omega

end GoTokenMore


/-! ## `gosym.x` — pclntab header, func entry bounds, line fallback, errors -/

namespace GoSymMore

def byteAtM (data : List Nat) (i : Nat) : Nat :=
  match data[i]? with
  | some b => b
  | none => 0

def le32M (data : List Nat) (off : Nat) : Nat :=
  byteAtM data off + byteAtM data (off + 1) * 256 +
    byteAtM data (off + 2) * 65536 + byteAtM data (off + 3) * 16777216

def be32M (data : List Nat) (off : Nat) : Nat :=
  byteAtM data off * 16777216 + byteAtM data (off + 1) * 65536 +
    byteAtM data (off + 2) * 256 + byteAtM data (off + 3)

/-- Header magic/quantum/pointer-size detection from `gosym_new_line_table`:
    returns `(version, little)` with little defaulting to `true`. -/
def detectVersionM (data : List Nat) : Nat × Bool :=
  if 16 ≤ data.length ∧ byteAtM data 4 = 0 ∧ byteAtM data 5 = 0 then
    let q := byteAtM data 6
    let ps := byteAtM data 7
    if (q = 1 ∨ q = 2 ∨ q = 4) ∧ (ps = 4 ∨ ps = 8) then
      let le := le32M data 0
      let be := be32M data 0
      if le = 0xfffffffb then (12, true)
      else if be = 0xfffffffb then (12, false)
      else if le = 0xfffffffa then (116, true)
      else if be = 0xfffffffa then (116, false)
      else if le = 0xfffffff0 then (118, true)
      else if be = 0xfffffff0 then (118, false)
      else if le = 0xfffffff1 then (120, true)
      else if be = 0xfffffff1 then (120, false)
      else (0, true)
    else (0, true)
  else (0, true)

def hdrC (b0 b1 b2 b3 q ps : Nat) : List Nat :=
  [b0, b1, b2, b3, 0, 0, q, ps, 0, 0, 0, 0, 0, 0, 0, 0]

theorem gosym_line_table_version_laws :
    detectVersionM (hdrC 0xfb 0xff 0xff 0xff 1 8) = (12, true) ∧
    detectVersionM (hdrC 0xff 0xff 0xff 0xfb 2 4) = (12, false) ∧
    detectVersionM (hdrC 0xfb 0xff 0xff 0xff 3 8) = (0, true) ∧
    detectVersionM (hdrC 0xfb 0xff 0xff 0xff 1 16) = (0, true) ∧
    detectVersionM [1, 2, 3] = (0, true) ∧
    (∀ data : List Nat, data.length < 16 → detectVersionM data = (0, true)) ∧
    (∀ data : List Nat, byteAtM data 4 ≠ 0 → detectVersionM data = (0, true)) ∧
    (∀ data : List Nat, byteAtM data 5 ≠ 0 → detectVersionM data = (0, true)) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · decide
  · decide
  · decide
  · decide
  · decide
  · intro data h
    unfold detectVersionM
    have hcond : ¬ (16 ≤ data.length ∧ byteAtM data 4 = 0 ∧
        byteAtM data 5 = 0) := by omega
    rw [ite_eq_right hcond]
  · intro data h
    unfold detectVersionM
    have hcond : ¬ (16 ≤ data.length ∧ byteAtM data 4 = 0 ∧
        byteAtM data 5 = 0) := by
      intro hc
      exact h hc.2.1
    rw [ite_eq_right hcond]
  · intro data h
    unfold detectVersionM
    have hcond : ¬ (16 ≤ data.length ∧ byteAtM data 4 = 0 ∧
        byteAtM data 5 = 0) := by
      intro hc
      exact h hc.2.2
    rw [ite_eq_right hcond]

structure LineTableC where
  data : List Nat
  version : Nat
  textStart : Nat
  quantum : Nat
  ptrSize : Nat
  little : Bool
  nfunc : Nat
  functabOff : Nat
  funcdataOff : Nat
  funcnameOff : Nat
  cuOff : Nat
  filetabOff : Nat
  pctabOff : Nat
  deriving DecidableEq, Repr

def funcFieldSizeM (table : LineTableC) : Nat :=
  if 118 ≤ table.version then 4 else table.ptrSize

def wordAtM (data : List Nat) (off size : Nat) (little : Bool) : Nat :=
  if size = 4 then
    if little then le32M data off else be32M data off
  else if little then
    le32M data off + le32M data (off + 4) * 4294967296
  else
    be32M data off * 4294967296 + be32M data (off + 4)

/-- `gosym_func_entry_pc`: negative or `> nfunc` indices read zero. -/
def funcEntryPcM (table : LineTableC) (i : Int) : Nat :=
  if i < 0 then 0
  else if (table.nfunc : Int) < i then 0
  else
    let ii := i.toNat
    let fs := funcFieldSizeM table
    let off := table.functabOff + 2 * ii * fs
    let raw := wordAtM table.data off fs table.little
    if 118 ≤ table.version then raw + table.textStart else raw

theorem gosym_func_entry_pc_oob (table : LineTableC) (i : Int)
    (h : i < 0 ∨ (table.nfunc : Int) < i) :
    funcEntryPcM table i = 0 := by
  unfold funcEntryPcM
  rcases h with h | h
  · simp [h]
  · have hnot : ¬ i < 0 := by omega
    simp [hnot, h]

def findFuncIndexAuxM (table : LineTableC) (pc lo hi fuel : Nat) : Int :=
  match fuel with
  | 0 => (lo : Int)
  | fuel + 1 =>
      if lo + 1 < hi then
        let mid := (lo + hi) / 2
        if funcEntryPcM table (mid : Int) ≤ pc then
          findFuncIndexAuxM table pc mid hi fuel
        else
          findFuncIndexAuxM table pc lo mid fuel
      else (lo : Int)

def findFuncIndexM (table : LineTableC) (pc : Nat) : Int :=
  if table.version < 12 ∨ table.nfunc = 0 then -1
  else
    let first := funcEntryPcM table 0
    let last := funcEntryPcM table (table.nfunc : Int)
    if pc < first ∨ last ≤ pc then -1
    else findFuncIndexAuxM table pc 0 table.nfunc table.nfunc

theorem gosym_find_func_index_rejects (table : LineTableC) (pc : Nat)
    (h : table.version < 12 ∨ table.nfunc = 0) :
    findFuncIndexM table pc = -1 := by
  unfold findFuncIndexM
  simp [h]

structure PcInfoC where
  file : List Nat
  line : Int
  funcName : List Nat
  ok : Bool
  deriving DecidableEq, Repr

/-- `gosym_table_pc_to_line`: line-table lookup when present, otherwise function
    name fallback with `ok` and line `-1`. -/
def tablePcToLineM (lt : Option LineTableC)
    (lookupLT : LineTableC → Nat → PcInfoC)
    (lookupFunc : Nat → Option (List Nat)) (pc : Nat) : PcInfoC :=
  match lt with
  | some l => lookupLT l pc
  | none =>
    match lookupFunc pc with
    | some name => { file := [], line := -1, funcName := name, ok := true }
    | none => { file := [], line := -1, funcName := [], ok := false }

theorem gosym_table_pc_to_line_laws (lt : LineTableC)
    (lookupLT : LineTableC → Nat → PcInfoC)
    (lookupFunc : Nat → Option (List Nat)) (pc : Nat) :
    tablePcToLineM (some lt) lookupLT lookupFunc pc = lookupLT lt pc ∧
    (∀ name, lookupFunc pc = some name →
      tablePcToLineM none lookupLT lookupFunc pc =
        { file := [], line := -1, funcName := name, ok := true }) ∧
    (lookupFunc pc = none →
      tablePcToLineM none lookupLT lookupFunc pc =
        { file := [], line := -1, funcName := [], ok := false }) := by
  refine ⟨rfl, ?_, ?_⟩
  · intro name h
    simp [tablePcToLineM, h]
  · intro h
    simp [tablePcToLineM, h]

def decodingErrorMessageM (msg : List Nat) : List Nat := msg
def unknownFileErrorMessageM (msg : List Nat) : List Nat := msg

def unknownLineMessageM (file : List Nat) (line : Int) : List Nat :=
  file ++ [58] ++ intDigitsL line ++ strC ": unknown line number"

theorem gosym_error_messages :
    decodingErrorMessageM (strC "bad") = strC "bad" ∧
    unknownFileErrorMessageM (strC "missing") = strC "missing" ∧
    unknownLineMessageM (strC "a.go") 42 =
      strC "a.go:42: unknown line number" ∧
    unknownLineMessageM [] 0 = strC ":0: unknown line number" := by
  decide

structure ClosableLineTableC where
  data : List Nat
  pc : Int
  line : Int
  version : Nat
  textStart : Nat
  quantum : Nat
  nfunc : Nat
  nfile : Nat
  deriving DecidableEq, Repr

def closeLineTableM (table : ClosableLineTableC) : ClosableLineTableC :=
  { table with data := [], pc := 0, line := 0, nfunc := 0, nfile := 0 }

theorem gosym_close_resets (table : ClosableLineTableC) :
    (closeLineTableM table).data = [] ∧
    (closeLineTableM table).pc = 0 ∧
    (closeLineTableM table).line = 0 ∧
    (closeLineTableM table).nfunc = 0 ∧
    (closeLineTableM table).nfile = 0 ∧
    (closeLineTableM table).version = table.version ∧
    (closeLineTableM table).textStart = table.textStart ∧
    (closeLineTableM table).quantum = table.quantum := by
  simp [closeLineTableM]

end GoSymMore

/-! ## `gofmtx.x` — Sprintf scanner/spec parsing, append text, Formatter -/

namespace GoFmtxMore

structure FmtSpecC where
  leftAlign : Bool
  zeroPad : Bool
  width : Nat
  hasWidth : Bool
  precision : Nat
  hasPrecision : Bool
  verb : Nat
  deriving DecidableEq, Repr

def parseFlagsM (left zero : Bool) : List Nat → Bool × Bool × List Nat
  | [] => (left, zero, [])
  | c :: rest =>
      if c = 45 then parseFlagsM true zero rest
      else if c = 48 then parseFlagsM left true rest
      else if c = 43 ∨ c = 32 ∨ c = 35 then parseFlagsM left zero rest
      else (left, zero, c :: rest)

def parseDigitsM (acc : Nat) (started : Bool) :
    List Nat → Nat × Bool × List Nat
  | [] => (acc, started, [])
  | c :: rest =>
      if 48 ≤ c ∧ c ≤ 57 then
        parseDigitsM (acc * 10 + (c - 48)) true rest
      else (acc, started, c :: rest)

/-- Parse flags, width, optional `.precision`, and verb from the text after `%`. -/
def parseSpecM (s : List Nat) : Option (FmtSpecC × List Nat) :=
  let fl := parseFlagsM false false s
  let (left, zero, r1) := fl
  let d1 := parseDigitsM 0 false r1
  let (width, hasW, r2) := d1
  match r2 with
  | [] => none
  | 46 :: r3 =>
      let d2 := parseDigitsM 0 false r3
      let (prec, _, r4) := d2
      match r4 with
      | [] => none
      | v :: tail =>
          some ({ leftAlign := left, zeroPad := zero, width := width,
                  hasWidth := hasW, precision := prec, hasPrecision := true,
                  verb := v }, tail)
  | v :: tail =>
      some ({ leftAlign := left, zeroPad := zero, width := width,
              hasWidth := hasW, precision := 0, hasPrecision := false,
              verb := v }, tail)

mutual
def sprintfFuel (render : FmtSpecC → List Nat → List Nat) :
    Nat → List Nat → List (List Nat) → List Nat
  | 0, _, _ => []
  | _fuel + 1, [], _ => []
  | fuel + 1, c :: rest, args =>
      if c = 37 then sprintfPercentFuel render fuel rest args
      else c :: sprintfFuel render fuel rest args

def sprintfPercentFuel (render : FmtSpecC → List Nat → List Nat) :
    Nat → List Nat → List (List Nat) → List Nat
  | 0, _, _ => []
  | _fuel + 1, [], _ => [37]
  | fuel + 1, 37 :: tail, args => 37 :: sprintfFuel render fuel tail args
  | fuel + 1, rest, args =>
      match parseSpecM rest with
      | none => []
      | some (spec, tail) =>
        match args with
        | [] => [37, 33, spec.verb] ++ strC "(MISSING)" ++
            sprintfFuel render fuel tail []
        | a :: as => render spec a ++ sprintfFuel render fuel tail as
end

def sprintfM (render : FmtSpecC → List Nat → List Nat)
    (fmt : List Nat) (args : List (List Nat)) : List Nat :=
  sprintfFuel render (fmt.length + 1) fmt args

theorem gofmtx_sprintf_plain_format
    (render : FmtSpecC → List Nat → List Nat) (fmt : List Nat)
    (args : List (List Nat)) (h : ∀ c ∈ fmt, c ≠ 37) :
    sprintfM render fmt args = fmt := by
  induction fmt generalizing args with
  | nil => simp [sprintfM, sprintfFuel]
  | cons c rest ih =>
    have hc : c ≠ 37 := h c (by simp)
    have hmore : ∀ d ∈ rest, d ≠ 37 := by
      intro d hd
      exact h d (by simp [hd])
    have hrec : sprintfFuel render (rest.length + 1) rest args = rest := by
      change sprintfM render rest args = rest
      exact ih args hmore
    simp [sprintfM, sprintfFuel, hc, hrec]

theorem gofmtx_sprintf_percent_percent
    (render : FmtSpecC → List Nat → List Nat) (rest : List Nat)
    (args : List (List Nat)) :
    sprintfM render (37 :: 37 :: rest) args =
      37 :: sprintfM render rest args := by
  simp [sprintfM, sprintfFuel, sprintfPercentFuel]

theorem gofmtx_sprintf_missing_arg
    (render : FmtSpecC → List Nat → List Nat) :
    sprintfM render [37, 100] [] = strC "%!d(MISSING)" := by
  simp [sprintfM, sprintfFuel, sprintfPercentFuel, parseSpecM, parseFlagsM,
    parseDigitsM, strC]

theorem gofmtx_parse_spec_examples :
    parseSpecM (strC "-05.2f") =
      some ({ leftAlign := true, zeroPad := true, width := 5,
              hasWidth := true, precision := 2, hasPrecision := true,
              verb := 102 }, []) ∧
    parseSpecM (strC ".f") =
      some ({ leftAlign := false, zeroPad := false, width := 0,
              hasWidth := false, precision := 0, hasPrecision := true,
              verb := 102 }, []) ∧
    parseSpecM (strC "abc") =
      some ({ leftAlign := false, zeroPad := false, width := 0,
              hasWidth := false, precision := 0, hasPrecision := false,
              verb := 97 }, [98, 99]) ∧
    parseSpecM (strC "-") = none := by
  decide

def formatterFormatM (text : List Nat) (width : Nat) (hasWidth : Bool)
    (prec : Nat) (hasPrec : Bool) (left : Bool) : List Nat :=
  let t := if hasPrec ∧ prec < text.length then text.take prec else text
  if hasWidth ∧ t.length < width then
    let pad := List.replicate (width - t.length) 32
    if left then t ++ pad else pad ++ t
  else t

theorem gofmtx_formatter_precision_length (text : List Nat) (width prec : Nat)
    (left : Bool) (hprec : prec < text.length) :
    (formatterFormatM text width false prec true left).length = prec ∧
    (formatterFormatM text width true prec true left).length =
      max prec width := by
  have htake : (text.take prec).length = prec := by
    rw [List.length_take]
    exact Nat.min_eq_left (Nat.le_of_lt hprec)
  constructor
  · simp [formatterFormatM, hprec, htake]
  · unfold formatterFormatM
    by_cases hw : width ≤ prec
    · have hnot : ¬ prec < width := by omega
      have hmax : max prec width = prec := Nat.max_eq_left hw
      rw [hmax]
      simp [hprec, htake, hnot]
    · have hlt : prec < width := by omega
      have hmax : max prec width = width := Nat.max_eq_right (Nat.le_of_lt hlt)
      rw [hmax]
      by_cases hleft : left
      · simp [hprec, htake, hlt, hleft, List.length_replicate]
        omega
      · simp [hprec, htake, hlt, hleft, List.length_replicate]
        omega

def isSpaceM (code : Nat) : Bool :=
  decide (code = 32 ∨ code = 9 ∨ code = 10 ∨ code = 13 ∨
    code = 11 ∨ code = 12)

def sscanfPredM (kind code : Nat) : Bool :=
  if kind = 100 then
    decide ((48 ≤ code ∧ code ≤ 57) ∨ code = 43 ∨ code = 45 ∨
      code = 120 ∨ code = 88 ∨ (97 ≤ code ∧ code ≤ 102) ∨
      (65 ≤ code ∧ code ≤ 70))
  else if kind = 102 ∨ kind = 101 ∨ kind = 103 then
    decide ((48 ≤ code ∧ code ≤ 57) ∨ code = 43 ∨ code = 45 ∨
      code = 46 ∨ code = 101 ∨ code = 69)
  else if kind = 116 then
    decide ((65 ≤ code ∧ code ≤ 90) ∨ (97 ≤ code ∧ code ≤ 122))
  else
    !isSpaceM code

theorem gofmtx_sscanf_pred_laws :
    (∀ kind code, kind ≠ 100 → kind ≠ 102 → kind ≠ 101 →
      kind ≠ 103 → kind ≠ 116 →
      (sscanfPredM kind code = true ↔ isSpaceM code = false)) ∧
    sscanfPredM 100 57 = true ∧ sscanfPredM 100 65 = true ∧
    sscanfPredM 100 103 = false ∧ sscanfPredM 102 46 = true ∧
    sscanfPredM 102 32 = false ∧ sscanfPredM 116 65 = true ∧
    sscanfPredM 116 95 = false ∧ sscanfPredM 115 32 = false ∧
    sscanfPredM 115 65 = true ∧ sscanfPredM 103 101 = true := by
  constructor
  · intro kind code h1 h2 h3 h4 h5
    unfold sscanfPredM
    have h23 : ¬ (kind = 102 ∨ kind = 101 ∨ kind = 103) := by
      intro h
      rcases h with h | h | h
      · exact h2 h
      · exact h3 h
      · exact h4 h
    simp [h1, h23, h5]
  · decide

end GoFmtxMore


/-! ## `goconstant.x` — integer literal cleaning, rune/string kinds, decimal -/

namespace GoConstantMore

def digitValM (c : Nat) : Option Nat :=
  if 48 ≤ c ∧ c ≤ 57 then some (c - 48)
  else if 65 ≤ c ∧ c ≤ 90 then some (c - 55)
  else if 97 ≤ c ∧ c ≤ 122 then some (c - 87)
  else none

def parseDigitsBaseM (base acc : Nat) : List Nat → Option Nat
  | [] => some acc
  | c :: rest =>
      match digitValM c with
      | none => none
      | some d =>
          if d < base then parseDigitsBaseM base (acc * base + d) rest
          else none

def stripUnderscoresM : List Nat → List Nat
  | [] => []
  | c :: rest =>
      if c = 95 then stripUnderscoresM rest else c :: stripUnderscoresM rest

def unescapeListM : List Nat → List Nat
  | [] => []
  | 92 :: e :: rest =>
      (match e with
        | 110 => 10
        | 116 => 9
        | 114 => 13
        | 92 => 92
        | 34 => 34
        | 39 => 39
        | x => x) :: unescapeListM rest
  | c :: rest => c :: unescapeListM rest

def unquoteM (text : List Nat) : List Nat :=
  if text.length < 2 then text
  else unescapeListM ((text.drop 1).take (text.length - 2))

inductive ConstValueC where
  | intVal (n : Int)
  | stringVal (text : List Nat)
  | otherVal
  deriving DecidableEq, Repr

inductive ConstResultC where
  | ok (v : ConstValueC)
  | error (msg : List Nat)
  deriving DecidableEq, Repr

/-- `goconstant_make_from_literal` for `GOCONSTANT_INT` (3): underscore
    stripping, sign, base prefixes and base defaulting as in the source. -/
def makeIntLiteralM (base : Nat) (text : List Nat) : ConstResultC :=
  let stripped := stripUnderscoresM text
  let stripped := match stripped with
    | 43 :: rest => rest
    | _ => stripped
  let (neg, digits) := match stripped with
    | 45 :: rest => (true, rest)
    | _ => (false, stripped)
  let (actualBase, digits) :=
    match digits with
    | 48 :: second :: rest =>
        if second = 120 ∨ second = 88 then (16, rest)
        else if second = 98 ∨ second = 66 then (2, rest)
        else if second = 111 ∨ second = 79 then (8, rest)
        else if base = 0 then (8, second :: rest)
        else (base, digits)
    | _ => (base, digits)
  let finalBase := if actualBase = 0 then 10 else actualBase
  match parseDigitsBaseM finalBase 0 digits with
  | some n => .ok (.intVal (if neg then -(n : Int) else (n : Int)))
  | none => .error (strC "invalid integer literal: " ++ text)

def makeRuneLiteralM (text : List Nat) : ConstResultC :=
  let s := unquoteM text
  match s with
  | [c] => .ok (.intVal (c : Int))
  | _ => .error (strC "invalid rune literal")

/-- `goconstant_make_from_literal` dispatch: int (3), float (4, abstracted),
    string (2), rune (6), and unsupported kinds. -/
def makeFromLiteralM (kind base : Nat) (text : List Nat) : ConstResultC :=
  if kind = 3 then makeIntLiteralM base text
  else if kind = 4 then .ok .otherVal
  else if kind = 2 then .ok (.stringVal text)
  else if kind = 6 then makeRuneLiteralM text
  else .error (strC "unsupported literal kind")

def constResultValueM : ConstResultC → ConstValueC
  | .ok v => v
  | .error _ => .otherVal

def makeFromBytesM (kind : Nat) (text : List Nat) : ConstValueC :=
  constResultValueM (makeFromLiteralM kind 0 text)

def bytesUnsupportedM : ConstResultC :=
  .error (strC "goconstant.bytes: unsupported")

theorem goconstant_parse_int_examples :
    makeIntLiteralM 0 (strC "42") = .ok (.intVal 42) ∧
    makeIntLiteralM 0 (strC "0x1_0") = .ok (.intVal 16) ∧
    makeIntLiteralM 0 (strC "-0b101") = .ok (.intVal (-5)) ∧
    makeIntLiteralM 0 (strC "0o17") = .ok (.intVal 15) ∧
    makeIntLiteralM 0 (strC "010") = .ok (.intVal 8) ∧
    makeIntLiteralM 16 (strC "ff") = .ok (.intVal 255) ∧
    makeIntLiteralM 0 (strC "-0x2A") = .ok (.intVal (-42)) := by
  decide

theorem goconstant_parse_int_invalid_digits :
    makeIntLiteralM 10 (strC "12z") =
      .error (strC "invalid integer literal: 12z") ∧
    makeIntLiteralM 2 (strC "102") =
      .error (strC "invalid integer literal: 102") ∧
    makeIntLiteralM 8 (strC "0o18") =
      .error (strC "invalid integer literal: 0o18") := by
  decide

theorem goconstant_make_rune_literal :
    makeFromLiteralM 6 0 (strC "'a'") = .ok (.intVal 97) ∧
    makeFromLiteralM 6 0 [39, 92, 110, 39] = .ok (.intVal 10) ∧
    makeFromLiteralM 6 0 (strC "'ab'") =
      .error (strC "invalid rune literal") ∧
    makeFromLiteralM 6 0 (strC "''") =
      .error (strC "invalid rune literal") := by
  decide

theorem goconstant_make_from_literal_kinds :
    makeFromLiteralM 2 0 (strC "hello") =
      .ok (.stringVal (strC "hello")) ∧
    makeFromLiteralM 4 0 (strC "1.5") = .ok .otherVal ∧
    makeFromLiteralM 7 0 (strC "x") =
      .error (strC "unsupported literal kind") ∧
    makeFromLiteralM 0 0 (strC "x") =
      .error (strC "unsupported literal kind") := by
  decide

def findLastExpAuxM (idx : Nat) (last : Option Nat) : List Nat → Option Nat
  | [] => last
  | c :: rest =>
      if c = 101 ∨ c = 69 then
        findLastExpAuxM (idx + 1) (some idx) rest
      else findLastExpAuxM (idx + 1) last rest

def findLastDotAuxM (idx : Nat) (last : Option Nat) : List Nat → Option Nat
  | [] => last
  | c :: rest =>
      if c = 46 then
        findLastDotAuxM (idx + 1) (some idx) rest
      else findLastDotAuxM (idx + 1) last rest

def parseExpM (s : List Nat) : Int :=
  let (neg, ds) := match s with
    | 45 :: rest => (true, rest)
    | 43 :: rest => (false, rest)
    | _ => (false, s)
  let n := (parseDigitsBaseM 10 0 ds).getD 0
  if neg then -(n : Int) else (n : Int)

def digitsOnlyValueM (acc : Nat) : List Nat → Nat
  | [] => acc
  | c :: rest =>
      if 48 ≤ c ∧ c ≤ 57 then
        digitsOnlyValueM (acc * 10 + (c - 48)) rest
      else digitsOnlyValueM acc rest

def pow10NatM : Nat → Nat
  | 0 => 1
  | k + 1 => 10 * pow10NatM k

def reduceRatM (num den : Int) : Int × Int :=
  if den = 0 then (num, 1)
  else
    let g := Nat.gcd num.natAbs den.natAbs
    if g = 0 ∨ g = 1 then (num, den)
    else (num / (g : Int), den / (g : Int))

/-- `goconstant_parse_decimal`: sign, last exponent marker, decimal point,
    digits (non-digits ignored), scale and gcd reduction over `Int` rationals. -/
def parseDecimalM (text : List Nat) : Int × Int :=
  let (neg, s) := match text with
    | 45 :: rest => (true, rest)
    | 43 :: rest => (false, rest)
    | _ => (false, text)
  let (mantissa, exponent) :=
    match findLastExpAuxM 0 none s with
    | some i => (s.take i, parseExpM (s.drop (i + 1)))
    | none => (s, 0)
  let (digits, fracDigits) :=
    match findLastDotAuxM 0 none mantissa with
    | some i => (mantissa.take i ++ mantissa.drop (i + 1),
                 mantissa.length - i - 1)
    | none => (mantissa, 0)
  let magnitude := digitsOnlyValueM 0 digits
  let signedNum : Int := if neg then -(magnitude : Int) else (magnitude : Int)
  let scale : Int := exponent - (fracDigits : Int)
  let (num, den) :=
    if 0 ≤ scale then
      (signedNum * (pow10NatM scale.toNat : Int), (1 : Int))
    else (signedNum, (pow10NatM (-scale).toNat : Int))
  reduceRatM num den

theorem goconstant_parse_decimal_examples :
    parseDecimalM (strC "1.25") = (5, 4) ∧
    parseDecimalM (strC "-0.5") = (-1, 2) ∧
    parseDecimalM (strC "1e3") = (1000, 1) ∧
    parseDecimalM (strC "+12e-1") = (6, 5) ∧
    parseDecimalM (strC "1.2e1") = (12, 1) ∧
    parseDecimalM (strC "3.14") = (157, 50) ∧
    parseDecimalM (strC "0") = (0, 1) := by
  decide

theorem goconstant_make_from_bytes_and_bytes_contract :
    makeFromBytesM 3 (strC "42") = .intVal 42 ∧
    makeFromBytesM 3 (strC "bad") = .otherVal ∧
    makeFromBytesM 7 (strC "x") = .otherVal ∧
    bytesUnsupportedM = .error (strC "goconstant.bytes: unsupported") := by
  decide

end GoConstantMore


/-! ## `gowinffi.x` — UTF-16 units, argument access, C strings, syscall args -/

namespace GoWinFfiMore

def utf16UnitCountM (cp : Nat) : Nat :=
  if cp ≤ 65535 then 1 else 2

def utf16UnitsM : List Nat → Nat
  | [] => 0
  | c :: rest => utf16UnitCountM c + utf16UnitsM rest

theorem gowinffi_utf16_units_laws (xs : List Nat) :
    (xs.length ≤ utf16UnitsM xs ∧
     utf16UnitsM xs ≤ 2 * xs.length) ∧
    ((∀ x ∈ xs, x < 65536) → utf16UnitsM xs = xs.length) := by
  have h1 : ∀ l : List Nat, l.length ≤ utf16UnitsM l := by
    intro l
    induction l with
    | nil => simp [utf16UnitsM]
    | cons c rest ih =>
      have hc : 1 ≤ utf16UnitCountM c := by
        unfold utf16UnitCountM
        by_cases h : c ≤ 65535 <;> simp [h]
      simp [utf16UnitsM]
      omega
  have h2 : ∀ l : List Nat, utf16UnitsM l ≤ 2 * l.length := by
    intro l
    induction l with
    | nil => simp [utf16UnitsM]
    | cons c rest ih =>
      have hc : utf16UnitCountM c ≤ 2 := by
        unfold utf16UnitCountM
        by_cases h : c ≤ 65535 <;> simp [h]
      simp [utf16UnitsM]
      omega
  have h3 : ∀ l : List Nat,
      (∀ x ∈ l, x < 65536) → utf16UnitsM l = l.length := by
    intro l
    induction l with
    | nil => intro _; simp [utf16UnitsM]
    | cons c rest ih =>
      intro h
      have hc : c < 65536 := h c (by simp)
      have hc' : c ≤ 65535 := by omega
      have hrest : ∀ x ∈ rest, x < 65536 := by
        intro x hx
        exact h x (by simp [hx])
      simp [utf16UnitsM, utf16UnitCountM, hc', ih hrest]
      omega
  exact ⟨⟨h1 xs, h2 xs⟩, h3 xs⟩

def argAtM : List Nat → Nat → Nat
  | [], _ => 0
  | a :: _, 0 => a
  | _ :: rest, k + 1 => argAtM rest k

theorem gowinffi_arg_at_laws :
    (∀ (args : List Nat) (i : Nat), args.length ≤ i → argAtM args i = 0) ∧
    argAtM [5, 7, 9] 0 = 5 ∧ argAtM [5, 7, 9] 1 = 7 ∧
    argAtM [5, 7, 9] 2 = 9 ∧ argAtM [5, 7, 9] 3 = 0 ∧
    argAtM [] 0 = 0 := by
  constructor
  · intro args i h
    induction args generalizing i with
    | nil => simp [argAtM]
    | cons a rest ih =>
      cases i with
      | zero => simp at h
      | succ k =>
        have hk : rest.length ≤ k := by simpa using h
        simp [argAtM, ih k hk]
  · decide

def takeUntilZeroM : List Nat → List Nat
  | [] => []
  | b :: rest => if b = 0 then [] else b :: takeUntilZeroM rest

def readCstrFixedM (data : List Nat) (maxLen : Nat) : List Nat :=
  if maxLen = 0 then [] else takeUntilZeroM (data.take maxLen)

theorem gowinffi_read_cstr_fixed_laws (data : List Nat) (maxLen : Nat) :
    readCstrFixedM data 0 = [] ∧
    (readCstrFixedM data maxLen).length ≤ maxLen ∧
    readCstrFixedM [65, 66, 0, 67] 4 = [65, 66] ∧
    readCstrFixedM [65, 66, 0, 67] 1 = [65] ∧
    readCstrFixedM [0, 65] 2 = [] ∧
    readCstrFixedM [65, 66, 67, 68] 3 = [65, 66, 67] := by
  have htake : ∀ l : List Nat, (takeUntilZeroM l).length ≤ l.length := by
    intro l
    induction l with
    | nil => simp [takeUntilZeroM]
    | cons b rest ih =>
      by_cases hb : b = 0
      · simp [takeUntilZeroM, hb]
      · simp [takeUntilZeroM, hb]
        omega
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · simp [readCstrFixedM]
  · unfold readCstrFixedM
    by_cases h : maxLen = 0
    · simp [h]
    · simp [h]
      have hlen := htake (data.take maxLen)
      rw [List.length_take] at hlen
      have hmin : min maxLen data.length ≤ maxLen := Nat.min_le_left _ _
      omega
  · decide
  · decide
  · decide
  · decide

def takeNM : Nat → List Nat → List Nat
  | 0, _ => []
  | _, [] => []
  | k + 1, a :: rest => a :: takeNM k rest

/-- Syscall argument list built up to `nargs`, capped at the 18-argument
    maximum of `gowinffi_syscall18` (and the largest raw call arity). -/
def syscallArgsM (nargs : Int) (args : List Nat) : List Nat :=
  if nargs ≤ 0 then [] else takeNM (min nargs.toNat 18) args

theorem gowinffi_syscall_args_laws :
    (∀ (nargs : Int) (args : List Nat), nargs ≤ 0 →
      syscallArgsM nargs args = []) ∧
    (∀ (nargs : Int) (args : List Nat),
      (syscallArgsM nargs args).length ≤ args.length) ∧
    syscallArgsM 0 [11, 22, 33] = [] ∧
    syscallArgsM 1 [11, 22, 33] = [11] ∧
    syscallArgsM 2 [11, 22, 33] = [11, 22] ∧
    syscallArgsM 3 [11, 22, 33] = [11, 22, 33] ∧
    syscallArgsM 5 [11, 22, 33] = [11, 22, 33] ∧
    (syscallArgsM 20 (List.replicate 20 7)).length = 18 := by
  have htakeLen : ∀ (k : Nat) (l : List Nat),
      (takeNM k l).length ≤ l.length := by
    intro k l
    induction k generalizing l with
    | zero => simp [takeNM]
    | succ k ih =>
      cases l with
      | nil => simp [takeNM]
      | cons a rest =>
        simp [takeNM]
        have h := ih rest
        omega
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro nargs args h
    unfold syscallArgsM
    simp [h]
  · intro nargs args
    unfold syscallArgsM
    by_cases h : nargs ≤ 0
    · simp [h]
    · simp [h]
      exact htakeLen (min nargs.toNat 18) args
  · decide
  · decide
  · decide
  · decide
  · decide
  · decide

end GoWinFfiMore

/-! ## `gosyswin.x` — FFI struct layouts, env block offsets, result guards -/

namespace GoSysWinMore

def layoutFitsM (size : Nat) (fields : List (Nat × Nat)) : Bool :=
  fields.all (fun f => decide (f.1 + f.2 ≤ size))

def gsStartupSizeM : Nat := 104
def gsStartupFieldsM : List (Nat × Nat) :=
  [(0, 4), (16, 8), (24, 8), (32, 4), (36, 4), (40, 4), (44, 4),
   (48, 4), (52, 4), (56, 4), (60, 4), (64, 2), (80, 8), (88, 8), (96, 8)]

def gsFindDataSizeM : Nat := 592
def gsFindDataFieldsM : List (Nat × Nat) :=
  [(0, 4), (4, 8), (12, 8), (20, 8), (28, 4), (32, 4), (36, 4), (40, 4),
   (44, 520), (564, 28)]

def gsProcessEntrySizeM : Nat := 568
def gsProcessEntryFieldsM : List (Nat × Nat) :=
  [(0, 4), (4, 4), (8, 4), (16, 8), (24, 4), (28, 4), (32, 4), (36, 4),
   (40, 4), (44, 520)]

def gsByHandleInfoSizeM : Nat := 52
def gsProcessTimesSizeM : Nat := 32
def gsProcessInformationSizeM : Nat := 24

theorem gosyswin_struct_layouts :
    gsStartupSizeM = 104 ∧
    gsStartupFieldsM =
      [(0, 4), (16, 8), (24, 8), (32, 4), (36, 4), (40, 4), (44, 4),
       (48, 4), (52, 4), (56, 4), (60, 4), (64, 2), (80, 8), (88, 8), (96, 8)] ∧
    layoutFitsM gsStartupSizeM gsStartupFieldsM = true ∧
    gsFindDataSizeM = 592 ∧
    gsFindDataFieldsM =
      [(0, 4), (4, 8), (12, 8), (20, 8), (28, 4), (32, 4), (36, 4), (40, 4),
       (44, 520), (564, 28)] ∧
    layoutFitsM gsFindDataSizeM gsFindDataFieldsM = true ∧
    44 + 520 = 564 ∧ 564 + 28 = 592 ∧
    gsProcessEntrySizeM = 568 ∧
    gsProcessEntryFieldsM =
      [(0, 4), (4, 4), (8, 4), (16, 8), (24, 4), (28, 4), (32, 4), (36, 4),
       (40, 4), (44, 520)] ∧
    layoutFitsM gsProcessEntrySizeM gsProcessEntryFieldsM = true ∧
    gsByHandleInfoSizeM = 52 ∧ gsProcessTimesSizeM = 32 ∧
    gsProcessInformationSizeM = 24 := by
  decide

def sumSuccM : List Nat → Nat
  | [] => 0
  | l :: ls => (l + 1) + sumSuccM ls

def envTotalUnitsM (lens : List Nat) : Nat := 1 + sumSuccM lens
def envTotalBytesM (lens : List Nat) : Nat := 2 * envTotalUnitsM lens
def envEndOffsetM (lens : List Nat) : Nat := 2 * sumSuccM lens

def envOffsetsAuxM (off : Nat) : List Nat → List Nat
  | [] => []
  | l :: ls => off :: envOffsetsAuxM (off + (l + 1) * 2) ls

theorem gosyswin_env_layout_laws :
    (∀ lens : List Nat, (envOffsetsAuxM 0 lens).length = lens.length) ∧
    (∀ (off : Nat) (lens : List Nat),
      (envOffsetsAuxM off lens).length = lens.length) ∧
    (∀ (l : Nat) (ls : List Nat),
      envOffsetsAuxM 0 (l :: ls) = 0 :: envOffsetsAuxM ((l + 1) * 2) ls) ∧
    (∀ lens : List Nat, envEndOffsetM lens + 2 = envTotalBytesM lens) ∧
    envOffsetsAuxM 0 [1, 2] = [0, 4] ∧
    envTotalBytesM [1, 2] = 12 ∧
    envEndOffsetM [1, 2] = 10 := by
  have hlen : ∀ (off : Nat) (lens : List Nat),
      (envOffsetsAuxM off lens).length = lens.length := by
    intro off lens
    induction lens generalizing off with
    | nil => rfl
    | cons l ls ih =>
      have hrec := ih (off + (l + 1) * 2)
      simp [envOffsetsAuxM, hrec]
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro lens; exact hlen 0 lens
  · exact hlen
  · intro l ls
    simp [envOffsetsAuxM]
  · intro lens
    unfold envEndOffsetM envTotalBytesM envTotalUnitsM
    omega
  · decide
  · decide
  · decide

def gsVersionResultM (version errno : Nat) : Except Nat Nat :=
  if version = 0 then .error (if errno = 0 then 1 else errno)
  else .ok version

def gsWaitResultM (code errno : Nat) : Except Nat Nat :=
  if code = 4294967295 then .error (if errno = 0 then 6 else errno)
  else .ok code

def gsFindFirstResultM (handle : Int) (errno : Nat) : Except Nat Int :=
  if handle = -1 ∨ handle = 0 then .error (if errno = 0 then 2 else errno)
  else .ok handle

def gsFindNextResultM (ok : Bool) (errno : Nat) : Except Nat Unit :=
  if ok then .ok () else .error (if errno = 0 then 18 else errno)

theorem gosyswin_result_classification_laws :
    (∀ (errno : Nat), gsVersionResultM 0 errno =
      .error (if errno = 0 then 1 else errno)) ∧
    (∀ (version errno : Nat), version ≠ 0 →
      gsVersionResultM version errno = .ok version) ∧
    (∀ (code errno : Nat), code ≠ 4294967295 →
      gsWaitResultM code errno = .ok code) ∧
    (∀ (handle : Int) (errno : Nat), handle ≠ -1 → handle ≠ 0 →
      gsFindFirstResultM handle errno = .ok handle) ∧
    (∀ (errno : Nat), gsFindNextResultM false errno =
      .error (if errno = 0 then 18 else errno)) ∧
    (∀ (errno : Nat), gsFindNextResultM true errno = .ok ()) ∧
    gsVersionResultM 0 0 = .error 1 ∧
    gsWaitResultM 4294967295 0 = .error 6 ∧
    gsFindFirstResultM (-1) 0 = .error 2 ∧
    gsFindFirstResultM 42 0 = .ok 42 ∧
    gsFindNextResultM false 0 = .error 18 := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro errno
    unfold gsVersionResultM
    simp
  · intro version errno h
    unfold gsVersionResultM
    simp [h]
  · intro code errno h
    unfold gsWaitResultM
    simp [h]
  · intro handle errno h1 h2
    unfold gsFindFirstResultM
    simp [h1, h2]
  · intro errno
    unfold gsFindNextResultM
    simp
  · intro errno
    unfold gsFindNextResultM
    simp
  · unfold gsVersionResultM; simp
  · unfold gsWaitResultM; simp
  · unfold gsFindFirstResultM; simp
  · unfold gsFindFirstResultM; simp
  · unfold gsFindNextResultM; simp

end GoSysWinMore

/-! ## `gosyswin2.x` — lookup guards, NetAPI pointers, capacity growth -/

namespace GoSysWin2More

def syscallEINVALM : Nat := 536870951

def lookupAccountGuardM (account : List Nat) : Option (List Nat × Nat) :=
  if account = [] then
    some (strC "LookupAccountName: empty account name", syscallEINVALM)
  else none

def lookupSidGuardM (account : List Nat) : Option (List Nat × Nat) :=
  if account = [] then
    some (strC "LookupSID: empty account name", syscallEINVALM)
  else none

theorem gosyswin2_lookup_guards :
    lookupAccountGuardM [] =
      some (strC "LookupAccountName: empty account name", 536870951) ∧
    lookupSidGuardM [] =
      some (strC "LookupSID: empty account name", 536870951) ∧
    (∀ account : List Nat, account ≠ [] →
      lookupAccountGuardM account = none ∧ lookupSidGuardM account = none) := by
  refine ⟨?_, ?_, ?_⟩
  · decide
  · decide
  · intro account h
    simp [lookupAccountGuardM, lookupSidGuardM, h]

def netUserInfo0NameM (ptr : Int) (readPtr : Int → Nat → Int)
    (readWstr : Int → List Nat) : List Nat :=
  if ptr = 0 then [] else readWstr (readPtr ptr 0)

structure UserInfo10C where
  name : List Nat
  comment : List Nat
  userComment : List Nat
  fullName : List Nat
  deriving DecidableEq, Repr

def netUserInfo10M (ptr : Int) (readPtr : Int → Nat → Int)
    (readWstr : Int → List Nat) : UserInfo10C :=
  if ptr = 0 then
    { name := [], comment := [], userComment := [], fullName := [] }
  else
    { name := readWstr (readPtr ptr 0),
      comment := readWstr (readPtr ptr 8),
      userComment := readWstr (readPtr ptr 16),
      fullName := readWstr (readPtr ptr 24) }

theorem gosyswin2_net_user_guards
    (readPtr : Int → Nat → Int) (readWstr : Int → List Nat) :
    netUserInfo0NameM 0 readPtr readWstr = [] ∧
    netUserInfo10M 0 readPtr readWstr =
      { name := [], comment := [], userComment := [], fullName := [] } ∧
    (∀ ptr : Int, ptr ≠ 0 →
      netUserInfo0NameM ptr readPtr readWstr = readWstr (readPtr ptr 0)) ∧
    (∀ ptr : Int, ptr ≠ 0 →
      (netUserInfo10M ptr readPtr readWstr).name = readWstr (readPtr ptr 0) ∧
      (netUserInfo10M ptr readPtr readWstr).comment = readWstr (readPtr ptr 8) ∧
      (netUserInfo10M ptr readPtr readWstr).userComment =
        readWstr (readPtr ptr 16) ∧
      (netUserInfo10M ptr readPtr readWstr).fullName =
        readWstr (readPtr ptr 24)) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp [netUserInfo0NameM]
  · simp [netUserInfo10M]
  · intro ptr h
    simp [netUserInfo0NameM, h]
  · intro ptr h
    simp [netUserInfo10M, h]

def translateCapLimitM : Nat := 65536
def tokenInfoCapLimitM : Nat := 1048576
def regValueCapLimitM : Nat := 67108864

def growCapacityM (limit current needed : Nat) : Nat :=
  if current < needed ∧ needed ≤ limit then needed else current

def regQueryRejectM (cap : Nat) : Bool :=
  decide (regValueCapLimitM < cap)

theorem gosyswin2_capacity_laws :
    (∀ limit current needed : Nat,
      current ≤ growCapacityM limit current needed ∧
      (current ≤ limit → growCapacityM limit current needed ≤ limit)) ∧
    (∀ limit current needed : Nat,
      current < needed → needed ≤ limit →
      growCapacityM limit current needed = needed) ∧
    (∀ limit current needed : Nat,
      (needed ≤ current ∨ limit < needed) →
      growCapacityM limit current needed = current) ∧
    (∀ cap : Nat, regQueryRejectM cap = true ↔ 67108864 < cap) ∧
    regQueryRejectM 67108864 = false ∧
    regQueryRejectM 67108865 = true ∧
    translateCapLimitM = 65536 ∧ tokenInfoCapLimitM = 1048576 ∧
    regValueCapLimitM = 67108864 := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro limit current needed
    unfold growCapacityM
    by_cases h : current < needed ∧ needed ≤ limit
    · rw [ite_eq_left h]
      constructor
      · omega
      · intro _; exact h.2
    · rw [ite_eq_right h]
      constructor
      · omega
      · intro hc; exact hc
  · intro limit current needed h1 h2
    unfold growCapacityM
    rw [ite_eq_left ⟨h1, h2⟩]
  · intro limit current needed h
    unfold growCapacityM
    have hnot : ¬ (current < needed ∧ needed ≤ limit) := by
      intro hc
      rcases h with hle | hlt
      · omega
      · omega
    rw [ite_eq_right hnot]
  · intro cap
    unfold regQueryRejectM regValueCapLimitM
    by_cases h : 67108864 < cap <;> simp [h]
  · decide
  · decide
  · decide
  · decide
  · decide

end GoSysWin2More
