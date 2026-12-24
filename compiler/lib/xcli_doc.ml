(* `x doc`: generate Markdown API documentation from the parsed AST.

   Only parsing is performed (no imports, type checking or lowering).  Doc
   text is taken from contiguous `///` or `//` comment lines immediately
   above each declaration; a blank line, annotation, or any other source line
   ends the comment block. *)

let fail_usage msg =
  Printf.eprintf "x doc: %s\n%s\n" msg (Xcli_help.for_command "doc");
  exit 2

let escape_string s =
  let b = Buffer.create (String.length s + 8) in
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

let type_params_str = function
  | [] -> ""
  | xs -> "<" ^ String.concat ", " xs ^ ">"

let rec string_of_expr (e : Ast.expr) =
  match e.Ast.edesc with
  | Ast.EUnit -> "()"
  | Ast.ELit lit -> (
      match lit with
      | Ast.LInt n -> Int64.to_string n
      | Ast.LFloat f -> Printf.sprintf "%g" f
      | Ast.LBool b -> if b then "true" else "false"
      | Ast.LChar c ->
          if c >= 32 && c < 127 then Printf.sprintf "'%c'" (Char.chr c)
          else Printf.sprintf "'\\u{%X}'" c
      | Ast.LString frags ->
          "\""
          ^ String.concat ""
              (List.map
                 (function
                   | Ast.SLit s -> escape_string s
                   | Ast.SInterp e -> "{" ^ string_of_expr e ^ "}")
                 frags)
          ^ "\""
      | Ast.LRawString s -> "`" ^ s ^ "`"
      | Ast.LNone -> "none")
  | Ast.EVar name -> name
  | Ast.ESelf -> "self"
  | Ast.EUnary (op, inner) ->
      if op = "not" then "not " ^ string_of_expr inner
      else op ^ string_of_expr inner
  | Ast.EBinary (op, l, r) ->
      string_of_expr l ^ " " ^ op ^ " " ^ string_of_expr r
  | Ast.ERange (a, b, through) ->
      string_of_expr a ^ (if through then " through " else " until ")
      ^ string_of_expr b
  | Ast.EIs (inner, ty) ->
      string_of_expr inner ^ " is " ^ Ast.string_of_type ty
  | Ast.EAs (inner, ty) ->
      string_of_expr inner ^ " as " ^ Ast.string_of_type ty
  | Ast.ECall (fn, args) ->
      string_of_expr fn ^ "(" ^ string_of_args args ^ ")"
  | Ast.EMethodCall (obj, name, args) ->
      string_of_expr obj ^ "." ^ name ^ "(" ^ string_of_args args ^ ")"
  | Ast.EMember (obj, name) -> string_of_expr obj ^ "." ^ name
  | Ast.EIndex (obj, idx) ->
      string_of_expr obj ^ "[" ^ string_of_expr idx ^ "]"
  | Ast.ESlice (obj, start_, stop) -> (
      let start_s =
        match start_ with
        | Ast.StartOmitted -> ""
        | Ast.StartFrom e -> "from " ^ string_of_expr e
      in
      let stop_s =
        match stop with
        | Ast.StopOmitted -> ""
        | Ast.StopUntil e -> (if start_s = "" then "" else " ") ^ "until " ^ string_of_expr e
        | Ast.StopThrough e ->
            (if start_s = "" then "" else " ") ^ "through " ^ string_of_expr e
      in
      string_of_expr obj ^ "[" ^ start_s ^ stop_s ^ "]")
  | Ast.EList es -> "[" ^ String.concat ", " (List.map string_of_expr es) ^ "]"
  | Ast.EMap pairs ->
      "{"
      ^ String.concat ", "
          (List.map
             (fun (k, v) -> string_of_expr k ^ ": " ^ string_of_expr v)
             pairs)
      ^ "}"
  | Ast.ETuple es -> "(" ^ String.concat ", " (List.map string_of_expr es) ^ ")"
  | Ast.EAnonFunc f ->
      "function (" ^ String.concat ", " (List.map param_str f.fparams) ^ ")"
      ^ (match f.fret with
         | Some t -> " -> " ^ Ast.string_of_type t
         | None -> "")
      ^ " { ... }"
  | Ast.EChannelNew (ty, dir) ->
      "Channel<"
      ^ (match dir with Some d -> d ^ ": " | None -> "")
      ^ Ast.string_of_type ty ^ ">()"
  | Ast.EInlineAsm a ->
      "asm(\"" ^ escape_string a.ia_template ^ "\")"

and string_of_args args =
  String.concat ", "
    (List.map
       (fun (a : Ast.arg) ->
          (match a.arg_name with Some n -> n ^ ": " | None -> "")
          ^ string_of_expr a.arg_value)
       args)

and param_str (p : Ast.param) =
  if p.pself then if p.pmutable then "mutable self" else "self"
  else
    (if p.pmutable then "mutable " else "")
    ^ p.pname ^ ": " ^ Ast.string_of_type p.ptype
    ^
    match p.pdefault with
    | Some e -> " = " ^ string_of_expr e
    | None -> ""

let function_signature (fd : Ast.func_decl) =
  (if fd.fnaked then "naked " else "")
  ^ "function " ^ fd.fname ^ type_params_str fd.ftype_params ^ "("
  ^ String.concat ", " (List.map param_str fd.fparams)
  ^ ")"
  ^
  match fd.fret with
  | Some t -> " -> " ^ Ast.string_of_type t
  | None -> ""

let field_line (f : Ast.field_decl) =
  f.fld_name ^ ": " ^ Ast.string_of_type f.fld_type

let signature_lines = function
  | Ast.DFunction fd -> [ function_signature fd ]
  | Ast.DRecord rd ->
      let header =
        "record " ^ rd.rec_name ^ type_params_str rd.rec_type_params
      in
      if rd.rec_fields = [] && rd.rec_methods = [] then [ header ^ " {}" ]
      else
        [ header ^ " {" ]
        @ List.map (fun f -> "    " ^ field_line f) rd.rec_fields
        @ List.map (fun m -> "    " ^ function_signature m) rd.rec_methods
        @ [ "}" ]
  | Ast.DChoice cd ->
      let header =
        "choice " ^ cd.choice_name ^ type_params_str cd.choice_type_params
      in
      if cd.choice_variants = [] then [ header ^ " {}" ]
      else
        [ header ^ " {" ]
        @ List.map
            (fun (v : Ast.variant_decl) ->
               if v.var_fields = [] then "    " ^ v.var_name
               else
                 "    " ^ v.var_name ^ "("
                 ^ String.concat ", " (List.map field_line v.var_fields)
                 ^ ")")
            cd.choice_variants
        @ [ "}" ]
  | Ast.DInterface idf ->
      let header =
        "interface " ^ idf.iface_name
        ^ type_params_str idf.iface_type_params
      in
      if idf.iface_methods = [] then [ header ^ " {}" ]
      else
        [ header ^ " {" ]
        @ List.map
            (fun (m, _) -> "    " ^ function_signature m)
            idf.iface_methods
        @ [ "}" ]
  | Ast.DNewtype (name, tps, ty, _) ->
      [ "newtype " ^ name ^ type_params_str tps ^ " = " ^ Ast.string_of_type ty ]
  | Ast.DAlias (name, tps, ty, _) ->
      [ "alias " ^ name ^ type_params_str tps ^ " = " ^ Ast.string_of_type ty ]
  | Ast.DConstant (name, ty, value, _) ->
      [
        "constant " ^ name
        ^ (match ty with Some t -> ": " ^ Ast.string_of_type t | None -> "")
        ^ " = " ^ string_of_expr value;
      ]
  | _ -> []

let kind_name = function
  | Ast.DFunction _ -> "function"
  | Ast.DRecord _ -> "record"
  | Ast.DChoice _ -> "choice"
  | Ast.DInterface _ -> "interface"
  | Ast.DNewtype _ -> "newtype"
  | Ast.DAlias _ -> "alias"
  | Ast.DConstant _ -> "constant"
  | _ -> "declaration"

let decl_name = function
  | Ast.DFunction fd -> fd.fname
  | Ast.DRecord rd -> rd.rec_name
  | Ast.DChoice cd -> cd.choice_name
  | Ast.DInterface idf -> idf.iface_name
  | Ast.DNewtype (n, _, _, _) | Ast.DAlias (n, _, _, _) -> n
  | Ast.DConstant (n, _, _, _) -> n
  | _ -> ""

let decl_pos = function
  | Ast.DFunction fd -> fd.fpos
  | Ast.DRecord rd -> rd.rec_pos
  | Ast.DChoice cd -> cd.choice_pos
  | Ast.DInterface idf -> idf.iface_pos
  | Ast.DNewtype (_, _, _, p) | Ast.DAlias (_, _, _, p)
  | Ast.DConstant (_, _, _, p) ->
      p
  | Ast.DModule (_, p) | Ast.DImport (_, _, p) | Ast.DGlobalAsm (_, p) -> p

let is_doc_decl = function
  | Ast.DFunction _ | Ast.DRecord _ | Ast.DChoice _ | Ast.DInterface _
  | Ast.DNewtype _ | Ast.DAlias _ | Ast.DConstant _ ->
      true
  | _ -> false

let is_exported prog = function
  | Ast.DFunction fd -> fd.fexport
  | Ast.DRecord rd -> rd.rec_export
  | Ast.DChoice cd -> cd.choice_export
  | Ast.DInterface idf -> idf.iface_export
  | Ast.DNewtype (n, _, _, _)
  | Ast.DAlias (n, _, _, _)
  | Ast.DConstant (n, _, _, _) ->
      List.mem n prog.Ast.decl_exports
  | _ -> false

let is_documented ~all prog decl =
  is_doc_decl decl
  && (all || prog.Ast.decl_exports = [] || is_exported prog decl)

let doc_line_of raw =
  let s = String.trim raw in
  let strip_marker n =
    let rest = String.sub s n (String.length s - n) in
    if String.length rest > 0 && rest.[0] = ' ' then
      String.sub rest 1 (String.length rest - 1)
    else rest
  in
  if Xcli_util.has_prefix ~prefix:"///" s then Some (strip_marker 3)
  else if Xcli_util.has_prefix ~prefix:"//" s then Some (strip_marker 2)
  else None

let rec drop_blank_front = function
  | "" :: rest -> drop_blank_front rest
  | xs -> xs

let drop_blank_back xs = List.rev (drop_blank_front (List.rev xs))

let extract_doc lines (pos : Ast.pos) =
  let n = Array.length lines in
  let rec loop i acc =
    if i < 0 || i >= n then acc
    else
      match doc_line_of lines.(i) with
      | Some text -> loop (i - 1) (text :: acc)
      | None -> acc
  in
  let collected = loop (pos.line - 2) [] in
  let cleaned = drop_blank_back (drop_blank_front collected) in
  if cleaned = [] then None else Some (String.concat "\n" cleaned)

let module_name_of file (prog : Ast.program) =
  match prog.module_name with
  | Some name -> name
  | None -> (
      let base = Xcli_util.posix_basename file in
      match Xcli_util.strip_suffix ~suffix:".x" base with
      | Some stem -> stem
      | None -> base)

let render ~all file src (prog : Ast.program) =
  let lines = Array.of_list (Xcli_util.split_lines src) in
  let decls = List.filter (is_documented ~all prog) prog.declarations in
  let counts =
    List.fold_left
      (fun (fn, rec_, ch, iface, nt, al, co, total) d ->
         match d with
         | Ast.DFunction _ -> (fn + 1, rec_, ch, iface, nt, al, co, total + 1)
         | Ast.DRecord _ -> (fn, rec_ + 1, ch, iface, nt, al, co, total + 1)
         | Ast.DChoice _ -> (fn, rec_, ch + 1, iface, nt, al, co, total + 1)
         | Ast.DInterface _ -> (fn, rec_, ch, iface + 1, nt, al, co, total + 1)
         | Ast.DNewtype _ -> (fn, rec_, ch, iface, nt + 1, al, co, total + 1)
         | Ast.DAlias _ -> (fn, rec_, ch, iface, nt, al + 1, co, total + 1)
         | Ast.DConstant _ -> (fn, rec_, ch, iface, nt, al, co + 1, total + 1)
         | _ -> (fn, rec_, ch, iface, nt, al, co, total))
      (0, 0, 0, 0, 0, 0, 0, 0) decls
  in
  let fn, rec_, ch, iface, nt, al, co, total = counts in
  let summary =
    Printf.sprintf
      "Summary: %d declarations (functions: %d, records: %d, choices: %d, interfaces: %d, newtypes: %d, aliases: %d, constants: %d)"
      total fn rec_ ch iface nt al co
  in
  let sections =
    List.map
      (fun d ->
         let heading = "## " ^ kind_name d ^ " " ^ decl_name d in
         let sig_block =
           heading ^ "\n\n```x\n"
           ^ String.concat "\n" (signature_lines d)
           ^ "\n```"
         in
         match extract_doc lines (decl_pos d) with
         | Some doc -> sig_block ^ "\n\n" ^ doc
         | None -> sig_block)
      decls
  in
  String.concat "\n\n"
    (("# module " ^ module_name_of file prog) :: summary :: sections)
  ^ "\n"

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
  let file = ref None in
  let out = ref None in
  let all = ref false in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ ->
        print_string (Xcli_help.for_command "doc");
        exit 0
    | "--all" :: tl ->
        all := true;
        parse tl
    | "-o" :: [] -> fail_usage "option `-o` requires a value"
    | "-o" :: v :: tl ->
        out := Some v;
        parse tl
    | tok :: _ when String.length tok > 0 && tok.[0] = '-' ->
        fail_usage (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> (
        match !file with
        | None ->
            file := Some tok;
            parse tl
        | Some _ -> fail_usage (Printf.sprintf "unexpected argument `%s`" tok))
  in
  parse args;
  let file =
    match !file with Some f -> f | None -> fail_usage "missing input file"
  in
  let src =
    try Xcli_util.read_file file
    with Sys_error msg ->
      Printf.eprintf "x: %s\n" msg;
      exit 2
  in
  try
    let prog = Parser.parse_program src in
    let doc = render ~all:!all file src prog in
    (match !out with
     | None ->
         print_string doc;
         flush stdout
     | Some path -> (
         try Xcli_util.write_file path doc
         with Sys_error msg ->
           Printf.eprintf "x: %s\n" msg;
           exit 2));
    0
  with
  | Ast.Error (pos, msg) ->
      report_error file src pos msg;
      1
  | Failure msg ->
      Printf.eprintf "%s: error: %s\n" file msg;
      1
