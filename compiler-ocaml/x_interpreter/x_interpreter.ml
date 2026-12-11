(** FIR interpreter (XCA2 section 5.13, ADR-015): the semantic oracle.

    Execution is layered interpreter-first: this interpreter runs FIR
    directly and is the reference against which every AOT backend is
    differentially tested (section 10.3).  JIT is explicitly reserved,
    not implemented (same ADR).

    Values are immutable OCaml values; mutable X bindings are cells, and
    closures capture cells (so counter closures work).  [println] appends
    to a captured output buffer (and echoes to stdout when configured),
    which makes interpreter runs testable without a terminal.  Errors
    are values: [return] unwinds via an exception caught at the call
    boundary, and [?] propagation likewise. *)

open X_base
open X_semantic
open X_syntax

type value =
  | V_unit
  | V_bool of bool
  | V_int of int
  | V_float of float
  | V_string of string
  | V_char of char
  | V_list of value list ref
  | V_tuple of value list
  | V_record of string * (string * value) list
  | V_ctor of string * value list
  | V_closure of closure_data
  | V_builtin of string

and closure_data = {
  cl_params : string list;
  cl_body : fir;
  cl_env : (string * value ref) list;
}

exception Return_with of value
exception Break_loop
exception Continue_loop
exception Propagate of value
exception Runtime_error of string

type cell = value ref
type env = (string * cell) list

type state = {
  functions : (string, fir_body) Hashtbl.t;
  globals : (string, cell) Hashtbl.t;
  outputs : string list ref;
  partial : string ref; (** current unfinished print line *)
  echo : bool;
}

type run_result = {
  outputs : string list;
  result : value;
  error : string option;
}

let string_of_float_value (v : float) : string =
  let s = string_of_float v in
  if String.length s > 0 && s.[String.length s - 1] = '.'
  then String.sub s 0 (String.length s - 1)
  else s

let rec value_to_string (v : value) : string =
  match v with
  | V_unit -> "()"
  | V_bool b -> string_of_bool b
  | V_int i -> string_of_int i
  | V_float f -> string_of_float_value f
  | V_string s -> s
  | V_char c -> String.make 1 c
  | V_list vs -> "[" ^ String.concat ", " (List.map value_to_string !vs) ^ "]"
  | V_tuple vs -> "(" ^ String.concat ", " (List.map value_to_string vs) ^ ")"
  | V_record (n, fs) ->
      n ^ " { "
      ^ String.concat ", "
          (List.map (fun (k, v) -> k ^ ": " ^ value_to_string v) fs)
      ^ " }"
  | V_ctor (n, []) -> n
  | V_ctor (n, args) ->
      n ^ "(" ^ String.concat ", " (List.map value_to_string args) ^ ")"
  | V_closure _ -> "<function>"
  | V_builtin n -> "<builtin " ^ n ^ ">"

let rec value_equal (a : value) (b : value) : bool =
  match (a, b) with
  | V_int x, V_float y -> float_of_int x = y
  | V_float x, V_int y -> x = float_of_int y
  | V_float x, V_float y -> x = y
  | V_list xs, V_list ys ->
      List.length !xs = List.length !ys
      && List.for_all2 value_equal !xs !ys
  | V_tuple xs, V_tuple ys ->
      List.length xs = List.length ys
      && List.for_all2 value_equal xs ys
  | V_record (n, xs), V_record (m, ys) ->
      n = m && List.length xs = List.length ys
      && List.for_all2 (fun (k1, v1) (k2, v2) -> k1 = k2 && value_equal v1 v2) xs ys
  | V_ctor (n, xs), V_ctor (m, ys) ->
      n = m && List.length xs = List.length ys
      && List.for_all2 value_equal xs ys
  | V_closure _, V_closure _ -> false
  | V_builtin x, V_builtin y -> x = y
  | _ -> a = b

let is_truthy = function
  | V_bool b -> b
  | V_int i -> i <> 0
  | V_unit -> false
  | v -> raise (Runtime_error ("expected boolean, found " ^ value_to_string v))

let emit_output (st : state) (line : string) : unit =
  (* println completes the current partial line (from print pieces) *)
  let full = !(st.partial) ^ line in
  st.partial := "";
  st.outputs := full :: !(st.outputs);
  if st.echo then (
    print_string full;
    print_newline ();
    flush stdout)

let emit_piece (st : state) (piece : string) : unit =
  (* print appends without a newline; echoing happens when the line is
     completed by println (or flushed at program end), so pieces are
     not echoed twice *)
  st.partial := !(st.partial) ^ piece

let lookup_cell_in (st : state) (env : env) (name : string) : cell option =
  match List.assoc_opt name env with
  | Some c -> Some c
  | None -> Hashtbl.find_opt st.globals name

let lookup_value (st : state) (env : env) (name : string) : value option =
  match lookup_cell_in st env name with Some c -> Some !c | None -> None

let last_component (path : string) : string =
  match List.rev (String.split_on_char '.' path) with
  | x :: _ -> x
  | [] -> path

(** Expand [$name] and [${name}] interpolation in string literals. *)
let expand_interpolation (st : state) (env : env) (s : string) : string =
  let n = String.length s in
  let buf = Buffer.create n in
  let i = ref 0 in
  let is_ident c =
    (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
    || (c >= '0' && c <= '9') || c = '_'
  in
  while !i < n do
    let c = s.[!i] in
    if c = '$' && !i + 1 < n && s.[!i + 1] = '{' then begin
      let j = ref (!i + 2) in
      while !j < n && s.[!j] <> '}' do
        incr j
      done;
      let name = String.sub s (!i + 2) (!j - (!i + 2)) in
      (match lookup_value st env name with
       | Some v -> Buffer.add_string buf (value_to_string v)
       | None -> Buffer.add_string buf ("${" ^ name ^ "}"));
      i := !j + 1
    end else if c = '$' && !i + 1 < n && is_ident s.[!i + 1] then begin
      let j = ref (!i + 1) in
      while !j < n && is_ident s.[!j] do
        incr j
      done;
      let name = String.sub s (!i + 1) (!j - (!i + 1)) in
      (match lookup_value st env name with
       | Some v -> Buffer.add_string buf (value_to_string v)
       | None -> Buffer.add_string buf ("$" ^ name));
      i := !j
    end else begin
      Buffer.add_char buf c;
      incr i
    end
  done;
  Buffer.contents buf

let rec match_pattern (pat : pattern) (v : value) :
    (string * value) list option =
  match pat.pat with
  | P_wild -> Some []
  | P_var name -> Some [ (name, v) ]
  | P_lit l ->
      let lv =
        match l with
        | L_int i -> V_int i
        | L_float f -> V_float f
        | L_string s -> V_string s
        | L_char c -> V_char c
        | L_bool b -> V_bool b
        | L_unit -> V_unit
      in
      if value_equal v lv then Some [] else None
  | P_ctor (name, args) -> (
      let want = last_component name in
      match v with
      | V_ctor (vname, vargs) ->
          if last_component vname <> want then None
          else if List.length vargs <> List.length args then None
          else
            let rec go acc = function
              | [], [] -> Some (List.rev acc)
              | p :: ps, a :: as_ -> (
                  match match_pattern p a with
                  | Some binds -> go (binds @ acc) (ps, as_)
                  | None -> None)
              | _ -> None
            in
            go [] (args, vargs)
      | V_record (rname, fields) ->
          if last_component rname <> want then None
          else if List.length fields <> List.length args then None
          else
            let rec go acc = function
              | [], [] -> Some (List.rev acc)
              | p :: ps, (_, a) :: as_ -> (
                  match match_pattern p a with
                  | Some binds -> go (binds @ acc) (ps, as_)
                  | None -> None)
              | _ -> None
            in
            go [] (args, fields)
      | _ -> None)
  | P_tuple ps -> (
      match v with
      | V_tuple vs when List.length vs = List.length ps ->
          let rec go acc = function
            | [], [] -> Some (List.rev acc)
            | p :: rest, a :: as_ -> (
                match match_pattern p a with
                | Some b -> go (b @ acc) (rest, as_)
                | None -> None)
            | _ -> None
          in
          go [] (ps, vs)
      | _ -> None)
  | P_list ps -> (
      match v with
      | V_list vs when List.length !vs = List.length ps ->
          let rec go acc = function
            | [], [] -> Some (List.rev acc)
            | p :: rest, a :: as_ -> (
                match match_pattern p a with
                | Some b -> go (b @ acc) (rest, as_)
                | None -> None)
            | _ -> None
          in
          go [] (ps, !vs)
      | _ -> None)
  | P_or ps ->
      let rec try_all = function
        | [] -> None
        | p :: rest -> (
            match match_pattern p v with
            | Some _ as s -> s
            | None -> try_all rest)
      in
      try_all ps

let numeric_binop (op : string) (a : value) (b : value) : value =
  match (a, b) with
  | V_int x, V_int y -> (
      match op with
      | "+" -> V_int (x + y)
      | "-" -> V_int (x - y)
      | "*" -> V_int (x * y)
      | "/" ->
          if y = 0 then raise (Runtime_error "integer division by zero")
          else V_int (x / y)
      | "%" ->
          if y = 0 then raise (Runtime_error "integer division by zero")
          else V_int (x mod y)
      | _ -> raise (Runtime_error ("bad integer op " ^ op)))
  | _ ->
      let xf =
        match a with
        | V_int i -> float_of_int i
        | V_float f -> f
        | _ -> raise (Runtime_error ("non-numeric operand to " ^ op))
      in
      let yf =
        match b with
        | V_int i -> float_of_int i
        | V_float f -> f
        | _ -> raise (Runtime_error ("non-numeric operand to " ^ op))
      in
      (match op with
       | "+" -> V_float (xf +. yf)
       | "-" -> V_float (xf -. yf)
       | "*" -> V_float (xf *. yf)
       | "/" -> V_float (xf /. yf)
       | "%" -> V_float (mod_float xf yf)
       | _ -> raise (Runtime_error ("bad numeric op " ^ op)))

let rec eval (st : state) (env : env) (f : fir) : value =
  match f.fkind with
  | F_lit (L_int v) -> V_int v
  | F_lit (L_float v) -> V_float v
  | F_lit (L_string s) -> V_string (expand_interpolation st env s)
  | F_lit (L_char c) -> V_char c
  | F_lit (L_bool b) -> V_bool b
  | F_lit L_unit -> V_unit
  | F_local name | F_global name -> (
      match lookup_value st env name with
      | Some v -> v
      | None -> raise (Runtime_error ("unresolved name at runtime: " ^ name)))
  | F_function name ->
      if List.mem name [ "println"; "print"; "panic" ] then V_builtin name
      else V_builtin name
  | F_ctor name -> V_ctor (name, [])
  | F_binop (op, l, r) -> eval_binop st env op l r
  | F_unop (op, v) -> (
      let val_ = eval st env v in
      match (op, val_) with
      | "-", V_int i -> V_int (-i)
      | "-", V_float x -> V_float (-.x)
      | "!", V_bool b -> V_bool (not b)
      | "~", V_int i -> V_int (lnot i)
      | "await", _ -> val_
      | _ ->
          raise
            (Runtime_error
               (Printf.sprintf "bad unary %s on %s" op (value_to_string val_))))
  | F_call c -> eval_call st env c
  | F_field (base, field) ->
      let bv = eval st env base in
      field_value bv field
  | F_index (base, idx) ->
      let bv = eval st env base and iv = eval st env idx in
      (match (bv, iv) with
       | V_list vs, V_int i ->
           if i < 0 || i >= List.length !vs then
             raise (Runtime_error "list index out of bounds")
           else List.nth !vs i
       | V_string s, V_int i ->
           if i < 0 || i >= String.length s then
             raise (Runtime_error "string index out of bounds")
           else V_char s.[i]
       | V_tuple vs, V_int i -> List.nth vs i
       | _ ->
           raise
             (Runtime_error
                (Printf.sprintf "cannot index %s" (value_to_string bv))))
  | F_list es -> V_list (ref (List.map (eval st env) es))
  | F_tuple es -> V_tuple (List.map (eval st env) es)
  | F_record (name, fields) ->
      V_record
        ( last_component name,
          List.map (fun (n, v) -> (n, eval st env v)) fields )
  | F_let _ ->
      (* handled by block sequencing; standalone let evaluates its init *)
      (match f.fkind with
       | F_let (_, _, Some init) -> ignore (eval st env init); V_unit
       | _ -> V_unit)
  | F_assign (target, value_f) -> assign_value st env target (eval st env value_f)
  | F_assign_op (op, target, value_f) ->
      let current = eval st env target and delta = eval st env value_f in
      let new_value = eval_binop_values op current delta in
      assign_value st env target new_value
  | F_block stmts -> eval_block st env stmts
  | F_if (cond, then_e, else_e) ->
      if is_truthy (eval st env cond) then eval st env then_e
      else (
        match else_e with Some e -> eval st env e | None -> V_unit)
  | F_match (scrut, arms, _) ->
      let sv = eval st env scrut in
      let rec try_arms = function
        | [] ->
            raise
              (Runtime_error
                 (Printf.sprintf "no match arm matched %s" (value_to_string sv)))
        | arm :: rest -> (
            match match_pattern arm.fa_pat sv with
            | None -> try_arms rest
            | Some binds ->
                let env' =
                  List.fold_left
                    (fun e (n, v) -> (n, ref v) :: e)
                    env binds
                in
                let guard_ok =
                  match arm.fa_guard with
                  | Some g -> is_truthy (eval st env' g)
                  | None -> true
                in
                if guard_ok then eval st env' arm.fa_body else try_arms rest)
      in
      try_arms arms
  | F_while (cond, body) ->
      let count = ref 0 in
      let rec loop () =
        if is_truthy (eval st env cond) then begin
          (try ignore (eval st env body)
           with Continue_loop -> ());
          incr count;
          if !count > 10_000_000 then
            raise (Runtime_error "while iteration limit exceeded");
          loop ()
        end else V_unit
      in
      (try loop () with Break_loop -> V_unit)
  | F_for (name, iter, body) ->
      let iv = eval st env iter in
      let elems =
        match iv with
        | V_list vs -> !vs
        | V_string s ->
            List.init (String.length s) (fun i -> V_char s.[i])
        | _ ->
            raise
              (Runtime_error
                 (Printf.sprintf "for over non-list %s" (value_to_string iv)))
      in
      (try
         List.iter
           (fun el ->
             let env' = (name, ref el) :: env in
             (try ignore (eval st env' body)
              with Continue_loop -> ()))
           elems
       with Break_loop -> ());
      V_unit
  | F_lambda (params, _, body, captures) ->
      let captured =
        List.filter (fun (n, _) -> List.mem n captures) env
      in
      V_closure
        { cl_params = List.map fst params; cl_body = body; cl_env = captured }
  | F_range (lo, hi, incl) ->
      let lov = eval st env lo and hiv = eval st env hi in
      (match (lov, hiv) with
       | V_int a, V_int b ->
           let limit = if incl then b else b - 1 in
           let rec build x acc =
             if a <= limit then
               if x <= limit then build (x + 1) (V_int x :: acc) else List.rev acc
             else if x >= limit then build (x - 1) (V_int x :: acc)
             else List.rev acc
           in
           V_list (ref (build a []))
       | _ -> raise (Runtime_error "range bounds must be integers"))
  | F_try v -> (
      let val_ = eval st env v in
      match val_ with
      | V_ctor ("Err", _) -> raise (Propagate val_)
      | V_ctor ("None", []) -> raise (Propagate val_)
      | V_ctor ("Some", [ inner ]) -> inner
      | V_ctor ("Ok", [ inner ]) -> inner
      | _ -> val_)
  | F_cast (v, ty) ->
      let val_ = eval st env v in
      cast_value val_ ty
  | F_effect_op (eff, op, _, args) -> eval_effect st env eff op args
  | F_return None -> raise (Return_with V_unit)
  | F_return (Some v) -> raise (Return_with (eval st env v))
  | F_break _ -> raise Break_loop
  | F_continue _ -> raise Continue_loop
  | F_given_marker (_, body) -> eval st env body
  | F_borrow (place_name, _) -> (
      match lookup_value st env place_name with
      | Some v -> v
      | None -> V_unit)
  | F_error msg -> raise (Runtime_error ("error node: " ^ msg))

and eval_block (st : state) (env : env) (stmts : fir list) : value =
  let env_ref = ref env in
  let last = ref V_unit in
  List.iter
    (fun stmt ->
      match stmt.fkind with
      | F_let (_, name, init) ->
          let v =
            match init with Some i -> eval st !env_ref i | None -> V_unit
          in
          env_ref := (name, ref v) :: !env_ref;
          last := V_unit
      | F_assign _ | F_assign_op _ ->
          last := eval st !env_ref stmt
      | _ -> last := eval st !env_ref stmt)
    stmts;
  !last

and eval_binop (st : state) (env : env) (op : string) (l : fir) (r : fir) :
    value =
  match op with
  | "&&" ->
      let lv = eval st env l in
      if not (is_truthy lv) then V_bool false
      else V_bool (is_truthy (eval st env r))
  | "||" ->
      let lv = eval st env l in
      if is_truthy lv then V_bool true
      else V_bool (is_truthy (eval st env r))
  | "??" ->
      let lv = eval st env l in
      (match lv with
       | V_ctor ("Some", [ inner ]) -> inner
       | V_ctor ("None", []) -> eval st env r
       | V_unit -> eval st env r
       | _ -> lv)
  | _ ->
      let lv = eval st env l and rv = eval st env r in
      eval_binop_values op lv rv

and eval_binop_values (op : string) (lv : value) (rv : value) : value =
  match op with
  | "+" | "++" -> (
      match (lv, rv) with
      | V_string _, _ -> V_string (value_to_string lv ^ value_to_string rv)
      | _, V_string _ -> V_string (value_to_string lv ^ value_to_string rv)
      | V_list xs, V_list ys -> V_list (ref (!xs @ !ys))
      | V_int _, V_int _ -> numeric_binop op lv rv
      | _ -> numeric_binop op lv rv)
  | "-" | "*" | "/" | "%" -> numeric_binop op lv rv
  | "==" -> V_bool (value_equal lv rv)
  | "!=" -> V_bool (not (value_equal lv rv))
  | "<" | "<=" | ">" | ">=" -> V_bool (compare_values op lv rv)
  | "&&" -> V_bool (is_truthy lv && is_truthy rv)
  | "||" -> V_bool (is_truthy lv || is_truthy rv)
  | _ -> raise (Runtime_error ("unknown operator " ^ op))

and compare_values (op : string) (lv : value) (rv : value) : bool =
  let cmp =
    match (lv, rv) with
    | V_int a, V_int b -> compare a b
    | V_float a, V_float b -> compare a b
    | V_int a, V_float b -> compare (float_of_int a) b
    | V_float a, V_int b -> compare a (float_of_int b)
    | V_string a, V_string b -> String.compare a b
    | V_char a, V_char b -> compare a b
    | _ ->
        raise
          (Runtime_error
             (Printf.sprintf "cannot compare %s and %s (%s)"
                (value_to_string lv) (value_to_string rv) op))
  in
  match op with
  | "<" -> cmp < 0
  | "<=" -> cmp <= 0
  | ">" -> cmp > 0
  | ">=" -> cmp >= 0
  | _ -> false

and field_value (bv : value) (field : string) : value =
  match bv with
  | V_record (_, fields) -> (
      match List.assoc_opt field fields with
      | Some v -> v
      | None ->
          raise (Runtime_error ("record has no field '" ^ field ^ "'")))
  | V_ctor (_, [ inner ]) -> field_value inner field
  | V_list vs when field = "length" || field = "count" ->
      V_int (List.length !vs)
  | V_string s when field = "length" || field = "count" ->
      V_int (String.length s)
  | _ ->
      raise
        (Runtime_error
           (Printf.sprintf "field '%s' on %s" field (value_to_string bv)))

and assign_value (st : state) (env : env) (target : fir) (v : value) : value =
  match target.fkind with
  | F_local name | F_global name -> (
      match lookup_cell_in st env name with
      | Some cell -> cell := v; V_unit
      | None -> raise (Runtime_error ("assign to unresolved '" ^ name ^ "'")))
  | F_field (base, field) -> (
      (* mutate the containing variable's record in its cell *)
      match base.fkind with
      | F_local name | F_global name -> (
          match lookup_cell_in st env name with
          | Some cell -> (
              match !cell with
              | V_record (n, fields) ->
                  let fields' =
                    List.map
                      (fun (k, old) -> if k = field then (k, v) else (k, old))
                      fields
                  in
                  cell := V_record (n, fields');
                  V_unit
              | _ -> raise (Runtime_error "field assign on non-record"))
          | None -> raise (Runtime_error "field assign to unresolved"))
      | _ -> ignore (eval st env target); V_unit)
  | F_index (base, idx) -> (
      let iv = eval st env idx in
      match base.fkind with
      | F_local name | F_global name -> (
          match (lookup_cell_in st env name, iv) with
          | Some cell, V_int i -> (
              match !cell with
              | V_list vsr ->
                  vsr :=
                    List.mapi (fun j el -> if j = i then v else el) !vsr;
                  ignore cell;
                  V_unit
              | _ -> raise (Runtime_error "index assign on non-list"))
          | _ -> raise (Runtime_error "index assign"))
      | _ -> ignore (eval st env base); V_unit)
  | _ -> raise (Runtime_error "invalid assignment target")

and call_function (st : state) (name : string) (args : value list) : value =
  match name with
  | "println" ->
      let line =
        match args with
        | [] -> ""
        | _ -> String.concat " " (List.map value_to_string args)
      in
      emit_output st line;
      V_unit
  | "print" ->
      emit_piece st (String.concat "" (List.map value_to_string args));
      V_unit
  | "sqrt" | "floor" | "fabs" ->
      let x =
        match args with
        | V_float f :: _ -> f
        | V_int i :: _ -> float_of_int i
        | _ -> raise (Runtime_error (name ^ " expects a number"))
      in
      V_float
        (match name with
         | "sqrt" -> Float.sqrt x
         | "floor" -> Float.floor x
         | _ -> abs_float x)
  | "read_line" ->
      (match input_line stdin with
       | line -> V_string line
       | exception End_of_file -> V_string "")
  | "panic" ->
      raise
        (Runtime_error
           ("panic: "
            ^ (match args with [] -> "" | x :: _ -> value_to_string x)))
  | _ -> (
      match Hashtbl.find_opt st.functions name with
      | None -> raise (Runtime_error ("undefined function '" ^ name ^ "'"))
      | Some body ->
          let params = List.map fst body.fb_params in
          if List.length args > List.length params then
            raise
              (Runtime_error
                 (Printf.sprintf "arity mismatch calling %s: %d args for %d params"
                    name (List.length args) (List.length params)));
          let env' =
            List.mapi
              (fun i pname ->
                let v =
                  try List.nth args i with _ -> V_unit
                in
                (pname, ref v))
              params
          in
          (try eval st env' body.fb_body
           with
           | Return_with v -> v
           | Propagate v -> v
           | Break_loop | Continue_loop ->
               raise (Runtime_error "break/continue outside a loop")))

and apply_closure (st : state) (cl : closure_data) (args : value list) : value =
  if List.length args > List.length cl.cl_params then
    raise (Runtime_error "arity mismatch calling closure");
  let env' =
    List.mapi
      (fun i pname ->
        let v = try List.nth args i with _ -> V_unit in
        (pname, ref v))
      cl.cl_params
    @ cl.cl_env
  in
  (try eval st env' cl.cl_body
   with
   | Return_with v -> v
   | Propagate v -> v
   | Break_loop | Continue_loop ->
       raise (Runtime_error "break/continue outside a loop"))

and eval_call (st : state) (env : env) c : value =
  let arg_values = List.map (eval st env) c.fc_args in
  match c.fc_callee.fkind with
  | F_function name -> call_function st name arg_values
  | F_ctor name -> V_ctor (last_component name, arg_values)
  | F_field (base, field) ->
      (* Enum.Variant(args) is a constructor call, not a method call:
         the base is a type name, not a value. *)
      let is_ctor_call =
        match base.fkind with
        | F_local type_name | F_global type_name ->
            type_name <> ""
            && type_name.[0] >= 'A' && type_name.[0] <= 'Z'
        | _ -> false
      in
      if is_ctor_call then V_ctor (field, arg_values)
      else eval_method st env base field arg_values
  | F_local name | F_global name -> (
      match lookup_value st env name with
      | Some (V_closure cl) -> apply_closure st cl arg_values
      | Some (V_builtin bname) -> call_function st bname arg_values
      | Some _ -> raise (Runtime_error ("value is not callable: " ^ name))
      | None -> call_function st name arg_values)
  | _ -> (
      let fv = eval st env c.fc_callee in
      match fv with
      | V_closure cl -> apply_closure st cl arg_values
      | V_builtin bname -> call_function st bname arg_values
      | _ -> raise (Runtime_error "callee is not a function"))

and eval_method (st : state) (env : env) (base : fir) (field : string)
    (args : value list) : value =
  (* push/append on a variable mutates its cell *)
  if (field = "push" || field = "append") && List.length args = 1 then begin
    match base.fkind with
    | F_local name | F_global name -> (
        match lookup_cell_in st env name with
        | Some cell -> (
            match !cell with
            | V_list vsr ->
                vsr := !vsr @ args;
                ignore cell;
                V_unit
            | _ -> raise (Runtime_error "push on non-list"))
        | None -> raise (Runtime_error "push on unresolved"))
    | _ ->
        let bv = eval st env base in
        (match bv with
         | V_list vsr -> vsr := !vsr @ args; V_list vsr
         | _ -> raise (Runtime_error "push on non-list"))
  end else begin
    let bv = eval st env base in
    match field with
    | "add_context" -> (
        let ctx_str =
          match args with [] -> "" | x :: _ -> value_to_string x
        in
        (match bv with
         | V_ctor ("Err", [ inner ]) ->
             let inner' =
               match inner with
               | V_record (n, fields) ->
                   let fields' =
                     List.map
                       (fun (k, v) ->
                         if k = "message" then
                           (k, V_string (value_to_string v ^ ": " ^ ctx_str))
                         else (k, v))
                       fields
                   in
                   V_record (n, fields')
               | V_string s -> V_string (s ^ ": " ^ ctx_str)
               | other -> other
             in
             V_ctor ("Err", [ inner' ])
         | _ -> bv))
    | "length" | "count" | "size" ->
        (match bv with
         | V_list vs -> V_int (List.length !vs)
         | V_string s -> V_int (String.length s)
         | _ -> raise (Runtime_error ("length on " ^ value_to_string bv)))
    | "to_string" -> V_string (value_to_string bv)
    | "uppercase" | "upper" ->
        (match bv with
         | V_string s -> V_string (String.uppercase_ascii s)
         | _ -> raise (Runtime_error "uppercase on non-string"))
    | "lowercase" | "lower" ->
        (match bv with
         | V_string s -> V_string (String.lowercase_ascii s)
         | _ -> raise (Runtime_error "lowercase on non-string"))
    | "trim" ->
        (match bv with
         | V_string s -> V_string (String.trim s)
         | _ -> raise (Runtime_error "trim on non-string"))
    | _ ->
        (* field access followed by a call on the field value *)
        let fv = field_value bv field in
        (match fv with
         | V_closure cl -> apply_closure st cl args
         | V_builtin b -> call_function st b args
         | _ ->
             raise
               (Runtime_error
                  (Printf.sprintf "unknown method '%s' on %s" field
                     (value_to_string bv))))
  end

and cast_value (v : value) (ty : ty) : value =
  match prune ty with
  | T_string -> V_string (value_to_string v)
  | T_int -> (
      match v with
      | V_int i -> V_int i
      | V_float f -> V_int (int_of_float f)
      | V_string s -> (
          match int_of_string_opt (String.trim s) with
          | Some i -> V_int i
          | None -> raise (Runtime_error ("cannot cast string to integer: " ^ s)))
      | V_bool b -> V_int (if b then 1 else 0)
      | V_char c -> V_int (Char.code c)
      | _ -> v)
  | T_float -> (
      match v with
      | V_float f -> V_float f
      | V_int i -> V_float (float_of_int i)
      | V_string s -> (
          match float_of_string_opt (String.trim s) with
          | Some f -> V_float f
          | None -> raise (Runtime_error ("cannot cast string to float: " ^ s)))
      | _ -> v)
  | T_char -> (
      match v with
      | V_char c -> V_char c
      | V_int i -> V_char (Char.chr (i land 0xff))
      | V_string s -> if String.length s > 0 then V_char s.[0] else V_char '\000'
      | _ -> v)
  | T_bool -> V_bool (is_truthy v)
  | _ -> v

and eval_effect (st : state) (env : env) (eff : string) (op : string)
    (arg_firs : fir list) : value =
  let args = List.map (eval st env) arg_firs in
  match (eff, op) with
  | "IO", ("println" | "puts" | "printf") ->
      emit_output st
        (String.concat " " (List.map value_to_string args));
      V_unit
  | "IO", "print" ->
      emit_piece st (String.concat "" (List.map value_to_string args));
      V_unit
  | "IO", ("read_line" | "readLine" | "readline") ->
      (match input_line stdin with
       | line -> V_string line
       | exception End_of_file -> V_string "")
  | "Async", ("await" | "sleep") -> (
      match args with [] -> V_unit | x :: _ -> x)
  | _ ->
      if op = "println" || op = "print" then (
        emit_output st
          (String.concat " " (List.map value_to_string args));
        V_unit)
      else
        (match args with [] -> V_unit | x :: _ -> x)

(** {1 Program entry} *)

let run_program ?(echo = false) ?(call_main = true) (prog : fir_program) :
    run_result =
  let functions = Hashtbl.create 31 in
  List.iter
    (fun b -> Hashtbl.replace functions b.fb_owner b)
    prog.fp_functions;
  let st : state =
    { functions; globals = Hashtbl.create 31; outputs = ref [];
      partial = ref ""; echo }
  in
  Hashtbl.replace st.globals "println" (ref (V_builtin "println"));
  Hashtbl.replace st.globals "print" (ref (V_builtin "print"));
  let error : string option ref = ref None in
  let result : value ref = ref V_unit in
  (try
     List.iter
       (fun (name, _, init) ->
         let v =
           match init with Some f -> eval st [] f | None -> V_unit
         in
         Hashtbl.replace st.globals name (ref v))
       prog.fp_globals;
     List.iter
       (fun stmt ->
         try result := eval st [] stmt
         with Return_with v -> result := v)
       prog.fp_statements;
     if call_main && Hashtbl.mem functions "main" then
       result := call_function st "main" []
   with
   | Runtime_error msg -> error := Some msg
   | Propagate v ->
       result := v;
       error := Some ("propagated: " ^ value_to_string v));
  { outputs =
        List.rev !(st.outputs)
        @ (if !(st.partial) = "" then [] else [ !(st.partial) ]);
    result = !result; error = !error }

let run_program_no_main (prog : fir_program) : run_result =
  run_program ~call_main:false prog
