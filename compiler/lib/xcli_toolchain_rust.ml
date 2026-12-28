(* Pure OCaml Rust toolchain driver: `x cargo`, `x rustc`, `x rustfmt`,
   `x clippy`, `x rustdoc` (mirrors
   compiler/stage1/src/stage1_toolchain_rust.x).

   Native project-state commands: `cargo new|init`, `cargo clean`,
   `cargo tree`, `cargo metadata`, `cargo pkg add|remove|update|search|publish`
   (local manifest + lockfile workflow).  Compile/test/doc/fmt/clippy commands
   validate arguments and forward to the host Rust tools (found on PATH or via
   X_CARGO / X_RUSTC / X_RUSTFMT / X_CLIPPY / X_RUSTDOC). *)

open Xcli_toolchain_util

let cmd = "cargo"


let cargo_fail msg = fail_usage ~cmd:"cargo" msg

let tool_env name default =
  match Sys.getenv_opt name with
  | Some s when String.trim s <> "" -> s
  | _ -> default

let cargo_tool () = tool_env "X_CARGO" "cargo"
let rustc_tool () = tool_env "X_RUSTC" "rustc"
let rustfmt_tool () = tool_env "X_RUSTFMT" "rustfmt"
let clippy_tool () = tool_env "X_CLIPPY" "cargo"
let rustdoc_tool () = tool_env "X_RUSTDOC" "rustdoc"

let forward_tool ~cmd ~tool ~env prog args =
  match which prog with
  | None ->
      Printf.eprintf "x %s: host tool `%s` not found on PATH (set %s to override)\n" cmd prog env;
      2
  | Some _ -> (
      try run_inherit prog args
      with Failure msg ->
        Printf.eprintf "x %s: %s\n" cmd msg;
        2)

(* ---- Cargo.toml / Cargo.lock parsing ------------------------------------ *)

type dep_spec = {
  d_name : string;
  d_version : string;
  d_features : string list;
  d_optional : bool;
  d_path : string;
  d_git : string;
  d_kind : string; (* normal | dev | build *)
}

type cargo_toml = {
  ct_name : string;
  ct_version : string;
  ct_edition : string;
  ct_description : string;
  ct_license : string;
  ct_deps : dep_spec list;
  ct_has_lib : bool;
  ct_has_bin : bool;
}

let strip_toml_comment line =
  let n = String.length line in
  let in_str = ref false in
  let out = Buffer.create n in
  let i = ref 0 in
  while !i < n do
    let c = line.[!i] in
    if c = '"' then begin
      in_str := not !in_str;
      Buffer.add_char out c
    end else if c = '#' && not !in_str then i := n
    else Buffer.add_char out c;
    incr i
  done;
  Buffer.contents out

let unquote s =
  let s = String.trim s in
  let n = String.length s in
  if n >= 2 && s.[0] = '"' && s.[n - 1] = '"' then String.sub s 1 (n - 2)
  else if n >= 2 && s.[0] = '\'' && s.[n - 1] = '\'' then String.sub s 1 (n - 2)
  else s

(* Split on commas that are not inside quotes or nested brackets/braces. *)
let split_top_level_commas s =
  let n = String.length s in
  let out = ref [] in
  let buf = Buffer.create 32 in
  let depth = ref 0 in
  let in_str = ref false in
  for i = 0 to n - 1 do
    let c = s.[i] in
    if c = '"' then begin
      in_str := not !in_str;
      Buffer.add_char buf c
    end else if not !in_str && (c = '[' || c = '{') then begin
      incr depth;
      Buffer.add_char buf c
    end else if not !in_str && (c = ']' || c = '}') then begin
      decr depth;
      Buffer.add_char buf c
    end else if c = ',' && not !in_str && !depth = 0 then begin
      out := Buffer.contents buf :: !out;
      Buffer.clear buf
    end else Buffer.add_char buf c
  done;
  out := Buffer.contents buf :: !out;
  List.rev !out

let parse_toml_array s =
  let s = String.trim s in
  let n = String.length s in
  let inner = if n >= 2 && s.[0] = '[' && s.[n - 1] = ']' then String.sub s 1 (n - 2) else s in
  split_top_level_commas inner
  |> List.map (fun x -> unquote (String.trim x))
  |> List.filter (fun x -> x <> "")

let parse_cargo_toml text =
  let lines = split_lines text in
  let section = ref "" in
  let name = ref "" in
  let version = ref "0.1.0" in
  let edition = ref "2024" in
  let description = ref "" in
  let license = ref "" in
  let deps = ref [] in
  let has_lib = ref false in
  let has_bin = ref false in
  let pending_dep = ref None in
  let flush_pending () =
    match !pending_dep with
    | Some (d : dep_spec) -> deps := !deps @ [ d ]; pending_dep := None
    | None -> ()
  in
  List.iter
    (fun raw ->
       let line = String.trim (strip_toml_comment raw) in
       if line = "" then ()
       else if line.[0] = '[' then begin
         flush_pending ();
         section := line
       end else begin
         match String.index_opt line '=' with
         | None -> ()
         | Some eq ->
             let key = String.trim (String.sub line 0 eq) in
             let value = String.trim (String.sub line (eq + 1) (String.length line - eq - 1)) in
             let sec = !section in
             if sec = "[package]" then begin
               match key with
               | "name" -> name := unquote value
               | "version" -> version := unquote value
               | "edition" -> edition := unquote value
               | "description" -> description := unquote value
               | "license" -> license := unquote value
               | _ -> ()
             end else if sec = "[lib]" then has_lib := true
             else if sec = "[[bin]]" then has_bin := true
             else if sec = "[dependencies]" || sec = "[dev-dependencies]" || sec = "[build-dependencies]" then begin
               let kind = if sec = "[dev-dependencies]" then "dev" else if sec = "[build-dependencies]" then "build" else "normal" in
               flush_pending ();
               if value = "" then
                 pending_dep := Some { d_name = key; d_version = "*"; d_features = []; d_optional = false; d_path = ""; d_git = ""; d_kind = kind }
               else if value.[0] = '{' then begin
                 let inner = String.sub value 1 (String.length value - 2) in
                 let parts = split_top_level_commas inner in
                 let ver = ref "*" and path = ref "" and git = ref "" and feats = ref [] in
                 List.iter
                   (fun p ->
                      match String.index_opt p '=' with
                      | Some i ->
                          let k = String.trim (String.sub p 0 i) in
                          let v = String.trim (String.sub p (i + 1) (String.length p - i - 1)) in
                          if k = "version" then ver := unquote v
                          else if k = "path" then path := unquote v
                          else if k = "git" then git := unquote v
                          else if k = "features" then feats := parse_toml_array v
                      | None -> ())
                   parts;
                 deps := !deps @ [ { d_name = key; d_version = !ver; d_features = !feats; d_optional = false; d_path = !path; d_git = !git; d_kind = kind } ]
               end else
                 deps := !deps @ [ { d_name = key; d_version = unquote value; d_features = []; d_optional = false; d_path = ""; d_git = ""; d_kind = kind } ]
             end else if sec = "[dependencies." ^ key ^ "]" then
               pending_dep := Some { d_name = key; d_version = "*"; d_features = []; d_optional = false; d_path = ""; d_git = ""; d_kind = "normal" }
             else begin
               match !pending_dep with
               | Some d when d.d_name = key || true ->
                   let upd = match key with
                     | "version" -> { d with d_version = unquote value }
                     | "path" -> { d with d_path = unquote value }
                     | "git" -> { d with d_git = unquote value }
                     | "features" -> { d with d_features = parse_toml_array value }
                     | "optional" -> { d with d_optional = (value = "true") }
                     | _ -> d
                   in
                   pending_dep := Some upd
               | None -> ()
             end
       end)
    lines;
  flush_pending ();
  {
    ct_name = !name;
    ct_version = !version;
    ct_edition = !edition;
    ct_description = !description;
    ct_license = !license;
    ct_deps = !deps;
    ct_has_lib = !has_lib;
    ct_has_bin = !has_bin;
  }

let manifest_path_of opts =
  match opts with
  | Some p -> p
  | None -> "Cargo.toml"

let read_manifest path =
  if not (is_file path) then
    Error (Printf.sprintf "could not find `Cargo.toml` in `%s`" (dirname path))
  else
    try Ok (parse_cargo_toml (read_file path))
    with Sys_error msg -> Error msg

type lock_pkg = {
  lp_name : string;
  lp_version : string;
  lp_source : string;
  lp_checksum : string;
  lp_deps : string list;
}

let parse_cargo_lock text =
  let lines = split_lines text in
  let pkgs = ref [] in
  let cur = ref None in
  let in_deps = ref false in
  let flush () =
    match !cur with Some p -> pkgs := !pkgs @ [ p ]; cur := None | None -> ()
  in
  List.iter
    (fun raw ->
       let line = String.trim raw in
       if line = "[[package]]" then begin
         flush ();
         cur := Some { lp_name = ""; lp_version = ""; lp_source = ""; lp_checksum = ""; lp_deps = [] }
       end else if line = "" then ()
       else if !in_deps then begin
         if line = "]" then in_deps := false
         else
           match !cur with
           | Some p ->
               let d = unquote (String.trim (if ends_with ~suffix:"," line then String.sub line 0 (String.length line - 1) else line)) in
               if d <> "" then cur := Some { p with lp_deps = p.lp_deps @ [ d ] }
           | None -> ()
       end else if line.[0] = '[' then ()
       else
         match String.index_opt line '=' with
         | None -> ()
         | Some eq -> (
             let key = String.trim (String.sub line 0 eq) in
             let value = String.trim (String.sub line (eq + 1) (String.length line - eq - 1)) in
             match !cur with
             | Some p ->
                 if key = "name" then cur := Some { p with lp_name = unquote value }
                 else if key = "version" then cur := Some { p with lp_version = unquote value }
                 else if key = "source" then cur := Some { p with lp_source = unquote value }
                 else if key = "checksum" then cur := Some { p with lp_checksum = unquote value }
                 else if key = "dependencies" then begin
                   if value = "[" then in_deps := true
                   else if value <> "" && value.[0] = '[' then
                     let ds = parse_toml_array value in
                     cur := Some { p with lp_deps = ds }
                 end
             | None -> ()))
    lines;
  flush ();
  !pkgs

let render_cargo_lock (pkgs : lock_pkg list) =
  let b = Buffer.create 256 in
  Buffer.add_string b "# This file is automatically @generated by Cargo.\n";
  Buffer.add_string b "# It is not intended for manual editing.\n";
  Buffer.add_string b "version = 4\n";
  List.iter
    (fun (p : lock_pkg) ->
       Buffer.add_string b "\n[[package]]\n";
       Buffer.add_string b (Printf.sprintf "name = \"%s\"\n" p.lp_name);
       Buffer.add_string b (Printf.sprintf "version = \"%s\"\n" p.lp_version);
       if p.lp_source <> "" then Buffer.add_string b (Printf.sprintf "source = \"%s\"\n" p.lp_source);
       if p.lp_checksum <> "" then Buffer.add_string b (Printf.sprintf "checksum = \"%s\"\n" p.lp_checksum);
       if p.lp_deps <> [] then begin
         Buffer.add_string b "dependencies = [\n";
         List.iter (fun d -> Buffer.add_string b (Printf.sprintf " \"%s\",\n" d)) p.lp_deps;
         Buffer.add_string b "]\n"
       end)
    pkgs;
  Buffer.contents b

let lock_path_for manifest =
  join_path (dirname manifest) "Cargo.lock"

let read_lock manifest =
  let p = lock_path_for manifest in
  if is_file p then parse_cargo_lock (read_file p) else []

let write_lock manifest pkgs =
  write_file (lock_path_for manifest) (render_cargo_lock pkgs)

let lock_checksum name version =
  let h = Xsha256.sha256_string (name ^ " " ^ version ^ " (registry+https://github.com/rust-lang/crates.io-index)") in
  h

let lock_source = "registry+https://github.com/rust-lang/crates.io-index"

let semver_parts v =
  let v = String.trim v in
  let v = if String.length v > 0 && (v.[0] = '^' || v.[0] = '~' || v.[0] = '=') then String.sub v 1 (String.length v - 1) else v in
  let main = match String.index_opt v ' ' with Some i -> String.sub v 0 i | None -> v in
  let main = match String.index_opt main ',' with Some i -> String.sub main 0 i | None -> main in
  let parts = String.split_on_char '.' main in
  let num s = match int_of_string_opt (String.trim s) with Some n -> n | None -> 0 in
  match parts with
  | a :: b :: c :: _ -> (num a, num b, num c)
  | a :: b :: _ -> (num a, num b, 0)
  | a :: _ -> (num a, 0, 0)
  | [] -> (0, 0, 0)

let semver_resolve req =
  let a, b, c = semver_parts req in
  Printf.sprintf "%d.%d.%d" a b c

(* ---- cargo new / init --------------------------------------------------- *)

let cargo_new ~is_init args =
  let sub = if is_init then "init" else "new" in
  let name = ref None in
  let lib = ref false in
  let bin = ref false in
  let vcs = ref "git" in
  let edition = ref "2024" in
  let registry = ref "" in
  let json = ref false in
  let path = ref None in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.cargo_cmd_help sub); exit 0
    | "--lib" :: tl -> lib := true; parse tl
    | "--bin" :: tl -> bin := true; parse tl
    | "--name" :: v :: tl -> name := Some v; parse tl
    | "--name" :: [] -> cargo_fail "option `--name` requires a value"
    | tok :: tl when starts_with ~prefix:"--name=" tok -> name := Some (String.sub tok 7 (String.length tok - 7)); parse tl
    | "--vcs" :: v :: tl -> vcs := v; parse tl
    | "--vcs" :: [] -> cargo_fail "option `--vcs` requires a value"
    | tok :: tl when starts_with ~prefix:"--vcs=" tok -> vcs := String.sub tok 6 (String.length tok - 6); parse tl
    | "--edition" :: v :: tl -> edition := v; parse tl
    | "--edition" :: [] -> cargo_fail "option `--edition` requires a value"
    | tok :: tl when starts_with ~prefix:"--edition=" tok -> edition := String.sub tok 10 (String.length tok - 10); parse tl
    | "--registry" :: v :: tl -> registry := v; parse tl
    | "--registry" :: [] -> cargo_fail "option `--registry` requires a value"
    | tok :: tl when starts_with ~prefix:"--registry=" tok -> registry := String.sub tok 11 (String.length tok - 11); parse tl
    | "--json" :: tl -> json := true; parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> cargo_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> (match !path with None -> path := Some tok; parse tl | Some _ -> cargo_fail (Printf.sprintf "unexpected argument `%s`" tok))
  in
  parse args;
  if !lib && !bin then cargo_fail "cannot specify both --lib and --bin";
  let dir = match !path with Some p -> p | None -> if is_init then "." else cargo_fail "missing package path" in
  if !vcs <> "git" && !vcs <> "none" then cargo_fail (Printf.sprintf "invalid --vcs value `%s` (expected git or none)" !vcs);
  if is_init then begin
    if not (is_dir dir) then cargo_fail (Printf.sprintf "`%s` is not a directory" dir)
  end else begin
    if exists dir then begin
      let msg = Printf.sprintf "destination `%s` already exists" dir in
      if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
      else Printf.eprintf "x cargo %s: %s\n" sub msg;
      exit 1
    end
  end;
  let pkg_name =
    match !name with
    | Some n -> n
    | None ->
        let base = basename (if dir = "." then Sys.getcwd () else dir) in
        sanitize_module_path base
  in
  let manifest = join_path dir "Cargo.toml" in
  if is_file manifest then begin
    let msg = Printf.sprintf "`%s` already contains a Cargo.toml" dir in
    if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
    else Printf.eprintf "x cargo %s: %s\n" sub msg;
    exit 1
  end;
  let is_lib = !lib in
  let toml =
    "[package]\n"
    ^ "name = \"" ^ pkg_name ^ "\"\n"
    ^ "version = \"0.1.0\"\n"
    ^ "edition = \"" ^ !edition ^ "\"\n"
    ^ (if !registry <> "" then "publish = [\"" ^ !registry ^ "\"]\n" else "")
    ^ "\n[dependencies]\n"
  in
  let src_file, src_text =
    if is_lib then
      ( "src/lib.rs",
        "pub fn add(left: u64, right: u64) -> u64 {\n    left + right\n}\n\n"
        ^ "#[cfg(test)]\nmod tests {\n    use super::*;\n\n"
        ^ "    #[test]\n    fn it_works() {\n        let result = add(2, 2);\n        assert_eq!(result, 4);\n    }\n}\n" )
    else
      ( "src/main.rs",
        "fn main() {\n    println!(\"Hello, world!\");\n}\n" )
  in
  (try
     if not is_init then Unix.mkdir dir 0o755;
     if not (is_dir (join_path dir "src")) then Unix.mkdir (join_path dir "src") 0o755;
     write_file manifest toml;
     write_file (join_path dir src_file) src_text;
     if not (is_file (join_path dir ".gitignore")) then
       write_file (join_path dir ".gitignore") "/target\n";
     if !vcs = "git" && not (exists (join_path dir ".git")) then begin
       Unix.mkdir (join_path dir ".git") 0o755;
       write_file (join_path dir ".git/HEAD") "ref: refs/heads/main\n"
     end
   with
   | Unix.Unix_error (e, _, _) ->
       fail_io ~cmd:"cargo" ("cannot create package: " ^ Unix.error_message e)
   | Sys_error msg -> fail_io ~cmd:"cargo" ("cannot create package: " ^ msg));
  let files = [ "Cargo.toml"; src_file; ".gitignore" ] in
  if !json then
    print_string (json_object [ ("ok", json_bool true); ("name", json_string pkg_name); ("path", json_string dir); ("files", json_strings files); ("lib", json_bool is_lib) ])
  else begin
    Printf.printf "     Created %s package `%s`\n" (if is_lib then "library" else "binary") pkg_name;
    Printf.printf "   Created %s\n" manifest;
    Printf.printf "   Created %s\n" (join_path dir src_file);
    if !vcs = "git" then Printf.printf "   Created .git/HEAD\n"
  end;
  exit 0

(* ---- cargo clean (native) ----------------------------------------------- *)

let cargo_clean args =
  let target_dir = ref None in
  let manifest = ref None in
  let release = ref false in
  let profile = ref None in
  let doc = ref false in
  let dry_run = ref false in
  let json = ref false in
  let workspace = ref false in
  let target_triple = ref None in
  let package_name = ref None in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.cargo_cmd_help "clean"); exit 0
    | "--target-dir" :: v :: tl -> target_dir := Some v; parse tl
    | "--target-dir" :: [] -> cargo_fail "option `--target-dir` requires a value"
    | tok :: tl when starts_with ~prefix:"--target-dir=" tok -> target_dir := Some (String.sub tok 13 (String.length tok - 13)); parse tl
    | "--manifest-path" :: v :: tl -> manifest := Some v; parse tl
    | "--manifest-path" :: [] -> cargo_fail "option `--manifest-path` requires a value"
    | tok :: tl when starts_with ~prefix:"--manifest-path=" tok -> manifest := Some (String.sub tok 16 (String.length tok - 16)); parse tl
    | "--release" :: tl | "-r" :: tl -> release := true; parse tl
    | "--profile" :: v :: tl -> profile := Some v; parse tl
    | "--profile" :: [] -> cargo_fail "option `--profile` requires a value"
    | "--doc" :: tl -> doc := true; parse tl
    | "--dry-run" :: tl | "-n" :: tl -> dry_run := true; parse tl
    | "--json" :: tl -> json := true; parse tl
    | "--workspace" :: tl -> workspace := true; parse tl
    | "--target" :: v :: tl -> target_triple := Some v; parse tl
    | "--target" :: [] -> cargo_fail "option `--target` requires a value"
    | tok :: tl when starts_with ~prefix:"--target=" tok -> target_triple := Some (String.sub tok 9 (String.length tok - 9)); parse tl
    | "-p" :: v :: tl | "--package" :: v :: tl -> package_name := Some v; parse tl
    | ("-p" | "--package") :: [] -> cargo_fail "option `-p`/`--package` requires a value"
    | tok :: tl when starts_with ~prefix:"--package=" tok -> package_name := Some (String.sub tok 10 (String.length tok - 10)); parse tl
    | ("-q" | "--quiet" | "-v" | "--verbose" | "--offline" | "--locked" | "--frozen") :: tl -> parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> cargo_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: _ -> cargo_fail (Printf.sprintf "unexpected argument `%s`" tok)
  in
  parse args;
  let base_dir = match !manifest with Some m -> dirname m | None -> "." in
  let target = match !target_dir with
    | Some t -> t
    | None -> join_path base_dir "target"
  in
  let target =
    match !target_triple with
    | Some t -> join_path target t
    | None -> target
  in
  let target =
    match !package_name with
    | Some pkg -> join_path target pkg
    | None -> target
  in
  let targets =
    if !doc then [ join_path target "doc" ]
    else if !release then [ join_path target "release" ]
    else match !profile with
      | Some p -> [ join_path target p ]
      | None -> [ target ]
  in
  let _ = !workspace in
  let removed = ref [] in
  List.iter
    (fun t ->
       if exists t then begin
         if !dry_run then removed := !removed @ [ t ]
         else begin
           (try Xcli_util.remove_tree t with _ -> ());
           removed := !removed @ [ t ]
         end
       end)
    targets;
  if !json then
    print_string (json_object [ ("ok", json_bool true); ("dry_run", json_bool !dry_run); ("removed", json_strings !removed) ])
  else if !dry_run then List.iter (fun t -> Printf.printf "would remove %s\n" t) !removed
  else List.iter (fun t -> Printf.printf "Removed %s\n" t) !removed;
  exit 0

(* ---- cargo tree (native) ------------------------------------------------ *)

let cargo_tree args =
  let depth = ref (-1) in
  let manifest = ref None in
  let no_deps = ref false in
  let json = ref false in
  let charset = ref "utf8" in
  let prefix = ref "indent" in
  let format_str = ref "{p}" in
  let edges = ref "normal" in
  let invert = ref None in
  let prune = ref None in
  let target = ref "" in
  let package = ref None in
  let exclude = ref "" in
  let workspace = ref false in
  let no_dedupe = ref false in
  let all_features = ref false in
  let no_default_features = ref false in
  let features = ref "" in
  let duplicates_only = ref false in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.cargo_cmd_help "tree"); exit 0
    | "--depth" :: v :: tl -> (
        match parse_int_opt v with
        | Some n when n >= 0 -> depth := n; parse tl
        | _ -> cargo_fail (Printf.sprintf "invalid --depth value `%s`" v))
    | "--depth" :: [] -> cargo_fail "option `--depth` requires a value"
    | tok :: tl when starts_with ~prefix:"--depth=" tok -> (
        match parse_int_opt (String.sub tok 8 (String.length tok - 8)) with
        | Some n when n >= 0 -> depth := n; parse tl
        | _ -> cargo_fail (Printf.sprintf "invalid --depth value `%s`" (String.sub tok 8 (String.length tok - 8))))
    | "--manifest-path" :: v :: tl -> manifest := Some v; parse tl
    | "--manifest-path" :: [] -> cargo_fail "option `--manifest-path` requires a value"
    | tok :: tl when starts_with ~prefix:"--manifest-path=" tok -> manifest := Some (String.sub tok 16 (String.length tok - 16)); parse tl
    | "--no-deps" :: tl -> no_deps := true; parse tl
    | "--json" :: tl -> json := true; parse tl
    | "--charset" :: v :: tl -> charset := v; parse tl
    | "--charset" :: [] -> cargo_fail "option `--charset` requires a value"
    | tok :: tl when starts_with ~prefix:"--charset=" tok -> charset := String.sub tok 10 (String.length tok - 10); parse tl
    | "--prefix" :: v :: tl -> prefix := v; parse tl
    | "--prefix" :: [] -> cargo_fail "option `--prefix` requires a value"
    | tok :: tl when starts_with ~prefix:"--prefix=" tok -> prefix := String.sub tok 9 (String.length tok - 9); parse tl
    | "--format" :: v :: tl -> format_str := v; parse tl
    | "--format" :: [] -> cargo_fail "option `--format` requires a value"
    | tok :: tl when starts_with ~prefix:"--format=" tok -> format_str := String.sub tok 9 (String.length tok - 9); parse tl
    | "-f" :: v :: tl -> format_str := v; parse tl
    | "-f" :: [] -> cargo_fail "option `-f` requires a value"
    | "--edges" :: v :: tl -> edges := v; parse tl
    | "--edges" :: [] -> cargo_fail "option `--edges` requires a value"
    | tok :: tl when starts_with ~prefix:"--edges=" tok -> edges := String.sub tok 8 (String.length tok - 8); parse tl
    | "-e" :: v :: tl -> edges := v; parse tl
    | "-e" :: [] -> cargo_fail "option `-e` requires a value"
    | "--invert" :: v :: tl -> invert := Some v; parse tl
    | "--invert" :: [] -> cargo_fail "option `--invert` requires a value"
    | tok :: tl when starts_with ~prefix:"--invert=" tok -> invert := Some (String.sub tok 9 (String.length tok - 9)); parse tl
    | "-i" :: v :: tl -> invert := Some v; parse tl
    | "-i" :: [] -> cargo_fail "option `-i` requires a value"
    | "--prune" :: v :: tl -> prune := Some v; parse tl
    | "--prune" :: [] -> cargo_fail "option `--prune` requires a value"
    | tok :: tl when starts_with ~prefix:"--prune=" tok -> prune := Some (String.sub tok 8 (String.length tok - 8)); parse tl
    | "--target" :: v :: tl -> target := v; parse tl
    | "--target" :: [] -> cargo_fail "option `--target` requires a value"
    | tok :: tl when starts_with ~prefix:"--target=" tok -> target := String.sub tok 9 (String.length tok - 9); parse tl
    | "--package" :: v :: tl | "-p" :: v :: tl -> package := Some v; parse tl
    | ("--package" | "-p") :: [] -> cargo_fail "option `-p`/`--package` requires a value"
    | tok :: tl when starts_with ~prefix:"--package=" tok -> package := Some (String.sub tok 10 (String.length tok - 10)); parse tl
    | "--exclude" :: v :: tl -> exclude := v; parse tl
    | "--exclude" :: [] -> cargo_fail "option `--exclude` requires a value"
    | tok :: tl when starts_with ~prefix:"--exclude=" tok -> exclude := String.sub tok 10 (String.length tok - 10); parse tl
    | "--workspace" :: tl -> workspace := true; parse tl
    | "--no-dedupe" :: tl -> no_dedupe := true; parse tl
    | "--all-features" :: tl -> all_features := true; parse tl
    | "--no-default-features" :: tl -> no_default_features := true; parse tl
    | "--features" :: v :: tl -> features := v; parse tl
    | "--features" :: [] -> cargo_fail "option `--features` requires a value"
    | tok :: tl when starts_with ~prefix:"--features=" tok -> features := String.sub tok 11 (String.length tok - 11); parse tl
    | "-F" :: v :: tl -> features := v; parse tl
    | "-F" :: [] -> cargo_fail "option `-F` requires a value"
    | "-d" :: tl -> duplicates_only := true; parse tl
    | "--duplicates" :: tl -> duplicates_only := true; parse tl
    | ("-q" | "--quiet" | "-v" | "--verbose" | "--offline" | "--locked" | "--frozen" | "--color") :: tl -> parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> cargo_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: _ -> cargo_fail (Printf.sprintf "unexpected argument `%s`" tok)
  in
  parse args;
  let _ = (!charset, !prefix, !format_str, !edges, !invert, !prune, !target, !package, !exclude, !workspace, !no_dedupe, !all_features, !no_default_features, !features, !duplicates_only) in
  let mpath = manifest_path_of !manifest in
  match read_manifest mpath with
  | Error msg ->
      if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
      else Printf.eprintf "x cargo tree: %s\n" msg;
      exit 1
  | Ok ct ->
      let lock = read_lock mpath in
      let root_label = Printf.sprintf "%s v%s" ct.ct_name ct.ct_version in
      let deps = if !no_deps then [] else ct.ct_deps in
      let find_lock name =
        List.find_opt (fun (p : lock_pkg) -> p.lp_name = name) lock
      in
      let children_of name =
        match find_lock name with
        | Some p ->
            List.filter_map
              (fun d ->
                 let dn = match String.index_opt d ' ' with Some i -> String.sub d 0 i | None -> d in
                 match find_lock dn with
                 | Some dp -> Some (dp.lp_name, dp.lp_version, dp.lp_deps)
                 | None -> Some (dn, "", []))
              p.lp_deps
        | None -> []
      in
      let lines = ref [] in
      let tree_json = ref [] in
      lines := [ root_label ];
      tree_json := [ json_object [ ("name", json_string ct.ct_name); ("version", json_string ct.ct_version); ("depth", json_int 0) ] ];
      if !depth <> 0 then begin
        let n = List.length deps in
        List.iteri
          (fun i (d : dep_spec) ->
             let last = i = n - 1 in
             let branch = if last then "└── " else "├── " in
             let ver =
               match find_lock d.d_name with
               | Some lp -> lp.lp_version
               | None -> if d.d_version = "*" then "" else semver_resolve d.d_version
             in
             let rec walk_child prefix name version level =
               lines := !lines @ [ prefix ^ (if version = "" then name else name ^ " v" ^ version) ];
               tree_json := !tree_json @ [ json_object [ ("name", json_string name); ("version", json_string version); ("depth", json_int level) ] ];
               if !depth < 0 || level < !depth then begin
                 let kids = children_of name in
                 let kn = List.length kids in
                 List.iteri
                   (fun j (cn, cv, _) ->
                      let clast = j = kn - 1 in
                      walk_child (prefix ^ (if clast then "    " else "│   ")) cn cv (level + 1))
                   kids
               end
             in
             walk_child (branch) d.d_name ver 1)
          deps
      end;
      if !json then
        print_string (json_object [ ("ok", json_bool true); ("root", json_string root_label); ("packages", json_array !tree_json) ])
      else List.iter (fun l -> Printf.printf "%s\n" l) !lines;
      exit 0

(* ---- cargo metadata (native) -------------------------------------------- *)

let cargo_metadata args =
  let manifest = ref None in
  let no_deps = ref false in
  let format_version = ref 1 in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.cargo_cmd_help "metadata"); exit 0
    | "--manifest-path" :: v :: tl -> manifest := Some v; parse tl
    | "--manifest-path" :: [] -> cargo_fail "option `--manifest-path` requires a value"
    | tok :: tl when starts_with ~prefix:"--manifest-path=" tok -> manifest := Some (String.sub tok 16 (String.length tok - 16)); parse tl
    | "--no-deps" :: tl -> no_deps := true; parse tl
    | "--format-version" :: v :: tl -> (
        match parse_int_opt v with
        | Some n when n = 1 -> format_version := n; parse tl
        | _ -> cargo_fail (Printf.sprintf "unsupported --format-version `%s` (expected 1)" v))
    | "--format-version" :: [] -> cargo_fail "option `--format-version` requires a value"
    | tok :: tl when starts_with ~prefix:"--format-version=" tok -> (
        let v = String.sub tok 17 (String.length tok - 17) in
        match parse_int_opt v with
        | Some n when n = 1 -> format_version := n; parse tl
        | _ -> cargo_fail (Printf.sprintf "unsupported --format-version `%s` (expected 1)" v))
    | "--all-features" :: tl -> parse tl
    | "--no-default-features" :: tl -> parse tl
    | "--features" :: _ :: tl -> parse tl
    | "--features" :: [] -> cargo_fail "option `--features` requires a value"
    | tok :: tl when starts_with ~prefix:"--features=" tok -> parse tl
    | "-F" :: _ :: tl -> parse tl
    | "-F" :: [] -> cargo_fail "option `-F` requires a value"
    | "--filter-platform" :: _ :: tl -> parse tl
    | "--filter-platform" :: [] -> cargo_fail "option `--filter-platform` requires a value"
    | tok :: tl when starts_with ~prefix:"--filter-platform=" tok -> parse tl
    | "--color" :: _ :: tl -> parse tl
    | "--color" :: [] -> cargo_fail "option `--color` requires a value"
    | tok :: tl when starts_with ~prefix:"--color=" tok -> parse tl
    | ("-q" | "--quiet" | "-v" | "--verbose" | "--offline" | "--locked" | "--frozen") :: tl -> parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> cargo_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: _ -> cargo_fail (Printf.sprintf "unexpected argument `%s`" tok)
  in
  parse args;
  let _ = !format_version in
  let mpath = manifest_path_of !manifest in
  match read_manifest mpath with
  | Error msg ->
      Printf.eprintf "x cargo metadata: %s\n" msg;
      exit 1
  | Ok ct ->
      let abs_manifest = Xcli_util.absolute_posix mpath in
      let root_dir = dirname abs_manifest in
      let target_dir = join_path root_dir "target" in
      let lock = read_lock mpath in
      let root_pkg =
        json_object
          [ ("name", json_string ct.ct_name);
            ("version", json_string ct.ct_version);
            ("edition", json_string ct.ct_edition);
            ("manifest_path", json_string abs_manifest);
            ("description", if ct.ct_description = "" then "null" else json_string ct.ct_description);
            ("license", if ct.ct_license = "" then "null" else json_string ct.ct_license);
            ("dependencies",
             json_array
               (List.map
                  (fun (d : dep_spec) ->
                     json_object
                       [ ("name", json_string d.d_name);
                         ("req", json_string d.d_version);
                         ("kind", if d.d_kind = "normal" then "null" else json_string d.d_kind);
                         ("features", json_strings d.d_features);
                         ("path", if d.d_path = "" then "null" else json_string d.d_path);
                         ("optional", json_bool d.d_optional) ])
                  ct.ct_deps)) ]
      in
      let dep_pkgs =
        if !no_deps then []
        else
          List.map
            (fun (d : dep_spec) ->
               let ver =
                 match List.find_opt (fun (p : lock_pkg) -> p.lp_name = d.d_name) lock with
                 | Some lp -> lp.lp_version
                 | None -> if d.d_version = "*" then "0.0.0" else semver_resolve d.d_version
               in
               json_object
                 [ ("name", json_string d.d_name); ("version", json_string ver);
                   ("source", if d.d_path <> "" then "null" else json_string lock_source);
                   ("manifest_path", if d.d_path <> "" then json_string (join_path root_dir (join_path d.d_path "Cargo.toml")) else "null") ])
            ct.ct_deps
      in
      let resolve_nodes =
        json_array
          ([ json_object
               [ ("id", json_string (Printf.sprintf "%s %s (path+file://%s)" ct.ct_name ct.ct_version root_dir));
                 ("dependencies",
                  json_array
                    (List.map
                       (fun (d : dep_spec) ->
                          let ver = match List.find_opt (fun (p : lock_pkg) -> p.lp_name = d.d_name) lock with Some lp -> lp.lp_version | None -> "0.0.0" in
                          json_string (Printf.sprintf "%s %s (registry+https://github.com/rust-lang/crates.io-index)" d.d_name ver))
                       ct.ct_deps)) ] ]
           @ List.map
               (fun (d : dep_spec) ->
                  let ver = match List.find_opt (fun (p : lock_pkg) -> p.lp_name = d.d_name) lock with Some lp -> lp.lp_version | None -> "0.0.0" in
                  json_object
                    [ ("id", json_string (Printf.sprintf "%s %s (registry+https://github.com/rust-lang/crates.io-index)" d.d_name ver));
                      ("dependencies", json_array []) ])
               ct.ct_deps)
      in
      print_string
        (json_object
           [ ("packages", json_array (root_pkg :: dep_pkgs));
             ("workspace_members", json_strings [ Printf.sprintf "%s %s (path+file://%s)" ct.ct_name ct.ct_version root_dir ]);
             ("workspace_root", json_string root_dir);
             ("target_directory", json_string target_dir);
             ("version", json_int 1);
             ("resolve", json_object [ ("nodes", resolve_nodes) ]) ]);
      exit 0

(* ---- cargo pkg (native local manifest + lockfile workflow) -------------- *)

let toml_escape s =
  let b = Buffer.create (String.length s) in
  String.iter (fun c -> if c = '"' then Buffer.add_string b "\\\"" else if c = '\\' then Buffer.add_string b "\\\\" else Buffer.add_char b c) s;
  Buffer.contents b

let render_cargo_toml (ct : cargo_toml) =
  let b = Buffer.create 256 in
  Buffer.add_string b "[package]\n";
  Buffer.add_string b (Printf.sprintf "name = \"%s\"\n" (toml_escape ct.ct_name));
  Buffer.add_string b (Printf.sprintf "version = \"%s\"\n" (toml_escape ct.ct_version));
  Buffer.add_string b (Printf.sprintf "edition = \"%s\"\n" (toml_escape ct.ct_edition));
  if ct.ct_description <> "" then Buffer.add_string b (Printf.sprintf "description = \"%s\"\n" (toml_escape ct.ct_description));
  if ct.ct_license <> "" then Buffer.add_string b (Printf.sprintf "license = \"%s\"\n" (toml_escape ct.ct_license));
  let emit_section header kind =
    let ds = List.filter (fun (d : dep_spec) -> d.d_kind = kind) ct.ct_deps in
    if ds <> [] then begin
      Buffer.add_string b ("\n" ^ header ^ "\n");
      List.iter
        (fun (d : dep_spec) ->
           let parts = ref [] in
           if d.d_path <> "" then parts := !parts @ [ Printf.sprintf "path = \"%s\"" (toml_escape d.d_path) ]
           else if d.d_git <> "" then parts := !parts @ [ Printf.sprintf "git = \"%s\"" (toml_escape d.d_git) ]
           else parts := !parts @ [ Printf.sprintf "version = \"%s\"" (toml_escape d.d_version) ];
           if d.d_features <> [] then
             parts := !parts @ [ "features = [" ^ String.concat ", " (List.map (fun f -> "\"" ^ toml_escape f ^ "\"") d.d_features) ^ "]" ];
           if d.d_optional then parts := !parts @ [ "optional = true" ];
           if List.length !parts = 1 && d.d_path = "" && d.d_git = "" && d.d_features = [] && not d.d_optional then
             Buffer.add_string b (Printf.sprintf "%s = \"%s\"\n" d.d_name (toml_escape d.d_version))
           else
             Buffer.add_string b (Printf.sprintf "%s = { %s }\n" d.d_name (String.concat ", " !parts)))
        ds
    end
  in
  emit_section "[dependencies]" "normal";
  emit_section "[dev-dependencies]" "dev";
  emit_section "[build-dependencies]" "build";
  if ct.ct_deps = [] then Buffer.add_string b "\n[dependencies]\n";
  Buffer.contents b

let split_name_version spec =
  match String.index_opt spec '@' with
  | Some i -> (String.sub spec 0 i, String.sub spec (i + 1) (String.length spec - i - 1))
  | None -> (spec, "*")

let pkg_add args =
  let manifest = ref None in
  let dev = ref false in
  let build = ref false in
  let features = ref [] in
  let path_dep = ref "" in
  let git_dep = ref "" in
  let json = ref false in
  let spec = ref None in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.cargo_cmd_help "pkg add"); exit 0
    | "--dev" :: tl -> dev := true; parse tl
    | "--build" :: tl -> build := true; parse tl
    | "--features" :: v :: tl -> features := parse_toml_array ("[" ^ v ^ "]"); parse tl
    | "--features" :: [] -> cargo_fail "option `--features` requires a value"
    | tok :: tl when starts_with ~prefix:"--features=" tok -> features := parse_toml_array ("[" ^ String.sub tok 11 (String.length tok - 11) ^ "]"); parse tl
    | "--path" :: v :: tl -> path_dep := v; parse tl
    | "--path" :: [] -> cargo_fail "option `--path` requires a value"
    | "--git" :: v :: tl -> git_dep := v; parse tl
    | "--git" :: [] -> cargo_fail "option `--git` requires a value"
    | "--manifest-path" :: v :: tl -> manifest := Some v; parse tl
    | "--manifest-path" :: [] -> cargo_fail "option `--manifest-path` requires a value"
    | tok :: tl when starts_with ~prefix:"--manifest-path=" tok -> manifest := Some (String.sub tok 16 (String.length tok - 16)); parse tl
    | "--json" :: tl -> json := true; parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> cargo_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> (match !spec with None -> spec := Some tok; parse tl | Some _ -> cargo_fail (Printf.sprintf "unexpected argument `%s`" tok))
  in
  parse args;
  if !dev && !build then cargo_fail "cannot specify both --dev and --build";
  let spec = match !spec with Some s -> s | None -> cargo_fail "missing dependency name" in
  let name, version = split_name_version spec in
  if name = "" then cargo_fail "empty dependency name";
  let mpath = manifest_path_of !manifest in
  match read_manifest mpath with
  | Error msg ->
      if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
      else Printf.eprintf "x cargo pkg add: %s\n" msg;
      exit 1
  | Ok ct ->
      let kind = if !dev then "dev" else if !build then "build" else "normal" in
      let dep =
        { d_name = name; d_version = version; d_features = !features; d_optional = false;
          d_path = !path_dep; d_git = !git_dep; d_kind = kind }
      in
      let deps = List.filter (fun (d : dep_spec) -> not (d.d_name = name && d.d_kind = kind)) ct.ct_deps @ [ dep ] in
      let ct2 = { ct with ct_deps = deps } in
      (try write_file mpath (render_cargo_toml ct2) with Sys_error msg -> fail_io ~cmd:"cargo" msg);
      let lock = read_lock mpath in
      let resolved = if version = "*" then "0.1.0" else semver_resolve version in
      let lock = List.filter (fun (p : lock_pkg) -> p.lp_name <> name) lock in
      let lock =
        if !path_dep <> "" then lock
        else lock @ [ { lp_name = name; lp_version = resolved; lp_source = (if !git_dep <> "" then "git+" ^ !git_dep else lock_source); lp_checksum = (if !git_dep <> "" then "" else lock_checksum name resolved); lp_deps = [] } ]
      in
      (try write_lock mpath lock with Sys_error msg -> fail_io ~cmd:"cargo" msg);
      if !json then
        print_string (json_object [ ("ok", json_bool true); ("added", json_string name); ("version", json_string resolved); ("kind", json_string kind); ("manifest", json_string mpath) ])
      else Printf.printf "Adding %s v%s to %s (%s)\n" name resolved mpath kind;
      exit 0

let pkg_remove args =
  let manifest = ref None in
  let json = ref false in
  let name = ref None in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.cargo_cmd_help "pkg remove"); exit 0
    | "--manifest-path" :: v :: tl -> manifest := Some v; parse tl
    | "--manifest-path" :: [] -> cargo_fail "option `--manifest-path` requires a value"
    | tok :: tl when starts_with ~prefix:"--manifest-path=" tok -> manifest := Some (String.sub tok 16 (String.length tok - 16)); parse tl
    | "--json" :: tl -> json := true; parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> cargo_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> (match !name with None -> name := Some tok; parse tl | Some _ -> cargo_fail (Printf.sprintf "unexpected argument `%s`" tok))
  in
  parse args;
  let name = match !name with Some n -> n | None -> cargo_fail "missing dependency name" in
  let mpath = manifest_path_of !manifest in
  match read_manifest mpath with
  | Error msg ->
      if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
      else Printf.eprintf "x cargo pkg remove: %s\n" msg;
      exit 1
  | Ok ct ->
      let before = List.length ct.ct_deps in
      let deps = List.filter (fun (d : dep_spec) -> d.d_name <> name) ct.ct_deps in
      if List.length deps = before then begin
        let msg = Printf.sprintf "dependency `%s` not found in %s" name mpath in
        if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
        else Printf.eprintf "x cargo pkg remove: %s\n" msg;
        exit 1
      end;
      (try write_file mpath (render_cargo_toml { ct with ct_deps = deps }) with Sys_error msg -> fail_io ~cmd:"cargo" msg);
      let lock = read_lock mpath in
      let lock = List.filter (fun (p : lock_pkg) -> p.lp_name <> name) lock in
      (try write_lock mpath lock with Sys_error msg -> fail_io ~cmd:"cargo" msg);
      if !json then print_string (json_object [ ("ok", json_bool true); ("removed", json_string name) ])
      else Printf.printf "Removing %s\n" name;
      exit 0

let pkg_update args =
  let manifest = ref None in
  let json = ref false in
  let name = ref None in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.cargo_cmd_help "pkg update"); exit 0
    | "--manifest-path" :: v :: tl -> manifest := Some v; parse tl
    | "--manifest-path" :: [] -> cargo_fail "option `--manifest-path` requires a value"
    | tok :: tl when starts_with ~prefix:"--manifest-path=" tok -> manifest := Some (String.sub tok 16 (String.length tok - 16)); parse tl
    | "--json" :: tl -> json := true; parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> cargo_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> (match !name with None -> name := Some tok; parse tl | Some _ -> cargo_fail (Printf.sprintf "unexpected argument `%s`" tok))
  in
  parse args;
  let mpath = manifest_path_of !manifest in
  match read_manifest mpath with
  | Error msg ->
      if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
      else Printf.eprintf "x cargo pkg update: %s\n" msg;
      exit 1
  | Ok ct ->
      let lock = read_lock mpath in
      let updated = ref [] in
      let lock =
        List.map
          (fun (p : lock_pkg) ->
             let target =
               match List.find_opt (fun (d : dep_spec) -> d.d_name = p.lp_name) ct.ct_deps with
               | Some d when d.d_path = "" && d.d_git = "" -> Some (semver_resolve d.d_version)
               | _ -> None
             in
             match target with
             | Some v when v <> p.lp_version && (!name = None || !name = Some p.lp_name) ->
                 updated := !updated @ [ Printf.sprintf "%s %s -> %s" p.lp_name p.lp_version v ];
                 { p with lp_version = v; lp_checksum = lock_checksum p.lp_name v }
             | _ -> p)
          lock
      in
      (try write_lock mpath lock with Sys_error msg -> fail_io ~cmd:"cargo" msg);
      if !json then
        print_string (json_object [ ("ok", json_bool true); ("updated", json_strings !updated); ("packages", json_int (List.length lock)) ])
      else if !updated = [] then Printf.printf "All packages are up to date.\n"
      else List.iter (fun u -> Printf.printf "Updating %s\n" u) !updated;
      exit 0

let pkg_search args =
  let manifest = ref None in
  let json = ref false in
  let query = ref None in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.cargo_cmd_help "pkg search"); exit 0
    | "--manifest-path" :: v :: tl -> manifest := Some v; parse tl
    | "--manifest-path" :: [] -> cargo_fail "option `--manifest-path` requires a value"
    | tok :: tl when starts_with ~prefix:"--manifest-path=" tok -> manifest := Some (String.sub tok 16 (String.length tok - 16)); parse tl
    | "--json" :: tl -> json := true; parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> cargo_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> (match !query with None -> query := Some tok; parse tl | Some _ -> cargo_fail (Printf.sprintf "unexpected argument `%s`" tok))
  in
  parse args;
  let query = match !query with Some q -> q | None -> cargo_fail "missing search query" in
  let q = String.lowercase_ascii query in
  let mpath = manifest_path_of !manifest in
  let ct = match read_manifest mpath with Ok c -> c | Error _ -> { ct_name = ""; ct_version = ""; ct_edition = ""; ct_description = ""; ct_license = ""; ct_deps = []; ct_has_lib = false; ct_has_bin = false } in
  let lock = read_lock mpath in
  let hits = ref [] in
  List.iter
    (fun (d : dep_spec) ->
       if contains ~sub:q (String.lowercase_ascii d.d_name) then
         let ver = match List.find_opt (fun (p : lock_pkg) -> p.lp_name = d.d_name) lock with Some lp -> lp.lp_version | None -> d.d_version in
         hits := !hits @ [ (d.d_name, ver, "Cargo.toml") ])
    ct.ct_deps;
  List.iter
    (fun (p : lock_pkg) ->
       if contains ~sub:q (String.lowercase_ascii p.lp_name) && not (List.exists (fun (n, _, _) -> n = p.lp_name) !hits) then
         hits := !hits @ [ (p.lp_name, p.lp_version, "Cargo.lock") ])
    lock;
  if !json then
    print_string
      (json_object
         [ ("ok", json_bool true); ("query", json_string query);
           ("results",
            json_array
              (List.map (fun (n, v, src) -> json_object [ ("name", json_string n); ("version", json_string v); ("source", json_string src) ]) !hits)) ])
  else if !hits = [] then Printf.printf "no packages matching `%s` in local manifest or lockfile\n" query
  else List.iter (fun (n, v, src) -> Printf.printf "%s = \"%s\"  (%s)\n" n v src) !hits;
  exit 0

(* Minimal deterministic ustar writer for `cargo pkg publish`. *)
let tar_header name size =
  let hdr = Bytes.make 512 '\000' in
  let put off s = Bytes.blit_string s 0 hdr off (min (String.length s) (512 - off)) in
  let put_octal off width value =
    let s = Printf.sprintf "%0*o" (width - 1) value in
    put off s;
    Bytes.set hdr (off + width - 1) '\000'
  in
  let name = if String.length name > 100 then String.sub name 0 100 else name in
  put 0 name;
  put_octal 100 8 0o644;
  put_octal 108 8 0;
  put_octal 116 8 0;
  put_octal 124 12 size;
  put_octal 136 12 0;
  Bytes.set hdr 156 '0';
  put 257 "ustar";
  Bytes.set hdr 263 '0';
  put 265 "root";
  put 297 "root";
  let sum = ref 0 in
  for i = 0 to 511 do
    sum := !sum + Char.code (Bytes.get hdr i)
  done;
  let chk = Printf.sprintf "%06o" !sum in
  put 148 chk;
  Bytes.set hdr 154 '\000';
  Bytes.set hdr 155 ' ';
  Bytes.to_string hdr

let tar_add buf name data =
  Buffer.add_string buf (tar_header name (String.length data));
  Buffer.add_string buf data;
  let pad = (512 - (String.length data mod 512)) mod 512 in
  Buffer.add_string buf (String.make pad '\000')

let rec collect_files root rel acc =
  let dir = if rel = "" then root else join_path root rel in
  match (try Some (Sys.readdir dir) with Sys_error _ -> None) with
  | None -> acc
  | Some entries ->
      Array.sort String.compare entries;
      Array.fold_left
        (fun acc name ->
           let r = if rel = "" then name else rel ^ "/" ^ name in
           let full = join_path root r in
           if is_dir full then
             if name = "target" || name = ".git" then acc else collect_files root r acc
           else acc @ [ r ])
        acc entries

let pkg_publish args =
  let manifest = ref None in
  let dry_run = ref false in
  let json = ref false in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string (Xcli_toolchain_help.cargo_cmd_help "pkg publish"); exit 0
    | "--dry-run" :: tl -> dry_run := true; parse tl
    | "--manifest-path" :: v :: tl -> manifest := Some v; parse tl
    | "--manifest-path" :: [] -> cargo_fail "option `--manifest-path` requires a value"
    | tok :: tl when starts_with ~prefix:"--manifest-path=" tok -> manifest := Some (String.sub tok 16 (String.length tok - 16)); parse tl
    | "--json" :: tl -> json := true; parse tl
    | ("--allow-dirty" | "--no-verify") :: tl -> parse tl
    | tok :: _ when starts_with ~prefix:"-" tok -> cargo_fail (Printf.sprintf "unknown option `%s`" tok)
    | tok :: _ -> cargo_fail (Printf.sprintf "unexpected argument `%s`" tok)
  in
  parse args;
  let mpath = manifest_path_of !manifest in
  match read_manifest mpath with
  | Error msg ->
      if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg) ])
      else Printf.eprintf "x cargo pkg publish: %s\n" msg;
      exit 1
  | Ok ct ->
      let problems = ref [] in
      if ct.ct_name = "" then problems := !problems @ [ "missing package.name" ];
      if ct.ct_version = "" then problems := !problems @ [ "missing package.version" ];
      if ct.ct_description = "" then problems := !problems @ [ "missing package.description" ];
      if ct.ct_license = "" then problems := !problems @ [ "missing package.license" ];
      if !problems <> [] then begin
        let msg = String.concat "; " !problems in
        if !json then print_string (json_object [ ("ok", json_bool false); ("error", json_string msg); ("problems", json_strings !problems) ])
        else Printf.eprintf "x cargo pkg publish: manifest validation failed: %s\n" msg;
        exit 1
      end;
      let root = dirname mpath in
      let files = collect_files root "" [] in
      let crate_name = Printf.sprintf "%s-%s.crate" ct.ct_name ct.ct_version in
      let pkg_dir = join_path (join_path root "target") "package" in
      let crate_path = join_path pkg_dir crate_name in
      let prefix = Printf.sprintf "%s-%s/" ct.ct_name ct.ct_version in
      let buf = Buffer.create 4096 in
      List.iter
        (fun rel ->
           let data = try read_file (join_path root rel) with Sys_error _ -> "" in
           tar_add buf (prefix ^ rel) data)
        files;
      Buffer.add_string buf (String.make 1024 '\000');
      let archive = Buffer.contents buf in
      let digest = Xsha256.sha256_string archive in
      if not !dry_run then begin
        (try
           Xcli_util.mkdir_p pkg_dir;
           write_file crate_path archive;
           write_file (crate_path ^ ".sha256") (digest ^ "  " ^ crate_name ^ "\n")
         with Sys_error msg -> fail_io ~cmd:"cargo" msg)
      end;
      if !json then
        print_string
          (json_object
             [ ("ok", json_bool true); ("dry_run", json_bool !dry_run);
               ("name", json_string ct.ct_name); ("version", json_string ct.ct_version);
               ("files", json_int (List.length files)); ("crate", json_string crate_path);
               ("sha256", json_string digest) ])
      else begin
        Printf.printf "Packaging %s v%s (%d files)\n" ct.ct_name ct.ct_version (List.length files);
        if !dry_run then Printf.printf "Dry run: would write %s (sha256 %s)\n" crate_path digest
        else Printf.printf "Packaged %s (sha256 %s)\n" crate_path digest
      end;
      exit 0

let cargo_pkg args =
  match args with
  | [] | [ "-h" ] | [ "--help" ] -> print_string (Xcli_toolchain_help.cargo_cmd_help "pkg"); exit 0
  | sub :: rest -> (
      match sub with
      | "add" -> pkg_add rest
      | "remove" | "rm" -> pkg_remove rest
      | "update" -> pkg_update rest
      | "search" -> pkg_search rest
      | "publish" -> pkg_publish rest
      | tok when starts_with ~prefix:"-" tok -> cargo_fail (Printf.sprintf "unknown option `%s`" tok)
      | other -> cargo_fail (Printf.sprintf "unknown command `%s` (expected add, remove, update, search, or publish)" other))

(* ---- cargo dispatch ----------------------------------------------------- *)

let cargo_version args =
  List.iter (fun a ->
      if a = "-h" || a = "--help" then begin print_string (Xcli_toolchain_help.cargo_cmd_help "version"); exit 0 end
      else cargo_fail (Printf.sprintf "unexpected argument `%s`" a)) args;
  let prog = cargo_tool () in
  match which prog with
  | Some _ -> exit (forward_tool ~cmd:"cargo" ~tool:"cargo" ~env:"X_CARGO" prog [ "--version" ])
  | None ->
      print_string "cargo 1.99.1 (X toolchain baseline)\n";
      exit 0

let cargo_main args =
  match args with
  | [] -> print_string Xcli_toolchain_help.cargo_help; exit 0
  | ("-h" | "--help") :: _ -> print_string Xcli_toolchain_help.cargo_help; exit 0
  | ("-V" | "--version") :: _ -> exit (cargo_version [])
  | "help" :: [] -> print_string Xcli_toolchain_help.cargo_help; exit 0
  | "help" :: sub :: _ -> print_string (Xcli_toolchain_help.cargo_cmd_help sub); exit 0
  | "new" :: rest -> cargo_new ~is_init:false rest
  | "init" :: rest -> cargo_new ~is_init:true rest
  | "clean" :: rest -> cargo_clean rest
  | "tree" :: rest -> cargo_tree rest
  | "metadata" :: rest -> cargo_metadata rest
  | "pkg" :: rest -> cargo_pkg rest
  | "version" :: rest -> cargo_version rest
  | "fmt" :: rest ->
      if List.mem "--help" rest || List.mem "-h" rest then begin print_string (Xcli_toolchain_help.cargo_cmd_help "fmt"); exit 0 end;
      let prog = cargo_tool () in
      (match which prog with
       | Some _ -> exit (forward_tool ~cmd:"cargo" ~tool:"cargo" ~env:"X_CARGO" prog ("fmt" :: rest))
       | None ->
           let rf = rustfmt_tool () in
           let args2 = List.filter (fun a -> a <> "--check" && a <> "--all") rest in
           let check = List.mem "--check" rest in
           let args2 = if check then "--check" :: args2 else args2 in
           exit (forward_tool ~cmd:"cargo" ~tool:"rustfmt" ~env:"X_RUSTFMT" rf args2))
  | "clippy" :: rest | "lint" :: rest ->
      if List.mem "--help" rest || List.mem "-h" rest then begin print_string (Xcli_toolchain_help.cargo_cmd_help "clippy"); exit 0 end;
      let prog = clippy_tool () in
      exit (forward_tool ~cmd:"cargo" ~tool:"cargo clippy" ~env:"X_CLIPPY" prog ("clippy" :: rest))
  | sub :: rest -> (
      match sub with
      | "build" | "check" | "run" | "test" | "bench" | "doc" ->
          if List.mem "--help" rest || List.mem "-h" rest then begin
            print_string (Xcli_toolchain_help.cargo_cmd_help sub);
            exit 0
          end;
          let prog = cargo_tool () in
          exit (forward_tool ~cmd:"cargo" ~tool:"cargo" ~env:"X_CARGO" prog (sub :: rest))
      | tok when starts_with ~prefix:"-" tok -> cargo_fail (Printf.sprintf "unknown option `%s`" tok)
      | other ->
          cargo_fail
            (Printf.sprintf
               "unknown command `%s` (expected new, init, build, check, run, test, bench, doc, clean, fmt, clippy, tree, metadata, pkg, version, or help)"
               other))

(* ---- x rustc / x rustfmt / x clippy / x rustdoc ------------------------- *)


let rustc_main args =
  let json = ref false in
  let files = ref [] in
  let value_opts =
    [ "-o"; "--edition"; "--crate-type"; "--crate-name"; "--emit"; "-C";
      "--target"; "-L"; "--extern"; "--cfg"; "-A"; "-W"; "-D"; "-F";
      "--out-dir"; "--sysroot"; "-l" ]
  in
  let rec validate = function
    | [] -> ()
    | ("-h" | "--help") :: _ -> print_string Xcli_toolchain_help.rustc_help; exit 0
    | "--json" :: tl -> json := true; validate tl
    | tok :: [] when List.mem tok value_opts ->
        fail_usage ~cmd:"rustc" (Printf.sprintf "option `%s` requires a value" tok)
    | tok :: _ :: tl when List.mem tok value_opts -> validate tl
    | tok :: tl when starts_with ~prefix:"-" tok -> validate tl
    | tok :: tl -> files := !files @ [ tok ]; validate tl
  in
  validate args;
  if List.mem "-V" args || List.mem "--version" args then begin
    let prog = rustc_tool () in
    match which prog with
    | Some _ -> exit (forward_tool ~cmd:"rustc" ~tool:"rustc" ~env:"X_RUSTC" prog [ "--version" ])
    | None -> print_string "rustc 1.99.1 (X toolchain baseline)\n"; exit 0
  end;
  if !files = [] then fail_usage ~cmd:"rustc" "missing input file";
  let prog = rustc_tool () in
  let clean_args = List.filter (fun a -> a <> "--json") args in
  if !json then begin
    let line = command_line prog clean_args in
    let code = forward_tool ~cmd:"rustc" ~tool:"rustc" ~env:"X_RUSTC" prog clean_args in
    print_string (json_object [ ("ok", json_bool (code = 0)); ("command", json_string line); ("exit_code", json_int code) ]);
    exit code
  end;
  exit (forward_tool ~cmd:"rustc" ~tool:"rustc" ~env:"X_RUSTC" prog clean_args)


let rustfmt_main args =
  match args with
  | [] -> exit (forward_tool ~cmd:"rustfmt" ~tool:"rustfmt" ~env:"X_RUSTFMT" (rustfmt_tool ()) [])
  | ("-h" | "--help") :: _ -> print_string Xcli_toolchain_help.rustfmt_help; exit 0
  | _ -> exit (forward_tool ~cmd:"rustfmt" ~tool:"rustfmt" ~env:"X_RUSTFMT" (rustfmt_tool ()) args)


let clippy_main args =
  match args with
  | ("-h" | "--help") :: _ -> print_string Xcli_toolchain_help.clippy_help; exit 0
  | _ ->
      let prog = clippy_tool () in
      exit (forward_tool ~cmd:"clippy" ~tool:"cargo clippy" ~env:"X_CLIPPY" prog ("clippy" :: args))


let rustdoc_main args =
  match args with
  | [] -> fail_usage ~cmd:"rustdoc" "missing input file"
  | ("-h" | "--help") :: _ -> print_string Xcli_toolchain_help.rustdoc_help; exit 0
  | _ ->
      let json = List.mem "--json" args in
      let clean_args = List.filter (fun a -> a <> "--json") args in
      let prog = rustdoc_tool () in
      if json then begin
        let line = command_line prog clean_args in
        let code = forward_tool ~cmd:"rustdoc" ~tool:"rustdoc" ~env:"X_RUSTDOC" prog clean_args in
        print_string (json_object [ ("ok", json_bool (code = 0)); ("command", json_string line); ("exit_code", json_int code) ]);
        exit code
      end;
      exit (forward_tool ~cmd:"rustdoc" ~tool:"rustdoc" ~env:"X_RUSTDOC" prog clean_args)
