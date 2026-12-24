import Init

/-!
# Core Lean model of `stdlib/ext/compat-zig/zalgdecl.x`

`zalgdecl.x` is a declaration-only module: it defines 90 public record types,
all named `ZigAlgDecl_*`, each with the same six-field schema
`value: integer, code: integer, handle: integer, ptr: integer, size: integer,
message: string`.  This file records the exact declaration table, the field
schema, and executable validation predicates for names, records, constants,
tables, and the whole module, together with machine-checked proofs.

Core-only (`import Init`), no Mathlib, no axioms; closed finite checks use kernel reduction only.
-/

namespace XDesign.Stdlib.ZigDecl3

/-! ## 1. Field schema -/

inductive FieldType where
  | integer
  | string
  deriving DecidableEq, Repr

structure FieldSpec where
  name : String
  ty : FieldType
  deriving DecidableEq, Repr

/-- Exact schema shared by all 90 `zalgdecl.x` records, in source order. -/
def expectedSchema : List FieldSpec :=
  [ { name := "value", ty := .integer }
  , { name := "code", ty := .integer }
  , { name := "handle", ty := .integer }
  , { name := "ptr", ty := .integer }
  , { name := "size", ty := .integer }
  , { name := "message", ty := .string }
  ]

theorem expectedSchema_length : expectedSchema.length = 6 := by decide

theorem expectedSchema_names :
    expectedSchema.map (fun f => f.name) =
      ["value", "code", "handle", "ptr", "size", "message"] := by decide

theorem expectedSchema_nodup :
    (expectedSchema.map (fun f => f.name)).Nodup := by decide

theorem expectedSchema_integer_fields :
    expectedSchema.filter (fun f => f.ty == FieldType.integer) =
      [ { name := "value", ty := .integer }
      , { name := "code", ty := .integer }
      , { name := "handle", ty := .integer }
      , { name := "ptr", ty := .integer }
      , { name := "size", ty := .integer }
      ] := by decide

theorem expectedSchema_string_fields :
    expectedSchema.filter (fun f => f.ty == FieldType.string) =
      [ { name := "message", ty := .string } ] := by decide

theorem expectedSchema_integer_count :
    (expectedSchema.filter (fun f => f.ty == FieldType.integer)).length = 5 := by
  rw [expectedSchema_integer_fields]
  decide

theorem expectedSchema_string_count :
    (expectedSchema.filter (fun f => f.ty == FieldType.string)).length = 1 := by
  rw [expectedSchema_string_fields]
  decide

theorem expectedSchema_other_type_count :
    (expectedSchema.filter (fun f => f.ty != FieldType.integer && f.ty != FieldType.string)).length = 0 := by
  decide

/-- Look up a field type by field name in a schema. -/
def lookupField : List FieldSpec → String → Option FieldType
  | [], _ => none
  | f :: rest, n => if f.name = n then some f.ty else lookupField rest n

theorem lookupField_expected_value :
    lookupField expectedSchema "value" = some FieldType.integer := by decide
theorem lookupField_expected_code :
    lookupField expectedSchema "code" = some FieldType.integer := by decide
theorem lookupField_expected_handle :
    lookupField expectedSchema "handle" = some FieldType.integer := by decide
theorem lookupField_expected_ptr :
    lookupField expectedSchema "ptr" = some FieldType.integer := by decide
theorem lookupField_expected_size :
    lookupField expectedSchema "size" = some FieldType.integer := by decide
theorem lookupField_expected_message :
    lookupField expectedSchema "message" = some FieldType.string := by decide
theorem lookupField_expected_missing :
    lookupField expectedSchema "missing" = none := by decide

theorem lookupField_cons_head (f : FieldSpec) (rest : List FieldSpec) :
    lookupField (f :: rest) f.name = some f.ty := by
  simp [lookupField]

theorem lookupField_cons_tail (f : FieldSpec) (rest : List FieldSpec) (n : String)
    (h : f.name ≠ n) :
    lookupField (f :: rest) n = lookupField rest n := by
  simp [lookupField, h]

/-- Positional field lookup. -/
def fieldAt? : List FieldSpec → Nat → Option FieldSpec
  | [], _ => none
  | f :: _, 0 => some f
  | _ :: rest, n + 1 => fieldAt? rest n

theorem fieldAt?_expected_0 : fieldAt? expectedSchema 0 = some { name := "value", ty := .integer } := by decide
theorem fieldAt?_expected_1 : fieldAt? expectedSchema 1 = some { name := "code", ty := .integer } := by decide
theorem fieldAt?_expected_2 : fieldAt? expectedSchema 2 = some { name := "handle", ty := .integer } := by decide
theorem fieldAt?_expected_3 : fieldAt? expectedSchema 3 = some { name := "ptr", ty := .integer } := by decide
theorem fieldAt?_expected_4 : fieldAt? expectedSchema 4 = some { name := "size", ty := .integer } := by decide
theorem fieldAt?_expected_5 : fieldAt? expectedSchema 5 = some { name := "message", ty := .string } := by decide
theorem fieldAt?_expected_out_of_range : fieldAt? expectedSchema 6 = none := by decide

/-- Exact schema validation for one record's field list. -/
def validRecordFields (fields : List FieldSpec) : Bool :=
  fields == expectedSchema

theorem validRecordFields_expected : validRecordFields expectedSchema = true := by decide

theorem validRecordFields_iff (fields : List FieldSpec) :
    validRecordFields fields = true ↔ fields = expectedSchema := by
  unfold validRecordFields
  simp

/-! ## 2. Declaration-name validation -/

def recordPrefix : String := "ZigAlgDecl_"

theorem recordPrefix_length : recordPrefix.length = 11 := by decide

/-- Structural character-level prefix test (core-reducible, unlike
    `String.startsWith` whose implementation is opaque to `decide`). -/
def isPrefixChar : List Char → List Char → Bool
  | [], _ => true
  | _ :: _, [] => false
  | c :: cs, d :: ds => (c == d) && isPrefixChar cs ds

def hasRecordPrefix (n : String) : Bool :=
  isPrefixChar recordPrefix.toList n.toList

/-- A record name is valid iff it starts with `ZigAlgDecl_` and has a
    non-empty suffix. -/
def validRecordName (n : String) : Bool :=
  hasRecordPrefix n && recordPrefix.length < n.length

theorem validRecordName_iff (n : String) :
    validRecordName n = true ↔
      hasRecordPrefix n = true ∧ recordPrefix.length < n.length := by
  unfold validRecordName hasRecordPrefix
  simp

theorem validRecordName_imp_prefix (n : String) (h : validRecordName n = true) :
    hasRecordPrefix n = true :=
  ((validRecordName_iff n).mp h).1

theorem validRecordName_imp_length (n : String) (h : validRecordName n = true) :
    recordPrefix.length < n.length :=
  ((validRecordName_iff n).mp h).2

theorem validRecordName_example_random : validRecordName "ZigAlgDecl_Random" = true := by decide
theorem validRecordName_example_bit_set_Array : validRecordName "ZigAlgDecl_bit_set_Array" = true := by decide
theorem validRecordName_example_zon : validRecordName "ZigAlgDecl_zon" = true := by decide
theorem validRecordName_reject_no_prefix : validRecordName "Random" = false := by decide
theorem validRecordName_reject_empty : validRecordName "" = false := by decide
theorem validRecordName_reject_prefix_only : validRecordName "ZigAlgDecl_" = false := by decide
theorem validRecordName_reject_lowercase_prefix : validRecordName "zigalgdecl_Random" = false := by decide
theorem validRecordName_suffix_dot_syntactic : validRecordName "ZigAlgDecl_Random.dot" = true := by decide
theorem validRecordName_reject_embedded_only : validRecordName "XZigAlgDecl_Random" = false := by decide
theorem validRecordName_suffix_space_syntactic : validRecordName "ZigAlgDecl_ " = true := by decide
theorem validRecordName_reject_spaced_prefix : validRecordName " ZigAlgDecl_Random" = false := by decide

/-! ## 3. Exact declaration-name table from `zalgdecl.x` -/

/-- The 90 record names in source order, exactly as declared in
    `stdlib/ext/compat-zig/zalgdecl.x`. -/
def sourceRecordNames : List String :=
  ["ZigAlgDecl_Random", "ZigAlgDecl_Random_ziggurat_ZigTableGen", "ZigAlgDecl_array_hash_map",
  "ZigAlgDecl_array_hash_map_Auto", "ZigAlgDecl_array_hash_map_AutoContext",
  "ZigAlgDecl_array_hash_map_Custom", "ZigAlgDecl_array_hash_map_String", "ZigAlgDecl_array_list",
  "ZigAlgDecl_array_list_Aligned", "ZigAlgDecl_array_list_AlignedManaged",
  "ZigAlgDecl_array_list_Managed", "ZigAlgDecl_bit_set", "ZigAlgDecl_bit_set_Array",
  "ZigAlgDecl_bit_set_Array_Iterator", "ZigAlgDecl_bit_set_Dynamic_Iterator",
  "ZigAlgDecl_bit_set_Integer", "ZigAlgDecl_bit_set_Integer_Iterator", "ZigAlgDecl_bit_set_Static",
  "ZigAlgDecl_compress", "ZigAlgDecl_compress_lzma_Decode_BitTree", "ZigAlgDecl_crypto",
  "ZigAlgDecl_crypto_Certificate_Algorithm_Hash", "ZigAlgDecl_crypto_Certificate_NamedCurve_Curve",
  "ZigAlgDecl_crypto_codecs_asn1_Oid_StaticMap", "ZigAlgDecl_crypto_codecs_asn1_Opaque",
  "ZigAlgDecl_crypto_ff_Modulus", "ZigAlgDecl_crypto_ff_Uint",
  "ZigAlgDecl_crypto_tls_ApplicationCipherT", "ZigAlgDecl_crypto_tls_HandshakeCipherT",
  "ZigAlgDecl_enums", "ZigAlgDecl_enums_BoundedEnumMultiset", "ZigAlgDecl_enums_EnumArray",
  "ZigAlgDecl_enums_EnumFieldStruct", "ZigAlgDecl_enums_EnumIndexer", "ZigAlgDecl_enums_EnumMap",
  "ZigAlgDecl_enums_EnumMultiset", "ZigAlgDecl_enums_EnumSet", "ZigAlgDecl_fmt", "ZigAlgDecl_hash",
  "ZigAlgDecl_hash_crc_Algorithm", "ZigAlgDecl_hash_crc_Generic", "ZigAlgDecl_hash_map",
  "ZigAlgDecl_hash_map_AutoContext", "ZigAlgDecl_hash_map_AutoHashMap",
  "ZigAlgDecl_hash_map_AutoHashMapUnmanaged", "ZigAlgDecl_hash_map_HashMap",
  "ZigAlgDecl_hash_map_StringHashMap", "ZigAlgDecl_hash_map_StringHashMapUnmanaged",
  "ZigAlgDecl_heap", "ZigAlgDecl_heap_MemoryPool", "ZigAlgDecl_heap_memory_pool_Aligned",
  "ZigAlgDecl_heap_memory_pool_Extra", "ZigAlgDecl_http", "ZigAlgDecl_json",
  "ZigAlgDecl_json_Formatter", "ZigAlgDecl_math", "ZigAlgDecl_math_ByteAlignedInt",
  "ZigAlgDecl_math_IntFittingRange", "ZigAlgDecl_math_Log2Int", "ZigAlgDecl_math_Log2IntCeil",
  "ZigAlgDecl_math_frexp_Frexp", "ZigAlgDecl_math_modf_Modf", "ZigAlgDecl_math_sqrt_Sqrt",
  "ZigAlgDecl_mem", "ZigAlgDecl_mem_ReverseIterator", "ZigAlgDecl_mem_SplitBackwardsIterator",
  "ZigAlgDecl_mem_SplitIterator", "ZigAlgDecl_mem_TokenIterator",
  "ZigAlgDecl_mem_ValidationAllocator", "ZigAlgDecl_mem_WindowIterator", "ZigAlgDecl_meta",
  "ZigAlgDecl_meta_AbsorbSentinel", "ZigAlgDecl_meta_ArgsTuple", "ZigAlgDecl_meta_BackingInt",
  "ZigAlgDecl_meta_BareUnion", "ZigAlgDecl_meta_Child", "ZigAlgDecl_meta_DeclEnum",
  "ZigAlgDecl_meta_Elem", "ZigAlgDecl_meta_FieldEnum", "ZigAlgDecl_meta_Float",
  "ZigAlgDecl_meta_Sentinel", "ZigAlgDecl_meta_Slice", "ZigAlgDecl_meta_Tag", "ZigAlgDecl_process",
  "ZigAlgDecl_process_Args_IteratorGeneral", "ZigAlgDecl_tar", "ZigAlgDecl_testing",
  "ZigAlgDecl_zip", "ZigAlgDecl_zon", "ZigAlgDecl_zon_Formatter"]

theorem sourceRecordNames_length : sourceRecordNames.length = 90 := by decide

theorem sourceRecordNames_nodup : sourceRecordNames.Nodup := by decide

theorem sourceRecordNames_first :
    sourceRecordNames.head? = some "ZigAlgDecl_Random" := by decide
theorem sourceRecordNames_last :
    sourceRecordNames.getLast? = some "ZigAlgDecl_zon_Formatter" := by decide

theorem sourceRecordNames_all_valid : sourceRecordNames.all validRecordName = true := by decide

theorem sourceRecordNames_all_prefix :
    sourceRecordNames.all hasRecordPrefix = true := by decide

theorem sourceRecordNames_all_nonempty_suffix :
    sourceRecordNames.all (fun n => recordPrefix.length < n.length) = true := by decide

theorem sourceRecordNames_mem_random : "ZigAlgDecl_Random" ∈ sourceRecordNames := by decide
theorem sourceRecordNames_mem_bit_set_Array : "ZigAlgDecl_bit_set_Array" ∈ sourceRecordNames := by decide
theorem sourceRecordNames_mem_meta_Float : "ZigAlgDecl_meta_Float" ∈ sourceRecordNames := by decide
theorem sourceRecordNames_mem_last : "ZigAlgDecl_zon_Formatter" ∈ sourceRecordNames := by decide
theorem sourceRecordNames_not_mem_bogus : "ZigAlgDecl_not_a_real_record" ∉ sourceRecordNames := by decide

/-! ## 4. Module declaration AST and source table -/

/-- Source-level declaration kinds.  `zalgdecl.x` uses only `record`. -/
inductive Decl where
  | record (name : String) (fields : List FieldSpec)
  | constant (name : String) (value : Int)
  | table (name : String)
  deriving DecidableEq, Repr

def Decl.name? : Decl → Option String
  | .record n _ => some n
  | .constant n _ => some n
  | .table n => some n

def Decl.recordName? : Decl → Option String
  | .record n _ => some n
  | _ => none

def Decl.recordFields? : Decl → Option (List FieldSpec)
  | .record _ fs => some fs
  | _ => none

def isRecord : Decl → Bool
  | .record _ _ => true
  | _ => false

def isConstant : Decl → Bool
  | .constant _ _ => true
  | _ => false

def isTable : Decl → Bool
  | .table _ => true
  | _ => false

/-- The 90 record declarations of `zalgdecl.x`, each carrying `expectedSchema`. -/
def sourceRecordDecls : List Decl :=
  sourceRecordNames.map (fun n => Decl.record n expectedSchema)

/-- The modelled module declaration list (all 90 records, no constants or tables). -/
def sourceDecls : List Decl :=
  sourceRecordDecls

theorem sourceDecls_length : sourceDecls.length = 90 := by
  simp [sourceDecls, sourceRecordDecls, sourceRecordNames_length]

theorem sourceRecordDecls_filterMap_name :
    sourceRecordDecls.filterMap Decl.recordName? = sourceRecordNames := by
  unfold sourceRecordDecls
  induction sourceRecordNames with
  | nil => rfl
  | cons n rest ih =>
      simp [Decl.recordName?, ih]

theorem sourceDecls_filterMap_name :
    sourceDecls.filterMap Decl.recordName? = sourceRecordNames :=
  sourceRecordDecls_filterMap_name

theorem sourceDecls_filterMap_fields_all :
    (sourceDecls.filterMap Decl.recordFields?).all validRecordFields = true := by
  unfold sourceDecls sourceRecordDecls
  -- all mapped field lists are `expectedSchema`
  have hmap : (sourceRecordNames.map (fun n => Decl.record n expectedSchema)).filterMap
        Decl.recordFields? =
      sourceRecordNames.map (fun _ => expectedSchema) := by
    induction sourceRecordNames with
    | nil => rfl
    | cons n rest ih =>
        simp [Decl.recordFields?, ih]
  rw [hmap]
  -- `all` on a constant-true list
  have hconst : (sourceRecordNames.map (fun _ => expectedSchema)).all validRecordFields =
      validRecordFields expectedSchema := by
    induction sourceRecordNames with
    | nil => rfl
    | cons _ rest ih => simp [ih]
  rw [hconst, validRecordFields_expected]

theorem sourceDecls_all_record : sourceDecls.all isRecord = true := by
  unfold sourceDecls sourceRecordDecls
  induction sourceRecordNames with
  | nil => rfl
  | cons _ rest ih => simp [isRecord]

theorem sourceDecls_no_constants : sourceDecls.filter isConstant = [] := by
  unfold sourceDecls sourceRecordDecls
  induction sourceRecordNames with
  | nil => rfl
  | cons _ rest ih => simp [isConstant, ih]

theorem sourceDecls_no_tables : sourceDecls.filter isTable = [] := by
  unfold sourceDecls sourceRecordDecls
  induction sourceRecordNames with
  | nil => rfl
  | cons _ rest ih => simp [isTable, ih]

theorem sourceDecls_constant_count :
    (sourceDecls.filter isConstant).length = 0 := by
  rw [sourceDecls_no_constants]; rfl

theorem sourceDecls_table_count :
    (sourceDecls.filter isTable).length = 0 := by
  rw [sourceDecls_no_tables]; rfl

theorem sourceDecls_record_count :
    (sourceDecls.filter isRecord).length = 90 := by
  have h : sourceDecls.filter isRecord = sourceDecls := by
    unfold sourceDecls sourceRecordDecls
    induction sourceRecordNames with
    | nil => rfl
    | cons n rest ih =>
        simp [isRecord]
  rw [h, sourceDecls_length]

/-- Every declaration in the source table is a record with the exact schema and
    a syntactically valid `ZigAlgDecl_*` name. -/
theorem sourceDecls_member_spec {d : Decl} (hd : d ∈ sourceDecls) :
    ∃ name, d = Decl.record name expectedSchema ∧ validRecordName name = true := by
  unfold sourceDecls sourceRecordDecls at hd
  rcases List.mem_map.mp hd with ⟨name, hname, rfl⟩
  refine ⟨name, rfl, ?_⟩
  have hall := List.all_eq_true.mp sourceRecordNames_all_valid
  exact hall name hname

theorem sourceDecls_member_isRecord {d : Decl} (hd : d ∈ sourceDecls) :
    isRecord d = true := by
  rcases sourceDecls_member_spec hd with ⟨name, rfl, _⟩
  rfl

theorem sourceDecls_member_not_constant {d : Decl} (hd : d ∈ sourceDecls) :
    isConstant d = false := by
  rcases sourceDecls_member_spec hd with ⟨name, rfl, _⟩
  rfl

theorem sourceDecls_member_not_table {d : Decl} (hd : d ∈ sourceDecls) :
    isTable d = false := by
  rcases sourceDecls_member_spec hd with ⟨name, rfl, _⟩
  rfl

/-- Look up a record declaration by its name. -/
def lookupRecord? (decls : List Decl) (name : String) : Option Decl :=
  decls.find? (fun d => match d.recordName? with
    | some n => n == name
    | none => false)

theorem lookupRecord?_source_first :
    lookupRecord? sourceDecls "ZigAlgDecl_Random" =
      some (Decl.record "ZigAlgDecl_Random" expectedSchema) := by decide

theorem lookupRecord?_source_meta_Float :
    lookupRecord? sourceDecls "ZigAlgDecl_meta_Float" =
      some (Decl.record "ZigAlgDecl_meta_Float" expectedSchema) := by decide

theorem lookupRecord?_source_absent :
    lookupRecord? sourceDecls "ZigAlgDecl_not_a_real_record" = none := by decide

/-! ## 5. Declaration/module validation predicates -/

def validDecl : Decl → Bool
  | .record n fields => validRecordName n && validRecordFields fields
  | .constant _ _ => false
  | .table _ => false

theorem validDecl_record_iff (n : String) (fields : List FieldSpec) :
    validDecl (Decl.record n fields) = true ↔
      validRecordName n = true ∧ fields = expectedSchema := by
  unfold validDecl
  simp [validRecordFields_iff]

theorem validDecl_constant : ∀ (n : String) (v : Int), validDecl (Decl.constant n v) = false := by
  intro n v; rfl

theorem validDecl_table : ∀ (n : String), validDecl (Decl.table n) = false := by
  intro n; rfl

def allValidDecls (decls : List Decl) : Bool :=
  decls.all validDecl

theorem allValidDecls_eq_true_iff (decls : List Decl) :
    allValidDecls decls = true ↔ ∀ d ∈ decls, validDecl d = true := by
  unfold allValidDecls
  exact List.all_eq_true

theorem allValidDecls_cons (d : Decl) (rest : List Decl) :
    allValidDecls (d :: rest) = (validDecl d && allValidDecls rest) := by
  simp [allValidDecls]

theorem allValidDecls_reject_constant (n : String) (v : Int) (rest : List Decl) :
    allValidDecls (Decl.constant n v :: rest) = false := by
  simp [allValidDecls, validDecl]

theorem allValidDecls_reject_table (n : String) (rest : List Decl) :
    allValidDecls (Decl.table n :: rest) = false := by
  simp [allValidDecls, validDecl]

theorem allValidDecls_map_record_eq (names : List String) :
    allValidDecls (names.map (fun n => Decl.record n expectedSchema)) =
      names.all validRecordName := by
  unfold allValidDecls
  induction names with
  | nil => rfl
  | cons n rest ih =>
      simp [validDecl, validRecordFields_expected, ih]

theorem allValidDecls_source : allValidDecls sourceDecls = true := by
  unfold sourceDecls sourceRecordDecls
  rw [allValidDecls_map_record_eq]
  exact sourceRecordNames_all_valid

/-- Duplicate-name check for record names. -/
def namesDistinct (names : List String) : Bool :=
  decide names.Nodup

theorem namesDistinct_iff (names : List String) :
    namesDistinct names = true ↔ names.Nodup := by
  unfold namesDistinct
  constructor
  · intro h; exact of_decide_eq_true h
  · intro h; exact decide_eq_true h

theorem namesDistinct_sourceRecordNames : namesDistinct sourceRecordNames = true := by
  unfold namesDistinct
  exact decide_eq_true sourceRecordNames_nodup

/-- Whole-module validation: exactly 90 declarations, all valid records with the
    exact schema and `ZigAlgDecl_*` names, and no duplicate names. -/
def validateModule (decls : List Decl) : Bool :=
  (decls.length == 90) &&
  allValidDecls decls &&
  namesDistinct (decls.filterMap Decl.recordName?)

theorem validateModule_source : validateModule sourceDecls = true := by
  unfold validateModule
  have hlen : (sourceDecls.length == 90) = true := by
    rw [sourceDecls_length]
    rfl
  have hnames : namesDistinct (sourceDecls.filterMap Decl.recordName?) = true := by
    rw [sourceDecls_filterMap_name]
    exact namesDistinct_sourceRecordNames
  rw [hlen, allValidDecls_source, hnames]
  rfl

theorem validateModule_eq_true_iff (decls : List Decl) :
    validateModule decls = true ↔
      decls.length = 90 ∧
      allValidDecls decls = true ∧
      namesDistinct (decls.filterMap Decl.recordName?) = true := by
  unfold validateModule
  simp [Bool.and_eq_true, beq_iff_eq]
  constructor
  · intro h
    exact ⟨h.1.1, h.1.2, h.2⟩
  · intro h
    exact ⟨⟨h.1, h.2.1⟩, h.2.2⟩

/-- A module containing any constant fails whole-module validation, regardless
    of the remaining declarations (the constant is also not a valid record). -/
theorem validateModule_reject_constant (decls : List Decl) (n : String) (v : Int)
    (h : Decl.constant n v ∈ decls) : validateModule decls = false := by
  unfold validateModule
  have hnotall : allValidDecls decls = false := by
    unfold allValidDecls
    cases hmem : decls.all validDecl with
    | false => rfl
    | true =>
        have := (List.all_eq_true.mp hmem) (Decl.constant n v) h
        simp [validDecl] at this
  rw [hnotall]
  simp

/-- A module containing any table declaration fails whole-module validation. -/
theorem validateModule_reject_table (decls : List Decl) (n : String)
    (h : Decl.table n ∈ decls) : validateModule decls = false := by
  unfold validateModule
  have hnotall : allValidDecls decls = false := by
    unfold allValidDecls
    cases hmem : decls.all validDecl with
    | false => rfl
    | true =>
        have := (List.all_eq_true.mp hmem) (Decl.table n) h
        simp [validDecl] at this
  rw [hnotall]
  simp

/-- A module with duplicate record names fails whole-module validation (even if
    its length and record schemas are otherwise acceptable). -/
theorem validateModule_reject_duplicate_names (decls : List Decl)
    (hdup : ¬ (decls.filterMap Decl.recordName?).Nodup) :
    validateModule decls = false := by
  unfold validateModule
  have hnd : namesDistinct (decls.filterMap Decl.recordName?) = false := by
    unfold namesDistinct
    exact decide_eq_false hdup
  rw [hnd]
  simp

/-! ## 6. Schema and table rejection examples -/

def schemaMissingMessage : List FieldSpec :=
  [ { name := "value", ty := .integer }
  , { name := "code", ty := .integer }
  , { name := "handle", ty := .integer }
  , { name := "ptr", ty := .integer }
  , { name := "size", ty := .integer }
  ]

def schemaExtraField : List FieldSpec :=
  expectedSchema ++ [{ name := "extra", ty := .integer }]

def schemaWrongTypeMessage : List FieldSpec :=
  [ { name := "value", ty := .integer }
  , { name := "code", ty := .integer }
  , { name := "handle", ty := .integer }
  , { name := "ptr", ty := .integer }
  , { name := "size", ty := .integer }
  , { name := "message", ty := .integer }
  ]

def schemaSwappedOrder : List FieldSpec :=
  [ { name := "code", ty := .integer }
  , { name := "value", ty := .integer }
  , { name := "handle", ty := .integer }
  , { name := "ptr", ty := .integer }
  , { name := "size", ty := .integer }
  , { name := "message", ty := .string }
  ]

theorem schemaMissingMessage_invalid : validRecordFields schemaMissingMessage = false := by decide
theorem schemaExtraField_invalid : validRecordFields schemaExtraField = false := by decide
theorem schemaWrongTypeMessage_invalid : validRecordFields schemaWrongTypeMessage = false := by decide
theorem schemaSwappedOrder_invalid : validRecordFields schemaSwappedOrder = false := by decide

theorem validDecl_wrong_schema_invalid (n : String) :
    validDecl (Decl.record n schemaWrongTypeMessage) = false := by
  cases h : validRecordName n <;> simp [validDecl, schemaWrongTypeMessage_invalid, h]

theorem validRecordName_duplicate_check :
    namesDistinct ["ZigAlgDecl_Random", "ZigAlgDecl_Random"] = false := by decide

theorem validRecordName_distinct_pair_check :
    namesDistinct ["ZigAlgDecl_Random", "ZigAlgDecl_zip"] = true := by decide

/-- A record table of a single valid record fails the 90-record module count. -/
theorem validateModule_reject_wrong_count :
    validateModule [Decl.record "ZigAlgDecl_Random" expectedSchema] = false := by
  decide

/-- A 90-entry list containing a duplicate is rejected by `namesDistinct`. -/
theorem namesDistinct_reject_duplicate_general (names : List String) (x : String)
    (hdup : x ∈ names.erase x) :
    namesDistinct names = false := by
  unfold namesDistinct
  apply decide_eq_false
  intro hnodup
  exact (List.Nodup.not_mem_erase hnodup) hdup

/-- Every valid declaration in a module satisfies the name predicate and the
    exact six-field schema. -/
theorem validateModule_implies_member_spec (decls : List Decl)
    (h : validateModule decls = true) {d : Decl} (hd : d ∈ decls) :
    ∃ name, d = Decl.record name expectedSchema ∧ validRecordName name = true := by
  have hspec := (validateModule_eq_true_iff decls).mp h
  have hall := (allValidDecls_eq_true_iff decls).mp hspec.2.1 d hd
  cases d with
  | record n fields =>
      have hv := (validDecl_record_iff n fields).mp hall
      exact ⟨n, by rw [hv.2], hv.1⟩
  | constant n v => simp [validDecl] at hall
  | table n => simp [validDecl] at hall

/-! ## 7. Expanded declaration-surface completeness proofs -/

theorem recordPrefix_chars :
    recordPrefix.toList =
      ['Z', 'i', 'g', 'A', 'l', 'g', 'D', 'e', 'c', 'l', '_'] ∧
    recordPrefix.toList.length = 11 := by
  decide

theorem sourceRecordNames_min_length (n : String) (h : n ∈ sourceRecordNames) :
    12 ≤ n.length := by
  have hv := List.all_eq_true.mp sourceRecordNames_all_valid n h
  have hlen := validRecordName_imp_length n hv
  rw [recordPrefix_length] at hlen
  omega

def lookupPred (name : String) (d : Decl) : Bool :=
  match d.recordName? with
  | some n => n == name
  | none => false

theorem lookupRecord?_eq_find (decls : List Decl) (name : String) :
    lookupRecord? decls name = decls.find? (lookupPred name) := rfl

theorem lookupPred_record_eq (n name : String) :
    lookupPred name (Decl.record n expectedSchema) = (n == name) := by
  simp [lookupPred, Decl.recordName?]

theorem lookupRecord?_map_records_mem (names : List String) (name : String)
    (h : name ∈ names) :
    lookupRecord? (names.map (fun n => Decl.record n expectedSchema)) name =
      some (Decl.record name expectedSchema) := by
  induction names with
  | nil => simp at h
  | cons n rest ih =>
      rw [lookupRecord?_eq_find, List.map_cons, List.find?_cons,
        lookupPred_record_eq]
      by_cases heq : n = name
      · subst n
        simp
      · have hbeq : (n == name) = false := by simp [heq]
        have hmem : name ∈ rest := by
          rcases List.mem_cons.mp h with h1 | h2
          · exact absurd h1.symm heq
          · exact h2
        simp only [hbeq, Bool.false_eq_true, ite_false]
        have hrec := ih hmem
        rw [lookupRecord?_eq_find] at hrec
        exact hrec

theorem lookupRecord?_source_mem (name : String)
    (h : name ∈ sourceRecordNames) :
    lookupRecord? sourceDecls name =
      some (Decl.record name expectedSchema) := by
  unfold sourceDecls sourceRecordDecls
  exact lookupRecord?_map_records_mem sourceRecordNames name h

theorem lookupRecord?_map_records_some (names : List String) (name : String)
    {d : Decl}
    (h : lookupRecord?
      (names.map (fun n => Decl.record n expectedSchema)) name = some d) :
    d = Decl.record name expectedSchema ∧ name ∈ names := by
  induction names with
  | nil => simp [lookupRecord?_eq_find] at h
  | cons n rest ih =>
      rw [lookupRecord?_eq_find, List.map_cons, List.find?_cons,
        lookupPred_record_eq] at h
      by_cases heq : n = name
      · subst n
        have hbeq : (name == name) = true := by simp
        rw [hbeq] at h
        simp only [Option.some.injEq] at h
        exact ⟨h.symm, by simp⟩
      · have hbeq : (n == name) = false := by simp [heq]
        rw [hbeq] at h
        simp only [Bool.false_eq_true, ite_false] at h
        have h' : lookupRecord?
            (rest.map (fun n => Decl.record n expectedSchema)) name = some d := by
          rw [lookupRecord?_eq_find]
          exact h
        obtain ⟨hd, hmem⟩ := ih h'
        exact ⟨hd, by simp [hmem]⟩

theorem lookupRecord?_source_some (name : String) {d : Decl}
    (h : lookupRecord? sourceDecls name = some d) :
    d = Decl.record name expectedSchema ∧ name ∈ sourceRecordNames := by
  unfold sourceDecls sourceRecordDecls at h
  exact lookupRecord?_map_records_some sourceRecordNames name h

theorem lookupRecord?_source_isSome_iff (name : String) :
    (lookupRecord? sourceDecls name).isSome = true ↔
      name ∈ sourceRecordNames := by
  constructor
  · intro hs
    cases h : lookupRecord? sourceDecls name with
    | none => simp [h] at hs
    | some d => exact (lookupRecord?_source_some name h).2
  · intro hm
    rw [lookupRecord?_source_mem name hm]
    rfl

theorem sourceDecls_member_fields_eq {d : Decl} (hd : d ∈ sourceDecls) :
    d.recordFields? = some expectedSchema ∧ d.recordName? ≠ none := by
  rcases sourceDecls_member_spec hd with ⟨name, rfl, _⟩
  exact ⟨rfl, by simp [Decl.recordName?]⟩

theorem sourceDecls_member_name_mem {d : Decl} (hd : d ∈ sourceDecls) :
    ∃ name, d = Decl.record name expectedSchema ∧
      name ∈ sourceRecordNames ∧
      d.recordName? = some name := by
  unfold sourceDecls sourceRecordDecls at hd
  rcases List.mem_map.mp hd with ⟨name, hmem, rfl⟩
  exact ⟨name, rfl, hmem, rfl⟩

theorem validateModule_implies_all_record (decls : List Decl)
    (h : validateModule decls = true) :
    decls.all isRecord = true := by
  rw [List.all_eq_true]
  intro d hd
  rcases validateModule_implies_member_spec decls h hd with ⟨name, rfl, _⟩
  rfl


/-! ## Wave-6 deepening — field layout, lookup laws, and validation composition -/

/-! ### Field layout model -/

/-- Byte size assigned to each scalar field type (integer = 8, string = 16). -/
def FieldType.byteSize : FieldType → Nat
  | .integer => 8
  | .string => 16

/-- Round up to the next multiple of 8. -/
def alignUp8 (x : Nat) : Nat := ((x + 7) / 8) * 8

/-- Compute field offsets in order and return `(offsets, totalSize)`. -/
def layoutOffsets : List FieldSpec → Nat → List Nat × Nat
  | [], acc => ([], acc)
  | f :: rest, acc =>
      let addr := alignUp8 acc
      let (offsets, total) := layoutOffsets rest (addr + f.ty.byteSize)
      (addr :: offsets, total)

theorem alignUp8_ge (x : Nat) : x ≤ alignUp8 x := by
  unfold alignUp8
  have h := Nat.div_add_mod (x + 7) 8
  have hmod : (x + 7) % 8 < 8 := Nat.mod_lt _ (by decide)
  omega

theorem alignUp8_mod (x : Nat) : alignUp8 x % 8 = 0 := by
  unfold alignUp8
  have h : (x + 7) / 8 * 8 = 8 * ((x + 7) / 8) := Nat.mul_comm _ _
  rw [h]
  exact Nat.mul_mod_right 8 ((x + 7) / 8)

theorem alignUp8_lt (x : Nat) : alignUp8 x < x + 8 := by
  unfold alignUp8
  have h := Nat.div_add_mod (x + 7) 8
  have hmod : (x + 7) % 8 < 8 := Nat.mod_lt _ (by decide)
  omega

theorem alignUp8_of_mod_zero (x : Nat) (h : x % 8 = 0) : alignUp8 x = x := by
  unfold alignUp8
  have hdiv : x / 8 * 8 = x := by
    have hdm := Nat.div_add_mod x 8
    omega
  have hdiv2 : (x + 7) / 8 = x / 8 := by
    apply Nat.div_eq_of_lt_le
    · rw [← hdiv]; omega
    · have hdm := Nat.div_add_mod x 8; omega
  rw [hdiv2, hdiv]

theorem alignUp8_idem (x : Nat) : alignUp8 (alignUp8 x) = alignUp8 x :=
  alignUp8_of_mod_zero (alignUp8 x) (alignUp8_mod x)

theorem alignUp8_zero : alignUp8 0 = 0 := by decide

theorem alignUp8_small_pos (x : Nat) (h0 : 0 < x) (h : x < 8) : alignUp8 x = 8 := by
  unfold alignUp8
  have hdiv : (x + 7) / 8 = 1 := by
    apply Nat.div_eq_of_lt_le (k := 1) (n := 8)
    · show 1 * 8 ≤ x + 7
      omega
    · show x + 7 < (1 + 1) * 8
      omega
  rw [hdiv]

theorem FieldType.byteSize_pos (t : FieldType) : 0 < t.byteSize := by
  cases t <;> decide

theorem FieldType.byteSize_mod8 (t : FieldType) : t.byteSize % 8 = 0 := by
  cases t <;> decide

theorem layoutOffsets_fst_length (fields : List FieldSpec) (acc : Nat) :
    (layoutOffsets fields acc).1.length = fields.length := by
  induction fields generalizing acc with
  | nil => rfl
  | cons f rest ih =>
      unfold layoutOffsets
      dsimp only
      have := ih (alignUp8 acc + f.ty.byteSize)
      simp [this]

theorem layoutOffsets_aligned (fields : List FieldSpec) (acc : Nat)
    (hacc : acc % 8 = 0) :
    (layoutOffsets fields acc).2 % 8 = 0 ∧
    ∀ o ∈ (layoutOffsets fields acc).1, o % 8 = 0 := by
  induction fields generalizing acc with
  | nil => simp [layoutOffsets, hacc]
  | cons f rest ih =>
      unfold layoutOffsets
      dsimp only
      have haddr : alignUp8 acc % 8 = 0 := alignUp8_mod acc
      have hstep : (alignUp8 acc + f.ty.byteSize) % 8 = 0 := by
        rw [Nat.add_mod, haddr, FieldType.byteSize_mod8]
      obtain ⟨htot, hmem⟩ := ih (alignUp8 acc + f.ty.byteSize) hstep
      refine ⟨htot, ?_⟩
      intro o ho
      simp only [List.mem_cons] at ho
      rcases ho with rfl | ho
      · exact haddr
      · exact hmem o ho

theorem layoutOffsets_total_ge_start (fields : List FieldSpec) (acc : Nat) :
    acc ≤ (layoutOffsets fields acc).2 := by
  induction fields generalizing acc with
  | nil => simp [layoutOffsets]
  | cons f rest ih =>
      unfold layoutOffsets
      dsimp only
      have hge := alignUp8_ge acc
      have h2 := ih (alignUp8 acc + f.ty.byteSize)
      have hpos := FieldType.byteSize_pos f.ty
      omega

theorem expectedSchema_layout :
    layoutOffsets expectedSchema 0 =
      ([0, 8, 16, 24, 32, 40], 56) := by
  decide

theorem expectedSchema_layout_total_mod8 :
    (layoutOffsets expectedSchema 0).2 % 8 = 0 := by decide

theorem expectedSchema_layout_offsets_aligned :
    ∀ o ∈ (layoutOffsets expectedSchema 0).1, o % 8 = 0 := by decide

/-- Record layout projection for declarations. -/
def recordLayout : Decl → Option (List Nat × Nat)
  | .record _ fs => some (layoutOffsets fs 0)
  | _ => none

theorem recordLayout_source {d : Decl} (hd : d ∈ sourceDecls) :
    recordLayout d = some ([0, 8, 16, 24, 32, 40], 56) := by
  rcases sourceDecls_member_spec hd with ⟨name, rfl, _⟩
  simp [recordLayout, expectedSchema_layout]

theorem recordLayout_constant (n : String) (v : Int) :
    recordLayout (Decl.constant n v) = none := rfl

theorem recordLayout_table (n : String) :
    recordLayout (Decl.table n) = none := rfl

/-! ### Field-name lookup laws -/

theorem lookupField_nil (n : String) : lookupField [] n = none := rfl

theorem lookupField_append (xs ys : List FieldSpec) (n : String) :
    lookupField (xs ++ ys) n = (lookupField xs n).or (lookupField ys n) := by
  induction xs with
  | nil => simp [lookupField]
  | cons f rest ih =>
      have hL : lookupField (f :: (rest ++ ys)) n =
          if f.name = n then some f.ty else lookupField (rest ++ ys) n := rfl
      have hR : lookupField (f :: rest) n =
          if f.name = n then some f.ty else lookupField rest n := rfl
      rw [show (f :: rest) ++ ys = f :: (rest ++ ys) from rfl, hL, hR]
      by_cases h : f.name = n
      · rw [if_pos h]
        show some f.ty = (if f.name = n then some f.ty else lookupField rest n).or (lookupField ys n)
        rw [if_pos h]
        cases lookupField ys n <;> rfl
      · rw [if_neg h, if_neg h]
        exact ih

theorem lookupField_prefix_agree (xs ys : List FieldSpec) (n : String)
    {ty : FieldType} (h : lookupField xs n = some ty) :
    lookupField (xs ++ ys) n = some ty := by
  rw [lookupField_append, h]
  have hor : (some ty).or (lookupField ys n) = some ty := by
    cases lookupField ys n <;> rfl
  exact hor

theorem lookupField_some_spec (fields : List FieldSpec) (n : String) (ty : FieldType)
    (h : lookupField fields n = some ty) :
    ∃ f ∈ fields, f.name = n ∧ f.ty = ty := by
  induction fields with
  | nil => simp [lookupField] at h
  | cons f rest ih =>
      unfold lookupField at h
      by_cases hname : f.name = n
      · rw [if_pos hname] at h
        simp only [Option.some.injEq] at h
        exact ⟨f, by simp, hname, h⟩
      · rw [if_neg hname] at h
        obtain ⟨g, hg, hgn, hgt⟩ := ih h
        exact ⟨g, by simp [hg], hgn, hgt⟩

theorem lookupField_none_iff (fields : List FieldSpec) (n : String) :
    lookupField fields n = none ↔ ∀ f ∈ fields, f.name ≠ n := by
  induction fields with
  | nil => simp [lookupField]
  | cons f rest ih =>
      unfold lookupField
      by_cases hname : f.name = n
      · rw [if_pos hname]
        simp [hname]
      · rw [if_neg hname, ih]
        constructor
        · intro hall g hg
          rcases List.mem_cons.mp hg with rfl | hg
          · exact hname
          · exact hall g hg
        · intro hall g hg
          exact hall g (by simp [hg])

theorem lookupField_expected_all (n : String) :
    lookupField expectedSchema n = none ↔
      n ≠ "value" ∧ n ≠ "code" ∧ n ≠ "handle" ∧ n ≠ "ptr" ∧
      n ≠ "size" ∧ n ≠ "message" := by
  rw [lookupField_none_iff]
  constructor
  · intro h
    refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
    · intro heq
      have hm : ({ name := "value", ty := .integer } : FieldSpec) ∈ expectedSchema := by decide
      exact h _ hm (by simp [heq])
    · intro heq
      have hm : ({ name := "code", ty := .integer } : FieldSpec) ∈ expectedSchema := by decide
      exact h _ hm (by simp [heq])
    · intro heq
      have hm : ({ name := "handle", ty := .integer } : FieldSpec) ∈ expectedSchema := by decide
      exact h _ hm (by simp [heq])
    · intro heq
      have hm : ({ name := "ptr", ty := .integer } : FieldSpec) ∈ expectedSchema := by decide
      exact h _ hm (by simp [heq])
    · intro heq
      have hm : ({ name := "size", ty := .integer } : FieldSpec) ∈ expectedSchema := by decide
      exact h _ hm (by simp [heq])
    · intro heq
      have hm : ({ name := "message", ty := .string } : FieldSpec) ∈ expectedSchema := by decide
      exact h _ hm (by simp [heq])
  · intro h f hf hn
    simp only [expectedSchema, List.mem_cons, List.not_mem_nil, or_false] at hf
    rcases hf with rfl | rfl | rfl | rfl | rfl | rfl <;> simp_all

/-! ### Positional lookup laws -/

theorem fieldAt?_nil (i : Nat) : fieldAt? [] i = none := by
  cases i <;> rfl

theorem fieldAt?_cons_zero (f : FieldSpec) (rest : List FieldSpec) :
    fieldAt? (f :: rest) 0 = some f := rfl

theorem fieldAt?_cons_succ (f : FieldSpec) (rest : List FieldSpec) (i : Nat) :
    fieldAt? (f :: rest) (i + 1) = fieldAt? rest i := rfl

theorem fieldAt?_length_eq_none (fields : List FieldSpec) (i : Nat)
    (h : fields.length ≤ i) : fieldAt? fields i = none := by
  induction fields generalizing i with
  | nil => cases i <;> rfl
  | cons f rest ih =>
      cases i with
      | zero => simp at h
      | succ j => exact ih j (by simp at h; omega)

theorem fieldAt?_some_mem (fields : List FieldSpec) (i : Nat) (f : FieldSpec)
    (h : fieldAt? fields i = some f) : f ∈ fields := by
  induction fields generalizing i with
  | nil => cases i <;> simp [fieldAt?] at h
  | cons g rest ih =>
      cases i with
      | zero =>
          simp [fieldAt?] at h
          subst h
          simp
      | succ j =>
          simp only [fieldAt?_cons_succ] at h
          exact List.mem_cons.mpr (Or.inr (ih j h))

theorem fieldAt?_some_index_lt (fields : List FieldSpec) (i : Nat) (f : FieldSpec)
    (h : fieldAt? fields i = some f) : i < fields.length := by
  induction fields generalizing i with
  | nil => cases i <;> simp [fieldAt?] at h
  | cons g rest ih =>
      cases i with
      | zero => simp
      | succ j =>
          simp only [fieldAt?_cons_succ] at h
          have := ih j h
          simp at this ⊢
          omega

theorem fieldAt?_expected_lookup (i : Nat) (f : FieldSpec)
    (h : fieldAt? expectedSchema i = some f) :
    lookupField expectedSchema f.name = some f.ty := by
  have hi : i < 6 := by
    have := fieldAt?_some_index_lt expectedSchema i f h
    simpa [expectedSchema] using this
  have hmem := fieldAt?_some_mem expectedSchema i f h
  simp only [expectedSchema, List.mem_cons, List.not_mem_nil, or_false] at hmem
  rcases hmem with rfl | rfl | rfl | rfl | rfl | rfl <;> decide

/-! ### hasRecordPrefix laws -/

theorem isPrefixChar_nil_left (ds : List Char) : isPrefixChar [] ds = true := rfl

theorem isPrefixChar_cons_same (c : Char) (cs : List Char) (ds : List Char)
    (h : isPrefixChar cs ds = true) : isPrefixChar (c :: cs) (c :: ds) = true := by
  simp [isPrefixChar, h]

theorem isPrefixChar_length_le (ps ds : List Char) (h : isPrefixChar ps ds = true) :
    ps.length ≤ ds.length := by
  induction ps generalizing ds with
  | nil => simp
  | cons c cs ih =>
      cases ds with
      | nil => simp [isPrefixChar] at h
      | cons d ds =>
          simp only [isPrefixChar] at h
          by_cases hc : (c == d) = true
          · simp only [hc, Bool.true_and] at h
            have := ih ds h
            simp; omega
          · simp [hc] at h

theorem hasRecordPrefix_imp_length_le (n : String) (h : hasRecordPrefix n = true) :
    recordPrefix.length ≤ n.length :=
  isPrefixChar_length_le _ _ h

theorem hasRecordPrefix_self : hasRecordPrefix "ZigAlgDecl_" = true := by decide

/-! ### Validation conjunction and composition laws -/

theorem validDecl_record_fields_imp (n : String) (fields : List FieldSpec)
    (h : validDecl (Decl.record n fields) = true) :
    validRecordName n = true ∧ fields = expectedSchema :=
  (validDecl_record_iff n fields).mp h

theorem validRecordFields_names (fields : List FieldSpec)
    (h : validRecordFields fields = true) :
    fields.map (fun f => f.name) = ["value", "code", "handle", "ptr", "size", "message"] := by
  rw [validRecordFields_iff] at h
  subst h
  exact expectedSchema_names

theorem validRecordFields_length (fields : List FieldSpec)
    (h : validRecordFields fields = true) : fields.length = 6 := by
  rw [validRecordFields_iff] at h
  subst h
  exact expectedSchema_length

theorem validRecordFields_lookup_value_message (fields : List FieldSpec)
    (h : validRecordFields fields = true) :
    lookupField fields "value" = some .integer ∧
    lookupField fields "message" = some .string := by
  rw [validRecordFields_iff] at h
  subst h
  exact ⟨lookupField_expected_value, lookupField_expected_message⟩

theorem validateModule_length_eq (decls : List Decl)
    (h : validateModule decls = true) : decls.length = 90 :=
  ((validateModule_eq_true_iff decls).mp h).1

theorem validateModule_all_valid (decls : List Decl)
    (h : validateModule decls = true) : allValidDecls decls = true :=
  ((validateModule_eq_true_iff decls).mp h).2.1

theorem validateModule_names_distinct (decls : List Decl)
    (h : validateModule decls = true) :
    namesDistinct (decls.filterMap Decl.recordName?) = true :=
  ((validateModule_eq_true_iff decls).mp h).2.2

theorem validateModule_implies_nodup_names (decls : List Decl)
    (h : validateModule decls = true) :
    (decls.filterMap Decl.recordName?).Nodup :=
  (namesDistinct_iff _).mp (validateModule_names_distinct decls h)

theorem namesDistinct_cons_iff (x : String) (xs : List String) :
    namesDistinct (x :: xs) = true ↔ ¬ x ∈ xs ∧ xs.Nodup := by
  unfold namesDistinct
  constructor
  · intro h
    exact List.nodup_cons.mp (of_decide_eq_true h)
  · intro ⟨hx, hxs⟩
    exact decide_eq_true (List.nodup_cons.mpr ⟨hx, hxs⟩)

theorem namesDistinct_append (xs ys : List String)
    (hx : xs.Nodup) (hy : ys.Nodup)
    (hinter : ∀ a, a ∈ xs → ¬ a ∈ ys) :
    namesDistinct (xs ++ ys) = true := by
  unfold namesDistinct
  apply decide_eq_true
  rw [List.nodup_append]
  refine ⟨hx, hy, ?_⟩
  intro a ha b hb hab
  subst hab
  exact hinter a ha hb

theorem validateModule_implies_lookup_consistent (decls : List Decl)
    (h : validateModule decls = true) :
    ∀ d ∈ decls, ∃ name, d = Decl.record name expectedSchema ∧
      recordLayout d = some ([0, 8, 16, 24, 32, 40], 56) ∧
      validRecordName name = true := by
  intro d hd
  rcases validateModule_implies_member_spec decls h hd with ⟨name, rfl, hv⟩
  exact ⟨name, rfl, by simp [recordLayout, expectedSchema_layout], hv⟩

end XDesign.Stdlib.ZigDecl3
