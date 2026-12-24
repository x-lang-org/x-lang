import bytes
import gosym
import macho
import pe
import testing

function main() {
    let data = bytes.from_string("hello world")
    let sh = PeSectionHeader(name: ".text", virtual_size: 11, virtual_address: 0x1000, size: 11, offset: 0, pointer_to_relocations: 0, pointer_to_line_numbers: 0, number_of_relocations: 0, number_of_line_numbers: 0, characteristics: 0)
    let sec = PeSection(section_header: sh, reader_at: data, relocs: [])
    when pe.section_open(sec) is {
        Result.ok(value: opened) => { testing.equal(bytes.length(opened), 11) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when pe.section_read_at(sec, 6, 5) is {
        Result.ok(value: part) => {
            when bytes.to_string(part) is {
                Result.ok(value: text) => { testing.equal(text, "world") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let str_data = bytes.from_string("\u0000abc")
    let table = PeStringTable(base: 0, size: 4, data: str_data)
    when pe.string_table_string_of(table, 1) is {
        Result.ok(value: s) => { testing.equal(s, "abc") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let cs = PeCOFFSymbol(name: "fn", value: 1, section_number: 1, type_value: 0x20, storage_class: 2, number_of_aux_symbols: 0)
    testing.equal(pe.coff_symbol_full_name(cs), "fn")
    let ferr = PeFormatError(offset: 4, message: "bad pe")
    testing.is_true(pe.format_error_string(ferr).length() > 0)

    testing.equal(macho.reloc_generic_string(0), "GENERIC_RELOC_VANILLA")
    testing.equal(macho.reloc_generic_gostring(1), "macho.GENERIC_RELOC_PAIR")
    testing.equal(macho.reloc_x86_64_string(2), "X86_64_RELOC_BRANCH")
    testing.equal(macho.reloc_arm_string(5), "ARM_RELOC_BR24")
    testing.equal(macho.reloc_arm64_string(10), "ARM64_RELOC_ADDEND")
    let mferr = MachoFormatError(offset: 2, message: "bad macho")
    testing.is_true(macho.format_error_string(mferr).length() > 0)
    let seg_header = MachoSegmentHeader(cmd: 0x19, len: 72, name: "__TEXT", addr: 0, memsz: 0, offset: 0, filesz: 0, maxprot: 0, prot: 0, nsect: 0, flag: 0)
    let segment = MachoSegment(segment_header: seg_header, reader_at: data, data: data, load_bytes: data)
    let symtab_cmd = MachoSymtabCmd(cmd: 2, len: 24, symoff: 0, nsyms: 2, stroff: 0, strsize: 0)
    let syms: [MachoNlist] = [
        MachoNlist(name: "_undef", type_value: 1, sect: 0, desc: 0, value: 0),
        MachoNlist(name: "_def", type_value: 15, sect: 1, desc: 0, value: 4096),
    ]
    let symtab = MachoSymtab(symtab_cmd: symtab_cmd, syms: syms, raw: data)
    let dylib = MachoDylib(name: "/usr/lib/libSystem.B.dylib", time: 0, current_version: 0, compat_version: 0, raw: data)
    let file_header = MachoFileHeader(magic: 0xfeedfacf, cpu: 0x01000007, sub_cpu: 3, type_value: 2, ncmd: 0, cmdsz: 0, flags: 0)
    let empty_bytes = bytes.new()
    let file = MachoFile(file_header: file_header, loads: [], segments: [segment], sections: [], symtab: Option.some(value: symtab), dysymtab: Option.none, dylibs: [dylib], rpaths: [], threads: [], byte_order: 1, data: data, is_64: true)
    when macho.file_imported_libraries(file) is {
        Result.ok(value: libs) => {
            testing.equal(libs.length(), 1)
            testing.equal(libs[0], "/usr/lib/libSystem.B.dylib")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when macho.file_imported_symbols(file) is {
        Result.ok(value: names) => {
            testing.equal(names.length(), 1)
            testing.equal(names[0], "_undef")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when macho.file_segment(file, "__TEXT") is {
        Option.some(value: found) => { testing.equal(found.segment_header.name, "__TEXT") }
        Option.none => { testing.fail("segment not found") }
    }

    let sym_item = GosymSym(value: 4096, type_value: 84, name: "main.f", go_type: 0)
    let fn_item = GosymFunc(entry: 4096, end: 4160, frame_size: 16, name: "main.f", value: 4096, type_value: 84, go_type: 0)
    let tbl = GosymTable(files: [], funcs: [fn_item], objs: [], syms: [sym_item], line_table: Option.none)
    when gosym.sym_func(tbl, sym_item) is {
        Option.some(value: got) => { testing.equal(got.name, "main.f") }
        Option.none => { testing.fail("sym_func none") }
    }
    when gosym.func_sym(tbl, fn_item) is {
        Option.some(value: got) => { testing.equal(got.name, "main.f") }
        Option.none => { testing.fail("func_sym none") }
    }
    testing.equal(gosym.func_locals(tbl, fn_item).length(), 0)
    testing.equal(gosym.func_params(tbl, fn_item).length(), 0)
    when gosym.func_obj(tbl, fn_item) is {
        Option.some(value: _) => { testing.fail("unexpected obj") }
        Option.none => { }
    }
    print("debug helpers ok")
}
