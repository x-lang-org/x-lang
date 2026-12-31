(* Gated, semantics-preserving XIR optimization passes.

   Every pass is expressed as an independent function transform.  The
   pipeline wrapper (Xir_pipeline) gates it on function features and verifies
   that skipped passes leave the function untouched and that passes declaring
   a required change really changed something. *)

open Xir

type cval =
  | CInt of int64
  | CFloat of int64
  | CBool of bool
  | CChar of int

let scalar_kind = function
  | SKInt | SKFloat | SKBool | SKChar -> true
  | _ -> false

let val_of_instr = function
  | ConstInt (_, v) -> Some (CInt v)
  | ConstFloatBits (_, b) -> Some (CFloat b)
  | ConstBool (_, b) -> Some (CBool b)
  | ConstChar (_, c) -> Some (CChar c)
  | _ -> None

let instr_of_cval d = function
  | CInt v -> ConstInt (d, v)
  | CFloat b -> ConstFloatBits (d, b)
  | CBool b -> ConstBool (d, b)
  | CChar c -> ConstChar (d, c)

let clear_defs env ins =
  let _, defs = Xir_analysis.instr_uses_defs ins in
  List.iter (fun d -> Hashtbl.remove env d) defs

let kind_at f s = Xir_analysis.kind_at f s

let safe_add a b =
  if (b > 0L && a > Int64.sub Int64.max_int b)
     || (b < 0L && a < Int64.sub Int64.min_int b)
  then None
  else Some (Int64.add a b)

let safe_sub a b =
  if (b < 0L && a > Int64.add Int64.max_int b)
     || (b > 0L && a < Int64.add Int64.min_int b)
  then None
  else Some (Int64.sub a b)

let safe_mul a b =
  if a = 0L || b = 0L then Some 0L
  else if (a = Int64.min_int && b = -1L) || (a = -1L && b = Int64.min_int) then None
  else
    let r = Int64.mul a b in
    if Int64.div r b = a then Some r else None

let safe_int_bin op a b =
  match op with
  | "+" -> safe_add a b
  | "-" -> safe_sub a b
  | "*" -> safe_mul a b
  | "/" ->
      if b = 0L || (a = Int64.min_int && b = -1L) then None
      else Some (Int64.div a b)
  | "%" ->
      if b = 0L then None
      else if a = Int64.min_int && b = -1L then Some 0L
      else Some (Int64.rem a b)
  | "&" -> Some (Int64.logand a b)
  | "|" -> Some (Int64.logor a b)
  | "^" -> Some (Int64.logxor a b)
  | "<<" ->
      if b < 0L || b > 63L then None
      else Some (Int64.shift_left a (Int64.to_int b))
  | ">>" ->
      if b < 0L || b > 63L then None
      else Some (Int64.shift_right a (Int64.to_int b))
  | _ -> None

let int_cmp op a b =
  match op with
  | "==" -> Some (a = b)
  | "!=" -> Some (a <> b)
  | "<" -> Some (a < b)
  | "<=" -> Some (a <= b)
  | ">" -> Some (a > b)
  | ">=" -> Some (a >= b)
  | _ -> None

let char_cmp op a b =
  let a = Int64.of_int a and b = Int64.of_int b in
  int_cmp op a b

let bool_cmp op a b =
  match op with
  | "==" -> Some (a = b)
  | "!=" -> Some (a <> b)
  | _ -> None

(* ---------- pass: local constant folding + constant moves ---------- *)

let local_const_fold (f : func) : func =
  let env : (int, cval) Hashtbl.t = Hashtbl.create 31 in
  let changed = ref false in
  let rec loop acc = function
    | [] -> List.rev acc
    | (Label _ as ins) :: tl ->
        Hashtbl.clear env;
        loop (ins :: acc) tl
    | ((Jump _ | Throw _ | Rethrow | Fail _) as ins) :: tl ->
        Hashtbl.clear env;
        loop (ins :: acc) tl
    | (JumpIfThrow _ as ins) :: tl ->
        loop (ins :: acc) tl
    | (Return _ as ins) :: tl ->
        Hashtbl.clear env;
        loop (ins :: acc) tl
    | (ConstInt (d, v) as ins) :: tl ->
        Hashtbl.replace env d (CInt v);
        loop (ins :: acc) tl
    | (ConstFloatBits (d, b) as ins) :: tl ->
        Hashtbl.replace env d (CFloat b);
        loop (ins :: acc) tl
    | (ConstBool (d, b) as ins) :: tl ->
        Hashtbl.replace env d (CBool b);
        loop (ins :: acc) tl
    | (ConstChar (d, c) as ins) :: tl ->
        Hashtbl.replace env d (CChar c);
        loop (ins :: acc) tl
    | (Move (d, s) as ins) :: tl ->
        let kd = kind_at f d and ks = kind_at f s in
        let src = Hashtbl.find_opt env s in
        clear_defs env ins;
        (match src with
         | Some cv when kd = ks && scalar_kind kd ->
             changed := true;
             Hashtbl.replace env d cv;
             loop (instr_of_cval d cv :: acc) tl
         | _ -> loop (ins :: acc) tl)
    | (Unary (d, op, a) as ins) :: tl ->
        let kd = kind_at f d and ka = kind_at f a in
        let folded =
          match op, Hashtbl.find_opt env a with
          | "-", Some (CInt v) when kd = SKInt && ka = SKInt && v <> Int64.min_int ->
              Some (CInt (Int64.neg v))
          | "+", Some (CInt v) when kd = SKInt && ka = SKInt -> Some (CInt v)
          | "~", Some (CInt v) when kd = SKInt && ka = SKInt ->
              Some (CInt (Int64.lognot v))
          | "not", Some (CBool b) when kd = SKBool && ka = SKBool ->
              Some (CBool (not b))
          | _ -> None
        in
        clear_defs env ins;
        (match folded with
         | Some cv ->
             changed := true;
             Hashtbl.replace env d cv;
             loop (instr_of_cval d cv :: acc) tl
         | None -> loop (ins :: acc) tl)
    | (Binary (d, op, a, b) as ins) :: tl ->
        let kd = kind_at f d and ka = kind_at f a and kb = kind_at f b in
        let va = Hashtbl.find_opt env a and vb = Hashtbl.find_opt env b in
        let folded =
          match va, vb with
          | Some (CInt x), Some (CInt y) when ka = SKInt && kb = SKInt -> (
              if kd = SKInt then
                match safe_int_bin op x y with
                | Some r -> Some (CInt r)
                | None -> None
              else if kd = SKBool then
                match int_cmp op x y with
                | Some r -> Some (CBool r)
                | None -> None
              else None)
          | Some (CChar x), Some (CChar y) when ka = SKChar && kb = SKChar && kd = SKBool ->
              (match char_cmp op x y with Some r -> Some (CBool r) | None -> None)
          | Some (CBool x), Some (CBool y) when ka = SKBool && kb = SKBool && kd = SKBool -> (
              match op with
              | "and" -> Some (CBool (x && y))
              | "or" -> Some (CBool (x || y))
              | _ -> (match bool_cmp op x y with Some r -> Some (CBool r) | None -> None))
          | _ -> None
        in
        clear_defs env ins;
        (match folded with
         | Some cv ->
             changed := true;
             Hashtbl.replace env d cv;
             loop (instr_of_cval d cv :: acc) tl
         | None -> loop (ins :: acc) tl)
    | ins :: tl ->
        clear_defs env ins;
        loop (ins :: acc) tl
  in
  let body = loop [] f.xbody in
  if !changed then { f with xbody = body } else f

(* ---------- pass: constant conditional branch simplification ---------- *)

let simplify_branches (f : func) : func =
  let env : (int, bool) Hashtbl.t = Hashtbl.create 17 in
  let changed = ref false in
  let rec loop acc = function
    | [] -> List.rev acc
    | (Label _ as ins) :: tl ->
        Hashtbl.clear env;
        loop (ins :: acc) tl
    | ((Jump _ | Throw _ | Rethrow | Fail _) as ins) :: tl ->
        Hashtbl.clear env;
        loop (ins :: acc) tl
    | (Return _ as ins) :: tl ->
        Hashtbl.clear env;
        loop (ins :: acc) tl
    | (ConstBool (d, b) as ins) :: tl ->
        Hashtbl.replace env d b;
        loop (ins :: acc) tl
    | (Move (d, s) as ins) :: tl ->
        let kd = kind_at f d and ks = kind_at f s in
        let src = Hashtbl.find_opt env s in
        clear_defs env ins;
        (match src with
         | Some b when kd = SKBool && ks = SKBool ->
             Hashtbl.replace env d b;
             loop (ins :: acc) tl
         | _ -> loop (ins :: acc) tl)
    | (JumpIfFalse (s, l) as ins) :: tl -> (
        if kind_at f s = SKBool then
          match Hashtbl.find_opt env s with
          | Some true ->
              changed := true;
              loop acc tl
          | Some false ->
              changed := true;
              Hashtbl.clear env;
              loop (Jump l :: acc) tl
          | None -> loop (ins :: acc) tl
        else loop (ins :: acc) tl)
    | (JumpIfTrue (s, l) as ins) :: tl -> (
        if kind_at f s = SKBool then
          match Hashtbl.find_opt env s with
          | Some true ->
              changed := true;
              Hashtbl.clear env;
              loop (Jump l :: acc) tl
          | Some false ->
              changed := true;
              loop acc tl
          | None -> loop (ins :: acc) tl
        else loop (ins :: acc) tl)
    | ins :: tl ->
        clear_defs env ins;
        loop (ins :: acc) tl
  in
  let body = loop [] f.xbody in
  if !changed then { f with xbody = body } else f

(* ---------- pass: remove Nop ---------- *)

let nop_elim (f : func) : func =
  let body = List.filter (function Nop -> false | _ -> true) f.xbody in
  { f with xbody = body }

(* ---------- pass: remove unreachable instructions between labels ---------- *)

let unreachable_elim (f : func) : func =
  let changed = ref false in
  let rec loop reachable acc = function
    | [] -> List.rev acc
    | (Label _ as ins) :: tl -> loop true (ins :: acc) tl
    | ins :: tl when not reachable ->
        changed := true;
        loop false acc tl
    | ins :: tl ->
        let next_reachable = not (Xir_analysis.is_terminator ins) in
        loop next_reachable (ins :: acc) tl
  in
  let body = loop true [] f.xbody in
  if !changed then { f with xbody = body } else f

(* ---------- pass: remove jump-to-next-label ---------- *)

let fallthrough_jump (f : func) : func =
  let changed = ref false in
  let rec loop acc = function
    | Jump a :: (Label b as lbl) :: tl when a = b ->
        changed := true;
        loop acc (lbl :: tl)
    | ins :: tl -> loop (ins :: acc) tl
    | [] -> List.rev acc
  in
  let body = loop [] f.xbody in
  if !changed then { f with xbody = body } else f

(* ---------- pass: dead pure scalar definitions via CFG liveness ---------- *)

let chunk_of_instr ins =
  match ins with
  | ConstInt (d, _) | ConstFloatBits (d, _) | ConstBool (d, _)
  | ConstChar (d, _) | ConstUnit d | ConstNone d | Move (d, _) -> Some d
  | _ -> None

let dead_pure (f : func) : func =
  let body0 = f.xbody in
  let ns = max 1 f.xnslots in
  let word_bits = Sys.int_size - 1 in
  let nw = (ns + word_bits - 1) / word_bits in
  let has_bit arr s =
    s >= 0 && s < ns
    && (arr.(s / word_bits) land (1 lsl (s mod word_bits))) <> 0
  in
  let set_bit arr s =
    if s >= 0 && s < ns then
      arr.(s / word_bits) <- arr.(s / word_bits) lor (1 lsl (s mod word_bits))
  in
  let union_into dst src =
    let changed = ref false in
    for w = 0 to nw - 1 do
      let v = dst.(w) lor src.(w) in
      if v <> dst.(w) then begin
        dst.(w) <- v;
        changed := true
      end
    done;
    !changed
  in
  let rec eliminate body =
    let n = List.length body in
    if n = 0 then ([], false)
    else begin
      let arr = Array.of_list body in
      let label_idx = Hashtbl.create 17 in
      Array.iteri
        (fun i ins -> match ins with Label l -> Hashtbl.replace label_idx l i | _ -> ())
        arr;
      let succs = Array.make n [] in
      let target l =
        match Hashtbl.find_opt label_idx l with Some j -> [ j ] | None -> []
      in
      for i = 0 to n - 1 do
        succs.(i) <-
          (match arr.(i) with
           | Jump l -> target l
           | JumpIfFalse (_, l) | JumpIfTrue (_, l) | JumpIfThrow l ->
               let t = target l in
               if i + 1 < n then (i + 1) :: t else t
           | Return _ | Throw _ | Rethrow | Fail _ -> []
           | _ -> if i + 1 < n then [ i + 1 ] else [])
      done;
      let preds = Array.make n [] in
      for i = 0 to n - 1 do
        List.iter (fun s -> if s >= 0 && s < n then preds.(s) <- i :: preds.(s)) succs.(i)
      done;
      let uses = Array.make n [||] in
      let defs = Array.make n [||] in
      Array.iteri
        (fun i ins ->
           let u, d = Xir_analysis.instr_uses_defs ins in
           let mk xs =
             let a = Array.make nw 0 in
             List.iter (fun s -> set_bit a s) xs;
             a
           in
           uses.(i) <- mk u;
           defs.(i) <- mk d)
        arr;
      let live_in = Array.init n (fun _ -> Array.make nw 0) in
      let live_out = Array.init n (fun _ -> Array.make nw 0) in
      let in_queue = Array.make n false in
      let queue = Queue.create () in
      for i = 0 to n - 1 do
        Queue.add i queue;
        in_queue.(i) <- true
      done;
      while not (Queue.is_empty queue) do
        let i = Queue.take queue in
        in_queue.(i) <- false;
        let scratch = Array.make nw 0 in
        List.iter (fun s -> ignore (union_into scratch live_in.(s))) succs.(i);
        let out_changed = ref false in
        for w = 0 to nw - 1 do
          if scratch.(w) <> live_out.(i).(w) then begin
            live_out.(i).(w) <- scratch.(w);
            out_changed := true
          end
        done;
        let new_in = Array.make nw 0 in
        for w = 0 to nw - 1 do
          new_in.(w) <- uses.(i).(w) lor (scratch.(w) land (lnot defs.(i).(w)))
        done;
        let in_changed = ref false in
        for w = 0 to nw - 1 do
          if new_in.(w) <> live_in.(i).(w) then begin
            live_in.(i).(w) <- new_in.(w);
            in_changed := true
          end
        done;
        if !out_changed || !in_changed then
          List.iter
            (fun p ->
               if not in_queue.(p) then begin
                 Queue.add p queue;
                 in_queue.(p) <- true
               end)
            preds.(i)
      done;
      let removed = ref false in
      let out_rev = ref [] in
      for i = n - 1 downto 0 do
        let keep =
          match chunk_of_instr arr.(i) with
          | Some d -> has_bit live_out.(i) d
          | None -> true
        in
        if keep then out_rev := arr.(i) :: !out_rev
        else removed := true
      done;
      (!out_rev, !removed)
    end
  in
  let rec fixpoint body =
    let body', changed = eliminate body in
    if changed then fixpoint body'
    else (body, body <> body0)
  in
  let body, changed = fixpoint body0 in
  if changed then { f with xbody = body } else f


(* ---------- pass: local copy propagation ---------- *)

(* Rewrite every use of a slot through [f].  Defs are left untouched. *)
let map_uses (f : int -> int) (ins : instr) : instr =
  let m s = f s in
  let ml xs = List.map m xs in
  match ins with
  | Move (d, s) -> Move (d, m s)
  | Unary (d, op, a) -> Unary (d, op, m a)
  | Binary (d, op, a, b) -> Binary (d, op, m a, m b)
  | MakeRange (d, a, b, inc) -> MakeRange (d, m a, m b, inc)
  | IsType (d, s, t) -> IsType (d, m s, t)
  | AsType (d, s, t) -> AsType (d, m s, t)
  | ToStringValue (d, s) -> ToStringValue (d, m s)
  | ConcatString (d, a, b) -> ConcatString (d, m a, m b)
  | MakeList (d, xs) -> MakeList (d, ml xs)
  | MakeTuple (d, xs) -> MakeTuple (d, ml xs)
  | RecordNew (d, id, xs) -> RecordNew (d, id, ml xs)
  | ChoiceNew (d, id, vid, xs) -> ChoiceNew (d, id, vid, ml xs)
  | MakeMap (d, pairs) -> MakeMap (d, List.map (fun (k, v) -> (m k, m v)) pairs)
  | IndexGet (d, o, i) -> IndexGet (d, m o, m i)
  | TypedIndexGet (d, o, i) -> TypedIndexGet (d, m o, m i)
  | TypedStringGet (d, o, i) -> TypedStringGet (d, m o, m i)
  | TypedBuilderAppendChar (d, o, i) -> TypedBuilderAppendChar (d, m o, m i)
  | IndexSet (o, i, v) -> IndexSet (m o, m i, m v)
  | TypedIndexSet (o, i, v) -> TypedIndexSet (m o, m i, m v)
  | SliceGet (d, o, start, stop) ->
      let start' = match start with StartNone -> StartNone | StartSlot x -> StartSlot (m x) in
      let stop' =
        match stop with
        | StopNone -> StopNone
        | StopUntil x -> StopUntil (m x)
        | StopThrough x -> StopThrough (m x)
      in
      SliceGet (d, m o, start', stop')
  | FieldGet (d, o, i) -> FieldGet (d, m o, i)
  | TupleGet (d, o, i) -> TupleGet (d, m o, i)
  | TypedFieldGet (d, o, n, id, i) -> TypedFieldGet (d, m o, n, id, i)
  | MemberGet (d, o, n) -> MemberGet (d, m o, n)
  | FieldSet (o, i, v) -> FieldSet (m o, i, m v)
  | MemberSet (o, n, v) -> MemberSet (m o, n, m v)
  | TypedFieldSet (o, n, id, i, v) -> TypedFieldSet (m o, n, id, i, m v)
  | ChoiceTest (d, s, c, v) -> ChoiceTest (d, m s, c, v)
  | Call (d, n, xs) -> Call (d, n, ml xs)
  | Builtin (d, n, xs) -> Builtin (d, n, ml xs)
  | InlineAsm (d, tmpl, outputs, inputs, clobbers) ->
      let outputs' =
        List.map
          (fun (c, s) ->
             if String.length c > 0 && c.[0] = '+' then (c, m s) else (c, s))
          outputs
      in
      InlineAsm (d, tmpl, outputs', List.map (fun (c, s) -> (c, m s)) inputs, clobbers)
  | CallClosure (d, fn, args) ->
      CallClosure (d, m fn, List.map (fun (n, s) -> (n, m s)) args)
  | MakeClosure (d, n, caps) -> MakeClosure (d, n, ml caps)
  | BoxNew (d, init) -> BoxNew (d, m init)
  | BoxGet (d, box) -> BoxGet (d, m box)
  | BoxSet (box, v) -> BoxSet (m box, m v)
  | ChannelSend (ch, v) -> ChannelSend (m ch, m v)
  | ChannelReceive (d, ch) -> ChannelReceive (d, m ch)
  | MethodCall (d, o, n, xs) -> MethodCall (d, m o, n, ml xs)
  | TypedListLength (d, o) -> TypedListLength (d, m o)
  | TypedBuilderClear (d, o) -> TypedBuilderClear (d, m o)
  | TypedBuilderToString (d, o) -> TypedBuilderToString (d, m o)
  | IterNew (d, s) -> IterNew (d, m s)
  | IterStep (c, it, k, v) -> IterStep (c, m it, k, v)
  | SetGlobal (n, s) -> SetGlobal (n, m s)
  | JumpIfFalse (s, l) -> JumpIfFalse (m s, l)
  | JumpIfTrue (s, l) -> JumpIfTrue (m s, l)
  | Throw s -> Throw (m s)
  | SetThrow s -> SetThrow (m s)
  | Return (Some s) -> Return (Some (m s))
  | _ -> ins

let copy_prop (f : func) : func =
  let env : (int, int) Hashtbl.t = Hashtbl.create 31 in
  let changed = ref false in
  let resolve s =
    let rec go s n =
      if n > 16 then s
      else
        match Hashtbl.find_opt env s with
        | Some t when t <> s -> go t (n + 1)
        | _ -> s
    in
    go s 0
  in
  let invalidate d =
    Hashtbl.remove env d;
    let doomed = ref [] in
    Hashtbl.iter (fun k v -> if v = d then doomed := k :: !doomed) env;
    List.iter (fun k -> Hashtbl.remove env k) !doomed
  in
  let rec loop acc = function
    | [] -> List.rev acc
    | (Label _ as ins) :: tl ->
        Hashtbl.clear env;
        loop (ins :: acc) tl
    | ins :: tl ->
        let ins' = map_uses resolve ins in
        if ins' <> ins then changed := true;
        let _, defs = Xir_analysis.instr_uses_defs ins' in
        List.iter invalidate defs;
        (match ins' with
         | Move (d, s) when d = s && scalar_kind (kind_at f d) ->
             changed := true;
             loop acc tl
         | Move (d, s)
           when d <> s && scalar_kind (kind_at f d) && kind_at f d = kind_at f s ->
             Hashtbl.replace env d (resolve s);
             loop (ins' :: acc) tl
         | _ -> loop (ins' :: acc) tl)
  in
  let body = loop [] f.xbody in
  if !changed then { f with xbody = body } else f

(* ---------- pass: local common subexpression elimination ---------- *)

let cse_kind = function SKInt | SKBool -> true | _ -> false

let cse_op_allowed = function
  | "+" | "-" | "*" | "&" | "|" | "^" | "<<" | ">>"
  | "==" | "!=" | "<" | "<=" | ">" | ">=" | "and" | "or" -> true
  | _ -> false

let cse (f : func) : func =
  (* entries: (key, dst, operand slots) *)
  let entries = ref [] in
  let changed = ref false in
  let invalidate d =
    entries :=
      List.filter (fun (_, dst, ops) -> dst <> d && not (List.mem d ops)) !entries
  in
  let candidate ins =
    match ins with
    | Unary (d, op, a)
      when cse_op_allowed op && cse_kind (kind_at f d) && cse_kind (kind_at f a) ->
        Some ("u:" ^ op ^ ":" ^ string_of_int a, d, [ a ])
    | Binary (d, op, a, b)
      when cse_op_allowed op && cse_kind (kind_at f d)
           && cse_kind (kind_at f a) && cse_kind (kind_at f b) ->
        Some
          ( "b:" ^ op ^ ":" ^ string_of_int a ^ ":" ^ string_of_int b,
            d,
            [ a; b ] )
    | _ -> None
  in
  let rec loop acc = function
    | [] -> List.rev acc
    | (Label _ as ins) :: tl ->
        entries := [];
        loop (ins :: acc) tl
    | ins :: tl ->
        let _, defs = Xir_analysis.instr_uses_defs ins in
        List.iter invalidate defs;
        let replacement =
          match candidate ins with
          | Some (key, d, ops) -> (
              match List.find_opt (fun (k, _, _) -> k = key) !entries with
              | Some (_, prev, _) ->
                  changed := true;
                  Some (Move (d, prev))
              | None ->
                  entries := (key, d, ops) :: !entries;
                  None)
          | None -> None
        in
        let out = match replacement with Some r -> r | None -> ins in
        (match out with
         | Move (d, _) -> invalidate d
         | _ -> ());
        loop (out :: acc) tl
  in
  let body = loop [] f.xbody in
  if !changed then { f with xbody = body } else f

(* ---------- pass: loop-invariant code motion ---------- *)

let jump_target = function
  | Jump l -> Some l
  | JumpIfFalse (_, l) -> Some l
  | JumpIfTrue (_, l) -> Some l
  | _ -> None

let any_jump_target = function
  | Jump l -> Some l
  | JumpIfFalse (_, l) -> Some l
  | JumpIfTrue (_, l) -> Some l
  | JumpIfThrow l -> Some l
  | _ -> None

let find_loops (body : instr list) : (int * int) list =
  let arr = Array.of_list body in
  let n = Array.length arr in
  let label_index = Hashtbl.create 17 in
  Array.iteri
    (fun i ins -> match ins with Label l -> Hashtbl.replace label_index l i | _ -> ())
    arr;
  let loops = ref [] in
  for i = 0 to n - 1 do
    match jump_target arr.(i) with
    | Some target -> (
        match Hashtbl.find_opt label_index target with
        | Some h when h <= i -> (
            match List.find_opt (fun (hh, _) -> hh = h) !loops with
            | Some (_, e) ->
                if i > e then
                  loops :=
                    List.map (fun (hh, ee) -> if hh = h then (hh, i) else (hh, ee))
                      !loops
            | None -> loops := (h, i) :: !loops)
        | _ -> ())
    | None -> ()
  done;
  List.sort (fun (h1, e1) (h2, e2) -> compare (e1 - h1) (e2 - h2)) !loops

(* Only non-trapping pure operations may be hoisted out of a loop: hoisting a
   potentially trapping operation (int overflow, division by zero, ...) would
   execute it even when the loop body never runs. *)
let licm_op_allowed = function
  | "&" | "|" | "^" | "==" | "!=" | "<" | "<=" | ">" | ">=" | "and" | "or" ->
      true
  | _ -> false

let licm_hoistable (f : func) (ins : instr) : bool =
  match ins with
  | ConstInt _ | ConstFloatBits _ | ConstBool _ | ConstChar _
  | ConstUnit _ | ConstNone _ | Move _ ->
      true
  | Unary (d, op, a) ->
      (op = "+" || op = "~" || op = "not")
      && (match kind_at f d with SKInt | SKBool | SKChar -> true | _ -> false)
      && (match kind_at f a with SKInt | SKBool | SKChar -> true | _ -> false)
  | Binary (d, op, a, b) ->
      licm_op_allowed op
      && (match kind_at f d with SKInt | SKBool | SKChar -> true | _ -> false)
      && (match kind_at f a with SKInt | SKBool | SKChar -> true | _ -> false)
      && (match kind_at f b with SKInt | SKBool | SKChar -> true | _ -> false)
  | TypedListLength _ -> true
  | MethodCall (_, _, name, args) -> name = "length" && args = []
  | _ -> false

let licm_loop_may_mutate (body : instr array) (h : int) (e : int) : bool =
  let mut = ref false in
  for k = h to e do
    match body.(k) with
    | Call _ | CallClosure _ | Builtin _ | InlineAsm _ | IndexSet _
    | TypedIndexSet _ | FieldSet _ | TypedFieldSet _ | MemberSet _ | BoxSet _
    | ChannelSend _ | SetGlobal _ | IterStep _ | TypedBuilderAppendChar _
    | TypedBuilderClear _ ->
        mut := true
    | MethodCall (_, _, name, args) when name = "length" && args = [] -> ()
    | MethodCall _ -> mut := true
    | _ -> ()
  done;
  !mut

let licm (f : func) : func =
  let current = ref f.xbody in
  let any_changed = ref false in
  let round = ref 0 in
  let keep_going = ref true in
  while !keep_going && !round < 4 do
    incr round;
    let loops = find_loops !current in
    let changed_this_round = ref false in
    List.iter
      (fun (h, e) ->
         if not !changed_this_round then begin
           let arr = Array.of_list !current in
           let n = Array.length arr in
           let has_preheader = h > 0 && not (Xir_analysis.is_terminator arr.(h - 1)) in
           let header_label =
             match arr.(h) with Label l -> Some l | _ -> None
           in
           match header_label with
           | Some hl when has_preheader ->
               let outside_entry = ref false in
               for j = 0 to n - 1 do
                 if j < h || j > e then
                   match any_jump_target arr.(j) with
                   | Some t when t = hl -> outside_entry := true
                   | _ -> ()
               done;
               if not !outside_entry then begin
                 let header_end = ref (h + 1) in
                 while !header_end <= e
                       && not (Xir_analysis.is_terminator arr.(!header_end)) do
                   incr header_end
                 done;
                 let may_mutate = licm_loop_may_mutate arr h e in
                 let loop_defs : (int, int) Hashtbl.t = Hashtbl.create 17 in
                 for k = h to e do
                   let _, defs = Xir_analysis.instr_uses_defs arr.(k) in
                   List.iter
                     (fun d ->
                        let c = match Hashtbl.find_opt loop_defs d with Some c -> c | None -> 0 in
                        Hashtbl.replace loop_defs d (c + 1))
                     defs
                 done;
                 let hoisted = ref [] in
                 let removed = Hashtbl.create 17 in
                 for k = h + 1 to !header_end - 1 do
                   let ins = arr.(k) in
                   let ok = ref (licm_hoistable f ins) in
                   if !ok && may_mutate then
                     (match ins with
                      | TypedListLength _ | MethodCall _ -> ok := false
                      | _ -> ());
                   if !ok then begin
                     let _, defs = Xir_analysis.instr_uses_defs ins in
                     List.iter
                       (fun d ->
                          match Hashtbl.find_opt loop_defs d with
                          | Some 1 -> ()
                          | _ -> ok := false)
                       defs;
                     (* A hoisted definition must not change a value that the
                        loop reads before this instruction (live-in use). *)
                     List.iter
                       (fun d ->
                          for j = h to k - 1 do
                            let uses_j, _ = Xir_analysis.instr_uses_defs arr.(j) in
                            if List.mem d uses_j then ok := false
                          done)
                       defs;
                     let uses, _ = Xir_analysis.instr_uses_defs ins in
                     List.iter (fun u -> if Hashtbl.mem loop_defs u then ok := false) uses
                   end;
                   if !ok then begin
                     hoisted := ins :: !hoisted;
                     Hashtbl.replace removed k ()
                   end
                 done;
                 if !hoisted <> [] then begin
                   let hoisted = List.rev !hoisted in
                   let out = ref [] in
                   Array.iteri
                     (fun idx ins ->
                        if idx = h then List.iter (fun x -> out := x :: !out) hoisted;
                        if not (Hashtbl.mem removed idx) then out := ins :: !out)
                     arr;
                   current := List.rev !out;
                   changed_this_round := true;
                   any_changed := true
                 end
               end
           | _ -> ()
         end)
      loops;
    if not !changed_this_round then keep_going := false
  done;
  if !any_changed then { f with xbody = !current } else f
