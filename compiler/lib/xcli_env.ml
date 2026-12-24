(* Resolved toolchain environment and shared compile settings for the x CLI.

   This module is the single source of truth for the values printed by
   `x env` and for the defaults used by `x build` / `x run` (C compiler
   command, extra C flags, target triple, link libraries). *)

let version = "0.1.0"

let absolute_path path =
  if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path
  else path

let rec ancestors dir n =
  if n < 0 then []
  else
    let parent = Filename.dirname dir in
    dir :: (if parent = dir then [] else ancestors parent (n - 1))

let is_dir path =
  try Sys.file_exists path && Sys.is_directory path with Sys_error _ -> false

(* Repository root: the nearest ancestor of the executable directory or of
   the current working directory that contains a `stdlib` directory; falls
   back to the current working directory when none exists. *)
let find_root () =
  let exe_dir = Filename.dirname (absolute_path Sys.executable_name) in
  let candidates =
    List.concat_map
      (fun base -> ancestors (absolute_path base) 12)
      [ exe_dir; Sys.getcwd () ]
  in
  match List.find_opt (fun dir -> is_dir (Filename.concat dir "stdlib")) candidates with
  | Some dir -> dir
  | None -> Sys.getcwd ()

let root = lazy (find_root ())

let nonempty_env name =
  match Sys.getenv_opt name with
  | Some s when String.trim s <> "" -> Some s
  | _ -> None

let env_or_empty name =
  match Sys.getenv_opt name with Some s -> s | None -> ""

let read_first_line cmd =
  try
    let ic = Unix.open_process_in cmd in
    Fun.protect
      ~finally:(fun () -> ignore (Unix.close_process_in ic))
      (fun () -> Some (String.trim (input_line ic)))
  with _ -> None

let normalize_arch raw =
  match String.lowercase_ascii (String.trim raw) with
  | "" -> "unknown"
  | "x86_64" | "amd64" | "x64" -> "amd64"
  | "aarch64" | "arm64" -> "arm64"
  | "i386" | "i486" | "i586" | "i686" | "x86" -> "x86"
  | other -> other

let xos_value =
  lazy
    (if Sys.win32 then "windows"
     else
       match read_first_line "uname -s" with
       | Some s -> (
           match String.lowercase_ascii s with
           | "linux" -> "linux"
           | "darwin" -> "macos"
           | _ -> "unix")
       | None -> "unix")

let xarch_value =
  lazy
    (if Sys.win32 then
       match Sys.getenv_opt "PROCESSOR_ARCHITECTURE" with
       | Some s when String.trim s <> "" -> normalize_arch s
       | _ -> "unknown"
     else
       match read_first_line "uname -m" with
       | Some s -> normalize_arch s
       | None -> "unknown")

let xos () = Lazy.force xos_value
let xarch () = Lazy.force xarch_value

let stdlib () =
  match nonempty_env "X_STDLIB" with
  | Some s -> s
  | None -> Filename.concat (Lazy.force root) "stdlib"

let cache () =
  match nonempty_env "X_CACHE" with
  | Some s -> s
  | None -> Filename.concat (Lazy.force root) ".xcache"

let cc_command () =
  match nonempty_env "X_CC" with
  | Some s -> s
  | None -> if Sys.win32 then "zig cc" else "cc"

(* Unlike X_CC, X_CFLAGS is used verbatim (even when set to an empty
   string), matching the historical behaviour of x build / x run. *)
let cflags () = env_or_empty "X_CFLAGS"

let supported_targets =
  [ "x86_64-windows-gnu"; "x86_64-linux-gnu"; "aarch64-linux-gnu";
    "aarch64-macos"; "x86_64-macos" ]

let host_triple () =
  match (xos (), xarch ()) with
  | ("windows", "amd64") -> "x86_64-windows-gnu"
  | ("windows", "arm64") -> "aarch64-windows-gnu"
  | ("linux", "amd64") -> "x86_64-linux-gnu"
  | ("linux", "arm64") -> "aarch64-linux-gnu"
  | ("macos", "amd64") -> "x86_64-macos"
  | ("macos", "arm64") -> "aarch64-macos"
  | (os, arch) -> arch ^ "-" ^ os

let resolve_target raw =
  if raw = "host" then Ok (host_triple ())
  else if List.mem raw supported_targets then Ok raw
  else Error raw

let env_values () =
  [
    ("XROOT", Lazy.force root);
    ("XVERSION", version);
    ("XSTDLIB", stdlib ());
    ("XCACHE", cache ());
    ("XCC", cc_command ());
    ("XCFLAGS", cflags ());
    ("XOS", xos ());
    ("XARCH", xarch ());
    ("XTARGET", xarch () ^ "-" ^ xos ());
  ]

let env_lookup name = List.assoc_opt name (env_values ())

let split_words s =
  List.filter (fun x -> x <> "") (String.split_on_char ' ' (String.trim s))

let target_is_windows = function
  | Some triple -> List.mem "windows" (String.split_on_char '-' triple)
  | None -> Sys.win32

let link_libs ~target =
  if target_is_windows target then
    [ "-lm"; "-lws2_32"; "-lbcrypt"; "-ladvapi32"; "-ldbghelp";
      "-liphlpapi"; "-ldnsapi"; "-lcrypt32" ]
  else
    [ "-lm"; "-lpthread" ]

(* How the external C compiler is invoked for `x build`: link an executable
   (default), compile to an object file (`-c`), or emit assembly (`-S`). *)
type output_mode = Link | Compile_only | Asm

(* Full C compiler argv shared by `x build` and `x run`.  With the default
   arguments (mode Link, opt_level "3", debug false, no non-host target) this
   emits exactly the historical flag order: pre @ -std=c23 -O3 -ffp-contract=off
   @ user cflags @ c_compile_args @ c_file -o out_file @ c_link_args
   @ link libs.  Compile_only adds `-c` and omits link libraries; Asm adds
   `-S` and omits link libraries.  [c_compile_args] carries explicit C
   pass-through options that belong before the generated input (-D/-U/
   -isystem/-nostdinc/-pthread/-pipe/-w/-Wp,/-Wa,); [c_link_args] carries
   linker pass-through options placed after `-o out_file` and before the
   default link libraries (-L/-Xlinker/-Wl,). *)
let compile_argv ?(c_compile_args = []) ?(c_link_args = []) ~mode ~cc ~cflags
    ~opt_level ~debug ~target ~c_file ~out_file =
  let tokens = match split_words cc with [] -> [ "cc" ] | xs -> xs in
  let prog = List.hd tokens in
  let pre = List.tl tokens in
  let target_args =
    match target with
    | Some triple when triple <> host_triple () -> [ "-target"; triple ]
    | _ -> []
  in
  let debug_args = if debug then [ "-g" ] else [] in
  let mode_args, link_args =
    match mode with
    | Link -> ([], link_libs ~target)
    | Compile_only -> ([ "-c" ], [])
    | Asm -> ([ "-S" ], [])
  in
  let args =
    pre
    @ target_args
    @ [ "-std=c23"; "-O" ^ opt_level; "-ffp-contract=off" ]
    @ debug_args
    @ split_words cflags
    @ c_compile_args
    @ mode_args
    @ [ c_file; "-o"; out_file ]
    @ c_link_args
    @ link_args
  in
  (prog, args)
