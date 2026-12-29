(* Stage0 JIT entry surface for xcli_hooks wiring.
   The stage0 compiler already has a complete pure-XIR -> x86-64 machine-code
   backend in Native_codegen (no C compiler, assembler or interpreter).  This
   module exposes a hooks-compatible runner that generates that real x86-64
   image and executes it, returning the process exit code.  The self-hosted
   compiler's stage1_jit.x performs direct in-memory VirtualAlloc RWX JIT
   execution with runtime function-pointer trampolines; this OCaml module is
   the stage0 bootstrap surface for the same hook contract. *)

let compile_program (p : Xir.program) : bytes * int =
  Native_codegen.compile_program p

let run_program (p : Xir.program) (args : string list) : int option =
  try
    let image, _entry = compile_program p in
    let suffix = if Sys.win32 then ".exe" else "" in
    let tmp = Filename.temp_file "x_jit_" suffix in
    let oc = open_out_bin tmp in
    output_string oc (Bytes.to_string image);
    close_out oc;
    let argv = Array.of_list (tmp :: args) in
    let pid =
      Unix.create_process tmp argv Unix.stdin Unix.stdout Unix.stderr
    in
    let _, status = Unix.waitpid [] pid in
    (try Sys.remove tmp with _ -> ());
    match status with
    | Unix.WEXITED code -> Some code
    | Unix.WSIGNALED s -> Some (128 + s)
    | Unix.WSTOPPED s -> Some (128 + s)
  with _ -> None

let run_program_exn (p : Xir.program) (args : string list) : int =
  match run_program p args with
  | Some code -> code
  | None -> failwith "stage0 jit: machine-code generation/execution failed"

let jit_run = run_program
