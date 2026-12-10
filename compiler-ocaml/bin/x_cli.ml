(** Thin CLI driver (XCA2 section 5.10.1): argument parsing, IO and exit
    codes only.  All compilation logic lives in [X_driver]'s session, so
    CLI, LSP-style embedding and tests share one query cache. *)

open X_base

let usage () : string =
  "x-ocaml (XCA2 reference implementation in OCaml)\n\
   \n\
   USAGE:\n\
   \  x run <file.x>                          interpret (FIR oracle)\n\
   \  x check <file.x> [--message-format=json]\n\
   \  x compile <file.x> [-o out] [--backend c|llvm|js|zig|x86]\n\
   \                [--emit kind] [--target triple] [--no-link] [--no-verify]\n\
   \  x precompile <file.x> [--format=json|text]\n\
   \  x iface <file.x> [--json] [-o out.xif]\n\
   \  x format <file.x>\n\
   \  x explain <CODE>\n\
   \  x version\n"

let fail_exit (msg : string) (code : int) : 'a =
  prerr_endline ("error: " ^ msg);
  exit code

let print_diags (s : X_driver.session) (diags : diagnostic list)
    (json : bool) : unit =
  if json then print_endline (diagnostics_to_json s.sources diags)
  else
    List.iter
      (fun d -> prerr_endline (render_diagnostic s.sources d))
      diags

let opt_value (args : string list) (flag : string) : string option =
  let rec go = function
    | [] -> None
    | x :: y :: _ when x = flag -> Some y
    | _ :: rest -> go rest
  in
  go args

let has_flag (args : string list) (flag : string) : bool =
  List.mem flag args

let positional (args : string list) : string option =
  let rec go = function
    | [] -> None
    | "--message-format" :: _ :: rest -> go rest
    | "--backend" :: _ :: rest -> go rest
    | "--target" :: _ :: rest -> go rest
    | "--emit" :: _ :: rest -> go rest
    | "--format" :: _ :: rest -> go rest
    | "-o" :: _ :: rest -> go rest
    | "--no-link" :: rest -> go rest
    | "--no-verify" :: rest -> go rest
    | "--json" :: rest -> go rest
    | x :: _ when String.length x > 0 && x.[0] = '-' -> None
    | x :: _ -> Some x
  in
  go args

let make_session (args : string list) ~(echo : bool) : X_driver.session =
  let target =
    match opt_value args "--target" with
    | Some triple -> X_abi.parse_triple triple
    | None -> X_abi.host_target ()
  in
  let config : X_driver.config =
    { target; echo_output = echo;
      verify_ir = not (has_flag args "--no-verify") }
  in
  X_driver.create_session config

let with_file (args : string list) ~(echo : bool)
    (f : X_driver.session -> int -> string -> unit) : unit =
  match positional args with
  | None -> fail_exit (usage ()) 2
  | Some path ->
      let session = make_session args ~echo in
      (match X_driver.set_source_file session 0 path with
       | exception X_driver.Driver_error msg ->
           fail_exit msg 1
       | _ -> f session 0 path)

let command_run (args : string list) : unit =
  with_file args ~echo:true (fun session file _ ->
      let result = X_driver.check session file in
      print_diags session result.diagnostics false;
      if result.has_errors then exit 1;
      let run = X_driver.run_interpreted session file in
      (match run.error with
       | Some e ->
           prerr_endline ("runtime error: " ^ e);
           exit 1
       | None -> ());
      let code =
        match run.result with
        | X_interpreter.V_int i -> i land 0xff
        | _ -> 0
      in
      exit code)

let command_check (args : string list) : unit =
  with_file args ~echo:false (fun session file _ ->
      let json =
        match opt_value args "--message-format" with
        | Some "json" -> true
        | _ -> false
      in
      let result = X_driver.check session file in
      print_diags session result.diagnostics json;
      exit (if result.has_errors then 1 else 0))

let command_compile (args : string list) : unit =
  with_file args ~echo:false (fun session file path ->
      let backend =
        match opt_value args "--backend" with Some b -> b | None -> "c"
      in
      (match opt_value args "--emit" with
       | Some kind_str -> (
           match X_driver.emit_kind_of_string kind_str with
           | None ->
               fail_exit
                 (Printf.sprintf "unknown emit kind '%s'" kind_str) 2
           | Some kind -> (
               match X_driver.emit session file kind with
               | Ok text -> print_string text
               | Error e -> fail_exit e 1))
       | None -> (
           let output =
             match opt_value args "-o" with
             | Some o -> o
             | None ->
                 let base =
                   match String.split_on_char '.' path with
                   | [] -> "a.out"
                   | parts ->
                       String.concat "."
                         (List.rev
                            (match List.rev parts with
                             | _ :: rest -> List.rev rest
                             | [] -> []))
                 in
                 if base = "" then "a.out" else base
           in
           let link = not (has_flag args "--no-link") in
           match
             X_driver.compile_to_file session file backend output ~link
           with
           | Ok artifact ->
               prerr_endline
                 (Printf.sprintf "wrote %s (%s)" artifact.path artifact.kind)
           | Error e -> fail_exit e 1)))

let command_precompile (args : string list) : unit =
  with_file args ~echo:false (fun session file _ ->
      let format =
        match opt_value args "--format" with Some f -> f | None -> "text"
      in
      let check = X_driver.check session file in
      print_diags session check.diagnostics false;
      if check.has_errors then exit 1;
      if format = "json" then begin
        let iface = X_semantic.iface_of_fir "app" check.fir in
        print_endline (X_semantic.iface_to_json iface)
      end else
        print_endline (X_semantic.fir_program_to_string check.fir))

let command_iface (args : string list) : unit =
  with_file args ~echo:false (fun session file _ ->
      let check = X_driver.check session file in
      if check.has_errors then (
        print_diags session check.diagnostics false;
        exit 1);
      let iface = X_semantic.iface_of_fir "app" check.fir in
      (match opt_value args "-o" with
       | Some path ->
           let bytes = X_semantic.encode_iface iface in
           let oc = open_out_bin path in
           output_bytes oc bytes;
           close_out oc;
           prerr_endline ("wrote " ^ path)
       | None ->
           if has_flag args "--json" then
             print_endline (X_semantic.iface_to_json iface)
           else
             print_endline
               (Printf.sprintf "%s v%d crate=%s items=%d hash=%s"
                  iface.iface_magic iface.iface_format_version
                  iface.iface_crate_name
                  (List.length iface.iface_items)
                  iface.iface_content_hash)))

let command_format (args : string list) : unit =
  with_file args ~echo:false (fun session file _ ->
      let result = X_driver.check session file in
      if result.has_errors then (
        print_diags session result.diagnostics false;
        exit 1);
      print_string (X_syntax.format_program result.cst.items))

let () =
  let argv = Array.to_list Sys.argv in
  match argv with
  | _ :: "run" :: rest -> command_run rest
  | _ :: "check" :: rest -> command_check rest
  | _ :: "compile" :: rest -> command_compile rest
  | _ :: "precompile" :: rest -> command_precompile rest
  | _ :: "iface" :: rest -> command_iface rest
  | _ :: "format" :: rest -> command_format rest
  | _ :: "explain" :: code :: _ ->
      print_endline (X_driver.explain_diagnostic code)
  | _ :: ("version" | "--version" | "-V") :: _ ->
      print_endline "x-ocaml 0.1.0 (XCA2 OCaml reference implementation)"
  | _ :: ("help" | "--help" | "-h") :: _ -> print_string (usage ())
  | _ ->
      prerr_string (usage ());
      exit 2
