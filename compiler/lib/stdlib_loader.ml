open Ast

(* Load X standard library modules imported by a source program.
   Standard library modules live in <repo>/stdlib/<name>.x and use the
   convention that every exported symbol is prefixed with <name>_ (for
   example regex_count); qualified calls `regex.count(...)` lower to those
   prefixed functions.  Imports may be nested: a module's own imports are
   loaded before the module declarations, and unresolved or cyclic imports
   are reported as compile errors. *)

let is_regular_file path =
  try Sys.file_exists path && not (Sys.is_directory path) with Sys_error _ -> false

let rec ancestors dir n =
  if n < 0 then []
  else
    let parent = Filename.dirname dir in
    dir :: (if parent = dir then [] else ancestors parent (n - 1))

let absolute_path path =
  if Filename.is_relative path then Filename.concat (Sys.getcwd ()) path
  else path

(* Extra module search directories added by `-I <dir>` CLI options.  They
   are searched in the order given, before X_STDLIB and derived roots. *)
let extra_search_dirs : string list ref = ref []

let add_search_dir dir =
  if dir <> "" && not (List.mem dir !extra_search_dirs) then
    extra_search_dirs := !extra_search_dirs @ [ dir ]

let reset_search_dirs () = extra_search_dirs := []

let stdlib_dir_candidates () =
  let env =
    match Sys.getenv_opt "X_STDLIB" with
    | Some s when String.trim s <> "" -> [ s ]
    | _ -> []
  in
  let bases = [ Filename.dirname (absolute_path Sys.executable_name); Sys.getcwd () ] in
  let derived =
    List.concat_map
      (fun base ->
         List.map
           (fun anc -> Filename.concat anc "stdlib")
           (ancestors (absolute_path base) 8))
      bases
  in
  !extra_search_dirs @ env @ derived

let simple_identifier s =
  let n = String.length s in
  if n = 0 then false
  else
    let ok_char c =
      (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z')
      || (c >= '0' && c <= '9') || c = '_'
    in
    let first = s.[0] in
    ((first >= 'a' && first <= 'z') || (first >= 'A' && first <= 'Z') || first = '_')
    && String.for_all ok_char s

let read_file path =
  let ic = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr ic)
    (fun () -> really_input_string ic (in_channel_length ic))

let module_layers = [ "core"; "platform"; "ext" ]

(* Module import paths may be simple (`math`), layer-qualified (`core.math`)
   or quoted paths (`"ext.http"`, `"core/math"`).  All separators normalize
   to a list of simple identifier segments; the final segment is the module
   name used for aliases and symbol prefixes. *)
let split_module_path raw =
  let len = String.length raw in
  let rec loop start i acc =
    if i >= len then List.rev (String.sub raw start (i - start) :: acc)
    else if raw.[i] = '.' || raw.[i] = '/' then
      loop (i + 1) (i + 1) (String.sub raw start (i - start) :: acc)
    else loop start (i + 1) acc
  in
  loop 0 0 []

type module_spec = { raw : string; parts : string list; name : string }

let module_spec raw =
  let parts = split_module_path raw in
  if parts = [] || not (List.for_all simple_identifier parts) then None
  else
    let name = List.hd (List.rev parts) in
    Some { raw; parts; name }

exception Ambiguous_module of string * string list

let is_dir path =
  try Sys.file_exists path && Sys.is_directory path with Sys_error _ -> false

(* Recursively collect regular files whose basename is [filename] below
   [dir].  Directory traversal is bounded in depth so a cyclic symbolic link
   cannot loop forever.  Results are returned in sorted order (relative path,
   full path) for deterministic diagnostics. *)
let collect_named_files ~max_depth dir filename =
  let rec walk depth current rel acc =
    if depth > max_depth then acc
    else
      let entries =
        try Array.to_list (Sys.readdir current) with Sys_error _ -> []
      in
      List.fold_left
        (fun acc entry ->
           if entry = "." || entry = ".." then acc
           else
             let path = Filename.concat current entry in
             let rel_path =
               if rel = [] then entry else String.concat "/" (rel @ [ entry ])
             in
             if is_dir path then
               walk (depth + 1) path (rel @ [ entry ]) acc
             else if entry = filename && is_regular_file path then
               (rel_path, path) :: acc
             else acc)
        acc entries
  in
  List.sort (fun (a, _) (b, _) -> compare a b) (walk 0 dir [] [])

(* Search one stdlib root directory for [spec].
   Returns:
   - `Ok path` when a unique match exists,
   - `Duplicate paths` when the module resolves to more than one file
     (ambiguous basename),
   - `Missing` when no candidate exists under this root.

   Search order preserves the historical flat/layer layout for simple names,
   and additionally searches nested directories below core/, platform/ and
   ext/ recursively.  A simple name must resolve to exactly one file across
   all of these locations: two files with the same basename in different
   directories are reported as an ambiguous import error. *)
let find_in_stdlib_dir dir (spec : module_spec) =
  let filename = spec.name ^ ".x" in
  let layer_dirs = List.map (fun layer -> Filename.concat dir layer) module_layers in
  let nested_candidates () =
    List.concat_map
      (fun layer_dir ->
         if is_dir layer_dir then collect_named_files ~max_depth:16 layer_dir filename
         else [])
      layer_dirs
  in
  match spec.parts with
  | [ _ ] ->
      let legacy =
        (Filename.concat dir filename)
        :: List.map (fun layer_dir -> Filename.concat layer_dir filename) layer_dirs
        |> List.filter is_regular_file
      in
      let seen = Hashtbl.create 8 in
      let merged =
        List.filter_map
          (fun path ->
             let key = absolute_path path in
             if Hashtbl.mem seen key then None
             else begin
               Hashtbl.add seen key ();
               Some path
             end)
          (legacy @ List.map snd (nested_candidates ()))
      in
      (match merged with
       | [] -> `Missing
       | [ path ] -> `Ok path
       | many -> `Duplicate (List.sort compare many))
  | first :: _ ->
      (* Explicit hierarchical import.  A layer-qualified name such as
         `core.math` or `ext.net.http` pins the path from the stdlib root;
         a relative hierarchical name such as `net.http` resolves under each
         layer directory (core/, platform/, ext/) and recursively in nested
         directories, and must be unambiguous. *)
      let parents = List.rev (List.tl (List.rev spec.parts)) in
      let rel = List.fold_right Filename.concat parents filename in
      if List.mem first module_layers then
        let path = Filename.concat dir rel in
        if is_regular_file path then `Ok path else `Missing
      else
        let exact_candidates =
          List.map (fun layer_dir -> Filename.concat layer_dir rel) layer_dirs
        in
        let exact = List.filter is_regular_file exact_candidates in
        (match exact with
         | [] ->
             let suffix = String.concat "/" spec.parts ^ ".x" in
             let matches =
               List.concat_map
                 (fun layer_dir ->
                    if is_dir layer_dir then
                      collect_named_files ~max_depth:16 layer_dir filename
                      |> List.filter_map (fun (rel_path, path) ->
                             if rel_path = suffix
                                || (String.length rel_path > String.length suffix
                                    && String.ends_with ~suffix ("/" ^ rel_path))
                             then Some path
                             else None)
                    else [])
                 layer_dirs
               |> List.sort_uniq compare
             in
             (match matches with
              | [] -> `Missing
              | [ path ] -> `Ok path
              | many -> `Duplicate many)
         | [ path ] -> `Ok path
         | many -> `Duplicate (List.sort compare many))

let find_module_file (spec : module_spec) =
  let rec search_dirs = function
    | [] -> None
    | dir :: rest ->
        if not (is_dir dir) then search_dirs rest
        else
          (match find_in_stdlib_dir dir spec with
           | `Ok path -> Some path
           | `Duplicate paths -> raise (Ambiguous_module (spec.raw, paths))
           | `Missing -> search_dirs rest)
  in
  search_dirs (stdlib_dir_candidates ())

let resolve_import raw alias pos =
  match module_spec raw with
  | Some spec ->
      let alias = match alias with Some x -> x | None -> spec.name in
      (alias, spec)
  | None ->
      raise
        (Ast.Error
           (pos, Printf.sprintf "unknown module `%s`" raw))

let tag_decl module_name =
  function
  | DFunction fd -> DFunction { fd with fmodule = Some module_name }
  | DRecord rd ->
      DRecord
        { rd with
          rec_methods =
            List.map (fun m -> { m with fmodule = Some module_name }) rd.rec_methods }
  | decl -> decl

let load_imports (prog : Ast.program) : Ast.program =
  (* 0 = not seen, 1 = being visited, 2 = finished *)
  let state = Hashtbl.create 7 in
  let loaded_names = Hashtbl.create 7 in
  let finished = ref [] in
  let constant_modules = ref [] in
  let module_exports = ref [] in
  let module_symbols = ref [] in
  let decl_symbol_name = function
    | DFunction fd -> Some fd.fname
    | DRecord rd -> Some rd.rec_name
    | DChoice cd -> Some cd.choice_name
    | DInterface idf -> Some idf.iface_name
    | DNewtype (n, _, _, _) -> Some n
    | DAlias (n, _, _, _) -> Some n
    | DConstant (n, _, _, _) -> Some n
    | DGlobalAsm _ | DModule _ | DImport _ -> None
  in
  let rec visit spec import_pos =
    let found =
      try find_module_file spec
      with Ambiguous_module (_, paths) ->
        raise
          (Ast.Error
             (import_pos,
              Printf.sprintf
                "ambiguous module `%s`: duplicate module basename found in %s"
                spec.raw
                (String.concat ", " paths)))
    in
    match found with
    | None ->
        raise
          (Ast.Error
             (import_pos, Printf.sprintf "unknown module `%s`" spec.raw))
    | Some path ->
        let key = absolute_path path in
        match Hashtbl.find_opt state key with
        | Some 2 -> ()
        | Some 1 ->
            raise
              (Ast.Error
                 (import_pos,
                  Printf.sprintf "circular import involving module `%s`" spec.raw))
        | _ ->
            (match Hashtbl.find_opt loaded_names spec.name with
             | Some (prev_path, prev_raw) when prev_path <> key ->
                 raise
                   (Ast.Error
                      (import_pos,
                       Printf.sprintf
                         "module name `%s` collides between `%s` (%s) and `%s` (%s)"
                         spec.name prev_raw prev_path spec.raw path))
             | _ -> ());
            Hashtbl.replace state key 1;
            let src =
              try read_file path
              with Sys_error msg ->
                raise
                  (Ast.Error
                     (import_pos,
                      Printf.sprintf "cannot read module `%s`: %s" spec.raw msg))
            in
            let mprog =
              try Parser.parse_program src
              with Ast.Error (pos, msg) ->
                raise
                  (Ast.Error
                     (pos,
                      Printf.sprintf "in module `%s` (%s): %s" spec.raw path msg))
            in
            (match mprog.module_name with
             | Some declared when declared <> spec.name ->
                 raise
                   (Ast.Error
                      (import_pos,
                       Printf.sprintf "module `%s` declares itself as `%s`"
                         spec.raw declared))
             | _ -> ());
            Hashtbl.replace loaded_names spec.name (key, spec.raw);
            let m_imports =
              List.filter_map
                (function
                  | DImport (dep, alias, pos) ->
                      let a, dep_spec = resolve_import dep alias pos in
                      Some (a, dep_spec, pos)
                  | _ -> None)
                mprog.declarations
            in
            let seen_aliases = Hashtbl.create 7 in
            List.iter
              (fun (alias, dep_spec, pos) ->
                 if Hashtbl.mem seen_aliases alias then
                   raise
                     (Ast.Error
                        (pos,
                         Printf.sprintf
                           "the import name `%s` is already used by another import"
                           alias));
                 Hashtbl.add seen_aliases alias ();
                 visit dep_spec pos)
              m_imports;
            List.iter
              (function
                | DConstant (cname, _, _, _) ->
                    constant_modules := (cname, spec.name) :: !constant_modules
                | _ -> ())
              mprog.declarations;
            let symbols =
              List.filter_map decl_symbol_name mprog.declarations
            in
            module_symbols := (spec.name, symbols) :: !module_symbols;
            if mprog.decl_exports <> [] then
              module_exports := (spec.name, mprog.decl_exports) :: !module_exports;
            let decls =
              List.filter
                (function DModule _ | DImport _ -> false | _ -> true)
                mprog.declarations
              |> List.map (tag_decl spec.name)
            in
            let imports =
              List.map (fun (alias, dep_spec, _) -> (alias, dep_spec.name)) m_imports
            in
            finished := (spec.name, decls, imports) :: !finished;
            Hashtbl.replace state key 2
  in
  let root_imports =
    List.filter_map
      (function
        | DImport (path, alias, pos) ->
            let _, spec = resolve_import path alias pos in
            Some (spec, pos)
        | _ -> None)
      prog.declarations
  in
  List.iter (fun (spec, pos) -> visit spec pos) root_imports;
  let declarations =
    List.map
      (function
        | DImport (path, alias, pos) ->
            let a, spec = resolve_import path alias pos in
            DImport (spec.name, Some a, pos)
        | decl -> decl)
      prog.declarations
  in
  if !finished = [] then
    { prog with declarations;
      module_exports = prog.module_exports @ !module_exports;
      module_symbols = prog.module_symbols @ !module_symbols }
  else
    let mods = List.rev !finished in
    let extra = List.concat_map (fun (_, decls, _) -> decls) mods in
    let module_imports =
      List.filter_map
        (fun (name, _, imports) -> if imports = [] then None else Some (name, imports))
        mods
    in
    { prog with
      declarations = extra @ declarations;
      module_imports = module_imports @ prog.module_imports;
      constant_modules = List.rev !constant_modules @ prog.constant_modules;
      module_exports = List.rev !module_exports @ prog.module_exports;
      module_symbols = List.rev !module_symbols @ prog.module_symbols }
