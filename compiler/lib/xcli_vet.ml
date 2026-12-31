(* `x vet`: conservative static checks over the parsed AST.

   Rules (all warnings):
     1. mixed-precedence binary chains without parentheses where readers of
        other languages could misread the grouping:
          - shifts `<<`/`>>` mixed with `+`/`-`;
          - bitwise `&`/`^`/`|` mixed with shifts `<<`/`>>`;
          - bitwise `&`/`^`/`|` mixed with comparisons;
          - `and` mixed with `or`.
        Parenthesized subexpressions are detected heuristically from the
        source text immediately before the child expression's start position.
     2. nested comparison expressions (e.g. `a < (b < c)`), since comparison
        operators are non-associative in X and cannot be chained.
     3. statements after `return`, `throw`, `break` or `continue` in the same
        block (only the first unreachable statement per block tail).

   Parsing only: imports, types and names are not checked. *)

type diag = Xcli_json.diagnostic

let fail_usage msg =
  Printf.eprintf "x vet: %s\n%s\n" msg (Xcli_help.for_command "vet");
  exit 2

let is_cmp = function
  | "==" | "!=" | "<" | "<=" | ">" | ">=" | "in" -> true
  | _ -> false

let is_rel = function "<" | "<=" | ">" | ">=" -> true | _ -> false
let is_bit = function "&" | "^" | "|" -> true | _ -> false
let is_shift = function "<<" | ">>" -> true | _ -> false
let is_add = function "+" | "-" -> true | _ -> false

let mixed_warning parent child =
  if (is_shift parent && is_add child) || (is_add parent && is_shift child)
  then
    Some
      "mixed `<<`/`>>` and `+`/`-` without parentheses; `+`/`-` bind tighter than shifts in X; add parentheses to make the grouping explicit"
  else if
    (is_bit parent && is_shift child) || (is_shift parent && is_bit child)
  then
    Some
      "mixed bitwise `&`/`^`/`|` and shift `<<`/`>>` without parentheses; shifts bind tighter than bitwise operators in X; add parentheses to make the grouping explicit"
  else if (is_cmp parent && is_bit child) || (is_bit parent && is_cmp child)
  then
    Some
      "mixed comparison and bitwise `&`/`^`/`|` without parentheses; bitwise operators bind tighter than comparisons in X (unlike C); add parentheses to make the grouping explicit"
  else if
    (parent = "and" && child = "or") || (parent = "or" && child = "and")
  then
    Some
      "mixed `and` and `or` without parentheses; `and` binds tighter than `or`; add parentheses to make the grouping explicit"
  else None

let build_line_starts src =
  let starts = ref [ 0 ] in
  String.iteri
    (fun i c -> if c = '\n' then starts := (i + 1) :: !starts)
    src;
  Array.of_list (List.rev !starts)

let is_space = function ' ' | '\t' | '\n' | '\r' | '\012' -> true | _ -> false

(* Look backwards from [pos] over whitespace; if the nearest non-whitespace
   byte is `(`, treat the expression as explicitly parenthesized. *)
let is_parenthesized src starts (pos : Ast.pos) =
  if pos.line < 1 || pos.line > Array.length starts then false
  else
    let idx = starts.(pos.line - 1) + (pos.col - 1) in
    let i = ref (min (String.length src) idx - 1) in
    while !i >= 0 && is_space src.[!i] do
      decr i
    done;
    !i >= 0 && src.[!i] = '('

type ctx = {
  file : string;
  src : string;
  starts : int array;
  mutable diags : diag list;
}

let warn ctx (pos : Ast.pos) message =
  let d =
    Xdiag.warning_diag ~phase:"vet" ~file:ctx.file ~line:pos.line
      ~column:pos.col ~message ()
  in
  ctx.diags <- d :: ctx.diags

let rec visit_literal ctx = function
  | Ast.LString frags ->
      List.iter
        (function Ast.SInterp e -> visit_expr ctx e | Ast.SLit _ -> ())
        frags
  | _ -> ()

and visit_expr ctx (e : Ast.expr) =
  let ed = e.Ast.edesc in
  match ed with
  | Ast.ELit lit -> visit_literal ctx lit
  | Ast.EUnit | Ast.EVar _ | Ast.ESelf | Ast.EChannelNew _ -> ()
  | Ast.EUnary (_, inner) -> visit_expr ctx inner
  | Ast.EBinary (op, left, right) -> (
      (match left.edesc with
       | Ast.EBinary (lop, _, _)
         when not (is_parenthesized ctx.src ctx.starts left.epos) -> (
           match mixed_warning op lop with
           | Some msg -> warn ctx left.epos msg
           | None -> ())
       | _ -> ());
      (match right.edesc with
       | Ast.EBinary (rop, _, _)
         when not (is_parenthesized ctx.src ctx.starts right.epos) -> (
           match mixed_warning op rop with
           | Some msg -> warn ctx right.epos msg
           | None -> ())
       | _ -> ());
      if is_rel op then begin
        let nested child =
          match child.Ast.edesc with
          | Ast.EBinary (cop, _, _) when is_cmp cop -> true
          | _ -> false
        in
        if nested left || nested right then
          warn ctx e.epos
            "comparison operators cannot be chained in X; compare one relation at a time and combine results with `and`"
      end;
      visit_expr ctx left;
      visit_expr ctx right)
  | Ast.ERange (a, b, _) ->
      visit_expr ctx a;
      visit_expr ctx b
  | Ast.EIs (inner, _) | Ast.EAs (inner, _) | Ast.EMember (inner, _) ->
      visit_expr ctx inner
  | Ast.ECall (fn, args) ->
      visit_expr ctx fn;
      List.iter (fun (a : Ast.arg) -> visit_expr ctx a.arg_value) args
  | Ast.EMethodCall (obj, _, args) ->
      visit_expr ctx obj;
      List.iter (fun (a : Ast.arg) -> visit_expr ctx a.arg_value) args
  | Ast.EIndex (a, b) ->
      visit_expr ctx a;
      visit_expr ctx b
  | Ast.ESlice (target, start_, stop) -> (
      visit_expr ctx target;
      (match start_ with
       | Ast.StartOmitted -> ()
       | Ast.StartFrom e -> visit_expr ctx e);
      match stop with
      | Ast.StopOmitted -> ()
      | Ast.StopUntil e | Ast.StopThrough e -> visit_expr ctx e)
  | Ast.EList es | Ast.ETuple es -> List.iter (visit_expr ctx) es
  | Ast.EMap pairs ->
      List.iter
        (fun (k, v) ->
           visit_expr ctx k;
           visit_expr ctx v)
        pairs
  | Ast.EAnonFunc f -> visit_func ctx f
  | Ast.EInlineAsm a ->
      List.iter
        (fun (o : Ast.asm_operand) -> visit_expr ctx o.ao_expr)
        (a.ia_outputs @ a.ia_inputs)

and visit_func ctx (f : Ast.func_decl) =
  List.iter
    (fun (p : Ast.param) ->
       match p.pdefault with
       | Some e -> visit_expr ctx e
       | None -> ())
    f.fparams;
  check_block ctx f.fbody

and visit_stmt ctx (s : Ast.stmt) =
  match s.Ast.sdesc with
  | Ast.SLet { value; _ } -> visit_expr ctx value
  | Ast.SAssign { target; value; _ } ->
      visit_expr ctx target;
      visit_expr ctx value
  | Ast.SIf { cond; then_block; else_block } -> (
      visit_expr ctx cond;
      check_block ctx then_block;
      match else_block with
      | Some b -> check_block ctx b
      | None -> ())
  | Ast.SWhile { cond; body } ->
      visit_expr ctx cond;
      check_block ctx body
  | Ast.SLoop body -> check_block ctx body
  | Ast.SLabeled (_, inner) -> visit_stmt ctx inner
  | Ast.SFor { iterable; body; _ } ->
      visit_expr ctx iterable;
      check_block ctx body
  | Ast.SWhen { subject; arms } ->
      visit_expr ctx subject;
      List.iter
        (fun (arm : Ast.when_arm) ->
           (match arm.arm_guard with
            | Some g -> visit_expr ctx g
            | None -> ());
           check_block ctx arm.arm_body)
        arms
  | Ast.SBreak _ | Ast.SContinue _ -> ()
  | Ast.SReturn e -> (
      match e with Some value -> visit_expr ctx value | None -> ())
  | Ast.SThrow e -> visit_expr ctx e
  | Ast.STry { body; catches; finally } -> (
      check_block ctx body;
      List.iter
        (fun (c : Ast.catch_clause) -> check_block ctx c.catch_body)
        catches;
      match finally with
      | Some b -> check_block ctx b
      | None -> ())
  | Ast.SConcurrently body -> check_block ctx body
  | Ast.SWaitAny clauses ->
      List.iter
        (fun (cl : Ast.wait_clause) ->
           visit_expr ctx cl.wait_expr;
           check_block ctx cl.wait_body)
        clauses
  | Ast.SExpr e -> visit_expr ctx e

and check_block ctx block =
  let term = ref None in
  let reported = ref false in
  List.iter
    (fun (stmt : Ast.stmt) ->
       (match !term with
        | Some kind when not !reported ->
            warn ctx stmt.spos
              (Printf.sprintf "unreachable statement after `%s`" kind);
            reported := true
        | _ -> ());
       visit_stmt ctx stmt;
       match (!term, stmt.sdesc) with
       | None, Ast.SReturn _ -> term := Some "return"
       | None, Ast.SThrow _ -> term := Some "throw"
       | None, Ast.SBreak _ -> term := Some "break"
       | None, Ast.SContinue _ -> term := Some "continue"
       | _ -> ())
    block

let visit_decl ctx = function
  | Ast.DFunction fd -> visit_func ctx fd
  | Ast.DRecord rd -> List.iter (visit_func ctx) rd.rec_methods
  | Ast.DChoice _ | Ast.DNewtype _ | Ast.DAlias _ | Ast.DGlobalAsm _
  | Ast.DModule _ | Ast.DImport _ ->
      ()
  | Ast.DInterface idf ->
      List.iter (fun (m, _) -> visit_func ctx m) idf.iface_methods
  | Ast.DConstant (_, _, e, _) -> visit_expr ctx e

let collect_program_diags file src (prog : Ast.program) =
  let ctx = { file; src; starts = build_line_starts src; diags = [] } in
  List.iter (visit_decl ctx) prog.Ast.declarations;
  List.stable_sort
    (fun (a : diag) (b : diag) ->
       compare (a.line, a.column) (b.line, b.column))
    (List.rev ctx.diags)

let report_error file src (pos : Ast.pos) msg =
  Printf.eprintf "%s:%d:%d: error: %s\n" file pos.Ast.line pos.Ast.col msg;
  let lines = String.split_on_char '\n' src in
  if pos.line >= 1 && pos.line <= List.length lines then begin
    let line = List.nth lines (pos.line - 1) in
    Printf.eprintf "  %s\n" line;
    let prefix_len = max 0 (pos.col - 1) in
    let prefix =
      if prefix_len > String.length line then String.length line else prefix_len
    in
    Printf.eprintf "  %s^\n" (String.make prefix ' ')
  end

let main args =
  let files = ref [] in
  let json = ref false in
  let chdir_used = ref false in
  let seen_command_arg = ref false in
  let bad_format v =
    fail_usage
      (Printf.sprintf "unsupported message format `%s` (expected json)" v)
  in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ ->
        print_string (Xcli_help.for_command "vet");
        exit 0
    | "-C" :: [] -> fail_usage "option `-C` requires a value"
    | "-C" :: v :: tl ->
        if !chdir_used then fail_usage "option `-C` may only be specified once";
        if !seen_command_arg then
          fail_usage "option `-C` must be the first option";
        if String.trim v = "" then
          fail_usage "option `-C` requires a non-empty directory";
        if not (Xcli_util.is_dir v) then
          fail_usage
            (Printf.sprintf
               "working directory `%s` does not exist or is not a directory" v);
        (try Sys.chdir v
         with Sys_error msg ->
           fail_usage
             (Printf.sprintf "cannot change directory to `%s`: %s" v msg));
        chdir_used := true;
        seen_command_arg := true;
        parse tl
    | "--json" :: tl ->
        seen_command_arg := true;
        json := true;
        parse tl
    | "--message-format" :: v :: tl ->
        seen_command_arg := true;
        if v <> "json" then bad_format v;
        json := true;
        parse tl
    | "--message-format" :: [] ->
        fail_usage "option `--message-format` requires a value"
    | "--message-format=json" :: tl ->
        seen_command_arg := true;
        json := true;
        parse tl
    | tok :: tl when Xcli_util.has_prefix ~prefix:"--message-format=" tok -> (
        seen_command_arg := true;
        match Xcli_util.strip_prefix ~prefix:"--message-format=" tok with
        | Some v ->
            if v <> "json" then bad_format v;
            json := true;
            parse tl
        | None -> parse tl)
    | tok :: _ when String.length tok > 0 && tok.[0] = '-' ->
        fail_usage (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl ->
        seen_command_arg := true;
        files := !files @ [ tok ];
        parse tl
  in
  parse args;
  let files = !files in
  if files = [] then fail_usage "missing input file";
  let files =
    List.concat_map
      (fun arg ->
         if Xcli_pkg.is_pattern_arg arg then
           match Xcli_pkg.expand_files ~pattern:arg ~cwd:(Sys.getcwd ()) with
           | Error msg ->
               Printf.eprintf "x vet: %s\n" msg;
               exit 2
           | Ok [] ->
               Printf.eprintf "x vet: no X source files matched `%s`\n" arg;
               exit 2
           | Ok fs -> fs
         else [ arg ])
      files
  in
  let all_diags = ref [] in
  let had_missing = ref false in
  let had_problem = ref false in
  let add_diag d = all_diags := d :: !all_diags in
  List.iter
    (fun file ->
       let src = try Ok (Xcli_util.read_file file) with Sys_error msg -> Error msg in
       match src with
       | Error msg ->
           had_missing := true;
           add_diag
             (Xdiag.error_diag ~phase:"io" ~file ~line:0 ~column:0 ~message:msg
                ());
           if not !json then Printf.eprintf "x: %s\n" msg
       | Ok src -> (
           try
             let prog = Parser.parse_program src in
             let ds = collect_program_diags file src prog in
             if ds <> [] then had_problem := true;
             List.iter
               (fun (d : diag) ->
                  add_diag d;
                  if not !json then
                    Printf.eprintf "%s:%d:%d: %s: %s\n" file d.line d.column
                      d.severity d.message)
               ds
           with
           | Ast.Error (pos, msg) ->
               had_problem := true;
               add_diag
                 (Xdiag.error_diag ~phase:"parse" ~file ~line:pos.Ast.line
                    ~column:pos.Ast.col ~message:msg ());
               if not !json then report_error file src pos msg
           | Failure msg ->
               had_problem := true;
               add_diag
                 (Xdiag.error_diag ~phase:"internal" ~file ~line:0 ~column:0
                    ~message:msg ());
               if not !json then Printf.eprintf "%s: error: %s\n" file msg
           | Sys_error msg ->
               had_problem := true;
               add_diag
                 (Xdiag.error_diag ~phase:"io" ~file ~line:0 ~column:0
                    ~message:msg ());
               if not !json then Printf.eprintf "x: %s\n" msg))
    files;
  let diags = List.rev !all_diags in
  let ok = (not !had_missing) && not !had_problem in
  if !json then begin
    print_string (Xcli_json.render ~ok diags);
    flush stdout
  end;
  if !had_missing then 2 else if !had_problem then 1 else 0
