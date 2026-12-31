(* Command-line interface for the X compiler. *)

(* Diagnostics and JSON must be byte-identical on every platform: keep
   stdout/stderr in binary mode on Windows (OCaml text mode turns LF into
   CRLF, which breaks LF-normalised goldens and JSON line framing). *)
let () = if Sys.win32 then (set_binary_mode_out stdout true; set_binary_mode_out stderr true)

let read_file path =
  let ic = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr ic)
    (fun () -> really_input_string ic (in_channel_length ic))

let write_file path content =
  let oc = open_out_bin path in
  Fun.protect
    ~finally:(fun () -> close_out_noerr oc)
    (fun () -> output_string oc content)

let report_error file src (pos : Ast.pos) msg =
  (* Strip a trailing CR from the echoed source line and write diagnostics
     with explicit LF on Windows so human-readable errors match the JSON
     diagnostics (which are always LF) and the stage1 frontend. *)
  let strip_cr line =
    let n = String.length line in
    if n > 0 && line.[n - 1] = '\r' then String.sub line 0 (n - 1) else line
  in
  Printf.eprintf "%s:%d:%d: error: %s\n" file pos.Ast.line pos.Ast.col msg;
  let lines = String.split_on_char '\n' src |> List.map strip_cr in
  if pos.line >= 1 && pos.line <= List.length lines then begin
    let line = List.nth lines (pos.line - 1) in
    Printf.eprintf "  %s\n" line;
    let prefix_len = max 0 (pos.col - 1) in
    let prefix = if prefix_len > String.length line then String.length line else prefix_len in
    Printf.eprintf "  %s^\n" (String.make prefix ' ')
  end

(* Frontend pipeline identical to [Driver.lower_source], but reports which
   phase raised [Ast.Error] so diagnostic classification can choose the right
   fallback code when a message template is not yet in [Xdiag]. *)
let lower_source_phased src =
  let phase = ref "parse" in
  try
    let prog = Driver.parse_source src in
    phase := "load";
    let prog = Stdlib_loader.load_imports prog in
    phase := "interface";
    Interface_check.check_program prog;
    phase := "lower";
    Ok (Lower.lower_program prog)
  with Ast.Error (pos, msg) -> Error (!phase, pos, msg)

exception Frontend_error of string * Ast.pos * string

let run_process prog args =
  let argv = Array.of_list (prog :: args) in
  let pid = Unix.create_process prog argv Unix.stdin Unix.stdout Unix.stderr in
  let _, status = Unix.waitpid [] pid in
  match status with
  | Unix.WEXITED c -> c
  | Unix.WSIGNALED s -> 128 + s
  | Unix.WSTOPPED s -> 128 + s

(* Locate the LLVM IR compiler used by the zero-C LLVM release backend.
   Honours X_CLANG / X_LLVM_CC, then the default LLVM install on Windows,
   and finally falls back to `clang` on PATH. *)
let find_clang () =
  let from_env name =
    match Sys.getenv_opt name with
    | Some v when String.trim v <> "" -> Some (String.trim v)
    | _ -> None
  in
  match from_env "X_CLANG" with
  | Some v -> v
  | None -> (
      match from_env "X_LLVM_CC" with
      | Some v -> v
      | None ->
          if Sys.win32 then
            let candidates =
              [
                "C:/Program Files/LLVM/bin/clang.exe";
                "C:/Program Files/LLVM/bin/clang";
              ]
            in
            (match List.find_opt Sys.file_exists candidates with
             | Some p -> p
             | None -> "clang")
          else "clang")

let compile_argv ~mode ~cc ~cflags ~opt ~debug ~target ~c_compile_args
    ~c_link_args ~c_file ~out_file =
  let prog, args =
    Xcli_env.compile_argv ~mode ~cc ~cflags ~opt_level:opt ~debug ~target
      ~c_compile_args ~c_link_args ~c_file ~out_file
  in
  (prog, args, Xcli_util.command_line prog args)

let actual_executable out =
  if Sys.win32 && not (Filename.check_suffix out ".exe") then out ^ ".exe" else out

let has_prefix ~prefix s =
  let n = String.length prefix in
  String.length s >= n && String.sub s 0 n = prefix

let strip_prefix ~prefix s =
  let n = String.length prefix in
  if String.length s >= n && String.sub s 0 n = prefix then
    Some (String.sub s n (String.length s - n))
  else None

let is_option tok = String.length tok > 0 && tok.[0] = '-'

(* ---- global options ---------------------------------------------------- *)

type globals = { mutable verbose : bool; mutable quiet : bool; mutable color : string }

let new_globals () = { verbose = false; quiet = false; color = "auto" }

let cmd_prefix = function "" -> "x" | cmd -> "x " ^ cmd

let fail_cmd cmd msg =
  Printf.eprintf "%s: %s\n%s\n" (cmd_prefix cmd) msg (Xcli_help.for_command cmd);
  exit 2

let valid_color = function "auto" | "always" | "never" -> true | _ -> false

let set_color g ~cmd v =
  if not (valid_color v) then
    fail_cmd cmd
      (Printf.sprintf "invalid --color value `%s` (expected auto, always, or never)" v);
  g.color <- v

(* Try to consume one leading global option; returns the remaining args. *)
let consume_global g ~cmd = function
  | ("-v" | "--verbose") :: tl ->
      g.verbose <- true;
      Some tl
  | ("-q" | "--quiet") :: tl ->
      g.quiet <- true;
      Some tl
  | "--color" :: v :: tl ->
      set_color g ~cmd v;
      Some tl
  | "--color" :: [] -> fail_cmd cmd "option `--color` requires a value"
  | tok :: tl -> (
      match strip_prefix ~prefix:"--color=" tok with
      | Some v ->
          set_color g ~cmd v;
          Some tl
      | None -> None)
  | [] -> None

(* Remove global options from anywhere in [args] (used by commands that take
   no value-bearing options which could look like global flags).  Scanning
   stops before [stop_tokens] so pass-through arguments (such as x test -args)
   keep everything after the marker verbatim. *)
let filter_globals ?(stop_tokens = []) g ~cmd args =
  let rec loop acc = function
    | [] -> List.rev acc
    | (tok :: _) as rest when List.mem tok stop_tokens ->
        List.rev_append acc rest
    | rest -> (
        match consume_global g ~cmd rest with
        | Some rest' -> loop acc rest'
        | None -> (
            match rest with
            | tok :: tl -> loop (tok :: acc) tl
            | [] -> List.rev acc))
  in
  loop [] args

(* ---- shared diagnostics / output path helpers -------------------------- *)

let print_json_diagnostics ~ok diagnostics =
  print_string (Xcli_json.render ~ok diagnostics);
  flush stdout

let ends_with_sep p =
  let n = String.length p in
  n > 0 && (p.[n - 1] = '/' || p.[n - 1] = '\\')

let is_existing_dir p =
  try Sys.file_exists p && Sys.is_directory p with Sys_error _ -> false

let rec strip_trailing_seps p =
  let n = String.length p in
  if n > 1 && (p.[n - 1] = '/' || p.[n - 1] = '\\') then
    let q = String.sub p 0 (n - 1) in
    if q = "" || (String.length q = 2 && q.[1] = ':') then p
    else strip_trailing_seps q
  else String.sub p 0 n

let join_dir dir name =
  if dir = "" then name
  else if ends_with_sep dir then dir ^ name
  else Filename.concat dir name

let rec ensure_dir cmd dir =
  if dir = "" || dir = "." || is_existing_dir dir then ()
  else if Sys.file_exists dir then
    fail_cmd cmd (Printf.sprintf "output path `%s` is not a directory" dir)
  else begin
    let parent = Filename.dirname dir in
    if parent <> dir then ensure_dir cmd parent;
    try Unix.mkdir dir 0o755 with
    | Unix.Unix_error (Unix.EEXIST, _, _) -> ()
    | Unix.Unix_error (e, _, _) ->
        fail_cmd cmd
          (Printf.sprintf "cannot create output directory `%s`: %s" dir
             (Unix.error_message e))
  end

let resolve_output ~create ~cmd ~out ~base ~ext =
  match out with
  | None -> base ^ ext
  | Some raw ->
      if raw = "" then fail_cmd cmd "empty output path";
      if ends_with_sep raw || is_existing_dir raw then begin
        let dir = strip_trailing_seps raw in
        if create then ensure_dir cmd dir;
        join_dir dir (base ^ ext)
      end else raw

let source_base file =
  let b = Filename.basename file in
  try Filename.chop_extension b with Invalid_argument _ -> b

let validate_opt_level ~cmd v =
  match v with
  | "0" | "1" | "2" | "3" | "s" -> v
  | _ ->
      fail_cmd cmd
        (Printf.sprintf "invalid optimization level `%s` (expected 0, 1, 2, 3, or s)" v)

let validate_message_format ~cmd fmt =
  if fmt = "json" then true
  else fail_cmd cmd (Printf.sprintf "unsupported message format `%s` (expected json)" fmt)

let validate_jobs ~cmd v =
  match int_of_string_opt (String.trim v) with
  | Some n when n > 0 -> n
  | _ ->
      fail_cmd cmd
        (Printf.sprintf "invalid job count `%s` (expected a positive integer)" v)

(* ---- C compiler pass-through options (x build / x run) ------------------ *)

type c_pass_through = {
  mutable c_compile_args : string list;
  mutable c_link_args : string list;
}

let new_c_pass_through () = { c_compile_args = []; c_link_args = [] }

let c_nonempty ~cmd ~opt ~what v =
  if String.trim v = "" then
    fail_cmd cmd
      (Printf.sprintf "option `%s` requires a non-empty %s" opt what);
  v

let c_existing_dir ~cmd ~opt ~kind v =
  if String.trim v = "" then
    fail_cmd cmd
      (Printf.sprintf "option `%s` requires a non-empty directory" opt);
  if not (is_existing_dir v) then
    fail_cmd cmd
      (Printf.sprintf "%s directory `%s` does not exist or is not a directory"
         kind v)

let c_existing_file ~cmd ~opt ~kind v =
  if String.trim v = "" then
    fail_cmd cmd
      (Printf.sprintf "option `%s` requires a non-empty file" opt);
  let ok =
    try Sys.file_exists v && not (Sys.is_directory v) with Sys_error _ -> false
  in
  if not ok then
    fail_cmd cmd
      (Printf.sprintf "%s file `%s` does not exist or is not a file" kind v)

(* Boolean clang flags forwarded verbatim before the generated C input.
   Each is present in the clang 22.1.8 (zig cc) help baseline. *)
let c_bool_passthrough_flags =
  [ "-ffreestanding"; "-fno-builtin"; "-fcommon"; "-fno-common";
    "-fomit-frame-pointer"; "-fstack-protector"; "-fstack-protector-strong";
    "-fstack-protector-all"; "-fno-stack-protector"; "-nostdlibinc";
    "-nobuiltininc"; "-pedantic"; "-Qunused-arguments";
    "-ffunction-sections"; "-fdata-sections"; "-fno-plt" ]

let parse_c_passthrough ~cmd sink args =
  let add_compile xs = sink.c_compile_args <- sink.c_compile_args @ xs in
  let add_link xs = sink.c_link_args <- sink.c_link_args @ xs in
  let check_payload ~opt prefix tok =
    let n = String.length prefix in
    let v = String.sub tok n (String.length tok - n) in
    if String.trim v = "" then
      fail_cmd cmd
        (Printf.sprintf "option `%s` requires a non-empty argument" opt)
  in
  let forward_equals ~opt tok =
    let prefix = opt ^ "=" in
    let v =
      String.sub tok (String.length prefix) (String.length tok - String.length prefix)
    in
    if String.trim v = "" then
      fail_cmd cmd
        (Printf.sprintf "option `%s=<value>` requires a non-empty value" opt);
    add_compile [ tok ]
  in
  match args with
  | "-nostdinc" :: tl ->
      add_compile [ "-nostdinc" ];
      Some tl
  | "-pthread" :: tl ->
      add_compile [ "-pthread" ];
      Some tl
  | "-pipe" :: tl ->
      add_compile [ "-pipe" ];
      Some tl
  | "-w" :: tl ->
      add_compile [ "-w" ];
      Some tl
  | "-D" :: [] -> fail_cmd cmd "option `-D` requires a value"
  | "-D" :: v :: tl ->
      add_compile [ "-D"; c_nonempty ~cmd ~opt:"-D" ~what:"macro" v ];
      Some tl
  | "-U" :: [] -> fail_cmd cmd "option `-U` requires a value"
  | "-U" :: v :: tl ->
      add_compile [ "-U"; c_nonempty ~cmd ~opt:"-U" ~what:"macro" v ];
      Some tl
  | "-isystem" :: [] -> fail_cmd cmd "option `-isystem` requires a value"
  | "-isystem" :: v :: tl ->
      c_existing_dir ~cmd ~opt:"-isystem" ~kind:"system include" v;
      add_compile [ "-isystem"; v ];
      Some tl
  | "-include" :: [] -> fail_cmd cmd "option `-include` requires a value"
  | "-include" :: v :: tl ->
      c_existing_file ~cmd ~opt:"-include" ~kind:"include" v;
      add_compile [ "-include"; v ];
      Some tl
  | "-imacros" :: [] -> fail_cmd cmd "option `-imacros` requires a value"
  | "-imacros" :: v :: tl ->
      c_existing_file ~cmd ~opt:"-imacros" ~kind:"macro include" v;
      add_compile [ "-imacros"; v ];
      Some tl
  | "-iquote" :: [] -> fail_cmd cmd "option `-iquote` requires a value"
  | "-iquote" :: v :: tl ->
      c_existing_dir ~cmd ~opt:"-iquote" ~kind:"quote include" v;
      add_compile [ "-iquote"; v ];
      Some tl
  | "-idirafter" :: [] -> fail_cmd cmd "option `-idirafter` requires a value"
  | "-idirafter" :: v :: tl ->
      c_existing_dir ~cmd ~opt:"-idirafter" ~kind:"after include" v;
      add_compile [ "-idirafter"; v ];
      Some tl
  | "-isystem-after" :: [] ->
      fail_cmd cmd "option `-isystem-after` requires a value"
  | "-isystem-after" :: v :: tl ->
      c_existing_dir ~cmd ~opt:"-isystem-after" ~kind:"system include after" v;
      add_compile [ "-isystem-after"; v ];
      Some tl
  | "-isysroot" :: [] -> fail_cmd cmd "option `-isysroot` requires a value"
  | "-isysroot" :: v :: tl ->
      c_existing_dir ~cmd ~opt:"-isysroot" ~kind:"sysroot" v;
      add_compile [ "-isysroot"; v ];
      Some tl
  | "-march" :: _ ->
      fail_cmd cmd "option `-march` requires a value (use -march=<value>)"
  | tok :: tl when has_prefix ~prefix:"-march=" tok ->
      forward_equals ~opt:"-march" tok;
      Some tl
  | "-mtune" :: _ ->
      fail_cmd cmd "option `-mtune` requires a value (use -mtune=<value>)"
  | tok :: tl when has_prefix ~prefix:"-mtune=" tok ->
      forward_equals ~opt:"-mtune" tok;
      Some tl
  | "-mcpu" :: _ ->
      fail_cmd cmd "option `-mcpu` requires a value (use -mcpu=<value>)"
  | tok :: tl when has_prefix ~prefix:"-mcpu=" tok ->
      forward_equals ~opt:"-mcpu" tok;
      Some tl
  | "-fvisibility" :: _ ->
      fail_cmd cmd
        "option `-fvisibility` requires a value (use -fvisibility=<value>)"
  | tok :: tl when has_prefix ~prefix:"-fvisibility=" tok ->
      forward_equals ~opt:"-fvisibility" tok;
      Some tl
  | tok :: tl when List.mem tok c_bool_passthrough_flags ->
      add_compile [ tok ];
      Some tl
  | "-L" :: [] -> fail_cmd cmd "option `-L` requires a value"
  | "-L" :: v :: tl ->
      c_existing_dir ~cmd ~opt:"-L" ~kind:"library" v;
      add_link [ "-L"; v ];
      Some tl
  | "-Xlinker" :: [] -> fail_cmd cmd "option `-Xlinker` requires a value"
  | "-Xlinker" :: v :: tl ->
      add_link [ "-Xlinker"; c_nonempty ~cmd ~opt:"-Xlinker" ~what:"argument" v ];
      Some tl
  | tok :: tl when has_prefix ~prefix:"-D" tok && String.length tok > 2 ->
      let v = String.sub tok 2 (String.length tok - 2) in
      add_compile [ "-D"; c_nonempty ~cmd ~opt:"-D" ~what:"macro" v ];
      Some tl
  | tok :: tl when has_prefix ~prefix:"-U" tok && String.length tok > 2 ->
      let v = String.sub tok 2 (String.length tok - 2) in
      add_compile [ "-U"; c_nonempty ~cmd ~opt:"-U" ~what:"macro" v ];
      Some tl
  | tok :: tl when has_prefix ~prefix:"-L" tok && String.length tok > 2 ->
      let v = String.sub tok 2 (String.length tok - 2) in
      c_existing_dir ~cmd ~opt:"-L" ~kind:"library" v;
      add_link [ "-L"; v ];
      Some tl
  | tok :: tl when has_prefix ~prefix:"-Wl," tok ->
      check_payload ~opt:"-Wl,<arg>" "-Wl," tok;
      add_link [ tok ];
      Some tl
  | tok :: tl when has_prefix ~prefix:"-Wa," tok ->
      check_payload ~opt:"-Wa,<arg>" "-Wa," tok;
      add_compile [ tok ];
      Some tl
  | tok :: tl when has_prefix ~prefix:"-Wp," tok ->
      check_payload ~opt:"-Wp,<arg>" "-Wp," tok;
      add_compile [ tok ];
      Some tl
  | _ -> None

type chdir_state = { mutable chdir_used : bool; mutable seen_command_arg : bool }

let new_chdir_state () = { chdir_used = false; seen_command_arg = false }

(* Go-style `-C <dir>`: must be the first non-global option; changes the
   working directory immediately so every later relative path (input file,
   package pattern, -o, -I, -L, --cc) and the child compiler/program are
   resolved in <dir>.  The CLI runs one command per process, so the process
   exits from <dir>; there is no persistent state to restore. *)
let parse_chdir ~cmd st args =
  match args with
  | "-C" :: [] -> fail_cmd cmd "option `-C` requires a value"
  | "-C" :: v :: tl ->
      if st.chdir_used then
        fail_cmd cmd "option `-C` may only be specified once";
      if st.seen_command_arg then
        fail_cmd cmd "option `-C` must be the first option";
      if String.trim v = "" then
        fail_cmd cmd "option `-C` requires a non-empty directory";
      if not (is_existing_dir v) then
        fail_cmd cmd
          (Printf.sprintf
             "working directory `%s` does not exist or is not a directory" v);
      ignore (Xcache.build_id ());
      (try Sys.chdir v
       with Sys_error msg ->
         fail_cmd cmd
           (Printf.sprintf "cannot change directory to `%s`: %s" v msg));
      st.chdir_used <- true;
      st.seen_command_arg <- true;
      Some tl
  | _ -> None

let help_for cmd = Xcli_help.for_command cmd

(* ---- help / version / env ---------------------------------------------- *)

let handle_help g rest =
  let rest = filter_globals g ~cmd:"help" rest in
  match rest with
  | [] | "-h" :: _ | "--help" :: _ -> print_string Xcli_help.usage
  | cmd :: [] -> (
      match Xcli_help.command_help cmd with
      | Some text -> print_string text
      | None ->
          Printf.eprintf "x help: unknown command `%s`\n%s\n" cmd Xcli_help.usage;
          exit 2)
  | _ :: extra :: _ ->
      Printf.eprintf "x help: unexpected argument `%s`\n%s\n" extra Xcli_help.usage;
      exit 2

let handle_version g rest =
  let rec parse short args =
    match consume_global g ~cmd:"version" args with
    | Some rest -> parse short rest
    | None -> (
        match args with
        | [] -> short
        | ("--help" | "-h") :: _ ->
            print_string (help_for "version");
            exit 0
        | "--short" :: tl -> parse true tl
        | tok :: _ when is_option tok ->
            fail_cmd "version" (Printf.sprintf "unknown option `%s`" tok)
        | tok :: _ -> fail_cmd "version" (Printf.sprintf "unexpected argument `%s`" tok))
  in
  let short = parse false rest in
  if short then Printf.printf "%s\n%!" Xcli_env.version
  else Printf.printf "x %s (frontend OCaml %s)\n%!" Xcli_env.version Sys.ocaml_version

let handle_env g rest =
  let json = ref false in
  let rec parse acc args =
    match consume_global g ~cmd:"env" args with
    | Some rest -> parse acc rest
    | None -> (
        match args with
        | [] -> List.rev acc
        | ("--help" | "-h") :: _ ->
            print_string (help_for "env");
            exit 0
        | ("--json" | "-json") :: tl ->
            json := true;
            parse acc tl
        | tok :: _ when is_option tok ->
            fail_cmd "env" (Printf.sprintf "unknown option `%s`" tok)
        | tok :: tl -> parse (tok :: acc) tl)
  in
  let emit_json pairs =
    let pairs =
      List.sort (fun (a, _) (b, _) -> String.compare a b) pairs
      |> List.sort_uniq (fun (a, _) (b, _) -> String.compare a b)
    in
    print_string
      (Xcli_json.render_object
         (List.map (fun (name, value) -> (name, Xcli_json.string_json value))
            pairs));
    flush stdout
  in
  match parse [] rest with
  | [] ->
      if !json then emit_json (Xcli_env.env_values ())
      else
        List.iter
          (fun (name, value) -> Printf.printf "%s=%s\n" name value)
          (Xcli_env.env_values ())
  | names ->
      let pairs =
        List.map
          (fun name ->
             match Xcli_env.env_lookup name with
             | Some value -> (name, value)
             | None ->
                 fail_cmd "env"
                   (Printf.sprintf "unknown variable `%s`" name))
          names
      in
      if !json then emit_json pairs
      else List.iter (fun (_, value) -> Printf.printf "%s\n" value) pairs

(* ---- check ------------------------------------------------------------- *)

let handle_check g rest =
  let files = ref [] in
  let json = ref false in
  let includes = ref [] in
  let add_include v =
    if v = "" then fail_cmd "check" "option `-I` requires a non-empty directory";
    if not (is_existing_dir v) then
      fail_cmd "check"
        (Printf.sprintf "include directory `%s` does not exist or is not a directory"
           v);
    if not (List.mem v !includes) then includes := !includes @ [ v ]
  in
  let rec parse args =
    match consume_global g ~cmd:"check" args with
    | Some rest -> parse rest
    | None -> (
        match args with
        | [] -> ()
        | ("--help" | "-h") :: _ ->
            print_string (help_for "check");
            exit 0
        | "--json" :: tl ->
            json := true;
            parse tl
        | "--message-format" :: v :: tl ->
            if validate_message_format ~cmd:"check" v then json := true;
            parse tl
        | "--message-format" :: [] ->
            fail_cmd "check" "option `--message-format` requires a value"
        | "--message-format=json" :: tl ->
            json := true;
            parse tl
        | tok :: tl when has_prefix ~prefix:"--message-format=" tok -> (
            match strip_prefix ~prefix:"--message-format=" tok with
            | Some v ->
                if validate_message_format ~cmd:"check" v then json := true;
                parse tl
            | None -> parse tl)
        | "-I" :: v :: tl ->
            add_include v;
            parse tl
        | "-I" :: [] -> fail_cmd "check" "option `-I` requires a value"
        | tok :: tl when has_prefix ~prefix:"-I" tok && String.length tok > 2 -> (
            match strip_prefix ~prefix:"-I" tok with
            | Some v ->
                add_include v;
                parse tl
            | None -> parse tl)
        | tok :: _ when is_option tok ->
            fail_cmd "check" (Printf.sprintf "unknown option `%s`" tok)
        | tok :: tl ->
            files := !files @ [ tok ];
            parse tl)
  in
  parse rest;
  List.iter Stdlib_loader.add_search_dir !includes;
  let files = !files in
  if files = [] then fail_cmd "check" "missing input file";
  let fail_pattern ~arg msg =
    if !json then begin
      print_json_diagnostics ~ok:false
        [ Xdiag.error_diag ~phase:"cli" ~file:arg ~line:0 ~column:0 ~message:msg
            () ];
      exit 2
    end else begin
      Printf.eprintf "x check: %s\n" msg;
      exit 2
    end
  in
  let files =
    List.concat_map
      (fun arg ->
         if Xcli_pkg.is_pattern_arg arg then
           match Xcli_pkg.expand_files ~pattern:arg ~cwd:(Sys.getcwd ()) with
           | Error msg -> fail_pattern ~arg msg
           | Ok [] ->
               fail_pattern ~arg
                 (Printf.sprintf "no X source files matched `%s`" arg)
           | Ok fs -> fs
         else [ arg ])
      files
  in
  let diagnostics = ref [] in
  let had_error = ref false in
  let had_missing = ref false in
  let rec loop = function
    | [] -> ()
    | file :: rest -> (
        match (try Ok (read_file file) with Sys_error msg -> Error msg) with
        | Error msg ->
            if !json then
              diagnostics :=
                Xdiag.error_diag ~phase:"io" ~file ~line:0 ~column:0
                  ~message:msg ()
                :: !diagnostics
            else Printf.eprintf "x: %s\n" msg;
            had_missing := true
        | Ok src ->
            let outcome =
              try
                match lower_source_phased src with
                | Ok _ -> `Ok
                | Error (phase, pos, msg) -> `Frontend (phase, pos, msg)
              with Failure msg -> `Failure msg
            in
            (match outcome with
             | `Ok -> ()
             | `Frontend (phase, pos, msg) ->
                 if !json then
                   diagnostics :=
                     Xdiag.error_diag ~phase ~file ~line:pos.Ast.line
                       ~column:pos.Ast.col ~message:msg ()
                     :: !diagnostics
                 else report_error file src pos msg;
                 had_error := true
             | `Failure msg ->
                 if !json then
                   diagnostics :=
                     Xdiag.error_diag ~phase:"internal" ~file ~line:0
                       ~column:0 ~message:msg ()
                     :: !diagnostics
                 else Printf.eprintf "%s: error: %s\n" file msg;
                 had_error := true);
            loop rest)
  in
  loop files;
  if !json then
    print_json_diagnostics
      ~ok:(not !had_error && not !had_missing)
      (List.rev !diagnostics);
  if !had_missing then exit 2 else if !had_error then exit 1 else exit 0

(* ---- build ------------------------------------------------------------- *)

type emit_kind = Emit_exe | Emit_c | Emit_xir

let parse_emit_kind = function
  | "exe" -> Emit_exe
  | "c" -> Emit_c
  | "xir" -> Emit_xir
  | v ->
      fail_cmd "build"
        (Printf.sprintf "invalid --emit value `%s` (expected c, xir, or exe)" v)

(* ---- stage0 FTLC-aligned driver helpers (pipeline/facts/cache) --------- *)

let default_cache_enabled () =
  match Sys.getenv_opt "X_BUILD_CACHE" with
  | Some s -> (
      match String.lowercase_ascii (String.trim s) with
      | "1" | "on" | "true" | "yes" -> true
      | _ -> false)
  | None -> false

let stage0_cache_root () = Filename.concat (Xcli_env.cache ()) "stage0"

let resolve_pipeline ~cmd spec =
  match Xir_pipeline.resolve spec with
  | Ok (name, passes) -> (name, passes)
  | Error msg -> fail_cmd cmd msg

let run_pipeline_for_cli ~cmd ~source ~pipeline ~facts ?jobs xir =
  let pipeline_name, passes = resolve_pipeline ~cmd pipeline in
  if passes = [] && facts = None then xir
  else
    let policy =
      match jobs with
      | Some n -> Xparallel.default_policy_with_workers n
      | None -> Xparallel.default_policy ()
    in
    let result =
      Xir_pipeline.run_program ~policy ~pipeline_name ~passes xir
    in
    (match facts with
     | Some path ->
         let build_id = Xcache.build_id () in
         write_file path
           (Xir_facts.render ~source ~version:Xcli_env.version ~build_id result)
     | None -> ());
    result.output_program

let handle_build g rest =
  let out = ref None in
  let emit_c = ref None in
  let emit_xir = ref None in
  let emit_kind = ref Emit_exe in
  let native = ref false in
  let cc = ref (Xcli_env.cc_command ()) in
  let cflags = ref (Xcli_env.cflags ()) in
  let opt = ref "3" in
  let debug = ref false in
  let target = ref None in
  let json = ref false in
  let file = ref None in
  let mode = ref Xcli_env.Link in
  let dry_run = ref false in
  let xflag = ref false in
  let includes = ref [] in
  let commands = ref [] in
  let pipeline = ref "legacy" in
  let facts = ref None in
  let jobs = ref None in
  let cache_on = ref (default_cache_enabled ()) in
  let force_rebuild = ref false in
  let emit_llvm = ref None in
  let jit = ref false in
  let interp = ref false in
  let legacy_c = ref false in
  let release = ref false in
  let gc = ref Xcli_hooks.default_gc in
  let add_include v =
    if v = "" then fail_cmd "build" "option `-I` requires a non-empty directory";
    if not (is_existing_dir v) then
      fail_cmd "build"
        (Printf.sprintf "include directory `%s` does not exist or is not a directory"
           v);
    if not (List.mem v !includes) then includes := !includes @ [ v ]
  in
  let set_mode m =
    match (!mode, m) with
    | Xcli_env.Link, m -> mode := m
    | Xcli_env.Compile_only, Xcli_env.Compile_only -> ()
    | Xcli_env.Asm, Xcli_env.Asm -> ()
    | _ ->
        fail_cmd "build"
          "cannot combine -c/--compile-only with -S/--emit-asm"
  in
  let passthrough = new_c_pass_through () in
  let chdir = new_chdir_state () in
  let rec parse = function
    | [] -> ()
    | args -> (
        match consume_global g ~cmd:"build" args with
        | Some tl -> parse tl
        | None -> (
            match parse_chdir ~cmd:"build" chdir args with
            | Some tl -> parse tl
            | None -> (
                chdir.seen_command_arg <- true;
                match parse_c_passthrough ~cmd:"build" passthrough args with
                | Some tl -> parse tl
                | None -> (
                    match args with
                    | [] -> ()
                    | ("--help" | "-h") :: _ ->
                        print_string (help_for "build");
                        exit 0
                    | "-o" :: v :: tl ->
                        out := Some v;
                        parse tl
                    | "-o" :: [] -> fail_cmd "build" "option `-o` requires a value"
                    | ("-c" | "--compile-only") :: tl ->
                        set_mode Xcli_env.Compile_only;
                        parse tl
                    | ("-S" | "--emit-asm") :: tl ->
                        set_mode Xcli_env.Asm;
                        parse tl
                    | ("-n" | "--dry-run") :: tl ->
                        dry_run := true;
                        parse tl
                    | "-x" :: tl ->
                        xflag := true;
                        parse tl
                    | "-a" :: tl ->
                        force_rebuild := true;
                        parse tl
                    | "--cache" :: tl ->
                        cache_on := true;
                        parse tl
                    | "--no-cache" :: tl ->
                        cache_on := false;
                        parse tl
                    | "--pipeline" :: v :: tl ->
                        pipeline := v;
                        parse tl
                    | "--pipeline" :: [] ->
                        fail_cmd "build" "option `--pipeline` requires a value"
                    | tok :: tl when has_prefix ~prefix:"--pipeline=" tok -> (
                        match strip_prefix ~prefix:"--pipeline=" tok with
                        | Some v ->
                            pipeline := v;
                            parse tl
                        | None -> parse tl)
                    | "--facts" :: v :: tl ->
                        facts := Some v;
                        parse tl
                    | "--facts" :: [] ->
                        fail_cmd "build" "option `--facts` requires a value"
                    | tok :: tl when has_prefix ~prefix:"--facts=" tok -> (
                        match strip_prefix ~prefix:"--facts=" tok with
                        | Some v ->
                            facts := Some v;
                            parse tl
                        | None -> parse tl)
                    | ("-j" | "--jobs") :: v :: tl ->
                        jobs := Some (validate_jobs ~cmd:"build" v);
                        parse tl
                    | ("-j" | "--jobs") :: [] ->
                        fail_cmd "build" "option `-j`/`--jobs` requires a value"
                    | tok :: tl when has_prefix ~prefix:"--jobs=" tok -> (
                        match strip_prefix ~prefix:"--jobs=" tok with
                        | Some v ->
                            jobs := Some (validate_jobs ~cmd:"build" v);
                            parse tl
                        | None -> parse tl)
                    | "-I" :: v :: tl ->
                        add_include v;
                        parse tl
                    | "-I" :: [] -> fail_cmd "build" "option `-I` requires a value"
                    | tok :: tl when has_prefix ~prefix:"-I" tok && String.length tok > 2
                      -> (
                        match strip_prefix ~prefix:"-I" tok with
                        | Some v ->
                            add_include v;
                            parse tl
                        | None -> parse tl)
                    | "--native" :: tl ->
                        native := true;
                        legacy_c := false;
                        parse tl
                    | "--legacy-c" :: tl ->
                        legacy_c := true;
                        native := false;
                        parse tl
                    | "--emit-llvm" :: v :: tl ->
                        emit_llvm := Some v;
                        parse tl
                    | "--emit-llvm" :: [] ->
                        fail_cmd "build" "option `--emit-llvm` requires a value"
                    | tok :: tl when has_prefix ~prefix:"--emit-llvm=" tok -> (
                        match strip_prefix ~prefix:"--emit-llvm=" tok with
                        | Some v ->
                            emit_llvm := Some v;
                            parse tl
                        | None -> parse tl)
                    | "--jit" :: tl ->
                        jit := true;
                        parse tl
                    | "--interp" :: tl ->
                        interp := true;
                        parse tl
                    | "--gc" :: v :: tl -> (
                        match Xcli_hooks.parse_gc v with
                        | Some g ->
                            gc := g;
                            parse tl
                        | None ->
                            fail_cmd "build"
                              (Printf.sprintf
                                 "invalid --gc value `%s` (expected lxr, zgc, greentea, or datas)"
                                 v))
                    | "--gc" :: [] -> fail_cmd "build" "option `--gc` requires a value"
                    | tok :: tl when has_prefix ~prefix:"--gc=" tok -> (
                        match strip_prefix ~prefix:"--gc=" tok with
                        | Some v -> (
                            match Xcli_hooks.parse_gc v with
                            | Some g ->
                                gc := g;
                                parse tl
                            | None ->
                                fail_cmd "build"
                                  (Printf.sprintf
                                     "invalid --gc value `%s` (expected lxr, zgc, greentea, or datas)"
                                     v))
                        | None -> parse tl)
                    | "--emit" :: v :: tl ->
                        emit_kind := parse_emit_kind v;
                        parse tl
                    | "--emit" :: [] -> fail_cmd "build" "option `--emit` requires a value"
                    | "--emit-c" :: v :: tl ->
                        emit_c := Some v;
                        parse tl
                    | "--emit-c" :: [] -> fail_cmd "build" "option `--emit-c` requires a value"
                    | "--emit-xir" :: v :: tl ->
                        emit_xir := Some v;
                        parse tl
                    | "--emit-xir" :: [] -> fail_cmd "build" "option `--emit-xir` requires a value"
                    | "--cc" :: v :: tl ->
                        cc := v;
                        parse tl
                    | "--cc" :: [] -> fail_cmd "build" "option `--cc` requires a value"
                    | "--cflags" :: v :: tl ->
                        cflags := v;
                        parse tl
                    | "--cflags" :: [] -> fail_cmd "build" "option `--cflags` requires a value"
                    | "-O" :: v :: tl ->
                        opt := validate_opt_level ~cmd:"build" v;
                        parse tl
                    | "--opt" :: v :: tl ->
                        opt := validate_opt_level ~cmd:"build" v;
                        parse tl
                    | ("-O" | "--opt") :: [] ->
                        fail_cmd "build" "option `-O`/`--opt` requires a value"
                    | tok :: tl when has_prefix ~prefix:"-O" tok && String.length tok > 2 -> (
                        match strip_prefix ~prefix:"-O" tok with
                        | Some v ->
                            opt := validate_opt_level ~cmd:"build" v;
                            parse tl
                        | None -> parse tl)
                    | tok :: tl when has_prefix ~prefix:"--opt=" tok -> (
                        match strip_prefix ~prefix:"--opt=" tok with
                        | Some v ->
                            opt := validate_opt_level ~cmd:"build" v;
                            parse tl
                        | None -> parse tl)
                    | ("-g" | "--debug") :: tl ->
                        debug := true;
                        parse tl
                    | "--release" :: tl ->
                        opt := "3";
                        release := true;
                        parse tl
                    | "--target" :: v :: tl -> (
                        match Xcli_env.resolve_target v with
                        | Ok resolved ->
                            target := Some resolved;
                            parse tl
                        | Error bad -> fail_cmd "build" (Printf.sprintf "unsupported target `%s`" bad))
                    | "--target" :: [] -> fail_cmd "build" "option `--target` requires a value"
                    | "--json" :: tl ->
                        json := true;
                        parse tl
                    | "--message-format" :: v :: tl ->
                        if validate_message_format ~cmd:"build" v then json := true;
                        parse tl
                    | "--message-format" :: [] ->
                        fail_cmd "build" "option `--message-format` requires a value"
                    | "--message-format=json" :: tl ->
                        json := true;
                        parse tl
                    | tok :: tl when has_prefix ~prefix:"--message-format=" tok -> (
                        match strip_prefix ~prefix:"--message-format=" tok with
                        | Some v ->
                            if validate_message_format ~cmd:"build" v then json := true;
                            parse tl
                        | None -> parse tl)
                    | tok :: _ when is_option tok ->
                        fail_cmd "build" (Printf.sprintf "unknown option `%s`" tok)
                    | tok :: tl -> (
                        match !file with
                        | None ->
                            file := Some tok;
                            parse tl
                        | Some _ ->
                            fail_cmd "build"
                              (Printf.sprintf "unexpected argument `%s`" tok))))))
  in
  parse rest;
  let file =
    match !file with Some f -> f | None -> fail_cmd "build" "missing input file"
  in
  let fail_pattern msg =
    if !json then begin
      print_json_diagnostics ~ok:false
        [ Xdiag.error_diag ~phase:"cli" ~file ~line:0 ~column:0 ~message:msg
            () ];
      exit 2
    end else begin
      Printf.eprintf "x build: %s\n" msg;
      exit 2
    end
  in
  let files =
    if Xcli_pkg.is_pattern_arg file then
      match Xcli_pkg.expand_files ~pattern:file ~cwd:(Sys.getcwd ()) with
      | Error msg -> fail_pattern msg
      | Ok all -> (
          let non_test =
            List.filter (fun p -> not (Xcli_pkg.is_test_file p)) all
          in
          match non_test with
          | [] ->
              fail_pattern
                (Printf.sprintf "no X source files matched `%s`" file)
          | _ -> non_test)
    else [ file ]
  in
  if
    List.length files > 1
    && (match !out with
        | Some raw -> (not (ends_with_sep raw)) && not (is_existing_dir raw)
        | None -> false)
  then fail_cmd "build" "-o must be a directory when building multiple files";
  if List.length files > 1 && (!emit_c <> None || !emit_xir <> None) then
    fail_cmd "build" "--emit-c and --emit-xir require a single input file";
  if List.length files > 1 && !facts <> None then
    fail_cmd "build" "--facts requires a single input file";
  let pipeline_name, pipeline_passes = resolve_pipeline ~cmd:"build" !pipeline in
  let _ = (pipeline_name, pipeline_passes) in
  Xcli_hooks.select_gc !gc;
  if !emit_llvm <> None && !jit then
    fail_cmd "build" "cannot combine --emit-llvm with --jit";
  if !emit_llvm <> None && !interp then
    fail_cmd "build" "cannot combine --emit-llvm with --interp";
  if !jit && !interp then fail_cmd "build" "cannot combine --jit with --interp";
  let emit_only =
    match !emit_kind with Emit_c | Emit_xir -> true | _ -> false
  in
  if !mode <> Xcli_env.Link && emit_only then
    fail_cmd "build"
      "cannot combine -c/--compile-only or -S/--emit-asm with --emit c|xir";
  if !dry_run && emit_only then
    fail_cmd "build"
      "option `-n`/`--dry-run` requires building an executable, object, or assembly";
  List.iter Stdlib_loader.add_search_dir !includes;
  let output_ext =
    match !mode with
    | Xcli_env.Link -> ""
    | Xcli_env.Compile_only -> ".o"
    | Xcli_env.Asm -> ".s"
  in
  let selected_backend =
    if !legacy_c then Xcli_hooks.Backend_c
    else if !native then Xcli_hooks.Backend_native
    else Xcli_hooks.default_backend_for ~release:!release
  in
  let compile_one file =
    let src =
      try read_file file
      with Sys_error msg ->
        if !json then begin
          print_json_diagnostics ~ok:false
            [ Xdiag.error_diag ~phase:"io" ~file ~line:0 ~column:0
                ~message:msg () ];
          exit 2
        end else begin
          Printf.eprintf "x: %s\n" msg;
          exit 2
        end
    in
    let base = source_base file in
  let json_diag_dump ?(phase = "lower") line column message =
    print_json_diagnostics ~ok:false
      [ Xdiag.error_diag ~phase ~file ~line ~column ~message () ]
  in
  try
    let non_c_backend = selected_backend <> Xcli_hooks.Backend_c in
    let backend_name = Xcli_hooks.backend_name selected_backend in
    let gc_name = Xcli_hooks.gc_name (Xcli_hooks.gc ()) in
    let target_name =
      match !target with Some t -> t | None -> Xcli_env.host_triple ()
    in
    (* Zero-C executable cache: keyed by source content, backend, release mode
       and GC; stores the real Native PE image or LLVM IR text.  The lookup
       happens before lowering, so a hit skips both lowering and codegen. *)
    let cache_eligible =
      non_c_backend && !emit_kind = Emit_exe && !mode = Xcli_env.Link
      && !emit_llvm = None && !emit_c = None && !emit_xir = None
      && (not !jit) && (not !interp) && !facts = None
    in
    let cache_ctx =
      if cache_eligible && !cache_on && not !dry_run then begin
        let root = stage0_cache_root () in
        let build_id = Xcache.build_id () in
        let src_digest = Xsha256.sha256_string src in
        let deps =
          [ Xcache.dep_content "source" src_digest (String.length src) ]
        in
        let request =
          Printf.sprintf
            "backend=%s;mode=link;release=%b;gc=%s;target=%s;pipeline=%s;debug=%b"
            backend_name !release gc_name target_name !pipeline !debug
        in
        let query =
          Printf.sprintf "stage0:build:%s:link:%s" backend_name
            (Xcli_env.absolute_path file)
        in
        Some (root, build_id, query, request, deps)
      end
      else None
    in
    let cache_hit =
      match cache_ctx with
      | Some (root, build_id, query, request, deps) when not !force_rebuild ->
          (try
             Xcache.ensure_layout root;
             match Xcache.lookup ~root ~build_id ~query ~request ~deps with
             | Some h ->
                 if g.verbose then
                   Printf.printf "cache: hit %s\n%!"
                     (String.sub h.result_key 0 16);
                 Some h
             | None ->
                 if g.verbose then
                   Printf.printf "cache: miss %s\n%!"
                     (String.sub (Xcache.query_key query) 0 16);
                 None
           with _ -> None)
      | _ -> None
    in
    let out_file_for_link () =
      let out_path =
        resolve_output ~create:(not !dry_run) ~cmd:"build" ~out:!out ~base
          ~ext:output_ext
      in
      actual_executable out_path
    in
    let clang_link_ir_file ir_file out_file =
      let cc = find_clang () in
      let args =
        ["-x"; "ir"; (if !release then "-O3" else "-O0"); "-Wno-override-module"]
        @ (if !debug then ["-g"] else [])
        @ [ir_file; "-o"; out_file]
      in
      let cmdline = Xcli_util.command_line cc args in
      if !json then begin
        if g.verbose || !xflag || !dry_run then commands := cmdline :: !commands
      end else if g.verbose then
        Printf.printf "compile %s: %s\n%!" file cmdline
      else if !xflag || !dry_run then Printf.printf "%s\n%!" cmdline;
      let rc = if !dry_run then 0 else run_process cc args in
      if rc <> 0 then begin
        if !json then begin
          json_diag_dump ~phase:"build" 0 0
            (Printf.sprintf "LLVM compiler exited with status %d" rc);
          exit rc
        end else begin
          Printf.eprintf "x: LLVM compiler exited with status %d\n" rc;
          exit rc
        end
      end
    in
    match cache_hit with
    | Some h when selected_backend = Xcli_hooks.Backend_native -> (
        let out_file = out_file_for_link () in
        if not !dry_run then Xcache.copy_hit_to h ~dst:out_file ~mode:0o755;
        if g.verbose then
          Printf.printf
            "native %s -> %s (cache hit, %d bytes, key %s)\n%!" file out_file
            h.artifact_size (String.sub h.result_key 0 16);
        raise Exit)
    | Some h when selected_backend = Xcli_hooks.Backend_llvm -> (
        let out_file = out_file_for_link () in
        let ir = read_file h.artifact_path in
        let ir_file = Filename.temp_file "xllvm" ".ll" in
        if not !dry_run then write_file ir_file ir;
        clang_link_ir_file ir_file out_file;
        (try Sys.remove ir_file with _ -> ());
        if g.verbose then
          Printf.printf
            "llvm %s -> %s (release=%b, %d bytes IR, cache hit key %s)\n%!"
            file out_file !release (String.length ir)
            (String.sub h.result_key 0 16);
        raise Exit)
    | _ ->
    let xir =
      match lower_source_phased src with
      | Ok xir -> xir
      | Error (phase, pos, msg) -> raise (Frontend_error (phase, pos, msg))
    in
    let xir =
      run_pipeline_for_cli ~cmd:"build" ~source:file ~pipeline:!pipeline
        ~facts:!facts ?jobs:!jobs xir
    in
    (match !emit_llvm with
     | Some p -> (
         match Xcli_hooks.hooks.emit_llvm xir with
         | Some text ->
             if not !dry_run then write_file p text;
             raise Exit
         | None ->
             let msg = Xcli_hooks.unavailable_message ~backend:"LLVM" ~stage:"stage0" in
             if !json then begin
               json_diag_dump ~phase:"native" 0 0 msg;
               exit 1
             end else begin
               Printf.eprintf "%s: error: %s\n" file msg;
               exit 1
             end)
     | None -> ());
    if !jit || !interp then begin
      let backend = if !jit then "JIT" else "interpreter" in
      let result =
        if !jit then Xcli_hooks.hooks.jit_run xir []
        else Xcli_hooks.hooks.interp_run xir []
      in
      match result with
      | Some code -> exit code
      | None ->
          let msg = Xcli_hooks.unavailable_message ~backend ~stage:"stage0" in
          if !json then begin
            json_diag_dump ~phase:"native" 0 0 msg;
            exit 1
          end else begin
            Printf.eprintf "%s: error: %s\n" file msg;
            exit 1
          end
    end;
    let xir_text = lazy (Xir.dump_program xir) in
    (match !emit_xir with
     | Some p -> if not !dry_run then write_file p (Lazy.force xir_text)
     | None -> ());
    let build_native_executable () =
         (match !emit_c with
          | Some p ->
              if not !dry_run then write_file p (Codegen.emit_program xir)
          | None -> ());
         let out_file = out_file_for_link () in
         let image, entry_rva = Native_codegen.compile_program xir in
         if not !dry_run then write_file out_file (Bytes.to_string image);
         if g.verbose then
           Printf.printf "native %s -> %s (%d bytes, entry 0x%x)\n%!" file
             out_file (Bytes.length image) entry_rva;
         (match cache_ctx with
          | Some (root, build_id, query, request, deps) when not !dry_run -> (
              try
                match
                  Xcache.store ~root ~build_id ~query ~request ~deps
                    ~artifact_path:out_file ~artifact_name:"program.exe"
                with
                | Some h when g.verbose ->
                    Printf.printf "cache: store %s\n%!"
                      (String.sub h.result_key 0 16)
                | _ -> ()
              with _ -> ())
          | _ -> ())
    in
    (match !emit_kind with
     | Emit_xir ->
         let p = resolve_output ~create:true ~cmd:"build" ~out:!out ~base ~ext:".xir" in
         write_file p (Lazy.force xir_text)
     | Emit_c ->
         let c = Codegen.emit_program xir in
         let p = resolve_output ~create:true ~cmd:"build" ~out:!out ~base ~ext:".c" in
         write_file p c;
         (match !emit_c with
          | Some p2 when p2 <> p -> write_file p2 c
          | _ -> ())
     | Emit_exe when selected_backend <> Xcli_hooks.Backend_c -> (
         match !mode with
         | Xcli_env.Compile_only ->
             let out_path =
               resolve_output ~create:(not !dry_run) ~cmd:"build" ~out:!out
                 ~base ~ext:output_ext
             in
             let elf =
               match !target with
               | Some t ->
                   Xcli_toolchain_util.contains ~sub:"linux" t
                   || Xcli_toolchain_util.contains ~sub:"elf" t
                   || Xcli_toolchain_util.contains ~sub:"unix" t
               | None -> not Sys.win32
             in
             if not !dry_run then begin
               match
                 Xcli_toolchain_pure.compile_xir_to_object ~elf ~xsrc:src xir
                   out_path
               with
               | Ok () -> ()
               | Error msg ->
                   if !json then begin
                     json_diag_dump ~phase:"native" 0 0 msg;
                     exit 1
                   end else begin
                     Printf.eprintf "%s: error: %s\n" file msg;
                     exit 1
                   end
             end;
             if g.verbose then
               Printf.printf "object %s -> %s (%s, zero-C)\n%!" file out_path
                 (if elf then "elf64" else "coff")
         | Xcli_env.Asm -> (
             let out_path =
               resolve_output ~create:(not !dry_run) ~cmd:"build" ~out:!out
                 ~base ~ext:output_ext
             in
             match Emit_llvm.emit_program_opt xir with
             | None ->
                 let msg =
                   Printf.sprintf "cannot emit assembly for %s: LLVM IR lowering failed"
                     file
                 in
                 if !json then begin
                   json_diag_dump ~phase:"native" 0 0 msg;
                   exit 1
                 end else begin
                   Printf.eprintf "%s: error: %s\n" file msg;
                   exit 1
                 end
             | Some ir ->
                 let cc = find_clang () in
                 let ir_file = Filename.temp_file "xllvm" ".ll" in
                 if not !dry_run then write_file ir_file ir;
                 let args =
                   [ "-x"; "ir"; "-S"; (if !release then "-O3" else "-O0");
                     "-Wno-override-module" ]
                   @ (if !debug then [ "-g" ] else [])
                   @ [ ir_file; "-o"; out_path ]
                 in
                 let cmdline = Xcli_util.command_line cc args in
                 if !json then begin
                   if g.verbose || !xflag || !dry_run then
                     commands := cmdline :: !commands
                 end else if g.verbose then
                   Printf.printf "compile %s: %s\n%!" file cmdline
                 else if !xflag || !dry_run then Printf.printf "%s\n%!" cmdline;
                 let rc = if !dry_run then 0 else run_process cc args in
                 (try Sys.remove ir_file with _ -> ());
                 if rc <> 0 then begin
                   if !json then begin
                     json_diag_dump ~phase:"build" 0 0
                       (Printf.sprintf "LLVM compiler exited with status %d" rc);
                     exit rc
                   end else begin
                     Printf.eprintf "x: LLVM compiler exited with status %d\n" rc;
                     exit rc
                   end
                 end;
                 if g.verbose then
                   Printf.printf "asm %s -> %s (release=%b, zero-C)\n%!" file
                     out_path !release)
         | Xcli_env.Link -> (
             if selected_backend = Xcli_hooks.Backend_llvm then begin
               match Emit_llvm.emit_program_opt xir with
               | Some ir ->
                   (match !emit_c with
                    | Some p ->
                        if not !dry_run then
                          write_file p (Codegen.emit_program xir)
                    | None -> ());
                   let out_file = out_file_for_link () in
                   let ir_file = Filename.temp_file "xllvm" ".ll" in
                   if not !dry_run then write_file ir_file ir;
                   clang_link_ir_file ir_file out_file;
                   (match cache_ctx with
                    | Some (root, build_id, query, request, deps) when not !dry_run -> (
                        try
                          match
                            Xcache.store ~root ~build_id ~query ~request ~deps
                              ~artifact_path:ir_file ~artifact_name:"program.ll"
                          with
                          | Some h when g.verbose ->
                              Printf.printf "cache: store %s\n%!"
                                (String.sub h.result_key 0 16)
                          | _ -> ()
                        with _ -> ())
                    | _ -> ());
                   (try Sys.remove ir_file with _ -> ());
                   if g.verbose then
                     Printf.printf "llvm %s -> %s (release=%b, %d bytes IR)\n%!"
                       file out_file !release (String.length ir)
               | None ->
                   let msg =
                     Printf.sprintf
                       "LLVM backend failed to lower %s to LLVM IR (release=%b)"
                       file !release
                   in
                   if !json then begin
                     json_diag_dump ~phase:"native" 0 0 msg;
                     exit 1
                   end else begin
                     Printf.eprintf "%s: error: %s\n" file msg;
                     exit 1
                   end
             end
             else build_native_executable ())
     )
     | Emit_exe ->
         let c = Codegen.emit_program xir in
         let out_path =
           resolve_output ~create:(not !dry_run) ~cmd:"build" ~out:!out
             ~base ~ext:output_ext
         in
         let out_file =
           match !mode with
           | Xcli_env.Link -> actual_executable out_path
           | _ -> out_path
         in
         let out_mode =
           match !mode with
           | Xcli_env.Link -> 0o755
           | _ -> 0o644
         in
         let mode_name =
           match !mode with
           | Xcli_env.Link -> "link"
           | Xcli_env.Compile_only -> "obj"
           | Xcli_env.Asm -> "asm"
         in
         let cache_ctx =
           if !cache_on && not !dry_run then
             let root = stage0_cache_root () in
             let build_id = Xcache.build_id () in
             let c_digest = Xsha256.sha256_string c in
             let deps =
               [ Xcache.dep_content "generated-c" c_digest (String.length c) ]
             in
             let target_name =
               match !target with Some t -> t | None -> "host"
             in
             let request =
               String.concat ";"
                 [
                   "mode=" ^ mode_name;
                   "cc=" ^ !cc;
                   "cflags=" ^ !cflags;
                   "opt=" ^ !opt;
                   "debug=" ^ string_of_bool !debug;
                   "target=" ^ target_name;
                   "c_compile_args=" ^ String.concat "," passthrough.c_compile_args;
                   "c_link_args=" ^ String.concat "," passthrough.c_link_args;
                   "c_digest=" ^ c_digest;
                 ]
             in
             let query =
               Printf.sprintf "stage0:build:c:%s:%s:%s"
                 (Xcli_env.absolute_path file) mode_name target_name
             in
             Some (root, build_id, query, request, deps)
           else None
         in
         let hit =
           match cache_ctx with
           | Some (root, build_id, query, request, deps) when not !force_rebuild ->
               (try
                  Xcache.ensure_layout root;
                  match Xcache.lookup ~root ~build_id ~query ~request ~deps with
                  | Some h ->
                      if not !dry_run then
                        Xcache.copy_hit_to h ~dst:out_file ~mode:out_mode;
                      if g.verbose then
                        Printf.printf "cache: hit %s\n%!"
                          (String.sub h.result_key 0 16);
                      Some h
                  | None ->
                      if g.verbose then
                        Printf.printf "cache: miss %s\n%!"
                          (String.sub (Xcache.query_key query) 0 16);
                      None
                with _ -> None)
           | _ -> None
         in
         (match hit with
          | Some _ ->
              (match !emit_c with
               | Some p -> if not !dry_run then write_file p c
               | None -> ())
          | None ->
              let c_file, temp_c =
                match !emit_c with
                | Some p ->
                    if not !dry_run then write_file p c;
                    (p, false)
                | None ->
                    let p = Filename.temp_file "xcc" ".c" in
                    if not !dry_run then write_file p c;
                    (p, true)
              in
              let prog, args, cmdline =
                compile_argv ~cc:!cc ~cflags:!cflags ~opt:!opt ~debug:!debug
                  ~target:!target ~mode:!mode
                  ~c_compile_args:passthrough.c_compile_args
                  ~c_link_args:passthrough.c_link_args ~c_file ~out_file
              in
              if !json then begin
                if g.verbose || !xflag || !dry_run then
                  commands := cmdline :: !commands
              end else if g.verbose then
                Printf.printf "compile %s: %s\n%!" file cmdline
              else if !xflag || !dry_run then Printf.printf "%s\n%!" cmdline;
              let rc = if !dry_run then 0 else run_process prog args in
              if temp_c then (try Sys.remove c_file with _ -> ());
              if rc <> 0 then begin
                if !json then begin
                  json_diag_dump ~phase:"build" 0 0
                    (Printf.sprintf "C compiler exited with status %d" rc);
                  exit rc
                end else begin
                  Printf.eprintf "x: C compiler exited with status %d\n" rc;
                  exit rc
                end
              end
              else
                (match cache_ctx with
                 | Some (root, build_id, query, request, deps)
                   when not !dry_run -> (
                     try
                       match
                         Xcache.store ~root ~build_id ~query ~request ~deps
                           ~artifact_path:out_file
                           ~artifact_name:(Filename.basename out_file)
                       with
                       | Some h when g.verbose ->
                           Printf.printf "cache: store %s\n%!"
                             (String.sub h.result_key 0 16)
                       | _ -> ()
                     with _ -> ())
                 | _ -> ()))
    )
  with
  | Exit -> ()
  | Xir_pipeline.Pipeline_error msg ->
      if !json then begin
        json_diag_dump ~phase:"pipeline" 0 0 msg;
        exit 4
      end else begin
        Printf.eprintf "%s: pipeline self-check failed: %s\n" file msg;
        exit 4
      end
  | Native_codegen.Native_error msg ->
      if !json then begin
        json_diag_dump ~phase:"native" 0 0 msg;
        exit 1
      end else begin
        Printf.eprintf "%s: error: %s\n" file msg;
        exit 1
      end
  | Frontend_error (phase, pos, msg) ->
      if !json then begin
        json_diag_dump ~phase pos.Ast.line pos.Ast.col msg;
        exit 1
      end else begin
        report_error file src pos msg;
        exit 1
      end
  | Ast.Error (pos, msg) ->
      if !json then begin
        json_diag_dump ~phase:"parse" pos.Ast.line pos.Ast.col msg;
        exit 1
      end else begin
        report_error file src pos msg;
        exit 1
      end
  | Failure msg ->
      if !json then begin
        json_diag_dump ~phase:"internal" 0 0 msg;
        exit 1
      end else begin
        Printf.eprintf "%s: error: %s\n" file msg;
        exit 1
      end
  | Sys_error msg ->
      if !json then begin
        json_diag_dump ~phase:"io" 0 0 msg;
        exit 2
      end else begin
        Printf.eprintf "x: %s\n" msg;
        exit 2
      end
  in
  List.iter compile_one files;
  if !json && (g.verbose || !xflag || !dry_run) then begin
    let cmds = List.rev !commands in
    print_string
      (Xcli_json.render_object
         [
           ("ok", "true");
           ( "commands",
             Xcli_json.array_json (List.map Xcli_json.string_json cmds) );
         ]);
    flush stdout
  end

(* ---- run --------------------------------------------------------------- *)

let handle_run g rest =
  let file = ref None in
  let extra = ref [] in
  let cc = ref (Xcli_env.cc_command ()) in
  let cflags = ref (Xcli_env.cflags ()) in
  let opt = ref "3" in
  let debug = ref false in
  let xflag = ref false in
  let includes = ref [] in
  let pipeline = ref "legacy" in
  let facts = ref None in
  let jobs = ref None in
  let cache_on = ref (default_cache_enabled ()) in
  let force_rebuild = ref false in
  let jit = ref false in
  let interp = ref false in
  let native = ref false in
  let legacy_c = ref false in
  let release = ref false in
  let gc = ref Xcli_hooks.default_gc in
  let add_include v =
    if v = "" then fail_cmd "run" "option `-I` requires a non-empty directory";
    if not (is_existing_dir v) then
      fail_cmd "run"
        (Printf.sprintf "include directory `%s` does not exist or is not a directory"
           v);
    if not (List.mem v !includes) then includes := !includes @ [ v ]
  in
  let passthrough = new_c_pass_through () in
  let chdir = new_chdir_state () in
  let rec parse = function
    | [] -> ()
    | args -> (
        match consume_global g ~cmd:"run" args with
        | Some tl -> parse tl
        | None -> (
            match parse_chdir ~cmd:"run" chdir args with
            | Some tl -> parse tl
            | None -> (
                chdir.seen_command_arg <- true;
                match parse_c_passthrough ~cmd:"run" passthrough args with
                | Some tl -> parse tl
                | None -> (
                    match args with
                    | [] -> ()
                    | "--" :: tl -> extra := !extra @ tl
                    | ("--help" | "-h") :: _ ->
                        print_string (help_for "run");
                        exit 0
                    | "-x" :: tl ->
                        xflag := true;
                        parse tl
                    | "-a" :: tl ->
                        force_rebuild := true;
                        parse tl
                    | "--cache" :: tl ->
                        cache_on := true;
                        parse tl
                    | "--no-cache" :: tl ->
                        cache_on := false;
                        parse tl
                    | "--pipeline" :: v :: tl ->
                        pipeline := v;
                        parse tl
                    | "--pipeline" :: [] -> fail_cmd "run" "option `--pipeline` requires a value"
                    | tok :: tl when has_prefix ~prefix:"--pipeline=" tok -> (
                        match strip_prefix ~prefix:"--pipeline=" tok with
                        | Some v ->
                            pipeline := v;
                            parse tl
                        | None -> parse tl)
                    | "--facts" :: v :: tl ->
                        facts := Some v;
                        parse tl
                    | "--facts" :: [] -> fail_cmd "run" "option `--facts` requires a value"
                    | tok :: tl when has_prefix ~prefix:"--facts=" tok -> (
                        match strip_prefix ~prefix:"--facts=" tok with
                        | Some v ->
                            facts := Some v;
                            parse tl
                        | None -> parse tl)
                    | ("-j" | "--jobs") :: v :: tl ->
                        jobs := Some (validate_jobs ~cmd:"run" v);
                        parse tl
                    | ("-j" | "--jobs") :: [] ->
                        fail_cmd "run" "option `-j`/`--jobs` requires a value"
                    | tok :: tl when has_prefix ~prefix:"--jobs=" tok -> (
                        match strip_prefix ~prefix:"--jobs=" tok with
                        | Some v ->
                            jobs := Some (validate_jobs ~cmd:"run" v);
                            parse tl
                        | None -> parse tl)
                    | "-I" :: v :: tl ->
                        add_include v;
                        parse tl
                    | "-I" :: [] -> fail_cmd "run" "option `-I` requires a value"
                    | tok :: tl when has_prefix ~prefix:"-I" tok && String.length tok > 2
                      -> (
                        match strip_prefix ~prefix:"-I" tok with
                        | Some v ->
                            add_include v;
                            parse tl
                        | None -> parse tl)
                    | "--cc" :: v :: tl ->
                        cc := v;
                        parse tl
                    | "--cc" :: [] -> fail_cmd "run" "option `--cc` requires a value"
                    | "--cflags" :: v :: tl ->
                        cflags := v;
                        parse tl
                    | "--cflags" :: [] -> fail_cmd "run" "option `--cflags` requires a value"
                    | "-O" :: v :: tl ->
                        opt := validate_opt_level ~cmd:"run" v;
                        parse tl
                    | "--opt" :: v :: tl ->
                        opt := validate_opt_level ~cmd:"run" v;
                        parse tl
                    | ("-O" | "--opt") :: [] ->
                        fail_cmd "run" "option `-O`/`--opt` requires a value"
                    | tok :: tl when has_prefix ~prefix:"-O" tok && String.length tok > 2 -> (
                        match strip_prefix ~prefix:"-O" tok with
                        | Some v ->
                            opt := validate_opt_level ~cmd:"run" v;
                            parse tl
                        | None -> parse tl)
                    | tok :: tl when has_prefix ~prefix:"--opt=" tok -> (
                        match strip_prefix ~prefix:"--opt=" tok with
                        | Some v ->
                            opt := validate_opt_level ~cmd:"run" v;
                            parse tl
                        | None -> parse tl)
                    | ("-g" | "--debug") :: tl ->
                        debug := true;
                        parse tl
                    | "--release" :: tl ->
                        opt := "3";
                        release := true;
                        parse tl
                    | "--jit" :: tl ->
                        jit := true;
                        parse tl
                    | "--interp" :: tl ->
                        interp := true;
                        parse tl
                    | "--native" :: tl ->
                        native := true;
                        legacy_c := false;
                        parse tl
                    | "--legacy-c" :: tl ->
                        legacy_c := true;
                        native := false;
                        parse tl
                    | "--gc" :: v :: tl -> (
                        match Xcli_hooks.parse_gc v with
                        | Some g ->
                            gc := g;
                            parse tl
                        | None ->
                            fail_cmd "run"
                              (Printf.sprintf
                                 "invalid --gc value `%s` (expected lxr, zgc, greentea, or datas)"
                                 v))
                    | "--gc" :: [] -> fail_cmd "run" "option `--gc` requires a value"
                    | tok :: tl when has_prefix ~prefix:"--gc=" tok -> (
                        match strip_prefix ~prefix:"--gc=" tok with
                        | Some v -> (
                            match Xcli_hooks.parse_gc v with
                            | Some g ->
                                gc := g;
                                parse tl
                            | None ->
                                fail_cmd "run"
                                  (Printf.sprintf
                                     "invalid --gc value `%s` (expected lxr, zgc, greentea, or datas)"
                                     v))
                        | None -> parse tl)
                    | tok :: _ when is_option tok ->
                        fail_cmd "run" (Printf.sprintf "unknown option `%s`" tok)
                    | tok :: tl -> (
                        match !file with
                        | None ->
                            file := Some tok;
                            parse tl
                        | Some _ ->
                            (* Legacy form: bare arguments after the source file are
                               passed to the program. *)
                            extra := !extra @ (tok :: tl))))))
  in
  parse rest;
  let _ = resolve_pipeline ~cmd:"run" !pipeline in
  Xcli_hooks.select_gc !gc;
  let selected_backend =
    if !legacy_c then Xcli_hooks.Backend_c
    else if !native then Xcli_hooks.Backend_native
    else Xcli_hooks.default_backend_for ~release:!release
  in
  if !jit && !interp then fail_cmd "run" "cannot combine --jit with --interp";
  if !native && (!jit || !interp) then
    fail_cmd "run" "cannot combine --native with --jit or --interp";
  List.iter Stdlib_loader.add_search_dir !includes;
  let file =
    match !file with Some f -> f | None -> fail_cmd "run" "missing input file"
  in
  let extra_args = !extra in
  let src =
    try read_file file
    with Sys_error msg ->
      Printf.eprintf "x: %s\n" msg;
      exit 2
  in
  try
    let xir =
      match lower_source_phased src with
      | Ok xir -> xir
      | Error (phase, pos, msg) -> raise (Frontend_error (phase, pos, msg))
    in
    let xir =
      run_pipeline_for_cli ~cmd:"run" ~source:file ~pipeline:!pipeline
        ~facts:!facts ?jobs:!jobs xir
    in
    if !jit || !interp then begin
      let backend = if !jit then "JIT" else "interpreter" in
      let result =
        if !jit then Xcli_hooks.hooks.jit_run xir extra_args
        else Xcli_hooks.hooks.interp_run xir extra_args
      in
      match result with
      | Some code -> exit code
      | None ->
          Printf.eprintf "%s: error: %s\n" file
            (Xcli_hooks.unavailable_message ~backend ~stage:"stage0");
          exit 1
    end;
    let run_native () =
      (* Native x86-64 backend: write the in-process PE image to a temporary
         executable and run it. *)
      let image, _entry_rva = Native_codegen.compile_program xir in
      let exe = Filename.temp_file "xrun_native" (if Sys.win32 then ".exe" else "") in
      write_file exe (Bytes.to_string image);
      (try Unix.chmod exe 0o755 with _ -> ());
      let argv = Array.of_list (exe :: extra_args) in
      let pid = Unix.create_process exe argv Unix.stdin Unix.stdout Unix.stderr in
      let _, status = Unix.waitpid [] pid in
      (try Sys.remove exe with _ -> ());
      match status with
      | Unix.WEXITED c -> exit c
      | Unix.WSIGNALED s -> exit (128 + s)
      | Unix.WSTOPPED s -> exit (128 + s)
    in
    if selected_backend <> Xcli_hooks.Backend_c then begin
      let llvm_ir =
        if selected_backend = Xcli_hooks.Backend_llvm then
          Emit_llvm.emit_program_opt xir
        else None
      in
      match llvm_ir with
      | Some ir ->
          let exe =
            Filename.temp_file "xrun_llvm" (if Sys.win32 then ".exe" else "")
          in
          let ir_file = Filename.temp_file "xrun_llvm" ".ll" in
          write_file ir_file ir;
          let cc = find_clang () in
          let args =
            ["-x"; "ir"; (if !release then "-O3" else "-O0"); "-Wno-override-module"]
            @ (if !debug then ["-g"] else [])
            @ [ir_file; "-o"; exe]
          in
          let cmdline = Xcli_util.command_line cc args in
          if g.verbose then Printf.printf "compile %s: %s\n%!" file cmdline
          else if !xflag then Printf.printf "%s\n%!" cmdline;
          let rc = run_process cc args in
          (try Sys.remove ir_file with _ -> ());
          if rc <> 0 then begin
            (try Sys.remove exe with _ -> ());
            Printf.eprintf "x: LLVM compiler exited with status %d\n" rc;
            exit rc
          end;
          let argv = Array.of_list (exe :: extra_args) in
          let pid = Unix.create_process exe argv Unix.stdin Unix.stdout Unix.stderr in
          let _, status = Unix.waitpid [] pid in
          (try Sys.remove exe with _ -> ());
          (match status with
           | Unix.WEXITED c -> exit c
           | Unix.WSIGNALED s -> exit (128 + s)
           | Unix.WSTOPPED s -> exit (128 + s))
      | None -> run_native ()
    end;
    let c = Codegen.emit_program xir in
    let exe = Filename.temp_file "xrun" (if Sys.win32 then ".exe" else "") in
    let cache_ctx =
      if !cache_on then
        let root = stage0_cache_root () in
        let build_id = Xcache.build_id () in
        let c_digest = Xsha256.sha256_string c in
        let deps = [ Xcache.dep_content "generated-c" c_digest (String.length c) ] in
        let request =
          String.concat ";"
            [
              "mode=link";
              "cc=" ^ !cc;
              "cflags=" ^ !cflags;
              "opt=" ^ !opt;
              "debug=" ^ string_of_bool !debug;
              "target=host";
              "c_compile_args=" ^ String.concat "," passthrough.c_compile_args;
              "c_link_args=" ^ String.concat "," passthrough.c_link_args;
              "c_digest=" ^ c_digest;
            ]
        in
        let query = "stage0:run:c:" ^ Xcli_env.absolute_path file in
        Some (root, build_id, query, request, deps)
      else None
    in
    let hit =
      match cache_ctx with
      | Some (root, build_id, query, request, deps) when not !force_rebuild ->
          (try
             Xcache.ensure_layout root;
             match Xcache.lookup ~root ~build_id ~query ~request ~deps with
             | Some h ->
                 Xcache.copy_hit_to h ~dst:exe ~mode:0o755;
                 if g.verbose then
                   Printf.eprintf "cache: hit %s\n%!"
                     (String.sub h.result_key 0 16);
                 Some h
             | None ->
                 if g.verbose then
                   Printf.eprintf "cache: miss %s\n%!"
                     (String.sub (Xcache.query_key query) 0 16);
                 None
           with _ -> None)
      | _ -> None
    in
    (match hit with
     | Some _ -> ()
     | None ->
         let c_file = Filename.temp_file "xrun" ".c" in
         write_file c_file c;
         let prog, args, cmdline =
           compile_argv ~mode:Xcli_env.Link ~cc:!cc ~cflags:!cflags ~opt:!opt
             ~debug:!debug ~target:None
             ~c_compile_args:passthrough.c_compile_args
             ~c_link_args:passthrough.c_link_args ~c_file ~out_file:exe
         in
         if g.verbose then begin
           if !cache_on then Printf.eprintf "compile %s: %s\n%!" file cmdline
           else Printf.printf "compile %s: %s\n%!" file cmdline
         end else if !xflag then Printf.printf "%s\n%!" cmdline;
         let rc = run_process prog args in
         (try Sys.remove c_file with _ -> ());
         if rc <> 0 then begin
           (try Sys.remove exe with _ -> ());
           exit rc
         end;
         (match cache_ctx with
          | Some (root, build_id, query, request, deps) -> (
              try
                match
                  Xcache.store ~root ~build_id ~query ~request ~deps
                    ~artifact_path:exe ~artifact_name:"program.exe"
                with
                | Some h when g.verbose ->
                    Printf.eprintf "cache: store %s\n%!"
                      (String.sub h.result_key 0 16)
                | _ -> ()
              with _ -> ())
          | _ -> ()));
    let prog_args = exe :: extra_args in
    let argv = Array.of_list prog_args in
    let pid = Unix.create_process exe argv Unix.stdin Unix.stdout Unix.stderr in
    let _, status = Unix.waitpid [] pid in
    (try Sys.remove exe with _ -> ());
    match status with
    | Unix.WEXITED c -> exit c
    | Unix.WSIGNALED s -> exit (128 + s)
    | Unix.WSTOPPED s -> exit (128 + s)
  with
  | Xir_pipeline.Pipeline_error msg ->
      Printf.eprintf "%s: pipeline self-check failed: %s\n" file msg;
      exit 4
  | Native_codegen.Native_error msg ->
      Printf.eprintf "%s: error: %s\n" file msg;
      exit 1
  | Frontend_error (phase, pos, msg) ->
      let _ = phase in
      report_error file src pos msg;
      exit 1
  | Ast.Error (pos, msg) ->
      report_error file src pos msg;
      exit 1
  | Failure msg ->
      Printf.eprintf "%s: error: %s\n" file msg;
      exit 1

(* ---- xir --------------------------------------------------------------- *)

let handle_xir g rest =
  let file = ref None in
  let pipeline = ref "legacy" in
  let facts = ref None in
  let jobs = ref None in
  let rec parse args =
    match consume_global g ~cmd:"xir" args with
    | Some rest -> parse rest
    | None -> (
        match args with
        | [] -> ()
        | ("--help" | "-h") :: _ ->
            print_string (help_for "xir");
            exit 0
        | "--pipeline" :: v :: tl ->
            pipeline := v;
            parse tl
        | "--pipeline" :: [] -> fail_cmd "xir" "option `--pipeline` requires a value"
        | tok :: tl when has_prefix ~prefix:"--pipeline=" tok -> (
            match strip_prefix ~prefix:"--pipeline=" tok with
            | Some v ->
                pipeline := v;
                parse tl
            | None -> parse tl)
        | "--facts" :: v :: tl ->
            facts := Some v;
            parse tl
        | "--facts" :: [] -> fail_cmd "xir" "option `--facts` requires a value"
        | tok :: tl when has_prefix ~prefix:"--facts=" tok -> (
            match strip_prefix ~prefix:"--facts=" tok with
            | Some v ->
                facts := Some v;
                parse tl
            | None -> parse tl)
        | ("-j" | "--jobs") :: v :: tl ->
            jobs := Some (validate_jobs ~cmd:"xir" v);
            parse tl
        | ("-j" | "--jobs") :: [] ->
            fail_cmd "xir" "option `-j`/`--jobs` requires a value"
        | tok :: tl when has_prefix ~prefix:"--jobs=" tok -> (
            match strip_prefix ~prefix:"--jobs=" tok with
            | Some v ->
                jobs := Some (validate_jobs ~cmd:"xir" v);
                parse tl
            | None -> parse tl)
        | tok :: _ when is_option tok ->
            fail_cmd "xir" (Printf.sprintf "unknown option `%s`" tok)
        | tok :: tl -> (
            match !file with
            | None ->
                file := Some tok;
                parse tl
            | Some _ -> fail_cmd "xir" (Printf.sprintf "unexpected argument `%s`" tok)))
  in
  parse rest;
  let _ = resolve_pipeline ~cmd:"xir" !pipeline in
  let file =
    match !file with Some f -> f | None -> fail_cmd "xir" "missing input file"
  in
  let src =
    try read_file file
    with Sys_error msg ->
      Printf.eprintf "x: %s\n" msg;
      exit 2
  in
  try
    let xir =
      match lower_source_phased src with
      | Ok xir -> xir
      | Error (phase, pos, msg) -> raise (Frontend_error (phase, pos, msg))
    in
    let xir =
      run_pipeline_for_cli ~cmd:"xir" ~source:file ~pipeline:!pipeline
        ~facts:!facts ?jobs:!jobs xir
    in
    (match Sys.os_type with "Win32" -> set_binary_mode_out stdout true | _ -> ());
    print_string (Xir.dump_program xir)
  with
  | Xir_pipeline.Pipeline_error msg ->
      Printf.eprintf "%s: pipeline self-check failed: %s\n" file msg;
      exit 4
  | Frontend_error (phase, pos, msg) ->
      let _ = phase in
      report_error file src pos msg;
      exit 1
  | Ast.Error (pos, msg) ->
      report_error file src pos msg;
      exit 1
  | Failure msg ->
      Printf.eprintf "%s: error: %s\n" file msg;
      exit 1

(* ---- fmt --------------------------------------------------------------- *)

let split_lines_for_diff s =
  let s =
    if String.length s > 0 && s.[String.length s - 1] = '\n' then
      String.sub s 0 (String.length s - 1)
    else s
  in
  if s = "" then [] else String.split_on_char '\n' s

let print_fmt_diff path old_src new_src =
  if old_src <> new_src then begin
    let old = Array.of_list (split_lines_for_diff old_src) in
    let neu = Array.of_list (split_lines_for_diff new_src) in
    let ol = Array.length old and nl = Array.length neu in
    let pref = ref 0 in
    while !pref < ol && !pref < nl && old.(!pref) = neu.(!pref) do incr pref done;
    let suf = ref 0 in
    while
      !suf < ol - !pref && !suf < nl - !pref
      && old.(ol - 1 - !suf) = neu.(nl - 1 - !suf)
    do
      incr suf
    done;
    Printf.printf "--- %s\n" path;
    Printf.printf "+++ %s\n" path;
    let old_start = !pref + 1 and old_count = ol - !pref - !suf in
    let new_start = !pref + 1 and new_count = nl - !pref - !suf in
    Printf.printf "@@ -%d,%d +%d,%d @@\n" old_start old_count new_start new_count;
    for i = !pref to ol - !suf - 1 do
      Printf.printf "-%s\n" old.(i)
    done;
    for i = !pref to nl - !suf - 1 do
      Printf.printf "+%s\n" neu.(i)
    done
  end

let read_stdin_all () =
  let b = Buffer.create 4096 in
  let chunk = Bytes.create 4096 in
  let rec loop () =
    let n = input stdin chunk 0 4096 in
    if n > 0 then begin
      Buffer.add_subbytes b chunk 0 n;
      loop ()
    end
  in
  (try loop () with End_of_file -> ());
  Buffer.contents b

let handle_fmt g rest =
  let rest = filter_globals g ~cmd:"fmt" rest in
  let write = ref false in
  let list_changed = ref false in
  let diff = ref false in
  let ast_check = ref false in
  let files = ref [] in
  let rec parse = function
    | [] -> ()
    | a :: tl ->
        if a = "--" then files := List.rev_append tl (List.rev !files)
        else if a = "-" then begin
          files := a :: !files;
          parse tl
        end else if is_option a then begin
          (match a with
          | "-h" | "--help" ->
              print_string (help_for "fmt");
              exit 0
          | "-w" | "--write" -> write := true
          | "-l" | "--list" -> list_changed := true
          | "--check" -> list_changed := true
          | "-d" | "--diff" -> diff := true
          | "--ast-check" -> ast_check := true
          | _ -> fail_cmd "fmt" (Printf.sprintf "unknown option `%s`" a));
          parse tl
        end else begin
          files := a :: !files;
          parse tl
        end
  in
  parse rest;
  let files = List.rev !files in
  if !write && files = [] then
    fail_cmd "fmt" "option `-w`/`--write` requires at least one file argument";
  (match Sys.os_type with
  | "Win32" ->
      set_binary_mode_in stdin true;
      set_binary_mode_out stdout true
  | _ -> ());
  let had_syntax_error = ref false in
  let had_changed = ref false in
  let process_one path src =
    try
      let formatted = Xfmt.format_source src in
      let changed = formatted <> src in
      if changed then had_changed := true;
      if !ast_check then ()
      else if !list_changed then begin
        if changed then Printf.printf "%s\n" path
      end else if !diff then begin
        if changed then print_fmt_diff path src formatted
      end;
      if !write && changed then write_file path formatted;
      if not !ast_check && not !list_changed && not !diff && not !write then
        output_string stdout formatted
    with
    | Ast.Error (pos, msg) ->
        report_error path src pos msg;
        had_syntax_error := true
    | Failure msg ->
        report_error path src { Ast.line = 1; col = 1 } msg;
        had_syntax_error := true
  in
  if files = [] then process_one "<stdin>" (read_stdin_all ())
  else
    List.iter
      (fun path ->
        let src =
          try read_file path
          with Sys_error msg ->
            Printf.eprintf "x fmt: %s\n" msg;
            exit 2
        in
        process_one path src)
      files;
  if !had_syntax_error then exit 1
  else if !list_changed && !had_changed then exit 1
  else exit 0

(* ---- top-level dispatch ------------------------------------------------ *)

let () =
  let g = new_globals () in
  let raw_args = Array.to_list Sys.argv |> List.tl in
  let rec strip_leading args =
    match consume_global g ~cmd:"" args with
    | Some tl -> strip_leading tl
    | None -> args
  in
  let args = strip_leading raw_args in
  match args with
  | [] ->
      print_string Xcli_help.usage;
      exit 0
  | "help" :: rest | "--help" :: rest | "-h" :: rest -> handle_help g rest
  | "version" :: rest | "--version" :: rest | "-V" :: rest -> handle_version g rest
  | "build" :: rest -> handle_build g rest
  | "run" :: rest -> handle_run g rest
  | "bench" :: rest ->
      let rest = filter_globals g ~cmd:"bench" rest in
      exit (Xcli_bench.main ~verbose:g.verbose rest)
  | "profile" :: rest ->
      let rest = filter_globals g ~cmd:"profile" rest in
      exit (Xcli_profile.main ~verbose:g.verbose rest)
  | "diff-opt" :: rest -> exit (Xcli_diffopt.main rest)
  | "xir" :: rest -> handle_xir g rest
  | "env" :: rest -> handle_env g rest
  | "check" :: rest -> handle_check g rest
  | "test" :: rest ->
      let rest =
        filter_globals ~stop_tokens:[ "-args" ] g ~cmd:"test" rest
      in
      exit (Xcli_test.main ~verbose:g.verbose rest)
  | "list" :: rest ->
      let rest = filter_globals g ~cmd:"list" rest in
      exit (Xcli_list.main rest)
  | "clean" :: rest ->
      let rest = filter_globals g ~cmd:"clean" rest in
      exit (Xcli_clean.main rest)
  | "init" :: rest ->
      let rest = filter_globals g ~cmd:"init" rest in
      exit (Xcli_init.main ~kind:Xcli_init.Init rest)
  | "new" :: rest ->
      let rest = filter_globals g ~cmd:"new" rest in
      exit (Xcli_init.main ~kind:Xcli_init.New rest)
  | "vet" :: rest ->
      let rest = filter_globals g ~cmd:"vet" rest in
      exit (Xcli_vet.main rest)
  | "doc" :: rest ->
      let rest = filter_globals g ~cmd:"doc" rest in
      exit (Xcli_doc.main rest)
  | "fmt" :: rest -> handle_fmt g rest
  | "mod" :: rest ->
      let rest = filter_globals g ~cmd:"mod" rest in
      exit (Xcli_mod.main rest)
  | "work" :: rest ->
      let rest = filter_globals g ~cmd:"work" rest in
      exit (Xcli_work.main rest)
  | "cc" :: rest ->
      let rest = filter_globals g ~cmd:"cc" rest in
      exit (Xcli_toolchain_c.cc_main rest)
  | "ar" :: rest ->
      let rest = filter_globals g ~cmd:"ar" rest in
      exit (Xcli_toolchain_c.ar_main rest)
  | "nm" :: rest ->
      let rest = filter_globals g ~cmd:"nm" rest in
      exit (Xcli_toolchain_c.nm_main rest)
  | "objdump" :: rest ->
      let rest = filter_globals g ~cmd:"objdump" rest in
      exit (Xcli_toolchain_c.objdump_main rest)
  | "strip" :: rest ->
      let rest = filter_globals g ~cmd:"strip" rest in
      exit (Xcli_toolchain_c.strip_main rest)
  | "go" :: rest ->
      let rest = filter_globals g ~cmd:"go" rest in
      exit (Xcli_toolchain_go.go_main rest)
  | "zig" :: rest ->
      let rest = filter_globals g ~cmd:"zig" rest in
      exit (Xcli_toolchain_zig.zig_main rest)
  | "cargo" :: rest ->
      let rest = filter_globals g ~cmd:"cargo" rest in
      exit (Xcli_toolchain_rust.cargo_main rest)
  | "rustc" :: rest ->
      let rest = filter_globals g ~cmd:"rustc" rest in
      exit (Xcli_toolchain_rust.rustc_main rest)
  | "rustfmt" :: rest ->
      let rest = filter_globals g ~cmd:"rustfmt" rest in
      exit (Xcli_toolchain_rust.rustfmt_main rest)
  | "clippy" :: rest ->
      let rest = filter_globals g ~cmd:"clippy" rest in
      exit (Xcli_toolchain_rust.clippy_main rest)
  | "rustdoc" :: rest ->
      let rest = filter_globals g ~cmd:"rustdoc" rest in
      exit (Xcli_toolchain_rust.rustdoc_main rest)
  | cmd :: _ when is_option cmd ->
      Printf.eprintf "x: unknown option `%s`\n%s\n" cmd Xcli_help.usage;
      exit 2
  | cmd :: _ ->
      Printf.eprintf "x: unknown command `%s`\n%s\n" cmd Xcli_help.usage;
      exit 2
