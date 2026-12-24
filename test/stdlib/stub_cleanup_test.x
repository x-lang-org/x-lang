// Regression tests for the implementation_audit stub-like cleanup:
// panic entry points delegate to one runtime failure path, ptrx drops validate
// their pointee, and the remaining compatibility hooks stay callable without
// introducing fake state or side effects.

import bytes
import elf
import flagx
import intrinsics
import macho
import memaux
import miscx
import opsx
import os
import panicx
import pe
import process
import ptrx
import strings
import taskx
import testing
import zigzir
import zigzoir

function run_probe(case_name: string) {
    if case_name == "panic" then {
        panicx.panic("stub cleanup panic probe")
    } else if case_name == "panic_const" then {
        panicx.panic_const("stub cleanup const probe")
    } else if case_name == "panic_fmt" then {
        panicx.panic_fmt("stub cleanup fmt probe")
    } else if case_name == "panic_nounwind_nobacktrace" then {
        panicx.panic_nounwind_nobacktrace("stub cleanup nounwind probe")
    } else if case_name == "const_panic_fmt" then {
        panicx.const_panic_fmt("stub cleanup const fmt probe")
    } else if case_name == "const_add" then {
        panicx.panic_const_add_overflow()
    } else if case_name == "const_div_zero" then {
        panicx.panic_const_div_by_zero()
    } else if case_name == "const_async_gen_panic" then {
        panicx.panic_const_async_gen_fn_resumed_panic()
    } else if case_name == "const_gen_none_drop" then {
        panicx.panic_const_gen_fn_none_drop()
    } else if case_name == "unreachable" then {
        panicx.unreachable_display()
    } else if case_name == "misc_todo" then {
        miscx.todo()
    } else if case_name == "misc_unimplemented" then {
        miscx.unimplemented()
    } else if case_name == "misc_unreachable" then {
        miscx.unreachable()
    } else if case_name == "misc_compile_error" then {
        miscx.compile_error("compile probe")
    } else if case_name == "intr_abort" then {
        intrinsics.abort()
    } else if case_name == "intr_unreachable" then {
        intrinsics.unreachable()
    } else if case_name == "intr_panic" then {
        intrinsics.panic()
    } else if case_name == "testing_fail" then {
        testing.fail("testing probe message")
    } else if case_name == "ptrx_drop_invalid" then {
        let items: [integer] = []
        let p = ptrx.new(items, 0)
        ptrx.drop_in_place(p)
    } else if case_name == "ptrx_nonnull_drop_invalid" then {
        let items: [integer] = []
        let p = ptrx.nonnull_from_raw_parts(items, 0)
        ptrx.nonnull_drop_in_place(p)
    }
}

function expect_probe_failure(executable: string, probe: string, expected: string) {
    let result = process.run(executable, ["--stub-cleanup-probe", probe])
    when result is {
        Result.ok(value: output) => {
            when process.exit_code(output) is {
                Option.some(value: code) => {
                    testing.is_true(code != 0, "probe " + probe + " should exit non-zero")
                }
                Option.none => { testing.fail("probe " + probe + " terminated by signal") }
            }
            when process.stderr_text(output) is {
                Result.ok(value: text) => {
                    testing.is_true(strings.contains(text, expected),
                        "probe " + probe + " stderr should contain " + expected + ", got " + text)
                }
                Result.error(problem: e) => {
                    testing.fail("probe " + probe + " stderr: " + e.message)
                }
            }
        }
        Result.error(problem: e) => {
            testing.fail("probe " + probe + " failed to start: " + e.message)
        }
    }
}

function main() {
    let args = os.arguments()
    if args.length() >= 2 and args[0] == "--stub-cleanup-probe" then {
        run_probe(args[1])
        return
    }

    // Panic wrappers all report through panicx_panic's _runtime_fail sink.
    let mutable executable = ""
    when os.executable_path() is {
        Result.ok(value: exe_path) => { executable = exe_path }
        Result.error(problem: e) => { testing.fail("cannot locate test executable: " + e.message) }
    }
    expect_probe_failure(executable, "panic", "stub cleanup panic probe")
    expect_probe_failure(executable, "panic_const", "stub cleanup const probe")
    expect_probe_failure(executable, "panic_fmt", "stub cleanup fmt probe")
    expect_probe_failure(executable, "panic_nounwind_nobacktrace", "stub cleanup nounwind probe")
    expect_probe_failure(executable, "const_panic_fmt", "stub cleanup const fmt probe")
    expect_probe_failure(executable, "const_add", "attempt to add with overflow")
    expect_probe_failure(executable, "const_div_zero", "attempt to divide by zero")
    expect_probe_failure(executable, "const_async_gen_panic", "`async gen fn` resumed after panicking")
    expect_probe_failure(executable, "const_gen_none_drop", "`gen fn` returned None while dropping")
    expect_probe_failure(executable, "unreachable", "entered unreachable code")
    expect_probe_failure(executable, "misc_todo", "not yet implemented")
    expect_probe_failure(executable, "misc_unimplemented", "not implemented")
    expect_probe_failure(executable, "misc_unreachable", "entered unreachable code")
    expect_probe_failure(executable, "misc_compile_error", "compile probe")
    expect_probe_failure(executable, "intr_abort", "intrinsics: abort")
    expect_probe_failure(executable, "intr_unreachable", "entered unreachable code")
    expect_probe_failure(executable, "intr_panic", "intrinsics: panic")
    expect_probe_failure(executable, "testing_fail", "testing probe message")

    // ptrx drops keep GC-managed values intact and reject invalid pointees.
    let mutable ptr_items: [integer] = [10, 20]
    let ptr = ptrx.new(ptr_items, 0)
    ptrx.drop_in_place(ptr)
    testing.equal(ptrx.read(ptr), 10, "ptrx drop_in_place leaves value readable")
    testing.equal(ptr_items[1], 20)
    let nonnull = ptrx.nonnull_from_ref(ptr_items, 1)
    ptrx.nonnull_drop_in_place(nonnull)
    testing.equal(ptrx.nonnull_read(nonnull), 20, "nonnull drop_in_place leaves value readable")
    expect_probe_failure(executable, "ptrx_drop_invalid", "ptrx: drop_in_place on null or out-of-range pointer")
    expect_probe_failure(executable, "ptrx_nonnull_drop_invalid", "ptrx: drop_in_place on null or out-of-range pointer")

    // GC-managed compatibility drop/forget helpers consume values safely.
    memaux.drop(1)
    memaux.forget("value")
    let dropped_slot = memaux.maybeuninit_new(7)
    memaux.maybeuninit_assume_init_drop(dropped_slot)
    when dropped_slot.cells[0] is {
        Option.some(value: _) => { testing.fail("maybeuninit_assume_init_drop should clear tracked state") }
        Option.none => { }
    }
    let manual = memaux.manuallydrop_new(9)
    memaux.manuallydrop_drop(manual)
    opsx.drop(3)
    opsx.drop_pin(4)
    taskx.future_async_drop(5)
    taskx.noop_callback()
    let noop_waker = taskx.waker_noop()
    taskx.waker_wake(noop_waker)
    taskx.waker_wake_by_ref(noop_waker)
    let local_noop = taskx.local_waker_noop()
    taskx.local_waker_wake(local_noop)
    taskx.local_waker_wake_by_ref(local_noop)
    let raw = taskx.raw_waker_new(11, 22)
    let from_raw = taskx.waker_from_raw(raw)
    testing.equal(taskx.waker_data(from_raw), 11)
    testing.equal(taskx.waker_vtable(from_raw), 22)
    taskx.waker_wake(from_raw)

    // Default flag usage remains inert until a caller installs one.
    flagx.noop()
    testing.is_false(flagx.usage_configured(), "flagx usage initially unconfigured")
    let mutable flag_set = flagx.new("probe")
    let default_usage = flag_set.usage
    default_usage()
    let global_usage = flagx.usage_get()
    global_usage()
    testing.is_false(flagx.usage_configured(), "default flag usage must not mark configured")
    testing.equal(flagx.name(flag_set), "probe")

    // zigzir/zigzoir keep no global container, so deinit is a safe no-op.
    zigzir.deinit()
    testing.is_true(zigzir.inst_tag_is_always_void("store"), "zigzir helpers work after deinit")
    let contents = zigzir.decl_contents_init(["first", "second"])
    zigzir.decl_contents_deinit(contents)
    testing.equal(contents.decls.length(), 0, "decl_contents_deinit clears observable contents")
    zigzoir.deinit()
    testing.equal(zigzoir.null_terminated_string_get("still"), "still")

    // ELF/PE/Mach-O readers are memory-only: close is idempotent and data stays readable.
    let elf_header = ElfFileHeader(
        class: 2, data: 1, version: 1, os_abi: 0, abi_version: 0,
        byte_order: 1, type_value: 2, machine: 62, entry: 4096)
    let elf_file = ElfFile(
        file_header: elf_header, progs: [], sections: [], data: bytes.new(),
        is_64: true, little_endian: true)
    elf.close(elf_file)
    elf.close(elf_file)
    testing.equal(elf_file.file_header.entry, 4096, "elf close leaves header readable")
    testing.equal(elf_file.progs.length(), 0)

    let pe_header = PeFileHeader(
        machine: 34404, number_of_sections: 0, time_date_stamp: 0,
        pointer_to_symbol_table: 0, number_of_symbols: 0,
        size_of_optional_header: 0, characteristics: 2)
    let pe_file = PeFile(
        file_header: pe_header,
        optional_header32: Option.none,
        optional_header64: Option.none,
        sections: [], symbols: [], coff_symbols: [],
        string_table: PeStringTable(base: 0, size: 0, data: bytes.new()),
        data: bytes.new(), is_64: true, optional_header_raw: bytes.new())
    pe.close(pe_file)
    pe.close(pe_file)
    testing.equal(pe_file.file_header.machine, 34404, "pe close leaves header readable")

    let macho_header = MachoFileHeader(
        magic: 0xfeedfacf, cpu: 16777223, sub_cpu: 3, type_value: 2,
        ncmd: 0, cmdsz: 0, flags: 0)
    let macho_file = MachoFile(
        file_header: macho_header, loads: [], segments: [], sections: [],
        symtab: Option.none, dysymtab: Option.none, dylibs: [], rpaths: [],
        threads: [], byte_order: 1, data: bytes.new(), is_64: true)
    macho.close(macho_file)
    macho.file_close(macho_file)
    testing.equal(macho_file.file_header.cpu, 16777223, "macho close leaves header readable")
    let fat_header = MachoFatArchHeader(
        cpu: 16777223, sub_cpu: 3, offset: 0, size: 0, align: 0)
    let fat_arch = MachoFatArch(fat_arch_header: fat_header, file: macho_file)
    let fat_file = MachoFatFile(magic: 0xcafebabe, arches: [fat_arch])
    macho.fat_arch_close(fat_arch)
    macho.fat_close(fat_file)
    testing.equal(fat_file.arches.length(), 1, "macho fat close keeps arches readable")

    // Generic prefetch/nontemporal hints are documented inert no-ops.
    intrinsics.prefetch_read_data(1)
    intrinsics.prefetch_read_instruction(2)
    intrinsics.prefetch_write_data(3)
    intrinsics.prefetch_write_instruction(4)
    intrinsics.nontemporal_store("value")

    print("stub_cleanup_test ok")
}
