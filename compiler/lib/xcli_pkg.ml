(* Package pattern expansion for `x build`, `x test`, `x check` and `x vet`.

   Patterns:
     ./... or ...      every package under the nearest x.mod module root, or
                       all workspace modules when the nearest ancestor marker
                       is an x.work (whichever of x.mod / x.work is closer)
     ./dir/...         every package under dir
     . / ./dir / dir   direct .x files of one directory (non-recursive)
     path/to/file.x    a single .x file

   Directories named _build, .xcache, .git or starting with `.` or `_` are
   skipped while walking.  Results are POSIX-style paths relative to the
   current working directory, sorted and deduplicated. *)

let has_ellipsis s =
  let n = String.length s in
  let rec loop i =
    if i + 2 >= n then false
    else if s.[i] = '.' && s.[i + 1] = '.' && s.[i + 2] = '.' then true
    else loop (i + 1)
  in
  loop 0

let is_pattern_arg arg =
  has_ellipsis arg || arg = "."
  || Xcli_util.is_dir arg
  || (let n = String.length arg in
      n > 0 && (arg.[n - 1] = '/' || arg.[n - 1] = '\\'))

let split_components p =
  String.split_on_char '/' p
  |> List.filter (fun s -> s <> "" && s <> ".")

let split_root p =
  if String.length p >= 2 && p.[1] = ':' then
    let root = String.lowercase_ascii (String.sub p 0 2) in
    let rest = String.sub p 2 (String.length p - 2) in
    (root ^ "/", split_components rest)
  else if String.length p > 0 && p.[0] = '/' then ("/", split_components p)
  else ("", split_components p)

(* Relative path from [from] to [to_], both absolute.  Returns the
   normalized absolute target when the paths are on different roots. *)
let relpath ~from ~to_ =
  let from = Xcli_util.collapse_path (Xcli_util.normalize_slashes from) in
  let to_ = Xcli_util.collapse_path (Xcli_util.normalize_slashes to_) in
  let r1, c1 = split_root from in
  let r2, c2 = split_root to_ in
  if r1 <> r2 then to_
  else
    let eq a b =
      if Sys.win32 then String.lowercase_ascii a = String.lowercase_ascii b
      else a = b
    in
    let rec common a b n =
      match (a, b) with
      | x :: xs, y :: ys when eq x y -> common xs ys (n + 1)
      | _ -> n
    in
    let k = common c1 c2 0 in
    let ups = List.length c1 - k in
    let rest = List.filteri (fun i _ -> i >= k) c2 in
    let parts = List.init ups (fun _ -> "..") @ rest in
    if parts = [] then "." else String.concat "/" parts

let skip_dir_name name =
  name = "_build" || name = ".xcache" || name = ".git"
  || (String.length name > 0 && (name.[0] = '.' || name.[0] = '_'))

(* All .x files under [root], returned relative to [root] with `/`
   separators and sorted. *)
let walk_x_files ~root =
  let entries dir =
    try Array.to_list (Sys.readdir dir) |> List.sort String.compare
    with Sys_error _ -> []
  in
  let rec loop full rel acc =
    List.fold_left
      (fun acc entry ->
         let path = Filename.concat full entry in
         let relp = if rel = "" then entry else rel ^ "/" ^ entry in
         if Xcli_util.is_dir path then
           if skip_dir_name entry then acc else loop path relp acc
         else if Xcli_util.has_suffix ~suffix:".x" entry then relp :: acc
         else acc)
      acc (entries full)
  in
  List.sort String.compare (loop root "" [])

let dedupe_sorted files =
  let sorted = List.sort String.compare files in
  let rec loop prev acc = function
    | [] -> List.rev acc
    | x :: rest ->
        if Some x = prev then loop prev acc rest
        else loop (Some x) (x :: acc) rest
  in
  loop None [] sorted

let collect_under ~cwd_abs ~root =
  walk_x_files ~root
  |> List.map (fun rel ->
         let abs = Xcli_util.collapse_path (root ^ "/" ^ rel) in
         relpath ~from:cwd_abs ~to_:abs)
  |> List.sort String.compare

let expand_dots ~cwd_abs =
  let rec find = function
    | [] -> `Module cwd_abs
    | d :: rest ->
        if Xcli_util.is_file (Filename.concat d "x.work") then `Work d
        else if Xcli_util.exists (Filename.concat d "x.mod") then `Module d
        else find rest
  in
  match find (Xcli_util.ancestors_abs cwd_abs) with
  | `Module root ->
      Ok (List.sort String.compare (collect_under ~cwd_abs ~root))
  | `Work dir -> (
      match Xcli_work.workspace_roots_from_dir dir with
      | Error msg -> Error msg
      | Ok (_, _, module_dirs) ->
          let files =
            List.concat_map
              (fun root -> collect_under ~cwd_abs ~root)
              module_dirs
          in
          Ok (dedupe_sorted files))

let expand_files ~pattern ~cwd =
  if pattern = "" then Error "empty package pattern"
  else
    let cwd_abs = Xcli_util.absolute_posix cwd in
    let np = Xcli_util.normalize_slashes pattern in
    let resolve_target p =
      if p = "" || p = "." then cwd_abs
      else if Filename.is_relative p then
        Xcli_util.collapse_path (Filename.concat cwd_abs p)
      else Xcli_util.collapse_path p
    in
    if np = "..." || np = "./..." then expand_dots ~cwd_abs
    else if Xcli_util.has_suffix ~suffix:"/..." np then
      let prefix = String.sub np 0 (String.length np - 4) in
      let target =
        if prefix = "" || prefix = "." || prefix = "./" then cwd_abs
        else if Filename.is_relative prefix then
          Xcli_util.collapse_path (Filename.concat cwd_abs prefix)
        else Xcli_util.collapse_path prefix
      in
      let shown = if prefix = "" then "." else prefix in
      if not (Xcli_util.exists target) then
        Error (Printf.sprintf "directory `%s` does not exist" shown)
      else if not (Xcli_util.is_dir target) then
        Error (Printf.sprintf "`%s` is not a directory" shown)
      else
        Ok
          (List.sort String.compare (collect_under ~cwd_abs ~root:target))
    else if has_ellipsis np then
      Error (Printf.sprintf "invalid package pattern `%s`" pattern)
    else
      let raw = Xcli_util.strip_trailing_seps np in
      let target = resolve_target raw in
      if Xcli_util.is_dir target then
        match
          (try Ok (Array.to_list (Sys.readdir target))
           with Sys_error msg -> Error msg)
        with
        | Error msg -> Error msg
        | Ok entries ->
            let files =
              entries
              |> List.sort String.compare
              |> List.filter_map (fun entry ->
                     let p = Filename.concat target entry in
                     if
                       Xcli_util.is_file p
                       && Xcli_util.has_suffix ~suffix:".x" entry
                     then
                       let abs = Xcli_util.collapse_path p in
                       Some (relpath ~from:cwd_abs ~to_:abs)
                     else None)
              |> List.sort String.compare
            in
            Ok files
      else if Xcli_util.is_file target then
        if Xcli_util.has_suffix ~suffix:".x" raw then Ok [ np ]
        else Error (Printf.sprintf "`%s` is not an X source file" pattern)
      else Error (Printf.sprintf "`%s` does not exist" pattern)

let is_test_file path =
  Xcli_util.has_suffix ~suffix:"_test.x" (Xcli_util.posix_basename path)

let expand_arg ?(cwd = Sys.getcwd ()) arg =
  if is_pattern_arg arg then expand_files ~pattern:arg ~cwd else Ok [ arg ]
