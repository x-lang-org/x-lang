(** XIR (XCA2 section 5.6, ADR-008): a minimal self-developed dialect
    framework replacing the structured C-tree LIR.  A module is a list of
    operations; functions carry regions of blocks; blocks take arguments
    (SSA phi, section 5.5.2) and end with a terminator op.  Six dialects
    exist (section 5.6.2): [x.core], [x.mir], [x.rc], [x.effect],
    [x.abi], [x.target].  Every op carries a location, attributes are an
    association list printed in sorted order (determinism, section 5.6.1),
    and there is a verifier: SSA dominance (approximated by
    definition-before-use in block order, exact for the reducible CFGs
    produced here), terminator legality, block-argument counts, and the
    rule that [x.target] ops may only appear after legalisation.

    Conversion/legalisation (section 5.6.4) is pattern-based:
    [x.mir.dup/drop/reuse] become [x.rc.retain/release/reuse], aggregates
    become [x.rc.alloc], effect calls become [x.effect.perform]; any op
    outside the target's legal set is a hard error with location. *)

open X_base
open X_mir

type value_id = int

type operation = {
  op_dialect : string;
  op_name : string;
  op_operands : value_id list;
  op_results : value_id list;
  op_attrs : (string * string) list;
  op_loc : span;
  op_regions : region list;
}

and block = { blk_args : value_id list; blk_ops : operation list }

and region = { reg_blocks : block list }

type module_ = { m_ops : operation list }

let op_qual (o : operation) : string = o.op_dialect ^ "." ^ o.op_name

let make_op dialect name operands results attrs regions =
  { op_dialect = dialect; op_name = name; op_operands = operands;
    op_results = results; op_attrs = attrs; op_loc = dummy_span;
    op_regions = regions }

let attr (o : operation) (key : string) : string option =
  List.assoc_opt key o.op_attrs

let known_dialects =
  [ "x.core"; "x.mir"; "x.rc"; "x.effect"; "x.abi"; "x.target" ]

let is_terminator_name = function
  | "goto" | "branch" | "return" | "unreachable" -> true
  | _ -> false

(** {1 MIR -> XIR conversion} *)

type conv_state = {
  next_vid : int ref;
  globals : (string, value_id) Hashtbl.t;
  ops : operation list ref;
  tys : (int, string) Hashtbl.t; (** SSA value id -> MIR type string *)
}

let emit_op (st : conv_state) (o : operation) : unit =
  st.ops := o :: !(st.ops)

let fresh_vid (st : conv_state) : value_id =
  let v = !(st.next_vid) in
  st.next_vid := v + 1;
  v

let ty_of_value (st : conv_state) (vid : value_id) : string =
  match Hashtbl.find_opt st.tys vid with Some t -> t | None -> "integer"

let ty_of_operand (st : conv_state) (o : operand) : string =
  match o with
  | O_local lid -> ty_of_value st lid
  | O_const_int _ -> "integer"
  | O_const_float _ -> "float"
  | O_const_string _ -> "string"
  | O_const_bool _ -> "boolean"
  | O_const_unit -> "unit"
  | O_global _ -> "dynamic"

let convert_operand (st : conv_state) (o : operand) : value_id =
  match o with
  | O_local lid -> lid
  | O_const_int v ->
      let vid = fresh_vid st in
      emit_op st
        (make_op "x.core" "const" [] [ vid ]
           [ ("ty", "integer"); ("value", string_of_int v) ] []);
      vid
  | O_const_float v ->
      let vid = fresh_vid st in
      emit_op st
        (make_op "x.core" "const" [] [ vid ]
           [ ("ty", "float"); ("value", string_of_float v) ] []);
      vid
  | O_const_string s ->
      let vid = fresh_vid st in
      emit_op st
        (make_op "x.core" "const" [] [ vid ]
           [ ("ty", "string"); ("value", s) ] []);
      vid
  | O_const_bool b ->
      let vid = fresh_vid st in
      emit_op st
        (make_op "x.core" "const" [] [ vid ]
           [ ("ty", "boolean"); ("value", string_of_bool b) ] []);
      vid
  | O_const_unit ->
      let vid = fresh_vid st in
      emit_op st
        (make_op "x.core" "const" [] [ vid ]
           [ ("ty", "unit"); ("value", "()") ] []);
      vid
  | O_global name -> (
      match Hashtbl.find_opt st.globals name with
      | Some vid -> vid
      | None ->
          let vid = fresh_vid st in
          Hashtbl.replace st.globals name vid;
          emit_op st
            (make_op "x.core" "global" [] [ vid ] [ ("name", name) ] []);
          vid)

let binop_xir_name = function
  | "+" -> "add"
  | "-" -> "sub"
  | "*" -> "mul"
  | "/" -> "div"
  | "%" -> "rem"
  | "==" -> "eq"
  | "!=" -> "ne"
  | "<" -> "lt"
  | "<=" -> "le"
  | ">" -> "gt"
  | ">=" -> "ge"
  | "&&" -> "and"
  | "||" -> "or"
  | "++" -> "concat"
  | other -> other

let convert_rvalue_into (st : conv_state) (dest : value_id) (r : rvalue) :
    unit =
  let ty_attr = [ ("ty", ty_of_value st dest) ] in
  match r with
  | R_use o ->
      let src = convert_operand st o in
      emit_op st (make_op "x.core" "copy" [ src ] [ dest ] ty_attr [])
  | R_binop (op, a, b) ->
      let av = convert_operand st a and bv = convert_operand st b in
      emit_op st
        (make_op "x.core" (binop_xir_name op) [ av; bv ] [ dest ]
           (("mir_op", op) :: ty_attr) [])
  | R_unop (op, a) ->
      let av = convert_operand st a in
      let name =
        match op with
        | "-" -> "neg"
        | "!" -> "not"
        | "~" -> "bitnot"
        | "await" -> "await"
        | other -> other
      in
      emit_op st (make_op "x.core" name [ av ] [ dest ] ty_attr [])
  | R_call (f, args) ->
      let callee_name =
        match f with O_global n -> Some n | _ -> None
      in
      let fv = convert_operand st f in
      let arg_vs = List.map (convert_operand st) args in
      let attrs =
        (match callee_name with
         | Some n -> [ ("callee", n) ]
         | None -> [])
        @ ty_attr
      in
      emit_op st
        (make_op "x.core" "call" (fv :: arg_vs) [ dest ] attrs [])
  | R_aggregate_list os ->
      let vs = List.map (convert_operand st) os in
      emit_op st
        (make_op "x.core" "aggregate_list" vs [ dest ] ty_attr [])
  | R_aggregate_record (name, tag, fs) ->
      let vs = List.map (fun (_, _, v) -> convert_operand st v) fs in
      emit_op st
        (make_op "x.core" "aggregate_record" vs [ dest ]
           ([ ("type_name", name);
             ("tag_id", string_of_int tag);
             ("fields", String.concat "," (List.map (fun (n, _, _) -> n) fs));
             ("field_indices",
              String.concat "," (List.map (fun (_, i, _) -> string_of_int i) fs));
             ("field_tys",
              String.concat ";" (List.map (fun (_, _, v) -> ty_of_operand st v) fs)) ]
           @ ty_attr)
           [])
  | R_ctor (name, tag, os) ->
      let vs = List.map (convert_operand st) os in
      emit_op st
        (make_op "x.core" "ctor" vs [ dest ]
           ([ ("ctor_name", name);
             ("tag_id", string_of_int tag);
             ("arg_tys",
              String.concat ";" (List.map (ty_of_operand st) os)) ]
           @ ty_attr)
           [])
  | R_field (base, field, idx) ->
      let bv = convert_operand st base in
      emit_op st
        (make_op "x.core" "field" [ bv ] [ dest ]
           ([ ("field", field); ("index", string_of_int idx);
              ("base_ty", ty_of_operand st base) ]
            @ ty_attr)
           [])
  | R_field_set (base, field, idx, v) ->
      let bv = convert_operand st base in
      let vv = convert_operand st v in
      emit_op st
        (make_op "x.core" "field_set" [ bv; vv ] [ dest ]
           ([ ("field", field); ("index", string_of_int idx);
              ("base_ty", ty_of_operand st base); ("value_ty", ty_of_operand st v) ]
            @ ty_attr)
           [])
  | R_len base ->
      let bv = convert_operand st base in
      emit_op st
        (make_op "x.core" "len" [ bv ] [ dest ]
           ([ ("base_ty", ty_of_operand st base) ] @ ty_attr) [])
  | R_ctor_tag (base, name) ->
      let bv = convert_operand st base in
      emit_op st
        (make_op "x.core" "ctor_tag" [ bv ] [ dest ]
           ([ ("ctor_name", name) ] @ ty_attr) [])
  | R_ctor_arg (base, idx) ->
      let bv = convert_operand st base in
      emit_op st
        (make_op "x.core" "ctor_arg" [ bv ] [ dest ]
           ([ ("index", string_of_int idx);
              ("base_ty", ty_of_operand st base) ]
            @ ty_attr)
           [])
  | R_list_push (base, v) ->
      let bv = convert_operand st base in
      let vv = convert_operand st v in
      emit_op st
        (make_op "x.core" "list_push" [ bv; vv ] [ dest ] ty_attr [])
  | R_list_set (base, idx_op, v) ->
      let bv = convert_operand st base in
      let iv = convert_operand st idx_op in
      let vv = convert_operand st v in
      emit_op st
        (make_op "x.core" "list_set" [ bv; iv; vv ] [ dest ]
           ([ ("base_ty", ty_of_operand st base) ] @ ty_attr) [])
  | R_cast (a, target_ty) ->
      let av = convert_operand st a in
      emit_op st
        (make_op "x.core" "cast" [ av ] [ dest ]
           ([ ("target_ty", target_ty);
              ("from_ty", ty_of_operand st a) ]
            @ ty_attr) [])
  | R_index (a, b) ->
      let av = convert_operand st a and bv = convert_operand st b in
      emit_op st
        (make_op "x.core" "index" [ av; bv ] [ dest ]
           ([ ("base_ty", ty_of_operand st a) ] @ ty_attr) [])

let convert_stmt (st : conv_state) (s : statement) : unit =
  match s with
  | Assign (p, r) ->
      if p.proj = [] then convert_rvalue_into st p.plocal r
      else
        (* field store through a projection *)
        let bv = convert_operand st (O_local p.plocal) in
        let field =
          match p.proj with
          | Field_proj f :: _ -> f
          | _ -> "<index>"
        in
        (* convert the rvalue into a fresh temp, then store *)
        (match r with
         | R_use o ->
             let v = convert_operand st o in
             emit_op st
               (make_op "x.core" "field_store" [ bv; v ] []
                  [ ("field", field) ] [])
         | _ ->
             let tmp = fresh_vid st in
             convert_rvalue_into st tmp r;
             emit_op st
               (make_op "x.core" "field_store" [ bv; tmp ] []
                  [ ("field", field) ] []))
  | Dup p ->
      emit_op st (make_op "x.mir" "dup" [ p.plocal ] [] [] [])
  | Drop (p, drop_fn) ->
      emit_op st
        (make_op "x.mir" "drop" [ p.plocal ] [] [ ("drop_fn", drop_fn) ] [])
  | Reuse (p, r) ->
      let vs =
        List.map (convert_operand st) (try rvalue_operands r with _ -> [])
      in
      emit_op st
        (make_op "x.mir" "reuse" vs [ p.plocal ]
           [ ("rvalue", rvalue_to_string r) ] [])
  | Storage_dead _ -> ()

let convert_body (body : mir_body) : operation =
  let max_lid =
    List.fold_left (fun m l -> max m l.lid) 0 body.locals
  in
  let bid_index =
    let tbl = Hashtbl.create 17 in
    List.iteri (fun i blk -> Hashtbl.replace tbl blk.bid i) body.blocks;
    tbl
  in
  let idx_of bid =
    match Hashtbl.find_opt bid_index bid with Some i -> i | None -> 0
  in
  let param_ids =
    List.filter_map
      (fun l -> if l.lkind = Arg then Some l.lid else None)
      body.locals
  in
  (* one conversion state per function: global/constant value ids must
     stay unique across blocks *)
  let tys : (int, string) Hashtbl.t = Hashtbl.create 63 in
  List.iter (fun l -> Hashtbl.replace tys l.lid l.lty.ty_str) body.locals;
  let st : conv_state =
    { next_vid = ref (max_lid + 1); globals = Hashtbl.create 7; ops = ref [];
      tys }
  in
  (* globals are defined once in the entry block prologue: a global first
     encountered in a later-created (but earlier-executed) block would
     otherwise be used before its definition along execution paths *)
  let global_ops =
    let seen = ref [] in
    let collect_operand = function
      | O_global name when not (List.mem name !(seen)) ->
          seen := name :: !(seen)
      | _ -> ()
    in
    List.iter
      (fun blk ->
        List.iter
          (fun s ->
            match s with
            | Assign (_, r) | Reuse (_, r) ->
                List.iter collect_operand (rvalue_operands r)
            | Dup _ | Drop _ | Storage_dead _ -> ())
          (List.rev !(blk.stmts));
        (match !(blk.term) with
         | Some (Goto (_, args)) -> List.iter collect_operand args
         | Some (Branch (c, _, ta, _, ea)) ->
             List.iter collect_operand (c :: ta @ ea)
         | Some (Return (Some o)) -> collect_operand o
         | _ -> ()))
      body.blocks;
    let ops = ref [] in
    List.iter
      (fun name ->
        let vid = fresh_vid st in
        Hashtbl.replace st.globals name vid;
        ops :=
          make_op "x.core" "global" [] [ vid ] [ ("name", name) ] []
          :: !(ops))
      (List.rev !(seen));
    List.rev !(ops)
  in
  let blocks =
    List.mapi
      (fun block_index blk ->
        st.ops := [];
        List.iter (convert_stmt st) (List.rev !(blk.stmts));
        let term_op =
          match !(blk.term) with
          | Some (Goto (bid, args)) ->
              let vs = List.map (convert_operand st) args in
              make_op "x.core" "goto" vs []
                [ ("target", string_of_int (idx_of bid)) ] []
          | Some (Branch (c, tb, ta, eb, ea)) ->
              let cv = convert_operand st c in
              let tav = List.map (convert_operand st) ta in
              let eav = List.map (convert_operand st) ea in
              make_op "x.core" "branch" (cv :: tav @ eav) []
                [ ("then", string_of_int (idx_of tb));
                  ("else", string_of_int (idx_of eb));
                  ("then_arg_count", string_of_int (List.length ta));
                  ("else_arg_count", string_of_int (List.length ea)) ]
                []
          | Some (Return (Some o)) ->
              let v = convert_operand st o in
              make_op "x.core" "return" [ v ] [] [] []
          | Some (Return None) ->
              make_op "x.core" "return" [] [] [] []
          | Some Unreachable | None ->
              make_op "x.core" "unreachable" [] [] [] []
        in
        { blk_args = blk.bargs;
          blk_ops =
            (if block_index = 0 then global_ops else [])
            @ List.rev !(st.ops) @ [ term_op ] })
      body.blocks
  in
  let sorted_params =
    List.sort (fun a b -> compare a.lid b.lid)
      (List.filter (fun l -> l.lkind = Arg) body.locals)
  in
  let ty_attrs =
    List.mapi
      (fun i l -> (Printf.sprintf "param_ty_%d" i, l.lty.ty_str))
      sorted_params
    @ List.map
        (fun l -> (Printf.sprintf "local_ty_%d" l.lid, l.lty.ty_str))
        body.locals
  in
  make_op "x.core" "func" [] []
    ([ ("name", body.owner);
       ("arg_count", string_of_int body.arg_count);
       ("return_ty", body.return_ty);
       ("param_values",
        String.concat "," (List.map string_of_int param_ids)) ]
     @ ty_attrs)
    [ { reg_blocks = blocks } ]

let from_mir_program (prog : mir_program) : module_ =
  { m_ops = List.map convert_body prog.bodies }

(** {1 Verifier} *)

let parse_int_list (s : string) : int list =
  if s = "" then []
  else
    List.filter_map
      (fun x -> int_of_string_opt (String.trim x))
      (String.split_on_char ',' s)

let verify_module ?(legalized = false) (m : module_) : string list =
  let errors = ref [] in
  let err msg = errors := msg :: !errors in
  let verify_region (params : value_id list) (region : region) : unit =
    let defined : (value_id, unit) Hashtbl.t = Hashtbl.create 31 in
    List.iter (fun v -> Hashtbl.replace defined v ()) params;
    let nblocks = List.length region.reg_blocks in
    (* DFS preorder from the entry block: creation order is not execution
       order for match/loop blocks *)
    let ordered =
      let visited : (int, unit) Hashtbl.t = Hashtbl.create 17 in
      let order = ref [] in
      let rec dfs i =
        if i >= 0 && i < nblocks && not (Hashtbl.mem visited i) then begin
          Hashtbl.replace visited i ();
          order := i :: !(order);
          let blk = List.nth region.reg_blocks i in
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
      let reachable = List.rev !(order) in
      reachable
      @ List.filter (fun i -> not (Hashtbl.mem visited i))
          (List.init nblocks (fun i -> i))
    in
    List.iter
      (fun bi ->
        let blk = List.nth region.reg_blocks bi in
        List.iter (fun a -> Hashtbl.replace defined a ()) blk.blk_args;
        let ops = blk.blk_ops in
        List.iteri
          (fun oi op ->
            if not (List.mem op.op_dialect known_dialects) then
              err
                (Printf.sprintf "unknown dialect %s (bb%d op %d)"
                   op.op_dialect bi oi);
            if op.op_dialect = "x.target" && not legalized then
              err
                (Printf.sprintf
                   "x.target op %s before legalisation (bb%d op %d)"
                   (op_qual op) bi oi);
            List.iter
              (fun v ->
                if not (Hashtbl.mem defined v) then
                  err
                    (Printf.sprintf
                       "use of %%%d before definition in %s (bb%d op %d)"
                       v (op_qual op) bi oi))
              op.op_operands;
            List.iter
              (fun v ->
                if Hashtbl.mem defined v then
                  err
                    (Printf.sprintf "%%%d defined twice (SSA) in %s" v
                       (op_qual op));
                Hashtbl.replace defined v ())
              op.op_results;
            let is_last = oi = List.length ops - 1 in
            if is_terminator_name op.op_name && not is_last then
              err
                (Printf.sprintf "terminator %s not last in bb%d" (op_qual op) bi);
            if is_last && not (is_terminator_name op.op_name) then
              err
                (Printf.sprintf "bb%d does not end with a terminator (last op %s)"
                   bi (op_qual op));
            (* terminator argument-count checks *)
            if op.op_name = "goto" then begin
              match attr op "target" with
              | Some ts -> (
                  match int_of_string_opt ts with
                  | Some ti when ti >= 0 && ti < nblocks ->
                      let tb = List.nth region.reg_blocks ti in
                      if List.length tb.blk_args <> List.length op.op_operands
                      then
                        err
                          (Printf.sprintf
                             "goto to bb%d passes %d args, block takes %d"
                             ti (List.length op.op_operands)
                             (List.length tb.blk_args))
                  | _ ->
                      err
                        (Printf.sprintf "goto target '%s' out of range" ts))
              | None -> err "goto without target attribute"
            end;
            if op.op_name = "branch" then begin
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let eac =
                match attr op "else_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let check_side which target_s count =
                match (target_s, int_of_string_opt (match target_s with Some s -> s | None -> "")) with
                | Some _, Some ti when ti >= 0 && ti < nblocks ->
                    let tb = List.nth region.reg_blocks ti in
                    if List.length tb.blk_args <> count then
                      err
                        (Printf.sprintf
                           "branch %s to bb%d passes %d args, block takes %d"
                           which ti count (List.length tb.blk_args))
                | _ -> err (Printf.sprintf "branch %s target out of range" which)
              in
              check_side "then" (attr op "then") tac;
              check_side "else" (attr op "else") eac;
              if List.length op.op_operands <> 1 + tac + eac then
                err "branch operand count mismatch with arg counts"
            end)
          ops)
    ordered
  in
  List.iter
    (fun op ->
      if op.op_dialect = "x.core" && op.op_name = "func" then begin
        let params =
          match attr op "param_values" with
          | Some s -> parse_int_list s
          | None -> []
        in
        List.iter (verify_region params) op.op_regions
      end)
    m.m_ops;
  List.rev !errors

(** {1 Conversion / legalisation} *)

type conversion_target = {
  legal_ops : string list; (** qualified "dialect.name" *)
  legal_dialects : string list;
}

let rewrite_op (op : operation) : operation =
  match (op.op_dialect, op.op_name) with
  | "x.mir", "dup" -> { op with op_dialect = "x.rc"; op_name = "retain" }
  | "x.mir", "drop" -> { op with op_dialect = "x.rc"; op_name = "release" }
  | "x.mir", "reuse" -> { op with op_dialect = "x.rc"; op_name = "reuse" }
  | "x.core", "aggregate_list" | "x.core", "aggregate_record"
  | "x.core", "ctor" ->
      { op with op_dialect = "x.rc"; op_name = "alloc";
        op_attrs = ("alloc_kind", op.op_name) :: op.op_attrs }
  | "x.core", "call" -> (
      match attr op "callee" with
      | Some callee when String.starts_with ~prefix:"effect:" callee ->
          { op with op_dialect = "x.effect"; op_name = "perform";
            op_attrs =
              ("effect_path",
               String.sub callee 7 (String.length callee - 7))
              :: op.op_attrs }
      | _ -> op)
  | _ -> op

let map_ops (f : operation -> operation) (m : module_) : module_ =
  let map_region r =
    { r with
      reg_blocks =
        List.map
          (fun b -> { b with blk_ops = List.map f b.blk_ops })
          r.reg_blocks }
  in
  { m_ops =
      List.map
        (fun op -> { op with op_regions = List.map map_region op.op_regions })
        m.m_ops }

let apply_conversion (target : conversion_target) (m : module_) :
    (module_, string list) result =
  let m' = map_ops rewrite_op m in
  let errors = ref [] in
  let check_op op =
    let q = op_qual op in
    if not (List.mem q target.legal_ops)
       && not (List.mem op.op_dialect target.legal_dialects)
    then
      errors :=
        Printf.sprintf "illegal op %s at %d:%d (no rewrite to target)"
          q op.op_loc.file op.op_loc.start
        :: !errors
  in
  List.iter
    (fun fop ->
      List.iter
        (fun r ->
          List.iter (fun b -> List.iter check_op b.blk_ops) r.reg_blocks)
        fop.op_regions)
    m'.m_ops;
  if !errors = [] then Ok m' else Error (List.rev !errors)

(** Tier1 legal sets: core + rc + abi (after conversion). *)
let tier1_target : conversion_target =
  { legal_ops = [];
    legal_dialects = [ "x.core"; "x.rc"; "x.abi"; "x.effect" ] }

(** {1 Printing} *)

let attrs_to_string (attrs : (string * string) list) : string =
  let sorted = List.sort (fun (a, _) (b, _) -> String.compare a b) attrs in
  String.concat " "
    (List.map (fun (k, v) -> k ^ "=" ^ v) sorted)

let op_to_string (o : operation) : string =
  let attrs = attrs_to_string o.op_attrs in
  let operands =
    String.concat ", " (List.map (fun v -> "%" ^ string_of_int v) o.op_operands)
  in
  let results =
    String.concat ", " (List.map (fun v -> "%" ^ string_of_int v) o.op_results)
  in
  (if results = "" then "" else results ^ " = ")
  ^ op_qual o ^ "(" ^ operands ^ ")"
  ^ (if attrs = "" then "" else " { " ^ attrs ^ " }")

let module_to_string (m : module_) : string =
  let buf = Buffer.create 1024 in
  List.iter
    (fun fop ->
      let name =
        match attr fop "name" with Some n -> n | None -> "<anon>"
      in
      Buffer.add_string buf ("func @" ^ name ^ " {\n");
      List.iter
        (fun r ->
          List.iteri
            (fun i blk ->
              Buffer.add_string buf
                (Printf.sprintf "  bb%d(%s):\n" i
                   (String.concat ", "
                      (List.map (fun v -> "%" ^ string_of_int v) blk.blk_args)));
              List.iter
                (fun op ->
                  Buffer.add_string buf ("    " ^ op_to_string op ^ "\n"))
                blk.blk_ops)
            r.reg_blocks)
        fop.op_regions;
      Buffer.add_string buf "}\n")
    m.m_ops;
  Buffer.contents buf

(** Pass manager (section 5.6.6). *)
type xir_pass = {
  pname : string;
  prun : module_ -> (module_, string list) result;
}

let run_pipeline (verify_each : bool) (passes : xir_pass list) (m : module_) :
    (module_, string list) result =
  let rec loop m = function
    | [] -> Ok m
    | p :: rest -> (
        match p.prun m with
        | Error _ as e -> e
        | Ok m' ->
            if verify_each && verify_module m' <> [] then
              Error (verify_module m')
            else loop m' rest)
  in
  loop m passes
