(** Code generation backends (XCA2 section 5.7, ADR-009/013): a capability
    contract over XIR.  Backends consume legalised XIR plus the shared
    ABI only; they never re-derive language semantics.

    Implemented here:
    - C backend (Tier1, the native backend): labels/gotos for CFG in
      DFS emission order, typed scalars, and a small heap runtime in the
      generated preamble (int/float lists, strings, tagged terms for
      constructors/records/tuples). Deterministic output; unsupported
      ops are errors, never silent 0s. Passes all ten Benchmarks Game
      programs in benchmarks/ (see run_benchmarks.py there).
    - LLVM-text backend (Tier1, ADR-013): emits textual LLVM IR; Wasm is
      a *target* of this backend ([wasm32-wasi] triple), not a backend.
      Block arguments become phi nodes.
    - JavaScript backend (Tier2 structured example): CFG is lowered to
      the state-machine dispatch loop of section 5.6.5 ([pc] + [switch]),
      which is semantics-preserving for irreducible graphs.
    - Zig backend (Tier1): emits the same heap runtime in Zig with a
      [pc] dispatch loop.
    - Further registered backends: [x86] (direct ELF64 machine code),
      [python], [rust], [ts], [java], [csharp], [swift] and [erlang].
      Unsupported ops are errors, never silent wrong code. *)

open X_base
open X_xir

type capabilities = {
  tier : int;
  structured_cfg : bool;
  threads : bool;
  simd : string;
  pointer_width : int;
}

type backend_error = string

let backend_names =
  [ "c"; "llvm"; "js"; "zig"; "x86"; "python"; "rust"; "ts"; "java";
    "csharp"; "swift"; "erlang" ]

let capabilities (name : string) (target : X_abi.target) : capabilities option =
  match name with
  | "c" ->
      Some { tier = 1; structured_cfg = false; threads = true; simd = "none";
             pointer_width = target.pointer_width }
  | "llvm" ->
      Some { tier = 1; structured_cfg = false; threads = true; simd = "target";
             pointer_width = target.pointer_width }
  | "js" ->
      Some { tier = 2; structured_cfg = true; threads = false; simd = "none";
             pointer_width = 8 }
  | "zig" ->
      Some { tier = 1; structured_cfg = true; threads = true; simd = "target";
             pointer_width = target.pointer_width }
  | "x86" ->
      Some { tier = 1; structured_cfg = false; threads = true; simd = "sse2";
             pointer_width = 8 }
  | "python" ->
      Some { tier = 2; structured_cfg = true; threads = false; simd = "none";
             pointer_width = 8 }
  | "rust" ->
      Some { tier = 1; structured_cfg = true; threads = true; simd = "target";
             pointer_width = 8 }
  | "ts" ->
      Some { tier = 2; structured_cfg = true; threads = false; simd = "none";
             pointer_width = 8 }
  | "java" ->
      Some { tier = 1; structured_cfg = true; threads = true; simd = "target";
             pointer_width = 8 }
  | "csharp" ->
      Some { tier = 1; structured_cfg = true; threads = true; simd = "target";
             pointer_width = 8 }
  | "swift" ->
      Some { tier = 1; structured_cfg = true; threads = false; simd = "target";
             pointer_width = 8 }
  | "erlang" ->
      Some { tier = 2; structured_cfg = true; threads = true; simd = "none";
             pointer_width = 8 }
  | _ -> None

let legalize (name : string) (m : module_) :
    (module_, backend_error) result =
  if List.mem name backend_names then
    match apply_conversion tier1_target m with
    | Ok m' -> Ok m'
    | Error errs -> Error (String.concat "; " errs)
  else Error ("unknown backend: " ^ name)

let func_ops (m : module_) : operation list =
  List.filter (fun o -> o.op_dialect = "x.core" && o.op_name = "func") m.m_ops

let func_name (op : operation) : string =
  match attr op "name" with Some n -> n | None -> "<anon>"

let func_params (op : operation) : int list =
  match attr op "param_values" with
  | Some s -> parse_int_list s
  | None -> []

let func_region (op : operation) : block list =
  match op.op_regions with [] -> [] | r :: _ -> r.reg_blocks

(** Map from global-op result values to their symbol names. *)
let global_names (m : module_) : (int, string) Hashtbl.t =
  let tbl = Hashtbl.create 17 in
  List.iter
    (fun f ->
      List.iter
        (fun blk ->
          List.iter
            (fun op ->
              if op.op_name = "global" then
                match (op.op_results, attr op "name") with
                | [ v ], Some n -> Hashtbl.replace tbl v n
                | _ -> ())
            blk.blk_ops)
        (func_region f))
    (func_ops m);
  tbl

let callee_name (globals : (int, string) Hashtbl.t) (op : operation) :
    string option =
  match attr op "callee" with
  | Some c -> Some c
  | None -> (
      match op.op_operands with
      | f :: _ -> (
          match Hashtbl.find_opt globals f with
          | Some n -> Some n
          | None -> Some ("v" ^ string_of_int f))
      | [] -> None)

let strip_fn_prefix (n : string) : string =
  if String.starts_with ~prefix:"fn:" n then String.sub n 3 (String.length n - 3)
  else n

let vid (i : int) : string = "v" ^ string_of_int i
let pvid (i : int) : string = "%" ^ string_of_int i

let first_result (op : operation) : int option =
  match op.op_results with [] -> None | v :: _ -> Some v

let mir_op_of (op : operation) (fallback : string) : string =
  match attr op "mir_op" with Some s -> s | None -> fallback

(** {1 C backend} *)

let c_escape (s : string) : string =
  let b = Buffer.create (String.length s + 4) in
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c -> Buffer.add_char b c)
    s;
  Buffer.contents b

let c_binop = function
  | "+" -> "+" | "-" -> "-" | "*" -> "*" | "/" -> "/" | "%" -> "%"
  | "==" -> "==" | "!=" -> "!=" | "<" -> "<" | "<=" -> "<=" | ">" -> ">"
  | ">=" -> ">=" | "&&" -> "&&" | "||" -> "||" | "++" -> "+"
  | other -> other

let rec c_decl_type (ty_str : string) : string =
  if String.contains ty_str ' ' && contains_sub ty_str " -> " then "void*"
  else if String.starts_with ~prefix:"float" ty_str then "double"
  else if ty_str = "string" then "const char*"
  else if String.starts_with ~prefix:"list<" ty_str then
    let inner =
      let len = String.length ty_str in
      if len >= 6 then String.sub ty_str 5 (len - 6) else ""
    in
    if inner = "float" then "XListF*" else "XListI*"
  else if ty_str = "boolean" || ty_str = "integer" || ty_str = "character"
       || ty_str = "unit" || ty_str = "dynamic"
       || String.starts_with ~prefix:"'" ty_str
  then "int64_t"
  else "XTerm*"

and contains_sub (haystack : string) (needle : string) : bool =
  let n = String.length needle and m = String.length haystack in
  let found = ref (n = 0) in
  if n <= m then
    for i = 0 to m - n do
      if String.sub haystack i n = needle then found := true
    done;
  !found

let c_ty_of_list_elem (ty_str : string) : string =
  if String.starts_with ~prefix:"list<" ty_str then begin
    let len = String.length ty_str in
    if len >= 6 then String.sub ty_str 5 (len - 6) else ""
  end else ""

let emit_c_func (globals : (int, string) Hashtbl.t) (fop : operation) :
    (string, backend_error) result =
  let name = func_name fop in
  let params = func_params fop in
  let blocks = func_region fop in
  (* vid -> type string: local_ty attrs authoritative, op ty attrs fill in
     compiler-generated temporaries (constants) *)
  let ty_map : (int, string) Hashtbl.t = Hashtbl.create 63 in
  List.iter
    (fun (k, v) ->
      if String.starts_with ~prefix:"local_ty_" k then
        match int_of_string_opt
                (String.sub k 9 (String.length k - 9)) with
        | Some vid -> Hashtbl.replace ty_map vid v
        | None -> ())
    fop.op_attrs;
  List.iter
    (fun blk ->
      List.iter
        (fun op ->
          match (attr op "ty", op.op_results) with
          | Some t, vid :: _ ->
              if not (Hashtbl.mem ty_map vid) then
                Hashtbl.replace ty_map vid t
          | _ -> ())
        blk.blk_ops)
    blocks;
  let ty_of_vid (v : int) : string =
    match Hashtbl.find_opt ty_map v with Some t -> t | None -> "integer"
  in
  let decl_of (v : int) : string = c_decl_type (ty_of_vid v) in
  let buf = Buffer.create 4096 in
  let err = ref None in
  let fail msg = if !err = None then err := Some msg in
  let ret_ty_str =
    match attr fop "return_ty" with Some t -> t | None -> "integer"
  in
  Buffer.add_string buf
    (Printf.sprintf "%s %s(%s) {\n" (c_decl_type ret_ty_str) name
       (String.concat ", "
          (List.map
             (fun v -> Printf.sprintf "%s %s" (decl_of v) (vid v))
             params)));
  (* hoist phi/block-argument declarations with their proper types *)
  let declared : (int, unit) Hashtbl.t = Hashtbl.create 17 in
  List.iter (fun v -> Hashtbl.replace declared v ()) params;
  List.iter
    (fun blk ->
      List.iter
        (fun v ->
          if not (Hashtbl.mem declared v) then begin
            Hashtbl.replace declared v ();
            Buffer.add_string buf
              (Printf.sprintf "  %s %s = %s;\n" (decl_of v) (vid v)
                 (if decl_of v = "double" then "0.0" else "0"))
          end)
        blk.blk_args)
    blocks;
  let slot_store (base_var : string) (slot : int) (value_ty : string)
      (value_expr : string) : string =
    let slot_expr = Printf.sprintf "%s->slots[%d]" base_var slot in
    if String.starts_with ~prefix:"float" value_ty then
      Printf.sprintf "%s.d = (double)(%s);" slot_expr value_expr
    else if
      value_ty = "string"
      || String.starts_with ~prefix:"list" value_ty
      || not (List.mem value_ty [ "integer"; "boolean"; "character"; "unit" ])
    then Printf.sprintf "%s.p = (void*)(%s);" slot_expr value_expr
    else Printf.sprintf "%s.i = (int64_t)(%s);" slot_expr value_expr
  in
  let slot_load (base_var : string) (slot : int) (dest_ty : string) : string =
    let slot_expr = Printf.sprintf "%s->slots[%d]" base_var slot in
    if String.starts_with ~prefix:"float" dest_ty then
      Printf.sprintf "(double)(%s.d)" slot_expr
    else if dest_ty = "string" then
      Printf.sprintf "(const char*)(%s.p)" slot_expr
    else if String.starts_with ~prefix:"list<" dest_ty then
      if c_ty_of_list_elem dest_ty = "float" then
        Printf.sprintf "(XListF*)(%s.p)" slot_expr
      else Printf.sprintf "(XListI*)(%s.p)" slot_expr
    else if
      List.mem dest_ty [ "integer"; "boolean"; "character"; "unit"; "dynamic" ]
      || String.starts_with ~prefix:"'" dest_ty
    then Printf.sprintf "(int64_t)(%s.i)" slot_expr
    else Printf.sprintf "(XTerm*)(%s.p)" slot_expr
  in
  let rec emit_alloc_like (op : operation) (dst : string) (operands : string list)
      (kind : string) : unit =
    match kind with
    | "aggregate_list" ->
        let elem_ty = c_ty_of_list_elem (ty_of_vid (first_result_vid op)) in
        let is_float = elem_ty = "float" in
        Buffer.add_string buf
          (Printf.sprintf "  %s %s  = %s(%s);\n" (decl_of (first_result_vid op))
             dst
             (if is_float then "xlistf_new" else "xlisti_new")
             (string_of_int (List.length operands)));
        List.iteri
          (fun i operand ->
            Buffer.add_string buf
              (Printf.sprintf "  %s->data[%d] = %s(%s);\n" dst i
                 (if is_float then "(double)" else "(int64_t)")
                 operand))
          operands
    | "ctor" | "aggregate_record" ->
        let tag =
          match attr op "tag_id" with Some t -> t | None -> "0"
        in
        Buffer.add_string buf
          (Printf.sprintf "  %s %s = xterm_new(%s, %s);\n"
             (decl_of (first_result_vid op)) dst tag
             (string_of_int (List.length operands)));
        let arg_tys =
          match attr op (if kind = "ctor" then "arg_tys" else "field_tys") with
          | Some s -> String.split_on_char ';' s
          | None -> []
        in
        let indices =
          if kind = "ctor" then List.init (List.length operands) (fun i -> i)
          else
            (match attr op "field_indices" with
             | Some s ->
                 List.filter_map int_of_string_opt
                   (String.split_on_char ',' s)
             | None -> List.init (List.length operands) (fun i -> i))
        in
        List.iteri
          (fun i operand ->
            let slot =
              try List.nth indices i with _ -> i
            in
            let vty =
              try List.nth arg_tys i with _ -> "integer"
            in
            Buffer.add_string buf
              ("  " ^ slot_store dst slot vty operand ^ "\n"))
          operands
    | other ->
        fail ("C backend: unsupported alloc kind " ^ other)
  and first_result_vid (op : operation) : int =
    match op.op_results with [] -> 0 | v :: _ -> v
  in
  (* Emit blocks in DFS preorder so C declarations precede uses along
     execution paths (SSA dominance), regardless of creation order. *)
  let ordered_blocks =
    let visited : (int, unit) Hashtbl.t = Hashtbl.create 17 in
    let order = ref [] in
    let rec dfs i =
      if i >= 0 && i < List.length blocks && not (Hashtbl.mem visited i) then begin
        Hashtbl.replace visited i ();
        order := i :: !(order);
        let blk = List.nth blocks i in
        (match List.rev blk.blk_ops with
         | last :: _ ->
             let targets =
               match last.op_name with
               | "goto" ->
                   (match attr last "target" with
                    | Some s -> (match int_of_string_opt s with Some t -> [ t ] | None -> [])
                    | None -> [])
               | "branch" ->
                   List.filter_map
                     (fun key ->
                       match attr last key with
                       | Some s -> int_of_string_opt s
                       | None -> None)
                     [ "then"; "else" ]
               | _ -> []
             in
             List.iter dfs targets
         | [] -> ())
      end
    in
    dfs 0;
    List.rev !(order)
    @ List.filter (fun i -> not (Hashtbl.mem visited i))
        (List.init (List.length blocks) (fun i -> i))
  in
  List.iter
    (fun bi ->
      let blk = List.nth blocks bi in
      Buffer.add_string buf (Printf.sprintf "bb%d:\n" bi);
      List.iteri
        (fun oi op ->
          let dst_vid = first_result_vid op in
          let dst = vid dst_vid in
          let operands = List.map vid op.op_operands in
          let operand_tys = List.map ty_of_vid op.op_operands in
          let op1 = function [] -> "0" | x :: _ -> x in
          let op2 = function [] -> "0" | _ :: x :: _ -> x | _ -> "0" in
          let decl = decl_of dst_vid in
          match (op.op_dialect, op.op_name) with
          | "x.core", "const" ->
              let ty = match attr op "ty" with Some t -> t | None -> "integer" in
              let value = match attr op "value" with Some v -> v | None -> "0" in
              let lit =
                match ty with
                | "string" -> "\"" ^ c_escape value ^ "\""
                | "boolean" -> if value = "true" then "1" else "0"
                | "unit" -> "0"
                | "float" -> if String.contains value '.' || String.contains value 'e' then value else value ^ ".0"
                | _ -> value
              in
              Buffer.add_string buf
                (Printf.sprintf "  %s %s = %s;\n" decl dst lit)
          | "x.core", "global" ->
              Buffer.add_string buf
                (Printf.sprintf "  %s %s = %s;\n" decl dst
                   (if decl = "double" then "0.0" else "0"))
          | "x.core", "copy" ->
              Buffer.add_string buf
                (Printf.sprintf "  %s %s = (%s)(%s);\n" decl dst decl
                   (op1 operands))
          | "x.core", _
            when List.mem op.op_name
                   [ "add"; "sub"; "mul"; "div"; "rem"; "eq"; "ne"; "lt";
                     "le"; "gt"; "ge"; "and"; "or"; "concat" ] ->
              let mir = mir_op_of op op.op_name in
              let ta = match operand_tys with [] -> "" | t :: _ -> t in
              let tb =
                match operand_tys with _ :: t :: _ -> t | _ -> ""
              in
              if (mir = "+" || mir = "++") && (ta = "string" || tb = "string")
              then begin
                let as_string (t : string) (e : string) : string =
                  if t = "string" then e
                  else if String.starts_with ~prefix:"float" t then
                    Printf.sprintf "xrt_float_string((double)(%s))" e
                  else if t = "character" then
                    Printf.sprintf "xrt_char_string(%s)" e
                  else Printf.sprintf "xrt_int_string((int64_t)(%s))" e
                in
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = xrt_string_concat(%s, %s);\n"
                     decl dst
                     (as_string ta (op1 operands))
                     (as_string tb (op2 operands)))
              end
              else if ta = "string" && tb = "string"
                      && List.mem mir [ "=="; "!="; "<"; "<="; ">"; ">=" ] then
                Buffer.add_string buf
                  (Printf.sprintf
                     "  %s %s = (strcmp(%s, %s) %s 0);\n" decl dst
                     (op1 operands) (op2 operands)
                     (match mir with
                      | "==" -> "=="
                      | "!=" -> "!="
                      | "<" -> "<"
                      | "<=" -> "<="
                      | ">" -> ">"
                      | _ -> ">="))
              else
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = (%s %s %s);\n" decl dst
                     (op1 operands) (c_binop mir) (op2 operands))
          | "x.core", "neg" ->
              Buffer.add_string buf
                (Printf.sprintf "  %s %s = -%s;\n" decl dst (op1 operands))
          | "x.core", "not" ->
              Buffer.add_string buf
                (Printf.sprintf "  %s %s = !%s;\n" decl dst (op1 operands))
          | "x.core", "bitnot" ->
              Buffer.add_string buf
                (Printf.sprintf "  %s %s = ~%s;\n" decl dst (op1 operands))
          | "x.core", "await" ->
              Buffer.add_string buf
                (Printf.sprintf "  %s %s = (%s)(%s);\n" decl dst decl
                   (op1 operands))
          | "x.core", "len" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              if base_ty = "string" then
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = (int64_t)strlen(%s);\n" decl dst
                     (op1 operands))
              else if c_ty_of_list_elem base_ty = "float" then
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = ((XListF*)(%s))->len;\n" decl dst
                     (op1 operands))
              else
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = ((XListI*)(%s))->len;\n" decl dst
                     (op1 operands))
          | "x.core", "list_push" ->
              let base_ty =
                match operand_tys with [] -> "" | t :: _ -> t
              in
              if c_ty_of_list_elem base_ty = "float" then
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = xlistf_push((XListF*)(%s), (double)(%s));\n"
                     decl dst (op1 operands) (op2 operands))
              else
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = xlisti_push((XListI*)(%s), (int64_t)(%s));\n"
                     decl dst (op1 operands) (op2 operands))
          | "x.core", "list_set" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              let idx = op2 operands in
              let value = match operands with _ :: _ :: v :: _ -> v | _ -> "0" in
              if c_ty_of_list_elem base_ty = "float" then
                Buffer.add_string buf
                  (Printf.sprintf "  ((XListF*)(%s))->data[%s] = (double)(%s);\n  %s %s = (XListF*)(%s);\n"
                     (op1 operands) idx value decl dst (op1 operands))
              else
                Buffer.add_string buf
                  (Printf.sprintf "  ((XListI*)(%s))->data[%s] = (int64_t)(%s);\n  %s %s = (XListI*)(%s);\n"
                     (op1 operands) idx value decl dst (op1 operands))
          | "x.core", "index" ->
              let base_ty =
                match attr op "base_ty" with
                | Some t -> t
                | None -> (match operand_tys with [] -> "" | t :: _ -> t)
              in
              if base_ty = "string" then
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = (int64_t)((%s)[%s]);\n" decl dst
                     (op1 operands) (op2 operands))
              else if String.starts_with ~prefix:"(" base_ty then
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = %s;\n" decl dst
                     (slot_load (op1 operands)
                        (match int_of_string_opt (op2 operands) with
                         | Some i -> i | None -> 0)
                        (ty_of_vid dst_vid)))
              else if c_ty_of_list_elem base_ty = "float" then
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = ((XListF*)(%s))->data[%s];\n"
                     decl dst (op1 operands) (op2 operands))
              else if decl = "const char*" then
                Buffer.add_string buf
                  (Printf.sprintf
                     "  %s %s = (const char*)(((XListI*)(%s))->data[%s]);\n"
                     decl dst (op1 operands) (op2 operands))
              else if decl = "XTerm*" then
                Buffer.add_string buf
                  (Printf.sprintf
                     "  %s %s = (XTerm*)(((XListI*)(%s))->data[%s]);\n"
                     decl dst (op1 operands) (op2 operands))
              else
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = ((XListI*)(%s))->data[%s];\n"
                     decl dst (op1 operands) (op2 operands))
          | "x.core", "ctor_tag" ->
              Buffer.add_string buf
                (Printf.sprintf "  %s %s = ((XTerm*)(%s))->tag;\n" decl dst
                   (op1 operands))
          | "x.core", "ctor_arg" ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some i -> i | None -> 0)
                | None -> 0
              in
              Buffer.add_string buf
                (Printf.sprintf "  %s %s = %s;\n" decl dst
                   (slot_load (op1 operands) idx (ty_of_vid dst_vid)))
          | "x.core", "field" ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some i -> i | None -> 0)
                | None -> 0
              in
              Buffer.add_string buf
                (Printf.sprintf "  %s %s = %s;\n" decl dst
                   (slot_load (op1 operands) idx (ty_of_vid dst_vid)))
          | "x.core", "field_set" ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some i -> i | None -> 0)
                | None -> 0
              in
              let value_ty =
                match attr op "value_ty" with Some t -> t | None -> "integer"
              in
              Buffer.add_string buf
                (Printf.sprintf "  %s;\n  %s %s = (XTerm*)(%s);\n"
                   (slot_store (op1 operands) idx value_ty (op2 operands))
                   decl dst (op1 operands))
          | "x.core", "cast" ->
              let target_ty = ty_of_vid dst_vid in
              let from_ty =
                match attr op "from_ty" with Some t -> t | None -> ""
              in
              let arg = op1 operands in
              let expr =
                if target_ty = "string" then
                  if from_ty = "character" then
                    Printf.sprintf "xrt_char_string(%s)" arg
                  else if String.starts_with ~prefix:"float" from_ty then
                    Printf.sprintf "xrt_float_string((double)(%s))" arg
                  else if from_ty = "string" then arg
                  else if from_ty = "boolean" then
                    Printf.sprintf "((%s) ? \"true\" : \"false\")" arg
                  else Printf.sprintf "xrt_int_string((int64_t)(%s))" arg
                else if String.starts_with ~prefix:"float" target_ty then
                  if from_ty = "string" then
                    Printf.sprintf "xrt_string_to_float(%s)" arg
                  else Printf.sprintf "(double)(%s)" arg
                else if
                  List.mem target_ty
                    [ "integer"; "boolean"; "character"; "unit"; "dynamic" ]
                then
                  if from_ty = "string" then
                    Printf.sprintf "xrt_string_to_int(%s)" arg
                  else Printf.sprintf "(int64_t)(%s)" arg
                else arg
              in
              Buffer.add_string buf
                (Printf.sprintf "  %s %s = %s;\n" decl dst expr)
          | "x.core", "call" ->
              let callee =
                match callee_name globals op with
                | Some n -> strip_fn_prefix n
                | None -> "<unknown>"
              in
              let args = match operands with _ :: rest -> rest | [] -> [] in
              let arg_tys =
                match operand_tys with _ :: rest -> rest | [] -> []
              in
              if String.starts_with ~prefix:"effect:" callee then
                fail ("C backend: effect call not supported: " ^ callee)
              else if callee = "sqrt" || callee = "floor" || callee = "fabs" then
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = %s((double)(%s));\n" decl dst
                     callee (op1 args))
              else if callee = "println" || callee = "print" then begin
                let newline = callee = "println" in
                let fmt =
                  match arg_tys with
                  | t :: _ when t = "string" -> "%s"
                  | t :: _ when String.starts_with ~prefix:"float" t -> "%f"
                  | _ -> "%lld"
                in
                let arg_expr =
                  match arg_tys with
                  | t :: _ when t = "string" -> op1 args
                  | t :: _ when String.starts_with ~prefix:"float" t -> op1 args
                  | _ -> Printf.sprintf "(long long)(%s)" (op1 args)
                in
                Buffer.add_string buf
                  (Printf.sprintf "  printf(\"%s%s\", %s);\n" fmt
                     (if newline then "\\n" else "") arg_expr);
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = 0;\n" decl dst)
              end else if callee = "read_line" then
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = xrt_read_line();\n" decl dst)
              else
                Buffer.add_string buf
                  (Printf.sprintf "  %s %s = %s(%s);\n" decl dst callee
                     (String.concat ", " args))
          | "x.rc", "alloc" ->
              let kind =
                match attr op "alloc_kind" with
                | Some k -> k
                | None -> op.op_name
              in
              let arg_operands =
                match operands with
                | _ :: rest -> rest
                | [] -> operands
              in
              (* operands of an alloc op are exactly the payload values
                 (no callee operand, unlike call) *)
              emit_alloc_like op dst operands
                (match kind with
                 | "aggregate_list" -> "aggregate_list"
                 | "ctor" -> "ctor"
                 | "aggregate_record" -> "aggregate_record"
                 | other -> other);
              ignore arg_operands
          | "x.rc", ("retain" | "release" | "reuse") ->
              Buffer.add_string buf
                (Printf.sprintf "  /* x.rc.%s %s */\n" op.op_name
                   (String.concat " " operands))
          | "x.core", "goto" -> (
              match attr op "target" with
              | Some ts -> (
                  match int_of_string_opt ts with
                  | Some ti ->
                      let tb = List.nth blocks ti in
                      if List.length tb.blk_args <> List.length op.op_operands
                      then
                        fail
                          (Printf.sprintf
                             "C backend: bb%d goto bb%d expects %d args, got %d"
                             bi ti (List.length tb.blk_args)
                             (List.length op.op_operands));
                      List.iter2
                        (fun argvid src ->
                          Buffer.add_string buf
                            (Printf.sprintf "  %s = (%s)(%s);\n" (vid argvid)
                               (decl_of argvid) (vid src)))
                        tb.blk_args op.op_operands;
                      Buffer.add_string buf
                        (Printf.sprintf "  goto bb%d;\n" ti)
                  | None -> fail "C backend: bad goto target")
              | None -> fail "C backend: goto without target")
          | "x.core", "branch" ->
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              (* [then_arg_count] may be tighter than [tac]; both sides are
                 sized by the target block's own arg list *)
              let eac =
                match attr op "else_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let rest = match op.op_operands with [] -> [] | _ :: r -> r in
              let n_rest = List.length rest in
              let rec take n = function
                | [] -> []
                | _ :: xs when n <= 0 -> []
                | x :: xs -> x :: take (n - 1) xs
              in
              let rec drop n xs =
                if n <= 0 then xs
                else
                  match xs with [] -> [] | _ :: rest -> drop (n - 1) rest
              in
              let then_args = take tac rest in
              let else_args = drop tac rest in
              let emit_assigns prefix args target =
                match int_of_string_opt target with
                | Some ti ->
                    let tb = List.nth blocks ti in
                    Buffer.add_string buf prefix;
                    List.iter2
                      (fun argvid src ->
                        Buffer.add_string buf
                          (Printf.sprintf " %s = (%s)(%s);" (vid argvid)
                             (decl_of argvid) (vid src)))
                      tb.blk_args args;
                    Buffer.add_string buf
                      (Printf.sprintf " goto bb%d; }\n" ti)
                | None -> fail "C backend: bad branch target"
              in
              (match (attr op "then", attr op "else") with
               | Some tt, Some et ->
                   Buffer.add_string buf
                     (Printf.sprintf "  if (%s) {" (op1 operands));
                   emit_assigns " " then_args tt;
                   Buffer.add_string buf "  else {";
                   emit_assigns " " else_args et
               | _ -> fail "C backend: branch without targets")
          | "x.core", "return" ->
              (match operands with
               | [] -> Buffer.add_string buf "  return 0;\n"
               | x :: _ ->
                   Buffer.add_string buf
                     (Printf.sprintf "  return (%s)(%s);\n"
                        (c_decl_type ret_ty_str) x))
          | "x.core", "unreachable" ->
              Buffer.add_string buf "  __builtin_unreachable();\n"
          | "x.core", "func" -> ()
          | dialect, opname ->
              fail
                (Printf.sprintf "C backend: unsupported op %s.%s in %s (bb%d op %d)"
                   dialect opname name bi oi))
        blk.blk_ops)
    ordered_blocks;
  Buffer.add_string buf "}\n\n";
  match !err with Some e -> Error e | None -> Ok (Buffer.contents buf)

(** The C heap-runtime helpers (body only, no includes/typedefs) — shared
    verbatim by the C backend preamble and the LLVM backend, which
    appends this text to its generated module so the .ll file is
    linkable on its own. *)
let cruntime_body : string =
  "typedef struct XListI { int64_t len; int64_t cap; int64_t* data; } XListI;\n\
   XListI* xlisti_new(int64_t n) { XListI* l = (XListI*)malloc(sizeof(XListI)); l->len = n; l->cap = n > 8 ? n : 8; l->data = (int64_t*)malloc(sizeof(int64_t) * (size_t)l->cap); return l; }\n\
   XListI* xlisti_push(XListI* l, int64_t v) { if (l->len >= l->cap) { l->cap = l->cap * 2 + 8; l->data = (int64_t*)realloc(l->data, sizeof(int64_t) * (size_t)l->cap); } l->data[l->len++] = v; return l; }\n\
   typedef struct XListF { int64_t len; int64_t cap; double* data; } XListF;\n\
   XListF* xlistf_new(int64_t n) { XListF* l = (XListF*)malloc(sizeof(XListF)); l->len = n; l->cap = n > 8 ? n : 8; l->data = (double*)malloc(sizeof(double) * (size_t)l->cap); return l; }\n\
   XListF* xlistf_push(XListF* l, double v) { if (l->len >= l->cap) { l->cap = l->cap * 2 + 8; l->data = (double*)realloc(l->data, sizeof(double) * (size_t)l->cap); } l->data[l->len++] = v; return l; }\n\
   typedef union XSlot { int64_t i; double d; void* p; } XSlot;\n\
   typedef struct XTerm { int64_t tag; int64_t n; XSlot* slots; } XTerm;\n\
   XTerm* xterm_new(int64_t tag, int64_t n) { XTerm* t = (XTerm*)malloc(sizeof(XTerm)); t->tag = tag; t->n = n; t->slots = (XSlot*)calloc((size_t)(n > 0 ? n : 1), sizeof(XSlot)); return t; }\n\
   const char* xrt_string_concat(const char* a, const char* b) { size_t na = strlen(a), nb = strlen(b); char* r = (char*)malloc(na + nb + 1); memcpy(r, a, na); memcpy(r + na, b, nb); r[na + nb] = 0; return r; }\n\
   const char* xrt_read_line(void) { static char* buf = NULL; static size_t cap = 0; size_t len = 0; int ch; if (!buf) { cap = 256; buf = (char*)malloc(cap); } while ((ch = fgetc(stdin)) != EOF) { if (len + 1 >= cap) { cap *= 2; buf = (char*)realloc(buf, cap); } buf[len++] = (char)ch; if (ch == '\\n') break; } if (len == 0) return \"\"; if (buf[len - 1] == '\\n') len--; { char* r = (char*)malloc(len + 1); memcpy(r, buf, len); r[len] = 0; return r; } }\n\
   const char* xrt_int_string(int64_t v) { char tmp[32]; snprintf(tmp, sizeof(tmp), \"%lld\", (long long)v); size_t n = strlen(tmp); char* r = (char*)malloc(n + 1); memcpy(r, tmp, n + 1); return r; }\n\
   const char* xrt_char_string(int64_t v) { char* r = (char*)malloc(2); r[0] = (char)v; r[1] = 0; return r; }\n\
   const char* xrt_float_string(double v) { char tmp[64]; snprintf(tmp, sizeof(tmp), \"%f\", v); size_t n = strlen(tmp); char* r = (char*)malloc(n + 1); memcpy(r, tmp, n + 1); return r; }\n\
   int64_t xrt_string_to_int(const char* s) { return (int64_t)strtoll(s, NULL, 10); }\n\
   double xrt_string_to_float(const char* s) { return strtod(s, NULL); }\n\n"

let c_runtime_preamble : string =
  "#define _GNU_SOURCE 1\n\
   /* generated by x-codegen (C backend) from XIR. Heap runtime: x-abi\n\
   \   layouts (16-byte XValue conceptually; lists/terms are heap objects\n\
   \   behind pointers here). */\n\
   #include <stdint.h>\n#include <stdio.h>\n#include <stdlib.h>\n\
   #include <string.h>\n#include <math.h>\n\n\
   typedef struct XListI { int64_t len; int64_t cap; int64_t* data; } XListI;\n\
   XListI* xlisti_new(int64_t n) { XListI* l = (XListI*)malloc(sizeof(XListI)); l->len = n; l->cap = n > 8 ? n : 8; l->data = (int64_t*)malloc(sizeof(int64_t) * (size_t)l->cap); return l; }\n\
   XListI* xlisti_push(XListI* l, int64_t v) { if (l->len >= l->cap) { l->cap = l->cap * 2 + 8; l->data = (int64_t*)realloc(l->data, sizeof(int64_t) * (size_t)l->cap); } l->data[l->len++] = v; return l; }\n\
   typedef struct XListF { int64_t len; int64_t cap; double* data; } XListF;\n\
   XListF* xlistf_new(int64_t n) { XListF* l = (XListF*)malloc(sizeof(XListF)); l->len = n; l->cap = n > 8 ? n : 8; l->data = (double*)malloc(sizeof(double) * (size_t)l->cap); return l; }\n\
   XListF* xlistf_push(XListF* l, double v) { if (l->len >= l->cap) { l->cap = l->cap * 2 + 8; l->data = (double*)realloc(l->data, sizeof(double) * (size_t)l->cap); } l->data[l->len++] = v; return l; }\n\
   typedef union XSlot { int64_t i; double d; void* p; } XSlot;\n\
   typedef struct XTerm { int64_t tag; int64_t n; XSlot* slots; } XTerm;\n\
   XTerm* xterm_new(int64_t tag, int64_t n) { XTerm* t = (XTerm*)malloc(sizeof(XTerm)); t->tag = tag; t->n = n; t->slots = (XSlot*)calloc((size_t)(n > 0 ? n : 1), sizeof(XSlot)); return t; }\n\
   const char* xrt_string_concat(const char* a, const char* b) { size_t na = strlen(a), nb = strlen(b); char* r = (char*)malloc(na + nb + 1); memcpy(r, a, na); memcpy(r + na, b, nb); r[na + nb] = 0; return r; }\n\
   const char* xrt_read_line(void) { static char* buf = NULL; static size_t cap = 0; size_t len = 0; int ch; if (!buf) { cap = 256; buf = (char*)malloc(cap); } while ((ch = fgetc(stdin)) != EOF) { if (len + 1 >= cap) { cap *= 2; buf = (char*)realloc(buf, cap); } buf[len++] = (char)ch; if (ch == '\\n') break; } if (len == 0) return \"\"; if (buf[len - 1] == '\\n') len--; { char* r = (char*)malloc(len + 1); memcpy(r, buf, len); r[len] = 0; return r; } }\n\
   const char* xrt_int_string(int64_t v) { char tmp[32]; snprintf(tmp, sizeof(tmp), \"%lld\", (long long)v); size_t n = strlen(tmp); char* r = (char*)malloc(n + 1); memcpy(r, tmp, n + 1); return r; }\n\
   const char* xrt_char_string(int64_t v) { char* r = (char*)malloc(2); r[0] = (char)v; r[1] = 0; return r; }\n\
   const char* xrt_float_string(double v) { char tmp[64]; snprintf(tmp, sizeof(tmp), \"%f\", v); size_t n = strlen(tmp); char* r = (char*)malloc(n + 1); memcpy(r, tmp, n + 1); return r; }\n\
   int64_t xrt_string_to_int(const char* s) { return (int64_t)strtoll(s, NULL, 10); }\n\
   double xrt_string_to_float(const char* s) { return strtod(s, NULL); }\n\n"

let emit_c (m : module_) : (string, backend_error) result =
  let globals = global_names m in
  let rec go acc = function
    | [] -> Ok (c_runtime_preamble ^ String.concat "" (List.rev acc))
    | f :: rest -> (
        match emit_c_func globals f with
        | Error e -> Error e
        | Ok s -> go (s :: acc) rest)
  in
  go [] (func_ops m)


(** {1 LLVM-text backend (ADR-013)} *)

let llvm_binop op =
  match op with
  | "+" -> Some "add"
  | "-" -> Some "sub"
  | "*" -> Some "mul"
  | "/" -> Some "sdiv"
  | "%" -> Some "srem"
  | _ -> None

let llvm_cmp op =
  match op with
  | "==" -> Some "eq" | "!=" -> Some "ne" | "<" -> Some "slt"
  | "<=" -> Some "sle" | ">" -> Some "sgt" | ">=" -> Some "sge"
  | _ -> None

let emit_llvm_func (globals : (int, string) Hashtbl.t) (fop : operation) :
    (string, backend_error) result =
  let name = func_name fop in
  let params = func_params fop in
  let blocks = func_region fop in
  let buf = Buffer.create 2048 in
  let err = ref None in
  let fail msg = if !err = None then err := Some msg in
  Buffer.add_string buf
    (Printf.sprintf "define i64 @%s(%s) {\n" name
       (String.concat ", "
          (List.map (fun v -> "i64 " ^ pvid v) params)));
  (* phi incoming maps: block index -> arg vid -> (value, pred index) *)
  let incoming : (int, (int * (int * int) list) list) Hashtbl.t =
    Hashtbl.create 17
  in
  let add_incoming target_idx argvid value pred =
    let cur =
      match Hashtbl.find_opt incoming target_idx with Some l -> l | None -> []
    in
    let updated =
      match List.assoc_opt argvid cur with
      | Some lst -> (argvid, (value, pred) :: lst) :: List.remove_assoc argvid cur
      | None -> (argvid, [ (value, pred) ]) :: cur
    in
    Hashtbl.replace incoming target_idx updated
  in
  List.iteri
    (fun bi blk ->
      List.iteri
        (fun oi op ->
          let target_idx_of attrname =
            match attr op attrname with
            | Some s -> int_of_string_opt s
            | None -> None
          in
          match op.op_name with
          | "goto" -> (
              match target_idx_of "target" with
              | Some ti ->
                  let tb = List.nth blocks ti in
                  List.iter2
                    (fun argvid src -> add_incoming ti argvid src bi)
                    tb.blk_args op.op_operands
              | None -> ())
          | "branch" -> (
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let then_args =
                match op.op_operands with
                | [] -> []
                | _ :: rest ->
                    let rec tk n l =
                      if n <= 0 then []
                      else match l with [] -> [] | x :: xs -> x :: tk (n - 1) xs
                    in
                    tk tac rest
              in
              let else_args =
                match op.op_operands with
                | [] -> []
                | _ :: rest ->
                    let rec dr n l =
                      if n <= 0 then l else match l with [] -> [] | _ :: xs -> dr (n - 1) xs
                    in
                    dr tac rest
              in
              (match target_idx_of "then" with
               | Some ti ->
                   let tb = List.nth blocks ti in
                   List.iter2
                     (fun argvid src -> add_incoming ti argvid src bi)
                     tb.blk_args then_args
               | None -> ());
              (match target_idx_of "else" with
               | Some ti ->
                   let tb = List.nth blocks ti in
                   List.iter2
                     (fun argvid src -> add_incoming ti argvid src bi)
                     tb.blk_args else_args
               | None -> ());
              ignore oi)
          | _ -> ())
        blk.blk_ops)
    blocks;
  List.iteri
    (fun bi blk ->
      Buffer.add_string buf (Printf.sprintf "bb%d:\n" bi);
      (* phi nodes *)
      if blk.blk_args <> [] then begin
        let incs =
          match Hashtbl.find_opt incoming bi with Some l -> l | None -> []
        in
        List.iter
          (fun argvid ->
            let pairs =
              match List.assoc_opt argvid incs with
              | Some lst -> lst
              | None -> []
            in
            Buffer.add_string buf
              (Printf.sprintf "  %s = phi i64 %s\n" (pvid argvid)
                 (String.concat ", "
                    (List.map
                       (fun (v, pred) ->
                         "[ " ^ pvid v ^ ", %bb" ^ string_of_int pred ^ " ]")
                       pairs))))
          blk.blk_args
      end;
      List.iteri
        (fun oi op ->
          if !err = None then begin
          let dst = match first_result op with Some v -> pvid v | None -> "" in
          let ops = List.map pvid op.op_operands in
          let op1 = function [] -> "%0" | x :: _ -> x in
          let op2 = function [] -> "%0" | _ :: x :: _ -> x | _ -> "%0" in
          match (op.op_dialect, op.op_name) with
          | "x.core", "const" ->
              let ty = match attr op "ty" with Some t -> t | None -> "integer" in
              let value = match attr op "value" with Some v -> v | None -> "0" in
              if ty = "integer" then
                Buffer.add_string buf
                  (Printf.sprintf "  %s = add i64 0, %s\n" dst value)
              else if ty = "boolean" then
                Buffer.add_string buf
                  (Printf.sprintf "  %s = add i64 0, %s\n" dst
                     (if value = "true" then "1" else "0"))
              else
                fail
                  (Printf.sprintf
                     "LLVM backend: const of type %s not in scalar subset" ty)
          | "x.core", "global" ->
              Buffer.add_string buf
                (Printf.sprintf "  %s = add i64 0, 0 ; extern\n" dst)
          | "x.core", "copy" ->
              Buffer.add_string buf
                (Printf.sprintf "  %s = add i64 %s, 0\n" dst (op1 ops))
          | "x.core", _
            when List.mem op.op_name
                   [ "add"; "sub"; "mul"; "div"; "rem"; "eq"; "ne"; "lt";
                     "le"; "gt"; "ge"; "and"; "or"; "concat" ] ->
              let mir = mir_op_of op op.op_name in
              (match llvm_binop mir with
               | Some lb ->
                   Buffer.add_string buf
                     (Printf.sprintf "  %s = %s i64 %s, %s\n" dst lb
                        (op1 ops) (op2 ops))
               | None -> (
                   match llvm_cmp mir with
                   | Some lc ->
                       Buffer.add_string buf
                         (Printf.sprintf "  %s.tmp = icmp %s i64 %s, %s\n"
                            dst lc (op1 ops) (op2 ops));
                       Buffer.add_string buf
                         (Printf.sprintf "  %s = zext i1 %s.tmp to i64\n" dst dst)
                   | None ->
                       if mir = "&&" then
                         Buffer.add_string buf
                           (Printf.sprintf
                              "  %s.tmp = and i64 %s, %s\n  %s = zext i1 %s.tmp to i64\n"
                              dst (op1 ops) (op2 ops) dst dst)
                       else if mir = "||" then
                         Buffer.add_string buf
                           (Printf.sprintf
                              "  %s.tmp = or i64 %s, %s\n  %s = zext i1 %s.tmp to i64\n"
                              dst (op1 ops) (op2 ops) dst dst)
                       else if mir = "++" then
                         fail "LLVM backend: string concat needs xrt_string_concat runtime (not linked)"
                       else
                         fail ("LLVM backend: unsupported binop " ^ mir)))
          | "x.core", "neg" ->
              Buffer.add_string buf
                (Printf.sprintf "  %s = sub i64 0, %s\n" dst (op1 ops))
          | "x.core", "not" ->
              Buffer.add_string buf
                (Printf.sprintf "  %s.tmp = icmp eq i64 %s, 0\n  %s = zext i1 %s.tmp to i64\n"
                   dst (op1 ops) dst dst)
          | "x.core", "call" ->
              let callee =
                match callee_name globals op with
                | Some n -> strip_fn_prefix n
                | None -> "<unknown>"
              in
              if String.starts_with ~prefix:"effect:" callee then
                fail ("LLVM backend: effect call not supported: " ^ callee)
              else begin
                let args = match ops with _ :: rest -> rest | [] -> [] in
                Buffer.add_string buf
                  (Printf.sprintf "  %s = call i64 @%s(%s)\n" dst callee
                     (String.concat ", "
                        (List.map (fun a -> "i64 " ^ a) args)))
              end
          | "x.rc", ("retain" | "release" | "reuse" | "alloc") ->
              Buffer.add_string buf "  ; x.rc op (runtime-intrinsic in full lowering)\n"
          | "x.core", "goto" -> (
              match attr op "target" with
              | Some s -> Buffer.add_string buf (Printf.sprintf "  br label %%bb%s\n" s)
              | None -> fail "LLVM backend: goto without target")
          | "x.core", "branch" -> (
              let tt = match attr op "then" with Some s -> s | None -> "0" in
              let et = match attr op "else" with Some s -> s | None -> "0" in
              Buffer.add_string buf
                (Printf.sprintf "  %s.cond = icmp ne i64 %s, 0\n" dst (op1 ops));
              Buffer.add_string buf
                (Printf.sprintf "  br i1 %s.cond, label %%bb%s, label %%bb%s\n"
                   dst tt et))
          | "x.core", "return" ->
              (match ops with
               | [] -> Buffer.add_string buf "  ret i64 0\n"
               | x :: _ ->
                   Buffer.add_string buf (Printf.sprintf "  ret i64 %s\n" x))
          | "x.core", "unreachable" ->
              Buffer.add_string buf "  unreachable\n"
          | "x.core", ("field" | "index" | "aggregate_list"
                        | "aggregate_record" | "ctor" | "await" | "bitnot") ->
              fail
                (Printf.sprintf "LLVM backend: unsupported op x.core.%s in %s (bb%d op %d)"
                   op.op_name name bi oi)
          | "x.core", "func" -> ()
          | dialect, opname ->
              fail
                (Printf.sprintf "LLVM backend: unsupported op %s.%s in %s"
                   dialect opname name)
          end)
        blk.blk_ops)
    blocks;
  Buffer.add_string buf "}\n\n";
  match !err with Some e -> Error e | None -> Ok (Buffer.contents buf)

(** Full-op LLVM emitter: typed scalars (int64/double/i8*/heap ptrs),
    proper phi nodes, heap runtime calls shared with the C backend
    (declared extern; link with the C runtime object or a C file). *)

let ll_escape (s : string) : string =
  let b = Buffer.create (String.length s + 8) in
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\22"
      | '\\' -> Buffer.add_string b "\\5C"
      | '\n' -> Buffer.add_string b "\\0A"
      | '\r' -> Buffer.add_string b "\\0D"
      | '\t' -> Buffer.add_string b "\\09"
      | c when Char.code c < 32 || Char.code c >= 127 ->
          Buffer.add_string b (Printf.sprintf "\\%02X" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.contents b

let ll_ty (ty_str : string) : string =
  if String.starts_with ~prefix:"float" ty_str then "double"
  else if ty_str = "string" then "i8*"
  else if String.starts_with ~prefix:"list<" ty_str then "i8*"
  else if ty_str = "boolean" || ty_str = "integer" || ty_str = "character"
       || ty_str = "unit" || ty_str = "dynamic"
       || String.starts_with ~prefix:"'" ty_str
  then "i64"
  else "i8*"

let ll_default (ty_str : string) : string =
  if String.starts_with ~prefix:"float" ty_str then "0.0"
  else if ty_str = "string" then "null"
  else if List.mem ty_str [ "boolean"; "integer"; "character" ] then "0"
  else if String.starts_with ~prefix:"list<" ty_str then "null"
  else "0"

let ll_runtime_declares =
  "\n\
   declare i8* @xlisti_new(i64)\n\
   declare i8* @xlistf_new(i64)\n\
   declare i8* @xlisti_push(i8*, i64)\n\
   declare i8* @xlistf_push(i8*, double)\n\
   declare i8* @xterm_new(i64, i64)\n\
   declare i8* @xrt_string_concat(i8*, i8*)\n\
   declare i8* @xrt_int_string(i64)\n\
   declare i8* @xrt_float_string(double)\n\
   declare i8* @xrt_char_string(i64)\n\
   declare i64 @xrt_string_to_int(i8*)\n\
   declare double @xrt_string_to_float(i8*)\n\
   declare i8* @xrt_read_line()\n\
   declare i64 @strlen(i8*)\n\
   declare i32 @strcmp(i8*, i8*)\n\
   declare double @sqrt(double)\n\
   declare double @floor(double)\n\
   declare double @fabs(double)\n\
   declare i32 @printf(i8*, ...)\n\
   declare i32 @fputs(i8*, i8*)\n\
   declare i32 @fflush(i8*)\n\
   @stdout = external global i8*\n"

let rec emit_llvm_func_full (globals : (int, string) Hashtbl.t)
    (fop : operation) (rodata : (string, int * string) Hashtbl.t)
    (rodata_next : int ref) : (string, backend_error) result =
  let name = func_name fop in
  let params = func_params fop in
  let blocks = func_region fop in
  let ty_map : (int, string) Hashtbl.t = Hashtbl.create 63 in
  List.iter
    (fun (k, v) ->
      if String.starts_with ~prefix:"local_ty_" k then
        match int_of_string_opt
                (String.sub k 9 (String.length k - 9)) with
        | Some id -> Hashtbl.replace ty_map id v
        | None -> ())
    fop.op_attrs;
  let const_vals : (int, string) Hashtbl.t = Hashtbl.create 31 in
  List.iter
    (fun blk ->
      List.iter
        (fun op ->
          (match (attr op "ty", op.op_results) with
           | Some t, id :: _ ->
               if not (Hashtbl.mem ty_map id) then
                 Hashtbl.replace ty_map id t
           | _ -> ());
          if op.op_name = "const" then
            match (attr op "value", op.op_results) with
            | Some v, id :: _ -> Hashtbl.replace const_vals id v
            | _ -> ())
        blk.blk_ops)
    blocks;
  let ty_of_vid (v : int) : string =
    match Hashtbl.find_opt ty_map v with Some t -> t | None -> "integer"
  in
  let lt = ll_ty in
  (* phi (block-arg) types are resolved after flow_ty_rev is built;
     see [phi_arg_ty_of] below *)
  (* LLVM value names must not be bare numerics followed by ".suffix":
     %2.tmp parses as %2 .tmp. Prefix every value with "v" so suffixes
     attach to a named value. *)
  (* SSA name resolution: params keep %v<id>; block arguments (phis) are
     defined under unique %phi names; any other value keeps %v<id> too,
     unless it was already uniquified. Uses go through this map. *)
  let ssa_names : (int, string) Hashtbl.t = Hashtbl.create 63 in
  List.iter
    (fun v -> Hashtbl.replace ssa_names v ("%v" ^ string_of_int v))
    params;
  let rename_counter = ref 0 in
  (* dst naming: normal values keep %v<id>; the n-th definition of the
     same id uses %v<id>_<n> so redefinitions cannot collide *)
  let def_counter : (int, int) Hashtbl.t = Hashtbl.create 31 in
  let pv (v : int) : string =
    match Hashtbl.find_opt ssa_names v with
    | Some s -> s
    | None ->
        (* uses resolve to the most recent definition; params keep the
           plain %v<id> name; values not yet defined resolve to _0 *)
        if List.mem v params then "%v" ^ string_of_int v
        else
          let n =
            match Hashtbl.find_opt def_counter v with
            | Some n -> max (n - 1) 0
            | None -> 0
          in
          Printf.sprintf "%%v%d_%d" v n
  in
  let dst_name (v : int) : string =
    match Hashtbl.find_opt ssa_names v with
    | Some s when String.starts_with ~prefix:"%phi" s -> s
    | _ ->
        if List.mem v params then "%v" ^ string_of_int v
        else
          let n =
            match Hashtbl.find_opt def_counter v with
            | Some n -> n
            | None -> 0
          in
          Printf.sprintf "%%v%d_%d" v n
  in
  (* uses must resolve to the most recent definition of the id *)
  let sname (v : int) : string = pv v in
  (* dst type: the op's own ty attr wins (it is the type XIR conversion
     computed for this specific result); local_ty_ is the fallback for
     pure locals that have no defining op. A cast/add sharing an id with
     an integer local must not be typed by that local. *)
  (* phi argument types override defaults: a goto from bb10 feeding
     bb11's two args means the first phi arg is the push result and the
     second is the base list; both typed list<string> by the local map *)
  (* value -> phi argument(s) it flows into, and their types *)
  let rec take_n' n = function
    | [] -> []
    | _ :: xs when n = 0 -> []
    | x :: xs -> x :: take_n' (n - 1) xs
  in
  let drop_n' n xs =
    let rec go n xs =
      if n <= 0 then xs
      else match xs with [] -> [] | _ :: rest -> go (n - 1) rest
    in
    go n xs
  in
  let flow_ty : (int, string) Hashtbl.t = Hashtbl.create 31 in
  let flow_ty_rev : (int, string) Hashtbl.t = Hashtbl.create 31 in
  let flow_src_ty : (int, string) Hashtbl.t = Hashtbl.create 31 in
  List.iteri
    (fun bi blk ->
      let _ = bi in
      List.iter
        (fun op ->
          let tix name' =
            match attr op name' with
            | Some s -> int_of_string_opt s
            | None -> None
          in
          let record_flow (target : int option) (args : int list) : unit =
            match target with
            | Some ti ->
                let tb = List.nth blocks ti in
                List.iter2
                  (fun argvid src ->
                    (* keep the strongest (non-unit, non-default) type
                       seen for each side; List.iter2 overwrites on
                       repeated edges, which loses the pointer type *)
                    let keep tbl k v =
                      let cur =
                        match Hashtbl.find_opt tbl k with
                        | Some t -> t
                        | None -> ""
                      in
                      let better =
                        if cur = "" || cur = "unit" then v
                        else if v = "unit" then cur
                        else if
                          String.starts_with ~prefix:"list<" v
                          && not (String.starts_with ~prefix:"list<" cur)
                        then v
                        else cur
                      in
                      Hashtbl.replace tbl k better
                    in
                    keep flow_ty src (ty_of_vid argvid);
                    keep flow_ty_rev argvid (ty_of_vid src);
                    keep flow_src_ty src (ty_of_vid argvid))
                  tb.blk_args args
            | None -> ()
          in
          match op.op_name with
          | "goto" -> record_flow (tix "target") op.op_operands
          | "branch" ->
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let rest =
                match op.op_operands with [] -> [] | _ :: r -> r
              in
              record_flow (tix "then") (take_n' tac rest);
              record_flow (tix "else") (drop_n' tac rest)
          | _ -> ())
        blk.blk_ops)
    blocks;
  let dst_ty_of (op : operation) (v : int) : string =
    (match op.op_name with
     | "list_push" | "list_set" | "field_set" ->
         (match attr op "ty" with
          | Some t when String.starts_with ~prefix:"list<" t -> t
          | _ ->
              (match Hashtbl.find_opt flow_ty v with
               | Some ft -> ft
               | None ->
                   (match op.op_operands with
                    | b :: _ -> ty_of_vid b
                    | [] -> "integer")))
     | "const" ->
         (* a unit const used as a phi placeholder takes the type of
            the phi argument it flows into; flow_ty maps src -> arg
            type, so check whether v appears as a *source* there *)
         (match Hashtbl.find_opt flow_src_ty v with
          | Some ft -> ft
          | None -> ty_of_vid v)
     | _ ->
         (match attr op "ty" with
          | Some t ->
              if t = "unit" then
                match Hashtbl.find_opt flow_ty v with
                | Some ft -> ft
                | None ->
                    (match Hashtbl.find_opt ty_map v with
                     | Some lt when lt <> "unit" -> lt
                     | _ -> t)
              else t
          | None -> ty_of_vid v))
  in
  (* phi (block-arg) type: the type all incoming sources carry *)
  let phi_arg_ty (argvid : int) : string =
    let t = ty_of_vid argvid in
    let src_ty =
      match Hashtbl.find_opt flow_ty_rev argvid with
      | Some ft -> ft
      | None -> t
    in
    let cand = if src_ty <> "unit" then src_ty else t in
    if cand = "unit" then
      (match Hashtbl.find_opt flow_ty_rev argvid with
       | Some ft -> ft
       | None -> t)
    else cand
  in
  let bump_def (v : int) : unit =
    let n =
      match Hashtbl.find_opt def_counter v with
      | Some n -> n + 1
      | None -> 1
    in
    Hashtbl.replace def_counter v n
  in
  (* pre-register phi names so forward incoming edges resolve too *)
  List.iteri
    (fun bi blk ->
      List.iteri
        (fun ai argvid ->
          let nm = Printf.sprintf "%%phi%d.%d" bi ai in
          Hashtbl.replace ssa_names argvid nm)
        blk.blk_args)
    blocks;
  (* definition index per (value, block): how many times the value has
     been defined up to and including that block, in emission order.
     Phi incoming edges resolve against the predecessor block. *)
  let def_at : (int * int, int) Hashtbl.t = Hashtbl.create 63 in
  let seen : (int, int) Hashtbl.t = Hashtbl.create 63 in
  List.iteri
    (fun bi blk ->
      List.iter
        (fun op ->
          (match op.op_results with
           | v :: _ ->
               let n =
                 match Hashtbl.find_opt seen v with
                 | Some n -> n + 1
                 | None -> 0
               in
               Hashtbl.replace seen v n;
               Hashtbl.replace def_at (v, bi) n
           | [] -> ()))
        blk.blk_ops)
    blocks;
  let last_def_upto (v : int) (upto : int) : int =
    let best = ref (-1) in
    for b = 0 to upto do
      match Hashtbl.find_opt def_at (v, b) with
      | Some n -> best := n
      | None -> ()
    done;
    if !best < 0 then 0 else !best
  in
  let buf = Buffer.create 2048 in
  let err = ref None in
  let fail msg = if !err = None then err := Some msg in
  let fresh () =
    let n = !rodata_next in
    incr rodata_next;
    n
  in
  let rodata_string (s : string) : (int * string) =
    match Hashtbl.find_opt rodata s with
    | Some v -> v
    | None ->
        let id = fresh () in
        let v = (id, s) in
        Hashtbl.replace rodata s v;
        v
  in
  let ret_ty_str =
    match attr fop "return_ty" with Some t -> t | None -> "integer"
  in
  Buffer.add_string buf
    (Printf.sprintf "define %s @%s(%s) {\n" (lt ret_ty_str)
       (if name = "main" then "x_main" else name)
       (String.concat ", "
          (List.map
             (fun v -> Printf.sprintf "%s %s" (lt (ty_of_vid v)) (pv v))
             params)));
  (* phi incoming: target block -> [(argvid, (value, pred) list)] *)
  let incoming : (int, (int * (int * int) list) list) Hashtbl.t =
    Hashtbl.create 17
  in
  let add_incoming target_idx argvid value pred =
    let cur =
      match Hashtbl.find_opt incoming target_idx with Some l -> l | None -> []
    in
    let updated =
      match List.assoc_opt argvid cur with
      | Some lst -> (argvid, (value, pred) :: lst) :: List.remove_assoc argvid cur
      | None -> (argvid, [ (value, pred) ]) :: cur
    in
    Hashtbl.replace incoming target_idx updated
  in
  let rec take_n n = function
    | [] -> []
    | _ :: xs when n = 0 -> []
    | x :: xs -> x :: take_n (n - 1) xs
  in
  let drop_n n l =
    let rec go n xs =
      if n <= 0 then xs
      else match xs with [] -> [] | _ :: rest -> go (n - 1) rest
    in
    go n l
  in
  List.iteri
    (fun bi blk ->
      List.iter
        (fun op ->
          let tix name' =
            match attr op name' with
            | Some s -> int_of_string_opt s
            | None -> None
          in
          match op.op_name with
          | "goto" -> (
              match tix "target" with
              | Some ti ->
                  let tb = List.nth blocks ti in
                  List.iter2
                    (fun argvid src -> add_incoming ti argvid src bi)
                    tb.blk_args op.op_operands
              | None -> ())
          | "branch" -> (
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let rest =
                match op.op_operands with [] -> [] | _ :: r -> r
              in
              (match tix "then" with
               | Some ti ->
                   let tb = List.nth blocks ti in
                   List.iter2
                     (fun argvid src -> add_incoming ti argvid src bi)
                     tb.blk_args (take_n tac rest)
               | None -> ());
              (match tix "else" with
               | Some ei ->
                   let tb = List.nth blocks ei in
                   List.iter2
                     (fun argvid src -> add_incoming ei argvid src bi)
                     tb.blk_args (drop_n tac rest)
               | None -> ()))
          | _ -> ())
        blk.blk_ops)
    blocks;
  List.iteri
    (fun bi blk ->
      Buffer.add_string buf (Printf.sprintf "bb%d:\n" bi);
      if blk.blk_args <> [] then begin
        let incs =
          match Hashtbl.find_opt incoming bi with Some l -> l | None -> []
        in
        List.iteri
          (fun ai argvid ->
            let pairs =
              match List.assoc_opt argvid incs with
              | Some lst -> lst
              | None -> []
            in
            let phi_name = Printf.sprintf "%%phi%d.%d" bi ai in
            Hashtbl.replace ssa_names argvid phi_name;
            (* incoming values are defined in their predecessor blocks;
               resolve them against that block's definition counters,
               not the current emission point *)
            let incoming_name (v : int) (pred : int) : string =
              match Hashtbl.find_opt ssa_names v with
              | Some s when String.starts_with ~prefix:"%phi" s -> s
              | Some s -> s
              | None ->
                  if List.mem v params then "%v" ^ string_of_int v
                  else
                    let n = last_def_upto v pred in
                    Printf.sprintf "%%v%d_%d" v n
            in
            ignore incoming_name;
            Buffer.add_string buf
              (Printf.sprintf "  %s = phi %s %s\n" phi_name
                 (lt (phi_arg_ty argvid))
                 (String.concat ", "
                    (List.map
                       (fun (v, pred) ->
                         "[ " ^ incoming_name v pred ^ ", %bb"
                         ^ string_of_int pred ^ " ]")
                       pairs))))
          blk.blk_args
      end;
      List.iteri
        (fun oi op ->
          if !err = None then begin
          let dst_vid =
            match first_result op with Some v -> v | None -> 0
          in
          let dst = dst_name dst_vid in
          bump_def dst_vid;
          let dst_ty = dst_ty_of op dst_vid in
          let dlt = lt dst_ty in
          let ops = List.map sname op.op_operands in
          let operand_tys = List.map ty_of_vid op.op_operands in
          let op1 = function [] -> "%v0" | x :: _ -> x in
          let op2 = function [] -> "%v0" | _ :: x :: _ -> x | _ -> "%v0" in
          let op3 = function [] -> "%v0" | _ :: _ :: x :: _ -> x | _ -> "%v0" in
          let ot1 = function [] -> "" | t :: _ -> t in
          let ot2 = function [] -> "" | _ :: t :: _ -> t | _ -> "" in
          let ot3 = function [] -> "" | _ :: _ :: t :: _ -> t | _ -> "" in
          let at (t : string) (v : string) : string =
            Printf.sprintf "%s %s" (lt t) v
          in
          let tmp = dst ^ ".tmp" in
          let line s = Buffer.add_string buf ("  " ^ s ^ "\n") in
          let slot_ty (t : string) : string =
            if String.starts_with ~prefix:"float" t then "double"
            else if
              List.mem t [ "integer"; "boolean"; "character"; "unit"; "dynamic" ]
              || String.starts_with ~prefix:"'" t
            then "i64"
            else "i8*"
          in
          (* list data pointer: XList{len,cap,data} has data at offset 16;
             load it and bitcast to the element array type *)
          let list_data_ptr (gep : string) (base : string) (elem_ty : string)
              : unit =
            begin
              line (Printf.sprintf "%s.dp = getelementptr inbounds i8, i8* %s, i64 16" gep base);
              line (Printf.sprintf "%s.dpp = bitcast i8* %s.dp to i8**" gep gep);
              line (Printf.sprintf "%s.raw = load i8*, i8** %s.dpp" gep gep);
              line (Printf.sprintf "%s = bitcast i8* %s.raw to %s*" gep gep elem_ty)
            end
          in
          (* XTerm layout (C runtime): { i64 tag; i64 n; XSlot* slots }
             where XSlot is 16 bytes. slots pointer lives at offset 16;
             slot i lives at slots + i*16. *)
          let slot_load (base : string) (idx : int) (dest_ty : string) : unit =
            let gep = Printf.sprintf "%s.g%d" dst idx in
            let loadt = slot_ty dest_ty in
            begin
              line (Printf.sprintf "%s.sp = getelementptr inbounds i8, i8* %s, i64 16" gep base);
              line (Printf.sprintf "%s.spp = bitcast i8* %s.sp to i8**" gep gep);
              line (Printf.sprintf "%s.slots = load i8*, i8** %s.spp" gep gep);
              line (Printf.sprintf "%s.addr = getelementptr inbounds i8, i8* %s.slots, i64 %d" gep gep (idx * 16));
              if loadt = "double" then begin
                line (Printf.sprintf "%s.dptr = bitcast i8* %s.addr to double*" gep gep);
                line (Printf.sprintf "%s = load double, double* %s.dptr" dst gep)
              end else if loadt = "i64" then begin
                line (Printf.sprintf "%s.iptr = bitcast i8* %s.addr to i64*" gep gep);
                line (Printf.sprintf "%s = load i64, i64* %s.iptr" dst gep)
              end else
                line (Printf.sprintf "%s.pptr = bitcast i8* %s.addr to i8**" gep gep);
              if loadt = "i8*" then
                line (Printf.sprintf "%s = load i8*, i8** %s.pptr" dst gep)
            end
          in
          let slot_store (base : string) (idx : int) (val_ty : string)
              (val_expr : string) : unit =
            let gep = Printf.sprintf "%s.slotp%d" dst idx in
            let gep2 = Printf.sprintf "%s.slotq%d" dst idx in
            let st = slot_ty val_ty in
            begin
              line (Printf.sprintf "%s.sp = getelementptr inbounds i8, i8* %s, i64 16" gep base);
              line (Printf.sprintf "%s.spp = bitcast i8* %s.sp to i8**" gep gep);
              line (Printf.sprintf "%s.slots = load i8*, i8** %s.spp" gep gep);
              line (Printf.sprintf "%s.addr = getelementptr inbounds i8, i8* %s.slots, i64 %d" gep gep (idx * 16));
              if st = "double" then begin
                line (Printf.sprintf "%s = bitcast i8* %s.addr to double*" gep2 gep);
                line (Printf.sprintf "store double %s, double* %s" val_expr gep2)
              end else if st = "i64" then begin
                line (Printf.sprintf "%s = bitcast i8* %s.addr to i64*" gep2 gep);
                line (Printf.sprintf "store i64 %s, i64* %s" val_expr gep2)
              end else
                line (Printf.sprintf "%s.pptr = bitcast i8* %s.addr to i8**" gep2 gep);
              if st = "i8*" then
                line (Printf.sprintf "store i8* %s, i8** %s.pptr" val_expr gep2)
            end
          in
          match (op.op_dialect, op.op_name) with
          | "x.core", "const" -> (
              let ty = match attr op "ty" with Some t -> t | None -> "integer" in
              let value = match attr op "value" with Some v -> v | None -> "0" in
              match ty with
              | "string" ->
                  let (id, s) = rodata_string value in
                  line
                    (Printf.sprintf
                       "%s = getelementptr inbounds [%d x i8], [%d x i8]* @.str%d, i64 0, i64 0"
                       dst (String.length s + 1) (String.length s + 1) id)
              | "boolean" ->
                  line (Printf.sprintf "%s = add i64 0, %s" dst (if value = "true" then "1" else "0"))
              | "unit" ->
                  (* Only emit a pointer null when *every* phi this
                     value feeds is pointer-typed (via flow_ty_rev on
                     the arg ids it feeds). Mixed flows keep i64. *)
                  let feeds_ptr =
                    let acc = ref false in
                    List.iteri
                      (fun bi blk ->
                        let _ = bi in
                        List.iter
                          (fun op ->
                            let tix name' =
                              match attr op name' with
                              | Some s -> int_of_string_opt s
                              | None -> None
                            in
                            let check (target : int option) (args : int list)
                                : unit =
                              match target with
                              | Some ti ->
                                  let tb = List.nth blocks ti in
                                  List.iteri
                                    (fun i src ->
                                      if src = dst_vid then
                                        let argvid = List.nth tb.blk_args i in
                                        match Hashtbl.find_opt flow_ty_rev
                                                argvid with
                                        | Some ft when lt ft = "i8*" ->
                                            acc := true
                                        | _ -> ())
                                    args
                              | None -> ()
                            in
                            match op.op_name with
                            | "goto" -> check (tix "target") op.op_operands
                            | "branch" ->
                                let tac =
                                  match attr op "then_arg_count" with
                                  | Some s ->
                                      (match int_of_string_opt s with
                                       | Some v -> v
                                       | None -> 0)
                                  | None -> 0
                                in
                                let rest =
                                  match op.op_operands with
                                  | [] -> []
                                  | _ :: r -> r
                                in
                                check (tix "then") (take_n' tac rest);
                                check (tix "else") (drop_n' tac rest)
                            | _ -> ())
                          blk.blk_ops)
                      blocks;
                    !acc
                  in
                  let eff_ty =
                    if feeds_ptr then "string" else dst_ty
                  in
                  if lt eff_ty = "i8*" then
                    line
                      (Printf.sprintf
                         "%s = getelementptr inbounds i8, i8* null, i64 0" dst)
                  else if lt eff_ty = "double" then
                    line (Printf.sprintf "%s = fadd double 0.0, 0.0" dst)
                  else line (Printf.sprintf "%s = add i64 0, 0" dst)
              | "float" ->
                  let fl =
                    if String.length value > 0
                       && value.[String.length value - 1] = '.'
                    then String.sub value 0 (String.length value - 1) ^ ".0"
                    else if String.contains value '.' || String.contains value 'e'
                         || String.contains value 'E'
                    then value
                    else value ^ ".0"
                  in
                  line (Printf.sprintf "%s = fadd double 0.0, %s" dst fl)
              | "character" ->
                  let n =
                    match int_of_string_opt value with
                    | Some v -> v
                    | None -> if value = "" then 0 else Char.code value.[0]
                  in
                  line (Printf.sprintf "%s = add i64 0, %d" dst n)
              | _ -> line (Printf.sprintf "%s = add i64 0, %s" dst value))
          | "x.core", "global" ->
              if dlt = "i8*" then line (Printf.sprintf "%s = null" dst)
              else if dlt = "double" then
                line (Printf.sprintf "%s = fadd double 0.0, 0.0" dst)
              else line (Printf.sprintf "%s = add i64 0, 0" dst)
          | "x.core", "copy" | "x.core", "await" ->
              if dlt = "i8*" then
                line (Printf.sprintf "%s = getelementptr inbounds i8, i8* %s, i64 0" dst (op1 ops))
              else if dlt = "double" then
                line (Printf.sprintf "%s = fadd double %s, 0.0" dst (op1 ops))
              else
                line (Printf.sprintf "%s = add i64 0, %s" dst (op1 ops))
          | "x.core", _
            when List.mem op.op_name
                   [ "add"; "sub"; "mul"; "div"; "rem"; "eq"; "ne"; "lt";
                     "le"; "gt"; "ge"; "and"; "or"; "concat" ] ->
              let mir = mir_op_of op op.op_name in
              let ta = ot1 operand_tys in
              let tb = ot2 operand_tys in
              let a = op1 ops and b = op2 ops in
              let is_float =
                String.starts_with ~prefix:"float" ta
                || String.starts_with ~prefix:"float" tb
              in
              if (mir = "+" || mir = "++") && (ta = "string" || tb = "string")
              then begin
                let as_str (t : string) (e : string) : string =
                  if t = "string" then e
                  else if String.starts_with ~prefix:"float" t then
                    Printf.sprintf "%%calltmp"
                  else e
                in
                let conv (t : string) (e : string) (suffix : string) : string =
                  let tmpn = dst ^ suffix in
                  if t = "string" then e
                  else if String.starts_with ~prefix:"float" t then begin
                    line (Printf.sprintf "%s = call i8* @xrt_float_string(double %s)" tmpn e);
                    tmpn
                  end else if t = "character" then begin
                    line (Printf.sprintf "%s = call i8* @xrt_char_string(i64 %s)" tmpn e);
                    tmpn
                  end else begin
                    line (Printf.sprintf "%s = call i8* @xrt_int_string(i64 %s)" tmpn e);
                    tmpn
                  end
                in
                ignore as_str;
                let sa = conv ta a ".ca" in
                let sb = conv tb b ".cb" in
                line (Printf.sprintf "%s = call i8* @xrt_string_concat(i8* %s, i8* %s)" dst sa sb)
              end
              else if ta = "string" && tb = "string"
                      && List.mem mir [ "=="; "!="; "<"; "<="; ">"; ">=" ]
              then begin
                let pred =
                  match mir with
                  | "==" -> "eq" | "!=" -> "ne" | "<" -> "slt"
                  | "<=" -> "sle" | ">" -> "sgt" | _ -> "sge"
                in
                line (Printf.sprintf "%s.cmp = call i32 @strcmp(i8* %s, i8* %s)" dst a b);
                line (Printf.sprintf "%s.c64 = sext i32 %s.cmp to i64" dst dst);
                line (Printf.sprintf "%s.tmp = icmp %s i64 %s.c64, 0" dst pred dst);
                line (Printf.sprintf "%s = zext i1 %s.tmp to i64" dst dst)
              end
              else if mir = "~" || mir = "&&" || mir = "||" then begin
                (* operands are already 0/1 i64s; and/or on i64 then
                   normalize to 0/1 (the zext expects an i1 temp) *)
                let bop = if mir = "&&" then "and" else if mir = "||" then "or" else "xor" in
                if bop = "xor" then begin
                  line (Printf.sprintf "%s = xor i64 %s, %s" dst a b)
                end else begin
                  line (Printf.sprintf "%s.raw = %s i64 %s, %s" dst bop a b);
                  line (Printf.sprintf "%s.tmp = icmp ne i64 %s.raw, 0" dst dst);
                  line (Printf.sprintf "%s = zext i1 %s.tmp to i64" dst dst)
                end
              end
              else if
                List.mem mir [ "=="; "!="; "<"; "<="; ">"; ">=" ]
              then begin
                let pred =
                  if is_float then
                    (match mir with
                     | "==" -> "oeq" | "!=" -> "one" | "<" -> "olt"
                     | "<=" -> "ole" | ">" -> "ogt" | _ -> "oge")
                  else
                    (match mir with
                     | "==" -> "eq" | "!=" -> "ne" | "<" -> "slt"
                     | "<=" -> "sle" | ">" -> "sgt" | _ -> "sge")
                in
                if is_float then begin
                  line (Printf.sprintf "%s.tmp = fcmp %s double %s, %s" dst pred a b);
                  line (Printf.sprintf "%s = zext i1 %s.tmp to i64" dst dst)
                end else begin
                  line (Printf.sprintf "%s.tmp = icmp %s i64 %s, %s" dst pred a b);
                  line (Printf.sprintf "%s = zext i1 %s.tmp to i64" dst dst)
                end
              end
              else if is_float then begin
                let fop =
                  match mir with
                  | "+" -> "fadd" | "-" -> "fsub" | "*" -> "fmul"
                  | "/" -> "fdiv" | "%" -> "frem" | other -> other
                in
                line (Printf.sprintf "%s = %s double %s, %s" dst fop a b)
              end else begin
                let iop =
                  match mir with
                  | "+" -> "add" | "-" -> "sub" | "*" -> "mul"
                  | "/" -> "sdiv" | "%" -> "srem" | other -> other
                in
                line (Printf.sprintf "%s = %s i64 %s, %s" dst iop a b)
              end
          | "x.core", "neg" ->
              if String.starts_with ~prefix:"float" (ty_of_vid (match op.op_operands with [] -> 0 | v :: _ -> v)) then
                line (Printf.sprintf "%s = fmul double %s, -1.0" dst (op1 ops))
              else
                line (Printf.sprintf "%s = sub i64 0, %s" dst (op1 ops))
          | "x.core", "not" ->
              line (Printf.sprintf "%s.tmp = icmp eq i64 %s, 0" dst (op1 ops));
              line (Printf.sprintf "%s = zext i1 %s.tmp to i64" dst dst)
          | "x.core", "bitnot" ->
              line (Printf.sprintf "%s = xor i64 %s, -1" dst (op1 ops))
          | "x.core", "len" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              if base_ty = "string" then
                line (Printf.sprintf "%s = call i64 @strlen(i8* %s)" dst (op1 ops))
              else begin
                line (Printf.sprintf "%s.p = bitcast i8* %s to i64*" dst (op1 ops));
                line (Printf.sprintf "%s = load i64, i64* %s.p" dst dst)
              end
          | "x.core", "list_push" ->
              let base_ty =
                match attr op "ty" with
                | Some t when String.starts_with ~prefix:"list<" t -> t
                | _ -> ot1 operand_tys
              in
              let is_float = c_ty_of_list_elem base_ty = "float" in
              let elem_is_ptr =
                let et = c_ty_of_list_elem base_ty in
                et = "string" || et = "term"
              in
              if is_float then
                line (Printf.sprintf "%s = call i8* @xlistf_push(i8* %s, double %s)" dst (op1 ops) (op2 ops))
              else if elem_is_ptr then begin
                let pvname = dst ^ ".pv" in
                line (Printf.sprintf "%s = ptrtoint i8* %s to i64" pvname (op2 ops));
                line (Printf.sprintf "%s = call i8* @xlisti_push(i8* %s, i64 %s)" dst (op1 ops) pvname)
              end
              else
                line (Printf.sprintf "%s = call i8* @xlisti_push(i8* %s, i64 %s)" dst (op1 ops) (op2 ops))
          | "x.core", "list_set" ->
              let base_ty =
                match attr op "base_ty" with
                | Some t -> t
                | None ->
                    (match attr op "ty" with
                     | Some t -> t
                     | None -> ot1 operand_tys)
              in
              let is_float = c_ty_of_list_elem base_ty = "float" in
              let gep = dst ^ ".gep" in
              let val_expr = op3 ops in
              begin
                if is_float then begin
                  list_data_ptr gep (op1 ops) "double";
                  line (Printf.sprintf "%s.elem = getelementptr inbounds double, double* %s, i64 %s" gep gep (op2 ops));
                  line (Printf.sprintf "store double %s, double* %s.elem" val_expr gep)
                end else begin
                  list_data_ptr gep (op1 ops) "i64";
                  line (Printf.sprintf "%s.elem = getelementptr inbounds i64, i64* %s, i64 %s" gep gep (op2 ops));
                  if c_ty_of_list_elem base_ty = "string"
                     || c_ty_of_list_elem base_ty = "term"
                  then
                    line
                      (Printf.sprintf
                         "%s.pptr = bitcast i64* %s.elem to i8**\n  store i8* %s, i8** %s.pptr"
                         gep gep val_expr gep)
                  else
                    line
                      (Printf.sprintf "store i64 %s, i64* %s.elem" val_expr gep)
                end;
                (* result is the base pointer *)
                line (Printf.sprintf "%s = getelementptr inbounds i8, i8* %s, i64 0" dst (op1 ops))
              end
          | "x.core", "index" ->
              let base_ty =
                match attr op "base_ty" with
                | Some t -> t
                | None ->
                    (match attr op "ty" with
                     | Some t when String.starts_with ~prefix:"list<" t -> t
                     | _ -> ot1 operand_tys)
              in
              if base_ty = "string" then begin
                line (Printf.sprintf "%s.p = getelementptr inbounds i8, i8* %s, i64 %s" dst (op1 ops) (op2 ops));
                line (Printf.sprintf "%s.c = load i8, i8* %s.p" dst dst);
                line (Printf.sprintf "%s = zext i8 %s.c to i64" dst dst)
              end else if String.starts_with ~prefix:"(" base_ty then begin
                let idx =
                  match op.op_operands with
                  | _ :: i :: _ ->
                      (match Hashtbl.find_opt const_vals i with
                       | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                       | None -> 0)
                  | _ -> 0
                in
                slot_load (op1 ops) idx dst_ty
              end else begin
                let is_float =
                  c_ty_of_list_elem base_ty = "float" || dst_ty = "float"
                in
                let gep = dst ^ ".gep" in
                if is_float then begin
                  list_data_ptr gep (op1 ops) "double";
                  line (Printf.sprintf "%s.elem = getelementptr inbounds double, double* %s, i64 %s" gep gep (op2 ops));
                  line (Printf.sprintf "%s = load double, double* %s.elem" dst gep)
                end else
                  (* int lists hold int64, but may also hold pointers
                     (string/term lists): bitcast based on dst type *)
                  begin
                    list_data_ptr gep (op1 ops) "i64";
                    line (Printf.sprintf "%s.elem = getelementptr inbounds i64, i64* %s, i64 %s" gep gep (op2 ops));
                    if dlt = "i8*" then begin
                      line (Printf.sprintf "%s.pptr = bitcast i64* %s.elem to i8**" dst gep);
                      line (Printf.sprintf "%s = load i8*, i8** %s.pptr" dst dst)
                    end else
                      line (Printf.sprintf "%s = load i64, i64* %s.elem" dst gep)
                  end
              end
          | "x.core", "ctor_tag" ->
              line (Printf.sprintf "%s.p = bitcast i8* %s to i64*" dst (op1 ops));
              line (Printf.sprintf "%s = load i64, i64* %s.p" dst dst)
          | "x.core", ("ctor_arg" | "field") ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              slot_load (op1 ops) idx dst_ty
          | "x.core", "field_set" ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              let value_ty =
                match attr op "value_ty" with Some t -> t | None -> "integer"
              in
              slot_store (op1 ops) idx value_ty (op2 ops);
              line (Printf.sprintf "%s = getelementptr inbounds i8, i8* %s, i64 0" dst (op1 ops))
          | "x.core", "cast" ->
              let target_ty =
                match attr op "target_ty" with
                | Some t -> lt t
                | None -> dst_ty
              in
              let from_ty =
                match attr op "from_ty" with
                | Some t -> t
                | None -> (match operand_tys with [] -> "" | t :: _ -> t)
              in
              let arg = op1 ops in
              if target_ty = "i8*" then begin
                if from_ty = "character" then
                  line (Printf.sprintf "%s = call i8* @xrt_char_string(i64 %s)" dst arg)
                else if String.starts_with ~prefix:"float" from_ty then
                  line (Printf.sprintf "%s = call i8* @xrt_float_string(double %s)" dst arg)
                else if from_ty = "string" then
                  line (Printf.sprintf "%s = add i8* %s, null" dst arg)
                else if from_ty = "boolean" then begin
                  let (tid, _) = rodata_string "true" in
                  let (fid, _) = rodata_string "false" in
                  line (Printf.sprintf "%s.c = icmp ne i64 %s, 0" dst arg);
                  line (Printf.sprintf "%s = select i1 %s.c, i8* getelementptr inbounds ([4 x i8], [4 x i8]* @.str%d, i64 0, i64 0), i8* getelementptr inbounds ([6 x i8], [6 x i8]* @.str%d, i64 0, i64 0)" dst dst tid fid)
                end else
                  line (Printf.sprintf "%s = call i8* @xrt_int_string(i64 %s)" dst arg)
              end else if target_ty = "double" then begin
                if from_ty = "string" then
                  line (Printf.sprintf "%s = call double @xrt_string_to_float(i8* %s)" dst arg)
                else if String.starts_with ~prefix:"float" from_ty then
                  line (Printf.sprintf "%s = fadd double %s, 0.0" dst arg)
                else
                  line (Printf.sprintf "%s = sitofp i64 %s to double" dst arg)
              end else begin
                if from_ty = "string" then
                  line (Printf.sprintf "%s = call i64 @xrt_string_to_int(i8* %s)" dst arg)
                else if String.starts_with ~prefix:"float" from_ty then
                  line (Printf.sprintf "%s = fptosi double %s to i64" dst arg)
                else
                  line (Printf.sprintf "%s = add i64 0, %s" dst arg)
              end
          | "x.core", "call" ->
              let callee =
                match callee_name globals op with
                | Some n -> strip_fn_prefix n
                | None -> "<unknown>"
              in
              let args = match ops with _ :: rest -> rest | [] -> [] in
              let arg_tys =
                match operand_tys with _ :: rest -> rest | [] -> []
              in
              if String.starts_with ~prefix:"effect:" callee then
                fail ("LLVM backend: effect call not supported: " ^ callee)
              else if callee = "sqrt" then
                line (Printf.sprintf "%s = call double @sqrt(double %s)" dst (match args with [] -> "0.0" | x :: _ -> x))
              else if callee = "floor" then
                line (Printf.sprintf "%s = call double @floor(double %s)" dst (match args with [] -> "0.0" | x :: _ -> x))
              else if callee = "fabs" then
                line (Printf.sprintf "%s = call double @fabs(double %s)" dst (match args with [] -> "0.0" | x :: _ -> x))
              else if callee = "println" || callee = "print" then begin
                let newline = callee = "println" in
                let at = match arg_tys with [] -> "" | t :: _ -> t in
                let (fid, fs) =
                  if at = "string" then rodata_string "%s"
                  else if String.starts_with ~prefix:"float" at then rodata_string "%f"
                  else rodata_string "%lld"
                in
                ignore fid;
                let _fids =
                  if at = "string" then rodata_string "%s"
                  else if String.starts_with ~prefix:"float" at then rodata_string "%f"
                  else rodata_string "%lld"
                in
                let fmt_ty_len = String.length fs + 1 in
                let fmt_ptr =
                  Printf.sprintf "getelementptr inbounds ([%d x i8], [%d x i8]* @.str%d, i64 0, i64 0)" fmt_ty_len fmt_ty_len fid
                in
                let arg_expr =
                  match args with [] -> "0" | x :: _ -> x
                in
                if at = "string" then
                  line (Printf.sprintf "call i32 (i8*, ...) @printf(i8* %s, i8* %s)" fmt_ptr arg_expr)
                else if String.starts_with ~prefix:"float" at then
                  line (Printf.sprintf "call i32 (i8*, ...) @printf(i8* %s, double %s)" fmt_ptr arg_expr)
                else
                  line (Printf.sprintf "call i32 (i8*, ...) @printf(i8* %s, i64 %s)" fmt_ptr arg_expr);
                if newline then begin
                  let (nid, ns) = rodata_string "\n" in
                  ignore ns;
                  line
                    (Printf.sprintf
                       "call i32 (i8*, ...) @printf(i8* getelementptr inbounds ([2 x i8], [2 x i8]* @.str%d, i64 0, i64 0))"
                       nid)
                end;
                if dlt = "i8*" then
                  line (Printf.sprintf "%s = null" dst)
                else if dlt = "double" then
                  line (Printf.sprintf "%s = fadd double 0.0, 0.0" dst)
                else
                  line (Printf.sprintf "%s = add i64 0, 0" dst)
              end else if callee = "read_line" then
                line (Printf.sprintf "%s = call i8* @xrt_read_line()" dst)
              else begin
                let cname = if callee = "main" then "x_main" else callee in
                let args_str =
                  String.concat ", "
                    (List.map2 (fun t v -> at t v) arg_tys args)
                in
                line (Printf.sprintf "%s = call %s @%s(%s)" dst dlt cname args_str)
              end
          | "x.rc", "alloc" ->
              let kind =
                match attr op "alloc_kind" with
                | Some k -> k
                | None -> op.op_name
              in
              (match kind with
               | "aggregate_list" ->
                   let elem_ty =
                     c_ty_of_list_elem dst_ty
                   in
                   let is_float = elem_ty = "float" in
                   let ctor =
                     if is_float then "xlistf_new" else "xlisti_new"
                   in
                   line (Printf.sprintf "%s = call i8* @%s(i64 %d)" dst ctor (List.length ops));
                   List.iteri
                     (fun i operand ->
                       let gep = Printf.sprintf "%s.initarr%d" dst i in
                       if is_float then begin
                         list_data_ptr gep dst "double";
                         line (Printf.sprintf "%s.elem = getelementptr inbounds double, double* %s, i64 %d" gep gep i);
                         line (Printf.sprintf "store double %s, double* %s.elem" operand gep)
                       end else begin
                         list_data_ptr gep dst "i64";
                         line (Printf.sprintf "%s.elem = getelementptr inbounds i64, i64* %s, i64 %d" gep gep i);
                         if elem_ty = "string" || elem_ty = "term" then
                           line
                             (Printf.sprintf
                                "%s.pptr = bitcast i64* %s.elem to i8**\n  store i8* %s, i8** %s.pptr"
                                gep gep operand gep)
                         else
                           line
                             (Printf.sprintf "store i64 %s, i64* %s.elem" operand gep)
                       end)
                     ops
               | "ctor" | "aggregate_record" ->
                   let tag =
                     match attr op "tag_id" with Some t -> t | None -> "0"
                   in
                   let arg_tys =
                     match attr op (if kind = "ctor" then "arg_tys" else "field_tys") with
                     | Some s -> String.split_on_char ';' s
                     | None -> []
                   in
                   let indices =
                     if kind = "ctor" then List.init (List.length ops) (fun i -> i)
                     else
                       (match attr op "field_indices" with
                        | Some s ->
                            List.filter_map int_of_string_opt
                              (String.split_on_char ',' s)
                        | None -> List.init (List.length ops) (fun i -> i))
                   in
                   let nslots =
                     List.fold_left max 0 (List.map succ indices)
                   in
                   begin
                     line (Printf.sprintf "%s = call i8* @xterm_new(i64 %s, i64 %d)" dst tag nslots);
                     List.iteri
                       (fun i operand ->
                         let slot = try List.nth indices i with _ -> i in
                         let vty = try List.nth arg_tys i with _ -> "integer" in
                         slot_store dst slot vty operand)
                       ops
                   end
               | other ->
                   fail ("LLVM backend: unsupported alloc kind " ^ other))
          | "x.rc", ("retain" | "release" | "reuse") -> ()
          | "x.core", "goto" -> (
              match attr op "target" with
              | Some s -> line (Printf.sprintf "br label %%bb%s" s)
              | None -> fail "LLVM backend: goto without target")
          | "x.core", "branch" -> (
              let tt = match attr op "then" with Some s -> s | None -> "0" in
              let et = match attr op "else" with Some s -> s | None -> "0" in
              let cond = Printf.sprintf "%%br%d.%d" bi oi in
              line (Printf.sprintf "%s = icmp ne i64 %s, 0" cond (op1 ops));
              line (Printf.sprintf "br i1 %s, label %%bb%s, label %%bb%s" cond tt et))
          | "x.core", "return" -> (
              match ops with
              | [] -> line (Printf.sprintf "ret %s 0" dlt)
              | x :: _ -> line (Printf.sprintf "ret %s %s" (lt ret_ty_str) x))
          | "x.core", "unreachable" -> line "unreachable"
          | "x.core", "func" -> ()
          | dialect, opname ->
              fail
                (Printf.sprintf "LLVM backend: unsupported op %s.%s in %s (bb%d op %d)"
                   dialect opname name bi oi)
          end)
        blk.blk_ops)
    blocks;
  Buffer.add_string buf "}\n\n";
  match !err with Some e -> Error e | None -> Ok (Buffer.contents buf)

(** C runtime source for the LLVM backend: the same heap helpers as the
    C backend (see [c_runtime_preamble]), emitted as a separate
    compilation unit so `zig cc` compiles the .ll and this C file
    together / the driver links both. *)
let llvm_c_runtime : string =
  "#define _GNU_SOURCE 1\n#include <stdint.h>\n#include <stdio.h>\n#include <stdlib.h>\n#include <string.h>\n#include <math.h>\n"
  ^ cruntime_body

let emit_llvm (target : X_abi.target) (m : module_) :
    (string, backend_error) result =
  let globals = global_names m in
  let rodata : (string, int * string) Hashtbl.t = Hashtbl.create 31 in
  let rodata_next = ref 0 in
  let rec go acc = function
    | [] ->
        let strs =
          Hashtbl.fold (fun _ (id, s) acc -> (id, s) :: acc) rodata []
          |> List.sort (fun (a, _) (b, _) -> compare a b)
        in
        let rodata_lines =
          String.concat ""
            (List.map
               (fun (id, s) ->
                 Printf.sprintf
                   "@.str%d = private unnamed_addr constant [%d x i8] c\"%s\\00\"\n"
                   id (String.length s + 1) (ll_escape s))
               strs)
        in
        (* main wrapper: C runtime main() expects user main as x_main;
           the generated program's entry is `main` returning i32 *)
        let has_main =
          List.exists (fun f -> func_name f = "main") (func_ops m)
        in
        let wrapper =
          if has_main then
            "\ndefine i32 @main() {\nentry:\n  call i64 @x_main()\n  ret i32 0\n}\n"
          else ""
        in
        Ok
          (Printf.sprintf
             "; generated by x-codegen (LLVM text backend) from XIR\n\
              target triple = \"%s\"\n%s%s%s%s%s"
             target.triple
             (String.concat ""
                (List.map
                   (fun (id, s) ->
                     Printf.sprintf
                       "@.str%d = private unnamed_addr constant [%d x i8] c\"%s\\00\"\n"
                       id (String.length s + 1) (ll_escape s))
                   strs))
             ll_runtime_declares
             (String.concat "" (List.rev acc))
             wrapper
             "")
    | f :: rest -> (
        match emit_llvm_func_full globals f rodata rodata_next with
        | Error e -> Error e
        | Ok s -> go (s :: acc) rest)
  in
  go [] (func_ops m)

(** {1 JavaScript backend: state-machine structured fallback} *)

let js_escape (s : string) : string =
  let b = Buffer.create (String.length s + 8) in
  Buffer.add_char b '"';
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c when Char.code c < 32 ->
          Buffer.add_string b (Printf.sprintf "\\u%04x" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b

let emit_js_func (globals : (int, string) Hashtbl.t) (fop : operation) :
    (string, backend_error) result =
  let name = func_name fop in
  let params = func_params fop in
  let blocks = func_region fop in
  let buf = Buffer.create 2048 in
  let err = ref None in
  let fail msg = if !err = None then err := Some msg in
  (* collect all values: params, block args, results *)
  let values : (int, unit) Hashtbl.t = Hashtbl.create 31 in
  List.iter (fun v -> Hashtbl.replace values v ()) params;
  List.iter
    (fun blk ->
      List.iter (fun v -> Hashtbl.replace values v ()) blk.blk_args;
      List.iter
        (fun op -> List.iter (fun v -> Hashtbl.replace values v ()) op.op_results)
        blk.blk_ops)
    blocks;
  let value_list =
    Hashtbl.fold (fun k _ acc -> k :: acc) values []
    |> List.sort compare
  in
  Buffer.add_string buf
    (Printf.sprintf "function %s(%s) {\n" name
       (String.concat ", " (List.map vid params)));
  Buffer.add_string buf
    (Printf.sprintf "  let %s;\n"
       (String.concat ", "
          (List.map (fun v -> vid v ^ " = 0") value_list)));
  Buffer.add_string buf "  let pc = 0;\n  while (true) {\n    switch (pc) {\n";
  List.iteri
    (fun bi blk ->
      Buffer.add_string buf
        (Printf.sprintf "      case %d: {\n" bi);
      List.iteri
        (fun oi op ->
          if !err = None then begin
          let dst =
            match first_result op with Some v -> vid v | None -> ""
          in
          let ops = List.map vid op.op_operands in
          let op1 = function [] -> "0" | x :: _ -> x in
          let op2 = function [] -> "0" | _ :: x :: _ -> x | _ -> "0" in
          match (op.op_dialect, op.op_name) with
          | "x.core", "const" ->
              let ty = match attr op "ty" with Some t -> t | None -> "integer" in
              let value = match attr op "value" with Some v -> v | None -> "0" in
              let lit =
                match ty with
                | "string" -> js_escape value
                | "boolean" -> if value = "true" then "true" else "false"
                | "unit" -> "0"
                | _ -> value
              in
              Buffer.add_string buf
                (Printf.sprintf "        %s = %s;\n" dst lit)
          | "x.core", "global" ->
              Buffer.add_string buf
                (Printf.sprintf "        %s = 0;\n" dst)
          | "x.core", "copy" ->
              Buffer.add_string buf
                (Printf.sprintf "        %s = %s;\n" dst (op1 ops))
          | "x.core", _
            when List.mem op.op_name
                   [ "add"; "sub"; "mul"; "div"; "rem"; "eq"; "ne"; "lt";
                     "le"; "gt"; "ge"; "and"; "or"; "concat" ] ->
              let mir = mir_op_of op op.op_name in
              let jsop =
                match mir with
                | "===" -> "==="
                | "!=" -> "!== "
                | "&&" -> "&&"
                | "||" -> "||"
                | "++" -> "+"
                | other -> c_binop other
              in
              let jsop = if mir = "==" then "===" else if mir = "!=" then "!==" else jsop in
              Buffer.add_string buf
                (Printf.sprintf "        %s = (%s %s %s);\n" dst
                   (op1 ops) jsop (op2 ops))
          | "x.core", "neg" ->
              Buffer.add_string buf
                (Printf.sprintf "        %s = -%s;\n" dst (op1 ops))
          | "x.core", "not" ->
              Buffer.add_string buf
                (Printf.sprintf "        %s = !%s;\n" dst (op1 ops))
          | "x.core", "call" ->
              let callee =
                match callee_name globals op with
                | Some n -> strip_fn_prefix n
                | None -> "<unknown>"
              in
              let args = match ops with _ :: rest -> rest | [] -> [] in
              if callee = "println" then
                Buffer.add_string buf
                  (Printf.sprintf "        console.log(%s);\n        %s = 0;\n"
                     (op1 args) dst)
              else
                Buffer.add_string buf
                  (Printf.sprintf "        %s = %s(%s);\n" dst callee
                     (String.concat ", " args))
          | "x.rc", ("retain" | "release" | "reuse" | "alloc") ->
              Buffer.add_string buf "        /* x.rc */\n"
          | "x.core", "goto" -> (
              match attr op "target" with
              | Some ts -> (
                  match int_of_string_opt ts with
                  | Some ti ->
                      let tb = List.nth blocks ti in
                      List.iter2
                        (fun argvid src ->
                          Buffer.add_string buf
                            (Printf.sprintf "        %s = %s;\n" (vid argvid) (vid src)))
                        tb.blk_args op.op_operands;
                      Buffer.add_string buf
                        (Printf.sprintf "        pc = %d; break;\n" ti)
                  | None -> fail "JS backend: bad goto target")
              | None -> fail "JS backend: goto without target")
          | "x.core", "branch" -> (
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let then_args =
                match op.op_operands with
                | [] -> []
                | _ :: rest ->
                    let rec tk n l =
                      if n <= 0 then [] else match l with [] -> [] | x :: xs -> x :: tk (n - 1) xs
                    in
                    tk tac rest
              in
              let else_args =
                match op.op_operands with
                | [] -> []
                | _ :: rest ->
                    let rec dr n l =
                      if n <= 0 then l else match l with [] -> [] | _ :: xs -> dr (n - 1) xs
                    in
                    dr tac rest
              in
              let tt = match attr op "then" with Some s -> s | None -> "0" in
              let et = match attr op "else" with Some s -> s | None -> "0" in
              Buffer.add_string buf
                (Printf.sprintf "        if (%s) {\n" (op1 ops));
              (match int_of_string_opt tt with
               | Some ti ->
                   let tb = List.nth blocks ti in
                   List.iter2
                     (fun argvid src ->
                       Buffer.add_string buf
                         (Printf.sprintf "          %s = %s;\n" (vid argvid) (vid src)))
                     tb.blk_args then_args;
                   Buffer.add_string buf
                     (Printf.sprintf "          pc = %d;\n" ti)
               | None -> fail "JS backend: bad branch target");
              Buffer.add_string buf "        } else {\n";
              (match int_of_string_opt et with
               | Some ti ->
                   let tb = List.nth blocks ti in
                   List.iter2
                     (fun argvid src ->
                       Buffer.add_string buf
                         (Printf.sprintf "          %s = %s;\n" (vid argvid) (vid src)))
                     tb.blk_args else_args;
                   Buffer.add_string buf
                     (Printf.sprintf "          pc = %d;\n" ti)
               | None -> fail "JS backend: bad branch target");
              Buffer.add_string buf "        }\n        break;\n")
          | "x.core", "return" ->
              (match ops with
               | [] -> Buffer.add_string buf "        return 0;\n"
               | x :: _ ->
                   Buffer.add_string buf
                     (Printf.sprintf "        return %s;\n" x))
          | "x.core", "unreachable" ->
              Buffer.add_string buf "        throw new Error(\"unreachable\");\n"
          | "x.core", ("field" | "index" | "aggregate_list"
                        | "aggregate_record" | "ctor" | "await") ->
              fail
                (Printf.sprintf "JS backend: unsupported op x.core.%s in %s (bb%d op %d)"
                   op.op_name name bi oi)
          | "x.core", "func" -> ()
          | dialect, opname ->
              fail
                (Printf.sprintf "JS backend: unsupported op %s.%s in %s"
                   dialect opname name)
          end)
        blk.blk_ops;
      Buffer.add_string buf "      }\n")
    blocks;
  Buffer.add_string buf
    "      default: throw new Error(\"bad pc\");\n    }\n  }\n}\n\n";
  match !err with Some e -> Error e | None -> Ok (Buffer.contents buf)

(** {1 JavaScript / TypeScript backend: full-op pc-dispatch (supersedes the
    scalar-subset [emit_js_func] above, which is retained for reference) } *)

let js_is_keyword (s : string) : bool =
  List.mem s
    [ "break"; "case"; "catch"; "class"; "const"; "continue"; "debugger";
      "default"; "delete"; "do"; "else"; "export"; "extends"; "false";
      "finally"; "for"; "function"; "if"; "import"; "in"; "instanceof";
      "new"; "null"; "return"; "super"; "switch"; "this"; "throw"; "true";
      "try"; "typeof"; "var"; "void"; "while"; "with"; "yield"; "let";
      "static"; "await"; "async"; "get"; "set"; "of" ]

let js_name (n : string) : string =
  let valid =
    n <> ""
    && String.for_all
         (fun c ->
           (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
           || (c >= '0' && c <= '9') || c = '_' || c = '$')
         n
    && not (n.[0] >= '0' && n.[0] <= '9')
  in
  if n = "main" then "x_main"
  else if valid && not (js_is_keyword n) then n
  else "x_" ^ n

let js_is_float_ty (t : string) : bool = String.starts_with ~prefix:"float" t

let js_is_int_ty (t : string) : bool =
  List.mem t [ "integer"; "boolean"; "character"; "unit"; "dynamic" ]
  || String.starts_with ~prefix:"'" t

let js_default (ty : string) : string =
  if js_is_float_ty ty then "0"
  else if ty = "string" then "\"\""
  else if ty = "boolean" then "false"
  else if String.starts_with ~prefix:"list<" ty then "[]"
  else "0n"

let js_runtime_preamble =
  "\"use strict\";\n\
   // generated by x-codegen (JS backend) from XIR. Ints are BigInt.\n\
   function _fmtf(v) { let s = String(v); return s.endsWith('.0') ? s.slice(0, -2) : s; }\n\
   function _disp(v) {\n\
   \  if (typeof v === 'bigint') return v.toString();\n\
   \  if (typeof v === 'boolean') return v ? 'true' : 'false';\n\
   \  if (typeof v === 'number') return _fmtf(v);\n\
   \  if (typeof v === 'string') return v;\n\
   \  if (v === undefined || v === null) return '0';\n\
   \  return String(v);\n}\n\
   function _tdiv(a, b) { const q = a / b; return (a < 0n) !== (b < 0n) && a % b !== 0n ? q - 1n : q; }\n\
   function _trem(a, b) { return a - _tdiv(a, b) * b; }\n\
   function _toint(s) {\n\
   \  s = String(s).replace(/^\\s+/, '');\n\
   \  let neg = false;\n\
   \  if (s[0] === '-' || s[0] === '+') { neg = s[0] === '-'; s = s.slice(1); }\n\
   \  let d = '';\n\
   \  for (const ch of s) { if (ch >= '0' && ch <= '9') d += ch; else break; }\n\
   \  const v = d ? BigInt(d) : 0n;\n\
   \  return neg ? -v : v;\n}\n\
   function _tofloat(s) { const v = parseFloat(String(s)); return isNaN(v) ? 0 : v; }\n\
   function _fromcode(c) {\n\
   \  if (c < 0n || c > 1114111n) return '?';\n\
   \  return String.fromCodePoint(Number(c));\n}\n\
   function _chr_at(s, i) {\n\
   \  const n = Number(i);\n\
   \  return (n >= 0 && n < s.length) ? BigInt(s.charCodeAt(n)) : 0n;\n}\n\
   let _stdin_lines = null;\n\
   let _stdin_pos = 0;\n\
   function _readline() {\n\
   \  if (_stdin_lines === null) {\n\
   \    _stdin_lines = require('fs').readFileSync(0, 'utf8').split('\\n');\n\
   \  }\n\
   \  if (_stdin_pos >= _stdin_lines.length) return '';\n\
   \  return _stdin_lines[_stdin_pos++];\n}\n\n"

let js_runtime_preamble_ts =
  "// generated by x-codegen (TS backend) from XIR. Ints are BigInt.\n\
   function _fmtf(v: number): string { const s = String(v); return s.endsWith('.0') ? s.slice(0, -2) : s; }\n\
   function _disp(v: any): string {\n\
   \  if (typeof v === 'bigint') return v.toString();\n\
   \  if (typeof v === 'boolean') return v ? 'true' : 'false';\n\
   \  if (typeof v === 'number') return _fmtf(v);\n\
   \  if (typeof v === 'string') return v;\n\
   \  if (v === undefined || v === null) return '0';\n\
   \  return String(v);\n}\n\
   function _tdiv(a: bigint, b: bigint): bigint { const q = a / b; return (a < 0n) !== (b < 0n) && a % b !== 0n ? q - 1n : q; }\n\
   function _trem(a: bigint, b: bigint): bigint { return a - _tdiv(a, b) * b; }\n\
   function _toint(s: any): bigint {\n\
   \  let t = String(s).replace(/^\\s+/, '');\n\
   \  let neg = false;\n\
   \  if (t[0] === '-' || t[0] === '+') { neg = t[0] === '-'; t = t.slice(1); }\n\
   \  let d = '';\n\
   \  for (const ch of t) { if (ch >= '0' && ch <= '9') d += ch; else break; }\n\
   \  const v = d ? BigInt(d) : 0n;\n\
   \  return neg ? -v : v;\n}\n\
   function _tofloat(s: any): number { const v = parseFloat(String(s)); return isNaN(v) ? 0 : v; }\n\
   function _fromcode(c: bigint): string {\n\
   \  if (c < 0n || c > 1114111n) return '?';\n\
   \  return String.fromCodePoint(Number(c));\n}\n\
   function _chr_at(s: string, i: bigint): bigint {\n\
   \  const n = Number(i);\n\
   \  return (n >= 0 && n < s.length) ? BigInt(s.charCodeAt(n)) : 0n;\n}\n\
   let _stdin_lines: string[] | null = null;\n\
   let _stdin_pos = 0;\n\
   async function _init_stdin(): Promise<void> {\n\
   \  if (_stdin_lines !== null) return;\n\
   \  const g: any = globalThis as any;\n\
   \  if (g.Bun && g.Bun.stdin) {\n\
   \    const t: string = await g.Bun.stdin.text();\n\
   \    _stdin_lines = t.split('\\n');\n\
   \  } else if (g.process) {\n\
   \    const chunks: any[] = [];\n\
   \    for await (const ch of g.process.stdin) chunks.push(ch);\n\
   \    _stdin_lines = Buffer.concat(chunks).toString('utf8').split('\\n');\n\
   \  } else {\n    _stdin_lines = [];\n  }\n}\n\
   function _readline(): string {\n\
   \  if (_stdin_lines === null || _stdin_pos >= _stdin_lines.length) return '';\n\
   \  return _stdin_lines[_stdin_pos++];\n}\n\n"

let emit_js_func_full ~(ts : bool)
    (globals : (int, string) Hashtbl.t) (fop : operation) :
    (string, backend_error) result =
  let name = func_name fop in
  let params = func_params fop in
  let blocks = func_region fop in
  let ty_map : (int, string) Hashtbl.t = Hashtbl.create 63 in
  List.iter
    (fun (k, v) ->
      if String.starts_with ~prefix:"local_ty_" k then
        match int_of_string_opt
                (String.sub k 9 (String.length k - 9)) with
        | Some id -> Hashtbl.replace ty_map id v
        | None -> ())
    fop.op_attrs;
  let const_vals : (int, string) Hashtbl.t = Hashtbl.create 31 in
  List.iter
    (fun blk ->
      List.iter
        (fun op ->
          (match (attr op "ty", op.op_results) with
           | Some t, id :: _ ->
               if not (Hashtbl.mem ty_map id) then
                 Hashtbl.replace ty_map id t
           | _ -> ());
          if op.op_name = "const" then
            match (attr op "value", op.op_results) with
            | Some v, id :: _ -> Hashtbl.replace const_vals id v
            | _ -> ())
        blk.blk_ops)
    blocks;
  let ty_of_vid (v : int) : string =
    match Hashtbl.find_opt ty_map v with Some t -> t | None -> "integer"
  in
  let buf = Buffer.create 4096 in
  let err = ref None in
  let fail msg = if !err = None then err := Some msg in
  let emit_conv (t : string) (e : string) : string =
    if js_is_float_ty t then Printf.sprintf "Number(%s)" e
    else if js_is_int_ty t then Printf.sprintf "BigInt(%s)" e
    else e
  in
  let as_string_js (t : string) (e : string) : string =
    if t = "string" then e
    else if js_is_float_ty t then Printf.sprintf "_fmtf(Number(%s))" e
    else if t = "character" then Printf.sprintf "_fromcode(%s)" e
    else if t = "boolean" then
      Printf.sprintf "(%s ? 'true' : 'false')" e
    else Printf.sprintf "_disp(%s)" e
  in
  let values : (int, unit) Hashtbl.t = Hashtbl.create 31 in
  List.iter (fun v -> Hashtbl.replace values v ()) params;
  List.iter
    (fun blk ->
      List.iter (fun v -> Hashtbl.replace values v ()) blk.blk_args;
      List.iter
        (fun op -> List.iter (fun v -> Hashtbl.replace values v ()) op.op_results)
        blk.blk_ops)
    blocks;
  let param_set : (int, unit) Hashtbl.t = Hashtbl.create 7 in
  List.iter (fun v -> Hashtbl.replace param_set v ()) params;
  let value_list =
    Hashtbl.fold (fun k _ acc -> k :: acc) values [] |> List.sort compare
  in
  let annot (t : string) : string =
    if ts then
      if js_is_float_ty t then ": number"
      else if js_is_int_ty t then ": bigint"
      else if t = "boolean" then ": boolean"
      else if t = "string" then ": string"
      else ": any"
    else ""
  in
  Buffer.add_string buf
    (Printf.sprintf "function %s(%s)%s {\n" (js_name name)
       (String.concat ", "
          (List.map
             (fun v -> vid v ^ annot (ty_of_vid v)) params))
       (if ts then ": any" else ""));
  List.iter
    (fun v ->
      if not (Hashtbl.mem param_set v) then
        Buffer.add_string buf
          (Printf.sprintf "  let %s%s = %s;\n" (vid v) (annot (ty_of_vid v))
             (js_default (ty_of_vid v))))
    value_list;
  Buffer.add_string buf "  let pc = 0;\n  while (true) {\n    switch (pc) {\n";
  List.iteri
    (fun bi blk ->
      Buffer.add_string buf (Printf.sprintf "      case %d: {\n" bi);
      let ind = "        " in
      let emit_phi_assigns (target : int) (args : int list) (pfx : string) : unit =
        let tb = List.nth blocks target in
        begin
          List.iteri
            (fun i src ->
              Buffer.add_string buf
                (Printf.sprintf "%sconst _t%d = %s;\n" pfx i (vid src)))
            args;
          List.iteri
            (fun i _ ->
              let argvid = List.nth tb.blk_args i in
              Buffer.add_string buf
                (Printf.sprintf "%s%s = _t%d;\n" pfx (vid argvid) i))
            (List.mapi (fun i _ -> i) args);
          Buffer.add_string buf (Printf.sprintf "%spc = %d;\n" pfx target)
        end
      in
      List.iteri
        (fun oi op ->
          if !err = None then begin
          let dst =
            match first_result op with Some v -> vid v | None -> "0n"
          in
          let dst_vid =
            match first_result op with Some v -> v | None -> 0
          in
          let operands = List.map vid op.op_operands in
          let operand_tys = List.map ty_of_vid op.op_operands in
          let op1 = function [] -> "0n" | x :: _ -> x in
          let op2 = function [] -> "0n" | _ :: x :: _ -> x | _ -> "0n" in
          let op3 = function [] -> "0n" | _ :: _ :: x :: _ -> x | _ -> "0n" in
          let line s = Buffer.add_string buf (ind ^ s ^ "\n") in
          match (op.op_dialect, op.op_name) with
          | "x.core", "const" ->
              let ty = match attr op "ty" with Some t -> t | None -> "integer" in
              let value = match attr op "value" with Some v -> v | None -> "0" in
              let lit =
                match ty with
                | "string" -> js_escape value
                | "boolean" -> if value = "true" then "true" else "false"
                | "unit" -> "0n"
                | "float" ->
                    if String.contains value '.' || String.contains value 'e'
                       || String.contains value 'E'
                    then value
                    else value ^ ".0"
                | "character" -> (
                    match int_of_string_opt value with
                    | Some n -> string_of_int n ^ "n"
                    | None ->
                        string_of_int
                          (if value = "" then 0 else Char.code value.[0])
                        ^ "n")
                | _ -> value ^ "n"
              in
              line (Printf.sprintf "%s = %s;" dst lit)
          | "x.core", "global" ->
              line (Printf.sprintf "%s = %s;" dst (js_default (ty_of_vid dst_vid)))
          | "x.core", "copy" | "x.core", "await" ->
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", _
            when List.mem op.op_name
                   [ "add"; "sub"; "mul"; "div"; "rem"; "eq"; "ne"; "lt";
                     "le"; "gt"; "ge"; "and"; "or"; "concat" ] ->
              let mir = mir_op_of op op.op_name in
              let ta = match operand_tys with [] -> "" | t :: _ -> t in
              let tb = match operand_tys with _ :: t :: _ -> t | _ -> "" in
              let a = op1 operands and b = op2 operands in
              let is_float = js_is_float_ty ta || js_is_float_ty tb in
              let both_str = ta = "string" && tb = "string" in
              let expr =
                if (mir = "+" || mir = "++") && (ta = "string" || tb = "string")
                then
                  Printf.sprintf "(%s + %s)"
                    (as_string_js ta a) (as_string_js tb b)
                else if mir = "&&" then
                  Printf.sprintf "(%s && %s)" a b
                else if mir = "||" then
                  Printf.sprintf "(%s || %s)" a b
                else if mir = "==" || mir = "!=" then
                  Printf.sprintf "(%s %s %s)" a
                    (if mir = "==" then "===" else "!==")
                    b
                else if mir = "<" || mir = "<=" || mir = ">" || mir = ">=" then
                  if both_str then
                    Printf.sprintf "(%s %s %s)" a (c_binop mir) b
                  else
                    let ca =
                      if is_float then Printf.sprintf "Number(%s)" a
                      else Printf.sprintf "BigInt(%s)" a
                    in
                    let cb =
                      if is_float then Printf.sprintf "Number(%s)" b
                      else Printf.sprintf "BigInt(%s)" b
                    in
                    Printf.sprintf "(%s %s %s)" ca (c_binop mir) cb
                else if is_float then
                  let fa = Printf.sprintf "Number(%s)" a
                  and fb = Printf.sprintf "Number(%s)" b in
                  Printf.sprintf "(%s %s %s)" fa (c_binop mir) fb
                else if mir = "/" then
                  Printf.sprintf "_tdiv(BigInt(%s), BigInt(%s))" a b
                else if mir = "%" then
                  Printf.sprintf "_trem(BigInt(%s), BigInt(%s))" a b
                else
                  Printf.sprintf "(BigInt(%s) %s BigInt(%s))" a (c_binop mir) b
              in
              line (Printf.sprintf "%s = %s;" dst expr)
          | "x.core", "neg" ->
              if js_is_float_ty (match operand_tys with [] -> "" | t :: _ -> t)
              then line (Printf.sprintf "%s = -Number(%s);" dst (op1 operands))
              else line (Printf.sprintf "%s = -BigInt(%s);" dst (op1 operands))
          | "x.core", "not" ->
              line (Printf.sprintf "%s = !%s;" dst (op1 operands))
          | "x.core", "bitnot" ->
              line (Printf.sprintf "%s = ~BigInt(%s);" dst (op1 operands))
          | "x.core", "len" ->
              line (Printf.sprintf "%s = BigInt(%s.length);" dst (op1 operands))
          | "x.core", "list_push" ->
              line (Printf.sprintf "%s.push(%s);" (op1 operands) (op2 operands));
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", "list_set" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              line
                (Printf.sprintf "%s[Number(%s)] = %s;" (op1 operands)
                   (op2 operands)
                   (emit_conv (c_ty_of_list_elem base_ty) (op3 operands)));
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", "index" ->
              let base_ty =
                match attr op "base_ty" with
                | Some t -> t
                | None -> (match operand_tys with [] -> "" | t :: _ -> t)
              in
              if base_ty = "string" then
                line (Printf.sprintf "%s = _chr_at(%s, %s);" dst (op1 operands) (op2 operands))
              else if String.starts_with ~prefix:"(" base_ty then begin
                let idx =
                  match op.op_operands with
                  | _ :: i :: _ ->
                      (match Hashtbl.find_opt const_vals i with
                       | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                       | None -> 0)
                  | _ -> 0
                in
                line
                  (Printf.sprintf "%s = %s;" dst
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf "%s.slots[%d]" (op1 operands) idx)))
              end else
                line
                  (Printf.sprintf "%s = %s;" dst
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf "%s[Number(%s)] ?? %s"
                           (op1 operands) (op2 operands)
                           (js_default (ty_of_vid dst_vid)))))
          | "x.core", "ctor_tag" ->
              line (Printf.sprintf "%s = BigInt(%s.tag);" dst (op1 operands))
          | "x.core", ("ctor_arg" | "field") ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              line
                (Printf.sprintf "%s = %s;" dst
                   (emit_conv (ty_of_vid dst_vid)
                      (Printf.sprintf "%s.slots[%d]" (op1 operands) idx)))
          | "x.core", "field_set" ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              let value_ty =
                match attr op "value_ty" with Some t -> t | None -> "integer"
              in
              line
                (Printf.sprintf "%s.slots[%d] = %s;" (op1 operands) idx
                   (emit_conv value_ty (op2 operands)));
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", "cast" ->
              let target_ty = ty_of_vid dst_vid in
              let from_ty =
                match attr op "from_ty" with Some t -> t | None -> ""
              in
              let arg = op1 operands in
              let expr =
                if target_ty = "string" then as_string_js from_ty arg
                else if js_is_float_ty target_ty then
                  if from_ty = "string" then Printf.sprintf "_tofloat(%s)" arg
                  else Printf.sprintf "Number(%s)" arg
                else if js_is_int_ty target_ty then
                  if from_ty = "string" then Printf.sprintf "_toint(%s)" arg
                  else Printf.sprintf "BigInt(%s)" arg
                else arg
              in
              line (Printf.sprintf "%s = %s;" dst expr)
          | "x.core", "call" ->
              let callee =
                match callee_name globals op with
                | Some n -> strip_fn_prefix n
                | None -> "<unknown>"
              in
              let args = match operands with _ :: rest -> rest | [] -> [] in
              let arg_tys =
                match operand_tys with _ :: rest -> rest | [] -> []
              in
              if String.starts_with ~prefix:"effect:" callee then
                fail ("js backend: effect call not supported: " ^ callee)
              else if callee = "sqrt" then
                line (Printf.sprintf "%s = Math.sqrt(Number(%s));" dst (op1 args))
              else if callee = "floor" then
                line (Printf.sprintf "%s = Math.floor(Number(%s));" dst (op1 args))
              else if callee = "fabs" then
                line (Printf.sprintf "%s = Math.abs(Number(%s));" dst (op1 args))
              else if callee = "println" || callee = "print" then begin
                let at = match arg_tys with [] -> "" | t :: _ -> t in
                let expr =
                  match at with
                  | "string" -> op1 args
                  | "character" -> Printf.sprintf "_fromcode(%s)" (op1 args)
                  | t when js_is_float_ty t ->
                      Printf.sprintf "_fmtf(Number(%s))" (op1 args)
                  | "boolean" -> Printf.sprintf "_disp(%s)" (op1 args)
                  | _ -> Printf.sprintf "_disp(%s)" (op1 args)
                in
                let suffix = if callee = "println" then " + '\\n'" else "" in
                line
                  (Printf.sprintf "process.stdout.write(%s%s);" expr suffix);
                line (Printf.sprintf "%s = 0n;" dst)
              end else if callee = "read_line" then
                line (Printf.sprintf "%s = _readline();" dst)
              else
                line
                  (Printf.sprintf "%s = %s(%s);" dst (js_name callee)
                     (String.concat ", " args))
          | "x.rc", "alloc" ->
              let kind =
                match attr op "alloc_kind" with
                | Some k -> k
                | None -> op.op_name
              in
              (match kind with
               | "aggregate_list" ->
                   let elem_ty =
                     let t = ty_of_vid (match op.op_results with [] -> 0 | v :: _ -> v) in
                     c_ty_of_list_elem t
                   in
                   line
                     (Printf.sprintf "%s = [%s];" dst
                        (String.concat ", "
                           (List.map (emit_conv elem_ty) operands)))
               | "ctor" | "aggregate_record" ->
                   let tag =
                     match attr op "tag_id" with Some t -> t | None -> "0"
                   in
                   let arg_tys =
                     match attr op (if kind = "ctor" then "arg_tys" else "field_tys") with
                     | Some s -> String.split_on_char ';' s
                     | None -> []
                   in
                   let indices =
                     if kind = "ctor" then List.init (List.length operands) (fun i -> i)
                     else
                       (match attr op "field_indices" with
                        | Some s ->
                            List.filter_map int_of_string_opt
                              (String.split_on_char ',' s)
                        | None -> List.init (List.length operands) (fun i -> i))
                   in
                   let nslots =
                     List.fold_left max 0 (List.map succ indices)
                   in
                   begin
                     line
                       (Printf.sprintf "%s = { tag: %s, slots: [%s] };" dst tag
                          (String.concat ", "
                             (List.init nslots (fun _ -> "0n"))));
                     List.iteri
                       (fun i operand ->
                         let slot = try List.nth indices i with _ -> i in
                         let vty = try List.nth arg_tys i with _ -> "integer" in
                         line
                           (Printf.sprintf "%s.slots[%d] = %s;" dst slot
                              (emit_conv vty operand)))
                       operands
                   end
               | other ->
                   fail ("js backend: unsupported alloc kind " ^ other))
          | "x.rc", ("retain" | "release" | "reuse") -> ()
          | "x.core", "goto" -> (
              match attr op "target" with
              | Some ts -> (
                  match int_of_string_opt ts with
                  | Some ti -> emit_phi_assigns ti op.op_operands ind
                  | None -> fail "js backend: bad goto target")
              | None -> fail "js backend: goto without target")
          | "x.core", "branch" ->
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let rest =
                match op.op_operands with [] -> [] | _ :: r -> r
              in
              let rec take n = function
                | [] -> []
                | _ :: xs when n = 0 -> []
                | x :: xs -> x :: take (n - 1) xs
              in
              let rec drop n xs =
                if n <= 0 then xs
                else match xs with [] -> [] | _ :: rest -> drop (n - 1) rest
              in
              let then_args = take tac rest in
              let else_args = drop tac rest in
              (match (attr op "then", attr op "else") with
               | Some tt, Some et -> (
                   match (int_of_string_opt tt, int_of_string_opt et) with
                   | Some ti, Some ei ->
                       line (Printf.sprintf "if (%s) {" (op1 operands));
                       emit_phi_assigns ti then_args (ind ^ "  ");
                       line "} else {";
                       emit_phi_assigns ei else_args (ind ^ "  ");
                       line "}"
                   | _ -> fail "js backend: bad branch target")
               | _ -> fail "js backend: branch without targets")
          | "x.core", "return" ->
              (match operands with
               | [] -> line "return 0n;"
               | x :: _ -> line (Printf.sprintf "return %s;" x))
          | "x.core", "unreachable" -> line "throw new Error('unreachable');"
          | "x.core", "func" -> ()
          | dialect, opname ->
              fail
                (Printf.sprintf
                   "js backend: unsupported op %s.%s in %s (bb%d op %d)"
                   dialect opname name bi oi)
          end)
        blk.blk_ops;
      Buffer.add_string buf "        break;\n      }\n")
    blocks;
  Buffer.add_string buf
    "      default: throw new Error('bad pc');\n    }\n  }\n}\n\n";
  match !err with Some e -> Error e | None -> Ok (Buffer.contents buf)

let emit_js_full ~(ts : bool) (m : module_) : (string, backend_error) result =
  let globals = global_names m in
  let rec go acc = function
    | [] ->
        let has_main =
          List.exists (fun f -> func_name f = "main") (func_ops m)
        in
        Ok
          ((if ts then js_runtime_preamble_ts else js_runtime_preamble)
           ^ String.concat "" (List.rev acc)
           ^ (if has_main && ts then
                "(async () => { await _init_stdin(); x_main(); })();\n"
              else if has_main then "x_main();\n"
              else ""))
    | f :: rest -> (
        match emit_js_func_full ~ts globals f with
        | Error e -> Error e
        | Ok s -> go (s :: acc) rest)
  in
  go [] (func_ops m)

let emit_js (m : module_) : (string, backend_error) result =
  let globals = global_names m in
  let rec go acc = function
    | [] ->
        let has_main =
          List.exists (fun f -> func_name f = "main") (func_ops m)
        in
        Ok
          (js_runtime_preamble ^ String.concat "" (List.rev acc)
           ^ (if has_main then "x_main();\n" else ""))
    | f :: rest -> (
        match emit_js_func_full ~ts:false globals f with
        | Error e -> Error e
        | Ok s -> go (s :: acc) rest)
  in
  go [] (func_ops m)

let emit_ts (m : module_) : (string, backend_error) result =
  emit_js_full ~ts:true m

(** {1 Python backend: pc-dispatch over XIR, heap values are Python objects} *)

let py_escape (s : string) : string =
  let b = Buffer.create (String.length s + 8) in
  Buffer.add_char b '"';
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c when Char.code c < 32 ->
          Buffer.add_string b (Printf.sprintf "\\x%02x" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b

let py_is_keyword (s : string) : bool =
  List.mem s
    [ "False"; "None"; "True"; "and"; "as"; "assert"; "async"; "await";
      "break"; "class"; "continue"; "def"; "del"; "elif"; "else"; "except";
      "finally"; "for"; "from"; "global"; "if"; "import"; "in"; "is";
      "lambda"; "nonlocal"; "not"; "or"; "pass"; "raise"; "return"; "try";
      "while"; "with"; "yield" ]

let py_name (n : string) : string =
  let ok =
    n <> ""
    && (Char.uppercase_ascii n.[0] >= 'A' && Char.uppercase_ascii n.[0] <= 'Z'
        || n.[0] = '_')
    && String.for_all
         (fun c ->
           (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
           || (c >= '0' && c <= '9') || c = '_')
         n
    && not (py_is_keyword n)
  in
  if ok then n else "x_" ^ n

let py_is_float_ty (t : string) : bool = String.starts_with ~prefix:"float" t

let py_default (ty : string) : string =
  if py_is_float_ty ty then "0.0"
  else if ty = "string" then "\"\""
  else if ty = "boolean" then "False"
  else if String.starts_with ~prefix:"list<" ty then "[]"
  else "0"

let py_runtime_preamble =
  "# generated by x-codegen (Python backend) from XIR.\n\
   import sys\nimport math\n\n\
   def _fmtf(v):\n\
   \    s = repr(float(v))\n\
   \    return s[:-2] if s.endswith('.0') else s\n\n\
   def _disp(v):\n\
   \    if isinstance(v, bool):\n\
   \        return 'true' if v else 'false'\n\
   \    if isinstance(v, float):\n\
   \        return _fmtf(v)\n\
   \    if isinstance(v, str):\n\
   \        return v\n\
   \    return str(v)\n\n\
   def _tdiv(a, b):\n\
   \    q = abs(a) // abs(b)\n\
   \    return q if (a < 0) == (b < 0) else -q\n\n\
   def _trem(a, b):\n\
   \    return a - _tdiv(a, b) * b\n\n\
   def _toint(s):\n\
   \    s = str(s).strip()\n\
   \    sign = -1 if s.startswith('-') else 1\n\
   \    if s[:1] in ('+', '-'):\n\
   \        s = s[1:]\n\
   \    d = ''\n\
   \    for ch in s:\n\
   \        if ch.isdigit():\n\
   \            d += ch\n\
   \        else:\n\
   \            break\n\
   \    return sign * int(d) if d else 0\n\n\
   def _tofloat(s):\n\
   \    try:\n\
   \        return float(s)\n\
   \    except Exception:\n\
   \        return 0.0\n\n\
   def _chr_at(s, i):\n\
   \    return ord(s[i]) if 0 <= i < len(s) else 0\n\n\
   def _readline():\n\
   \    b = sys.stdin.buffer.readline()\n\
   \    s = b.decode()\n\
   \    return s[:-1] if s.endswith('\\n') else s\n\n"

let emit_py_func (globals : (int, string) Hashtbl.t) (fop : operation) :
    (string, backend_error) result =
  let name = func_name fop in
  let params = func_params fop in
  let blocks = func_region fop in
  let ty_map : (int, string) Hashtbl.t = Hashtbl.create 63 in
  List.iter
    (fun (k, v) ->
      if String.starts_with ~prefix:"local_ty_" k then
        match int_of_string_opt
                (String.sub k 9 (String.length k - 9)) with
        | Some id -> Hashtbl.replace ty_map id v
        | None -> ())
    fop.op_attrs;
  let const_vals : (int, string) Hashtbl.t = Hashtbl.create 31 in
  List.iter
    (fun blk ->
      List.iter
        (fun op ->
          (match (attr op "ty", op.op_results) with
           | Some t, id :: _ ->
               if not (Hashtbl.mem ty_map id) then
                 Hashtbl.replace ty_map id t
           | _ -> ());
          if op.op_name = "const" then
            match (attr op "value", op.op_results) with
            | Some v, id :: _ -> Hashtbl.replace const_vals id v
            | _ -> ())
        blk.blk_ops)
    blocks;
  let ty_of_vid (v : int) : string =
    match Hashtbl.find_opt ty_map v with Some t -> t | None -> "integer"
  in
  let buf = Buffer.create 4096 in
  let err = ref None in
  let fail msg = if !err = None then err := Some msg in
  let emit_conv (t : string) (e : string) : string =
    if py_is_float_ty t then Printf.sprintf "float(%s)" e
    else if
      List.mem t [ "integer"; "boolean"; "character"; "unit"; "dynamic" ]
      || String.starts_with ~prefix:"'" t
    then Printf.sprintf "int(%s)" e
    else e
  in
  let as_string_py (t : string) (e : string) : string =
    if t = "string" then e
    else if py_is_float_ty t then Printf.sprintf "_fmtf(%s)" e
    else if t = "character" then Printf.sprintf "chr(%s)" e
    else if t = "boolean" then
      Printf.sprintf "('true' if %s else 'false')" e
    else Printf.sprintf "_disp(%s)" e
  in
  let values : (int, unit) Hashtbl.t = Hashtbl.create 31 in
  List.iter (fun v -> Hashtbl.replace values v ()) params;
  List.iter
    (fun blk ->
      List.iter (fun v -> Hashtbl.replace values v ()) blk.blk_args;
      List.iter
        (fun op -> List.iter (fun v -> Hashtbl.replace values v ()) op.op_results)
        blk.blk_ops)
    blocks;
  let param_set : (int, unit) Hashtbl.t = Hashtbl.create 7 in
  List.iter (fun v -> Hashtbl.replace param_set v ()) params;
  Buffer.add_string buf
    (Printf.sprintf "def %s(%s):\n" (py_name name)
       (String.concat ", " (List.map vid params)));
  Hashtbl.fold (fun k _ acc -> k :: acc) values []
  |> List.sort compare
  |> List.iter (fun v ->
         if not (Hashtbl.mem param_set v) then
           Buffer.add_string buf
             (Printf.sprintf "    %s = %s\n" (vid v) (py_default (ty_of_vid v))));
  Buffer.add_string buf "    pc = 0\n    while True:\n";
  List.iteri
    (fun bi blk ->
      Buffer.add_string buf
        (if bi = 0 then Printf.sprintf "        if pc == %d:\n" bi
         else Printf.sprintf "        elif pc == %d:\n" bi);
      let ind = "            " in
      let emit_phi_assigns (target : int) (args : int list) (pfx : string) : unit =
        let tb = List.nth blocks target in
        begin
          List.iteri
            (fun i src ->
              Buffer.add_string buf
                (Printf.sprintf "%s_t%d = %s\n" pfx i (vid src)))
            args;
          List.iteri
            (fun i _ ->
              let argvid = List.nth tb.blk_args i in
              Buffer.add_string buf
                (Printf.sprintf "%s%s = _t%d\n" pfx (vid argvid) i))
            (List.mapi (fun i _ -> i) args);
          Buffer.add_string buf (Printf.sprintf "%spc = %d\n" pfx target)
        end
      in
      List.iteri
        (fun oi op ->
          if !err = None then begin
          let dst =
            match first_result op with Some v -> vid v | None -> "0"
          in
          let dst_vid =
            match first_result op with Some v -> v | None -> 0
          in
          let operands = List.map vid op.op_operands in
          let operand_tys = List.map ty_of_vid op.op_operands in
          let op1 = function [] -> "0" | x :: _ -> x in
          let op2 = function [] -> "0" | _ :: x :: _ -> x | _ -> "0" in
          let op3 = function [] -> "0" | _ :: _ :: x :: _ -> x | _ -> "0" in
          let line s = Buffer.add_string buf (ind ^ s ^ "\n") in
          match (op.op_dialect, op.op_name) with
          | "x.core", "const" ->
              let ty = match attr op "ty" with Some t -> t | None -> "integer" in
              let value = match attr op "value" with Some v -> v | None -> "0" in
              let lit =
                match ty with
                | "string" -> py_escape value
                | "boolean" -> if value = "true" then "True" else "False"
                | "unit" -> "0"
                | "float" ->
                    if String.contains value '.' || String.contains value 'e'
                       || String.contains value 'E'
                    then value
                    else value ^ ".0"
                | "character" -> (
                    match int_of_string_opt value with
                    | Some n -> string_of_int n
                    | None ->
                        if value = "" then "0"
                        else string_of_int (Char.code value.[0]))
                | _ -> value
              in
              line (Printf.sprintf "%s = %s" dst lit)
          | "x.core", "global" ->
              line (Printf.sprintf "%s = %s" dst (py_default (ty_of_vid dst_vid)))
          | "x.core", "copy" | "x.core", "await" ->
              line (Printf.sprintf "%s = %s" dst (op1 operands))
          | "x.core", _
            when List.mem op.op_name
                   [ "add"; "sub"; "mul"; "div"; "rem"; "eq"; "ne"; "lt";
                     "le"; "gt"; "ge"; "and"; "or"; "concat" ] ->
              let mir = mir_op_of op op.op_name in
              let ta = match operand_tys with [] -> "" | t :: _ -> t in
              let tb = match operand_tys with _ :: t :: _ -> t | _ -> "" in
              let a = op1 operands and b = op2 operands in
              let expr =
                if (mir = "+" || mir = "++") && (ta = "string" || tb = "string")
                then
                  Printf.sprintf "(%s + %s)"
                    (as_string_py ta a) (as_string_py tb b)
                else if mir = "/" && not (py_is_float_ty ta || py_is_float_ty tb)
                then Printf.sprintf "_tdiv(%s, %s)" a b
                else if mir = "%" && not (py_is_float_ty ta || py_is_float_ty tb)
                then Printf.sprintf "_trem(%s, %s)" a b
                else if mir = "==" || mir = "!=" then
                  Printf.sprintf "(%s %s %s)" a
                    (if mir = "==" then "==" else "!=")
                    b
                else if mir = "&&" then
                  Printf.sprintf "(%s and %s)" a b
                else if mir = "||" then
                  Printf.sprintf "(%s or %s)" a b
                else Printf.sprintf "(%s %s %s)" a (c_binop mir) b
              in
              line (Printf.sprintf "%s = %s" dst expr)
          | "x.core", "neg" -> line (Printf.sprintf "%s = -%s" dst (op1 operands))
          | "x.core", "not" -> line (Printf.sprintf "%s = (not %s)" dst (op1 operands))
          | "x.core", "bitnot" -> line (Printf.sprintf "%s = (~%s)" dst (op1 operands))
          | "x.core", "len" ->
              line (Printf.sprintf "%s = len(%s)" dst (op1 operands))
          | "x.core", "list_push" ->
              line (Printf.sprintf "%s.append(%s)" (op1 operands) (op2 operands));
              line (Printf.sprintf "%s = %s" dst (op1 operands))
          | "x.core", "list_set" ->
              let base_ty = match attr op "base_ty" with Some t -> t | None -> "" in
              line
                (Printf.sprintf "%s[%s] = %s" (op1 operands) (op2 operands)
                   (emit_conv (c_ty_of_list_elem base_ty) (op3 operands)));
              line (Printf.sprintf "%s = %s" dst (op1 operands))
          | "x.core", "index" ->
              let base_ty =
                match attr op "base_ty" with
                | Some t -> t
                | None -> (match operand_tys with [] -> "" | t :: _ -> t)
              in
              if base_ty = "string" then
                (* C reads the NUL terminator at s[len]; mirror that so
                   sentinel-at-end loop idioms cannot crash *)
                line (Printf.sprintf "%s = _chr_at(%s, %s)" dst (op1 operands) (op2 operands))
              else if String.starts_with ~prefix:"(" base_ty then begin
                let idx =
                  match op.op_operands with
                  | _ :: i :: _ ->
                      (match Hashtbl.find_opt const_vals i with
                       | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                       | None -> 0)
                  | _ -> 0
                in
                line
                  (Printf.sprintf "%s = %s" dst
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf "%s[%d]" (op1 operands) (idx + 1))))
              end else
                line
                  (Printf.sprintf "%s = %s" dst
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf "%s[%s]" (op1 operands) (op2 operands))))
          | "x.core", "ctor_tag" ->
              line (Printf.sprintf "%s = int(%s[0])" dst (op1 operands))
          | "x.core", ("ctor_arg" | "field") ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              line
                (Printf.sprintf "%s = %s" dst
                   (emit_conv (ty_of_vid dst_vid)
                      (Printf.sprintf "%s[%d]" (op1 operands) (idx + 1))))
          | "x.core", "field_set" ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              let value_ty =
                match attr op "value_ty" with Some t -> t | None -> "integer"
              in
              line
                (Printf.sprintf "%s[%d] = %s" (op1 operands) (idx + 1)
                   (emit_conv value_ty (op2 operands)));
              line (Printf.sprintf "%s = %s" dst (op1 operands))
          | "x.core", "cast" ->
              let target_ty = ty_of_vid dst_vid in
              let from_ty =
                match attr op "from_ty" with Some t -> t | None -> ""
              in
              let arg = op1 operands in
              let expr =
                if target_ty = "string" then
                  if from_ty = "character" then Printf.sprintf "chr(%s)" arg
                  else if py_is_float_ty from_ty then
                    Printf.sprintf "_fmtf(%s)" arg
                  else if from_ty = "string" then arg
                  else if from_ty = "boolean" then
                    Printf.sprintf "('true' if %s else 'false')" arg
                  else Printf.sprintf "_disp(%s)" arg
                else if py_is_float_ty target_ty then
                  if from_ty = "string" then Printf.sprintf "_tofloat(%s)" arg
                  else Printf.sprintf "float(%s)" arg
                else if
                  List.mem target_ty
                    [ "integer"; "boolean"; "character"; "unit"; "dynamic" ]
                  || String.starts_with ~prefix:"'" target_ty
                then
                  if from_ty = "string" then Printf.sprintf "_toint(%s)" arg
                  else Printf.sprintf "int(%s)" arg
                else arg
              in
              line (Printf.sprintf "%s = %s" dst expr)
          | "x.core", "call" ->
              let callee =
                match callee_name globals op with
                | Some n -> strip_fn_prefix n
                | None -> "<unknown>"
              in
              let args = match operands with _ :: rest -> rest | [] -> [] in
              let arg_tys =
                match operand_tys with _ :: rest -> rest | [] -> []
              in
              if String.starts_with ~prefix:"effect:" callee then
                fail ("python backend: effect call not supported: " ^ callee)
              else if callee = "sqrt" then
                line (Printf.sprintf "%s = math.sqrt(float(%s))" dst (op1 args))
              else if callee = "floor" then
                line (Printf.sprintf "%s = float(math.floor(%s))" dst (op1 args))
              else if callee = "fabs" then
                line (Printf.sprintf "%s = abs(float(%s))" dst (op1 args))
              else if callee = "println" || callee = "print" then begin
                let at = match arg_tys with [] -> "" | t :: _ -> t in
                let expr =
                  match at with
                  | "string" -> op1 args
                  | "character" -> Printf.sprintf "chr(%s)" (op1 args)
                  | t when py_is_float_ty t ->
                      Printf.sprintf "_fmtf(%s)" (op1 args)
                  | "boolean" ->
                      Printf.sprintf "('true' if %s else 'false')" (op1 args)
                  | _ -> Printf.sprintf "str(%s)" (op1 args)
                in
                let suffix = if callee = "println" then " + '\\n'" else "" in
                line
                  (Printf.sprintf "sys.stdout.write(%s%s)" expr suffix);
                line (Printf.sprintf "%s = 0" dst)
              end else if callee = "read_line" then
                line (Printf.sprintf "%s = _readline()" dst)
              else
                line
                  (Printf.sprintf "%s = %s(%s)" dst (py_name callee)
                     (String.concat ", " args))
          | "x.rc", "alloc" ->
              let kind =
                match attr op "alloc_kind" with
                | Some k -> k
                | None -> op.op_name
              in
              (match kind with
               | "aggregate_list" ->
                   let elem_ty =
                     let t = ty_of_vid (match op.op_results with [] -> 0 | v :: _ -> v) in
                     c_ty_of_list_elem t
                   in
                   line
                     (Printf.sprintf "%s = [%s]" dst
                        (String.concat ", "
                           (List.map (emit_conv elem_ty) operands)))
               | "ctor" | "aggregate_record" ->
                   let tag =
                     match attr op "tag_id" with Some t -> t | None -> "0"
                   in
                   let arg_tys =
                     match attr op (if kind = "ctor" then "arg_tys" else "field_tys") with
                     | Some s -> String.split_on_char ';' s
                     | None -> []
                   in
                   let indices =
                     if kind = "ctor" then List.init (List.length operands) (fun i -> i)
                     else
                       (match attr op "field_indices" with
                        | Some s ->
                            List.filter_map int_of_string_opt
                              (String.split_on_char ',' s)
                        | None -> List.init (List.length operands) (fun i -> i))
                   in
                   let nslots =
                     List.fold_left max 0 (List.map succ indices)
                   in
                   line
                     (Printf.sprintf "%s = [%s%s]" dst tag
                        (String.concat ""
                           (List.init nslots (fun _ -> ", 0"))));
                   List.iteri
                     (fun i operand ->
                       let slot = try List.nth indices i with _ -> i in
                       let vty = try List.nth arg_tys i with _ -> "integer" in
                       line
                         (Printf.sprintf "%s[%d] = %s" dst (slot + 1)
                            (emit_conv vty operand)))
                     operands
               | other ->
                   fail ("python backend: unsupported alloc kind " ^ other))
          | "x.rc", ("retain" | "release" | "reuse") -> ()
          | "x.core", "goto" -> (
              match attr op "target" with
              | Some ts -> (
                  match int_of_string_opt ts with
                  | Some ti -> emit_phi_assigns ti op.op_operands ind
                  | None -> fail "python backend: bad goto target")
              | None -> fail "python backend: goto without target")
          | "x.core", "branch" ->
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let rest =
                match op.op_operands with [] -> [] | _ :: r -> r
              in
              let rec take n = function
                | [] -> []
                | _ :: xs when n = 0 -> []
                | x :: xs -> x :: take (n - 1) xs
              in
              let rec drop n xs =
                if n <= 0 then xs
                else match xs with [] -> [] | _ :: rest -> drop (n - 1) rest
              in
              let then_args = take tac rest in
              let else_args = drop tac rest in
              (match (attr op "then", attr op "else") with
               | Some tt, Some et -> (
                   match (int_of_string_opt tt, int_of_string_opt et) with
                   | Some ti, Some ei ->
                       line (Printf.sprintf "if %s:" (op1 operands));
                       emit_phi_assigns ti then_args (ind ^ "    ");
                       line "else:";
                       emit_phi_assigns ei else_args (ind ^ "    ")
                   | _ -> fail "python backend: bad branch target")
               | _ -> fail "python backend: branch without targets")
          | "x.core", "return" ->
              (match operands with
               | [] -> line "return 0"
               | x :: _ -> line (Printf.sprintf "return %s" x))
          | "x.core", "unreachable" -> line "raise RuntimeError('unreachable')"
          | "x.core", "func" -> ()
          | dialect, opname ->
              fail
                (Printf.sprintf
                   "python backend: unsupported op %s.%s in %s (bb%d op %d)"
                   dialect opname name bi oi)
          end)
        blk.blk_ops)
    blocks;
  Buffer.add_string buf "        else:\n            raise RuntimeError('bad pc')\n\n";
  match !err with Some e -> Error e | None -> Ok (Buffer.contents buf)

let emit_py (m : module_) : (string, backend_error) result =
  let globals = global_names m in
  let rec go acc = function
    | [] ->
        let has_main =
          List.exists (fun f -> func_name f = "main") (func_ops m)
        in
        Ok
          (py_runtime_preamble ^ String.concat "" (List.rev acc)
           ^ (if has_main then "main()\n" else ""))
    | f :: rest -> (
        match emit_py_func globals f with
        | Error e -> Error e
        | Ok s -> go (s :: acc) rest)
  in
  go [] (func_ops m)

(** {1 Rust backend: pc-dispatch match loop, boxed heap values} *)

let rs_escape (s : string) : string =
  let b = Buffer.create (String.length s + 8) in
  Buffer.add_char b '"';
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c when Char.code c < 32 ->
          Buffer.add_string b (Printf.sprintf "\\u{%x}" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b

let rs_is_keyword (s : string) : bool =
  List.mem s
    [ "as"; "break"; "const"; "continue"; "crate"; "else"; "enum"; "extern";
      "false"; "fn"; "for"; "if"; "impl"; "in"; "let"; "loop"; "match";
      "mod"; "move"; "mut"; "pub"; "ref"; "return"; "self"; "Self";
      "static"; "struct"; "super"; "trait"; "true"; "type"; "unsafe";
      "use"; "where"; "while"; "async"; "await"; "dyn"; "abstract";
      "become"; "box"; "do"; "final"; "macro"; "override"; "priv";
      "typeof"; "unsized"; "virtual"; "yield"; "try"; "_main" ]

let rs_name (n : string) : string =
  let valid =
    n <> ""
    && String.for_all
         (fun c ->
           (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
           || (c >= '0' && c <= '9') || c = '_')
         n
    && not (n.[0] >= '0' && n.[0] <= '9')
  in
  if n = "main" then "x_main"
  else if valid && not (rs_is_keyword n) then n
  else "x_" ^ n

let rs_is_float_ty (t : string) : bool = String.starts_with ~prefix:"float" t

let rs_is_int_ty (t : string) : bool =
  List.mem t [ "integer"; "boolean"; "character"; "unit"; "dynamic" ]
  || String.starts_with ~prefix:"'" t

let rs_default (ty : string) : string =
  if rs_is_float_ty ty then "V::F(0.0)"
  else if ty = "string" then "V::S(String::new())"
  else if ty = "boolean" then "V::B(false)"
  else if String.starts_with ~prefix:"list<" ty then
    "V::L(Rc::new(RefCell::new(Vec::new())))"
  else "V::I(0)"

let rs_runtime_preamble =
  "// generated by x-codegen (Rust backend) from XIR.\n\
   #![allow(warnings)]\n\
   use std::cell::RefCell;\nuse std::io::Write;\nuse std::rc::Rc;\n\n\
   #[derive(Clone)]\nenum V {\n\
   \    I(i64),\n    F(f64),\n    S(String),\n    B(bool),\n\
   \    L(Rc<RefCell<Vec<V>>>),\n    T(Rc<RefCell<Term>>),\n}\n\
   struct Term {\n    tag: i64,\n    slots: Vec<V>,\n}\n\n\
   fn vi(v: &V) -> i64 {\n\
   \    match v {\n\
   \        V::I(x) => *x,\n\
   \        V::B(b) => if *b { 1 } else { 0 },\n\
   \        V::F(f) => *f as i64,\n\
   \        _ => 0,\n    }\n}\n\n\
   fn vf(v: &V) -> f64 {\n\
   \    match v {\n\
   \        V::F(x) => *x,\n\
   \        V::I(x) => *x as f64,\n\
   \        V::B(b) => if *b { 1.0 } else { 0.0 },\n\
   \        _ => 0.0,\n    }\n}\n\n\
   fn vb(v: &V) -> bool {\n\
   \    match v {\n\
   \        V::B(b) => *b,\n\
   \        V::I(x) => *x != 0,\n\
   \        V::F(f) => *f != 0.0,\n\
   \        _ => false,\n    }\n}\n\n\
   fn fmtf(f: f64) -> String {\n    format!(\"{}\", f)\n}\n\n\
   fn disp(v: &V) -> String {\n\
   \    match v {\n\
   \        V::I(x) => format!(\"{}\", x),\n\
   \        V::F(f) => fmtf(*f),\n\
   \        V::S(s) => s.clone(),\n\
   \        V::B(b) => if *b { \"true\".to_string() } else { \"false\".to_string() },\n\
   \        _ => \"0\".to_string(),\n    }\n}\n\n\
   fn vs(v: &V) -> String {\n\
   \    match v {\n        V::S(s) => s.clone(),\n        _ => disp(v),\n    }\n}\n\n\
   fn chr_at(s: &str, i: i64) -> i64 {\n\
   \    let b = s.as_bytes();\n\
   \    if i >= 0 && (i as usize) < b.len() { b[i as usize] as i64 } else { 0 }\n}\n\n\
   fn parse_i64(s: &str) -> i64 {\n\
   \    let t = s.trim_start();\n\
   \    let (neg, t) = if let Some(r) = t.strip_prefix('-') {\n\
   \        (true, r)\n\
   \    } else if let Some(r) = t.strip_prefix('+') {\n\
   \        (false, r)\n\
   \    } else {\n        (false, t)\n    };\n\
   \    let mut v: i64 = 0;\n\
   \    for c in t.chars() {\n\
   \        if let Some(d) = c.to_digit(10) {\n            v = v * 10 + d as i64;\n\
   \        } else {\n            break;\n        }\n    }\n\
   \    if neg { -v } else { v }\n}\n\n\
   fn read_line_x() -> String {\n\
   \    let mut line = String::new();\n\
   \    match std::io::stdin().read_line(&mut line) {\n\
   \        Ok(_) => {\n\
   \            // BufRead trait needed for read_line on Stdin? no: Stdin has own\n\
   \            if line.ends_with('\\n') {\n                line.pop();\n            }\n\
   \            line\n        }\n\
   \        Err(_) => String::new(),\n    }\n}\n\n\
   fn print_x(s: &str) {\n\
   \    let mut out = std::io::stdout().lock();\n\
   \    let _ = out.write_all(s.as_bytes());\n}\n\n"

let rec emit_rs_func (globals : (int, string) Hashtbl.t) (fop : operation) :
    (string, backend_error) result =
  let name = func_name fop in
  let params = func_params fop in
  let blocks = func_region fop in
  let ty_map : (int, string) Hashtbl.t = Hashtbl.create 63 in
  List.iter
    (fun (k, v) ->
      if String.starts_with ~prefix:"local_ty_" k then
        match int_of_string_opt
                (String.sub k 9 (String.length k - 9)) with
        | Some id -> Hashtbl.replace ty_map id v
        | None -> ())
    fop.op_attrs;
  let const_vals : (int, string) Hashtbl.t = Hashtbl.create 31 in
  List.iter
    (fun blk ->
      List.iter
        (fun op ->
          (match (attr op "ty", op.op_results) with
           | Some t, id :: _ ->
               if not (Hashtbl.mem ty_map id) then
                 Hashtbl.replace ty_map id t
           | _ -> ());
          if op.op_name = "const" then
            match (attr op "value", op.op_results) with
            | Some v, id :: _ -> Hashtbl.replace const_vals id v
            | _ -> ())
        blk.blk_ops)
    blocks;
  let ty_of_vid (v : int) : string =
    match Hashtbl.find_opt ty_map v with Some t -> t | None -> "integer"
  in
  let buf = Buffer.create 4096 in
  let err = ref None in
  let fail msg = if !err = None then err := Some msg in
  let emit_conv (t : string) (e : string) : string =
    if rs_is_float_ty t then Printf.sprintf "V::F(vf(&%s))" e
    else if rs_is_int_ty t then Printf.sprintf "V::I(vi(&%s))" e
    else Printf.sprintf "%s.clone()" e
  in
  let as_string_rs (t : string) (e : string) : string =
    if t = "string" then Printf.sprintf "vs(&%s)" e
    else if rs_is_float_ty t then Printf.sprintf "fmtf(vf(&%s))" e
    else if t = "character" then
      Printf.sprintf
        "match char::from_u32(vi(&%s) as u32) { Some(c) => c.to_string(), None => \"\\u{0}\".to_string() }"
        e
    else Printf.sprintf "disp(&%s)" e
  in
  let values : (int, unit) Hashtbl.t = Hashtbl.create 31 in
  List.iter (fun v -> Hashtbl.replace values v ()) params;
  List.iter
    (fun blk ->
      List.iter (fun v -> Hashtbl.replace values v ()) blk.blk_args;
      List.iter
        (fun op -> List.iter (fun v -> Hashtbl.replace values v ()) op.op_results)
        blk.blk_ops)
    blocks;
  let param_set : (int, unit) Hashtbl.t = Hashtbl.create 7 in
  List.iter (fun v -> Hashtbl.replace param_set v ()) params;
  Buffer.add_string buf
    (Printf.sprintf "fn %s(%s) -> V {\n" (rs_name name)
       (String.concat ", "
          (List.map (fun v -> Printf.sprintf "%s: V" (vid v)) params)));
  Hashtbl.fold (fun k _ acc -> k :: acc) values []
  |> List.sort compare
  |> List.iter (fun v ->
         if not (Hashtbl.mem param_set v) then
           Buffer.add_string buf
             (Printf.sprintf "    let mut %s: V = %s;\n" (vid v)
                (rs_default (ty_of_vid v))));
  Buffer.add_string buf "    let mut pc: i32 = 0;\n    loop {\n        match pc {\n";
  List.iteri
    (fun bi blk ->
      Buffer.add_string buf (Printf.sprintf "            %d => {\n" bi);
      let ind = "                " in
      let emit_phi_assigns (target : int) (args : int list) (pfx : string) : unit =
        let tb = List.nth blocks target in
        begin
          List.iteri
            (fun i src ->
              Buffer.add_string buf
                (Printf.sprintf "%slet _t%d = %s.clone();\n" pfx i (vid src)))
            args;
          List.iteri
            (fun i _ ->
              let argvid = List.nth tb.blk_args i in
              Buffer.add_string buf
                (Printf.sprintf "%s%s = _t%d;\n" pfx (vid argvid) i))
            (List.mapi (fun i _ -> i) args);
          Buffer.add_string buf (Printf.sprintf "%spc = %d;\n" pfx target)
        end
      in
      List.iteri
        (fun oi op ->
          if !err = None then begin
          let dst =
            match first_result op with Some v -> vid v | None -> "v0"
          in
          let dst_vid =
            match first_result op with Some v -> v | None -> 0
          in
          let operands = List.map vid op.op_operands in
          let operand_tys = List.map ty_of_vid op.op_operands in
          let op1 = function [] -> "V::I(0)" | x :: _ -> x in
          let op2 = function [] -> "V::I(0)" | _ :: x :: _ -> x | _ -> "V::I(0)" in
          let op3 = function [] -> "V::I(0)" | _ :: _ :: x :: _ -> x | _ -> "V::I(0)" in
          let line s = Buffer.add_string buf (ind ^ s ^ "\n") in
          match (op.op_dialect, op.op_name) with
          | "x.core", "const" ->
              let ty = match attr op "ty" with Some t -> t | None -> "integer" in
              let value = match attr op "value" with Some v -> v | None -> "0" in
              let lit =
                match ty with
                | "string" -> Printf.sprintf "V::S(%s.to_string())" (rs_escape value)
                | "boolean" ->
                    Printf.sprintf "V::B(%s)" (if value = "true" then "true" else "false")
                | "unit" -> "V::I(0)"
                | "float" ->
                    let flt =
                      if String.length value > 0
                         && value.[String.length value - 1] = '.'
                      then
                        String.sub value 0 (String.length value - 1) ^ ".0"
                      else if
                        String.contains value '.' || String.contains value 'e'
                        || String.contains value 'E'
                      then value
                      else value ^ ".0"
                    in
                    Printf.sprintf "V::F(%s)" flt
                | "character" -> (
                    match int_of_string_opt value with
                    | Some n -> Printf.sprintf "V::I(%d)" n
                    | None ->
                        Printf.sprintf "V::I(%d)"
                          (if value = "" then 0 else Char.code value.[0]))
                | _ -> Printf.sprintf "V::I(%s)" value
              in
              line (Printf.sprintf "%s = %s;" dst lit)
          | "x.core", "global" ->
              line (Printf.sprintf "%s = %s;" dst (rs_default (ty_of_vid dst_vid)))
          | "x.core", "copy" | "x.core", "await" ->
              line (Printf.sprintf "%s = %s.clone();" dst (op1 operands))
          | "x.core", _
            when List.mem op.op_name
                   [ "add"; "sub"; "mul"; "div"; "rem"; "eq"; "ne"; "lt";
                     "le"; "gt"; "ge"; "and"; "or"; "concat" ] ->
              let mir = mir_op_of op op.op_name in
              let ta = match operand_tys with [] -> "" | t :: _ -> t in
              let tb = match operand_tys with _ :: t :: _ -> t | _ -> "" in
              let a = op1 operands and b = op2 operands in
              let is_float = rs_is_float_ty ta || rs_is_float_ty tb in
              let both_str = ta = "string" && tb = "string" in
              let expr =
                if (mir = "+" || mir = "++") && (ta = "string" || tb = "string")
                then
                  Printf.sprintf "V::S(%s + &%s)"
                    (as_string_rs ta a) (as_string_rs tb b)
                else if mir = "&&" then
                  Printf.sprintf "V::B(vb(&%s) && vb(&%s))" a b
                else if mir = "||" then
                  Printf.sprintf "V::B(vb(&%s) || vb(&%s))" a b
                else if mir = "==" || mir = "!=" || mir = "<" || mir = "<="
                        || mir = ">" || mir = ">="
                then
                  let cmp =
                    if both_str then Printf.sprintf "vs(&%s)" a
                    else if is_float then Printf.sprintf "vf(&%s)" a
                    else Printf.sprintf "vi(&%s)" a
                  in
                  let cmp2 =
                    if both_str then Printf.sprintf "vs(&%s)" b
                    else if is_float then Printf.sprintf "vf(&%s)" b
                    else Printf.sprintf "vi(&%s)" b
                  in
                  Printf.sprintf "V::B(%s %s %s)" cmp (c_binop mir) cmp2
                else if is_float then
                  Printf.sprintf "V::F(vf(&%s) %s vf(&%s))" a
                    (if mir = "%" then "%" else c_binop mir)
                    b
                else
                  Printf.sprintf "V::I(vi(&%s) %s vi(&%s))" a (c_binop mir) b
              in
              line (Printf.sprintf "%s = %s;" dst expr)
          | "x.core", "neg" ->
              if rs_is_float_ty (match operand_tys with [] -> "" | t :: _ -> t)
              then
                line (Printf.sprintf "%s = V::F(-vf(&%s));" dst (op1 operands))
              else
                line (Printf.sprintf "%s = V::I(-vi(&%s));" dst (op1 operands))
          | "x.core", "not" ->
              line (Printf.sprintf "%s = V::B(!vb(&%s));" dst (op1 operands))
          | "x.core", "bitnot" ->
              line (Printf.sprintf "%s = V::I(!vi(&%s));" dst (op1 operands))
          | "x.core", "len" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              if base_ty = "string" then
                line
                  (Printf.sprintf "%s = V::I(vs(&%s).len() as i64);" dst
                     (op1 operands))
              else
                line
                  (Printf.sprintf
                     "%s = match &%s { V::L(l) => V::I(l.borrow().len() as i64), _ => V::I(0) };"
                     dst (op1 operands))
          | "x.core", "list_push" ->
              line
                (Printf.sprintf
                   "match &%s { V::L(l) => l.borrow_mut().push(%s), _ => {} }"
                   (op1 operands)
                   (emit_conv (ty_of_dst_elem dst_vid ty_of_vid) (op2 operands)));
              line (Printf.sprintf "%s = %s.clone();" dst (op1 operands))
          | "x.core", "list_set" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              line
                (Printf.sprintf
                   "match &%s { V::L(l) => { let mut b = l.borrow_mut(); let i = vi(&%s) as usize; if i < b.len() { b[i] = %s; } }, _ => {} }"
                   (op1 operands) (op2 operands)
                   (emit_conv (c_ty_of_list_elem base_ty) (op3 operands)));
              line (Printf.sprintf "%s = %s.clone();" dst (op1 operands))
          | "x.core", "index" ->
              let base_ty =
                match attr op "base_ty" with
                | Some t -> t
                | None -> (match operand_tys with [] -> "" | t :: _ -> t)
              in
              if base_ty = "string" then
                line
                  (Printf.sprintf "%s = V::I(chr_at(&vs(&%s), vi(&%s)));" dst
                     (op1 operands) (op2 operands))
              else if String.starts_with ~prefix:"(" base_ty then begin
                let idx =
                  match op.op_operands with
                  | _ :: i :: _ ->
                      (match Hashtbl.find_opt const_vals i with
                       | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                       | None -> 0)
                  | _ -> 0
                in
                line
                  (Printf.sprintf "%s = match &%s { V::T(t) => %s, _ => V::I(0) };"
                     dst (op1 operands)
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf "t.borrow().slots[%d].clone()" idx)))
              end else
                line
                  (Printf.sprintf
                     "%s = match &%s { V::L(l) => %s, _ => V::I(0) };" dst
                     (op1 operands)
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf
                           "l.borrow().get(vi(&%s) as usize).cloned().unwrap_or(V::I(0))"
                           (op2 operands))))
          | "x.core", "ctor_tag" ->
              line
                (Printf.sprintf
                   "%s = match &%s { V::T(t) => V::I(t.borrow().tag), _ => V::I(0) };"
                   dst (op1 operands))
          | "x.core", ("ctor_arg" | "field") ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              line
                (Printf.sprintf "%s = match &%s { V::T(t) => %s, _ => V::I(0) };"
                   dst (op1 operands)
                   (emit_conv (ty_of_vid dst_vid)
                      (Printf.sprintf "t.borrow().slots[%d].clone()" idx)))
          | "x.core", "field_set" ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              let value_ty =
                match attr op "value_ty" with Some t -> t | None -> "integer"
              in
              line
                (Printf.sprintf
                   "match &%s { V::T(t) => { t.borrow_mut().slots[%d] = %s; }, _ => {} }"
                   (op1 operands) idx
                   (emit_conv value_ty (op2 operands)));
              line (Printf.sprintf "%s = %s.clone();" dst (op1 operands))
          | "x.core", "cast" ->
              let target_ty = ty_of_vid dst_vid in
              let from_ty =
                match attr op "from_ty" with Some t -> t | None -> ""
              in
              let arg = op1 operands in
              let expr =
                if target_ty = "string" then
                  Printf.sprintf "V::S(%s)" (as_string_rs from_ty arg)
                else if rs_is_float_ty target_ty then
                  if from_ty = "string" then
                    Printf.sprintf
                      "V::F(vs(&%s).trim().parse::<f64>().unwrap_or(0.0))" arg
                  else Printf.sprintf "V::F(vf(&%s))" arg
                else if rs_is_int_ty target_ty then
                  if from_ty = "string" then
                    Printf.sprintf "V::I(parse_i64(&vs(&%s)))" arg
                  else Printf.sprintf "V::I(vi(&%s))" arg
                else Printf.sprintf "%s.clone()" arg
              in
              line (Printf.sprintf "%s = %s;" dst expr)
          | "x.core", "call" ->
              let callee =
                match callee_name globals op with
                | Some n -> strip_fn_prefix n
                | None -> "<unknown>"
              in
              let args = match operands with _ :: rest -> rest | [] -> [] in
              let arg_tys =
                match operand_tys with _ :: rest -> rest | [] -> []
              in
              if String.starts_with ~prefix:"effect:" callee then
                fail ("rust backend: effect call not supported: " ^ callee)
              else if callee = "sqrt" then
                line (Printf.sprintf "%s = V::F(vf(&%s).sqrt());" dst (op1 args))
              else if callee = "floor" then
                line (Printf.sprintf "%s = V::F(vf(&%s).floor());" dst (op1 args))
              else if callee = "fabs" then
                line (Printf.sprintf "%s = V::F(vf(&%s).abs());" dst (op1 args))
              else if callee = "println" || callee = "print" then begin
                let at = match arg_tys with [] -> "" | t :: _ -> t in
                let expr =
                  match at with
                  | "string" -> Printf.sprintf "vs(&%s)" (op1 args)
                  | "character" ->
                      Printf.sprintf
                        "match char::from_u32(vi(&%s) as u32) { Some(c) => c.to_string(), None => \"\\u{0}\".to_string() }"
                        (op1 args)
                  | t when rs_is_float_ty t ->
                      Printf.sprintf "fmtf(vf(&%s))" (op1 args)
                  | "boolean" -> Printf.sprintf "disp(&%s)" (op1 args)
                  | _ -> Printf.sprintf "format!(\"{}\", vi(&%s))" (op1 args)
                in
                let suffix = if callee = "println" then "\\n" else "" in
                line
                  (Printf.sprintf "print_x(&format!(\"{}{}\", %s, \"%s\"));"
                     expr suffix);
                line (Printf.sprintf "%s = V::I(0);" dst)
              end else if callee = "read_line" then
                line (Printf.sprintf "%s = V::S(read_line_x());" dst)
              else
                line
                  (Printf.sprintf "%s = %s(%s);" dst (rs_name callee)
                     (String.concat ", "
                        (List.map (fun a -> a ^ ".clone()") args)))
          | "x.rc", "alloc" ->
              let kind =
                match attr op "alloc_kind" with
                | Some k -> k
                | None -> op.op_name
              in
              (match kind with
               | "aggregate_list" ->
                   let elem_ty =
                     let t = ty_of_vid (match op.op_results with [] -> 0 | v :: _ -> v) in
                     c_ty_of_list_elem t
                   in
                   line
                     (Printf.sprintf
                        "%s = V::L(Rc::new(RefCell::new(vec![%s])));" dst
                        (String.concat ", "
                           (List.map (emit_conv elem_ty) operands)))
               | "ctor" | "aggregate_record" ->
                   let tag =
                     match attr op "tag_id" with Some t -> t | None -> "0"
                   in
                   let arg_tys =
                     match attr op (if kind = "ctor" then "arg_tys" else "field_tys") with
                     | Some s -> String.split_on_char ';' s
                     | None -> []
                   in
                   let indices =
                     if kind = "ctor" then List.init (List.length operands) (fun i -> i)
                     else
                       (match attr op "field_indices" with
                        | Some s ->
                            List.filter_map int_of_string_opt
                              (String.split_on_char ',' s)
                        | None -> List.init (List.length operands) (fun i -> i))
                   in
                   let nslots =
                     List.fold_left max 0 (List.map succ indices)
                   in
                   line
                     (Printf.sprintf
                        "%s = V::T(Rc::new(RefCell::new(Term { tag: %s, slots: vec![V::I(0); %d] })));"
                        dst tag nslots);
                   List.iteri
                     (fun i operand ->
                       let slot = try List.nth indices i with _ -> i in
                       let vty = try List.nth arg_tys i with _ -> "integer" in
                       line
                         (Printf.sprintf
                            "match &%s { V::T(t) => { t.borrow_mut().slots[%d] = %s; }, _ => {} }"
                            dst slot (emit_conv vty operand)))
                     operands
               | other ->
                   fail ("rust backend: unsupported alloc kind " ^ other))
          | "x.rc", ("retain" | "release" | "reuse") -> ()
          | "x.core", "goto" -> (
              match attr op "target" with
              | Some ts -> (
                  match int_of_string_opt ts with
                  | Some ti -> emit_phi_assigns ti op.op_operands ind
                  | None -> fail "rust backend: bad goto target")
              | None -> fail "rust backend: goto without target")
          | "x.core", "branch" ->
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let rest =
                match op.op_operands with [] -> [] | _ :: r -> r
              in
              let rec take n = function
                | [] -> []
                | _ :: xs when n = 0 -> []
                | x :: xs -> x :: take (n - 1) xs
              in
              let rec drop n xs =
                if n <= 0 then xs
                else match xs with [] -> [] | _ :: rest -> drop (n - 1) rest
              in
              let then_args = take tac rest in
              let else_args = drop tac rest in
              (match (attr op "then", attr op "else") with
               | Some tt, Some et -> (
                   match (int_of_string_opt tt, int_of_string_opt et) with
                   | Some ti, Some ei ->
                       line (Printf.sprintf "if vb(&%s) {" (op1 operands));
                       emit_phi_assigns ti then_args (ind ^ "    ");
                       line "} else {";
                       emit_phi_assigns ei else_args (ind ^ "    ");
                       line "}"
                   | _ -> fail "rust backend: bad branch target")
               | _ -> fail "rust backend: branch without targets")
          | "x.core", "return" ->
              (match operands with
               | [] -> line "return V::I(0);"
               | x :: _ -> line (Printf.sprintf "return %s.clone();" x))
          | "x.core", "unreachable" -> line "panic!(\"unreachable\");"
          | "x.core", "func" -> ()
          | dialect, opname ->
              fail
                (Printf.sprintf
                   "rust backend: unsupported op %s.%s in %s (bb%d op %d)"
                   dialect opname name bi oi)
          end)
        blk.blk_ops;
      Buffer.add_string buf "            }\n")
    blocks;
  Buffer.add_string buf "            _ => panic!(\"bad pc\"),\n        }\n    }\n}\n\n";
  match !err with Some e -> Error e | None -> Ok (Buffer.contents buf)

and ty_of_dst_elem (dst_vid : int) (ty_of_vid : int -> string) : string =
  c_ty_of_list_elem (ty_of_vid dst_vid)

let emit_rs (m : module_) : (string, backend_error) result =
  let globals = global_names m in
  let rec go acc = function
    | [] ->
        let has_main =
          List.exists (fun f -> func_name f = "main") (func_ops m)
        in
        Ok
          (rs_runtime_preamble ^ String.concat "" (List.rev acc)
           ^ (if has_main then "fn main() {\n    let _ = x_main();\n}\n" else ""))
    | f :: rest -> (
        match emit_rs_func globals f with
        | Error e -> Error e
        | Ok s -> go (s :: acc) rest)
  in
  go [] (func_ops m)

(** {1 Zig backend: pc-dispatch switch loop, boxed heap values, arena} *)

let zig_escape (s : string) : string =
  let b = Buffer.create (String.length s + 8) in
  Buffer.add_char b '"';
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c when Char.code c < 32 ->
          Buffer.add_string b (Printf.sprintf "\\x%02x" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b

let zig_is_keyword (s : string) : bool =
  List.mem s
    [ "addrspace"; "align"; "allowzero"; "and"; "anyframe"; "anytype";
      "asm"; "async"; "await"; "break"; "callconv"; "catch"; "comptime";
      "const"; "continue"; "defer"; "else"; "enum"; "errdefer"; "error";
      "export"; "extern"; "false"; "fn"; "for"; "if"; "inline"; "linksection";
      "noalias"; "noinline"; "nosuspend"; "null"; "opaque"; "or"; "orelse";
      "packed"; "pub"; "resume"; "return"; "struct"; "suspend"; "switch";
      "test"; "threadlocal"; "true"; "try"; "undefined"; "union";
      "unreachable"; "usingnamespace"; "var"; "volatile"; "while" ]

let zig_name (n : string) : string =
  let valid =
    n <> ""
    && String.for_all
         (fun c ->
           (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
           || (c >= '0' && c <= '9') || c = '_')
         n
    && not (n.[0] >= '0' && n.[0] <= '9')
  in
  if n = "main" then "x_main"
  else if valid && not (zig_is_keyword n) then n
  else "x_" ^ n

let zig_is_float_ty (t : string) : bool = String.starts_with ~prefix:"float" t

let zig_is_int_ty (t : string) : bool =
  List.mem t [ "integer"; "boolean"; "character"; "unit"; "dynamic" ]
  || String.starts_with ~prefix:"'" t

let zig_default (ty : string) : string =
  if zig_is_float_ty ty then ".{ .f = 0.0 }"
  else if ty = "string" then ".{ .s = \"\" }"
  else if ty = "boolean" then ".{ .b = false }"
  else if String.starts_with ~prefix:"list<" ty then ".{ .l = new_list() }"
  else ".{ .i = 0 }"

let zig_runtime_preamble =
  "// generated by x-codegen (Zig backend) from XIR.\n\
   const std = @import(\"std\");\n\n\
   const V = union(enum) {\n\
   \    i: i64,\n    f: f64,\n    s: []const u8,\n    b: bool,\n\
   \    l: *std.ArrayList(V),\n    t: *Term,\n};\n\
   const Term = struct {\n    tag: i64,\n    slots: []V,\n};\n\n\
   var arena: std.heap.ArenaAllocator = undefined;\n\
   var alloc: std.mem.Allocator = undefined;\n\
   var threaded: std.Io.Threaded = undefined;\n\
   var io_inst: std.Io = undefined;\n\
   var out_buf: [8192]u8 = undefined;\n\
   var in_buf: [8192]u8 = undefined;\n\
   var out_writer: std.Io.File.Writer = undefined;\n\
   var in_reader: std.Io.File.Reader = undefined;\n\n\
   fn vi(v: V) i64 {\n\
   \    return switch (v) {\n\
   \        .i => |x| x,\n\
   \        .b => |x| @intFromBool(x),\n\
   \        .f => |x| @intFromFloat(x),\n\
   \        else => 0,\n    };\n}\n\n\
   fn vf(v: V) f64 {\n\
   \    return switch (v) {\n\
   \        .f => |x| x,\n\
   \        .i => |x| @floatFromInt(x),\n\
   \        .b => |x| if (x) @as(f64, 1.0) else 0.0,\n\
   \        else => 0.0,\n    };\n}\n\n\
   fn vb(v: V) bool {\n\
   \    return switch (v) {\n\
   \        .b => |x| x,\n\
   \        .i => |x| x != 0,\n\
   \        .f => |x| x != 0.0,\n\
   \        else => false,\n    };\n}\n\n\
   fn as_str(v: V) []const u8 {\n\
   \    return switch (v) {\n        .s => |x| x,\n        else => disp(v),\n    };\n}\n\n\
   fn fmtf(f: f64) []const u8 {\n\
   \    return std.fmt.allocPrint(alloc, \"{d}\", .{f}) catch \"\";\n}\n\n\
   fn disp(v: V) []const u8 {\n\
   \    return switch (v) {\n\
   \        .i => |x| std.fmt.allocPrint(alloc, \"{d}\", .{x}) catch \"\",\n\
   \        .f => |x| fmtf(x),\n\
   \        .s => |x| x,\n\
   \        .b => |x| if (x) \"true\" else \"false\",\n\
   \        else => \"0\",\n    };\n}\n\n\
   fn chr_str(v: V) []const u8 {\n\
   \    const c = vi(v);\n\
   \    if (c >= 0 and c < 128) {\n\
   \        const r = alloc.alloc(u8, 1) catch unreachable;\n\
   \        r[0] = @intCast(c);\n        return r;\n    }\n\
   \    if (c < 0 or c > 0x10FFFF) return \"?\";\n\
   \    var buf: [4]u8 = undefined;\n\
   \    const n = std.unicode.utf8Encode(@as(u21, @intCast(c)), &buf) catch return \"?\";\n\
   \    const r = alloc.alloc(u8, n) catch unreachable;\n\
   \    @memcpy(r, buf[0..n]);\n    return r;\n}\n\n\
   fn chr_at(s: []const u8, i: i64) i64 {\n\
   \    if (i < 0) return 0;\n\
   \    const u: usize = @intCast(i);\n\
   \    if (u >= s.len) return 0;\n    return s[u];\n}\n\n\
   fn cat(a: []const u8, b: []const u8) []const u8 {\n\
   \    const r = alloc.alloc(u8, a.len + b.len) catch unreachable;\n\
   \    @memcpy(r[0..a.len], a);\n    @memcpy(r[a.len..], b);\n    return r;\n}\n\n\
   fn parse_i64(s: []const u8) i64 {\n\
   \    var i: usize = 0;\n\
   \    while (i < s.len and (s[i] == ' ' or s[i] == '\\t')) : (i += 1) {}\n\
   \    var neg = false;\n\
   \    if (i < s.len and (s[i] == '-' or s[i] == '+')) {\n\
   \        neg = s[i] == '-';\n        i += 1;\n    }\n\
   \    var v: i64 = 0;\n\
   \    while (i < s.len and s[i] >= '0' and s[i] <= '9') : (i += 1) {\n\
   \        v = v * 10 + @as(i64, s[i] - '0');\n    }\n\
   \    return if (neg) -v else v;\n}\n\n\
   fn parse_f64(s: []const u8) f64 {\n\
   \    return std.fmt.parseFloat(f64, std.mem.trim(u8, s, \" \\t\")) catch 0.0;\n}\n\n\
   fn new_list() *std.ArrayList(V) {\n\
   \    const l = alloc.create(std.ArrayList(V)) catch unreachable;\n\
   \    l.* = .empty;\n    return l;\n}\n\n\
   fn new_term(tag: i64, n: usize) *Term {\n\
   \    const t = alloc.create(Term) catch unreachable;\n\
   \    const slots = alloc.alloc(V, n) catch unreachable;\n\
   \    for (slots) |*slot| slot.* = .{ .i = 0 };\n\
   \    t.* = .{ .tag = tag, .slots = slots };\n\
   \    return t;\n}\n\n\
   fn list_at(l: *std.ArrayList(V), i: i64) V {\n\
   \    if (i < 0) return .{ .i = 0 };\n\
   \    const u: usize = @intCast(i);\n\
   \    if (u >= l.items.len) return .{ .i = 0 };\n\
   \    return l.items[u];\n}\n\n\
   fn term_get(t: *Term, idx: usize) V {\n\
   \    if (idx >= t.slots.len) return .{ .i = 0 };\n\
   \    return t.slots[idx];\n}\n\n\
   fn term_set(t: *Term, idx: usize, val: V) void {\n\
   \    if (idx < t.slots.len) t.slots[idx] = val;\n}\n\n\
   fn read_line_x() []const u8 {\n\
   \    const line = (in_reader.interface.takeDelimiter('\\n') catch \"\") orelse \"\";\n\
   \    return line;\n}\n\n\
   fn print_x(s: []const u8) void {\n\
   \    out_writer.interface.writeAll(s) catch {};\n\
   \    out_writer.interface.flush() catch {};\n}\n\n"

let emit_zig_func (globals : (int, string) Hashtbl.t) (fop : operation) :
    (string, backend_error) result =
  let name = func_name fop in
  let params = func_params fop in
  let blocks = func_region fop in
  let ty_map : (int, string) Hashtbl.t = Hashtbl.create 63 in
  List.iter
    (fun (k, v) ->
      if String.starts_with ~prefix:"local_ty_" k then
        match int_of_string_opt
                (String.sub k 9 (String.length k - 9)) with
        | Some id -> Hashtbl.replace ty_map id v
        | None -> ())
    fop.op_attrs;
  let const_vals : (int, string) Hashtbl.t = Hashtbl.create 31 in
  List.iter
    (fun blk ->
      List.iter
        (fun op ->
          (match (attr op "ty", op.op_results) with
           | Some t, id :: _ ->
               if not (Hashtbl.mem ty_map id) then
                 Hashtbl.replace ty_map id t
           | _ -> ());
          if op.op_name = "const" then
            match (attr op "value", op.op_results) with
            | Some v, id :: _ -> Hashtbl.replace const_vals id v
            | _ -> ())
        blk.blk_ops)
    blocks;
  let ty_of_vid (v : int) : string =
    match Hashtbl.find_opt ty_map v with Some t -> t | None -> "integer"
  in
  let buf = Buffer.create 4096 in
  let err = ref None in
  let fail msg = if !err = None then err := Some msg in
  let emit_conv (t : string) (e : string) : string =
    if zig_is_float_ty t then Printf.sprintf ".{ .f = vf(%s) }" e
    else if zig_is_int_ty t then Printf.sprintf ".{ .i = vi(%s) }" e
    else e
  in
  let as_string_zig (t : string) (e : string) : string =
    if t = "string" then Printf.sprintf "as_str(%s)" e
    else if zig_is_float_ty t then Printf.sprintf "fmtf(vf(%s))" e
    else if t = "character" then Printf.sprintf "chr_str(%s)" e
    else Printf.sprintf "disp(%s)" e
  in
  let values : (int, unit) Hashtbl.t = Hashtbl.create 31 in
  List.iter (fun v -> Hashtbl.replace values v ()) params;
  List.iter
    (fun blk ->
      List.iter (fun v -> Hashtbl.replace values v ()) blk.blk_args;
      List.iter
        (fun op -> List.iter (fun v -> Hashtbl.replace values v ()) op.op_results)
        blk.blk_ops)
    blocks;
  let param_set : (int, unit) Hashtbl.t = Hashtbl.create 7 in
  List.iter (fun v -> Hashtbl.replace param_set v ()) params;
  Buffer.add_string buf
    (Printf.sprintf "fn %s(%s) V {\n" (zig_name name)
       (String.concat ", "
          (List.map (fun v -> Printf.sprintf "%s: V" (vid v)) params)));
  Hashtbl.fold (fun k _ acc -> k :: acc) values []
  |> List.sort compare
  |> List.iter (fun v ->
         if not (Hashtbl.mem param_set v) then
           Buffer.add_string buf
             (Printf.sprintf "    var %s: V = %s;\n" (vid v)
                (zig_default (ty_of_vid v))));
  Buffer.add_string buf
    "    var pc: i32 = 0;\n    _ = &pc;\n    while (true) {\n        switch (pc) {\n";
  List.iteri
    (fun bi blk ->
      Buffer.add_string buf (Printf.sprintf "            %d => {\n" bi);
      let ind = "                " in
      let emit_phi_assigns (target : int) (args : int list) (pfx : string) : unit =
        let tb = List.nth blocks target in
        begin
          List.iteri
            (fun i src ->
              Buffer.add_string buf
                (Printf.sprintf "%sconst _t%d = %s;\n" pfx i (vid src)))
            args;
          List.iteri
            (fun i _ ->
              let argvid = List.nth tb.blk_args i in
              Buffer.add_string buf
                (Printf.sprintf "%s%s = _t%d;\n" pfx (vid argvid) i))
            (List.mapi (fun i _ -> i) args);
          Buffer.add_string buf (Printf.sprintf "%spc = %d;\n" pfx target)
        end
      in
      List.iteri
        (fun oi op ->
          if !err = None then begin
          let dst =
            match first_result op with Some v -> vid v | None -> "v0"
          in
          let dst_vid =
            match first_result op with Some v -> v | None -> 0
          in
          let operands = List.map vid op.op_operands in
          let operand_tys = List.map ty_of_vid op.op_operands in
          let op1 = function [] -> ".{ .i = 0 }" | x :: _ -> x in
          let op2 = function [] -> ".{ .i = 0 }" | _ :: x :: _ -> x | _ -> ".{ .i = 0 }" in
          let op3 = function [] -> ".{ .i = 0 }" | _ :: _ :: x :: _ -> x | _ -> ".{ .i = 0 }" in
          let line s = Buffer.add_string buf (ind ^ s ^ "\n") in
          match (op.op_dialect, op.op_name) with
          | "x.core", "const" ->
              let ty = match attr op "ty" with Some t -> t | None -> "integer" in
              let value = match attr op "value" with Some v -> v | None -> "0" in
              let lit =
                match ty with
                | "string" -> Printf.sprintf ".{ .s = %s }" (zig_escape value)
                | "boolean" ->
                    Printf.sprintf ".{ .b = %s }"
                      (if value = "true" then "true" else "false")
                | "unit" -> ".{ .i = 0 }"
                | "float" ->
                    let flt =
                      if String.length value > 0
                         && value.[String.length value - 1] = '.'
                      then
                        String.sub value 0 (String.length value - 1) ^ ".0"
                      else if
                        String.contains value '.' || String.contains value 'e'
                        || String.contains value 'E'
                      then value
                      else value ^ ".0"
                    in
                    Printf.sprintf ".{ .f = %s }" flt
                | "character" -> (
                    match int_of_string_opt value with
                    | Some n -> Printf.sprintf ".{ .i = %d }" n
                    | None ->
                        Printf.sprintf ".{ .i = %d }"
                          (if value = "" then 0 else Char.code value.[0]))
                | _ -> Printf.sprintf ".{ .i = %s }" value
              in
              line (Printf.sprintf "%s = %s;" dst lit)
          | "x.core", "global" ->
              line (Printf.sprintf "%s = %s;" dst (zig_default (ty_of_vid dst_vid)))
          | "x.core", "copy" | "x.core", "await" ->
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", _
            when List.mem op.op_name
                   [ "add"; "sub"; "mul"; "div"; "rem"; "eq"; "ne"; "lt";
                     "le"; "gt"; "ge"; "and"; "or"; "concat" ] ->
              let mir = mir_op_of op op.op_name in
              let ta = match operand_tys with [] -> "" | t :: _ -> t in
              let tb = match operand_tys with _ :: t :: _ -> t | _ -> "" in
              let a = op1 operands and b = op2 operands in
              let is_float = zig_is_float_ty ta || zig_is_float_ty tb in
              let both_str = ta = "string" && tb = "string" in
              let expr =
                if (mir = "+" || mir = "++") && (ta = "string" || tb = "string")
                then
                  Printf.sprintf ".{ .s = cat(%s, %s) }"
                    (as_string_zig ta a) (as_string_zig tb b)
                else if mir = "&&" then
                  Printf.sprintf ".{ .b = vb(%s) and vb(%s) }" a b
                else if mir = "||" then
                  Printf.sprintf ".{ .b = vb(%s) or vb(%s) }" a b
                else if mir = "==" || mir = "!=" || mir = "<" || mir = "<="
                        || mir = ">" || mir = ">="
                then
                  let ord_expr =
                    if both_str then
                      Printf.sprintf "std.mem.order(u8, as_str(%s), as_str(%s))" a b
                    else if is_float then
                      Printf.sprintf "@as(std.math.Order, if (vf(%s) < vf(%s)) .lt else if (vf(%s) > vf(%s)) .gt else .eq)"
                        a b a b
                    else
                      Printf.sprintf "@as(std.math.Order, if (vi(%s) < vi(%s)) .lt else if (vi(%s) > vi(%s)) .gt else .eq)"
                        a b a b
                  in
                  let cond =
                    match mir with
                    | "==" -> Printf.sprintf "%s == .eq" ord_expr
                    | "!=" -> Printf.sprintf "%s != .eq" ord_expr
                    | "<" -> Printf.sprintf "%s == .lt" ord_expr
                    | "<=" -> Printf.sprintf "%s != .gt" ord_expr
                    | ">" -> Printf.sprintf "%s == .gt" ord_expr
                    | _ -> Printf.sprintf "%s != .lt" ord_expr
                  in
                  Printf.sprintf ".{ .b = %s }" cond
                else if is_float then
                  let fop =
                    match mir with
                    | "+" -> "+"
                    | "-" -> "-"
                    | "*" -> "*"
                    | "/" -> "/"
                    | "%" -> "@rem"
                    | other -> other
                  in
                  if fop = "@rem" then
                    Printf.sprintf ".{ .f = @rem(vf(%s), vf(%s)) }" a b
                  else
                    Printf.sprintf ".{ .f = vf(%s) %s vf(%s) }" a fop b
                else if mir = "/" then
                  Printf.sprintf ".{ .i = @divTrunc(vi(%s), vi(%s)) }" a b
                else if mir = "%" then
                  Printf.sprintf ".{ .i = @rem(vi(%s), vi(%s)) }" a b
                else
                  Printf.sprintf ".{ .i = vi(%s) %s vi(%s) }" a (c_binop mir) b
              in
              line (Printf.sprintf "%s = %s;" dst expr)
          | "x.core", "neg" ->
              if zig_is_float_ty (match operand_tys with [] -> "" | t :: _ -> t)
              then
                line (Printf.sprintf "%s = .{ .f = -vf(%s) };" dst (op1 operands))
              else
                line (Printf.sprintf "%s = .{ .i = -vi(%s) };" dst (op1 operands))
          | "x.core", "not" ->
              line (Printf.sprintf "%s = .{ .b = !vb(%s) };" dst (op1 operands))
          | "x.core", "bitnot" ->
              line (Printf.sprintf "%s = .{ .i = ~vi(%s) };" dst (op1 operands))
          | "x.core", "len" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              if base_ty = "string" then
                line
                  (Printf.sprintf "%s = .{ .i = @intCast(as_str(%s).len) };" dst
                     (op1 operands))
              else
                line
                  (Printf.sprintf "%s = .{ .i = @intCast(%s.l.items.len) };" dst
                     (op1 operands))
          | "x.core", "list_push" ->
              let elem_ty =
                c_ty_of_list_elem (match operand_tys with [] -> "" | t :: _ -> t)
              in
              line
                (Printf.sprintf "%s.l.append(alloc, %s) catch unreachable;"
                   (op1 operands) (emit_conv elem_ty (op2 operands)));
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", "list_set" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              line
                (Printf.sprintf
                   "if (vi(%s) >= 0) { const _u: usize = @intCast(vi(%s)); if (_u < %s.l.items.len) %s.l.items[_u] = %s; }"
                   (op2 operands) (op2 operands) (op1 operands) (op1 operands)
                   (emit_conv (c_ty_of_list_elem base_ty) (op3 operands)));
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", "index" ->
              let base_ty =
                match attr op "base_ty" with
                | Some t -> t
                | None -> (match operand_tys with [] -> "" | t :: _ -> t)
              in
              if base_ty = "string" then
                line
                  (Printf.sprintf "%s = .{ .i = chr_at(as_str(%s), vi(%s)) };" dst
                     (op1 operands) (op2 operands))
              else if String.starts_with ~prefix:"(" base_ty then begin
                let idx =
                  match op.op_operands with
                  | _ :: i :: _ ->
                      (match Hashtbl.find_opt const_vals i with
                       | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                       | None -> 0)
                  | _ -> 0
                in
                line
                  (Printf.sprintf "%s = %s;" dst
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf "term_get(%s.t, %d)" (op1 operands) idx)))
              end else
                line
                  (Printf.sprintf "%s = %s;" dst
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf "list_at(%s.l, vi(%s))"
                           (op1 operands) (op2 operands))))
          | "x.core", "ctor_tag" ->
              line (Printf.sprintf "%s = .{ .i = %s.t.tag };" dst (op1 operands))
          | "x.core", ("ctor_arg" | "field") ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              line
                (Printf.sprintf "%s = %s;" dst
                   (emit_conv (ty_of_vid dst_vid)
                      (Printf.sprintf "term_get(%s.t, %d)" (op1 operands) idx)))
          | "x.core", "field_set" ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              let value_ty =
                match attr op "value_ty" with Some t -> t | None -> "integer"
              in
              line
                (Printf.sprintf "term_set(%s.t, %d, %s);" (op1 operands) idx
                   (emit_conv value_ty (op2 operands)));
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", "cast" ->
              let target_ty = ty_of_vid dst_vid in
              let from_ty =
                match attr op "from_ty" with Some t -> t | None -> ""
              in
              let arg = op1 operands in
              let expr =
                if target_ty = "string" then
                  Printf.sprintf ".{ .s = %s }" (as_string_zig from_ty arg)
                else if zig_is_float_ty target_ty then
                  if from_ty = "string" then
                    Printf.sprintf ".{ .f = parse_f64(as_str(%s)) }" arg
                  else Printf.sprintf ".{ .f = vf(%s) }" arg
                else if zig_is_int_ty target_ty then
                  if from_ty = "string" then
                    Printf.sprintf ".{ .i = parse_i64(as_str(%s)) }" arg
                  else Printf.sprintf ".{ .i = vi(%s) }" arg
                else arg
              in
              line (Printf.sprintf "%s = %s;" dst expr)
          | "x.core", "call" ->
              let callee =
                match callee_name globals op with
                | Some n -> strip_fn_prefix n
                | None -> "<unknown>"
              in
              let args = match operands with _ :: rest -> rest | [] -> [] in
              let arg_tys =
                match operand_tys with _ :: rest -> rest | [] -> []
              in
              if String.starts_with ~prefix:"effect:" callee then
                fail ("zig backend: effect call not supported: " ^ callee)
              else if callee = "sqrt" then
                line (Printf.sprintf "%s = .{ .f = @sqrt(vf(%s)) };" dst (op1 args))
              else if callee = "floor" then
                line (Printf.sprintf "%s = .{ .f = @floor(vf(%s)) };" dst (op1 args))
              else if callee = "fabs" then
                line (Printf.sprintf "%s = .{ .f = @abs(vf(%s)) };" dst (op1 args))
              else if callee = "println" || callee = "print" then begin
                let at = match arg_tys with [] -> "" | t :: _ -> t in
                let expr =
                  match at with
                  | "string" -> Printf.sprintf "as_str(%s)" (op1 args)
                  | "character" -> Printf.sprintf "chr_str(%s)" (op1 args)
                  | t when zig_is_float_ty t ->
                      Printf.sprintf "fmtf(vf(%s))" (op1 args)
                  | _ -> Printf.sprintf "disp(%s)" (op1 args)
                in
                line (Printf.sprintf "print_x(%s);" expr);
                if callee = "println" then line "print_x(\"\\n\");";
                line (Printf.sprintf "%s = .{ .i = 0 };" dst)
              end else if callee = "read_line" then
                line (Printf.sprintf "%s = .{ .s = read_line_x() };" dst)
              else
                line
                  (Printf.sprintf "%s = %s(%s);" dst (zig_name callee)
                     (String.concat ", " args))
          | "x.rc", "alloc" ->
              let kind =
                match attr op "alloc_kind" with
                | Some k -> k
                | None -> op.op_name
              in
              (match kind with
               | "aggregate_list" ->
                   let elem_ty =
                     let t = ty_of_vid (match op.op_results with [] -> 0 | v :: _ -> v) in
                     c_ty_of_list_elem t
                   in
                   begin
                     line (Printf.sprintf "%s = .{ .l = new_list() };" dst);
                     List.iter
                       (fun operand ->
                         line
                           (Printf.sprintf "%s.l.append(alloc, %s) catch unreachable;"
                              dst (emit_conv elem_ty operand)))
                       operands
                   end
               | "ctor" | "aggregate_record" ->
                   let tag =
                     match attr op "tag_id" with Some t -> t | None -> "0"
                   in
                   let arg_tys =
                     match attr op (if kind = "ctor" then "arg_tys" else "field_tys") with
                     | Some s -> String.split_on_char ';' s
                     | None -> []
                   in
                   let indices =
                     if kind = "ctor" then List.init (List.length operands) (fun i -> i)
                     else
                       (match attr op "field_indices" with
                        | Some s ->
                            List.filter_map int_of_string_opt
                              (String.split_on_char ',' s)
                        | None -> List.init (List.length operands) (fun i -> i))
                   in
                   let nslots =
                     List.fold_left max 0 (List.map succ indices)
                   in
                   begin
                     line
                       (Printf.sprintf "%s = .{ .t = new_term(%s, %d) };" dst tag
                          nslots);
                     List.iteri
                       (fun i operand ->
                         let slot = try List.nth indices i with _ -> i in
                         let vty = try List.nth arg_tys i with _ -> "integer" in
                         line
                           (Printf.sprintf "term_set(%s.t, %d, %s);" dst slot
                              (emit_conv vty operand)))
                       operands
                   end
               | other ->
                   fail ("zig backend: unsupported alloc kind " ^ other))
          | "x.rc", ("retain" | "release" | "reuse") -> ()
          | "x.core", "goto" -> (
              match attr op "target" with
              | Some ts -> (
                  match int_of_string_opt ts with
                  | Some ti -> emit_phi_assigns ti op.op_operands ind
                  | None -> fail "zig backend: bad goto target")
              | None -> fail "zig backend: goto without target")
          | "x.core", "branch" ->
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let rest =
                match op.op_operands with [] -> [] | _ :: r -> r
              in
              let rec take n = function
                | [] -> []
                | _ :: xs when n = 0 -> []
                | x :: xs -> x :: take (n - 1) xs
              in
              let rec drop n xs =
                if n <= 0 then xs
                else match xs with [] -> [] | _ :: rest -> drop (n - 1) rest
              in
              let then_args = take tac rest in
              let else_args = drop tac rest in
              (match (attr op "then", attr op "else") with
               | Some tt, Some et -> (
                   match (int_of_string_opt tt, int_of_string_opt et) with
                   | Some ti, Some ei ->
                       line (Printf.sprintf "if (vb(%s)) {" (op1 operands));
                       emit_phi_assigns ti then_args (ind ^ "    ");
                       line "} else {";
                       emit_phi_assigns ei else_args (ind ^ "    ");
                       line "}"
                   | _ -> fail "zig backend: bad branch target")
               | _ -> fail "zig backend: branch without targets")
          | "x.core", "return" ->
              (match operands with
               | [] -> line "return .{ .i = 0 };"
               | x :: _ -> line (Printf.sprintf "return %s;" x))
          | "x.core", "unreachable" -> line "unreachable;"
          | "x.core", "func" -> ()
          | dialect, opname ->
              fail
                (Printf.sprintf
                   "zig backend: unsupported op %s.%s in %s (bb%d op %d)"
                   dialect opname name bi oi)
          end)
        blk.blk_ops;
      Buffer.add_string buf "            },\n")
    blocks;
  Buffer.add_string buf "            else => unreachable,\n        }\n    }\n}\n\n";
  match !err with Some e -> Error e | None -> Ok (Buffer.contents buf)

let emit_zig (m : module_) : (string, backend_error) result =
  let globals = global_names m in
  let rec go acc = function
    | [] ->
        let has_main =
          List.exists (fun f -> func_name f = "main") (func_ops m)
        in
        let entry =
          if has_main then
            "pub fn main() void {\n\
             \    arena = std.heap.ArenaAllocator.init(std.heap.smp_allocator);\n\
             \    alloc = arena.allocator();\n\
             \    threaded = std.Io.Threaded.init(alloc, .{});\n\
             \    io_inst = threaded.io();\n\
             \    out_writer = std.Io.File.stdout().writer(io_inst, &out_buf);\n\
             \    in_reader = std.Io.File.stdin().reader(io_inst, &in_buf);\n\
             \    _ = x_main();\n\
             \    out_writer.interface.flush() catch {};\n}\n"
          else ""
        in
        Ok (zig_runtime_preamble ^ String.concat "" (List.rev acc) ^ entry)
    | f :: rest -> (
        match emit_zig_func globals f with
        | Error e -> Error e
        | Ok s -> go (s :: acc) rest)
  in
  go [] (func_ops m)

(** {1 Java backend: pc-dispatch loop over boxed V, single Main class} *)

let jv_escape (s : string) : string =
  let b = Buffer.create (String.length s + 8) in
  Buffer.add_char b '"';
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c when Char.code c < 32 ->
          Buffer.add_string b (Printf.sprintf "\\u%04x" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b

let jv_is_keyword (s : string) : bool =
  List.mem s
    [ "abstract"; "continue"; "for"; "new"; "switch"; "assert"; "default";
      "goto"; "package"; "synchronized"; "boolean"; "do"; "if"; "private";
      "this"; "break"; "double"; "implements"; "protected"; "throw";
      "byte"; "else"; "import"; "public"; "throws"; "case"; "enum";
      "instanceof"; "return"; "transient"; "catch"; "extends"; "int";
      "short"; "try"; "char"; "final"; "interface"; "static"; "void";
      "class"; "finally"; "long"; "strictfp"; "volatile"; "const";
      "float"; "native"; "super"; "while"; "var"; "yield"; "record";
      "sealed"; "permits" ]

let jv_name (n : string) : string =
  let valid =
    n <> ""
    && String.for_all
         (fun c ->
           (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
           || (c >= '0' && c <= '9') || c = '_' || c = '$')
         n
    && not (n.[0] >= '0' && n.[0] <= '9')
  in
  if n = "main" then "x_main"
  else if valid && not (jv_is_keyword n) then n
  else "x_" ^ n

let jv_is_float_ty (t : string) : bool = String.starts_with ~prefix:"float" t

let jv_is_int_ty (t : string) : bool =
  List.mem t [ "integer"; "boolean"; "character"; "unit"; "dynamic" ]
  || String.starts_with ~prefix:"'" t

let jv_default (ty : string) : string =
  if jv_is_float_ty ty then "V.ofF(0.0)"
  else if ty = "string" then "V.ofS(\"\")"
  else if ty = "boolean" then "V.ofB(false)"
  else if String.starts_with ~prefix:"list<" ty then "V.ofL(new ArrayList<>())"
  else "V.ofI(0)"

let jv_runtime_preamble =
  "// generated by x-codegen (Java backend) from XIR.\n\
   import java.io.*;\nimport java.math.*;\nimport java.util.*;\n\n\
   public class Main {\n\n\
   static final class V {\n\
   \    final int kind; // 0=int 1=float 2=str 3=bool 4=list 5=term\n\
   \    long i; double f; String s; boolean b;\n\
   \    ArrayList<V> l; long tag; V[] slots;\n\
   \    private V(int k) { this.kind = k; }\n\
   \    static V ofI(long v) { V r = new V(0); r.i = v; return r; }\n\
   \    static V ofF(double v) { V r = new V(1); r.f = v; return r; }\n\
   \    static V ofS(String v) { V r = new V(2); r.s = v; return r; }\n\
   \    static V ofB(boolean v) { V r = new V(3); r.b = v; return r; }\n\
   \    static V ofL(ArrayList<V> v) { V r = new V(4); r.l = v; return r; }\n\
   \    static V ofT(long tag, V[] slots) { V r = new V(5); r.tag = tag; r.slots = slots; return r; }\n\
   \    V cloneVal() { return this; }\n\
   \    String disp() {\n\
   \        if (kind == 0) return Long.toString(i);\n\
   \        if (kind == 1) return Main.fmtf(f);\n\
   \        if (kind == 2) return s;\n\
   \        if (kind == 3) return b ? \"true\" : \"false\";\n\
   \        return \"0\";\n    }\n}\n\n\
   static String fmtf(double f) {\n\
   \    String s = Double.toString(f);\n\
   \    if (s.endsWith(\".0\")) s = s.substring(0, s.length() - 2);\n\
   \    return s;\n}\n\n\
   static long vi(V v) {\n\
   \    if (v.kind == 0) return v.i;\n\
   \    if (v.kind == 3) return v.b ? 1L : 0L;\n\
   \    if (v.kind == 1) return (long) v.f;\n\
   \    return 0L;\n}\n\n\
   static double vf(V v) {\n\
   \    if (v.kind == 1) return v.f;\n\
   \    if (v.kind == 0) return (double) v.i;\n\
   \    if (v.kind == 3) return v.b ? 1.0 : 0.0;\n\
   \    return 0.0;\n}\n\n\
   static boolean vb(V v) {\n\
   \    if (v.kind == 3) return v.b;\n\
   \    if (v.kind == 0) return v.i != 0;\n\
   \    if (v.kind == 1) return v.f != 0.0;\n\
   \    return false;\n}\n\n\
   static String vs(V v) {\n\
   \    if (v.kind == 2) return v.s;\n\
   \    return v.disp();\n}\n\n\
   static long chrAt(String s, long idx) {\n\
   \    if (idx < 0 || idx >= s.length()) return 0L;\n\
   \    return s.charAt((int) idx);\n}\n\n\
   static String fromCode(long c) {\n\
   \    if (c < 0 || c > 0x10FFFF) return \"?\";\n\
   \    return new String(Character.toChars((int) c));\n}\n\n\
   static long parseI(String s) {\n\
   \    int i = 0; int n = s.length();\n\
   \    while (i < n && (s.charAt(i) == ' ' || s.charAt(i) == '\\t')) i++;\n\
   \    boolean neg = false;\n\
   \    if (i < n && (s.charAt(i) == '-' || s.charAt(i) == '+')) { neg = s.charAt(i) == '-'; i++; }\n\
   \    long v = 0;\n\
   \    while (i < n && s.charAt(i) >= '0' && s.charAt(i) <= '9') { v = v * 10 + (s.charAt(i) - '0'); i++; }\n\
   \    return neg ? -v : v;\n}\n\n\
   static double parseF(String s) {\n\
   \    try { return Double.parseDouble(s.trim()); } catch (Exception e) { return 0.0; }\n}\n\n\
   static BufferedReader stdinReader;\n\
   static String readLineX() {\n\
   \    try {\n\
   \        if (stdinReader == null) stdinReader = new BufferedReader(new InputStreamReader(System.in));\n\
   \        String line = stdinReader.readLine();\n\
   \        return line == null ? \"\" : line;\n\
   \    } catch (IOException e) { return \"\"; }\n}\n\n\
   static void printX(String s) {\n\
   \    System.out.print(s);\n\
   \    System.out.flush();\n}\n\n"

let emit_jv_func (globals : (int, string) Hashtbl.t) (fop : operation) :
    (string, backend_error) result =
  let name = func_name fop in
  let params = func_params fop in
  let blocks = func_region fop in
  let ty_map : (int, string) Hashtbl.t = Hashtbl.create 63 in
  List.iter
    (fun (k, v) ->
      if String.starts_with ~prefix:"local_ty_" k then
        match int_of_string_opt
                (String.sub k 9 (String.length k - 9)) with
        | Some id -> Hashtbl.replace ty_map id v
        | None -> ())
    fop.op_attrs;
  let const_vals : (int, string) Hashtbl.t = Hashtbl.create 31 in
  List.iter
    (fun blk ->
      List.iter
        (fun op ->
          (match (attr op "ty", op.op_results) with
           | Some t, id :: _ ->
               if not (Hashtbl.mem ty_map id) then
                 Hashtbl.replace ty_map id t
           | _ -> ());
          if op.op_name = "const" then
            match (attr op "value", op.op_results) with
            | Some v, id :: _ -> Hashtbl.replace const_vals id v
            | _ -> ())
        blk.blk_ops)
    blocks;
  let ty_of_vid (v : int) : string =
    match Hashtbl.find_opt ty_map v with Some t -> t | None -> "integer"
  in
  let buf = Buffer.create 4096 in
  let err = ref None in
  let fail msg = if !err = None then err := Some msg in
  let emit_conv (t : string) (e : string) : string =
    if jv_is_float_ty t then Printf.sprintf "V.ofF(vf(%s))" e
    else if jv_is_int_ty t then Printf.sprintf "V.ofI(vi(%s))" e
    else e
  in
  let as_string_jv (t : string) (e : string) : string =
    if t = "string" then Printf.sprintf "vs(%s)" e
    else if jv_is_float_ty t then Printf.sprintf "fmtf(vf(%s))" e
    else if t = "character" then Printf.sprintf "fromCode(vi(%s))" e
    else Printf.sprintf "%s.disp()" e
  in
  let values : (int, unit) Hashtbl.t = Hashtbl.create 31 in
  List.iter (fun v -> Hashtbl.replace values v ()) params;
  List.iter
    (fun blk ->
      List.iter (fun v -> Hashtbl.replace values v ()) blk.blk_args;
      List.iter
        (fun op -> List.iter (fun v -> Hashtbl.replace values v ()) op.op_results)
        blk.blk_ops)
    blocks;
  let param_set : (int, unit) Hashtbl.t = Hashtbl.create 7 in
  List.iter (fun v -> Hashtbl.replace param_set v ()) params;
  Buffer.add_string buf
    (Printf.sprintf "    static V %s(%s) {\n" (jv_name name)
       (String.concat ", "
          (List.map (fun v -> Printf.sprintf "V %s" (vid v)) params)));
  Hashtbl.fold (fun k _ acc -> k :: acc) values []
  |> List.sort compare
  |> List.iter (fun v ->
         if not (Hashtbl.mem param_set v) then
           Buffer.add_string buf
             (Printf.sprintf "        V %s = %s;\n" (vid v)
                (jv_default (ty_of_vid v))));
  let block_ends_return : (int, unit) Hashtbl.t = Hashtbl.create 7 in
  Buffer.add_string buf "        int pc = 0;\n        while (true) {\n            switch (pc) {\n";
  List.iteri
    (fun bi blk ->
      Buffer.add_string buf (Printf.sprintf "                case %d: {\n" bi);
      let ind = "                    " in
      let emit_phi_assigns (target : int) (args : int list) (pfx : string) : unit =
        let tb = List.nth blocks target in
        begin
          List.iteri
            (fun i src ->
              Buffer.add_string buf
                (Printf.sprintf "%sV _t%d_%d = %s;\n" pfx bi i (vid src)))
            args;
          List.iteri
            (fun i _ ->
              let argvid = List.nth tb.blk_args i in
              Buffer.add_string buf
                (Printf.sprintf "%s%s = _t%d_%d;\n" pfx (vid argvid) bi i))
            (List.mapi (fun i _ -> i) args);
          Buffer.add_string buf (Printf.sprintf "%spc = %d;\n" pfx target)
        end
      in
      List.iteri
        (fun oi op ->
          if !err = None then begin
          let dst =
            match first_result op with Some v -> vid v | None -> "v0"
          in
          let dst_vid =
            match first_result op with Some v -> v | None -> 0
          in
          let operands = List.map vid op.op_operands in
          let operand_tys = List.map ty_of_vid op.op_operands in
          let op1 = function [] -> "V.ofI(0)" | x :: _ -> x in
          let op2 = function [] -> "V.ofI(0)" | _ :: x :: _ -> x | _ -> "V.ofI(0)" in
          let op3 = function [] -> "V.ofI(0)" | _ :: _ :: x :: _ -> x | _ -> "V.ofI(0)" in
          let line s = Buffer.add_string buf (ind ^ s ^ "\n") in
          match (op.op_dialect, op.op_name) with
          | "x.core", "const" ->
              let ty = match attr op "ty" with Some t -> t | None -> "integer" in
              let value = match attr op "value" with Some v -> v | None -> "0" in
              let lit =
                match ty with
                | "string" -> Printf.sprintf "V.ofS(%s)" (jv_escape value)
                | "boolean" ->
                    Printf.sprintf "V.ofB(%s)" (if value = "true" then "true" else "false")
                | "unit" -> "V.ofI(0)"
                | "float" ->
                    Printf.sprintf "V.ofF(%s)"
                      (let fl =
                         if String.length value > 0
                            && value.[String.length value - 1] = '.'
                         then String.sub value 0 (String.length value - 1) ^ ".0"
                         else if
                           String.contains value '.' || String.contains value 'e'
                           || String.contains value 'E'
                         then value
                         else value ^ ".0"
                       in
                       fl)
                | "character" -> (
                    match int_of_string_opt value with
                    | Some n -> Printf.sprintf "V.ofI(%dL)" n
                    | None ->
                        Printf.sprintf "V.ofI(%dL)"
                          (if value = "" then 0 else Char.code value.[0]))
                | _ -> Printf.sprintf "V.ofI(%sL)" value
              in
              line (Printf.sprintf "%s = %s;" dst lit)
          | "x.core", "global" ->
              line (Printf.sprintf "%s = %s;" dst (jv_default (ty_of_vid dst_vid)))
          | "x.core", "copy" | "x.core", "await" ->
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", _
            when List.mem op.op_name
                   [ "add"; "sub"; "mul"; "div"; "rem"; "eq"; "ne"; "lt";
                     "le"; "gt"; "ge"; "and"; "or"; "concat" ] ->
              let mir = mir_op_of op op.op_name in
              let ta = match operand_tys with [] -> "" | t :: _ -> t in
              let tb = match operand_tys with _ :: t :: _ -> t | _ -> "" in
              let a = op1 operands and b = op2 operands in
              let is_float = jv_is_float_ty ta || jv_is_float_ty tb in
              let both_str = ta = "string" && tb = "string" in
              let expr =
                if (mir = "+" || mir = "++") && (ta = "string" || tb = "string")
                then
                  Printf.sprintf "V.ofS(%s + %s)"
                    (as_string_jv ta a) (as_string_jv tb b)
                else if mir = "&&" then
                  Printf.sprintf "V.ofB(vb(%s) && vb(%s))" a b
                else if mir = "||" then
                  Printf.sprintf "V.ofB(vb(%s) || vb(%s))" a b
                else if mir = "==" || mir = "!=" || mir = "<" || mir = "<="
                        || mir = ">" || mir = ">="
                then
                  let cmp =
                    if both_str then Printf.sprintf "vs(%s)" a
                    else if is_float then Printf.sprintf "vf(%s)" a
                    else Printf.sprintf "vi(%s)" a
                  in
                  let cmp2 =
                    if both_str then Printf.sprintf "vs(%s)" b
                    else if is_float then Printf.sprintf "vf(%s)" b
                    else Printf.sprintf "vi(%s)" b
                  in
                  if both_str then
                    Printf.sprintf "V.ofB(%s.compareTo(%s) %s 0)" cmp cmp2
                      (c_binop mir)
                  else
                    Printf.sprintf "V.ofB(%s %s %s)" cmp (c_binop mir) cmp2
                else if is_float then
                  Printf.sprintf "V.ofF(vf(%s) %s vf(%s))" a (c_binop mir) b
                else
                  Printf.sprintf "V.ofI(vi(%s) %s vi(%s))" a (c_binop mir) b
              in
              line (Printf.sprintf "%s = %s;" dst expr)
          | "x.core", "neg" ->
              if jv_is_float_ty (match operand_tys with [] -> "" | t :: _ -> t)
              then
                line (Printf.sprintf "%s = V.ofF(-vf(%s));" dst (op1 operands))
              else
                line (Printf.sprintf "%s = V.ofI(-vi(%s));" dst (op1 operands))
          | "x.core", "not" ->
              line (Printf.sprintf "%s = V.ofB(!vb(%s));" dst (op1 operands))
          | "x.core", "bitnot" ->
              line (Printf.sprintf "%s = V.ofI(~vi(%s));" dst (op1 operands))
          | "x.core", "len" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              if base_ty = "string" then
                line
                  (Printf.sprintf "%s = V.ofI((long) vs(%s).length());" dst
                     (op1 operands))
              else
                line
                  (Printf.sprintf "%s = V.ofI((long) %s.l.size());" dst
                     (op1 operands))
          | "x.core", "list_push" ->
              let elem_ty =
                c_ty_of_list_elem (ty_of_vid (match operand_tys with [] -> 0 | t :: _ -> 0))
              in
              let _ = elem_ty in
              let base_ty = match operand_tys with [] -> "" | t :: _ -> t in
              line
                (Printf.sprintf "%s.l.add(%s);" (op1 operands)
                   (emit_conv (c_ty_of_list_elem base_ty) (op2 operands)));
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", "list_set" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              line
                (Printf.sprintf
                   "if (vi(%s) >= 0 && vi(%s) < %s.l.size()) %s.l.set((int) vi(%s), %s);"
                   (op2 operands) (op2 operands) (op1 operands) (op1 operands)
                   (op2 operands)
                   (emit_conv (c_ty_of_list_elem base_ty) (op3 operands)));
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", "index" ->
              let base_ty =
                match attr op "base_ty" with
                | Some t -> t
                | None -> (match operand_tys with [] -> "" | t :: _ -> t)
              in
              if base_ty = "string" then
                line
                  (Printf.sprintf "%s = V.ofI(chrAt(vs(%s), vi(%s)));" dst
                     (op1 operands) (op2 operands))
              else if String.starts_with ~prefix:"(" base_ty then begin
                let idx =
                  match op.op_operands with
                  | _ :: i :: _ ->
                      (match Hashtbl.find_opt const_vals i with
                       | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                       | None -> 0)
                  | _ -> 0
                in
                line
                  (Printf.sprintf "%s = %s;" dst
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf "%s.slots[%d]" (op1 operands) idx)))
              end else
                line
                  (Printf.sprintf
                     "%s = %s;" dst
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf
                           "(vi(%s) >= 0 && vi(%s) < %s.l.size() ? %s.l.get((int) vi(%s)) : V.ofI(0))"
                           (op2 operands) (op2 operands) (op1 operands)
                           (op1 operands) (op2 operands))))
          | "x.core", "ctor_tag" ->
              line (Printf.sprintf "%s = V.ofI(%s.tag);" dst (op1 operands))
          | "x.core", ("ctor_arg" | "field") ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              line
                (Printf.sprintf "%s = %s;" dst
                   (emit_conv (ty_of_vid dst_vid)
                      (Printf.sprintf "%s.slots[%d]" (op1 operands) idx)))
          | "x.core", "field_set" ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              let value_ty =
                match attr op "value_ty" with Some t -> t | None -> "integer"
              in
              line
                (Printf.sprintf "%s.slots[%d] = %s;" (op1 operands) idx
                   (emit_conv value_ty (op2 operands)));
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", "cast" ->
              let target_ty = ty_of_vid dst_vid in
              let from_ty =
                match attr op "from_ty" with Some t -> t | None -> ""
              in
              let arg = op1 operands in
              let expr =
                if target_ty = "string" then
                  Printf.sprintf "V.ofS(%s)" (as_string_jv from_ty arg)
                else if jv_is_float_ty target_ty then
                  if from_ty = "string" then
                    Printf.sprintf "V.ofF(parseF(vs(%s)))" arg
                  else Printf.sprintf "V.ofF(vf(%s))" arg
                else if jv_is_int_ty target_ty then
                  if from_ty = "string" then
                    Printf.sprintf "V.ofI(parseI(vs(%s)))" arg
                  else Printf.sprintf "V.ofI(vi(%s))" arg
                else arg
              in
              line (Printf.sprintf "%s = %s;" dst expr)
          | "x.core", "call" ->
              let callee =
                match callee_name globals op with
                | Some n -> strip_fn_prefix n
                | None -> "<unknown>"
              in
              let args = match operands with _ :: rest -> rest | [] -> [] in
              let arg_tys =
                match operand_tys with _ :: rest -> rest | [] -> []
              in
              if String.starts_with ~prefix:"effect:" callee then
                fail ("java backend: effect call not supported: " ^ callee)
              else if callee = "sqrt" then
                line
                  (Printf.sprintf "%s = V.ofF(Math.sqrt(vf(%s)));" dst (op1 args))
              else if callee = "floor" then
                line
                  (Printf.sprintf "%s = V.ofF(Math.floor(vf(%s)));" dst (op1 args))
              else if callee = "fabs" then
                line
                  (Printf.sprintf "%s = V.ofF(Math.abs(vf(%s)));" dst (op1 args))
              else if callee = "println" || callee = "print" then begin
                let at = match arg_tys with [] -> "" | t :: _ -> t in
                let expr =
                  match at with
                  | "string" -> Printf.sprintf "vs(%s)" (op1 args)
                  | "character" ->
                      Printf.sprintf "fromCode(vi(%s))" (op1 args)
                  | t when jv_is_float_ty t ->
                      Printf.sprintf "fmtf(vf(%s))" (op1 args)
                  | _ -> Printf.sprintf "%s.disp()" (op1 args)
                in
                let suffix = if callee = "println" then "\\n" else "" in
                line (Printf.sprintf "printX(%s + \"%s\");" expr suffix);
                line (Printf.sprintf "%s = V.ofI(0);" dst)
              end else if callee = "read_line" then
                line (Printf.sprintf "%s = V.ofS(readLineX());" dst)
              else
                line
                  (Printf.sprintf "%s = %s(%s);" dst (jv_name callee)
                     (String.concat ", " args))
          | "x.rc", "alloc" ->
              let kind =
                match attr op "alloc_kind" with
                | Some k -> k
                | None -> op.op_name
              in
              (match kind with
               | "aggregate_list" ->
                   let elem_ty =
                     let t = ty_of_vid (match op.op_results with [] -> 0 | v :: _ -> v) in
                     c_ty_of_list_elem t
                   in
                   begin
                     line
                       (Printf.sprintf "%s = V.ofL(new ArrayList<>());" dst);
                     List.iteri
                       (fun i operand ->
                         line
                           (Printf.sprintf "%s.l.add(%s);" dst
                              (emit_conv elem_ty operand));
                         let _ = i in
                         ())
                       operands
                   end
               | "ctor" | "aggregate_record" ->
                   let tag =
                     match attr op "tag_id" with Some t -> t | None -> "0"
                   in
                   let arg_tys =
                     match attr op (if kind = "ctor" then "arg_tys" else "field_tys") with
                     | Some s -> String.split_on_char ';' s
                     | None -> []
                   in
                   let indices =
                     if kind = "ctor" then List.init (List.length operands) (fun i -> i)
                     else
                       (match attr op "field_indices" with
                        | Some s ->
                            List.filter_map int_of_string_opt
                              (String.split_on_char ',' s)
                        | None -> List.init (List.length operands) (fun i -> i))
                   in
                   let nslots =
                     List.fold_left max 0 (List.map succ indices)
                   in
                   begin
                     line
                       (Printf.sprintf "%s = V.ofT(%sL, new V[%d]);" dst tag
                          nslots);
                     List.iteri
                       (fun i v ->
                         line (Printf.sprintf "%s.slots[%d] = V.ofI(0);" dst i))
                       (List.init nslots (fun _ -> ()));
                     List.iteri
                       (fun i operand ->
                         let slot = try List.nth indices i with _ -> i in
                         let vty = try List.nth arg_tys i with _ -> "integer" in
                         line
                           (Printf.sprintf "%s.slots[%d] = %s;" dst slot
                              (emit_conv vty operand)))
                       operands
                   end
               | other ->
                   fail ("java backend: unsupported alloc kind " ^ other))
          | "x.rc", ("retain" | "release" | "reuse") -> ()
          | "x.core", "goto" -> (
              match attr op "target" with
              | Some ts -> (
                  match int_of_string_opt ts with
                  | Some ti -> emit_phi_assigns ti op.op_operands ind
                  | None -> fail "java backend: bad goto target")
              | None -> fail "java backend: goto without target")
          | "x.core", "branch" ->
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let rest =
                match op.op_operands with [] -> [] | _ :: r -> r
              in
              let rec take n = function
                | [] -> []
                | _ :: xs when n = 0 -> []
                | x :: xs -> x :: take (n - 1) xs
              in
              let rec drop n xs =
                if n <= 0 then xs
                else match xs with [] -> [] | _ :: rest -> drop (n - 1) rest
              in
              let then_args = take tac rest in
              let else_args = drop tac rest in
              (match (attr op "then", attr op "else") with
               | Some tt, Some et -> (
                   match (int_of_string_opt tt, int_of_string_opt et) with
                   | Some ti, Some ei ->
                       line (Printf.sprintf "if (vb(%s)) {" (op1 operands));
                       emit_phi_assigns ti then_args (ind ^ "    ");
                       line "} else {";
                       emit_phi_assigns ei else_args (ind ^ "    ");
                       line "}"
                   | _ -> fail "java backend: bad branch target")
               | _ -> fail "java backend: branch without targets")
          | "x.core", "return" ->
              Hashtbl.replace block_ends_return bi ();
              (match operands with
               | [] -> line "return V.ofI(0);"
               | x :: _ -> line (Printf.sprintf "return %s;" x))
          | "x.core", "unreachable" ->
              Hashtbl.replace block_ends_return bi ();
              line "throw new RuntimeException(\"unreachable\");"
          | "x.core", "func" -> ()
          | dialect, opname ->
              fail
                (Printf.sprintf
                   "java backend: unsupported op %s.%s in %s (bb%d op %d)"
                   dialect opname name bi oi)
          end)
        blk.blk_ops;
      if Hashtbl.mem block_ends_return bi then
        Buffer.add_string buf "                }\n"
      else
        Buffer.add_string buf "                    break;\n                }\n")
    blocks;
  Buffer.add_string buf
    "                default: throw new RuntimeException(\"bad pc\");\n            }\n        }\n    }\n\n";
  match !err with Some e -> Error e | None -> Ok (Buffer.contents buf)

let emit_java (m : module_) : (string, backend_error) result =
  let globals = global_names m in
  let rec go acc = function
    | [] ->
        let has_main =
          List.exists (fun f -> func_name f = "main") (func_ops m)
        in
        Ok
          (jv_runtime_preamble ^ String.concat "" (List.rev acc)
           ^ (if has_main then
                "    public static void main(String[] args) {\n        x_main();\n    }\n}\n"
              else "}\n"))
    | f :: rest -> (
        match emit_jv_func globals f with
        | Error e -> Error e
        | Ok s -> go (s :: acc) rest)
  in
  go [] (func_ops m)

(** {1 C# backend: pc-dispatch loop over boxed V, static class Program} *)

let cs_escape (s : string) : string =
  let b = Buffer.create (String.length s + 8) in
  Buffer.add_char b '"';
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c when Char.code c < 32 ->
          Buffer.add_string b (Printf.sprintf "\\u%04x" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b

let cs_is_keyword (s : string) : bool =
  List.mem s
    [ "abstract"; "as"; "base"; "bool"; "break"; "byte"; "case"; "catch";
      "char"; "checked"; "class"; "const"; "continue"; "decimal";
      "default"; "delegate"; "do"; "double"; "else"; "enum"; "event";
      "explicit"; "extern"; "false"; "finally"; "fixed"; "float"; "for";
      "foreach"; "goto"; "if"; "implicit"; "in"; "int"; "interface";
      "internal"; "is"; "lock"; "long"; "namespace"; "new"; "null";
      "object"; "operator"; "out"; "override"; "params"; "private";
      "protected"; "public"; "readonly"; "ref"; "return"; "sbyte";
      "sealed"; "short"; "sizeof"; "stackalloc"; "static"; "string";
      "struct"; "switch"; "this"; "throw"; "true"; "try"; "typeof";
      "uint"; "ulong"; "unchecked"; "unsafe"; "ushort"; "using";
      "virtual"; "void"; "volatile"; "while"; "add"; "alias"; "async";
      "await"; "dynamic"; "get"; "global"; "partial"; "record"; "set";
      "value"; "var"; "where"; "yield" ]

let cs_name (n : string) : string =
  let valid =
    n <> ""
    && String.for_all
         (fun c ->
           (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
           || (c >= '0' && c <= '9') || c = '_'
           || c = '@')
         n
    && not (n.[0] >= '0' && n.[0] <= '9')
  in
  if n = "main" then "x_main"
  else if valid && not (cs_is_keyword n) then n
  else "x_" ^ n

let cs_is_float_ty (t : string) : bool = String.starts_with ~prefix:"float" t

let cs_is_int_ty (t : string) : bool =
  List.mem t [ "integer"; "boolean"; "character"; "unit"; "dynamic" ]
  || String.starts_with ~prefix:"'" t

let cs_default (ty : string) : string =
  if cs_is_float_ty ty then "V.OfF(0.0)"
  else if ty = "string" then "V.OfS(\"\")"
  else if ty = "boolean" then "V.OfB(false)"
  else if String.starts_with ~prefix:"list<" ty then
    "V.OfL(new List<V>())"
  else "V.OfI(0)"

let cs_runtime_preamble =
  "// generated by x-codegen (C# backend) from XIR.\n\
   using System;\nusing System.Collections.Generic;\nusing System.Globalization;\nusing System.IO;\n\n\
   static class Program {\n\n\
   sealed class V {\n\
   \    public readonly int Kind; // 0=int 1=float 2=str 3=bool 4=list 5=term\n\
   \    public long I; public double F; public string S; public bool B;\n\
   \    public List<V> L; public long Tag; public V[] Slots;\n\
   \    private V(int k) { Kind = k; }\n\
   \    public static V OfI(long v) { var r = new V(0); r.I = v; return r; }\n\
   \    public static V OfF(double v) { var r = new V(1); r.F = v; return r; }\n\
   \    public static V OfS(string v) { var r = new V(2); r.S = v; return r; }\n\
   \    public static V OfB(bool v) { var r = new V(3); r.B = v; return r; }\n\
   \    public static V OfL(List<V> v) { var r = new V(4); r.L = v; return r; }\n\
   \    public static V OfT(long tag, V[] slots) { var r = new V(5); r.Tag = tag; r.Slots = slots; return r; }\n\
   \    public string Disp() {\n\
   \        if (Kind == 0) return I.ToString(CultureInfo.InvariantCulture);\n\
   \        if (Kind == 1) return Fmtf(F);\n\
   \        if (Kind == 2) return S;\n\
   \        if (Kind == 3) return B ? \"true\" : \"false\";\n\
   \        return \"0\";\n    }\n}\n\n\
   static string Fmtf(double f) {\n\
   \    string s = f.ToString(\"R\", CultureInfo.InvariantCulture);\n\
   \    if (s.EndsWith(\".0\")) s = s.Substring(0, s.Length - 2);\n\
   \    return s;\n}\n\n\
   static long Vi(V v) {\n\
   \    if (v.Kind == 0) return v.I;\n\
   \    if (v.Kind == 3) return v.B ? 1L : 0L;\n\
   \    if (v.Kind == 1) return (long) v.F;\n\
   \    return 0L;\n}\n\n\
   static double Vf(V v) {\n\
   \    if (v.Kind == 1) return v.F;\n\
   \    if (v.Kind == 0) return (double) v.I;\n\
   \    if (v.Kind == 3) return v.B ? 1.0 : 0.0;\n\
   \    return 0.0;\n}\n\n\
   static bool Vb(V v) {\n\
   \    if (v.Kind == 3) return v.B;\n\
   \    if (v.Kind == 0) return v.I != 0;\n\
   \    if (v.Kind == 1) return v.F != 0.0;\n\
   \    return false;\n}\n\n\
   static string Vs(V v) {\n\
   \    if (v.Kind == 2) return v.S;\n\
   \    return v.Disp();\n}\n\n\
   static long ChrAt(string s, long idx) {\n\
   \    if (idx < 0 || idx >= s.Length) return 0L;\n\
   \    return s[(int) idx];\n}\n\n\
   static string FromCode(long c) {\n\
   \    if (c < 0 || c > 0x10FFFF) return \"?\";\n\
   \    return char.ConvertFromUtf32((int) c);\n}\n\n\
   static long ParseI(string s) {\n\
   \    int i = 0; int n = s.Length;\n\
   \    while (i < n && (s[i] == ' ' || s[i] == '\\t')) i++;\n\
   \    bool neg = false;\n\
   \    if (i < n && (s[i] == '-' || s[i] == '+')) { neg = s[i] == '-'; i++; }\n\
   \    long v = 0;\n\
   \    while (i < n && s[i] >= '0' && s[i] <= '9') { v = v * 10 + (s[i] - '0'); i++; }\n\
   \    return neg ? -v : v;\n}\n\n\
   static double ParseF(string s) {\n\
   \    double v;\n\
   \    return double.TryParse(s.Trim(), NumberStyles.Float, CultureInfo.InvariantCulture, out v) ? v : 0.0;\n}\n\n\
   static string ReadLineX() {\n\
   \    string line = Console.ReadLine();\n\
   \    return line == null ? \"\" : line;\n}\n\n\
   static void PrintX(string s) {\n\
   \    Console.Out.Write(s);\n\
   \    Console.Out.Flush();\n}\n\n"

let emit_cs_func (globals : (int, string) Hashtbl.t) (fop : operation) :
    (string, backend_error) result =
  let name = func_name fop in
  let params = func_params fop in
  let blocks = func_region fop in
  let ty_map : (int, string) Hashtbl.t = Hashtbl.create 63 in
  List.iter
    (fun (k, v) ->
      if String.starts_with ~prefix:"local_ty_" k then
        match int_of_string_opt
                (String.sub k 9 (String.length k - 9)) with
        | Some id -> Hashtbl.replace ty_map id v
        | None -> ())
    fop.op_attrs;
  let const_vals : (int, string) Hashtbl.t = Hashtbl.create 31 in
  List.iter
    (fun blk ->
      List.iter
        (fun op ->
          (match (attr op "ty", op.op_results) with
           | Some t, id :: _ ->
               if not (Hashtbl.mem ty_map id) then
                 Hashtbl.replace ty_map id t
           | _ -> ());
          if op.op_name = "const" then
            match (attr op "value", op.op_results) with
            | Some v, id :: _ -> Hashtbl.replace const_vals id v
            | _ -> ())
        blk.blk_ops)
    blocks;
  let ty_of_vid (v : int) : string =
    match Hashtbl.find_opt ty_map v with Some t -> t | None -> "integer"
  in
  let buf = Buffer.create 4096 in
  let err = ref None in
  let fail msg = if !err = None then err := Some msg in
  let emit_conv (t : string) (e : string) : string =
    if cs_is_float_ty t then Printf.sprintf "V.OfF(Vf(%s))" e
    else if cs_is_int_ty t then Printf.sprintf "V.OfI(Vi(%s))" e
    else e
  in
  let as_string_cs (t : string) (e : string) : string =
    if t = "string" then Printf.sprintf "Vs(%s)" e
    else if cs_is_float_ty t then Printf.sprintf "Fmtf(Vf(%s))" e
    else if t = "character" then Printf.sprintf "FromCode(Vi(%s))" e
    else Printf.sprintf "%s.Disp()" e
  in
  let values : (int, unit) Hashtbl.t = Hashtbl.create 31 in
  List.iter (fun v -> Hashtbl.replace values v ()) params;
  List.iter
    (fun blk ->
      List.iter (fun v -> Hashtbl.replace values v ()) blk.blk_args;
      List.iter
        (fun op -> List.iter (fun v -> Hashtbl.replace values v ()) op.op_results)
        blk.blk_ops)
    blocks;
  let param_set : (int, unit) Hashtbl.t = Hashtbl.create 7 in
  List.iter (fun v -> Hashtbl.replace param_set v ()) params;
  Buffer.add_string buf
    (Printf.sprintf "    static V %s(%s) {\n" (cs_name name)
       (String.concat ", "
          (List.map (fun v -> Printf.sprintf "V %s" (vid v)) params)));
  Hashtbl.fold (fun k _ acc -> k :: acc) values []
  |> List.sort compare
  |> List.iter (fun v ->
         if not (Hashtbl.mem param_set v) then
           Buffer.add_string buf
             (Printf.sprintf "        V %s = %s;\n" (vid v)
                (cs_default (ty_of_vid v))));
  let block_ends_return : (int, unit) Hashtbl.t = Hashtbl.create 7 in
  Buffer.add_string buf "        int pc = 0;\n        while (true) {\n            switch (pc) {\n";
  List.iteri
    (fun bi blk ->
      Buffer.add_string buf (Printf.sprintf "                case %d: {\n" bi);
      let ind = "                    " in
      let emit_phi_assigns (target : int) (args : int list) (pfx : string) : unit =
        let tb = List.nth blocks target in
        begin
          List.iteri
            (fun i src ->
              Buffer.add_string buf
                (Printf.sprintf "%sV _t%d_%d = %s;\n" pfx bi i (vid src)))
            args;
          List.iteri
            (fun i _ ->
              let argvid = List.nth tb.blk_args i in
              Buffer.add_string buf
                (Printf.sprintf "%s%s = _t%d_%d;\n" pfx (vid argvid) bi i))
            (List.mapi (fun i _ -> i) args);
          Buffer.add_string buf (Printf.sprintf "%spc = %d;\n" pfx target)
        end
      in
      List.iteri
        (fun oi op ->
          if !err = None then begin
          let dst =
            match first_result op with Some v -> vid v | None -> "v0"
          in
          let dst_vid =
            match first_result op with Some v -> v | None -> 0
          in
          let operands = List.map vid op.op_operands in
          let operand_tys = List.map ty_of_vid op.op_operands in
          let op1 = function [] -> "V.OfI(0)" | x :: _ -> x in
          let op2 = function [] -> "V.OfI(0)" | _ :: x :: _ -> x | _ -> "V.OfI(0)" in
          let op3 = function [] -> "V.OfI(0)" | _ :: _ :: x :: _ -> x | _ -> "V.OfI(0)" in
          let line s = Buffer.add_string buf (ind ^ s ^ "\n") in
          match (op.op_dialect, op.op_name) with
          | "x.core", "const" ->
              let ty = match attr op "ty" with Some t -> t | None -> "integer" in
              let value = match attr op "value" with Some v -> v | None -> "0" in
              let lit =
                match ty with
                | "string" -> Printf.sprintf "V.OfS(%s)" (cs_escape value)
                | "boolean" ->
                    Printf.sprintf "V.OfB(%s)" (if value = "true" then "true" else "false")
                | "unit" -> "V.OfI(0)"
                | "float" ->
                    Printf.sprintf "V.OfF(%s)"
                      (let fl =
                         if String.length value > 0
                            && value.[String.length value - 1] = '.'
                         then String.sub value 0 (String.length value - 1) ^ ".0"
                         else if
                           String.contains value '.' || String.contains value 'e'
                           || String.contains value 'E'
                         then value
                         else value ^ ".0"
                       in
                       fl)
                | "character" -> (
                    match int_of_string_opt value with
                    | Some n -> Printf.sprintf "V.OfI(%dL)" n
                    | None ->
                        Printf.sprintf "V.OfI(%dL)"
                          (if value = "" then 0 else Char.code value.[0]))
                | _ -> Printf.sprintf "V.OfI(%sL)" value
              in
              line (Printf.sprintf "%s = %s;" dst lit)
          | "x.core", "global" ->
              line (Printf.sprintf "%s = %s;" dst (cs_default (ty_of_vid dst_vid)))
          | "x.core", "copy" | "x.core", "await" ->
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", _
            when List.mem op.op_name
                   [ "add"; "sub"; "mul"; "div"; "rem"; "eq"; "ne"; "lt";
                     "le"; "gt"; "ge"; "and"; "or"; "concat" ] ->
              let mir = mir_op_of op op.op_name in
              let ta = match operand_tys with [] -> "" | t :: _ -> t in
              let tb = match operand_tys with _ :: t :: _ -> t | _ -> "" in
              let a = op1 operands and b = op2 operands in
              let is_float = cs_is_float_ty ta || cs_is_float_ty tb in
              let both_str = ta = "string" && tb = "string" in
              let expr =
                if (mir = "+" || mir = "++") && (ta = "string" || tb = "string")
                then
                  Printf.sprintf "V.OfS(%s + %s)"
                    (as_string_cs ta a) (as_string_cs tb b)
                else if mir = "&&" then
                  Printf.sprintf "V.OfB(Vb(%s) && Vb(%s))" a b
                else if mir = "||" then
                  Printf.sprintf "V.OfB(Vb(%s) || Vb(%s))" a b
                else if mir = "==" || mir = "!=" || mir = "<" || mir = "<="
                        || mir = ">" || mir = ">="
                then
                  let cmp =
                    if both_str then Printf.sprintf "string.Compare(Vs(%s), Vs(%s))" a b
                    else if is_float then Printf.sprintf "Vf(%s)" a
                    else Printf.sprintf "Vi(%s)" a
                  in
                  let cmp2 =
                    if both_str then ""
                    else if is_float then Printf.sprintf "Vf(%s)" b
                    else Printf.sprintf "Vi(%s)" b
                  in
                  if both_str then
                    Printf.sprintf "V.OfB(%s %s 0)" cmp (c_binop mir)
                  else
                    Printf.sprintf "V.OfB(%s %s %s)" cmp (c_binop mir) cmp2
                else if is_float then
                  Printf.sprintf "V.OfF(Vf(%s) %s Vf(%s))" a (c_binop mir) b
                else
                  Printf.sprintf "V.OfI(Vi(%s) %s Vi(%s))" a (c_binop mir) b
              in
              line (Printf.sprintf "%s = %s;" dst expr)
          | "x.core", "neg" ->
              if cs_is_float_ty (match operand_tys with [] -> "" | t :: _ -> t)
              then
                line (Printf.sprintf "%s = V.OfF(-Vf(%s));" dst (op1 operands))
              else
                line (Printf.sprintf "%s = V.OfI(-Vi(%s));" dst (op1 operands))
          | "x.core", "not" ->
              line (Printf.sprintf "%s = V.OfB(!Vb(%s));" dst (op1 operands))
          | "x.core", "bitnot" ->
              line (Printf.sprintf "%s = V.OfI(~Vi(%s));" dst (op1 operands))
          | "x.core", "len" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              if base_ty = "string" then
                line
                  (Printf.sprintf "%s = V.OfI((long) Vs(%s).Length);" dst
                     (op1 operands))
              else
                line
                  (Printf.sprintf "%s = V.OfI((long) %s.L.Count);" dst
                     (op1 operands))
          | "x.core", "list_push" ->
              let base_ty = match operand_tys with [] -> "" | t :: _ -> t in
              line
                (Printf.sprintf "%s.L.Add(%s);" (op1 operands)
                   (emit_conv (c_ty_of_list_elem base_ty) (op2 operands)));
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", "list_set" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              line
                (Printf.sprintf
                   "if (Vi(%s) >= 0 && Vi(%s) < %s.L.Count) %s.L[(int) Vi(%s)] = %s;"
                   (op2 operands) (op2 operands) (op1 operands) (op1 operands)
                   (op2 operands)
                   (emit_conv (c_ty_of_list_elem base_ty) (op3 operands)));
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", "index" ->
              let base_ty =
                match attr op "base_ty" with
                | Some t -> t
                | None -> (match operand_tys with [] -> "" | t :: _ -> t)
              in
              if base_ty = "string" then
                line
                  (Printf.sprintf "%s = V.OfI(ChrAt(Vs(%s), Vi(%s)));" dst
                     (op1 operands) (op2 operands))
              else if String.starts_with ~prefix:"(" base_ty then begin
                let idx =
                  match op.op_operands with
                  | _ :: i :: _ ->
                      (match Hashtbl.find_opt const_vals i with
                       | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                       | None -> 0)
                  | _ -> 0
                in
                line
                  (Printf.sprintf "%s = %s;" dst
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf "%s.Slots[%d]" (op1 operands) idx)))
              end else
                line
                  (Printf.sprintf
                     "%s = %s;" dst
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf
                           "(Vi(%s) >= 0 && Vi(%s) < %s.L.Count ? %s.L[(int) Vi(%s)] : V.OfI(0))"
                           (op2 operands) (op2 operands) (op1 operands)
                           (op1 operands) (op2 operands))))
          | "x.core", "ctor_tag" ->
              line (Printf.sprintf "%s = V.OfI(%s.Tag);" dst (op1 operands))
          | "x.core", ("ctor_arg" | "field") ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              line
                (Printf.sprintf "%s = %s;" dst
                   (emit_conv (ty_of_vid dst_vid)
                      (Printf.sprintf "%s.Slots[%d]" (op1 operands) idx)))
          | "x.core", "field_set" ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              let value_ty =
                match attr op "value_ty" with Some t -> t | None -> "integer"
              in
              line
                (Printf.sprintf "%s.Slots[%d] = %s;" (op1 operands) idx
                   (emit_conv value_ty (op2 operands)));
              line (Printf.sprintf "%s = %s;" dst (op1 operands))
          | "x.core", "cast" ->
              let target_ty = ty_of_vid dst_vid in
              let from_ty =
                match attr op "from_ty" with Some t -> t | None -> ""
              in
              let arg = op1 operands in
              let expr =
                if target_ty = "string" then
                  Printf.sprintf "V.OfS(%s)" (as_string_cs from_ty arg)
                else if cs_is_float_ty target_ty then
                  if from_ty = "string" then
                    Printf.sprintf "V.OfF(ParseF(Vs(%s)))" arg
                  else Printf.sprintf "V.OfF(Vf(%s))" arg
                else if cs_is_int_ty target_ty then
                  if from_ty = "string" then
                    Printf.sprintf "V.OfI(ParseI(Vs(%s)))" arg
                  else Printf.sprintf "V.OfI(Vi(%s))" arg
                else arg
              in
              line (Printf.sprintf "%s = %s;" dst expr)
          | "x.core", "call" ->
              let callee =
                match callee_name globals op with
                | Some n -> strip_fn_prefix n
                | None -> "<unknown>"
              in
              let args = match operands with _ :: rest -> rest | [] -> [] in
              let arg_tys =
                match operand_tys with _ :: rest -> rest | [] -> []
              in
              if String.starts_with ~prefix:"effect:" callee then
                fail ("csharp backend: effect call not supported: " ^ callee)
              else if callee = "sqrt" then
                line
                  (Printf.sprintf "%s = V.OfF(Math.Sqrt(Vf(%s)));" dst (op1 args))
              else if callee = "floor" then
                line
                  (Printf.sprintf "%s = V.OfF(Math.Floor(Vf(%s)));" dst (op1 args))
              else if callee = "fabs" then
                line
                  (Printf.sprintf "%s = V.OfF(Math.Abs(Vf(%s)));" dst (op1 args))
              else if callee = "println" || callee = "print" then begin
                let at = match arg_tys with [] -> "" | t :: _ -> t in
                let expr =
                  match at with
                  | "string" -> Printf.sprintf "Vs(%s)" (op1 args)
                  | "character" ->
                      Printf.sprintf "FromCode(Vi(%s))" (op1 args)
                  | t when cs_is_float_ty t ->
                      Printf.sprintf "Fmtf(Vf(%s))" (op1 args)
                  | _ -> Printf.sprintf "%s.Disp()" (op1 args)
                in
                let suffix = if callee = "println" then "\\n" else "" in
                line (Printf.sprintf "PrintX(%s + \"%s\");" expr suffix);
                line (Printf.sprintf "%s = V.OfI(0);" dst)
              end else if callee = "read_line" then
                line (Printf.sprintf "%s = V.OfS(ReadLineX());" dst)
              else
                line
                  (Printf.sprintf "%s = %s(%s);" dst (cs_name callee)
                     (String.concat ", " args))
          | "x.rc", "alloc" ->
              let kind =
                match attr op "alloc_kind" with
                | Some k -> k
                | None -> op.op_name
              in
              (match kind with
               | "aggregate_list" ->
                   let elem_ty =
                     let t = ty_of_vid (match op.op_results with [] -> 0 | v :: _ -> v) in
                     c_ty_of_list_elem t
                   in
                   begin
                     line (Printf.sprintf "%s = V.OfL(new List<V>());" dst);
                     List.iter
                       (fun operand ->
                         line
                           (Printf.sprintf "%s.L.Add(%s);" dst
                              (emit_conv elem_ty operand)))
                       operands
                   end
               | "ctor" | "aggregate_record" ->
                   let tag =
                     match attr op "tag_id" with Some t -> t | None -> "0"
                   in
                   let arg_tys =
                     match attr op (if kind = "ctor" then "arg_tys" else "field_tys") with
                     | Some s -> String.split_on_char ';' s
                     | None -> []
                   in
                   let indices =
                     if kind = "ctor" then List.init (List.length operands) (fun i -> i)
                     else
                       (match attr op "field_indices" with
                        | Some s ->
                            List.filter_map int_of_string_opt
                              (String.split_on_char ',' s)
                        | None -> List.init (List.length operands) (fun i -> i))
                   in
                   let nslots =
                     List.fold_left max 0 (List.map succ indices)
                   in
                   begin
                     line
                       (Printf.sprintf "%s = V.OfT(%sL, new V[%d]);" dst tag
                          nslots);
                     List.iteri
                       (fun i _ ->
                         line (Printf.sprintf "%s.Slots[%d] = V.OfI(0);" dst i))
                       (List.init nslots (fun _ -> ()));
                     List.iteri
                       (fun i operand ->
                         let slot = try List.nth indices i with _ -> i in
                         let vty = try List.nth arg_tys i with _ -> "integer" in
                         line
                           (Printf.sprintf "%s.Slots[%d] = %s;" dst slot
                              (emit_conv vty operand)))
                       operands
                   end
               | other ->
                   fail ("csharp backend: unsupported alloc kind " ^ other))
          | "x.rc", ("retain" | "release" | "reuse") -> ()
          | "x.core", "goto" -> (
              match attr op "target" with
              | Some ts -> (
                  match int_of_string_opt ts with
                  | Some ti -> emit_phi_assigns ti op.op_operands ind
                  | None -> fail "csharp backend: bad goto target")
              | None -> fail "csharp backend: goto without target")
          | "x.core", "branch" ->
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let rest =
                match op.op_operands with [] -> [] | _ :: r -> r
              in
              let rec take n = function
                | [] -> []
                | _ :: xs when n = 0 -> []
                | x :: xs -> x :: take (n - 1) xs
              in
              let rec drop n xs =
                if n <= 0 then xs
                else match xs with [] -> [] | _ :: rest -> drop (n - 1) rest
              in
              let then_args = take tac rest in
              let else_args = drop tac rest in
              (match (attr op "then", attr op "else") with
               | Some tt, Some et -> (
                   match (int_of_string_opt tt, int_of_string_opt et) with
                   | Some ti, Some ei ->
                       line (Printf.sprintf "if (Vb(%s)) {" (op1 operands));
                       emit_phi_assigns ti then_args (ind ^ "    ");
                       line "} else {";
                       emit_phi_assigns ei else_args (ind ^ "    ");
                       line "}"
                   | _ -> fail "csharp backend: bad branch target")
               | _ -> fail "csharp backend: branch without targets")
          | "x.core", "return" ->
              Hashtbl.replace block_ends_return bi ();
              (match operands with
               | [] -> line "return V.OfI(0);"
               | x :: _ -> line (Printf.sprintf "return %s;" x))
          | "x.core", "unreachable" ->
              Hashtbl.replace block_ends_return bi ();
              line "throw new Exception(\"unreachable\");"
          | "x.core", "func" -> ()
          | dialect, opname ->
              fail
                (Printf.sprintf
                   "csharp backend: unsupported op %s.%s in %s (bb%d op %d)"
                   dialect opname name bi oi)
          end)
        blk.blk_ops;
      if Hashtbl.mem block_ends_return bi then
        Buffer.add_string buf "                }\n"
      else
        Buffer.add_string buf "                    break;\n                }\n")
    blocks;
  Buffer.add_string buf
    "                default: throw new Exception(\"bad pc\");\n            }\n        }\n    }\n\n";
  match !err with Some e -> Error e | None -> Ok (Buffer.contents buf)

let emit_cs (m : module_) : (string, backend_error) result =
  let globals = global_names m in
  let rec go acc = function
    | [] ->
        let has_main =
          List.exists (fun f -> func_name f = "main") (func_ops m)
        in
        Ok
          (cs_runtime_preamble ^ String.concat "" (List.rev acc)
           ^ (if has_main then
                "    static void Main(string[] args) {\n        x_main();\n    }\n}\n"
              else "}\n"))
    | f :: rest -> (
        match emit_cs_func globals f with
        | Error e -> Error e
        | Ok s -> go (s :: acc) rest)
  in
  go [] (func_ops m)

(** {1 Swift backend: top-level functions, pc-dispatch loop over a
    class-boxed V with reference list/term storage} *)

let sw_escape (s : string) : string =
  let b = Buffer.create (String.length s + 8) in
  Buffer.add_char b '"';
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c when Char.code c < 32 ->
          Buffer.add_string b (Printf.sprintf "\\u{%x}" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b

let sw_is_keyword (s : string) : bool =
  List.mem s
    [ "associatedtype"; "class"; "deinit"; "enum"; "extension"; "fileprivate";
      "func"; "import"; "init"; "inout"; "internal"; "let"; "open";
      "operator"; "private"; "protocol"; "public"; "rethrows"; "static";
      "struct"; "subscript"; "typealias"; "var"; "break"; "case";
      "continue"; "default"; "defer"; "do"; "else"; "fallthrough"; "for";
      "guard"; "if"; "in"; "repeat"; "return"; "throw"; "switch";
      "where"; "while"; "as"; "Any"; "catch"; "false"; "is"; "nil";
      "super"; "self"; "Self"; "true"; "try"; "throws"; "import";
      "Type"; "Protocol"; "postfix"; "prefix"; "infix"; "left";
      "right"; "none"; "precedence"; "associativity" ]

let sw_name (n : string) : string =
  let valid =
    n <> ""
    && String.for_all
         (fun c ->
           (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
           || (c >= '0' && c <= '9') || c = '_')
         n
    && not (n.[0] >= '0' && n.[0] <= '9')
  in
  if n = "main" then "x_main"
  else if valid && not (sw_is_keyword n) then n
  else "x_" ^ n

let sw_is_float_ty (t : string) : bool = String.starts_with ~prefix:"float" t

let sw_is_int_ty (t : string) : bool =
  List.mem t [ "integer"; "boolean"; "character"; "unit"; "dynamic" ]
  || String.starts_with ~prefix:"'" t

let sw_default (ty : string) : string =
  if sw_is_float_ty ty then "V.ofF(0.0)"
  else if ty = "string" then "V.ofS(\"\")"
  else if ty = "boolean" then "V.ofB(false)"
  else if String.starts_with ~prefix:"list<" ty then "V.ofL(VList())"
  else "V.ofI(0)"

let sw_runtime_preamble =
  "// generated by x-codegen (Swift backend) from XIR.\n\
   import Foundation\n\n\
   final class VList {\n    var items: [V] = []\n}\n\
   final class VTerm {\n    var tag: Int64 = 0\n    var slots: [V] = []\n}\n\
   final class V {\n\
   \    enum Kind { case i, f, s, b, l, t }\n\
   \    let kind: Kind\n\
   \    var i: Int64 = 0\n    var f: Double = 0.0\n    var s: String = \"\"\n\
   \    var b: Bool = false\n    var l: VList? = nil\n    var t: VTerm? = nil\n\
   \    init(kind: Kind) { self.kind = kind }\n\
   \    static func ofI(_ v: Int64) -> V { let r = V(kind: .i); r.i = v; return r }\n\
   \    static func ofF(_ v: Double) -> V { let r = V(kind: .f); r.f = v; return r }\n\
   \    static func ofS(_ v: String) -> V { let r = V(kind: .s); r.s = v; return r }\n\
   \    static func ofB(_ v: Bool) -> V { let r = V(kind: .b); r.b = v; return r }\n\
   \    static func ofL(_ v: VList) -> V { let r = V(kind: .l); r.l = v; return r }\n\
   \    static func ofT(_ tag: Int64, _ slots: [V]) -> V { let r = V(kind: .t); r.t = VTerm(); r.t!.tag = tag; r.t!.slots = slots; return r }\n\
   \    func disp() -> String {\n\
   \        switch kind {\n\
   \        case .i: return String(i)\n\
   \        case .f: return fmtf(f)\n\
   \        case .s: return s\n\
   \        case .b: return b ? \"true\" : \"false\"\n\
   \        default: return \"0\"\n        }\n    }\n}\n\n\
   func fmtf(_ f: Double) -> String {\n\
   \    var s = String(f)\n\
   \    if s.hasSuffix(\".0\") { s = String(s.dropLast(2)) }\n\
   \    return s\n}\n\n\
   func vi(_ v: V) -> Int64 {\n\
   \    switch v.kind {\n\
   \    case .i: return v.i\n\
   \    case .b: return v.b ? 1 : 0\n\
   \    case .f: return Int64(v.f)\n\
   \    default: return 0\n    }\n}\n\n\
   func vf(_ v: V) -> Double {\n\
   \    switch v.kind {\n\
   \    case .f: return v.f\n\
   \    case .i: return Double(v.i)\n\
   \    case .b: return v.b ? 1.0 : 0.0\n\
   \    default: return 0.0\n    }\n}\n\n\
   func vb(_ v: V) -> Bool {\n\
   \    switch v.kind {\n\
   \    case .b: return v.b\n\
   \    case .i: return v.i != 0\n\
   \    case .f: return v.f != 0.0\n\
   \    default: return false\n    }\n}\n\n\
   func vs(_ v: V) -> String {\n\
   \    if v.kind == .s { return v.s }\n\
   \    return v.disp()\n}\n\n\
   func chrAt(_ s: String, _ i: Int64) -> Int64 {\n\
   \    if i < 0 || i >= Int64(s.utf8.count) { return 0 }\n\
   \    let idx = s.utf8.index(s.utf8.startIndex, offsetBy: Int(i))\n\
   \    return Int64(s.utf8[idx])\n}\n\n\
   func fromCode(_ c: Int64) -> String {\n\
   \    if c < 0 || c > 0x10FFFF { return \"?\" }\n\
   \    if let sc = UnicodeScalar(UInt32(c)) { return String(sc) }\n\
   \    return \"?\"\n}\n\n\
   func parseI(_ s: String) -> Int64 {\n\
   \    let a = Array(s.unicodeScalars)\n\
   \    var p = 0\n\
   \    while p < a.count && (a[p].value == 32 || a[p].value == 9) { p += 1 }\n\
   \    var neg = false\n\
   \    if p < a.count && (a[p].value == 45 || a[p].value == 43) { neg = a[p].value == 45; p += 1 }\n\
   \    var v: Int64 = 0\n\
   \    while p < a.count && a[p].value >= 48 && a[p].value <= 57 {\n\
   \        v = v * 10 + Int64(a[p].value - 48)\n\
   \        p += 1\n    }\n\
   \    return neg ? -v : v\n}\n\n\
   func parseF(_ s: String) -> Double {\n\
   \    let t = s.trimmingCharacters(in: .whitespaces)\n\
   \    return Double(t) ?? 0.0\n}\n\n\
   var _stdinLines: [String]? = nil\n\
   var _stdinPos = 0\n\
   func readLineX() -> String {\n\
   \    if _stdinLines == nil {\n\
   \        let data = FileHandle.standardInput.readDataToEndOfFile()\n\
   \        let text = String(data: data, encoding: .utf8) ?? \"\"\n\
   \        _stdinLines = text.components(separatedBy: \"\\n\")\n    }\n\
   \    if _stdinPos >= _stdinLines!.count { return \"\" }\n\
   \    let r = _stdinLines![_stdinPos]\n\
   \    _stdinPos += 1\n\
   \    return r\n}\n\n\
   func printX(_ s: String) {\n\
   \    print(s, terminator: \"\")\n\
   \    fflush(stdout)\n}\n\n"

let emit_sw_func (globals : (int, string) Hashtbl.t) (fop : operation) :
    (string, backend_error) result =
  let name = func_name fop in
  let params = func_params fop in
  let blocks = func_region fop in
  let ty_map : (int, string) Hashtbl.t = Hashtbl.create 63 in
  List.iter
    (fun (k, v) ->
      if String.starts_with ~prefix:"local_ty_" k then
        match int_of_string_opt
                (String.sub k 9 (String.length k - 9)) with
        | Some id -> Hashtbl.replace ty_map id v
        | None -> ())
    fop.op_attrs;
  let const_vals : (int, string) Hashtbl.t = Hashtbl.create 31 in
  List.iter
    (fun blk ->
      List.iter
        (fun op ->
          (match (attr op "ty", op.op_results) with
           | Some t, id :: _ ->
               if not (Hashtbl.mem ty_map id) then
                 Hashtbl.replace ty_map id t
           | _ -> ());
          if op.op_name = "const" then
            match (attr op "value", op.op_results) with
            | Some v, id :: _ -> Hashtbl.replace const_vals id v
            | _ -> ())
        blk.blk_ops)
    blocks;
  let ty_of_vid (v : int) : string =
    match Hashtbl.find_opt ty_map v with Some t -> t | None -> "integer"
  in
  let buf = Buffer.create 4096 in
  let err = ref None in
  let fail msg = if !err = None then err := Some msg in
  let emit_conv (t : string) (e : string) : string =
    if sw_is_float_ty t then Printf.sprintf "V.ofF(vf(%s))" e
    else if sw_is_int_ty t then Printf.sprintf "V.ofI(vi(%s))" e
    else e
  in
  let as_string_sw (t : string) (e : string) : string =
    if t = "string" then Printf.sprintf "vs(%s)" e
    else if sw_is_float_ty t then Printf.sprintf "fmtf(vf(%s))" e
    else if t = "character" then Printf.sprintf "fromCode(vi(%s))" e
    else Printf.sprintf "%s.disp()" e
  in
  let values : (int, unit) Hashtbl.t = Hashtbl.create 31 in
  List.iter (fun v -> Hashtbl.replace values v ()) params;
  List.iter
    (fun blk ->
      List.iter (fun v -> Hashtbl.replace values v ()) blk.blk_args;
      List.iter
        (fun op -> List.iter (fun v -> Hashtbl.replace values v ()) op.op_results)
        blk.blk_ops)
    blocks;
  let param_set : (int, unit) Hashtbl.t = Hashtbl.create 7 in
  List.iter (fun v -> Hashtbl.replace param_set v ()) params;
  Buffer.add_string buf
    (Printf.sprintf "func %s(%s) -> V {\n" (sw_name name)
       (String.concat ", "
          (List.map (fun v -> Printf.sprintf "_ %s: V" (vid v)) params)));
  (* Swift parameters are immutable: shadow each param into a var *)
  List.iter
    (fun v ->
      Buffer.add_string buf
        (Printf.sprintf "    var %s: V = %s\n" (vid v) (vid v)))
    params;
  Hashtbl.fold (fun k _ acc -> k :: acc) values []
  |> List.sort compare
  |> List.iter (fun v ->
         if not (Hashtbl.mem param_set v) then
           Buffer.add_string buf
             (Printf.sprintf "    var %s: V = %s\n" (vid v)
                (sw_default (ty_of_vid v))));
  Buffer.add_string buf "    var pc: Int = 0\n    while true {\n        switch pc {\n";
  List.iteri
    (fun bi blk ->
      Buffer.add_string buf (Printf.sprintf "        case %d:\n" bi);
      let ind = "            " in
      let emit_phi_assigns (target : int) (args : int list) (pfx : string) : unit =
        let tb = List.nth blocks target in
        begin
          List.iteri
            (fun i src ->
              Buffer.add_string buf
                (Printf.sprintf "%slet _t%d = %s\n" pfx i (vid src)))
            args;
          List.iteri
            (fun i _ ->
              let argvid = List.nth tb.blk_args i in
              Buffer.add_string buf
                (Printf.sprintf "%s%s = _t%d\n" pfx (vid argvid) i))
            (List.mapi (fun i _ -> i) args);
          Buffer.add_string buf (Printf.sprintf "%spc = %d\n" pfx target)
        end
      in
      List.iteri
        (fun oi op ->
          if !err = None then begin
          let dst =
            match first_result op with Some v -> vid v | None -> "v0"
          in
          let dst_vid =
            match first_result op with Some v -> v | None -> 0
          in
          let operands = List.map vid op.op_operands in
          let operand_tys = List.map ty_of_vid op.op_operands in
          let op1 = function [] -> "V.ofI(0)" | x :: _ -> x in
          let op2 = function [] -> "V.ofI(0)" | _ :: x :: _ -> x | _ -> "V.ofI(0)" in
          let op3 = function [] -> "V.ofI(0)" | _ :: _ :: x :: _ -> x | _ -> "V.ofI(0)" in
          let line s = Buffer.add_string buf (ind ^ s ^ "\n") in
          match (op.op_dialect, op.op_name) with
          | "x.core", "const" ->
              let ty = match attr op "ty" with Some t -> t | None -> "integer" in
              let value = match attr op "value" with Some v -> v | None -> "0" in
              let lit =
                match ty with
                | "string" -> Printf.sprintf "V.ofS(%s)" (sw_escape value)
                | "boolean" ->
                    Printf.sprintf "V.ofB(%s)" (if value = "true" then "true" else "false")
                | "unit" -> "V.ofI(0)"
                | "float" ->
                    Printf.sprintf "V.ofF(%s)"
                      (let fl =
                         if String.length value > 0
                            && value.[String.length value - 1] = '.'
                         then String.sub value 0 (String.length value - 1) ^ ".0"
                         else if
                           String.contains value '.' || String.contains value 'e'
                           || String.contains value 'E'
                         then value
                         else value ^ ".0"
                       in
                       fl)
                | "character" -> (
                    match int_of_string_opt value with
                    | Some n -> Printf.sprintf "V.ofI(%d)" n
                    | None ->
                        Printf.sprintf "V.ofI(%d)"
                          (if value = "" then 0 else Char.code value.[0]))
                | _ -> Printf.sprintf "V.ofI(%s)" value
              in
              line (Printf.sprintf "%s = %s" dst lit)
          | "x.core", "global" ->
              line (Printf.sprintf "%s = %s" dst (sw_default (ty_of_vid dst_vid)))
          | "x.core", "copy" | "x.core", "await" ->
              line (Printf.sprintf "%s = %s" dst (op1 operands))
          | "x.core", _
            when List.mem op.op_name
                   [ "add"; "sub"; "mul"; "div"; "rem"; "eq"; "ne"; "lt";
                     "le"; "gt"; "ge"; "and"; "or"; "concat" ] ->
              let mir = mir_op_of op op.op_name in
              let ta = match operand_tys with [] -> "" | t :: _ -> t in
              let tb = match operand_tys with _ :: t :: _ -> t | _ -> "" in
              let a = op1 operands and b = op2 operands in
              let is_float = sw_is_float_ty ta || sw_is_float_ty tb in
              let both_str = ta = "string" && tb = "string" in
              let expr =
                if (mir = "+" || mir = "++") && (ta = "string" || tb = "string")
                then
                  Printf.sprintf "V.ofS(%s + %s)"
                    (as_string_sw ta a) (as_string_sw tb b)
                else if mir = "&&" then
                  Printf.sprintf "V.ofB(vb(%s) && vb(%s))" a b
                else if mir = "||" then
                  Printf.sprintf "V.ofB(vb(%s) || vb(%s))" a b
                else if mir = "==" || mir = "!=" || mir = "<" || mir = "<="
                        || mir = ">" || mir = ">="
                then
                  let cmp =
                    if both_str then Printf.sprintf "vs(%s)" a
                    else if is_float then Printf.sprintf "vf(%s)" a
                    else Printf.sprintf "vi(%s)" a
                  in
                  let cmp2 =
                    if both_str then ""
                    else if is_float then Printf.sprintf "vf(%s)" b
                    else Printf.sprintf "vi(%s)" b
                  in
                  if both_str then
                    Printf.sprintf "V.ofB(%s %s %s)" cmp (c_binop mir)
                      (Printf.sprintf "vs(%s)" b)
                  else
                    Printf.sprintf "V.ofB(%s %s %s)" cmp (c_binop mir) cmp2
                else if is_float then
                  Printf.sprintf "V.ofF(vf(%s) %s vf(%s))" a (c_binop mir) b
                else
                  Printf.sprintf "V.ofI(vi(%s) %s vi(%s))" a (c_binop mir) b
              in
              line (Printf.sprintf "%s = %s" dst expr)
          | "x.core", "neg" ->
              if sw_is_float_ty (match operand_tys with [] -> "" | t :: _ -> t)
              then
                line (Printf.sprintf "%s = V.ofF(-vf(%s))" dst (op1 operands))
              else
                line (Printf.sprintf "%s = V.ofI(-vi(%s))" dst (op1 operands))
          | "x.core", "not" ->
              line (Printf.sprintf "%s = V.ofB(!vb(%s))" dst (op1 operands))
          | "x.core", "bitnot" ->
              line (Printf.sprintf "%s = V.ofI(~vi(%s))" dst (op1 operands))
          | "x.core", "len" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              if base_ty = "string" then
                line
                  (Printf.sprintf "%s = V.ofI(Int64(vs(%s).utf8.count))" dst
                     (op1 operands))
              else
                line
                  (Printf.sprintf "%s = V.ofI(Int64(%s.l!.items.count))" dst
                     (op1 operands))
          | "x.core", "list_push" ->
              let base_ty = match operand_tys with [] -> "" | t :: _ -> t in
              line
                (Printf.sprintf "%s.l!.items.append(%s)" (op1 operands)
                   (emit_conv (c_ty_of_list_elem base_ty) (op2 operands)));
              line (Printf.sprintf "%s = %s" dst (op1 operands))
          | "x.core", "list_set" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              line
                (Printf.sprintf
                   "if vi(%s) >= 0 && vi(%s) < Int64(%s.l!.items.count) { %s.l!.items[Int(vi(%s))] = %s }"
                   (op2 operands) (op2 operands) (op1 operands) (op1 operands)
                   (op2 operands)
                   (emit_conv (c_ty_of_list_elem base_ty) (op3 operands)));
              line (Printf.sprintf "%s = %s" dst (op1 operands))
          | "x.core", "index" ->
              let base_ty =
                match attr op "base_ty" with
                | Some t -> t
                | None -> (match operand_tys with [] -> "" | t :: _ -> t)
              in
              if base_ty = "string" then
                line
                  (Printf.sprintf "%s = V.ofI(chrAt(vs(%s), vi(%s)))" dst
                     (op1 operands) (op2 operands))
              else if String.starts_with ~prefix:"(" base_ty then begin
                let idx =
                  match op.op_operands with
                  | _ :: i :: _ ->
                      (match Hashtbl.find_opt const_vals i with
                       | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                       | None -> 0)
                  | _ -> 0
                in
                line
                  (Printf.sprintf "%s = %s" dst
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf "%s.t!.slots[%d]" (op1 operands) idx)))
              end else
                line
                  (Printf.sprintf
                     "%s = %s" dst
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf
                           "(vi(%s) >= 0 && vi(%s) < Int64(%s.l!.items.count) ? %s.l!.items[Int(vi(%s))] : V.ofI(0))"
                           (op2 operands) (op2 operands) (op1 operands)
                           (op1 operands) (op2 operands))))
          | "x.core", "ctor_tag" ->
              line (Printf.sprintf "%s = V.ofI(%s.t!.tag)" dst (op1 operands))
          | "x.core", ("ctor_arg" | "field") ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              line
                (Printf.sprintf "%s = %s" dst
                   (emit_conv (ty_of_vid dst_vid)
                      (Printf.sprintf "%s.t!.slots[%d]" (op1 operands) idx)))
          | "x.core", "field_set" ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              let value_ty =
                match attr op "value_ty" with Some t -> t | None -> "integer"
              in
              line
                (Printf.sprintf "%s.t!.slots[%d] = %s" (op1 operands) idx
                   (emit_conv value_ty (op2 operands)));
              line (Printf.sprintf "%s = %s" dst (op1 operands))
          | "x.core", "cast" ->
              let target_ty = ty_of_vid dst_vid in
              let from_ty =
                match attr op "from_ty" with Some t -> t | None -> ""
              in
              let arg = op1 operands in
              let expr =
                if target_ty = "string" then
                  Printf.sprintf "V.ofS(%s)" (as_string_sw from_ty arg)
                else if sw_is_float_ty target_ty then
                  if from_ty = "string" then
                    Printf.sprintf "V.ofF(parseF(vs(%s)))" arg
                  else Printf.sprintf "V.ofF(vf(%s))" arg
                else if sw_is_int_ty target_ty then
                  if from_ty = "string" then
                    Printf.sprintf "V.ofI(parseI(vs(%s)))" arg
                  else Printf.sprintf "V.ofI(vi(%s))" arg
                else arg
              in
              line (Printf.sprintf "%s = %s" dst expr)
          | "x.core", "call" ->
              let callee =
                match callee_name globals op with
                | Some n -> strip_fn_prefix n
                | None -> "<unknown>"
              in
              let args = match operands with _ :: rest -> rest | [] -> [] in
              let arg_tys =
                match operand_tys with _ :: rest -> rest | [] -> []
              in
              if String.starts_with ~prefix:"effect:" callee then
                fail ("swift backend: effect call not supported: " ^ callee)
              else if callee = "sqrt" then
                line (Printf.sprintf "%s = V.ofF(sqrt(vf(%s)))" dst (op1 args))
              else if callee = "floor" then
                line (Printf.sprintf "%s = V.ofF(floor(vf(%s)))" dst (op1 args))
              else if callee = "fabs" then
                line (Printf.sprintf "%s = V.ofF(abs(vf(%s)))" dst (op1 args))
              else if callee = "println" || callee = "print" then begin
                let at = match arg_tys with [] -> "" | t :: _ -> t in
                let expr =
                  match at with
                  | "string" -> Printf.sprintf "vs(%s)" (op1 args)
                  | "character" ->
                      Printf.sprintf "fromCode(vi(%s))" (op1 args)
                  | t when sw_is_float_ty t ->
                      Printf.sprintf "fmtf(vf(%s))" (op1 args)
                  | _ -> Printf.sprintf "%s.disp()" (op1 args)
                in
                let suffix = if callee = "println" then "\\n" else "" in
                line (Printf.sprintf "printX(%s + \"%s\")" expr suffix);
                line (Printf.sprintf "%s = V.ofI(0)" dst)
              end else if callee = "read_line" then
                line (Printf.sprintf "%s = V.ofS(readLineX())" dst)
              else
                line
                  (Printf.sprintf "%s = %s(%s)" dst (sw_name callee)
                     (String.concat ", " args))
          | "x.rc", "alloc" ->
              let kind =
                match attr op "alloc_kind" with
                | Some k -> k
                | None -> op.op_name
              in
              (match kind with
               | "aggregate_list" ->
                   let elem_ty =
                     let t = ty_of_vid (match op.op_results with [] -> 0 | v :: _ -> v) in
                     c_ty_of_list_elem t
                   in
                   begin
                     line (Printf.sprintf "%s = V.ofL(VList())" dst);
                     List.iter
                       (fun operand ->
                         line
                           (Printf.sprintf "%s.l!.items.append(%s)" dst
                              (emit_conv elem_ty operand)))
                       operands
                   end
               | "ctor" | "aggregate_record" ->
                   let tag =
                     match attr op "tag_id" with Some t -> t | None -> "0"
                   in
                   let arg_tys =
                     match attr op (if kind = "ctor" then "arg_tys" else "field_tys") with
                     | Some s -> String.split_on_char ';' s
                     | None -> []
                   in
                   let indices =
                     if kind = "ctor" then List.init (List.length operands) (fun i -> i)
                     else
                       (match attr op "field_indices" with
                        | Some s ->
                            List.filter_map int_of_string_opt
                              (String.split_on_char ',' s)
                        | None -> List.init (List.length operands) (fun i -> i))
                   in
                   let nslots =
                     List.fold_left max 0 (List.map succ indices)
                   in
                   begin
                     line
                       (Printf.sprintf "%s = V.ofT(%s, [%s])" dst tag
                          (String.concat ", "
                             (List.init nslots (fun _ -> "V.ofI(0)"))));
                     List.iteri
                       (fun i operand ->
                         let slot = try List.nth indices i with _ -> i in
                         let vty = try List.nth arg_tys i with _ -> "integer" in
                         line
                           (Printf.sprintf "%s.t!.slots[%d] = %s" dst slot
                              (emit_conv vty operand)))
                       operands
                   end
               | other ->
                   fail ("swift backend: unsupported alloc kind " ^ other))
          | "x.rc", ("retain" | "release" | "reuse") -> ()
          | "x.core", "goto" -> (
              match attr op "target" with
              | Some ts -> (
                  match int_of_string_opt ts with
                  | Some ti -> emit_phi_assigns ti op.op_operands ind
                  | None -> fail "swift backend: bad goto target")
              | None -> fail "swift backend: goto without target")
          | "x.core", "branch" ->
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let rest =
                match op.op_operands with [] -> [] | _ :: r -> r
              in
              let rec take n = function
                | [] -> []
                | _ :: xs when n = 0 -> []
                | x :: xs -> x :: take (n - 1) xs
              in
              let rec drop n xs =
                if n <= 0 then xs
                else match xs with [] -> [] | _ :: rest -> drop (n - 1) rest
              in
              let then_args = take tac rest in
              let else_args = drop tac rest in
              (match (attr op "then", attr op "else") with
               | Some tt, Some et -> (
                   match (int_of_string_opt tt, int_of_string_opt et) with
                   | Some ti, Some ei ->
                       line (Printf.sprintf "if vb(%s) {" (op1 operands));
                       emit_phi_assigns ti then_args (ind ^ "    ");
                       line "} else {";
                       emit_phi_assigns ei else_args (ind ^ "    ");
                       line "}"
                   | _ -> fail "swift backend: bad branch target")
               | _ -> fail "swift backend: branch without targets")
          | "x.core", "return" ->
              (match operands with
               | [] -> line "return V.ofI(0)"
               | x :: _ -> line (Printf.sprintf "return %s" x))
          | "x.core", "unreachable" -> line "fatalError(\"unreachable\")"
          | "x.core", "func" -> ()
          | dialect, opname ->
              fail
                (Printf.sprintf
                   "swift backend: unsupported op %s.%s in %s (bb%d op %d)"
                   dialect opname name bi oi)
          end)
        blk.blk_ops)
    blocks;
  Buffer.add_string buf "        default:\n            fatalError(\"bad pc\")\n        }\n    }\n}\n\n";
  match !err with Some e -> Error e | None -> Ok (Buffer.contents buf)

let emit_swift (m : module_) : (string, backend_error) result =
  let globals = global_names m in
  let rec go acc = function
    | [] ->
        let has_main =
          List.exists (fun f -> func_name f = "main") (func_ops m)
        in
        Ok
          (sw_runtime_preamble ^ String.concat "" (List.rev acc)
           ^ (if has_main then "_ = x_main()\n" else ""))
    | f :: rest -> (
        match emit_sw_func globals f with
        | Error e -> Error e
        | Ok s -> go (s :: acc) rest)
  in
  go [] (func_ops m)

(** {1 Erlang backend: Elixir-free core Erlang via erlc; each XIR
    function becomes an Erlang function over a {V, ...} state tuple,
    looped with a pc variable. Lists are Erlang lists wrapped in a
    ref store; terms are tuples. } *)

let erl_escape (s : string) : string =
  let b = Buffer.create (String.length s + 8) in
  Buffer.add_char b '"';
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c when Char.code c < 32 ->
          Buffer.add_string b (Printf.sprintf "\\x%02x" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.add_char b '"';
  Buffer.contents b

let erl_is_keyword (s : string) : bool =
  List.mem s
    [ "after"; "and"; "andalso"; "band"; "begin"; "bnot"; "bor"; "bsl";
      "bsr"; "bxor"; "case"; "catch"; "cond"; "div"; "end"; "fun"; "if";
      "let"; "not"; "of"; "or"; "orelse"; "query"; "receive"; "rem";
      "try"; "when"; "xor" ]

let erl_name (n : string) : string =
  (* Erlang atoms must start lowercase; lowercase the first letter and
     keep the rest, prefixing x_ when invalid/keyword/main *)
  let lower_first (s : string) : string =
    if s = "" then s
    else
      let c = s.[0] in
      let lc =
        if c >= 'A' && c <= 'Z' then Char.chr (Char.code c + 32) else c
      in
      String.make 1 lc
      ^ (if String.length s > 1 then String.sub s 1 (String.length s - 1) else "")
  in
  let cand = lower_first n in
  let valid =
    cand <> ""
    && cand.[0] >= 'a' && cand.[0] <= 'z'
    && String.for_all
         (fun c ->
           (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
           || (c >= '0' && c <= '9') || c = '_' || c = '@')
         cand
  in
  if cand = "main" then "x_main"
  else if valid && not (erl_is_keyword cand) then cand
  else "x_" ^ cand

let erl_is_float_ty (t : string) : bool = String.starts_with ~prefix:"float" t

let erl_is_int_ty (t : string) : bool =
  List.mem t [ "integer"; "boolean"; "character"; "unit"; "dynamic" ]
  || String.starts_with ~prefix:"'" t

let erl_runtime_preamble =
  "%% generated by x-codegen (Erlang backend) from XIR.\n\
   -module(xprog).\n-export([main_entry/0]).\n\n\
   fmtf(F) ->\n\
   \    S = io_lib:format(\"~p\", [F]),\n\
   \    S1 = case lists:suffix(\".0\", S) of\n\
   \        true -> lists:sublist(S, length(S) - 2);\n\
   \        false -> S\n    end,\n\
   \    string:trim(S1, trailing, \".\").\n\n\
   vi({i, X}) -> X;\n\
   vi({b, true}) -> 1;\n\
   vi({b, false}) -> 0;\n\
   vi({f, X}) -> trunc(X);\n\
   vi(_) -> 0.\n\n\
   vf({f, X}) -> X;\n\
   vf({i, X}) -> float(X);\n\
   vf({b, true}) -> 1.0;\n\
   vf({b, false}) -> 0.0;\n\
   vf(_) -> 0.0.\n\n\
   vb({b, X}) -> X;\n\
   vb({i, X}) -> X =/= 0;\n\
   vb({f, X}) -> X =/= 0.0;\n\
   vb(_) -> false.\n\n\
   vs({s, X}) -> X;\n\
   vs(V) -> disp(V).\n\n\
   disp({i, X}) -> integer_to_list(X);\n\
   disp({f, X}) -> fmtf(X);\n\
   disp({s, X}) -> X;\n\
   disp({b, true}) -> \"true\";\n\
   disp({b, false}) -> \"false\";\n\
   disp(_) -> \"0\".\n\n\
   chr_at(S, Idx) when Idx >= 0, Idx < length(S) -> lists:nth(Idx + 1, S);\n\
   chr_at(_, _) -> 0.\n\n\
   from_code(C) when C >= 0, C =< 16#10FFFF ->\n\
   \    case unicode:characters_to_binary([C]) of\n\
   \        B when is_binary(B) -> binary_to_list(B);\n\
   \        _ -> \"?\"\n    end;\n\
   from_code(_) -> \"?\".\n\n\
   parse_i(S) ->\n\
   \    T = string:trim(S, leading),\n\
   \    parse_i1(T).\n\
   parse_i1([$- | R]) -> -parse_digits(R);\n\
   parse_i1([$+ | R]) -> parse_digits(R);\n\
   parse_i1(S) -> parse_digits(S).\n\
   parse_digits(S) ->\n\
   \    D = lists:takewhile(fun(C) -> C >= $0 andalso C =< $9 end, S),\n\
   \    case D of\n\
   \        [] -> 0;\n\
   \        _ -> list_to_integer(D)\n    end.\n\n\
   parse_f(S) ->\n\
   \    T = string:trim(S),\n\
   \    case string:to_float(T) of\n\
   \        {F, _} -> F;\n\
   \        _ -> case string:to_integer(T) of\n\
   \            {I, _} -> float(I);\n\
   \            _ -> 0.0\n        end\n    end.\n\n\
   read_line_x() ->\n\
   \    Data = io:get_line([]),\n\
   \    case Data of\n\
   \        eof -> \"\";\n\
   \        {error, _} -> \"\";\n\
   \        Line ->\n\
   \            T = string:trim(Line, trailing, \"\\n\"),\n\
   \            T\n    end.\n\n\
   print_x(S) ->\n\
   \    io:format(\"~s\", [S]),\n\
   \    ok.\n\n\
   new_list() ->\n\
   \    Ref = make_ref(),\n\
   \    put(Ref, []),\n\
   \    {l, Ref}.\n\
   list_get({l, Ref}, Idx) ->\n\
   \    L = get(Ref),\n\
   \    case Idx >= 0 andalso Idx < length(L) of\n\
   \        true -> lists:nth(Idx + 1, L);\n\
   \        false -> {i, 0}\n    end.\n\
   list_push({l, Ref} = Lv, V) ->\n\
   \    L = get(Ref),\n\
   \    put(Ref, L ++ [V]),\n\
   \    Lv.\n\
   list_set({l, Ref} = Lv, Idx, V) ->\n\
   \    L = get(Ref),\n\
   \    case Idx >= 0 andalso Idx < length(L) of\n\
   \        true -> put(Ref, lists:sublist(L, Idx) ++ [V] ++ lists:nthtail(Idx + 1, L));\n\
   \        false -> ok\n    end,\n\
   \    Lv.\n\
   list_len({l, Ref}) -> length(get(Ref)).\n\
   term_get(T, Slot) ->\n\
   \    case Slot + 3 =< tuple_size(T) of\n\
   \        true -> element(Slot + 3, T);\n\
   \        false -> {i, 0}\n    end.\n\
   term_set(T, Slot, V) ->\n\
   \    case Slot + 3 =< tuple_size(T) of\n\
   \        true ->\n\
   \            L = lists:sublist(tuple_to_list(T), Slot + 2),\n\
   \            R = lists:nthtail(Slot + 3, tuple_to_list(T)),\n\
   \            list_to_tuple(L ++ [V] ++ R);\n\
   \        false -> T\n    end.\n\n"

let emit_erl_func (globals : (int, string) Hashtbl.t) (fop : operation) :
    (string, backend_error) result =
  let name = func_name fop in
  let params = func_params fop in
  let blocks = func_region fop in
  let ty_map : (int, string) Hashtbl.t = Hashtbl.create 63 in
  List.iter
    (fun (k, v) ->
      if String.starts_with ~prefix:"local_ty_" k then
        match int_of_string_opt
                (String.sub k 9 (String.length k - 9)) with
        | Some id -> Hashtbl.replace ty_map id v
        | None -> ())
    fop.op_attrs;
  let const_vals : (int, string) Hashtbl.t = Hashtbl.create 31 in
  List.iter
    (fun blk ->
      List.iter
        (fun op ->
          (match (attr op "ty", op.op_results) with
           | Some t, id :: _ ->
               if not (Hashtbl.mem ty_map id) then
                 Hashtbl.replace ty_map id t
           | _ -> ());
          if op.op_name = "const" then
            match (attr op "value", op.op_results) with
            | Some v, id :: _ -> Hashtbl.replace const_vals id v
            | _ -> ())
        blk.blk_ops)
    blocks;
  let ty_of_vid (v : int) : string =
    match Hashtbl.find_opt ty_map v with Some t -> t | None -> "integer"
  in
  let buf = Buffer.create 4096 in
  let err = ref None in
  let body_terminated = ref false in
  let fail msg = if !err = None then err := Some msg in
  let ev (v : int) : string = "V" ^ string_of_int v in
  let emit_conv (t : string) (e : string) : string =
    if erl_is_float_ty t then Printf.sprintf "{f, vf(%s)}" e
    else if erl_is_int_ty t then Printf.sprintf "{i, vi(%s)}" e
    else e
  in
  let as_string_erl (t : string) (e : string) : string =
    if t = "string" then Printf.sprintf "vs(%s)" e
    else if erl_is_float_ty t then Printf.sprintf "fmtf(vf(%s))" e
    else if t = "character" then Printf.sprintf "from_code(vi(%s))" e
    else Printf.sprintf "disp(%s)" e
  in
  let values : (int, unit) Hashtbl.t = Hashtbl.create 31 in
  List.iter (fun v -> Hashtbl.replace values v ()) params;
  List.iter
    (fun blk ->
      List.iter (fun v -> Hashtbl.replace values v ()) blk.blk_args;
      List.iter
        (fun op -> List.iter (fun v -> Hashtbl.replace values v ()) op.op_results)
        blk.blk_ops)
    blocks;
  let param_set : (int, unit) Hashtbl.t = Hashtbl.create 7 in
  List.iter (fun v -> Hashtbl.replace param_set v ()) params;
  let n_other =
    List.fold_left
      (fun acc v -> if Hashtbl.mem param_set v then acc else acc + 1) 0
      (Hashtbl.fold (fun k _ acc -> k :: acc) values [])
  in
  let _ = n_other in
  let all_values =
    Hashtbl.fold (fun k _ acc -> k :: acc) values [] |> List.sort compare
  in
  let slot_of (v : int) : int =
    let rec find i = function
      | [] -> 0
      | x :: _ when x = v -> i
      | _ :: xs -> find (i + 1) xs
    in
    find 0 all_values
  in
  let nvals = List.length all_values in
  Buffer.add_string buf
    (Printf.sprintf "%s(%s) ->\n" (erl_name name)
       (String.concat ", "
          (List.map (fun v -> ev v) params)));
  Buffer.add_string buf
    (Printf.sprintf "    St0 = {%s},\n"
       (String.concat ", "
          (List.init nvals (fun i ->
             let v = List.nth all_values i in
             if Hashtbl.mem param_set v then ev v else "{i, 0}"))));
  Buffer.add_string buf (Printf.sprintf "    loop_%s(St0, 0).\n" (erl_name name));
  (* per-block functions *)
  List.iteri
    (fun bi blk ->
      Buffer.add_string buf
        (Printf.sprintf "%s_bb%d(St) ->\n" (erl_name name) bi);
      let tuple_pat =
        String.concat ", " (List.map ev all_values)
      in
      (* Erlang variables are single-assignment within a clause: dest
         assignments whose dst is already bound (params/block args) must
         become matches only when the value is equal — instead we make
         every op result a fresh versioned variable R<vid>_<n> and keep
         a cur map vid -> current R-var for reads. Unpack binds In<vid>. *)
      let unpack_pat =
        String.concat ", "
          (List.map (fun v -> "In" ^ string_of_int v) all_values)
      in
      Buffer.add_string buf (Printf.sprintf "    {%s} = St,\n" unpack_pat);
      ignore tuple_pat;
      (* current SSA version names: vid -> Erlang var currently holding it.
         Incoming state values are read as In<vid>; fresh_var bumps to
         R<vid>_<n> on definition. The counter starts at 0 for the first
         definition in this block; reads before any definition use In. *)
      let cur : (int, string) Hashtbl.t = Hashtbl.create 63 in
      List.iter
        (fun v -> Hashtbl.replace cur v ("In" ^ string_of_int v))
        all_values;
      let read_var0 (v : int) : string =
        match Hashtbl.find_opt cur v with
        | Some s -> s
        | None -> "In" ^ string_of_int v
      in
      let vn : (int, int) Hashtbl.t = Hashtbl.create 63 in
      let fresh_var (v : int) : string =
        let n =
          match Hashtbl.find_opt vn v with
          | Some n -> n + 1
          | None -> 0
        in
        Hashtbl.replace vn v n;
        let nm = Printf.sprintf "R%d_%d" v n in
        Hashtbl.replace cur v nm;
        nm
      in
      (* is vid defined anywhere in this block (before this point)? *)
      let defined_here (v : int) : bool = Hashtbl.mem vn v in
      let read_var (v : int) : string = read_var0 v in
      let _ = defined_here in
      let emit_phi_assigns (target : int) (args : int list) (pfx : string) : unit =
        let tb = List.nth blocks target in
        begin
          (* DEBUGTRACE *) ignore pfx;
          List.iteri
            (fun i src ->
              Buffer.add_string buf
                (Printf.sprintf "    _t%d = %s,\n" i (read_var src)))
            args;
          (* rebuild state with updated slots *)
          let new_tuple =
            String.concat ", "
              (List.mapi
                 (fun i v ->
                   let rec lookup j args' =
                     match args' with
                     | [] -> None
                     | a :: _ when a = v -> Some j
                     | _ :: xs -> lookup (j + 1) xs
                   in
                   let tb_args = tb.blk_args in
                   (match lookup 0 tb_args with
                    | Some j -> Printf.sprintf "_t%d" j
                    | None -> read_var v))
                 all_values)
          in
          Buffer.add_string buf
            (Printf.sprintf "    St%d = {%s},\n" target new_tuple)
        end
      in
      List.iteri
        (fun oi op ->
          if !err = None then begin
          let has_result = first_result op <> None in
          let dst_vid =
            match first_result op with Some v -> v | None -> 0
          in
          (* read operands BEFORE bumping dst's version, so an op whose
             result id equals an operand id reads the old version *)
          let operands = List.map read_var op.op_operands in
          let operand_tys = List.map ty_of_vid op.op_operands in
          let dst = if has_result then fresh_var dst_vid else ev dst_vid in
          let op1 = function [] -> "{i, 0}" | x :: _ -> x in
          let op2 = function [] -> "{i, 0}" | _ :: x :: _ -> x | _ -> "{i, 0}" in
          let op3 = function [] -> "{i, 0}" | _ :: _ :: x :: _ -> x | _ -> "{i, 0}" in
          let line s = Buffer.add_string buf ("    " ^ s ^ "\n") in
          match (op.op_dialect, op.op_name) with
          | "x.core", "const" ->
              let ty = match attr op "ty" with Some t -> t | None -> "integer" in
              let value = match attr op "value" with Some v -> v | None -> "0" in
              let lit =
                match ty with
                | "string" -> Printf.sprintf "{s, %s}" (erl_escape value)
                | "boolean" ->
                    Printf.sprintf "{b, %s}" (if value = "true" then "true" else "false")
                | "unit" -> "{i, 0}"
                | "float" ->
                    Printf.sprintf "{f, %s}"
                      (let fl =
                         if String.length value > 0
                            && value.[String.length value - 1] = '.'
                         then String.sub value 0 (String.length value - 1) ^ ".0"
                         else if
                           String.contains value '.' || String.contains value 'e'
                           || String.contains value 'E'
                         then value
                         else value ^ ".0"
                       in
                       fl)
                | "character" -> (
                    match int_of_string_opt value with
                    | Some n -> Printf.sprintf "{i, %d}" n
                    | None ->
                        Printf.sprintf "{i, %d}"
                          (if value = "" then 0 else Char.code value.[0]))
                | _ -> Printf.sprintf "{i, %s}" value
              in
              line (Printf.sprintf "%s = %s," dst lit)
          | "x.core", "global" ->
              line (Printf.sprintf "%s = {i, 0}," dst)
          | "x.core", "copy" | "x.core", "await" ->
              line (Printf.sprintf "%s = %s," dst (op1 operands))
          | "x.core", _
            when List.mem op.op_name
                   [ "add"; "sub"; "mul"; "div"; "rem"; "eq"; "ne"; "lt";
                     "le"; "gt"; "ge"; "and"; "or"; "concat" ] ->
              let mir = mir_op_of op op.op_name in
              let ta = match operand_tys with [] -> "" | t :: _ -> t in
              let tb = match operand_tys with _ :: t :: _ -> t | _ -> "" in
              let a = op1 operands and b = op2 operands in
              let is_float = erl_is_float_ty ta || erl_is_float_ty tb in
              let both_str = ta = "string" && tb = "string" in
              let expr =
                if (mir = "+" || mir = "++") && (ta = "string" || tb = "string")
                then
                  Printf.sprintf "{s, %s ++ %s}"
                    (as_string_erl ta a) (as_string_erl tb b)
                else if mir = "&&" then
                  Printf.sprintf "{b, vb(%s) andalso vb(%s)}" a b
                else if mir = "||" then
                  Printf.sprintf "{b, vb(%s) orelse vb(%s)}" a b
                else if mir = "==" || mir = "!=" || mir = "<" || mir = "<="
                        || mir = ">" || mir = ">="
                then
                  let cmpop =
                    match mir with
                    | "==" -> "=:="
                    | "!=" -> "=/="
                    | ">=" -> ">="
                    | "<=" -> "=<"
                    | other -> other
                  in
                  if both_str then
                    Printf.sprintf "{b, vs(%s) %s vs(%s)}" a cmpop b
                  else if is_float then
                    Printf.sprintf "{b, vf(%s) %s vf(%s)}" a cmpop b
                  else
                    Printf.sprintf "{b, vi(%s) %s vi(%s)}" a cmpop b
                else if is_float then
                  Printf.sprintf "{f, vf(%s) %s vf(%s)}" a (c_binop mir) b
                else if mir = "/" then
                  Printf.sprintf "{i, vi(%s) div vi(%s)}" a b
                else if mir = "%" then
                  Printf.sprintf "{i, vi(%s) rem vi(%s)}" a b
                else
                  Printf.sprintf "{i, vi(%s) %s vi(%s)}" a (c_binop mir) b
              in
              line (Printf.sprintf "%s = %s," dst expr)
          | "x.core", "neg" ->
              if erl_is_float_ty (match operand_tys with [] -> "" | t :: _ -> t)
              then
                line (Printf.sprintf "%s = {f, -vf(%s)}," dst (op1 operands))
              else
                line (Printf.sprintf "%s = {i, -vi(%s)}," dst (op1 operands))
          | "x.core", "not" ->
              line (Printf.sprintf "%s = {b, not vb(%s)}," dst (op1 operands))
          | "x.core", "bitnot" ->
              line (Printf.sprintf "%s = {i, bnot vi(%s)}," dst (op1 operands))
          | "x.core", "len" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              if base_ty = "string" then
                line
                  (Printf.sprintf "%s = {i, length(vs(%s))}," dst (op1 operands))
              else
                line
                  (Printf.sprintf "%s = {i, list_len(%s)}," dst (op1 operands))
          | "x.core", "list_push" ->
              let base_ty = match operand_tys with [] -> "" | t :: _ -> t in
              line
                (Printf.sprintf "%s = list_push(%s, %s)," dst (op1 operands)
                   (emit_conv (c_ty_of_list_elem base_ty) (op2 operands)))
          | "x.core", "list_set" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> ""
              in
              line
                (Printf.sprintf "%s = list_set(%s, vi(%s), %s)," dst
                   (op1 operands) (op2 operands)
                   (emit_conv (c_ty_of_list_elem base_ty) (op3 operands)))
          | "x.core", "index" ->
              let base_ty =
                match attr op "base_ty" with
                | Some t -> t
                | None -> (match operand_tys with [] -> "" | t :: _ -> t)
              in
              if base_ty = "string" then
                line
                  (Printf.sprintf "%s = {i, chr_at(vs(%s), vi(%s))}," dst
                     (op1 operands) (op2 operands))
              else if String.starts_with ~prefix:"(" base_ty then begin
                let idx =
                  match op.op_operands with
                  | _ :: i :: _ ->
                      (match Hashtbl.find_opt const_vals i with
                       | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                       | None -> 0)
                  | _ -> 0
                in
                line
                  (Printf.sprintf "%s = %s," dst
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf "term_get(%s, %d)" (op1 operands) idx)))
              end else
                line
                  (Printf.sprintf "%s = %s," dst
                     (emit_conv (ty_of_vid dst_vid)
                        (Printf.sprintf "list_get(%s, vi(%s))"
                           (op1 operands) (op2 operands))))
          | "x.core", "ctor_tag" ->
              line
                (Printf.sprintf "%s = {i, element(2, %s)}," dst (op1 operands))
          | "x.core", ("ctor_arg" | "field") ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              line
                (Printf.sprintf "%s = %s," dst
                   (emit_conv (ty_of_vid dst_vid)
                      (Printf.sprintf "term_get(%s, %d)" (op1 operands) idx)))
          | "x.core", "field_set" ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some n -> n | None -> 0)
                | None -> 0
              in
              let value_ty =
                match attr op "value_ty" with Some t -> t | None -> "integer"
              in
              line
                (Printf.sprintf "%s = term_set(%s, %d, %s)," dst (op1 operands)
                   idx (emit_conv value_ty (op2 operands)))
          | "x.core", "cast" ->
              let target_ty = ty_of_vid dst_vid in
              let from_ty =
                match attr op "from_ty" with Some t -> t | None -> ""
              in
              let arg = op1 operands in
              let expr =
                if target_ty = "string" then
                  Printf.sprintf "{s, %s}" (as_string_erl from_ty arg)
                else if erl_is_float_ty target_ty then
                  if from_ty = "string" then
                    Printf.sprintf "{f, parse_f(vs(%s))}" arg
                  else Printf.sprintf "{f, vf(%s)}" arg
                else if erl_is_int_ty target_ty then
                  if from_ty = "string" then
                    Printf.sprintf "{i, parse_i(vs(%s))}" arg
                  else Printf.sprintf "{i, vi(%s)}" arg
                else arg
              in
              line (Printf.sprintf "%s = %s," dst expr)
          | "x.core", "call" ->
              let callee =
                match callee_name globals op with
                | Some n -> strip_fn_prefix n
                | None -> "<unknown>"
              in
              let args = match operands with _ :: rest -> rest | [] -> [] in
              let arg_tys =
                match operand_tys with _ :: rest -> rest | [] -> []
              in
              if String.starts_with ~prefix:"effect:" callee then
                fail ("erlang backend: effect call not supported: " ^ callee)
              else if callee = "sqrt" then
                line (Printf.sprintf "%s = {f, math:sqrt(vf(%s))}," dst (op1 args))
              else if callee = "floor" then
                line (Printf.sprintf "%s = {f, math:floor(vf(%s))}," dst (op1 args))
              else if callee = "fabs" then
                line (Printf.sprintf "%s = {f, abs(vf(%s))}," dst (op1 args))
              else if callee = "println" || callee = "print" then begin
                let at = match arg_tys with [] -> "" | t :: _ -> t in
                let expr =
                  match at with
                  | "string" -> Printf.sprintf "vs(%s)" (op1 args)
                  | "character" ->
                      Printf.sprintf "from_code(vi(%s))" (op1 args)
                  | t when erl_is_float_ty t ->
                      Printf.sprintf "fmtf(vf(%s))" (op1 args)
                  | _ -> Printf.sprintf "disp(%s)" (op1 args)
                in
                let suffix = if callee = "println" then "\\n" else "" in
                line (Printf.sprintf "_ = print_x(%s ++ \"%s\")," expr suffix);
                line (Printf.sprintf "%s = {i, 0}," dst)
              end else if callee = "read_line" then
                line (Printf.sprintf "%s = {s, read_line_x()}," dst)
              else
                line
                  (Printf.sprintf "%s = %s(%s)," dst (erl_name callee)
                     (String.concat ", " args))
          | "x.rc", "alloc" ->
              let kind =
                match attr op "alloc_kind" with
                | Some k -> k
                | None -> op.op_name
              in
              (match kind with
               | "aggregate_list" ->
                   let elem_ty =
                     let t = ty_of_vid (match op.op_results with [] -> 0 | v :: _ -> v) in
                     c_ty_of_list_elem t
                   in
                   begin
                     line (Printf.sprintf "%s = new_list()," dst);
                     List.iteri
                       (fun i operand ->
                         line
                           (Printf.sprintf "_ = list_push(%s, %s)," dst
                              (emit_conv elem_ty operand)))
                       operands
                   end
               | "ctor" | "aggregate_record" ->
                   let tag =
                     match attr op "tag_id" with Some t -> t | None -> "0"
                   in
                   let arg_tys =
                     match attr op (if kind = "ctor" then "arg_tys" else "field_tys") with
                     | Some s -> String.split_on_char ';' s
                     | None -> []
                   in
                   let indices =
                     if kind = "ctor" then List.init (List.length operands) (fun i -> i)
                     else
                       (match attr op "field_indices" with
                        | Some s ->
                            List.filter_map int_of_string_opt
                              (String.split_on_char ',' s)
                        | None -> List.init (List.length operands) (fun i -> i))
                   in
                   let nslots =
                     List.fold_left max 0 (List.map succ indices)
                   in
                   begin
                     (* build the term directly with all slots: one fresh
                        dst binding, no chained term_set steps *)
                     let arg_tys =
                       match attr op (if kind = "ctor" then "arg_tys" else "field_tys") with
                       | Some s -> String.split_on_char ';' s
                       | None -> []
                     in
                     let indices =
                       if kind = "ctor" then List.init (List.length operands) (fun i -> i)
                       else
                         (match attr op "field_indices" with
                          | Some s ->
                              List.filter_map int_of_string_opt
                                (String.split_on_char ',' s)
                          | None -> List.init (List.length operands) (fun i -> i))
                     in
                     let nslots =
                       List.fold_left max 0 (List.map succ indices)
                     in
                     let slots =
                       List.init nslots (fun i ->
                         match List.find_opt (fun j -> List.nth indices j = i) (List.init (List.length operands) (fun j -> j)) with
                         | Some j ->
                             let vty = try List.nth arg_tys j with _ -> "integer" in
                             emit_conv vty (List.nth operands j)
                         | None -> "{i, 0}")
                     in
                     line
                       (Printf.sprintf "%s = {term, %s%s},"
                          dst tag
                          (match slots with
                           | [] -> ""
                           | _ -> ", " ^ String.concat ", " slots))
                   end
               | other ->
                   fail ("erlang backend: unsupported alloc kind " ^ other))
          | "x.rc", ("retain" | "release" | "reuse") -> ()
          | "x.core", "goto" -> (
              body_terminated := true;
              match attr op "target" with
              | Some ts -> (
                  match int_of_string_opt ts with
                  | Some ti ->
                      emit_phi_assigns ti op.op_operands "    ";
                      Buffer.add_string buf
                        (Printf.sprintf "    loop_%s(St%d, %d)"
                           (erl_name name) ti ti)
                  | None -> fail "erlang backend: bad goto target")
              | None -> fail "erlang backend: goto without target")
          | "x.core", "branch" ->
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let rest =
                match op.op_operands with [] -> [] | _ :: r -> r
              in
              let rec take n = function
                | [] -> []
                | _ :: xs when n = 0 -> []
                | x :: xs -> x :: take (n - 1) xs
              in
              let rec drop n xs =
                if n <= 0 then xs
                else match xs with [] -> [] | _ :: rest -> drop (n - 1) rest
              in
              let then_args = take tac rest in
              let else_args = drop tac rest in
              body_terminated := true;
              (match (attr op "then", attr op "else") with
               | Some tt, Some et -> (
                   match (int_of_string_opt tt, int_of_string_opt et) with
                   | Some ti, Some ei ->
                       Buffer.add_string buf
                         (Printf.sprintf
                            "    case vb(%s) of\n        true ->\n"
                            (op1 operands));
                       emit_phi_assigns ti then_args "        ";
                       Buffer.add_string buf
                         (Printf.sprintf "            loop_%s(St%d, %d);\n"
                            (erl_name name) ti ti);
                       Buffer.add_string buf "        false ->\n";
                       emit_phi_assigns ei else_args "        ";
                       Buffer.add_string buf
                         (Printf.sprintf "            loop_%s(St%d, %d)\n    end"
                            (erl_name name) ei ei)
                   | _ -> fail "erlang backend: bad branch target")
               | _ -> fail "erlang backend: branch without targets")
          | "x.core", "return" ->
              body_terminated := true;
              (match op.op_operands with
               | [] -> Buffer.add_string buf "    {i, 0}"
               | v :: _ ->
                   Buffer.add_string buf
                     (Printf.sprintf "    %s" (read_var v)))
          | "x.core", "unreachable" ->
              body_terminated := true;
              Buffer.add_string buf "    erlang:error(unreachable)"
          | "x.core", "func" -> ()
          | dialect, opname ->
              fail
                (Printf.sprintf
                   "erlang backend: unsupported op %s.%s in %s (bb%d op %d)"
                   dialect opname name bi oi)
          end)
        blk.blk_ops;
      if !body_terminated then Buffer.add_string buf ".\n"
      else Buffer.add_string buf "    {i, 0}.\n";
      body_terminated := false;
      body_terminated := false)
    blocks;
  Buffer.add_string buf
    (Printf.sprintf
       "loop_%s(St, Pc) ->\n    case Pc of\n%s        _ -> erlang:error(bad_pc)\n    end.\n"
       (erl_name name)
       (String.concat ""
          (List.init (List.length blocks) (fun i ->
             Printf.sprintf "        %d -> %s_bb%d(St);\n" i (erl_name name) i))));
  match !err with Some e -> Error e | None -> Ok (Buffer.contents buf)

let emit_erl (m : module_) : (string, backend_error) result =
  let globals = global_names m in
  let rec go acc = function
    | [] ->
        let has_main =
          List.exists (fun f -> func_name f = "main") (func_ops m)
        in
        Ok
          (erl_runtime_preamble ^ String.concat "" (List.rev acc)
           ^ (if has_main then "main_entry() -> _ = x_main(), ok.\n" else ""))
    | f :: rest -> (
        match emit_erl_func globals f with
        | Error e -> Error e
        | Ok s -> go (s :: acc) rest)
  in
  go [] (func_ops m)

let emit ?(exe = true) (name : string) (target : X_abi.target) (m : module_) :
    (string, backend_error) result =
  match legalize name m with
  | Error e -> Error e
  | Ok m' -> (
      match name with
      | "c" -> emit_c m'
      | "llvm" -> emit_llvm target m'
      | "js" -> emit_js m'
      | "python" -> emit_py m'
      | "rust" -> emit_rs m'
      | "ts" -> emit_ts m'
      | "java" -> emit_java m'
      | "csharp" -> emit_cs m'
      | "swift" -> emit_swift m'
      | "erlang" -> emit_erl m'
      | "zig" -> emit_zig m'
      | "x86" -> X86_backend.emit ~exe target m'
      | _ -> Error ("unknown backend: " ^ name))

(** Link command plan (driver executes it; backends only describe it). *)
let link_command (name : string) (inputs : string list) (output : string) :
    string list option =
  match name with
  | "c" -> Some (["cc"; "-O2"; "-o"; output] @ inputs @ ["-lm"])
  | "llvm" ->
      Some
        (["zig"; "cc"; "-O2"; "-o"; output] @ inputs
         @ [ output ^ ".xruntime.c"; "-lm" ])
  | "zig" -> Some (["zig"; "cc"; "-O2"; "-o"; output] @ inputs)
  (* x86 emits a finished static ELF executable: nothing to link. *)
  | "x86" -> None
  | "js" -> Some [ "cp"; List.hd inputs; output ]
  | _ -> None
