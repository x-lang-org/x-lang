(* Per-function analyses shared by the stage0 IR pipeline, facts emitter and
   optimizer passes.  Mirrors the small, dependency-free analysis vocabulary
   FTLC attaches to each function (features, use/def facts, effects). *)

open Xir

let kind_at (f : func) s =
  if s >= 0 && s < Array.length f.xslot_kinds then f.xslot_kinds.(s)
  else SKUnknown

let scalar_kind = function SKInt | SKFloat | SKBool | SKChar -> true | _ -> false

let is_int_kind = function SKInt -> true | _ -> false
let is_bool_kind = function SKBool -> true | _ -> false
let is_char_kind = function SKChar -> true | _ -> false
let is_float_kind = function SKFloat -> true | _ -> false

let int_arith_ops = [ "+"; "-"; "*"; "/"; "%"; "&"; "|"; "^"; "<<"; ">>" ]
let cmp_ops = [ "=="; "!="; "<"; "<="; ">"; ">=" ]

(* Complete use/def fact table for XIR instructions (kept in sync with the
   backend's own table by the architecture tests). *)
let instr_uses_defs = function
  | ConstInt (d, _) | ConstFloatBits (d, _) | ConstBool (d, _)
  | ConstChar (d, _) | ConstString (d, _) | ConstUnit d | ConstNone d
  | GetGlobal (d, _) -> ([], [ d ])
  | Move (d, s) -> ([ s ], [ d ])
  | Unary (d, _, a) -> ([ a ], [ d ])
  | Binary (d, _, a, b) -> ([ a; b ], [ d ])
  | MakeRange (d, a, b, _) -> ([ a; b ], [ d ])
  | IsType (d, s, _) | AsType (d, s, _) | ToStringValue (d, s) -> ([ s ], [ d ])
  | ConcatString (d, a, b) -> ([ a; b ], [ d ])
  | MakeList (d, xs) | MakeTuple (d, xs) | RecordNew (d, _, xs)
  | ChoiceNew (d, _, _, xs) -> (xs, [ d ])
  | MakeMap (d, pairs) -> (List.concat_map (fun (k, v) -> [ k; v ]) pairs, [ d ])
  | IndexGet (d, o, i) | TypedIndexGet (d, o, i) | TypedStringGet (d, o, i)
  | TypedBuilderAppendChar (d, o, i) -> ([ o; i ], [ d ])
  | IndexSet (o, i, v) | TypedIndexSet (o, i, v) -> ([ o; i; v ], [])
  | SliceGet (d, o, start, stop) ->
      let uses =
        o
        :: ((match start with StartNone -> [] | StartSlot x -> [ x ])
            @ (match stop with StopNone -> [] | StopUntil x | StopThrough x -> [ x ]))
      in
      (uses, [ d ])
  | FieldGet (d, o, _) | TupleGet (d, o, _) | TypedFieldGet (d, o, _, _, _)
  | MemberGet (d, o, _) -> ([ o ], [ d ])
  | FieldSet (o, _, v) | MemberSet (o, _, v) -> ([ o; v ], [])
  | TypedFieldSet (o, _, _, _, v) -> ([ o; v ], [])
  | ChoiceTest (d, s, _, _) -> ([ s ], [ d ])
  | Call (d, _, xs) | Builtin (d, _, xs) -> (xs, [ d ])
  | InlineAsm (d, _, outputs, inputs, _) ->
      let out_uses =
        List.filter_map
          (fun (c, s) -> if String.length c > 0 && c.[0] = '+' then Some s else None)
          outputs
      in
      (List.map snd inputs @ out_uses, d :: List.map snd outputs)
  | CallClosure (d, fn, args) -> (fn :: List.map snd args, [ d ])
  | MakeClosure (d, _, caps) -> (caps, [ d ])
  | BoxNew (d, init) -> ([ init ], [ d ])
  | BoxGet (d, box) -> ([ box ], [ d ])
  | BoxSet (box, v) -> ([ box; v ], [])
  | ChannelNew d -> ([], [ d ])
  | ChannelSend (ch, v) -> ([ ch; v ], [])
  | ChannelReceive (d, ch) -> ([ ch ], [ d ])
  | MethodCall (d, o, _, xs) -> (o :: xs, [ d ])
  | TypedListLength (d, o) | TypedBuilderClear (d, o) | TypedBuilderToString (d, o) -> ([ o ], [ d ])
  | IterNew (d, s) -> ([ s ], [ d ])
  | IterStep (c, it, k, v) -> ([ it ], [ c; k; v ])
  | SetGlobal (_, s) | JumpIfFalse (s, _) | JumpIfTrue (s, _) | Throw s
  | SetThrow s | Return (Some s) -> ([ s ], [])
  | GetThrown d -> ([], [ d ])
  | Jump _ | JumpIfThrow _ | ClearThrow | Rethrow | Fail _ | Return None
  | Nop | Label _ -> ([], [])

let pure_removable = function
  | ConstInt _ | ConstFloatBits _ | ConstBool _ | ConstChar _
  | ConstUnit _ | ConstNone _ | Move _ -> true
  | _ -> false

let is_terminator = function
  | Jump _ | Return _ | Throw _ | Rethrow | Fail _ -> true
  | _ -> false

let has_fallthrough_jump body =
  let rec loop = function
    | Jump a :: Label b :: _ when a = b -> true
    | _ :: tl -> loop tl
    | [] -> false
  in
  loop body

let has_dead_after_terminator body =
  let rec loop reachable = function
    | [] -> false
    | Label _ :: tl -> loop true tl
    | _ :: _ when not reachable -> true
    | ins :: tl -> loop (not (is_terminator ins)) tl
  in
  loop true body

let has_cond_jump body =
  List.exists
    (function JumpIfFalse _ | JumpIfTrue _ -> true | _ -> false)
    body

let has_nop body = List.exists (function Nop -> true | _ -> false) body

let has_pure_def body = List.exists pure_removable body

let has_copy_move (f : func) body =
  List.exists
    (function
      | Move (d, s) ->
          d = s
          || (scalar_kind (kind_at f d) && kind_at f d = kind_at f s && d <> s)
      | _ -> false)
    body

let cse_ops =
  [ "+"; "-"; "*"; "&"; "|"; "^"; "<<"; ">>"; "=="; "!="; "<"; "<="; ">";
    ">="; "and"; "or" ]

let has_cse_candidate (f : func) body =
  let k = function SKInt | SKBool -> true | _ -> false in
  List.exists
    (function
      | Unary (d, op, a) ->
          List.mem op cse_ops && k (kind_at f d) && k (kind_at f a)
      | Binary (d, op, a, b) ->
          List.mem op cse_ops && k (kind_at f d) && k (kind_at f a)
          && k (kind_at f b)
      | _ -> false)
    body

let has_loop body =
  let labels = Hashtbl.create 17 in
  List.iteri
    (fun i ins -> match ins with Label l -> Hashtbl.replace labels l i | _ -> ())
    body;
  let found = ref false in
  List.iteri
    (fun i ins ->
       match ins with
       | Jump l | JumpIfFalse (_, l) | JumpIfTrue (_, l) -> (
           match Hashtbl.find_opt labels l with
           | Some h when h <= i -> found := true
           | _ -> ())
       | _ -> ())
    body;
  !found

let string_prefix ~prefix s =
  let n = String.length prefix in
  String.length s >= n && String.sub s 0 n = prefix

let is_syscall_builtin name =
  List.exists
    (fun p -> string_prefix ~prefix:p name)
    [
      "_runtime_fs_"; "_runtime_io_"; "_runtime_os_"; "_runtime_process_";
      "_runtime_time_"; "_runtime_thread_"; "_runtime_sync_"; "_runtime_net_";
      "_runtime_socket_"; "_runtime_linux_"; "_runtime_posix_"; "_runtime_win_";
      "_runtime_ffi_"; "_runtime_x86_"; "_runtime_cpu_"; "_runtime_crypto_";
      "_runtime_pty_"; "_runtime_filelock_"; "_runtime_signal_";
    ]

let is_alloc_builtin name =
  name = "new_string_builder" || name = "read_stdin_all"
  || name = "argument_string" || name = "clock_seconds"

(* Coarse direct effects.  Interprocedural propagation below makes calls
   conservative: unknown/dynamic dispatch is treated as potentially throwing,
   allocating and issuing a syscall rather than silently assuming purity. *)
let direct_effects_of_instr = function
  | Throw _ | SetThrow _ | Rethrow | Fail _ -> (`Throw, `NoAlloc, `NoSyscall)
  | Call _ | CallClosure _ | MethodCall _ -> (`MaybeThrow, `MaybeAlloc, `MaybeSyscall)
  | Builtin (_, name, _) ->
      let alloc = is_alloc_builtin name in
      let sys = is_syscall_builtin name in
      (`MaybeThrow, (if alloc then `MaybeAlloc else `NoAlloc),
       (if sys then `MaybeSyscall else `NoSyscall))
  | InlineAsm _ -> (`MaybeThrow, `NoAlloc, `MaybeSyscall)
  | Unary (_, "-", _) -> (`MaybeThrow, `NoAlloc, `NoSyscall)
  | Binary _ -> (`MaybeThrow, `NoAlloc, `NoSyscall)
  | ConstString _ | ConcatString _ | ToStringValue _ | MakeList _
  | MakeMap _ | MakeTuple _ | RecordNew _ | ChoiceNew _ | MakeClosure _
  | BoxNew _ | ChannelNew _ | IterNew _ | MakeRange _ | SliceGet _
  | TypedBuilderAppendChar _ | TypedBuilderToString _ ->
      (`MaybeThrow, `MaybeAlloc, `NoSyscall)
  | IndexGet _ | IndexSet _ | TypedIndexGet _ | TypedIndexSet _
  | TypedStringGet _ | FieldGet _ | FieldSet _ | TypedFieldGet _
  | TypedFieldSet _ | MemberGet _ | MemberSet _ | ChoiceTest _
  | TupleGet _ | BoxGet _ | BoxSet _ | ChannelSend _ | ChannelReceive _
  | IterStep _ | AsType _ | TypedListLength _ | TypedBuilderClear _ ->
      (`MaybeThrow, `NoAlloc, `NoSyscall)
  | _ -> (`NoThrow, `NoAlloc, `NoSyscall)

type effects = {
  may_throw : bool;
  allocates : bool;
  syscall : bool;
}

let direct_effects (f : func) =
  List.fold_left
    (fun acc ins ->
       let t, a, s = direct_effects_of_instr ins in
       {
         may_throw = acc.may_throw || t <> `NoThrow;
         allocates = acc.allocates || a <> `NoAlloc;
         syscall = acc.syscall || s <> `NoSyscall;
       })
    { may_throw = false; allocates = false; syscall = false }
    f.xbody

let call_targets (f : func) =
  List.filter_map
    (function Call (_, name, _) -> Some name | _ -> None)
    f.xbody

let program_effects (prog : program) : (string, effects) Hashtbl.t =
  let tbl = Hashtbl.create (List.length prog.functions * 2 + 7) in
  let edges = Hashtbl.create 17 in
  List.iter
    (fun (f : func) ->
       Hashtbl.replace tbl f.xname (direct_effects f);
       Hashtbl.replace edges f.xname (call_targets f))
    prog.functions;
  let changed = ref true in
  let guard = ref 0 in
  while !changed && !guard < 100 do
    changed := false;
    incr guard;
    List.iter
      (fun (f : func) ->
         let cur = Hashtbl.find tbl f.xname in
         let targets = match Hashtbl.find_opt edges f.xname with Some t -> t | None -> [] in
         List.iter
           (fun target ->
              let ext =
                match Hashtbl.find_opt tbl target with
                | Some e -> e
                | None -> { may_throw = true; allocates = true; syscall = true }
              in
              let merged =
                {
                  may_throw = cur.may_throw || ext.may_throw;
                  allocates = cur.allocates || ext.allocates;
                  syscall = cur.syscall || ext.syscall;
                }
              in
              if merged <> cur then begin
                Hashtbl.replace tbl f.xname merged;
                changed := true
              end)
           targets)
      prog.functions
  done;
  tbl

let effects_of_body ~lookup body =
  List.fold_left
    (fun acc ins ->
       let t, a, s = direct_effects_of_instr ins in
       let base =
         {
           may_throw = acc.may_throw || t <> `NoThrow;
           allocates = acc.allocates || a <> `NoAlloc;
           syscall = acc.syscall || s <> `NoSyscall;
         }
       in
       match ins with
       | Call (_, name, _) -> (
           let ext =
             match lookup name with
             | Some e -> e
             | None -> { may_throw = true; allocates = true; syscall = true }
           in
           {
             may_throw = base.may_throw || ext.may_throw;
             allocates = base.allocates || ext.allocates;
             syscall = base.syscall || ext.syscall;
           })
       | _ -> base)
    { may_throw = false; allocates = false; syscall = false }
    body

let features_of_func (f : func) : string list =
  let body = f.xbody in
  let has_int_arith = ref false
  and has_float_ops = ref false
  and has_bool_ops = ref false
  and has_scalar_const = ref false
  and has_closures = ref false
  and has_strings = ref false
  and has_globals = ref false
  and has_asm = ref false
  and has_throws = ref false
  and has_calls = ref false
  and has_allocations = ref false
  and has_control_flow = ref false in
  List.iter
    (fun ins ->
       (match ins with
        | ConstInt _ | ConstFloatBits _ | ConstBool _ | ConstChar _ ->
            has_scalar_const := true
        | ConstString _ | ConcatString _ | ToStringValue _ | TypedStringGet _
        | TypedBuilderAppendChar _ | TypedBuilderToString _ | TypedBuilderClear _ ->
            has_strings := true
        | GetGlobal _ | SetGlobal _ -> has_globals := true
        | InlineAsm _ -> has_asm := true
        | Call _ | Builtin _ -> has_calls := true
        | CallClosure _ | MakeClosure _ | BoxNew _ | BoxGet _ | BoxSet _ ->
            has_closures := true
        | MethodCall _ -> has_calls := true
        | Throw _ | SetThrow _ | ClearThrow | GetThrown _ | JumpIfThrow _
        | Rethrow | Fail _ ->
            has_throws := true
        | MakeList _ | MakeMap _ | MakeTuple _ | RecordNew _ | ChoiceNew _
        | MakeRange _ | IterNew _ | ChannelNew _ | SliceGet _ ->
            has_allocations := true
        | Label _ | Jump _ | JumpIfFalse _ | JumpIfTrue _ | Return _
        | JumpIfThrow _ ->
            has_control_flow := true
        | _ -> ());
       match ins with
       | Unary (d, _, a) when is_int_kind (kind_at f d) || is_int_kind (kind_at f a) ->
           has_int_arith := true
       | Unary (d, _, a) when is_float_kind (kind_at f d) || is_float_kind (kind_at f a) ->
           has_float_ops := true
       | Unary (d, _, a) when is_bool_kind (kind_at f d) || is_bool_kind (kind_at f a) ->
           has_bool_ops := true
       | Unary _ -> ()
       | Binary (d, op, a, b) ->
           let kd = kind_at f d and ka = kind_at f a and kb = kind_at f b in
           if is_float_kind kd || is_float_kind ka || is_float_kind kb then
             has_float_ops := true;
           if is_bool_kind kd || is_bool_kind ka || is_bool_kind kb then
             has_bool_ops := true;
           if op = "and" || op = "or" || List.mem op cmp_ops then
             has_bool_ops := true;
           if List.mem op int_arith_ops && (is_int_kind kd || is_int_kind ka || is_int_kind kb) then
             has_int_arith := true
       | _ -> ())
    body;
  let add cond name acc = if cond then name :: acc else acc in
  []
  |> add (has_nop body) "has_nop"
  |> add (has_dead_after_terminator body) "has_dead_after_terminator"
  |> add (has_fallthrough_jump body) "has_fallthrough_jump"
  |> add (has_cond_jump body) "has_cond_jump"
  |> add (has_pure_def body) "has_pure_defs"
  |> add !has_scalar_const "has_scalar_const"
  |> add !has_int_arith "has_int_arith"
  |> add !has_float_ops "has_float_ops"
  |> add !has_bool_ops "has_bool_ops"
  |> add !has_closures "has_closures"
  |> add !has_strings "has_strings"
  |> add !has_globals "has_globals"
  |> add !has_asm "has_asm"
  |> add !has_throws "has_throws"
  |> add !has_calls "has_calls"
  |> add !has_allocations "has_allocations"
  |> add !has_control_flow "has_control_flow"
  |> add (has_copy_move f body) "has_copy_move"
  |> add (has_cse_candidate f body) "has_cse_candidate"
  |> add (has_loop body) "has_loop"
  |> List.sort_uniq String.compare
