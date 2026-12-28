(* Backend and GC selection hooks for the x CLI (Round 3 contract).

   The default backend is the C23 backend (the legacy oracle) so every
   existing build/test path stays stable until the native/LLVM/JIT/interpreter
   backends are merged in Round 4.  Non-C backends are reachable only through
   explicit options (--native, --emit-llvm <file>, --jit, --interp) and
   dispatch through the replaceable callbacks below.  The pure-X mirror lives
   in compiler/stage1/src/stage1_cli_hooks.x; both expose the same names and
   defaults so Round 4 only replaces the callback bodies.

   GC selection: --gc=lxr|zgc|greentea|datas, default lxr. *)

type backend = Backend_c | Backend_native | Backend_llvm | Backend_jit | Backend_interp

type gc = Gc_lxr | Gc_zgc | Gc_greentea | Gc_datas

let default_backend = Backend_c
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
    emit_llvm = (fun _ -> None);
    jit_run = (fun _ _ -> None);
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
    "%s backend is not wired in %s (available: C23 backend via --legacy-c or default; \
     native via --native); Round 4 merges the stage1 %s backend"
    backend stage backend
