(** X-Syntax (XCA2 section 5.3, ADR-002): lossless syntax layer.

    The lexer emits *every* character of the source as a token, including
    whitespace and comments as trivia tokens, so concatenating all token
    texts reproduces the source byte for byte.  The parser is hand-written
    recursive descent + precedence climbing (the GitHub evidence in section
    3.4 found hand-written parsers in 21 of 25 deep-read implementations),
    with ERROR-node recovery at item/statement boundaries: any input
    terminates with a tree and diagnostics instead of failing.

    On top of the token stream the parser records the token range of every
    item/expression node it builds, and a green tree (section 5.3.1) is
    assembled from those ranges.  Green nodes are position-independent:
    [width] is the sum of child widths, and [validate_cst] checks the two
    invariants of section 5.3.4 (width consistency and losslessness). *)

open X_base

(** {1 Tokens} *)

type token_kind =
  | T_ident
  | T_keyword of string
  | T_int
  | T_float
  | T_string
  | T_char
  | T_punct of string
  | T_trivia (** whitespace / comments: kept for losslessness *)
  | T_eof

type token = { kind : token_kind; text : string; span : span }

let token_width (t : token) : int = String.length t.text

let is_trivia (t : token) : bool =
  match t.kind with T_trivia | T_eof -> true | _ -> false

let keywords =
  [
    "let"; "mutable"; "const"; "function"; "return"; "break"; "continue"; "if"; "else"; "when";
    "is"; "match"; "while"; "for"; "in"; "each"; "import"; "export"; "enum";
    "record"; "class"; "trait"; "impl"; "extern"; "external"; "module";
    "newtype"; "effect"; "mut";
    "given"; "needs"; "requires"; "await"; "atomic"; "can"; "async";
    "as"; "and"; "or"; "not"; "true"; "false"; "unsafe"; "where"; "sort";
    "by"; "with"; "handler"; "resume"; "perform"; "spawn"; "together";
    "race"; "forall"; "exists";
  ]

let is_keyword (s : string) : bool = List.mem s keywords

let type_names =
  [
    "integer"; "float"; "boolean"; "string"; "character"; "unit"; "void";
    "int"; "bool"; "never"; "dynamic"; "any";
  ]

let is_type_name (s : string) : bool = List.mem s type_names

let multi_puncts =
  [
    "|>"; "->"; "=>"; "=="; "!="; "<="; ">="; "&&"; "||"; "+="; "-="; "*=";
    "/="; "%="; "..="; ".."; "?."; "??"; "++"; "::"; "...";
  ]

(** Tokenise [src] for file [file].  Every byte lands in exactly one token.
    Lexical problems are diagnostics, never exceptions. *)
let tokenize (file : file_id) (src : string) :
    token list * diagnostic list =
  let n = String.length src in
  let diags = ref [] in
  let toks = ref [] in
  let push kind i j =
    if j > i then
      toks :=
        { kind; text = String.sub src i (j - i);
          span = { file; start = i; end_ = j } }
        :: !toks
  in
  let is_ident_start c =
    (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || c = '_'
  in
  let is_ident_char c = is_ident_start c || (c >= '0' && c <= '9') in
  let is_digit c = c >= '0' && c <= '9' in
  let i = ref 0 in
  while !i < n do
    let c = src.[!i] in
    if c = ' ' || c = '\t' || c = '\r' || c = '\n' then begin
      let j = ref !i in
      while !j < n
        && (let d = src.[!j] in d = ' ' || d = '\t' || d = '\r' || d = '\n')
      do
        incr j
      done;
      push T_trivia !i !j;
      i := !j
    end else if c = '/' && !i + 1 < n && src.[!i + 1] = '/' then begin
      let j = ref !i in
      while !j < n && src.[!j] <> '\n' do
        incr j
      done;
      push T_trivia !i !j;
      i := !j
    end else if c = '/' && !i + 1 < n && src.[!i + 1] = '*' then begin
      let j = ref (!i + 2) in
      let closed = ref false in
      while !j + 1 < n && not !closed do
        if src.[!j] = '*' && src.[!j + 1] = '/' then closed := true
        else incr j
      done;
      let stop = if !closed then !j + 2 else n in
      if not !closed then
        diags :=
          error_diag ~code:"E0009" ~message:"unterminated block comment"
            ~span:{ file; start = !i; end_ = stop } ()
          :: !diags;
      push T_trivia !i stop;
      i := stop
    end else if is_ident_start c then begin
      let j = ref !i in
      while !j < n && is_ident_char src.[!j] do
        incr j
      done;
      let word = String.sub src !i (!j - !i) in
      push (if is_keyword word then T_keyword word else T_ident) !i !j;
      i := !j
    end else if is_digit c then begin
      let j = ref !i in
      while !j < n && (is_digit src.[!j] || src.[!j] = '_') do
        incr j
      done;
      let is_float =
        ref
          (!j + 1 < n && src.[!j] = '.' && is_digit src.[!j + 1]
           && src.[!j + 1] <> '.')
      in
      if !is_float then begin
        incr j;
        while !j < n && is_digit src.[!j] do
          incr j
        done
      end;
      push (if !is_float then T_float else T_int) !i !j;
      i := !j
    end else if c = '"' then begin
      let j = ref (!i + 1) in
      let closed = ref false in
      while !j < n && not !closed do
        match src.[!j] with
        | '\\' -> j := !j + 2
        | '"' -> closed := true
        | _ -> incr j
      done;
      let stop = if !closed then !j + 1 else !j in
      if not !closed then
        diags :=
          error_diag ~code:"E0008" ~message:"unterminated string literal"
            ~span:{ file; start = !i; end_ = stop } ()
          :: !diags;
      push T_string !i stop;
      i := stop
    end else if c = '\'' then begin
      let j = ref (!i + 1) in
      while !j < n && src.[!j] <> '\'' && src.[!j] <> '\n' do
        if src.[!j] = '\\' then j := !j + 2 else incr j
      done;
      let stop = if !j < n && src.[!j] = '\'' then !j + 1 else !j in
      push T_char !i stop;
      i := stop
    end else begin
      let matched =
        ref None
      in
      List.iter
        (fun p ->
          let len = String.length p in
          if !i + len <= n && String.sub src !i len = p then
            match !matched with
            | Some q when String.length q >= len -> ()
            | _ -> matched := Some p)
        multi_puncts;
      (match !matched with
       | Some p ->
           push (T_punct p) !i (!i + String.length p);
           i := !i + String.length p
       | None ->
           push (T_punct (String.make 1 c)) !i (!i + 1);
           incr i)
    end
  done;
  toks :=
    { kind = T_eof; text = ""; span = { file; start = n; end_ = n } } :: !toks;
  (List.rev !toks, List.rev !diags)

let tokenize_no_diag (file : file_id) (src : string) : token list =
  fst (tokenize file src)

(** Decode a raw string token (including quotes) to its content.  Escape
    sequences are decoded; [$ident] interpolation markers are left in
    place for the interpreter to expand (they need the environment). *)
let decode_string_token (raw : string) : string =
  let n = String.length raw in
  let inner =
    if n >= 2 && raw.[0] = '"' && raw.[n - 1] = '"' then
      String.sub raw 1 (n - 2)
    else raw
  in
  let b = Buffer.create (String.length inner) in
  let i = ref 0 in
  while !i < String.length inner do
    let c = inner.[!i] in
    if c = '\\' && !i + 1 < String.length inner then begin
      (match inner.[!i + 1] with
       | 'n' -> Buffer.add_char b '\n'
       | 't' -> Buffer.add_char b '\t'
       | 'r' -> Buffer.add_char b '\r'
       | '\\' -> Buffer.add_char b '\\'
       | '"' -> Buffer.add_char b '"'
       | '\'' -> Buffer.add_char b '\''
       | '0' -> Buffer.add_char b '\000'
       | other ->
           Buffer.add_char b '\\';
           Buffer.add_char b other);
      i := !i + 2
    end else begin
      Buffer.add_char b c;
      incr i
    end
  done;
  Buffer.contents b

let decode_char_token (raw : string) : char =
  let s = decode_string_token ("\"" ^ String.sub raw 1 (String.length raw - 2) ^ "\"") in
  if String.length s > 0 then s.[0] else '\000'

(** {1 AST (the facade over the CST, section 5.3)} *)

type lit =
  | L_int of int
  | L_float of float
  | L_string of string
  | L_char of char
  | L_bool of bool
  | L_unit

type type_kind =
  | Ty_name of string list * type_expr list
  | Ty_fn of type_expr list * type_expr
  | Ty_tuple of type_expr list
  | Ty_ref of type_expr * bool (* mutable *)

and type_expr = { ty_kind : type_kind; ty_span : span }

type pattern_kind =
  | P_wild
  | P_var of string
  | P_lit of lit
  | P_ctor of string * pattern list
  | P_tuple of pattern list
  | P_list of pattern list
  | P_or of pattern list

and pattern = { pat : pattern_kind; pspan : span }

type arm = { arm_pat : pattern; arm_guard : expr option; arm_expr : expr }

and expr_kind =
  | E_lit of lit
  | E_var of string
  | E_list of expr list
  | E_tuple of expr list
  | E_record of string * (string * expr) list
  | E_call of expr * expr list
  | E_field of expr * string
  | E_index of expr * expr
  | E_binop of string * expr * expr
  | E_unop of string * expr
  | E_let of {
      mutable_ : bool;
      name : string;
      ty : type_expr option;
      init : expr option;
    }
  | E_assign of expr * expr
  | E_assign_op of string * expr * expr
  | E_block of expr list
  | E_if of expr * expr * expr option
  | E_when of expr * arm list
  | E_match of expr * arm list
  | E_while of expr * expr
  | E_for of string * expr * expr
  | E_lambda of (string * type_expr option) list * type_expr option * expr
  | E_range of expr * expr * bool (* inclusive *)
  | E_try of expr
  | E_cast of expr * type_expr
  | E_needs of string * expr list (* effect path, arguments *)
  | E_given of string * expr
  | E_return of expr option
  | E_break of string option  (** optional loop label *)
  | E_continue of string option
  | E_error of string

and expr = { ekind : expr_kind; espan : span }

type function_decl = {
  fn_name : string;
  fn_type_params : string list;
  fn_params : (string * type_expr option) list;
  fn_ret : type_expr option;
  fn_effects : string list;
  fn_body : expr;
  fn_exported : bool;
  fn_extern : bool;
  fn_lang : string option; (** external tag: Some "c" / Some "rt" *)
}

type let_item_decl = {
  li_name : string;
  li_mutable : bool;
  li_ty : type_expr option;
  li_init : expr option;
  li_exported : bool;
}

type enum_decl = {
  en_name : string;
  en_type_params : string list;
  en_variants : (string * type_expr list) list;
  en_exported : bool;
}

type record_decl = {
  rd_name : string;
  rd_type_params : string list;
  rd_fields : (string * type_expr * bool) list;
  rd_exported : bool;
  rd_extern : bool;
}

type item_kind =
  | I_function of function_decl
  | I_extern_function of function_decl
  | I_let of let_item_decl
  | I_import of string
  | I_enum of enum_decl
  | I_record of record_decl
  | I_typealias of string * string list * type_expr
  | I_effect of string * string list
  | I_other of string
  | I_stmt of expr

type item = { ikind : item_kind; ispan : span }

(** {1 Green / red CST (section 5.3.1)} *)

type green_child =
  | G_node of green_node
  | G_token of token

and green_node = {
  gkind : string;
  gwidth : int;
  gchildren : green_child list;
}

let rec green_width (c : green_child) : int =
  match c with
  | G_token t -> token_width t
  | G_node n -> n.gwidth

let make_green (kind : string) (children : green_child list) : green_node =
  { gkind = kind;
    gwidth = List.fold_left (fun a c -> a + green_width c) 0 children;
    gchildren = children }

let cst_to_string (root : green_node) : string =
  let b = Buffer.create root.gwidth in
  let rec emit_node n =
    List.iter
      (fun c ->
        match c with
        | G_token t -> Buffer.add_string b t.text
        | G_node sub -> emit_node sub)
      n.gchildren
  in
  emit_node root;
  Buffer.contents b

type cst_error = Width_mismatch of string | Lossless_mismatch

let rec validate_node (n : green_node) : (unit, cst_error) result =
  let sum = List.fold_left (fun a c -> a + green_width c) 0 n.gchildren in
  if sum <> n.gwidth then Error (Width_mismatch n.gkind)
  else
    let rec check = function
      | [] -> Ok ()
      | G_token _ :: rest -> check rest
      | G_node sub :: rest -> (
          match validate_node sub with
          | Ok () -> check rest
          | Error _ as e -> e)
    in
    check n.gchildren

(** The section 5.3.4 invariants: widths agree and the tree replays the
    source byte for byte. *)
let validate_cst (root : green_node) (source : string) :
    (unit, cst_error) result =
  match validate_node root with
  | Error _ as e -> e
  | Ok () ->
      if cst_to_string root = source then Ok () else Error Lossless_mismatch

(** Top-level green children (the items), used by incremental reparse. *)
let item_nodes (root : green_node) : green_node list =
  List.filter_map
    (fun c -> match c with G_node n -> Some n | G_token _ -> None)
    root.gchildren

(** {1 Parser: recursive descent + precedence climbing, with recovery} *)

exception Depth_exceeded

type parser = {
  file : file_id;
  src : string;
  src_len : int;
  sig_toks : token array;
  eof_token : token;
  mutable pos : int;
  diags : diagnostic list ref;
  nodes : (string * int * int) list ref; (** (kind, start_byte, end_byte) *)
  depth : int ref;
}

let cur (p : parser) : token =
  if p.pos < Array.length p.sig_toks then p.sig_toks.(p.pos) else p.eof_token

let peek_at (p : parser) (off : int) : token =
  let i = p.pos + off in
  if i < Array.length p.sig_toks then p.sig_toks.(i) else p.eof_token

let at_eof (p : parser) : bool =
  match (cur p).kind with T_eof -> true | _ -> false

let advance (p : parser) : token =
  let t = cur p in
  if p.pos < Array.length p.sig_toks then p.pos <- p.pos + 1;
  t

let is_punct_at (p : parser) (off : int) (s : string) : bool =
  match (peek_at p off).kind with T_punct q -> q = s | _ -> false

let is_kw_at (p : parser) (off : int) (s : string) : bool =
  match (peek_at p off).kind with T_keyword q -> q = s | _ -> false

let is_punct (p : parser) (s : string) : bool = is_punct_at p 0 s
let is_kw (p : parser) (s : string) : bool = is_kw_at p 0 s

let eat_punct (p : parser) (s : string) : bool =
  if is_punct p s then (ignore (advance p); true) else false

let eat_kw (p : parser) (s : string) : bool =
  if is_kw p s then (ignore (advance p); true) else false

let describe_token (t : token) : string =
  match t.kind with
  | T_eof -> "end of file"
  | _ -> "'" ^ t.text ^ "'"

let add_diag (p : parser) (code : string) (msg : string) (span : span) : unit =
  p.diags := error_diag ~code ~message:msg ~span () :: !(p.diags)

let expect_punct (p : parser) (s : string) : bool =
  if eat_punct p s then true
  else (
    add_diag p "E0001"
      (Printf.sprintf "expected '%s' but found %s" s
         (describe_token (cur p)))
      (cur p).span;
    false)

let expect_kw (p : parser) (s : string) : bool =
  if eat_kw p s then true
  else (
    add_diag p "E0001"
      (Printf.sprintf "expected '%s' but found %s" s
         (describe_token (cur p)))
      (cur p).span;
    false)

let expect_ident (p : parser) : string =
  match (cur p).kind with
  | T_ident -> (advance p).text
  | T_keyword w -> (advance p).text |> ignore; w
  | _ ->
      add_diag p "E0002"
        (Printf.sprintf "expected identifier but found %s"
           (describe_token (cur p)))
        (cur p).span;
      ""

let span_since (p : parser) (start : int) : span =
  let end_ =
    if p.pos = 0 then start
    else if p.pos - 1 < Array.length p.sig_toks then
      p.sig_toks.(p.pos - 1).span.end_
    else start
  in
  { file = p.file; start; end_ = max end_ start }

let register_node (p : parser) (kind : string) (s : span) : unit =
  if s.end_ > s.start then
    let entry = (kind, s.start, s.end_) in
    if not (List.mem entry !(p.nodes)) then p.nodes := entry :: !(p.nodes)

let with_depth (p : parser) (f : unit -> 'a) : 'a =
  incr p.depth;
  if !(p.depth) > 400 then (
    decr p.depth;
    raise Depth_exceeded);
  let r = try f () with exn -> decr p.depth; raise exn in
  decr p.depth;
  r

let lit_of_token (t : token) : lit option =
  match t.kind with
  | T_int ->
      Some
        (L_int
           (match int_of_string_opt (String.map (fun c -> if c = '_' then '0' else c) t.text) with
            | Some v -> v
            | None -> 0))
  | T_float -> (
      match float_of_string_opt t.text with
      | Some v -> Some (L_float v)
      | None -> Some (L_float 0.0))
  | T_string -> Some (L_string (decode_string_token t.text))
  | T_char ->
      if String.length t.text >= 3 then Some (L_char (decode_char_token t.text))
      else Some (L_char '\000')
  | T_keyword "true" -> Some (L_bool true)
  | T_keyword "false" -> Some (L_bool false)
  | _ -> if t.text = "true" then Some (L_bool true) else if t.text = "false" then Some (L_bool false) else None

let rec parse_type (p : parser) : type_expr =
  let s0 = (cur p).span.start in
  (* `[T]` — list type (stdlib spelling; List<T> also accepted) *)
  if is_punct p "[" then begin
    ignore (advance p);
    let inner = parse_type p in
    ignore (expect_punct p "]");
    { ty_kind = Ty_name ([ "list" ], [ inner ]); ty_span = span_since p s0 }
  end
  (* `*T` / `**T` — raw C pointer types (stdlib FFI declarations) *)
  else if is_punct p "*" then begin
    ignore (advance p);
    let mut_ = eat_kw p "mut" in
    let inner = parse_type p in
    { ty_kind = Ty_ref (inner, mut_); ty_span = span_since p s0 }
  end
  else if is_punct p "(" then begin
    ignore (advance p);
    if eat_punct p ")" then
      { ty_kind = Ty_name ([ "unit" ], []); ty_span = span_since p s0 }
    else begin
      let types = ref [] in
      let rec loop () =
        types := parse_type p :: !types;
        if eat_punct p "," then loop ()
      in
      loop ();
      ignore (expect_punct p ")");
      let types = List.rev !types in
      if eat_punct p "->" then begin
        let ret = parse_type p in
        { ty_kind = Ty_fn (types, ret); ty_span = span_since p s0 }
      end else if List.length types = 1 then List.hd types
      else { ty_kind = Ty_tuple types; ty_span = span_since p s0 }
    end
  end else if is_punct p "&" then begin
    ignore (advance p);
    let mut_ = eat_kw p "mutable" || eat_kw p "mut" in
    let inner = parse_type p in
    { ty_kind = Ty_ref (inner, mut_); ty_span = span_since p s0 }
  end else
    match (cur p).kind with
    | T_ident | T_keyword _ ->
        (* Multi-word integer types from SPEC 2.1.9: `signed 32-bit integer`,
           `unsigned 64-bit integer` (and `32-bit float`, `16-bit float`). *)
        let first = (advance p).text in
        let first =
          if first = "signed" || first = "unsigned" then begin
            let bits =
              match (cur p).kind with
              | T_int -> (advance p).text
              | T_ident when String.length (cur p).text > 0
                             && (cur p).text.[0] >= '0'
                             && (cur p).text.[0] <= '9' -> (advance p).text
              | _ -> ""
            in
            if bits = "" then first
            else begin
              (* optional '-', then 'bit', then 'integer' *)
              if is_punct p "-" then ignore (advance p);
              if (match (cur p).kind with
                  | T_ident -> (cur p).text = "bit"
                  | _ -> false)
              then ignore (advance p);
              if (match (cur p).kind with
                  | T_ident -> (cur p).text = "integer"
                  | T_keyword "integer" -> true
                  | _ -> false)
              then ignore (advance p);
              "integer"
            end
          end
          else if String.length first > 1 && first.[String.length first - 1] = '-'
                  && (match (cur p).kind with
                      | T_ident -> (cur p).text = "bit"
                      | _ -> false) then begin
            ignore (advance p);
            let base = String.sub first 0 (String.length first - 1) in
            if (match (cur p).kind with
                | T_ident -> (cur p).text = "float" || (cur p).text = "integer"
                | _ -> false)
            then ignore (advance p);
            base ^ "-bit " ^ (if base = "" then "integer" else "float")
          end
          else first
        in
        let comps = ref [ first ] in
        while is_punct p "." && (match (peek_at p 1).kind with T_ident | T_keyword _ -> true | _ -> false) do
          ignore (advance p);
          comps := (advance p).text :: !comps
        done;
        let comps = List.rev !comps in
        let args =
          if eat_punct p "<" then begin
            let args = ref [] in
            let rec loop () =
              args := parse_type p :: !args;
              if eat_punct p "," then loop ()
            in
            loop ();
            ignore (expect_punct p ">");
            List.rev !args
          end else []
        in
        { ty_kind = Ty_name (comps, args); ty_span = span_since p s0 }
    | _ ->
        add_diag p "E0003"
          (Printf.sprintf "expected a type but found %s" (describe_token (cur p)))
          (cur p).span;
        if not (is_punct p "," || is_punct p ")" || is_punct p ">" || is_punct p "{") then ignore (advance p);
        { ty_kind = Ty_name ([ "<error>" ], []); ty_span = span_since p s0 }

let rec parse_pattern (p : parser) : pattern =
  let s0 = (cur p).span.start in
  let first = parse_pattern_atom p s0 in
  let rec more acc =
    if is_punct p "|" then begin
      ignore (advance p);
      more (parse_pattern_atom p s0 :: acc)
    end else List.rev acc
  in
  let pats = more [ first ] in
  if List.length pats = 1 then first
  else { pat = P_or pats; pspan = span_since p s0 }

and parse_pattern_atom (p : parser) (s0 : int) : pattern =
  let lit_pat kind = { pat = kind; pspan = span_since p s0 } in
  match lit_of_token (cur p) with
  | Some lit ->
      ignore (advance p);
      lit_pat (P_lit lit)
  | None ->
      if is_punct p "-" && (match (peek_at p 1).kind with T_int | T_float -> true | _ -> false) then begin
        ignore (advance p);
        (match lit_of_token (cur p) with
         | Some (L_int v) -> ignore (advance p); lit_pat (P_lit (L_int (- v)))
         | Some (L_float v) -> ignore (advance p); lit_pat (P_lit (L_float (-. v)))
         | _ -> lit_pat P_wild)
      end else if is_punct p "[" then begin
        ignore (advance p);
        let pats = ref [] in
        while not (is_punct p "]") && not (at_eof p) do
          pats := parse_pattern p :: !pats;
          ignore (eat_punct p ",")
        done;
        ignore (expect_punct p "]");
        lit_pat (P_list (List.rev !pats))
      end else if is_punct p "(" then begin
        ignore (advance p);
        if eat_punct p ")" then lit_pat (P_tuple [])
        else begin
          let pats = ref [] in
          let rec loop () =
            pats := parse_pattern p :: !pats;
            if eat_punct p "," then loop ()
          in
          loop ();
          ignore (expect_punct p ")");
          let pats = List.rev !pats in
          if List.length pats = 1 then { (List.hd pats) with pspan = span_since p s0 }
          else lit_pat (P_tuple pats)
        end
      end else
        match (cur p).kind with
        | T_ident ->
            let name = (advance p).text in
            if name = "_" then lit_pat P_wild
            else begin
              let comps = ref [ name ] in
              while is_punct p "." && (match (peek_at p 1).kind with T_ident -> true | _ -> false) do
                ignore (advance p);
                comps := (advance p).text :: !comps
              done;
              let path = String.concat "." (List.rev !comps) in
              if is_punct p "(" then begin
                ignore (advance p);
                let args = ref [] in
                let rec loop () =
                  if not (is_punct p ")") then begin
                    args := parse_pattern p :: !args;
                    if eat_punct p "," then loop ()
                  end
                in
                loop ();
                ignore (expect_punct p ")");
                lit_pat (P_ctor (path, List.rev !args))
              end else if is_punct p "{" then begin
                ignore (advance p);
                let fields = ref [] in
                while not (is_punct p "}") && not (at_eof p) do
                  ignore (expect_ident p);
                  ignore (expect_punct p ":");
                  fields := parse_pattern p :: !fields;
                  ignore (eat_punct p ",")
                done;
                ignore (expect_punct p "}");
                lit_pat (P_ctor (path, List.rev !fields))
              end else if name.[0] >= 'A' && name.[0] <= 'Z' then
                lit_pat (P_ctor (path, []))
              else if List.length !comps > 1 then lit_pat (P_ctor (path, []))
              else lit_pat (P_var name)
            end
        | _ ->
            add_diag p "E0004"
              (Printf.sprintf "expected a pattern but found %s" (describe_token (cur p)))
              (cur p).span;
            if not (at_eof p) then ignore (advance p);
            lit_pat P_wild

let rec parse_params (p : parser) : (string * type_expr option) list =
  ignore (expect_punct p "(");
  let params = ref [] in
  let rec loop () =
    if is_punct p ")" || at_eof p then ()
    else begin
      let before = p.pos in
      let name =
        match (cur p).kind with T_ident -> (advance p).text | _ -> ""
      in
      let ty =
        if eat_punct p ":" then Some (parse_type p)
        else if name <> "" && (is_type_name name || (name.[0] >= 'A' && name.[0] <= 'Z')) && (is_punct p "," || is_punct p ")") then
          Some { ty_kind = Ty_name ([ name ], []); ty_span = (cur p).span }
        else None
      in
      if eat_punct p "=" then ignore (parse_expr p);
      params := (name, ty) :: !params;
      if p.pos = before then ignore (advance p);
      if eat_punct p "," then loop ()
    end
  in
  loop ();
  ignore (expect_punct p ")");
  List.rev !params

and parse_expr (p : parser) : expr = parse_binop p 0

and parse_binop (p : parser) (min_prec : int) : expr =
  let lhs = ref (parse_unary p) in
  let prec () : (int * string * bool) option =
    match (cur p).kind with
    | T_punct op ->
        let tbl =
          [ ("|>", (1, "|>", false)); ("??", (2, "??", false));
            ("||", (3, "||", false)); ("&&", (4, "&&", false));
            ("==", (5, "==", false)); ("!=", (5, "!=", false));
            ("<", (6, "<", false)); ("<=", (6, "<=", false));
            (">", (6, ">", false)); (">=", (6, ">=", false));
            ("..", (7, "..", true)); ("..=", (7, "..=", true));
            ("+", (8, "+", false)); ("++", (8, "++", false));
            ("-", (8, "-", false)); ("*", (9, "*", false));
            ("/", (9, "/", false)); ("%", (9, "%", false)) ]
        in
        (try Some (List.assoc op tbl) with Not_found -> None)
    | T_keyword "and" -> Some (4, "&&", false)
    | T_keyword "or" -> Some (3, "||", false)
    | T_keyword "eq" -> Some (5, "==", false)
    | T_keyword "ne" -> Some (5, "!=", false)
    | _ -> None
  in
  let rec loop () =
    match prec () with
    | Some (pr, op, is_range) when pr >= min_prec ->
        ignore (advance p);
        let rhs = parse_binop p (pr + 1) in
        let span = span_union (!lhs).espan rhs.espan in
        lhs :=
          if is_range then
            { ekind = E_range (!lhs, rhs, op = "..="); espan = span }
          else
            { ekind = E_binop (op, !lhs, rhs); espan = span };
        register_node p (if is_range then "ExprRange" else "ExprBinary") span;
        loop ()
    | _ -> ()
  in
  loop ();
  !lhs

and parse_unary (p : parser) : expr =
  let s0 = (cur p).span.start in
  let op =
    match (cur p).kind with
    | T_punct "-" -> Some "-"
    | T_punct "!" -> Some "!"
    | T_punct "~" -> Some "~"
    | T_keyword "not" -> Some "!"
    | T_keyword "await" -> Some "await"
    | _ -> None
  in
  match op with
  | Some o ->
      ignore (advance p);
      let operand = parse_unary p in
      { ekind = E_unop (o, operand); espan = span_union { file = p.file; start = s0; end_ = s0 } operand.espan }
  | None -> parse_postfix p (parse_primary p)

and parse_primary (p : parser) : expr =
  let t = cur p in
  let s0 = t.span.start in
  let mk kind span = { ekind = kind; espan = span } in
  match lit_of_token t with
  | Some lit ->
      ignore (advance p);
      mk (E_lit lit) t.span
  | None ->
      if is_kw p "if" then parse_if p
      else if is_kw p "when" then parse_match_expr p false
      else if is_kw p "match" then parse_match_expr p true
      else if is_kw p "while" then begin
        ignore (advance p);
        let cond = parse_expr p in
        let body = parse_block_or_expr p in
        let span = span_since p s0 in
        register_node p "ExprWhile" span;
        mk (E_while (cond, body)) span
      end else if is_kw p "for" then begin
        ignore (advance p);
        ignore (eat_kw p "each");
        let name = expect_ident p in
        ignore (expect_kw p "in");
        let iter = parse_expr p in
        let body = parse_block_or_expr p in
        let span = span_since p s0 in
        register_node p "ExprFor" span;
        mk (E_for (name, iter, body)) span
      end else if is_kw p "function" then begin
        let _, e = parse_function_expr p in
        e
      end else if is_kw p "needs" then begin
        ignore (advance p);
        let e = parse_unary p in
        let path, args =
          match e.ekind with
          | E_call (callee, args) -> (dotted_name callee, args)
          | _ -> ("", [ e ])
        in
        let span = span_union { file = p.file; start = s0; end_ = s0 } e.espan in
        register_node p "ExprNeeds" span;
        mk (E_needs (path, args)) span
      end else if is_kw p "given" then begin
        ignore (advance p);
        let comps = ref [ expect_ident p ] in
        while is_punct p "." && (match (peek_at p 1).kind with T_ident -> true | _ -> false) do
          ignore (advance p);
          comps := (advance p).text :: !comps
        done;
        let path = String.concat "." (List.rev !comps) in
        let body = parse_block_or_expr p in
        let span = span_since p s0 in
        register_node p "ExprGiven" span;
        mk (E_given (path, body)) span
      end else if is_kw p "return" then begin
        ignore (advance p);
        let arg =
          if is_punct p "}" || is_punct p ";" || at_eof p then None
          else Some (parse_expr p)
        in
        mk (E_return arg) (span_since p s0)
      end else if is_kw p "break" then begin
        ignore (advance p);
        let label = parse_jump_label p in
        mk (E_break label) (span_since p s0)
      end else if is_kw p "continue" then begin
        ignore (advance p);
        let label = parse_jump_label p in
        mk (E_continue label) (span_since p s0)
      end else if is_kw p "atomic" || is_kw p "unsafe" then begin
        ignore (advance p);
        parse_block_or_expr p
      end else if is_punct p "(" then
        with_depth p (fun () ->
          ignore (advance p);
          if eat_punct p ")" then mk (E_lit L_unit) t.span
          else begin
            let first = parse_expr p in
            if eat_punct p "," then begin
              let elems = ref [ first ] in
              let rec loop () =
                if not (is_punct p ")") && not (at_eof p) then begin
                  elems := parse_expr p :: !elems;
                  if eat_punct p "," then loop ()
                end
              in
              loop ();
              ignore (expect_punct p ")");
              let span = span_since p s0 in
              register_node p "ExprTuple" span;
              mk (E_tuple (List.rev !elems)) span
            end else begin
              ignore (expect_punct p ")");
              first
            end
          end)
      else if is_punct p "[" then
        with_depth p (fun () ->
          ignore (advance p);
          let elems = ref [] in
          let rec loop () =
            if not (is_punct p "]") && not (at_eof p) then begin
              elems := parse_expr p :: !elems;
              if eat_punct p "," then loop ()
            end
          in
          loop ();
          ignore (expect_punct p "]");
          let span = span_since p s0 in
          register_node p "ExprList" span;
          mk (E_list (List.rev !elems)) span)
      else if is_punct p "{" then parse_block p
      else
        match t.kind with
        | T_ident ->
            ignore (advance p);
            mk (E_var t.text) t.span
        | T_eof ->
            add_diag p "E0005" "unexpected end of file" t.span;
            mk (E_error "unexpected end of file") t.span
        | _ ->
            add_diag p "E0006"
              (Printf.sprintf "unexpected token %s" (describe_token t)) t.span;
            ignore (advance p);
            mk (E_error t.text) t.span

and dotted_name (e : expr) : string =
  match e.ekind with
  | E_var n -> n
  | E_field (base, f) ->
      let b = dotted_name base in
      if b = "" then f else b ^ "." ^ f
  | _ -> ""

and parse_postfix (p : parser) (e0 : expr) : expr =
  let e = ref e0 in
  let rec loop () =
    if is_punct p "." || is_punct p "?." then begin
      ignore (advance p);
      let field =
        match (cur p).kind with
        | T_ident | T_keyword _ -> (advance p).text
        | _ ->
            add_diag p "E0007" "expected a field name" (cur p).span;
            ""
      in
      let span = span_union (!e).espan (cur p).span in
      e := { ekind = E_field (!e, field); espan = span };
      loop ()
    end else if is_punct p "(" then begin
      ignore (advance p);
      let args = ref [] in
      let rec arg_loop () =
        if not (is_punct p ")") && not (at_eof p) then begin
          (* named argument: ident ':' expr -- the name is discarded *)
          if (match (cur p).kind with T_ident -> true | _ -> false)
             && is_punct_at p 1 ":"
          then begin
            ignore (advance p);
            ignore (advance p)
          end;
          args := parse_expr p :: !args;
          if eat_punct p "," then arg_loop ()
        end
      in
      arg_loop ();
      ignore (expect_punct p ")");
      let span = span_since p (!e).espan.start in
      register_node p "ExprCall" span;
      e := { ekind = E_call (!e, List.rev !args); espan = span };
      loop ()
    end else if is_punct p "[" then begin
      ignore (advance p);
      let idx = parse_expr p in
      ignore (expect_punct p "]");
      let span = span_since p (!e).espan.start in
      e := { ekind = E_index (!e, idx); espan = span };
      loop ()
    end else if is_punct p "?" then begin
      ignore (advance p);
      let span = span_since p (!e).espan.start in
      e := { ekind = E_try !e; espan = span };
      loop ()
    end else if is_kw p "as" then begin
      ignore (advance p);
      let ty = parse_type p in
      let span = span_since p (!e).espan.start in
      e := { ekind = E_cast (!e, ty); espan = span };
      loop ()
    end else if is_punct p "{"
      && (match (!e).ekind with E_var _ -> true | _ -> false)
      && (match (peek_at p 1).kind with T_ident -> true | _ -> false)
      && is_punct_at p 2 ":"
    then begin
      (* record construction: Name { field: expr, ... } *)
      let type_name = dotted_name !e in
      ignore (advance p);
      let fields = ref [] in
      let rec loop_fields () =
        if not (is_punct p "}") && not (at_eof p) then begin
          let fname = expect_ident p in
          ignore (expect_punct p ":");
          let value = parse_expr p in
          fields := (fname, value) :: !fields;
          if eat_punct p "," then loop_fields ()
        end
      in
      loop_fields ();
      ignore (expect_punct p "}");
      let span = span_since p (!e).espan.start in
      register_node p "ExprRecord" span;
      e := { ekind = E_record (type_name, List.rev !fields); espan = span };
      loop ()
    end else ()
  in
  loop ();
  !e

and parse_if (p : parser) : expr =
  let s0 = (cur p).span.start in
  ignore (advance p); (* if *)
  let cond = parse_expr p in
  let then_e = parse_block_or_expr p in
  let else_e =
    if eat_kw p "else" then
      if is_kw p "if" then Some (parse_if p)
      else Some (parse_block_or_expr p)
    else None
  in
  let span = span_since p s0 in
  register_node p "ExprIf" span;
  { ekind = E_if (cond, then_e, else_e); espan = span }

and parse_arms (p : parser) : arm list =
  let arms = ref [] in
  let rec loop () =
    if not (is_punct p "}") && not (at_eof p) then begin
      let pat = parse_pattern p in
      let guard =
        if eat_kw p "if" then Some (parse_expr p) else None
      in
      if not (eat_punct p "=>" || eat_punct p ":" || eat_kw p "then") then
        add_diag p "E0010" "expected '=>' after match arm pattern" (cur p).span;
      let body = parse_block_or_expr p in
      arms := { arm_pat = pat; arm_guard = guard; arm_expr = body } :: !arms;
      ignore (eat_punct p ",");
      loop ()
    end
  in
  loop ();
  List.rev !arms

and parse_match_expr (p : parser) (is_match : bool) : expr =
  let s0 = (cur p).span.start in
  ignore (advance p); (* when / match *)
  let scrut = parse_expr p in
  let kind_name = if is_match then "ExprMatch" else "ExprWhen" in
  if eat_kw p "is" then begin
    if is_punct p "{" then begin
      ignore (advance p);
      let arms = parse_arms p in
      ignore (expect_punct p "}");
      let span = span_since p s0 in
      register_node p kind_name span;
      { ekind = (if is_match then E_match (scrut, arms) else E_when (scrut, arms));
        espan = span }
    end else begin
      let pat = parse_pattern p in
      ignore (eat_kw p "then");
      let body = parse_expr p in
      let span = span_since p s0 in
      register_node p kind_name span;
      let arm = { arm_pat = pat; arm_guard = None; arm_expr = body } in
      { ekind = (if is_match then E_match (scrut, [ arm ]) else E_when (scrut, [ arm ]));
        espan = span }
    end
  end else if is_punct p "{" && not is_match then begin
    (* when <cond> { ... } else { ... } -- desugars to if *)
    let then_e = parse_block p in
    let else_e =
      if eat_kw p "else" then
        if is_kw p "if" then Some (parse_if p)
        else Some (parse_block_or_expr p)
      else None
    in
    let span = span_since p s0 in
    register_node p "ExprIf" span;
    { ekind = E_if (scrut, then_e, else_e); espan = span }
  end else if is_punct p "{" && is_match then begin
    ignore (advance p);
    let arms = parse_arms p in
    ignore (expect_punct p "}");
    let span = span_since p s0 in
    register_node p kind_name span;
    { ekind = E_match (scrut, arms); espan = span }
  end else if eat_kw p "then" then begin
    let body = parse_expr p in
    let span = span_since p s0 in
    { ekind = E_if (scrut, body, None); espan = span }
  end else begin
    add_diag p "E0011" "expected 'is' or a block after 'when'/'match'" (cur p).span;
    let span = span_since p s0 in
    { ekind = E_error "match without arms"; espan = span }
  end

and parse_block_or_expr (p : parser) : expr =
  if is_punct p "{" then parse_block p else parse_expr p

and parse_block (p : parser) : expr =
  with_depth p (fun () ->
    let s0 = (cur p).span.start in
    ignore (expect_punct p "{");
    let stmts = ref [] in
    let rec loop () =
      if not (is_punct p "}") && not (at_eof p) then begin
        let before = p.pos in
        (try stmts := parse_stmt p :: !stmts
         with Depth_exceeded ->
           add_diag p "E0012" "expression nested too deeply" (cur p).span;
           if p.pos = before then ignore (advance p));
        ignore (eat_punct p ";");
        if p.pos = before then ignore (advance p);
        loop ()
      end
    in
    loop ();
    ignore (expect_punct p "}");
    let span = span_since p s0 in
    register_node p "Block" span;
    { ekind = E_block (List.rev !stmts); espan = span })

and parse_let_expr (p : parser) : expr =
  let s0 = (cur p).span.start in
  let is_const = is_kw p "const" in
  ignore (advance p); (* let / const *)
  let mutable_ = eat_kw p "mutable" || eat_kw p "mut" in
  let name = expect_ident p in
  let ty = if eat_punct p ":" then Some (parse_type p) else None in
  let init =
    if eat_punct p "=" then Some (parse_expr p) else None
  in
  ignore (eat_punct p ";");
  let _ = is_const in
  { ekind = E_let { mutable_; name; ty; init }; espan = span_since p s0 }

and parse_stmt (p : parser) : expr =
  if (is_kw p "let" || is_kw p "const") && not (is_kw_at p 1 "=") then
    parse_let_expr p
  else if is_kw p "function"
    && (match (peek_at p 1).kind with T_ident -> true | _ -> false)
  then begin
    (* nested named function: becomes a let of a lambda *)
    let s0 = (cur p).span.start in
    let name_opt, lambda = parse_function_expr p in
    match name_opt with
    | Some name ->
        { ekind =
            E_let { mutable_ = false; name; ty = None; init = Some lambda };
          espan = span_since p s0 }
    | None -> lambda
  end else if is_kw p "return" then begin
    let s0 = (cur p).span.start in
    ignore (advance p);
    let arg =
      if is_punct p "}" || is_punct p ";" || at_eof p then None
      else Some (parse_expr p)
    in
    { ekind = E_return arg; espan = span_since p s0 }
  end else if is_kw p "break" then begin
    let s0 = (cur p).span.start in
    ignore (advance p);
    { ekind = E_break (parse_jump_label p); espan = span_since p s0 }
  end else if is_kw p "continue" then begin
    let s0 = (cur p).span.start in
    ignore (advance p);
    { ekind = E_continue (parse_jump_label p); espan = span_since p s0 }
  end else begin
    let e = parse_expr p in
    if eat_punct p "=" then begin
      let value = parse_expr p in
      { ekind = E_assign (e, value); espan = span_union e.espan value.espan }
    end else if
      (match (cur p).kind with
       | T_punct ("+=" | "-=" | "*=" | "/=" | "%=") -> true
       | _ -> false)
    then begin
      let op_text =
        match (cur p).kind with T_punct s -> String.sub s 0 1 | _ -> "+"
      in
      ignore (advance p);
      let value = parse_expr p in
      { ekind = E_assign_op (op_text, e, value);
        espan = span_union e.espan value.espan }
    end else e
  end

and parse_jump_label (p : parser) : string option =
  (* `break label` / `continue label`: a bare identifier on the same line as
     the keyword.  A newline ends the statement, so the next line's first
     identifier is never taken as a label. *)
  match (cur p).kind with
  | T_ident ->
      let prev_end = if p.pos > 0 then p.sig_toks.(p.pos - 1).span.end_ else 0 in
      let gap_end = (cur p).span.start in
      let has_newline =
        gap_end > prev_end
        && String.contains (String.sub p.src prev_end (gap_end - prev_end)) '
'
      in
      if has_newline then None
      else begin
        let name = (advance p).text in
        if name = "_" then None else Some name
      end
  | _ -> None

and parse_function_expr (p : parser) : string option * expr =
  let s0 = (cur p).span.start in
  ignore (advance p); (* function *)
  let name_opt =
    match (cur p).kind with
    | T_ident -> Some (advance p).text
    | _ -> None
  in
  (* optional type parameters are parsed at declaration level; here we
     only need the parameter list *)
  if is_punct p "<" then begin
    ignore (advance p);
    while not (is_punct p ">") && not (at_eof p) do
      ignore (advance p)
    done;
    ignore (eat_punct p ">")
  end;
  let params = parse_params p in
  let ret, body =
    if eat_punct p "=" then (None, parse_expr p)
    else if eat_punct p "->" then begin
      let type_ahead =
        match (cur p).kind with
        | T_ident ->
            let w = (peek_at p 0).text in
            let after_is_brace = is_punct_at p 1 "{" in
            (is_type_name w
             || (String.length w > 0 && w.[0] >= 'A' && w.[0] <= 'Z'))
            && after_is_brace
        | _ -> false
      in
      if type_ahead then begin
        let ty = Some (parse_type p) in
        (ty, parse_block p)
      end else (None, parse_expr p)
    end else if is_punct p "{" then (None, parse_block p)
    else begin
      add_diag p "E0013" "expected a function body" (cur p).span;
      (None, { ekind = E_error "missing function body"; espan = (cur p).span })
    end
  in
  let span = span_since p s0 in
  register_node p "Lambda" span;
  (name_opt, { ekind = E_lambda (params, ret, body); espan = span })

(** {1 Items (top level)} *)

let skip_balanced_block (p : parser) : unit =
  if eat_punct p "{" then begin
    let depth = ref 1 in
    while !depth > 0 && not (at_eof p) do
      if is_punct p "{" then incr depth
      else if is_punct p "}" then decr depth;
      if !depth > 0 then ignore (advance p)
    done;
    ignore (eat_punct p "}")
  end

let skip_attrs (p : parser) : unit =
  let rec loop () =
    if is_punct p "#" then begin
      ignore (advance p);
      if eat_punct p "[" then begin
        let depth = ref 1 in
        while !depth > 0 && not (at_eof p) do
          if is_punct p "[" then incr depth
          else if is_punct p "]" then decr depth;
          if !depth > 0 then ignore (advance p)
        done;
        ignore (eat_punct p "]")
      end;
      loop ()
    end else if is_punct p "@" then begin
      ignore (advance p);
      (match (cur p).kind with T_ident -> ignore (advance p) | _ -> ());
      if is_punct p "(" then begin
        ignore (advance p);
        let depth = ref 1 in
        while !depth > 0 && not (at_eof p) do
          if is_punct p "(" then incr depth
          else if is_punct p ")" then decr depth;
          if !depth > 0 then ignore (advance p)
        done;
        ignore (eat_punct p ")")
      end;
      loop ()
    end
  in
  loop ()

let parse_type_params (p : parser) : string list =
  if eat_punct p "<" then begin
    let params = ref [] in
    let rec loop () =
      (match (cur p).kind with
       | T_ident -> params := (advance p).text :: !params
       | _ -> ());
      if eat_punct p "," then loop ()
    in
    loop ();
    ignore (expect_punct p ">");
    List.rev !params
  end else []

let parse_path_string (p : parser) : string =
  let first =
    match (cur p).kind with
    | T_ident | T_keyword _ -> (advance p).text
    | _ -> ""
  in
  let comps = ref [ first ] in
  let rec loop () =
    if (is_punct p "." || is_punct p "::")
       && (match (peek_at p 1).kind with
           | T_ident | T_keyword _ -> true
           | T_punct "*" -> true
           | _ -> false)
    then begin
      ignore (advance p);
      comps := (advance p).text :: !comps;
      loop ()
    end
  in
  loop ();
  String.concat "." (List.rev !comps)

(** Import path forms:
      import std.types               whole module
      import std.types;              (trailing semicolon)
      import std.math.{sqrt, pi};    named symbols
      import std.list.*;             glob
      import std::io::*;             legacy :: form
    The selected-symbol list is appended as ":{a,b}" or ":*". *)
let parse_import_path (p : parser) : string =
  let base = parse_path_string p in
  let base =
    if String.length base > 0 && base.[String.length base - 1] = '*'
    then String.sub base 0 (String.length base - 1)
    else base
  in
  let base =
    if String.length base > 0 && base.[String.length base - 1] = '.'
    then String.sub base 0 (String.length base - 1)
    else base
  in
  let sel =
    if is_punct p "." && is_punct_at p 1 "{" then begin
      ignore (advance p);
      ignore (advance p);
      let names = ref [] in
      let rec loop () =
        if not (is_punct p "}") && not (at_eof p) then begin
          (match (cur p).kind with
           | T_ident | T_keyword _ -> names := (advance p).text :: !names
           | _ -> ignore (advance p));
          ignore (eat_punct p ",")
        end;
        if not (is_punct p "}") && not (at_eof p) then loop ()
      in
      loop ();
      ignore (expect_punct p "}");
      if !names = [] then "" else ":{" ^ String.concat "," (List.rev !names) ^ "}"
    end
    else if is_punct p "." && is_punct_at p 1 "*" then begin
      ignore (advance p);
      ignore (advance p);
      ":*"
    end
    else if is_punct p "{" then begin
      ignore (advance p);
      let names = ref [] in
      let rec loop () =
        if not (is_punct p "}") && not (at_eof p) then begin
          (match (cur p).kind with
           | T_ident | T_keyword _ -> names := (advance p).text :: !names
           | _ -> ignore (advance p));
          ignore (eat_punct p ",")
        end;
        if not (is_punct p "}") && not (at_eof p) then loop ()
      in
      loop ();
      ignore (expect_punct p "}");
      if !names = [] then "" else ":{" ^ String.concat "," (List.rev !names) ^ "}"
    end
    else if String.length base > 0 && base.[String.length base - 1] = '*'
    then ":*"
    else if is_punct p ".*" then begin
      ignore (advance p);
      ":*"
    end
    else ""
  in
  ignore (eat_punct p ";");
  base ^ sel

let item_node_kind (k : item_kind) : string =
  match k with
  | I_function _ -> "ItemFunction"
  | I_extern_function _ -> "ItemExternFunction"
  | I_let _ -> "ItemLet"
  | I_import _ -> "ItemImport"
  | I_enum _ -> "ItemEnum"
  | I_record _ -> "ItemRecord"
  | I_typealias _ -> "ItemTypeAlias"
  | I_effect _ -> "ItemEffect"
  | I_other _ -> "ItemOther"
  | I_stmt _ -> "ItemStmt"

let dummy_type (p : parser) : type_expr =
  { ty_kind = Ty_name ([ "unit" ], []); ty_span = (cur p).span }

let parse_item (p : parser) : item =
  let s0 = (cur p).span.start in
  skip_attrs p;
  let exported = eat_kw p "export" in
  let extern = eat_kw p "extern" in
  skip_attrs p;
  let kind : item_kind =
    if is_kw p "import" then begin
      ignore (advance p);
      I_import (parse_import_path p)
    end else if is_kw p "module" then begin
      (* `module std.types` / `module a.b` — a module header, not runtime *)
      ignore (advance p);
      I_other ("module " ^ parse_path_string p)
    end else if is_kw p "external" || (is_kw p "extern" && is_kw_at p 1 "function") then begin
      (* `external "c" function f(...) -> T` or `external function f(...)`:
         a bodiless declaration.  The language tag ("c"/"rt") is kept for
         code generation; stdlib uses "rt" only. *)
      ignore (advance p);
      let lang =
        match (cur p).kind with
        | T_string -> Some (decode_string_token (advance p).text)
        | _ -> None
      in
      ignore (eat_kw p "function");
      let name = expect_ident p in
      let type_params = parse_type_params p in
      let params = parse_params p in
      let ret = if eat_punct p "->" then Some (parse_type p) else None in
      ignore (eat_punct p ";");
      I_extern_function
        { fn_name = name; fn_type_params = type_params; fn_params = params;
          fn_ret = ret; fn_effects = []; fn_body = { ekind = E_error "external"; espan = span_since p s0 };
          fn_exported = false; fn_extern = true; fn_lang = lang }
    end else if is_kw p "function" then begin
      ignore (advance p);
      let name = expect_ident p in
      let type_params = parse_type_params p in
      let params = parse_params p in
      let effects = ref [] in
      let rec collect_effects () =
        if eat_kw p "requires" then begin
          while not (is_punct p "{" || is_punct p "=" || is_punct p "->")
            && not (at_eof p)
          do
            match (cur p).kind with
            | T_ident -> effects := (advance p).text :: !effects
            | _ -> ignore (advance p)
          done
        end
      in
      collect_effects ();
      let ret = if eat_punct p "->" then Some (parse_type p) else None in
      collect_effects ();
      let body =
        if eat_punct p "=" then parse_expr p
        else if is_punct p "{" then parse_block p
        else begin
          add_diag p "E0013" "expected '=' or a block as function body" (cur p).span;
          { ekind = E_error "missing function body"; espan = (cur p).span }
        end
      in
      I_function
        { fn_name = name; fn_type_params = type_params; fn_params = params;
          fn_ret = ret; fn_effects = List.rev !effects; fn_body = body;
          fn_exported = exported; fn_extern = extern; fn_lang = None }
    end else if is_kw p "let" || is_kw p "const" then begin
      let e = parse_let_expr p in
      match e.ekind with
      | E_let { mutable_; name; ty; init } ->
          I_let
            { li_name = name; li_mutable = mutable_; li_ty = ty;
              li_init = init; li_exported = exported }
      | _ -> I_stmt e
    end else if is_kw p "enum" then begin
      ignore (advance p);
      let name = expect_ident p in
      let type_params = parse_type_params p in
      ignore (expect_punct p "{");
      let variants = ref [] in
      let rec loop () =
        if not (is_punct p "}") && not (at_eof p) then begin
          let vname = expect_ident p in
          let args =
            if eat_punct p "(" then begin
              let ts = ref [] in
              let rec tloop () =
                if not (is_punct p ")") && not (at_eof p) then begin
                  ts := parse_type p :: !ts;
                  if eat_punct p "," then tloop ()
                end
              in
              tloop ();
              ignore (expect_punct p ")");
              List.rev !ts
            end else []
          in
          if eat_punct p "=" then ignore (parse_expr p);
          variants := (vname, args) :: !variants;
          ignore (eat_punct p "," || eat_punct p ";");
          loop ()
        end
      in
      loop ();
      ignore (expect_punct p "}");
      I_enum
        { en_name = name; en_type_params = type_params;
          en_variants = List.rev !variants; en_exported = exported }
    end else if is_kw p "record" then begin
      ignore (advance p);
      let name = expect_ident p in
      let type_params = parse_type_params p in
      let fields = ref [] in
      if is_punct p "{" || is_punct p "(" then begin
        let close = if is_punct p "{" then "}" else ")" in
        ignore (advance p);
        let rec loop () =
          if not (is_punct p close) && not (at_eof p) then begin
            let mutable_ = eat_kw p "mutable" || eat_kw p "mut" in
            let fname = expect_ident p in
            let fty =
              if eat_punct p ":" then parse_type p else dummy_type p
            in
            fields := (fname, fty, mutable_) :: !fields;
            ignore (eat_punct p ",");
            loop ()
          end
        in
        loop ();
        ignore (expect_punct p close)
      end;
      I_record
        { rd_name = name; rd_type_params = type_params;
          rd_fields = List.rev !fields; rd_exported = exported;
          rd_extern = extern }
    end else if is_kw p "effect" then begin
      ignore (advance p);
      let name = expect_ident p in
      let ops = ref [] in
      if is_punct p "{" then begin
        ignore (advance p);
        let at_sep = ref true in
        while not (is_punct p "}") && not (at_eof p) do
          match (cur p).kind with
          | T_ident when !at_sep ->
              ops := (advance p).text :: !ops;
              at_sep := false
          | T_punct "," | T_punct ";" ->
              at_sep := true;
              ignore (advance p)
          | _ -> ignore (advance p)
        done;
        ignore (eat_punct p "}")
      end;
      I_effect (name, List.rev !ops)
    end else if is_kw p "type" || is_kw p "newtype" then begin
      ignore (advance p);
      let name = expect_ident p in
      let type_params = parse_type_params p in
      ignore (eat_punct p "=" || eat_punct p ":");
      let ty = parse_type p in
      I_typealias (name, type_params, ty)
    end else if is_kw p "trait" || is_kw p "class" || is_kw p "impl" then begin
      let kw = (advance p).text in
      ignore (expect_ident p);
      (* header, then a balanced block we do not model yet *)
      while not (is_punct p "{") && not (at_eof p) do
        ignore (advance p)
      done;
      skip_balanced_block p;
      I_other kw
    end else begin
      let e = parse_stmt p in
      I_stmt e
    end
  in
  let span = span_since p s0 in
  register_node p (item_node_kind kind) span;
  { ikind = kind; ispan = span }

(** {1 Assembling the green tree from recorded node ranges} *)

type raw_node = { rk : string; rs : int; re : int }

let build_cst (p : parser) (all_toks : token list) (src_len : int) :
    green_node =
  let toks =
    List.filter (fun t -> match t.kind with T_eof -> false | _ -> true) all_toks
  in
  let nodes =
    List.map (fun (k, s, e) -> { rk = k; rs = s; re = e }) !(p.nodes)
    |> List.sort (fun a b ->
           let c = compare a.rs b.rs in
           if c <> 0 then c else compare b.re a.re)
  in
  let indexed = List.mapi (fun i n -> (i, n)) nodes in
  let contains (i, a) (j, b) =
    a.rs <= b.rs && b.re <= a.re
    && (a.re - a.rs > b.re - b.rs || i < j)
  in
  let children_of (i, n) =
    List.filter_map
      (fun (j, m) ->
        if i <> j && contains (i, n) (j, m) then begin
          let has_intermediate =
            List.exists
              (fun (k, x) ->
                k <> i && k <> j && contains (i, n) (k, x) && contains (k, x) (j, m))
              indexed
          in
          if has_intermediate then None else Some (j, m)
        end else None)
      indexed
  in
  let roots =
    List.filter
      (fun (i, n) ->
        not
          (List.exists (fun (j, m) -> i <> j && contains (j, m) (i, n)) indexed))
      indexed
  in
  let rec build_node (i, n) : green_node =
    let in_range =
      List.filter (fun t -> t.span.start >= n.rs && t.span.end_ <= n.re) toks
    in
    let kids = children_of (i, n) in
    make_green n.rk (walk in_range kids)
  and walk toks kids =
    match (toks, kids) with
    | [], _ -> []
    | t :: rest, [] -> G_token t :: walk rest []
    | t :: rest, ((_, node) as kid) :: krest ->
        if t.span.start >= node.rs && t.span.start < node.re then begin
          let remaining =
            List.filter (fun x -> x.span.start >= node.re) rest
          in
          G_node (build_node kid) :: walk remaining krest
        end else G_token t :: walk rest kids
  in
  make_green "File" (walk toks roots)
  |> fun root ->
  (* The File node must span the whole source even if leading trivia
     precedes the first recorded node. *)
  let _ = src_len in
  root

type parse_result = {
  items : item list;
  cst : green_node;
  diagnostics : diagnostic list;
  tokens : token list;
  source : string;
}

let parse (file : file_id) (src : string) : parse_result =
  let all_toks, lex_diags = tokenize file src in
  let sig_toks =
    Array.of_list
      (List.filter (fun t -> not (is_trivia t)) all_toks)
  in
  let eof_token : token =
    match List.rev all_toks with
    | t :: _ -> t
    | [] ->
        { kind = T_eof; text = "";
          span = { file; start = String.length src; end_ = String.length src } }
  in
  let p : parser =
    { file; src; src_len = String.length src; sig_toks; eof_token;
      pos = 0; diags = ref (List.rev lex_diags); nodes = ref []; depth = ref 0 }
  in
  let items = ref [] in
  let rec item_loop () =
    if not (at_eof p) then begin
      let before = p.pos in
      (try items := parse_item p :: !items
       with Depth_exceeded ->
         add_diag p "E0012" "input nested too deeply" (cur p).span;
         (* synchronise: skip to the next plausible item start *)
         let rec sync () =
           if not (at_eof p)
              && not (is_kw p "function" || is_kw p "let" || is_kw p "import"
                      || is_kw p "enum" || is_kw p "record" || is_kw p "export")
           then begin
             ignore (advance p);
             sync ()
           end
         in
         sync ());
      if p.pos = before && not (at_eof p) then ignore (advance p);
      item_loop ()
    end
  in
  item_loop ();
  let cst = build_cst p all_toks (String.length src) in
  { items = List.rev !items; cst;
    diagnostics = List.rev !(p.diags); tokens = all_toks; source = src }

(** Incremental reparse (section 5.3.3): compute the common token prefix
    (whose green subtrees can be reused unchanged), then parse the new
    text.  Correctness first: the result is always a full correct parse;
    [reused_tokens] reports how much of the new token stream is identical
    to the old prefix.  On any doubt the caller falls back to a full parse,
    which is what this function does internally. *)
let token_key (t : token) : string =
  match t.kind with
  | T_eof -> "eof"
  | T_trivia -> "trivia:" ^ t.text
  | T_ident -> "id:" ^ t.text
  | T_keyword w -> "kw:" ^ w
  | T_int -> "int:" ^ t.text
  | T_float -> "float:" ^ t.text
  | T_string -> "str:" ^ t.text
  | T_char -> "char:" ^ t.text
  | T_punct s -> "punct:" ^ s

let common_prefix_tokens (a : token list) (b : token list) : int =
  let rec loop n = function
    | x :: xs, y :: ys when token_key x = token_key y -> loop (n + 1) (xs, ys)
    | _ -> n
  in
  loop 0 (a, b)

let incremental_parse (file : file_id) (old_src : string) (new_src : string) :
    parse_result * int =
  let old_toks = tokenize_no_diag file old_src in
  let new_toks = tokenize_no_diag file new_src in
  let reused = common_prefix_tokens old_toks new_toks in
  (parse file new_src, reused)

(** {1 Formatter: deterministic AST printing (section 5.10)} *)

let rec type_to_string (t : type_expr) : string =
  match t.ty_kind with
  | Ty_name (path, []) -> String.concat "." path
  | Ty_name (path, args) ->
      String.concat "." path ^ "<"
      ^ String.concat ", " (List.map type_to_string args) ^ ">"
  | Ty_fn (params, ret) ->
      "(" ^ String.concat ", " (List.map type_to_string params) ^ ") -> "
      ^ type_to_string ret
  | Ty_tuple ts -> "(" ^ String.concat ", " (List.map type_to_string ts) ^ ")"
  | Ty_ref (inner, mut_) ->
      "&" ^ (if mut_ then "mutable " else "") ^ type_to_string inner

let lit_to_string = function
  | L_int v -> string_of_int v
  | L_float v -> string_of_float v
  | L_string s -> "\"" ^ s ^ "\""
  | L_char c -> "'" ^ String.make 1 c ^ "'"
  | L_bool b -> string_of_bool b
  | L_unit -> "()"

let rec pattern_to_string (pat : pattern) : string =
  match pat.pat with
  | P_wild -> "_"
  | P_var n -> n
  | P_lit l -> lit_to_string l
  | P_ctor (name, args) ->
      if args = [] then name
      else name ^ "("
           ^ String.concat ", " (List.map pattern_to_string args) ^ ")"
  | P_tuple ps -> "(" ^ String.concat ", " (List.map pattern_to_string ps) ^ ")"
  | P_list ps -> "[" ^ String.concat ", " (List.map pattern_to_string ps) ^ "]"
  | P_or ps -> String.concat " | " (List.map pattern_to_string ps)

let params_to_string (params : (string * type_expr option) list) : string =
  String.concat ", "
    (List.map
       (fun (n, ty) ->
         match ty with Some t -> n ^ ": " ^ type_to_string t | None -> n)
       params)

let rec expr_to_string (e : expr) : string =
  match e.ekind with
  | E_lit l -> lit_to_string l
  | E_var n -> n
  | E_list es -> "[" ^ String.concat ", " (List.map expr_to_string es) ^ "]"
  | E_tuple es -> "(" ^ String.concat ", " (List.map expr_to_string es) ^ ")"
  | E_record (name, fields) ->
      name ^ " { "
      ^ String.concat ", "
          (List.map (fun (n, v) -> n ^ ": " ^ expr_to_string v) fields)
      ^ " }"
  | E_call (f, args) ->
      expr_to_string f ^ "(" ^ String.concat ", " (List.map expr_to_string args) ^ ")"
  | E_field (b, f) -> expr_to_string b ^ "." ^ f
  | E_index (b, i) -> expr_to_string b ^ "[" ^ expr_to_string i ^ "]"
  | E_binop (op, l, r) ->
      "(" ^ expr_to_string l ^ " " ^ op ^ " " ^ expr_to_string r ^ ")"
  | E_unop (op, v) -> "(" ^ op ^ " " ^ expr_to_string v ^ ")"
  | E_let { mutable_; name; ty; init } ->
      "let " ^ (if mutable_ then "mutable " else "") ^ name
      ^ (match ty with Some t -> ": " ^ type_to_string t | None -> "")
      ^ (match init with Some v -> " = " ^ expr_to_string v | None -> "")
  | E_assign (t, v) -> expr_to_string t ^ " = " ^ expr_to_string v
  | E_assign_op (op, t, v) -> expr_to_string t ^ " " ^ op ^ "= " ^ expr_to_string v
  | E_block stmts ->
      "{\n"
      ^ String.concat ""
          (List.map (fun s -> "    " ^ expr_to_string s ^ ";\n") stmts)
      ^ "}"
  | E_if (c, t, e) ->
      "if " ^ expr_to_string c ^ " " ^ expr_to_string t
      ^ (match e with Some e -> " else " ^ expr_to_string e | None -> "")
  | E_when (s, arms) -> "when " ^ expr_to_string s ^ " is { " ^ arms_to_string arms ^ " }"
  | E_match (s, arms) -> "match " ^ expr_to_string s ^ " { " ^ arms_to_string arms ^ " }"
  | E_while (c, b) -> "while " ^ expr_to_string c ^ " " ^ expr_to_string b
  | E_for (n, it, b) -> "for " ^ n ^ " in " ^ expr_to_string it ^ " " ^ expr_to_string b
  | E_lambda (params, ret, body) ->
      "function(" ^ params_to_string params ^ ")"
      ^ (match ret with Some t -> " -> " ^ type_to_string t | None -> "")
      ^ " " ^ expr_to_string body
  | E_range (lo, hi, incl) ->
      expr_to_string lo ^ (if incl then "..=" else "..") ^ expr_to_string hi
  | E_try v -> expr_to_string v ^ "?"
  | E_cast (v, t) -> "(" ^ expr_to_string v ^ " as " ^ type_to_string t ^ ")"
  | E_needs (path, args) ->
      "needs " ^ path ^ "(" ^ String.concat ", " (List.map expr_to_string args) ^ ")"
  | E_given (path, body) -> "given " ^ path ^ " " ^ expr_to_string body
  | E_return None -> "return"
  | E_return (Some v) -> "return " ^ expr_to_string v
  | E_break None -> "break"
  | E_break (Some l) -> "break " ^ l
  | E_continue None -> "continue"
  | E_continue (Some l) -> "continue " ^ l
  | E_error s -> "/* error: " ^ s ^ " */"

and arms_to_string (arms : arm list) : string =
  String.concat " "
    (List.map
       (fun a ->
         pattern_to_string a.arm_pat
         ^ (match a.arm_guard with Some g -> " if " ^ expr_to_string g | None -> "")
         ^ " => " ^ expr_to_string a.arm_expr)
       arms)

let item_to_string (it : item) : string =
  match it.ikind with
  | I_function f ->
      (if f.fn_exported then "export " else "")
      ^ (if f.fn_extern then "extern " else "") ^ "function " ^ f.fn_name
      ^ (if f.fn_type_params = [] then ""
         else "<" ^ String.concat ", " f.fn_type_params ^ ">")
      ^ "(" ^ params_to_string f.fn_params ^ ")"
      ^ (match f.fn_ret with Some t -> " -> " ^ type_to_string t | None -> "")
      ^ (if f.fn_effects = [] then ""
         else " requires " ^ String.concat ", " f.fn_effects)
      ^ (match f.fn_body.ekind with
         | E_block _ -> " " ^ expr_to_string f.fn_body
         | _ -> " = " ^ expr_to_string f.fn_body)
  | I_extern_function f ->
      "external"
      ^ (match f.fn_lang with Some l -> " \"" ^ l ^ "\"" | None -> "")
      ^ " function " ^ f.fn_name
      ^ "(" ^ params_to_string f.fn_params ^ ")"
      ^ (match f.fn_ret with Some t -> " -> " ^ type_to_string t | None -> "")
  | I_let l ->
      (if l.li_exported then "export " else "") ^ "let "
      ^ (if l.li_mutable then "mutable " else "") ^ l.li_name
      ^ (match l.li_ty with Some t -> ": " ^ type_to_string t | None -> "")
      ^ (match l.li_init with Some v -> " = " ^ expr_to_string v | None -> "")
  | I_import path -> "import " ^ path
  | I_enum e ->
      (if e.en_exported then "export " else "") ^ "enum " ^ e.en_name ^ " { "
      ^ String.concat ", "
          (List.map
             (fun (n, args) ->
               if args = [] then n
               else n ^ "(" ^ String.concat ", " (List.map type_to_string args) ^ ")")
             e.en_variants)
      ^ " }"
  | I_record r ->
      (if r.rd_exported then "export " else "") ^ "record " ^ r.rd_name ^ " { "
      ^ String.concat ", "
          (List.map
             (fun (n, t, m) ->
               (if m then "mutable " else "") ^ n ^ ": " ^ type_to_string t)
             r.rd_fields)
      ^ " }"
  | I_typealias (name, _, ty) -> "type " ^ name ^ " = " ^ type_to_string ty
  | I_effect (name, ops) -> "effect " ^ name ^ " { " ^ String.concat ", " ops ^ " }"
  | I_other kw -> kw ^ " { ... }"
  | I_stmt e -> expr_to_string e

(** Format a whole program.  Deterministic; formatting twice is a fixed
    point for the supported subset (the test-suite checks this). *)
let format_program (items : item list) : string =
  String.concat "\n" (List.map item_to_string items) ^ "\n"
