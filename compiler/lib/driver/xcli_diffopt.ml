(* `x diff-opt`: compile a program twice through the stage0 C23 backend
   (-O0 and -O3), run both executables with the same arguments in isolated
   directories, and compare exit code, stdout and stderr.  This mirrors
   FTLC's --diff-opt workflow as an explicit CLI command. *)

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

let is_dir path = try Sys.file_exists path && Sys.is_directory path with Sys_error _ -> false

let split_words s =
  List.filter (fun x -> x <> "") (String.split_on_char ' ' (String.trim s))

let wait_code pid =
  let _, status = Unix.waitpid [] pid in
  match status with
  | Unix.WEXITED c -> c
  | Unix.WSIGNALED s -> 128 + s
  | Unix.WSTOPPED s -> 128 + s

let run_capture ~cwd prog args =
  let out_path = Filename.temp_file "xdiffout" "" in
  let err_path = Filename.temp_file "x-diff-err" "" in
  let fd_out =
    Unix.openfile out_path [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC ] 0o600
  in
  let fd_err =
    Unix.openfile err_path [ Unix.O_WRONLY; Unix.O_CREAT; Unix.O_TRUNC ] 0o600
  in
  let pid =
    try
      let argv = Array.of_list (prog :: args) in
      let old = Sys.getcwd () in
      (match cwd with Some d -> Unix.chdir d | None -> ());
      let pid =
        try Unix.create_process prog argv Unix.stdin fd_out fd_err
        with exn ->
          (match cwd with Some _ -> Unix.chdir old | None -> ());
          raise exn
      in
      (match cwd with Some _ -> Unix.chdir old | None -> ());
      pid
    with exn ->
      Unix.close fd_out;
      Unix.close fd_err;
      (try Sys.remove out_path with _ -> ());
      (try Sys.remove err_path with _ -> ());
      raise exn
  in
  Unix.close fd_out;
  Unix.close fd_err;
  let code = wait_code pid in
  let stdout = try read_file out_path with Sys_error _ -> "" in
  let stderr = try read_file err_path with Sys_error _ -> "" in
  (try Sys.remove out_path with _ -> ());
  (try Sys.remove err_path with _ -> ());
  (code, stdout, stderr)

let rec remove_tree path =
  try
    if is_dir path then begin
      let entries = try Array.to_list (Sys.readdir path) with Sys_error _ -> [] in
      List.iter (fun n -> remove_tree (Filename.concat path n)) entries;
      Unix.rmdir path
    end
    else Sys.remove path
  with _ -> ()

let report_error file src (pos : Ast.pos) msg =
  Printf.eprintf "%s:%d:%d: error: %s\n" file pos.Ast.line pos.Ast.col msg;
  let lines = String.split_on_char '\n' src in
  if pos.line >= 1 && pos.line <= List.length lines then begin
    let line = List.nth lines (pos.line - 1) in
    Printf.eprintf "  %s\n" line;
    let prefix_len = max 0 (pos.col - 1) in
    let prefix = if prefix_len > String.length line then String.length line else prefix_len in
    Printf.eprintf "  %s^\n" (String.make prefix ' ')
  end

let fail_usage msg =
  Printf.eprintf "x diff-opt: %s\n%s\n" msg Xcli_help.diffopt_help;
  exit 2

let build_variant ~work ~cc ~cflags ~opt ~src ~build_id ~pipeline =
  let _ = build_id in
  let xir = Driver.lower_source src in
  let xir =
    match Xir_pipeline.resolve pipeline with
    | Ok (name, passes) when passes <> [] ->
        let policy = Xparallel.default_policy () in
        let result = Xir_pipeline.run_program ~policy ~pipeline_name:name ~passes xir in
        result.output_program
    | Ok _ -> xir
    | Error msg -> failwith ("pipeline: " ^ msg)
  in
  let c = Codegen.emit_program xir in
  let c_file = Filename.concat work ("variant_O" ^ opt ^ ".c") in
  write_file c_file c;
  let exe =
    Filename.concat work
      ("variant_O" ^ opt ^ (if Sys.win32 then ".exe" else ""))
  in
  let prog, args =
    Xcli_env.compile_argv ~mode:Xcli_env.Link ~cc ~cflags ~opt_level:opt
      ~debug:false ~target:None ~c_compile_args:[] ~c_link_args:[]
      ~c_file ~out_file:exe
  in
  let code, stdout, stderr = run_capture ~cwd:(Some work) prog args in
  if code = 0 && Sys.file_exists exe then Ok (exe, stdout, stderr)
  else Error (code, stdout, stderr)

let json_result ~ok ~file ?(stage = "") ?(variant = "") ?(compiler_exit_code = 0)
    ?(build_debug = true) ?(build_release = true) ?debug ?release ?matches
    ?(stdout = "") ?(stderr = "") () =
  let fields = ref [ ("ok", Xcli_json.bool_json ok); ("file", Xcli_json.string_json file) ] in
  if stage <> "" then fields := !fields @ [ ("stage", Xcli_json.string_json stage) ];
  if variant <> "" then fields := !fields @ [ ("variant", Xcli_json.string_json variant) ];
  if stage = "build" then
    fields := !fields @ [ ("compiler_exit_code", Xcli_json.int_json compiler_exit_code) ];
  fields :=
    !fields
    @ [ ("build", Printf.sprintf "{\"debug\":%s,\"release\":%s}"
           (Xcli_json.bool_json build_debug) (Xcli_json.bool_json build_release)) ];
  (match (debug, release, matches) with
   | Some d, Some r, Some (me, mo, mer) ->
       let one (code, out, err) =
         Printf.sprintf "{\"exit_code\":%d,\"stdout\":%s,\"stderr\":%s}"
           code (Xcli_json.string_json out) (Xcli_json.string_json err)
       in
       fields :=
         !fields
         @ [
             ("debug", one d);
             ("release", one r);
             ( "matches",
               Printf.sprintf "{\"exit_code\":%s,\"stdout\":%s,\"stderr\":%s}"
                 (Xcli_json.bool_json me) (Xcli_json.bool_json mo)
                 (Xcli_json.bool_json mer) );
           ]
   | _ -> ());
  if stdout <> "" then fields := !fields @ [ ("stdout", Xcli_json.string_json stdout) ];
  if stderr <> "" then fields := !fields @ [ ("stderr", Xcli_json.string_json stderr) ];
  print_string (Xcli_json.render_object !fields);
  flush Stdlib.stdout

let main rest =
  let json = ref false in
  let file = ref None in
  let cc = ref (Xcli_env.cc_command ()) in
  let cflags = ref (Xcli_env.cflags ()) in
  let includes = ref [] in
  let prog_args = ref [] in
  let pipeline = ref "release" in
  let add_include v =
    if v = "" then fail_usage "option `-I` requires a non-empty directory";
    if not (is_dir v) then
      fail_usage
        (Printf.sprintf "include directory `%s` does not exist or is not a directory" v);
    if not (List.mem v !includes) then includes := !includes @ [ v ]
  in
  let rec parse = function
    | [] -> ()
    | "--" :: tl ->
        prog_args := tl
    | ("--help" | "-h") :: _ ->
        print_string Xcli_help.diffopt_help;
        exit 0
    | "--json" :: tl ->
        json := true;
        parse tl
    | "--cc" :: v :: tl ->
        cc := v;
        parse tl
    | "--cc" :: [] -> fail_usage "option `--cc` requires a value"
    | "--cflags" :: v :: tl ->
        cflags := v;
        parse tl
    | "--cflags" :: [] -> fail_usage "option `--cflags` requires a value"
    | "--pipeline" :: v :: tl ->
        pipeline := v;
        parse tl
    | "--pipeline" :: [] -> fail_usage "option `--pipeline` requires a value"
    | tok :: tl when String.length tok > 11 && String.sub tok 0 11 = "--pipeline=" ->
        pipeline := String.sub tok 11 (String.length tok - 11);
        parse tl
    | "-I" :: v :: tl ->
        add_include v;
        parse tl
    | "-I" :: [] -> fail_usage "option `-I` requires a value"
    | tok :: tl when String.length tok > 2 && String.sub tok 0 2 = "-I" ->
        add_include (String.sub tok 2 (String.length tok - 2));
        parse tl
    | tok :: _ when String.length tok > 0 && tok.[0] = '-' ->
        fail_usage (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> (
        match !file with
        | None ->
            file := Some tok;
            parse tl
        | Some _ -> fail_usage (Printf.sprintf "unexpected argument `%s`" tok))
  in
  parse rest;
  List.iter Stdlib_loader.add_search_dir !includes;
  let file =
    match !file with Some f -> f | None -> fail_usage "missing input file"
  in
  let src =
    try read_file file
    with Sys_error msg ->
      if !json then begin
        json_result ~ok:false ~file ~stage:"io" ~stderr:msg ();
        exit 2
      end else begin
        Printf.eprintf "x: %s\n" msg;
        exit 2
      end
  in
  let base =
    try
      let p = Filename.temp_file "xdiffopt" "" in
      Sys.remove p;
      Unix.mkdir p 0o755;
      p
    with Sys_error msg ->
      Printf.eprintf "x diff-opt: cannot create temporary directory: %s\n" msg;
      exit 2
  in
  let finish code =
    remove_tree base;
    exit code
  in
  let build_id = Xcache.build_id () in
  (match Xir_pipeline.resolve !pipeline with
   | Ok _ -> ()
   | Error msg -> fail_usage msg);
  let dbg =
    try build_variant ~work:base ~cc:!cc ~cflags:!cflags ~opt:"0" ~src ~build_id ~pipeline:"legacy"
    with
    | Ast.Error (pos, msg) ->
        report_error file src pos msg;
        if !json then begin
          json_result ~ok:false ~file ~stage:"frontend" ~stderr:msg ();
          finish 1
        end
        else finish 1
    | Failure msg ->
        Printf.eprintf "%s: error: %s\n" file msg;
        if !json then begin
          json_result ~ok:false ~file ~stage:"frontend" ~stderr:msg ();
          finish 1
        end
        else finish 1
  in
  let rel =
    match dbg with
    | Error (code, out, err) ->
        if !json then begin
          json_result ~ok:false ~file ~stage:"build" ~variant:"debug"
            ~compiler_exit_code:code ~build_debug:false ~build_release:false
            ~stdout:out ~stderr:err ();
          finish 1
        end
        else begin
          if out <> "" then print_string out;
          if err <> "" then print_string err;
          Printf.eprintf "x diff-opt: debug (-O0) build failed with status %d\n" code;
          finish 1
        end
    | Ok (exe, out, err) ->
        let _ = (out, err) in
        (try
           build_variant ~work:base ~cc:!cc ~cflags:!cflags ~opt:"3" ~src ~build_id ~pipeline:!pipeline
         with
         | Ast.Error (pos, msg) ->
             report_error file src pos msg;
             if !json then begin
               json_result ~ok:false ~file ~stage:"frontend" ~stderr:msg ();
               finish 1
             end
             else finish 1
         | Failure msg ->
             Printf.eprintf "%s: error: %s\n" file msg;
             if !json then begin
               json_result ~ok:false ~file ~stage:"frontend" ~stderr:msg ();
               finish 1
             end
             else finish 1)
  in
  let dbg_exe, rel_exe =
    match rel with
    | Error (code, out, err) ->
        if !json then begin
          json_result ~ok:false ~file ~stage:"build" ~variant:"release"
            ~compiler_exit_code:code ~build_debug:false ~build_release:false
            ~stdout:out ~stderr:err ();
          finish 1
        end
        else begin
          if out <> "" then print_string out;
          if err <> "" then print_string err;
          Printf.eprintf "x diff-opt: release (-O3) build failed with status %d\n" code;
          finish 1
        end
    | Ok (rel_exe, _, _) -> (
        match dbg with
        | Ok (dbg_exe, _, _) -> (dbg_exe, rel_exe)
        | Error _ -> assert false)
  in
  let run_dir name =
    let d = Filename.concat base name in
    Unix.mkdir d 0o755;
    d
  in
  let d_dir = run_dir "debug-run" and r_dir = run_dir "release-run" in
  let d_res =
    run_capture ~cwd:(Some d_dir) dbg_exe !prog_args
  in
  let r_res =
    run_capture ~cwd:(Some r_dir) rel_exe !prog_args
  in
  let dcode, dout, derr = d_res and rcode, rout, rerr = r_res in
  let m_exit = dcode = rcode in
  let m_out = dout = rout in
  let m_err = derr = rerr in
  let ok = m_exit && m_out && m_err in
  if !json then begin
    json_result ~ok ~file ~debug:d_res ~release:r_res
      ~matches:(m_exit, m_out, m_err) ();
    finish (if ok then 0 else 1)
  end
  else begin
    Printf.printf "diff-opt %s: %s\n" file (if ok then "MATCH" else "MISMATCH");
    Printf.printf "  exit_code: debug=%d release=%d %s\n" dcode rcode
      (if m_exit then "ok" else "DIFF");
    Printf.printf "  stdout: debug=%d bytes release=%d bytes %s\n"
      (String.length dout) (String.length rout)
      (if m_out then "ok" else "DIFF");
    Printf.printf "  stderr: debug=%d bytes release=%d bytes %s\n"
      (String.length derr) (String.length rerr)
      (if m_err then "ok" else "DIFF");
    finish (if ok then 0 else 1)
  end
