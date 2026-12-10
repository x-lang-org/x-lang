(** X-Base (XCA2 section 5.1): shared identifiers, spans, diagnostics,
    hashing and a source map.  This library depends on nothing else in the
    compiler, exactly as ADR / section 7.3 prescribes ("x-base is the only
    root").  No IO is performed here except turning values into strings;
    all mutable state lives in an explicit [session]-style record, never in
    globals (section 5.1.3). *)

(** {1 Identifiers and spans} *)

type file_id = int
(** Source file handle.  0 is the primary crate in a session. *)

type span = {
  file : file_id;
  start : int; (** inclusive byte offset *)
  end_ : int; (** exclusive byte offset *)
}

let dummy_span : span = { file = 0; start = 0; end_ = 0 }

let span_len (s : span) : int = max 0 (s.end_ - s.start)

let span_union (a : span) (b : span) : span =
  if a.file = b.file then
    { file = a.file; start = min a.start b.start; end_ = max a.end_ b.end_ }
  else a

type crate_id = int
type def_id = { krate : crate_id; index : int }
type local_def_id = int

let def_id_to_int (d : def_id) : int = d.index

(** {1 Symbol interner} *)

type interner = {
  tbl : (string, int) Hashtbl.t;
  mutable names_rev : string list; (** most recent first *)
  mutable count : int;
}

let create_interner () : interner =
  { tbl = Hashtbl.create 63; names_rev = []; count = 0 }

(** Return the stable session-local id for [s], interning it if new. *)
let intern (t : interner) (s : string) : int =
  match Hashtbl.find_opt t.tbl s with
  | Some id -> id
  | None ->
      let id = t.count in
      t.count <- id + 1;
      Hashtbl.replace t.tbl s id;
      t.names_rev <- s :: t.names_rev;
      id

let symbol_name (t : interner) (id : int) : string =
  (* names_rev is most-recent-first: id 0 is the last element *)
  let target = t.count - 1 - id in
  let rec nth i = function
    | [] -> "<symbol " ^ string_of_int id ^ ">"
    | x :: _ when i = target -> x
    | _ :: rest -> nth (i + 1) rest
  in
  nth 0 t.names_rev

let interner_size (t : interner) : int = t.count

(** {1 Hashing: FNV-1a 64 (section 5.1.1)} *)

let fnv_offset : Int64.t = 0xcbf29ce484222325L
let fnv_prime : Int64.t = 0x100000001b3L

let fnv1a (s : string) : Int64.t =
  let h = ref fnv_offset in
  String.iter
    (fun c ->
      h := Int64.mul (Int64.logxor !h (Int64.of_int (Char.code c))) fnv_prime)
    s;
  !h

let fnv1a_bytes (b : bytes) : Int64.t =
  let h = ref fnv_offset in
  for i = 0 to Bytes.length b - 1 do
    h :=
      Int64.mul (Int64.logxor !h (Int64.of_int (Char.code (Bytes.get b i)))) fnv_prime
  done;
  !h

let hash_hex (h : Int64.t) : string =
  Printf.sprintf "%016Lx" (Int64.logand h 0xffffffffffffffffL)

let content_hash (s : string) : string = hash_hex (fnv1a s)

(** Deterministic ordering helper: output order must never depend on
    [Hashtbl] iteration order (section 5.1.1). *)
let sort_strings (xs : string list) : string list = List.sort String.compare xs

(** {1 Source map / line index} *)

type source_map = {
  mutable texts : (file_id, string) Hashtbl.t;
  mutable starts_cache : (file_id, int array) Hashtbl.t;
}

let create_source_map () : source_map =
  { texts = Hashtbl.create 17; starts_cache = Hashtbl.create 17 }

let add_source (m : source_map) (file : file_id) (text : string) : unit =
  Hashtbl.replace m.texts file text;
  Hashtbl.remove m.starts_cache file

let source_text (m : source_map) (file : file_id) : string option =
  Hashtbl.find_opt m.texts file

let line_starts (m : source_map) (file : file_id) : int array =
  match Hashtbl.find_opt m.starts_cache file with
  | Some a -> a
  | None ->
      let text =
        match Hashtbl.find_opt m.texts file with Some t -> t | None -> ""
      in
      let starts = ref [ 0 ] in
      String.iteri
        (fun i c -> if c = '\n' then starts := (i + 1) :: !starts)
        text;
      let a = Array.of_list (List.rev !starts) in
      Hashtbl.replace m.starts_cache file a;
      a

(** 1-based [(line, column)] of a byte [offset], by binary search. *)
let line_col (m : source_map) (file : file_id) (offset : int) : int * int =
  let starts = line_starts m file in
  let lo = ref 0 and hi = ref (Array.length starts - 1) in
  while !lo < !hi do
    let mid = (!lo + !hi + 1) / 2 in
    if starts.(mid) <= offset then lo := mid else hi := mid - 1
  done;
  let line = !lo + 1 in
  let col = offset - starts.(!lo) + 1 in
  (line, col)

let span_line_col (m : source_map) (s : span) : int * int =
  line_col m s.file s.start

(** {1 Diagnostics (section 5.1.2): diagnostics are data} *)

type severity = Sev_error | Sev_warning | Sev_note | Sev_help

let severity_to_string = function
  | Sev_error -> "error"
  | Sev_warning -> "warning"
  | Sev_note -> "note"
  | Sev_help -> "help"

type label = { label_span : span; label_text : string }

type suggestion = {
  sugg_span : span;
  sugg_text : string;
  sugg_applicable : bool;
}

type diagnostic = {
  code : string; (** stable code, e.g. "E0308" *)
  severity : severity;
  message : string;
  labels : label list;
  notes : string list;
  suggestions : suggestion list;
}

let make_diag ?(labels = []) ?(notes = []) ?(suggestions = []) ~code ~severity
    ~message () : diagnostic =
  { code; severity; message; labels; notes; suggestions }

let error_diag ~code ~message ?span () : diagnostic =
  let labels =
    match span with
    | Some s -> [ { label_span = s; label_text = "" } ]
    | None -> []
  in
  make_diag ~code ~severity:Sev_error ~message ~labels ()

let json_escape (s : string) : string =
  let b = Buffer.create (String.length s + 8) in
  String.iter
    (fun c ->
      match c with
      | '"' -> Buffer.add_string b "\\\""
      | '\\' -> Buffer.add_string b "\\\\"
      | '\n' -> Buffer.add_string b "\\n"
      | '\r' -> Buffer.add_string b "\\r"
      | '\t' -> Buffer.add_string b "\\t"
      | c when Char.code c < 32 ->
          Buffer.add_string b (Printf.sprintf "\\u%04x" (Char.code c))
      | c -> Buffer.add_char b c)
    s;
  Buffer.contents b

(** JSON rendering shared with the human rendering (section 5.1.2). The
    schema is stable and additive (ADR-014). *)
let diagnostic_to_json (m : source_map) (d : diagnostic) : string =
  let range_json (s : span) =
    let line, col = span_line_col m s in
    Printf.sprintf
      "{\"file\":%d,\"start\":%d,\"end\":%d,\"line\":%d,\"column\":%d}" s.file
      s.start s.end_ line col
  in
  let labels =
    String.concat ","
      (List.map
         (fun l ->
           Printf.sprintf "{\"span\":%s,\"text\":\"%s\"}"
             (range_json l.label_span)
             (json_escape l.label_text))
         d.labels)
  in
  let notes =
    String.concat ","
      (List.map (fun n -> "\"" ^ json_escape n ^ "\"") d.notes)
  in
  let suggs =
    String.concat ","
      (List.map
         (fun s ->
           Printf.sprintf "{\"span\":%s,\"text\":\"%s\",\"applicable\":%s}"
             (range_json s.sugg_span)
             (json_escape s.sugg_text)
             (if s.sugg_applicable then "true" else "false"))
         d.suggestions)
  in
  Printf.sprintf
    "{\"code\":\"%s\",\"severity\":\"%s\",\"message\":\"%s\",\"labels\":[%s],\
     \"notes\":[%s],\"suggestions\":[%s]}"
    (json_escape d.code)
    (severity_to_string d.severity)
    (json_escape d.message) labels notes suggs

let diagnostics_to_json (m : source_map) (ds : diagnostic list) : string =
  "[" ^ String.concat "," (List.map (diagnostic_to_json m) ds) ^ "]"

(** Human rendering. Must never panic; on any odd input it degrades to the
    plain message (section 5.1.3). *)
let render_diagnostic (m : source_map) (d : diagnostic) : string =
  let where =
    match d.labels with
    | [] -> ""
    | l :: _ ->
        let line, col = span_line_col m l.label_span in
        Printf.sprintf ":%d:%d" line col
  in
  let b = Buffer.create 128 in
  Buffer.add_string b
    (Printf.sprintf "%s[%s]: %s" (severity_to_string d.severity) d.code
       d.message);
  Buffer.add_string b where;
  List.iter
    (fun l ->
      if l.label_text <> "" then
        Buffer.add_string b ("\n  = " ^ l.label_text))
    d.labels;
  List.iter (fun n -> Buffer.add_string b ("\n  = note: " ^ n)) d.notes;
  List.iter
    (fun s ->
      Buffer.add_string b
        (Printf.sprintf "\n  = help%s: %s" (if s.sugg_applicable then "" else " (maybe)") s.sugg_text))
    d.suggestions;
  Buffer.contents b

let has_errors (ds : diagnostic list) : bool =
  List.exists (fun d -> d.severity = Sev_error) ds
