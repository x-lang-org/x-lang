(* `x clean`: remove the resolved XCACHE directory with safety checks. *)

let fail_usage msg =
  Printf.eprintf "x clean: %s\n%s\n" msg (Xcli_help.for_command "clean");
  exit 2

let absolute_native path =
  let abs =
    if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path
    else path
  in
  let rec strip s =
    let n = String.length s in
    if n > 1 && (s.[n - 1] = '/' || s.[n - 1] = '\\') then begin
      let q = String.sub s 0 (n - 1) in
      if q = "" || (String.length q = 2 && q.[1] = ':') then s else strip q
    end else s
  in
  strip abs

let normalize_for_compare path =
  let abs =
    if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path
    else path
  in
  let slashes = Xcli_util.normalize_slashes abs in
  let drive, rest =
    if String.length slashes >= 2 && slashes.[1] = ':' then
      ( String.sub slashes 0 2,
        String.sub slashes 2 (String.length slashes - 2) )
    else ("", slashes)
  in
  let is_abs = String.length rest > 0 && rest.[0] = '/' in
  let parts = String.split_on_char '/' rest in
  let stack = ref [] in
  List.iter
    (fun part ->
       match part with
       | "" | "." -> ()
       | ".." -> (
           match !stack with _ :: tl -> stack := tl | [] -> ())
       | seg -> stack := seg :: !stack)
    parts;
  let body = String.concat "/" (List.rev !stack) in
  let prefixed =
    match drive with
    | "" -> if is_abs then "/" ^ body else body
    | d -> d ^ "/" ^ body
  in
  let res =
    if prefixed = "" then "/"
    else if
      String.length prefixed > 1
      && prefixed.[String.length prefixed - 1] = '/'
      && not (String.length prefixed = 3 && prefixed.[1] = ':')
    then String.sub prefixed 0 (String.length prefixed - 1)
    else prefixed
  in
  if Sys.win32 then String.lowercase_ascii res else res

let is_root_like norm =
  norm = "" || norm = "/"
  || (String.length norm = 3 && norm.[1] = ':' && norm.[2] = '/')
  || (String.length norm = 2 && norm.[1] = ':')

let same_or_ancestor ancestor path =
  if ancestor = path then true
  else
    let prefix =
      if Xcli_util.has_suffix ~suffix:"/" ancestor then ancestor
      else ancestor ^ "/"
    in
    Xcli_util.has_prefix ~prefix path

let is_unsafe ~raw ~norm =
  let trimmed = String.trim raw in
  if trimmed = "" || trimmed = "." then true
  else if is_root_like norm then true
  else
    let refs =
      [ Sys.getcwd (); Lazy.force Xcli_env.root; Xcli_env.stdlib () ]
      |> List.map normalize_for_compare
    in
    List.exists (fun ref_path -> same_or_ancestor norm ref_path) refs

let main args =
  let dry_run = ref false in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ ->
        print_string (Xcli_help.for_command "clean");
        exit 0
    | ("--dry-run" | "-n") :: tl ->
        dry_run := true;
        parse tl
    | tok :: _ when String.length tok > 0 && tok.[0] = '-' ->
        fail_usage (Printf.sprintf "unknown option `%s`" tok)
    | tok :: _ -> fail_usage (Printf.sprintf "unexpected argument `%s`" tok)
  in
  parse args;
  let cache = Xcli_env.cache () in
  let norm = normalize_for_compare cache in
  if is_unsafe ~raw:cache ~norm then begin
    let shown =
      if String.trim cache = "" then "(empty)" else cache
    in
    Printf.eprintf "x clean: refusing to remove unsafe cache path `%s`\n"
      shown;
    2
  end else begin
    let path = absolute_native cache in
    match Xcli_util.lstat_kind path with
    | None ->
        Printf.printf "nothing to clean\n%!";
        0
    | Some `Dir ->
        if !dry_run then begin
          Printf.printf "would remove %s\n%!" path;
          0
        end else begin
          try
            Xcli_util.remove_tree path;
            Printf.printf "removed %s\n%!" path;
            0
          with
          | Unix.Unix_error (e, _, _) ->
              Printf.eprintf "x clean: failed to remove `%s`: %s\n" path
                (Unix.error_message e);
              1
          | Sys_error msg ->
              Printf.eprintf "x clean: failed to remove `%s`: %s\n" path msg;
              1
        end
    | Some `Link ->
        Printf.eprintf
          "x clean: cache path `%s` is a symbolic link; refusing to remove it\n"
          path;
        2
    | Some `Other ->
        Printf.eprintf "x clean: cache path `%s` is not a directory\n" path;
        2
  end
