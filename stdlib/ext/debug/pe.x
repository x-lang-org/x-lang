// X standard library: Go-compatible debug/pe interface in module pe
module pe

import bytes
import dwarf
import errors
import filesystem

record PeFormatError {
    offset: integer,
    message: string,
}

// PE/COFF reader: DOS/PE headers, optional headers, sections, COFF symbols,
// string table and import directory parsing.

record PeFileHeader {
    machine: integer,
    number_of_sections: integer,
    time_date_stamp: integer,
    pointer_to_symbol_table: integer,
    number_of_symbols: integer,
    size_of_optional_header: integer,
    characteristics: integer,
}

record PeDataDirectory {
    virtual_address: integer,
    size: integer,
}

record PeOptionalHeader32 {
    magic: integer,
    major_linker_version: integer,
    minor_linker_version: integer,
    size_of_code: integer,
    size_of_initialized_data: integer,
    size_of_uninitialized_data: integer,
    address_of_entry_point: integer,
    base_of_code: integer,
    base_of_data: integer,
    image_base: integer,
    section_alignment: integer,
    file_alignment: integer,
    major_operating_system_version: integer,
    minor_operating_system_version: integer,
    major_image_version: integer,
    minor_image_version: integer,
    major_subsystem_version: integer,
    minor_subsystem_version: integer,
    win32_version_value: integer,
    size_of_image: integer,
    size_of_headers: integer,
    check_sum: integer,
    subsystem: integer,
    dll_characteristics: integer,
    size_of_stack_reserve: integer,
    size_of_stack_commit: integer,
    size_of_heap_reserve: integer,
    size_of_heap_commit: integer,
    loader_flags: integer,
    number_of_rva_and_sizes: integer,
    data_directory: [PeDataDirectory],
}

record PeOptionalHeader64 {
    magic: integer,
    major_linker_version: integer,
    minor_linker_version: integer,
    size_of_code: integer,
    size_of_initialized_data: integer,
    size_of_uninitialized_data: integer,
    address_of_entry_point: integer,
    base_of_code: integer,
    image_base: integer,
    section_alignment: integer,
    file_alignment: integer,
    major_operating_system_version: integer,
    minor_operating_system_version: integer,
    major_image_version: integer,
    minor_image_version: integer,
    major_subsystem_version: integer,
    minor_subsystem_version: integer,
    win32_version_value: integer,
    size_of_image: integer,
    size_of_headers: integer,
    check_sum: integer,
    subsystem: integer,
    dll_characteristics: integer,
    size_of_stack_reserve: integer,
    size_of_stack_commit: integer,
    size_of_heap_reserve: integer,
    size_of_heap_commit: integer,
    loader_flags: integer,
    number_of_rva_and_sizes: integer,
    data_directory: [PeDataDirectory],
}

record PeSectionHeader32 {
    name: string,
    virtual_size: integer,
    virtual_address: integer,
    size_of_raw_data: integer,
    pointer_to_raw_data: integer,
    pointer_to_relocations: integer,
    pointer_to_line_numbers: integer,
    number_of_relocations: integer,
    number_of_line_numbers: integer,
    characteristics: integer,
}

record PeSectionHeader {
    name: string,
    virtual_size: integer,
    virtual_address: integer,
    size: integer,
    offset: integer,
    pointer_to_relocations: integer,
    pointer_to_line_numbers: integer,
    number_of_relocations: integer,
    number_of_line_numbers: integer,
    characteristics: integer,
}

record PeReloc {
    virtual_address: integer,
    symbol_table_index: integer,
    type_value: integer,
}

record PeSection {
    section_header: PeSectionHeader,
    reader_at: Bytes,
    relocs: [PeReloc],
}

record PeSymbol {
    name: string,
    value: integer,
    section_number: integer,
    type_value: integer,
    storage_class: integer,
}

record PeCOFFSymbol {
    name: string,
    value: integer,
    section_number: integer,
    type_value: integer,
    storage_class: integer,
    number_of_aux_symbols: integer,
}

record PeCOFFSymbolAuxFormat5 {
    selection: integer,
    checksum: integer,
    number_of_aux_symbols: integer,
    num_line_numbers: integer,
    num_relocs: integer,
    sec_num: integer,
    size: integer,
}

record PeImportDirectory {
    original_first_thunk: integer,
    time_date_stamp: integer,
    forwarder_chain: integer,
    name: integer,
    first_thunk: integer,
}

record PeStringTable {
    base: integer,
    size: integer,
    data: Bytes,
}

record PeBaseReloc {
    page_rva: integer,
    type_value: integer,
    offset: integer,
    rva: integer,
}

record PeImportSymbol {
    library: string,
    name: string,
    ordinal: integer,
    by_ordinal: boolean,
    thunk_rva: integer,
}

record PeFile {
    file_header: PeFileHeader,
    optional_header32: Option<PeOptionalHeader32>,
    optional_header64: Option<PeOptionalHeader64>,
    sections: [PeSection],
    symbols: [PeSymbol],
    coff_symbols: [PeCOFFSymbol],
    string_table: PeStringTable,
    data: Bytes,
    is_64: boolean,
    optional_header_raw: Bytes,
}

function pe_data_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function pe_u8(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset >= bytes.length(data) then { return 0 }
    return _runtime_bytes_get(data, offset) & 255
}

function pe_u16(data: Bytes, offset: integer) -> integer {
    return pe_u8(data, offset) | (pe_u8(data, offset + 1) << 8)
}

function pe_i16(data: Bytes, offset: integer) -> integer {
    let v = pe_u16(data, offset)
    if v >= 32768 then { return v - 65536 }
    return v
}

function pe_u32(data: Bytes, offset: integer) -> integer {
    return pe_u8(data, offset) | (pe_u8(data, offset + 1) << 8) | (pe_u8(data, offset + 2) << 16) | (pe_u8(data, offset + 3) << 24)
}

function pe_u64(data: Bytes, offset: integer) -> integer {
    let low = pe_u32(data, offset)
    let high = pe_u32(data, offset + 4)
    return low | (high << 32)
}

function pe_cstring(data: Bytes, offset: integer, limit: integer) -> string {
    let total = bytes.length(data)
    if offset < 0 or offset >= total then { return "" }
    let mutable end = offset
    let mutable finish = limit
    if finish <= offset or finish > total then { finish = total }
    while end < finish and pe_u8(data, end) != 0 {
        end += 1
    }
    let converted = bytes.to_string(bytes.slice(data, offset, end))
    when converted is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
    return ""
}

function pe_fixed_name(data: Bytes, offset: integer, width: integer) -> string {
    let total = bytes.length(data)
    if offset < 0 or offset >= total then { return "" }
    let mutable end = offset
    let finish = offset + width
    while end < finish and end < total and pe_u8(data, end) != 0 {
        end += 1
    }
    let converted = bytes.to_string(bytes.slice(data, offset, end))
    when converted is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
    return ""
}

function pe_parse_data_directories(data: Bytes, base: integer, count: integer, limit: integer) -> [PeDataDirectory] {
    let mutable out: [PeDataDirectory] = []
    let mutable i = 0
    while i < count and base + (i + 1) * 8 <= limit {
        out.push(PeDataDirectory(
            virtual_address: pe_u32(data, base + i * 8),
            size: pe_u32(data, base + i * 8 + 4)))
        i += 1
    }
    return out
}

function pe_parse_optional32(data: Bytes, base: integer, size: integer) -> PeOptionalHeader32 {
    let limit = base + size
    let dir_count = pe_u32(data, base + 92)
    return PeOptionalHeader32(
        magic: pe_u16(data, base),
        major_linker_version: pe_u8(data, base + 2),
        minor_linker_version: pe_u8(data, base + 3),
        size_of_code: pe_u32(data, base + 4),
        size_of_initialized_data: pe_u32(data, base + 8),
        size_of_uninitialized_data: pe_u32(data, base + 12),
        address_of_entry_point: pe_u32(data, base + 16),
        base_of_code: pe_u32(data, base + 20),
        base_of_data: pe_u32(data, base + 24),
        image_base: pe_u32(data, base + 28),
        section_alignment: pe_u32(data, base + 32),
        file_alignment: pe_u32(data, base + 36),
        major_operating_system_version: pe_u16(data, base + 40),
        minor_operating_system_version: pe_u16(data, base + 42),
        major_image_version: pe_u16(data, base + 44),
        minor_image_version: pe_u16(data, base + 46),
        major_subsystem_version: pe_u16(data, base + 48),
        minor_subsystem_version: pe_u16(data, base + 50),
        win32_version_value: pe_u32(data, base + 52),
        size_of_image: pe_u32(data, base + 56),
        size_of_headers: pe_u32(data, base + 60),
        check_sum: pe_u32(data, base + 64),
        subsystem: pe_u16(data, base + 68),
        dll_characteristics: pe_u16(data, base + 70),
        size_of_stack_reserve: pe_u32(data, base + 72),
        size_of_stack_commit: pe_u32(data, base + 76),
        size_of_heap_reserve: pe_u32(data, base + 80),
        size_of_heap_commit: pe_u32(data, base + 84),
        loader_flags: pe_u32(data, base + 88),
        number_of_rva_and_sizes: dir_count,
        data_directory: pe_parse_data_directories(data, base + 96, dir_count, limit))
}

function pe_parse_optional64(data: Bytes, base: integer, size: integer) -> PeOptionalHeader64 {
    let limit = base + size
    let dir_count = pe_u32(data, base + 108)
    return PeOptionalHeader64(
        magic: pe_u16(data, base),
        major_linker_version: pe_u8(data, base + 2),
        minor_linker_version: pe_u8(data, base + 3),
        size_of_code: pe_u32(data, base + 4),
        size_of_initialized_data: pe_u32(data, base + 8),
        size_of_uninitialized_data: pe_u32(data, base + 12),
        address_of_entry_point: pe_u32(data, base + 16),
        base_of_code: pe_u32(data, base + 20),
        image_base: pe_u64(data, base + 24),
        section_alignment: pe_u32(data, base + 32),
        file_alignment: pe_u32(data, base + 36),
        major_operating_system_version: pe_u16(data, base + 40),
        minor_operating_system_version: pe_u16(data, base + 42),
        major_image_version: pe_u16(data, base + 44),
        minor_image_version: pe_u16(data, base + 46),
        major_subsystem_version: pe_u16(data, base + 48),
        minor_subsystem_version: pe_u16(data, base + 50),
        win32_version_value: pe_u32(data, base + 52),
        size_of_image: pe_u32(data, base + 56),
        size_of_headers: pe_u32(data, base + 60),
        check_sum: pe_u32(data, base + 64),
        subsystem: pe_u16(data, base + 68),
        dll_characteristics: pe_u16(data, base + 70),
        size_of_stack_reserve: pe_u64(data, base + 72),
        size_of_stack_commit: pe_u64(data, base + 80),
        size_of_heap_reserve: pe_u64(data, base + 88),
        size_of_heap_commit: pe_u64(data, base + 96),
        loader_flags: pe_u32(data, base + 104),
        number_of_rva_and_sizes: dir_count,
        data_directory: pe_parse_data_directories(data, base + 112, dir_count, limit))
}

function pe_parse_section_header(data: Bytes, offset: integer) -> PeSectionHeader {
    return PeSectionHeader(
        name: pe_fixed_name(data, offset, 8),
        virtual_size: pe_u32(data, offset + 8),
        virtual_address: pe_u32(data, offset + 12),
        size: pe_u32(data, offset + 16),
        offset: pe_u32(data, offset + 20),
        pointer_to_relocations: pe_u32(data, offset + 24),
        pointer_to_line_numbers: pe_u32(data, offset + 28),
        number_of_relocations: pe_u16(data, offset + 32),
        number_of_line_numbers: pe_u16(data, offset + 34),
        characteristics: pe_u32(data, offset + 36))
}

function pe_read_relocs(data: Bytes, offset: integer, count: integer) -> [PeReloc] {
    let mutable out: [PeReloc] = []
    if offset <= 0 or count <= 0 or offset + count * 10 > bytes.length(data) then { return out }
    let mutable i = 0
    while i < count {
        let off = offset + i * 10
        out.push(PeReloc(
            virtual_address: pe_u32(data, off),
            symbol_table_index: pe_u32(data, off + 4),
            type_value: pe_u16(data, off + 8)))
        i += 1
    }
    return out
}

function pe_string_table_name(data: Bytes, table_base: integer, table_size: integer, name_offset: integer) -> string {
    if name_offset <= 0 or name_offset >= table_size then { return "" }
    return pe_cstring(data, table_base + name_offset, table_base + table_size)
}

function pe_new_file(data: Bytes) -> Result<PeFile, Error> {
    if bytes.length(data) < 64 then {
        return Result.error(problem: pe_data_error("pe: file too short"))
    }
    if pe_u8(data, 0) != 77 or pe_u8(data, 1) != 90 then {
        return Result.error(problem: pe_data_error("pe: missing MZ signature"))
    }
    let pe_offset = pe_u32(data, 60)
    if pe_offset < 0 or pe_offset + 24 > bytes.length(data) then {
        return Result.error(problem: pe_data_error("pe: invalid PE header offset"))
    }
    if pe_u8(data, pe_offset) != 80 or pe_u8(data, pe_offset + 1) != 69 or pe_u8(data, pe_offset + 2) != 0 or pe_u8(data, pe_offset + 3) != 0 then {
        return Result.error(problem: pe_data_error("pe: missing PE signature"))
    }
    let coff = pe_offset + 4
    let file_header = PeFileHeader(
        machine: pe_u16(data, coff),
        number_of_sections: pe_u16(data, coff + 2),
        time_date_stamp: pe_u32(data, coff + 4),
        pointer_to_symbol_table: pe_u32(data, coff + 8),
        number_of_symbols: pe_u32(data, coff + 12),
        size_of_optional_header: pe_u16(data, coff + 16),
        characteristics: pe_u16(data, coff + 18))
    let opt_base = coff + 20
    let opt_size = file_header.size_of_optional_header
    if opt_base + opt_size > bytes.length(data) then {
        return Result.error(problem: pe_data_error("pe: optional header out of range"))
    }
    let optional_raw = bytes.slice(data, opt_base, opt_base + opt_size)
    let mutable opt32: Option<PeOptionalHeader32> = Option.none
    let mutable opt64: Option<PeOptionalHeader64> = Option.none
    let mutable is64 = false
    if opt_size >= 2 then {
        let magic = pe_u16(data, opt_base)
        if magic == 0x10b then {
            if opt_size < 96 then {
                return Result.error(problem: pe_data_error("pe: truncated 32-bit optional header"))
            }
            opt32 = Option.some(value: pe_parse_optional32(data, opt_base, opt_size))
        } else if magic == 0x20b then {
            if opt_size < 112 then {
                return Result.error(problem: pe_data_error("pe: truncated 64-bit optional header"))
            }
            opt64 = Option.some(value: pe_parse_optional64(data, opt_base, opt_size))
            is64 = true
        } else {
            return Result.error(problem: pe_data_error("pe: unknown optional header magic"))
        }
    }
    let section_base = opt_base + opt_size
    if file_header.number_of_sections < 0 or section_base + file_header.number_of_sections * 40 > bytes.length(data) then {
        return Result.error(problem: pe_data_error("pe: section table out of range"))
    }
    let mutable sections: [PeSection] = []
    let mutable s = 0
    while s < file_header.number_of_sections {
        let sh = pe_parse_section_header(data, section_base + s * 40)
        let relocs = pe_read_relocs(data, sh.pointer_to_relocations, sh.number_of_relocations)
        sections.push(PeSection(section_header: sh, reader_at: data, relocs: relocs))
        s += 1
    }
    let sym_base = file_header.pointer_to_symbol_table
    if sym_base < 0 or file_header.number_of_symbols < 0 then {
        return Result.error(problem: pe_data_error("pe: invalid COFF symbol table location"))
    }
    if sym_base > 0 and file_header.number_of_symbols > 0 and sym_base + file_header.number_of_symbols * 18 > bytes.length(data) then {
        return Result.error(problem: pe_data_error("pe: COFF symbol table out of range"))
    }
    let mutable string_base = sym_base + file_header.number_of_symbols * 18
    let mutable string_size = 0
    if sym_base > 0 and string_base + 4 <= bytes.length(data) then {
        string_size = pe_u32(data, string_base)
        if string_size < 4 or string_base + string_size > bytes.length(data) then {
            string_size = bytes.length(data) - string_base
        }
    }
    let string_data_base = string_base + 4
    let mutable string_data_size = string_size - 4
    if string_data_size < 0 then { string_data_size = 0 }
    let string_table = PeStringTable(base: string_data_base, size: string_data_size, data: data)
    let mutable symbols: [PeSymbol] = []
    let mutable coff_symbols: [PeCOFFSymbol] = []
    let mutable i = 0
    let mutable limit = file_header.number_of_symbols
    while i < limit and sym_base > 0 and sym_base + (i + 1) * 18 <= bytes.length(data) {
        let off = sym_base + i * 18
        let mutable name = pe_fixed_name(data, off, 8)
        let zero_name = pe_u32(data, off)
        if zero_name == 0 then {
            let name_offset = pe_u32(data, off + 4)
            if string_size > 0 then {
                name = pe_string_table_name(data, string_data_base, string_data_size, name_offset)
            }
        }
        let value = pe_u32(data, off + 8)
        let section_number = pe_i16(data, off + 12)
        let type_value = pe_u16(data, off + 14)
        let storage_class = pe_u8(data, off + 16)
        let aux_count = pe_u8(data, off + 17)
        symbols.push(PeSymbol(name: name, value: value, section_number: section_number, type_value: type_value, storage_class: storage_class))
        coff_symbols.push(PeCOFFSymbol(
            name: name, value: value, section_number: section_number,
            type_value: type_value, storage_class: storage_class,
            number_of_aux_symbols: aux_count))
        i += 1 + aux_count
    }
    return Result.ok(value: PeFile(
        file_header: file_header, optional_header32: opt32, optional_header64: opt64,
        sections: sections, symbols: symbols, coff_symbols: coff_symbols,
        string_table: string_table, data: data, is_64: is64,
        optional_header_raw: optional_raw))
}

function pe_open(path: string) -> Result<PeFile, Error> {
    let loaded = filesystem.read_bytes(path)
    when loaded is {
        Result.ok(value: data) => { return pe_new_file(data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: pe_data_error("pe.open: failed to read file"))
}

function pe_section_data(section: PeSection) -> Result<Bytes, Error> {
    let sh = section.section_header
    let total = bytes.length(section.reader_at)
    if sh.offset < 0 or sh.size < 0 or sh.offset + sh.size > total then {
        return Result.error(problem: pe_data_error("pe: section data out of range"))
    }
    return Result.ok(value: bytes.slice(section.reader_at, sh.offset, sh.offset + sh.size))
}

function pe_file_section(file: PeFile, name: string) -> Option<PeSection> {
    let mutable i = 0
    while i < file.sections.length() {
        if file.sections[i].section_header.name == name then {
            return Option.some(value: file.sections[i])
        }
        i += 1
    }
    return Option.none
}

function pe_string_table_string(file: PeFile, offset: integer) -> Option<string> {
    let table = file.string_table
    if offset <= 0 or offset >= table.size then { return Option.none }
    let text = pe_cstring(file.data, table.base + offset, table.base + table.size)
    return Option.some(value: text)
}

function pe_rva_to_offset(file: PeFile, rva: integer) -> integer {
    let mutable i = 0
    while i < file.sections.length() {
        let sh = file.sections[i].section_header
        let mutable span = sh.virtual_size
        if sh.size > span then { span = sh.size }
        if rva >= sh.virtual_address and rva < sh.virtual_address + span then {
            return sh.offset + (rva - sh.virtual_address)
        }
        i += 1
    }
    return -1
}

function pe_directories(file: PeFile) -> [PeDataDirectory] {
    when file.optional_header64 is {
        Option.some(value: opt) => { return opt.data_directory }
        Option.none => { }
    }
    when file.optional_header32 is {
        Option.some(value: opt) => { return opt.data_directory }
        Option.none => { }
    }
    let empty: [PeDataDirectory] = []
    return empty
}

function pe_import_descriptors(file: PeFile) -> [PeImportDirectory] {
    let mutable out: [PeImportDirectory] = []
    let dirs = pe_directories(file)
    if dirs.length() <= 1 then { return out }
    let import_rva = dirs[1].virtual_address
    if import_rva == 0 then { return out }
    let base = pe_rva_to_offset(file, import_rva)
    if base < 0 then { return out }
    let mutable i = 0
    let mutable running = true
    while running and base + (i + 1) * 20 <= bytes.length(file.data) {
        let off = base + i * 20
        let desc = PeImportDirectory(
            original_first_thunk: pe_u32(file.data, off),
            time_date_stamp: pe_u32(file.data, off + 4),
            forwarder_chain: pe_u32(file.data, off + 8),
            name: pe_u32(file.data, off + 12),
            first_thunk: pe_u32(file.data, off + 16))
        if desc.original_first_thunk == 0 and desc.time_date_stamp == 0 and desc.forwarder_chain == 0 and desc.name == 0 and desc.first_thunk == 0 then {
            running = false
        } else {
            out.push(desc)
            i += 1
        }
    }
    return out
}

function pe_imported_libraries(file: PeFile) -> Result<[string], Error> {
    let mutable out: [string] = []
    let descriptors = pe_import_descriptors(file)
    let mutable i = 0
    while i < descriptors.length() {
        let name_off = pe_rva_to_offset(file, descriptors[i].name)
        if name_off >= 0 then {
            out.push(pe_cstring(file.data, name_off, bytes.length(file.data)))
        } else {
            out.push("")
        }
        i += 1
    }
    return Result.ok(value: out)
}

function pe_imported_symbols(file: PeFile) -> Result<[string], Error> {
    let mutable out: [string] = []
    let descriptors = pe_import_descriptors(file)
    let mutable i = 0
    while i < descriptors.length() {
        let desc = descriptors[i]
        let library_off = pe_rva_to_offset(file, desc.name)
        let mutable library = ""
        if library_off >= 0 then {
            library = pe_cstring(file.data, library_off, bytes.length(file.data))
        }
        let mutable thunk_rva = desc.original_first_thunk
        if thunk_rva == 0 then { thunk_rva = desc.first_thunk }
        let thunk_off = pe_rva_to_offset(file, thunk_rva)
        let entry_size = 4
        let mutable esize = 4
        if file.is_64 then { esize = 8 }
        if thunk_off >= 0 then {
            let mutable t = 0
            let mutable running = true
            while running and thunk_off + (t + 1) * esize <= bytes.length(file.data) {
                let toff = thunk_off + t * esize
                let mutable value = 0
                if file.is_64 then { value = pe_u64(file.data, toff) } else { value = pe_u32(file.data, toff) }
                if value == 0 then {
                    running = false
                } else {
                    let ordinal_bit = 2147483648
                    let mutable high_bit = 0
                    if esize == 4 then { high_bit = value & ordinal_bit } else { high_bit = value >> 63 }
                    if high_bit != 0 then {
                        out.push("#" + string(value & 65535) + ":" + library)
                    } else {
                        let name_off = pe_rva_to_offset(file, value)
                        if name_off >= 0 and name_off + 2 < bytes.length(file.data) then {
                            let symbol = pe_cstring(file.data, name_off + 2, bytes.length(file.data))
                            out.push(symbol + ":" + library)
                        }
                    }
                    t += 1
                }
            }
        }
        i += 1
    }
    return Result.ok(value: out)
}

function pe_close(file: PeFile) -> unit { // in-memory parse: no cached OS handle to release
    return
}

function pe_format_error_string(err: PeFormatError) -> string {
    return err.message + " in record at byte " + string(err.offset)
}

function pe_coff_symbol_full_name(symbol: PeCOFFSymbol) -> string {
    return symbol.name
}

function pe_file_optional_header(file: PeFile) -> any {
    when file.optional_header64 is {
        Option.some(value: opt) => { return opt }
        Option.none => { }
    }
    when file.optional_header32 is {
        Option.some(value: opt) => { return opt }
        Option.none => { }
    }
    return Option.none
}

function pe_file_coff_symbol_read_section_def_aux(file: PeFile, index: integer) -> Result<PeCOFFSymbolAuxFormat5, Error> {
    if index < 0 or index >= file.coff_symbols.length() then {
        return Result.error(problem: pe_data_error("pe: invalid symbol index"))
    }
    let symbol = file.coff_symbols[index]
    if symbol.storage_class != 3 then {
        return Result.error(problem: pe_data_error("pe: incorrect symbol storage class"))
    }
    if symbol.number_of_aux_symbols == 0 then {
        return Result.error(problem: pe_data_error("pe: aux symbol unavailable"))
    }
    let mutable raw_index = 0
    let mutable i = 0
    while i < index {
        raw_index += 1 + file.coff_symbols[i].number_of_aux_symbols
        i += 1
    }
    let aux_offset = file.file_header.pointer_to_symbol_table + (raw_index + 1) * 18
    if aux_offset < 0 or aux_offset + 18 > bytes.length(file.data) then {
        return Result.error(problem: pe_data_error("pe: aux symbol out of range"))
    }
    return Result.ok(value: PeCOFFSymbolAuxFormat5(
        size: pe_u32(file.data, aux_offset),
        num_relocs: pe_u16(file.data, aux_offset + 4),
        num_line_numbers: pe_u16(file.data, aux_offset + 6),
        checksum: pe_u32(file.data, aux_offset + 8),
        sec_num: pe_u16(file.data, aux_offset + 12),
        selection: pe_u8(file.data, aux_offset + 14),
        number_of_aux_symbols: symbol.number_of_aux_symbols))
}

function pe_section_open(section: PeSection) -> Result<Bytes, Error> {
    return pe_section_data(section)
}

function pe_section_read_at(section: PeSection, offset: integer, count: integer) -> Result<Bytes, Error> {
    let sh = section.section_header
    if offset < 0 or count < 0 or offset + count > sh.size then {
        return Result.error(problem: pe_data_error("pe: section read out of range"))
    }
    let start = sh.offset + offset
    if start < 0 or start + count > bytes.length(section.reader_at) then {
        return Result.error(problem: pe_data_error("pe: section read out of file bounds"))
    }
    return Result.ok(value: bytes.slice(section.reader_at, start, start + count))
}

function pe_string_table_string_of(table: PeStringTable, offset: integer) -> Result<string, Error> {
    if offset <= 0 or offset >= table.size then {
        return Result.error(problem: pe_data_error("pe: string table offset out of range"))
    }
    return Result.ok(value: pe_cstring(table.data, table.base + offset, table.base + table.size))
}

function pe_section_full_name(file: PeFile, section: PeSection) -> string {
    let name = section.section_header.name
    if name.length() > 1 and name[0] == '/' then {
        let mutable offset = 0
        let mutable i = 1
        let mutable ok = true
        while i < name.length() {
            let ch = name[i]
            let code = ch as integer
            if code < 48 or code > 57 then {
                ok = false
            } else {
                offset = offset * 10 + (code - 48)
            }
            i += 1
        }
        if ok then {
            let table = file.string_table
            if offset > 0 and offset < table.size then {
                return pe_cstring(table.data, table.base + offset, table.base + table.size)
            }
        }
    }
    return name
}

function pe_file_dwarf(file: PeFile) -> Result<DwarfData, Error> {
    let mutable abbrev = bytes.new()
    let mutable aranges = bytes.new()
    let mutable frame = bytes.new()
    let mutable info = bytes.new()
    let mutable line = bytes.new()
    let mutable pubnames = bytes.new()
    let mutable ranges = bytes.new()
    let mutable str = bytes.new()
    let mutable line_str = bytes.new()
    let mutable i = 0
    while i < file.sections.length() {
        let section = file.sections[i]
        let name = pe_section_full_name(file, section)
        if name == ".debug_abbrev" or name == ".debug_aranges" or name == ".debug_frame" or name == ".debug_info" or name == ".debug_line" or name == ".debug_pubnames" or name == ".debug_ranges" or name == ".debug_str" or name == ".debug_line_str" then {
            when pe_section_data(section) is {
                Result.ok(value: data) => {
                    if name == ".debug_abbrev" then { abbrev = data }
                    else if name == ".debug_aranges" then { aranges = data }
                    else if name == ".debug_frame" then { frame = data }
                    else if name == ".debug_info" then { info = data }
                    else if name == ".debug_line" then { line = data }
                    else if name == ".debug_pubnames" then { pubnames = data }
                    else if name == ".debug_ranges" then { ranges = data }
                    else if name == ".debug_str" then { str = data }
                    else if name == ".debug_line_str" then { line_str = data }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        i += 1
    }
    if bytes.length(info) == 0 then {
        return Result.error(problem: pe_data_error("pe: no .debug_info section"))
    }
    when dwarf.new(abbrev, aranges, frame, info, line, pubnames, ranges, str) is {
        Result.ok(value: data) => {
            if bytes.length(line_str) > 0 then {
                let added = dwarf.data_add_section(data, ".debug_line_str", line_str)
                when added is {
                    Result.ok(value: _) => { }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            return Result.ok(value: data)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function pe_file_base_relocations(file: PeFile) -> Result<[PeBaseReloc], Error> {
    let mutable out: [PeBaseReloc] = []
    let dirs = pe_directories(file)
    if dirs.length() <= 5 then { return Result.ok(value: out) }
    let dir = dirs[5]
    if dir.virtual_address == 0 or dir.size == 0 then { return Result.ok(value: out) }
    if dir.size < 0 then {
        return Result.error(problem: pe_data_error("pe: invalid base relocation directory size"))
    }
    let base = pe_rva_to_offset(file, dir.virtual_address)
    if base < 0 then {
        return Result.error(problem: pe_data_error("pe: base relocation directory RVA unmapped"))
    }
    let total = bytes.length(file.data)
    if base + dir.size > total then {
        return Result.error(problem: pe_data_error("pe: base relocation directory out of range"))
    }
    let dir_end = base + dir.size
    let mutable pos = base
    while pos < dir_end {
        if pos + 8 > dir_end then {
            return Result.error(problem: pe_data_error("pe: truncated base relocation block header"))
        }
        let page_rva = pe_u32(file.data, pos)
        let block_size = pe_u32(file.data, pos + 4)
        if block_size < 8 or block_size % 4 != 0 then {
            return Result.error(problem: pe_data_error("pe: invalid base relocation block size"))
        }
        if pos + block_size > dir_end then {
            return Result.error(problem: pe_data_error("pe: base relocation block out of range"))
        }
        let entry_count = (block_size - 8) / 2
        let mutable j = 0
        while j < entry_count {
            let raw = pe_u16(file.data, pos + 8 + j * 2)
            let rtype = (raw >> 12) & 15
            let offset = raw & 4095
            if rtype != 0 then {
                out.push(PeBaseReloc(
                    page_rva: page_rva, type_value: rtype, offset: offset,
                    rva: page_rva + offset))
            }
            j += 1
        }
        pos += block_size
    }
    return Result.ok(value: out)
}

function pe_file_import_records(file: PeFile) -> Result<[PeImportSymbol], Error> {
    let mutable out: [PeImportSymbol] = []
    let dirs = pe_directories(file)
    if dirs.length() <= 1 then { return Result.ok(value: out) }
    let dir = dirs[1]
    if dir.virtual_address == 0 or dir.size == 0 then { return Result.ok(value: out) }
    if dir.size < 0 then {
        return Result.error(problem: pe_data_error("pe: invalid import directory size"))
    }
    let base = pe_rva_to_offset(file, dir.virtual_address)
    if base < 0 then {
        return Result.error(problem: pe_data_error("pe: import directory RVA unmapped"))
    }
    let total = bytes.length(file.data)
    if base + dir.size > total then {
        return Result.error(problem: pe_data_error("pe: import directory out of range"))
    }
    let dir_end = base + dir.size
    let mutable pos = base
    let mutable terminated = false
    while pos + 20 <= dir_end and not terminated {
        let original_first_thunk = pe_u32(file.data, pos)
        let time_date_stamp = pe_u32(file.data, pos + 4)
        let forwarder_chain = pe_u32(file.data, pos + 8)
        let name_rva = pe_u32(file.data, pos + 12)
        let first_thunk = pe_u32(file.data, pos + 16)
        pos += 20
        if original_first_thunk == 0 and time_date_stamp == 0 and forwarder_chain == 0 and name_rva == 0 and first_thunk == 0 then {
            terminated = true
        } else {
            let name_off = pe_rva_to_offset(file, name_rva)
            if name_off < 0 or name_off >= total then {
                return Result.error(problem: pe_data_error("pe: import library name out of range"))
            }
            let library = pe_cstring(file.data, name_off, total)
            let mutable thunk_rva = original_first_thunk
            if thunk_rva == 0 then { thunk_rva = first_thunk }
            if thunk_rva == 0 then {
                return Result.error(problem: pe_data_error("pe: import descriptor has no thunk table"))
            }
            let thunk_off = pe_rva_to_offset(file, thunk_rva)
            if thunk_off < 0 then {
                return Result.error(problem: pe_data_error("pe: import thunk table RVA unmapped"))
            }
            let esize = 8
            let mutable actual_size = 4
            if file.is_64 then { actual_size = 8 }
            let mutable t = 0
            let mutable running = true
            while running {
                let toff = thunk_off + t * actual_size
                if toff + actual_size > total then {
                    return Result.error(problem: pe_data_error("pe: import thunk table is not terminated"))
                }
                let mutable raw = 0
                if file.is_64 then { raw = pe_u64(file.data, toff) } else { raw = pe_u32(file.data, toff) }
                if raw == 0 then {
                    running = false
                } else {
                    let mutable high_bit = 0
                    if actual_size == 4 then { high_bit = raw & 0x80000000 } else { high_bit = raw >> 63 }
                    if high_bit != 0 then {
                        let ordinal = raw & 65535
                        out.push(PeImportSymbol(
                            library: library, name: "#" + string(ordinal),
                            ordinal: ordinal, by_ordinal: true,
                            thunk_rva: thunk_rva + t * actual_size))
                    } else {
                        let imp_off = pe_rva_to_offset(file, raw)
                        if imp_off < 0 or imp_off + 2 > total then {
                            return Result.error(problem: pe_data_error("pe: import symbol name out of range"))
                        }
                        let symbol = pe_cstring(file.data, imp_off + 2, total)
                        out.push(PeImportSymbol(
                            library: library, name: symbol, ordinal: 0,
                            by_ordinal: false, thunk_rva: thunk_rva + t * actual_size))
                    }
                    t += 1
                }
            }
        }
    }
    if not terminated then {
        return Result.error(problem: pe_data_error("pe: import descriptor table is not terminated"))
    }
    return Result.ok(value: out)
}

function pe_section_relocations_strict(section: PeSection) -> Result<[PeReloc], Error> {
    let sh = section.section_header
    if sh.number_of_relocations < 0 then {
        return Result.error(problem: pe_data_error("pe: invalid relocation count"))
    }
    if sh.number_of_relocations == 0 then {
        let empty: [PeReloc] = []
        return Result.ok(value: empty)
    }
    if sh.pointer_to_relocations <= 0 then {
        return Result.error(problem: pe_data_error("pe: missing relocation table pointer"))
    }
    if sh.pointer_to_relocations + sh.number_of_relocations * 10 > bytes.length(section.reader_at) then {
        return Result.error(problem: pe_data_error("pe: relocation table out of range"))
    }
    return Result.ok(value: pe_read_relocs(section.reader_at, sh.pointer_to_relocations, sh.number_of_relocations))
}

function pe_file_coff_symbol_aux_data(file: PeFile, index: integer) -> Result<Bytes, Error> {
    if index < 0 or index >= file.coff_symbols.length() then {
        return Result.error(problem: pe_data_error("pe: invalid symbol index"))
    }
    let symbol = file.coff_symbols[index]
    if symbol.number_of_aux_symbols <= 0 then {
        return Result.error(problem: pe_data_error("pe: aux symbol unavailable"))
    }
    let mutable raw_index = 0
    let mutable i = 0
    while i < index {
        raw_index += 1 + file.coff_symbols[i].number_of_aux_symbols
        i += 1
    }
    if raw_index + 1 + symbol.number_of_aux_symbols > file.file_header.number_of_symbols then {
        return Result.error(problem: pe_data_error("pe: aux symbol count out of range"))
    }
    let base = file.file_header.pointer_to_symbol_table + (raw_index + 1) * 18
    let length = symbol.number_of_aux_symbols * 18
    if base < 0 or base + length > bytes.length(file.data) then {
        return Result.error(problem: pe_data_error("pe: aux symbol payload out of range"))
    }
    return Result.ok(value: bytes.slice(file.data, base, base + length))
}

// ---- Go API constants (values verified against Go 1.27 debug packages) ----
constant PE_COFFSYMBOLSIZE = 18
constant PE_IMAGE_COMDAT_SELECT_ANY = 2
constant PE_IMAGE_COMDAT_SELECT_ASSOCIATIVE = 5
constant PE_IMAGE_COMDAT_SELECT_EXACT_MATCH = 4
constant PE_IMAGE_COMDAT_SELECT_LARGEST = 6
constant PE_IMAGE_COMDAT_SELECT_NODUPLICATES = 1
constant PE_IMAGE_COMDAT_SELECT_SAME_SIZE = 3
constant PE_IMAGE_DIRECTORY_ENTRY_ARCHITECTURE = 7
constant PE_IMAGE_DIRECTORY_ENTRY_BASERELOC = 5
constant PE_IMAGE_DIRECTORY_ENTRY_BOUND_IMPORT = 11
constant PE_IMAGE_DIRECTORY_ENTRY_COM_DESCRIPTOR = 14
constant PE_IMAGE_DIRECTORY_ENTRY_DEBUG = 6
constant PE_IMAGE_DIRECTORY_ENTRY_DELAY_IMPORT = 13
constant PE_IMAGE_DIRECTORY_ENTRY_EXCEPTION = 3
constant PE_IMAGE_DIRECTORY_ENTRY_EXPORT = 0
constant PE_IMAGE_DIRECTORY_ENTRY_GLOBALPTR = 8
constant PE_IMAGE_DIRECTORY_ENTRY_IAT = 12
constant PE_IMAGE_DIRECTORY_ENTRY_IMPORT = 1
constant PE_IMAGE_DIRECTORY_ENTRY_LOAD_CONFIG = 10
constant PE_IMAGE_DIRECTORY_ENTRY_RESOURCE = 2
constant PE_IMAGE_DIRECTORY_ENTRY_SECURITY = 4
constant PE_IMAGE_DIRECTORY_ENTRY_TLS = 9
constant PE_IMAGE_DLLCHARACTERISTICS_APPCONTAINER = 4096
constant PE_IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE = 64
constant PE_IMAGE_DLLCHARACTERISTICS_FORCE_INTEGRITY = 128
constant PE_IMAGE_DLLCHARACTERISTICS_GUARD_CF = 16384
constant PE_IMAGE_DLLCHARACTERISTICS_HIGH_ENTROPY_VA = 32
constant PE_IMAGE_DLLCHARACTERISTICS_NO_BIND = 2048
constant PE_IMAGE_DLLCHARACTERISTICS_NO_ISOLATION = 512
constant PE_IMAGE_DLLCHARACTERISTICS_NO_SEH = 1024
constant PE_IMAGE_DLLCHARACTERISTICS_NX_COMPAT = 256
constant PE_IMAGE_DLLCHARACTERISTICS_TERMINAL_SERVER_AWARE = 32768
constant PE_IMAGE_DLLCHARACTERISTICS_WDM_DRIVER = 8192
constant PE_IMAGE_FILE_32BIT_MACHINE = 256
constant PE_IMAGE_FILE_AGGRESIVE_WS_TRIM = 16
constant PE_IMAGE_FILE_BYTES_REVERSED_HI = 32768
constant PE_IMAGE_FILE_BYTES_REVERSED_LO = 128
constant PE_IMAGE_FILE_DEBUG_STRIPPED = 512
constant PE_IMAGE_FILE_DLL = 8192
constant PE_IMAGE_FILE_EXECUTABLE_IMAGE = 2
constant PE_IMAGE_FILE_LARGE_ADDRESS_AWARE = 32
constant PE_IMAGE_FILE_LINE_NUMS_STRIPPED = 4
constant PE_IMAGE_FILE_LOCAL_SYMS_STRIPPED = 8
constant PE_IMAGE_FILE_MACHINE_AM33 = 467
constant PE_IMAGE_FILE_MACHINE_AMD64 = 34404
constant PE_IMAGE_FILE_MACHINE_ARM = 448
constant PE_IMAGE_FILE_MACHINE_ARM64 = 43620
constant PE_IMAGE_FILE_MACHINE_ARMNT = 452
constant PE_IMAGE_FILE_MACHINE_EBC = 3772
constant PE_IMAGE_FILE_MACHINE_I386 = 332
constant PE_IMAGE_FILE_MACHINE_IA64 = 512
constant PE_IMAGE_FILE_MACHINE_LOONGARCH32 = 25138
constant PE_IMAGE_FILE_MACHINE_LOONGARCH64 = 25188
constant PE_IMAGE_FILE_MACHINE_M32R = 36929
constant PE_IMAGE_FILE_MACHINE_MIPS16 = 614
constant PE_IMAGE_FILE_MACHINE_MIPSFPU = 870
constant PE_IMAGE_FILE_MACHINE_MIPSFPU16 = 1126
constant PE_IMAGE_FILE_MACHINE_POWERPC = 496
constant PE_IMAGE_FILE_MACHINE_POWERPCFP = 497
constant PE_IMAGE_FILE_MACHINE_R4000 = 358
constant PE_IMAGE_FILE_MACHINE_RISCV128 = 20776
constant PE_IMAGE_FILE_MACHINE_RISCV32 = 20530
constant PE_IMAGE_FILE_MACHINE_RISCV64 = 20580
constant PE_IMAGE_FILE_MACHINE_SH3 = 418
constant PE_IMAGE_FILE_MACHINE_SH3DSP = 419
constant PE_IMAGE_FILE_MACHINE_SH4 = 422
constant PE_IMAGE_FILE_MACHINE_SH5 = 424
constant PE_IMAGE_FILE_MACHINE_THUMB = 450
constant PE_IMAGE_FILE_MACHINE_UNKNOWN = 0
constant PE_IMAGE_FILE_MACHINE_WCEMIPSV2 = 361
constant PE_IMAGE_FILE_NET_RUN_FROM_SWAP = 2048
constant PE_IMAGE_FILE_RELOCS_STRIPPED = 1
constant PE_IMAGE_FILE_REMOVABLE_RUN_FROM_SWAP = 1024
constant PE_IMAGE_FILE_SYSTEM = 4096
constant PE_IMAGE_FILE_UP_SYSTEM_ONLY = 16384
constant PE_IMAGE_SCN_CNT_CODE = 32
constant PE_IMAGE_SCN_CNT_INITIALIZED_DATA = 64
constant PE_IMAGE_SCN_CNT_UNINITIALIZED_DATA = 128
constant PE_IMAGE_SCN_LNK_COMDAT = 4096
constant PE_IMAGE_SCN_MEM_DISCARDABLE = 33554432
constant PE_IMAGE_SCN_MEM_EXECUTE = 536870912
constant PE_IMAGE_SCN_MEM_READ = 1073741824
constant PE_IMAGE_SCN_MEM_WRITE = 2147483648
constant PE_IMAGE_SUBSYSTEM_EFI_APPLICATION = 10
constant PE_IMAGE_SUBSYSTEM_EFI_BOOT_SERVICE_DRIVER = 11
constant PE_IMAGE_SUBSYSTEM_EFI_ROM = 13
constant PE_IMAGE_SUBSYSTEM_EFI_RUNTIME_DRIVER = 12
constant PE_IMAGE_SUBSYSTEM_NATIVE = 1
constant PE_IMAGE_SUBSYSTEM_NATIVE_WINDOWS = 8
constant PE_IMAGE_SUBSYSTEM_OS2_CUI = 5
constant PE_IMAGE_SUBSYSTEM_POSIX_CUI = 7
constant PE_IMAGE_SUBSYSTEM_UNKNOWN = 0
constant PE_IMAGE_SUBSYSTEM_WINDOWS_BOOT_APPLICATION = 16
constant PE_IMAGE_SUBSYSTEM_WINDOWS_CE_GUI = 9
constant PE_IMAGE_SUBSYSTEM_WINDOWS_CUI = 3
constant PE_IMAGE_SUBSYSTEM_WINDOWS_GUI = 2
constant PE_IMAGE_SUBSYSTEM_XBOX = 14

