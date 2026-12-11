(** X-Driver (XCA2 section 5.12, ADR-014): the stable compiler-as-library
    API.  All phases are queries over one [X_query] database inside a
    [session]; the CLI is a thin shell over this module (section 5.10.1),
    and LSP/tests embed the same session.

    Stability contract (section 5.12.2): [session], [check_result],
    [diagnostic] and [target] are the public, semver-stable surface.
    FIR/MIR/XIR internals are private to this implementation.

    Pipeline (the XCA2 spine):
      source -> CST (x_syntax) -> FIR (x_semantic, HM + effects)
             -> SSA MIR (x_mir) -> Perceus -> optimise -> XIR (x_xir)
             -> legalise -> backend emit (x_codegen)
    Interpretation runs FIR directly and is the differential oracle. *)

open X_base

exception Driver_error of string

type target = X_abi.target

type config = {
  target : target;
  echo_output : bool;
  verify_ir : bool;
}

let default_config : config =
  { target = X_abi.host_target (); echo_output = false; verify_ir = true }

type session = {
  db : X_query.db;
  config : config;
  sources : source_map;
}

let create_session (config : config) : session =
  { db = X_query.create_db (); config; sources = create_source_map () }

let create_default_session () : session = create_session default_config

let cancel (s : session) : unit = X_query.cancel s.db
let clear_cancel (s : session) : unit = X_query.clear_cancel s.db
let revision (s : session) : int = X_query.revision s.db

let query_stats (s : session) : string = X_query.query_log s.db

let compute_count (s : session) (key : string) : int =
  X_query.compute_count s.db key

(** Register/replace the source of a file; returns the new revision. *)
let set_source (s : session) (file : file_id) (text : string) : int =
  add_source s.sources file text;
  X_query.set_input s.db (Printf.sprintf "source:%d" file) text

let read_file (path : string) : string =
  match open_in_bin path with
  | exception Sys_error msg -> raise (Driver_error msg)
  | ic ->
      let len = in_channel_length ic in
      let buf = really_input_string ic len in
      close_in ic;
      buf

let write_file (path : string) (contents : string) : unit =
  match open_out_bin path with
  | exception Sys_error msg -> raise (Driver_error msg)
  | oc ->
      output_string oc contents;
      close_out oc

(** Load a file from disk into the session as [file]. *)
let set_source_file (s : session) (file : file_id) (path : string) : int =
  set_source s file (read_file path)

(** {1 Queries: cst -> fir -> mir -> xir} *)

let cx_of (s : session) : X_query.cx = { X_query.cx_db = s.db }

let query_cst (s : session) (file : file_id) : X_syntax.parse_result =
  let key = Printf.sprintf "cst:%d" file in
  X_query.cx_query (cx_of s) key (fun () ->
    let src : string =
      X_query.get_input_exn s.db (Printf.sprintf "source:%d" file)
    in
    X_syntax.parse file src)

let query_fir (s : session) (file : file_id) : X_semantic.fir_program =
  let key = Printf.sprintf "fir:%d" file in
  X_query.cx_query (cx_of s) key (fun () ->
    let _cst = query_cst s file in
    let cst : X_syntax.parse_result = X_query.get_input_exn s.db
        (Printf.sprintf "cst:%d" file) in
    X_semantic.infer_program cst.items)

let query_mir (s : session) (file : file_id) : X_mir.mir_program =
  let key = Printf.sprintf "mir:%d" file in
  X_query.cx_query (cx_of s) key (fun () ->
    let fir = query_fir s file in
    let mir = X_mir.lower_program fir in
    if mir.errors <> [] && s.config.verify_ir then
      (* lowering errors are reported through diagnostics(), but keep the
         bodies: unsupported constructs fail MIR verification loudly *)
      mir
    else mir)

(** MIR after Perceus + the optimisation pipeline (verified per pass). *)
let query_mir_opt (s : session) (file : file_id) :
    (X_mir.mir_program, string list) result =
  let key = Printf.sprintf "mir-opt:%d" file in
  X_query.cx_query (cx_of s) key (fun () ->
    let mir = query_mir s file in
    let pipeline : X_mir.mir_pass list =
      [ { pass_name = "perceus"; pass_run = (fun b -> fst (X_mir.run_perceus b)) } ]
    in
    (* Perceus runs on every body first, then the shared optimiser. *)
    let after_perceus =
      { mir with bodies = List.map (fun b -> fst (X_mir.run_perceus b)) mir.bodies }
    in
    ignore pipeline;
    let results =
      List.map
        (fun body ->
          match X_mir.default_pipeline s.config.verify_ir body with
          | Ok b -> Ok b
          | Error errs -> Error errs)
        after_perceus.bodies
    in
    let rec collect (acc : X_mir.mir_body list)
        (l : (X_mir.mir_body, string list) result list) :
        (X_mir.mir_body list, string list) result =
      match l with
      | [] -> Ok (List.rev acc)
      | Ok b :: rest -> collect (b :: acc) rest
      | Error e :: _ -> Error e
    in
    match collect [] results with
    | Ok bodies -> Ok { mir with bodies }
    | Error errs -> Error errs)

let query_xir (s : session) (file : file_id) :
    (X_xir.module_, string list) result =
  let key = Printf.sprintf "xir:%d" file in
  X_query.cx_query (cx_of s) key (fun () ->
    match query_mir_opt s file with
    | Error e -> Error e
    | Ok mir ->
        if mir.errors <> [] then Error mir.errors
        else begin
          let xir = X_xir.from_mir_program mir in
          if s.config.verify_ir then
            match X_xir.verify_module xir with
            | [] -> Ok xir
            | errs -> Error errs
          else Ok xir
        end)

(** {1 Stable API: check / compile / diagnostics / run} *)

type check_result = {
  diagnostics : diagnostic list;
  has_errors : bool;
  fir : X_semantic.fir_program;
  cst : X_syntax.parse_result;
}

let diagnostics (s : session) (file : file_id) : diagnostic list =
  (* check-level diagnostics: syntax + semantics + FIR verification.
     MIR lowering subset limitations are *compile-path* errors (surfaced
     by query_xir/compile), not type errors -- the interpreter oracle
     must still run programs the MIR subset cannot yet lower. *)
  let cst = query_cst s file in
  let fir = query_fir s file in
  let verify_diags =
    List.map
      (fun msg ->
        error_diag ~code:"E0411" ~message:msg ~span:dummy_span ())
      (X_semantic.verify_fir fir)
  in
  cst.diagnostics @ fir.fp_diagnostics @ verify_diags

let check (s : session) (file : file_id) : check_result =
  let cst = query_cst s file in
  let fir = query_fir s file in
  let diags = diagnostics s file in
  { diagnostics = diags; has_errors = has_errors diags; fir; cst }

type artifact = {
  path : string;
  kind : string;
  source_map : string option;
}

type driver_error_msg = string

let compile_to_xir (s : session) (file : file_id) :
    (X_xir.module_, driver_error_msg) result =
  match query_xir s file with
  | Ok m -> Ok m
  | Error errs -> Error (String.concat "; " errs)

let compile_emit_with (s : session) (file : file_id) (backend : string)
    ~(exe : bool) : (string, driver_error_msg) result =
  match compile_to_xir s file with
  | Error e -> Error e
  | Ok xir -> X_codegen.emit ~exe backend s.config.target xir

let compile_emit (s : session) (file : file_id) (backend : string) :
    (string, driver_error_msg) result =
  compile_emit_with s file backend ~exe:true

(** Compile and optionally link.  Linking shells out to the backend's
    link command (section 5.7: driver owns backend selection + linking);
    the generated source file is always written.  The x86 backend needs no
    link step: it emits a finished static ELF executable (or an ET_REL
    object when [link] is false). *)
let compile_to_file (s : session) (file : file_id) (backend : string)
    (output : string) ~(link : bool) :
    (artifact, driver_error_msg) result =
  let x86 = backend = "x86" in
  match compile_emit_with s file backend ~exe:(x86 && link) with
  | Error e -> Error e
  | Ok source -> (
      let ext =
        match backend with
        | "c" -> ".c"
        | "llvm" -> ".ll"
        | "js" -> ".js"
        | "zig" -> ".zig"
        | "x86" -> if link then "" else ".o"
        | "python" -> ".py"
        | "rust" -> ".rs"
        | "java" -> ".java"
        | "csharp" -> ".cs"
        | "ts" -> ".ts"
        | "swift" -> ".swift"
        | "erlang" -> ".erl"
        | _ -> ".gen"
      in
      let src_name = output ^ ext in
      (try write_file src_name source
       with Driver_error msg -> raise (Driver_error msg));
      if backend = "llvm" then
        (* the LLVM backend's heap runtime is a small C compilation unit
           written next to the .ll file *)
        (try write_file (output ^ ".xruntime.c") X_codegen.llvm_c_runtime
         with Driver_error msg -> raise (Driver_error msg));
      if backend = "x86" then begin
        (* static ELF: chmod +x on POSIX hosts; Windows cannot exec it but
           the file is still a valid Linux binary *)
        if link && Sys.os_type <> "Win32" then
          ignore (Sys.command (Printf.sprintf "chmod +x %s" src_name));
        Ok { path = src_name; kind = backend; source_map = None }
      end
      else if link then begin
        match X_codegen.link_command backend [ src_name ] output with
        | None -> Error ("backend " ^ backend ^ " has no link step")
        | Some cmd ->
            let cmdline = String.concat " " cmd in
            let rc = Sys.command cmdline in
            if rc <> 0 then
              Error
                (Printf.sprintf "link command failed (%d): %s" rc cmdline)
            else Ok { path = output; kind = backend; source_map = None }
      end else Ok { path = src_name; kind = backend; source_map = None })

(** Run via the FIR interpreter (the differential oracle). *)
let run_interpreted (s : session) (file : file_id) :
    X_interpreter.run_result =
  let fir = query_fir s file in
  X_interpreter.run_program ~echo:s.config.echo_output fir

(** Source positions -> definitions, for LSP-style queries (section
    5.10.3).  [pos] is a byte offset; returns the function/global whose
    span contains it, if any. *)
let definition_at (s : session) (file : file_id) (pos : int) :
    string option =
  let cst = query_cst s file in
  (* the identifier token at [pos]... *)
  let ident_at =
    List.find_opt
      (fun (t : X_syntax.token) ->
        match t.kind with
        | X_syntax.T_ident ->
            t.span.start <= pos && pos < t.span.end_
        | _ -> false)
      cst.tokens
  in
  (match ident_at with
   | None -> None
   | Some tok -> (
       (* ...resolved against top-level definition names *)
       let name_of_item (it : X_syntax.item) : string option =
         match it.ikind with
         | X_syntax.I_function f -> Some f.fn_name
         | X_syntax.I_let l -> Some l.li_name
         | X_syntax.I_enum e -> Some e.en_name
         | X_syntax.I_record r -> Some r.rd_name
         | _ -> None
       in
       List.find_opt
         (fun it -> name_of_item it = Some tok.text)
         cst.items
       |> Option.map (fun it ->
              match name_of_item it with Some n -> n | None -> "")))

(** {1 --emit rendering (section 5.10.2): one pass, real options} *)

type emit_kind =
  | Emit_tokens
  | Emit_cst
  | Emit_ast
  | Emit_fir
  | Emit_mir
  | Emit_mir_opt
  | Emit_xir
  | Emit_xir_legal
  | Emit_backend of string

let emit_kind_of_string = function
  | "tokens" -> Some Emit_tokens
  | "cst" -> Some Emit_cst
  | "ast" -> Some Emit_ast
  | "hir" -> Some Emit_ast (* HIR facade == AST in this implementation *)
  | "fir" -> Some Emit_fir
  | "mir" -> Some Emit_mir
  | "mir-opt" -> Some Emit_mir_opt
  | "xir" -> Some Emit_xir
  | "xir-legal" -> Some Emit_xir_legal
  | "c" | "llvm" | "js" | "zig" | "x86" | "python" | "rust" | "java"
    | "csharp" | "ts" | "swift" | "erlang" as b -> Some (Emit_backend b)
  | _ -> None

let emit (s : session) (file : file_id) (kind : emit_kind) :
    (string, driver_error_msg) result =
  match kind with
  | Emit_tokens ->
      let cst = query_cst s file in
      Ok
        (String.concat "\n"
           (List.map
              (fun t ->
                Printf.sprintf "%d:%d %s" t.X_syntax.span.start
                  t.X_syntax.span.end_ t.X_syntax.text)
              cst.tokens))
  | Emit_cst ->
      let cst = query_cst s file in
      Ok (X_syntax.cst_to_string cst.cst)
  | Emit_ast ->
      let cst = query_cst s file in
      Ok (X_syntax.format_program cst.items)
  | Emit_fir ->
      let fir = query_fir s file in
      Ok (X_semantic.fir_program_to_string fir)
  | Emit_mir ->
      let mir = query_mir s file in
      Ok (X_mir.mir_program_to_string mir)
  | Emit_mir_opt -> (
      match query_mir_opt s file with
      | Ok mir -> Ok (X_mir.mir_program_to_string mir)
      | Error errs -> Error (String.concat "; " errs))
  | Emit_xir -> (
      match query_xir s file with
      | Ok m -> Ok (X_xir.module_to_string m)
      | Error errs -> Error (String.concat "; " errs))
  | Emit_xir_legal -> (
      match query_xir s file with
      | Error errs -> Error (String.concat "; " errs)
      | Ok m -> (
          match X_codegen.legalize "c" m with
          | Ok m' -> Ok (X_xir.module_to_string m')
          | Error e -> Error e))
  | Emit_backend backend -> compile_emit s file backend

let explain_diagnostic (code : string) : string =
  let table =
    [
      ("E0001", "expected token missing: insert the expected token");
      ("E0308", "type mismatch: the two types are incompatible (dynamic is not a wildcard)");
      ("E0309", "arity/assignment error: check the argument count or declare the binding mutable");
      ("E0201", "unresolved name: check spelling, imports and declaration order");
      ("E1003", "occurs check failed: the inferred type would be infinite");
      ("E0410", "MIR lowering error: construct not in the MIR subset");
      ("E0411", "FIR verification failed: compiler bug, please report");
    ]
  in
  match List.assoc_opt code table with
  | Some explanation -> Printf.sprintf "%s: %s" code explanation
  | None -> Printf.sprintf "%s: no explanation available" code
