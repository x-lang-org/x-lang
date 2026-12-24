import bytes
import elf
import errors
import testing

function pad_to(data: Bytes, offset: integer) {
    while bytes.length(data) < offset {
        bytes.append(data, 0)
    }
}

function put_u16(data: Bytes, offset: integer, value: integer) {
    bytes.set(data, offset, value & 255)
    bytes.set(data, offset + 1, (value >> 8) & 255)
}

function put_u32(data: Bytes, offset: integer, value: integer) {
    bytes.set(data, offset, value & 255)
    bytes.set(data, offset + 1, (value >> 8) & 255)
    bytes.set(data, offset + 2, (value >> 16) & 255)
    bytes.set(data, offset + 3, (value >> 24) & 255)
}

function put_u64(data: Bytes, offset: integer, value: integer) {
    put_u32(data, offset, value & 4294967295)
    put_u32(data, offset + 4, (value >> 32) & 4294967295)
}

function append_u32(data: Bytes, value: integer) {
    bytes.append(data, value & 255)
    bytes.append(data, (value >> 8) & 255)
    bytes.append(data, (value >> 16) & 255)
    bytes.append(data, (value >> 24) & 255)
}

function append_u64(data: Bytes, value: integer) {
    append_u32(data, value & 4294967295)
    append_u32(data, (value >> 32) & 4294967295)
}

function append_sym64(data: Bytes, name: integer, info: integer, other: integer, shndx: integer, value: integer, size: integer) {
    append_u32(data, name)
    bytes.append(data, info)
    bytes.append(data, other)
    bytes.append(data, shndx & 255)
    bytes.append(data, (shndx >> 8) & 255)
    append_u64(data, value)
    append_u64(data, size)
}

function append_section_header(data: Bytes, name: integer, type_value: integer, flags: integer, addr: integer, offset: integer, size: integer, link: integer, info: integer, align: integer, entsize: integer) {
    append_u32(data, name)
    append_u32(data, type_value)
    append_u64(data, flags)
    append_u64(data, addr)
    append_u64(data, offset)
    append_u64(data, size)
    append_u32(data, link)
    append_u32(data, info)
    append_u64(data, align)
    append_u64(data, entsize)
}

function build_elf() -> Bytes {
    let data = bytes.new(1024)
    pad_to(data, 0x40)
    bytes.append(data, 222)
    bytes.append(data, 173)
    bytes.append(data, 190)
    bytes.append(data, 239)
    pad_to(data, 0x50)
    bytes.append_string(data, "\0foo\0bar\0")
    pad_to(data, 0x60)
    append_sym64(data, 0, 0, 0, 0, 0, 0)
    append_sym64(data, 1, 18, 0, 1, 0x1000, 16)
    append_sym64(data, 5, 1, 0, 1, 0x2000, 4)
    pad_to(data, 0xA8)
    bytes.append_string(data, "\0libc.so.6\0puts\0")
    pad_to(data, 0xB8)
    append_sym64(data, 0, 0, 0, 0, 0, 0)
    append_sym64(data, 11, 18, 0, 0, 0, 0)
    pad_to(data, 0xE8)
    append_u64(data, 1)
    append_u64(data, 1)
    append_u64(data, 0)
    append_u64(data, 0)
    pad_to(data, 0x108)
    bytes.append_string(data, "\0.text\0.symtab\0.strtab\0.dynsym\0.dynstr\0.dynamic\0.shstrtab\0")
    pad_to(data, 0x148)
    append_u32(data, 1)
    append_u32(data, 5)
    append_u64(data, 0x40)
    append_u64(data, 0x400000)
    append_u64(data, 0x400008)
    append_u64(data, 4)
    append_u64(data, 4)
    append_u64(data, 0x1000)
    pad_to(data, 0x200)
    append_section_header(data, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    append_section_header(data, 1, 1, 6, 0x400000, 0x40, 4, 0, 0, 16, 0)
    append_section_header(data, 7, 2, 0, 0, 0x60, 72, 3, 1, 8, 24)
    append_section_header(data, 15, 3, 0, 0, 0x50, 9, 0, 0, 1, 0)
    append_section_header(data, 23, 11, 2, 0, 0xB8, 48, 5, 1, 8, 24)
    append_section_header(data, 31, 3, 0, 0, 0xA8, 16, 0, 0, 1, 0)
    append_section_header(data, 39, 6, 3, 0, 0xE8, 32, 5, 0, 8, 16)
    append_section_header(data, 48, 3, 0, 0, 0x108, 58, 0, 0, 1, 0)
    pad_to(data, 0x400)
    bytes.set(data, 0, 127)
    bytes.set(data, 1, 69)
    bytes.set(data, 2, 76)
    bytes.set(data, 3, 70)
    bytes.set(data, 4, 2)
    bytes.set(data, 5, 1)
    bytes.set(data, 6, 1)
    bytes.set(data, 7, 0)
    bytes.set(data, 8, 0)
    put_u16(data, 16, 2)
    put_u16(data, 18, 62)
    put_u32(data, 20, 1)
    put_u64(data, 24, 0x401000)
    put_u64(data, 32, 0x148)
    put_u64(data, 40, 0x200)
    put_u32(data, 48, 0)
    put_u16(data, 52, 64)
    put_u16(data, 54, 56)
    put_u16(data, 56, 1)
    put_u16(data, 58, 64)
    put_u16(data, 60, 8)
    put_u16(data, 62, 7)
    return data
}

function main() {
    let data = build_elf()
    let parsed = elf.new_file(data)
    let mutable file = ElfFile(file_header: ElfFileHeader(class: 0, data: 0, version: 0, os_abi: 0, abi_version: 0, byte_order: 0, type_value: 0, machine: 0, entry: 0), progs: [], sections: [], data: data, is_64: true, little_endian: true)
    when parsed is {
        Result.ok(value: f) => { file = f }
        Result.error(problem: e) => { testing.fail("elf parse failed: " + e.message) }
    }
    testing.equal(file.file_header.class, 2)
    testing.equal(file.file_header.machine, 62)
    testing.equal(file.file_header.type_value, 2)
    testing.equal(file.file_header.entry, 0x401000)
    testing.equal(file.file_header.data, 1)
    testing.equal(file.sections.length(), 8)
    testing.equal(file.sections[1].raw_name, ".text")
    testing.equal(file.sections[2].section_header.type_value, 2)
    testing.equal(file.sections[2].section_header.link, 3)
    testing.equal(file.sections[2].section_header.size, 72)
    testing.equal(file.sections[7].raw_name, ".shstrtab")
    testing.equal(file.sections[7].section_header.offset, 0x108)

    testing.equal(file.progs.length(), 1)
    testing.equal(file.progs[0].prog_header.type_value, 1)
    testing.equal(file.progs[0].prog_header.flags, 5)
    testing.equal(file.progs[0].prog_header.vaddr, 0x400000)
    testing.equal(bytes.length(elf.prog_data(file.progs[0])), 4)
    testing.equal(elf.prog_type_string(file.progs[0].prog_header.type_value), "PT_LOAD")
    testing.equal(elf.prog_flag_string(5), "PF_R+PF_X")

    let text_result = elf.file_section(file, ".text")
    when text_result is {
        Result.ok(value: section) => {
            let section_data = elf.section_data(section)
            when section_data is {
                Result.ok(value: raw) => {
                    testing.equal(bytes.length(raw), 4)
                    testing.equal(_runtime_bytes_get(raw, 0), 222)
                    testing.equal(_runtime_bytes_get(raw, 3), 239)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let missing = elf.file_section(file, ".missing")
    testing.is_true(errors.is_kind(missing, ErrorKind.not_found))

    let symbols_result = elf.file_symbols(file)
    when symbols_result is {
        Result.ok(value: symbols) => {
            testing.equal(symbols.length(), 2)
            testing.equal(symbols[0].name, "foo")
            testing.equal(symbols[0].value, 0x1000)
            testing.equal(symbols[0].size, 16)
            testing.equal(symbols[0].section, 1)
            testing.equal(elf.st_bind(symbols[0].info), 1)
            testing.equal(elf.st_type(symbols[0].info), 2)
            testing.equal(symbols[1].name, "bar")
            testing.equal(symbols[1].value, 0x2000)
            testing.equal(elf.st_bind(symbols[1].info), 0)
            testing.equal(elf.st_type(symbols[1].info), 1)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let dyn_result = elf.file_dynamic_symbols(file)
    when dyn_result is {
        Result.ok(value: symbols) => {
            testing.equal(symbols.length(), 1)
            testing.equal(symbols[0].name, "puts")
            testing.equal(symbols[0].section, 0)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let imported = elf.file_imported_symbols(file)
    when imported is {
        Result.ok(value: symbols) => {
            testing.equal(symbols.length(), 1)
            testing.equal(symbols[0].name, "puts")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let libraries = elf.file_imported_libraries(file)
    when libraries is {
        Result.ok(value: names) => {
            testing.equal(names.length(), 1)
            testing.equal(names[0], "libc.so.6")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    testing.equal(elf.st_info(1, 2), 18)
    testing.equal(elf.st_visibility(3), 3)
    testing.equal(elf.r_sym32(elf.r_info32(12345, 7)), 12345)
    testing.equal(elf.r_type32(elf.r_info32(12345, 7)), 7)
    testing.equal(elf.r_info32(elf.r_sym32(0x12345678), elf.r_type32(0x12345678)), 0x12345678)
    testing.equal(elf.r_type64(elf.r_info64(99, 1)), 1)
    testing.equal(elf.class_string(2), "ELFCLASS64")
    testing.equal(elf.data_string(1), "ELFDATA2LSB")
    testing.equal(elf.machine_string(62), "EM_X86_64")
    testing.equal(elf.type_string(2), "ET_EXEC")
    testing.equal(elf.section_type_string(2), "SHT_SYMTAB")
    testing.equal(elf.section_type_string(11), "SHT_DYNSYM")
    testing.equal(elf.sym_bind_string(1), "STB_GLOBAL")
    testing.equal(elf.sym_type_string(2), "STT_FUNC")
    testing.equal(elf.sym_vis_string(2), "STV_HIDDEN")
    testing.equal(elf.dyn_tag_string(1), "DT_NEEDED")
    testing.equal(elf.dyn_flag_string(12), "DF_TEXTREL+DF_BIND_NOW")

    let bad = bytes.new()
    bytes.append_string(bad, "not an elf file at all")
    testing.is_true(errors.is_kind(elf.new_file(bad), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(elf.open("definitely-missing-elf-file"), ErrorKind.not_found))
    let short = bytes.new()
    bytes.append(short, 127)
    bytes.append(short, 69)
    bytes.append(short, 76)
    bytes.append(short, 70)
    testing.is_true(errors.is_kind(elf.new_file(short), ErrorKind.invalid_data))
    write_string("debug_elf_test ok\n")
}
