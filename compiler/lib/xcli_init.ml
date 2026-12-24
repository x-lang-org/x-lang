(* `x init [dir]` and `x new <dir>`: scaffold a minimal X program. *)

type kind = Init | New

let cmd_of_kind = function Init -> "init" | New -> "new"

let main_source =
  "module main\n\nexport function main() {\n    print(\"hello, X\")\n}\n"

let fail_usage ~cmd msg =
  Printf.eprintf "x %s: %s\n%s\n" cmd msg (Xcli_help.for_command cmd);
  exit 2

let fail_io ~cmd msg =
  Printf.eprintf "x %s: %s\n" cmd msg;
  exit 2

let join_display dir name =
  if dir = "" || dir = "." then name
  else
    let n = String.length dir in
    if n > 0 && (dir.[n - 1] = '/' || dir.[n - 1] = '\\') then dir ^ name
    else Filename.concat dir name

let main ~kind args =
  let cmd = cmd_of_kind kind in
  let force = ref false in
  let target = ref None in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ ->
        print_string (Xcli_help.for_command cmd);
        exit 0
    | "--force" :: tl ->
        force := true;
        parse tl
    | tok :: _ when String.length tok > 0 && tok.[0] = '-' ->
        fail_usage ~cmd (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> (
        match !target with
        | None ->
            target := Some tok;
            parse tl
        | Some _ ->
            fail_usage ~cmd (Printf.sprintf "unexpected argument `%s`" tok))
  in
  parse args;
  let dir =
    match !target with
    | Some d -> d
    | None -> (
        match kind with
        | Init -> "."
        | New -> fail_usage ~cmd "missing directory")
  in
  if Xcli_util.exists dir then begin
    if not (Xcli_util.is_dir dir) then
      fail_io ~cmd (Printf.sprintf "`%s` exists and is not a directory" dir);
    let entries =
      try Sys.readdir dir with Sys_error msg -> fail_io ~cmd msg
    in
    if Array.length entries > 0 && not !force then
      fail_io ~cmd
        (Printf.sprintf
           "directory `%s` is not empty; use --force to write main.x anyway" dir)
  end else begin
    try Xcli_util.mkdir_p dir with
    | Unix.Unix_error (e, _, _) ->
        fail_io ~cmd
          (Printf.sprintf "cannot create directory `%s`: %s" dir
             (Unix.error_message e))
    | Sys_error msg ->
        fail_io ~cmd
          (Printf.sprintf "cannot create directory `%s`: %s" dir msg)
  end;
  let file_path = join_display dir "main.x" in
  let manifest_path = join_display dir "x.mod" in
  let module_name = Xcli_mod.default_module_name dir in
  let manifest_source =
    Xcli_mod.render ~path:module_name ~version:Xcli_env.version ()
  in
  (try Xcli_util.write_file file_path main_source with
   | Sys_error msg ->
       fail_io ~cmd (Printf.sprintf "cannot write `%s`: %s" file_path msg));
  (try Xcli_util.write_file manifest_path manifest_source with
   | Sys_error msg ->
       fail_io ~cmd (Printf.sprintf "cannot write `%s`: %s" manifest_path msg));
  Printf.printf "created %s\n" file_path;
  Printf.printf "created %s\n%!" manifest_path;
  0
