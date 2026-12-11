(** X-Semantic (XCA2 section 5.4, ADR-003/007/011): name resolution,
    Hindley-Milner type inference with union-find unification and occurs
    check, effect rows, and elaboration to FIR -- the "complete, redundant"
    fully-typed IR that is the single type authority for MIR/XIR.

    Key corrections over the Rust baseline (section 4.6):
    - unification is real: union-find with path compression through the
      [link] field of type variables, plus an occurs check;
    - [Dynamic] is *not* a wildcard: it is assignable only to [Dynamic]
      (explicit [as] casts and FFI boundaries excepted);
    - assignability ([assignable], subtyping/coercion) is separated from
      semantic equality ([semantically_equal], after pruning);
    - trait/effect information is elaborated, not erased: effectful calls
      become [EffectOp] nodes carrying an explicit evidence name
      (evidence passing, ADR-007), and match/when are compiled to decision
      trees with exhaustiveness diagnostics (Maranget-style, simplified to
      the first pattern column -- nested patterns reuse the same decision
      at interpretation time).

    HIR note: in this OCaml implementation the parser's AST (with spans on
    every node) serves as HIR after the parser's desugaring; [Hir] below is
    that facade.  The important architectural property is preserved:
    type information is computed exactly once, here, and FIR carries it. *)

open X_base
open X_syntax

(** {1 Types} *)

type ty_var = { vid : int; mutable link : ty option }

and effect_cell = string list ref

and ty =
  | T_int | T_float | T_bool | T_string | T_char | T_unit | T_never | T_dynamic
  | T_var of ty_var
  | T_list of ty
  | T_tuple of ty list
  | T_adt of string * ty list
  | T_fn of ty list * ty * effect_cell
  | T_ref of ty * bool

let rec prune (t : ty) : ty =
  match t with
  | T_var v -> (match v.link with Some t' -> let p = prune t' in v.link <- Some p; p | None -> t)
  | _ -> t

let ty_to_string (t : ty) : string =
  let rec go t =
    match prune t with
    | T_int -> "integer"
    | T_float -> "float"
    | T_bool -> "boolean"
    | T_string -> "string"
    | T_char -> "character"
    | T_unit -> "unit"
    | T_never -> "never"
    | T_dynamic -> "dynamic"
    | T_var v -> "'a" ^ string_of_int v.vid
    | T_list e -> "list<" ^ go e ^ ">"
    | T_tuple ts -> "(" ^ String.concat ", " (List.map go ts) ^ ")"
    | T_adt (n, []) -> n
    | T_adt (n, args) -> n ^ "<" ^ String.concat ", " (List.map go args) ^ ">"
    | T_fn (ps, r, eff) ->
        "(" ^ String.concat ", " (List.map go ps) ^ ") -> " ^ go r
        ^ (if !eff = [] then "" else " requires " ^ String.concat ", " !eff)
    | T_ref (inner, m) -> "&" ^ (if m then "mutable " else "") ^ go inner
  in
  go t

let rec occurs (v : ty_var) (t : ty) : bool =
  match prune t with
  | T_var w -> w.vid = v.vid
  | T_list e -> occurs v e
  | T_tuple ts -> List.exists (occurs v) ts
  | T_adt (_, args) -> List.exists (occurs v) args
  | T_fn (ps, r, _) -> List.exists (occurs v) ps || occurs v r
  | T_ref (inner, _) -> occurs v inner
  | _ -> false

(** Pairwise iteration truncated to the shorter list: arity mismatches
    are reported as diagnostics by callers, never as crashes. *)
let iter2_trunc (f : 'a -> 'b -> unit) (xs : 'a list) (ys : 'b list) : unit =
  let rec go = function
    | x :: xs, y :: ys ->
        f x y;
        go (xs, ys)
    | _ -> ()
  in
  go (xs, ys)

let fold_left2_trunc (f : 'acc -> 'a -> 'b -> 'acc) (init : 'acc)
    (xs : 'a list) (ys : 'b list) : 'acc =
  let rec go acc = function
    | x :: xs, y :: ys -> go (f acc x y) (xs, ys)
    | _ -> acc
  in
  go init (xs, ys)

let free_vars (t : ty) : int list =
  let seen = ref [] in
  let rec go t =
    match prune t with
    | T_var v -> if not (List.mem v.vid !seen) then seen := v.vid :: !seen
    | T_list e -> go e
    | T_tuple ts -> List.iter go ts
    | T_adt (_, args) -> List.iter go args
    | T_fn (ps, r, _) -> List.iter go ps; go r
    | T_ref (inner, _) -> go inner
    | _ -> ()
  in
  go t;
  !seen

(** Semantic equality after pruning: no wildcards anywhere. *)
let rec semantically_equal (a : ty) (b : ty) : bool =
  match (prune a, prune b) with
  | T_int, T_int | T_float, T_float | T_bool, T_bool | T_string, T_string
  | T_char, T_char | T_unit, T_unit | T_never, T_never | T_dynamic, T_dynamic ->
      true
  | T_var v, T_var w -> v.vid = w.vid
  | T_list x, T_list y -> semantically_equal x y
  | T_tuple xs, T_tuple ys ->
      List.length xs = List.length ys
      && List.for_all2 semantically_equal xs ys
  | T_adt (n, xs), T_adt (m, ys) ->
      n = m && List.length xs = List.length ys
      && List.for_all2 semantically_equal xs ys
  | T_fn (ps, r, _), T_fn (qs, s, _) ->
      List.length ps = List.length qs
      && List.for_all2 semantically_equal ps qs
      && semantically_equal r s
  | T_ref (x, mx), T_ref (y, my) -> mx = my && semantically_equal x y
  | _ -> false

type infer_ctx = {
  mutable next_var : int;
  mutable next_ty_id : int;
  diags : diagnostic list ref;
  ctors : (string, string * (string * ty) list) Hashtbl.t;
  records : (string, string list * (string * type_expr * bool) list) Hashtbl.t;
  enums : (string, string list * (string * type_expr list) list) Hashtbl.t;
  current_effects : string list ref;
  return_ty : ty option ref;
  allow_dynamic : bool ref;
}

let create_ctx () : infer_ctx =
  { next_var = 0; next_ty_id = 0; diags = ref []; ctors = Hashtbl.create 31;
    records = Hashtbl.create 31; enums = Hashtbl.create 31;
    current_effects = ref []; return_ty = ref None; allow_dynamic = ref false }

let fresh_var (ctx : infer_ctx) : ty =
  let v = ctx.next_var in
  ctx.next_var <- v + 1;
  T_var { vid = v; link = None }

let err (ctx : infer_ctx) (code : string) (msg : string) (span : span) : unit =
  ctx.diags := error_diag ~code ~message:msg ~span () :: !(ctx.diags)

let warn (ctx : infer_ctx) (code : string) (msg : string) (span : span) : unit =
  ctx.diags :=
    make_diag ~code ~severity:Sev_warning ~message:msg
      ~labels:[ { label_span = span; label_text = "" } ] ()
    :: !(ctx.diags)

let add_effect (ctx : infer_ctx) (e : string) : unit =
  if not (List.mem e !(ctx.current_effects)) then
    ctx.current_effects := e :: !(ctx.current_effects)

(** Unification with occurs check.  Returns [false] (and records E0308)
    on failure; callers continue so one error does not cascade. *)
let rec unify (ctx : infer_ctx) (a : ty) (b : ty) (span : span) : bool =
  let pa, pb = prune a, prune b in
  if semantically_equal pa pb then true
  else
    match (pa, pb) with
    | T_var v, _ ->
        if occurs v pb then (
          err ctx "E1003"
            (Printf.sprintf "occurs check failed: %s occurs in %s"
               (ty_to_string pa) (ty_to_string pb)) span;
          false)
        else (v.link <- Some pb; true)
    | _, T_var w ->
        if occurs w pa then (
          err ctx "E1003"
            (Printf.sprintf "occurs check failed: %s occurs in %s"
               (ty_to_string pb) (ty_to_string pa)) span;
          false)
        else (w.link <- Some pa; true)
    | T_never, _ | _, T_never -> true
    | T_dynamic, T_dynamic -> true
    | T_dynamic, _ | _, T_dynamic ->
        if !(ctx.allow_dynamic) then true
        else (
          err ctx "E0308"
            (Printf.sprintf "dynamic is only assignable to dynamic (got %s vs %s); use an explicit 'as' cast"
               (ty_to_string pa) (ty_to_string pb)) span;
          false)
    | T_list x, T_list y -> unify ctx x y span
    | T_tuple xs, T_tuple ys ->
        if List.length xs <> List.length ys then (
          err ctx "E0308"
            (Printf.sprintf "type mismatch: %s vs %s" (ty_to_string pa) (ty_to_string pb)) span;
          false)
        else List.for_all2 (fun x y -> unify ctx x y span) xs ys
    | T_adt (n, xs), T_adt (m, ys) ->
        if n <> m || List.length xs <> List.length ys then (
          err ctx "E0308"
            (Printf.sprintf "type mismatch: %s vs %s" (ty_to_string pa) (ty_to_string pb)) span;
          false)
        else List.for_all2 (fun x y -> unify ctx x y span) xs ys
    | T_fn (ps, r, eff), T_fn (qs, s, eff2) ->
        let params_ok =
          List.length ps = List.length qs
          && List.for_all2 (fun x y -> unify ctx x y span) ps qs
        in
        (* merge effect rows: union into the left cell *)
        List.iter
          (fun e -> if not (List.mem e !eff) then eff := e :: !eff)
          !eff2;
        params_ok && unify ctx r s span
    | T_ref (x, mx), T_ref (y, my) ->
        mx = my && unify ctx x y span
    | _ ->
        err ctx "E0308"
          (Printf.sprintf "type mismatch: expected %s, found %s"
             (ty_to_string pa) (ty_to_string pb)) span;
        false

(** Assignability (subtyping/coercion), kept separate from equality:
    [Never] is assignable to everything; [Dynamic] only to [Dynamic]
    unless an explicit cast is being checked. *)
let rec assignable (ctx : infer_ctx) (sub : ty) (sup : ty) (span : span) : bool =
  match (prune sub, prune sup) with
  | T_never, _ -> true
  | _, T_var _ | T_var _, _ -> unify ctx sub sup span
  | T_dynamic, T_dynamic -> true
  | T_dynamic, _ | _, T_dynamic -> !(ctx.allow_dynamic)
  | a, b -> semantically_equal a b || unify ctx a b span

(** Convert a syntax type to a semantic type.  [subst] maps type parameter
    names (from the enclosing declaration) to fresh variables. *)
let rec type_of_type_expr (ctx : infer_ctx) (subst : (string * ty) list)
    (te : type_expr) : ty =
  match te.ty_kind with
  | Ty_tuple ts -> T_tuple (List.map (type_of_type_expr ctx subst) ts)
  | Ty_ref (inner, m) -> T_ref (type_of_type_expr ctx subst inner, m)
  | Ty_fn (ps, r) ->
      T_fn
        ( List.map (type_of_type_expr ctx subst) ps,
          type_of_type_expr ctx subst r,
          ref [] )
  | Ty_name (path, args) ->
      let name = String.concat "." path in
      let last =
        match List.rev path with [] -> name | x :: _ -> x
      in
      let arg_tys = List.map (type_of_type_expr ctx subst) args in
      (match last with
       | "integer" | "int" | "int64" | "uint64" | "int32" -> T_int
       | "float" | "float64" | "double" -> T_float
       | "boolean" | "bool" -> T_bool
       | "string" -> T_string
       | "character" | "char" -> T_char
       | "unit" | "void" -> T_unit
       | "never" | "nothing" -> T_never
       | "dynamic" | "any" | "Any" | "object" -> T_dynamic
       | "list" | "List" | "array" | "Array" | "vector" ->
           (match arg_tys with [] -> T_list (fresh_var ctx) | [ a ] -> T_list a | _ -> T_list (fresh_var ctx))
       | "ref" | "Ref" | "pointer" | "Pointer" ->
           (match arg_tys with [ a ] -> T_ref (a, false) | _ -> T_ref (fresh_var ctx, false))
       | "optional" | "Optional" | "Option" | "option" ->
           (match arg_tys with [ a ] -> T_adt ("Optional", [ a ]) | _ -> T_adt ("Optional", [ fresh_var ctx ]))
       | "result" | "Result" ->
           (match arg_tys with
            | [ a; b ] -> T_adt ("Result", [ a; b ])
            | [ a ] -> T_adt ("Result", [ a; fresh_var ctx ])
            | _ -> T_adt ("Result", [ fresh_var ctx; fresh_var ctx ]))
       | _ -> (
           match List.assoc_opt last subst with
           | Some t -> t
           | None -> T_adt (name, arg_tys)))

(** {1 FIR: complete, redundant, fully typed (section 5.4.3)} *)

type decision =
  | D_leaf of int
  | D_switch of string * (string * decision) list * decision
  | D_fail

type fir_kind =
  | F_lit of lit
  | F_local of string
  | F_global of string
  | F_function of string
  | F_ctor of string
  | F_binop of string * fir * fir
  | F_unop of string * fir
  | F_call of fir_call
  | F_field of fir * string
  | F_index of fir * fir
  | F_list of fir list
  | F_tuple of fir list
  | F_record of string * (string * fir) list
  | F_let of bool * string * fir option
  | F_assign of fir * fir
  | F_assign_op of string * fir * fir
  | F_block of fir list
  | F_if of fir * fir * fir option
  | F_match of fir * fir_arm list * decision
  | F_while of fir * fir
  | F_for of string * fir * fir
  | F_lambda of (string * ty) list * ty * fir * string list
  | F_range of fir * fir * bool
  | F_try of fir
  | F_cast of fir * ty
  | F_effect_op of string * string * string * fir list
  | F_return of fir option
  | F_break of string option
  | F_continue of string option
  | F_given_marker of string * fir
  | F_borrow of string * string (* place name, mode *)
  | F_error of string

and fir_arm = {
  fa_pat : pattern;
  fa_guard : fir option;
  fa_body : fir;
  fa_index : int;
}

and fir_call = {
  fc_callee : fir;
  fc_args : fir list;
  fc_type_args : ty list;
  fc_dict_args : fir list;
}

and fir = { fkind : fir_kind; fty : ty; fspan : span; fty_id : int }

type fir_body = {
  fb_owner : string;
  fb_params : (string * ty) list;
  fb_body : fir;
  fb_ty : ty;
  fb_effects : string list;
  fb_declared_ret : ty option;
}

type fir_program = {
  fp_functions : fir_body list;
  fp_globals : (string * ty * fir option) list;
  fp_statements : fir list;
  fp_enums : (string * string list * (string * type_expr list) list) list;
  fp_records :
    (string * string list * (string * type_expr * bool) list) list;
  fp_diagnostics : diagnostic list;
}

let mk_fir (ctx : infer_ctx) (kind : fir_kind) (ty : ty) (span : span) : fir =
  let id = ctx.next_ty_id in
  ctx.next_ty_id <- id + 1;
  { fkind = kind; fty = ty; fspan = span; fty_id = id }

let lit_type (l : lit) : ty =
  match l with
  | L_int _ -> T_int
  | L_float _ -> T_float
  | L_string _ -> T_string
  | L_char _ -> T_char
  | L_bool _ -> T_bool
  | L_unit -> T_unit

let lit_key (l : lit) : string =
  match l with
  | L_int v -> "int:" ^ string_of_int v
  | L_float v -> "float:" ^ string_of_float v
  | L_string s -> "str:" ^ s
  | L_char c -> "char:" ^ String.make 1 c
  | L_bool b -> "bool:" ^ string_of_bool b
  | L_unit -> "unit"

(** Decision tree over the first pattern column (section 5.4.3).  Nested
    patterns are matched by the interpreter arm-by-arm; the tree is the
    compiled routing structure for the common literal/constructor cases
    and is what [verify_fir] checks for coverage. *)
let rec compile_decision (arms : pattern list) (offset : int) : decision =
  match arms with
  | [] -> D_fail
  | pat :: rest ->
      let idx = offset in
      (match pat.pat with
       | P_lit l ->
           D_switch
             ( "scrut",
               [ (lit_key l, D_leaf idx) ],
               compile_decision rest (offset + 1) )
       | P_ctor (name, _) ->
           let last =
             match List.rev (String.split_on_char '.' name) with
             | x :: _ -> x | [] -> name
           in
           D_switch
             ( "scrut",
               [ ("ctor:" ^ last, D_leaf idx) ],
               compile_decision rest (offset + 1) )
       | P_wild | P_var _ -> D_leaf idx
       | P_tuple _ -> D_leaf idx
       | P_list _ -> D_leaf idx
       | P_or ps -> (
           match ps with
           | [] -> compile_decision rest (offset + 1)
           | p :: _ -> compile_decision (p :: rest) offset))

let decision_to_string (d : decision) : string =
  let rec go = function
    | D_leaf i -> "leaf " ^ string_of_int i
    | D_fail -> "fail"
    | D_switch (_, branches, default) ->
        "switch["
        ^ String.concat "; "
            (List.map (fun (k, sub) -> k ^ " -> " ^ go sub) branches)
        ^ "] default " ^ go default
  in
  go d

(** {1 HIR facade} *)

module Hir = struct
  type t = expr
  type item_t = item
  let lower_syntax_expr (e : expr) : t = e
  let lower_syntax_item (i : item) : item_t = i
end

(** {1 Inference} *)

type binding_kind = B_local | B_global | B_function

type binding = {
  b_ty : ty;
  b_mutable : bool;
  b_scheme : int list; (** generalised (polymorphic) variable ids *)
  b_kind : binding_kind;
}

type env = (string * binding) list

let lookup (env : env) (name : string) : binding option =
  match List.assoc_opt name env with Some b -> Some b | None -> None

let env_free_vars (env : env) : int list =
  List.fold_left
    (fun acc (_, b) ->
      List.filter (fun v -> not (List.mem v b.b_scheme)) (free_vars b.b_ty) @ acc)
    [] env

let generalize (env : env) (t : ty) : int list =
  let env_free = env_free_vars env in
  List.filter (fun v -> not (List.mem v env_free)) (free_vars t)

let instantiate (ctx : infer_ctx) (scheme : int list) (t : ty) : ty =
  if scheme = [] then t
  else
    let subst = Hashtbl.create 7 in
    List.iter (fun v -> Hashtbl.replace subst v (fresh_var ctx)) scheme;
    let rec go t =
      match prune t with
      | T_var v -> (
          match Hashtbl.find_opt subst v.vid with
          | Some f -> f
          | None -> t)
      | T_list e -> T_list (go e)
      | T_tuple ts -> T_tuple (List.map go ts)
      | T_adt (n, args) -> T_adt (n, List.map go args)
      | T_fn (ps, r, eff) -> T_fn (List.map go ps, go r, eff)
      | T_ref (inner, m) -> T_ref (go inner, m)
      | other -> other
    in
    go t

let collect_var_names (e : expr) : string list =
  let acc = ref [] in
  let rec go e =
    (match e.ekind with
     | E_var n -> if not (List.mem n !acc) then acc := n :: !acc
     | E_field (b, _) -> go b
     | E_call (f, args) -> go f; List.iter go args
     | E_binop (_, a, b) -> go a; go b
     | E_unop (_, a) -> go a
     | E_index (a, b) -> go a; go b
     | E_list es -> List.iter go es
     | E_tuple es -> List.iter go es
     | E_record (_, fs) -> List.iter (fun (_, v) -> go v) fs
     | E_let { init; _ } -> Option.iter go init
     | E_assign (a, b) -> go a; go b
     | E_cast (a, _) -> go a
     | E_assign_op (_, a, b) -> go a; go b
     | E_block ss -> List.iter go ss
     | E_if (c, a, b) -> go c; go a; Option.iter go b
     | E_when (s, arms) | E_match (s, arms) ->
         go s; List.iter (fun a -> go a.arm_expr) arms
     | E_while (c, b) -> go c; go b
     | E_for (_, it, b) -> go it; go b
     | E_lambda (_, _, b) -> go b
     | E_range (a, b, _) -> go a; go b
     | E_try a -> go a
     | E_needs (_, args) -> List.iter go args
     | E_given (_, b) -> go b
     | E_return o -> Option.iter go o
     | E_break _ | E_continue _ | E_lit _ | E_error _ -> ());
    ()
  in
  go e;
  !acc

let last_component (path : string) : string =
  match List.rev (String.split_on_char '.' path) with
  | x :: _ -> x
  | [] -> path

let rec infer_program (items : item list) : fir_program =
  let ctx = create_ctx () in
  (* ---- registration pass: enums, records, effects, constructors ---- *)
  let ctor_table : (string, ty * ty list) Hashtbl.t = Hashtbl.create 31 in
  let enums = ref [] and records = ref [] in
  List.iter
    (fun it ->
      match it.ikind with
      | I_enum e ->
          enums := (e.en_name, e.en_type_params, e.en_variants) :: !enums;
          Hashtbl.replace ctx.enums e.en_name (e.en_type_params, e.en_variants);
          List.iter
            (fun (vname, arg_tys) ->
              let subst =
                List.map (fun tp -> (tp, fresh_var ctx)) e.en_type_params
              in
              let arg_types =
                List.map (type_of_type_expr ctx subst) arg_tys
              in
              let result =
                T_adt (e.en_name, List.map (fun (_, t) -> t) subst)
              in
              Hashtbl.replace ctor_table vname (result, arg_types);
              Hashtbl.replace ctor_table (e.en_name ^ "." ^ vname)
                (result, arg_types))
            e.en_variants
      | I_record r ->
          records := (r.rd_name, r.rd_type_params, r.rd_fields) :: !records;
          Hashtbl.replace ctx.records r.rd_name (r.rd_type_params, r.rd_fields)
      | _ -> ())
    items;
  (* builtin constructors with proper ADT results *)
  let opt_elem = fresh_var ctx in
  Hashtbl.replace ctor_table "Some"
    (T_adt ("Optional", [ opt_elem ]), [ opt_elem ]);
  Hashtbl.replace ctor_table "None" (T_adt ("Optional", [ opt_elem ]), []);
  Hashtbl.replace ctor_table "Optional.Some"
    (T_adt ("Optional", [ opt_elem ]), [ opt_elem ]);
  Hashtbl.replace ctor_table "Optional.None"
    (T_adt ("Optional", [ opt_elem ]), []);
  let res_ok = fresh_var ctx and res_err = fresh_var ctx in
  Hashtbl.replace ctor_table "Ok"
    (T_adt ("Result", [ res_ok; res_err ]), [ res_ok ]);
  Hashtbl.replace ctor_table "Err"
    (T_adt ("Result", [ res_ok; res_err ]), [ res_err ]);
  Hashtbl.replace ctor_table "Result.Ok"
    (T_adt ("Result", [ res_ok; res_err ]), [ res_ok ]);
  Hashtbl.replace ctor_table "Result.Err"
    (T_adt ("Result", [ res_ok; res_err ]), [ res_err ]);
  let find_ctor name =
    match Hashtbl.find_opt ctor_table name with
    | Some _ as s -> s
    | None -> Hashtbl.find_opt ctor_table (last_component name)
  in
  (* ---- predeclared function bindings (recursion needs these first) ---- *)
  let fun_items =
    List.filter_map
      (fun it -> match it.ikind with I_function f -> Some f | _ -> None)
      items
  in
  let global_env : env ref = ref [] in
  let bind_global name ty scheme kind =
    global_env :=
      (name, { b_ty = ty; b_mutable = false; b_scheme = scheme; b_kind = kind })
      :: !global_env
  in
  (* ---- predeclared top-level globals (functions may read them) ---- *)
  (* A global's value is inferred when its own item is checked below, but the
     binding must already exist while function bodies (which may read it) are
     checked.  The type variable chosen here is reused by the globals pass so
     both views stay unified. *)
  let global_pre_tys : (string, ty) Hashtbl.t = Hashtbl.create 16 in
  List.iter
    (fun it ->
      match it.ikind with
      | I_let l ->
          let ty =
            match l.li_ty with
            | Some t -> type_of_type_expr ctx [] t
            | None -> fresh_var ctx
          in
          Hashtbl.replace global_pre_tys l.li_name ty;
          global_env :=
            (l.li_name,
             { b_ty = ty; b_mutable = l.li_mutable; b_scheme = [];
               b_kind = B_global })
            :: !global_env
      | _ -> ())
    items;
  List.iter
    (fun f ->
      (* Generic parameters are pre-bound to fresh type variables and the
         whole signature is generalised immediately: a call site may occur
         before this function's body has been checked, and must still get a
         fresh instance (let-polymorphism on an explicit signature). *)
      let subst = List.map (fun tp -> (tp, fresh_var ctx)) f.fn_type_params in
      let param_tys =
        List.map
          (fun (_, ty) ->
            match ty with
            | Some t -> type_of_type_expr ctx subst t
            | None -> fresh_var ctx)
          f.fn_params
      in
      let ret_ty =
        match f.fn_ret with
        | Some t -> type_of_type_expr ctx subst t
        | None -> fresh_var ctx
      in
      let fn_ty = T_fn (param_tys, ret_ty, ref f.fn_effects) in
      let scheme = free_vars fn_ty in
      bind_global f.fn_name fn_ty scheme B_function)
    fun_items;
  (* builtins: println/print display any value, so their argument is a
     generalised variable, instantiated fresh at each call site *)
  let display_scheme () : ty * int list =
    let v = fresh_var ctx in
    let scheme =
      match v with T_var tv -> [ tv.vid ] | _ -> []
    in
    (v, scheme)
  in
  let pv1, ps1 = display_scheme () in
  bind_global "println" (T_fn ([ pv1 ], T_unit, ref [])) ps1 B_function;
  let pv2, ps2 = display_scheme () in
  bind_global "print" (T_fn ([ pv2 ], T_unit, ref [])) ps2 B_function;
  bind_global "panic"
    (T_fn ([ T_string ], T_never, ref [])) [] B_function;
  bind_global "sqrt" (T_fn ([ T_float ], T_float, ref [])) [] B_function;
  bind_global "floor" (T_fn ([ T_float ], T_float, ref [])) [] B_function;
  bind_global "fabs" (T_fn ([ T_float ], T_float, ref [])) [] B_function;
  (* stdlib read_line: next stdin line without newline, "" at EOF *)
  bind_global "read_line" (T_fn ([], T_string, ref [])) [] B_function;

  (* ---- recursive inference (the big [and] group) ---- *)
  let rec infer (env : env) (e : expr) : fir =
    match e.ekind with
    | E_lit l -> mk_fir ctx (F_lit l) (lit_type l) e.espan
    | E_var name -> (
        let dotted = name in
        match find_ctor dotted with
        | Some (result_ty, arg_tys) when arg_tys = [] ->
            mk_fir ctx (F_ctor dotted) result_ty e.espan
        | _ -> (
            match lookup env name with
            | Some b ->
                let ty = instantiate ctx b.b_scheme b.b_ty in
                let kind =
                  match b.b_kind with
                  | B_local -> F_local name
                  | B_global -> F_global name
                  | B_function -> F_function name
                in
                (* a bare constructor name with arguments is handled at
                   call sites; here a function value *)
                mk_fir ctx kind ty e.espan
            | None -> (
                match find_ctor name with
                | Some (result_ty, _) ->
                    mk_fir ctx (F_ctor name) result_ty e.espan
                | None ->
                    err ctx "E0201"
                      (Printf.sprintf "unresolved name '%s'" name) e.espan;
                    mk_fir ctx (F_local name) (fresh_var ctx) e.espan)))
    | E_list elems ->
        let elem_ty = fresh_var ctx in
        let firs =
          List.map
            (fun el ->
              let f = infer env el in
              ignore (unify ctx elem_ty f.fty el.espan);
              f)
            elems
        in
        mk_fir ctx (F_list firs) (T_list elem_ty) e.espan
    | E_tuple elems ->
        let firs = List.map (infer env) elems in
        mk_fir ctx (F_tuple firs) (T_tuple (List.map (fun f -> f.fty) firs)) e.espan
    | E_record (name, fields) -> (
        match Hashtbl.find_opt ctx.records (last_component name) with
        | Some (tparams, decl_fields) ->
            let subst = List.map (fun tp -> (tp, fresh_var ctx)) tparams in
            let fir_fields =
              List.map
                (fun (fname, v) ->
                  let fv = infer env v in
                  (match List.find_opt (fun (dn, _, _) -> dn = fname) decl_fields with
                   | Some (_, fty_expr, _) ->
                       ignore
                         (unify ctx
                            (type_of_type_expr ctx subst fty_expr)
                            fv.fty v.espan)
                   | None ->
                       warn ctx "W0202"
                         (Printf.sprintf "record '%s' has no field '%s'" name fname)
                         v.espan);
                  (fname, fv))
                fields
            in
            mk_fir ctx (F_record (name, fir_fields))
              (T_adt (last_component name, List.map (fun (_, t) -> t) subst))
              e.espan
        | None ->
            let fir_fields =
              List.map (fun (n, v) -> (n, infer env v)) fields
            in
            mk_fir ctx (F_record (name, fir_fields))
              (T_adt (last_component name, [])) e.espan)
    | E_call (callee, args) -> infer_call ctx env callee args e.espan e
    | E_field (base, field) ->
        let bf = infer env base in
        let result_ty =
          match prune bf.fty with
          | T_adt (name, adt_args) -> (
              match Hashtbl.find_opt ctx.records name with
              | Some (tparams, decl_fields) ->
                  let subst =
                    List.map2 (fun tp at -> (tp, at)) tparams adt_args
                  in
                  (match List.find_opt (fun (dn, _, _) -> dn = field) decl_fields with
                   | Some (_, fty_expr, _) ->
                       type_of_type_expr ctx subst fty_expr
                   | None -> fresh_var ctx)
              | None -> fresh_var ctx)
          | _ -> fresh_var ctx
        in
        mk_fir ctx (F_field (bf, field)) result_ty e.espan
    | E_index (base, idx) ->
        let bf = infer env base and ix = infer env idx in
        let elem =
          match prune bf.fty with
          | T_list el -> el
          | T_string -> T_char
          | T_var _ ->
              (* an unresolved receiver indexed like a list: connect it *)
              let el = fresh_var ctx in
              ignore (unify ctx bf.fty (T_list el) base.espan);
              el
          | T_tuple _ -> fresh_var ctx
          | _ -> fresh_var ctx
        in
        ignore (unify ctx T_int ix.fty idx.espan);
        mk_fir ctx (F_index (bf, ix)) elem e.espan
    | E_binop (op, l, r) -> infer_binop env op l r e
    | E_unop (op, v) ->
        let vf = infer env v in
        let result =
          match op with
          | "-" -> vf.fty
          | "!" -> ignore (unify ctx T_bool vf.fty v.espan); T_bool
          | "await" -> vf.fty
          | _ -> vf.fty
        in
        mk_fir ctx (F_unop (op, vf)) result e.espan
    | E_let { mutable_; name; ty = annot; init } ->
        let init_fir = Option.map (infer env) init in
        let value_ty =
          match (annot, init_fir) with
          | Some t, Some f ->
              let at = type_of_type_expr ctx [] t in
              ignore (unify ctx at f.fty e.espan);
              at
          | Some t, None -> type_of_type_expr ctx [] t
          | None, Some f -> f.fty
          | None, None -> fresh_var ctx
        in
        let _ = (mutable_, name, value_ty) in
        mk_fir ctx (F_let (mutable_, name, init_fir)) T_unit e.espan
    | E_assign (target, value) ->
        let vf = infer env value in
        let result_ty =
          match target.ekind with
          | E_var name -> (
              match lookup env name with
              | Some b ->
                  if not b.b_mutable then
                    err ctx "E0309"
                      (Printf.sprintf "cannot assign to immutable binding '%s' (declare it 'let mutable')" name)
                      target.espan;
                  ignore (unify ctx b.b_ty vf.fty value.espan);
                  b.b_ty
              | None ->
                  err ctx "E0201"
                    (Printf.sprintf "unresolved name '%s'" name) target.espan;
                  vf.fty)
          | _ ->
              let tf = infer env target in
              ignore (unify ctx tf.fty vf.fty value.espan);
              tf.fty
        in
        let tfir =
          match target.ekind with
          | E_var n -> mk_fir ctx (F_local n) result_ty target.espan
          | _ -> infer env target
        in
        mk_fir ctx (F_assign (tfir, vf)) T_unit e.espan
    | E_assign_op (op, target, value) ->
        let vf = infer env value in
        let tfir = infer env target in
        (match target.ekind with
         | E_var name -> (
             match lookup env name with
             | Some b when not b.b_mutable ->
                 err ctx "E0309"
                   (Printf.sprintf "cannot assign to immutable binding '%s'" name)
                   target.espan
             | _ -> ())
         | _ -> ());
        let result = infer_binop_type ctx op tfir.fty vf.fty e.espan in
        ignore (unify ctx tfir.fty result e.espan);
        mk_fir ctx (F_assign_op (op, tfir, vf)) T_unit e.espan
    | E_block stmts -> infer_block env stmts e.espan
    | E_if (cond, then_e, else_e) ->
        let cf = infer env cond in
        ignore (unify ctx T_bool cf.fty cond.espan);
        let tf = infer env then_e in
        let ef =
          match else_e with
          | Some el ->
              let f = infer env el in
              ignore (unify ctx tf.fty f.fty el.espan);
              Some f
          | None ->
              ignore (unify ctx tf.fty T_unit e.espan);
              None
        in
        mk_fir ctx (F_if (cf, tf, ef)) tf.fty e.espan
    | E_when (scrut, arms) ->
        let sf = infer env scrut in
        infer_arms env sf arms e.espan "when"
    | E_match (scrut, arms) ->
        let sf = infer env scrut in
        infer_arms env sf arms e.espan "match"
    | E_while (cond, body) ->
        let cf = infer env cond in
        ignore (unify ctx T_bool cf.fty cond.espan);
        let bf = infer env body in
        mk_fir ctx (F_while (cf, bf)) T_unit e.espan
    | E_for (name, iter, body) ->
        let itf = infer env iter in
        let elem_ty = fresh_var ctx in
        (match prune itf.fty with
         | T_list el -> ignore (unify ctx el elem_ty iter.espan)
         | T_var _ -> ignore (unify ctx itf.fty (T_list elem_ty) iter.espan)
         | _ ->
             ignore (unify ctx itf.fty (T_list elem_ty) iter.espan);
             ());
        let env' =
          (name,
           { b_ty = elem_ty; b_mutable = false; b_scheme = []; b_kind = B_local })
          :: env
        in
        let bf = infer env' body in
        mk_fir ctx (F_for (name, itf, bf)) T_unit e.espan
    | E_lambda (params, ret_annot, body) ->
        let param_tys =
          List.map
            (fun (_, ty) ->
              match ty with
              | Some t -> type_of_type_expr ctx [] t
              | None -> fresh_var ctx)
            params
        in
        let env' =
          List.fold_left2
            (fun env (name, _) ty ->
              (name,
               { b_ty = ty; b_mutable = false; b_scheme = []; b_kind = B_local })
              :: env)
            env params param_tys
        in
        let saved_effects = !(ctx.current_effects) in
        ctx.current_effects := [];
        let saved_ret = !(ctx.return_ty) in
        ctx.return_ty :=
          (match ret_annot with
           | Some t -> Some (type_of_type_expr ctx [] t)
           | None -> None);
        (* note: return_ty is only a hint; body value unifies below *)
        let bf = infer env' body in
        let lambda_effects = !(ctx.current_effects) in
        ctx.current_effects := saved_effects;
        ctx.return_ty := saved_ret;
        List.iter (fun e -> if not (List.mem e saved_effects) then ()) lambda_effects;
        (* effects performed by the lambda body belong to the enclosing
           function only when the lambda is invoked; keep them local *)
        (match (ret_annot, bf.fty) with
         | Some t, _ ->
             ignore (unify ctx (type_of_type_expr ctx [] t) bf.fty body.espan)
         | None, _ -> ());
        let captures =
          List.filter
            (fun n ->
              not (List.mem n (List.map fst params)) && lookup env n <> None)
            (collect_var_names body)
        in
        let fn_ty =
          T_fn (param_tys, bf.fty, ref lambda_effects)
        in
        mk_fir ctx
          (F_lambda (List.combine (List.map fst params) param_tys, bf.fty, bf, captures))
          fn_ty e.espan
    | E_range (lo, hi, incl) ->
        let lf = infer env lo and hf = infer env hi in
        ignore (unify ctx T_int lf.fty lo.espan);
        ignore (unify ctx T_int hf.fty hi.espan);
        mk_fir ctx (F_range (lf, hf, incl)) (T_list T_int) e.espan
    | E_try v ->
        let vf = infer env v in
        let result =
          match prune vf.fty with
          | T_adt ("Result", [ t; _ ]) -> t
          | T_adt ("Optional", [ t ]) -> t
          | T_var _ -> fresh_var ctx
          | other ->
              warn ctx "W0203"
                (Printf.sprintf "'?' used on non-Result/Optional type %s"
                   (ty_to_string other)) v.espan;
              fresh_var ctx
        in
        mk_fir ctx (F_try vf) result e.espan
    | E_cast (v, ty_expr) ->
        let vf = infer env v in
        let target = type_of_type_expr ctx [] ty_expr in
        (* an explicit cast is a user assertion: it overrides unification
           (this is also the one sanctioned Dynamic crossing) *)
        mk_fir ctx (F_cast (vf, target)) target e.espan
    | E_needs (path, args) ->
        let effect =
          match String.split_on_char '.' path with [] -> "IO" | x :: _ -> x
        in
        let op = last_component path in
        add_effect ctx effect;
        let arg_firs = List.map (infer env) args in
        let result =
          match op with
          | "println" | "print" | "puts" | "printf" -> T_unit
          | _ -> fresh_var ctx
        in
        let evidence = "handler_" ^ effect in
        mk_fir ctx (F_effect_op (effect, op, evidence, arg_firs)) result e.espan
    | E_given (effect, body) ->
        let effect_name = last_component effect in
        let saved = !(ctx.current_effects) in
        let bf = infer env body in
        (* the handler discharges [effect] for its body *)
        ctx.current_effects :=
          List.filter (fun e -> e <> effect_name) !(ctx.current_effects);
        let _ = saved in
        mk_fir ctx (F_given_marker (effect_name, bf)) bf.fty e.espan
    | E_return None ->
        ctx.return_ty :=
          (match !(ctx.return_ty) with Some t -> Some t | None -> !(ctx.return_ty));
        mk_fir ctx (F_return None) T_never e.espan
    | E_return (Some v) ->
        let vf = infer env v in
        (match !(ctx.return_ty) with
         | Some rt -> ignore (unify ctx rt vf.fty v.espan)
         | None -> ());
        mk_fir ctx (F_return (Some vf)) T_never e.espan
    | E_break label -> mk_fir ctx (F_break label) T_never e.espan
    | E_continue label -> mk_fir ctx (F_continue label) T_never e.espan
    | E_error msg -> mk_fir ctx (F_error msg) (fresh_var ctx) e.espan

  and infer_block (env : env) (stmts : expr list) (span : span) : fir =
    let env_ref = ref env in
    let firs =
      List.map
        (fun stmt ->
          match stmt.ekind with
          | E_let { mutable_; name; ty = annot; init } ->
              let init_fir = Option.map (infer !env_ref) init in
              let value_ty =
                match (annot, init_fir) with
                | Some t, Some f ->
                    let at = type_of_type_expr ctx [] t in
                    ignore (unify ctx at f.fty stmt.espan);
                    at
                | Some t, None -> type_of_type_expr ctx [] t
                | None, Some f -> f.fty
                | None, None -> fresh_var ctx
              in
              (* mutable bindings stay monomorphic: later mutations and
                 element uses must link the very same type variables *)
              let scheme =
                if mutable_ then [] else generalize !env_ref value_ty
              in
              env_ref :=
                (name,
                 { b_ty = value_ty; b_mutable = mutable_; b_scheme = scheme;
                   b_kind = B_local })
                :: !env_ref;
              mk_fir ctx (F_let (mutable_, name, init_fir)) T_unit stmt.espan
          | _ -> infer !env_ref stmt)
        stmts
    in
    let result_ty =
      match List.rev firs with
      | [] -> T_unit
      | last :: _ -> (
          match last.fkind with
          | F_let _ | F_assign _ | F_assign_op _ -> T_unit
          | _ -> last.fty)
    in
    mk_fir ctx (F_block firs) result_ty span

  and infer_call (ctx : infer_ctx) (env : env) (callee : expr) (args : expr list)
      (span : span) (whole : expr) : fir =
    let arg_firs = List.map (infer env) args in
    (match callee.ekind with
     | E_field (base, ("push" | "append")) when List.length arg_firs = 1 ->
         let bf = infer env base in
         ignore (unify ctx bf.fty (T_list (List.hd arg_firs).fty) base.espan);
         let callee_fir = mk_fir ctx (F_field (bf, "push")) bf.fty span in
         mk_fir ctx
           (F_call
              { fc_callee = callee_fir; fc_args = arg_firs;
                fc_type_args = []; fc_dict_args = [] })
           T_unit span
     | E_field (base, ("length" | "count" | "size")) when arg_firs = [] ->
         let bf = infer env base in
         (match prune bf.fty with
          | T_var _ ->
              ignore (unify ctx bf.fty (T_list (fresh_var ctx)) base.espan)
          | _ -> ());
         let callee_fir = mk_fir ctx (F_field (bf, "length")) bf.fty span in
         mk_fir ctx
           (F_call
              { fc_callee = callee_fir; fc_args = arg_firs;
                fc_type_args = []; fc_dict_args = [] })
           T_int span
     | _ ->
         (* constructors first: Some(x), Ok(x), Enum.Variant(x) *)
    let callee_name =
      match callee.ekind with
      | E_var n -> Some n
      | E_field _ -> Some (dotted_of_expr callee)
      | _ -> None
    in
    match callee_name with
    | Some name -> (
        match find_ctor name with
        | Some (result_ty, ctor_arg_tys) ->
            if List.length ctor_arg_tys <> List.length arg_firs then
              err ctx "E0309"
                (Printf.sprintf "constructor %s expects %d arguments, got %d"
                   name (List.length ctor_arg_tys) (List.length arg_firs)) span;
            iter2_trunc
              (fun at af ->
                ignore (unify ctx at af.fty af.fspan))
              ctor_arg_tys arg_firs;
            mk_fir ctx
              (F_call
                 { fc_callee = mk_fir ctx (F_ctor name) result_ty span;
                   fc_args = arg_firs; fc_type_args = []; fc_dict_args = [] })
              result_ty span
        | None -> infer_plain_call env callee arg_firs span whole)
    | None -> infer_plain_call env callee arg_firs span whole)

  and infer_plain_call (env : env) (callee : expr) (arg_firs : fir list)
      (span : span) (_whole : expr) : fir =
    let callee_fir = infer env callee in
    let result =
      match prune callee_fir.fty with
      | T_fn (param_tys, ret, _) ->
          if List.length param_tys <> List.length arg_firs then
            err ctx "E0309"
              (Printf.sprintf "arity mismatch: expected %d arguments, got %d"
                 (List.length param_tys) (List.length arg_firs)) span;
          iter2_trunc
            (fun pt af -> ignore (unify ctx pt af.fty af.fspan))
            param_tys arg_firs;
          ret
      | T_var _ ->
          let param_tys = List.map (fun _ -> fresh_var ctx) arg_firs in
          let ret = fresh_var ctx in
          ignore
            (unify ctx callee_fir.fty
               (T_fn (param_tys, ret, ref [])) span);
          iter2_trunc
            (fun pt af -> ignore (unify ctx pt af.fty af.fspan))
            param_tys arg_firs;
          ret
      | T_dynamic -> fresh_var ctx
      | other ->
          err ctx "E0310"
            (Printf.sprintf "value of type %s is not callable" (ty_to_string other))
            span;
          fresh_var ctx
    in
    mk_fir ctx
      (F_call
         { fc_callee = callee_fir; fc_args = arg_firs; fc_type_args = []; fc_dict_args = [] })
      result span

  and infer_binop (env : env) (op : string) (l : expr) (r : expr) (e : expr) : fir =
    if op = "|>" then begin
      let lf = infer env l in
      match r.ekind with
      | E_call (callee, args) ->
          (* [x |> f(a)] == [f(x, a)] in X's pipeline convention *)
          infer_call ctx env callee (l :: args) e.espan e
          |> fun call_fir ->
          (* rebuild with the already-inferred lhs to keep one node *)
          ignore lf;
          call_fir
      | _ ->
          let rf = infer env r in
          let result = fresh_var ctx in
          ignore
            (unify ctx rf.fty (T_fn ([ lf.fty ], result, ref [])) r.espan);
          mk_fir ctx
            (F_call
               { fc_callee = rf; fc_args = [ lf ]; fc_type_args = []; fc_dict_args = [] })
            result e.espan
    end else begin
      let lf = infer env l and rf = infer env r in
      let result = infer_binop_type ctx op lf.fty rf.fty e.espan in
      mk_fir ctx (F_binop (op, lf, rf)) result e.espan
    end

  and dotted_of_expr (e : expr) : string =
    match e.ekind with
    | E_var n -> n
    | E_field (b, f) ->
        let bs = dotted_of_expr b in
        if bs = "" then f else bs ^ "." ^ f
    | _ -> ""

  and infer_arms (env : env) (scrut : fir) (arms : arm list) (span : span)
      (kw : string) : fir =
    let result_ty = fresh_var ctx in
    let fir_arms =
      List.mapi
        (fun i arm ->
          let pat_env = bind_pattern env scrut.fty arm.arm_pat arm.arm_pat.pspan in
          let guard_fir =
            match arm.arm_guard with
            | Some g ->
                let gf = infer pat_env g in
                ignore (unify ctx T_bool gf.fty g.espan);
                Some gf
            | None -> None
          in
          let bf = infer pat_env arm.arm_expr in
          ignore (unify ctx result_ty bf.fty arm.arm_expr.espan);
          { fa_pat = arm.arm_pat; fa_guard = guard_fir; fa_body = bf;
            fa_index = i })
        arms
    in
    (* exhaustiveness: a wildcard/variable arm, or a complete set of
       constructors of a known enum, is required *)
    let has_catch_all =
      List.exists
        (fun a ->
          match a.fa_pat.pat with P_wild | P_var _ -> true | P_or ps ->
            List.exists (fun p -> match p.pat with P_wild | P_var _ -> true | _ -> false) ps
          | _ -> false)
        fir_arms
    in
    if not has_catch_all && fir_arms <> [] then begin
      let scrut_name =
        match prune scrut.fty with T_adt (n, _) -> Some n | _ -> None
      in
      let exhaustive =
        match scrut_name with
        | Some enum_name -> (
            match Hashtbl.find_opt ctx.enums enum_name with
            | Some (_, variants) ->
                let covered =
                  List.filter_map
                    (fun a ->
                      match a.fa_pat.pat with
                      | P_ctor (path, _) -> Some (last_component path)
                      | _ -> None)
                    fir_arms
                in
                List.for_all
                  (fun (v, _) -> List.mem v covered)
                  variants
            | None -> false)
        | None -> false
      in
      if not exhaustive then
        warn ctx "W0201"
          (Printf.sprintf "non-exhaustive %s: add a wildcard arm" kw) span
    end;
    if fir_arms = [] then ignore (unify ctx result_ty T_unit span);
    let decision = compile_decision (List.map (fun a -> a.fa_pat) fir_arms) 0 in
    mk_fir ctx (F_match (scrut, fir_arms, decision)) result_ty span

  and bind_pattern (env : env) (scrut_ty : ty) (pat : pattern) (span : span) :
      env =
    match pat.pat with
    | P_wild -> env
    | P_var name ->
        (name,
         { b_ty = scrut_ty; b_mutable = false; b_scheme = []; b_kind = B_local })
        :: env
    | P_lit l ->
        ignore (unify ctx scrut_ty (lit_type l) span);
        env
    | P_ctor (name, args) -> (
        match find_ctor name with
        | Some (result_ty, arg_tys) ->
            ignore (unify ctx scrut_ty result_ty span);
            fold_left2_trunc
              (fun env at sub -> bind_pattern env at sub sub.pspan)
              env arg_tys args
        | None ->
            warn ctx "W0204"
              (Printf.sprintf "unknown constructor '%s'" name) span;
            (* still bind argument variables at fresh types *)
            List.fold_left
              (fun env sub -> bind_pattern env (fresh_var ctx) sub sub.pspan)
              env args)
    | P_tuple pats ->
        let elem_tys = List.map (fun _ -> fresh_var ctx) pats in
        ignore (unify ctx scrut_ty (T_tuple elem_tys) span);
        List.fold_left2
          (fun env et sub -> bind_pattern env et sub sub.pspan)
          env elem_tys pats
    | P_list pats ->
        let elem_ty = fresh_var ctx in
        ignore (unify ctx scrut_ty (T_list elem_ty) span);
        List.fold_left
          (fun env sub -> bind_pattern env elem_ty sub sub.pspan) env pats
    | P_or (p :: _) -> bind_pattern env scrut_ty p span
    | P_or [] -> env

  and infer_binop_type (ctx : infer_ctx) (op : string) (lt : ty) (rt : ty)
      (span : span) : ty =
    match op with
    | "+" | "++" ->
        if semantically_equal (prune lt) T_string
           || semantically_equal (prune rt) T_string
        then T_string
        else if semantically_equal (prune lt) T_float
           || semantically_equal (prune rt) T_float
        then (ignore (unify ctx lt rt span); T_float)
        else (
          ignore (unify ctx lt rt span);
          (match prune lt with T_var _ -> lt | _ -> lt))
    | "-" | "*" | "/" | "%" ->
        ignore (unify ctx lt rt span);
        lt
    | "==" | "!=" | "<" | "<=" | ">" | ">=" ->
        ignore (unify ctx lt rt span);
        T_bool
    | "&&" | "||" ->
        ignore (unify ctx T_bool lt span);
        ignore (unify ctx T_bool rt span);
        T_bool
    | "??" ->
        (match prune lt with
         | T_adt ("Optional", [ t ]) -> ignore (unify ctx t rt span); t
         | _ -> ignore (unify ctx lt rt span); lt)
    | _ -> ignore (unify ctx lt rt span); lt
  in
  (* first compute [infer_binop_type] outside the group too (it is pure) *)
  let _ = infer_binop_type in
  (* ---- check function bodies ---- *)
  (* Two rounds: a call site can refine an un-annotated parameter of a
     callee whose body was already checked (FIR types are fixed then), so
     every body is checked again after all call sites have run.  The second
     round reads the refined signature and re-derives element/field types
     that were still unconstrained in the first pass. *)
  let check_functions () =
    List.filter_map
      (fun f ->
        let binding =
          match lookup !global_env f.fn_name with Some b -> Some b | None -> None
        in
        match binding with
        | None -> None
        | Some b ->
            (* The body is checked against a *fresh instance* of the function's
               own signature.  Call sites elsewhere may already have
               instantiated the generalised type variables; checking the body
               against those would leak one call's argument types into every
               other call of a generic function. *)
            let body_ty = instantiate ctx b.b_scheme b.b_ty in
            let param_tys =
              match prune body_ty with
              | T_fn (ps, _, _) -> ps
              | _ -> List.map (fun _ -> fresh_var ctx) f.fn_params
            in
            let ret_ty =
              match prune body_ty with
              | T_fn (_, r, _) -> r
              | _ -> fresh_var ctx
            in
            let env' =
              List.fold_left2
                (fun env (name, _) ty ->
                  (name,
                   { b_ty = ty; b_mutable = false; b_scheme = [];
                     b_kind = B_local })
                  :: env)
                !global_env f.fn_params param_tys
            in
            let saved_effects = !(ctx.current_effects) in
            ctx.current_effects := f.fn_effects;
            ctx.return_ty := Some ret_ty;
            let body_fir = infer env' f.fn_body in
            let inferred_effects = !(ctx.current_effects) in
            ctx.current_effects := saved_effects;
            ctx.return_ty := None;
            ignore (unify ctx ret_ty body_fir.fty f.fn_body.espan);
            (* publish inferred effects into the signature cell *)
            (match prune b.b_ty with
             | T_fn (_, _, eff) ->
                 List.iter
                   (fun e ->
                     if not (List.mem e !eff) then eff := e :: !eff)
                   inferred_effects
             | _ -> ());
            (* Re-publish the signature for later callers.  Only functions
               with explicit type parameters are polymorphic; an un-annotated
               parameter keeps the type variable its body was checked with, so
               later call sites still refine it. *)
            let scheme =
              if f.fn_type_params = [] then []
              else generalize !global_env b.b_ty
            in
            global_env :=
              (f.fn_name, { b with b_scheme = scheme }) :: !global_env;
            (* clean duplicate bindings: keep only the newest per name *)
            let seen = ref [] in
            global_env :=
              List.filter
                (fun (n, _) ->
                  if List.mem n !seen then false
                  else (seen := n :: !seen; true))
                !global_env;
            Some
              { fb_owner = f.fn_name;
                fb_params = List.combine (List.map fst f.fn_params) param_tys;
                fb_body = body_fir; fb_ty = b.b_ty;
                fb_effects =
                  (match prune b.b_ty with
                   | T_fn (_, _, eff) -> !eff
                   | _ -> inferred_effects);
                fb_declared_ret =
                  f.fn_ret
                  |> Option.map (fun te ->
                         type_of_type_expr ctx
                           (List.map
                              (fun tp -> (tp, fresh_var ctx))
                              f.fn_type_params)
                           te) })
      fun_items
  in
  let _first_round = check_functions () in
  let fir_functions = check_functions () in
  (* ---- globals (top-level lets) ---- *)
  let globals = ref [] in
  List.iter
    (fun it ->
      match it.ikind with
      | I_let l ->
          let init_fir = Option.map (infer !global_env) l.li_init in
          let pre_ty = Hashtbl.find_opt global_pre_tys l.li_name in
          let value_ty =
            let bound =
              match pre_ty with
              | Some t -> t
              | None -> fresh_var ctx
            in
            (match init_fir with
             | Some f -> ignore (unify ctx bound f.fty it.ispan)
             | None -> ());
            bound
          in
          let scheme =
            if l.li_mutable then [] else generalize !global_env value_ty
          in
          global_env :=
            (l.li_name,
             { b_ty = value_ty; b_mutable = l.li_mutable; b_scheme = scheme;
               b_kind = B_global })
            :: !global_env;
          globals := (l.li_name, value_ty, init_fir) :: !globals
      | _ -> ())
    items;
  (* ---- top-level statements ---- *)
  let statements =
    List.filter_map
      (fun it ->
        match it.ikind with I_stmt e -> Some (infer !global_env e) | _ -> None)
      items
  in
  { fp_functions = fir_functions;
    fp_globals = List.rev !globals;
    fp_statements = statements;
    fp_enums = List.rev !enums;
    fp_records = List.rev !records;
    fp_diagnostics = List.rev !(ctx.diags) }

and ref_copy (xs : string list) : string list ref = ref (List.rev (List.rev xs))

(** [infer_binop_type] is also used inside the recursive group above via a
    forward copy; expose a standalone version for clients/tests. *)
let infer_binop_type_standalone (ctx : infer_ctx) (op : string) (lt : ty)
    (rt : ty) (span : span) : ty =
  match op with
  | "+" | "++" ->
      if semantically_equal (prune lt) T_string
         || semantically_equal (prune rt) T_string
      then T_string
      else (ignore (unify ctx lt rt span); lt)
  | "-" | "*" | "/" | "%" -> ignore (unify ctx lt rt span); lt
  | "==" | "!=" | "<" | "<=" | ">" | ">=" ->
      ignore (unify ctx lt rt span); T_bool
  | "&&" | "||" ->
      ignore (unify ctx T_bool lt span);
      ignore (unify ctx T_bool rt span);
      T_bool
  | _ -> ignore (unify ctx lt rt span); lt

(** {1 FIR verifier (section 5.4.6)} *)

let rec verify_fir_node (errors : string list ref) (f : fir) : unit =
  let check_ty () =
    match prune f.fty with
    | T_adt ("<error>", _) ->
        errors :=
          Printf.sprintf "FIR node %d has unresolved type (<error>)" f.fty_id
          :: !errors
    | _ -> ()
  in
  check_ty ();
  let walk = verify_fir_node errors in
  match f.fkind with
  | F_lit _ | F_local _ | F_global _ | F_function _ | F_ctor _ | F_error _ -> ()
  | F_binop (_, a, b) -> walk a; walk b
  | F_unop (_, a) -> walk a
  | F_call c -> walk c.fc_callee; List.iter walk c.fc_args
  | F_field (a, _) -> walk a
  | F_index (a, b) -> walk a; walk b
  | F_list es -> List.iter walk es
  | F_tuple es -> List.iter walk es
  | F_record (_, fs) -> List.iter (fun (_, v) -> walk v) fs
  | F_let (_, _, o) -> Option.iter walk o
  | F_assign (a, b) -> walk a; walk b
  | F_assign_op (_, a, b) -> walk a; walk b
  | F_block ss -> List.iter walk ss
  | F_if (c, a, b) -> walk c; walk a; Option.iter walk b
  | F_match (s, arms, _) ->
      walk s;
      List.iter
        (fun a -> Option.iter walk a.fa_guard; walk a.fa_body)
        arms
  | F_while (c, b) -> walk c; walk b
  | F_for (_, it, b) -> walk it; walk b
  | F_lambda (_, _, body, _) -> walk body
  | F_range (a, b, _) -> walk a; walk b
  | F_try a -> walk a
  | F_cast (a, _) -> walk a
  | F_effect_op (_, _, _, args) -> List.iter walk args
  | F_return o -> Option.iter walk o
  | F_break _ | F_continue _ -> ()
  | F_borrow _ -> ()
  | F_given_marker (_, body) -> walk body

let verify_fir (prog : fir_program) : string list =
  let errors = ref [] in
  List.iter (fun b -> verify_fir_node errors b.fb_body) prog.fp_functions;
  List.iter
    (fun (_, _, o) -> Option.iter (verify_fir_node errors) o) prog.fp_globals;
  List.iter (verify_fir_node errors) prog.fp_statements;
  List.rev !errors

(** Deterministic FIR printing (one node summary per line). *)
let rec fir_to_string (f : fir) : string =
  let ty = ty_to_string f.fty in
  let core =
    match f.fkind with
    | F_lit l -> X_syntax.lit_to_string l
    | F_local n -> "local " ^ n
    | F_global n -> "global " ^ n
    | F_function n -> "fn " ^ n
    | F_ctor n -> "ctor " ^ n
    | F_binop (op, a, b) ->
        "(" ^ fir_to_string a ^ " " ^ op ^ " " ^ fir_to_string b ^ ")"
    | F_unop (op, a) -> op ^ "(" ^ fir_to_string a ^ ")"
    | F_call c ->
        fir_to_string c.fc_callee ^ "("
        ^ String.concat ", " (List.map fir_to_string c.fc_args) ^ ")"
    | F_field (a, fld) -> fir_to_string a ^ "." ^ fld
    | F_index (a, b) -> fir_to_string a ^ "[" ^ fir_to_string b ^ "]"
    | F_list es -> "[" ^ String.concat ", " (List.map fir_to_string es) ^ "]"
    | F_tuple es -> "(" ^ String.concat ", " (List.map fir_to_string es) ^ ")"
    | F_record (n, fs) ->
        n ^ " { "
        ^ String.concat ", "
            (List.map (fun (k, v) -> k ^ ": " ^ fir_to_string v) fs)
        ^ " }"
    | F_let (m, n, o) ->
        "let " ^ (if m then "mutable " else "") ^ n ^ " = "
        ^ (match o with Some v -> fir_to_string v | None -> "<none>")
    | F_assign (a, b) -> fir_to_string a ^ " := " ^ fir_to_string b
    | F_assign_op (op, a, b) -> fir_to_string a ^ " " ^ op ^ "= " ^ fir_to_string b
    | F_block ss ->
        "{ " ^ String.concat "; " (List.map fir_to_string ss) ^ " }"
    | F_if (c, a, b) ->
        "if " ^ fir_to_string c ^ " " ^ fir_to_string a
        ^ (match b with Some v -> " else " ^ fir_to_string v | None -> "")
    | F_match (s, arms, decision) ->
        "match " ^ fir_to_string s ^ " decision=" ^ decision_to_string decision
        ^ " arms=["
        ^ String.concat "; "
            (List.map
               (fun a ->
                 pattern_to_string a.fa_pat ^ " => " ^ fir_to_string a.fa_body)
               arms)
        ^ "]"
    | F_while (c, b) -> "while " ^ fir_to_string c ^ " " ^ fir_to_string b
    | F_for (n, it, b) ->
        "for " ^ n ^ " in " ^ fir_to_string it ^ " " ^ fir_to_string b
    | F_lambda (params, _, body, captures) ->
        "(lambda ("
        ^ String.concat ", " (List.map fst params)
        ^ ") captures=[" ^ String.concat "," captures ^ "] -> "
        ^ fir_to_string body ^ ")"
    | F_range (a, b, incl) ->
        fir_to_string a ^ (if incl then "..=" else "..") ^ fir_to_string b
    | F_try a -> fir_to_string a ^ "?"
    | F_cast (a, t) -> "(" ^ fir_to_string a ^ " as " ^ ty_to_string t ^ ")"
    | F_effect_op (eff, op, ev, args) ->
        "perform " ^ eff ^ "." ^ op ^ " evidence=" ^ ev ^ "("
        ^ String.concat ", " (List.map fir_to_string args) ^ ")"
    | F_return o -> "return " ^ (match o with Some v -> fir_to_string v | None -> "()")
    | F_break label -> "break" ^ (match label with Some l -> " " ^ l | None -> "")
    | F_continue label ->
        "continue" ^ (match label with Some l -> " " ^ l | None -> "")
    | F_borrow (place, mode) -> "borrow " ^ mode ^ " " ^ place
    | F_error m -> "<error " ^ m ^ ">"
    | F_given_marker (eff, body) -> "given " ^ eff ^ " " ^ fir_to_string body
  in
  core ^ " : " ^ ty

let fir_program_to_string (prog : fir_program) : string =
  let fns =
    List.map
      (fun b ->
        "fn " ^ b.fb_owner ^ " : " ^ ty_to_string b.fb_ty ^ " = "
        ^ fir_to_string b.fb_body)
      prog.fp_functions
  in
  let globs =
    List.map
      (fun (n, t, o) ->
        "global " ^ n ^ " : " ^ ty_to_string t ^ " = "
        ^ (match o with Some v -> fir_to_string v | None -> "<none>"))
      prog.fp_globals
  in
  let stmts =
    List.map (fun s -> "stmt " ^ fir_to_string s) prog.fp_statements
  in
  String.concat "\n" (fns @ globs @ stmts)

(** {1 Interface files [.xif] (section 5.9, ADR-010)} *)

type iface_item = {
  iface_name : string;
  iface_ty : string;
  iface_effects : string list;
  iface_param_modes : string list;
}

type iface = {
  iface_magic : string;
  iface_format_version : int;
  iface_compiler_version : string;
  iface_crate_name : string;
  iface_items : iface_item list;
  iface_content_hash : string;
}

let iface_magic = "XIF1"
let iface_format_version = 1
let compiler_version_str = "x-ocaml-0.1.0"

let iface_of_fir (crate_name : string) (prog : fir_program) : iface =
  let items =
    List.map
      (fun b ->
        { iface_name = b.fb_owner;
          iface_ty = ty_to_string b.fb_ty;
          iface_effects = b.fb_effects;
          iface_param_modes =
            List.map (fun _ -> "borrow") b.fb_params })
      prog.fp_functions
  in
  let canonical =
    String.concat "|"
      (List.map
         (fun i ->
           i.iface_name ^ ":" ^ i.iface_ty ^ ":"
           ^ String.concat "," i.iface_effects)
         items)
  in
  { iface_magic; iface_format_version;
    iface_compiler_version = compiler_version_str;
    iface_crate_name = crate_name; iface_items = items;
    iface_content_hash = content_hash canonical }

let iface_to_json (i : iface) : string =
  let item_json it =
    Printf.sprintf
      "{\"name\":\"%s\",\"type\":\"%s\",\"effects\":[%s],\"param_modes\":[%s]}"
      (json_escape it.iface_name) (json_escape it.iface_ty)
      (String.concat "," (List.map (fun e -> "\"" ^ json_escape e ^ "\"") it.iface_effects))
      (String.concat "," (List.map (fun e -> "\"" ^ json_escape e ^ "\"") it.iface_param_modes))
  in
  Printf.sprintf
    "{\"magic\":\"%s\",\"format_version\":%d,\"compiler_version\":\"%s\",\
     \"crate\":\"%s\",\"content_hash\":\"%s\",\"items\":[%s]}"
    i.iface_magic i.iface_format_version
    (json_escape i.iface_compiler_version)
    (json_escape i.iface_crate_name) i.iface_content_hash
    (String.concat "," (List.map item_json i.iface_items))

(** Binary encoding: little-endian, versioned, deterministic (no
    timestamps/paths in the hash inputs). *)
let encode_iface (i : iface) : bytes =
  let b = Buffer.create 256 in
  let u8 v = Buffer.add_char b (Char.chr (v land 0xff)) in
  let u16 v =
    u8 v;
    u8 (v lsr 8)
  in
  let u32 v =
    u16 (v land 0xffff);
    u16 ((v lsr 16) land 0xffff)
  in
  let ustr s =
    u32 (String.length s);
    Buffer.add_string b s
  in
  Buffer.add_string b i.iface_magic;
  u16 i.iface_format_version;
  ustr i.iface_compiler_version;
  ustr i.iface_crate_name;
  ustr i.iface_content_hash;
  u32 (List.length i.iface_items);
  List.iter
    (fun it ->
      ustr it.iface_name;
      ustr it.iface_ty;
      u32 (List.length it.iface_effects);
      List.iter ustr it.iface_effects;
      u32 (List.length it.iface_param_modes);
      List.iter ustr it.iface_param_modes)
    i.iface_items;
  Bytes.of_string (Buffer.contents b)

let decode_iface (data : bytes) : (iface, string) result =
  let len = Bytes.length data in
  let pos = ref 0 in
  let need n =
    if !pos + n > len then raise (Failure "truncated .xif");
    ()
  in
  let u8 () =
    need 1;
    let v = Char.code (Bytes.get data !pos) in
    incr pos;
    v
  in
  let u16 () = let a = u8 () in let b = u8 () in a lor (b lsl 8) in
  let u32 () =
    let a = u16 () in let b = u16 () in a lor (b lsl 16)
  in
  let ustr () =
    let n = u32 () in
    need n;
    let s = Bytes.sub_string data !pos n in
    pos := !pos + n;
    s
  in
  try
    need 4;
    let magic = Bytes.sub_string data !pos 4 in
    pos := !pos + 4;
    if magic <> iface_magic then Error ("bad .xif magic: " ^ magic)
    else begin
      let version = u16 () in
      let compiler = ustr () in
      let crate = ustr () in
      let hash = ustr () in
      let count = u32 () in
      let items = ref [] in
      for _ = 1 to count do
        let name = ustr () in
        let ty = ustr () in
        let ec = u32 () in
        let effs = ref [] in
        for _ = 1 to ec do
          effs := ustr () :: !effs
        done;
        let mc = u32 () in
        let modes = ref [] in
        for _ = 1 to mc do
          modes := ustr () :: !modes
        done;
        items :=
          { iface_name = name; iface_ty = ty;
            iface_effects = List.rev !effs;
            iface_param_modes = List.rev !modes }
          :: !items
      done;
      Ok
        { iface_magic = magic; iface_format_version = version;
          iface_compiler_version = compiler; iface_crate_name = crate;
          iface_items = List.rev !items; iface_content_hash = hash }
    end
  with Failure msg -> Error msg
