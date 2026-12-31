(* x86_64 machine-code encoder for the stage0 native backend.

   Port of compiler/stage1/src/stage1_x64_asm.x (buffer, REX/ModRM, labels,
   rel32 fixups) plus the additional encodings the stage1_native lowering
   uses (SSE2 scalar double, setcc/movzx, shifts, idiv, ...).

   Everything here is deterministic: the same calls always append the same
   bytes, and label displacements are resolved purely from buffer offsets.
   The encoder is dependency-free (no assembler, no C compiler).

   Register model: 0 rax, 1 rcx, 2 rdx, 3 rbx, 4 rsp, 5 rbp, 6 rsi, 7 rdi,
   8..15 r8..r15.  8-bit operations on codes 4..7 always emit a REX prefix so
   they mean spl/bpl/sil/dil rather than ah/ch/dh/bh.

   Memory addressing: [base + disp] only (disp0/disp8/disp32 chosen
   automatically; SIB is emitted for rsp/r12; rbp/r13 with disp 0 use the
   disp8 form).  Labels are strings; `finish` patches every rel32 fixup once
   all labels are bound and reports unknown labels as Error. *)

type t = {
  mutable code : bytes;
  mutable len : int;
  labels : (string, int) Hashtbl.t;
  mutable fixups : (string * int) list; (* label name, offset of rel32 field *)
}

exception Asm_error of string

let fail fmt = Printf.ksprintf (fun s -> raise (Asm_error s)) fmt

let create ?(capacity = 256) () =
  {
    code = Bytes.create (max 16 capacity);
    len = 0;
    labels = Hashtbl.create 32;
    fixups = [];
  }

let length t = t.len

let ensure t extra =
  let need = t.len + extra in
  if need > Bytes.length t.code then begin
    let cap = ref (Bytes.length t.code * 2) in
    while !cap < need do cap := !cap * 2 done;
    let nd = Bytes.create !cap in
    Bytes.blit t.code 0 nd 0 t.len;
    t.code <- nd
  end

let emit_byte t v =
  ensure t 1;
  Bytes.set t.code t.len (Char.chr (v land 0xFF));
  t.len <- t.len + 1

let emit_u16 t v =
  emit_byte t v;
  emit_byte t (v lsr 8)

let emit_u32 t v =
  emit_byte t v;
  emit_byte t (v lsr 8);
  emit_byte t (v lsr 16);
  emit_byte t (v lsr 24)

let emit_u64 t (v : int64) =
  emit_u32 t (Int64.to_int (Int64.logand v 0xFFFFFFFFL));
  emit_u32 t (Int64.to_int (Int64.shift_right_logical v 32))

let emit_bytes t (b : bytes) =
  let n = Bytes.length b in
  ensure t n;
  Bytes.blit b 0 t.code t.len n;
  t.len <- t.len + n

let patch_u32 t off v =
  if off < 0 || off + 4 > t.len then fail "patch_u32 out of range: %d" off;
  Bytes.set t.code off (Char.chr (v land 0xFF));
  Bytes.set t.code (off + 1) (Char.chr ((v lsr 8) land 0xFF));
  Bytes.set t.code (off + 2) (Char.chr ((v lsr 16) land 0xFF));
  Bytes.set t.code (off + 3) (Char.chr ((v lsr 24) land 0xFF))

(* ---------------------------------------------------------------- registers *)

type reg = int

let rax = 0
let rcx = 1
let rdx = 2
let rbx = 3
let rsp = 4
let rbp = 5
let rsi = 6
let rdi = 7
let r8 = 8
let r9 = 9
let r10 = 10
let r11 = 11
let r12 = 12
let r13 = 13
let r14 = 14
let r15 = 15

(* Condition codes (low nibble of 0F 8x / 0F 9x). *)
type cc = int

let cc_o = 0x0
let cc_no = 0x1
let cc_b = 0x2
let cc_ae = 0x3
let cc_e = 0x4
let cc_ne = 0x5
let cc_be = 0x6
let cc_a = 0x7
let cc_s = 0x8
let cc_ns = 0x9
let cc_p = 0xA
let cc_np = 0xB
let cc_l = 0xC
let cc_ge = 0xD
let cc_le = 0xE
let cc_g = 0xF

type width = W8 | W16 | W32 | W64

(* ---------------------------------------------------------------- prefixes *)

(* REX prefix: 0100 W R X B.  Emitted when any bit is set or [force] is true
   (8-bit operations on spl/bpl/sil/dil need the bare 0x40 prefix). *)
let rex ?(force = false) t ~w ~r ~x ~b =
  let v =
    0x40 lor (if w then 8 else 0) lor (if r then 4 else 0)
    lor (if x then 2 else 0) lor (if b then 1 else 0)
  in
  if force || v <> 0x40 then emit_byte t v

let modrm t mod_ reg rm =
  emit_byte t ((mod_ lsl 6) lor ((reg land 7) lsl 3) lor (rm land 7))

(* [base + disp] memory operand with [reg] in the ModRM.reg field. *)
let mem_modrm t ~reg ~base ~disp =
  let b3 = base land 7 in
  let need_sib = b3 = 4 in
  if disp = 0 && b3 <> 5 then begin
    modrm t 0 reg base;
    if need_sib then emit_byte t 0x24
  end
  else if disp >= -128 && disp <= 127 then begin
    modrm t 1 reg base;
    if need_sib then emit_byte t 0x24;
    emit_byte t (disp land 0xFF)
  end
  else begin
    modrm t 2 reg base;
    if need_sib then emit_byte t 0x24;
    emit_u32 t disp
  end

(* 64-bit memory operand [rbp + disp] with reg in ModRM.reg (slot access). *)
let rbp_mem t opcode reg disp =
  rex t ~w:true ~r:(reg >= 8) ~x:false ~b:false;
  emit_byte t opcode;
  if disp >= -128 && disp <= 127 then begin
    modrm t 1 reg rbp;
    emit_byte t (disp land 0xFF)
  end
  else begin
    modrm t 2 reg rbp;
    emit_u32 t disp
  end

(* ---------------------------------------------------------------- labels *)

let label t name =
  if Hashtbl.mem t.labels name then fail "duplicate label %s" name;
  Hashtbl.add t.labels name t.len

let rel32_placeholder t =
  let off = t.len in
  emit_u32 t 0;
  off

let jmp t name =
  emit_byte t 0xE9;
  let off = rel32_placeholder t in
  t.fixups <- (name, off) :: t.fixups

let jcc t cc name =
  emit_byte t 0x0F;
  emit_byte t (0x80 + cc);
  let off = rel32_placeholder t in
  t.fixups <- (name, off) :: t.fixups

let call_label t name =
  emit_byte t 0xE8;
  let off = rel32_placeholder t in
  t.fixups <- (name, off) :: t.fixups

(* Resolves every rel32 fixup against the bound labels.  Never mutates the
   buffer on error: unknown labels are reported before any patch. *)
let finish t =
  let missing =
    List.filter (fun (name, _) -> not (Hashtbl.mem t.labels name)) t.fixups
  in
  match missing with
  | (name, _) :: _ -> Error (Printf.sprintf "undefined label %s" name)
  | [] ->
      List.iter
        (fun (name, off) ->
           let target = Hashtbl.find t.labels name in
           patch_u32 t off (target - (off + 4)))
        t.fixups;
      Ok (Bytes.sub t.code 0 t.len)

let finish_exn t =
  match finish t with Ok b -> b | Error msg -> fail "%s" msg

(* ---------------------------------------------------------------- stack / control *)

let push t reg =
  if reg >= 8 then emit_byte t 0x41;
  emit_byte t (0x50 + (reg land 7))

let pop t reg =
  if reg >= 8 then emit_byte t 0x41;
  emit_byte t (0x58 + (reg land 7))

let ret t = emit_byte t 0xC3
let leave t = emit_byte t 0xC9
let nop t = emit_byte t 0x90
let syscall t = emit_byte t 0x0F; emit_byte t 0x05
let ud2 t = emit_byte t 0x0F; emit_byte t 0x0B
let xor_eax_eax t = emit_byte t 0x31; emit_byte t 0xC0
let cqo t = emit_byte t 0x48; emit_byte t 0x99

let sub_rsp t amount =
  if amount <= 127 then begin
    emit_byte t 0x48; emit_byte t 0x83; emit_byte t 0xEC; emit_byte t (amount land 0xFF)
  end
  else begin
    emit_byte t 0x48; emit_byte t 0x81; emit_byte t 0xEC; emit_u32 t amount
  end

let add_rsp t amount =
  if amount <= 127 then begin
    emit_byte t 0x48; emit_byte t 0x83; emit_byte t 0xC4; emit_byte t (amount land 0xFF)
  end
  else begin
    emit_byte t 0x48; emit_byte t 0x81; emit_byte t 0xC4; emit_u32 t amount
  end

(* push rbp; mov rbp, rsp; sub rsp, frame_size (omitted when 0). *)
let prologue t frame_size =
  emit_byte t 0x55;
  emit_byte t 0x48; emit_byte t 0x89; emit_byte t 0xE5;
  if frame_size > 0 then sub_rsp t frame_size

(* leave; ret *)
let epilogue t = emit_byte t 0xC9; emit_byte t 0xC3

(* ---------------------------------------------------------------- moves *)

(* mov dst, src (64-bit, 0x89 /r). *)
let mov_rr t dst src =
  rex t ~w:true ~r:(src >= 8) ~x:false ~b:(dst >= 8);
  emit_byte t 0x89;
  modrm t 3 src dst

(* mov reg, imm64 (REX.W B8+rd). *)
let mov_ri64 t reg (v : int64) =
  rex t ~w:true ~r:false ~x:false ~b:(reg >= 8);
  emit_byte t (0xB8 + (reg land 7));
  emit_u64 t v

let mov_ri t reg (v : int) = mov_ri64 t reg (Int64.of_int v)

(* mov r32, imm32 (zero-extends into the 64-bit register). *)
let mov_r32_imm32 t reg v =
  if reg >= 8 then emit_byte t 0x41;
  emit_byte t (0xB8 + (reg land 7));
  emit_u32 t v

(* mov r64, [base + disp] *)
let mov_rm t dst base disp =
  rex t ~w:true ~r:(dst >= 8) ~x:false ~b:(base >= 8);
  emit_byte t 0x8B;
  mem_modrm t ~reg:dst ~base ~disp

(* mov [base + disp], r64 *)
let mov_mr t base disp src =
  rex t ~w:true ~r:(src >= 8) ~x:false ~b:(base >= 8);
  emit_byte t 0x89;
  mem_modrm t ~reg:src ~base ~disp

(* Width-aware load/store: mov r, [base+disp] / mov [base+disp], r. *)
let mov_rm_w t width dst base disp =
  (match width with W16 -> emit_byte t 0x66 | _ -> ());
  let w = width = W64 in
  let force = width = W8 && dst >= 4 && dst <= 7 in
  rex t ~force ~w ~r:(dst >= 8) ~x:false ~b:(base >= 8);
  emit_byte t (match width with W8 -> 0x8A | _ -> 0x8B);
  mem_modrm t ~reg:dst ~base ~disp

let mov_mr_w t width base disp src =
  (match width with W16 -> emit_byte t 0x66 | _ -> ());
  let w = width = W64 in
  let force = width = W8 && src >= 4 && src <= 7 in
  rex t ~force ~w ~r:(src >= 8) ~x:false ~b:(base >= 8);
  emit_byte t (match width with W8 -> 0x88 | _ -> 0x89);
  mem_modrm t ~reg:src ~base ~disp

(* lea dst, [base + disp] *)
let lea t dst base disp =
  rex t ~w:true ~r:(dst >= 8) ~x:false ~b:(base >= 8);
  emit_byte t 0x8D;
  mem_modrm t ~reg:dst ~base ~disp

(* mov r64, [base] / mov [base], r64 (base must not be rsp/rbp/r12/r13). *)
let mov_r64_deref t dst base =
  rex t ~w:true ~r:(dst >= 8) ~x:false ~b:(base >= 8);
  emit_byte t 0x8B;
  modrm t 0 dst base

let store_r64_deref t base src =
  rex t ~w:true ~r:(src >= 8) ~x:false ~b:(base >= 8);
  emit_byte t 0x89;
  modrm t 0 src base

(* mov byte ptr [base], src8 (base must not be rsp/rbp/r12/r13). *)
let store_byte_base t base src =
  rex t ~force:(src >= 4 && src <= 7) ~w:false ~r:(src >= 8) ~x:false ~b:(base >= 8);
  emit_byte t 0x88;
  modrm t 0 src base

(* movzx r32, byte ptr [base + disp] (disp 0..127). *)
let movzx_byte_base_disp t dst base disp =
  if dst >= 8 || base >= 8 then
    rex t ~w:false ~r:(dst >= 8) ~x:false ~b:(base >= 8);
  emit_byte t 0x0F;
  emit_byte t 0xB6;
  if disp = 0 then modrm t 0 dst base
  else begin
    modrm t 1 dst base;
    emit_byte t (disp land 0xFF)
  end

(* movzx r32, byte ptr [base + index] (scale 1, SIB). *)
let movzx_byte_base_index t dst base index =
  rex t ~w:false ~r:(dst >= 8) ~x:(index >= 8) ~b:(base >= 8);
  emit_byte t 0x0F;
  emit_byte t 0xB6;
  modrm t 0 dst 4;
  emit_byte t (((index land 7) lsl 3) lor (base land 7))

(* ---------------------------------------------------------------- ALU *)

(* op dst, src (64-bit r/m64,r64 form: opcode = 01 add, 29 sub, 21 and, 09 or,
   31 xor, 39 cmp, 85 test). *)
let alu_rr t opcode dst src =
  rex t ~w:true ~r:(src >= 8) ~x:false ~b:(dst >= 8);
  emit_byte t opcode;
  modrm t 3 src dst

let add_rr t dst src = alu_rr t 0x01 dst src
let sub_rr t dst src = alu_rr t 0x29 dst src
let and_rr t dst src = alu_rr t 0x21 dst src
let or_rr t dst src = alu_rr t 0x09 dst src
let xor_rr t dst src = alu_rr t 0x31 dst src
let cmp_rr t dst src = alu_rr t 0x39 dst src
let test_rr t dst src = alu_rr t 0x85 dst src

(* REX.W 83 /digit ib: 64-bit ALU with sign-extended imm8.
   digit: 0 add, 1 or, 4 and, 5 sub, 6 xor, 7 cmp. *)
let alu64_imm8 t digit reg v =
  rex t ~w:true ~r:false ~x:false ~b:(reg >= 8);
  emit_byte t 0x83;
  modrm t 3 digit reg;
  emit_byte t (v land 0xFF)

(* REX.W 81 /digit id: 64-bit ALU with sign-extended imm32. *)
let alu64_imm32 t digit reg v =
  rex t ~w:true ~r:false ~x:false ~b:(reg >= 8);
  emit_byte t 0x81;
  modrm t 3 digit reg;
  emit_u32 t v

(* 81 /digit id: 32-bit ALU with imm32 (zero-extends the result into r64). *)
let alu32_imm32 t digit reg v =
  if reg >= 8 then emit_byte t 0x41;
  emit_byte t 0x81;
  modrm t 3 digit reg;
  emit_u32 t v

(* 64-bit ALU with imm: imm8 form when it fits in -128..127. *)
let alu_ri t digit reg v =
  if v >= -128 && v <= 127 then alu64_imm8 t digit reg v
  else alu64_imm32 t digit reg v

let add_ri t reg v = alu_ri t 0 reg v
let sub_ri t reg v = alu_ri t 5 reg v
let and_ri t reg v = alu_ri t 4 reg v
let or_ri t reg v = alu_ri t 1 reg v
let xor_ri t reg v = alu_ri t 6 reg v
let cmp_ri t reg v = alu_ri t 7 reg v

(* REX.W F7 /0 id: test r64, imm32 (sign-extended). *)
let test_ri t reg v =
  rex t ~w:true ~r:false ~x:false ~b:(reg >= 8);
  emit_byte t 0xF7;
  modrm t 3 0 reg;
  emit_u32 t v

(* imul dst, src (64-bit, REX.W 0F AF /r). *)
let imul_rr t dst src =
  rex t ~w:true ~r:(dst >= 8) ~x:false ~b:(src >= 8);
  emit_byte t 0x0F;
  emit_byte t 0xAF;
  modrm t 3 dst src

(* imul dst, src, imm (64-bit, REX.W 69 /r id or 6B /r ib). *)
let imul_rri t dst src v =
  rex t ~w:true ~r:(dst >= 8) ~x:false ~b:(src >= 8);
  if v >= -128 && v <= 127 then begin
    emit_byte t 0x6B;
    modrm t 3 dst src;
    emit_byte t (v land 0xFF)
  end
  else begin
    emit_byte t 0x69;
    modrm t 3 dst src;
    emit_u32 t v
  end

(* REX.W F7 /digit on reg: digit 2 = not, digit 3 = neg, digit 7 = idiv. *)
let unary_f7 t digit reg =
  rex t ~w:true ~r:false ~x:false ~b:(reg >= 8);
  emit_byte t 0xF7;
  modrm t 3 digit reg

let not_r t reg = unary_f7 t 2 reg
let neg_r t reg = unary_f7 t 3 reg
let idiv_r t reg = unary_f7 t 7 reg

(* REX.W C1 /digit ib: 64-bit shift by imm8.  digit 4 = shl, 5 = shr, 7 = sar. *)
let shift64_imm8 t digit reg count =
  rex t ~w:true ~r:false ~x:false ~b:(reg >= 8);
  emit_byte t 0xC1;
  modrm t 3 digit reg;
  emit_byte t (count land 0xFF)

(* C1 /4 ib: shift r32 left by imm8 (zero-extends into r64). *)
let shl32_imm8 t reg count =
  if reg >= 8 then emit_byte t 0x41;
  emit_byte t 0xC1;
  modrm t 3 4 reg;
  emit_byte t (count land 0xFF)

(* REX.W D3 /4 or /7: shift r64 by cl. *)
let shl_cl t reg =
  rex t ~w:true ~r:false ~x:false ~b:(reg >= 8);
  emit_byte t 0xD3;
  modrm t 3 4 reg

let sar_cl t reg =
  rex t ~w:true ~r:false ~x:false ~b:(reg >= 8);
  emit_byte t 0xD3;
  modrm t 3 7 reg

(* ---------------------------------------------------------------- setcc / movzx *)

(* setcc r/m8 (mod=3).  Only al (rm=0) and cl (rm=1) are used here. *)
let setcc_byte t cc rm =
  emit_byte t 0x0F;
  emit_byte t (0x90 + cc);
  modrm t 3 0 rm

let setcc_al t cc = setcc_byte t cc 0

(* setcc al; movzx rax, al *)
let setcc_rax t cc =
  setcc_byte t cc 0;
  rex t ~w:true ~r:false ~x:false ~b:false;
  emit_byte t 0x0F;
  emit_byte t 0xB6;
  emit_byte t 0xC0

(* movzx rax, al *)
let movzx_rax_al t =
  rex t ~w:true ~r:false ~x:false ~b:false;
  emit_byte t 0x0F;
  emit_byte t 0xB6;
  emit_byte t 0xC0

(* ---------------------------------------------------------------- SSE2 scalar double *)

(* 66 REX.W 0F 6E /r: movq xmm, r64 (low 64 bits, no conversion). *)
let movq_xmm_gpr t xmm gpr =
  emit_byte t 0x66;
  rex t ~w:true ~r:(xmm >= 8) ~x:false ~b:(gpr >= 8);
  emit_byte t 0x0F;
  emit_byte t 0x6E;
  modrm t 3 xmm gpr

(* 66 REX.W 0F 7E /r: movq r64, xmm (low 64 bits, no conversion). *)
let movq_gpr_xmm t gpr xmm =
  emit_byte t 0x66;
  rex t ~w:true ~r:(xmm >= 8) ~x:false ~b:(gpr >= 8);
  emit_byte t 0x0F;
  emit_byte t 0x7E;
  modrm t 3 xmm gpr

(* F2 0F <opcode> /r: scalar double SSE2 operation xmm_dst <- xmm_dst op xmm_src.
   opcode: 58 add, 5C sub, 59 mul, 5E div. *)
let sse_binop t opcode dst_xmm src_xmm =
  emit_byte t 0xF2;
  if dst_xmm >= 8 || src_xmm >= 8 then
    rex t ~w:false ~r:(dst_xmm >= 8) ~x:false ~b:(src_xmm >= 8);
  emit_byte t 0x0F;
  emit_byte t opcode;
  modrm t 3 dst_xmm src_xmm

(* 66 0F 2E /r: ucomisd xmm_dst, xmm_src (sets ZF/PF/CF; unordered => all 1). *)
let ucomisd t dst_xmm src_xmm =
  emit_byte t 0x66;
  if dst_xmm >= 8 || src_xmm >= 8 then
    rex t ~w:false ~r:(dst_xmm >= 8) ~x:false ~b:(src_xmm >= 8);
  emit_byte t 0x0F;
  emit_byte t 0x2E;
  modrm t 3 dst_xmm src_xmm

(* F2 REX.W 0F 2A /r: cvtsi2sd xmm0, rax (int64 -> double, round-to-nearest-even). *)
let cvtsi2sd_rax t =
  emit_byte t 0xF2;
  rex t ~w:true ~r:false ~x:false ~b:false;
  emit_byte t 0x0F;
  emit_byte t 0x2A;
  modrm t 3 0 0

(* F2 REX.W 0F 2C /r: cvttsd2si rax, xmm0 (truncation toward zero). *)
let cvttsd2si_rax t =
  emit_byte t 0xF2;
  rex t ~w:true ~r:false ~x:false ~b:false;
  emit_byte t 0x0F;
  emit_byte t 0x2C;
  modrm t 3 0 0

(* ---------------------------------------------------------------- misc *)

(* cmp rcx, imm8 (REX.W 83 /7 ib, sign-extended). *)
let cmp_rcx_imm8 t v =
  emit_byte t 0x48;
  emit_byte t 0x83;
  emit_byte t 0xF9;
  emit_byte t (v land 0xFF)

(* mov [rsp + disp], reg (disp >= 0; disp8 form with SIB when disp <= 127). *)
let store_rsp_disp t disp reg =
  rex t ~w:true ~r:(reg >= 8) ~x:false ~b:false;
  emit_byte t 0x89;
  if disp >= 0 && disp <= 127 then begin
    modrm t 1 reg 4;
    emit_byte t 0x24;
    emit_byte t (disp land 0xFF)
  end
  else begin
    modrm t 2 reg 4;
    emit_byte t 0x24;
    emit_u32 t disp
  end

(* call r64 (FF /2) *)
let call_reg t reg =
  if reg >= 8 then emit_byte t 0x41;
  emit_byte t 0xFF;
  modrm t 3 2 reg

(* jmp r64 (FF /4) *)
let jmp_reg t reg =
  if reg >= 8 then emit_byte t 0x41;
  emit_byte t 0xFF;
  modrm t 3 4 reg

(* call qword ptr [rip + disp32] (FF 15 disp32) *)
let call_rip t disp =
  emit_byte t 0xFF;
  emit_byte t 0x15;
  emit_u32 t disp
