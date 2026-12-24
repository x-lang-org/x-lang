(* `x profile`: compile an X source file and run it once, reporting a
   wall-clock timing breakdown of the compile pipeline and the program run.

   This is a compile/run phase timing breakdown, not a sampling CPU profiler
   and it does not produce pprof or other CPU profile files. *)

let is_option tok = String.length tok > 0 && tok.[0] = '-'

let fail_usage msg =
  Printf.eprintf "x profile: %s\n%s\n" msg (Xcli_help.for_command "profile");
  exit 2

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

let json_failure ~file ~error =
  Xcli_json.render_object
    [ ("ok", Xcli_json.bool_json false);
      ("file", Xcli_json.string_json file);
      ("error", Xcli_json.string_json error) ]

type options = {
  o_file : string;
  o_cc : string;
  o_cflags : string;
  o_opt : string;
  o_debug : bool;
  o_json : bool;
}

let validate_opt_level v =
  match v with
  | "0" | "1" | "2" | "3" | "s" -> v
  | _ ->
      fail_usage
        (Printf.sprintf
           "invalid optimization level `%s` (expected 0, 1, 2, 3, or s)" v)

let parse_rest args =
  let file = ref None in
  let cc = ref (Xcli_env.cc_command ()) in
  let cflags = ref (Xcli_env.cflags ()) in
  let opt = ref "3" in
  let debug = ref false in
  let json = ref false in
  let rec loop = function
    | [] -> ()
    | ("-h" | "--help") :: _ ->
        print_string (Xcli_help.for_command "profile");
        exit 0
    | "--" :: [] -> ()
    | "--" :: tok :: _ ->
        fail_usage (Printf.sprintf "unexpected argument `%s`" tok)
    | "--cc" :: [] -> fail_usage "option `--cc` requires a value"
    | "--cc" :: v :: tl ->
        cc := v;
        loop tl
    | "--cflags" :: [] -> fail_usage "option `--cflags` requires a value"
    | "--cflags" :: v :: tl ->
        cflags := v;
        loop tl
    | ("-O" | "--opt") :: [] ->
        fail_usage "option `-O`/`--opt` requires a value"
    | "-O" :: v :: tl ->
        opt := validate_opt_level v;
        loop tl
    | "--opt" :: v :: tl ->
        opt := validate_opt_level v;
        loop tl
    | tok :: tl
      when Xcli_util.has_prefix ~prefix:"-O" tok && String.length tok > 2 -> (
        match Xcli_util.strip_prefix ~prefix:"-O" tok with
        | Some v ->
            opt := validate_opt_level v;
            loop tl
        | None -> loop tl)
    | tok :: tl when Xcli_util.has_prefix ~prefix:"--opt=" tok -> (
        match Xcli_util.strip_prefix ~prefix:"--opt=" tok with
        | Some v ->
            opt := validate_opt_level v;
            loop tl
        | None -> loop tl)
    | ("-g" | "--debug") :: tl ->
        debug := true;
        loop tl
    | "--release" :: tl ->
        opt := "3";
        loop tl
    | "--json" :: tl ->
        json := true;
        loop tl
    | tok :: _ when is_option tok ->
        fail_usage (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> (
        match !file with
        | None ->
            file := Some tok;
            loop tl
        | Some _ -> fail_usage (Printf.sprintf "unexpected argument `%s`" tok))
  in
  loop args;
  let o_file =
    match !file with Some f -> f | None -> fail_usage "missing input file"
  in
  {
    o_file;
    o_cc = !cc;
    o_cflags = !cflags;
    o_opt = !opt;
    o_debug = !debug;
    o_json = !json;
  }

let read_input ~file =
  try Xcli_util.read_file file
  with Sys_error msg ->
    Printf.eprintf "x profile: %s\n" msg;
    flush stderr;
    exit 2

exception Halt of int

let tenths_of_seconds seconds =
  max 0 (int_of_float (floor ((seconds *. 10000.0) +. 0.5)))

let main ~verbose args =
  let opts = parse_rest args in
  let file = opts.o_file in
  let json = opts.o_json in
  let src = read_input ~file in
  let tmp =
    try Xcli_util.make_temp_dir "xprofile"
    with Unix.Unix_error (e, _, _) ->
      Printf.eprintf "x profile: cannot create temporary directory: %s\n"
        (Unix.error_message e);
      flush stderr;
      exit 2
  in
  Fun.protect
    ~finally:(fun () -> Xcli_util.remove_tree_quiet tmp)
    (fun () ->
       let halt code = raise (Halt code) in
       let json_fail ~code error =
         print_string (json_failure ~file ~error);
         flush stdout;
         halt code
       in
       let fail_runtime ~code msg =
         if json then json_fail ~code msg
         else begin
           Printf.eprintf "error: %s\n" msg;
           flush stderr;
           halt code
         end
       in
       let fail_compile msg detail =
         if json then
           json_fail ~code:1
             (if detail = "" then msg else msg ^ ": " ^ detail)
         else begin
           if detail <> "" then Printf.eprintf "%s\n" detail;
           Printf.eprintf "x profile: %s\n" msg;
           flush stderr;
           halt 1
         end
       in
       try
         let t0 = Unix.gettimeofday () in
         let xir =
           try Driver.lower_source src
           with
           | Ast.Error (pos, msg) ->
               if json then json_fail ~code:1 msg
               else begin
                 report_error file src pos msg;
                 flush stderr;
                 halt 1
               end
           | Failure msg ->
               if json then json_fail ~code:1 msg
               else begin
                 Printf.eprintf "%s: error: %s\n" file msg;
                 flush stderr;
                 halt 1
               end
           | Sys_error msg ->
               if json then json_fail ~code:2 msg
               else begin
                 Printf.eprintf "x profile: %s\n" msg;
                 flush stderr;
                 halt 2
               end
         in
         let t1 = Unix.gettimeofday () in
         let lower_t = tenths_of_seconds (t1 -. t0) in
         let t0 = Unix.gettimeofday () in
         let c =
           try Codegen.emit_program xir
           with
           | Ast.Error (pos, msg) ->
               if json then json_fail ~code:1 msg
               else begin
                 report_error file src pos msg;
                 flush stderr;
                 halt 1
               end
           | Failure msg ->
               if json then json_fail ~code:1 msg
               else begin
                 Printf.eprintf "%s: error: %s\n" file msg;
                 flush stderr;
                 halt 1
               end
           | Sys_error msg ->
               if json then json_fail ~code:2 msg
               else begin
                 Printf.eprintf "x profile: %s\n" msg;
                 flush stderr;
                 halt 2
               end
         in
         let t1 = Unix.gettimeofday () in
         let codegen_t = tenths_of_seconds (t1 -. t0) in
         let c_file = Filename.concat tmp "profile.c" in
         let exe_name = if Sys.win32 then "profile.exe" else "profile" in
         let exe = Filename.concat tmp exe_name in
         Xcli_util.write_file c_file c;
         let prog, cc_args =
           Xcli_env.compile_argv ~mode:Xcli_env.Link ~cc:opts.o_cc
             ~cflags:opts.o_cflags ~opt_level:opts.o_opt ~debug:opts.o_debug
             ~target:None ~c_compile_args:[] ~c_link_args:[] ~c_file
             ~out_file:exe
         in
         let t0 = Unix.gettimeofday () in
         let cc_res =
           try Ok (Xcli_util.run_capture ~timeout:300.0 prog cc_args)
           with Unix.Unix_error (e, _, _) ->
             Error
               (Printf.sprintf "cannot invoke C compiler `%s`: %s" prog
                  (Unix.error_message e))
         in
         let t1 = Unix.gettimeofday () in
         let cc_t = tenths_of_seconds (t1 -. t0) in
         (match cc_res with
          | Error msg ->
              if json then json_fail ~code:1 msg
              else begin
                Printf.eprintf "x profile: %s\n" msg;
                flush stderr;
                halt 1
              end
          | Ok r ->
              if r.Xcli_util.timed_out then
                fail_compile "C compiler timed out" ""
              else if r.exit_code <> 0 then begin
                let detail =
                  let err = String.trim r.stderr in
                  let out = String.trim r.stdout in
                  if err <> "" then err else out
                in
                fail_compile
                  (Printf.sprintf "C compiler exited with status %d"
                     r.exit_code)
                  detail
              end else if verbose && not json then begin
                if r.stdout <> "" then begin
                  output_string stdout r.stdout;
                  flush stdout
                end;
                if r.stderr <> "" then begin
                  output_string stderr r.stderr;
                  flush stderr
                end
              end);
         let t0 = Unix.gettimeofday () in
         let run_res =
           try Ok (Xcli_util.run_capture ~timeout:120.0 exe [])
           with Unix.Unix_error (e, _, _) ->
             Error
               (Printf.sprintf "cannot execute program `%s`: %s" exe
                  (Unix.error_message e))
         in
         let t1 = Unix.gettimeofday () in
         let run_t = tenths_of_seconds (t1 -. t0) in
         let rr =
           match run_res with
           | Error msg ->
               if json then json_fail ~code:1 msg
               else begin
                 Printf.eprintf "x profile: %s\n" msg;
                 flush stderr;
                 halt 1
               end
           | Ok r ->
               if r.Xcli_util.timed_out then
                 fail_runtime ~code:1 "timed out after 120s"
               else if r.exit_code <> 0 then
                 fail_runtime ~code:r.exit_code
                   (Printf.sprintf "program exited with status %d"
                      r.exit_code)
               else r
         in
         if verbose && not json then begin
           if rr.stdout <> "" then begin
             output_string stdout rr.stdout;
             flush stdout
           end;
           if rr.stderr <> "" then begin
             output_string stderr rr.stderr;
             flush stderr
           end
         end;
         let total_t = lower_t + codegen_t + cc_t + run_t in
         let num t = float_of_int t /. 10.0 in
         if json then begin
           print_string
             (Xcli_json.render_object
                [ ("ok", Xcli_json.bool_json true);
                  ("file", Xcli_json.string_json file);
                  ("lower_ms", Xcli_json.float_json (num lower_t));
                  ("codegen_ms", Xcli_json.float_json (num codegen_t));
                  ("cc_ms", Xcli_json.float_json (num cc_t));
                  ("run_ms", Xcli_json.float_json (num run_t));
                  ("total_ms", Xcli_json.float_json (num total_t)) ]);
           flush stdout
         end else begin
           Printf.printf "lower: %sms\n" (Xcli_json.float_json (num lower_t));
           Printf.printf "codegen: %sms\n"
             (Xcli_json.float_json (num codegen_t));
           Printf.printf "cc: %sms\n" (Xcli_json.float_json (num cc_t));
           Printf.printf "run: %sms\n" (Xcli_json.float_json (num run_t));
           Printf.printf "total: %sms\n" (Xcli_json.float_json (num total_t));
           flush stdout
         end;
         0
       with
       | Halt code -> code
       | Sys_error msg ->
           Printf.eprintf "x profile: %s\n" msg;
           flush stderr;
           2
       | Unix.Unix_error (e, _, _) ->
           Printf.eprintf "x profile: %s\n" (Unix.error_message e);
           flush stderr;
           2)
