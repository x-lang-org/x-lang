// X standard library: Go-compatible debug/elf interface in module elf
module elf

import bytes
import errors
import filesystem

alias ElfClass = integer
alias ElfCompressionType = integer
alias ElfData = integer
alias ElfDynFlag = integer
alias ElfDynFlag1 = integer
alias ElfDynTag = integer
alias ElfDynamicVersionFlag = integer
alias ElfMachine = integer
alias ElfNType = integer
alias ElfOSABI = integer
alias ElfProgFlag = integer
alias ElfProgType = integer
alias ElfR_386 = integer
alias ElfR_390 = integer
alias ElfR_AARCH64 = integer
alias ElfR_ALPHA = integer
alias ElfR_ARM = integer
alias ElfR_LARCH = integer
alias ElfR_MIPS = integer
alias ElfR_PPC = integer
alias ElfR_PPC64 = integer
alias ElfR_RISCV = integer
alias ElfR_SPARC = integer
alias ElfR_X86_64 = integer
alias ElfSectionFlag = integer
alias ElfSectionIndex = integer
alias ElfSectionType = integer
alias ElfSymBind = integer
alias ElfSymType = integer
alias ElfSymVis = integer
alias ElfType = integer
alias ElfVersion = integer
alias ElfVersionIndex = integer

// ELF (Executable and Linkable Format) reader: headers, program headers,
// sections, symbol tables, dynamic needs and relocation-info helpers.

record ElfFileHeader {
    class: integer,
    data: integer,
    version: integer,
    os_abi: integer,
    abi_version: integer,
    byte_order: integer,
    type_value: integer,
    machine: integer,
    entry: integer,
}

record ElfProgHeader {
    type_value: integer,
    flags: integer,
    off: integer,
    vaddr: integer,
    paddr: integer,
    filesz: integer,
    memsz: integer,
    align: integer,
}

record ElfSectionHeader {
    name: string,
    type_value: integer,
    flags: integer,
    addr: integer,
    offset: integer,
    size: integer,
    link: integer,
    info: integer,
    addralign: integer,
    entsize: integer,
    file_size: integer,
}

record ElfSection {
    section_header: ElfSectionHeader,
    reader_at: Bytes,
    raw_name: string,
}

record ElfProg {
    prog_header: ElfProgHeader,
    reader_at: Bytes,
    data: Bytes,
}

record ElfSymbol {
    name: string,
    info: integer,
    other: integer,
    section: integer,
    value: integer,
    size: integer,
    library: string,
    version: string,
    version_index: integer,
    has_version: boolean,
}

record ElfFile {
    file_header: ElfFileHeader,
    progs: [ElfProg],
    sections: [ElfSection],
    data: Bytes,
    is_64: boolean,
    little_endian: boolean,
}

function elf_data_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function elf_not_found(message: string) -> Error {
    return errors.new(kind: ErrorKind.not_found, message: message)
}

function elf_u8(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset >= bytes.length(data) then { return 0 }
    return _runtime_bytes_get(data, offset) & 255
}

function elf_u16(data: Bytes, offset: integer, little: boolean) -> integer {
    let b0 = elf_u8(data, offset)
    let b1 = elf_u8(data, offset + 1)
    if little then { return b0 | (b1 << 8) }
    return (b0 << 8) | b1
}

function elf_u32(data: Bytes, offset: integer, little: boolean) -> integer {
    let b0 = elf_u8(data, offset)
    let b1 = elf_u8(data, offset + 1)
    let b2 = elf_u8(data, offset + 2)
    let b3 = elf_u8(data, offset + 3)
    if little then {
        return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
    }
    return (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
}

function elf_u64(data: Bytes, offset: integer, little: boolean) -> integer {
    let mutable value = 0
    let mutable i = 0
    while i < 8 {
        let b = elf_u8(data, offset + i)
        if little then {
            value = value | (b << (i * 8))
        } else {
            value = (value << 8) | b
        }
        i += 1
    }
    return value
}

function elf_slice(data: Bytes, offset: integer, length: integer) -> Bytes {
    let total = bytes.length(data)
    if offset < 0 or length <= 0 or offset >= total then {
        return bytes.new()
    }
    let mutable finish = offset + length
    if finish > total then { finish = total }
    return bytes.slice(data, offset, finish)
}

function elf_read_cstring(data: Bytes, offset: integer, limit: integer) -> string {
    let total = bytes.length(data)
    if offset < 0 or offset >= total then { return "" }
    let mutable end = offset
    let mutable finish = limit
    if finish <= offset or finish > total then { finish = total }
    while end < finish and elf_u8(data, end) != 0 {
        end += 1
    }
    let converted = bytes.to_string(bytes.slice(data, offset, end))
    when converted is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
    return ""
}

function elf_read_name(data: Bytes, table_offset: integer, table_size: integer, name_offset: integer) -> string {
    if name_offset < 0 or name_offset >= table_size then { return "" }
    return elf_read_cstring(data, table_offset + name_offset, table_offset + table_size)
}

function elf_parse_header(data: Bytes) -> Result<ElfFileHeader, Error> {
    if bytes.length(data) < 16 then {
        return Result.error(problem: elf_data_error("elf: file too short for identification"))
    }
    if elf_u8(data, 0) != 127 or elf_u8(data, 1) != 69 or elf_u8(data, 2) != 76 or elf_u8(data, 3) != 70 then {
        return Result.error(problem: elf_data_error("elf: bad magic number"))
    }
    let class = elf_u8(data, 4)
    if class != 1 and class != 2 then {
        return Result.error(problem: elf_data_error("elf: unknown ELF class"))
    }
    let encoding = elf_u8(data, 5)
    if encoding != 1 and encoding != 2 then {
        return Result.error(problem: elf_data_error("elf: unknown ELF data encoding"))
    }
    let little = encoding == 1
    let version = elf_u8(data, 6)
    if version != 1 then {
        return Result.error(problem: elf_data_error("elf: unsupported ELF version"))
    }
    let os_abi = elf_u8(data, 7)
    let abi_version = elf_u8(data, 8)
    if class == 1 then {
        if bytes.length(data) < 52 then {
            return Result.error(problem: elf_data_error("elf: file too short for 32-bit header"))
        }
        let header = ElfFileHeader(
            class: class, data: encoding, version: version, os_abi: os_abi,
            abi_version: abi_version, byte_order: encoding,
            type_value: elf_u16(data, 16, little), machine: elf_u16(data, 18, little),
            entry: elf_u32(data, 24, little))
        return Result.ok(value: header)
    }
    if bytes.length(data) < 64 then {
        return Result.error(problem: elf_data_error("elf: file too short for 64-bit header"))
    }
    let header = ElfFileHeader(
        class: class, data: encoding, version: version, os_abi: os_abi,
        abi_version: abi_version, byte_order: encoding,
        type_value: elf_u16(data, 16, little), machine: elf_u16(data, 18, little),
        entry: elf_u64(data, 24, little))
    return Result.ok(value: header)
}

function elf_parse_prog_header(data: Bytes, offset: integer, is64: boolean, little: boolean) -> ElfProgHeader {
    if is64 then {
        return ElfProgHeader(
            type_value: elf_u32(data, offset, little),
            flags: elf_u32(data, offset + 4, little),
            off: elf_u64(data, offset + 8, little),
            vaddr: elf_u64(data, offset + 16, little),
            paddr: elf_u64(data, offset + 24, little),
            filesz: elf_u64(data, offset + 32, little),
            memsz: elf_u64(data, offset + 40, little),
            align: elf_u64(data, offset + 48, little))
    }
    return ElfProgHeader(
        type_value: elf_u32(data, offset, little),
        off: elf_u32(data, offset + 4, little),
        vaddr: elf_u32(data, offset + 8, little),
        paddr: elf_u32(data, offset + 12, little),
        filesz: elf_u32(data, offset + 16, little),
        memsz: elf_u32(data, offset + 20, little),
        flags: elf_u32(data, offset + 24, little),
        align: elf_u32(data, offset + 28, little))
}

function elf_parse_section_header(data: Bytes, offset: integer, is64: boolean, little: boolean) -> ElfSectionHeader {
    if is64 then {
        return ElfSectionHeader(
            name: "", type_value: elf_u32(data, offset + 4, little),
            flags: elf_u64(data, offset + 8, little), addr: elf_u64(data, offset + 16, little),
            offset: elf_u64(data, offset + 24, little), size: elf_u64(data, offset + 32, little),
            link: elf_u32(data, offset + 40, little), info: elf_u32(data, offset + 44, little),
            addralign: elf_u64(data, offset + 48, little), entsize: elf_u64(data, offset + 56, little),
            file_size: elf_u64(data, offset + 32, little))
    }
    return ElfSectionHeader(
        name: "", type_value: elf_u32(data, offset + 4, little),
        flags: elf_u32(data, offset + 8, little), addr: elf_u32(data, offset + 12, little),
        offset: elf_u32(data, offset + 16, little), size: elf_u32(data, offset + 20, little),
        link: elf_u32(data, offset + 24, little), info: elf_u32(data, offset + 28, little),
        addralign: elf_u32(data, offset + 32, little), entsize: elf_u32(data, offset + 36, little),
        file_size: elf_u32(data, offset + 20, little))
}

function elf_new_file(data: Bytes) -> Result<ElfFile, Error> {
    let header_result = elf_parse_header(data)
    let mutable header = ElfFileHeader(class: 0, data: 1, version: 1, os_abi: 0, abi_version: 0, byte_order: 1, type_value: 0, machine: 0, entry: 0)
    when header_result is {
        Result.ok(value: h) => { header = h }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let is64 = header.class == 2
    let little = header.data == 1
    let length = bytes.length(data)
    let mutable phoff = 0
    let mutable phnum = 0
    let mutable phentsize = 0
    let mutable shoff = 0
    let mutable shnum = 0
    let mutable shentsize = 0
    let mutable shstrndx = 0
    if is64 then {
        phoff = elf_u64(data, 32, little)
        shoff = elf_u64(data, 40, little)
        phentsize = elf_u16(data, 54, little)
        phnum = elf_u16(data, 56, little)
        shentsize = elf_u16(data, 58, little)
        shnum = elf_u16(data, 60, little)
        shstrndx = elf_u16(data, 62, little)
    } else {
        phoff = elf_u32(data, 28, little)
        shoff = elf_u32(data, 32, little)
        phentsize = elf_u16(data, 42, little)
        phnum = elf_u16(data, 44, little)
        shentsize = elf_u16(data, 46, little)
        shnum = elf_u16(data, 48, little)
        shstrndx = elf_u16(data, 50, little)
    }
    let mutable prog_entry_size = 32
    if is64 then { prog_entry_size = 56 }
    if phentsize > 0 then {
        if phentsize < prog_entry_size then {
            return Result.error(problem: elf_data_error("elf: program header entry size too small"))
        }
        prog_entry_size = phentsize
    }
    if phnum < 0 or phoff < 0 then {
        return Result.error(problem: elf_data_error("elf: invalid program header table"))
    }
    if phnum > 0 and phoff <= 0 then {
        return Result.error(problem: elf_data_error("elf: program header table missing offset"))
    }
    if phnum > 0 and phoff + phnum * prog_entry_size > length then {
        return Result.error(problem: elf_data_error("elf: program header table out of range"))
    }
    let mutable progs: [ElfProg] = []
    if phoff > 0 and phnum > 0 then {
        let mutable i = 0
        while i < phnum {
            let ph = elf_parse_prog_header(data, phoff + i * prog_entry_size, is64, little)
            let body = elf_slice(data, ph.off, ph.filesz)
            progs.push(ElfProg(prog_header: ph, reader_at: data, data: body))
            i += 1
        }
    }
    let mutable section_entry_size = 40
    if is64 then { section_entry_size = 64 }
    if shentsize > 0 then {
        if shentsize < section_entry_size then {
            return Result.error(problem: elf_data_error("elf: section header entry size too small"))
        }
        section_entry_size = shentsize
    }
    if shnum < 0 or shoff < 0 then {
        return Result.error(problem: elf_data_error("elf: invalid section header table"))
    }
    if shnum > 0 and shoff <= 0 then {
        return Result.error(problem: elf_data_error("elf: section header table missing offset"))
    }
    if shnum > 0 and shoff + shnum * section_entry_size > length then {
        return Result.error(problem: elf_data_error("elf: section header table out of range"))
    }
    let mutable section_headers: [ElfSectionHeader] = []
    if shoff > 0 and shnum > 0 then {
        let mutable i = 0
        while i < shnum {
            let sh = elf_parse_section_header(data, shoff + i * section_entry_size, is64, little)
            section_headers.push(sh)
            i += 1
        }
    }
    if shstrndx < 0 or (shstrndx != 0 and shstrndx >= section_headers.length()) then {
        return Result.error(problem: elf_data_error("elf: section name string table index out of range"))
    }
    let mutable strtab_off = 0
    let mutable strtab_size = 0
    if shstrndx > 0 and shstrndx < section_headers.length() then {
        strtab_off = section_headers[shstrndx].offset
        strtab_size = section_headers[shstrndx].size
    }
    let mutable sections: [ElfSection] = []
    let mutable i = 0
    while i < section_headers.length() {
        let base = section_headers[i]
        let raw_name_offset = elf_u32(data, shoff + i * section_entry_size, little)
        let name = elf_read_name(data, strtab_off, strtab_size, raw_name_offset)
        let sh = ElfSectionHeader(
            name: name, type_value: base.type_value, flags: base.flags, addr: base.addr,
            offset: base.offset, size: base.size, link: base.link, info: base.info,
            addralign: base.addralign, entsize: base.entsize, file_size: base.file_size)
        sections.push(ElfSection(section_header: sh, reader_at: data, raw_name: name))
        i += 1
    }
    return Result.ok(value: ElfFile(
        file_header: header, progs: progs, sections: sections, data: data,
        is_64: is64, little_endian: little))
}

function elf_open(path: string) -> Result<ElfFile, Error> {
    let loaded = filesystem.read_bytes(path)
    when loaded is {
        Result.ok(value: data) => { return elf_new_file(data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: elf_data_error("elf.open: failed to read file"))
}

function elf_file_section(file: ElfFile, name: string) -> Result<ElfSection, Error> {
    let mutable i = 0
    while i < file.sections.length() {
        if file.sections[i].raw_name == name then {
            return Result.ok(value: file.sections[i])
        }
        i += 1
    }
    return Result.error(problem: elf_not_found("elf: section " + name + " not found"))
}

function elf_file_section_by_type(file: ElfFile, type_value: integer) -> Option<ElfSection> {
    let mutable i = 0
    while i < file.sections.length() {
        if file.sections[i].section_header.type_value == type_value then {
            return Option.some(value: file.sections[i])
        }
        i += 1
    }
    return Option.none
}

function elf_section_data(section: ElfSection) -> Result<Bytes, Error> {
    let sh = section.section_header
    if sh.type_value == 8 then {
        return Result.ok(value: bytes.new(0))
    }
    let total = bytes.length(section.reader_at)
    if sh.offset < 0 or sh.size < 0 or sh.offset + sh.size > total then {
        return Result.error(problem: elf_data_error("elf: section data out of range"))
    }
    return Result.ok(value: bytes.slice(section.reader_at, sh.offset, sh.offset + sh.size))
}

function elf_prog_data(prog: ElfProg) -> Bytes {
    return prog.data
}

function elf_prog_header_data(prog: ElfProg) -> ElfProgHeader {
    return prog.prog_header
}

function elf_section_header_of(section: ElfSection) -> ElfSectionHeader {
    return section.section_header
}

function elf_file_section_at(file: ElfFile, index: integer) -> Option<ElfSection> {
    if index < 0 or index >= file.sections.length() then { return Option.none }
    return Option.some(value: file.sections[index])
}

function elf_sections_of_type(file: ElfFile, type_value: integer) -> [ElfSection] {
    let mutable out: [ElfSection] = []
    let mutable i = 0
    while i < file.sections.length() {
        if file.sections[i].section_header.type_value == type_value then {
            out.push(file.sections[i])
        }
        i += 1
    }
    return out
}

function elf_read_symbol_table(data: Bytes, is64: boolean, little: boolean, sym_sh: ElfSectionHeader, sections: [ElfSection]) -> Result<[ElfSymbol], Error> {
    let mutable symbols: [ElfSymbol] = []
    if sym_sh.link < 0 or sym_sh.link >= sections.length() then {
        return Result.error(problem: elf_data_error("elf: symbol table has invalid string table link"))
    }
    let str_sh = sections[sym_sh.link].section_header
    let mutable entry_size = 16
    if is64 then { entry_size = 24 }
    if sym_sh.entsize > 0 then { entry_size = sym_sh.entsize }
    if entry_size < 16 or sym_sh.size < 0 or sym_sh.offset < 0 or sym_sh.offset + sym_sh.size > bytes.length(data) then {
        return Result.error(problem: elf_data_error("elf: symbol table out of range"))
    }
    let count = sym_sh.size / entry_size
    let mutable i = 0
    while i < count {
        let off = sym_sh.offset + i * entry_size
        let mutable name_offset = 0
        let mutable info = 0
        let mutable other = 0
        let mutable shndx = 0
        let mutable value = 0
        let mutable size = 0
        if is64 then {
            name_offset = elf_u32(data, off, little)
            info = elf_u8(data, off + 4)
            other = elf_u8(data, off + 5)
            shndx = elf_u16(data, off + 6, little)
            value = elf_u64(data, off + 8, little)
            size = elf_u64(data, off + 16, little)
        } else {
            name_offset = elf_u32(data, off, little)
            value = elf_u32(data, off + 4, little)
            size = elf_u32(data, off + 8, little)
            info = elf_u8(data, off + 12)
            other = elf_u8(data, off + 13)
            shndx = elf_u16(data, off + 14, little)
        }
        let name = elf_read_name(data, str_sh.offset, str_sh.size, name_offset)
        if i > 0 then {
            symbols.push(ElfSymbol(
                name: name, info: info, other: other, section: shndx, value: value,
                size: size, library: "", version: "", version_index: 0, has_version: false))
        }
        i += 1
    }
    return Result.ok(value: symbols)
}

function elf_symbols_by_type(file: ElfFile, section_type: integer) -> Result<[ElfSymbol], Error> {
    let found = elf_file_section_by_type(file, section_type)
    when found is {
        Option.some(value: section) => {
            return elf_read_symbol_table(file.data, file.is_64, file.little_endian, section.section_header, file.sections)
        }
        Option.none => {
            return Result.error(problem: elf_data_error("elf: symbol section not found"))
        }
    }
    return Result.error(problem: elf_data_error("elf: symbol section not found"))
}

function elf_file_symbols(file: ElfFile) -> Result<[ElfSymbol], Error> {
    return elf_symbols_by_type(file, 2)
}

function elf_file_dynamic_symbols(file: ElfFile) -> Result<[ElfSymbol], Error> {
    return elf_symbols_by_type(file, 11)
}

function elf_file_imported_symbols(file: ElfFile) -> Result<[ElfSymbol], Error> {
    let all = elf_file_dynamic_symbols(file)
    let mutable out: [ElfSymbol] = []
    when all is {
        Result.ok(value: symbols) => {
            let mutable i = 0
            while i < symbols.length() {
                if symbols[i].section == 0 and symbols[i].name.length() > 0 then {
                    out.push(symbols[i])
                }
                i += 1
            }
            return Result.ok(value: out)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: elf_data_error("elf: failed to read dynamic symbols"))
}

function elf_file_imported_libraries(file: ElfFile) -> Result<[string], Error> {
    let mutable result: [string] = []
    let dynamic = elf_file_section_by_type(file, 6)
    let mutable dyn_section: ElfSection = ElfSection(section_header: ElfSectionHeader(name: "", type_value: 0, flags: 0, addr: 0, offset: 0, size: 0, link: 0, info: 0, addralign: 0, entsize: 0, file_size: 0), reader_at: file.data, raw_name: "")
    when dynamic is {
        Option.some(value: s) => { dyn_section = s }
        Option.none => { return Result.ok(value: result) }
    }
    let sh = dyn_section.section_header
    if sh.link < 0 or sh.link >= file.sections.length() then { return Result.ok(value: result) }
    let str_sh = file.sections[sh.link].section_header
    let mutable entry_size = 8
    if file.is_64 then { entry_size = 16 }
    if sh.entsize > 0 then { entry_size = sh.entsize }
    if entry_size < 8 then { return Result.ok(value: result) }
    let count = sh.size / entry_size
    let mutable i = 0
    let mutable running = true
    while i < count and running {
        let off = sh.offset + i * entry_size
        let mutable tag = 0
        let mutable value = 0
        if file.is_64 then {
            tag = elf_u64(file.data, off, file.little_endian)
            value = elf_u64(file.data, off + 8, file.little_endian)
        } else {
            tag = elf_u32(file.data, off, file.little_endian)
            value = elf_u32(file.data, off + 4, file.little_endian)
        }
        if tag == 0 then {
            running = false
        } else {
            if tag == 1 then {
                let name = elf_read_name(file.data, str_sh.offset, str_sh.size, value)
                result.push(name)
            }
            i += 1
        }
    }
    return Result.ok(value: result)
}

function elf_file_dynamic_needed(file: ElfFile) -> Result<[string], Error> {
    return elf_file_imported_libraries(file)
}

function elf_st_bind(info: integer) -> integer {
    return (info >> 4) & 15
}

function elf_st_type(info: integer) -> integer {
    return info & 15
}

function elf_st_info(bind: integer, type_value: integer) -> integer {
    return ((bind & 15) << 4) | (type_value & 15)
}

function elf_st_visibility(other: integer) -> integer {
    return other & 3
}

function elf_r_sym64(info: integer) -> integer {
    return (info >> 32) & 4294967295
}

function elf_r_type64(info: integer) -> integer {
    return info & 4294967295
}

function elf_r_info64(sym: integer, type_value: integer) -> integer {
    return (sym << 32) | (type_value & 4294967295)
}

function elf_r_sym32(info: integer) -> integer {
    return (info >> 8) & 16777215
}

function elf_r_type32(info: integer) -> integer {
    return info & 255
}

function elf_r_info32(sym: integer, type_value: integer) -> integer {
    return ((sym & 16777215) << 8) | (type_value & 255)
}

function elf_r_info(sym: integer, type_value: integer, is64: boolean) -> integer {
    if is64 then { return elf_r_info64(sym, type_value) }
    return elf_r_info32(sym, type_value)
}

function elf_class_string(class: integer) -> string {
    if class == 0 then { return "ELFCLASSNONE" }
    if class == 1 then { return "ELFCLASS32" }
    if class == 2 then { return "ELFCLASS64" }
    return "ELFCLASS" + string(class)
}

function elf_data_string(encoding: integer) -> string {
    if encoding == 0 then { return "ELFDATANONE" }
    if encoding == 1 then { return "ELFDATA2LSB" }
    if encoding == 2 then { return "ELFDATA2MSB" }
    return "ELFDATA" + string(encoding)
}

function elf_version_string(version: integer) -> string {
    if version == 0 then { return "EV_NONE" }
    if version == 1 then { return "EV_CURRENT" }
    return "EV_" + string(version)
}

function elf_type_string(type_value: integer) -> string {
    if type_value == 0 then { return "ET_NONE" }
    if type_value == 1 then { return "ET_REL" }
    if type_value == 2 then { return "ET_EXEC" }
    if type_value == 3 then { return "ET_DYN" }
    if type_value == 4 then { return "ET_CORE" }
    return "ET_" + string(type_value)
}

function elf_osabi_string(os_abi: integer) -> string {
    if os_abi == 0 then { return "ELFOSABI_NONE" }
    if os_abi == 3 then { return "ELFOSABI_LINUX" }
    if os_abi == 6 then { return "ELFOSABI_SOLARIS" }
    if os_abi == 9 then { return "ELFOSABI_FREEBSD" }
    if os_abi == 12 then { return "ELFOSABI_OPENBSD" }
    if os_abi == 64 then { return "ELFOSABI_ARM" }
    if os_abi == 97 then { return "ELFOSABI_STANDALONE" }
    return "ELFOSABI_" + string(os_abi)
}

function elf_machine_string(machine: integer) -> string {
    if machine == 0 then { return "EM_NONE" }
    if machine == 2 then { return "EM_SPARC" }
    if machine == 3 then { return "EM_386" }
    if machine == 8 then { return "EM_MIPS" }
    if machine == 20 then { return "EM_PPC" }
    if machine == 21 then { return "EM_PPC64" }
    if machine == 22 then { return "EM_S390" }
    if machine == 40 then { return "EM_ARM" }
    if machine == 62 then { return "EM_X86_64" }
    if machine == 183 then { return "EM_AARCH64" }
    if machine == 243 then { return "EM_RISCV" }
    if machine == 258 then { return "EM_LOONGARCH" }
    return "EM_" + string(machine)
}

function elf_prog_type_string(type_value: integer) -> string {
    if type_value == 0 then { return "PT_NULL" }
    if type_value == 1 then { return "PT_LOAD" }
    if type_value == 2 then { return "PT_DYNAMIC" }
    if type_value == 3 then { return "PT_INTERP" }
    if type_value == 4 then { return "PT_NOTE" }
    if type_value == 5 then { return "PT_SHLIB" }
    if type_value == 6 then { return "PT_PHDR" }
    if type_value == 7 then { return "PT_TLS" }
    if type_value == 1685382480 then { return "PT_GNU_EH_FRAME" }
    if type_value == 1685382481 then { return "PT_GNU_STACK" }
    if type_value == 1685382482 then { return "PT_GNU_RELRO" }
    if type_value == 1685382483 then { return "PT_GNU_PROPERTY" }
    return "PT_" + string(type_value)
}

function elf_prog_flag_string(flags: integer) -> string {
    let mutable text = ""
    if (flags & 4) != 0 then { text = text + "PF_R" }
    if (flags & 2) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "PF_W"
    }
    if (flags & 1) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "PF_X"
    }
    if text.length() == 0 then { return "PF_" + string(flags) }
    return text
}

function elf_section_type_string(type_value: integer) -> string {
    if type_value == 0 then { return "SHT_NULL" }
    if type_value == 1 then { return "SHT_PROGBITS" }
    if type_value == 2 then { return "SHT_SYMTAB" }
    if type_value == 3 then { return "SHT_STRTAB" }
    if type_value == 4 then { return "SHT_RELA" }
    if type_value == 5 then { return "SHT_HASH" }
    if type_value == 6 then { return "SHT_DYNAMIC" }
    if type_value == 7 then { return "SHT_NOTE" }
    if type_value == 8 then { return "SHT_NOBITS" }
    if type_value == 9 then { return "SHT_REL" }
    if type_value == 10 then { return "SHT_SHLIB" }
    if type_value == 11 then { return "SHT_DYNSYM" }
    if type_value == 14 then { return "SHT_INIT_ARRAY" }
    if type_value == 15 then { return "SHT_FINI_ARRAY" }
    if type_value == 16 then { return "SHT_PREINIT_ARRAY" }
    if type_value == 17 then { return "SHT_GROUP" }
    if type_value == 18 then { return "SHT_SYMTAB_SHNDX" }
    if type_value == 19 then { return "SHT_RELR" }
    if type_value == 1879048181 then { return "SHT_GNU_ATTRIBUTES" }
    if type_value == 1879048182 then { return "SHT_GNU_HASH" }
    if type_value == 1879048187 then { return "SHT_GNU_VERDEF" }
    if type_value == 1879048188 then { return "SHT_GNU_VERNEED" }
    if type_value == 1879048189 then { return "SHT_GNU_VERSYM" }
    return "SHT_" + string(type_value)
}

function elf_section_flag_string(flags: integer) -> string {
    let mutable text = ""
    if (flags & 1) != 0 then { text = "SHF_WRITE" }
    if (flags & 2) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "SHF_ALLOC"
    }
    if (flags & 4) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "SHF_EXECINSTR"
    }
    if (flags & 16) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "SHF_MERGE"
    }
    if (flags & 32) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "SHF_STRINGS"
    }
    if (flags & 64) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "SHF_INFO_LINK"
    }
    if (flags & 128) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "SHF_LINK_ORDER"
    }
    if (flags & 256) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "SHF_OS_NONCONFORMING"
    }
    if (flags & 512) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "SHF_GROUP"
    }
    if (flags & 1024) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "SHF_TLS"
    }
    if (flags & 2048) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "SHF_COMPRESSED"
    }
    if text.length() == 0 then { return "SHF_" + string(flags) }
    return text
}

function elf_sym_bind_string(bind: integer) -> string {
    if bind == 0 then { return "STB_LOCAL" }
    if bind == 1 then { return "STB_GLOBAL" }
    if bind == 2 then { return "STB_WEAK" }
    if bind == 10 then { return "STB_GNU_UNIQUE" }
    if bind == 13 then { return "STB_LOPROC" }
    return "STB_" + string(bind)
}

function elf_sym_type_string(type_value: integer) -> string {
    if type_value == 0 then { return "STT_NOTYPE" }
    if type_value == 1 then { return "STT_OBJECT" }
    if type_value == 2 then { return "STT_FUNC" }
    if type_value == 3 then { return "STT_SECTION" }
    if type_value == 4 then { return "STT_FILE" }
    if type_value == 5 then { return "STT_COMMON" }
    if type_value == 6 then { return "STT_TLS" }
    if type_value == 10 then { return "STT_GNU_IFUNC" }
    return "STT_" + string(type_value)
}

function elf_sym_vis_string(other: integer) -> string {
    let vis = other & 3
    if vis == 0 then { return "STV_DEFAULT" }
    if vis == 1 then { return "STV_INTERNAL" }
    if vis == 2 then { return "STV_HIDDEN" }
    return "STV_PROTECTED"
}

function elf_dyn_tag_string(tag: integer) -> string {
    if tag == 0 then { return "DT_NULL" }
    if tag == 1 then { return "DT_NEEDED" }
    if tag == 2 then { return "DT_PLTRELSZ" }
    if tag == 3 then { return "DT_PLTGOT" }
    if tag == 4 then { return "DT_HASH" }
    if tag == 5 then { return "DT_STRTAB" }
    if tag == 6 then { return "DT_SYMTAB" }
    if tag == 7 then { return "DT_RELA" }
    if tag == 8 then { return "DT_RELASZ" }
    if tag == 9 then { return "DT_RELAENT" }
    if tag == 10 then { return "DT_STRSZ" }
    if tag == 11 then { return "DT_SYMENT" }
    if tag == 12 then { return "DT_INIT" }
    if tag == 13 then { return "DT_FINI" }
    if tag == 14 then { return "DT_SONAME" }
    if tag == 15 then { return "DT_RPATH" }
    if tag == 16 then { return "DT_SYMBOLIC" }
    if tag == 17 then { return "DT_REL" }
    if tag == 18 then { return "DT_RELSZ" }
    if tag == 19 then { return "DT_RELENT" }
    if tag == 20 then { return "DT_PLTREL" }
    if tag == 21 then { return "DT_DEBUG" }
    if tag == 22 then { return "DT_TEXTREL" }
    if tag == 23 then { return "DT_JMPREL" }
    if tag == 24 then { return "DT_BIND_NOW" }
    if tag == 25 then { return "DT_INIT_ARRAY" }
    if tag == 26 then { return "DT_FINI_ARRAY" }
    if tag == 27 then { return "DT_INIT_ARRAYSZ" }
    if tag == 28 then { return "DT_FINI_ARRAYSZ" }
    if tag == 29 then { return "DT_RUNPATH" }
    if tag == 30 then { return "DT_FLAGS" }
    if tag == 1879047925 then { return "DT_GNU_HASH" }
    if tag == 1879048176 then { return "DT_VERSYM" }
    if tag == 1879048186 then { return "DT_RELACOUNT" }
    if tag == 1879048190 then { return "DT_VERNEED" }
    if tag == 1879048191 then { return "DT_VERNEEDNUM" }
    if tag == 1879048188 then { return "DT_VERDEF" }
    if tag == 1879048189 then { return "DT_VERDEFNUM" }
    return "DT_" + string(tag)
}

function elf_dyn_flag_string(flags: integer) -> string {
    let mutable text = ""
    if (flags & 1) != 0 then { text = "DF_ORIGIN" }
    if (flags & 2) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "DF_SYMBOLIC"
    }
    if (flags & 4) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "DF_TEXTREL"
    }
    if (flags & 8) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "DF_BIND_NOW"
    }
    if (flags & 16) != 0 then {
        if text.length() > 0 then { text = text + "+" }
        text = text + "DF_STATIC_TLS"
    }
    if text.length() == 0 then { return "DF_" + string(flags) }
    return text
}

function elf_close(file: ElfFile) -> unit { // in-memory parse: no cached OS handle to release
    return
}

record ElfFormatError {
    message: string,
}

record ElfChdr32 {
    type_value: integer,
    size: integer,
    addralign: integer,
}

record ElfChdr64 {
    type_value: integer,
    size: integer,
    addralign: integer,
}

record ElfDyn32 {
    tag: integer,
    val: integer,
}

record ElfDyn64 {
    tag: integer,
    val: integer,
}

record ElfHeader32 {
    ident: Bytes,
    type_value: integer,
    machine: integer,
    version: integer,
    entry: integer,
    phoff: integer,
    shoff: integer,
    flags: integer,
    ehsize: integer,
    phentsize: integer,
    phnum: integer,
    shentsize: integer,
    shnum: integer,
    shstrndx: integer,
}

record ElfHeader64 {
    ident: Bytes,
    type_value: integer,
    machine: integer,
    version: integer,
    entry: integer,
    phoff: integer,
    shoff: integer,
    flags: integer,
    ehsize: integer,
    phentsize: integer,
    phnum: integer,
    shentsize: integer,
    shnum: integer,
    shstrndx: integer,
}

record ElfProg32 {
    type_value: integer,
    off: integer,
    vaddr: integer,
    paddr: integer,
    filesz: integer,
    memsz: integer,
    flags: integer,
    align: integer,
}

record ElfProg64 {
    type_value: integer,
    flags: integer,
    off: integer,
    vaddr: integer,
    paddr: integer,
    filesz: integer,
    memsz: integer,
    align: integer,
}

record ElfSection32 {
    name: integer,
    type_value: integer,
    flags: integer,
    addr: integer,
    off: integer,
    size: integer,
    link: integer,
    info: integer,
    addralign: integer,
    entsize: integer,
}

record ElfSection64 {
    name: integer,
    type_value: integer,
    flags: integer,
    addr: integer,
    off: integer,
    size: integer,
    link: integer,
    info: integer,
    addralign: integer,
    entsize: integer,
}

record ElfSym32 {
    name: integer,
    value: integer,
    size: integer,
    info: integer,
    other: integer,
    shndx: integer,
}

record ElfSym64 {
    name: integer,
    info: integer,
    other: integer,
    shndx: integer,
    value: integer,
    size: integer,
}

record ElfRel32 {
    off: integer,
    info: integer,
}

record ElfRel64 {
    off: integer,
    info: integer,
}

record ElfRela32 {
    off: integer,
    info: integer,
    addend: integer,
}

record ElfRela64 {
    off: integer,
    info: integer,
    addend: integer,
}

record ElfDynamicVersion {
    name: string,
    index: integer,
    flags: integer,
    deps: [integer],
}

record ElfDynamicVersionDep {
    flags: integer,
    index: integer,
    dep: integer,
}

record ElfDynamicVersionNeed {
    name: string,
    needs: [integer],
}

record ElfImportedSymbol {
    library: string,
    version: string,
    name: string,
}

function elf_err_no_symbols() -> Error {
    return errors.new(kind: ErrorKind.not_found, message: "no symbol section")
}

function elf_parse_header32(data: Bytes) -> Result<ElfHeader32, Error> {
    if bytes.length(data) < 52 then {
        return Result.error(problem: elf_data_error("elf: file too short for 32-bit header"))
    }
    let little = elf_u8(data, 5) != 2
    let header = ElfHeader32(
        ident: bytes.slice(data, 0, 16),
        type_value: elf_u16(data, 16, little), machine: elf_u16(data, 18, little),
        version: elf_u32(data, 20, little), entry: elf_u32(data, 24, little),
        phoff: elf_u32(data, 28, little), shoff: elf_u32(data, 32, little),
        flags: elf_u32(data, 36, little), ehsize: elf_u16(data, 40, little),
        phentsize: elf_u16(data, 42, little), phnum: elf_u16(data, 44, little),
        shentsize: elf_u16(data, 46, little), shnum: elf_u16(data, 48, little),
        shstrndx: elf_u16(data, 50, little))
    return Result.ok(value: header)
}

function elf_parse_header64(data: Bytes) -> Result<ElfHeader64, Error> {
    if bytes.length(data) < 64 then {
        return Result.error(problem: elf_data_error("elf: file too short for 64-bit header"))
    }
    let little = elf_u8(data, 5) != 2
    let header = ElfHeader64(
        ident: bytes.slice(data, 0, 16),
        type_value: elf_u16(data, 16, little), machine: elf_u16(data, 18, little),
        version: elf_u32(data, 20, little), entry: elf_u64(data, 24, little),
        phoff: elf_u64(data, 32, little), shoff: elf_u64(data, 40, little),
        flags: elf_u32(data, 48, little), ehsize: elf_u16(data, 52, little),
        phentsize: elf_u16(data, 54, little), phnum: elf_u16(data, 56, little),
        shentsize: elf_u16(data, 58, little), shnum: elf_u16(data, 60, little),
        shstrndx: elf_u16(data, 62, little))
    return Result.ok(value: header)
}

function elf_parse_prog32(data: Bytes, offset: integer, little: boolean) -> ElfProg32 {
    return ElfProg32(
        type_value: elf_u32(data, offset, little),
        off: elf_u32(data, offset + 4, little),
        vaddr: elf_u32(data, offset + 8, little),
        paddr: elf_u32(data, offset + 12, little),
        filesz: elf_u32(data, offset + 16, little),
        memsz: elf_u32(data, offset + 20, little),
        flags: elf_u32(data, offset + 24, little),
        align: elf_u32(data, offset + 28, little))
}

function elf_parse_prog64(data: Bytes, offset: integer, little: boolean) -> ElfProg64 {
    return ElfProg64(
        type_value: elf_u32(data, offset, little),
        flags: elf_u32(data, offset + 4, little),
        off: elf_u64(data, offset + 8, little),
        vaddr: elf_u64(data, offset + 16, little),
        paddr: elf_u64(data, offset + 24, little),
        filesz: elf_u64(data, offset + 32, little),
        memsz: elf_u64(data, offset + 40, little),
        align: elf_u64(data, offset + 48, little))
}

function elf_parse_section32(data: Bytes, offset: integer, little: boolean) -> ElfSection32 {
    return ElfSection32(
        name: elf_u32(data, offset, little),
        type_value: elf_u32(data, offset + 4, little),
        flags: elf_u32(data, offset + 8, little),
        addr: elf_u32(data, offset + 12, little),
        off: elf_u32(data, offset + 16, little),
        size: elf_u32(data, offset + 20, little),
        link: elf_u32(data, offset + 24, little),
        info: elf_u32(data, offset + 28, little),
        addralign: elf_u32(data, offset + 32, little),
        entsize: elf_u32(data, offset + 36, little))
}

function elf_parse_section64(data: Bytes, offset: integer, little: boolean) -> ElfSection64 {
    return ElfSection64(
        name: elf_u32(data, offset, little),
        type_value: elf_u32(data, offset + 4, little),
        flags: elf_u64(data, offset + 8, little),
        addr: elf_u64(data, offset + 16, little),
        off: elf_u64(data, offset + 24, little),
        size: elf_u64(data, offset + 32, little),
        link: elf_u32(data, offset + 40, little),
        info: elf_u32(data, offset + 44, little),
        addralign: elf_u64(data, offset + 48, little),
        entsize: elf_u64(data, offset + 56, little))
}

function elf_parse_sym32(data: Bytes, offset: integer, little: boolean) -> ElfSym32 {
    return ElfSym32(
        name: elf_u32(data, offset, little),
        value: elf_u32(data, offset + 4, little),
        size: elf_u32(data, offset + 8, little),
        info: elf_u8(data, offset + 12),
        other: elf_u8(data, offset + 13),
        shndx: elf_u16(data, offset + 14, little))
}

function elf_parse_sym64(data: Bytes, offset: integer, little: boolean) -> ElfSym64 {
    return ElfSym64(
        name: elf_u32(data, offset, little),
        info: elf_u8(data, offset + 4),
        other: elf_u8(data, offset + 5),
        shndx: elf_u16(data, offset + 6, little),
        value: elf_u64(data, offset + 8, little),
        size: elf_u64(data, offset + 16, little))
}

function elf_parse_rel32(data: Bytes, offset: integer, little: boolean) -> ElfRel32 {
    return ElfRel32(off: elf_u32(data, offset, little), info: elf_u32(data, offset + 4, little))
}

function elf_parse_rel64(data: Bytes, offset: integer, little: boolean) -> ElfRel64 {
    return ElfRel64(off: elf_u64(data, offset, little), info: elf_u64(data, offset + 8, little))
}

function elf_parse_rela32(data: Bytes, offset: integer, little: boolean) -> ElfRela32 {
    let mutable addend = elf_u32(data, offset + 8, little)
    if addend >= 2147483648 then { addend = addend - 4294967296 }
    return ElfRela32(
        off: elf_u32(data, offset, little), info: elf_u32(data, offset + 4, little),
        addend: addend)
}

function elf_parse_rela64(data: Bytes, offset: integer, little: boolean) -> ElfRela64 {
    return ElfRela64(
        off: elf_u64(data, offset, little), info: elf_u64(data, offset + 8, little),
        addend: elf_u64(data, offset + 16, little))
}

function elf_parse_dyn32(data: Bytes, offset: integer, little: boolean) -> ElfDyn32 {
    return ElfDyn32(tag: elf_u32(data, offset, little), val: elf_u32(data, offset + 4, little))
}

function elf_parse_dyn64(data: Bytes, offset: integer, little: boolean) -> ElfDyn64 {
    return ElfDyn64(tag: elf_u64(data, offset, little), val: elf_u64(data, offset + 8, little))
}

function elf_parse_chdr32(data: Bytes, offset: integer, little: boolean) -> ElfChdr32 {
    return ElfChdr32(
        type_value: elf_u32(data, offset, little),
        size: elf_u32(data, offset + 4, little),
        addralign: elf_u32(data, offset + 8, little))
}

function elf_parse_chdr64(data: Bytes, offset: integer, little: boolean) -> ElfChdr64 {
    return ElfChdr64(
        type_value: elf_u32(data, offset, little),
        size: elf_u64(data, offset + 8, little),
        addralign: elf_u64(data, offset + 16, little))
}

function elf_section_open(section: ElfSection) -> Result<Bytes, Error> {
    return elf_section_data(section)
}

function elf_section_read_at(section: ElfSection, offset: integer, length: integer) -> Result<Bytes, Error> {
    let all = elf_section_data(section)
    when all is {
        Result.ok(value: data) => {
            if offset < 0 or length < 0 or offset > bytes.length(data) then {
                return Result.error(problem: elf_data_error("elf: read beyond section"))
            }
            let mutable end = offset + length
            if end > bytes.length(data) then { end = bytes.length(data) }
            return Result.ok(value: bytes.slice(data, offset, end))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: elf_data_error("elf: read beyond section"))
}

function elf_compression_type_string(compression: integer) -> string {
    if compression == 1 then { return "COMPRESS_ZLIB" }
    if compression == 2 then { return "COMPRESS_ZSTD" }
    if compression == 0 then { return "COMPRESS_EMPTY" }
    return "CompressionType(" + string(compression) + ")"
}

function elf_dyn_flag1_string(flags: integer) -> string {
    let mutable text = ""
    let bits = [1, 2, 4, 8, 16, 32, 64, 128, 256, 512, 1024, 2048, 4096, 8192]
    let names = ["DF_1_NOW", "DF_1_GLOBAL", "DF_1_GROUP", "DF_1_NODELETE", "DF_1_LOADFLTR", "DF_1_INITFIRST", "DF_1_NOOPEN", "DF_1_ORIGIN", "DF_1_DIRECT", "DF_1_TRANS", "DF_1_INTERPOSE", "DF_1_NODEFLIB", "DF_1_NODUMP", "DF_1_CONFALT"]
    let mutable i = 0
    while i < bits.length() {
        if (flags & bits[i]) != 0 then {
            if text.length() > 0 then { text = text + "+" }
            text = text + names[i]
        }
        i += 1
    }
    if text.length() == 0 then { return "DynFlag1(" + string(flags) + ")" }
    return text
}

function elf_note_type_string(note_type: integer) -> string {
    if note_type == 0 then { return "NT_NONE" }
    if note_type == 1 then { return "NT_GNU_ABI_TAG" }
    if note_type == 2 then { return "NT_GNU_HWCAP" }
    if note_type == 3 then { return "NT_GNU_BUILD_ID" }
    if note_type == 4 then { return "NT_GNU_GOLD_VERSION" }
    if note_type == 5 then { return "NT_GNU_PROPERTY_TYPE_0" }
    return "NT_" + string(note_type)
}

// ---- Go API constants (values verified against Go 1.27 debug packages) ----
constant ELF_ELFMAG = "\x7fELF"
constant ELF_ARM_MAGIC_TRAMP_NUMBER = 1543503875
constant ELF_COMPRESS_HIOS = 1879048191
constant ELF_COMPRESS_HIPROC = 2147483647
constant ELF_COMPRESS_LOOS = 1610612736
constant ELF_COMPRESS_LOPROC = 1879048192
constant ELF_COMPRESS_ZLIB = 1
constant ELF_COMPRESS_ZSTD = 2
constant ELF_DF_1_CONFALT = 8192
constant ELF_DF_1_DIRECT = 256
constant ELF_DF_1_DISPRELDNE = 32768
constant ELF_DF_1_DISPRELPND = 65536
constant ELF_DF_1_EDITED = 2097152
constant ELF_DF_1_ENDFILTEE = 16384
constant ELF_DF_1_GLOBAL = 2
constant ELF_DF_1_GLOBAUDIT = 16777216
constant ELF_DF_1_GROUP = 4
constant ELF_DF_1_IGNMULDEF = 262144
constant ELF_DF_1_INITFIRST = 32
constant ELF_DF_1_INTERPOSE = 1024
constant ELF_DF_1_KMOD = 268435456
constant ELF_DF_1_LOADFLTR = 16
constant ELF_DF_1_NOCOMMON = 1073741824
constant ELF_DF_1_NODEFLIB = 2048
constant ELF_DF_1_NODELETE = 8
constant ELF_DF_1_NODIRECT = 131072
constant ELF_DF_1_NODUMP = 4096
constant ELF_DF_1_NOHDR = 1048576
constant ELF_DF_1_NOKSYMS = 524288
constant ELF_DF_1_NOOPEN = 64
constant ELF_DF_1_NORELOC = 4194304
constant ELF_DF_1_NOW = 1
constant ELF_DF_1_ORIGIN = 128
constant ELF_DF_1_PIE = 134217728
constant ELF_DF_1_SINGLETON = 33554432
constant ELF_DF_1_STUB = 67108864
constant ELF_DF_1_SYMINTPOSE = 8388608
constant ELF_DF_1_TRANS = 512
constant ELF_DF_1_WEAKFILTER = 536870912
constant ELF_DF_BIND_NOW = 8
constant ELF_DF_ORIGIN = 1
constant ELF_DF_STATIC_TLS = 16
constant ELF_DF_SYMBOLIC = 2
constant ELF_DF_TEXTREL = 4
constant ELF_DT_ADDRRNGHI = 1879047935
constant ELF_DT_ADDRRNGLO = 1879047680
constant ELF_DT_AUDIT = 1879047932
constant ELF_DT_AUXILIARY = 2147483645
constant ELF_DT_BIND_NOW = 24
constant ELF_DT_CHECKSUM = 1879047672
constant ELF_DT_CONFIG = 1879047930
constant ELF_DT_DEBUG = 21
constant ELF_DT_DEPAUDIT = 1879047931
constant ELF_DT_ENCODING = 32
constant ELF_DT_FEATURE = 1879047676
constant ELF_DT_FILTER = 2147483647
constant ELF_DT_FINI = 13
constant ELF_DT_FINI_ARRAY = 26
constant ELF_DT_FINI_ARRAYSZ = 28
constant ELF_DT_FLAGS = 30
constant ELF_DT_FLAGS_1 = 1879048187
constant ELF_DT_GNU_CONFLICT = 1879047928
constant ELF_DT_GNU_CONFLICTSZ = 1879047670
constant ELF_DT_GNU_HASH = 1879047925
constant ELF_DT_GNU_LIBLIST = 1879047929
constant ELF_DT_GNU_LIBLISTSZ = 1879047671
constant ELF_DT_GNU_PRELINKED = 1879047669
constant ELF_DT_HASH = 4
constant ELF_DT_HIOS = 1879044096
constant ELF_DT_HIPROC = 2147483647
constant ELF_DT_INIT = 12
constant ELF_DT_INIT_ARRAY = 25
constant ELF_DT_INIT_ARRAYSZ = 27
constant ELF_DT_JMPREL = 23
constant ELF_DT_LOOS = 1610612749
constant ELF_DT_LOPROC = 1879048192
constant ELF_DT_MIPS_AUX_DYNAMIC = 1879048241
constant ELF_DT_MIPS_BASE_ADDRESS = 1879048198
constant ELF_DT_MIPS_COMPACT_SIZE = 1879048239
constant ELF_DT_MIPS_CONFLICT = 1879048200
constant ELF_DT_MIPS_CONFLICTNO = 1879048203
constant ELF_DT_MIPS_CXX_FLAGS = 1879048226
constant ELF_DT_MIPS_DELTA_CLASS = 1879048215
constant ELF_DT_MIPS_DELTA_CLASSSYM = 1879048224
constant ELF_DT_MIPS_DELTA_CLASSSYM_NO = 1879048225
constant ELF_DT_MIPS_DELTA_CLASS_NO = 1879048216
constant ELF_DT_MIPS_DELTA_INSTANCE = 1879048217
constant ELF_DT_MIPS_DELTA_INSTANCE_NO = 1879048218
constant ELF_DT_MIPS_DELTA_RELOC = 1879048219
constant ELF_DT_MIPS_DELTA_RELOC_NO = 1879048220
constant ELF_DT_MIPS_DELTA_SYM = 1879048221
constant ELF_DT_MIPS_DELTA_SYM_NO = 1879048222
constant ELF_DT_MIPS_DYNSTR_ALIGN = 1879048235
constant ELF_DT_MIPS_FLAGS = 1879048197
constant ELF_DT_MIPS_GOTSYM = 1879048211
constant ELF_DT_MIPS_GP_VALUE = 1879048240
constant ELF_DT_MIPS_HIDDEN_GOTIDX = 1879048231
constant ELF_DT_MIPS_HIPAGENO = 1879048212
constant ELF_DT_MIPS_ICHECKSUM = 1879048195
constant ELF_DT_MIPS_INTERFACE = 1879048234
constant ELF_DT_MIPS_INTERFACE_SIZE = 1879048236
constant ELF_DT_MIPS_IVERSION = 1879048196
constant ELF_DT_MIPS_LIBLIST = 1879048201
constant ELF_DT_MIPS_LIBLISTNO = 1879048208
constant ELF_DT_MIPS_LOCALPAGE_GOTIDX = 1879048229
constant ELF_DT_MIPS_LOCAL_GOTIDX = 1879048230
constant ELF_DT_MIPS_LOCAL_GOTNO = 1879048202
constant ELF_DT_MIPS_MSYM = 1879048199
constant ELF_DT_MIPS_OPTIONS = 1879048233
constant ELF_DT_MIPS_PERF_SUFFIX = 1879048238
constant ELF_DT_MIPS_PIXIE_INIT = 1879048227
constant ELF_DT_MIPS_PLTGOT = 1879048242
constant ELF_DT_MIPS_PROTECTED_GOTIDX = 1879048232
constant ELF_DT_MIPS_RLD_MAP = 1879048214
constant ELF_DT_MIPS_RLD_MAP_REL = 1879048245
constant ELF_DT_MIPS_RLD_TEXT_RESOLVE_ADDR = 1879048237
constant ELF_DT_MIPS_RLD_VERSION = 1879048193
constant ELF_DT_MIPS_RWPLT = 1879048244
constant ELF_DT_MIPS_SYMBOL_LIB = 1879048228
constant ELF_DT_MIPS_SYMTABNO = 1879048209
constant ELF_DT_MIPS_TIME_STAMP = 1879048194
constant ELF_DT_MIPS_UNREFEXTNO = 1879048210
constant ELF_DT_MOVEENT = 1879047674
constant ELF_DT_MOVESZ = 1879047675
constant ELF_DT_MOVETAB = 1879047934
constant ELF_DT_NEEDED = 1
constant ELF_DT_NULL = 0
constant ELF_DT_PLTGOT = 3
constant ELF_DT_PLTPAD = 1879047933
constant ELF_DT_PLTPADSZ = 1879047673
constant ELF_DT_PLTREL = 20
constant ELF_DT_PLTRELSZ = 2
constant ELF_DT_POSFLAG_1 = 1879047677
constant ELF_DT_PPC64_GLINK = 1879048192
constant ELF_DT_PPC64_OPD = 1879048193
constant ELF_DT_PPC64_OPDSZ = 1879048194
constant ELF_DT_PPC64_OPT = 1879048195
constant ELF_DT_PPC_GOT = 1879048192
constant ELF_DT_PPC_OPT = 1879048193
constant ELF_DT_PREINIT_ARRAY = 32
constant ELF_DT_PREINIT_ARRAYSZ = 33
constant ELF_DT_REL = 17
constant ELF_DT_RELA = 7
constant ELF_DT_RELACOUNT = 1879048185
constant ELF_DT_RELAENT = 9
constant ELF_DT_RELASZ = 8
constant ELF_DT_RELCOUNT = 1879048186
constant ELF_DT_RELENT = 19
constant ELF_DT_RELSZ = 18
constant ELF_DT_RPATH = 15
constant ELF_DT_RUNPATH = 29
constant ELF_DT_SONAME = 14
constant ELF_DT_SPARC_REGISTER = 1879048193
constant ELF_DT_STRSZ = 10
constant ELF_DT_STRTAB = 5
constant ELF_DT_SYMBOLIC = 16
constant ELF_DT_SYMENT = 11
constant ELF_DT_SYMINENT = 1879047679
constant ELF_DT_SYMINFO = 1879047935
constant ELF_DT_SYMINSZ = 1879047678
constant ELF_DT_SYMTAB = 6
constant ELF_DT_SYMTAB_SHNDX = 34
constant ELF_DT_TEXTREL = 22
constant ELF_DT_TLSDESC_GOT = 1879047927
constant ELF_DT_TLSDESC_PLT = 1879047926
constant ELF_DT_USED = 2147483646
constant ELF_DT_VALRNGHI = 1879047679
constant ELF_DT_VALRNGLO = 1879047424
constant ELF_DT_VERDEF = 1879048188
constant ELF_DT_VERDEFNUM = 1879048189
constant ELF_DT_VERNEED = 1879048190
constant ELF_DT_VERNEEDNUM = 1879048191
constant ELF_DT_VERSYM = 1879048176
constant ELF_EI_ABIVERSION = 8
constant ELF_EI_CLASS = 4
constant ELF_EI_DATA = 5
constant ELF_EI_NIDENT = 16
constant ELF_EI_OSABI = 7
constant ELF_EI_PAD = 9
constant ELF_EI_VERSION = 6
constant ELF_ELFCLASS32 = 1
constant ELF_ELFCLASS64 = 2
constant ELF_ELFCLASSNONE = 0
constant ELF_ELFDATA2LSB = 1
constant ELF_ELFDATA2MSB = 2
constant ELF_ELFDATANONE = 0
constant ELF_ELFOSABI_86OPEN = 5
constant ELF_ELFOSABI_AIX = 7
constant ELF_ELFOSABI_ARM = 97
constant ELF_ELFOSABI_AROS = 15
constant ELF_ELFOSABI_CLOUDABI = 17
constant ELF_ELFOSABI_FENIXOS = 16
constant ELF_ELFOSABI_FREEBSD = 9
constant ELF_ELFOSABI_HPUX = 1
constant ELF_ELFOSABI_HURD = 4
constant ELF_ELFOSABI_IRIX = 8
constant ELF_ELFOSABI_LINUX = 3
constant ELF_ELFOSABI_MODESTO = 11
constant ELF_ELFOSABI_NETBSD = 2
constant ELF_ELFOSABI_NONE = 0
constant ELF_ELFOSABI_NSK = 14
constant ELF_ELFOSABI_OPENBSD = 12
constant ELF_ELFOSABI_OPENVMS = 13
constant ELF_ELFOSABI_SOLARIS = 6
constant ELF_ELFOSABI_STANDALONE = 255
constant ELF_ELFOSABI_TRU64 = 10
constant ELF_EM_386 = 3
constant ELF_EM_486 = 6
constant ELF_EM_56800EX = 200
constant ELF_EM_68HC05 = 72
constant ELF_EM_68HC08 = 71
constant ELF_EM_68HC11 = 70
constant ELF_EM_68HC12 = 53
constant ELF_EM_68HC16 = 69
constant ELF_EM_68K = 4
constant ELF_EM_78KOR = 199
constant ELF_EM_8051 = 165
constant ELF_EM_860 = 7
constant ELF_EM_88K = 5
constant ELF_EM_960 = 19
constant ELF_EM_AARCH64 = 183
constant ELF_EM_ALPHA = 36902
constant ELF_EM_ALPHA_STD = 41
constant ELF_EM_ALTERA_NIOS2 = 113
constant ELF_EM_AMDGPU = 224
constant ELF_EM_ARC = 45
constant ELF_EM_ARCA = 109
constant ELF_EM_ARC_COMPACT = 93
constant ELF_EM_ARC_COMPACT2 = 195
constant ELF_EM_ARM = 40
constant ELF_EM_AVR = 83
constant ELF_EM_AVR32 = 185
constant ELF_EM_BA1 = 201
constant ELF_EM_BA2 = 202
constant ELF_EM_BLACKFIN = 106
constant ELF_EM_BPF = 247
constant ELF_EM_C166 = 116
constant ELF_EM_CDP = 215
constant ELF_EM_CE = 119
constant ELF_EM_CLOUDSHIELD = 192
constant ELF_EM_COGE = 216
constant ELF_EM_COLDFIRE = 52
constant ELF_EM_COOL = 217
constant ELF_EM_COREA_1ST = 193
constant ELF_EM_COREA_2ND = 194
constant ELF_EM_CR = 103
constant ELF_EM_CR16 = 177
constant ELF_EM_CRAYNV2 = 172
constant ELF_EM_CRIS = 76
constant ELF_EM_CRX = 114
constant ELF_EM_CSR_KALIMBA = 219
constant ELF_EM_CUDA = 190
constant ELF_EM_CYPRESS_M8C = 161
constant ELF_EM_D10V = 85
constant ELF_EM_D30V = 86
constant ELF_EM_DSP24 = 136
constant ELF_EM_DSPIC30F = 118
constant ELF_EM_DXP = 112
constant ELF_EM_ECOG1 = 168
constant ELF_EM_ECOG16 = 176
constant ELF_EM_ECOG1X = 168
constant ELF_EM_ECOG2 = 134
constant ELF_EM_ETPU = 178
constant ELF_EM_EXCESS = 111
constant ELF_EM_F2MC16 = 104
constant ELF_EM_FIREPATH = 78
constant ELF_EM_FR20 = 37
constant ELF_EM_FR30 = 84
constant ELF_EM_FT32 = 222
constant ELF_EM_FX66 = 66
constant ELF_EM_H8S = 48
constant ELF_EM_H8_300 = 46
constant ELF_EM_H8_300H = 47
constant ELF_EM_H8_500 = 49
constant ELF_EM_HUANY = 81
constant ELF_EM_IA_64 = 50
constant ELF_EM_INTEL205 = 205
constant ELF_EM_INTEL206 = 206
constant ELF_EM_INTEL207 = 207
constant ELF_EM_INTEL208 = 208
constant ELF_EM_INTEL209 = 209
constant ELF_EM_IP2K = 101
constant ELF_EM_JAVELIN = 77
constant ELF_EM_K10M = 181
constant ELF_EM_KM32 = 210
constant ELF_EM_KMX16 = 212
constant ELF_EM_KMX32 = 211
constant ELF_EM_KMX8 = 213
constant ELF_EM_KVARC = 214
constant ELF_EM_L10M = 180
constant ELF_EM_LANAI = 244
constant ELF_EM_LATTICEMICO32 = 138
constant ELF_EM_LOONGARCH = 258
constant ELF_EM_M16C = 117
constant ELF_EM_M32 = 1
constant ELF_EM_M32C = 120
constant ELF_EM_M32R = 88
constant ELF_EM_MANIK = 171
constant ELF_EM_MAX = 102
constant ELF_EM_MAXQ30 = 169
constant ELF_EM_MCHP_PIC = 204
constant ELF_EM_MCST_ELBRUS = 175
constant ELF_EM_ME16 = 59
constant ELF_EM_METAG = 174
constant ELF_EM_MICROBLAZE = 189
constant ELF_EM_MIPS = 8
constant ELF_EM_MIPS_RS3_LE = 10
constant ELF_EM_MIPS_RS4_BE = 10
constant ELF_EM_MIPS_X = 51
constant ELF_EM_MMA = 54
constant ELF_EM_MMDSP_PLUS = 160
constant ELF_EM_MMIX = 80
constant ELF_EM_MN10200 = 90
constant ELF_EM_MN10300 = 89
constant ELF_EM_MOXIE = 223
constant ELF_EM_MSP430 = 105
constant ELF_EM_NCPU = 56
constant ELF_EM_NDR1 = 57
constant ELF_EM_NDS32 = 167
constant ELF_EM_NONE = 0
constant ELF_EM_NORC = 218
constant ELF_EM_NS32K = 97
constant ELF_EM_OPEN8 = 196
constant ELF_EM_OPENRISC = 92
constant ELF_EM_PARISC = 15
constant ELF_EM_PCP = 55
constant ELF_EM_PDP10 = 64
constant ELF_EM_PDP11 = 65
constant ELF_EM_PDSP = 63
constant ELF_EM_PJ = 91
constant ELF_EM_PPC = 20
constant ELF_EM_PPC64 = 21
constant ELF_EM_PRISM = 82
constant ELF_EM_QDSP6 = 164
constant ELF_EM_R32C = 162
constant ELF_EM_RCE = 39
constant ELF_EM_RH32 = 38
constant ELF_EM_RISCV = 243
constant ELF_EM_RL78 = 197
constant ELF_EM_RS08 = 132
constant ELF_EM_RX = 173
constant ELF_EM_S370 = 9
constant ELF_EM_S390 = 22
constant ELF_EM_SCORE7 = 135
constant ELF_EM_SEP = 108
constant ELF_EM_SE_C17 = 139
constant ELF_EM_SE_C33 = 107
constant ELF_EM_SH = 42
constant ELF_EM_SHARC = 133
constant ELF_EM_SLE9X = 179
constant ELF_EM_SNP1K = 99
constant ELF_EM_SPARC = 2
constant ELF_EM_SPARC32PLUS = 18
constant ELF_EM_SPARCV9 = 43
constant ELF_EM_ST100 = 60
constant ELF_EM_ST19 = 74
constant ELF_EM_ST200 = 100
constant ELF_EM_ST7 = 68
constant ELF_EM_ST9PLUS = 67
constant ELF_EM_STARCORE = 58
constant ELF_EM_STM8 = 186
constant ELF_EM_STXP7X = 166
constant ELF_EM_SVX = 73
constant ELF_EM_TILE64 = 187
constant ELF_EM_TILEGX = 191
constant ELF_EM_TILEPRO = 188
constant ELF_EM_TINYJ = 61
constant ELF_EM_TI_ARP32 = 143
constant ELF_EM_TI_C2000 = 141
constant ELF_EM_TI_C5500 = 142
constant ELF_EM_TI_C6000 = 140
constant ELF_EM_TI_PRU = 144
constant ELF_EM_TMM_GPP = 96
constant ELF_EM_TPC = 98
constant ELF_EM_TRICORE = 44
constant ELF_EM_TRIMEDIA = 163
constant ELF_EM_TSK3000 = 131
constant ELF_EM_UNICORE = 110
constant ELF_EM_V800 = 36
constant ELF_EM_V850 = 87
constant ELF_EM_VAX = 75
constant ELF_EM_VIDEOCORE = 95
constant ELF_EM_VIDEOCORE3 = 137
constant ELF_EM_VIDEOCORE5 = 198
constant ELF_EM_VISIUM = 221
constant ELF_EM_VPP500 = 17
constant ELF_EM_X86_64 = 62
constant ELF_EM_XCORE = 203
constant ELF_EM_XGATE = 115
constant ELF_EM_XIMO16 = 170
constant ELF_EM_XTENSA = 94
constant ELF_EM_Z80 = 220
constant ELF_EM_ZSP = 79
constant ELF_ET_CORE = 4
constant ELF_ET_DYN = 3
constant ELF_ET_EXEC = 2
constant ELF_ET_HIOS = 65279
constant ELF_ET_HIPROC = 65535
constant ELF_ET_LOOS = 65024
constant ELF_ET_LOPROC = 65280
constant ELF_ET_NONE = 0
constant ELF_ET_REL = 1
constant ELF_EV_CURRENT = 1
constant ELF_EV_NONE = 0
constant ELF_NT_FPREGSET = 2
constant ELF_NT_PRPSINFO = 3
constant ELF_NT_PRSTATUS = 1
constant ELF_PF_MASKOS = 267386880
constant ELF_PF_MASKPROC = 4026531840
constant ELF_PF_R = 4
constant ELF_PF_W = 2
constant ELF_PF_X = 1
constant ELF_PT_AARCH64_ARCHEXT = 1879048192
constant ELF_PT_AARCH64_UNWIND = 1879048193
constant ELF_PT_ARM_ARCHEXT = 1879048192
constant ELF_PT_ARM_EXIDX = 1879048193
constant ELF_PT_DYNAMIC = 2
constant ELF_PT_GNU_EH_FRAME = 1685382480
constant ELF_PT_GNU_MBIND_HI = 1685386580
constant ELF_PT_GNU_MBIND_LO = 1685382485
constant ELF_PT_GNU_PROPERTY = 1685382483
constant ELF_PT_GNU_RELRO = 1685382482
constant ELF_PT_GNU_STACK = 1685382481
constant ELF_PT_HIOS = 1879048191
constant ELF_PT_HIPROC = 2147483647
constant ELF_PT_INTERP = 3
constant ELF_PT_LOAD = 1
constant ELF_PT_LOOS = 1610612736
constant ELF_PT_LOPROC = 1879048192
constant ELF_PT_MIPS_ABIFLAGS = 1879048195
constant ELF_PT_MIPS_OPTIONS = 1879048194
constant ELF_PT_MIPS_REGINFO = 1879048192
constant ELF_PT_MIPS_RTPROC = 1879048193
constant ELF_PT_NOTE = 4
constant ELF_PT_NULL = 0
constant ELF_PT_OPENBSD_BOOTDATA = 1705253862
constant ELF_PT_OPENBSD_NOBTCFI = 1705237480
constant ELF_PT_OPENBSD_RANDOMIZE = 1705237478
constant ELF_PT_OPENBSD_WXNEEDED = 1705237479
constant ELF_PT_PAX_FLAGS = 1694766464
constant ELF_PT_PHDR = 6
constant ELF_PT_RISCV_ATTRIBUTES = 1879048195
constant ELF_PT_S390_PGSTE = 1879048192
constant ELF_PT_SHLIB = 5
constant ELF_PT_SUNWSTACK = 1879048187
constant ELF_PT_SUNW_EH_FRAME = 1685382480
constant ELF_PT_TLS = 7
constant ELF_R_386_16 = 20
constant ELF_R_386_32 = 1
constant ELF_R_386_32PLT = 11
constant ELF_R_386_8 = 22
constant ELF_R_386_COPY = 5
constant ELF_R_386_GLOB_DAT = 6
constant ELF_R_386_GOT32 = 3
constant ELF_R_386_GOT32X = 43
constant ELF_R_386_GOTOFF = 9
constant ELF_R_386_GOTPC = 10
constant ELF_R_386_IRELATIVE = 42
constant ELF_R_386_JMP_SLOT = 7
constant ELF_R_386_NONE = 0
constant ELF_R_386_PC16 = 21
constant ELF_R_386_PC32 = 2
constant ELF_R_386_PC8 = 23
constant ELF_R_386_PLT32 = 4
constant ELF_R_386_RELATIVE = 8
constant ELF_R_386_SIZE32 = 38
constant ELF_R_386_TLS_DESC = 41
constant ELF_R_386_TLS_DESC_CALL = 40
constant ELF_R_386_TLS_DTPMOD32 = 35
constant ELF_R_386_TLS_DTPOFF32 = 36
constant ELF_R_386_TLS_GD = 18
constant ELF_R_386_TLS_GD_32 = 24
constant ELF_R_386_TLS_GD_CALL = 26
constant ELF_R_386_TLS_GD_POP = 27
constant ELF_R_386_TLS_GD_PUSH = 25
constant ELF_R_386_TLS_GOTDESC = 39
constant ELF_R_386_TLS_GOTIE = 16
constant ELF_R_386_TLS_IE = 15
constant ELF_R_386_TLS_IE_32 = 33
constant ELF_R_386_TLS_LDM = 19
constant ELF_R_386_TLS_LDM_32 = 28
constant ELF_R_386_TLS_LDM_CALL = 30
constant ELF_R_386_TLS_LDM_POP = 31
constant ELF_R_386_TLS_LDM_PUSH = 29
constant ELF_R_386_TLS_LDO_32 = 32
constant ELF_R_386_TLS_LE = 17
constant ELF_R_386_TLS_LE_32 = 34
constant ELF_R_386_TLS_TPOFF = 14
constant ELF_R_386_TLS_TPOFF32 = 37
constant ELF_R_390_12 = 2
constant ELF_R_390_16 = 3
constant ELF_R_390_20 = 57
constant ELF_R_390_32 = 4
constant ELF_R_390_64 = 22
constant ELF_R_390_8 = 1
constant ELF_R_390_COPY = 9
constant ELF_R_390_GLOB_DAT = 10
constant ELF_R_390_GOT12 = 6
constant ELF_R_390_GOT16 = 15
constant ELF_R_390_GOT20 = 58
constant ELF_R_390_GOT32 = 7
constant ELF_R_390_GOT64 = 24
constant ELF_R_390_GOTENT = 26
constant ELF_R_390_GOTOFF = 13
constant ELF_R_390_GOTOFF16 = 27
constant ELF_R_390_GOTOFF64 = 28
constant ELF_R_390_GOTPC = 14
constant ELF_R_390_GOTPCDBL = 21
constant ELF_R_390_GOTPLT12 = 29
constant ELF_R_390_GOTPLT16 = 30
constant ELF_R_390_GOTPLT20 = 59
constant ELF_R_390_GOTPLT32 = 31
constant ELF_R_390_GOTPLT64 = 32
constant ELF_R_390_GOTPLTENT = 33
constant ELF_R_390_GOTPLTOFF16 = 34
constant ELF_R_390_GOTPLTOFF32 = 35
constant ELF_R_390_GOTPLTOFF64 = 36
constant ELF_R_390_JMP_SLOT = 11
constant ELF_R_390_NONE = 0
constant ELF_R_390_PC16 = 16
constant ELF_R_390_PC16DBL = 17
constant ELF_R_390_PC32 = 5
constant ELF_R_390_PC32DBL = 19
constant ELF_R_390_PC64 = 23
constant ELF_R_390_PLT16DBL = 18
constant ELF_R_390_PLT32 = 8
constant ELF_R_390_PLT32DBL = 20
constant ELF_R_390_PLT64 = 25
constant ELF_R_390_RELATIVE = 12
constant ELF_R_390_TLS_DTPMOD = 54
constant ELF_R_390_TLS_DTPOFF = 55
constant ELF_R_390_TLS_GD32 = 40
constant ELF_R_390_TLS_GD64 = 41
constant ELF_R_390_TLS_GDCALL = 38
constant ELF_R_390_TLS_GOTIE12 = 42
constant ELF_R_390_TLS_GOTIE20 = 60
constant ELF_R_390_TLS_GOTIE32 = 43
constant ELF_R_390_TLS_GOTIE64 = 44
constant ELF_R_390_TLS_IE32 = 47
constant ELF_R_390_TLS_IE64 = 48
constant ELF_R_390_TLS_IEENT = 49
constant ELF_R_390_TLS_LDCALL = 39
constant ELF_R_390_TLS_LDM32 = 45
constant ELF_R_390_TLS_LDM64 = 46
constant ELF_R_390_TLS_LDO32 = 52
constant ELF_R_390_TLS_LDO64 = 53
constant ELF_R_390_TLS_LE32 = 50
constant ELF_R_390_TLS_LE64 = 51
constant ELF_R_390_TLS_LOAD = 37
constant ELF_R_390_TLS_TPOFF = 56
constant ELF_R_AARCH64_ABS16 = 259
constant ELF_R_AARCH64_ABS32 = 258
constant ELF_R_AARCH64_ABS64 = 257
constant ELF_R_AARCH64_ADD_ABS_LO12_NC = 277
constant ELF_R_AARCH64_ADR_GOT_PAGE = 311
constant ELF_R_AARCH64_ADR_PREL_LO21 = 274
constant ELF_R_AARCH64_ADR_PREL_PG_HI21 = 275
constant ELF_R_AARCH64_ADR_PREL_PG_HI21_NC = 276
constant ELF_R_AARCH64_CALL26 = 283
constant ELF_R_AARCH64_CONDBR19 = 280
constant ELF_R_AARCH64_COPY = 1024
constant ELF_R_AARCH64_GLOB_DAT = 1025
constant ELF_R_AARCH64_GOT_LD_PREL19 = 309
constant ELF_R_AARCH64_IRELATIVE = 1032
constant ELF_R_AARCH64_JUMP26 = 282
constant ELF_R_AARCH64_JUMP_SLOT = 1026
constant ELF_R_AARCH64_LD64_GOTOFF_LO15 = 310
constant ELF_R_AARCH64_LD64_GOTPAGE_LO15 = 313
constant ELF_R_AARCH64_LD64_GOT_LO12_NC = 312
constant ELF_R_AARCH64_LDST128_ABS_LO12_NC = 299
constant ELF_R_AARCH64_LDST16_ABS_LO12_NC = 284
constant ELF_R_AARCH64_LDST32_ABS_LO12_NC = 285
constant ELF_R_AARCH64_LDST64_ABS_LO12_NC = 286
constant ELF_R_AARCH64_LDST8_ABS_LO12_NC = 278
constant ELF_R_AARCH64_LD_PREL_LO19 = 273
constant ELF_R_AARCH64_MOVW_SABS_G0 = 270
constant ELF_R_AARCH64_MOVW_SABS_G1 = 271
constant ELF_R_AARCH64_MOVW_SABS_G2 = 272
constant ELF_R_AARCH64_MOVW_UABS_G0 = 263
constant ELF_R_AARCH64_MOVW_UABS_G0_NC = 264
constant ELF_R_AARCH64_MOVW_UABS_G1 = 265
constant ELF_R_AARCH64_MOVW_UABS_G1_NC = 266
constant ELF_R_AARCH64_MOVW_UABS_G2 = 267
constant ELF_R_AARCH64_MOVW_UABS_G2_NC = 268
constant ELF_R_AARCH64_MOVW_UABS_G3 = 269
constant ELF_R_AARCH64_NONE = 0
constant ELF_R_AARCH64_NULL = 256
constant ELF_R_AARCH64_P32_ABS16 = 2
constant ELF_R_AARCH64_P32_ABS32 = 1
constant ELF_R_AARCH64_P32_ADD_ABS_LO12_NC = 12
constant ELF_R_AARCH64_P32_ADR_GOT_PAGE = 26
constant ELF_R_AARCH64_P32_ADR_PREL_LO21 = 10
constant ELF_R_AARCH64_P32_ADR_PREL_PG_HI21 = 11
constant ELF_R_AARCH64_P32_CALL26 = 21
constant ELF_R_AARCH64_P32_CONDBR19 = 19
constant ELF_R_AARCH64_P32_COPY = 180
constant ELF_R_AARCH64_P32_GLOB_DAT = 181
constant ELF_R_AARCH64_P32_GOT_LD_PREL19 = 25
constant ELF_R_AARCH64_P32_IRELATIVE = 188
constant ELF_R_AARCH64_P32_JUMP26 = 20
constant ELF_R_AARCH64_P32_JUMP_SLOT = 182
constant ELF_R_AARCH64_P32_LD32_GOT_LO12_NC = 27
constant ELF_R_AARCH64_P32_LDST128_ABS_LO12_NC = 17
constant ELF_R_AARCH64_P32_LDST16_ABS_LO12_NC = 14
constant ELF_R_AARCH64_P32_LDST32_ABS_LO12_NC = 15
constant ELF_R_AARCH64_P32_LDST64_ABS_LO12_NC = 16
constant ELF_R_AARCH64_P32_LDST8_ABS_LO12_NC = 13
constant ELF_R_AARCH64_P32_LD_PREL_LO19 = 9
constant ELF_R_AARCH64_P32_MOVW_SABS_G0 = 8
constant ELF_R_AARCH64_P32_MOVW_UABS_G0 = 5
constant ELF_R_AARCH64_P32_MOVW_UABS_G0_NC = 6
constant ELF_R_AARCH64_P32_MOVW_UABS_G1 = 7
constant ELF_R_AARCH64_P32_PREL16 = 4
constant ELF_R_AARCH64_P32_PREL32 = 3
constant ELF_R_AARCH64_P32_RELATIVE = 183
constant ELF_R_AARCH64_P32_TLSDESC = 187
constant ELF_R_AARCH64_P32_TLSDESC_ADD_LO12_NC = 126
constant ELF_R_AARCH64_P32_TLSDESC_ADR_PAGE21 = 124
constant ELF_R_AARCH64_P32_TLSDESC_ADR_PREL21 = 123
constant ELF_R_AARCH64_P32_TLSDESC_CALL = 127
constant ELF_R_AARCH64_P32_TLSDESC_LD32_LO12_NC = 125
constant ELF_R_AARCH64_P32_TLSDESC_LD_PREL19 = 122
constant ELF_R_AARCH64_P32_TLSGD_ADD_LO12_NC = 82
constant ELF_R_AARCH64_P32_TLSGD_ADR_PAGE21 = 81
constant ELF_R_AARCH64_P32_TLSIE_ADR_GOTTPREL_PAGE21 = 103
constant ELF_R_AARCH64_P32_TLSIE_LD32_GOTTPREL_LO12_NC = 104
constant ELF_R_AARCH64_P32_TLSIE_LD_GOTTPREL_PREL19 = 105
constant ELF_R_AARCH64_P32_TLSLE_ADD_TPREL_HI12 = 109
constant ELF_R_AARCH64_P32_TLSLE_ADD_TPREL_LO12 = 110
constant ELF_R_AARCH64_P32_TLSLE_ADD_TPREL_LO12_NC = 111
constant ELF_R_AARCH64_P32_TLSLE_MOVW_TPREL_G0 = 107
constant ELF_R_AARCH64_P32_TLSLE_MOVW_TPREL_G0_NC = 108
constant ELF_R_AARCH64_P32_TLSLE_MOVW_TPREL_G1 = 106
constant ELF_R_AARCH64_P32_TLS_DTPMOD = 184
constant ELF_R_AARCH64_P32_TLS_DTPREL = 185
constant ELF_R_AARCH64_P32_TLS_TPREL = 186
constant ELF_R_AARCH64_P32_TSTBR14 = 18
constant ELF_R_AARCH64_PREL16 = 262
constant ELF_R_AARCH64_PREL32 = 261
constant ELF_R_AARCH64_PREL64 = 260
constant ELF_R_AARCH64_RELATIVE = 1027
constant ELF_R_AARCH64_TLSDESC = 1031
constant ELF_R_AARCH64_TLSDESC_ADD = 568
constant ELF_R_AARCH64_TLSDESC_ADD_LO12_NC = 564
constant ELF_R_AARCH64_TLSDESC_ADR_PAGE21 = 562
constant ELF_R_AARCH64_TLSDESC_ADR_PREL21 = 561
constant ELF_R_AARCH64_TLSDESC_CALL = 569
constant ELF_R_AARCH64_TLSDESC_LD64_LO12_NC = 563
constant ELF_R_AARCH64_TLSDESC_LDR = 567
constant ELF_R_AARCH64_TLSDESC_LD_PREL19 = 560
constant ELF_R_AARCH64_TLSDESC_OFF_G0_NC = 566
constant ELF_R_AARCH64_TLSDESC_OFF_G1 = 565
constant ELF_R_AARCH64_TLSGD_ADD_LO12_NC = 514
constant ELF_R_AARCH64_TLSGD_ADR_PAGE21 = 513
constant ELF_R_AARCH64_TLSGD_ADR_PREL21 = 512
constant ELF_R_AARCH64_TLSGD_MOVW_G0_NC = 516
constant ELF_R_AARCH64_TLSGD_MOVW_G1 = 515
constant ELF_R_AARCH64_TLSIE_ADR_GOTTPREL_PAGE21 = 541
constant ELF_R_AARCH64_TLSIE_LD64_GOTTPREL_LO12_NC = 542
constant ELF_R_AARCH64_TLSIE_LD_GOTTPREL_PREL19 = 543
constant ELF_R_AARCH64_TLSIE_MOVW_GOTTPREL_G0_NC = 540
constant ELF_R_AARCH64_TLSIE_MOVW_GOTTPREL_G1 = 539
constant ELF_R_AARCH64_TLSLD_ADR_PAGE21 = 518
constant ELF_R_AARCH64_TLSLD_ADR_PREL21 = 517
constant ELF_R_AARCH64_TLSLD_LDST128_DTPREL_LO12 = 572
constant ELF_R_AARCH64_TLSLD_LDST128_DTPREL_LO12_NC = 573
constant ELF_R_AARCH64_TLSLE_ADD_TPREL_HI12 = 549
constant ELF_R_AARCH64_TLSLE_ADD_TPREL_LO12 = 550
constant ELF_R_AARCH64_TLSLE_ADD_TPREL_LO12_NC = 551
constant ELF_R_AARCH64_TLSLE_LDST128_TPREL_LO12 = 570
constant ELF_R_AARCH64_TLSLE_LDST128_TPREL_LO12_NC = 571
constant ELF_R_AARCH64_TLSLE_MOVW_TPREL_G0 = 547
constant ELF_R_AARCH64_TLSLE_MOVW_TPREL_G0_NC = 548
constant ELF_R_AARCH64_TLSLE_MOVW_TPREL_G1 = 545
constant ELF_R_AARCH64_TLSLE_MOVW_TPREL_G1_NC = 546
constant ELF_R_AARCH64_TLSLE_MOVW_TPREL_G2 = 544
constant ELF_R_AARCH64_TLS_DTPMOD64 = 1028
constant ELF_R_AARCH64_TLS_DTPREL64 = 1029
constant ELF_R_AARCH64_TLS_TPREL64 = 1030
constant ELF_R_AARCH64_TSTBR14 = 279
constant ELF_R_ALPHA_BRADDR = 7
constant ELF_R_ALPHA_COPY = 24
constant ELF_R_ALPHA_GLOB_DAT = 25
constant ELF_R_ALPHA_GPDISP = 6
constant ELF_R_ALPHA_GPREL32 = 3
constant ELF_R_ALPHA_GPRELHIGH = 17
constant ELF_R_ALPHA_GPRELLOW = 18
constant ELF_R_ALPHA_GPVALUE = 16
constant ELF_R_ALPHA_HINT = 8
constant ELF_R_ALPHA_IMMED_BR_HI32 = 22
constant ELF_R_ALPHA_IMMED_GP_16 = 19
constant ELF_R_ALPHA_IMMED_GP_HI32 = 20
constant ELF_R_ALPHA_IMMED_LO32 = 23
constant ELF_R_ALPHA_IMMED_SCN_HI32 = 21
constant ELF_R_ALPHA_JMP_SLOT = 26
constant ELF_R_ALPHA_LITERAL = 4
constant ELF_R_ALPHA_LITUSE = 5
constant ELF_R_ALPHA_NONE = 0
constant ELF_R_ALPHA_OP_PRSHIFT = 15
constant ELF_R_ALPHA_OP_PSUB = 14
constant ELF_R_ALPHA_OP_PUSH = 12
constant ELF_R_ALPHA_OP_STORE = 13
constant ELF_R_ALPHA_REFLONG = 1
constant ELF_R_ALPHA_REFQUAD = 2
constant ELF_R_ALPHA_RELATIVE = 27
constant ELF_R_ALPHA_SREL16 = 9
constant ELF_R_ALPHA_SREL32 = 10
constant ELF_R_ALPHA_SREL64 = 11
constant ELF_R_ARM_ABS12 = 6
constant ELF_R_ARM_ABS16 = 5
constant ELF_R_ARM_ABS32 = 2
constant ELF_R_ARM_ABS32_NOI = 55
constant ELF_R_ARM_ABS8 = 8
constant ELF_R_ARM_ALU_PCREL_15_8 = 33
constant ELF_R_ARM_ALU_PCREL_23_15 = 34
constant ELF_R_ARM_ALU_PCREL_7_0 = 32
constant ELF_R_ARM_ALU_PC_G0 = 58
constant ELF_R_ARM_ALU_PC_G0_NC = 57
constant ELF_R_ARM_ALU_PC_G1 = 60
constant ELF_R_ARM_ALU_PC_G1_NC = 59
constant ELF_R_ARM_ALU_PC_G2 = 61
constant ELF_R_ARM_ALU_SBREL_19_12_NC = 36
constant ELF_R_ARM_ALU_SBREL_27_20_CK = 37
constant ELF_R_ARM_ALU_SB_G0 = 71
constant ELF_R_ARM_ALU_SB_G0_NC = 70
constant ELF_R_ARM_ALU_SB_G1 = 73
constant ELF_R_ARM_ALU_SB_G1_NC = 72
constant ELF_R_ARM_ALU_SB_G2 = 74
constant ELF_R_ARM_AMP_VCALL9 = 12
constant ELF_R_ARM_BASE_ABS = 31
constant ELF_R_ARM_CALL = 28
constant ELF_R_ARM_COPY = 20
constant ELF_R_ARM_GLOB_DAT = 21
constant ELF_R_ARM_GNU_VTENTRY = 100
constant ELF_R_ARM_GNU_VTINHERIT = 101
constant ELF_R_ARM_GOT32 = 26
constant ELF_R_ARM_GOTOFF = 24
constant ELF_R_ARM_GOTOFF12 = 98
constant ELF_R_ARM_GOTPC = 25
constant ELF_R_ARM_GOTRELAX = 99
constant ELF_R_ARM_GOT_ABS = 95
constant ELF_R_ARM_GOT_BREL12 = 97
constant ELF_R_ARM_GOT_PREL = 96
constant ELF_R_ARM_IRELATIVE = 160
constant ELF_R_ARM_JUMP24 = 29
constant ELF_R_ARM_JUMP_SLOT = 22
constant ELF_R_ARM_LDC_PC_G0 = 67
constant ELF_R_ARM_LDC_PC_G1 = 68
constant ELF_R_ARM_LDC_PC_G2 = 69
constant ELF_R_ARM_LDC_SB_G0 = 81
constant ELF_R_ARM_LDC_SB_G1 = 82
constant ELF_R_ARM_LDC_SB_G2 = 83
constant ELF_R_ARM_LDRS_PC_G0 = 64
constant ELF_R_ARM_LDRS_PC_G1 = 65
constant ELF_R_ARM_LDRS_PC_G2 = 66
constant ELF_R_ARM_LDRS_SB_G0 = 78
constant ELF_R_ARM_LDRS_SB_G1 = 79
constant ELF_R_ARM_LDRS_SB_G2 = 80
constant ELF_R_ARM_LDR_PC_G1 = 62
constant ELF_R_ARM_LDR_PC_G2 = 63
constant ELF_R_ARM_LDR_SBREL_11_10_NC = 35
constant ELF_R_ARM_LDR_SB_G0 = 75
constant ELF_R_ARM_LDR_SB_G1 = 76
constant ELF_R_ARM_LDR_SB_G2 = 77
constant ELF_R_ARM_ME_TOO = 128
constant ELF_R_ARM_MOVT_ABS = 44
constant ELF_R_ARM_MOVT_BREL = 85
constant ELF_R_ARM_MOVT_PREL = 46
constant ELF_R_ARM_MOVW_ABS_NC = 43
constant ELF_R_ARM_MOVW_BREL = 86
constant ELF_R_ARM_MOVW_BREL_NC = 84
constant ELF_R_ARM_MOVW_PREL_NC = 45
constant ELF_R_ARM_NONE = 0
constant ELF_R_ARM_PC13 = 4
constant ELF_R_ARM_PC24 = 1
constant ELF_R_ARM_PLT32 = 27
constant ELF_R_ARM_PLT32_ABS = 94
constant ELF_R_ARM_PREL31 = 42
constant ELF_R_ARM_PRIVATE_0 = 112
constant ELF_R_ARM_PRIVATE_1 = 113
constant ELF_R_ARM_PRIVATE_10 = 122
constant ELF_R_ARM_PRIVATE_11 = 123
constant ELF_R_ARM_PRIVATE_12 = 124
constant ELF_R_ARM_PRIVATE_13 = 125
constant ELF_R_ARM_PRIVATE_14 = 126
constant ELF_R_ARM_PRIVATE_15 = 127
constant ELF_R_ARM_PRIVATE_2 = 114
constant ELF_R_ARM_PRIVATE_3 = 115
constant ELF_R_ARM_PRIVATE_4 = 116
constant ELF_R_ARM_PRIVATE_5 = 117
constant ELF_R_ARM_PRIVATE_6 = 118
constant ELF_R_ARM_PRIVATE_7 = 119
constant ELF_R_ARM_PRIVATE_8 = 120
constant ELF_R_ARM_PRIVATE_9 = 121
constant ELF_R_ARM_RABS32 = 253
constant ELF_R_ARM_RBASE = 255
constant ELF_R_ARM_REL32 = 3
constant ELF_R_ARM_REL32_NOI = 56
constant ELF_R_ARM_RELATIVE = 23
constant ELF_R_ARM_RPC24 = 254
constant ELF_R_ARM_RREL32 = 252
constant ELF_R_ARM_RSBREL32 = 250
constant ELF_R_ARM_RXPC25 = 249
constant ELF_R_ARM_SBREL31 = 39
constant ELF_R_ARM_SBREL32 = 9
constant ELF_R_ARM_SWI24 = 13
constant ELF_R_ARM_TARGET1 = 38
constant ELF_R_ARM_TARGET2 = 41
constant ELF_R_ARM_THM_ABS5 = 7
constant ELF_R_ARM_THM_ALU_ABS_G0_NC = 132
constant ELF_R_ARM_THM_ALU_ABS_G1_NC = 133
constant ELF_R_ARM_THM_ALU_ABS_G2_NC = 134
constant ELF_R_ARM_THM_ALU_ABS_G3 = 135
constant ELF_R_ARM_THM_ALU_PREL_11_0 = 53
constant ELF_R_ARM_THM_GOT_BREL12 = 131
constant ELF_R_ARM_THM_JUMP11 = 102
constant ELF_R_ARM_THM_JUMP19 = 51
constant ELF_R_ARM_THM_JUMP24 = 30
constant ELF_R_ARM_THM_JUMP6 = 52
constant ELF_R_ARM_THM_JUMP8 = 103
constant ELF_R_ARM_THM_MOVT_ABS = 48
constant ELF_R_ARM_THM_MOVT_BREL = 88
constant ELF_R_ARM_THM_MOVT_PREL = 50
constant ELF_R_ARM_THM_MOVW_ABS_NC = 47
constant ELF_R_ARM_THM_MOVW_BREL = 89
constant ELF_R_ARM_THM_MOVW_BREL_NC = 87
constant ELF_R_ARM_THM_MOVW_PREL_NC = 49
constant ELF_R_ARM_THM_PC12 = 54
constant ELF_R_ARM_THM_PC22 = 10
constant ELF_R_ARM_THM_PC8 = 11
constant ELF_R_ARM_THM_RPC22 = 251
constant ELF_R_ARM_THM_SWI8 = 14
constant ELF_R_ARM_THM_TLS_CALL = 93
constant ELF_R_ARM_THM_TLS_DESCSEQ16 = 129
constant ELF_R_ARM_THM_TLS_DESCSEQ32 = 130
constant ELF_R_ARM_THM_XPC22 = 16
constant ELF_R_ARM_TLS_CALL = 91
constant ELF_R_ARM_TLS_DESCSEQ = 92
constant ELF_R_ARM_TLS_DTPMOD32 = 17
constant ELF_R_ARM_TLS_DTPOFF32 = 18
constant ELF_R_ARM_TLS_GD32 = 104
constant ELF_R_ARM_TLS_GOTDESC = 90
constant ELF_R_ARM_TLS_IE12GP = 111
constant ELF_R_ARM_TLS_IE32 = 107
constant ELF_R_ARM_TLS_LDM32 = 105
constant ELF_R_ARM_TLS_LDO12 = 109
constant ELF_R_ARM_TLS_LDO32 = 106
constant ELF_R_ARM_TLS_LE12 = 110
constant ELF_R_ARM_TLS_LE32 = 108
constant ELF_R_ARM_TLS_TPOFF32 = 19
constant ELF_R_ARM_V4BX = 40
constant ELF_R_ARM_XPC25 = 15
constant ELF_R_LARCH_32 = 1
constant ELF_R_LARCH_32_PCREL = 99
constant ELF_R_LARCH_64 = 2
constant ELF_R_LARCH_64_PCREL = 109
constant ELF_R_LARCH_ABS64_HI12 = 70
constant ELF_R_LARCH_ABS64_LO20 = 69
constant ELF_R_LARCH_ABS_HI20 = 67
constant ELF_R_LARCH_ABS_LO12 = 68
constant ELF_R_LARCH_ADD16 = 48
constant ELF_R_LARCH_ADD24 = 49
constant ELF_R_LARCH_ADD32 = 50
constant ELF_R_LARCH_ADD6 = 105
constant ELF_R_LARCH_ADD64 = 51
constant ELF_R_LARCH_ADD8 = 47
constant ELF_R_LARCH_ADD_ULEB128 = 107
constant ELF_R_LARCH_ALIGN = 102
constant ELF_R_LARCH_B16 = 64
constant ELF_R_LARCH_B21 = 65
constant ELF_R_LARCH_B26 = 66
constant ELF_R_LARCH_CALL36 = 110
constant ELF_R_LARCH_CFA = 104
constant ELF_R_LARCH_COPY = 4
constant ELF_R_LARCH_DELETE = 101
constant ELF_R_LARCH_GNU_VTENTRY = 58
constant ELF_R_LARCH_GNU_VTINHERIT = 57
constant ELF_R_LARCH_GOT64_HI12 = 82
constant ELF_R_LARCH_GOT64_LO20 = 81
constant ELF_R_LARCH_GOT64_PC_HI12 = 78
constant ELF_R_LARCH_GOT64_PC_LO20 = 77
constant ELF_R_LARCH_GOT_HI20 = 79
constant ELF_R_LARCH_GOT_LO12 = 80
constant ELF_R_LARCH_GOT_PC_HI20 = 75
constant ELF_R_LARCH_GOT_PC_LO12 = 76
constant ELF_R_LARCH_IRELATIVE = 12
constant ELF_R_LARCH_JUMP_SLOT = 5
constant ELF_R_LARCH_MARK_LA = 20
constant ELF_R_LARCH_MARK_PCREL = 21
constant ELF_R_LARCH_NONE = 0
constant ELF_R_LARCH_PCALA64_HI12 = 74
constant ELF_R_LARCH_PCALA64_LO20 = 73
constant ELF_R_LARCH_PCALA_HI20 = 71
constant ELF_R_LARCH_PCALA_LO12 = 72
constant ELF_R_LARCH_PCREL20_S2 = 103
constant ELF_R_LARCH_RELATIVE = 3
constant ELF_R_LARCH_RELAX = 100
constant ELF_R_LARCH_SOP_ADD = 35
constant ELF_R_LARCH_SOP_AND = 36
constant ELF_R_LARCH_SOP_ASSERT = 30
constant ELF_R_LARCH_SOP_IF_ELSE = 37
constant ELF_R_LARCH_SOP_NOT = 31
constant ELF_R_LARCH_SOP_POP_32_S_0_10_10_16_S2 = 45
constant ELF_R_LARCH_SOP_POP_32_S_0_5_10_16_S2 = 44
constant ELF_R_LARCH_SOP_POP_32_S_10_12 = 40
constant ELF_R_LARCH_SOP_POP_32_S_10_16 = 41
constant ELF_R_LARCH_SOP_POP_32_S_10_16_S2 = 42
constant ELF_R_LARCH_SOP_POP_32_S_10_5 = 38
constant ELF_R_LARCH_SOP_POP_32_S_5_20 = 43
constant ELF_R_LARCH_SOP_POP_32_U = 46
constant ELF_R_LARCH_SOP_POP_32_U_10_12 = 39
constant ELF_R_LARCH_SOP_PUSH_ABSOLUTE = 23
constant ELF_R_LARCH_SOP_PUSH_DUP = 24
constant ELF_R_LARCH_SOP_PUSH_GPREL = 25
constant ELF_R_LARCH_SOP_PUSH_PCREL = 22
constant ELF_R_LARCH_SOP_PUSH_PLT_PCREL = 29
constant ELF_R_LARCH_SOP_PUSH_TLS_GD = 28
constant ELF_R_LARCH_SOP_PUSH_TLS_GOT = 27
constant ELF_R_LARCH_SOP_PUSH_TLS_TPREL = 26
constant ELF_R_LARCH_SOP_SL = 33
constant ELF_R_LARCH_SOP_SR = 34
constant ELF_R_LARCH_SOP_SUB = 32
constant ELF_R_LARCH_SUB16 = 53
constant ELF_R_LARCH_SUB24 = 54
constant ELF_R_LARCH_SUB32 = 55
constant ELF_R_LARCH_SUB6 = 106
constant ELF_R_LARCH_SUB64 = 56
constant ELF_R_LARCH_SUB8 = 52
constant ELF_R_LARCH_SUB_ULEB128 = 108
constant ELF_R_LARCH_TLS_DESC32 = 13
constant ELF_R_LARCH_TLS_DESC64 = 14
constant ELF_R_LARCH_TLS_DESC64_HI12 = 118
constant ELF_R_LARCH_TLS_DESC64_LO20 = 117
constant ELF_R_LARCH_TLS_DESC64_PC_HI12 = 114
constant ELF_R_LARCH_TLS_DESC64_PC_LO20 = 113
constant ELF_R_LARCH_TLS_DESC_CALL = 120
constant ELF_R_LARCH_TLS_DESC_HI20 = 115
constant ELF_R_LARCH_TLS_DESC_LD = 119
constant ELF_R_LARCH_TLS_DESC_LO12 = 116
constant ELF_R_LARCH_TLS_DESC_PCREL20_S2 = 126
constant ELF_R_LARCH_TLS_DESC_PC_HI20 = 111
constant ELF_R_LARCH_TLS_DESC_PC_LO12 = 112
constant ELF_R_LARCH_TLS_DTPMOD32 = 6
constant ELF_R_LARCH_TLS_DTPMOD64 = 7
constant ELF_R_LARCH_TLS_DTPREL32 = 8
constant ELF_R_LARCH_TLS_DTPREL64 = 9
constant ELF_R_LARCH_TLS_GD_HI20 = 98
constant ELF_R_LARCH_TLS_GD_PCREL20_S2 = 125
constant ELF_R_LARCH_TLS_GD_PC_HI20 = 97
constant ELF_R_LARCH_TLS_IE64_HI12 = 94
constant ELF_R_LARCH_TLS_IE64_LO20 = 93
constant ELF_R_LARCH_TLS_IE64_PC_HI12 = 90
constant ELF_R_LARCH_TLS_IE64_PC_LO20 = 89
constant ELF_R_LARCH_TLS_IE_HI20 = 91
constant ELF_R_LARCH_TLS_IE_LO12 = 92
constant ELF_R_LARCH_TLS_IE_PC_HI20 = 87
constant ELF_R_LARCH_TLS_IE_PC_LO12 = 88
constant ELF_R_LARCH_TLS_LD_HI20 = 96
constant ELF_R_LARCH_TLS_LD_PCREL20_S2 = 124
constant ELF_R_LARCH_TLS_LD_PC_HI20 = 95
constant ELF_R_LARCH_TLS_LE64_HI12 = 86
constant ELF_R_LARCH_TLS_LE64_LO20 = 85
constant ELF_R_LARCH_TLS_LE_ADD_R = 122
constant ELF_R_LARCH_TLS_LE_HI20 = 83
constant ELF_R_LARCH_TLS_LE_HI20_R = 121
constant ELF_R_LARCH_TLS_LE_LO12 = 84
constant ELF_R_LARCH_TLS_LE_LO12_R = 123
constant ELF_R_LARCH_TLS_TPREL32 = 10
constant ELF_R_LARCH_TLS_TPREL64 = 11
constant ELF_R_MIPS_16 = 1
constant ELF_R_MIPS_26 = 4
constant ELF_R_MIPS_32 = 2
constant ELF_R_MIPS_64 = 18
constant ELF_R_MIPS_ADD_IMMEDIATE = 34
constant ELF_R_MIPS_CALL16 = 11
constant ELF_R_MIPS_CALL_HI16 = 30
constant ELF_R_MIPS_CALL_LO16 = 31
constant ELF_R_MIPS_DELETE = 27
constant ELF_R_MIPS_GOT16 = 9
constant ELF_R_MIPS_GOT_DISP = 19
constant ELF_R_MIPS_GOT_HI16 = 22
constant ELF_R_MIPS_GOT_LO16 = 23
constant ELF_R_MIPS_GOT_OFST = 21
constant ELF_R_MIPS_GOT_PAGE = 20
constant ELF_R_MIPS_GPREL16 = 7
constant ELF_R_MIPS_GPREL32 = 12
constant ELF_R_MIPS_HI16 = 5
constant ELF_R_MIPS_HIGHER = 28
constant ELF_R_MIPS_HIGHEST = 29
constant ELF_R_MIPS_INSERT_A = 25
constant ELF_R_MIPS_INSERT_B = 26
constant ELF_R_MIPS_JALR = 37
constant ELF_R_MIPS_LITERAL = 8
constant ELF_R_MIPS_LO16 = 6
constant ELF_R_MIPS_NONE = 0
constant ELF_R_MIPS_PC16 = 10
constant ELF_R_MIPS_PC32 = 248
constant ELF_R_MIPS_PJUMP = 35
constant ELF_R_MIPS_REL16 = 33
constant ELF_R_MIPS_REL32 = 3
constant ELF_R_MIPS_RELGOT = 36
constant ELF_R_MIPS_SCN_DISP = 32
constant ELF_R_MIPS_SHIFT5 = 16
constant ELF_R_MIPS_SHIFT6 = 17
constant ELF_R_MIPS_SUB = 24
constant ELF_R_MIPS_TLS_DTPMOD32 = 38
constant ELF_R_MIPS_TLS_DTPMOD64 = 40
constant ELF_R_MIPS_TLS_DTPREL32 = 39
constant ELF_R_MIPS_TLS_DTPREL64 = 41
constant ELF_R_MIPS_TLS_DTPREL_HI16 = 44
constant ELF_R_MIPS_TLS_DTPREL_LO16 = 45
constant ELF_R_MIPS_TLS_GD = 42
constant ELF_R_MIPS_TLS_GOTTPREL = 46
constant ELF_R_MIPS_TLS_LDM = 43
constant ELF_R_MIPS_TLS_TPREL32 = 47
constant ELF_R_MIPS_TLS_TPREL64 = 48
constant ELF_R_MIPS_TLS_TPREL_HI16 = 49
constant ELF_R_MIPS_TLS_TPREL_LO16 = 50
constant ELF_R_PPC64_ADDR14 = 7
constant ELF_R_PPC64_ADDR14_BRNTAKEN = 9
constant ELF_R_PPC64_ADDR14_BRTAKEN = 8
constant ELF_R_PPC64_ADDR16 = 3
constant ELF_R_PPC64_ADDR16_DS = 56
constant ELF_R_PPC64_ADDR16_HA = 6
constant ELF_R_PPC64_ADDR16_HI = 5
constant ELF_R_PPC64_ADDR16_HIGH = 110
constant ELF_R_PPC64_ADDR16_HIGHA = 111
constant ELF_R_PPC64_ADDR16_HIGHER = 39
constant ELF_R_PPC64_ADDR16_HIGHER34 = 136
constant ELF_R_PPC64_ADDR16_HIGHERA = 40
constant ELF_R_PPC64_ADDR16_HIGHERA34 = 137
constant ELF_R_PPC64_ADDR16_HIGHEST = 41
constant ELF_R_PPC64_ADDR16_HIGHEST34 = 138
constant ELF_R_PPC64_ADDR16_HIGHESTA = 42
constant ELF_R_PPC64_ADDR16_HIGHESTA34 = 139
constant ELF_R_PPC64_ADDR16_LO = 4
constant ELF_R_PPC64_ADDR16_LO_DS = 57
constant ELF_R_PPC64_ADDR24 = 2
constant ELF_R_PPC64_ADDR32 = 1
constant ELF_R_PPC64_ADDR64 = 38
constant ELF_R_PPC64_ADDR64_LOCAL = 117
constant ELF_R_PPC64_COPY = 19
constant ELF_R_PPC64_D28 = 144
constant ELF_R_PPC64_D34 = 128
constant ELF_R_PPC64_D34_HA30 = 131
constant ELF_R_PPC64_D34_HI30 = 130
constant ELF_R_PPC64_D34_LO = 129
constant ELF_R_PPC64_DTPMOD64 = 68
constant ELF_R_PPC64_DTPREL16 = 74
constant ELF_R_PPC64_DTPREL16_DS = 101
constant ELF_R_PPC64_DTPREL16_HA = 77
constant ELF_R_PPC64_DTPREL16_HI = 76
constant ELF_R_PPC64_DTPREL16_HIGH = 114
constant ELF_R_PPC64_DTPREL16_HIGHA = 115
constant ELF_R_PPC64_DTPREL16_HIGHER = 103
constant ELF_R_PPC64_DTPREL16_HIGHERA = 104
constant ELF_R_PPC64_DTPREL16_HIGHEST = 105
constant ELF_R_PPC64_DTPREL16_HIGHESTA = 106
constant ELF_R_PPC64_DTPREL16_LO = 75
constant ELF_R_PPC64_DTPREL16_LO_DS = 102
constant ELF_R_PPC64_DTPREL34 = 147
constant ELF_R_PPC64_DTPREL64 = 78
constant ELF_R_PPC64_ENTRY = 118
constant ELF_R_PPC64_GLOB_DAT = 20
constant ELF_R_PPC64_GNU_VTENTRY = 254
constant ELF_R_PPC64_GNU_VTINHERIT = 253
constant ELF_R_PPC64_GOT16 = 14
constant ELF_R_PPC64_GOT16_DS = 58
constant ELF_R_PPC64_GOT16_HA = 17
constant ELF_R_PPC64_GOT16_HI = 16
constant ELF_R_PPC64_GOT16_LO = 15
constant ELF_R_PPC64_GOT16_LO_DS = 59
constant ELF_R_PPC64_GOT_DTPREL16_DS = 91
constant ELF_R_PPC64_GOT_DTPREL16_HA = 94
constant ELF_R_PPC64_GOT_DTPREL16_HI = 93
constant ELF_R_PPC64_GOT_DTPREL16_LO_DS = 92
constant ELF_R_PPC64_GOT_DTPREL_PCREL34 = 151
constant ELF_R_PPC64_GOT_PCREL34 = 133
constant ELF_R_PPC64_GOT_TLSGD16 = 79
constant ELF_R_PPC64_GOT_TLSGD16_HA = 82
constant ELF_R_PPC64_GOT_TLSGD16_HI = 81
constant ELF_R_PPC64_GOT_TLSGD16_LO = 80
constant ELF_R_PPC64_GOT_TLSGD_PCREL34 = 148
constant ELF_R_PPC64_GOT_TLSLD16 = 83
constant ELF_R_PPC64_GOT_TLSLD16_HA = 86
constant ELF_R_PPC64_GOT_TLSLD16_HI = 85
constant ELF_R_PPC64_GOT_TLSLD16_LO = 84
constant ELF_R_PPC64_GOT_TLSLD_PCREL34 = 149
constant ELF_R_PPC64_GOT_TPREL16_DS = 87
constant ELF_R_PPC64_GOT_TPREL16_HA = 90
constant ELF_R_PPC64_GOT_TPREL16_HI = 89
constant ELF_R_PPC64_GOT_TPREL16_LO_DS = 88
constant ELF_R_PPC64_GOT_TPREL_PCREL34 = 150
constant ELF_R_PPC64_IRELATIVE = 248
constant ELF_R_PPC64_JMP_IREL = 247
constant ELF_R_PPC64_JMP_SLOT = 21
constant ELF_R_PPC64_NONE = 0
constant ELF_R_PPC64_PCREL28 = 145
constant ELF_R_PPC64_PCREL34 = 132
constant ELF_R_PPC64_PCREL_OPT = 123
constant ELF_R_PPC64_PLT16_HA = 31
constant ELF_R_PPC64_PLT16_HI = 30
constant ELF_R_PPC64_PLT16_LO = 29
constant ELF_R_PPC64_PLT16_LO_DS = 60
constant ELF_R_PPC64_PLT32 = 27
constant ELF_R_PPC64_PLT64 = 45
constant ELF_R_PPC64_PLTCALL = 120
constant ELF_R_PPC64_PLTCALL_NOTOC = 122
constant ELF_R_PPC64_PLTGOT16 = 52
constant ELF_R_PPC64_PLTGOT16_DS = 65
constant ELF_R_PPC64_PLTGOT16_HA = 55
constant ELF_R_PPC64_PLTGOT16_HI = 54
constant ELF_R_PPC64_PLTGOT16_LO = 53
constant ELF_R_PPC64_PLTGOT_LO_DS = 66
constant ELF_R_PPC64_PLTREL32 = 28
constant ELF_R_PPC64_PLTREL64 = 46
constant ELF_R_PPC64_PLTSEQ = 119
constant ELF_R_PPC64_PLTSEQ_NOTOC = 121
constant ELF_R_PPC64_PLT_PCREL34 = 134
constant ELF_R_PPC64_PLT_PCREL34_NOTOC = 135
constant ELF_R_PPC64_REL14 = 11
constant ELF_R_PPC64_REL14_BRNTAKEN = 13
constant ELF_R_PPC64_REL14_BRTAKEN = 12
constant ELF_R_PPC64_REL16 = 249
constant ELF_R_PPC64_REL16DX_HA = 246
constant ELF_R_PPC64_REL16_HA = 252
constant ELF_R_PPC64_REL16_HI = 251
constant ELF_R_PPC64_REL16_HIGH = 240
constant ELF_R_PPC64_REL16_HIGHA = 241
constant ELF_R_PPC64_REL16_HIGHER = 242
constant ELF_R_PPC64_REL16_HIGHER34 = 140
constant ELF_R_PPC64_REL16_HIGHERA = 243
constant ELF_R_PPC64_REL16_HIGHERA34 = 141
constant ELF_R_PPC64_REL16_HIGHEST = 244
constant ELF_R_PPC64_REL16_HIGHEST34 = 142
constant ELF_R_PPC64_REL16_HIGHESTA = 245
constant ELF_R_PPC64_REL16_HIGHESTA34 = 143
constant ELF_R_PPC64_REL16_LO = 250
constant ELF_R_PPC64_REL24 = 10
constant ELF_R_PPC64_REL24_NOTOC = 116
constant ELF_R_PPC64_REL24_P9NOTOC = 124
constant ELF_R_PPC64_REL30 = 37
constant ELF_R_PPC64_REL32 = 26
constant ELF_R_PPC64_REL64 = 44
constant ELF_R_PPC64_RELATIVE = 22
constant ELF_R_PPC64_SECTOFF = 33
constant ELF_R_PPC64_SECTOFF_DS = 61
constant ELF_R_PPC64_SECTOFF_HA = 36
constant ELF_R_PPC64_SECTOFF_HI = 35
constant ELF_R_PPC64_SECTOFF_LO = 34
constant ELF_R_PPC64_SECTOFF_LO_DS = 62
constant ELF_R_PPC64_TLS = 67
constant ELF_R_PPC64_TLSGD = 107
constant ELF_R_PPC64_TLSLD = 108
constant ELF_R_PPC64_TOC = 51
constant ELF_R_PPC64_TOC16 = 47
constant ELF_R_PPC64_TOC16_DS = 63
constant ELF_R_PPC64_TOC16_HA = 50
constant ELF_R_PPC64_TOC16_HI = 49
constant ELF_R_PPC64_TOC16_LO = 48
constant ELF_R_PPC64_TOC16_LO_DS = 64
constant ELF_R_PPC64_TOCSAVE = 109
constant ELF_R_PPC64_TPREL16 = 69
constant ELF_R_PPC64_TPREL16_DS = 95
constant ELF_R_PPC64_TPREL16_HA = 72
constant ELF_R_PPC64_TPREL16_HI = 71
constant ELF_R_PPC64_TPREL16_HIGH = 112
constant ELF_R_PPC64_TPREL16_HIGHA = 113
constant ELF_R_PPC64_TPREL16_HIGHER = 97
constant ELF_R_PPC64_TPREL16_HIGHERA = 98
constant ELF_R_PPC64_TPREL16_HIGHEST = 99
constant ELF_R_PPC64_TPREL16_HIGHESTA = 100
constant ELF_R_PPC64_TPREL16_LO = 70
constant ELF_R_PPC64_TPREL16_LO_DS = 96
constant ELF_R_PPC64_TPREL34 = 146
constant ELF_R_PPC64_TPREL64 = 73
constant ELF_R_PPC64_UADDR16 = 25
constant ELF_R_PPC64_UADDR32 = 24
constant ELF_R_PPC64_UADDR64 = 43
constant ELF_R_PPC_ADDR14 = 7
constant ELF_R_PPC_ADDR14_BRNTAKEN = 9
constant ELF_R_PPC_ADDR14_BRTAKEN = 8
constant ELF_R_PPC_ADDR16 = 3
constant ELF_R_PPC_ADDR16_HA = 6
constant ELF_R_PPC_ADDR16_HI = 5
constant ELF_R_PPC_ADDR16_LO = 4
constant ELF_R_PPC_ADDR24 = 2
constant ELF_R_PPC_ADDR32 = 1
constant ELF_R_PPC_COPY = 19
constant ELF_R_PPC_DTPMOD32 = 68
constant ELF_R_PPC_DTPREL16 = 74
constant ELF_R_PPC_DTPREL16_HA = 77
constant ELF_R_PPC_DTPREL16_HI = 76
constant ELF_R_PPC_DTPREL16_LO = 75
constant ELF_R_PPC_DTPREL32 = 78
constant ELF_R_PPC_EMB_BIT_FLD = 115
constant ELF_R_PPC_EMB_MRKREF = 110
constant ELF_R_PPC_EMB_NADDR16 = 102
constant ELF_R_PPC_EMB_NADDR16_HA = 105
constant ELF_R_PPC_EMB_NADDR16_HI = 104
constant ELF_R_PPC_EMB_NADDR16_LO = 103
constant ELF_R_PPC_EMB_NADDR32 = 101
constant ELF_R_PPC_EMB_RELSDA = 116
constant ELF_R_PPC_EMB_RELSEC16 = 111
constant ELF_R_PPC_EMB_RELST_HA = 114
constant ELF_R_PPC_EMB_RELST_HI = 113
constant ELF_R_PPC_EMB_RELST_LO = 112
constant ELF_R_PPC_EMB_SDA21 = 109
constant ELF_R_PPC_EMB_SDA2I16 = 107
constant ELF_R_PPC_EMB_SDA2REL = 108
constant ELF_R_PPC_EMB_SDAI16 = 106
constant ELF_R_PPC_GLOB_DAT = 20
constant ELF_R_PPC_GOT16 = 14
constant ELF_R_PPC_GOT16_HA = 17
constant ELF_R_PPC_GOT16_HI = 16
constant ELF_R_PPC_GOT16_LO = 15
constant ELF_R_PPC_GOT_TLSGD16 = 79
constant ELF_R_PPC_GOT_TLSGD16_HA = 82
constant ELF_R_PPC_GOT_TLSGD16_HI = 81
constant ELF_R_PPC_GOT_TLSGD16_LO = 80
constant ELF_R_PPC_GOT_TLSLD16 = 83
constant ELF_R_PPC_GOT_TLSLD16_HA = 86
constant ELF_R_PPC_GOT_TLSLD16_HI = 85
constant ELF_R_PPC_GOT_TLSLD16_LO = 84
constant ELF_R_PPC_GOT_TPREL16 = 87
constant ELF_R_PPC_GOT_TPREL16_HA = 90
constant ELF_R_PPC_GOT_TPREL16_HI = 89
constant ELF_R_PPC_GOT_TPREL16_LO = 88
constant ELF_R_PPC_JMP_SLOT = 21
constant ELF_R_PPC_LOCAL24PC = 23
constant ELF_R_PPC_NONE = 0
constant ELF_R_PPC_PLT16_HA = 31
constant ELF_R_PPC_PLT16_HI = 30
constant ELF_R_PPC_PLT16_LO = 29
constant ELF_R_PPC_PLT32 = 27
constant ELF_R_PPC_PLTREL24 = 18
constant ELF_R_PPC_PLTREL32 = 28
constant ELF_R_PPC_REL14 = 11
constant ELF_R_PPC_REL14_BRNTAKEN = 13
constant ELF_R_PPC_REL14_BRTAKEN = 12
constant ELF_R_PPC_REL24 = 10
constant ELF_R_PPC_REL32 = 26
constant ELF_R_PPC_RELATIVE = 22
constant ELF_R_PPC_SDAREL16 = 32
constant ELF_R_PPC_SECTOFF = 33
constant ELF_R_PPC_SECTOFF_HA = 36
constant ELF_R_PPC_SECTOFF_HI = 35
constant ELF_R_PPC_SECTOFF_LO = 34
constant ELF_R_PPC_TLS = 67
constant ELF_R_PPC_TPREL16 = 69
constant ELF_R_PPC_TPREL16_HA = 72
constant ELF_R_PPC_TPREL16_HI = 71
constant ELF_R_PPC_TPREL16_LO = 70
constant ELF_R_PPC_TPREL32 = 73
constant ELF_R_PPC_UADDR16 = 25
constant ELF_R_PPC_UADDR32 = 24
constant ELF_R_RISCV_32 = 1
constant ELF_R_RISCV_32_PCREL = 57
constant ELF_R_RISCV_64 = 2
constant ELF_R_RISCV_ADD16 = 34
constant ELF_R_RISCV_ADD32 = 35
constant ELF_R_RISCV_ADD64 = 36
constant ELF_R_RISCV_ADD8 = 33
constant ELF_R_RISCV_ALIGN = 43
constant ELF_R_RISCV_BRANCH = 16
constant ELF_R_RISCV_CALL = 18
constant ELF_R_RISCV_CALL_PLT = 19
constant ELF_R_RISCV_COPY = 4
constant ELF_R_RISCV_GNU_VTENTRY = 42
constant ELF_R_RISCV_GNU_VTINHERIT = 41
constant ELF_R_RISCV_GOT_HI20 = 20
constant ELF_R_RISCV_GPREL_I = 47
constant ELF_R_RISCV_GPREL_S = 48
constant ELF_R_RISCV_HI20 = 26
constant ELF_R_RISCV_JAL = 17
constant ELF_R_RISCV_JUMP_SLOT = 5
constant ELF_R_RISCV_LO12_I = 27
constant ELF_R_RISCV_LO12_S = 28
constant ELF_R_RISCV_NONE = 0
constant ELF_R_RISCV_PCREL_HI20 = 23
constant ELF_R_RISCV_PCREL_LO12_I = 24
constant ELF_R_RISCV_PCREL_LO12_S = 25
constant ELF_R_RISCV_RELATIVE = 3
constant ELF_R_RISCV_RELAX = 51
constant ELF_R_RISCV_RVC_BRANCH = 44
constant ELF_R_RISCV_RVC_JUMP = 45
constant ELF_R_RISCV_RVC_LUI = 46
constant ELF_R_RISCV_SET16 = 55
constant ELF_R_RISCV_SET32 = 56
constant ELF_R_RISCV_SET6 = 53
constant ELF_R_RISCV_SET8 = 54
constant ELF_R_RISCV_SUB16 = 38
constant ELF_R_RISCV_SUB32 = 39
constant ELF_R_RISCV_SUB6 = 52
constant ELF_R_RISCV_SUB64 = 40
constant ELF_R_RISCV_SUB8 = 37
constant ELF_R_RISCV_TLS_DTPMOD32 = 6
constant ELF_R_RISCV_TLS_DTPMOD64 = 7
constant ELF_R_RISCV_TLS_DTPREL32 = 8
constant ELF_R_RISCV_TLS_DTPREL64 = 9
constant ELF_R_RISCV_TLS_GD_HI20 = 22
constant ELF_R_RISCV_TLS_GOT_HI20 = 21
constant ELF_R_RISCV_TLS_TPREL32 = 10
constant ELF_R_RISCV_TLS_TPREL64 = 11
constant ELF_R_RISCV_TPREL_ADD = 32
constant ELF_R_RISCV_TPREL_HI20 = 29
constant ELF_R_RISCV_TPREL_I = 49
constant ELF_R_RISCV_TPREL_LO12_I = 30
constant ELF_R_RISCV_TPREL_LO12_S = 31
constant ELF_R_RISCV_TPREL_S = 50
constant ELF_R_SPARC_10 = 30
constant ELF_R_SPARC_11 = 31
constant ELF_R_SPARC_13 = 11
constant ELF_R_SPARC_16 = 2
constant ELF_R_SPARC_22 = 10
constant ELF_R_SPARC_32 = 3
constant ELF_R_SPARC_5 = 44
constant ELF_R_SPARC_6 = 45
constant ELF_R_SPARC_64 = 32
constant ELF_R_SPARC_7 = 43
constant ELF_R_SPARC_8 = 1
constant ELF_R_SPARC_COPY = 19
constant ELF_R_SPARC_DISP16 = 5
constant ELF_R_SPARC_DISP32 = 6
constant ELF_R_SPARC_DISP64 = 46
constant ELF_R_SPARC_DISP8 = 4
constant ELF_R_SPARC_GLOB_DAT = 20
constant ELF_R_SPARC_GLOB_JMP = 42
constant ELF_R_SPARC_GOT10 = 13
constant ELF_R_SPARC_GOT13 = 14
constant ELF_R_SPARC_GOT22 = 15
constant ELF_R_SPARC_H44 = 50
constant ELF_R_SPARC_HH22 = 34
constant ELF_R_SPARC_HI22 = 9
constant ELF_R_SPARC_HIPLT22 = 25
constant ELF_R_SPARC_HIX22 = 48
constant ELF_R_SPARC_HM10 = 35
constant ELF_R_SPARC_JMP_SLOT = 21
constant ELF_R_SPARC_L44 = 52
constant ELF_R_SPARC_LM22 = 36
constant ELF_R_SPARC_LO10 = 12
constant ELF_R_SPARC_LOPLT10 = 26
constant ELF_R_SPARC_LOX10 = 49
constant ELF_R_SPARC_M44 = 51
constant ELF_R_SPARC_NONE = 0
constant ELF_R_SPARC_OLO10 = 33
constant ELF_R_SPARC_PC10 = 16
constant ELF_R_SPARC_PC22 = 17
constant ELF_R_SPARC_PCPLT10 = 29
constant ELF_R_SPARC_PCPLT22 = 28
constant ELF_R_SPARC_PCPLT32 = 27
constant ELF_R_SPARC_PC_HH22 = 37
constant ELF_R_SPARC_PC_HM10 = 38
constant ELF_R_SPARC_PC_LM22 = 39
constant ELF_R_SPARC_PLT32 = 24
constant ELF_R_SPARC_PLT64 = 47
constant ELF_R_SPARC_REGISTER = 53
constant ELF_R_SPARC_RELATIVE = 22
constant ELF_R_SPARC_UA16 = 55
constant ELF_R_SPARC_UA32 = 23
constant ELF_R_SPARC_UA64 = 54
constant ELF_R_SPARC_WDISP16 = 40
constant ELF_R_SPARC_WDISP19 = 41
constant ELF_R_SPARC_WDISP22 = 8
constant ELF_R_SPARC_WDISP30 = 7
constant ELF_R_SPARC_WPLT30 = 18
constant ELF_R_X86_64_16 = 12
constant ELF_R_X86_64_32 = 10
constant ELF_R_X86_64_32S = 11
constant ELF_R_X86_64_64 = 1
constant ELF_R_X86_64_8 = 14
constant ELF_R_X86_64_COPY = 5
constant ELF_R_X86_64_DTPMOD64 = 16
constant ELF_R_X86_64_DTPOFF32 = 21
constant ELF_R_X86_64_DTPOFF64 = 17
constant ELF_R_X86_64_GLOB_DAT = 6
constant ELF_R_X86_64_GOT32 = 3
constant ELF_R_X86_64_GOT64 = 27
constant ELF_R_X86_64_GOTOFF64 = 25
constant ELF_R_X86_64_GOTPC32 = 26
constant ELF_R_X86_64_GOTPC32_TLSDESC = 34
constant ELF_R_X86_64_GOTPC64 = 29
constant ELF_R_X86_64_GOTPCREL = 9
constant ELF_R_X86_64_GOTPCREL64 = 28
constant ELF_R_X86_64_GOTPCRELX = 41
constant ELF_R_X86_64_GOTPLT64 = 30
constant ELF_R_X86_64_GOTTPOFF = 22
constant ELF_R_X86_64_IRELATIVE = 37
constant ELF_R_X86_64_JMP_SLOT = 7
constant ELF_R_X86_64_NONE = 0
constant ELF_R_X86_64_PC16 = 13
constant ELF_R_X86_64_PC32 = 2
constant ELF_R_X86_64_PC32_BND = 39
constant ELF_R_X86_64_PC64 = 24
constant ELF_R_X86_64_PC8 = 15
constant ELF_R_X86_64_PLT32 = 4
constant ELF_R_X86_64_PLT32_BND = 40
constant ELF_R_X86_64_PLTOFF64 = 31
constant ELF_R_X86_64_RELATIVE = 8
constant ELF_R_X86_64_RELATIVE64 = 38
constant ELF_R_X86_64_REX_GOTPCRELX = 42
constant ELF_R_X86_64_SIZE32 = 32
constant ELF_R_X86_64_SIZE64 = 33
constant ELF_R_X86_64_TLSDESC = 36
constant ELF_R_X86_64_TLSDESC_CALL = 35
constant ELF_R_X86_64_TLSGD = 19
constant ELF_R_X86_64_TLSLD = 20
constant ELF_R_X86_64_TPOFF32 = 23
constant ELF_R_X86_64_TPOFF64 = 18
constant ELF_SHF_ALLOC = 2
constant ELF_SHF_COMPRESSED = 2048
constant ELF_SHF_EXECINSTR = 4
constant ELF_SHF_GROUP = 512
constant ELF_SHF_INFO_LINK = 64
constant ELF_SHF_LINK_ORDER = 128
constant ELF_SHF_MASKOS = 267386880
constant ELF_SHF_MASKPROC = 4026531840
constant ELF_SHF_MERGE = 16
constant ELF_SHF_OS_NONCONFORMING = 256
constant ELF_SHF_STRINGS = 32
constant ELF_SHF_TLS = 1024
constant ELF_SHF_WRITE = 1
constant ELF_SHN_ABS = 65521
constant ELF_SHN_COMMON = 65522
constant ELF_SHN_HIOS = 65343
constant ELF_SHN_HIPROC = 65311
constant ELF_SHN_HIRESERVE = 65535
constant ELF_SHN_LOOS = 65312
constant ELF_SHN_LOPROC = 65280
constant ELF_SHN_LORESERVE = 65280
constant ELF_SHN_UNDEF = 0
constant ELF_SHN_XINDEX = 65535
constant ELF_SHT_DYNAMIC = 6
constant ELF_SHT_DYNSYM = 11
constant ELF_SHT_FINI_ARRAY = 15
constant ELF_SHT_GNU_ATTRIBUTES = 1879048181
constant ELF_SHT_GNU_HASH = 1879048182
constant ELF_SHT_GNU_LIBLIST = 1879048183
constant ELF_SHT_GNU_VERDEF = 1879048189
constant ELF_SHT_GNU_VERNEED = 1879048190
constant ELF_SHT_GNU_VERSYM = 1879048191
constant ELF_SHT_GROUP = 17
constant ELF_SHT_HASH = 5
constant ELF_SHT_HIOS = 1879048191
constant ELF_SHT_HIPROC = 2147483647
constant ELF_SHT_HIUSER = 4294967295
constant ELF_SHT_INIT_ARRAY = 14
constant ELF_SHT_LOOS = 1610612736
constant ELF_SHT_LOPROC = 1879048192
constant ELF_SHT_LOUSER = 2147483648
constant ELF_SHT_MIPS_ABIFLAGS = 1879048234
constant ELF_SHT_NOBITS = 8
constant ELF_SHT_NOTE = 7
constant ELF_SHT_NULL = 0
constant ELF_SHT_PREINIT_ARRAY = 16
constant ELF_SHT_PROGBITS = 1
constant ELF_SHT_REL = 9
constant ELF_SHT_RELA = 4
constant ELF_SHT_RISCV_ATTRIBUTES = 1879048195
constant ELF_SHT_SHLIB = 10
constant ELF_SHT_STRTAB = 3
constant ELF_SHT_SYMTAB = 2
constant ELF_SHT_SYMTAB_SHNDX = 18
constant ELF_STB_GLOBAL = 1
constant ELF_STB_HIOS = 12
constant ELF_STB_HIPROC = 15
constant ELF_STB_LOCAL = 0
constant ELF_STB_LOOS = 10
constant ELF_STB_LOPROC = 13
constant ELF_STB_WEAK = 2
constant ELF_STT_COMMON = 5
constant ELF_STT_FILE = 4
constant ELF_STT_FUNC = 2
constant ELF_STT_GNU_IFUNC = 10
constant ELF_STT_HIOS = 12
constant ELF_STT_HIPROC = 15
constant ELF_STT_LOOS = 10
constant ELF_STT_LOPROC = 13
constant ELF_STT_NOTYPE = 0
constant ELF_STT_OBJECT = 1
constant ELF_STT_RELC = 8
constant ELF_STT_SECTION = 3
constant ELF_STT_SRELC = 9
constant ELF_STT_TLS = 6
constant ELF_STV_DEFAULT = 0
constant ELF_STV_HIDDEN = 2
constant ELF_STV_INTERNAL = 1
constant ELF_STV_PROTECTED = 3
constant ELF_SYM32SIZE = 16
constant ELF_SYM64SIZE = 24
constant ELF_VER_FLG_BASE = 1
constant ELF_VER_FLG_INFO = 4
constant ELF_VER_FLG_WEAK = 2

// ---- Go debug/elf File/Prog method counterparts ----

record ElfDwarfData {
    sections: [ElfSection],
}



function elf_format_error_string(e: ElfFormatError) -> string {
    return e.message
}

function elf_file_dwarf(file: ElfFile) -> Result<ElfDwarfData, Error> {
    let mutable sections: [ElfSection] = []
    let mutable i = 0
    while i < file.sections.length() {
        let name = file.sections[i].raw_name
        if name == ".debug_info" or name == ".debug_abbrev" or name == ".debug_str" or name == ".debug_line" or name == ".debug_line_str" or name == ".debug_ranges" or name == ".debug_rnglists" or name == ".debug_loc" or name == ".debug_loclists" or name == ".debug_aranges" or name == ".debug_frame" or name == ".debug_str_offsets" or name == ".debug_addr" then {
            sections.push(file.sections[i])
        }
        i += 1
    }
    return Result.ok(value: ElfDwarfData(sections: sections))
}

function elf_dwarf_section(dwarf: ElfDwarfData, name: string) -> Option<ElfSection> {
    let mutable i = 0
    while i < dwarf.sections.length() {
        if dwarf.sections[i].raw_name == name then {
            return Option.some(value: dwarf.sections[i])
        }
        i += 1
    }
    return Option.none
}

function elf_dwarf_info(dwarf: ElfDwarfData) -> Result<Bytes, Error> {
    when elf_dwarf_section(dwarf, ".debug_info") is {
        Option.some(value: section) => { return elf_section_data(section) }
        Option.none => { return Result.error(problem: elf_data_error("elf: no .debug_info section")) }
    }
}

function elf_prog_open(prog: ElfProg) -> Result<Bytes, Error> {
    return Result.ok(value: prog.data)
}

function elf_prog_read_at(prog: ElfProg, offset: integer, length: integer) -> Result<Bytes, Error> {
    if offset < 0 or length < 0 or offset > bytes.length(prog.data) then {
        return Result.error(problem: elf_data_error("elf: program read out of bounds"))
    }
    let mutable end = offset + length
    if end > bytes.length(prog.data) then { end = bytes.length(prog.data) }
    return Result.ok(value: bytes.slice(prog.data, offset, end))
}

function elf_file_dyn_string(file: ElfFile, tag: integer) -> Result<[string], Error> {
    let values = elf_file_dynamic_tags(file, tag)
    return values
}

function elf_file_dyn_value(file: ElfFile, tag: integer) -> Result<integer, Error> {
    let entries = elf_dynamic_entries(file)
    when entries is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: list) => {
            let mutable i = 0
            while i < list.length() {
                let (entry_tag, entry_value) = list[i]
                if entry_tag == tag then { return Result.ok(value: entry_value) }
                i += 1
            }
            return Result.error(problem: elf_not_found("elf: dynamic tag not found"))
        }
    }
}

function elf_file_dynamic_version_needs(file: ElfFile) -> Result<[string], Error> {
    return elf_file_dyn_string(file, 1)
}

function elf_file_dynamic_versions(file: ElfFile) -> Result<[string], Error> {
    let verdef = elf_file_section_by_type(file, 0x6ffffffe)
    when verdef is {
        Option.some(value: section) => {
            let data = elf_section_data(section)
            when data is {
                Result.ok(value: raw) => {
                    let mutable out: [string] = []
                    let strtab_section = elf_file_section(file, ".dynstr")
                    when strtab_section is {
                        Result.ok(value: str) => {
                            let strdata = elf_section_data(str)
                            when strdata is {
                                Result.ok(value: strings_data) => {
                                    // parse version definitions minimal: names at offsets
                                    let mutable i = 0
                                    while i + 8 <= bytes.length(raw) {
                                        let vd_ndx = (raw[i] & 255) | ((raw[i + 2] & 255) << 8)
                                        let vd_cnt = (raw[i + 4] & 255)
                                        i += 20
                                        let mutable k = 0
                                        while k < vd_cnt and i + 8 <= bytes.length(raw) {
                                            let offset = elf_u32(raw, i + 4, file.little_endian)
                                            if offset < bytes.length(strings_data) then {
                                                let mutable end = offset
                                                while end < bytes.length(strings_data) and (_runtime_bytes_get(strings_data, end) & 255) != 0 {
                                                    end += 1
                                                }
                                                when bytes.to_string(bytes.slice(strings_data, offset, end)) is {
                                                    Result.ok(value: name) => { out.push(name) }
                                                    Result.error(problem: ignored) => { }
                                                }
                                            }
                                            i += 8
                                            k += 1
                                        }
                                    }
                                    return Result.ok(value: out)
                                }
                                Result.error(problem: e) => { return Result.error(problem: e) }
                            }
                        }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Option.none => {
            let mutable out: [string] = []
            return Result.ok(value: out)
        }
    }
}

function elf_dynamic_entries(file: ElfFile) -> Result<[(integer, integer)], Error> {
    let section = elf_file_section_by_type(file, 6)
    when section is {
        Option.some(value: sec) => {
            let data = elf_section_data(sec)
            when data is {
                Result.ok(value: raw) => {
                    let mutable out: [(integer, integer)] = []
                    let mutable entry_size = 8
                    if file.is_64 then { entry_size = 16 }
                    if sec.section_header.entsize > 0 then {
                        if sec.section_header.entsize < entry_size then {
                            return Result.error(problem: elf_data_error("elf: dynamic entry size too small"))
                        }
                        entry_size = sec.section_header.entsize
                    }
                    if bytes.length(raw) % entry_size != 0 then {
                        return Result.error(problem: elf_data_error("elf: dynamic table is misaligned"))
                    }
                    let little = file.little_endian
                    let mutable i = 0
                    while i + entry_size <= bytes.length(raw) {
                        let mutable tag = 0
                        let mutable value = 0
                        if file.is_64 then {
                            tag = elf_u64(raw, i, little)
                            value = elf_u64(raw, i + 8, little)
                        } else {
                            tag = elf_u32(raw, i, little)
                            value = elf_u32(raw, i + 4, little)
                        }
                        out.push((tag, value))
                        i += entry_size
                    }
                    return Result.ok(value: out)
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Option.none => {
            let mutable out: [(integer, integer)] = []
            return Result.ok(value: out)
        }
    }
}

function elf_file_dynamic_tags(file: ElfFile, tag: integer) -> Result<[string], Error> {
    let entries = elf_dynamic_entries(file)
    when entries is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: list) => {
            let mutable out: [string] = []
            let strtab = elf_file_section(file, ".dynstr")
            when strtab is {
                Result.error(problem: ignored) => { return Result.ok(value: out) }
                Result.ok(value: strsec) => {
                    let strdata = elf_section_data(strsec)
                    when strdata is {
                        Result.ok(value: strings_data) => {
                            let mutable i = 0
                            while i < list.length() {
                                let (entry_tag, entry_value) = list[i]
                                if entry_tag == tag and entry_value < bytes.length(strings_data) then {
                                    let mutable end = entry_value
                                    while end < bytes.length(strings_data) and (_runtime_bytes_get(strings_data, end) & 255) != 0 {
                                        end += 1
                                    }
                                    when bytes.to_string(bytes.slice(strings_data, entry_value, end)) is {
                                        Result.ok(value: name) => { out.push(name) }
                                        Result.error(problem: ignored) => { }
                                    }
                                }
                                i += 1
                            }
                            return Result.ok(value: out)
                        }
                        Result.error(problem: ignored) => { return Result.ok(value: out) }
                    }
                }
            }
        }
    }
}

function elf_version_index_index(version: integer) -> integer {
    return version & 0x7fff
}

function elf_version_index_is_hidden(version: integer) -> boolean {
    return (version & 0x8000) != 0
}

function elf_section_index_string(index: integer) -> string {
    if index == 0 then { return "" }
    return "SHN_" + string(index)
}

// ---- Relocation type String/GoString capability ----
// Relocation numbers overlap numerically across architectures, so the module
// provides string tables per relocation type value and a combined helper;
// the mapping uses the architecture-specific tables below.

function elf_reloc_string(arch: string, reloc: integer) -> string {
    if arch == "386" then {
        if reloc == 0 then { return "R_386_NONE" }
        if reloc == 1 then { return "R_386_32" }
        if reloc == 2 then { return "R_386_PC32" }
        if reloc == 3 then { return "R_386_GOT32" }
        if reloc == 4 then { return "R_386_PLT32" }
        if reloc == 5 then { return "R_386_COPY" }
        if reloc == 6 then { return "R_386_GLOB_DAT" }
        if reloc == 7 then { return "R_386_JMP_SLOT" }
        if reloc == 8 then { return "R_386_RELATIVE" }
        if reloc == 9 then { return "R_386_GOTOFF" }
        if reloc == 10 then { return "R_386_GOTPC" }
        return "R_386(" + string(reloc) + ")"
    }
    if arch == "x86_64" then {
        if reloc == 0 then { return "R_X86_64_NONE" }
        if reloc == 1 then { return "R_X86_64_64" }
        if reloc == 2 then { return "R_X86_64_PC32" }
        if reloc == 3 then { return "R_X86_64_GOT32" }
        if reloc == 4 then { return "R_X86_64_PLT32" }
        if reloc == 5 then { return "R_X86_64_COPY" }
        if reloc == 6 then { return "R_X86_64_GLOB_DAT" }
        if reloc == 7 then { return "R_X86_64_JUMP_SLOT" }
        if reloc == 8 then { return "R_X86_64_RELATIVE" }
        if reloc == 9 then { return "R_X86_64_GOTPCREL" }
        if reloc == 10 then { return "R_X86_64_32" }
        if reloc == 11 then { return "R_X86_64_32S" }
        return "R_X86_64(" + string(reloc) + ")"
    }
    if arch == "arm" then {
        if reloc == 0 then { return "R_ARM_NONE" }
        if reloc == 1 then { return "R_ARM_PC24" }
        if reloc == 2 then { return "R_ARM_ABS32" }
        if reloc == 3 then { return "R_ARM_REL32" }
        if reloc == 28 then { return "R_ARM_CALL" }
        if reloc == 29 then { return "R_ARM_JUMP24" }
        return "R_ARM(" + string(reloc) + ")"
    }
    if arch == "arm64" then {
        if reloc == 0 then { return "R_AARCH64_NONE" }
        if reloc == 257 then { return "R_AARCH64_ABS64" }
        if reloc == 258 then { return "R_AARCH64_ABS32" }
        if reloc == 282 then { return "R_AARCH64_JUMP26" }
        if reloc == 283 then { return "R_AARCH64_CALL26" }
        if reloc == 1024 then { return "R_AARCH64_COPY" }
        if reloc == 1025 then { return "R_AARCH64_GLOB_DAT" }
        if reloc == 1026 then { return "R_AARCH64_JUMP_SLOT" }
        if reloc == 1027 then { return "R_AARCH64_RELATIVE" }
        return "R_AARCH64(" + string(reloc) + ")"
    }
    if arch == "riscv64" then {
        if reloc == 0 then { return "R_RISCV_NONE" }
        if reloc == 1 then { return "R_RISCV_32" }
        if reloc == 2 then { return "R_RISCV_64" }
        if reloc == 3 then { return "R_RISCV_RELATIVE" }
        if reloc == 4 then { return "R_RISCV_COPY" }
        if reloc == 5 then { return "R_RISCV_JUMP_SLOT" }
        return "R_RISCV(" + string(reloc) + ")"
    }
    if arch == "ppc64" or arch == "ppc64le" then {
        if reloc == 0 then { return "R_PPC64_NONE" }
        if reloc == 1 then { return "R_PPC64_ADDR32" }
        if reloc == 38 then { return "R_PPC64_ADDR64" }
        if reloc == 21 then { return "R_PPC64_REL24" }
        return "R_PPC64(" + string(reloc) + ")"
    }
    if arch == "s390x" then {
        if reloc == 0 then { return "R_390_NONE" }
        if reloc == 1 then { return "R_390_8" }
        if reloc == 4 then { return "R_390_32" }
        if reloc == 10 then { return "R_390_64" }
        return "R_390(" + string(reloc) + ")"
    }
    if arch == "mips" then {
        if reloc == 0 then { return "R_MIPS_NONE" }
        if reloc == 1 then { return "R_MIPS_16" }
        if reloc == 2 then { return "R_MIPS_32" }
        if reloc == 3 then { return "R_MIPS_REL32" }
        return "R_MIPS(" + string(reloc) + ")"
    }
    if arch == "larch" then {
        if reloc == 0 then { return "R_LARCH_NONE" }
        if reloc == 1 then { return "R_LARCH_32" }
        if reloc == 2 then { return "R_LARCH_64" }
        return "R_LARCH(" + string(reloc) + ")"
    }
    if arch == "sparc" then {
        if reloc == 0 then { return "R_SPARC_NONE" }
        if reloc == 1 then { return "R_SPARC_8" }
        if reloc == 2 then { return "R_SPARC_16" }
        if reloc == 3 then { return "R_SPARC_32" }
        return "R_SPARC(" + string(reloc) + ")"
    }
    if arch == "alpha" then {
        if reloc == 0 then { return "R_ALPHA_NONE" }
        return "R_ALPHA(" + string(reloc) + ")"
    }
    return "R(" + string(reloc) + ")"
}

// ---- Binary notes, SysV/GNU hash tables and relocation tables ----

record ElfNote {
    name: string,
    note_type: integer,
    desc: Bytes,
}

function elf_align4(value: integer) -> integer {
    if value <= 0 then { return 0 }
    let rem = value % 4
    if rem == 0 then { return value }
    return value + (4 - rem)
}

function elf_parse_notes(data: Bytes, little: boolean) -> Result<[ElfNote], Error> {
    let total = bytes.length(data)
    let mutable out: [ElfNote] = []
    let mutable pos = 0
    while pos < total {
        if pos + 12 > total then {
            return Result.error(problem: elf_data_error("elf: truncated note header"))
        }
        let namesz = elf_u32(data, pos, little)
        let descsz = elf_u32(data, pos + 4, little)
        let note_type = elf_u32(data, pos + 8, little)
        if namesz < 0 or descsz < 0 then {
            return Result.error(problem: elf_data_error("elf: invalid note size"))
        }
        let name_start = pos + 12
        if namesz > total - name_start then {
            return Result.error(problem: elf_data_error("elf: note name out of range"))
        }
        let mutable name_len = namesz
        if name_len > 0 and elf_u8(data, name_start + name_len - 1) == 0 then {
            name_len -= 1
        }
        let mutable note_name = ""
        when bytes.to_string(bytes.slice(data, name_start, name_start + name_len)) is {
            Result.ok(value: text) => { note_name = text }
            Result.error(problem: ignored) => {
                return Result.error(problem: elf_data_error("elf: note name is not valid UTF-8"))
            }
        }
        let desc_start = pos + 12 + elf_align4(namesz)
        if desc_start < name_start or desc_start > total or descsz > total - desc_start then {
            return Result.error(problem: elf_data_error("elf: note descriptor out of range"))
        }
        let desc = bytes.slice(data, desc_start, desc_start + descsz)
        out.push(ElfNote(name: note_name, note_type: note_type, desc: desc))
        let next = desc_start + elf_align4(descsz)
        if next <= pos or next > total then {
            return Result.error(problem: elf_data_error("elf: truncated note padding"))
        }
        pos = next
    }
    return Result.ok(value: out)
}

function elf_file_notes(file: ElfFile) -> Result<[ElfNote], Error> {
    let mutable out: [ElfNote] = []
    let mutable i = 0
    while i < file.sections.length() {
        let sec = file.sections[i]
        if sec.section_header.type_value == 7 then {
            when elf_section_data(sec) is {
                Result.ok(value: raw) => {
                    when elf_parse_notes(raw, file.little_endian) is {
                        Result.ok(value: notes) => {
                            let mutable j = 0
                            while j < notes.length() {
                                out.push(notes[j])
                                j += 1
                            }
                        }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        i += 1
    }
    return Result.ok(value: out)
}

record ElfSysvHash {
    nbucket: integer,
    nchain: integer,
    buckets: [integer],
    chains: [integer],
}

function elf_hash(name: string) -> integer {
    let mutable h = 0
    let mutable i = 0
    while i < name.length() {
        h = ((h << 4) + (name[i] as integer)) & 0xffffffff
        let g = h & 0xf0000000
        if g != 0 then {
            h = h ^ (g >> 24)
            h = h & 0x0fffffff
        }
        i += 1
    }
    return h
}

function elf_parse_sysv_hash(data: Bytes, little: boolean) -> Result<ElfSysvHash, Error> {
    let total = bytes.length(data)
    if total < 8 then {
        return Result.error(problem: elf_data_error("elf: sysv hash header too short"))
    }
    let nbucket = elf_u32(data, 0, little)
    let nchain = elf_u32(data, 4, little)
    if nbucket <= 0 or nchain <= 0 then {
        return Result.error(problem: elf_data_error("elf: empty sysv hash table"))
    }
    if nbucket > (total - 8) / 4 then {
        return Result.error(problem: elf_data_error("elf: sysv hash buckets out of range"))
    }
    let buckets_bytes = nbucket * 4
    if nchain > (total - 8 - buckets_bytes) / 4 then {
        return Result.error(problem: elf_data_error("elf: sysv hash chains out of range"))
    }
    let mutable buckets: [integer] = []
    let mutable chains: [integer] = []
    let mutable i = 0
    while i < nbucket {
        buckets.push(elf_u32(data, 8 + i * 4, little))
        i += 1
    }
    let chain_base = 8 + buckets_bytes
    i = 0
    while i < nchain {
        chains.push(elf_u32(data, chain_base + i * 4, little))
        i += 1
    }
    return Result.ok(value: ElfSysvHash(nbucket: nbucket, nchain: nchain, buckets: buckets, chains: chains))
}

function elf_sysv_hash_lookup(table: ElfSysvHash, name: string, names: [string]) -> Option<integer> {
    if table.nbucket <= 0 or table.nchain <= 0 then { return Option.none }
    let h = elf_hash(name)
    let mutable index = table.buckets[h % table.nbucket]
    let mutable steps = 0
    while steps < table.nchain {
        if index <= 0 or index >= table.nchain then { return Option.none }
        if index < names.length() and names[index] == name then {
            return Option.some(value: index)
        }
        index = table.chains[index]
        steps += 1
    }
    return Option.none
}

record ElfGnuHash {
    nbucket: integer,
    symoffset: integer,
    bloom_size: integer,
    bloom_shift: integer,
    is_64: boolean,
    bloom: [integer],
    buckets: [integer],
    chains: [integer],
}

function elf_parse_gnu_hash(data: Bytes, is64: boolean, little: boolean) -> Result<ElfGnuHash, Error> {
    let total = bytes.length(data)
    if total < 16 then {
        return Result.error(problem: elf_data_error("elf: gnu hash header too short"))
    }
    let nbucket = elf_u32(data, 0, little)
    let symoffset = elf_u32(data, 4, little)
    let bloom_size = elf_u32(data, 8, little)
    let bloom_shift = elf_u32(data, 12, little)
    if nbucket <= 0 or bloom_size <= 0 then {
        return Result.error(problem: elf_data_error("elf: empty gnu hash table"))
    }
    if bloom_shift >= 64 then {
        return Result.error(problem: elf_data_error("elf: gnu hash bloom shift out of range"))
    }
    let mutable word_size = 4
    if is64 then { word_size = 8 }
    let mutable offset = 16
    if bloom_size > (total - offset) / word_size then {
        return Result.error(problem: elf_data_error("elf: gnu hash bloom filter out of range"))
    }
    let mutable bloom: [integer] = []
    let mutable i = 0
    while i < bloom_size {
        if is64 then {
            bloom.push(elf_u64(data, offset + i * word_size, little))
        } else {
            bloom.push(elf_u32(data, offset + i * word_size, little))
        }
        i += 1
    }
    offset += bloom_size * word_size
    if nbucket > (total - offset) / 4 then {
        return Result.error(problem: elf_data_error("elf: gnu hash buckets out of range"))
    }
    let mutable buckets: [integer] = []
    i = 0
    while i < nbucket {
        buckets.push(elf_u32(data, offset + i * 4, little))
        i += 1
    }
    offset += nbucket * 4
    let remaining = total - offset
    if remaining <= 0 or remaining % 4 != 0 then {
        return Result.error(problem: elf_data_error("elf: gnu hash chains out of range"))
    }
    let chain_count = remaining / 4
    let mutable chains: [integer] = []
    i = 0
    while i < chain_count {
        chains.push(elf_u32(data, offset + i * 4, little))
        i += 1
    }
    return Result.ok(value: ElfGnuHash(
        nbucket: nbucket, symoffset: symoffset, bloom_size: bloom_size,
        bloom_shift: bloom_shift, is_64: is64, bloom: bloom,
        buckets: buckets, chains: chains))
}

function elf_gnu_hash(name: string) -> integer {
    let mutable h = 5381
    let mutable i = 0
    while i < name.length() {
        h = ((h * 33) + ((name[i] as integer) & 255)) & 0xffffffff
        i += 1
    }
    return h
}

function elf_gnu_hash_lookup(table: ElfGnuHash, name: string, names: [string]) -> Option<integer> {
    if table.nbucket <= 0 or table.bloom_size <= 0 then { return Option.none }
    let h = elf_gnu_hash(name)
    let mutable bits = 32
    if table.is_64 then { bits = 64 }
    let word_index = (h / bits) % table.bloom_size
    let bit = h % bits
    let bit2 = (h >> table.bloom_shift) % bits
    let word = table.bloom[word_index]
    if ((word >> bit) & 1) == 0 or ((word >> bit2) & 1) == 0 then {
        return Option.none
    }
    let bucket = table.buckets[h % table.nbucket]
    if bucket < table.symoffset then { return Option.none }
    let mutable index = bucket - table.symoffset
    let mutable steps = 0
    while index >= 0 and index < table.chains.length() and steps < table.chains.length() {
        let chain = table.chains[index]
        if ((chain ^ h) & 0xfffffffe) == 0 then {
            let sym_index = table.symoffset + index
            if sym_index < names.length() and names[sym_index] == name then {
                return Option.some(value: sym_index)
            }
        }
        if (chain & 1) != 0 then { return Option.none }
        index += 1
        steps += 1
    }
    return Option.none
}

function elf_file_sysv_hash(file: ElfFile) -> Result<Option<ElfSysvHash>, Error> {
    let found = elf_file_section_by_type(file, 5)
    when found is {
        Option.some(value: sec) => {
            when elf_section_data(sec) is {
                Result.ok(value: raw) => {
                    when elf_parse_sysv_hash(raw, file.little_endian) is {
                        Result.ok(value: table) => { return Result.ok(value: Option.some(value: table)) }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Option.none => { }
    }
    return Result.ok(value: Option.none)
}

function elf_file_gnu_hash(file: ElfFile) -> Result<Option<ElfGnuHash>, Error> {
    let found = elf_file_section_by_type(file, 0x6ffffff6)
    when found is {
        Option.some(value: sec) => {
            when elf_section_data(sec) is {
                Result.ok(value: raw) => {
                    when elf_parse_gnu_hash(raw, file.is_64, file.little_endian) is {
                        Result.ok(value: table) => { return Result.ok(value: Option.some(value: table)) }
                        Result.error(problem: e) => { return Result.error(problem: e) }
                    }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        Option.none => { }
    }
    return Result.ok(value: Option.none)
}

record ElfRelocation {
    offset: integer,
    info: integer,
    addend: integer,
    symbol: integer,
    type_value: integer,
    has_addend: boolean,
}

function elf_parse_relocations(data: Bytes, is64: boolean, little: boolean, sh: ElfSectionHeader) -> Result<[ElfRelocation], Error> {
    let is_rela = sh.type_value == 4
    if sh.type_value != 4 and sh.type_value != 9 then {
        return Result.error(problem: elf_data_error("elf: section is not a relocation table"))
    }
    let mutable default_size = 8
    if is64 and is_rela then { default_size = 24 }
    else if is64 then { default_size = 16 }
    else if is_rela then { default_size = 12 }
    let mutable entry_size = default_size
    if sh.entsize > 0 then {
        if sh.entsize < default_size then {
            return Result.error(problem: elf_data_error("elf: relocation entry size too small"))
        }
        entry_size = sh.entsize
    }
    if sh.offset < 0 or sh.size < 0 or sh.offset + sh.size > bytes.length(data) then {
        return Result.error(problem: elf_data_error("elf: relocation table out of range"))
    }
    if sh.size % entry_size != 0 then {
        return Result.error(problem: elf_data_error("elf: relocation table is misaligned"))
    }
    let count = sh.size / entry_size
    let mutable out: [ElfRelocation] = []
    let mutable i = 0
    while i < count {
        let off = sh.offset + i * entry_size
        let mutable r_offset = 0
        let mutable r_info = 0
        let mutable addend = 0
        let mutable sym = 0
        let mutable rtype = 0
        if is64 then {
            r_offset = elf_u64(data, off, little)
            r_info = elf_u64(data, off + 8, little)
            if is_rela then { addend = elf_u64(data, off + 16, little) }
            sym = elf_r_sym64(r_info)
            rtype = elf_r_type64(r_info)
        } else {
            r_offset = elf_u32(data, off, little)
            r_info = elf_u32(data, off + 4, little)
            if is_rela then {
                addend = elf_u32(data, off + 8, little)
                if addend >= 2147483648 then { addend = addend - 4294967296 }
            }
            sym = elf_r_sym32(r_info)
            rtype = elf_r_type32(r_info)
        }
        out.push(ElfRelocation(
            offset: r_offset, info: r_info, addend: addend, symbol: sym,
            type_value: rtype, has_addend: is_rela))
        i += 1
    }
    return Result.ok(value: out)
}

function elf_file_relocations(file: ElfFile) -> Result<[ElfRelocation], Error> {
    let mutable out: [ElfRelocation] = []
    let mutable i = 0
    while i < file.sections.length() {
        let sh = file.sections[i].section_header
        if sh.type_value == 4 or sh.type_value == 9 then {
            when elf_parse_relocations(file.data, file.is_64, file.little_endian, sh) is {
                Result.ok(value: entries) => {
                    let mutable j = 0
                    while j < entries.length() {
                        out.push(entries[j])
                        j += 1
                    }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        i += 1
    }
    return Result.ok(value: out)
}

function elf_file_relocations_for_section(file: ElfFile, target_index: integer) -> Result<[ElfRelocation], Error> {
    let mutable out: [ElfRelocation] = []
    let mutable i = 0
    while i < file.sections.length() {
        let sh = file.sections[i].section_header
        if (sh.type_value == 4 or sh.type_value == 9) and sh.info == target_index then {
            when elf_parse_relocations(file.data, file.is_64, file.little_endian, sh) is {
                Result.ok(value: entries) => {
                    let mutable j = 0
                    while j < entries.length() {
                        out.push(entries[j])
                        j += 1
                    }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        i += 1
    }
    return Result.ok(value: out)
}
