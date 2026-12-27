(* Content-addressed build cache for the stage0 driver, following the FTLC
   cache model on a smaller scale:
     * manifests map a query (e.g. source file + mode) to multiple candidate
       dependency sets, so old candidates remain usable after edits revert;
     * result keys are recomputed from compiler build_id + request +
       dependency hashes rather than trusted from the manifest;
     * artifacts are sealed by SHA-256 and verified before reuse;
     * writes are atomic (temp file + rename);
     * CACHEDIR.TAG marks the cache directory;
     * a byte budget (default 2 GiB) evicts least-recently-used entries;
     * build_id is derived from the compiler executable's SHA-256. *)

type dep_kind = Read | Probe | Dir | Canon | Content

let kind_string = function
  | Read -> "Read"
  | Probe -> "Probe"
  | Dir -> "Dir"
  | Canon -> "Canon"
  | Content -> "Content"

let kind_of_string = function
  | "Read" -> Read
  | "Probe" -> Probe
  | "Dir" -> Dir
  | "Canon" -> Canon
  | "Content" -> Content
  | _ -> failwith "unknown dependency kind"

type dependency = {
  kind : dep_kind;
  path : string;
  digest : string;
  size : int;
}

type candidate = {
  result_key : string;
  request : string;
  deps : dependency list;
}

type entry = {
  result_key : string;
  build_id : string;
  request : string;
  deps : dependency list;
  artifact_name : string;
  artifact_digest : string;
  artifact_size : int;
  mutable last_used : float;
}

type hit = {
  result_key : string;
  artifact_path : string;
  artifact_digest : string;
  artifact_size : int;
  entry_dir : string;
}

let read_file path =
  let ic = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr ic)
    (fun () -> really_input_string ic (in_channel_length ic))

let file_size path =
  try
    let ic = open_in_bin path in
    Fun.protect ~finally:(fun () -> close_in_noerr ic) (fun () -> in_channel_length ic)
  with Sys_error _ -> 0

let sha = Xsha256.sha256_string
let sha_file = Xsha256.sha256_file

let absolute_path path =
  if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path else path

let hex_encode s =
  let b = Buffer.create (String.length s * 2) in
  String.iter (fun c -> Buffer.add_string b (Printf.sprintf "%02x" (Char.code c))) s;
  Buffer.contents b

let hex_decode s =
  let n = String.length s in
  if n mod 2 <> 0 then failwith "odd hex string";
  let b = Buffer.create (n / 2) in
  let digit c =
    if c >= '0' && c <= '9' then Char.code c - Char.code '0'
    else if c >= 'a' && c <= 'f' then 10 + Char.code c - Char.code 'a'
    else if c >= 'A' && c <= 'F' then 10 + Char.code c - Char.code 'A'
    else failwith "bad hex digit"
  in
  let rec loop i =
    if i < n then begin
      Buffer.add_char b (Char.chr ((digit s.[i] lsl 4) lor digit s.[i + 1]));
      loop (i + 2)
    end
  in
  loop 0;
  Buffer.contents b

let hx s = if s = "" then "-" else hex_encode s
let unhx s = if s = "-" then "" else hex_decode s

let rec ensure_dir path =
  if path = "" || path = "." || path = Filename.dirname path then ()
  else if (try Sys.file_exists path && Sys.is_directory path with Sys_error _ -> false) then ()
  else begin
    let parent = Filename.dirname path in
    if parent <> path then ensure_dir parent;
    (try Unix.mkdir path 0o755
     with
     | Unix.Unix_error (Unix.EEXIST, _, _) -> ()
     | Unix.Unix_error (e, _, _) ->
         failwith (Printf.sprintf "cannot create cache directory %s: %s" path (Unix.error_message e)))
  end

let tmp_counter = ref 0

let tmp_path path =
  incr tmp_counter;
  Printf.sprintf "%s.tmp-%d-%d" path (Unix.getpid ()) !tmp_counter

let rename_replace src dst =
  try Unix.rename src dst
  with Unix.Unix_error _ ->
    (try if Sys.file_exists dst then Sys.remove dst with Sys_error _ -> ());
    Unix.rename src dst

let atomic_write path content =
  let dir = Filename.dirname path in
  ensure_dir dir;
  let tmp = tmp_path path in
  let oc = open_out_bin tmp in
  (try
     output_string oc content;
     flush oc;
     close_out oc
   with exn ->
     (try close_out_noerr oc with _ -> ());
     (try Sys.remove tmp with _ -> ());
     raise exn);
  (try rename_replace tmp path
   with exn ->
     (try Sys.remove tmp with _ -> ());
     raise exn)

let read_opt path =
  try Some (read_file path) with Sys_error _ -> None

let file_mode_exec = 0o755
let file_mode_plain = 0o644

let copy_file_atomic ~src ~dst ~mode =
  let dir = Filename.dirname dst in
  ensure_dir dir;
  let tmp = tmp_path dst in
  let ic = open_in_bin src in
  let oc = open_out_bin tmp in
  (try
     let buf = Bytes.create 65536 in
     let rec loop () =
       let n = input ic buf 0 (Bytes.length buf) in
       if n > 0 then begin
         output oc buf 0 n;
         loop ()
       end
     in
     loop ();
     flush oc;
     close_out oc;
     close_in ic
   with exn ->
     (try close_out_noerr oc with _ -> ());
     (try close_in_noerr ic with _ -> ());
     (try Sys.remove tmp with _ -> ());
     raise exn);
  (try if not Sys.win32 then Unix.chmod tmp mode with _ -> ());
  (try rename_replace tmp dst
   with exn ->
     (try Sys.remove tmp with _ -> ());
     raise exn)

let rec remove_tree path =
  try
    if Sys.is_directory path then begin
      let entries = try Array.to_list (Sys.readdir path) with Sys_error _ -> [] in
      List.iter (fun name -> remove_tree (Filename.concat path name)) entries;
      Unix.rmdir path
    end
    else Sys.remove path
  with _ -> ()

let tag_content =
  "Signature: 8a477f597d28d172789f06886806bc55\n\
   # This file is a cache directory tag created by the X compiler.\n\
   # For information about cache directory tags, see:\n\
   # https://bford.info/cachedir/\n"

let ensure_layout root =
  ensure_dir root;
  ensure_dir (Filename.concat root "entries");
  ensure_dir (Filename.concat root "manifests");
  let tag = Filename.concat root "CACHEDIR.TAG" in
  if not (Sys.file_exists tag) then atomic_write tag tag_content

let build_id_cached =
  lazy
    (try sha_file Sys.executable_name
     with Sys_error _ -> sha Sys.executable_name)

let build_id () = Lazy.force build_id_cached

let max_bytes () =
  match Sys.getenv_opt "X_CACHE_MAX_BYTES" with
  | Some s -> (
      match Int64.of_string_opt (String.trim s) with
      | Some n when n > 0L -> n
      | _ -> 2147483648L)
  | None -> 2147483648L

let dep_read path =
  let path = absolute_path path in
  let digest =
    try sha_file path with Sys_error _ -> ""
  in
  { kind = Read; path; digest; size = file_size path }

let dep_content label digest size =
  { kind = Content; path = label; digest; size }

let dep_probe label value =
  { kind = Probe; path = label; digest = sha value; size = String.length value }

let dep_canon path =
  let path = absolute_path path in
  { kind = Canon; path; digest = sha path; size = String.length path }

let dep_dir path =
  let path = absolute_path path in
  let listing =
    try
      Sys.readdir path |> Array.to_list |> List.sort String.compare
      |> String.concat "\n"
    with Sys_error _ -> ""
  in
  { kind = Dir; path; digest = sha listing; size = String.length listing }

let dep_compare a b =
  let c = compare (kind_string a.kind) (kind_string b.kind) in
  if c <> 0 then c
  else
    let c = compare a.path b.path in
    if c <> 0 then c
    else
      let c = compare a.digest b.digest in
      if c <> 0 then c else compare a.size b.size

let normalize_deps deps = List.sort dep_compare deps

let dep_lines deps =
  normalize_deps deps
  |> List.map (fun d ->
         Printf.sprintf "dep %s %d %s %s" (kind_string d.kind) d.size d.digest
           (hx d.path))
  |> String.concat "\n"

let dep_line d =
  Printf.sprintf "dep %s %d %s %s" (kind_string d.kind) d.size d.digest (hx d.path)

let parse_dep line =
  match String.split_on_char ' ' (String.trim line) with
  | [ "dep"; kind; size; digest; path ] ->
      Some
        {
          kind = kind_of_string kind;
          path = unhx path;
          digest;
          size = int_of_string size;
        }
  | _ -> None

let result_key ~build_id ~request ~deps =
  sha
    (String.concat "\n"
       [
         "x-stage0-cache-result-v1";
         "build_id=" ^ build_id;
         "request=" ^ request;
         "deps:";
         dep_lines deps;
       ])

let query_key query =
  sha ("x-stage0-cache-query-v1\n" ^ query)

let deps_equal a b = normalize_deps a = normalize_deps b

type parsed_entry = entry

let parse_entry content =
  let lines =
    String.split_on_char '\n' content
    |> List.map String.trim
    |> List.filter (fun l -> l <> "")
  in
  match lines with
  | "XCACHE-ENTRY-1" :: rest ->
      let result_key = ref "" in
      let build_id = ref "" in
      let request = ref "" in
      let artifact_name = ref "" in
      let artifact_digest = ref "" in
      let artifact_size = ref (-1) in
      let last_used = ref 0.0 in
      let deps = ref [] in
      List.iter
        (fun line ->
           match String.split_on_char ' ' line with
           | [ "result_key"; v ] -> result_key := v
           | [ "build_id"; v ] -> build_id := v
           | [ "request"; v ] -> request := unhx v
           | [ "artifact_name"; v ] -> artifact_name := unhx v
           | [ "artifact_digest"; v ] -> artifact_digest := v
           | [ "artifact_size"; v ] -> artifact_size := int_of_string v
           | [ "last_used"; v ] -> last_used := float_of_string v
           | "dep" :: _ -> (
               match parse_dep line with
               | Some d -> deps := d :: !deps
               | None -> failwith "bad dep line")
           | _ -> ())
        rest;
      if !result_key = "" || !build_id = "" || !artifact_name = ""
         || !artifact_digest = "" || !artifact_size < 0
      then failwith "incomplete entry metadata";
      {
        result_key = !result_key;
        build_id = !build_id;
        request = !request;
        deps = List.rev !deps;
        artifact_name = !artifact_name;
        artifact_digest = !artifact_digest;
        artifact_size = !artifact_size;
        last_used = !last_used;
      }
  | _ -> failwith "bad entry header"

let entry_to_string (e : entry) =
  String.concat "\n"
    ([
       "XCACHE-ENTRY-1";
       "result_key " ^ e.result_key;
       "build_id " ^ e.build_id;
       "request " ^ hx e.request;
       "artifact_name " ^ hx e.artifact_name;
       "artifact_digest " ^ e.artifact_digest;
       "artifact_size " ^ string_of_int e.artifact_size;
       "last_used " ^ Printf.sprintf "%.6f" e.last_used;
     ]
     @ List.map dep_line e.deps)
  ^ "\n"

let entry_dir root result_key = Filename.concat (Filename.concat root "entries") result_key
let entry_meta_path root result_key = Filename.concat (entry_dir root result_key) "entry.meta"
let entry_artifact_path root result_key = Filename.concat (entry_dir root result_key) "artifact.bin"

let load_entry root result_key =
  match read_opt (entry_meta_path root result_key) with
  | None -> None
  | Some content -> (
      try Some (parse_entry content) with _ -> None)

let manifest_path root query =
  Filename.concat (Filename.concat root "manifests") (query_key query ^ ".manifest")

let parse_manifest content =
  let lines =
    String.split_on_char '\n' content
    |> List.map String.trim
    |> List.filter (fun l -> l <> "")
  in
  match lines with
  | "XCACHE-MANIFEST-1" :: rest ->
      let candidates = ref [] in
      let cur_key = ref None in
      let cur_req = ref None in
      let cur_deps = ref [] in
      let flush () =
        match (!cur_key, !cur_req) with
        | Some k, Some r ->
            candidates :=
              ({ result_key = k; request = r; deps = List.rev !cur_deps } : candidate)
              :: !candidates;
            cur_key := None;
            cur_req := None;
            cur_deps := []
        | _ -> ()
      in
      List.iter
        (fun line ->
           match String.split_on_char ' ' line with
           | [ "candidate" ] ->
               flush ()
           | [ "end" ] -> flush ()
           | [ "result_key"; v ] -> cur_key := Some v
           | [ "request"; v ] -> cur_req := Some (unhx v)
           | "dep" :: _ -> (
               match parse_dep line with
               | Some d -> cur_deps := d :: !cur_deps
               | None -> failwith "bad dep line")
           | _ -> ())
        rest;
      flush ();
      List.rev !candidates
  | _ -> failwith "bad manifest header"

let load_manifest path =
  match read_opt path with
  | None -> []
  | Some content -> (try parse_manifest content with _ -> [])

let manifest_to_string (candidates : candidate list) =
  let b = Buffer.create 1024 in
  Buffer.add_string b "XCACHE-MANIFEST-1\n";
  List.iter
    (fun (c : candidate) ->
       Buffer.add_string b "candidate\n";
       Buffer.add_string b (Printf.sprintf "result_key %s\n" c.result_key);
       Buffer.add_string b (Printf.sprintf "request %s\n" (hx c.request));
       List.iter (fun d -> Buffer.add_string b (dep_line d ^ "\n")) (normalize_deps c.deps);
       Buffer.add_string b "end\n")
    candidates;
  Buffer.contents b

let max_candidates = 8

let write_manifest path (candidates : candidate list) =
  let dedup =
    let seen = Hashtbl.create 8 in
    List.filter
      (fun (c : candidate) ->
         if Hashtbl.mem seen c.result_key then false
         else begin
           Hashtbl.add seen c.result_key ();
           true
         end)
      candidates
  in
  let trimmed =
    let rec take n = function
      | [] -> []
      | x :: xs when n <= 0 -> []
      | x :: xs -> x :: take (n - 1) xs
    in
    take max_candidates dedup
  in
  atomic_write path (manifest_to_string trimmed)

let lookup ~root ~build_id ~query ~request ~deps =
  let mpath = manifest_path root query in
  let candidates = load_manifest mpath in
  let deps = normalize_deps deps in
  let rec find = function
    | [] -> None
    | (c : candidate) :: rest ->
        if c.request <> request || not (deps_equal c.deps deps) then find rest
        else
          let recomputed = result_key ~build_id ~request ~deps:c.deps in
          if recomputed <> c.result_key then find rest
          else
            match load_entry root c.result_key with
            | None -> find rest
            | Some (e : entry) ->
                let artifact = entry_artifact_path root c.result_key in
                let valid =
                  e.result_key = c.result_key
                  && e.build_id = build_id
                  && e.request = request
                  && deps_equal e.deps c.deps
                  && e.artifact_name <> ""
                  && file_size artifact = e.artifact_size
                  && (try sha_file artifact = e.artifact_digest with Sys_error _ -> false)
                in
                if not valid then find rest
                else begin
                  e.last_used <- Unix.gettimeofday ();
                  (try atomic_write (entry_meta_path root c.result_key) (entry_to_string e)
                   with _ -> ());
                  Some
                    {
                      result_key = c.result_key;
                      artifact_path = artifact;
                      artifact_digest = e.artifact_digest;
                      artifact_size = e.artifact_size;
                      entry_dir = entry_dir root c.result_key;
                    }
                end
  in
  find candidates

let directory_entries dir =
  try
    Sys.readdir dir |> Array.to_list
    |> List.filter (fun name -> not (String.starts_with ~prefix:"." name))
  with Sys_error _ -> []

let evict ~root ~max_bytes =
  let entries_dir = Filename.concat root "entries" in
  let rows =
    directory_entries entries_dir
    |> List.filter_map (fun name ->
           let dir = Filename.concat entries_dir name in
           match load_entry root name with
           | None -> None
           | Some e -> Some (e.last_used, e.result_key, e.artifact_size, dir))
  in
  let total =
    List.fold_left (fun acc (_, _, sz, _) -> Int64.add acc (Int64.of_int sz)) 0L rows
  in
  if total <= max_bytes then ()
  else begin
    let sorted = List.sort (fun (a, _, _, _) (b, _, _, _) -> compare a b) rows in
    let rec drop acc = function
      | [] -> ()
      | (_, _, sz, dir) :: rest ->
          if acc <= max_bytes then ()
          else begin
            remove_tree dir;
            drop (Int64.sub acc (Int64.of_int sz)) rest
          end
    in
    drop total sorted
  end

let store ~root ~build_id ~query ~request ~deps ~artifact_path ~artifact_name =
  ensure_layout root;
  let deps = normalize_deps deps in
  let rkey = result_key ~build_id ~request ~deps in
  let dir = entry_dir root rkey in
  ensure_dir dir;
  let artifact_digest = sha_file artifact_path in
  let artifact_size = file_size artifact_path in
  copy_file_atomic ~src:artifact_path ~dst:(entry_artifact_path root rkey)
    ~mode:file_mode_plain;
  let entry =
    {
      result_key = rkey;
      build_id;
      request;
      deps;
      artifact_name;
      artifact_digest;
      artifact_size;
      last_used = Unix.gettimeofday ();
    }
  in
  atomic_write (entry_meta_path root rkey) (entry_to_string entry);
  let mpath = manifest_path root query in
  let old : candidate list = load_manifest mpath in
  let cand : candidate = { result_key = rkey; request; deps } in
  let kept =
    List.filter
      (fun (c : candidate) ->
         c.result_key <> rkey && not (c.request = request && deps_equal c.deps deps))
      old
  in
  write_manifest mpath (cand :: kept);
  evict ~root ~max_bytes:(max_bytes ());
  Some
    {
      result_key = rkey;
      artifact_path = entry_artifact_path root rkey;
      artifact_digest;
      artifact_size;
      entry_dir = dir;
    }

let copy_hit_to (hit : hit) ~dst ~mode =
  copy_file_atomic ~src:hit.artifact_path ~dst ~mode
