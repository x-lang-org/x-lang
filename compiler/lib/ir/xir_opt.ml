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
