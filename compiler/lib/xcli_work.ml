(* `x.work` workspace manifests and the `x work` command group.

   x.work is line-oriented UTF-8 text with `use <dir>` directives, `//`
   comments and blank lines.  Each path is a single token (no whitespace);
   paths are stored with `/` separators. *)

let header = "// x.work \226\128\148 workspace module list"

let is_option tok = String.length tok > 0 && tok.[0] = '-'

let strip_comment line =
  let n = String.length line in
  let rec loop i =
    if i + 1 >= n then line
    else if
      line.[i] = '/' && line.[i + 1] = '/'
      && (i = 0 || line.[i - 1] = ' ' || line.[i - 1] = '\t')
    then String.sub line 0 i
    else loop (i + 1)
  in
  loop 0

let words_of_line s =
  let n = String.length s in
  let is_ws c = c = ' ' || c = '\t' in
  let rec skip i = if i < n && is_ws s.[i] then skip (i + 1) else i in
  let rec take j = if j < n && not (is_ws s.[j]) then take (j + 1) else j in
  let rec loop i acc =
    let i = skip i in
    if i >= n then List.rev acc
    else
      let j = take i in
      loop j (String.sub s i (j - i) :: acc)
  in
  loop 0 []

let contains_whitespace s =
  let n = String.length s in
  let rec loop i =
    if i >= n then false
    else
      match s.[i] with
      | ' ' | '\t' | '\n' | '\r' -> true
      | _ -> loop (i + 1)
  in
  loop 0

let normalize_dir_token d =
  Xcli_util.strip_trailing_seps (Xcli_util.normalize_slashes d)

let validate_dir_token d =
  if d = "" then Error "use directory must not be empty"
  else if contains_whitespace d then
    Error "use directory must not contain whitespace"
  else Ok (normalize_dir_token d)

let parse_string text =
  let lines = Xcli_util.split_lines text in
  let err lineno msg = Error (Printf.sprintf "x.work:%d: error: %s" lineno msg) in
  let dirs = ref [] in
  let rec loop idx = function
    | [] -> Ok (List.rev !dirs)
    | raw :: rest -> (
        let lineno = idx + 1 in
        let line = String.trim (strip_comment raw) in
        if line = "" then loop (idx + 1) rest
        else
          match words_of_line line with
          | [] -> loop (idx + 1) rest
          | "use" :: args -> (
              match args with
              | [ d ] -> (
                  match validate_dir_token d with
                  | Ok d' ->
                      dirs := d' :: !dirs;
                      loop (idx + 1) rest
                  | Error msg -> err lineno msg)
              | [] -> err lineno "missing directory after `use`"
              | extra :: _ ->
                  err lineno
                    (Printf.sprintf "unexpected token `%s` after use directory"
                       extra))
          | word :: _ ->
              err lineno (Printf.sprintf "unknown directive `%s`" word))
  in
  loop 0 lines

let render dirs =
  let b = Buffer.create 64 in
  Buffer.add_string b header;
  Buffer.add_char b '\n';
  if dirs <> [] then begin
    Buffer.add_char b '\n';
    List.iter
      (fun d ->
         Buffer.add_string b ("use " ^ d);
         Buffer.add_char b '\n')
      dirs
  end;
  Buffer.contents b

let load_file path =
  try
    let text = Xcli_util.read_file path in
    parse_string text
  with Sys_error msg ->
    Error (Printf.sprintf "x.work: error: cannot read `%s`: %s" path msg)

let resolve_dir ~root raw =
  let p =
    if Filename.is_relative raw then Filename.concat root raw else raw
  in
  Xcli_util.collapse_path (Xcli_util.normalize_slashes p)

let key_of ~root token =
  let p = resolve_dir ~root token in
  if Sys.win32 then String.lowercase_ascii p else p

let check_module_dir ~root raw =
  let resolved = resolve_dir ~root raw in
  if not (Xcli_util.is_dir resolved) then
    Error (Printf.sprintf "module directory `%s` does not exist" raw)
  else if not (Xcli_util.is_file (Filename.concat resolved "x.mod")) then
    Error (Printf.sprintf "module directory `%s` does not contain x.mod" raw)
  else Ok resolved

let dedupe ~root tokens =
  let seen = Hashtbl.create 8 in
  List.filter
    (fun tok ->
       let k = key_of ~root tok in
       if Hashtbl.mem seen k then false
       else begin
         Hashtbl.replace seen k ();
         true
       end)
    tokens

let find_work_from_cwd () =
  let start = Xcli_util.absolute_posix (Sys.getcwd ()) in
  let rec loop = function
    | [] -> None
    | d :: rest ->
        let f = Filename.concat d "x.work" in
        if Xcli_util.exists f then Some (f, d) else loop rest
  in
  loop (Xcli_util.ancestors_abs start)

(* Resolve an x.work located in [root_dir] into its module directories.
   Returns (work_file, root_dir, module_dirs) with absolute POSIX paths. *)
let workspace_roots_from_dir root_dir =
  let root = Xcli_util.collapse_path (Xcli_util.normalize_slashes root_dir) in
  let work_file = Filename.concat root "x.work" in
  if not (Xcli_util.is_file work_file) then
    Error (Printf.sprintf "x.work: error: `%s` does not exist" work_file)
  else
    match load_file work_file with
    | Error msg -> Error msg
    | Ok dirs ->
        let dirs = dedupe ~root dirs in
        let rec resolve acc = function
          | [] -> Ok (List.rev acc)
          | d :: rest -> (
              match check_module_dir ~root d with
              | Ok resolved -> resolve (resolved :: acc) rest
              | Error msg -> Error ("x.work: " ^ msg))
        in
        (match resolve [] dirs with
         | Error msg -> Error msg
         | Ok module_dirs -> Ok (work_file, root, module_dirs))

let workspace_roots_from_cwd () =
  match find_work_from_cwd () with
  | None -> None
  | Some (_, root_dir) -> Some (workspace_roots_from_dir root_dir)

(* ---- `x work` CLI ------------------------------------------------------ *)

let fail_sub ~sub msg =
  Printf.eprintf "x work %s: %s\n" sub msg;
  exit 2

let sub_help = function
  | "init" -> Xcli_help.work_init_help
  | "use" -> Xcli_help.work_use_help
  | _ -> Xcli_help.work_help

let fail_sub_usage ~sub msg =
  Printf.eprintf "x work %s: %s\n%s\n" sub msg (sub_help sub);
  exit 2

let parse_dirs ~sub args =
  let dirs = ref [] in
  let rec parse = function
    | [] -> List.rev !dirs
    | ("-h" | "--help") :: _ ->
        print_string (sub_help sub);
        exit 0
    | tok :: _ when is_option tok ->
        fail_sub_usage ~sub (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl ->
        dirs := tok :: !dirs;
        parse tl
  in
  parse args

let normalize_arg ~sub raw =
  if raw = "" then fail_sub ~sub "empty directory path"
  else if contains_whitespace raw then
    fail_sub ~sub
      (Printf.sprintf "directory path `%s` must not contain whitespace" raw)
  else normalize_dir_token raw

let write_work_file ~sub path content =
  try Xcli_util.write_file path content with
  | Sys_error msg -> fail_sub ~sub (Printf.sprintf "cannot write x.work: %s" msg)

let init_main args =
  let raw_dirs = parse_dirs ~sub:"init" args in
  let root = Xcli_util.absolute_posix "." in
  let work_file = Filename.concat root "x.work" in
  if Xcli_util.exists work_file then begin
    Printf.eprintf "x work init: x.work already exists\n";
    exit 2
  end;
  let dirs =
    match raw_dirs with
    | [] ->
        if Xcli_util.is_file (Filename.concat root "x.mod") then [ "." ]
        else []
    | _ ->
        let tokens = List.map (normalize_arg ~sub:"init") raw_dirs in
        List.iter
          (fun tok ->
             match check_module_dir ~root tok with
             | Ok _ -> ()
             | Error msg -> fail_sub ~sub:"init" msg)
          tokens;
        dedupe ~root tokens
  in
  write_work_file ~sub:"init" work_file (render dirs);
  Printf.printf "created x.work\n%!";
  0

let use_main args =
  let raw_dirs = parse_dirs ~sub:"use" args in
  let root = Xcli_util.absolute_posix "." in
  let work_file = Filename.concat root "x.work" in
  let existed = Xcli_util.exists work_file in
  let existing_raw =
    if existed then begin
      if not (Xcli_util.is_file work_file) then
        fail_sub ~sub:"use" "`x.work` is not a file";
      match load_file work_file with
      | Ok ds -> ds
      | Error msg -> fail_sub ~sub:"use" msg
    end
    else []
  in
  let tokens = List.map (normalize_arg ~sub:"use") raw_dirs in
  (* Validate every directory before writing anything. *)
  List.iter
    (fun tok ->
       match check_module_dir ~root tok with
       | Ok _ -> ()
       | Error msg -> fail_sub ~sub:"use" msg)
    tokens;
  if tokens = [] then begin
    if not existed then write_work_file ~sub:"use" work_file (render []);
    List.iter (fun d -> Printf.printf "use %s\n" d) existing_raw;
    flush stdout;
    0
  end
  else begin
    let existing = dedupe ~root existing_raw in
    let seen = Hashtbl.create 8 in
    List.iter (fun d -> Hashtbl.replace seen (key_of ~root d) ()) existing;
    let current = ref existing in
    let messages = ref [] in
    List.iter
      (fun d ->
         let k = key_of ~root d in
         if Hashtbl.mem seen k then
           messages := Printf.sprintf "already used %s" d :: !messages
         else begin
           Hashtbl.replace seen k ();
           current := !current @ [ d ];
           messages := Printf.sprintf "use %s" d :: !messages
         end)
      tokens;
    write_work_file ~sub:"use" work_file (render !current);
    List.iter (fun line -> Printf.printf "%s\n" line) (List.rev !messages);
    flush stdout;
    0
  end

let main args =
  match args with
  | [] ->
      Printf.eprintf "x work: missing command\n%s\n" Xcli_help.work_help;
      2
  | ("-h" | "--help") :: _ ->
      print_string Xcli_help.work_help;
      0
  | tok :: _ when is_option tok ->
      Printf.eprintf "x work: unknown option `%s`\n%s\n" tok
        Xcli_help.work_help;
      2
  | "init" :: rest -> init_main rest
  | "use" :: rest -> use_main rest
  | sub :: _ ->
      Printf.eprintf "x work: unknown command `%s`\n%s\n" sub
        Xcli_help.work_help;
      2
