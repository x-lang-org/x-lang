// X stage1 self-hosting compiler: pure-X PE32+ (Windows x86_64) executable writer
// (module stage1_emit_pe)
//
// A from-scratch, dependency-free (stdlib `bytes` only) builder for minimal
// PE32+ console/GUI executables targeting AMD64.  It produces deterministic
// bytes: timestamps, symbol table pointers and checksums are always zero, so
// identical inputs always yield byte-identical images.
//
// Layout produced (fixed alignments, see constants below):
//   - DOS header at file offset 0 with `MZ`, e_lfanew = 0x40 at offset 0x3C.
//   - `PE\0\0` signature at 0x40, COFF file header (machine 0x8664, optional
//     header size 240) at 0x44, PE32+ optional header at 0x58.
//   - Section table at 0x148; SizeOfHeaders is the header end rounded up to
//     FileAlignment (0x200).
//   - Sections are emitted in caller order, each raw payload padded to
//     FileAlignment.  Section RVAs must be SectionAlignment (0x1000) multiples.
//   - Optional import table: the writer synthesizes a `.idata` section at
//     `import_section_rva` (or automatically after the highest section when it
//     is 0) containing the IMAGE_IMPORT_DESCRIPTOR array, ILT, IAT,
//     IMAGE_IMPORT_BY_NAME entries and DLL name strings for named imports.
//     Data directories 1 (import) and 12 (IAT) are populated.
//
// Public API (callable as `stage1_emit_pe.<name>` or directly as
// `stage1_emit_pe_<name>`):
//   Buffer builder:
//     buffer_new(capacity = 0) -> Stage1EmitPeBuffer
//     buffer_length(buffer) -> integer
//     buffer_is_empty(buffer) -> boolean
//     buffer_to_bytes(buffer) -> Bytes          (independent copy)
//     buffer_clear(buffer)
//     buffer_append_u8/u16/u32/u64(buffer, value)
//     buffer_append_bytes(buffer, data)
//     buffer_append_zeros(buffer, count)
//     buffer_append_ascii(buffer, text)
//     buffer_append_cstring(buffer, text)
//     buffer_patch_u8/u16/u32/u64(buffer, offset, value)
//     buffer_patch_bytes(buffer, offset, data)
//     buffer_patch_ascii(buffer, offset, text)
//     buffer_align_to(buffer, alignment, fill = 0)
//     align_up(value, alignment) -> integer
//     Buffer operations validate ranges and throw Stage1EmitPeError.
//   PE writer:
//     section(name, rva, virtual_size, data, characteristics) -> record
//     code_section(name, rva, code) / rdata_section / data_section helpers
//     import_dll(dll, functions) / kernel32_import(functions) -> record
//     build(entry_rva, sections, subsystem = SUBSYSTEM_CONSOLE,
//           imports = [], image_base = DEFAULT_IMAGE_BASE,
//           import_section_rva = 0) -> Result<Stage1EmitPeOutput, Stage1EmitPeError>
//     auto_import_rva(sections) -> Result<integer, Stage1EmitPeError>
//     import_plan(import_rva, imports) -> Result<Stage1EmitPeImportPlan, ...>
//     import_iat_rva(import_rva, imports) -> Result<integer, ...>
//     import_iat_rva_at(import_rva, imports, dll_index, function_index) -> Result<...>
//     error_tag(kind) -> string
//   Constants: SCN_CODE (0x60000020), SCN_RDATA (0x40000040),
//     SCN_DATA (0xC0000040), SCN_BSS (0xC0000080),
//     SUBSYSTEM_WINDOWS_GUI (2), SUBSYSTEM_CONSOLE (3), DEFAULT_IMAGE_BASE
//     (0x140000000), FILE_ALIGNMENT (0x200), SECTION_ALIGNMENT (0x1000).
//
// Limitations (honest scope of this writer):
//   - No base relocations: data directory 5 is empty and the image should be
//     loaded at ImageBase; no ASLR/DYNAMIC_BASE flag is set.
//   - No exports, resources, TLS, exception (.pdata/.xdata), debug, load
//     config, or bound imports.  Other data directories are zero.
//   - Imports are by name only (hint/name), no ordinal imports or delay-load.
//   - Section names are limited to 8 ASCII characters (no long-name `/nnn`
//     string table).  No COFF symbol table.
//   - Checksum is left zero (Windows loads user executables without it).
//   - No import/export forwarders, no explicit section sorting (caller order
//     is preserved), and no streaming write to disk (returns in-memory bytes).

module stage1_emit_pe

import bytes
import errors

// ---------------------------------------------------------------- constants

constant STAGE1_EMIT_PE_MACHINE_AMD64 = 0x8664
constant STAGE1_EMIT_PE_MAGIC_PE32_PLUS = 0x20B
constant STAGE1_EMIT_PE_DEFAULT_IMAGE_BASE = 0x140000000
constant STAGE1_EMIT_PE_FILE_ALIGNMENT = 0x200
constant STAGE1_EMIT_PE_SECTION_ALIGNMENT = 0x1000
constant STAGE1_EMIT_PE_SUBSYSTEM_WINDOWS_GUI = 2
constant STAGE1_EMIT_PE_SUBSYSTEM_CONSOLE = 3
// NX_COMPAT | TERMINAL_SERVER_AWARE.  High-entropy VA and dynamic base are
// deliberately NOT set: the writer emits no base relocation table, and Windows
// still relocates images with DYNAMIC_BASE when no relocations are present.
// Clearing both ASLR flags guarantees the image loads at its preferred
// ImageBase, which absolute data references depend on.
constant STAGE1_EMIT_PE_DLL_CHARACTERISTICS = 0x8100

// Section characteristics.
constant STAGE1_EMIT_PE_SCN_CNT_CODE = 0x00000020
constant STAGE1_EMIT_PE_SCN_CNT_INITIALIZED_DATA = 0x00000040
constant STAGE1_EMIT_PE_SCN_CNT_UNINITIALIZED_DATA = 0x00000080
constant STAGE1_EMIT_PE_SCN_MEM_EXECUTE = 0x20000000
constant STAGE1_EMIT_PE_SCN_MEM_READ = 0x40000000
constant STAGE1_EMIT_PE_SCN_MEM_WRITE = 0x80000000
constant STAGE1_EMIT_PE_SCN_CODE = 0x60000020
constant STAGE1_EMIT_PE_SCN_RDATA = 0x40000040
constant STAGE1_EMIT_PE_SCN_DATA = 0xC0000040
constant STAGE1_EMIT_PE_SCN_BSS = 0xC0000080

// Fixed header geometry.
constant STAGE1_EMIT_PE_DOS_HEADER_SIZE = 64
constant STAGE1_EMIT_PE_PE_OFFSET = 0x40
constant STAGE1_EMIT_PE_COFF_HEADER_SIZE = 20
constant STAGE1_EMIT_PE_OPTIONAL_HEADER_SIZE = 240
constant STAGE1_EMIT_PE_SECTION_HEADER_SIZE = 40
constant STAGE1_EMIT_PE_SECTION_TABLE_OFFSET = 0x148
constant STAGE1_EMIT_PE_DATA_DIRECTORY_COUNT = 16
constant STAGE1_EMIT_PE_MAX_U32 = 0xFFFFFFFF
constant STAGE1_EMIT_PE_MAX_IMAGE_BASE_END = 0x7FFFFFFFFFFF

// ---------------------------------------------------------------- types

choice Stage1EmitPeErrorKind {
    pe_buffer_error,
    pe_section_error,
    pe_import_error,
    pe_header_error,
    pe_layout_error,
}

record Stage1EmitPeError {
    kind: Stage1EmitPeErrorKind,
    message: string,
}

record Stage1EmitPeBuffer {
    data: Bytes,
}

record Stage1EmitPeSection {
    name: string,
    rva: integer,
    virtual_size: integer,
    data: Bytes,
    characteristics: integer,
}

record Stage1EmitPeImport {
    dll: string,
    functions: [string],
}

record Stage1EmitPeImportPlan {
    rva: integer,
    size: integer,
    descriptors_size: integer,
    ilt_offset: integer,
    iat_offset: integer,
    iat_size: integer,
    hint_names_offset: integer,
    dll_names_offset: integer,
    thunk_count: integer,
    dll_count: integer,
}

record Stage1EmitPeSectionPlan {
    section: Stage1EmitPeSection,
    virtual_size: integer,
    raw_size: integer,
    raw_pointer: integer,
    raw_length: integer,
}

record Stage1EmitPeOutput {
    image: Bytes,
    image_base: integer,
    entry_rva: integer,
    subsystem: integer,
    number_of_sections: integer,
    size_of_headers: integer,
    size_of_image: integer,
    file_size: integer,
    import_directory_rva: integer,
    import_directory_size: integer,
    import_section_rva: integer,
    import_iat_rva: integer,
    import_iat_size: integer,
}

// ---------------------------------------------------------------- errors

function stage1_emit_pe_fail(kind: Stage1EmitPeErrorKind, message: string) {
    throw Stage1EmitPeError(kind: kind, message: message)
}

function stage1_emit_pe_error_tag(kind: Stage1EmitPeErrorKind) -> string {
    when kind is {
        Stage1EmitPeErrorKind.pe_buffer_error => { return "buffer" }
        Stage1EmitPeErrorKind.pe_section_error => { return "section" }
        Stage1EmitPeErrorKind.pe_import_error => { return "import" }
        Stage1EmitPeErrorKind.pe_header_error => { return "header" }
        Stage1EmitPeErrorKind.pe_layout_error => { return "layout" }
    }
    return "unknown"
}

// ---------------------------------------------------------------- generic helpers

function stage1_emit_pe_align_up(value: integer, alignment: integer) -> integer {
    if alignment <= 0 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_buffer_error,
            "alignment must be a positive power of two")
    }
    if (alignment & (alignment - 1)) != 0 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_buffer_error,
            "alignment must be a positive power of two")
    }
    if value < 0 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_buffer_error,
            "alignment value must not be negative")
    }
    let remainder = value % alignment
    if remainder == 0 then {
        return value
    }
    return value + (alignment - remainder)
}

function stage1_emit_pe_ascii_valid(text: string, allow_empty: boolean) -> boolean {
    if text.length() == 0 then {
        return allow_empty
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

// ---------------------------------------------------------------- byte buffer

function stage1_emit_pe_buffer_new(capacity: integer = 0) -> Stage1EmitPeBuffer {
    if capacity < 0 or capacity > 1073741824 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_buffer_error,
            "buffer capacity must be between 0 and 1073741824")
    }
    return Stage1EmitPeBuffer(data: bytes.new(capacity))
}

function stage1_emit_pe_buffer_length(buffer: Stage1EmitPeBuffer) -> integer {
    return bytes.length(buffer.data)
}

function stage1_emit_pe_buffer_is_empty(buffer: Stage1EmitPeBuffer) -> boolean {
    return bytes.length(buffer.data) == 0
}

function stage1_emit_pe_buffer_to_bytes(buffer: Stage1EmitPeBuffer) -> Bytes {
    return bytes.copy(buffer.data)
}

function stage1_emit_pe_buffer_clear(buffer: Stage1EmitPeBuffer) {
    bytes.clear(buffer.data)
}

function stage1_emit_pe_check_u8(value: integer, what: string) {
    if value < 0 or value > 255 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_buffer_error,
            what + " must be between 0 and 255")
    }
}

function stage1_emit_pe_check_u16(value: integer, what: string) {
    if value < 0 or value > 65535 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_buffer_error,
            what + " must be between 0 and 65535")
    }
}

function stage1_emit_pe_check_u32(value: integer, what: string) {
    if value < 0 or value > 0xFFFFFFFF then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_buffer_error,
            what + " must be between 0 and 0xFFFFFFFF")
    }
}

function stage1_emit_pe_buffer_check_range(buffer: Stage1EmitPeBuffer, offset: integer, width: integer, what: string) {
    let length = bytes.length(buffer.data)
    if offset < 0 or offset > length - width then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_buffer_error,
            what + " range at offset " + string(offset) + " exceeds buffer length " + string(length))
    }
}

function stage1_emit_pe_buffer_append_u8(buffer: Stage1EmitPeBuffer, value: integer) {
    stage1_emit_pe_check_u8(value, "u8 value")
    bytes.append(buffer.data, value)
}

function stage1_emit_pe_buffer_append_u16(buffer: Stage1EmitPeBuffer, value: integer) {
    stage1_emit_pe_check_u16(value, "u16 value")
    bytes.append(buffer.data, value & 255)
    bytes.append(buffer.data, (value >> 8) & 255)
}

function stage1_emit_pe_buffer_append_u32(buffer: Stage1EmitPeBuffer, value: integer) {
    stage1_emit_pe_check_u32(value, "u32 value")
    bytes.append(buffer.data, value & 255)
    bytes.append(buffer.data, (value >> 8) & 255)
    bytes.append(buffer.data, (value >> 16) & 255)
    bytes.append(buffer.data, (value >> 24) & 255)
}

// Writes the low 64 bits of value in little-endian order (two's complement for
// negative values).
function stage1_emit_pe_buffer_append_u64(buffer: Stage1EmitPeBuffer, value: integer) {
    let mutable shift = 0
    while shift < 64 {
        bytes.append(buffer.data, (value >> shift) & 255)
        shift += 8
    }
}

function stage1_emit_pe_buffer_append_bytes(buffer: Stage1EmitPeBuffer, data: Bytes) {
    bytes.append_bytes(buffer.data, data)
}

function stage1_emit_pe_buffer_append_zeros(buffer: Stage1EmitPeBuffer, count: integer) {
    if count < 0 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_buffer_error,
            "zero padding count must not be negative")
    }
    let mutable i = 0
    while i < count {
        bytes.append(buffer.data, 0)
        i += 1
    }
}

function stage1_emit_pe_buffer_append_ascii(buffer: Stage1EmitPeBuffer, text: string) {
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code > 127 then {
            stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_buffer_error,
                "ASCII text contains a character above U+007F at index " + string(i))
        }
        bytes.append(buffer.data, code)
        i += 1
    }
}

function stage1_emit_pe_buffer_append_cstring(buffer: Stage1EmitPeBuffer, text: string) {
    stage1_emit_pe_buffer_append_ascii(buffer, text)
    bytes.append(buffer.data, 0)
}

function stage1_emit_pe_buffer_patch_u8(buffer: Stage1EmitPeBuffer, offset: integer, value: integer) {
    stage1_emit_pe_check_u8(value, "u8 value")
    stage1_emit_pe_buffer_check_range(buffer, offset, 1, "patch_u8")
    bytes.set(buffer.data, offset, value)
}

function stage1_emit_pe_buffer_patch_u16(buffer: Stage1EmitPeBuffer, offset: integer, value: integer) {
    stage1_emit_pe_check_u16(value, "u16 value")
    stage1_emit_pe_buffer_check_range(buffer, offset, 2, "patch_u16")
    bytes.set(buffer.data, offset, value & 255)
    bytes.set(buffer.data, offset + 1, (value >> 8) & 255)
}

function stage1_emit_pe_buffer_patch_u32(buffer: Stage1EmitPeBuffer, offset: integer, value: integer) {
    stage1_emit_pe_check_u32(value, "u32 value")
    stage1_emit_pe_buffer_check_range(buffer, offset, 4, "patch_u32")
    bytes.set(buffer.data, offset, value & 255)
    bytes.set(buffer.data, offset + 1, (value >> 8) & 255)
    bytes.set(buffer.data, offset + 2, (value >> 16) & 255)
    bytes.set(buffer.data, offset + 3, (value >> 24) & 255)
}

function stage1_emit_pe_buffer_patch_u64(buffer: Stage1EmitPeBuffer, offset: integer, value: integer) {
    stage1_emit_pe_buffer_check_range(buffer, offset, 8, "patch_u64")
    let mutable shift = 0
    let mutable k = 0
    while k < 8 {
        bytes.set(buffer.data, offset + k, (value >> shift) & 255)
        shift += 8
        k += 1
    }
}

function stage1_emit_pe_buffer_patch_bytes(buffer: Stage1EmitPeBuffer, offset: integer, data: Bytes) {
    let count = bytes.length(data)
    stage1_emit_pe_buffer_check_range(buffer, offset, count, "patch_bytes")
    let mutable i = 0
    while i < count {
        let byte_value = bytes.get(data, i)
        when byte_value is {
            Option.some(value: b) => { bytes.set(buffer.data, offset + i, b) }
            Option.none => { }
        }
        i += 1
    }
}

function stage1_emit_pe_buffer_patch_ascii(buffer: Stage1EmitPeBuffer, offset: integer, text: string) {
    let count = text.length()
    stage1_emit_pe_buffer_check_range(buffer, offset, count, "patch_ascii")
    let mutable i = 0
    while i < count {
        let code = text[i] as integer
        if code > 127 then {
            stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_buffer_error,
                "ASCII text contains a character above U+007F at index " + string(i))
        }
        bytes.set(buffer.data, offset + i, code)
        i += 1
    }
}

function stage1_emit_pe_buffer_align_to(buffer: Stage1EmitPeBuffer, alignment: integer, fill: integer = 0) {
    stage1_emit_pe_check_u8(fill, "alignment fill byte")
    let length = bytes.length(buffer.data)
    let padded = stage1_emit_pe_align_up(length, alignment)
    let mutable i = length
    while i < padded {
        bytes.append(buffer.data, fill)
        i += 1
    }
}

// ---------------------------------------------------------------- constructors

function stage1_emit_pe_section(name: string, rva: integer, virtual_size: integer, data: Bytes, characteristics: integer) -> Stage1EmitPeSection {
    return Stage1EmitPeSection(
        name: name,
        rva: rva,
        virtual_size: virtual_size,
        data: data,
        characteristics: characteristics)
}

function stage1_emit_pe_code_section(name: string, rva: integer, code: Bytes) -> Stage1EmitPeSection {
    return stage1_emit_pe_section(name, rva, 0, code, STAGE1_EMIT_PE_SCN_CODE)
}

function stage1_emit_pe_rdata_section(name: string, rva: integer, data: Bytes) -> Stage1EmitPeSection {
    return stage1_emit_pe_section(name, rva, 0, data, STAGE1_EMIT_PE_SCN_RDATA)
}

function stage1_emit_pe_data_section(name: string, rva: integer, data: Bytes) -> Stage1EmitPeSection {
    return stage1_emit_pe_section(name, rva, 0, data, STAGE1_EMIT_PE_SCN_DATA)
}

function stage1_emit_pe_import_dll(dll: string, functions: [string]) -> Stage1EmitPeImport {
    return Stage1EmitPeImport(dll: dll, functions: functions)
}

function stage1_emit_pe_kernel32_import(functions: [string]) -> Stage1EmitPeImport {
    return Stage1EmitPeImport(dll: "kernel32.dll", functions: functions)
}

// ---------------------------------------------------------------- validation helpers

function stage1_emit_pe_check_section(section: Stage1EmitPeSection) {
    if section.name.length() == 0 or section.name.length() > 8 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_section_error,
            "section name must be 1 to 8 ASCII characters, got `" + section.name + "`")
    }
    if not stage1_emit_pe_ascii_valid(section.name, false) then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_section_error,
            "section name must contain only printable ASCII characters: `" + section.name + "`")
    }
    if section.rva <= 0 or section.rva > STAGE1_EMIT_PE_MAX_U32 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_section_error,
            "section `" + section.name + "` RVA must be between 1 and 0xFFFFFFFF")
    }
    if section.rva < STAGE1_EMIT_PE_SECTION_ALIGNMENT or section.rva % STAGE1_EMIT_PE_SECTION_ALIGNMENT != 0 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_section_error,
            "section `" + section.name + "` RVA must be a nonzero multiple of 0x1000")
    }
    if section.characteristics <= 0 or section.characteristics > STAGE1_EMIT_PE_MAX_U32 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_section_error,
            "section `" + section.name + "` characteristics must be a nonzero 32-bit value")
    }
}

function stage1_emit_pe_effective_virtual_size(section: Stage1EmitPeSection) -> integer {
    let raw_length = bytes.length(section.data)
    if raw_length > STAGE1_EMIT_PE_MAX_U32 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_section_error,
            "section `" + section.name + "` raw data exceeds 4 GiB")
    }
    if section.virtual_size < 0 or section.virtual_size > STAGE1_EMIT_PE_MAX_U32 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_section_error,
            "section `" + section.name + "` virtual_size must be between 0 and 0xFFFFFFFF")
    }
    if section.virtual_size == 0 then {
        if raw_length == 0 then {
            stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_section_error,
                "section `" + section.name + "` has neither raw data nor virtual_size")
        }
        return raw_length
    }
    if section.virtual_size < raw_length then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_section_error,
            "section `" + section.name + "` virtual_size " + string(section.virtual_size)
            + " is smaller than its raw data length " + string(raw_length))
    }
    return section.virtual_size
}

function stage1_emit_pe_aligned_virtual_end(section: Stage1EmitPeSection, effective_virtual_size: integer) -> integer {
    let unaligned_end = section.rva + effective_virtual_size
    if unaligned_end > STAGE1_EMIT_PE_MAX_U32 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_layout_error,
            "section `" + section.name + "` extends past the 32-bit RVA space")
    }
    let aligned_end = stage1_emit_pe_align_up(unaligned_end, STAGE1_EMIT_PE_SECTION_ALIGNMENT)
    if aligned_end > STAGE1_EMIT_PE_MAX_U32 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_layout_error,
            "section `" + section.name + "` aligned end exceeds 0xFFFFFFFF")
    }
    return aligned_end
}

// ---------------------------------------------------------------- import table

// Computes the deterministic layout of the import table that would be placed at
// import_rva.  Throws Stage1EmitPeError on invalid names or ranges.
function stage1_emit_pe_compute_import_plan(import_rva: integer, imports: [Stage1EmitPeImport]) -> Stage1EmitPeImportPlan {
    if imports.length() == 0 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_import_error,
            "import table needs at least one DLL import")
    }
    if import_rva < STAGE1_EMIT_PE_SECTION_ALIGNMENT or import_rva > STAGE1_EMIT_PE_MAX_U32 or import_rva % STAGE1_EMIT_PE_SECTION_ALIGNMENT != 0 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_import_error,
            "import section RVA must be a nonzero multiple of 0x1000")
    }
    let dll_count = imports.length()
    let descriptors_size = (dll_count + 1) * 20
    let ilt_offset = stage1_emit_pe_align_up(descriptors_size, 8)
    let mutable thunk_count = 0
    let mutable hint_names_size = 0
    let mutable dll_names_size = 0
    let mutable i = 0
    while i < dll_count {
        let entry = imports[i]
        if entry.dll.length() == 0 or entry.dll.length() > 255 then {
            stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_import_error,
                "import DLL name must be 1 to 255 characters long")
        }
        if not stage1_emit_pe_ascii_valid(entry.dll, false) then {
            stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_import_error,
                "import DLL name must contain only printable ASCII characters: `" + entry.dll + "`")
        }
        if entry.functions.length() == 0 then {
            stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_import_error,
                "import DLL `" + entry.dll + "` needs at least one function")
        }
        dll_names_size += entry.dll.length() + 1
        thunk_count += entry.functions.length() + 1
        let mutable j = 0
        while j < entry.functions.length() {
            let function_name = entry.functions[j]
            if function_name.length() == 0 or function_name.length() > 1024 then {
                stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_import_error,
                    "import function name in `" + entry.dll + "` must be 1 to 1024 characters long")
            }
            if not stage1_emit_pe_ascii_valid(function_name, false) then {
                stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_import_error,
                    "import function name `" + function_name + "` in `" + entry.dll
                    + "` must contain only printable ASCII characters")
            }
            hint_names_size += stage1_emit_pe_align_up(2 + function_name.length() + 1, 2)
            j += 1
        }
        i += 1
    }
    let thunk_bytes = thunk_count * 8
    let iat_offset = ilt_offset + thunk_bytes
    let hint_names_offset = iat_offset + thunk_bytes
    let dll_names_offset = hint_names_offset + hint_names_size
    let size = stage1_emit_pe_align_up(dll_names_offset + dll_names_size, 4)
    if size > STAGE1_EMIT_PE_MAX_U32 or import_rva + size > STAGE1_EMIT_PE_MAX_U32 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_import_error,
            "import table exceeds the 32-bit RVA range")
    }
    return Stage1EmitPeImportPlan(
        rva: import_rva,
        size: size,
        descriptors_size: descriptors_size,
        ilt_offset: ilt_offset,
        iat_offset: iat_offset,
        iat_size: thunk_bytes,
        hint_names_offset: hint_names_offset,
        dll_names_offset: dll_names_offset,
        thunk_count: thunk_count,
        dll_count: dll_count)
}

function stage1_emit_pe_encode_imports(plan: Stage1EmitPeImportPlan, imports: [Stage1EmitPeImport]) -> Bytes {
    let buffer = stage1_emit_pe_buffer_new(plan.size)
    stage1_emit_pe_buffer_append_zeros(buffer, plan.size)
    let mutable ilt_cursor = plan.ilt_offset
    let mutable iat_cursor = plan.iat_offset
    let mutable hint_cursor = plan.hint_names_offset
    let mutable dll_cursor = plan.dll_names_offset
    let mutable i = 0
    while i < imports.length() {
        let entry = imports[i]
        let descriptor_offset = i * 20
        // IMAGE_IMPORT_DESCRIPTOR: OriginalFirstThunk, TimeDateStamp,
        // ForwarderChain, Name, FirstThunk.
        stage1_emit_pe_buffer_patch_u32(buffer, descriptor_offset, plan.rva + ilt_cursor)
        stage1_emit_pe_buffer_patch_u32(buffer, descriptor_offset + 4, 0)
        stage1_emit_pe_buffer_patch_u32(buffer, descriptor_offset + 8, 0)
        stage1_emit_pe_buffer_patch_u32(buffer, descriptor_offset + 12, plan.rva + dll_cursor)
        stage1_emit_pe_buffer_patch_u32(buffer, descriptor_offset + 16, plan.rva + iat_cursor)
        let mutable j = 0
        while j < entry.functions.length() {
            let function_name = entry.functions[j]
            let thunk_rva = plan.rva + hint_cursor
            let mutable k = 0
            while k < 8 {
                stage1_emit_pe_buffer_patch_u8(buffer, ilt_cursor + k, (thunk_rva >> (k * 8)) & 255)
                stage1_emit_pe_buffer_patch_u8(buffer, iat_cursor + k, (thunk_rva >> (k * 8)) & 255)
                k += 1
            }
            stage1_emit_pe_buffer_patch_u16(buffer, hint_cursor, 0)
            stage1_emit_pe_buffer_patch_ascii(buffer, hint_cursor + 2, function_name)
            stage1_emit_pe_buffer_patch_u8(buffer, hint_cursor + 2 + function_name.length(), 0)
            hint_cursor += stage1_emit_pe_align_up(2 + function_name.length() + 1, 2)
            ilt_cursor += 8
            iat_cursor += 8
            j += 1
        }
        // Terminating zero thunk entries (buffer is already zero-filled).
        ilt_cursor += 8
        iat_cursor += 8
        stage1_emit_pe_buffer_patch_ascii(buffer, dll_cursor, entry.dll)
        stage1_emit_pe_buffer_patch_u8(buffer, dll_cursor + entry.dll.length(), 0)
        dll_cursor += entry.dll.length() + 1
        i += 1
    }
    return stage1_emit_pe_buffer_to_bytes(buffer)
}

function stage1_emit_pe_import_plan(import_rva: integer, imports: [Stage1EmitPeImport]) -> Result<Stage1EmitPeImportPlan, Stage1EmitPeError> {
    try {
        let plan = stage1_emit_pe_compute_import_plan(import_rva, imports)
        return Result.ok(value: plan)
    } catch e: Stage1EmitPeError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1EmitPeError(kind: Stage1EmitPeErrorKind.pe_import_error, message: "unreachable"))
}

function stage1_emit_pe_import_iat_rva_at(import_rva: integer, imports: [Stage1EmitPeImport], dll_index: integer, function_index: integer) -> Result<integer, Stage1EmitPeError> {
    try {
        let plan = stage1_emit_pe_compute_import_plan(import_rva, imports)
        if dll_index < 0 or dll_index >= imports.length() then {
            stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_import_error,
                "import DLL index " + string(dll_index) + " is out of range")
        }
        let entry = imports[dll_index]
        if function_index < 0 or function_index >= entry.functions.length() then {
            stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_import_error,
                "import function index " + string(function_index) + " is out of range for `" + entry.dll + "`")
        }
        let mutable block_entries = 0
        let mutable i = 0
        while i < dll_index {
            block_entries += imports[i].functions.length() + 1
            i += 1
        }
        let thunk_rva = plan.rva + plan.iat_offset + (block_entries + function_index) * 8
        return Result.ok(value: thunk_rva)
    } catch e: Stage1EmitPeError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1EmitPeError(kind: Stage1EmitPeErrorKind.pe_import_error, message: "unreachable"))
}

function stage1_emit_pe_import_iat_rva(import_rva: integer, imports: [Stage1EmitPeImport]) -> Result<integer, Stage1EmitPeError> {
    return stage1_emit_pe_import_iat_rva_at(import_rva, imports, 0, 0)
}

// Returns the RVA where a synthesized `.idata` section would be placed when
// `import_section_rva` is 0: the highest aligned section end, which is already
// a multiple of SectionAlignment.
function stage1_emit_pe_auto_import_rva(sections: [Stage1EmitPeSection]) -> Result<integer, Stage1EmitPeError> {
    try {
        if sections.length() == 0 then {
            stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_section_error,
                "PE image needs at least one section")
        }
        let mutable highest_end = 0
        let mutable i = 0
        while i < sections.length() {
            let section = sections[i]
            stage1_emit_pe_check_section(section)
            let effective_virtual_size = stage1_emit_pe_effective_virtual_size(section)
            let aligned_end = stage1_emit_pe_aligned_virtual_end(section, effective_virtual_size)
            if aligned_end > highest_end then {
                highest_end = aligned_end
            }
            i += 1
        }
        if highest_end <= 0 or highest_end > STAGE1_EMIT_PE_MAX_U32 then {
            stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_layout_error,
                "cannot derive an import section RVA in the 32-bit RVA space")
        }
        return Result.ok(value: highest_end)
    } catch e: Stage1EmitPeError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1EmitPeError(kind: Stage1EmitPeErrorKind.pe_layout_error, message: "unreachable"))
}

// ---------------------------------------------------------------- PE writer

function stage1_emit_pe_build_impl(
    entry_rva: integer,
    sections: [Stage1EmitPeSection],
    subsystem: integer,
    imports: [Stage1EmitPeImport],
    image_base: integer,
    import_section_rva: integer
) -> Stage1EmitPeOutput {
    if sections.length() == 0 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_section_error,
            "PE image needs at least one section")
    }
    if entry_rva <= 0 or entry_rva > STAGE1_EMIT_PE_MAX_U32 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_header_error,
            "entry RVA must be between 1 and 0xFFFFFFFF")
    }
    if subsystem < 0 or subsystem > 14 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_header_error,
            "subsystem must be between 0 and 14")
    }
    if image_base <= 0 or image_base > STAGE1_EMIT_PE_MAX_IMAGE_BASE_END then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_header_error,
            "image base must be positive and fit below 0x800000000000")
    }
    if (image_base & 0xFFFF) != 0 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_header_error,
            "image base must be a multiple of 0x10000 (64 KiB)")
    }

    let mutable all_sections: [Stage1EmitPeSection] = []
    let mutable i = 0
    while i < sections.length() {
        stage1_emit_pe_check_section(sections[i])
        all_sections.push(sections[i])
        i += 1
    }

    let mutable has_imports = false
    let mutable import_plan = Stage1EmitPeImportPlan(
        rva: 0, size: 0, descriptors_size: 0, ilt_offset: 0, iat_offset: 0,
        iat_size: 0, hint_names_offset: 0, dll_names_offset: 0,
        thunk_count: 0, dll_count: 0)
    if imports.length() > 0 then {
        has_imports = true
        let mutable import_rva = import_section_rva
        if import_rva == 0 then {
            let mutable highest_end = 0
            let mutable si = 0
            while si < all_sections.length() {
                let section = all_sections[si]
                let effective = stage1_emit_pe_effective_virtual_size(section)
                let aligned_end = stage1_emit_pe_aligned_virtual_end(section, effective)
                if aligned_end > highest_end then {
                    highest_end = aligned_end
                }
                si += 1
            }
            if highest_end <= 0 then {
                stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_layout_error,
                    "cannot derive an import section RVA")
            }
            import_rva = highest_end
        } else {
            if import_rva < STAGE1_EMIT_PE_SECTION_ALIGNMENT or import_rva > STAGE1_EMIT_PE_MAX_U32 or import_rva % STAGE1_EMIT_PE_SECTION_ALIGNMENT != 0 then {
                stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_import_error,
                    "import section RVA must be a nonzero multiple of 0x1000")
            }
        }
        import_plan = stage1_emit_pe_compute_import_plan(import_rva, imports)
        let import_data = stage1_emit_pe_encode_imports(import_plan, imports)
        all_sections.push(Stage1EmitPeSection(
            name: ".idata",
            rva: import_plan.rva,
            virtual_size: bytes.length(import_data),
            data: import_data,
            characteristics: STAGE1_EMIT_PE_SCN_RDATA))
    }

    // Build per-section layout plans (effective virtual and padded raw sizes).
    let mutable plans: [Stage1EmitPeSectionPlan] = []
    i = 0
    while i < all_sections.length() {
        let section = all_sections[i]
        let raw_length = bytes.length(section.data)
        let effective = stage1_emit_pe_effective_virtual_size(section)
        let mutable raw_size = 0
        if raw_length > 0 then {
            raw_size = stage1_emit_pe_align_up(raw_length, STAGE1_EMIT_PE_FILE_ALIGNMENT)
            if raw_size > STAGE1_EMIT_PE_MAX_U32 then {
                stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_layout_error,
                    "section `" + section.name + "` padded raw size exceeds 0xFFFFFFFF")
            }
        }
        plans.push(Stage1EmitPeSectionPlan(
            section: section,
            virtual_size: effective,
            raw_size: raw_size,
            raw_pointer: 0,
            raw_length: raw_length))
        i += 1
    }

    // Reject overlapping section virtual ranges and compute SizeOfImage.
    let mutable size_of_image = 0
    i = 0
    while i < plans.length() {
        let left = plans[i]
        let left_end = stage1_emit_pe_aligned_virtual_end(left.section, left.virtual_size)
        if left_end > size_of_image then {
            size_of_image = left_end
        }
        let mutable j = i + 1
        while j < plans.length() {
            let right = plans[j]
            let right_end = stage1_emit_pe_aligned_virtual_end(right.section, right.virtual_size)
            if left.section.rva < right_end and right.section.rva < left_end then {
                stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_layout_error,
                    "sections `" + left.section.name + "` and `" + right.section.name + "` overlap in virtual memory")
            }
            j += 1
        }
        i += 1
    }
    if size_of_image <= 0 or size_of_image > STAGE1_EMIT_PE_MAX_U32 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_layout_error,
            "SizeOfImage exceeds the 32-bit RVA space")
    }
    if image_base + size_of_image > STAGE1_EMIT_PE_MAX_IMAGE_BASE_END then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_header_error,
            "image base plus image size exceeds the supported user address space")
    }

    // Entry point must fall inside an executable section; find BaseOfCode and
    // aggregate sizes for the optional header.
    let mutable entry_in_executable = false
    let mutable base_of_code = 0
    let mutable have_base_of_code = false
    let mutable size_of_code = 0
    let mutable size_of_initialized_data = 0
    let mutable size_of_uninitialized_data = 0
    i = 0
    while i < plans.length() {
        let plan = plans[i]
        let section = plan.section
        if (section.characteristics & STAGE1_EMIT_PE_SCN_MEM_EXECUTE) != 0 then {
            if entry_rva >= section.rva and entry_rva < section.rva + plan.virtual_size then {
                entry_in_executable = true
            }
        }
        if (section.characteristics & STAGE1_EMIT_PE_SCN_CNT_CODE) != 0 then {
            if not have_base_of_code or section.rva < base_of_code then {
                base_of_code = section.rva
                have_base_of_code = true
            }
            size_of_code += plan.raw_size
        } else if (section.characteristics & STAGE1_EMIT_PE_SCN_CNT_INITIALIZED_DATA) != 0 then {
            size_of_initialized_data += plan.raw_size
        } else if (section.characteristics & STAGE1_EMIT_PE_SCN_CNT_UNINITIALIZED_DATA) != 0 then {
            size_of_uninitialized_data += plan.virtual_size
        }
        i += 1
    }
    if not entry_in_executable then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_header_error,
            "entry RVA does not fall inside an executable section")
    }
    if size_of_code > STAGE1_EMIT_PE_MAX_U32 or size_of_initialized_data > STAGE1_EMIT_PE_MAX_U32 or size_of_uninitialized_data > STAGE1_EMIT_PE_MAX_U32 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_layout_error,
            "aggregate section size exceeds 0xFFFFFFFF")
    }

    let section_count = plans.length()
    let header_end = STAGE1_EMIT_PE_DOS_HEADER_SIZE + 4 + STAGE1_EMIT_PE_COFF_HEADER_SIZE
        + STAGE1_EMIT_PE_OPTIONAL_HEADER_SIZE + section_count * STAGE1_EMIT_PE_SECTION_HEADER_SIZE
    if header_end > STAGE1_EMIT_PE_MAX_U32 then {
        stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_layout_error,
            "section headers exceed 0xFFFFFFFF")
    }
    let size_of_headers = stage1_emit_pe_align_up(header_end, STAGE1_EMIT_PE_FILE_ALIGNMENT)

    // Assign file offsets for raw section data.
    let mutable pointed_plans: [Stage1EmitPeSectionPlan] = []
    let mutable file_cursor = size_of_headers
    i = 0
    while i < plans.length() {
        let plan = plans[i]
        let mutable raw_pointer = 0
        if plan.raw_size > 0 then {
            raw_pointer = file_cursor
            file_cursor += plan.raw_size
            if file_cursor > STAGE1_EMIT_PE_MAX_U32 then {
                stage1_emit_pe_fail(Stage1EmitPeErrorKind.pe_layout_error,
                    "raw section data exceeds the 32-bit file offset range")
            }
        }
        pointed_plans.push(Stage1EmitPeSectionPlan(
            section: plan.section,
            virtual_size: plan.virtual_size,
            raw_size: plan.raw_size,
            raw_pointer: raw_pointer,
            raw_length: plan.raw_length))
        i += 1
    }
    plans = pointed_plans
    let file_size = file_cursor

    // Allocate the whole file zero-filled, then patch headers and copy payloads.
    let out_buffer = stage1_emit_pe_buffer_new(file_size)
    stage1_emit_pe_buffer_append_zeros(out_buffer, file_size)

    // ---- DOS header (64 bytes, e_lfanew at 0x3C points to 0x40)
    stage1_emit_pe_buffer_patch_u8(out_buffer, 0, 0x4D) // 'M'
    stage1_emit_pe_buffer_patch_u8(out_buffer, 1, 0x5A) // 'Z'
    stage1_emit_pe_buffer_patch_u16(out_buffer, 2, 0x0090) // e_cblp
    stage1_emit_pe_buffer_patch_u16(out_buffer, 4, 0x0003) // e_cp
    stage1_emit_pe_buffer_patch_u16(out_buffer, 8, 0x0004) // e_cparhdr (4 paragraphs = 64 bytes)
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x0C, 0xFFFF) // e_maxalloc
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x10, 0x00B8) // e_sp
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x18, 0x0040) // e_lfarlc
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x3C, STAGE1_EMIT_PE_PE_OFFSET)

    // ---- PE signature at 0x40
    stage1_emit_pe_buffer_patch_u8(out_buffer, 0x40, 0x50) // 'P'
    stage1_emit_pe_buffer_patch_u8(out_buffer, 0x41, 0x45) // 'E'
    stage1_emit_pe_buffer_patch_u8(out_buffer, 0x42, 0)
    stage1_emit_pe_buffer_patch_u8(out_buffer, 0x43, 0)

    // ---- COFF file header at 0x44 (20 bytes)
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x44, STAGE1_EMIT_PE_MACHINE_AMD64)
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x46, section_count)
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x48, 0) // TimeDateStamp (deterministic)
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x4C, 0) // PointerToSymbolTable
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x50, 0) // NumberOfSymbols
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x54, STAGE1_EMIT_PE_OPTIONAL_HEADER_SIZE)
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x56, 0x0022) // EXECUTABLE_IMAGE | LARGE_ADDRESS_AWARE

    // ---- PE32+ optional header at 0x58 (240 bytes)
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x58, STAGE1_EMIT_PE_MAGIC_PE32_PLUS)
    stage1_emit_pe_buffer_patch_u8(out_buffer, 0x5A, 1) // MajorLinkerVersion
    stage1_emit_pe_buffer_patch_u8(out_buffer, 0x5B, 0) // MinorLinkerVersion
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x5C, size_of_code)
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x60, size_of_initialized_data)
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x64, size_of_uninitialized_data)
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x68, entry_rva)
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x6C, base_of_code)
    stage1_emit_pe_buffer_patch_u64(out_buffer, 0x70, image_base)
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x78, STAGE1_EMIT_PE_SECTION_ALIGNMENT)
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x7C, STAGE1_EMIT_PE_FILE_ALIGNMENT)
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x80, 6) // MajorOperatingSystemVersion
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x82, 0) // MinorOperatingSystemVersion
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x84, 0) // MajorImageVersion
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x86, 0) // MinorImageVersion
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x88, 6) // MajorSubsystemVersion
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x8A, 0) // MinorSubsystemVersion
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x8C, 0) // Win32VersionValue
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x90, size_of_image)
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x94, size_of_headers)
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0x98, 0) // CheckSum
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x9C, subsystem)
    stage1_emit_pe_buffer_patch_u16(out_buffer, 0x9E, STAGE1_EMIT_PE_DLL_CHARACTERISTICS)
    stage1_emit_pe_buffer_patch_u64(out_buffer, 0xA0, 0x100000) // SizeOfStackReserve
    stage1_emit_pe_buffer_patch_u64(out_buffer, 0xA8, 0x1000)   // SizeOfStackCommit
    stage1_emit_pe_buffer_patch_u64(out_buffer, 0xB0, 0x100000) // SizeOfHeapReserve
    stage1_emit_pe_buffer_patch_u64(out_buffer, 0xB8, 0x1000)   // SizeOfHeapCommit
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0xC0, 0) // LoaderFlags
    stage1_emit_pe_buffer_patch_u32(out_buffer, 0xC4, STAGE1_EMIT_PE_DATA_DIRECTORY_COUNT)

    // Data directories start at absolute 0xC8 (index 0 = exports, 1 = imports,
    // 12 = IAT).  All are zero unless the import table was synthesized.
    let mutable out_import_directory_rva = 0
    let mutable out_import_directory_size = 0
    let mutable out_import_section_rva = 0
    let mutable out_import_iat_rva = 0
    let mutable out_import_iat_size = 0
    if has_imports then {
        out_import_directory_rva = import_plan.rva
        out_import_directory_size = import_plan.descriptors_size
        out_import_section_rva = import_plan.rva
        out_import_iat_rva = import_plan.rva + import_plan.iat_offset
        out_import_iat_size = import_plan.iat_size
        stage1_emit_pe_buffer_patch_u32(out_buffer, 0xC8 + 8, out_import_directory_rva)
        stage1_emit_pe_buffer_patch_u32(out_buffer, 0xC8 + 12, out_import_directory_size)
        stage1_emit_pe_buffer_patch_u32(out_buffer, 0xC8 + 12 * 8, out_import_iat_rva)
        stage1_emit_pe_buffer_patch_u32(out_buffer, 0xC8 + 12 * 8 + 4, out_import_iat_size)
    }

    // ---- section table at 0x148 (40 bytes per entry)
    let mutable header_offset = STAGE1_EMIT_PE_SECTION_TABLE_OFFSET
    i = 0
    while i < plans.length() {
        let plan = plans[i]
        let section = plan.section
        let mutable k = 0
        while k < section.name.length() {
            stage1_emit_pe_buffer_patch_u8(out_buffer, header_offset + k, section.name[k] as integer)
            k += 1
        }
        stage1_emit_pe_buffer_patch_u32(out_buffer, header_offset + 8, plan.virtual_size)
        stage1_emit_pe_buffer_patch_u32(out_buffer, header_offset + 12, section.rva)
        stage1_emit_pe_buffer_patch_u32(out_buffer, header_offset + 16, plan.raw_size)
        stage1_emit_pe_buffer_patch_u32(out_buffer, header_offset + 20, plan.raw_pointer)
        stage1_emit_pe_buffer_patch_u32(out_buffer, header_offset + 24, 0) // PointerToRelocations
        stage1_emit_pe_buffer_patch_u32(out_buffer, header_offset + 28, 0) // PointerToLinenumbers
        stage1_emit_pe_buffer_patch_u16(out_buffer, header_offset + 32, 0) // NumberOfRelocations
        stage1_emit_pe_buffer_patch_u16(out_buffer, header_offset + 34, 0) // NumberOfLinenumbers
        stage1_emit_pe_buffer_patch_u32(out_buffer, header_offset + 36, section.characteristics)
        header_offset += STAGE1_EMIT_PE_SECTION_HEADER_SIZE
        i += 1
    }

    // ---- raw section payloads (padding already zero)
    i = 0
    while i < plans.length() {
        let plan = plans[i]
        if plan.raw_length > 0 then {
            stage1_emit_pe_buffer_patch_bytes(out_buffer, plan.raw_pointer, plan.section.data)
        }
        i += 1
    }

    return Stage1EmitPeOutput(
        image: stage1_emit_pe_buffer_to_bytes(out_buffer),
        image_base: image_base,
        entry_rva: entry_rva,
        subsystem: subsystem,
        number_of_sections: section_count,
        size_of_headers: size_of_headers,
        size_of_image: size_of_image,
        file_size: file_size,
        import_directory_rva: out_import_directory_rva,
        import_directory_size: out_import_directory_size,
        import_section_rva: out_import_section_rva,
        import_iat_rva: out_import_iat_rva,
        import_iat_size: out_import_iat_size)
}

// Builds a complete PE32+ executable image in memory.  Invalid input is
// reported as Result.error with a typed Stage1EmitPeError.
function stage1_emit_pe_build(
    entry_rva: integer,
    sections: [Stage1EmitPeSection],
    subsystem: integer = STAGE1_EMIT_PE_SUBSYSTEM_CONSOLE,
    imports: [Stage1EmitPeImport] = [],
    image_base: integer = STAGE1_EMIT_PE_DEFAULT_IMAGE_BASE,
    import_section_rva: integer = 0
) -> Result<Stage1EmitPeOutput, Stage1EmitPeError> {
    try {
        let output = stage1_emit_pe_build_impl(entry_rva, sections, subsystem, imports, image_base, import_section_rva)
        return Result.ok(value: output)
    } catch e: Stage1EmitPeError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1EmitPeError(kind: Stage1EmitPeErrorKind.pe_header_error, message: "unreachable"))
}
