(* Command-line interface for the X canonical source formatter (xfmt).
   It intentionally shares the same file/error conventions as bin/x.ml:
   xfmt reads stdin when no files are given, writes formatted output to
   stdout by default, and supports -l/--check, -d, -w, and -h/--help. *)

let read_file path =
  let ic = open_in_bin path in
  Fun.protect
    ~finally:(fun () -> close_in_noerr ic)
    (fun () -> really_input_string ic (in_channel_length ic))

let read_stdin () =
  let b = Buffer.create 4096 in
  let chunk = Bytes.create 4096 in
  let rec loop () =
    let n = input stdin chunk 0 4096 in
    if n > 0 then begin
      Buffer.add_subbytes b chunk 0 n;
      loop ()
    end
  in
  (try loop () with End_of_file -> ());
  Buffer.contents b

let write_file path content =
  let oc = open_out_bin path in
  Fun.protect
    ~finally:(fun () -> close_out_noerr oc)
    (fun () -> output_string oc content)

let report_error file src (pos : Ast.pos) msg =
  Printf.eprintf "%s:%d:%d: error: %s\n" file pos.Ast.line pos.Ast.col msg;
  let lines = String.split_on_char '\n' src in
  if pos.line >= 1 && pos.line <= List.length lines then begin
    let line = List.nth lines (pos.line - 1) in
    Printf.eprintf "  %s\n" line;
    let prefix_len = max 0 (pos.col - 1) in
    let prefix = if prefix_len > String.length line then String.length line else prefix_len in
    Printf.eprintf "  %s^\n" (String.make prefix ' ')
  end

let usage =
  {|Usage: xfmt [options] [file.x ...]

Format X source code in the canonical style.  With no files, read stdin and
write the formatted source to stdout.

Options:
  -w, --write       write formatted source back to each file in place
  -l, --list        list files whose formatting differs (exit 1 if any)
      --check       alias of -l
  -d, --diff        print a unified-style line diff for changed files
      --ast-check   parse-check only; print no formatted source
  -h, --help        show this help text

Exit status: 0 success, 1 syntax error or -l/--check changes, 2 usage or
missing-file error.
|}

let is_option s = String.length s > 1 && s.[0] = '-'

let split_lines_diff s =
  let s = if String.length s > 0 && s.[String.length s - 1] = '\n'
          then String.sub s 0 (String.length s - 1) else s in
  if s = "" then [] else String.split_on_char '\n' s

(* Simple unified-style diff: common prefix/suffix trimmed, changed middle
   printed as -old/+new lines inside one hunk header. *)
let print_diff path old_src new_src =
  if old_src <> new_src then begin
    let old = Array.of_list (split_lines_diff old_src) in
    let neu = Array.of_list (split_lines_diff new_src) in
    let ol = Array.length old and nl = Array.length neu in
    let pref = ref 0 in
    while !pref < ol && !pref < nl && old.(!pref) = neu.(!pref) do incr pref done;
    let suf = ref 0 in
    while !suf < (ol - !pref) && !suf < (nl - !pref)
          && old.(ol - 1 - !suf) = neu.(nl - 1 - !suf) do incr suf done;
    Printf.printf "--- %s\n" path;
    Printf.printf "+++ %s\n" path;
    let old_start = !pref + 1 and old_count = ol - !pref - !suf in
    let new_start = !pref + 1 and new_count = nl - !pref - !suf in
    Printf.printf "@@ -%d,%d +%d,%d @@\n" old_start old_count new_start new_count;
    for i = !pref to ol - !suf - 1 do
      Printf.printf "-%s\n" old.(i)
    done;
    for i = !pref to nl - !suf - 1 do
      Printf.printf "+%s\n" neu.(i)
    done
  end

let () =
  set_binary_mode_in stdin true;
  set_binary_mode_out stdout true;
  set_binary_mode_out stderr true;
  let args = Array.to_list Sys.argv |> List.tl in
  let write = ref false in
  let list_changed = ref false in
  let diff = ref false in
  let ast_check = ref false in
  let help = ref false in
  let files = ref [] in
  let bad_opt = ref None in
  let rec parse = function
    | [] -> ()
    | a :: tl ->
        if a = "--" then files := List.rev_append tl !files
        else if a = "-" then (files := a :: !files; parse tl)
        else if is_option a then begin
          (match a with
           | "-h" | "--help" -> help := true
           | "-w" | "--write" -> write := true
           | "-l" | "--list" -> list_changed := true
           | "--check" -> list_changed := true
           | "-d" | "--diff" -> diff := true
           | "--ast-check" -> ast_check := true
           | _ -> if !bad_opt = None then bad_opt := Some a);
          parse tl
        end else begin
          files := a :: !files;
          parse tl
        end
  in
  parse args;
  let files = List.rev !files in
  if !help then begin
    print_string usage;
    exit 0
  end;
  (match !bad_opt with
   | Some opt ->
       Printf.eprintf "xfmt: unknown option `%s`\n" opt;
       exit 2
   | None -> ());
  if !write && files = [] then begin
    Printf.eprintf "xfmt: -w requires at least one file argument\n";
    exit 2
  end;
  let had_syntax_error = ref false in
  let had_changed = ref false in
  let process_one path src =
    try
      let formatted = Xfmt_lib.format_source src in
      let changed = formatted <> src in
      if changed then had_changed := true;
      (* If a file used CRLF or a BOM, compare against the raw bytes too. *)
      if !ast_check then ()
      else if !list_changed then begin
        if changed then Printf.printf "%s\n" path
      end else if !diff then begin
        if changed then print_diff path src formatted
      end;
      if !write then begin
        if changed then write_file path formatted
      end;
      if not !ast_check && not !list_changed && not !diff && not !write then
        output_string stdout formatted
    with
    | Ast.Error (pos, msg) ->
        report_error path src pos msg;
        had_syntax_error := true
    | Failure msg ->
        report_error path src { Ast.line = 1; col = 1 } msg;
        had_syntax_error := true
  in
  if files = [] then begin
    let src = read_stdin () in
    process_one "<stdin>" src
  end else begin
    List.iter
      (fun path ->
        let src =
          try read_file path
          with Sys_error msg ->
            Printf.eprintf "xfmt: %s\n" msg;
            exit 2
        in
        process_one path src)
      files
  end;
  if !had_syntax_error then exit 1
  else if !list_changed && !had_changed then exit 1
  else exit 0
