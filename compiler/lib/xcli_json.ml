(* Minimal JSON diagnostics rendering for `x check` and `x build --json`. *)

type diagnostic = {
  file : string;
  line : int;
  column : int;
  severity : string;
  message : string;
}

let error_diag ~file ~line ~column ~message =
  { file; line; column; severity = "error"; message }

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

let diagnostic_json d =
  Printf.sprintf
    "{\"file\":\"%s\",\"line\":%d,\"column\":%d,\"severity\":\"%s\",\"message\":\"%s\"}"
    (escape d.file) d.line d.column (escape d.severity) (escape d.message)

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
