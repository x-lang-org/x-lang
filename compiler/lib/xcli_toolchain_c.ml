(* Pure OCaml C toolchain drivers: `x cc`, `x ar`, `x nm`, `x objdump`,
   `x strip` (mirrors compiler/stage1/src/stage1_toolchain_c.x).

   `x cc` is a driver over the host C compiler (default `zig cc` on Windows,
   `cc` on Unix, or X_CC/--cc).  `x ar`, `x nm`, `x objdump` and `x strip`
   are implemented natively in OCaml (COFF x86_64 / ELF64 readers, ar archive
   writer/reader, compact x86-64 disassembler) without invoking binutils. *)

open Xcli_toolchain_util
open Xcli_toolchain_obj

let cmd = "cc"


let cc_version_help = {|
Usage:
  x cc --version

Print the version of the host C compiler (X_CC or the platform default).
|}

let cc_fail msg = fail_usage ~cmd:"cc" msg

let cc_default () =
  match Sys.getenv_opt "X_CC" with
  | Some s when String.trim s <> "" -> s
  | _ -> if Sys.win32 then "zig cc" else "cc"

let cc_env_flags () =
  match Sys.getenv_opt "X_CFLAGS" with
  | Some s -> split_ws s
  | None -> []

let cc_main args =
  let cc = ref (cc_default ()) in
  let out = ref None in
  let mode = ref "" in
  let opt = ref "" in
  let debug = ref false in
  let std = ref "" in
  let target = ref "" in
  let lang = ref "" in
  let includes = ref [] in
  let defines = ref [] in
  let undefs = ref [] in
  let libdirs = ref [] in
  let libs = ref [] in
  let warnings = ref [] in
  let passthrough = ref [] in
  let inputs = ref [] in
  let dry_run = ref false in
  let verbose = ref false in
  let json = ref false in
  let want_version = ref false in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ ->
        print_string Xcli_toolchain_help.cc_help;
        exit 0
    | "--version" :: tl ->
        want_version := true;
        parse tl
    | "-c" :: tl ->
        mode := "-c";
        parse tl
    | "-S" :: tl ->
        mode := "-S";
        parse tl
    | "-E" :: tl ->
        mode := "-E";
        parse tl
    | "-o" :: v :: tl ->
        out := Some v;
        parse tl
    | "-o" :: [] -> cc_fail "option `-o` requires a value"
    | ("-O0" | "-O1" | "-O2" | "-O3" | "-Os" | "-Oz") as o :: tl ->
        opt := o;
        parse tl
    | "-O" :: v :: tl ->
        if List.mem v [ "0"; "1"; "2"; "3"; "s"; "z" ] then begin
          opt := "-O" ^ v;
          parse tl
        end else cc_fail (Printf.sprintf "invalid optimization level `%s` (expected 0, 1, 2, 3, s, or z)" v)
    | "-O" :: [] -> cc_fail "option `-O` requires a value"
    | ("-g" | "-g0" | "-g1" | "-g2" | "-g3" | "-ggdb" | "-gdwarf") as g :: tl ->
        debug := g <> "-g0";
        passthrough := !passthrough @ [ g ];
        parse tl
    | "-I" :: v :: tl ->
        includes := !includes @ [ "-I"; v ];
        parse tl
    | "-I" :: [] -> cc_fail "option `-I` requires a value"
    | "-D" :: v :: tl ->
        defines := !defines @ [ "-D"; v ];
        parse tl
    | "-D" :: [] -> cc_fail "option `-D` requires a value"
    | "-U" :: v :: tl ->
        undefs := !undefs @ [ "-U"; v ];
        parse tl
    | "-U" :: [] -> cc_fail "option `-U` requires a value"
    | "-L" :: v :: tl ->
        libdirs := !libdirs @ [ "-L"; v ];
        parse tl
    | "-L" :: [] -> cc_fail "option `-L` requires a value"
    | "-l" :: v :: tl ->
        libs := !libs @ [ "-l"; v ];
        parse tl
    | "-l" :: [] -> cc_fail "option `-l` requires a value"
    | ("-Wall" | "-Wextra" | "-Werror" | "-Wpedantic" | "-Wno-unused"
      | "-Wno-unused-variable" | "-Wno-unused-parameter" | "-Wshadow"
      | "-Wconversion" | "-Wsign-conversion" | "-Wno-sign-conversion") as w :: tl ->
        warnings := !warnings @ [ w ];
        parse tl
    | "-std" :: v :: tl ->
        std := "-std=" ^ v;
        parse tl
    | "-std" :: [] -> cc_fail "option `-std` requires a value"
    | "--target" :: v :: tl ->
        target := v;
        parse tl
    | "--target" :: [] -> cc_fail "option `--target` requires a value"
    | "-x" :: v :: tl ->
        lang := v;
        parse tl
    | "-x" :: [] -> cc_fail "option `-x` requires a value"
    | "--cc" :: v :: tl ->
        cc := v;
        parse tl
    | "--cc" :: [] -> cc_fail "option `--cc` requires a value"
    | ("-n" | "--dry-run") :: tl ->
        dry_run := true;
        parse tl
    | ("-v" | "--verbose") :: tl ->
        verbose := true;
        parse tl
    | "--json" :: tl ->
        json := true;
        parse tl
    | ("-pthread" | "-static" | "-shared" | "-fPIC" | "-fPIE" | "-pie"
      | "-no-pie" | "-nostdlib" | "-rdynamic" | "-ffreestanding" | "-fno-builtin"
      | "-fno-common" | "-fomit-frame-pointer" | "-ffunction-sections"
      | "-fdata-sections" | "-pipe" | "-w" | "-pedantic" | "-nostdinc"
      | "-fstack-protector" | "-fstack-protector-strong" | "-fno-stack-protector"
      | "-fno-plt" | "-m64" | "-m32") as f :: tl ->
        passthrough := !passthrough @ [ f ];
        parse tl
    | tok :: tl when starts_with ~prefix:"-std=" tok ->
        std := tok;
        parse tl
    | tok :: tl when starts_with ~prefix:"--target=" tok ->
        target := String.sub tok 9 (String.length tok - 9);
        parse tl
    | tok :: tl when starts_with ~prefix:"-I" tok && String.length tok > 2 ->
        includes := !includes @ [ "-I"; String.sub tok 2 (String.length tok - 2) ];
        parse tl
    | tok :: tl when starts_with ~prefix:"-D" tok && String.length tok > 2 ->
        defines := !defines @ [ "-D"; String.sub tok 2 (String.length tok - 2) ];
        parse tl
    | tok :: tl when starts_with ~prefix:"-U" tok && String.length tok > 2 ->
        undefs := !undefs @ [ "-U"; String.sub tok 2 (String.length tok - 2) ];
        parse tl
    | tok :: tl when starts_with ~prefix:"-L" tok && String.length tok > 2 ->
        libdirs := !libdirs @ [ "-L"; String.sub tok 2 (String.length tok - 2) ];
        parse tl
    | tok :: tl when starts_with ~prefix:"-l" tok && String.length tok > 2 ->
        libs := !libs @ [ "-l"; String.sub tok 2 (String.length tok - 2) ];
        parse tl
    | tok :: tl when starts_with ~prefix:"-march=" tok || starts_with ~prefix:"-mtune=" tok
                     || starts_with ~prefix:"-mcpu=" tok || starts_with ~prefix:"-fvisibility=" tok ->
        passthrough := !passthrough @ [ tok ];
        parse tl
    | tok :: tl when starts_with ~prefix:"-W" tok ->
        warnings := !warnings @ [ tok ];
        parse tl
    | tok :: tl when starts_with ~prefix:"-f" tok ->
        passthrough := !passthrough @ [ tok ];
        parse tl
    | tok :: _ when starts_with ~prefix:"-" tok ->
        cc_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl ->
        inputs := !inputs @ [ tok ];
        parse tl
  in
  parse args;
  let tokens = match split_ws !cc with [] -> [ "cc" ] | xs -> xs in
  let prog = List.hd tokens and pre = List.tl tokens in
  if !want_version then begin
    let argv = pre @ [ "--version" ] in
    let code = forward ~cmd:"cc" ~tool:"C compiler version" prog argv in
    exit code
  end;
  if !inputs = [] then cc_fail "missing input file";
  let argv =
    pre
    @ (if !target <> "" then [ "--target"; !target ] else [])
    @ (if !std <> "" then [ !std ] else [])
    @ (if !opt <> "" then [ !opt ] else [])
    @ (if !debug then [ "-g" ] else [])
    @ !warnings
    @ cc_env_flags ()
    @ !includes @ !defines @ !undefs
    @ (if !lang <> "" then [ "-x"; !lang ] else [])
    @ !passthrough
    @ (if !mode <> "" then [ !mode ] else [])
    @ !inputs
    @ (match !out with Some o -> [ "-o"; o ] | None -> [])
    @ !libdirs @ !libs
  in
  let line = command_line prog argv in
  if !json then begin
    if !dry_run then begin
      print_string (json_object [ ("ok", json_bool true); ("command", json_string line) ]);
      exit 0
    end;
    let code = forward ~cmd:"cc" ~tool:"C compiler" prog argv in
    print_string
      (json_object
         [ ("ok", json_bool (code = 0)); ("command", json_string line);
           ("exit_code", json_int code) ]);
    exit code
  end;
  if !dry_run || !verbose then Printf.printf "%s\n%!" line;
  if !dry_run then exit 0;
  let code = forward ~cmd:"cc" ~tool:"C compiler" prog argv in
  exit code

(* ---- x ar --------------------------------------------------------------- *)


let ar_fail msg = fail_usage ~cmd:"ar" msg

let ar_main args =
  let op = ref "" in
  let modifiers = ref "" in
  let archive = ref None in
  let members = ref [] in
  let outdir = ref None in
  let json = ref false in
  let verbose = ref false in
  let deterministic = ref true in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ ->
        print_string Xcli_toolchain_help.ar_help;
        exit 0
    | ("-V" | "--version") :: _ ->
        print_string "x ar 0.1.0 (X native archive tool)\n";
        exit 0
    | "--json" :: tl ->
        json := true;
        parse tl
    | ("-v" | "--verbose") :: tl ->
        verbose := true;
        parse tl
    | "--deterministic" :: tl ->
        deterministic := true;
        parse tl
    | "--thin" :: _ -> ar_fail "thin archives are not supported"
    | "--output" :: v :: tl ->
        outdir := Some v;
        parse tl
    | "--output" :: [] -> ar_fail "option `--output` requires a value"
    | "-o" :: v :: tl ->
        outdir := Some v;
        parse tl
    | "-o" :: [] -> ar_fail "option `-o` requires a value"
    | tok :: tl when starts_with ~prefix:"--output=" tok ->
        outdir := Some (String.sub tok 9 (String.length tok - 9));
        parse tl
    | tok :: tl when starts_with ~prefix:"--" tok ->
        ar_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl when !op = "" && (starts_with ~prefix:"-" tok
                                  || (String.length tok > 0 && not (is_file tok) && not (is_dir tok)
                                      && String.for_all (fun c -> String.contains "rcstxpdquvDUofabiNPSTlm" c) tok)) ->
        let body = if starts_with ~prefix:"-" tok then String.sub tok 1 (String.length tok - 1) else tok in
        let rec split i =
          if i >= String.length body then ()
          else begin
            let c = body.[i] in
            if c = 'r' || c = 'c' || c = 's' || c = 't' || c = 'x' || c = 'p'
               || c = 'd' || c = 'q' || c = 'u' || c = 'v' || c = 'D' || c = 'U'
               || c = 'o' || c = 'f' || c = 'a' || c = 'b' || c = 'i' || c = 'N'
               || c = 'P' || c = 'T' || c = 'l' || c = 'm' || c = 'S' then begin
              if c = 'v' then verbose := true;
              if c = 'D' then deterministic := true;
              if c = 'U' then deterministic := false;
              if c = 'r' || c = 'c' || c = 's' || c = 't' || c = 'x' || c = 'p'
                 || c = 'd' || c = 'q' then begin
                if !op = "" then op := String.make 1 c
                else modifiers := !modifiers ^ String.make 1 c
              end else modifiers := !modifiers ^ String.make 1 c;
              split (i + 1)
            end else ar_fail (Printf.sprintf "invalid ar modifier `%c`" c)
          end
        in
        split 0;
        parse tl
    | tok :: tl ->
        if !archive = None then archive := Some tok
        else members := !members @ [ tok ];
        parse tl
  in
  parse args;
  let op = !op in
  if op = "" then ar_fail "missing operation (expected rcs, t, x, p, d, s, or q)";
  let archive =
    match !archive with Some a -> a | None -> ar_fail "missing archive file"
  in
  let read_archive () =
    if not (is_file archive) then fail_io ~cmd:"ar" (Printf.sprintf "%s: No such file or directory" archive);
    match parse_archive (read_file archive) with
    | Some ms -> ms
    | None -> fail_io ~cmd:"ar" (Printf.sprintf "%s: file format not recognized" archive)
  in
  let write_archive ms =
    let data = build_archive ~deterministic:!deterministic ~with_index:true ms in
    try write_file archive data
    with Sys_error msg -> fail_io ~cmd:"ar" msg
  in
  let member_name path = basename path in
  match op with
  | "r" | "q" ->
      if !members = [] then ar_fail "no members specified";
      let existing = if is_file archive then (match parse_archive (read_file archive) with Some ms -> ms | None -> []) else [] in
      let ms = ref existing in
      List.iter
        (fun path ->
           if not (is_file path) then fail_io ~cmd:"ar" (Printf.sprintf "%s: No such file or directory" path);
           let data = read_file path in
           let name = member_name path in
           let m = { am_name = name; am_data = data; am_mtime = 0; am_mode = 0o644; am_uid = 0; am_gid = 0 } in
           if op = "q" then ms := !ms @ [ m ]
           else begin
             let replaced = ref false in
             ms := List.map (fun (x : ar_member) -> if x.am_name = name then (replaced := true; m) else x) !ms;
             if not !replaced then ms := !ms @ [ m ]
           end;
           if !verbose then Printf.printf "a - %s\n" name)
        !members;
      write_archive !ms;
      if !json then print_string (json_object [ ("ok", json_bool true); ("archive", json_string archive); ("members", json_int (List.length !ms)) ]);
      exit 0
  | "t" ->
      let ms = read_archive () in
      if !json then
        print_string (json_object [ ("ok", json_bool true); ("archive", json_string archive);
                                    ("members", json_strings (List.map (fun (m : ar_member) -> m.am_name) ms)) ])
      else List.iter (fun (m : ar_member) -> Printf.printf "%s\n" m.am_name) ms;
      exit 0
  | "s" ->
      let ms = read_archive () in
      write_archive ms;
      if !json then print_string (json_object [ ("ok", json_bool true); ("archive", json_string archive); ("members", json_int (List.length ms)) ]);
      exit 0
  | "x" ->
      let ms = read_archive () in
      let dir = match !outdir with Some d -> d | None -> "." in
      if !outdir <> None && not (is_dir dir) then begin
        try Unix.mkdir dir 0o755 with Unix.Unix_error _ -> ()
      end;
      let selected = List.filter (fun (m : ar_member) -> !members = [] || List.mem m.am_name !members) ms in
      List.iter
        (fun (m : ar_member) ->
           let target = join_path dir m.am_name in
           (try write_file target m.am_data
            with Sys_error msg -> fail_io ~cmd:"ar" msg);
           if !verbose then Printf.printf "x - %s\n" m.am_name)
        selected;
      if !json then print_string (json_object [ ("ok", json_bool true); ("extracted", json_strings (List.map (fun (m : ar_member) -> m.am_name) selected)) ]);
      exit 0
  | "p" ->
      let ms = read_archive () in
      let selected = List.filter (fun (m : ar_member) -> !members = [] || List.mem m.am_name !members) ms in
      List.iter (fun (m : ar_member) -> print_string m.am_data) selected;
      flush stdout;
      exit 0
  | "d" ->
      if !members = [] then ar_fail "no members specified";
      let ms = read_archive () in
      let kept = List.filter (fun (m : ar_member) -> not (List.mem m.am_name !members)) ms in
      write_archive kept;
      if !json then print_string (json_object [ ("ok", json_bool true); ("members", json_int (List.length kept)) ]);
      exit 0
  | _ -> ar_fail (Printf.sprintf "unsupported operation `%s`" op)

(* ---- x nm --------------------------------------------------------------- *)


let nm_fail msg = fail_usage ~cmd:"nm" msg

let nm_main args =
  let show_debug = ref false in
  let extern_only = ref false in
  let undefined_only = ref false in
  let defined_only = ref false in
  let numeric_sort = ref false in
  let no_sort = ref false in
  let print_size = ref false in
  let size_sort = ref false in
  let demangle = ref false in
  let dynamic = ref false in
  let just_names = ref false in
  let print_file = ref false in
  let quiet = ref false in
  let json = ref false in
  let files = ref [] in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ ->
        print_string Xcli_toolchain_help.nm_help;
        exit 0
    | ("-V" | "--version") :: _ ->
        print_string "x nm 0.1.0 (X native symbol reader)\n";
        exit 0
    | "-a" :: tl | "--debug-syms" :: tl ->
        show_debug := true;
        parse tl
    | "-g" :: tl | "--extern-only" :: tl ->
        extern_only := true;
        parse tl
    | "-u" :: tl | "--undefined-only" :: tl ->
        undefined_only := true;
        parse tl
    | "-U" :: tl | "--defined-only" :: tl ->
        defined_only := true;
        parse tl
    | "-n" :: tl | "--numeric-sort" :: tl ->
        numeric_sort := true;
        parse tl
    | "-p" :: tl | "--no-sort" :: tl ->
        no_sort := true;
        parse tl
    | "-S" :: tl | "--print-size" :: tl ->
        print_size := true;
        parse tl
    | "--size-sort" :: tl ->
        size_sort := true;
        parse tl
    | "-C" :: tl | "--demangle" :: tl ->
        demangle := true;
        parse tl
    | "--no-demangle" :: tl ->
        demangle := false;
        parse tl
    | "-D" :: tl | "--dynamic" :: tl ->
        dynamic := true;
        parse tl
    | "-j" :: tl | "--just-symbols" :: tl ->
        just_names := true;
        parse tl
    | "-A" :: tl | "-o" :: tl | "--print-file-name" :: tl ->
        print_file := true;
        parse tl
    | "--quiet" :: tl ->
        quiet := true;
        parse tl
    | "--json" :: tl ->
        json := true;
        parse tl
    | tok :: _ when starts_with ~prefix:"-" tok ->
        nm_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl ->
        files := !files @ [ tok ];
        parse tl
  in
  parse args;
  if !files = [] then nm_fail "missing input file";
  let all_json = ref [] in
  let exit_code = ref 0 in
  List.iter
    (fun file ->
       let data =
         try read_file file
         with Sys_error msg ->
           Printf.eprintf "x nm: %s\n" msg;
           exit_code := 2;
           ""
       in
       if data <> "" then begin
         let is_archive = String.length data >= 8 && String.sub data 0 8 = ar_magic in
         let process_one label bytes =
           let fmt, entries = nm_entries ~dynamic:!dynamic bytes in
           if fmt = Unknown then begin
             Printf.eprintf "x nm: %s: file format not recognized\n" label;
             exit_code := 1
           end else begin
             let entries =
               List.filter
                 (fun e ->
                    (not !undefined_only || not e.n_defined)
                    && (not !defined_only || e.n_defined)
                    && (not !extern_only || e.n_global)
                    && (!show_debug || not e.n_debug))
                 entries
             in
             let entries =
               if !no_sort then entries
               else if !size_sort then
                 List.stable_sort (fun a b -> compare b.n_size a.n_size) entries
               else if !numeric_sort then
                 List.stable_sort (fun a b -> compare a.n_address b.n_address) entries
               else List.stable_sort (fun a b -> compare a.n_name b.n_name) entries
             in
             let display_name e = if !demangle then demangle_itanium e.n_name else e.n_name in
             if !json then begin
               let items =
                 List.map
                   (fun e ->
                      json_object
                        [ ("name", json_string (display_name e));
                          ("type", json_string (String.make 1 e.n_type));
                          ("address", json_string (Printf.sprintf "%Lx" e.n_address));
                          ("size", json_int (Int64.to_int e.n_size));
                          ("section", json_string e.n_section);
                          ("defined", json_bool e.n_defined);
                          ("global", json_bool e.n_global) ])
                   entries
               in
               all_json := !all_json @ [ json_object [ ("file", json_string label); ("format", json_string (format_name fmt)); ("symbols", json_array items) ] ]
             end else begin
               if not !quiet && not !just_names then Printf.printf "\n%s:\n" label;
               List.iter
                 (fun e ->
                    if !just_names then Printf.printf "%s\n" (display_name e)
                    else begin
                      let prefix = if !print_file then label ^ ": " else "" in
                      let addr = if e.n_defined then Printf.sprintf "%016Lx" e.n_address else "                " in
                      if !print_size then
                        Printf.printf "%s%s %c %s %s\n" prefix addr e.n_type (display_name e)
                          (Printf.sprintf "%016Lx" e.n_size)
                      else Printf.printf "%s%s %c %s\n" prefix addr e.n_type (display_name e)
                    end)
                 entries
             end
           end
         in
         if is_archive then begin
           match parse_archive data with
           | Some ms ->
               List.iter (fun (m : ar_member) -> process_one (file ^ ":" ^ m.am_name) m.am_data) ms
           | None ->
               Printf.eprintf "x nm: %s: malformed archive\n" file;
               exit_code := 1
         end else process_one file data
       end)
    !files;
  if !json then print_string (json_object [ ("ok", json_bool (!exit_code = 0)); ("files", json_array !all_json) ]);
  exit !exit_code

(* ---- x objdump ---------------------------------------------------------- *)


let objdump_fail msg = fail_usage ~cmd:"objdump" msg

let objdump_main args =
  let want_headers = ref false in
  let want_syms = ref false in
  let want_disasm = ref false in
  let want_disasm_all = ref false in
  let want_file_headers = ref false in
  let want_all = ref false in
  let section_filter = ref None in
  let json = ref false in
  let files = ref [] in
  let help = ref false in
  let rec parse = function
    | [] -> ()
    | ("--help" | "-V" | "--version") as t :: tl ->
        if t = "--help" then help := true
        else begin
          print_string "x objdump 0.1.0 (X native object inspector)\n";
          exit 0
        end;
        parse tl
    | "-h" :: tl ->
        if tl = [] then help := true
        else begin
          want_headers := true;
          parse tl
        end
    | "--section-headers" :: tl | "--headers" :: tl ->
        want_headers := true;
        parse tl
    | "-t" :: tl | "--syms" :: tl | "--symbols" :: tl ->
        want_syms := true;
        parse tl
    | "-d" :: tl | "--disassemble" :: tl ->
        want_disasm := true;
        parse tl
    | "-D" :: tl | "--disassemble-all" :: tl ->
        want_disasm_all := true;
        parse tl
    | "-f" :: tl | "--file-headers" :: tl ->
        want_file_headers := true;
        parse tl
    | "-x" :: tl | "--all-headers" :: tl ->
        want_all := true;
        parse tl
    | "-j" :: v :: tl | "--section" :: v :: tl ->
        section_filter := Some v;
        parse tl
    | "-j" :: [] | "--section" :: [] -> objdump_fail "option `-j`/`--section` requires a value"
    | tok :: tl when starts_with ~prefix:"--section=" tok ->
        section_filter := Some (String.sub tok 10 (String.length tok - 10));
        parse tl
    | "--json" :: tl ->
        json := true;
        parse tl
    | tok :: _ when starts_with ~prefix:"-" tok ->
        objdump_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl ->
        files := !files @ [ tok ];
        parse tl
  in
  parse args;
  if !help || (!files = [] && not !want_headers && not !want_syms && not !want_disasm && not !want_disasm_all && not !want_file_headers && not !want_all) then begin
    print_string Xcli_toolchain_help.objdump_help;
    exit (if !help then 0 else 2)
  end;
  if !files = [] then objdump_fail "missing input file";
  let want_headers = !want_headers || !want_all in
  let want_syms = !want_syms || !want_all in
  let want_file_headers = !want_file_headers || !want_all in
  let want_headers = ref want_headers in
  let want_syms = ref want_syms in
  let want_file_headers = ref want_file_headers in
  let exit_code = ref 0 in
  let json_files = ref [] in
  let dump_one label data =
    let fmt = detect_format data in
    if fmt = Unknown then begin
      Printf.eprintf "x objdump: %s: file format not recognized\n" label;
      exit_code := 1
    end else begin
      let sections_json = ref [] in
      let symbols_json = ref [] in
      let disasm_json = ref [] in
      if !json then begin
        (match fmt with
         | Coff -> (
             match parse_coff data with
             | Some co ->
                 List.iter
                   (fun (s : coff_section) ->
                      sections_json := !sections_json @ [ json_object [ ("name", json_string s.cs_name); ("size", json_int s.cs_rawsize); ("vaddr", json_string (Printf.sprintf "%x" s.cs_vaddr)); ("flags", json_string (Printf.sprintf "%x" s.cs_chars)) ] ])
                   co.co_sections;
                 List.iter
                   (fun e ->
                      symbols_json := !symbols_json @ [ json_object [ ("name", json_string e.n_name); ("type", json_string (String.make 1 e.n_type)); ("address", json_string (Printf.sprintf "%Lx" e.n_address)); ("section", json_string e.n_section) ] ])
                   (coff_nm_entries co)
             | None -> ())
         | Elf64 -> (
             match parse_elf data with
             | Some eo ->
                 List.iter
                   (fun (s : elf_section) ->
                      sections_json := !sections_json @ [ json_object [ ("name", json_string s.es_name); ("size", json_int s.es_size); ("vaddr", json_string (Printf.sprintf "%x" s.es_addr)); ("flags", json_string (Printf.sprintf "%x" s.es_flags)) ] ])
                   eo.eo_sections;
                 List.iter
                   (fun e ->
                      symbols_json := !symbols_json @ [ json_object [ ("name", json_string e.n_name); ("type", json_string (String.make 1 e.n_type)); ("address", json_string (Printf.sprintf "%Lx" e.n_address)); ("section", json_string e.n_section) ] ])
                   (elf_nm_entries eo eo.eo_symbols)
             | None -> ())
         | Unknown -> ());
        if !want_disasm || !want_disasm_all then begin
          let disasm_sections =
            match fmt with
            | Coff -> (
                match parse_coff data with
                | Some co ->
                    List.filter_map
                      (fun (s : coff_section) ->
                         let exec = s.cs_chars land 0x20000000 <> 0 in
                         let ok = if !want_disasm_all then true else exec in
                         let name_ok = match !section_filter with Some n -> n = s.cs_name | None -> true in
                         if ok && name_ok && s.cs_rawsize > 0 && s.cs_rawptr + s.cs_rawsize <= String.length data then
                           Some (s.cs_name, s.cs_vaddr, String.sub data s.cs_rawptr s.cs_rawsize)
                         else None)
                      co.co_sections
                | None -> [])
            | Elf64 -> (
                match parse_elf data with
                | Some eo ->
                    List.filter_map
                      (fun (s : elf_section) ->
                         let exec = s.es_flags land 4 <> 0 in
                         let ok = if !want_disasm_all then true else exec in
                         let name_ok = match !section_filter with Some n -> n = s.es_name | None -> true in
                         if ok && name_ok && s.es_size > 0 && s.es_offset + s.es_size <= String.length data then
                           Some (s.es_name, s.es_addr, String.sub data s.es_offset s.es_size)
                         else None)
                      eo.eo_sections
                | None -> [])
            | Unknown -> []
          in
          List.iter
            (fun (name, addr, code) ->
               let insns = disassemble_x64 ~base_addr:addr code in
               let items =
                 List.map
                   (fun (off, hex, text) ->
                      json_object [ ("offset", json_string (Printf.sprintf "%x" off)); ("bytes", json_string hex); ("text", json_string text) ])
                   insns
               in
               disasm_json := !disasm_json @ [ json_object [ ("section", json_string name); ("instructions", json_array items) ] ])
            disasm_sections
        end;
        json_files := !json_files @ [ json_object [ ("file", json_string label); ("format", json_string (format_name fmt)); ("sections", json_array !sections_json); ("symbols", json_array !symbols_json); ("disassembly", json_array !disasm_json) ] ]
      end else begin
        Printf.printf "\n%s:     file format %s\n" label (if fmt = Coff then "coff-x86-64" else "elf64-x86-64");
        if !want_file_headers then begin
          match fmt with
          | Coff -> (
              match parse_coff data with
              | Some co ->
                  Printf.printf "architecture: i386:x86-64, flags 0x00000000:\n";
                  Printf.printf "start address 0x0000000000000000\n";
                  Printf.printf "Sections: %d, Symbols: %d\n" (List.length co.co_sections) (List.length co.co_symbols)
              | None -> ())
          | Elf64 -> (
              match parse_elf data with
              | Some eo ->
                  let kind = match eo.eo_type with 1 -> "REL (Relocatable file)" | 2 -> "EXEC (Executable file)" | 3 -> "DYN (Shared object file)" | _ -> "other" in
                  Printf.printf "architecture: i386:x86-64, flags 0x00000000:\n";
                  Printf.printf "start address 0x%Lx\n" eo.eo_entry;
                  Printf.printf "type: %s, machine: 0x%x, sections: %d\n" kind eo.eo_machine (List.length eo.eo_sections)
              | None -> ())
          | Unknown -> ()
        end;
        if !want_headers then begin
          Printf.printf "\nSections:\nIdx Name          Size      VMA               File off  Algn\n";
          match fmt with
          | Coff -> (
              match parse_coff data with
              | Some co ->
                  List.iter
                    (fun (s : coff_section) ->
                       Printf.printf "%3d %-13s %08x  %016x  %08x  %s\n" s.cs_index s.cs_name s.cs_rawsize s.cs_vaddr s.cs_rawptr
                         (if s.cs_chars land 0x20000000 <> 0 then "CODE" else if s.cs_chars land 0x80 <> 0 then "BSS" else "DATA"))
                    co.co_sections
              | None -> ())
          | Elf64 -> (
              match parse_elf data with
              | Some eo ->
                  List.iter
                    (fun (s : elf_section) ->
                       Printf.printf "%3d %-13s %08x  %016x  %08x  %s\n" s.es_index s.es_name s.es_size s.es_addr s.es_offset
                         (if s.es_flags land 4 <> 0 then "CODE" else if s.es_type = 8 then "BSS" else "DATA"))
                    eo.eo_sections
              | None -> ())
          | Unknown -> ()
        end;
        if !want_syms then begin
          Printf.printf "\nSYMBOL TABLE:\n";
          let _, entries = nm_entries data in
          List.iter
            (fun e ->
               let addr = if e.n_defined then Printf.sprintf "%016Lx" e.n_address else "                " in
               Printf.printf "%s %c %s\n" addr e.n_type e.n_name)
            entries
        end;
        if !want_disasm || !want_disasm_all then begin
          let disasm_sections =
            match fmt with
            | Coff -> (
                match parse_coff data with
                | Some co ->
                    List.filter_map
                      (fun (s : coff_section) ->
                         let exec = s.cs_chars land 0x20000000 <> 0 in
                         let ok = if !want_disasm_all then true else exec in
                         let name_ok = match !section_filter with Some n -> n = s.cs_name | None -> true in
                         if ok && name_ok && s.cs_rawsize > 0 && s.cs_rawptr + s.cs_rawsize <= String.length data then
                           Some (s.cs_name, s.cs_vaddr, String.sub data s.cs_rawptr s.cs_rawsize)
                         else None)
                      co.co_sections
                | None -> [])
            | Elf64 -> (
                match parse_elf data with
                | Some eo ->
                    List.filter_map
                      (fun (s : elf_section) ->
                         let exec = s.es_flags land 4 <> 0 in
                         let ok = if !want_disasm_all then true else exec in
                         let name_ok = match !section_filter with Some n -> n = s.es_name | None -> true in
                         if ok && name_ok && s.es_size > 0 && s.es_offset + s.es_size <= String.length data then
                           Some (s.es_name, s.es_addr, String.sub data s.es_offset s.es_size)
                         else None)
                      eo.eo_sections
                | None -> [])
            | Unknown -> []
          in
          List.iter
            (fun (name, addr, code) ->
               Printf.printf "\nDisassembly of section %s:\n\n" name;
               let insns = disassemble_x64 ~base_addr:addr code in
               List.iter
                 (fun (off, hex, text) ->
                    Printf.printf "%8x:\t%-24s\t%s\n" (addr + off) hex text)
                 insns)
            disasm_sections
        end
      end
    end
  in
  List.iter
    (fun file ->
       let data =
         try read_file file
         with Sys_error msg ->
           Printf.eprintf "x objdump: %s\n" msg;
           exit_code := 2;
           ""
       in
       if data <> "" then begin
         if String.length data >= 8 && String.sub data 0 8 = ar_magic then begin
           match parse_archive data with
           | Some ms -> List.iter (fun (m : ar_member) -> dump_one (file ^ ":" ^ m.am_name) m.am_data) ms
           | None ->
               Printf.eprintf "x objdump: %s: malformed archive\n" file;
               exit_code := 1
         end else dump_one file data
       end)
    !files;
  if !json then print_string (json_object [ ("ok", json_bool (!exit_code = 0)); ("files", json_array !json_files) ]);
  exit !exit_code

(* ---- x strip ------------------------------------------------------------ *)


let strip_fail msg = fail_usage ~cmd:"strip" msg

let strip_main args =
  let strip_all = ref false in
  let out = ref None in
  let keep_sections = ref [] in
  let json = ref false in
  let files = ref [] in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ ->
        print_string Xcli_toolchain_help.strip_help;
        exit 0
    | ("-V" | "--version") :: _ ->
        print_string "x strip 0.1.0 (X native object stripper)\n";
        exit 0
    | ("-g" | "-S" | "--strip-debug") :: tl ->
        strip_all := false;
        parse tl
    | ("-s" | "--strip-all") :: tl ->
        strip_all := true;
        parse tl
    | "-o" :: v :: tl ->
        out := Some v;
        parse tl
    | "-o" :: [] -> strip_fail "option `-o` requires a value"
    | tok :: tl when starts_with ~prefix:"--keep-section=" tok ->
        keep_sections := !keep_sections @ [ String.sub tok 15 (String.length tok - 15) ];
        parse tl
    | "--json" :: tl ->
        json := true;
        parse tl
    | tok :: _ when starts_with ~prefix:"-" tok ->
        strip_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl ->
        files := !files @ [ tok ];
        parse tl
  in
  parse args;
  if !files = [] then strip_fail "missing input file";
  if !out <> None && List.length !files > 1 then strip_fail "option `-o` requires a single input file";
  let results = ref [] in
  let exit_code = ref 0 in
  List.iter
    (fun file ->
       let data =
         try read_file file
         with Sys_error msg ->
           Printf.eprintf "x strip: %s\n" msg;
           exit_code := 2;
           ""
       in
       if data <> "" then begin
         let target = match !out with Some o -> o | None -> file in
         match strip_object ~keep_sections:!keep_sections ~strip_all:!strip_all data with
         | Error msg ->
             Printf.eprintf "x strip: %s: %s\n" file msg;
             exit_code := 1
         | Ok stripped ->
             (try write_file target stripped
              with Sys_error msg ->
                Printf.eprintf "x strip: %s\n" msg;
                exit_code := 2);
             if !json then
               results := !results @ [ json_object [ ("file", json_string file); ("output", json_string target); ("before", json_int (String.length data)); ("after", json_int (String.length stripped)) ] ]
             else if not !json then
               Printf.printf "%s -> %s (%d -> %d bytes)\n" file target (String.length data) (String.length stripped)
       end)
    !files;
  if !json then print_string (json_object [ ("ok", json_bool (!exit_code = 0)); ("files", json_array !results) ]);
  exit !exit_code
