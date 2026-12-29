// X stage1 self-hosting compiler: pure-X x86_64 JIT engine (module stage1_jit)
//
// Compiles Stage1XirProgram to real x86_64 machine code using stage1_x64_asm
// and executes it from executable memory allocated with
// VirtualAlloc(MEM_COMMIT|MEM_RESERVE, PAGE_EXECUTE_READWRITE) on Windows
// (mmap PROT_READ|PROT_WRITE|PROT_EXEC fallback on POSIX).
//
// Control flow, integer scalar arithmetic/comparisons, recursion, direct
// calls and closure dispatch execute as generated machine instructions.  Heap
// and string operations (string constants/formatting/printing, lists, maps,
// records, choices, boxes and builders) call a runtime function pointer via a
// real Win64 C-ABI trampoline (`stage1_jit_runtime`, exposed with
// `_runtime_ffi_callback`).  Callbacks/custom external `__jit_callback` calls
// are patched through the `ji_externals` table to the supplied callback
// address.
//
// Public API:
//   stage1_jit_compile_program(program, is_release)
//       -> Result<Stage1JitImage, string>
//   stage1_jit_run(program, is_release) -> Result<integer, string>
//   stage1_jit_run_with_callback(program, is_release, callback_addr)
//       -> Result<integer, string>
//   stage1_jit_run_function(program, name, is_release, callback_addr)
//       -> Result<integer, string>

module stage1_jit

import bytes
import stage1_jit_runtime
import stage1_x64_asm
import stage1_xir

record Stage1JitExternal {
    je_offset: integer,
}

record Stage1JitFuncOffset {
    jf_name: string,
    jf_offset: integer,
}

record Stage1JitImage {
    ji_code: [integer],
    ji_entry_offset: integer,
    ji_externals: [Stage1JitExternal],
    ji_runtime_externals: [Stage1JitExternal],
    ji_functions: [Stage1JitFuncOffset],
    ji_strings: [string],
}

function stage1_jit_align16(value: integer) -> integer {
    return ((value + 15) / 16) * 16
}

function stage1_jit_find_function(functions: [Stage1XirFunc], name: string) -> integer {
    let mutable i = 0
    while i < functions.length() {
        if functions[i].xname == name then { return i }
        i += 1
    }
    return -1
}

function stage1_jit_find_string(strings: [string], text: string) -> integer {
    let mutable i = 0
    while i < strings.length() {
        if strings[i] == text then { return i }
        i += 1
    }
    return -1
}

function stage1_jit_collect_strings(program: Stage1XirProgram) -> [string] {
    let mutable result: [string] = []
    let mutable fi = 0
    while fi < program.functions.length() {
        let body = program.functions[fi].xbody
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_const_string(payload: p) => {
                    if stage1_jit_find_string(result, p.text) < 0 then {
                        result.push(p.text)
                    }
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    let mutable ii2 = 0
    while ii2 < program.init_body.length() {
        when program.init_body[ii2] is {
            Stage1XirInstr.i_const_string(payload: p) => {
                if stage1_jit_find_string(result, p.text) < 0 then {
                    result.push(p.text)
                }
            }
            _ => { }
        }
        ii2 += 1
    }
    return result
}

function stage1_jit_label_name(fn_index: integer, label: integer) -> string {
    return "jf" + string(fn_index) + "_L" + string(label)
}

function stage1_jit_func_label(fn_index: integer) -> string {
    return "jf" + string(fn_index)
}

function stage1_jit_load_slot(mutable buf: Stage1X64Asm, reg: Stage1X64Reg, slot: integer) {
    stage1_x64_mov_reg_mem(buf, reg, Stage1X64Reg.r_rbp, -8 * (slot + 1))
}

function stage1_jit_store_slot(mutable buf: Stage1X64Asm, slot: integer, reg: Stage1X64Reg) {
    stage1_x64_mov_mem_reg(buf, Stage1X64Reg.r_rbp, -8 * (slot + 1), reg)
}

function stage1_jit_emit_mov_imm(mutable buf: Stage1X64Asm, reg: Stage1X64Reg, value: integer, is_release: boolean) {
    if is_release and value >= -2147483648 and value <= 2147483647 then {
        stage1_x64_mov_reg_imm32_sext64(buf, reg, value)
    } else {
        stage1_x64_mov_reg_imm64(buf, reg, value)
    }
}

function stage1_jit_emit_raw(mutable buf: Stage1X64Asm, values: [integer]) {
    stage1_x64_asm_emit_bytes(buf, values)
}

function stage1_jit_emit_setcc_al(mutable buf: Stage1X64Asm, cc: integer) {
    stage1_x64_asm_emit_byte(buf, 0x0F)
    stage1_x64_asm_emit_byte(buf, 0x90 + cc)
    stage1_x64_asm_emit_byte(buf, 0xC0)
    stage1_x64_asm_emit_byte(buf, 0x0F)
    stage1_x64_asm_emit_byte(buf, 0xB6)
    stage1_x64_asm_emit_byte(buf, 0xC0)
}

function stage1_jit_cc_of_op(op: string) -> integer {
    if op == "==" then { return 4 }
    if op == "!=" then { return 5 }
    if op == "<" then { return 12 }
    if op == "<=" then { return 14 }
    if op == ">" then { return 15 }
    if op == ">=" then { return 13 }
    return 4
}

function stage1_jit_cmp_id(op: string) -> integer {
    if op == "==" then { return 0 }
    if op == "!=" then { return 1 }
    if op == "<" then { return 2 }
    if op == "<=" then { return 3 }
    if op == ">" then { return 4 }
    if op == ">=" then { return 5 }
    return 0
}

function stage1_jit_emit_binary(
    mutable buf: Stage1X64Asm,
    op: string,
    a_slot: integer,
    b_slot: integer,
    d_slot: integer) {
    stage1_jit_load_slot(buf, Stage1X64Reg.r_rax, a_slot)
    stage1_jit_load_slot(buf, Stage1X64Reg.r_rcx, b_slot)
    if op == "+" then {
        stage1_x64_add_reg_reg(buf, Stage1X64Reg.r_rax, Stage1X64Reg.r_rcx)
    } else if op == "-" then {
        stage1_x64_sub_reg_reg(buf, Stage1X64Reg.r_rax, Stage1X64Reg.r_rcx)
    } else if op == "*" then {
        stage1_x64_imul_reg_reg(buf, Stage1X64Reg.r_rax, Stage1X64Reg.r_rcx)
    } else if op == "&" or op == "and" then {
        stage1_x64_and_reg_reg(buf, Stage1X64Reg.r_rax, Stage1X64Reg.r_rcx)
    } else if op == "|" or op == "or" then {
        stage1_x64_or_reg_reg(buf, Stage1X64Reg.r_rax, Stage1X64Reg.r_rcx)
    } else if op == "^" then {
        stage1_x64_xor_reg_reg(buf, Stage1X64Reg.r_rax, Stage1X64Reg.r_rcx)
    } else if op == "/" then {
        stage1_jit_emit_raw(buf, [0x48, 0x99, 0x48, 0xF7, 0xF9])
    } else if op == "%" then {
        stage1_jit_emit_raw(buf, [0x48, 0x99, 0x48, 0xF7, 0xF9])
        stage1_x64_mov_reg_reg(buf, Stage1X64Reg.r_rax, Stage1X64Reg.r_rdx)
    } else if op == "<<" then {
        stage1_jit_emit_raw(buf, [0x48, 0xD3, 0xE0])
    } else if op == ">>" then {
        stage1_jit_emit_raw(buf, [0x48, 0xD3, 0xF8])
    } else if op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">" or op == ">=" then {
        stage1_x64_cmp_reg_reg(buf, Stage1X64Reg.r_rax, Stage1X64Reg.r_rcx)
        stage1_jit_emit_setcc_al(buf, stage1_jit_cc_of_op(op))
    } else {
        stage1_x64_fail("jit: unsupported binary operator '" + op + "'")
    }
    stage1_jit_store_slot(buf, d_slot, Stage1X64Reg.r_rax)
}

function stage1_jit_slot_kind(fn: Stage1XirFunc, slot: integer) -> Stage1XirScalarKind {
    if slot >= 0 and slot < fn.xslot_kinds.length() then {
        return fn.xslot_kinds[slot]
    }
    return Stage1XirScalarKind.sk_unknown
}

function stage1_jit_kind_intlike(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_int => { return true }
        Stage1XirScalarKind.sk_bool => { return true }
        Stage1XirScalarKind.sk_char => { return true }
        _ => { return false }
    }
    return false
}

function stage1_jit_kind_code(kind: Stage1XirScalarKind) -> integer {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return 0 }
        Stage1XirScalarKind.sk_int => { return 1 }
        Stage1XirScalarKind.sk_float => { return 2 }
        Stage1XirScalarKind.sk_bool => { return 3 }
        Stage1XirScalarKind.sk_char => { return 4 }
    }
    return 0
}

function stage1_jit_format_op(kind: Stage1XirScalarKind) -> integer {
    when kind is {
        Stage1XirScalarKind.sk_int => { return 14 }
        Stage1XirScalarKind.sk_bool => { return 15 }
        Stage1XirScalarKind.sk_char => { return 16 }
        Stage1XirScalarKind.sk_float => { return 17 }
        _ => { return 18 }
    }
    return 18
}

function stage1_jit_typecode(ty: Stage1XirTypetest) -> integer {
    when ty is {
        Stage1XirTypetest.tt_integer => { return 1 }
        Stage1XirTypetest.tt_float => { return 2 }
        Stage1XirTypetest.tt_boolean => { return 3 }
        Stage1XirTypetest.tt_character => { return 4 }
        Stage1XirTypetest.tt_string => { return 5 }
        Stage1XirTypetest.tt_unit => { return 6 }
        Stage1XirTypetest.tt_none => { return 7 }
        Stage1XirTypetest.tt_list => { return 8 }
        Stage1XirTypetest.tt_map => { return 9 }
        Stage1XirTypetest.tt_record(_id) => { return 10 }
        Stage1XirTypetest.tt_choice(_id) => { return 11 }
        Stage1XirTypetest.tt_tuple => { return 12 }
        Stage1XirTypetest.tt_any => { return 13 }
    }
    return 0
}

function stage1_jit_member_index(program: Stage1XirProgram, name: string) -> integer {
    let mutable i = 0
    while i < program.records.length() {
        let rm = program.records[i]
        let mutable j = 0
        while j < rm.rm_fields.length() {
            if rm.rm_fields[j] == name then { return j }
            j += 1
        }
        i += 1
    }
    return -1
}

function stage1_jit_emit_shl_reg_imm8(mutable buf: Stage1X64Asm, reg: Stage1X64Reg, amount: integer) {
    if reg == Stage1X64Reg.r_rax then {
        stage1_jit_emit_raw(buf, [0x48, 0xC1, 0xE0, amount & 255])
    } else if reg == Stage1X64Reg.r_rcx then {
        stage1_jit_emit_raw(buf, [0x48, 0xC1, 0xE1, amount & 255])
    } else if reg == Stage1X64Reg.r_rdx then {
        stage1_jit_emit_raw(buf, [0x48, 0xC1, 0xE2, amount & 255])
    } else {
        stage1_x64_fail("jit: unsupported shl immediate register")
    }
}

function stage1_jit_emit_rt_call(
    mutable buf: Stage1X64Asm,
    mutable runtime_calls: [Stage1JitExternal],
    op: integer,
    m1: integer,
    v1: integer,
    m2: integer,
    v2: integer,
    m3: integer,
    v3: integer) {
    stage1_x64_sub_rsp(buf, 32)
    stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rcx, op, false)
    if m1 == 1 then { stage1_jit_load_slot(buf, Stage1X64Reg.r_rdx, v1) }
    else { stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rdx, v1, false) }
    if m2 == 1 then { stage1_jit_load_slot(buf, Stage1X64Reg.r_r8, v2) }
    else { stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_r8, v2, false) }
    if m3 == 1 then { stage1_jit_load_slot(buf, Stage1X64Reg.r_r9, v3) }
    else { stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_r9, v3, false) }
    let off = stage1_x64_asm_length(buf) + 2
    stage1_x64_mov_reg_imm64(buf, Stage1X64Reg.r_rax, 0)
    runtime_calls.push(Stage1JitExternal(je_offset: off))
    stage1_x64_call_reg(buf, Stage1X64Reg.r_rax)
    stage1_x64_alu_reg_imm_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_add, Stage1X64Reg.r_rsp, 32)
}

function stage1_jit_emit_rt1(
    mutable buf: Stage1X64Asm,
    mutable runtime_calls: [Stage1JitExternal],
    op: integer,
    s1: integer) {
    stage1_jit_emit_rt_call(buf, runtime_calls, op, 1, s1, 0, 0, 0, 0)
}

function stage1_jit_emit_rt2(
    mutable buf: Stage1X64Asm,
    mutable runtime_calls: [Stage1JitExternal],
    op: integer,
    s1: integer,
    s2: integer) {
    stage1_jit_emit_rt_call(buf, runtime_calls, op, 1, s1, 1, s2, 0, 0)
}

function stage1_jit_emit_rt3(
    mutable buf: Stage1X64Asm,
    mutable runtime_calls: [Stage1JitExternal],
    op: integer,
    s1: integer,
    s2: integer,
    s3: integer) {
    stage1_jit_emit_rt_call(buf, runtime_calls, op, 1, s1, 1, s2, 1, s3)
}

function stage1_jit_emit_slice_call(
    mutable buf: Stage1X64Asm,
    mutable runtime_calls: [Stage1JitExternal],
    obj_slot: integer,
    start_slot: integer,
    stop_slot: integer,
    stop_kind: integer,
    scratch_slot: integer,
    is_release: boolean) {
    // Pack layout: bits 0..1 kind, bits 2..32 start+1, bits 33..63 stop+1.
    // Compute start+1 into rax.
    if start_slot >= 0 then {
        stage1_jit_load_slot(buf, Stage1X64Reg.r_rax, start_slot)
        stage1_x64_add_reg_imm32(buf, Stage1X64Reg.r_rax, 1)
    } else {
        stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, 0, is_release)
    }
    stage1_jit_emit_shl_reg_imm8(buf, Stage1X64Reg.r_rax, 2)
    // Compute stop+1 into rcx.
    if stop_slot >= 0 then {
        stage1_jit_load_slot(buf, Stage1X64Reg.r_rcx, stop_slot)
        stage1_x64_add_reg_imm32(buf, Stage1X64Reg.r_rcx, 1)
    } else {
        stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rcx, 0, is_release)
    }
    stage1_jit_emit_shl_reg_imm8(buf, Stage1X64Reg.r_rcx, 33)
    stage1_x64_or_reg_reg(buf, Stage1X64Reg.r_rax, Stage1X64Reg.r_rcx)
    stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rcx, stop_kind, is_release)
    stage1_x64_or_reg_reg(buf, Stage1X64Reg.r_rax, Stage1X64Reg.r_rcx)
    stage1_jit_store_slot(buf, scratch_slot, Stage1X64Reg.r_rax)
    stage1_jit_emit_rt_call(buf, runtime_calls, 21, 1, obj_slot, 1, scratch_slot, 0, 0)
}

function stage1_jit_emit_call_args(
    mutable buf: Stage1X64Asm,
    args: [integer],
    fn_index: integer,
    instr_index: integer) {
    if args.length() > 4 then {
        stage1_x64_fail("jit: call with more than 4 arguments is not supported (function index "
            + string(fn_index) + ", instruction " + string(instr_index) + ")")
    }
    let regs = [Stage1X64Reg.r_rcx, Stage1X64Reg.r_rdx, Stage1X64Reg.r_r8, Stage1X64Reg.r_r9]
    let mutable i = 0
    while i < args.length() {
        stage1_jit_load_slot(buf, regs[i], args[i])
        i += 1
    }
}

function stage1_jit_emit_function(
    mutable buf: Stage1X64Asm,
    program: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    is_release: boolean,
    strings: [string],
    mutable externals: [Stage1JitExternal],
    mutable runtime_calls: [Stage1JitExternal]) {
    let scratch_base = fn.xnslots
    let frame = stage1_jit_align16((fn.xnslots + 8) * 8)
    stage1_x64_asm_label(buf, stage1_jit_func_label(fn_index))
    stage1_x64_prologue(buf, frame)
    if fn.xparams.length() > 4 then {
        stage1_x64_fail("jit: function '" + fn.xname + "' has more than 4 parameters")
    }
    let regs = [Stage1X64Reg.r_rcx, Stage1X64Reg.r_rdx, Stage1X64Reg.r_r8, Stage1X64Reg.r_r9]
    let mutable pi = 0
    while pi < fn.xparams.length() {
        stage1_jit_store_slot(buf, fn.xparams[pi], regs[pi])
        pi += 1
    }
    let mutable ii = 0
    while ii < fn.xbody.length() {
        let instr = fn.xbody[ii]
        when instr is {
            Stage1XirInstr.i_label(label: l) => {
                stage1_x64_asm_label(buf, stage1_jit_label_name(fn_index, l))
            }
            Stage1XirInstr.i_nop => { }
            Stage1XirInstr.i_const_int(payload: p) => {
                stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, p.value, is_release)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_const_bool(payload: p) => {
                let mutable v = 0
                if p.value then { v = 1 }
                stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, v, is_release)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_const_char(payload: p) => {
                stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, p.value, is_release)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_const_float_bits(payload: p) => {
                stage1_x64_mov_reg_imm64(buf, Stage1X64Reg.r_rax, p.bits)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_const_string(payload: p) => {
                let sid = stage1_jit_find_string(strings, p.text)
                if sid < 0 then {
                    stage1_x64_fail("jit: missing string constant")
                }
                stage1_jit_emit_rt_call(buf, runtime_calls, 1, 0, sid, 0, 0, 0, 0)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_const_unit(dst: d) => {
                stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, 0, is_release)
                stage1_jit_store_slot(buf, d, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_const_none(dst: d) => {
                stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, 0, is_release)
                stage1_jit_store_slot(buf, d, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_move(payload: p) => {
                stage1_jit_load_slot(buf, Stage1X64Reg.r_rax, p.src)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_unary(payload: p) => {
                stage1_jit_load_slot(buf, Stage1X64Reg.r_rax, p.src)
                if p.op == "+" then {
                    // identity
                } else if p.op == "-" then {
                    stage1_jit_emit_raw(buf, [0x48, 0xF7, 0xD8])
                } else if p.op == "~" then {
                    stage1_jit_emit_raw(buf, [0x48, 0xF7, 0xD0])
                } else if p.op == "not" then {
                    stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rcx, 1, is_release)
                    stage1_x64_xor_reg_reg(buf, Stage1X64Reg.r_rax, Stage1X64Reg.r_rcx)
                } else {
                    stage1_x64_fail("jit: unsupported unary operator '" + p.op + "'")
                }
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_binary(payload: p) => {
                let lk = stage1_jit_slot_kind(fn, p.left)
                let rk = stage1_jit_slot_kind(fn, p.right)
                let mutable dynamic = false
                let mutable rt_op = 11
                let mutable rt_imm3 = 0
                if p.op == "in" then {
                    dynamic = true
                    rt_op = 10
                } else if p.op == "+" then {
                    if not (stage1_jit_kind_intlike(lk) and stage1_jit_kind_intlike(rk)) then {
                        dynamic = true
                        rt_op = 11
                    }
                } else if p.op == "==" or p.op == "!=" or p.op == "<" or p.op == "<=" or p.op == ">" or p.op == ">=" then {
                    if not (stage1_jit_kind_intlike(lk) and stage1_jit_kind_intlike(rk)) then {
                        dynamic = true
                        rt_op = 13
                        rt_imm3 = stage1_jit_cmp_id(p.op)
                    }
                }
                if dynamic then {
                    stage1_jit_emit_rt_call(buf, runtime_calls, rt_op, 1, p.left, 1, p.right, 0, rt_imm3)
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else {
                    stage1_jit_emit_binary(buf, p.op, p.left, p.right, p.dst)
                }
            }
            Stage1XirInstr.i_make_range(payload: p) => {
                let mutable incl = 0
                if p.inclusive then { incl = 1 }
                stage1_jit_emit_rt_call(buf, runtime_calls, 2, 0, 10, 0, 3, 0, 0)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                stage1_jit_emit_rt_call(buf, runtime_calls, 4, 1, p.dst, 0, 0, 1, p.start)
                stage1_jit_emit_rt_call(buf, runtime_calls, 4, 1, p.dst, 0, 1, 1, p.stop)
                stage1_jit_emit_rt_call(buf, runtime_calls, 4, 1, p.dst, 0, 2, 0, incl)
            }
            Stage1XirInstr.i_is_type(payload: p) => {
                let code = stage1_jit_typecode(p.ty)
                let kc = stage1_jit_kind_code(stage1_jit_slot_kind(fn, p.src))
                stage1_jit_emit_rt_call(buf, runtime_calls, 34, 1, p.src, 0, code, 0, kc)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_as_type(payload: p) => {
                let mutable handled = false
                when p.ty is {
                    Stage1XirTypetest.tt_integer => { handled = true }
                    Stage1XirTypetest.tt_character => { handled = true }
                    Stage1XirTypetest.tt_any => { handled = true }
                    _ => { }
                }
                if handled then {
                    stage1_jit_load_slot(buf, Stage1X64Reg.r_rax, p.src)
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else {
                    let mutable is_str = false
                    when p.ty is {
                        Stage1XirTypetest.tt_string => { is_str = true }
                        _ => { }
                    }
                    if is_str then {
                        let fop = stage1_jit_format_op(stage1_jit_slot_kind(fn, p.src))
                        stage1_jit_emit_rt1(buf, runtime_calls, fop, p.src)
                        stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                    } else {
                        stage1_x64_fail("jit: unsupported as_type conversion in function '" + fn.xname + "'")
                    }
                }
            }
            Stage1XirInstr.i_to_string_value(payload: p) => {
                let fop = stage1_jit_format_op(stage1_jit_slot_kind(fn, p.src))
                stage1_jit_emit_rt1(buf, runtime_calls, fop, p.src)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_concat_string(payload: p) => {
                stage1_jit_emit_rt2(buf, runtime_calls, 12, p.left, p.right)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_make_list(payload: p) => {
                stage1_jit_emit_rt_call(buf, runtime_calls, 2, 0, 2, 0, 0, 0, 0)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                let mutable j = 0
                while j < p.items.length() {
                    stage1_jit_emit_rt2(buf, runtime_calls, 5, p.dst, p.items[j])
                    j += 1
                }
            }
            Stage1XirInstr.i_make_map(payload: p) => {
                stage1_jit_emit_rt_call(buf, runtime_calls, 2, 0, 3, 0, 0, 0, 0)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                let mutable j = 0
                while j < p.entries.length() {
                    stage1_jit_emit_rt3(buf, runtime_calls, 30, p.dst, p.entries[j].key, p.entries[j].value)
                    j += 1
                }
            }
            Stage1XirInstr.i_make_tuple(payload: p) => {
                stage1_jit_emit_rt_call(buf, runtime_calls, 2, 0, 12, 0, p.items.length(), 0, 0)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                let mutable j = 0
                while j < p.items.length() {
                    stage1_jit_emit_rt_call(buf, runtime_calls, 4, 1, p.dst, 0, j, 1, p.items[j])
                    j += 1
                }
            }
            Stage1XirInstr.i_index_get(payload: p) => {
                stage1_jit_emit_rt2(buf, runtime_calls, 8, p.obj, p.index)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_typed_index_get(payload: p) => {
                stage1_jit_emit_rt2(buf, runtime_calls, 8, p.obj, p.index)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_index_set(payload: p) => {
                stage1_jit_emit_rt3(buf, runtime_calls, 9, p.obj, p.index, p.value)
            }
            Stage1XirInstr.i_typed_index_set(payload: p) => {
                stage1_jit_emit_rt3(buf, runtime_calls, 9, p.obj, p.index, p.value)
            }
            Stage1XirInstr.i_typed_string_get(payload: p) => {
                stage1_jit_emit_rt2(buf, runtime_calls, 8, p.obj, p.index)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_typed_list_length(payload: p) => {
                stage1_jit_emit_rt1(buf, runtime_calls, 7, p.obj)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_typed_builder_clear(payload: p) => {
                stage1_jit_emit_rt1(buf, runtime_calls, 24, p.obj)
                stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, 0, is_release)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
                stage1_jit_emit_rt_call(buf, runtime_calls, 23, 1, p.obj, 1, p.value, 0, 2)
                stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, 0, is_release)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
                stage1_jit_emit_rt1(buf, runtime_calls, 25, p.obj)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_slice_get(payload: p) => {
                let mutable st = -1
                when p.start is {
                    Stage1XirSliceStart.start_none => { }
                    Stage1XirSliceStart.start_slot(slot: s) => { st = s }
                }
                let mutable sp = -1
                let mutable sk = 0
                when p.stop is {
                    Stage1XirSliceStop.stop_none => { sk = 0 }
                    Stage1XirSliceStop.stop_until(slot: s) => { sp = s; sk = 1 }
                    Stage1XirSliceStop.stop_through(slot: s) => { sp = s; sk = 2 }
                }
                stage1_jit_emit_slice_call(buf, runtime_calls, p.obj, st, sp, sk, scratch_base, is_release)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_field_get(payload: p) => {
                stage1_jit_emit_rt_call(buf, runtime_calls, 3, 1, p.obj, 0, p.index, 0, 0)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_field_set(payload: p) => {
                stage1_jit_emit_rt_call(buf, runtime_calls, 4, 1, p.obj, 0, p.index, 1, p.value)
            }
            Stage1XirInstr.i_typed_field_get(payload: p) => {
                stage1_jit_emit_rt_call(buf, runtime_calls, 3, 1, p.obj, 0, p.index, 0, 0)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_typed_field_set(payload: p) => {
                stage1_jit_emit_rt_call(buf, runtime_calls, 4, 1, p.obj, 0, p.index, 1, p.value)
            }
            Stage1XirInstr.i_member_get(payload: p) => {
                let idx = stage1_jit_member_index(program, p.name)
                if idx < 0 then { stage1_x64_fail("jit: unknown member '" + p.name + "'") }
                stage1_jit_emit_rt_call(buf, runtime_calls, 3, 1, p.obj, 0, idx, 0, 0)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_member_set(payload: p) => {
                let idx = stage1_jit_member_index(program, p.name)
                if idx < 0 then { stage1_x64_fail("jit: unknown member '" + p.name + "'") }
                stage1_jit_emit_rt_call(buf, runtime_calls, 4, 1, p.obj, 0, idx, 1, p.value)
            }
            Stage1XirInstr.i_record_new(payload: p) => {
                stage1_jit_emit_rt_call(buf, runtime_calls, 2, 0, 4, 0, p.fields.length(), 0, p.record_id)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                let mutable j = 0
                while j < p.fields.length() {
                    stage1_jit_emit_rt_call(buf, runtime_calls, 4, 1, p.dst, 0, j, 1, p.fields[j])
                    j += 1
                }
            }
            Stage1XirInstr.i_choice_new(payload: p) => {
                let tag = p.choice_id * 4294967296 + p.variant_id
                stage1_jit_emit_rt_call(buf, runtime_calls, 2, 0, 5, 0, p.fields.length(), 0, tag)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                let mutable j = 0
                while j < p.fields.length() {
                    stage1_jit_emit_rt_call(buf, runtime_calls, 4, 1, p.dst, 0, j, 1, p.fields[j])
                    j += 1
                }
            }
            Stage1XirInstr.i_choice_test(payload: p) => {
                let tag = p.choice_id * 4294967296 + p.variant_id
                stage1_jit_emit_rt_call(buf, runtime_calls, 31, 1, p.src, 0, tag, 0, 0)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_tuple_get(payload: p) => {
                stage1_jit_emit_rt_call(buf, runtime_calls, 3, 1, p.obj, 0, p.index, 0, 0)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_box_new(payload: p) => {
                stage1_jit_emit_rt_call(buf, runtime_calls, 2, 0, 7, 0, 1, 0, 0)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                stage1_jit_emit_rt_call(buf, runtime_calls, 4, 1, p.dst, 0, 0, 1, p.init)
            }
            Stage1XirInstr.i_box_get(payload: p) => {
                stage1_jit_emit_rt_call(buf, runtime_calls, 3, 1, p.box, 0, 0, 0, 0)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_box_set(payload: p) => {
                stage1_jit_emit_rt_call(buf, runtime_calls, 4, 1, p.box, 0, 0, 1, p.value)
            }
            Stage1XirInstr.i_make_closure(payload: p) => {
                let ti = stage1_jit_find_function(program.functions, p.name)
                if ti < 0 then { stage1_x64_fail("jit: unknown closure target '" + p.name + "'") }
                stage1_jit_emit_rt_call(buf, runtime_calls, 2, 0, 6, 0, p.captures.length(), 0, ti)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                let mutable j = 0
                while j < p.captures.length() {
                    stage1_jit_emit_rt_call(buf, runtime_calls, 4, 1, p.dst, 0, j, 1, p.captures[j])
                    j += 1
                }
            }
            Stage1XirInstr.i_call_closure(payload: p) => {
                let merge = "jc_m_" + string(fn_index) + "_" + string(ii)
                stage1_jit_emit_rt1(buf, runtime_calls, 32, p.fn)
                stage1_jit_store_slot(buf, scratch_base, Stage1X64Reg.r_rax)
                let mutable cand = 0
                while cand < program.functions.length() {
                    let tf = program.functions[cand]
                    if tf.xparams.length() <= 4 and tf.xcapture_count + p.args.length() == tf.xparams.length() then {
                        let lbl = "jc_c_" + string(fn_index) + "_" + string(ii) + "_" + string(cand)
                        stage1_jit_load_slot(buf, Stage1X64Reg.r_rax, scratch_base)
                        stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rcx, cand, is_release)
                        stage1_x64_cmp_reg_reg(buf, Stage1X64Reg.r_rax, Stage1X64Reg.r_rcx)
                        stage1_x64_jcc(buf, Stage1X64Cc.cc_e, lbl)
                    }
                    cand += 1
                }
                stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, 0, is_release)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                stage1_x64_jmp(buf, merge)
                cand = 0
                while cand < program.functions.length() {
                    let tf = program.functions[cand]
                    if tf.xparams.length() <= 4 and tf.xcapture_count + p.args.length() == tf.xparams.length() then {
                        let lbl = "jc_c_" + string(fn_index) + "_" + string(ii) + "_" + string(cand)
                        stage1_x64_asm_label(buf, lbl)
                        let capn = tf.xcapture_count
                        let mutable j = 0
                        while j < capn {
                            stage1_jit_emit_rt_call(buf, runtime_calls, 33, 1, p.fn, 0, j, 0, 0)
                            stage1_jit_store_slot(buf, scratch_base + 1 + j, Stage1X64Reg.r_rax)
                            j += 1
                        }
                        let mutable k = 0
                        while k < p.args.length() {
                            stage1_jit_load_slot(buf, Stage1X64Reg.r_rax, p.args[k].slot)
                            stage1_jit_store_slot(buf, scratch_base + 1 + capn + k, Stage1X64Reg.r_rax)
                            k += 1
                        }
                        let nargs = tf.xparams.length()
                        let argregs = [Stage1X64Reg.r_rcx, Stage1X64Reg.r_rdx, Stage1X64Reg.r_r8, Stage1X64Reg.r_r9]
                        let mutable ai = 0
                        while ai < nargs {
                            stage1_jit_load_slot(buf, argregs[ai], scratch_base + 1 + ai)
                            ai += 1
                        }
                        stage1_x64_sub_rsp(buf, 32)
                        stage1_x64_call_label(buf, stage1_jit_func_label(cand))
                        stage1_x64_alu_reg_imm_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_add, Stage1X64Reg.r_rsp, 32)
                        stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                        stage1_x64_jmp(buf, merge)
                    }
                    cand += 1
                }
                stage1_x64_asm_label(buf, merge)
            }
            Stage1XirInstr.i_call(payload: p) => {
                stage1_jit_emit_call_args(buf, p.args, fn_index, ii)
                stage1_x64_sub_rsp(buf, 32)
                if p.name == "__jit_callback" then {
                    let off = stage1_x64_asm_length(buf) + 2
                    stage1_x64_mov_reg_imm64(buf, Stage1X64Reg.r_rax, 0)
                    externals.push(Stage1JitExternal(je_offset: off))
                    stage1_x64_call_reg(buf, Stage1X64Reg.r_rax)
                } else {
                    let ti = stage1_jit_find_function(program.functions, p.name)
                    if ti < 0 then {
                        stage1_x64_fail("jit: call to undefined function '" + p.name + "'")
                    }
                    stage1_x64_call_label(buf, stage1_jit_func_label(ti))
                }
                stage1_x64_alu_reg_imm_w(buf, Stage1X64Width.w64, Stage1X64Alu.alu_add, Stage1X64Reg.r_rsp, 32)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_builtin(payload: p) => {
                if p.name == "print" then {
                    if p.args.length() != 1 then { stage1_x64_fail("jit: print expects 1 arg") }
                    let fop = stage1_jit_format_op(stage1_jit_slot_kind(fn, p.args[0]))
                    stage1_jit_emit_rt1(buf, runtime_calls, fop, p.args[0])
                    stage1_jit_store_slot(buf, scratch_base, Stage1X64Reg.r_rax)
                    stage1_jit_emit_rt1(buf, runtime_calls, 19, scratch_base)
                    stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, 0, is_release)
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else if p.name == "write_string" then {
                    if p.args.length() != 1 then { stage1_x64_fail("jit: write_string expects 1 arg") }
                    let fop = stage1_jit_format_op(stage1_jit_slot_kind(fn, p.args[0]))
                    stage1_jit_emit_rt1(buf, runtime_calls, fop, p.args[0])
                    stage1_jit_store_slot(buf, scratch_base, Stage1X64Reg.r_rax)
                    stage1_jit_emit_rt1(buf, runtime_calls, 20, scratch_base)
                    stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, 0, is_release)
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else if p.name == "length" then {
                    if p.args.length() != 1 then { stage1_x64_fail("jit: length expects 1 arg") }
                    stage1_jit_emit_rt1(buf, runtime_calls, 7, p.args[0])
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else if p.name == "new_string_builder" then {
                    stage1_jit_emit_rt_call(buf, runtime_calls, 22, 0, 0, 0, 0, 0, 0)
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else if p.name == "format_fixed" or p.name == "strings.fixed" or p.name == "_runtime_format_fixed" then {
                    if p.args.length() != 2 then { stage1_x64_fail("jit: format_fixed expects 2 args") }
                    stage1_jit_emit_rt2(buf, runtime_calls, 40, p.args[0], p.args[1])
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else if p.name == "exit_program" or p.name == "exit" then {
                    if p.args.length() != 1 then { stage1_x64_fail("jit: exit expects 1 arg") }
                    stage1_jit_emit_rt1(buf, runtime_calls, 38, p.args[0])
                    stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, 0, is_release)
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else {
                    stage1_x64_fail("jit: unsupported builtin '" + p.name + "' in function '" + fn.xname + "'")
                }
            }
            Stage1XirInstr.i_method_call(payload: p) => {
                if p.name == "length" then {
                    stage1_jit_emit_rt1(buf, runtime_calls, 7, p.receiver)
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else if p.name == "push" then {
                    if p.args.length() != 1 then { stage1_x64_fail("jit: push expects 1 arg") }
                    stage1_jit_emit_rt2(buf, runtime_calls, 5, p.receiver, p.args[0])
                    stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, 0, is_release)
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else if p.name == "pop" then {
                    stage1_jit_emit_rt1(buf, runtime_calls, 6, p.receiver)
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else if p.name == "clear" then {
                    stage1_jit_emit_rt1(buf, runtime_calls, 39, p.receiver)
                    stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, 0, is_release)
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else if p.name == "to_string" then {
                    stage1_jit_emit_rt1(buf, runtime_calls, 25, p.receiver)
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else if p.name == "append" or p.name == "append_string" or p.name == "append_integer" or p.name == "append_char" or p.name == "append_byte" then {
                    if p.args.length() != 1 then { stage1_x64_fail("jit: builder append expects 1 arg") }
                    let mutable ak = 4
                    if p.name == "append_integer" then { ak = 1 }
                    else if p.name == "append_char" then { ak = 2 }
                    else if p.name == "append_byte" then { ak = 3 }
                    stage1_jit_emit_rt_call(buf, runtime_calls, 23, 1, p.receiver, 1, p.args[0], 0, ak)
                    stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, 0, is_release)
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else if p.name == "contains" then {
                    if p.args.length() != 1 then { stage1_x64_fail("jit: contains expects 1 arg") }
                    stage1_jit_emit_rt2(buf, runtime_calls, 10, p.args[0], p.receiver)
                    stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                } else {
                    stage1_x64_fail("jit: unsupported method '" + p.name + "' in function '" + fn.xname + "'")
                }
            }
            Stage1XirInstr.i_iter_new(payload: p) => {
                stage1_jit_emit_rt1(buf, runtime_calls, 26, p.src)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_iter_step(payload: p) => {
                stage1_jit_emit_rt1(buf, runtime_calls, 27, p.iter)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
                stage1_jit_emit_rt1(buf, runtime_calls, 28, p.iter)
                stage1_jit_store_slot(buf, p.key, Stage1X64Reg.r_rax)
                stage1_jit_emit_rt1(buf, runtime_calls, 29, p.iter)
                stage1_jit_store_slot(buf, p.value, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_jump(label: l) => {
                stage1_x64_jmp(buf, stage1_jit_label_name(fn_index, l))
            }
            Stage1XirInstr.i_jump_if_false(payload: p) => {
                stage1_jit_load_slot(buf, Stage1X64Reg.r_rax, p.src)
                stage1_x64_test_reg_reg(buf, Stage1X64Reg.r_rax, Stage1X64Reg.r_rax)
                stage1_x64_jcc(buf, Stage1X64Cc.cc_e, stage1_jit_label_name(fn_index, p.label))
            }
            Stage1XirInstr.i_jump_if_true(payload: p) => {
                stage1_jit_load_slot(buf, Stage1X64Reg.r_rax, p.src)
                stage1_x64_test_reg_reg(buf, Stage1X64Reg.r_rax, Stage1X64Reg.r_rax)
                stage1_x64_jcc(buf, Stage1X64Cc.cc_ne, stage1_jit_label_name(fn_index, p.label))
            }
            Stage1XirInstr.i_jump_if_throw(label: _l) => {
                // Runtime callbacks do not raise into JIT slots in this subset.
            }
            Stage1XirInstr.i_clear_throw => { }
            Stage1XirInstr.i_set_throw(src: _s) => { }
            Stage1XirInstr.i_throw(src: _s) => {
                stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, 0, is_release)
                stage1_x64_epilogue(buf)
            }
            Stage1XirInstr.i_get_thrown(dst: d) => {
                stage1_jit_emit_raw(buf, [0x48, 0x31, 0xC0])
                stage1_jit_store_slot(buf, d, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_rethrow => {
                stage1_jit_emit_raw(buf, [0x48, 0x31, 0xC0])
                stage1_x64_epilogue(buf)
            }
            Stage1XirInstr.i_fail(message: _msg) => {
                stage1_jit_emit_raw(buf, [0x0F, 0x0B])
                stage1_jit_emit_mov_imm(buf, Stage1X64Reg.r_rax, 0, is_release)
                stage1_x64_epilogue(buf)
            }
            Stage1XirInstr.i_return(value: ret_value) => {
                when ret_value is {
                    Option.some(value: slot) => {
                        stage1_jit_load_slot(buf, Stage1X64Reg.r_rax, slot)
                    }
                    Option.none => {
                        stage1_jit_emit_raw(buf, [0x48, 0x31, 0xC0])
                    }
                }
                stage1_x64_epilogue(buf)
            }
            _ => {
                stage1_x64_fail("jit: unsupported XIR instruction at index " + string(ii)
                    + " in function '" + fn.xname + "'")
            }
        }
        ii += 1
    }
    stage1_jit_emit_raw(buf, [0x48, 0x31, 0xC0])
    stage1_x64_epilogue(buf)
}

function stage1_jit_compile_program(
    program: Stage1XirProgram,
    is_release: boolean) -> Result<Stage1JitImage, string> {
    try {
        let buf = stage1_x64_asm_new()
        let mutable externals: [Stage1JitExternal] = []
        let mutable runtime_calls: [Stage1JitExternal] = []
        let mutable functions: [Stage1JitFuncOffset] = []
        let strings = stage1_jit_collect_strings(program)
        let mutable fi = 0
        while fi < program.functions.length() {
            let fn = program.functions[fi]
            functions.push(Stage1JitFuncOffset(
                jf_name: fn.xname,
                jf_offset: stage1_x64_asm_length(buf)))
            stage1_jit_emit_function(buf, program, fn, fi, is_release, strings, externals, runtime_calls)
            fi += 1
        }
        let entry_index = stage1_jit_find_function(program.functions, program.main_name)
        if entry_index < 0 then {
            return Result.error(problem: "jit: entry function '" + program.main_name + "' not found")
        }
        let mutable entry_offset = 0
        let mutable ei = 0
        while ei < functions.length() {
            if functions[ei].jf_name == program.main_name then {
                entry_offset = functions[ei].jf_offset
            }
            ei += 1
        }
        when stage1_x64_asm_finish(buf) is {
            Result.ok(value: code) => {
                return Result.ok(value: Stage1JitImage(
                    ji_code: code,
                    ji_entry_offset: entry_offset,
                    ji_externals: externals,
                    ji_runtime_externals: runtime_calls,
                    ji_functions: functions,
                    ji_strings: strings))
            }
            Result.error(problem: err) => {
                return Result.error(problem: err.message)
            }
        }
    } catch err: Stage1X64AsmError {
        return Result.error(problem: err.message)
    }
    return Result.error(problem: "jit: unreachable")
}

function stage1_jit_patch_imm64(mutable code: [integer], offset: integer, value: integer) {
    let mutable k = 0
    while k < 8 {
        code[offset + k] = (value >> (8 * k)) & 255
        k += 1
    }
}

function stage1_jit_alloc_exec(size: integer) -> Result<integer, string> {
    let (st, lib) = _runtime_ffi_load("kernel32.dll")
    if st == 0 then {
        let (st2, va) = _runtime_ffi_lookup(lib, "VirtualAlloc")
        if st2 == 0 then {
            let p = _runtime_ffi_call4(va, 0, size, 12288, 64)
            if p != 0 then {
                return Result.ok(value: p)
            }
        }
    }
    let (st3, libc) = _runtime_ffi_load("")
    if st3 == 0 then {
        let (st4, mmap) = _runtime_ffi_lookup(libc, "mmap")
        if st4 == 0 then {
            let p2 = _runtime_ffi_call6(mmap, 0, size, 7, 34, -1, 0)
            if p2 != 0 and p2 != -1 then {
                return Result.ok(value: p2)
            }
        }
    }
    return Result.error(problem: "jit: executable memory allocation failed")
}

function stage1_jit_write_code(mem: integer, code: [integer]) -> Result<unit, string> {
    let data = bytes.new(code.length())
    let mutable i = 0
    while i < code.length() {
        bytes.append(data, code[i] & 255)
        i += 1
    }
    let n = _runtime_mem_write(mem, data)
    if n != code.length() then {
        return Result.error(problem: "jit: failed to write machine code")
    }
    return Result.ok(value: ())
}

function stage1_jit_run_image(image: Stage1JitImage, callback_addr: integer) -> Result<integer, string> {
    let size = image.ji_code.length()
    if size == 0 then {
        return Result.error(problem: "jit: empty code image")
    }
    let mutable code = image.ji_code
    let mutable i = 0
    while i < image.ji_externals.length() {
        stage1_jit_patch_imm64(code, image.ji_externals[i].je_offset, callback_addr)
        i += 1
    }
    let mutable runtime_ptr = 0
    if image.ji_runtime_externals.length() > 0 then {
        when stage1_jit_runtime_create(image.ji_strings) is {
            Result.ok(value: ptr) => { runtime_ptr = ptr }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i = 0
        while i < image.ji_runtime_externals.length() {
            stage1_jit_patch_imm64(code, image.ji_runtime_externals[i].je_offset, runtime_ptr)
            i += 1
        }
    }
    when stage1_jit_alloc_exec(size + 16) is {
        Result.ok(value: mem) => {
            when stage1_jit_write_code(mem, code) is {
                Result.ok(value: ignored) => {
                    let entry = mem + image.ji_entry_offset
                    let res = _runtime_ffi_call0(entry)
                    return Result.ok(value: res)
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: "jit: unreachable")
}

function stage1_jit_run_with_callback(
    program: Stage1XirProgram,
    is_release: boolean,
    callback_addr: integer) -> Result<integer, string> {
    when stage1_jit_compile_program(program, is_release) is {
        Result.ok(value: image) => {
            return stage1_jit_run_image(image, callback_addr)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: "jit: unreachable")
}

function stage1_jit_run(program: Stage1XirProgram, is_release: boolean) -> Result<integer, string> {
    return stage1_jit_run_with_callback(program, is_release, 0)
}

function stage1_jit_run_function(
    program: Stage1XirProgram,
    name: string,
    is_release: boolean,
    callback_addr: integer) -> Result<integer, string> {
    let mutable p2 = program
    p2 = Stage1XirProgram(
        functions: program.functions,
        globals: program.globals,
        global_kinds: program.global_kinds,
        init_slots: program.init_slots,
        init_body: program.init_body,
        records: program.records,
        choices: program.choices,
        global_asm: program.global_asm,
        main_name: name)
    return stage1_jit_run_with_callback(p2, is_release, callback_addr)
}
