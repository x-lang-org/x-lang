(* `x bench`: compile an X source file once and time repeated runs of the
   produced executable.

   This is a whole-program wall-clock timing tool for a single X program, not
   a benchmark-function framework.  The program is compiled through the same
   frontend pipeline and C compiler settings as `x run` into a temporary
   directory, run with no arguments, and its stdout/stderr are captured and
   discarded.  Each timed run is measured with wall-clock time; warmup runs
   are executed untimed first. *)

let is_option tok = String.length tok > 0 && tok.[0] = '-'

let fail_usage msg =
  Printf.eprintf "x bench: %s\n%s\n" msg (Xcli_help.for_command "bench");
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
  o_count : int;
  o_warmup : int;
  o_timeout : float;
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

let parse_count v =
  match int_of_string_opt v with
  | Some n when n >= 1 -> n
  | _ ->
      fail_usage
        (Printf.sprintf "invalid count `%s` (expected a positive integer)" v)

let parse_warmup v =
  match int_of_string_opt v with
  | Some n when n >= 0 -> n
  | _ ->
      fail_usage
        (Printf.sprintf
           "invalid warmup count `%s` (expected a non-negative integer)" v)

let parse_timeout v =
  match float_of_string_opt v with
  | Some f
    when f > 0.0
         && (classify_float f = FP_normal || classify_float f = FP_subnormal)
    -> f
  | _ ->
      fail_usage
        (Printf.sprintf
           "invalid timeout `%s` (expected a positive number of seconds)" v)

let parse_rest args =
  let file = ref None in
  let count = ref 5 in
  let warmup = ref 0 in
  let timeout_s = ref 60.0 in
  let cc = ref (Xcli_env.cc_command ()) in
  let cflags = ref (Xcli_env.cflags ()) in
  let opt = ref "3" in
  let debug = ref false in
  let json = ref false in
  let rec loop = function
    | [] -> ()
    | ("-h" | "--help") :: _ ->
        print_string (Xcli_help.for_command "bench");
        exit 0
    | "--" :: [] -> ()
    | "--" :: tok :: _ ->
        fail_usage (Printf.sprintf "unexpected argument `%s`" tok)
    | ("-n" | "--count") :: [] ->
        fail_usage "option `-n`/`--count` requires a value"
    | ("-n" | "--count") :: v :: tl ->
        count := parse_count v;
        loop tl
    | tok :: tl when Xcli_util.has_prefix ~prefix:"--count=" tok -> (
        match Xcli_util.strip_prefix ~prefix:"--count=" tok with
        | Some v ->
            count := parse_count v;
            loop tl
        | None -> loop tl)
    | "--warmup" :: [] -> fail_usage "option `--warmup` requires a value"
    | "--warmup" :: v :: tl ->
        warmup := parse_warmup v;
        loop tl
    | tok :: tl when Xcli_util.has_prefix ~prefix:"--warmup=" tok -> (
        match Xcli_util.strip_prefix ~prefix:"--warmup=" tok with
        | Some v ->
            warmup := parse_warmup v;
            loop tl
        | None -> loop tl)
    | ("-timeout" | "--timeout") :: [] ->
        fail_usage "option `-timeout` requires a value"
    | ("-timeout" | "--timeout") :: v :: tl ->
        timeout_s := parse_timeout v;
        loop tl
    | tok :: tl
      when Xcli_util.has_prefix ~prefix:"-timeout=" tok
           || Xcli_util.has_prefix ~prefix:"--timeout=" tok -> (
        let v =
          if Xcli_util.has_prefix ~prefix:"-timeout=" tok then
            Option.value ~default:""
              (Xcli_util.strip_prefix ~prefix:"-timeout=" tok)
          else
            Option.value ~default:""
              (Xcli_util.strip_prefix ~prefix:"--timeout=" tok)
        in
        timeout_s := parse_timeout v;
        loop tl)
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
    o_count = !count;
    o_warmup = !warmup;
    o_timeout = !timeout_s;
    o_cc = !cc;
    o_cflags = !cflags;
    o_opt = !opt;
    o_debug = !debug;
    o_json = !json;
  }

let read_input ~file =
  try Xcli_util.read_file file
  with Sys_error msg ->
    Printf.eprintf "x bench: %s\n" msg;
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
    try Xcli_util.make_temp_dir "xbench"
    with Unix.Unix_error (e, _, _) ->
      Printf.eprintf "x bench: cannot create temporary directory: %s\n"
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
           Printf.eprintf "x bench: %s\n" msg;
           flush stderr;
           halt 1
         end
       in
       try
         let c_file = Filename.concat tmp "bench.c" in
         let exe_name = if Sys.win32 then "bench.exe" else "bench" in
         let exe = Filename.concat tmp exe_name in
         let c =
           try Driver.compile_to_c src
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
                 Printf.eprintf "x bench: %s\n" msg;
                 flush stderr;
                 halt 2
               end
         in
         Xcli_util.write_file c_file c;
         let prog, cc_args =
           Xcli_env.compile_argv ~mode:Xcli_env.Link ~cc:opts.o_cc
             ~cflags:opts.o_cflags ~opt_level:opts.o_opt ~debug:opts.o_debug
             ~target:None ~c_compile_args:[] ~c_link_args:[] ~c_file
             ~out_file:exe
         in
         let cc_res =
           try Ok (Xcli_util.run_capture ~timeout:300.0 prog cc_args)
           with Unix.Unix_error (e, _, _) ->
             Error
               (Printf.sprintf "cannot invoke C compiler `%s`: %s" prog
                  (Unix.error_message e))
         in
         (match cc_res with
          | Error msg ->
              if json then json_fail ~code:1 msg
              else begin
                Printf.eprintf "x bench: %s\n" msg;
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
              end);
         let run_once () =
           let t0 = Unix.gettimeofday () in
           let r =
             try Xcli_util.run_capture ~timeout:opts.o_timeout exe []
             with Unix.Unix_error (e, _, _) ->
               let msg =
                 Printf.sprintf "cannot execute program `%s`: %s" exe
                   (Unix.error_message e)
               in
               if json then json_fail ~code:1 msg
               else begin
                 Printf.eprintf "x bench: %s\n" msg;
                 flush stderr;
                 halt 1
               end
           in
           let t1 = Unix.gettimeofday () in
           (r, t0, t1)
         in
         let check_run r =
           if r.Xcli_util.timed_out then
             fail_runtime ~code:1
               (Printf.sprintf "timed out after %gs" opts.o_timeout)
           else if r.exit_code <> 0 then
             fail_runtime ~code:r.exit_code
               (Printf.sprintf "program exited with status %d" r.exit_code)
         in
         for _ = 1 to opts.o_warmup do
           let r, _, _ = run_once () in
           check_run r
         done;
         let durations_tenths = ref [] in
         for _ = 1 to opts.o_count do
           let r, t0, t1 = run_once () in
           check_run r;
           durations_tenths := tenths_of_seconds (t1 -. t0) :: !durations_tenths
         done;
         let values =
           List.rev !durations_tenths
           |> List.map (fun t -> float_of_int t /. 10.0)
         in
         let sorted = List.sort Float.compare values in
         let n = List.length sorted in
         let min_v = List.hd sorted in
         let mean_v = List.fold_left ( +. ) 0.0 sorted /. float_of_int n in
         let median_v =
           if n mod 2 = 1 then List.nth sorted (n / 2)
           else
             (List.nth sorted ((n / 2) - 1) +. List.nth sorted (n / 2)) /. 2.0
         in
         if json then begin
           print_string
             (Xcli_json.render_object
                [ ("ok", Xcli_json.bool_json true);
                  ("file", Xcli_json.string_json file);
                  ("runs", Xcli_json.int_json opts.o_count);
                  ( "durations_ms",
                    Xcli_json.array_json
                      (List.map Xcli_json.float_json values) );
                  ("min_ms", Xcli_json.float_json min_v);
                  ("mean_ms", Xcli_json.float_json mean_v);
                  ("median_ms", Xcli_json.float_json median_v) ]);
           flush stdout
         end else begin
           Printf.printf "bench %s n=%d min=%sms mean=%sms median=%sms\n" file
             opts.o_count (Xcli_json.float_json min_v)
             (Xcli_json.float_json mean_v) (Xcli_json.float_json median_v);
           if verbose then
             List.iteri
               (fun i v ->
                  Printf.printf "run %d: %sms\n" (i + 1)
                    (Xcli_json.float_json v))
               values;
           flush stdout
         end;
         0
       with
       | Halt code -> code
       | Sys_error msg ->
           Printf.eprintf "x bench: %s\n" msg;
           flush stderr;
           2
       | Unix.Unix_error (e, _, _) ->
           Printf.eprintf "x bench: %s\n" (Unix.error_message e);
           flush stderr;
           2)
