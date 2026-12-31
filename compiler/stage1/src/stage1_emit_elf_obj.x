// X stage1 self-hosting compiler: pure-X ELF64 (x86_64) relocatable object writer
// (module stage1_emit_elf_obj)
//
// Deterministic, from-scratch ELF64 ET_REL builder for the future native
// backend and runtime-as-object workflows.  It writes:
//   - ELF64 little-endian header (ELFCLASS64, ELFDATA2LSB, ET_REL, EM_X86_64)
//     with e_entry = 0, e_phoff = 0, e_phentsize = 0, e_phnum = 0, and
//     e_shoff 8-byte aligned.
//   - section header table: NULL first, then user sections in add order, then
//     one `.rela.<section>` (SHT_RELA, sh_link = .symtab, sh_info = target
//     section, entSize 24, addralign 8) per section that has relocations,
//     then `.symtab`, `.strtab`, and `.shstrtab`.  Every user section has
//     sh_addr = 0; NOBITS sections (.bss) consume no file bytes.
//   - `.symtab` entries (24 bytes each): null symbol at index 0, then every
//     LOCAL symbol in add order, then every GLOBAL symbol in add order.  The
//     writer performs this stable partition itself (locals first, as required
//     by ELF) and remaps relocation symbol indices; `.symtab` sh_info holds
//     the index of the first global symbol.
//   - `.rela.*` entries (24 bytes each): r_offset, r_info = (sym << 32) | type,
//     r_addend (signed 64-bit two's complement).
//   - `.strtab` and `.shstrtab`: NUL-prefixed string tables (long names are
//     supported; names may be up to 1024 printable ASCII characters).
//   - alignment padding between sections and before the section header table.
//
// Public API (module-qualified calls use the `stage1_emit_elf_obj.` prefix):
//   stage1_emit_elf_obj_new() -> Stage1EmitElfObjBuilder
//   stage1_emit_elf_obj_add_section(mutable b, name, data, alloc, exec, write)
//       -> Result<unit, Stage1EmitElfObjError>            (default align 16)
//   stage1_emit_elf_obj_add_section_aligned(mutable b, name, data,
//       alloc, exec, write, align) -> Result<unit, Stage1EmitElfObjError>
//   stage1_emit_elf_obj_add_bss(mutable b, name, size)
//       -> Result<unit, Stage1EmitElfObjError>            (default align 8)
//   stage1_emit_elf_obj_add_bss_aligned(mutable b, name, size, align)
//       -> Result<unit, Stage1EmitElfObjError>
//   stage1_emit_elf_obj_section_index(b, name) -> Option<integer>
//   stage1_emit_elf_obj_add_symbol(mutable b, name, binding, sym_type,
//       section, value, size) -> Result<integer, Stage1EmitElfObjError>
//       (returns an API symbol handle: 0-based add order)
//   stage1_emit_elf_obj_add_local(mutable b, name, sym_type, section,
//       value, size) -> Result<integer, Stage1EmitElfObjError>
//   stage1_emit_elf_obj_add_global(mutable b, name, sym_type, section,
//       value, size) -> Result<integer, Stage1EmitElfObjError>
//   stage1_emit_elf_obj_add_undef(mutable b, name)
//       -> Result<integer, Stage1EmitElfObjError>
//   stage1_emit_elf_obj_add_relocation(mutable b, section, offset,
//       symbol_handle, reloc_type, addend) -> Result<unit, Stage1EmitElfObjError>
//   stage1_emit_elf_obj_build(b) -> Result<Bytes, Stage1EmitElfObjError>
//   stage1_emit_elf_obj_error_text(err) -> string
//   stage1_emit_elf_obj_error_tag(err) -> string
//   stage1_emit_elf_obj_reloc_width(reloc_type) -> integer
//   stage1_emit_elf_obj_read_u8/u16/u32/u64(data, offset) -> Option<integer>
//
// Key constants (module-qualified, e.g. stage1_emit_elf_obj.STB_GLOBAL):
//   Bindings: STB_LOCAL (0), STB_GLOBAL (1).
//   Symbol types: STT_NOTYPE (0), STT_OBJECT (1), STT_FUNC (2).
//   Section indices: SHN_UNDEF (0); user sections are 1-based in add order.
//   Relocation types: R_X86_64_64 (1, width 8), PC32 (2, 4), PLT32 (4, 4),
//     GOTPCREL (9, 4), 32 (10, 4), 32S (11, 4), 16 (12, 2), PC16 (13, 2),
//     8 (14, 1), PC8 (15, 1), PC64 (24, 8).
//   Section types/flags: SHT_PROGBITS (1), SHT_SYMTAB (2), SHT_STRTAB (3),
//     SHT_RELA (4), SHT_NOBITS (8), SHF_WRITE (1), SHF_ALLOC (2),
//     SHF_EXECINSTR (4), SHF_INFO_LINK (0x40).
//
// Validation and ordering rules:
//   - Sections are added before symbols, symbols before relocations.  Section
//     indices used by symbols and relocations are 1-based add-order indices
//     (use section_index to resolve a name).
//   - Section names are 1..1024 printable ASCII characters (codes 33..126),
//     unique, and may not be `.symtab`, `.strtab`, `.shstrtab`, `.rela`, or
//     start with `.rela.` (the writer owns those).  Section payloads must be
//     non-empty (PROGBITS: >= 1 byte; NOBITS: size >= 1).
//   - Section alignment must be a power of two in 1..4096.  Writable and
//     executable at once is rejected.  NOBITS sections are created by
//     add_bss / add_bss_aligned (SHF_ALLOC | SHF_WRITE).
//   - Symbol names are 1..1024 printable ASCII characters and unique across
//     all symbols (locals and globals alike).  An undefined symbol
//     (section = SHN_UNDEF = 0) must be GLOBAL with value 0 and size 0.  A
//     defined symbol must have value >= 0, size >= 0, value <= section size
//     and value + size <= section size.
//   - Relocations target a non-NOBITS section; offset must be >= 0 and
//     offset + type width <= section size; symbol_handle must be a handle
//     returned by add_symbol/add_local/add_global/add_undef.
//   - Relocation symbol handles are API symbol handles (0-based add order,
//     including symbols added before and after); the writer maps them to the
//     final ELF symbol table index after the locals-first partition.
//   - build() validates the whole builder again before laying out bytes and
//     never mutates the builder; building twice yields identical bytes.
//
// Scope / limitations (intentional for this writer):
//   - x86_64 little-endian ET_REL only: no program headers/segments, no
//     section groups (SHF_GROUP / SHT_GROUP), COMDAT, TLS, note, unwind,
//     debug, or symbol versioning support.
//   - Symbol table has no STT_FILE or STT_SECTION entries; callers that want
//     a relocation against a section create a local symbol at offset 0.
//   - Binding supports LOCAL and GLOBAL only (no WEAK); symbol visibility is
//     always STV_DEFAULT (st_other = 0); no SHN_ABS/SHN_COMMON.
//   - Relocation types are limited to the fixed list above; R_X86_64_NONE is
//     not accepted and relocations always reference a real symbol.
//   - No overlap check between relocations in the same section; `.rela.*`
//     entries are emitted in relocation add order (not sorted by offset).
//   - Section alignment cap is 4096 (page size) and total object size cap is
//     2 GiB, matching stage1_emit_elf; section count is capped by ELF64
//     e_shnum (<= 65535) and symbols by the 32-bit r_info symbol field.
//   - No compression, no extended section numbering (e_shnum >= SHN_LORESERVE
//     / SHN_XINDEX), and no `.note.GNU-stack` synthesis.

module stage1_emit_elf_obj

import bytes
import strings

// ---------------------------------------------------------------- constants

constant STB_LOCAL = 0
constant STB_GLOBAL = 1

constant STT_NOTYPE = 0
constant STT_OBJECT = 1
constant STT_FUNC = 2

constant SHN_UNDEF = 0

constant SHT_NULL = 0
constant SHT_PROGBITS = 1
constant SHT_SYMTAB = 2
constant SHT_STRTAB = 3
constant SHT_RELA = 4
constant SHT_NOBITS = 8

constant SHF_WRITE = 1
constant SHF_ALLOC = 2
constant SHF_EXECINSTR = 4
constant SHF_INFO_LINK = 64

constant R_X86_64_64 = 1
constant R_X86_64_PC32 = 2
constant R_X86_64_PLT32 = 4
constant R_X86_64_GOTPCREL = 9
constant R_X86_64_32 = 10
constant R_X86_64_32S = 11
constant R_X86_64_16 = 12
constant R_X86_64_PC16 = 13
constant R_X86_64_8 = 14
constant R_X86_64_PC8 = 15
constant R_X86_64_PC64 = 24

constant STAGE1_EMIT_ELF_OBJ_ELF_HEADER_SIZE = 64
constant STAGE1_EMIT_ELF_OBJ_SECTION_HEADER_SIZE = 64
constant STAGE1_EMIT_ELF_OBJ_SYMBOL_SIZE = 24
constant STAGE1_EMIT_ELF_OBJ_RELA_SIZE = 24
constant STAGE1_EMIT_ELF_OBJ_MAX_NAME = 1024
constant STAGE1_EMIT_ELF_OBJ_MAX_ALIGN = 4096
constant STAGE1_EMIT_ELF_OBJ_MAX_OBJECT = 2147483647
constant STAGE1_EMIT_ELF_OBJ_MAX_SYMBOLS = 2147483647
constant STAGE1_EMIT_ELF_OBJ_MAX_SECTIONS = 65535

// ---------------------------------------------------------------- errors

choice Stage1EmitElfObjError {
    empty_section_name,
    invalid_section_name(name: string),
    reserved_section_name(name: string),
    duplicate_section(name: string),
    empty_section(name: string),
    invalid_section_alignment(section: string, alignment: integer),
    conflicting_permissions(name: string),
    duplicate_generated_section(name: string),
    no_sections,
    too_many_sections(count: integer),
    empty_symbol_name,
    invalid_symbol_name(name: string),
    duplicate_symbol(name: string),
    invalid_symbol_binding(name: string, binding: integer),
    invalid_symbol_type(name: string, sym_type: integer),
    invalid_symbol_section(name: string, section: integer),
    local_undefined_symbol(name: string),
    invalid_symbol_value(name: string, value: integer),
    invalid_symbol_size(name: string, size: integer),
    symbol_out_of_range(name: string, value: integer, size: integer, section_size: integer),
    too_many_symbols(count: integer),
    invalid_relocation_type(reloc_type: integer),
    invalid_relocation_section(section: integer),
    relocation_on_nobits(section: string),
    invalid_relocation_offset(section: string, offset: integer, size: integer, width: integer),
    invalid_relocation_symbol(symbol: integer),
    object_too_large(size: integer),
    layout_inconsistent,
}

function stage1_emit_elf_obj_error_text(err: Stage1EmitElfObjError) -> string {
    when err is {
        Stage1EmitElfObjError.empty_section_name => {
            return "section name must not be empty"
        }
        Stage1EmitElfObjError.invalid_section_name(name: value) => {
            return "section name `" + value +
                "` must contain 1..1024 printable ASCII characters"
        }
        Stage1EmitElfObjError.reserved_section_name(name: value) => {
            return "section name `" + value + "` is reserved by the ELF object writer"
        }
        Stage1EmitElfObjError.duplicate_section(name: value) => {
            return "section `" + value + "` is already defined"
        }
        Stage1EmitElfObjError.empty_section(name: value) => {
            return "section `" + value +
                "` must be non-empty (at least one byte for PROGBITS, nonzero size for NOBITS)"
        }
        Stage1EmitElfObjError.invalid_section_alignment(section: name, alignment: value) => {
            return "section `" + name + "` has invalid alignment " + string(value) +
                " (must be a power of two in 1..4096)"
        }
        Stage1EmitElfObjError.conflicting_permissions(name: value) => {
            return "section `" + value + "` cannot be both writable and executable"
        }
        Stage1EmitElfObjError.duplicate_generated_section(name: value) => {
            return "generated relocation section `" + value +
                "` collides with another section name"
        }
        Stage1EmitElfObjError.no_sections => {
            return "ELF object needs at least one section"
        }
        Stage1EmitElfObjError.too_many_sections(count: value) => {
            return "ELF object has too many sections (" + string(value) +
                "; ELF64 e_shnum holds at most 65535)"
        }
        Stage1EmitElfObjError.empty_symbol_name => {
            return "symbol name must not be empty"
        }
        Stage1EmitElfObjError.invalid_symbol_name(name: value) => {
            return "symbol name `" + value +
                "` must contain 1..1024 printable ASCII characters"
        }
        Stage1EmitElfObjError.duplicate_symbol(name: value) => {
            return "symbol `" + value + "` is already defined"
        }
        Stage1EmitElfObjError.invalid_symbol_binding(name: value, binding: b) => {
            return "symbol `" + value + "` has invalid binding " + string(b) +
                " (must be STB_LOCAL=0 or STB_GLOBAL=1)"
        }
        Stage1EmitElfObjError.invalid_symbol_type(name: value, sym_type: t) => {
            return "symbol `" + value + "` has invalid type " + string(t) +
                " (must be STT_NOTYPE=0, STT_OBJECT=1 or STT_FUNC=2)"
        }
        Stage1EmitElfObjError.invalid_symbol_section(name: symbol_name, section: s) => {
            return "symbol `" + symbol_name + "` references invalid section index " + string(s)
        }
        Stage1EmitElfObjError.local_undefined_symbol(name: value) => {
            return "local symbol `" + value + "` cannot be undefined (SHN_UNDEF)"
        }
        Stage1EmitElfObjError.invalid_symbol_value(name: symbol_name, value: v) => {
            return "symbol `" + symbol_name + "` has invalid value " + string(v) +
                " (must be nonnegative; undefined symbols must use 0)"
        }
        Stage1EmitElfObjError.invalid_symbol_size(name: symbol_name, size: s) => {
            return "symbol `" + symbol_name + "` has invalid size " + string(s) +
                " (must be nonnegative; undefined symbols must use 0)"
        }
        Stage1EmitElfObjError.symbol_out_of_range(name: symbol_name, value: v, size: s, section_size: limit) => {
            return "symbol `" + symbol_name + "` (value " + string(v) + ", size " + string(s) +
                ") does not fit in section of size " + string(limit)
        }
        Stage1EmitElfObjError.too_many_symbols(count: value) => {
            return "ELF object has too many symbols (" + string(value) + ")"
        }
        Stage1EmitElfObjError.invalid_relocation_type(reloc_type: value) => {
            return "unsupported x86_64 relocation type " + string(value)
        }
        Stage1EmitElfObjError.invalid_relocation_section(section: value) => {
            return "relocation targets invalid section index " + string(value)
        }
        Stage1EmitElfObjError.relocation_on_nobits(section: value) => {
            return "relocation cannot target NOBITS section `" + value + "`"
        }
        Stage1EmitElfObjError.invalid_relocation_offset(section: name, offset: off, size: limit, width: w) => {
            return "relocation at offset " + string(off) + " (width " + string(w) +
                ") is outside section `" + name + "` of size " + string(limit)
        }
        Stage1EmitElfObjError.invalid_relocation_symbol(symbol: value) => {
            return "relocation references invalid symbol handle " + string(value)
        }
        Stage1EmitElfObjError.object_too_large(size: value) => {
            return "ELF object size " + string(value) +
                " exceeds the supported 2 GiB limit"
        }
        Stage1EmitElfObjError.layout_inconsistent => {
            return "internal ELF object layout inconsistency"
        }
    }
    return "unknown ELF object writer error"
}

// choice equality helper for tests/callers: stable short tag per constructor.
function stage1_emit_elf_obj_error_tag(err: Stage1EmitElfObjError) -> string {
    when err is {
        Stage1EmitElfObjError.empty_section_name => { return "empty_section_name" }
        Stage1EmitElfObjError.invalid_section_name(name: _) => { return "invalid_section_name" }
        Stage1EmitElfObjError.reserved_section_name(name: _) => { return "reserved_section_name" }
        Stage1EmitElfObjError.duplicate_section(name: _) => { return "duplicate_section" }
        Stage1EmitElfObjError.empty_section(name: _) => { return "empty_section" }
        Stage1EmitElfObjError.invalid_section_alignment(section: _, alignment: _) => { return "invalid_section_alignment" }
        Stage1EmitElfObjError.conflicting_permissions(name: _) => { return "conflicting_permissions" }
        Stage1EmitElfObjError.duplicate_generated_section(name: _) => { return "duplicate_generated_section" }
        Stage1EmitElfObjError.no_sections => { return "no_sections" }
        Stage1EmitElfObjError.too_many_sections(count: _) => { return "too_many_sections" }
        Stage1EmitElfObjError.empty_symbol_name => { return "empty_symbol_name" }
        Stage1EmitElfObjError.invalid_symbol_name(name: _) => { return "invalid_symbol_name" }
        Stage1EmitElfObjError.duplicate_symbol(name: _) => { return "duplicate_symbol" }
        Stage1EmitElfObjError.invalid_symbol_binding(name: _, binding: _) => { return "invalid_symbol_binding" }
        Stage1EmitElfObjError.invalid_symbol_type(name: _, sym_type: _) => { return "invalid_symbol_type" }
        Stage1EmitElfObjError.invalid_symbol_section(name: _, section: _) => { return "invalid_symbol_section" }
        Stage1EmitElfObjError.local_undefined_symbol(name: _) => { return "local_undefined_symbol" }
        Stage1EmitElfObjError.invalid_symbol_value(name: _, value: _) => { return "invalid_symbol_value" }
        Stage1EmitElfObjError.invalid_symbol_size(name: _, size: _) => { return "invalid_symbol_size" }
        Stage1EmitElfObjError.symbol_out_of_range(name: _, value: _, size: _, section_size: _) => { return "symbol_out_of_range" }
        Stage1EmitElfObjError.too_many_symbols(count: _) => { return "too_many_symbols" }
        Stage1EmitElfObjError.invalid_relocation_type(reloc_type: _) => { return "invalid_relocation_type" }
        Stage1EmitElfObjError.invalid_relocation_section(section: _) => { return "invalid_relocation_section" }
        Stage1EmitElfObjError.relocation_on_nobits(section: _) => { return "relocation_on_nobits" }
        Stage1EmitElfObjError.invalid_relocation_offset(section: _, offset: _, size: _, width: _) => { return "invalid_relocation_offset" }
        Stage1EmitElfObjError.invalid_relocation_symbol(symbol: _) => { return "invalid_relocation_symbol" }
        Stage1EmitElfObjError.object_too_large(size: _) => { return "object_too_large" }
        Stage1EmitElfObjError.layout_inconsistent => { return "layout_inconsistent" }
    }
    return "unknown"
}

// ---------------------------------------------------------------- data model

record Stage1EmitElfObjSection {
    os_name: string,
    os_data: Bytes,
    os_size: integer,
    os_nobits: boolean,
    os_alloc: boolean,
    os_exec: boolean,
    os_write: boolean,
    os_align: integer,
}

record Stage1EmitElfObjSymbol {
    sy_name: string,
    sy_binding: integer,
    sy_type: integer,
    sy_section: integer,
    sy_value: integer,
    sy_size: integer,
}

record Stage1EmitElfObjRelocation {
    rl_section: integer,
    rl_offset: integer,
    rl_symbol: integer,
    rl_type: integer,
    rl_addend: integer,
}

record Stage1EmitElfObjBuilder {
    ob_sections: [Stage1EmitElfObjSection],
    ob_symbols: [Stage1EmitElfObjSymbol],
    ob_relocations: [Stage1EmitElfObjRelocation],
}

record Stage1EmitElfObjRelaGroup {
    rg_target: integer,
    rg_name: string,
    rg_count: integer,
    rg_reloc_indices: [integer],
}

record Stage1EmitElfObjSymtabPlan {
    sp_symtab: Bytes,
    sp_strtab: Bytes,
    sp_count: integer,
    sp_info: integer,
    sp_handle_to_symidx: [integer],
}

record Stage1EmitElfObjStrNames {
    sn_data: Bytes,
    sn_offsets: [integer],
}

record Stage1EmitElfObjOutSection {
    sh_name: string,
    sh_name_offset: integer,
    sh_type: integer,
    sh_flags: integer,
    sh_offset: integer,
    sh_size: integer,
    sh_link: integer,
    sh_info: integer,
    sh_align: integer,
    sh_entsize: integer,
    sh_data: Bytes,
    sh_nobits: boolean,
}

record Stage1EmitElfObjLayout {
    ly_out: [Stage1EmitElfObjOutSection],
    ly_shoff: integer,
    ly_shnum: integer,
    ly_shstrndx: integer,
    ly_total: integer,
}

// ---------------------------------------------------------------- small helpers

function stage1_emit_elf_obj_align_up(value: integer, alignment: integer) -> integer {
    let remainder = value % alignment
    if remainder == 0 then {
        return value
    }
    return value + (alignment - remainder)
}

function stage1_emit_elf_obj_is_power_of_two(value: integer) -> boolean {
    if value <= 0 then {
        return false
    }
    return (value & (value - 1)) == 0
}

function stage1_emit_elf_obj_valid_name(name: string) -> boolean {
    let length = name.length()
    if length < 1 or length > STAGE1_EMIT_ELF_OBJ_MAX_NAME then {
        return false
    }
    let mutable i = 0
    while i < length {
        let code = name[i] as integer
        if code < 33 or code > 126 then {
            return false
        }
        i += 1
    }
    return true
}

function stage1_emit_elf_obj_reserved_section_name(name: string) -> boolean {
    if name == ".symtab" or name == ".strtab" or name == ".shstrtab" then {
        return true
    }
    if name == ".rela" then {
        return true
    }
    if strings.starts_with(name, ".rela.") then {
        return true
    }
    return false
}

function stage1_emit_elf_obj_section_flags(alloc: boolean, exec: boolean, write: boolean) -> integer {
    let mutable flags = 0
    if alloc then {
        flags = flags | SHF_ALLOC
    }
    if write then {
        flags = flags | SHF_WRITE
    }
    if exec then {
        flags = flags | SHF_EXECINSTR
    }
    return flags
}

function stage1_emit_elf_obj_reloc_width(reloc_type: integer) -> integer {
    if reloc_type == R_X86_64_64 then { return 8 }
    if reloc_type == R_X86_64_PC32 then { return 4 }
    if reloc_type == R_X86_64_PLT32 then { return 4 }
    if reloc_type == R_X86_64_GOTPCREL then { return 4 }
    if reloc_type == R_X86_64_32 then { return 4 }
    if reloc_type == R_X86_64_32S then { return 4 }
    if reloc_type == R_X86_64_16 then { return 2 }
    if reloc_type == R_X86_64_PC16 then { return 2 }
    if reloc_type == R_X86_64_8 then { return 1 }
    if reloc_type == R_X86_64_PC8 then { return 1 }
    if reloc_type == R_X86_64_PC64 then { return 8 }
    return 0
}

function stage1_emit_elf_obj_rela_section_name(target_name: string) -> string {
    if target_name.length() > 0 and (target_name[0] as integer) == 46 then {
        return ".rela" + target_name
    }
    return ".rela." + target_name
}

// ---------------------------------------------------------------- validation helpers

function stage1_emit_elf_obj_check_section_fields(name: string, size: integer, exec: boolean, write: boolean, align: integer) -> Option<Stage1EmitElfObjError> {
    if name.length() == 0 then {
        return Option.some(value: Stage1EmitElfObjError.empty_section_name)
    }
    if not stage1_emit_elf_obj_valid_name(name) then {
        return Option.some(value: Stage1EmitElfObjError.invalid_section_name(name: name))
    }
    if stage1_emit_elf_obj_reserved_section_name(name) then {
        return Option.some(value: Stage1EmitElfObjError.reserved_section_name(name: name))
    }
    if size <= 0 then {
        return Option.some(value: Stage1EmitElfObjError.empty_section(name: name))
    }
    if exec and write then {
        return Option.some(value: Stage1EmitElfObjError.conflicting_permissions(name: name))
    }
    if align < 1 or align > STAGE1_EMIT_ELF_OBJ_MAX_ALIGN then {
        return Option.some(value: Stage1EmitElfObjError.invalid_section_alignment(section: name, alignment: align))
    }
    if not stage1_emit_elf_obj_is_power_of_two(align) then {
        return Option.some(value: Stage1EmitElfObjError.invalid_section_alignment(section: name, alignment: align))
    }
    return Option.none
}

function stage1_emit_elf_obj_section_name_used(sections: [Stage1EmitElfObjSection], count: integer, name: string) -> boolean {
    let mutable i = 0
    while i < count {
        if sections[i].os_name == name then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_emit_elf_obj_symbol_name_used(symbols: [Stage1EmitElfObjSymbol], count: integer, name: string) -> boolean {
    let mutable i = 0
    while i < count {
        if symbols[i].sy_name == name then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_emit_elf_obj_check_symbol_fields(b: Stage1EmitElfObjBuilder, name: string, binding: integer, sym_type: integer, section: integer, value: integer, size: integer) -> Option<Stage1EmitElfObjError> {
    if name.length() == 0 then {
        return Option.some(value: Stage1EmitElfObjError.empty_symbol_name)
    }
    if not stage1_emit_elf_obj_valid_name(name) then {
        return Option.some(value: Stage1EmitElfObjError.invalid_symbol_name(name: name))
    }
    if binding != STB_LOCAL and binding != STB_GLOBAL then {
        return Option.some(value: Stage1EmitElfObjError.invalid_symbol_binding(name: name, binding: binding))
    }
    if sym_type != STT_NOTYPE and sym_type != STT_OBJECT and sym_type != STT_FUNC then {
        return Option.some(value: Stage1EmitElfObjError.invalid_symbol_type(name: name, sym_type: sym_type))
    }
    if section == SHN_UNDEF then {
        if binding == STB_LOCAL then {
            return Option.some(value: Stage1EmitElfObjError.local_undefined_symbol(name: name))
        }
        if value != 0 then {
            return Option.some(value: Stage1EmitElfObjError.invalid_symbol_value(name: name, value: value))
        }
        if size != 0 then {
            return Option.some(value: Stage1EmitElfObjError.invalid_symbol_size(name: name, size: size))
        }
        return Option.none
    }
    if section < 1 or section > b.ob_sections.length() then {
        return Option.some(value: Stage1EmitElfObjError.invalid_symbol_section(name: name, section: section))
    }
    if value < 0 then {
        return Option.some(value: Stage1EmitElfObjError.invalid_symbol_value(name: name, value: value))
    }
    if size < 0 then {
        return Option.some(value: Stage1EmitElfObjError.invalid_symbol_size(name: name, size: size))
    }
    let section_size = b.ob_sections[section - 1].os_size
    if value > section_size or size > section_size - value then {
        return Option.some(value: Stage1EmitElfObjError.symbol_out_of_range(
            name: name,
            value: value,
            size: size,
            section_size: section_size))
    }
    return Option.none
}

function stage1_emit_elf_obj_check_relocation(b: Stage1EmitElfObjBuilder, section: integer, offset: integer, symbol: integer, reloc_type: integer) -> Option<Stage1EmitElfObjError> {
    let width = stage1_emit_elf_obj_reloc_width(reloc_type)
    if width == 0 then {
        return Option.some(value: Stage1EmitElfObjError.invalid_relocation_type(reloc_type: reloc_type))
    }
    if section < 1 or section > b.ob_sections.length() then {
        return Option.some(value: Stage1EmitElfObjError.invalid_relocation_section(section: section))
    }
    let target = b.ob_sections[section - 1]
    if target.os_nobits then {
        return Option.some(value: Stage1EmitElfObjError.relocation_on_nobits(section: target.os_name))
    }
    if offset < 0 or offset + width > target.os_size then {
        return Option.some(value: Stage1EmitElfObjError.invalid_relocation_offset(
            section: target.os_name,
            offset: offset,
            size: target.os_size,
            width: width))
    }
    if symbol < 0 or symbol >= b.ob_symbols.length() then {
        return Option.some(value: Stage1EmitElfObjError.invalid_relocation_symbol(symbol: symbol))
    }
    return Option.none
}

// ---------------------------------------------------------------- builder API

function stage1_emit_elf_obj_new() -> Stage1EmitElfObjBuilder {
    return Stage1EmitElfObjBuilder(
        ob_sections: [],
        ob_symbols: [],
        ob_relocations: [])
}

function stage1_emit_elf_obj_add_section(mutable b: Stage1EmitElfObjBuilder, name: string, data: Bytes, alloc: boolean, exec: boolean, write: boolean) -> Result<unit, Stage1EmitElfObjError> {
    return stage1_emit_elf_obj_add_section_aligned(b, name, data, alloc, exec, write, 16)
}

function stage1_emit_elf_obj_add_section_aligned(mutable b: Stage1EmitElfObjBuilder, name: string, data: Bytes, alloc: boolean, exec: boolean, write: boolean, align: integer) -> Result<unit, Stage1EmitElfObjError> {
    let size = bytes.length(data)
    when stage1_emit_elf_obj_check_section_fields(name, size, exec, write, align) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    if stage1_emit_elf_obj_section_name_used(b.ob_sections, b.ob_sections.length(), name) then {
        return Result.error(problem: Stage1EmitElfObjError.duplicate_section(name: name))
    }
    b.ob_sections.push(Stage1EmitElfObjSection(
        os_name: name,
        os_data: bytes.copy(data),
        os_size: size,
        os_nobits: false,
        os_alloc: alloc,
        os_exec: exec,
        os_write: write,
        os_align: align))
    return Result.ok(value: ())
}

function stage1_emit_elf_obj_add_bss(mutable b: Stage1EmitElfObjBuilder, name: string, size: integer) -> Result<unit, Stage1EmitElfObjError> {
    return stage1_emit_elf_obj_add_bss_aligned(b, name, size, 8)
}

function stage1_emit_elf_obj_add_bss_aligned(mutable b: Stage1EmitElfObjBuilder, name: string, size: integer, align: integer) -> Result<unit, Stage1EmitElfObjError> {
    when stage1_emit_elf_obj_check_section_fields(name, size, false, true, align) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    if stage1_emit_elf_obj_section_name_used(b.ob_sections, b.ob_sections.length(), name) then {
        return Result.error(problem: Stage1EmitElfObjError.duplicate_section(name: name))
    }
    b.ob_sections.push(Stage1EmitElfObjSection(
        os_name: name,
        os_data: bytes.new(),
        os_size: size,
        os_nobits: true,
        os_alloc: true,
        os_exec: false,
        os_write: true,
        os_align: align))
    return Result.ok(value: ())
}

function stage1_emit_elf_obj_section_index(b: Stage1EmitElfObjBuilder, name: string) -> Option<integer> {
    let mutable i = 0
    while i < b.ob_sections.length() {
        if b.ob_sections[i].os_name == name then {
            return Option.some(value: i + 1)
        }
        i += 1
    }
    return Option.none
}

function stage1_emit_elf_obj_add_symbol(mutable b: Stage1EmitElfObjBuilder, name: string, binding: integer, sym_type: integer, section: integer, value: integer, size: integer) -> Result<integer, Stage1EmitElfObjError> {
    when stage1_emit_elf_obj_check_symbol_fields(b, name, binding, sym_type, section, value, size) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    if stage1_emit_elf_obj_symbol_name_used(b.ob_symbols, b.ob_symbols.length(), name) then {
        return Result.error(problem: Stage1EmitElfObjError.duplicate_symbol(name: name))
    }
    let handle = b.ob_symbols.length()
    b.ob_symbols.push(Stage1EmitElfObjSymbol(
        sy_name: name,
        sy_binding: binding,
        sy_type: sym_type,
        sy_section: section,
        sy_value: value,
        sy_size: size))
    return Result.ok(value: handle)
}

function stage1_emit_elf_obj_add_local(mutable b: Stage1EmitElfObjBuilder, name: string, sym_type: integer, section: integer, value: integer, size: integer) -> Result<integer, Stage1EmitElfObjError> {
    return stage1_emit_elf_obj_add_symbol(b, name, STB_LOCAL, sym_type, section, value, size)
}

function stage1_emit_elf_obj_add_global(mutable b: Stage1EmitElfObjBuilder, name: string, sym_type: integer, section: integer, value: integer, size: integer) -> Result<integer, Stage1EmitElfObjError> {
    return stage1_emit_elf_obj_add_symbol(b, name, STB_GLOBAL, sym_type, section, value, size)
}

function stage1_emit_elf_obj_add_undef(mutable b: Stage1EmitElfObjBuilder, name: string) -> Result<integer, Stage1EmitElfObjError> {
    return stage1_emit_elf_obj_add_symbol(b, name, STB_GLOBAL, STT_NOTYPE, SHN_UNDEF, 0, 0)
}

function stage1_emit_elf_obj_add_relocation(mutable b: Stage1EmitElfObjBuilder, section: integer, offset: integer, symbol: integer, reloc_type: integer, addend: integer) -> Result<unit, Stage1EmitElfObjError> {
    when stage1_emit_elf_obj_check_relocation(b, section, offset, symbol, reloc_type) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    b.ob_relocations.push(Stage1EmitElfObjRelocation(
        rl_section: section,
        rl_offset: offset,
        rl_symbol: symbol,
        rl_type: reloc_type,
        rl_addend: addend))
    return Result.ok(value: ())
}

// ---------------------------------------------------------------- byte writing helpers

function stage1_emit_elf_obj_append_u16(mutable out: Bytes, value: integer) {
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
    return
}

function stage1_emit_elf_obj_append_u32(mutable out: Bytes, value: integer) {
    stage1_emit_elf_obj_append_u16(out, value & 65535)
    stage1_emit_elf_obj_append_u16(out, (value >> 16) & 65535)
    return
}

function stage1_emit_elf_obj_append_u64(mutable out: Bytes, value: integer) {
    stage1_emit_elf_obj_append_u32(out, value & 4294967295)
    stage1_emit_elf_obj_append_u32(out, (value >> 32) & 4294967295)
    return
}

function stage1_emit_elf_obj_append_zeros(mutable out: Bytes, count: integer) {
    let mutable i = 0
    while i < count {
        bytes.append(out, 0)
        i += 1
    }
    return
}

function stage1_emit_elf_obj_pad_to(mutable out: Bytes, target: integer) -> boolean {
    if target < bytes.length(out) then {
        return false
    }
    while bytes.length(out) < target {
        bytes.append(out, 0)
    }
    return true
}

// ---------------------------------------------------------------- layout planning

function stage1_emit_elf_obj_build_rela_groups(b: Stage1EmitElfObjBuilder) -> Result<[Stage1EmitElfObjRelaGroup], Stage1EmitElfObjError> {
    let n = b.ob_sections.length()
    let mutable groups: [Stage1EmitElfObjRelaGroup] = []
    let mutable generated_names: [string] = []
    let mutable i = 0
    while i < n {
        let target = i + 1
        let mutable indices: [integer] = []
        let mutable j = 0
        while j < b.ob_relocations.length() {
            if b.ob_relocations[j].rl_section == target then {
                indices.push(j)
            }
            j += 1
        }
        if indices.length() > 0 then {
            let name = stage1_emit_elf_obj_rela_section_name(b.ob_sections[i].os_name)
            let mutable ui = 0
            while ui < n {
                if b.ob_sections[ui].os_name == name then {
                    return Result.error(problem: Stage1EmitElfObjError.duplicate_generated_section(name: name))
                }
                ui += 1
            }
            let mutable gi = 0
            while gi < generated_names.length() {
                if generated_names[gi] == name then {
                    return Result.error(problem: Stage1EmitElfObjError.duplicate_generated_section(name: name))
                }
                gi += 1
            }
            generated_names.push(name)
            groups.push(Stage1EmitElfObjRelaGroup(
                rg_target: target,
                rg_name: name,
                rg_count: indices.length(),
                rg_reloc_indices: indices))
        }
        i += 1
    }
    return Result.ok(value: groups)
}

function stage1_emit_elf_obj_validate_builder(b: Stage1EmitElfObjBuilder) -> Option<Stage1EmitElfObjError> {
    let sections = b.ob_sections
    let n = sections.length()
    if n == 0 then {
        return Option.some(value: Stage1EmitElfObjError.no_sections)
    }
    let mutable i = 0
    while i < n {
        let sec = sections[i]
        when stage1_emit_elf_obj_check_section_fields(sec.os_name, sec.os_size, sec.os_exec, sec.os_write, sec.os_align) is {
            Option.some(value: problem) => { return Option.some(value: problem) }
            Option.none => { }
        }
        if not sec.os_nobits and bytes.length(sec.os_data) != sec.os_size then {
            return Option.some(value: Stage1EmitElfObjError.layout_inconsistent)
        }
        if sec.os_nobits and bytes.length(sec.os_data) != 0 then {
            return Option.some(value: Stage1EmitElfObjError.layout_inconsistent)
        }
        if stage1_emit_elf_obj_section_name_used(sections, i, sec.os_name) then {
            return Option.some(value: Stage1EmitElfObjError.duplicate_section(name: sec.os_name))
        }
        i += 1
    }

    let symbols = b.ob_symbols
    let m = symbols.length()
    if m > STAGE1_EMIT_ELF_OBJ_MAX_SYMBOLS then {
        return Option.some(value: Stage1EmitElfObjError.too_many_symbols(count: m))
    }
    let mutable si = 0
    while si < m {
        let sym = symbols[si]
        when stage1_emit_elf_obj_check_symbol_fields(b, sym.sy_name, sym.sy_binding, sym.sy_type, sym.sy_section, sym.sy_value, sym.sy_size) is {
            Option.some(value: problem) => { return Option.some(value: problem) }
            Option.none => { }
        }
        if stage1_emit_elf_obj_symbol_name_used(symbols, si, sym.sy_name) then {
            return Option.some(value: Stage1EmitElfObjError.duplicate_symbol(name: sym.sy_name))
        }
        si += 1
    }

    let relocations = b.ob_relocations
    let mutable ri = 0
    while ri < relocations.length() {
        let rel = relocations[ri]
        when stage1_emit_elf_obj_check_relocation(b, rel.rl_section, rel.rl_offset, rel.rl_symbol, rel.rl_type) is {
            Option.some(value: problem) => { return Option.some(value: problem) }
            Option.none => { }
        }
        ri += 1
    }

    when stage1_emit_elf_obj_build_rela_groups(b) is {
        Result.ok(value: groups) => {
            let shnum = n + groups.length() + 4
            if shnum > STAGE1_EMIT_ELF_OBJ_MAX_SECTIONS then {
                return Option.some(value: Stage1EmitElfObjError.too_many_sections(count: shnum))
            }
        }
        Result.error(problem: e) => { return Option.some(value: e) }
    }
    return Option.none
}

function stage1_emit_elf_obj_build_symtab(b: Stage1EmitElfObjBuilder) -> Stage1EmitElfObjSymtabPlan {
    let symbols = b.ob_symbols
    let m = symbols.length()
    let mutable local_count = 0
    let mutable i = 0
    while i < m {
        if symbols[i].sy_binding == STB_LOCAL then {
            local_count += 1
        }
        i += 1
    }

    // Stable partition: every local symbol before every global symbol.
    let mutable order: [integer] = []
    i = 0
    while i < m {
        if symbols[i].sy_binding == STB_LOCAL then {
            order.push(i)
        }
        i += 1
    }
    i = 0
    while i < m {
        if symbols[i].sy_binding != STB_LOCAL then {
            order.push(i)
        }
        i += 1
    }

    let mutable handle_to_symidx: [integer] = []
    let mutable name_offsets: [integer] = []
    i = 0
    while i < m {
        handle_to_symidx.push(0)
        name_offsets.push(0)
        i += 1
    }

    let mutable strtab = bytes.new()
    bytes.append(strtab, 0)
    let mutable pos = 0
    while pos < m {
        let handle = order[pos]
        let sym = symbols[handle]
        name_offsets[handle] = bytes.length(strtab)
        bytes.append_string(strtab, sym.sy_name)
        bytes.append(strtab, 0)
        handle_to_symidx[handle] = pos + 1
        pos += 1
    }

    // Elf64_Sym: st_name(u32), st_info(u8), st_other(u8), st_shndx(u16),
    // st_value(u64), st_size(u64).  Index 0 is the mandatory null symbol.
    let mutable symtab = bytes.new()
    stage1_emit_elf_obj_append_zeros(symtab, STAGE1_EMIT_ELF_OBJ_SYMBOL_SIZE)
    pos = 0
    while pos < m {
        let handle = order[pos]
        let sym = symbols[handle]
        stage1_emit_elf_obj_append_u32(symtab, name_offsets[handle])
        bytes.append(symtab, (sym.sy_binding << 4) | (sym.sy_type & 15))
        bytes.append(symtab, 0)
        stage1_emit_elf_obj_append_u16(symtab, sym.sy_section)
        stage1_emit_elf_obj_append_u64(symtab, sym.sy_value)
        stage1_emit_elf_obj_append_u64(symtab, sym.sy_size)
        pos += 1
    }

    return Stage1EmitElfObjSymtabPlan(
        sp_symtab: symtab,
        sp_strtab: strtab,
        sp_count: m + 1,
        sp_info: local_count + 1,
        sp_handle_to_symidx: handle_to_symidx)
}

function stage1_emit_elf_obj_build_shstrtab(section_names: [string], rela_names: [string]) -> Stage1EmitElfObjStrNames {
    let mutable data = bytes.new()
    let mutable offsets: [integer] = []
    bytes.append(data, 0)
    let mutable i = 0
    while i < section_names.length() {
        offsets.push(bytes.length(data))
        bytes.append_string(data, section_names[i])
        bytes.append(data, 0)
        i += 1
    }
    i = 0
    while i < rela_names.length() {
        offsets.push(bytes.length(data))
        bytes.append_string(data, rela_names[i])
        bytes.append(data, 0)
        i += 1
    }
    offsets.push(bytes.length(data))
    bytes.append_string(data, ".symtab")
    bytes.append(data, 0)
    offsets.push(bytes.length(data))
    bytes.append_string(data, ".strtab")
    bytes.append(data, 0)
    offsets.push(bytes.length(data))
    bytes.append_string(data, ".shstrtab")
    bytes.append(data, 0)
    return Stage1EmitElfObjStrNames(sn_data: data, sn_offsets: offsets)
}

function stage1_emit_elf_obj_serialize_rela(b: Stage1EmitElfObjBuilder, reloc_indices: [integer], handle_to_symidx: [integer]) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < reloc_indices.length() {
        let rel = b.ob_relocations[reloc_indices[i]]
        let symidx = handle_to_symidx[rel.rl_symbol]
        let r_info = (symidx << 32) | (rel.rl_type & 4294967295)
        stage1_emit_elf_obj_append_u64(out, rel.rl_offset)
        stage1_emit_elf_obj_append_u64(out, r_info)
        stage1_emit_elf_obj_append_u64(out, rel.rl_addend)
        i += 1
    }
    return out
}

function stage1_emit_elf_obj_compute_layout(b: Stage1EmitElfObjBuilder) -> Result<Stage1EmitElfObjLayout, Stage1EmitElfObjError> {
    when stage1_emit_elf_obj_validate_builder(b) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }

    let sections = b.ob_sections
    let n = sections.length()
    let mutable groups: [Stage1EmitElfObjRelaGroup] = []
    when stage1_emit_elf_obj_build_rela_groups(b) is {
        Result.ok(value: found) => { groups = found }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    let r = groups.length()
    let symtab_index = n + r + 1
    let strtab_index = n + r + 2
    let shstrtab_index = n + r + 3
    let shnum = n + r + 4
    if shnum > STAGE1_EMIT_ELF_OBJ_MAX_SECTIONS then {
        return Result.error(problem: Stage1EmitElfObjError.too_many_sections(count: shnum))
    }

    let plan = stage1_emit_elf_obj_build_symtab(b)

    let mutable section_names: [string] = []
    let mutable i = 0
    while i < n {
        section_names.push(sections[i].os_name)
        i += 1
    }
    let mutable rela_names: [string] = []
    let mutable gi = 0
    while gi < r {
        rela_names.push(groups[gi].rg_name)
        gi += 1
    }
    let names = stage1_emit_elf_obj_build_shstrtab(section_names, rela_names)

    // Assign file offsets.  NOBITS sections are aligned but consume no file
    // bytes (the cursor advances only to the aligned start), matching the
    // usual convention that a following PROGBITS section may share its offset.
    let mutable cursor = STAGE1_EMIT_ELF_OBJ_ELF_HEADER_SIZE
    let mutable user_offsets: [integer] = []
    i = 0
    while i < n {
        let sec = sections[i]
        let offset = stage1_emit_elf_obj_align_up(cursor, sec.os_align)
        user_offsets.push(offset)
        if sec.os_nobits then {
            cursor = offset
        } else {
            cursor = offset + sec.os_size
        }
        i += 1
    }

    let mutable rela_offsets: [integer] = []
    let mutable rela_payloads: [Bytes] = []
    gi = 0
    while gi < r {
        let offset = stage1_emit_elf_obj_align_up(cursor, 8)
        rela_offsets.push(offset)
        let payload = stage1_emit_elf_obj_serialize_rela(b, groups[gi].rg_reloc_indices, plan.sp_handle_to_symidx)
        rela_payloads.push(payload)
        cursor = offset + bytes.length(payload)
        gi += 1
    }

    let symtab_offset = stage1_emit_elf_obj_align_up(cursor, 8)
    cursor = symtab_offset + bytes.length(plan.sp_symtab)
    let strtab_offset = cursor
    cursor = strtab_offset + bytes.length(plan.sp_strtab)
    let shstrtab_offset = cursor
    cursor = shstrtab_offset + bytes.length(names.sn_data)
    let shoff = stage1_emit_elf_obj_align_up(cursor, 8)
    let total = shoff + shnum * STAGE1_EMIT_ELF_OBJ_SECTION_HEADER_SIZE
    if total > STAGE1_EMIT_ELF_OBJ_MAX_OBJECT then {
        return Result.error(problem: Stage1EmitElfObjError.object_too_large(size: total))
    }

    let mutable out_sections: [Stage1EmitElfObjOutSection] = []
    i = 0
    while i < n {
        let sec = sections[i]
        let mutable sh_type = SHT_PROGBITS
        let mutable sh_data = sec.os_data
        if sec.os_nobits then {
            sh_type = SHT_NOBITS
            sh_data = bytes.new()
        }
        out_sections.push(Stage1EmitElfObjOutSection(
            sh_name: sec.os_name,
            sh_name_offset: names.sn_offsets[i],
            sh_type: sh_type,
            sh_flags: stage1_emit_elf_obj_section_flags(sec.os_alloc, sec.os_exec, sec.os_write),
            sh_offset: user_offsets[i],
            sh_size: sec.os_size,
            sh_link: 0,
            sh_info: 0,
            sh_align: sec.os_align,
            sh_entsize: 0,
            sh_data: sh_data,
            sh_nobits: sec.os_nobits))
        i += 1
    }

    gi = 0
    while gi < r {
        out_sections.push(Stage1EmitElfObjOutSection(
            sh_name: groups[gi].rg_name,
            sh_name_offset: names.sn_offsets[n + gi],
            sh_type: SHT_RELA,
            sh_flags: SHF_INFO_LINK,
            sh_offset: rela_offsets[gi],
            sh_size: bytes.length(rela_payloads[gi]),
            sh_link: symtab_index,
            sh_info: groups[gi].rg_target,
            sh_align: 8,
            sh_entsize: STAGE1_EMIT_ELF_OBJ_RELA_SIZE,
            sh_data: rela_payloads[gi],
            sh_nobits: false))
        gi += 1
    }

    out_sections.push(Stage1EmitElfObjOutSection(
        sh_name: ".symtab",
        sh_name_offset: names.sn_offsets[n + r],
        sh_type: SHT_SYMTAB,
        sh_flags: 0,
        sh_offset: symtab_offset,
        sh_size: bytes.length(plan.sp_symtab),
        sh_link: strtab_index,
        sh_info: plan.sp_info,
        sh_align: 8,
        sh_entsize: STAGE1_EMIT_ELF_OBJ_SYMBOL_SIZE,
        sh_data: plan.sp_symtab,
        sh_nobits: false))
    out_sections.push(Stage1EmitElfObjOutSection(
        sh_name: ".strtab",
        sh_name_offset: names.sn_offsets[n + r + 1],
        sh_type: SHT_STRTAB,
        sh_flags: 0,
        sh_offset: strtab_offset,
        sh_size: bytes.length(plan.sp_strtab),
        sh_link: 0,
        sh_info: 0,
        sh_align: 1,
        sh_entsize: 0,
        sh_data: plan.sp_strtab,
        sh_nobits: false))
    out_sections.push(Stage1EmitElfObjOutSection(
        sh_name: ".shstrtab",
        sh_name_offset: names.sn_offsets[n + r + 2],
        sh_type: SHT_STRTAB,
        sh_flags: 0,
        sh_offset: shstrtab_offset,
        sh_size: bytes.length(names.sn_data),
        sh_link: 0,
        sh_info: 0,
        sh_align: 1,
        sh_entsize: 0,
        sh_data: names.sn_data,
        sh_nobits: false))

    if out_sections.length() != shnum - 1 then {
        return Result.error(problem: Stage1EmitElfObjError.layout_inconsistent)
    }
    return Result.ok(value: Stage1EmitElfObjLayout(
        ly_out: out_sections,
        ly_shoff: shoff,
        ly_shnum: shnum,
        ly_shstrndx: shstrtab_index,
        ly_total: total))
}

// ---------------------------------------------------------------- byte writer

function stage1_emit_elf_obj_write_layout(layout: Stage1EmitElfObjLayout) -> Result<Bytes, Stage1EmitElfObjError> {
    let mutable out = bytes.new()

    // Elf64_Ehdr (64 bytes), little-endian, ET_REL, no program headers.
    bytes.append(out, 127)
    bytes.append(out, 69)
    bytes.append(out, 76)
    bytes.append(out, 70)
    bytes.append(out, 2)
    bytes.append(out, 1)
    bytes.append(out, 1)
    bytes.append(out, 0)
    stage1_emit_elf_obj_append_zeros(out, 8)
    stage1_emit_elf_obj_append_u16(out, 1)
    stage1_emit_elf_obj_append_u16(out, 62)
    stage1_emit_elf_obj_append_u32(out, 1)
    stage1_emit_elf_obj_append_u64(out, 0)
    stage1_emit_elf_obj_append_u64(out, 0)
    stage1_emit_elf_obj_append_u64(out, layout.ly_shoff)
    stage1_emit_elf_obj_append_u32(out, 0)
    stage1_emit_elf_obj_append_u16(out, STAGE1_EMIT_ELF_OBJ_ELF_HEADER_SIZE)
    stage1_emit_elf_obj_append_u16(out, 0)
    stage1_emit_elf_obj_append_u16(out, 0)
    stage1_emit_elf_obj_append_u16(out, STAGE1_EMIT_ELF_OBJ_SECTION_HEADER_SIZE)
    stage1_emit_elf_obj_append_u16(out, layout.ly_shnum)
    stage1_emit_elf_obj_append_u16(out, layout.ly_shstrndx)
    if bytes.length(out) != STAGE1_EMIT_ELF_OBJ_ELF_HEADER_SIZE then {
        return Result.error(problem: Stage1EmitElfObjError.layout_inconsistent)
    }

    // Section payloads in section header order.  NOBITS sections have no
    // file bytes; padding between written payloads is zero-filled.
    let mutable i = 0
    while i < layout.ly_out.length() {
        let os = layout.ly_out[i]
        if not os.sh_nobits then {
            if not stage1_emit_elf_obj_pad_to(out, os.sh_offset) then {
                return Result.error(problem: Stage1EmitElfObjError.layout_inconsistent)
            }
            bytes.append_bytes(out, os.sh_data)
            if bytes.length(out) != os.sh_offset + os.sh_size then {
                return Result.error(problem: Stage1EmitElfObjError.layout_inconsistent)
            }
        }
        i += 1
    }

    if not stage1_emit_elf_obj_pad_to(out, layout.ly_shoff) then {
        return Result.error(problem: Stage1EmitElfObjError.layout_inconsistent)
    }

    // Section 0: SHT_NULL (64 zero bytes).
    stage1_emit_elf_obj_append_zeros(out, STAGE1_EMIT_ELF_OBJ_SECTION_HEADER_SIZE)

    i = 0
    while i < layout.ly_out.length() {
        let os = layout.ly_out[i]
        stage1_emit_elf_obj_append_u32(out, os.sh_name_offset)
        stage1_emit_elf_obj_append_u32(out, os.sh_type)
        stage1_emit_elf_obj_append_u64(out, os.sh_flags)
        stage1_emit_elf_obj_append_u64(out, 0)
        stage1_emit_elf_obj_append_u64(out, os.sh_offset)
        stage1_emit_elf_obj_append_u64(out, os.sh_size)
        stage1_emit_elf_obj_append_u32(out, os.sh_link)
        stage1_emit_elf_obj_append_u32(out, os.sh_info)
        stage1_emit_elf_obj_append_u64(out, os.sh_align)
        stage1_emit_elf_obj_append_u64(out, os.sh_entsize)
        i += 1
    }

    if bytes.length(out) != layout.ly_total then {
        return Result.error(problem: Stage1EmitElfObjError.layout_inconsistent)
    }
    return Result.ok(value: out)
}

function stage1_emit_elf_obj_build(b: Stage1EmitElfObjBuilder) -> Result<Bytes, Stage1EmitElfObjError> {
    when stage1_emit_elf_obj_compute_layout(b) is {
        Result.ok(value: layout) => {
            return stage1_emit_elf_obj_write_layout(layout)
        }
        Result.error(problem: e) => {
            return Result.error(problem: e)
        }
    }
    return Result.error(problem: Stage1EmitElfObjError.layout_inconsistent)
}

// ---------------------------------------------------------------- read-back helpers

function stage1_emit_elf_obj_read_u8(data: Bytes, offset: integer) -> Option<integer> {
    if offset < 0 then {
        return Option.none
    }
    return bytes.get(data, offset)
}

function stage1_emit_elf_obj_read_u16(data: Bytes, offset: integer) -> Option<integer> {
    let low = stage1_emit_elf_obj_read_u8(data, offset)
    let high = stage1_emit_elf_obj_read_u8(data, offset + 1)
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

function stage1_emit_elf_obj_read_u32(data: Bytes, offset: integer) -> Option<integer> {
    let low = stage1_emit_elf_obj_read_u16(data, offset)
    let high = stage1_emit_elf_obj_read_u16(data, offset + 2)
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

function stage1_emit_elf_obj_read_u64(data: Bytes, offset: integer) -> Option<integer> {
    let low = stage1_emit_elf_obj_read_u32(data, offset)
    let high = stage1_emit_elf_obj_read_u32(data, offset + 4)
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
