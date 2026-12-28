(* C23 backend: emits a self-contained translation unit from XIR.
   Slots inferred as scalar basic types (integer/float/boolean/character) are
   stored in native C arrays (int64_t/double/bool/uint32_t) and executed with
   unboxed operations; other slots use the NaN-boxed XVal runtime and are
   registered as GC roots in the function's XFrame. *)

open Xir

let c_string_literal s =
  let b = Buffer.create (String.length s + 2) in
  Buffer.add_char b '"';
  String.iter
    (fun c ->
       match c with
       | '"' -> Buffer.add_string b "\\\""
       | '\\' -> Buffer.add_string b "\\\\"
       | '\n' -> Buffer.add_string b "\\n"
       | '\r' -> Buffer.add_string b "\\r"
       | '\t' -> Buffer.add_string b "\\t"
       | c when Char.code c >= 32 && Char.code c < 127 -> Buffer.add_char b c
       | c -> Buffer.add_string b (Printf.sprintf "\\%03o" (Char.code c)))
    s;
  Buffer.add_char b '"';
  Buffer.contents b

let c_int64 n =
  if n = Int64.min_int then "(-INT64_C(9223372036854775807) - 1)"
  else if n < 0L then "(-INT64_C(" ^ Int64.to_string (Int64.neg n) ^ "))"
  else "INT64_C(" ^ Int64.to_string n ^ ")"

let kind_at kinds s =
  if s >= 0 && s < Array.length kinds then kinds.(s) else SKUnknown

let c_type_of_kind = function
  | SKInt -> "int64_t"
  | SKFloat -> "double"
  | SKBool -> "bool"
  | SKChar -> "uint32_t"
  | SKUnknown -> "XVal"

let storage_of kind s =
  match kind with
  | SKInt -> Printf.sprintf "ti[%d]" s
  | SKFloat -> Printf.sprintf "tf[%d]" s
  | SKBool -> Printf.sprintf "tb[%d]" s
  | SKChar -> Printf.sprintf "tc[%d]" s
  | SKUnknown -> Printf.sprintf "t[%d]" s

let boxed_expr_of_kind kind expr =
  match kind with
  | SKInt -> "x_int(" ^ expr ^ ")"
  | SKFloat -> "x_double(" ^ expr ^ ")"
  | SKBool -> "x_bool(" ^ expr ^ ")"
  | SKChar -> "x_char(" ^ expr ^ ")"
  | SKUnknown -> expr

let unbox_expr_of_kind kind expr =
  match kind with
  | SKInt -> "x_unbox_i64(" ^ expr ^ ")"
  | SKFloat -> "x_unbox_f64(" ^ expr ^ ")"
  | SKBool -> "x_unbox_bool(" ^ expr ^ ")"
  | SKChar -> "x_unbox_char(" ^ expr ^ ")"
  | SKUnknown -> expr

let convert_value_expr src_k expr dst_k =
  if src_k = dst_k then expr
  else
    match src_k, dst_k with
    | SKUnknown, SKUnknown -> expr
    | SKUnknown, _ -> unbox_expr_of_kind dst_k expr
    | _, SKUnknown -> boxed_expr_of_kind src_k expr
    | SKBool, _ | _, SKBool ->
        unbox_expr_of_kind dst_k (boxed_expr_of_kind src_k expr)
    | _ ->
        (* Implicit scalar conversions are not part of X; if one reaches the
           backend anyway, reject it with a checked unbox instead of a raw C
           cast that could truncate or invoke undefined behaviour. *)
        unbox_expr_of_kind dst_k (boxed_expr_of_kind src_k expr)

let slot_boxed kinds s =
  let k = kind_at kinds s in
  boxed_expr_of_kind k (storage_of k s)

let convert_slot kinds s dst_k =
  let src_k = kind_at kinds s in
  let expr = storage_of src_k s in
  convert_value_expr src_k expr dst_k

let method_code = function
  | "length" -> 0
  | "to_string" -> 1
  | "push" -> 2
  | "pop" -> 3
  | "clear" -> 4
  | "contains" -> 5
  | "append" | "append_string" -> 6
  | "append_integer" -> 7
  | "append_char" -> 8
  | "append_byte" -> 9
  | "keys" -> 10
  | "values" -> 11
  | "send" -> 12
  | "receive" -> 13
  | _ -> -1

let typetest_code = function
  | TTInteger -> (1, 0)
  | TTFloat -> (2, 0)
  | TTBoolean -> (3, 0)
  | TTCharacter -> (4, 0)
  | TTString -> (5, 0)
  | TTUnit -> (6, 0)
  | TTNone -> (7, 0)
  | TTList -> (8, 0)
  | TTMap -> (9, 0)
  | TTRecord id -> (10, id)
  | TTChoice id -> (11, id)
  | TTAny -> (12, 0)
  | TTTuple -> (13, 0)

let builtin_expr ~name ~nargs ~arr ~arg =
  match name with
  | "print" -> Printf.sprintf "x_builtin_print(%d, %s)" nargs arr
  | "write_string" -> Printf.sprintf "x_builtin_write_string(%s)" (arg 0)
  | "clock_seconds" -> "x_builtin_clock_seconds()"
  | "format_fixed" | "strings.fixed" | "_runtime_format_fixed" ->
      Printf.sprintf "x_builtin_format_fixed(%s, %s)" (arg 0) (arg 1)
  | "sqrt" -> Printf.sprintf "x_builtin_sqrt(%s)" (arg 0)
  | "new_string_builder" -> "x_new_builder()"
  | "argument_integer" -> Printf.sprintf "x_builtin_argument_integer(%s, %s)" (arg 0) (arg 1)
  | "argument_string" -> Printf.sprintf "x_builtin_argument_string(%s, %s)" (arg 0) (arg 1)
  | "read_stdin_all" -> "x_builtin_read_stdin_all()"
  | "abs" -> Printf.sprintf "x_builtin_abs(%s)" (arg 0)
  | "parse_integer" -> Printf.sprintf "x_builtin_parse_integer(%s)" (arg 0)
  | "length" | "strings.length" -> Printf.sprintf "x_builtin_length(%s)" (arg 0)
  | "exit_program" -> Printf.sprintf "x_builtin_exit(%s)" (arg 0)
  | "strings.pad_left" ->
      Printf.sprintf "x_builtin_pad_left(%s, %s, %s)" (arg 0) (arg 1) (arg 2)
  | "strings.join" -> Printf.sprintf "x_builtin_join(%s, %s)" (arg 0) (arg 1)
  | "_runtime_fail" -> Printf.sprintf "x_builtin_fail(%s)" (arg 0)
  | "_runtime_parse_float" -> Printf.sprintf "x_builtin_parse_float(%s)" (arg 0)
  | "_runtime_format_scientific" ->
      Printf.sprintf "x_builtin_format_scientific(%s, %s)" (arg 0) (arg 1)
  | "_runtime_math_floor" -> Printf.sprintf "x_builtin_math_floor(%s)" (arg 0)
  | "_runtime_math_ceil" -> Printf.sprintf "x_builtin_math_ceil(%s)" (arg 0)
  | "_runtime_math_round" -> Printf.sprintf "x_builtin_math_round(%s)" (arg 0)
  | "_runtime_math_trunc" -> Printf.sprintf "x_builtin_math_trunc(%s)" (arg 0)
  | "_runtime_math_pow" -> Printf.sprintf "x_builtin_math_pow(%s, %s)" (arg 0) (arg 1)
  | "_runtime_math_exp" -> Printf.sprintf "x_builtin_math_exp(%s)" (arg 0)
  | "_runtime_math_log" -> Printf.sprintf "x_builtin_math_log(%s)" (arg 0)
  | "_runtime_math_log10" -> Printf.sprintf "x_builtin_math_log10(%s)" (arg 0)
  | "_runtime_math_sin" -> Printf.sprintf "x_builtin_math_sin(%s)" (arg 0)
  | "_runtime_math_cos" -> Printf.sprintf "x_builtin_math_cos(%s)" (arg 0)
  | "_runtime_math_tan" -> Printf.sprintf "x_builtin_math_tan(%s)" (arg 0)
  | "_runtime_math_asin" -> Printf.sprintf "x_builtin_math_asin(%s)" (arg 0)
  | "_runtime_math_acos" -> Printf.sprintf "x_builtin_math_acos(%s)" (arg 0)
  | "_runtime_math_atan" -> Printf.sprintf "x_builtin_math_atan(%s)" (arg 0)
  | "_runtime_math_atan2" -> Printf.sprintf "x_builtin_math_atan2(%s, %s)" (arg 0) (arg 1)
  | "_runtime_math_hypot" -> Printf.sprintf "x_builtin_math_hypot(%s, %s)" (arg 0) (arg 1)
  | "_runtime_math_is_nan" -> Printf.sprintf "x_builtin_math_is_nan(%s)" (arg 0)
  | "_runtime_math_is_finite" -> Printf.sprintf "x_builtin_math_is_finite(%s)" (arg 0)
  | "_runtime_math_is_infinite" -> Printf.sprintf "x_builtin_math_is_infinite(%s)" (arg 0)
  | "_runtime_math_wrapping_add" -> Printf.sprintf "x_builtin_wrapping_add(%s, %s)" (arg 0) (arg 1)
  | "_runtime_math_wrapping_sub" -> Printf.sprintf "x_builtin_wrapping_sub(%s, %s)" (arg 0) (arg 1)
  | "_runtime_math_wrapping_mul" -> Printf.sprintf "x_builtin_wrapping_mul(%s, %s)" (arg 0) (arg 1)
  | "_runtime_math_wrapping_negate" -> Printf.sprintf "x_builtin_wrapping_negate(%s)" (arg 0)
  | "_runtime_bytes_new" -> Printf.sprintf "x_builtin_bytes_new(%s)" (arg 0)
  | "_runtime_bytes_from_string" -> Printf.sprintf "x_builtin_bytes_from_string(%s)" (arg 0)
  | "_runtime_bytes_to_string" -> Printf.sprintf "x_builtin_bytes_to_string(%s)" (arg 0)
  | "_runtime_bytes_length" -> Printf.sprintf "x_builtin_bytes_length(%s)" (arg 0)
  | "_runtime_bytes_copy" -> Printf.sprintf "x_builtin_bytes_copy(%s)" (arg 0)
  | "_runtime_bytes_clear" -> Printf.sprintf "x_builtin_bytes_clear(%s)" (arg 0)
  | "_runtime_bytes_get" -> Printf.sprintf "x_builtin_bytes_get(%s, %s)" (arg 0) (arg 1)
  | "_runtime_bytes_set" -> Printf.sprintf "x_builtin_bytes_set(%s, %s, %s)" (arg 0) (arg 1) (arg 2)
  | "_runtime_bytes_append_byte" -> Printf.sprintf "x_builtin_bytes_append_byte(%s, %s)" (arg 0) (arg 1)
  | "_runtime_bytes_append_bytes" -> Printf.sprintf "x_builtin_bytes_append_bytes(%s, %s)" (arg 0) (arg 1)
  | "_runtime_bytes_append_string" -> Printf.sprintf "x_builtin_bytes_append_string(%s, %s)" (arg 0) (arg 1)
  | "_runtime_bytes_slice" -> Printf.sprintf "x_builtin_bytes_slice(%s, %s, %s)" (arg 0) (arg 1) (arg 2)
  | name when String.length name > 16 && String.sub name 0 16 = "_runtime_native_" ->
      let cname = "x_builtin_" ^ String.sub name 16 (String.length name - 16) in
      let args = List.init nargs (fun i -> arg i) in
      Printf.sprintf "%s(%s)" cname (String.concat ", " args)
  | name when String.length name > 9 && String.sub name 0 9 = "_runtime_" ->
      let cname = "x_builtin_" ^ String.sub name 9 (String.length name - 9) in
      let args = List.init nargs (fun i -> arg i) in
      Printf.sprintf "%s(%s)" cname (String.concat ", " args)
  | _ -> failwith ("unknown builtin in codegen: " ^ name)

let emit_metadata (prog : Xir.program) =
  let b = Buffer.create 512 in
  let max_id =
    List.fold_left
      (fun acc r -> max acc r.rm_id)
      (List.fold_left (fun acc c -> max acc c.cm_id) (-1) prog.choices)
      prog.records
  in
  let ntypes = max_id + 1 in
  let record_arr = Array.make ntypes None in
  let choice_arr = Array.make ntypes None in
  List.iter (fun r -> if r.rm_id >= 0 && r.rm_id < ntypes then record_arr.(r.rm_id) <- Some r) prog.records;
  List.iter (fun c -> if c.cm_id >= 0 && c.cm_id < ntypes then choice_arr.(c.cm_id) <- Some c) prog.choices;
  List.iter
    (fun r ->
       if r.rm_fields <> [] then begin
         Buffer.add_string b
           (Printf.sprintf "static const char *const x_fields_%d[] = { %s };\n"
              r.rm_id
              (String.concat ", " (List.map c_string_literal r.rm_fields)))
       end)
    prog.records;
  List.iter
    (fun c ->
       List.iter
         (fun v ->
            if v.vm_fields <> [] then
              Buffer.add_string b
                (Printf.sprintf "static const char *const x_vfields_%d_%d[] = { %s };\n"
                   c.cm_id v.vm_id
                   (String.concat ", " (List.map c_string_literal v.vm_fields))))
         c.cm_variants;
       if c.cm_variants <> [] then begin
         let entries =
           List.map
             (fun v ->
                let fields_ptr =
                  if v.vm_fields = [] then "NULL"
                  else Printf.sprintf "x_vfields_%d_%d" c.cm_id v.vm_id
                in
                Printf.sprintf "{ %s, %d, %s }" (c_string_literal v.vm_name) (List.length v.vm_fields) fields_ptr)
             c.cm_variants
         in
         Buffer.add_string b
           (Printf.sprintf "static const XVariantDesc x_variants_%d[] = { %s };\n"
              c.cm_id (String.concat ", " entries))
       end)
    prog.choices;
  Buffer.add_string b "const XTypeDesc x_type_descs[] = {\n";
  for id = 0 to ntypes - 1 do
    (match record_arr.(id), choice_arr.(id) with
     | Some r, _ ->
         let fields_ptr =
           if r.rm_fields = [] then "NULL" else Printf.sprintf "x_fields_%d" id
         in
         Buffer.add_string b
           (Printf.sprintf "  { %s, 0, %d, %s, 0, NULL },\n"
              (c_string_literal r.rm_name) (List.length r.rm_fields) fields_ptr)
     | None, Some c ->
         let variants_ptr =
           if c.cm_variants = [] then "NULL" else Printf.sprintf "x_variants_%d" id
         in
         Buffer.add_string b
           (Printf.sprintf "  { %s, 1, 0, NULL, %d, %s },\n"
              (c_string_literal c.cm_name) (List.length c.cm_variants) variants_ptr)
     | None, None ->
         Buffer.add_string b "  { \"<unused>\", 0, 0, NULL, 0, NULL },\n");
  done;
  if ntypes = 0 then Buffer.add_string b "  { \"<none>\", 0, 0, NULL, 0, NULL },\n";
  Buffer.add_string b "};\n";
  Buffer.add_string b (Printf.sprintf "const int x_ntype_descs = %d;\n\n" ntypes);
  Buffer.contents b

let typed_field_object_slots body =
  let tbl = Hashtbl.create 7 in
  let add o tid =
    match Hashtbl.find_opt tbl o with
    | None -> Hashtbl.replace tbl o (Some tid)
    | Some (Some t) when t = tid -> ()
    | _ -> Hashtbl.replace tbl o None
  in
  List.iter
    (function
      | TypedFieldGet (_, o, _, tid, _) | TypedFieldSet (o, _, tid, _, _) ->
          add o tid
      | _ -> ())
    body;
  tbl

let cached_tid field_slots s =
  match Hashtbl.find_opt field_slots s with
  | Some (Some tid) -> Some tid
  | _ -> None

let instr_uses_defs = function
  | ConstInt (d, _) | ConstFloatBits (d, _) | ConstBool (d, _) | ConstChar (d, _)
  | ConstString (d, _) | ConstUnit d | ConstNone d | GetGlobal (d, _) -> ([], [ d ])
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
  | Jump _ | JumpIfThrow _ | ClearThrow | Rethrow | Fail _ | Return None | Nop | Label _ -> ([], [])

let compute_dead_after (f : Xir.func) : int list array =
  let ns = max 1 f.xnslots in
  let body = Array.of_list f.xbody in
  let n = Array.length body in
  if n = 0 then [||]
  else begin
    (* Only boxed slots are ever cleared; skip the liveness pass entirely for
       functions whose slots are all unboxed scalars. *)
    let boxed_slots = ref [] in
    for s = ns - 1 downto 0 do
      if kind_at f.xslot_kinds s = SKUnknown then boxed_slots := s :: !boxed_slots
    done;
    let boxed_slots = Array.of_list !boxed_slots in
    if Array.length boxed_slots = 0 then [||]
    else begin
      let label_idx = Hashtbl.create 17 in
      Array.iteri
        (fun i ins -> match ins with Label l -> Hashtbl.replace label_idx l i | _ -> ())
        body;
      let succs = Array.make n [] in
      let target l =
        match Hashtbl.find_opt label_idx l with Some j -> [ j ] | None -> []
      in
      for i = 0 to n - 1 do
        succs.(i) <-
          (match body.(i) with
           | Jump l -> target l
           | JumpIfFalse (_, l) | JumpIfTrue (_, l) | JumpIfThrow l ->
               let tgt = target l in
               if i + 1 < n then (i + 1) :: tgt else tgt
           | Return _ | Throw _ | Rethrow | Fail _ -> []
           | _ -> if i + 1 < n then [ i + 1 ] else [])
      done;
      let uses = Array.make n [] in
      let defs = Array.make n [] in
      Array.iteri
        (fun i ins ->
           let u, d = instr_uses_defs ins in
           uses.(i) <- u;
           defs.(i) <- d)
        body;
      (* Liveness sets are bit-packed int arrays (one word per 62 slots on a
         64-bit host).  This keeps the O(instructions * slots) dataflow state
         compact and makes join/copy loops word-wise instead of allocating two
         fresh per-instruction arrays on every fixpoint iteration. *)
      let word_bits = Sys.int_size - 1 in
      let nw = (ns + word_bits - 1) / word_bits in
      let live_in = Array.init n (fun _ -> Array.make nw 0) in
      let live_out = Array.init n (fun _ -> Array.make nw 0) in
      let scratch_out = Array.make nw 0 in
      let scratch_inn = Array.make nw 0 in
      let set_bit words s =
        let w = s / word_bits in
        words.(w) <- words.(w) lor (1 lsl (s mod word_bits))
      in
      let clear_bit words s =
        let w = s / word_bits in
        words.(w) <- words.(w) land (lnot (1 lsl (s mod word_bits)))
      in
      let changed = ref true in
      while !changed do
        changed := false;
        for i = n - 1 downto 0 do
          Array.fill scratch_out 0 nw 0;
          List.iter
            (fun j ->
               let li = live_in.(j) in
               for w = 0 to nw - 1 do
                 scratch_out.(w) <- scratch_out.(w) lor li.(w)
               done)
            succs.(i);
          let lo = live_out.(i) in
          let out_changed = ref false in
          for w = 0 to nw - 1 do
            if scratch_out.(w) <> lo.(w) then begin
              lo.(w) <- scratch_out.(w);
              out_changed := true
            end
          done;
          Array.blit scratch_out 0 scratch_inn 0 nw;
          List.iter (fun s -> if s >= 0 && s < ns then clear_bit scratch_inn s) defs.(i);
          List.iter (fun s -> if s >= 0 && s < ns then set_bit scratch_inn s) uses.(i);
          let li = live_in.(i) in
          let in_changed = ref false in
          for w = 0 to nw - 1 do
            if scratch_inn.(w) <> li.(w) then begin
              li.(w) <- scratch_inn.(w);
              in_changed := true
            end
          done;
          if !out_changed || !in_changed then changed := true
        done
      done;
      let has_bit words s =
        (words.(s / word_bits) lsr (s mod word_bits)) land 1 <> 0
      in
      Array.init n (fun i ->
          let dead = ref [] in
          let li = live_in.(i) and lo = live_out.(i) in
          let defs_i = defs.(i) in
          for k = 0 to Array.length boxed_slots - 1 do
            let s = boxed_slots.(k) in
            let dying = (has_bit li s || List.mem s defs_i) && not (has_bit lo s) in
            if dying then dead := s :: !dead
          done;
          !dead)
    end
  end

type const_scalar =
  | CSUnknown
  | CSInt of int64
  | CSFlt of int64
  | CSBool of bool
  | CSChar of int
  | CSStr of string

let cs_int_add x y =
  let r = Int64.add x y in
  if Int64.logxor x y < 0L && Int64.logxor r x < 0L then CSUnknown else CSInt r

let cs_int_sub x y =
  let r = Int64.sub x y in
  if Int64.logxor x y >= 0L && Int64.logxor r x < 0L then CSUnknown else CSInt r

let cs_int_mul x y =
  if x = 0L || y = 0L then CSInt 0L
  else if x = -1L && y = Int64.min_int then CSUnknown
  else if y = -1L && x = Int64.min_int then CSUnknown
  else
    let r = Int64.mul x y in
    if Int64.div r x <> y then CSUnknown else CSInt r

let cs_int_neg x = if x = Int64.min_int then CSUnknown else CSInt (Int64.neg x)

let cs_float_neg b =
  CSFlt (Int64.logxor b 0x8000000000000000L)

let cs_float_bin op a b =
  let x = Int64.float_of_bits a and y = Int64.float_of_bits b in
  let r =
    match op with
    | "+" -> x +. y
    | "-" -> x -. y
    | "*" -> x *. y
    | "/" -> x /. y
    | _ -> nan
  in
  match classify_float r with
  | FP_nan -> CSUnknown
  | _ -> CSFlt (Int64.bits_of_float r)

let cs_fold_binary op a b =
  match a, b with
  | CSInt x, CSInt y ->
      (match op with
       | "+" -> cs_int_add x y
       | "-" -> cs_int_sub x y
       | "*" -> cs_int_mul x y
       | "/" -> if y = 0L || (x = Int64.min_int && y = -1L) then CSUnknown else CSInt (Int64.div x y)
       | _ -> CSUnknown)
  | CSFlt x, CSFlt y ->
      if List.mem op [ "+"; "-"; "*"; "/" ] then cs_float_bin op x y else CSUnknown
  | CSBool x, CSBool y ->
      (match op with
       | "and" -> CSBool (x && y)
       | "or" -> CSBool (x || y)
       | "==" -> CSBool (x = y)
       | "!=" -> CSBool (x <> y)
       | _ -> CSUnknown)
  | _ -> CSUnknown

let emit_program (prog : Xir.program) : string =
  let instr_count =
    List.length prog.init_body
    + List.fold_left (fun acc f -> acc + List.length f.xbody) 0 prog.functions
  in
  let est_size =
    String.length Runtime_source.source
    + String.length Unicode_data.source
    + 4096
    + (instr_count * 96)
    + (List.length prog.functions * 256)
  in
  let out = Buffer.create est_size in
  let emit s = Buffer.add_string out s in
  let emitln s = Buffer.add_string out s; Buffer.add_char out '\n' in
  emit "/* Generated by the X compiler (OCaml frontend -> XIR -> C23 backend). */\n";
  emit Runtime_source.source;
  emit Unicode_data.source;
  emit "\n/* ---- type metadata ---- */\n";
  emit (emit_metadata prog);
  if prog.global_asm <> [] then begin
    emit "\n/* ---- module-level global asm ---- */\n";
    List.iter
      (fun text -> emitln (Printf.sprintf "__asm__(%s);" (c_string_literal text)))
      prog.global_asm;
    emitln ""
  end;
  let structural_mutators : (string, bool) Hashtbl.t = Hashtbl.create 31 in
  List.iter (fun f -> Hashtbl.replace structural_mutators f.Xir.xname false) prog.functions;
  let instr_direct_structural_mutator = function
    | MethodCall (_, _, name, _) -> name = "push" || name = "pop" || name = "clear"
    | IndexSet _ | TypedIndexSet _ | IterNew _ | IterStep _ | InlineAsm _ | CallClosure _ -> true
    | Call (_, name, _) ->
        (match Hashtbl.find_opt structural_mutators name with Some b -> b | None -> true)
    | _ -> false
  in
  let changed = ref true in
  while !changed do
    changed := false;
    List.iter
      (fun f ->
         let m = List.exists instr_direct_structural_mutator f.xbody in
         match Hashtbl.find_opt structural_mutators f.xname with
         | Some old when old = m -> ()
         | _ -> Hashtbl.replace structural_mutators f.xname m; changed := true)
      prog.functions
  done;
  let instr_invalidates_list_caches = function
    | MethodCall (_, _, name, _) -> name = "push" || name = "pop" || name = "clear"
    | IndexSet _ | IterNew _ | IterStep _ | InlineAsm _ | CallClosure _ -> true
    | Call (_, name, _) ->
        (match Hashtbl.find_opt structural_mutators name with Some b -> b | None -> true)
    | _ -> false
  in
  let string_cache_slots_for kinds body =
    let tbl = Hashtbl.create 7 in
    List.iter
      (function
        | TypedStringGet (_, o, i) when kind_at kinds o = SKUnknown && kind_at kinds i = SKInt ->
            Hashtbl.replace tbl o ()
        | _ -> ())
      body;
    List.sort compare (Hashtbl.fold (fun k _ acc -> k :: acc) tbl [])
  in
  let list_cache_entries_for kinds body =
    let tbl = Hashtbl.create 7 in
    let conflicts = Hashtbl.create 3 in
    let add o k =
      match Hashtbl.find_opt tbl o with
      | None -> Hashtbl.replace tbl o k
      | Some old when old = k -> ()
      | Some _ -> Hashtbl.replace conflicts o ()
    in
    let arr = Array.of_list body in
    let n = Array.length arr in
    let label_pos = Hashtbl.create 17 in
    Array.iteri (fun i ins -> match ins with Label l -> Hashtbl.replace label_pos l i | _ -> ()) arr;
    let in_loop = Array.make n false in
    for i = 0 to n - 1 do
      let target =
        match arr.(i) with
        | Jump l | JumpIfFalse (_, l) | JumpIfTrue (_, l) | JumpIfThrow l -> Hashtbl.find_opt label_pos l
        | _ -> None
      in
      match target with
      | Some t when t <= i ->
          for k = t to i do in_loop.(k) <- true done
      | _ -> ()
    done;
    let has_call_in_loop = ref false in
    for i = 0 to n - 1 do
      if in_loop.(i) then
        match arr.(i) with
        | Call (_, name, _) ->
            (match Hashtbl.find_opt structural_mutators name with
             | Some false -> ()
             | _ -> has_call_in_loop := true)
        | CallClosure _ -> has_call_in_loop := true
        | _ -> ()
    done;
    if !has_call_in_loop then []
    else begin
      List.iter
        (function
          | TypedIndexGet (d, o, i) when kind_at kinds o = SKUnknown && kind_at kinds i = SKInt && kind_at kinds d <> SKUnknown ->
              add o (let c = kind_at kinds d in if c = SKInt then 1 else if c = SKFloat then 2 else if c = SKBool then 3 else 4)
          | TypedIndexSet (o, i, v) when kind_at kinds o = SKUnknown && kind_at kinds i = SKInt && kind_at kinds v <> SKUnknown ->
              add o (let c = kind_at kinds v in if c = SKInt then 1 else if c = SKFloat then 2 else if c = SKBool then 3 else 4)
          | _ -> ())
        body;
      let pairs = Hashtbl.fold (fun o k acc -> if Hashtbl.mem conflicts o then acc else (o, k) :: acc) tbl [] in
      let sorted = List.sort (fun (a, _) (b, _) -> compare a b) pairs in
      sorted
    end
  in
  let list_cache_slots_for kinds body =
    List.map fst (list_cache_entries_for kinds body)
  in
  let builder_cache_slots kinds body =
    let tbl = Hashtbl.create 7 in
    List.iter
      (function
        | TypedBuilderClear (_, o) when kind_at kinds o = SKUnknown -> Hashtbl.replace tbl o ()
        | TypedBuilderToString (_, o) when kind_at kinds o = SKUnknown -> Hashtbl.replace tbl o ()
        | TypedBuilderAppendChar (_, o, v)
          when kind_at kinds o = SKUnknown && (kind_at kinds v = SKChar || kind_at kinds v = SKInt) ->
            Hashtbl.replace tbl o ()
        | _ -> ())
      body;
    List.sort compare (Hashtbl.fold (fun k _ acc -> k :: acc) tbl [])
  in
  let emit_cache_decls kinds body =
    List.iter
      (fun sl ->
         emitln (Printf.sprintf "  XVal xstrv_%d = XV_NONE; const char *xstrd_%d = NULL; size_t xstrl_%d = 0;" sl sl sl))
      (string_cache_slots_for kinds body);
    List.iter
      (fun sl ->
         emitln (Printf.sprintf "  XVal xbuildv_%d = XV_NONE; XBuilder *xbuildp_%d = NULL;" sl sl))
      (builder_cache_slots kinds body);
    List.iter
      (fun sl ->
         emitln (Printf.sprintf "  XList *xlc_p_%d = NULL; size_t xlc_len_%d = 0; void *xlc_data_%d = NULL;" sl sl sl))
      (list_cache_slots_for kinds body)
  in
  let list_invalidate_all slots =
    String.concat " " (List.map (fun sl -> Printf.sprintf "xlc_p_%d = NULL;" sl) slots)
  in
  let list_invalidate_slot sl = Printf.sprintf "xlc_p_%d = NULL;" sl in
  let list_invalidate_defs slots defs =
    String.concat " " (List.filter_map (fun s -> if List.mem s slots then Some (list_invalidate_slot s) else None) defs)
  in

  let fn_names = Hashtbl.create 31 in
  let fn_indices = Hashtbl.create 31 in
  List.iteri
    (fun i f ->
       Hashtbl.replace fn_names f.Xir.xname (Printf.sprintf "x_fn_%d" i);
       Hashtbl.replace fn_indices f.Xir.xname i)
    prog.functions;
  let fn_meta = Hashtbl.create 31 in
  List.iter
    (fun f ->
       let pk = List.map (fun s -> kind_at f.xslot_kinds s) f.xparams in
       Hashtbl.replace fn_meta f.xname (pk, f.xret_kind))
    prog.functions;
  let global_names = Hashtbl.create 17 in
  List.iteri (fun i g -> Hashtbl.replace global_names g i) prog.globals;
  let nglobals = List.length prog.globals in
  let global_kinds = Array.of_list prog.global_kinds in
  (* T4: immutable scalar constant globals.  A global that is written once in
     init_body with a known scalar constant and never written by any function
     is emitted as a C static const so the C compiler can constant-fold it. *)
  let assigned_in_funcs = Hashtbl.create 17 in
  let has_throw_origin = ref (List.exists (function Throw _ | SetThrow _ -> true | _ -> false) prog.init_body) in
  List.iter
    (fun f ->
       List.iter
         (function
           | SetGlobal (name, _) -> Hashtbl.replace assigned_in_funcs name true
           | Throw _ | SetThrow _ -> has_throw_origin := true
           | Builtin (_, bname, _) when (String.length bname >= 14 && String.sub bname 0 14 = "_runtime_task_") || (String.length bname >= 16 && String.sub bname 0 16 = "_runtime_thread_") -> has_throw_origin := true
           | _ -> ())
         f.xbody)
    prog.functions;
  let program_may_throw = !has_throw_origin in
  let init_counts = Hashtbl.create 17 in
  let init_vals = Hashtbl.create 17 in
  let slot_cs = Array.make (max 1 prog.init_slots) CSUnknown in
  List.iter
    (fun instr ->
       let (_, defs) = instr_uses_defs instr in
       List.iter (fun s -> if s >= 0 && s < Array.length slot_cs then slot_cs.(s) <- CSUnknown) defs;
       match instr with
       | ConstInt (d, n) -> if d >= 0 && d < Array.length slot_cs then slot_cs.(d) <- CSInt n
       | ConstFloatBits (d, bits) -> if d >= 0 && d < Array.length slot_cs then slot_cs.(d) <- CSFlt bits
       | ConstBool (d, b) -> if d >= 0 && d < Array.length slot_cs then slot_cs.(d) <- CSBool b
       | ConstChar (d, c) -> if d >= 0 && d < Array.length slot_cs then slot_cs.(d) <- CSChar c
       | ConstString (d, txt) -> if d >= 0 && d < Array.length slot_cs then slot_cs.(d) <- CSStr txt
       | Move (d, s) ->
           if d >= 0 && d < Array.length slot_cs then
             slot_cs.(d) <- (if s >= 0 && s < Array.length slot_cs then slot_cs.(s) else CSUnknown)
       | GetGlobal (d, name) ->
           if d >= 0 && d < Array.length slot_cs then
             slot_cs.(d) <- (match Hashtbl.find_opt init_vals name with Some v -> v | None -> CSUnknown)
       | Unary (d, op, s) ->
           if d >= 0 && d < Array.length slot_cs then begin
             let v = if s >= 0 && s < Array.length slot_cs then slot_cs.(s) else CSUnknown in
             slot_cs.(d) <- (match op, v with
               | "-", CSInt x -> cs_int_neg x
               | "-", CSFlt b -> cs_float_neg b
               | "+", (CSInt _ as x) -> x
               | "+", (CSFlt _ as x) -> x
               | _ -> CSUnknown)
           end
       | Binary (d, op, a, b) ->
           if d >= 0 && d < Array.length slot_cs then begin
             let va = if a >= 0 && a < Array.length slot_cs then slot_cs.(a) else CSUnknown in
             let vb = if b >= 0 && b < Array.length slot_cs then slot_cs.(b) else CSUnknown in
             slot_cs.(d) <- cs_fold_binary op va vb
           end
       | SetGlobal (name, src) ->
           let prev = match Hashtbl.find_opt init_counts name with Some n -> n | None -> 0 in
           Hashtbl.replace init_counts name (prev + 1);
           Hashtbl.replace init_vals name (if src >= 0 && src < Array.length slot_cs then slot_cs.(src) else CSUnknown)
       | _ -> ())
    prog.init_body;
  let const_globals : (int, const_scalar) Hashtbl.t = Hashtbl.create 17 in
  List.iteri
    (fun gi name ->
       let gk = if gi < Array.length global_kinds then global_kinds.(gi) else SKUnknown in
       if not (Hashtbl.mem assigned_in_funcs name) && not (Hashtbl.mem const_globals gi) then begin
         let cnt = match Hashtbl.find_opt init_counts name with Some n -> n | None -> 0 in
         if cnt = 1 then
           match Hashtbl.find_opt init_vals name, gk with
           | Some (CSInt _ as v), SKInt -> Hashtbl.replace const_globals gi v
           | Some (CSFlt _ as v), SKFloat -> Hashtbl.replace const_globals gi v
           | Some (CSBool _ as v), SKBool -> Hashtbl.replace const_globals gi v
           | Some (CSChar _ as v), SKChar -> Hashtbl.replace const_globals gi v
           | Some (CSStr _ as v), SKUnknown -> Hashtbl.replace const_globals gi v
           | _ -> ()
       end)
    prog.globals;
  let const_string_globals : (string, int * string) Hashtbl.t = Hashtbl.create 9 in
  List.iteri
    (fun gi name ->
       match Hashtbl.find_opt const_globals gi with
       | Some (CSStr txt) ->
           let ascii = String.for_all (fun c -> Char.code c < 0x80) txt in
           if ascii then Hashtbl.replace const_string_globals name (gi, txt)
       | _ -> ())
    prog.globals;
  emitln (Printf.sprintf "static XVal x_user_globals[%d];" (max 1 nglobals));
  if nglobals > 0 then begin
    emitln (Printf.sprintf "static int64_t x_user_gint[%d];" nglobals);
    emitln (Printf.sprintf "static double x_user_gfloat[%d];" nglobals);
    emitln (Printf.sprintf "static bool x_user_gbool[%d];" nglobals);
    emitln (Printf.sprintf "static uint32_t x_user_gchar[%d];" nglobals)
  end;
  List.iteri
    (fun gi _name ->
       match Hashtbl.find_opt const_globals gi with
       | Some (CSInt n) -> emitln (Printf.sprintf "static const int64_t x_gconst_i_%d = %s;" gi (c_int64 n))
       | Some (CSFlt bits) -> emitln (Printf.sprintf "static const uint64_t x_gconst_f_%d = UINT64_C(0x%Lx);" gi bits)
       | Some (CSBool b) -> emitln (Printf.sprintf "static const bool x_gconst_b_%d = %s;" gi (if b then "true" else "false"))
       | Some (CSChar c) -> emitln (Printf.sprintf "static const uint32_t x_gconst_c_%d = %dU;" gi c)
       | Some (CSStr txt) ->
           let n = String.length txt in
           if n = 0 then
             emitln (Printf.sprintf "static const unsigned char x_gconst_s_%d[1] = {0};" gi)
           else begin
             let bs = Buffer.create (n * 5) in
             String.iteri (fun k ch ->
               if k > 0 then Buffer.add_char bs ',';
               Buffer.add_string bs (Printf.sprintf "0x%02x" (Char.code ch))) txt;
             emitln (Printf.sprintf "static const unsigned char x_gconst_s_%d[%d] = { %s };" gi n (Buffer.contents bs))
           end
       | _ -> ())
    prog.globals;
  emitln "";
  let global_index name =
    match Hashtbl.find_opt global_names name with
    | Some i -> i
    | None -> failwith ("unknown global in codegen: " ^ name)
  in
  (* prototypes *)
  List.iteri
    (fun i f ->
       let params =
         match f.xparams with
         | [] -> "void"
         | ps ->
             String.concat ", "
               (List.map (fun s -> c_type_of_kind (kind_at f.xslot_kinds s)) ps)
       in
       if f.xnaked then
         emitln (Printf.sprintf "static __attribute__((naked,noinline)) %s x_fn_%d(%s);"
                   (c_type_of_kind f.xret_kind) i params)
       else
         emitln (Printf.sprintf "static %s x_fn_%d(%s);"
                   (c_type_of_kind f.xret_kind) i params))
    prog.functions;
  emitln "";
  (* Closure wrappers/descriptors: a uniform boxed ABI for function values.
     Wrapper bodies are emitted after the function definitions below. *)
  List.iteri
    (fun i f ->
       let nuser = List.length f.xparams - f.xcapture_count in
       if nuser > 0 then begin
         let names =
           List.map (fun n -> c_string_literal n) f.xparam_names
         in
         let names =
           if List.length names = nuser then names
           else List.init nuser (fun j -> c_string_literal ("arg" ^ string_of_int j))
         in
         emitln (Printf.sprintf "static const char *const x_param_names_%d[] = { %s };"
                   i (String.concat ", " names))
       end;
       emitln (Printf.sprintf "static XVal x_wrap_%d(XVal *xcap, int x_nargs, const XVal *x_args);" i);
       let pnames =
         if nuser > 0 then Printf.sprintf "x_param_names_%d" i else "NULL"
       in
       emitln (Printf.sprintf "static const XClosureDesc x_desc_%d = { x_wrap_%d, %d, %d, %s };"
                 i i nuser f.xcapture_count pnames))
    prog.functions;
  emitln "";
  let lit_counter = ref 0 in
  let c_name_of_global name =
    Printf.sprintf "x_user_globals[%d]" (global_index name)
  in
  let c_name_of_func name =
    match Hashtbl.find_opt fn_names name with
    | Some n -> n
    | None -> failwith ("unknown function in codegen: " ^ name)
  in
  let emit_instr buf kinds ~ret_kind ~has_frame ~field_slots ~dead_after ~str_alias ~list_slots instr =
    let b = buf in
    let p s = Buffer.add_string b s; Buffer.add_char b '\n' in
    let kd_of d = kind_at kinds d in
    let assign_value d val_k expr =
      let dk = kd_of d in
      if val_k = dk then
        p (Printf.sprintf "  %s = %s;" (storage_of dk d) expr)
      else
        match dk with
        | SKUnknown -> p (Printf.sprintf "  t[%d] = %s;" d (boxed_expr_of_kind val_k expr))
        | _ ->
            p (Printf.sprintf "  %s = %s;" (storage_of dk d) (convert_value_expr val_k expr dk))
    in
    let assign_xval d expr = assign_value d SKUnknown expr in
    let emit_rooted exprs body =
      match exprs with
      | [] -> body "NULL"
      | _ ->
          let n = List.length exprs in
          p "  {";
          p (Printf.sprintf "    XVal xa[%d] = {0};" n);
          p (Printf.sprintf "    XFrame xfr; xfr.slots = xa; xfr.n = %d; xfr.prev = x_frames; x_frames = &xfr;" n);
          List.iteri
            (fun i e -> p (Printf.sprintf "    xa[%d] = %s;" i e))
            exprs;
          body "xa";
          p "    x_frames = xfr.prev;";
          p "  }"
    in
    let (_, xdefs) = instr_uses_defs instr in
    let all_list_inv = list_invalidate_all list_slots in
    List.iter (fun sl -> Hashtbl.remove str_alias sl) xdefs;
    (match instr with
    | Label l -> Hashtbl.clear str_alias; p (Printf.sprintf "L%d: ;" l)
    | ConstInt (d, n) ->
        if kd_of d = SKInt then p (Printf.sprintf "  ti[%d] = %s;" d (c_int64 n))
        else assign_value d SKInt (c_int64 n)
    | ConstFloatBits (d, bits) ->
        let e = Printf.sprintf "x_double_value(UINT64_C(0x%Lx))" bits in
        if kd_of d = SKFloat then p (Printf.sprintf "  tf[%d] = %s;" d e)
        else assign_value d SKFloat e
    | ConstBool (d, bv) ->
        if kd_of d = SKBool then p (Printf.sprintf "  tb[%d] = %s;" d (if bv then "true" else "false"))
        else assign_value d SKBool (if bv then "true" else "false")
    | ConstChar (d, c) ->
        if kd_of d = SKChar then p (Printf.sprintf "  tc[%d] = %dU;" d c)
        else assign_value d SKChar (Printf.sprintf "%dU" c)
    | ConstString (d, s) ->
        let id = !lit_counter in incr lit_counter;
        if String.length s = 0 then
          p (Printf.sprintf "  { static const unsigned char lit_%d[1] = {0}; t[%d] = x_make_string((const char *)lit_%d, 0); }" id d id)
        else begin
          let bs = Buffer.create (String.length s * 5) in
          String.iteri
            (fun i c ->
               if i > 0 then Buffer.add_char bs ',';
               Buffer.add_string bs (Printf.sprintf "0x%02x" (Char.code c)))
            s;
          p (Printf.sprintf "  { static const unsigned char lit_%d[%d] = { %s }; t[%d] = x_make_string((const char *)lit_%d, %d); }"
               id (String.length s) (Buffer.contents bs) d id (String.length s))
        end
    | ConstUnit d -> assign_xval d "XV_UNIT"
    | ConstNone d -> assign_xval d "XV_NONE"
    | Move (d, s) ->
        let sk = kind_at kinds s in
        assign_value d sk (storage_of sk s);
        (match Hashtbl.find_opt str_alias s with
         | Some v -> Hashtbl.replace str_alias d v
         | None -> Hashtbl.remove str_alias d)
    | Unary (d, op, a) ->
        let ka = kind_at kinds a in
        let kd = kd_of d in
        (match op, ka, kd with
         | "not", SKBool, SKBool -> p (Printf.sprintf "  tb[%d] = !tb[%d];" d a)
         | "-", SKFloat, SKFloat -> p (Printf.sprintf "  tf[%d] = -tf[%d];" d a)
         | "-", SKInt, SKInt ->
             p (Printf.sprintf "  { if (__builtin_expect(ti[%d] == INT64_MIN, 0)) x_panic(\"integer negation overflow\"); ti[%d] = -ti[%d]; }" a d a)
         | "+", SKFloat, SKFloat -> p (Printf.sprintf "  tf[%d] = tf[%d];" d a)
         | "+", SKInt, SKInt -> p (Printf.sprintf "  ti[%d] = ti[%d];" d a)
         | "~", SKInt, SKInt -> p (Printf.sprintf "  ti[%d] = ~ti[%d];" d a)
         | _ ->
             let fn =
               match op with
               | "not" -> "x_not"
               | "-" -> "x_neg"
               | "+" -> "x_pos"
               | "~" -> "x_bitnot"
               | _ -> failwith ("unknown unary op " ^ op)
             in
             emit_rooted [ slot_boxed kinds a ] (fun arr ->
                 assign_xval d (Printf.sprintf "%s(%s)" fn (if arr = "NULL" then "XV_UNIT" else arr ^ "[0]"))))
    | Binary (d, op, a, b2) ->
        let ka = kind_at kinds a in
        let kb = kind_at kinds b2 in
        let kd = kd_of d in
        let both_int = ka = SKInt && kb = SKInt in
        let both_float = ka = SKFloat && kb = SKFloat in
        let is_cmp = List.mem op [ "=="; "!="; "<"; "<="; ">"; ">=" ] in
        let handled = ref false in
        if op = "in" && ka = SKInt && kb = SKUnknown then begin
          assign_value d SKBool (Printf.sprintf "x_in_op_i64_bool(ti[%d], t[%d])" a b2);
          handled := true
        end else if both_int && kd = SKBool && is_cmp then begin
          let cop =
            match op with
            | "==" -> "==" | "!=" -> "!=" | "<" -> "<" | "<=" -> "<="
            | ">" -> ">" | ">=" -> ">=" | _ -> assert false
          in
          p (Printf.sprintf "  tb[%d] = (ti[%d] %s ti[%d]);" d a cop b2);
          handled := true
        end else if both_float && kd = SKBool && is_cmp then begin
          let expr =
            match op with
            | "==" -> Printf.sprintf "(tf[%d] == tf[%d])" a b2
            | "!=" -> Printf.sprintf "(tf[%d] != tf[%d])" a b2
            | "<" -> Printf.sprintf "(tf[%d] < tf[%d])" a b2
            | "<=" -> Printf.sprintf "(tf[%d] <= tf[%d])" a b2
            | ">" -> Printf.sprintf "(tf[%d] > tf[%d])" a b2
            | ">=" -> Printf.sprintf "(tf[%d] >= tf[%d])" a b2
            | _ -> assert false
          in
          p (Printf.sprintf "  tb[%d] = %s;" d expr);
          handled := true
        end else if both_float && kd = SKFloat && List.mem op [ "+"; "-"; "*"; "/" ] then begin
          p (Printf.sprintf "  tf[%d] = tf[%d] %s tf[%d];" d a op b2);
          handled := true
        end else if both_int && kd = SKInt then begin
          (match op with
           | "+" ->
               p (Printf.sprintf "  { int64_t xr; if (__builtin_expect(__builtin_add_overflow(ti[%d], ti[%d], &xr), 0)) x_panic(\"integer addition overflow\"); ti[%d] = xr; }" a b2 d);
               handled := true
           | "-" ->
               p (Printf.sprintf "  { int64_t xr; if (__builtin_expect(__builtin_sub_overflow(ti[%d], ti[%d], &xr), 0)) x_panic(\"integer subtraction overflow\"); ti[%d] = xr; }" a b2 d);
               handled := true
           | "*" ->
               p (Printf.sprintf "  { int64_t xr; if (__builtin_expect(__builtin_mul_overflow(ti[%d], ti[%d], &xr), 0)) x_panic(\"integer multiplication overflow\"); ti[%d] = xr; }" a b2 d);
               handled := true
           | "/" ->
               p (Printf.sprintf "  { if (__builtin_expect(ti[%d] == 0, 0)) x_panic(\"division by zero\"); if (__builtin_expect(ti[%d] == INT64_MIN && ti[%d] == -1, 0)) x_panic(\"integer division overflow\"); ti[%d] = ti[%d] / ti[%d]; }" b2 a b2 d a b2);
               handled := true
           | "%" ->
               p (Printf.sprintf "  { if (__builtin_expect(ti[%d] == 0, 0)) x_panic(\"remainder by zero\"); ti[%d] = (ti[%d] == INT64_MIN && ti[%d] == -1) ? 0 : (ti[%d] %% ti[%d]); }" b2 d a b2 a b2);
               handled := true
           | "&" -> p (Printf.sprintf "  ti[%d] = ti[%d] & ti[%d];" d a b2); handled := true
           | "|" -> p (Printf.sprintf "  ti[%d] = ti[%d] | ti[%d];" d a b2); handled := true
           | "^" -> p (Printf.sprintf "  ti[%d] = ti[%d] ^ ti[%d];" d a b2); handled := true
           | "<<" ->
               p (Printf.sprintf "  { int64_t xb = ti[%d]; if (__builtin_expect(xb < 0 || xb >= 64, 0)) x_panic(\"shift amount must be between 0 and 63\"); ti[%d] = (int64_t)((uint64_t)ti[%d] << (unsigned)xb); }" b2 d a);
               handled := true
           | ">>" ->
               p (Printf.sprintf "  { int64_t xb = ti[%d]; if (__builtin_expect(xb < 0 || xb >= 64, 0)) x_panic(\"shift amount must be between 0 and 63\"); ti[%d] = ti[%d] >> (unsigned)xb; }" b2 d a);
               handled := true
           | _ -> ())
        end else if ka = SKChar && kb = SKChar && kd = SKBool && is_cmp then begin
          let cop =
            match op with
            | "==" -> "==" | "!=" -> "!=" | "<" -> "<" | "<=" -> "<="
            | ">" -> ">" | ">=" -> ">=" | _ -> assert false
          in
          p (Printf.sprintf "  tb[%d] = (tc[%d] %s tc[%d]);" d a cop b2);
          handled := true
        end else if ka = SKBool && kb = SKBool && kd = SKBool && is_cmp then begin
          let cop =
            match op with
            | "==" -> "==" | "!=" -> "!=" | "<" -> "<" | "<=" -> "<="
            | ">" -> ">" | ">=" -> ">=" | _ -> assert false
          in
          p (Printf.sprintf "  tb[%d] = (tb[%d] %s tb[%d]);" d a cop b2);
          handled := true
        end else if ka = SKBool && kb = SKBool && kd = SKBool && (op = "and" || op = "or") then begin
          let cop = if op = "and" then "&&" else "||" in
          p (Printf.sprintf "  tb[%d] = tb[%d] %s tb[%d];" d a cop b2);
          handled := true
        end;
        if not !handled then begin
          let fn =
            match op with
            | "+" -> "x_add" | "-" -> "x_sub" | "*" -> "x_mul" | "/" -> "x_div" | "%" -> "x_mod"
            | "==" -> "x_eq" | "!=" -> "x_ne" | "<" -> "x_lt" | "<=" -> "x_le"
            | ">" -> "x_gt" | ">=" -> "x_ge" | "&" -> "x_bitand" | "|" -> "x_bitor"
            | "^" -> "x_bitxor" | "<<" -> "x_shl" | ">>" -> "x_shr" | "in" -> "x_in_op"
            | "and" -> "x_bool_and" | "or" -> "x_bool_or"
            | _ -> failwith ("unknown binary op " ^ op)
          in
          emit_rooted [ slot_boxed kinds a; slot_boxed kinds b2 ] (fun arr ->
              let xa i = if arr = "NULL" then "XV_UNIT" else Printf.sprintf "%s[%d]" arr i in
              assign_xval d (Printf.sprintf "%s(%s, %s)" fn (xa 0) (xa 1)))
        end
    | MakeRange (d, a, b2, inc) ->
        emit_rooted [ slot_boxed kinds a; slot_boxed kinds b2 ] (fun arr ->
            let xa i = Printf.sprintf "%s[%d]" arr i in
            assign_xval d (Printf.sprintf "x_make_range(%s, %s, %d)"
                             (xa 0) (xa 1) (if inc then 1 else 0)))
    | IsType (d, s, tt) ->
        let code, tid = typetest_code tt in
        emit_rooted [ slot_boxed kinds s ] (fun arr ->
            assign_xval d (Printf.sprintf "x_is_type(%s[0], %d, %d)" arr code tid))
    | AsType (d, s, tt) ->
        let code, tid = typetest_code tt in
        let ka = kind_at kinds s in
        let kd = kd_of d in
        (match tt, ka, kd with
         | TTFloat, SKFloat, SKFloat -> p (Printf.sprintf "  tf[%d] = tf[%d];" d s)
         | TTFloat, SKInt, SKFloat -> p (Printf.sprintf "  tf[%d] = (double)ti[%d];" d s)
         | TTFloat, SKFloat, SKUnknown -> p (Printf.sprintf "  t[%d] = x_double(tf[%d]);" d s)
         | TTFloat, SKInt, SKUnknown -> p (Printf.sprintf "  t[%d] = x_double((double)ti[%d]);" d s)
         | TTInteger, SKInt, SKInt -> p (Printf.sprintf "  ti[%d] = ti[%d];" d s)
         | TTInteger, SKInt, SKUnknown -> p (Printf.sprintf "  t[%d] = x_int(ti[%d]);" d s)
         | TTInteger, SKChar, SKInt -> p (Printf.sprintf "  ti[%d] = (int64_t)tc[%d];" d s)
         | TTInteger, SKChar, SKUnknown -> p (Printf.sprintf "  t[%d] = x_int((int64_t)tc[%d]);" d s)
         | TTInteger, SKFloat, SKInt ->
             p (Printf.sprintf "  { double xv = tf[%d]; if (__builtin_expect(!(xv >= -9223372036854775808.0 && xv < 9223372036854775808.0), 0)) x_panic(\"float cannot be converted to integer: out of range\"); ti[%d] = (int64_t)xv; }" s d)
         | TTInteger, SKFloat, SKUnknown ->
             p (Printf.sprintf "  { double xv = tf[%d]; if (__builtin_expect(!(xv >= -9223372036854775808.0 && xv < 9223372036854775808.0), 0)) x_panic(\"float cannot be converted to integer: out of range\"); t[%d] = x_int((int64_t)xv); }" s d)
         | TTCharacter, SKChar, SKChar -> p (Printf.sprintf "  tc[%d] = tc[%d];" d s)
         | TTCharacter, SKChar, SKUnknown -> p (Printf.sprintf "  t[%d] = x_char(tc[%d]);" d s)
         | TTCharacter, SKInt, SKChar ->
             p (Printf.sprintf "  { int64_t xv = ti[%d]; if (__builtin_expect(xv < 0 || xv > 0x10FFFF || (xv >= 0xD800 && xv <= 0xDFFF), 0)) x_panic(\"integer is not a valid character code\"); tc[%d] = (uint32_t)xv; }" s d)
         | _ ->
             emit_rooted [ slot_boxed kinds s ] (fun arr ->
                 assign_xval d (Printf.sprintf "x_convert(%s[0], %d, %d)" arr code tid)))
    | ToStringValue (d, s) ->
        emit_rooted [ slot_boxed kinds s ] (fun arr ->
            assign_xval d (Printf.sprintf "x_to_string_val(%s[0])" arr))
    | ConcatString (d, a, b2) ->
        emit_rooted [ slot_boxed kinds a; slot_boxed kinds b2 ] (fun arr ->
            assign_xval d (Printf.sprintf "x_concat_strings(%s[0], %s[1])" arr arr))
    | MakeList (d, xs) ->
        emit_rooted (List.map (slot_boxed kinds) xs) (fun arr ->
            assign_xval d (Printf.sprintf "x_make_list(%d, %s)" (List.length xs) arr))
    | MakeMap (d, pairs) ->
        let keys = List.map (fun (k, _) -> slot_boxed kinds k) pairs in
        let vals = List.map (fun (_, v) -> slot_boxed kinds v) pairs in
        emit_rooted (keys @ vals) (fun arr ->
            let n = List.length pairs in
            if n = 0 then assign_xval d "x_make_map(0, NULL, NULL)"
            else
              assign_xval d (Printf.sprintf "x_make_map(%d, %s, %s + %d)" n arr arr n))
    | MakeTuple (d, xs) ->
        emit_rooted (List.map (slot_boxed kinds) xs) (fun arr ->
            assign_xval d (Printf.sprintf "x_make_tuple(%d, %s)" (List.length xs) arr))
    | IndexGet (d, o, i) ->
        if kind_at kinds i = SKInt && kind_at kinds o = SKUnknown then begin
          if kd_of d = SKInt then
            p (Printf.sprintf "  ti[%d] = x_index_get_i64_i64(t[%d], ti[%d]);" d o i)
          else
            assign_value d SKUnknown (Printf.sprintf "x_index_get_i64_key(t[%d], ti[%d])" o i)
        end else
          emit_rooted [ slot_boxed kinds o; slot_boxed kinds i ] (fun arr ->
              assign_xval d (Printf.sprintf "x_index_get(%s[0], %s[1])" arr arr))
    | IndexSet (o, i, v) ->
        if kind_at kinds i = SKInt && kind_at kinds o = SKUnknown then begin
          match kind_at kinds v with
          | SKInt -> p (Printf.sprintf "  x_index_set_i64_i64(t[%d], ti[%d], ti[%d]);" o i v)
          | SKUnknown -> p (Printf.sprintf "  x_index_set_i64_key(t[%d], ti[%d], t[%d]);" o i v)
          | SKFloat -> p (Printf.sprintf "  x_index_set_i64_key(t[%d], ti[%d], x_double(tf[%d]));" o i v)
          | SKChar -> p (Printf.sprintf "  x_index_set_i64_key(t[%d], ti[%d], x_char(tc[%d]));" o i v)
          | SKBool -> p (Printf.sprintf "  x_index_set_i64_key(t[%d], ti[%d], x_bool(tb[%d]));" o i v)
        end else
          emit_rooted [ slot_boxed kinds o; slot_boxed kinds i; slot_boxed kinds v ] (fun arr ->
              p (Printf.sprintf "  x_index_set(%s[0], %s[1], %s[2]);" arr arr arr))
    | TypedIndexGet (d, o, i) ->
        if kind_at kinds i = SKInt && kind_at kinds o = SKUnknown then begin
          let dk = kd_of d in
          (match dk with
           | SKInt | SKFloat | SKChar | SKBool ->
               if List.mem o list_slots then begin
                 let expected_kind, expr, slow_expr, store =
                   match dk with
                   | SKInt ->
                       ("K_ILIST", Printf.sprintf "((int64_t *)xlc_data_%d)[(size_t)ti[%d]]" o i,
                        Printf.sprintf "x_list_tget_int(t[%d], ti[%d])" o i, "ti")
                   | SKFloat ->
                       ("K_FLIST", Printf.sprintf "((double *)xlc_data_%d)[(size_t)ti[%d]]" o i,
                        Printf.sprintf "x_list_tget_f64(t[%d], ti[%d])" o i, "tf")
                   | SKChar ->
                       ("K_CLIST", Printf.sprintf "((uint32_t *)xlc_data_%d)[(size_t)ti[%d]]" o i,
                        Printf.sprintf "x_list_tget_char(t[%d], ti[%d])" o i, "tc")
                   | _ ->
                       ("K_BLIST", Printf.sprintf "(((uint8_t *)xlc_data_%d)[(size_t)ti[%d]] != 0)" o i,
                        Printf.sprintf "x_list_tget_bool(t[%d], ti[%d])" o i, "tb")
                 in
                 p (Printf.sprintf "  { if (__builtin_expect(xlc_p_%d == NULL, 0)) { XVal xv_l = t[%d]; if (xv_is_ptr(xv_l)) { XObj *lo = (XObj *)x_ptr_value(xv_l); if (X_KIND(lo) == %s) { XList *ll = (XList *)lo; xlc_p_%d = ll; xlc_len_%d = ll->len; xlc_data_%d = (void *)ll->items; } } }" o o expected_kind o o o);
                 p (Printf.sprintf "    if (__builtin_expect(xlc_p_%d != NULL && (uint64_t)ti[%d] < (uint64_t)xlc_len_%d, 1)) { %s[%d] = %s; } else { %s %s[%d] = %s; } }" o i o store d expr all_list_inv store d slow_expr)
               end else begin
                 let slow_expr =
                   match dk with
                   | SKInt -> Printf.sprintf "x_list_tget_int(t[%d], ti[%d])" o i
                   | SKFloat -> Printf.sprintf "x_list_tget_f64(t[%d], ti[%d])" o i
                   | SKChar -> Printf.sprintf "x_list_tget_char(t[%d], ti[%d])" o i
                   | _ -> Printf.sprintf "x_list_tget_bool(t[%d], ti[%d])" o i
                 in
                 assign_value d dk slow_expr
               end
           | SKUnknown ->
               let expr = Printf.sprintf "x_list_get_i64(t[%d], ti[%d])" o i in
               assign_value d dk expr;
               if all_list_inv <> "" then p ("  " ^ all_list_inv))
        end else begin
          assign_xval d (Printf.sprintf "x_index_get(%s, %s)" (slot_boxed kinds o) (slot_boxed kinds i));
          if all_list_inv <> "" then p ("  " ^ all_list_inv)
        end
    | TypedIndexSet (o, i, v) ->
        if kind_at kinds i = SKInt && kind_at kinds o = SKUnknown then begin
          match kind_at kinds v with
          | SKInt | SKFloat | SKChar | SKBool ->
              if List.mem o list_slots then begin
                let expected_kind, expr, slow_expr =
                  match kind_at kinds v with
                  | SKInt -> ("K_ILIST", Printf.sprintf "((int64_t *)xlc_data_%d)[(size_t)ti[%d]] = ti[%d]" o i v, Printf.sprintf "x_list_tset_int(t[%d], ti[%d], ti[%d])" o i v)
                  | SKFloat -> ("K_FLIST", Printf.sprintf "((double *)xlc_data_%d)[(size_t)ti[%d]] = tf[%d]" o i v, Printf.sprintf "x_list_tset_f64(t[%d], ti[%d], tf[%d])" o i v)
                  | SKChar -> ("K_CLIST", Printf.sprintf "((uint32_t *)xlc_data_%d)[(size_t)ti[%d]] = tc[%d]" o i v, Printf.sprintf "x_list_tset_char(t[%d], ti[%d], tc[%d])" o i v)
                  | _ -> ("K_BLIST", Printf.sprintf "((uint8_t *)xlc_data_%d)[(size_t)ti[%d]] = (uint8_t)(tb[%d] ? 1 : 0)" o i v, Printf.sprintf "x_list_tset_bool(t[%d], ti[%d], tb[%d])" o i v)
                in
                p (Printf.sprintf "  { if (__builtin_expect(xlc_p_%d == NULL, 0)) { XVal xv_l = t[%d]; if (xv_is_ptr(xv_l)) { XObj *lo = (XObj *)x_ptr_value(xv_l); if (X_KIND(lo) == %s) { XList *ll = (XList *)lo; xlc_p_%d = ll; xlc_len_%d = ll->len; xlc_data_%d = (void *)ll->items; } } }" o o expected_kind o o o);
                p (Printf.sprintf "    if (__builtin_expect(xlc_p_%d != NULL && (uint64_t)ti[%d] < (uint64_t)xlc_len_%d, 1)) { %s; } else { %s %s; } }" o i o expr all_list_inv slow_expr)
              end else begin
                (match kind_at kinds v with
                 | SKInt -> p (Printf.sprintf "  x_list_tset_int(t[%d], ti[%d], ti[%d]);" o i v)
                 | SKFloat -> p (Printf.sprintf "  x_list_tset_f64(t[%d], ti[%d], tf[%d]);" o i v)
                 | SKChar -> p (Printf.sprintf "  x_list_tset_char(t[%d], ti[%d], tc[%d]);" o i v)
                 | _ -> p (Printf.sprintf "  x_list_tset_bool(t[%d], ti[%d], tb[%d]);" o i v));
                if all_list_inv <> "" then p ("  " ^ all_list_inv)
              end
          | SKUnknown ->
              p (Printf.sprintf "  x_list_set_i64(t[%d], ti[%d], %s);" o i (slot_boxed kinds v));
              if all_list_inv <> "" then p ("  " ^ all_list_inv)
        end else begin
          p (Printf.sprintf "  x_index_set(%s, %s, %s);" (slot_boxed kinds o) (slot_boxed kinds i) (slot_boxed kinds v));
          if all_list_inv <> "" then p ("  " ^ all_list_inv)
        end
    | TypedStringGet (d, o, i) ->
        (match Hashtbl.find_opt str_alias o with
         | Some (gi, txt) when kind_at kinds i = SKInt && kd_of d = SKChar ->
             let n = String.length txt in
             p (Printf.sprintf "  { int64_t xsi_%d = ti[%d]; if (__builtin_expect((uint64_t)xsi_%d < %dULL, 1)) tc[%d] = (uint32_t)x_gconst_s_%d[xsi_%d]; else x_panic(\"string index is out of range\"); }" d i d n d gi d)
         | Some (gi, txt) when kind_at kinds i = SKInt && kd_of d = SKUnknown ->
             let n = String.length txt in
             p (Printf.sprintf "  { int64_t xsi_%d = ti[%d]; if (__builtin_expect((uint64_t)xsi_%d < %dULL, 1)) t[%d] = x_char((uint32_t)x_gconst_s_%d[xsi_%d]); else x_panic(\"string index is out of range\"); }" d i d n d gi d)
         | _ ->
             if kind_at kinds i = SKInt && kind_at kinds o = SKUnknown && (kd_of d = SKChar || kd_of d = SKUnknown) then begin
               let fast_store =
                 if kd_of d = SKChar then Printf.sprintf "tc[%d] = (uint32_t)(uint8_t)xstrd_%d[ti[%d]];" d o i
                 else Printf.sprintf "t[%d] = x_char((uint32_t)(uint8_t)xstrd_%d[ti[%d]]);" d o i
               in
               let slow_store =
                 if kd_of d = SKChar then Printf.sprintf "tc[%d] = x_string_get_char_i64(xv_s, ti[%d]);" d i
                 else Printf.sprintf "t[%d] = x_string_get_i64(xv_s, ti[%d]);" d i
               in
               p (Printf.sprintf "  { XVal xv_s = t[%d];" o);
               p (Printf.sprintf "    if (__builtin_expect(xv_s != xstrv_%d, 0)) { xstrv_%d = xv_s; xstrd_%d = NULL; xstrl_%d = 0; if (xv_is_ptr(xv_s)) { XObj *so = (XObj *)x_ptr_value(xv_s); if (X_KIND(so) == K_STRING) { XStr *ss = (XStr *)so; if (ss->ascii) { xstrd_%d = ss->data; xstrl_%d = ss->len; } } } }" o o o o o o);
               p (Printf.sprintf "    if (__builtin_expect(xstrd_%d != NULL && (uint64_t)ti[%d] < (uint64_t)xstrl_%d, 1)) { %s } else { %s } }" o i o fast_store slow_store)
             end else if kind_at kinds i = SKInt && kind_at kinds o = SKUnknown then begin
               if kd_of d = SKChar then
                 p (Printf.sprintf "  tc[%d] = x_string_get_char_i64(t[%d], ti[%d]);" d o i)
               else
                 assign_xval d (Printf.sprintf "x_string_get_i64(t[%d], ti[%d])" o i)
             end else
               assign_xval d (Printf.sprintf "x_index_get(%s, %s)" (slot_boxed kinds o) (slot_boxed kinds i)))
    | TypedListLength (d, o) ->
        assign_value d SKInt (Printf.sprintf "x_list_length_i64(%s)" (slot_boxed kinds o))
    | TypedBuilderClear (d, o) ->
        if kind_at kinds o = SKUnknown then begin
          p (Printf.sprintf "  { XVal xv_b = t[%d]; if (__builtin_expect(xv_b != xbuildv_%d, 0)) { xbuildv_%d = xv_b; xbuildp_%d = NULL; if (xv_is_ptr(xv_b)) { XObj *bo = (XObj *)x_ptr_value(xv_b); if (X_KIND(bo) == K_BUILDER) xbuildp_%d = (XBuilder *)bo; } }" o o o o o);
          p (Printf.sprintf "    if (__builtin_expect(xbuildp_%d != NULL, 1)) { xbuildp_%d->len = 0; if (xbuildp_%d->data) xbuildp_%d->data[0] = '\\0'; } else { x_builder_clear_fast(xv_b); } }" o o o o)
        end else
          p (Printf.sprintf "  x_builder_clear_fast(%s);" (slot_boxed kinds o));
        if not (List.mem d dead_after) then assign_xval d "XV_UNIT"
    | TypedBuilderAppendChar (d, o, v) ->
        let obj = slot_boxed kinds o in
        (match kind_at kinds v with
         | SKChar when kind_at kinds o = SKUnknown ->
             p (Printf.sprintf "  { XVal xv_b = t[%d]; if (__builtin_expect(xv_b != xbuildv_%d, 0)) { xbuildv_%d = xv_b; xbuildp_%d = NULL; if (xv_is_ptr(xv_b)) { XObj *bo = (XObj *)x_ptr_value(xv_b); if (X_KIND(bo) == K_BUILDER) xbuildp_%d = (XBuilder *)bo; } }" o o o o o);
             p (Printf.sprintf "    if (__builtin_expect(xbuildp_%d != NULL, 1)) { x_builder_append_code(xbuildp_%d, tc[%d]); } else { x_builder_append_char_slow(xv_b, tc[%d]); } }" o o v v);
             if not (List.mem d dead_after) then assign_xval d "XV_UNIT"
         | SKChar ->
             p (Printf.sprintf "  x_builder_append_char_fast(%s, tc[%d]);" obj v);
             if not (List.mem d dead_after) then assign_xval d "XV_UNIT"
         | SKInt when kind_at kinds o = SKUnknown ->
             p (Printf.sprintf "  { XVal xv_b = t[%d]; if (__builtin_expect(xv_b != xbuildv_%d, 0)) { xbuildv_%d = xv_b; xbuildp_%d = NULL; if (xv_is_ptr(xv_b)) { XObj *bo = (XObj *)x_ptr_value(xv_b); if (X_KIND(bo) == K_BUILDER) xbuildp_%d = (XBuilder *)bo; } }" o o o o o);
             p (Printf.sprintf "    if (__builtin_expect(xbuildp_%d != NULL && (uint64_t)ti[%d] < 128ULL, 1)) { x_builder_append_code(xbuildp_%d, (uint32_t)ti[%d]); } else { x_builder_append_int_fast(xv_b, ti[%d]); } }" o v o v v);
             if not (List.mem d dead_after) then assign_xval d "XV_UNIT"
         | SKInt ->
             p (Printf.sprintf "  x_builder_append_int_fast(%s, ti[%d]);" obj v);
             if not (List.mem d dead_after) then assign_xval d "XV_UNIT"
         | _ ->
             emit_rooted [ slot_boxed kinds v ] (fun arr ->
                 assign_xval d (Printf.sprintf "x_method_call_id(%s, 8, 1, %s)" obj arr)))
    | TypedBuilderToString (d, o) ->
        if kind_at kinds o = SKUnknown && kd_of d = SKUnknown then begin
          p (Printf.sprintf "  { XVal xv_b = t[%d]; if (__builtin_expect(xv_b != xbuildv_%d, 0)) { xbuildv_%d = xv_b; xbuildp_%d = NULL; if (xv_is_ptr(xv_b)) { XObj *bo = (XObj *)x_ptr_value(xv_b); if (X_KIND(bo) == K_BUILDER) xbuildp_%d = (XBuilder *)bo; } }" o o o o o);
          p (Printf.sprintf "    if (__builtin_expect(xbuildp_%d != NULL, 1)) { t[%d] = x_make_string(xbuildp_%d->data ? xbuildp_%d->data : \"\", xbuildp_%d->len); } else { t[%d] = x_builder_to_string_fast(xv_b); } }" o d o o o d)
        end else
          assign_xval d (Printf.sprintf "x_builder_to_string_fast(%s)" (slot_boxed kinds o))
    | SliceGet (d, o, start, stop) ->
        let parts = ref [ slot_boxed kinds o ] in
        let next_index () = List.length !parts in
        let s_idx =
          match start with
          | StartNone -> None
          | StartSlot s -> let i = next_index () in parts := !parts @ [ slot_boxed kinds s ]; Some i
        in
        let e_idx, kind =
          match stop with
          | StopNone -> (None, 0)
          | StopUntil s -> let i = next_index () in parts := !parts @ [ slot_boxed kinds s ]; (Some i, 1)
          | StopThrough s -> let i = next_index () in parts := !parts @ [ slot_boxed kinds s ]; (Some i, 2)
        in
        emit_rooted !parts (fun arr ->
            let elem i = Printf.sprintf "%s[%d]" arr i in
            let sv = match s_idx with None -> "XV_NONE" | Some i -> elem i in
            let ev = match e_idx with None -> "XV_NONE" | Some i -> elem i in
            assign_xval d (Printf.sprintf "x_slice_get(%s[0], %s, %s, %d)" arr sv ev kind))
    | FieldGet (d, o, i) ->
        assign_xval d (Printf.sprintf "x_field_get(%s, %d)" (slot_boxed kinds o) i)
    | FieldSet (o, i, v) ->
        p (Printf.sprintf "  (void)x_field_set(%s, %d, %s);" (slot_boxed kinds o) i (slot_boxed kinds v))
    | TypedFieldGet (d, o, name, tid, i) ->
        let obj = slot_boxed kinds o in
        let lname = c_string_literal name in
        let slow_expr =
          match kd_of d with
          | SKFloat -> Printf.sprintf "x_typed_field_get_f64(%s, %s, %d, %d)" obj lname tid i
          | SKInt -> Printf.sprintf "x_typed_field_get_i64(%s, %s, %d, %d)" obj lname tid i
          | SKBool -> Printf.sprintf "x_unbox_bool(x_typed_field_get(%s, %s, %d, %d))" obj lname tid i
          | SKChar -> Printf.sprintf "x_unbox_char(x_typed_field_get(%s, %s, %d, %d))" obj lname tid i
          | SKUnknown -> Printf.sprintf "x_typed_field_get(%s, %s, %d, %d)" obj lname tid i
        in
        if cached_tid field_slots o <> None then begin
          p (Printf.sprintf "  if (!xrc_%d) xrc_%d = x_need_record_ptr(%s, %d);" o o obj tid);
          let fast_expr =
            match kd_of d with
            | SKFloat -> Printf.sprintf "x_double_value(X_FIELDS(xrc_%d)[%d])" o i
            | SKInt -> Printf.sprintf "x_unbox_i64(X_FIELDS(xrc_%d)[%d])" o i
            | SKBool -> Printf.sprintf "x_unbox_bool(X_FIELDS(xrc_%d)[%d])" o i
            | SKChar -> Printf.sprintf "x_unbox_char(X_FIELDS(xrc_%d)[%d])" o i
            | SKUnknown -> Printf.sprintf "X_FIELDS(xrc_%d)[%d]" o i
          in
          let dst = storage_of (kd_of d) d in
          p (Printf.sprintf "  %s = %s;" dst fast_expr)
        end else begin
          match kd_of d with
          | SKFloat -> p (Printf.sprintf "  tf[%d] = %s;" d slow_expr)
          | SKInt -> p (Printf.sprintf "  ti[%d] = %s;" d slow_expr)
          | SKBool -> p (Printf.sprintf "  tb[%d] = %s;" d slow_expr)
          | SKChar -> p (Printf.sprintf "  tc[%d] = %s;" d slow_expr)
          | SKUnknown -> p (Printf.sprintf "  t[%d] = %s;" d slow_expr)
        end
    | TypedFieldSet (o, name, tid, i, v) ->
        let obj = slot_boxed kinds o in
        let lname = c_string_literal name in
        let boxed_v = slot_boxed kinds v in
        if cached_tid field_slots o <> None then begin
          p (Printf.sprintf "  if (!xrc_%d) xrc_%d = x_need_record_ptr(%s, %d);" o o obj tid);
          p (Printf.sprintf "  { XVal xv = %s; X_FIELDS(xrc_%d)[%d] = xv; }" boxed_v o i)
        end else
          p (Printf.sprintf "  (void)x_typed_field_set(%s, %s, %d, %d, %s);" obj lname tid i boxed_v)
    | MemberGet (d, o, name) ->
        assign_xval d (Printf.sprintf "x_member_get(%s, %s)" (slot_boxed kinds o) (c_string_literal name))
    | MemberSet (o, name, v) ->
        p (Printf.sprintf "  (void)x_member_set(%s, %s, %s);"
             (slot_boxed kinds o) (c_string_literal name) (slot_boxed kinds v))
    | RecordNew (d, id, xs) ->
        emit_rooted (List.map (slot_boxed kinds) xs) (fun arr ->
            assign_xval d (Printf.sprintf "x_record_new(%d, %d, %s)"
                             id (List.length xs) arr))
    | ChoiceNew (d, id, variant, xs) ->
        emit_rooted (List.map (slot_boxed kinds) xs) (fun arr ->
            assign_xval d (Printf.sprintf "x_choice_new(%d, %d, %d, %s)"
                             id variant (List.length xs) arr))
    | ChoiceTest (d, s, id, variant) ->
        emit_rooted [ slot_boxed kinds s ] (fun arr ->
            assign_xval d (Printf.sprintf "x_choice_test(%s[0], %d, %d)" arr id variant))
    | TupleGet (d, o, i) ->
        assign_xval d (Printf.sprintf "x_tuple_get(%s, %d)" (slot_boxed kinds o) i)
    | Call (d, name, xs) ->
        let cname = c_name_of_func name in
        let pk, rk =
          match Hashtbl.find_opt fn_meta name with
          | Some m -> m
          | None -> failwith ("unknown callee metadata: " ^ name)
        in
        let arg_pairs =
          if List.length xs = List.length pk then
            List.map2 (fun s k -> (k, convert_slot kinds s k)) xs pk
          else List.map (fun s -> (SKUnknown, slot_boxed kinds s)) xs
        in
        let boxed_exprs = List.filter_map (fun (k, e) -> if k = SKUnknown then Some e else None) arg_pairs in
        if boxed_exprs = [] then begin
          let call = Printf.sprintf "%s(%s)" cname (String.concat ", " (List.map snd arg_pairs)) in
          assign_value d rk call
        end else
          emit_rooted boxed_exprs (fun arr ->
              let next_boxed = ref 0 in
              let args =
                List.map
                  (fun (k, e) ->
                     if k = SKUnknown then begin
                       let s = Printf.sprintf "%s[%d]" arr !next_boxed in
                       incr next_boxed; s
                     end else e)
                  arg_pairs
              in
              let call = Printf.sprintf "%s(%s)" cname (String.concat ", " args) in
              assign_value d rk call)
    | Builtin (d, name, xs) ->
        (match name, xs with
         | "sqrt", [ a ] when kind_at kinds d = SKFloat && kind_at kinds a = SKFloat ->
             p (Printf.sprintf "  tf[%d] = sqrt(tf[%d]);" d a)
         | _ ->
             let arg_exprs = List.map (slot_boxed kinds) xs in
             emit_rooted arg_exprs (fun arr ->
                 let arg i =
                   if arr = "NULL" then "XV_UNIT"
                   else match List.nth_opt arg_exprs i with
                     | Some _ -> Printf.sprintf "%s[%d]" arr i
                     | None -> "XV_UNIT"
                 in
                 assign_xval d (builtin_expr ~name ~nargs:(List.length xs) ~arr ~arg)))
    | InlineAsm (d, template, outputs, inputs, clobbers) ->
        if outputs = [] && inputs = [] && clobbers = [] then
          p (Printf.sprintf "  __asm__(%s);" (c_string_literal template))
        else begin
          let out_part =
            String.concat ", "
              (List.map
                 (fun (c, slot) ->
                    let store = storage_of (kind_at kinds slot) slot in
                    Printf.sprintf "%s(%s)" (c_string_literal c) store)
                 outputs)
          in
          let in_part =
            String.concat ", "
              (List.map
                 (fun (c, slot) ->
                    let store = storage_of (kind_at kinds slot) slot in
                    Printf.sprintf "%s(%s)" (c_string_literal c) store)
                 inputs)
          in
          let clob_part =
            String.concat ", " (List.map c_string_literal clobbers)
          in
          let line = Buffer.create 128 in
          Buffer.add_string line "  __asm__ volatile(";
          Buffer.add_string line (c_string_literal template);
          Buffer.add_string line " : ";
          Buffer.add_string line out_part;
          if inputs <> [] || clobbers <> [] then begin
            Buffer.add_string line " : ";
            Buffer.add_string line in_part
          end;
          if clobbers <> [] then begin
            Buffer.add_string line " : ";
            Buffer.add_string line clob_part
          end;
          Buffer.add_string line ");";
          p (Buffer.contents line)
        end;
        assign_xval d "XV_UNIT"
    | MethodCall (d, recv, name, xs) ->
        let exprs = slot_boxed kinds recv :: List.map (slot_boxed kinds) xs in
        emit_rooted exprs (fun arr ->
            let args_ptr = if xs = [] then "NULL" else arr ^ " + 1" in
            assign_xval d (Printf.sprintf "x_method_call_id(%s[0], %d, %d, %s)"
                             arr (method_code name) (List.length xs) args_ptr))
    | IterNew (d, s) ->
        assign_xval d (Printf.sprintf "x_make_iter(%s)" (slot_boxed kinds s))
    | IterStep (c, it, k, v) ->
        assign_xval c (Printf.sprintf "x_iter_step(t[%d], &t[%d], &t[%d])" it k v)
    | GetGlobal (d, name) ->
        let gi = global_index name in
        let gk = global_kinds.(gi) in
        (match Hashtbl.find_opt const_string_globals name with
         | Some v -> Hashtbl.replace str_alias d v
         | None -> Hashtbl.remove str_alias d);
        (match Hashtbl.find_opt const_globals gi with
         | Some (CSInt _) -> assign_value d SKInt (Printf.sprintf "x_gconst_i_%d" gi)
         | Some (CSFlt _) -> assign_value d SKFloat (Printf.sprintf "x_double_value(x_gconst_f_%d)" gi)
         | Some (CSBool _) -> assign_value d SKBool (Printf.sprintf "x_gconst_b_%d" gi)
         | Some (CSChar _) -> assign_value d SKChar (Printf.sprintf "x_gconst_c_%d" gi)
         | _ ->
             (match gk with
              | SKInt -> assign_value d SKInt (Printf.sprintf "x_user_gint[%d]" gi)
              | SKFloat -> assign_value d SKFloat (Printf.sprintf "x_user_gfloat[%d]" gi)
              | SKBool -> assign_value d SKBool (Printf.sprintf "x_user_gbool[%d]" gi)
              | SKChar -> assign_value d SKChar (Printf.sprintf "x_user_gchar[%d]" gi)
              | SKUnknown -> assign_xval d (c_name_of_global name)))
    | SetGlobal (name, s) ->
        let gi = global_index name in
        let gk = global_kinds.(gi) in
        let boxed = slot_boxed kinds s in
        (match gk with
         | SKInt ->
             p (Printf.sprintf "  { XVal gv = %s; x_user_globals[%d] = gv; x_user_gint[%d] = x_unbox_i64(gv); }" boxed gi gi)
         | SKFloat ->
             p (Printf.sprintf "  { XVal gv = %s; x_user_globals[%d] = gv; x_user_gfloat[%d] = x_unbox_f64(gv); }" boxed gi gi)
         | SKBool ->
             p (Printf.sprintf "  { XVal gv = %s; x_user_globals[%d] = gv; x_user_gbool[%d] = x_unbox_bool(gv); }" boxed gi gi)
         | SKChar ->
             p (Printf.sprintf "  { XVal gv = %s; x_user_globals[%d] = gv; x_user_gchar[%d] = x_unbox_char(gv); }" boxed gi gi)
         | SKUnknown ->
             p (Printf.sprintf "  %s = %s;" (c_name_of_global name) boxed))
    | Jump l -> p (Printf.sprintf "  goto L%d;" l)
    | JumpIfFalse (s, l) ->
        let k = kind_at kinds s in
        if k = SKBool then p (Printf.sprintf "  if (!tb[%d]) goto L%d;" s l)
        else p (Printf.sprintf "  if (!x_bool_req(%s, \"condition must be a boolean\")) goto L%d;"
                  (slot_boxed kinds s) l)
    | JumpIfTrue (s, l) ->
        let k = kind_at kinds s in
        if k = SKBool then p (Printf.sprintf "  if (tb[%d]) goto L%d;" s l)
        else p (Printf.sprintf "  if (x_bool_req(%s, \"condition must be a boolean\")) goto L%d;"
                  (slot_boxed kinds s) l)
    | Return opt ->
        let restore = if has_frame then "x_frames = fr.prev; " else "" in
        (match opt with
         | None ->
             if ret_kind = SKUnknown then
               p (Printf.sprintf "  { %sreturn XV_UNIT; }" restore)
             else
               p "  x_panic(\"function reached its end without returning a value\");"
         | Some s ->
             let e = convert_slot kinds s ret_kind in
             if has_frame then
               p (Printf.sprintf "  { %s x_ret = %s; x_frames = fr.prev; return x_ret; }"
                    (c_type_of_kind ret_kind) e)
             else
               p (Printf.sprintf "  return %s;" e))
    | MakeClosure (d, name, caps) ->
        let idx =
          match Hashtbl.find_opt fn_indices name with
          | Some i -> i
          | None -> failwith ("unknown closure function in codegen: " ^ name)
        in
        if caps = [] then
          assign_xval d (Printf.sprintf "x_make_closure(&x_desc_%d, 0, NULL)" idx)
        else
          emit_rooted (List.map (slot_boxed kinds) caps) (fun arr ->
              assign_xval d (Printf.sprintf "x_make_closure(&x_desc_%d, %d, %s)"
                               idx (List.length caps) arr))
    | CallClosure (d, fn, args) ->
        let arg_slots = List.map snd args in
        let all_slots = fn :: arg_slots in
        let exprs = List.map (slot_boxed kinds) all_slots in
        let nargs = List.length arg_slots in
        emit_rooted exprs (fun arr ->
            let args_ptr =
              if nargs = 0 then "NULL" else Printf.sprintf "%s + 1" arr
            in
            let has_named = List.exists (fun (n, _) -> n <> None) args in
            let names_ptr =
              if not has_named then "NULL"
              else
                let items =
                  List.map
                    (fun (n, _) ->
                       match n with
                       | None -> "NULL"
                       | Some s -> c_string_literal s)
                    args
                in
                "(const char *const[]){ " ^ String.concat ", " items ^ " }"
            in
            assign_xval d (Printf.sprintf "x_call_closure(%s[0], %d, %s, %s)"
                             arr nargs args_ptr names_ptr))
    | BoxNew (d, init) ->
        let init_e = slot_boxed kinds init in
        emit_rooted [ init_e ] (fun arr ->
            assign_xval d (Printf.sprintf "x_box_new(%s[0])" arr))
    | BoxGet (d, box) ->
        assign_xval d (Printf.sprintf "x_box_get(%s)" (slot_boxed kinds box))
    | BoxSet (box, v) ->
        p (Printf.sprintf "  x_box_set(%s, %s);"
             (slot_boxed kinds box) (slot_boxed kinds v))
    | ChannelNew d ->
        assign_xval d "x_channel_new()"
    | ChannelSend (ch, v) ->
        emit_rooted [ slot_boxed kinds ch; slot_boxed kinds v ] (fun arr ->
            p (Printf.sprintf "  (void)x_channel_send(%s[0], %s[1]);" arr arr))
    | ChannelReceive (d, ch) ->
        emit_rooted [ slot_boxed kinds ch ] (fun arr ->
            assign_xval d (Printf.sprintf "x_channel_receive(%s[0])" arr))
    | SetThrow s ->
        p (Printf.sprintf "  x_set_throw(%s);" (slot_boxed kinds s))
    | ClearThrow ->
        p "  x_clear_throw();"
    | GetThrown d ->
        assign_xval d "x_get_throw()"
    | JumpIfThrow l ->
        if program_may_throw then
          p (Printf.sprintf "  if (x_has_throw()) goto L%d;" l)
    | Throw s ->
        let restore = if has_frame then "x_frames = fr.prev; " else "" in
        let zero =
          match ret_kind with
          | SKInt -> "0"
          | SKFloat -> "0.0"
          | SKBool -> "false"
          | SKChar -> "0U"
          | SKUnknown -> "XV_UNIT"
        in
        p (Printf.sprintf "  { x_set_throw(%s); %sreturn %s; }"
             (slot_boxed kinds s) restore zero)
    | Rethrow ->
        let restore = if has_frame then "x_frames = fr.prev; " else "" in
        let zero =
          match ret_kind with
          | SKInt -> "0"
          | SKFloat -> "0.0"
          | SKBool -> "false"
          | SKChar -> "0U"
          | SKUnknown -> "XV_UNIT"
        in
        p (Printf.sprintf "  { %sreturn %s; }" restore zero)
    | Fail msg ->
        p (Printf.sprintf "  x_panic(%s);" (c_string_literal msg));
    | Nop -> p "  ;");
    if Hashtbl.length field_slots > 0 then
      List.iter
        (fun s ->
           match cached_tid field_slots s with
           | Some _ -> p (Printf.sprintf "  xrc_%d = NULL;" s)
           | None -> ())
        (snd (instr_uses_defs instr));
    if list_slots <> [] then begin
      let inv_defs = list_invalidate_defs list_slots xdefs in
      if inv_defs <> "" then p ("  " ^ inv_defs);
      if instr_invalidates_list_caches instr then p ("  " ^ list_invalidate_all list_slots)
    end;
    List.iter
      (fun s -> p (Printf.sprintf "  t[%d] = 0;" s))
      dead_after
  in
  (* init program -- all slots boxed until constants are set *)
  emitln "static void x_init_program(void) {";
  emitln (Printf.sprintf "  XVal t[%d] = {0};" (max 1 prog.init_slots));
  emitln (Printf.sprintf "  XFrame fr; fr.slots = t; fr.n = %d; fr.prev = x_frames; x_frames = &fr;" (max 1 prog.init_slots));
  let init_kinds = Array.make (max 1 prog.init_slots) SKUnknown in
  emit_cache_decls init_kinds prog.init_body;
  let init_field_slots : (int, int option) Hashtbl.t = Hashtbl.create 1 in
  let init_str_alias = Hashtbl.create 1 in
  let init_list_slots = list_cache_slots_for init_kinds prog.init_body in
  List.iter (emit_instr out init_kinds ~ret_kind:SKUnknown ~has_frame:true ~field_slots:init_field_slots ~dead_after:[] ~str_alias:init_str_alias ~list_slots:init_list_slots) prog.init_body;
  emitln "  x_frames = fr.prev;";
  emitln "}";
  emitln "";
  (* functions *)
  List.iteri
    (fun i f ->
       let params =
         match f.xparams with
         | [] -> "void"
         | ps ->
             String.concat ", "
               (List.map2 (fun j s ->
                    Printf.sprintf "%s a%d"
                      (c_type_of_kind (kind_at f.xslot_kinds s)) j)
                   (List.mapi (fun k _ -> k) ps) ps)
       in
       if f.xnaked then begin
         emitln (Printf.sprintf "static __attribute__((naked,noinline)) %s x_fn_%d(%s) {"
                   (c_type_of_kind f.xret_kind) i params);
         List.iter
           (fun instr ->
              match instr with
              | InlineAsm (_, template, [], [], []) ->
                  emitln (Printf.sprintf "  __asm__(%s);" (c_string_literal template))
              | InlineAsm _ ->
                  failwith "inline asm with operands is not allowed in a naked function"
              | _ -> ())
           f.xbody;
         emitln "}";
         emitln ""
       end else begin
         let n = max 1 f.xnslots in
         let has_boxed = Array.exists (fun k -> k = SKUnknown) f.xslot_kinds in
         let params = params in
         emitln (Printf.sprintf "static %s x_fn_%d(%s) {"
                   (c_type_of_kind f.xret_kind) i params);
         emitln (Printf.sprintf "  int64_t ti[%d]; double tf[%d]; bool tb[%d]; uint32_t tc[%d];" n n n n);
         if has_boxed then begin
           emitln (Printf.sprintf "  XVal t[%d] = {0};" n);
           emitln (Printf.sprintf "  XFrame fr; fr.slots = t; fr.n = %d; fr.prev = x_frames; x_frames = &fr;" n)
         end;
         let field_slots = typed_field_object_slots f.xbody in
         Hashtbl.iter
           (fun slot tidopt ->
              match tidopt with
              | Some _ -> emitln (Printf.sprintf "  XObj *xrc_%d = NULL;" slot)
              | None -> ())
           field_slots;
         emit_cache_decls f.xslot_kinds f.xbody;
         List.iteri
           (fun j slot ->
              let k = kind_at f.xslot_kinds slot in
              emitln (Printf.sprintf "  %s = a%d;" (storage_of k slot) j))
           f.xparams;
         (* cached record pointers are validated lazily on field access *)
         let dead_after = compute_dead_after f in
         let f_str_alias = Hashtbl.create 7 in
         let f_list_slots = list_cache_slots_for f.xslot_kinds f.xbody in
         List.iteri
           (fun idx instr ->
              let da = if idx < Array.length dead_after then dead_after.(idx) else [] in
              emit_instr out f.xslot_kinds ~ret_kind:f.xret_kind ~has_frame:has_boxed ~field_slots ~dead_after:da ~str_alias:f_str_alias ~list_slots:f_list_slots instr)
           f.xbody;
         if has_boxed then emitln "  x_frames = fr.prev;";
         emitln "  x_panic(\"function reached its end without returning a value\");";
         emitln "}";
         emitln ""
       end)
    prog.functions;
  (* closure wrappers *)
  List.iteri
    (fun i f ->
       let nuser = List.length f.xparams - f.xcapture_count in
       emitln (Printf.sprintf "static XVal x_wrap_%d(XVal *xcap, int x_nargs, const XVal *x_args) {" i);
       emitln "  (void)x_nargs;";
       let args =
         List.mapi
           (fun idx slot ->
              let k = kind_at f.xslot_kinds slot in
              let src =
                if idx < f.xcapture_count then
                  Printf.sprintf "xcap[%d]" idx
                else
                  Printf.sprintf "x_args[%d]" (idx - f.xcapture_count)
              in
              if k = SKUnknown then src else unbox_expr_of_kind k src)
           f.xparams
       in
       let call = Printf.sprintf "x_fn_%d(%s)" i (String.concat ", " args) in
       let ret_expr =
         if f.xret_kind = SKUnknown then call
         else boxed_expr_of_kind f.xret_kind call
       in
       emitln (Printf.sprintf "  return %s;" ret_expr);
       emitln "}";
       emitln "")
    prog.functions;
  (* main *)
  let main_cname = c_name_of_func prog.main_name in
  emitln "int main(int argc, char **argv) {";
  emitln "#ifdef _WIN32";
  emitln "  _setmode(_fileno(stdout), _O_BINARY);";
  emitln "  _setmode(_fileno(stdin), _O_BINARY);";
  emitln "#endif";
  emitln "  x_set_args(argc, argv);";
  emitln "  x_rt_start_main();";
  emitln (Printf.sprintf "  for (int i = 0; i < %d; i++) x_user_globals[i] = XV_UNIT;" nglobals);
  emitln (Printf.sprintf "  x_register_globals(x_user_globals, %d);" nglobals);
  emitln "  x_init_program();";
  emitln (Printf.sprintf "  (void)%s();" main_cname);
  if program_may_throw then
    emitln "  if (x_has_throw()) x_unhandled_throw();";
  emitln "  fflush(stdout);";
  emitln "  x_rt_stop_main();";
  emitln "  return 0;";
  emitln "}";
  Buffer.contents out
