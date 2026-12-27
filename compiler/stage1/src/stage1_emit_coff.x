// X stage1 self-hosting compiler: pure-X x86_64 Windows COFF object writer
// (module stage1_emit_coff)
//
// A from-scratch, dependency-free (stdlib `bytes` and `maps` only) builder for
// relocatable COFF object files (`.obj`) targeting AMD64 Windows.  Output is
// deterministic: TimeDateStamp, section VirtualSize/VirtualAddress, line
// number pointers and COFF Characteristics are always zero, and every offset
// depends only on the caller's section/symbol order, so identical inputs
// always yield byte-identical objects.
//
// Object model:
//   - Sections: name, raw data or a BSS size, alignment (power of two in
//     1..8192), characteristics without ALIGN_* bits, and relocations.  The
//     writer ORs the matching IMAGE_SCN_ALIGN_* bits into the section header.
//     Content flags must be coherent: CNT_CODE and CNT_INITIALIZED_DATA are
//     mutually exclusive; CNT_UNINITIALIZED_DATA requires zero raw data and a
//     nonzero uninitialized_size (BSS); metadata sections may have no content
//     flag (for example LNK_REMOVE) but still need raw data.
//   - Symbols: name, value (section offset or absolute value), 1-based
//     section number (0 = undefined, -1 = absolute), function flag
//     (IMAGE_SYM_DTYPE_FUNCTION -> type 0x20, otherwise 0), storage class
//     (external = 2, static = 3, label = 6, section = 104), and optional raw
//     auxiliary symbol records (a multiple of 18 bytes, at most 255 records).
//     COFF has no separate "local" class: file-local symbols use STATIC (3);
//     `symbol_local` is an alias for `symbol_static`.
//   - Relocations: offset inside the section, target symbol *name* (looked up
//     in the object's symbol list), and an AMD64 relocation type in
//     0x0000..0x0010.  Relocation offsets are bounds-checked against the
//     field width of the relocation type.  Tables are emitted sorted by
//     offset with a stable insertion sort (equal offsets keep caller order).
//   - String table: 4-byte total size (including the size field) followed by
//     NUL-terminated strings, deduplicated in section-then-symbol order.
//
// Layout produced (all file offsets are deterministic, zero-padded):
//   - COFF file header (20 bytes): Machine=0x8664, NumberOfSections,
//     TimeDateStamp=0, PointerToSymbolTable, NumberOfSymbols (including
//     auxiliary entries), SizeOfOptionalHeader=0, Characteristics=0.
//   - Section table: 40 bytes per section in caller order.  Names up to 8
//     bytes are stored inline NUL-padded; longer names use `/decimal_offset`
//     into the string table (offset includes the 4-byte size field, max 7
//     digits).  VirtualSize=0, VirtualAddress=0, SizeOfRawData is the exact
//     payload length (or the BSS size for uninitialized sections),
//     PointerToLinenumbers=0, NumberOfLinenumbers=0.
//   - For each section in order: raw payload (initialized sections only)
//     starting at a file offset aligned to max(section alignment, 4),
//     immediately followed by the relocation table if present (aligned to 4;
//     10 bytes per entry: VirtualAddress u32, SymbolTableIndex u32, Type u16).
//     Uninitialized sections emit no bytes and have PointerToRawData=0.
//   - Symbol table: 18 bytes per entry plus any auxiliary entries, starting
//     at a 4-byte-aligned offset.  Name is short (8 bytes NUL-padded) or
//     zeroes + u32 string table offset; then Value u32, SectionNumber i16,
//     Type u16, StorageClass u8, NumberOfAuxSymbols u8.  Relocation symbol
//     indices refer to the primary entry (auxiliary entries consume indices
//     after it).
//   - String table immediately after the symbol table.  The writer always
//     emits at least the 4-byte size field and always sets PointerToSymbolTable
//     to the (possibly zero-entry) symbol table start so long section names
//     remain resolvable even for objects without symbols.
//
// Public API (callable as `stage1_emit_coff.<name>` or directly as
// `stage1_emit_coff_<name>`):
//   Helpers:
//     align_up(value, alignment) -> integer        (throws on bad alignment)
//     alignment_bits(alignment) -> integer         (IMAGE_SCN_ALIGN_* bits)
//     error_tag(kind) -> string                    (stable short tag)
//     error_text(err) -> string                    (diagnostic message)
//   Constructors (do not validate; build() validates):
//     section(name, data, characteristics, alignment = 16)
//     code_section(name, data, alignment = 16)
//     rdata_section(name, data, alignment = 16)
//     data_section(name, data, alignment = 16)
//     bss_section(name, size, alignment = 16)
//     with_relocations(section, relocations) -> Stage1EmitCoffSection
//     relocation(offset, symbol, kind)
//     symbol(name, section_number, value, is_function, storage_class)
//     symbol_with_aux(name, section_number, value, is_function,
//                     storage_class, aux_data)
//     symbol_external(name, section_number, value, is_function = false)
//     symbol_static(name, section_number, value, is_function = false)
//     symbol_local(name, section_number, value, is_function = false)
//     symbol_undefined(name)
//     object(sections, symbols)
//   Build:
//     build(object) -> Result<Stage1EmitCoffOutput, Stage1EmitCoffError>
//     build_sections(sections, symbols) -> Result<Stage1EmitCoffOutput, ...>
//   Constants: MACHINE_AMD64, HEADER_SIZE, SECTION_HEADER_SIZE,
//     RELOCATION_SIZE, SYMBOL_SIZE, AUX_SYMBOL_SIZE, MAX_NAME_LENGTH (1024),
//     MAX_ALIGNMENT (8192), MAX_SECTIONS (65534), SECTION_UNDEFINED (0),
//     SECTION_ABSOLUTE (-1); SCN_CNT_CODE/CNT_INITIALIZED_DATA/
//     CNT_UNINITIALIZED_DATA, SCN_MEM_EXECUTE/READ/WRITE, SCN_LNK_INFO,
//     SCN_LNK_REMOVE, SCN_LNK_COMDAT, SCN_MEM_DISCARDABLE, SCN_MEM_NOT_CACHED,
//     SCN_MEM_NOT_PAGED, SCN_MEM_SHARED, SCN_CODE/RDATA/DATA/BSS,
//     SCN_ALIGN_MASK and ALIGN_1BYTES..ALIGN_8192BYTES; REL_AMD64_ABSOLUTE,
//     ADDR64, ADDR32, ADDR32NB, REL32, REL32_1..REL32_5, SECTION, SECREL,
//     SECREL7, TOKEN, SREL32, PAIR, SSPAN32; SYM_TYPE_NONE, SYM_TYPE_FUNCTION,
//     SYM_CLASS_EXTERNAL, SYM_CLASS_STATIC, SYM_CLASS_LOCAL (alias of STATIC),
//     SYM_CLASS_LABEL, SYM_CLASS_SECTION.
//
// Output record:
//   Stage1EmitCoffOutput { image, file_size, symbol_table_offset,
//     symbol_count, string_table_offset, string_table_size,
//     number_of_sections }.
//
// Error model:
//   Invalid input is reported as Result.error with a typed Stage1EmitCoffError
//   (kind choice + message); error_tag maps the kind to "section", "symbol",
//   "relocation" or "layout".  `align_up` and `alignment_bits` throw
//   Stage1EmitCoffError directly, like the PE buffer helpers.
//
// Limitations (honest scope of this writer):
//   - AMD64 little-endian only; no bigobj, no ARM/other machines.
//   - No automatic section symbols, `.file` debug symbols, COMDAT selection
//     aux records, line numbers, `.drectve`, `.pdata`/`.xdata` synthesis, or
//     base relocations: callers supply symbols (including optional raw aux
//     bytes) and flags explicitly.
//   - Section order is caller order (not sorted); relocation tables are
//     stably sorted by offset.  Sections need at least one byte or a BSS size.
//   - Section names longer than 8 bytes are encoded as `/offset`, which limits
//     their string table offset to 9,999,999; symbol long names use a u32
//     offset.  Names must be 1..1024 printable ASCII characters (33..126).
//   - Uninitialized (BSS) sections cannot carry relocations.
//   - Returns in-memory bytes only; no streaming write to disk.

module stage1_emit_coff

import bytes
import maps

// ---------------------------------------------------------------- constants

constant STAGE1_EMIT_COFF_MACHINE_AMD64 = 0x8664
constant STAGE1_EMIT_COFF_HEADER_SIZE = 20
constant STAGE1_EMIT_COFF_SECTION_HEADER_SIZE = 40
constant STAGE1_EMIT_COFF_RELOCATION_SIZE = 10
constant STAGE1_EMIT_COFF_SYMBOL_SIZE = 18
constant STAGE1_EMIT_COFF_AUX_SYMBOL_SIZE = 18
constant STAGE1_EMIT_COFF_MAX_SECTIONS = 65534
constant STAGE1_EMIT_COFF_MAX_NAME_LENGTH = 1024
constant STAGE1_EMIT_COFF_MAX_ALIGNMENT = 8192
constant STAGE1_EMIT_COFF_SHORT_NAME_LENGTH = 8
constant STAGE1_EMIT_COFF_MAX_SECTION_NAME_OFFSET = 9999999
constant STAGE1_EMIT_COFF_MAX_U32 = 0xFFFFFFFF

// Section characteristics (winnt.h IMAGE_SCN_*).
constant STAGE1_EMIT_COFF_SCN_CNT_CODE = 0x00000020
constant STAGE1_EMIT_COFF_SCN_CNT_INITIALIZED_DATA = 0x00000040
constant STAGE1_EMIT_COFF_SCN_CNT_UNINITIALIZED_DATA = 0x00000080
constant STAGE1_EMIT_COFF_SCN_LNK_INFO = 0x00000200
constant STAGE1_EMIT_COFF_SCN_LNK_REMOVE = 0x00000800
constant STAGE1_EMIT_COFF_SCN_LNK_COMDAT = 0x00001000
constant STAGE1_EMIT_COFF_SCN_MEM_DISCARDABLE = 0x02000000
constant STAGE1_EMIT_COFF_SCN_MEM_NOT_CACHED = 0x04000000
constant STAGE1_EMIT_COFF_SCN_MEM_NOT_PAGED = 0x08000000
constant STAGE1_EMIT_COFF_SCN_MEM_SHARED = 0x10000000
constant STAGE1_EMIT_COFF_SCN_MEM_EXECUTE = 0x20000000
constant STAGE1_EMIT_COFF_SCN_MEM_READ = 0x40000000
constant STAGE1_EMIT_COFF_SCN_MEM_WRITE = 0x80000000
constant STAGE1_EMIT_COFF_SCN_CODE = 0x60000020
constant STAGE1_EMIT_COFF_SCN_RDATA = 0x40000040
constant STAGE1_EMIT_COFF_SCN_DATA = 0xC0000040
constant STAGE1_EMIT_COFF_SCN_BSS = 0xC0000080

// Section alignment bits (IMAGE_SCN_ALIGN_*).  Value = (log2(align) + 1) << 20.
constant STAGE1_EMIT_COFF_SCN_ALIGN_MASK = 0x00F00000
constant STAGE1_EMIT_COFF_ALIGN_1BYTES = 0x00100000
constant STAGE1_EMIT_COFF_ALIGN_2BYTES = 0x00200000
constant STAGE1_EMIT_COFF_ALIGN_4BYTES = 0x00300000
constant STAGE1_EMIT_COFF_ALIGN_8BYTES = 0x00400000
constant STAGE1_EMIT_COFF_ALIGN_16BYTES = 0x00500000
constant STAGE1_EMIT_COFF_ALIGN_32BYTES = 0x00600000
constant STAGE1_EMIT_COFF_ALIGN_64BYTES = 0x00700000
constant STAGE1_EMIT_COFF_ALIGN_128BYTES = 0x00800000
constant STAGE1_EMIT_COFF_ALIGN_256BYTES = 0x00900000
constant STAGE1_EMIT_COFF_ALIGN_512BYTES = 0x00A00000
constant STAGE1_EMIT_COFF_ALIGN_1024BYTES = 0x00B00000
constant STAGE1_EMIT_COFF_ALIGN_2048BYTES = 0x00C00000
constant STAGE1_EMIT_COFF_ALIGN_4096BYTES = 0x00D00000
constant STAGE1_EMIT_COFF_ALIGN_8192BYTES = 0x00E00000

// AMD64 relocation types (winnt.h IMAGE_REL_AMD64_*).
constant STAGE1_EMIT_COFF_REL_AMD64_ABSOLUTE = 0x0000
constant STAGE1_EMIT_COFF_REL_AMD64_ADDR64 = 0x0001
constant STAGE1_EMIT_COFF_REL_AMD64_ADDR32 = 0x0002
constant STAGE1_EMIT_COFF_REL_AMD64_ADDR32NB = 0x0003
constant STAGE1_EMIT_COFF_REL_AMD64_REL32 = 0x0004
constant STAGE1_EMIT_COFF_REL_AMD64_REL32_1 = 0x0005
constant STAGE1_EMIT_COFF_REL_AMD64_REL32_2 = 0x0006
constant STAGE1_EMIT_COFF_REL_AMD64_REL32_3 = 0x0007
constant STAGE1_EMIT_COFF_REL_AMD64_REL32_4 = 0x0008
constant STAGE1_EMIT_COFF_REL_AMD64_REL32_5 = 0x0009
constant STAGE1_EMIT_COFF_REL_AMD64_SECTION = 0x000A
constant STAGE1_EMIT_COFF_REL_AMD64_SECREL = 0x000B
constant STAGE1_EMIT_COFF_REL_AMD64_SECREL7 = 0x000C
constant STAGE1_EMIT_COFF_REL_AMD64_TOKEN = 0x000D
constant STAGE1_EMIT_COFF_REL_AMD64_SREL32 = 0x000E
constant STAGE1_EMIT_COFF_REL_AMD64_PAIR = 0x000F
constant STAGE1_EMIT_COFF_REL_AMD64_SSPAN32 = 0x0010
constant STAGE1_EMIT_COFF_REL_AMD64_MAX_TYPE = 0x0010

// Symbol type and storage class values.
constant STAGE1_EMIT_COFF_SYM_TYPE_NONE = 0x0000
constant STAGE1_EMIT_COFF_SYM_TYPE_FUNCTION = 0x0020
constant STAGE1_EMIT_COFF_SYM_CLASS_EXTERNAL = 2
constant STAGE1_EMIT_COFF_SYM_CLASS_STATIC = 3
// COFF has no separate local class; file-local symbols use STATIC (3).
constant STAGE1_EMIT_COFF_SYM_CLASS_LOCAL = 3
constant STAGE1_EMIT_COFF_SYM_CLASS_LABEL = 6
constant STAGE1_EMIT_COFF_SYM_CLASS_SECTION = 104

// Special section numbers.
constant STAGE1_EMIT_COFF_SECTION_UNDEFINED = 0
constant STAGE1_EMIT_COFF_SECTION_ABSOLUTE = -1

// ---------------------------------------------------------------- errors

choice Stage1EmitCoffErrorKind {
    ce_section_error,
    ce_symbol_error,
    ce_relocation_error,
    ce_layout_error,
}

record Stage1EmitCoffError {
    kind: Stage1EmitCoffErrorKind,
    message: string,
}

function stage1_emit_coff_fail(kind: Stage1EmitCoffErrorKind, message: string) {
    throw Stage1EmitCoffError(kind: kind, message: message)
}

function stage1_emit_coff_error_tag(kind: Stage1EmitCoffErrorKind) -> string {
    when kind is {
        Stage1EmitCoffErrorKind.ce_section_error => { return "section" }
        Stage1EmitCoffErrorKind.ce_symbol_error => { return "symbol" }
        Stage1EmitCoffErrorKind.ce_relocation_error => { return "relocation" }
        Stage1EmitCoffErrorKind.ce_layout_error => { return "layout" }
    }
    return "unknown"
}

function stage1_emit_coff_error_text(err: Stage1EmitCoffError) -> string {
    return "COFF object " + stage1_emit_coff_error_tag(err.kind) + " error: " + err.message
}

// ---------------------------------------------------------------- data model

record Stage1EmitCoffRelocation {
    offset: integer,
    symbol: string,
    kind: integer,
}

record Stage1EmitCoffSection {
    name: string,
    data: Bytes,
    uninitialized_size: integer,
    alignment: integer,
    characteristics: integer,
    relocations: [Stage1EmitCoffRelocation],
}

record Stage1EmitCoffSymbol {
    name: string,
    value: integer,
    section_number: integer,
    is_function: boolean,
    storage_class: integer,
    aux_data: Bytes,
}

record Stage1EmitCoffObject {
    sections: [Stage1EmitCoffSection],
    symbols: [Stage1EmitCoffSymbol],
}

record Stage1EmitCoffSectionPlan {
    name: string,
    data: Bytes,
    relocations: [Stage1EmitCoffRelocation],
    uninitialized: boolean,
    size: integer,
    alignment: integer,
    characteristics: integer,
    raw_pointer: integer,
    reloc_pointer: integer,
}

record Stage1EmitCoffSymbolPlan {
    symbol: Stage1EmitCoffSymbol,
    index: integer,
    aux_count: integer,
}

record Stage1EmitCoffOutput {
    image: Bytes,
    file_size: integer,
    symbol_table_offset: integer,
    symbol_count: integer,
    string_table_offset: integer,
    string_table_size: integer,
    number_of_sections: integer,
}

// ---------------------------------------------------------------- helpers

function stage1_emit_coff_is_power_of_two(value: integer) -> boolean {
    if value <= 0 then {
        return false
    }
    return (value & (value - 1)) == 0
}

function stage1_emit_coff_align_up_impl(value: integer, alignment: integer) -> integer {
    let remainder = value % alignment
    if remainder == 0 then {
        return value
    }
    return value + (alignment - remainder)
}

function stage1_emit_coff_align_up(value: integer, alignment: integer) -> integer {
    if alignment < 1 or alignment > STAGE1_EMIT_COFF_MAX_ALIGNMENT then {
        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
            "alignment must be a power of two between 1 and " + string(STAGE1_EMIT_COFF_MAX_ALIGNMENT))
    }
    if not stage1_emit_coff_is_power_of_two(alignment) then {
        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
            "alignment must be a power of two between 1 and " + string(STAGE1_EMIT_COFF_MAX_ALIGNMENT))
    }
    if value < 0 then {
        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
            "alignment value must not be negative")
    }
    return stage1_emit_coff_align_up_impl(value, alignment)
}

function stage1_emit_coff_alignment_bits_impl(alignment: integer) -> integer {
    let mutable shift = 0
    let mutable size = 1
    while size < alignment {
        size = size * 2
        shift += 1
    }
    return (shift + 1) << 20
}

function stage1_emit_coff_alignment_bits(alignment: integer) -> integer {
    if alignment < 1 or alignment > STAGE1_EMIT_COFF_MAX_ALIGNMENT or not stage1_emit_coff_is_power_of_two(alignment) then {
        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
            "alignment must be a power of two between 1 and " + string(STAGE1_EMIT_COFF_MAX_ALIGNMENT))
    }
    return stage1_emit_coff_alignment_bits_impl(alignment)
}

function stage1_emit_coff_name_valid(text: string) -> boolean {
    if text.length() == 0 or text.length() > STAGE1_EMIT_COFF_MAX_NAME_LENGTH then {
        return false
    }
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code < 33 or code > 126 then {
            return false
        }
        i += 1
    }
    return true
}

// COFF field width of an AMD64 relocation type; 0 means the type has no
// fixed-size field to range-check (ABSOLUTE and PAIR markers).
function stage1_emit_coff_relocation_width(kind: integer) -> integer {
    if kind == STAGE1_EMIT_COFF_REL_AMD64_ADDR64 then {
        return 8
    }
    if kind == STAGE1_EMIT_COFF_REL_AMD64_SECTION then {
        return 2
    }
    if kind == STAGE1_EMIT_COFF_REL_AMD64_SECREL7 then {
        return 1
    }
    if kind == STAGE1_EMIT_COFF_REL_AMD64_ABSOLUTE or kind == STAGE1_EMIT_COFF_REL_AMD64_PAIR then {
        return 0
    }
    return 4
}

function stage1_emit_coff_append_u16(mutable out: Bytes, value: integer) {
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
}

function stage1_emit_coff_append_u32(mutable out: Bytes, value: integer) {
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 24) & 255)
}

// Appends a validated printable-ASCII name (at most 8 chars) NUL-padded to the
// fixed 8-byte COFF name field.
function stage1_emit_coff_append_short_name(mutable out: Bytes, text: string) {
    let mutable i = 0
    while i < text.length() {
        bytes.append(out, text[i] as integer)
        i += 1
    }
    while i < STAGE1_EMIT_COFF_SHORT_NAME_LENGTH {
        bytes.append(out, 0)
        i += 1
    }
}

function stage1_emit_coff_pad_to(mutable out: Bytes, target: integer) {
    if target < bytes.length(out) then {
        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
            "internal layout inconsistency: target " + string(target)
            + " is before current output length " + string(bytes.length(out)))
    }
    while bytes.length(out) < target {
        bytes.append(out, 0)
    }
}

// ---------------------------------------------------------------- constructors

function stage1_emit_coff_relocation(offset: integer, symbol: string, kind: integer) -> Stage1EmitCoffRelocation {
    return Stage1EmitCoffRelocation(offset: offset, symbol: symbol, kind: kind)
}

function stage1_emit_coff_section(name: string, data: Bytes, characteristics: integer, alignment: integer = 16) -> Stage1EmitCoffSection {
    return Stage1EmitCoffSection(
        name: name,
        data: data,
        uninitialized_size: 0,
        alignment: alignment,
        characteristics: characteristics,
        relocations: [])
}

function stage1_emit_coff_code_section(name: string, data: Bytes, alignment: integer = 16) -> Stage1EmitCoffSection {
    return stage1_emit_coff_section(name, data, STAGE1_EMIT_COFF_SCN_CODE, alignment)
}

function stage1_emit_coff_rdata_section(name: string, data: Bytes, alignment: integer = 16) -> Stage1EmitCoffSection {
    return stage1_emit_coff_section(name, data, STAGE1_EMIT_COFF_SCN_RDATA, alignment)
}

function stage1_emit_coff_data_section(name: string, data: Bytes, alignment: integer = 16) -> Stage1EmitCoffSection {
    return stage1_emit_coff_section(name, data, STAGE1_EMIT_COFF_SCN_DATA, alignment)
}

function stage1_emit_coff_bss_section(name: string, size: integer, alignment: integer = 16) -> Stage1EmitCoffSection {
    return Stage1EmitCoffSection(
        name: name,
        data: bytes.new(),
        uninitialized_size: size,
        alignment: alignment,
        characteristics: STAGE1_EMIT_COFF_SCN_BSS,
        relocations: [])
}

function stage1_emit_coff_with_relocations(section: Stage1EmitCoffSection, relocations: [Stage1EmitCoffRelocation]) -> Stage1EmitCoffSection {
    return Stage1EmitCoffSection(
        name: section.name,
        data: section.data,
        uninitialized_size: section.uninitialized_size,
        alignment: section.alignment,
        characteristics: section.characteristics,
        relocations: relocations)
}

function stage1_emit_coff_symbol(name: string, section_number: integer, value: integer, is_function: boolean, storage_class: integer) -> Stage1EmitCoffSymbol {
    return Stage1EmitCoffSymbol(
        name: name,
        value: value,
        section_number: section_number,
        is_function: is_function,
        storage_class: storage_class,
        aux_data: bytes.new())
}

function stage1_emit_coff_symbol_with_aux(name: string, section_number: integer, value: integer, is_function: boolean, storage_class: integer, aux_data: Bytes) -> Stage1EmitCoffSymbol {
    return Stage1EmitCoffSymbol(
        name: name,
        value: value,
        section_number: section_number,
        is_function: is_function,
        storage_class: storage_class,
        aux_data: aux_data)
}

function stage1_emit_coff_symbol_external(name: string, section_number: integer, value: integer, is_function: boolean = false) -> Stage1EmitCoffSymbol {
    return stage1_emit_coff_symbol(name, section_number, value, is_function, STAGE1_EMIT_COFF_SYM_CLASS_EXTERNAL)
}

function stage1_emit_coff_symbol_static(name: string, section_number: integer, value: integer, is_function: boolean = false) -> Stage1EmitCoffSymbol {
    return stage1_emit_coff_symbol(name, section_number, value, is_function, STAGE1_EMIT_COFF_SYM_CLASS_STATIC)
}

// COFF represents file-local symbols with IMAGE_SYM_CLASS_STATIC (3).
function stage1_emit_coff_symbol_local(name: string, section_number: integer, value: integer, is_function: boolean = false) -> Stage1EmitCoffSymbol {
    return stage1_emit_coff_symbol(name, section_number, value, is_function, STAGE1_EMIT_COFF_SYM_CLASS_STATIC)
}

function stage1_emit_coff_symbol_undefined(name: string) -> Stage1EmitCoffSymbol {
    return stage1_emit_coff_symbol(name, STAGE1_EMIT_COFF_SECTION_UNDEFINED, 0, false, STAGE1_EMIT_COFF_SYM_CLASS_EXTERNAL)
}

function stage1_emit_coff_object(sections: [Stage1EmitCoffSection], symbols: [Stage1EmitCoffSymbol]) -> Stage1EmitCoffObject {
    return Stage1EmitCoffObject(sections: sections, symbols: symbols)
}

// ---------------------------------------------------------------- writer

function stage1_emit_coff_build_impl(object: Stage1EmitCoffObject) -> Stage1EmitCoffOutput {
    let sections = object.sections
    let symbols = object.symbols
    let section_count = sections.length()
    if section_count == 0 then {
        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
            "COFF object needs at least one section")
    }
    if section_count > STAGE1_EMIT_COFF_MAX_SECTIONS then {
        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
            "COFF object has " + string(section_count) + " sections; at most "
            + string(STAGE1_EMIT_COFF_MAX_SECTIONS) + " are supported")
    }

    // ---- validate sections and build section plans
    let mutable section_names: {string: integer} = {}
    let mutable plans: [Stage1EmitCoffSectionPlan] = []
    let mutable i = 0
    while i < section_count {
        let sec = sections[i]
        if not stage1_emit_coff_name_valid(sec.name) then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
                "section name must be 1.." + string(STAGE1_EMIT_COFF_MAX_NAME_LENGTH)
                + " printable ASCII characters, got `" + sec.name + "`")
        }
        if maps.contains_key(section_names, sec.name) then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
                "section `" + sec.name + "` is already defined")
        }
        maps.set(section_names, sec.name, i + 1)
        if sec.characteristics <= 0 or sec.characteristics > STAGE1_EMIT_COFF_MAX_U32 then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
                "section `" + sec.name + "` characteristics must be a nonzero 32-bit value")
        }
        if (sec.characteristics & STAGE1_EMIT_COFF_SCN_ALIGN_MASK) != 0 then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
                "section `" + sec.name + "` characteristics must not include IMAGE_SCN_ALIGN_* bits; set the alignment field instead")
        }
        if sec.alignment < 1 or sec.alignment > STAGE1_EMIT_COFF_MAX_ALIGNMENT or not stage1_emit_coff_is_power_of_two(sec.alignment) then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
                "section `" + sec.name + "` alignment " + string(sec.alignment)
                + " must be a power of two between 1 and " + string(STAGE1_EMIT_COFF_MAX_ALIGNMENT))
        }
        let raw_length = bytes.length(sec.data)
        if raw_length > STAGE1_EMIT_COFF_MAX_U32 then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
                "section `" + sec.name + "` raw data exceeds 0xFFFFFFFF bytes")
        }
        if sec.uninitialized_size < 0 or sec.uninitialized_size > STAGE1_EMIT_COFF_MAX_U32 then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
                "section `" + sec.name + "` uninitialized_size must be between 0 and 0xFFFFFFFF")
        }
        let has_uninit = (sec.characteristics & STAGE1_EMIT_COFF_SCN_CNT_UNINITIALIZED_DATA) != 0
        let has_code = (sec.characteristics & STAGE1_EMIT_COFF_SCN_CNT_CODE) != 0
        let has_init = (sec.characteristics & STAGE1_EMIT_COFF_SCN_CNT_INITIALIZED_DATA) != 0
        if has_code and has_init then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
                "section `" + sec.name + "` cannot be both CNT_CODE and CNT_INITIALIZED_DATA")
        }
        if has_uninit and (has_code or has_init) then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
                "section `" + sec.name + "` combines CNT_UNINITIALIZED_DATA with code or initialized-data flags")
        }
        let mutable is_bss = false
        let mutable section_size = raw_length
        if has_uninit then {
            is_bss = true
            if raw_length != 0 then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
                    "uninitialized section `" + sec.name + "` must not carry raw data")
            }
            if sec.uninitialized_size == 0 then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
                    "uninitialized section `" + sec.name + "` needs a nonzero size")
            }
            section_size = sec.uninitialized_size
        } else {
            if sec.uninitialized_size != 0 then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
                    "section `" + sec.name + "` sets uninitialized_size without CNT_UNINITIALIZED_DATA")
            }
            if raw_length == 0 then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_section_error,
                    "section `" + sec.name + "` must contain raw data or an uninitialized size")
            }
        }
        if sec.relocations.length() > 65535 then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
                "section `" + sec.name + "` has " + string(sec.relocations.length())
                + " relocations; at most 65535 fit in one COFF section")
        }
        let flags = sec.characteristics | stage1_emit_coff_alignment_bits_impl(sec.alignment)
        plans.push(Stage1EmitCoffSectionPlan(
            name: sec.name,
            data: sec.data,
            relocations: sec.relocations,
            uninitialized: is_bss,
            size: section_size,
            alignment: sec.alignment,
            characteristics: flags,
            raw_pointer: 0,
            reloc_pointer: 0))
        i += 1
    }

    // ---- validate symbols and assign primary symbol table indices
    let mutable symbol_indices: {string: integer} = {}
    let mutable symbol_plans: [Stage1EmitCoffSymbolPlan] = []
    let mutable symbol_count = 0
    i = 0
    while i < symbols.length() {
        let sym = symbols[i]
        if not stage1_emit_coff_name_valid(sym.name) then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_symbol_error,
                "symbol name must be 1.." + string(STAGE1_EMIT_COFF_MAX_NAME_LENGTH)
                + " printable ASCII characters, got `" + sym.name + "`")
        }
        if maps.contains_key(symbol_indices, sym.name) then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_symbol_error,
                "symbol `" + sym.name + "` is already defined")
        }
        let aux_length = bytes.length(sym.aux_data)
        if aux_length % STAGE1_EMIT_COFF_AUX_SYMBOL_SIZE != 0 then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_symbol_error,
                "symbol `" + sym.name + "` auxiliary data length " + string(aux_length)
                + " is not a multiple of " + string(STAGE1_EMIT_COFF_AUX_SYMBOL_SIZE))
        }
        let aux_count = aux_length / STAGE1_EMIT_COFF_AUX_SYMBOL_SIZE
        if aux_count > 255 then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_symbol_error,
                "symbol `" + sym.name + "` has " + string(aux_count)
                + " auxiliary records; at most 255 are supported")
        }
        let storage = sym.storage_class
        if storage != STAGE1_EMIT_COFF_SYM_CLASS_EXTERNAL and storage != STAGE1_EMIT_COFF_SYM_CLASS_STATIC and storage != STAGE1_EMIT_COFF_SYM_CLASS_LABEL and storage != STAGE1_EMIT_COFF_SYM_CLASS_SECTION then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_symbol_error,
                "symbol `" + sym.name + "` has unsupported storage class " + string(storage))
        }
        let sn = sym.section_number
        if sn == STAGE1_EMIT_COFF_SECTION_UNDEFINED then {
            if storage != STAGE1_EMIT_COFF_SYM_CLASS_EXTERNAL then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_symbol_error,
                    "undefined symbol `" + sym.name + "` must use external storage class")
            }
            if sym.value != 0 then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_symbol_error,
                    "undefined symbol `" + sym.name + "` must have value 0")
            }
        } else if sn == STAGE1_EMIT_COFF_SECTION_ABSOLUTE then {
            if storage != STAGE1_EMIT_COFF_SYM_CLASS_EXTERNAL and storage != STAGE1_EMIT_COFF_SYM_CLASS_STATIC then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_symbol_error,
                    "absolute symbol `" + sym.name + "` must use external or static storage class")
            }
            if sym.value < 0 then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_symbol_error,
                    "absolute symbol `" + sym.name + "` value must not be negative")
            }
            if sym.value > STAGE1_EMIT_COFF_MAX_U32 then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_symbol_error,
                    "absolute symbol `" + sym.name + "` value " + string(sym.value)
                    + " exceeds 0xFFFFFFFF")
            }
        } else if sn >= 1 and sn <= section_count then {
            let section_size = plans[sn - 1].size
            if sym.value < 0 or sym.value > section_size then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_symbol_error,
                    "symbol `" + sym.name + "` value " + string(sym.value)
                    + " is outside section `" + plans[sn - 1].name + "` size " + string(section_size))
            }
            if storage == STAGE1_EMIT_COFF_SYM_CLASS_SECTION and sym.value != 0 then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_symbol_error,
                    "section symbol `" + sym.name + "` must have value 0")
            }
        } else {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_symbol_error,
                "symbol `" + sym.name + "` references invalid section number " + string(sn))
        }
        maps.set(symbol_indices, sym.name, symbol_count)
        symbol_plans.push(Stage1EmitCoffSymbolPlan(symbol: sym, index: symbol_count, aux_count: aux_count))
        symbol_count += 1 + aux_count
        if symbol_count > STAGE1_EMIT_COFF_MAX_U32 then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
                "symbol table exceeds 0xFFFFFFFF entries")
        }
        i += 1
    }

    // ---- validate relocations and stably sort each section's table by offset
    i = 0
    while i < plans.length() {
        let plan = plans[i]
        let rels = plan.relocations
        if plan.uninitialized and rels.length() > 0 then {
            stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_relocation_error,
                "uninitialized section `" + plan.name + "` cannot carry relocations")
        }
        let mutable sorted: [Stage1EmitCoffRelocation] = []
        let mutable j = 0
        while j < rels.length() {
            let rel = rels[j]
            if rel.kind < 0 or rel.kind > STAGE1_EMIT_COFF_REL_AMD64_MAX_TYPE then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_relocation_error,
                    "section `" + plan.name + "` relocation at offset " + string(rel.offset)
                    + " has unsupported AMD64 relocation type " + string(rel.kind))
            }
            if not maps.contains_key(symbol_indices, rel.symbol) then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_relocation_error,
                    "section `" + plan.name + "` relocation at offset " + string(rel.offset)
                    + " references unknown symbol `" + rel.symbol + "`")
            }
            if rel.offset < 0 then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_relocation_error,
                    "section `" + plan.name + "` relocation offset must not be negative")
            }
            let width = stage1_emit_coff_relocation_width(rel.kind)
            if width > 0 then {
                if rel.offset > plan.size - width then {
                    stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_relocation_error,
                        "section `" + plan.name + "` relocation at offset " + string(rel.offset)
                        + " with type " + string(rel.kind) + " (width " + string(width)
                        + ") exceeds section size " + string(plan.size))
                }
            } else {
                if rel.offset > plan.size then {
                    stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_relocation_error,
                        "section `" + plan.name + "` relocation at offset " + string(rel.offset)
                        + " exceeds section size " + string(plan.size))
                }
            }
            sorted.push(rel)
            j += 1
        }
        // Stable insertion sort by offset; equal offsets keep caller order.
        let mutable a = 1
        while a < sorted.length() {
            let key = sorted[a]
            let mutable b = a - 1
            let mutable shifting = true
            while shifting {
                if b >= 0 then {
                    if sorted[b].offset > key.offset then {
                        sorted[b + 1] = sorted[b]
                        b -= 1
                    } else {
                        shifting = false
                    }
                } else {
                    shifting = false
                }
            }
            sorted[b + 1] = key
            a += 1
        }
        plans[i] = Stage1EmitCoffSectionPlan(
            name: plan.name,
            data: plan.data,
            relocations: sorted,
            uninitialized: plan.uninitialized,
            size: plan.size,
            alignment: plan.alignment,
            characteristics: plan.characteristics,
            raw_pointer: 0,
            reloc_pointer: 0)
        i += 1
    }

    // ---- build the string table (4-byte size + deduplicated NUL-terminated strings)
    let mutable strtab_data = bytes.new()
    bytes.append(strtab_data, 0)
    bytes.append(strtab_data, 0)
    bytes.append(strtab_data, 0)
    bytes.append(strtab_data, 0)
    let mutable strtab_offsets: {string: integer} = {}
    i = 0
    while i < plans.length() {
        let nm = plans[i].name
        if nm.length() > STAGE1_EMIT_COFF_SHORT_NAME_LENGTH and not maps.contains_key(strtab_offsets, nm) then {
            let offset = bytes.length(strtab_data)
            bytes.append_string(strtab_data, nm)
            bytes.append(strtab_data, 0)
            maps.set(strtab_offsets, nm, offset)
        }
        i += 1
    }
    i = 0
    while i < symbol_plans.length() {
        let nm = symbol_plans[i].symbol.name
        if nm.length() > STAGE1_EMIT_COFF_SHORT_NAME_LENGTH and not maps.contains_key(strtab_offsets, nm) then {
            let offset = bytes.length(strtab_data)
            bytes.append_string(strtab_data, nm)
            bytes.append(strtab_data, 0)
            maps.set(strtab_offsets, nm, offset)
        }
        i += 1
    }
    let strtab_size = bytes.length(strtab_data)
    if strtab_size > STAGE1_EMIT_COFF_MAX_U32 then {
        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
            "string table exceeds 0xFFFFFFFF bytes")
    }
    bytes.set(strtab_data, 0, strtab_size & 255)
    bytes.set(strtab_data, 1, (strtab_size >> 8) & 255)
    bytes.set(strtab_data, 2, (strtab_size >> 16) & 255)
    bytes.set(strtab_data, 3, (strtab_size >> 24) & 255)
    i = 0
    while i < plans.length() {
        let nm = plans[i].name
        if nm.length() > STAGE1_EMIT_COFF_SHORT_NAME_LENGTH then {
            when maps.get(strtab_offsets, nm) is {
                Option.some(value: offset) => {
                    if offset > STAGE1_EMIT_COFF_MAX_SECTION_NAME_OFFSET then {
                        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
                            "string table offset " + string(offset) + " for section name `" + nm
                            + "` cannot be encoded in an 8-byte `/offset` section name")
                    }
                }
                Option.none => {
                    stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
                        "internal error: missing long section name offset")
                }
            }
        }
        i += 1
    }

    // ---- assign file offsets
    let header_size = STAGE1_EMIT_COFF_HEADER_SIZE + section_count * STAGE1_EMIT_COFF_SECTION_HEADER_SIZE
    let mutable cursor = header_size
    i = 0
    while i < plans.length() {
        let plan = plans[i]
        let mutable raw_pointer = 0
        let mutable reloc_pointer = 0
        if not plan.uninitialized then {
            let mutable raw_align = plan.alignment
            if raw_align < 4 then {
                raw_align = 4
            }
            cursor = stage1_emit_coff_align_up_impl(cursor, raw_align)
            if cursor > STAGE1_EMIT_COFF_MAX_U32 then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
                    "raw section data exceeds the 32-bit file offset range")
            }
            raw_pointer = cursor
            cursor += plan.size
            if cursor > STAGE1_EMIT_COFF_MAX_U32 then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
                    "raw section data exceeds the 32-bit file offset range")
            }
        }
        if plan.relocations.length() > 0 then {
            cursor = stage1_emit_coff_align_up_impl(cursor, 4)
            if cursor > STAGE1_EMIT_COFF_MAX_U32 then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
                    "relocation table exceeds the 32-bit file offset range")
            }
            reloc_pointer = cursor
            cursor += plan.relocations.length() * STAGE1_EMIT_COFF_RELOCATION_SIZE
            if cursor > STAGE1_EMIT_COFF_MAX_U32 then {
                stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
                    "relocation table exceeds the 32-bit file offset range")
            }
        }
        plans[i] = Stage1EmitCoffSectionPlan(
            name: plan.name,
            data: plan.data,
            relocations: plan.relocations,
            uninitialized: plan.uninitialized,
            size: plan.size,
            alignment: plan.alignment,
            characteristics: plan.characteristics,
            raw_pointer: raw_pointer,
            reloc_pointer: reloc_pointer)
        i += 1
    }
    let symbol_table_offset = stage1_emit_coff_align_up_impl(cursor, 4)
    let mutable file_end = symbol_table_offset + symbol_count * STAGE1_EMIT_COFF_SYMBOL_SIZE
    if file_end > STAGE1_EMIT_COFF_MAX_U32 then {
        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
            "symbol table exceeds the 32-bit file offset range")
    }
    let string_table_offset = file_end
    file_end = string_table_offset + strtab_size
    if file_end > STAGE1_EMIT_COFF_MAX_U32 then {
        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
            "COFF object size " + string(file_end) + " exceeds 0xFFFFFFFF bytes")
    }
    let file_size = file_end

    // ---- emit bytes sequentially
    let mutable out = bytes.new(file_size)

    // COFF file header (20 bytes).
    stage1_emit_coff_append_u16(out, STAGE1_EMIT_COFF_MACHINE_AMD64)
    stage1_emit_coff_append_u16(out, section_count)
    stage1_emit_coff_append_u32(out, 0) // TimeDateStamp (deterministic)
    stage1_emit_coff_append_u32(out, symbol_table_offset)
    stage1_emit_coff_append_u32(out, symbol_count)
    stage1_emit_coff_append_u16(out, 0) // SizeOfOptionalHeader
    stage1_emit_coff_append_u16(out, 0) // Characteristics
    if bytes.length(out) != STAGE1_EMIT_COFF_HEADER_SIZE then {
        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
            "internal error: COFF header size mismatch")
    }

    // Section headers (40 bytes each).
    i = 0
    while i < plans.length() {
        let plan = plans[i]
        if plan.name.length() <= STAGE1_EMIT_COFF_SHORT_NAME_LENGTH then {
            stage1_emit_coff_append_short_name(out, plan.name)
        } else {
            let mutable offset = 0
            when maps.get(strtab_offsets, plan.name) is {
                Option.some(value: found) => { offset = found }
                Option.none => {
                    stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
                        "internal error: missing long section name offset")
                }
            }
            let label = "/" + string(offset)
            stage1_emit_coff_append_short_name(out, label)
        }
        stage1_emit_coff_append_u32(out, 0) // VirtualSize (0 for objects)
        stage1_emit_coff_append_u32(out, 0) // VirtualAddress (0 for objects)
        stage1_emit_coff_append_u32(out, plan.size) // SizeOfRawData
        stage1_emit_coff_append_u32(out, plan.raw_pointer)
        stage1_emit_coff_append_u32(out, plan.reloc_pointer)
        stage1_emit_coff_append_u32(out, 0) // PointerToLinenumbers
        stage1_emit_coff_append_u16(out, plan.relocations.length())
        stage1_emit_coff_append_u16(out, 0) // NumberOfLinenumbers
        stage1_emit_coff_append_u32(out, plan.characteristics)
        i += 1
    }
    if bytes.length(out) != header_size then {
        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
            "internal error: section table size mismatch")
    }

    // Raw section payloads and relocation tables.
    i = 0
    while i < plans.length() {
        let plan = plans[i]
        if not plan.uninitialized then {
            stage1_emit_coff_pad_to(out, plan.raw_pointer)
            bytes.append_bytes(out, plan.data)
        }
        if plan.relocations.length() > 0 then {
            stage1_emit_coff_pad_to(out, plan.reloc_pointer)
            let mutable j = 0
            while j < plan.relocations.length() {
                let rel = plan.relocations[j]
                let mutable target_index = 0
                when maps.get(symbol_indices, rel.symbol) is {
                    Option.some(value: found) => { target_index = found }
                    Option.none => {
                        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_relocation_error,
                            "internal error: unresolved relocation symbol `" + rel.symbol + "`")
                    }
                }
                stage1_emit_coff_append_u32(out, rel.offset)
                stage1_emit_coff_append_u32(out, target_index)
                stage1_emit_coff_append_u16(out, rel.kind)
                j += 1
            }
        }
        i += 1
    }

    // Symbol table (18 bytes per entry plus auxiliary records).
    stage1_emit_coff_pad_to(out, symbol_table_offset)
    i = 0
    while i < symbol_plans.length() {
        let plan = symbol_plans[i]
        let sym = plan.symbol
        if sym.name.length() <= STAGE1_EMIT_COFF_SHORT_NAME_LENGTH then {
            stage1_emit_coff_append_short_name(out, sym.name)
        } else {
            let mutable offset = 0
            when maps.get(strtab_offsets, sym.name) is {
                Option.some(value: found) => { offset = found }
                Option.none => {
                    stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
                        "internal error: missing long symbol name offset")
                }
            }
            stage1_emit_coff_append_u32(out, 0)
            stage1_emit_coff_append_u32(out, offset)
        }
        stage1_emit_coff_append_u32(out, sym.value)
        let mutable encoded_section = sym.section_number
        if encoded_section == STAGE1_EMIT_COFF_SECTION_ABSOLUTE then {
            encoded_section = 65535
        }
        stage1_emit_coff_append_u16(out, encoded_section)
        let mutable symbol_type = STAGE1_EMIT_COFF_SYM_TYPE_NONE
        if sym.is_function then {
            symbol_type = STAGE1_EMIT_COFF_SYM_TYPE_FUNCTION
        }
        stage1_emit_coff_append_u16(out, symbol_type)
        bytes.append(out, sym.storage_class)
        bytes.append(out, plan.aux_count)
        if bytes.length(sym.aux_data) > 0 then {
            bytes.append_bytes(out, sym.aux_data)
        }
        i += 1
    }

    // String table.
    stage1_emit_coff_pad_to(out, string_table_offset)
    bytes.append_bytes(out, strtab_data)
    if bytes.length(out) != file_size then {
        stage1_emit_coff_fail(Stage1EmitCoffErrorKind.ce_layout_error,
            "internal error: COFF output length " + string(bytes.length(out))
            + " does not match planned file size " + string(file_size))
    }
    return Stage1EmitCoffOutput(
        image: out,
        file_size: file_size,
        symbol_table_offset: symbol_table_offset,
        symbol_count: symbol_count,
        string_table_offset: string_table_offset,
        string_table_size: strtab_size,
        number_of_sections: section_count)
}

// Builds a complete COFF object in memory.  Invalid input is reported as
// Result.error with a typed Stage1EmitCoffError; this function never throws.
function stage1_emit_coff_build(object: Stage1EmitCoffObject) -> Result<Stage1EmitCoffOutput, Stage1EmitCoffError> {
    try {
        let output = stage1_emit_coff_build_impl(object)
        return Result.ok(value: output)
    } catch e: Stage1EmitCoffError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1EmitCoffError(
        kind: Stage1EmitCoffErrorKind.ce_layout_error,
        message: "unreachable"))
}

// Convenience wrapper for callers that already have sections and symbols.
function stage1_emit_coff_build_sections(sections: [Stage1EmitCoffSection], symbols: [Stage1EmitCoffSymbol]) -> Result<Stage1EmitCoffOutput, Stage1EmitCoffError> {
    return stage1_emit_coff_build(stage1_emit_coff_object(sections, symbols))
}
