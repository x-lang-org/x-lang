// X stage1 self-hosting compiler: pure-X object format readers/writers
// (module stage1_toolchain_obj)
//
// Pure-X mirror of compiler/lib/xcli_toolchain_obj.ml: COFF (x86_64 Windows)
// and ELF64 (x86_64 Linux) object readers, ar archive reader/writer, native
// strip and a compact x86-64 disassembler.  Used by stage1_toolchain_c.x
// (x ar / x nm / x objdump / x strip).  No external binutils are invoked.

module stage1_toolchain_obj

import bytes
import strings
import stage1_toolchain_util

// ---------------------------------------------------------------- types

choice Stage1ToolchainObjFormat {
    tof_coff,
    tof_elf,
    tof_unknown,
}

function stage1_toolchain_obj_format_name(fmt: Stage1ToolchainObjFormat) -> string {
    when fmt is {
        Stage1ToolchainObjFormat.tof_coff => { return "coff" }
        Stage1ToolchainObjFormat.tof_elf => { return "elf" }
        Stage1ToolchainObjFormat.tof_unknown => { return "unknown" }
    }
    return "unknown"
}

record Stage1ToolchainObjCoffSection {
    cs_name: string,
    cs_vsize: integer,
    cs_vaddr: integer,
    cs_rawsize: integer,
    cs_rawptr: integer,
    cs_relptr: integer,
    cs_nrel: integer,
    cs_chars: integer,
    cs_index: integer,
}

record Stage1ToolchainObjCoffSymbol {
    csym_name: string,
    csym_raw_name: string,
    csym_value: integer,
    csym_secnum: integer,
    csym_type: integer,
    csym_sclass: integer,
    csym_naux: integer,
    csym_index: integer,
}

record Stage1ToolchainObjCoff {
    co_machine: integer,
    co_sections: [Stage1ToolchainObjCoffSection],
    co_symbols: [Stage1ToolchainObjCoffSymbol],
    co_symptr: integer,
    co_nsym: integer,
    co_raw: Bytes,
}

record Stage1ToolchainObjElfSection {
    es_name: string,
    es_type: integer,
    es_flags: integer,
    es_addr: integer,
    es_offset: integer,
    es_size: integer,
    es_link: integer,
    es_info: integer,
    es_addralign: integer,
    es_entsize: integer,
    es_index: integer,
}

record Stage1ToolchainObjElfSymbol {
    esym_name: string,
    esym_value: integer,
    esym_size: integer,
    esym_info: integer,
    esym_other: integer,
    esym_shndx: integer,
    esym_index: integer,
}

record Stage1ToolchainObjElf {
    eo_type: integer,
    eo_machine: integer,
    eo_entry: integer,
    eo_sections: [Stage1ToolchainObjElfSection],
    eo_symbols: [Stage1ToolchainObjElfSymbol],
    eo_dynsymbols: [Stage1ToolchainObjElfSymbol],
    eo_raw: Bytes,
}

record Stage1ToolchainObjNmEntry {
    n_name: string,
    n_address: integer,
    n_type: character,
    n_section: string,
    n_size: integer,
    n_defined: boolean,
    n_global: boolean,
    n_debug: boolean,
}

record Stage1ToolchainObjArMember {
    am_name: string,
    am_data: Bytes,
    am_mtime: integer,
    am_mode: integer,
    am_uid: integer,
    am_gid: integer,
}

record Stage1ToolchainObjDisasm {
    di_offset: integer,
    di_hex: string,
    di_text: string,
}

// ---------------------------------------------------------------- format detection

function stage1_toolchain_obj_detect_format(data: Bytes) -> Stage1ToolchainObjFormat {
    let n = bytes.length(data)
    if n >= 4 and bytes.at(data, 0) == 127 and bytes.at(data, 1) == 69 and bytes.at(data, 2) == 76 and bytes.at(data, 3) == 70 then {
        return Stage1ToolchainObjFormat.tof_elf
    }
    if n >= 20 and stage1_toolchain_util.u16_le(data, 0) == 0x8664 then {
        return Stage1ToolchainObjFormat.tof_coff
    }
    return Stage1ToolchainObjFormat.tof_unknown
}

function stage1_toolchain_obj_is_archive(data: Bytes) -> boolean {
    return stage1_toolchain_util_bytes_starts_with(data, "!<arch>\n")
}

// ---------------------------------------------------------------- COFF

function stage1_toolchain_obj_coff_strtab(data: Bytes) -> Bytes {
    let n = bytes.length(data)
    if n < 20 then {
        return bytes.new(0)
    }
    let symptr = stage1_toolchain_util.u32_le(data, 8)
    let nsym = stage1_toolchain_util.u32_le(data, 12)
    let off = symptr + nsym * 18
    if off + 4 > n then {
        return bytes.new(0)
    }
    let len = stage1_toolchain_util.u32_le(data, off)
    if len < 4 or off + len > n then {
        return bytes.new(0)
    }
    return bytes.slice(data, off, off + len)
}

function stage1_toolchain_obj_coff_section_name(data: Bytes, strtab: Bytes, hdr_off: integer) -> string {
    let name = stage1_toolchain_util.cstring_at(data, hdr_off, hdr_off + 8)
    if name.length() > 0 and name[0] == '/' then {
        when stage1_toolchain_util_parse_int_opt(name[from 1 until name.length()]) is {
            Option.some(value: off) => {
                return stage1_toolchain_util.cstring_at(strtab, off, bytes.length(strtab))
            }
            Option.none => {
                return name
            }
        }
    }
    return name
}

function stage1_toolchain_obj_parse_coff(data: Bytes) -> Option<Stage1ToolchainObjCoff> {
    let n = bytes.length(data)
    if n < 20 then {
        return Option.none
    }
    let machine = stage1_toolchain_util.u16_le(data, 0)
    let nsec = stage1_toolchain_util.u16_le(data, 2)
    let symptr = stage1_toolchain_util.u32_le(data, 8)
    let nsym = stage1_toolchain_util.u32_le(data, 12)
    let optsz = stage1_toolchain_util.u16_le(data, 16)
    if machine != 0x8664 then {
        return Option.none
    }
    let sec_off = 20 + optsz
    if sec_off + nsec * 40 > n then {
        return Option.none
    }
    let strtab = stage1_toolchain_obj_coff_strtab(data)
    let mutable sections: [Stage1ToolchainObjCoffSection] = []
    let mutable i = 0
    while i < nsec {
        let o = sec_off + i * 40
        sections.push(Stage1ToolchainObjCoffSection(
            cs_name: stage1_toolchain_obj_coff_section_name(data, strtab, o),
            cs_vsize: stage1_toolchain_util.u32_le(data, o + 8),
            cs_vaddr: stage1_toolchain_util.u32_le(data, o + 12),
            cs_rawsize: stage1_toolchain_util.u32_le(data, o + 16),
            cs_rawptr: stage1_toolchain_util.u32_le(data, o + 20),
            cs_relptr: stage1_toolchain_util.u32_le(data, o + 24),
            cs_nrel: stage1_toolchain_util.u16_le(data, o + 32),
            cs_chars: stage1_toolchain_util.u32_le(data, o + 36),
            cs_index: i + 1))
        i += 1
    }
    let mutable symbols: [Stage1ToolchainObjCoffSymbol] = []
    let mutable si = 0
    while si < nsym and symptr + (si + 1) * 18 <= n {
        let o = symptr + si * 18
        let raw_name = bytes.slice(data, o, o + 8)
        let mutable name = ""
        if bytes.at(raw_name, 0) == 0 and bytes.at(raw_name, 1) == 0 and bytes.at(raw_name, 2) == 0 and bytes.at(raw_name, 3) == 0 then {
            let off = stage1_toolchain_util.u32_le(raw_name, 4)
            name = stage1_toolchain_util.cstring_at(strtab, off, bytes.length(strtab))
        } else {
            name = stage1_toolchain_util.cstring_at(raw_name, 0, 8)
        }
        let value = stage1_toolchain_util.u32_le(data, o + 8)
        let mutable secnum = stage1_toolchain_util.u16_le(data, o + 12)
        if secnum >= 0x8000 then {
            secnum = secnum - 0x10000
        }
        let typ = stage1_toolchain_util.u16_le(data, o + 14)
        let sclass = stage1_toolchain_util.byte_at(data, o + 16)
        let naux = stage1_toolchain_util.byte_at(data, o + 17)
        symbols.push(Stage1ToolchainObjCoffSymbol(
            csym_name: name,
            csym_raw_name: stage1_toolchain_util_bytes_to_string_or(raw_name, ""),
            csym_value: value,
            csym_secnum: secnum,
            csym_type: typ,
            csym_sclass: sclass,
            csym_naux: naux,
            csym_index: si))
        si = si + 1 + naux
    }
    return Option.some(value: Stage1ToolchainObjCoff(
        co_machine: machine,
        co_sections: sections,
        co_symbols: symbols,
        co_symptr: symptr,
        co_nsym: nsym,
        co_raw: data))
}

function stage1_toolchain_obj_coff_section_type_char(co: Stage1ToolchainObjCoff, secnum: integer) -> character {
    if secnum == 0 then {
        return 'U'
    }
    if secnum == -1 then {
        return 'A'
    }
    if secnum < 0 then {
        return 'N'
    }
    let mutable result = '?'
    let mutable i = 0
    while i < co.co_sections.length() {
        let s = co.co_sections[i]
        if s.cs_index == secnum then {
            let name = s.cs_name
            if strings.starts_with(name, ".text") then {
                result = 'T'
            } else if strings.starts_with(name, ".data") then {
                result = 'D'
            } else if strings.starts_with(name, ".bss") then {
                result = 'B'
            } else if strings.starts_with(name, ".rdata") or strings.starts_with(name, ".pdata") or strings.starts_with(name, ".xdata") then {
                result = 'R'
            } else {
                result = 'N'
            }
        }
        i += 1
    }
    return result
}

function stage1_toolchain_obj_coff_section_name_of(co: Stage1ToolchainObjCoff, secnum: integer) -> string {
    let mutable result = ""
    let mutable i = 0
    while i < co.co_sections.length() {
        if co.co_sections[i].cs_index == secnum then {
            result = co.co_sections[i].cs_name
        }
        i += 1
    }
    return result
}

function stage1_toolchain_obj_coff_nm_entries(co: Stage1ToolchainObjCoff) -> [Stage1ToolchainObjNmEntry] {
    let mutable out: [Stage1ToolchainObjNmEntry] = []
    let mutable i = 0
    while i < co.co_symbols.length() {
        let s = co.co_symbols[i]
        let name = s.csym_name
        if name != "" then {
            let is_section_sym = name[0] == '.' and s.csym_sclass == 3
            let is_file = name == ".file" or s.csym_sclass == 103
            if not is_section_sym and not is_file then {
                let defined = s.csym_secnum > 0 or s.csym_secnum == -1
                let global = s.csym_sclass == 2
                let base = stage1_toolchain_obj_coff_section_type_char(co, s.csym_secnum)
                let mutable typ = base
                if not (global or not defined) then {
                    let code = base as integer
                    if code >= 65 and code <= 90 then {
                        typ = (code + 32) as character
                    }
                }
                let secname = stage1_toolchain_obj_coff_section_name_of(co, s.csym_secnum)
                let debug = s.csym_secnum < 0 or s.csym_sclass == 103
                out.push(Stage1ToolchainObjNmEntry(
                    n_name: name,
                    n_address: s.csym_value,
                    n_type: typ,
                    n_section: secname,
                    n_size: 0,
                    n_defined: defined,
                    n_global: global,
                    n_debug: debug))
            }
        }
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- ELF64

function stage1_toolchain_obj_parse_elf(data: Bytes) -> Option<Stage1ToolchainObjElf> {
    let n = bytes.length(data)
    if n < 64 or bytes.at(data, 0) != 127 or bytes.at(data, 1) != 69 or bytes.at(data, 2) != 76 or bytes.at(data, 3) != 70 then {
        return Option.none
    }
    if bytes.at(data, 4) != 2 then {
        return Option.none
    }
    let e_type = stage1_toolchain_util.u16_le(data, 16)
    let e_machine = stage1_toolchain_util.u16_le(data, 18)
    let e_entry = stage1_toolchain_util.u64_le(data, 24)
    let e_shoff = stage1_toolchain_util.u32_le(data, 40)
    let e_shentsize = stage1_toolchain_util.u16_le(data, 58)
    let e_shnum = stage1_toolchain_util.u16_le(data, 60)
    let e_shstrndx = stage1_toolchain_util.u16_le(data, 62)
    if e_shoff == 0 or e_shentsize < 64 or e_shoff + e_shnum * e_shentsize > n then {
        return Option.none
    }
    let mutable shstr_off = 0
    let mutable shstr_size = 0
    if e_shstrndx < e_shnum then {
        let o = e_shoff + e_shstrndx * e_shentsize
        shstr_off = stage1_toolchain_util.u64_le(data, o + 24)
        shstr_size = stage1_toolchain_util.u64_le(data, o + 32)
    }
    let mutable shstr = bytes.new(0)
    if shstr_off + shstr_size <= n then {
        shstr = bytes.slice(data, shstr_off, shstr_off + shstr_size)
    }
    let mutable sections: [Stage1ToolchainObjElfSection] = []
    let mutable i = 0
    while i < e_shnum {
        let o = e_shoff + i * e_shentsize
        let name_off = stage1_toolchain_util.u32_le(data, o)
        sections.push(Stage1ToolchainObjElfSection(
            es_name: stage1_toolchain_util.cstring_at(shstr, name_off, bytes.length(shstr)),
            es_type: stage1_toolchain_util.u32_le(data, o + 4),
            es_flags: stage1_toolchain_util.u64_le(data, o + 8),
            es_addr: stage1_toolchain_util.u64_le(data, o + 16),
            es_offset: stage1_toolchain_util.u64_le(data, o + 24),
            es_size: stage1_toolchain_util.u64_le(data, o + 32),
            es_link: stage1_toolchain_util.u32_le(data, o + 40),
            es_info: stage1_toolchain_util.u32_le(data, o + 44),
            es_addralign: stage1_toolchain_util.u64_le(data, o + 48),
            es_entsize: stage1_toolchain_util.u64_le(data, o + 56),
            es_index: i))
        i += 1
    }
    let symbols = stage1_toolchain_obj_elf_read_syms(data, sections, ".symtab")
    let dynsymbols = stage1_toolchain_obj_elf_read_syms(data, sections, ".dynsym")
    return Option.some(value: Stage1ToolchainObjElf(
        eo_type: e_type,
        eo_machine: e_machine,
        eo_entry: e_entry,
        eo_sections: sections,
        eo_symbols: symbols,
        eo_dynsymbols: dynsymbols,
        eo_raw: data))
}

function stage1_toolchain_obj_elf_read_syms(data: Bytes, sections: [Stage1ToolchainObjElfSection], symtab_name: string) -> [Stage1ToolchainObjElfSymbol] {
    let n = bytes.length(data)
    let mutable symsec_index = -1
    let mutable i = 0
    while i < sections.length() {
        if sections[i].es_name == symtab_name then {
            symsec_index = i
        }
        i += 1
    }
    if symsec_index < 0 then {
        return []
    }
    let symsec = sections[symsec_index]
    let mutable strtab = bytes.new(0)
    let mutable j = 0
    while j < sections.length() {
        if sections[j].es_index == symsec.es_link then {
            let s = sections[j]
            if s.es_offset + s.es_size <= n then {
                strtab = bytes.slice(data, s.es_offset, s.es_offset + s.es_size)
            }
        }
        j += 1
    }
    let mutable entsize = symsec.es_entsize
    if entsize <= 0 then {
        entsize = 24
    }
    let count = symsec.es_size / entsize
    let mutable out: [Stage1ToolchainObjElfSymbol] = []
    let mutable k = 0
    while k < count {
        let o = symsec.es_offset + k * entsize
        if o + 24 <= n then {
            let name_off = stage1_toolchain_util.u32_le(data, o)
            let info = stage1_toolchain_util.byte_at(data, o + 4)
            let other = stage1_toolchain_util.byte_at(data, o + 5)
            let shndx = stage1_toolchain_util.u16_le(data, o + 6)
            let value = stage1_toolchain_util.u64_le(data, o + 8)
            let size = stage1_toolchain_util.u64_le(data, o + 16)
            out.push(Stage1ToolchainObjElfSymbol(
                esym_name: stage1_toolchain_util.cstring_at(strtab, name_off, bytes.length(strtab)),
                esym_value: value,
                esym_size: size,
                esym_info: info,
                esym_other: other,
                esym_shndx: shndx,
                esym_index: k))
        }
        k += 1
    }
    return out
}

function stage1_toolchain_obj_elf_section_type_char(eo: Stage1ToolchainObjElf, shndx: integer) -> character {
    if shndx == 0 then {
        return 'U'
    }
    if shndx == 0xfff1 then {
        return 'A'
    }
    if shndx >= 0xff00 then {
        return 'N'
    }
    let mutable result = '?'
    let mutable i = 0
    while i < eo.eo_sections.length() {
        let s = eo.eo_sections[i]
        if s.es_index == shndx then {
            if (s.es_flags & 4) != 0 then {
                result = 'T'
            } else if (s.es_flags & 2) != 0 then {
                result = 'R'
            } else if (s.es_flags & 1) != 0 then {
                result = 'B'
            } else if strings.starts_with(s.es_name, ".text") then {
                result = 'T'
            } else {
                result = 'N'
            }
        }
        i += 1
    }
    return result
}

function stage1_toolchain_obj_elf_section_name_of(eo: Stage1ToolchainObjElf, shndx: integer) -> string {
    let mutable result = ""
    let mutable i = 0
    while i < eo.eo_sections.length() {
        if eo.eo_sections[i].es_index == shndx then {
            result = eo.eo_sections[i].es_name
        }
        i += 1
    }
    return result
}

function stage1_toolchain_obj_elf_nm_entries(eo: Stage1ToolchainObjElf, syms: [Stage1ToolchainObjElfSymbol]) -> [Stage1ToolchainObjNmEntry] {
    let mutable out: [Stage1ToolchainObjNmEntry] = []
    let mutable i = 0
    while i < syms.length() {
        let s = syms[i]
        if s.esym_name != "" then {
            let bind = s.esym_info >> 4
            let typ = s.esym_info & 15
            let defined = s.esym_shndx != 0
            let global = bind == 1 or bind == 2
            let mutable base = stage1_toolchain_obj_elf_section_type_char(eo, s.esym_shndx)
            if typ == 3 then {
                base = 'T'
            } else if typ == 4 then {
                base = 'F'
            }
            let mutable ch = base
            let base_code = base as integer
            if typ == 4 then {
                ch = 'N'
            } else if bind == 2 then {
                if defined then {
                    if base_code >= 65 and base_code <= 90 then {
                        ch = (base_code + 32) as character
                    }
                } else {
                    ch = 'w'
                }
            } else if not global then {
                if base_code >= 65 and base_code <= 90 then {
                    ch = (base_code + 32) as character
                }
            }
            let secname = stage1_toolchain_obj_elf_section_name_of(eo, s.esym_shndx)
            let debug = typ == 4 or strings.starts_with(secname, ".debug")
            out.push(Stage1ToolchainObjNmEntry(
                n_name: s.esym_name,
                n_address: s.esym_value,
                n_type: ch,
                n_section: secname,
                n_size: s.esym_size,
                n_defined: defined,
                n_global: global,
                n_debug: debug))
        }
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- unified nm

record Stage1ToolchainObjNmResult {
    nm_format: Stage1ToolchainObjFormat,
    nm_entries: [Stage1ToolchainObjNmEntry],
}

function stage1_toolchain_obj_nm_entries(data: Bytes, dynamic: boolean) -> Stage1ToolchainObjNmResult {
    let fmt = stage1_toolchain_obj_detect_format(data)
    when fmt is {
        Stage1ToolchainObjFormat.tof_coff => {
            when stage1_toolchain_obj_parse_coff(data) is {
                Option.some(value: co) => {
                    return Stage1ToolchainObjNmResult(nm_format: fmt, nm_entries: stage1_toolchain_obj_coff_nm_entries(co))
                }
                Option.none => {
                    return Stage1ToolchainObjNmResult(nm_format: fmt, nm_entries: [])
                }
            }
        }
        Stage1ToolchainObjFormat.tof_elf => {
            when stage1_toolchain_obj_parse_elf(data) is {
                Option.some(value: eo) => {
                    let mutable syms = eo.eo_symbols
                    if dynamic then {
                        syms = eo.eo_dynsymbols
                    }
                    return Stage1ToolchainObjNmResult(nm_format: fmt, nm_entries: stage1_toolchain_obj_elf_nm_entries(eo, syms))
                }
                Option.none => {
                    return Stage1ToolchainObjNmResult(nm_format: fmt, nm_entries: [])
                }
            }
        }
        Stage1ToolchainObjFormat.tof_unknown => { }
    }
    return Stage1ToolchainObjNmResult(nm_format: Stage1ToolchainObjFormat.tof_unknown, nm_entries: [])
}

function stage1_toolchain_obj_defined_global_symbols(data: Bytes) -> [string] {
    let res = stage1_toolchain_obj_nm_entries(data, false)
    let mutable out: [string] = []
    let mutable i = 0
    while i < res.nm_entries.length() {
        let e = res.nm_entries[i]
        if e.n_defined and e.n_global and e.n_name != "" then {
            out.push(e.n_name)
        }
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- ar archives

function stage1_toolchain_obj_parse_archive(data: Bytes) -> Option<[Stage1ToolchainObjArMember]> {
    let n = bytes.length(data)
    if n < 8 or not stage1_toolchain_obj_is_archive(data) then {
        return Option.none
    }
    let mutable pos = 8
    let mutable longnames = bytes.new(0)
    let mutable members: [Stage1ToolchainObjArMember] = []
    let mutable ok = true
    while ok and pos + 60 <= n {
        let hdr = pos
        let raw_name = stage1_toolchain_util.cstring_at(data, hdr, hdr + 16)
        let name = strings.trim(raw_name)
        let size_text = strings.trim(stage1_toolchain_util_bytes_to_string_or(bytes.slice(data, hdr + 48, hdr + 58), ""))
        let mutable size = -1
        when stage1_toolchain_util_parse_int_opt(size_text) is {
            Option.some(value: v) => {
                size = v
            }
            Option.none => {
                size = -1
            }
        }
        if size < 0 or hdr + 60 + size > n then {
            ok = false
        } else {
            let body = bytes.slice(data, hdr + 60, hdr + 60 + size)
            let mtime_text = strings.trim(stage1_toolchain_util_bytes_to_string_or(bytes.slice(data, hdr + 16, hdr + 28), ""))
            let uid_text = strings.trim(stage1_toolchain_util_bytes_to_string_or(bytes.slice(data, hdr + 28, hdr + 34), ""))
            let gid_text = strings.trim(stage1_toolchain_util_bytes_to_string_or(bytes.slice(data, hdr + 34, hdr + 40), ""))
            let mode_text = strings.trim(stage1_toolchain_util_bytes_to_string_or(bytes.slice(data, hdr + 40, hdr + 48), ""))
            let mutable mtime = 0
            when stage1_toolchain_util_parse_int_opt(mtime_text) is {
                Option.some(value: v) => { mtime = v }
                Option.none => { }
            }
            let mutable uid = 0
            when stage1_toolchain_util_parse_int_opt(uid_text) is {
                Option.some(value: v) => { uid = v }
                Option.none => { }
            }
            let mutable gid = 0
            when stage1_toolchain_util_parse_int_opt(gid_text) is {
                Option.some(value: v) => { gid = v }
                Option.none => { }
            }
            let mutable mode = 0
            when stage1_toolchain_util_parse_int_opt(mode_text) is {
                Option.some(value: v) => { mode = v }
                Option.none => { }
            }
            if name == "/" or name == "/SYM64/" then {
            } else if name == "//" then {
                longnames = body
            } else {
                let mutable real_name = name
                if name.length() > 1 and name[0] == '/' then {
                    when stage1_toolchain_util_parse_int_opt(name[from 1 until name.length()]) is {
                        Option.some(value: off) => {
                            let ln = bytes.length(longnames)
                            let mutable e = off
                            while e < ln and bytes.at(longnames, e) != 10 {
                                e += 1
                            }
                            let mutable raw = ""
                            if off <= ln then {
                                raw = stage1_toolchain_util_bytes_to_string_or(bytes.slice(longnames, off, e), "")
                            }
                            if raw.length() > 0 and raw[raw.length() - 1] == '/' then {
                                raw = raw[from 0 until raw.length() - 1]
                            }
                            real_name = raw
                        }
                        Option.none => { }
                    }
                } else if name.length() > 0 and name[name.length() - 1] == '/' then {
                    real_name = name[from 0 until name.length() - 1]
                }
                members.push(Stage1ToolchainObjArMember(
                    am_name: real_name,
                    am_data: body,
                    am_mtime: mtime,
                    am_mode: mode,
                    am_uid: uid,
                    am_gid: gid))
            }
            pos = hdr + 60 + size + (size & 1)
        }
    }
    if not ok then {
        return Option.none
    }
    return Option.some(value: members)
}

function stage1_toolchain_obj_ar_header(name: string, mtime: integer, uid: integer, gid: integer, mode: integer, size: integer) -> string {
    let mutable out = new_string_builder()
    let add_field = function (text: string, width: integer) {
        let mutable t = text
        if t.length() > width then {
            t = t[from 0 until width]
        }
        out.append(t)
        out.append(strings.repeat(" ", width - t.length()))
    }
    add_field(name, 16)
    add_field(string(mtime), 12)
    add_field(string(uid), 6)
    add_field(string(gid), 6)
    add_field(stage1_toolchain_util_hex_lower(mode), 8)
    add_field(string(size), 10)
    out.append("`\n")
    return out.to_string()
}

function stage1_toolchain_obj_build_archive(members: [Stage1ToolchainObjArMember], deterministic: boolean, with_index: boolean) -> Bytes {
    let n = members.length()
    let mutable long_buf = new_string_builder()
    let mutable long_off: [integer] = []
    let mutable i = 0
    while i < n {
        let name = members[i].am_name
        if name.length() > 15 or strings.contains(name, " ") then {
            long_off.push(long_buf.to_string().length())
            long_buf.append(name)
            long_buf.append("/\n")
        } else {
            long_off.push(-1)
        }
        i += 1
    }
    let long_data = long_buf.to_string()
    let has_long = long_data.length() > 0
    let mutable sym_names: [string] = []
    let mutable sym_members: [integer] = []
    if with_index then {
        let mutable mi = 0
        while mi < n {
            let syms = stage1_toolchain_obj_defined_global_symbols(members[mi].am_data)
            let mutable si = 0
            while si < syms.length() {
                sym_names.push(syms[si])
                sym_members.push(mi)
                si += 1
            }
            mi += 1
        }
    }
    let sym_count = sym_names.length()
    let mutable sym_data = bytes.new(0)
    if with_index and sym_count > 0 then {
        let mutable total = 4 + 4 * sym_count
        let mutable si = 0
        while si < sym_count {
            total += sym_names[si].length() + 1
            si += 1
        }
        let buf = bytes.new(total)
        let append_u32 = function (v: integer) {
            bytes.append(buf, (v >> 24) & 255)
            bytes.append(buf, (v >> 16) & 255)
            bytes.append(buf, (v >> 8) & 255)
            bytes.append(buf, v & 255)
        }
        append_u32(sym_count)
        let mutable pos = 8
        if sym_count > 0 then {
            pos = pos + 60 + total + (total & 1)
        }
        if has_long then {
            pos = pos + 60 + long_data.length() + (long_data.length() & 1)
        }
        let mutable member_off: [integer] = []
        let mutable k = 0
        while k < n {
            member_off.push(pos)
            let sz = bytes.length(members[k].am_data)
            pos = pos + 60 + sz + (sz & 1)
            k += 1
        }
        let mutable idx = 0
        while idx < sym_count {
            append_u32(member_off[sym_members[idx]])
            idx += 1
        }
        let mutable sj = 0
        while sj < sym_count {
            bytes.append_string(buf, sym_names[sj])
            bytes.append(buf, 0)
            sj += 1
        }
        sym_data = buf
    }
    let out = bytes.new(0)
    bytes.append_string(out, "!<arch>\n")
    if with_index and bytes.length(sym_data) > 0 then {
        bytes.append_string(out, stage1_toolchain_obj_ar_header("/", 0, 0, 0, 0, bytes.length(sym_data)))
        bytes.append_bytes(out, sym_data)
        if (bytes.length(sym_data) & 1) == 1 then {
            bytes.append(out, 10)
        }
    }
    if has_long then {
        bytes.append_string(out, stage1_toolchain_obj_ar_header("//", 0, 0, 0, 0, long_data.length()))
        bytes.append_string(out, long_data)
        if (long_data.length() & 1) == 1 then {
            bytes.append(out, 10)
        }
    }
    let mutable mi2 = 0
    while mi2 < n {
        let m = members[mi2]
        let mutable name = m.am_name + "/"
        if long_off[mi2] >= 0 then {
            name = "/" + string(long_off[mi2])
        }
        let mutable mtime = m.am_mtime
        let mutable uid = m.am_uid
        let mutable gid = m.am_gid
        let mutable mode = m.am_mode
        if deterministic then {
            mtime = 0
            uid = 0
            gid = 0
            mode = 0o644
        }
        let sz = bytes.length(m.am_data)
        bytes.append_string(out, stage1_toolchain_obj_ar_header(name, mtime, uid, gid, mode, sz))
        bytes.append_bytes(out, m.am_data)
        if (sz & 1) == 1 then {
            bytes.append(out, 10)
        }
        mi2 += 1
    }
    return out
}

// ---------------------------------------------------------------- strip

function stage1_toolchain_obj_is_debug_section(name: string) -> boolean {
    return strings.starts_with(name, ".debug") or strings.starts_with(name, ".zdebug") or strings.starts_with(name, ".stab") or name == ".line" or name == ".llvm_addrsig" or strings.starts_with(name, ".rela.debug") or strings.starts_with(name, ".rel.debug") or strings.starts_with(name, ".gnu.debuglto_")
}

// X `bytes.new(n)` allocates capacity n with length 0; this returns a
// zero-filled buffer of length n (like OCaml Bytes.create).
function stage1_toolchain_obj_zero_bytes(count: integer) -> Bytes {
    let buf = bytes.new(count)
    let mutable i = 0
    while i < count {
        bytes.append(buf, 0)
        i += 1
    }
    return buf
}

function stage1_toolchain_obj_put_u32_le(data: Bytes, offset: integer, value: integer) {
    bytes.set(data, offset, value & 255)
    bytes.set(data, offset + 1, (value >> 8) & 255)
    bytes.set(data, offset + 2, (value >> 16) & 255)
    bytes.set(data, offset + 3, (value >> 24) & 255)
}

function stage1_toolchain_obj_put_u16_le(data: Bytes, offset: integer, value: integer) {
    bytes.set(data, offset, value & 255)
    bytes.set(data, offset + 1, (value >> 8) & 255)
}

function stage1_toolchain_obj_put_u64_le(data: Bytes, offset: integer, value: integer) {
    stage1_toolchain_obj_put_u32_le(data, offset, value & 0xFFFFFFFF)
    stage1_toolchain_obj_put_u32_le(data, offset + 4, (value >> 32) & 0xFFFFFFFF)
}

function stage1_toolchain_obj_strip_coff(data: Bytes, strip_all: boolean, keep_sections: [string]) -> Result<Bytes, string> {
    when stage1_toolchain_obj_parse_coff(data) is {
        Option.none => {
            return Result.error(problem: "not a COFF object")
        }
        Option.some(value: co) => {
            let n = bytes.length(data)
            let mutable keep: [Stage1ToolchainObjCoffSection] = []
            let mutable i = 0
            while i < co.co_sections.length() {
                if stage1_toolchain_util.list_contains(keep_sections, co.co_sections[i].cs_name) or not stage1_toolchain_obj_is_debug_section(co.co_sections[i].cs_name) then {
                    keep.push(co.co_sections[i])
                }
                i += 1
            }
            let mutable old_to_new: {integer: integer} = {}
            let mutable ki = 0
            while ki < keep.length() {
                old_to_new[keep[ki].cs_index] = ki + 1
                ki += 1
            }
            let out = bytes.new(0)
            bytes.append_bytes(out, bytes.slice(data, 0, 20))
            let nsec = keep.length()
            bytes.set(out, 2, nsec & 255)
            bytes.set(out, 3, (nsec >> 8) & 255)
            let sec_off = 20 + stage1_toolchain_util.u16_le(data, 16)
            let sec_start = bytes.length(out)
            bytes.append_bytes(out, stage1_toolchain_obj_zero_bytes(nsec * 40))
            // COFF symbol records are 18 bytes each; auxiliary records follow
            // their symbol and must be carried along (their bytes are not
            // symbol entries themselves).
            let mutable kept_syms: [Stage1ToolchainObjCoffSymbol] = []
            let mutable kept_aux: [integer] = []
            let mutable si = 0
            while si < co.co_symbols.length() {
                let s = co.co_symbols[si]
                let mutable drop = false
                if s.csym_sclass == 103 or s.csym_name == ".file" then {
                    drop = true
                } else if s.csym_secnum > 0 then {
                    if not (s.csym_secnum in old_to_new) then {
                        drop = true
                    }
                } else if s.csym_secnum < 0 and s.csym_secnum != -1 then {
                    if s.csym_name.length() > 0 and s.csym_name[0] == '.' then {
                        drop = true
                    }
                } else if s.csym_secnum == -1 and s.csym_name == "@feat.00" then {
                    drop = true
                } else if strip_all and s.csym_sclass == 3 then {
                    drop = true
                }
                if not drop then {
                    kept_syms.push(s)
                    kept_aux.push(s.csym_naux)
                }
                si = si + 1 + s.csym_naux
            }
            let mutable new_secs: [Stage1ToolchainObjCoffSection] = []
            let mutable new_rawptr: [integer] = []
            let mutable new_relptr: [integer] = []
            let mutable new_nrel: [integer] = []
            // Relocation symbol indices refer to the ORIGINAL symbol table.
            // Build old-index -> new-index (aux records occupy indices too, so
            // the new index advances by 1 + naux) and rewrite every relocation.
            let mutable sym_old_to_new: {integer: integer} = {}
            let mutable new_sym_index = 0
            let mutable mi = 0
            while mi < kept_syms.length() {
                sym_old_to_new[kept_syms[mi].csym_index] = new_sym_index
                new_sym_index = new_sym_index + 1 + kept_aux[mi]
                mi += 1
            }
            let mutable k = 0
            while k < keep.length() {
                let s = keep[k]
                let mutable raw = bytes.new(0)
                if s.cs_rawsize > 0 and s.cs_rawptr + s.cs_rawsize <= n then {
                    raw = bytes.slice(data, s.cs_rawptr, s.cs_rawptr + s.cs_rawsize)
                }
                let mutable rawptr = 0
                if bytes.length(raw) > 0 then {
                    rawptr = bytes.length(out)
                }
                bytes.append_bytes(out, raw)
                let mutable relptr = 0
                let mutable nrel = 0
                if s.cs_nrel > 0 and s.cs_relptr + s.cs_nrel * 10 <= n then {
                    let rels = bytes.new(0)
                    let mutable count = 0
                    let mutable r = 0
                    while r < s.cs_nrel {
                        let o = s.cs_relptr + r * 10
                        let r_sym = stage1_toolchain_util.u32_le(data, o + 4)
                        if r_sym in sym_old_to_new then {
                            let rec10 = stage1_toolchain_obj_zero_bytes(10)
                            stage1_toolchain_obj_put_u32_le(rec10, 0, stage1_toolchain_util.u32_le(data, o))
                            stage1_toolchain_obj_put_u32_le(rec10, 4, sym_old_to_new[r_sym])
                            stage1_toolchain_obj_put_u16_le(rec10, 8, stage1_toolchain_util.u16_le(data, o + 8))
                            bytes.append_bytes(rels, rec10)
                            count += 1
                        }
                        r += 1
                    }
                    if count > 0 then {
                        relptr = bytes.length(out)
                        nrel = count
                        bytes.append_bytes(out, rels)
                    }
                }
                new_secs.push(s)
                new_rawptr.push(rawptr)
                new_relptr.push(relptr)
                new_nrel.push(nrel)
                k += 1
            }
            let symptr = bytes.length(out)
            let mutable sym_count = 0
            let mutable sj = 0
            while sj < kept_syms.length() {
                let s = kept_syms[sj]
                let rec16 = stage1_toolchain_obj_zero_bytes(18)
                let raw_name = bytes.from_string(s.csym_raw_name)
                let mutable rn = 0
                while rn < 8 and rn < bytes.length(raw_name) {
                    bytes.set(rec16, rn, bytes.at(raw_name, rn))
                    rn += 1
                }
                stage1_toolchain_obj_put_u32_le(rec16, 8, s.csym_value)
                let mutable secnum = s.csym_secnum
                if secnum > 0 then {
                    if secnum in old_to_new then {
                        secnum = old_to_new[secnum]
                    } else {
                        secnum = 0
                    }
                }
                let mutable sn = secnum
                if sn < 0 then {
                    sn = sn + 0x10000
                }
                stage1_toolchain_obj_put_u16_le(rec16, 12, sn)
                stage1_toolchain_obj_put_u16_le(rec16, 14, s.csym_type)
                bytes.set(rec16, 16, s.csym_sclass)
                bytes.set(rec16, 17, kept_aux[sj] & 255)
                bytes.append_bytes(out, rec16)
                sym_count += 1 + kept_aux[sj]
                // copy auxiliary records verbatim from the source symbol table
                let aux_src = co.co_symptr + (s.csym_index + 1) * 18
                let aux_len = kept_aux[sj] * 18
                if aux_len > 0 and aux_src + aux_len <= bytes.length(data) then {
                    bytes.append_bytes(out, bytes.slice(data, aux_src, aux_src + aux_len))
                }
                sj += 1
            }
            let strtab = stage1_toolchain_obj_coff_strtab(data)
            if bytes.length(strtab) > 0 then {
                bytes.append_bytes(out, strtab)
            } else {
                bytes.append_bytes(out, bytes.from_string("\0\0\0\0"))
            }
            stage1_toolchain_obj_put_u32_le(out, 8, symptr)
            stage1_toolchain_obj_put_u32_le(out, 12, sym_count)
            let mutable hi = 0
            while hi < new_secs.length() {
                let s = new_secs[hi]
                let o = sec_start + hi * 40
                let orig_off = sec_off + (s.cs_index - 1) * 40
                let mutable ni = 0
                while ni < 8 {
                    bytes.set(out, o + ni, stage1_toolchain_util.byte_at(data, orig_off + ni))
                    ni += 1
                }
                stage1_toolchain_obj_put_u32_le(out, o + 8, s.cs_vsize)
                stage1_toolchain_obj_put_u32_le(out, o + 12, s.cs_vaddr)
                let mutable rawsize = 0
                if new_rawptr[hi] != 0 then {
                    rawsize = s.cs_rawsize
                }
                stage1_toolchain_obj_put_u32_le(out, o + 16, rawsize)
                stage1_toolchain_obj_put_u32_le(out, o + 20, new_rawptr[hi])
                stage1_toolchain_obj_put_u32_le(out, o + 24, new_relptr[hi])
                stage1_toolchain_obj_put_u32_le(out, o + 28, 0)
                stage1_toolchain_obj_put_u16_le(out, o + 32, new_nrel[hi])
                stage1_toolchain_obj_put_u16_le(out, o + 34, 0)
                stage1_toolchain_obj_put_u32_le(out, o + 36, s.cs_chars)
                hi += 1
            }
            return Result.ok(value: out)
        }
    }
    return Result.error(problem: "not a COFF object")
}

function stage1_toolchain_obj_strip_elf(data: Bytes, strip_all: boolean, keep_sections: [string]) -> Result<Bytes, string> {
    when stage1_toolchain_obj_parse_elf(data) is {
        Option.none => {
            return Result.error(problem: "not an ELF64 object")
        }
        Option.some(value: eo) => {
            let n = bytes.length(data)
            let mutable keep: [Stage1ToolchainObjElfSection] = []
            let mutable i = 0
            while i < eo.eo_sections.length() {
                if stage1_toolchain_util.list_contains(keep_sections, eo.eo_sections[i].es_name) or not stage1_toolchain_obj_is_debug_section(eo.eo_sections[i].es_name) then {
                    keep.push(eo.eo_sections[i])
                }
                i += 1
            }
            let mutable old_to_new: {integer: integer} = {}
            let mutable ki = 0
            while ki < keep.length() {
                old_to_new[keep[ki].es_index] = ki
                ki += 1
            }
            let mutable kept_syms: [Stage1ToolchainObjElfSymbol] = []
            let mutable si = 0
            while si < eo.eo_symbols.length() {
                let s = eo.eo_symbols[si]
                let mutable keep_sym = false
                if s.esym_index == 0 then {
                    keep_sym = true
                } else if s.esym_shndx == 0 or s.esym_shndx == 0xfff1 then {
                    keep_sym = not strip_all
                } else if s.esym_shndx in old_to_new then {
                    let bind = s.esym_info >> 4
                    let typ = s.esym_info & 15
                    if strip_all and (bind == 0 or typ == 4) then {
                        keep_sym = false
                    } else {
                        keep_sym = true
                    }
                } else {
                    keep_sym = false
                }
                if keep_sym then {
                    kept_syms.push(s)
                }
                si += 1
            }
            if strip_all then {
                let mutable filtered: [Stage1ToolchainObjElfSymbol] = []
                let mutable fi = 0
                while fi < kept_syms.length() {
                    let s = kept_syms[fi]
                    if s.esym_index == 0 or s.esym_shndx == 0 then {
                        filtered.push(s)
                    }
                    fi += 1
                }
                kept_syms = filtered
            }
            let out = bytes.new(0)
            bytes.append_bytes(out, bytes.slice(data, 0, 64))
            let mutable new_offsets: {integer: integer} = {}
            let mutable new_sizes: {integer: integer} = {}
            // Relocation entries (SHT_RELA = 4, SHT_REL = 9) carry the symbol
            // table index in r_info >> 32.  Rewrite it to the new symbol index
            // and drop relocations whose symbol was removed.
            let mutable sym_old_to_new: {integer: integer} = {}
            let mutable smi = 0
            while smi < kept_syms.length() {
                sym_old_to_new[kept_syms[smi].esym_index] = smi
                smi += 1
            }
            let mutable k = 0
            while k < keep.length() {
                let s = keep[k]
                if s.es_type == 8 or s.es_size == 0 then {
                    new_offsets[s.es_index] = bytes.length(out)
                    new_sizes[s.es_index] = s.es_size
                } else if s.es_name == ".symtab" then {
                    let sym_off = bytes.length(out)
                    let mutable sj = 0
                    while sj < kept_syms.length() {
                        let sym = kept_syms[sj]
                        let rec24 = stage1_toolchain_obj_zero_bytes(24)
                        let name_off = stage1_toolchain_util.u32_le(data, s.es_offset + sym.esym_index * 24)
                        stage1_toolchain_obj_put_u32_le(rec24, 0, name_off)
                        bytes.set(rec24, 4, sym.esym_info)
                        bytes.set(rec24, 5, sym.esym_other)
                        let mutable sh = sym.esym_shndx
                        if sh != 0 and sh < 0xff00 then {
                            if sh in old_to_new then {
                                sh = old_to_new[sh]
                            } else {
                                sh = 0
                            }
                        }
                        stage1_toolchain_obj_put_u16_le(rec24, 6, sh)
                        stage1_toolchain_obj_put_u64_le(rec24, 8, sym.esym_value)
                        stage1_toolchain_obj_put_u64_le(rec24, 16, sym.esym_size)
                        bytes.append_bytes(out, rec24)
                        sj += 1
                    }
                    new_offsets[s.es_index] = sym_off
                    new_sizes[s.es_index] = kept_syms.length() * 24
                } else if (s.es_type == 4 or s.es_type == 9) and s.es_size > 0 and s.es_offset + s.es_size <= n then {
                    let mutable entsize = s.es_entsize
                    if entsize <= 0 then {
                        if s.es_type == 4 then {
                            entsize = 24
                        } else {
                            entsize = 16
                        }
                    }
                    let rel_off = bytes.length(out)
                    let mutable count = 0
                    let nent = s.es_size / entsize
                    let mutable r = 0
                    while r < nent {
                        let o = s.es_offset + r * entsize
                        let r_info = stage1_toolchain_util.u64_le(data, o + 8)
                        let old_sym = (r_info >> 32) & 0xFFFFFFFF
                        if old_sym in sym_old_to_new then {
                            let rec_e = bytes.slice(data, o, o + entsize)
                            let new_info = (r_info & 0xFFFFFFFF) | (sym_old_to_new[old_sym] << 32)
                            stage1_toolchain_obj_put_u64_le(rec_e, 8, new_info)
                            bytes.append_bytes(out, rec_e)
                            count += 1
                        }
                        r += 1
                    }
                    new_offsets[s.es_index] = rel_off
                    new_sizes[s.es_index] = count * entsize
                } else {
                    let mutable raw = bytes.new(0)
                    if s.es_offset + s.es_size <= n then {
                        raw = bytes.slice(data, s.es_offset, s.es_offset + s.es_size)
                    }
                    let off = bytes.length(out)
                    bytes.append_bytes(out, raw)
                    new_offsets[s.es_index] = off
                    new_sizes[s.es_index] = bytes.length(raw)
                }
                k += 1
            }
            while (bytes.length(out) & 7) != 0 {
                bytes.append(out, 0)
            }
            let shoff = bytes.length(out)
            let nsec = keep.length()
            let mutable shstrndx = 0
            let mutable shstr_off = 0
            let mutable shstr_size = 0
            let mutable hi = 0
            while hi < eo.eo_sections.length() {
                if eo.eo_sections[hi].es_name == ".shstrtab" then {
                    shstr_off = eo.eo_sections[hi].es_offset
                    shstr_size = eo.eo_sections[hi].es_size
                }
                hi += 1
            }
            let mutable shstr_data = bytes.new(0)
            if shstr_off + shstr_size <= n then {
                shstr_data = bytes.slice(data, shstr_off, shstr_off + shstr_size)
            }
            let find_name_off = function (name: string) -> integer {
                let sl = bytes.length(shstr_data)
                let nl = name.length()
                let mutable found = 0
                let mutable i2 = 0
                let mutable searching = true
                while searching and i2 + nl + 1 <= sl {
                    let mutable same = true
                    let mutable j2 = 0
                    while j2 < nl and same {
                        if bytes.at(shstr_data, i2 + j2) != (name[j2] as integer) then {
                            same = false
                        }
                        j2 += 1
                    }
                    if same and bytes.at(shstr_data, i2 + nl) == 0 then {
                        found = i2
                        searching = false
                    } else {
                        i2 += 1
                    }
                }
                return found
            }
            let mutable first_global = 0
            let mutable gi = 0
            while gi < kept_syms.length() {
                if first_global == 0 and (kept_syms[gi].esym_info >> 4) != 0 then {
                    first_global = gi
                }
                gi += 1
            }
            let mutable idx = 0
            while idx < keep.length() {
                let s = keep[idx]
                if s.es_name == ".shstrtab" then {
                    shstrndx = idx
                }
                let rec64 = stage1_toolchain_obj_zero_bytes(64)
                stage1_toolchain_obj_put_u32_le(rec64, 0, find_name_off(s.es_name))
                stage1_toolchain_obj_put_u32_le(rec64, 4, s.es_type)
                stage1_toolchain_obj_put_u64_le(rec64, 8, s.es_flags)
                stage1_toolchain_obj_put_u64_le(rec64, 16, s.es_addr)
                let mutable off = 0
                if s.es_index in new_offsets then {
                    off = new_offsets[s.es_index]
                }
                stage1_toolchain_obj_put_u64_le(rec64, 24, off)
                let mutable sz = 0
                if s.es_index in new_sizes then {
                    sz = new_sizes[s.es_index]
                }
                stage1_toolchain_obj_put_u64_le(rec64, 32, sz)
                let mutable new_link = s.es_link
                if s.es_link in old_to_new then {
                    new_link = old_to_new[s.es_link]
                }
                let mutable new_info = s.es_info
                if s.es_name == ".symtab" then {
                    new_info = first_global
                } else if s.es_type == 4 then {
                    if s.es_info in old_to_new then {
                        new_info = old_to_new[s.es_info]
                    }
                }
                stage1_toolchain_obj_put_u32_le(rec64, 40, new_link)
                stage1_toolchain_obj_put_u32_le(rec64, 44, new_info)
                stage1_toolchain_obj_put_u64_le(rec64, 48, s.es_addralign)
                stage1_toolchain_obj_put_u64_le(rec64, 56, s.es_entsize)
                bytes.append_bytes(out, rec64)
                idx += 1
            }
            stage1_toolchain_obj_put_u64_le(out, 40, shoff)
            stage1_toolchain_obj_put_u16_le(out, 60, nsec)
            stage1_toolchain_obj_put_u16_le(out, 62, shstrndx)
            return Result.ok(value: out)
        }
    }
    return Result.error(problem: "not an ELF64 object")
}

function stage1_toolchain_obj_strip_object(data: Bytes, strip_all: boolean, keep_sections: [string]) -> Result<Bytes, string> {
    let fmt = stage1_toolchain_obj_detect_format(data)
    when fmt is {
        Stage1ToolchainObjFormat.tof_coff => {
            return stage1_toolchain_obj_strip_coff(data, strip_all, keep_sections)
        }
        Stage1ToolchainObjFormat.tof_elf => {
            return stage1_toolchain_obj_strip_elf(data, strip_all, keep_sections)
        }
        Stage1ToolchainObjFormat.tof_unknown => { }
    }
    return Result.error(problem: "unrecognized object format (expected COFF x86_64 or ELF64)")
}

// ---------------------------------------------------------------- disassembler

constant STAGE1_TOOLCHAIN_OBJ_REG64: [string] = ["rax", "rcx", "rdx", "rbx", "rsp", "rbp", "rsi", "rdi", "r8", "r9", "r10", "r11", "r12", "r13", "r14", "r15"]
constant STAGE1_TOOLCHAIN_OBJ_REG32: [string] = ["eax", "ecx", "edx", "ebx", "esp", "ebp", "esi", "edi", "r8d", "r9d", "r10d", "r11d", "r12d", "r13d", "r14d", "r15d"]
constant STAGE1_TOOLCHAIN_OBJ_REG16: [string] = ["ax", "cx", "dx", "bx", "sp", "bp", "si", "di", "r8w", "r9w", "r10w", "r11w", "r12w", "r13w", "r14w", "r15w"]
constant STAGE1_TOOLCHAIN_OBJ_REG8: [string] = ["al", "cl", "dl", "bl", "spl", "bpl", "sil", "dil", "r8b", "r9b", "r10b", "r11b", "r12b", "r13b", "r14b", "r15b"]
constant STAGE1_TOOLCHAIN_OBJ_CC: [string] = ["o", "no", "b", "ae", "e", "ne", "be", "a", "s", "ns", "p", "np", "l", "ge", "le", "g"]
constant STAGE1_TOOLCHAIN_OBJ_ALU: [string] = ["add", "or", "adc", "sbb", "and", "sub", "xor", "cmp"]
constant STAGE1_TOOLCHAIN_OBJ_SHIFT: [string] = ["rol", "ror", "rcl", "rcr", "shl", "shr", "sal", "sar"]

function stage1_toolchain_obj_regs_of(size: integer) -> [string] {
    if size == 8 then {
        return STAGE1_TOOLCHAIN_OBJ_REG64
    }
    if size == 4 then {
        return STAGE1_TOOLCHAIN_OBJ_REG32
    }
    if size == 2 then {
        return STAGE1_TOOLCHAIN_OBJ_REG16
    }
    return STAGE1_TOOLCHAIN_OBJ_REG8
}

function stage1_toolchain_obj_hex_of(code: Bytes, a: integer, b: integer) -> string {
    let digits = "0123456789abcdef"
    let mutable out = new_string_builder()
    let mutable i = a
    while i < b {
        if i > a then {
            out.append_char(' ')
        }
        let v = stage1_toolchain_util.byte_at(code, i)
        out.append_char(digits[(v >> 4) & 15])
        out.append_char(digits[v & 15])
        i += 1
    }
    return out.to_string()
}

record Stage1ToolchainObjModrm {
    mr_reg: string,
    mr_operand: string,
    mr_next: integer,
}

function stage1_toolchain_obj_modrm_rm(code: Bytes, p: integer, rex_r: boolean, rex_x: boolean, rex_b: boolean, size: integer) -> Stage1ToolchainObjModrm {
    let m = stage1_toolchain_util.byte_at(code, p)
    let mod_ = m >> 6
    let mutable reg = (m >> 3) & 7
    let mutable rm = m & 7
    if rex_r then {
        reg = reg + 8
    }
    if rex_b then {
        rm = rm + 8
    }
    let regs = stage1_toolchain_obj_regs_of(size)
    let regname = regs[reg]
    let mutable next = p + 1
    let mutable operand = ""
    if mod_ == 3 then {
        operand = regs[rm]
    } else {
        let mutable base_txt = ""
        let mutable base_is_rip = false
        let mutable base_is_abs = false
        if (rm & 7) == 4 then {
            let sib = stage1_toolchain_util.byte_at(code, next)
            next += 1
            let scale = 1 << (sib >> 6)
            let mutable index = (sib >> 3) & 7
            if rex_x then {
                index = index + 8
            }
            let mutable base_r = (sib & 7) + stage1_toolchain_obj_add8(rex_b)
            let mutable idx_txt = ""
            if index != 4 then {
                if scale == 1 then {
                    idx_txt = "+" + STAGE1_TOOLCHAIN_OBJ_REG64[index]
                } else {
                    idx_txt = "+" + string(scale) + "*" + STAGE1_TOOLCHAIN_OBJ_REG64[index]
                }
            }
            if (sib & 7) == 5 and mod_ == 0 then {
                base_txt = idx_txt
                base_is_abs = true
            } else {
                base_txt = STAGE1_TOOLCHAIN_OBJ_REG64[base_r] + idx_txt
            }
        } else if (rm & 7) == 5 and mod_ == 0 then {
            base_txt = "rip"
            base_is_rip = true
        } else {
            base_txt = STAGE1_TOOLCHAIN_OBJ_REG64[rm]
        }
        let mutable disp_txt = ""
        if base_is_abs then {
            let d = stage1_toolchain_util.i32_le(code, next)
            next += 4
            disp_txt = stage1_toolchain_util_hex_lower(d)
        } else if base_is_rip then {
            let d = stage1_toolchain_util.i32_le(code, next)
            next += 4
            disp_txt = "rip+" + stage1_toolchain_util_hex_lower(d)
        } else if mod_ == 1 then {
            let d = stage1_toolchain_util.byte_at(code, next)
            let sd = stage1_toolchain_obj_signed8(d)
            next += 1
            if sd >= 0 then {
                disp_txt = "+" + stage1_toolchain_util_hex_lower(sd)
            } else {
                disp_txt = "-" + stage1_toolchain_util_hex_lower(-sd)
            }
        } else if mod_ == 2 then {
            let d = stage1_toolchain_util.i32_le(code, next)
            next += 4
            if d >= 0 then {
                disp_txt = "+" + stage1_toolchain_util_hex_lower(d)
            } else {
                disp_txt = "-" + stage1_toolchain_util_hex_lower(-d)
            }
        }
        if base_is_abs then {
            if disp_txt == "" then {
                operand = "[" + base_txt + "]"
            } else {
                operand = "[" + base_txt + "+" + disp_txt + "]"
            }
        } else if base_is_rip then {
            operand = "[" + disp_txt + "]"
        } else if disp_txt == "" then {
            operand = "[" + base_txt + "]"
        } else {
            operand = "[" + base_txt + disp_txt + "]"
        }
    }
    return Stage1ToolchainObjModrm(mr_reg: regname, mr_operand: operand, mr_next: next)
}

function stage1_toolchain_obj_add8(flag: boolean) -> integer {
    if flag then {
        return 8
    }
    return 0
}

function stage1_toolchain_obj_signed8(value: integer) -> integer {
    if value >= 128 then {
        return value - 256
    }
    return value
}

function stage1_toolchain_obj_disassemble_x64(base_addr: integer, code: Bytes) -> [Stage1ToolchainObjDisasm] {
    let n = bytes.length(code)
    let mutable out: [Stage1ToolchainObjDisasm] = []
    let mutable pos = 0
    while pos < n {
        let start = pos
        let mutable p = pos
        let mutable op_size16 = false
        let mutable rep = 0
        let mutable prefix_loop = true
        while prefix_loop and p < n {
            let b = stage1_toolchain_util.byte_at(code, p)
            if b == 0x66 then {
                op_size16 = true
                p += 1
            } else if b == 0xf2 then {
                rep = 0xf2
                p += 1
            } else if b == 0xf3 then {
                rep = 0xf3
                p += 1
            } else if b == 0x2e or b == 0x3e or b == 0x26 or b == 0x36 or b == 0x64 or b == 0x65 or b == 0x67 or b == 0xf0 then {
                p += 1
            } else {
                prefix_loop = false
            }
        }
        let rex = stage1_toolchain_util.byte_at(code, p)
        let has_rex = rex >= 0x40 and rex <= 0x4f
        let rex_w = has_rex and (rex & 8) != 0
        let rex_r = has_rex and (rex & 4) != 0
        let rex_x = has_rex and (rex & 2) != 0
        let rex_b = has_rex and (rex & 1) != 0
        if has_rex then {
            p += 1
        }
        let op = stage1_toolchain_util.byte_at(code, p)
        let mutable sz = 4
        if rex_w then {
            sz = 8
        } else if op_size16 then {
            sz = 2
        }
        let regs = stage1_toolchain_obj_regs_of(sz)
        let mutable text = ""
        let mutable advance = p + 1
        let imm32 = function () -> (string, integer) {
            let v = stage1_toolchain_util.i32_le(code, p + 1)
            return (stage1_toolchain_util_hex_lower(v), p + 5)
        }
        let imm8 = function () -> (string, integer) {
            let v = stage1_toolchain_util.byte_at(code, p + 1)
            return (stage1_toolchain_util_hex_lower(v), p + 2)
        }
        if op == 0x90 then {
            if rex_b then {
                text = "xchg eax, r8d"
            } else {
                text = "nop"
            }
        } else if op == 0xcc then {
            text = "int3"
        } else if op == 0xc3 then {
            text = "ret"
        } else if op == 0xc9 then {
            text = "leave"
        } else if op == 0x98 then {
            if rex_w then {
                text = "cdqe"
            } else if op_size16 then {
                text = "cbw"
            } else {
                text = "cwde"
            }
        } else if op == 0x99 then {
            if rex_w then {
                text = "cqo"
            } else if op_size16 then {
                text = "cwd"
            } else {
                text = "cdq"
            }
        } else if op == 0x9c then {
            text = "pushfq"
        } else if op == 0x9d then {
            text = "popfq"
        } else if op == 0xf4 then {
            text = "hlt"
        } else if op >= 0x50 and op <= 0x57 then {
            let r = (op - 0x50) + stage1_toolchain_obj_add8(rex_b)
            text = "push " + STAGE1_TOOLCHAIN_OBJ_REG64[r]
        } else if op >= 0x58 and op <= 0x5f then {
            let r = (op - 0x58) + stage1_toolchain_obj_add8(rex_b)
            text = "pop " + STAGE1_TOOLCHAIN_OBJ_REG64[r]
        } else if op >= 0xb0 and op <= 0xb7 then {
            let r = (op - 0xb0) + stage1_toolchain_obj_add8(rex_b)
            let (v, nxt) = imm8()
            text = "mov " + STAGE1_TOOLCHAIN_OBJ_REG8[r] + ", " + v
            advance = nxt
        } else if op >= 0xb8 and op <= 0xbf then {
            let r = (op - 0xb8) + stage1_toolchain_obj_add8(rex_b)
            if rex_w then {
                let v = stage1_toolchain_util.u64_le(code, p + 1)
                text = "mov " + STAGE1_TOOLCHAIN_OBJ_REG64[r] + ", " + stage1_toolchain_util_hex_lower(v)
                advance = p + 9
            } else {
                let v = stage1_toolchain_util.u32_le(code, p + 1)
                text = "mov " + regs[r] + ", " + stage1_toolchain_util_hex_lower(v)
                advance = p + 5
            }
        } else if op == 0xe8 then {
            let rel = stage1_toolchain_util.i32_le(code, p + 1)
            text = "call " + stage1_toolchain_util_hex_lower(base_addr + p + 5 + rel)
            advance = p + 5
        } else if op == 0xe9 then {
            let rel = stage1_toolchain_util.i32_le(code, p + 1)
            text = "jmp " + stage1_toolchain_util_hex_lower(base_addr + p + 5 + rel)
            advance = p + 5
        } else if op == 0xeb then {
            let rel = stage1_toolchain_util.byte_at(code, p + 1)
            let srel = stage1_toolchain_obj_signed8(rel)
            text = "jmp " + stage1_toolchain_util_hex_lower(base_addr + p + 2 + srel)
            advance = p + 2
        } else if op >= 0x70 and op <= 0x7f then {
            let rel = stage1_toolchain_util.byte_at(code, p + 1)
            let srel = stage1_toolchain_obj_signed8(rel)
            text = "j" + STAGE1_TOOLCHAIN_OBJ_CC[op - 0x70] + " " + stage1_toolchain_util_hex_lower(base_addr + p + 2 + srel)
            advance = p + 2
        } else if op == 0x68 then {
            let (v, nxt) = imm32()
            text = "push " + v
            advance = nxt
        } else if op == 0x6a then {
            let (v, nxt) = imm8()
            text = "push " + v
            advance = nxt
        } else if op == 0x04 or op == 0x0c or op == 0x14 or op == 0x1c or op == 0x24 or op == 0x2c or op == 0x34 or op == 0x3c then {
            let (v, nxt) = imm8()
            text = STAGE1_TOOLCHAIN_OBJ_ALU[(op - 4) / 8] + " al, " + v
            advance = nxt
        } else if op == 0x05 or op == 0x0d or op == 0x15 or op == 0x1d or op == 0x25 or op == 0x2d or op == 0x35 or op == 0x3d then {
            let (v, nxt) = imm32()
            text = STAGE1_TOOLCHAIN_OBJ_ALU[(op - 5) / 8] + " " + regs[0] + ", " + v
            advance = nxt
        } else if op == 0xa8 then {
            let (v, nxt) = imm8()
            text = "test al, " + v
            advance = nxt
        } else if op == 0xa9 then {
            let (v, nxt) = imm32()
            text = "test " + regs[0] + ", " + v
            advance = nxt
        } else if op == 0x89 or op == 0x8b or op == 0x01 or op == 0x03 or op == 0x29 or op == 0x2b or op == 0x39 or op == 0x3b or op == 0x31 or op == 0x33 or op == 0x21 or op == 0x23 or op == 0x09 or op == 0x0b or op == 0x85 or op == 0x87 or op == 0x8d or op == 0x63 then {
            let mr = stage1_toolchain_obj_modrm_rm(code, p + 1, rex_r, rex_x, rex_b, sz)
            let mutable mnem = "?"
            if op == 0x89 or op == 0x8b then {
                mnem = "mov"
            } else if op == 0x01 or op == 0x03 then {
                mnem = "add"
            } else if op == 0x29 or op == 0x2b then {
                mnem = "sub"
            } else if op == 0x39 or op == 0x3b then {
                mnem = "cmp"
            } else if op == 0x31 or op == 0x33 then {
                mnem = "xor"
            } else if op == 0x21 or op == 0x23 then {
                mnem = "and"
            } else if op == 0x09 or op == 0x0b then {
                mnem = "or"
            } else if op == 0x85 then {
                mnem = "test"
            } else if op == 0x87 then {
                mnem = "xchg"
            } else if op == 0x8d then {
                mnem = "lea"
            } else if op == 0x63 then {
                mnem = "movsxd"
            }
            if op == 0x89 or op == 0x01 or op == 0x29 or op == 0x39 or op == 0x31 or op == 0x21 or op == 0x09 or op == 0x87 then {
                text = mnem + " " + mr.mr_operand + ", " + mr.mr_reg
            } else {
                text = mnem + " " + mr.mr_reg + ", " + mr.mr_operand
            }
            advance = mr.mr_next
        } else if op == 0x88 or op == 0x8a or op == 0x00 or op == 0x02 or op == 0x28 or op == 0x2a or op == 0x38 or op == 0x3a or op == 0x30 or op == 0x32 or op == 0x20 or op == 0x22 or op == 0x08 or op == 0x0a or op == 0x84 then {
            let mr = stage1_toolchain_obj_modrm_rm(code, p + 1, rex_r, rex_x, rex_b, 1)
            let mutable mnem = "?"
            if op == 0x88 or op == 0x8a then {
                mnem = "mov"
            } else if op == 0x00 or op == 0x02 then {
                mnem = "add"
            } else if op == 0x28 or op == 0x2a then {
                mnem = "sub"
            } else if op == 0x38 or op == 0x3a then {
                mnem = "cmp"
            } else if op == 0x30 or op == 0x32 then {
                mnem = "xor"
            } else if op == 0x20 or op == 0x22 then {
                mnem = "and"
            } else if op == 0x08 or op == 0x0a then {
                mnem = "or"
            } else if op == 0x84 then {
                mnem = "test"
            }
            if op == 0x88 or op == 0x00 or op == 0x28 or op == 0x38 or op == 0x30 or op == 0x20 or op == 0x08 then {
                text = mnem + " " + mr.mr_operand + ", " + mr.mr_reg
            } else {
                text = mnem + " " + mr.mr_reg + ", " + mr.mr_operand
            }
            advance = mr.mr_next
        } else if op == 0x83 or op == 0x81 or op == 0xc7 or op == 0xc6 or op == 0xc1 or op == 0xd1 or op == 0xd3 or op == 0xf7 or op == 0xff or op == 0x69 or op == 0x6b then {
            let m = stage1_toolchain_util.byte_at(code, p + 1)
            let sub = (m >> 3) & 7
            let mr = stage1_toolchain_obj_modrm_rm(code, p + 1, rex_r, rex_x, rex_b, sz)
            let mutable f = ""
            let mutable next2 = mr.mr_next
            if op == 0x83 or op == 0xc1 or op == 0xd3 or op == 0x6b then {
                f = stage1_toolchain_util_hex_lower(stage1_toolchain_util.byte_at(code, next2))
                next2 += 1
            } else if op == 0x81 or op == 0xc7 or op == 0x69 then {
                f = stage1_toolchain_util_hex_lower(stage1_toolchain_util.i32_le(code, next2))
                next2 += 4
            } else if op == 0xc6 then {
                f = stage1_toolchain_util_hex_lower(stage1_toolchain_util.byte_at(code, next2))
                next2 += 1
            }
            let mutable mnem = "?"
            if op == 0x83 or op == 0x81 then {
                mnem = STAGE1_TOOLCHAIN_OBJ_ALU[sub]
            } else if op == 0xc7 or op == 0xc6 then {
                mnem = "mov"
            } else if op == 0xc1 or op == 0xd1 or op == 0xd3 then {
                mnem = STAGE1_TOOLCHAIN_OBJ_SHIFT[sub]
            } else if op == 0xf7 then {
                if sub == 0 then {
                    mnem = "test"
                } else if sub == 2 then {
                    mnem = "not"
                } else if sub == 3 then {
                    mnem = "neg"
                } else if sub == 4 then {
                    mnem = "mul"
                } else if sub == 5 then {
                    mnem = "imul"
                } else if sub == 6 then {
                    mnem = "div"
                } else if sub == 7 then {
                    mnem = "idiv"
                } else {
                    mnem = "grp3"
                }
            } else if op == 0xff then {
                if sub == 0 then {
                    mnem = "inc"
                } else if sub == 1 then {
                    mnem = "dec"
                } else if sub == 2 then {
                    mnem = "call"
                } else if sub == 4 then {
                    mnem = "jmp"
                } else if sub == 6 then {
                    mnem = "push"
                } else {
                    mnem = "grp5"
                }
            } else if op == 0x69 or op == 0x6b then {
                mnem = "imul"
            }
            if f == "" then {
                text = mnem + " " + mr.mr_operand
            } else {
                text = mnem + " " + mr.mr_operand + ", " + f
            }
            advance = next2
        } else if op == 0x0f then {
            let op2 = stage1_toolchain_util.byte_at(code, p + 1)
            if op2 == 0x05 then {
                text = "syscall"
                advance = p + 2
            } else if op2 == 0x1e and stage1_toolchain_util.byte_at(code, p + 2) == 0xfa then {
                text = "endbr64"
                advance = p + 4
            } else if op2 == 0x1f then {
                let mr = stage1_toolchain_obj_modrm_rm(code, p + 2, rex_r, rex_x, rex_b, sz)
                text = "nop " + mr.mr_operand
                advance = mr.mr_next
            } else if op2 == 0x31 then {
                text = "rdtsc"
                advance = p + 2
            } else if op2 == 0xa2 then {
                text = "cpuid"
                advance = p + 2
            } else if op2 >= 0x80 and op2 <= 0x8f then {
                let rel = stage1_toolchain_util.i32_le(code, p + 2)
                text = "j" + STAGE1_TOOLCHAIN_OBJ_CC[op2 - 0x80] + " " + stage1_toolchain_util_hex_lower(base_addr + p + 6 + rel)
                advance = p + 6
            } else if op2 >= 0x90 and op2 <= 0x9f then {
                let mr = stage1_toolchain_obj_modrm_rm(code, p + 2, rex_r, rex_x, rex_b, 1)
                text = "set" + STAGE1_TOOLCHAIN_OBJ_CC[op2 - 0x90] + " " + mr.mr_operand
                advance = mr.mr_next
            } else if op2 >= 0x40 and op2 <= 0x4f then {
                let mr = stage1_toolchain_obj_modrm_rm(code, p + 2, rex_r, rex_x, rex_b, sz)
                text = "cmov" + STAGE1_TOOLCHAIN_OBJ_CC[op2 - 0x40] + " " + mr.mr_reg + ", " + mr.mr_operand
                advance = mr.mr_next
            } else if op2 >= 0xc8 and op2 <= 0xcf then {
                let r = (op2 - 0xc8) + stage1_toolchain_obj_add8(rex_b)
                text = "bswap " + regs[r]
                advance = p + 2
            } else if op2 == 0xb6 or op2 == 0xb7 or op2 == 0xbe or op2 == 0xbf or op2 == 0xaf or op2 == 0xb1 then {
                let mutable src_sz = sz
                if op2 == 0xb6 or op2 == 0xbe then {
                    src_sz = 1
                } else if op2 == 0xb7 or op2 == 0xbf then {
                    src_sz = 2
                }
                let mr = stage1_toolchain_obj_modrm_rm(code, p + 2, rex_r, rex_x, rex_b, src_sz)
                let mutable mnem = "cmpxchg"
                if op2 == 0xb6 or op2 == 0xb7 then {
                    mnem = "movzx"
                } else if op2 == 0xbe or op2 == 0xbf then {
                    mnem = "movsx"
                } else if op2 == 0xaf then {
                    mnem = "imul"
                }
                text = mnem + " " + mr.mr_reg + ", " + mr.mr_operand
                advance = mr.mr_next
            } else if op2 == 0x10 or op2 == 0x11 or op2 == 0x28 or op2 == 0x29 or op2 == 0x2e or op2 == 0x2f or op2 == 0x57 or op2 == 0x58 or op2 == 0x59 or op2 == 0x5c or op2 == 0x5e or op2 == 0x6e or op2 == 0x7e then {
                let mutable mnem = "sse"
                if op2 == 0x10 or op2 == 0x11 then {
                    if rep == 0xf3 then {
                        mnem = "movss"
                    } else if rep == 0xf2 then {
                        mnem = "movsd"
                    } else {
                        mnem = "movups"
                    }
                } else if op2 == 0x28 or op2 == 0x29 then {
                    mnem = "movaps"
                } else if op2 == 0x2e or op2 == 0x2f then {
                    if rep == 0xf2 then {
                        mnem = "ucomisd"
                    } else {
                        mnem = "ucomiss"
                    }
                } else if op2 == 0x57 then {
                    if rep == 0xf3 then {
                        mnem = "xorps"
                    } else {
                        mnem = "xorpd"
                    }
                } else if op2 == 0x58 then {
                    if rep == 0xf2 then {
                        mnem = "addsd"
                    } else if rep == 0xf3 then {
                        mnem = "addss"
                    } else {
                        mnem = "addps"
                    }
                } else if op2 == 0x59 then {
                    if rep == 0xf2 then {
                        mnem = "mulsd"
                    } else if rep == 0xf3 then {
                        mnem = "mulss"
                    } else {
                        mnem = "mulps"
                    }
                } else if op2 == 0x5c then {
                    if rep == 0xf2 then {
                        mnem = "subsd"
                    } else if rep == 0xf3 then {
                        mnem = "subss"
                    } else {
                        mnem = "subps"
                    }
                } else if op2 == 0x5e then {
                    if rep == 0xf2 then {
                        mnem = "divsd"
                    } else if rep == 0xf3 then {
                        mnem = "divss"
                    } else {
                        mnem = "divps"
                    }
                } else if op2 == 0x6e then {
                    if rex_w then {
                        mnem = "movq"
                    } else {
                        mnem = "movd"
                    }
                } else if op2 == 0x7e then {
                    if rep == 0xf3 or rex_w then {
                        mnem = "movq"
                    } else {
                        mnem = "movd"
                    }
                }
                let mr = stage1_toolchain_obj_modrm_rm(code, p + 2, rex_r, rex_x, rex_b, 8)
                if op2 == 0x11 or op2 == 0x29 or op2 == 0x7e then {
                    text = mnem + " " + mr.mr_operand + ", " + mr.mr_reg
                } else {
                    text = mnem + " " + mr.mr_reg + ", " + mr.mr_operand
                }
                advance = mr.mr_next
            } else {
                text = "db 0x0f, 0x" + stage1_toolchain_util_hex32(op2)[from 6 until 8]
                advance = p + 2
            }
        } else {
            text = "db 0x" + stage1_toolchain_util_hex32(op)[from 6 until 8]
            advance = p + 1
        }
        let mutable next = advance
        if next < start + 1 then {
            next = start + 1
        }
        if next > n then {
            next = n
        }
        out.push(Stage1ToolchainObjDisasm(
            di_offset: start,
            di_hex: stage1_toolchain_obj_hex_of(code, start, next),
            di_text: text))
        pos = next
    }
    return out
}
