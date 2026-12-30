(* Backend and GC selection hooks for the x CLI (Round 4 contract).

   Phase 2B: the default backend is Native x86-64 for debug builds and LLVM IR
   for release builds (zero C); the legacy C backend is selected explicitly
   with --legacy-c.  Backend hooks dispatch through the replaceable callbacks
   below; stage0 wires emit_llvm to Emit_llvm and jit_run to Jit.  The pure-X
   mirror lives in compiler/stage1/src/stage1_cli_hooks.x; both expose the same
   names and defaults.  In the stage1 pure-X compiler the LLVM / native / JIT
   hooks are wired to stage1_backend_api.x; the stage0 OCaml compiler keeps
   them unwired (the unavailable diagnostic mentions "not wired" and "not
   supported" so the selfhost acceptance suite treats them as SKIP) while
   native build/run is implemented by Native_codegen.

   GC selection: --gc=lxr|zgc|greentea|datas, default lxr. *)

type backend = Backend_c | Backend_native | Backend_llvm | Backend_jit | Backend_interp

type gc = Gc_lxr | Gc_zgc | Gc_greentea | Gc_datas

(* Phase 2B switch point: [phase2b_native_llvm_default] is now true, making
   Native x86-64 the debug default and LLVM the release default (mirrored by
   stage1_cli_hooks.x).  The legacy C backend is an explicit compatibility
   switch (--legacy-c). *)
let phase2b_native_llvm_default = true

let default_backend_for ~release =
  if phase2b_native_llvm_default then
    (if release then Backend_llvm else Backend_native)
  else Backend_c

let default_backend = default_backend_for ~release:false
let default_gc = Gc_lxr

let backend_name = function
  | Backend_c -> "c"
  | Backend_native -> "native"
  | Backend_llvm -> "llvm"
  | Backend_jit -> "jit"
  | Backend_interp -> "interp"

let gc_name = function
  | Gc_lxr -> "lxr"
  | Gc_zgc -> "zgc"
  | Gc_greentea -> "greentea"
  | Gc_datas -> "datas"

let gc_names = [ "lxr"; "zgc"; "greentea"; "datas" ]

let parse_gc raw =
  match String.lowercase_ascii (String.trim raw) with
  | "lxr" -> Some Gc_lxr
  | "zgc" -> Some Gc_zgc
  | "greentea" | "green-tea" | "green_tea" -> Some Gc_greentea
  | "datas" -> Some Gc_datas
  | _ -> None

(* Replaceable callbacks.  A [None] result means the backend is not wired in
   this stage; the CLI reports a clear diagnostic and exits 1. *)
type hooks = {
  (* Emit LLVM IR text for [xir] (--emit-llvm <file>). *)
  mutable emit_llvm : Xir.program -> string option;
  (* Run [xir] through the JIT with program arguments; returns the exit code. *)
  mutable jit_run : Xir.program -> string list -> int option;
  (* Run [xir] through the pure-X interpreter; returns the exit code. *)
  mutable interp_run : Xir.program -> string list -> int option;
  (* Select the GC used by native/JIT/interp backends. *)
  mutable gc_select : gc -> unit;
}

let current_gc = ref default_gc

let default_hooks () =
  {
    emit_llvm = (fun p -> Emit_llvm.emit_program_opt p);
    jit_run = (fun p args -> Jit.run_program p args);
    interp_run = (fun _ _ -> None);
    gc_select = (fun g -> current_gc := g);
  }

let hooks = default_hooks ()

let select_gc g =
  current_gc := g;
  hooks.gc_select g

let gc () = !current_gc

let unavailable_message ~backend ~stage =
  Printf.sprintf
    "%s backend is not wired in %s (not supported yet; available: native \
     debug default, LLVM IR release default, C23 backend via --legacy-c); \
     the stage1 pure-X compiler wires the %s backend"
    backend stage backend
