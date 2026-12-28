// X stage1 self-hosting compiler: pure-X x86_64 JIT engine (module stage1_jit)
//
// Compiles the scalar integer/bool/char subset of Stage1XirProgram to x86_64
// machine code using stage1_x64_asm, allocates executable memory with
// VirtualAlloc(MEM_COMMIT|MEM_RESERVE, PAGE_EXECUTE_READWRITE) on Windows
// (mmap PROT_READ|PROT_WRITE|PROT_EXEC fallback on POSIX), writes the code and
// jumps to it through the runtime FFI call bridge.  Functions use the Win64
// integer ABI (rcx, rdx, r8, r9 arguments, rax return) so JIT code can be
// invoked directly from the host runtime and can call host callbacks through
// the external symbol `__jit_callback` (patched to a supplied function
// pointer).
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
    ji_functions: [Stage1JitFuncOffset],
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
    mutable externals: [Stage1JitExternal]) {
    let frame = stage1_jit_align16((fn.xnslots + 1) * 8)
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
                stage1_jit_emit_binary(buf, p.op, p.left, p.right, p.dst)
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
            Stage1XirInstr.i_jump_if_throw(label: _l) => {
                // Scalar JIT subset has no exceptions: pending-throw is clear.
            }
            Stage1XirInstr.i_clear_throw => { }
            Stage1XirInstr.i_set_throw(src: _s) => { }
            Stage1XirInstr.i_get_thrown(dst: d) => {
                stage1_jit_emit_raw(buf, [0x48, 0x31, 0xC0])
                stage1_jit_store_slot(buf, d, Stage1X64Reg.r_rax)
            }
            Stage1XirInstr.i_rethrow => {
                stage1_jit_emit_raw(buf, [0x48, 0x31, 0xC0])
                stage1_x64_epilogue(buf)
            }
            Stage1XirInstr.i_as_type(payload: p) => {
                let mutable ok = false
                when p.ty is {
                    Stage1XirTypetest.tt_integer => { ok = true }
                    Stage1XirTypetest.tt_character => { ok = true }
                    Stage1XirTypetest.tt_any => { ok = true }
                    _ => { }
                }
                if not ok then {
                    stage1_x64_fail("jit: unsupported as_type conversion in function '" + fn.xname + "'")
                }
                stage1_jit_load_slot(buf, Stage1X64Reg.r_rax, p.src)
                stage1_jit_store_slot(buf, p.dst, Stage1X64Reg.r_rax)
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
    // Fallthrough return 0.
    stage1_jit_emit_raw(buf, [0x48, 0x31, 0xC0])
    stage1_x64_epilogue(buf)
}

function stage1_jit_compile_program(
    program: Stage1XirProgram,
    is_release: boolean) -> Result<Stage1JitImage, string> {
    try {
        let buf = stage1_x64_asm_new()
        let mutable externals: [Stage1JitExternal] = []
        let mutable functions: [Stage1JitFuncOffset] = []
        let mutable fi = 0
        while fi < program.functions.length() {
            let fn = program.functions[fi]
            functions.push(Stage1JitFuncOffset(
                jf_name: fn.xname,
                jf_offset: stage1_x64_asm_length(buf)))
            stage1_jit_emit_function(buf, program, fn, fi, is_release, externals)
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
                    ji_functions: functions))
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
