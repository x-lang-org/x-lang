(* XIR: the typed-by-construction, slot-based middle end for X.
   Instructions are linear, with explicit labels and temporaries.  Values
   flowing between instructions are represented by slots; the C23 backend maps
   all slots to the runtime's 64-bit tagged value type. *)

type typetest =
  | TTInteger
  | TTFloat
  | TTBoolean
  | TTCharacter
  | TTString
  | TTUnit
  | TTNone
  | TTList
  | TTMap
  | TTRecord of int
  | TTChoice of int
  | TTTuple
  | TTAny

type slice_start =
  | StartNone
  | StartSlot of int

type slice_stop =
  | StopNone
  | StopUntil of int
  | StopThrough of int

type instr =
  | Label of int
  | ConstInt of int * int64
  | ConstFloatBits of int * int64
  | ConstBool of int * bool
  | ConstChar of int * int
  | ConstString of int * string
  | ConstUnit of int
  | ConstNone of int
  | Move of int * int
  | Unary of int * string * int
  | Binary of int * string * int * int
  | MakeRange of int * int * int * bool
  | IsType of int * int * typetest
  | AsType of int * int * typetest
  | ToStringValue of int * int
  | ConcatString of int * int * int
  | MakeList of int * int list
  | MakeMap of int * (int * int) list
  | MakeTuple of int * int list
  | IndexGet of int * int * int
  | IndexSet of int * int * int
  | TypedIndexGet of int * int * int
  | TypedIndexSet of int * int * int
  | TypedStringGet of int * int * int
  | TypedListLength of int * int
  | TypedBuilderClear of int * int
  | TypedBuilderAppendChar of int * int * int
  | TypedBuilderToString of int * int
  | SliceGet of int * int * slice_start * slice_stop
  | FieldGet of int * int * int
  | FieldSet of int * int * int
  | TypedFieldGet of int * int * string * int * int
  | TypedFieldSet of int * string * int * int * int
  | MemberGet of int * int * string
  | MemberSet of int * string * int
  | RecordNew of int * int * int list
  | ChoiceNew of int * int * int * int list
  | ChoiceTest of int * int * int * int
  | TupleGet of int * int * int
  | Call of int * string * int list
  | CallClosure of int * int * (string option * int) list
  | MakeClosure of int * string * int list
  | BoxNew of int * int
  | BoxGet of int * int
  | BoxSet of int * int
  | ChannelNew of int
  | ChannelSend of int * int
  | ChannelReceive of int * int
  | Builtin of int * string * int list
  | InlineAsm of int * string * (string * int) list * (string * int) list * string list
  | MethodCall of int * int * string * int list
  | IterNew of int * int
  | IterStep of int * int * int * int
  | GetGlobal of int * string
  | SetGlobal of string * int
  | Jump of int
  | JumpIfFalse of int * int
  | JumpIfTrue of int * int
  | Return of int option
  | Throw of int
  | SetThrow of int
  | ClearThrow
  | GetThrown of int
  | JumpIfThrow of int
  | Rethrow
  | Fail of string
  | Nop

type scalar_kind =
  | SKUnknown
  | SKInt
  | SKFloat
  | SKBool
  | SKChar

type func = {
  xname : string;
  xparams : int list;
  xnslots : int;
  xbody : instr list;
  xpos : Ast.pos;
  xslot_kinds : scalar_kind array;
  xret_kind : scalar_kind;
  xcapture_count : int;
  xparam_names : string list;
  xnaked : bool;
}

type record_meta = {
  rm_name : string;
  rm_id : int;
  rm_fields : string list;
}

type variant_meta = {
  vm_name : string;
  vm_id : int;
  vm_fields : string list;
}

type choice_meta = {
  cm_name : string;
  cm_id : int;
  cm_variants : variant_meta list;
}

type program = {
  functions : func list;
  globals : string list;
  global_kinds : scalar_kind list;
  init_slots : int;
  init_body : instr list;
  records : record_meta list;
  choices : choice_meta list;
  global_asm : string list;
  main_name : string;
}

let string_of_typetest = function
  | TTInteger -> "integer"
  | TTFloat -> "float"
  | TTBoolean -> "boolean"
  | TTCharacter -> "character"
  | TTString -> "string"
  | TTUnit -> "unit"
  | TTNone -> "none"
  | TTList -> "list"
  | TTMap -> "map"
  | TTRecord id -> "record#" ^ string_of_int id
  | TTChoice id -> "choice#" ^ string_of_int id
  | TTTuple -> "tuple"
  | TTAny -> "any"

let string_of_instr = function
  | Label l -> Printf.sprintf "L%d:" l
  | ConstInt (d, n) -> Printf.sprintf "  t%d = int %Ld" d n
  | ConstFloatBits (d, b) -> Printf.sprintf "  t%d = float 0x%Lx" d b
  | ConstBool (d, b) -> Printf.sprintf "  t%d = %b" d b
  | ConstChar (d, c) -> Printf.sprintf "  t%d = char %d" d c
  | ConstString (d, s) ->
      let shown =
        if String.length s > 40 then String.sub s 0 40 ^ "..." else s
      in
      Printf.sprintf "  t%d = string %S" d shown
  | ConstUnit d -> Printf.sprintf "  t%d = ()" d
  | ConstNone d -> Printf.sprintf "  t%d = none" d
  | Move (d, s) -> Printf.sprintf "  t%d = t%d" d s
  | Unary (d, op, a) -> Printf.sprintf "  t%d = %s t%d" d op a
  | Binary (d, op, a, b) -> Printf.sprintf "  t%d = t%d %s t%d" d a op b
  | MakeRange (d, a, b, inc) ->
      Printf.sprintf "  t%d = range t%d %s t%d" d a (if inc then "through" else "until") b
  | IsType (d, s, t) -> Printf.sprintf "  t%d = t%d is %s" d s (string_of_typetest t)
  | AsType (d, s, t) -> Printf.sprintf "  t%d = t%d as %s" d s (string_of_typetest t)
  | ToStringValue (d, s) -> Printf.sprintf "  t%d = string(t%d)" d s
  | ConcatString (d, a, b) -> Printf.sprintf "  t%d = concat t%d t%d" d a b
  | MakeList (d, xs) ->
      Printf.sprintf "  t%d = [%s]" d (String.concat ", " (List.map (fun x -> "t" ^ string_of_int x) xs))
  | MakeMap (d, xs) ->
      Printf.sprintf "  t%d = {%s}" d
        (String.concat ", " (List.map (fun (k, v) -> Printf.sprintf "t%d: t%d" k v) xs))
  | MakeTuple (d, xs) ->
      Printf.sprintf "  t%d = (%s)" d (String.concat ", " (List.map (fun x -> "t" ^ string_of_int x) xs))
  | IndexGet (d, o, i) -> Printf.sprintf "  t%d = t%d[t%d]" d o i
  | IndexSet (o, i, v) -> Printf.sprintf "  t%d[t%d] = t%d" o i v
  | TypedIndexGet (d, o, i) -> Printf.sprintf "  t%d = list[t%d] t%d" d o i
  | TypedIndexSet (o, i, v) -> Printf.sprintf "  list[t%d][t%d] = t%d" o i v
  | TypedStringGet (d, o, i) -> Printf.sprintf "  t%d = string[t%d] t%d" d o i
  | TypedListLength (d, o) -> Printf.sprintf "  t%d = list_length t%d" d o
  | TypedBuilderClear (d, o) -> Printf.sprintf "  t%d = builder_clear t%d" d o
  | TypedBuilderAppendChar (d, o, v) -> Printf.sprintf "  t%d = builder_append_char t%d t%d" d o v
  | TypedBuilderToString (d, o) -> Printf.sprintf "  t%d = builder_to_string t%d" d o
  | SliceGet (d, o, s, e) ->
      let ss = match s with StartNone -> "" | StartSlot x -> Printf.sprintf "from t%d " x in
      let se = match e with
        | StopNone -> ""
        | StopUntil x -> Printf.sprintf "until t%d" x
        | StopThrough x -> Printf.sprintf "through t%d" x
      in
      Printf.sprintf "  t%d = t%d[%s%s]" d o ss se
  | FieldGet (d, o, i) -> Printf.sprintf "  t%d = field(t%d, %d)" d o i
  | FieldSet (o, i, v) -> Printf.sprintf "  field(t%d, %d) = t%d" o i v
  | TypedFieldGet (d, o, name, tid, i) ->
      Printf.sprintf "  t%d = typed_field(t%d, %s, record#%d, %d)" d o name tid i
  | TypedFieldSet (o, name, tid, i, v) ->
      Printf.sprintf "  typed_field(t%d, %s, record#%d, %d) = t%d" o name tid i v
  | MemberGet (d, o, name) -> Printf.sprintf "  t%d = t%d.%s" d o name
  | MemberSet (o, name, v) -> Printf.sprintf "  t%d.%s = t%d" o name v
  | RecordNew (d, id, xs) ->
      Printf.sprintf "  t%d = record#%d(%s)" d id (String.concat ", " (List.map (fun x -> "t" ^ string_of_int x) xs))
  | ChoiceNew (d, id, v, xs) ->
      Printf.sprintf "  t%d = choice#%d.%d(%s)" d id v (String.concat ", " (List.map (fun x -> "t" ^ string_of_int x) xs))
  | ChoiceTest (d, s, id, v) -> Printf.sprintf "  t%d = choice?#%d.%d(t%d)" d id v s
  | TupleGet (d, o, i) -> Printf.sprintf "  t%d = t%d.%d" d o i
  | Call (d, name, xs) ->
      Printf.sprintf "  t%d = call %s(%s)" d name (String.concat ", " (List.map (fun x -> "t" ^ string_of_int x) xs))
  | CallClosure (d, fn, args) ->
      let show (n, x) =
        match n with
        | None -> Printf.sprintf "t%d" x
        | Some name -> Printf.sprintf "%s: t%d" name x
      in
      Printf.sprintf "  t%d = call_closure t%d(%s)" d fn (String.concat ", " (List.map show args))
  | MakeClosure (d, name, captures) ->
      Printf.sprintf "  t%d = closure %s[%s]" d name
        (String.concat ", " (List.map (fun x -> "t" ^ string_of_int x) captures))
  | BoxNew (d, init) -> Printf.sprintf "  t%d = box(t%d)" d init
  | BoxGet (d, box) -> Printf.sprintf "  t%d = box_get(t%d)" d box
  | BoxSet (box, v) -> Printf.sprintf "  box_set(t%d, t%d)" box v
  | ChannelNew d -> Printf.sprintf "  t%d = channel_new()" d
  | ChannelSend (ch, v) -> Printf.sprintf "  channel_send(t%d, t%d)" ch v
  | ChannelReceive (d, ch) -> Printf.sprintf "  t%d = channel_receive(t%d)" d ch
  | Builtin (d, name, xs) ->
      Printf.sprintf "  t%d = builtin %s(%s)" d name (String.concat ", " (List.map (fun x -> "t" ^ string_of_int x) xs))
  | InlineAsm (d, template, outputs, inputs, clobbers) ->
      let op (c, s) = Printf.sprintf "%s t%d" c s in
      Printf.sprintf "  t%d = asm %S outs[%s] ins[%s] clobbers[%s]" d template
        (String.concat ", " (List.map op outputs))
        (String.concat ", " (List.map op inputs))
        (String.concat ", " clobbers)
  | MethodCall (d, o, name, xs) ->
      Printf.sprintf "  t%d = t%d.%s(%s)" d o name (String.concat ", " (List.map (fun x -> "t" ^ string_of_int x) xs))
  | IterNew (d, s) -> Printf.sprintf "  t%d = iterator(t%d)" d s
  | IterStep (c, it, k, v) -> Printf.sprintf "  t%d = iterate t%d -> t%d, t%d" c it k v
  | GetGlobal (d, name) -> Printf.sprintf "  t%d = global %s" d name
  | SetGlobal (name, s) -> Printf.sprintf "  global %s = t%d" name s
  | Jump l -> Printf.sprintf "  jump L%d" l
  | JumpIfFalse (s, l) -> Printf.sprintf "  if not t%d jump L%d" s l
  | JumpIfTrue (s, l) -> Printf.sprintf "  if t%d jump L%d" s l
  | Return None -> "  return"
  | Return (Some s) -> Printf.sprintf "  return t%d" s
  | Throw s -> Printf.sprintf "  throw t%d" s
  | SetThrow s -> Printf.sprintf "  set_throw t%d" s
  | ClearThrow -> "  clear_throw"
  | GetThrown d -> Printf.sprintf "  t%d = get_thrown" d
  | JumpIfThrow l -> Printf.sprintf "  if throw jump L%d" l
  | Rethrow -> "  rethrow"
  | Fail msg -> Printf.sprintf "  fail %S" msg
  | Nop -> "  nop"

let dump_function f =
  let b = Buffer.create 256 in
  Buffer.add_string b
    (Printf.sprintf "function %s(slots=%d, params=[%s]):\n"
       f.xname f.xnslots
       (String.concat ", " (List.map (fun p -> "t" ^ string_of_int p) f.xparams)));
  List.iter (fun i -> Buffer.add_string b (string_of_instr i ^ "\n")) f.xbody;
  Buffer.contents b

let dump_program p =
  let b = Buffer.create 1024 in
  List.iter
    (fun r -> Buffer.add_string b ("record " ^ r.rm_name ^ " #" ^ string_of_int r.rm_id ^ "\n"))
    p.records;
  List.iter
    (fun c ->
       Buffer.add_string b ("choice " ^ c.cm_name ^ " #" ^ string_of_int c.cm_id ^ "\n");
       List.iter
         (fun v -> Buffer.add_string b ("  variant " ^ v.vm_name ^ " #" ^ string_of_int v.vm_id ^ "\n"))
         c.cm_variants)
    p.choices;
  Buffer.add_string b "constant initialization:\n";
  List.iter (fun i -> Buffer.add_string b (string_of_instr i ^ "\n")) p.init_body;
  List.iter (fun f -> Buffer.add_string b (dump_function f)) p.functions;
  Buffer.contents b
