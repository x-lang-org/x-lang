// X stage1 self-hosting compiler: pure-X ELF64 (x86_64) executable writer
// (module stage1_emit_elf)
//
// Deterministic, from-scratch ELF64 ET_EXEC image builder for the future
// direct native backend.  It writes a static executable image with:
//   - ELF64 little-endian header (ELFCLASS64, ELFDATA2LSB, ET_EXEC, EM_X86_64)
//   - one PT_LOAD program header per permission group, in fixed order:
//       RX (PF_R | PF_X) -> RO (PF_R) -> RW (PF_R | PF_W)
//     The first segment maps the ELF header and program headers at p_offset 0
//     and p_vaddr = base; later segments are page aligned so that
//     p_offset % p_align == p_vaddr % p_align (p_align = 4096).
//   - section header table: NULL, then every added section in add order, then
//     an automatically generated .shstrtab (SHT_STRTAB, non-allocated).
//     Section contents are laid out in segment order (RX, RO, RW) while
//     section header order preserves the order in which sections were added.
//
// Public API (module-qualified calls use the `stage1_emit_elf.` prefix):
//   stage1_emit_elf_new() -> Stage1EmitElfBuilder
//   stage1_emit_elf_new_with_base(base) -> Result<Stage1EmitElfBuilder, E>
//   stage1_emit_elf_add_section(mutable b, name, data, exec, write)
//       -> Result<unit, Stage1EmitElfError>
//   stage1_emit_elf_add_section_aligned(mutable b, name, data, exec, write, align)
//       -> Result<unit, Stage1EmitElfError>
//   stage1_emit_elf_set_entry(mutable b, entry)
//   stage1_emit_elf_build_image(b) -> Result<Bytes, Stage1EmitElfError>
//   stage1_emit_elf_error_text(err) -> string
//   stage1_emit_elf_read_u8/u16/u32/u64(data, offset) -> Option<integer>
//
// Design notes:
//   - `data` is copied on add_section so later caller mutations cannot change
//     the image; building the same builder twice yields identical bytes.
//   - Section names must be 1..255 printable ASCII characters and unique.
//     ".shstrtab", ".symtab" and ".strtab" are reserved (the writer owns
//     .shstrtab and does not emit symbol tables).
//   - Default base is 0x400000; base must be page aligned (4096).
//   - Default entry address is the start of the first executable section in
//     add order; set_entry overrides it but it must fall inside an executable
//     section.
//   - Writable and executable at once is rejected (no W^X segments).
//   - All offsets/addresses are assigned sequentially by the writer, so valid
//     inputs cannot overlap; build_image still runs a defensive pairwise
//     overlap check that returns Stage1EmitElfError.section_overlap.
//
// Scope / limitations (intentional for this first writer):
//   - Static ET_EXEC only: no ET_DYN/PIE, no PT_INTERP, no dynamic linking,
//     no relocations (no .rela.*), no .symtab/.strtab, no .bss/NOBITS
//     (p_memsz == p_filesz), no .note/.eh_frame or debug sections.
//   - Sections must be non-empty and allocated into a PT_LOAD segment; there
//     is no API for arbitrary non-allocated sections or fixed addresses.
//   - Alignment limit is 4096 (page size); unsupported request returns
//     Stage1EmitElfError.invalid_alignment.
//   - x86_64 little-endian only; e_ident OSABI is ELFOSABI_SYSV (0).

module stage1_emit_elf

import bytes

// ---------------------------------------------------------------- errors

choice Stage1EmitElfError {
    invalid_base(base: integer),
    invalid_alignment(section: string, alignment: integer),
    empty_section_name,
    invalid_section_name(name: string),
    reserved_section_name(name: string),
    duplicate_section(name: string),
    empty_section(name: string),
    conflicting_permissions(name: string),
    no_sections,
    no_executable_section,
    entry_out_of_range(entry: integer),
    section_overlap(first: string, second: string),
    image_too_large(size: integer),
    layout_inconsistent,
}

function stage1_emit_elf_error_text(err: Stage1EmitElfError) -> string {
    when err is {
        Stage1EmitElfError.invalid_base(base: value) => {
            return "invalid ELF base address " + string(value) +
                " (must be page-aligned and in 4096..1099511627776)"
        }
        Stage1EmitElfError.invalid_alignment(section: name, alignment: value) => {
            return "section `" + name + "` has invalid alignment " + string(value) +
                " (must be a power of two in 1..4096)"
        }
        Stage1EmitElfError.empty_section_name => {
            return "section name must not be empty"
        }
        Stage1EmitElfError.invalid_section_name(name: value) => {
            return "section name `" + value +
                "` must contain 1..255 printable ASCII characters"
        }
        Stage1EmitElfError.reserved_section_name(name: value) => {
            return "section name `" + value + "` is reserved by the ELF writer"
        }
        Stage1EmitElfError.duplicate_section(name: value) => {
            return "section `" + value + "` is already defined"
        }
        Stage1EmitElfError.empty_section(name: value) => {
            return "section `" + value + "` must contain at least one byte"
        }
        Stage1EmitElfError.conflicting_permissions(name: value) => {
            return "section `" + value + "` cannot be both writable and executable"
        }
        Stage1EmitElfError.no_sections => {
            return "ELF image needs at least one section"
        }
        Stage1EmitElfError.no_executable_section => {
            return "ELF image needs at least one executable section"
        }
        Stage1EmitElfError.entry_out_of_range(entry: value) => {
            return "ELF entry address " + string(value) +
                " is outside every executable section"
        }
        Stage1EmitElfError.section_overlap(first: a, second: b) => {
            return "sections `" + a + "` and `" + b + "` overlap"
        }
        Stage1EmitElfError.image_too_large(size: value) => {
            return "ELF image size " + string(value) +
                " exceeds the supported 2 GiB limit"
        }
        Stage1EmitElfError.layout_inconsistent => {
            return "internal ELF layout inconsistency"
        }
    }
    return "unknown ELF writer error"
}

// ---------------------------------------------------------------- data model

record Stage1EmitElfSection {
    sec_name: string,
    sec_data: Bytes,
    sec_exec: boolean,
    sec_write: boolean,
    sec_align: integer,
}

record Stage1EmitElfBuilder {
    eb_base: integer,
    eb_entry: Option<integer>,
    eb_sections: [Stage1EmitElfSection],
}

record Stage1EmitElfStrNames {
    sn_data: Bytes,
    sn_offsets: [integer],
    sn_self_offset: integer,
}

record Stage1EmitElfPlaced {
    pl_name: string,
    pl_data: Bytes,
    pl_size: integer,
    pl_exec: boolean,
    pl_write: boolean,
    pl_align: integer,
    pl_offset: integer,
    pl_vaddr: integer,
    pl_sh_name: integer,
    pl_group: integer,
}

record Stage1EmitElfSegment {
    sg_flags: integer,
    sg_offset: integer,
    sg_vaddr: integer,
    sg_filesz: integer,
    sg_memsz: integer,
}

record Stage1EmitElfLayout {
    ly_sections: [Stage1EmitElfPlaced],
    ly_segments: [Stage1EmitElfSegment],
    ly_entry: integer,
    ly_shstrtab: Bytes,
    ly_shstrtab_name: integer,
    ly_shstr_offset: integer,
    ly_shoff: integer,
    ly_shnum: integer,
    ly_shstrndx: integer,
    ly_total: integer,
}

// ---------------------------------------------------------------- small helpers

function stage1_emit_elf_page_size() -> integer {
    return 4096
}

function stage1_emit_elf_max_base() -> integer {
    return 1099511627776
}

function stage1_emit_elf_max_image() -> integer {
    return 2147483647
}

function stage1_emit_elf_align_up(value: integer, alignment: integer) -> integer {
    let remainder = value % alignment
    if remainder == 0 then {
        return value
    }
    return value + (alignment - remainder)
}

function stage1_emit_elf_is_power_of_two(value: integer) -> boolean {
    if value <= 0 then {
        return false
    }
    return (value & (value - 1)) == 0
}

function stage1_emit_elf_valid_base(base: integer) -> boolean {
    if base < 4096 then {
        return false
    }
    if base % 4096 != 0 then {
        return false
    }
    if base > stage1_emit_elf_max_base() then {
        return false
    }
    return true
}

// Section permission group: 0 = RX, 1 = R, 2 = RW.
function stage1_emit_elf_group_of(exec: boolean, write: boolean) -> integer {
    if exec then {
        return 0
    }
    if write then {
        return 2
    }
    return 1
}

// Program header flags for a group: PF_R = 4, PF_W = 2, PF_X = 1.
function stage1_emit_elf_group_flags(group: integer) -> integer {
    if group == 0 then {
        return 5
    }
    if group == 2 then {
        return 6
    }
    return 4
}

// Section header flags: SHF_WRITE = 1, SHF_ALLOC = 2, SHF_EXECINSTR = 4.
function stage1_emit_elf_section_sh_flags(exec: boolean, write: boolean) -> integer {
    let mutable flags = 2
    if exec then {
        flags = flags | 4
    }
    if write then {
        flags = flags | 1
    }
    return flags
}

// ---------------------------------------------------------------- validation

function stage1_emit_elf_check_name(name: string) -> Option<Stage1EmitElfError> {
    if name.length() == 0 then {
        return Option.some(value: Stage1EmitElfError.empty_section_name)
    }
    if name.length() > 255 then {
        return Option.some(value: Stage1EmitElfError.invalid_section_name(name: name))
    }
    let mutable i = 0
    while i < name.length() {
        let code = name[i] as integer
        if code <= 32 or code > 126 then {
            return Option.some(value: Stage1EmitElfError.invalid_section_name(name: name))
        }
        i += 1
    }
    if name == ".shstrtab" or name == ".symtab" or name == ".strtab" then {
        return Option.some(value: Stage1EmitElfError.reserved_section_name(name: name))
    }
    return Option.none
}

function stage1_emit_elf_check_section_fields(name: string, data: Bytes, exec: boolean, write: boolean, align: integer) -> Option<Stage1EmitElfError> {
    when stage1_emit_elf_check_name(name) is {
        Option.some(value: problem) => { return Option.some(value: problem) }
        Option.none => { }
    }
    if bytes.length(data) == 0 then {
        return Option.some(value: Stage1EmitElfError.empty_section(name: name))
    }
    if exec and write then {
        return Option.some(value: Stage1EmitElfError.conflicting_permissions(name: name))
    }
    if align < 1 or align > stage1_emit_elf_page_size() then {
        return Option.some(value: Stage1EmitElfError.invalid_alignment(section: name, alignment: align))
    }
    if not stage1_emit_elf_is_power_of_two(align) then {
        return Option.some(value: Stage1EmitElfError.invalid_alignment(section: name, alignment: align))
    }
    return Option.none
}

function stage1_emit_elf_name_used(sections: [Stage1EmitElfSection], count: integer, name: string) -> boolean {
    let mutable i = 0
    while i < count {
        if sections[i].sec_name == name then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_emit_elf_validate_builder(b: Stage1EmitElfBuilder) -> Option<Stage1EmitElfError> {
    if not stage1_emit_elf_valid_base(b.eb_base) then {
        return Option.some(value: Stage1EmitElfError.invalid_base(base: b.eb_base))
    }
    if b.eb_sections.length() == 0 then {
        return Option.some(value: Stage1EmitElfError.no_sections)
    }
    let mutable has_exec = false
    let mutable i = 0
    while i < b.eb_sections.length() {
        let sec = b.eb_sections[i]
        when stage1_emit_elf_check_section_fields(sec.sec_name, sec.sec_data, sec.sec_exec, sec.sec_write, sec.sec_align) is {
            Option.some(value: problem) => { return Option.some(value: problem) }
            Option.none => { }
        }
        if stage1_emit_elf_name_used(b.eb_sections, i, sec.sec_name) then {
            return Option.some(value: Stage1EmitElfError.duplicate_section(name: sec.sec_name))
        }
        if sec.sec_exec then {
            has_exec = true
        }
        i += 1
    }
    if not has_exec then {
        return Option.some(value: Stage1EmitElfError.no_executable_section)
    }
    return Option.none
}

// ---------------------------------------------------------------- builder API

function stage1_emit_elf_new() -> Stage1EmitElfBuilder {
    return Stage1EmitElfBuilder(
        eb_base: 0x400000,
        eb_entry: Option.none,
        eb_sections: [])
}

function stage1_emit_elf_new_with_base(base: integer) -> Result<Stage1EmitElfBuilder, Stage1EmitElfError> {
    if not stage1_emit_elf_valid_base(base) then {
        return Result.error(problem: Stage1EmitElfError.invalid_base(base: base))
    }
    return Result.ok(value: Stage1EmitElfBuilder(
        eb_base: base,
        eb_entry: Option.none,
        eb_sections: []))
}

function stage1_emit_elf_add_section(mutable b: Stage1EmitElfBuilder, name: string, data: Bytes, exec: boolean, write: boolean) -> Result<unit, Stage1EmitElfError> {
    return stage1_emit_elf_add_section_aligned(b, name, data, exec, write, 16)
}

function stage1_emit_elf_add_section_aligned(mutable b: Stage1EmitElfBuilder, name: string, data: Bytes, exec: boolean, write: boolean, align: integer) -> Result<unit, Stage1EmitElfError> {
    when stage1_emit_elf_check_section_fields(name, data, exec, write, align) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    if stage1_emit_elf_name_used(b.eb_sections, b.eb_sections.length(), name) then {
        return Result.error(problem: Stage1EmitElfError.duplicate_section(name: name))
    }
    b.eb_sections.push(Stage1EmitElfSection(
        sec_name: name,
        sec_data: bytes.copy(data),
        sec_exec: exec,
        sec_write: write,
        sec_align: align))
    return Result.ok(value: ())
}

function stage1_emit_elf_set_entry(mutable b: Stage1EmitElfBuilder, entry: integer) {
    b.eb_entry = Option.some(value: entry)
    return
}

// ---------------------------------------------------------------- layout

function stage1_emit_elf_build_shstrtab(sections: [Stage1EmitElfSection]) -> Stage1EmitElfStrNames {
    let mutable data = bytes.new()
    let mutable offsets: [integer] = []
    bytes.append(data, 0)
    let mutable i = 0
    while i < sections.length() {
        offsets.push(bytes.length(data))
        bytes.append_string(data, sections[i].sec_name)
        bytes.append(data, 0)
        i += 1
    }
    let self_offset = bytes.length(data)
    bytes.append_string(data, ".shstrtab")
    bytes.append(data, 0)
    return Stage1EmitElfStrNames(
        sn_data: data,
        sn_offsets: offsets,
        sn_self_offset: self_offset)
}

function stage1_emit_elf_group_present(sections: [Stage1EmitElfSection], group: integer) -> boolean {
    let mutable i = 0
    while i < sections.length() {
        if stage1_emit_elf_group_of(sections[i].sec_exec, sections[i].sec_write) == group then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_emit_elf_check_overlaps(placed: [Stage1EmitElfPlaced]) -> Option<Stage1EmitElfError> {
    let mutable i = 0
    while i < placed.length() {
        let mutable j = i + 1
        while j < placed.length() {
            let first = placed[i]
            let second = placed[j]
            let first_file_end = first.pl_offset + first.pl_size
            let second_file_end = second.pl_offset + second.pl_size
            let first_addr_end = first.pl_vaddr + first.pl_size
            let second_addr_end = second.pl_vaddr + second.pl_size
            let files_overlap = first.pl_offset < second_file_end and second.pl_offset < first_file_end
            let addrs_overlap = first.pl_vaddr < second_addr_end and second.pl_vaddr < first_addr_end
            if files_overlap or addrs_overlap then {
                return Option.some(value: Stage1EmitElfError.section_overlap(
                    first: first.pl_name,
                    second: second.pl_name))
            }
            j += 1
        }
        i += 1
    }
    return Option.none
}

function stage1_emit_elf_compute_layout(b: Stage1EmitElfBuilder) -> Result<Stage1EmitElfLayout, Stage1EmitElfError> {
    let sections = b.eb_sections
    let n = sections.length()
    let names = stage1_emit_elf_build_shstrtab(sections)

    let mutable phnum = 0
    let mutable g = 0
    while g < 3 {
        if stage1_emit_elf_group_present(sections, g) then {
            phnum += 1
        }
        g += 1
    }

    // Placeholders in add order; replaced with final offsets during grouping.
    let mutable placed: [Stage1EmitElfPlaced] = []
    let mutable pi = 0
    while pi < n {
        placed.push(Stage1EmitElfPlaced(
            pl_name: sections[pi].sec_name,
            pl_data: sections[pi].sec_data,
            pl_size: bytes.length(sections[pi].sec_data),
            pl_exec: sections[pi].sec_exec,
            pl_write: sections[pi].sec_write,
            pl_align: sections[pi].sec_align,
            pl_offset: 0,
            pl_vaddr: 0,
            pl_sh_name: names.sn_offsets[pi],
            pl_group: stage1_emit_elf_group_of(sections[pi].sec_exec, sections[pi].sec_write)))
        pi += 1
    }

    let page = stage1_emit_elf_page_size()
    let header_end = 64 + phnum * 56
    let mutable cur_offset = header_end
    let mutable cur_vaddr = b.eb_base + header_end
    let mutable first_segment = true
    let mutable segments: [Stage1EmitElfSegment] = []

    g = 0
    while g < 3 {
        if stage1_emit_elf_group_present(sections, g) then {
            let mutable seg_offset = 0
            let mutable seg_vaddr = 0
            let mutable seg_delta = 0
            if first_segment then {
                seg_offset = 0
                seg_vaddr = b.eb_base
                seg_delta = b.eb_base
                cur_offset = header_end
                cur_vaddr = b.eb_base + header_end
                first_segment = false
            } else {
                seg_offset = stage1_emit_elf_align_up(cur_offset, page)
                seg_vaddr = stage1_emit_elf_align_up(cur_vaddr, page)
                seg_delta = seg_vaddr - seg_offset
                cur_offset = seg_offset
                cur_vaddr = seg_vaddr
            }
            let mutable si = 0
            while si < n {
                if stage1_emit_elf_group_of(sections[si].sec_exec, sections[si].sec_write) == g then {
                    let sec_align = sections[si].sec_align
                    cur_offset = stage1_emit_elf_align_up(cur_offset, sec_align)
                    let sec_offset = cur_offset
                    let sec_vaddr = sec_offset + seg_delta
                    let sec_size = bytes.length(sections[si].sec_data)
                    placed[si] = Stage1EmitElfPlaced(
                        pl_name: sections[si].sec_name,
                        pl_data: sections[si].sec_data,
                        pl_size: sec_size,
                        pl_exec: sections[si].sec_exec,
                        pl_write: sections[si].sec_write,
                        pl_align: sec_align,
                        pl_offset: sec_offset,
                        pl_vaddr: sec_vaddr,
                        pl_sh_name: names.sn_offsets[si],
                        pl_group: g)
                    cur_offset = sec_offset + sec_size
                    cur_vaddr = sec_vaddr + sec_size
                }
                si += 1
            }
            let seg_filesz = cur_offset - seg_offset
            segments.push(Stage1EmitElfSegment(
                sg_flags: stage1_emit_elf_group_flags(g),
                sg_offset: seg_offset,
                sg_vaddr: seg_vaddr,
                sg_filesz: seg_filesz,
                sg_memsz: seg_filesz))
        }
        g += 1
    }

    when stage1_emit_elf_check_overlaps(placed) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }

    let shstr_offset = stage1_emit_elf_align_up(cur_offset, 8)
    let shstr_size = bytes.length(names.sn_data)
    let shoff = stage1_emit_elf_align_up(shstr_offset + shstr_size, 8)
    let shnum = n + 2
    let total = shoff + shnum * 64
    if total > stage1_emit_elf_max_image() then {
        return Result.error(problem: Stage1EmitElfError.image_too_large(size: total))
    }

    let mutable entry = b.eb_base
    let mutable found_exec = false
    let mutable ei = 0
    while ei < n {
        if placed[ei].pl_exec and not found_exec then {
            entry = placed[ei].pl_vaddr
            found_exec = true
        }
        ei += 1
    }
    when b.eb_entry is {
        Option.some(value: requested) => {
            let mutable inside_exec = false
            let mutable ri = 0
            while ri < n {
                let ps = placed[ri]
                if ps.pl_exec and requested >= ps.pl_vaddr and requested < ps.pl_vaddr + ps.pl_size then {
                    inside_exec = true
                }
                ri += 1
            }
            if not inside_exec then {
                return Result.error(problem: Stage1EmitElfError.entry_out_of_range(entry: requested))
            }
            entry = requested
        }
        Option.none => { }
    }

    return Result.ok(value: Stage1EmitElfLayout(
        ly_sections: placed,
        ly_segments: segments,
        ly_entry: entry,
        ly_shstrtab: names.sn_data,
        ly_shstrtab_name: names.sn_self_offset,
        ly_shstr_offset: shstr_offset,
        ly_shoff: shoff,
        ly_shnum: shnum,
        ly_shstrndx: n + 1,
        ly_total: total))
}

// ---------------------------------------------------------------- byte writing

function stage1_emit_elf_append_u16(mutable out: Bytes, value: integer) {
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
    return
}

function stage1_emit_elf_append_u32(mutable out: Bytes, value: integer) {
    stage1_emit_elf_append_u16(out, value & 65535)
    stage1_emit_elf_append_u16(out, (value >> 16) & 65535)
    return
}

function stage1_emit_elf_append_u64(mutable out: Bytes, value: integer) {
    stage1_emit_elf_append_u32(out, value & 4294967295)
    stage1_emit_elf_append_u32(out, (value >> 32) & 4294967295)
    return
}

function stage1_emit_elf_append_zeros(mutable out: Bytes, count: integer) {
    let mutable i = 0
    while i < count {
        bytes.append(out, 0)
        i += 1
    }
    return
}

function stage1_emit_elf_append_padding_to(mutable out: Bytes, target: integer) -> boolean {
    if target < bytes.length(out) then {
        return false
    }
    while bytes.length(out) < target {
        bytes.append(out, 0)
    }
    return true
}

function stage1_emit_elf_write_image(layout: Stage1EmitElfLayout) -> Result<Bytes, Stage1EmitElfError> {
    let mutable out = bytes.new()
    let phnum = layout.ly_segments.length()

    // Elf64_Ehdr (64 bytes)
    bytes.append(out, 127)
    bytes.append(out, 69)
    bytes.append(out, 76)
    bytes.append(out, 70)
    bytes.append(out, 2)
    bytes.append(out, 1)
    bytes.append(out, 1)
    bytes.append(out, 0)
    stage1_emit_elf_append_zeros(out, 8)
    stage1_emit_elf_append_u16(out, 2)
    stage1_emit_elf_append_u16(out, 62)
    stage1_emit_elf_append_u32(out, 1)
    stage1_emit_elf_append_u64(out, layout.ly_entry)
    stage1_emit_elf_append_u64(out, 64)
    stage1_emit_elf_append_u64(out, layout.ly_shoff)
    stage1_emit_elf_append_u32(out, 0)
    stage1_emit_elf_append_u16(out, 64)
    stage1_emit_elf_append_u16(out, 56)
    stage1_emit_elf_append_u16(out, phnum)
    stage1_emit_elf_append_u16(out, 64)
    stage1_emit_elf_append_u16(out, layout.ly_shnum)
    stage1_emit_elf_append_u16(out, layout.ly_shstrndx)
    if bytes.length(out) != 64 then {
        return Result.error(problem: Stage1EmitElfError.layout_inconsistent)
    }

    // Elf64_Phdr (56 bytes each), one PT_LOAD per permission group.
    let mutable si = 0
    while si < phnum {
        let sg = layout.ly_segments[si]
        stage1_emit_elf_append_u32(out, 1)
        stage1_emit_elf_append_u32(out, sg.sg_flags)
        stage1_emit_elf_append_u64(out, sg.sg_offset)
        stage1_emit_elf_append_u64(out, sg.sg_vaddr)
        stage1_emit_elf_append_u64(out, sg.sg_vaddr)
        stage1_emit_elf_append_u64(out, sg.sg_filesz)
        stage1_emit_elf_append_u64(out, sg.sg_memsz)
        stage1_emit_elf_append_u64(out, stage1_emit_elf_page_size())
        si += 1
    }
    if bytes.length(out) != 64 + phnum * 56 then {
        return Result.error(problem: Stage1EmitElfError.layout_inconsistent)
    }

    // Section payloads in segment order (matches layout order exactly).
    let mutable g = 0
    while g < 3 {
        let mutable i = 0
        while i < layout.ly_sections.length() {
            let ps = layout.ly_sections[i]
            if ps.pl_group == g then {
                if not stage1_emit_elf_append_padding_to(out, ps.pl_offset) then {
                    return Result.error(problem: Stage1EmitElfError.layout_inconsistent)
                }
                bytes.append_bytes(out, ps.pl_data)
            }
            i += 1
        }
        g += 1
    }

    if not stage1_emit_elf_append_padding_to(out, layout.ly_shstr_offset) then {
        return Result.error(problem: Stage1EmitElfError.layout_inconsistent)
    }
    bytes.append_bytes(out, layout.ly_shstrtab)

    if not stage1_emit_elf_append_padding_to(out, layout.ly_shoff) then {
        return Result.error(problem: Stage1EmitElfError.layout_inconsistent)
    }

    // Section 0: SHT_NULL (64 zero bytes).
    stage1_emit_elf_append_zeros(out, 64)

    // Section headers for added sections in add order.
    let mutable hi = 0
    while hi < layout.ly_sections.length() {
        let ps = layout.ly_sections[hi]
        stage1_emit_elf_append_u32(out, ps.pl_sh_name)
        stage1_emit_elf_append_u32(out, 1)
        stage1_emit_elf_append_u64(out, stage1_emit_elf_section_sh_flags(ps.pl_exec, ps.pl_write))
        stage1_emit_elf_append_u64(out, ps.pl_vaddr)
        stage1_emit_elf_append_u64(out, ps.pl_offset)
        stage1_emit_elf_append_u64(out, ps.pl_size)
        stage1_emit_elf_append_u32(out, 0)
        stage1_emit_elf_append_u32(out, 0)
        stage1_emit_elf_append_u64(out, ps.pl_align)
        stage1_emit_elf_append_u64(out, 0)
        hi += 1
    }

    // Final section header: .shstrtab (SHT_STRTAB = 3).
    stage1_emit_elf_append_u32(out, layout.ly_shstrtab_name)
    stage1_emit_elf_append_u32(out, 3)
    stage1_emit_elf_append_u64(out, 0)
    stage1_emit_elf_append_u64(out, 0)
    stage1_emit_elf_append_u64(out, layout.ly_shstr_offset)
    stage1_emit_elf_append_u64(out, bytes.length(layout.ly_shstrtab))
    stage1_emit_elf_append_u32(out, 0)
    stage1_emit_elf_append_u32(out, 0)
    stage1_emit_elf_append_u64(out, 1)
    stage1_emit_elf_append_u64(out, 0)

    if bytes.length(out) != layout.ly_total then {
        return Result.error(problem: Stage1EmitElfError.layout_inconsistent)
    }
    return Result.ok(value: out)
}

function stage1_emit_elf_build_image(b: Stage1EmitElfBuilder) -> Result<Bytes, Stage1EmitElfError> {
    when stage1_emit_elf_validate_builder(b) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    when stage1_emit_elf_compute_layout(b) is {
        Result.ok(value: layout) => {
            return stage1_emit_elf_write_image(layout)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: Stage1EmitElfError.layout_inconsistent)
}

// ---------------------------------------------------------------- read-back helpers

function stage1_emit_elf_read_u8(data: Bytes, offset: integer) -> Option<integer> {
    if offset < 0 then {
        return Option.none
    }
    return bytes.get(data, offset)
}

function stage1_emit_elf_read_u16(data: Bytes, offset: integer) -> Option<integer> {
    let low = stage1_emit_elf_read_u8(data, offset)
    let high = stage1_emit_elf_read_u8(data, offset + 1)
    when low is {
        Option.some(value: lo) => {
            when high is {
                Option.some(value: hi) => {
                    return Option.some(value: lo | (hi << 8))
                }
                Option.none => { }
            }
        }
        Option.none => { }
    }
    return Option.none
}

function stage1_emit_elf_read_u32(data: Bytes, offset: integer) -> Option<integer> {
    let low = stage1_emit_elf_read_u16(data, offset)
    let high = stage1_emit_elf_read_u16(data, offset + 2)
    when low is {
        Option.some(value: lo) => {
            when high is {
                Option.some(value: hi) => {
                    return Option.some(value: lo | (hi << 16))
                }
                Option.none => { }
            }
        }
        Option.none => { }
    }
    return Option.none
}

function stage1_emit_elf_read_u64(data: Bytes, offset: integer) -> Option<integer> {
    let low = stage1_emit_elf_read_u32(data, offset)
    let high = stage1_emit_elf_read_u32(data, offset + 4)
    when low is {
        Option.some(value: lo) => {
            when high is {
                Option.some(value: hi) => {
                    return Option.some(value: lo | (hi << 32))
                }
                Option.none => { }
            }
        }
        Option.none => { }
    }
    return Option.none
}
