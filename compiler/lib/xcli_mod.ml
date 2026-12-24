(* `x.mod` module manifest parsing, rendering and the `x mod` commands.

   The manifest is line-oriented UTF-8 text:

     // comment
     module example.com/hello
     x 0.1.0
     require some/module

   Lines are trimmed; `//` starts a line comment when it is the first
   non-space text on a line or is preceded by whitespace.  Blank lines are
   ignored.  `module` is required exactly once, `x` (the X language /
   compiler compatibility version) at most once, and `require` may appear
   any number of times. *)

type raw_manifest = {
  r_path : string;
  r_version : string option;
  r_requires : string list;
}

type manifest = {
  path : string;
  dir : string;
  version : string option;
  requires : string list;
}

let is_option tok = String.length tok > 0 && tok.[0] = '-'

(* Remove a trailing `//` comment.  `//` only starts a comment at the start
   of the line or when preceded by a space or tab, so a malformed module
   path such as `foo//bar` is not silently truncated. *)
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
  let rec take j =
    if j < n && not (is_ws s.[j]) then take (j + 1) else j
  in
  let rec loop i acc =
    let i = skip i in
    if i >= n then List.rev acc
    else
      let j = take i in
      loop j (String.sub s i (j - i) :: acc)
  in
  loop 0 []

let allowed_module_char c =
  (c >= 'a' && c <= 'z')
  || (c >= 'A' && c <= 'Z')
  || (c >= '0' && c <= '9')
  || c = '_' || c = '-' || c = '.' || c = '/'

let contains_double_slash s =
  let n = String.length s in
  let rec loop i =
    i + 1 < n && ((s.[i] = '/' && s.[i + 1] = '/') || loop (i + 1))
  in
  loop 0

let validate_module_path path =
  if path = "" then Error "module path must not be empty"
  else if not (String.for_all allowed_module_char path) then
    Error
      "module path contains invalid characters (allowed: letters, digits, _ - . /)"
  else if path.[0] = '/' then Error "module path must not start with `/`"
  else if path.[String.length path - 1] = '/' then
    Error "module path must not end with `/`"
  else if contains_double_slash path then
    Error "module path must not contain `//`"
  else
    let segs = String.split_on_char '/' path in
    if List.exists (fun s -> s = "." || s = "..") segs then
      Error "module path must not contain `.` or `..` segments"
    else if List.exists (fun s -> s = "") segs then
      Error "module path must not contain empty segments"
    else Ok ()

let is_valid_module_path path = validate_module_path path = Ok ()

let validate_version v =
  let ok_char c =
    (c >= 'a' && c <= 'z')
    || (c >= 'A' && c <= 'Z')
    || (c >= '0' && c <= '9')
    || c = '.' || c = '-' || c = '_' || c = '+'
  in
  if v = "" then Error "version must not be empty"
  else if not (String.for_all ok_char v) then
    Error "version contains invalid characters (allowed: letters, digits, . - _ +)"
  else Ok ()

let parse_string text =
  let lines = Xcli_util.split_lines text in
  let nlines = max 1 (List.length lines) in
  let err line msg = Error (Printf.sprintf "x.mod:%d: error: %s" line msg) in
  let path = ref None in
  let version = ref None in
  let requires = ref [] in
  let rec loop idx = function
    | [] -> (
        match !path with
        | None -> err nlines "missing `module` directive"
        | Some p ->
            Ok
              {
                r_path = p;
                r_version = !version;
                r_requires = List.rev !requires;
              })
    | raw :: rest -> (
        let lineno = idx + 1 in
        let line = String.trim (strip_comment raw) in
        if line = "" then loop (idx + 1) rest
        else
          match words_of_line line with
          | [] -> loop (idx + 1) rest
          | "module" :: args -> (
              match args with
              | [ p ] ->
                  if !path <> None then err lineno "duplicate `module` directive"
                  else (
                    match validate_module_path p with
                    | Ok () ->
                        path := Some p;
                        loop (idx + 1) rest
                    | Error reason ->
                        err lineno
                          (Printf.sprintf "invalid module path `%s`: %s" p
                             reason))
              | [] -> err lineno "missing module path after `module`"
              | extra :: _ ->
                  err lineno
                    (Printf.sprintf "unexpected token `%s` after module path"
                       extra))
          | "x" :: args -> (
              match args with
              | [ v ] ->
                  if !version <> None then err lineno "duplicate `x` directive"
                  else (
                    match validate_version v with
                    | Ok () ->
                        version := Some v;
                        loop (idx + 1) rest
                    | Error reason ->
                        err lineno
                          (Printf.sprintf "invalid version `%s`: %s" v reason))
              | [] -> err lineno "missing version after `x`"
              | extra :: _ ->
                  err lineno
                    (Printf.sprintf "unexpected token `%s` after version" extra))
          | "require" :: args -> (
              match args with
              | [ p ] -> (
                  match validate_module_path p with
                  | Ok () ->
                      requires := p :: !requires;
                      loop (idx + 1) rest
                  | Error reason ->
                      err lineno
                        (Printf.sprintf "invalid module path `%s`: %s" p
                           reason))
              | [] -> err lineno "missing module path after `require`"
              | extra :: _ ->
                  err lineno
                    (Printf.sprintf
                       "unexpected token `%s` after require module path" extra))
          | word :: _ ->
              err lineno (Printf.sprintf "unknown directive `%s`" word))
  in
  loop 0 lines

let render ~path ?version ?(requires = []) () =
  let b = Buffer.create 64 in
  Buffer.add_string b ("module " ^ path ^ "\n");
  let extra =
    (match version with Some v -> [ "x " ^ v ] | None -> [])
    @ List.map (fun r -> "require " ^ r) requires
  in
  if extra <> [] then begin
    Buffer.add_char b '\n';
    List.iter
      (fun line ->
         Buffer.add_string b line;
         Buffer.add_char b '\n')
      extra
  end;
  Buffer.contents b

let manifest_of_raw dir (r : raw_manifest) =
  {
    path = r.r_path;
    dir;
    version = r.r_version;
    requires = r.r_requires;
  }

let load_file dir =
  let file = Filename.concat dir "x.mod" in
  try
    let text = Xcli_util.read_file file in
    match parse_string text with
    | Ok r -> Ok (manifest_of_raw dir r)
    | Error msg -> Error msg
  with Sys_error msg ->
    Error (Printf.sprintf "x.mod: error: cannot read `%s`: %s" file msg)

(* Find [name] in the ancestors of [start] (default: current directory).
   Returns the first existing file and its directory. *)
let find_nearest_file ?(start = Sys.getcwd ()) name =
  let start_abs = Xcli_util.absolute_posix start in
  let rec loop = function
    | [] -> None
    | d :: rest ->
        let f = Filename.concat d name in
        if Xcli_util.exists f then Some (f, d) else loop rest
  in
  loop (Xcli_util.ancestors_abs start_abs)

let find_nearest ?(start = Sys.getcwd ()) name =
  match find_nearest_file ~start name with
  | None -> None
  | Some (file, dir) -> (
      try
        let text = Xcli_util.read_file file in
        match parse_string text with
        | Ok r -> Some (Ok (manifest_of_raw dir r))
        | Error msg -> Some (Error msg)
      with Sys_error msg ->
        Some
          (Error
             (Printf.sprintf "x.mod: error: cannot read `%s`: %s" file msg)))

(* Sanitize a directory basename into a valid module path segment. *)
let sanitize_module_name raw =
  let b = Buffer.create (String.length raw) in
  String.iter
    (fun c ->
       if allowed_module_char c && c <> '/' then Buffer.add_char b c
       else Buffer.add_char b '_')
    raw;
  let s = Buffer.contents b in
  if s = "" || s = "." || s = ".." then "module" else s

let default_module_name dir =
  let abs = Xcli_util.absolute_posix dir in
  let base = Xcli_util.posix_basename abs in
  sanitize_module_name base

(* ---- `x mod` CLI ------------------------------------------------------- *)

let fail_sub ~sub msg =
  Printf.eprintf "x mod %s: %s\n" sub msg;
  exit 2

let sub_help = function
  | "init" -> Xcli_help.mod_init_help
  | "tidy" -> Xcli_help.mod_tidy_help
  | _ -> Xcli_help.mod_help

let fail_sub_usage ~sub msg =
  Printf.eprintf "x mod %s: %s\n%s\n" sub msg (sub_help sub);
  exit 2

let init_main args =
  let target = ref None in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ ->
        print_string Xcli_help.mod_init_help;
        exit 0
    | tok :: _ when is_option tok ->
        fail_sub_usage ~sub:"init" (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> (
        match !target with
        | None ->
            target := Some tok;
            parse tl
        | Some _ ->
            fail_sub_usage ~sub:"init"
              (Printf.sprintf "unexpected argument `%s`" tok))
  in
  parse args;
  let path =
    match !target with Some p -> p | None -> default_module_name "."
  in
  (match validate_module_path path with
   | Ok () -> ()
   | Error reason ->
       Printf.eprintf "x mod init: invalid module path `%s`: %s\n" path reason;
       exit 2);
  let cwd = Sys.getcwd () in
  let file = Filename.concat cwd "x.mod" in
  if Xcli_util.exists file then begin
    Printf.eprintf "x mod init: x.mod already exists\n";
    exit 2
  end;
  let content = render ~path ~version:Xcli_env.version () in
  (try Xcli_util.write_file file content with
   | Sys_error msg ->
       Printf.eprintf "x mod init: cannot write x.mod: %s\n" msg;
       exit 2);
  Printf.printf "created x.mod (module %s)\n%!" path;
  0

(* ---- tidy helpers ------------------------------------------------------ *)

let skip_dir_name name =
  name = "_build" || name = ".xcache" || name = ".git"
  || (String.length name > 0 && (name.[0] = '.' || name.[0] = '_'))

let walk_x_files root =
  let entries dir =
    try Array.to_list (Sys.readdir dir) |> List.sort String.compare
    with Sys_error _ -> []
  in
  let rec loop full rel acc =
    List.fold_left
      (fun acc entry ->
         let path = Filename.concat full entry in
         let relp = if rel = "" then entry else rel ^ "/" ^ entry in
         if Xcli_util.is_dir path then
           if skip_dir_name entry then acc else loop path relp acc
         else if Xcli_util.has_suffix ~suffix:".x" entry then relp :: acc
         else acc)
      acc (entries full)
  in
  List.sort String.compare (loop root "" [])

let is_test_relative rel =
  Xcli_util.has_suffix ~suffix:"_test.x" (Xcli_util.posix_basename rel)

let last_segment path =
  let parts =
    String.split_on_char '/' path |> List.filter (fun s -> s <> "")
  in
  match List.rev parts with [] -> path | last :: _ -> last

let stdlib_stem_counts () =
  let root = Xcli_env.stdlib () in
  let table = Hashtbl.create 64 in
  let bump stem =
    let c = match Hashtbl.find_opt table stem with Some n -> n | None -> 0 in
    Hashtbl.replace table stem (c + 1)
  in
  let rec walk dir =
    try
      Array.iter
        (fun entry ->
           let p = Filename.concat dir entry in
           if Xcli_util.is_dir p then walk p
           else if Xcli_util.has_suffix ~suffix:".x" entry then
             let base = Xcli_util.posix_basename entry in
             let stem =
               match Xcli_util.strip_suffix ~suffix:".x" base with
               | Some s -> s
               | None -> base
             in
             bump stem)
        (Sys.readdir dir)
    with Sys_error _ -> ()
  in
  if Xcli_util.is_dir root then walk root;
  table

let workspace_module_paths () =
  match Xcli_work.workspace_roots_from_cwd () with
  | Some (Ok (_, _, dirs)) ->
      List.filter_map
        (fun dir ->
           match load_file dir with Ok m -> Some m.path | Error _ -> None)
        dirs
  | _ -> []

let unresolved_requires (m : manifest) =
  let ws = workspace_module_paths () in
  let counts = lazy (stdlib_stem_counts ()) in
  List.filter
    (fun r ->
       if List.mem r ws then false
       else
         let seg = last_segment r in
         match Hashtbl.find_opt (Lazy.force counts) seg with
         | Some 1 -> false
         | _ -> true)
    m.requires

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

let tidy_main args =
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ ->
        print_string Xcli_help.mod_tidy_help;
        exit 0
    | tok :: _ when is_option tok ->
        fail_sub_usage ~sub:"tidy" (Printf.sprintf "unknown option `%s`" tok)
    | tok :: _ ->
        fail_sub_usage ~sub:"tidy"
          (Printf.sprintf "unexpected argument `%s`" tok)
  in
  parse args;
  let cwd = Sys.getcwd () in
  let manifest_file = Filename.concat cwd "x.mod" in
  if not (Xcli_util.exists manifest_file) then begin
    Printf.eprintf "x mod tidy: no x.mod found\n";
    exit 2
  end;
  let m =
    match load_file cwd with
    | Ok m -> m
    | Error msg ->
        Printf.eprintf "x mod tidy: %s\n" msg;
        exit 2
  in
  let bad = unresolved_requires m in
  if bad <> [] then begin
    List.iter
      (fun r ->
         Printf.eprintf
           "x mod tidy: unresolved require `%s` (not a workspace module or stdlib module)\n"
           r)
      bad;
    exit 1
  end;
  let files = walk_x_files cwd |> List.filter (fun rel -> not (is_test_relative rel)) in
  let packages = Hashtbl.create 8 in
  List.iter
    (fun rel ->
       let dir =
         match String.rindex_opt rel '/' with
         | Some i -> String.sub rel 0 i
         | None -> "."
       in
       Hashtbl.replace packages dir ())
    files;
  let n_pkgs = Hashtbl.length packages in
  let n_files = List.length files in
  let had_error = ref false in
  List.iter
    (fun rel ->
       let src =
         try Ok (Xcli_util.read_file rel) with Sys_error msg -> Error msg
       in
       match src with
       | Error msg ->
           Printf.eprintf "x mod tidy: %s\n" msg;
           exit 2
       | Ok src -> (
           try ignore (Driver.lower_source src) with
           | Ast.Error (pos, msg) ->
               report_error rel src pos msg;
               had_error := true
           | Failure msg ->
               Printf.eprintf "%s: error: %s\n" rel msg;
               had_error := true
           | Sys_error msg ->
               Printf.eprintf "x mod tidy: %s\n" msg;
               exit 2))
    files;
  if !had_error then exit 1;
  let ps = if n_pkgs = 1 then "package" else "packages" in
  let fs = if n_files = 1 then "file" else "files" in
  Printf.printf "tidy ok (%d %s, %d %s)\n%!" n_pkgs ps n_files fs;
  0

let main args =
  match args with
  | [] ->
      Printf.eprintf "x mod: missing command\n%s\n" Xcli_help.mod_help;
      2
  | ("-h" | "--help") :: _ ->
      print_string Xcli_help.mod_help;
      0
  | tok :: _ when is_option tok ->
      Printf.eprintf "x mod: unknown option `%s`\n%s\n" tok
        Xcli_help.mod_help;
      2
  | "init" :: rest -> init_main rest
  | "tidy" :: rest -> tidy_main rest
  | sub :: _ ->
      Printf.eprintf "x mod: unknown command `%s`\n%s\n" sub Xcli_help.mod_help;
      2
