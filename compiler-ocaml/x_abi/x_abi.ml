(** X-ABI (XCA2 section 5.8.8, ADR-005/009): the single authority for value
    layout, heap-object layout, calling conventions and target specs.
    Backends and the C runtime must take every constant from here; the
    historical triplication of the 16-byte value layout (C header, Zig
    preamble, native machine code) is exactly what this module removes.

    The OCaml implementation keeps the constants and *generates* the C
    header / Zig constants from them, with static assertions. *)

type endian = Little_endian | Big_endian

type call_conv = X_conv | C_conv | Fast_conv

let string_of_call_conv = function
  | X_conv -> "x"
  | C_conv -> "c"
  | Fast_conv -> "fast"

type target = {
  triple : string;
  cpu : string;
  features : string list;
  pointer_width : int; (** bytes *)
  endian : endian;
  os : string;
}

let host_target () : target =
  { triple = "x86_64-unknown-linux"; cpu = "x86_64"; features = [];
    pointer_width = 8; endian = Little_endian; os = "linux" }

(** Parse a [triple] like ["wasm32-wasi"] or ["x86_64-pc-linux-gnu"].
    The architecture field decides pointer width (ADR-013: wasm32 uses a
    32-bit pointer width through this same [TargetSpec]). *)
let parse_triple (triple : string) : target =
  let parts =
    String.split_on_char '-' triple
  in
  let arch = match parts with [] -> "" | a :: _ -> a in
  let os =
    match List.rev parts with
    | [] -> "unknown"
    | last :: _ ->
        if String.length last > 3 && String.sub last 0 3 = "wasi" then "wasi"
        else last
  in
  let pointer_width =
    if String.length arch >= 3 && String.sub arch 0 3 = "arm" then 4
    else if String.starts_with ~prefix:"wasm32" arch then 4
    else if String.starts_with ~prefix:"wasm64" arch then 8
    else if String.starts_with ~prefix:"x86_64" arch then 8
    else if String.starts_with ~prefix:"aarch64" arch then 8
    else if String.starts_with ~prefix:"thumb" arch then 4
    else 8
  in
  { triple; cpu = arch; features = []; pointer_width;
    endian = Little_endian; os }

(** {1 Value and heap-object layout (sections 5.8.1-5.8.2)} *)

let xvalue_size = 16
let xvalue_tag_offset = 0
let xvalue_payload_offset = 8

let header_size = 32
let header_rc_offset = 0
let header_flags_offset = 4
let header_kind_offset = 8
let header_len_offset = 12
let header_drop_offset = 16
let header_reserved_offset = 24

type heap_kind =
  | Kind_string | Kind_list | Kind_struct | Kind_closure | Kind_adt
  | Kind_effect | Kind_task | Kind_channel

let string_of_heap_kind = function
  | Kind_string -> "string"
  | Kind_list -> "list"
  | Kind_struct -> "struct"
  | Kind_closure -> "closure"
  | Kind_adt -> "adt"
  | Kind_effect -> "effect"
  | Kind_task -> "task"
  | Kind_channel -> "channel"

let kind_code = function
  | Kind_string -> 1 | Kind_list -> 2 | Kind_struct -> 3 | Kind_closure -> 4
  | Kind_adt -> 5 | Kind_effect -> 6 | Kind_task -> 7 | Kind_channel -> 8

(** Header flags (section 5.8.2). *)
let flag_atomic = 1
let flag_cycle_candidate = 2
let flag_static = 4
let flag_pinned = 8

(** {1 Layout computation (section 5.8.8)} *)

type field_layout = { fname : string; foffset : int; fsize : int; falign : int }

type layout = {
  lsize : int;
  lalign : int;
  lfields : field_layout list;
}

let align_up (n : int) (a : int) : int =
  if a <= 1 then n else ((n + a - 1) / a) * a

(** Lay out [(name, size, align)] fields in order, C-style. *)
let compute_layout (fields : (string * int * int) list) : layout =
  let _, _, _, rev =
    List.fold_left
      (fun (offset, max_align, _, acc) (name, size, align) ->
        let aligned = align_up offset align in
        ( aligned + size,
          max max_align align,
          (),
          { fname = name; foffset = aligned; fsize = size; falign = align }
          :: acc ))
      (0, 1, (), []) fields
  in
  (* recompute size/align from the folded fields *)
  let fields' = List.rev rev in
  let max_align =
    List.fold_left (fun m f -> max m f.falign) 1 fields'
  in
  let size =
    List.fold_left (fun m f -> max m (f.foffset + f.fsize)) 0 fields'
  in
  { lsize = align_up size max_align; lalign = max_align; lfields = fields' }

let xvalue_layout : layout =
  compute_layout [ ("tag", 8, 8); ("payload", 8, 8) ]

let header_layout : layout =
  compute_layout
    [ ("rc", 4, 4); ("flags", 4, 4); ("kind", 4, 4); ("len", 4, 4);
      ("drop", 8, 8); ("reserved", 8, 8) ]

let list_layout (elem_size : int) (count : int) : layout =
  (* XrtHeader + cap + slots (section 5.8.2) *)
  compute_layout
    [ ("header", header_size, 8); ("cap", 8, 8);
      ("slots", elem_size * count, 8) ]

(** Consistency: the computed layouts must match the constants every
    backend was historically written against. *)
let check_layouts () : (unit, string) result =
  let check name layout expected_size =
    if layout.lsize = expected_size then Ok ()
    else
      Error
        (Printf.sprintf "%s size %d, expected %d" name layout.lsize
           expected_size)
  in
  match check "xvalue" xvalue_layout xvalue_size with
  | Error _ as e -> e
  | Ok () ->
      (match check "header" header_layout header_size with
       | Error _ as e -> e
       | Ok () -> Ok ())

(** {1 Runtime intrinsics (section 5.0 principle 8)} *)

type intrinsic =
  | Intr_alloc | Intr_retain | Intr_release | Intr_reuse
  | Intr_panic | Intr_profile_hook
  | Intr_string_concat | Intr_list_get | Intr_list_set

let string_of_intrinsic = function
  | Intr_alloc -> "xrt_alloc"
  | Intr_retain -> "xrt_retain"
  | Intr_release -> "xrt_release"
  | Intr_reuse -> "xrt_reuse"
  | Intr_panic -> "xrt_panic"
  | Intr_profile_hook -> "xrt_profile_hook"
  | Intr_string_concat -> "xrt_string_concat"
  | Intr_list_get -> "xrt_list_get"
  | Intr_list_set -> "xrt_list_set"

(** Runtime symbols every backend must reference by intrinsic, never by
    string matching (that was the old LIR's stringly-typed failure). *)
let runtime_symbols : string list =
  List.map string_of_intrinsic
    [ Intr_alloc; Intr_retain; Intr_release; Intr_reuse; Intr_panic;
      Intr_profile_hook; Intr_string_concat; Intr_list_get; Intr_list_set ]

(** {1 Generated constants: one source, many spellings} *)

let generate_c_header (t : target) : string =
  let fe =
    match t.endian with Little_endian -> "XRT_LITTLE_ENDIAN" | Big_endian -> "XRT_BIG_ENDIAN"
  in
  Printf.sprintf
    "/* generated by x-abi; do not edit. triple=%s pointer_width=%d */\n\
     #define XRT_%s 1\n\
     #define XVALUE_SIZE %d\n\
     #define XVALUE_TAG_OFFSET %d\n\
     #define XVALUE_PAYLOAD_OFFSET %d\n\
     #define XRT_HEADER_SIZE %d\n\
     #define XRT_HEADER_RC_OFFSET %d\n\
     #define XRT_HEADER_FLAGS_OFFSET %d\n\
     #define XRT_HEADER_KIND_OFFSET %d\n\
     #define XRT_HEADER_LEN_OFFSET %d\n\
     #define XRT_HEADER_DROP_OFFSET %d\n\
     #define XRT_FLAG_ATOMIC %d\n\
     #define XRT_FLAG_CYCLE_CANDIDATE %d\n\
     #define XRT_FLAG_STATIC %d\n\
     #define XRT_FLAG_PINNED %d\n\
     _Static_assert(XVALUE_SIZE == %d, \"xvalue layout\");\n\
     _Static_assert(XRT_HEADER_SIZE == %d, \"header layout\");\n"
    t.triple t.pointer_width fe xvalue_size xvalue_tag_offset
    xvalue_payload_offset header_size header_rc_offset header_flags_offset
    header_kind_offset header_len_offset header_drop_offset flag_atomic
    flag_cycle_candidate flag_static flag_pinned xvalue_size header_size

let generate_zig_constants (t : target) : string =
  Printf.sprintf
    "// generated by x-abi; do not edit. triple=%s pointer_width=%d\n\
     pub const xvalue_size = %d;\n\
     pub const xvalue_tag_offset = %d;\n\
     pub const xvalue_payload_offset = %d;\n\
     pub const header_size = %d;\n\
     pub const header_rc_offset = %d;\n\
     pub const flag_atomic = %d;\n\
     pub const flag_cycle_candidate = %d;\n\
     comptime { assert(xvalue_size == %d); assert(header_size == %d); }\n"
    t.triple t.pointer_width xvalue_size xvalue_tag_offset
    xvalue_payload_offset header_size header_rc_offset flag_atomic
    flag_cycle_candidate xvalue_size header_size

(** Layout hash recorded in [.xif] files; cross-version links are rejected
    when it differs (section 5.8.8). *)
let layout_hash (t : target) : string =
  X_base.content_hash
    (Printf.sprintf "%s/%d/%d/%d/%d" t.triple t.pointer_width xvalue_size
       header_size (match t.endian with Little_endian -> 0 | Big_endian -> 1))
