(* Pure OCaml Go toolchain driver: `x go <command>` (mirrors
   compiler/stage1/src/stage1_toolchain_go.x).

   Project-state commands (`mod init|tidy|verify|graph`, `work init|use`,
   `clean`, `env` fallback) are implemented natively in X; compile/test/vet/
   doc/list/fmt/tool/fix/generate/run forward to the host `go` tool (found on
   PATH or via X_GO) after argument validation, with structured JSON
   diagnostics. *)

open Xcli_toolchain_util

let cmd = "go"


let go_fail msg = fail_usage ~cmd:"go" msg

let go_tool () =
  match Sys.getenv_opt "X_GO" with
  | Some s when String.trim s <> "" -> s
  | _ -> "go"

let forward_go sub args =
  let prog = go_tool () in
  match which prog with
  | None ->
      Printf.eprintf "x go %s: host `go` tool not found on PATH (set X_GO to override)\n" sub;
      2
  | Some _ -> (
      try run_inherit prog (sub :: args)
      with Failure msg ->
        Printf.eprintf "x go %s: %s\n" sub msg;
        2)

(* ---- go.mod / go.work parsing ------------------------------------------ *)

type go_mod = {
  gm_module : string;
  gm_go : string;
  gm_requires : (string * string) list;
  gm_replaces : (string * string) list;
}

let parse_go_mod text =
  let lines = split_lines text in
  let module_ = ref "" in
  let go = ref "" in
  let requires = ref [] in
  let replaces = ref [] in
  let in_require = ref false in
  let in_replace = ref false in
  List.iter
    (fun raw ->
       let line = String.trim (match String.index_opt raw '/' with
         | Some i when i + 1 < String.length raw && raw.[i + 1] = '/' -> String.sub raw 0 i
         | _ -> raw) in
       if line = "" then ()
       else if line = ")" then begin in_require := false; in_replace := false end
       else if starts_with ~prefix:"module " line then
         module_ := String.trim (String.sub line 7 (String.length line - 7))
       else if starts_with ~prefix:"go " line then
         go := String.trim (String.sub line 3 (String.length line - 3))
       else if starts_with ~prefix:"require (" line then in_require := true
       else if starts_with ~prefix:"replace (" line then in_replace := true
       else if starts_with ~prefix:"require " line then begin
         match split_ws (String.sub line 8 (String.length line - 8)) with
         | p :: v :: _ -> requires := !requires @ [ (p, v) ]
         | _ -> ()
       end else if starts_with ~prefix:"replace " line then begin
         let rest = String.trim (String.sub line 8 (String.length line - 8)) in
         match split_ws rest with
         | a :: _ :: "=>" :: c :: _ -> replaces := !replaces @ [ (a, c) ]
         | a :: "=>" :: c :: _ -> replaces := !replaces @ [ (a, c) ]
         | _ -> ()
       end else if !in_require then begin
         match split_ws line with
         | p :: v :: _ -> requires := !requires @ [ (p, v) ]
         | _ -> ()
       end else if !in_replace then begin
         match split_ws line with
         | a :: _ :: "=>" :: c :: _ -> replaces := !replaces @ [ (a, c) ]
         | a :: "=>" :: c :: _ -> replaces := !replaces @ [ (a, c) ]
         | _ -> ()
       end)
    lines;
  { gm_module = !module_; gm_go = !go; gm_requires = !requires; gm_replaces = !replaces }

let go_mod_path () = "go.mod"

let read_go_mod () =
  if not (is_file (go_mod_path ())) then
    Error "go: go.mod file not found in current directory or any parent directory"
  else
    try Ok (parse_go_mod (read_file (go_mod_path ())))
    with Sys_error msg -> Error msg

let go_mod_init args =
  let json = ref false in
  let path = ref None in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.go_cmd_help "mod init"); exit 0
    | "--json" :: tl -> json := true; parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> (match !path with None -> path := Some tok; parse tl | Some _ -> go_fail (Printf.sprintf "unexpected argument `%s`" tok))
  in
  parse args;
  if is_file "go.mod" then begin
    let msg = "go: go.mod already exists" in
    if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
    else Printf.eprintf "x go mod init: %s\n" msg;
    exit 1
  end;
  let module_path =
    match !path with
    | Some p -> p
    | None -> sanitize_module_path (basename (Sys.getcwd ()))
  in
  let content = "module " ^ module_path ^ "\n\ngo 1.27\n" in
  (try write_file "go.mod" content with Sys_error msg -> fail_io ~cmd:"go" msg);
  if !json then print_string (json_object [ ("ok", json_bool true); ("module", json_string module_path); ("file", json_string "go.mod") ])
  else Printf.printf "go: creating new go.mod: module %s\n" module_path;
  exit 0

let collect_go_files dir =
  let out = ref [] in
  let rec walk d rel =
    match (try Some (Sys.readdir d) with Sys_error _ -> None) with
    | None -> ()
    | Some entries ->
        Array.sort String.compare entries;
        Array.iter
          (fun name ->
             let full = join_path d name in
             let r = if rel = "" then name else rel ^ "/" ^ name in
             if is_dir full then begin
               if name <> "vendor" && name <> "testdata" && (String.length name = 0 || name.[0] <> '.' && name.[0] <> '_') then walk full r
             end else if ends_with ~suffix:".go" name && not (ends_with ~suffix:"_test.go" name) then
               out := !out @ [ (r, full) ])
          entries
  in
  walk dir "";
  !out

let go_imports_of_file text =
  let lines = split_lines text in
  let imports = ref [] in
  let in_block = ref false in
  List.iter
    (fun raw ->
       let line = String.trim raw in
       if !in_block then begin
         if line = ")" then in_block := false
         else if line <> "" then begin
           let q = match String.index_opt line '"' with Some i -> i | None -> -1 in
           if q >= 0 then
             match String.index_from_opt line (q + 1) '"' with
             | Some e -> imports := !imports @ [ String.sub line (q + 1) (e - q - 1) ]
             | None -> ()
         end
       end else if starts_with ~prefix:"import (" line then in_block := true
       else if starts_with ~prefix:"import " line then begin
         let rest = String.trim (String.sub line 7 (String.length line - 7)) in
         match String.index_opt rest '"' with
         | Some q -> (
             match String.index_from_opt rest (q + 1) '"' with
             | Some e -> imports := !imports @ [ String.sub rest (q + 1) (e - q - 1) ]
             | None -> ())
         | None -> ()
       end)
    lines;
  !imports

let go_stdlib_prefixes =
  [ "fmt"; "os"; "io"; "strings"; "bytes"; "strconv"; "errors"; "time"; "math";
    "sort"; "sync"; "context"; "net"; "encoding"; "path"; "filepath"; "bufio";
    "regexp"; "unicode"; "reflect"; "runtime"; "testing"; "flag"; "log"; "json";
    "slices"; "maps"; "cmp"; "iter"; "hash"; "crypto"; "compress"; "archive";
    "database"; "debug"; "embed"; "go"; "html"; "image"; "index"; "mime";
    "plugin"; "text"; "unique"; "weak"; "container"; "expvar"; "internal";
    "structs"; "syscall"; "unsafe"; "vendor" ]

let is_stdlib_import imp =
  let first = match String.index_opt imp '/' with Some i -> String.sub imp 0 i | None -> imp in
  List.mem first go_stdlib_prefixes

let go_mod_tidy args =
  let json = ref false in
  let verbose = ref false in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.go_cmd_help "mod tidy"); exit 0
    | "--json" :: tl -> json := true; parse tl
    | ("-v" | "-verbose") :: tl -> verbose := true; parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: _ -> go_fail (Printf.sprintf "unexpected argument `%s`" tok)
  in
  parse args;
  match read_go_mod () with
  | Error msg ->
      if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
      else Printf.eprintf "x go mod tidy: %s\n" msg;
      exit 1
  | Ok gm ->
      if gm.gm_module = "" then begin
        let msg = "go.mod: missing module directive" in
        if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
        else Printf.eprintf "x go mod tidy: %s\n" msg;
        exit 1
      end;
      let files = collect_go_files "." in
      let imports = ref [] in
      List.iter (fun (_, full) -> imports := !imports @ go_imports_of_file (read_file full)) files;
      let uniq = List.sort_uniq String.compare !imports in
      let required = List.map fst gm.gm_requires in
      let missing = ref [] in
      let used_required = ref [] in
      List.iter
        (fun imp ->
           if is_stdlib_import imp then ()
           else if imp = gm.gm_module || starts_with ~prefix:(gm.gm_module ^ "/") imp then ()
           else begin
             let matched =
               List.exists (fun r -> imp = r || starts_with ~prefix:(r ^ "/") imp) required
             in
             if matched then begin
               List.iter (fun r -> if (imp = r || starts_with ~prefix:(r ^ "/") imp) && not (List.mem r !used_required) then used_required := !used_required @ [ r ]) required
             end else missing := !missing @ [ imp ]
           end)
        uniq;
      let unused = List.filter (fun r -> not (List.mem r !used_required)) required in
      let ok = !missing = [] in
      if !json then
        print_string
          (json_object
             [ ("ok", json_bool ok); ("module", json_string gm.gm_module);
               ("files", json_int (List.length files));
               ("imports", json_int (List.length uniq));
               ("missing", json_strings !missing);
               ("unused", json_strings unused) ])
      else begin
        List.iter (fun m -> Printf.printf "missing module for import %s\n" m) !missing;
        List.iter (fun u -> Printf.printf "unused requirement %s\n" u) unused;
        if !verbose then Printf.printf "checked %d files, %d imports\n" (List.length files) (List.length uniq);
        if ok then Printf.printf "go mod tidy: ok (%s)\n" gm.gm_module
      end;
      exit (if ok then 0 else 1)

let go_mod_verify args =
  let json = ref false in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.go_cmd_help "mod verify"); exit 0
    | "--json" :: tl -> json := true; parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: _ -> go_fail (Printf.sprintf "unexpected argument `%s`" tok)
  in
  parse args;
  match read_go_mod () with
  | Error msg ->
      if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
      else Printf.eprintf "x go mod verify: %s\n" msg;
      exit 1
  | Ok gm ->
      let sum_entries = ref [] in
      if is_file "go.sum" then
        List.iter
          (fun line ->
             match split_ws line with
             | m :: v :: h :: _ -> sum_entries := !sum_entries @ [ (m, v, h) ]
             | _ -> ())
          (split_lines (read_file "go.sum"));
      let problems = ref [] in
      List.iter
        (fun (m, v) ->
           let has = List.exists (fun (sm, sv, _) -> sm = m && sv = v) !sum_entries in
           if not has then problems := !problems @ [ Printf.sprintf "missing go.sum entry for %s %s" m v ])
        gm.gm_requires;
      let ok = !problems = [] in
      if !json then
        print_string
          (json_object
             [ ("ok", json_bool ok); ("module", json_string gm.gm_module);
               ("requirements", json_int (List.length gm.gm_requires));
               ("sum_entries", json_int (List.length !sum_entries));
               ("problems", json_strings !problems) ])
      else begin
        List.iter (fun p -> Printf.printf "go: %s\n" p) !problems;
        if ok then Printf.printf "all modules verified\n"
      end;
      exit (if ok then 0 else 1)

let go_mod_graph args =
  let json = ref false in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.go_cmd_help "mod graph"); exit 0
    | "--json" :: tl -> json := true; parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: _ -> go_fail (Printf.sprintf "unexpected argument `%s`" tok)
  in
  parse args;
  match read_go_mod () with
  | Error msg ->
      if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
      else Printf.eprintf "x go mod graph: %s\n" msg;
      exit 1
  | Ok gm ->
      let edges = List.map (fun (m, v) -> (gm.gm_module, m ^ "@" ^ v)) gm.gm_requires in
      if !json then
        let items = List.map (fun (a, b) -> json_object [ ("from", json_string a); ("to", json_string b) ]) edges in
        print_string (json_object [ ("ok", json_bool true); ("module", json_string gm.gm_module); ("edges", json_array items) ])
      else List.iter (fun (a, b) -> Printf.printf "%s %s\n" a b) edges;
      exit 0

let go_mod_download args =
  let json = ref false in
  let rest = ref [] in
  List.iter (fun a -> if a = "--json" then json := true else rest := !rest @ [ a ]) args;
  if List.mem "--help" !rest || List.mem "-h" !rest then begin print_string (Xcli_toolchain_help.go_cmd_help "mod"); exit 0 end;
  let code = forward_go "mod" ("download" :: !rest) in
  if !json then print_string (json_object [ ("ok", json_bool (code = 0)); ("command", json_string "mod download"); ("exit_code", json_int code) ]);
  exit code

let go_mod args =
  match args with
  | [] | [ "-h" ] | [ "--help" ] -> print_string (Xcli_toolchain_help.go_cmd_help "mod"); exit 0
  | sub :: rest -> (
      match sub with
      | "init" -> go_mod_init rest
      | "tidy" -> go_mod_tidy rest
      | "verify" -> go_mod_verify rest
      | "graph" -> go_mod_graph rest
      | "download" -> go_mod_download rest
      | "edit" | "vendor" | "why" -> exit (forward_go "mod" (sub :: rest))
      | tok when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
      | other -> go_fail (Printf.sprintf "unknown command `%s` (expected init, tidy, verify, graph, download, edit, vendor, or why)" other))

(* ---- go.work ------------------------------------------------------------ *)

let parse_go_work text =
  let uses = ref [] in
  let in_use = ref false in
  List.iter
    (fun raw ->
       let line = String.trim raw in
       if line = ")" then in_use := false
       else if starts_with ~prefix:"use (" line then in_use := true
       else if starts_with ~prefix:"use " line then
         uses := !uses @ [ String.trim (String.sub line 4 (String.length line - 4)) ]
       else if !in_use && line <> "" then uses := !uses @ [ line ])
    (split_lines text);
  !uses

let render_go_work uses =
  let b = Buffer.create 64 in
  Buffer.add_string b "go 1.27\n\n";
  if List.length uses = 1 then Buffer.add_string b ("use " ^ List.hd uses ^ "\n")
  else if List.length uses > 1 then begin
    Buffer.add_string b "use (\n";
    List.iter (fun u -> Buffer.add_string b ("\t" ^ u ^ "\n")) uses;
    Buffer.add_string b ")\n"
  end;
  Buffer.contents b

let go_work_init args =
  let json = ref false in
  let dirs = ref [] in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.go_cmd_help "work init"); exit 0
    | "--json" :: tl -> json := true; parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> dirs := !dirs @ [ tok ]; parse tl
  in
  parse args;
  if is_file "go.work" then begin
    let msg = "go: go.work already exists" in
    if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
    else Printf.eprintf "x go work init: %s\n" msg;
    exit 1
  end;
  let normalized = ref [] in
  List.iter
    (fun d ->
       let d = if d = "" then "." else d in
       if not (is_file (join_path d "go.mod")) then begin
         let msg = Printf.sprintf "go: directory %s does not contain a go.mod file" d in
         if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
         else Printf.eprintf "x go work init: %s\n" msg;
         exit 1
       end;
       normalized := !normalized @ [ d ])
    !dirs;
  let content = render_go_work !normalized in
  (try write_file "go.work" content with Sys_error msg -> fail_io ~cmd:"go" msg);
  if !json then print_string (json_object [ ("ok", json_bool true); ("file", json_string "go.work"); ("use", json_strings !normalized) ])
  else Printf.printf "go: creating new go.work: %s\n" (if !normalized = [] then "(empty)" else String.concat ", " !normalized);
  exit 0

let go_work_use args =
  let json = ref false in
  let dirs = ref [] in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.go_cmd_help "work use"); exit 0
    | "--json" :: tl -> json := true; parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> dirs := !dirs @ [ tok ]; parse tl
  in
  parse args;
  let existing = if is_file "go.work" then parse_go_work (read_file "go.work") else [] in
  if !dirs = [] then begin
    if !json then print_string (json_object [ ("ok", json_bool true); ("use", json_strings existing) ])
    else List.iter (fun u -> Printf.printf "%s\n" u) existing;
    exit 0
  end;
  let uses = ref existing in
  List.iter
    (fun d ->
       let d = if d = "" then "." else d in
       if not (is_file (join_path d "go.mod")) then begin
         let msg = Printf.sprintf "go: directory %s does not contain a go.mod file" d in
         if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
         else Printf.eprintf "x go work use: %s\n" msg;
         exit 1
       end;
       if not (List.mem d !uses) then uses := !uses @ [ d ])
    !dirs;
  (try write_file "go.work" (render_go_work !uses) with Sys_error msg -> fail_io ~cmd:"go" msg);
  if !json then print_string (json_object [ ("ok", json_bool true); ("use", json_strings !uses) ])
  else List.iter (fun u -> Printf.printf "%s\n" u) !uses;
  exit 0

let go_work args =
  match args with
  | [] | [ "-h" ] | [ "--help" ] -> print_string (Xcli_toolchain_help.go_cmd_help "work"); exit 0
  | sub :: rest -> (
      match sub with
      | "init" -> go_work_init rest
      | "use" -> go_work_use rest
      | "edit" | "sync" | "vendor" -> exit (forward_go "work" (sub :: rest))
      | tok when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
      | other -> go_fail (Printf.sprintf "unknown command `%s` (expected init, use, edit, sync, or vendor)" other))

(* ---- go clean (native) -------------------------------------------------- *)

let go_cache_dir () =
  match Sys.getenv_opt "GOCACHE" with
  | Some s when String.trim s <> "" -> s
  | _ -> (
      match Sys.getenv_opt "LOCALAPPDATA" with
      | Some d when d <> "" -> join_path d "go-build"
      | _ -> (
          match Sys.getenv_opt "HOME" with
          | Some h -> join_path (join_path h ".cache") "go-build"
          | None -> ""))

let go_clean args =
  let dry_run = ref false in
  let verbose = ref false in
  let cache = ref false in
  let testcache = ref false in
  let modcache = ref false in
  let json = ref false in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.go_cmd_help "clean"); exit 0
    | "-n" :: tl -> dry_run := true; parse tl
    | "-x" :: tl | "-v" :: tl -> verbose := true; parse tl
    | "-cache" :: tl -> cache := true; parse tl
    | "-testcache" :: tl -> testcache := true; parse tl
    | "-modcache" :: tl -> modcache := true; parse tl
    | ("-i" | "-r") :: tl -> parse tl
    | "--json" :: tl -> json := true; parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: _ -> go_fail (Printf.sprintf "unexpected argument `%s`" tok)
  in
  parse args;
  let do_cache = !cache || not (!testcache || !modcache) in
  let targets = ref [] in
  if do_cache then begin
    let c = go_cache_dir () in
    if c <> "" && is_dir c then targets := !targets @ [ c ]
  end;
  if !modcache then begin
    match Sys.getenv_opt "GOMODCACHE" with
    | Some m when m <> "" && is_dir m -> targets := !targets @ [ m ]
    | _ -> ()
  end;
  let removed = ref [] in
  List.iter
    (fun dir ->
       if !dry_run then begin
         if !verbose then Printf.printf "rm -rf %s\n" dir;
         removed := !removed @ [ dir ]
       end else begin
         (try Xcli_util.remove_tree dir with _ -> ());
         removed := !removed @ [ dir ]
       end)
    !targets;
  if !json then
    print_string (json_object [ ("ok", json_bool true); ("dry_run", json_bool !dry_run); ("removed", json_strings !removed) ])
  else if !dry_run then List.iter (fun d -> Printf.printf "would remove %s\n" d) !removed;
  exit 0

(* ---- dispatch ----------------------------------------------------------- *)

let go_main args =
  match args with
  | [] -> print_string Xcli_toolchain_help.go_help; exit 0
  | ("-h" | "--help") :: _ -> print_string Xcli_toolchain_help.go_help; exit 0
  | "help" :: [] -> print_string Xcli_toolchain_help.go_help; exit 0
  | "help" :: sub :: _ -> print_string (Xcli_toolchain_help.go_cmd_help sub); exit 0
  | "mod" :: rest -> go_mod rest
  | "work" :: rest -> go_work rest
  | "clean" :: rest -> go_clean rest
  | sub :: rest -> (
      match sub with
      | "build" | "run" | "test" | "fmt" | "vet" | "doc" | "env" | "version"
      | "list" | "tool" | "fix" | "generate" ->
          if List.mem "--help" rest || List.mem "-h" rest then begin
            print_string (Xcli_toolchain_help.go_cmd_help sub);
            exit 0
          end;
          exit (forward_go sub rest)
      | tok when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
      | other ->
          go_fail
            (Printf.sprintf
               "unknown command `%s` (expected build, run, test, fmt, vet, doc, env, version, mod, list, clean, tool, fix, generate, work, or help)"
               other))
