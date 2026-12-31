// X stage1 self-hosting compiler: relocatable object linker (module
// stage1_native_obj_link)
//
// Pure-X, dependency-free (stdlib `bytes`, `maps` and `strings` only) linker
// that takes one or more relocatable objects produced by stage1_native_obj
// (x86_64 COFF `.obj` or ELF64 ET_REL `.o`) and produces a standalone
// executable image:
//   - Windows PE32+ via stage1_emit_pe (fixed ImageBase 0x140000000, no base
//     relocations, DllCharacteristics 0x8100, console subsystem, synthesized
//     kernel32 import table for generated builtin helper calls);
//   - Linux static ELF64 ET_EXEC via stage1_emit_elf (base 0x400000, 14-byte
//     `_start` stub at the entry point, or a 19-byte stub that calls
//     `__x_native_init` before the entry function when present).
//
// This module is additive and is NOT wired into the stage1 CLI, driver,
// native runtime or stage1_native_obj; it is a standalone building block for
// object-based native workflows.
//
// Object format subset accepted (the exact subset emitted by
// stage1_native_obj.x, plus harmless extras):
//   COFF x86_64:
//     - Machine 0x8664, no optional header, sections named `.text`, `.rdata`/
//       `.rodata` and `.data` (at most one of each per object; other sections
//       such as `.bss` are rejected with `unsupported_section`).
//     - Symbol table (18-byte entries, auxiliary records skipped) and string
//       table for long section/symbol names.  External (class 2) symbols are
//       global; static/label/section (classes 3/6/104) symbols are
//       object-local.  Undefined externals are section 0; absolute symbols
//       (section -1) are accepted.  Compiler-generated local symbols
//       `.L.str.<N>` and `.L.global.<N>` are local and may repeat across
//       objects without conflict.
//     - Relocations in `.text`, `.rdata` or `.data`: IMAGE_REL_AMD64_REL32
//       (0x0004, 4-byte field, formula S + A - (P + 4)), IMAGE_REL_AMD64_ADDR64
//       (0x0001, 8-byte field, formula S + A, where S/P are full virtual
//       addresses including the image base), and IMAGE_REL_AMD64_ABSOLUTE
//       (0x0000, no-op).  A is the implicit little-endian value already in the
//       field (0 in stage1_native_obj output).  Any other relocation type is
//       rejected with `unsupported_relocation`.
//     - Undefined external symbols named `.L.imp.<Function>` (GetStdHandle,
//       WriteFile, ExitProcess, VirtualAlloc) are compiler-generated PE import
//       calls from stage1_native_obj builtin/heap-allocator helpers.  They are
//       recognized by name, skipped by ordinary symbol resolution, and patched
//       against the synthesized kernel32 import address table.  Any other
//       `.L.imp.*` symbol is rejected with `unsupported_symbol`.
//   ELF64 x86_64 ET_REL:
//     - ELFCLASS64, ELFDATA2LSB, ET_REL, EM_X86_64, 64-byte section headers.
//       Allocatable sections `.text` (PROGBITS, EXECINSTR), `.rodata`/`.rdata`
//       (PROGBITS, read-only) and `.data` (PROGBITS, ALLOC|WRITE, non-exec);
//       one of each per object.  `.bss`/NOBITS and any other allocatable
//       section are rejected with `unsupported_section`; non-allocatable
//       metadata (notes, debug) is ignored.  `.symtab`, `.strtab` and
//       `.rela.<section>` (SHT_RELA, 24-byte entries) are parsed; `.rela` may
//       target `.text`, `.rodata` or `.data`.
//     - Symbols: LOCAL and GLOBAL bindings (WEAK is rejected with
//       `unsupported_symbol`), STT_FUNC/STT_OBJECT/STT_NOTYPE/STT_SECTION,
//       SHN_UNDEF, SHN_ABS and section-relative definitions.  Section symbols
//       and local string/global symbols resolve inside their own object only.
//     - Relocations: R_X86_64_64 (1, S + A), R_X86_64_PC32 (2, S + A - P),
//       R_X86_64_PLT32 (4, S + A - P).  A is the explicit signed r_addend
//       (-4 for calls in stage1_native_obj output).  Other types (including
//       GOTPCREL, 32S, PC64) are rejected with `unsupported_relocation`.
//       Generated `.L.imp.*` symbols are rejected for ELF targets (Linux
//       builtins use inline syscalls and emit no imports).
//
// Linking model:
//   - Objects are parsed in input order.  Object-local symbols (COFF
//     static/label/section, ELF LOCAL) are never merged across objects;
//     relocations reference symbols by table index, so identical local names
//     such as `.L.str.0` in several objects are fine.
//   - Defined GLOBAL symbols are merged by exact name.  A second definition of
//     the same name is a typed `duplicate_symbol` error (this includes a
//     second object defining `__x_native_init` from init_body).  Global
//     undefined symbols must resolve to a defined global symbol in another (or
//     the same) object; otherwise linking fails with `undefined_symbol`.
//     Accepted generated `.L.imp.<Function>` undefined symbols are collected
//     into the PE import table; there is no general import library or dynamic
//     import synthesis (other external symbols must be provided as objects).
//   - The entry symbol (default `main`, or an explicit name) must be a
//     defined global symbol in `.text`.  When a defined global
//     `__x_native_init` exists (from init_body), the linker prepends/appends a
//     19-byte stub that calls it once before the entry function; the entry
//     symbol `__x_native_init` itself is rejected with `invalid_entry`.
//   - `.text` contributions are concatenated in object order, each aligned to
//     16 bytes; `.rdata`/`.rodata` contributions are concatenated in object
//     order, each aligned to 8 bytes; `.data` contributions are concatenated
//     in object order, each aligned to 8 bytes.  Layout depends only on input
//     order and sizes, so output is deterministic.
//   - Relocations are applied after final layout using final virtual
//     addresses (PE: ImageBase + RVA; ELF: base + section file offset, with
//     the stub shift for `.text`).  PC32/REL32 results must fit a signed
//     32-bit field and absolute results must be non-negative; otherwise
//     linking fails with `relocation_overflow`.  All relocation types are
//     checked for field bounds at parse time.  PE import-call fields are
//     patched to the synthesized import address table slot after the import
//     table RVA is known.
//
// Output images:
//   - PE32+: sections `.text` at RVA 0x1000, `.rdata` when read-only data is
//     present, `.data` (writable) when any object has globals, and a
//     synthesized `.idata` when generated PE import symbols are present, each
//     at the next 0x1000-aligned RVA.  Without init_body, the entry RVA is
//     `.text` RVA + the entry symbol's offset (no stub; `main` returns
//     directly to the loader, matching stage1_native_link's no-init path).
//     With `__x_native_init`, the `.text` payload ends with a 19-byte Win64
//     stub (sub rsp,40; call init; call entry; add rsp,40; ret) and the entry
//     RVA points at that stub.  Built by stage1_emit_pe.build with image base
//     0x140000000, console subsystem, DllCharacteristics 0x8100 (no ASLR
//     flags, so absolute ADDR64 data references stay valid) and the
//     kernel32 imports collected from `.L.imp.*` symbols.
//   - ELF64 static ET_EXEC: without init_body, `.text` is prefixed with the
//     14-byte `_start` stub
//       call rel32 main ; mov edi,eax ; mov eax,60 ; syscall
//     where rel32 = 14 + entry_offset - 5.  With `__x_native_init`, a 19-byte
//     `_start` stub calls `__x_native_init`, then the entry function, then
//     exits via exit_group(231) with the entry's return value in edi.  `.rodata`
//     (when present) follows in a separate read-only PT_LOAD segment and
//     `.data` (when present) follows in a writable PT_LOAD segment; each is
//     page-aligned.  Entry is the stub start (`.text` virtual address).  Built
//     by stage1_emit_elf with base 0x400000.
//
// Public API (call with the module-qualified prefix
// `stage1_native_obj_link.`):
//   link_coff_objects(objects, entry_name = "main")
//       -> Result<Stage1NativeObjLinkOutput, Stage1NativeObjLinkError>
//   link_elf_objects(objects, entry_name = "main")
//       -> Result<Stage1NativeObjLinkOutput, Stage1NativeObjLinkError>
//   link_objects(objects, target, entry_name = "main")
//       -> Result<Stage1NativeObjLinkOutput, Stage1NativeObjLinkError>
//   error_tag(err) -> string      (stable short category)
//   error_text(err) -> string     (diagnostic message)
//
// Output record fields:
//   nolo_entry: entry RVA (PE) or virtual address (ELF).
//   nolo_text_address / nolo_rodata_address: section RVA (PE) or virtual
//     address (ELF).  The merged `.data` RVA/VA and file offset are not
//     exposed in this record (the record shape is kept stable); inspect the
//     emitted image section headers to recover them.
//   nolo_text_file_offset / nolo_rodata_file_offset: file offsets of the
//     section payloads in the emitted image.
//   nolo_text_size: final `.text` payload size including any entry stub.
//   nolo_symbols: defined global symbols in resolution order with their final
//     address using the same RVA (PE) / virtual address (ELF) convention,
//     size (ELF st_size; 0 for COFF), section name ("text"/"rodata"/"data"/
//     "abs") and function flag.
//   nolo_stub_size: 0 for PE (even when the init stub is appended; PE entry
//     points directly at the stub), 14 for ELF without init_body, 19 for ELF
//     with `__x_native_init`.
//
// Error model: all failures are reported as Result.error with a typed
// Stage1NativeObjLinkError.  Error tags: "no_objects", "parse",
// "unsupported_section", "unsupported_symbol", "unsupported_relocation",
// "duplicate_symbol", "undefined_symbol", "missing_entry", "invalid_entry",
// "relocation_overflow", "pe", "elf", "internal".
//
// Honest scope / limitations:
//   - No archives/static libraries, COMDAT, weak/common symbols, TLS, dynamic
//     imports (beyond the generated kernel32 GetStdHandle/WriteFile/
//     ExitProcess/VirtualAlloc calls), symbol versioning, PIE, base
//     relocations, unwind data (`.pdata`/`.xdata`), debug info, or linker
//     scripts.
//   - One `.text`, at most one `.rdata`/`.rodata` and at most one `.data`
//     section per object; no `.bss`/NOBITS or other allocatable sections.
//   - Globals are ordinary zero-initialized bytes in `.data` merged across
//     objects; there is no common-symbol coalescing, and `.L.global.<N>`
//     symbols are object-local (identical names in different objects resolve
//     independently).
//   - At most one object per link may define `__x_native_init` (init_body);
//     a second definition is a duplicate_symbol error.
//   - PE `.L.imp.*` import calls are limited to the four kernel32 functions
//     named above and only work for COFF objects; ELF objects using them are
//     rejected with unsupported_symbol.
//   - ELF objects must be non-PIE-compatible in the sense that string/global
//     address loads are absolute R_X86_64_64 text relocations (matching
//     stage1_native_obj's requested relocation model).
//   - Generated code has no general external calls at runtime; unresolved
//     non-import external symbols are typed errors rather than imports.
//   - Returns in-memory bytes only; callers write files.

module stage1_native_obj_link

import bytes
import maps
import stage1_emit_elf
import stage1_emit_pe
import strings

// ---------------------------------------------------------------- constants

// Internal section kinds stored in parsed objects.
constant STAGE1_NATIVE_OBJ_LINK_SEC_INVALID = -1
constant STAGE1_NATIVE_OBJ_LINK_SEC_UNDEF = 0
constant STAGE1_NATIVE_OBJ_LINK_SEC_TEXT = 1
constant STAGE1_NATIVE_OBJ_LINK_SEC_RODATA = 2
constant STAGE1_NATIVE_OBJ_LINK_SEC_ABS = 3
constant STAGE1_NATIVE_OBJ_LINK_SEC_OTHER = 4
constant STAGE1_NATIVE_OBJ_LINK_SEC_DATA = 5
// Undefined COFF symbols carrying this prefix are generated PE import calls
// (call qword ptr [rip + disp32]) for the named kernel32 functions.
constant STAGE1_NATIVE_OBJ_LINK_IMPORT_PREFIX = ".L.imp."
constant STAGE1_NATIVE_OBJ_LINK_INIT_SYMBOL = "__x_native_init"
constant STAGE1_NATIVE_OBJ_LINK_PE_INIT_STUB_SIZE = 19

// ELF section header kinds tracked while parsing.
constant STAGE1_NATIVE_OBJ_LINK_ESEC_IGNORED = 0
constant STAGE1_NATIVE_OBJ_LINK_ESEC_SYMTAB = 5
constant STAGE1_NATIVE_OBJ_LINK_ESEC_RELA = 6
constant STAGE1_NATIVE_OBJ_LINK_ESEC_STRTAB = 7

// COFF geometry / constants.
constant STAGE1_NATIVE_OBJ_LINK_COFF_HEADER_SIZE = 20
constant STAGE1_NATIVE_OBJ_LINK_COFF_SECTION_HEADER_SIZE = 40
constant STAGE1_NATIVE_OBJ_LINK_COFF_SYMBOL_SIZE = 18
constant STAGE1_NATIVE_OBJ_LINK_COFF_RELOC_SIZE = 10
constant STAGE1_NATIVE_OBJ_LINK_COFF_MACHINE_AMD64 = 0x8664
constant STAGE1_NATIVE_OBJ_LINK_COFF_SCN_CNT_UNINITIALIZED_DATA = 0x00000080
constant STAGE1_NATIVE_OBJ_LINK_COFF_REL_ABSOLUTE = 0x0000
constant STAGE1_NATIVE_OBJ_LINK_COFF_REL_ADDR64 = 0x0001
constant STAGE1_NATIVE_OBJ_LINK_COFF_REL_REL32 = 0x0004
constant STAGE1_NATIVE_OBJ_LINK_COFF_CLASS_EXTERNAL = 2
constant STAGE1_NATIVE_OBJ_LINK_COFF_CLASS_STATIC = 3
constant STAGE1_NATIVE_OBJ_LINK_COFF_CLASS_LABEL = 6
constant STAGE1_NATIVE_OBJ_LINK_COFF_CLASS_SECTION = 104

// ELF geometry / constants.
constant STAGE1_NATIVE_OBJ_LINK_ELF_HEADER_SIZE = 64
constant STAGE1_NATIVE_OBJ_LINK_ELF_SECTION_HEADER_SIZE = 64
constant STAGE1_NATIVE_OBJ_LINK_ELF_SYMBOL_SIZE = 24
constant STAGE1_NATIVE_OBJ_LINK_ELF_RELA_SIZE = 24
constant STAGE1_NATIVE_OBJ_LINK_ELF_TYPE_REL = 1
constant STAGE1_NATIVE_OBJ_LINK_ELF_MACHINE_X86_64 = 62
constant STAGE1_NATIVE_OBJ_LINK_ELF_SHT_PROGBITS = 1
constant STAGE1_NATIVE_OBJ_LINK_ELF_SHT_SYMTAB = 2
constant STAGE1_NATIVE_OBJ_LINK_ELF_SHT_STRTAB = 3
constant STAGE1_NATIVE_OBJ_LINK_ELF_SHT_RELA = 4
constant STAGE1_NATIVE_OBJ_LINK_ELF_SHT_NOBITS = 8
constant STAGE1_NATIVE_OBJ_LINK_ELF_SHF_WRITE = 1
constant STAGE1_NATIVE_OBJ_LINK_ELF_SHF_ALLOC = 2
constant STAGE1_NATIVE_OBJ_LINK_ELF_SHF_EXECINSTR = 4
constant STAGE1_NATIVE_OBJ_LINK_ELF_SHN_ABS = 0xFFF1
constant STAGE1_NATIVE_OBJ_LINK_ELF_STB_LOCAL = 0
constant STAGE1_NATIVE_OBJ_LINK_ELF_STB_GLOBAL = 1
constant STAGE1_NATIVE_OBJ_LINK_ELF_STT_FUNC = 2
constant STAGE1_NATIVE_OBJ_LINK_ELF_R_64 = 1
constant STAGE1_NATIVE_OBJ_LINK_ELF_R_PC32 = 2
constant STAGE1_NATIVE_OBJ_LINK_ELF_R_PLT32 = 4

// Output image layout constants.
constant STAGE1_NATIVE_OBJ_LINK_PE_IMAGE_BASE = 0x140000000
constant STAGE1_NATIVE_OBJ_LINK_PE_TEXT_RVA = 0x1000
constant STAGE1_NATIVE_OBJ_LINK_PE_SECTION_ALIGNMENT = 0x1000
constant STAGE1_NATIVE_OBJ_LINK_PE_FILE_ALIGNMENT = 0x200
constant STAGE1_NATIVE_OBJ_LINK_PE_SECTION_TABLE_OFFSET = 0x148
constant STAGE1_NATIVE_OBJ_LINK_ELF_BASE = 0x400000
constant STAGE1_NATIVE_OBJ_LINK_ELF_STUB_SIZE = 14
constant STAGE1_NATIVE_OBJ_LINK_ELF_INIT_STUB_SIZE = 19

// ---------------------------------------------------------------- public types

choice Stage1NativeObjLinkTarget {
    lolt_coff,
    lolt_elf,
}

choice Stage1NativeObjLinkError {
    lole_no_objects,
    lole_parse(object: integer, message: string),
    lole_unsupported_section(object: integer, section: string, message: string),
    lole_unsupported_symbol(object: integer, name: string, message: string),
    lole_unsupported_relocation(object: integer, reloc_type: integer, message: string),
    lole_duplicate_symbol(name: string, first_object: integer, second_object: integer),
    lole_undefined_symbol(name: string),
    lole_missing_entry(name: string),
    lole_invalid_entry(name: string),
    lole_relocation_overflow(object: integer, symbol: string, reloc_type: integer, offset: integer),
    lole_pe(message: string),
    lole_elf(message: string),
    lole_internal(message: string),
}

record Stage1NativeObjLinkSymbol {
    nols_name: string,
    nols_address: integer,
    nols_size: integer,
    nols_section: string,
    nols_is_function: boolean,
}

record Stage1NativeObjLinkOutput {
    nolo_image: Bytes,
    nolo_target: Stage1NativeObjLinkTarget,
    nolo_image_base: integer,
    nolo_entry: integer,
    nolo_text_address: integer,
    nolo_text_file_offset: integer,
    nolo_text_size: integer,
    nolo_has_rodata: boolean,
    nolo_rodata_address: integer,
    nolo_rodata_file_offset: integer,
    nolo_rodata_size: integer,
    nolo_symbols: [Stage1NativeObjLinkSymbol],
    nolo_relocation_count: integer,
    nolo_object_count: integer,
    nolo_stub_size: integer,
}

// ---------------------------------------------------------------- internal types

record Stage1NativeObjLinkReloc {
    lr_section_kind: integer,
    lr_offset: integer,
    lr_sym_index: integer,
    lr_type: integer,
    lr_addend: integer,
    lr_has_addend: boolean,
}

record Stage1NativeObjLinkObjSym {
    los_name: string,
    los_kind: integer,
    los_value: integer,
    los_size: integer,
    los_global: boolean,
    los_function: boolean,
}

record Stage1NativeObjLinkObject {
    lo_index: integer,
    lo_text: Bytes,
    lo_has_text: boolean,
    lo_rodata: Bytes,
    lo_has_rodata: boolean,
    lo_data: Bytes,
    lo_has_data: boolean,
    lo_symbols: [Stage1NativeObjLinkObjSym],
    lo_relocs: [Stage1NativeObjLinkReloc],
}

record Stage1NativeObjLinkGlobal {
    lg_name: string,
    lg_obj: integer,
    lg_kind: integer,
    lg_offset: integer,
    lg_size: integer,
    lg_function: boolean,
}

record Stage1NativeObjLinkGlobals {
    lg_list: [Stage1NativeObjLinkGlobal],
    lg_map: {string: integer},
}

record Stage1NativeObjLinkLayout {
    ll_text_offsets: [integer],
    ll_rodata_offsets: [integer],
    ll_data_offsets: [integer],
    ll_text_size: integer,
    ll_rodata_size: integer,
    ll_data_size: integer,
}

record Stage1NativeObjLinkResolved {
    lrs_kind: integer,
    lrs_obj: integer,
    lrs_offset: integer,
    lrs_name: string,
}

record Stage1NativeObjLinkElfSection {
    les_name: string,
    les_type: integer,
    les_flags: integer,
    les_offset: integer,
    les_size: integer,
    les_link: integer,
    les_info: integer,
    les_entsize: integer,
    les_kind: integer,
}

// ---------------------------------------------------------------- errors

function stage1_native_obj_link_error_tag(err: Stage1NativeObjLinkError) -> string {
    when err is {
        Stage1NativeObjLinkError.lole_no_objects => { return "no_objects" }
        Stage1NativeObjLinkError.lole_parse(object: _, message: _) => { return "parse" }
        Stage1NativeObjLinkError.lole_unsupported_section(object: _, section: _, message: _) => { return "unsupported_section" }
        Stage1NativeObjLinkError.lole_unsupported_symbol(object: _, name: _, message: _) => { return "unsupported_symbol" }
        Stage1NativeObjLinkError.lole_unsupported_relocation(object: _, reloc_type: _, message: _) => { return "unsupported_relocation" }
        Stage1NativeObjLinkError.lole_duplicate_symbol(name: _, first_object: _, second_object: _) => { return "duplicate_symbol" }
        Stage1NativeObjLinkError.lole_undefined_symbol(name: _) => { return "undefined_symbol" }
        Stage1NativeObjLinkError.lole_missing_entry(name: _) => { return "missing_entry" }
        Stage1NativeObjLinkError.lole_invalid_entry(name: _) => { return "invalid_entry" }
        Stage1NativeObjLinkError.lole_relocation_overflow(object: _, symbol: _, reloc_type: _, offset: _) => { return "relocation_overflow" }
        Stage1NativeObjLinkError.lole_pe(message: _) => { return "pe" }
        Stage1NativeObjLinkError.lole_elf(message: _) => { return "elf" }
        Stage1NativeObjLinkError.lole_internal(message: _) => { return "internal" }
    }
    return "unknown"
}

function stage1_native_obj_link_error_text(err: Stage1NativeObjLinkError) -> string {
    when err is {
        Stage1NativeObjLinkError.lole_no_objects => {
            return "no input objects"
        }
        Stage1NativeObjLinkError.lole_parse(object: obj, message: message) => {
            return "object " + string(obj) + ": " + message
        }
        Stage1NativeObjLinkError.lole_unsupported_section(object: obj, section: name, message: message) => {
            return "object " + string(obj) + ": unsupported section `" + name + "`: " + message
        }
        Stage1NativeObjLinkError.lole_unsupported_symbol(object: obj, name: name, message: message) => {
            return "object " + string(obj) + ": unsupported symbol `" + name + "`: " + message
        }
        Stage1NativeObjLinkError.lole_unsupported_relocation(object: obj, reloc_type: rtype, message: message) => {
            return "object " + string(obj) + ": unsupported relocation type " + string(rtype) + ": " + message
        }
        Stage1NativeObjLinkError.lole_duplicate_symbol(name: name, first_object: first, second_object: second) => {
            return "duplicate definition of symbol `" + name + "` (objects " + string(first) + " and " + string(second) + ")"
        }
        Stage1NativeObjLinkError.lole_undefined_symbol(name: name) => {
            return "undefined symbol `" + name + "` (external symbols must be provided by an input object; dynamic imports are not supported)"
        }
        Stage1NativeObjLinkError.lole_missing_entry(name: name) => {
            return "entry symbol `" + name + "` is not defined"
        }
        Stage1NativeObjLinkError.lole_invalid_entry(name: name) => {
            return "entry symbol `" + name + "` is not a code symbol in .text"
        }
        Stage1NativeObjLinkError.lole_relocation_overflow(object: obj, symbol: name, reloc_type: rtype, offset: off) => {
            return "object " + string(obj) + ": relocation type " + string(rtype) + " against `" + name
                + "` at offset " + string(off) + " overflows its field"
        }
        Stage1NativeObjLinkError.lole_pe(message: message) => {
            return "PE image: " + message
        }
        Stage1NativeObjLinkError.lole_elf(message: message) => {
            return "ELF image: " + message
        }
        Stage1NativeObjLinkError.lole_internal(message: message) => {
            return "internal linker error: " + message
        }
    }
    return "unknown native object link error"
}

// ---------------------------------------------------------------- byte helpers

function stage1_native_obj_link_align_up(value: integer, alignment: integer) -> integer {
    return ((value + alignment - 1) / alignment) * alignment
}

function stage1_native_obj_link_require(data: Bytes, offset: integer, count: integer, obj_index: integer, what: string) {
    let size = bytes.length(data)
    if offset < 0 or count < 0 or offset > size or count > size - offset then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "truncated " + what + " at offset " + string(offset))
    }
    return
}

function stage1_native_obj_link_byte(data: Bytes, offset: integer) -> integer {
    when bytes.get(data, offset) is {
        Option.some(value: b) => { return b }
        Option.none => { return 0 }
    }
    return 0
}

function stage1_native_obj_link_u16(data: Bytes, offset: integer) -> integer {
    let lo = stage1_native_obj_link_byte(data, offset)
    let hi = stage1_native_obj_link_byte(data, offset + 1)
    return lo | (hi << 8)
}

function stage1_native_obj_link_u32(data: Bytes, offset: integer) -> integer {
    let b0 = stage1_native_obj_link_byte(data, offset)
    let b1 = stage1_native_obj_link_byte(data, offset + 1)
    let b2 = stage1_native_obj_link_byte(data, offset + 2)
    let b3 = stage1_native_obj_link_byte(data, offset + 3)
    return b0 | (b1 << 8) | (b2 << 16) | (b3 << 24)
}

// Reads a little-endian 64-bit word as a signed 64-bit two's-complement value.
function stage1_native_obj_link_u64(data: Bytes, offset: integer) -> integer {
    let lo = stage1_native_obj_link_u32(data, offset)
    let hi = stage1_native_obj_link_u32(data, offset + 4)
    return lo | (hi << 32)
}

function stage1_native_obj_link_read_i32(data: Bytes, offset: integer) -> integer {
    let raw = stage1_native_obj_link_u32(data, offset)
    if raw >= 2147483648 then {
        return raw - 4294967296
    }
    return raw
}

function stage1_native_obj_link_append_u32(mutable out: Bytes, value: integer) {
    bytes.append(out, value & 255)
    bytes.append(out, (value >> 8) & 255)
    bytes.append(out, (value >> 16) & 255)
    bytes.append(out, (value >> 24) & 255)
    return
}

function stage1_native_obj_link_write_u32(data: Bytes, offset: integer, value: integer) {
    bytes.set(data, offset, value & 255)
    bytes.set(data, offset + 1, (value >> 8) & 255)
    bytes.set(data, offset + 2, (value >> 16) & 255)
    bytes.set(data, offset + 3, (value >> 24) & 255)
    return
}

function stage1_native_obj_link_write_u64(data: Bytes, offset: integer, value: integer) {
    let mutable i = 0
    while i < 8 {
        bytes.set(data, offset + i, (value >> (i * 8)) & 255)
        i += 1
    }
    return
}

function stage1_native_obj_link_read_fixed_name(data: Bytes, offset: integer, count: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    let mutable done = false
    while i < count and not done {
        let b = stage1_native_obj_link_byte(data, offset + i)
        if b == 0 then {
            done = true
        } else {
            out.append_char(b as character)
            i += 1
        }
    }
    return out.to_string()
}

function stage1_native_obj_link_read_cstring(data: Bytes, start: integer, limit: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = start
    let mutable done = false
    while i < limit and not done {
        let b = stage1_native_obj_link_byte(data, i)
        if b == 0 then {
            done = true
        } else {
            out.append_char(b as character)
            i += 1
        }
    }
    return out.to_string()
}

function stage1_native_obj_link_parse_decimal(text: string, start: integer) -> integer {
    if start >= text.length() then {
        return -1
    }
    let mutable value = 0
    let mutable i = start
    let mutable ok = true
    while i < text.length() and ok {
        let ch = text[i] as integer
        if ch < 48 or ch > 57 then {
            ok = false
        } else {
            value = value * 10 + (ch - 48)
            i += 1
        }
    }
    if not ok then {
        return -1
    }
    return value
}

// ---------------------------------------------------------------- COFF parser

function stage1_native_obj_link_coff_reloc_width(obj_index: integer, r_type: integer, r_offset: integer, section_size: integer, section_name: string) -> integer {
    let mutable width = -1
    if r_type == STAGE1_NATIVE_OBJ_LINK_COFF_REL_ABSOLUTE then {
        width = 0
    } else if r_type == STAGE1_NATIVE_OBJ_LINK_COFF_REL_ADDR64 then {
        width = 8
    } else if r_type == STAGE1_NATIVE_OBJ_LINK_COFF_REL_REL32 then {
        width = 4
    } else {
        throw Stage1NativeObjLinkError.lole_unsupported_relocation(
            object: obj_index,
            reloc_type: r_type,
            message: "relocation at offset " + string(r_offset) + " in section `" + section_name
                + "` (supported: ABSOLUTE, ADDR64, REL32)")
    }
    if r_offset < 0 or r_offset + width > section_size then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "relocation at offset " + string(r_offset) + " in section `" + section_name
                + "` exceeds section size " + string(section_size))
    }
    return width
}

function stage1_native_obj_link_parse_coff(data: Bytes, obj_index: integer) -> Stage1NativeObjLinkObject {
    let size = bytes.length(data)
    if size < STAGE1_NATIVE_OBJ_LINK_COFF_HEADER_SIZE then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "COFF header truncated (" + string(size) + " bytes)")
    }
    let machine = stage1_native_obj_link_u16(data, 0)
    if machine != STAGE1_NATIVE_OBJ_LINK_COFF_MACHINE_AMD64 then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "COFF machine " + string(machine) + " is not AMD64 (0x8664)")
    }
    let section_count = stage1_native_obj_link_u16(data, 2)
    let symtab_ptr = stage1_native_obj_link_u32(data, 8)
    let symbol_count = stage1_native_obj_link_u32(data, 12)
    let optional_size = stage1_native_obj_link_u16(data, 16)
    if optional_size != 0 then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "COFF optional header (size " + string(optional_size) + ") is not supported")
    }
    if section_count == 0 then {
        throw Stage1NativeObjLinkError.lole_parse(object: obj_index, message: "COFF object has no sections")
    }
    stage1_native_obj_link_require(
        data, STAGE1_NATIVE_OBJ_LINK_COFF_HEADER_SIZE,
        section_count * STAGE1_NATIVE_OBJ_LINK_COFF_SECTION_HEADER_SIZE,
        obj_index, "COFF section table")

    if symtab_ptr == 0 then {
        throw Stage1NativeObjLinkError.lole_parse(object: obj_index, message: "COFF object has no symbol table pointer")
    }
    let symtab_start = symtab_ptr
    let symtab_bytes = symbol_count * STAGE1_NATIVE_OBJ_LINK_COFF_SYMBOL_SIZE
    stage1_native_obj_link_require(data, symtab_start, symtab_bytes, obj_index, "COFF symbol table")
    let strtab_start = symtab_start + symtab_bytes
    stage1_native_obj_link_require(data, strtab_start, 4, obj_index, "COFF string table header")
    let strtab_size = stage1_native_obj_link_u32(data, strtab_start)
    if strtab_size < 4 then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "COFF string table size " + string(strtab_size) + " is invalid")
    }
    stage1_native_obj_link_require(data, strtab_start, strtab_size, obj_index, "COFF string table")

    let mutable section_names: [string] = []
    let mutable section_kinds: [integer] = []
    let mutable section_sizes: [integer] = []
    let mutable text_data = bytes.new(0)
    let mutable has_text = false
    let mutable rodata_data = bytes.new(0)
    let mutable has_rodata = false
    let mutable data_data = bytes.new(0)
    let mutable has_data = false
    let mutable relocs: [Stage1NativeObjLinkReloc] = []

    let mutable si = 0
    while si < section_count {
        let header_off = STAGE1_NATIVE_OBJ_LINK_COFF_HEADER_SIZE + si * STAGE1_NATIVE_OBJ_LINK_COFF_SECTION_HEADER_SIZE
        let short_name = stage1_native_obj_link_read_fixed_name(data, header_off, 8)
        let mutable section_name = short_name
        if short_name.length() > 0 and (short_name[0] as integer) == 47 then {
            let offset = stage1_native_obj_link_parse_decimal(short_name, 1)
            if offset < 4 or offset >= strtab_size then {
                throw Stage1NativeObjLinkError.lole_parse(
                    object: obj_index,
                    message: "COFF section " + string(si + 1) + " long name offset " + string(offset)
                        + " is outside the string table")
            }
            section_name = stage1_native_obj_link_read_cstring(data, strtab_start + offset, strtab_start + strtab_size)
        }
        let raw_size = stage1_native_obj_link_u32(data, header_off + 16)
        let raw_ptr = stage1_native_obj_link_u32(data, header_off + 20)
        let reloc_ptr = stage1_native_obj_link_u32(data, header_off + 24)
        let reloc_count = stage1_native_obj_link_u16(data, header_off + 32)
        let characteristics = stage1_native_obj_link_u32(data, header_off + 36)

        let mutable kind = STAGE1_NATIVE_OBJ_LINK_SEC_OTHER
        if section_name == ".text" then {
            kind = STAGE1_NATIVE_OBJ_LINK_SEC_TEXT
        } else if section_name == ".rdata" or section_name == ".rodata" then {
            kind = STAGE1_NATIVE_OBJ_LINK_SEC_RODATA
        } else if section_name == ".data" then {
            kind = STAGE1_NATIVE_OBJ_LINK_SEC_DATA
        }
        if kind == STAGE1_NATIVE_OBJ_LINK_SEC_OTHER then {
            throw Stage1NativeObjLinkError.lole_unsupported_section(
                object: obj_index,
                section: section_name,
                message: "only `.text`, `.rdata`/`.rodata` and `.data` sections are supported")
        }
        if (characteristics & STAGE1_NATIVE_OBJ_LINK_COFF_SCN_CNT_UNINITIALIZED_DATA) != 0 then {
            throw Stage1NativeObjLinkError.lole_unsupported_section(
                object: obj_index,
                section: section_name,
                message: "uninitialized/BSS sections are not supported")
        }
        if raw_size <= 0 then {
            throw Stage1NativeObjLinkError.lole_parse(
                object: obj_index,
                message: "COFF section `" + section_name + "` is empty")
        }
        if raw_ptr == 0 then {
            throw Stage1NativeObjLinkError.lole_parse(
                object: obj_index,
                message: "COFF section `" + section_name + "` has no raw data pointer")
        }
        stage1_native_obj_link_require(data, raw_ptr, raw_size, obj_index, "section `" + section_name + "` data")
        let section_data = bytes.slice(data, raw_ptr, raw_ptr + raw_size)
        if kind == STAGE1_NATIVE_OBJ_LINK_SEC_TEXT then {
            if has_text then {
                throw Stage1NativeObjLinkError.lole_unsupported_section(
                    object: obj_index,
                    section: section_name,
                    message: "multiple `.text` sections per object are not supported")
            }
            has_text = true
            text_data = section_data
        } else if kind == STAGE1_NATIVE_OBJ_LINK_SEC_RODATA then {
            if has_rodata then {
                throw Stage1NativeObjLinkError.lole_unsupported_section(
                    object: obj_index,
                    section: section_name,
                    message: "multiple `.rdata`/`.rodata` sections per object are not supported")
            }
            has_rodata = true
            rodata_data = section_data
        } else {
            if has_data then {
                throw Stage1NativeObjLinkError.lole_unsupported_section(
                    object: obj_index,
                    section: section_name,
                    message: "multiple `.data` sections per object are not supported")
            }
            has_data = true
            data_data = section_data
        }
        section_names.push(section_name)
        section_kinds.push(kind)
        section_sizes.push(raw_size)

        if reloc_count > 0 then {
            if reloc_ptr == 0 then {
                throw Stage1NativeObjLinkError.lole_parse(
                    object: obj_index,
                    message: "COFF section `" + section_name + "` has relocations but no relocation table pointer")
            }
            stage1_native_obj_link_require(
                data, reloc_ptr, reloc_count * STAGE1_NATIVE_OBJ_LINK_COFF_RELOC_SIZE,
                obj_index, "section `" + section_name + "` relocation table")
            let mutable ri = 0
            while ri < reloc_count {
                let ro = reloc_ptr + ri * STAGE1_NATIVE_OBJ_LINK_COFF_RELOC_SIZE
                let r_offset = stage1_native_obj_link_u32(data, ro)
                let r_sym = stage1_native_obj_link_u32(data, ro + 4)
                let r_type = stage1_native_obj_link_u16(data, ro + 8)
                stage1_native_obj_link_coff_reloc_width(
                    obj_index, r_type, r_offset, raw_size, section_name)
                relocs.push(Stage1NativeObjLinkReloc(
                    lr_section_kind: kind,
                    lr_offset: r_offset,
                    lr_sym_index: r_sym,
                    lr_type: r_type,
                    lr_addend: 0,
                    lr_has_addend: false))
                ri += 1
            }
        }
        si += 1
    }

    let mutable symbols: [Stage1NativeObjLinkObjSym] = []
    let mutable index = 0
    while index < symbol_count {
        let entry_off = symtab_start + index * STAGE1_NATIVE_OBJ_LINK_COFF_SYMBOL_SIZE
        stage1_native_obj_link_require(
            data, entry_off, STAGE1_NATIVE_OBJ_LINK_COFF_SYMBOL_SIZE,
            obj_index, "COFF symbol " + string(index))
        let mutable sym_name = stage1_native_obj_link_read_fixed_name(data, entry_off, 8)
        if stage1_native_obj_link_u32(data, entry_off) == 0 then {
            let name_offset = stage1_native_obj_link_u32(data, entry_off + 4)
            if name_offset < 4 or name_offset >= strtab_size then {
                throw Stage1NativeObjLinkError.lole_parse(
                    object: obj_index,
                    message: "COFF symbol " + string(index) + " name offset " + string(name_offset)
                        + " is outside the string table")
            }
            sym_name = stage1_native_obj_link_read_cstring(data, strtab_start + name_offset, strtab_start + strtab_size)
        }
        let value = stage1_native_obj_link_u32(data, entry_off + 8)
        let raw_section = stage1_native_obj_link_u16(data, entry_off + 12)
        let mutable section_number = raw_section
        if raw_section >= 32768 then {
            section_number = raw_section - 65536
        }
        let sym_type = stage1_native_obj_link_u16(data, entry_off + 14)
        let storage = stage1_native_obj_link_byte(data, entry_off + 16)
        let aux_count = stage1_native_obj_link_byte(data, entry_off + 17)
        if index + 1 + aux_count > symbol_count then {
            throw Stage1NativeObjLinkError.lole_parse(
                object: obj_index,
                message: "COFF symbol `" + sym_name + "` auxiliary records exceed the symbol table")
        }
        if (storage != STAGE1_NATIVE_OBJ_LINK_COFF_CLASS_EXTERNAL
            and storage != STAGE1_NATIVE_OBJ_LINK_COFF_CLASS_STATIC
            and storage != STAGE1_NATIVE_OBJ_LINK_COFF_CLASS_LABEL
            and storage != STAGE1_NATIVE_OBJ_LINK_COFF_CLASS_SECTION) then {
            throw Stage1NativeObjLinkError.lole_parse(
                object: obj_index,
                message: "COFF symbol `" + sym_name + "` has unsupported storage class " + string(storage))
        }
        let is_global = storage == STAGE1_NATIVE_OBJ_LINK_COFF_CLASS_EXTERNAL
        let mutable kind = STAGE1_NATIVE_OBJ_LINK_SEC_UNDEF
        if section_number == 0 then {
            kind = STAGE1_NATIVE_OBJ_LINK_SEC_UNDEF
            if not is_global then {
                throw Stage1NativeObjLinkError.lole_parse(
                    object: obj_index,
                    message: "undefined COFF symbol `" + sym_name + "` must be external")
            }
        } else if section_number == -1 then {
            kind = STAGE1_NATIVE_OBJ_LINK_SEC_ABS
        } else if section_number >= 1 and section_number <= section_count then {
            let section_index = section_number - 1
            kind = section_kinds[section_index]
            if kind != STAGE1_NATIVE_OBJ_LINK_SEC_TEXT and kind != STAGE1_NATIVE_OBJ_LINK_SEC_RODATA and kind != STAGE1_NATIVE_OBJ_LINK_SEC_DATA then {
                throw Stage1NativeObjLinkError.lole_unsupported_symbol(
                    object: obj_index,
                    name: sym_name,
                    message: "defined in an unsupported section `" + section_names[section_index] + "`")
            }
            if value > section_sizes[section_index] then {
                throw Stage1NativeObjLinkError.lole_parse(
                    object: obj_index,
                    message: "COFF symbol `" + sym_name + "` value " + string(value)
                        + " is outside section `" + section_names[section_index] + "` size "
                        + string(section_sizes[section_index]))
            }
        } else {
            throw Stage1NativeObjLinkError.lole_parse(
                object: obj_index,
                message: "COFF symbol `" + sym_name + "` references invalid section number "
                    + string(section_number))
        }
        let is_function = (sym_type & 0x20) != 0
        symbols.push(Stage1NativeObjLinkObjSym(
            los_name: sym_name,
            los_kind: kind,
            los_value: value,
            los_size: 0,
            los_global: is_global,
            los_function: is_function))
        let mutable aux = 0
        while aux < aux_count {
            symbols.push(Stage1NativeObjLinkObjSym(
                los_name: "",
                los_kind: STAGE1_NATIVE_OBJ_LINK_SEC_INVALID,
                los_value: 0,
                los_size: 0,
                los_global: false,
                los_function: false))
            aux += 1
        }
        index += 1 + aux_count
    }

    return Stage1NativeObjLinkObject(
        lo_index: obj_index,
        lo_text: text_data,
        lo_has_text: has_text,
        lo_rodata: rodata_data,
        lo_has_rodata: has_rodata,
        lo_data: data_data,
        lo_has_data: has_data,
        lo_symbols: symbols,
        lo_relocs: relocs)
}

// ---------------------------------------------------------------- ELF parser

function stage1_native_obj_link_parse_elf(data: Bytes, obj_index: integer) -> Stage1NativeObjLinkObject {
    let size = bytes.length(data)
    if size < STAGE1_NATIVE_OBJ_LINK_ELF_HEADER_SIZE then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "ELF header truncated (" + string(size) + " bytes)")
    }
    if (stage1_native_obj_link_byte(data, 0) != 127
        or stage1_native_obj_link_byte(data, 1) != 69
        or stage1_native_obj_link_byte(data, 2) != 76
        or stage1_native_obj_link_byte(data, 3) != 70) then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "bad ELF magic (expected 7F 45 4C 46)")
    }
    if stage1_native_obj_link_byte(data, 4) != 2 then {
        throw Stage1NativeObjLinkError.lole_parse(object: obj_index, message: "only ELFCLASS64 objects are supported")
    }
    if stage1_native_obj_link_byte(data, 5) != 1 then {
        throw Stage1NativeObjLinkError.lole_parse(object: obj_index, message: "only little-endian ELF objects are supported")
    }
    if stage1_native_obj_link_byte(data, 6) != 1 then {
        throw Stage1NativeObjLinkError.lole_parse(object: obj_index, message: "unsupported ELF identification version")
    }
    let elf_type = stage1_native_obj_link_u16(data, 16)
    if elf_type != STAGE1_NATIVE_OBJ_LINK_ELF_TYPE_REL then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "ELF object must be ET_REL (got type " + string(elf_type) + ")")
    }
    let machine = stage1_native_obj_link_u16(data, 18)
    if machine != STAGE1_NATIVE_OBJ_LINK_ELF_MACHINE_X86_64 then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "ELF object must be EM_X86_64 (got machine " + string(machine) + ")")
    }
    let shoff = stage1_native_obj_link_u64(data, 40)
    let shentsize = stage1_native_obj_link_u16(data, 58)
    let shnum = stage1_native_obj_link_u16(data, 60)
    let shstrndx = stage1_native_obj_link_u16(data, 62)
    if shoff <= 0 then {
        throw Stage1NativeObjLinkError.lole_parse(object: obj_index, message: "ELF object has no section headers")
    }
    if shentsize != STAGE1_NATIVE_OBJ_LINK_ELF_SECTION_HEADER_SIZE then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "unsupported ELF section header entry size " + string(shentsize))
    }
    if shnum == 0 then {
        throw Stage1NativeObjLinkError.lole_parse(object: obj_index, message: "ELF object has no sections")
    }
    if shstrndx >= shnum then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "ELF section name string table index " + string(shstrndx) + " is out of range")
    }
    stage1_native_obj_link_require(
        data, shoff, shnum * STAGE1_NATIVE_OBJ_LINK_ELF_SECTION_HEADER_SIZE,
        obj_index, "ELF section header table")

    let shstr_header = shoff + shstrndx * STAGE1_NATIVE_OBJ_LINK_ELF_SECTION_HEADER_SIZE
    if stage1_native_obj_link_u32(data, shstr_header + 4) != STAGE1_NATIVE_OBJ_LINK_ELF_SHT_STRTAB then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "ELF section name table is not SHT_STRTAB")
    }
    let shstr_off = stage1_native_obj_link_u64(data, shstr_header + 24)
    let shstr_size = stage1_native_obj_link_u64(data, shstr_header + 32)
    stage1_native_obj_link_require(data, shstr_off, shstr_size, obj_index, "ELF section name string table")

    let mutable sections: [Stage1NativeObjLinkElfSection] = []
    let mutable symtab_index = -1
    let mutable text_data = bytes.new(0)
    let mutable has_text = false
    let mutable rodata_data = bytes.new(0)
    let mutable has_rodata = false
    let mutable data_data = bytes.new(0)
    let mutable has_data = false

    let mutable i = 0
    while i < shnum {
        let ho = shoff + i * STAGE1_NATIVE_OBJ_LINK_ELF_SECTION_HEADER_SIZE
        let name_off = stage1_native_obj_link_u32(data, ho)
        let sh_type = stage1_native_obj_link_u32(data, ho + 4)
        let sh_flags = stage1_native_obj_link_u64(data, ho + 8)
        let sh_offset = stage1_native_obj_link_u64(data, ho + 24)
        let sh_size = stage1_native_obj_link_u64(data, ho + 32)
        let sh_link = stage1_native_obj_link_u32(data, ho + 40)
        let sh_info = stage1_native_obj_link_u32(data, ho + 44)
        let sh_entsize = stage1_native_obj_link_u64(data, ho + 56)
        let mutable section_name = ""
        if i != 0 then {
            if name_off >= shstr_size then {
                throw Stage1NativeObjLinkError.lole_parse(
                    object: obj_index,
                    message: "ELF section " + string(i) + " name offset " + string(name_off)
                        + " is outside `.shstrtab`")
            }
            section_name = stage1_native_obj_link_read_cstring(
                data, shstr_off + name_off, shstr_off + shstr_size)
        }
        let mutable kind = STAGE1_NATIVE_OBJ_LINK_ESEC_IGNORED
        if i == 0 then {
            kind = STAGE1_NATIVE_OBJ_LINK_ESEC_IGNORED
        } else if sh_type == STAGE1_NATIVE_OBJ_LINK_ELF_SHT_SYMTAB then {
            if symtab_index >= 0 then {
                throw Stage1NativeObjLinkError.lole_parse(
                    object: obj_index,
                    message: "multiple `.symtab` sections are not supported")
            }
            symtab_index = i
            kind = STAGE1_NATIVE_OBJ_LINK_ESEC_SYMTAB
        } else if sh_type == STAGE1_NATIVE_OBJ_LINK_ELF_SHT_RELA then {
            kind = STAGE1_NATIVE_OBJ_LINK_ESEC_RELA
        } else if sh_type == STAGE1_NATIVE_OBJ_LINK_ELF_SHT_STRTAB then {
            kind = STAGE1_NATIVE_OBJ_LINK_ESEC_STRTAB
        } else if sh_type == STAGE1_NATIVE_OBJ_LINK_ELF_SHT_NOBITS then {
            if (sh_flags & STAGE1_NATIVE_OBJ_LINK_ELF_SHF_ALLOC) != 0 then {
                throw Stage1NativeObjLinkError.lole_unsupported_section(
                    object: obj_index,
                    section: section_name,
                    message: "BSS/NOBITS sections are not supported")
            }
            kind = STAGE1_NATIVE_OBJ_LINK_ESEC_IGNORED
        } else if (sh_flags & STAGE1_NATIVE_OBJ_LINK_ELF_SHF_ALLOC) != 0 then {
            if (sh_type == STAGE1_NATIVE_OBJ_LINK_ELF_SHT_PROGBITS
                and section_name == ".text"
                and (sh_flags & STAGE1_NATIVE_OBJ_LINK_ELF_SHF_EXECINSTR) != 0) then {
                if has_text then {
                    throw Stage1NativeObjLinkError.lole_unsupported_section(
                        object: obj_index,
                        section: section_name,
                        message: "multiple `.text` sections per object are not supported")
                }
                if sh_size <= 0 then {
                    throw Stage1NativeObjLinkError.lole_parse(
                        object: obj_index,
                        message: "ELF section `.text` is empty")
                }
                if sh_offset <= 0 then {
                    throw Stage1NativeObjLinkError.lole_parse(
                        object: obj_index,
                        message: "ELF section `.text` has no file offset")
                }
                stage1_native_obj_link_require(data, sh_offset, sh_size, obj_index, "section `.text` data")
                has_text = true
                text_data = bytes.slice(data, sh_offset, sh_offset + sh_size)
                kind = STAGE1_NATIVE_OBJ_LINK_SEC_TEXT
            } else if (sh_type == STAGE1_NATIVE_OBJ_LINK_ELF_SHT_PROGBITS
                and (section_name == ".rodata" or section_name == ".rdata")
                and (sh_flags & STAGE1_NATIVE_OBJ_LINK_ELF_SHF_EXECINSTR) == 0
                and (sh_flags & STAGE1_NATIVE_OBJ_LINK_ELF_SHF_WRITE) == 0) then {
                if has_rodata then {
                    throw Stage1NativeObjLinkError.lole_unsupported_section(
                        object: obj_index,
                        section: section_name,
                        message: "multiple `.rodata`/`.rdata` sections per object are not supported")
                }
                if sh_size <= 0 then {
                    throw Stage1NativeObjLinkError.lole_parse(
                        object: obj_index,
                        message: "ELF section `" + section_name + "` is empty")
                }
                if sh_offset <= 0 then {
                    throw Stage1NativeObjLinkError.lole_parse(
                        object: obj_index,
                        message: "ELF section `" + section_name + "` has no file offset")
                }
                stage1_native_obj_link_require(data, sh_offset, sh_size, obj_index, "section `" + section_name + "` data")
                has_rodata = true
                rodata_data = bytes.slice(data, sh_offset, sh_offset + sh_size)
                kind = STAGE1_NATIVE_OBJ_LINK_SEC_RODATA
            } else if (sh_type == STAGE1_NATIVE_OBJ_LINK_ELF_SHT_PROGBITS
                and section_name == ".data"
                and (sh_flags & STAGE1_NATIVE_OBJ_LINK_ELF_SHF_EXECINSTR) == 0
                and (sh_flags & STAGE1_NATIVE_OBJ_LINK_ELF_SHF_WRITE) != 0) then {
                if has_data then {
                    throw Stage1NativeObjLinkError.lole_unsupported_section(
                        object: obj_index,
                        section: section_name,
                        message: "multiple `.data` sections per object are not supported")
                }
                if sh_size <= 0 then {
                    throw Stage1NativeObjLinkError.lole_parse(
                        object: obj_index,
                        message: "ELF section `" + section_name + "` is empty")
                }
                if sh_offset <= 0 then {
                    throw Stage1NativeObjLinkError.lole_parse(
                        object: obj_index,
                        message: "ELF section `" + section_name + "` has no file offset")
                }
                stage1_native_obj_link_require(data, sh_offset, sh_size, obj_index, "section `" + section_name + "` data")
                has_data = true
                data_data = bytes.slice(data, sh_offset, sh_offset + sh_size)
                kind = STAGE1_NATIVE_OBJ_LINK_SEC_DATA
            } else {
                throw Stage1NativeObjLinkError.lole_unsupported_section(
                    object: obj_index,
                    section: section_name,
                    message: "unsupported allocatable ELF section (only `.text`, `.rodata`/`.rdata` and `.data` are supported)")
            }
        }
        sections.push(Stage1NativeObjLinkElfSection(
            les_name: section_name,
            les_type: sh_type,
            les_flags: sh_flags,
            les_offset: sh_offset,
            les_size: sh_size,
            les_link: sh_link,
            les_info: sh_info,
            les_entsize: sh_entsize,
            les_kind: kind))
        i += 1
    }

    if symtab_index < 0 then {
        throw Stage1NativeObjLinkError.lole_parse(object: obj_index, message: "ELF object has no `.symtab` section")
    }
    let symtab_sec = sections[symtab_index]
    let strtab_index = symtab_sec.les_link
    if strtab_index <= 0 or strtab_index >= shnum then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "ELF `.symtab` links to invalid string table index " + string(strtab_index))
    }
    let strtab_sec = sections[strtab_index]
    if strtab_sec.les_type != STAGE1_NATIVE_OBJ_LINK_ELF_SHT_STRTAB then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "ELF `.symtab` string table section is not SHT_STRTAB")
    }
    let strtab_off = strtab_sec.les_offset
    let strtab_size = strtab_sec.les_size
    stage1_native_obj_link_require(data, strtab_off, strtab_size, obj_index, "ELF `.strtab`")
    if symtab_sec.les_size % STAGE1_NATIVE_OBJ_LINK_ELF_SYMBOL_SIZE != 0 then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "ELF `.symtab` size " + string(symtab_sec.les_size) + " is not a multiple of 24")
    }
    stage1_native_obj_link_require(data, symtab_sec.les_offset, symtab_sec.les_size, obj_index, "ELF `.symtab`")
    let symtab_count = symtab_sec.les_size / STAGE1_NATIVE_OBJ_LINK_ELF_SYMBOL_SIZE

    let mutable symbols: [Stage1NativeObjLinkObjSym] = []
    let mutable si = 0
    while si < symtab_count {
        let so = symtab_sec.les_offset + si * STAGE1_NATIVE_OBJ_LINK_ELF_SYMBOL_SIZE
        let name_off = stage1_native_obj_link_u32(data, so)
        let info = stage1_native_obj_link_byte(data, so + 4)
        let shndx = stage1_native_obj_link_u16(data, so + 6)
        let value = stage1_native_obj_link_u64(data, so + 8)
        let sym_size = stage1_native_obj_link_u64(data, so + 16)
        let mutable sym_name = ""
        if name_off != 0 then {
            if name_off >= strtab_size then {
                throw Stage1NativeObjLinkError.lole_parse(
                    object: obj_index,
                    message: "ELF symbol " + string(si) + " name offset " + string(name_off)
                        + " is outside `.strtab`")
            }
            sym_name = stage1_native_obj_link_read_cstring(data, strtab_off + name_off, strtab_off + strtab_size)
        }
        if si == 0 then {
            symbols.push(Stage1NativeObjLinkObjSym(
                los_name: "",
                los_kind: STAGE1_NATIVE_OBJ_LINK_SEC_INVALID,
                los_value: 0,
                los_size: 0,
                los_global: false,
                los_function: false))
        } else {
            let binding = (info >> 4) & 15
            let sym_type = info & 15
            if (binding != STAGE1_NATIVE_OBJ_LINK_ELF_STB_LOCAL
                and binding != STAGE1_NATIVE_OBJ_LINK_ELF_STB_GLOBAL) then {
                throw Stage1NativeObjLinkError.lole_unsupported_symbol(
                    object: obj_index,
                    name: sym_name,
                    message: "unsupported ELF binding " + string(binding) + " (only LOCAL and GLOBAL are supported)")
            }
            let mutable kind = STAGE1_NATIVE_OBJ_LINK_SEC_UNDEF
            if shndx == 0 then {
                kind = STAGE1_NATIVE_OBJ_LINK_SEC_UNDEF
            } else if shndx == STAGE1_NATIVE_OBJ_LINK_ELF_SHN_ABS then {
                kind = STAGE1_NATIVE_OBJ_LINK_SEC_ABS
            } else if shndx >= 65280 then {
                throw Stage1NativeObjLinkError.lole_parse(
                    object: obj_index,
                    message: "ELF symbol `" + sym_name + "` uses unsupported reserved section index "
                        + string(shndx))
            } else if shndx < shnum then {
                let target = sections[shndx]
                if (target.les_kind == STAGE1_NATIVE_OBJ_LINK_SEC_TEXT
                    or target.les_kind == STAGE1_NATIVE_OBJ_LINK_SEC_RODATA
                    or target.les_kind == STAGE1_NATIVE_OBJ_LINK_SEC_DATA) then {
                    kind = target.les_kind
                    let section_size = target.les_size
                    if value < 0 or value > section_size then {
                        throw Stage1NativeObjLinkError.lole_parse(
                            object: obj_index,
                            message: "ELF symbol `" + sym_name + "` value " + string(value)
                                + " is outside section `" + target.les_name + "` size "
                                + string(section_size))
                    }
                    if sym_size < 0 or sym_size > section_size - value then {
                        throw Stage1NativeObjLinkError.lole_parse(
                            object: obj_index,
                            message: "ELF symbol `" + sym_name + "` size " + string(sym_size)
                                + " exceeds section `" + target.les_name + "` size")
                    }
                } else {
                    kind = STAGE1_NATIVE_OBJ_LINK_SEC_OTHER
                }
            } else {
                throw Stage1NativeObjLinkError.lole_parse(
                    object: obj_index,
                    message: "ELF symbol `" + sym_name + "` references invalid section index "
                        + string(shndx))
            }
            if (binding == STAGE1_NATIVE_OBJ_LINK_ELF_STB_GLOBAL
                and kind == STAGE1_NATIVE_OBJ_LINK_SEC_OTHER) then {
                throw Stage1NativeObjLinkError.lole_unsupported_symbol(
                    object: obj_index,
                    name: sym_name,
                    message: "defined in an unsupported section")
            }
            symbols.push(Stage1NativeObjLinkObjSym(
                los_name: sym_name,
                los_kind: kind,
                los_value: value,
                los_size: sym_size,
                los_global: binding == STAGE1_NATIVE_OBJ_LINK_ELF_STB_GLOBAL,
                los_function: sym_type == STAGE1_NATIVE_OBJ_LINK_ELF_STT_FUNC))
        }
        si += 1
    }

    let mutable relocs: [Stage1NativeObjLinkReloc] = []
    i = 0
    while i < shnum {
        let sec = sections[i]
        if sec.les_kind == STAGE1_NATIVE_OBJ_LINK_ESEC_RELA then {
            if sec.les_link != symtab_index then {
                throw Stage1NativeObjLinkError.lole_parse(
                    object: obj_index,
                    message: "ELF relocation section `" + sec.les_name + "` does not link to `.symtab`")
            }
            if sec.les_info <= 0 or sec.les_info >= shnum then {
                throw Stage1NativeObjLinkError.lole_parse(
                    object: obj_index,
                    message: "ELF relocation section `" + sec.les_name + "` has invalid target section index "
                        + string(sec.les_info))
            }
            let target = sections[sec.les_info]
            if (target.les_kind != STAGE1_NATIVE_OBJ_LINK_SEC_TEXT
                and target.les_kind != STAGE1_NATIVE_OBJ_LINK_SEC_RODATA
                and target.les_kind != STAGE1_NATIVE_OBJ_LINK_SEC_DATA) then {
                throw Stage1NativeObjLinkError.lole_unsupported_section(
                    object: obj_index,
                    section: target.les_name,
                    message: "ELF relocations against this section are not supported")
            }
            if sec.les_entsize != STAGE1_NATIVE_OBJ_LINK_ELF_RELA_SIZE then {
                throw Stage1NativeObjLinkError.lole_parse(
                    object: obj_index,
                    message: "ELF relocation section `" + sec.les_name + "` has unsupported entry size "
                        + string(sec.les_entsize))
            }
            if sec.les_size % STAGE1_NATIVE_OBJ_LINK_ELF_RELA_SIZE != 0 then {
                throw Stage1NativeObjLinkError.lole_parse(
                    object: obj_index,
                    message: "ELF relocation section `" + sec.les_name + "` size " + string(sec.les_size)
                        + " is not a multiple of 24")
            }
            stage1_native_obj_link_require(
                data, sec.les_offset, sec.les_size, obj_index,
                "relocation section `" + sec.les_name + "`")
            let reloc_count = sec.les_size / STAGE1_NATIVE_OBJ_LINK_ELF_RELA_SIZE
            let mutable ri = 0
            while ri < reloc_count {
                let ro = sec.les_offset + ri * STAGE1_NATIVE_OBJ_LINK_ELF_RELA_SIZE
                let r_offset = stage1_native_obj_link_u64(data, ro)
                let r_info = stage1_native_obj_link_u64(data, ro + 8)
                let r_addend = stage1_native_obj_link_u64(data, ro + 16)
                if r_info < 0 then {
                    throw Stage1NativeObjLinkError.lole_parse(
                        object: obj_index,
                        message: "ELF relocation at offset " + string(r_offset) + " has an out-of-range symbol index")
                }
                let sym_index = r_info >> 32
                let r_type = r_info & 4294967295
                let mutable width = 0
                if r_type == STAGE1_NATIVE_OBJ_LINK_ELF_R_64 then {
                    width = 8
                } else if (r_type == STAGE1_NATIVE_OBJ_LINK_ELF_R_PC32
                    or r_type == STAGE1_NATIVE_OBJ_LINK_ELF_R_PLT32) then {
                    width = 4
                } else {
                    throw Stage1NativeObjLinkError.lole_unsupported_relocation(
                        object: obj_index,
                        reloc_type: r_type,
                        message: "ELF relocation at offset " + string(r_offset) + " in section `"
                            + sec.les_name + "` (supported: R_X86_64_64, PC32, PLT32)")
                }
                if sym_index < 0 or sym_index >= symbols.length() then {
                    throw Stage1NativeObjLinkError.lole_parse(
                        object: obj_index,
                        message: "ELF relocation at offset " + string(r_offset) + " references symbol index "
                            + string(sym_index) + " outside the symbol table")
                }
                if r_offset < 0 or r_offset + width > target.les_size then {
                    throw Stage1NativeObjLinkError.lole_parse(
                        object: obj_index,
                        message: "ELF relocation at offset " + string(r_offset) + " exceeds section `"
                            + target.les_name + "` size " + string(target.les_size))
                }
                relocs.push(Stage1NativeObjLinkReloc(
                    lr_section_kind: target.les_kind,
                    lr_offset: r_offset,
                    lr_sym_index: sym_index,
                    lr_type: r_type,
                    lr_addend: r_addend,
                    lr_has_addend: true))
                ri += 1
            }
        }
        i += 1
    }

    return Stage1NativeObjLinkObject(
        lo_index: obj_index,
        lo_text: text_data,
        lo_has_text: has_text,
        lo_rodata: rodata_data,
        lo_has_rodata: has_rodata,
        lo_data: data_data,
        lo_has_data: has_data,
        lo_symbols: symbols,
        lo_relocs: relocs)
}

// ---------------------------------------------------------------- symbol resolution

function stage1_native_obj_link_collect_globals(objects: [Stage1NativeObjLinkObject]) -> Stage1NativeObjLinkGlobals {
    let mutable globals: [Stage1NativeObjLinkGlobal] = []
    let mutable index_map: {string: integer} = {}
    let mutable oi = 0
    while oi < objects.length() {
        let obj = objects[oi]
        let mutable si = 0
        while si < obj.lo_symbols.length() {
            let sym = obj.lo_symbols[si]
            if (sym.los_global
                and sym.los_kind != STAGE1_NATIVE_OBJ_LINK_SEC_UNDEF
                and sym.los_kind != STAGE1_NATIVE_OBJ_LINK_SEC_INVALID) then {
                if sym.los_name == "" then {
                    throw Stage1NativeObjLinkError.lole_parse(
                        object: oi,
                        message: "defined global symbol has an empty name")
                }
                when maps.get(index_map, sym.los_name) is {
                    Option.some(value: previous) => {
                        throw Stage1NativeObjLinkError.lole_duplicate_symbol(
                            name: sym.los_name,
                            first_object: globals[previous].lg_obj,
                            second_object: oi)
                    }
                    Option.none => { }
                }
                maps.set(index_map, sym.los_name, globals.length())
                globals.push(Stage1NativeObjLinkGlobal(
                    lg_name: sym.los_name,
                    lg_obj: oi,
                    lg_kind: sym.los_kind,
                    lg_offset: sym.los_value,
                    lg_size: sym.los_size,
                    lg_function: sym.los_function))
            }
            si += 1
        }
        oi += 1
    }
    return Stage1NativeObjLinkGlobals(lg_list: globals, lg_map: index_map)
}

// Returns the kernel32 import name for a generated import-call symbol
// (".L.imp.<name>"), or "" when the symbol is not an accepted import symbol.
function stage1_native_obj_link_import_name(symbol: string) -> string {
    if symbol == ".L.imp.GetStdHandle" then { return "GetStdHandle" }
    if symbol == ".L.imp.WriteFile" then { return "WriteFile" }
    if symbol == ".L.imp.ExitProcess" then { return "ExitProcess" }
    if symbol == ".L.imp.VirtualAlloc" then { return "VirtualAlloc" }
    return ""
}

function stage1_native_obj_link_is_import_prefix(symbol: string) -> boolean {
    return strings.starts_with(symbol, STAGE1_NATIVE_OBJ_LINK_IMPORT_PREFIX)
}

function stage1_native_obj_link_reloc_is_import(objects: [Stage1NativeObjLinkObject], oi: integer, sym_index: integer) -> boolean {
    if oi < 0 or oi >= objects.length() then {
        return false
    }
    let symbols = objects[oi].lo_symbols
    if sym_index < 0 or sym_index >= symbols.length() then {
        return false
    }
    let sym = symbols[sym_index]
    if not sym.los_global then {
        return false
    }
    if sym.los_kind != STAGE1_NATIVE_OBJ_LINK_SEC_UNDEF then {
        return false
    }
    return stage1_native_obj_link_import_name(sym.los_name) != ""
}

function stage1_native_obj_link_import_reloc_name(objects: [Stage1NativeObjLinkObject], oi: integer, sym_index: integer) -> string {
    if oi < 0 or oi >= objects.length() then {
        return ""
    }
    let symbols = objects[oi].lo_symbols
    if sym_index < 0 or sym_index >= symbols.length() then {
        return ""
    }
    return stage1_native_obj_link_import_name(symbols[sym_index].los_name)
}

function stage1_native_obj_link_check_undefined(objects: [Stage1NativeObjLinkObject], globals: Stage1NativeObjLinkGlobals) {
    let mutable oi = 0
    while oi < objects.length() {
        let obj = objects[oi]
        let mutable si = 0
        while si < obj.lo_symbols.length() {
            let sym = obj.lo_symbols[si]
            if sym.los_global and sym.los_kind == STAGE1_NATIVE_OBJ_LINK_SEC_UNDEF then {
                if stage1_native_obj_link_is_import_prefix(sym.los_name) then {
                    if stage1_native_obj_link_import_name(sym.los_name) == "" then {
                        throw Stage1NativeObjLinkError.lole_unsupported_symbol(
                            object: oi,
                            name: sym.los_name,
                            message: "unsupported PE import symbol (supported: GetStdHandle, WriteFile, ExitProcess, VirtualAlloc)")
                    }
                } else if not maps.contains_key(globals.lg_map, sym.los_name) then {
                    throw Stage1NativeObjLinkError.lole_undefined_symbol(name: sym.los_name)
                }
            }
            si += 1
        }
        oi += 1
    }
    return
}

function stage1_native_obj_link_resolve_symbol(
    objects: [Stage1NativeObjLinkObject],
    globals: Stage1NativeObjLinkGlobals,
    obj_index: integer,
    sym_index: integer) -> Stage1NativeObjLinkResolved {
    let obj = objects[obj_index]
    if sym_index < 0 or sym_index >= obj.lo_symbols.length() then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "relocation references symbol index " + string(sym_index)
                + " outside the symbol table")
    }
    let sym = obj.lo_symbols[sym_index]
    if sym.los_kind == STAGE1_NATIVE_OBJ_LINK_SEC_INVALID then {
        throw Stage1NativeObjLinkError.lole_parse(
            object: obj_index,
            message: "relocation references a null, auxiliary or invalid symbol index " + string(sym_index))
    }
    if sym.los_global then {
        when maps.get(globals.lg_map, sym.los_name) is {
            Option.some(value: gi) => {
                let g = globals.lg_list[gi]
                return Stage1NativeObjLinkResolved(
                    lrs_kind: g.lg_kind,
                    lrs_obj: g.lg_obj,
                    lrs_offset: g.lg_offset,
                    lrs_name: g.lg_name)
            }
            Option.none => {
                throw Stage1NativeObjLinkError.lole_undefined_symbol(name: sym.los_name)
            }
        }
    }
    if sym.los_kind == STAGE1_NATIVE_OBJ_LINK_SEC_UNDEF then {
        throw Stage1NativeObjLinkError.lole_undefined_symbol(name: sym.los_name)
    }
    if sym.los_kind == STAGE1_NATIVE_OBJ_LINK_SEC_OTHER then {
        throw Stage1NativeObjLinkError.lole_unsupported_symbol(
            object: obj_index,
            name: sym.los_name,
            message: "relocation references a symbol in an unsupported section")
    }
    return Stage1NativeObjLinkResolved(
        lrs_kind: sym.los_kind,
        lrs_obj: obj_index,
        lrs_offset: sym.los_value,
        lrs_name: sym.los_name)
}

function stage1_native_obj_link_symbol_address(
    resolved: Stage1NativeObjLinkResolved,
    layout: Stage1NativeObjLinkLayout,
    text_va: integer,
    rodata_va: integer,
    data_va: integer,
    text_shift: integer) -> integer {
    if resolved.lrs_kind == STAGE1_NATIVE_OBJ_LINK_SEC_ABS then {
        return resolved.lrs_offset
    }
    if resolved.lrs_kind == STAGE1_NATIVE_OBJ_LINK_SEC_TEXT then {
        return text_va + text_shift + layout.ll_text_offsets[resolved.lrs_obj] + resolved.lrs_offset
    }
    if resolved.lrs_kind == STAGE1_NATIVE_OBJ_LINK_SEC_DATA then {
        return data_va + layout.ll_data_offsets[resolved.lrs_obj] + resolved.lrs_offset
    }
    return rodata_va + layout.ll_rodata_offsets[resolved.lrs_obj] + resolved.lrs_offset
}

// ---------------------------------------------------------------- layout / merge

function stage1_native_obj_link_compute_layout(objects: [Stage1NativeObjLinkObject]) -> Stage1NativeObjLinkLayout {
    let mutable text_offsets: [integer] = []
    let mutable rodata_offsets: [integer] = []
    let mutable data_offsets: [integer] = []
    let mutable text_cursor = 0
    let mutable rodata_cursor = 0
    let mutable data_cursor = 0
    let mutable i = 0
    while i < objects.length() {
        let obj = objects[i]
        if obj.lo_has_text then {
            let off = stage1_native_obj_link_align_up(text_cursor, 16)
            text_offsets.push(off)
            text_cursor = off + bytes.length(obj.lo_text)
        } else {
            text_offsets.push(text_cursor)
        }
        if obj.lo_has_rodata then {
            let off = stage1_native_obj_link_align_up(rodata_cursor, 8)
            rodata_offsets.push(off)
            rodata_cursor = off + bytes.length(obj.lo_rodata)
        } else {
            rodata_offsets.push(rodata_cursor)
        }
        if obj.lo_has_data then {
            let off = stage1_native_obj_link_align_up(data_cursor, 8)
            data_offsets.push(off)
            data_cursor = off + bytes.length(obj.lo_data)
        } else {
            data_offsets.push(data_cursor)
        }
        i += 1
    }
    return Stage1NativeObjLinkLayout(
        ll_text_offsets: text_offsets,
        ll_rodata_offsets: rodata_offsets,
        ll_data_offsets: data_offsets,
        ll_text_size: text_cursor,
        ll_rodata_size: rodata_cursor,
        ll_data_size: data_cursor)
}

function stage1_native_obj_link_build_section(
    objects: [Stage1NativeObjLinkObject],
    offsets: [integer],
    kind: integer,
    total_size: integer) -> Bytes {
    let mutable out = bytes.new(total_size)
    let mutable i = 0
    while i < objects.length() {
        let mutable present = false
        let mutable data = bytes.new(0)
        if kind == STAGE1_NATIVE_OBJ_LINK_SEC_TEXT then {
            present = objects[i].lo_has_text
            data = objects[i].lo_text
        } else if kind == STAGE1_NATIVE_OBJ_LINK_SEC_RODATA then {
            present = objects[i].lo_has_rodata
            data = objects[i].lo_rodata
        } else {
            present = objects[i].lo_has_data
            data = objects[i].lo_data
        }
        if present then {
            while bytes.length(out) < offsets[i] {
                bytes.append(out, 0)
            }
            bytes.append_bytes(out, data)
        }
        i += 1
    }
    while bytes.length(out) < total_size {
        bytes.append(out, 0)
    }
    return out
}

// ---------------------------------------------------------------- relocations

function stage1_native_obj_link_apply_relocations(
    objects: [Stage1NativeObjLinkObject],
    globals: Stage1NativeObjLinkGlobals,
    layout: Stage1NativeObjLinkLayout,
    is_elf: boolean,
    text_buf: Bytes,
    rodata_buf: Bytes,
    data_buf: Bytes,
    text_va: integer,
    rodata_va: integer,
    data_va: integer,
    text_shift: integer) -> integer {
    let mutable applied = 0
    let mutable oi = 0
    while oi < objects.length() {
        let obj = objects[oi]
        let mutable ri = 0
        while ri < obj.lo_relocs.length() {
            let rel = obj.lo_relocs[ri]
            let is_import = stage1_native_obj_link_reloc_is_import(objects, oi, rel.lr_sym_index)
            if is_import then {
                // Patched later by emit_pe once the import table RVA is known.
                applied += 1
            } else {
                let resolved = stage1_native_obj_link_resolve_symbol(objects, globals, oi, rel.lr_sym_index)
                let s = stage1_native_obj_link_symbol_address(resolved, layout, text_va, rodata_va, data_va, text_shift)
                let mutable target_buf = text_buf
                let mutable buf_index = 0
                let mutable p = 0
                if rel.lr_section_kind == STAGE1_NATIVE_OBJ_LINK_SEC_TEXT then {
                    buf_index = layout.ll_text_offsets[oi] + rel.lr_offset
                    p = text_va + text_shift + buf_index
                    target_buf = text_buf
                } else if rel.lr_section_kind == STAGE1_NATIVE_OBJ_LINK_SEC_DATA then {
                    buf_index = layout.ll_data_offsets[oi] + rel.lr_offset
                    p = data_va + buf_index
                    target_buf = data_buf
                } else {
                    buf_index = layout.ll_rodata_offsets[oi] + rel.lr_offset
                    p = rodata_va + buf_index
                    target_buf = rodata_buf
                }
                let mutable addend = 0
                if rel.lr_has_addend then {
                    addend = rel.lr_addend
                } else if rel.lr_type == STAGE1_NATIVE_OBJ_LINK_COFF_REL_REL32 then {
                    addend = stage1_native_obj_link_read_i32(target_buf, buf_index)
                } else if rel.lr_type == STAGE1_NATIVE_OBJ_LINK_COFF_REL_ADDR64 then {
                    addend = stage1_native_obj_link_u64(target_buf, buf_index)
                }
                if is_elf then {
                    if rel.lr_type == STAGE1_NATIVE_OBJ_LINK_ELF_R_64 then {
                        let result = s + addend
                        if result < 0 then {
                            throw Stage1NativeObjLinkError.lole_relocation_overflow(
                                object: oi, symbol: resolved.lrs_name,
                                reloc_type: rel.lr_type, offset: rel.lr_offset)
                        }
                        stage1_native_obj_link_write_u64(target_buf, buf_index, result)
                    } else {
                        let result = s + addend - p
                        if result < -2147483648 or result > 2147483647 then {
                            throw Stage1NativeObjLinkError.lole_relocation_overflow(
                                object: oi, symbol: resolved.lrs_name,
                                reloc_type: rel.lr_type, offset: rel.lr_offset)
                        }
                        stage1_native_obj_link_write_u32(target_buf, buf_index, result)
                    }
                } else {
                    if rel.lr_type == STAGE1_NATIVE_OBJ_LINK_COFF_REL_ABSOLUTE then {
                        // No field is patched.
                    } else if rel.lr_type == STAGE1_NATIVE_OBJ_LINK_COFF_REL_REL32 then {
                        let result = s + addend - (p + 4)
                        if result < -2147483648 or result > 2147483647 then {
                            throw Stage1NativeObjLinkError.lole_relocation_overflow(
                                object: oi, symbol: resolved.lrs_name,
                                reloc_type: rel.lr_type, offset: rel.lr_offset)
                        }
                        stage1_native_obj_link_write_u32(target_buf, buf_index, result)
                    } else {
                        let result = s + addend
                        if result < 0 then {
                            throw Stage1NativeObjLinkError.lole_relocation_overflow(
                                object: oi, symbol: resolved.lrs_name,
                                reloc_type: rel.lr_type, offset: rel.lr_offset)
                        }
                        stage1_native_obj_link_write_u64(target_buf, buf_index, result)
                    }
                }
                applied += 1
            }
            ri += 1
        }
        oi += 1
    }
    return applied
}

// ---------------------------------------------------------------- output symbols

function stage1_native_obj_link_output_symbols(
    globals: Stage1NativeObjLinkGlobals,
    layout: Stage1NativeObjLinkLayout,
    text_va: integer,
    rodata_va: integer,
    data_va: integer,
    text_shift: integer,
    subtract_base: integer) -> [Stage1NativeObjLinkSymbol] {
    let mutable out: [Stage1NativeObjLinkSymbol] = []
    let mutable i = 0
    while i < globals.lg_list.length() {
        let g = globals.lg_list[i]
        let mutable address = 0
        let mutable section_name = "abs"
        if g.lg_kind == STAGE1_NATIVE_OBJ_LINK_SEC_TEXT then {
            address = text_va + text_shift + layout.ll_text_offsets[g.lg_obj] + g.lg_offset - subtract_base
            section_name = "text"
        } else if g.lg_kind == STAGE1_NATIVE_OBJ_LINK_SEC_RODATA then {
            address = rodata_va + layout.ll_rodata_offsets[g.lg_obj] + g.lg_offset - subtract_base
            section_name = "rodata"
        } else if g.lg_kind == STAGE1_NATIVE_OBJ_LINK_SEC_DATA then {
            address = data_va + layout.ll_data_offsets[g.lg_obj] + g.lg_offset - subtract_base
            section_name = "data"
        } else {
            address = g.lg_offset
        }
        out.push(Stage1NativeObjLinkSymbol(
            nols_name: g.lg_name,
            nols_address: address,
            nols_size: g.lg_size,
            nols_section: section_name,
            nols_is_function: g.lg_function))
        i += 1
    }
    return out
}

// ---------------------------------------------------------------- PE image

function stage1_native_obj_link_find_name(names: [string], name: string) -> integer {
    let mutable i = 0
    while i < names.length() {
        if names[i] == name then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_native_obj_link_emit_pe(
    objects: [Stage1NativeObjLinkObject],
    globals: Stage1NativeObjLinkGlobals,
    layout: Stage1NativeObjLinkLayout,
    text_buf: Bytes,
    rodata_buf: Bytes,
    data_buf: Bytes,
    has_rodata: boolean,
    has_data: boolean,
    entry_offset: integer,
    has_init: boolean,
    init_offset: integer,
    import_names: [string]) -> Stage1NativeObjLinkOutput {
    let image_base = STAGE1_NATIVE_OBJ_LINK_PE_IMAGE_BASE
    let text_rva = STAGE1_NATIVE_OBJ_LINK_PE_TEXT_RVA
    let text_va = image_base + text_rva
    let mutable stub_size = 0
    if has_init then {
        stub_size = STAGE1_NATIVE_OBJ_LINK_PE_INIT_STUB_SIZE
    }
    let final_text_size = layout.ll_text_size + stub_size
    let mutable rodata_rva = 0
    let mutable rodata_va = 0
    if has_rodata then {
        rodata_rva = stage1_native_obj_link_align_up(
            text_rva + final_text_size, STAGE1_NATIVE_OBJ_LINK_PE_SECTION_ALIGNMENT)
        rodata_va = image_base + rodata_rva
    }
    let mutable data_rva = 0
    let mutable data_va = 0
    if has_data then {
        let mutable next_rva = text_rva + final_text_size
        if has_rodata then {
            next_rva = rodata_rva + layout.ll_rodata_size
        }
        data_rva = stage1_native_obj_link_align_up(
            next_rva, STAGE1_NATIVE_OBJ_LINK_PE_SECTION_ALIGNMENT)
        data_va = image_base + data_rva
    }
    let reloc_count = stage1_native_obj_link_apply_relocations(
        objects, globals, layout, false, text_buf, rodata_buf, data_buf,
        text_va, rodata_va, data_va, 0)
    let mutable final_text = bytes.new(final_text_size)
    bytes.append_bytes(final_text, text_buf)
    if has_init then {
        // Appended Win64 entry stub (19 bytes): sub rsp,40; call init;
        // call entry; add rsp,40; ret.
        let stub_off = layout.ll_text_size
        bytes.append(final_text, 0x48)
        bytes.append(final_text, 0x83)
        bytes.append(final_text, 0xEC)
        bytes.append(final_text, 0x28)
        bytes.append(final_text, 0xE8)
        stage1_native_obj_link_append_u32(final_text, init_offset - (stub_off + 9))
        bytes.append(final_text, 0xE8)
        stage1_native_obj_link_append_u32(final_text, entry_offset - (stub_off + 14))
        bytes.append(final_text, 0x48)
        bytes.append(final_text, 0x83)
        bytes.append(final_text, 0xC4)
        bytes.append(final_text, 0x28)
        bytes.append(final_text, 0xC3)
    }
    let mutable imports: [Stage1EmitPeImport] = []
    if import_names.length() > 0 then {
        imports.push(stage1_emit_pe.kernel32_import(import_names))
    }
    let mutable sections: [Stage1EmitPeSection] = []
    sections.push(stage1_emit_pe.code_section(".text", text_rva, final_text))
    if has_rodata then {
        sections.push(stage1_emit_pe.rdata_section(".rdata", rodata_rva, rodata_buf))
    }
    if has_data then {
        sections.push(stage1_emit_pe.data_section(".data", data_rva, data_buf))
    }
    if import_names.length() > 0 then {
        let mutable import_rva = 0
        when stage1_emit_pe.auto_import_rva(sections) is {
            Result.ok(value: rva) => { import_rva = rva }
            Result.error(problem: e) => {
                throw Stage1NativeObjLinkError.lole_pe(
                    message: stage1_emit_pe.error_tag(e.kind) + ": " + e.message)
            }
        }
        let mutable oi2 = 0
        while oi2 < objects.length() {
            let obj = objects[oi2]
            let mutable ri2 = 0
            while ri2 < obj.lo_relocs.length() {
                let rel = obj.lo_relocs[ri2]
                if stage1_native_obj_link_reloc_is_import(objects, oi2, rel.lr_sym_index) then {
                    if rel.lr_section_kind != STAGE1_NATIVE_OBJ_LINK_SEC_TEXT then {
                        throw Stage1NativeObjLinkError.lole_parse(
                            object: oi2,
                            message: "PE import relocation must target `.text`")
                    }
                    let iname = stage1_native_obj_link_import_reloc_name(objects, oi2, rel.lr_sym_index)
                    let idx = stage1_native_obj_link_find_name(import_names, iname)
                    if idx < 0 then {
                        throw Stage1NativeObjLinkError.lole_internal(
                            message: "import relocation `" + iname + "` is missing from the import list")
                    }
                    let mutable iat_rva = 0
                    when stage1_emit_pe.import_iat_rva_at(import_rva, imports, 0, idx) is {
                        Result.ok(value: rva) => { iat_rva = rva }
                        Result.error(problem: e) => {
                            throw Stage1NativeObjLinkError.lole_pe(
                                message: stage1_emit_pe.error_tag(e.kind) + ": " + e.message)
                        }
                    }
                    let field_index = layout.ll_text_offsets[oi2] + rel.lr_offset
                    let value = iat_rva - (text_rva + field_index + 4)
                    stage1_native_obj_link_write_u32(final_text, field_index, value)
                }
                ri2 += 1
            }
            oi2 += 1
        }
        sections[0] = stage1_emit_pe.code_section(".text", text_rva, final_text)
    }
    let entry_rva = text_rva + entry_offset
    let mutable resolved_entry = entry_rva
    if has_init then {
        // The old entry is only called from the appended init stub, which
        // becomes the image entry point.
        resolved_entry = text_rva + layout.ll_text_size
    }
    let mutable total_section_count = sections.length()
    if import_names.length() > 0 then {
        total_section_count += 1
    }
    let size_of_headers = stage1_native_obj_link_align_up(
        STAGE1_NATIVE_OBJ_LINK_PE_SECTION_TABLE_OFFSET
            + total_section_count * 40,
        STAGE1_NATIVE_OBJ_LINK_PE_FILE_ALIGNMENT)
    let text_file_offset = size_of_headers
    let mutable next_file = text_file_offset + stage1_native_obj_link_align_up(
        final_text_size, STAGE1_NATIVE_OBJ_LINK_PE_FILE_ALIGNMENT)
    let mutable rodata_file_offset = 0
    if has_rodata then {
        rodata_file_offset = next_file
        next_file += stage1_native_obj_link_align_up(
            layout.ll_rodata_size, STAGE1_NATIVE_OBJ_LINK_PE_FILE_ALIGNMENT)
    }
    let mutable data_file_offset = 0
    if has_data then {
        data_file_offset = next_file
    }
    let symbols = stage1_native_obj_link_output_symbols(
        globals, layout, text_va, rodata_va, data_va, 0, image_base)
    when stage1_emit_pe.build(
        resolved_entry, sections, stage1_emit_pe.STAGE1_EMIT_PE_SUBSYSTEM_CONSOLE,
        imports, image_base) is {
        Result.ok(value: pe) => {
            return Stage1NativeObjLinkOutput(
                nolo_image: pe.image,
                nolo_target: Stage1NativeObjLinkTarget.lolt_coff,
                nolo_image_base: image_base,
                nolo_entry: resolved_entry,
                nolo_text_address: text_rva,
                nolo_text_file_offset: text_file_offset,
                nolo_text_size: final_text_size,
                nolo_has_rodata: has_rodata,
                nolo_rodata_address: rodata_rva,
                nolo_rodata_file_offset: rodata_file_offset,
                nolo_rodata_size: layout.ll_rodata_size,
                nolo_symbols: symbols,
                nolo_relocation_count: reloc_count,
                nolo_object_count: objects.length(),
                nolo_stub_size: 0)
        }
        Result.error(problem: e) => {
            throw Stage1NativeObjLinkError.lole_pe(
                message: stage1_emit_pe.error_tag(e.kind) + ": " + e.message)
        }
    }
    throw Stage1NativeObjLinkError.lole_internal(message: "unreachable PE output")
}

// ---------------------------------------------------------------- ELF image

function stage1_native_obj_link_emit_elf(
    objects: [Stage1NativeObjLinkObject],
    globals: Stage1NativeObjLinkGlobals,
    layout: Stage1NativeObjLinkLayout,
    text_buf: Bytes,
    rodata_buf: Bytes,
    data_buf: Bytes,
    has_rodata: boolean,
    has_data: boolean,
    entry_offset: integer,
    has_init: boolean,
    init_offset: integer) -> Stage1NativeObjLinkOutput {
    let base = STAGE1_NATIVE_OBJ_LINK_ELF_BASE
    let mutable stub_size = STAGE1_NATIVE_OBJ_LINK_ELF_STUB_SIZE
    if has_init then {
        stub_size = STAGE1_NATIVE_OBJ_LINK_ELF_INIT_STUB_SIZE
    }
    let mutable phnum = 1
    if has_rodata then {
        phnum += 1
    }
    if has_data then {
        phnum += 1
    }
    let header_end = STAGE1_NATIVE_OBJ_LINK_ELF_HEADER_SIZE + phnum * 56
    let text_file_offset = stage1_native_obj_link_align_up(header_end, 16)
    let text_va = base + text_file_offset
    let final_text_size = stub_size + layout.ll_text_size
    let mutable rodata_file_offset = 0
    let mutable rodata_va = 0
    if has_rodata then {
        rodata_file_offset = stage1_native_obj_link_align_up(text_file_offset + final_text_size, 4096)
        rodata_va = base + rodata_file_offset
    }
    let mutable data_file_offset = 0
    let mutable data_va = 0
    if has_data then {
        let mutable next_off = text_file_offset + final_text_size
        if has_rodata then {
            next_off = rodata_file_offset + layout.ll_rodata_size
        }
        data_file_offset = stage1_native_obj_link_align_up(next_off, 4096)
        data_va = base + data_file_offset
    }
    let reloc_count = stage1_native_obj_link_apply_relocations(
        objects, globals, layout, true, text_buf, rodata_buf, data_buf,
        text_va, rodata_va, data_va, stub_size)

    let mutable final_text = bytes.new(final_text_size)
    if has_init then {
        // 19-byte _start stub: call init; call entry; mov edi,eax; mov eax,231; syscall.
        bytes.append(final_text, 0xE8)
        stage1_native_obj_link_append_u32(final_text, stub_size + init_offset - 5)
        bytes.append(final_text, 0xE8)
        stage1_native_obj_link_append_u32(final_text, stub_size + entry_offset - 10)
        bytes.append(final_text, 0x89)
        bytes.append(final_text, 0xC7)
        bytes.append(final_text, 0xB8)
        stage1_native_obj_link_append_u32(final_text, 231)
        bytes.append(final_text, 0x0F)
        bytes.append(final_text, 0x05)
    } else {
        // 14-byte _start stub: call rel32 entry; mov edi,eax; mov eax,60; syscall.
        bytes.append(final_text, 0xE8)
        stage1_native_obj_link_append_u32(final_text, stub_size + entry_offset - 5)
        bytes.append(final_text, 0x89)
        bytes.append(final_text, 0xC7)
        bytes.append(final_text, 0xB8)
        bytes.append(final_text, 0x3C)
        bytes.append(final_text, 0x00)
        bytes.append(final_text, 0x00)
        bytes.append(final_text, 0x00)
        bytes.append(final_text, 0x0F)
        bytes.append(final_text, 0x05)
    }
    bytes.append_bytes(final_text, text_buf)

    let mutable builder = stage1_emit_elf.new()
    when stage1_emit_elf.new_with_base(base) is {
        Result.ok(value: b) => { builder = b }
        Result.error(problem: e) => {
            throw Stage1NativeObjLinkError.lole_elf(message: stage1_emit_elf.error_text(e))
        }
    }
    when stage1_emit_elf.add_section(builder, ".text", final_text, true, false) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            throw Stage1NativeObjLinkError.lole_elf(message: stage1_emit_elf.error_text(e))
        }
    }
    if has_rodata then {
        when stage1_emit_elf.add_section(builder, ".rodata", rodata_buf, false, false) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => {
                throw Stage1NativeObjLinkError.lole_elf(message: stage1_emit_elf.error_text(e))
            }
        }
    }
    if has_data then {
        when stage1_emit_elf.add_section_aligned(builder, ".data", data_buf, false, true, 8) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => {
                throw Stage1NativeObjLinkError.lole_elf(message: stage1_emit_elf.error_text(e))
            }
        }
    }
    stage1_emit_elf.set_entry(builder, text_va)
    let symbols = stage1_native_obj_link_output_symbols(
        globals, layout, text_va, rodata_va, data_va, stub_size, 0)
    when stage1_emit_elf.build_image(builder) is {
        Result.ok(value: image) => {
            return Stage1NativeObjLinkOutput(
                nolo_image: image,
                nolo_target: Stage1NativeObjLinkTarget.lolt_elf,
                nolo_image_base: base,
                nolo_entry: text_va,
                nolo_text_address: text_va,
                nolo_text_file_offset: text_file_offset,
                nolo_text_size: final_text_size,
                nolo_has_rodata: has_rodata,
                nolo_rodata_address: rodata_va,
                nolo_rodata_file_offset: rodata_file_offset,
                nolo_rodata_size: layout.ll_rodata_size,
                nolo_symbols: symbols,
                nolo_relocation_count: reloc_count,
                nolo_object_count: objects.length(),
                nolo_stub_size: stub_size)
        }
        Result.error(problem: e) => {
            throw Stage1NativeObjLinkError.lole_elf(message: stage1_emit_elf.error_text(e))
        }
    }
    throw Stage1NativeObjLinkError.lole_internal(message: "unreachable ELF output")
}

// ---------------------------------------------------------------- link driver

function stage1_native_obj_link_target_is_elf(target: Stage1NativeObjLinkTarget) -> boolean {
    when target is {
        Stage1NativeObjLinkTarget.lolt_elf => { return true }
        _ => { return false }
    }
    return false
}

function stage1_native_obj_link_link_impl(
    objects: [Bytes],
    target: Stage1NativeObjLinkTarget,
    entry_name: string) -> Stage1NativeObjLinkOutput {
    if objects.length() == 0 then {
        throw Stage1NativeObjLinkError.lole_no_objects
    }
    let is_elf_target = stage1_native_obj_link_target_is_elf(target)
    let mutable parsed: [Stage1NativeObjLinkObject] = []
    let mutable oi = 0
    while oi < objects.length() {
        when target is {
            Stage1NativeObjLinkTarget.lolt_coff => {
                parsed.push(stage1_native_obj_link_parse_coff(objects[oi], oi))
            }
            Stage1NativeObjLinkTarget.lolt_elf => {
                parsed.push(stage1_native_obj_link_parse_elf(objects[oi], oi))
            }
        }
        oi += 1
    }
    // Collect generated PE import symbols and reject them for ELF links.
    let mutable import_names: [string] = []
    let mutable oi2 = 0
    while oi2 < parsed.length() {
        let obj2 = parsed[oi2]
        let mutable si2 = 0
        while si2 < obj2.lo_symbols.length() {
            let sym2 = obj2.lo_symbols[si2]
            if sym2.los_global and sym2.los_kind == STAGE1_NATIVE_OBJ_LINK_SEC_UNDEF then {
                if stage1_native_obj_link_is_import_prefix(sym2.los_name) then {
                    if is_elf_target then {
                        throw Stage1NativeObjLinkError.lole_unsupported_symbol(
                            object: oi2,
                            name: sym2.los_name,
                            message: "PE import symbols are only supported for COFF objects")
                    }
                    let iname = stage1_native_obj_link_import_name(sym2.los_name)
                    if iname == "" then {
                        throw Stage1NativeObjLinkError.lole_unsupported_symbol(
                            object: oi2,
                            name: sym2.los_name,
                            message: "unsupported PE import symbol (supported: GetStdHandle, WriteFile, ExitProcess, VirtualAlloc)")
                    }
                    if stage1_native_obj_link_find_name(import_names, iname) < 0 then {
                        import_names.push(iname)
                    }
                }
            }
            si2 += 1
        }
        oi2 += 1
    }
    let globals = stage1_native_obj_link_collect_globals(parsed)
    stage1_native_obj_link_check_undefined(parsed, globals)
    let mutable entry_global_index = -1
    when maps.get(globals.lg_map, entry_name) is {
        Option.some(value: idx) => { entry_global_index = idx }
        Option.none => {
            throw Stage1NativeObjLinkError.lole_missing_entry(name: entry_name)
        }
    }
    let entry_global = globals.lg_list[entry_global_index]
    if entry_global.lg_kind != STAGE1_NATIVE_OBJ_LINK_SEC_TEXT then {
        throw Stage1NativeObjLinkError.lole_invalid_entry(name: entry_name)
    }
    let layout = stage1_native_obj_link_compute_layout(parsed)
    let entry_offset = layout.ll_text_offsets[entry_global.lg_obj] + entry_global.lg_offset
    if entry_offset < 0 or entry_offset >= layout.ll_text_size then {
        throw Stage1NativeObjLinkError.lole_invalid_entry(name: entry_name)
    }
    // A defined global `__x_native_init` (from init_body) makes the linker
    // prepend/append an entry stub calling it once before the entry function.
    let mutable has_init = false
    let mutable init_offset = 0
    when maps.get(globals.lg_map, STAGE1_NATIVE_OBJ_LINK_INIT_SYMBOL) is {
        Option.some(value: idx) => {
            let g = globals.lg_list[idx]
            if g.lg_kind != STAGE1_NATIVE_OBJ_LINK_SEC_TEXT then {
                throw Stage1NativeObjLinkError.lole_invalid_entry(name: STAGE1_NATIVE_OBJ_LINK_INIT_SYMBOL)
            }
            if entry_name == STAGE1_NATIVE_OBJ_LINK_INIT_SYMBOL then {
                throw Stage1NativeObjLinkError.lole_invalid_entry(name: entry_name)
            }
            has_init = true
            init_offset = layout.ll_text_offsets[g.lg_obj] + g.lg_offset
        }
        Option.none => { }
    }
    if has_init and (init_offset < 0 or init_offset >= layout.ll_text_size) then {
        throw Stage1NativeObjLinkError.lole_invalid_entry(name: STAGE1_NATIVE_OBJ_LINK_INIT_SYMBOL)
    }
    let text_buf = stage1_native_obj_link_build_section(
        parsed, layout.ll_text_offsets, STAGE1_NATIVE_OBJ_LINK_SEC_TEXT, layout.ll_text_size)
    let rodata_buf = stage1_native_obj_link_build_section(
        parsed, layout.ll_rodata_offsets, STAGE1_NATIVE_OBJ_LINK_SEC_RODATA, layout.ll_rodata_size)
    let data_buf = stage1_native_obj_link_build_section(
        parsed, layout.ll_data_offsets, STAGE1_NATIVE_OBJ_LINK_SEC_DATA, layout.ll_data_size)
    let has_rodata = layout.ll_rodata_size > 0
    let has_data = layout.ll_data_size > 0
    when target is {
        Stage1NativeObjLinkTarget.lolt_coff => {
            return stage1_native_obj_link_emit_pe(
                parsed, globals, layout, text_buf, rodata_buf, data_buf,
                has_rodata, has_data, entry_offset, has_init, init_offset, import_names)
        }
        Stage1NativeObjLinkTarget.lolt_elf => {
            return stage1_native_obj_link_emit_elf(
                parsed, globals, layout, text_buf, rodata_buf, data_buf,
                has_rodata, has_data, entry_offset, has_init, init_offset)
        }
    }
    throw Stage1NativeObjLinkError.lole_internal(message: "unreachable target")
}

// ---------------------------------------------------------------- public API

function stage1_native_obj_link_link_objects(
    objects: [Bytes],
    target: Stage1NativeObjLinkTarget,
    entry_name: string = "main") -> Result<Stage1NativeObjLinkOutput, Stage1NativeObjLinkError> {
    try {
        return Result.ok(value: stage1_native_obj_link_link_impl(objects, target, entry_name))
    } catch e: Stage1NativeObjLinkError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1NativeObjLinkError.lole_internal(message: "unreachable link_objects"))
}

function stage1_native_obj_link_link_coff_objects(
    objects: [Bytes],
    entry_name: string = "main") -> Result<Stage1NativeObjLinkOutput, Stage1NativeObjLinkError> {
    return stage1_native_obj_link_link_objects(objects, Stage1NativeObjLinkTarget.lolt_coff, entry_name)
}

function stage1_native_obj_link_link_elf_objects(
    objects: [Bytes],
    entry_name: string = "main") -> Result<Stage1NativeObjLinkOutput, Stage1NativeObjLinkError> {
    return stage1_native_obj_link_link_objects(objects, Stage1NativeObjLinkTarget.lolt_elf, entry_name)
}
