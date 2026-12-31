(* Abstract syntax tree for the X language (from-scratch draft 0.1). *)

type pos = { line : int; col : int }

exception Error of pos * string

let error pos message = raise (Error (pos, message))

type typ =
  | TBasic of string                       (* integer, float, boolean, character, string, unit *)
  | TNamed of string * typ list            (* user type or generic user type *)
  | TList of typ
  | TArray of typ * int
  | TMap of typ * typ
  | TTuple of typ list
  | TUnion of typ list
  | TFunc of typ list * typ
  | TChannel of typ * string option        (* optional direction: send / receive *)
  | TInfer

let basic_types = [ "integer"; "float"; "boolean"; "character"; "string"; "unit" ]

(* A `where` constraint: `where T: Bound`.  The parser records every
   constraint so that declaration validation can check that the constrained
   name is a declared type parameter.  Constraints are not yet solved; the
   compiler keeps the language's dynamic fallback for generic bodies. *)
type where_constraint = { wc_param : string; wc_bound : typ; wc_pos : pos }

let rec string_of_type = function
  | TBasic s -> s
  | TNamed (name, []) -> name
  | TNamed (name, args) -> name ^ "<" ^ String.concat ", " (List.map string_of_type args) ^ ">"
  | TList t -> "[" ^ string_of_type t ^ "]"
  | TArray (t, n) -> "[" ^ string_of_type t ^ "; " ^ string_of_int n ^ "]"
  | TMap (k, v) -> "{" ^ string_of_type k ^ ": " ^ string_of_type v ^ "}"
  | TTuple ts -> "(" ^ String.concat ", " (List.map string_of_type ts) ^ ")"
  | TUnion ts -> String.concat " | " (List.map string_of_type ts)
  | TFunc (args, ret) ->
      "function(" ^ String.concat ", " (List.map string_of_type args)
      ^ (match ret with TBasic "unit" -> "" | r -> " -> " ^ string_of_type r) ^ ")"
  | TChannel (t, Some dir) -> "Channel<" ^ dir ^ ": " ^ string_of_type t ^ ">"
  | TChannel (t, None) -> "Channel<" ^ string_of_type t ^ ">"
  | TInfer -> "_"

type literal =
  | LInt of int64
  | LFloat of float
  | LBool of bool
  | LChar of int
  | LString of string_frag list
  | LRawString of string
  | LNone

and string_frag =
  | SLit of string
  | SInterp of expr

and arg = { arg_name : string option; arg_value : expr }

and expr = { edesc : expr_desc; epos : pos }

and expr_desc =
  | ELit of literal
  | EUnit
  | EVar of string
  | ESelf
  | EUnary of string * expr
  | EBinary of string * expr * expr
  | ERange of expr * expr * bool            (* true = through (inclusive), false = until *)
  | EIs of expr * typ
  | EAs of expr * typ
  | ECall of expr * arg list
  | EMethodCall of expr * string * arg list
  | EMember of expr * string
  | EIndex of expr * expr
  | ESlice of expr * slice_start * slice_stop
  | EList of expr list
  | EMap of (expr * expr) list
  | ETuple of expr list
  | EAnonFunc of func_decl
  | EChannelNew of typ * string option
  | EInlineAsm of inline_asm

and slice_start =
  | StartOmitted
  | StartFrom of expr

and slice_stop =
  | StopOmitted
  | StopUntil of expr
  | StopThrough of expr

and pattern =
  | PWild
  | PLit of literal
  | PVar of string
  | PQual of string list * pat_arg list option
  | PType of typ * string option
  | PTuple of pattern list

and pat_arg = { pat_name : string option; pat_value : pattern }

and asm_operand = { ao_constraint : string; ao_expr : expr; ao_pos : pos }

and inline_asm = {
  ia_template : string;
  ia_outputs : asm_operand list;
  ia_inputs : asm_operand list;
  ia_clobbers : string list;
  ia_naked : bool;
  ia_pos : pos;
}

and block = stmt list

and stmt = { sdesc : stmt_desc; spos : pos }

and stmt_desc =
  | SLet of { mutable_ : bool; binding : binding; ty : typ option; value : expr }
  | SAssign of { target : expr; op : string; value : expr }
  | SIf of { cond : expr; then_block : block; else_block : block option }
  | SWhile of { cond : expr; body : block }
  | SLoop of block
  | SLabeled of string * stmt
  | SFor of { bindings : string list; iterable : expr; body : block }
  | SWhen of { subject : expr; arms : when_arm list }
  | SBreak of string option
  | SContinue of string option
  | SReturn of expr option
  | SThrow of expr
  | STry of { body : block; catches : catch_clause list; finally : block option }
  | SConcurrently of block
  | SWaitAny of wait_clause list
  | SExpr of expr

and binding =
  | BName of string
  | BWild
  | BTuple of binding list

and when_arm =
  { arm_patterns : pattern list; arm_guard : expr option; arm_body : block; arm_pos : pos }

and catch_clause =
  { catch_name : string option; catch_type : typ option; catch_body : block; catch_pos : pos }

and wait_clause =
  { wait_binding : pattern option; wait_expr : expr; wait_body : block; wait_pos : pos }

and param =
  { pname : string; ptype : typ; pdefault : expr option; pmutable : bool; pself : bool; ppos : pos }

and func_decl =
  { fname : string;
    ftype_params : string list;
    fwhere : where_constraint list;
    fparams : param list;
    fret : typ option;
    fbody : block;
    fmethod : bool;
    fexport : bool;
    fnaked : bool;
    fpos : pos;
    fmodule : string option }

and field_decl = { fld_name : string; fld_type : typ; fld_pos : pos }

and variant_decl = { var_name : string; var_fields : field_decl list; var_pos : pos }

and record_decl =
  { rec_name : string; rec_type_params : string list;
    rec_where : where_constraint list; rec_fields : field_decl list;
    rec_methods : func_decl list; rec_pos : pos; rec_export : bool }

and choice_decl =
  { choice_name : string; choice_type_params : string list;
    choice_where : where_constraint list; choice_variants : variant_decl list;
    choice_pos : pos; choice_export : bool }

and interface_decl =
  { iface_name : string; iface_type_params : string list;
    iface_where : where_constraint list;
    iface_methods : (func_decl * pos) list; iface_pos : pos; iface_export : bool }

and decl =
  | DModule of string * pos
  | DImport of string * string option * pos
  | DFunction of func_decl
  | DRecord of record_decl
  | DChoice of choice_decl
  | DInterface of interface_decl
  | DNewtype of string * string list * typ * pos
  | DAlias of string * string list * typ * pos
  | DConstant of string * typ option * expr * pos
  | DGlobalAsm of string * pos

type program =
  { module_name : string option;
    declarations : decl list;
    module_imports : (string * (string * string) list) list;
    constant_modules : (string * string) list;
    (* Top-level names declared with `export` in this source file.  A module
       with a non-empty export list opts into explicit export visibility:
       every other top-level declaration is private.  Legacy modules with no
       `export` keyword stay auto-public. *)
    decl_exports : string list;
    (* Per loaded module: module name -> exported declaration names.  Only
       modules that used `export` appear here. *)
    module_exports : (string * string list) list;
    (* Per loaded module: module name -> all top-level declaration names. *)
    module_symbols : (string * string list) list }

let rec pattern_names p =
  match p with
  | PWild | PLit _ -> []
  | PQual (_, None) -> []
  | PQual (_, Some args) -> List.concat_map (fun pa -> pattern_names pa.pat_value) args
  | PVar n -> [ n ]
  | PType (_, Some n) -> [ n ]
  | PType (_, None) -> []
  | PTuple ps -> List.concat_map pattern_names ps

