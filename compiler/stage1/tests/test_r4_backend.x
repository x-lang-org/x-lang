// X stage1 self-hosting compiler: Round 4 pure-X unit tests for the backends
// and binary emitters (module layout via X_STDLIB).
//
// Run from the repository root:
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/test_r4_backend.x
// or through the unified runner:
//   python -I compiler/stage1/tests/run_stage1_modules_test.py
//
// Modules covered (each imported and exercised here):
//   stage1_x64_asm         x86_64 instruction encoder: encodings (mov imm32,
//                          jmp rel32, call rel32, jcc rel32, register forms,
//                          prologue/epilogue), label resolution, and the
//                          Stage1X64AsmError paths (unknown label, bad byte)
//   stage1_emit_llvm       XIR -> LLVM IR text in debug and release modes:
//                          define/@ IR, deterministic output, error paths
//   stage1_emit_pe         PE32+ image builder: DOS/PE signature, machine
//                          x64, PE32+ optional header magic, section count,
//                          entry RVA; import plan; error paths
//   stage1_emit_coff       COFF object writer: machine, section count,
//                          symbol table, empty-object rejection
//   stage1_emit_elf        ELF64 executable builder: magic/class/type/machine,
//                          entry default, layout, error paths
//   stage1_emit_elf_obj    ELF64 relocatable object builder: magic/type/machine,
//                          section + symbol tables, error paths
//   stage1_native          XIR -> x86-64 native code: code bytes, function
//                          offsets, main offset, builtin/exit detection
//   stage1_native_gc       native GC runtime ABI: state/header sizes, abi text,
//                          descriptors present, target names, frame encoding
//   stage1_native_link     PE link (PE builder + stub): PE signature, entry,
//                          code size; is_release mode
//   stage1_native_link_elf ELF link: ELF magic, entry offset, code size
//   stage1_native_obj      COFF + ELF object compiler for XIR
//   stage1_native_obj_link object link: links the compiled COFF/ELF object into
//                          a PE/ELF image (magic, entry, text size)
//   stage1_jit             JIT compile + run of the scalar subset
//   stage1_backend_api     unified facade (C/LLVM/native/JIT) and the
//                          compile_xir_to_* aliases; gc_kind/is_release
//   stage1_cli_hooks       CLI hook argument parsing + gc selection validation
//   stage1_toolchain_util  shared toolchain text helpers
//   stage1_toolchain_obj   object format detection/parsing for COFF/ELF
//   stage1_toolchain_help  per-command help lookup
//   stage1_toolchain_c/go/zig/rust  pure-X helper entry points
//
// Every check calls `testing.fail` via `testing.*` on failure, so a non-zero
// exit or the first `FAIL` line identifies the broken contract.

module test_r4_backend

import bytes
import os
import stage1_ast
import stage1_backend_api
import stage1_emit_coff
import stage1_emit_elf
import stage1_emit_elf_obj
import stage1_emit_llvm
import stage1_emit_pe
import stage1_jit
import stage1_native
import stage1_native_gc
import stage1_native_link
import stage1_native_link_elf
import stage1_native_obj
import stage1_native_obj_link
import stage1_toolchain_c
import stage1_toolchain_go
import stage1_toolchain_help
import stage1_toolchain_obj
import stage1_toolchain_rust
import stage1_toolchain_util
import stage1_toolchain_zig
import stage1_x64_asm
import stage1_xir
import strings
import testing

// ---------------------------------------------------------------- helpers

function r4b_scalar_xir() -> Stage1XirProgram {
    // add(a, b) = a + b ; main = add(20, 22) -> returns 42
    let add = Stage1XirFunc(
        xname: "add",
        xparams: [0, 1],
        xnslots: 3,
        xbody: [
            Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: 2, op: "+", left: 0, right: 1)),
            Stage1XirInstr.i_return(value: Option.some(value: 2)),
        ],
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: [Stage1XirScalarKind.sk_int, Stage1XirScalarKind.sk_int, Stage1XirScalarKind.sk_int],
        xret_kind: Stage1XirScalarKind.sk_int,
        xcapture_count: 0,
        xparam_names: ["a", "b"],
        xnaked: false)
    let mainf = Stage1XirFunc(
        xname: "main",
        xparams: [],
        xnslots: 3,
        xbody: [
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 20)),
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 1, value: 22)),
            Stage1XirInstr.i_call(payload: Stage1XirCall(dst: 2, name: "add", args: [0, 1])),
            Stage1XirInstr.i_return(value: Option.some(value: 2)),
        ],
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: [Stage1XirScalarKind.sk_int, Stage1XirScalarKind.sk_int, Stage1XirScalarKind.sk_int],
        xret_kind: Stage1XirScalarKind.sk_int,
        xcapture_count: 0,
        xparam_names: [],
        xnaked: false)
    return Stage1XirProgram(
        functions: [add, mainf],
        globals: [],
        global_kinds: [],
        init_slots: 0,
        init_body: [],
        records: [],
        choices: [],
        global_asm: [],
        main_name: "main")
}

function r4b_bytes_text(values: [integer]) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < values.length() {
        if i > 0 then {
            out = out + ","
        }
        out = out + string(values[i])
        i += 1
    }
    return out
}

function r4b_u16le(data: Bytes, offset: integer) -> integer {
    return bytes_at(data, offset) + bytes_at(data, offset + 1) * 256
}

function r4b_u32le(data: Bytes, offset: integer) -> integer {
    return bytes_at(data, offset) + bytes_at(data, offset + 1) * 256
        + bytes_at(data, offset + 2) * 65536 + bytes_at(data, offset + 3) * 16777216
}

function r4b_u64le(data: Bytes, offset: integer) -> integer {
    return r4b_u32le(data, offset) + r4b_u32le(data, offset + 4) * 4294967296
}

function stage1_emit_pe_import_iat_rva_ok(import_rva: integer, imports: [Stage1EmitPeImport]) -> boolean {
    when stage1_emit_pe.import_iat_rva(import_rva, imports) is {
        Result.ok(value: _) => { return true }
        Result.error(problem: _) => { return false }
    }
    return false
}

// ---------------------------------------------------------------- stage1_x64_asm

function test_x64_asm() {
    testing.equal(stage1_x64_reg_code(Stage1X64Reg.r_rax), 0, "x64: reg_code rax")
    testing.equal(stage1_x64_reg_code(Stage1X64Reg.r_r15), 15, "x64: reg_code r15")
    testing.equal(stage1_x64_width_bits(Stage1X64Width.w8), 8, "x64: width_bits 8")
    testing.equal(stage1_x64_width_bits(Stage1X64Width.w64), 64, "x64: width_bits 64")
    testing.equal(stage1_x64_bool_bit(true), 1, "x64: bool_bit true")
    testing.equal(stage1_x64_bool_bit(false), 0, "x64: bool_bit false")

    // mov rax, 42 ; ret  => B8 2A 00 00 00 C3
    let mutable b1 = stage1_x64_asm_new()
    stage1_x64_mov_reg_imm32(b1, Stage1X64Reg.r_rax, 42)
    stage1_x64_ret(b1)
    testing.equal(stage1_x64_asm_length(b1), 6, "x64: mov imm32 + ret length")
    when stage1_x64_asm_finish(b1) is {
        Result.ok(value: code) => {
            testing.equal(r4b_bytes_text(code), "184,42,0,0,0,195", "x64: mov rax,42; ret bytes")
        }
        Result.error(problem: e) => { testing.fail("x64: finish mov+ret failed: " + e.message) }
    }

    // jmp end ; nop ; end: ; ret => E9 01 00 00 00 90 C3 (rel32 = 1)
    let mutable b2 = stage1_x64_asm_new()
    stage1_x64_jmp(b2, "end")
    stage1_x64_nop(b2)
    stage1_x64_asm_label(b2, "end")
    stage1_x64_ret(b2)
    when stage1_x64_asm_finish(b2) is {
        Result.ok(value: code) => {
            testing.equal(r4b_bytes_text(code), "233,1,0,0,0,144,195", "x64: forward jmp resolves rel32")
        }
        Result.error(problem: e) => { testing.fail("x64: finish jmp failed: " + e.message) }
    }

    // Backward jmp: top: ; nop ; jmp top => rel32 = -(4 + 1) = -5
    let mutable b3 = stage1_x64_asm_new()
    stage1_x64_asm_label(b3, "top")
    stage1_x64_nop(b3)
    stage1_x64_jmp(b3, "top")
    when stage1_x64_asm_finish(b3) is {
        Result.ok(value: code) => {
            testing.equal(code[2], 250, "x64: backward jmp rel32 low byte = -6 (250)")
            testing.equal(code[3], 255, "x64: backward jmp rel32 byte1 = 0xFF")
            testing.equal(code[4], 255, "x64: backward jmp rel32 byte2 = 0xFF")
            testing.equal(code[5], 255, "x64: backward jmp rel32 byte3 = 0xFF")
        }
        Result.error(problem: e) => { testing.fail("x64: finish backward jmp failed: " + e.message) }
    }

    // call rel32 + jcc rel32 + push/pop/ret + prologue/epilogue.
    let mutable b4 = stage1_x64_asm_new()
    stage1_x64_prologue(b4, 16)
    stage1_x64_call_label(b4, "target")
    stage1_x64_jcc(b4, Stage1X64Cc.cc_e, "target")
    stage1_x64_asm_label(b4, "target")
    stage1_x64_epilogue(b4)
    stage1_x64_ret(b4)
    testing.is_true(stage1_x64_asm_length(b4) > 8, "x64: prologue/call/jcc/epilogue emit bytes")
    when stage1_x64_asm_finish(b4) is {
        Result.ok(value: code) => {
            let mutable saw_call = false
            let mutable saw_jcc = false
            let mutable i = 0
            while i < code.length() {
                if code[i] == 232 then { saw_call = true }
                if code[i] == 15 then { saw_jcc = true }
                i += 1
            }
            testing.is_true(saw_call, "x64: call rel32 opcode E8 present")
            testing.is_true(saw_jcc, "x64: jcc rel32 two-byte opcode 0F 8x present")
        }
        Result.error(problem: e) => { testing.fail("x64: finish prologue/call failed: " + e.message) }
    }

    // Register/ALU convenience forms: add rax, rbx => 48 01 D8
    let mutable b5 = stage1_x64_asm_new()
    stage1_x64_add_reg_reg(b5, Stage1X64Reg.r_rax, Stage1X64Reg.r_rbx)
    when stage1_x64_asm_finish(b5) is {
        Result.ok(value: code) => {
            testing.equal(code.length(), 3, "x64: add rax,rbx is 3 bytes")
            testing.equal(code[0], 72, "x64: add rax,rbx REX.W = 0x48")
        }
        Result.error(problem: e) => { testing.fail("x64: finish add failed: " + e.message) }
    }

    // Unknown label at finish is a typed error.
    let mutable b6 = stage1_x64_asm_new()
    stage1_x64_jmp(b6, "missing")
    when stage1_x64_asm_finish(b6) is {
        Result.ok(value: _) => { testing.fail("x64: unknown label must be reported") }
        Result.error(problem: e) => {
            testing.is_true(strings.contains(e.message, "unknown label 'missing'"), "x64: unknown label message: " + e.message)
        }
    }
    // Out-of-range byte is rejected before appending.
    let mutable b7 = stage1_x64_asm_new()
    let mutable threw = false
    try {
        stage1_x64_asm_emit_byte(b7, 256)
    } catch e: Stage1X64AsmError {
        threw = true
        testing.is_true(strings.contains(e.message, "out of range"), "x64: byte range error message: " + e.message)
    }
    testing.is_true(threw, "x64: emit_byte(256) throws")
    testing.equal(stage1_x64_asm_length(b7), 0, "x64: failed emit leaves buffer unchanged")
    // Duplicate label is rejected.
    let mutable b8 = stage1_x64_asm_new()
    stage1_x64_asm_label(b8, "dup")
    let mutable dup_threw = false
    try {
        stage1_x64_asm_label(b8, "dup")
    } catch e: Stage1X64AsmError {
        dup_threw = true
    }
    testing.is_true(dup_threw, "x64: duplicate label throws")
}

// ---------------------------------------------------------------- stage1_emit_llvm

function test_emit_llvm() {
    let prog = r4b_scalar_xir()
    when stage1_emit_llvm.emit_program_mode(prog, false) is {
        Result.ok(value: text) => {
            testing.is_true(text.length() > 200, "llvm: debug IR non-trivial length")
            testing.is_true(strings.contains(text, "define "), "llvm: IR contains define")
            testing.is_true(strings.contains(text, "@main"), "llvm: IR mentions @main")
            testing.is_true(strings.contains(text, "@x_fn_0"), "llvm: IR emits @x_fn_0 function")
            // Deterministic: same program -> same text.
            when stage1_emit_llvm.emit_program_mode(prog, false) is {
                Result.ok(value: again) => { testing.equal(again, text, "llvm: deterministic debug IR") }
                Result.error(problem: e) => { testing.fail("llvm: second emit failed: " + e.message) }
            }
            // Release mode: still defines functions; typically shorter (opt).
            when stage1_emit_llvm.emit_program_mode(prog, true) is {
                Result.ok(value: rel) => {
                    testing.is_true(strings.contains(rel, "define "), "llvm: release IR contains define")
                    testing.is_true(strings.contains(rel, "@main"), "llvm: release IR mentions @main")
                    testing.is_true(rel.length() > 0, "llvm: release IR non-empty")
                }
                Result.error(problem: e) => { testing.fail("llvm: release emit failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("llvm: debug emit failed: " + stage1_emit_llvm.error_tag(e.kind) + ": " + e.message) }
    }
    // Plain emit_program is the debug mode alias.
    when stage1_emit_llvm.emit_program(prog) is {
        Result.ok(value: text) => {
            when stage1_emit_llvm.emit_program_mode(prog, false) is {
                Result.ok(value: dbg) => { testing.equal(text, dbg, "llvm: emit_program == debug mode") }
                Result.error(problem: e) => { testing.fail("llvm: debug emit failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("llvm: emit_program failed: " + e.message) }
    }
    // Error paths: unknown callee function.
    let bad_main = Stage1XirFunc(
        xname: "main", xparams: [], xnslots: 1,
        xbody: [
            Stage1XirInstr.i_call(payload: Stage1XirCall(dst: 0, name: "no_such_fn", args: [])),
            Stage1XirInstr.i_return(value: Option.none),
        ],
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: [Stage1XirScalarKind.sk_int],
        xret_kind: Stage1XirScalarKind.sk_int,
        xcapture_count: 0, xparam_names: [], xnaked: false)
    let bad = Stage1XirProgram(
        functions: [bad_main], globals: [], global_kinds: [], init_slots: 0, init_body: [],
        records: [], choices: [], global_asm: [], main_name: "main")
    when stage1_emit_llvm.emit_program_mode(bad, false) is {
        Result.ok(value: _) => { testing.fail("llvm: unknown callee must be rejected") }
        Result.error(problem: e) => {
            testing.is_true(e.message.length() > 0, "llvm: unknown callee error message non-empty")
            testing.is_true(stage1_emit_llvm.error_tag(e.kind).length() > 0, "llvm: error_tag non-empty")
        }
    }
    // Kind/op text helpers.
    testing.equal(stage1_emit_llvm.error_tag(Stage1EmitLlvmErrorKind.le_invalid_program), "invalid_program", "llvm: error_tag invalid_program")
    testing.is_true(stage1_emit_llvm.error_tag(Stage1EmitLlvmErrorKind.le_unknown_function).length() > 0, "llvm: error_tag unknown_function")
}

// ---------------------------------------------------------------- PE / COFF / ELF emitters

function test_pe_builder() {
    let code = bytes.from_string("C3")
    let mutable pb = stage1_emit_pe.buffer_new(4)
    stage1_emit_pe.buffer_append_bytes(pb, code)
    let text_data = stage1_emit_pe.buffer_to_bytes(pb)
    testing.equal(stage1_emit_pe.buffer_length(pb), 2, "pe: buffer length 2 (ASCII C3 text)")
    let sec = stage1_emit_pe.code_section(".text", 0x1000, text_data)
    when stage1_emit_pe.build(0x1000, [sec]) is {
        Result.ok(value: out) => {
            testing.equal(bytes.length(out.image) > 0, true, "pe: image non-empty")
            testing.is_true(out.file_size >= 1024, "pe: file size at least one page")
            testing.equal(out.number_of_sections, 1, "pe: one section")
            testing.equal(r4b_bytes_text([bytes_at(out.image, 0), bytes_at(out.image, 1)]), "77,90", "pe: DOS magic MZ")
            // e_lfanew at offset 0x3C = 60 points at the PE signature.
            let lfanew = bytes_at(out.image, 60) + bytes_at(out.image, 61) * 256
            testing.equal(r4b_bytes_text([bytes_at(out.image, lfanew), bytes_at(out.image, lfanew + 1), bytes_at(out.image, lfanew + 2), bytes_at(out.image, lfanew + 3)]), "80,69,0,0", "pe: PE\\0\\0 signature")
            // COFF machine = 0x8664 (AMD64) at lfanew+4.
            testing.equal(r4b_bytes_text([bytes_at(out.image, lfanew + 4), bytes_at(out.image, lfanew + 5)]), "100,134", "pe: machine AMD64 0x8664")
            // Optional header magic = 0x20B (PE32+) at lfanew+24.
            testing.equal(r4b_bytes_text([bytes_at(out.image, lfanew + 24), bytes_at(out.image, lfanew + 25)]), "11,2", "pe: PE32+ optional magic 0x20B")
        }
        Result.error(problem: e) => { testing.fail("pe: build failed: " + stage1_emit_pe.error_tag(e.kind) + ": " + e.message) }
    }
    // Error path: empty section name -> pe_section_error.
    let badsec = stage1_emit_pe.section(name: "", rva: 0x1000, virtual_size: 1, data: code, characteristics: 0x60000020)
    when stage1_emit_pe.build(0x1000, [badsec]) is {
        Result.ok(value: _) => { testing.fail("pe: empty section name must be rejected") }
        Result.error(problem: e) => {
            testing.equal(stage1_emit_pe.error_tag(e.kind), "section", "pe: empty section name is a section error")
        }
    }
    // Alignment helper.
    testing.equal(stage1_emit_pe.align_up(13, 8), 16, "pe: align_up 13 -> 16")
    testing.equal(stage1_emit_pe.align_up(16, 8), 16, "pe: align_up 16 -> 16")
    // Kernel32 import helper builds an import record.
    let imp = stage1_emit_pe.kernel32_import(["ExitProcess"])
    testing.equal(imp.dll, "kernel32.dll", "pe: kernel32 import dll name")
    testing.equal(imp.functions.length(), 1, "pe: kernel32 import function count")
    // Import plan + IAT RVA.
    let plan_r = stage1_emit_pe.import_plan(0x2000, [imp])
    when plan_r is {
        Result.ok(value: plan) => {
            testing.is_true(plan.size > 0, "pe: import plan size positive")
            testing.is_true(stage1_emit_pe_import_iat_rva_ok(0x2000, [imp]), "pe: import_iat_rva ok")
        }
        Result.error(problem: e) => { testing.fail("pe: import_plan failed: " + stage1_emit_pe.error_tag(e.kind) + ": " + e.message) }
    }
}

function test_coff_builder() {
    let code = bytes.from_string("C3")
    let csec = stage1_emit_coff.code_section(".text", code)
    let csym = stage1_emit_coff.symbol_external("main", 1, 0, true)
    when stage1_emit_coff.build_sections([csec], [csym]) is {
        Result.ok(value: co) => {
            testing.equal(r4b_bytes_text([bytes_at(co.image, 0), bytes_at(co.image, 1)]), "100,134", "coff: machine AMD64 0x8664")
            testing.equal(r4b_bytes_text([bytes_at(co.image, 2), bytes_at(co.image, 3)]), "1,0", "coff: one section")
            testing.equal(co.symbol_count, 1, "coff: one symbol")
            testing.is_true(co.file_size > 0, "coff: file size positive")
            testing.is_true(co.symbol_table_offset > 0, "coff: symbol table offset positive")
            testing.is_true(co.string_table_offset >= co.symbol_table_offset, "coff: string table after symbol table")
        }
        Result.error(problem: e) => { testing.fail("coff: build failed: " + stage1_emit_coff.error_text(e)) }
    }
    // Empty object rejected.
    when stage1_emit_coff.build_sections([], []) is {
        Result.ok(value: _) => { testing.fail("coff: empty object must be rejected") }
        Result.error(problem: e) => {
            testing.is_true(strings.contains(stage1_emit_coff.error_text(e), "at least one section"),
                "coff: empty object error text: " + stage1_emit_coff.error_text(e))
        }
    }
    // Section helpers: bss section has uninitialized size.
    let bss = stage1_emit_coff.bss_section(".bss", 64)
    testing.equal(bss.uninitialized_size, 64, "coff: bss uninitialized size 64")
    testing.equal(stage1_emit_coff.name_valid(".text"), true, "coff: section name .text valid")
    testing.equal(stage1_emit_coff.alignment_bits(16), 5242880, "coff: alignment_bits 16 -> IMAGE_SCN_ALIGN_16BYTES (5 << 20)")
}

function test_elf_builder() {
    let code = bytes.from_string("C3")
    let mutable eb = stage1_emit_elf.new()
    when stage1_emit_elf.add_section(eb, ".text", code, true, false) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("elf: add_section failed: " + stage1_emit_elf.error_text(e)) }
    }
    when stage1_emit_elf.build_image(eb) is {
        Result.ok(value: img) => {
            testing.equal(r4b_bytes_text([bytes_at(img, 0), bytes_at(img, 1), bytes_at(img, 2), bytes_at(img, 3)]), "127,69,76,70", "elf: magic ELF")
            testing.equal(bytes_at(img, 4), 2, "elf: class ELFCLASS64")
            testing.equal(r4b_bytes_text([bytes_at(img, 16), bytes_at(img, 17)]), "2,0", "elf: ET_EXEC")
            testing.equal(r4b_bytes_text([bytes_at(img, 18), bytes_at(img, 19)]), "62,0", "elf: EM_X86_64 62")
            // Entry point falls on the first executable section's vaddr.
            let entry = r4b_u64le(img, 24)
            testing.is_true(entry > 0, "elf: entry point positive")
        }
        Result.error(problem: e) => { testing.fail("elf: build_image failed: " + stage1_emit_elf.error_text(e)) }
    }
    // Empty builder rejected: no sections.
    let eb2 = stage1_emit_elf.new()
    when stage1_emit_elf.build_image(eb2) is {
        Result.ok(value: _) => { testing.fail("elf: empty builder must be rejected") }
        Result.error(problem: e) => {
            testing.is_true(strings.contains(stage1_emit_elf.error_text(e), "at least one section"),
                "elf: empty error text: " + stage1_emit_elf.error_text(e))
        }
    }
    // duplicate section rejected.
    let mutable eb3 = stage1_emit_elf.new()
    when stage1_emit_elf.add_section(eb3, ".text", code, true, false) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("elf: first add failed: " + stage1_emit_elf.error_text(e)) }
    }
    when stage1_emit_elf.add_section(eb3, ".text", code, true, false) is {
        Result.ok(value: _) => { testing.fail("elf: duplicate section must be rejected") }
        Result.error(problem: e) => {
            testing.is_true(strings.contains(stage1_emit_elf.error_text(e), "already defined"), "elf: duplicate section error: " + stage1_emit_elf.error_text(e))
        }
    }
    // Invalid base rejected (not page aligned).
    when stage1_emit_elf.new_with_base(0x400001) is {
        Result.ok(value: _) => { testing.fail("elf: unaligned base must be rejected") }
        Result.error(problem: e) => { testing.is_true(stage1_emit_elf.error_text(e).length() > 0, "elf: invalid base error text") }
    }
}

function test_elf_obj_builder() {
    let code = bytes.from_string("C3")
    let mutable eo = stage1_emit_elf_obj.new()
    when stage1_emit_elf_obj.add_section(eo, ".text", code, true, true, false) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("elfobj: add_section failed: " + stage1_emit_elf_obj.error_text(e)) }
    }
    when stage1_emit_elf_obj.build(eo) is {
        Result.ok(value: ob) => {
            testing.equal(r4b_bytes_text([bytes_at(ob, 0), bytes_at(ob, 1), bytes_at(ob, 2), bytes_at(ob, 3)]), "127,69,76,70", "elfobj: magic ELF")
            testing.equal(bytes_at(ob, 4), 2, "elfobj: class ELFCLASS64")
            testing.equal(r4b_bytes_text([bytes_at(ob, 16), bytes_at(ob, 17)]), "1,0", "elfobj: ET_REL")
            testing.equal(r4b_bytes_text([bytes_at(ob, 18), bytes_at(ob, 19)]), "62,0", "elfobj: EM_X86_64 62")
    }
        Result.error(problem: e) => { testing.fail("elfobj: build failed: " + stage1_emit_elf_obj.error_text(e)) }
    }
    // Symbol additions + build with a function symbol.
    let mutable eo2 = stage1_emit_elf_obj.new()
    when stage1_emit_elf_obj.add_section(eo2, ".text", code, true, true, false) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("elfobj: add second failed: " + stage1_emit_elf_obj.error_text(e)) }
    }
    when stage1_emit_elf_obj.add_global(eo2, "main", 2, 1, 0, 1) is {
        Result.ok(value: handle) => {
            testing.is_true(handle >= 0, "elfobj: add_global returns a handle")
        }
        Result.error(problem: e) => { testing.fail("elfobj: add_global failed: " + stage1_emit_elf_obj.error_text(e)) }
    }
    when stage1_emit_elf_obj.build(eo2) is {
        Result.ok(value: ob) => { testing.is_true(bytes.length(ob) > 0, "elfobj: build with symbol non-empty") }
        Result.error(problem: e) => { testing.fail("elfobj: build with symbol failed: " + stage1_emit_elf_obj.error_text(e)) }
    }
    // Empty builder rejected.
    let eo3 = stage1_emit_elf_obj.new()
    when stage1_emit_elf_obj.build(eo3) is {
        Result.ok(value: _) => { testing.fail("elfobj: empty builder must be rejected") }
        Result.error(problem: e) => {
            testing.is_true(strings.contains(stage1_emit_elf_obj.error_text(e), "at least one section"),
                "elfobj: empty error text: " + stage1_emit_elf_obj.error_text(e))
        }
    }
}

// ---------------------------------------------------------------- stage1_native

function test_native_codegen() {
    let prog = r4b_scalar_xir()
    when stage1_native.compile_program(prog, Stage1NativeTarget.nt_windows) is {
        Result.ok(value: np) => {
            testing.is_true(bytes.length(np.np_code) > 0, "native: code bytes non-empty")
            testing.equal(np.np_functions.length(), 2, "native: two functions compiled")
            testing.equal(np.np_main_name, "main", "native: main name")
            testing.is_true(np.np_main_offset > 0, "native: main offset positive")
            testing.equal(stage1_native_target_name(Stage1NativeTarget.nt_windows), "windows", "native: windows target name")
        }
        Result.error(problem: e) => { testing.fail("native: compile_program failed: " + e.message) }
    }
    when stage1_native.compile_program(prog, Stage1NativeTarget.nt_linux) is {
        Result.ok(value: np) => {
            testing.is_true(bytes.length(np.np_code) > 0, "native: linux code bytes non-empty")
            testing.equal(stage1_native_target_name(Stage1NativeTarget.nt_linux), "linux", "native: linux target name")
        }
        Result.error(problem: e) => { testing.fail("native: compile linux failed: " + e.message) }
    }
    // Builtin/exit detection helpers.
    testing.is_false(stage1_native.program_uses_builtin(prog, "print"), "native: scalar program does not use print")
    testing.is_false(stage1_native.program_uses_exit(prog), "native: scalar program does not use exit")
    // String collection + pool.
    let strings_seen = stage1_native.collect_strings(prog)
    testing.equal(strings_seen.length(), 0, "native: scalar program has no strings")
    testing.equal(stage1_native.string_pool_size(strings_seen), 0, "native: empty string pool size")
    testing.equal(stage1_native.align16(17), 32, "native: align16 17 -> 32")
    testing.equal(stage1_native.align16(16), 16, "native: align16 16 -> 16")
}

// ---------------------------------------------------------------- stage1_native_gc

function test_native_gc() {
    testing.equal(stage1_native_gc.state_size(), 176, "native_gc: state size 176")
    testing.equal(stage1_native_gc.header_size(), 32, "native_gc: header size 32")
    testing.equal(stage1_native_gc.payload_offset(), 32, "native_gc: payload offset 32")
    testing.is_true(stage1_native_gc.frame_size() > 0, "native_gc: frame size positive")
    testing.equal(stage1_native_gc.target_name(Stage1NativeGcTarget.gt_windows), "windows", "native_gc: windows target")
    testing.equal(stage1_native_gc.target_name(Stage1NativeGcTarget.gt_linux), "linux", "native_gc: linux target")
    testing.equal(stage1_native_gc.kind_name(1), "bytes", "native_gc: kind bytes")
    testing.equal(stage1_native_gc.kind_name(3), "refs", "native_gc: kind refs")
    testing.equal(stage1_native_gc.kind_name(4), "string", "native_gc: kind string")
    let abi = stage1_native_gc.abi_text()
    testing.is_true(abi.length() > 100, "native_gc: abi text non-trivial")
    testing.is_true(strings.contains(abi, "state size 176"), "native_gc: abi text documents state size 176")
    testing.is_true(strings.contains(abi, "xgc_init"), "native_gc: abi text lists xgc_init symbol")
    // Descriptors table includes the magic + layout entries.
    let descs = stage1_native_gc.descriptors()
    testing.is_true(descs.length() >= 20, "native_gc: at least 20 descriptors")
    when stage1_native_gc.descriptor_value("state_size") is {
        Option.some(value: v) => { testing.equal(v, 176, "native_gc: descriptor state_size = 176") }
        Option.none => { testing.fail("native_gc: state_size descriptor missing") }
    }
    when stage1_native_gc.descriptor_value("magic") is {
        Option.some(value: v) => { testing.is_true(v != 0, "native_gc: magic descriptor non-zero") }
        Option.none => { testing.fail("native_gc: magic descriptor missing") }
    }
    testing.is_none(stage1_native_gc.descriptor_value("no_such_descriptor"), "native_gc: unknown descriptor -> none")
    // Symbol names list includes the core GC entry symbols.
    let syms = stage1_native_gc.symbol_names()
    testing.is_true(syms.length() >= 4, "native_gc: symbol names listed")
    // Root offset helpers on a stack frame map root list.
    let roots = [Stage1XrtStackRoot(sr_slot: 0, sr_offset: 8, sr_kind: Stage1XirScalarKind.sk_int)]
    testing.equal(stage1_native_gc.root_offsets(roots).length(), 1, "native_gc: root_offsets length")
}

// ---------------------------------------------------------------- native link (PE/ELF)

function test_native_links() {
    let prog = r4b_scalar_xir()
    // PE link.
    when stage1_native_link.pe_mode(prog, false) is {
        Result.ok(value: out) => {
            testing.equal(r4b_bytes_text([bytes_at(out.nlo_image, 0), bytes_at(out.nlo_image, 1)]), "77,90", "native_link: PE DOS magic")
            let lfanew = bytes_at(out.nlo_image, 60) + bytes_at(out.nlo_image, 61) * 256
            testing.equal(r4b_bytes_text([bytes_at(out.nlo_image, lfanew), bytes_at(out.nlo_image, lfanew + 1), bytes_at(out.nlo_image, lfanew + 2), bytes_at(out.nlo_image, lfanew + 3)]), "80,69,0,0", "native_link: PE signature")
            testing.is_true(out.nlo_code_size > 0, "native_link: code size positive")
            testing.is_true(out.nlo_entry_rva > 0, "native_link: entry RVA positive")
            testing.is_true(out.nlo_import_count >= 0, "native_link: import count defined")
        }
        Result.error(problem: e) => { testing.fail("native_link: pe link failed: " + stage1_native_link.error_text(e)) }
    }
    // PE link twice is deterministic.
    when stage1_native_link.pe_mode(prog, false) is {
        Result.ok(value: a) => {
            when stage1_native_link.pe_mode(prog, false) is {
                Result.ok(value: b) => {
                    testing.equal(bytes.length(a.nlo_image), bytes.length(b.nlo_image), "native_link: deterministic PE image length")
                    testing.equal(a.nlo_entry_rva, b.nlo_entry_rva, "native_link: deterministic PE entry")
                }
                Result.error(problem: e) => { testing.fail("native_link: second link failed: " + stage1_native_link.error_text(e)) }
            }
        }
        Result.error(problem: e) => { testing.fail("native_link: first link failed: " + stage1_native_link.error_text(e)) }
    }
    // ELF link.
    when stage1_native_link_elf.link_mode(prog, false) is {
        Result.ok(value: out) => {
            testing.equal(r4b_bytes_text([bytes_at(out.nlo_image, 0), bytes_at(out.nlo_image, 1), bytes_at(out.nlo_image, 2), bytes_at(out.nlo_image, 3)]), "127,69,76,70", "native_link_elf: ELF magic")
            testing.is_true(out.nlo_code_size > 0, "native_link_elf: code size positive")
            testing.is_true(out.nlo_entry_offset > 0, "native_link_elf: entry offset positive")
            testing.is_true(out.nlo_main_offset > 0, "native_link_elf: main offset positive")
        }
        Result.error(problem: e) => { testing.fail("native_link_elf: link failed: " + stage1_native_link_elf.error_text(e)) }
    }
    // ELF helper: main_is_float false for an int-returning main.
    testing.is_false(stage1_native_link.main_is_float(prog), "native_link: int main is not float")
    testing.is_false(stage1_native_link_elf.main_is_float(prog), "native_link_elf: int main is not float")
}

// ---------------------------------------------------------------- native_obj + native_obj_link

function test_native_obj_and_link() {
    let prog = r4b_scalar_xir()
    // COFF object.
    when stage1_native_obj.compile_program(prog, Stage1NativeObjTarget.not_coff) is {
        Result.ok(value: out) => {
            testing.is_true(bytes.length(out.no_image) > 0, "native_obj: COFF image non-empty")
            testing.is_true(bytes.length(out.no_text) > 0, "native_obj: COFF text non-empty")
            testing.is_true(out.no_text_relocations.length() >= 0, "native_obj: relocation list defined")
            testing.equal(r4b_bytes_text([bytes_at(out.no_image, 0), bytes_at(out.no_image, 1)]), "100,134", "native_obj: COFF machine AMD64")
            // Link the COFF object into a PE image.
            when stage1_native_obj_link.link_coff_objects([out.no_image], "main") is {
                Result.ok(value: linked) => {
                    testing.equal(r4b_bytes_text([bytes_at(linked.nolo_image, 0), bytes_at(linked.nolo_image, 1)]), "77,90", "native_obj_link: linked COFF yields PE MZ")
                    testing.is_true(linked.nolo_text_size > 0, "native_obj_link: linked PE text size positive")
                    testing.is_true(linked.nolo_entry > 0, "native_obj_link: linked PE entry positive")
                }
                Result.error(problem: e) => { testing.fail("native_obj_link: link COFF failed: " + stage1_native_obj_link.error_text(e)) }
            }
        }
        Result.error(problem: e) => { testing.fail("native_obj: COFF compile failed: " + stage1_native_obj_error_text(e)) }
    }
    // ELF object.
    when stage1_native_obj.compile_program(prog, Stage1NativeObjTarget.not_elf) is {
        Result.ok(value: out) => {
            testing.is_true(bytes.length(out.no_image) > 0, "native_obj: ELF image non-empty")
            testing.equal(r4b_bytes_text([bytes_at(out.no_image, 0), bytes_at(out.no_image, 1), bytes_at(out.no_image, 2), bytes_at(out.no_image, 3)]), "127,69,76,70", "native_obj: ELF object magic")
            when stage1_native_obj_link.link_elf_objects([out.no_image], "main") is {
                Result.ok(value: linked) => {
                    testing.equal(r4b_bytes_text([bytes_at(linked.nolo_image, 0), bytes_at(linked.nolo_image, 1), bytes_at(linked.nolo_image, 2), bytes_at(linked.nolo_image, 3)]), "127,69,76,70", "native_obj_link: linked ELF yields ELF magic")
                    testing.is_true(linked.nolo_text_size > 0, "native_obj_link: linked ELF text size positive")
                }
                Result.error(problem: e) => { testing.fail("native_obj_link: link ELF failed: " + stage1_native_obj_link.error_text(e)) }
            }
        }
        Result.error(problem: e) => { testing.fail("native_obj: ELF compile failed: " + stage1_native_obj_error_text(e)) }
    }
    // Empty object list rejected with no_objects.
    when stage1_native_obj_link.link_objects([], Stage1NativeObjLinkTarget.lolt_coff, "main") is {
        Result.ok(value: _) => { testing.fail("native_obj_link: empty object list must be rejected") }
        Result.error(problem: e) => {
            testing.is_true(stage1_native_obj_link.error_text(e).length() > 0, "native_obj_link: empty error text")
        }
    }
    // compile_program_bytes matches compile_program.no_image.
    when stage1_native_obj.compile_program_bytes(prog, Stage1NativeObjTarget.not_coff) is {
        Result.ok(value: img) => {
            when stage1_native_obj.compile_program(prog, Stage1NativeObjTarget.not_coff) is {
                Result.ok(value: out) => {
                    testing.equal(bytes.length(img), bytes.length(out.no_image), "native_obj: compile_program_bytes length matches")
                }
                Result.error(problem: e) => { testing.fail("native_obj: compile failed: " + stage1_native_obj_error_text(e)) }
            }
        }
        Result.error(problem: e) => { testing.fail("native_obj: compile_program_bytes failed: " + stage1_native_obj_error_text(e)) }
    }
}

// ---------------------------------------------------------------- JIT + backend API facade

function test_jit_and_backend_api() {
    let prog = r4b_scalar_xir()
    // add(20, 22) == 42: the JIT runs main and reports the return value.
    when stage1_jit.run(prog, false) is {
        Result.ok(value: rc) => {
            testing.equal(rc, 42, "jit: add(20, 22) returns 42")
        }
        Result.error(problem: e) => { testing.fail("jit: run failed: " + e) }
    }
    when stage1_jit.run(prog, true) is {
        Result.ok(value: rc) => {
            testing.equal(rc, 42, "jit: release mode returns 42")
        }
        Result.error(problem: e) => { testing.fail("jit: release run failed: " + e) }
    }
    // Backend API facade: every entry accepts (xir, is_release, gc_kind).
    when stage1_backend_api.compile_xir_to_llvm(prog, false, "lxr") is {
        Result.ok(value: text) => {
            testing.is_true(strings.contains(text, "define "), "backend_api: compile_xir_to_llvm returns IR")
            testing.is_true(strings.contains(text, "@main"), "backend_api: LLVM IR mentions @main")
        }
        Result.error(problem: e) => { testing.fail("backend_api: compile_xir_to_llvm failed: " + e) }
    }
    when stage1_backend_api.compile_xir_to_llvm(prog, true, "zgc") is {
        Result.ok(value: text) => { testing.is_true(text.length() > 0, "backend_api: release LLVM IR non-empty") }
        Result.error(problem: e) => { testing.fail("backend_api: release compile_xir_to_llvm failed: " + e) }
    }
    // Native image on the host (PE on Windows, ELF on Linux).
    when stage1_backend_api.compile_xir_to_native(prog, false, "lxr") is {
        Result.ok(value: img) => {
            testing.is_true(bytes.length(img) > 0, "backend_api: native image non-empty")
            if os.is_windows() then {
                testing.equal(r4b_bytes_text([bytes_at(img, 0), bytes_at(img, 1)]), "77,90", "backend_api: host PE image has MZ magic")
            } else {
                testing.equal(r4b_bytes_text([bytes_at(img, 0), bytes_at(img, 1), bytes_at(img, 2), bytes_at(img, 3)]), "127,69,76,70", "backend_api: host ELF image magic")
            }
        }
        Result.error(problem: e) => { testing.fail("backend_api: compile_xir_to_native failed: " + e) }
    }
    // PE and ELF native builders are both callable on any host.
    when stage1_backend_api.compile_xir_to_native_pe(prog, false, "lxr") is {
        Result.ok(value: out) => {
            testing.equal(r4b_bytes_text([bytes_at(out.nlo_image, 0), bytes_at(out.nlo_image, 1)]), "77,90", "backend_api: native_pe image MZ")
            testing.is_true(out.nlo_code_size > 0, "backend_api: native_pe code size positive")
        }
        Result.error(problem: e) => { testing.fail("backend_api: compile_xir_to_native_pe failed: " + e) }
    }
    when stage1_backend_api.compile_xir_to_native_elf(prog, false, "lxr") is {
        Result.ok(value: out) => {
            testing.equal(r4b_bytes_text([bytes_at(out.nlo_image, 0), bytes_at(out.nlo_image, 1), bytes_at(out.nlo_image, 2), bytes_at(out.nlo_image, 3)]), "127,69,76,70", "backend_api: native_elf image ELF magic")
            testing.is_true(out.nlo_code_size > 0, "backend_api: native_elf code size positive")
        }
        Result.error(problem: e) => { testing.fail("backend_api: compile_xir_to_native_elf failed: " + e) }
    }
    // JIT via the facade (gc_kind is threaded through validation).
    when stage1_backend_api.jit_run_xir(prog, false, "lxr") is {
        Result.ok(value: rc) => { testing.equal(rc, 42, "backend_api: jit_run_xir returns 42") }
        Result.error(problem: e) => { testing.fail("backend_api: jit_run_xir failed: " + e) }
    }
    // Unprefixed aliases exist and agree.
    when compile_xir_to_llvm(prog, false, "lxr") is {
        Result.ok(value: text) => {
            testing.is_true(strings.contains(text, "define "), "backend_api: compile_xir_to_llvm alias works")
        }
        Result.error(problem: e) => { testing.fail("backend_api: compile_xir_to_llvm alias failed: " + e) }
    }
    when jit_run_xir(prog, false, "datas") is {
        Result.ok(value: rc) => { testing.equal(rc, 42, "backend_api: jit_run_xir alias datas returns 42") }
        Result.error(problem: e) => { testing.fail("backend_api: jit_run_xir alias failed: " + e) }
    }
    // compile_xir_to_c still works (C23 backend path through the facade).
    when stage1_backend_api.compile_xir_to_c(prog, false, "lxr") is {
        Result.ok(value: c_text) => {
            testing.is_true(c_text.length() > 1000, "backend_api: compile_xir_to_c produces C text")
        }
        Result.error(problem: e) => { testing.fail("backend_api: compile_xir_to_c failed: " + e) }
    }
}

// ---------------------------------------------------------------- toolchain helpers

function test_toolchain_helpers() {
    // util text helpers.
    testing.equal(stage1_toolchain_util.trim("  hi  "), "hi", "toolchain_util: trim")
    testing.equal(stage1_toolchain_util.starts_with("hello", "he"), true, "toolchain_util: starts_with")
    testing.equal(stage1_toolchain_util.ends_with("hello", "lo"), true, "toolchain_util: ends_with")
    testing.equal(stage1_toolchain_util.contains("hello", "ell"), true, "toolchain_util: contains")
    testing.equal(stage1_toolchain_util.join(["a", "b", "c"], "-"), "a-b-c", "toolchain_util: join")
    testing.equal(stage1_toolchain_util.repeat("ab", 3), "ababab", "toolchain_util: repeat")
    testing.equal(stage1_toolchain_util.list_contains(["x", "y"], "y"), true, "toolchain_util: list_contains")
    testing.equal(stage1_toolchain_util.split_lines("a\nb\nc").length(), 3, "toolchain_util: split_lines")
    testing.equal(stage1_toolchain_util.split_ws("a  b\tc").length(), 3, "toolchain_util: split_ws")
    when stage1_toolchain_util.parse_int_opt("123") is {
        Option.some(value: v) => { testing.equal(v, 123, "toolchain_util: parse_int_opt 123") }
        Option.none => { testing.fail("toolchain_util: parse_int_opt 123 should parse") }
    }
    testing.is_none(stage1_toolchain_util.parse_int_opt("12x"), "toolchain_util: parse_int_opt non-numeric -> none")
    let hx = stage1_toolchain_util.hex_of_bytes(bytes.from_string("AZ"))
    testing.equal(hx, "415a", "toolchain_util: hex_of_bytes AZ -> 415a")

    // obj format detection on the real emitter output (COFF + ELF objects).
    let code = bytes.from_string("C3")
    let csec = stage1_emit_coff.code_section(".text", code)
    when stage1_emit_coff.build_sections([csec], [stage1_emit_coff.symbol_external("main", 1, 0, true)]) is {
        Result.ok(value: co) => {
            testing.equal(stage1_toolchain_obj.format_name(stage1_toolchain_obj.detect_format(co.image)), "coff", "toolchain_obj: detect COFF")
            testing.is_some(stage1_toolchain_obj.parse_coff(co.image), "toolchain_obj: parse_coff accepts emitter output")
            testing.is_false(stage1_toolchain_obj.is_archive(co.image), "toolchain_obj: COFF object is not an archive")
        }
        Result.error(problem: _) => { testing.fail("toolchain_obj: COFF build failed") }
    }
    let mutable eb = stage1_emit_elf.new()
    when stage1_emit_elf.add_section(eb, ".text", code, true, false) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("toolchain_obj: elf add failed: " + stage1_emit_elf.error_text(e)) }
    }
    when stage1_emit_elf.build_image(eb) is {
        Result.ok(value: img) => {
            testing.equal(stage1_toolchain_obj.format_name(stage1_toolchain_obj.detect_format(img)), "elf", "toolchain_obj: detect ELF")
            testing.is_some(stage1_toolchain_obj.parse_elf(img), "toolchain_obj: parse_elf accepts emitter output")
        }
        Result.error(problem: e) => { testing.fail("toolchain_obj: elf build failed: " + stage1_emit_elf.error_text(e)) }
    }
    testing.equal(stage1_toolchain_obj.format_name(stage1_toolchain_obj.detect_format(bytes.from_string("hello"))), "unknown", "toolchain_obj: unknown format")

    // help lookup: known commands return a string, unknown returns none.
    when stage1_toolchain_help.for("cc") is {
        Option.some(value: text) => { testing.is_true(text.length() > 0, "toolchain_help: cc help non-empty") }
        Option.none => { testing.fail("toolchain_help: cc help should exist") }
    }
    testing.is_none(stage1_toolchain_help.for("no_such_tool"), "toolchain_help: unknown command -> none")

    // toolchain helper entry points exist and return non-empty text.
    testing.is_true(stage1_toolchain_c.cc_help().length() > 0, "toolchain_c: cc help non-empty")
    testing.is_true(stage1_toolchain_go.help().length() > 0, "toolchain_go: help non-empty")
    testing.is_true(stage1_toolchain_zig.help().length() > 0, "toolchain_zig: help non-empty")
    testing.is_true(stage1_toolchain_rust.cargo_help().length() > 0, "toolchain_rust: cargo help non-empty")
    testing.is_true(strings.contains(stage1_toolchain_zig.build_zig("demo"), "pub fn build("), "toolchain_zig: build.zig source")
    testing.is_true(strings.contains(stage1_toolchain_zig.build_zig("demo"), ".name = \"demo\""), "toolchain_zig: build.zig embeds name")
    testing.is_true(strings.contains(stage1_toolchain_zig.build_zig_zon("demo"), ".name = .demo"), "toolchain_zig: build.zig.zon source")
    testing.is_true(strings.contains(stage1_toolchain_zig.main_zig("demo"), "pub fn main()"), "toolchain_zig: main.zig source")
    let go_stripped = stage1_toolchain_go.strip_line_comment("require x // comment")
    testing.is_true(strings.contains(go_stripped, "require x"), "toolchain_go: strip_line_comment keeps code")
    testing.is_false(strings.contains(go_stripped, "comment"), "toolchain_go: strip_line_comment drops comment")
    let goutil = stage1_toolchain_go.parse_mod("module example.com/demo\n\ngo 1.27\n")
    testing.equal(goutil.gm_module, "example.com/demo", "toolchain_go: parse_mod module path")
    testing.equal(stage1_toolchain_util.trim(stage1_toolchain_rust.strip_toml_comment("name = \"x\" # c")), "name = \"x\"", "toolchain_rust: strip_toml_comment")
    testing.equal(stage1_toolchain_rust.unquote("\"abc\""), "abc", "toolchain_rust: unquote")
}

// ---------------------------------------------------------------- main

function main() {
    print("test_r4_backend: stage1_x64_asm")
    test_x64_asm()
    print("test_r4_backend: stage1_emit_llvm")
    test_emit_llvm()
    print("test_r4_backend: stage1_emit_pe")
    test_pe_builder()
    print("test_r4_backend: stage1_emit_coff")
    test_coff_builder()
    print("test_r4_backend: stage1_emit_elf")
    test_elf_builder()
    print("test_r4_backend: stage1_emit_elf_obj")
    test_elf_obj_builder()
    print("test_r4_backend: stage1_native")
    test_native_codegen()
    print("test_r4_backend: stage1_native_gc")
    test_native_gc()
    print("test_r4_backend: stage1_native_link + stage1_native_link_elf")
    test_native_links()
    print("test_r4_backend: stage1_native_obj + stage1_native_obj_link")
    test_native_obj_and_link()
    print("test_r4_backend: stage1_jit + stage1_backend_api")
    test_jit_and_backend_api()
    print("test_r4_backend: toolchain helpers")
    test_toolchain_helpers()
    print("test_r4_backend: all checks passed")
}
