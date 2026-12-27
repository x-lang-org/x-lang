(* Shared filesystem, path and process helpers for the x CLI subcommands.
   Wave 2 helper module; no compiler logic lives here. *)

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

let exists path = try Sys.file_exists path with Sys_error _ -> false

let is_dir path =
  try Sys.file_exists path && Sys.is_directory path with Sys_error _ -> false

let is_file path =
  try Sys.file_exists path && not (Sys.is_directory path) with Sys_error _ -> false

(* First byte offset of [sub] inside [s], or None when [sub] is absent or
   empty.  Used by the diagnostic registry and tools that classify messages
   without external regex dependencies. *)
let find_substring ~sub s =
  let n = String.length s and m = String.length sub in
  if m = 0 || m > n then None
  else
    let rec loop i =
      if i + m > n then None
      else
        let rec same j =
          j >= m || (s.[i + j] = sub.[j] && same (j + 1))
        in
        if same 0 then Some i else loop (i + 1)
    in
    loop 0

let contains_substring ~sub s =
  match find_substring ~sub s with Some _ -> true | None -> false

let has_prefix ~prefix s =
  let n = String.length prefix in
  String.length s >= n && String.sub s 0 n = prefix

let has_suffix ~suffix s =
  let ns = String.length s and nf = String.length suffix in
  ns >= nf && String.sub s (ns - nf) nf = suffix

let strip_prefix ~prefix s =
  let n = String.length prefix in
  if String.length s >= n && String.sub s 0 n = prefix then
    Some (String.sub s n (String.length s - n))
  else None

let strip_suffix ~suffix s =
  let ns = String.length s and nf = String.length suffix in
  if ns >= nf && String.sub s (ns - nf) nf = suffix then
    Some (String.sub s 0 (ns - nf))
  else None

let normalize_slashes s =
  String.map (fun c -> if c = '\\' then '/' else c) s

let strip_trailing_seps path =
  let rec strip s =
    let n = String.length s in
    if n > 1 && (s.[n - 1] = '/' || s.[n - 1] = '\\') then
      let q = String.sub s 0 (n - 1) in
      if q = "" || (String.length q = 2 && q.[1] = ':') then s else strip q
    else s
  in
  strip path

(* Collapse empty and `.` segments and fold `..` for an absolute path.
   Relative paths are returned with their leading structure unchanged. *)
let collapse_path path =
  let p = normalize_slashes path in
  let drive =
    if String.length p >= 2 && p.[1] = ':' then String.sub p 0 2 else ""
  in
  let rest =
    if drive = "" then p else String.sub p 2 (String.length p - 2)
  in
  let is_abs = String.length rest > 0 && rest.[0] = '/' in
  let parts = String.split_on_char '/' rest in
  let stack = ref [] in
  List.iter
    (fun part ->
       match part with
       | "" | "." -> ()
       | ".." -> ( match !stack with _ :: tl -> stack := tl | [] -> ())
       | seg -> stack := seg :: !stack)
    parts;
  let body = String.concat "/" (List.rev !stack) in
  if drive <> "" then
    let base = if is_abs then drive ^ "/" else drive in
    if body = "" then base else base ^ body
  else if is_abs then "/" ^ body
  else body

(* Absolute path with `/` separators, collapsed segments and no trailing
   separator (except for filesystem roots such as `/` or `C:/`). *)
let absolute_posix path =
  let abs =
    if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path
    else path
  in
  collapse_path (normalize_slashes (strip_trailing_seps abs))

let ancestors_abs dir =
  let rec loop d acc =
    let parent = Filename.dirname d in
    if parent = d then List.rev (d :: acc) else loop parent (d :: acc)
  in
  loop dir []

let posix_basename p =
  let p = normalize_slashes p in
  match String.rindex_opt p '/' with
  | Some i -> String.sub p (i + 1) (String.length p - i - 1)
  | None -> p

let normalize_newlines s =
  let b = Buffer.create (String.length s) in
  let n = String.length s in
  let i = ref 0 in
  while !i < n do
    if s.[!i] = '\r' then begin
      Buffer.add_char b '\n';
      if !i + 1 < n && s.[!i + 1] = '\n' then incr i
    end else Buffer.add_char b s.[!i];
    incr i
  done;
  Buffer.contents b

(* Lines without a trailing empty element caused by a final newline, CR
   stripped.  Used for doc comments and module-name sniffing. *)
let split_lines text =
  let lines = String.split_on_char '\n' (normalize_newlines text) in
  match List.rev lines with
  | "" :: rest -> List.rev rest
  | _ -> lines

let trim_string s = String.trim s

let rec mkdir_p dir =
  if dir = "" || dir = "." || is_dir dir then ()
  else if exists dir then
    raise (Sys_error (Printf.sprintf "%s exists and is not a directory" dir))
  else begin
    let parent = Filename.dirname dir in
    if parent <> dir then mkdir_p parent;
    try Unix.mkdir dir 0o755 with
    | Unix.Unix_error (Unix.EEXIST, _, _) -> ()
  end

let lstat_kind path =
  try
    match (Unix.lstat path).Unix.st_kind with
    | Unix.S_DIR -> Some `Dir
    | Unix.S_LNK -> Some `Link
    | _ -> Some `Other
  with
  | Unix.Unix_error _ | Sys_error _ -> (
      try
        if Sys.file_exists path then
          Some (if Sys.is_directory path then `Dir else `Other)
        else None
      with _ -> None)

let unlink_retry path =
  let rec loop n =
    try Unix.unlink path with
    | Unix.Unix_error (Unix.ENOENT, _, _) -> ()
    | Unix.Unix_error (e, fn, arg) ->
        if n <= 0 then raise (Unix.Unix_error (e, fn, arg))
        else begin
          (try Unix.chmod path 0o666 with _ -> ());
          Unix.sleepf 0.05;
          loop (n - 1)
        end
  in
  loop 5

let rmdir_retry path =
  let rec loop n =
    try Unix.rmdir path with
    | Unix.Unix_error (Unix.ENOENT, _, _) -> ()
    | Unix.Unix_error (e, fn, arg) ->
        if n <= 0 then raise (Unix.Unix_error (e, fn, arg))
        else begin
          (try Unix.chmod path 0o777 with _ -> ());
          Unix.sleepf 0.05;
          loop (n - 1)
        end
  in
  loop 5

(* Remove a file, symlink, or directory tree without following symlinks at
   the top of any subtree. *)
let rec remove_tree path =
  match lstat_kind path with
  | None -> ()
  | Some `Dir ->
      let entries = Sys.readdir path in
      Array.iter (fun name -> remove_tree (Filename.concat path name)) entries;
      rmdir_retry path
  | Some _ -> unlink_retry path

let remove_tree_quiet path =
  let attempt () = try remove_tree path with _ -> () in
  attempt ();
  if exists path then begin
    (try Unix.sleepf 0.05 with _ -> ());
    attempt ()
  end

let make_temp_dir prefix =
  let p = Filename.temp_file prefix "" in
  (try Sys.remove p with _ -> ());
  Unix.mkdir p 0o700;
  p

(* Run [prog args] with captured stdout/stderr.  If [timeout] seconds elapse
   before the child exits, it is killed and [timed_out] is set.  [env] entries
   are overrides added to the inherited process environment (replacing any
   existing variable with the same name, case-insensitively on Windows). *)
type exec_result = {
  exit_code : int;
  stdout : string;
  stderr : string;
  timed_out : bool;
  duration_ms : int;
}

let env_entry_name entry =
  match String.index_opt entry '=' with
  | Some i -> String.sub entry 0 i
  | None -> entry

let same_env_name a b =
  if Sys.win32 then String.lowercase_ascii a = String.lowercase_ascii b
  else a = b

let environment_with (overrides : (string * string) list) =
  if overrides = [] then Unix.environment ()
  else begin
    let names = List.map fst overrides in
    let inherited =
      Array.to_list (Unix.environment ())
      |> List.filter (fun entry ->
             let name = env_entry_name entry in
             not (List.exists (same_env_name name) names))
    in
    Array.of_list
      (inherited @ List.map (fun (k, v) -> k ^ "=" ^ v) overrides)
  end

let run_capture ?(timeout = 120.0) ?(stdin_null = true)
    ?(env : (string * string) list = []) prog args =
  let out_path = Filename.temp_file "xcap" ".out" in
  let err_path = Filename.temp_file "xcap" ".err" in
  let cleanup () =
    (try Sys.remove out_path with _ -> ());
    (try Sys.remove err_path with _ -> ())
  in
  Fun.protect ~finally:cleanup (fun () ->
      let out_fd = Unix.openfile out_path [ Unix.O_WRONLY; Unix.O_TRUNC ] 0o600 in
      let err_fd = Unix.openfile err_path [ Unix.O_WRONLY; Unix.O_TRUNC ] 0o600 in
      let devnull = if Sys.win32 then "NUL" else "/dev/null" in
      let in_fd, close_in_fd =
        if stdin_null then
          match Unix.openfile devnull [ Unix.O_RDONLY ] 0 with
          | fd -> (fd, true)
          | exception _ -> (Unix.stdin, false)
        else (Unix.stdin, false)
      in
      let argv = Array.of_list (prog :: args) in
      let start = Unix.gettimeofday () in
      let pid =
        try
          if env = [] then Unix.create_process prog argv in_fd out_fd err_fd
          else
            Unix.create_process_env prog argv (environment_with env) in_fd
              out_fd err_fd
        with exn ->
          (try Unix.close out_fd with _ -> ());
          (try Unix.close err_fd with _ -> ());
          if close_in_fd then (try Unix.close in_fd with _ -> ());
          raise exn
      in
      (try Unix.close out_fd with _ -> ());
      (try Unix.close err_fd with _ -> ());
      if close_in_fd then (try Unix.close in_fd with _ -> ());
      let deadline = start +. timeout in
      let timed_out = ref false in
      let status =
        let rec wait () =
          match Unix.waitpid [ Unix.WNOHANG ] pid with
          | 0, _ ->
              if Unix.gettimeofday () >= deadline then begin
                timed_out := true;
                (try Unix.kill pid Sys.sigkill
                 with _ -> (try Unix.kill pid Sys.sigterm with _ -> ()));
                let rec drain n =
                  match Unix.waitpid [ Unix.WNOHANG ] pid with
                  | 0, _ ->
                      if n <= 0 then Unix.WEXITED 137
                      else begin
                        Unix.sleepf 0.02;
                        drain (n - 1)
                      end
                  | _, st -> st
                in
                drain 150
              end else begin
                Unix.sleepf 0.02;
                wait ()
              end
          | _, st -> st
        in
        wait ()
      in
      let exit_code =
        match status with
        | Unix.WEXITED c -> c
        | Unix.WSIGNALED s -> 128 + s
        | Unix.WSTOPPED s -> 128 + s
      in
      let duration_ms =
        max 0 (int_of_float (floor ((Unix.gettimeofday () -. start) *. 1000.0)))
      in
      let stdout = try read_file out_path with _ -> "" in
      let stderr = try read_file err_path with _ -> "" in
      { exit_code; stdout; stderr; timed_out = !timed_out; duration_ms })

let command_line prog args = String.concat " " (prog :: args)
