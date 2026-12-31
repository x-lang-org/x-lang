(* `x test`: discover, compile and run X test programs.

   Test files are `*_test.x` programs with a `main` function.  Each test is
   compiled through Driver.compile_to_c and the same C compiler command as
   `x run` (Xcli_env + Xcli_env.compile_argv), run with captured stdout and
   stderr, and checked against its sibling `<name>.out` file when present
   (same semantics as test/language); otherwise a zero exit status is
   required.  Compilation and execution use a fresh temporary directory per
   test which is removed afterwards. *)

let fail_usage msg =
  Printf.eprintf "x test: %s\n%s\n" msg (Xcli_help.for_command "test");
  exit 2

let fail_io msg =
  Printf.eprintf "x test: %s\n" msg;
  exit 2

let string_contains ~needle haystack =
  if needle = "" then true
  else
    let nh = String.length haystack and nn = String.length needle in
    let rec loop i =
      if i + nn > nh then false
      else if String.sub haystack i nn = needle then true
      else loop (i + 1)
    in
    loop 0

type raw_case = { fs_path : string; display : string }

type test_case = {
  tc_fs : string;
  tc_display : string;
  tc_name : string;
  tc_module : string option;
}

type shuffle_mode = Shuffle_off | Shuffle_on | Shuffle_seed of int

type vet_mode = Vet_off | Vet_list | Vet_all

type options = {
  verbose : bool;
  run_filter : string option;
  skip_filter : string option;
  shuffle : shuffle_mode;
  short : bool;
  json : bool;
  timeout_s : float;
  count : int;
  list_only : bool;
  failfast : bool;
  compile_only : bool;
  output : string option;
  output_dir : string option;
  compile_outputs : (string * string) list;
  exec_wrapper : string list option;
  program_args : string list;
  includes : string list;
  opt_level : string;
  debug : bool;
  target : string option;
  cc : string;
  cflags : string;
  c_compile_args : string list;
  paths : string list;
  fullpath : bool;
  print_commands : bool;
  vet_mode : vet_mode;
  parallel : int;
}

type outcome = {
  o_name : string;
  o_file : string;
  o_passed : bool;
  o_exit_code : int;
  o_duration_ms : int;
  o_message : string;
  o_output : string option;
  o_commands : string list;
}

let positive_float raw =
  match float_of_string_opt raw with
  | Some f ->
      let cls = classify_float f in
      if cls = FP_normal || cls = FP_subnormal then Some f else None
  | None -> None

let exe_suffix () = if Sys.win32 then ".exe" else ""

let resolve_exe_path raw =
  if Sys.win32 && not (Xcli_util.has_suffix ~suffix:".exe" raw) then
    raw ^ ".exe"
  else raw

let default_compile_base tc = resolve_exe_path (tc.tc_name ^ ".test")

let default_compile_output opts tc =
  match List.assoc_opt tc.tc_display opts.compile_outputs with
  | Some out -> out
  | None -> default_compile_base tc

(* Sanitized relative path stem (without the `.x` suffix) used to
   disambiguate default `-c` outputs when several selected tests share the
   same basename stem under `-outputdir`. *)
let relative_path_stem tc =
  let abs = Xcli_util.absolute_posix tc.tc_fs in
  let cwd = Xcli_util.absolute_posix (Sys.getcwd ()) in
  let cwd_prefix =
    if Xcli_util.has_suffix ~suffix:"/" cwd then cwd else cwd ^ "/"
  in
  let rel =
    match Xcli_util.strip_prefix ~prefix:cwd_prefix abs with
    | Some rest when rest <> "" -> rest
    | _ -> Xcli_util.posix_basename abs
  in
  match Xcli_util.strip_suffix ~suffix:".x" rel with
  | Some stem -> stem
  | None -> rel

let path_qualified_stem tc =
  let rel = relative_path_stem tc in
  let b = Buffer.create (String.length rel) in
  String.iter
    (fun c ->
       match c with
       | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' | '-' | '.' ->
           Buffer.add_char b c
       | _ -> Buffer.add_char b '_')
    rel;
  Buffer.contents b

let strip_trailing_seps = Xcli_util.strip_trailing_seps

let join_output_dir dir name =
  let dir = strip_trailing_seps dir in
  if dir = "." then name else Filename.concat dir name

let ensure_output_dir dir =
  let dir = strip_trailing_seps dir in
  try
    Xcli_util.mkdir_p dir;
    if not (Xcli_util.is_dir dir) then
      fail_io
        (Printf.sprintf "output directory `%s` is not a directory" dir)
  with
  | Sys_error msg ->
      fail_io (Printf.sprintf "cannot create output directory `%s`: %s" dir msg)
  | Unix.Unix_error (e, _, _) ->
      fail_io
        (Printf.sprintf "cannot create output directory `%s`: %s" dir
           (Unix.error_message e))

(* Compute compile-only output paths.  Without -outputdir the legacy rule is
   `<stem>.test(.exe)` in the current directory and duplicate stems are a
   usage error.  With -outputdir files are placed under that directory; when
   several selected tests share a stem, affected tests switch to their
   sanitized relative path stem (a/same_test.x -> a_same_test.test).  If names
   still collide after qualification, fail with a usage error. *)
let resolve_compile_outputs opts selected =
  let arr = Array.of_list selected in
  let n = Array.length arr in
  match opts.output_dir with
  | None ->
      let seen = Hashtbl.create 16 in
      for i = 0 to n - 1 do
        let tc = arr.(i) in
        let out = default_compile_base tc in
        match Hashtbl.find_opt seen out with
        | Some other ->
            fail_usage
              (Printf.sprintf
                 "duplicate default output `%s` for `%s` and `%s`; use -o with a single test"
                 out tc.tc_display other)
        | None -> Hashtbl.add seen out tc.tc_display
      done;
      []
  | Some dir ->
      let base = Array.map (fun tc -> tc.tc_name ^ ".test") arr in
      let qualified =
        Array.map (fun tc -> path_qualified_stem tc ^ ".test") arr
      in
      let use_qualified = Array.make n false in
      let names = Array.make n "" in
      let collision_key name =
        if Sys.win32 then String.lowercase_ascii name else name
      in
      let rec resolve () =
        for i = 0 to n - 1 do
          let src = if use_qualified.(i) then qualified else base in
          names.(i) <- src.(i)
        done;
        let groups = Hashtbl.create 16 in
        for i = 0 to n - 1 do
          let key = collision_key names.(i) in
          let prev =
            match Hashtbl.find_opt groups key with
            | Some idxs -> idxs
            | None -> []
          in
          Hashtbl.replace groups key (i :: prev)
        done;
        let collided = ref [] in
        Hashtbl.iter
          (fun _ idxs ->
             if List.length idxs > 1 then collided := idxs :: !collided)
          groups;
        if !collided = [] then
          List.init n (fun i ->
              ( arr.(i).tc_display,
                join_output_dir dir (resolve_exe_path names.(i)) ))
        else begin
          let changed = ref false in
          List.iter
            (fun idxs ->
               List.iter
                 (fun i ->
                    if not use_qualified.(i) then begin
                      use_qualified.(i) <- true;
                      changed := true
                    end)
                 idxs)
            !collided;
          if !changed then resolve ()
          else begin
            let idxs = List.hd !collided in
            let a = List.hd idxs in
            let b = List.hd (List.tl idxs) in
            let out = join_output_dir dir (resolve_exe_path names.(a)) in
            fail_usage
              (Printf.sprintf
                 "duplicate default output `%s` for `%s` and `%s`; use -o with a single test"
                 out arr.(a).tc_display arr.(b).tc_display)
          end
        end
      in
      resolve ()

let parse_args ~verbose args =
  let verbose = ref verbose in
  let run_filter = ref None in
  let skip_filter = ref None in
  let shuffle = ref Shuffle_off in
  let short = ref false in
  let json = ref false in
  let timeout_s = ref 120.0 in
  let count = ref 1 in
  let list_only = ref false in
  let failfast = ref false in
  let compile_only = ref false in
  let output = ref None in
  let output_dir = ref None in
  let exec_wrapper = ref None in
  let program_args = ref [] in
  let includes = ref [] in
  let opt_level = ref "3" in
  let debug = ref false in
  let target = ref None in
  let cc = ref (Xcli_env.cc_command ()) in
  let cflags = ref (Xcli_env.cflags ()) in
  let c_compile_args = ref [] in
  let paths = ref [] in
  let fullpath = ref false in
  let print_commands = ref false in
  let vet_mode = ref Vet_off in
  let parallel = ref 1 in
  let parse_positive_opt opt v =
    match int_of_string_opt v with
    | Some n when n >= 1 -> n
    | _ ->
        fail_usage
          (Printf.sprintf "invalid %s value `%s` (expected a positive integer)"
             opt v)
  in
  let parse_vet v =
    match v with
    | "off" -> Vet_off
    | "list" -> Vet_list
    | "all" -> Vet_all
    | _ ->
        fail_usage
          (Printf.sprintf "invalid vet value `%s` (expected off, list, or all)"
             v)
  in
  let add_include v =
    if v = "" then fail_usage "option `-I` requires a non-empty directory";
    if not (Xcli_util.is_dir v) then
      fail_usage
        (Printf.sprintf
           "include directory `%s` does not exist or is not a directory" v);
    if not (List.mem v !includes) then includes := !includes @ [ v ]
  in
  let validate_opt v =
    match v with
    | "0" | "1" | "2" | "3" | "s" -> v
    | _ ->
        fail_usage
          (Printf.sprintf
             "invalid optimization level `%s` (expected 0, 1, 2, 3, or s)" v)
  in
  let set_target v =
    match Xcli_env.resolve_target v with
    | Ok resolved -> target := Some resolved
    | Error bad -> fail_usage (Printf.sprintf "unsupported target `%s`" bad)
  in
  let nonempty_macro opt v =
    if String.trim v = "" then
      fail_usage
        (Printf.sprintf "option `%s` requires a non-empty macro" opt);
    v
  in
  let add_compile xs = c_compile_args := !c_compile_args @ xs in
  let add_isystem v =
    if String.trim v = "" then
      fail_usage "option `-isystem` requires a non-empty directory";
    if not (Xcli_util.is_dir v) then
      fail_usage
        (Printf.sprintf
           "system include directory `%s` does not exist or is not a directory"
           v);
    add_compile [ "-isystem"; v ]
  in
  let set_output_dir v =
    if v = "" then
      fail_usage "option `-outputdir` requires a non-empty directory";
    if Xcli_util.exists v && not (Xcli_util.is_dir v) then
      fail_usage
        (Printf.sprintf
           "output directory `%s` exists and is not a directory" v);
    output_dir := Some v
  in
  let bad_format v =
    fail_usage
      (Printf.sprintf "unsupported message format `%s` (expected json)" v)
  in
  let parse_shuffle v =
    match v with
    | "off" -> Shuffle_off
    | "on" -> Shuffle_on
    | _ -> (
        match int_of_string_opt v with
        | Some n when n >= 0 -> Shuffle_seed n
        | _ ->
            fail_usage
              (Printf.sprintf
                 "invalid shuffle value `%s` (expected off, on, or a non-negative integer seed)"
                 v))
  in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ ->
        print_string (Xcli_help.for_command "test");
        exit 0
    | ("-v" | "--verbose") :: tl ->
        verbose := true;
        parse tl
    | ("-q" | "--quiet") :: tl -> parse tl
    | ("-json" | "--json") :: tl ->
        json := true;
        parse tl
    | "--message-format" :: v :: tl ->
        if v <> "json" then bad_format v;
        json := true;
        parse tl
    | "--message-format" :: [] ->
        fail_usage "option `--message-format` requires a value"
    | "--message-format=json" :: tl ->
        json := true;
        parse tl
    | tok :: tl when Xcli_util.has_prefix ~prefix:"--message-format=" tok -> (
        match Xcli_util.strip_prefix ~prefix:"--message-format=" tok with
        | Some v ->
            if v <> "json" then bad_format v;
            json := true;
            parse tl
        | None -> parse tl)
    | (("-run" | "-k") as opt) :: [] ->
        fail_usage (Printf.sprintf "option `%s` requires a value" opt)
    | (("-run" | "-k") as _opt) :: v :: tl ->
        run_filter := Some v;
        parse tl
    | "-skip" :: [] -> fail_usage "option `-skip` requires a value"
    | "-skip" :: v :: tl ->
        skip_filter := Some v;
        parse tl
    | "-shuffle" :: [] -> fail_usage "option `-shuffle` requires a value"
    | "-shuffle" :: v :: tl ->
        shuffle := parse_shuffle v;
        parse tl
    | tok :: tl when Xcli_util.has_prefix ~prefix:"-shuffle=" tok -> (
        match Xcli_util.strip_prefix ~prefix:"-shuffle=" tok with
        | Some v ->
            shuffle := parse_shuffle v;
            parse tl
        | None -> parse tl)
    | "-short" :: tl ->
        short := true;
        parse tl
    | "-timeout" :: [] -> fail_usage "option `-timeout` requires a value"
    | "-timeout" :: v :: tl -> (
        match positive_float v with
        | Some f ->
            timeout_s := f;
            parse tl
        | None ->
            fail_usage
              (Printf.sprintf
                 "invalid timeout `%s` (expected a positive number of seconds)"
                 v))
    | "-count" :: [] -> fail_usage "option `-count` requires a value"
    | "-count" :: v :: tl -> (
        match int_of_string_opt v with
        | Some n when n >= 1 ->
            count := n;
            parse tl
        | _ ->
            fail_usage
              (Printf.sprintf
                 "invalid count `%s` (expected a positive integer)" v))
    | "-list" :: tl ->
        list_only := true;
        parse tl
    | "-failfast" :: tl ->
        failfast := true;
        parse tl
    | "-fullpath" :: tl ->
        fullpath := true;
        parse tl
    | "-x" :: tl ->
        print_commands := true;
        parse tl
    | "--cc" :: [] -> fail_usage "option `--cc` requires a value"
    | "--cc" :: v :: tl ->
        cc := v;
        parse tl
    | "--cflags" :: [] -> fail_usage "option `--cflags` requires a value"
    | "--cflags" :: v :: tl ->
        cflags := v;
        parse tl
    | "-O" :: v :: tl ->
        opt_level := validate_opt v;
        parse tl
    | "--opt" :: v :: tl ->
        opt_level := validate_opt v;
        parse tl
    | ("-O" | "--opt") :: [] ->
        fail_usage "option `-O`/`--opt` requires a value"
    | tok :: tl
      when Xcli_util.has_prefix ~prefix:"-O" tok && String.length tok > 2 -> (
        match Xcli_util.strip_prefix ~prefix:"-O" tok with
        | Some v ->
            opt_level := validate_opt v;
            parse tl
        | None -> parse tl)
    | tok :: tl when Xcli_util.has_prefix ~prefix:"--opt=" tok -> (
        match Xcli_util.strip_prefix ~prefix:"--opt=" tok with
        | Some v ->
            opt_level := validate_opt v;
            parse tl
        | None -> parse tl)
    | ("-g" | "--debug") :: tl ->
        debug := true;
        parse tl
    | "--release" :: tl ->
        opt_level := "3";
        parse tl
    | "--target" :: [] -> fail_usage "option `--target` requires a value"
    | "--target" :: v :: tl ->
        set_target v;
        parse tl
    | "-D" :: [] -> fail_usage "option `-D` requires a value"
    | "-D" :: v :: tl ->
        add_compile [ "-D"; nonempty_macro "-D" v ];
        parse tl
    | tok :: tl
      when Xcli_util.has_prefix ~prefix:"-D" tok && String.length tok > 2 -> (
        match Xcli_util.strip_prefix ~prefix:"-D" tok with
        | Some v ->
            add_compile [ "-D"; nonempty_macro "-D" v ];
            parse tl
        | None -> parse tl)
    | "-U" :: [] -> fail_usage "option `-U` requires a value"
    | "-U" :: v :: tl ->
        add_compile [ "-U"; nonempty_macro "-U" v ];
        parse tl
    | tok :: tl
      when Xcli_util.has_prefix ~prefix:"-U" tok && String.length tok > 2 -> (
        match Xcli_util.strip_prefix ~prefix:"-U" tok with
        | Some v ->
            add_compile [ "-U"; nonempty_macro "-U" v ];
            parse tl
        | None -> parse tl)
    | "-isystem" :: [] -> fail_usage "option `-isystem` requires a value"
    | "-isystem" :: v :: tl ->
        add_isystem v;
        parse tl
    | "-vet" :: [] -> fail_usage "option `-vet` requires a value"
    | "-vet" :: v :: tl ->
        vet_mode := parse_vet v;
        parse tl
    | tok :: tl when Xcli_util.has_prefix ~prefix:"-vet=" tok -> (
        match Xcli_util.strip_prefix ~prefix:"-vet=" tok with
        | Some v ->
            vet_mode := parse_vet v;
            parse tl
        | None -> parse tl)
    | "-parallel" :: [] ->
        fail_usage "option `-parallel` requires a value"
    | "-parallel" :: v :: tl ->
        parallel := parse_positive_opt "-parallel" v;
        parse tl
    | tok :: tl when Xcli_util.has_prefix ~prefix:"-parallel=" tok -> (
        match Xcli_util.strip_prefix ~prefix:"-parallel=" tok with
        | Some v ->
            parallel := parse_positive_opt "-parallel" v;
            parse tl
        | None -> parse tl)
    | "-p" :: [] -> fail_usage "option `-p` requires a value"
    | "-p" :: v :: tl ->
        parallel := parse_positive_opt "-p" v;
        parse tl
    | tok :: tl when Xcli_util.has_prefix ~prefix:"-p=" tok -> (
        match Xcli_util.strip_prefix ~prefix:"-p=" tok with
        | Some v ->
            parallel := parse_positive_opt "-p" v;
            parse tl
        | None -> parse tl)
    | "-c" :: tl ->
        compile_only := true;
        parse tl
    | "-o" :: [] -> fail_usage "option `-o` requires a value"
    | "-o" :: v :: tl ->
        output := Some v;
        parse tl
    | "-outputdir" :: [] ->
        fail_usage "option `-outputdir` requires a value"
    | "-outputdir" :: v :: tl ->
        set_output_dir v;
        parse tl
    | tok :: tl when Xcli_util.has_prefix ~prefix:"-outputdir=" tok -> (
        match Xcli_util.strip_prefix ~prefix:"-outputdir=" tok with
        | Some v ->
            set_output_dir v;
            parse tl
        | None -> parse tl)
    | "-exec" :: [] -> fail_usage "option `-exec` requires a value"
    | "-exec" :: v :: tl ->
        let words = Xcli_env.split_words v in
        if words = [] then
          fail_usage "option `-exec` requires a non-empty command";
        exec_wrapper := Some words;
        parse tl
    | "-args" :: rest -> program_args := rest
    | "-I" :: [] -> fail_usage "option `-I` requires a value"
    | "-I" :: v :: tl ->
        add_include v;
        parse tl
    | tok :: tl
      when Xcli_util.has_prefix ~prefix:"-I" tok && String.length tok > 2 -> (
        match Xcli_util.strip_prefix ~prefix:"-I" tok with
        | Some v ->
            add_include v;
            parse tl
        | None -> parse tl)
    | tok :: _ when String.length tok > 0 && tok.[0] = '-' ->
        fail_usage (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl ->
        paths := !paths @ [ tok ];
        parse tl
  in
  parse args;
  (match !output with
   | Some raw ->
       if not !compile_only then fail_usage "option `-o` requires `-c`";
       if raw = "" then fail_usage "option `-o` requires a non-empty path";
       let ends_with_sep p =
         let n = String.length p in
         n > 0 && (p.[n - 1] = '/' || p.[n - 1] = '\\')
       in
       let resolved = resolve_exe_path raw in
       if ends_with_sep raw || Xcli_util.is_dir raw || Xcli_util.is_dir resolved
       then
         fail_usage
           (Printf.sprintf
              "option `-o` requires a file path, not a directory `%s`" raw)
   | None -> ());
  if !compile_only && !list_only then
    fail_usage "cannot combine `-c` with `-list`";
  (match (!output, !output_dir) with
   | Some _, Some _ -> fail_usage "cannot combine `-o` with `-outputdir`"
   | _ -> ());
  {
    verbose = !verbose;
    run_filter = !run_filter;
    skip_filter = !skip_filter;
    shuffle = !shuffle;
    short = !short;
    json = !json;
    timeout_s = !timeout_s;
    count = !count;
    list_only = !list_only;
    failfast = !failfast;
    compile_only = !compile_only;
    output = !output;
    output_dir = !output_dir;
    compile_outputs = [];
    exec_wrapper = !exec_wrapper;
    program_args = !program_args;
    includes = !includes;
    opt_level = !opt_level;
    debug = !debug;
    target = !target;
    cc = !cc;
    cflags = !cflags;
    c_compile_args = !c_compile_args;
    paths = !paths;
    fullpath = !fullpath;
    print_commands = !print_commands;
    vet_mode = !vet_mode;
    parallel = !parallel;
  }

let skip_dirs = [ "_build"; ".xcache"; ".git" ]

let sorted_entries dir =
  try Array.to_list (Sys.readdir dir) |> List.sort String.compare
  with Sys_error msg -> fail_io msg

let rec walk_tests dir rel acc =
  List.fold_left
    (fun acc entry ->
       let path = Filename.concat dir entry in
       let rel_path = if rel = "" then entry else rel ^ "/" ^ entry in
       if Xcli_util.is_dir path then
         if List.mem entry skip_dirs then acc
         else walk_tests path rel_path acc
       else if Xcli_util.has_suffix ~suffix:"_test.x" entry then
         { fs_path = path; display = rel_path } :: acc
       else acc)
    acc (sorted_entries dir)

let discover_explicit path =
  if Xcli_pkg.has_ellipsis path then begin
    match Xcli_pkg.expand_files ~pattern:path ~cwd:(Sys.getcwd ()) with
    | Error msg -> fail_io msg
    | Ok files ->
        files
        |> List.filter Xcli_pkg.is_test_file
        |> List.map (fun f ->
               { fs_path = f; display = Xcli_util.normalize_slashes f })
        |> List.sort (fun a b -> String.compare a.display b.display)
  end
  else if not (Xcli_util.exists path) then
    fail_io (Printf.sprintf "path `%s` does not exist" path)
  else if Xcli_util.is_dir path then
    let base = Xcli_util.normalize_slashes path in
    let sep =
      if Xcli_util.has_suffix ~suffix:"/" base then "" else "/"
    in
    walk_tests path "" []
    |> List.map (fun r -> { r with display = base ^ sep ^ r.display })
    |> List.sort (fun a b -> String.compare a.display b.display)
  else if Xcli_util.has_suffix ~suffix:".x" path then
    [ { fs_path = path; display = Xcli_util.normalize_slashes path } ]
  else
    fail_io (Printf.sprintf "`%s` is not an X source file" path)

let discover paths =
  let raw =
    if paths = [] then
      List.sort
        (fun a b -> String.compare a.display b.display)
        (walk_tests "." "" [])
    else List.concat_map discover_explicit paths
  in
  (* Deduplicate by display path, then sort deterministically. *)
  let seen = Hashtbl.create 16 in
  let deduped =
    List.filter
      (fun r ->
         if Hashtbl.mem seen r.display then false
         else begin
           Hashtbl.replace seen r.display ();
           true
         end)
      raw
  in
  List.sort (fun a b -> String.compare a.display b.display) deduped

let test_name_of_display display =
  let base = Xcli_util.posix_basename display in
  match Xcli_util.strip_suffix ~suffix:".x" base with
  | Some stem -> stem
  | None -> base

let module_name_of_source src =
  let lines = Xcli_util.split_lines src in
  let ident_end s =
    let n = String.length s in
    let i = ref 0 in
    while
      !i < n
      && (match s.[!i] with
          | 'a' .. 'z' | 'A' .. 'Z' | '0' .. '9' | '_' -> true
          | _ -> false)
    do
      incr i
    done;
    String.sub s 0 !i
  in
  let rec loop = function
    | [] -> None
    | line :: rest ->
        let t = String.trim line in
        if t = "" || Xcli_util.has_prefix ~prefix:"//" t then loop rest
        else if Xcli_util.has_prefix ~prefix:"module " t then begin
          let rest_text =
            String.sub t 7 (String.length t - 7)
          in
          let name = ident_end (String.trim rest_text) in
          if name = "" then None else Some name
        end else None
  in
  loop lines

let to_test_case raw =
  let module_name =
    try
      let src = Xcli_util.read_file raw.fs_path in
      module_name_of_source src
    with Sys_error _ -> None
  in
  {
    tc_fs = raw.fs_path;
    tc_display = raw.display;
    tc_name = test_name_of_display raw.display;
    tc_module = module_name;
  }

let matches_filter filter tc =
  let base = Xcli_util.posix_basename tc.tc_display in
  let check s = string_contains ~needle:filter s in
  check tc.tc_name || check base
  || (match tc.tc_module with Some m -> check m | None -> false)

let random_seed () =
  Random.self_init ();
  Random.int 1000000000

let resolve_shuffle = function
  | Shuffle_off -> None
  | Shuffle_seed n -> Some n
  | Shuffle_on -> Some (random_seed ())

(* Deterministic Fisher-Yates shuffle using the Park-Miller multiplicative
   generator (32-bit state fits comfortably in an OCaml 63-bit int).  The
   same seed produces the same permutation on every platform. *)
let shuffle_tests seed tests =
  let arr = Array.of_list tests in
  let n = Array.length arr in
  let state = ref (seed mod 2147483646 + 1) in
  let next () =
    state := (48271 * !state) mod 2147483647;
    !state
  in
  for i = n - 1 downto 1 do
    let j = next () mod (i + 1) in
    let tmp = arr.(i) in
    arr.(i) <- arr.(j);
    arr.(j) <- tmp
  done;
  Array.to_list arr

let elapsed_ms start =
  max 0
    (int_of_float (floor ((Unix.gettimeofday () -. start) *. 1000.0)))

let format_seconds s = Printf.sprintf "%g" s

let truncate_text ?(limit = 4000) s =
  if String.length s <= limit then s
  else String.sub s 0 limit ^ "\n...(truncated)"

let stdout_mismatch_message expected actual =
  Printf.sprintf "stdout mismatch\n--- expected ---\n%s\n--- actual ---\n%s"
    (truncate_text expected) (truncate_text actual)

let print_output_block display label text =
  if text <> "" then begin
    Printf.printf "%s %s:\n%!" label display;
    let lines = Xcli_util.split_lines text in
    List.iter (fun l -> Printf.printf "  %s\n%!" l) lines
  end

let compile_failure_message cres =
  if cres.Xcli_util.timed_out then "C compiler timed out"
  else
    let err = String.trim cres.Xcli_util.stderr in
    let out = String.trim cres.Xcli_util.stdout in
    let detail = if err <> "" then err else out in
    let base =
      Printf.sprintf "C compiler exited with status %d" cres.exit_code
    in
    if detail = "" then base else base ^ ": " ^ detail

let make_test_tmp () =
  try Xcli_util.make_temp_dir "xtest"
  with Unix.Unix_error (e, _, _) ->
    fail_io
      (Printf.sprintf "cannot create temporary directory: %s"
         (Unix.error_message e));
    assert false

let maybe_print_command opts line =
  if (opts.verbose || opts.print_commands) && not opts.json then
    Printf.printf "%s\n%!" line

let record_command opts cmds line =
  cmds := line :: !cmds;
  maybe_print_command opts line

let vet_check opts tc =
  match opts.vet_mode with
  | Vet_off -> None
  | Vet_list | Vet_all -> (
      try
        let src = Xcli_util.read_file tc.tc_fs in
        try
          let prog = Parser.parse_program src in
          let ds = Xcli_vet.collect_program_diags tc.tc_display src prog in
          if ds = [] then None
          else
            let lines =
              List.map
                (fun (d : Xcli_json.diagnostic) ->
                   Printf.sprintf "%s:%d:%d: %s: %s" d.file d.line d.column
                     d.severity d.message)
                ds
            in
            Some ("vet: " ^ String.concat "\n" lines)
        with
        | Ast.Error (pos, msg) ->
            Some
              (Printf.sprintf "vet: %s:%d:%d: error: %s" tc.tc_display
                 pos.Ast.line pos.Ast.col msg)
        | Failure msg -> Some ("vet: error: " ^ msg)
        | Sys_error msg -> Some ("vet: error: " ^ msg)
      with Sys_error msg -> Some ("vet: error: " ^ msg))

let prepare_compile opts tc ~tmp ~out_exe =
  let src =
    try Ok (Xcli_util.read_file tc.tc_fs)
    with Sys_error msg -> Error ("cannot read source: " ^ msg)
  in
  match src with
  | Error msg -> Error msg
  | Ok src -> (
      try
        let c_file = Filename.concat tmp "test.c" in
        let c = Driver.compile_to_c src in
        Xcli_util.write_file c_file c;
        let prog, args =
          Xcli_env.compile_argv ~mode:Xcli_env.Link ~cc:opts.cc
            ~cflags:opts.cflags ~opt_level:opts.opt_level ~debug:opts.debug
            ~target:opts.target ~c_compile_args:opts.c_compile_args
            ~c_link_args:[] ~c_file ~out_file:out_exe
        in
        Ok (prog, args)
      with
      | Ast.Error (pos, msg) ->
          Error
            (Printf.sprintf "compile error: %s:%d:%d: %s" tc.tc_display
               pos.Ast.line pos.Ast.col msg)
      | Failure msg -> Error ("compile error: " ^ msg)
      | Sys_error msg -> Error ("error: " ^ msg)
      | Unix.Unix_error (e, fn, arg) ->
          Error
            (Printf.sprintf "error: %s (%s %s)" (Unix.error_message e) fn arg))

let compile_test_exe opts tc ~tmp ~out_exe ~cmds =
  match prepare_compile opts tc ~tmp ~out_exe with
  | Error msg -> Error msg
  | Ok (prog, args) ->
      record_command opts cmds
        (Printf.sprintf "compile %s: %s" tc.tc_display
           (Xcli_util.command_line prog args));
      let cres = Xcli_util.run_capture ~timeout:120.0 prog args in
      if cres.Xcli_util.timed_out || cres.exit_code <> 0 then
        Error (compile_failure_message cres)
      else Ok ()

let load_expected tc =
  let out_path =
    try Filename.chop_extension tc.tc_fs ^ ".out"
    with Invalid_argument _ -> tc.tc_fs ^ ".out"
  in
  if Xcli_util.is_file out_path then
    try Ok (Some (Xcli_util.read_file out_path))
    with Sys_error msg ->
      Error
        (Printf.sprintf "cannot read expected output `%s`: %s" out_path msg)
  else Ok None

let run_command opts exe =
  match opts.exec_wrapper with
  | None -> (exe, opts.program_args)
  | Some (prog :: wargs) -> (prog, wargs @ [ exe ] @ opts.program_args)
  | Some [] -> (exe, opts.program_args)

let evaluate_run opts ~expected (r : Xcli_util.exec_result) =
  if r.timed_out then
    ( false,
      Printf.sprintf "timed out after %ss" (format_seconds opts.timeout_s),
      -1 )
  else
    let actual_norm = Xcli_util.normalize_newlines r.stdout in
    match expected with
    | Some exp -> (
        let exp_norm = Xcli_util.normalize_newlines exp in
        let mismatch = actual_norm <> exp_norm in
        if r.exit_code = 0 && not mismatch then (true, "", 0)
        else
          let parts =
            (if r.exit_code <> 0 then
               [ Printf.sprintf "exit status %d" r.exit_code ]
             else [])
            @
            if mismatch then
              [ stdout_mismatch_message exp_norm actual_norm ]
            else []
          in
          (false, String.concat "\n" parts, r.exit_code))
    | None ->
        if r.exit_code = 0 then (true, "", 0)
        else
          let detail = String.trim r.stderr in
          let msg =
            if detail = "" then Printf.sprintf "exit status %d" r.exit_code
            else Printf.sprintf "exit status %d: %s" r.exit_code detail
          in
          (false, msg, r.exit_code)

let execute_test opts tc =
  let start = Unix.gettimeofday () in
  let name = tc.tc_name in
  let file = tc.tc_display in
  let cmds = ref [] in
  let fail ?(exit_code = -1) message =
    {
      o_name = name;
      o_file = file;
      o_passed = false;
      o_exit_code = exit_code;
      o_duration_ms = elapsed_ms start;
      o_message = message;
      o_output = None;
      o_commands = List.rev !cmds;
    }
  in
  let ok () =
    {
      o_name = name;
      o_file = file;
      o_passed = true;
      o_exit_code = 0;
      o_duration_ms = elapsed_ms start;
      o_message = "";
      o_output = None;
      o_commands = List.rev !cmds;
    }
  in
  match vet_check opts tc with
  | Some msg -> fail msg
  | None ->
      let tmp = make_test_tmp () in
      Fun.protect
        ~finally:(fun () -> Xcli_util.remove_tree_quiet tmp)
        (fun () ->
           let exe = Filename.concat tmp ("test" ^ exe_suffix ()) in
           match compile_test_exe opts tc ~tmp ~out_exe:exe ~cmds with
           | Error msg -> fail msg
           | Ok () -> (
               match load_expected tc with
               | Error msg -> fail ~exit_code:0 msg
               | Ok expected -> (
                   let run_prog, run_args = run_command opts exe in
                   let env_extra =
                     if opts.short then [ ("X_TEST_SHORT", "1") ] else []
                   in
                   try
                     let rec loop i first_failure =
                       if i > opts.count then
                         match first_failure with
                         | Some (code, msg) -> fail ~exit_code:code msg
                         | None -> ok ()
                       else begin
                         record_command opts cmds
                           (Printf.sprintf "run %s: %s" file
                              (Xcli_util.command_line run_prog run_args));
                         let r =
                           Xcli_util.run_capture ~timeout:opts.timeout_s
                             ~env:env_extra run_prog run_args
                         in
                         if opts.verbose && not opts.json then begin
                           print_output_block file "stdout" r.Xcli_util.stdout;
                           print_output_block file "stderr" r.Xcli_util.stderr
                         end;
                         let prefix meta =
                           if opts.count > 1 then
                             Printf.sprintf "run %d/%d: %s" i opts.count meta
                           else meta
                         in
                         let passed, message, ec =
                           evaluate_run opts ~expected r
                         in
                         let failure =
                           if passed then None else Some (ec, prefix message)
                         in
                         let next_failure =
                           match first_failure with
                           | Some _ as existing -> existing
                           | None -> failure
                         in
                         loop (i + 1) next_failure
                       end
                     in
                     loop 1 None
                   with
                   | Ast.Error (pos, msg) ->
                       fail
                         (Printf.sprintf "compile error: %s:%d:%d: %s" file
                            pos.Ast.line pos.Ast.col msg)
                   | Failure msg -> fail ("compile error: " ^ msg)
                   | Sys_error msg -> fail ("error: " ^ msg)
                   | Unix.Unix_error (e, fn, arg) ->
                       fail
                         (Printf.sprintf "error: %s (%s %s)"
                            (Unix.error_message e) fn arg))))

let compile_only_test opts tc =
  let start = Unix.gettimeofday () in
  let name = tc.tc_name in
  let file = tc.tc_display in
  let out_file =
    match opts.output with
    | Some raw -> resolve_exe_path raw
    | None -> default_compile_output opts tc
  in
  let cmds = ref [] in
  let fail message =
    {
      o_name = name;
      o_file = file;
      o_passed = false;
      o_exit_code = -1;
      o_duration_ms = elapsed_ms start;
      o_message = message;
      o_output = None;
      o_commands = List.rev !cmds;
    }
  in
  let ok () =
    {
      o_name = name;
      o_file = file;
      o_passed = true;
      o_exit_code = 0;
      o_duration_ms = elapsed_ms start;
      o_message = "";
      o_output = Some out_file;
      o_commands = List.rev !cmds;
    }
  in
  match vet_check opts tc with
  | Some msg -> fail msg
  | None ->
      let tmp = make_test_tmp () in
      Fun.protect
        ~finally:(fun () -> Xcli_util.remove_tree_quiet tmp)
        (fun () ->
           match compile_test_exe opts tc ~tmp ~out_exe:out_file ~cmds with
           | Error msg -> fail msg
           | Ok () -> ok ())

(* Bounded concurrent test execution.  Each selected test runs its C
   compiler process and test process asynchronously (Unix.create_process +
   polled Unix.waitpid), with at most [parallel] tests in flight.  The single
   scheduler process performs frontend code generation synchronously, so no
   OCaml threads or fork are required.  Outcomes are kept in selection order;
   -failfast stops starting new tests once a completed test fails while
   already-running tests finish. *)

type child_proc = {
  cp_pid : int;
  cp_out : string;
  cp_err : string;
  cp_start : float;
  cp_deadline : float;
  mutable cp_timed_out : bool;
  mutable cp_kill_deadline : float;
}

type job_state =
  | Job_pending
  | Job_compile of child_proc
  | Job_run of child_proc
  | Job_done

type job = {
  j_tc : test_case;
  mutable j_state : job_state;
  mutable j_tmp : string option;
  mutable j_exe : string;
  mutable j_out_target : string;
  mutable j_expected : string option;
  mutable j_run_i : int;
  mutable j_first_failure : (int * string) option;
  mutable j_commands : string list;
  mutable j_start : float;
  mutable j_outcome : outcome option;
}

let devnull_path = if Sys.win32 then "NUL" else "/dev/null"

let spawn_capture ~env prog args out_path err_path =
  let out_fd =
    Unix.openfile out_path [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC ] 0o600
  in
  let err_fd =
    Unix.openfile err_path [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC ] 0o600
  in
  let in_fd, close_in_fd =
    try (Unix.openfile devnull_path [ Unix.O_RDONLY ] 0, true)
    with _ -> (Unix.stdin, false)
  in
  let argv = Array.of_list (prog :: args) in
  let close_fds () =
    (try Unix.close out_fd with _ -> ());
    (try Unix.close err_fd with _ -> ());
    if close_in_fd then (try Unix.close in_fd with _ -> ())
  in
  let pid =
    try
      if env = [] then Unix.create_process prog argv in_fd out_fd err_fd
      else
        Unix.create_process_env prog argv (Xcli_util.environment_with env)
          in_fd out_fd err_fd
    with exn ->
      close_fds ();
      raise exn
  in
  close_fds ();
  pid

let poll_child (cp : child_proc) =
  try
    match Unix.waitpid [ Unix.WNOHANG ] cp.cp_pid with
    | 0, _ ->
        let now = Unix.gettimeofday () in
        if (not cp.cp_timed_out) && now >= cp.cp_deadline then begin
          cp.cp_timed_out <- true;
          cp.cp_kill_deadline <- now +. 3.0;
          (try Unix.kill cp.cp_pid Sys.sigkill
           with _ -> (try Unix.kill cp.cp_pid Sys.sigterm with _ -> ()));
          None
        end
        else if cp.cp_timed_out && now >= cp.cp_kill_deadline then
          Some (true, Unix.WEXITED 137)
        else None
    | _, status -> Some (cp.cp_timed_out, status)
  with Unix.Unix_error (Unix.ECHILD, _, _) ->
    Some (cp.cp_timed_out, Unix.WEXITED 137)

let result_of_child cp (timed_out, status) =
  let exit_code =
    match status with
    | Unix.WEXITED c -> c
    | Unix.WSIGNALED s | Unix.WSTOPPED s -> 128 + s
  in
  let stdout = try Xcli_util.read_file cp.cp_out with _ -> "" in
  let stderr = try Xcli_util.read_file cp.cp_err with _ -> "" in
  let duration_ms =
    max 0
      (int_of_float (floor ((Unix.gettimeofday () -. cp.cp_start) *. 1000.0)))
  in
  { Xcli_util.exit_code; stdout; stderr; timed_out; duration_ms }

let cleanup_job job =
  match job.j_tmp with
  | Some tmp ->
      job.j_tmp <- None;
      Xcli_util.remove_tree_quiet tmp
  | None -> ()

let finish_job_ok job ~output =
  let dur = elapsed_ms job.j_start in
  cleanup_job job;
  job.j_outcome <-
    Some
      {
        o_name = job.j_tc.tc_name;
        o_file = job.j_tc.tc_display;
        o_passed = true;
        o_exit_code = 0;
        o_duration_ms = dur;
        o_message = "";
        o_output = output;
        o_commands = List.rev job.j_commands;
      };
  job.j_state <- Job_done

let finish_job_failed opts stop_scheduling job ?(exit_code = -1) message =
  let dur = elapsed_ms job.j_start in
  cleanup_job job;
  job.j_outcome <-
    Some
      {
        o_name = job.j_tc.tc_name;
        o_file = job.j_tc.tc_display;
        o_passed = false;
        o_exit_code = exit_code;
        o_duration_ms = dur;
        o_message = message;
        o_output = None;
        o_commands = List.rev job.j_commands;
      };
  job.j_state <- Job_done;
  if opts.failfast then stop_scheduling := true

let record_job_command opts job line =
  job.j_commands <- line :: job.j_commands;
  maybe_print_command opts line

let start_run opts stop_scheduling job =
  let tc = job.j_tc in
  let run_prog, run_args = run_command opts job.j_exe in
  record_job_command opts job
    (Printf.sprintf "run %s: %s" tc.tc_display
       (Xcli_util.command_line run_prog run_args));
  let env_extra = if opts.short then [ ("X_TEST_SHORT", "1") ] else [] in
  let tmp = match job.j_tmp with Some t -> t | None -> "" in
  let out_path = Filename.concat tmp (Printf.sprintf "run%d.out" job.j_run_i) in
  let err_path = Filename.concat tmp (Printf.sprintf "run%d.err" job.j_run_i) in
  try
    let now = Unix.gettimeofday () in
    let pid = spawn_capture ~env:env_extra run_prog run_args out_path err_path in
    job.j_state <-
      Job_run
        {
          cp_pid = pid;
          cp_out = out_path;
          cp_err = err_path;
          cp_start = now;
          cp_deadline = now +. opts.timeout_s;
          cp_timed_out = false;
          cp_kill_deadline = 0.0;
        };
    true
  with
  | Unix.Unix_error (e, fn, arg) ->
      finish_job_failed opts stop_scheduling job ~exit_code:(-1)
        (Printf.sprintf "error: %s (%s %s)" (Unix.error_message e) fn arg);
      false
  | Sys_error msg ->
      finish_job_failed opts stop_scheduling job ~exit_code:(-1)
        ("error: " ^ msg);
      false
  | Failure msg ->
      finish_job_failed opts stop_scheduling job ~exit_code:(-1)
        ("compile error: " ^ msg);
      false

let start_compile opts stop_scheduling job =
  let tc = job.j_tc in
  let tmp = make_test_tmp () in
  job.j_tmp <- Some tmp;
  let exe =
    if opts.compile_only then job.j_out_target
    else Filename.concat tmp ("test" ^ exe_suffix ())
  in
  job.j_exe <- exe;
  match prepare_compile opts tc ~tmp ~out_exe:exe with
  | Error msg ->
      finish_job_failed opts stop_scheduling job ~exit_code:(-1) msg;
      false
  | Ok (prog, args) ->
      record_job_command opts job
        (Printf.sprintf "compile %s: %s" tc.tc_display
           (Xcli_util.command_line prog args));
      let cc_out = Filename.concat tmp "cc.out" in
      let cc_err = Filename.concat tmp "cc.err" in
      (try
         let now = Unix.gettimeofday () in
         let pid = spawn_capture ~env:[] prog args cc_out cc_err in
         job.j_state <-
           Job_compile
             {
               cp_pid = pid;
               cp_out = cc_out;
               cp_err = cc_err;
               cp_start = now;
               cp_deadline = now +. 120.0;
               cp_timed_out = false;
               cp_kill_deadline = 0.0;
             };
         true
       with
       | Unix.Unix_error (e, fn, arg) ->
           finish_job_failed opts stop_scheduling job ~exit_code:(-1)
             (Printf.sprintf "error: %s (%s %s)" (Unix.error_message e) fn arg);
           false
       | Sys_error msg ->
           finish_job_failed opts stop_scheduling job ~exit_code:(-1)
             ("error: " ^ msg);
           false
       | Failure msg ->
           finish_job_failed opts stop_scheduling job ~exit_code:(-1)
             ("compile error: " ^ msg);
           false)

let poll_job opts stop_scheduling job =
  match job.j_state with
  | Job_compile cp -> (
      match poll_child cp with
      | None -> None
      | Some (timed_out, status) ->
          let cres = result_of_child cp (timed_out, status) in
          if cres.Xcli_util.timed_out || cres.Xcli_util.exit_code <> 0 then
            finish_job_failed opts stop_scheduling job ~exit_code:(-1)
              (compile_failure_message cres)
          else if opts.compile_only then
            finish_job_ok job ~output:(Some job.j_out_target)
          else begin
            match load_expected job.j_tc with
            | Error msg ->
                finish_job_failed opts stop_scheduling job ~exit_code:0 msg
            | Ok expected ->
                job.j_expected <- expected;
                job.j_run_i <- 1;
                ignore (start_run opts stop_scheduling job)
          end;
          Some ())
  | Job_run cp -> (
      match poll_child cp with
      | None -> None
      | Some (timed_out, status) ->
          let r = result_of_child cp (timed_out, status) in
          if opts.verbose && not opts.json then begin
            print_output_block job.j_tc.tc_display "stdout" r.Xcli_util.stdout;
            print_output_block job.j_tc.tc_display "stderr" r.Xcli_util.stderr
          end;
          let prefix meta =
            if opts.count > 1 then
              Printf.sprintf "run %d/%d: %s" job.j_run_i opts.count meta
            else meta
          in
          let passed, message, ec =
            evaluate_run opts ~expected:job.j_expected r
          in
          let failure = if passed then None else Some (ec, prefix message) in
          let next_failure =
            match job.j_first_failure with
            | Some _ as existing -> existing
            | None -> failure
          in
          job.j_first_failure <- next_failure;
          if job.j_run_i < opts.count then begin
            job.j_run_i <- job.j_run_i + 1;
            ignore (start_run opts stop_scheduling job)
          end
          else begin
            match next_failure with
            | Some (code, msg) ->
                finish_job_failed opts stop_scheduling job ~exit_code:code msg
            | None -> finish_job_ok job ~output:None
          end;
          Some ())
  | Job_pending | Job_done -> None

let execute_parallel opts tests =
  let jobs =
    Array.of_list
      (List.map
         (fun tc ->
            {
              j_tc = tc;
              j_state = Job_pending;
              j_tmp = None;
              j_exe = "";
              j_out_target = "";
              j_expected = None;
              j_run_i = 0;
              j_first_failure = None;
              j_commands = [];
              j_start = Unix.gettimeofday ();
              j_outcome = None;
            })
         tests)
  in
  let n = Array.length jobs in
  let next = ref 0 in
  let active = ref [] in
  let stop_scheduling = ref false in
  let start_job i =
    let job = jobs.(i) in
    job.j_start <- Unix.gettimeofday ();
    if opts.compile_only then
      job.j_out_target <-
        (match opts.output with
         | Some raw -> resolve_exe_path raw
         | None -> default_compile_output opts job.j_tc);
    match vet_check opts job.j_tc with
    | Some msg ->
        finish_job_failed opts stop_scheduling job ~exit_code:(-1) msg;
        false
    | None -> start_compile opts stop_scheduling job
  in
  let rec fill () =
    if List.length !active < opts.parallel && !next < n && not !stop_scheduling
    then begin
      let i = !next in
      incr next;
      let started = start_job i in
      if started then active := i :: !active;
      fill ()
    end
  in
  let rec loop () =
    fill ();
    if !active = [] then begin
      if !next < n && not !stop_scheduling then loop ()
    end
    else begin
      let progressed = ref false in
      List.iter
        (fun i ->
           match poll_job opts stop_scheduling jobs.(i) with
           | Some () -> progressed := true
           | None -> ())
        !active;
      active :=
        List.filter
          (fun i ->
             match jobs.(i).j_state with Job_done -> false | _ -> true)
          !active;
      if (not !progressed) && !active <> [] then
        (try Unix.sleepf 0.01 with _ -> ());
      loop ()
    end
  in
  loop ();
  Array.to_list jobs |> List.filter_map (fun j -> j.j_outcome)

let outcome_json ~include_commands o =
  let output_field =
    match o.o_output with
    | Some p -> Printf.sprintf ",\"output\":\"%s\"" (Xcli_json.escape p)
    | None -> ""
  in
  let commands_field =
    if include_commands then
      Printf.sprintf ",\"commands\":[%s]"
        (String.concat ","
           (List.map
              (fun c -> "\"" ^ Xcli_json.escape c ^ "\"")
              o.o_commands))
    else ""
  in
  Printf.sprintf
    "{\"name\":\"%s\",\"file\":\"%s\",\"passed\":%s,\"exit_code\":%d,\"duration_ms\":%d,\"message\":\"%s\"%s%s}"
    (Xcli_json.escape o.o_name) (Xcli_json.escape o.o_file)
    (if o.o_passed then "true" else "false")
    o.o_exit_code o.o_duration_ms (Xcli_json.escape o.o_message) output_field
    commands_field

let render_json ?shuffle_seed ?(include_commands = false) outcomes passed failed =
  let items =
    String.concat ","
      (List.map (outcome_json ~include_commands) outcomes)
  in
  let seed_field =
    match shuffle_seed with
    | Some n -> Printf.sprintf "\"shuffle_seed\":%d," n
    | None -> ""
  in
  Printf.sprintf
    "{\"ok\":%s,\"total\":%d,\"passed\":%d,\"failed\":%d,%s\"tests\":[%s]}\n"
    (if failed = 0 then "true" else "false")
    (passed + failed) passed failed seed_field items

let main ~verbose args =
  let opts = parse_args ~verbose args in
  List.iter Stdlib_loader.add_search_dir opts.includes;
  let raw = discover opts.paths in
  let all = List.map to_test_case raw in
  let after_run =
    match opts.run_filter with
    | None -> all
    | Some pat -> List.filter (matches_filter pat) all
  in
  let selected =
    match opts.skip_filter with
    | None -> after_run
    | Some pat -> List.filter (fun tc -> not (matches_filter pat tc)) after_run
  in
  if selected = [] then begin
    match opts.skip_filter with
    | Some pat when after_run <> [] ->
        fail_io (Printf.sprintf "all tests skipped by pattern `%s`" pat)
    | _ -> (
        match opts.run_filter with
        | Some pat when all <> [] ->
            fail_io (Printf.sprintf "no tests match pattern `%s`" pat)
        | _ -> fail_io "no tests found")
  end;
  let selected =
    if opts.fullpath then
      List.map
        (fun tc ->
           { tc with tc_display = Xcli_util.absolute_posix tc.tc_fs })
        selected
    else selected
  in
  let opts =
    if opts.compile_only && opts.output = None then
      { opts with compile_outputs = resolve_compile_outputs opts selected }
    else opts
  in
  if opts.compile_only then begin
    match opts.output with
    | Some _ ->
        if List.length selected <> 1 then
          fail_usage
            (Printf.sprintf "option `-o` requires a single test (selected %d)"
               (List.length selected))
    | None -> ()
  end;
  (match opts.output_dir with
   | Some dir -> ensure_output_dir dir
   | None -> ());
  let shuffle_seed = resolve_shuffle opts.shuffle in
  let tests =
    match shuffle_seed with
    | Some seed -> shuffle_tests seed selected
    | None -> selected
  in
  if opts.list_only then begin
    List.iter (fun tc -> Printf.printf "%s\n" tc.tc_display) tests;
    0
  end
  else begin
    (match shuffle_seed with
     | Some seed when not opts.json ->
         Printf.printf "-test.shuffle %d\n%!" seed
     | _ -> ());
    let execute =
      if opts.compile_only then fun tc -> compile_only_test opts tc
      else fun tc -> execute_test opts tc
    in
    let outcomes =
      if opts.parallel > 1 then execute_parallel opts tests
      else if opts.failfast then
        let rec loop acc = function
          | [] -> List.rev acc
          | tc :: rest ->
              let o = execute tc in
              if o.o_passed then loop (o :: acc) rest else List.rev (o :: acc)
        in
        loop [] tests
      else List.map execute tests
    in
    let passed = List.length (List.filter (fun o -> o.o_passed) outcomes) in
    let failed = List.length outcomes - passed in
    let include_commands = opts.print_commands in
    if opts.json then
      Printf.printf "%s%!"
        (render_json ?shuffle_seed ~include_commands outcomes passed failed)
    else begin
      List.iter
        (fun o ->
           if o.o_passed then begin
             match o.o_output with
             | Some out ->
                 Printf.printf "ok   %s -> %s (%dms)\n%!" o.o_file out
                   o.o_duration_ms
             | None ->
                 Printf.printf "ok   %s (%dms)\n%!" o.o_file o.o_duration_ms
           end
           else begin
             Printf.printf "FAIL %s (%dms)\n%!" o.o_file o.o_duration_ms;
             List.iter
               (fun l -> Printf.printf "  %s\n" l)
               (String.split_on_char '\n' o.o_message)
           end;
           flush stdout)
        outcomes;
      Printf.printf "ok %d  failed %d\n%!" passed failed
    end;
    if failed > 0 then 1 else 0
  end
