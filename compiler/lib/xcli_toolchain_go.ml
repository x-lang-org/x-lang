(* Pure OCaml Go toolchain driver: `x go <command>` (mirrors
   compiler/stage1/src/stage1_toolchain_go.x).

   All commands (mod/work/clean/env/version/build/run/test/fmt/vet/doc/list/
   tool/fix/generate) are implemented by the pure-X internal Go engine in
   xcli_toolchain_pure.ml; no host `go` process is invoked. *)

open Xcli_toolchain_util

let cmd = "go"


let go_fail msg = fail_usage ~cmd:"go" msg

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

(* ---- pure-X internal Go engine (no external go process) ------------------ *)

let go_host_os () =
  if Sys.win32 then "windows"
  else
    match Sys.getenv_opt "OSTYPE" with
    | Some s when contains ~sub:"darwin" (String.lowercase_ascii s) -> "darwin"
    | _ -> if Sys.file_exists "/System/Library/CoreServices" then "darwin" else "linux"

let go_host_arch () = if Sys.word_size = 64 then "amd64" else "386"

let go_getenv name =
  match Sys.getenv_opt name with
  | Some s when s <> "" -> s
  | _ -> ""

let go_env_values () =
  let os_name = go_host_os () in
  let arch = go_host_arch () in
  let home = go_getenv "HOME" in
  let gopath =
    match go_getenv "GOPATH" with
    | "" -> if home = "" then "" else join_path home "go"
    | s -> s
  in
  let gocache =
    match go_getenv "GOCACHE" with
    | "" -> (
        match go_getenv "LOCALAPPDATA" with
        | "" -> if home = "" then "" else join_path (join_path home ".cache") "go-build"
        | d -> join_path d "go-build")
    | s -> s
  in
  let cwd = Sys.getcwd () in
  let gomod = if is_file "go.mod" then join_path cwd "go.mod" else "" in
  let gowork = if is_file "go.work" then join_path cwd "go.work" else "" in
  [ ("CGO_ENABLED", "0");
    ("GO111MODULE", "on");
    ("GOAMD64", "v1");
    ("GOARCH", arch);
    ("GOBIN", go_getenv "GOBIN");
    ("GOCACHE", gocache);
    ("GOENV", if go_getenv "GOENV" <> "" then go_getenv "GOENV" else "");
    ("GOEXE", if Sys.win32 then ".exe" else "");
    ("GOFLAGS", go_getenv "GOFLAGS");
    ("GOHOSTARCH", arch);
    ("GOHOSTOS", os_name);
    ("GOMOD", gomod);
    ("GOMODCACHE", join_path gopath "pkg/mod");
    ("GOOS", os_name);
    ("GOPATH", gopath);
    ("GOPROXY", "off");
    ("GOROOT", "x-pure-toolchain");
    ("GOSUMDB", "off");
    ("GOTOOLCHAIN", "local");
    ("GOVERSION", "go1.27.5-xpure");
    ("GOWORK", gowork) ]

let go_read_file path =
  try Ok (read_file path) with Sys_error msg -> Error (Printf.sprintf "%s: %s" path msg)

let go_parse_files files =
  let rec loop acc = function
    | [] -> Ok (List.rev acc)
    | f :: rest -> (
        match go_read_file f with
        | Error e -> Error e
        | Ok src -> (
            try loop (Xcli_toolchain_pure.parse_dialect Xcli_toolchain_pure.DGo src :: acc) rest
            with Xcli_toolchain_pure.Pure_error msg -> Error (Printf.sprintf "%s: %s" f msg)))
  in
  loop [] files

let go_emit_program files =
  match go_parse_files files with
  | Error e -> Error e
  | Ok ps ->
      let merged = Xcli_toolchain_pure.merge_parsed ps in
      (try
         let full, body, used = Xcli_toolchain_pure.build_source Xcli_toolchain_pure.DGo merged in
         Ok (merged, full, body, used)
       with Xcli_toolchain_pure.Pure_error e -> Error e)

let go_has_main (p : Xcli_toolchain_pure.parsed) =
  List.exists
    (fun (f : Xcli_toolchain_pure.func_def) -> f.fd_name = "main" && not f.fd_is_proto)
    p.p_fns

let go_collect_files_for_pkgs ~include_tests pkgs =
  let out = ref [] in
  let add_dir_recursive root =
    let rec walk d =
      match (try Some (Sys.readdir d) with Sys_error _ -> None) with
      | None -> ()
      | Some entries ->
          let entries = Array.to_list entries |> List.sort String.compare in
          List.iter
            (fun name ->
               let full = join_path d name in
               if is_dir full then begin
                 if name <> "vendor" && name <> "testdata"
                    && not (starts_with ~prefix:"." name) && not (starts_with ~prefix:"_" name)
                 then walk full
               end else if ends_with ~suffix:".go" name
                           && (include_tests || not (ends_with ~suffix:"_test.go" name))
               then out := !out @ [ full ])
            entries
    in
    walk root
  in
  let add_dir_top dir =
    let entries = try Sys.readdir dir |> Array.to_list |> List.sort String.compare with Sys_error _ -> [] in
    List.iter
      (fun name ->
         let full = join_path dir name in
         if is_file full && ends_with ~suffix:".go" name
            && (include_tests || not (ends_with ~suffix:"_test.go" name))
         then out := !out @ [ full ])
      entries
  in
  List.iter
    (fun pkg ->
       if ends_with ~suffix:".go" pkg then begin
         if is_file pkg then out := !out @ [ pkg ]
       end else if pkg = "..." || ends_with ~suffix:"/..." pkg then begin
         let root = if pkg = "..." then "." else String.sub pkg 0 (String.length pkg - 4) in
         let root = if root = "" then "." else root in
         if is_dir root then add_dir_recursive root
       end else begin
         let dir = if is_dir pkg then pkg else "." in
         add_dir_top dir
       end)
    pkgs;
  List.sort_uniq String.compare !out

let go_default_exe_name pkg =
  let module_name =
    if is_file "go.mod" then
      try
        let gm = parse_go_mod (read_file "go.mod") in
        let parts = String.split_on_char '/' gm.gm_module in
        (match List.rev parts with x :: _ when x <> "" -> x | _ -> "")
      with _ -> ""
    else ""
  in
  let base =
    if module_name <> "" then module_name
    else
      let raw = if pkg = "." || pkg = "" then basename (Sys.getcwd ()) else Filename.basename pkg in
      if raw = "." || raw = "" then "main" else raw
  in
  if Sys.win32 && not (ends_with ~suffix:".exe" base) then base ^ ".exe" else base

type go_build_opts = {
  mutable gbo_out : string option;
  mutable gbo_dry : bool;
  mutable gbo_x : bool;
  mutable gbo_v : bool;
  mutable gbo_json : bool;
  mutable gbo_chdir : string option;
  mutable gbo_pkgs : string list;
  mutable gbo_prog_args : string list;
}

let go_parse_build_flags ~run_mode args =
  let o = { gbo_out = None; gbo_dry = false; gbo_x = false; gbo_v = false; gbo_json = false;
            gbo_chdir = None; gbo_pkgs = []; gbo_prog_args = [] } in
  let value_flags =
    [ "-tags"; "-gcflags"; "-ldflags"; "-mod"; "-buildmode"; "-compiler"; "-asmflags";
      "-p"; "-pkgdir"; "-toolexec"; "-overlay"; "-vettool"; "-buildvcs"; "-modfile";
      "-pgo"; "-gccgoflags"; "-installsuffix" ]
  in
  let rec parse = function
    | [] -> ()
    | "--" :: tl -> o.gbo_prog_args <- o.gbo_prog_args @ tl
    | ("-o" | "--o") :: v :: tl -> o.gbo_out <- Some v; parse tl
    | ("-o" | "--o") :: [] -> go_fail "option `-o` requires a value"
    | tok :: tl when starts_with ~prefix:"-o=" tok ->
        o.gbo_out <- Some (String.sub tok 3 (String.length tok - 3)); parse tl
    | "-n" :: tl -> o.gbo_dry <- true; parse tl
    | "-x" :: tl -> o.gbo_x <- true; parse tl
    | "-v" :: tl -> o.gbo_v <- true; parse tl
    | "-a" :: tl -> parse tl
    | "-json" :: tl -> o.gbo_json <- true; parse tl
    | "-C" :: v :: tl -> o.gbo_chdir <- Some v; parse tl
    | "-C" :: [] -> go_fail "option `-C` requires a value"
    | tok :: tl when starts_with ~prefix:"-C=" tok ->
        o.gbo_chdir <- Some (String.sub tok 3 (String.length tok - 3)); parse tl
    | ("-trimpath" | "-race" | "-msan" | "-asan" | "-linkshared" | "-work" | "-cover") :: tl -> parse tl
    | tok :: [] when List.mem tok value_flags ->
        go_fail (Printf.sprintf "option `%s` requires a value" tok)
    | tok :: _ :: tl when List.mem tok value_flags -> parse tl
    | tok :: tl when starts_with ~prefix:"-" tok ->
        if List.exists (fun p -> starts_with ~prefix:(p ^ "=") tok) value_flags then parse tl
        else go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl ->
        if run_mode then begin
          o.gbo_pkgs <- o.gbo_pkgs @ [ tok ];
          o.gbo_prog_args <- o.gbo_prog_args @ tl
        end else begin
          o.gbo_pkgs <- o.gbo_pkgs @ [ tok ];
          parse tl
        end
  in
  parse args;
  o

let go_apply_chdir chdir =
  match chdir with
  | Some d -> if is_dir d then Sys.chdir d else go_fail (Printf.sprintf "chdir %s: no such directory" d)
  | None -> ()

let go_version args =
  let json = ref false in
  List.iter
    (fun a ->
       if a = "-json" || a = "--json" then json := true
       else if a = "-m" then ()
       else if starts_with ~prefix:"-" a then go_fail (Printf.sprintf "unknown option `%s`" a))
    args;
  let version = "go version xgo0.0.3 (pure-X toolchain; go1.27.5 baseline) " ^ go_host_os () ^ "/" ^ go_host_arch () in
  if !json then print_string (json_object [ ("version", json_string version) ])
  else print_string (version ^ "\n");
  exit 0

let go_env args =
  let json = ref false in
  let names = ref [] in
  let rec parse = function
    | [] -> ()
    | ("-json" | "--json") :: tl -> json := true; parse tl
    | ("-u" | "-w") :: _ :: tl -> parse tl
    | tok :: tl when starts_with ~prefix:"-u=" tok || starts_with ~prefix:"-w=" tok -> parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> names := !names @ [ tok ]; parse tl
  in
  parse args;
  let values = go_env_values () in
  let lookup name = match List.assoc_opt name values with Some v -> v | None -> "" in
  let selected = if !names = [] then List.map fst values else !names in
  if !json then
    print_string (json_object (List.map (fun n -> (n, json_string (lookup n))) selected))
  else if !names = [] then List.iter (fun (k, v) -> Printf.printf "%s=%s\n" k v) values
  else List.iter (fun n -> Printf.printf "%s\n" (lookup n)) !names;
  exit 0

let go_build args =
  let opts = go_parse_build_flags ~run_mode:false args in
  go_apply_chdir opts.gbo_chdir;
  let pkgs = if opts.gbo_pkgs = [] then [ "." ] else opts.gbo_pkgs in
  let files = go_collect_files_for_pkgs ~include_tests:false pkgs in
  if files = [] then begin
    Printf.eprintf "x go build: no Go files in %s\n" (String.concat " " pkgs);
    exit 1
  end;
  let out = match opts.gbo_out with Some o -> o | None -> go_default_exe_name (List.hd pkgs) in
  if opts.gbo_x || opts.gbo_v then
    Printf.eprintf "x go build -o %s %s\n" out (String.concat " " files);
  if opts.gbo_dry then begin
    Printf.printf "x go build -o %s %s\n" out (String.concat " " files);
    exit 0
  end;
  match go_emit_program files with
  | Error e ->
      if opts.gbo_json then print_string (json_object [ ("ok", json_bool false); ("error", json_string e) ])
      else Printf.eprintf "x go build: %s\n" e;
      exit 1
  | Ok (parsed, full, _body, _used) ->
      if not (go_has_main parsed) then begin
        let msg = "no main function in package" in
        if opts.gbo_json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
        else Printf.eprintf "x go build: %s\n" msg;
        exit 1
      end;
      (match Xcli_toolchain_pure.compile_x_to_exe full out with
       | Error e ->
           if opts.gbo_json then print_string (json_object [ ("ok", json_bool false); ("error", json_string e) ])
           else Printf.eprintf "x go build: %s\n" e;
           exit 1
       | Ok () ->
           if opts.gbo_json then print_string (json_object [ ("ok", json_bool true); ("output", json_string out) ]);
           exit 0)

let go_run args =
  let opts = go_parse_build_flags ~run_mode:true args in
  go_apply_chdir opts.gbo_chdir;
  if opts.gbo_pkgs = [] then go_fail "no package or .go files listed";
  let files = go_collect_files_for_pkgs ~include_tests:false opts.gbo_pkgs in
  if files = [] then begin
    Printf.eprintf "x go run: no Go files in %s\n" (String.concat " " opts.gbo_pkgs);
    exit 1
  end;
  match go_emit_program files with
  | Error e ->
      Printf.eprintf "x go run: %s\n" e;
      exit 1
  | Ok (parsed, full, _body, _used) ->
      if not (go_has_main parsed) then begin
        Printf.eprintf "x go run: no main function in package\n";
        exit 1
      end;
      let exe = Xcli_toolchain_pure.temp_exe_path "x_go_run_" in
      (match Xcli_toolchain_pure.compile_x_to_exe full exe with
       | Error e ->
           Printf.eprintf "x go run: %s\n" e;
           (try Sys.remove exe with _ -> ());
           exit 1
       | Ok () -> ());
      let code = Xcli_toolchain_pure.run_program exe opts.gbo_prog_args in
      (try Sys.remove exe with _ -> ());
      exit code

let go_test args =
  let run_filter = ref None in
  let skip_filter = ref None in
  let list_pat = ref None in
  let verbose = ref false in
  let json = ref false in
  let compile_only = ref false in
  let out_opt = ref None in
  let chdir = ref None in
  let pkgs = ref [] in
  let prog_args = ref [] in
  let value_flags =
    [ "-run"; "-skip"; "-list"; "-count"; "-timeout"; "-shuffle"; "-vet"; "-parallel"; "-p";
      "-exec"; "-bench"; "-benchtime"; "-cpu"; "-coverprofile"; "-covermode"; "-coverpkg";
      "-cpuprofile"; "-memprofile"; "-blockprofile"; "-mutexprofile"; "-trace"; "-mod";
      "-tags"; "-C"; "-o"; "-gcflags"; "-ldflags" ]
  in
  let rec parse = function
    | [] -> ()
    | "-args" :: rest -> prog_args := !prog_args @ rest
    | "-run" :: v :: tl -> run_filter := Some v; parse tl
    | tok :: tl when starts_with ~prefix:"-run=" tok -> run_filter := Some (String.sub tok 5 (String.length tok - 5)); parse tl
    | "-skip" :: v :: tl -> skip_filter := Some v; parse tl
    | "-list" :: v :: tl -> list_pat := Some v; parse tl
    | tok :: tl when starts_with ~prefix:"-list=" tok -> list_pat := Some (String.sub tok 6 (String.length tok - 6)); parse tl
    | "-v" :: tl -> verbose := true; parse tl
    | "-json" :: tl -> json := true; parse tl
    | "-c" :: tl -> compile_only := true; parse tl
    | "-o" :: v :: tl -> out_opt := Some v; parse tl
    | tok :: tl when starts_with ~prefix:"-o=" tok -> out_opt := Some (String.sub tok 3 (String.length tok - 3)); parse tl
    | "-C" :: v :: tl -> chdir := Some v; parse tl
    | ("-short" | "-failfast" | "-race" | "-cover" | "-benchmem" | "-fullpath") :: tl -> parse tl
    | tok :: [] when List.mem tok value_flags ->
        go_fail (Printf.sprintf "option `%s` requires a value" tok)
    | tok :: _ :: tl when List.mem tok value_flags -> parse tl
    | tok :: tl when starts_with ~prefix:"-" tok ->
        if List.exists (fun p -> starts_with ~prefix:(p ^ "=") tok) value_flags then parse tl
        else go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> pkgs := !pkgs @ [ tok ]; parse tl
  in
  parse args;
  go_apply_chdir !chdir;
  let pkgs = if !pkgs = [] then [ "." ] else !pkgs in
  let test_files = go_collect_files_for_pkgs ~include_tests:true pkgs
                   |> List.filter (fun f -> ends_with ~suffix:"_test.go" f) in
  let src_files = go_collect_files_for_pkgs ~include_tests:false pkgs in
  let parse_merged files =
    match go_parse_files files with
    | Error e -> Error e
    | Ok ps -> Ok (Xcli_toolchain_pure.merge_parsed ps)
  in
  match parse_merged src_files, parse_merged test_files with
  | Error e, _ | _, Error e ->
      if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string e) ])
      else Printf.eprintf "x go test: %s\n" e;
      exit 1
  | Ok src_parsed, Ok test_parsed ->
      let tests = test_parsed.p_tests in
      (match !list_pat with
       | Some pat ->
           let matched =
             List.filter (fun (f : Xcli_toolchain_pure.func_def) -> Xcli_toolchain_pure.go_test_match pat f.fd_name) tests
           in
           List.iter (fun (f : Xcli_toolchain_pure.func_def) -> print_string (f.fd_name ^ "\n")) matched;
           exit 0
       | None -> ());
      if tests = [] then begin
        if !json then print_string (json_object [ ("ok", json_bool true); ("exit_code", json_int 0); ("output", json_string "") ])
        else print_string "?   x-go-test [no test files]\n";
        exit 0
      end;
      let filter = match !run_filter with Some f -> f | None -> "" in
      let skip = match !skip_filter with Some f -> f | None -> "" in
      let tests =
        List.filter
          (fun (f : Xcli_toolchain_pure.func_def) ->
             Xcli_toolchain_pure.go_test_match filter f.fd_name
             && (skip = "" || not (Xcli_toolchain_pure.go_test_match skip f.fd_name)))
          tests
      in
      let funcs = src_parsed.p_fns @ test_parsed.p_fns in
      let full_res =
        try
          let full, _body, _used =
            Xcli_toolchain_pure.harness_source ~dialect:Xcli_toolchain_pure.DGo ~funcs ~tests
              ~harness_body:(fun em entries ->
                Xcli_toolchain_pure.go_test_harness_body em entries ~list_only:false ~filter)
              ~harness_prefix:"__x_tc_gotest"
          in
          Ok full
        with Xcli_toolchain_pure.Pure_error e -> Error e
      in
      (match full_res with
       | Error e ->
           if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string e) ])
           else Printf.eprintf "x go test: %s\n" e;
           exit 1
       | Ok full ->
           let default_name =
             let raw = if pkgs = [ "." ] then basename (Sys.getcwd ()) else Filename.basename (List.hd pkgs) in
             raw ^ ".test" ^ (if Sys.win32 then ".exe" else "")
           in
           let exe =
             if !compile_only then match !out_opt with Some o -> o | None -> default_name
             else Xcli_toolchain_pure.temp_exe_path "x_go_test_"
           in
           (match Xcli_toolchain_pure.compile_x_to_exe full exe with
            | Error e ->
                if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string e) ])
                else Printf.eprintf "x go test: %s\n" e;
                exit 1
            | Ok () -> ());
           if !compile_only then begin
             print_string (exe ^ "\n");
             exit 0
           end;
           if !json then begin
             let code, out, _err, _to = run_capture exe !prog_args in
             print_string
               (json_object [ ("ok", json_bool (code = 0)); ("exit_code", json_int code); ("output", json_string out) ]);
             (try Sys.remove exe with _ -> ());
             exit code
           end;
           let code = Xcli_toolchain_pure.run_program exe !prog_args in
           (try Sys.remove exe with _ -> ());
           exit code)

let go_fmt args =
  let dry = ref false in
  let print_cmds = ref false in
  let list_only = ref false in
  let pkgs = ref [] in
  List.iter
    (fun a ->
       if a = "-n" then dry := true
       else if a = "-x" then print_cmds := true
       else if a = "-l" then list_only := true
       else if starts_with ~prefix:"-" a then go_fail (Printf.sprintf "unknown option `%s`" a)
       else pkgs := !pkgs @ [ a ])
    args;
  let pkgs = if !pkgs = [] then [ "." ] else !pkgs in
  let files = go_collect_files_for_pkgs ~include_tests:true pkgs in
  if files = [] then begin
    Printf.eprintf "x go fmt: no Go files in %s\n" (String.concat " " pkgs);
    exit 1
  end;
  List.iter
    (fun f ->
       let src =
         try read_file f
         with Sys_error msg -> Printf.eprintf "x go fmt: %s: %s\n" f msg; exit 1
       in
       let formatted = Xcli_toolchain_pure.format_go src in
       if formatted <> src then begin
         if !dry || !print_cmds then Printf.printf "gofmt -w %s\n" f;
         if not !dry then begin
           if !list_only then print_string (f ^ "\n")
           else begin
             (try write_file f formatted
              with Sys_error msg -> Printf.eprintf "x go fmt: %s: %s\n" f msg; exit 1);
             print_string (f ^ "\n")
           end
         end
       end)
    files;
  exit 0

let go_vet args =
  let json = ref false in
  let chdir = ref None in
  let pkgs = ref [] in
  let rec parse = function
    | [] -> ()
    | ("-json" | "--json") :: tl -> json := true; parse tl
    | "-C" :: v :: tl -> chdir := Some v; parse tl
    | tok :: tl when starts_with ~prefix:"-C=" tok -> chdir := Some (String.sub tok 3 (String.length tok - 3)); parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> pkgs := !pkgs @ [ tok ]; parse tl
  in
  parse args;
  go_apply_chdir !chdir;
  let pkgs = if !pkgs = [] then [ "." ] else !pkgs in
  let files = go_collect_files_for_pkgs ~include_tests:true pkgs in
  let diags = ref [] in
  List.iter
    (fun f ->
       match go_read_file f with
       | Error e -> Printf.eprintf "x go vet: %s\n" e; exit 1
       | Ok src ->
           let ds = Xcli_toolchain_pure.go_vet_source src in
           List.iter (fun d -> diags := !diags @ [ f ^ ":" ^ d ]) ds)
    files;
  if !json then
    print_string
      (json_object
         [ ("ok", json_bool (!diags = [])); ("diagnostics", json_strings !diags) ])
  else List.iter (fun d -> Printf.eprintf "%s\n" d) !diags;
  exit (if !diags = [] then 0 else 1)

let go_doc args =
  let pkgs = ref [] in
  List.iter
    (fun a ->
       if a = "-all" || a = "--all" || a = "-short" || a = "-src" || a = "-u" then ()
       else if starts_with ~prefix:"-" a then go_fail (Printf.sprintf "unknown option `%s`" a)
       else pkgs := !pkgs @ [ a ])
    args;
  let dir = ref "." in
  let symbol = ref None in
  List.iter
    (fun p ->
       if is_dir p then dir := p
       else if p = "." then dir := "."
       else symbol := Some p)
    !pkgs;
  let files =
    let entries = try Sys.readdir !dir |> Array.to_list |> List.sort String.compare with Sys_error _ -> [] in
    List.filter_map
      (fun name ->
         let full = join_path !dir name in
         if is_file full && ends_with ~suffix:".go" name && not (ends_with ~suffix:"_test.go" name) then Some full else None)
      entries
  in
  if files = [] then begin
    Printf.eprintf "x go doc: no Go files in %s\n" !dir;
    exit 1
  end;
  let b = Buffer.create 512 in
  List.iter (fun f -> match go_read_file f with Ok src -> Buffer.add_string b (Xcli_toolchain_pure.go_doc_source src) | Error _ -> ()) files;
  let text = Buffer.contents b in
  (match !symbol with
   | None -> print_string text
   | Some sym ->
       let lines = split_lines text in
       let matched = List.filter (fun l -> contains ~sub:sym l) lines in
       if matched = [] then begin
         Printf.eprintf "x go doc: no symbol `%s` in package\n" sym;
         exit 1
       end;
       List.iter (fun l -> print_string (l ^ "\n")) matched);
  exit 0

let go_list args =
  let json = ref false in
  let modules = ref false in
  let fmt_opt = ref None in
  let pkgs = ref [] in
  let rec parse = function
    | [] -> ()
    | ("-json" | "--json") :: tl -> json := true; parse tl
    | "-m" :: tl -> modules := true; parse tl
    | "-deps" :: tl -> parse tl
    | "-f" :: v :: tl -> fmt_opt := Some v; parse tl
    | tok :: tl when starts_with ~prefix:"-f=" tok -> fmt_opt := Some (String.sub tok 3 (String.length tok - 3)); parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> pkgs := !pkgs @ [ tok ]; parse tl
  in
  parse args;
  let module_path () =
    if is_file "go.mod" then try (parse_go_mod (read_file "go.mod")).gm_module with _ -> "" else ""
  in
  if !modules then begin
    let mp = module_path () in
    if mp = "" then begin
      Printf.eprintf "x go list: go.mod not found\n";
      exit 1
    end;
    if !json then
      print_string (json_object [ ("Path", json_string mp); ("Main", json_bool true); ("Dir", json_string (Sys.getcwd ())) ])
    else print_string (mp ^ "\n");
    exit 0
  end;
  let pkgs = if !pkgs = [] then [ "." ] else !pkgs in
  List.iter
    (fun pkg ->
       let dir = if is_dir pkg then pkg else "." in
       let base = module_path () in
       let rel =
         if pkg = "." || not (is_dir pkg) then ""
         else if starts_with ~prefix:"./" pkg then String.sub pkg 2 (String.length pkg - 2)
         else pkg
       in
       let import_path =
         if rel = "" then (if base <> "" then base else ".")
         else if base <> "" then base ^ "/" ^ rel
         else rel
       in
       let entries = try Sys.readdir dir |> Array.to_list |> List.sort String.compare with Sys_error _ -> [] in
       let go_files =
         List.filter
           (fun name ->
              let full = join_path dir name in
              is_file full && ends_with ~suffix:".go" name && not (ends_with ~suffix:"_test.go" name))
           entries
       in
       match !fmt_opt with
       | Some tmpl ->
           let s = replace_all ~sub:"{{.ImportPath}}" ~by:import_path tmpl in
           let s = replace_all ~sub:"{{.Dir}}" ~by:(if dir = "." then Sys.getcwd () else dir) s in
           let s = replace_all ~sub:"{{.Name}}" ~by:"main" s in
           print_string (s ^ "\n")
       | None ->
           if !json then
             print_string
               (json_object
                  [ ("ImportPath", json_string import_path); ("Name", json_string "main");
                    ("Dir", json_string dir); ("GoFiles", json_strings go_files) ])
           else print_string (import_path ^ "\n"))
    pkgs;
  exit 0

let go_fix args =
  let dry = ref false in
  let diff = ref false in
  let pkgs = ref [] in
  List.iter
    (fun a ->
       if a = "-n" then dry := true
       else if a = "-diff" then diff := true
       else if starts_with ~prefix:"-" a then go_fail (Printf.sprintf "unknown option `%s`" a)
       else pkgs := !pkgs @ [ a ])
    args;
  let files = go_collect_files_for_pkgs ~include_tests:true (if !pkgs = [] then [ "." ] else !pkgs) in
  List.iter
    (fun f ->
       match go_read_file f with
       | Error e -> Printf.eprintf "x go fix: %s\n" e; exit 1
       | Ok src ->
           let fixed = replace_all ~sub:"interface{}" ~by:"any" src in
           if fixed <> src then begin
             if !dry then Printf.printf "x go fix: would rewrite %s\n" f
             else if !diff then Printf.printf "--- %s\n+++ %s\n" f f
             else begin
               (try write_file f fixed with Sys_error msg -> Printf.eprintf "x go fix: %s: %s\n" f msg; exit 1);
               Printf.printf "x go fix: rewrote %s\n" f
             end
           end)
    files;
  exit 0

let go_generate args =
  let dry = ref false in
  let pkgs = ref [] in
  let rec parse = function
    | [] -> ()
    | "-n" :: tl -> dry := true; parse tl
    | ("-x" | "-v") :: tl -> parse tl
    | ("-run" | "-skip" | "-exec") :: _ :: tl -> parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> pkgs := !pkgs @ [ tok ]; parse tl
  in
  parse args;
  let files = go_collect_files_for_pkgs ~include_tests:true (if !pkgs = [] then [ "." ] else !pkgs) in
  let directives = ref [] in
  List.iter
    (fun f ->
       match go_read_file f with
       | Error _ -> ()
       | Ok src ->
           List.iter
             (fun line ->
                let t = trim line in
                if starts_with ~prefix:"//go:generate " t then
                  directives := !directives @ [ f ^ ": " ^ String.sub t 14 (String.length t - 14) ])
             (split_lines src))
    files;
  if !directives = [] then exit 0;
  if !dry then begin
    List.iter (fun d -> print_string (d ^ "\n")) !directives;
    exit 0
  end;
  Printf.eprintf "x go generate: %d external directive(s) found; the pure-X toolchain does not spawn external commands\n" (List.length !directives);
  exit 1

let go_tool args =
  let dry = ref false in
  let rest = ref [] in
  List.iter (fun a -> if a = "-n" then dry := true else rest := !rest @ [ a ]) args;
  match !rest with
  | [] ->
      print_string "x go tool: pure-X internal tools: build, doc, fix, fmt, test, vet\n";
      exit 0
  | name :: targs ->
      if !dry then begin
        print_string ("x go tool " ^ name ^ " " ^ String.concat " " targs ^ "\n");
        exit 0
      end;
      (match name with
       | "build" -> go_build targs
       | "test" -> go_test targs
       | "vet" -> go_vet targs
       | "doc" -> go_doc targs
       | "fmt" -> go_fmt targs
       | "fix" -> go_fix targs
       | _ -> go_fail (Printf.sprintf "unknown tool `%s` (pure-X internal tools: build, doc, fix, fmt, test, vet)" name))

(* ---- go.mod / go.work parsing ------------------------------------------ *)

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
  match read_go_mod () with
  | Error msg ->
      if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
      else Printf.eprintf "x go mod download: %s\n" msg;
      exit 1
  | Ok gm ->
      ignore gm;
      if !json then
        print_string (json_object [ ("ok", json_bool true); ("command", json_string "mod download"); ("exit_code", json_int 0) ]);
      exit 0

let go_render_mod gm =
  let b = Buffer.create 64 in
  Buffer.add_string b ("module " ^ gm.gm_module ^ "\n\n");
  if gm.gm_go <> "" then Buffer.add_string b ("go " ^ gm.gm_go ^ "\n\n");
  (match gm.gm_requires with
   | [] -> ()
   | [ (p, v) ] -> Buffer.add_string b ("require " ^ p ^ " " ^ v ^ "\n")
   | reqs ->
       Buffer.add_string b "require (\n";
       List.iter (fun (p, v) -> Buffer.add_string b ("\t" ^ p ^ " " ^ v ^ "\n")) reqs;
       Buffer.add_string b ")\n");
  (match gm.gm_replaces with
   | [] -> ()
   | [ (a, c) ] -> Buffer.add_string b ("replace " ^ a ^ " => " ^ c ^ "\n")
   | reps ->
       Buffer.add_string b "replace (\n";
       List.iter (fun (a, c) -> Buffer.add_string b ("\t" ^ a ^ " => " ^ c ^ "\n")) reps;
       Buffer.add_string b ")\n");
  Buffer.contents b

let go_mod_edit args =
  let module_opt = ref None in
  let go_opt = ref None in
  let require_adds = ref [] in
  let require_drops = ref [] in
  let replace_adds = ref [] in
  let replace_drops = ref [] in
  let print_only = ref false in
  let json = ref false in
  let rec parse = function
    | [] -> ()
    | "-print" :: tl -> print_only := true; parse tl
    | ("-json" | "--json") :: tl -> json := true; parse tl
    | "-fmt" :: tl -> parse tl
    | "-module" :: v :: tl -> module_opt := Some v; parse tl
    | tok :: tl when starts_with ~prefix:"-module=" tok -> module_opt := Some (String.sub tok 8 (String.length tok - 8)); parse tl
    | "-go" :: v :: tl -> go_opt := Some v; parse tl
    | tok :: tl when starts_with ~prefix:"-go=" tok -> go_opt := Some (String.sub tok 4 (String.length tok - 4)); parse tl
    | "-require" :: v :: tl -> require_adds := !require_adds @ [ v ]; parse tl
    | tok :: tl when starts_with ~prefix:"-require=" tok -> require_adds := !require_adds @ [ String.sub tok 9 (String.length tok - 9) ]; parse tl
    | "-droprequire" :: v :: tl -> require_drops := !require_drops @ [ v ]; parse tl
    | tok :: tl when starts_with ~prefix:"-droprequire=" tok -> require_drops := !require_drops @ [ String.sub tok 13 (String.length tok - 13) ]; parse tl
    | "-replace" :: v :: tl -> replace_adds := !replace_adds @ [ v ]; parse tl
    | tok :: tl when starts_with ~prefix:"-replace=" tok -> replace_adds := !replace_adds @ [ String.sub tok 9 (String.length tok - 9) ]; parse tl
    | "-dropreplace" :: v :: tl -> replace_drops := !replace_drops @ [ v ]; parse tl
    | tok :: tl when starts_with ~prefix:"-dropreplace=" tok -> replace_drops := !replace_drops @ [ String.sub tok 13 (String.length tok - 13) ]; parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: _ -> go_fail (Printf.sprintf "unexpected argument `%s`" tok)
  in
  parse args;
  match read_go_mod () with
  | Error msg ->
      if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
      else Printf.eprintf "x go mod edit: %s\n" msg;
      exit 1
  | Ok gm ->
      let cur_module = ref (match !module_opt with Some m -> m | None -> gm.gm_module) in
      let cur_go = ref (match !go_opt with Some g -> g | None -> gm.gm_go) in
      let cur_requires = ref gm.gm_requires in
      let cur_replaces = ref gm.gm_replaces in
      List.iter
        (fun spec ->
           match String.index_opt spec '@' with
           | Some i ->
               let p = String.sub spec 0 i in
               let v = String.sub spec (i + 1) (String.length spec - i - 1) in
               let reqs = List.filter (fun (rp, _) -> rp <> p) !cur_requires in
               cur_requires := reqs @ [ (p, v) ]
           | None -> go_fail (Printf.sprintf "invalid -require value `%s` (expected module@version)" spec))
        !require_adds;
      List.iter
        (fun p -> cur_requires := List.filter (fun (rp, _) -> rp <> p) !cur_requires)
        !require_drops;
      List.iter
        (fun spec ->
           match String.index_opt spec '=' with
           | Some i ->
               let a = String.sub spec 0 i in
               let c = String.sub spec (i + 1) (String.length spec - i - 1) in
               let reps = List.filter (fun (ra, _) -> ra <> a) !cur_replaces in
               cur_replaces := reps @ [ (a, c) ]
           | None -> go_fail (Printf.sprintf "invalid -replace value `%s` (expected old=new)" spec))
        !replace_adds;
      List.iter
        (fun p -> cur_replaces := List.filter (fun (ra, _) -> ra <> p) !cur_replaces)
        !replace_drops;
      let gm =
        { gm with
          gm_module = !cur_module;
          gm_go = !cur_go;
          gm_requires = !cur_requires;
          gm_replaces = !cur_replaces }
      in
      let text = go_render_mod gm in
      if !print_only then print_string text
      else (try write_file "go.mod" text with Sys_error msg -> fail_io ~cmd:"go" msg);
      if !json then print_string (json_object [ ("ok", json_bool true); ("module", json_string gm.gm_module) ]);
      exit 0

let go_mod_vendor args =
  let json = ref false in
  List.iter
    (fun a ->
       if a = "--json" || a = "-json" then json := true
       else if a = "-v" || a = "-e" then ()
       else if starts_with ~prefix:"-" a then go_fail (Printf.sprintf "unknown option `%s`" a)
       else go_fail (Printf.sprintf "unexpected argument `%s`" a))
    args;
  match read_go_mod () with
  | Error msg ->
      if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
      else Printf.eprintf "x go mod vendor: %s\n" msg;
      exit 1
  | Ok gm ->
      (try
         Xcli_util.mkdir_p "vendor";
         let b = Buffer.create 64 in
         List.iter (fun (m, v) -> Buffer.add_string b ("# " ^ m ^ " " ^ v ^ "\n## explicit\n")) gm.gm_requires;
         write_file (join_path "vendor" "modules.txt") (Buffer.contents b)
       with Sys_error msg -> fail_io ~cmd:"go" msg);
      if !json then print_string (json_object [ ("ok", json_bool true); ("vendor", json_string "vendor/modules.txt") ])
      else print_string "go: writing vendor/modules.txt\n";
      exit 0

let go_mod_why args =
  let pkgs = ref [] in
  List.iter
    (fun a ->
       if a = "-m" || a = "-vendor" then ()
       else if starts_with ~prefix:"-" a then go_fail (Printf.sprintf "unknown option `%s`" a)
       else pkgs := !pkgs @ [ a ])
    args;
  match read_go_mod () with
  | Error msg -> Printf.eprintf "x go mod why: %s\n" msg; exit 1
  | Ok gm ->
      let files = go_collect_files_for_pkgs ~include_tests:true [ "." ] in
      let imports = ref [] in
      List.iter (fun f -> match go_read_file f with Ok src -> imports := !imports @ go_imports_of_file src | Error _ -> ()) files;
      let imports = List.sort_uniq String.compare !imports in
      let targets = if !pkgs = [] then [ gm.gm_module ] else !pkgs in
      List.iter
        (fun pkg ->
           print_string ("# " ^ pkg ^ "\n");
           let needed =
             List.exists (fun imp -> imp = pkg || starts_with ~prefix:(pkg ^ "/") imp) imports
           in
           if needed then print_string (gm.gm_module ^ "\n")
           else print_string ("(main module does not need package " ^ pkg ^ ")\n"))
        targets;
      exit 0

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
      | "edit" -> go_mod_edit rest
      | "vendor" -> go_mod_vendor rest
      | "why" -> go_mod_why rest
      | tok when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
      | other -> go_fail (Printf.sprintf "unknown command `%s` (expected init, tidy, verify, graph, download, edit, vendor, or why)" other))

(* ---- go.work ------------------------------------------------------------ *)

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

let go_work_edit args =
  let uses_add = ref [] in
  let uses_drop = ref [] in
  let go_opt = ref None in
  let print_only = ref false in
  let json = ref false in
  let rec parse = function
    | [] -> ()
    | "-print" :: tl -> print_only := true; parse tl
    | ("-json" | "--json") :: tl -> json := true; parse tl
    | "-fmt" :: tl -> parse tl
    | "-use" :: v :: tl -> uses_add := !uses_add @ [ v ]; parse tl
    | tok :: tl when starts_with ~prefix:"-use=" tok -> uses_add := !uses_add @ [ String.sub tok 5 (String.length tok - 5) ]; parse tl
    | "-dropuse" :: v :: tl -> uses_drop := !uses_drop @ [ v ]; parse tl
    | tok :: tl when starts_with ~prefix:"-dropuse=" tok -> uses_drop := !uses_drop @ [ String.sub tok 9 (String.length tok - 9) ]; parse tl
    | "-go" :: v :: tl -> go_opt := Some v; parse tl
    | tok :: tl when starts_with ~prefix:"-go=" tok -> go_opt := Some (String.sub tok 4 (String.length tok - 4)); parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: _ -> go_fail (Printf.sprintf "unexpected argument `%s`" tok)
  in
  parse args;
  let existing = if is_file "go.work" then parse_go_work (read_file "go.work") else [] in
  let uses = ref existing in
  List.iter (fun d -> if not (List.mem d !uses) then uses := !uses @ [ d ]) !uses_add;
  List.iter (fun d -> uses := List.filter (fun u -> u <> d) !uses) !uses_drop;
  ignore go_opt;
  let text = render_go_work !uses in
  if !print_only then print_string text
  else (try write_file "go.work" text with Sys_error msg -> fail_io ~cmd:"go" msg);
  if !json then print_string (json_object [ ("ok", json_bool true); ("use", json_strings !uses) ]);
  exit 0

let go_work_sync args =
  let json = ref false in
  List.iter
    (fun a ->
       if a = "--json" || a = "-json" then json := true
       else if a = "-v" then ()
       else if starts_with ~prefix:"-" a then go_fail (Printf.sprintf "unknown option `%s`" a)
       else go_fail (Printf.sprintf "unexpected argument `%s`" a))
    args;
  if not (is_file "go.work") then begin
    if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string "go.work not found") ])
    else Printf.eprintf "x go work sync: go.work not found\n";
    exit 1
  end;
  let uses = parse_go_work (read_file "go.work") in
  let missing =
    List.filter (fun d -> not (is_file (join_path d "go.mod"))) uses
  in
  if missing <> [] then begin
    let msg = "workspace directory missing go.mod: " ^ String.concat ", " missing in
    if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
    else Printf.eprintf "x go work sync: %s\n" msg;
    exit 1
  end;
  if !json then print_string (json_object [ ("ok", json_bool true); ("use", json_strings uses) ]);
  exit 0

let go_work_vendor args =
  let json = ref false in
  List.iter
    (fun a ->
       if a = "--json" || a = "-json" then json := true
       else if a = "-v" || a = "-e" then ()
       else if starts_with ~prefix:"-" a then go_fail (Printf.sprintf "unknown option `%s`" a)
       else go_fail (Printf.sprintf "unexpected argument `%s`" a))
    args;
  if not (is_file "go.work") then begin
    if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string "go.work not found") ])
    else Printf.eprintf "x go work vendor: go.work not found\n";
    exit 1
  end;
  let uses = parse_go_work (read_file "go.work") in
  (try
     Xcli_util.mkdir_p "vendor";
     let b = Buffer.create 64 in
     List.iter
       (fun d ->
          let mpath = join_path d "go.mod" in
          if is_file mpath then begin
            let gm = parse_go_mod (read_file mpath) in
            Buffer.add_string b ("# " ^ gm.gm_module ^ "\n## explicit; go " ^ gm.gm_go ^ "\n")
          end)
       uses;
     write_file (join_path "vendor" "modules.txt") (Buffer.contents b)
   with Sys_error msg -> fail_io ~cmd:"go" msg);
  if !json then print_string (json_object [ ("ok", json_bool true); ("vendor", json_string "vendor/modules.txt") ])
  else print_string "go: writing vendor/modules.txt\n";
  exit 0

let go_work args =
  match args with
  | [] | [ "-h" ] | [ "--help" ] -> print_string (Xcli_toolchain_help.go_cmd_help "work"); exit 0
  | sub :: rest -> (
      match sub with
      | "init" -> go_work_init rest
      | "use" -> go_work_use rest
      | "edit" -> go_work_edit rest
      | "sync" -> go_work_sync rest
      | "vendor" -> go_work_vendor rest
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
          (match sub with
           | "build" -> go_build rest
           | "run" -> go_run rest
           | "test" -> go_test rest
           | "fmt" -> go_fmt rest
           | "vet" -> go_vet rest
           | "doc" -> go_doc rest
           | "env" -> go_env rest
           | "version" -> go_version rest
           | "list" -> go_list rest
           | "tool" -> go_tool rest
           | "fix" -> go_fix rest
           | "generate" -> go_generate rest
           | _ -> go_fail (Printf.sprintf "unknown command `%s`" sub))
      | tok when starts_with ~prefix:"-" tok -> go_fail (Printf.sprintf "unknown option `%s`" tok)
      | other ->
          go_fail
            (Printf.sprintf
               "unknown command `%s` (expected build, run, test, fmt, vet, doc, env, version, mod, list, clean, tool, fix, generate, work, or help)"
               other))
