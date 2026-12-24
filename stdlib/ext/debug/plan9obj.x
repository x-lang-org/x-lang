// X standard library: Go-compatible debug/plan9obj interface in module plan9obj
module plan9obj

import bytes
import errors
import filesystem

// Plan 9 a.out object reader (Go debug/plan9obj compatible).

record Plan9FileHeader {
    magic: integer,
    bss: integer,
    entry: integer,
    ptr_size: integer,
    load_address: integer,
    hdr_size: integer,
}

record Plan9SectionHeader {
    name: string,
    size: integer,
    offset: integer,
}

record Plan9Section {
    section_header: Plan9SectionHeader,
    reader_at: Bytes,
}

record Plan9Sym {
    name: string,
    type_value: integer,
    value: integer,
}

record Plan9FileSym {
    index: integer,
    name: string,
}

record Plan9File {
    file_header: Plan9FileHeader,
    sections: [Plan9Section],
    data: Bytes,
}

function plan9obj_data_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function plan9obj_u8(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset >= bytes.length(data) then { return 0 }
    return _runtime_bytes_get(data, offset) & 255
}

function plan9obj_u32be(data: Bytes, offset: integer) -> integer {
    return (plan9obj_u8(data, offset) << 24) | (plan9obj_u8(data, offset + 1) << 16) | (plan9obj_u8(data, offset + 2) << 8) | plan9obj_u8(data, offset + 3)
}

function plan9obj_u64be(data: Bytes, offset: integer) -> integer {
    let high = plan9obj_u32be(data, offset)
    let low = plan9obj_u32be(data, offset + 4)
    return (high << 32) | low
}

function plan9obj_new_file(data: Bytes) -> Result<Plan9File, Error> {
    if bytes.length(data) < 32 then {
        return Result.error(problem: plan9obj_data_error("plan9obj: file too short"))
    }
    let magic = plan9obj_u32be(data, 0)
    if magic != 491 and magic != 35479 and magic != 1607 then {
        return Result.error(problem: plan9obj_data_error("plan9obj: bad magic number"))
    }
    let text_size = plan9obj_u32be(data, 4)
    let data_size = plan9obj_u32be(data, 8)
    let bss_size = plan9obj_u32be(data, 12)
    let syms_size = plan9obj_u32be(data, 16)
    let entry32 = plan9obj_u32be(data, 20)
    let spsz_size = plan9obj_u32be(data, 24)
    let pcsz_size = plan9obj_u32be(data, 28)
    let is64 = (magic & 32768) != 0
    let mutable entry = entry32
    let mutable ptr_size = 4
    let mutable load_address = 0x1000
    let mutable hdr_size = 32
    if is64 then {
        if bytes.length(data) < 40 then {
            return Result.error(problem: plan9obj_data_error("plan9obj: file too short for 64-bit header"))
        }
        entry = plan9obj_u64be(data, 32)
        ptr_size = 8
        load_address = 0x200000
        hdr_size = 40
    }
    let header = Plan9FileHeader(
        magic: magic, bss: bss_size, entry: entry, ptr_size: ptr_size,
        load_address: load_address, hdr_size: hdr_size)
    let names = ["text", "data", "syms", "spsz", "pcsz"]
    let sizes = [text_size, data_size, syms_size, spsz_size, pcsz_size]
    let mutable sections: [Plan9Section] = []
    let mutable offset = hdr_size
    let mutable i = 0
    while i < 5 {
        let sh = Plan9SectionHeader(name: names[i], size: sizes[i], offset: offset)
        sections.push(Plan9Section(section_header: sh, reader_at: data))
        offset += sizes[i]
        i += 1
    }
    return Result.ok(value: Plan9File(file_header: header, sections: sections, data: data))
}

function plan9obj_open(path: string) -> Result<Plan9File, Error> {
    let loaded = filesystem.read_bytes(path)
    when loaded is {
        Result.ok(value: data) => { return plan9obj_new_file(data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: plan9obj_data_error("plan9obj.open: failed to read file"))
}

function plan9obj_section_data(section: Plan9Section) -> Result<Bytes, Error> {
    let sh = section.section_header
    let total = bytes.length(section.reader_at)
    if sh.offset < 0 or sh.size < 0 or sh.offset + sh.size > total then {
        return Result.error(problem: plan9obj_data_error("plan9obj: section data out of range"))
    }
    return Result.ok(value: bytes.slice(section.reader_at, sh.offset, sh.offset + sh.size))
}

function plan9obj_file_section(file: Plan9File, name: string) -> Option<Plan9Section> {
    let mutable i = 0
    while i < file.sections.length() {
        if file.sections[i].section_header.name == name then {
            return Option.some(value: file.sections[i])
        }
        i += 1
    }
    return Option.none
}

function plan9obj_lookup_file(files: [Plan9FileSym], index: integer) -> Option<string> {
    let mutable i = 0
    while i < files.length() {
        if files[i].index == index then {
            return Option.some(value: files[i].name)
        }
        i += 1
    }
    return Option.none
}

function plan9obj_file_symbols(file: Plan9File) -> Result<[Plan9Sym], Error> {
    let found = plan9obj_file_section(file, "syms")
    let mutable section: Plan9Section = Plan9Section(section_header: Plan9SectionHeader(name: "", size: 0, offset: 0), reader_at: file.data)
    when found is {
        Option.some(value: s) => { section = s }
        Option.none => { return Result.error(problem: errors.new(kind: ErrorKind.not_found, message: "plan9obj: no symbol section")) }
    }
    let raw_result = plan9obj_section_data(section)
    let mutable raw = bytes.new()
    when raw_result is {
        Result.ok(value: b) => { raw = b }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let ptr_size = file.file_header.ptr_size
    let total = bytes.length(raw)
    let mutable files: [Plan9FileSym] = []
    let mutable pos = 0
    let mutable ok = true
    while ok and pos + ptr_size + 1 <= total {
        let mutable value = 0
        if ptr_size == 8 then { value = plan9obj_u64be(raw, pos) } else { value = plan9obj_u32be(raw, pos) }
        pos += ptr_size
        let type_value = plan9obj_u8(raw, pos) & 127
        pos += 1
        let mutable end = pos
        while end < total and plan9obj_u8(raw, end) != 0 {
            end += 1
        }
        if end >= total then {
            ok = false
        } else {
            if type_value == 102 then {
                let converted = bytes.to_string(bytes.slice(raw, pos, end))
                when converted is {
                    Result.ok(value: text) => { files.push(Plan9FileSym(index: value, name: text)) }
                    Result.error(problem: e) => { ok = false }
                }
            }
            pos = end + 1
        }
    }
    if not ok then {
        return Result.error(problem: plan9obj_data_error("plan9obj: truncated symbol table"))
    }
    let mutable syms: [Plan9Sym] = []
    let mutable pos2 = 0
    while pos2 + ptr_size + 1 <= total {
        let mutable value = 0
        if ptr_size == 8 then { value = plan9obj_u64be(raw, pos2) } else { value = plan9obj_u32be(raw, pos2) }
        pos2 += ptr_size
        let type_value = plan9obj_u8(raw, pos2) & 127
        pos2 += 1
        let mutable end = pos2
        while end < total and plan9obj_u8(raw, end) != 0 {
            end += 1
        }
        if end >= total then {
            return Result.error(problem: plan9obj_data_error("plan9obj: truncated symbol table"))
        }
        let mutable resolved = ""
        if type_value == 122 or type_value == 90 then {
            let mutable k = pos2
            while k + 1 < end {
                let idx = (plan9obj_u8(raw, k) << 8) | plan9obj_u8(raw, k + 1)
                let lookup = plan9obj_lookup_file(files, idx)
                when lookup is {
                    Option.some(value: fname) => {
                        if resolved.length() > 0 then { resolved = resolved + "/" }
                        resolved = resolved + fname
                    }
                    Option.none => { }
                }
                k += 2
            }
        } else {
            let converted = bytes.to_string(bytes.slice(raw, pos2, end))
            when converted is {
                Result.ok(value: text) => { resolved = text }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        syms.push(Plan9Sym(name: resolved, type_value: type_value, value: value))
        pos2 = end + 1
    }
    return Result.ok(value: syms)
}

function plan9obj_close(mutable file: Plan9File) -> unit {
    let empty = bytes.new()
    let mutable i = 0
    while i < file.sections.length() {
        let mutable section = file.sections[i]
        section.reader_at = empty
        file.sections[i] = section
        i += 1
    }
    file.data = empty
}

function plan9obj_err_no_symbols() -> Error {
    return errors.new(kind: ErrorKind.not_found, message: "no symbol section")
}

function plan9obj_section_open(section: Plan9Section) -> Result<Bytes, Error> {
    return plan9obj_section_data(section)
}

function plan9obj_section_read_at(section: Plan9Section, offset: integer, length: integer) -> Result<Bytes, Error> {
    let all = plan9obj_section_data(section)
    when all is {
        Result.ok(value: data) => {
            if offset < 0 or length < 0 or offset > bytes.length(data) then {
                return Result.error(problem: plan9obj_data_error("plan9obj: read beyond section"))
            }
            let mutable end = offset + length
            if end > bytes.length(data) then { end = bytes.length(data) }
            return Result.ok(value: bytes.slice(data, offset, end))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: plan9obj_data_error("plan9obj: read beyond section"))
}

// ---- Go API constants (values verified against Go 1.27 debug packages) ----
constant PLAN9OBJ_MAGIC386 = 491
constant PLAN9OBJ_MAGIC64 = 32768
constant PLAN9OBJ_MAGICAMD64 = 35479
constant PLAN9OBJ_MAGICARM = 1607

