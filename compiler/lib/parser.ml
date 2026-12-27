(* Recursive-descent parser for the X language. *)

open Ast
open Lexer

type state = { toks : token array; mutable i : int; mutable stop_is : bool;
               exported_positions : (int * int, unit) Hashtbl.t }

let make toks =
  { toks = Array.of_list toks; i = 0; stop_is = false;
    exported_positions = Hashtbl.create 7 }
let raw_peek p = p.toks.(p.i)
let peek p = raw_peek p
let pos_of p = (peek p).pos
let peek_n p n =
  let j = p.i + n in
  if j < Array.length p.toks then p.toks.(j) else p.toks.(Array.length p.toks - 1)
let advance p = let t = p.toks.(p.i) in if p.i < Array.length p.toks - 1 then p.i <- p.i + 1; t
let is_op p s = match (peek p).kind with Op x -> x = s | _ -> false
let is_kw p s = match (peek p).kind with Kw x -> x = s | _ -> false
let is_ident p = match (peek p).kind with Ident _ -> true | _ -> false
let accept_op p s = if is_op p s then (ignore (advance p); true) else false
let accept_kw p s = if is_kw p s then (ignore (advance p); true) else false

let unexpected p expected =
  let t = peek p in
  error t.pos
    (Printf.sprintf "expected %s here, but found %s" expected (describe_token t))

let expect_op p s =
  if is_op p s then ignore (advance p)
  else unexpected p ("`" ^ s ^ "`")

let expect_kw p s =
  if is_kw p s then ignore (advance p)
  else unexpected p ("keyword `" ^ s ^ "`")

let expect_ident p =
  match (peek p).kind with
  | Ident s -> ignore (advance p); s
  | _ -> unexpected p "an identifier"

let expect_member_name p =
  match (peek p).kind with
  | Ident s | Kw s -> ignore (advance p); s
  | _ -> unexpected p "a member name"

let skip_seps p =
  let n = ref 0 in
  while (match (peek p).kind with Sep -> true | _ -> false) do
    ignore (advance p);
    incr n
  done;
  !n

let require_sep p what =
  if (match (peek p).kind with Sep -> true | _ -> false) then ignore (skip_seps p)
  else if (match (peek p).kind with Eof -> true | _ -> false) then ()
  else if is_op p "}" then ()
  else unexpected p ("a new line or `;` after " ^ what)

let skip_seps_and_commas p =
  let keep = ref true in
  while !keep do
    match (peek p).kind with
    | Sep -> ignore (advance p)
    | Op "," -> ignore (advance p)
    | _ -> keep := false
  done

(* Parse a `>` closing a type argument list, splitting `>>` when necessary. *)
let expect_gt p =
  match (peek p).kind with
  | Op ">" -> ignore (advance p)
  | Op ">>" ->
      (* Leave one `>` in place for the enclosing type argument list. *)
      p.toks.(p.i) <- { (peek p) with kind = Op ">" }
  | Op ">=" ->
      error (pos_of p) "expected `>` to close the type arguments, found `>=`"
  | _ -> unexpected p "`>` to close type arguments"

let rec parse_type p = parse_union_type p

and parse_union_type p =
  let first = parse_primary_type p in
  let parts = ref [ first ] in
  while accept_op p "|" do
    parts := parse_primary_type p :: !parts
  done;
  match List.rev !parts with
  | [ t ] -> t
  | ts -> TUnion ts

and parse_primary_type p =
  match (peek p).kind with
  | Kw "function" ->
      ignore (advance p);
      expect_op p "(";
      let args = parse_type_list p ")" in
      expect_op p ")";
      let ret =
        if accept_op p "->" then parse_type p else TBasic "unit"
      in
      TFunc (args, ret)
  | Op "(" ->
      ignore (advance p);
      if accept_op p ")" then TBasic "unit"
      else begin
        let first = parse_type p in
        if accept_op p "," then begin
          let more = ref [] in
          let loop = ref true in
          while !loop do
            if is_op p ")" then loop := false
            else begin
              more := parse_type p :: !more;
              if not (accept_op p ",") then loop := false
            end
          done;
          expect_op p ")";
          TTuple (first :: List.rev !more)
        end else begin
          expect_op p ")";
          first
        end
      end
  | Op "[" ->
      ignore (advance p);
      let elem = parse_type p in
      if accept_op p ";" then begin
        let n =
          match (peek p).kind with
          | Int n when n >= 0L && n <= Int64.of_int max_int -> ignore (advance p); Int64.to_int n
          | _ -> unexpected p "an integer array length"
        in
        expect_op p "]";
        TArray (elem, n)
      end else begin
        expect_op p "]";
        TList elem
      end
  | Op "{" ->
      ignore (advance p);
      let k = parse_type p in
      expect_op p ":";
      let v = parse_type p in
      expect_op p "}";
      TMap (k, v)
  | Ident "Channel" when (match (peek_n p 1).kind with Op "<" -> true | _ -> false) ->
      ignore (advance p);
      expect_op p "<";
      let dir =
        match (peek p).kind, (peek_n p 1).kind with
        | Ident ("send" as d), Op ":" -> ignore (advance p); ignore (advance p); Some d
        | Ident ("receive" as d), Op ":" -> ignore (advance p); ignore (advance p); Some d
        | _ -> None
      in
      let elem = parse_type p in
      expect_gt p;
      TChannel (elem, dir)
  | Kw "any" ->
      (* `any` is the dynamic top type: annotations impose no static
         constraint and values keep their runtime representation. *)
      ignore (advance p);
      TInfer
  | Ident name ->
      ignore (advance p);
      let buf = Buffer.create (String.length name) in
      Buffer.add_string buf name;
      while is_op p "." do
        ignore (advance p);
        let seg = expect_member_name p in
        Buffer.add_char buf '.';
        Buffer.add_string buf seg
      done;
      let full = Buffer.contents buf in
      let args =
        if is_op p "<" then begin
          ignore (advance p);
          let args = parse_type_list p ">" in
          expect_gt p;
          args
        end else []
      in
      if List.mem name basic_types && args = [] then TBasic name
      else TNamed (full, args)
  | _ -> unexpected p "a type"

and parse_type_list p closer =
  let args = ref [] in
  if is_op p closer then []
  else begin
    let loop = ref true in
    while !loop do
      args := parse_type p :: !args;
      if accept_op p "," then begin
        if is_op p closer then loop := false
      end else loop := false
    done;
    List.rev !args
  end

and parse_type_params p =
  if accept_op p "<" then begin
    let names = ref [] in
    let loop = ref true in
    while !loop && not (is_op p ">") && not (match (peek p).kind with Op ">>" -> true | _ -> false) do
      names := expect_ident p :: !names;
      if not (accept_op p ",") then loop := false
    done;
    expect_gt p;
    List.rev !names
  end else []

and parse_where_clause p =
  if accept_kw p "where" then begin
    let constraints = ref [] in
    let loop = ref true in
    while !loop do
      let cpos = pos_of p in
      let param = expect_ident p in
      expect_op p ":";
      let bound = parse_type p in
      constraints := { wc_param = param; wc_bound = bound; wc_pos = cpos } :: !constraints;
      if accept_op p "," then begin
        if is_kw p "{" || is_kw p "where" || is_kw p "function" || is_op p "}" then
          loop := false
      end else loop := false
    done;
    List.rev !constraints
  end else []

and parse_string_frags p raw_frags =
  List.map (function
    | RLit s -> SLit s
    | RExpr (sub, pos) ->
        let e = parse_expr_string sub pos in
        SInterp e) raw_frags

and parse_literal_from_token p t =
  match t.kind with
  | Int n -> LInt n
  | Float f -> LFloat f
  | Char c -> LChar c
  | Str frags -> LString (parse_string_frags p frags)
  | Raw s -> LRawString s
  | Kw "true" -> LBool true
  | Kw "false" -> LBool false
  | Kw "none" -> LNone
  | _ -> error t.pos "expected a literal"

and parse_expr_string sub pos =
  let toks = Lexer.lex_expression_sub sub pos in
  let p = make toks in
  ignore (skip_seps p);
  let e = parse_expr p in
  ignore (skip_seps p);
  (match (peek p).kind with
   | Eof -> ()
   | _ -> unexpected p "the end of the interpolated expression");
  e

and parse_expr p = parse_or p

and parse_or p =
  let left = ref (parse_and p) in
  while accept_kw p "or" do
    let right = parse_and p in
    left := { edesc = EBinary ("or", !left, right); epos = !left.epos }
  done;
  !left

and parse_and p =
  let left = ref (parse_not p) in
  while accept_kw p "and" do
    let right = parse_not p in
    left := { edesc = EBinary ("and", !left, right); epos = !left.epos }
  done;
  !left

and parse_not p =
  if is_kw p "not" then begin
    let t = advance p in
    let e = parse_not p in
    { edesc = EUnary ("not", e); epos = t.pos }
  end else parse_comparison p

and parse_comparison p =
  let left = parse_range p in
  match (peek p).kind with
  | Kw "is" when not p.stop_is ->
      ignore (advance p);
      let ty = parse_type p in
      { edesc = EIs (left, ty); epos = left.epos }
  | Op (("==" | "!=" | "<" | "<=" | ">" | ">=") as op) ->
      ignore (advance p);
      let right = parse_range p in
      { edesc = EBinary (op, left, right); epos = left.epos }
  | Kw "in" ->
      ignore (advance p);
      let right = parse_range p in
      { edesc = EBinary ("in", left, right); epos = left.epos }
  | _ -> left

and parse_range p =
  let left = parse_bitor p in
  match (peek p).kind with
  | Kw "until" ->
      ignore (advance p);
      let right = parse_bitor p in
      { edesc = ERange (left, right, false); epos = left.epos }
  | Kw "through" ->
      ignore (advance p);
      let right = parse_bitor p in
      { edesc = ERange (left, right, true); epos = left.epos }
  | _ -> left

and parse_bitor p =
  let left = ref (parse_bitxor p) in
  while is_op p "|" do
    ignore (advance p);
    let right = parse_bitxor p in
    left := { edesc = EBinary ("|", !left, right); epos = !left.epos }
  done;
  !left

and parse_bitxor p =
  let left = ref (parse_bitand p) in
  while is_op p "^" do
    ignore (advance p);
    let right = parse_bitand p in
    left := { edesc = EBinary ("^", !left, right); epos = !left.epos }
  done;
  !left

and parse_bitand p =
  let left = ref (parse_shift p) in
  while is_op p "&" do
    ignore (advance p);
    let right = parse_shift p in
    left := { edesc = EBinary ("&", !left, right); epos = !left.epos }
  done;
  !left

and parse_shift p =
  let left = ref (parse_add p) in
  let loop = ref true in
  while !loop do
    match (peek p).kind with
    | Op (("<<" | ">>") as op) ->
        ignore (advance p);
        let right = parse_add p in
        left := { edesc = EBinary (op, !left, right); epos = !left.epos }
    | _ -> loop := false
  done;
  !left

and parse_add p =
  let left = ref (parse_mul p) in
  let loop = ref true in
  while !loop do
    match (peek p).kind with
    | Op (("+" | "-") as op) ->
        ignore (advance p);
        let right = parse_mul p in
        left := { edesc = EBinary (op, !left, right); epos = !left.epos }
    | _ -> loop := false
  done;
  !left

and parse_mul p =
  let left = ref (parse_unary p) in
  let loop = ref true in
  while !loop do
    match (peek p).kind with
    | Op (("*" | "/" | "%") as op) ->
        ignore (advance p);
        let right = parse_unary p in
        left := { edesc = EBinary (op, !left, right); epos = !left.epos }
    | _ -> loop := false
  done;
  !left

and parse_unary p =
  match (peek p).kind with
  | Op (("-" | "+" | "~") as op) ->
      let t = advance p in
      let e = parse_unary p in
      { edesc = EUnary (op, e); epos = t.pos }
  | _ -> parse_as p

and parse_as p =
  let e = ref (parse_postfix p) in
  while accept_kw p "as" do
    let ty = parse_type p in
    e := { edesc = EAs (!e, ty); epos = !e.epos }
  done;
  !e

and parse_postfix p =
  let e = ref (parse_primary p) in
  let loop = ref true in
  while !loop do
    match (peek p).kind with
    | Op "." ->
        ignore (advance p);
        let name = expect_member_name p in
        if is_op p "(" then begin
          let args = parse_arg_list p in
          e := { edesc = EMethodCall (!e, name, args); epos = !e.epos }
        end else
          e := { edesc = EMember (!e, name); epos = !e.epos }
    | Op "(" ->
        let args = parse_arg_list p in
        e := { edesc = ECall (!e, args); epos = !e.epos }
    | Op "[" ->
        ignore (advance p);
        let node = parse_index_or_slice p !e in
        e := node
    | _ -> loop := false
  done;
  !e

and parse_index_or_slice p target =
  if is_op p ":" then begin
    ignore (advance p);
    expect_op p "]";
    { edesc = ESlice (target, StartOmitted, StopOmitted); epos = target.epos }
  end else if is_kw p "from" then begin
    ignore (advance p);
    let s = StartFrom (parse_bitor p) in
    let stop =
      if accept_kw p "until" then StopUntil (parse_bitor p)
      else if accept_kw p "through" then StopThrough (parse_bitor p)
      else StopOmitted
    in
    expect_op p "]";
    { edesc = ESlice (target, s, stop); epos = target.epos }
  end else if is_kw p "until" then begin
    ignore (advance p);
    let e = parse_bitor p in
    expect_op p "]";
    { edesc = ESlice (target, StartOmitted, StopUntil e); epos = target.epos }
  end else if is_kw p "through" then begin
    ignore (advance p);
    let e = parse_bitor p in
    expect_op p "]";
    { edesc = ESlice (target, StartOmitted, StopThrough e); epos = target.epos }
  end else begin
    let idx = parse_bitor p in
    expect_op p "]";
    { edesc = EIndex (target, idx); epos = target.epos }
  end

and parse_arg_list p =
  expect_op p "(";
  let args = ref [] in
  if not (is_op p ")") then begin
    let loop = ref true in
    while !loop do
      if is_op p ")" then loop := false
      else begin
        let name =
          match (peek p).kind, (peek_n p 1).kind with
          | (Ident s | Kw s), Op ":" ->
              ignore (advance p); ignore (advance p); Some s
          | _ -> None
        in
        let value = parse_expr p in
        args := { arg_name = name; arg_value = value } :: !args;
        if accept_op p "," then begin
          if is_op p ")" then loop := false
        end else loop := false
      end
    done
  end;
  expect_op p ")";
  List.rev !args

and parse_asm_string p =
  let t = peek p in
  match t.kind with
  | Raw text ->
      ignore (advance p);
      text
  | Str frags ->
      ignore (advance p);
      let b = Buffer.create 32 in
      List.iter
        (function
          | RLit x -> Buffer.add_string b x
          | RExpr _ -> error t.pos "an asm string literal cannot contain interpolation")
        frags;
      Buffer.contents b
  | _ -> unexpected p "an assembly template string (backtick raw string or quoted string)"

and parse_asm_operands p =
  expect_op p "[";
  let ops = ref [] in
  if not (is_op p "]") then begin
    let loop = ref true in
    while !loop do
      if is_op p "]" then loop := false
      else begin
        let opos = pos_of p in
        expect_op p "[";
        let constraint_ = parse_asm_string p in
        expect_op p ",";
        let value = parse_expr p in
        expect_op p "]";
        ops := { ao_constraint = constraint_; ao_expr = value; ao_pos = opos } :: !ops;
        if accept_op p "," then begin
          if is_op p "]" then loop := false
        end else loop := false
      end
    done
  end;
  expect_op p "]";
  List.rev !ops

and parse_asm_clobbers p =
  expect_op p "[";
  let xs = ref [] in
  if not (is_op p "]") then begin
    let loop = ref true in
    while !loop do
      if is_op p "]" then loop := false
      else begin
        xs := parse_asm_string p :: !xs;
        if accept_op p "," then begin
          if is_op p "]" then loop := false
        end else loop := false
      end
    done
  end;
  expect_op p "]";
  List.rev !xs

and parse_inline_asm p ~naked ~start_pos =
  expect_op p "(";
  let template = parse_asm_string p in
  let outputs = ref [] and inputs = ref [] and clobbers = ref [] in
  let seen = ref [] in
  let mark name =
    if List.mem name !seen then
      error (pos_of p) (Printf.sprintf "inline asm `%s` is specified more than once" name);
    seen := name :: !seen
  in
  while accept_op p "," do
    if not (is_op p ")") then begin
      let t = peek p in
      match t.kind, (peek_n p 1).kind with
      | Ident name, Op ":" when name = "outputs" || name = "inputs" || name = "clobbers" ->
          ignore (advance p); ignore (advance p);
          mark name;
          (match name with
           | "outputs" -> outputs := parse_asm_operands p
           | "inputs" -> inputs := parse_asm_operands p
           | _ -> clobbers := parse_asm_clobbers p)
      | _ -> error t.pos "expected `outputs:`, `inputs:`, or `clobbers:` in inline asm"
    end
  done;
  expect_op p ")";
  { ia_template = template; ia_outputs = !outputs; ia_inputs = !inputs;
    ia_clobbers = !clobbers; ia_naked = naked; ia_pos = start_pos }

and parse_primary p =
  let t = peek p in
  match t.kind with
  | Int _ | Float _ | Char _ | Str _ | Raw _ | Kw ("true" | "false" | "none") ->
      ignore (advance p);
      { edesc = ELit (parse_literal_from_token p t); epos = t.pos }
  | Ident "Channel" when (match (peek_n p 1).kind with Op "<" -> true | _ -> false) ->
      ignore (advance p);
      expect_op p "<";
      let dir =
        match (peek p).kind, (peek_n p 1).kind with
        | Ident ("send" as d), Op ":" -> ignore (advance p); ignore (advance p); Some d
        | Ident ("receive" as d), Op ":" -> ignore (advance p); ignore (advance p); Some d
        | _ -> None
      in
      let elem = parse_type p in
      expect_gt p;
      expect_op p "(";
      expect_op p ")";
      { edesc = EChannelNew (elem, dir); epos = t.pos }
  | Ident s ->
      ignore (advance p);
      { edesc = EVar s; epos = t.pos }
  | Kw "self" ->
      ignore (advance p);
      { edesc = ESelf; epos = t.pos }
  | Op "(" ->
      ignore (advance p);
      if accept_op p ")" then { edesc = EUnit; epos = t.pos }
      else begin
        let saved_stop = p.stop_is in
        p.stop_is <- false;
        let first = parse_expr p in
        p.stop_is <- saved_stop;
        if accept_op p "," then begin
          if is_op p ")" then
            error (pos_of p) "a one-element tuple with a trailing comma is not part of X; use plain parentheses `(x)` for grouping";
          let elems = ref [ first ] in
          let loop = ref true in
          while !loop do
            if is_op p ")" then loop := false
            else begin
              elems := parse_expr p :: !elems;
              if not (accept_op p ",") then loop := false
            end
          done;
          expect_op p ")";
          { edesc = ETuple (List.rev !elems); epos = t.pos }
        end else begin
          expect_op p ")";
          first
        end
      end
  | Op "[" ->
      ignore (advance p);
      let elems = ref [] in
      if not (is_op p "]") then begin
        let loop = ref true in
        while !loop do
          if is_op p "]" then loop := false
          else begin
            elems := parse_expr p :: !elems;
            if accept_op p "," then begin
              if is_op p "]" then loop := false
            end else loop := false
          end
        done
      end;
      expect_op p "]";
      { edesc = EList (List.rev !elems); epos = t.pos }
  | Op "{" ->
      ignore (advance p);
      let entries = ref [] in
      ignore (skip_seps p);
      if not (is_op p "}") then begin
        let loop = ref true in
        while !loop do
          if is_op p "}" then loop := false
          else begin
            let k = parse_expr p in
            expect_op p ":";
            let v = parse_expr p in
            entries := (k, v) :: !entries;
            ignore (skip_seps p);
            if accept_op p "," then ignore (skip_seps p)
            else loop := false
          end
        done
      end;
      expect_op p "}";
      { edesc = EMap (List.rev !entries); epos = t.pos }
  | Kw "function" ->
      ignore (advance p);
      let f = parse_function_tail p ~name:"<anonymous>" ~type_params:[] ~export:false ~method_:false ~start_pos:t.pos () in
      { edesc = EAnonFunc f; epos = t.pos }
  | Kw "asm" ->
      ignore (advance p);
      let a = parse_inline_asm p ~naked:false ~start_pos:t.pos in
      { edesc = EInlineAsm a; epos = t.pos }
  | Kw "naked_asm" ->
      ignore (advance p);
      let a = parse_inline_asm p ~naked:true ~start_pos:t.pos in
      { edesc = EInlineAsm a; epos = t.pos }
  | _ -> unexpected p "an expression"

and parse_binding p =
  match (peek p).kind with
  | Ident s -> ignore (advance p); BName s
  | Underscore -> ignore (advance p); BWild
  | Op "(" ->
      ignore (advance p);
      if accept_op p ")" then error (pos_of p) "a tuple binding needs at least one name";
      let first = parse_binding p in
      if not (accept_op p ",") then begin
        expect_op p ")";
        first
      end else begin
        let items = ref [ first ] in
        let loop = ref true in
        while !loop do
          if is_op p ")" then loop := false
          else begin
            items := parse_binding p :: !items;
            if not (accept_op p ",") then loop := false
          end
        done;
        expect_op p ")";
        BTuple (List.rev !items)
      end
  | _ -> unexpected p "a binding name"

and parse_pattern p =
  match (peek p).kind with
  | Underscore -> ignore (advance p); PWild
  | Int _ | Float _ | Char _ | Str _ | Raw _ | Kw ("true" | "false" | "none") ->
      let t = advance p in
      PLit (parse_literal_from_token p t)
  | Kw "type" ->
      ignore (advance p);
      let ty = parse_type p in
      let name = if accept_kw p "named" then Some (expect_ident p) else None in
      PType (ty, name)
  | Op "(" ->
      ignore (advance p);
      if accept_op p ")" then error (pos_of p) "an empty pattern `()` is not supported";
      let first = parse_pattern p in
      let items = ref [ first ] in
      if not (accept_op p ",") then begin
        expect_op p ")";
        first
      end else begin
        let loop = ref true in
        while !loop do
          if is_op p ")" then loop := false
          else begin
            items := parse_pattern p :: !items;
            if not (accept_op p ",") then loop := false
          end
        done;
        expect_op p ")";
        PTuple (List.rev !items)
      end
  | Ident first ->
      ignore (advance p);
      if is_op p "." then begin
        let segs = ref [ first ] in
        while accept_op p "." do
          segs := expect_member_name p :: !segs
        done;
        let args =
          if is_op p "(" then Some (parse_pattern_args p) else None
        in
        PQual (List.rev !segs, args)
      end else if is_op p "(" then
        (* A constructor call whose name has no qualifier is not used for values;
           treat it as a qualified pattern for a same-module variant. *)
        let args = Some (parse_pattern_args p) in
        PQual ([ first ], args)
      else PVar first
  | _ -> unexpected p "a pattern"

and parse_pattern_args p =
  expect_op p "(";
  let args = ref [] in
  if not (is_op p ")") then begin
    let loop = ref true in
    while !loop do
      if is_op p ")" then loop := false
      else begin
        let name =
          match (peek p).kind, (peek_n p 1).kind with
          | (Ident s | Kw s), Op ":" ->
              ignore (advance p); ignore (advance p); Some s
          | _ -> None
        in
        let pat = parse_pattern p in
        args := { pat_name = name; pat_value = pat } :: !args;
        if accept_op p "," then begin
          if is_op p ")" then loop := false
        end else loop := false
      end
    done
  end;
  expect_op p ")";
  List.rev !args

and parse_block p =
  expect_op p "{";
  ignore (skip_seps p);
  let stmts = ref [] in
  let loop = ref true in
  while !loop do
    if accept_op p "}" then loop := false
    else if (match (peek p).kind with Eof -> true | _ -> false) then
      error (pos_of p) "this block is not closed; add `}`"
    else begin
      let s = parse_stmt p in
      stmts := s :: !stmts;
      if (match (peek p).kind with Op "}" | Eof -> true | _ -> false) then ()
      else begin
        let n = skip_seps p in
        if n = 0 then
          unexpected p "a new line, `;`, or `}` after this statement"
      end
    end
  done;
  List.rev !stmts

and parse_stmt p =
  let t = peek p in
  let mk desc = { sdesc = desc; spos = t.pos } in
  match t.kind with
  | Kw "let" ->
      ignore (advance p);
      let mutable_ = accept_kw p "mutable" in
      let binding = parse_binding p in
      let ty = if accept_op p ":" then Some (parse_type p) else None in
      expect_op p "=";
      let value = parse_expr p in
      mk (SLet { mutable_; binding; ty; value })
  | Kw "if" -> parse_if p
  | Kw "while" ->
      ignore (advance p);
      let cond = parse_expr p in
      let body = parse_block p in
      mk (SWhile { cond; body })
  | Kw "loop" ->
      ignore (advance p);
      let body = parse_block p in
      mk (SLoop body)
  | Kw "for" ->
      ignore (advance p);
      let parse_for_name () =
        match (peek p).kind with
        | Ident s -> ignore (advance p); s
        | Underscore -> ignore (advance p); "_"
        | _ -> unexpected p "a loop binding name"
      in
      let first = parse_for_name () in
      let bindings =
        if accept_op p "," then [ first; parse_for_name () ] else [ first ]
      in
      expect_kw p "in";
      let iterable = parse_expr p in
      let body = parse_block p in
      mk (SFor { bindings; iterable; body })
  | Kw "when" ->
      ignore (advance p);
      let saved_stop = p.stop_is in
      p.stop_is <- true;
      let subject = parse_expr p in
      p.stop_is <- saved_stop;
      expect_kw p "is";
      expect_op p "{";
      ignore (skip_seps p);
      let arms = ref [] in
      let loop = ref true in
      while !loop do
        if accept_op p "}" then loop := false
        else if (match (peek p).kind with Eof -> true | _ -> false) then
          error (pos_of p) "this `when` block is not closed; add `}`"
        else begin
          let arm_pos = pos_of p in
          let patterns = ref [ parse_pattern p ] in
          let pat_loop = ref true in
          while !pat_loop && accept_op p "," do
            if is_kw p "if" || is_op p "=>" then pat_loop := false
            else patterns := parse_pattern p :: !patterns
          done;
          let guard = if accept_kw p "if" then Some (parse_expr p) else None in
          expect_op p "=>";
          let body = parse_block p in
          arms := { arm_patterns = List.rev !patterns; arm_guard = guard;
                    arm_body = body; arm_pos } :: !arms;
          if (match (peek p).kind with Op "}" | Eof -> true | _ -> false) then ()
          else begin
            let n = skip_seps p in
            if n = 0 then
              unexpected p "a new line, `;`, or `}` after this `when` branch"
          end
        end
      done;
      mk (SWhen { subject; arms = List.rev !arms })
  | Kw "break" ->
      ignore (advance p);
      let label =
        match (peek p).kind with
        | Ident s -> ignore (advance p); Some s
        | _ -> None
      in
      mk (SBreak label)
  | Kw "continue" ->
      ignore (advance p);
      let label =
        match (peek p).kind with
        | Ident s -> ignore (advance p); Some s
        | _ -> None
      in
      mk (SContinue label)
  | Kw "return" ->
      ignore (advance p);
      let e =
        match (peek p).kind with
        | Sep | Op "}" | Eof -> None
        | _ -> Some (parse_expr p)
      in
      mk (SReturn e)
  | Kw "throw" ->
      ignore (advance p);
      let e = parse_expr p in
      mk (SThrow e)
  | Kw "try" ->
      ignore (advance p);
      let body = parse_block p in
      let catches = ref [] in
      let finally_block = ref None in
      let loop = ref true in
      while !loop do
        if is_kw p "catch" then begin
          let cpos = pos_of p in
          ignore (advance p);
          let name = ref None and cty = ref None in
          if not (is_op p "{") then begin
            if is_ident p then name := Some (expect_ident p)
            else if (match (peek p).kind with Underscore -> true | _ -> false) then ignore (advance p);
            if accept_op p ":" then cty := Some (parse_type p)
          end;
          let cb = parse_block p in
          catches := { catch_name = !name; catch_type = !cty; catch_body = cb; catch_pos = cpos } :: !catches
        end else if is_kw p "finally" then begin
          ignore (advance p);
          finally_block := Some (parse_block p);
          loop := false
        end else loop := false
      done;
      mk (STry { body; catches = List.rev !catches; finally = !finally_block })
  | Kw "concurrently" ->
      ignore (advance p);
      let body = parse_block p in
      mk (SConcurrently body)
  | Kw "wait" ->
      ignore (advance p);
      expect_kw p "for";
      expect_kw p "any";
      expect_op p "{";
      ignore (skip_seps p);
      let clauses = ref [] in
      let loop = ref true in
      while !loop do
        if accept_op p "}" then loop := false
        else if (match (peek p).kind with Eof -> true | _ -> false) then
          error (pos_of p) "this `wait for any` block is not closed; add `}`"
        else begin
          let cpos = pos_of p in
          let binding =
            if accept_kw p "let" then begin
              let pat = parse_pattern p in
              expect_op p "=";
              Some pat
            end else None
          in
          let expr = parse_expr p in
          expect_op p "=>";
          let body = parse_block p in
          clauses := { wait_binding = binding; wait_expr = expr; wait_body = body; wait_pos = cpos } :: !clauses;
          if (match (peek p).kind with Op "}" | Eof -> true | _ -> false) then ()
          else begin
            let n = skip_seps p in
            if n = 0 then unexpected p "a new line, `;`, or `}` after this wait clause"
          end;
          loop := true
        end
      done;
      mk (SWaitAny (List.rev !clauses))
  | Ident name when (match (peek_n p 1).kind with Op ":" -> true | _ -> false) ->
      (* Labeled loop: `name: while/loop/for ...` *)
      let n1 = peek_n p 1 and n2 = peek_n p 2 in
      let loop_start = match n2.kind with
        | Kw ("while" | "loop" | "for") -> true
        | _ -> false
      in
      if loop_start then begin
        ignore (advance p); ignore (advance p);
        let inner = parse_stmt p in
        mk (SLabeled (name, inner))
      end else
        error t.pos "labels belong only before `while`, `loop`, or `for` loops"
  | _ ->
      let e = parse_expr p in
      let assign_op =
        match (peek p).kind with
        | Op (("=" | "+=" | "-=" | "*=" | "/=" | "%=" | "&=" | "|=" | "^=" | "<<=" | ">>=") as op) ->
            ignore (advance p); Some op
        | _ -> None
      in
      (match assign_op with
       | Some op ->
           let value = parse_expr p in
           mk (SAssign { target = e; op; value })
       | None -> mk (SExpr e))

and parse_if p =
  let t = peek p in
  expect_kw p "if";
  let cond = parse_expr p in
  expect_kw p "then";
  let then_block = parse_block p in
  let else_block =
    if accept_kw p "else" then
      if is_kw p "if" then Some [ parse_if p ]
      else Some (parse_block p)
    else None
  in
  { sdesc = SIf { cond; then_block; else_block }; spos = t.pos }

and parse_param_list p =
  expect_op p "(";
  let params = ref [] in
  if not (is_op p ")") then begin
    let loop = ref true in
    while !loop do
      if is_op p ")" then loop := false
      else begin
        let ppos = pos_of p in
        let mutable_ = accept_kw p "mutable" in
        if accept_kw p "self" then
          params := { pname = "self"; ptype = TInfer; pdefault = None;
                      pmutable = mutable_; pself = true; ppos } :: !params
        else begin
          let name = expect_ident p in
          expect_op p ":";
          let ty = parse_type p in
          let default = if accept_op p "=" then Some (parse_expr p) else None in
          params := { pname = name; ptype = ty; pdefault = default;
                      pmutable = mutable_; pself = false; ppos } :: !params
        end;
        if accept_op p "," then begin
          if is_op p ")" then loop := false
        end else loop := false
      end
    done
  end;
  expect_op p ")";
  List.rev !params

and parse_function_tail p ~name ~type_params ~export ~method_ ?(naked = false) ~start_pos () =
  let params = parse_param_list p in
  let ret = if accept_op p "->" then Some (parse_type p) else None in
  let where_ = parse_where_clause p in
  let body = parse_block p in
  { fname = name; ftype_params = type_params; fwhere = where_; fparams = params; fret = ret;
    fbody = body; fmethod = method_; fexport = export; fnaked = naked; fpos = start_pos;
    fmodule = None }

and parse_function_decl p ~export ?(naked = false) () =
  let t = peek p in
  expect_kw p "function";
  let name = expect_member_name p in
  let type_params = parse_type_params p in
  parse_function_tail p ~name ~type_params ~export ~method_:false ~naked ~start_pos:t.pos ()

and parse_record_decl p ~export =
  let t = peek p in
  expect_kw p "record";
  let name = expect_ident p in
  let type_params = parse_type_params p in
  let where_ = parse_where_clause p in
  expect_op p "{";
  ignore (skip_seps_and_commas p);
  let fields = ref [] and methods = ref [] in
  let loop = ref true in
  while !loop do
    if accept_op p "}" then loop := false
    else if (match (peek p).kind with Eof -> true | _ -> false) then
      error (pos_of p) "this record declaration is not closed; add `}`"
    else if is_kw p "function" then begin
      let m = parse_function_decl p ~export:false () in
      methods := { m with fmethod = true } :: !methods;
      ignore (skip_seps_and_commas p)
    end else begin
      let fpos = pos_of p in
      let fname = expect_member_name p in
      expect_op p ":";
      let fty = parse_type p in
      fields := { fld_name = fname; fld_type = fty; fld_pos = fpos } :: !fields;
      ignore (skip_seps_and_commas p)
    end
  done;
  { rec_name = name; rec_type_params = type_params; rec_where = where_;
    rec_fields = List.rev !fields;
    rec_methods = List.rev !methods; rec_pos = t.pos; rec_export = export }

and parse_choice_decl p ~export =
  let t = peek p in
  expect_kw p "choice";
  let name = expect_ident p in
  let type_params = parse_type_params p in
  let where_ = parse_where_clause p in
  expect_op p "{";
  ignore (skip_seps_and_commas p);
  let variants = ref [] in
  let loop = ref true in
  while !loop do
    if accept_op p "}" then loop := false
    else if (match (peek p).kind with Eof -> true | _ -> false) then
      error (pos_of p) "this choice declaration is not closed; add `}`"
    else begin
      let vpos = pos_of p in
      let vname = expect_member_name p in
      let vfields =
        if accept_op p "(" then begin
          let fields = ref [] in
          ignore (skip_seps_and_commas p);
          while not (is_op p ")") do
            if (match (peek p).kind with Eof -> true | _ -> false) then
              error (pos_of p) "this variant field list is not closed; add `)`";
            let fpos = pos_of p in
            let fname = expect_member_name p in
            expect_op p ":";
            let fty = parse_type p in
            fields := { fld_name = fname; fld_type = fty; fld_pos = fpos } :: !fields;
            ignore (skip_seps_and_commas p)
          done;
          expect_op p ")";
          List.rev !fields
        end else []
      in
      variants := { var_name = vname; var_fields = vfields; var_pos = vpos } :: !variants;
      ignore (skip_seps_and_commas p)
    end
  done;
  { choice_name = name; choice_type_params = type_params;
    choice_where = where_;
    choice_variants = List.rev !variants; choice_pos = t.pos; choice_export = export }

and parse_interface_decl p ~export =
  let t = peek p in
  expect_kw p "interface";
  let name = expect_ident p in
  let type_params = parse_type_params p in
  let where_ = parse_where_clause p in
  expect_op p "{";
  ignore (skip_seps_and_commas p);
  let methods = ref [] in
  while not (is_op p "}") do
    if (match (peek p).kind with Eof -> true | _ -> false) then
      error (pos_of p) "this interface declaration is not closed; add `}`";
    let mpos = pos_of p in
    expect_kw p "function";
    let mname = expect_member_name p in
    let mtype_params = parse_type_params p in
    let params = parse_param_list p in
    let ret = if accept_op p "->" then Some (parse_type p) else None in
    let mwhere = parse_where_clause p in
    let m = { fname = mname; ftype_params = mtype_params; fwhere = mwhere;
              fparams = params;
              fret = ret; fbody = []; fmethod = true; fexport = false; fnaked = false; fpos = mpos;
              fmodule = None } in
    methods := (m, mpos) :: !methods;
    ignore (skip_seps_and_commas p)
  done;
  expect_op p "}";
  { iface_name = name; iface_type_params = type_params;
    iface_where = where_;
    iface_methods = List.rev !methods; iface_pos = t.pos; iface_export = export }

and parse_top_level_decl p =
  let t = peek p in
  let export = accept_kw p "export" in
  let naked = accept_kw p "naked" in
  let d =
    if naked then begin
      if not (is_kw p "function") then
        error t.pos "`naked` applies only to function declarations";
      DFunction (parse_function_decl p ~export ~naked:true ())
    end else
    match (peek p).kind with
  | Kw "module" ->
      if export then error t.pos "`module` cannot be exported";
      ignore (advance p);
      let name = expect_ident p in
      DModule (name, t.pos)
  | Kw "import" ->
      if export then error t.pos "`import` cannot be exported";
      ignore (advance p);
      let path =
        match (peek p).kind with
        | Ident s ->
            ignore (advance p);
            let buf = Buffer.create (String.length s + 8) in
            Buffer.add_string buf s;
            while is_op p "." || is_op p "/" do
              let sep = if is_op p "." then '.' else '/' in
              ignore (advance p);
              let seg = expect_member_name p in
              Buffer.add_char buf sep;
              Buffer.add_string buf seg
            done;
            Buffer.contents buf
        | Str frags ->
            ignore (advance p);
            let has_expr = List.exists (function RExpr _ -> true | _ -> false) frags in
            if has_expr then error t.pos "an import path string cannot contain interpolation";
            String.concat "" (List.map (function RLit s -> s | RExpr _ -> "") frags)
        | _ -> unexpected p "an import path (a module name or a quoted path)"
      in
      let alias = if accept_kw p "as" then Some (expect_member_name p) else None in
      DImport (path, alias, t.pos)
  | Kw "function" -> DFunction (parse_function_decl p ~export ())
  | Kw "record" -> DRecord (parse_record_decl p ~export)
  | Kw "choice" -> DChoice (parse_choice_decl p ~export)
  | Kw "interface" -> DInterface (parse_interface_decl p ~export)
  | Kw "newtype" ->
      ignore (advance p);
      let name = expect_ident p in
      let tps = parse_type_params p in
      expect_op p "=";
      let ty = parse_type p in
      DNewtype (name, tps, ty, t.pos)
  | Kw "alias" ->
      ignore (advance p);
      let name = expect_ident p in
      let tps = parse_type_params p in
      expect_op p "=";
      let ty = parse_type p in
      DAlias (name, tps, ty, t.pos)
  | Kw "constant" ->
      ignore (advance p);
      let name = expect_ident p in
      let ty = if accept_op p ":" then Some (parse_type p) else None in
      expect_op p "=";
      let value = parse_expr p in
      DConstant (name, ty, value, t.pos)
  | Kw "asm" ->
      if export then error t.pos "`asm` cannot be exported";
      ignore (advance p);
      expect_op p "(";
      let template = parse_asm_string p in
      if accept_op p "," then
        error (pos_of p) "global asm accepts only a template string";
      expect_op p ")";
      DGlobalAsm (template, t.pos)
  | Kw "if" when (match (peek_n p 1).kind with Kw "let" -> true | _ -> false) ->
      error t.pos "X does not provide `if let`; use `when` with explicit patterns instead"
  | Ident s when List.mem s [ "package"; "struct"; "switch"; "const"; "public";
                             "private"; "func"; "class" ] ->
      let hint =
        match s with
        | "package" -> "use `module`"
        | "struct" -> "use `record`"
        | "func" -> "use `function`"
        | "const" -> "use `constant`"
        | "public" | "private" -> "use `export` when a declaration should be visible outside the module"
        | "switch" -> "use `when value is { ... }`"
        | _ -> "use the X declaration forms"
      in
      error t.pos (Printf.sprintf "`%s` is old X syntax; %s" s hint)
  | _ -> unexpected p "a top-level declaration"
  in
  if export then
    match d with
    | DFunction fd -> DFunction { fd with fexport = true }
    | DRecord rd -> DRecord { rd with rec_export = true }
    | DChoice cd -> DChoice { cd with choice_export = true }
    | DInterface idf -> DInterface { idf with iface_export = true }
    | DNewtype (_, _, _, pos)
    | DAlias (_, _, _, pos)
    | DConstant (_, _, _, pos) ->
        Hashtbl.replace p.exported_positions (pos.line, pos.col) ();
        d
    | DGlobalAsm _ -> error t.pos "`asm` cannot be exported"
    | DModule _ | DImport _ -> d
  else d

let parse_program_tokens toks =
  let p = make toks in
  ignore (skip_seps p);
  let module_name =
    if is_kw p "module" then begin
      ignore (advance p);
      let n = expect_ident p in
      require_sep p "the module declaration";
      Some n
    end else None
  in
  let decls = ref [] in
  let exports = ref [] in
  let decl_name_of = function
    | DFunction fd -> Some fd.fname
    | DRecord rd -> Some rd.rec_name
    | DChoice cd -> Some cd.choice_name
    | DInterface idf -> Some idf.iface_name
    | DNewtype (n, _, _, _) -> Some n
    | DAlias (n, _, _, _) -> Some n
    | DConstant (n, _, _, _) -> Some n
    | DGlobalAsm _ -> None
    | DModule _ | DImport _ -> None
  in
  let is_exported = function
    | DFunction fd -> fd.fexport
    | DRecord rd -> rd.rec_export
    | DChoice cd -> cd.choice_export
    | DInterface idf -> idf.iface_export
    (* newtype/alias/constant declarations store no export bit in the AST;
       track exported declaration positions during parsing instead. *)
    | DNewtype (_, _, _, pos)
    | DAlias (_, _, _, pos)
    | DConstant (_, _, _, pos) ->
        Hashtbl.mem p.exported_positions (pos.line, pos.col)
    | DGlobalAsm _ | DModule _ | DImport _ -> false
  in
  ignore (skip_seps p);
  while (match (peek p).kind with Eof -> false | _ -> true) do
    if is_kw p "module" then
      error (pos_of p) "a `module` line belongs at the top of the file, before imports and declarations";
    let d = parse_top_level_decl p in
    decls := d :: !decls;
    if is_exported d then
      (match decl_name_of d with
       | Some n -> exports := n :: !exports
       | None -> ());
    if (match (peek p).kind with Eof -> false | _ -> true) then
      require_sep p "this declaration";
    ignore (skip_seps p)
  done;
  { module_name; declarations = List.rev !decls;
    module_imports = []; constant_modules = [];
    decl_exports = List.rev !exports;
    module_exports = []; module_symbols = [] }

let parse_program src = parse_program_tokens (Lexer.lex src)
