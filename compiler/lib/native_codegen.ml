(* Native x86-64 backend for stage0: XIR -> x86-64 machine code -> PE32+ (Windows).
   No C compiler, assembler, linker, libc or embedded C runtime is involved.
   The accepted subset is the scalar/string/control-flow subset of XIR; any
   instruction outside it is rejected with a typed error instead of being
   silently mistranslated. *)

open Xir

exception Native_error of string

let fail fmt = Printf.ksprintf (fun s -> raise (Native_error s)) fmt

(* ---------------------------------------------------------------- buffer *)

type buf = { mutable data : bytes; mutable len : int }

let buf_create cap = { data = Bytes.create (max 64 cap); len = 0 }

let buf_ensure b extra =
  let need = b.len + extra in
  if need > Bytes.length b.data then begin
    let cap = ref (Bytes.length b.data * 2) in
    while !cap < need do cap := !cap * 2 done;
    let nd = Bytes.create !cap in
    Bytes.blit b.data 0 nd 0 b.len;
    b.data <- nd
  end

let u8 b v =
  buf_ensure b 1;
  Bytes.set b.data b.len (Char.chr (v land 0xFF));
  b.len <- b.len + 1

let u16 b v = u8 b v; u8 b (v lsr 8)
let u32 b v = u16 b v; u16 b (v lsr 16)

let u64 b v =
  u32 b (Int64.to_int (Int64.logand v 0xFFFFFFFFL));
  u32 b (Int64.to_int (Int64.shift_right_logical v 32))

let raw b s =
  let n = String.length s in
  buf_ensure b n;
  Bytes.blit_string s 0 b.data b.len n;
  b.len <- b.len + n

let zeros b n = for _ = 1 to n do u8 b 0 done

let patch_u8 b off v = Bytes.set b.data off (Char.chr (v land 0xFF))
let patch_u16 b off v = patch_u8 b off v; patch_u8 b (off + 1) (v lsr 8)
let patch_u32 b off v = patch_u16 b off v; patch_u16 b (off + 2) (v lsr 16)

let patch_u64 b off v =
  patch_u32 b off (Int64.to_int (Int64.logand v 0xFFFFFFFFL));
  patch_u32 b (off + 4) (Int64.to_int (Int64.shift_right_logical v 32))

let align_up v a = ((v + a - 1) / a) * a
let buf_contents b = Bytes.sub b.data 0 b.len

(* ---------------------------------------------------------------- x86-64 encoder *)

(* Register numbers: 0 rax, 1 rcx, 2 rdx, 3 rbx, 4 rsp, 5 rbp, 6 rsi, 7 rdi,
   8..15 r8..r15. *)

let rex b ~w ~r ~x ~base =
  let v =
    0x40
    lor (if w then 8 else 0)
    lor (if r then 4 else 0)
    lor (if x then 2 else 0)
    lor (if base then 1 else 0)
  in
  u8 b v

let modrm b mod_ reg rm = u8 b ((mod_ lsl 6) lor ((reg land 7) lsl 3) lor (rm land 7))

(* [rbp + disp] memory operand with reg in the ModRM.reg field. *)
let rbp_mem b opcode reg disp =
  rex b ~w:true ~r:(reg >= 8) ~x:false ~base:false;
  u8 b opcode;
  if disp >= -128 && disp <= 127 then begin
    modrm b 1 reg 5;
    u8 b (disp land 0xFF)
  end else begin
    modrm b 2 reg 5;
    u32 b disp
  end

let mov_rbp_load b reg disp = rbp_mem b 0x8B reg disp
let mov_rbp_store b reg disp = rbp_mem b 0x89 reg disp
let lea_rbp b reg disp = rbp_mem b 0x8D reg disp

(* mov dst, src (64-bit). *)
let mov_rr b dst src =
  rex b ~w:true ~r:(src >= 8) ~x:false ~base:(dst >= 8);
  u8 b 0x89;
  modrm b 3 src dst

(* mov reg, imm64; returns the offset of the imm64 field. *)
let mov_imm64_at b reg v =
  rex b ~w:true ~r:false ~x:false ~base:(reg >= 8);
  u8 b (0xB8 + (reg land 7));
  let off = b.len in
  u64 b v;
  off

let mov_imm64 b reg v = ignore (mov_imm64_at b reg v)

(* op dst, src (64-bit r/m64,r64): 01 add, 29 sub, 21 and, 09 or, 31 xor,
   39 cmp, 85 test. *)
let alu_rr b opcode dst src =
  rex b ~w:true ~r:(src >= 8) ~x:false ~base:(dst >= 8);
  u8 b opcode;
  modrm b 3 src dst

let imul_rr b dst src =
  rex b ~w:true ~r:(dst >= 8) ~x:false ~base:(src >= 8);
  u8 b 0x0F;
  u8 b 0xAF;
  modrm b 3 dst src

(* REX.W F7 /digit: 2 not, 3 neg, 7 idiv. *)
let unary_f7 b digit reg =
  rex b ~w:true ~r:false ~x:false ~base:(reg >= 8);
  u8 b 0xF7;
  modrm b 3 digit reg

let idiv_r b reg = unary_f7 b 7 reg
let neg_r b reg = unary_f7 b 3 reg
let not_r b reg = unary_f7 b 2 reg

(* setcc al; movzx rax, al  (cc low nibble: 4 e, 5 ne, C l, E le, F g, D ge,
   A a, B ae, 2 b, 6 be, 0 o, 1 no, 9 p, 8 np). *)
let setcc_al b cc =
  u8 b 0x0F;
  u8 b (0x90 + cc);
  u8 b 0xC0;
  rex b ~w:true ~r:false ~x:false ~base:false;
  u8 b 0x0F;
  u8 b 0xB6;
  u8 b 0xC0

(* setcc cl (mod=3, rm=1). *)
let setcc_cl b cc =
  u8 b 0x0F;
  u8 b (0x90 + cc);
  u8 b 0xC1

let jcc_rel32 b cc =
  u8 b 0x0F;
  u8 b (0x80 + cc);
  let off = b.len in
  u32 b 0;
  off

let jmp_rel32 b =
  u8 b 0xE9;
  let off = b.len in
  u32 b 0;
  off

let call_rel32 b =
  u8 b 0xE8;
  let off = b.len in
  u32 b 0;
  off

(* call qword ptr [rip + disp32]; returns the offset of the disp32 field. *)
let call_rip b =
  u8 b 0xFF;
  u8 b 0x15;
  let off = b.len in
  u32 b 0;
  off

(* mov dst, [base] (mod=0; base must not be rbp/r13). *)
let mov_r_rm b dst base =
  rex b ~w:true ~r:(dst >= 8) ~x:false ~base:(base >= 8);
  u8 b 0x8B;
  modrm b 0 dst base

(* mov [base], src (mod=0; base must not be rbp/r13). *)
let mov_rm_r b base src =
  rex b ~w:true ~r:(src >= 8) ~x:false ~base:(base >= 8);
  u8 b 0x89;
  modrm b 0 src base

(* add reg, imm8 (sign-extended). *)
let add_r_imm8 b reg imm =
  rex b ~w:true ~r:false ~x:false ~base:(reg >= 8);
  u8 b 0x83;
  modrm b 3 0 reg;
  u8 b (imm land 0xFF)

let sub_rsp b amount =
  if amount <= 127 then begin
    u8 b 0x48; u8 b 0x83; u8 b 0xEC; u8 b (amount land 0xFF)
  end else begin
    u8 b 0x48; u8 b 0x81; u8 b 0xEC; u32 b amount
  end

let add_rsp b amount =
  if amount <= 127 then begin
    u8 b 0x48; u8 b 0x83; u8 b 0xC4; u8 b (amount land 0xFF)
  end else begin
    u8 b 0x48; u8 b 0x81; u8 b 0xC4; u32 b amount
  end

let ret b = u8 b 0xC3
let leave b = u8 b 0xC9
let xor_eax_eax b = u8 b 0x31; u8 b 0xC0
let cqo b = u8 b 0x48; u8 b 0x99
let shl_cl b reg = rex b ~w:true ~r:false ~x:false ~base:(reg >= 8); u8 b 0xD3; modrm b 3 4 reg
let sar_cl b reg = rex b ~w:true ~r:false ~x:false ~base:(reg >= 8); u8 b 0xD3; modrm b 3 7 reg

(* mov qword ptr [rsp + disp8], imm32 (sign-extended). *)
let mov_rsp_imm32 b disp v =
  u8 b 0x48; u8 b 0xC7; u8 b 0x44; u8 b 0x24; u8 b (disp land 0xFF); u32 b v

(* mov qword ptr [rsp + disp32], rax. *)
let mov_rsp_rax b disp =
  u8 b 0x48; u8 b 0x89; u8 b 0x84; u8 b 0x24; u32 b disp

(* SSE2 scalar double helpers. *)
let movq_xmm_rax b xmm =
  u8 b 0x66; u8 b 0x48; u8 b 0x0F; u8 b 0x6E; modrm b 3 xmm 0

let movq_rax_xmm b xmm =
  u8 b 0x66; u8 b 0x48; u8 b 0x0F; u8 b 0x7E; modrm b 3 xmm 0

let sse_rr b prefix opcode dst src =
  u8 b prefix; u8 b 0x0F; u8 b opcode; modrm b 3 dst src

let ucomisd b a c = sse_rr b 0x66 0x2E a c


(* Additional encoder helpers for the dynamic native runtime. *)

let shift_imm b digit reg imm =
  rex b ~w:true ~r:false ~x:false ~base:(reg >= 8);
  u8 b 0xC1;
  modrm b 3 digit reg;
  u8 b (imm land 0xFF)

let shl_imm b reg imm = shift_imm b 4 reg imm
let shr_imm b reg imm = shift_imm b 5 reg imm
let sar_imm b reg imm = shift_imm b 7 reg imm

let test_rr b a c = alu_rr b 0x85 a c
let cmp_rr b a c = alu_rr b 0x39 a c

let and_imm8 b reg imm =
  rex b ~w:true ~r:false ~x:false ~base:(reg >= 8);
  u8 b 0x83;
  modrm b 3 4 reg;
  u8 b (imm land 0xFF)

(* Generic [base + disp] load/store with opcode and full modrm support
   (SIB for rsp/r12, disp32 for large offsets). *)
let mem_modrm_gen b ~reg ~base ~disp =
  let b3 = base land 7 in
  let need_sib = b3 = 4 in
  if disp = 0 && b3 <> 5 then begin
    modrm b 0 reg base;
    if need_sib then u8 b 0x24
  end else if disp >= -128 && disp <= 127 then begin
    modrm b 1 reg base;
    if need_sib then u8 b 0x24;
    u8 b (disp land 0xFF)
  end else begin
    modrm b 2 reg base;
    if need_sib then u8 b 0x24;
    u32 b disp
  end

let mov_r_rm_disp b dst base disp =
  rex b ~w:true ~r:(dst >= 8) ~x:false ~base:(base >= 8);
  u8 b 0x8B;
  mem_modrm_gen b ~reg:dst ~base ~disp

let mov_rm_r_disp b base disp src =
  rex b ~w:true ~r:(src >= 8) ~x:false ~base:(base >= 8);
  u8 b 0x89;
  mem_modrm_gen b ~reg:src ~base ~disp

let mov_rsp_reg b disp reg =
  rex b ~w:true ~r:(reg >= 8) ~x:false ~base:false;
  u8 b 0x89;
  mem_modrm_gen b ~reg ~base:4 ~disp

let mov_r_rsp b disp reg =
  rex b ~w:true ~r:(reg >= 8) ~x:false ~base:false;
  u8 b 0x8B;
  mem_modrm_gen b ~reg ~base:4 ~disp

let call_reg b reg =
  if reg >= 8 then u8 b 0x41;
  u8 b 0xFF;
  modrm b 3 2 reg

let div_r b reg = unary_f7 b 6 reg
let xor_edx_edx b = u8 b 0x31; u8 b 0xD2
let movzx_eax_byte_base b base =
  rex b ~w:false ~r:false ~x:false ~base:(base >= 8);
  u8 b 0x0F; u8 b 0xB6;
  modrm b 0 0 base
let mov_eax_dword_base b base =
  rex b ~w:false ~r:false ~x:false ~base:(base >= 8);
  u8 b 0x8B;
  modrm b 0 0 base
let store_byte_dl_base b base =
  u8 b 0x88;
  modrm b 0 2 base
let store_dword_edx_base b base =
  u8 b 0x89;
  modrm b 0 2 base
let mov_r32_r32 b dst src =
  if dst >= 8 || src >= 8 then
    rex b ~w:false ~r:(src >= 8) ~x:false ~base:(dst >= 8);
  u8 b 0x89;
  modrm b 3 src dst

let mov_r_imm32 b reg v =
  if reg >= 8 then u8 b 0x41;
  u8 b (0xB8 + (reg land 7));
  u32 b v

(* lea reg, [base + disp] *)
let lea_disp b dst base disp =
  rex b ~w:true ~r:(dst >= 8) ~x:false ~base:(base >= 8);
  u8 b 0x8D;
  mem_modrm_gen b ~reg:dst ~base ~disp

(* labels/fixups helper for inline intrinsic branches *)
let new_label_id =
  let n = ref 0x40000000 in
  fun () -> let v = !n in incr n; v

let cvtsi2sd_rax b =
  u8 b 0xF2;
  rex b ~w:true ~r:false ~x:false ~base:false;
  u8 b 0x0F; u8 b 0x2A;
  modrm b 3 0 0

let cvttsd2si_rax b =
  u8 b 0xF2;
  rex b ~w:true ~r:false ~x:false ~base:false;
  u8 b 0x0F; u8 b 0x2C;
  modrm b 3 0 0

(* ---------------------------------------------------------------- runtime program *)

type target = TWin64 | TLinux64

let host_target =
  if Sys.win32 then TWin64 else TLinux64

let runtime_program_cache : (target, program) Hashtbl.t = Hashtbl.create 2

let string_has_suffix s suffix =
  let ls = String.length s and lf = String.length suffix in
  ls >= lf && String.sub s (ls - lf) lf = suffix

(* Platform-specific runtime functions carry a `_win` or `_linux` suffix.
   Drop the other platform's definitions and strip the target suffix so
   target-neutral calls resolve without dead-platform Win32 imports. *)
let specialize_runtime_target (target : target) (prog : program) : program =
  let keep_suffix, drop_suffix =
    match target with
    | TWin64 -> ("_win", "_linux")
    | TLinux64 -> ("_linux", "_win")
  in
  let functions =
    List.filter_map
      (fun f ->
        if string_has_suffix f.xname drop_suffix then None
        else if string_has_suffix f.xname keep_suffix then
          let name =
            String.sub f.xname 0 (String.length f.xname - String.length keep_suffix)
          in
          Some { f with xname = name }
        else Some f)
      prog.functions
  in
  { prog with functions }

let load_runtime_program (target : target) : program =
  match Hashtbl.find_opt runtime_program_cache target with
  | Some p -> p
  | None ->
      let ast = Parser.parse_program Native_runtime_source.source in
      let xir = Lower.lower_program ~require_main:false ast in
      let xir = specialize_runtime_target target xir in
      Hashtbl.add runtime_program_cache target xir;
      xir

type fstate = {
  b : buf;
  fname : string;
  labels : (int, int) Hashtbl.t;
  mutable fixups : (int * int) list;
  mutable calls : (int * string) list;
  mutable exts : (int * string) list;
  mutable strs : (int * string) list;
  mutable globs : (int * int) list;
  mutable symtags : (int * string) list;
  mutable dataaddrs : (int * int) list;
  mutable datatags : (int * int) list;
  kinds : scalar_kind array;
  strtab : (string, int) Hashtbl.t;
  globtab : (string, int) Hashtbl.t;
  target : target;
  scratch_base : int;
}

let slot_disp i = -8 * (i + 1)
let load_slot st reg i = mov_rbp_load st.b reg (slot_disp i)
let store_slot st reg i = mov_rbp_store st.b reg (slot_disp i)

let bind_label st l = Hashtbl.replace st.labels l st.b.len
let jcc_fix st cc l =
  let off = jcc_rel32 st.b cc in
  st.fixups <- (off, l) :: st.fixups
let jmp_fix st l =
  let off = jmp_rel32 st.b in
  st.fixups <- (off, l) :: st.fixups

let emit_imm64_tagged st reg v =
  rex st.b ~w:true ~r:false ~x:false ~base:(reg >= 8);
  u8 st.b (0xB8 + (reg land 7));
  let off = st.b.len in
  u64 st.b v;
  off

let emit_imm64_placeholder st reg =
  rex st.b ~w:true ~r:false ~x:false ~base:(reg >= 8);
  u8 st.b (0xB8 + (reg land 7));
  let off = st.b.len in
  u64 st.b 0L;
  off

let tag_int_bits = 0xFFF9000000000000L
let tag_ptr_bits = 0xFFF8000000000000L
let tag_char_bits = 0xFFFA000000000000L
let tag_bool_bits = 0xFFFB000000000000L
let tag_unit_bits = 0xFFFC000000000000L
let tag_none_bits = 0xFFFD000000000000L
let payload_mask = 0x0000FFFFFFFFFFFFL

(* Align-down to remove the tag from an XVal integer. *)
let untag_int b reg = shl_imm b reg 16; sar_imm b reg 16

(* Truncate a raw 64-bit integer to 48 bits and add the integer tag. *)
let box_int b reg =
  shl_imm b reg 16;
  shr_imm b reg 16;
  if reg = 1 then begin
    mov_imm64 b 2 tag_int_bits;
    alu_rr b 0x09 reg 2
  end else begin
    mov_imm64 b 1 tag_int_bits;
    alu_rr b 0x09 reg 1
  end

let setcc_bool_rax b cc =
  setcc_al b cc;
  mov_imm64 b 1 tag_bool_bits;
  alu_rr b 0x09 0 1

let mask_payload_rax b =
  mov_imm64 b 1 payload_mask;
  alu_rr b 0x21 0 1

(* A double whose top 16 bits are >= 0xFFF8 (negative quiet NaNs produced by
   0.0/0.0, sqrt(-1), ...) would alias the NaN-boxing tag range.  Canonicalize
   such bit patterns to positive NaN 0x7FF8_000000000000, like the C runtime. *)
let emit_canon_nan_rax st =
  let b = st.b in
  let l_ok = new_label_id () in
  mov_imm64 b 10 0xFFF8000000000000L;
  cmp_rr b 0 10;
  jcc_fix st 0x2 l_ok;
  mov_imm64 b 0 0x7FF8000000000000L;
  bind_label st l_ok

let emit_unit_slot st d =
  mov_imm64 st.b 0 tag_unit_bits;
  store_slot st 0 d

let kind_at st i =
  if i >= 0 && i < Array.length st.kinds then st.kinds.(i) else SKUnknown

let add_call st name =
  let off = call_rel32 st.b in
  st.calls <- (off, name) :: st.calls

let call_name st name =
  let off = call_rel32 st.b in
  st.calls <- (off, name) :: st.calls

(* Internal call: Win64-style (rcx,rdx,r8,r9, stack) or Linux internal
   4-register ABI (rdi,rsi,rdx,rcx, stack).  All arguments are XVal words. *)
let emit_call_direct st target name args =
  let b = st.b in
  let n = List.length args in
  let stack_args = max 0 (n - 4) in
  let stack_alloc = if stack_args > 0 then align_up (8 * stack_args) 16 else 0 in
  let total =
    match target with
    | TWin64 -> 32 + stack_alloc
    | TLinux64 -> stack_alloc
  in
  if total > 0 then sub_rsp b total;
  let regs, stack_base =
    match target with
    | TWin64 -> ([| 1; 2; 8; 9 |], 32)
    | TLinux64 -> ([| 7; 6; 2; 1 |], 0)
  in
  List.iteri
    (fun i slot ->
       if i < 4 then load_slot st regs.(i) slot
       else begin
         load_slot st 0 slot;
         mov_rsp_reg b (stack_base + 8 * (i - 4)) 0
       end)
    args;
  call_name st name;
  if total > 0 then add_rsp b total

let call_const_slot st scratch_const dst_slot value =
  mov_imm64 st.b 0 value;
  box_int st.b 0;
  store_slot st 0 dst_slot

let emit_const_string_slot st slot s =
  let off = Hashtbl.find st.strtab s in
  let imm_off = emit_imm64_placeholder st 0 in
  st.strs <- (imm_off, s) :: st.strs;
  store_slot st 0 slot

let emit_decode_i64_to_rax st slot =
  let b = st.b in
  load_slot st 0 slot;
  mov_rr b 2 0;
  shr_imm b 0 48;
  mov_imm64 b 1 65529L;
  cmp_rr b 0 1;
  let l_not_int = new_label_id () in
  jcc_fix st 0x5 l_not_int;
  mov_rr b 0 2;
  untag_int b 0;
  let l_done = new_label_id () in
  jmp_fix st l_done;
  bind_label st l_not_int;
  mov_imm64 b 1 65528L;
  cmp_rr b 0 1;
  let l_other = new_label_id () in
  jcc_fix st 0x5 l_other;
  mov_rr b 0 2;
  mask_payload_rax b;
  mov_r_rm_disp b 0 0 8;
  let l_done2 = new_label_id () in
  jmp_fix st l_done2;
  bind_label st l_other;
  mov_rr b 0 2;
  bind_label st l_done;
  bind_label st l_done2

let emit_check_int_slot st slot bad =
  let b = st.b in
  load_slot st 0 slot;
  mov_rr b 10 0;
  mov_rr b 11 10;
  shr_imm b 11 48;
  mov_imm64 b 9 65529L;
  cmp_rr b 11 9;
  let l_ok = new_label_id () in
  let l_ptr_done = new_label_id () in
  jcc_fix st 0x4 l_ok;
  mov_imm64 b 9 65528L;
  cmp_rr b 11 9;
  jcc_fix st 0x5 bad;
  mov_rr b 11 10;
  mov_imm64 b 9 payload_mask;
  alu_rr b 0x21 11 9;
  mov_r_rm_disp b 11 11 0;
  mov_imm64 b 9 255L;
  alu_rr b 0x21 11 9;
  mov_imm64 b 9 15L;
  cmp_rr b 11 9;
  jcc_fix st 0x4 l_ptr_done;
  jmp_fix st bad;
  bind_label st l_ptr_done;
  bind_label st l_ok

let emit_box_int64_rax st slot =
  let b = st.b in
  let l_need = new_label_id () in
  let l_done = new_label_id () in
  mov_rr b 10 0;
  shl_imm b 0 16;
  sar_imm b 0 16;
  cmp_rr b 0 10;
  jcc_fix st 0x5 l_need;
  mov_rr b 0 10;
  box_int b 0;
  store_slot st 0 slot;
  jmp_fix st l_done;
  bind_label st l_need;
  let ts = st.scratch_base + 0 and td = st.scratch_base + 1 in
  mov_rr b 1 10;
  shr_imm b 1 32;
  box_int b 1;
  store_slot st 1 ts;
  mov_rr b 0 10;
  mov_imm64 b 1 0xFFFFFFFFL;
  alu_rr b 0x21 0 1;
  box_int b 0;
  store_slot st 0 td;
  emit_call_direct st st.target "__xrt_i64_alloc" [ ts; td ];
  store_slot st 0 slot;
  bind_label st l_done

let closure_meta_table : (string, int * string) Hashtbl.t = Hashtbl.create 32

let scratch st k = st.scratch_base + k

let emit_set_bool_rax st cc =
  setcc_bool_rax st.b cc

let emit_runtime_binop st d op a b2 =
  let b = st.b in
  let code =
    match op with
    | "+" -> 1 | "-" -> 2 | "*" -> 3 | "/" -> 4 | "%" -> 5
    | "==" -> 6 | "!=" -> 7 | "<" -> 8 | "<=" -> 9 | ">" -> 10 | ">=" -> 11
    | "&" -> 12 | "|" -> 13 | "^" -> 14 | "<<" -> 15 | ">>" -> 16
    | "and" -> 17 | "or" -> 18 | "in" -> 19
    | _ -> fail "native backend: unknown binary operator %s" op
  in
  let tmp = scratch st 0 in
  mov_imm64 b 0 (Int64.of_int code);
  box_int b 0;
  store_slot st 0 tmp;
  emit_call_direct st st.target "__xrt_binop" [ tmp; a; b2 ];
  store_slot st 0 d

let emit_runtime_unop st d op a =
  let code = match op with "-" -> 1 | "~" -> 2 | "not" -> 3 | _ -> 0 in
  if code = 0 then fail "native backend: unsupported unary operator %s" op;
  let tmp = scratch st 0 in
  mov_imm64 st.b 0 (Int64.of_int code);
  box_int st.b 0;
  store_slot st 0 tmp;
  emit_call_direct st st.target "__xrt_unop" [ tmp; a ];
  store_slot st 0 d

let opcode_typetest = function
  | TTInteger -> (1, 0) | TTFloat -> (2, 0) | TTBoolean -> (3, 0)
  | TTCharacter -> (4, 0) | TTString -> (5, 0) | TTUnit -> (6, 0)
  | TTNone -> (7, 0) | TTList -> (8, 0) | TTMap -> (9, 0)
  | TTRecord id -> (10, id) | TTChoice id -> (11, id)
  | TTTuple -> (12, 0) | TTAny -> (13, 0)

(* ---------------------------------------------------------------- lowering *)

let emit_const_int st slot n =
  if n >= -140737488355328L && n <= 140737488355327L then begin
    mov_imm64 st.b 0 n;
    box_int st.b 0;
    store_slot st 0 slot
  end else begin
    let hi = Int64.to_int (Int64.shift_right_logical n 32) in
    let lo = Int64.to_int (Int64.logand n 0xFFFFFFFFL) in
    let ts = scratch st 0 in
    let td = scratch st 1 in
    mov_imm64 st.b 0 (Int64.of_int hi); box_int st.b 0; store_slot st 0 ts;
    mov_imm64 st.b 0 (Int64.of_int lo); box_int st.b 0; store_slot st 0 td;
    emit_call_direct st st.target "__xrt_i64_alloc" [ ts; td ];
    store_slot st 0 slot
  end

let emit_imm_tagged_from_slot st dst v =
  let off = emit_imm64_placeholder st 0 in
  st.symtags <- (off, v) :: st.symtags;
  store_slot st 0 dst

let emit_load_untag st reg slot =
  load_slot st reg slot;
  untag_int st.b reg

let emit_intrinsic st d name args =
  let b = st.b in
  let arg n = List.nth args n in
  let nargs = List.length args in
  let unit_result () = emit_unit_slot st d in
  let win_prefix = "__x_win_" in
  if String.length name > String.length win_prefix &&
     String.sub name 0 (String.length win_prefix) = win_prefix then begin
    let sym = String.sub name (String.length win_prefix) (String.length name - String.length win_prefix) in
    let stack_args = max 0 (nargs - 4) in
    let stack_alloc = if stack_args > 0 then align_up (8 * stack_args) 16 else 0 in
    let total = 32 + stack_alloc in
    sub_rsp b total;
    let regs = [| 1; 2; 8; 9 |] in
    List.iteri
      (fun i slot ->
         emit_load_untag st 0 slot;
         if i < 4 then mov_rr b regs.(i) 0
         else mov_rsp_reg b (32 + 8 * (i - 4)) 0)
      args;
    let off = call_rip b in
    st.exts <- (off, sym) :: st.exts;
    add_rsp b total;
    box_int b 0;
    store_slot st 0 d
  end else
  match name with
  | "__x_addr_of" ->
      load_slot st 0 (arg 0);
      mask_payload_rax b;
      box_int b 0;
      store_slot st 0 d
  | "__x_ptr_of" ->
      emit_load_untag st 0 (arg 0);
      mov_imm64 b 1 tag_ptr_bits;
      alu_rr b 0x09 0 1;
      store_slot st 0 d
  | "__x_tag" ->
      load_slot st 0 (arg 0);
      shr_imm b 0 48;
      box_int b 0;
      store_slot st 0 d
  | "__x_sqrt_raw" ->
      load_slot st 0 (arg 0);
      movq_xmm_rax b 0;
      sse_rr b 0xF2 0x51 0 0;
      movq_rax_xmm b 0;
      emit_canon_nan_rax st;
      store_slot st 0 d
  | "__x_float_abs" ->
      load_slot st 0 (arg 0);
      mov_imm64 b 1 0x7FFFFFFFFFFFFFFFL;
      alu_rr b 0x21 0 1;
      store_slot st 0 d
  | "__x_i64_to_float" ->
      emit_decode_i64_to_rax st (arg 0);
      cvtsi2sd_rax b;
      movq_rax_xmm b 0;
      store_slot st 0 d
  | "__x_hi32" ->
      load_slot st 0 (arg 0);
      shr_imm b 0 32;
      mov_imm64 b 1 0xFFFFFFFFL;
      alu_rr b 0x21 0 1;
      box_int b 0;
      store_slot st 0 d
  | "__x_lo32" ->
      load_slot st 0 (arg 0);
      mov_imm64 b 1 0xFFFFFFFFL;
      alu_rr b 0x21 0 1;
      box_int b 0;
      store_slot st 0 d
  | "__x_bits_to_float" ->
      emit_decode_i64_to_rax st (arg 0);
      emit_canon_nan_rax st;
      store_slot st 0 d
  | "__x_i64_neg" ->
      emit_decode_i64_to_rax st (arg 0);
      neg_r b 0;
      emit_box_int64_rax st d
  | "__x_i64_not" ->
      emit_decode_i64_to_rax st (arg 0);
      not_r b 0;
      emit_box_int64_rax st d
  | "__x_payload" ->
      load_slot st 0 (arg 0);
      mask_payload_rax b;
      box_int b 0;
      store_slot st 0 d
  | "__x_unbox_int" ->
      load_slot st 0 (arg 0);
      store_slot st 0 d
  | "__x_rt_none" ->
      mov_imm64 b 0 tag_none_bits;
      store_slot st 0 d
  | "__x_char_of_int" ->
      emit_load_untag st 0 (arg 0);
      mov_imm64 b 1 tag_char_bits;
      alu_rr b 0x09 0 1;
      store_slot st 0 d
  | "__x_alloc" ->
      emit_load_untag st 0 (arg 0);
      mov_rr b 1 0;
      call_name st "__x_native_alloc";
      box_int b 0;
      store_slot st 0 d
  | "__x_load_s64" ->
      emit_load_untag st 0 (arg 0);
      emit_load_untag st 1 (arg 1);
      alu_rr b 0x01 0 1;
      mov_r_rm_disp b 0 0 0;
      box_int b 0;
      store_slot st 0 d
  | "__x_store_s64" ->
      emit_load_untag st 0 (arg 0);
      emit_load_untag st 1 (arg 1);
      alu_rr b 0x01 0 1;
      emit_load_untag st 2 (arg 2);
      mov_rm_r_disp b 0 0 2;
      unit_result ()
  | "__x_load_u64v" ->
      emit_load_untag st 0 (arg 0);
      emit_load_untag st 1 (arg 1);
      alu_rr b 0x01 0 1;
      mov_r_rm_disp b 0 0 0;
      store_slot st 0 d
  | "__x_store_u64v" ->
      emit_load_untag st 0 (arg 0);
      emit_load_untag st 1 (arg 1);
      alu_rr b 0x01 0 1;
      load_slot st 2 (arg 2);
      mov_rm_r_disp b 0 0 2;
      unit_result ()
  | "__x_load_u8" ->
      emit_load_untag st 0 (arg 0);
      emit_load_untag st 1 (arg 1);
      alu_rr b 0x01 0 1;
      movzx_eax_byte_base b 0;
      box_int b 0;
      store_slot st 0 d
  | "__x_store_u8" ->
      emit_load_untag st 0 (arg 0);
      emit_load_untag st 1 (arg 1);
      alu_rr b 0x01 0 1;
      emit_load_untag st 2 (arg 2);
      store_byte_dl_base b 0;
      unit_result ()
  | "__x_load_u32" ->
      emit_load_untag st 0 (arg 0);
      emit_load_untag st 1 (arg 1);
      alu_rr b 0x01 0 1;
      mov_eax_dword_base b 0;
      box_int b 0;
      store_slot st 0 d
  | "__x_store_u32" ->
      emit_load_untag st 0 (arg 0);
      emit_load_untag st 1 (arg 1);
      alu_rr b 0x01 0 1;
      emit_load_untag st 2 (arg 2);
      store_dword_edx_base b 0;
      unit_result ()
  | "__x_write_stdout" ->
      load_slot st 0 (arg 0);
      mask_payload_rax b;
      mov_rr b 1 0;
      add_r_imm8 b 1 16;
      mov_r_rm_disp b 2 0 8;
      load_slot st 8 (arg 1);
      and_imm8 b 8 1;
      call_name st "__x_native_write";
      unit_result ()
  | "__x_write_stderr" ->
      load_slot st 0 (arg 0);
      mask_payload_rax b;
      mov_rr b 1 0;
      add_r_imm8 b 1 16;
      mov_r_rm_disp b 2 0 8;
      mov_imm64 b 8 2L;
      call_name st "__x_native_write";
      unit_result ()
  | "__x_exit" ->
      emit_load_untag st 0 (arg 0);
      mov_rr b 1 0;
      call_name st "__x_native_exit";
      unit_result ()
  | "__x_ctx_switch" ->
      emit_load_untag st 0 (arg 0);
      mov_rr b 1 0;
      emit_load_untag st 2 (arg 1);
      call_name st "__x_native_ctx_switch";
      unit_result ()
  | "__x_trampoline_addr" ->
      let off = emit_imm64_placeholder st 0 in
      st.symtags <- (off, "__x_native_task_trampoline") :: st.symtags;
      store_slot st 0 d
  | "__x_invoke_closure_raw" ->
      emit_load_untag st 0 (arg 0);
      mov_rr b 11 0;
      load_slot st 0 (arg 1);
      mask_payload_rax b;
      mov_rr b 1 0;
      emit_load_untag st 2 (arg 2);
      call_reg b 11;
      store_slot st 0 d
  | "__x_state_addr" ->
      emit_load_untag st 1 (arg 0);
      shl_imm b 1 3;
      let off = emit_imm64_placeholder st 0 in
      st.dataaddrs <- (off, 0) :: st.dataaddrs;
      alu_rr b 0x01 0 1;
      box_int b 0;
      store_slot st 0 d
  | "__x_bits_eq" ->
      load_slot st 0 (arg 0);
      load_slot st 1 (arg 1);
      cmp_rr b 0 1;
      setcc_bool_rax b 0x4;
      store_slot st 0 d
  | "__x_i64_cmp" ->
      emit_decode_i64_to_rax st (arg 0);
      mov_rr b 8 0;
      emit_decode_i64_to_rax st (arg 1);
      cmp_rr b 8 0;
      let l_eq = new_label_id () in
      let l_lt = new_label_id () in
      let l_store = new_label_id () in
      jcc_fix st 0x4 l_eq;
      jcc_fix st 0xC l_lt;
      mov_imm64 b 0 1L;
      jmp_fix st l_store;
      bind_label st l_lt;
      mov_imm64 b 0 0xFFFFFFFFFFFFFFFFL;
      jmp_fix st l_store;
      bind_label st l_eq;
      mov_imm64 b 0 0L;
      bind_label st l_store;
      box_int b 0;
      store_slot st 0 d
  | "__x_ft_hi" | "__x_ft_lo" ->
      emit_decode_i64_to_rax st (arg 0);
      xor_edx_edx b;
      mov_imm64 b 1 100L;
      div_r b 1;
      mov_imm64 b 1 116444736000000000L;
      alu_rr b 0x01 0 1;
      if name = "__x_ft_hi" then shr_imm b 0 32
      else begin mov_imm64 b 1 0xFFFFFFFFL; alu_rr b 0x21 0 1 end;
      box_int b 0;
      store_slot st 0 d
  | "__x_ft_to_ns" ->
      emit_decode_i64_to_rax st (arg 0);
      mov_imm64 b 1 116444736000000000L;
      alu_rr b 0x29 0 1;
      mov_imm64 b 1 100L;
      imul_rr b 0 1;
      sub_rsp b 16;
      mov_rsp_reg b 0 0;
      mov_imm64 b 1 16L;
      call_name st "__x_native_alloc";
      mov_imm64 b 1 15L;
      mov_rm_r_disp b 0 0 1;
      mov_r_rsp b 0 8;
      add_rsp b 16;
      mov_rm_r_disp b 0 8 8;
      mov_imm64 b 1 tag_ptr_bits;
      alu_rr b 0x09 0 1;
      store_slot st 0 d
  | "__x_linux_syscall" ->
      (match st.target with
       | TWin64 ->
           fail "native backend: __x_linux_syscall is not supported on Windows"
       | TLinux64 ->
           if nargs <> 7 then
             fail "native backend: __x_linux_syscall expects 7 arguments (nr, a1..a6)";
           let regs = [| 0; 7; 6; 2; 10; 8; 9 |] in
           List.iteri
             (fun i slot -> emit_load_untag st regs.(i) slot)
             args;
           u8 b 0x0F;
           u8 b 0x05;
           emit_box_int64_rax st d)
  | _ ->
      fail "native backend: unsupported intrinsic %s" name

let emit_int_binop_fast st d op a b2 =
  let b = st.b in
  let fallback = new_label_id () in
  let done_l = new_label_id () in
  emit_check_int_slot st a fallback;
  emit_check_int_slot st b2 fallback;
  emit_decode_i64_to_rax st a;
  mov_rr b 10 0;
  emit_decode_i64_to_rax st b2;
  mov_rr b 1 0;
  mov_rr b 10 0; (* b2 in r10 *)
  emit_decode_i64_to_rax st a; (* a in rax *)
  mov_rr b 1 10;
  let is_cmp = List.mem op ["=="; "!="; "<"; "<="; ">"; ">="] in
  if is_cmp then begin
    cmp_rr b 0 1;
    let cc = match op with
      | "==" -> 0x4 | "!=" -> 0x5 | "<" -> 0xC | "<=" -> 0xE | ">" -> 0xF | _ -> 0xD
    in
    setcc_bool_rax b cc;
    store_slot st 0 d
  end else begin
    (match op with
     | "+" -> alu_rr b 0x01 0 1
     | "-" -> alu_rr b 0x29 0 1
     | "*" -> imul_rr b 0 1
     | "&" -> alu_rr b 0x21 0 1
     | "|" -> alu_rr b 0x09 0 1
     | "^" -> alu_rr b 0x31 0 1
     | "<<" -> shl_cl b 0
     | ">>" -> sar_cl b 0
     | "/" | "%" ->
         (* x86 idiv traps on divide-by-zero and on INT64_MIN / -1; follow the
            language semantics instead: panic on zero, wrap/zero on -1. *)
         let l_zero = new_label_id () in
         let l_normal = new_label_id () in
         let l_done = new_label_id () in
         test_rr b 1 1;
         jcc_fix st 0x4 l_zero;
         mov_imm64 b 10 (-1L);
         cmp_rr b 1 10;
         jcc_fix st 0x5 l_normal;
         if op = "/" then neg_r b 0 else xor_eax_eax b;
         jmp_fix st l_done;
         bind_label st l_normal;
         cqo b;
         idiv_r b 1;
         if op = "%" then mov_rr b 0 2;
         jmp_fix st l_done;
         bind_label st l_zero;
         call_name st "__xrt_div_zero";
         bind_label st l_done
     | _ -> fail "native backend: unsupported integer operator %s" op);
    emit_box_int64_rax st d
  end;
  jmp_fix st done_l;
  bind_label st fallback;
  emit_runtime_binop st d op a b2;
  bind_label st done_l

let emit_float_binop st d op a b2 =
  let b = st.b in
  load_slot st 0 a; movq_xmm_rax b 0;
  load_slot st 0 b2; movq_xmm_rax b 1;
  let is_cmp = List.mem op [ "=="; "!="; "<"; "<="; ">"; ">=" ] in
  if is_cmp then begin
    (match op with
     | "==" ->
         ucomisd b 0 1;
         setcc_al b 0x4; setcc_cl b 0xB; u8 b 0x20; u8 b 0xC8;
         rex b ~w:true ~r:false ~x:false ~base:false; u8 b 0x0F; u8 b 0xB6; u8 b 0xC0
     | "!=" ->
         ucomisd b 0 1;
         setcc_al b 0x5; setcc_cl b 0xA; u8 b 0x08; u8 b 0xC8;
         rex b ~w:true ~r:false ~x:false ~base:false; u8 b 0x0F; u8 b 0xB6; u8 b 0xC0
     | "<" ->
         ucomisd b 0 1;
         setcc_al b 0x2; setcc_cl b 0xB; u8 b 0x20; u8 b 0xC8;
         rex b ~w:true ~r:false ~x:false ~base:false; u8 b 0x0F; u8 b 0xB6; u8 b 0xC0
     | "<=" ->
         ucomisd b 0 1;
         setcc_al b 0x6; setcc_cl b 0xB; u8 b 0x20; u8 b 0xC8;
         rex b ~w:true ~r:false ~x:false ~base:false; u8 b 0x0F; u8 b 0xB6; u8 b 0xC0
     | ">" ->
         ucomisd b 0 1;
         setcc_al b 0x7; setcc_cl b 0xB; u8 b 0x20; u8 b 0xC8;
         rex b ~w:true ~r:false ~x:false ~base:false; u8 b 0x0F; u8 b 0xB6; u8 b 0xC0
     | ">=" ->
         ucomisd b 0 1;
         setcc_al b 0x3; setcc_cl b 0xB; u8 b 0x20; u8 b 0xC8;
         rex b ~w:true ~r:false ~x:false ~base:false; u8 b 0x0F; u8 b 0xB6; u8 b 0xC0
     | _ -> assert false);
    mov_imm64 b 1 tag_bool_bits;
    alu_rr b 0x09 0 1;
    store_slot st 0 d
  end else begin
    let opc = match op with "+" -> 0x58 | "-" -> 0x5C | "*" -> 0x59 | "/" -> 0x5E | _ -> fail "native backend: unsupported float operator %s" op in
    sse_rr b 0xF2 opc 0 1;
    movq_rax_xmm b 0;
    emit_canon_nan_rax st;
    store_slot st 0 d
  end

let resolve_member_index st name =
  fail "native backend: unresolved member %s in %s" name st.fname

let records_fields_global : (string, int) Hashtbl.t ref = ref (Hashtbl.create 1)
let records_field_candidates : (string, (int * int) list) Hashtbl.t ref = ref (Hashtbl.create 1)
let choice_field_table : ((int * int), string list) Hashtbl.t ref = ref (Hashtbl.create 1)
let unique_field_index name =
  Hashtbl.find_opt !records_fields_global name
let field_candidates name =
  match Hashtbl.find_opt !records_field_candidates name with
  | Some xs -> xs
  | None -> []

let load_runtime_data_base st reg =
  let off = emit_imm64_placeholder st reg in
  st.dataaddrs <- (off, 0) :: st.dataaddrs

(* Resolve a record member name to a boxed field index in scratch slot [ti].
   Returns false when the name is not a field of any record in the program
   (e.g. dead code in an imported stdlib module); callers then emit a runtime
   diagnostic instead of failing compilation. *)
let emit_record_field_index st o name ti =
  let b = st.b in
  match unique_field_index name with
  | Some i ->
      mov_imm64 b 0 (Int64.of_int i); box_int b 0; store_slot st 0 ti
  | None ->
      (match field_candidates name with
       | [] -> ()
       | (rid0, idx0) :: rest ->
           load_slot st 0 o;
           mask_payload_rax b;
           mov_r_rm_disp b 0 0 0;
           shr_imm b 0 8;
           mov_imm64 b 1 0xFFFFL;
           alu_rr b 0x21 0 1;
           let l_done = new_label_id () in
           List.iter
             (fun (rid, idx) ->
                let l_next = new_label_id () in
                mov_imm64 b 1 (Int64.of_int rid);
                cmp_rr b 0 1;
                jcc_fix st 0x5 l_next;
                mov_imm64 b 0 (Int64.of_int idx);
                jmp_fix st l_done;
                bind_label st l_next)
             ((rid0, idx0) :: rest);
           mov_imm64 b 0 (Int64.of_int idx0);
           bind_label st l_done;
           box_int b 0;
           store_slot st 0 ti)

(* Resolve a record or choice member name to a boxed field index in scratch
   slot [ti].  Returns false when the name is not a field of any record or
   choice in the program; callers then emit a runtime diagnostic instead of
   failing compilation. *)
let emit_resolve_field_index st o name ti =
  let b = st.b in
  let cands = field_candidates name in
  let uniq = unique_field_index name in
  let entries = ref [] in
  Hashtbl.iter
    (fun (cid, vid) fields ->
       let rec find i = function
         | [] -> None
         | f :: rest -> if f = name then Some i else find (i + 1) rest
       in
       match find 0 fields with
       | Some idx -> entries := ((cid * 256 + vid * 16777216), idx) :: !entries
       | None -> ())
    !choice_field_table;
  let entries = List.sort compare !entries in
  let has_choice = entries <> [] in
  let has_record = uniq <> None || cands <> [] in
  if not has_choice && not has_record then false
  else begin
    if has_choice then begin
      load_slot st 0 o;
      mask_payload_rax b;
      mov_r_rm_disp b 0 0 0;          (* rax = raw header word *)
      mov_rr b 10 0;
      mov_imm64 b 1 255L; alu_rr b 0x21 10 1;
      mov_imm64 b 1 5L; cmp_rr b 10 1;
      let l_record = new_label_id () in
      let l_after = new_label_id () in
      jcc_fix st 0x5 l_record;
      mov_imm64 b 1 0xFFFFFF00L; alu_rr b 0x21 0 1;
      let l_choice_done = new_label_id () in
      List.iter
        (fun (key, idx) ->
           let l_next = new_label_id () in
           mov_imm64 b 1 (Int64.of_int key);
           cmp_rr b 0 1;
           jcc_fix st 0x5 l_next;
           mov_imm64 b 0 (Int64.of_int idx);
           jmp_fix st l_choice_done;
           bind_label st l_next)
        entries;
      let s_name = scratch st 2 in
      emit_const_string_slot st s_name name;
      emit_call_direct st st.target "__xrt_member_get" [ o; s_name ];
      mov_imm64 b 0 0L;
      bind_label st l_choice_done;
      box_int b 0;
      store_slot st 0 ti;
      jmp_fix st l_after;
      bind_label st l_record;
      if has_record then emit_record_field_index st o name ti
      else begin
        let s_name2 = scratch st 2 in
        emit_const_string_slot st s_name2 name;
        emit_call_direct st st.target "__xrt_member_get" [ o; s_name2 ];
        mov_imm64 b 0 0L; box_int b 0; store_slot st 0 ti
      end;
      bind_label st l_after
    end else emit_record_field_index st o name ti;
    true
  end

let emit_jump_if_throw st label =
  let b = st.b in
  load_runtime_data_base st 0;
  mov_r_rm_disp b 0 0 0;
  test_rr b 0 0;
  let l_none = new_label_id () in
  jcc_fix st 0x4 l_none;
  mov_r_rm_disp b 1 0 88;
  test_rr b 1 1;
  jcc_fix st 0x5 label;
  bind_label st l_none

let emit_set_throw_inline st slot =
  let b = st.b in
  load_runtime_data_base st 0;
  mov_r_rm_disp b 2 0 0;
  test_rr b 2 2;
  let l_done = new_label_id () in
  jcc_fix st 0x4 l_done;
  mov_imm64 b 0 1L;
  mov_rm_r_disp b 2 88 0;
  load_slot st 0 slot;
  mov_rm_r_disp b 2 96 0;
  bind_label st l_done

let emit_clear_throw_inline st =
  let b = st.b in
  load_runtime_data_base st 0;
  mov_r_rm_disp b 2 0 0;
  test_rr b 2 2;
  let l_done = new_label_id () in
  jcc_fix st 0x4 l_done;
  mov_imm64 b 0 0L;
  mov_rm_r_disp b 2 88 0;
  mov_rm_r_disp b 2 96 0;
  bind_label st l_done

let emit_get_throw_inline st d =
  let b = st.b in
  load_runtime_data_base st 0;
  mov_r_rm_disp b 2 0 0;
  test_rr b 2 2;
  let l_zero = new_label_id () in
  let l_done = new_label_id () in
  jcc_fix st 0x4 l_zero;
  mov_r_rm_disp b 0 2 96;
  store_slot st 0 d;
  jmp_fix st l_done;
  bind_label st l_zero;
  mov_imm64 b 0 0L;
  store_slot st 0 d;
  bind_label st l_done

let runtime_builtin_target name =
  match name with
  | "print" -> Some "__xrt_b_print"
  | "write_string" -> Some "__xrt_b_write_string"
  | "length" | "strings.length" -> Some "__xrt_b_length"
  | "new_string_builder" | "StringBuilder" -> Some "__xrt_b_new_builder"
  | "abs" -> Some "__xrt_b_abs"
  | "exit_program" | "exit" -> Some "__xrt_b_exit"
  | "_runtime_fail" -> Some "__xrt_b_fail"
  | "clock_seconds" -> Some "__xrt_clock_seconds"
  | "format_fixed" -> Some "__xrt_format_fixed"
  | "sqrt" -> Some "__xrt_b_sqrt"
  | "parse_integer" -> Some "__xrt_b_parse_integer"
  | "argument_integer" -> Some "__xrt_br_argument_integer"
  | "argument_string" -> Some "__xrt_br_argument_string"
  | "read_stdin_all" -> Some "__xrt_br_read_stdin_all"
  | "strings.pad_left" -> Some "__xrt_b_pad_left"
  | "strings.join" -> Some "__xrt_b_join"
  | "_runtime_format_scientific" -> Some "__xrt_br_format_scientific"
  | "_runtime_parse_float" -> Some "__xrt_br_parse_float"
  | s when String.length s > 16 && String.sub s 0 16 = "_runtime_native_" ->
      Some ("__xrt_br_" ^ String.sub s 16 (String.length s - 16))
  | s when String.length s > 9 && String.sub s 0 9 = "_runtime_" ->
      Some ("__xrt_br_" ^ String.sub s 9 (String.length s - 9))
  | _ -> None


let emit_instr st (instr : instr) =
  let b = st.b in
  match instr with
  | Nop -> ()
  | Label l -> bind_label st l
  | ConstInt (d, n) -> emit_const_int st d n
  | ConstFloatBits (d, bits) -> mov_imm64 b 0 bits; store_slot st 0 d
  | ConstBool (d, v) -> mov_imm64 b 0 (if v then Int64.logor tag_bool_bits 1L else tag_bool_bits); store_slot st 0 d
  | ConstChar (d, c) -> mov_imm64 b 0 (Int64.logor tag_char_bits (Int64.of_int c)); store_slot st 0 d
  | ConstString (d, s) ->
      let imm_off = emit_imm64_placeholder st 0 in
      st.strs <- (imm_off, s) :: st.strs;
      store_slot st 0 d
  | ConstUnit d -> mov_imm64 b 0 tag_unit_bits; store_slot st 0 d
  | ConstNone d -> mov_imm64 b 0 tag_none_bits; store_slot st 0 d
  | Move (d, s) -> load_slot st 0 s; store_slot st 0 d
  | Unary (d, op, a) ->
      let ka = kind_at st a in
      let kd = kind_at st d in
      if op = "+" then begin load_slot st 0 a; store_slot st 0 d end
      else if op = "-" && ka = SKFloat && kd = SKFloat then begin
        load_slot st 0 a;
        mov_imm64 b 1 0x8000000000000000L;
        alu_rr b 0x31 0 1;
        emit_canon_nan_rax st;
        store_slot st 0 d
      end else if (op = "-" || op = "~") && ka = SKInt then begin
        emit_decode_i64_to_rax st a;
        if op = "-" then neg_r b 0 else not_r b 0;
        emit_box_int64_rax st d
      end else if op = "not" && ka = SKBool then begin
        load_slot st 0 a;
        mov_imm64 b 1 1L;
        alu_rr b 0x31 0 1;
        store_slot st 0 d
      end else if op = "-" && ka = SKInt then begin
        emit_runtime_unop st d op a
      end else emit_runtime_unop st d op a
  | Binary (d, op, a, b2) ->
      let ka = kind_at st a and kb = kind_at st b2 in
      if ka = SKFloat && kb = SKFloat && List.mem op ["+";"-";"*";"/";"==";"!=";"<";"<=";">";">="] then
        emit_float_binop st d op a b2
      else if ka = SKInt && kb = SKInt then
        emit_int_binop_fast st d op a b2
      else if ka = SKBool && kb = SKBool && (op = "and" || op = "or") then begin
        load_slot st 0 a; load_slot st 1 b2;
        if op = "and" then alu_rr b 0x21 0 1 else alu_rr b 0x09 0 1;
        store_slot st 0 d
      end else
        emit_runtime_binop st d op a b2
  | MakeRange (d, a, b2, inc) ->
      let ts = scratch st 0 and tt = scratch st 1 and ti = scratch st 2 in
      mov_imm64 b 0 (if inc then 1L else 0L); box_int b 0; store_slot st 0 ti;
      emit_call_direct st st.target "__xrt_range_new" [ a; b2; ti ];
      store_slot st 0 d
  | IsType (d, s, tt) ->
      let code, tid = opcode_typetest tt in
      let tc = scratch st 0 and ti = scratch st 1 in
      mov_imm64 b 0 (Int64.of_int code); box_int b 0; store_slot st 0 tc;
      mov_imm64 b 0 (Int64.of_int tid); box_int b 0; store_slot st 0 ti;
      emit_call_direct st st.target "__xrt_is_type" [ s; tc; ti ];
      store_slot st 0 d
  | AsType (d, s, tt) ->
      let ka = kind_at st s and kd = kind_at st d in
      (match tt, ka, kd with
       | TTFloat, SKFloat, SKFloat -> load_slot st 0 s; store_slot st 0 d
       | TTFloat, SKInt, SKFloat ->
           emit_decode_i64_to_rax st s;
           cvtsi2sd_rax b;
           movq_rax_xmm b 0;
           store_slot st 0 d
       | TTInteger, SKInt, SKInt -> load_slot st 0 s; store_slot st 0 d
       | TTInteger, SKFloat, SKInt ->
           load_slot st 0 s; movq_xmm_rax b 0; cvttsd2si_rax b; emit_box_int64_rax st d
       | TTAny, _, _ -> load_slot st 0 s; store_slot st 0 d
       | _ ->
           let code, _ = opcode_typetest tt in
           let tc = scratch st 0 in
           mov_imm64 b 0 (Int64.of_int code); box_int b 0; store_slot st 0 tc;
           emit_call_direct st st.target "__xrt_as_type" [ s; tc ];
           store_slot st 0 d)
  | ToStringValue (d, s) ->
      emit_call_direct st st.target "__xrt_to_string" [ s ];
      store_slot st 0 d
  | ConcatString (d, a, b2) ->
      emit_call_direct st st.target "__xrt_concat_string" [ a; b2 ];
      store_slot st 0 d
  | MakeList (d, xs) ->
      let tz = scratch st 0 in
      mov_imm64 b 0 0L; box_int b 0; store_slot st 0 tz;
      emit_call_direct st st.target "__xrt_list_new" [ tz ];
      store_slot st 0 d;
      List.iter
        (fun x ->
           emit_call_direct st st.target "__xrt_list_push" [ d; x ])
        xs
  | MakeMap (d, pairs) ->
      emit_call_direct st st.target "__xrt_map_new" [];
      store_slot st 0 d;
      List.iter
        (fun (k, v) ->
           emit_call_direct st st.target "__xrt_map_set" [ d; k; v ])
        pairs
  | MakeTuple (d, xs) ->
      let tn = scratch st 0 in
      mov_imm64 b 0 (Int64.of_int (List.length xs)); box_int b 0; store_slot st 0 tn;
      emit_call_direct st st.target "__xrt_tuple_new" [ tn ];
      store_slot st 0 d;
      List.iteri
        (fun i x ->
           let ti = scratch st 0 in
           mov_imm64 b 0 (Int64.of_int i); box_int b 0; store_slot st 0 ti;
           emit_call_direct st st.target "__xrt_tuple_set" [ d; ti; x ])
        xs
  | IndexGet (d, o, i) | TypedIndexGet (d, o, i) ->
      emit_call_direct st st.target "__xrt_index_get" [ o; i ];
      store_slot st 0 d
  | IndexSet (o, i, v) | TypedIndexSet (o, i, v) ->
      emit_call_direct st st.target "__xrt_index_set" [ o; i; v ]
  | TypedStringGet (d, o, i) ->
      emit_call_direct st st.target "__xrt_string_get" [ o; i ];
      store_slot st 0 d
  | TypedListLength (d, o) ->
      emit_call_direct st st.target "__xrt_length" [ o ];
      store_slot st 0 d
  | TypedBuilderClear (d, o) ->
      emit_call_direct st st.target "__xrt_b_builder_clear" [ o ];
      emit_unit_slot st d
  | TypedBuilderAppendChar (d, o, v) ->
      emit_call_direct st st.target "__xrt_b_typed_builder_append_char" [ o; v ];
      emit_unit_slot st d
  | TypedBuilderToString (d, o) ->
      emit_call_direct st st.target "__xrt_builder_to_string" [ o ];
      store_slot st 0 d
  | SliceGet (d, o, start_, stop) ->
      let ts = scratch st 0 and te = scratch st 1 and tf = scratch st 2 in
      (match start_ with
       | StartNone -> mov_imm64 b 0 (-1L); box_int b 0; store_slot st 0 ts
       | StartSlot x -> load_slot st 0 x; store_slot st 0 ts);
      (match stop with
       | StopNone -> mov_imm64 b 0 tag_unit_bits; store_slot st 0 te
       | StopUntil x -> load_slot st 0 x; store_slot st 0 te
       | StopThrough x -> load_slot st 0 x; store_slot st 0 te);
      let through = match stop with StopThrough _ -> 1L | _ -> 0L in
      mov_imm64 b 0 through; box_int b 0; store_slot st 0 tf;
      emit_call_direct st st.target "__xrt_slice_get" [ o; ts; te; tf ];
      store_slot st 0 d
  | FieldGet (d, o, i) | TypedFieldGet (d, o, _, _, i) | TupleGet (d, o, i) ->
      let ti = scratch st 0 in
      mov_imm64 b 0 (Int64.of_int i); box_int b 0; store_slot st 0 ti;
      emit_call_direct st st.target "__xrt_obj_get" [ o; ti ];
      store_slot st 0 d
  | MemberGet (d, o, name) ->
      let ti = scratch st 0 in
      if emit_resolve_field_index st o name ti then begin
        emit_call_direct st st.target "__xrt_obj_get" [ o; ti ];
        store_slot st 0 d
      end else begin
        let s_name = scratch st 0 in
        emit_const_string_slot st s_name name;
        emit_call_direct st st.target "__xrt_member_get" [ o; s_name ];
        store_slot st 0 d
      end
  | FieldSet (o, i, v) | TypedFieldSet (o, _, _, i, v) ->
      let ti = scratch st 0 in
      mov_imm64 b 0 (Int64.of_int i); box_int b 0; store_slot st 0 ti;
      emit_call_direct st st.target "__xrt_obj_set" [ o; ti; v ]
  | MemberSet (o, name, v) ->
      let ti = scratch st 0 in
      if emit_resolve_field_index st o name ti then
        emit_call_direct st st.target "__xrt_obj_set" [ o; ti; v ]
      else begin
        let s_name = scratch st 0 in
        emit_const_string_slot st s_name name;
        emit_call_direct st st.target "__xrt_member_set" [ o; s_name; v ]
      end
  | RecordNew (d, id, xs) ->
      let header = 4 + id * 256 in
      let th = scratch st 0 and tn = scratch st 1 in
      mov_imm64 b 0 (Int64.of_int header); box_int b 0; store_slot st 0 th;
      mov_imm64 b 0 (Int64.of_int (List.length xs)); box_int b 0; store_slot st 0 tn;
      emit_call_direct st st.target "__xrt_obj_new" [ th; tn ];
      store_slot st 0 d;
      List.iteri
        (fun i x ->
           let ti = scratch st 0 in
           mov_imm64 b 0 (Int64.of_int i); box_int b 0; store_slot st 0 ti;
           emit_call_direct st st.target "__xrt_obj_set" [ d; ti; x ])
        xs
  | ChoiceNew (d, id, var, xs) ->
      let header = 5 + id * 256 + var * 16777216 in
      let th = scratch st 0 and tn = scratch st 1 in
      if xs = [] then begin
        mov_imm64 b 0 (Int64.of_int header); box_int b 0; store_slot st 0 th;
        emit_call_direct st st.target "__xrt_choice_singleton" [ th ];
        store_slot st 0 d
      end else begin
        mov_imm64 b 0 (Int64.of_int header); box_int b 0; store_slot st 0 th;
        mov_imm64 b 0 (Int64.of_int (List.length xs)); box_int b 0; store_slot st 0 tn;
        emit_call_direct st st.target "__xrt_obj_new" [ th; tn ];
        store_slot st 0 d;
        List.iteri
          (fun i x ->
             let ti = scratch st 0 in
             mov_imm64 b 0 (Int64.of_int i); box_int b 0; store_slot st 0 ti;
             emit_call_direct st st.target "__xrt_obj_set" [ d; ti; x ])
          xs
      end
  | ChoiceTest (d, s, id, var) ->
      let tc = scratch st 0 and tv = scratch st 1 in
      mov_imm64 b 0 (Int64.of_int id); box_int b 0; store_slot st 0 tc;
      mov_imm64 b 0 (Int64.of_int var); box_int b 0; store_slot st 0 tv;
      emit_call_direct st st.target "__xrt_choice_test" [ s; tc; tv ];
      store_slot st 0 d
  | Call (d, name, args) ->
      emit_call_direct st st.target name args;
      store_slot st 0 d
  | CallClosure (d, fn, args) ->
      let arg_slots = List.map snd args in
      let nargs = List.length arg_slots in
      let arr = align_up (8 * nargs) 16 in
      if arr > 0 then sub_rsp b arr;
      List.iteri
        (fun i slot ->
           load_slot st 0 slot;
           mov_rsp_reg b (8 * i) 0)
        arg_slots;
      let s_argc = scratch st 0 and s_ptr = scratch st 1 and s_names = scratch st 2 in
      mov_imm64 b 0 (Int64.of_int nargs); box_int b 0; store_slot st 0 s_argc;
      mov_rr b 0 4 (* rsp raw address *);
      box_int b 0;
      store_slot st 0 s_ptr;
      let key =
        String.concat "" (List.map (fun (n, _) ->
          match n with None -> "\000" | Some s -> s ^ "\000") args)
      in
      emit_const_string_slot st s_names key;
      emit_call_direct st st.target "__xrt_call_closure_names"
        [ fn; s_argc; s_ptr; s_names ];
      store_slot st 0 d;
      if arr > 0 then add_rsp b arr
  | MakeClosure (d, target_name, caps) ->
      let s_code = scratch st 0 and s_np = scratch st 1 and s_nc = scratch st 2
      and s_names = scratch st 3 and s_idx = scratch st 4 in
      emit_imm_tagged_from_slot st s_code ("__x_native_wrap_" ^ target_name);
      (match Hashtbl.find_opt closure_meta_table target_name with
       | None -> fail "native backend: closure target %s has no metadata" target_name
       | Some (nparams, names_key) ->
           mov_imm64 b 0 (Int64.of_int nparams); box_int b 0; store_slot st 0 s_np;
           emit_const_string_slot st s_names names_key;
           mov_imm64 b 0 (Int64.of_int (List.length caps)); box_int b 0; store_slot st 0 s_nc;
           emit_call_direct st st.target "__xrt_closure_alloc" [ s_nc ];
           store_slot st 0 d;
           mov_imm64 b 0 0L; box_int b 0; store_slot st 0 s_idx;
           emit_call_direct st st.target "__xrt_obj_set" [ d; s_idx; s_code ];
           mov_imm64 b 0 1L; box_int b 0; store_slot st 0 s_idx;
           emit_call_direct st st.target "__xrt_obj_set" [ d; s_idx; s_names ];
           mov_imm64 b 0 2L; box_int b 0; store_slot st 0 s_idx;
           emit_call_direct st st.target "__xrt_obj_set" [ d; s_idx; s_np ];
           List.iteri
             (fun i cslot ->
                mov_imm64 b 0 (Int64.of_int (3 + i)); box_int b 0; store_slot st 0 s_idx;
                emit_call_direct st st.target "__xrt_obj_set" [ d; s_idx; cslot ])
             caps)
  | BoxNew (d, init) ->
      emit_call_direct st st.target "__xrt_box_new" [ init ]; store_slot st 0 d
  | BoxGet (d, box) ->
      emit_call_direct st st.target "__xrt_box_get" [ box ]; store_slot st 0 d
  | BoxSet (box, v) ->
      emit_call_direct st st.target "__xrt_box_set" [ box; v ]
  | ChannelNew d ->
      emit_call_direct st st.target "__xrt_channel_new" []; store_slot st 0 d
  | ChannelSend (ch, v) ->
      emit_call_direct st st.target "__xrt_channel_send" [ ch; v ]
  | ChannelReceive (d, ch) ->
      emit_call_direct st st.target "__xrt_channel_receive" [ ch ]; store_slot st 0 d
  | Builtin (d, name, args) ->
      if String.length name >= 4 && String.sub name 0 4 = "__x_" then
        emit_intrinsic st d name args
      else begin
        let target_name = runtime_builtin_target name in
        (match target_name with
         | Some fn ->
             if List.mem name ["exit_program"; "exit"; "_runtime_fail"] then begin
               emit_call_direct st st.target fn args;
               u8 b 0x0F; u8 b 0x0B
             end else begin
               emit_call_direct st st.target fn args;
               store_slot st 0 d
             end
         | None -> fail "native backend: unsupported builtin %s in function %s" name st.fname)
      end
  | InlineAsm _ -> fail "native backend: inline asm is not supported in function %s" st.fname
  | MethodCall (d, o, name, xs) ->
      let builtin_method =
        match name with
        | "length" -> Some "__xrt_length"
        | "to_string" -> Some "__xrt_to_string"
        | "push" -> Some "__xrt_list_push"
        | "pop" -> Some "__xrt_list_pop"
        | "clear" -> Some "__xrt_m_clear"
        | "contains" -> Some "__xrt_m_contains"
        | "append_char" -> Some "__xrt_b_typed_builder_append_char"
        | "append_string" -> Some "__xrt_b_builder_append_string"
        | "append" -> Some "__xrt_m_append"
        | "append_integer" -> Some "__xrt_m_append_integer"
        | "append_byte" -> Some "__xrt_m_append_byte"
        | "keys" -> Some "__xrt_m_keys"
        | "values" -> Some "__xrt_m_values"
        | "send" -> Some "__xrt_channel_send"
        | "receive" -> Some "__xrt_channel_receive"
        | "starts_with" -> Some "__xrt_m_starts_with"
        | "truncate" -> Some "__xrt_m_truncate"
        | "split" -> Some "__xrt_m_split"
        | _ -> None
      in
      (match builtin_method with
       | Some fn ->
           emit_call_direct st st.target fn (o :: xs);
           store_slot st 0 d
       | None ->
           (* Calling a function-typed record field: `rec.fn(args)`. *)
           let ti = scratch st 0 in
           let is_field =
             unique_field_index name <> None || field_candidates name <> []
           in
           if is_field && emit_resolve_field_index st o name ti then begin
             let fs = scratch st 1 in
             emit_call_direct st st.target "__xrt_obj_get" [ o; ti ];
             store_slot st 0 fs;
             let arg_slots = xs in
             let nargs = List.length arg_slots in
             let arr = align_up (8 * nargs) 16 in
             if arr > 0 then sub_rsp b arr;
             List.iteri
               (fun i slot ->
                  load_slot st 0 slot;
                  mov_rsp_reg b (8 * i) 0)
               arg_slots;
             let s_argc = scratch st 0 and s_ptr = scratch st 1
             and s_names = scratch st 2 in
             mov_imm64 b 0 (Int64.of_int nargs); box_int b 0; store_slot st 0 s_argc;
             mov_rr b 0 4;
             box_int b 0;
             store_slot st 0 s_ptr;
             let key = String.concat "" (List.map (fun _ -> "\000") xs) in
             emit_const_string_slot st s_names key;
             emit_call_direct st st.target "__xrt_call_closure_names"
               [ fs; s_argc; s_ptr; s_names ];
             store_slot st 0 d;
             if arr > 0 then add_rsp b arr
           end else begin
             (* Unknown method: matches the C backend, which compiles and panics
                only if the call is executed. *)
             let s_name = scratch st 0 in
             emit_const_string_slot st s_name name;
             emit_call_direct st st.target "__xrt_m_unsupported" [ o; s_name ];
             emit_unit_slot st d
           end)
  | IterNew (d, s) ->
      emit_call_direct st st.target "__xrt_iter_new" [ s ]; store_slot st 0 d
  | IterStep (c, it, k, v) ->
      emit_call_direct st st.target "__xrt_iter_next" [ it ]; store_slot st 0 c;
      emit_call_direct st st.target "__xrt_iter_key" [ it ]; store_slot st 0 k;
      emit_call_direct st st.target "__xrt_iter_value" [ it ]; store_slot st 0 v
  | GetGlobal (d, name) ->
      let gi = match Hashtbl.find_opt st.globtab name with Some i -> i | None -> fail "native backend: unknown global %s in function %s" name st.fname in
      let off = emit_imm64_placeholder st 0 in
      st.globs <- (off, gi) :: st.globs;
      mov_r_rm_disp b 0 0 0;
      store_slot st 0 d
  | SetGlobal (name, s) ->
      let gi = match Hashtbl.find_opt st.globtab name with Some i -> i | None -> fail "native backend: unknown global %s in function %s" name st.fname in
      load_slot st 0 s;
      mov_rr b 2 0;
      let off = emit_imm64_placeholder st 1 in
      st.globs <- (off, gi) :: st.globs;
      mov_rm_r_disp b 1 0 2
  | Jump l -> jmp_fix st l
  | JumpIfFalse (s, l) ->
      load_slot st 0 s;
      and_imm8 b 0 1;
      test_rr b 0 0;
      jcc_fix st 0x4 l
  | JumpIfTrue (s, l) ->
      load_slot st 0 s;
      and_imm8 b 0 1;
      test_rr b 0 0;
      jcc_fix st 0x5 l
  | Return None ->
      mov_imm64 b 0 tag_unit_bits;
      leave b; ret b
  | Return (Some s) ->
      load_slot st 0 s;
      leave b; ret b
  | JumpIfThrow l -> emit_jump_if_throw st l
  | SetThrow s -> emit_set_throw_inline st s
  | ClearThrow -> emit_clear_throw_inline st
  | GetThrown d -> emit_get_throw_inline st d
  | Throw s ->
      emit_set_throw_inline st s;
      mov_imm64 b 0 tag_unit_bits;
      leave b; ret b
  | Rethrow ->
      mov_imm64 b 0 tag_unit_bits;
      leave b; ret b
  | Fail msg ->
      let tm = scratch st 0 in
      emit_const_string_slot st tm msg;
      emit_call_direct st st.target "__xrt_b_fail" [ tm ];
      u8 b 0x0F; u8 b 0x0B

(* ---------------------------------------------------------------- function compilation *)

type fcode = {
  fc_name : string;
  fc_bytes : bytes;
  fc_calls : (int * string) list;
  fc_exts : (int * string) list;
  fc_strs : (int * string) list;
  fc_globs : (int * int) list;
  fc_symtags : (int * string) list;
  fc_dataaddrs : (int * int) list;
  fc_datatags : (int * int) list;
}

let state_for ~scratch_base:sb ~fname ~target ~kinds ~strtab ~globtab =
  {
    b = buf_create 512;
    fname;
    labels = Hashtbl.create 32;
    fixups = [];
    calls = [];
    exts = [];
    strs = [];
    globs = [];
    symtags = [];
    dataaddrs = [];
    datatags = [];
    kinds;
    strtab;
    globtab;
    target;
    scratch_base = sb;
  }

let finish_state st =
  List.iter
    (fun (off, l) ->
       match Hashtbl.find_opt st.labels l with
       | Some target -> patch_u32 st.b off (target - (off + 4))
       | None -> fail "native backend: undefined label L%d in %s" l st.fname)
    st.fixups;
  {
    fc_name = st.fname;
    fc_bytes = buf_contents st.b;
    fc_calls = List.rev st.calls;
    fc_exts = List.rev st.exts;
    fc_strs = List.rev st.strs;
    fc_globs = List.rev st.globs;
    fc_symtags = List.rev st.symtags;
    fc_dataaddrs = List.rev st.dataaddrs;
    fc_datatags = List.rev st.datatags;
  }

(* Windows commits stack pages lazily behind a single guard page; a frame
   larger than one page must touch each page in order (like __chkstk) or
   the first store below the guard faults.  Uses rax (volatile, never an
   argument register) and touches [rbp - 4096], [rbp - 8192], ..., [rbp - frame]. *)
let probe_stack b frame =
  if frame > 4096 then begin
    u8 b 0x31; u8 b 0xC0; (* xor eax, eax *)
    let d = ref 4096 in
    while !d < frame do
      mov_rbp_store b 0 (- !d);
      d := !d + 4096
    done;
    mov_rbp_store b 0 (-frame)
  end

(* ---------------------------------------------------------------- native FFI helpers *)

(* Hand-assembled runtime primitives used by the pure-X FFI and f32 bridges in
   native_runtime.x.  They are declared as ordinary X functions there so the
   lowering accepts calls to them, and compiled here to real machine code. *)

let special_state ~strtab ~globtab ~target ~fname nslots =
  let kinds = Array.make (nslots + 32) SKUnknown in
  let st = state_for ~scratch_base:nslots ~fname ~target ~kinds ~strtab ~globtab in
  let b = st.b in
  let frame = align_up ((nslots + 24) * 8 + 32) 16 in
  u8 b 0x55; u8 b 0x48; u8 b 0x89; u8 b 0xE5;
  sub_rsp b frame;
  let regs = [| 1; 2; 8; 9 |] in
  for i = 0 to nslots - 1 do
    if i < 4 then store_slot st regs.(i) i
    else begin
      mov_rbp_load b 0 (48 + 8 * (i - 4));
      store_slot st 0 i
    end
  done;
  st

let win_import st sym =
  let off = call_rip st.b in
  st.exts <- (off, sym) :: st.exts

let build_ffi_load_lib ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_ffi_load_lib" 1 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0;
       mov_rr b 1 0;
       test_rr b 1 1;
       let l_mod = new_label_id () in
       let l_done = new_label_id () in
       jcc_fix st 0x4 l_mod;
       win_import st "LoadLibraryA";
       jmp_fix st l_done;
       bind_label st l_mod;
       win_import st "GetModuleHandleA";
       bind_label st l_done;
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_ffi_lookup_sym ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_ffi_lookup_sym" 2 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0; store_slot st 0 (scratch st 0);
       emit_decode_i64_to_rax st 1; store_slot st 0 (scratch st 1);
       load_slot st 0 (scratch st 0); mov_rr b 1 0;
       load_slot st 0 (scratch st 1); mov_rr b 2 0;
       win_import st "GetProcAddress";
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_ffi_free_lib ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_ffi_free_lib" 1 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0; mov_rr b 1 0;
       win_import st "FreeLibrary";
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_ffi_call_raw ~strtab ~globtab ~target ~n =
  let fname = "__x_native_ffi_call_raw" ^ string_of_int n in
  let st = special_state ~strtab ~globtab ~target ~fname (n + 1) in
  let b = st.b in
  (match target with
   | TWin64 ->
       for i = 0 to n - 1 do
         emit_decode_i64_to_rax st (i + 1);
         store_slot st 0 (scratch st i)
       done;
       emit_decode_i64_to_rax st 0;
       mov_rr b 11 0;
       let stack_args = max 0 (n - 4) in
       let total = 32 + align_up (8 * stack_args) 16 in
       sub_rsp b total;
       let regs = [| 1; 2; 8; 9 |] in
       for i = 0 to n - 1 do
         load_slot st 0 (scratch st i);
         if i < 4 then mov_rr b regs.(i) 0
         else mov_rsp_reg b (32 + 8 * (i - 4)) 0
       done;
       call_reg b 11;
       add_rsp b total;
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_ffi_thunk_addr ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_ffi_thunk_addr" 1 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0;
       for i = 0 to 31 do
         let l_next = new_label_id () in
         mov_imm64 b 1 (Int64.of_int i);
         cmp_rr b 0 1;
         jcc_fix st 0x5 l_next;
         let off = emit_imm64_placeholder st 0 in
         st.symtags <- (off, "__x_native_ffi_thunk_" ^ string_of_int i) :: st.symtags;
         leave b; ret b;
         bind_label st l_next
       done;
       mov_imm64 b 0 0L;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_f32_bits ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_f32_bits_from_f64" 1 in
  let b = st.b in
  (match target with
   | TWin64 ->
       load_slot st 0 0;
       movq_xmm_rax b 0;
       u8 b 0xF2; u8 b 0x0F; u8 b 0x5A; u8 b 0xC0; (* cvtsd2ss xmm0, xmm0 *)
       u8 b 0x66; u8 b 0x0F; u8 b 0x7E; u8 b 0xC0; (* movd eax, xmm0 *)
       u8 b 0x89; u8 b 0xC0;                       (* mov eax, eax (zero-extend) *)
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_f32_to_f64 ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_f32_to_f64" 1 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0;
       u8 b 0x66; u8 b 0x0F; u8 b 0x6E; u8 b 0xC0; (* movd xmm0, eax *)
       u8 b 0xF3; u8 b 0x0F; u8 b 0x5A; u8 b 0xC0; (* cvtss2sd xmm0, xmm0 *)
       movq_rax_xmm b 0;
       emit_canon_nan_rax st;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_call_strtod ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_call_strtod" 2 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0; mov_rr b 11 0;
       emit_decode_i64_to_rax st 1; mov_rr b 1 0;
       xor_edx_edx b;
       sub_rsp b 32;
       call_reg b 11;
       add_rsp b 32;
       movq_rax_xmm b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_sleep_ms ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_sleep_ms" 1 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0;
       mov_rr b 1 0;
       win_import st "Sleep";
       mov_imm64 b 0 0L;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_set_last_error ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_set_last_error" 1 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0;
       mov_rr b 1 0;
       win_import st "SetLastError";
       xor_eax_eax b;
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

(* ---- x86 instruction helpers used by the x86prim / x86half bridges ---- *)

let x86_decode_args st n =
  for i = 0 to n - 1 do
    emit_decode_i64_to_rax st i;
    store_slot st 0 (scratch st i)
  done

let load_scratch_reg st reg k =
  load_slot st 0 (scratch st k);
  if reg <> 0 then mov_rr st.b reg 0

let build_x86_cpuid ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_x86_cpuid" 3 in
  let b = st.b in
  (match target with
   | TWin64 ->
       x86_decode_args st 3;
       load_scratch_reg st 1 1;        (* rcx = subleaf *)
       load_scratch_reg st 0 0;        (* rax = leaf *)
       u8 b 0x53;                      (* push rbx *)
       u8 b 0x0F; u8 b 0xA2;           (* cpuid *)
       mov_rr b 11 0;                  (* r11 = eax *)
       mov_rr b 10 2;                  (* r10 = rdx *)
       load_scratch_reg st 8 2;        (* r8 = out *)
       mov_rm_r_disp b 8 0 11;
       mov_rm_r_disp b 8 8 3;
       mov_rm_r_disp b 8 16 1;
       mov_rm_r_disp b 8 24 10;
       u8 b 0x5B;                      (* pop rbx *)
       xor_eax_eax b; box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_x86_rdtsc ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_x86_rdtsc" 0 in
  let b = st.b in
  (match target with
   | TWin64 ->
       u8 b 0x0F; u8 b 0x31;           (* rdtsc *)
       shl_imm b 2 32;
       alu_rr b 0x09 0 2;
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_x86_rdtscp ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_x86_rdtscp" 1 in
  let b = st.b in
  (match target with
   | TWin64 ->
       x86_decode_args st 1;
       u8 b 0x0F; u8 b 0x01; u8 b 0xF9; (* rdtscp *)
       mov_rr b 11 1;                   (* r11 = aux (ecx) *)
       shl_imm b 2 32;
       alu_rr b 0x09 0 2;
       mov_rr b 10 0;                   (* r10 = tsc *)
       load_scratch_reg st 8 0;
       mov_rm_r_disp b 8 0 10;
       mov_rm_r_disp b 8 8 11;
       xor_eax_eax b; box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_x86_rnd ~seed ~strtab ~globtab ~target =
  let fname = if seed then "__x_native_x86_rdseed" else "__x_native_x86_rdrand" in
  let st = special_state ~strtab ~globtab ~target ~fname 2 in
  let b = st.b in
  let op = if seed then 0xF8 else 0xF0 in
  (match target with
   | TWin64 ->
       x86_decode_args st 2;
       load_scratch_reg st 10 0;       (* r10 = mode *)
       u8 b 0x45; u8 b 0x31; u8 b 0xC9; (* xor r9d, r9d *)
       let l32 = new_label_id () in
       let l64 = new_label_id () in
       let ldone = new_label_id () in
       mov_imm64 b 1 0L;
       cmp_rr b 10 1;
       jcc_fix st 0x5 l32;
       u8 b 0x66; u8 b 0x0F; u8 b 0xC7; u8 b op;   (* 16-bit *)
       u8 b 0x41; u8 b 0x0F; u8 b 0x92; u8 b 0xC1; (* setb r9b *)
       mov_imm64 b 1 0xFFFFL;
       alu_rr b 0x21 0 1;
       jmp_fix st ldone;
       bind_label st l32;
       mov_imm64 b 1 1L;
       cmp_rr b 10 1;
       jcc_fix st 0x5 l64;
       u8 b 0x0F; u8 b 0xC7; u8 b op;               (* 32-bit *)
       u8 b 0x41; u8 b 0x0F; u8 b 0x92; u8 b 0xC1;
       jmp_fix st ldone;
       bind_label st l64;
       u8 b 0x48; u8 b 0x0F; u8 b 0xC7; u8 b op;    (* 64-bit *)
       u8 b 0x41; u8 b 0x0F; u8 b 0x92; u8 b 0xC1;
       bind_label st ldone;
       load_scratch_reg st 8 1;
       mov_rm_r_disp b 8 0 9;
       mov_rm_r_disp b 8 8 0;
       xor_eax_eax b; box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_x86_get_mxcsr ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_x86_get_mxcsr" 0 in
  let b = st.b in
  (match target with
   | TWin64 ->
       sub_rsp b 16;
       u8 b 0x0F; u8 b 0xAE; u8 b 0x1C; u8 b 0x24; (* stmxcsr [rsp] *)
       u8 b 0x8B; u8 b 0x04; u8 b 0x24;            (* mov eax, [rsp] *)
       add_rsp b 16;
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_x86_set_mxcsr ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_x86_set_mxcsr" 1 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0;
       sub_rsp b 16;
       u8 b 0x89; u8 b 0x04; u8 b 0x24;            (* mov [rsp], eax *)
       u8 b 0x0F; u8 b 0xAE; u8 b 0x14; u8 b 0x24; (* ldmxcsr [rsp] *)
       add_rsp b 16;
       xor_eax_eax b; box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_x86_xgetbv ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_x86_xgetbv" 1 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0;
       mov_rr b 1 0;
       u8 b 0x0F; u8 b 0x01; u8 b 0xD0;            (* xgetbv *)
       shl_imm b 2 32;
       alu_rr b 0x09 0 2;
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_x86_clflush ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_x86_clflush" 2 in
  let b = st.b in
  (match target with
   | TWin64 ->
       x86_decode_args st 2;
       load_scratch_reg st 10 0;       (* r10 = address *)
       load_scratch_reg st 11 1;       (* r11 = kind *)
       let l1 = new_label_id () in
       let l2 = new_label_id () in
       let ldone = new_label_id () in
       mov_imm64 b 1 0L;
       cmp_rr b 11 1;
       jcc_fix st 0x5 l1;
       u8 b 0x41; u8 b 0x0F; u8 b 0xAE; u8 b 0x3A; (* clflush [r10] *)
       jmp_fix st ldone;
       bind_label st l1;
       mov_imm64 b 1 1L;
       cmp_rr b 11 1;
       jcc_fix st 0x5 l2;
       u8 b 0x66; u8 b 0x41; u8 b 0x0F; u8 b 0xAE; u8 b 0x3A; (* clflushopt [r10] *)
       jmp_fix st ldone;
       bind_label st l2;
       u8 b 0x66; u8 b 0x41; u8 b 0x0F; u8 b 0xAE; u8 b 0x32; (* clwb [r10] *)
       bind_label st ldone;
       xor_eax_eax b; box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_x86_fxsave ~restore ~strtab ~globtab ~target =
  let fname = if restore then "__x_native_x86_fxrstor" else "__x_native_x86_fxsave" in
  let st = special_state ~strtab ~globtab ~target ~fname 1 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0;
       mov_rr b 10 0;
       if restore then begin
         u8 b 0x41; u8 b 0x0F; u8 b 0xAE; u8 b 0x0A   (* fxrstor [r10] *)
       end else begin
         u8 b 0x41; u8 b 0x0F; u8 b 0xAE; u8 b 0x02   (* fxsave [r10] *)
       end;
       xor_eax_eax b; box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_x86_xsave ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_x86_xsave" 3 in
  let b = st.b in
  (match target with
   | TWin64 ->
       x86_decode_args st 3;
       load_scratch_reg st 10 0;       (* r10 = address *)
       load_scratch_reg st 9 2;        (* r9 = kind *)
       load_scratch_reg st 0 1;        (* rax = mask *)
       xor_edx_edx b;
       let labels = Array.init 6 (fun _ -> new_label_id ()) in
       let ldone = new_label_id () in
       for k = 0 to 5 do
         if k < 5 then begin
           mov_imm64 b 1 (Int64.of_int k);
           cmp_rr b 9 1;
           jcc_fix st 0x5 labels.(k + 1)
         end;
         (match k with
          | 0 -> u8 b 0x41; u8 b 0x0F; u8 b 0xAE; u8 b 0x22   (* xsave [r10] *)
          | 1 -> u8 b 0x41; u8 b 0x0F; u8 b 0xAE; u8 b 0x32   (* xsaveopt [r10] *)
          | 2 -> u8 b 0x41; u8 b 0x0F; u8 b 0xC7; u8 b 0x22   (* xsavec [r10] *)
          | 3 -> u8 b 0x41; u8 b 0x0F; u8 b 0xC7; u8 b 0x2A   (* xsaves [r10] *)
          | 4 -> u8 b 0x41; u8 b 0x0F; u8 b 0xAE; u8 b 0x2A   (* xrstor [r10] *)
          | _ -> u8 b 0x41; u8 b 0x0F; u8 b 0xC7; u8 b 0x1A   (* xrstors [r10] *));
         jmp_fix st ldone;
         if k < 5 then bind_label st labels.(k + 1)
       done;
       bind_label st ldone;
       xor_eax_eax b; box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_x86_cmpxchg16b ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_x86_cmpxchg16b" 6 in
  let b = st.b in
  (match target with
   | TWin64 ->
       x86_decode_args st 6;
       u8 b 0x53;                      (* push rbx *)
       load_scratch_reg st 8 5;        (* r8 = out *)
       load_scratch_reg st 9 1;        (* r9 = expected lo *)
       load_scratch_reg st 2 2;        (* rdx = expected hi *)
       load_scratch_reg st 1 4;        (* rcx = new hi (RCX:RBX = new value) *)
       load_scratch_reg st 3 3;        (* rbx = new lo *)
       load_scratch_reg st 10 0;       (* r10 = address *)
       mov_rr b 0 9;                   (* rax = expected lo *)
       u8 b 0x45; u8 b 0x31; u8 b 0xDB; (* xor r11d, r11d *)
       u8 b 0xF0; u8 b 0x49; u8 b 0x0F; u8 b 0xC7; u8 b 0x0A; (* lock cmpxchg16b [r10] *)
       u8 b 0x41; u8 b 0x0F; u8 b 0x94; u8 b 0xC3;            (* setz r11b *)
       mov_rm_r_disp b 8 0 11;
       mov_rm_r_disp b 8 8 0;
       mov_rm_r_disp b 8 16 2;
       u8 b 0x5B;                      (* pop rbx *)
       xor_eax_eax b; box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

(* ---- Win32 process / console helpers for the zigwinapi bridges ---- *)

let build_win_process_heap ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_win_process_heap" 0 in
  let b = st.b in
  (match target with
   | TWin64 ->
       win_import st "GetProcessHeap";
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_win_teb_peb ~peb ~strtab ~globtab ~target =
  let fname = if peb then "__x_native_win_peb" else "__x_native_win_teb" in
  let st = special_state ~strtab ~globtab ~target ~fname 0 in
  let b = st.b in
  let disp = if peb then 0x60 else 0x30 in
  (match target with
   | TWin64 ->
       u8 b 0x65; u8 b 0x48; u8 b 0x8B; u8 b 0x04; u8 b 0x25;
       u32 b disp;
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_win_is_processor_feature_present ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_win_is_processor_feature_present" 1 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0;
       mov_rr b 1 0;
       win_import st "IsProcessorFeaturePresent";
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_win_console_cp ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_win_console_cp" 1 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0;
       test_rr b 0 0;
       let l_out = new_label_id () in
       let l_done = new_label_id () in
       jcc_fix st 0x4 l_out;
       win_import st "GetConsoleCP";
       jmp_fix st l_done;
       bind_label st l_out;
       win_import st "GetConsoleOutputCP";
       bind_label st l_done;
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_win_system_directory ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_win_system_directory" 2 in
  let b = st.b in
  (match target with
   | TWin64 ->
       x86_decode_args st 2;
       load_scratch_reg st 1 0;
       load_scratch_reg st 2 1;
       win_import st "GetSystemDirectoryA";
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

(* ---- libm call helpers: invoke a ucrtbase math function with SSE arguments ---- *)

let build_call_f64_1 ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_call_f64_1" 2 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0; store_slot st 0 (scratch st 0);
       load_slot st 0 1; movq_xmm_rax b 0;
       load_slot st 0 (scratch st 0); mov_rr b 11 0;
       sub_rsp b 32; call_reg b 11; add_rsp b 32;
       movq_rax_xmm b 0;
       emit_canon_nan_rax st;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_call_f64_2 ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_call_f64_2" 3 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0; store_slot st 0 (scratch st 0);
       load_slot st 0 1; movq_xmm_rax b 0;
       load_slot st 0 2; movq_xmm_rax b 1;
       load_slot st 0 (scratch st 0); mov_rr b 11 0;
       sub_rsp b 32; call_reg b 11; add_rsp b 32;
       movq_rax_xmm b 0;
       emit_canon_nan_rax st;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_call_f64_3 ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_call_f64_3" 4 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0; store_slot st 0 (scratch st 0);
       load_slot st 0 1; movq_xmm_rax b 0;
       load_slot st 0 2; movq_xmm_rax b 1;
       load_slot st 0 3; movq_xmm_rax b 2;
       load_slot st 0 (scratch st 0); mov_rr b 11 0;
       sub_rsp b 32; call_reg b 11; add_rsp b 32;
       movq_rax_xmm b 0;
       emit_canon_nan_rax st;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_call_f64_i32 ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_call_f64_i32" 3 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0; store_slot st 0 (scratch st 0);
       load_slot st 0 1; movq_xmm_rax b 0;
       emit_decode_i64_to_rax st 2; mov_rr b 2 0;
       load_slot st 0 (scratch st 0); mov_rr b 11 0;
       sub_rsp b 32; call_reg b 11; add_rsp b 32;
       movq_rax_xmm b 0;
       emit_canon_nan_rax st;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_call_i32_1 ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_call_i32_1" 2 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0; store_slot st 0 (scratch st 0);
       load_slot st 0 1; movq_xmm_rax b 0;
       load_slot st 0 (scratch st 0); mov_rr b 11 0;
       sub_rsp b 32; call_reg b 11; add_rsp b 32;
       u8 b 0x48; u8 b 0x63; u8 b 0xC0;  (* movsxd rax, eax *)
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_call_i64_out ~strtab ~globtab ~target =
  let st = special_state ~strtab ~globtab ~target ~fname:"__x_native_call_i64_out" 3 in
  let b = st.b in
  (match target with
   | TWin64 ->
       emit_decode_i64_to_rax st 0; store_slot st 0 (scratch st 0);
       emit_decode_i64_to_rax st 2; store_slot st 0 (scratch st 1);
       load_slot st 0 1; movq_xmm_rax b 0;
       load_slot st 0 (scratch st 0); mov_rr b 11 0;
       sub_rsp b 32; call_reg b 11; add_rsp b 32;
       mov_rr b 9 0;
       load_slot st 0 (scratch st 1); mov_rr b 10 0;
       mov_rm_r_disp b 10 0 9;
       xor_eax_eax b; box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let build_lock_file_ex ~unlock ~strtab ~globtab ~target =
  let fname = if unlock then "__x_native_unlock_file_ex" else "__x_native_lock_file_ex" in
  let nslots = if unlock then 1 else 2 in
  let st = special_state ~strtab ~globtab ~target ~fname nslots in
  let b = st.b in
  (match target with
   | TWin64 ->
       x86_decode_args st nslots;
       sub_rsp b 80;
       xor_eax_eax b;
       mov_rsp_reg b 32 0; mov_rsp_reg b 40 0; mov_rsp_reg b 48 0;
       mov_rsp_reg b 56 0; mov_rsp_reg b 64 0; mov_rsp_reg b 72 0;
       if unlock then begin
         load_scratch_reg st 1 0;
         alu_rr b 0x31 2 2;
         mov_imm64 b 8 1L;
         alu_rr b 0x31 9 9;
         lea_disp b 0 4 48;
         mov_rsp_reg b 32 0;
         win_import st "UnlockFileEx"
       end else begin
         load_scratch_reg st 1 0;
         load_scratch_reg st 2 1;
         alu_rr b 0x31 8 8;
         mov_imm64 b 9 1L;
         lea_disp b 0 4 48;
         mov_rsp_reg b 40 0;
         win_import st "LockFileEx"
       end;
       add_rsp b 80;
       box_int b 0;
       leave b; ret b
   | TLinux64 -> mov_imm64 b 0 0L; leave b; ret b);
  finish_state st

let compile_special_function ~strtab ~globtab ~target name =
  match name with
  | "__x_native_ffi_load_lib" -> Some (build_ffi_load_lib ~strtab ~globtab ~target)
  | "__x_native_ffi_lookup_sym" -> Some (build_ffi_lookup_sym ~strtab ~globtab ~target)
  | "__x_native_ffi_free_lib" -> Some (build_ffi_free_lib ~strtab ~globtab ~target)
  | "__x_native_ffi_thunk_addr" -> Some (build_ffi_thunk_addr ~strtab ~globtab ~target)
  | "__x_native_f32_bits_from_f64" -> Some (build_f32_bits ~strtab ~globtab ~target)
  | "__x_native_f32_to_f64" -> Some (build_f32_to_f64 ~strtab ~globtab ~target)
  | "__x_native_call_strtod" -> Some (build_call_strtod ~strtab ~globtab ~target)
  | "__x_native_sleep_ms" -> Some (build_sleep_ms ~strtab ~globtab ~target)
  | "__x_native_set_last_error" -> Some (build_set_last_error ~strtab ~globtab ~target)
  | "__x_native_x86_cpuid" -> Some (build_x86_cpuid ~strtab ~globtab ~target)
  | "__x_native_x86_rdtsc" -> Some (build_x86_rdtsc ~strtab ~globtab ~target)
  | "__x_native_x86_rdtscp" -> Some (build_x86_rdtscp ~strtab ~globtab ~target)
  | "__x_native_x86_rdrand" -> Some (build_x86_rnd ~seed:false ~strtab ~globtab ~target)
  | "__x_native_x86_rdseed" -> Some (build_x86_rnd ~seed:true ~strtab ~globtab ~target)
  | "__x_native_x86_get_mxcsr" -> Some (build_x86_get_mxcsr ~strtab ~globtab ~target)
  | "__x_native_x86_set_mxcsr" -> Some (build_x86_set_mxcsr ~strtab ~globtab ~target)
  | "__x_native_x86_xgetbv" -> Some (build_x86_xgetbv ~strtab ~globtab ~target)
  | "__x_native_x86_clflush" -> Some (build_x86_clflush ~strtab ~globtab ~target)
  | "__x_native_x86_fxsave" -> Some (build_x86_fxsave ~restore:false ~strtab ~globtab ~target)
  | "__x_native_x86_fxrstor" -> Some (build_x86_fxsave ~restore:true ~strtab ~globtab ~target)
  | "__x_native_x86_xsave" -> Some (build_x86_xsave ~strtab ~globtab ~target)
  | "__x_native_x86_cmpxchg16b" -> Some (build_x86_cmpxchg16b ~strtab ~globtab ~target)
  | "__x_native_win_process_heap" -> Some (build_win_process_heap ~strtab ~globtab ~target)
  | "__x_native_win_peb" -> Some (build_win_teb_peb ~peb:true ~strtab ~globtab ~target)
  | "__x_native_win_teb" -> Some (build_win_teb_peb ~peb:false ~strtab ~globtab ~target)
  | "__x_native_win_is_processor_feature_present" ->
      Some (build_win_is_processor_feature_present ~strtab ~globtab ~target)
  | "__x_native_win_console_cp" -> Some (build_win_console_cp ~strtab ~globtab ~target)
  | "__x_native_win_system_directory" -> Some (build_win_system_directory ~strtab ~globtab ~target)
  | "__x_native_call_f64_1" -> Some (build_call_f64_1 ~strtab ~globtab ~target)
  | "__x_native_call_f64_2" -> Some (build_call_f64_2 ~strtab ~globtab ~target)
  | "__x_native_call_f64_3" -> Some (build_call_f64_3 ~strtab ~globtab ~target)
  | "__x_native_call_f64_i32" -> Some (build_call_f64_i32 ~strtab ~globtab ~target)
  | "__x_native_call_i32_1" -> Some (build_call_i32_1 ~strtab ~globtab ~target)
  | "__x_native_call_i64_out" -> Some (build_call_i64_out ~strtab ~globtab ~target)
  | "__x_native_lock_file_ex" -> Some (build_lock_file_ex ~unlock:false ~strtab ~globtab ~target)
  | "__x_native_unlock_file_ex" -> Some (build_lock_file_ex ~unlock:true ~strtab ~globtab ~target)
  | _ ->
      let prefix = "__x_native_ffi_call_raw" in
      let pl = String.length prefix in
      if String.length name > pl && String.sub name 0 pl = prefix then
        match int_of_string_opt (String.sub name pl (String.length name - pl)) with
        | Some n when n >= 0 && n <= 18 ->
            Some (build_ffi_call_raw ~strtab ~globtab ~target ~n)
        | _ -> None
      else None

let compile_function ~strtab ~globtab ~target (f : func) : fcode =
  match compile_special_function ~strtab ~globtab ~target f.xname with
  | Some fc -> fc
  | None ->
  let nslots = f.xnslots in
  let kinds = Array.make (nslots + 12) SKUnknown in
  Array.iteri (fun i k -> if i < Array.length kinds then kinds.(i) <- k) f.xslot_kinds;
  let st = state_for ~scratch_base:nslots ~fname:f.xname ~target ~kinds ~strtab ~globtab in
  let b = st.b in
  let frame = align_up ((nslots + 12) * 8) 16 in
  u8 b 0x55;
  u8 b 0x48; u8 b 0x89; u8 b 0xE5;
  if frame > 0 then sub_rsp b frame;
  probe_stack b frame;
  let regs, stack_base =
    match target with
    | TWin64 -> ([| 1; 2; 8; 9 |], 48)
    | TLinux64 -> ([| 7; 6; 2; 1 |], 16)
  in
  List.iteri
    (fun i slot ->
       if i < 4 then store_slot st regs.(i) slot
       else begin
         mov_rbp_load b 0 (stack_base + 8 * (i - 4));
         store_slot st 0 slot
       end)
    f.xparams;
  List.iter (emit_instr st) f.xbody;
  mov_imm64 b 0 tag_unit_bits;
  leave b; ret b;
  finish_state st

(* ---------------------------------------------------------------- wrappers/helpers *)

let compile_wrapper ~strtab ~globtab ~target ~(target_f : func) ~wrapper_name () =
  let cap = target_f.xcapture_count in
  let ntotal = List.length target_f.xparams in
  let frame = align_up ((ntotal + 4) * 8) 16 in
  let kinds = Array.make (ntotal + 4) SKUnknown in
  let st = state_for ~scratch_base:0 ~fname:wrapper_name ~target ~kinds ~strtab ~globtab in
  let b = st.b in
  let s_cl = ntotal and s_args = ntotal + 1 in
  u8 b 0x55;
  u8 b 0x48; u8 b 0x89; u8 b 0xE5;
  if frame > 0 then sub_rsp b frame;
  probe_stack b frame;
  store_slot st 1 s_cl;
  store_slot st 2 s_args;
  let mutable_i = ref 0 in
  while !mutable_i < cap do
    let i = !mutable_i in
    load_slot st 0 s_cl;
    mov_r_rm_disp b 1 0 (32 + 8 * i);
    store_slot st 1 i;
    incr mutable_i
  done;
  let user = ntotal - cap in
  for j = 0 to user - 1 do
    load_slot st 0 s_args;
    mov_r_rm_disp b 1 0 (8 * j);
    store_slot st 1 (cap + j)
  done;
  let args = List.init ntotal (fun i -> i) in
  emit_call_direct st target target_f.xname args;
  leave b; ret b;
  finish_state st

let load_imm_disp b dst base disp = mov_r_rm_disp b dst base disp
let store_imm_disp b base disp src = mov_rm_r_disp b base disp src

let build_alloc_helper target =
  let st = state_for ~scratch_base:0 ~fname:"__x_native_alloc" ~target ~kinds:[||]
      ~strtab:(Hashtbl.create 1) ~globtab:(Hashtbl.create 1) in
  let b = st.b in
  let s_size = 0 in
  (* We use raw frame slots via rbp; scratch_base=0 gives slot 0 = rbp-8 etc. *)
  u8 b 0x55; u8 b 0x48; u8 b 0x89; u8 b 0xE5;
  sub_rsp b 48;
  store_slot st 1 s_size;
  load_slot st 0 s_size;
  add_r_imm8 b 0 15;
  mov_imm64 b 10 0xFFFFFFFFFFFFFFF0L;
  alu_rr b 0x21 0 10;
  store_slot st 0 s_size;
  let data_imm () =
    let off = emit_imm64_placeholder st 11 in
    st.dataaddrs <- (off, 0) :: st.dataaddrs
  in
  data_imm ();
  load_imm_disp b 2 11 512;
  test_rr b 2 2;
  let l_have = new_label_id () in
  jcc_fix st 0x5 l_have;
  (match target with
   | TWin64 ->
       (* Reserve a 64 GiB arena without committing it (MEM_RESERVE only) so
          the process does not consume commit charge at startup, then commit
          1 MiB-aligned chunks on demand as the bump pointer advances. *)
       mov_imm64 b 1 0L;
       mov_imm64 b 2 68719476736L;
       mov_imm64 b 8 0x2000L;
       mov_imm64 b 9 4L;
       let off = call_rip b in
       st.exts <- (off, "VirtualAlloc") :: st.exts;
       test_rr b 0 0;
       let l_ok0 = new_label_id () in
       jcc_fix st 0x5 l_ok0;
       u8 b 0x0F; u8 b 0x0B
       ; bind_label st l_ok0;
       data_imm ();
       mov_rr b 2 0;
       store_imm_disp b 11 512 0;
       store_imm_disp b 11 520 0
   | TLinux64 ->
       mov_imm64 b 0 9L;
       mov_imm64 b 7 0L;
       mov_imm64 b 6 68719476736L;
       mov_imm64 b 2 3L;
       mov_imm64 b 10 0x22L;
       mov_imm64 b 8 0xFFFFFFFFFFFFFFFFL;
       mov_imm64 b 9 0L;
       u8 b 0x0F; u8 b 0x05;
       test_rr b 0 0;
       let l_ok0 = new_label_id () in
       jcc_fix st 0x5 l_ok0;
       u8 b 0x0F; u8 b 0x0B
       ; bind_label st l_ok0;
       data_imm ();
       mov_rr b 2 0;
       mov_imm64 b 8 68719476736L;
       mov_rr b 1 0;
       alu_rr b 0x01 1 8;
       store_imm_disp b 11 512 0;
       store_imm_disp b 11 520 1);
  bind_label st l_have;
  load_slot st 9 s_size;
  mov_rr b 0 2;
  alu_rr b 0x01 0 9;
  load_imm_disp b 1 11 520;
  cmp_rr b 0 1;
  let l_ok = new_label_id () in
  jcc_fix st 0x6 l_ok;
  (* Commit 1 MiB-aligned chunks as the bump pointer advances. *)
  store_slot st 0 1;
  store_slot st 2 2;
  mov_imm64 b 10 0xFFFFFL;
  alu_rr b 0x01 0 10;
  mov_imm64 b 10 0xFFFFFFFFFFF00000L;
  alu_rr b 0x21 0 10;
  mov_rr b 2 0;
  alu_rr b 0x29 2 1;
  store_slot st 0 3;
  mov_imm64 b 8 0x1000L;
  mov_imm64 b 9 4L;
  let off2 = call_rip b in
  st.exts <- (off2, "VirtualAlloc") :: st.exts;
  test_rr b 0 0;
  let l_okc = new_label_id () in
  jcc_fix st 0x5 l_okc;
  u8 b 0x0F; u8 b 0x0B;
  bind_label st l_okc;
  data_imm ();
  load_slot st 0 3;
  store_imm_disp b 11 520 0;
  load_slot st 0 1;
  load_slot st 2 2;
  bind_label st l_ok;
  store_imm_disp b 11 512 0;
  mov_rr b 0 2;
  leave b; ret b;
  finish_state st

let build_write_helper target =
  let st = state_for ~scratch_base:0 ~fname:"__x_native_write" ~target ~kinds:[||]
      ~strtab:(Hashtbl.create 1) ~globtab:(Hashtbl.create 1) in
  let b = st.b in
  u8 b 0x55; u8 b 0x48; u8 b 0x89; u8 b 0xE5;
  sub_rsp b 128;
  store_slot st 1 0;      (* buf *)
  store_slot st 2 1;      (* len *)
  store_slot st 8 2;      (* mode *)
  u8 b 0xC6; u8 b 0x85; u32 b (-64); u8 b 0x0A; (* newline byte [rbp-64] *)
  (match target with
   | TWin64 ->
       load_slot st 0 2;
       mov_imm64 b 1 2L;
       cmp_rr b 0 1;
       let l_err = new_label_id () in
       let l_got = new_label_id () in
       jcc_fix st 0x4 l_err;
       mov_imm64 b 1 0xFFFFFFFFFFFFFFF5L; (* -11 *)
       jmp_fix st l_got;
       bind_label st l_err;
       mov_imm64 b 1 0xFFFFFFFFFFFFFFF4L; (* -12 *)
       bind_label st l_got;
       let off = call_rip b in
       st.exts <- (off, "GetStdHandle") :: st.exts;
       store_slot st 0 3; (* handle *)
       load_slot st 1 3;
       load_slot st 2 0;
       load_slot st 8 1;
       lea_disp b 9 5 (-72);
       mov_rsp_imm32 b 32 0;
       let off2 = call_rip b in
       st.exts <- (off2, "WriteFile") :: st.exts;
       load_slot st 8 2;
       mov_imm64 b 0 1L;
       cmp_rr b 8 0;
       let l_done = new_label_id () in
       jcc_fix st 0x5 l_done;
       load_slot st 1 3;
       lea_disp b 2 5 (-64);
       mov_imm64 b 8 1L;
       lea_disp b 9 5 (-72);
       mov_rsp_imm32 b 32 0;
       let off3 = call_rip b in
       st.exts <- (off3, "WriteFile") :: st.exts;
       bind_label st l_done
   | TLinux64 ->
       load_slot st 8 2;
       mov_imm64 b 0 2L;
       cmp_rr b 8 0;
       let l_err = new_label_id () in
       let l_got = new_label_id () in
       jcc_fix st 0x4 l_err;
       mov_imm64 b 7 1L;
       jmp_fix st l_got;
       bind_label st l_err;
       mov_imm64 b 7 2L;
       bind_label st l_got;
       store_slot st 7 3; (* fd *)
       mov_imm64 b 0 1L;
       load_slot st 6 0;
       load_slot st 2 1;
       u8 b 0x0F; u8 b 0x05;
       load_slot st 8 2;
       mov_imm64 b 0 1L;
       cmp_rr b 8 0;
       let l_done = new_label_id () in
       jcc_fix st 0x5 l_done;
       mov_imm64 b 0 1L;
       load_slot st 7 3;
       lea_disp b 6 5 (-64);
       mov_imm64 b 2 1L;
       u8 b 0x0F; u8 b 0x05;
       bind_label st l_done);
  leave b; ret b;
  finish_state st

let build_exit_helper target =
  let st = state_for ~scratch_base:0 ~fname:"__x_native_exit" ~target ~kinds:[||]
      ~strtab:(Hashtbl.create 1) ~globtab:(Hashtbl.create 1) in
  let b = st.b in
  (match target with
   | TWin64 ->
       sub_rsp b 40;
       let off = call_rip b in
       st.exts <- (off, "ExitProcess") :: st.exts;
       u8 b 0x0F; u8 b 0x0B
   | TLinux64 ->
       mov_rr b 7 1;
       mov_imm64 b 0 231L;
       u8 b 0x0F; u8 b 0x05;
       u8 b 0x0F; u8 b 0x0B);
  finish_state st

let build_ctx_switch_helper () =
  let st = state_for ~scratch_base:0 ~fname:"__x_native_ctx_switch" ~target:TWin64 ~kinds:[||]
      ~strtab:(Hashtbl.create 1) ~globtab:(Hashtbl.create 1) in
  let b = st.b in
  mov_rm_r_disp b 1 0 4;
  for i = 0 to 7 do
    let reg = [| 3; 5; 6; 7; 12; 13; 14; 15 |].(i) in
    mov_rm_r_disp b 1 (8 + 8 * i) reg
  done;
  mov_rr b 0 2;
  for i = 0 to 7 do
    let reg = [| 3; 5; 6; 7; 12; 13; 14; 15 |].(i) in
    mov_r_rm_disp b reg 0 (8 + 8 * i)
  done;
  mov_r_rm_disp b 4 0 0;
  ret b;
  finish_state st

let build_trampoline_helper () =
  let st = state_for ~scratch_base:0 ~fname:"__x_native_task_trampoline" ~target:TWin64 ~kinds:[||]
      ~strtab:(Hashtbl.create 1) ~globtab:(Hashtbl.create 1) in
  let off = call_rel32 st.b in
  st.calls <- (off, "__xrt_task_main") :: st.calls;
  u8 st.b 0x0F; u8 st.b 0x0B;
  finish_state st

let build_decode_helper () =
  let st = state_for ~scratch_base:0 ~fname:"__x_native_decode_i64" ~target:TWin64 ~kinds:[||]
      ~strtab:(Hashtbl.create 1) ~globtab:(Hashtbl.create 1) in
  let b = st.b in
  mov_rr b 0 1;
  mov_rr b 2 1;
  shr_imm b 2 48;
  mov_imm64 b 10 65529L;
  cmp_rr b 2 10;
  let l_not_int = new_label_id () in
  jcc_fix st 0x5 l_not_int;
  untag_int b 0;
  ret b;
  bind_label st l_not_int;
  mov_imm64 b 10 65528L;
  cmp_rr b 2 10;
  let l_other = new_label_id () in
  jcc_fix st 0x5 l_other;
  mov_imm64 b 10 payload_mask;
  alu_rr b 0x21 0 10;
  mov_r_rm_disp b 0 0 8;
  ret b;
  bind_label st l_other;
  ret b;
  finish_state st

let build_i64_cmp_helper () =
  let st = state_for ~scratch_base:0 ~fname:"__x_native_i64_cmp" ~target:TWin64 ~kinds:[||]
      ~strtab:(Hashtbl.create 1) ~globtab:(Hashtbl.create 1) in
  let b = st.b in
  mov_rr b 8 2;
  call_name st "__x_native_decode_i64";
  mov_rr b 9 0;
  mov_rr b 1 8;
  call_name st "__x_native_decode_i64";
  cmp_rr b 9 0;
  let l_eq = new_label_id () in
  let l_lt = new_label_id () in
  let l_done = new_label_id () in
  jcc_fix st 0x4 l_eq;
  jcc_fix st 0xC l_lt;
  mov_imm64 b 0 1L;
  jmp_fix st l_done;
  bind_label st l_lt;
  mov_imm64 b 0 0xFFFFFFFFFFFFFFFFL;
  jmp_fix st l_done;
  bind_label st l_eq;
  mov_imm64 b 0 0L;
  bind_label st l_done;
  ret b;
  finish_state st

let build_ft_parts_helper () =
  let st = state_for ~scratch_base:0 ~fname:"__x_native_ft_parts" ~target:TWin64 ~kinds:[||]
      ~strtab:(Hashtbl.create 1) ~globtab:(Hashtbl.create 1) in
  let b = st.b in
  mov_rr b 9 2;
  call_name st "__x_native_decode_i64";
  xor_edx_edx b;
  mov_imm64 b 10 100L;
  div_r b 10;
  mov_imm64 b 10 116444736000000000L;
  alu_rr b 0x01 0 10;
  test_rr b 9 9;
  let l_hi = new_label_id () in
  jcc_fix st 0x5 l_hi;
  mov_imm64 b 10 0xFFFFFFFFL;
  alu_rr b 0x21 0 10;
  ret b;
  bind_label st l_hi;
  shr_imm b 0 32;
  ret b;
  finish_state st

let build_ft_to_ns_helper () =
  let st = state_for ~scratch_base:0 ~fname:"__x_native_ft_to_ns" ~target:TWin64 ~kinds:[||]
      ~strtab:(Hashtbl.create 1) ~globtab:(Hashtbl.create 1) in
  let b = st.b in
  u8 b 0x55; u8 b 0x48; u8 b 0x89; u8 b 0xE5;
  sub_rsp b 32;
  call_name st "__x_native_decode_i64";
  mov_imm64 b 10 116444736000000000L;
  alu_rr b 0x29 0 10;
  mov_imm64 b 10 100L;
  imul_rr b 0 10;
  store_slot st 0 0;
  mov_imm64 b 1 16L;
  call_name st "__x_native_alloc";
  mov_imm64 b 10 15L;
  mov_rm_r_disp b 0 0 10;
  load_slot st 10 0;
  mov_rm_r_disp b 0 8 10;
  mov_imm64 b 10 tag_ptr_bits;
  alu_rr b 0x09 0 10;
  leave b; ret b;
  finish_state st

(* Callback thunks handed to external code through _runtime_ffi_callback:
   Win64 entry (rcx, rdx, r8, r9 = raw integers) -> box the four arguments ->
   __xrt_ffi_callback_invoke(closure_raw, args_ptr) -> untag result in rax. *)
let build_ffi_thunk ~target slot =
  let strtab = Hashtbl.create 1 and globtab = Hashtbl.create 1 in
  let kinds = Array.make 4 SKUnknown in
  let fname = "__x_native_ffi_thunk_" ^ string_of_int slot in
  let st = state_for ~scratch_base:0 ~fname ~target ~kinds ~strtab ~globtab in
  let b = st.b in
  (match target with
   | TWin64 ->
       sub_rsp b 72;
       let box_store src_off dst_off =
         mov_rr b 10 src_off;
         shl_imm b 10 16;
         shr_imm b 10 16;
         mov_imm64 b 11 tag_int_bits;
         alu_rr b 0x09 10 11;
         mov_rsp_reg b dst_off 10
       in
       box_store 1 32;
       box_store 2 40;
       box_store 8 48;
       box_store 9 56;
       let off = emit_imm64_placeholder st 0 in
       st.dataaddrs <- (off, 0) :: st.dataaddrs;
       mov_r_rm_disp b 1 0 ((96 + slot) * 8);
       lea_disp b 2 4 32;
       let coff = call_rel32 b in
       st.calls <- (coff, "__xrt_ffi_callback_invoke") :: st.calls;
       shl_imm b 0 16;
       sar_imm b 0 16;
       add_rsp b 72;
       ret b
   | TLinux64 -> mov_imm64 b 0 0L; ret b);
  finish_state st

(* ---------------------------------------------------------------- program *)

let build_helper_code target =
  let fcs = [
    build_alloc_helper target;
    build_write_helper target;
    build_exit_helper target;
    build_ctx_switch_helper ();
    build_trampoline_helper ();
    build_decode_helper ();
    build_i64_cmp_helper ();
    build_ft_parts_helper ();
    build_ft_to_ns_helper ();
  ] @ List.init 32 (fun i -> build_ffi_thunk ~target i) in
  fcs

(* ---------------------------------------------------------------- PE32+ writer *)

type pe_section = {
  ps_name : string;
  ps_rva : int;
  ps_data : bytes;
  ps_char : int;
}

type import_plan = {
  ip_rva : int;
  ip_size : int;
  ip_descriptors_size : int;
  ip_ilt_offset : int;
  ip_iat_offset : int;
  ip_iat_size : int;
  ip_hint_names_offset : int;
  ip_dll_names_offset : int;
  ip_thunk_count : int;
  ip_dll_count : int;
}

let compute_import_plan import_rva imports =
  let dll_count = List.length imports in
  let descriptors_size = (dll_count + 1) * 20 in
  let ilt_offset = align_up descriptors_size 8 in
  let thunk_count =
    List.fold_left (fun acc (_, fns) -> acc + List.length fns + 1) 0 imports
  in
  let hint_names_size =
    List.fold_left
      (fun acc (_, fns) ->
         List.fold_left (fun a fn -> a + align_up (2 + String.length fn + 1) 2) acc fns)
      0 imports
  in
  let dll_names_size =
    List.fold_left (fun acc (dll, _) -> acc + String.length dll + 1) 0 imports
  in
  let thunk_bytes = thunk_count * 8 in
  let iat_offset = ilt_offset + thunk_bytes in
  let hint_names_offset = iat_offset + thunk_bytes in
  let dll_names_offset = hint_names_offset + hint_names_size in
  let size = align_up (dll_names_offset + dll_names_size) 4 in
  {
    ip_rva = import_rva;
    ip_size = size;
    ip_descriptors_size = descriptors_size;
    ip_ilt_offset = ilt_offset;
    ip_iat_offset = iat_offset;
    ip_iat_size = thunk_bytes;
    ip_hint_names_offset = hint_names_offset;
    ip_dll_names_offset = dll_names_offset;
    ip_thunk_count = thunk_count;
    ip_dll_count = dll_count;
  }

let encode_imports plan imports =
  let b = buf_create plan.ip_size in
  zeros b plan.ip_size;
  let ilt = ref plan.ip_ilt_offset in
  let iat = ref plan.ip_iat_offset in
  let hint = ref plan.ip_hint_names_offset in
  let dllc = ref plan.ip_dll_names_offset in
  List.iteri
    (fun i (dll, fns) ->
       let d = i * 20 in
       patch_u32 b d (plan.ip_rva + !ilt);
       patch_u32 b (d + 4) 0;
       patch_u32 b (d + 8) 0;
       patch_u32 b (d + 12) (plan.ip_rva + !dllc);
       patch_u32 b (d + 16) (plan.ip_rva + !iat);
       List.iter
         (fun fn ->
            let thunk_rva = plan.ip_rva + !hint in
            patch_u64 b !ilt (Int64.of_int thunk_rva);
            patch_u64 b !iat (Int64.of_int thunk_rva);
            patch_u16 b !hint 0;
            let n = String.length fn in
            for k = 0 to n - 1 do
              patch_u8 b (!hint + 2 + k) (Char.code fn.[k])
            done;
            patch_u8 b (!hint + 2 + n) 0;
            hint := !hint + align_up (2 + n + 1) 2;
            ilt := !ilt + 8;
            iat := !iat + 8)
         fns;
       ilt := !ilt + 8;
       iat := !iat + 8;
       let dn = String.length dll in
       for k = 0 to dn - 1 do
         patch_u8 b (!dllc + k) (Char.code dll.[k])
       done;
       patch_u8 b (!dllc + dn) 0;
       dllc := !dllc + dn + 1)
    imports;
  buf_contents b

let iat_rva_of plan imports sym =
  let block = ref 0 in
  let found = ref None in
  List.iter
    (fun (_, fns) ->
       List.iteri
         (fun j fn ->
            if fn = sym && !found = None then
              found := Some (plan.ip_rva + plan.ip_iat_offset + (!block + j) * 8))
         fns;
       block := !block + List.length fns + 1)
    imports;
  match !found with
  | Some r -> r
  | None -> fail "native backend: internal error: import %s not in import table" sym

let build_pe ~entry_rva ~sections ~imports ~image_base =
  let all_sections = ref sections in
  let import_plan = ref None in
  if imports <> [] then begin
    let highest =
      List.fold_left
        (fun acc s -> max acc (align_up (s.ps_rva + Bytes.length s.ps_data) 0x1000))
        0 sections
    in
    let plan = compute_import_plan highest imports in
    let data = encode_imports plan imports in
    all_sections :=
      !all_sections
      @ [ { ps_name = ".idata"; ps_rva = highest; ps_data = data; ps_char = 0x40000040 } ];
    import_plan := Some plan
  end;
  let secs = !all_sections in
  let nsec = List.length secs in
  let header_end = 64 + 4 + 20 + 240 + nsec * 40 in
  let size_of_headers = align_up header_end 0x200 in
  let cursor = ref size_of_headers in
  let plans =
    List.map
      (fun s ->
         let raw_len = Bytes.length s.ps_data in
         let raw_size = if raw_len > 0 then align_up raw_len 0x200 else 0 in
         let raw_ptr =
           if raw_size > 0 then begin
             let p = !cursor in
             cursor := !cursor + raw_size;
             p
           end else 0
         in
         (s, raw_len, raw_size, raw_ptr))
      secs
  in
  let file_size = !cursor in
  let size_of_image =
    List.fold_left
      (fun acc (s, _, _, _) -> max acc (align_up (s.ps_rva + Bytes.length s.ps_data) 0x1000))
      0 plans
  in
  let size_of_code =
    List.fold_left
      (fun acc (s, _, rs, _) -> if s.ps_char land 0x20 <> 0 then acc + rs else acc)
      0 plans
  in
  let size_of_init =
    List.fold_left
      (fun acc (s, _, rs, _) ->
         if s.ps_char land 0x20 = 0 && s.ps_char land 0x40 <> 0 then acc + rs else acc)
      0 plans
  in
  let base_of_code =
    List.fold_left
      (fun acc (s, _, _, _) -> if s.ps_char land 0x20 <> 0 then min acc s.ps_rva else acc)
      max_int plans
  in
  let out = Bytes.make file_size '\000' in
  let p8 off v = Bytes.set out off (Char.chr (v land 0xFF)) in
  let p16 off v = p8 off v; p8 (off + 1) (v lsr 8) in
  let p32 off v = p16 off v; p16 (off + 2) (v lsr 16) in
  let p64 off v =
    p32 off (Int64.to_int (Int64.logand v 0xFFFFFFFFL));
    p32 (off + 4) (Int64.to_int (Int64.shift_right_logical v 32))
  in
  (* DOS header *)
  p8 0 0x4D; p8 1 0x5A;
  p16 2 0x0090; p16 4 0x0003; p16 8 0x0004; p16 0x0C 0xFFFF;
  p16 0x10 0x00B8; p16 0x18 0x0040;
  p32 0x3C 0x40;
  (* PE signature *)
  p8 0x40 0x50; p8 0x41 0x45; p8 0x42 0; p8 0x43 0;
  (* COFF header *)
  p16 0x44 0x8664;
  p16 0x46 nsec;
  p32 0x48 0;
  p32 0x4C 0;
  p32 0x50 0;
  p16 0x54 240;
  p16 0x56 0x0022;
  (* Optional header PE32+ *)
  p16 0x58 0x20B;
  p8 0x5A 1; p8 0x5B 0;
  p32 0x5C size_of_code;
  p32 0x60 size_of_init;
  p32 0x64 0;
  p32 0x68 entry_rva;
  p32 0x6C (if base_of_code = max_int then 0 else base_of_code);
  p64 0x70 image_base;
  p32 0x78 0x1000;
  p32 0x7C 0x200;
  p16 0x80 6; p16 0x82 0; p16 0x84 0; p16 0x86 0;
  p16 0x88 6; p16 0x8A 0;
  p32 0x8C 0;
  p32 0x90 size_of_image;
  p32 0x94 size_of_headers;
  p32 0x98 0;
  p16 0x9C 3;                 (* console subsystem *)
  p16 0x9E 0x8100;
  p64 0xA0 0x4000000L;        (* stack reserve: 64 MiB for deep/large frames *)
  p64 0xA8 0x100000L;         (* stack commit: 1 MiB *)
  p64 0xB0 0x100000L;
  p64 0xB8 0x1000L;
  p32 0xC0 0;
  p32 0xC4 16;
  (match !import_plan with
   | Some plan ->
       p32 (0xC8 + 8) plan.ip_rva;
       p32 (0xC8 + 12) plan.ip_descriptors_size;
       p32 (0xC8 + 12 * 8) (plan.ip_rva + plan.ip_iat_offset);
       p32 (0xC8 + 12 * 8 + 4) plan.ip_iat_size
   | None -> ());
  (* section table *)
  let ho = ref 0x148 in
  List.iter
    (fun (s, raw_len, raw_size, raw_ptr) ->
       let n = String.length s.ps_name in
       for k = 0 to n - 1 do
         p8 (!ho + k) (Char.code s.ps_name.[k])
       done;
       p32 (!ho + 8) raw_len;
       p32 (!ho + 12) s.ps_rva;
       p32 (!ho + 16) raw_size;
       p32 (!ho + 20) raw_ptr;
       p32 (!ho + 24) 0;
       p32 (!ho + 28) 0;
       p16 (!ho + 32) 0;
       p16 (!ho + 34) 0;
       p32 (!ho + 36) s.ps_char;
       ho := !ho + 40)
    plans;
  (* raw payloads *)
  List.iter
    (fun (s, raw_len, _, raw_ptr) ->
       if raw_len > 0 then Bytes.blit s.ps_data 0 out raw_ptr raw_len)
    plans;
  out


(* ---------------------------------------------------------------- program assembly *)

let method_target name =
  match name with
  | "length" -> "__xrt_length"
  | "to_string" -> "__xrt_to_string"
  | "push" -> "__xrt_list_push"
  | "pop" -> "__xrt_list_pop"
  | "clear" -> "__xrt_m_clear"
  | "contains" -> "__xrt_m_contains"
  | "append_char" -> "__xrt_b_typed_builder_append_char"
  | "append_string" -> "__xrt_b_builder_append_string"
  | "append" -> "__xrt_m_append"
  | "append_integer" -> "__xrt_m_append_integer"
  | "append_byte" -> "__xrt_m_append_byte"
  | "keys" -> "__xrt_m_keys"
  | "values" -> "__xrt_m_values"
  | "send" -> "__xrt_channel_send"
  | "receive" -> "__xrt_channel_receive"
  | "starts_with" -> "__xrt_m_starts_with"
  | "truncate" -> "__xrt_m_truncate"
  | "split" -> "__xrt_m_split"
  | _ -> "__xrt_unsupported_method"

let intrinsic_helper_deps name =
  match name with
  | "__x_alloc" -> ["__x_native_alloc"]
  | "__x_i64_neg" | "__x_i64_not" -> ["__xrt_i64_alloc"]
  | "__x_write_stdout" | "__x_write_stderr" -> ["__x_native_write"]
  | "__x_exit" -> ["__x_native_exit"]
  | "__x_ctx_switch" -> ["__x_native_ctx_switch"]
  | "__x_trampoline_addr" -> ["__x_native_task_trampoline"]
  | "__x_i64_cmp" -> ["__x_native_i64_cmp"; "__x_native_decode_i64"]
  | "__x_ft_hi" | "__x_ft_lo" -> ["__x_native_ft_parts"; "__x_native_decode_i64"]
  | "__x_ft_to_ns" -> ["__x_native_ft_to_ns"; "__x_native_decode_i64"; "__x_native_alloc"]
  | _ -> []

let runtime_helper_deps_of_instr = function
  | ConstInt _ -> ["__xrt_i64_alloc"]
  | Binary _ -> ["__xrt_binop"; "__xrt_i64_alloc"; "__xrt_div_zero"]
  | Unary _ -> ["__xrt_unop"; "__xrt_i64_alloc"]
  | MakeRange _ -> ["__xrt_range_new"]
  | IsType _ -> ["__xrt_is_type"]
  | AsType _ -> ["__xrt_as_type"]
  | ToStringValue _ -> ["__xrt_to_string"]
  | ConcatString _ -> ["__xrt_concat_string"]
  | MakeList _ -> ["__xrt_list_new"; "__xrt_list_push"]
  | MakeMap _ -> ["__xrt_map_new"; "__xrt_map_set"]
  | MakeTuple _ -> ["__xrt_tuple_new"; "__xrt_tuple_set"]
  | IndexGet _ | TypedIndexGet _ -> ["__xrt_index_get"]
  | IndexSet _ | TypedIndexSet _ -> ["__xrt_index_set"]
  | TypedStringGet _ -> ["__xrt_string_get"]
  | TypedListLength _ -> ["__xrt_length"]
  | TypedBuilderClear _ -> ["__xrt_b_builder_clear"]
  | TypedBuilderAppendChar _ -> ["__xrt_b_typed_builder_append_char"]
  | TypedBuilderToString _ -> ["__xrt_builder_to_string"]
  | SliceGet _ -> ["__xrt_slice_get"]
  | FieldGet _ | TypedFieldGet _ | TupleGet _ -> ["__xrt_obj_get"]
  | MemberGet _ -> ["__xrt_obj_get"; "__xrt_member_get"]
  | FieldSet _ | TypedFieldSet _ -> ["__xrt_obj_set"]
  | MemberSet _ -> ["__xrt_obj_set"; "__xrt_member_set"]
  | RecordNew _ -> ["__xrt_obj_new"; "__xrt_obj_set"]
  | ChoiceNew _ -> ["__xrt_choice_singleton"; "__xrt_obj_new"; "__xrt_obj_set"]
  | ChoiceTest _ -> ["__xrt_choice_test"]
  | CallClosure _ -> ["__xrt_call_closure_names"]
  | MakeClosure _ -> ["__xrt_closure_alloc"; "__xrt_obj_set"]
  | BoxNew _ -> ["__xrt_box_new"]
  | BoxGet _ -> ["__xrt_box_get"]
  | BoxSet _ -> ["__xrt_box_set"]
  | ChannelNew _ -> ["__xrt_channel_new"]
  | ChannelSend _ -> ["__xrt_channel_send"]
  | ChannelReceive _ -> ["__xrt_channel_receive"]
  | Builtin (_, name, _) ->
      if String.length name >= 4 && String.sub name 0 4 = "__x_" then
        intrinsic_helper_deps name
      else
        (match runtime_builtin_target name with
         | Some fn -> [ fn ]
         | None -> [])
  | IterNew _ -> ["__xrt_iter_new"]
  | IterStep _ -> ["__xrt_iter_next"; "__xrt_iter_key"; "__xrt_iter_value"]
  | Fail _ -> ["__xrt_b_fail"]
  | MethodCall (_, _, name, _) ->
      [ method_target name; "__xrt_m_unsupported"; "__xrt_obj_get";
        "__xrt_call_closure_names" ]
  | _ -> []

let call_targets_of_instr = function
  | Call (_, name, _) -> [name]
  | MakeClosure (_, name, _) -> [name]
  | _ -> []

let is_runtime_prefix n =
  (String.length n >= 6 && String.sub n 0 6 = "__xrt_")
  || (String.length n >= 11 && String.sub n 0 11 = "__x_native_")

let compile_program_target (target : target) (prog : program) : bytes * int =
  if prog.global_asm <> [] then fail "native backend: global_asm is not supported";
  let rt_prog = load_runtime_program target in
  let all_funcs : (string, func) Hashtbl.t = Hashtbl.create 256 in
  List.iter (fun f -> Hashtbl.replace all_funcs f.xname f) prog.functions;
  List.iter (fun f -> Hashtbl.replace all_funcs f.xname f) rt_prog.functions;
  (* record field-name -> unique index *)
  let field_counts : (string, int) Hashtbl.t = Hashtbl.create 32 in
  let field_index : (string, int) Hashtbl.t = Hashtbl.create 32 in
  List.iter
    (fun r ->
       List.iteri
         (fun i f ->
            let prev = match Hashtbl.find_opt field_counts f with Some n -> n | None -> 0 in
            Hashtbl.replace field_counts f (prev + 1);
            Hashtbl.replace field_index f i)
         r.rm_fields)
    prog.records;
  let unique_fields : (string, int) Hashtbl.t = Hashtbl.create 32 in
  Hashtbl.iter (fun f n -> if n = 1 then Hashtbl.replace unique_fields f (Hashtbl.find field_index f)) field_counts;
  records_fields_global := unique_fields;
  let field_cands : (string, (int * int) list) Hashtbl.t = Hashtbl.create 32 in
  List.iter
    (fun r ->
       List.iteri
         (fun i f ->
            let prev = match Hashtbl.find_opt field_cands f with Some xs -> xs | None -> [] in
            Hashtbl.replace field_cands f (prev @ [ (r.rm_id, i) ]))
         r.rm_fields)
    prog.records;
  records_field_candidates := field_cands;
  let choice_fields : ((int * int), string list) Hashtbl.t = Hashtbl.create 16 in
  List.iter
    (fun c ->
       List.iter
         (fun v -> Hashtbl.replace choice_fields (c.cm_id, v.vm_id) v.vm_fields)
         c.cm_variants)
    prog.choices;
  choice_field_table := choice_fields;

  let init_func =
    if prog.init_body = [] then None
    else
      Some
        {
          xname = "__x_native_init"; xparams = []; xnslots = prog.init_slots;
          xbody = prog.init_body; xpos = { Ast.line = 0; col = 0 };
          xslot_kinds = [||]; xret_kind = SKUnknown; xcapture_count = 0;
          xparam_names = []; xnaked = false;
        }
  in
  let user_funcs = prog.functions @ (match init_func with Some f -> [f] | None -> []) in
  let user_names = Hashtbl.create 64 in
  List.iter (fun f -> Hashtbl.replace user_names f.xname ()) user_funcs;

  (* EmitMetadata closure target names and keys. *)
  Hashtbl.clear closure_meta_table;
  let closure_targets = Hashtbl.create 16 in
  let scan_syntax f =
    List.iter
      (function
        | MakeClosure (_, name, _) ->
            Hashtbl.replace closure_targets name ();
            (match Hashtbl.find_opt all_funcs name with
             | Some tf ->
                 let cap = tf.xcapture_count in
                 let ntotal = List.length tf.xparams in
                 let nparams = max 0 (ntotal - cap) in
                 let names = tf.xparam_names in
                 let key = String.concat "" (List.map (fun s -> s ^ "\000") names) in
                 Hashtbl.replace closure_meta_table name (nparams, key)
             | None -> fail "native backend: closure target %s not found" name)
        | _ -> ())
      f.xbody
  in
  List.iter scan_syntax user_funcs;
  List.iter scan_syntax rt_prog.functions;

  (* Required functions fixpoint. *)
  let needed_rt : (string, unit) Hashtbl.t = Hashtbl.create 128 in
  let needed_helpers : (string, unit) Hashtbl.t = Hashtbl.create 32 in
  let queue : string list ref = ref [] in
  let enqueue_rt name =
    if is_runtime_prefix name && not (Hashtbl.mem needed_rt name) && Hashtbl.mem all_funcs name then begin
      Hashtbl.add needed_rt name ();
      queue := name :: !queue
    end
  in
  let rec add_helper name =
    if not (Hashtbl.mem needed_helpers name) then begin
      Hashtbl.add needed_helpers name ();
      match name with
      | "__x_native_task_trampoline" -> enqueue_rt "__xrt_task_main"
      | "__x_native_ft_to_ns" ->
          add_helper "__x_native_decode_i64"; add_helper "__x_native_alloc"
      | "__x_native_i64_cmp" | "__x_native_ft_parts" -> add_helper "__x_native_decode_i64"
      | "__x_native_ffi_thunk_addr" ->
          for i = 0 to 31 do
            add_helper ("__x_native_ffi_thunk_" ^ string_of_int i)
          done;
          enqueue_rt "__xrt_ffi_callback_invoke"
      | _ -> ()
    end
  in
  let scan_func_body f =
    List.iter
      (fun ins ->
         List.iter enqueue_rt (runtime_helper_deps_of_instr ins);
         List.iter (fun n ->
             if Hashtbl.mem all_funcs n && not (Hashtbl.mem user_names n) then enqueue_rt n;
             if n = "__x_native_ffi_thunk_addr" then add_helper n)
           (call_targets_of_instr ins);
         match ins with
         | Builtin (_, name, _) when String.length name >= 4 && String.sub name 0 4 = "__x_" ->
             List.iter add_helper (intrinsic_helper_deps name)
         | _ -> ())
      f.xbody
  in
  List.iter scan_func_body user_funcs;
  enqueue_rt "__xrt_boot";
  enqueue_rt "__xrt_unhandled";
  List.iter
    (fun name ->
       match Hashtbl.find_opt closure_targets name with
       | Some () ->
           if Hashtbl.mem all_funcs name && not (Hashtbl.mem user_names name) then enqueue_rt name
       | None -> ())
    (Hashtbl.fold (fun k _ acc -> k :: acc) closure_targets []);
  while !queue <> [] do
    let name = List.hd !queue in
    queue := List.tl !queue;
    match Hashtbl.find_opt all_funcs name with
    | Some f -> scan_func_body f
    | None -> ()
  done;

  (* Build the string table for all compiled bodies plus generated keys. *)
  let strtab = Hashtbl.create 128 in
  let rdata = buf_create 512 in
  let add_string s =
    if not (Hashtbl.mem strtab s) then begin
      while rdata.len mod 8 <> 0 do u8 rdata 0 done;
      let off = rdata.len in
      let ascii = ref true in
      String.iter (fun c -> if Char.code c >= 128 then ascii := false) s;
      u64 rdata (if !ascii then Int64.logor 1L (Int64.shift_left 1L 40) else 1L);
      u64 rdata (Int64.of_int (String.length s));
      raw rdata s;
      u8 rdata 0;
      Hashtbl.add strtab s off
    end
  in
  let add_strings_of_func f =
    List.iter
      (function
        | ConstString (_, s) -> add_string s
        | Fail msg -> add_string msg
        | CallClosure (_, _, args) ->
            let key = String.concat "" (List.map (fun (n, _) ->
              match n with None -> "\000" | Some s -> s ^ "\000") args) in
            add_string key
        | MakeClosure (_, name, _) ->
            (match Hashtbl.find_opt closure_meta_table name with
             | Some (_, key) -> add_string key
             | None -> ())
        | MemberGet (_, _, name) | MemberSet (_, name, _) -> add_string name
        | MethodCall (_, _, name, _) -> add_string name
        | _ -> ())
      f.xbody
  in
  List.iter add_strings_of_func user_funcs;
  List.iter
    (fun name ->
       match Hashtbl.find_opt all_funcs name with Some f -> add_strings_of_func f | None -> ())
    (Hashtbl.fold (fun k _ acc -> k :: acc) needed_rt []);
  add_string "";

  (* Compile functions. *)
  let globtab = Hashtbl.create 16 in
  List.iteri (fun i g -> Hashtbl.replace globtab g i) prog.globals;
  let compiled : fcode list ref = ref [] in
  let add_fc fc = compiled := fc :: !compiled in
  List.iter (fun f ->
    let fc = compile_function ~strtab ~globtab ~target f in
    add_fc fc) user_funcs;
  List.iter
    (fun name ->
       match Hashtbl.find_opt all_funcs name with
       | Some f ->
           let f =
             if String.length name >= 6 && String.sub name 0 6 = "__xrt_" then
               { f with xbody = List.map (function JumpIfThrow _ -> Nop | i -> i) f.xbody }
             else f
           in
           add_fc (compile_function ~strtab ~globtab ~target f)
       | None -> ())
    (List.sort String.compare (Hashtbl.fold (fun k _ acc -> k :: acc) needed_rt []));
  List.iter
    (fun name ->
       match Hashtbl.find_opt all_funcs name with
       | Some tf ->
           add_fc (compile_wrapper ~strtab ~globtab ~target ~target_f:tf ~wrapper_name:("__x_native_wrap_" ^ name) ())
       | None -> ())
    (List.sort String.compare (Hashtbl.fold (fun k _ acc -> k :: acc) closure_targets []));
  Hashtbl.replace needed_helpers "__x_native_exit" ();
  let helpers = build_helper_code target in
  List.iter
    (fun fc -> if Hashtbl.mem needed_helpers fc.fc_name then add_fc fc)
    helpers;
  let all_fcs = List.rev !compiled in

  (* Assemble text and entry stub. *)
  let text = buf_create 4096 in
  let func_offsets : (string, int) Hashtbl.t = Hashtbl.create 256 in
  let all_calls = ref [] in
  let all_exts = ref [] in
  let all_strs = ref [] in
  let all_globs = ref [] in
  let all_symtags = ref [] in
  let all_dataaddrs = ref [] in
  let all_datatags = ref [] in
  List.iter
    (fun fc ->
       let base = text.len in
       Hashtbl.replace func_offsets fc.fc_name base;
       raw text (Bytes.to_string fc.fc_bytes);
       List.iter (fun (off, n) -> all_calls := (base + off, n) :: !all_calls) fc.fc_calls;
       List.iter (fun (off, s) -> all_exts := (base + off, s) :: !all_exts) fc.fc_exts;
       List.iter (fun (off, s) -> all_strs := (base + off, s) :: !all_strs) fc.fc_strs;
       List.iter (fun (off, gi) -> all_globs := (base + off, gi) :: !all_globs) fc.fc_globs;
       List.iter (fun (off, s) -> all_symtags := (base + off, s) :: !all_symtags) fc.fc_symtags;
       List.iter (fun (off, d) -> all_dataaddrs := (base + off, d) :: !all_dataaddrs) fc.fc_dataaddrs;
       List.iter (fun (off, d) -> all_datatags := (base + off, d) :: !all_datatags) fc.fc_datatags)
    all_fcs;
  (match Sys.getenv_opt "X_NATIVE_RT_DEBUG" with
   | Some _ ->
       Hashtbl.iter (fun name off -> Printf.eprintf "native-off %s 0x%x\n" name off) func_offsets;
       List.iter (fun (off, name) -> Printf.eprintf "native-sym %s 0x%x\n" name off) !all_symtags;
       List.iter (fun (off, s) -> Printf.eprintf "native-str %S 0x%x\n" s off) !all_strs
   | None -> ());
  let stub_off = text.len in
  (match target with
   | TWin64 ->
       sub_rsp text 40;
       (let off = call_rel32 text in all_calls := (off, "__xrt_boot") :: !all_calls);
       (match init_func with Some _ -> let off = call_rel32 text in all_calls := (off, "__x_native_init") :: !all_calls | None -> ());
       (let off = call_rel32 text in all_calls := (off, prog.main_name) :: !all_calls);
       mov_rsp_reg text 32 0;
       (let off = call_rel32 text in all_calls := (off, "__xrt_unhandled") :: !all_calls);
       (* ExitProcess(0): a returning PE entry point only exits the main thread,
          so lingering Win32 thread-pool workers would keep the process alive. *)
       alu_rr text 0x31 1 1;
       (let off = call_rel32 text in all_calls := (off, "__x_native_exit") :: !all_calls);
       u8 text 0x0F; u8 text 0x0B
   | TLinux64 ->
       (let off = call_rel32 text in all_calls := (off, "__xrt_boot") :: !all_calls);
       (match init_func with Some _ -> let off = call_rel32 text in all_calls := (off, "__x_native_init") :: !all_calls | None -> ());
       (let off = call_rel32 text in all_calls := (off, prog.main_name) :: !all_calls);
       sub_rsp text 16;
       mov_rsp_reg text 0 0;
       (let off = call_rel32 text in all_calls := (off, "__xrt_unhandled") :: !all_calls);
       mov_r_rsp text 0 7;
       add_rsp text 16;
       mov_imm64 text 0 231L;
       u8 text 0x0F; u8 text 0x05;
       u8 text 0x0F; u8 text 0x0B);
  let text_len = text.len in
  let nglobals = List.length prog.globals in
  let data_size = 1024 + nglobals * 8 in
  let text_rva = 0x1000 in
  let rdata_rva = if rdata.len > 0 then align_up (text_rva + text_len) 0x1000 else 0 in
  let after_rdata = if rdata.len > 0 then rdata_rva + align_up rdata.len 0x1000 else text_rva + text_len in
  let data_rva = align_up after_rdata 0x1000 in
  let after_data = data_rva + align_up data_size 0x1000 in
  let image_base, entry_addr =
    match target with
    | TWin64 -> (0x140000000L, text_rva + stub_off)
    | TLinux64 -> (0x400000L, 0x400000 + text_rva + stub_off)
  in
  let resolve_call name =
    match Hashtbl.find_opt func_offsets name with
    | Some t -> t
    | None -> fail "native backend: call to undefined function %s" name
  in
  (* patch calls and symbols *)
  List.iter
    (fun (off, name) -> let t = resolve_call name in patch_u32 text off (t - (off + 4)))
    !all_calls;
  List.iter
    (fun (off, s) ->
       match Hashtbl.find_opt strtab s with
       | Some so -> patch_u64 text off (Int64.logor tag_ptr_bits (Int64.add image_base (Int64.of_int (rdata_rva + so))))
       | None -> fail "native backend: missing string %s" s)
    !all_strs;
  List.iter
    (fun (off, gi) ->
       patch_u64 text off (Int64.add image_base (Int64.of_int (data_rva + 1024 + gi * 8))))
    !all_globs;
  List.iter
    (fun (off, name) ->
       let t = resolve_call name in
       patch_u64 text off (Int64.logor tag_int_bits (Int64.add image_base (Int64.of_int (text_rva + t)))))
    !all_symtags;
  List.iter
    (fun (off, d) ->
       patch_u64 text off (Int64.add image_base (Int64.of_int (data_rva + d))))
    !all_dataaddrs;
  List.iter
    (fun (off, d) ->
       patch_u64 text off (Int64.logor tag_int_bits (Int64.add image_base (Int64.of_int (data_rva + d)))))
    !all_datatags;
  let rdata_bytes = buf_contents rdata in
  let data_bytes = Bytes.make data_size '\000' in
  match target with
  | TWin64 ->
      let import_names =
        List.fold_left
          (fun acc (_, sym) -> if List.mem sym acc then acc else acc @ [ sym ])
          [] (List.rev !all_exts)
      in
      let imports = if import_names = [] then [] else [ ("kernel32.dll", import_names) ] in
      let idata_rva = align_up after_data 0x1000 in
      let plan = if imports = [] then None else Some (compute_import_plan idata_rva imports) in
      (match plan with
       | Some plan ->
           List.iter
             (fun (off, sym) ->
                let iat = iat_rva_of plan imports sym in
                let disp = iat - (text_rva + off + 4) in
                patch_u32 text off disp)
             !all_exts
       | None -> ());
      let sections = ref [
        { ps_name = ".text"; ps_rva = text_rva; ps_data = buf_contents text; ps_char = 0x60000020 };
      ] in
      if rdata.len > 0 then
        sections := !sections @ [ { ps_name = ".rdata"; ps_rva = rdata_rva; ps_data = rdata_bytes; ps_char = 0x40000040 } ];
      sections := !sections @ [ { ps_name = ".data"; ps_rva = data_rva; ps_data = data_bytes; ps_char = 0xC0000040 } ];
      (build_pe ~entry_rva:entry_addr ~sections:!sections ~imports ~image_base, entry_addr)
  | TLinux64 ->
      if !all_exts <> [] then fail "native backend: ELF target cannot use Win32 imports";
      let file_size = data_rva + align_up data_size 0x1000 in
      let out = Bytes.make file_size '\000' in
      let p8 off v = Bytes.set out off (Char.chr (v land 0xFF)) in
      let p16 off v = p8 off v; p8 (off+1) (v lsr 8) in
      let p32 off v = p16 off v; p16 (off+2) (v lsr 16) in
      let p64 off v =
        p32 off (v land 0xFFFFFFFF);
        p32 (off+4) ((v asr 32) land 0xFFFFFFFF)
      in
      let base_i = 0x400000 in
      p8 0 0x7F; p8 1 0x45; p8 2 0x4C; p8 3 0x46;
      p8 4 2; p8 5 1; p8 6 1; p8 7 0;
      p16 16 2; p16 18 62; p32 20 1;
      p64 24 (base_i + text_rva + stub_off);
      p64 32 64; p64 40 0; p32 48 0;
      p16 52 64; p16 54 56; p16 56 2;
      p16 58 64; p16 60 0; p16 62 0;
      (* segment 0: RX headers+text+rdata up to data_rva *)
      let po = 64 in
      p32 po 1; p32 (po+4) 5;
      p64 (po+8) 0; p64 (po+16) base_i; p64 (po+24) base_i;
      p64 (po+32) data_rva; p64 (po+40) data_rva;
      p64 (po+48) 0x1000;
      (* segment 1: RW data *)
      let po2 = 64 + 56 in
      p32 po2 1; p32 (po2+4) 6;
      p64 (po2+8) data_rva;
      p64 (po2+16) (base_i + data_rva);
      p64 (po2+24) (base_i + data_rva);
      p64 (po2+32) data_size;
      p64 (po2+40) data_size;
      p64 (po2+48) 0x1000;
      let text_bytes = buf_contents text in
      Bytes.blit text_bytes 0 out text_rva (Bytes.length text_bytes);
      if rdata.len > 0 then Bytes.blit rdata_bytes 0 out rdata_rva (Bytes.length rdata_bytes);
      Bytes.blit data_bytes 0 out data_rva (Bytes.length data_bytes);
      (out, 0x400000 + text_rva + stub_off)

let compile_program ?(target = host_target) (prog : program) : bytes * int =
  compile_program_target target prog

