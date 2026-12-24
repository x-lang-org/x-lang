import bytes
import errors
import pe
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

function build_pe() -> Bytes {
    let data = bytes.new(4096)
    pad_to(data, 0x1500)
    bytes.set(data, 0, 77)
    bytes.set(data, 1, 90)
    put_u32(data, 0x3C, 0x80)
    bytes.set(data, 0x80, 80)
    bytes.set(data, 0x81, 69)
    bytes.set(data, 0x82, 0)
    bytes.set(data, 0x83, 0)
    put_u16(data, 0x84, 34404)
    put_u16(data, 0x86, 1)
    put_u32(data, 0x88, 0)
    put_u32(data, 0x8C, 0x200)
    put_u32(data, 0x90, 2)
    put_u16(data, 0x94, 240)
    put_u16(data, 0x96, 0x22)
    let opt = 0x98
    put_u16(data, opt + 0, 0x20b)
    bytes.set(data, opt + 2, 14)
    bytes.set(data, opt + 3, 0)
    put_u32(data, opt + 4, 0x200)
    put_u32(data, opt + 8, 0x200)
    put_u32(data, opt + 12, 0)
    put_u32(data, opt + 16, 0x1000)
    put_u32(data, opt + 20, 0x1000)
    put_u64(data, opt + 24, 0x140000000)
    put_u32(data, opt + 32, 0x1000)
    put_u32(data, opt + 36, 0x200)
    put_u16(data, opt + 40, 6)
    put_u16(data, opt + 48, 6)
    put_u32(data, opt + 56, 0x2000)
    put_u32(data, opt + 60, 0x200)
    put_u16(data, opt + 68, 3)
    put_u32(data, opt + 92, 0)
    put_u32(data, opt + 104, 0)
    put_u32(data, opt + 108, 16)
    put_u32(data, opt + 112 + 8, 0x2000)
    put_u32(data, opt + 112 + 12, 40)
    let sec = 0x188
    let name = ".text"
    let mutable i = 0
    while i < 8 {
        if i < name.length() then {
            bytes.set(data, sec + i, name[i] as integer)
        } else {
            bytes.set(data, sec + i, 0)
        }
        i += 1
    }
    put_u32(data, sec + 8, 0x2000)
    put_u32(data, sec + 12, 0x1000)
    put_u32(data, sec + 16, 0x1200)
    put_u32(data, sec + 20, 0x300)
    put_u32(data, sec + 24, 0)
    put_u32(data, sec + 28, 0)
    put_u16(data, sec + 32, 0)
    put_u16(data, sec + 34, 0)
    put_u32(data, sec + 36, 0x60000020)
    bytes.set(data, 0x200, 102)
    bytes.set(data, 0x201, 117)
    bytes.set(data, 0x202, 110)
    bytes.set(data, 0x203, 99)
    bytes.set(data, 0x204, 0)
    bytes.set(data, 0x205, 0)
    bytes.set(data, 0x206, 0)
    bytes.set(data, 0x207, 0)
    put_u32(data, 0x208, 0x1000)
    put_u16(data, 0x20C, 1)
    put_u16(data, 0x20E, 0x20)
    bytes.set(data, 0x210, 2)
    bytes.set(data, 0x211, 0)
    put_u32(data, 0x212, 0)
    put_u32(data, 0x216, 1)
    put_u32(data, 0x21A, 0x1010)
    put_u16(data, 0x21E, 1)
    put_u16(data, 0x220, 0)
    bytes.set(data, 0x222, 2)
    bytes.set(data, 0x223, 0)
    put_u32(data, 0x224, 12)
    bytes.set(data, 0x228, 0)
    let hello = "hello"
    let mutable k = 0
    while k < hello.length() {
        bytes.set(data, 0x229 + k, hello[k] as integer)
        k += 1
    }
    bytes.set(data, 0x229 + hello.length(), 0)
    bytes.set(data, 0x300, 170)
    bytes.set(data, 0x301, 187)
    bytes.set(data, 0x302, 204)
    bytes.set(data, 0x303, 221)
    put_u32(data, 0x1300, 0x2100)
    put_u32(data, 0x1304, 0)
    put_u32(data, 0x1308, 0)
    put_u32(data, 0x130C, 0x2040)
    put_u32(data, 0x1310, 0x2100)
    let dll = "KERNEL32.dll"
    let mutable d = 0
    while d < dll.length() {
        bytes.set(data, 0x1340 + d, dll[d] as integer)
        d += 1
    }
    bytes.set(data, 0x1340 + dll.length(), 0)
    let sym = "ExitProcess"
    let mutable e = 0
    while e < sym.length() {
        bytes.set(data, 0x1382 + e, sym[e] as integer)
        e += 1
    }
    bytes.set(data, 0x1382 + sym.length(), 0)
    put_u64(data, 0x1400, 0x2080)
    put_u64(data, 0x1408, 0)
    return data
}

function main() {
    let data = build_pe()
    let parsed = pe.new_file(data)
    let mutable file = PeFile(file_header: PeFileHeader(machine: 0, number_of_sections: 0, time_date_stamp: 0, pointer_to_symbol_table: 0, number_of_symbols: 0, size_of_optional_header: 0, characteristics: 0), optional_header32: Option.none, optional_header64: Option.none, sections: [], symbols: [], coff_symbols: [], string_table: PeStringTable(base: 0, size: 0, data: data), data: data, is_64: true, optional_header_raw: bytes.new())
    when parsed is {
        Result.ok(value: f) => { file = f }
        Result.error(problem: e) => { testing.fail("pe parse failed: " + e.message) }
    }
    testing.equal(file.file_header.machine, 34404)
    testing.equal(file.file_header.number_of_sections, 1)
    testing.equal(file.file_header.pointer_to_symbol_table, 0x200)
    testing.equal(file.file_header.number_of_symbols, 2)
    testing.equal(file.file_header.size_of_optional_header, 240)
    testing.equal(file.is_64, true)
    when file.optional_header64 is {
        Option.some(value: opt) => {
            testing.equal(opt.magic, 0x20b)
            testing.equal(opt.address_of_entry_point, 0x1000)
            testing.equal(opt.image_base, 0x140000000)
            testing.equal(opt.section_alignment, 0x1000)
            testing.equal(opt.file_alignment, 0x200)
            testing.equal(opt.size_of_image, 0x2000)
            testing.equal(opt.subsystem, 3)
            testing.equal(opt.number_of_rva_and_sizes, 16)
            testing.equal(opt.data_directory.length(), 16)
            testing.equal(opt.data_directory[1].virtual_address, 0x2000)
            testing.equal(opt.data_directory[1].size, 40)
        }
        Option.none => { testing.fail("expected 64-bit optional header") }
    }
    testing.equal(file.sections.length(), 1)
    testing.equal(file.sections[0].section_header.name, ".text")
    testing.equal(file.sections[0].section_header.virtual_address, 0x1000)
    testing.equal(file.sections[0].section_header.virtual_size, 0x2000)
    testing.equal(file.sections[0].section_header.size, 0x1200)
    testing.equal(file.sections[0].section_header.offset, 0x300)
    let section_data = pe.section_data(file.sections[0])
    when section_data is {
        Result.ok(value: raw) => {
            testing.equal(bytes.length(raw), 0x1200)
            testing.equal(_runtime_bytes_get(raw, 0), 170)
            testing.equal(_runtime_bytes_get(raw, 3), 221)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let found = pe.file_section(file, ".text")
    when found is {
        Option.some(value: s) => { testing.equal(s.section_header.name, ".text") }
        Option.none => { testing.fail("expected .text section") }
    }
    testing.equal(file.symbols.length(), 2)
    testing.equal(file.symbols[0].name, "func")
    testing.equal(file.symbols[0].value, 0x1000)
    testing.equal(file.symbols[0].section_number, 1)
    testing.equal(file.symbols[0].type_value, 0x20)
    testing.equal(file.symbols[0].storage_class, 2)
    testing.equal(file.symbols[1].name, "hello")
    testing.equal(file.coff_symbols.length(), 2)
    testing.equal(file.coff_symbols[1].name, "hello")
    when pe.string_table_string(file, 1) is {
        Option.some(value: text) => { testing.equal(text, "hello") }
        Option.none => { testing.fail("expected string table entry") }
    }
    let libraries = pe.imported_libraries(file)
    when libraries is {
        Result.ok(value: names) => {
            testing.equal(names.length(), 1)
            testing.equal(names[0], "KERNEL32.dll")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let imports = pe.imported_symbols(file)
    when imports is {
        Result.ok(value: names) => {
            testing.equal(names.length(), 1)
            testing.equal(names[0], "ExitProcess:KERNEL32.dll")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let bad = bytes.new()
    bytes.append_string(bad, "not a pe file at all")
    testing.is_true(errors.is_kind(pe.new_file(bad), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(pe.open("missing-pe-file"), ErrorKind.not_found))
    write_string("debug_pe_test ok\n")
}
