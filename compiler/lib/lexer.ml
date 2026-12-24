(* Lexer and layout pass for the X language. *)

type raw_frag = RLit of string | RExpr of string * Ast.pos

type kind =
  | Ident of string
  | Kw of string
  | Int of int64
  | Float of float
  | Char of int
  | Str of raw_frag list
  | Raw of string
  | Op of string
  | Underscore
  | Newline
  | Sep
  | Eof

type token = { kind : kind; pos : Ast.pos }

(* Comments recovered by the trivia-capturing scanner.  [ctext] is the exact
   source slice including its delimiters; [cpos] is the start position and
   [coffset]/[cend_offset] are byte offsets into the source. *)
type comment_kind = LineComment | DocComment | BlockComment

type comment = {
  ckind : comment_kind;
  ctext : string;
  cpos : Ast.pos;
  coffset : int;
  cend_offset : int;
  cend_line : int;
}

(* A raw token together with its byte span in the source string. *)
type token_span = {
  ts_token : token;
  ts_start : int;
  ts_end : int;
  ts_end_line : int;
}

let keywords =
  [ "module"; "import"; "export"; "function"; "record"; "choice"; "interface";
    "newtype"; "alias"; "constant"; "let"; "mutable"; "self"; "if"; "then";
    "else"; "when"; "while"; "loop"; "for"; "in"; "break"; "continue";
    "return"; "type"; "named"; "is"; "as"; "where"; "and"; "or"; "not";
    "true"; "false"; "none"; "until"; "through"; "from"; "concurrently";
    "wait"; "any"; "try"; "catch"; "finally"; "throw"; "asm"; "naked";
    "naked_asm" ]

let is_keyword s = List.mem s keywords

let describe_kind = function
  | Ident s -> "identifier `" ^ s ^ "`"
  | Kw s -> "keyword `" ^ s ^ "`"
  | Int n -> "integer literal `" ^ Int64.to_string n ^ "`"
  | Float f -> "float literal `" ^ string_of_float f ^ "`"
  | Char c -> Printf.sprintf "character literal U+%04X" c
  | Str _ -> "string literal"
  | Raw _ -> "raw string literal"
  | Op s -> "`" ^ s ^ "`"
  | Underscore -> "`_`"
  | Newline -> "line break"
  | Sep -> "statement separator"
  | Eof -> "end of file"

let describe_token t = describe_kind t.kind

let is_math_symbol cp =
  (cp >= 0x2190 && cp <= 0x22FF)          (* arrows, mathematical operators *)
  || (cp >= 0x2A00 && cp <= 0x2AFF)
  || cp = 0x2200 || cp = 0x2203 || cp = 0x2208 || cp = 0x2209
  || cp = 0x2260 || cp = 0x2264 || cp = 0x2265
  || cp = 0x00AC || cp = 0x00B1 || cp = 0x00D7 || cp = 0x00F7

let math_hint cp =
  match cp with
  | 0x2260 -> "`!=`"
  | 0x2264 -> "`<=`"
  | 0x2265 -> "`>=`"
  | 0x2208 -> "`in`"
  | 0x00AC -> "`not`"
  | 0x2200 | 0x2203 -> "plain `for`/`when` code"
  | _ -> "ASCII operators or English words"

let utf8_encode_cp cp =
  let b = Buffer.create 4 in
  if cp < 0 || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF) then
    invalid_arg "invalid Unicode scalar value";
  if cp < 0x80 then Buffer.add_char b (Char.chr cp)
  else if cp < 0x800 then begin
    Buffer.add_char b (Char.chr (0xC0 lor (cp lsr 6)));
    Buffer.add_char b (Char.chr (0x80 lor (cp land 0x3F)))
  end else if cp < 0x10000 then begin
    Buffer.add_char b (Char.chr (0xE0 lor (cp lsr 12)));
    Buffer.add_char b (Char.chr (0x80 lor ((cp lsr 6) land 0x3F)));
    Buffer.add_char b (Char.chr (0x80 lor (cp land 0x3F)))
  end else begin
    Buffer.add_char b (Char.chr (0xF0 lor (cp lsr 18)));
    Buffer.add_char b (Char.chr (0x80 lor ((cp lsr 12) land 0x3F)));
    Buffer.add_char b (Char.chr (0x80 lor ((cp lsr 6) land 0x3F)));
    Buffer.add_char b (Char.chr (0x80 lor (cp land 0x3F)))
  end;
  Buffer.contents b

type state = {
  src : string;
  len : int;
  mutable i : int;
  mutable line : int;
  mutable col : int;
}

let pos st = { Ast.line = st.line; col = st.col }

let peek st = if st.i < st.len then st.src.[st.i] else '\000'
let peek_at st off =
  let j = st.i + off in
  if j >= 0 && j < st.len then st.src.[j] else '\000'

let decode_cp_at s j =
  let n = String.length s in
  let b0 = Char.code s.[j] in
  if b0 < 0x80 then (b0, 1)
  else if b0 land 0xE0 = 0xC0 && j + 1 < n then
    (((b0 land 0x1F) lsl 6) lor (Char.code s.[j + 1] land 0x3F), 2)
  else if b0 land 0xF0 = 0xE0 && j + 2 < n then
    (((b0 land 0x0F) lsl 12)
     lor ((Char.code s.[j + 1] land 0x3F) lsl 6)
     lor (Char.code s.[j + 2] land 0x3F), 3)
  else if b0 land 0xF8 = 0xF0 && j + 3 < n then
    (((b0 land 0x07) lsl 18)
     lor ((Char.code s.[j + 1] land 0x3F) lsl 12)
     lor ((Char.code s.[j + 2] land 0x3F) lsl 6)
     lor (Char.code s.[j + 3] land 0x3F), 4)
  else (b0, 1)

let advance_byte st =
  let c = st.src.[st.i] in
  st.i <- st.i + 1;
  if c = '\n' then begin
    st.line <- st.line + 1;
    st.col <- 1
  end else if c = '\r' then begin
    if st.i < st.len && st.src.[st.i] = '\n' then st.col <- st.col + 1
    else begin st.line <- st.line + 1; st.col <- 1 end
  end else st.col <- st.col + 1

let advance_n st n = for _ = 1 to n do advance_byte st done

let is_ascii_letter c = (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
let is_ascii_digit c = c >= '0' && c <= '9'
let is_ident_continue_ascii c = is_ascii_letter c || is_ascii_digit c || c = '_'

let ident_start_cp cp =
  (cp >= 65 && cp <= 90) || (cp >= 97 && cp <= 122) || cp = 95
  || (cp > 127 && not (is_math_symbol cp))

let ident_continue_cp cp = ident_start_cp cp || (cp >= 48 && cp <= 57)

let is_hex_digit c =
  is_ascii_digit c || (c >= 'a' && c <= 'f') || (c >= 'A' && c <= 'F')

let hex_value c =
  if c >= '0' && c <= '9' then Char.code c - Char.code '0'
  else if c >= 'a' && c <= 'f' then 10 + Char.code c - Char.code 'a'
  else 10 + Char.code c - Char.code 'A'

let scan_identifier st =
  let start = st.i in
  let first_cp, first_len = decode_cp_at st.src st.i in
  if is_math_symbol first_cp then
    Ast.error (pos st)
      (Printf.sprintf "the mathematical symbol U+%04X is not part of the X notation; use %s"
         first_cp (math_hint first_cp));
  advance_n st first_len;
  let continue = ref true in
  while !continue && st.i < st.len do
    let cp, n = decode_cp_at st.src st.i in
    if cp <= 127 then begin
      let c = Char.chr cp in
      if is_ident_continue_ascii c then advance_n st n else continue := false
    end else if is_math_symbol cp then
      Ast.error (pos st)
        (Printf.sprintf "the mathematical symbol U+%04X is not part of the X notation; use %s"
           cp (math_hint cp))
    else if ident_continue_cp cp then advance_n st n
    else continue := false
  done;
  let s = String.sub st.src start (st.i - start) in
  if s = "_" then Underscore
  else if is_keyword s then Kw s
  else Ident s

let scan_number st start_pos =
  let start = st.i in
  let scan_digits pred =
    let count = ref 0 in
    let prev_digit = ref false in
    let loop = ref true in
    while !loop do
      let c = peek st in
      if pred c then begin incr count; prev_digit := true; advance_byte st end
      else if c = '_' then begin
        if not !prev_digit then
          Ast.error (pos st) "an underscore in a number must sit between two digits";
        if not (pred (peek_at st 1)) then
          Ast.error (pos st) "an underscore in a number must sit between two digits";
        prev_digit := false; advance_byte st
      end else loop := false
    done;
    !count
  in
  let c0 = peek st in
  let c1 = peek_at st 1 in
  if c0 = '0' && (c1 = 'x' || c1 = 'X' || c1 = 'b' || c1 = 'B' || c1 = 'o' || c1 = 'O') then begin
    advance_byte st; advance_byte st;
    let pred =
      match c1 with
      | 'x' | 'X' -> is_hex_digit
      | 'b' | 'B' -> (fun c -> c = '0' || c = '1')
      | _ -> (fun c -> c >= '0' && c <= '7')
    in
    let nd = scan_digits pred in
    if nd = 0 then Ast.error start_pos "this number needs at least one digit after its base prefix";
    let raw = String.sub st.src start (st.i - start) in
    let clean = String.concat "" (String.split_on_char '_' raw) in
    let value =
      try Int64.of_string clean
      with _ -> Ast.error start_pos "this integer literal is too large for a 64-bit integer"
    in
    Int value
  end else begin
    if c0 = '0' && is_ascii_digit c1 then
      Ast.error start_pos "a decimal integer may start with 0 only when it is just 0; remove the leading zero";
    let int_digits = scan_digits is_ascii_digit in
    let is_float = ref false in
    if peek st = '.' && is_ascii_digit (peek_at st 1) then begin
      is_float := true;
      advance_byte st;
      ignore (scan_digits is_ascii_digit)
    end;
    if (peek st = 'e' || peek st = 'E')
       && (is_ascii_digit (peek_at st 1)
           || ((peek_at st 1 = '+' || peek_at st 1 = '-') && is_ascii_digit (peek_at st 2)))
    then begin
      is_float := true;
      advance_byte st;
      if peek st = '+' || peek st = '-' then advance_byte st;
      ignore (scan_digits is_ascii_digit)
    end;
    let raw = String.sub st.src start (st.i - start) in
    let clean = String.concat "" (String.split_on_char '_' raw) in
    ignore int_digits;
    if !is_float then
      (match float_of_string_opt clean with
       | Some f -> Float f
       | None -> Ast.error start_pos "this float literal is not valid")
    else
      match Int64.of_string_opt clean with
      | Some n -> Int n
      | None -> Ast.error start_pos "this integer literal is too large for a 64-bit integer"
  end

(* Read an escape sequence after the backslash. Returns the raw bytes to append
   to a string, and the Unicode scalar value for a character literal. *)
let read_escape st =
  if st.i >= st.len then Ast.error (pos st) "this escape sequence is incomplete";
  let c = peek st in
  let simple cp str = advance_byte st; (str, cp) in
  match c with
  | 'n' -> simple 0x0A "\n"
  | 'r' -> simple 0x0D "\r"
  | 't' -> simple 0x09 "\t"
  | '\\' -> simple 0x5C "\\"
  | '"' -> simple 0x22 "\""
  | '\'' -> simple 0x27 "'"
  | '0' -> simple 0x00 "\000"
  | 'a' -> simple 0x07 "\007"
  | 'b' -> simple 0x08 "\008"
  | 'f' -> simple 0x0C "\012"
  | 'v' -> simple 0x0B "\011"
  | 'x' ->
      advance_byte st;
      if not (is_hex_digit (peek st) && is_hex_digit (peek_at st 1)) then
        Ast.error (pos st) "`\\x` needs exactly two hexadecimal digits, like `\\x41`";
      let h1 = hex_value (peek st) in
      let h2 = hex_value (peek_at st 1) in
      advance_byte st; advance_byte st;
      let cp = h1 * 16 + h2 in
      (String.make 1 (Char.chr cp), cp)
  | 'u' | 'U' ->
      let digits = if c = 'u' then 4 else 8 in
      advance_byte st;
      let cp = ref 0 in
      for k = 0 to digits - 1 do
        let ch = peek st in
        if not (is_hex_digit ch) then
          Ast.error (pos st)
            (Printf.sprintf "`\\%c` needs exactly %d hexadecimal digits" c digits);
        cp := !cp * 16 + hex_value ch;
        advance_byte st
      done;
      if !cp > 0x10FFFF || (!cp >= 0xD800 && !cp <= 0xDFFF) then
        Ast.error (pos st) "this Unicode escape is not a valid Unicode scalar value";
      (utf8_encode_cp !cp, !cp)
  | _ ->
      Ast.error (pos st)
        (Printf.sprintf "`\\%c` is not an escape sequence; use one of \\n \\r \\t \\\\ \\\" \\' \\0 \\xHH \\uHHHH \\UHHHHHHHH" c)

(* Skip a nested double-quoted string, including its interpolations. Current
   byte is the opening quote. *)
let rec skip_double_string st =
  advance_byte st; (* opening quote *)
  let loop = ref true in
  while !loop do
    if st.i >= st.len then Ast.error (pos st) "this string literal is not closed; add a closing `\"`";
    let c = peek st in
    if c = '"' then begin advance_byte st; loop := false end
    else if c = '\\' then begin advance_byte st; if st.i < st.len then advance_byte st end
    else if c = '{' && peek_at st 1 = '{' then begin advance_byte st; advance_byte st end
    else if c = '}' && peek_at st 1 = '}' then begin advance_byte st; advance_byte st end
    else if c = '{' then begin
      advance_byte st;
      skip_braced_expr st
    end
    else if c = '\n' || c = '\r' then
      Ast.error (pos st) "a string literal cannot cross a line; close it before the line break"
    else advance_byte st
  done

and skip_braced_expr st =
  let depth = ref 1 in
  while !depth > 0 do
    if st.i >= st.len then
      Ast.error (pos st) "string interpolation is missing its closing `}`";
    let c = peek st in
    if c = '{' then begin incr depth; advance_byte st end
    else if c = '}' then begin decr depth; advance_byte st end
    else if c = '"' then skip_double_string st
    else if c = '\'' then skip_char_literal st
    else if c = '`' then skip_raw_string st
    else if c = '/' && peek_at st 1 = '/' then begin
      advance_byte st; advance_byte st;
      while st.i < st.len && peek st <> '\n' && peek st <> '\r' do advance_byte st done
    end else if c = '/' && peek_at st 1 = '*' then begin
      advance_byte st; advance_byte st;
      let closed = ref false in
      while st.i < st.len && not !closed do
        if peek st = '*' && peek_at st 1 = '/' then begin
          advance_byte st; advance_byte st; closed := true
        end else advance_byte st
      done;
      if not !closed then Ast.error (pos st) "this block comment is not closed; add `*/`"
    end else advance_byte st
  done

and skip_char_literal st =
  advance_byte st; (* opening quote *)
  let closed = ref false in
  while st.i < st.len && not !closed do
    let c = peek st in
    if c = '\'' then begin advance_byte st; closed := true end
    else if c = '\\' then begin advance_byte st; if st.i < st.len then advance_byte st end
    else if c = '\n' || c = '\r' then
      Ast.error (pos st) "a character literal cannot cross a line; close it with `'`"
    else advance_byte st
  done;
  if not !closed then Ast.error (pos st) "this character literal is not closed; add `'`"

and skip_raw_string st =
  advance_byte st;
  let closed = ref false in
  while st.i < st.len && not !closed do
    if peek st = '`' then begin advance_byte st; closed := true end
    else advance_byte st
  done;
  if not !closed then Ast.error (pos st) "this raw string is not closed; add a closing backtick"

let scan_char st start_pos =
  advance_byte st; (* opening quote *)
  if st.i >= st.len then Ast.error start_pos "this character literal is not closed; add `'`";
  if peek st = '\'' then
    Ast.error start_pos "a character literal must contain exactly one character";
  let cp =
    if peek st = '\\' then begin
      advance_byte st;
      let _, cp = read_escape st in cp
    end else begin
      let c, n = decode_cp_at st.src st.i in
      if c = 10 || c = 13 then
        Ast.error start_pos "a character literal must stay on one line";
      advance_n st n; c
    end
  in
  if peek st <> '\'' then
    Ast.error (pos st) "a character literal must contain exactly one character before `'`";
  advance_byte st;
  Char cp

let scan_string st start_pos =
  advance_byte st; (* opening quote *)
  let buf = Buffer.create 32 in
  let frags = ref [] in
  let flush () =
    if Buffer.length buf > 0 then begin
      frags := RLit (Buffer.contents buf) :: !frags;
      Buffer.clear buf
    end
  in
  let loop = ref true in
  while !loop do
    if st.i >= st.len then
      Ast.error start_pos "this string literal is not closed; add a closing `\"`";
    let c = peek st in
    if c = '"' then begin
      advance_byte st;
      flush ();
      loop := false
    end else if c = '\n' || c = '\r' then
      Ast.error (pos st) "a string literal cannot cross a line; close it before the line break"
    else if c = '\\' then begin
      advance_byte st;
      let bytes, _ = read_escape st in
      Buffer.add_string buf bytes
    end else if c = '{' then begin
      if peek_at st 1 = '{' then begin
        advance_byte st; advance_byte st; Buffer.add_char buf '{'
      end else begin
        advance_byte st;
        flush ();
        let expr_start = pos st in
        let start_i = st.i in
        skip_braced_expr st;
        let end_i = st.i - 1 in (* position of closing } *)
        let sub = String.sub st.src start_i (end_i - start_i) in
        frags := RExpr (sub, expr_start) :: !frags
      end
    end else if c = '}' then begin
      if peek_at st 1 = '}' then begin
        advance_byte st; advance_byte st; Buffer.add_char buf '}'
      end else
        Ast.error (pos st) "a single `}` in a string is not allowed; write `}}` for a literal brace"
    end else begin
      Buffer.add_char buf c;
      advance_byte st
    end
  done;
  Str (List.rev !frags)

let scan_raw_string st start_pos =
  advance_byte st; (* opening backtick *)
  let buf = Buffer.create 32 in
  let closed = ref false in
  while st.i < st.len && not !closed do
    let c = peek st in
    if c = '`' then begin advance_byte st; closed := true end
    else if c = '\r' then begin
      if peek_at st 1 = '\n' then begin advance_byte st; advance_byte st end
      else advance_byte st;
      Buffer.add_char buf '\n'
    end else begin
      Buffer.add_char buf c;
      advance_byte st
    end
  done;
  if not !closed then Ast.error start_pos "this raw string is not closed; add a closing backtick";
  Raw (Buffer.contents buf)

let operators_longest =
  [ "<<="; ">>="; "..."; "..<"; "..="; "=>"; "->"; "=="; "!="; "<="; ">=";
    "+="; "-="; "*="; "/="; "%="; "&="; "|="; "^="; "<<"; ">>"; "&&"; "||";
    "++"; "--"; "::"; ":="; ".."; "<>"; "&^"; "<-" ]

let scan_operator st start_pos =
  let candidates =
    List.filter (fun op -> String.length op <= st.len - st.i
                           && String.sub st.src st.i (String.length op) = op)
      operators_longest
  in
  match candidates with
  | op :: _ when op <> "" ->
      let len = String.length op in
      advance_n st len;
      (match op with
       | ".." | "..<" | "..=" | "..." ->
           Ast.error start_pos
             (Printf.sprintf "`%s` is not X notation; use `until` (exclusive) or `through` (inclusive), and slices use `from ... until/through ...`" op)
       | "++" | "--" ->
           Ast.error start_pos
             (Printf.sprintf "X has no `%s`; write `x += 1` or `x -= 1`" op)
       | "&&" -> Ast.error start_pos "use the word `and` instead of `&&`"
       | "||" -> Ast.error start_pos "use the word `or` instead of `||`"
       | "<>" -> Ast.error start_pos "use `!=` for not-equal comparisons"
       | "::" -> Ast.error start_pos "use `.` instead of `::` to name a member"
       | ":=" -> Ast.error start_pos "X has no `:=`; declare a binding with `let name = value`"
       | "<-" -> Ast.error start_pos "use `channel.send(value)` and `channel.receive()` instead of `<-`"
       | "&^" -> Ast.error start_pos "X has no `&^` operator; combine `&` and `~` explicitly"
       | _ -> Op op)
  | _ ->
      let c = peek st in
      let single = "+-*/%<>=&|^~.,:;()[]{}" in
      if String.contains single c then begin
        advance_byte st;
        Op (String.make 1 c)
      end else if c = '!' then begin
        let p = pos st in
        advance_byte st;
        Ast.error p "use the word `not` instead of `!` (X keeps `!=` for not-equal)"
      end else if c = '\\' then begin
        let p = pos st in
        advance_byte st;
        Ast.error p "`\\` cannot appear outside a string or character literal"
      end else begin
        let cp, n = decode_cp_at st.src st.i in
        let p = pos st in
        advance_n st n;
        if cp > 127 && is_math_symbol cp then
          Ast.error p
            (Printf.sprintf "the mathematical symbol U+%04X is not part of the X notation; use %s"
               cp (math_hint cp))
        else
          Ast.error p
            (Printf.sprintf "this character (U+%04X) is not part of the X language here" cp)
      end

(* Shared scanner behind [tokenize_raw] and the comment-capturing entry
   points.  Every emitted token is paired with its byte span and ending line;
   comments are recorded separately when [capture_comments] is set.  Skipping
   comments and producing tokens is otherwise identical to the original
   single-pass scanner. *)
let scan_internal ~capture_comments src =
  let st = { src; len = String.length src; i = 0; line = 1; col = 1 } in
  (* Ignore an optional UTF-8 BOM. *)
  if st.len >= 3 && Char.code src.[0] = 0xEF && Char.code src.[1] = 0xBB && Char.code src.[2] = 0xBF
  then st.i <- 3;
  let tokens = ref [] in
  let comments = ref [] in
  let emit t start_i = tokens := (t, start_i, st.i, st.line) :: !tokens in
  let continue = ref true in
  while !continue do
    let p = pos st in
    let start_i = st.i in
    if st.i >= st.len then begin
      emit { kind = Eof; pos = p } start_i;
      continue := false
    end else begin
      let c = peek st in
      match c with
      | ' ' | '\t' | '\012' -> advance_byte st
      | '\n' ->
          advance_byte st;
          emit { kind = Newline; pos = p } start_i
      | '\r' ->
          advance_byte st;
          if st.i < st.len && peek st = '\n' then advance_byte st;
          emit { kind = Newline; pos = p } start_i
      | '/' when peek_at st 1 = '/' ->
          advance_byte st; advance_byte st;
          while st.i < st.len && peek st <> '\n' && peek st <> '\r' do advance_byte st done;
          if capture_comments then begin
            let text = String.sub src start_i (st.i - start_i) in
            let kind =
              if String.length text >= 3 && text.[2] = '/' then DocComment
              else LineComment
            in
            comments :=
              { ckind = kind; ctext = text; cpos = p; coffset = start_i;
                cend_offset = st.i; cend_line = st.line } :: !comments
          end
      | '/' when peek_at st 1 = '*' ->
          advance_byte st; advance_byte st;
          let closed = ref false in
          while st.i < st.len && not !closed do
            if peek st = '*' && peek_at st 1 = '/' then begin
              advance_byte st; advance_byte st; closed := true
            end else advance_byte st
          done;
          if not !closed then Ast.error p "this block comment is not closed; add `*/`";
          if capture_comments then begin
            let text = String.sub src start_i (st.i - start_i) in
            comments :=
              { ckind = BlockComment; ctext = text; cpos = p; coffset = start_i;
                cend_offset = st.i; cend_line = st.line } :: !comments
          end
      | '"' -> emit { kind = scan_string st p; pos = p } start_i
      | '\'' -> emit { kind = scan_char st p; pos = p } start_i
      | '`' -> emit { kind = scan_raw_string st p; pos = p } start_i
      | '0' .. '9' -> emit { kind = scan_number st p; pos = p } start_i
      | _ ->
          let cp, _ = decode_cp_at st.src st.i in
          if ident_start_cp cp then emit { kind = scan_identifier st; pos = p } start_i
          else emit { kind = scan_operator st p; pos = p } start_i
    end
  done;
  (List.rev !tokens, List.rev !comments)

let tokenize_raw src =
  let spans, _ = scan_internal ~capture_comments:false src in
  List.map (fun (t, _, _, _) -> t) spans

let can_end_statement tok prev_prev_prev_keyword_after_dot =
  match tok.kind with
  | Ident _ | Int _ | Float _ | Char _ | Str _ | Raw _ | Underscore -> true
  | Kw k ->
      List.mem k [ "true"; "false"; "none"; "self"; "return"; "break"; "continue"; "any" ]
      || prev_prev_prev_keyword_after_dot
  | Op ")" | Op "]" | Op "}" -> true
  | _ -> false

let layout raw_tokens =
  let arr = Array.of_list raw_tokens in
  let n = Array.length arr in
  let out = ref [] in
  let paren_depth = ref 0 in
  (* Brace blocks (function bodies, if/while bodies and map literals) restore
     statement layout for their contents even when they appear inside call
     parentheses, e.g. an anonymous function passed as a call argument. *)
  let brace_stack = ref [] in
  let prev_sig = ref None in
  let prev2_sig = ref None in
  let last_emitted_was_sep = ref false in
  let emit t =
    out := t :: !out;
    (match t.kind with
     | Sep -> last_emitted_was_sep := true
     | Eof -> ()
     | _ -> last_emitted_was_sep := false)
  in
  let emit_sep p =
    if not !last_emitted_was_sep then emit { kind = Sep; pos = p }
  in
  let append_significant t =
    emit t;
    prev2_sig := !prev_sig;
    prev_sig := Some t
  in
  let i = ref 0 in
  while !i < n do
    let t = arr.(!i) in
    (match t.kind with
     | Newline ->
         if !paren_depth > 0 then ()
         else begin
           match !prev_sig with
           | None -> ()
           | Some p ->
               let after_dot =
                 match !prev2_sig with Some pp -> pp.kind = Op "." | None -> false
               in
               if can_end_statement p after_dot then begin
                 (* Look ahead past line breaks for the `}` + else/catch/finally exception. *)
                 let j = ref (!i + 1) in
                 while !j < n && arr.(!j).kind = Newline do incr j done;
                 let next_kind = if !j < n then arr.(!j).kind else Eof in
                 let continuation =
                   (match p.kind with Op "}" -> true | _ -> false)
                   && (match next_kind with
                       | Kw ("else" | "catch" | "finally") -> true
                       | _ -> false)
                 in
                 if not continuation then emit_sep t.pos
               end
         end
     | Op ";" -> emit_sep t.pos
     | Op "(" ->
         incr paren_depth;
         append_significant t
     | Op "[" ->
         incr paren_depth;
         append_significant t
     | Op ")" | Op "]" ->
         if !paren_depth > 0 then decr paren_depth;
         append_significant t
     | Op "{" ->
         brace_stack := !paren_depth :: !brace_stack;
         paren_depth := 0;
         append_significant t
     | Op "}" ->
         (match !brace_stack with
          | d :: rest -> brace_stack := rest; paren_depth := d
          | [] -> ());
         append_significant t
     | Eof ->
         emit t
     | _ -> append_significant t);
    incr i
  done;
  List.rev !out

let lex src = layout (tokenize_raw src)

(* Raw tokens with byte spans plus all comments in source order. *)
let scan_source src =
  let spans, comments = scan_internal ~capture_comments:true src in
  let spans =
    List.map
      (fun (t, s, e, el) ->
        { ts_token = t; ts_start = s; ts_end = e; ts_end_line = el })
      spans
  in
  (spans, comments)

(* Layout tokens (identical to [lex]) together with the captured comments. *)
let lex_with_comments src =
  let spans, comments = scan_internal ~capture_comments:true src in
  let raw = List.map (fun (t, _, _, _) -> t) spans in
  (layout raw, comments)

let lex_expression_sub src pos =
  let base_line = pos.Ast.line in
  let base_col = pos.Ast.col in
  let toks = lex src in
  List.map (fun t ->
    match t.kind with
    | Sep when t.pos.line = 1 && t.pos.col = 1 -> { t with pos = pos }
    | _ ->
        { t with pos = { Ast.line = base_line + t.pos.line - 1;
                         col = if t.pos.line = 1 then base_col + t.pos.col - 1 else t.pos.col } })
    toks
