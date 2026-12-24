(* `x list`: list X standard library modules or the .x files of a path. *)

let fail_usage msg =
  Printf.eprintf "x list: %s\n%s\n" msg (Xcli_help.for_command "list");
  exit 2

let fail_io msg =
  Printf.eprintf "x list: %s\n" msg;
  exit 2

let sorted_entries dir =
  try Array.to_list (Sys.readdir dir) |> List.sort String.compare
  with Sys_error msg -> fail_io msg

let rec collect_x ~strip_ext dir rel acc =
  List.fold_left
    (fun acc entry ->
       let path = Filename.concat dir entry in
       let rel_path = if rel = "" then entry else rel ^ "/" ^ entry in
       if Xcli_util.is_dir path then
         collect_x ~strip_ext path rel_path acc
       else if Xcli_util.has_suffix ~suffix:".x" entry then
         let name =
           if strip_ext then
             match Xcli_util.strip_suffix ~suffix:".x" rel_path with
             | Some stem -> stem
             | None -> rel_path
           else rel_path
         in
         name :: acc
       else acc)
    acc (sorted_entries dir)

let output_items ~json items =
  if json then
    Printf.printf "[%s]\n%!"
      (String.concat ","
         (List.map (fun s -> "\"" ^ Xcli_json.escape s ^ "\"") items))
  else List.iter (fun s -> Printf.printf "%s\n" s) items

let main args =
  let json = ref false in
  let module_manifest = ref false in
  let path = ref None in
  let rec parse = function
    | [] -> ()
    | ("-h" | "--help") :: _ ->
        print_string (Xcli_help.for_command "list");
        exit 0
    | "--json" :: tl ->
        json := true;
        parse tl
    | "-m" :: tl ->
        module_manifest := true;
        parse tl
    | tok :: _ when String.length tok > 0 && tok.[0] = '-' ->
        fail_usage (Printf.sprintf "unknown option `%s`" tok)
    | tok :: tl -> (
        match !path with
        | None ->
            path := Some tok;
            parse tl
        | Some _ -> fail_usage (Printf.sprintf "unexpected argument `%s`" tok))
  in
  parse args;
  if !module_manifest then begin
    (match !path with
     | Some _ -> fail_usage "option `-m` does not accept a path argument"
     | None -> ());
    match Xcli_mod.find_nearest ~start:(Sys.getcwd ()) "x.mod" with
    | None -> fail_io "no x.mod found"
    | Some (Error msg) -> fail_io msg
    | Some (Ok m) ->
        if !json then
          Printf.printf
            "{\"path\":\"%s\",\"dir\":\"%s\",\"version\":\"%s\"}\n%!"
            (Xcli_json.escape m.path) (Xcli_json.escape m.dir)
            (Xcli_json.escape
               (match m.version with Some v -> v | None -> ""))
        else Printf.printf "%s\n%!" m.path;
        0
  end
  else
  let items =
    match !path with
    | None ->
        let root = Xcli_env.stdlib () in
        if not (Xcli_util.is_dir root) then
          fail_io
            (Printf.sprintf "standard library directory `%s` does not exist"
               root);
        List.sort String.compare (collect_x ~strip_ext:true root "" [])
    | Some p -> (
        if not (Xcli_util.exists p) then
          fail_io (Printf.sprintf "path `%s` does not exist" p);
        if Xcli_util.is_dir p then
          List.sort String.compare (collect_x ~strip_ext:false p "" [])
        else
          let base = Xcli_util.posix_basename p in
          let name =
            match Xcli_util.strip_suffix ~suffix:".x" base with
            | Some stem -> stem
            | None -> base
          in
          [ name ])
  in
  output_items ~json:!json items;
  0
