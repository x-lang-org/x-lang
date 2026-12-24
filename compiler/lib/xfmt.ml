(* Canonical source formatter for the X language (xfmt).

   The formatter works directly on the lexer's layout token stream so that
   every token - including explicit parentheses, literal spellings, raw
   strings and inline assembly templates - is preserved verbatim.  A small
   annotation pass, mirroring the parser grammar, tells the printer which
   braces open blocks versus map literals, which angle brackets are generic
   brackets versus comparison operators, which tokens belong to types, and
   where record/choice/interface members end.  Comments captured by the lexer
   are interleaved back into the token stream by source position. *)

open Lexer

(* ------------------------------------------------------------------------- *)
(* Small string helpers                                                       *)
(* ------------------------------------------------------------------------- *)

let normalize_newlines s =
  let n = String.length s in
  let b = Buffer.create n in
  let i = ref 0 in
  while !i < n do
    match s.[!i] with
    | '\r' ->
        Buffer.add_char b '\n';
        if !i + 1 < n && s.[!i + 1] = '\n' then i := !i + 2 else incr i
    | c ->
        Buffer.add_char b c;
        incr i
  done;
  Buffer.contents b

let split_lines s =
  let n = String.length s in
  let rec go acc start i =
    if i >= n then List.rev (String.sub s start (i - start) :: acc)
    else if s.[i] = '\n' then
      go (String.sub s start (i - start) :: acc) (i + 1) (i + 1)
    else go acc start (i + 1)
  in
  if n = 0 then [ "" ] else go [] 0 0

let rtrim_horizontal s =
  let n = ref (String.length s) in
  while !n > 0 && (s.[!n - 1] = ' ' || s.[!n - 1] = '\t' || s.[!n - 1] = '\r') do
    decr n
  done;
  String.sub s 0 !n

let ltrim_up_to k s =
  let n = String.length s in
  let i = ref 0 in
  while !i < n && !i < k && (s.[!i] = ' ' || s.[!i] = '\t') do incr i done;
  String.sub s !i (n - !i)

(* ------------------------------------------------------------------------- *)
(* Annotation pass (a token-only mirror of the parser grammar)                *)
(* ------------------------------------------------------------------------- *)

type brace_kind = BBlock | BRecord | BChoice | BInterface | BMap

type annotations = {
  brace_kinds : brace_kind option array;
  generic : bool array;
  type_ctx : bool array;
  member_end : bool array;
  member_sep : bool array;
}

type astate = {
  atoks : token array;
  an : int;
  mutable ai : int;
  mutable astop_is : bool;
  abrace : brace_kind option array;
  ageneric : bool array;
  atype : bool array;
  amember_end : bool array;
  amember_sep : bool array;
}

let a_n p = p.an
let a_raw_peek p = p.atoks.(p.ai)
let a_peek p = a_raw_peek p
let a_peek_n p n =
  let j = p.ai + n in
  if j < a_n p then p.atoks.(j) else p.atoks.(a_n p - 1)
let a_adv p =
  let idx = p.ai in
  let t = p.atoks.(idx) in
  if p.ai < a_n p - 1 then p.ai <- p.ai + 1;
  t
let a_adv_t p =
  let idx = p.ai in
  p.atype.(idx) <- true;
  a_adv p
let a_is_op p s = match (a_peek p).kind with Op x -> x = s | _ -> false
let a_is_kw p s = match (a_peek p).kind with Kw x -> x = s | _ -> false
let a_is_ident p = match (a_peek p).kind with Ident _ -> true | _ -> false
let a_is_underscore p = match (a_peek p).kind with Underscore -> true | _ -> false
let a_fail p msg =
  Ast.error (a_peek p).pos ("xfmt annotation pass: " ^ msg)
let a_accept_op p s = if a_is_op p s then (ignore (a_adv p); true) else false
let a_accept_op_t p s = if a_is_op p s then (ignore (a_adv_t p); true) else false
let a_accept_kw p s = if a_is_kw p s then (ignore (a_adv p); true) else false
let a_accept_kw_t p s = if a_is_kw p s then (ignore (a_adv_t p); true) else false
let a_expect_op p s =
  if a_is_op p s then ignore (a_adv p)
  else a_fail p ("expected `" ^ s ^ "`")
let a_expect_op_t p s =
  if a_is_op p s then ignore (a_adv_t p)
  else a_fail p ("expected `" ^ s ^ "` in a type")
let a_expect_kw p s =
  if a_is_kw p s then ignore (a_adv p)
  else a_fail p ("expected keyword `" ^ s ^ "`")
let a_expect_kw_t p s =
  if a_is_kw p s then ignore (a_adv_t p)
  else a_fail p ("expected keyword `" ^ s ^ "` in a type")
let a_expect_ident p =
  match (a_peek p).kind with
  | Ident s -> ignore (a_adv p); s
  | _ -> a_fail p "expected an identifier"
let a_expect_ident_t p =
  match (a_peek p).kind with
  | Ident s -> ignore (a_adv_t p); s
  | _ -> a_fail p "expected an identifier in a type"
let a_expect_member_name p =
  match (a_peek p).kind with
  | Ident s | Kw s -> ignore (a_adv p); s
  | _ -> a_fail p "expected a member name"
let a_expect_member_name_t p =
  match (a_peek p).kind with
  | Ident s | Kw s -> ignore (a_adv_t p); s
  | _ -> a_fail p "expected a member name in a type"

let a_skip_seps p =
  let n = ref 0 in
  while (match (a_peek p).kind with Sep -> true | _ -> false) do
    ignore (a_adv p);
    incr n
  done;
  !n

let a_require_sep p what =
  if (match (a_peek p).kind with Sep -> true | _ -> false) then ignore (a_skip_seps p)
  else if (match (a_peek p).kind with Eof -> true | _ -> false) then ()
  else if a_is_op p "}" then ()
  else a_fail p ("expected a separator after " ^ what)

let a_skip_seps_and_commas p ~mark_member =
  let keep = ref true in
  while !keep do
    match (a_peek p).kind with
    | Sep -> ignore (a_adv p)
    | Op "," ->
        if mark_member then p.amember_sep.(p.ai) <- true;
        ignore (a_adv p)
    | _ -> keep := false
  done

let a_mark_member_end p =
  if p.ai > 0 then p.amember_end.(p.ai - 1) <- true

let a_expect_generic_lt p =
  if a_is_op p "<" then begin
    let idx = p.ai in
    p.ageneric.(idx) <- true;
    p.atype.(idx) <- true;
    ignore (a_adv p)
  end else a_fail p "expected `<` for type arguments"

(* Same splitting rule as Parser.expect_gt: `>>` closes two lists.  The
   annotation array works on a private token array copy. *)
let a_expect_gt p =
  match (a_peek p).kind with
  | Op ">" ->
      let idx = p.ai in
      p.ageneric.(idx) <- true;
      p.atype.(idx) <- true;
      ignore (a_adv p)
  | Op ">>" ->
      let idx = p.ai in
      p.ageneric.(idx) <- true;
      p.atype.(idx) <- true;
      p.atoks.(idx) <- { (p.atoks.(idx)) with kind = Op ">" }
  | _ -> a_fail p "expected `>` to close type arguments"

let a_expect_block_open p kind =
  if a_is_op p "{" then begin
    let idx = p.ai in
    p.abrace.(idx) <- Some kind;
    ignore (a_adv p)
  end else a_fail p "expected `{`"

let rec a_parse_type p = a_parse_union_type p

and a_parse_union_type p =
  ignore (a_parse_primary_type p);
  while a_accept_op_t p "|" do
    ignore (a_parse_primary_type p)
  done

and a_parse_primary_type p =
  let t = a_peek p in
  match t.kind with
  | Kw "function" ->
      ignore (a_adv_t p);
      a_expect_op_t p "(";
      a_parse_type_list p ")";
      a_expect_op_t p ")";
      if a_accept_op_t p "->" then ignore (a_parse_type p)
  | Op "(" ->
      ignore (a_adv_t p);
      if a_accept_op_t p ")" then ()
      else begin
        ignore (a_parse_type p);
        if a_accept_op_t p "," then begin
          let loop = ref true in
          while !loop do
            if a_is_op p ")" then loop := false
            else begin
              ignore (a_parse_type p);
              if not (a_accept_op_t p ",") then loop := false
            end
          done;
          a_expect_op_t p ")"
        end else a_expect_op_t p ")"
      end
  | Op "[" ->
      ignore (a_adv_t p);
      ignore (a_parse_type p);
      if a_accept_op_t p ";" then begin
        (match (a_peek p).kind with
         | Int _ -> ignore (a_adv_t p)
         | _ -> a_fail p "expected an array length");
        a_expect_op_t p "]"
      end else a_expect_op_t p "]"
  | Op "{" ->
      let idx = p.ai in
      p.abrace.(idx) <- Some BMap;
      ignore (a_adv_t p);
      ignore (a_parse_type p);
      a_expect_op_t p ":";
      ignore (a_parse_type p);
      a_expect_op_t p "}"
  | Ident "Channel" when (match (a_peek_n p 1).kind with Op "<" -> true | _ -> false) ->
      ignore (a_adv_t p);
      a_expect_generic_lt p;
      (match (a_peek p).kind, (a_peek_n p 1).kind with
       | Ident ("send" | "receive"), Op ":" ->
           ignore (a_adv_t p);
           ignore (a_adv_t p)
       | _ -> ());
      ignore (a_parse_type p);
      a_expect_gt p
  | Kw "any" -> ignore (a_adv_t p)
  | Ident _ ->
      ignore (a_adv_t p);
      while a_is_op p "." do
        ignore (a_adv_t p);
        ignore (a_expect_member_name_t p)
      done;
      if a_is_op p "<" then begin
        a_expect_generic_lt p;
        a_parse_type_list p ">";
        a_expect_gt p
      end
  | _ -> a_fail p "expected a type"

and a_parse_type_list p closer =
  if a_is_op p closer then ()
  else begin
    let loop = ref true in
    while !loop do
      ignore (a_parse_type p);
      if a_accept_op_t p "," then begin
        if a_is_op p closer then loop := false
      end else loop := false
    done
  end

and a_parse_type_params p =
  if a_is_op p "<" then begin
    a_expect_generic_lt p;
    let loop = ref true in
    while !loop && not (a_is_op p ">")
          && not (match (a_peek p).kind with Op ">>" -> true | _ -> false) do
      ignore (a_expect_ident p);
      if not (a_accept_op p ",") then loop := false
    done;
    a_expect_gt p
  end

and a_parse_where_clause p =
  if a_accept_kw p "where" then begin
    let loop = ref true in
    while !loop do
      ignore (a_expect_ident p);
      a_expect_op p ":";
      ignore (a_parse_type p);
      if a_accept_op p "," then begin
        if a_is_kw p "{" || a_is_kw p "where" then loop := false
      end else loop := false
    done
  end

and a_parse_expr p = a_parse_or p

and a_parse_or p =
  ignore (a_parse_and p);
  while a_accept_kw p "or" do
    ignore (a_parse_and p)
  done

and a_parse_and p =
  ignore (a_parse_not p);
  while a_accept_kw p "and" do
    ignore (a_parse_not p)
  done

and a_parse_not p =
  if a_is_kw p "not" then begin
    ignore (a_adv p);
    a_parse_not p
  end else a_parse_comparison p

and a_parse_comparison p =
  ignore (a_parse_range p);
  match (a_peek p).kind with
  | Kw "is" when not p.astop_is ->
      ignore (a_adv p);
      ignore (a_parse_type p)
  | Op ("==" | "!=" | "<" | "<=" | ">" | ">=") ->
      ignore (a_adv p);
      ignore (a_parse_range p)
  | Kw "in" ->
      ignore (a_adv p);
      ignore (a_parse_range p)
  | _ -> ()

and a_parse_range p =
  ignore (a_parse_bitor p);
  match (a_peek p).kind with
  | Kw ("until" | "through") ->
      ignore (a_adv p);
      ignore (a_parse_bitor p)
  | _ -> ()

and a_parse_bitor p =
  ignore (a_parse_bitxor p);
  while a_accept_op p "|" do ignore (a_parse_bitxor p) done

and a_parse_bitxor p =
  ignore (a_parse_bitand p);
  while a_accept_op p "^" do ignore (a_parse_bitand p) done

and a_parse_bitand p =
  ignore (a_parse_shift p);
  while a_accept_op p "&" do ignore (a_parse_shift p) done

and a_parse_shift p =
  let loop = ref true in
  ignore (a_parse_add p);
  while !loop do
    match (a_peek p).kind with
    | Op ("<<" | ">>") ->
        ignore (a_adv p);
        ignore (a_parse_add p)
    | _ -> loop := false
  done

and a_parse_add p =
  let loop = ref true in
  ignore (a_parse_mul p);
  while !loop do
    match (a_peek p).kind with
    | Op ("+" | "-") ->
        ignore (a_adv p);
        ignore (a_parse_mul p)
    | _ -> loop := false
  done

and a_parse_mul p =
  let loop = ref true in
  ignore (a_parse_unary p);
  while !loop do
    match (a_peek p).kind with
    | Op ("*" | "/" | "%") ->
        ignore (a_adv p);
        ignore (a_parse_unary p)
    | _ -> loop := false
  done

and a_parse_unary p =
  match (a_peek p).kind with
  | Op ("-" | "+" | "~") ->
      ignore (a_adv p);
      a_parse_unary p
  | _ -> a_parse_as p

and a_parse_as p =
  ignore (a_parse_postfix p);
  while a_accept_kw p "as" do
    ignore (a_parse_type p)
  done

and a_parse_postfix p =
  ignore (a_parse_primary p);
  let loop = ref true in
  while !loop do
    match (a_peek p).kind with
    | Op "." ->
        ignore (a_adv p);
        ignore (a_expect_member_name p);
        if a_is_op p "(" then a_parse_arg_list p
    | Op "(" -> a_parse_arg_list p
    | Op "[" ->
        ignore (a_adv p);
        a_parse_index_or_slice p
    | _ -> loop := false
  done

and a_parse_index_or_slice p =
  if a_is_op p ":" then begin
    ignore (a_adv p);
    a_expect_op p "]"
  end else if a_is_kw p "from" then begin
    ignore (a_adv p);
    ignore (a_parse_bitor p);
    if a_accept_kw p "until" then ignore (a_parse_bitor p)
    else if a_accept_kw p "through" then ignore (a_parse_bitor p);
    a_expect_op p "]"
  end else if a_is_kw p "until" then begin
    ignore (a_adv p);
    ignore (a_parse_bitor p);
    a_expect_op p "]"
  end else if a_is_kw p "through" then begin
    ignore (a_adv p);
    ignore (a_parse_bitor p);
    a_expect_op p "]"
  end else begin
    ignore (a_parse_bitor p);
    a_expect_op p "]"
  end

and a_parse_arg_list p =
  a_expect_op p "(";
  if not (a_is_op p ")") then begin
    let loop = ref true in
    while !loop do
      if a_is_op p ")" then loop := false
      else begin
        (match (a_peek p).kind, (a_peek_n p 1).kind with
         | (Ident _ | Kw _), Op ":" ->
             ignore (a_adv p);
             ignore (a_adv p)
         | _ -> ());
        ignore (a_parse_expr p);
        if a_accept_op p "," then begin
          if a_is_op p ")" then loop := false
        end else loop := false
      end
    done
  end;
  a_expect_op p ")"

and a_parse_asm_string p =
  match (a_peek p).kind with
  | Raw _ | Str _ -> ignore (a_adv p)
  | _ -> a_fail p "expected an assembly template string"

and a_parse_asm_operands p =
  a_expect_op p "[";
  if not (a_is_op p "]") then begin
    let loop = ref true in
    while !loop do
      if a_is_op p "]" then loop := false
      else begin
        a_expect_op p "[";
        a_parse_asm_string p;
        a_expect_op p ",";
        ignore (a_parse_expr p);
        a_expect_op p "]";
        if a_accept_op p "," then begin
          if a_is_op p "]" then loop := false
        end else loop := false
      end
    done
  end;
  a_expect_op p "]"

and a_parse_asm_clobbers p =
  a_expect_op p "[";
  if not (a_is_op p "]") then begin
    let loop = ref true in
    while !loop do
      if a_is_op p "]" then loop := false
      else begin
        a_parse_asm_string p;
        if a_accept_op p "," then begin
          if a_is_op p "]" then loop := false
        end else loop := false
      end
    done
  end;
  a_expect_op p "]"

and a_parse_inline_asm p =
  a_expect_op p "(";
  a_parse_asm_string p;
  while a_accept_op p "," do
    if not (a_is_op p ")") then begin
      match (a_peek p).kind, (a_peek_n p 1).kind with
      | Ident name, Op ":" when name = "outputs" || name = "inputs" || name = "clobbers" ->
          ignore (a_adv p);
          ignore (a_adv p);
          (match name with
           | "outputs" -> a_parse_asm_operands p
           | "inputs" -> a_parse_asm_operands p
           | _ -> a_parse_asm_clobbers p)
      | _ -> a_fail p "expected outputs/inputs/clobbers in inline asm"
    end
  done;
  a_expect_op p ")"

and a_parse_primary p =
  let t = a_peek p in
  match t.kind with
  | Int _ | Float _ | Char _ | Str _ | Raw _ | Kw ("true" | "false" | "none") ->
      ignore (a_adv p)
  | Ident "Channel" when (match (a_peek_n p 1).kind with Op "<" -> true | _ -> false) ->
      ignore (a_adv p);
      a_expect_generic_lt p;
      (match (a_peek p).kind, (a_peek_n p 1).kind with
       | Ident ("send" | "receive"), Op ":" ->
           ignore (a_adv p);
           ignore (a_adv p)
       | _ -> ());
      ignore (a_parse_type p);
      a_expect_gt p;
      a_expect_op p "(";
      a_expect_op p ")"
  | Ident _ -> ignore (a_adv p)
  | Kw "self" -> ignore (a_adv p)
  | Op "(" ->
      ignore (a_adv p);
      if a_accept_op p ")" then ()
      else begin
        let saved_stop = p.astop_is in
        p.astop_is <- false;
        ignore (a_parse_expr p);
        p.astop_is <- saved_stop;
        if a_accept_op p "," then begin
          let loop = ref true in
          while !loop do
            if a_is_op p ")" then loop := false
            else begin
              ignore (a_parse_expr p);
              if not (a_accept_op p ",") then loop := false
            end
          done;
          a_expect_op p ")"
        end else a_expect_op p ")"
      end
  | Op "[" ->
      ignore (a_adv p);
      if not (a_is_op p "]") then begin
        let loop = ref true in
        while !loop do
          if a_is_op p "]" then loop := false
          else begin
            ignore (a_parse_expr p);
            if a_accept_op p "," then begin
              if a_is_op p "]" then loop := false
            end else loop := false
          end
        done
      end;
      a_expect_op p "]"
  | Op "{" ->
      let idx = p.ai in
      p.abrace.(idx) <- Some BMap;
      ignore (a_adv p);
      ignore (a_skip_seps p);
      if not (a_is_op p "}") then begin
        let loop = ref true in
        while !loop do
          if a_is_op p "}" then loop := false
          else begin
            ignore (a_parse_expr p);
            a_expect_op p ":";
            ignore (a_parse_expr p);
            ignore (a_skip_seps p);
            if a_accept_op p "," then ignore (a_skip_seps p)
            else loop := false
          end
        done
      end;
      a_expect_op p "}"
  | Kw "function" ->
      ignore (a_adv p);
      a_parse_function_tail p
  | Kw "asm" | Kw "naked_asm" ->
      ignore (a_adv p);
      a_parse_inline_asm p
  | _ -> a_fail p "expected an expression"

and a_parse_binding p =
  match (a_peek p).kind with
  | Ident _ -> ignore (a_adv p)
  | Underscore -> ignore (a_adv p)
  | Op "(" ->
      ignore (a_adv p);
      if a_accept_op p ")" then a_fail p "empty tuple binding";
      ignore (a_parse_binding p);
      if not (a_accept_op p ",") then a_expect_op p ")"
      else begin
        let loop = ref true in
        while !loop do
          if a_is_op p ")" then loop := false
          else begin
            ignore (a_parse_binding p);
            if not (a_accept_op p ",") then loop := false
          end
        done;
        a_expect_op p ")"
      end
  | _ -> a_fail p "expected a binding"

and a_parse_pattern p =
  match (a_peek p).kind with
  | Underscore -> ignore (a_adv p)
  | Int _ | Float _ | Char _ | Str _ | Raw _ | Kw ("true" | "false" | "none") ->
      ignore (a_adv p)
  | Kw "type" ->
      ignore (a_adv p);
      ignore (a_parse_type p);
      if a_accept_kw p "named" then ignore (a_expect_ident p)
  | Op "(" ->
      ignore (a_adv p);
      if a_accept_op p ")" then a_fail p "empty pattern";
      ignore (a_parse_pattern p);
      if not (a_accept_op p ",") then a_expect_op p ")"
      else begin
        let loop = ref true in
        while !loop do
          if a_is_op p ")" then loop := false
          else begin
            ignore (a_parse_pattern p);
            if not (a_accept_op p ",") then loop := false
          end
        done;
        a_expect_op p ")"
      end
  | Ident _ ->
      ignore (a_adv p);
      if a_is_op p "." then begin
        while a_accept_op p "." do
          ignore (a_expect_member_name p)
        done;
        if a_is_op p "(" then a_parse_pattern_args p
      end else if a_is_op p "(" then a_parse_pattern_args p
  | _ -> a_fail p "expected a pattern"

and a_parse_pattern_args p =
  a_expect_op p "(";
  if not (a_is_op p ")") then begin
    let loop = ref true in
    while !loop do
      if a_is_op p ")" then loop := false
      else begin
        (match (a_peek p).kind, (a_peek_n p 1).kind with
         | (Ident _ | Kw _), Op ":" ->
             ignore (a_adv p);
             ignore (a_adv p)
         | _ -> ());
        ignore (a_parse_pattern p);
        if a_accept_op p "," then begin
          if a_is_op p ")" then loop := false
        end else loop := false
      end
    done
  end;
  a_expect_op p ")"

and a_parse_param_list p =
  a_expect_op p "(";
  if not (a_is_op p ")") then begin
    let loop = ref true in
    while !loop do
      if a_is_op p ")" then loop := false
      else begin
        ignore (a_accept_kw p "mutable");
        if a_accept_kw p "self" then ()
        else begin
          ignore (a_expect_ident p);
          a_expect_op p ":";
          ignore (a_parse_type p);
          if a_accept_op p "=" then ignore (a_parse_expr p)
        end;
        if a_accept_op p "," then begin
          if a_is_op p ")" then loop := false
        end else loop := false
      end
    done
  end;
  a_expect_op p ")"

and a_parse_function_tail p =
  a_parse_param_list p;
  if a_accept_op p "->" then ignore (a_parse_type p);
  a_parse_where_clause p;
  a_parse_block p

and a_parse_block p =
  a_expect_block_open p BBlock;
  ignore (a_skip_seps p);
  let loop = ref true in
  while !loop do
    if a_accept_op p "}" then loop := false
    else if (match (a_peek p).kind with Eof -> true | _ -> false) then
      a_fail p "unclosed block"
    else begin
      a_parse_stmt p;
      if (match (a_peek p).kind with Op "}" | Eof -> true | _ -> false) then ()
      else begin
        let n = a_skip_seps p in
        if n = 0 then a_fail p "expected a statement separator"
      end
    end
  done

and a_parse_if p =
  a_expect_kw p "if";
  ignore (a_parse_expr p);
  a_expect_kw p "then";
  a_parse_block p;
  if a_accept_kw p "else" then begin
    if a_is_kw p "if" then a_parse_if p else a_parse_block p
  end

and a_parse_stmt p =
  let t = a_peek p in
  match t.kind with
  | Kw "let" ->
      ignore (a_adv p);
      ignore (a_accept_kw p "mutable");
      a_parse_binding p;
      if a_accept_op p ":" then ignore (a_parse_type p);
      a_expect_op p "=";
      ignore (a_parse_expr p)
  | Kw "if" -> a_parse_if p
  | Kw "while" ->
      ignore (a_adv p);
      ignore (a_parse_expr p);
      a_parse_block p
  | Kw "loop" ->
      ignore (a_adv p);
      a_parse_block p
  | Kw "for" ->
      ignore (a_adv p);
      let parse_for_name () =
        match (a_peek p).kind with
        | Ident _ | Underscore -> ignore (a_adv p)
        | _ -> a_fail p "expected a loop binding"
      in
      parse_for_name ();
      if a_accept_op p "," then parse_for_name ();
      a_expect_kw p "in";
      ignore (a_parse_expr p);
      a_parse_block p
  | Kw "when" ->
      ignore (a_adv p);
      let saved_stop = p.astop_is in
      p.astop_is <- true;
      ignore (a_parse_expr p);
      p.astop_is <- saved_stop;
      a_expect_kw p "is";
      a_expect_block_open p BBlock;
      ignore (a_skip_seps p);
      let loop = ref true in
      while !loop do
        if a_accept_op p "}" then loop := false
        else if (match (a_peek p).kind with Eof -> true | _ -> false) then
          a_fail p "unclosed when block"
        else begin
          ignore (a_parse_pattern p);
          let pat_loop = ref true in
          while !pat_loop && a_accept_op p "," do
            if a_is_kw p "if" || a_is_op p "=>" then pat_loop := false
            else ignore (a_parse_pattern p)
          done;
          if a_accept_kw p "if" then ignore (a_parse_expr p);
          a_expect_op p "=>";
          a_parse_block p;
          if (match (a_peek p).kind with Op "}" | Eof -> true | _ -> false) then ()
          else begin
            let n = a_skip_seps p in
            if n = 0 then a_fail p "expected a when arm separator"
          end
        end
      done
  | Kw "break" | Kw "continue" ->
      ignore (a_adv p);
      (match (a_peek p).kind with Ident _ -> ignore (a_adv p) | _ -> ())
  | Kw "return" ->
      ignore (a_adv p);
      (match (a_peek p).kind with
       | Sep | Op "}" | Eof -> ()
       | _ -> ignore (a_parse_expr p))
  | Kw "throw" ->
      ignore (a_adv p);
      ignore (a_parse_expr p)
  | Kw "try" ->
      ignore (a_adv p);
      a_parse_block p;
      let loop = ref true in
      while !loop do
        if a_is_kw p "catch" then begin
          ignore (a_adv p);
          if not (a_is_op p "{") then begin
            if a_is_ident p then ignore (a_adv p)
            else if a_is_underscore p then ignore (a_adv p);
            if a_accept_op p ":" then ignore (a_parse_type p)
          end;
          a_parse_block p
        end else if a_is_kw p "finally" then begin
          ignore (a_adv p);
          a_parse_block p;
          loop := false
        end else loop := false
      done
  | Kw "concurrently" ->
      ignore (a_adv p);
      a_parse_block p
  | Kw "wait" ->
      ignore (a_adv p);
      a_expect_kw p "for";
      a_expect_kw p "any";
      a_expect_block_open p BBlock;
      ignore (a_skip_seps p);
      let loop = ref true in
      while !loop do
        if a_accept_op p "}" then loop := false
        else if (match (a_peek p).kind with Eof -> true | _ -> false) then
          a_fail p "unclosed wait for any block"
        else begin
          if a_accept_kw p "let" then begin
            ignore (a_parse_pattern p);
            a_expect_op p "="
          end;
          ignore (a_parse_expr p);
          a_expect_op p "=>";
          a_parse_block p;
          if (match (a_peek p).kind with Op "}" | Eof -> true | _ -> false) then ()
          else begin
            let n = a_skip_seps p in
            if n = 0 then a_fail p "expected a wait clause separator"
          end
        end
      done
  | Ident _ when (match (a_peek_n p 1).kind with Op ":" -> true | _ -> false) ->
      let n2 = a_peek_n p 2 in
      (match n2.kind with
       | Kw ("while" | "loop" | "for") ->
           ignore (a_adv p);
           ignore (a_adv p);
           a_parse_stmt p
       | _ -> a_fail p "label before non-loop")
  | _ ->
      ignore (a_parse_expr p);
      (match (a_peek p).kind with
       | Op ("=" | "+=" | "-=" | "*=" | "/=" | "%=" | "&=" | "|=" | "^=" | "<<=" | ">>=") ->
           ignore (a_adv p);
           ignore (a_parse_expr p)
       | _ -> ())

and a_parse_function_decl p =
  a_expect_kw p "function";
  ignore (a_expect_member_name p);
  a_parse_type_params p;
  a_parse_function_tail p

and a_parse_record_decl p =
  a_expect_kw p "record";
  ignore (a_expect_ident p);
  a_parse_type_params p;
  a_parse_where_clause p;
  a_expect_block_open p BRecord;
  a_skip_seps_and_commas p ~mark_member:true;
  let loop = ref true in
  while !loop do
    if a_accept_op p "}" then loop := false
    else if (match (a_peek p).kind with Eof -> true | _ -> false) then
      a_fail p "unclosed record"
    else if a_is_kw p "function" then begin
      a_parse_function_decl p;
      a_mark_member_end p;
      a_skip_seps_and_commas p ~mark_member:true
    end else begin
      ignore (a_expect_member_name p);
      a_expect_op p ":";
      ignore (a_parse_type p);
      a_mark_member_end p;
      a_skip_seps_and_commas p ~mark_member:true
    end
  done

and a_parse_choice_decl p =
  a_expect_kw p "choice";
  ignore (a_expect_ident p);
  a_parse_type_params p;
  a_parse_where_clause p;
  a_expect_block_open p BChoice;
  a_skip_seps_and_commas p ~mark_member:true;
  let loop = ref true in
  while !loop do
    if a_accept_op p "}" then loop := false
    else if (match (a_peek p).kind with Eof -> true | _ -> false) then
      a_fail p "unclosed choice"
    else begin
      ignore (a_expect_member_name p);
      if a_accept_op p "(" then begin
        a_skip_seps_and_commas p ~mark_member:false;
        while not (a_is_op p ")") do
          if (match (a_peek p).kind with Eof -> true | _ -> false) then
            a_fail p "unclosed variant fields";
          ignore (a_expect_member_name p);
          a_expect_op p ":";
          ignore (a_parse_type p);
          a_skip_seps_and_commas p ~mark_member:false
        done;
        a_expect_op p ")"
      end;
      a_mark_member_end p;
      a_skip_seps_and_commas p ~mark_member:true
    end
  done

and a_parse_interface_decl p =
  a_expect_kw p "interface";
  ignore (a_expect_ident p);
  a_parse_type_params p;
  a_parse_where_clause p;
  a_expect_block_open p BInterface;
  a_skip_seps_and_commas p ~mark_member:true;
  while not (a_is_op p "}") do
    if (match (a_peek p).kind with Eof -> true | _ -> false) then
      a_fail p "unclosed interface";
    a_expect_kw p "function";
    ignore (a_expect_member_name p);
    a_parse_type_params p;
    a_parse_param_list p;
    if a_accept_op p "->" then ignore (a_parse_type p);
    a_parse_where_clause p;
    a_mark_member_end p;
    a_skip_seps_and_commas p ~mark_member:true
  done;
  a_expect_op p "}"

and a_parse_top_decl p =
  ignore (a_accept_kw p "export");
  let naked = a_accept_kw p "naked" in
  if naked then begin
    if not (a_is_kw p "function") then a_fail p "naked must precede function";
    a_parse_function_decl p
  end else
    match (a_peek p).kind with
    | Kw "module" ->
        ignore (a_adv p);
        ignore (a_expect_ident p)
    | Kw "import" ->
        ignore (a_adv p);
        (match (a_peek p).kind with
         | Ident _ ->
             ignore (a_adv p);
             while a_is_op p "." || a_is_op p "/" do
               ignore (a_adv p);
               ignore (a_expect_member_name p)
             done
         | Str _ -> ignore (a_adv p)
         | _ -> a_fail p "expected an import path");
        if a_accept_kw p "as" then ignore (a_expect_member_name p)
    | Kw "function" -> a_parse_function_decl p
    | Kw "record" -> a_parse_record_decl p
    | Kw "choice" -> a_parse_choice_decl p
    | Kw "interface" -> a_parse_interface_decl p
    | Kw "newtype" | Kw "alias" ->
        ignore (a_adv p);
        ignore (a_expect_ident p);
        a_parse_type_params p;
        a_expect_op p "=";
        ignore (a_parse_type p)
    | Kw "constant" ->
        ignore (a_adv p);
        ignore (a_expect_ident p);
        if a_accept_op p ":" then ignore (a_parse_type p);
        a_expect_op p "=";
        ignore (a_parse_expr p)
    | Kw "asm" ->
        ignore (a_adv p);
        a_expect_op p "(";
        a_parse_asm_string p;
        a_expect_op p ")"
    | _ -> a_fail p "expected a top-level declaration"

let annotate_tokens tokens =
  let arr = Array.of_list tokens in
  let n = Array.length arr in
  let p =
    {
      atoks = arr;
      an = n;
      ai = 0;
      astop_is = false;
      abrace = Array.make n None;
      ageneric = Array.make n false;
      atype = Array.make n false;
      amember_end = Array.make n false;
      amember_sep = Array.make n false;
    }
  in
  ignore (a_skip_seps p);
  if a_is_kw p "module" then begin
    ignore (a_adv p);
    ignore (a_expect_ident p);
    a_require_sep p "the module declaration"
  end;
  ignore (a_skip_seps p);
  while (match (a_peek p).kind with Eof -> false | _ -> true) do
    a_parse_top_decl p;
    if (match (a_peek p).kind with Eof -> false | _ -> true) then
      a_require_sep p "this declaration";
    ignore (a_skip_seps p)
  done;
  {
    brace_kinds = p.abrace;
    generic = p.ageneric;
    type_ctx = p.atype;
    member_end = p.amember_end;
    member_sep = p.amember_sep;
  }

(* ------------------------------------------------------------------------- *)
(* Atoms: tokens, separators and comments in source order                     *)
(* ------------------------------------------------------------------------- *)

type part =
  | PToken of token * string * int * int * int * int  (* tok, text, idx, line0, line1, off *)
  | PSep of int * int * bool                           (* line, off, from semicolon *)
  | PComment of comment * int * int                    (* comment, line0, line1 *)

let part_off = function
  | PToken (_, _, _, _, _, off) -> off
  | PSep (_, off, _) -> off
  | PComment (c, _, _) -> c.coffset

let part_line0 = function
  | PToken (t, _, _, l0, _, _) -> l0
  | PSep (l, _, _) -> l
  | PComment (_, l0, _) -> l0

let part_line1 = function
  | PToken (_, _, _, _, l1, _) -> l1
  | PSep (l, _, _) -> l
  | PComment (_, _, l1) -> l1

type cmt_atom = {
  cmt : comment;
  c_trail : bool;
  c_next_same : bool;
  c_own : bool;
  c_break_after : bool;
  c_line0 : int;
  c_line1 : int;
}

type tok_atom = {
  tok : token;
  text : string;
  tidx : int;
  t_line0 : int;
  t_line1 : int;
}

type atom =
  | ATok of tok_atom
  | ASep of bool  (* true when the separator came from an explicit `;` *)
  | ACmt of cmt_atom

let atom_line0 = function
  | ATok t -> t.t_line0
  | ASep _ -> 0
  | ACmt c -> c.c_line0

let atom_line1 = function
  | ATok t -> t.t_line1
  | ASep _ -> 0
  | ACmt c -> c.c_line1

let build_atoms src tokens comments =
  let span_tbl = Hashtbl.create 512 in
  let spans, _ = Lexer.scan_source src in
  List.iter
    (fun ts ->
      let key = (ts.Lexer.ts_token.pos.line, ts.Lexer.ts_token.pos.col) in
      Hashtbl.replace span_tbl key (ts.Lexer.ts_start, ts.Lexer.ts_end, ts.Lexer.ts_end_line))
    spans;
  let parts = ref [] in
  List.iteri
    (fun idx tok ->
      match tok.kind with
      | Eof -> ()
      | Sep ->
          let off =
            match Hashtbl.find_opt span_tbl (tok.pos.line, tok.pos.col) with
            | Some (s, _, _) -> s
            | None -> 0
          in
          let semi = off < String.length src && src.[off] = ';' in
          parts := PSep (tok.pos.line, off, semi) :: !parts
      | _ ->
          let start, e, el =
            match Hashtbl.find_opt span_tbl (tok.pos.line, tok.pos.col) with
            | Some (s, e, el) -> (s, e, el)
            | None ->
                (* Fallback: reconstruct a reasonable span. *)
                let len = String.length src in
                (min len 0, min len 0, tok.pos.line)
          in
          let text =
            if e > start && e <= String.length src then String.sub src start (e - start)
            else ""
          in
          parts := PToken (tok, text, idx, tok.pos.line, el, start) :: !parts)
    tokens;
  List.iter
    (fun c -> parts := PComment (c, c.cpos.line, c.cend_line) :: !parts)
    comments;
  let parts = List.rev !parts in
  let parts = List.sort (fun a b -> compare (part_off a) (part_off b)) parts in
  let arr = Array.of_list parts in
  let n = Array.length arr in
  let atoms = Array.make n (ASep false) in
  for i = 0 to n - 1 do
    match arr.(i) with
    | PToken (tok, text, idx, l0, l1, _) ->
        atoms.(i) <- ATok { tok; text; tidx = idx; t_line0 = l0; t_line1 = l1 }
    | PSep (_, _, semi) -> atoms.(i) <- ASep semi
    | PComment (cmt, l0, l1) ->
        let prev_l1 = if i > 0 then part_line1 arr.(i - 1) else (-1) in
        let next_l0 = if i + 1 < n then part_line0 arr.(i + 1) else (-1) in
        let c_trail = prev_l1 = l0 in
        let c_next_same = next_l0 = l1 && next_l0 <> -1 in
        let c_own = (not c_trail) && (not c_next_same) in
        let c_break_after =
          match cmt.ckind with
          | LineComment | DocComment -> true
          | BlockComment -> String.contains cmt.ctext '\n' || not c_next_same
        in
        atoms.(i) <-
          ACmt
            { cmt; c_trail; c_next_same; c_own; c_break_after; c_line0 = l0;
              c_line1 = l1 }
  done;
  (atoms, n)

(* Determine which parenthesis/bracket/map groups must be broken across
   lines because they contain comments that cannot stay inline. *)
let compute_group_multiline tokens atoms =
  let n = List.length tokens in
  let multi = Array.make n false in
  let stack = ref [] in
  Array.iter
    (fun atom ->
      match atom with
      | ATok t ->
          (match t.tok.kind with
           | Op "(" | Op "[" | Op "{" -> stack := t.tidx :: !stack
           | Op ")" | Op "]" | Op "}" ->
               (match !stack with _ :: rest -> stack := rest | [] -> ())
           | _ -> ())
      | ASep _ -> ()
      | ACmt c ->
          let triggers =
            match c.cmt.ckind with
            | LineComment | DocComment -> true
            | BlockComment ->
                String.contains c.cmt.ctext '\n' || not (c.c_trail && c.c_next_same)
          in
          if triggers then
            match !stack with
            | top :: _ -> multi.(top) <- true
            | [] -> ())
    atoms;
  multi

(* ------------------------------------------------------------------------- *)
(* Output writer                                                              *)
(* ------------------------------------------------------------------------- *)

type prev_info = {
  p_kind : kind;
  p_text : string;
  p_generic : bool;
  p_type : bool;
  p_unary : bool;
  p_after_dot : bool;
}

type block_kind = BKBlock | BKRecord | BKChoice | BKInterface

type frame = {
  fkind : frame_kind;
  base : int;
  multiline : bool;
  empty : bool;
  mutable pending : bool;
  mutable fresh : bool;
}

and frame_kind = FBlock of block_kind | FGroup of char

type formatter = {
  buf : Buffer.t;
  mutable indent : int;
  mutable at_line_start : bool;
  mutable saw : bool;
  mutable last_end_line : int;
  mutable cur_line_indent : int;
  mutable suppress_blank : bool;
  mutable pending_space : bool;
  mutable prev : prev_info option;
  mutable frames : frame list;
  ann : annotations;
  multi : bool array;
  atoms : atom array;
  an : int;
}

let top_frame st = match st.frames with f :: _ -> Some f | [] -> None

let break_line st =
  if not st.at_line_start then begin
    Buffer.add_char st.buf '\n';
    st.at_line_start <- true
  end;
  st.pending_space <- false

let ensure_blank st =
  if st.saw then begin
    if not st.at_line_start then break_line st;
    let len = Buffer.length st.buf in
    if len >= 2 && Buffer.nth st.buf (len - 1) = '\n' && Buffer.nth st.buf (len - 2) = '\n' then ()
    else if len >= 1 && Buffer.nth st.buf (len - 1) = '\n' then Buffer.add_char st.buf '\n'
  end

let write_indent st =
  if st.at_line_start then begin
    st.at_line_start <- false;
    st.cur_line_indent <- st.indent;
    for _ = 1 to st.indent * 4 do Buffer.add_char st.buf ' ' done
  end

let write_text st s =
  write_indent st;
  Buffer.add_string st.buf s;
  st.saw <- true;
  (match String.rindex_opt s '\n' with
   | Some k -> st.at_line_start <- (k = String.length s - 1)
   | None -> st.at_line_start <- false)

let emit_space st =
  if not st.at_line_start then begin
    let len = Buffer.length st.buf in
    if len > 0 then begin
      let last = Buffer.nth st.buf (len - 1) in
      if last <> ' ' && last <> '\n' then Buffer.add_char st.buf ' '
    end
  end

let begin_atom_line st ~force_break line0 =
  if force_break then break_line st;
  if st.at_line_start && st.saw then begin
    if not st.suppress_blank && line0 > st.last_end_line + 1 then ensure_blank st;
    st.suppress_blank <- false
  end

(* ------------------------------------------------------------------------- *)
(* Spacing decisions                                                          *)
(* ------------------------------------------------------------------------- *)

let is_value_ending_kind = function
  | Ident _ | Int _ | Float _ | Char _ | Str _ | Raw _ | Underscore -> true
  | _ -> false

let compute_unary pv =
  match pv with
  | None -> true
  | Some p ->
      (match p.p_kind with
       | Op s ->
           not (s = ")" || s = "]" || s = "}" || s = "." || (s = ">" && p.p_generic))
       | Kw k ->
           if p.p_after_dot then false
           else not (k = "true" || k = "false" || k = "none" || k = "self")
       | _ -> false)

let base_need_space p cur_kind cur_generic cur_unary =
  let ptext = p.p_text in
  let pkind = p.p_kind in
  let after_open_or_dot () =
    p.p_unary
    || ptext = "."
    || (p.p_generic && ptext = "<")
    || (match pkind with Op "(" | Op "[" -> true | _ -> false)
  in
  match cur_kind with
  | Op ")" | Op "]" | Op "," | Op ":" | Op "." | Op ";" -> false
  | Op "(" ->
      if after_open_or_dot () then false
      else begin
        match pkind with
        | Op ("(" | "[" | ")" | "]" | "}") -> false
        | Op ">" -> not p.p_generic
        | Op ">>" -> not p.p_generic
        | Ident _ | Underscore -> false
        | Kw k ->
            if p.p_after_dot then false
            else if k = "asm" || k = "naked_asm" then false
            else if k = "function" then not p.p_type
            else if k = "self" || k = "true" || k = "false" || k = "none" then false
            else true
        | _ -> true
      end
  | Op "[" ->
      if after_open_or_dot () then false
      else begin
        match pkind with
        | Op ("(" | "[" | ")" | "]" | "}") -> false
        | Op ">" | Op ">>" -> not p.p_generic
        | (Ident _ | Underscore | Int _ | Float _ | Char _ | Str _ | Raw _) -> false
        | Kw k ->
            if p.p_after_dot then false
            else if k = "self" || k = "true" || k = "false" || k = "none" then false
            else true
        | _ -> true
      end
  | Op "{" ->
      if after_open_or_dot () then false
      else begin
        match pkind with
        | Op "(" | Op "[" | Op "{" -> false
        | _ -> true
      end
  | Op ("<" | ">" | ">>") when cur_generic -> false
  | Op ("-" | "+" | "~") when cur_unary ->
      if ptext = "." || (p.p_generic && ptext = "<") then false
      else (match pkind with Op "(" | Op "[" | Op "{" -> false | _ -> true)
  | Op _ -> true
  | (Ident _ | Int _ | Float _ | Char _ | Str _ | Raw _ | Underscore | Kw _) ->
      if p.p_unary || ptext = "." || (p.p_generic && ptext = "<") then false
      else (match pkind with
            | Op "(" | Op "[" | Op "{" -> false
            | _ -> true)
  | Newline | Sep | Eof -> false

(* Avoid silently fusing two tokens into a different multi-character operator
   or a comment opener when we are about to omit a separating space. *)
let would_merge a b =
  if a = "" || b = "" then false
  else
    let last = a.[String.length a - 1] in
    let first = b.[0] in
    let is_op = function
      | '+' | '-' | '*' | '/' | '%' | '<' | '>' | '=' | '&' | '|' | '^' | '~'
      | '!' | ':' | '.' -> true
      | _ -> false
    in
    if not (is_op last && is_op first) then false
    else
      let pair = Printf.sprintf "%c%c" last first in
      pair = "//" || pair = "/*" || pair = "->" || pair = "=>" || pair = "=="
      || pair = "!=" || pair = "<=" || pair = ">=" || pair = "&&" || pair = "||"
      || pair = "++" || pair = "--" || pair = "::" || pair = ":=" || pair = ".."
      || pair = "<>" || pair = "&^" || pair = "<-" || pair = "<<" || pair = ">>"
      || (match last, first with
          | ('+' | '-' | '*' | '/' | '%' | '&' | '|' | '^' | '<' | '>'), '=' -> true
          | _ -> false)

let need_space st cur_kind cur_text cur_generic cur_unary =
  if st.at_line_start then false
  else
    match st.prev with
    | None -> false
    | Some p ->
        let need = base_need_space p cur_kind cur_generic cur_unary in
        let need =
          if st.pending_space then
            match cur_kind with
            | Op (")" | "]" | "}" | "," | "." | ":") -> need
            | _ -> true
          else need
        in
        if need then true
        else if p.p_generic && p.p_text = ">" && cur_generic && cur_kind = Op ">" then false
        else would_merge p.p_text cur_text

(* ------------------------------------------------------------------------- *)
(* Comment writing                                                            *)
(* ------------------------------------------------------------------------- *)

let write_block_comment_text st cmt =
  let text = normalize_newlines cmt.ctext in
  let lines = split_lines text in
  match lines with
  | [ single ] -> write_text st single
  | first :: rest ->
      let orig_col0 = max 0 (cmt.cpos.col - 1) in
      let base_spaces =
        let level = if st.at_line_start then st.indent else st.cur_line_indent in
        level * 4
      in
      write_text st first;
      List.iter
        (fun line ->
          Buffer.add_char st.buf '\n';
          let rel = ltrim_up_to orig_col0 line in
          if rel <> "" then begin
            Buffer.add_string st.buf (String.make base_spaces ' ');
            Buffer.add_string st.buf rel
          end)
        rest;
      st.saw <- true;
      let last = List.nth lines (List.length lines - 1) in
      st.at_line_start <- last = ""
  | [] -> ()

(* ------------------------------------------------------------------------- *)
(* Main printer                                                               *)
(* ------------------------------------------------------------------------- *)

let brace_kind_at st tidx =
  match st.ann.brace_kinds.(tidx) with
  | Some k -> k
  | None -> BBlock

let is_block_brace_kind = function
  | BBlock | BRecord | BChoice | BInterface -> true
  | BMap -> false

let frame_of_block_kind = function
  | BBlock -> BKBlock
  | BRecord -> BKRecord
  | BChoice -> BKChoice
  | BInterface -> BKInterface
  | BMap -> BKBlock

let post_token st tok text tidx cur_generic cur_type cur_unary prev_before =
  if st.ann.member_end.(tidx) then begin
    Buffer.add_char st.buf ',';
    st.at_line_start <- false;
    st.saw <- true;
    (match st.frames with
     | f :: _ ->
         (match f.fkind with
          | FBlock (BKRecord | BKChoice | BKInterface) ->
              f.pending <- true;
              f.fresh <- false
          | _ -> ())
     | [] -> ())
  end;
  st.prev <-
    Some
      {
        p_kind = tok.kind;
        p_text = text;
        p_generic = cur_generic;
        p_type = cur_type;
        p_unary = cur_unary;
        p_after_dot = (match prev_before with Some p -> p.p_text = "." | None -> false);
      }

let handle_open_brace st atom tok text tidx ~is_block base =
  if is_block then begin
    let kind = brace_kind_at st tidx in
    let empty =
      let next_i = atom in
      if next_i + 1 < st.an then
        match st.atoms.(next_i + 1) with
        | ATok t -> t.tok.kind = Op "}"
        | _ -> false
      else false
    in
    let frame =
      if empty then
        { fkind = FBlock (frame_of_block_kind kind); base; multiline = false;
          empty = true; pending = false; fresh = false }
      else
        { fkind = FBlock (frame_of_block_kind kind); base; multiline = true;
          empty = false; pending = true; fresh = true }
    in
    st.frames <- frame :: st.frames;
    if not empty then st.indent <- base + 1
  end else begin
    let ml = st.multi.(tidx) in
    let frame =
      { fkind = FGroup '{'; base; multiline = ml; empty = false;
        pending = ml; fresh = ml }
    in
    st.frames <- frame :: st.frames;
    if ml then st.indent <- base + 1
  end;
  ignore text; ignore tok

let handle_open_group st tidx ~gkind base =
  let ml = st.multi.(tidx) in
  let frame =
    { fkind = FGroup gkind; base; multiline = ml; empty = false;
      pending = ml; fresh = ml }
  in
  st.frames <- frame :: st.frames;
  if ml then st.indent <- base + 1

let handle_close st atom tok text tidx cur_generic =
  let prev_before = st.prev in
  st.pending_space <- false;
  (match top_frame st with
   | None ->
       (* Should not happen on valid input; write defensively. *)
       write_text st text;
       st.last_end_line <- (match atom with ATok t -> t.t_line1 | _ -> st.last_end_line)
   | Some f ->
       let cur_type = st.ann.type_ctx.(tidx) in
       (match f.fkind with
        | FBlock _ ->
            if f.empty then begin
              write_text st text;
              st.frames <- (match st.frames with _ :: rest -> rest | [] -> [])
            end else begin
              break_line st;
              st.indent <- f.base;
              write_text st text;
              st.frames <- (match st.frames with _ :: rest -> rest | [] -> []);
              st.indent <- f.base
            end
        | FGroup _ ->
            if f.multiline then begin
              break_line st;
              st.indent <- f.base;
              write_text st text;
              st.frames <- (match st.frames with _ :: rest -> rest | [] -> []);
              st.indent <- f.base
            end else begin
              write_text st text;
              st.frames <- (match st.frames with _ :: rest -> rest | [] -> [])
            end);
       st.last_end_line <- (match atom with ATok t -> t.t_line1 | _ -> st.last_end_line);
       post_token st tok text tidx cur_generic cur_type false prev_before)

let handle_sep st ~semi =
  let need_semi =
    semi &&
    (match st.prev with
     | Some p ->
         not
           (Lexer.can_end_statement
              { kind = p.p_kind; pos = { Ast.line = 1; col = 1 } }
              p.p_after_dot)
     | None -> false)
  in
  if need_semi && not st.at_line_start then begin
    st.pending_space <- false;
    Buffer.add_char st.buf ';';
    st.saw <- true
  end else if need_semi then begin
    st.pending_space <- false;
    write_indent st;
    Buffer.add_char st.buf ';';
    st.saw <- true
  end;
  (match top_frame st with
   | Some f -> f.pending <- false; f.fresh <- false
   | None -> ());
  break_line st;
  st.pending_space <- false;
  st.prev <- None

let handle_comment st atoms i c =
  let cmt = c.cmt in
  let is_line = cmt.ckind <> BlockComment in
  let trailing_output = c.c_trail && not st.at_line_start in
  (* Clear/consume pending frame breaks appropriately. *)
  let consume_pending_for_new_line () =
    match top_frame st with
    | Some f when f.pending ->
        let was_fresh = f.fresh in
        f.pending <- false;
        f.fresh <- false;
        if was_fresh then begin
          st.suppress_blank <- true;
          (match f.fkind with FBlock _ -> st.prev <- None | _ -> ())
        end;
        (match f.fkind with
         | FBlock (BKRecord | BKChoice | BKInterface) -> st.prev <- None
         | _ -> ())
    | _ -> ()
  in
  if trailing_output then begin
    (* Same output line as previous content: keep a space and emit comment. *)
    emit_space st;
    if is_line then begin
      let text = rtrim_horizontal cmt.ctext in
      write_text st text;
      (match top_frame st with
       | Some f -> f.fresh <- false; f.pending <- false
       | None -> ());
      break_line st;
      st.last_end_line <- c.c_line1
    end else begin
      write_block_comment_text st cmt;
      st.last_end_line <- c.c_line1;
      (match top_frame st with
       | Some f ->
           f.fresh <- false;
           if c.c_break_after then begin
             f.pending <- false;
             break_line st
           end
       | None -> if c.c_break_after then break_line st);
      if not c.c_break_after then st.pending_space <- true
    end
  end else begin
    consume_pending_for_new_line ();
    let force = not st.at_line_start in
    begin_atom_line st ~force_break:force c.c_line0;
    if is_line then begin
      let text = rtrim_horizontal cmt.ctext in
      write_text st text;
      (match top_frame st with
       | Some f -> f.fresh <- false
       | None -> ());
      break_line st;
      st.last_end_line <- c.c_line1
    end else begin
      write_block_comment_text st cmt;
      st.last_end_line <- c.c_line1;
      (match top_frame st with
       | Some f -> f.fresh <- false
       | None -> ());
      if c.c_break_after then begin
        (match top_frame st with Some f -> f.pending <- false | None -> ());
        break_line st
      end else st.pending_space <- true
    end
  end;
  ignore atoms;
  ignore i

let next_non_comment_tok atoms i n =
  let rec go j =
    if j >= n then None
    else
      match atoms.(j) with
      | ACmt _ -> go (j + 1)
      | ATok t -> Some t
      | ASep _ -> None
  in
  go (i + 1)

let is_trailing_comma_to_skip st atoms i =
  match next_non_comment_tok atoms i st.an with
  | Some t ->
      (match t.tok.kind with
       | Op (")" | "]" | "}") ->
           (match top_frame st with
            | Some f ->
                (match f.fkind with FGroup _ -> not f.multiline | _ -> false)
            | None -> false)
       | Op (">" | ">>") when t.tidx >= 0 && st.ann.generic.(t.tidx) -> true
       | _ -> false)
  | None -> false

let handle_tok st atoms i a =
  let tok = a.tok in
  let text = a.text in
  let tidx = a.tidx in
  let line0 = a.t_line0 in
  let line1 = a.t_line1 in
  let kind = tok.kind in
  let cur_generic = st.ann.generic.(tidx) in
  let cur_type = st.ann.type_ctx.(tidx) in
  let cur_unary =
    match kind with
    | Op ("-" | "+") -> compute_unary st.prev
    | Op "~" -> true
    | _ -> false
  in
  (* Pending breaks from an opened block/group or a finished record member. *)
  (match top_frame st with
   | Some f when f.pending ->
       let was_fresh = f.fresh in
       f.pending <- false;
       f.fresh <- false;
       if was_fresh then begin
         st.suppress_blank <- true;
         (match f.fkind with FBlock _ -> st.prev <- None | _ -> ())
       end;
       (match f.fkind with
        | FBlock (BKRecord | BKChoice | BKInterface) -> st.prev <- None
        | _ -> ());
       break_line st
   | _ -> ());
  let need =
    match kind with
    | Op "{" when is_block_brace_kind (brace_kind_at st tidx) -> not st.at_line_start && st.prev <> None
    | _ -> need_space st kind text cur_generic cur_unary
  in
  st.pending_space <- false;
  if need then emit_space st;
  let base = if st.at_line_start then st.indent else st.cur_line_indent in
  begin_atom_line st ~force_break:false line0;
  (* begin_atom_line may have inserted a blank line; base stays the line's
     indent level, which equals st.indent if we were at a line start. *)
  let prev_before = st.prev in
  write_text st text;
  st.last_end_line <- line1;
  (match kind with
   | Op "(" -> handle_open_group st tidx ~gkind:'(' base
   | Op "[" -> handle_open_group st tidx ~gkind:'[' base
   | Op "{" ->
       let kind_b = brace_kind_at st tidx in
       handle_open_brace st i tok text tidx
         ~is_block:(is_block_brace_kind kind_b) base
   | _ -> ());
  post_token st tok text tidx cur_generic cur_type cur_unary prev_before

(* ------------------------------------------------------------------------- *)
(* Entry point                                                                *)
(* ------------------------------------------------------------------------- *)

let format_source source =
  let src = normalize_newlines source in
  let spans, comments = Lexer.scan_source src in
  let raw_tokens = List.map (fun ts -> ts.Lexer.ts_token) spans in
  let tokens = Lexer.layout raw_tokens in
  (* Validate syntax with the real parser first (also produces the canonical
     error messages on invalid input). *)
  ignore (Parser.parse_program_tokens tokens);
  let ann = annotate_tokens tokens in
  let atoms, an = build_atoms src tokens comments in
  let multi = compute_group_multiline tokens atoms in
  let st =
    {
      buf = Buffer.create (String.length src + 64);
      indent = 0;
      at_line_start = true;
      saw = false;
      last_end_line = 0;
      cur_line_indent = 0;
      suppress_blank = false;
      pending_space = false;
      prev = None;
      frames = [];
      ann;
      multi;
      atoms;
      an;
    }
  in
  let i = ref 0 in
  while !i < an do
    (match atoms.(!i) with
     | ASep semi ->
         (* A separator produced inside a single-line map glyph is not a
            statement boundary; map entries are separated by commas. *)
         (match top_frame st with
          | Some f when (match f.fkind with FGroup '{' -> true | _ -> false) ->
              (* Map literal/type: newline from layout is just trivia. *)
              ignore ()
          | _ -> handle_sep st ~semi)
     | ACmt c -> handle_comment st atoms !i c
     | ATok a ->
         (match a.tok.kind with
          | Op (")" | "]" | "}") ->
              let cur_generic = ann.generic.(a.tidx) in
              handle_close st atoms.(!i) a.tok a.text a.tidx cur_generic
          | Op "," when ann.member_sep.(a.tidx) ->
              (* Explicit comma between record/choice/interface members: the
                 canonical member comma is emitted at [member_end]. *)
              ()
          | Op "," when is_trailing_comma_to_skip st atoms !i ->
              (* Trailing commas belong only to multiline layouts. *)
              ()
          | _ -> handle_tok st atoms !i a));
    incr i
  done;
  let s = Buffer.contents st.buf in
  let n = ref (String.length s) in
  while !n > 0 && s.[!n - 1] = '\n' do decr n done;
  if !n = 0 then "" else String.sub s 0 !n ^ "\n"

(* Parse-only helper for tooling/tests.  Raises Ast.Error on syntax errors. *)
let check_source source =
  let src = normalize_newlines source in
  ignore (Parser.parse_program src)

(* Structural parse equality check: compare parser accepted tokens by running
   the real parser on both sources.  This is a lightweight helper; callers
   that need deep AST comparison can compare lowered output. *)
let both_parse a b =
  (try check_source a; true with _ -> false)
  && (try check_source b; true with _ -> false)
