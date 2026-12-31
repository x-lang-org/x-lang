(* Minimal JSON diagnostics rendering for `x check`, `x build`, `x vet` and
   `x test --json`.

   The diagnostic object is documented in `doc/x-diagnostics-schema.md`
   (schema v1).  The five legacy fields (`file`, `line`, `column`, `severity`,
   `message`) keep their names, types and order; `code` and `category` are
   always present, and `help`, `related`, `notes`, `end_line`, `end_column`
   are optional and omitted when empty/unknown. *)

type related = {
  r_file : string;
  r_line : int;
  r_column : int;
  r_message : string;
}

type diagnostic = {
  file : string;
  line : int;
  column : int;
  severity : string;
  message : string;
  code : string;
  category : string;
  help : string option;
  related : related list;
  notes : string list;
  end_line : int option;
  end_column : int option;
}

(* Raw constructors.  CLI call sites normally use [Xdiag.error_diag] or
   [Xdiag.warning_diag], which classify the message into a stable code. *)
let error_diag ?(code = "XINT999") ?(category = "internal") ?help
    ?(related = []) ?(notes = []) ?end_line ?end_column ~file ~line ~column
    ~message =
  {
    file;
    line;
    column;
    severity = "error";
    message;
    code;
    category;
    help;
    related;
    notes;
    end_line;
    end_column;
  }

let make_diag ~severity ~file ~line ~column ~message ~code ~category ?help
    ?(related = []) ?(notes = []) ?end_line ?end_column () =
  {
    file;
    line;
    column;
    severity;
    message;
    code;
    category;
    help;
    related;
    notes;
    end_line;
    end_column;
  }

let escape s =
  let b = Buffer.create (String.length s + 16) in
  String.iter
    (fun c ->
       match c with
       | '"' -> Buffer.add_string b "\\\""
       | '\\' -> Buffer.add_string b "\\\\"
       | '\n' -> Buffer.add_string b "\\n"
       | '\r' -> Buffer.add_string b "\\r"
       | '\t' -> Buffer.add_string b "\\t"
       | '\b' -> Buffer.add_string b "\\b"
       | '\012' -> Buffer.add_string b "\\f"
       | c when Char.code c < 0x20 ->
           Buffer.add_string b (Printf.sprintf "\\u%04x" (Char.code c))
       | c -> Buffer.add_char b c)
    s;
  Buffer.contents b

let related_json r =
  Printf.sprintf
    "{\"file\":\"%s\",\"line\":%d,\"column\":%d,\"message\":\"%s\"}"
    (escape r.r_file) r.r_line r.r_column (escape r.r_message)

let diagnostic_json d =
  let b = Buffer.create 192 in
  Buffer.add_string b
    (Printf.sprintf
       "{\"file\":\"%s\",\"line\":%d,\"column\":%d,\"severity\":\"%s\",\"message\":\"%s\",\"code\":\"%s\",\"category\":\"%s\""
       (escape d.file) d.line d.column (escape d.severity) (escape d.message)
       (escape d.code) (escape d.category));
  (match d.help with
   | Some h when h <> "" ->
       Buffer.add_string b
         (Printf.sprintf ",\"help\":\"%s\"" (escape h))
   | _ -> ());
  if d.related <> [] then begin
    Buffer.add_string b ",\"related\":[";
    Buffer.add_string b
      (String.concat "," (List.map related_json d.related));
    Buffer.add_char b ']'
  end;
  if d.notes <> [] then begin
    Buffer.add_string b ",\"notes\":[";
    Buffer.add_string b
      (String.concat "," (List.map (fun n -> "\"" ^ escape n ^ "\"") d.notes));
    Buffer.add_char b ']'
  end;
  (match (d.end_line, d.end_column) with
   | Some el, Some ec ->
       Buffer.add_string b
         (Printf.sprintf ",\"end_line\":%d,\"end_column\":%d" el ec)
   | _ -> ());
  Buffer.add_char b '}';
  Buffer.contents b

let render ~ok diagnostics =
  let items = String.concat "," (List.map diagnostic_json diagnostics) in
  Printf.sprintf "{\"ok\":%s,\"diagnostics\":[%s]}\n"
    (if ok then "true" else "false") items

(* Minimal helpers for fixed-shape single-object JSON output (`x bench`,
   `x profile`).  Field order is preserved so output is deterministic. *)

let string_json s = "\"" ^ escape s ^ "\""
let bool_json b = if b then "true" else "false"
let int_json n = string_of_int n

let float_json f =
  match classify_float f with
  | FP_nan | FP_infinite -> "0.0"
  | _ -> Printf.sprintf "%.1f" f

let array_json items = "[" ^ String.concat "," items ^ "]"

let render_object fields =
  let body =
    String.concat ","
      (List.map (fun (key, value) -> string_json key ^ ":" ^ value) fields)
  in
  "{" ^ body ^ "}\n"
