(* Shared helpers for the X toolchain drivers: `x cc/ar/nm/objdump/strip`,
   `x go ...`, `x zig ...`, `x cargo/rustc/rustfmt/clippy/rustdoc`.
   Pure-X mirror: compiler/stage1/src/stage1_toolchain_util.x. *)

let read_file = Xcli_util.read_file
let write_file = Xcli_util.write_file
let exists = Xcli_util.exists
let is_dir = Xcli_util.is_dir
let is_file = Xcli_util.is_file

let starts_with = Xcli_util.has_prefix
let ends_with = Xcli_util.has_suffix
let contains = Xcli_util.contains_substring

let trim = String.trim

let split_lines text =
  let text = Xcli_util.normalize_newlines text in
  let lines = String.split_on_char '\n' text in
  match List.rev lines with "" :: rest -> List.rev rest | _ -> lines

let split_ws s =
  let n = String.length s in
  let out = ref [] in
  let buf = Buffer.create 16 in
  let flush () =
    if Buffer.length buf > 0 then begin
      out := Buffer.contents buf :: !out;
      Buffer.clear buf
    end
  in
  for i = 0 to n - 1 do
    match s.[i] with
    | ' ' | '\t' | '\r' | '\n' -> flush ()
    | c -> Buffer.add_char buf c
  done;
  flush ();
  List.rev !out

let join sep xs = String.concat sep xs

let repeat s n =
  let b = Buffer.create (String.length s * max 0 n) in
  for _ = 1 to n do
    Buffer.add_string b s
  done;
  Buffer.contents b

let pad_left s width pad =
  let n = String.length s in
  if n >= width then s else repeat pad (width - n) ^ s

let pad_right s width pad =
  let n = String.length s in
  if n >= width then s else s ^ repeat pad (width - n)

let parse_int_opt s =
  let s = String.trim s in
  if s = "" then None
  else
    match int_of_string_opt s with
    | Some v -> Some v
    | None -> None

let hex_digits = "0123456789abcdef"

let hex_of_bytes s =
  let b = Buffer.create (String.length s * 2) in
  String.iter
    (fun c ->
       let v = Char.code c in
       Buffer.add_char b hex_digits.[(v lsr 4) land 15];
       Buffer.add_char b hex_digits.[v land 15])
    s;
  Buffer.contents b

let hex_upper_of_int v =
  Printf.sprintf "%X" v

let byte_at s i = if i >= 0 && i < String.length s then Char.code s.[i] else 0

let u16_le s i = byte_at s i lor (byte_at s (i + 1) lsl 8)
let u32_le s i =
  byte_at s i lor (byte_at s (i + 1) lsl 8) lor (byte_at s (i + 2) lsl 16)
  lor (byte_at s (i + 3) lsl 24)

let i32_le s i =
  let v = u32_le s i in
  if v land 0x80000000 <> 0 then v - 0x100000000 else v

let u64_le s i =
  let lo = u32_le s i and hi = u32_le s (i + 4) in
  (hi lsl 32) lor lo

let u16_be s i = (byte_at s i lsl 8) lor byte_at s (i + 1)

let u32_be s i =
  (byte_at s i lsl 24) lor (byte_at s (i + 1) lsl 16)
  lor (byte_at s (i + 2) lsl 8) lor byte_at s (i + 3)

let u64_be s i =
  let hi = u32_be s i and lo = u32_be s (i + 4) in
  (hi lsl 32) lor lo

let cstring_at s off limit =
  if off < 0 || off >= limit then ""
  else
    let b = Buffer.create 16 in
    let i = ref off in
    while !i < limit && s.[!i] <> '\000' do
      Buffer.add_char b s.[!i];
      incr i
    done;
    Buffer.contents b

let basename p =
  let p = Xcli_util.normalize_slashes p in
  match String.rindex_opt p '/' with
  | Some i -> String.sub p (i + 1) (String.length p - i - 1)
  | None -> p

let dirname p =
  let p = Xcli_util.normalize_slashes p in
  match String.rindex_opt p '/' with
  | Some 0 -> "/"
  | Some i -> String.sub p 0 i
  | None -> "."

let join_path a b =
  if a = "" || a = "." then b
  else if ends_with ~suffix:"/" a then a ^ b
  else a ^ "/" ^ b

let replace_all ~sub ~by s =
  if sub = "" then s
  else
    let b = Buffer.create (String.length s) in
    let n = String.length s and m = String.length sub in
    let i = ref 0 in
    while !i < n do
      if !i + m <= n && String.sub s !i m = sub then begin
        Buffer.add_string b by;
        i := !i + m
      end else begin
        Buffer.add_char b s.[!i];
        incr i
      end
    done;
    Buffer.contents b

let fail_usage ~cmd msg =
  Printf.eprintf "x %s: %s\n%s\n" cmd msg (Xcli_help.for_command cmd);
  exit 2

let fail_io ~cmd msg =
  Printf.eprintf "x %s: %s\n" cmd msg;
  exit 2

let fail_code ~cmd ~code msg =
  Printf.eprintf "x %s: %s\n" cmd msg;
  exit code

let json_string = Xcli_json.string_json
let json_bool = Xcli_json.bool_json
let json_int = Xcli_json.int_json
let json_array = Xcli_json.array_json
let json_object = Xcli_json.render_object

let json_strings xs = json_array (List.map json_string xs)

(* ---- host process helpers ---------------------------------------------- *)

let path_sep_char = if Sys.win32 then ';' else ':'

let split_path_list s =
  String.split_on_char path_sep_char s |> List.filter (fun x -> x <> "")

let pathext_list () =
  match Sys.getenv_opt "PATHEXT" with
  | Some v when String.trim v <> "" ->
      String.split_on_char ';' v
      |> List.filter (fun x -> x <> "")
      |> List.map String.lowercase_ascii
  | _ -> [ ".com"; ".exe"; ".bat"; ".cmd" ]

let has_path_sep s =
  String.contains s '/' || (Sys.win32 && String.contains s '\\')

let which prog =
  if prog = "" then None
  else if has_path_sep prog then
    if is_file prog then Some prog else None
  else
    let dirs = split_path_list (try Sys.getenv "PATH" with Not_found -> "") in
    let exts =
      if Sys.win32 then
        let base = String.lowercase_ascii prog in
        if List.exists (fun e -> ends_with ~suffix:e base) (pathext_list ()) then
          "" :: pathext_list ()
        else pathext_list () @ [ "" ]
      else [ "" ]
    in
    let rec search = function
      | [] -> None
      | d :: rest ->
          let rec try_ext = function
            | [] -> search rest
            | e :: es ->
                let cand = join_path d (prog ^ e) in
                if is_file cand then Some cand else try_ext es
          in
          try_ext exts
    in
    search dirs

let wait_code pid =
  let _, status = Unix.waitpid [] pid in
  match status with
  | Unix.WEXITED c -> c
  | Unix.WSIGNALED s -> 128 + s
  | Unix.WSTOPPED s -> 128 + s

(* Run [prog args] with inherited stdio; returns the exit code.  Raises
   [Failure] when the program cannot be started. *)
let run_inherit prog args =
  let argv = Array.of_list (prog :: args) in
  try
    let pid = Unix.create_process prog argv Unix.stdin Unix.stdout Unix.stderr in
    wait_code pid
  with Unix.Unix_error (e, _, _) ->
    raise (Failure (Printf.sprintf "cannot run `%s`: %s" prog (Unix.error_message e)))

(* Run [prog args] with captured output (stdin closed). *)
let run_capture ?(timeout = 300.0) prog args =
  try
    let r = Xcli_util.run_capture ~timeout prog args in
    (r.exit_code, r.stdout, r.stderr, r.timed_out)
  with
  | Unix.Unix_error (e, _, _) ->
      (127, "", Printf.sprintf "cannot run `%s`: %s" prog (Unix.error_message e), false)
  | Sys_error msg -> (127, "", Printf.sprintf "cannot run `%s`: %s" prog msg, false)

let command_line prog args =
  String.concat " " (prog :: List.map (fun a ->
      if a = "" || String.contains a ' ' then "\"" ^ a ^ "\"" else a) args)

(* Forward [args] to host tool [prog]; returns the exit code.  When the tool
   is missing, prints a clear diagnostic and returns 2. *)
let forward ~cmd ~tool prog args =
  match which prog with
  | None ->
      Printf.eprintf "x %s: host tool `%s` not found on PATH (needed for %s)\n"
        cmd prog tool;
      2
  | Some _ -> (
      try run_inherit prog args
      with Failure msg ->
        Printf.eprintf "x %s: %s\n" cmd msg;
        2)

(* ---- basic Itanium C++ demangler (common subset) ----------------------- *)

let demangle_itanium name =
  let n = String.length name in
  if n < 3 || String.sub name 0 2 <> "_Z" then name
  else
    let pos = ref 2 in
    let parse_ident () =
      let start = !pos in
      while !pos < n && name.[!pos] >= '0' && name.[!pos] <= '9' do
        incr pos
      done;
      if !pos = start then None
      else
        let len = int_of_string (String.sub name start (!pos - start)) in
        if !pos + len > n then None
        else begin
          let s = String.sub name !pos len in
          pos := !pos + len;
          Some s
        end
    in
    let rec parse_name () =
      if !pos < n && name.[!pos] = 'N' then begin
        incr pos;
        let parts = ref [] in
        while !pos < n && name.[!pos] <> 'E' do
          match parse_ident () with
          | Some id -> parts := id :: !parts
          | None -> pos := n
        done;
        if !pos < n then incr pos;
        Some (String.concat "::" (List.rev !parts))
      end else parse_ident ()
    in
    let prim = function
      | 'v' -> "void"
      | 'b' -> "bool"
      | 'c' -> "char"
      | 'a' -> "signed char"
      | 'h' -> "unsigned char"
      | 's' -> "short"
      | 't' -> "unsigned short"
      | 'i' -> "int"
      | 'j' -> "unsigned int"
      | 'l' -> "long"
      | 'm' -> "unsigned long"
      | 'x' -> "long long"
      | 'y' -> "unsigned long long"
      | 'f' -> "float"
      | 'd' -> "double"
      | 'e' -> "long double"
      | 'w' -> "wchar_t"
      | 'z' -> "..."
      | _ -> "?"
    in
    match parse_name () with
    | None -> name
    | Some base ->
        let args = ref [] in
        let ok = ref true in
        while !pos < n && !ok do
          let c = name.[!pos] in
          if c = 'P' || c = 'R' || c = 'K' || c = 'O' then begin
            incr pos;
            if !pos < n then begin
              args := (prim name.[!pos] ^ "*") :: !args;
              incr pos
            end else ok := false
          end else if c = 'i' || c = 'j' || c = 'l' || c = 'm' || c = 'x'
                      || c = 'y' || c = 'f' || c = 'd' || c = 'e' || c = 'b'
                      || c = 'c' || c = 'a' || c = 'h' || c = 's' || c = 't'
                      || c = 'v' || c = 'w' || c = 'z' then begin
            args := prim c :: !args;
            incr pos
          end else ok := false
        done;
        if not !ok then name
        else base ^ "(" ^ String.concat ", " (List.rev !args) ^ ")"

let sanitize_module_path raw =
  let b = Buffer.create (String.length raw) in
  String.iter
    (fun c ->
       if (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9')
          || c = '-' || c = '_' || c = '.' || c = '/' then Buffer.add_char b c
       else Buffer.add_char b '-')
    raw;
  let s = Buffer.contents b in
  if s = "" then "example.com/module" else s

(* CRC-32 (IEEE 802.3, reflected polynomial 0xEDB88320) used for Zig package
   fingerprints (std.hash.Crc32) and archive checks. *)
let crc32_string s =
  let crc = ref 0xFFFFFFFF in
  String.iter
    (fun c ->
       crc := !crc lxor Char.code c;
       for _ = 0 to 7 do
         if !crc land 1 <> 0 then crc := (!crc lsr 1) lxor 0xEDB88320
         else crc := !crc lsr 1
       done)
    s;
  (!crc lxor 0xFFFFFFFF) land 0xFFFFFFFF
