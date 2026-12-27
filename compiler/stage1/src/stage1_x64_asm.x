// X stage1 self-hosting compiler: pure-X x86_64 instruction encoder (module stage1_x64_asm)
//
// A small, dependency-free x86_64 machine-code assembler buffer intended for
// the future direct native backend (no C compiler and no third-party code).
// Everything here is deterministic: the same calls always append the same
// bytes, and label displacements are resolved purely from buffer offsets.
//
// Public API (all names are prefixed `stage1_x64_`, buffer helpers additionally
// use `stage1_x64_asm_`):
//
//   Buffer / raw emission:
//     stage1_x64_asm_new() -> Stage1X64Asm
//     stage1_x64_asm_length(buf) -> integer
//     stage1_x64_asm_emit_byte(mutable buf, value)      // 0..255
//     stage1_x64_asm_emit_bytes(mutable buf, values)
//     stage1_x64_emit_imm8(mutable buf, value)          // -128..255, one byte
//     stage1_x64_emit_imm16(mutable buf, value)         // -32768..65535, LE
//     stage1_x64_emit_imm32(mutable buf, value)         // -2^31..2^32-1, LE
//     stage1_x64_emit_imm64(mutable buf, value)         // any int64, LE
//
//   Labels / fixups / finishing:
//     stage1_x64_asm_label(mutable buf, name)           // bind label here
//     stage1_x64_asm_finish(buf) -> Result<[integer], Stage1X64AsmError>
//     stage1_x64_asm_finish_or_fail(buf) -> [integer]   // throws on error
//     stage1_x64_jmp(mutable buf, label)                // E9 rel32
//     stage1_x64_jcc(mutable buf, cc, label)            // 0F 8x rel32
//     stage1_x64_call_label(mutable buf, label)         // E8 rel32
//     stage1_x64_call_reg(mutable buf, reg)             // FF /2
//
//   Stack / control / prologue:
//     stage1_x64_push, stage1_x64_pop, stage1_x64_ret, stage1_x64_leave,
//     stage1_x64_nop, stage1_x64_syscall,
//     stage1_x64_sub_rsp(mutable buf, amount),
//     stage1_x64_prologue(mutable buf, frame_size),
//     stage1_x64_epilogue(mutable buf)
//
//   Moves / LEA (64-bit convenience forms plus width-aware `_w` forms):
//     stage1_x64_mov_reg_reg / stage1_x64_mov_reg_reg_w
//     stage1_x64_mov_reg_imm64 / stage1_x64_mov_reg_imm32
//     stage1_x64_mov_reg_imm32_sext64 / stage1_x64_mov_reg_imm_w
//     stage1_x64_mov_reg_mem / stage1_x64_mov_reg_mem_w
//     stage1_x64_mov_mem_reg / stage1_x64_mov_mem_reg_w
//     stage1_x64_lea_reg_mem / stage1_x64_lea_reg_mem_w
//
//   Arithmetic / logic (64-bit convenience forms plus width-aware `_w` forms):
//     stage1_x64_alu_reg_reg_w, stage1_x64_alu_reg_imm_w
//     stage1_x64_add_reg_reg, add_reg_imm32; sub; and; or; xor; cmp
//     stage1_x64_test_reg_reg, test_reg_imm32
//     stage1_x64_imul_reg_reg, imul_reg_imm32, imul_reg_reg_imm32
//
// Register model:
//   Stage1X64Reg covers the 16 GPR codes rax..r15 (rsp/rbp/rsi/rdi included).
//   Width is selected with Stage1X64Width (w8/w16/w32/w64).  8-bit operations
//   use the low-byte names al, cl, dl, bl, spl, bpl, sil, dil, r8b..r15b:
//   codes 4..7 always get a REX prefix so they mean spl/bpl/sil/dil rather than
//   ah/ch/dh/bh.  High-byte registers (ah/ch/dh/bh) are intentionally not
//   representable.
//
// Immediates:
//   The imm8/imm16/imm32 emitters accept either the signed or unsigned spelling
//   of the same bit pattern (for example -1 or 255 for imm8, -1 or 0xFFFFFFFF
//   for imm32).  64-bit 80/81/F7/69 forms with an imm32 immediate sign-extend
//   that 32-bit value to 64 bits as x86_64 requires, so `test rax, 0x80000000`
//   tests 0xFFFFFFFF80000000; use movabs (mov_reg_imm64) for arbitrary 64-bit
//   constants.
//
// Memory addressing:
//   `[base + disp]` only, where base is any GPR and disp is the selected
//   displacement width.  The encoder picks disp0/disp8/disp32 automatically
//   (mod=01 disp8=0 for rbp/r13 with displacement 0; SIB is emitted for
//   rsp/r12).  There is no index*scale, RIP-relative, base-less absolute, or
//   64-bit-displacement form yet.
//
// Error model:
//   Invalid operands/immediates/displacements/duplicate labels throw
//   Stage1X64AsmError (and are validated before bytes are appended).  Unknown
//   labels are reported by stage1_x64_asm_finish as Result.error with a
//   Stage1X64AsmError payload; stage1_x64_asm_finish_or_fail rethrows it as a
//   typed exception.  `finish` never mutates the buffer.
//
// How `finish` resolves labels:
//   Each E9/E8/0F 8x instruction reserves four zero bytes for rel32 and records
//   a fixup { label, offset } where `offset` is the first rel32 byte.  At finish
//   time rel32 = label_offset - (offset + 4).  Forward and backward references
//   are both resolved because every fixup is patched only after all labels have
//   been bound.
//
// Limitations (prototype scope):
//   - No floating point/SSE/AVX, no multiplication/division other than the
//     two/three-operand IMUL forms, no shifts/rotates, no setcc/cmov/movzx/
//     movsx, no byte-swap, no segment prefixes, no alignment padding, no ELF/
//     PE/COFF container output.  Encoding only; calling conventions and stack
//     alignment are the backend's responsibility.

module stage1_x64_asm

// ---------------------------------------------------------------- errors / types

record Stage1X64AsmError {
    message: string,
}

function stage1_x64_fail(message: string) {
    throw Stage1X64AsmError(message: message)
}

choice Stage1X64Reg {
    r_rax,
    r_rcx,
    r_rdx,
    r_rbx,
    r_rsp,
    r_rbp,
    r_rsi,
    r_rdi,
    r_r8,
    r_r9,
    r_r10,
    r_r11,
    r_r12,
    r_r13,
    r_r14,
    r_r15,
}

choice Stage1X64Width {
    w8,
    w16,
    w32,
    w64,
}

choice Stage1X64Alu {
    alu_add,
    alu_and,
    alu_sub,
    alu_or,
    alu_xor,
    alu_cmp,
}

choice Stage1X64Cc {
    cc_o,
    cc_no,
    cc_b,
    cc_ae,
    cc_e,
    cc_ne,
    cc_be,
    cc_a,
    cc_s,
    cc_ns,
    cc_p,
    cc_np,
    cc_l,
    cc_ge,
    cc_le,
    cc_g,
}

record Stage1X64Label {
    name: string,
    offset: integer,
}

record Stage1X64Fixup {
    label: string,
    offset: integer,
}

record Stage1X64Asm {
    code: [integer],
    labels: [Stage1X64Label],
    fixups: [Stage1X64Fixup],
}

// ---------------------------------------------------------------- register / width helpers

function stage1_x64_reg_code(reg: Stage1X64Reg) -> integer {
    when reg is {
        Stage1X64Reg.r_rax => { return 0 }
        Stage1X64Reg.r_rcx => { return 1 }
        Stage1X64Reg.r_rdx => { return 2 }
        Stage1X64Reg.r_rbx => { return 3 }
        Stage1X64Reg.r_rsp => { return 4 }
        Stage1X64Reg.r_rbp => { return 5 }
        Stage1X64Reg.r_rsi => { return 6 }
        Stage1X64Reg.r_rdi => { return 7 }
        Stage1X64Reg.r_r8 => { return 8 }
        Stage1X64Reg.r_r9 => { return 9 }
        Stage1X64Reg.r_r10 => { return 10 }
        Stage1X64Reg.r_r11 => { return 11 }
        Stage1X64Reg.r_r12 => { return 12 }
        Stage1X64Reg.r_r13 => { return 13 }
        Stage1X64Reg.r_r14 => { return 14 }
        Stage1X64Reg.r_r15 => { return 15 }
    }
    return 0
}

function stage1_x64_reg_low3(reg: Stage1X64Reg) -> integer {
    return stage1_x64_reg_code(reg) & 7
}

function stage1_x64_reg_ext(reg: Stage1X64Reg) -> integer {
    if stage1_x64_reg_code(reg) >= 8 then {
        return 1
    }
    return 0
}

// For 8-bit operands, codes 4..7 name spl/bpl/sil/dil and require a REX prefix
// (codes 0..3 are al/cl/dl/bl and codes 8..15 already emit REX.B/REX.R).
function stage1_x64_byte_reg_forced(reg: Stage1X64Reg) -> boolean {
    let code = stage1_x64_reg_code(reg)
    return code >= 4 and code <= 7
}

function stage1_x64_width_bits(width: Stage1X64Width) -> integer {
    when width is {
        Stage1X64Width.w8 => { return 8 }
        Stage1X64Width.w16 => { return 16 }
        Stage1X64Width.w32 => { return 32 }
        Stage1X64Width.w64 => { return 64 }
    }
    return 64
}

function stage1_x64_bool_bit(flag: boolean) -> integer {
    if flag then {
        return 1
    }
    return 0
}

function stage1_x64_cc_code(cc: Stage1X64Cc) -> integer {
    when cc is {
        Stage1X64Cc.cc_o => { return 0 }
        Stage1X64Cc.cc_no => { return 1 }
        Stage1X64Cc.cc_b => { return 2 }
        Stage1X64Cc.cc_ae => { return 3 }
        Stage1X64Cc.cc_e => { return 4 }
        Stage1X64Cc.cc_ne => { return 5 }
        Stage1X64Cc.cc_be => { return 6 }
        Stage1X64Cc.cc_a => { return 7 }
        Stage1X64Cc.cc_s => { return 8 }
        Stage1X64Cc.cc_ns => { return 9 }
        Stage1X64Cc.cc_p => { return 10 }
        Stage1X64Cc.cc_np => { return 11 }
        Stage1X64Cc.cc_l => { return 12 }
        Stage1X64Cc.cc_ge => { return 13 }
        Stage1X64Cc.cc_le => { return 14 }
        Stage1X64Cc.cc_g => { return 15 }
    }
    return 0
}

// Low opcode byte for `OP r/m, r` (the 8-bit form); the 16/32/64-bit form is
// this value + 1 (for example ADD: 00 -> 01, CMP: 38 -> 39).
function stage1_x64_alu_opcode_base(op: Stage1X64Alu) -> integer {
    when op is {
        Stage1X64Alu.alu_add => { return 0x00 }
        Stage1X64Alu.alu_or => { return 0x08 }
        Stage1X64Alu.alu_and => { return 0x20 }
        Stage1X64Alu.alu_sub => { return 0x28 }
        Stage1X64Alu.alu_xor => { return 0x30 }
        Stage1X64Alu.alu_cmp => { return 0x38 }
    }
    return 0x00
}

// ModRM /ext value for the 0x81 (0x80 for 8-bit) immediate forms.
function stage1_x64_alu_ext(op: Stage1X64Alu) -> integer {
    when op is {
        Stage1X64Alu.alu_add => { return 0 }
        Stage1X64Alu.alu_or => { return 1 }
        Stage1X64Alu.alu_and => { return 4 }
        Stage1X64Alu.alu_sub => { return 5 }
        Stage1X64Alu.alu_xor => { return 6 }
        Stage1X64Alu.alu_cmp => { return 7 }
    }
    return 0
}

// ---------------------------------------------------------------- range validation

function stage1_x64_require_imm8(value: integer) {
    if value < -128 or value > 255 then {
        stage1_x64_fail("imm8 out of range (-128..255): " + string(value))
    }
}

function stage1_x64_require_imm16(value: integer) {
    if value < -32768 or value > 65535 then {
        stage1_x64_fail("imm16 out of range (-32768..65535): " + string(value))
    }
}

function stage1_x64_require_imm32(value: integer) {
    if value < -2147483648 or value > 4294967295 then {
        stage1_x64_fail("imm32 out of range (-2147483648..4294967295): " + string(value))
    }
}

function stage1_x64_require_disp32(value: integer) {
    if value < -2147483648 or value > 2147483647 then {
        stage1_x64_fail("memory displacement out of 32-bit signed range: " + string(value))
    }
}

// ---------------------------------------------------------------- buffer / emission

function stage1_x64_asm_new() -> Stage1X64Asm {
    let mutable code: [integer] = []
    let mutable labels: [Stage1X64Label] = []
    let mutable fixups: [Stage1X64Fixup] = []
    return Stage1X64Asm(code: code, labels: labels, fixups: fixups)
}

function stage1_x64_asm_length(buf: Stage1X64Asm) -> integer {
    return buf.code.length()
}

function stage1_x64_asm_emit_byte(mutable buf: Stage1X64Asm, value: integer) {
    if value < 0 or value > 255 then {
        stage1_x64_fail("byte value out of range (0..255): " + string(value))
    }
    buf.code.push(value)
}

function stage1_x64_asm_emit_bytes(mutable buf: Stage1X64Asm, values: [integer]) {
    let mutable i = 0
    while i < values.length() {
        let value = values[i]
        if value < 0 or value > 255 then {
            stage1_x64_fail("byte value out of range (0..255): " + string(value))
        }
        i += 1
    }
    i = 0
    while i < values.length() {
        buf.code.push(values[i])
        i += 1
    }
}

function stage1_x64_emit_imm8(mutable buf: Stage1X64Asm, value: integer) {
    stage1_x64_require_imm8(value)
    stage1_x64_asm_emit_byte(buf, value & 255)
}

function stage1_x64_emit_imm16(mutable buf: Stage1X64Asm, value: integer) {
    stage1_x64_require_imm16(value)
    stage1_x64_asm_emit_byte(buf, value & 255)
    stage1_x64_asm_emit_byte(buf, (value >> 8) & 255)
}

function stage1_x64_emit_imm32(mutable buf: Stage1X64Asm, value: integer) {
    stage1_x64_require_imm32(value)
    stage1_x64_asm_emit_byte(buf, value & 255)
    stage1_x64_asm_emit_byte(buf, (value >> 8) & 255)
    stage1_x64_asm_emit_byte(buf, (value >> 16) & 255)
    stage1_x64_asm_emit_byte(buf, (value >> 24) & 255)
}

function stage1_x64_emit_imm64(mutable buf: Stage1X64Asm, value: integer) {
    stage1_x64_asm_emit_byte(buf, value & 255)
    stage1_x64_asm_emit_byte(buf, (value >> 8) & 255)
    stage1_x64_asm_emit_byte(buf, (value >> 16) & 255)
    stage1_x64_asm_emit_byte(buf, (value >> 24) & 255)
    stage1_x64_asm_emit_byte(buf, (value >> 32) & 255)
    stage1_x64_asm_emit_byte(buf, (value >> 40) & 255)
    stage1_x64_asm_emit_byte(buf, (value >> 48) & 255)
    stage1_x64_asm_emit_byte(buf, (value >> 56) & 255)
}

// ---------------------------------------------------------------- prefixes / ModRM / SIB

function stage1_x64_emit_width_prefix(mutable buf: Stage1X64Asm, width: Stage1X64Width) {
    if stage1_x64_width_bits(width) == 16 then {
        stage1_x64_asm_emit_byte(buf, 0x66)
    }
}

// Emits REX only when it changes the encoding: W=1, any R/X/B extension bit,
// or a forced prefix for 8-bit codes 4..7.
function stage1_x64_emit_rex(mutable buf: Stage1X64Asm, w_bit: integer, r_ext: integer, x_ext: integer, b_ext: integer, force: boolean) {
    if w_bit != 0 or r_ext != 0 or x_ext != 0 or b_ext != 0 or force then {
        let prefix = 0x40 | (w_bit << 3) | (r_ext << 2) | (x_ext << 1) | b_ext
        stage1_x64_asm_emit_byte(buf, prefix)
    }
}

function stage1_x64_emit_modrm_reg(mutable buf: Stage1X64Asm, reg_field: Stage1X64Reg, rm: Stage1X64Reg) {
    let modrm = 0xC0 | ((stage1_x64_reg_code(reg_field) & 7) << 3) | (stage1_x64_reg_code(rm) & 7)
    stage1_x64_asm_emit_byte(buf, modrm)
}

// ModRM with a 3-bit opcode extension (/0../7) as the reg field and a register
// rm operand (mod=11).
function stage1_x64_emit_modrm_ext_reg(mutable buf: Stage1X64Asm, ext: integer, rm: Stage1X64Reg) {
    let modrm = 0xC0 | ((ext & 7) << 3) | (stage1_x64_reg_code(rm) & 7)
    stage1_x64_asm_emit_byte(buf, modrm)
}

// Emits ModRM + optional SIB + displacement for `[base + disp]`.  REX.R/B are
// emitted by the caller before the opcode.
function stage1_x64_emit_mem_modrm(mutable buf: Stage1X64Asm, reg_low: integer, base: Stage1X64Reg, disp: integer) {
    stage1_x64_require_disp32(disp)
    let base_code = stage1_x64_reg_code(base)
    let low = base_code & 7
    let reg_field = (reg_low & 7) << 3
    if low == 4 then {
        // rsp/r12 base: ModRM rm=100 plus SIB (scale=0, index=none=100, base=100)
        if disp == 0 then {
            stage1_x64_asm_emit_byte(buf, reg_field | 4)
            stage1_x64_asm_emit_byte(buf, 0x24)
        } else if disp >= -128 and disp <= 127 then {
            stage1_x64_asm_emit_byte(buf, 0x40 | reg_field | 4)
            stage1_x64_asm_emit_byte(buf, 0x24)
            stage1_x64_emit_imm8(buf, disp)
        } else {
            stage1_x64_asm_emit_byte(buf, 0x80 | reg_field | 4)
            stage1_x64_asm_emit_byte(buf, 0x24)
            stage1_x64_emit_imm32(buf, disp)
        }
    } else if disp == 0 and low != 5 then {
        // rbp/r13 need the mod=01 disp8=0 form below because mod=00 rm=101 is RIP-relative.
        stage1_x64_asm_emit_byte(buf, reg_field | low)
    } else if disp >= -128 and disp <= 127 then {
        stage1_x64_asm_emit_byte(buf, 0x40 | reg_field | low)
        stage1_x64_emit_imm8(buf, disp)
    } else {
        stage1_x64_asm_emit_byte(buf, 0x80 | reg_field | low)
        stage1_x64_emit_imm32(buf, disp)
    }
}

// ---------------------------------------------------------------- labels / fixups

function stage1_x64_require_label_name(name: string) {
    if name.length() == 0 then {
        stage1_x64_fail("label name must not be empty")
    }
}

function stage1_x64_find_label(labels: [Stage1X64Label], name: string) -> Option<integer> {
    let mutable i = 0
    while i < labels.length() {
        if labels[i].name == name then {
            return Option.some(value: labels[i].offset)
        }
        i += 1
    }
    return Option.none
}

function stage1_x64_asm_label(mutable buf: Stage1X64Asm, name: string) {
    stage1_x64_require_label_name(name)
    when stage1_x64_find_label(buf.labels, name) is {
        Option.some(value: existing) => {
            stage1_x64_fail("duplicate label '" + name + "' at offset " + string(existing))
        }
        Option.none => { }
    }
    buf.labels.push(Stage1X64Label(name: name, offset: buf.code.length()))
}

function stage1_x64_fixup_add(mutable buf: Stage1X64Asm, label: string, offset: integer) {
    stage1_x64_require_label_name(label)
    buf.fixups.push(Stage1X64Fixup(label: label, offset: offset))
}

// Resolves every rel32 fixup against the bound labels and returns a fresh byte
// list.  The assembler buffer is not modified, so repeated calls are safe.
function stage1_x64_asm_finish(buf: Stage1X64Asm) -> Result<[integer], Stage1X64AsmError> {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < buf.code.length() {
        out.push(buf.code[i])
        i += 1
    }
    i = 0
    while i < buf.fixups.length() {
        let fixup = buf.fixups[i]
        when stage1_x64_find_label(buf.labels, fixup.label) is {
            Option.some(value: target) => {
                let rel = target - (fixup.offset + 4)
                if rel < -2147483648 or rel > 2147483647 then {
                    return Result.error(problem: Stage1X64AsmError(
                        message: "rel32 displacement out of range for label '" + fixup.label + "'"))
                }
                out[fixup.offset] = rel & 255
                out[fixup.offset + 1] = (rel >> 8) & 255
                out[fixup.offset + 2] = (rel >> 16) & 255
                out[fixup.offset + 3] = (rel >> 24) & 255
            }
            Option.none => {
                return Result.error(problem: Stage1X64AsmError(
                    message: "unknown label '" + fixup.label + "' referenced at offset " + string(fixup.offset)))
            }
        }
        i += 1
    }
    return Result.ok(value: out)
}

function stage1_x64_asm_finish_or_fail(buf: Stage1X64Asm) -> [integer] {
    when stage1_x64_asm_finish(buf) is {
        Result.ok(value: code) => {
            return code
        }
        Result.error(problem: err) => {
            stage1_x64_fail(err.message)
        }
    }
    return []
}

// ---------------------------------------------------------------- stack / control

function stage1_x64_push(mutable buf: Stage1X64Asm, reg: Stage1X64Reg) {
    let ext = stage1_x64_reg_ext(reg)
    if ext != 0 then {
        stage1_x64_emit_rex(buf, 0, 0, 0, 1, false)
    }
    stage1_x64_asm_emit_byte(buf, 0x50 + stage1_x64_reg_low3(reg))
}

function stage1_x64_pop(mutable buf: Stage1X64Asm, reg: Stage1X64Reg) {
    let ext = stage1_x64_reg_ext(reg)
    if ext != 0 then {
        stage1_x64_emit_rex(buf, 0, 0, 0, 1, false)
    }
    stage1_x64_asm_emit_byte(buf, 0x58 + stage1_x64_reg_low3(reg))
}

function stage1_x64_ret(mutable buf: Stage1X64Asm) {
    stage1_x64_asm_emit_byte(buf, 0xC3)
}

function stage1_x64_leave(mutable buf: Stage1X64Asm) {
    stage1_x64_asm_emit_byte(buf, 0xC9)
}

function stage1_x64_nop(mutable buf: Stage1X64Asm) {
    stage1_x64_asm_emit_byte(buf, 0x90)
}

function stage1_x64_syscall(mutable buf: Stage1X64Asm) {
    stage1_x64_asm_emit_byte(buf, 0x0F)
    stage1_x64_asm_emit_byte(buf, 0x05)
}

// sub rsp, imm32 (48 81 EC id).  `amount` must be a non-negative 32-bit value;
// stack alignment / rounding is left to the caller.
function stage1_x64_sub_rsp(mutable buf: Stage1X64Asm, amount: integer) {
    if amount < 0 or amount > 2147483647 then {
        stage1_x64_fail("stack frame size must be between 0 and 2147483647: " + string(amount))
    }
    stage1_x64_alu_reg_imm_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_sub, Stage1X64Reg.r_rsp, amount)
}

// push rbp; mov rbp, rsp; sub rsp, frame_size (the sub is omitted for size 0).
function stage1_x64_prologue(mutable buf: Stage1X64Asm, frame_size: integer) {
    if frame_size < 0 or frame_size > 2147483647 then {
        stage1_x64_fail("stack frame size must be between 0 and 2147483647: " + string(frame_size))
    }
    stage1_x64_push(buf, Stage1X64Reg.r_rbp)
    stage1_x64_mov_reg_reg(buf, Stage1X64Reg.r_rbp, Stage1X64Reg.r_rsp)
    if frame_size > 0 then {
        stage1_x64_sub_rsp(buf, frame_size)
    }
}

// leave; ret.
function stage1_x64_epilogue(mutable buf: Stage1X64Asm) {
    stage1_x64_leave(buf)
    stage1_x64_ret(buf)
}

// ---------------------------------------------------------------- moves / LEA

function stage1_x64_mov_reg_reg_w(mutable buf: Stage1X64Asm, width: Stage1X64Width, dst: Stage1X64Reg, src: Stage1X64Reg) {
    let bits = stage1_x64_width_bits(width)
    stage1_x64_emit_width_prefix(buf, width)
    let force = bits == 8 and (stage1_x64_byte_reg_forced(dst) or stage1_x64_byte_reg_forced(src))
    stage1_x64_emit_rex(buf, stage1_x64_bool_bit(bits == 64),
        stage1_x64_reg_ext(src), 0, stage1_x64_reg_ext(dst), force)
    if bits == 8 then {
        stage1_x64_asm_emit_byte(buf, 0x88)
    } else {
        stage1_x64_asm_emit_byte(buf, 0x89)
    }
    stage1_x64_emit_modrm_reg(buf, src, dst)
}

function stage1_x64_mov_reg_reg(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, src: Stage1X64Reg) {
    stage1_x64_mov_reg_reg_w(buf, Stage1X64Width.w64, dst, src)
}

// Generic register <- immediate form:
//   w8  B0+rb ib / w16 66 B8+rw iw / w32 B8+rd id / w64 REX.W B8+rd io (movabs).
function stage1_x64_mov_reg_imm_w(mutable buf: Stage1X64Asm, width: Stage1X64Width, dst: Stage1X64Reg, value: integer) {
    let bits = stage1_x64_width_bits(width)
    if bits == 8 then {
        stage1_x64_require_imm8(value)
    } else if bits == 16 then {
        stage1_x64_require_imm16(value)
    } else if bits == 32 then {
        stage1_x64_require_imm32(value)
    }
    let low = stage1_x64_reg_low3(dst)
    let ext = stage1_x64_reg_ext(dst)
    if bits == 8 then {
        stage1_x64_emit_rex(buf, 0, 0, 0, ext, stage1_x64_byte_reg_forced(dst))
        stage1_x64_asm_emit_byte(buf, 0xB0 + low)
        stage1_x64_emit_imm8(buf, value)
    } else if bits == 16 then {
        stage1_x64_emit_width_prefix(buf, width)
        stage1_x64_emit_rex(buf, 0, 0, 0, ext, false)
        stage1_x64_asm_emit_byte(buf, 0xB8 + low)
        stage1_x64_emit_imm16(buf, value)
    } else if bits == 32 then {
        stage1_x64_emit_rex(buf, 0, 0, 0, ext, false)
        stage1_x64_asm_emit_byte(buf, 0xB8 + low)
        stage1_x64_emit_imm32(buf, value)
    } else {
        stage1_x64_emit_rex(buf, 1, 0, 0, ext, false)
        stage1_x64_asm_emit_byte(buf, 0xB8 + low)
        stage1_x64_emit_imm64(buf, value)
    }
}

// mov r64, imm64 (REX.W B8+rd io, always 10 bytes; r8+ add a REX.B byte).
function stage1_x64_mov_reg_imm64(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, value: integer) {
    stage1_x64_mov_reg_imm_w(buf, Stage1X64Width.w64, dst, value)
}

// mov r32, imm32 (B8+rd id; zero-extends into the 64-bit register).
function stage1_x64_mov_reg_imm32(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, value: integer) {
    stage1_x64_mov_reg_imm_w(buf, Stage1X64Width.w32, dst, value)
}

// mov r64, sign_extend(imm32) (REX.W C7 /0 id; 7 bytes, compact constant load).
function stage1_x64_mov_reg_imm32_sext64(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, value: integer) {
    stage1_x64_require_imm32(value)
    stage1_x64_emit_rex(buf, 1, 0, 0, stage1_x64_reg_ext(dst), false)
    stage1_x64_asm_emit_byte(buf, 0xC7)
    stage1_x64_emit_modrm_ext_reg(buf, 0, dst)
    stage1_x64_emit_imm32(buf, value)
}

function stage1_x64_mov_reg_mem_w(mutable buf: Stage1X64Asm, width: Stage1X64Width, dst: Stage1X64Reg, base: Stage1X64Reg, disp: integer) {
    let bits = stage1_x64_width_bits(width)
    stage1_x64_require_disp32(disp)
    stage1_x64_emit_width_prefix(buf, width)
    let force = bits == 8 and stage1_x64_byte_reg_forced(dst)
    stage1_x64_emit_rex(buf, stage1_x64_bool_bit(bits == 64),
        stage1_x64_reg_ext(dst), 0, stage1_x64_reg_ext(base), force)
    if bits == 8 then {
        stage1_x64_asm_emit_byte(buf, 0x8A)
    } else {
        stage1_x64_asm_emit_byte(buf, 0x8B)
    }
    stage1_x64_emit_mem_modrm(buf, stage1_x64_reg_low3(dst), base, disp)
}

function stage1_x64_mov_reg_mem(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, base: Stage1X64Reg, disp: integer) {
    stage1_x64_mov_reg_mem_w(buf, Stage1X64Width.w64, dst, base, disp)
}

function stage1_x64_mov_mem_reg_w(mutable buf: Stage1X64Asm, width: Stage1X64Width, base: Stage1X64Reg, disp: integer, src: Stage1X64Reg) {
    let bits = stage1_x64_width_bits(width)
    stage1_x64_require_disp32(disp)
    stage1_x64_emit_width_prefix(buf, width)
    let force = bits == 8 and stage1_x64_byte_reg_forced(src)
    stage1_x64_emit_rex(buf, stage1_x64_bool_bit(bits == 64),
        stage1_x64_reg_ext(src), 0, stage1_x64_reg_ext(base), force)
    if bits == 8 then {
        stage1_x64_asm_emit_byte(buf, 0x88)
    } else {
        stage1_x64_asm_emit_byte(buf, 0x89)
    }
    stage1_x64_emit_mem_modrm(buf, stage1_x64_reg_low3(src), base, disp)
}

function stage1_x64_mov_mem_reg(mutable buf: Stage1X64Asm, base: Stage1X64Reg, disp: integer, src: Stage1X64Reg) {
    stage1_x64_mov_mem_reg_w(buf, Stage1X64Width.w64, base, disp, src)
}

// lea dst, [base + disp] (16/32/64-bit registers; 8-bit LEA does not exist).
function stage1_x64_lea_reg_mem_w(mutable buf: Stage1X64Asm, width: Stage1X64Width, dst: Stage1X64Reg, base: Stage1X64Reg, disp: integer) {
    let bits = stage1_x64_width_bits(width)
    if bits == 8 then {
        stage1_x64_fail("lea requires 16, 32, or 64-bit operands")
    }
    stage1_x64_require_disp32(disp)
    stage1_x64_emit_width_prefix(buf, width)
    stage1_x64_emit_rex(buf, stage1_x64_bool_bit(bits == 64),
        stage1_x64_reg_ext(dst), 0, stage1_x64_reg_ext(base), false)
    stage1_x64_asm_emit_byte(buf, 0x8D)
    stage1_x64_emit_mem_modrm(buf, stage1_x64_reg_low3(dst), base, disp)
}

function stage1_x64_lea_reg_mem(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, base: Stage1X64Reg, disp: integer) {
    stage1_x64_lea_reg_mem_w(buf, Stage1X64Width.w64, dst, base, disp)
}

// ---------------------------------------------------------------- arithmetic / logic

// OP r/m, r: opcode 00+OP for 8-bit, 01+OP for 16/32/64-bit; reg=src, rm=dst.
function stage1_x64_alu_reg_reg_w(mutable buf: Stage1X64Asm, width: Stage1X64Width, op: Stage1X64Alu, dst: Stage1X64Reg, src: Stage1X64Reg) {
    let bits = stage1_x64_width_bits(width)
    stage1_x64_emit_width_prefix(buf, width)
    let force = bits == 8 and (stage1_x64_byte_reg_forced(dst) or stage1_x64_byte_reg_forced(src))
    stage1_x64_emit_rex(buf, stage1_x64_bool_bit(bits == 64),
        stage1_x64_reg_ext(src), 0, stage1_x64_reg_ext(dst), force)
    let opcode = stage1_x64_alu_opcode_base(op)
    if bits == 8 then {
        stage1_x64_asm_emit_byte(buf, opcode)
    } else {
        stage1_x64_asm_emit_byte(buf, opcode + 1)
    }
    stage1_x64_emit_modrm_reg(buf, src, dst)
}

// OP r/m, imm: 80 /ext ib for 8-bit, 81 /ext iw/id for 16/32/64-bit.
function stage1_x64_alu_reg_imm_w(mutable buf: Stage1X64Asm, width: Stage1X64Width, op: Stage1X64Alu, dst: Stage1X64Reg, value: integer) {
    let bits = stage1_x64_width_bits(width)
    if bits == 8 then {
        stage1_x64_require_imm8(value)
    } else if bits == 16 then {
        stage1_x64_require_imm16(value)
    } else {
        stage1_x64_require_imm32(value)
    }
    let ext = stage1_x64_alu_ext(op)
    stage1_x64_emit_width_prefix(buf, width)
    let force = bits == 8 and stage1_x64_byte_reg_forced(dst)
    stage1_x64_emit_rex(buf, stage1_x64_bool_bit(bits == 64),
        0, 0, stage1_x64_reg_ext(dst), force)
    if bits == 8 then {
        stage1_x64_asm_emit_byte(buf, 0x80)
        stage1_x64_emit_modrm_ext_reg(buf, ext, dst)
        stage1_x64_emit_imm8(buf, value)
    } else {
        stage1_x64_asm_emit_byte(buf, 0x81)
        stage1_x64_emit_modrm_ext_reg(buf, ext, dst)
        if bits == 16 then {
            stage1_x64_emit_imm16(buf, value)
        } else {
            stage1_x64_emit_imm32(buf, value)
        }
    }
}

function stage1_x64_add_reg_reg(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, src: Stage1X64Reg) {
    stage1_x64_alu_reg_reg_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_add, dst, src)
}

function stage1_x64_sub_reg_reg(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, src: Stage1X64Reg) {
    stage1_x64_alu_reg_reg_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_sub, dst, src)
}

function stage1_x64_and_reg_reg(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, src: Stage1X64Reg) {
    stage1_x64_alu_reg_reg_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_and, dst, src)
}

function stage1_x64_or_reg_reg(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, src: Stage1X64Reg) {
    stage1_x64_alu_reg_reg_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_or, dst, src)
}

function stage1_x64_xor_reg_reg(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, src: Stage1X64Reg) {
    stage1_x64_alu_reg_reg_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_xor, dst, src)
}

function stage1_x64_cmp_reg_reg(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, src: Stage1X64Reg) {
    stage1_x64_alu_reg_reg_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_cmp, dst, src)
}

function stage1_x64_add_reg_imm32(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, value: integer) {
    stage1_x64_alu_reg_imm_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_add, dst, value)
}

function stage1_x64_sub_reg_imm32(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, value: integer) {
    stage1_x64_alu_reg_imm_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_sub, dst, value)
}

function stage1_x64_and_reg_imm32(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, value: integer) {
    stage1_x64_alu_reg_imm_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_and, dst, value)
}

function stage1_x64_or_reg_imm32(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, value: integer) {
    stage1_x64_alu_reg_imm_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_or, dst, value)
}

function stage1_x64_xor_reg_imm32(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, value: integer) {
    stage1_x64_alu_reg_imm_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_xor, dst, value)
}

function stage1_x64_cmp_reg_imm32(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, value: integer) {
    stage1_x64_alu_reg_imm_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_cmp, dst, value)
}

// TEST r/m, r: 84 /r for 8-bit, 85 /r for 16/32/64-bit.
function stage1_x64_test_reg_reg_w(mutable buf: Stage1X64Asm, width: Stage1X64Width, dst: Stage1X64Reg, src: Stage1X64Reg) {
    let bits = stage1_x64_width_bits(width)
    stage1_x64_emit_width_prefix(buf, width)
    let force = bits == 8 and (stage1_x64_byte_reg_forced(dst) or stage1_x64_byte_reg_forced(src))
    stage1_x64_emit_rex(buf, stage1_x64_bool_bit(bits == 64),
        stage1_x64_reg_ext(src), 0, stage1_x64_reg_ext(dst), force)
    if bits == 8 then {
        stage1_x64_asm_emit_byte(buf, 0x84)
    } else {
        stage1_x64_asm_emit_byte(buf, 0x85)
    }
    stage1_x64_emit_modrm_reg(buf, src, dst)
}

function stage1_x64_test_reg_reg(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, src: Stage1X64Reg) {
    stage1_x64_test_reg_reg_w(buf, Stage1X64Width.w64, dst, src)
}

// TEST r/m, imm: F6 /0 ib (8-bit), F7 /0 iw/id (16/32/64-bit).
function stage1_x64_test_reg_imm_w(mutable buf: Stage1X64Asm, width: Stage1X64Width, dst: Stage1X64Reg, value: integer) {
    let bits = stage1_x64_width_bits(width)
    if bits == 8 then {
        stage1_x64_require_imm8(value)
    } else if bits == 16 then {
        stage1_x64_require_imm16(value)
    } else {
        stage1_x64_require_imm32(value)
    }
    stage1_x64_emit_width_prefix(buf, width)
    let force = bits == 8 and stage1_x64_byte_reg_forced(dst)
    stage1_x64_emit_rex(buf, stage1_x64_bool_bit(bits == 64),
        0, 0, stage1_x64_reg_ext(dst), force)
    if bits == 8 then {
        stage1_x64_asm_emit_byte(buf, 0xF6)
        stage1_x64_emit_modrm_ext_reg(buf, 0, dst)
        stage1_x64_emit_imm8(buf, value)
    } else {
        stage1_x64_asm_emit_byte(buf, 0xF7)
        stage1_x64_emit_modrm_ext_reg(buf, 0, dst)
        if bits == 16 then {
            stage1_x64_emit_imm16(buf, value)
        } else {
            stage1_x64_emit_imm32(buf, value)
        }
    }
}

function stage1_x64_test_reg_imm32(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, value: integer) {
    stage1_x64_test_reg_imm_w(buf, Stage1X64Width.w64, dst, value)
}

// imul dst, src: 0F AF /r with reg=dst, rm=src (16/32/64-bit only).
function stage1_x64_imul_reg_reg_w(mutable buf: Stage1X64Asm, width: Stage1X64Width, dst: Stage1X64Reg, src: Stage1X64Reg) {
    let bits = stage1_x64_width_bits(width)
    if bits == 8 then {
        stage1_x64_fail("imul reg, reg requires 16, 32, or 64-bit operands")
    }
    stage1_x64_emit_width_prefix(buf, width)
    stage1_x64_emit_rex(buf, stage1_x64_bool_bit(bits == 64),
        stage1_x64_reg_ext(dst), 0, stage1_x64_reg_ext(src), false)
    stage1_x64_asm_emit_byte(buf, 0x0F)
    stage1_x64_asm_emit_byte(buf, 0xAF)
    stage1_x64_emit_modrm_reg(buf, dst, src)
}

function stage1_x64_imul_reg_reg(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, src: Stage1X64Reg) {
    stage1_x64_imul_reg_reg_w(buf, Stage1X64Width.w64, dst, src)
}

// imul dst, src, imm: 69 /r iw/id with reg=dst, rm=src (16/32/64-bit only).
function stage1_x64_imul_reg_reg_imm_w(mutable buf: Stage1X64Asm, width: Stage1X64Width, dst: Stage1X64Reg, src: Stage1X64Reg, value: integer) {
    let bits = stage1_x64_width_bits(width)
    if bits == 8 then {
        stage1_x64_fail("imul reg, reg, imm requires 16, 32, or 64-bit operands")
    }
    if bits == 16 then {
        stage1_x64_require_imm16(value)
    } else {
        stage1_x64_require_imm32(value)
    }
    stage1_x64_emit_width_prefix(buf, width)
    stage1_x64_emit_rex(buf, stage1_x64_bool_bit(bits == 64),
        stage1_x64_reg_ext(dst), 0, stage1_x64_reg_ext(src), false)
    stage1_x64_asm_emit_byte(buf, 0x69)
    stage1_x64_emit_modrm_reg(buf, dst, src)
    if bits == 16 then {
        stage1_x64_emit_imm16(buf, value)
    } else {
        stage1_x64_emit_imm32(buf, value)
    }
}

// Two-operand convenience: imul dst, dst, imm32.
function stage1_x64_imul_reg_imm32(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, value: integer) {
    stage1_x64_imul_reg_reg_imm_w(buf, Stage1X64Width.w64, dst, dst, value)
}

function stage1_x64_imul_reg_reg_imm32(mutable buf: Stage1X64Asm, dst: Stage1X64Reg, src: Stage1X64Reg, value: integer) {
    stage1_x64_imul_reg_reg_imm_w(buf, Stage1X64Width.w64, dst, src, value)
}

// ---------------------------------------------------------------- jumps / calls

// jmp rel32: E9 id; placeholder rel32 patched at finish.
function stage1_x64_jmp(mutable buf: Stage1X64Asm, label: string) {
    stage1_x64_require_label_name(label)
    let offset = buf.code.length() + 1
    stage1_x64_asm_emit_byte(buf, 0xE9)
    stage1_x64_emit_imm32(buf, 0)
    stage1_x64_fixup_add(buf, label, offset)
}

// jcc rel32: 0F 80+cc id; placeholder rel32 patched at finish.
function stage1_x64_jcc(mutable buf: Stage1X64Asm, cc: Stage1X64Cc, label: string) {
    stage1_x64_require_label_name(label)
    let offset = buf.code.length() + 2
    stage1_x64_asm_emit_byte(buf, 0x0F)
    stage1_x64_asm_emit_byte(buf, 0x80 + stage1_x64_cc_code(cc))
    stage1_x64_emit_imm32(buf, 0)
    stage1_x64_fixup_add(buf, label, offset)
}

// call rel32: E8 id; placeholder rel32 patched at finish.
function stage1_x64_call_label(mutable buf: Stage1X64Asm, label: string) {
    stage1_x64_require_label_name(label)
    let offset = buf.code.length() + 1
    stage1_x64_asm_emit_byte(buf, 0xE8)
    stage1_x64_emit_imm32(buf, 0)
    stage1_x64_fixup_add(buf, label, offset)
}

// call r64: FF /2 (REX.B for r8..r15).
function stage1_x64_call_reg(mutable buf: Stage1X64Asm, reg: Stage1X64Reg) {
    stage1_x64_emit_rex(buf, 0, 0, 0, stage1_x64_reg_ext(reg), false)
    stage1_x64_asm_emit_byte(buf, 0xFF)
    stage1_x64_emit_modrm_ext_reg(buf, 2, reg)
}
