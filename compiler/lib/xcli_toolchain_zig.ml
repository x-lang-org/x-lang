(* Pure OCaml Zig toolchain driver: `x zig <command>` (mirrors
   compiler/stage1/src/stage1_toolchain_zig.x).

   All commands (init/targets/env/zen/version/build/build-exe/build-lib/
   build-obj/test/test-obj/run/fmt/cc/ar/objdump/objcopy/ranlib/ast-check/
   translate-c) are implemented by the pure-X internal Zig engine in
   xcli_toolchain_pure.ml; no host `zig` process is invoked. *)

open Xcli_toolchain_util
open Xcli_toolchain_obj

let cmd = "zig"


let zig_fail msg = fail_usage ~cmd:"zig" msg

(* ---- pure-X internal Zig engine (no external zig process) ---------------- *)

let zig_find_sub text sub start =
  let n = String.length text and m = String.length sub in
  let rec go i =
    if i + m > n then None
    else if String.sub text i m = sub then Some i
    else go (i + 1)
  in
  go start

let zig_extract_quoted text needle =
  match zig_find_sub text needle 0 with
  | None -> None
  | Some i ->
      let after = i + String.length needle in
      let start =
        if String.length needle > 0 && needle.[String.length needle - 1] = '"' then after
        else match zig_find_sub text "\"" after with Some q -> q + 1 | None -> after
      in
      (match zig_find_sub text "\"" start with
       | Some e -> Some (String.sub text start (e - start))
       | None -> None)

let zig_build_info () =
  let text = try read_file "build.zig" with Sys_error _ -> "" in
  let name =
    match zig_extract_quoted text ".name = \"" with
    | Some n when n <> "" -> n
    | _ -> basename (Sys.getcwd ())
  in
  let root =
    match zig_extract_quoted text ".root_source_file = b.path(\"" with
    | Some p -> p
    | None -> (
        match zig_extract_quoted text "root_source_file" with
        | Some p -> p
        | None -> "src/main.zig")
  in
  (name, root)

let zig_read_file path =
  try Ok (read_file path) with Sys_error msg -> Error (Printf.sprintf "%s: %s" path msg)

let zig_parse_files files =
  let rec loop acc = function
    | [] -> Ok (List.rev acc)
    | f :: rest -> (
        match zig_read_file f with
        | Error e -> Error e
        | Ok src -> (
            try loop (Xcli_toolchain_pure.parse_dialect Xcli_toolchain_pure.DZig src :: acc) rest
            with Xcli_toolchain_pure.Pure_error msg -> Error (Printf.sprintf "%s: %s" f msg)))
  in
  loop [] files

let zig_emit_program files =
  match zig_parse_files files with
  | Error e -> Error e
  | Ok ps ->
      let merged = Xcli_toolchain_pure.merge_parsed ps in
      (try
         let full, body, used = Xcli_toolchain_pure.build_source Xcli_toolchain_pure.DZig merged in
         Ok (merged, full, body, used)
       with Xcli_toolchain_pure.Pure_error e -> Error e)

let zig_has_main (p : Xcli_toolchain_pure.parsed) =
  List.exists
    (fun (f : Xcli_toolchain_pure.func_def) -> f.fd_name = "main" && not f.fd_is_proto)
    p.p_fns

let zig_emit_asm_from_full full out_path =
  let tmp = Filename.temp_file "x_zig_asm_" (if Sys.win32 then ".obj" else ".o") in
  let result =
    match Xcli_toolchain_pure.compile_x_to_object ~full_src:full ~body_src:full ~elf:false tmp with
    | Error e -> Error e
    | Ok () -> (
        try
          let data = read_file tmp in
          let text =
            match detect_format data with
            | Coff -> (
                match parse_coff data with
                | Some co -> (
                    match List.find_opt (fun sec -> sec.cs_name = ".text") co.co_sections with
                    | Some sec when sec.cs_rawptr + sec.cs_rawsize <= String.length data ->
                        String.sub data sec.cs_rawptr sec.cs_rawsize
                    | _ -> "")
                | None -> "")
            | Elf64 -> (
                match parse_elf data with
                | Some eo -> (
                    match List.find_opt (fun sec -> sec.es_name = ".text") eo.eo_sections with
                    | Some sec when sec.es_offset + sec.es_size <= String.length data ->
                        String.sub data sec.es_offset sec.es_size
                    | _ -> "")
                | None -> "")
            | Unknown -> ""
          in
          let b = Buffer.create 512 in
          Buffer.add_string b "\t.text\n";
          let insns = disassemble_x64 ~base_addr:0 text in
          List.iter
            (fun (off, hex, txt) ->
               Buffer.add_string b (Printf.sprintf "\t%-24s # %x: %s\n" txt off hex))
            insns;
          (try write_file out_path (Buffer.contents b); Ok () with Sys_error msg -> Error msg)
        with Sys_error msg -> Error msg)
  in
  (try Sys.remove tmp with _ -> ());
  result

type zig_compile_args = {
  zca_inputs : string list;
  zca_out : string option;
  zca_name : string option;
  zca_target : string;
  zca_asm : string option;
}

let zig_parse_compile_args ~mode args =
  let inputs = ref [] in
  let out = ref None in
  let name = ref None in
  let target = ref "" in
  let asm = ref None in
  let value_flags =
    [ "-isystem"; "-L"; "-I"; "-mcpu"; "-x"; "--color"; "-femit-llvm-ir"; "-femit-llvm-bc";
      "-femit-h"; "-femit-implib"; "-fsoname"; "-rpath"; "-dynamic-linker"; "-mcpu"; "--name" ]
  in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> exit 0
    | "-femit-bin" :: v :: tl -> out := Some v; parse tl
    | "-femit-bin" :: [] -> zig_fail "option `-femit-bin` requires a value"
    | tok :: tl when starts_with ~prefix:"-femit-bin=" tok ->
        out := Some (String.sub tok 11 (String.length tok - 11)); parse tl
    | "--name" :: v :: tl -> name := Some v; parse tl
    | "--name" :: [] -> zig_fail "option `--name` requires a value"
    | tok :: tl when starts_with ~prefix:"--name=" tok ->
        name := Some (String.sub tok 7 (String.length tok - 7)); parse tl
    | "-femit-asm" :: v :: tl -> asm := Some v; parse tl
    | tok :: tl when starts_with ~prefix:"-femit-asm=" tok ->
        asm := Some (String.sub tok 11 (String.length tok - 11)); parse tl
    | "-target" :: v :: tl | "--target" :: v :: tl -> target := v; parse tl
    | tok :: tl when starts_with ~prefix:"-target=" tok -> target := String.sub tok 8 (String.length tok - 8); parse tl
    | tok :: tl when starts_with ~prefix:"-O" tok -> parse tl
    | tok :: tl when starts_with ~prefix:"-l" tok && String.length tok > 2 -> parse tl
    | ("-lc" | "--verbose-cc" | "--verbose-link" | "-fstrip" | "-fPIC" | "-fPIE"
      | "-fdata-sections" | "-ffunction-sections" | "-fno-omit-frame-pointer"
      | "-fstack-protector" | "-fno-builtin" | "-fno-stack-check" | "-fno-valgrind"
      | "--test-no-exec" | "-fno-emit-bin" | "-femit-bin-disable") :: tl -> parse tl
    | tok :: [] when List.mem tok value_flags -> zig_fail (Printf.sprintf "option `%s` requires a value" tok)
    | tok :: _ :: tl when List.mem tok value_flags -> parse tl
    | tok :: tl when starts_with ~prefix:"-" tok ->
        if List.exists (fun p -> starts_with ~prefix:(p ^ "=") tok) value_flags then parse tl
        else zig_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> inputs := !inputs @ [ tok ]; parse tl
  in
  parse args;
  ignore mode;
  { zca_inputs = !inputs; zca_out = !out; zca_name = !name; zca_target = !target; zca_asm = !asm }

let zig_default_out args ext =
  match args.zca_out with
  | Some p -> p
  | None ->
      let base =
        match args.zca_name with
        | Some n -> n
        | None -> (
            match args.zca_inputs with
            | f :: _ -> Filename.remove_extension (Filename.basename f)
            | [] -> "main")
      in
      base ^ ext

let zig_compile_exe_cmd args =
  if args.zca_inputs = [] then zig_fail "missing input file";
  match zig_emit_program args.zca_inputs with
  | Error e -> Printf.eprintf "x zig: %s\n" e; exit 1
  | Ok (parsed, full, _body, _used) ->
      if not (zig_has_main parsed) then begin
        Printf.eprintf "x zig: no main function in source file\n";
        exit 1
      end;
      let out = zig_default_out args (if Sys.win32 then ".exe" else "") in
      (match Xcli_toolchain_pure.compile_x_to_exe full out with
       | Error e -> Printf.eprintf "x zig: %s\n" e; exit 1
       | Ok () -> ());
      (match args.zca_asm with
       | Some p -> (match zig_emit_asm_from_full full p with Error e -> Printf.eprintf "x zig: %s\n" e; exit 1 | Ok () -> ())
       | None -> ());
      exit 0

let zig_compile_object_cmd args ~elf default_ext =
  if args.zca_inputs = [] then zig_fail "missing input file";
  match zig_emit_program args.zca_inputs with
  | Error e -> Printf.eprintf "x zig: %s\n" e; exit 1
  | Ok (_parsed, full, body, _used) ->
      let out = zig_default_out args default_ext in
      (match Xcli_toolchain_pure.compile_x_to_object ~full_src:full ~body_src:body ~elf out with
       | Error e -> Printf.eprintf "x zig: %s\n" e; exit 1
       | Ok () -> exit 0)

let zig_compile_lib_cmd args =
  if args.zca_inputs = [] then zig_fail "missing input file";
  match zig_emit_program args.zca_inputs with
  | Error e -> Printf.eprintf "x zig: %s\n" e; exit 1
  | Ok (_parsed, full, body, _used) ->
      let obj_name =
        match args.zca_name with
        | Some n -> n
        | None -> Filename.remove_extension (Filename.basename (List.hd args.zca_inputs))
      in
      let default_ext = if Sys.win32 then ".lib" else ".a" in
      let out =
        match args.zca_out with
        | Some p -> p
        | None -> (if Sys.win32 then obj_name ^ ".lib" else "lib" ^ obj_name ^ ".a")
      in
      ignore default_ext;
      let tmp = Filename.temp_file "x_zig_lib_" (if Sys.win32 then ".obj" else ".o") in
      let res =
        match Xcli_toolchain_pure.compile_x_to_object ~full_src:full ~body_src:body ~elf:false tmp with
        | Error e -> Error e
        | Ok () -> (
            try
              let obj = read_file tmp in
              let member =
                { am_name = obj_name ^ (if Sys.win32 then ".obj" else ".o"); am_data = obj;
                  am_mtime = 0; am_mode = 0o644; am_uid = 0; am_gid = 0 }
              in
              let archive = build_archive ~deterministic:true ~with_index:true [ member ] in
              write_file out archive;
              Ok ()
            with Sys_error msg -> Error msg)
      in
      (try Sys.remove tmp with _ -> ());
      (match res with Error e -> Printf.eprintf "x zig: %s\n" e; exit 1 | Ok () -> exit 0)

let zig_test_harness_source files =
  match zig_parse_files files with
  | Error e -> Error e
  | Ok ps ->
      let merged = Xcli_toolchain_pure.merge_parsed ps in
      let funcs = merged.p_fns in
      let tests = merged.p_tests in
      (try
         let full, _body, _used =
           Xcli_toolchain_pure.harness_source ~dialect:Xcli_toolchain_pure.DZig ~funcs ~tests
             ~harness_body:(fun em entries -> Xcli_toolchain_pure.zig_test_harness_body em entries)
             ~harness_prefix:"__x_tc_zigtest"
         in
         Ok full
       with Xcli_toolchain_pure.Pure_error e -> Error e)

let zig_run_tests args =
  if args.zca_inputs = [] then zig_fail "missing input file";
  match zig_test_harness_source args.zca_inputs with
  | Error e -> Printf.eprintf "x zig: %s\n" e; exit 1
  | Ok full ->
      let exe = Xcli_toolchain_pure.temp_exe_path "x_zig_test_" in
      (match Xcli_toolchain_pure.compile_x_to_exe full exe with
       | Error e -> Printf.eprintf "x zig: %s\n" e; (try Sys.remove exe with _ -> ()); exit 1
       | Ok () -> ());
      let code = Xcli_toolchain_pure.run_program exe [] in
      (try Sys.remove exe with _ -> ());
      exit code

let zig_test_obj_cmd args =
  if args.zca_inputs = [] then zig_fail "missing input file";
  match zig_test_harness_source args.zca_inputs with
  | Error e -> Printf.eprintf "x zig: %s\n" e; exit 1
  | Ok full ->
      let out = zig_default_out args (if Sys.win32 then ".obj" else ".o") in
      (match Xcli_toolchain_pure.compile_x_to_object ~full_src:full ~body_src:full ~elf:false out with
       | Error e -> Printf.eprintf "x zig: %s\n" e; exit 1
       | Ok () -> exit 0)

let zig_build_cmd args =
  if not (is_file "build.zig") then begin
    Printf.eprintf "x zig build: no build.zig found in the current directory (run `x zig init` first)\n";
    exit 1
  end;
  let step = ref "" in
  let prefix = ref "zig-out" in
  let passthru = ref [] in
  let rec parse = function
    | [] -> ()
    | "--" :: tl -> passthru := tl
    | "--prefix" :: v :: tl | "-p" :: v :: tl -> prefix := v; parse tl
    | tok :: tl when starts_with ~prefix:"--prefix=" tok ->
        prefix := String.sub tok 9 (String.length tok - 9); parse tl
    | tok :: tl when starts_with ~prefix:"-D" tok -> parse tl
    | ("--summary" | "--verbose" | "--verbose-link" | "--verbose-cc" | "--verbose-air"
      | "--verbose-generic-instances" | "--prominent-compile-errors" | "--fetch") :: tl -> parse tl
    | ("--cache-dir" | "--global-cache-dir" | "--color" | "--maxrss" | "--seed") :: _ :: tl -> parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> zig_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> if !step = "" then step := tok; parse tl
  in
  parse args;
  let name, root = zig_build_info () in
  if !step = "test" then begin
    match zig_test_harness_source [ root ] with
    | Error e -> Printf.eprintf "x zig build: %s\n" e; exit 1
    | Ok full ->
        let exe = Xcli_toolchain_pure.temp_exe_path "x_zig_btest_" in
        (match Xcli_toolchain_pure.compile_x_to_exe full exe with
         | Error e -> Printf.eprintf "x zig build: %s\n" e; (try Sys.remove exe with _ -> ()); exit 1
         | Ok () -> ());
        let code = Xcli_toolchain_pure.run_program exe [] in
        (try Sys.remove exe with _ -> ());
        exit code
  end;
  if !step <> "" && !step <> "install" && !step <> "run" then begin
    Printf.eprintf "x zig build: no step named `%s`\n" !step;
    exit 1
  end;
  match zig_emit_program [ root ] with
  | Error e -> Printf.eprintf "x zig build: %s\n" e; exit 1
  | Ok (parsed, full, _body, _used) ->
      if not (zig_has_main parsed) then begin
        Printf.eprintf "x zig build: no main function in %s\n" root;
        exit 1
      end;
      let bin_dir = join_path !prefix "bin" in
      let exe_name = name ^ (if Sys.win32 then ".exe" else "") in
      let out = join_path bin_dir exe_name in
      (try Xcli_util.mkdir_p bin_dir with Sys_error msg -> Printf.eprintf "x zig build: %s\n" msg; exit 1);
      (match Xcli_toolchain_pure.compile_x_to_exe full out with
       | Error e -> Printf.eprintf "x zig build: %s\n" e; exit 1
       | Ok () -> ());
      if !step = "run" then begin
        let code = Xcli_toolchain_pure.run_program out !passthru in
        exit code
      end;
      exit 0

let zig_fmt_cmd args =
  let check = ref false in
  let stdin_mode = ref false in
  let ast_check = ref false in
  let files = ref [] in
  List.iter
    (fun a ->
       if a = "--check" then check := true
       else if a = "--stdin" then stdin_mode := true
       else if a = "--ast-check" then ast_check := true
       else if a = "-h" || a = "--help" then begin print_string (Xcli_toolchain_help.zig_cmd_help "fmt"); exit 0 end
       else if starts_with ~prefix:"-" a then zig_fail (Printf.sprintf "unknown option `%s`" a)
       else files := !files @ [ a ])
    args;
  if !stdin_mode then begin
    let b = Buffer.create 256 in
    (try
       while true do
         let line = input_line stdin in
         Buffer.add_string b line;
         Buffer.add_char b '\n'
       done
     with End_of_file -> ());
    let text = Buffer.contents b in
    if !ast_check then begin
      (try ignore (Xcli_toolchain_pure.parse_dialect Xcli_toolchain_pure.DZig text)
       with Xcli_toolchain_pure.Pure_error e -> Printf.eprintf "x zig fmt: %s\n" e; exit 1);
      exit 0
    end;
    print_string (Xcli_toolchain_pure.format_zig text);
    exit 0
  end;
  let out = ref [] in
  let rec walk d =
    let entries = try Sys.readdir d |> Array.to_list |> List.sort String.compare with Sys_error _ -> [] in
    List.iter
      (fun name ->
         let full = join_path d name in
         if is_dir full then begin
           if name <> ".zig-cache" && name <> "zig-cache" && name <> "zig-out"
              && not (starts_with ~prefix:"." name)
           then walk full
         end else if ends_with ~suffix:".zig" name then out := !out @ [ full ])
      entries
  in
  let inputs = if !files = [] then [ "." ] else !files in
  List.iter (fun f -> if is_dir f then walk f else out := !out @ [ f ]) inputs;
  let files = List.sort_uniq String.compare !out in
  let changed = ref false in
  List.iter
    (fun f ->
       match zig_read_file f with
       | Error e -> Printf.eprintf "x zig fmt: %s\n" e; exit 1
       | Ok src ->
           if !ast_check then begin
             (try ignore (Xcli_toolchain_pure.parse_dialect Xcli_toolchain_pure.DZig src)
              with Xcli_toolchain_pure.Pure_error e -> Printf.eprintf "x zig fmt: %s: %s\n" f e; exit 1)
           end else begin
             let formatted = Xcli_toolchain_pure.format_zig src in
             if formatted <> src then begin
               changed := true;
               if !check then print_string (f ^ "\n")
               else begin
                 (try write_file f formatted with Sys_error msg -> Printf.eprintf "x zig fmt: %s: %s\n" f msg; exit 1);
                 print_string (f ^ "\n")
               end
             end
           end)
    files;
  if !check && !changed then exit 1;
  exit 0

let zig_ast_check_cmd args =
  let files = ref [] in
  List.iter
    (fun a ->
       if a = "-h" || a = "--help" then begin print_string (Xcli_toolchain_help.zig_cmd_help "ast-check"); exit 0 end
       else if starts_with ~prefix:"-" a then zig_fail (Printf.sprintf "unknown option `%s`" a)
       else files := !files @ [ a ])
    args;
  if !files = [] then zig_fail "missing input file";
  List.iter
    (fun f ->
       match zig_read_file f with
       | Error e -> Printf.eprintf "x zig ast-check: %s\n" e; exit 1
       | Ok src -> (
           try ignore (Xcli_toolchain_pure.parse_dialect Xcli_toolchain_pure.DZig src)
           with Xcli_toolchain_pure.Pure_error e -> Printf.eprintf "x zig ast-check: %s: %s\n" f e; exit 1))
    !files;
  exit 0

let zig_translate_c_cmd args =
  let out = ref None in
  let files = ref [] in
  let rec parse = function
    | [] -> ()
    | "-h" :: _ | "--help" :: _ -> print_string (Xcli_toolchain_help.zig_cmd_help "translate-c"); exit 0
    | "-o" :: v :: tl -> out := Some v; parse tl
    | tok :: tl when starts_with ~prefix:"-o=" tok -> out := Some (String.sub tok 3 (String.length tok - 3)); parse tl
    | tok :: tl when starts_with ~prefix:"-femit-bin=" tok -> out := Some (String.sub tok 11 (String.length tok - 11)); parse tl
    | tok :: tl when starts_with ~prefix:"-" tok -> parse tl
    | tok :: tl -> files := !files @ [ tok ]; parse tl
  in
  parse args;
  if !files = [] then zig_fail "missing input file";
  let ps = ref [] in
  List.iter
    (fun f ->
       match zig_read_file f with
       | Error e -> Printf.eprintf "x zig translate-c: %s\n" e; exit 1
       | Ok src -> (
           try ps := !ps @ [ Xcli_toolchain_pure.parse_dialect Xcli_toolchain_pure.DC src ]
           with Xcli_toolchain_pure.Pure_error e -> Printf.eprintf "x zig translate-c: %s: %s\n" f e; exit 1))
    !files;
  let merged = Xcli_toolchain_pure.merge_parsed !ps in
  let zig_text = Xcli_toolchain_pure.translate_c_to_zig merged in
  (match !out with
   | Some p -> (try write_file p zig_text with Sys_error msg -> Printf.eprintf "x zig translate-c: %s\n" msg; exit 1)
   | None -> print_string zig_text);
  exit 0

let zig_run_cmd args =
  let files = ref [] in
  let prog_args = ref [] in
  let rec parse = function
    | [] -> ()
    | "--" :: tl -> prog_args := tl
    | "-h" :: _ | "--help" :: _ -> print_string (Xcli_toolchain_help.zig_cmd_help "run"); exit 0
    | tok :: tl when starts_with ~prefix:"-O" tok -> parse tl
    | "-target" :: _ :: tl -> parse tl
    | "-femit-bin" :: _ :: tl -> parse tl
    | tok :: tl when starts_with ~prefix:"-" tok -> parse tl
    | tok :: tl ->
        if !files = [] then begin files := [ tok ]; parse tl end
        else prog_args := !prog_args @ [ tok ]
  in
  parse args;
  if !files = [] then zig_fail "missing input file";
  match zig_emit_program !files with
  | Error e -> Printf.eprintf "x zig run: %s\n" e; exit 1
  | Ok (parsed, full, _body, _used) ->
      if not (zig_has_main parsed) then begin
        Printf.eprintf "x zig run: no main function in source file\n";
        exit 1
      end;
      let exe = Xcli_toolchain_pure.temp_exe_path "x_zig_run_" in
      (match Xcli_toolchain_pure.compile_x_to_exe full exe with
       | Error e -> Printf.eprintf "x zig run: %s\n" e; (try Sys.remove exe with _ -> ()); exit 1
       | Ok () -> ());
      let code = Xcli_toolchain_pure.run_program exe !prog_args in
      (try Sys.remove exe with _ -> ());
      exit code

let zig_objcopy_cmd args =
  let out = ref None in
  let strip_debug = ref false in
  let strip_all = ref false in
  let files = ref [] in
  let rec parse = function
    | [] -> ()
    | "-h" :: _ | "--help" :: _ -> print_string (Xcli_toolchain_help.zig_cmd_help "objcopy"); exit 0
    | "--strip-debug" :: tl | "-S" :: tl | "-g" :: tl -> strip_debug := true; parse tl
    | "--strip-all" :: tl -> strip_all := true; parse tl
    | "-o" :: v :: tl -> out := Some v; parse tl
    | ("-O" | "--output-target" | "--input-target") :: _ :: tl -> parse tl
    | tok :: tl when starts_with ~prefix:"-" tok -> parse tl
    | tok :: tl -> files := !files @ [ tok ]; parse tl
  in
  parse args;
  if !files = [] then zig_fail "missing input file";
  let input = List.hd !files in
  let output =
    match !out with
    | Some o -> o
    | None -> if List.length !files >= 2 then List.nth !files 1 else input
  in
  match zig_read_file input with
  | Error e -> Printf.eprintf "x zig objcopy: %s\n" e; exit 1
  | Ok data ->
      let data =
        if !strip_all || !strip_debug then
          match strip_object ~strip_all:!strip_all data with
          | Ok d -> d
          | Error e -> Printf.eprintf "x zig objcopy: %s\n" e; exit 1
        else data
      in
      (try write_file output data with Sys_error msg -> Printf.eprintf "x zig objcopy: %s\n" msg; exit 1);
      exit 0

let zig_ranlib_cmd args =
  let files = ref [] in
  List.iter
    (fun a ->
       if a = "-h" || a = "--help" then begin print_string (Xcli_toolchain_help.zig_cmd_help "ranlib"); exit 0 end
       else if starts_with ~prefix:"-" a then zig_fail (Printf.sprintf "unknown option `%s`" a)
       else files := !files @ [ a ])
    args;
  if !files = [] then zig_fail "missing archive file";
  List.iter
    (fun archive ->
       match zig_read_file archive with
       | Error e -> Printf.eprintf "x zig ranlib: %s\n" e; exit 1
       | Ok data -> (
           match parse_archive data with
           | None -> Printf.eprintf "x zig ranlib: %s: not an ar archive\n" archive; exit 1
           | Some members ->
               let rebuilt = build_archive ~deterministic:true ~with_index:true members in
               (try write_file archive rebuilt with Sys_error msg -> Printf.eprintf "x zig ranlib: %s\n" msg; exit 1)))
    !files;
  exit 0

let zig_compile_args_or_fail ~mode args =
  let a = zig_parse_compile_args ~mode args in
  a

let zig_build_exe_main args = zig_compile_exe_cmd (zig_compile_args_or_fail ~mode:"exe" args)
let zig_build_obj_main args =
  let a = zig_compile_args_or_fail ~mode:"obj" args in
  let elf = contains ~sub:"linux" a.zca_target || contains ~sub:"elf" a.zca_target in
  zig_compile_object_cmd a ~elf (if Sys.win32 && not elf then ".obj" else ".o")
let zig_build_lib_main args = zig_compile_lib_cmd (zig_compile_args_or_fail ~mode:"lib" args)
let zig_test_main args = zig_run_tests (zig_compile_args_or_fail ~mode:"test" args)
let zig_test_obj_main args = zig_test_obj_cmd (zig_compile_args_or_fail ~mode:"test-obj" args)

(* ---- zig init (native) -------------------------------------------------- *)

let zig_build_zig name =
  "const std = @import(\"std\");\n\n"
  ^ "pub fn build(b: *std.Build) void {\n"
  ^ "    const target = b.standardTargetOptions(.{});\n"
  ^ "    const optimize = b.standardOptimizeOption(.{});\n\n"
  ^ "    const exe = b.addExecutable(.{\n"
  ^ "        .name = \"" ^ name ^ "\",\n"
  ^ "        .root_module = b.createModule(.{\n"
  ^ "            .root_source_file = b.path(\"src/main.zig\"),\n"
  ^ "            .target = target,\n"
  ^ "            .optimize = optimize,\n"
  ^ "        }),\n"
  ^ "    });\n"
  ^ "    b.installArtifact(exe);\n\n"
  ^ "    const run_cmd = b.addRunArtifact(exe);\n"
  ^ "    run_cmd.step.dependOn(b.getInstallStep());\n"
  ^ "    run_cmd.addPassthruArgs();\n"
  ^ "    const run_step = b.step(\"run\", \"Run the app\");\n"
  ^ "    run_step.dependOn(&run_cmd.step);\n\n"
  ^ "    const unit_tests = b.addTest(.{\n"
  ^ "        .root_module = b.createModule(.{\n"
  ^ "            .root_source_file = b.path(\"src/main.zig\"),\n"
  ^ "            .target = target,\n"
  ^ "            .optimize = optimize,\n"
  ^ "        }),\n"
  ^ "    });\n"
  ^ "    const run_unit_tests = b.addRunArtifact(unit_tests);\n"
  ^ "    const test_step = b.step(\"test\", \"Run unit tests\");\n"
  ^ "    test_step.dependOn(&run_unit_tests.step);\n"
  ^ "}\n"

let zig_fingerprint name =
  (* Zig 0.17 package fingerprint is a packed struct { id: u32, checksum: u32 }
     whose integer value has the CRC-32 of the package name in the high 32
     bits and a non-zero id in the low 32 bits
     (std.Build.Package.Fingerprint.validate). *)
  let checksum = crc32_string name in
  let id = (checksum lxor 0x5A5A5A5A) land 0xFFFFFFFF in
  let id = if id = 0 || id = 0xFFFFFFFF then 1 else id in
  Printf.sprintf "0x%08x%08x" checksum id

let zig_build_zig_zon name =
  ".{\n"
  ^ "    .name = ." ^ name ^ ",\n"
  ^ "    .version = \"0.0.0\",\n"
  ^ "    .fingerprint = " ^ zig_fingerprint name ^ ",\n"
  ^ "    .minimum_zig_version = \"0.17.1\",\n"
  ^ "    .dependencies = .{},\n"
  ^ "    .paths = .{\n"
  ^ "        \"build.zig\",\n"
  ^ "        \"build.zig.zon\",\n"
  ^ "        \"src\",\n"
  ^ "    },\n"
  ^ "}\n"

let zig_main_zig name =
  "const std = @import(\"std\");\n\n"
  ^ "pub fn main() void {\n"
  ^ "    std.debug.print(\"hello from " ^ name ^ "\\n\", .{});\n"
  ^ "}\n\n"
  ^ "test \"basic\" {\n"
  ^ "    try std.testing.expect(1 + 1 == 2);\n"
  ^ "}\n"

let zig_init args =
  let name = ref None in
  let json = ref false in
  let minimal = ref false in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.zig_cmd_help "init"); exit 0
    | "--json" :: tl -> json := true; parse tl
    | ("-m" | "--minimal") :: tl -> minimal := true; parse tl
    | "--name" :: v :: tl -> name := Some v; parse tl
    | "--name" :: [] -> zig_fail "option `--name` requires a value"
    | tok :: tl when starts_with ~prefix:"--name=" tok ->
        name := Some (String.sub tok 7 (String.length tok - 7)); parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> zig_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: _ -> zig_fail (Printf.sprintf "unexpected argument `%s`" tok)
  in
  parse args;
  let name =
    match !name with
    | Some n -> n
    | None -> sanitize_module_path (basename (Sys.getcwd ()))
  in
  let wanted = if !minimal then [ "src/main.zig" ] else [ "build.zig"; "build.zig.zon"; "src/main.zig" ] in
  let existing = List.filter (fun f -> is_file f) wanted in
  if existing <> [] then begin
    let msg = Printf.sprintf "file already exists: %s" (List.hd existing) in
    if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
    else Printf.eprintf "x zig init: %s\n" msg;
    exit 1
  end;
  (try
     if not (is_dir "src") then Unix.mkdir "src" 0o755;
     if not !minimal then begin
       write_file "build.zig" (zig_build_zig name);
       write_file "build.zig.zon" (zig_build_zig_zon name)
     end;
     write_file "src/main.zig" (zig_main_zig name)
   with
   | Unix.Unix_error (e, _, _) ->
       fail_io ~cmd:"zig" ("cannot create project files: " ^ Unix.error_message e)
   | Sys_error msg -> fail_io ~cmd:"zig" ("cannot create project files: " ^ msg));
  if !json then
    print_string (json_object [ ("ok", json_bool true); ("name", json_string name); ("files", json_strings wanted) ])
  else Printf.printf "zig init: created %s for `%s`\n" (String.concat ", " wanted) name;
  exit 0

(* ---- zig targets (native) ----------------------------------------------- *)

let zig_archs =
  [ "x86_64"; "x86"; "aarch64"; "arm"; "riscv64"; "riscv32"; "wasm32"; "wasm64";
    "powerpc64"; "powerpc"; "s390x"; "mips64"; "mips"; "loongarch64"; "sparc64";
    "hexagon"; "avr"; "msp430"; "xtensa"; "arc"; "csky"; "ve"; "spirv32"; "spirv64" ]

let zig_oses =
  [ "windows"; "linux"; "macos"; "freebsd"; "netbsd"; "openbsd"; "dragonfly";
    "solaris"; "illumos"; "haiku"; "wasi"; "emscripten"; "freestanding"; "uefi";
    "fuchsia"; "serenity"; "hermit"; "aix"; "plan9"; "hurd"; "rtems"; "nto"; "visionos"; "ios"; "tvos"; "watchos" ]

let zig_abis =
  [ "gnu"; "musl"; "msvc"; "gnueabi"; "gnueabihf"; "musleabi"; "musleabihf";
    "eabi"; "eabihf"; "none"; "android"; "code16"; "gnuabin32"; "gnuabi64";
    "gnux32"; "muslabin32"; "muslabi64"; "ohos"; "simulator"; "softfloat" ]

let zig_targets args =
  let json = ref false in
  List.iter (fun a ->
      if a = "--json" then json := true
      else if a = "-h" || a = "--help" then begin print_string (Xcli_toolchain_help.zig_cmd_help "targets"); exit 0 end
      else if starts_with ~prefix:"-" a then zig_fail (Printf.sprintf "unknown option `%s`" a)
      else zig_fail (Printf.sprintf "unexpected argument `%s`" a)) args;
  if !json then
    print_string
      (json_object
         [ ("ok", json_bool true); ("archs", json_strings zig_archs);
           ("os", json_strings zig_oses); ("abis", json_strings zig_abis);
           ("count", json_int (List.length zig_archs * List.length zig_oses * List.length zig_abis)) ])
  else begin
    Printf.printf "Targets:\n\n  Architectures: %s\n\n  Operating systems: %s\n\n  ABIs: %s\n\n"
      (String.concat ", " zig_archs) (String.concat ", " zig_oses) (String.concat ", " zig_abis);
    Printf.printf "  Total triples: %d\n" (List.length zig_archs * List.length zig_oses * List.length zig_abis)
  end;
  exit 0

(* ---- zig env / zen / version -------------------------------------------- *)

let zig_env args =
  List.iter (fun a ->
      if a = "-h" || a = "--help" then begin print_string (Xcli_toolchain_help.zig_cmd_help "env"); exit 0 end
      else if starts_with ~prefix:"-" a then zig_fail (Printf.sprintf "unknown option `%s`" a)
      else zig_fail (Printf.sprintf "unexpected argument `%s`" a)) args;
  let target = if Sys.win32 then "x86_64-windows-gnu" else "x86_64-linux-gnu" in
  Printf.printf ".{\n    .zig_exe = null,\n    .lib_dir = null,\n    .std_dir = null,\n    .global_cache_dir = null,\n    .version = \"0.17.1\",\n    .target = \"%s\",\n}\n" target;
  exit 0

let zig_zen_lines =
  [ "Keep it simple.";
    "Simplicity is the ultimate sophistication.";
    "One step at a time.";
    "Make it work, make it right, make it fast.";
    "The best code is no code.";
    "Measure twice, cut once.";
    "Small steps, steady progress.";
    "Clarity beats cleverness.";
    "Done is better than perfect.";
    "Read the error message." ]

let zig_zen args =
  let list = ref false in
  List.iter (fun a ->
      if a = "-h" || a = "--help" then begin print_string (Xcli_toolchain_help.zig_cmd_help "zen"); exit 0 end
      else if a = "--list" then list := true
      else if starts_with ~prefix:"-" a then zig_fail (Printf.sprintf "unknown option `%s`" a)
      else zig_fail (Printf.sprintf "unexpected argument `%s`" a)) args;
  if !list then begin
    List.iter (fun l -> Printf.printf "%s\n" l) zig_zen_lines;
    exit 0
  end;
  let idx = int_of_float (Unix.gettimeofday ()) mod List.length zig_zen_lines in
  Printf.printf "%s\n" (List.nth zig_zen_lines idx);
  exit 0

let zig_version args =
  List.iter (fun a ->
      if a = "-h" || a = "--help" then begin print_string (Xcli_toolchain_help.zig_cmd_help "version"); exit 0 end
      else if starts_with ~prefix:"-" a then zig_fail (Printf.sprintf "unknown option `%s`" a)
      else zig_fail (Printf.sprintf "unexpected argument `%s`" a)) args;
  print_string "0.17.1\n";
  exit 0

let zig_main args =
  match args with
  | [] -> print_string Xcli_toolchain_help.zig_help; exit 0
  | ("-h" | "--help") :: _ -> print_string Xcli_toolchain_help.zig_help; exit 0
  | "help" :: [] -> print_string Xcli_toolchain_help.zig_help; exit 0
  | "help" :: sub :: _ -> print_string (Xcli_toolchain_help.zig_cmd_help sub); exit 0
  | "init" :: rest -> zig_init rest
  | "targets" :: rest -> zig_targets rest
  | "env" :: rest -> zig_env rest
  | "zen" :: rest -> zig_zen rest
  | "version" :: rest -> zig_version rest
  | "build" :: rest ->
      if List.mem "--help" rest || List.mem "-h" rest then begin print_string (Xcli_toolchain_help.zig_cmd_help "build"); exit 0 end;
      zig_build_cmd rest
  | sub :: rest -> (
      match sub with
      | "build-exe" | "build-lib" | "build-obj" | "test" | "test-obj" | "run" | "fmt"
      | "cc" | "ar" | "objdump" | "objcopy" | "ranlib" | "ast-check" | "translate-c" ->
          if List.mem "--help" rest || List.mem "-h" rest then begin
            print_string (Xcli_toolchain_help.zig_cmd_help sub);
            exit 0
          end;
          (match sub with
           | "build-exe" -> zig_build_exe_main rest
           | "build-lib" -> zig_build_lib_main rest
           | "build-obj" -> zig_build_obj_main rest
           | "test" -> zig_test_main rest
           | "test-obj" -> zig_test_obj_main rest
           | "run" -> zig_run_cmd rest
           | "fmt" -> zig_fmt_cmd rest
           | "cc" -> Xcli_toolchain_c.cc_main rest
           | "ar" -> Xcli_toolchain_c.ar_main rest
           | "objdump" -> Xcli_toolchain_c.objdump_main rest
           | "objcopy" -> zig_objcopy_cmd rest
           | "ranlib" -> zig_ranlib_cmd rest
           | "ast-check" -> zig_ast_check_cmd rest
           | "translate-c" -> zig_translate_c_cmd rest
           | _ -> zig_fail (Printf.sprintf "unknown command `%s`" sub))
      | tok when starts_with ~prefix:"-" tok -> zig_fail (Printf.sprintf "unknown option `%s`" tok)
      | other ->
          zig_fail
            (Printf.sprintf
               "unknown command `%s` (expected build, build-exe, build-lib, build-obj, test, test-obj, run, fmt, init, targets, env, zen, cc, ar, ast-check, translate-c, version, or help)"
               other))
