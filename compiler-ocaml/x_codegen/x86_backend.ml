(** x86-64 native backend (XCA2 section 5.7 Tier1, mirroring the Rust
    compiler's x-codegen-native): XIR -> x86-64 machine code -> ELF64
    relocatable object, linked with the system C compiler by the driver.

    Code generation model: a deliberately simple stack-slot allocator.
    Every SSA value lives in a homed stack slot; operations load operands
    into rax/xmm0, compute, and store back.  No values live in registers
    across calls, so the calling convention (System V AMD64) is trivially
    respected and correctness does not depend on interference graphs.
    The price is speed, not correctness; a register allocator can be
    layered on later without changing the op contract.

    The heap runtime (lists, tagged terms, string helpers, read_line)
    is emitted by this backend itself as assembly routines using the
    same encoder, calling libc (malloc/realloc/calloc/memcpy/strlen/
    strcmp/snprintf/strtoll/strtod/read) through PLT32 relocations.
    Object layouts match the C backend's preamble exactly:
      XListI/XListF { i64 len; i64 cap; ptr data }      (24 bytes)
      XTerm         { i64 tag; i64 n;   ptr slots }    (24 bytes)
      XSlot         { i64 i | f64 d | ptr p }          (8 bytes, union)
    All other symbols are external libc routines resolved at link time.
    Unsupported ops are errors, never silent wrong code. *)

open X_base
open X_xir

(** {1 Assembler state and low-level encoders} *)

type fixup_kind =
  | Ext_symbol of string (** PLT32 call/jump to an external symbol *)
  | Rodata_offset of int (** PC32 to a .rodata byte offset *)

type asm = {
  buf : Buffer.t;
  fixups : (int * fixup_kind) list ref; (** (disp32 offset, kind) *)
  labels : (string, int) Hashtbl.t;
  patches : (int * string) list ref; (** internal label rel32 patches *)
  rodata : Buffer.t;
  rodata_labels : (string, int) Hashtbl.t;
}

let create_asm () : asm =
  { buf = Buffer.create 8192; fixups = ref []; labels = Hashtbl.create 63;
    patches = ref []; rodata = Buffer.create 1024;
    rodata_labels = Hashtbl.create 31 }

let text_len (a : asm) : int = Buffer.length a.buf

let emit1 (a : asm) (b : int) : unit = Buffer.add_char a.buf (Char.chr (b land 0xff))
let emit_bytes (a : asm) (bs : int list) : unit =
  List.iter (emit1 a) bs

let emit32 (a : asm) (v : int32) : unit =
  for i = 0 to 3 do
    let byte = Int32.to_int (Int32.shift_right_logical v (8 * i)) land 0xff in
    emit1 a byte
  done

let emit32_int (a : asm) (v : int) : unit = emit32 a (Int32.of_int v)

let emit64 (a : asm) (v : int64) : unit =
  for i = 0 to 7 do
    let byte =
      Int64.to_int (Int64.shift_right_logical v (8 * i)) land 0xff
    in
    emit1 a byte
  done

let rex_byte (w : bool) (r : bool) (x : bool) (b : bool) : int =
  0x40 lor (if w then 8 else 0) lor (if r then 4 else 0)
  lor (if x then 2 else 0) lor (if b then 1 else 0)

let emit_rex (a : asm) (w : bool) (r : bool) (x : bool) (b : bool) : unit =
  if w || r || x || b then emit1 a (rex_byte w r x b)

let modrm (mod_ : int) (reg : int) (rm : int) : int =
  ((mod_ land 3) lsl 6) lor ((reg land 7) lsl 3) lor (rm land 7)

let sib (scale : int) (index : int) (base : int) : int =
  ((scale land 3) lsl 6) lor ((index land 7) lsl 3) lor (base land 7)

(* register numbers *)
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

let define_label (a : asm) (name : string) : unit =
  Hashtbl.replace a.labels name (text_len a)

(** Emit a rel32 referencing an internal text label (patched later). *)
let emit_rel32_label (a : asm) (name : string) : unit =
  a.patches := (text_len a, name) :: !(a.patches);
  emit32_int a 0

(** Emit a rel32 referencing an external symbol via PLT32. *)
let emit_rel32_symbol (a : asm) (name : string) : unit =
  a.fixups := (text_len a, Ext_symbol name) :: !(a.fixups);
  emit32_int a 0

(** Emit a rip-relative disp32 referencing a .rodata offset (PC32). *)
let emit_rel32_rodata (a : asm) (offset : int) : unit =
  a.fixups := (text_len a, Rodata_offset offset) :: !(a.fixups);
  emit32_int a 0

let rodata_intern (a : asm) (key : string) (bytes : string) : int =
  match Hashtbl.find_opt a.rodata_labels key with
  | Some off -> off
  | None ->
      let off = Buffer.length a.rodata in
      Buffer.add_string a.rodata bytes;
      Hashtbl.replace a.rodata_labels key off;
      off

let rodata_string (a : asm) (s : string) : int =
  rodata_intern a ("str:" ^ s) (s ^ "\000")

let rodata_float (a : asm) (v : float) : int =
  let key = Printf.sprintf "flt:%Lx" (Int64.bits_of_float v) in
  match Hashtbl.find_opt a.rodata_labels key with
  | Some off -> off
  | None ->
      let off = Buffer.length a.rodata in
      for i = 0 to 7 do
        let byte =
          Int64.to_int
            (Int64.shift_right_logical (Int64.bits_of_float v) (8 * i))
          land 0xff
        in
        Buffer.add_char a.rodata (Char.chr byte)
      done;
      Hashtbl.replace a.rodata_labels key off;
      off

(** {1 Instruction helpers} *)

let emit_push_reg (a : asm) (r : int) : unit =
  if r >= 8 then emit1 a 0x41;
  emit1 a (0x50 lor (r land 7))

let emit_pop_reg (a : asm) (r : int) : unit =
  if r >= 8 then emit1 a 0x41;
  emit1 a (0x58 lor (r land 7))

let emit_mov_reg_reg (a : asm) (dst : int) (src : int) : unit =
  emit_rex a true (src >= 8) false (dst >= 8);
  emit1 a 0x89;
  emit1 a (modrm 3 (src land 7) (dst land 7))

let emit_mov_reg_imm32 (a : asm) (reg : int) (imm : int32) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0xc7;
  emit1 a (modrm 3 0 (reg land 7));
  emit32 a imm

let emit_mov_reg_imm (a : asm) (reg : int) (imm : int) : unit =
  if imm >= -2147483648 && imm <= 2147483647 then
    emit_mov_reg_imm32 a reg (Int32.of_int imm)
  else begin
    emit_rex a true false false (reg >= 8);
    emit1 a (0xb8 lor (reg land 7));
    emit64 a (Int64.of_int imm)
  end

let emit_mov_reg_imm64 (a : asm) (reg : int) (imm : int64) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a (0xb8 lor (reg land 7));
  emit64 a imm

let emit_xor_reg_reg (a : asm) (reg : int) : unit =
  emit_rex a true (reg >= 8) false (reg >= 8);
  emit1 a 0x31;
  emit1 a (modrm 3 (reg land 7) (reg land 7))

let emit_add_reg_reg (a : asm) (dst : int) (src : int) : unit =
  emit_rex a true (src >= 8) false (dst >= 8);
  emit1 a 0x01;
  emit1 a (modrm 3 (src land 7) (dst land 7))

let emit_sub_reg_reg (a : asm) (dst : int) (src : int) : unit =
  emit_rex a true (src >= 8) false (dst >= 8);
  emit1 a 0x29;
  emit1 a (modrm 3 (src land 7) (dst land 7))

let emit_imul_reg_reg (a : asm) (dst : int) (src : int) : unit =
  (* IMUL r64, r/m64: the destination is the reg field *)
  emit_rex a true (dst >= 8) false (src >= 8);
  emit_bytes a [ 0x0f; 0xaf ];
  emit1 a (modrm 3 (dst land 7) (src land 7))

let emit_cmp_reg_reg (a : asm) (lhs : int) (rhs : int) : unit =
  (* cmp lhs, rhs  (computes lhs - rhs) *)
  emit_rex a true (rhs >= 8) false (lhs >= 8);
  emit1 a 0x39;
  emit1 a (modrm 3 (rhs land 7) (lhs land 7))

let emit_test_reg_reg (a : asm) (r1 : int) (r2 : int) : unit =
  emit_rex a true (r2 >= 8) false (r1 >= 8);
  emit1 a 0x85;
  emit1 a (modrm 3 (r2 land 7) (r1 land 7))

let emit_leave (a : asm) : unit =
  emit1 a 0xc9

let emit_ret (a : asm) : unit = emit1 a 0xc3

let emit_call_symbol (a : asm) (name : string) : unit =
  emit1 a 0xe8;
  emit_rel32_symbol a name

let emit_call_label (a : asm) (name : string) : unit =
  emit1 a 0xe8;
  emit_rel32_label a name

let emit_jmp_label (a : asm) (name : string) : unit =
  emit1 a 0xe9;
  emit_rel32_label a name

let emit_jcc_label (a : asm) (cc : int) (name : string) : unit =
  emit_bytes a [ 0x0f; 0x80 lor (cc land 0xf) ];
  emit_rel32_label a name

(* condition codes *)
let cc_e = 4
let cc_ne = 5
let cc_b = 2
let cc_ae = 3
let cc_be = 6
let cc_a = 7
let cc_l = 12
let cc_ge = 13
let cc_le = 14
let cc_g = 15

let emit_setcc_al (a : asm) (cc : int) : unit =
  emit_bytes a [ 0x0f; 0x90 lor (cc land 0xf); 0xc0 ]

let emit_movzbq_rax_al (a : asm) : unit =
  emit_bytes a [ 0x48; 0x0f; 0xb6; 0xc0 ]

(** Memory access through a register base with optional scaled index.

    Encoding traps: `mod=2, rm=5` is RIP-relative, so rbp/r13 bases need a
    SIB byte; rsp/r12 bases also need SIB to express the base. *)
let emit_modrm_mem (a : asm) (reg_field : int) (base : int)
    (index_opt : (int * int) option) (disp : int) : unit =
  (* index_opt = Some (scale_bits, index_reg) *)
  match index_opt with
  | None ->
      if base = rsp || base = r12 || base = rbp || base = r13 then begin
        emit1 a (modrm 2 (reg_field land 7) 4);
        emit1 a (sib 0 rsp (base land 7))
      end else
        emit1 a (modrm 2 (reg_field land 7) (base land 7));
      emit32_int a disp
  | Some (scale, index) ->
      emit1 a (modrm 0 (reg_field land 7) 4);
      emit1 a (sib scale index (base land 7));
      if disp <> 0 then emit32_int a disp

let emit_load_reg_mem (a : asm) (reg : int) (base : int)
    (index_opt : (int * int) option) (disp : int) : unit =
  let rex_r = reg >= 8 in
  let rex_x = match index_opt with Some (_, i) -> i >= 8 | None -> false in
  let rex_b = base >= 8 in
  emit_rex a true rex_r rex_x rex_b;
  emit1 a 0x8b;
  emit_modrm_mem a reg base index_opt disp

let emit_store_reg_mem (a : asm) (reg : int) (base : int)
    (index_opt : (int * int) option) (disp : int) : unit =
  let rex_r = reg >= 8 in
  let rex_x = match index_opt with Some (_, i) -> i >= 8 | None -> false in
  let rex_b = base >= 8 in
  emit_rex a true rex_r rex_x rex_b;
  emit1 a 0x89;
  emit_modrm_mem a reg base index_opt disp

(** Stack slots are addressed disp(%rbp) with disp32.  User frames push
    rbp, rbx and r12 (24 bytes) before locals, so slot 0 lives at
    rbp-24: disp = -(24 + 8*slot). *)
let slot_disp (slot : int) : int = -(24 + 8 * slot)

let emit_load_slot (a : asm) (reg : int) (slot : int) : unit =
  emit_load_reg_mem a reg rbp None (slot_disp slot)

let emit_store_slot (a : asm) (reg : int) (slot : int) : unit =
  emit_store_reg_mem a reg rbp None (slot_disp slot)

let emit_load_float_slot (a : asm) (xmm : int) (slot : int) : unit =
  emit1 a 0xf2;
  emit_rex a false (xmm >= 8) false false;
  emit_bytes a [ 0x0f; 0x10 ];
  emit1 a (modrm 2 (xmm land 7) 5);
  emit32_int a (slot_disp slot)

let emit_store_float_slot (a : asm) (xmm : int) (slot : int) : unit =
  emit1 a 0xf2;
  emit_rex a false (xmm >= 8) false false;
  emit_bytes a [ 0x0f; 0x11 ];
  emit1 a (modrm 2 (xmm land 7) 5);
  emit32_int a (slot_disp slot)

let emit_cmp_slot_imm8 (a : asm) (slot : int) (imm : int) : unit =
  (* cmpq $imm8, disp(%rbp) *)
  emit_rex a true false false false;
  emit1 a 0x83;
  emit1 a (modrm 2 7 5);
  emit32_int a (slot_disp slot);
  emit1 a (imm land 0xff)

let emit_add_rsp_imm (a : asm) (imm : int) : unit =
  emit_rex a true false false false;
  emit1 a 0x83;
  emit1 a (modrm 3 0 4);
  emit1 a (imm land 0xff)

let emit_sub_rsp_imm (a : asm) (imm : int) : unit =
  emit_rex a true false false false;
  emit1 a 0x83;
  emit1 a (modrm 3 5 4);
  emit1 a (imm land 0xff)

(** {1 SSE helpers (xmm0/xmm1 only)} *)

let emit_movsd_xmm_xmm (a : asm) (dst : int) (src : int) : unit =
  emit1 a 0xf2;
  emit_rex a false (dst >= 8) false (src >= 8);
  emit_bytes a [ 0x0f; 0x10 ];
  emit1 a (modrm 3 (dst land 7) (src land 7))

let emit_sse_binop (a : asm) (opcode2 : int) (dst : int) (src : int) : unit =
  (* dst OP= src  (addsd 58, mulsd 59, subsd 5C, divsd 5D) *)
  emit1 a 0xf2;
  emit_rex a false (dst >= 8) false (src >= 8);
  emit_bytes a [ 0x0f; opcode2 ];
  emit1 a (modrm 3 (dst land 7) (src land 7))

let emit_cvtsi2sd (a : asm) (xmm : int) (reg : int) : unit =
  emit1 a 0xf2;
  emit_rex a true (xmm >= 8) false (reg >= 8);
  emit_bytes a [ 0x0f; 0x2a ];
  emit1 a (modrm 3 (xmm land 7) (reg land 7))

let emit_cvttsd2si (a : asm) (reg : int) (xmm : int) : unit =
  emit1 a 0xf2;
  emit_rex a true (reg >= 8) false (xmm >= 8);
  emit_bytes a [ 0x0f; 0x2c ];
  emit1 a (modrm 3 (reg land 7) (xmm land 7))

let emit_pxor_xmm0 (a : asm) : unit =
  emit_bytes a [ 0x66; 0x0f; 0xef; 0xc0 ]

let emit_ucomisd_xmm0_xmm1 (a : asm) : unit =
  emit_bytes a [ 0x66; 0x0f; 0x2f; 0xc1 ]

let emit_load_float_mem_reg (a : asm) (xmm : int) (base : int)
    (index_opt : (int * int) option) : unit =
  emit1 a 0xf2;
  let rex_x = match index_opt with Some (_, i) -> i >= 8 | None -> false in
  emit_rex a false (xmm >= 8) rex_x (base >= 8);
  emit_bytes a [ 0x0f; 0x10 ];
  emit_modrm_mem a xmm base index_opt 0

let emit_store_float_mem_reg (a : asm) (xmm : int) (base : int)
    (index_opt : (int * int) option) : unit =
  emit1 a 0xf2;
  let rex_x = match index_opt with Some (_, i) -> i >= 8 | None -> false in
  emit_rex a false (xmm >= 8) rex_x (base >= 8);
  emit_bytes a [ 0x0f; 0x11 ];
  emit_modrm_mem a xmm base index_opt 0

let emit_idiv_rcx (a : asm) : unit =
  emit_bytes a [ 0x48; 0x99; 0x48; 0xf7; 0xf9 ]

let emit_neg_reg (a : asm) (reg : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0xf7;
  emit1 a (modrm 3 3 (reg land 7))

let emit_not_reg (a : asm) (reg : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0xf7;
  emit1 a (modrm 3 2 (reg land 7))

let emit_lea_rip_rodata (a : asm) (reg : int) (rodata_off : int) : unit =
  emit_rex a true (reg >= 8) false false;
  emit_bytes a [ 0x8d ];
  emit1 a (modrm 0 (reg land 7) 5);
  emit_rel32_rodata a rodata_off

let emit_load_float_rodata (a : asm) (xmm : int) (rodata_off : int) : unit =
  emit1 a 0xf2;
  emit_rex a false (xmm >= 8) false false;
  emit_bytes a [ 0x0f; 0x10 ];
  emit1 a (modrm 0 (xmm land 7) 5);
  emit_rel32_rodata a rodata_off

let emit_mov_rax_rip_rodata_str (a : asm) (rodata_off : int) : unit =
  emit_lea_rip_rodata a rax rodata_off

(** {1 ELF64 relocatable writer} *)

let elf_align_up (n : int) (align : int) : int =
  ((n + align - 1) / align) * align

type elf_symbol = {
  es_name : string;
  es_info : int; (** bind<<4 | type *)
  es_shndx : int;
  es_value : int;
  es_size : int;
}

(** ET_EXEC writer: one R|X PT_LOAD, fixed base 0x400000, `_start` first.
    No section headers, no symbol table: nothing is left to resolve. *)
let build_elf_exec (text : bytes) (rodata : bytes)
    (_defined : (string * int) list)
    (fixups : (int * fixup_kind) list) : string =
  let base = 0x400000 in
  let text_off = 0x1000 in
  let rodata_off = elf_align_up (text_off + Bytes.length text) 8 in
  let file_end = rodata_off + Bytes.length rodata in
  let rodata_addr = base + rodata_off in
  (* patch PC32 relocations against .rodata now that both sections have
     their final virtual addresses *)
  let text = Bytes.copy text in
  List.iter
    (fun (off, kind) ->
      match kind with
      | Rodata_offset target ->
          let disp = rodata_addr + target - (base + text_off + off + 4) in
          for i = 0 to 3 do
            Bytes.set text (off + i)
              (Char.chr ((disp lsr (8 * i)) land 0xff))
          done
      | Ext_symbol name ->
          failwith ("x86 freestanding: unresolved external " ^ name))
    fixups;
  let out = Buffer.create (file_end + 64) in
  let put_u8 v = Buffer.add_char out (Char.chr (v land 0xff)) in
  let put_u16 v =
    put_u8 v;
    put_u8 (v lsr 8)
  in
  let put_u32 v =
    put_u16 (v land 0xffff);
    put_u16 ((v lsr 16) land 0xffff)
  in
  let put_u64 v =
    for i = 0 to 7 do
      put_u8 (Int64.to_int (Int64.shift_right_logical (Int64.of_int v) (8 * i)))
    done
  in
  let pad_to target =
    while Buffer.length out < target do
      Buffer.add_char out '\000'
    done
  in
  (* ELF header *)
  Buffer.add_string out "\127ELF";
  put_u8 2; (* ELFCLASS64 *)
  put_u8 1; (* ELFDATA2LSB *)
  put_u8 1; (* EV_CURRENT *)
  put_u8 0; (* OSABI *)
  for _ = 1 to 8 do
    put_u8 0
  done;
  put_u16 2; (* ET_EXEC *)
  put_u16 62; (* EM_X86_64 *)
  put_u32 1;
  put_u64 (base + text_off); (* e_entry: _start is the first label *)
  put_u64 64; (* e_phoff *)
  put_u64 0; (* e_shoff *)
  put_u32 0;
  put_u16 64; (* e_ehsize *)
  put_u16 56; (* e_phentsize *)
  put_u16 1; (* e_phnum *)
  put_u16 0; (* e_shentsize *)
  put_u16 0; (* e_shnum *)
  put_u16 0; (* e_shstrndx *)
  (* program header: PT_LOAD R|X *)
  put_u32 1; (* p_type = PT_LOAD *)
  put_u32 5; (* p_flags = R|X *)
  put_u64 0; (* p_offset *)
  put_u64 base; (* p_vaddr *)
  put_u64 base; (* p_paddr *)
  put_u64 file_end; (* p_filesz *)
  put_u64 file_end; (* p_memsz *)
  put_u64 0x1000; (* p_align *)
  pad_to text_off;
  Buffer.add_bytes out text;
  pad_to rodata_off;
  Buffer.add_bytes out rodata;
  Buffer.contents out

(** ET_REL object (linkable form; every external call already resolved to an
    in-object label, so no PLT32 relocation survives). *)
let build_elf_reloc (text : bytes) (rodata : bytes)
    (defined : (string * int) list)
    (fixups : (int * fixup_kind) list) : string =
  (* sections: 0 null, 1 .text, 2 .rodata, 3 .symtab, 4 .strtab,
     5 .shstrtab, 6 .rela.text *)
  let strtab = Buffer.create 512 in
  Buffer.add_char strtab '\000';
  let name_offset : (string, int) Hashtbl.t = Hashtbl.create 63 in
  let intern_name name =
    match Hashtbl.find_opt name_offset name with
    | Some o -> o
    | None ->
        let o = Buffer.length strtab in
        Buffer.add_string strtab name;
        Buffer.add_char strtab '\000';
        Hashtbl.replace name_offset name o;
        o
  in
  let externs =
    List.sort_uniq String.compare
      (List.filter_map
         (fun (_, k) -> match k with Ext_symbol n -> Some n | Rodata_offset _ -> None)
         fixups)
  in
  let defined_sorted =
    List.sort (fun (a, _) (b, _) -> String.compare a b) defined
  in
  let symbols : elf_symbol list ref = ref [] in
  let add_symbol sym = symbols := sym :: !(symbols) in
  add_symbol
    { es_name = ""; es_info = 0; es_shndx = 0; es_value = 0; es_size = 0 };
  ignore (intern_name ".text");
  ignore (intern_name ".rodata");
  add_symbol
    { es_name = ".text"; es_info = 0x03; es_shndx = 1; es_value = 0; es_size = 0 };
  add_symbol
    { es_name = ".rodata"; es_info = 0x03; es_shndx = 2; es_value = 0; es_size = 0 };
  List.iter
    (fun (name, value) ->
      ignore (intern_name name);
      add_symbol
        { es_name = name; es_info = 0x12; es_shndx = 1; es_value = value;
          es_size = 0 })
    defined_sorted;
  List.iter
    (fun name ->
      ignore (intern_name name);
      add_symbol
        { es_name = name; es_info = 0x10; es_shndx = 0; es_value = 0;
          es_size = 0 })
    externs;
  let symbols = List.rev !(symbols) in
  let sym_index_of name =
    let rec go i = function
      | [] -> failwith ("elf: unknown symbol " ^ name)
      | s :: _ when s.es_name = name -> i
      | _ :: rest -> go (i + 1) rest
    in
    go 0 symbols
  in
  let rodata_sym_index = 2 in
  let relas =
    List.map
      (fun (off, kind) ->
        match kind with
        | Ext_symbol name ->
            (off, sym_index_of name, 4, -4) (* R_X86_64_PLT32 *)
        | Rodata_offset rodata_off ->
            (off, rodata_sym_index, 2, rodata_off - 4) (* R_X86_64_PC32 *))
      fixups
  in
  (* shstrtab *)
  let shstrtab = Buffer.create 128 in
  Buffer.add_char shstrtab '\000';
  let sh_name_offsets = Hashtbl.create 15 in
  List.iter
    (fun name ->
      let o = Buffer.length shstrtab in
      Buffer.add_string shstrtab name;
      Buffer.add_char shstrtab '\000';
      Hashtbl.replace sh_name_offsets name o)
    [ ".text"; ".rodata"; ".symtab"; ".strtab"; ".shstrtab"; ".rela.text" ];
  let sh_name name = Hashtbl.find sh_name_offsets name in
  (* layout *)
  let text_off = elf_align_up 64 16 in
  let rodata_off = elf_align_up (text_off + Bytes.length text) 8 in
  let symtab_off = elf_align_up (rodata_off + Bytes.length rodata) 8 in
  let symtab_bytes_len = List.length symbols * 24 in
  let strtab_off = symtab_off + symtab_bytes_len in
  let shstrtab_off = strtab_off + Buffer.length strtab in
  let rela_off = elf_align_up (shstrtab_off + Buffer.length shstrtab) 8 in
  let rela_bytes_len = List.length relas * 24 in
  let shoff = elf_align_up (rela_off + rela_bytes_len) 8 in
  let total_len = shoff + 7 * 64 in
  let out = Buffer.create total_len in
  let put_u8 v = Buffer.add_char out (Char.chr (v land 0xff)) in
  let put_u16 v =
    put_u8 v;
    put_u8 (v lsr 8)
  in
  let put_u32 v =
    put_u16 (v land 0xffff);
    put_u16 ((v lsr 16) land 0xffff)
  in
  let put_u64 v =
    for i = 0 to 7 do
      put_u8 (Int64.to_int (Int64.shift_right_logical v (8 * i)))
    done
  in
  let put_u64_int v = put_u64 (Int64.of_int v) in
  let pad_to target =
    while Buffer.length out < target do
      Buffer.add_char out '\000'
    done
  in
  (* ELF header *)
  Buffer.add_string out "\127ELF";
  put_u8 2; (* ELFCLASS64 *)
  put_u8 1; (* ELFDATA2LSB *)
  put_u8 1; (* EV_CURRENT *)
  put_u8 0; (* OSABI *)
  for _ = 1 to 8 do
    put_u8 0 (* ABI version + padding: e_ident is 16 bytes *)
  done;
  put_u16 1; (* ET_REL *)
  put_u16 62; (* EM_X86_64 *)
  put_u32 1; (* EV_CURRENT *)
  put_u64_int 0; (* entry *)
  put_u64_int 0; (* phoff *)
  put_u64_int shoff;
  put_u32 0; (* flags *)
  put_u16 64; (* ehsize *)
  put_u16 0; (* phentsize *)
  put_u16 0; (* phnum *)
  put_u16 64; (* shentsize *)
  put_u16 7; (* shnum *)
  put_u16 5; (* shstrndx *)
  pad_to text_off;
  Buffer.add_bytes out text;
  pad_to rodata_off;
  Buffer.add_bytes out rodata;
  pad_to symtab_off;
  List.iter
    (fun s ->
      put_u32 (if s.es_name = "" then 0 else intern_name s.es_name);
      put_u8 s.es_info;
      put_u8 0;
      put_u16 s.es_shndx;
      put_u64_int s.es_value;
      put_u64_int s.es_size)
    symbols;
  assert (Buffer.length out = strtab_off);
  Buffer.add_buffer out strtab;
  Buffer.add_buffer out shstrtab;
  pad_to rela_off;
  List.iter
    (fun (off, sym, typ, addend) ->
      put_u64_int off;
      put_u64
        (Int64.logor
           (Int64.shift_left (Int64.of_int sym) 32)
           (Int64.of_int typ));
      put_u64 (Int64.of_int addend))
    relas;
  pad_to shoff;
  let section_header ~name ~typ ~flags ~addr ~off ~size ~link ~info ~align
      ~entsize =
    put_u32 (sh_name name);
    put_u32 typ;
    put_u64_int flags;
    put_u64_int addr;
    put_u64_int off;
    put_u64_int size;
    put_u32 link;
    put_u32 info;
    put_u64_int align;
    put_u64_int entsize
  in
  (* null section: a full 64-byte zeroed section header *)
  for _ = 1 to 16 do
    put_u32 0
  done;
  section_header ~name:".text" ~typ:1 ~flags:0x6 ~addr:0 ~off:text_off
    ~size:(Bytes.length text) ~link:0 ~info:0 ~align:16 ~entsize:0;
  section_header ~name:".rodata" ~typ:1 ~flags:0x2 ~addr:0 ~off:rodata_off
    ~size:(Bytes.length rodata) ~link:0 ~info:0 ~align:8 ~entsize:0;
  section_header ~name:".symtab" ~typ:2 ~flags:0 ~addr:0 ~off:symtab_off
    ~size:symtab_bytes_len ~link:4 ~info:3 ~align:8 ~entsize:24;
  section_header ~name:".strtab" ~typ:3 ~flags:0 ~addr:0 ~off:strtab_off
    ~size:(Buffer.length strtab) ~link:0 ~info:0 ~align:1 ~entsize:0;
  section_header ~name:".shstrtab" ~typ:3 ~flags:0 ~addr:0 ~off:shstrtab_off
    ~size:(Buffer.length shstrtab) ~link:0 ~info:0 ~align:1 ~entsize:0;
  section_header ~name:".rela.text" ~typ:4 ~flags:0 ~addr:0 ~off:rela_off
    ~size:rela_bytes_len ~link:3 ~info:1 ~align:8 ~entsize:24;
  Buffer.contents out

let build_elf ?(exe = false) (text : bytes) (rodata : bytes)
    (defined : (string * int) list)
    (fixups : (int * fixup_kind) list) : string =
  if exe then build_elf_exec text rodata defined fixups
  else build_elf_reloc text rodata defined fixups

(** {1 More instruction helpers} *)

let emit_cmp_reg_imm8 (a : asm) (reg : int) (imm : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0x83;
  emit1 a (modrm 3 7 (reg land 7));
  emit1 a (imm land 0xff)

let emit_add_reg_imm8 (a : asm) (reg : int) (imm : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0x83;
  emit1 a (modrm 3 0 (reg land 7));
  emit1 a (imm land 0xff)

let emit_inc_reg (a : asm) (reg : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0xff;
  emit1 a (modrm 3 0 (reg land 7))

let emit_dec_reg (a : asm) (reg : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0xff;
  emit1 a (modrm 3 1 (reg land 7))

let emit_shl_reg_imm8 (a : asm) (reg : int) (imm : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0xc1;
  emit1 a (modrm 3 4 (reg land 7));
  emit1 a (imm land 0xff)

let emit_sub_rsp_imm32 (a : asm) (imm : int) : unit =
  emit_rex a true false false false;
  emit_bytes a [ 0x81 ];
  emit1 a (modrm 3 5 4);
  emit32_int a imm

let emit_add_rsp_imm32 (a : asm) (imm : int) : unit =
  emit_rex a true false false false;
  emit_bytes a [ 0x81 ];
  emit1 a (modrm 3 0 4);
  emit32_int a imm

let emit_lea_reg_mem (a : asm) (reg : int) (base : int)
    (index_opt : (int * int) option) (disp : int) : unit =
  let rex_r = reg >= 8 in
  let rex_x = match index_opt with Some (_, i) -> i >= 8 | None -> false in
  let rex_b = base >= 8 in
  emit_rex a true rex_r rex_x rex_b;
  emit1 a 0x8d;
  emit_modrm_mem a reg base index_opt disp

let emit_store_byte_reg_mem (a : asm) (reg : int) (base : int)
    (index_opt : (int * int) option) (disp : int) : unit =
  let rex_r = reg >= 8 in
  let rex_x = match index_opt with Some (_, i) -> i >= 8 | None -> false in
  let rex_b = base >= 8 in
  if rex_r || rex_x || rex_b then emit1 a (rex_byte false rex_r rex_x rex_b);
  emit1 a 0x88;
  emit_modrm_mem a reg base index_opt disp

let emit_mov_byte_mem_imm8 (a : asm) (base : int)
    (index_opt : (int * int) option) (disp : int) (imm : int) : unit =
  let rex_x = match index_opt with Some (_, i) -> i >= 8 | None -> false in
  let rex_b = base >= 8 in
  if rex_x || rex_b then emit1 a (rex_byte false false rex_x rex_b);
  emit1 a 0xc6;
  emit_modrm_mem a 0 base index_opt disp;
  emit1 a (imm land 0xff)

let emit_movzbq_reg_index (a : asm) (reg : int) (base : int) (index : int) : unit =
  emit_rex a true (reg >= 8) (index >= 8) (base >= 8);
  emit_bytes a [ 0x0f; 0xb6 ];
  emit1 a (modrm 0 (reg land 7) 4);
  emit1 a (sib 0 index (base land 7))

let emit_mov_al_imm8 (a : asm) (imm : int) : unit =
  emit1 a 0xb0;
  emit1 a (imm land 0xff)

(** {1 Freestanding instruction helpers (XCA2 5.8: no libc, syscalls)} *)

let emit_syscall (a : asm) : unit = emit_bytes a [ 0x0f; 0x05 ]

let emit_or_reg_reg (a : asm) (dst : int) (src : int) : unit =
  emit_rex a true (src >= 8) false (dst >= 8);
  emit1 a 0x09;
  emit1 a (modrm 3 (src land 7) (dst land 7))

let emit_and_reg_reg (a : asm) (dst : int) (src : int) : unit =
  emit_rex a true (src >= 8) false (dst >= 8);
  emit1 a 0x21;
  emit1 a (modrm 3 (src land 7) (dst land 7))

let emit_and_reg_imm8 (a : asm) (reg : int) (imm : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0x83;
  emit1 a (modrm 3 4 (reg land 7));
  emit1 a (imm land 0xff)

let emit_or_reg_imm8 (a : asm) (reg : int) (imm : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0x83;
  emit1 a (modrm 3 1 (reg land 7));
  emit1 a (imm land 0xff)

let emit_cmp_reg_imm32 (a : asm) (reg : int) (imm : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0x81;
  emit1 a (modrm 3 7 (reg land 7));
  emit32_int a imm

let emit_add_reg_imm32 (a : asm) (reg : int) (imm : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0x81;
  emit1 a (modrm 3 0 (reg land 7));
  emit32_int a imm

let emit_sub_reg_imm32 (a : asm) (reg : int) (imm : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0x81;
  emit1 a (modrm 3 5 (reg land 7));
  emit32_int a imm

let emit_shr_reg_imm8 (a : asm) (reg : int) (imm : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0xc1;
  emit1 a (modrm 3 5 (reg land 7));
  emit1 a (imm land 0xff)

let emit_sar_reg_imm8 (a : asm) (reg : int) (imm : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0xc1;
  emit1 a (modrm 3 7 (reg land 7));
  emit1 a (imm land 0xff)

let emit_imul_reg_reg_imm32 (a : asm) (dst : int) (src : int) (imm : int) : unit =
  (* IMUL r64, r/m64, imm32 *)
  emit_rex a true (dst >= 8) false (src >= 8);
  emit1 a 0x69;
  emit1 a (modrm 3 (dst land 7) (src land 7));
  emit32_int a imm

let emit_div_reg (a : asm) (reg : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0xf7;
  emit1 a (modrm 3 6 (reg land 7))

let emit_idiv_reg (a : asm) (reg : int) : unit =
  emit_rex a true false false (reg >= 8);
  emit1 a 0xf7;
  emit1 a (modrm 3 7 (reg land 7))

let emit_cqo (a : asm) : unit = emit_bytes a [ 0x48; 0x99 ]

let emit_cdiv_reg (a : asm) (reg : int) : unit =
  (* cqo; idiv reg *)
  emit_cqo a;
  emit_idiv_reg a reg

let emit_movq_xmm_reg (a : asm) (xmm : int) (gpr : int) : unit =
  emit1 a 0x66;
  emit_rex a true (xmm >= 8) false (gpr >= 8);
  emit_bytes a [ 0x0f; 0x6e ];
  emit1 a (modrm 3 (xmm land 7) (gpr land 7))

let emit_movq_reg_xmm (a : asm) (gpr : int) (xmm : int) : unit =
  (* 66 0F 7E /r: source is the xmm in the reg field (REX.R), destination is
     the r/m64 in rm (REX.B) -- `movq %xmm0, %r13` *)
  emit1 a 0x66;
  emit_rex a true (xmm >= 8) false (gpr >= 8);
  emit_bytes a [ 0x0f; 0x7e ];
  emit1 a (modrm 3 (xmm land 7) (gpr land 7))

let emit_sqrtsd (a : asm) (dst : int) (src : int) : unit =
  emit1 a 0xf2;
  emit_rex a false (dst >= 8) false (src >= 8);
  emit_bytes a [ 0x0f; 0x51 ];
  emit1 a (modrm 3 (dst land 7) (src land 7))

let emit_roundsd (a : asm) (dst : int) (src : int) (mode : int) : unit =
  (* ROUNDSD xmm1, xmm2, imm8 (SSE4.1).  mode: 1=floor 2=ceil 3=trunc *)
  emit1 a 0x66;
  emit_rex a false (dst >= 8) false (src >= 8);
  emit_bytes a [ 0x0f; 0x3a; 0x0b ];
  emit1 a (modrm 3 (dst land 7) (src land 7));
  emit1 a mode

let emit_ucomisd (a : asm) (dst : int) (src : int) : unit =
  emit1 a 0x66;
  emit_rex a false (dst >= 8) false (src >= 8);
  emit_bytes a [ 0x0f; 0x2f ];
  emit1 a (modrm 3 (dst land 7) (src land 7))

let emit_cmovcc (a : asm) (dst : int) (src : int) (cc : int) : unit =
  emit_rex a true (dst >= 8) false (src >= 8);
  emit_bytes a [ 0x0f; 0x40 lor (cc land 0xf) ];
  emit1 a (modrm 3 (dst land 7) (src land 7))

let emit_rep_movsb (a : asm) : unit = emit_bytes a [ 0xf3; 0xa4 ]

let emit_load_byte_reg_mem (a : asm) (reg : int) (base : int) (disp : int) : unit =
  let rex_r = reg >= 8 in
  let rex_b = base >= 8 in
  if rex_r || rex_b then emit1 a (rex_byte false rex_r false rex_b);
  emit_bytes a [ 0x0f; 0xb6 ];
  emit_modrm_mem a reg base None disp

let emit_load_float_mem_disp (a : asm) (xmm : int) (base : int) (disp : int) : unit =
  emit1 a 0xf2;
  emit_rex a false (xmm >= 8) false (base >= 8);
  emit_bytes a [ 0x0f; 0x10 ];
  emit_modrm_mem a xmm base None disp

let emit_store_float_mem_disp (a : asm) (xmm : int) (base : int) (disp : int) : unit =
  emit1 a 0xf2;
  emit_rex a false (xmm >= 8) false (base >= 8);
  emit_bytes a [ 0x0f; 0x11 ];
  emit_modrm_mem a xmm base None disp

let emit_mov_byte_reg_mem (a : asm) (reg : int) (base : int) (disp : int) : unit =
  (* movb disp(base), reg8 (low byte registers only: reg<4 or reg>=8) *)
  let rex_r = reg >= 8 in
  let rex_b = base >= 8 in
  if rex_r || rex_b then emit1 a (rex_byte false rex_r false rex_b);
  emit1 a 0x8a;
  emit_modrm_mem a reg base None disp

let emit_cmp_byte_mem_imm8 (a : asm) (base : int) (disp : int) (imm : int) : unit =
  (* cmpb $imm8, disp(base) *)
  let rex_b = base >= 8 in
  if rex_b then emit1 a (rex_byte false false false rex_b);
  emit1 a 0x80;
  emit_modrm_mem a 7 base None disp;
  emit1 a (imm land 0xff)

let emit_load_byte_indexed (a : asm) (reg : int) (base : int) (index : int) : unit =
  (* movzbq (base,index,1), reg.  base must not be rbp/r13/rsp/r12.
     REX.W is always emitted: with a byte-register operand, rm=4..7 would
     otherwise select ah/ch/dh/bh instead of spl/bpl/sil/dil. *)
  emit1 a (rex_byte true (reg >= 8) (index >= 8) (base >= 8));
  emit_bytes a [ 0x0f; 0xb6 ];
  emit1 a (modrm 0 (reg land 7) 4);
  emit1 a (sib 0 (index land 7) (base land 7))

let emit_store_byte_indexed_imm8 (a : asm) (base : int) (index : int) (imm : int) : unit =
  (* movb $imm8, (base,index,1) *)
  let rex_x = index >= 8 in
  let rex_b = base >= 8 in
  if rex_x || rex_b then emit1 a (rex_byte false false rex_x rex_b);
  emit1 a 0xc6;
  emit1 a (modrm 0 0 4);
  emit1 a (sib 0 (index land 7) (base land 7));
  emit1 a (imm land 0xff)

let emit_store_byte_indexed_reg (a : asm) (reg : int) (base : int) (index : int) : unit =
  (* movb reg8, (base,index,1).  force_rex=true selects the low byte of the
     umbered register instead of ah/ch/dh/bh. *)
  let rex_x = index >= 8 in
  let rex_b = base >= 8 in
  if reg >= 8 || rex_x || rex_b then
    emit1 a (rex_byte false (reg >= 8) rex_x rex_b);
  emit1 a 0x88;
  emit1 a (modrm 0 (reg land 7) 4);
  emit1 a (sib 0 (index land 7) (base land 7))

(* condition codes not already defined above *)
let cc_p = 10 (* parity / unordered *)
let cc_np = 11

(** {1 Heap runtime helpers, emitted as assembly routines} *)

let emit_list_new (a : asm) (name : string) : unit =
  define_label a name;
  emit_push_reg a rbp;
  emit_mov_reg_reg a rbp rsp;
  emit_push_reg a rbx;
  emit_push_reg a r12;
  emit_push_reg a r13;
  emit_sub_rsp_imm a 8;
  emit_mov_reg_reg a rbx rdi;
  emit_mov_reg_reg a r12 rdi;
  emit_mov_reg_reg a rax r12;
  emit_cmp_reg_imm8 a rax 8;
  emit_jcc_label a cc_ae (name ^ ".cap_done");
  emit_mov_reg_imm a r12 8;
  define_label a (name ^ ".cap_done");
  emit_mov_reg_imm a rdi 24;
  emit_call_label a "x_alloc";
  emit_mov_reg_reg a r13 rax;
  emit_store_reg_mem a rbx r13 None 0;
  emit_store_reg_mem a r12 r13 None 8;
  emit_mov_reg_reg a rdi r12;
  emit_shl_reg_imm8 a rdi 3;
  emit_call_label a "x_alloc";
  emit_store_reg_mem a rax r13 None 16;
  emit_mov_reg_reg a rax r13;
  emit_add_rsp_imm a 8;
  emit_pop_reg a r13;
  emit_pop_reg a r12;
  emit_pop_reg a rbx;
  emit_pop_reg a rbp;
  emit_ret a

let emit_list_push (a : asm) (name : string) (is_float : bool) : unit =
  define_label a name;
  emit_push_reg a rbp;
  emit_mov_reg_reg a rbp rsp;
  emit_push_reg a rbx;
  emit_push_reg a r12;
  emit_push_reg a r13;
  emit_sub_rsp_imm a 24;
  emit_mov_reg_reg a rbx rdi;
  (* r12 = value (int) ; float value stays in xmm0 *)
  if not is_float then emit_mov_reg_reg a r12 rsi;
  emit_load_reg_mem a rax rbx None 0;
  emit_load_reg_mem a rcx rbx None 8;
  emit_cmp_reg_reg a rax rcx;
  emit_jcc_label a cc_b (name ^ ".store");
  (* freelist-free growth: newcap = cap*2+8, allocate, copy, publish *)
  emit_load_reg_mem a rdx rbx None 8;
  emit_add_reg_reg a rdx rdx;
  emit_add_reg_imm8 a rdx 8;
  emit_mov_reg_reg a r13 rdx;
  emit_mov_reg_reg a rdi rdx;
  emit_shl_reg_imm8 a rdi 3;
  emit_call_label a "x_alloc";
  emit_mov_reg_reg a r8 rax;
  emit_push_reg a r8;
  emit_mov_reg_reg a rdi r8;
  emit_load_reg_mem a rsi rbx None 16;
  emit_load_reg_mem a rdx rbx None 0;
  emit_shl_reg_imm8 a rdx 3;
  emit_call_label a "x_memcpy";
  emit_pop_reg a r8;
  emit_store_reg_mem a r13 rbx None 8;
  emit_store_reg_mem a r8 rbx None 16;
  define_label a (name ^ ".store");
  emit_load_reg_mem a rax rbx None 0;
  emit_load_reg_mem a rcx rbx None 16;
  if is_float then
    emit_store_float_mem_reg a 0 rcx (Some (3, rax))
  else
    emit_store_reg_mem a r12 rcx (Some (3, rax)) 0;
  emit_inc_reg a rax;
  emit_store_reg_mem a rax rbx None 0;
  emit_mov_reg_reg a rax rbx;
  emit_add_rsp_imm a 24;
  emit_pop_reg a r13;
  emit_pop_reg a r12;
  emit_pop_reg a rbx;
  emit_pop_reg a rbp;
  emit_ret a

let emit_xterm_new (a : asm) : unit =
  define_label a "xterm_new";
  emit_push_reg a rbp;
  emit_mov_reg_reg a rbp rsp;
  emit_push_reg a rbx;
  emit_push_reg a r12;
  emit_push_reg a r13;
  emit_sub_rsp_imm a 8;
  emit_mov_reg_reg a rbx rdi;
  emit_mov_reg_reg a r12 rsi;
  emit_mov_reg_imm a rdi 24;
  emit_call_label a "x_alloc";
  emit_mov_reg_reg a r13 rax;
  emit_store_reg_mem a rbx r13 None 0;
  emit_store_reg_mem a r12 r13 None 8;
  emit_mov_reg_reg a rdi r12;
  emit_cmp_reg_imm8 a rdi 1;
  emit_jcc_label a cc_ae "xterm_new.cap_done";
  emit_mov_reg_imm a rdi 1;
  define_label a "xterm_new.cap_done";
  emit_mov_reg_imm a rsi 8;
  emit_call_label a "x_calloc";
  emit_store_reg_mem a rax r13 None 16;
  emit_mov_reg_reg a rax r13;
  emit_add_rsp_imm a 8;
  emit_pop_reg a r13;
  emit_pop_reg a r12;
  emit_pop_reg a rbx;
  emit_pop_reg a rbp;
  emit_ret a

let emit_string_concat (a : asm) : unit =
  define_label a "x_string_concat";
  emit_push_reg a rbp;
  emit_mov_reg_reg a rbp rsp;
  emit_push_reg a rbx;
  emit_push_reg a r12;
  emit_push_reg a r13;
  emit_push_reg a r14;
  emit_sub_rsp_imm a 16;
  emit_mov_reg_reg a rbx rdi;
  emit_mov_reg_reg a r12 rsi;
  emit_call_label a "x_strlen";
  emit_mov_reg_reg a r13 rax;
  emit_mov_reg_reg a rdi r12;
  emit_call_label a "x_strlen";
  emit_mov_reg_reg a rdi rax;
  emit_add_reg_reg a rdi r13;
  emit_add_reg_imm8 a rdi 1;
  emit_call_label a "x_alloc";
  emit_mov_reg_reg a r14 rax;
  emit_mov_reg_reg a rdi r14;
  emit_mov_reg_reg a rsi rbx;
  emit_mov_reg_reg a rdx r13;
  emit_call_label a "x_memcpy";
  emit_mov_reg_reg a rdi r12;
  emit_call_label a "x_strlen";
  emit_mov_reg_reg a rdx rax;
  emit_mov_reg_reg a rdi r14;
  emit_add_reg_reg a rdi r13;
  emit_mov_reg_reg a rsi r12;
  emit_call_label a "x_memcpy";
  (* recompute nb: memcpy clobbers rdx *)
  emit_mov_reg_reg a rdi r12;
  emit_call_label a "x_strlen";
  emit_mov_reg_reg a rdx rax;
  emit_mov_reg_reg a rcx r14;
  emit_add_reg_reg a rcx r13;
  emit_add_reg_reg a rcx rdx;
  emit_mov_byte_mem_imm8 a rcx None 0 0;
  emit_mov_reg_reg a rax r14;
  emit_add_rsp_imm a 16;
  emit_pop_reg a r14;
  emit_pop_reg a r13;
  emit_pop_reg a r12;
  emit_pop_reg a rbx;
  emit_pop_reg a rbp;
  emit_ret a

let emit_int_string (a : asm) : unit =
  (* rdi = value -> rax = decimal string.  Digits are written backwards into a
     32-byte arena block; unsigned division keeps INT64_MIN correct. *)
  define_label a "x_int_string";
  emit_push_reg a rbp;
  emit_mov_reg_reg a rbp rsp;
  emit_push_reg a rbx;
  emit_push_reg a r12;
  emit_push_reg a r13;
  emit_sub_rsp_imm a 8;
  emit_mov_reg_reg a rbx rdi;
  emit_xor_reg_reg a r12;
  emit_test_reg_reg a rbx rbx;
  emit_jcc_label a cc_ge "x_int_string.pos";
  emit_mov_reg_imm a r12 1;
  emit_neg_reg a rbx;
  define_label a "x_int_string.pos";
  emit_mov_reg_imm a rdi 33;
  emit_call_label a "x_alloc";
  emit_mov_reg_reg a r13 rax;
  emit_lea_reg_mem a rcx r13 None 32;
  emit_mov_reg_imm a rsi 10;
  define_label a "x_int_string.loop";
  emit_mov_reg_reg a rax rbx;
  emit_xor_reg_reg a rdx;
  emit_div_reg a rsi;
  emit_mov_reg_reg a rbx rax;
  emit_add_reg_imm8 a rdx 48;
  emit_dec_reg a rcx;
  emit_store_byte_reg_mem a rdx rcx None 0;
  emit_test_reg_reg a rbx rbx;
  emit_jcc_label a cc_ne "x_int_string.loop";
  emit_test_reg_reg a r12 r12;
  emit_jcc_label a cc_e "x_int_string.term";
  emit_dec_reg a rcx;
  emit_mov_byte_mem_imm8 a rcx None 0 45;
  define_label a "x_int_string.term";
  emit_mov_byte_mem_imm8 a r13 None 32 0;
  emit_mov_reg_reg a rax rcx;
  emit_add_rsp_imm a 8;
  emit_pop_reg a r13;
  emit_pop_reg a r12;
  emit_pop_reg a rbx;
  emit_pop_reg a rbp;
  emit_ret a

let emit_float_string (a : asm) : unit =
  (* xmm0 = value -> rax = fixed 6-decimal string, matching the previous
     printf("%f") behavior.  Layout: [-]int '.' 6 digits. *)
  define_label a "x_float_string";
  emit_push_reg a rbp;
  emit_mov_reg_reg a rbp rsp;
  emit_push_reg a rbx;
  emit_push_reg a r12;
  emit_push_reg a r13;
  emit_sub_rsp_imm a 8;
  (* sign *)
  emit_movq_reg_xmm a r13 0;
  emit_mov_reg_reg a r12 r13;
  emit_shr_reg_imm8 a r12 63;
  emit_shl_reg_imm8 a r13 1;
  emit_shr_reg_imm8 a r13 1;
  emit_movq_xmm_reg a 0 r13;
  (* ip = trunc(|v|) *)
  emit_cvttsd2si a r13 0;
  emit_cvtsi2sd a 1 r13;
  emit_sse_binop a 0x5c 0 1; (* frac = |v| - ip *)
  emit_load_float_rodata a 1 (rodata_float a 1000000.0);
  emit_sse_binop a 0x59 0 1;
  emit_load_float_rodata a 1 (rodata_float a 0.5);
  emit_sse_binop a 0x58 0 1;
  emit_cvttsd2si a rbx 0; (* scaled fraction *)
  emit_cmp_reg_imm32 a rbx 1000000;
  emit_jcc_label a cc_l "x_float_string.nocarry";
  emit_inc_reg a r13;
  emit_sub_reg_imm32 a rbx 1000000;
  define_label a "x_float_string.nocarry";
  (* result block: 32 bytes (sign + integer digits + '.' + 6 digits + NUL) *)
  emit_mov_reg_imm a rdi 32;
  emit_call_label a "x_alloc";
  emit_mov_reg_reg a r8 rax;
  emit_push_reg a r8;
  emit_mov_reg_reg a rdi r13;
  emit_call_label a "x_int_string";
  emit_mov_reg_reg a r9 rax;
  emit_pop_reg a r8;
  emit_mov_reg_reg a r10 r8;
  emit_test_reg_reg a r12 r12;
  emit_jcc_label a cc_e "x_float_string.copy_int";
  emit_mov_byte_mem_imm8 a r10 None 0 45;
  emit_inc_reg a r10;
  define_label a "x_float_string.copy_int";
  emit_mov_reg_imm a rcx 0;
  define_label a "x_float_string.copy_loop";
  emit_load_byte_indexed a rax r9 rcx;
  emit_test_reg_reg a rax rax;
  emit_jcc_label a cc_e "x_float_string.dot";
  emit_store_byte_indexed_reg a rax r10 rcx;
  emit_inc_reg a rcx;
  emit_jmp_label a "x_float_string.copy_loop";
  define_label a "x_float_string.dot";
  emit_add_reg_reg a r10 rcx;
  emit_mov_byte_mem_imm8 a r10 None 0 46;
  (* six fraction digits, most significant first *)
  emit_mov_reg_imm a rcx 1;
  emit_mov_reg_imm a r11 100000;
  define_label a "x_float_string.digits";
  emit_mov_reg_reg a rax rbx;
  emit_xor_reg_reg a rdx;
  emit_div_reg a r11;
  emit_mov_reg_reg a rbx rdx;
  emit_add_reg_imm8 a rax 48;
  emit_store_byte_indexed_reg a rax r10 rcx;
  emit_mov_reg_reg a rax r11;
  emit_xor_reg_reg a rdx;
  emit_mov_reg_imm a rsi 10;
  emit_div_reg a rsi;
  emit_mov_reg_reg a r11 rax;
  emit_inc_reg a rcx;
  emit_cmp_reg_imm8 a rcx 7;
  emit_jcc_label a cc_b "x_float_string.digits";
  emit_mov_byte_mem_imm8 a r10 None 7 0;
  emit_mov_reg_reg a rax r8;
  emit_add_rsp_imm a 8;
  emit_pop_reg a r13;
  emit_pop_reg a r12;
  emit_pop_reg a rbx;
  emit_pop_reg a rbp;
  emit_ret a

let emit_char_string (a : asm) : unit =
  define_label a "x_char_string";
  emit_push_reg a rbp;
  emit_mov_reg_reg a rbp rsp;
  emit_push_reg a rbx;
  emit_sub_rsp_imm a 8;
  emit_mov_reg_reg a rbx rdi;
  emit_mov_reg_imm a rdi 2;
  emit_call_label a "x_alloc";
  emit_store_byte_reg_mem a rbx rax None 0;
  emit_mov_byte_mem_imm8 a rax None 1 0;
  emit_add_rsp_imm a 8;
  emit_pop_reg a rbx;
  emit_pop_reg a rbp;
  emit_ret a

let emit_string_to_int (a : asm) : unit =
  (* rdi = string -> rax = integer.  Skips spaces, accepts an optional '-'. *)
  define_label a "x_string_to_int";
  emit_push_reg a rbx;
  emit_mov_reg_reg a rbx rdi;
  emit_xor_reg_reg a r8;
  emit_xor_reg_reg a r9;
  define_label a "x_string_to_int.skip";
  emit_load_byte_indexed a rax rbx r8;
  emit_cmp_reg_imm8 a rax 32;
  emit_jcc_label a cc_ne "x_string_to_int.sign";
  emit_inc_reg a r8;
  emit_jmp_label a "x_string_to_int.skip";
  define_label a "x_string_to_int.sign";
  emit_cmp_reg_imm8 a rax 45;
  emit_jcc_label a cc_ne "x_string_to_int.digits";
  emit_mov_reg_imm a r9 1;
  emit_inc_reg a r8;
  define_label a "x_string_to_int.digits";
  emit_xor_reg_reg a rax;
  define_label a "x_string_to_int.loop";
  emit_load_byte_indexed a rcx rbx r8;
  emit_cmp_reg_imm8 a rcx 48;
  emit_jcc_label a cc_b "x_string_to_int.done";
  emit_cmp_reg_imm8 a rcx 57;
  emit_jcc_label a cc_a "x_string_to_int.done";
  emit_mov_reg_imm a rdx 10;
  emit_imul_reg_reg a rax rdx;
  emit_sub_reg_imm32 a rcx 48;
  emit_add_reg_reg a rax rcx;
  emit_inc_reg a r8;
  emit_jmp_label a "x_string_to_int.loop";
  define_label a "x_string_to_int.done";
  emit_test_reg_reg a r9 r9;
  emit_jcc_label a cc_e "x_string_to_int.ret";
  emit_neg_reg a rax;
  define_label a "x_string_to_int.ret";
  emit_pop_reg a rbx;
  emit_ret a

let emit_string_to_float (a : asm) : unit =
  (* rdi = string -> xmm0 = float.  Sign, digits, '.', fraction, e±N. *)
  define_label a "x_string_to_float";
  emit_push_reg a rbx;
  emit_push_reg a r12;
  emit_push_reg a r13;
  emit_mov_reg_reg a rbx rdi;
  emit_xor_reg_reg a r12;
  emit_xor_reg_reg a r8;
  define_label a "x_string_to_float.skip";
  emit_load_byte_indexed a rax rbx r8;
  emit_cmp_reg_imm8 a rax 32;
  emit_jcc_label a cc_ne "x_string_to_float.sign";
  emit_inc_reg a r8;
  emit_jmp_label a "x_string_to_float.skip";
  define_label a "x_string_to_float.sign";
  emit_cmp_reg_imm8 a rax 45;
  emit_jcc_label a cc_ne "x_string_to_float.intpart";
  emit_mov_reg_imm a r12 1;
  emit_inc_reg a r8;
  define_label a "x_string_to_float.intpart";
  emit_xor_reg_reg a r9;
  define_label a "x_string_to_float.intloop";
  emit_load_byte_indexed a rax rbx r8;
  emit_cmp_reg_imm8 a rax 48;
  emit_jcc_label a cc_b "x_string_to_float.after_int";
  emit_cmp_reg_imm8 a rax 57;
  emit_jcc_label a cc_a "x_string_to_float.after_int";
  emit_mov_reg_imm a rdx 10;
  emit_imul_reg_reg a r9 rdx;
  emit_sub_reg_imm32 a rax 48;
  emit_add_reg_reg a r9 rax;
  emit_inc_reg a r8;
  emit_jmp_label a "x_string_to_float.intloop";
  define_label a "x_string_to_float.after_int";
  emit_cvtsi2sd a 0 r9;
  emit_cmp_reg_imm8 a rax 46;
  emit_jcc_label a cc_ne "x_string_to_float.exponent";
  emit_inc_reg a r8;
  emit_load_float_rodata a 2 (rodata_float a 0.1);
  emit_movsd_xmm_xmm a 3 2;
  define_label a "x_string_to_float.frcloop";
  emit_load_byte_indexed a rax rbx r8;
  emit_cmp_reg_imm8 a rax 48;
  emit_jcc_label a cc_b "x_string_to_float.exponent";
  emit_cmp_reg_imm8 a rax 57;
  emit_jcc_label a cc_a "x_string_to_float.exponent";
  emit_sub_reg_imm32 a rax 48;
  emit_cvtsi2sd a 4 rax;
  emit_sse_binop a 0x59 4 3; (* digit * scale *)
  emit_sse_binop a 0x58 0 4; (* acc += *)
  emit_load_float_rodata a 2 (rodata_float a 0.1);
  emit_sse_binop a 0x59 3 2; (* scale *= 0.1 *)
  emit_inc_reg a r8;
  emit_jmp_label a "x_string_to_float.frcloop";
  define_label a "x_string_to_float.exponent";
  (* optional e/E exponent *)
  emit_load_byte_indexed a rax rbx r8;
  emit_cmp_reg_imm8 a rax 101; (* 'e' *)
  emit_jcc_label a cc_e "x_string_to_float.exp_go";
  emit_cmp_reg_imm8 a rax 69; (* 'E' *)
  emit_jcc_label a cc_ne "x_string_to_float.sign_apply";
  define_label a "x_string_to_float.exp_go";
  emit_inc_reg a r8;
  emit_xor_reg_reg a r13; (* exponent sign flag *)
  emit_load_byte_indexed a rax rbx r8;
  emit_cmp_reg_imm8 a rax 45;
  emit_jcc_label a cc_ne "x_string_to_float.exp_digits";
  emit_mov_reg_imm a r13 1;
  emit_inc_reg a r8;
  define_label a "x_string_to_float.exp_digits";
  emit_xor_reg_reg a r9;
  define_label a "x_string_to_float.exp_loop";
  emit_load_byte_indexed a rax rbx r8;
  emit_cmp_reg_imm8 a rax 48;
  emit_jcc_label a cc_b "x_string_to_float.exp_apply";
  emit_cmp_reg_imm8 a rax 57;
  emit_jcc_label a cc_a "x_string_to_float.exp_apply";
  emit_mov_reg_imm a rdx 10;
  emit_imul_reg_reg a r9 rdx;
  emit_sub_reg_imm32 a rax 48;
  emit_add_reg_reg a r9 rax;
  emit_inc_reg a r8;
  emit_jmp_label a "x_string_to_float.exp_loop";
  define_label a "x_string_to_float.exp_apply";
  (* multiply/divide by 10^|n| *)
  emit_load_float_rodata a 2 (rodata_float a 10.0);
  define_label a "x_string_to_float.exp_mul";
  emit_test_reg_reg a r9 r9;
  emit_jcc_label a cc_e "x_string_to_float.sign_apply";
  emit_test_reg_reg a r13 r13;
  emit_jcc_label a cc_ne "x_string_to_float.exp_div";
  emit_sse_binop a 0x59 0 2;
  emit_jmp_label a "x_string_to_float.exp_next";
  define_label a "x_string_to_float.exp_div";
  emit_sse_binop a 0x5e 0 2;
  define_label a "x_string_to_float.exp_next";
  emit_dec_reg a r9;
  emit_jmp_label a "x_string_to_float.exp_mul";
  define_label a "x_string_to_float.sign_apply";
  emit_test_reg_reg a r12 r12;
  emit_jcc_label a cc_e "x_string_to_float.ret";
  emit_load_float_rodata a 2 (rodata_float a (-1.0));
  emit_sse_binop a 0x59 0 2;
  define_label a "x_string_to_float.ret";
  emit_pop_reg a r13;
  emit_pop_reg a r12;
  emit_pop_reg a rbx;
  emit_ret a

let emit_read_line (a : asm) : unit =
  define_label a "x_read_line";
  emit_push_reg a rbp;
  emit_mov_reg_reg a rbp rsp;
  emit_push_reg a rbx;
  emit_push_reg a r12;
  emit_push_reg a r13;
  emit_sub_rsp_imm a 24;
  emit_mov_reg_imm a rdi 1;
  emit_call_label a "x_alloc";
  emit_mov_reg_reg a r12 rax;
  emit_mov_byte_mem_imm8 a r12 None 0 0;
  define_label a "x_read_line.loop";
  emit_xor_reg_reg a rdi;
  emit_lea_reg_mem a rsi rsp None 0;
  (* one byte at a time: a bulk read past a newline would discard the
     rest of the chunk, losing input *)
  emit_mov_reg_imm a rdx 1;
  emit_call_label a "x_read";
  emit_test_reg_reg a rax rax;
  emit_jcc_label a cc_le "x_read_line.done";
  emit_mov_reg_reg a r13 rax;
  (* chunk byte count -> NUL-terminate at [rsp+r13]; then scan the whole
     chunk for an embedded '\n' (a short line followed by more input in
     the same read must terminate the line, not merge lines) *)
  emit_rex a true false true false;
  emit1 a 0xc6;
  emit1 a (modrm 0 0 4);
  emit1 a (sib 0 r13 rsp);
  emit1 a 0;
  emit_mov_reg_imm a rbx 0;
  (* found-newline flag in rbx; i in rcx *)
  emit_xor_reg_reg a rcx;
  define_label a "x_read_line.scan";
  emit_cmp_reg_reg a rcx r13;
  emit_jcc_label a cc_ae "x_read_line.append";
  emit_movzbq_reg_index a rax rsp rcx;
  emit_cmp_reg_imm8 a rax 10;
  emit_jcc_label a cc_ne "x_read_line.scannext";
  (* newline at [rsp+rcx]: truncate the chunk there *)
  emit1 a 0xc6;
  emit1 a (modrm 0 0 4);
  emit1 a (sib 0 rcx rsp);
  emit1 a 0;
  emit_mov_reg_imm a rbx 1;
  emit_jmp_label a "x_read_line.append";
  define_label a "x_read_line.scannext";
  emit_inc_reg a rcx;
  emit_jmp_label a "x_read_line.scan";
  define_label a "x_read_line.append";
  emit_mov_reg_reg a rdi r12;
  emit_lea_reg_mem a rsi rsp None 0;
  emit_call_symbol a "x_string_concat";
  emit_mov_reg_reg a r12 rax;
  emit_test_reg_reg a rbx rbx;
  emit_jcc_label a cc_ne "x_read_line.done";
  emit_jmp_label a "x_read_line.loop";
  define_label a "x_read_line.done";
  emit_mov_reg_reg a rdi r12;
  emit_call_label a "x_strlen";
  emit_test_reg_reg a rax rax;
  emit_jcc_label a cc_e "x_read_line.out";
  emit_mov_reg_reg a rcx rax;
  emit_dec_reg a rcx;
  emit_rex a true false false true;
  emit_bytes a [ 0x0f; 0xb6 ];
  emit1 a (modrm 0 0 4);
  emit1 a (sib 0 rcx r12);
  emit_cmp_reg_imm8 a rax 10;
  emit_jcc_label a cc_ne "x_read_line.out";
  emit_rex a false false false true;
  emit1 a 0xc6;
  emit1 a (modrm 0 0 4);
  emit1 a (sib 0 rcx r12);
  emit1 a 0;
  define_label a "x_read_line.out";
  emit_mov_reg_reg a rax r12;
  emit_add_rsp_imm a 24;
  emit_pop_reg a r13;
  emit_pop_reg a r12;
  emit_pop_reg a rbx;
  emit_pop_reg a rbp;
  emit_ret a

(** {1 Freestanding support: syscalls, arena, printing (XCA2 5.8)}

    The artifact is a static ELF executable: these routines replace every
    libc symbol the helpers used to call.  Runtime state lives in a 64-byte
    block whose address is kept in r13 (callee-saved; user functions never
    touch it):

      +0 arena_cur  +8 arena_end  +16..48 scratch (unused)

    Allocation is a bump arena over anonymous mmap; nothing is ever freed,
    which matches the existing `x.rc release/retain/reuse` no-ops. *)

let rt_state_bytes = 64

let emit_x_write (a : asm) : unit =
  define_label a "x_write";
  emit_mov_reg_imm a rax 1;
  emit_syscall a;
  emit_ret a

let emit_x_read (a : asm) : unit =
  define_label a "x_read";
  emit_mov_reg_imm a rax 0;
  emit_syscall a;
  emit_ret a

let emit_x_exit (a : asm) : unit =
  define_label a "x_exit";
  emit_mov_reg_imm a rax 231;
  emit_syscall a;
  emit_bytes a [ 0x0f; 0x0b ]

let emit_x_oom (a : asm) : unit =
  (* allocation failure: write a message and exit 1 *)
  define_label a "x_oom";
  emit_mov_reg_imm a rdi 2;
  let off = rodata_string a "out of memory\n" in
  emit_lea_rip_rodata a rsi off;
  emit_mov_reg_imm a rdx 14;
  emit_call_label a "x_write";
  emit_mov_reg_imm a rdi 1;
  emit_call_label a "x_exit"

let emit_x_mmap (a : asm) : unit =
  define_label a "x_mmap";
  emit_push_reg a rbx;
  emit_mov_reg_reg a rbx rdi;
  emit_xor_reg_reg a rdi;
  emit_mov_reg_reg a rsi rbx;
  emit_mov_reg_imm a rdx 3;
  emit_mov_reg_imm a r10 0x22;
  emit_mov_reg_imm a r8 (-1);
  emit_xor_reg_reg a r9;
  emit_mov_reg_imm a rax 9;
  emit_syscall a;
  emit_cmp_reg_imm32 a rax (-4096);
  emit_jcc_label a cc_ae "x_mmap.fail";
  emit_pop_reg a rbx;
  emit_ret a;
  define_label a "x_mmap.fail";
  emit_xor_reg_reg a rax;
  emit_pop_reg a rbx;
  emit_ret a

let emit_x_alloc (a : asm) : unit =
  (* rdi=size -> rax, 16-byte aligned; grows by mapping 64 MiB chunks *)
  define_label a "x_alloc";
  emit_push_reg a rbx;
  emit_push_reg a r12;
  emit_add_reg_imm32 a rdi 15;
  emit_and_reg_imm8 a rdi (-16);
  emit_mov_reg_reg a rbx rdi;
  emit_mov_reg_reg a rax r15;
  emit_load_reg_mem a rdx rax None 0;
  emit_lea_reg_mem a rcx rdx (Some (0, rbx)) 0;
  emit_load_reg_mem a rsi rax None 8;
  emit_cmp_reg_reg a rcx rsi;
  emit_jcc_label a cc_a "x_alloc.grow";
  emit_store_reg_mem a rcx rax None 0;
  emit_mov_reg_reg a rax rdx;
  emit_pop_reg a r12;
  emit_pop_reg a rbx;
  emit_ret a;
  define_label a "x_alloc.grow";
  emit_mov_reg_imm a rdi 0x4000000;
  emit_call_label a "x_mmap";
  emit_test_reg_reg a rax rax;
  emit_jcc_label a cc_e "x_alloc.oom";
  emit_mov_reg_reg a r12 rax;
  emit_add_reg_imm32 a r12 rt_state_bytes;
  emit_lea_reg_mem a rdx r12 (Some (0, rbx)) 0;
  emit_mov_reg_reg a rcx rax;
  emit_add_reg_imm32 a rcx 0x4000000;
  emit_mov_reg_reg a rax r15;
  emit_store_reg_mem a rdx rax None 0;
  emit_store_reg_mem a rcx rax None 8;
  emit_mov_reg_reg a rax r12;
  emit_pop_reg a r12;
  emit_pop_reg a rbx;
  emit_ret a;
  define_label a "x_alloc.oom";
  emit_mov_reg_imm a rdi 1;
  emit_call_label a "x_exit"

let emit_x_calloc (a : asm) : unit =
  (* rdi=count rsi=size -> rax; fresh mmap pages are already zero *)
  define_label a "x_calloc";
  emit_push_reg a rbx;
  emit_mov_reg_reg a rbx rdi;
  emit_imul_reg_reg a rbx rsi;
  emit_mov_reg_reg a rdi rbx;
  emit_call_label a "x_alloc";
  emit_pop_reg a rbx;
  emit_ret a

let emit_x_memcpy (a : asm) : unit =
  define_label a "x_memcpy";
  emit_mov_reg_reg a rcx rdx;
  emit_rep_movsb a;
  emit_ret a

let emit_x_strlen (a : asm) : unit =
  define_label a "x_strlen";
  emit_xor_reg_reg a rax;
  define_label a "x_strlen.loop";
  emit_load_byte_indexed a rcx rdi rax;
  emit_test_reg_reg a rcx rcx;
  emit_jcc_label a cc_e "x_strlen.done";
  emit_inc_reg a rax;
  emit_jmp_label a "x_strlen.loop";
  define_label a "x_strlen.done";
  emit_ret a

let emit_x_strcmp (a : asm) : unit =
  define_label a "x_strcmp";
  emit_xor_reg_reg a rcx;
  define_label a "x_strcmp.loop";
  emit_load_byte_indexed a rax rdi rcx;
  emit_load_byte_indexed a rdx rsi rcx;
  emit_cmp_reg_reg a rax rdx;
  emit_jcc_label a cc_ne "x_strcmp.diff";
  emit_test_reg_reg a rax rax;
  emit_jcc_label a cc_e "x_strcmp.equal";
  emit_inc_reg a rcx;
  emit_jmp_label a "x_strcmp.loop";
  define_label a "x_strcmp.diff";
  emit_sub_reg_reg a rax rdx;
  emit_ret a;
  define_label a "x_strcmp.equal";
  emit_xor_reg_reg a rax;
  emit_ret a

let emit_x_print_str (a : asm) : unit =
  (* rdi=ptr esi=newline? *)
  define_label a "x_print_str";
  emit_push_reg a rbp;
  emit_mov_reg_reg a rbp rsp;
  emit_push_reg a rbx;
  emit_push_reg a r12;
  emit_sub_rsp_imm a 8;
  emit_mov_reg_reg a rbx rdi;
  emit_mov_reg_reg a r12 rsi;
  emit_mov_reg_reg a rdi rbx;
  emit_call_label a "x_strlen";
  emit_mov_reg_reg a rdx rax;
  emit_mov_reg_imm a rdi 1;
  emit_mov_reg_reg a rsi rbx;
  emit_call_label a "x_write";
  emit_test_reg_reg a r12 r12;
  emit_jcc_label a cc_e "x_print_str.done";
  emit_mov_byte_mem_imm8 a rsp None 0 10;
  emit_mov_reg_imm a rdi 1;
  emit_mov_reg_reg a rsi rsp;
  emit_mov_reg_imm a rdx 1;
  emit_call_label a "x_write";
  define_label a "x_print_str.done";
  emit_add_rsp_imm a 8;
  emit_pop_reg a r12;
  emit_pop_reg a rbx;
  emit_pop_reg a rbp;
  emit_ret a

let emit_x_print_int (a : asm) : unit =
  (* rdi=value esi=newline? *)
  define_label a "x_print_int";
  emit_push_reg a rbp;
  emit_mov_reg_reg a rbp rsp;
  emit_push_reg a r12;
  emit_sub_rsp_imm a 8;
  emit_mov_reg_reg a r12 rsi;
  emit_call_label a "x_int_string";
  emit_mov_reg_reg a rdi rax;
  emit_mov_reg_reg a rsi r12;
  emit_call_label a "x_print_str";
  emit_add_rsp_imm a 8;
  emit_pop_reg a r12;
  emit_pop_reg a rbp;
  emit_ret a

let emit_x_print_float (a : asm) : unit =
  (* xmm0=value esi=newline? *)
  define_label a "x_print_float";
  emit_push_reg a rbp;
  emit_mov_reg_reg a rbp rsp;
  emit_push_reg a r12;
  emit_sub_rsp_imm a 8;
  emit_mov_reg_reg a r12 rsi;
  emit_call_label a "x_float_string";
  emit_mov_reg_reg a rdi rax;
  emit_mov_reg_reg a rsi r12;
  emit_call_label a "x_print_str";
  emit_add_rsp_imm a 8;
  emit_pop_reg a r12;
  emit_pop_reg a rbp;
  emit_ret a

let emit_x_print_char (a : asm) : unit =
  (* rdi=char esi=newline? *)
  define_label a "x_print_char";
  emit_push_reg a rbp;
  emit_mov_reg_reg a rbp rsp;
  emit_push_reg a r12;
  emit_sub_rsp_imm a 8;
  emit_mov_reg_reg a r12 rsi;
  emit_mov_reg_imm a rdi 2;
  emit_call_label a "x_alloc";
  emit_store_byte_reg_mem a rbx rax None 0;
  emit_mov_byte_mem_imm8 a rax None 1 0;
  emit_mov_reg_reg a rdi rax;
  emit_mov_reg_reg a rsi r12;
  emit_call_label a "x_print_str";
  emit_add_rsp_imm a 8;
  emit_pop_reg a r12;
  emit_pop_reg a rbp;
  emit_ret a

let emit_sqrt (a : asm) : unit =
  define_label a "x_sqrt";
  emit_sqrtsd a 0 0;
  emit_ret a

let emit_floor (a : asm) : unit =
  define_label a "x_floor";
  emit_roundsd a 0 0 1;
  emit_ret a

let emit_ceil (a : asm) : unit =
  define_label a "x_ceil";
  emit_roundsd a 0 0 2;
  emit_ret a

let emit_fabs (a : asm) : unit =
  define_label a "x_fabs";
  emit_movq_reg_xmm a rax 0;
  emit_shl_reg_imm8 a rax 1;
  emit_shr_reg_imm8 a rax 1;
  emit_movq_xmm_reg a 0 rax;
  emit_ret a

let emit_start (a : asm) (has_main : bool) : unit =
  define_label a "_start";
  emit_xor_reg_reg a rbp;
  emit_and_reg_imm8 a rsp (-16);
  emit_mov_reg_imm a rdi 0x4000000;
  emit_call_label a "x_mmap";
  emit_test_reg_reg a rax rax;
  emit_jcc_label a cc_e "x_oom";
  (* r15 = runtime state block (callee-saved, never used as scratch) *)
  emit_mov_reg_reg a r15 rax;
  emit_lea_reg_mem a rcx rax None rt_state_bytes;
  emit_store_reg_mem a rcx rax None 0;
  emit_mov_reg_reg a rdx rax;
  emit_add_reg_imm32 a rdx 0x4000000;
  emit_store_reg_mem a rdx rax None 8;
  if has_main then begin
    emit_call_label a "main";
    emit_mov_reg_reg a rdi rax
  end
  else emit_xor_reg_reg a rdi;
  emit_mov_reg_imm a rax 231;
  emit_syscall a;
  emit_bytes a [ 0x0f; 0x0b ]

let emit_runtime_helpers (a : asm) (has_main : bool) : (string * int) list =
  let start_list (name : string) : (string * int) list =
    [ (name, Hashtbl.find a.labels name) ]
  in
  emit_start a has_main;
  emit_x_oom a;
  emit_x_write a;
  emit_x_read a;
  emit_x_exit a;
  emit_x_mmap a;
  emit_x_alloc a;
  emit_x_calloc a;
  emit_x_memcpy a;
  emit_x_strlen a;
  emit_x_strcmp a;
  emit_x_print_str a;
  emit_x_print_int a;
  emit_x_print_float a;
  emit_x_print_char a;
  emit_sqrt a;
  emit_floor a;
  emit_ceil a;
  emit_fabs a;
  emit_list_new a "xlisti_new";
  emit_list_new a "xlistf_new";
  emit_list_push a "xlisti_push" false;
  emit_list_push a "xlistf_push" true;
  emit_xterm_new a;
  emit_string_concat a;
  emit_int_string a;
  emit_float_string a;
  emit_char_string a;
  emit_string_to_int a;
  emit_string_to_float a;
  emit_read_line a;
  List.concat
    (List.map start_list
       [ "_start"; "x_oom"; "x_write"; "x_read"; "x_exit"; "x_mmap"; "x_alloc";
         "x_calloc"; "x_memcpy"; "x_strlen"; "x_strcmp"; "x_print_str";
         "x_print_int"; "x_print_float"; "x_print_char"; "x_sqrt";
         "x_floor"; "x_ceil"; "x_fabs";
         "xlisti_new"; "xlistf_new"; "xlisti_push"; "xlistf_push";
         "xterm_new"; "x_string_concat"; "x_int_string";
         "x_float_string"; "x_char_string"; "x_string_to_int";
         "x_string_to_float"; "x_read_line" ])


(** {1 User-function code generation} *)

let x86_func_ops (m : module_) : operation list =
  List.filter (fun o -> o.op_dialect = "x.core" && o.op_name = "func") m.m_ops

let x86_func_name (op : operation) : string =
  match attr op "name" with Some n -> n | None -> "<anon>"

let x86_func_params (op : operation) : int list =
  match attr op "param_values" with
  | Some s -> parse_int_list s
  | None -> []

let x86_ty_map (fop : operation) : (int, string) Hashtbl.t =
  let tbl = Hashtbl.create 63 in
  List.iter
    (fun (k, v) ->
      if String.starts_with ~prefix:"local_ty_" k then
        match int_of_string_opt (String.sub k 9 (String.length k - 9)) with
        | Some vid -> Hashtbl.replace tbl vid v
        | None -> ())
    fop.op_attrs;
  (match fop.op_regions with
   | [] -> ()
   | region :: _ ->
       List.iter
         (fun blk ->
           List.iter
             (fun op ->
               match (attr op "ty", op.op_results) with
               | Some t, vid :: _ ->
                   if not (Hashtbl.mem tbl vid) then
                     Hashtbl.replace tbl vid t
               | _ -> ())
             blk.blk_ops)
         region.reg_blocks);
  tbl

let x86_is_float_ty (t : string) : bool = String.starts_with ~prefix:"float" t

(** A value whose static type is [dynamic] holds a raw 64-bit payload.
    [println(e)] / string concatenation on a [dynamic] value cannot know it
    is an integer, so codegen must not invent an [int64] display: an
    untyped-to-[dynamic] bridge only carries pointers and integers that the
    surrounding static types tell apart.  Operations that need the value's
    type (print, concat) reject [dynamic] instead of guessing wrong. *)
let x86_is_dynamic_ty (t : string) : bool = t = "dynamic"

let x86_global_names (m : module_) : (int, string) Hashtbl.t =
  let tbl = Hashtbl.create 31 in
  List.iter
    (fun fop ->
      (match fop.op_regions with
       | [] -> ()
       | region :: _ ->
           List.iter
             (fun blk ->
               List.iter
                 (fun op ->
                   if op.op_name = "global" then
                     match (op.op_results, attr op "name") with
                     | [ v ], Some n -> Hashtbl.replace tbl v n
                     | _ -> ())
                 blk.blk_ops)
             region.reg_blocks))
    (x86_func_ops m);
  tbl

let emit_user_function (a : asm) (globals : (int, string) Hashtbl.t)
    (fop : operation) (fail : string -> unit) : (string * int) list =
  let fname = x86_func_name fop in
  let params = x86_func_params fop in
  let blocks =
    match fop.op_regions with [] -> [] | r :: _ -> r.reg_blocks
  in
  let ty_map = x86_ty_map fop in
  let ty_of_vid (v : int) : string =
    match Hashtbl.find_opt ty_map v with Some t -> t | None -> "integer"
  in
  let ret_ty_str =
    match attr fop "return_ty" with Some t -> t | None -> "integer"
  in
  (* slot assignment: params first (in order), then every other vid *)
  let all_vids : (int, unit) Hashtbl.t = Hashtbl.create 127 in
  let add_vid v = Hashtbl.replace all_vids v () in
  List.iter add_vid params;
  List.iter
    (fun blk ->
      List.iter add_vid blk.blk_args;
      List.iter
        (fun op ->
          List.iter add_vid op.op_results;
          List.iter add_vid op.op_operands)
        blk.blk_ops)
    blocks;
  let other_vids =
    Hashtbl.fold (fun k _ acc -> k :: acc) all_vids []
    |> List.sort_uniq compare
    |> List.filter (fun v -> not (List.mem v params))
  in
  let slot_of : (int, int) Hashtbl.t = Hashtbl.create 127 in
  List.iteri (fun i v -> Hashtbl.replace slot_of v i) (params @ other_vids);
  let slot (v : int) : int =
    match Hashtbl.find_opt slot_of v with
    | Some s -> s
    | None ->
        (* a value with no home (should not happen): park in a scratch
           slot beyond the frame locals via a dedicated extra slot *)
        let s = Hashtbl.length slot_of in
        Hashtbl.replace slot_of v s;
        s
  in
  let nslots = Hashtbl.length slot_of in
  let frame_size = elf_align_up (nslots * 8) 16 in
  let label_of_block idx = fname ^ ":bb" ^ string_of_int idx in
  define_label a fname;
  let fn_offset = Hashtbl.find a.labels fname in
  emit_push_reg a rbp;
  emit_mov_reg_reg a rbp rsp;
  emit_push_reg a rbx;
  emit_push_reg a r12;
  if frame_size > 0 then emit_sub_rsp_imm32 a frame_size;
  (* incoming arguments -> slots *)
  let int_arg_regs = [| rdi; rsi; rdx; rcx; r8; r9 |] in
  let ii = ref 0 and fi = ref 0 in
  List.iter
    (fun v ->
      let t = ty_of_vid v in
      if x86_is_float_ty t then begin
        if !fi > 7 then fail "x86 backend: too many float arguments"
        else begin
          emit_store_float_slot a !fi (slot v);
          incr fi
        end
      end else if !ii <= 5 then begin
        emit_store_slot a int_arg_regs.(!ii) (slot v);
        incr ii
      end else begin
        (* stack argument at [rbp + 16 + 8*(ii-6)] *)
        emit_load_reg_mem a rax rbp None (16 + 8 * (!ii - 6));
        emit_store_slot a rax (slot v);
        incr ii
      end)
    params;
  let load_int (v : int) : unit = emit_load_slot a rax (slot v) in
  let load_float (v : int) : unit = emit_load_float_slot a 0 (slot v) in
  let store_int (v : int) : unit = emit_store_slot a rax (slot v) in
  let store_float (v : int) : unit = emit_store_float_slot a 0 (slot v) in
  let store_result (v : int) : unit =
    if x86_is_float_ty (ty_of_vid v) then store_float v else store_int v
  in
  let load_by_ty (v : int) : unit =
    if x86_is_float_ty (ty_of_vid v) then load_float v else load_int v
  in
  let gen_counter = ref 0 in
  let fresh_label (base : string) : string =
    incr gen_counter;
    base ^ "." ^ string_of_int !gen_counter
  in
  (* parallel copy for phi inputs: push all sources, pop into dests *)
  let emit_phi_moves (dsts : int list) (srcs : int list) : unit =
    let srcs =
      let extra = List.length dsts - List.length srcs in
      if extra > 0 then begin
        prerr_endline
          (Printf.sprintf "x86: phi arity dsts=%d srcs=%d in %s"
             (List.length dsts) (List.length srcs) fname);
        srcs @ List.init extra (fun _ -> 0)
      end else srcs
    in
    List.iter2
      (fun _dst src ->
        if x86_is_float_ty (ty_of_vid src) then begin
          load_float src;
          emit_sub_rsp_imm a 8;
          emit_store_float_mem_reg a 0 rsp None
        end else begin
          load_int src;
          emit_push_reg a rax
        end)
      dsts srcs;
    let rec pop_in_order = function
      | [] -> ()
      | dst :: rest ->
          if x86_is_float_ty (ty_of_vid dst) then begin
            emit_load_float_mem_reg a 0 rsp None;
            emit_add_rsp_imm a 8;
            emit_store_float_slot a 0 (slot dst)
          end else begin
            emit_pop_reg a rax;
            emit_store_slot a rax (slot dst)
          end;
          pop_in_order rest
    in
    (* stack pops come off in reverse order of the pushes *)
    pop_in_order (List.rev dsts)
  in
  List.iteri
    (fun bi blk ->
      define_label a (label_of_block bi);
      (* phi moves were emitted by predecessors; block args already live
         in their slots, but predecessors wrote through emit_phi_moves *)
      ignore blk;
      List.iteri
        (fun oi op ->
          let err_msg () =
            Printf.sprintf "x86 backend: unsupported op %s.%s in %s (bb%d op %d)"
              op.op_dialect op.op_name fname bi oi
          in
          let dst_vid =
            match op.op_results with [] -> -1 | v :: _ -> v
          in
          let operands = op.op_operands in
          let opnd i =
            try List.nth operands i with _ -> 0
          in
          let oty i = ty_of_vid (opnd i) in
          match (op.op_dialect, op.op_name) with
          | "x.core", "func" -> ()
          | "x.core", "const" ->
              let ty = match attr op "ty" with Some t -> t | None -> "integer" in
              let value = match attr op "value" with Some v -> v | None -> "0" in
              if ty = "float" then begin
                let fv =
                  match float_of_string_opt value with Some f -> f | None -> 0.0
                in
                let off = rodata_float a fv in
                emit_load_float_rodata a 0 off;
                store_float dst_vid
              end else if ty = "string" then begin
                let off = rodata_string a value in
                emit_lea_rip_rodata a rax off;
                store_int dst_vid
              end else begin
                let iv =
                  if ty = "boolean" then (if value = "true" then 1 else 0)
                  else if ty = "unit" then 0
                  else (match Int64.of_string_opt value with
                        | Some v -> Int64.to_int v
                        | None -> 0)
                in
                (* values that do not fit int32 use movabs via imm64 path *)
                (match Int64.of_string_opt value with
                 | Some v64 when ty = "integer" ->
                     emit_mov_reg_imm64 a rax v64
                 | _ -> emit_mov_reg_imm a rax iv);
                store_int dst_vid
              end
          | "x.core", "global" ->
              emit_mov_reg_imm a rax 0;
              store_int dst_vid
          | "x.core", "copy" ->
              load_by_ty (opnd 0);
              store_result dst_vid
          | "x.core", _
            when List.mem op.op_name
                   [ "add"; "sub"; "mul"; "div"; "rem"; "eq"; "ne"; "lt";
                     "le"; "gt"; "ge"; "and"; "or"; "concat" ] ->
              let mir =
                match attr op "mir_op" with Some m -> m | None -> op.op_name
              in
              let ta = oty 0 and tb = oty 1 in
              if (mir = "+" || mir = "++") && (ta = "string" || tb = "string") then begin
                (* left string -> rbx, right string -> r12, then concat *)
                let to_rbx (v : int) : unit =
                  let t = ty_of_vid v in
                  if t = "string" then load_int v
                  else if x86_is_float_ty t then begin
                    load_float v;
                    emit_call_symbol a "x_float_string"
                  end else if t = "character" then begin
                    load_int v;
                    emit_mov_reg_reg a rdi rax;
                    emit_call_symbol a "x_char_string"
                  end else begin
                    load_int v;
                    emit_mov_reg_reg a rdi rax;
                    emit_call_symbol a "x_int_string"
                  end;
                  emit_mov_reg_reg a rbx rax
                in
                let to_r12 (v : int) : unit =
                  let t = ty_of_vid v in
                  if t = "string" then load_int v
                  else if x86_is_float_ty t then begin
                    load_float v;
                    emit_call_symbol a "x_float_string"
                  end else if t = "character" then begin
                    load_int v;
                    emit_mov_reg_reg a rdi rax;
                    emit_call_symbol a "x_char_string"
                  end else begin
                    load_int v;
                    emit_mov_reg_reg a rdi rax;
                    emit_call_symbol a "x_int_string"
                  end;
                  emit_mov_reg_reg a r12 rax
                in
                to_rbx (opnd 0);
                to_r12 (opnd 1);
                emit_mov_reg_reg a rdi rbx;
                emit_mov_reg_reg a rsi r12;
                emit_call_symbol a "x_string_concat";
                store_int dst_vid
              end else if ta = "string" && tb = "string"
                       && List.mem mir [ "=="; "!="; "<"; "<="; ">"; ">=" ] then begin
                load_int (opnd 0);
                emit_mov_reg_reg a rdi rax;
                load_int (opnd 1);
                emit_mov_reg_reg a rsi rax;
                emit_call_label a "x_strcmp";
                emit_cmp_reg_imm8 a rax 0;
                let cc =
                  match mir with
                  | "==" -> cc_e
                  | "!=" -> cc_ne
                  | "<" -> cc_l
                  | "<=" -> cc_le
                  | ">" -> cc_g
                  | _ -> cc_ge
                in
                emit_setcc_al a cc;
                emit_movzbq_rax_al a;
                store_int dst_vid
              end else if x86_is_float_ty (ty_of_vid dst_vid) then begin
                load_float (opnd 0);
                emit_load_float_slot a 1 (slot (opnd 1));
                let opcode =
                  match mir with
                  | "+" -> 0x58
                  | "-" -> 0x5c
                  | "*" -> 0x59
                  | "/" -> 0x5e
                  | _ -> 0x58
                in
                emit_sse_binop a opcode 0 1;
                store_float dst_vid
              end else begin
                load_int (opnd 0);
                emit_load_slot a rcx (slot (opnd 1));
                (match mir with
                 | "+" -> emit_add_reg_reg a rax rcx
                 | "-" -> emit_sub_reg_reg a rax rcx
                 | "*" -> emit_imul_reg_reg a rax rcx
                 | "/" ->
                     emit_idiv_rcx a
                 | "%" ->
                     emit_idiv_rcx a;
                     emit_mov_reg_reg a rax rdx
                 | "==" | "!=" | "<" | "<=" | ">" | ">=" ->
                     emit_cmp_reg_reg a rax rcx;
                     let cc =
                       match mir with
                       | "==" -> cc_e
                       | "!=" -> cc_ne
                       | "<" -> cc_l
                       | "<=" -> cc_le
                       | ">" -> cc_g
                       | _ -> cc_ge
                     in
                     emit_setcc_al a cc;
                     emit_movzbq_rax_al a
                 | "&&" ->
                     let l_false = fresh_label (fname ^ ".andfalse") in
                     let l_done = fresh_label (fname ^ ".anddone") in
                     emit_test_reg_reg a rax rax;
                     emit_jcc_label a cc_e l_false;
                     emit_test_reg_reg a rcx rcx;
                     emit_jcc_label a cc_e l_false;
                     emit_mov_reg_imm a rax 1;
                     emit_jmp_label a l_done;
                     define_label a l_false;
                     emit_xor_reg_reg a rax;
                     define_label a l_done
                 | "||" ->
                     let l_true = fresh_label (fname ^ ".ortrue") in
                     let l_done = fresh_label (fname ^ ".ordone") in
                     emit_test_reg_reg a rax rax;
                     emit_jcc_label a cc_ne l_true;
                     emit_test_reg_reg a rcx rcx;
                     emit_jcc_label a cc_ne l_true;
                     emit_xor_reg_reg a rax;
                     emit_jmp_label a l_done;
                     define_label a l_true;
                     emit_mov_reg_imm a rax 1;
                     define_label a l_done
                 | _ -> fail (err_msg ()));
                store_int dst_vid
              end
          | "x.core", "neg" ->
              if x86_is_float_ty (ty_of_vid dst_vid) then begin
                emit_load_float_rodata a 1 (rodata_float a (-1.0));
                emit_load_float_slot a 0 (slot (opnd 0));
                emit_sse_binop a 0x59 0 1;
                store_float dst_vid
              end else begin
                load_int (opnd 0);
                emit_neg_reg a rax;
                store_int dst_vid
              end
          | "x.core", "not" ->
              load_int (opnd 0);
              emit_test_reg_reg a rax rax;
              emit_cmp_reg_imm8 a rax 0;
              emit_setcc_al a cc_e;
              emit_movzbq_rax_al a;
              store_int dst_vid
          | "x.core", "bitnot" ->
              load_int (opnd 0);
              emit_not_reg a rax;
              store_int dst_vid
          | "x.core", ("await" | "cast") ->
              let from_ty =
                match attr op "from_ty" with Some t -> t | None -> ""
              in
              let target_ty = ty_of_vid dst_vid in
              if op.op_name = "await" then begin
                load_by_ty (opnd 0);
                store_result dst_vid
              end else if target_ty = "string" then begin
                if from_ty = "character" then begin
                  load_int (opnd 0);
                  emit_mov_reg_reg a rdi rax;
                  emit_call_symbol a "x_char_string";
                  store_int dst_vid
                end else if x86_is_float_ty from_ty then begin
                  load_float (opnd 0);
                  emit_call_symbol a "x_float_string";
                  store_int dst_vid
                end else if from_ty = "boolean" then begin
                  let lt = fresh_label (fname ^ ".casttrue") in
                  let ld = fresh_label (fname ^ ".castdone") in
                  emit_cmp_slot_imm8 a (slot (opnd 0)) 0;
                  emit_jcc_label a cc_ne lt;
                  emit_lea_rip_rodata a rax (rodata_string a "false");
                  emit_jmp_label a ld;
                  define_label a lt;
                  emit_lea_rip_rodata a rax (rodata_string a "true");
                  define_label a ld;
                  store_int dst_vid
                end else if from_ty = "string" then begin
                  load_int (opnd 0);
                  store_int dst_vid
                end else begin
                  load_int (opnd 0);
                  emit_mov_reg_reg a rdi rax;
                  emit_call_symbol a "x_int_string";
                  store_int dst_vid
                end
              end else if x86_is_float_ty target_ty then begin
                if from_ty = "string" then begin
                  load_int (opnd 0);
                  emit_mov_reg_reg a rdi rax;
                  emit_call_symbol a "x_string_to_float";
                  store_float dst_vid
                end else begin
                  load_int (opnd 0);
                  emit_cvtsi2sd a 0 rax;
                  store_float dst_vid
                end
              end else if x86_is_float_ty from_ty then begin
                load_float (opnd 0);
                emit_cvttsd2si a rax 0;
                store_int dst_vid
              end else if from_ty = "string" then begin
                load_int (opnd 0);
                emit_mov_reg_reg a rdi rax;
                emit_call_symbol a "x_string_to_int";
                store_int dst_vid
              end else begin
                load_by_ty (opnd 0);
                store_result dst_vid
              end
          | "x.core", "len" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> oty 0
              in
              if base_ty = "string" then begin
                load_int (opnd 0);
                emit_mov_reg_reg a rdi rax;
                emit_call_label a "x_strlen";
                store_int dst_vid
              end else begin
                load_int (opnd 0);
                emit_load_reg_mem a rax rax None 0;
                store_int dst_vid
              end
          | "x.core", "index" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> oty 0
              in
              load_int (opnd 0);
              emit_load_slot a rcx (slot (opnd 1));
              if base_ty = "string" then begin
                emit_movzbq_reg_index a rax rax rcx;
                store_int dst_vid
              end else if String.starts_with ~prefix:"(" base_ty then begin
                emit_load_reg_mem a rdx rax None 16;
                if x86_is_float_ty (ty_of_vid dst_vid) then begin
                  emit_load_float_mem_reg a 0 rdx (Some (3, rcx));
                  store_float dst_vid
                end else begin
                  emit_load_reg_mem a rax rdx (Some (3, rcx)) 0;
                  store_int dst_vid
                end
              end else if x86_is_float_ty (ty_of_vid dst_vid) then begin
                emit_load_reg_mem a rdx rax None 16;
                emit_load_float_mem_reg a 0 rdx (Some (3, rcx));
                store_float dst_vid
              end else begin
                emit_load_reg_mem a rdx rax None 16;
                emit_load_reg_mem a rax rdx (Some (3, rcx)) 0;
                store_int dst_vid
              end
          | "x.core", "ctor_tag" ->
              load_int (opnd 0);
              emit_load_reg_mem a rax rax None 0;
              store_int dst_vid
          | "x.core", ("ctor_arg" | "field") ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some i -> i | None -> 0)
                | None -> 0
              in
              load_int (opnd 0);
              emit_load_reg_mem a rdx rax None 16;
              emit_mov_reg_imm a rcx idx;
              if x86_is_float_ty (ty_of_vid dst_vid) then begin
                emit_load_float_mem_reg a 0 rdx (Some (3, rcx));
                store_float dst_vid
              end else begin
                emit_load_reg_mem a rax rdx (Some (3, rcx)) 0;
                store_int dst_vid
              end
          | "x.core", "field_set" ->
              let idx =
                match attr op "index" with
                | Some s -> (match int_of_string_opt s with Some i -> i | None -> 0)
                | None -> 0
              in
              let value_ty =
                match attr op "value_ty" with Some t -> t | None -> "integer"
              in
              load_int (opnd 0);
              emit_load_reg_mem a rdx rax None 16;
              emit_mov_reg_imm a rcx idx;
              if x86_is_float_ty value_ty then begin
                emit_load_float_slot a 0 (slot (opnd 1));
                emit_store_float_mem_reg a 0 rdx (Some (3, rcx))
              end else begin
                emit_load_slot a r8 (slot (opnd 1));
                emit_store_reg_mem a r8 rdx (Some (3, rcx)) 0
              end;
              load_int (opnd 0);
              store_int dst_vid
          | "x.core", "list_push" ->
              let base_ty = oty 0 in
              let is_float_list =
                String.starts_with ~prefix:"list<float>" base_ty
              in
              load_int (opnd 0);
              emit_mov_reg_reg a rdi rax;
              if is_float_list then begin
                emit_load_float_slot a 0 (slot (opnd 1));
                emit_call_symbol a "xlistf_push"
              end else begin
                emit_load_slot a rsi (slot (opnd 1));
                emit_call_symbol a "xlisti_push"
              end;
              store_int dst_vid
          | "x.core", "list_set" ->
              let base_ty =
                match attr op "base_ty" with Some t -> t | None -> oty 0
              in
              load_int (opnd 0);
              emit_load_reg_mem a rdx rax None 16;
              emit_load_slot a rcx (slot (opnd 1));
              if String.starts_with ~prefix:"list<float>" base_ty then begin
                emit_load_float_slot a 0 (slot (opnd 2));
                emit_store_float_mem_reg a 0 rdx (Some (3, rcx))
              end else begin
                emit_load_slot a r8 (slot (opnd 2));
                emit_store_reg_mem a r8 rdx (Some (3, rcx)) 0
              end;
              load_int (opnd 0);
              store_int dst_vid
          | "x.rc", "alloc" ->
              let kind =
                match attr op "alloc_kind" with Some k -> k | None -> ""
              in
              if kind = "aggregate_list" then begin
                let dest_ty = ty_of_vid dst_vid in
                let count = List.length operands in
                emit_mov_reg_imm a rdi count;
                if String.starts_with ~prefix:"list<float>" dest_ty then
                  emit_call_symbol a "xlistf_new"
                else
                  emit_call_symbol a "xlisti_new";
                emit_store_slot a rax (slot dst_vid);
                List.iteri
                  (fun i src ->
                    emit_load_slot a rax (slot dst_vid);
                    emit_load_reg_mem a rdx rax None 16;
                    if String.starts_with ~prefix:"list<float>" dest_ty then begin
                      emit_load_float_slot a 0 (slot src);
                      emit_mov_reg_imm a rcx i;
                      emit_store_float_mem_reg a 0 rdx (Some (3, rcx))
                    end else begin
                      emit_load_slot a rcx (slot src);
                      emit_mov_reg_imm a r8 i;
                      emit_store_reg_mem a rcx rdx (Some (3, r8)) 0
                    end)
                  operands
              end else if kind = "ctor" || kind = "aggregate_record" then begin
                let tag =
                  match attr op "tag_id" with
                  | Some s -> (match int_of_string_opt s with Some i -> i | None -> 0)
                  | None -> 0
                in
                let tys_str =
                  match attr op (if kind = "ctor" then "arg_tys" else "field_tys") with
                  | Some s -> String.split_on_char ';' s
                  | None -> []
                in
                let indices =
                  if kind = "ctor" then List.init (List.length operands) (fun i -> i)
                  else
                    (match attr op "field_indices" with
                     | Some s ->
                         List.filter_map int_of_string_opt
                           (String.split_on_char ',' s)
                     | None -> List.init (List.length operands) (fun i -> i))
                in
                emit_mov_reg_imm a rdi tag;
                emit_mov_reg_imm a rsi (List.length operands);
                emit_call_symbol a "xterm_new";
                emit_store_slot a rax (slot dst_vid);
                List.iteri
                  (fun i src ->
                    let ty_i =
                      try List.nth tys_str i with _ -> "integer"
                    in
                    let slot_idx =
                      try List.nth indices i with _ -> i
                    in
                    emit_load_slot a rax (slot dst_vid);
                    emit_load_reg_mem a rdx rax None 16;
                    emit_mov_reg_imm a rcx slot_idx;
                    if x86_is_float_ty ty_i then begin
                      emit_load_float_slot a 0 (slot src);
                      emit_store_float_mem_reg a 0 rdx (Some (3, rcx))
                    end else begin
                      emit_load_slot a r8 (slot src);
                      emit_store_reg_mem a r8 rdx (Some (3, rcx)) 0
                    end)
                  operands
              end else fail (err_msg ())
          | "x.rc", ("retain" | "release" | "reuse") -> ()
          | "x.core", "call" ->
              let callee_attr = attr op "callee" in
              let callee_name =
                match callee_attr with
                | Some n -> Some n
                | None -> (
                    match operands with
                    | callee_vid :: _ ->
                        (match Hashtbl.find_opt globals callee_vid with
                         | Some n -> Some n
                         | None -> None)
                    | [] -> None)
              in
              let callee =
                match callee_name with
                | Some n ->
                    if String.starts_with ~prefix:"fn:" n then
                      String.sub n 3 (String.length n - 3)
                    else n
                | None -> ""
              in
              let arg_vids =
                match operands with _ :: rest -> rest | [] -> []
              in
              if String.starts_with ~prefix:"effect:" callee then
                fail ("x86 backend: effect call not supported: " ^ callee)
              else if callee = "sqrt" || callee = "floor" || callee = "fabs" then begin
                emit_load_float_slot a 0 (slot (opnd 1));
                emit_call_label a ("x_" ^ callee);
                store_float dst_vid
              end else if callee = "println" || callee = "print" then begin
                let newline = if callee = "println" then 1 else 0 in
                let arg_ty = ty_of_vid (opnd 1) in
                emit_mov_reg_imm a rsi newline;
                if arg_ty = "string" then begin
                  emit_load_slot a rdi (slot (opnd 1));
                  emit_call_label a "x_print_str"
                end
                else if arg_ty = "character" || arg_ty = "char" then begin
                  emit_load_slot a rdi (slot (opnd 1));
                  emit_call_label a "x_print_char"
                end
                else if x86_is_float_ty arg_ty then begin
                  emit_load_float_slot a 0 (slot (opnd 1));
                  emit_call_label a "x_print_float"
                end
                else begin
                  emit_load_slot a rdi (slot (opnd 1));
                  emit_call_label a "x_print_int"
                end;
                emit_mov_reg_imm a rax 0;
                store_int dst_vid
              end else if callee = "read_line" then begin
                emit_call_label a "x_read_line";
                store_int dst_vid
              end else if callee = "" then
                fail "x86 backend: indirect calls are not supported"
              else begin
                let int_arg_vids =
                  List.filter
                    (fun v -> not (x86_is_float_ty (ty_of_vid v)))
                    arg_vids
                in
                let stack_args =
                  List.filteri (fun i _ -> i >= 6) int_arg_vids
                in
                let nstack = List.length stack_args in
                let pad = if nstack mod 2 = 1 then 8 else 0 in
                if pad > 0 then emit_sub_rsp_imm a pad;
                List.iter
                  (fun v ->
                    emit_load_slot a rax (slot v);
                    emit_push_reg a rax)
                  (List.rev stack_args);
                let ii = ref 0 and fi = ref 0 in
                List.iter
                  (fun v ->
                    let t = ty_of_vid v in
                    if x86_is_float_ty t then begin
                      if !fi > 7 then fail "x86 backend: too many float arguments"
                      else begin
                        emit_load_float_slot a !fi (slot v);
                        incr fi
                      end
                    end else if !ii <= 5 then begin
                      emit_load_slot a int_arg_regs.(!ii) (slot v);
                      incr ii
                    end else incr ii)
                  arg_vids;
                emit_call_symbol a callee;
                if nstack > 0 then
                  emit_add_rsp_imm32 a (nstack * 8 + pad);
                store_result dst_vid
              end
          | "x.core", "goto" ->
              let target_idx =
                match attr op "target" with
                | Some s -> (match int_of_string_opt s with Some i -> i | None -> 0)
                | None -> 0
              in
              let tb = List.nth blocks target_idx in
              emit_phi_moves tb.blk_args operands;
              emit_jmp_label a (label_of_block target_idx)
          | "x.core", "branch" ->
              let tac =
                match attr op "then_arg_count" with
                | Some s -> (match int_of_string_opt s with Some v -> v | None -> 0)
                | None -> 0
              in
              let then_args =
                let rec take n = function
                  | [] -> []
                  | _ :: xs when n = 0 -> []
                  | x :: xs -> x :: take (n - 1) xs
                in
                take tac (match operands with [] -> [] | _ :: r -> r)
              in
              let else_args =
                let rec drop n xs =
                  if n <= 0 then xs
                  else match xs with [] -> [] | _ :: rest -> drop (n - 1) rest
                in
                drop tac (match operands with [] -> [] | _ :: r -> r)
              in
              let then_idx =
                match attr op "then" with
                | Some s -> (match int_of_string_opt s with Some i -> i | None -> 0)
                | None -> 0
              in
              let else_idx =
                match attr op "else" with
                | Some s -> (match int_of_string_opt s with Some i -> i | None -> 0)
                | None -> 0
              in
              let then_blk = List.nth blocks then_idx in
              let else_blk = List.nth blocks else_idx in
              let l_then = fresh_label (fname ^ ".then") in
              let l_else = fresh_label (fname ^ ".else") in
              let l_end = fresh_label (fname ^ ".bend") in
              (* test condition *)
              if x86_is_float_ty (ty_of_vid (opnd 0)) then begin
                emit_load_float_slot a 0 (slot (opnd 0));
                emit_load_float_rodata a 1 (rodata_float a 0.0);
                emit_ucomisd_xmm0_xmm1 a;
                emit_jcc_label a cc_e l_else;
                emit_jcc_label a 1 l_else (* parity/unordered -> else *)
              end else begin
                emit_cmp_slot_imm8 a (slot (opnd 0)) 0;
                emit_jcc_label a cc_e l_else
              end;
              emit_jmp_label a l_then;
              define_label a l_else;
              emit_phi_moves else_blk.blk_args else_args;
              emit_jmp_label a (label_of_block else_idx);
              define_label a l_then;
              emit_phi_moves then_blk.blk_args then_args;
              emit_jmp_label a (label_of_block then_idx);
              define_label a l_end;
              ignore l_end
          | "x.core", "return" ->
              (match operands with
               | [] -> emit_xor_reg_reg a rax
               | v :: _ ->
                   if x86_is_float_ty ret_ty_str then load_float v
                   else load_int v);
              emit_jmp_label a (fname ^ ":epilogue")
          | "x.core", "unreachable" ->
              emit_bytes a [ 0x0f; 0x0b ]
          | _ -> fail (err_msg ()))
        blk.blk_ops)
    blocks;
  define_label a (fname ^ ":epilogue");
  if frame_size > 0 then emit_add_rsp_imm32 a frame_size;
  emit_pop_reg a r12;
  emit_pop_reg a rbx;
  emit_leave a;
  emit_ret a;
  [ (fname, fn_offset) ]

let emit ?(exe = true) (_target : X_abi.target) (m : module_) :
    (string, string) result =
  let a = create_asm () in
  let err : string option ref = ref None in
  let fail msg = if !err = None then err := Some msg in
  let funcs = x86_func_ops m in
  let has_main =
    List.exists (fun fop -> x86_func_name fop = "main") funcs
  in
  let defined = ref (emit_runtime_helpers a has_main) in
  let globals = x86_global_names m in
  List.iter
    (fun fop ->
      let defs = emit_user_function a globals fop fail in
      defined := defs @ !(defined))
    funcs;
  (* Every external symbol must have an in-object implementation: that is
     the freestanding contract.  Resolve libc-shaped names to the runtime
     routines emitted above; anything else is a compile error. *)
  let libc_aliases =
    [ ("malloc", "x_alloc"); ("calloc", "x_calloc"); ("memcpy", "x_memcpy");
      ("strlen", "x_strlen"); ("strcmp", "x_strcmp"); ("read", "x_read");
      ("write", "x_write"); ("sqrt", "x_sqrt"); ("floor", "x_floor");
      ("ceil", "x_ceil"); ("fabs", "x_fabs") ]
  in
  let resolve_symbol name =
    if Hashtbl.mem a.labels name then Some name
    else
      match List.assoc_opt name libc_aliases with
      | Some target -> Some target
      | None -> None
  in
  let fixups = ref [] in
  List.iter
    (fun (off, kind) ->
      match kind with
      | Ext_symbol name -> (
          match resolve_symbol name with
          | Some internal ->
              (* in-object: patch like any internal label *)
              a.patches := (off, internal) :: !(a.patches)
          | None ->
              fail
                (Printf.sprintf
                   "x86 freestanding: external '%s' has no in-object \
                    implementation" name);
              fixups := (off, kind) :: !fixups)
      | Rodata_offset _ -> fixups := (off, kind) :: !fixups)
    !(a.fixups);
  let fixups = List.rev !fixups in
  match !err with
  | Some e -> Error e
  | None ->
      (* apply internal label patches *)
      let text = Bytes.of_string (Buffer.contents a.buf) in
      List.iter
        (fun (off, name) ->
          match Hashtbl.find_opt a.labels name with
          | Some target ->
              let disp = target - (off + 4) in
              for i = 0 to 3 do
                Bytes.set text (off + i)
                  (Char.chr ((disp lsr (8 * i)) land 0xff))
              done
          | None -> fail ("x86 backend: undefined label " ^ name))
        !(a.patches);
      (match !err with
       | Some e -> Error e
       | None ->
           let rodata = Bytes.of_string (Buffer.contents a.rodata) in
           Ok (build_elf ~exe text rodata !(defined) fixups))

