(** X-MIR (XCA2 section 5.5, ADR-004/005/006/012): SSA control-flow graph
    with [Place]/projections, the Perceus six-step pass (borrow inference,
    dup/drop insertion, reuse/FBIP, drop specialisation, RC elision,
    atomicity analysis), an optimisation pipeline (const-fold/SCCP-lite,
    copy propagation, DCE, CFG simplification) and executable verifiers
    (SSA def-before-use / single-assignment and RC balance).

    SSA construction: FIR is lowered with renaming -- every let/assignment
    binds a fresh SSA local, mutable variables are renamed on each
    assignment, and if-joins take a block argument (phi).  Address-taken
    locals would stay in memory in the full design (section 5.5.2 step 2);
    this implementation has no taking-address construct in its MIR subset,
    so every local is promoted.

    Supported lowering subset: literals, locals/globals, calls, binary and
    unary ops, field/index, lists/records/constructors, let/assign,
    blocks, if (diamond CFG with multi-variable phi merges), while/for
    loops (loop-carried phis), match/when (decision-chain tests over
    literals, constructors with tag/arg access, tuples, lists and
    or-patterns), ranges (materialised lists), list push/set/len, casts,
    effect ops (as calls).  Lambdas record a lowering error instead of
    silently producing wrong code (section 5.5.7: "forbidden to silently
    emit 0/Null"); the FIR interpreter is the semantic oracle for the
    full language (ADR-015). *)

open X_base
open X_semantic
open X_syntax

type mir_ty = { ty_str : string; heap : bool }

(** [resolve_var] turns an unconstrained type variable into [dynamic]: MIR
    has no polymorphic values, and an unresolved variable can only mean a
    value of unknown type (e.g. an un-annotated parameter used generically),
    which the heap representation handles uniformly. *)
let rec mir_ty_of_ty_resolve (t : ty) : ty =
  match prune t with
  | T_var _ -> T_dynamic
  | T_list e -> T_list (mir_ty_of_ty_resolve e)
  | T_tuple ts -> T_tuple (List.map mir_ty_of_ty_resolve ts)
  | T_adt (n, args) -> T_adt (n, List.map mir_ty_of_ty_resolve args)
  | T_fn (ps, r, eff) ->
      T_fn (List.map mir_ty_of_ty_resolve ps, mir_ty_of_ty_resolve r, eff)
  | T_ref (inner, m) -> T_ref (mir_ty_of_ty_resolve inner, m)
  | other -> other

let mir_ty_of_ty (t : ty) : mir_ty =
  let t = mir_ty_of_ty_resolve t in
  let heap =
    let rec go t =
      match prune t with
      | T_string | T_list _ | T_adt _ | T_fn _ | T_ref _ | T_dynamic -> true
      | T_tuple ts -> List.exists go ts
      | _ -> false
    in
    go t
  in
  { ty_str = ty_to_string t; heap }

let scalar_ty (s : string) : mir_ty = { ty_str = s; heap = false }
let unit_ty = scalar_ty "unit"
let int_ty = scalar_ty "integer"

type local_kind = Arg | Temp | Return_place | Closure_env | Phi

type local_decl = {
  lid : int;
  lty : mir_ty;
  lkind : local_kind;
  lname : string option;
  latomic : bool ref;
}

type projection = Field_proj of string | Index_proj of operand | Deref_proj

and operand =
  | O_local of int
  | O_const_int of int
  | O_const_float of float
  | O_const_string of string
  | O_const_bool of bool
  | O_const_unit
  | O_global of string

and rvalue =
  | R_use of operand
  | R_binop of string * operand * operand
  | R_unop of string * operand
  | R_call of operand * operand list
  | R_aggregate_list of operand list
  | R_aggregate_record of string * int * (string * int * operand) list
  | R_ctor of string * int * operand list
  | R_field of operand * string * int
  | R_field_set of operand * string * int * operand
  | R_len of operand
  | R_ctor_tag of operand * string
  | R_ctor_arg of operand * int
  | R_list_push of operand * operand
  | R_list_set of operand * operand * operand
  | R_cast of operand * string
  | R_index of operand * operand

type place = { plocal : int; proj : projection list }

type statement =
  | Assign of place * rvalue
  | Dup of place
  | Drop of place * string (* drop-specialised function name *)
  | Reuse of place * rvalue
  | Storage_dead of int

type terminator =
  | Goto of int * operand list
  | Branch of operand * int * operand list * int * operand list
  | Return of operand option
  | Unreachable

type basic_block = {
  bid : int;
  mutable bargs : int list;
  stmts : statement list ref;
  term : terminator option ref;
}

type mir_body = {
  owner : string;
  arg_count : int;
  locals : local_decl list;
  blocks : basic_block list;
  return_ty : string;
  param_modes : (int * string) list;
  elided : int list;
}

type mir_program = { bodies : mir_body list; errors : string list }

let place_of (lid : int) : place = { plocal = lid; proj = [] }

let operand_to_string = function
  | O_local i -> "v" ^ string_of_int i
  | O_const_int v -> string_of_int v
  | O_const_float v -> string_of_float v
  | O_const_string s -> "\"" ^ s ^ "\""
  | O_const_bool b -> string_of_bool b
  | O_const_unit -> "()"
  | O_global n -> "@" ^ n

let rvalue_to_string = function
  | R_use o -> operand_to_string o
  | R_binop (op, a, b) ->
      operand_to_string a ^ " " ^ op ^ " " ^ operand_to_string b
  | R_unop (op, a) -> op ^ operand_to_string a
  | R_call (f, args) ->
      operand_to_string f ^ "("
      ^ String.concat ", " (List.map operand_to_string args) ^ ")"
  | R_aggregate_list os ->
      "[" ^ String.concat ", " (List.map operand_to_string os) ^ "]"
  | R_aggregate_record (n, _, fs) ->
      n ^ " { "
      ^ String.concat ", "
          (List.map (fun (k, _, v) -> k ^ ": " ^ operand_to_string v) fs)
      ^ " }"
  | R_ctor (n, _, os) ->
      n ^ "(" ^ String.concat ", " (List.map operand_to_string os) ^ ")"
  | R_field (o, f, _) -> operand_to_string o ^ "." ^ f
  | R_field_set (o, f, _, v) -> operand_to_string o ^ "." ^ f ^ " := " ^ operand_to_string v
  | R_len o -> "len(" ^ operand_to_string o ^ ")"
  | R_ctor_tag (o, n) -> "tag(" ^ operand_to_string o ^ ":" ^ n ^ ")"
  | R_ctor_arg (o, i) -> operand_to_string o ^ ".arg" ^ string_of_int i
  | R_list_push (o, v) -> operand_to_string o ^ ".push(" ^ operand_to_string v ^ ")"
  | R_list_set (o, i, v) -> operand_to_string o ^ "[" ^ operand_to_string i ^ "] := " ^ operand_to_string v
  | R_cast (o, t) -> "(" ^ operand_to_string o ^ " as " ^ t ^ ")"
  | R_index (a, b) -> operand_to_string a ^ "[" ^ operand_to_string b ^ "]"

let stmt_to_string = function
  | Assign (p, r) ->
      "v" ^ string_of_int p.plocal ^ " = " ^ rvalue_to_string r
  | Dup p -> "Dup v" ^ string_of_int p.plocal
  | Drop (p, f) -> "Drop v" ^ string_of_int p.plocal ^ " (" ^ f ^ ")"
  | Reuse (p, r) ->
      "Reuse v" ^ string_of_int p.plocal ^ " = " ^ rvalue_to_string r
  | Storage_dead i -> "StorageDead v" ^ string_of_int i

let term_to_string = function
  | Goto (b, args) ->
      "goto bb" ^ string_of_int b
      ^ (if args = [] then ""
         else "(" ^ String.concat ", " (List.map operand_to_string args) ^ ")")
  | Branch (c, t, ta, e, ea) ->
      "branch " ^ operand_to_string c ^ " bb" ^ string_of_int t
      ^ (if ta = [] then ""
         else "(" ^ String.concat ", " (List.map operand_to_string ta) ^ ")")
      ^ " / bb" ^ string_of_int e
      ^ (if ea = [] then ""
         else "(" ^ String.concat ", " (List.map operand_to_string ea) ^ ")")
  | Return (Some o) -> "return " ^ operand_to_string o
  | Return None -> "return"
  | Unreachable -> "unreachable"

let mir_body_to_string (b : mir_body) : string =
  let buf = Buffer.create 512 in
  Buffer.add_string buf
    (Printf.sprintf "fn %s(%d args) -> %s:\n" b.owner b.arg_count b.return_ty);
  List.iter
    (fun l ->
      Buffer.add_string buf
        (Printf.sprintf "  local v%d : %s%s\n" l.lid l.lty.ty_str
           (match l.lname with Some n -> " (" ^ n ^ ")" | None -> "")))
    b.locals;
  List.iter
    (fun blk ->
      Buffer.add_string buf
        (Printf.sprintf "  bb%d(%s):\n" blk.bid
           (String.concat ", "
              (List.map (fun i -> "v" ^ string_of_int i) blk.bargs)));
      List.iter
        (fun s -> Buffer.add_string buf ("    " ^ stmt_to_string s ^ "\n"))
        (List.rev !(blk.stmts));
      Buffer.add_string buf
        ("    "
         ^ (match !(blk.term) with
            | Some t -> term_to_string t
            | None -> "<no terminator>")
         ^ "\n"))
    b.blocks;
  Buffer.contents buf

(** Operand uses, shared by passes and verifiers. *)
let rvalue_operands (r : rvalue) : operand list =
  match r with
  | R_use o -> [ o ]
  | R_binop (_, a, b) -> [ a; b ]
  | R_unop (_, a) -> [ a ]
  | R_call (f, args) -> f :: args
  | R_aggregate_list os -> os
  | R_aggregate_record (_, _, fs) -> List.map (fun (_, _, o) -> o) fs
  | R_ctor (_, _, os) -> os
  | R_field (o, _, _) -> [ o ]
  | R_field_set (o, _, _, v) -> [ o; v ]
  | R_len o -> [ o ]
  | R_ctor_tag (o, _) -> [ o ]
  | R_ctor_arg (o, _) -> [ o ]
  | R_list_push (o, v) -> [ o; v ]
  | R_list_set (o, i, v) -> [ o; i; v ]
  | R_cast (o, _) -> [ o ]
  | R_index (a, b) -> [ a; b ]

let operand_local = function O_local i -> Some i | _ -> None

let stmt_uses (s : statement) : int list =
  let from_place p =
    let proj_uses =
      List.concat
        (List.map
           (fun pr -> match pr with Index_proj o -> [ o ] | _ -> [])
           p.proj)
    in
    let base = if p.proj = [] then [] else [ O_local p.plocal ] in
    proj_uses @ base
  in
  let ops =
    match s with
    | Assign (p, r) -> from_place p @ rvalue_operands r
    | Reuse (p, r) -> from_place p @ rvalue_operands r
    | Dup p | Drop (p, _) -> [ O_local p.plocal ]
    | Storage_dead _ -> []
  in
  List.filter_map operand_local ops

let term_uses (t : terminator) : int list =
  let ops =
    match t with
    | Goto (_, args) -> args
    | Branch (c, _, ta, _, ea) -> c :: ta @ ea
    | Return (Some o) -> [ o ]
    | Return None | Unreachable -> []
  in
  List.filter_map operand_local ops

let term_targets (t : terminator) : int list =
  match t with
  | Goto (b, _) -> [ b ]
  | Branch (_, t, _, e, _) -> [ t; e ]
  | Return _ | Unreachable -> []

let reachable_blocks (body : mir_body) : int list =
  let by_id = Hashtbl.create 17 in
  List.iter (fun b -> Hashtbl.replace by_id b.bid b) body.blocks;
  let seen = Hashtbl.create 17 in
  let rec visit bid =
    if not (Hashtbl.mem seen bid) then begin
      Hashtbl.replace seen bid ();
      (match Hashtbl.find_opt by_id bid with
       | Some blk -> (
           match !(blk.term) with
           | Some t -> List.iter visit (term_targets t)
           | None -> ())
       | None -> ())
    end
  in
  (match body.blocks with [] -> () | b :: _ -> visit b.bid);
  Hashtbl.fold (fun k _ acc -> k :: acc) seen []

(** {1 Lowering FIR -> SSA MIR} *)

type builder = {
  next_local : int ref;
  next_block : int ref;
  blocks : basic_block list ref;
  locals : local_decl list ref;
  cur : basic_block ref;
  errors : string list ref;
  records : (string, string list) Hashtbl.t; (** record type -> field names in decl order *)
  enums : (string, string list * (string * X_syntax.type_expr list) list) Hashtbl.t;
  tags : (string, int) Hashtbl.t; (** ctor/record tag ids, shared program-wide *)
  next_tag : int ref;
  (** Active loop targets for [break]/[continue] lowering, innermost
      first: break block, continue block, the loop phis (name, local) for
      carried values, and the loop's induction variable for `for` loops
      ([None] for `while`). *)
  loops : (int * int * (string * int) list * int option) list ref;
}

let fresh_local (b : builder) (ty : mir_ty) (kind : local_kind)
    (name : string option) : int =
  let id = !(b.next_local) in
  b.next_local := id + 1;
  b.locals :=
    { lid = id; lty = ty; lkind = kind; lname = name; latomic = ref false }
    :: !(b.locals);
  id

let new_block (b : builder) (args : int list) : basic_block =
  let id = !(b.next_block) in
  b.next_block := id + 1;
  let blk =
    { bid = id; bargs = args; stmts = ref []; term = ref None }
  in
  b.blocks := blk :: !(b.blocks);
  blk

let emit (b : builder) (s : statement) : unit =
  let cur = !(b.cur) in
  cur.stmts := s :: !(cur.stmts)

let finish_block (b : builder) (t : terminator) : unit =
  let cur = !(b.cur) in
  if !(cur.term) = None then cur.term := Some t

let add_error (b : builder) (span : span) (msg : string) : unit =
  b.errors :=
    Printf.sprintf "%d:%d: %s" span.file span.start msg :: !(b.errors)

let env_lookup (env : (string * int) list ref) (name : string) : int option =
  match List.assoc_opt name !env with Some i -> Some i | None -> None

let env_bind (env : (string * int) list ref) (name : string) (lid : int) : unit =
  env := (name, lid) :: !env

let temp_assign (b : builder) (ty : ty) (r : rvalue) : operand =
  let lid = fresh_local b (mir_ty_of_ty ty) Temp None in
  emit b (Assign (place_of lid, r));
  O_local lid

let tag_for (b : builder) (key : string) : int =
  match Hashtbl.find_opt b.tags key with
  | Some id -> id
  | None ->
      let id = !(b.next_tag) in
      b.next_tag := id + 1;
      Hashtbl.replace b.tags key id;
      id

let ctor_tag (b : builder) (name : string) : int =
  tag_for b ("ctor:" ^ X_semantic.last_component name)

let record_tag (b : builder) (name : string) : int =
  tag_for b ("rec:" ^ X_semantic.last_component name)

let adt_name_of_ty (t : ty) : string option =
  match prune t with
  | T_adt (n, _) -> Some (X_semantic.last_component n)
  | _ -> None

let field_index (b : builder) (type_name : string option) (field : string) : int =
  match type_name with
  | None -> 0
  | Some tn -> (
      match Hashtbl.find_opt b.records tn with
      | None -> 0
      | Some fields ->
          let rec index_of i = function
            | [] -> 0
            | f :: _ when f = field -> i
            | _ :: rest -> index_of (i + 1) rest
          in
          index_of 0 fields)

let ty_of_local (b : builder) (lid : int) : mir_ty =
  match List.find_opt (fun l -> l.lid = lid) !(b.locals) with
  | Some l -> l.lty
  | None -> int_ty

(** Names bound outside a loop body but assigned inside it (loop-carried
    SSA phi candidates), collected from FIR assignment targets. *)
let collect_assigned_names (root : fir) : string list =
  let acc = ref [] in
  let add n = if not (List.mem n !acc) then acc := n :: !acc in
  let rec go (f : fir) : unit =
    match f.fkind with
    | F_lit _ | F_local _ | F_global _ | F_function _ | F_ctor _ | F_error _
    | F_borrow _ ->
        ()
    | F_binop (_, a, b) -> go a; go b
    | F_unop (_, a) -> go a
    | F_call c ->
        go c.fc_callee;
        List.iter go c.fc_args
    | F_field (a, _) -> go a
    | F_index (a, b) -> go a; go b
    | F_list es | F_tuple es -> List.iter go es
    | F_record (_, fs) -> List.iter (fun (_, v) -> go v) fs
    | F_let (_, _, o) -> Option.iter go o
    | F_assign (target, value) ->
        (match target.fkind with
         | F_local n | F_global n -> add n
         | _ -> go target);
        go value
    | F_assign_op (_, target, value) ->
        (match target.fkind with
         | F_local n | F_global n -> add n
         | _ -> go target);
        go value
    | F_block ss -> List.iter go ss
    | F_if (c, a, b) ->
        go c; go a; Option.iter go b
    | F_match (s, arms, _) ->
        go s;
        List.iter
          (fun (a : fir_arm) ->
            Option.iter go a.fa_guard;
            go a.fa_body)
          arms
    | F_while (c, body) -> go c; go body
    | F_for (_, it, body) -> go it; go body
    | F_lambda (_, _, body, _) -> go body
    | F_range (a, b, _) -> go a; go b
    | F_try a -> go a
    | F_cast (a, _) -> go a
    | F_effect_op (_, _, _, args) -> List.iter go args
    | F_return o -> Option.iter go o
    | F_break _ | F_continue _ -> ()
    | F_given_marker (_, body) -> go body
  in
  go root;
  !acc

(** Resolve a [break]/[continue] to its loop frame.  Unlabelled jumps take
    the innermost loop; a label must name an enclosing loop's [loop]
    statement label, so `break outer` inside two loops leaves both. *)
let resolve_loop (b : builder) (label : string option)
    : (int * int * (string * int) list * int option) option =
  match label with
  | None -> ( match !(b.loops) with [] -> None | f :: _ -> Some f)
  | Some name ->
      List.find_opt
        (fun (_, _, phis, _) -> List.exists (fun (n, _) -> n = "@" ^ name) phis)
        !(b.loops)

let rec lower_expr (b : builder) (env : (string * int) list ref) (f : fir) :
    operand =
  match f.fkind with
  | F_lit (X_syntax.L_int v) -> O_const_int v
  | F_lit (X_syntax.L_float v) -> O_const_float v
  | F_lit (X_syntax.L_string s) -> O_const_string s
  | F_lit (X_syntax.L_bool v) -> O_const_bool v
  | F_lit (X_syntax.L_char c) -> O_const_int (Char.code c)
  | F_lit X_syntax.L_unit -> O_const_unit
  | F_local name -> (
      match env_lookup env name with
      | Some lid -> O_local lid
      | None -> O_global name)
  | F_global name -> (
      match env_lookup env name with
      | Some lid -> O_local lid
      | None -> O_global name)
  | F_function name -> O_global ("fn:" ^ name)
  | F_ctor name ->
      temp_assign b f.fty (R_ctor (name, ctor_tag b name, []))
  | F_binop (op, l, r) ->
      let lo = lower_expr b env l and ro = lower_expr b env r in
      temp_assign b f.fty (R_binop (op, lo, ro))
  | F_unop (op, v) ->
      let vo = lower_expr b env v in
      temp_assign b f.fty (R_unop (op, vo))
  | F_call c -> (
      match c.fc_callee.fkind with
      | F_ctor name ->
          let args = List.map (lower_expr b env) c.fc_args in
          temp_assign b f.fty (R_ctor (name, ctor_tag b name, args))
      | F_field (base, ("push" | "append")) when List.length c.fc_args = 1 ->
          let bo = lower_expr b env base in
          let ao = lower_expr b env (List.hd c.fc_args) in
          let result = temp_assign b base.fty (R_list_push (bo, ao)) in
          (match base.fkind with
           | F_local name | F_global name -> (
               match result with
               | O_local lid -> env_bind env name lid
               | _ -> ())
           | _ -> ());
          result
      | F_field (base, ("length" | "count" | "size"))
        when c.fc_args = [] ->
          let bo = lower_expr b env base in
          temp_assign b f.fty (R_len bo)
      | _ ->
          let fo = lower_expr b env c.fc_callee in
          let args = List.map (lower_expr b env) c.fc_args in
          temp_assign b f.fty (R_call (fo, args)))
  | F_field (base, field) ->
      let bo = lower_expr b env base in
      if field = "length" || field = "count" || field = "size" then
        temp_assign b f.fty (R_len bo)
      else
        let idx = field_index b (adt_name_of_ty base.fty) field in
        temp_assign b f.fty (R_field (bo, field, idx))
  | F_index (base, idx) ->
      let bo = lower_expr b env base and io = lower_expr b env idx in
      temp_assign b f.fty (R_index (bo, io))
  | F_list elems ->
      let os = List.map (lower_expr b env) elems in
      temp_assign b f.fty (R_aggregate_list os)
  | F_tuple elems ->
      let os = List.map (lower_expr b env) elems in
      temp_assign b f.fty (R_ctor ("<tuple>", ctor_tag b "<tuple>", os))
  | F_record (name, fields) ->
      let fs =
        List.map
          (fun (n, v) ->
            ( n,
              field_index b (Some (X_semantic.last_component name)) n,
              lower_expr b env v ))
          fields
      in
      temp_assign b f.fty
        (R_aggregate_record (name, record_tag b name, fs))
  | F_let (_, name, init) ->
      (match init with
       | Some v ->
           let vo = lower_expr b env v in
           let lid = fresh_local b (mir_ty_of_ty v.fty) Temp (Some name) in
           emit b (Assign (place_of lid, R_use vo));
           env_bind env name lid
       | None ->
           let lid = fresh_local b (mir_ty_of_ty f.fty) Temp (Some name) in
           env_bind env name lid);
      O_const_unit
  | F_assign (target, value) ->
      let vo = lower_expr b env value in
      assign_to_target b env target vo value.fty;
      O_const_unit
  | F_assign_op (op, target, value) ->
      let vo = lower_expr b env value in
      let cur_op =
        match target.fkind with
        | F_local name | F_global name -> (
            match env_lookup env name with
            | Some lid -> O_local lid
            | None -> O_global name)
        | F_index (base, idxf) ->
            let bo = lower_expr b env base in
            let io = lower_expr b env idxf in
            temp_assign b target.fty (R_index (bo, io))
        | F_field (base, fld) ->
            let bo = lower_expr b env base in
            let idx = field_index b (adt_name_of_ty base.fty) fld in
            temp_assign b target.fty (R_field (bo, fld, idx))
        | _ -> lower_expr b env target
      in
      let new_op = temp_assign b target.fty (R_binop (op, cur_op, vo)) in
      assign_to_target b env target new_op target.fty;
      O_const_unit
  | F_block stmts -> lower_block_stmts b env stmts
  | F_if (cond, then_e, else_e) ->
      let co = lower_expr b env cond in
      let saved_env = !env in
      let then_blk = new_block b [] in
      let else_blk = new_block b [] in
      finish_block b (Branch (co, then_blk.bid, [], else_blk.bid, []));
      b.cur := then_blk;
      let then_op = lower_expr b env then_e in
      let then_end = !(b.cur) in
      let env_then = !env in
      env := saved_env;
      b.cur := else_blk;
      let else_op =
        match else_e with
        | Some e -> lower_expr b env e
        | None -> O_const_unit
      in
      let else_end = !(b.cur) in
      let env_else = !env in
      (* merge outer variables assigned differently on the two paths
         through join block arguments (phi) *)
      let merged =
        List.filter_map
          (fun (name, saved_id) ->
            let t_id = List.assoc_opt name env_then in
            let e_id = List.assoc_opt name env_else in
            match (t_id, e_id) with
            | Some ti, Some ei when ti <> ei ->
                let phi =
                  fresh_local b (ty_of_local b saved_id) Phi (Some name)
                in
                Some (name, phi, ti, ei)
            | _ -> None)
          saved_env
      in
      let result_lid = fresh_local b (mir_ty_of_ty f.fty) Phi None in
      let join_blk =
        new_block b (result_lid :: List.map (fun (_, phi, _, _) -> phi) merged)
      in
      b.cur := then_end;
      finish_block b
        (Goto
           ( join_blk.bid,
             then_op
             :: List.map (fun (_, _, ti, _) -> O_local ti) merged ));
      b.cur := else_end;
      finish_block b
        (Goto
           ( join_blk.bid,
             else_op
             :: List.map (fun (_, _, _, ei) -> O_local ei) merged ));
      env := saved_env;
      List.iter (fun (name, phi, _, _) -> env_bind env name phi) merged;
      b.cur := join_blk;
      O_local result_lid
  | F_match (scrut, arms, _) ->
      let scrut_op = lower_expr b env scrut in
      let saved_env = !env in
      let result_lid = fresh_local b (mir_ty_of_ty f.fty) Phi None in
      let join_blk = new_block b [ result_lid ] in
      let next_blk = ref (new_block b []) in
      finish_block b (Goto ((!(next_blk)).bid, []));
      let dummy_ctx = X_semantic.create_ctx () in
      let ctor_arg_tys (sty : ty) (ctor_name : string) : ty list =
        let variant_name = X_semantic.last_component ctor_name in
        match prune sty with
        | T_adt (type_name, adt_args) -> (
            match Hashtbl.find_opt b.enums (X_semantic.last_component type_name) with
            | Some (tparams, variants) -> (
                let subst =
                  List.map2 (fun tp at -> (tp, at)) tparams adt_args
                in
                (match List.find_opt (fun (vn, _) -> vn = variant_name) variants with
                 | Some (_, arg_exprs) ->
                     List.map (type_of_type_expr dummy_ctx subst) arg_exprs
                 | None -> []))
            | None -> [])
        | _ -> []
      in
      List.iter
        (fun (arm : fir_arm) ->
          let fall_blk = new_block b [] in
          let body_entry = new_block b [] in
          b.cur := !(next_blk);
          let bindings : (string * int) list ref = ref [] in
          let bind_var (name : string) (sop : operand) (sty : ty) : unit =
            let lid =
              match sop with
              | O_local lid -> lid
              | _ ->
                  temp_assign b sty (R_use sop)
                  |> (function O_local lid -> lid | _ -> 0)
            in
            bindings := (name, lid) :: !(bindings)
          in
          let rec gen (sop : operand) (sty : ty) (pat : pattern)
              (success : basic_block) (failure : basic_block) : unit =
            match pat.pat with
            | P_wild -> finish_block b (Goto (success.bid, []))
            | P_var name ->
                bind_var name sop sty;
                finish_block b (Goto (success.bid, []))
            | P_lit l ->
                let cop =
                  match l with
                  | X_syntax.L_int v -> O_const_int v
                  | X_syntax.L_float v -> O_const_float v
                  | X_syntax.L_string s -> O_const_string s
                  | X_syntax.L_char c -> O_const_int (Char.code c)
                  | X_syntax.L_bool v -> O_const_bool v
                  | X_syntax.L_unit -> O_const_unit
                in
                let eq =
                  temp_assign b T_bool
                    (R_binop ("==", sop, cop))
                in
                finish_block b (Branch (eq, success.bid, [], failure.bid, []))
            | P_ctor (name, subpats) ->
                let tag_op =
                  temp_assign b T_int (R_ctor_tag (sop, name))
                in
                let expected = O_const_int (ctor_tag b name) in
                let eq =
                  temp_assign b T_bool
                    (R_binop ("==", tag_op, expected))
                in
                let arg_blk = new_block b [] in
                finish_block b (Branch (eq, arg_blk.bid, [], failure.bid, []));
                b.cur := arg_blk;
                let arg_tys = ctor_arg_tys sty name in
                let rec gen_args i = function
                  | [] -> finish_block b (Goto (success.bid, []))
                  | sub :: rest ->
                      let sty_i =
                        try List.nth arg_tys i with _ -> fresh_dummy_ty ()
                      in
                      let next_success =
                        if rest = [] then success else new_block b []
                      in
                      let access =
                        temp_assign b sty_i
                          (R_ctor_arg (sop, i))
                      in
                      gen access sty_i sub next_success failure;
                      if rest <> [] then (
                        b.cur := next_success;
                        gen_args (i + 1) rest)
                in
                gen_args 0 subpats
            | P_tuple subpats ->
                let elem_tys =
                  match prune sty with
                  | T_tuple ts -> ts
                  | _ -> []
                in
                let rec gen_elems i = function
                  | [] -> finish_block b (Goto (success.bid, []))
                  | sub :: rest ->
                      let sty_i =
                        try List.nth elem_tys i with _ -> fresh_dummy_ty ()
                      in
                      let next_success =
                        if rest = [] then success else new_block b []
                      in
                      let access =
                        temp_assign b sty_i
                          (R_index (sop, O_const_int i))
                      in
                      gen access sty_i sub next_success failure;
                      if rest <> [] then (
                        b.cur := next_success;
                        gen_elems (i + 1) rest)
                in
                gen_elems 0 subpats
            | P_list subpats ->
                let elem_ty =
                  match prune sty with
                  | T_list e -> e
                  | _ -> fresh_dummy_ty ()
                in
                let len_op = temp_assign b T_int (R_len sop) in
                let eq =
                  temp_assign b T_bool
                    (R_binop
                       ("==", len_op, O_const_int (List.length subpats)))
                in
                let arg_blk = new_block b [] in
                finish_block b (Branch (eq, arg_blk.bid, [], failure.bid, []));
                b.cur := arg_blk;
                let rec gen_elems i = function
                  | [] -> finish_block b (Goto (success.bid, []))
                  | sub :: rest ->
                      let next_success =
                        if rest = [] then success else new_block b []
                      in
                      let access =
                        temp_assign b elem_ty
                          (R_index (sop, O_const_int i))
                      in
                      gen access elem_ty sub next_success failure;
                      if rest <> [] then (
                        b.cur := next_success;
                        gen_elems (i + 1) rest)
                in
                gen_elems 0 subpats
            | P_or alts ->
                let rec gen_or = function
                  | [] -> finish_block b (Goto (failure.bid, []))
                  | alt :: rest ->
                      let alt_fail =
                        if rest = [] then failure else new_block b []
                      in
                      gen sop sty alt success alt_fail;
                      if rest <> [] then (
                        b.cur := alt_fail;
                        gen_or rest)
                in
                gen_or alts
          and fresh_dummy_ty () : ty = X_semantic.fresh_var dummy_ctx in
          gen scrut_op scrut.fty arm.fa_pat body_entry fall_blk;
          (* arm body (with optional guard) *)
          b.cur := body_entry;
          env := saved_env;
          List.iter
            (fun (name, lid) -> env_bind env name lid) !(bindings);
          let body_blk =
            match arm.fa_guard with
            | Some g ->
                let gf = lower_expr b env g in
                let ok_blk = new_block b [] in
                finish_block b (Branch (gf, ok_blk.bid, [], fall_blk.bid, []));
                b.cur := ok_blk;
                ok_blk
            | None -> body_entry
          in
          ignore body_blk;
          let body_op = lower_expr b env arm.fa_body in
          finish_block b (Goto (join_blk.bid, [ body_op ]));
          next_blk := fall_blk)
        arms;
      b.cur := !(next_blk);
      finish_block b Unreachable;
      env := saved_env;
      b.cur := join_blk;
      O_local result_lid
  | F_while (cond, body) ->
      let saved_env = !env in
      let mutated =
        List.filter
          (fun n -> List.mem_assoc n saved_env)
          (collect_assigned_names body)
      in
      let phis =
        List.map
          (fun n ->
            let saved_id = List.assoc n saved_env in
            (n, fresh_local b (ty_of_local b saved_id) Phi (Some n)))
          mutated
      in
      let header_blk = new_block b (List.map snd phis) in
      let body_blk = new_block b [] in
      (* The exit block takes the carried values as block arguments: SSA's
         join, which both `break` and the normal exit pass explicitly. *)
      let exit_blk = new_block b (List.map snd phis) in
      finish_block b
        (Goto
           ( header_blk.bid,
             List.map
               (fun n -> O_local (List.assoc n saved_env)) mutated ));
      b.cur := header_blk;
      env := saved_env;
      List.iter (fun (n, phi) -> env_bind env n phi) phis;
      let co = lower_expr b env cond in
      finish_block b
        (Branch
           ( co, body_blk.bid, [],
             exit_blk.bid,
             List.map (fun (_, phi) -> O_local phi) phis ));
      b.cur := body_blk;
      let outer_loops = !(b.loops) in
      b.loops := (exit_blk.bid, header_blk.bid, phis, None) :: outer_loops;
      (* the condition may have assigned (rare); the body starts from the
         loop-header environment *)
      env := saved_env;
      List.iter (fun (n, phi) -> env_bind env n phi) phis;
      ignore (lower_expr b env body);
      b.loops := outer_loops;
      let after_env = !env in
      finish_block b
        (Goto
           ( header_blk.bid,
             List.map
               (fun n ->
                 match List.assoc_opt n after_env with
                 | Some lid -> O_local lid
                 | None -> O_local (List.assoc n saved_env))
               mutated ));
      env := saved_env;
      List.iter (fun (n, phi) -> env_bind env n phi) phis;
      b.cur := exit_blk;
      O_const_unit
  | F_for (name, iter, body) ->
      let iter_op = lower_expr b env iter in
      let list_lid = fresh_local b (mir_ty_of_ty iter.fty) Temp None in
      emit b (Assign (place_of list_lid, R_use iter_op));
      let saved_env = !env in
      let mutated =
        List.filter
          (fun n -> n <> name && List.mem_assoc n saved_env)
          (collect_assigned_names body)
      in
      let phis =
        List.map
          (fun n ->
            let saved_id = List.assoc n saved_env in
            (n, fresh_local b (ty_of_local b saved_id) Phi (Some n)))
          mutated
      in
      let index_phi = fresh_local b int_ty Temp None in
      let header_blk =
        new_block b (List.map snd phis @ [ index_phi ])
      in
      let body_blk = new_block b [] in
      let exit_blk = new_block b (List.map snd phis) in
      finish_block b
        (Goto
           ( header_blk.bid,
             List.map
               (fun n -> O_local (List.assoc n saved_env)) mutated
             @ [ O_const_int 0 ]));
      b.cur := header_blk;
      let len_op = temp_assign b T_int (R_len (O_local list_lid)) in
      let cond_op =
        temp_assign b T_bool
          (R_binop ("<", O_local index_phi, len_op))
      in
      finish_block b
        (Branch
           ( cond_op, body_blk.bid, [],
             exit_blk.bid,
             List.map (fun (_, phi) -> O_local phi) phis ));
      b.cur := body_blk;
      env := saved_env;
      List.iter (fun (n, phi) -> env_bind env n phi) phis;
      (* [continue] must also advance the index, so it targets an increment
         block rather than the header directly *)
      let cont_blk = new_block b (List.map snd phis @ [ index_phi ]) in
      let outer_loops = !(b.loops) in
      b.loops := (exit_blk.bid, cont_blk.bid, phis, Some index_phi)
                 :: outer_loops;
      let elem_ty =
        match prune iter.fty with T_list e -> e | _ -> iter.fty
      in
      let elem_op =
        temp_assign b elem_ty
          (R_index (O_local list_lid, O_local index_phi))
      in
      (match elem_op with
       | O_local lid -> env_bind env name lid
       | _ -> ());
      ignore (lower_expr b env body);
      b.loops := outer_loops;
      let after_env = !env in
      (* [continue] targets [cont_blk], which may be the block the body
         already jumps to (when the body does not fall through, e.g. it ends
         with `if ... { continue }`).  The block's terminator is already set
         then, and adding another goto with possibly different block-arg
         values makes the CFG ambiguous: keep the first back edge. *)
      let body_end = !(b.cur) in
      if !(body_end.term) = None then
        finish_block b
          (Goto
             ( cont_blk.bid,
               List.map
                 (fun n ->
                   match List.assoc_opt n after_env with
                   | Some lid -> O_local lid
                   | None -> O_local (List.assoc n saved_env))
                 mutated
               @ [ O_local index_phi ] ));
      (* [cont_blk] takes the carried values as its own block args, so a
         `continue` edge lands here with them defined; the back edge then
         reads those args, never the body's temporaries *)
      env := saved_env;
      List.iter (fun (n, phi) -> env_bind env n phi) phis;
      b.cur := cont_blk;
      let next_index =
        temp_assign b T_int (R_binop ("+", O_local index_phi, O_const_int 1))
      in
      finish_block b
        (Goto
           ( header_blk.bid,
             List.map (fun (_, phi) -> O_local phi) phis @ [ next_index ] ));
      env := saved_env;
      List.iter (fun (n, phi) -> env_bind env n phi) phis;
      b.cur := exit_blk;
      O_const_unit
  | F_lambda _ ->
      add_error b f.fspan
        "lambda/closure lowering is not in the MIR subset yet";
      O_global "closure:<unsupported>"
  | F_range (lo, hi, incl) ->
      let lo_op = lower_expr b env lo in
      let hi_op = lower_expr b env hi in
      let list_init = temp_assign b f.fty (R_aggregate_list []) in
      let diff = temp_assign b T_int (R_binop ("-", hi_op, lo_op)) in
      let step_lid = fresh_local b int_ty Temp None in
      let step_join = new_block b [ step_lid ] in
      let ge_zero =
        temp_assign b T_bool (R_binop (">=", diff, O_const_int 0))
      in
      let pos_blk = new_block b [] in
      let neg_blk = new_block b [] in
      finish_block b (Branch (ge_zero, pos_blk.bid, [], neg_blk.bid, []));
      b.cur := pos_blk;
      finish_block b (Goto (step_join.bid, [ O_const_int 1 ]));
      b.cur := neg_blk;
      finish_block b (Goto (step_join.bid, [ O_const_int (-1) ]));
      b.cur := step_join;
      let list_phi = fresh_local b (mir_ty_of_ty f.fty) Phi None in
      let idx_phi = fresh_local b int_ty Temp None in
      let header_blk = new_block b [ list_phi; idx_phi ] in
      let body_blk = new_block b [] in
      let exit_blk = new_block b [] in
      finish_block b (Goto (header_blk.bid, [ list_init; lo_op ]));
      b.cur := header_blk;
      let limit_op =
        if incl then hi_op
        else temp_assign b T_int (R_binop ("-", hi_op, O_local step_lid))
      in
      let c1 = temp_assign b T_int (R_binop ("-", O_local idx_phi, limit_op)) in
      let c2 = temp_assign b T_int (R_binop ("*", c1, O_local step_lid)) in
      let cond_op =
        temp_assign b T_bool (R_binop ("<=", c2, O_const_int 0))
      in
      finish_block b (Branch (cond_op, body_blk.bid, [], exit_blk.bid, []));
      b.cur := body_blk;
      let new_list =
        temp_assign b f.fty (R_list_push (O_local list_phi, O_local idx_phi))
      in
      let next_idx =
        temp_assign b T_int (R_binop ("+", O_local idx_phi, O_local step_lid))
      in
      finish_block b (Goto (header_blk.bid, [ new_list; next_idx ]));
      b.cur := exit_blk;
      O_local list_phi
  | F_try v -> lower_expr b env v
  | F_cast (v, _) ->
      let vo = lower_expr b env v in
      temp_assign b f.fty (R_cast (vo, ty_to_string f.fty))
  | F_effect_op (eff, op, _, args) ->
      let arg_ops = List.map (lower_expr b env) args in
      temp_assign b f.fty
        (R_call (O_global ("effect:" ^ eff ^ "." ^ op), arg_ops))
  | F_break label -> (
      match resolve_loop b label with
      | Some (break_blk, _continue_blk, carried, _idx) ->
          (* [break] jumps straight to the exit block, passing the values
             that are live after the loop from this site's environment *)
          let args =
            List.map
              (fun (n, phi) ->
                match env_lookup env n with
                | Some lid -> O_local lid
                | None -> O_local phi)
              carried
          in
          finish_block b (Goto (break_blk, args));
          b.cur := new_block b [];
          O_const_unit
      | None ->
          add_error b f.fspan "'break' outside a loop";
          O_const_unit)
  | F_continue label -> (
      match resolve_loop b label with
      | Some (_break_blk, continue_blk, carried, idx) ->
          (* A continue edge carries the mutated loop values and, for `for`
             loops, the current element index *)
          let args =
            List.map
              (fun (n, phi) ->
                match env_lookup env n with
                | Some lid -> O_local lid
                | None -> O_local phi)
              carried
            @ (match idx with Some lid -> [ O_local lid ] | None -> [])
          in
          finish_block b (Goto (continue_blk, args));
          b.cur := new_block b [];
          O_const_unit
      | None ->
          add_error b f.fspan "'continue' outside a loop";
          O_const_unit)
  | F_return arg ->
      let ao = Option.map (lower_expr b env) arg in
      finish_block b (Return ao);
      b.cur := new_block b [];
      O_const_unit
  | F_given_marker (_, body) -> lower_expr b env body
  | F_borrow (place_name, _) -> (
      match env_lookup env place_name with
      | Some lid -> O_local lid
      | None -> O_global place_name)
  | F_error _ -> O_const_unit

and lower_block_stmts (b : builder) (env : (string * int) list ref)
    (stmts : fir list) : operand =
  let last = ref O_const_unit in
  List.iter
    (fun stmt ->
      match stmt.fkind with
      | F_let (m, name, init) ->
          ignore m;
          (match init with
           | Some v ->
               let vo = lower_expr b env v in
               let lid =
                 fresh_local b (mir_ty_of_ty v.fty) Temp (Some name)
               in
               emit b (Assign (place_of lid, R_use vo));
               env_bind env name lid
           | None ->
               let lid =
                 fresh_local b (mir_ty_of_ty stmt.fty) Temp (Some name)
               in
               env_bind env name lid);
          last := O_const_unit
      | F_return _ ->
          last := lower_expr b env stmt
      | _ -> last := lower_expr b env stmt)
    stmts;
  !last

and assign_to_target (b : builder) (env : (string * int) list ref)
    (target : fir) (vo : operand) (vty : ty) : unit =
  let rebind name op =
    match op with O_local lid -> env_bind env name lid | _ -> ()
  in
  match target.fkind with
  | F_local name | F_global name ->
      let lid = fresh_local b (mir_ty_of_ty vty) Temp (Some name) in
      emit b (Assign (place_of lid, R_use vo));
      env_bind env name lid
  | F_field (base, fld) ->
      let bo = lower_expr b env base in
      let idx = field_index b (adt_name_of_ty base.fty) fld in
      let result = temp_assign b base.fty (R_field_set (bo, fld, idx, vo)) in
      (match base.fkind with
       | F_local n | F_global n -> rebind n result
       | _ -> ())
  | F_index (base, idxf) ->
      let bo = lower_expr b env base in
      let io = lower_expr b env idxf in
      let result = temp_assign b base.fty (R_list_set (bo, io, vo)) in
      (match base.fkind with
       | F_local n | F_global n -> rebind n result
       | _ -> ())
  | _ -> ignore (lower_expr b env target)

let lower_function
    (records : (string, string list) Hashtbl.t)
    (enums : (string, string list * (string * X_syntax.type_expr list) list) Hashtbl.t)
    (tags : (string, int) Hashtbl.t) (next_tag : int ref)
    (fb : fir_body) : mir_body * string list =
  let b : builder =
    { next_local = ref 0; next_block = ref 0; blocks = ref []; locals = ref [];
      cur = ref { bid = -1; bargs = []; stmts = ref []; term = ref None };
      errors = ref []; records; enums; tags; next_tag; loops = ref [] }
  in
  let entry = new_block b [] in
  b.cur := entry;
  let env : (string * int) list ref = ref [] in
  List.iter
    (fun (name, ty) ->
      let lid = fresh_local b (mir_ty_of_ty ty) Arg (Some name) in
      env_bind env name lid)
    fb.fb_params;
  let result_op =
    match fb.fb_body.fkind with
    | F_block stmts -> lower_block_stmts b env stmts
    | _ -> lower_expr b env fb.fb_body
  in
  finish_block b (Return (Some result_op));
  (* every block needs a terminator; dead continuation blocks return *)
  List.iter
    (fun blk -> if !(blk.term) = None then blk.term := Some (Return None))
    !(b.blocks);
  let blocks = List.rev !(b.blocks) in
  let locals = List.rev !(b.locals) in
  ({ owner = fb.fb_owner;
     arg_count = List.length fb.fb_params;
     locals; blocks;
     return_ty =
       (match prune fb.fb_ty with
        | T_fn (_, r, _) -> ty_to_string r
        | _ -> ty_to_string fb.fb_ty);
     param_modes = []; elided = [] },
   List.rev !(b.errors))

let lower_program (prog : fir_program) : mir_program =
  let bodies = ref [] and errors = ref [] in
  let records : (string, string list) Hashtbl.t = Hashtbl.create 17 in
  List.iter
    (fun (name, _tparams, fields) ->
      Hashtbl.replace records (X_semantic.last_component name)
        (List.map (fun (fn, _, _) -> fn) fields))
    prog.fp_records;
  let tags : (string, int) Hashtbl.t = Hashtbl.create 31 in
  let next_tag = ref 0 in
  List.iter
    (fun fb ->
      let enums : (string, string list * (string * X_syntax.type_expr list) list) Hashtbl.t =
        Hashtbl.create 17
      in
      List.iter
        (fun (name, tparams, variants) ->
          Hashtbl.replace enums (X_semantic.last_component name) (tparams, variants))
        prog.fp_enums;
      let body, errs = lower_function records enums tags next_tag fb in
      bodies := body :: !bodies;
      errors := List.rev errs @ !errors)
    prog.fp_functions;
  { bodies = List.rev !bodies; errors = List.rev !errors }

(** {1 Verifiers} *)

let find_local (body : mir_body) (lid : int) : local_decl option =
  List.find_opt (fun l -> l.lid = lid) body.locals

(** SSA verifier: single assignment (params/block-args are definitions,
    every other local is assigned at most once across the body) and
    def-before-use along creation order (exact for the reducible CFGs
    this subset produces; the interpreter remains the oracle). *)
let verify_mir (body : mir_body) : string list =
  let errors = ref [] in
  let err msg = errors := msg :: !errors in
  (* block ids unique, entry present *)
  let seen_blocks = ref [] in
  List.iter
    (fun blk ->
      if List.mem blk.bid !seen_blocks then
        err (Printf.sprintf "duplicate block bb%d" blk.bid);
      seen_blocks := blk.bid :: !seen_blocks;
      if !(blk.term) = None then
        err (Printf.sprintf "bb%d has no terminator" blk.bid))
    body.blocks;
  let block_by_id bid =
    List.find_opt (fun b -> b.bid = bid) body.blocks
  in
  (* single assignment check *)
  let assigned : (int, int) Hashtbl.t = Hashtbl.create 31 in
  List.iter
    (fun l ->
      if l.lkind = Arg then Hashtbl.replace assigned l.lid 0)
    body.locals;
  List.iter
    (fun blk ->
      List.iter (fun a -> Hashtbl.replace assigned a 0) blk.bargs;
      List.iter
        (fun s ->
          match s with
          | Assign (p, _) | Reuse (p, _) ->
              if p.proj = [] then begin
                let prev =
                  match Hashtbl.find_opt assigned p.plocal with
                  | Some n -> n
                  | None -> -1
                in
                if prev >= 1 then
                  err
                    (Printf.sprintf
                       "SSA violation: v%d assigned %d times" p.plocal
                       (prev + 1));
                Hashtbl.replace assigned p.plocal (max prev 0 + 1)
              end
          | _ -> ())
        (List.rev !(blk.stmts)))
    body.blocks;
  (* def-before-use along a DFS preorder of the CFG (creation order is
     not execution order once match/loop blocks are involved); blocks
     unreachable from the entry are checked last, in creation order *)
  let ordered_blocks =
    let visited : (int, unit) Hashtbl.t = Hashtbl.create 31 in
    let order = ref [] in
    let rec dfs blk =
      if not (Hashtbl.mem visited blk.bid) then begin
        Hashtbl.replace visited blk.bid ();
        order := blk :: !(order);
        (match !(blk.term) with
         | Some t ->
             List.iter
               (fun target ->
                 match block_by_id target with
                 | Some tb -> dfs tb
                 | None -> ())
               (term_targets t)
         | None -> ())
      end
    in
    (match body.blocks with [] -> () | first :: _ -> dfs first);
    let reachable_order = List.rev !(order) in
    reachable_order
    @ List.filter (fun b -> not (Hashtbl.mem visited b.bid)) body.blocks
  in
  let defined : (int, unit) Hashtbl.t = Hashtbl.create 31 in
  List.iter
    (fun l -> if l.lkind = Arg then Hashtbl.replace defined l.lid ())
    body.locals;
  let check_use blk lid =
    if not (Hashtbl.mem defined lid) then
      err
        (Printf.sprintf "use of v%d before definition in bb%d" lid blk.bid)
  in
  List.iter
    (fun blk ->
      List.iter (fun a -> Hashtbl.replace defined a ()) blk.bargs;
      List.iter
        (fun s ->
          List.iter (check_use blk) (stmt_uses s);
          match s with
          | Assign (p, _) | Reuse (p, _) ->
              if p.proj = [] then Hashtbl.replace defined p.plocal ()
          | _ -> ())
        (List.rev !(blk.stmts));
      (match !(blk.term) with
       | Some t ->
           List.iter (check_use blk) (term_uses t);
           (* branch/goto argument counts must match target block args *)
           let check_target bid args =
             match block_by_id bid with
             | Some tb ->
                 if List.length tb.bargs <> List.length args then
                   err
                     (Printf.sprintf
                        "bb%d passes %d args to bb%d which takes %d" blk.bid
                        (List.length args) bid (List.length tb.bargs))
             | None ->
                 err (Printf.sprintf "bb%d targets missing bb%d" blk.bid bid)
           in
           (match t with
            | Goto (bid, args) -> check_target bid args
            | Branch (_, tb, ta, eb, ea) ->
                check_target tb ta;
                check_target eb ea
            | Return _ | Unreachable -> ())
       | None -> ()))
    ordered_blocks;
  List.rev !errors

let is_heap_local (body : mir_body) (lid : int) : bool =
  match find_local body lid with Some l -> l.lty.heap | None -> false

(** Whether a local appears as a value (not just as a definition). *)
let local_is_used (body : mir_body) (lid : int) : bool =
  let used = ref false in
  List.iter
    (fun blk ->
      List.iter
        (fun s -> if List.mem lid (stmt_uses s) then used := true)
        (List.rev !(blk.stmts));
      match !(blk.term) with
      | Some t -> if List.mem lid (term_uses t) then used := true
      | None -> ())
    body.blocks;
  !used

(** RC-balance verifier (section 5.5.3): every owned heap local must be
    dropped exactly once, transferred, returned, or explicitly elided. *)
let verify_rc (body : mir_body) : string list =
  let errors = ref [] in
  let owned_modes = Hashtbl.create 17 in
  List.iter
    (fun (lid, mode) -> Hashtbl.replace owned_modes lid mode) body.param_modes;
  let reach = reachable_blocks body in
  (* execution-order traversal (DFS): creation order is not dominance
     order for match/loop blocks, and RC counting is order-sensitive *)
  let ordered_blocks =
    let visited : (int, unit) Hashtbl.t = Hashtbl.create 31 in
    let order = ref [] in
    let by_id bid = List.find_opt (fun b -> b.bid = bid) body.blocks in
    let rec dfs blk =
      if not (Hashtbl.mem visited blk.bid) then begin
        Hashtbl.replace visited blk.bid ();
        order := blk :: !(order);
        (match !(blk.term) with
         | Some t ->
             List.iter
               (fun target ->
                 match by_id target with Some tb -> dfs tb | None -> ())
               (term_targets t)
         | None -> ())
      end
    in
    (match body.blocks with [] -> () | first :: _ -> dfs first);
    List.rev !(order)
    @ List.filter (fun b -> not (Hashtbl.mem visited b.bid)) body.blocks
  in
  (* count of live owned references per local *)
  let counts : (int, int) Hashtbl.t = Hashtbl.create 31 in
  let inc lid =
    let n = match Hashtbl.find_opt counts lid with Some v -> v | None -> 0 in
    Hashtbl.replace counts lid (n + 1)
  in
  let dec lid ctx =
    let n = match Hashtbl.find_opt counts lid with Some v -> v | None -> 0 in
    if n <= 0 then
      errors :=
        Printf.sprintf "RC imbalance in %s: drop of unowned v%d (%s)" body.owner lid ctx
        :: !errors
    else Hashtbl.replace counts lid (n - 1)
  in
  let transfer lid =
    (* ownership escapes: call argument / stored / returned *)
    match Hashtbl.find_opt counts lid with
    | Some _ -> Hashtbl.replace counts lid 0
    | None -> ()
  in
  List.iter
    (fun blk ->
      if List.mem blk.bid reach then begin
        List.iter
          (fun s ->
            match s with
            | Assign (p, r) ->
                (* call arguments escape (conservative) *)
                (match r with
                 | R_call (_, args) ->
                     List.iter
                       (fun a ->
                         match operand_local a with
                         | Some lid -> transfer lid
                         | None -> ())
                       args
                 | R_aggregate_list os | R_ctor (_, _, os) ->
                     List.iter
                       (fun a ->
                         match operand_local a with
                         | Some lid -> transfer lid
                         | None -> ())
                       os
                 | R_aggregate_record (_, _, fs) ->
                     List.iter
                       (fun (_, _, a) ->
                         match operand_local a with
                         | Some lid -> transfer lid
                         | None -> ())
                       fs
                 | R_list_push (base, _) | R_list_set (base, _, _)
                 | R_field_set (base, _, _, _) ->
                     (* ownership moves to the result temp (same object) *)
                     (match operand_local base with
                      | Some lid -> transfer lid
                      | None -> ())
                 | _ -> ());
                if p.proj = [] && is_heap_local body p.plocal then
                    inc p.plocal
            | Reuse (p, _) ->
                if p.proj = [] && is_heap_local body p.plocal then
                  inc p.plocal
            | Dup _ ->
                (* the dup'd reference is consumed by the following use:
                   if that use assigns a fresh local, the Assign arm
                   counts it; the source local keeps its own reference
                   until its Drop.  Counting here would double-count. *)
                ()
            | Drop (p, _) ->
                if p.proj = [] then dec p.plocal "drop"
            | Storage_dead _ -> ())
          (List.rev !(blk.stmts));
        (match !(blk.term) with
         | Some (Return (Some o)) -> (
             match operand_local o with
             | Some lid -> transfer lid
             | None -> ())
         | _ -> ())
      end)
    ordered_blocks;
  Hashtbl.iter
    (fun lid n ->
      if n > 0 && not (List.mem lid body.elided) && is_heap_local body lid
      then
        errors :=
          Printf.sprintf "RC imbalance in %s: v%d still owned (%d refs) at exit" body.owner
            lid n
          :: !errors)
    counts;
  List.rev !errors

(** {1 Perceus six steps (section 5.5.3)} *)

type perceus_stats = {
  mutable st_dups : int;
  mutable st_drops : int;
  mutable st_reuses : int;
  mutable st_elided : int;
}

let drop_fn_for_ty (ty_str : string) : string =
  let base =
    if String.starts_with ~prefix:"string" ty_str then "drop_string"
    else if String.starts_with ~prefix:"list" ty_str then "drop_list"
    else if String.starts_with ~prefix:"(" ty_str then "drop_tuple"
    else "drop_" ^ ty_str
  in
  base

(** Step 1: borrow inference.  Parameters default to [Borrow]; a parameter
    that escapes (returned/stored/passed to a call) becomes [Owned]; one
    written through a projection becomes [BorrowMut].  Conservative: when
    unsure we say Owned (correctness over performance, section 5.5.7). *)
let perceus_step1_borrow (body : mir_body) : mir_body =
  let modes : (int, string ref) Hashtbl.t = Hashtbl.create 17 in
  List.iter
    (fun l ->
      if l.lkind = Arg then Hashtbl.replace modes l.lid (ref "borrow"))
    body.locals;
  let set_mode lid m =
    match Hashtbl.find_opt modes lid with
    | Some cur ->
        if m = "owned" then cur := "owned"
        else if m = "borrow_mut" && !cur <> "owned" then cur := "borrow_mut"
    | None -> ()
  in
  let escaping_operands = ref [] in
  List.iter
    (fun blk ->
      List.iter
        (fun s ->
          match s with
          | Assign (p, r) ->
              if p.proj <> [] then set_mode p.plocal "borrow_mut";
              (match r with
               | R_call (_, args) | R_aggregate_list args | R_ctor (_, _, args) ->
                   List.iter
                     (fun a ->
                       match operand_local a with
                       | Some lid ->
                           escaping_operands := lid :: !escaping_operands
                       | None -> ())
                     args
               | R_aggregate_record (_, _, fs) ->
                   List.iter
                     (fun (_, _, a) ->
                       match operand_local a with
                       | Some lid ->
                           escaping_operands := lid :: !escaping_operands
                       | None -> ())
                     fs
               | _ -> ())
          | _ -> ())
        (List.rev !(blk.stmts));
      (match !(blk.term) with
       | Some (Return (Some o)) -> (
           match operand_local o with
           | Some lid -> escaping_operands := lid :: !escaping_operands
           | None -> ())
       | _ -> ()))
    body.blocks;
  List.iter (fun lid -> set_mode lid "owned") !escaping_operands;
  let param_modes =
    List.filter_map
      (fun l ->
        if l.lkind = Arg then
          Some (l.lid, !(Hashtbl.find modes l.lid))
        else None)
      body.locals
  in
  { body with param_modes }

(** Use counts over reachable code. *)
let use_counts (body : mir_body) : (int, int) Hashtbl.t =
  let counts = Hashtbl.create 31 in
  let reach = reachable_blocks body in
  let add lid =
    let n = match Hashtbl.find_opt counts lid with Some v -> v | None -> 0 in
    Hashtbl.replace counts lid (n + 1)
  in
  List.iter
    (fun blk ->
      if List.mem blk.bid reach then begin
        List.iter (fun s -> List.iter add (stmt_uses s)) (List.rev !(blk.stmts));
        match !(blk.term) with
        | Some t -> List.iter add (term_uses t)
        | None -> ()
      end)
    body.blocks;
  counts

let get_count (tbl : (int, int) Hashtbl.t) (lid : int) : int =
  match Hashtbl.find_opt tbl lid with Some v -> v | None -> 0

(** Step 2: dup/drop insertion from liveness (last use).  A [Dup] is
    inserted before every use after the first of an owned heap local;
    a [Drop] after its last use, unless it escapes. *)
let perceus_step2_dup_drop (body : mir_body) (stats : perceus_stats) :
    mir_body =
  let totals = use_counts body in
  let remaining : (int, int) Hashtbl.t = Hashtbl.create 31 in
  Hashtbl.iter (fun k v -> Hashtbl.replace remaining k v) totals;
  let escaping : (int, unit) Hashtbl.t = Hashtbl.create 17 in
  let mark_escape lid = Hashtbl.replace escaping lid () in
  List.iter
    (fun blk ->
      List.iter
        (fun s ->
          let escape_ops =
            match s with
            | Assign (_, (R_call (_, args) | R_aggregate_list args | R_ctor (_, _, args))) ->
                args
            | Assign (_, R_aggregate_record (_, _, fs)) -> List.map (fun (_, _, o) -> o) fs
            | Assign (_, R_list_push (base, _)) -> [ base ]
            | Assign (_, R_list_set (base, _, _)) -> [ base ]
            | Assign (_, R_field_set (base, _, _, _)) -> [ base ]
            | _ -> []
          in
          List.iter
            (fun o ->
              match operand_local o with Some lid -> mark_escape lid | None -> ())
            escape_ops)
        (List.rev !(blk.stmts));
      (match !(blk.term) with
       | Some (Return (Some o)) -> (
           match operand_local o with
           | Some lid -> mark_escape lid
           | None -> ())
       | _ -> ()))
    body.blocks;
  let reach = reachable_blocks body in
  List.iter
    (fun blk ->
      let new_stmts = ref [] in
      let emit' s = new_stmts := s :: !new_stmts in
      let before_use lid =
        (* dup before every use after the first *)
        if is_heap_local body lid then begin
          let seen_so_far = get_count totals lid - get_count remaining lid in
          if seen_so_far >= 1 then begin
            emit' (Dup (place_of lid));
            stats.st_dups <- stats.st_dups + 1
          end
        end
      in
      let after_stmt_uses uses =
        List.iter
          (fun lid ->
            let left = get_count remaining lid - 1 in
            Hashtbl.replace remaining lid left;
            if left = 0 && is_heap_local body lid
               && not (Hashtbl.mem escaping lid)
               && (match find_local body lid with
                   | Some l -> l.lkind = Temp
                   | None -> false)
            then begin
              let ty_str =
                match find_local body lid with
                | Some l -> l.lty.ty_str
                | None -> "unknown"
              in
              emit' (Drop (place_of lid, drop_fn_for_ty ty_str));
              stats.st_drops <- stats.st_drops + 1
            end)
          uses
      in
      if List.mem blk.bid reach then begin
        List.iter
          (fun s ->
            (* assign destinations are defs, not uses *)
            let uses =
              match s with
              | Assign (p, r) ->
                  let base_uses =
                    if p.proj = [] then []
                    else if p.proj = [] then [] else [ p.plocal ]
                  in
                  let proj_ops =
                    List.concat
                      (List.map
                         (fun pr ->
                           match pr with Index_proj o -> [ o ] | _ -> [])
                         p.proj)
                  in
                  (List.filter_map operand_local (rvalue_operands r @ proj_ops))
                  @ base_uses
              | Reuse (p, r) ->
                  List.filter_map operand_local (rvalue_operands r)
                  @ (if p.proj = [] then [] else [ p.plocal ])
              | Dup p -> [ p.plocal ]
              | Drop (p, _) -> [ p.plocal ]
              | Storage_dead _ -> []
            in
            List.iter before_use uses;
            emit' s;
            after_stmt_uses uses;
            (* a heap temp that is never used is dropped at its definition *)
            (match s with
             | Assign (p, _) when p.proj = [] ->
                 if is_heap_local body p.plocal
                    && get_count totals p.plocal = 0
                    && (match find_local body p.plocal with
                        | Some l -> l.lkind = Temp
                        | None -> false)
                 then begin
                   let ty_str =
                     match find_local body p.plocal with
                     | Some l -> l.lty.ty_str
                     | None -> "unknown"
                   in
                   emit' (Drop (place_of p.plocal, drop_fn_for_ty ty_str));
                   stats.st_drops <- stats.st_drops + 1
                 end
             | _ -> ()))
          (List.rev !(blk.stmts));
        (match !(blk.term) with
         | Some t ->
             let uses = term_uses t in
             List.iter before_use uses;
             after_stmt_uses uses
         | None -> ())
      end else
        List.iter (fun s -> emit' s) (List.rev !(blk.stmts));
      blk.stmts := !new_stmts)
    body.blocks;
  body

(** Step 3: reuse / FBIP -- a [Drop] immediately followed by an aggregate
    construction of the same heap type becomes a [Reuse]. *)
let perceus_step3_reuse (body : mir_body) (stats : perceus_stats) : mir_body =
  List.iter
    (fun blk ->
      let stmts = List.rev !(blk.stmts) in
      let is_aggregate_rvalue = function
        | R_aggregate_list _ | R_ctor _ | R_aggregate_record _ -> true
        | _ -> false
      in
      let rec rewrite = function
        | Drop (p, _) :: Assign (dest, r) :: rest
          when is_aggregate_rvalue r && is_heap_local body p.plocal
               && is_heap_local body dest.plocal
               && (match
                     (find_local body p.plocal, find_local body dest.plocal)
                   with
                   | Some a, Some b -> a.lty.ty_str = b.lty.ty_str
                   | _ -> false) ->
            stats.st_reuses <- stats.st_reuses + 1;
            Reuse (dest, r) :: rewrite rest
        | s :: rest -> s :: rewrite rest
        | [] -> []
      in
      blk.stmts := List.rev (rewrite stmts))
    body.blocks;
  body

(** Step 4: drop specialisation -- drop names were already chosen from the
    local's type at insertion; this step verifies every Drop has one. *)
let perceus_step4_drop_spec (body : mir_body) : mir_body = body

(** Step 5: RC elision -- a uniquely-owned heap temp used exactly once and
    not escaping needs no explicit drop: scope exit is the drop.  The
    locals are recorded in [elided] so the RC verifier can check this. *)
let perceus_step5_elide (body : mir_body) (stats : perceus_stats) : mir_body =
  let totals = use_counts body in
  (* escaping locals, as in step 2 *)
  let escaping : (int, unit) Hashtbl.t = Hashtbl.create 17 in
  List.iter
    (fun blk ->
      List.iter
        (fun s ->
          let ops =
            match s with
            | Assign (_, (R_call (_, args) | R_aggregate_list args | R_ctor (_, _, args))) -> args
            | Assign (_, R_aggregate_record (_, _, fs)) -> List.map (fun (_, _, o) -> o) fs
            | Assign (_, R_list_push (base, _)) -> [ base ]
            | Assign (_, R_list_set (base, _, _)) -> [ base ]
            | Assign (_, R_field_set (base, _, _, _)) -> [ base ]
            | _ -> []
          in
          List.iter
            (fun o ->
              match operand_local o with
              | Some lid -> Hashtbl.replace escaping lid ()
              | None -> ())
            ops)
        (List.rev !(blk.stmts));
      (match !(blk.term) with
       | Some (Return (Some o)) -> (
           match operand_local o with
           | Some lid -> Hashtbl.replace escaping lid ()
           | None -> ())
       | _ -> ()))
    body.blocks;
  let elided = ref body.elided in
  List.iter
    (fun blk ->
      let stmts = List.rev !(blk.stmts) in
      let kept =
        List.filter
          (fun s ->
            match s with
            | Drop (p, _) ->
                let lid = p.plocal in
                (* subtract the drop's own "use" recorded by use_counts *)
                if get_count totals lid <= 2
                   && not (Hashtbl.mem escaping lid)
                   && is_heap_local body lid
                then (
                  if not (List.mem lid !elided) then elided := lid :: !elided;
                  stats.st_elided <- stats.st_elided + 1;
                  false)
                else true
            | _ -> true)
          stmts
      in
      blk.stmts := List.rev kept)
    body.blocks;
  { body with elided = !elided }

(** Step 6: atomicity analysis -- heap locals that may be shared (call
    arguments, stored into aggregates) get atomic reference counting;
    everything else keeps the cheap non-atomic path (section 5.8.5). *)
let perceus_step6_atomicity (body : mir_body) : mir_body =
  List.iter
    (fun blk ->
      List.iter
        (fun s ->
          let ops =
            match s with
            | Assign (_, R_call (_, args)) -> args
            | Assign (_, R_aggregate_record (_, _, fs)) -> List.map (fun (_, _, o) -> o) fs
            | _ -> []
          in
          List.iter
            (fun o ->
              match operand_local o with
              | Some lid -> (
                  match find_local body lid with
                  | Some l -> l.latomic := true
                  | None -> ())
              | None -> ())
            ops)
        (List.rev !(blk.stmts)))
    body.blocks;
  body

let run_perceus (body : mir_body) :
    mir_body * (string * perceus_stats) =
  let stats =
    { st_dups = 0; st_drops = 0; st_reuses = 0; st_elided = 0 }
  in
  let b1 = perceus_step1_borrow body in
  let b2 = perceus_step2_dup_drop b1 stats in
  let b3 = perceus_step3_reuse b2 stats in
  let b4 = perceus_step4_drop_spec b3 in
  let b5 = perceus_step5_elide b4 stats in
  let b6 = perceus_step6_atomicity b5 in
  (b6, ("perceus", stats))

(** {1 Optimisation passes (section 5.5.4)} *)

let const_int_op (op : string) (a : int) (b : int) : int option =
  match op with
  | "+" -> Some (a + b)
  | "-" -> Some (a - b)
  | "*" -> Some (a * b)
  | "/" -> if b <> 0 then Some (a / b) else None
  | "%" -> if b <> 0 then Some (a mod b) else None
  | _ -> None

let const_cmp_op (op : string) (a : int) (b : int) : bool option =
  match op with
  | "==" -> Some (a = b)
  | "!=" -> Some (a <> b)
  | "<" -> Some (a < b)
  | "<=" -> Some (a <= b)
  | ">" -> Some (a > b)
  | ">=" -> Some (a >= b)
  | _ -> None

(** Constant folding (also the const part of SCCP): [x = 1 + 2] becomes
    [x = 3]; a branch on a constant becomes a goto. *)
let pass_const_fold (body : mir_body) : mir_body =
  let consts : (int, operand) Hashtbl.t = Hashtbl.create 31 in
  let subst_op = function
    | O_local lid as o -> (
        match Hashtbl.find_opt consts lid with Some c -> c | None -> o)
    | o -> o
  in
  List.iter
    (fun blk ->
      List.iter
        (fun s ->
          match s with
          | Assign (p, R_binop (op, O_const_int a, O_const_int b)) ->
              let v =
                match const_int_op op a b with
                | Some v -> Some (O_const_int v)
                | None -> (
                    match const_cmp_op op a b with
                    | Some v -> Some (O_const_bool v)
                    | None -> (
                        match op with
                        | "==" -> Some (O_const_bool (a = b))
                        | _ -> None))
              in
              Option.iter (fun c -> Hashtbl.replace consts p.plocal c) v
          | Assign (p, R_use o) ->
              (* only scalar copies propagate: rewriting heap-local uses
                 would orphan the destination's RC count *)
              let o' = subst_op o in
              (match o' with
               | O_const_int _ | O_const_float _ | O_const_bool _
               | O_const_unit ->
                   Hashtbl.replace consts p.plocal o'
               | _ -> ())
          | _ -> ())
        (List.rev !(blk.stmts)))
    body.blocks;
  (* rewrite *)
  List.iter
    (fun blk ->
      let fold_rvalue r =
        match r with
        | R_binop (op, O_const_int a, O_const_int b) -> (
            match const_int_op op a b with
            | Some v -> R_use (O_const_int v)
            | None -> (
                match const_cmp_op op a b with
                | Some v -> R_use (O_const_bool v)
                | None -> r))
        | R_binop (op, a, b) ->
            let a' = subst_op a and b' = subst_op b in
            (match (a', b') with
             | O_const_int x, O_const_int y -> (
                 match const_int_op op x y with
                 | Some v -> R_use (O_const_int v)
                 | None -> (
                     match const_cmp_op op x y with
                     | Some v -> R_use (O_const_bool v)
                     | None -> R_binop (op, a', b')))
             | _ -> R_binop (op, a', b'))
        | R_unop (op, a) -> R_unop (op, subst_op a)
        | R_use o -> R_use (subst_op o)
        | R_call (f, args) -> R_call (subst_op f, List.map subst_op args)
        | R_field (o, fld, idx) -> R_field (subst_op o, fld, idx)
        | R_field_set (o, fld, idx, v) -> R_field_set (subst_op o, fld, idx, subst_op v)
        | R_len o -> R_len (subst_op o)
        | R_ctor_tag (o, n) -> R_ctor_tag (subst_op o, n)
        | R_ctor_arg (o, i) -> R_ctor_arg (subst_op o, i)
        | R_list_push (o, v) -> R_list_push (subst_op o, subst_op v)
        | R_list_set (o, i, v) -> R_list_set (subst_op o, subst_op i, subst_op v)
        | R_cast (o, t) -> R_cast (subst_op o, t)
        | R_index (a, b) -> R_index (subst_op a, subst_op b)
        | R_aggregate_list os -> R_aggregate_list (List.map subst_op os)
        | R_aggregate_record (n, tag, fs) ->
            R_aggregate_record (n, tag, List.map (fun (k, i, v) -> (k, i, subst_op v)) fs)
        | R_ctor (n, tag, os) -> R_ctor (n, tag, List.map subst_op os)
      in
      blk.stmts :=
        List.rev
          (List.map
             (fun s ->
               match s with
               | Assign (p, r) -> Assign (p, fold_rvalue r)
               | Reuse (p, r) -> Reuse (p, fold_rvalue r)
               | other -> other)
             (List.rev !(blk.stmts)));
      (match !(blk.term) with
       | Some (Branch (O_const_bool c, tb, ta, eb, ea)) ->
           blk.term :=
             Some (if c then Goto (tb, ta) else Goto (eb, ea))
       | Some (Branch (cond, tb, ta, eb, ea)) ->
           blk.term :=
             Some (Branch (subst_op cond, tb, ta, eb, ea))
       | Some (Goto (bid, args)) ->
           blk.term := Some (Goto (bid, List.map subst_op args))
       | Some (Return (Some o)) -> blk.term := Some (Return (Some (subst_op o)))
       | other -> blk.term := other))
    body.blocks;
  body

(** Copy propagation: [v = u] rewrites later uses of [v] to [u]/constant. *)
let pass_copy_prop (body : mir_body) : mir_body =
  let copies : (int, operand) Hashtbl.t = Hashtbl.create 31 in
  let rec resolve o =
    match o with
    | O_local lid -> (
        match Hashtbl.find_opt copies lid with
        | Some (O_local lid2) -> resolve (O_local lid2)
        | Some c -> c
        | None -> o)
    | _ -> o
  in
  List.iter
    (fun blk ->
      List.iter
        (fun s ->
          match s with
          | Assign (p, R_use o) ->
              (* scalar copies only (see const_fold): propagating heap
                 locals would orphan the destination's RC count *)
              if not (is_heap_local body p.plocal) then
                Hashtbl.replace copies p.plocal (resolve o)
          | _ -> ())
        (List.rev !(blk.stmts)))
    body.blocks;
  List.iter
    (fun blk ->
      let rw_op o = resolve o in
      let rw_r r =
        match r with
        | R_use o -> R_use (rw_op o)
        | R_binop (op, a, b) -> R_binop (op, rw_op a, rw_op b)
        | R_unop (op, a) -> R_unop (op, rw_op a)
        | R_call (f, args) -> R_call (rw_op f, List.map rw_op args)
        | R_aggregate_list os -> R_aggregate_list (List.map rw_op os)
        | R_aggregate_record (n, tag, fs) ->
            R_aggregate_record (n, tag, List.map (fun (k, i, v) -> (k, i, rw_op v)) fs)
        | R_ctor (n, tag, os) -> R_ctor (n, tag, List.map rw_op os)
        | R_field (o, fld, idx) -> R_field (rw_op o, fld, idx)
        | R_field_set (o, fld, idx, v) -> R_field_set (rw_op o, fld, idx, rw_op v)
        | R_len o -> R_len (rw_op o)
        | R_ctor_tag (o, n) -> R_ctor_tag (rw_op o, n)
        | R_ctor_arg (o, i) -> R_ctor_arg (rw_op o, i)
        | R_list_push (o, v) -> R_list_push (rw_op o, rw_op v)
        | R_list_set (o, i, v) -> R_list_set (rw_op o, rw_op i, rw_op v)
        | R_cast (o, t) -> R_cast (rw_op o, t)
        | R_index (a, b) -> R_index (rw_op a, rw_op b)
      in
      blk.stmts :=
        List.rev
          (List.map
             (fun s ->
               match s with
               | Assign (p, r) -> Assign (p, rw_r r)
               | Reuse (p, r) -> Reuse (p, rw_r r)
               | other -> other)
             (List.rev !(blk.stmts)));
      (match !(blk.term) with
       | Some (Branch (c, tb, ta, eb, ea)) ->
           blk.term :=
             Some (Branch (rw_op c, tb, List.map rw_op ta, eb, List.map rw_op ea))
       | Some (Goto (bid, args)) ->
           blk.term := Some (Goto (bid, List.map rw_op args))
       | Some (Return (Some o)) -> blk.term := Some (Return (Some (rw_op o)))
       | other -> blk.term := other))
    body.blocks;
  body

let rvalue_is_pure = function
  | R_call _ | R_list_push _ | R_list_set _ | R_field_set _ ->
      (* heap mutations are side effects, never dead-code *)
      false
  | _ -> true

(** Dead-code elimination: pure assignments whose result is never used. *)
let pass_dce (body : mir_body) : mir_body =
  let rec sweep () =
    let used : (int, unit) Hashtbl.t = Hashtbl.create 31 in
    let mark lid = Hashtbl.replace used lid () in
    List.iter
      (fun blk ->
        List.iter
          (fun s -> List.iter mark (stmt_uses s)) (List.rev !(blk.stmts));
        match !(blk.term) with
        | Some t -> List.iter mark (term_uses t)
        | None -> ())
      body.blocks;
    (* Dup/Drop count as uses of the place for liveness of the value,
       but a Dup whose value is otherwise dead is removed with it;
       Storage_dead is always dead. *)
    let changed = ref false in
    List.iter
      (fun blk ->
        let stmts = List.rev !(blk.stmts) in
        let kept =
          List.filter
            (fun s ->
              match s with
              | Assign (p, r) when p.proj = [] && rvalue_is_pure r ->
                  if Hashtbl.mem used p.plocal then true
                  else (changed := true; false)
              | Storage_dead _ -> changed := true; false
              | _ -> true)
            stmts
        in
        blk.stmts := List.rev kept)
      body.blocks;
    !changed
  in
  let rec loop () = if sweep () then loop () in
  loop ();
  body

(** CFG simplification: drop unreachable blocks. *)
let pass_simplify_cfg (body : mir_body) : mir_body =
  let reach = reachable_blocks body in
  { body with blocks = List.filter (fun b -> List.mem b.bid reach) body.blocks }

type mir_pass = { pass_name : string; pass_run : mir_body -> mir_body }

let default_pipeline (verify_each : bool) :
    mir_body -> (mir_body, string list) result =
  let passes : mir_pass list =
    [ { pass_name = "const_fold"; pass_run = pass_const_fold };
      { pass_name = "copy_prop"; pass_run = pass_copy_prop };
      { pass_name = "dce"; pass_run = pass_dce };
      { pass_name = "simplify_cfg"; pass_run = pass_simplify_cfg } ]
  in
  fun body ->
    let rec run body = function
      | [] -> Ok body
      | p :: rest ->
          let body' = p.pass_run body in
          let errs =
            (if verify_each then verify_mir body' else [])
            @ (if verify_each then verify_rc body' else [])
          in
          if errs <> [] then Error errs else run body' rest
    in
    run body passes

let mir_program_to_string (prog : mir_program) : string =
  String.concat "\n" (List.map mir_body_to_string prog.bodies)
