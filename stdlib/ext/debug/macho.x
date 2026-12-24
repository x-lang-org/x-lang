// X standard library: Go-compatible debug/macho interface in module macho
module macho

import bytes
import dwarf
import errors
import filesystem

alias MachoCpu = integer
record MachoFormatError {
    offset: integer,
    message: string,
}
alias MachoLoadBytes = integer
alias MachoLoadCmd = integer
alias MachoNlist64 = integer
alias MachoRelocTypeARM = integer
alias MachoRelocTypeARM64 = integer
alias MachoRelocTypeGeneric = integer
alias MachoRelocTypeX86_64 = integer
alias MachoSymbol = integer
alias MachoType = integer

// Mach-O (and universal/fat binary) reader for Go debug/macho compatibility.

record MachoFileHeader {
    magic: integer,
    cpu: integer,
    sub_cpu: integer,
    type_value: integer,
    ncmd: integer,
    cmdsz: integer,
    flags: integer,
}

record MachoSegmentHeader {
    cmd: integer,
    len: integer,
    name: string,
    addr: integer,
    memsz: integer,
    offset: integer,
    filesz: integer,
    maxprot: integer,
    prot: integer,
    nsect: integer,
    flag: integer,
}

record MachoSectionHeader {
    name: string,
    seg: string,
    addr: integer,
    size: integer,
    offset: integer,
    align: integer,
    reloff: integer,
    nreloc: integer,
    flags: integer,
}

record MachoReloc {
    addr: integer,
    type_value: integer,
    len: integer,
    pcrel: boolean,
    extern: boolean,
    scattered: boolean,
    value: integer,
}

record MachoSection {
    section_header: MachoSectionHeader,
    reader_at: Bytes,
    relocs: [MachoReloc],
}

record MachoSegment {
    segment_header: MachoSegmentHeader,
    reader_at: Bytes,
    data: Bytes,
    load_bytes: Bytes,
}

record MachoSymtabCmd {
    cmd: integer,
    len: integer,
    symoff: integer,
    nsyms: integer,
    stroff: integer,
    strsize: integer,
}

record MachoNlist {
    name: string,
    type_value: integer,
    sect: integer,
    desc: integer,
    value: integer,
}

record MachoSymtab {
    symtab_cmd: MachoSymtabCmd,
    syms: [MachoNlist],
    raw: Bytes,
}

record MachoDysymtabCmd {
    cmd: integer,
    len: integer,
    ilocalsym: integer,
    nlocalsym: integer,
    iextdefsym: integer,
    nextdefsym: integer,
    iundefsym: integer,
    nundefsym: integer,
    tocoffset: integer,
    ntoc: integer,
    modtaboff: integer,
    nmodtab: integer,
    extrefsymoff: integer,
    nextrefsyms: integer,
    indirectsymoff: integer,
    nindirectsyms: integer,
    extreloff: integer,
    nextrel: integer,
    locreloff: integer,
    nlocrel: integer,
}

record MachoDysymtab {
    dysymtab_cmd: MachoDysymtabCmd,
    indirect_syms: [integer],
    raw: Bytes,
}

record MachoDylibCmd {
    cmd: integer,
    len: integer,
    name: string,
    time: integer,
    current_version: integer,
    compat_version: integer,
}

record MachoDylib {
    name: string,
    time: integer,
    current_version: integer,
    compat_version: integer,
    raw: Bytes,
}

record MachoRpathCmd {
    cmd: integer,
    len: integer,
    path: string,
}

record MachoRpath {
    path: string,
    raw: Bytes,
}

record MachoThread {
    cmd: integer,
    len: integer,
    type_value: integer,
    data: Bytes,
}

record MachoLoad {
    cmd: integer,
    len: integer,
    raw: Bytes,
}

record MachoFatArchHeader {
    cpu: integer,
    sub_cpu: integer,
    offset: integer,
    size: integer,
    align: integer,
}

record MachoFatArch {
    fat_arch_header: MachoFatArchHeader,
    file: MachoFile,
}

record MachoFatFile {
    magic: integer,
    arches: [MachoFatArch],
}

choice MachoFatEntry {
    macho_thin(file: MachoFile),
    macho_nested(fat: MachoFatFileDeep),
}

record MachoFatArchDeep {
    fat_arch_header: MachoFatArchHeader,
    entry: MachoFatEntry,
}

record MachoFatFileDeep {
    magic: integer,
    depth: integer,
    arches: [MachoFatArchDeep],
}

record MachoFatInfo {
    magic: integer,
    little: boolean,
    is_64: boolean,
    count: integer,
}

record MachoFile {
    file_header: MachoFileHeader,
    loads: [MachoLoad],
    segments: [MachoSegment],
    sections: [MachoSection],
    symtab: Option<MachoSymtab>,
    dysymtab: Option<MachoDysymtab>,
    dylibs: [MachoDylib],
    rpaths: [MachoRpath],
    threads: [MachoThread],
    byte_order: integer,
    data: Bytes,
    is_64: boolean,
}

function macho_data_error(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: message)
}

function macho_u8(data: Bytes, offset: integer) -> integer {
    if offset < 0 or offset >= bytes.length(data) then { return 0 }
    return _runtime_bytes_get(data, offset) & 255
}

function macho_u16(data: Bytes, offset: integer, little: boolean) -> integer {
    let b0 = macho_u8(data, offset)
    let b1 = macho_u8(data, offset + 1)
    if little then { return b0 | (b1 << 8) }
    return (b0 << 8) | b1
}

function macho_u32(data: Bytes, offset: integer, little: boolean) -> integer {
    let b0 = macho_u8(data, offset)
    let b1 = macho_u8(data, offset + 1)
    let b2 = macho_u8(data, offset + 2)
    let b3 = macho_u8(data, offset + 3)
    if little then { return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24) }
    return (b0 << 24) | (b1 << 16) | (b2 << 8) | b3
}

function macho_u64(data: Bytes, offset: integer, little: boolean) -> integer {
    if little then {
        let low = macho_u32(data, offset, true)
        let high = macho_u32(data, offset + 4, true)
        return low | (high << 32)
    }
    let high = macho_u32(data, offset, false)
    let low = macho_u32(data, offset + 4, false)
    return (high << 32) | low
}

function macho_fixed_name(data: Bytes, offset: integer, width: integer) -> string {
    let total = bytes.length(data)
    if offset < 0 or offset >= total then { return "" }
    let mutable end = offset
    let finish = offset + width
    while end < finish and end < total and macho_u8(data, end) != 0 {
        end += 1
    }
    let converted = bytes.to_string(bytes.slice(data, offset, end))
    when converted is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "" }
    }
    return ""
}

function macho_slice(data: Bytes, offset: integer, length: integer) -> Bytes {
    let total = bytes.length(data)
    if offset < 0 or length <= 0 or offset >= total then { return bytes.new() }
    let mutable finish = offset + length
    if finish > total then { finish = total }
    return bytes.slice(data, offset, finish)
}

record MachoMagic {
    magic: integer,
    little: boolean,
    is_64: boolean,
}

function macho_parse_magic(data: Bytes) -> Result<MachoMagic, Error> {
    if bytes.length(data) < 4 then {
        return Result.error(problem: macho_data_error("macho: file too short"))
    }
    let b0 = macho_u8(data, 0)
    let b1 = macho_u8(data, 1)
    let b2 = macho_u8(data, 2)
    let b3 = macho_u8(data, 3)
    if b0 == 206 and b1 == 250 and b2 == 237 and b3 == 254 then { return Result.ok(value: MachoMagic(magic: 0xfeedface, little: true, is_64: false)) }
    if b0 == 207 and b1 == 250 and b2 == 237 and b3 == 254 then { return Result.ok(value: MachoMagic(magic: 0xfeedfacf, little: true, is_64: true)) }
    if b0 == 254 and b1 == 237 and b2 == 250 and b3 == 206 then { return Result.ok(value: MachoMagic(magic: 0xfeedface, little: false, is_64: false)) }
    if b0 == 254 and b1 == 237 and b2 == 250 and b3 == 207 then { return Result.ok(value: MachoMagic(magic: 0xfeedfacf, little: false, is_64: true)) }
    return Result.error(problem: macho_data_error("macho: bad magic number"))
}

function macho_parse_file_header(data: Bytes, magic: integer, little: boolean, is64: boolean) -> MachoFileHeader {
    return MachoFileHeader(
        magic: magic,
        cpu: macho_u32(data, 4, little),
        sub_cpu: macho_u32(data, 8, little),
        type_value: macho_u32(data, 12, little),
        ncmd: macho_u32(data, 16, little),
        cmdsz: macho_u32(data, 20, little),
        flags: macho_u32(data, 24, little))
}

function macho_parse_section32(data: Bytes, offset: integer, little: boolean) -> MachoSectionHeader {
    return MachoSectionHeader(
        name: macho_fixed_name(data, offset, 16),
        seg: macho_fixed_name(data, offset + 16, 16),
        addr: macho_u32(data, offset + 32, little),
        size: macho_u32(data, offset + 36, little),
        offset: macho_u32(data, offset + 40, little),
        align: macho_u32(data, offset + 44, little),
        reloff: macho_u32(data, offset + 48, little),
        nreloc: macho_u32(data, offset + 52, little),
        flags: macho_u32(data, offset + 56, little))
}

function macho_parse_section64(data: Bytes, offset: integer, little: boolean) -> MachoSectionHeader {
    return MachoSectionHeader(
        name: macho_fixed_name(data, offset, 16),
        seg: macho_fixed_name(data, offset + 16, 16),
        addr: macho_u64(data, offset + 32, little),
        size: macho_u64(data, offset + 40, little),
        offset: macho_u32(data, offset + 48, little),
        align: macho_u32(data, offset + 52, little),
        reloff: macho_u32(data, offset + 56, little),
        nreloc: macho_u32(data, offset + 60, little),
        flags: macho_u32(data, offset + 64, little))
}

function macho_read_relocs(data: Bytes, offset: integer, count: integer, little: boolean) -> [MachoReloc] {
    let mutable out: [MachoReloc] = []
    if offset < 0 or count <= 0 or offset + count * 8 > bytes.length(data) then { return out }
    let mutable i = 0
    while i < count {
        let off = offset + i * 8
        let word0 = macho_u32(data, off, little)
        let word1 = macho_u32(data, off + 4, little)
        let scattered = (word0 & 0x80000000) != 0
        let pcrel = (word0 & 0x40000000) != 0
        let length = (word0 >> 28) & 3
        let extern_bit = (word0 & 0x08000000) != 0
        let type_value = (word0 >> 24) & 15
        let addr = word0 & 0x00ffffff
        out.push(MachoReloc(
            addr: addr, type_value: type_value, len: length + 1, pcrel: pcrel,
            extern: extern_bit, scattered: scattered, value: word1))
        i += 1
    }
    return out
}

function macho_new_file(data: Bytes) -> Result<MachoFile, Error> {
    let magic_result = macho_parse_magic(data)
    let mutable magic = 0
    let mutable little = true
    let mutable is64 = false
    when magic_result is {
        Result.ok(value: info) => {
            magic = info.magic
            little = info.little
            is64 = info.is_64
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable byte_order = 2
    if little then { byte_order = 1 }
    let header_size = 28
    let mutable header_size_value = 28
    if is64 then { header_size_value = 32 }
    if bytes.length(data) < header_size_value then {
        return Result.error(problem: macho_data_error("macho: file too short for header"))
    }
    let header = macho_parse_file_header(data, magic, little, is64)
    if header.cmdsz < 0 then {
        return Result.error(problem: macho_data_error("macho: invalid load command size"))
    }
    let load_end = header_size_value + header.cmdsz
    if load_end < header_size_value or load_end > bytes.length(data) then {
        return Result.error(problem: macho_data_error("macho: load commands out of range"))
    }
    let mutable loads: [MachoLoad] = []
    let mutable segments: [MachoSegment] = []
    let mutable sections: [MachoSection] = []
    let mutable symtab: Option<MachoSymtab> = Option.none
    let mutable dysymtab: Option<MachoDysymtab> = Option.none
    let mutable dylibs: [MachoDylib] = []
    let mutable rpaths: [MachoRpath] = []
    let mutable threads: [MachoThread] = []
    let mutable offset = header_size_value
    let limit = bytes.length(data)
    let mutable cmd_index = 0
    while cmd_index < header.ncmd {
        if offset + 8 > load_end then {
            return Result.error(problem: macho_data_error("macho: truncated load command header"))
        }
        let cmd = macho_u32(data, offset, little)
        let cmdsize = macho_u32(data, offset + 4, little)
        if cmdsize < 8 or cmdsize > load_end - offset then {
            return Result.error(problem: macho_data_error("macho: invalid load command size"))
        }
        let raw = bytes.slice(data, offset, offset + cmdsize)
        loads.push(MachoLoad(cmd: cmd, len: cmdsize, raw: raw))
        if cmd == 0x1 then {
            if cmdsize < 56 then {
                return Result.error(problem: macho_data_error("macho: truncated 32-bit segment command"))
            }
            let segname = macho_fixed_name(data, offset + 8, 16)
            let seg_header = MachoSegmentHeader(
                cmd: cmd, len: cmdsize, name: segname,
                addr: macho_u32(data, offset + 24, little),
                memsz: macho_u32(data, offset + 28, little),
                offset: macho_u32(data, offset + 32, little),
                filesz: macho_u32(data, offset + 36, little),
                maxprot: macho_u32(data, offset + 40, little),
                prot: macho_u32(data, offset + 44, little),
                nsect: macho_u32(data, offset + 48, little),
                flag: macho_u32(data, offset + 52, little))
            if seg_header.nsect < 0 or 56 + seg_header.nsect * 68 > cmdsize then {
                return Result.error(problem: macho_data_error("macho: 32-bit section table out of range"))
            }
            segments.push(MachoSegment(segment_header: seg_header, reader_at: data, data: macho_slice(data, seg_header.offset, seg_header.filesz), load_bytes: raw))
            let mutable s = 0
            let section_base = offset + 56
            while s < seg_header.nsect {
                let sh = macho_parse_section32(data, section_base + s * 68, little)
                if sh.nreloc < 0 or sh.reloff < 0 or sh.reloff + sh.nreloc * 8 > limit then {
                    return Result.error(problem: macho_data_error("macho: section relocation table out of range"))
                }
                sections.push(MachoSection(section_header: sh, reader_at: data, relocs: macho_read_relocs(data, sh.reloff, sh.nreloc, little)))
                s += 1
            }
        } else if cmd == 0x19 then {
            if cmdsize < 72 then {
                return Result.error(problem: macho_data_error("macho: truncated 64-bit segment command"))
            }
            let segname = macho_fixed_name(data, offset + 8, 16)
            let seg_header = MachoSegmentHeader(
                cmd: cmd, len: cmdsize, name: segname,
                addr: macho_u64(data, offset + 24, little),
                memsz: macho_u64(data, offset + 32, little),
                offset: macho_u64(data, offset + 40, little),
                filesz: macho_u64(data, offset + 48, little),
                maxprot: macho_u32(data, offset + 56, little),
                prot: macho_u32(data, offset + 60, little),
                nsect: macho_u32(data, offset + 64, little),
                flag: macho_u32(data, offset + 68, little))
            if seg_header.nsect < 0 or 72 + seg_header.nsect * 80 > cmdsize then {
                return Result.error(problem: macho_data_error("macho: 64-bit section table out of range"))
            }
            segments.push(MachoSegment(segment_header: seg_header, reader_at: data, data: macho_slice(data, seg_header.offset, seg_header.filesz), load_bytes: raw))
            let mutable s = 0
            let section_base = offset + 72
            while s < seg_header.nsect {
                let sh = macho_parse_section64(data, section_base + s * 80, little)
                if sh.nreloc < 0 or sh.reloff < 0 or sh.reloff + sh.nreloc * 8 > limit then {
                    return Result.error(problem: macho_data_error("macho: section relocation table out of range"))
                }
                sections.push(MachoSection(section_header: sh, reader_at: data, relocs: macho_read_relocs(data, sh.reloff, sh.nreloc, little)))
                s += 1
            }
        } else if cmd == 0x2 then {
            if cmdsize < 24 then {
                return Result.error(problem: macho_data_error("macho: truncated symtab command"))
            }
            let st_cmd = MachoSymtabCmd(
                cmd: cmd, len: cmdsize,
                symoff: macho_u32(data, offset + 8, little),
                nsyms: macho_u32(data, offset + 12, little),
                stroff: macho_u32(data, offset + 16, little),
                strsize: macho_u32(data, offset + 20, little))
            let mutable actual_entry = 12
            if is64 then { actual_entry = 16 }
            if st_cmd.nsyms < 0 or st_cmd.symoff < 0 or st_cmd.symoff + st_cmd.nsyms * actual_entry > limit then {
                return Result.error(problem: macho_data_error("macho: symbol table out of range"))
            }
            if st_cmd.stroff < 0 or st_cmd.strsize < 0 or st_cmd.stroff + st_cmd.strsize > limit then {
                return Result.error(problem: macho_data_error("macho: string table out of range"))
            }
            let mutable syms: [MachoNlist] = []
            let mutable n = 0
            while n < st_cmd.nsyms {
                let eoff = st_cmd.symoff + n * actual_entry
                let strx = macho_u32(data, eoff, little)
                let ntype = macho_u8(data, eoff + 4)
                let nsect = macho_u8(data, eoff + 5)
                let ndesc = macho_u16(data, eoff + 6, little)
                let mutable nvalue = 0
                if is64 then { nvalue = macho_u64(data, eoff + 8, little) } else { nvalue = macho_u32(data, eoff + 8, little) }
                let mutable name = ""
                if strx < st_cmd.strsize then {
                    name = macho_fixed_name(data, st_cmd.stroff + strx, st_cmd.strsize - strx)
                }
                syms.push(MachoNlist(name: name, type_value: ntype, sect: nsect, desc: ndesc, value: nvalue))
                n += 1
            }
            symtab = Option.some(value: MachoSymtab(symtab_cmd: st_cmd, syms: syms, raw: raw))
        } else if cmd == 0xb then {
            if cmdsize < 80 then {
                return Result.error(problem: macho_data_error("macho: truncated dysymtab command"))
            }
            let dcmd = MachoDysymtabCmd(
                cmd: cmd, len: cmdsize,
                ilocalsym: macho_u32(data, offset + 8, little), nlocalsym: macho_u32(data, offset + 12, little),
                iextdefsym: macho_u32(data, offset + 16, little), nextdefsym: macho_u32(data, offset + 20, little),
                iundefsym: macho_u32(data, offset + 24, little), nundefsym: macho_u32(data, offset + 28, little),
                tocoffset: macho_u32(data, offset + 32, little), ntoc: macho_u32(data, offset + 36, little),
                modtaboff: macho_u32(data, offset + 40, little), nmodtab: macho_u32(data, offset + 44, little),
                extrefsymoff: macho_u32(data, offset + 48, little), nextrefsyms: macho_u32(data, offset + 52, little),
                indirectsymoff: macho_u32(data, offset + 56, little), nindirectsyms: macho_u32(data, offset + 60, little),
                extreloff: macho_u32(data, offset + 64, little), nextrel: macho_u32(data, offset + 68, little),
                locreloff: macho_u32(data, offset + 72, little), nlocrel: macho_u32(data, offset + 76, little))
            if dcmd.indirectsymoff < 0 or dcmd.nindirectsyms < 0 or dcmd.indirectsymoff + dcmd.nindirectsyms * 4 > limit then {
                return Result.error(problem: macho_data_error("macho: indirect symbol table out of range"))
            }
            let mutable indirect: [integer] = []
            let mutable k = 0
            while k < dcmd.nindirectsyms {
                indirect.push(macho_u32(data, dcmd.indirectsymoff + k * 4, little))
                k += 1
            }
            dysymtab = Option.some(value: MachoDysymtab(dysymtab_cmd: dcmd, indirect_syms: indirect, raw: raw))
        } else if cmd == 0xc or cmd == 0x80000018 or cmd == 0x8000001f or cmd == 0x80000017 or cmd == 0x8000001e or cmd == 0x8000001d or cmd == 0x80000023 then {
            if cmdsize < 24 then {
                return Result.error(problem: macho_data_error("macho: truncated dylib command"))
            }
            let name_offset = macho_u32(data, offset + 8, little)
            if name_offset >= cmdsize then {
                return Result.error(problem: macho_data_error("macho: dylib name offset out of range"))
            }
            let dname = macho_fixed_name(data, offset + name_offset, cmdsize - name_offset)
            let dylib = MachoDylib(
                name: dname,
                time: macho_u32(data, offset + 12, little),
                current_version: macho_u32(data, offset + 16, little),
                compat_version: macho_u32(data, offset + 20, little),
                raw: raw)
            dylibs.push(dylib)
        } else if cmd == 0x8000001c then {
            if cmdsize < 12 then {
                return Result.error(problem: macho_data_error("macho: truncated rpath command"))
            }
            let path_offset = macho_u32(data, offset + 8, little)
            if path_offset >= cmdsize then {
                return Result.error(problem: macho_data_error("macho: rpath offset out of range"))
            }
            let path = macho_fixed_name(data, offset + path_offset, cmdsize - path_offset)
            rpaths.push(MachoRpath(path: path, raw: raw))
        } else if cmd == 0x4 or cmd == 0x5 then {
            if cmdsize < 16 then {
                return Result.error(problem: macho_data_error("macho: truncated thread command"))
            }
            let flavor = macho_u32(data, offset + 8, little)
            let tdata = bytes.slice(data, offset + 16, offset + cmdsize)
            threads.push(MachoThread(cmd: cmd, len: cmdsize, type_value: flavor, data: tdata))
        }
        offset += cmdsize
        cmd_index += 1
    }
    return Result.ok(value: MachoFile(
        file_header: header, loads: loads, segments: segments, sections: sections,
        symtab: symtab, dysymtab: dysymtab, dylibs: dylibs, rpaths: rpaths,
        threads: threads, byte_order: byte_order, data: data, is_64: is64))
}

function macho_open(path: string) -> Result<MachoFile, Error> {
    let loaded = filesystem.read_bytes(path)
    when loaded is {
        Result.ok(value: data) => { return macho_new_file(data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: macho_data_error("macho.open: failed to read file"))
}

function macho_parse_fat_header(data: Bytes) -> Result<MachoFatInfo, Error> {
    if bytes.length(data) < 8 then {
        return Result.error(problem: macho_data_error("macho: fat file too short"))
    }
    let b0 = macho_u8(data, 0)
    let b1 = macho_u8(data, 1)
    let b2 = macho_u8(data, 2)
    let b3 = macho_u8(data, 3)
    let mutable magic = 0
    let mutable little = false
    if b0 == 202 and b1 == 254 and b2 == 186 and b3 == 190 then {
        magic = 0xcafebabe
        little = false
    } else if b0 == 190 and b1 == 186 and b2 == 254 and b3 == 202 then {
        magic = 0xcafebabe
        little = true
    } else if b0 == 202 and b1 == 254 and b2 == 186 and b3 == 191 then {
        magic = 0xcafebabf
        little = false
    } else if b0 == 191 and b1 == 186 and b2 == 254 and b3 == 202 then {
        magic = 0xcafebabf
        little = true
    } else {
        return Result.error(problem: macho_data_error("macho: not a fat file"))
    }
    let count = macho_u32(data, 4, little)
    let is64 = magic == 0xcafebabf
    let mutable entry_size = 20
    if is64 then { entry_size = 32 }
    if count <= 0 or count > (bytes.length(data) - 8) / entry_size then {
        return Result.error(problem: macho_data_error("macho: fat arch table out of range"))
    }
    return Result.ok(value: MachoFatInfo(magic: magic, little: little, is_64: is64, count: count))
}

function macho_parse_fat_arch_header(data: Bytes, off: integer, little: boolean, is64: boolean) -> MachoFatArchHeader {
    if is64 then {
        return MachoFatArchHeader(
            cpu: macho_u32(data, off, little), sub_cpu: macho_u32(data, off + 4, little),
            offset: macho_u64(data, off + 8, little), size: macho_u64(data, off + 16, little),
            align: macho_u32(data, off + 24, little))
    }
    return MachoFatArchHeader(
        cpu: macho_u32(data, off, little), sub_cpu: macho_u32(data, off + 4, little),
        offset: macho_u32(data, off + 8, little), size: macho_u32(data, off + 12, little),
        align: macho_u32(data, off + 16, little))
}

function macho_new_fat_file(data: Bytes) -> Result<MachoFatFile, Error> {
    let info_result = macho_parse_fat_header(data)
    let mutable info = MachoFatInfo(magic: 0, little: false, is_64: false, count: 0)
    when info_result is {
        Result.ok(value: parsed) => { info = parsed }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable entry_size = 20
    if info.is_64 then { entry_size = 32 }
    let mutable arches: [MachoFatArch] = []
    let mutable i = 0
    while i < info.count {
        let off = 8 + i * entry_size
        let fat_header = macho_parse_fat_arch_header(data, off, info.little, info.is_64)
        if fat_header.offset < 0 or fat_header.size <= 0 or fat_header.offset + fat_header.size > bytes.length(data) then {
            return Result.error(problem: macho_data_error("macho: fat arch slice out of range"))
        }
        let sub = bytes.slice(data, fat_header.offset, fat_header.offset + fat_header.size)
        let sub_result = macho_new_file(sub)
        when sub_result is {
            Result.ok(value: subfile) => {
                arches.push(MachoFatArch(fat_arch_header: fat_header, file: subfile))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i += 1
    }
    return Result.ok(value: MachoFatFile(magic: info.magic, arches: arches))
}

function macho_new_fat_file_recursive(data: Bytes, max_depth: integer) -> Result<MachoFatFileDeep, Error> {
    let info_result = macho_parse_fat_header(data)
    let mutable info = MachoFatInfo(magic: 0, little: false, is_64: false, count: 0)
    when info_result is {
        Result.ok(value: parsed) => { info = parsed }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let mutable entry_size = 20
    if info.is_64 then { entry_size = 32 }
    let mutable arches: [MachoFatArchDeep] = []
    let mutable depth = 1
    let mutable i = 0
    while i < info.count {
        let off = 8 + i * entry_size
        let fat_header = macho_parse_fat_arch_header(data, off, info.little, info.is_64)
        if fat_header.offset < 0 or fat_header.size <= 0 or fat_header.offset + fat_header.size > bytes.length(data) then {
            return Result.error(problem: macho_data_error("macho: fat arch slice out of range"))
        }
        let sub = bytes.slice(data, fat_header.offset, fat_header.offset + fat_header.size)
        let nested_magic = macho_parse_fat_header(sub)
        let mutable is_fat = true
        when nested_magic is {
            Result.ok(value: ignored) => { }
            Result.error(problem: ignored) => { is_fat = false }
        }
        if is_fat then {
            if max_depth <= 0 then {
                return Result.error(problem: macho_data_error("macho: fat nesting too deep"))
            }
            when macho_new_fat_file_recursive(sub, max_depth - 1) is {
                Result.ok(value: nested) => {
                    arches.push(MachoFatArchDeep(
                        fat_arch_header: fat_header,
                        entry: MachoFatEntry.macho_nested(fat: nested)))
                    if nested.depth + 1 > depth then { depth = nested.depth + 1 }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        } else {
            when macho_new_file(sub) is {
                Result.ok(value: subfile) => {
                    arches.push(MachoFatArchDeep(
                        fat_arch_header: fat_header,
                        entry: MachoFatEntry.macho_thin(file: subfile)))
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        i += 1
    }
    return Result.ok(value: MachoFatFileDeep(magic: info.magic, depth: depth, arches: arches))
}

function macho_new_fat_file_deep(data: Bytes) -> Result<MachoFatFileDeep, Error> {
    return macho_new_fat_file_recursive(data, 8)
}

function macho_open_fat(path: string) -> Result<MachoFatFile, Error> {
    let loaded = filesystem.read_bytes(path)
    when loaded is {
        Result.ok(value: data) => { return macho_new_fat_file(data) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: macho_data_error("macho.open_fat: failed to read file"))
}

function macho_section_data(section: MachoSection) -> Result<Bytes, Error> {
    let sh = section.section_header
    let total = bytes.length(section.reader_at)
    if sh.offset < 0 or sh.size < 0 or sh.offset + sh.size > total then {
        return Result.error(problem: macho_data_error("macho: section data out of range"))
    }
    return Result.ok(value: bytes.slice(section.reader_at, sh.offset, sh.offset + sh.size))
}

function macho_segment_data(segment: MachoSegment) -> Bytes {
    return segment.data
}

function macho_file_section(file: MachoFile, name: string) -> Option<MachoSection> {
    let mutable i = 0
    while i < file.sections.length() {
        if file.sections[i].section_header.name == name then {
            return Option.some(value: file.sections[i])
        }
        i += 1
    }
    return Option.none
}

function macho_cpu_string(cpu: integer) -> string {
    if cpu == 7 then { return "Cpu386" }
    if cpu == 12 then { return "CpuArm" }
    if cpu == 18 then { return "CpuPpc" }
    if cpu == 16777223 then { return "CpuAmd64" }
    if cpu == 16777228 then { return "CpuArm64" }
    if cpu == 16777234 then { return "CpuPpc64" }
    return "Cpu" + string(cpu)
}

function macho_type_string(type_value: integer) -> string {
    if type_value == 1 then { return "TypeObj" }
    if type_value == 2 then { return "TypeExec" }
    if type_value == 6 then { return "TypeDylib" }
    if type_value == 8 then { return "TypeBundle" }
    return "Type" + string(type_value)
}

function macho_load_cmd_string(cmd: integer) -> string {
    if cmd == 1 then { return "LoadCmdSegment" }
    if cmd == 2 then { return "LoadCmdSymtab" }
    if cmd == 4 then { return "LoadCmdThread" }
    if cmd == 5 then { return "LoadCmdUnixThread" }
    if cmd == 11 then { return "LoadCmdDysymtab" }
    if cmd == 12 then { return "LoadCmdDylib" }
    if cmd == 15 then { return "LoadCmdDylinker" }
    if cmd == 25 then { return "LoadCmdSegment64" }
    if cmd == 2147483676 then { return "LoadCmdRpath" }
    return "LoadCmd" + string(cmd)
}

function macho_close(file: MachoFile) -> unit { // in-memory parse: no cached OS handle to release
    return
}

record MachoSection32 {
    name: string,
    seg: string,
    addr: integer,
    size: integer,
    offset: integer,
    align: integer,
    reloff: integer,
    nreloc: integer,
    flags: integer,
    reserve1: integer,
    reserve2: integer,
}

record MachoSection64 {
    name: string,
    seg: string,
    addr: integer,
    size: integer,
    offset: integer,
    align: integer,
    reloff: integer,
    nreloc: integer,
    flags: integer,
    reserve1: integer,
    reserve2: integer,
    reserve3: integer,
}

record MachoSegment32 {
    cmd: integer,
    len: integer,
    name: string,
    addr: integer,
    memsz: integer,
    offset: integer,
    filesz: integer,
    maxprot: integer,
    prot: integer,
    nsect: integer,
    flag: integer,
}

record MachoSegment64 {
    cmd: integer,
    len: integer,
    name: string,
    addr: integer,
    memsz: integer,
    offset: integer,
    filesz: integer,
    maxprot: integer,
    prot: integer,
    nsect: integer,
    flag: integer,
}

record MachoNlist32 {
    name: integer,
    type_value: integer,
    sect: integer,
    desc: integer,
    value: integer,
}

record MachoRegs386 {
    ax: integer,
    bx: integer,
    cx: integer,
    dx: integer,
    si: integer,
    di: integer,
    bp: integer,
    sp: integer,
    r8: integer,
    r9: integer,
    r10: integer,
    r11: integer,
    r12: integer,
    r13: integer,
    r14: integer,
    r15: integer,
    ip: integer,
    flags: integer,
    cs: integer,
    fs: integer,
    gs: integer,
    ss: integer,
    ds: integer,
    es: integer,
}

record MachoRegsAMD64 {
    ax: integer,
    bx: integer,
    cx: integer,
    dx: integer,
    si: integer,
    di: integer,
    bp: integer,
    sp: integer,
    r8: integer,
    r9: integer,
    r10: integer,
    r11: integer,
    r12: integer,
    r13: integer,
    r14: integer,
    r15: integer,
    ip: integer,
    flags: integer,
    cs: integer,
    fs: integer,
    gs: integer,
}

function macho_err_not_fat() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "macho: not a fat Mach-O file")
}

function macho_parse_section_struct32(data: Bytes, offset: integer, little: boolean) -> MachoSection32 {
    return MachoSection32(
        name: macho_fixed_name(data, offset, 16),
        seg: macho_fixed_name(data, offset + 16, 16),
        addr: macho_u32(data, offset + 32, little),
        size: macho_u32(data, offset + 36, little),
        offset: macho_u32(data, offset + 40, little),
        align: macho_u32(data, offset + 44, little),
        reloff: macho_u32(data, offset + 48, little),
        nreloc: macho_u32(data, offset + 52, little),
        flags: macho_u32(data, offset + 56, little),
        reserve1: macho_u32(data, offset + 60, little),
        reserve2: macho_u32(data, offset + 64, little))
}

function macho_parse_section_struct64(data: Bytes, offset: integer, little: boolean) -> MachoSection64 {
    return MachoSection64(
        name: macho_fixed_name(data, offset, 16),
        seg: macho_fixed_name(data, offset + 16, 16),
        addr: macho_u64(data, offset + 32, little),
        size: macho_u64(data, offset + 40, little),
        offset: macho_u32(data, offset + 48, little),
        align: macho_u32(data, offset + 52, little),
        reloff: macho_u32(data, offset + 56, little),
        nreloc: macho_u32(data, offset + 60, little),
        flags: macho_u32(data, offset + 64, little),
        reserve1: macho_u32(data, offset + 68, little),
        reserve2: macho_u32(data, offset + 72, little),
        reserve3: macho_u32(data, offset + 76, little))
}

function macho_parse_segment32(data: Bytes, offset: integer, little: boolean) -> MachoSegment32 {
    return MachoSegment32(
        cmd: macho_u32(data, offset, little),
        len: macho_u32(data, offset + 4, little),
        name: macho_fixed_name(data, offset + 8, 16),
        addr: macho_u32(data, offset + 24, little),
        memsz: macho_u32(data, offset + 28, little),
        offset: macho_u32(data, offset + 32, little),
        filesz: macho_u32(data, offset + 36, little),
        maxprot: macho_u32(data, offset + 40, little),
        prot: macho_u32(data, offset + 44, little),
        nsect: macho_u32(data, offset + 48, little),
        flag: macho_u32(data, offset + 52, little))
}

function macho_parse_segment64(data: Bytes, offset: integer, little: boolean) -> MachoSegment64 {
    return MachoSegment64(
        cmd: macho_u32(data, offset, little),
        len: macho_u32(data, offset + 4, little),
        name: macho_fixed_name(data, offset + 8, 16),
        addr: macho_u64(data, offset + 24, little),
        memsz: macho_u64(data, offset + 32, little),
        offset: macho_u64(data, offset + 40, little),
        filesz: macho_u64(data, offset + 48, little),
        maxprot: macho_u32(data, offset + 56, little),
        prot: macho_u32(data, offset + 60, little),
        nsect: macho_u32(data, offset + 64, little),
        flag: macho_u32(data, offset + 68, little))
}

function macho_parse_nlist32(data: Bytes, offset: integer, little: boolean) -> MachoNlist32 {
    return MachoNlist32(
        name: macho_u32(data, offset, little),
        type_value: macho_u8(data, offset + 4),
        sect: macho_u8(data, offset + 5),
        desc: macho_u16(data, offset + 6, little),
        value: macho_u32(data, offset + 8, little))
}

function macho_parse_regs386(data: Bytes, offset: integer, little: boolean) -> MachoRegs386 {
    return MachoRegs386(
        ax: macho_u32(data, offset, little), bx: macho_u32(data, offset + 4, little),
        cx: macho_u32(data, offset + 8, little), dx: macho_u32(data, offset + 12, little),
        si: macho_u32(data, offset + 16, little), di: macho_u32(data, offset + 20, little),
        bp: macho_u32(data, offset + 24, little), sp: macho_u32(data, offset + 28, little),
        r8: 0, r9: 0, r10: 0, r11: 0, r12: 0, r13: 0, r14: 0, r15: 0,
        ip: macho_u32(data, offset + 32, little), flags: macho_u32(data, offset + 36, little),
        cs: macho_u32(data, offset + 40, little), fs: macho_u32(data, offset + 44, little),
        gs: macho_u32(data, offset + 48, little), ss: macho_u32(data, offset + 52, little),
        ds: macho_u32(data, offset + 56, little), es: macho_u32(data, offset + 60, little))
}

function macho_parse_regs_amd64(data: Bytes, offset: integer, little: boolean) -> MachoRegsAMD64 {
    return MachoRegsAMD64(
        ax: macho_u64(data, offset, little), bx: macho_u64(data, offset + 8, little),
        cx: macho_u64(data, offset + 16, little), dx: macho_u64(data, offset + 24, little),
        si: macho_u64(data, offset + 32, little), di: macho_u64(data, offset + 40, little),
        bp: macho_u64(data, offset + 48, little), sp: macho_u64(data, offset + 56, little),
        r8: macho_u64(data, offset + 64, little), r9: macho_u64(data, offset + 72, little),
        r10: macho_u64(data, offset + 80, little), r11: macho_u64(data, offset + 88, little),
        r12: macho_u64(data, offset + 96, little), r13: macho_u64(data, offset + 104, little),
        r14: macho_u64(data, offset + 112, little), r15: macho_u64(data, offset + 120, little),
        ip: macho_u64(data, offset + 128, little), flags: macho_u64(data, offset + 136, little),
        cs: macho_u64(data, offset + 144, little), fs: macho_u64(data, offset + 152, little),
        gs: macho_u64(data, offset + 160, little))
}

function macho_dylib_raw(dylib: MachoDylib) -> Bytes { return dylib.raw }
function macho_dysymtab_raw(dysymtab: MachoDysymtab) -> Bytes { return dysymtab.raw }
function macho_rpath_raw(rpath: MachoRpath) -> Bytes { return rpath.raw }
function macho_segment_raw(segment: MachoSegment) -> Bytes { return segment.data }
function macho_symtab_raw(symtab: MachoSymtab) -> Bytes { return symtab.raw }
function macho_load_raw(load: MachoLoad) -> Bytes { return load.raw }
function macho_load_bytes_raw(load: MachoLoad) -> Bytes { return load.raw }

function macho_section_read_at(section: MachoSection, offset: integer, length: integer) -> Result<Bytes, Error> {
    let raw = macho_section_data(section)
    when raw is {
        Result.ok(value: data) => {
            if offset < 0 or length < 0 or offset > bytes.length(data) then {
                return Result.error(problem: macho_data_error("macho: read beyond section"))
            }
            let mutable end = offset + length
            if end > bytes.length(data) then { end = bytes.length(data) }
            return Result.ok(value: bytes.slice(data, offset, end))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: macho_data_error("macho: read beyond section"))
}

function macho_segment_read_at(segment: MachoSegment, offset: integer, length: integer) -> Result<Bytes, Error> {
    let data = segment.data
    if offset < 0 or length < 0 or offset > bytes.length(data) then {
        return Result.error(problem: macho_data_error("macho: read beyond segment"))
    }
    let mutable end = offset + length
    if end > bytes.length(data) then { end = bytes.length(data) }
    return Result.ok(value: bytes.slice(data, offset, end))
}

function macho_fat_close(fat: MachoFatFile) -> unit { // no OS handle: arches own in-memory files
    return
}

function macho_fat_arch_close(arch: MachoFatArch) -> unit { // no OS handle to release
    return
}

function macho_file_close(file: MachoFile) -> unit { // memory-only alias for macho_close
    return
}

// ---- Go API constants (values verified against Go 1.27 debug packages) ----
constant MACHO_ARM64_RELOC_ADDEND = 10
constant MACHO_ARM64_RELOC_BRANCH26 = 2
constant MACHO_ARM64_RELOC_GOT_LOAD_PAGE21 = 5
constant MACHO_ARM64_RELOC_GOT_LOAD_PAGEOFF12 = 6
constant MACHO_ARM64_RELOC_PAGE21 = 3
constant MACHO_ARM64_RELOC_PAGEOFF12 = 4
constant MACHO_ARM64_RELOC_POINTER_TO_GOT = 7
constant MACHO_ARM64_RELOC_SUBTRACTOR = 1
constant MACHO_ARM64_RELOC_TLVP_LOAD_PAGE21 = 8
constant MACHO_ARM64_RELOC_TLVP_LOAD_PAGEOFF12 = 9
constant MACHO_ARM64_RELOC_UNSIGNED = 0
constant MACHO_ARM_RELOC_BR24 = 5
constant MACHO_ARM_RELOC_HALF = 8
constant MACHO_ARM_RELOC_HALF_SECTDIFF = 9
constant MACHO_ARM_RELOC_LOCAL_SECTDIFF = 3
constant MACHO_ARM_RELOC_PAIR = 1
constant MACHO_ARM_RELOC_PB_LA_PTR = 4
constant MACHO_ARM_RELOC_SECTDIFF = 2
constant MACHO_ARM_RELOC_VANILLA = 0
constant MACHO_ARM_THUMB_32BIT_BRANCH = 7
constant MACHO_ARM_THUMB_RELOC_BR22 = 6
constant MACHO_CPU386 = 7
constant MACHO_CPUAMD64 = 16777223
constant MACHO_CPUARM = 12
constant MACHO_CPUARM64 = 16777228
constant MACHO_CPUPPC = 18
constant MACHO_CPUPPC64 = 16777234
constant MACHO_FLAGALLMODSBOUND = 4096
constant MACHO_FLAGALLOWSTACKEXECUTION = 131072
constant MACHO_FLAGAPPEXTENSIONSAFE = 33554432
constant MACHO_FLAGBINDATLOAD = 8
constant MACHO_FLAGBINDSTOWEAK = 65536
constant MACHO_FLAGCANONICAL = 16384
constant MACHO_FLAGDEADSTRIPPABLEDYLIB = 4194304
constant MACHO_FLAGDYLDLINK = 4
constant MACHO_FLAGFORCEFLAT = 256
constant MACHO_FLAGHASTLVDESCRIPTORS = 8388608
constant MACHO_FLAGINCRLINK = 2
constant MACHO_FLAGLAZYINIT = 64
constant MACHO_FLAGNOFIXPREBINDING = 1024
constant MACHO_FLAGNOHEAPEXECUTION = 16777216
constant MACHO_FLAGNOMULTIDEFS = 512
constant MACHO_FLAGNOREEXPORTEDDYLIBS = 1048576
constant MACHO_FLAGNOUNDEFS = 1
constant MACHO_FLAGPIE = 2097152
constant MACHO_FLAGPREBINDABLE = 2048
constant MACHO_FLAGPREBOUND = 16
constant MACHO_FLAGROOTSAFE = 262144
constant MACHO_FLAGSETUIDSAFE = 524288
constant MACHO_FLAGSPLITSEGS = 32
constant MACHO_FLAGSUBSECTIONSVIASYMBOLS = 8192
constant MACHO_FLAGTWOLEVEL = 128
constant MACHO_FLAGWEAKDEFINES = 32768
constant MACHO_GENERIC_RELOC_LOCAL_SECTDIFF = 4
constant MACHO_GENERIC_RELOC_PAIR = 1
constant MACHO_GENERIC_RELOC_PB_LA_PTR = 3
constant MACHO_GENERIC_RELOC_SECTDIFF = 2
constant MACHO_GENERIC_RELOC_TLV = 5
constant MACHO_GENERIC_RELOC_VANILLA = 0
constant MACHO_LOADCMDDYLIB = 12
constant MACHO_LOADCMDDYLINKER = 15
constant MACHO_LOADCMDDYSYMTAB = 11
constant MACHO_LOADCMDRPATH = 2147483676
constant MACHO_LOADCMDSEGMENT = 1
constant MACHO_LOADCMDSEGMENT64 = 25
constant MACHO_LOADCMDSYMTAB = 2
constant MACHO_LOADCMDTHREAD = 4
constant MACHO_LOADCMDUNIXTHREAD = 5
constant MACHO_MAGIC32 = 4277009102
constant MACHO_MAGIC64 = 4277009103
constant MACHO_MAGICFAT = 3405691582
constant MACHO_TYPEBUNDLE = 8
constant MACHO_TYPEDYLIB = 6
constant MACHO_TYPEEXEC = 2
constant MACHO_TYPEOBJ = 1
constant MACHO_X86_64_RELOC_BRANCH = 2
constant MACHO_X86_64_RELOC_GOT = 4
constant MACHO_X86_64_RELOC_GOT_LOAD = 3
constant MACHO_X86_64_RELOC_SIGNED = 1
constant MACHO_X86_64_RELOC_SIGNED_1 = 6
constant MACHO_X86_64_RELOC_SIGNED_2 = 7
constant MACHO_X86_64_RELOC_SIGNED_4 = 8
constant MACHO_X86_64_RELOC_SUBTRACTOR = 5
constant MACHO_X86_64_RELOC_TLV = 9
constant MACHO_X86_64_RELOC_UNSIGNED = 0


// ---- Go debug/macho missing File/FatArch/relocation helpers ----

function macho_format_error_string(err: MachoFormatError) -> string {
    return err.message + " in record at byte " + string(err.offset)
}

function macho_file_imported_libraries(file: MachoFile) -> Result<[string], Error> {
    let mutable out: [string] = []
    let mutable i = 0
    while i < file.dylibs.length() {
        out.push(file.dylibs[i].name)
        i += 1
    }
    return Result.ok(value: out)
}

function macho_fat_arch_imported_libraries(arch: MachoFatArch) -> Result<[string], Error> {
    return macho_file_imported_libraries(arch.file)
}

function macho_file_imported_symbols(file: MachoFile) -> Result<[string], Error> {
    let mutable out: [string] = []
    when file.symtab is {
        Option.some(value: symtab) => {
            let syms = symtab.syms
            let mutable used_dysymtab = false
            when file.dysymtab is {
                Option.some(value: dysym) => {
                    let cmd = dysym.dysymtab_cmd
                    let start = cmd.iundefsym
                    let count = cmd.nundefsym
                    if start >= 0 and count >= 0 and start + count <= syms.length() then {
                        used_dysymtab = true
                        let mutable i = start
                        while i < start + count {
                            out.push(syms[i].name)
                            i += 1
                        }
                    }
                }
                Option.none => { }
            }
            if not used_dysymtab then {
                let mutable i = 0
                while i < syms.length() {
                    let t = syms[i].type_value
                    if (t & 0x0e) == 0 and (t & 0x01) != 0 then {
                        out.push(syms[i].name)
                    }
                    i += 1
                }
            }
        }
        Option.none => {
            return Result.error(problem: macho_data_error("macho: missing symbol table"))
        }
    }
    return Result.ok(value: out)
}

function macho_fat_arch_imported_symbols(arch: MachoFatArch) -> Result<[string], Error> {
    return macho_file_imported_symbols(arch.file)
}

function macho_file_segment(file: MachoFile, name: string) -> Option<MachoSegment> {
    let mutable i = 0
    while i < file.segments.length() {
        if file.segments[i].segment_header.name == name then {
            return Option.some(value: file.segments[i])
        }
        i += 1
    }
    return Option.none
}

function macho_fat_arch_segment(arch: MachoFatArch, name: string) -> Option<MachoSegment> {
    return macho_file_segment(arch.file, name)
}

function macho_fat_arch_section(arch: MachoFatArch, name: string) -> Option<MachoSection> {
    return macho_file_section(arch.file, name)
}

function macho_file_dwarf(file: MachoFile) -> Result<DwarfData, Error> {
    let empty = bytes.new()
    let mutable abbrev = empty
    let mutable aranges = empty
    let mutable frame = empty
    let mutable info = empty
    let mutable line = empty
    let mutable pubnames = empty
    let mutable ranges = empty
    let mutable str = empty
    let mutable line_str = empty
    let mutable i = 0
    while i < file.sections.length() {
        let section = file.sections[i]
        let name = section.section_header.name
        if name == "__debug_abbrev" or name == "__debug_aranges" or name == "__debug_frame" or name == "__debug_info" or name == "__debug_line" or name == "__debug_pubnames" or name == "__debug_ranges" or name == "__debug_str" or name == "__debug_line_str" then {
            when macho_section_data(section) is {
                Result.ok(value: data) => {
                    if name == "__debug_abbrev" then { abbrev = data }
                    else if name == "__debug_aranges" then { aranges = data }
                    else if name == "__debug_frame" then { frame = data }
                    else if name == "__debug_info" then { info = data }
                    else if name == "__debug_line" then { line = data }
                    else if name == "__debug_pubnames" then { pubnames = data }
                    else if name == "__debug_ranges" then { ranges = data }
                    else if name == "__debug_str" then { str = data }
                    else if name == "__debug_line_str" then { line_str = data }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
        i += 1
    }
    if bytes.length(info) == 0 then {
        return Result.error(problem: macho_data_error("macho: no __debug_info section"))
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

function macho_fat_arch_dwarf(arch: MachoFatArch) -> Result<DwarfData, Error> {
    return macho_file_dwarf(arch.file)
}

function macho_reloc_generic_string(value: integer) -> string {
    if value == 0 then { return "GENERIC_RELOC_VANILLA" }
    if value == 1 then { return "GENERIC_RELOC_PAIR" }
    if value == 2 then { return "GENERIC_RELOC_SECTDIFF" }
    if value == 3 then { return "GENERIC_RELOC_PB_LA_PTR" }
    if value == 4 then { return "GENERIC_RELOC_LOCAL_SECTDIFF" }
    if value == 5 then { return "GENERIC_RELOC_TLV" }
    return "RelocTypeGeneric(" + string(value) + ")"
}

function macho_reloc_generic_gostring(value: integer) -> string {
    return "macho." + macho_reloc_generic_string(value)
}

function macho_reloc_x86_64_string(value: integer) -> string {
    if value == 0 then { return "X86_64_RELOC_UNSIGNED" }
    if value == 1 then { return "X86_64_RELOC_SIGNED" }
    if value == 2 then { return "X86_64_RELOC_BRANCH" }
    if value == 3 then { return "X86_64_RELOC_GOT_LOAD" }
    if value == 4 then { return "X86_64_RELOC_GOT" }
    if value == 5 then { return "X86_64_RELOC_SUBTRACTOR" }
    if value == 6 then { return "X86_64_RELOC_SIGNED_1" }
    if value == 7 then { return "X86_64_RELOC_SIGNED_2" }
    if value == 8 then { return "X86_64_RELOC_SIGNED_4" }
    if value == 9 then { return "X86_64_RELOC_TLV" }
    return "RelocTypeX86_64(" + string(value) + ")"
}

function macho_reloc_x86_64_gostring(value: integer) -> string {
    return "macho." + macho_reloc_x86_64_string(value)
}

function macho_reloc_arm_string(value: integer) -> string {
    if value == 0 then { return "ARM_RELOC_VANILLA" }
    if value == 1 then { return "ARM_RELOC_PAIR" }
    if value == 2 then { return "ARM_RELOC_SECTDIFF" }
    if value == 3 then { return "ARM_RELOC_LOCAL_SECTDIFF" }
    if value == 4 then { return "ARM_RELOC_PB_LA_PTR" }
    if value == 5 then { return "ARM_RELOC_BR24" }
    if value == 6 then { return "ARM_THUMB_RELOC_BR22" }
    if value == 7 then { return "ARM_THUMB_32BIT_BRANCH" }
    if value == 8 then { return "ARM_RELOC_HALF" }
    if value == 9 then { return "ARM_RELOC_HALF_SECTDIFF" }
    return "RelocTypeARM(" + string(value) + ")"
}

function macho_reloc_arm_gostring(value: integer) -> string {
    return "macho." + macho_reloc_arm_string(value)
}

function macho_reloc_arm64_string(value: integer) -> string {
    if value == 0 then { return "ARM64_RELOC_UNSIGNED" }
    if value == 1 then { return "ARM64_RELOC_SUBTRACTOR" }
    if value == 2 then { return "ARM64_RELOC_BRANCH26" }
    if value == 3 then { return "ARM64_RELOC_PAGE21" }
    if value == 4 then { return "ARM64_RELOC_PAGEOFF12" }
    if value == 5 then { return "ARM64_RELOC_GOT_LOAD_PAGE21" }
    if value == 6 then { return "ARM64_RELOC_GOT_LOAD_PAGEOFF12" }
    if value == 7 then { return "ARM64_RELOC_POINTER_TO_GOT" }
    if value == 8 then { return "ARM64_RELOC_TLVP_LOAD_PAGE21" }
    if value == 9 then { return "ARM64_RELOC_TLVP_LOAD_PAGEOFF12" }
    if value == 10 then { return "ARM64_RELOC_ADDEND" }
    return "RelocTypeARM64(" + string(value) + ")"
}

function macho_reloc_arm64_gostring(value: integer) -> string {
    return "macho." + macho_reloc_arm64_string(value)
}

function macho_file_symbols(file: MachoFile) -> Result<[MachoNlist], Error> {
    when file.symtab is {
        Option.some(value: table) => { return Result.ok(value: table.syms) }
        Option.none => { }
    }
    return Result.error(problem: macho_data_error("macho: missing symbol table"))
}

function macho_parse_relocs_checked(data: Bytes, offset: integer, count: integer, little: boolean) -> Result<[MachoReloc], Error> {
    if count < 0 then {
        return Result.error(problem: macho_data_error("macho: invalid relocation count"))
    }
    if count == 0 then {
        let empty: [MachoReloc] = []
        return Result.ok(value: empty)
    }
    if offset < 0 or offset + count * 8 > bytes.length(data) then {
        return Result.error(problem: macho_data_error("macho: relocation table out of range"))
    }
    return Result.ok(value: macho_read_relocs(data, offset, count, little))
}

function macho_file_relocations(file: MachoFile) -> Result<[MachoReloc], Error> {
    let mutable out: [MachoReloc] = []
    let little = file.byte_order == 1
    let mutable i = 0
    while i < file.sections.length() {
        let sh = file.sections[i].section_header
        when macho_parse_relocs_checked(file.data, sh.reloff, sh.nreloc, little) is {
            Result.ok(value: entries) => {
                let mutable j = 0
                while j < entries.length() {
                    out.push(entries[j])
                    j += 1
                }
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        i += 1
    }
    return Result.ok(value: out)
}

function macho_file_dysymtab_relocations(file: MachoFile) -> Result<[MachoReloc], Error> {
    let mutable out: [MachoReloc] = []
    when file.dysymtab is {
        Option.some(value: dysym) => {
            let cmd = dysym.dysymtab_cmd
            let little = file.byte_order == 1
            when macho_parse_relocs_checked(file.data, cmd.locreloff, cmd.nlocrel, little) is {
                Result.ok(value: entries) => {
                    let mutable j = 0
                    while j < entries.length() {
                        out.push(entries[j])
                        j += 1
                    }
                }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
            when macho_parse_relocs_checked(file.data, cmd.extreloff, cmd.nextrel, little) is {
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
        Option.none => { }
    }
    return Result.ok(value: out)
}

function macho_fat_deep_thin_count(fat: MachoFatFileDeep) -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < fat.arches.length() {
        when fat.arches[i].entry is {
            MachoFatEntry.macho_thin(file: ignored) => { count += 1 }
            MachoFatEntry.macho_nested(fat: nested) => {
                count += macho_fat_deep_thin_count(nested)
            }
        }
        i += 1
    }
    return count
}
