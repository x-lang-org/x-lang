/-
  XDesign.Stdlib.CoreDataMore
  ---------------------------
  Lean 4 core-only (`Init`) contract models for complementary uncovered pure
  slices of X standard library core modules that have low coverage in the
  existing `StdlibData2`, `StdlibText2`, `StdlibSerialization`,
  `StdlibFormats`, `StdlibCryptoMoreB`, `StdlibCompatLang` and
  `StdlibBase64` developments:

  * `stdlib/core/data/jsoncore.x`    — error-message formatting, primitive
                                      marshal dispatch, byte-append helpers and
                                      error unwrap helpers (error strings,
                                      quote/unquote, escaping are already
                                      covered by Data2 / Serialization).
  * `stdlib/core/data/jsonv2.x`      — `WithMarshalers`/`WithUnmarshalers`
                                      flag dispatch, marshaler/unmarshaler join
                                      associativity, marshal/unmarshal wrapper
                                      delegation and read path error routing.
  * `stdlib/core/data/jsoncompat.x`  — decoder/encoder record constructors and
                                      setters, encode HTML/indent dispatch,
                                      RawMessage validity gates, number helpers
                                      and field-error formatting.
  * `stdlib/core/encoding/base64x.x` — alphabet/padding validation, strict
                                      mode, alphabet classification, codec
                                      record plumbing, corrupt-error fields and
                                      decode wrapper result splitting.
  * `stdlib/core/text/regexcap.x`    — compiler instruction emission/patching,
                                      AST compile shape, execution step contracts
                                      and match/find positional soundness (the
                                      parser/engine and Find* APIs were listed as
                                      gaps in ProofLedgerText2).
  * `stdlib/core/lang/doccomment.x`  — Markdown/HTML printer layout, Html list
                                      item rendering and printer link/heading
                                      callback dispatch (helper parsers and
                                      escaping are covered by CompatLang).

  See `formal/ProofLedgerCoreDataMore.md` for source line references,
  complementarity analysis, exact law list and honest gaps.  Only Lean 4
  `Init` is imported; branching proofs use `by_cases` with `ite_eq_left` /
  `ite_eq_right`, `omega`, `decide` and structural induction.
-/
import Init

namespace XDesign.Stdlib.CoreDataMore

abbrev Str := List Nat

/-- ASCII/character-code string from a Lean string literal. -/
def cs (s : String) : Str := s.toList.map (fun c => c.toNat)

/-- Model of X's `string(n)` integer formatting; only the concatenation
    structure is reasoned about, not the decimal rendering itself. -/
def intText (n : Int) : Str := cs (toString n)

/-- Source `Result<T, Error>` over modelled message strings. -/
inductive Res (α : Type) : Type where
  | ok : α → Res α
  | error : Str → Res α
  deriving DecidableEq

/-! =========================================================================
    1. `stdlib/core/data/jsoncore.x` — error strings, marshal dispatch,
        append helpers, unwrap helpers (`jsoncore.x:62-292`)
    ========================================================================= -/

structure JcSyntaxErrorInfo where
  offset : Int
  message : Str
  deriving DecidableEq

structure JcUnmarshalTypeErrorInfo where
  value : Str
  typeName : Str
  offset : Int
  structName : Str
  field : Str
  err : Str
  deriving DecidableEq

structure JcInvalidUTF8ErrorInfo where
  s : Str
  deriving DecidableEq

structure JcInvalidUnmarshalErrorInfo where
  typeName : Str
  deriving DecidableEq

structure JcMarshalerErrorInfo where
  typeName : Str
  errorText : Str
  deriving DecidableEq

structure JcUnsupportedTypeErrorInfo where
  typeName : Str
  deriving DecidableEq

structure JcUnsupportedValueErrorInfo where
  str : Str
  value : Str
  deriving DecidableEq

structure JcSemanticErrorInfo where
  byteOffset : Int
  jsonPointer : Str
  jsonKind : Str
  jsonValue : Str
  goType : Str
  errorText : Str
  deriving DecidableEq

/-- `jsoncore_syntax_error_string` (`jsoncore.x:62-64`). -/
def jcSyntaxErrorString (e : JcSyntaxErrorInfo) : Str :=
  cs "invalid character " ++ e.message ++ cs " at offset " ++ intText e.offset

/-- `jsoncore_unmarshal_type_error_string` (`jsoncore.x:66-74`). -/
def jcUnmarshalTypeErrorString (e : JcUnmarshalTypeErrorInfo) : Str :=
  let out := cs "json: cannot unmarshal " ++ e.value ++
    cs " into Go value of type " ++ e.typeName
  if e.structName.length > 0 then
    out ++ cs " (struct " ++ e.structName ++
      (if e.field.length > 0 then cs "." ++ e.field else []) ++ cs ")"
  else out

/-- `jsoncore_invalid_utf8_error_string` (`jsoncore.x:76-78`). -/
def jcInvalidUtf8ErrorString (e : JcInvalidUTF8ErrorInfo) : Str :=
  cs "json: invalid UTF-8 in string: " ++ e.s

/-- `jsoncore_invalid_unmarshal_error_string` (`jsoncore.x:80-82`). -/
def jcInvalidUnmarshalErrorString (e : JcInvalidUnmarshalErrorInfo) : Str :=
  cs "json: Unmarshal(non-pointer " ++ e.typeName ++ cs ")"

/-- `jsoncore_marshaler_error_string` (`jsoncore.x:84-86`). -/
def jcMarshalerErrorString (e : JcMarshalerErrorInfo) : Str :=
  cs "json: error calling MarshalJSON for type " ++ e.typeName ++
    cs ": " ++ e.errorText

/-- `jsoncore_unsupported_type_error_string` (`jsoncore.x:88-90`). -/
def jcUnsupportedTypeErrorString (e : JcUnsupportedTypeErrorInfo) : Str :=
  cs "json: unsupported type: " ++ e.typeName

/-- `jsoncore_unsupported_value_error_string` (`jsoncore.x:92-94`). -/
def jcUnsupportedValueErrorString (e : JcUnsupportedValueErrorInfo) : Str :=
  cs "json: unsupported value: " ++ e.str ++ cs " (" ++ e.value ++ cs ")"

/-- `jsoncore_semantic_error_string` (`jsoncore.x:96-98`). -/
def jcSemanticErrorString (e : JcSemanticErrorInfo) : Str :=
  cs "json: semantic error at " ++ intText e.byteOffset ++
    cs " (" ++ e.jsonPointer ++ cs "): " ++ e.errorText

theorem jsoncore_syntax_error_string_spec (e : JcSyntaxErrorInfo) :
    jcSyntaxErrorString e =
      cs "invalid character " ++ e.message ++ cs " at offset " ++ intText e.offset := rfl

theorem jsoncore_unmarshal_type_error_string_cases
    (e : JcUnmarshalTypeErrorInfo) :
    (e.structName.length = 0 →
      jcUnmarshalTypeErrorString e =
        cs "json: cannot unmarshal " ++ e.value ++
          cs " into Go value of type " ++ e.typeName) ∧
    (e.structName.length > 0 → e.field.length = 0 →
      jcUnmarshalTypeErrorString e =
        cs "json: cannot unmarshal " ++ e.value ++
          cs " into Go value of type " ++ e.typeName ++
          cs " (struct " ++ e.structName ++ cs ")") ∧
    (e.structName.length > 0 → e.field.length > 0 →
      jcUnmarshalTypeErrorString e =
        cs "json: cannot unmarshal " ++ e.value ++
          cs " into Go value of type " ++ e.typeName ++
          cs " (struct " ++ e.structName ++ cs "." ++ e.field ++ cs ")") := by
  refine ⟨?_, ?_, ?_⟩
  · intro h
    simp [jcUnmarshalTypeErrorString, h]
  · intro hs hf
    unfold jcUnmarshalTypeErrorString
    rw [ite_eq_left hs]
    rw [ite_eq_right (show ¬ (e.field.length > 0) by omega)]
    simp [List.append_assoc]
  · intro hs hf
    unfold jcUnmarshalTypeErrorString
    rw [ite_eq_left hs]
    rw [ite_eq_left hf]
    simp [List.append_assoc]

theorem jsoncore_error_string_contracts
    (e1 : JcInvalidUTF8ErrorInfo) (e2 : JcInvalidUnmarshalErrorInfo)
    (e3 : JcMarshalerErrorInfo) (e4 : JcUnsupportedTypeErrorInfo)
    (e5 : JcUnsupportedValueErrorInfo) (e6 : JcSemanticErrorInfo) :
    jcInvalidUtf8ErrorString e1 = cs "json: invalid UTF-8 in string: " ++ e1.s ∧
    jcInvalidUnmarshalErrorString e2 =
      cs "json: Unmarshal(non-pointer " ++ e2.typeName ++ cs ")" ∧
    jcMarshalerErrorString e3 =
      cs "json: error calling MarshalJSON for type " ++ e3.typeName ++
        cs ": " ++ e3.errorText ∧
    jcUnsupportedTypeErrorString e4 = cs "json: unsupported type: " ++ e4.typeName ∧
    jcUnsupportedValueErrorString e5 =
      cs "json: unsupported value: " ++ e5.str ++ cs " (" ++ e5.value ++ cs ")" ∧
    jcSemanticErrorString e6 =
      cs "json: semantic error at " ++ intText e6.byteOffset ++
        cs " (" ++ e6.jsonPointer ++ cs "): " ++ e6.errorText := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;> rfl

/-- `jsoncore_marshal_bool` (`jsoncore.x:267-270`). -/
def jcMarshalBool (b : Bool) : Str := if b then cs "true" else cs "false"

/-- `jsoncore_marshal_int` (`jsoncore.x:272-274`). -/
def jcMarshalInt (v : Int) : Str := intText v

/-- `jsoncore_marshal_float` (`jsoncore.x:276-278`) with an abstract fixed
    formatter for `strings.fixed(value, 17)`. -/
def jcMarshalFloat (fixed : Float → Str) (v : Float) : Str := fixed v

/-- `jsoncore_marshal_string` (`jsoncore.x:280-282`) with the source quote
    routine passed in (modelled in `StdlibSerialization`/`StdlibData2`). -/
def jcMarshalString (quote : Str → Str) (v : Str) : Str := quote v

theorem jsoncore_marshal_primitive_contracts (quote : Str → Str)
    (fixed : Float → Str) (i : Int) (f : Float) (s : Str) :
    jcMarshalBool true = cs "true" ∧
    jcMarshalBool false = cs "false" ∧
    jcMarshalInt i = intText i ∧
    jcMarshalFloat fixed f = fixed f ∧
    jcMarshalString quote s = quote s := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;> rfl

/-- Character append to a byte buffer, matching the loops in
    `jsoncore_append_quote` (`jsoncore.x:243-251`). -/
def jcAppendChars (data quoted : Str) : Str := data ++ quoted

/-- `jsoncore_append_quote` (`jsoncore.x:243-251`). -/
def jcAppendQuote (quote : Str → Str) (data text : Str) : Str :=
  jcAppendChars data (quote text)

/-- `jsoncore_append_unquote` (`jsoncore.x:253-255`). -/
def jcAppendUnquote (unquote : Str → Res Str) (_data : Str) (text : Str) : Res Str :=
  unquote text

/-- `jsoncore_append_format` (`jsoncore.x:257-260`). -/
def jcAppendFormat (data text : Str) : Str := data ++ text

/-- `jsoncore_append_float` (`jsoncore.x:262-265`). -/
def jcAppendFloat (fixed : Float → Str) (data : Str) (value : Float) : Str :=
  jcAppendFormat data (fixed value)

theorem jsoncore_append_contracts (quote : Str → Str) (unquote : Str → Res Str)
    (fixed : Float → Str) (data text : Str) (value : Float) :
    (jcAppendFormat data text = data ++ text ∧
      (jcAppendFormat data text).length = data.length + text.length ∧
      (jcAppendFormat data text).take data.length = data) ∧
    (jcAppendQuote quote data text = data ++ quote text ∧
      (jcAppendQuote quote data text).length = data.length + (quote text).length ∧
      (jcAppendQuote quote data text).take data.length = data) ∧
    (jcAppendUnquote unquote data text = unquote text ∧
      jcAppendUnquote unquote data text = jcAppendUnquote unquote [] text) ∧
    (jcAppendFloat fixed data value = data ++ fixed value ∧
      jcAppendFloat fixed data value = jcAppendFormat data (fixed value)) := by
  refine ⟨⟨rfl, ?_, ?_⟩, ⟨rfl, ?_, ?_⟩, ⟨rfl, rfl⟩, ⟨rfl, rfl⟩⟩
  · simp [jcAppendFormat]
  · simp [jcAppendFormat]
  · simp [jcAppendQuote, jcAppendChars]
  · simp [jcAppendQuote, jcAppendChars]

/-- Abstract kind tag for `ErrorKind.invalid_data`. -/
def jcInvalidDataKind : Nat := 1

structure JcError where
  kind : Nat
  message : Str
  deriving DecidableEq

/-- `jsoncore_marshaler_error_unwrap` (`jsoncore.x:284-286`). -/
def jcUnwrapMarshaler (e : JcMarshalerErrorInfo) : JcError :=
  ⟨jcInvalidDataKind, e.errorText⟩

/-- `jsoncore_semantic_error_unwrap` (`jsoncore.x:288-290`). -/
def jcUnwrapSemantic (e : JcSemanticErrorInfo) : JcError :=
  ⟨jcInvalidDataKind, e.errorText⟩

/-- `jsoncore_unmarshal_type_error_unwrap` (`jsoncore.x:292-294`). -/
def jcUnwrapUnmarshalType (e : JcUnmarshalTypeErrorInfo) : JcError :=
  ⟨jcInvalidDataKind, e.err⟩

theorem jsoncore_error_unwrap_contracts
    (e1 : JcMarshalerErrorInfo) (e2 : JcSemanticErrorInfo)
    (e3 : JcUnmarshalTypeErrorInfo) :
    (jcUnwrapMarshaler e1).kind = jcInvalidDataKind ∧
    (jcUnwrapMarshaler e1).message = e1.errorText ∧
    (jcUnwrapSemantic e2).kind = jcInvalidDataKind ∧
    (jcUnwrapSemantic e2).message = e2.errorText ∧
    (jcUnwrapUnmarshalType e3).kind = jcInvalidDataKind ∧
    (jcUnwrapUnmarshalType e3).message = e3.err := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩ <;> rfl

/-! =========================================================================
    2. `stdlib/core/data/jsonv2.x` and `jsoncompat.x` — option records,
        marshal/unmarshal wrappers, decoder/encoder records and gates
    ========================================================================= -/

/-- Flag membership helper shared by the modelled v2/compat option sets. -/
def flagHasM (flags : List Str) (flag : Str) : Bool := decide (flag ∈ flags)

/-- Insert-if-absent flag helper (`jsonv2_add_flag`, `jsoncompat_add_option`). -/
def flagAddM (flags : List Str) (flag : Str) : List Str :=
  if flag ∈ flags then flags else flags ++ [flag]

structure V2Options where
  flags : List Str
  deriving DecidableEq

structure V2Marshalers where
  marshalers : List Nat
  deriving DecidableEq

structure V2Unmarshalers where
  unmarshalers : List Nat
  deriving DecidableEq

/-- `jsonv2_with_marshalers` (`jsonv2.x:126-129`); the marshaler list is
    ignored and only the flag is added. -/
def v2WithMarshalers (options : V2Options) (_marshalers : V2Marshalers) : V2Options :=
  { flags := flagAddM options.flags (cs "WithMarshalers") }

/-- `jsonv2_with_unmarshalers` (`jsonv2.x:131-134`). -/
def v2WithUnmarshalers (options : V2Options) (_unmarshalers : V2Unmarshalers) : V2Options :=
  { flags := flagAddM options.flags (cs "WithUnmarshalers") }

/-- `jsonv2_join_marshalers` (`jsonv2.x:108-115`). -/
def v2JoinMarshalersM (first second : V2Marshalers) : V2Marshalers :=
  { marshalers := first.marshalers ++ second.marshalers }

/-- `jsonv2_join_unmarshalers` (`jsonv2.x:117-124`). -/
def v2JoinUnmarshalersM (first second : V2Unmarshalers) : V2Unmarshalers :=
  { unmarshalers := first.unmarshalers ++ second.unmarshalers }

theorem jsonv2_with_flags_spec (options : V2Options)
    (m1 m2 : V2Marshalers) (u1 u2 : V2Unmarshalers) :
    (flagHasM (v2WithMarshalers options m1).flags (cs "WithMarshalers") = true ∧
      v2WithMarshalers options m1 = v2WithMarshalers options m2 ∧
      v2WithMarshalers (v2WithMarshalers options m1) m2 =
        v2WithMarshalers options m1) ∧
    (flagHasM (v2WithUnmarshalers options u1).flags (cs "WithUnmarshalers") = true ∧
      v2WithUnmarshalers options u1 = v2WithUnmarshalers options u2 ∧
      v2WithUnmarshalers (v2WithUnmarshalers options u1) u2 =
        v2WithUnmarshalers options u1) := by
  constructor
  · have hpresent : flagHasM (flagAddM options.flags (cs "WithMarshalers"))
        (cs "WithMarshalers") = true := by
      unfold flagHasM flagAddM
      by_cases h : cs "WithMarshalers" ∈ options.flags
      · rw [ite_eq_left h]
        exact decide_eq_true h
      · rw [ite_eq_right h]
        simp
    refine ⟨hpresent, rfl, ?_⟩
    unfold v2WithMarshalers
    unfold flagAddM
    by_cases h : cs "WithMarshalers" ∈ options.flags
    · rw [ite_eq_left h, ite_eq_left h]
    · rw [ite_eq_right h]
      have hmem : cs "WithMarshalers" ∈ options.flags ++ [cs "WithMarshalers"] := by
        simp
      rw [ite_eq_left hmem]
  · have hpresent : flagHasM (flagAddM options.flags (cs "WithUnmarshalers"))
        (cs "WithUnmarshalers") = true := by
      unfold flagHasM flagAddM
      by_cases h : cs "WithUnmarshalers" ∈ options.flags
      · rw [ite_eq_left h]
        exact decide_eq_true h
      · rw [ite_eq_right h]
        simp
    refine ⟨hpresent, rfl, ?_⟩
    unfold v2WithUnmarshalers
    unfold flagAddM
    by_cases h : cs "WithUnmarshalers" ∈ options.flags
    · rw [ite_eq_left h, ite_eq_left h]
    · rw [ite_eq_right h]
      have hmem : cs "WithUnmarshalers" ∈ options.flags ++ [cs "WithUnmarshalers"] := by
        simp
      rw [ite_eq_left hmem]

theorem jsonv2_join_associativity (a b c : V2Marshalers)
    (a' b' c' : V2Unmarshalers) :
    v2JoinMarshalersM (v2JoinMarshalersM a b) c =
      v2JoinMarshalersM a (v2JoinMarshalersM b c) ∧
    v2JoinUnmarshalersM (v2JoinUnmarshalersM a' b') c' =
      v2JoinUnmarshalersM a' (v2JoinUnmarshalersM b' c') := by
  constructor <;>
    simp [v2JoinMarshalersM, v2JoinUnmarshalersM, List.append_assoc]

/-- Model of `json.stringify(value, false)` return text for the wrapper
    contracts below. -/
def v2MarshalM {α : Type} (stringify : α → Str) (value : α)
    (_options : V2Options) : Res Str :=
  Res.ok (stringify value)

/-- `jsonv2_marshal_write` (`jsonv2.x:141-144`). -/
def v2MarshalWriteM {α : Type} (stringify : α → Str)
    (toBytes : Str → List Nat) (value : α) (_options : V2Options) :
    Res (List Nat) :=
  Res.ok (toBytes (stringify value))

/-- `jsonv2_marshal_to_func` (`jsonv2.x:163-165`). -/
def v2MarshalToFuncM {α : Type} (stringify : α → Str) (value : α)
    (options : V2Options) : Res Str :=
  v2MarshalM stringify value options

/-- `jsonv2_marshal_encode` (`jsonv2.x:167-169`). -/
def v2MarshalEncodeM {α : Type} (stringify : α → Str)
    (toBytes : Str → List Nat) (value : α) (options : V2Options) :
    Res (List Nat) :=
  v2MarshalWriteM stringify toBytes value options

/-- `jsonv2_marshal_func` (`jsonv2.x:158-161`) ignores its `any` argument and
    returns the JSON null literal. -/
def v2MarshalFuncM {α : Type} (_value : α) (_options : V2Options) : Res Str :=
  Res.ok (cs "null")

/-- `jsonv2_unmarshal` (`jsonv2.x:146-148`). -/
def v2UnmarshalM {α : Type} (parse : Str → Res α) (text : Str)
    (_options : V2Options) : Res α :=
  parse text

/-- `jsonv2_unmarshal_func` (`jsonv2.x:171-173`). -/
def v2UnmarshalFuncM {α : Type} (parse : Str → Res α) (text : Str)
    (options : V2Options) : Res α :=
  v2UnmarshalM parse text options

/-- `jsonv2_unmarshal_decode` (`jsonv2.x:175-177`). -/
def v2UnmarshalDecodeM {α : Type} (parse : Str → Res α) (text : Str)
    (options : V2Options) : Res α :=
  v2UnmarshalM parse text options

/-- `jsonv2_unmarshal_from_func` (`jsonv2.x:179-181`). -/
def v2UnmarshalFromFuncM {α : Type} (parse : Str → Res α) (text : Str)
    (options : V2Options) : Res α :=
  v2UnmarshalM parse text options

/-- `jsonv2_unmarshal_read` (`jsonv2.x:150-156`): convert bytes to text, then
    parse; propagate a conversion error unchanged. -/
def v2UnmarshalReadM {α : Type} (parse : Str → Res α)
    (toText : List Nat → Res Str) (data : List Nat) (_options : V2Options) :
    Res α :=
  match toText data with
  | Res.ok s => parse s
  | Res.error e => Res.error e

theorem jsonv2_marshal_wrapper_contracts {α : Type} (stringify : α → Str)
    (toBytes : Str → List Nat) (value : α) (options : V2Options) :
    v2MarshalM stringify value options = Res.ok (stringify value) ∧
    v2MarshalToFuncM stringify value options =
      v2MarshalM stringify value options ∧
    v2MarshalEncodeM stringify toBytes value options =
      v2MarshalWriteM stringify toBytes value options ∧
    v2MarshalWriteM stringify toBytes value options =
      Res.ok (toBytes (stringify value)) ∧
    v2MarshalFuncM value options = Res.ok (cs "null") := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;> rfl

theorem jsonv2_unmarshal_wrapper_read_contracts {α : Type}
    (parse : Str → Res α) (toText : List Nat → Res Str)
    (text : Str) (data : List Nat) (options : V2Options) :
    (v2UnmarshalM parse text options = parse text ∧
      v2UnmarshalFuncM parse text options = v2UnmarshalM parse text options ∧
      v2UnmarshalDecodeM parse text options = v2UnmarshalM parse text options ∧
      v2UnmarshalFromFuncM parse text options = v2UnmarshalM parse text options) ∧
    (∀ s, toText data = Res.ok s →
      v2UnmarshalReadM parse toText data options = parse s) ∧
    (∀ e, toText data = Res.error e →
      v2UnmarshalReadM parse toText data options = Res.error e) := by
  refine ⟨⟨rfl, rfl, rfl, rfl⟩, ?_, ?_⟩
  · intro s hs
    unfold v2UnmarshalReadM
    rw [hs]
  · intro e he
    unfold v2UnmarshalReadM
    rw [he]

/-! ### `jsoncompat.x` — decoder/encoder records, encode dispatch and gates -/

structure JcCompatOptions where
  flags : List Str
  deriving DecidableEq

structure RawMessage where
  text : Str
  deriving DecidableEq

structure UnmarshalFieldError where
  key : Str
  typeName : Str
  field : Str
  deriving DecidableEq

structure JcDecodeState where
  text : Str
  deriving DecidableEq

structure JcDecoder where
  state : JcDecodeState
  disallowUnknownFields : Bool
  useNumber : Bool
  options : JcCompatOptions
  deriving DecidableEq

structure JcEncoder where
  escapeHtml : Bool
  indent : Str
  prefixText : Str
  out : Str
  options : JcCompatOptions
  deriving DecidableEq

/-- `jsoncompat_default_options` (`jsoncompat.x:46-48`). -/
def jcCompatDefaultOptions : JcCompatOptions := ⟨[]⟩

/-- `jsoncompat_new_decoder` (`jsoncompat.x:120-126`). -/
def jcNewDecoder (text : Str) (options : JcCompatOptions) : JcDecoder :=
  { state := ⟨text⟩,
    disallowUnknownFields := flagHasM options.flags (cs "DisallowUnknownFields"),
    useNumber := flagHasM options.flags (cs "UseNumber"),
    options := options }

/-- `jsoncompat_decoder_disallow_unknown_fields` (`jsoncompat.x:128-130`). -/
def jcDecoderDisallow (decoder : JcDecoder) : JcDecoder :=
  { decoder with disallowUnknownFields := true }

/-- `jsoncompat_decoder_use_number` (`jsoncompat.x:132-134`). -/
def jcDecoderUseNumber (decoder : JcDecoder) : JcDecoder :=
  { decoder with useNumber := true }

/-- `jsoncompat_decoder_decode` (`jsoncompat.x:136-138`) with the JSON parser
    as a parameter. -/
def jcDecoderDecode {α : Type} (parse : Str → Res α) (decoder : JcDecoder) : Res α :=
  parse decoder.state.text

/-- `jsoncompat_new_encoder` (`jsoncompat.x:140-142`). -/
def jcNewEncoder (options : JcCompatOptions) : JcEncoder :=
  { escapeHtml := true, indent := [], prefixText := [], out := [], options := options }

/-- `jsoncompat_encoder_set_escape_html` (`jsoncompat.x:144-146`). -/
def jcEncoderSetEscapeHtml (encoder : JcEncoder) (escape : Bool) : JcEncoder :=
  { encoder with escapeHtml := escape }

/-- `jsoncompat_encoder_set_indent` (`jsoncompat.x:148-151`). -/
def jcEncoderSetIndent (encoder : JcEncoder) (prefixText indent : Str) : JcEncoder :=
  { encoder with prefixText := prefixText, indent := indent }

/-- `jsoncompat_encoder_encode` (`jsoncompat.x:153-159`): stringify with the
    pretty flag `indent.length() > 0`, then HTML-escape iff `escape_html`. -/
def jcEncoderEncode {α : Type} (stringify : α → Bool → Str)
    (htmlEscape : Str → Str) (encoder : JcEncoder) (value : α) : Res Str :=
  let text := stringify value (encoder.indent.length > 0)
  if encoder.escapeHtml then Res.ok (htmlEscape text) else Res.ok text

/-- `jsoncompat_unmarshal_field_error_string` (`jsoncompat.x:161-163`). -/
def jcUnmarshalFieldErrorString (e : UnmarshalFieldError) : Str :=
  cs "json: cannot unmarshal field " ++ e.field ++
    cs " of type " ++ e.typeName

/-- `jsoncompat_number_marshal_json_to` (`jsoncompat.x:165-167`). -/
def jcNumberMarshalTo (numberText : Nat → Str) (n : Nat) : Res Str :=
  Res.ok (numberText n)

/-- `jsoncompat_number_unmarshal_json_from` (`jsoncompat.x:169-171`). -/
def jcNumberUnmarshalFrom (parseNumber : Str → Res Nat) (text : Str) : Res Nat :=
  parseNumber text

/-- `jsoncompat_raw_message_marshal` (`jsoncompat.x:173-178`). -/
def jcRawMessageMarshal (valid : Str → Bool) (raw : RawMessage) : Res Str :=
  if valid raw.text then Res.ok raw.text
  else Res.error (cs "json: invalid RawMessage")

/-- `jsoncompat_raw_message_unmarshal` (`jsoncompat.x:180-185`). -/
def jcRawMessageUnmarshal (valid : Str → Bool) (_raw : RawMessage)
    (text : Str) : Res RawMessage :=
  if valid text then Res.ok ⟨text⟩
  else Res.error (cs "json: invalid RawMessage")

theorem jsoncompat_decoder_contracts (text : Str) (options : JcCompatOptions)
    (decoder : JcDecoder) {α : Type} (parse : Str → Res α) :
    ((jcNewDecoder text options).state.text = text ∧
      (jcNewDecoder text options).disallowUnknownFields =
        flagHasM options.flags (cs "DisallowUnknownFields") ∧
      (jcNewDecoder text options).useNumber =
        flagHasM options.flags (cs "UseNumber") ∧
      (jcNewDecoder text options).options = options ∧
      (jcNewDecoder text jcCompatDefaultOptions).disallowUnknownFields = false ∧
      (jcNewDecoder text jcCompatDefaultOptions).useNumber = false) ∧
    ((jcDecoderDisallow decoder).disallowUnknownFields = true ∧
      (jcDecoderDisallow decoder).useNumber = decoder.useNumber ∧
      (jcDecoderDisallow decoder).state = decoder.state ∧
      (jcDecoderDisallow decoder).options = decoder.options ∧
      (jcDecoderUseNumber decoder).useNumber = true ∧
      (jcDecoderUseNumber decoder).disallowUnknownFields =
        decoder.disallowUnknownFields ∧
      jcDecoderUseNumber (jcDecoderDisallow decoder) =
        jcDecoderDisallow (jcDecoderUseNumber decoder)) ∧
    (jcDecoderDecode parse decoder = parse decoder.state.text ∧
      jcDecoderDecode parse (jcDecoderDisallow decoder) =
        jcDecoderDecode parse decoder ∧
      jcDecoderDecode parse (jcDecoderUseNumber decoder) =
        jcDecoderDecode parse decoder) := by
  refine ⟨⟨rfl, rfl, rfl, rfl, rfl, rfl⟩,
    ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩, ⟨rfl, rfl, rfl⟩⟩

theorem jsoncompat_encoder_contracts (options : JcCompatOptions)
    (encoder : JcEncoder) (escape : Bool) (prefixText indent : Str) :
    ((jcNewEncoder options).escapeHtml = true ∧
      (jcNewEncoder options).indent = [] ∧
      (jcNewEncoder options).prefixText = [] ∧
      (jcNewEncoder options).out = [] ∧
      (jcNewEncoder options).options = options) ∧
    ((jcEncoderSetEscapeHtml encoder escape).escapeHtml = escape ∧
      (jcEncoderSetEscapeHtml encoder escape).indent = encoder.indent ∧
      (jcEncoderSetEscapeHtml encoder escape).options = encoder.options ∧
      (jcEncoderSetIndent encoder prefixText indent).prefixText = prefixText ∧
      (jcEncoderSetIndent encoder prefixText indent).indent = indent ∧
      (jcEncoderSetIndent encoder prefixText indent).escapeHtml = encoder.escapeHtml ∧
      (jcEncoderSetIndent encoder prefixText indent).options = encoder.options ∧
      (jcEncoderSetIndent encoder prefixText indent).out = encoder.out) := by
  refine ⟨⟨rfl, rfl, rfl, rfl, rfl⟩,
    ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩⟩

theorem jsoncompat_encoder_encode_spec {α : Type} (stringify : α → Bool → Str)
    (htmlEscape : Str → Str) (encoder : JcEncoder) (value : α) :
    jcEncoderEncode stringify htmlEscape encoder value =
      (if encoder.escapeHtml then
        Res.ok (htmlEscape (stringify value (encoder.indent.length > 0)))
       else
        Res.ok (stringify value (encoder.indent.length > 0))) ∧
    (encoder.escapeHtml = true →
      jcEncoderEncode stringify htmlEscape encoder value =
        Res.ok (htmlEscape (stringify value (encoder.indent.length > 0)))) ∧
    (encoder.escapeHtml = false →
      jcEncoderEncode stringify htmlEscape encoder value =
        Res.ok (stringify value (encoder.indent.length > 0))) := by
  refine ⟨rfl, ?_, ?_⟩
  · intro h
    unfold jcEncoderEncode
    rw [ite_eq_left h]
  · intro h
    unfold jcEncoderEncode
    rw [ite_eq_right (show ¬ (encoder.escapeHtml = true) by rw [h]; decide)]

theorem jsoncompat_unmarshal_field_error_string_spec (e : UnmarshalFieldError) :
    jcUnmarshalFieldErrorString e =
      cs "json: cannot unmarshal field " ++ e.field ++
        cs " of type " ++ e.typeName := rfl

theorem jsoncompat_number_helpers_spec (numberText : Nat → Str)
    (parseNumber : Str → Res Nat) (n : Nat) (text : Str) :
    jcNumberMarshalTo numberText n = Res.ok (numberText n) ∧
    jcNumberUnmarshalFrom parseNumber text = parseNumber text := by
  exact ⟨rfl, rfl⟩

theorem jsoncompat_raw_message_spec (valid : Str → Bool) (raw : RawMessage)
    (text : Str) :
    (valid raw.text = true →
      jcRawMessageMarshal valid raw = Res.ok raw.text) ∧
    (valid raw.text = false →
      jcRawMessageMarshal valid raw =
        Res.error (cs "json: invalid RawMessage")) ∧
    (valid text = true →
      jcRawMessageUnmarshal valid raw text = Res.ok ⟨text⟩) ∧
    (valid text = false →
      jcRawMessageUnmarshal valid raw text =
        Res.error (cs "json: invalid RawMessage")) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h; unfold jcRawMessageMarshal; rw [ite_eq_left h]
  · intro h
    unfold jcRawMessageMarshal
    rw [ite_eq_right (show ¬ (valid raw.text = true) by rw [h]; decide)]
  · intro h; unfold jcRawMessageUnmarshal; rw [ite_eq_left h]
  · intro h
    unfold jcRawMessageUnmarshal
    rw [ite_eq_right (show ¬ (valid text = true) by rw [h]; decide)]

/-! =========================================================================
    3. `stdlib/core/encoding/base64x.x` — alphabet/padding validation,
        strict/alphabet classification, codec records, corrupt errors and
        decode/append wrappers
    ========================================================================= -/

/-- Standard and URL-safe source alphabets as byte/code lists
    (`base64x.x:24-25`). -/
def base64xStdAlphabet : List Nat :=
  cs "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"

def base64xUrlAlphabet : List Nat :=
  cs "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"

structure B64EncodingM where
  alphabet : List Nat
  pad : Int
  strict : Bool
  deriving DecidableEq

inductive B64AlphabetM where
  | standard
  | url_safe
  deriving DecidableEq

structure B64EncoderM where
  encoding : B64EncodingM
  buffer : List Nat
  deriving DecidableEq

structure B64DecoderM where
  encoding : B64EncodingM
  buffer : List Nat
  deriving DecidableEq

/-- Byte-level alphabet entry check: byte `< 256` and not CR/LF
    (`base64x_new_encoding`, `base64x.x:78-104`). -/
def b64ByteOk (b : Nat) : Bool :=
  decide (b < 256) && decide (b ≠ 10) && decide (b ≠ 13)

/-- `base64x_new_encoding` alphabet validity gate: exactly 64 bytes, all byte
    values valid and pairwise distinct. -/
def b64AlphabetValid (a : List Nat) : Bool :=
  decide (a.length = 64) && a.all b64ByteOk && decide a.Nodup

/-- `base64x_new_encoding` (`base64x.x:78-104`); `none` represents the runtime
    `_runtime_fail` panic branch. -/
def b64NewEncoding (a : List Nat) : Option B64EncodingM :=
  if b64AlphabetValid a then
    some { alphabet := a, pad := 61, strict := false }
  else none

theorem base64x_new_encoding_accepts (a : List Nat)
    (h : b64AlphabetValid a = true) :
    b64NewEncoding a = some { alphabet := a, pad := 61, strict := false } := by
  unfold b64NewEncoding
  rw [ite_eq_left h]

theorem base64x_new_encoding_rejects (a : List Nat)
    (h : b64AlphabetValid a = false) :
    b64NewEncoding a = none := by
  unfold b64NewEncoding
  rw [ite_eq_right (show ¬ (b64AlphabetValid a = true) by rw [h]; decide)]

theorem base64x_new_encoding_rejection_cases (a : List Nat) :
    (a.length ≠ 64 → b64NewEncoding a = none) ∧
    (∀ b, b ∈ a → b64ByteOk b = false → b64AlphabetValid a = false) ∧
    ((10 ∈ a ∨ 13 ∈ a) → b64NewEncoding a = none) ∧
    (∀ x rest, (x :: x :: rest).length = 64 →
      b64NewEncoding (x :: x :: rest) = none) := by
  have hbadmem : ∀ (xs : List Nat) (b : Nat), b ∈ xs →
      b64ByteOk b = false → b64AlphabetValid xs = false := by
    intro xs b hb hbad
    unfold b64AlphabetValid
    by_cases hall : xs.all b64ByteOk = true
    · have htrue : b64ByteOk b = true := List.all_eq_true.mp hall b hb
      rw [hbad] at htrue
      simp at htrue
    · have hfalse : xs.all b64ByteOk = false := by
        cases hval : xs.all b64ByteOk with
        | false => rfl
        | true => exact absurd hval hall
      rw [hfalse]
      simp
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro h
    have hv : b64AlphabetValid a = false := by
      unfold b64AlphabetValid
      rw [show decide (a.length = 64) = false from decide_eq_false h]
      simp
    exact base64x_new_encoding_rejects a hv
  · intro b hb hbad
    exact hbadmem a b hb hbad
  · intro h
    have hbad10 : b64ByteOk 10 = false := by decide
    have hbad13 : b64ByteOk 13 = false := by decide
    have hv : b64AlphabetValid a = false := by
      rcases h with h10 | h13
      · exact hbadmem a 10 h10 hbad10
      · exact hbadmem a 13 h13 hbad13
    exact base64x_new_encoding_rejects a hv
  · intro x rest hlen
    have hnot : ¬ (x :: x :: rest).Nodup := by
      intro hnd
      rw [List.nodup_cons] at hnd
      exact hnd.1 (by simp)
    have hv : b64AlphabetValid (x :: x :: rest) = false := by
      unfold b64AlphabetValid
      have hlenTrue : decide ((x :: x :: rest).length = 64) = true := by
        rw [hlen]; decide
      rw [hlenTrue]
      have hnodupFalse : decide (x :: x :: rest).Nodup = false :=
        decide_eq_false hnot
      rw [hnodupFalse]
      simp
    exact base64x_new_encoding_rejects _ hv

/-- Padding validity gate (`base64x_with_padding`, `base64x.x:106-120`):
    padding is `-1` (none) or a byte `0..255` other than CR/LF and not present
    in the alphabet. -/
def b64PadOk (enc : B64EncodingM) (pad : Int) : Bool :=
  decide (-1 ≤ pad ∧ pad ≤ 255) && decide (pad ≠ 10 ∧ pad ≠ 13) &&
    decide (pad = -1 ∨ pad.toNat ∉ enc.alphabet)

/-- `base64x_with_padding` (`base64x.x:106-120`); `none` models `_runtime_fail`. -/
def b64WithPadding (enc : B64EncodingM) (pad : Int) : Option B64EncodingM :=
  if b64PadOk enc pad then
    some { alphabet := enc.alphabet, pad := pad, strict := enc.strict }
  else none

theorem base64x_with_padding_accepts (enc : B64EncodingM) (pad : Int)
    (h : b64PadOk enc pad = true) :
    b64WithPadding enc pad =
      some { alphabet := enc.alphabet, pad := pad, strict := enc.strict } := by
  unfold b64WithPadding
  rw [ite_eq_left h]

theorem base64x_with_padding_rejection_cases (enc : B64EncodingM) (pad : Int) :
    (¬ (-1 ≤ pad ∧ pad ≤ 255) → b64WithPadding enc pad = none) ∧
    (0 ≤ pad → pad.toNat ∈ enc.alphabet → b64WithPadding enc pad = none) := by
  constructor
  · intro h
    have hbad : b64PadOk enc pad = false := by
      unfold b64PadOk
      rw [show decide (-1 ≤ pad ∧ pad ≤ 255) = false from decide_eq_false h]
      simp
    unfold b64WithPadding
    rw [ite_eq_right (show ¬ (b64PadOk enc pad = true) by rw [hbad]; decide)]
  · intro hle hmem
    have hthird : decide (pad = -1 ∨ pad.toNat ∉ enc.alphabet) = false := by
      apply decide_eq_false
      intro h
      rcases h with hneg | hnot
      · omega
      · exact hnot hmem
    have hbad : b64PadOk enc pad = false := by
      unfold b64PadOk
      rw [hthird]
      simp
    unfold b64WithPadding
    rw [ite_eq_right (show ¬ (b64PadOk enc pad = true) by rw [hbad]; decide)]

/-- `base64x_strict` (`base64x.x:122-126`). -/
def b64Strict (enc : B64EncodingM) : B64EncodingM :=
  { enc with strict := true }

theorem base64x_strict_spec (enc : B64EncodingM) :
    (b64Strict enc).alphabet = enc.alphabet ∧
    (b64Strict enc).pad = enc.pad ∧
    (b64Strict enc).strict = true ∧
    b64Strict (b64Strict enc) = b64Strict enc := by
  refine ⟨rfl, rfl, rfl, ?_⟩
  rfl

/-- `base64x_alphabet_of` (`base64x.x:128-138`) compares the encoding
    alphabet with the URL-safe alphabet. -/
def b64AlphabetOf (enc : B64EncodingM) : B64AlphabetM :=
  if enc.alphabet = base64xUrlAlphabet then B64AlphabetM.url_safe
  else B64AlphabetM.standard

theorem base64x_alphabet_of_spec (enc : B64EncodingM) :
    (enc.alphabet = base64xUrlAlphabet → b64AlphabetOf enc = B64AlphabetM.url_safe) ∧
    (enc.alphabet ≠ base64xUrlAlphabet → b64AlphabetOf enc = B64AlphabetM.standard) := by
  constructor
  · intro h
    unfold b64AlphabetOf
    rw [ite_eq_left h]
  · intro h
    unfold b64AlphabetOf
    rw [ite_eq_right h]

/-- Modelled error value for `base64x_corrupt_error` (`base64x.x:393-398`);
    `kind = 1` is the abstract `invalid_data` tag used above. -/
structure B64ErrorM where
  kind : Nat
  message : Str
  code : Int
  deriving DecidableEq

def b64CorruptErrorMessage (offset : Int) : Str :=
  cs "illegal base64 data at input byte " ++ intText offset

def b64CorruptError (offset : Int) : B64ErrorM :=
  { kind := jcInvalidDataKind, message := b64CorruptErrorMessage offset, code := offset }

theorem base64x_corrupt_error_fields (offset : Int) :
    (b64CorruptError offset).kind = jcInvalidDataKind ∧
    (b64CorruptError offset).message =
      cs "illegal base64 data at input byte " ++ intText offset ∧
    (b64CorruptError offset).code = offset := by
  refine ⟨rfl, rfl, rfl⟩

/-- `base64x_new_encoder` / `base64x_new_decoder` (`base64x.x:428-434`). -/
def b64NewEncoder (enc : B64EncodingM) : B64EncoderM := ⟨enc, []⟩
def b64NewDecoder (enc : B64EncodingM) : B64DecoderM := ⟨enc, []⟩

/-- `base64x_encoder_write` (`base64x.x:436-439`). -/
def b64EncoderWrite (e : B64EncoderM) (data : List Nat) :
    B64EncoderM × Nat :=
  ({ e with buffer := e.buffer ++ data }, data.length)

/-- `base64x_decoder_write` (`base64x.x:445-448`). -/
def b64DecoderWrite (d : B64DecoderM) (data : List Nat) :
    B64DecoderM × Nat :=
  ({ d with buffer := d.buffer ++ data }, data.length)

/-- `base64x_encoder_close` (`base64x.x:441-443`) with the encode operation
    passed in as an abstract callback. -/
def b64EncoderClose (encode : B64EncodingM → List Nat → Res Str)
    (e : B64EncoderM) : Res Str :=
  encode e.encoding e.buffer

/-- `base64x_decoder_decode` (`base64x.x:450-456`) over an abstract core
    `(decoded, err_offset)` callback matching `base64x_decode_bytes`. -/
def b64DecodeResult (decodeBytes : B64EncodingM → List Nat → List Nat × Int)
    (enc : B64EncodingM) (text : Str) : Res (List Nat) :=
  let (out, errOffset) := decodeBytes enc text
  if errOffset ≥ 0 then Res.error (b64CorruptErrorMessage errOffset)
  else Res.ok out

/-- `base64x_append_encode` (`base64x.x:213-217`) with `encode_bytes` passed
    in as an abstract callback. -/
def b64AppendEncode (encodeBytes : B64EncodingM → List Nat → List Nat)
    (enc : B64EncodingM) (out data : List Nat) : List Nat :=
  out ++ encodeBytes enc data

theorem base64x_codec_records_writes (enc : B64EncodingM)
    (e : B64EncoderM) (d : B64DecoderM) (data : List Nat)
    (encode : B64EncodingM → List Nat → Res Str) :
    (b64NewEncoder enc).encoding = enc ∧
    (b64NewEncoder enc).buffer = [] ∧
    (b64NewDecoder enc).encoding = enc ∧
    (b64NewDecoder enc).buffer = [] ∧
    (b64EncoderWrite e data).1.buffer = e.buffer ++ data ∧
    (b64EncoderWrite e data).2 = data.length ∧
    (b64EncoderWrite e data).1.encoding = e.encoding ∧
    (b64DecoderWrite d data).1.buffer = d.buffer ++ data ∧
    (b64DecoderWrite d data).2 = data.length ∧
    (b64DecoderWrite d data).1.encoding = d.encoding ∧
    b64EncoderClose encode (b64EncoderWrite e data).1 =
      encode e.encoding (e.buffer ++ data) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_⟩
  rfl

theorem base64x_decode_wrapper_split
    (decodeBytes : B64EncodingM → List Nat → List Nat × Int)
    (enc : B64EncodingM) (text : Str) (out : List Nat) (off : Int)
    (h : decodeBytes enc text = (out, off)) :
    (0 ≤ off → b64DecodeResult decodeBytes enc text =
      Res.error (b64CorruptErrorMessage off)) ∧
    (off < 0 → b64DecodeResult decodeBytes enc text = Res.ok out) := by
  constructor
  · intro hge
    unfold b64DecodeResult
    rw [h]
    dsimp only
    rw [ite_eq_left hge]
  · intro hlt
    unfold b64DecodeResult
    rw [h]
    dsimp only
    rw [ite_eq_right (show ¬ (off ≥ 0) by omega)]

theorem base64x_append_encode_spec
    (encodeBytes : B64EncodingM → List Nat → List Nat)
    (enc : B64EncodingM) (out data : List Nat) :
    b64AppendEncode encodeBytes enc out data = out ++ encodeBytes enc data ∧
    (b64AppendEncode encodeBytes enc out data).length =
      out.length + (encodeBytes enc data).length ∧
    (b64AppendEncode encodeBytes enc out data).take out.length = out := by
  refine ⟨rfl, ?_, ?_⟩
  · simp [b64AppendEncode]
  · simp [b64AppendEncode]

/-! =========================================================================
    4. `stdlib/core/text/regexcap.x` — capture-aware compiler/execution core
        contracts (parser/node tree and Find* APIs were listed as gaps in
        ProofLedgerText2; group slicing and word predicates are already there)
    ========================================================================= -/

/-- Kinds of the source `CapNode` (`regexcap.x:17-26,39-47`).  Lists of
    children model `children`; `repeat` stores a `Nat` minimum and `Option Nat`
    maximum (`none` corresponds to source `-1`). -/
inductive RNode where
  | empty : RNode
  | set : Nat → RNode
  | concat : List RNode → RNode
  | alt : List RNode → RNode
  | group : Nat → RNode → RNode
  | repeat : RNode → Nat → Option Nat → Bool → RNode
  | bol : RNode
  | eol : RNode
  | wordBoundary : RNode
  | noWordBoundary : RNode

/-- Instruction opcodes (`regexcap.x:28-37`). -/
def rOpChar : Nat := 0
def rOpSplit : Nat := 1
def rOpJmp : Nat := 2
def rOpSaveStart : Nat := 3
def rOpSaveEnd : Nat := 4
def rOpBol : Nat := 5
def rOpEol : Nat := 6
def rOpMatch : Nat := 7
def rOpWordBoundary : Nat := 8
def rOpNoWordBoundary : Nat := 9

structure RInst where
  op : Nat
  setId : Nat
  x : Int
  y : Int
  arg : Int
  deriving DecidableEq

structure RCompiler where
  insts : List RInst
  numGroups : Nat
  deriving DecidableEq

structure RProg where
  insts : List RInst
  start : Int
  numGroups : Nat
  deriving DecidableEq

def rDefaultInst : RInst := ⟨rOpMatch, 0, 0, 0, 0⟩

/-- `regexcap_emit` (`regexcap.x:298-302`): append one instruction and return
    its index. -/
def rEmit (c : RCompiler) (op setId : Nat) (x y arg : Int) :
    Nat × RCompiler :=
  (c.insts.length,
    { c with insts := c.insts ++ [{ op := op, setId := setId, x := x, y := y, arg := arg }] })

/-- Structural update at an index (used by `regexcap_patch_x`/`patch_y`). -/
def rUpdInst : List RInst → Nat → (RInst → RInst) → List RInst
  | [], _, _ => []
  | i :: is, 0, f => f i :: is
  | i :: is, k + 1, f => i :: rUpdInst is k f

/-- `regexcap_patch_x` (`regexcap.x:304-306`); out-of-range leaves the
    compiler unchanged (the source has no bounds guard). -/
def rPatchX (c : RCompiler) (index : Nat) (value : Int) : RCompiler :=
  if index < c.insts.length then
    { c with insts := rUpdInst c.insts index (fun i => { i with x := value }) }
  else c

/-- `regexcap_patch_y` (`regexcap.x:308-310`). -/
def rPatchY (c : RCompiler) (index : Nat) (value : Int) : RCompiler :=
  if index < c.insts.length then
    { c with insts := rUpdInst c.insts index (fun i => { i with y := value }) }
  else c

mutual
  /-- `regexcap_compile_node` (`regexcap.x:312-417`) as a mutually recursive
      structural compiler; branch split/jump patching follows the source. -/
  def rCompileNode (c : RCompiler) : RNode → RCompiler
    | .empty => c
    | .set s => (rEmit c rOpChar s 0 0 0).2
    | .concat children => rCompileList c children
    | .alt branches => rCompileAlt c branches
    | .group g child =>
        let c1 := (rEmit c rOpSaveStart 0 0 0 (Int.ofNat g)).2
        let c2 := rCompileNode c1 child
        (rEmit c2 rOpSaveEnd 0 0 0 (Int.ofNat g)).2
    | .repeat child minimum maximum greedy =>
        let c1 := rCompileRepeatCopies c child minimum
        match maximum with
        | none =>
            let splitPc := c1.insts.length
            let c2 := (rEmit c1 rOpSplit 0 0 0 0).2
            let bodyPc := c2.insts.length
            let c3 := rCompileNode c2 child
            let c4 := (rEmit c3 rOpJmp 0 (Int.ofNat splitPc) 0 0).2
            let afterPc := c4.insts.length
            if greedy then
              rPatchY (rPatchX c4 splitPc (Int.ofNat bodyPc))
                splitPc (Int.ofNat afterPc)
            else
              rPatchY (rPatchX c4 splitPc (Int.ofNat afterPc))
                splitPc (Int.ofNat bodyPc)
        | some maximum' =>
            rCompileOptional c1 child (maximum' - minimum) greedy
    | .bol => (rEmit c rOpBol 0 0 0 0).2
    | .eol => (rEmit c rOpEol 0 0 0 0).2
    | .wordBoundary => (rEmit c rOpWordBoundary 0 0 0 0).2
    | .noWordBoundary => (rEmit c rOpNoWordBoundary 0 0 0 0).2

  /-- Sequential compilation of a node list (`concat`). -/
  def rCompileList (c : RCompiler) : List RNode → RCompiler
    | [] => c
    | x :: xs => rCompileList (rCompileNode c x) xs

  /-- Alternation compilation (`regexcap_compile_node`, ALT branch). -/
  def rCompileAlt (c : RCompiler) : List RNode → RCompiler
    | [] => c
    | [b] => rCompileNode c b
    | b :: rest =>
        let splitPc := c.insts.length
        let c1 := (rEmit c rOpSplit 0 0 0 0).2
        let bodyPc := c1.insts.length
        let c2 := rPatchX c1 splitPc (Int.ofNat bodyPc)
        let c3 := rCompileNode c2 b
        let jmpPc := c3.insts.length
        let c4 := (rEmit c3 rOpJmp 0 0 0 0).2
        let c5 := rPatchY c4 splitPc (Int.ofNat c4.insts.length)
        let c6 := rCompileAlt c5 rest
        rPatchX c6 jmpPc (Int.ofNat c6.insts.length)

  /-- Minimum-copy prefix of a repeat (`while copies < minimum`). -/
  def rCompileRepeatCopies (c : RCompiler) (child : RNode) : Nat → RCompiler
    | 0 => c
    | n + 1 => rCompileRepeatCopies (rCompileNode c child) child n

  /-- Bounded optional copies of a repeat (`while optionals > 0`). -/
  def rCompileOptional (c : RCompiler) (child : RNode) :
      Nat → Bool → RCompiler
    | 0, _ => c
    | k + 1, greedy =>
        let splitPc := c.insts.length
        let c1 := (rEmit c rOpSplit 0 0 0 0).2
        let bodyPc := c1.insts.length
        let c2 := rCompileNode c1 child
        let afterPc := c2.insts.length
        let c3 :=
          if greedy then
            rPatchY (rPatchX c2 splitPc (Int.ofNat bodyPc))
              splitPc (Int.ofNat afterPc)
          else
            rPatchY (rPatchX c2 splitPc (Int.ofNat afterPc))
              splitPc (Int.ofNat bodyPc)
        rCompileOptional c3 child k greedy
end

/-- `regexcap_compile_prog` (`regexcap.x:419-431`), with the parsed root and
    group count supplied (the parser itself is abstracted). -/
def rCompileProg (root : RNode) (numGroups : Nat) : RProg :=
  let c0 : RCompiler := ⟨[], numGroups⟩
  let c1 := (rEmit c0 rOpSaveStart 0 0 0 0).2
  let c2 := rCompileNode c1 root
  let c3 := (rEmit c2 rOpSaveEnd 0 0 0 0).2
  let c4 := (rEmit c3 rOpMatch 0 0 0 0).2
  { insts := c4.insts, start := 0, numGroups := numGroups }

structure RResult where
  endPos : Int
  caps : List Int
  deriving DecidableEq

/-- Word character predicate (`regexcap_word_char`, `regexcap.x:95-100`). -/
def rWordChar (code : Nat) : Bool :=
  decide (48 ≤ code ∧ code ≤ 57) || decide (65 ≤ code ∧ code ≤ 90) ||
  decide (97 ≤ code ∧ code ≤ 122) || decide (code = 95)

def rSetAt (l : List Int) (idx : Nat) (v : Int) : List Int :=
  match l, idx with
  | [], _ => []
  | _ :: xs, 0 => v :: xs
  | x :: xs, k + 1 => x :: rSetAt xs k v

/-- `regexcap_exec_pc` SAVE update (`regexcap.x:474-482`): update the capture
    slot only when `0 ≤ slot < caps.length`. -/
def rSaveCaps (caps : List Int) (slot : Int) (pos : Int) : List Int :=
  if 0 ≤ slot ∧ slot.toNat < caps.length then
    rSetAt caps slot.toNat pos
  else caps

/-- Word-boundary test (`regexcap.x:486-495`). -/
def rBoundary (text : List Nat) (pos : Int) : Bool :=
  let before :=
    if 0 < pos then rWordChar (text.getD (pos.toNat - 1) 0) else false
  let after :=
    if 0 ≤ pos ∧ pos.toNat < text.length then
      rWordChar (text.getD pos.toNat 0)
    else false
  before != after

/-- Step-bounded version of `regexcap_exec_pc` (`regexcap.x:443-501`); `fuel`
    is the remaining step budget (source caps at `2000000`). -/
def rExecPc (setMatches : Nat → Nat → Bool) (prog : RProg) (text : List Nat) :
    Nat → Int → Int → List Int → Option RResult
  | 0, _, _, _ => none
  | fuel + 1, pc, pos, caps =>
      if pc < 0 ∨ pc.toNat ≥ prog.insts.length then none
      else
        let inst := prog.insts.getD pc.toNat rDefaultInst
        match inst.op with
        | 0 =>
            if 0 ≤ pos ∧ pos.toNat < text.length ∧
                setMatches inst.setId (text.getD pos.toNat 0) then
              rExecPc setMatches prog text fuel (pc + 1) (pos + 1) caps
            else none
        | 1 =>
            match rExecPc setMatches prog text fuel inst.x pos caps with
            | some r => some r
            | none => rExecPc setMatches prog text fuel inst.y pos caps
        | 2 => rExecPc setMatches prog text fuel inst.x pos caps
        | 3 =>
            let slot := inst.arg * 2
            rExecPc setMatches prog text fuel (pc + 1) pos
              (rSaveCaps caps slot pos)
        | 4 =>
            let slot := inst.arg * 2 + 1
            rExecPc setMatches prog text fuel (pc + 1) pos
              (rSaveCaps caps slot pos)
        | 5 =>
            if pos = 0 then
              rExecPc setMatches prog text fuel (pc + 1) pos caps
            else none
        | 6 =>
            if pos = (text.length : Int) then
              rExecPc setMatches prog text fuel (pc + 1) pos caps
            else none
        | 7 => some { endPos := pos, caps := caps }
        | 8 =>
            if rBoundary text pos then
              rExecPc setMatches prog text fuel (pc + 1) pos caps
            else none
        | 9 =>
            if !rBoundary text pos then
              rExecPc setMatches prog text fuel (pc + 1) pos caps
            else none
        | _ => none

def rInitialCaps (numGroups : Nat) : List Int :=
  List.replicate (numGroups * 2) (-1)

/-- `regexcap_find_from_prog` position-scanning loop (`regexcap.x:503-522`). -/
def rFindLoop (tryAt : Nat → Option RResult) :
    Nat → Nat → Nat → Option RResult
  | _, _, 0 => none
  | s, limit, fuel + 1 =>
      if s > limit then none
      else
        match tryAt s with
        | some r => some r
        | none => rFindLoop tryAt (s + 1) limit fuel

/-- Source step cap (`2000000` calls in `regexcap_exec_pc`). -/
def rExecBudget : Nat := 2000000

/-- `regexcap_find_from_prog` (`regexcap.x:503-522`) with each start position
    given a fresh budget and fresh initial capture slots. -/
def rFindFromProg (setMatches : Nat → Nat → Bool) (prog : RProg)
    (text : List Nat) (start : Int) : Option RResult :=
  let s0 : Nat := if start < 0 then 0 else start.toNat
  rFindLoop
    (fun k =>
      rExecPc setMatches prog text rExecBudget prog.start
        (Int.ofNat k) (rInitialCaps prog.numGroups))
    s0 text.length (text.length + 1)

theorem regexcap_emit_spec (c : RCompiler) (op setId : Nat)
    (x y arg : Int) :
    (rEmit c op setId x y arg).1 = c.insts.length ∧
    (rEmit c op setId x y arg).2.insts =
      c.insts ++ [{ op := op, setId := setId, x := x, y := y, arg := arg }] ∧
    (rEmit c op setId x y arg).2.insts.length = c.insts.length + 1 ∧
    (rEmit c op setId x y arg).2.numGroups = c.numGroups := by
  refine ⟨rfl, rfl, ?_, rfl⟩
  simp [rEmit]

theorem regexcap_patch_spec (c : RCompiler) (index : Nat) (value : Int)
    (h : index < c.insts.length) :
    (rPatchX c index value).insts.length = c.insts.length ∧
    (rPatchX c index value).numGroups = c.numGroups ∧
    (rPatchY c index value).insts.length = c.insts.length ∧
    (rPatchY c index value).numGroups = c.numGroups ∧
    ((rPatchX c index value).insts.getD index rDefaultInst).x = value ∧
    ((rPatchY c index value).insts.getD index rDefaultInst).y = value := by
  have hlen : ∀ (l : List RInst) (k : Nat) (f : RInst → RInst),
      (rUpdInst l k f).length = l.length := by
    intro l
    induction l with
    | nil =>
        intro k f
        cases k <;> rfl
    | cons i is ih =>
        intro k f
        cases k with
        | zero => rfl
        | succ k =>
            simp only [rUpdInst, List.length_cons]
            rw [ih]
  have hget : ∀ (l : List RInst) (k : Nat) (f : RInst → RInst)
      (d : RInst), k < l.length →
      (rUpdInst l k f).getD k d = f (l.getD k d) := by
    intro l
    induction l with
    | nil =>
        intro k f d hk
        simp at hk
    | cons i is ih =>
        intro k f d hk
        cases k with
        | zero => rfl
        | succ k =>
            have hk' : k < is.length := by simpa using hk
            simp only [rUpdInst, List.getD_cons_succ]
            exact ih k f d hk'
  unfold rPatchX rPatchY
  rw [ite_eq_left h]
  rw [ite_eq_left h]
  refine ⟨?_, rfl, ?_, rfl, ?_, ?_⟩
  · simp only [hlen]
  · simp only [hlen]
  · simp only [hget c.insts index _ rDefaultInst h]
  · simp only [hget c.insts index _ rDefaultInst h]

theorem regexcap_compile_node_atoms (c : RCompiler) (s : Nat) :
    rCompileNode c .empty = c ∧
    (rCompileNode c (.set s)).insts =
      c.insts ++ [{ op := rOpChar, setId := s, x := 0, y := 0, arg := 0 }] ∧
    (rCompileNode c (.set s)).numGroups = c.numGroups ∧
    (rCompileNode c .bol).insts =
      c.insts ++ [{ op := rOpBol, setId := 0, x := 0, y := 0, arg := 0 }] ∧
    (rCompileNode c .eol).insts =
      c.insts ++ [{ op := rOpEol, setId := 0, x := 0, y := 0, arg := 0 }] ∧
    (rCompileNode c .wordBoundary).insts =
      c.insts ++ [{ op := rOpWordBoundary, setId := 0, x := 0, y := 0, arg := 0 }] ∧
    (rCompileNode c .noWordBoundary).insts =
      c.insts ++ [{ op := rOpNoWordBoundary, setId := 0, x := 0, y := 0, arg := 0 }] := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_⟩ <;> simp [rCompileNode, rEmit]

theorem regexcap_compile_prog_tail (root : RNode) (numGroups : Nat) :
    (rCompileProg root numGroups).start = 0 ∧
    (rCompileProg root numGroups).numGroups = numGroups ∧
    2 ≤ (rCompileProg root numGroups).insts.length ∧
    (rCompileProg root numGroups).insts.getLast? =
      some { op := rOpMatch, setId := 0, x := 0, y := 0, arg := 0 } ∧
    (rCompileProg root numGroups).insts.dropLast.getLast? =
      some { op := rOpSaveEnd, setId := 0, x := 0, y := 0, arg := 0 } := by
  unfold rCompileProg
  simp only [rEmit]
  refine ⟨?_, ?_, ?_, ?_, ?_⟩
  · simp
  · simp
  · simp
  · simp [List.getLast?_append]
  · simp [List.getLast?_append]

/-- Instruction lookup used by `regexcap_exec_pc`. -/
def rInstAt (prog : RProg) (pc : Int) : RInst :=
  prog.insts.getD pc.toNat rDefaultInst

theorem regexcap_exec_zero_fuel (setMatches : Nat → Nat → Bool)
    (prog : RProg) (text : List Nat) (pc pos : Int) (caps : List Int) :
    rExecPc setMatches prog text 0 pc pos caps = none := rfl

theorem regexcap_exec_oob (setMatches : Nat → Nat → Bool)
    (prog : RProg) (text : List Nat) (fuel : Nat) (pc pos : Int)
    (caps : List Int)
    (h : pc < 0 ∨ pc.toNat ≥ prog.insts.length) :
    rExecPc setMatches prog text (fuel + 1) pc pos caps = none := by
  unfold rExecPc
  rw [ite_eq_left h]

theorem regexcap_exec_match (setMatches : Nat → Nat → Bool)
    (prog : RProg) (text : List Nat) (fuel : Nat) (pc pos : Int)
    (caps : List Int)
    (hpc0 : 0 ≤ pc) (hpc : pc.toNat < prog.insts.length)
    (hop : (rInstAt prog pc).op = rOpMatch) :
    rExecPc setMatches prog text (fuel + 1) pc pos caps =
      some { endPos := pos, caps := caps } := by
  have hnot : ¬ (pc < 0 ∨ pc.toNat ≥ prog.insts.length) := by omega
  rw [rExecPc.eq_2]
  rw [ite_eq_right hnot]
  dsimp only
  unfold rInstAt at hop
  rw [hop]
  rw [show rOpMatch = 7 from rfl]
  rfl

theorem regexcap_exec_char (setMatches : Nat → Nat → Bool)
    (prog : RProg) (text : List Nat) (fuel : Nat) (pc pos : Int)
    (caps : List Int)
    (hpc0 : 0 ≤ pc) (hpc : pc.toNat < prog.insts.length)
    (hop : (rInstAt prog pc).op = rOpChar) :
    ((0 ≤ pos ∧ pos.toNat < text.length ∧
        setMatches (rInstAt prog pc).setId (text.getD pos.toNat 0) = true) →
      rExecPc setMatches prog text (fuel + 1) pc pos caps =
        rExecPc setMatches prog text fuel (pc + 1) (pos + 1) caps) ∧
    (¬ (0 ≤ pos ∧ pos.toNat < text.length ∧
        setMatches (rInstAt prog pc).setId (text.getD pos.toNat 0) = true) →
      rExecPc setMatches prog text (fuel + 1) pc pos caps = none) := by
  have hnot : ¬ (pc < 0 ∨ pc.toNat ≥ prog.insts.length) := by omega
  constructor
  · intro hcond
    rw [rExecPc.eq_2]
    rw [ite_eq_right hnot]
    dsimp only
    unfold rInstAt at hop hcond
    rw [hop]
    rw [show rOpChar = 0 from rfl]
    rw [ite_eq_left hcond]
    rfl
  · intro hcond
    rw [rExecPc.eq_2]
    rw [ite_eq_right hnot]
    dsimp only
    unfold rInstAt at hop hcond
    rw [hop]
    rw [show rOpChar = 0 from rfl]
    rw [ite_eq_right hcond]
    rfl

theorem regexcap_exec_jmp_split (setMatches : Nat → Nat → Bool)
    (prog : RProg) (text : List Nat) (fuel : Nat) (pc pos : Int)
    (caps : List Int)
    (hpc0 : 0 ≤ pc) (hpc : pc.toNat < prog.insts.length) :
    ((rInstAt prog pc).op = rOpJmp →
      rExecPc setMatches prog text (fuel + 1) pc pos caps =
        rExecPc setMatches prog text fuel (rInstAt prog pc).x pos caps) ∧
    ((rInstAt prog pc).op = rOpSplit →
      rExecPc setMatches prog text (fuel + 1) pc pos caps =
        (match rExecPc setMatches prog text fuel (rInstAt prog pc).x pos caps with
         | some r => some r
         | none => rExecPc setMatches prog text fuel (rInstAt prog pc).y pos caps)) := by
  have hnot : ¬ (pc < 0 ∨ pc.toNat ≥ prog.insts.length) := by omega
  constructor
  · intro hop
    rw [rExecPc.eq_2]
    rw [ite_eq_right hnot]
    dsimp only
    unfold rInstAt at hop ⊢
    rw [hop]
    rw [show rOpJmp = 2 from rfl]
    rfl
  · intro hop
    rw [rExecPc.eq_2]
    rw [ite_eq_right hnot]
    dsimp only
    unfold rInstAt at hop ⊢
    rw [hop]
    rw [show rOpSplit = 1 from rfl]
    rfl

theorem regexcap_exec_anchors (setMatches : Nat → Nat → Bool)
    (prog : RProg) (text : List Nat) (fuel : Nat) (pc pos : Int)
    (caps : List Int)
    (hpc0 : 0 ≤ pc) (hpc : pc.toNat < prog.insts.length) :
    ((rInstAt prog pc).op = rOpBol →
      (pos = 0 →
        rExecPc setMatches prog text (fuel + 1) pc pos caps =
          rExecPc setMatches prog text fuel (pc + 1) pos caps) ∧
      (pos ≠ 0 → rExecPc setMatches prog text (fuel + 1) pc pos caps = none)) ∧
    ((rInstAt prog pc).op = rOpEol →
      (pos = (text.length : Int) →
        rExecPc setMatches prog text (fuel + 1) pc pos caps =
          rExecPc setMatches prog text fuel (pc + 1) pos caps) ∧
      (pos ≠ (text.length : Int) →
        rExecPc setMatches prog text (fuel + 1) pc pos caps = none)) := by
  have hnot : ¬ (pc < 0 ∨ pc.toNat ≥ prog.insts.length) := by omega
  constructor
  · intro hop
    constructor
    · intro hpos
      rw [rExecPc.eq_2]
      rw [ite_eq_right hnot]
      dsimp only
      unfold rInstAt at hop
      rw [hop]
      rw [show rOpBol = 5 from rfl]
      rw [ite_eq_left hpos]
      rfl
    · intro hpos
      rw [rExecPc.eq_2]
      rw [ite_eq_right hnot]
      dsimp only
      unfold rInstAt at hop
      rw [hop]
      rw [show rOpBol = 5 from rfl]
      rw [ite_eq_right hpos]
      rfl
  · intro hop
    constructor
    · intro hpos
      rw [rExecPc.eq_2]
      rw [ite_eq_right hnot]
      dsimp only
      unfold rInstAt at hop
      rw [hop]
      rw [show rOpEol = 6 from rfl]
      rw [ite_eq_left hpos]
      rfl
    · intro hpos
      rw [rExecPc.eq_2]
      rw [ite_eq_right hnot]
      dsimp only
      unfold rInstAt at hop
      rw [hop]
      rw [show rOpEol = 6 from rfl]
      rw [ite_eq_right hpos]
      rfl

theorem regexcap_save_caps_length (caps : List Int) (slot pos : Int) :
    (rSaveCaps caps slot pos).length = caps.length := by
  have hset : ∀ (l : List Int) (idx : Nat) (v : Int),
      (rSetAt l idx v).length = l.length := by
    intro l
    induction l with
    | nil =>
        intro idx v
        cases idx <;> rfl
    | cons x xs ih =>
        intro idx v
        cases idx with
        | zero => rfl
        | succ k =>
            simp only [rSetAt, List.length_cons]
            rw [ih]
  unfold rSaveCaps
  by_cases h : 0 ≤ slot ∧ slot.toNat < caps.length
  · rw [ite_eq_left h]
    exact hset caps slot.toNat pos
  · rw [ite_eq_right h]

theorem regexcap_exec_save (setMatches : Nat → Nat → Bool)
    (prog : RProg) (text : List Nat) (fuel : Nat) (pc pos : Int)
    (caps : List Int)
    (hpc0 : 0 ≤ pc) (hpc : pc.toNat < prog.insts.length) :
    ((rInstAt prog pc).op = rOpSaveStart →
      rExecPc setMatches prog text (fuel + 1) pc pos caps =
        rExecPc setMatches prog text fuel (pc + 1) pos
          (rSaveCaps caps ((rInstAt prog pc).arg * 2) pos) ∧
      (rSaveCaps caps ((rInstAt prog pc).arg * 2) pos).length = caps.length) ∧
    ((rInstAt prog pc).op = rOpSaveEnd →
      rExecPc setMatches prog text (fuel + 1) pc pos caps =
        rExecPc setMatches prog text fuel (pc + 1) pos
          (rSaveCaps caps ((rInstAt prog pc).arg * 2 + 1) pos) ∧
      (rSaveCaps caps ((rInstAt prog pc).arg * 2 + 1) pos).length = caps.length) := by
  have hnot : ¬ (pc < 0 ∨ pc.toNat ≥ prog.insts.length) := by omega
  constructor
  · intro hop
    refine ⟨?_, regexcap_save_caps_length caps _ pos⟩
    rw [rExecPc.eq_2]
    rw [ite_eq_right hnot]
    dsimp only
    unfold rInstAt at hop ⊢
    rw [hop]
    rw [show rOpSaveStart = 3 from rfl]
    rfl
  · intro hop
    refine ⟨?_, regexcap_save_caps_length caps _ pos⟩
    rw [rExecPc.eq_2]
    rw [ite_eq_right hnot]
    dsimp only
    unfold rInstAt at hop ⊢
    rw [hop]
    rw [show rOpSaveEnd = 4 from rfl]
    rfl

theorem regexcap_find_loop_some_spec (tryAt : Nat → Option RResult) :
    ∀ (fuel s limit : Nat) (r : RResult),
      rFindLoop tryAt s limit fuel = some r →
      s ≤ limit ∧ ∃ k, s ≤ k ∧ k ≤ limit ∧ tryAt k = some r := by
  intro fuel
  induction fuel with
  | zero =>
      intro s limit r h
      simp [rFindLoop] at h
  | succ fuel ih =>
      intro s limit r h
      rw [rFindLoop.eq_2] at h
      by_cases hs : s > limit
      · rw [ite_eq_left hs] at h
        cases h
      · rw [ite_eq_right hs] at h
        cases ht : tryAt s with
        | some r' =>
            rw [ht] at h
            injection h with hr
            subst hr
            exact ⟨by omega, s, by omega, by omega, ht⟩
        | none =>
            rw [ht] at h
            have ih' := ih (s + 1) limit r h
            rcases ih' with ⟨hsle, k, hsk, hkl, hk⟩
            have hne : k ≠ s := by
              intro hks
              subst hks
              rw [ht] at hk
              cases hk
            exact ⟨by omega, k, by omega, hkl, hk⟩

theorem regexcap_find_from_prog_sound (setMatches : Nat → Nat → Bool)
    (prog : RProg) (text : List Nat) (start : Int) (r : RResult)
    (h : rFindFromProg setMatches prog text start = some r) :
    (if start < 0 then 0 else start.toNat) ≤ text.length ∧
    ∃ k, (if start < 0 then 0 else start.toNat) ≤ k ∧
      k ≤ text.length ∧
      rExecPc setMatches prog text rExecBudget prog.start
        (Int.ofNat k) (rInitialCaps prog.numGroups) = some r := by
  unfold rFindFromProg at h
  dsimp only at h
  exact regexcap_find_loop_some_spec _ (text.length + 1) _ _ r h

/-! =========================================================================
    5. `stdlib/core/lang/doccomment.x` — Markdown/HTML printer layout and
        printer callback dispatch (helpers/parsing/escaping are covered by
        StdlibCompatLang; this pass targets the unmodelled printer surface)
    ========================================================================= -/

structure DocItemM where
  number : Str
  content : Str
  deriving DecidableEq

structure DocListM where
  items : List DocItemM
  deriving DecidableEq

/-- Printer-facing projection of source `Doc`: printers read paragraphs,
    headings, codes and lists only (links/link_urls/text are ignored by the
    three printers). -/
structure DocM where
  paragraphs : List Str
  headings : List Str
  codes : List Str
  lists : List DocListM
  deriving DecidableEq

/-- `doccomment_items_text` (`doccomment.x:299-313`). -/
def docItemTextM (it : DocItemM) : Str :=
  if it.number.length > 0 then it.number ++ [32] ++ it.content
  else cs "- " ++ it.content

def docItemsTextM : List DocItemM → Str
  | [] => []
  | it :: rest =>
      match rest with
      | [] => docItemTextM it
      | _ => docItemTextM it ++ cs "\n" ++ docItemsTextM rest

/-- Markdown printer paragraph loop (`doccomment.x:315-346`). -/
def mdParagraphs (out : Str) : List Str → Str
  | [] => out
  | p :: ps =>
      let out1 := out ++ (if out.length > 0 then cs "\n" else []) ++ p
      mdParagraphs out1 ps

def mdHeadings (out : Str) : List Str → Str
  | [] => out
  | h :: hs => mdHeadings (out ++ cs "\n# " ++ h ++ cs "\n") hs

def mdCodes (out : Str) : List Str → Str
  | [] => out
  | c :: cs' => mdCodes (out ++ cs "\n```\n" ++ c ++ cs "\n```\n") cs'

def mdLists (out : Str) : List DocListM → Str
  | [] => out
  | l :: ls => mdLists (out ++ cs "\n" ++ docItemsTextM l.items ++ cs "\n") ls

/-- `doccomment_print_markdown` (`doccomment.x:315-346`). -/
def docPrintMarkdownM (doc : DocM) : Str :=
  mdLists (mdCodes (mdHeadings (mdParagraphs [] doc.paragraphs) doc.headings)
    doc.codes) doc.lists

/-- HTML printer loops (`doccomment.x:348-387`), parameterised by the escape
    and heading-id callbacks (covered by `StdlibCompatLang`). -/
def htmlParagraphs (esc : Str → Str) (out : Str) : List Str → Str
  | [] => out
  | p :: ps => htmlParagraphs esc (out ++ cs "<p>" ++ esc p ++ cs "\n") ps

def htmlHeadings (esc hid : Str → Str) (out : Str) : List Str → Str
  | [] => out
  | h :: hs =>
      htmlHeadings esc hid
        (out ++ cs "<h3 id=\"" ++ hid h ++ cs "\">" ++ esc h ++ cs "</h3>\n") hs

def htmlCodes (esc : Str → Str) (out : Str) : List Str → Str
  | [] => out
  | c :: cs' => htmlCodes esc (out ++ cs "<pre>" ++ esc c ++ cs "</pre>\n") cs'

def htmlListItems (esc : Str → Str) (out : Str) : List DocItemM → Str
  | [] => out
  | it :: rest => htmlListItems esc (out ++ cs "<li>" ++ esc it.content ++ cs "\n") rest

def htmlLists (esc : Str → Str) (out : Str) : List DocListM → Str
  | [] => out
  | l :: ls =>
      let out1 := htmlListItems esc (out ++ cs "<ul>\n") l.items ++ cs "</ul>\n"
      htmlLists esc out1 ls

/-- `doccomment_print_html` (`doccomment.x:348-387`). -/
def docPrintHtmlWith (esc hid : Str → Str) (doc : DocM) : Str :=
  htmlLists esc
    (htmlCodes esc
      (htmlHeadings esc hid
        (htmlParagraphs esc [] doc.paragraphs) doc.headings)
      doc.codes)
    doc.lists

structure DocLinkNodeM where
  importPath : Str
  recv : Str
  name : Str
  deriving DecidableEq

structure DocPrinterM where
  headingLevel : Int
  headingId : Str → Str
  docLinkUrl : DocLinkNodeM → Str
  docLinkBaseUrl : Str
  textPrefix : Str
  textCodePrefix : Str
  textWidth : Int

/-- `doccomment_new_printer` (`doccomment.x:478-487`), with the two default
    callbacks supplied as parameters. -/
def docNewPrinter (defaultHeadingId : Str → Str)
    (defaultDocLinkUrl : DocLinkNodeM → Str) : DocPrinterM :=
  { headingLevel := 0,
    headingId := defaultHeadingId,
    docLinkUrl := defaultDocLinkUrl,
    docLinkBaseUrl := [],
    textPrefix := [],
    textCodePrefix := [],
    textWidth := 0 }

/-- `doccomment_printer_heading_id` (`doccomment.x:497-499`). -/
def docPrinterHeadingId (p : DocPrinterM) (text : Str) : Str :=
  p.headingId text

/-- `doccomment_printer_link_url` (`doccomment.x:501-506`) with the default
    link-URL callback (`doccomment_doc_link_default_url`) supplied as a
    parameter. -/
def docPrinterLinkUrl (defaultUrl : DocLinkNodeM → Str → Str)
    (p : DocPrinterM) (link : DocLinkNodeM) : Str :=
  if p.docLinkBaseUrl.length > 0 then
    defaultUrl link p.docLinkBaseUrl
  else p.docLinkUrl link

theorem doccomment_print_markdown_layout (a b h c : Str)
    (it : DocItemM) :
    docPrintMarkdownM ⟨[], [], [], []⟩ = [] ∧
    docPrintMarkdownM ⟨[a], [], [], []⟩ = a ∧
    docPrintMarkdownM ⟨[a, b], [], [], []⟩ =
      a ++ (if a.length > 0 then cs "\n" else []) ++ b ∧
    docPrintMarkdownM ⟨[], [h], [c], [⟨[it]⟩]⟩ =
      cs "\n# " ++ h ++ cs "\n" ++ cs "\n```\n" ++ c ++ cs "\n```\n" ++
        cs "\n" ++ docItemTextM it ++ cs "\n" := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · rfl
  · rfl
  · simp [docPrintMarkdownM, mdParagraphs, mdHeadings, mdCodes, mdLists]
  · simp [docPrintMarkdownM, mdParagraphs, mdHeadings, mdCodes, mdLists,
      docItemsTextM, docItemTextM]

theorem doccomment_print_html_sections (esc hid : Str → Str) (p q h c : Str) :
    docPrintHtmlWith esc hid ⟨[], [], [], []⟩ = [] ∧
    docPrintHtmlWith esc hid ⟨[p], [], [], []⟩ =
      cs "<p>" ++ esc p ++ cs "\n" ∧
    docPrintHtmlWith esc hid ⟨[p, q], [], [], []⟩ =
      cs "<p>" ++ esc p ++ cs "\n" ++ cs "<p>" ++ esc q ++ cs "\n" ∧
    docPrintHtmlWith esc hid ⟨[], [h], [], []⟩ =
      cs "<h3 id=\"" ++ hid h ++ cs "\">" ++ esc h ++ cs "</h3>\n" ∧
    docPrintHtmlWith esc hid ⟨[], [], [c], []⟩ =
      cs "<pre>" ++ esc c ++ cs "</pre>\n" := by
  refine ⟨?_, ?_, ?_, ?_, ?_⟩ <;>
    simp [docPrintHtmlWith, htmlParagraphs, htmlHeadings, htmlCodes, htmlLists]

theorem doccomment_print_html_lists (esc : Str → Str)
    (it1 it2 : DocItemM) :
    docPrintHtmlWith esc (fun x => x) ⟨[], [], [], [⟨[]⟩]⟩ =
      cs "<ul>\n" ++ cs "</ul>\n" ∧
    docPrintHtmlWith esc (fun x => x) ⟨[], [], [], [⟨[it1, it2]⟩]⟩ =
      cs "<ul>\n" ++ cs "<li>" ++ esc it1.content ++ cs "\n" ++
        cs "<li>" ++ esc it2.content ++ cs "\n" ++ cs "</ul>\n" := by
  refine ⟨?_, ?_⟩ <;>
    simp [docPrintHtmlWith, htmlParagraphs, htmlHeadings, htmlCodes, htmlLists,
      htmlListItems]

theorem doccomment_printer_callback_dispatch
    (defaultHeadingId : Str → Str) (defaultDocLinkUrl : DocLinkNodeM → Str)
    (defaultUrl : DocLinkNodeM → Str → Str)
    (p : DocPrinterM) (text : Str) (link : DocLinkNodeM) :
    (docNewPrinter defaultHeadingId defaultDocLinkUrl).headingLevel = 0 ∧
    (docNewPrinter defaultHeadingId defaultDocLinkUrl).headingId =
      defaultHeadingId ∧
    (docNewPrinter defaultHeadingId defaultDocLinkUrl).docLinkUrl =
      defaultDocLinkUrl ∧
    (docNewPrinter defaultHeadingId defaultDocLinkUrl).docLinkBaseUrl = [] ∧
    (docNewPrinter defaultHeadingId defaultDocLinkUrl).textPrefix = [] ∧
    (docNewPrinter defaultHeadingId defaultDocLinkUrl).textCodePrefix = [] ∧
    (docNewPrinter defaultHeadingId defaultDocLinkUrl).textWidth = 0 ∧
    docPrinterHeadingId p text = p.headingId text ∧
    (p.docLinkBaseUrl.length > 0 →
      docPrinterLinkUrl defaultUrl p link = defaultUrl link p.docLinkBaseUrl) ∧
    (p.docLinkBaseUrl.length = 0 →
      docPrinterLinkUrl defaultUrl p link = p.docLinkUrl link) := by
  refine ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, ?_, ?_⟩
  · intro hbase
    unfold docPrinterLinkUrl
    rw [ite_eq_left hbase]
  · intro hempty
    unfold docPrinterLinkUrl
    have hnot : ¬ (p.docLinkBaseUrl.length > 0) := by omega
    rw [ite_eq_right hnot]
