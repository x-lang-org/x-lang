// X stage1 self-hosting compiler: relocatable object emitter for the native
// x86_64 scalar backend (module stage1_native_obj)
//
// Emits a RELOCATABLE object file from a tiny scalar Stage1XirProgram using
// the pure-X COFF writer (stage1_emit_coff) and ELF64 object writer
// (stage1_emit_elf_obj).  This module is wired into the stage1 CLI via
// `build --native --emit-obj <file>` (stage1_main_build_emit_native_obj);
// multi-object linking lives in `stage1_native_obj_link.x`.
//
// Targets:
//   - not_coff: x86_64 Windows COFF (.obj) via stage1_emit_coff
//   - not_elf:  x86_64 Linux ELF64 ET_REL (.o) via stage1_emit_elf_obj
//   - not_unknown(name): rejected with the typed error noe_unsupported_target
//
// Supported XIR subset (everything else fails with a typed
// Stage1NativeObjError; no instruction is silently miscompiled):
//   - functions with int / bool / char / float slots, any number of
//     parameters (arguments 5+ use the target's stack argument area, see ABI
//     below).  Float parameters, float return kinds and float slots/locals
//     are supported (IEEE-754 binary64 stored as raw 64-bit patterns in the
//     same 8-byte stack slots as other scalars).  Naked functions and
//     closure captures (xcapture_count != 0) are rejected.
//   - i_label, i_nop
//   - i_const_int, i_const_bool (0/1), i_const_char (code point as int64)
//   - i_const_float_bits (stores the exact 64-bit IEEE-754 pattern; -0.0,
//     infinities and NaN payloads are preserved)
//   - i_const_string (UTF-8 bytes stored in the object string pool); string
//     provenance is tracked through functions, parameters, returns, globals
//     and init_body using the same fixed-point analysis as stage1_native
//   - i_get_global / i_set_global (8-byte slots in ".data", addressed by
//     absolute relocations against local ".L.global.<index>" symbols; only
//     int/bool/char/float globals plus string-initialized globals are allowed)
//   - i_builtin: print, write_string, length, exit_program and exit (typed
//     rejection for unknown builtins and invalid argument kinds/provenance).
//     Linux targets inline the write/exit syscalls; COFF targets emit local
//     helper functions ".L.native.print" / ".L.native.write" /
//     ".L.native.exit" that call kernel32 through generated import-call
//     relocations (see Symbols/Relocations below).
//   - i_move (propagates float kind and string provenance; mixes of
//     float/non-float or string/numeric slot kinds are rejected)
//   - i_unary: "+", "-", "~", "not".  For float slots only "+" (identity) and
//     "-" (sign-bit flip via xor with 0x8000000000000000) are accepted; "~"
//     and "not" on float operands/destinations are rejected.
//   - i_binary: "+", "-", "*", "/", "%", "<<", ">>", "&", "|", "^", "and",
//     "or", "==", "!=", "<", "<=", ">", ">=" (logical and/or are bitwise
//     AND/OR on canonical 0/1 bool slots).  For float operands, only "+",
//     "-", "*", "/" (SSE2 addsd/subsd/mulsd/divsd; IEEE semantics, division
//     by zero yields inf/NaN without trapping) and the six comparisons
//     (ordered ucomisd semantics: NaN compares false for ==, <, <=, >, >= and
//     true for !=; result is canonical 0/1) are supported.  Float "%",
//     shifts, bitwise operators, and/or, char arithmetic and mixed
//     float/non-float kinds are rejected with typed errors.
//   - i_as_type: int<->float conversions only.  `as float` from int emits
//     cvtsi2sd (round-to-nearest-even); from float it is a bit copy.
//     `as integer` from float emits a range/NaN guard matching the LLVM
//     prototype (`-2^63 <= x < 2^63`, trap via inline ud2 otherwise) followed
//     by cvttsd2si (truncation toward zero); from int it is a bit copy.  Other
//     targets and mixed source/destination kinds are rejected.
//   - i_jump, i_jump_if_false, i_jump_if_true (float condition slots are
//     rejected), i_return(Some | None); falling off the end of a body returns 0
//   - i_call (internal defined functions and undefined external symbols);
//     call argument/parameter and return/destination kinds are checked
//     against the program's function signatures when available (mixed
//     float/non-float kinds are rejected)
//   - i_record_new, i_typed_field_get and i_typed_field_set for the records
//     described by program.records (mirrors stage1_native): record values are
//     heap-allocated flat objects with fixed 8-byte field offsets, carried as
//     raw pointers in non-float non-string slots; empty records allocate one
//     8-byte slot.  Field storage kinds (float bits vs i64 word) and string
//     provenance are inferred program-wide from the same fixed-point analysis
//     as stage1_native (including provenance through record fields and
//     parameters/returns/globals); record/choice instructions in init_body
//     are rejected.  When any function contains i_record_new the object also
//     emits the local heap allocator helper ".L.native.heap_alloc" (bump
//     allocator; kernel32!VirtualAlloc on COFF, inline mmap syscall on ELF)
//     and reserves a 16-byte `{ cursor, limit }` heap state at the end of
//     ".data" named by the local symbol ".L.heap_state"; the helper
//     references the heap state through absolute relocations.  Programs
//     without i_record_new emit no heap helper, no heap state and no
//     VirtualAlloc import, keeping their output byte-identical.  Untyped
//     field/member access, choices, and record/choice instructions in
//     init_body are rejected with typed errors.
//   - i_typed_string_get (inline UTF-8 scalar lookup, same semantics as
//     stage1_native: negative or out-of-range indices trap with ud2)
//   - program: globals, init_body and i_get_global/i_set_global are supported
//     (global_asm is rejected; main_name must name an existing function).
//     A program with a non-empty init_body exports a synthetic function
//     "__x_native_init" compiled from init_body with the program's global
//     kinds; the linker calls it once before main when present.  User
//     functions may not be named "__x_native_init" when init_body is
//     non-empty.  Closures, lists, maps, inline asm, channels, iterators and
//     all other XIR instructions are rejected with
//     noe_unsupported_instruction.  Globals and init_body are also validated
//     against the native backend's global-kind rules (int/bool/char/float, or
//     string initialized exclusively from string constants, matching
//     stage1_native).
//
// Code generation / ABI (identical to stage1_native for the shared subset):
//   - Slots live in an rbp frame: slot i is the 64-bit word at
//     [rbp - 8*(i+1)].  The prologue pushes rbp and subtracts
//     align16(xnslots * 8); rsp is 16-byte aligned at every call site.
//   - Integer argument registers: Windows rcx, rdx, r8, r9; Linux rdi, rsi,
//     rdx, rcx.  Arguments 5+ are passed on the stack.
//   - Windows: every call allocates a 16-byte-aligned stack area.  For calls
//     with <= 4 arguments it reserves the 32-byte Win64 shadow space (so
//     external Win64 callees are ABI-compliant; internal callees ignore it).
//     For calls with > 4 arguments it reserves align16(32 + 8*(nargs-4)) and
//     stores argument i (i >= 4) at [rsp + 32 + 8*(i-4)].  The callee reads
//     parameter i >= 4 at [rbp + 48 + 8*(i-4)].
//   - Linux (SysV): calls with <= 4 arguments do not touch rsp; calls with
//     > 4 arguments reserve align16(8*(nargs-4)) and store argument i >= 4 at
//     [rsp + 8*(i-4)].  The callee reads parameter i >= 4 at
//     [rbp + 16 + 8*(i-4)].
//   - Return value in rax; i_return(None) and fallthrough return 0.
//   - Internal float ABI: every slot is still an 8-byte stack word.  Float
//     slots store the raw IEEE-754 binary64 bit pattern and float values are
//     passed as arguments and returned as their raw 64-bit bit pattern in the
//     same integer registers/stack argument slots used for scalar arguments
//     (rax for the return value).  Generated callers and callees agree without
//     any XMM-register ABI; this is an internal ABI only and is not compatible
//     with external C/Win64/SysV float calling conventions.
//   - Float arithmetic uses SSE2 addsd/subsd/mulsd/divsd (operands transferred
//     with movq xmm, r64 / movq r64, xmm) and follows IEEE-754 semantics; float
//     division by zero produces inf/NaN without trapping.  Float unary "-"
//     flips the sign bit (xor 0x8000000000000000), preserving -0.0 and NaN
//     payloads.  Float comparisons use ucomisd and ordered predicates: NaN is
//     false for ==, <, <=, >, >= and true for !=; results are canonical 0/1.
//     i_as_type int->float emits cvtsi2sd (round-to-nearest-even); float->int
//     checks -2^63 <= d < 2^63 with ordered ucomisd against the exact double
//     bounds 0xC3E0000000000000 and 0x43E0000000000000 (NaN fails the first
//     check), branches to the same inline ud2 trap on failure, and otherwise
//     emits cvttsd2si (truncation toward zero).
//   - Integer arithmetic wraps modulo 2^64; "/" and "%" are signed 64-bit
//     truncating with inline ud2 traps for divisor 0, INT64_MIN / -1 and
//     shift counts outside 0..63, matching stage1_native.
//   - Only rax, rcx, rdx, rsi, rdi, r8, r9, r10, xmm0-xmm2 and the ABI
//     parameter registers are used as scratch (r9/r10 are used by string
//     comparisons); callee-saved registers other than rbp are untouched.
//
// Sections:
//   - ".text": machine code for all functions concatenated in program.functions
//     order, followed (when present) by "__x_native_init", then any used COFF
//     builtin helpers ".L.native.print" / ".L.native.write" /
//     ".L.native.exit", then (when the program constructs records) the local
//     heap allocator helper ".L.native.heap_alloc", with no padding; alignment
//     16.  Section number 1.
//   - ".rdata" (COFF) / ".rodata" (ELF): emitted only when the program has at
//     least one i_const_string (including strings only used in init_body);
//     alignment 8.  Contains the deduplicated string pool in first-occurrence
//     order, each entry laid out as
//     { u64 byte_length; bytes[byte_length]; zero pad to 8 bytes }.  Section
//     number is 2 when present.
//   - ".data" (COFF and ELF): emitted only when the program has at least one
//     global or constructs records; alignment 8.  Contains one 8-byte
//     zero-initialized slot per program global in declaration order (string
//     globals are pointer slots populated by init_body) followed, when the
//     program constructs records, by the 16-byte zero-initialized heap state
//     `{ cursor: u64; limit: u64 }`.  Section number is 3 when
//     ".rdata"/".rodata" is present, otherwise 2.
//   - No ".bss" section is emitted (globals and heap state live zero-initialized
//     in ".data").
//   - No .pdata/.xdata (Windows unwind), .note.GNU-stack, COMDAT, debug or
//     relocation sections other than ".rela.text" are synthesized.
//
// Symbols and naming:
//   - Every user XIR function is exported as a global/external function symbol
//     with its exact XIR name (no prefix or mangling), value = offset in
//     ".text", size = function code length (ELF; COFF symbols carry no size),
//     type function (COFF IMAGE_SYM_DTYPE_FUNCTION / ELF STT_FUNC).  main_name
//     is exported like any other function; no entry stub is synthesized.
//   - When init_body is non-empty, "__x_native_init" is exported as a global
//     function symbol with the same conventions.
//   - COFF builtin helpers ".L.native.print", ".L.native.write",
//     ".L.native.exit" and the heap allocator ".L.native.heap_alloc" are
//     emitted as local/static function symbols so linking several objects that
//     use the same builtin/records does not cause duplicate definitions.
//   - Every external call target (a call name not defined by the program) is
//     an undefined global symbol with its exact XIR name (COFF section 0,
//     external class; ELF SHN_UNDEF, STB_GLOBAL, STT_NOTYPE), deduplicated in
//     first-occurrence order.
//   - String pool symbols are local/static object symbols named ".L.str.<N>"
//     (0-based pool index), defined at the string entry offset in
//     ".rdata"/".rodata" with size equal to the padded entry size.
//   - Global storage symbols are local/static object symbols named
//     ".L.global.<N>" (0-based global index), defined at offset 8*N in
//     ".data" with size 8 (STT_OBJECT on ELF; COFF symbols carry no size) and
//     value 8*N.  They are local so independently compiled objects can each
//     define their own globals without symbol collisions.
//   - When records are constructed, the heap state symbol ".L.heap_state" is
//     a local/static object symbol at offset 8*globals.length() in ".data"
//     (size 16 on ELF; COFF symbols carry no size).  Each object using records
//     therefore has its own independent bump arena; pointers allocated by one
//     object remain valid when passed to another.
//   - COFF builtin/allocator helper code calls kernel32 through undefined
//     external symbols named ".L.imp.<Function>" (GetStdHandle, WriteFile,
//     ExitProcess, VirtualAlloc), each referenced by a REL32 relocation at
//     the disp32 field of an emitted "call qword ptr [rip + disp32]" (FF 15).
//     The PE object linker recognizes these reserved-prefix symbols and
//     synthesizes the import table; they are not general-purpose dynamic
//     imports.  ELF objects never emit import symbols (Linux builtins and the
//     allocator are inline syscalls).
//   - User symbol names (function names and call targets) must be 1..1024
//     printable ASCII characters (codes 33..126) and must not start with
//     ".L." (reserved for compiler-generated string/global/helper/import
//     symbols); violations are rejected with noe_invalid_symbol.  Global names
//     must be non-empty and unique; they are mapped to local ".L.global.<N>"
//     storage symbols and are not emitted as object symbols themselves.
//
// Relocations (text relocations are stably sorted by offset):
//   - Calls: rel32 field is emitted as four zero bytes at field offset P.
//       COFF: IMAGE_REL_AMD64_REL32 (0x0004), field value 0.  The linker
//             computes S + A - (P + 4), i.e. S - (P + 4) for A = 0.
//       ELF:  R_X86_64_PC32 (internal target) or R_X86_64_PLT32 (external
//             target) with r_addend = -4; the linker computes S + A - P.
//   - String pool address loads: emitted as "mov rax, imm64" (48 B8 + 8 zero
//     bytes); relocation targets the string's ".L.str.<N>" symbol with
//     addend 0 at the imm64 field offset P.
//       COFF: IMAGE_REL_AMD64_ADDR64 (0x0001), field value 0.  The linker
//             writes S + ImageBase + A (absolute VA).
//       ELF:  R_X86_64_64 (0x0001), r_addend = 0.  The linker writes S + A.
//     Because ELF string loads are absolute (R_X86_64_64 in .text), objects
//     are intended for non-PIE/static links or require a text relocation in
//     PIE links; this matches the requested relocation model.
//   - Global address loads/stores use the same "mov rax, imm64" form targeting
//     the local ".L.global.<N>" symbol in ".data" with addend 0 (COFF
//     IMAGE_REL_AMD64_ADDR64; ELF R_X86_64_64).  The linker resolves the
//     symbol to its final absolute address in the merged ".data" section.
//   - COFF builtin helper import calls are REL32 relocations (COFF
//     IMAGE_REL_AMD64_REL32, field value 0) against the reserved undefined
//     symbols ".L.imp.GetStdHandle" / ".L.imp.WriteFile" /
//     ".L.imp.ExitProcess" (and ".L.imp.VirtualAlloc" from the heap allocator
//     helper).  stage1_native_obj_link recognizes them and fills the disp32
//     with the import address table slot relative to the field; they are
//     never emitted by ELF objects.
//   - Heap state address loads in ".L.native.heap_alloc" are "mov r8, imm64"
//     (49 B8 + 8 zero bytes) targeting the local ".L.heap_state" symbol in
//     ".data" with addend 0 (COFF IMAGE_REL_AMD64_ADDR64; ELF R_X86_64_64).
//     Calls from i_record_new to the helper are REL32 internal call
//     relocations against ".L.native.heap_alloc" (COFF REL32; ELF PC32 with
//     addend -4).
//
// Determinism: identical program and target always produce byte-identical
// objects (no timestamps, maps or environment data are consulted).
//
// Public API (module-qualified calls use the `stage1_native_obj.` prefix):
//   stage1_native_obj_compile_program(program, target)
//       -> Result<Stage1NativeObjOutput, Stage1NativeObjError>
//   stage1_native_obj_compile_program_bytes(program, target)
//       -> Result<Bytes, Stage1NativeObjError>
//   stage1_native_obj_error_tag(err) -> string
//   stage1_native_obj_error_text(err) -> string
//   stage1_native_obj_target_name(target) -> string
//   stage1_native_obj_string_symbol(index) -> string   (".L.str.<index>")
//   stage1_native_obj_global_symbol(index) -> string   (".L.global.<index>")
//   stage1_native_obj_globals_size(program) -> integer (bytes in ".data")
//   stage1_native_obj_globals_data(program) -> Bytes   (zero-filled slots)
//   stage1_native_obj_heap_state_size() -> integer     (16 bytes)
//   stage1_native_obj_heap_state_symbol() -> string    (".L.heap_state")
//
// Output record Stage1NativeObjOutput exposes the object image plus the
// section bytes, function/string symbol tables, external symbols and text
// relocations (with target-specific relocation type and addend) for tests and
// future tooling.
//
// Error model: all validation, lowering and writer failures are reported as
// Result.error with a typed Stage1NativeObjError choice.  Error tags:
// "unsupported_target", "unsupported_program", "unsupported_function",
// "unsupported_instruction", "invalid_symbol", "lowering", "coff", "elf",
// "internal".
//
// Limitations (honest scope):
//   - One object per program; no per-function sections, COMDAT, weak symbols,
//     visibility control, symbol versioning, TLS, debug info or unwind data.
//   - Globals are limited to 8-byte scalar slots stored zero-initialized in
//     ".data"; string globals are pointer slots initialized by init_body (they
//     are not writable string storage).  There is no ".bss", no arbitrary
//     aggregate/record/list global, and no per-global alignment controls.
//   - No entry stub is synthesized in the object; the linker calls
//     "__x_native_init" once before the entry function when it is present.
//     At most one object per link may define init_body ("__x_native_init" is a
//     global symbol, so a second definition is a duplicate_symbol link error).
//   - Records are limited to the stage1_native subset: flat heap objects with
//     8-byte fields, no runtime type tags or null checks, no record globals
//     or constants (they lower to init_body record instructions and are
//     rejected), and no choices/untyped field or member access.  The heap is
//     a non-freeing bump allocator (16-byte aligned; one VirtualAlloc/mmap
//     chunk of at least 64 KiB per object arena when needed) and each object
//     carries its own heap state in ".data".  Record strings are borrowed
//     pointers; there is no string concat/slice in the object subset.
//   - Builtin helpers are emitted only for COFF (print/write_string/exit);
//     length is lowered inline on both targets.  The generated COFF helper
//     imports are restricted to kernel32 GetStdHandle, WriteFile, ExitProcess
//     and VirtualAlloc; there is no general import mechanism.
//   - Calls are lowered as written; internal argument/parameter and
//     return/destination kinds are checked against the program's function
//     signatures when available, but arity agreement remains the caller's
//     responsibility (matching stage1_native).
//   - Float support is limited to the scalar operations above (no float
//     remainder/bitwise/shift/and/or, unary ~/not, jump conditions, or
//     non-int/float `as` targets; no mixed float/non-float kinds; no external
//     float ABI).  Float globals initialized from float constants in
//     init_body are supported (8-byte bit patterns in ".data"); mixed
//     float/non-float initialization of the same global is rejected.
//   - Windows objects have no .pdata/.xdata unwind records; normal execution
//     (including kernel32 builtin helper calls) and calls work, but structured
//     exception unwinding through generated frames is not described.
//   - Names longer than 8 characters use the COFF string table (supported by
//     stage1_emit_coff); ELF names use .strtab.

module stage1_native_obj

import bytes
import strings
import stage1_xir
import stage1_emit_coff
import stage1_emit_elf_obj

// ---------------------------------------------------------------- constants

constant STAGE1_NATIVE_OBJ_SYNTH_LABEL_BASE = -4000000000
constant STAGE1_NATIVE_OBJ_SYNTH_LABEL_SPAN = 1000000

// Win64 stack geometry: 32-byte shadow space; saved rbp + return address
// place parameter index 4 at [rbp + 48].
constant STAGE1_NATIVE_OBJ_WIN64_SHADOW_SPACE = 32
constant STAGE1_NATIVE_OBJ_WIN64_STACK_PARAM_BASE = 48
// SysV (Linux) stack geometry: no shadow space; parameter index 4 at [rbp+16].
constant STAGE1_NATIVE_OBJ_SYSV_STACK_PARAM_BASE = 16

constant STAGE1_NATIVE_OBJ_TEXT_ALIGNMENT = 16
constant STAGE1_NATIVE_OBJ_RODATA_ALIGNMENT = 8
constant STAGE1_NATIVE_OBJ_TEXT_SECTION_NUMBER = 1
constant STAGE1_NATIVE_OBJ_RODATA_SECTION_NUMBER = 2
constant STAGE1_NATIVE_OBJ_MAX_SYMBOL_LENGTH = 1024
constant STAGE1_NATIVE_OBJ_STRING_SYMBOL_PREFIX = ".L.str."
constant STAGE1_NATIVE_OBJ_GLOBAL_SYMBOL_PREFIX = ".L.global."
constant STAGE1_NATIVE_OBJ_RESERVED_PREFIX = ".L."
constant STAGE1_NATIVE_OBJ_INIT_FUNCTION_NAME = "__x_native_init"
constant STAGE1_NATIVE_OBJ_HELPER_PREFIX = ".L.native."
constant STAGE1_NATIVE_OBJ_HELPER_PRINT = ".L.native.print"
constant STAGE1_NATIVE_OBJ_HELPER_WRITE = ".L.native.write"
constant STAGE1_NATIVE_OBJ_HELPER_EXIT = ".L.native.exit"
constant STAGE1_NATIVE_OBJ_HEAP_ALLOC_HELPER = ".L.native.heap_alloc"
constant STAGE1_NATIVE_OBJ_HEAP_STATE_SYMBOL = ".L.heap_state"
constant STAGE1_NATIVE_OBJ_HEAP_STATE_SIZE = 16
constant STAGE1_NATIVE_OBJ_HEAP_CHUNK_SIZE = 65536
// Import-call symbols are encoded as undefined COFF REL32 symbols named
// ".L.imp.<kernel32-func>" (reserved prefix, so user symbols cannot collide);
// the PE object linker recognizes the prefix, synthesizes kernel32 imports and
// patches the RIP-relative field against the import address table slot.
constant STAGE1_NATIVE_OBJ_IMPORT_SYMBOL_PREFIX = ".L.imp."
constant STAGE1_NATIVE_OBJ_DATA_ALIGNMENT = 8

// Dynamic slot type classes used for float-kind validation and propagation,
// matching stage1_native.  The initial value is derived from the static
// Stage1XirScalarKind metadata; instructions then refine unknown slots
// (important for hand-built XIR and for float constants).
constant STAGE1_NATIVE_OBJ_SLOT_TYPE_UNKNOWN = 0
constant STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT = 1
constant STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT = 2

// Exact double bit patterns for the float->int range guard (-2^63 and 2^63).
constant STAGE1_NATIVE_OBJ_F64_NEG_2_63_BITS = -4332462841530417152
constant STAGE1_NATIVE_OBJ_F64_POS_2_63_BITS = 4890909195324358656

// ---------------------------------------------------------------- public types

choice Stage1NativeObjTarget {
    not_coff,
    not_elf,
    not_unknown(name: string),
}

choice Stage1NativeObjRelocKind {
    nork_call_internal,
    nork_call_external,
    nork_string_address,
    nork_global_address,
    nork_pe_import_call,
    nork_heap_state_address,
}

choice Stage1NativeObjError {
    noe_unsupported_target(target: string),
    noe_unsupported_program(message: string),
    noe_unsupported_function(func: string, message: string),
    noe_unsupported_instruction(func: string, message: string),
    noe_invalid_symbol(kind: string, name: string, message: string),
    noe_lowering_error(func: string, message: string),
    noe_coff_error(message: string),
    noe_elf_error(message: string),
    noe_internal_error(message: string),
}

record Stage1NativeObjFunction {
    nof_name: string,
    nof_symbol: string,
    nof_offset: integer,
    nof_size: integer,
    nof_frame_size: integer,
}

record Stage1NativeObjString {
    nos_symbol: string,
    nos_index: integer,
    nos_offset: integer,
    nos_size: integer,
}

record Stage1NativeObjTextReloc {
    ntr_offset: integer,
    ntr_symbol: string,
    ntr_kind: Stage1NativeObjRelocKind,
    ntr_string_index: integer,
    ntr_type: integer,
    ntr_addend: integer,
}

record Stage1NativeObjOutput {
    no_image: Bytes,
    no_target: Stage1NativeObjTarget,
    no_text: Bytes,
    no_rodata: Bytes,
    no_has_rodata: boolean,
    no_functions: [Stage1NativeObjFunction],
    no_strings: [Stage1NativeObjString],
    no_external_symbols: [string],
    no_text_relocations: [Stage1NativeObjTextReloc],
    no_main_symbol: string,
    no_main_offset: integer,
    no_relocation_count: integer,
}

// ---------------------------------------------------------------- internal types

record Stage1NativeObjLabel {
    nol_label: integer,
    nol_offset: integer,
}

record Stage1NativeObjFixup {
    nofx_offset: integer,
    nofx_label: integer,
}

record Stage1NativeObjLocalReloc {
    nolr_offset: integer,
    nolr_symbol: string,
    nolr_kind: Stage1NativeObjRelocKind,
    nolr_string_index: integer,
}

// Function signature metadata used to validate internal call argument and
// return kinds (float vs non-float) while lowering a program.
record Stage1NativeObjFuncSig {
    nofs_name: string,
    nofs_param_kinds: [Stage1XirScalarKind],
    nofs_ret_kind: Stage1XirScalarKind,
    nofs_param_strings: [boolean],
    nofs_ret_is_string: boolean,
}

record Stage1NativeObjStringSigs {
    noss_param_strings: [boolean],
    noss_ret_strings: [boolean],
    // Flat array over program.records fields (records in metadata order,
    // fields in rm_fields order): true when a record field carries a string.
    noss_record_field_strings: [boolean],
}

// Inferred storage kind of one record field, collected across every use in
// the program (float bits vs shared i64 word), mirroring stage1_native.
record Stage1NativeObjRecordFieldKind {
    norf_record_id: integer,
    norf_index: integer,
    norf_bits: integer,
}

record Stage1NativeObjBuilder {
    nob_out: Bytes,
    nob_labels: [Stage1NativeObjLabel],
    nob_fixups: [Stage1NativeObjFixup],
    nob_target: Stage1NativeObjTarget,
    nob_nslots: integer,
    nob_func: string,
    nob_string_table: [string],
    nob_string_offsets: [integer],
    nob_kinds: [Stage1XirScalarKind],
    nob_string_slots: [boolean],
    nob_slot_types: [integer],
    nob_relocs: [Stage1NativeObjLocalReloc],
    nob_synth_next: integer,
    nob_defined_functions: [string],
    nob_ret_kind: Stage1XirScalarKind,
    nob_sigs: [Stage1NativeObjFuncSig],
    nob_globals: [string],
    nob_global_is_string: [boolean],
    nob_global_kinds: [Stage1XirScalarKind],
    nob_records: [Stage1XirRecordMeta],
    nob_record_field_kinds: [Stage1NativeObjRecordFieldKind],
    nob_record_field_strings: [boolean],
    nob_in_init_body: boolean,
}

record Stage1NativeObjBuiltFunction {
    nobf_name: string,
    nobf_code: Bytes,
    nobf_frame_size: integer,
    nobf_relocs: [Stage1NativeObjLocalReloc],
}

record Stage1NativeObjFunctionPlan {
    nofp_name: string,
    nofp_offset: integer,
    nofp_size: integer,
    nofp_frame_size: integer,
}

// ---------------------------------------------------------------- errors

function stage1_native_obj_fail_unsupported_program(message: string) {
    throw Stage1NativeObjError.noe_unsupported_program(message: message)
}

function stage1_native_obj_fail_unsupported_function(func_name: string, message: string) {
    throw Stage1NativeObjError.noe_unsupported_function(func: func_name, message: message)
}

function stage1_native_obj_fail_unsupported_instruction(func_name: string, message: string) {
    throw Stage1NativeObjError.noe_unsupported_instruction(func: func_name, message: message)
}

function stage1_native_obj_fail_invalid_symbol(kind: string, name: string, message: string) {
    throw Stage1NativeObjError.noe_invalid_symbol(kind: kind, name: name, message: message)
}

function stage1_native_obj_fail_lowering(func_name: string, message: string) {
    throw Stage1NativeObjError.noe_lowering_error(func: func_name, message: message)
}

function stage1_native_obj_fail_internal(message: string) {
    throw Stage1NativeObjError.noe_internal_error(message: message)
}

function stage1_native_obj_error_tag(err: Stage1NativeObjError) -> string {
    when err is {
        Stage1NativeObjError.noe_unsupported_target(target: _) => { return "unsupported_target" }
        Stage1NativeObjError.noe_unsupported_program(message: _) => { return "unsupported_program" }
        Stage1NativeObjError.noe_unsupported_function(func: _, message: _) => { return "unsupported_function" }
        Stage1NativeObjError.noe_unsupported_instruction(func: _, message: _) => { return "unsupported_instruction" }
        Stage1NativeObjError.noe_invalid_symbol(kind: _, name: _, message: _) => { return "invalid_symbol" }
        Stage1NativeObjError.noe_lowering_error(func: _, message: _) => { return "lowering" }
        Stage1NativeObjError.noe_coff_error(message: _) => { return "coff" }
        Stage1NativeObjError.noe_elf_error(message: _) => { return "elf" }
        Stage1NativeObjError.noe_internal_error(message: _) => { return "internal" }
    }
    return "unknown"
}

function stage1_native_obj_error_text(err: Stage1NativeObjError) -> string {
    when err is {
        Stage1NativeObjError.noe_unsupported_target(target: target) => {
            return "unsupported native object target `" + target + "` (supported: coff, elf)"
        }
        Stage1NativeObjError.noe_unsupported_program(message: message) => {
            return "unsupported program: " + message
        }
        Stage1NativeObjError.noe_unsupported_function(func: func_name, message: message) => {
            return "unsupported function `" + func_name + "`: " + message
        }
        Stage1NativeObjError.noe_unsupported_instruction(func: func_name, message: message) => {
            return "unsupported instruction in function `" + func_name + "`: " + message
        }
        Stage1NativeObjError.noe_invalid_symbol(kind: kind, name: name, message: message) => {
            return "invalid " + kind + " symbol `" + name + "`: " + message
        }
        Stage1NativeObjError.noe_lowering_error(func: func_name, message: message) => {
            return "native object lowering error in function `" + func_name + "`: " + message
        }
        Stage1NativeObjError.noe_coff_error(message: message) => {
            return "COFF object: " + message
        }
        Stage1NativeObjError.noe_elf_error(message: message) => {
            return "ELF object: " + message
        }
        Stage1NativeObjError.noe_internal_error(message: message) => {
            return "internal native object error: " + message
        }
    }
    return "unknown native object error"
}

// ---------------------------------------------------------------- target helpers

function stage1_native_obj_target_is_elf(target: Stage1NativeObjTarget) -> boolean {
    when target is {
        Stage1NativeObjTarget.not_elf => { return true }
        _ => { return false }
    }
    return false
}

function stage1_native_obj_target_name(target: Stage1NativeObjTarget) -> string {
    when target is {
        Stage1NativeObjTarget.not_coff => { return "coff" }
        Stage1NativeObjTarget.not_elf => { return "elf" }
        Stage1NativeObjTarget.not_unknown(name: name) => { return "unsupported:" + name }
    }
    return "unknown"
}

// Integer argument registers: Windows rcx=1, rdx=2, r8=8, r9=9;
// Linux (SysV) rdi=7, rsi=6, rdx=2, rcx=1.
function stage1_native_obj_param_reg(target: Stage1NativeObjTarget, index: integer) -> integer {
    if stage1_native_obj_target_is_elf(target) then {
        if index == 0 then { return 7 }
        if index == 1 then { return 6 }
        if index == 2 then { return 2 }
        if index == 3 then { return 1 }
        return -1
    }
    if index == 0 then { return 1 }
    if index == 1 then { return 2 }
    if index == 2 then { return 8 }
    if index == 3 then { return 9 }
    return -1
}

// ---------------------------------------------------------------- name helpers

function stage1_native_obj_string_symbol(index: integer) -> string {
    return STAGE1_NATIVE_OBJ_STRING_SYMBOL_PREFIX + string(index)
}

function stage1_native_obj_global_symbol(index: integer) -> string {
    return STAGE1_NATIVE_OBJ_GLOBAL_SYMBOL_PREFIX + string(index)
}

function stage1_native_obj_globals_size(program: Stage1XirProgram) -> integer {
    return program.globals.length() * 8
}

function stage1_native_obj_globals_data(program: Stage1XirProgram) -> Bytes {
    let size = stage1_native_obj_globals_size(program)
    let mutable out = bytes.new()
    let mutable i = 0
    while i < size {
        bytes.append(out, 0)
        i += 1
    }
    return out
}

function stage1_native_obj_heap_state_size() -> integer {
    return STAGE1_NATIVE_OBJ_HEAP_STATE_SIZE
}

function stage1_native_obj_heap_state_symbol() -> string {
    return STAGE1_NATIVE_OBJ_HEAP_STATE_SYMBOL
}

function stage1_native_obj_check_user_symbol(kind: string, name: string) {
    if name.length() == 0 or name.length() > STAGE1_NATIVE_OBJ_MAX_SYMBOL_LENGTH then {
        stage1_native_obj_fail_invalid_symbol(kind, name,
            "name must be 1.." + string(STAGE1_NATIVE_OBJ_MAX_SYMBOL_LENGTH) + " printable ASCII characters")
    }
    let mutable i = 0
    while i < name.length() {
        let code = name[i] as integer
        if code < 33 or code > 126 then {
            stage1_native_obj_fail_invalid_symbol(kind, name,
                "name must contain only printable ASCII characters (codes 33..126)")
        }
        i += 1
    }
    if strings.starts_with(name, STAGE1_NATIVE_OBJ_RESERVED_PREFIX) then {
        stage1_native_obj_fail_invalid_symbol(kind, name,
            "the `.L.` prefix is reserved for compiler-generated string symbols")
    }
}

// ---------------------------------------------------------------- small helpers

function stage1_native_obj_kind_at(kinds: [Stage1XirScalarKind], slot: integer) -> Stage1XirScalarKind {
    if slot >= 0 and slot < kinds.length() then {
        return kinds[slot]
    }
    return Stage1XirScalarKind.sk_unknown
}

function stage1_native_obj_kind_is_float(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_float => { return true }
        _ => { return false }
    }
    return false
}

function stage1_native_obj_kind_is_char(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_char => { return true }
        _ => { return false }
    }
    return false
}

function stage1_native_obj_kind_is_unknown(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return true }
        _ => { return false }
    }
    return false
}

// Global kinds allowed in the native object backend: int/bool/char/float
// always, sk_unknown only when init_body initializes the global from a string
// constant and never from a non-string value (matches stage1_native).
function stage1_native_obj_global_kind_allowed(kind: Stage1XirScalarKind, is_string: boolean, has_nonstring: boolean) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_int => { return true }
        Stage1XirScalarKind.sk_bool => { return true }
        Stage1XirScalarKind.sk_char => { return true }
        Stage1XirScalarKind.sk_float => { return true }
        Stage1XirScalarKind.sk_unknown => { return is_string and not has_nonstring }
    }
    return false
}

function stage1_native_obj_global_kind_at(kinds: [Stage1XirScalarKind], index: integer) -> Stage1XirScalarKind {
    return stage1_native_obj_kind_at(kinds, index)
}

function stage1_native_obj_global_is_string_at(arr: [boolean], index: integer) -> boolean {
    if index >= 0 and index < arr.length() then {
        return arr[index]
    }
    return false
}

// Known non-float scalar kinds.  sk_unknown stays lenient (hand-built XIR
// fixtures use unknown slot kinds).
function stage1_native_obj_kind_is_known_nonfloat(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_int => { return true }
        Stage1XirScalarKind.sk_bool => { return true }
        Stage1XirScalarKind.sk_char => { return true }
        _ => { return false }
    }
    return false
}

function stage1_native_obj_kind_is_known_value(kind: Stage1XirScalarKind) -> boolean {
    if stage1_native_obj_kind_is_float(kind) then {
        return true
    }
    return stage1_native_obj_kind_is_known_nonfloat(kind)
}

function stage1_native_obj_kind_allows_integer(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return true }
        Stage1XirScalarKind.sk_int => { return true }
        _ => { return false }
    }
    return false
}

function stage1_native_obj_kind_label(kind: Stage1XirScalarKind) -> string {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return "unknown" }
        Stage1XirScalarKind.sk_int => { return "int" }
        Stage1XirScalarKind.sk_float => { return "float" }
        Stage1XirScalarKind.sk_bool => { return "bool" }
        Stage1XirScalarKind.sk_char => { return "char" }
    }
    return "unknown"
}

function stage1_native_obj_slot_is_string(slots: [boolean], slot: integer) -> boolean {
    if slot >= 0 and slot < slots.length() then {
        return slots[slot]
    }
    return false
}

function stage1_native_obj_slot_set_string(mutable slots: [boolean], slot: integer, value: boolean) {
    if slot >= 0 and slot < slots.length() then {
        slots[slot] = value
    }
}

// Initializes dynamic slot type classes from the static slot kinds.  Slots
// without a static kind start as unknown; instructions refine them.
function stage1_native_obj_slot_types_init(nslots: integer, kinds: [Stage1XirScalarKind]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < nslots {
        let kind = stage1_native_obj_kind_at(kinds, i)
        let mutable t = STAGE1_NATIVE_OBJ_SLOT_TYPE_UNKNOWN
        if stage1_native_obj_kind_is_float(kind) then {
            t = STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT
        } else if stage1_native_obj_kind_is_known_nonfloat(kind) then {
            t = STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT
        }
        out.push(t)
        i += 1
    }
    return out
}

function stage1_native_obj_slot_type_at(b: Stage1NativeObjBuilder, slot: integer) -> integer {
    if slot >= 0 and slot < b.nob_slot_types.length() then {
        return b.nob_slot_types[slot]
    }
    return STAGE1_NATIVE_OBJ_SLOT_TYPE_UNKNOWN
}

function stage1_native_obj_slot_set_type(mutable b: Stage1NativeObjBuilder, slot: integer, value: integer) {
    if slot >= 0 and slot < b.nob_slot_types.length() then {
        b.nob_slot_types[slot] = value
    }
}

// Human-readable slot kind for diagnostics: string provenance wins, otherwise
// the static slot kind label (unknown when metadata is absent).
function stage1_native_obj_slot_kind_text(b: Stage1NativeObjBuilder, slot: integer) -> string {
    if stage1_native_obj_slot_is_string(b.nob_string_slots, slot) then {
        return "string"
    }
    return stage1_native_obj_kind_label(stage1_native_obj_kind_at(b.nob_kinds, slot))
}

function stage1_native_obj_find_sig(sigs: [Stage1NativeObjFuncSig], name: string) -> integer {
    let mutable i = 0
    while i < sigs.length() {
        if sigs[i].nofs_name == name then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_native_obj_bool_int(value: boolean) -> integer {
    if value then {
        return 1
    }
    return 0
}

function stage1_native_obj_bool_slots(n: integer) -> [boolean] {
    let mutable out: [boolean] = []
    while out.length() < n {
        out.push(false)
    }
    return out
}

function stage1_native_obj_contains_name(names: [string], name: string) -> boolean {
    let mutable i = 0
    while i < names.length() {
        if names[i] == name then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_native_obj_find_name(names: [string], name: string) -> integer {
    let mutable i = 0
    while i < names.length() {
        if names[i] == name then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_native_obj_find_string(string_table: [string], text: string) -> integer {
    let mutable i = 0
    while i < string_table.length() {
        if string_table[i] == text then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_native_obj_align16(value: integer) -> integer {
    return ((value + 15) / 16) * 16
}

// ---------------------------------------------------------------- string pool

function stage1_native_obj_string_offsets(string_table: [string]) -> [integer] {
    let mutable offsets: [integer] = []
    let mutable offset = 0
    let mutable i = 0
    while i < string_table.length() {
        offsets.push(offset)
        let data = bytes.from_string(string_table[i])
        let raw = 8 + bytes.length(data)
        let aligned = ((raw + 7) / 8) * 8
        offset += aligned
        i += 1
    }
    return offsets
}

function stage1_native_obj_string_pool_bytes(string_table: [string]) -> Bytes {
    let mutable out = bytes.new(64)
    let mutable i = 0
    while i < string_table.length() {
        let data = bytes.from_string(string_table[i])
        let length = bytes.length(data)
        let mutable shift = 0
        while shift < 8 {
            bytes.append(out, (length >> (shift * 8)) & 255)
            shift += 1
        }
        bytes.append_bytes(out, data)
        let raw = 8 + length
        let aligned = ((raw + 7) / 8) * 8
        let mutable pad = raw
        while pad < aligned {
            bytes.append(out, 0)
            pad += 1
        }
        i += 1
    }
    return out
}

function stage1_native_obj_string_entry_size(offsets: [integer], pool_length: integer, index: integer) -> integer {
    if index + 1 < offsets.length() then {
        return offsets[index + 1] - offsets[index]
    }
    return pool_length - offsets[index]
}

function stage1_native_obj_collect_strings(program: Stage1XirProgram) -> [string] {
    let mutable result: [string] = []
    let mutable fi = 0
    while fi < program.functions.length() {
        let body = program.functions[fi].xbody
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_const_string(payload: p) => {
                    if stage1_native_obj_find_string(result, p.text) < 0 then {
                        result.push(p.text)
                    }
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    let body_init = program.init_body
    let mutable bi = 0
    while bi < body_init.length() {
        when body_init[bi] is {
            Stage1XirInstr.i_const_string(payload: p) => {
                if stage1_native_obj_find_string(result, p.text) < 0 then {
                    result.push(p.text)
                }
            }
            _ => { }
        }
        bi += 1
    }
    return result
}

// Dataflow over program.init_body: returns parallel arrays (is_string,
// has_nonstring) indexed by global.  A global assigned from a const_string
// slot (directly, via i_move or another string global) is marked string; any
// other i_set_global marks has_nonstring.
function stage1_native_obj_analyze_init_globals(program: Stage1XirProgram) -> ([boolean], [boolean]) {
    let n = program.globals.length()
    let mutable is_string: [boolean] = []
    let mutable has_nonstring: [boolean] = []
    let mutable i = 0
    while i < n {
        is_string.push(false)
        has_nonstring.push(false)
        i += 1
    }
    let mutable nslots = program.init_slots
    if nslots < 1 then {
        nslots = 1
    }
    let mutable slots: [boolean] = []
    i = 0
    while i < nslots {
        slots.push(false)
        i += 1
    }
    let body = program.init_body
    let mutable bi = 0
    while bi < body.length() {
        when body[bi] is {
            Stage1XirInstr.i_const_string(payload: p) => {
                stage1_native_obj_slot_set_string(slots, p.dst, true)
            }
            Stage1XirInstr.i_move(payload: p) => {
                stage1_native_obj_slot_set_string(slots, p.dst, stage1_native_obj_slot_is_string(slots, p.src))
            }
            Stage1XirInstr.i_get_global(payload: p) => {
                let gi = stage1_native_obj_find_string(program.globals, p.name)
                let mutable v = false
                if gi >= 0 and gi < is_string.length() then {
                    v = is_string[gi]
                }
                stage1_native_obj_slot_set_string(slots, p.dst, v)
            }
            Stage1XirInstr.i_set_global(payload: p) => {
                let gi = stage1_native_obj_find_string(program.globals, p.name)
                if gi >= 0 and gi < is_string.length() then {
                    if stage1_native_obj_slot_is_string(slots, p.src) then {
                        is_string[gi] = true
                    } else {
                        has_nonstring[gi] = true
                    }
                }
            }
            Stage1XirInstr.i_const_int(payload: p) => {
                stage1_native_obj_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_const_bool(payload: p) => {
                stage1_native_obj_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_const_char(payload: p) => {
                stage1_native_obj_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_const_float_bits(payload: p) => {
                stage1_native_obj_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_const_unit(dst: d) => {
                stage1_native_obj_slot_set_string(slots, d, false)
            }
            Stage1XirInstr.i_const_none(dst: d) => {
                stage1_native_obj_slot_set_string(slots, d, false)
            }
            Stage1XirInstr.i_unary(payload: p) => {
                stage1_native_obj_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_binary(payload: p) => {
                stage1_native_obj_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_as_type(payload: p) => {
                stage1_native_obj_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_call(payload: p) => {
                stage1_native_obj_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_builtin(payload: p) => {
                stage1_native_obj_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_typed_string_get(payload: p) => {
                stage1_native_obj_slot_set_string(slots, p.dst, false)
            }
            _ => { }
        }
        bi += 1
    }
    return (is_string, has_nonstring)
}

// ---------------------------------------------------------------- record analysis

// True for every XIR instruction that mentions record/choice metadata.  Used
// to reject record/choice instructions in init_body (constant initializers)
// before record metadata validation, matching stage1_native.
function stage1_native_obj_instr_is_record_like(instr: Stage1XirInstr) -> boolean {
    when instr is {
        Stage1XirInstr.i_record_new(payload: _p) => { return true }
        Stage1XirInstr.i_typed_field_get(payload: _p) => { return true }
        Stage1XirInstr.i_typed_field_set(payload: _p) => { return true }
        Stage1XirInstr.i_field_get(payload: _p) => { return true }
        Stage1XirInstr.i_field_set(payload: _p) => { return true }
        Stage1XirInstr.i_member_get(payload: _p) => { return true }
        Stage1XirInstr.i_member_set(payload: _p) => { return true }
        Stage1XirInstr.i_choice_new(payload: _p) => { return true }
        Stage1XirInstr.i_choice_test(payload: _p) => { return true }
        _ => { return false }
    }
    return false
}

function stage1_native_obj_find_record(records: [Stage1XirRecordMeta], record_id: integer) -> integer {
    let mutable i = 0
    while i < records.length() {
        if records[i].rm_id == record_id then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_native_obj_validate_record_meta(records: [Stage1XirRecordMeta]) {
    let mutable i = 0
    while i < records.length() {
        let rm = records[i]
        if rm.rm_id < 0 then {
            stage1_native_obj_fail_unsupported_program(
                "record metadata at index " + string(i) + " has negative id " + string(rm.rm_id))
        }
        if rm.rm_name.length() == 0 then {
            stage1_native_obj_fail_unsupported_program(
                "record metadata at index " + string(i) + " has an empty name")
        }
        let mutable j = 0
        while j < i {
            if records[j].rm_id == rm.rm_id then {
                stage1_native_obj_fail_unsupported_program(
                    "duplicate record id " + string(rm.rm_id) + " (records '"
                        + records[j].rm_name + "' and '" + rm.rm_name + "')")
            }
            if records[j].rm_name == rm.rm_name then {
                stage1_native_obj_fail_unsupported_program(
                    "duplicate record name '" + rm.rm_name + "' (indices " + string(j)
                        + " and " + string(i) + ")")
            }
            j += 1
        }
        let mutable fi = 0
        while fi < rm.rm_fields.length() {
            let mutable fj = 0
            while fj < fi {
                if rm.rm_fields[fj] == rm.rm_fields[fi] then {
                    stage1_native_obj_fail_unsupported_program(
                        "record '" + rm.rm_name + "' has duplicate field name '"
                            + rm.rm_fields[fi] + "' (indices " + string(fj) + " and "
                            + string(fi) + ")")
                }
                fj += 1
            }
            fi += 1
        }
        i += 1
    }
}

function stage1_native_obj_record_field_count(records: [Stage1XirRecordMeta]) -> integer {
    let mutable total = 0
    let mutable i = 0
    while i < records.length() {
        total += records[i].rm_fields.length()
        i += 1
    }
    return total
}

// Flat index into a per-record-field array (records in metadata order, fields
// in rm_fields order).  Returns -1 when the record id or field index is
// unknown (callers validate metadata separately).
function stage1_native_obj_record_field_flat_index(records: [Stage1XirRecordMeta], record_id: integer, index: integer) -> integer {
    let mutable base = 0
    let mutable i = 0
    while i < records.length() {
        if records[i].rm_id == record_id then {
            if index < 0 or index >= records[i].rm_fields.length() then {
                return -1
            }
            return base + index
        }
        base += records[i].rm_fields.length()
        i += 1
    }
    return -1
}

function stage1_native_obj_record_field_is_string(records: [Stage1XirRecordMeta], field_strings: [boolean], record_id: integer, index: integer) -> boolean {
    let flat = stage1_native_obj_record_field_flat_index(records, record_id, index)
    if flat >= 0 and flat < field_strings.length() then {
        return field_strings[flat]
    }
    return false
}

function stage1_native_obj_record_kind_bits(kind: Stage1XirScalarKind) -> integer {
    when kind is {
        Stage1XirScalarKind.sk_float => { return 1 }
        Stage1XirScalarKind.sk_int => { return 2 }
        Stage1XirScalarKind.sk_bool => { return 4 }
        Stage1XirScalarKind.sk_char => { return 8 }
        Stage1XirScalarKind.sk_unknown => { return 16 }
    }
    return 16
}

// A field is stored as raw float bits only when every observed use is float.
// Float mixed with non-float/unknown, or two distinct known non-float scalar
// kinds, would make one storage representation silently misread values.
function stage1_native_obj_record_field_bits_ok(bits: integer) -> boolean {
    let has_float = (bits & 1) != 0
    let mutable known_nonfloat = 0
    if (bits & 2) != 0 then { known_nonfloat += 1 }
    if (bits & 4) != 0 then { known_nonfloat += 1 }
    if (bits & 8) != 0 then { known_nonfloat += 1 }
    if has_float then {
        if (bits & 30) != 0 then {
            return false
        }
        return true
    }
    if known_nonfloat > 1 then {
        return false
    }
    return true
}

function stage1_native_obj_find_record_field_kind(
    kinds: [Stage1NativeObjRecordFieldKind],
    record_id: integer,
    index: integer) -> integer {
    let mutable i = 0
    while i < kinds.length() {
        if kinds[i].norf_record_id == record_id and kinds[i].norf_index == index then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_native_obj_record_field_is_float(
    kinds: [Stage1NativeObjRecordFieldKind],
    record_id: integer,
    index: integer) -> boolean {
    let pos = stage1_native_obj_find_record_field_kind(kinds, record_id, index)
    if pos >= 0 then {
        return kinds[pos].norf_bits == 1
    }
    return false
}

function stage1_native_obj_record_note_field(
    mutable kinds: [Stage1NativeObjRecordFieldKind],
    func_name: string,
    record_meta: Stage1XirRecordMeta,
    index: integer,
    slot_kind: Stage1XirScalarKind) {
    let bits = stage1_native_obj_record_kind_bits(slot_kind)
    let pos = stage1_native_obj_find_record_field_kind(kinds, record_meta.rm_id, index)
    if pos < 0 then {
        kinds.push(Stage1NativeObjRecordFieldKind(
            norf_record_id: record_meta.rm_id,
            norf_index: index,
            norf_bits: bits))
        return
    }
    let old_bits = kinds[pos].norf_bits
    let merged = old_bits | bits
    if not stage1_native_obj_record_field_bits_ok(merged) then {
        stage1_native_obj_fail_unsupported_instruction(func_name,
            "record '" + record_meta.rm_name + "' field '" + record_meta.rm_fields[index]
                + "' (index " + string(index) + ") mixes incompatible scalar kinds in function `"
                + func_name + "` (new use has kind " + stage1_native_obj_kind_label(slot_kind)
                + "); field values must use one storage representation (float bits or i64) across the program")
    }
    kinds[pos].norf_bits = merged
}

function stage1_native_obj_require_record(
    records: [Stage1XirRecordMeta],
    func_name: string,
    record_id: integer,
    instr_desc: string) -> Stage1XirRecordMeta {
    let ri = stage1_native_obj_find_record(records, record_id)
    if ri < 0 then {
        stage1_native_obj_fail_unsupported_instruction(func_name,
            instr_desc + " references unknown record id " + string(record_id)
                + " in function `" + func_name + "`")
    }
    return records[ri]
}

function stage1_native_obj_require_record_field(
    records: [Stage1XirRecordMeta],
    func_name: string,
    record_id: integer,
    field_index: integer,
    field_name: string,
    instr_desc: string) -> Stage1XirRecordMeta {
    let rm = stage1_native_obj_require_record(records, func_name, record_id, instr_desc)
    if field_index < 0 or field_index >= rm.rm_fields.length() then {
        stage1_native_obj_fail_unsupported_instruction(func_name,
            instr_desc + " field index " + string(field_index)
                + " is out of range for record '" + rm.rm_name + "' ("
                + string(rm.rm_fields.length()) + " field(s)) in function `" + func_name + "`")
    }
    if rm.rm_fields[field_index] != field_name then {
        stage1_native_obj_fail_unsupported_instruction(func_name,
            instr_desc + " field name '" + field_name + "' does not match record '"
                + rm.rm_name + "' field index " + string(field_index) + " ('"
                + rm.rm_fields[field_index] + "') in function `" + func_name + "`")
    }
    return rm
}

function stage1_native_obj_require_record_slot(func: Stage1XirFunc, slot: integer, desc: string) {
    if slot < 0 or slot >= func.xnslots then {
        stage1_native_obj_fail_unsupported_instruction(func.xname,
            desc + " slot t" + string(slot) + " out of range in function `"
                + func.xname + "` (slots=" + string(func.xnslots) + ")")
    }
}

// Validates record metadata and all record instructions in program functions
// and infers each field's storage kind (float bits vs i64 word) across the
// whole program, mirroring stage1_native.analyze_records.  Untouched fields
// default to i64 storage.  Unsupported record forms (untyped field/member
// access, choices) are rejected here; record/choice instructions in init_body
// are rejected separately by compile_program.
function stage1_native_obj_analyze_records(program: Stage1XirProgram) -> [Stage1NativeObjRecordFieldKind] {
    stage1_native_obj_validate_record_meta(program.records)
    let mutable kinds: [Stage1NativeObjRecordFieldKind] = []
    let mutable fi = 0
    while fi < program.functions.length() {
        let fn = program.functions[fi]
        let mutable ii = 0
        while ii < fn.xbody.length() {
            let instr = fn.xbody[ii]
            when instr is {
                Stage1XirInstr.i_record_new(payload: p) => {
                    stage1_native_obj_require_record_slot(fn, p.dst, "i_record_new dst")
                    if stage1_native_obj_kind_is_float(stage1_native_obj_kind_at(fn.xslot_kinds, p.dst)) then {
                        stage1_native_obj_fail_unsupported_instruction(fn.xname,
                            "i_record_new destination slot t" + string(p.dst)
                                + " has float kind; expected a non-float slot in function `" + fn.xname + "`")
                    }
                    let rm = stage1_native_obj_require_record(program.records, fn.xname, p.record_id, "i_record_new")
                    if p.fields.length() != rm.rm_fields.length() then {
                        stage1_native_obj_fail_unsupported_instruction(fn.xname,
                            "i_record_new for record '" + rm.rm_name + "' (#" + string(rm.rm_id)
                                + ") provides " + string(p.fields.length()) + " field value(s), expected "
                                + string(rm.rm_fields.length()) + " in function `" + fn.xname + "`")
                    }
                    let mutable j = 0
                    while j < p.fields.length() {
                        stage1_native_obj_require_record_slot(fn, p.fields[j], "i_record_new field " + string(j))
                        stage1_native_obj_record_note_field(kinds, fn.xname, rm, j,
                            stage1_native_obj_kind_at(fn.xslot_kinds, p.fields[j]))
                        j += 1
                    }
                }
                Stage1XirInstr.i_typed_field_get(payload: p) => {
                    stage1_native_obj_require_record_slot(fn, p.dst, "i_typed_field_get dst")
                    stage1_native_obj_require_record_slot(fn, p.obj, "i_typed_field_get obj")
                    if stage1_native_obj_kind_is_float(stage1_native_obj_kind_at(fn.xslot_kinds, p.obj)) then {
                        stage1_native_obj_fail_unsupported_instruction(fn.xname,
                            "i_typed_field_get record object slot t" + string(p.obj)
                                + " has float kind; expected a record pointer slot in function `" + fn.xname + "`")
                    }
                    let rm = stage1_native_obj_require_record_field(program.records, fn.xname,
                        p.record_id, p.index, p.name, "i_typed_field_get")
                    stage1_native_obj_record_note_field(kinds, fn.xname, rm, p.index,
                        stage1_native_obj_kind_at(fn.xslot_kinds, p.dst))
                }
                Stage1XirInstr.i_typed_field_set(payload: p) => {
                    stage1_native_obj_require_record_slot(fn, p.obj, "i_typed_field_set obj")
                    stage1_native_obj_require_record_slot(fn, p.value, "i_typed_field_set value")
                    if stage1_native_obj_kind_is_float(stage1_native_obj_kind_at(fn.xslot_kinds, p.obj)) then {
                        stage1_native_obj_fail_unsupported_instruction(fn.xname,
                            "i_typed_field_set record object slot t" + string(p.obj)
                                + " has float kind; expected a record pointer slot in function `" + fn.xname + "`")
                    }
                    let rm = stage1_native_obj_require_record_field(program.records, fn.xname,
                        p.record_id, p.index, p.name, "i_typed_field_set")
                    stage1_native_obj_record_note_field(kinds, fn.xname, rm, p.index,
                        stage1_native_obj_kind_at(fn.xslot_kinds, p.value))
                }
                Stage1XirInstr.i_field_get(payload: _p) => {
                    stage1_native_obj_fail_unsupported_instruction(fn.xname,
                        "untyped field access (i_field_get, used for choices/tuples or records without static type metadata) is not supported by stage1_native_obj")
                }
                Stage1XirInstr.i_field_set(payload: _p) => {
                    stage1_native_obj_fail_unsupported_instruction(fn.xname,
                        "untyped field assignment (i_field_set, used for choices/tuples or records without static type metadata) is not supported by stage1_native_obj")
                }
                Stage1XirInstr.i_member_get(payload: _p) => {
                    stage1_native_obj_fail_unsupported_instruction(fn.xname,
                        "untyped member access (i_member_get) is not supported by stage1_native_obj (use typed record field instructions)")
                }
                Stage1XirInstr.i_member_set(payload: _p) => {
                    stage1_native_obj_fail_unsupported_instruction(fn.xname,
                        "untyped member assignment (i_member_set) is not supported by stage1_native_obj (use typed record field instructions)")
                }
                Stage1XirInstr.i_choice_new(payload: _p) => {
                    stage1_native_obj_fail_unsupported_instruction(fn.xname,
                        "choice construction (i_choice_new) is not supported by stage1_native_obj")
                }
                Stage1XirInstr.i_choice_test(payload: _p) => {
                    stage1_native_obj_fail_unsupported_instruction(fn.xname,
                        "choice tests (i_choice_test) are not supported by stage1_native_obj")
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    return kinds
}

// True when any function body constructs a record (used to decide whether the
// heap allocator helper, heap state and (COFF) VirtualAlloc import are emitted).
function stage1_native_obj_program_uses_record_new(program: Stage1XirProgram) -> boolean {
    let mutable fi = 0
    while fi < program.functions.length() {
        let body = program.functions[fi].xbody
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_record_new(payload: _p) => { return true }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    return false
}

// ---------------------------------------------------------------- string provenance

function stage1_native_obj_find_xir_func_index(functions: [Stage1XirFunc], name: string) -> integer {
    let mutable i = 0
    while i < functions.length() {
        if functions[i].xname == name then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_native_obj_param_offsets(functions: [Stage1XirFunc]) -> [integer] {
    let mutable offsets: [integer] = []
    let mutable total = 0
    let mutable i = 0
    while i < functions.length() {
        offsets.push(total)
        total += functions[i].xparams.length()
        i += 1
    }
    return offsets
}

function stage1_native_obj_mark_callee_param_string(
    mutable param_strings: [boolean],
    offsets: [integer],
    functions: [Stage1XirFunc],
    ci: integer,
    ai: integer) -> boolean {
    if ci < 0 or ci >= functions.length() or ci >= offsets.length() then {
        return false
    }
    let callee = functions[ci]
    if ai < 0 or ai >= callee.xparams.length() then {
        return false
    }
    let pidx = offsets[ci] + ai
    if pidx < 0 or pidx >= param_strings.length() then {
        return false
    }
    if param_strings[pidx] then {
        return false
    }
    let pslot = callee.xparams[ai]
    if not stage1_native_obj_kind_is_unknown(stage1_native_obj_kind_at(callee.xslot_kinds, pslot)) then {
        return false
    }
    param_strings[pidx] = true
    return true
}

// One fixed-point pass over a function body: forward string provenance and a
// backward demand pass for string-required slots (mirrors stage1_native).
function stage1_native_obj_analyze_string_function(
    f: Stage1XirFunc,
    fi: integer,
    functions: [Stage1XirFunc],
    offsets: [integer],
    mutable param_strings: [boolean],
    mutable ret_strings: [boolean],
    globals: [string],
    global_is_string: [boolean],
    records: [Stage1XirRecordMeta],
    mutable field_strings: [boolean]) -> boolean {
    let mutable changed = false
    let nslots = f.xnslots
    let mutable flags: [boolean] = []
    if nslots > 0 then {
        flags = stage1_native_obj_bool_slots(nslots)
    }
    let mutable pi = 0
    while pi < f.xparams.length() {
        let pidx = offsets[fi] + pi
        if pidx >= 0 and pidx < param_strings.length() and param_strings[pidx] then {
            let slot = f.xparams[pi]
            if slot >= 0 and slot < nslots then {
                flags[slot] = true
            }
        }
        pi += 1
    }
    let body = f.xbody
    let mutable any_ret = false
    let mutable all_ret_string = true
    let mutable ii = 0
    while ii < body.length() {
        when body[ii] is {
            Stage1XirInstr.i_const_string(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = true }
            }
            Stage1XirInstr.i_move(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then {
                    let mutable v = false
                    if p.src >= 0 and p.src < nslots then { v = flags[p.src] }
                    flags[p.dst] = v
                }
            }
            Stage1XirInstr.i_get_global(payload: p) => {
                let gi = stage1_native_obj_find_string(globals, p.name)
                let mutable v = false
                if gi >= 0 and gi < global_is_string.length() then { v = global_is_string[gi] }
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = v }
            }
            Stage1XirInstr.i_call(payload: p) => {
                let ci = stage1_native_obj_find_xir_func_index(functions, p.name)
                let mutable v = false
                if ci >= 0 and ci < ret_strings.length() then { v = ret_strings[ci] }
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = v }
                if ci >= 0 then {
                    let callee = functions[ci]
                    let mutable ai = 0
                    while ai < p.args.length() and ai < callee.xparams.length() {
                        let arg_slot = p.args[ai]
                        let mutable arg_is_str = false
                        if arg_slot >= 0 and arg_slot < nslots then { arg_is_str = flags[arg_slot] }
                        if arg_is_str then {
                            if stage1_native_obj_mark_callee_param_string(param_strings, offsets, functions, ci, ai) then {
                                changed = true
                            }
                        }
                        ai += 1
                    }
                }
            }
            Stage1XirInstr.i_return(value: vopt) => {
                when vopt is {
                    Option.some(value: rslot) => {
                        any_ret = true
                        let mutable rs = false
                        if rslot >= 0 and rslot < nslots then { rs = flags[rslot] }
                        if not rs then { all_ret_string = false }
                    }
                    Option.none => { }
                }
            }
            Stage1XirInstr.i_const_int(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_const_bool(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_const_char(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_const_float_bits(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_const_unit(dst: d) => {
                if d >= 0 and d < nslots then { flags[d] = false }
            }
            Stage1XirInstr.i_const_none(dst: d) => {
                if d >= 0 and d < nslots then { flags[d] = false }
            }
            Stage1XirInstr.i_unary(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_binary(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_as_type(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_builtin(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_typed_string_get(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_record_new(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
                let mutable j = 0
                while j < p.fields.length() {
                    let flat = stage1_native_obj_record_field_flat_index(records, p.record_id, j)
                    if flat >= 0 and flat < field_strings.length() then {
                        let arg_slot = p.fields[j]
                        let mutable arg_str = false
                        if arg_slot >= 0 and arg_slot < nslots then { arg_str = flags[arg_slot] }
                        if arg_str and not field_strings[flat] then {
                            field_strings[flat] = true
                            changed = true
                        }
                    }
                    j += 1
                }
            }
            Stage1XirInstr.i_typed_field_get(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then {
                    let fstr = stage1_native_obj_record_field_is_string(records, field_strings, p.record_id, p.index)
                    flags[p.dst] = fstr
                }
            }
            Stage1XirInstr.i_typed_field_set(payload: p) => {
                let flat = stage1_native_obj_record_field_flat_index(records, p.record_id, p.index)
                if flat >= 0 and flat < field_strings.length() then {
                    let mutable vstr = false
                    if p.value >= 0 and p.value < nslots then { vstr = flags[p.value] }
                    if vstr and not field_strings[flat] then {
                        field_strings[flat] = true
                        changed = true
                    }
                }
            }
            _ => { }
        }
        ii += 1
    }
    if any_ret and all_ret_string and fi >= 0 and fi < ret_strings.length() and not ret_strings[fi] then {
        if stage1_native_obj_kind_is_unknown(f.xret_kind) then {
            ret_strings[fi] = true
            changed = true
        }
    }
    let mutable req: [boolean] = []
    if nslots > 0 then {
        req = stage1_native_obj_bool_slots(nslots)
    }
    let mutable req_changed = true
    let mutable guard = 0
    while req_changed and guard < 100000 {
        req_changed = false
        guard += 1
        let mutable ri = body.length() - 1
        while ri >= 0 {
            when body[ri] is {
                Stage1XirInstr.i_move(payload: p) => {
                    if p.dst >= 0 and p.dst < nslots and p.src >= 0 and p.src < nslots then {
                        if req[p.dst] and not req[p.src] then {
                            req[p.src] = true
                            req_changed = true
                        }
                    }
                }
                Stage1XirInstr.i_builtin(payload: p) => {
                    if p.name == "print" or p.name == "write_string" or p.name == "length" then {
                        if p.args.length() >= 1 then {
                            let a = p.args[0]
                            if a >= 0 and a < nslots and not req[a] then {
                                req[a] = true
                                req_changed = true
                            }
                        }
                    }
                }
                Stage1XirInstr.i_typed_string_get(payload: p) => {
                    if p.obj >= 0 and p.obj < nslots and not req[p.obj] then {
                        req[p.obj] = true
                        req_changed = true
                    }
                }
                Stage1XirInstr.i_binary(payload: p) => {
                    let is_cmp = p.op == "==" or p.op == "!=" or p.op == "<" or p.op == "<=" or p.op == ">" or p.op == ">="
                    if is_cmp and p.left >= 0 and p.left < nslots and p.right >= 0 and p.right < nslots then {
                        let ls = flags[p.left] or req[p.left]
                        let rs = flags[p.right] or req[p.right]
                        if ls and not rs and not req[p.right] then {
                            req[p.right] = true
                            req_changed = true
                        }
                        if rs and not ls and not req[p.left] then {
                            req[p.left] = true
                            req_changed = true
                        }
                    }
                }
                Stage1XirInstr.i_set_global(payload: p) => {
                    let gi = stage1_native_obj_find_string(globals, p.name)
                    let mutable gs = false
                    if gi >= 0 and gi < global_is_string.length() then { gs = global_is_string[gi] }
                    if gs and p.src >= 0 and p.src < nslots and not req[p.src] then {
                        req[p.src] = true
                        req_changed = true
                    }
                }
                Stage1XirInstr.i_call(payload: p) => {
                    let ci = stage1_native_obj_find_xir_func_index(functions, p.name)
                    if ci >= 0 and ci < functions.length() and ci < offsets.length() then {
                        let callee = functions[ci]
                        let mutable ai = 0
                        while ai < p.args.length() and ai < callee.xparams.length() {
                            let pidx = offsets[ci] + ai
                            let mutable pstr = false
                            if pidx >= 0 and pidx < param_strings.length() then { pstr = param_strings[pidx] }
                            if pstr then {
                                let a = p.args[ai]
                                if a >= 0 and a < nslots and not req[a] then {
                                    req[a] = true
                                    req_changed = true
                                }
                            }
                            ai += 1
                        }
                    }
                }
                Stage1XirInstr.i_return(value: vopt) => {
                    when vopt is {
                        Option.some(value: rslot) => {
                            let mutable rstr = false
                            if fi >= 0 and fi < ret_strings.length() then { rstr = ret_strings[fi] }
                            if rstr and rslot >= 0 and rslot < nslots and not req[rslot] then {
                                req[rslot] = true
                                req_changed = true
                            }
                        }
                        Option.none => { }
                    }
                }
                Stage1XirInstr.i_record_new(payload: p) => {
                    let mutable j = 0
                    while j < p.fields.length() {
                        let flat = stage1_native_obj_record_field_flat_index(records, p.record_id, j)
                        if flat >= 0 and flat < field_strings.length() and field_strings[flat] then {
                            let a = p.fields[j]
                            if a >= 0 and a < nslots and not req[a] then {
                                req[a] = true
                                req_changed = true
                            }
                        }
                        j += 1
                    }
                }
                Stage1XirInstr.i_typed_field_get(payload: p) => {
                    if p.dst >= 0 and p.dst < nslots and req[p.dst] then {
                        let flat = stage1_native_obj_record_field_flat_index(records, p.record_id, p.index)
                        if flat >= 0 and flat < field_strings.length() and not field_strings[flat] then {
                            field_strings[flat] = true
                            changed = true
                            req_changed = true
                        }
                    }
                }
                Stage1XirInstr.i_typed_field_set(payload: p) => {
                    let flat = stage1_native_obj_record_field_flat_index(records, p.record_id, p.index)
                    if flat >= 0 and flat < field_strings.length() and field_strings[flat] then {
                        let v = p.value
                        if v >= 0 and v < nslots and not req[v] then {
                            req[v] = true
                            req_changed = true
                        }
                    }
                }
                _ => { }
            }
            ri -= 1
        }
    }
    let mutable pi2 = 0
    while pi2 < f.xparams.length() {
        let pslot = f.xparams[pi2]
        let pidx = offsets[fi] + pi2
        let mutable demanded = false
        if pslot >= 0 and pslot < nslots then { demanded = req[pslot] }
        if demanded and pidx >= 0 and pidx < param_strings.length() and not param_strings[pidx] then {
            if stage1_native_obj_kind_is_unknown(stage1_native_obj_kind_at(f.xslot_kinds, pslot)) then {
                param_strings[pidx] = true
                changed = true
            }
        }
        pi2 += 1
    }
    return changed
}

function stage1_native_obj_analyze_string_init_body(
    init_body: [Stage1XirInstr],
    init_slots: integer,
    functions: [Stage1XirFunc],
    offsets: [integer],
    mutable param_strings: [boolean],
    ret_strings: [boolean],
    globals: [string],
    global_is_string: [boolean]) -> boolean {
    let mutable changed = false
    let mutable nslots = init_slots
    if nslots < 0 then { nslots = 0 }
    let mutable flags: [boolean] = []
    if nslots > 0 then {
        flags = stage1_native_obj_bool_slots(nslots)
    }
    let mutable ii = 0
    while ii < init_body.length() {
        when init_body[ii] is {
            Stage1XirInstr.i_const_string(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = true }
            }
            Stage1XirInstr.i_move(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then {
                    let mutable v = false
                    if p.src >= 0 and p.src < nslots then { v = flags[p.src] }
                    flags[p.dst] = v
                }
            }
            Stage1XirInstr.i_get_global(payload: p) => {
                let gi = stage1_native_obj_find_string(globals, p.name)
                let mutable v = false
                if gi >= 0 and gi < global_is_string.length() then { v = global_is_string[gi] }
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = v }
            }
            Stage1XirInstr.i_call(payload: p) => {
                let ci = stage1_native_obj_find_xir_func_index(functions, p.name)
                let mutable v = false
                if ci >= 0 and ci < ret_strings.length() then { v = ret_strings[ci] }
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = v }
                if ci >= 0 then {
                    let callee = functions[ci]
                    let mutable ai = 0
                    while ai < p.args.length() and ai < callee.xparams.length() {
                        let arg_slot = p.args[ai]
                        let mutable arg_is_str = false
                        if arg_slot >= 0 and arg_slot < nslots then { arg_is_str = flags[arg_slot] }
                        if arg_is_str then {
                            if stage1_native_obj_mark_callee_param_string(param_strings, offsets, functions, ci, ai) then {
                                changed = true
                            }
                        }
                        ai += 1
                    }
                }
            }
            Stage1XirInstr.i_const_int(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_const_bool(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_const_char(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_const_float_bits(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_const_unit(dst: d) => {
                if d >= 0 and d < nslots then { flags[d] = false }
            }
            Stage1XirInstr.i_const_none(dst: d) => {
                if d >= 0 and d < nslots then { flags[d] = false }
            }
            Stage1XirInstr.i_unary(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_binary(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_as_type(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_builtin(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_typed_string_get(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            _ => { }
        }
        ii += 1
    }
    return changed
}

function stage1_native_obj_analyze_string_sigs(
    functions: [Stage1XirFunc],
    init_body: [Stage1XirInstr],
    init_slots: integer,
    globals: [string],
    global_is_string: [boolean],
    records: [Stage1XirRecordMeta]) -> Stage1NativeObjStringSigs {
    let offsets = stage1_native_obj_param_offsets(functions)
    let mutable total_params = 0
    let mutable i = 0
    while i < functions.length() {
        total_params += functions[i].xparams.length()
        i += 1
    }
    let mutable param_strings: [boolean] = []
    i = 0
    while i < total_params {
        param_strings.push(false)
        i += 1
    }
    let mutable ret_strings: [boolean] = []
    i = 0
    while i < functions.length() {
        ret_strings.push(false)
        i += 1
    }
    let total_record_fields = stage1_native_obj_record_field_count(records)
    let mutable field_strings: [boolean] = []
    i = 0
    while i < total_record_fields {
        field_strings.push(false)
        i += 1
    }
    let mutable changed = true
    let mutable rounds = 0
    while changed and rounds < 100000 {
        changed = false
        rounds += 1
        let mutable fi = 0
        while fi < functions.length() {
            if stage1_native_obj_analyze_string_function(
                functions[fi], fi, functions, offsets, param_strings, ret_strings,
                globals, global_is_string, records, field_strings) then {
                changed = true
            }
            fi += 1
        }
        if stage1_native_obj_analyze_string_init_body(
            init_body, init_slots, functions, offsets, param_strings, ret_strings,
            globals, global_is_string) then {
            changed = true
        }
    }
    return Stage1NativeObjStringSigs(
        noss_param_strings: param_strings,
        noss_ret_strings: ret_strings,
        noss_record_field_strings: field_strings)
}

// ---------------------------------------------------------------- builder

function stage1_native_obj_builder_new(
    target: Stage1NativeObjTarget,
    nslots: integer,
    fname: string,
    string_table: [string],
    string_offsets: [integer],
    kinds: [Stage1XirScalarKind],
    defined_functions: [string],
    ret_kind: Stage1XirScalarKind,
    sigs: [Stage1NativeObjFuncSig],
    globals: [string],
    global_is_string: [boolean],
    global_kinds: [Stage1XirScalarKind],
    records: [Stage1XirRecordMeta],
    record_field_kinds: [Stage1NativeObjRecordFieldKind],
    record_field_strings: [boolean],
    in_init_body: boolean) -> Stage1NativeObjBuilder {
    let labels: [Stage1NativeObjLabel] = []
    let fixups: [Stage1NativeObjFixup] = []
    let relocs: [Stage1NativeObjLocalReloc] = []
    return Stage1NativeObjBuilder(
        nob_out: bytes.new(64),
        nob_labels: labels,
        nob_fixups: fixups,
        nob_target: target,
        nob_nslots: nslots,
        nob_func: fname,
        nob_string_table: string_table,
        nob_string_offsets: string_offsets,
        nob_kinds: kinds,
        nob_string_slots: stage1_native_obj_bool_slots(nslots),
        nob_slot_types: stage1_native_obj_slot_types_init(nslots, kinds),
        nob_relocs: relocs,
        nob_synth_next: STAGE1_NATIVE_OBJ_SYNTH_LABEL_BASE,
        nob_defined_functions: defined_functions,
        nob_ret_kind: ret_kind,
        nob_sigs: sigs,
        nob_globals: globals,
        nob_global_is_string: global_is_string,
        nob_global_kinds: global_kinds,
        nob_records: records,
        nob_record_field_kinds: record_field_kinds,
        nob_record_field_strings: record_field_strings,
        nob_in_init_body: in_init_body)
}

// ---------------------------------------------------------------- raw emitters

function stage1_native_obj_patch_i32(data: Bytes, offset: integer, value: integer) {
    bytes.set(data, offset, value & 255)
    bytes.set(data, offset + 1, (value >> 8) & 255)
    bytes.set(data, offset + 2, (value >> 16) & 255)
    bytes.set(data, offset + 3, (value >> 24) & 255)
}

function stage1_native_obj_emit_u8(mutable b: Stage1NativeObjBuilder, value: integer) {
    bytes.append(b.nob_out, value & 255)
}

function stage1_native_obj_emit_u32(mutable b: Stage1NativeObjBuilder, value: integer) {
    bytes.append(b.nob_out, value & 255)
    bytes.append(b.nob_out, (value >> 8) & 255)
    bytes.append(b.nob_out, (value >> 16) & 255)
    bytes.append(b.nob_out, (value >> 24) & 255)
}

function stage1_native_obj_emit_u64(mutable b: Stage1NativeObjBuilder, value: integer) {
    bytes.append(b.nob_out, value & 255)
    bytes.append(b.nob_out, (value >> 8) & 255)
    bytes.append(b.nob_out, (value >> 16) & 255)
    bytes.append(b.nob_out, (value >> 24) & 255)
    bytes.append(b.nob_out, (value >> 32) & 255)
    bytes.append(b.nob_out, (value >> 40) & 255)
    bytes.append(b.nob_out, (value >> 48) & 255)
    bytes.append(b.nob_out, (value >> 56) & 255)
}

function stage1_native_obj_emit_rex(mutable b: Stage1NativeObjBuilder, w: boolean, r: boolean, x: boolean, base: boolean) {
    let mutable rex = 64
    if w then { rex += 8 }
    if r then { rex += 4 }
    if x then { rex += 2 }
    if base then { rex += 1 }
    stage1_native_obj_emit_u8(b, rex)
}

function stage1_native_obj_emit_modrm(mutable b: Stage1NativeObjBuilder, mod: integer, reg: integer, rm: integer) {
    stage1_native_obj_emit_u8(b, (mod << 6) | ((reg & 7) << 3) | (rm & 7))
}

// 64-bit memory operand [rbp + disp] with reg in the ModRM.reg field.
function stage1_native_obj_emit_rbp_mem(mutable b: Stage1NativeObjBuilder, opcode: integer, reg: integer, disp: integer) {
    stage1_native_obj_emit_rex(b, true, reg >= 8, false, false)
    stage1_native_obj_emit_u8(b, opcode)
    if disp >= -128 and disp <= 127 then {
        stage1_native_obj_emit_modrm(b, 1, reg, 5)
        stage1_native_obj_emit_u8(b, disp & 255)
    } else {
        stage1_native_obj_emit_modrm(b, 2, reg, 5)
        stage1_native_obj_emit_u32(b, disp)
    }
}

// mov dst, src (64-bit, 0x89 /r: r/m64 <- r64).
function stage1_native_obj_emit_mov_rr(mutable b: Stage1NativeObjBuilder, dst: integer, src: integer) {
    stage1_native_obj_emit_rex(b, true, src >= 8, false, dst >= 8)
    stage1_native_obj_emit_u8(b, 0x89)
    stage1_native_obj_emit_modrm(b, 3, src, dst)
}

// mov reg, imm64 (REX.W + B8+rd).
function stage1_native_obj_emit_mov_r_imm64(mutable b: Stage1NativeObjBuilder, reg: integer, value: integer) {
    stage1_native_obj_emit_rex(b, true, false, false, reg >= 8)
    stage1_native_obj_emit_u8(b, 0xB8 + (reg & 7))
    stage1_native_obj_emit_u64(b, value)
}

// op dst, src (64-bit r/m64,r64 form: 01 add, 29 sub, 21 and, 09 or, 31 xor,
// 39 cmp, 85 test).
function stage1_native_obj_emit_alu_rr(mutable b: Stage1NativeObjBuilder, opcode: integer, dst: integer, src: integer) {
    stage1_native_obj_emit_rex(b, true, src >= 8, false, dst >= 8)
    stage1_native_obj_emit_u8(b, opcode)
    stage1_native_obj_emit_modrm(b, 3, src, dst)
}

// imul dst, src (64-bit, REX.W 0F AF /r with reg = dst, rm = src).
function stage1_native_obj_emit_imul_rr(mutable b: Stage1NativeObjBuilder, dst: integer, src: integer) {
    stage1_native_obj_emit_rex(b, true, dst >= 8, false, src >= 8)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0xAF)
    stage1_native_obj_emit_modrm(b, 3, dst, src)
}

// REX.W F7 /digit on reg: digit 2 = not, digit 3 = neg.
function stage1_native_obj_emit_unary_f7(mutable b: Stage1NativeObjBuilder, digit: integer, reg: integer) {
    stage1_native_obj_emit_rex(b, true, false, false, reg >= 8)
    stage1_native_obj_emit_u8(b, 0xF7)
    stage1_native_obj_emit_modrm(b, 3, digit, reg)
}

// setcc al; movzx rax, al  (cc low nibble: 4=e, 5=ne, C=l, E=le, F=g, D=ge).
function stage1_native_obj_emit_setcc_rax(mutable b: Stage1NativeObjBuilder, cc: integer) {
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x90 + cc)
    stage1_native_obj_emit_u8(b, 0xC0)
    stage1_native_obj_emit_rex(b, true, false, false, false)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0xB6)
    stage1_native_obj_emit_u8(b, 0xC0)
}

// setcc r/m8 (mod=3).  Only al (rm=0) and cl (rm=1) are used here.
function stage1_native_obj_emit_setcc_byte(mutable b: Stage1NativeObjBuilder, cc: integer, rm: integer) {
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x90 + cc)
    stage1_native_obj_emit_modrm(b, 3, 0, rm)
}

// movzx rax, al
function stage1_native_obj_emit_movzx_rax_al(mutable b: Stage1NativeObjBuilder) {
    stage1_native_obj_emit_rex(b, true, false, false, false)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0xB6)
    stage1_native_obj_emit_u8(b, 0xC0)
}

// 66 REX.W 0F 6E /r: movq xmm, r64 (low 64 bits, no conversion).
function stage1_native_obj_emit_movq_xmm_gpr(mutable b: Stage1NativeObjBuilder, xmm: integer, gpr: integer) {
    stage1_native_obj_emit_u8(b, 0x66)
    stage1_native_obj_emit_rex(b, true, xmm >= 8, false, gpr >= 8)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x6E)
    stage1_native_obj_emit_modrm(b, 3, xmm, gpr)
}

// 66 REX.W 0F 7E /r: movq r64, xmm (low 64 bits, no conversion).
function stage1_native_obj_emit_movq_gpr_xmm(mutable b: Stage1NativeObjBuilder, gpr: integer, xmm: integer) {
    stage1_native_obj_emit_u8(b, 0x66)
    stage1_native_obj_emit_rex(b, true, xmm >= 8, false, gpr >= 8)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x7E)
    stage1_native_obj_emit_modrm(b, 3, xmm, gpr)
}

// F2 0F <opcode> /r: scalar double SSE2 operation xmm_dst <- xmm_dst op xmm_src.
// opcode: 58 add, 5C sub, 59 mul, 5E div.
function stage1_native_obj_emit_sse_binop(mutable b: Stage1NativeObjBuilder, opcode: integer, dst_xmm: integer, src_xmm: integer) {
    stage1_native_obj_emit_u8(b, 0xF2)
    if dst_xmm >= 8 or src_xmm >= 8 then {
        stage1_native_obj_emit_rex(b, false, dst_xmm >= 8, false, src_xmm >= 8)
    }
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, opcode)
    stage1_native_obj_emit_modrm(b, 3, dst_xmm, src_xmm)
}

// 66 0F 2E /r: ucomisd xmm_dst, xmm_src (sets ZF/PF/CF; unordered => all 1).
function stage1_native_obj_emit_ucomisd(mutable b: Stage1NativeObjBuilder, dst_xmm: integer, src_xmm: integer) {
    stage1_native_obj_emit_u8(b, 0x66)
    if dst_xmm >= 8 or src_xmm >= 8 then {
        stage1_native_obj_emit_rex(b, false, dst_xmm >= 8, false, src_xmm >= 8)
    }
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x2E)
    stage1_native_obj_emit_modrm(b, 3, dst_xmm, src_xmm)
}

// rax = left bits, rcx = right bits -> rax = left op right (SSE2 double).
function stage1_native_obj_emit_float_arith_op(mutable b: Stage1NativeObjBuilder, op: string) {
    stage1_native_obj_emit_movq_xmm_gpr(b, 0, 0)
    stage1_native_obj_emit_movq_xmm_gpr(b, 1, 1)
    let mutable opcode = 0x58
    if op == "-" then {
        opcode = 0x5C
    } else if op == "*" then {
        opcode = 0x59
    } else if op == "/" then {
        opcode = 0x5E
    }
    stage1_native_obj_emit_sse_binop(b, opcode, 0, 1)
    stage1_native_obj_emit_movq_gpr_xmm(b, 0, 0)
}

// rax = left bits, rcx = right bits -> rax = canonical 0/1 ordered comparison.
// NaN is false for ==, <, <=, >, >= and true for != (ordered semantics).
function stage1_native_obj_emit_float_compare_op(mutable b: Stage1NativeObjBuilder, op: string) {
    stage1_native_obj_emit_movq_xmm_gpr(b, 0, 0)
    stage1_native_obj_emit_movq_xmm_gpr(b, 1, 1)
    stage1_native_obj_emit_ucomisd(b, 0, 1)
    if op == "==" then {
        // ordered equal: ZF=1 and PF=0
        stage1_native_obj_emit_setcc_byte(b, 0x4, 0)
        stage1_native_obj_emit_setcc_byte(b, 0xB, 1)
        stage1_native_obj_emit_u8(b, 0x20)
        stage1_native_obj_emit_u8(b, 0xC8)
        stage1_native_obj_emit_movzx_rax_al(b)
        return
    }
    if op == "!=" then {
        // unordered or not equal: ZF=0 or PF=1
        stage1_native_obj_emit_setcc_byte(b, 0x5, 0)
        stage1_native_obj_emit_setcc_byte(b, 0xA, 1)
        stage1_native_obj_emit_u8(b, 0x08)
        stage1_native_obj_emit_u8(b, 0xC8)
        stage1_native_obj_emit_movzx_rax_al(b)
        return
    }
    if op == "<" then {
        // ordered less: CF=1 and PF=0
        stage1_native_obj_emit_setcc_byte(b, 0x2, 0)
        stage1_native_obj_emit_setcc_byte(b, 0xB, 1)
        stage1_native_obj_emit_u8(b, 0x20)
        stage1_native_obj_emit_u8(b, 0xC8)
        stage1_native_obj_emit_movzx_rax_al(b)
        return
    }
    if op == "<=" then {
        // ordered less-or-equal: (CF=1 or ZF=1) and PF=0
        stage1_native_obj_emit_setcc_byte(b, 0x6, 0)
        stage1_native_obj_emit_setcc_byte(b, 0xB, 1)
        stage1_native_obj_emit_u8(b, 0x20)
        stage1_native_obj_emit_u8(b, 0xC8)
        stage1_native_obj_emit_movzx_rax_al(b)
        return
    }
    if op == ">" then {
        // ordered greater: CF=0 and ZF=0 (unordered has CF=1)
        stage1_native_obj_emit_setcc_byte(b, 0x7, 0)
        stage1_native_obj_emit_movzx_rax_al(b)
        return
    }
    if op == ">=" then {
        // ordered greater-or-equal: CF=0 (unordered has CF=1)
        stage1_native_obj_emit_setcc_byte(b, 0x3, 0)
        stage1_native_obj_emit_movzx_rax_al(b)
        return
    }
    stage1_native_obj_fail_lowering(b.nob_func, "unsupported float comparison operator `" + op + "`")
}

// rax = raw float bits -> rax = sign bit flipped (xor 0x8000000000000000).
function stage1_native_obj_emit_float_neg_op(mutable b: Stage1NativeObjBuilder) {
    stage1_native_obj_emit_mov_r_imm64(b, 1, -9223372036854775807 - 1)
    stage1_native_obj_emit_alu_rr(b, 0x31, 0, 1)
}

// rax = int64 -> rax = IEEE-754 double bits (cvtsi2sd, round-to-nearest-even).
function stage1_native_obj_emit_int_to_float_op(mutable b: Stage1NativeObjBuilder) {
    stage1_native_obj_emit_u8(b, 0xF2)
    stage1_native_obj_emit_rex(b, true, false, false, false)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x2A)
    stage1_native_obj_emit_modrm(b, 3, 0, 0)
    stage1_native_obj_emit_movq_gpr_xmm(b, 0, 0)
}

// rax = float bits -> rax = int64 (truncation toward zero).  Guards
// -2^63 <= d < 2^63 with ordered ucomisd checks (NaN fails the first) and
// branches to an inline ud2 trap otherwise, matching stage1_native.
function stage1_native_obj_emit_float_to_int_op(mutable b: Stage1NativeObjBuilder) {
    let trap = stage1_native_obj_new_internal_label(b)
    let done = stage1_native_obj_new_internal_label(b)
    stage1_native_obj_emit_movq_xmm_gpr(b, 0, 0)
    // rcx = -2^63 double bits; ucomisd d, -2^63; jb trap (CF=1: d < -2^63 or NaN)
    stage1_native_obj_emit_mov_r_imm64(b, 1, STAGE1_NATIVE_OBJ_F64_NEG_2_63_BITS)
    stage1_native_obj_emit_movq_xmm_gpr(b, 1, 1)
    stage1_native_obj_emit_ucomisd(b, 0, 1)
    stage1_native_obj_emit_jcc_to(b, 0x2, trap)
    // rdx = 2^63 double bits; ucomisd d, 2^63; jae trap (CF=0: d >= 2^63)
    stage1_native_obj_emit_mov_r_imm64(b, 2, STAGE1_NATIVE_OBJ_F64_POS_2_63_BITS)
    stage1_native_obj_emit_movq_xmm_gpr(b, 2, 2)
    stage1_native_obj_emit_ucomisd(b, 0, 2)
    stage1_native_obj_emit_jcc_to(b, 0x3, trap)
    // cvttsd2si rax, xmm0 (F2 REX.W 0F 2C /r)
    stage1_native_obj_emit_u8(b, 0xF2)
    stage1_native_obj_emit_rex(b, true, false, false, false)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x2C)
    stage1_native_obj_emit_modrm(b, 3, 0, 0)
    stage1_native_obj_emit_jmp_to(b, done)
    stage1_native_obj_define_internal_label(b, trap)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x0B)
    stage1_native_obj_emit_u8(b, 0x31)
    stage1_native_obj_emit_u8(b, 0xC0)
    stage1_native_obj_define_internal_label(b, done)
}

// REX.W 83 /digit ib: 64-bit ALU with sign-extended imm8.
function stage1_native_obj_emit_alu64_imm8(mutable b: Stage1NativeObjBuilder, digit: integer, reg: integer, value: integer) {
    stage1_native_obj_emit_rex(b, true, false, false, reg >= 8)
    stage1_native_obj_emit_u8(b, 0x83)
    stage1_native_obj_emit_modrm(b, 3, digit, reg)
    stage1_native_obj_emit_u8(b, value & 255)
}

// 81 /digit id: 32-bit ALU with imm32 (zero-extends the result into r64).
function stage1_native_obj_emit_alu32_imm32(mutable b: Stage1NativeObjBuilder, digit: integer, reg: integer, value: integer) {
    if reg >= 8 then {
        stage1_native_obj_emit_u8(b, 0x41)
    }
    stage1_native_obj_emit_u8(b, 0x81)
    stage1_native_obj_emit_modrm(b, 3, digit, reg)
    stage1_native_obj_emit_u32(b, value)
}

// C1 /4 ib: shift r32 left by imm8 (zero-extends the result into r64).
function stage1_native_obj_emit_shl32_imm8(mutable b: Stage1NativeObjBuilder, reg: integer, count: integer) {
    if reg >= 8 then {
        stage1_native_obj_emit_u8(b, 0x41)
    }
    stage1_native_obj_emit_u8(b, 0xC1)
    stage1_native_obj_emit_modrm(b, 3, 4, reg)
    stage1_native_obj_emit_u8(b, count & 255)
}

// movzx r32, byte ptr [base + disp] (base must not be rsp/rbp/r12/r13).
function stage1_native_obj_emit_movzx_byte_base_disp(mutable b: Stage1NativeObjBuilder, dst: integer, base: integer, disp: integer) {
    if dst >= 8 or base >= 8 then {
        stage1_native_obj_emit_rex(b, false, dst >= 8, false, base >= 8)
    }
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0xB6)
    if disp == 0 then {
        stage1_native_obj_emit_modrm(b, 0, dst, base)
    } else {
        stage1_native_obj_emit_modrm(b, 1, dst, base)
        stage1_native_obj_emit_u8(b, disp & 255)
    }
}

// mov r64, [base] (base must not be rsp/rbp/r12/r13).
function stage1_native_obj_emit_mov_r64_deref(mutable b: Stage1NativeObjBuilder, dst: integer, base: integer) {
    stage1_native_obj_emit_rex(b, true, dst >= 8, false, base >= 8)
    stage1_native_obj_emit_u8(b, 0x8B)
    stage1_native_obj_emit_modrm(b, 0, dst, base)
}

// mov [base], r64 (0x89 /r; base must not be rsp/rbp/r12/r13).
function stage1_native_obj_emit_store_r64_deref(mutable b: Stage1NativeObjBuilder, base: integer, src: integer) {
    stage1_native_obj_emit_rex(b, true, src >= 8, false, base >= 8)
    stage1_native_obj_emit_u8(b, 0x89)
    stage1_native_obj_emit_modrm(b, 0, src, base)
}

// mov r64, [base + disp] (0x8B /r).  base must not be rsp/rbp/r12/r13; the
// record field and heap helpers use rax/r8 bases.
function stage1_native_obj_emit_mov_r64_base_disp(mutable b: Stage1NativeObjBuilder, dst: integer, base: integer, disp: integer) {
    stage1_native_obj_emit_rex(b, true, dst >= 8, false, base >= 8)
    stage1_native_obj_emit_u8(b, 0x8B)
    if disp == 0 and (base & 7) != 5 then {
        stage1_native_obj_emit_modrm(b, 0, dst, base)
    } else if disp >= -128 and disp <= 127 then {
        stage1_native_obj_emit_modrm(b, 1, dst, base)
        stage1_native_obj_emit_u8(b, disp & 255)
    } else {
        stage1_native_obj_emit_modrm(b, 2, dst, base)
        stage1_native_obj_emit_u32(b, disp)
    }
}

// mov [base + disp], r64 (0x89 /r).  Same base restrictions as above.
function stage1_native_obj_emit_store_r64_base_disp(mutable b: Stage1NativeObjBuilder, base: integer, disp: integer, src: integer) {
    stage1_native_obj_emit_rex(b, true, src >= 8, false, base >= 8)
    stage1_native_obj_emit_u8(b, 0x89)
    if disp == 0 and (base & 7) != 5 then {
        stage1_native_obj_emit_modrm(b, 0, src, base)
    } else if disp >= -128 and disp <= 127 then {
        stage1_native_obj_emit_modrm(b, 1, src, base)
        stage1_native_obj_emit_u8(b, disp & 255)
    } else {
        stage1_native_obj_emit_modrm(b, 2, src, base)
        stage1_native_obj_emit_u32(b, disp)
    }
}

// mov r32, imm32 (REX.B + B8+rd id); zero-extends into the 64-bit register.
function stage1_native_obj_emit_mov_r32_imm32(mutable b: Stage1NativeObjBuilder, reg: integer, value: integer) {
    if reg >= 8 then {
        stage1_native_obj_emit_rex(b, false, false, false, true)
    }
    stage1_native_obj_emit_u8(b, 0xB8 + (reg & 7))
    stage1_native_obj_emit_u32(b, value)
}

// REX.W C1 /digit ib: 64-bit shift by imm8.  digit 4 = shl, 5 = shr, 7 = sar.
function stage1_native_obj_emit_shift64_imm8(mutable b: Stage1NativeObjBuilder, digit: integer, reg: integer, count: integer) {
    stage1_native_obj_emit_rex(b, true, false, false, reg >= 8)
    stage1_native_obj_emit_u8(b, 0xC1)
    stage1_native_obj_emit_modrm(b, 3, digit, reg)
    stage1_native_obj_emit_u8(b, count & 255)
}

// mov reg, imm64 with an absolute relocation against the local ".L.heap_state"
// symbol in ".data" (nork_heap_state_address).
function stage1_native_obj_emit_heap_state_address(mutable b: Stage1NativeObjBuilder, reg: integer) {
    stage1_native_obj_emit_mov_r_imm64(b, reg, 0)
    let field_offset = bytes.length(b.nob_out) - 8
    b.nob_relocs.push(Stage1NativeObjLocalReloc(
        nolr_offset: field_offset,
        nolr_symbol: STAGE1_NATIVE_OBJ_HEAP_STATE_SYMBOL,
        nolr_kind: Stage1NativeObjRelocKind.nork_heap_state_address,
        nolr_string_index: -1))
}

// movzx r32, byte [base + index] (base/index must not be rsp/rbp/r12/r13).
function stage1_native_obj_emit_movzx_byte_base_index(mutable b: Stage1NativeObjBuilder, dst: integer, base: integer, index: integer) {
    stage1_native_obj_emit_rex(b, false, dst >= 8, index >= 8, base >= 8)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0xB6)
    stage1_native_obj_emit_modrm(b, 0, dst, 4)
    stage1_native_obj_emit_u8(b, ((index & 7) << 3) | (base & 7))
}

// Emits a 4-byte zero placeholder and returns the offset of its first byte.
function stage1_native_obj_emit_rel32_placeholder(mutable b: Stage1NativeObjBuilder) -> integer {
    let offset = bytes.length(b.nob_out)
    stage1_native_obj_emit_u32(b, 0)
    return offset
}

// jmp rel32; returns the offset of the rel32 field.
function stage1_native_obj_emit_jmp_placeholder(mutable b: Stage1NativeObjBuilder) -> integer {
    stage1_native_obj_emit_u8(b, 0xE9)
    return stage1_native_obj_emit_rel32_placeholder(b)
}

// jcc rel32 (0F 80+cc); returns the offset of the rel32 field.
function stage1_native_obj_emit_jcc_placeholder(mutable b: Stage1NativeObjBuilder, cc: integer) -> integer {
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x80 + cc)
    return stage1_native_obj_emit_rel32_placeholder(b)
}

// call rel32; returns the offset of the rel32 field.
function stage1_native_obj_emit_call_placeholder(mutable b: Stage1NativeObjBuilder) -> integer {
    stage1_native_obj_emit_u8(b, 0xE8)
    return stage1_native_obj_emit_rel32_placeholder(b)
}

// ---------------------------------------------------------------- internal labels

function stage1_native_obj_is_internal_label(label: integer) -> boolean {
    return label <= STAGE1_NATIVE_OBJ_SYNTH_LABEL_BASE and label > STAGE1_NATIVE_OBJ_SYNTH_LABEL_BASE - STAGE1_NATIVE_OBJ_SYNTH_LABEL_SPAN
}

function stage1_native_obj_new_internal_label(mutable b: Stage1NativeObjBuilder) -> integer {
    b.nob_synth_next -= 1
    if not stage1_native_obj_is_internal_label(b.nob_synth_next) then {
        stage1_native_obj_fail_lowering(b.nob_func, "too many internal labels")
    }
    return b.nob_synth_next
}

function stage1_native_obj_define_internal_label(mutable b: Stage1NativeObjBuilder, label: integer) {
    b.nob_labels.push(Stage1NativeObjLabel(nol_label: label, nol_offset: bytes.length(b.nob_out)))
}

function stage1_native_obj_emit_jmp_to(mutable b: Stage1NativeObjBuilder, label: integer) {
    let offset = stage1_native_obj_emit_jmp_placeholder(b)
    b.nob_fixups.push(Stage1NativeObjFixup(nofx_offset: offset, nofx_label: label))
}

function stage1_native_obj_emit_jcc_to(mutable b: Stage1NativeObjBuilder, cc: integer, label: integer) {
    let offset = stage1_native_obj_emit_jcc_placeholder(b, cc)
    b.nob_fixups.push(Stage1NativeObjFixup(nofx_offset: offset, nofx_label: label))
}

// ---------------------------------------------------------------- slot access

function stage1_native_obj_slot_disp(b: Stage1NativeObjBuilder, slot: integer) -> integer {
    if slot < 0 or slot >= b.nob_nslots then {
        stage1_native_obj_fail_lowering(b.nob_func,
            "slot t" + string(slot) + " out of range (slots=" + string(b.nob_nslots) + ")")
    }
    return -8 * (slot + 1)
}

// mov reg, [rbp + slot_disp(slot)]   (0x8B /r)
function stage1_native_obj_emit_load_slot(mutable b: Stage1NativeObjBuilder, slot: integer, reg: integer) {
    let disp = stage1_native_obj_slot_disp(b, slot)
    stage1_native_obj_emit_rbp_mem(b, 0x8B, reg, disp)
}

// mov [rbp + slot_disp(slot)], reg   (0x89 /r)
function stage1_native_obj_emit_store_slot(mutable b: Stage1NativeObjBuilder, slot: integer, reg: integer) {
    let disp = stage1_native_obj_slot_disp(b, slot)
    stage1_native_obj_emit_rbp_mem(b, 0x89, reg, disp)
}

// ---------------------------------------------------------------- labels

function stage1_native_obj_find_label(labels: [Stage1NativeObjLabel], label: integer) -> Option<integer> {
    let mutable i = 0
    while i < labels.length() {
        if labels[i].nol_label == label then {
            return Option.some(value: labels[i].nol_offset)
        }
        i += 1
    }
    return Option.none
}

function stage1_native_obj_has_label(labels: [Stage1NativeObjLabel], label: integer) -> boolean {
    when stage1_native_obj_find_label(labels, label) is {
        Option.some(value: _) => { return true }
        Option.none => { return false }
    }
    return false
}

function stage1_native_obj_resolve_fixups(mutable b: Stage1NativeObjBuilder) {
    let mutable i = 0
    while i < b.nob_fixups.length() {
        let fx = b.nob_fixups[i]
        when stage1_native_obj_find_label(b.nob_labels, fx.nofx_label) is {
            Option.some(value: target_offset) => {
                let rel = target_offset - (fx.nofx_offset + 4)
                stage1_native_obj_patch_i32(b.nob_out, fx.nofx_offset, rel)
            }
            Option.none => {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "undefined label L" + string(fx.nofx_label))
            }
        }
        i += 1
    }
}

// ---------------------------------------------------------------- prologue / epilogue

function stage1_native_obj_frame_size(nslots: integer) -> integer {
    let needed = nslots * 8
    return ((needed + 15) / 16) * 16
}

// push rbp; mov rbp, rsp; sub rsp, frame_size (omitted when frame_size is 0).
function stage1_native_obj_emit_prologue(mutable b: Stage1NativeObjBuilder, frame_size: integer) {
    stage1_native_obj_emit_u8(b, 0x55)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x89)
    stage1_native_obj_emit_u8(b, 0xE5)
    if frame_size > 0 then {
        if frame_size <= 127 then {
            stage1_native_obj_emit_u8(b, 0x48)
            stage1_native_obj_emit_u8(b, 0x83)
            stage1_native_obj_emit_u8(b, 0xEC)
            stage1_native_obj_emit_u8(b, frame_size & 255)
        } else {
            stage1_native_obj_emit_u8(b, 0x48)
            stage1_native_obj_emit_u8(b, 0x81)
            stage1_native_obj_emit_u8(b, 0xEC)
            stage1_native_obj_emit_u32(b, frame_size)
        }
    }
}

// leave; ret
function stage1_native_obj_emit_epilogue(mutable b: Stage1NativeObjBuilder) {
    stage1_native_obj_emit_u8(b, 0xC9)
    stage1_native_obj_emit_u8(b, 0xC3)
}

// xor eax, eax; leave; ret
function stage1_native_obj_emit_return_none(mutable b: Stage1NativeObjBuilder) {
    stage1_native_obj_emit_u8(b, 0x31)
    stage1_native_obj_emit_u8(b, 0xC0)
    stage1_native_obj_emit_epilogue(b)
}

// ---------------------------------------------------------------- stack helpers

// cmp rcx, imm8 (REX.W 83 /7 ib, sign-extended).
function stage1_native_obj_emit_cmp_rcx_imm8(mutable b: Stage1NativeObjBuilder, value: integer) {
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x83)
    stage1_native_obj_emit_u8(b, 0xF9)
    stage1_native_obj_emit_u8(b, value & 255)
}

// sub rsp, amount (imm8 form when amount <= 127, imm32 otherwise).
function stage1_native_obj_emit_sub_rsp(mutable b: Stage1NativeObjBuilder, amount: integer) {
    if amount <= 127 then {
        stage1_native_obj_emit_u8(b, 0x48)
        stage1_native_obj_emit_u8(b, 0x83)
        stage1_native_obj_emit_u8(b, 0xEC)
        stage1_native_obj_emit_u8(b, amount & 255)
    } else {
        stage1_native_obj_emit_u8(b, 0x48)
        stage1_native_obj_emit_u8(b, 0x81)
        stage1_native_obj_emit_u8(b, 0xEC)
        stage1_native_obj_emit_u32(b, amount)
    }
}

// add rsp, amount (imm8 form when amount <= 127, imm32 otherwise).
function stage1_native_obj_emit_add_rsp(mutable b: Stage1NativeObjBuilder, amount: integer) {
    if amount <= 127 then {
        stage1_native_obj_emit_u8(b, 0x48)
        stage1_native_obj_emit_u8(b, 0x83)
        stage1_native_obj_emit_u8(b, 0xC4)
        stage1_native_obj_emit_u8(b, amount & 255)
    } else {
        stage1_native_obj_emit_u8(b, 0x48)
        stage1_native_obj_emit_u8(b, 0x81)
        stage1_native_obj_emit_u8(b, 0xC4)
        stage1_native_obj_emit_u32(b, amount)
    }
}

// mov [rsp + disp], reg  (disp >= 0; disp8 form with SIB when disp <= 127).
function stage1_native_obj_emit_store_rsp_disp(mutable b: Stage1NativeObjBuilder, disp: integer, reg: integer) {
    stage1_native_obj_emit_rex(b, true, reg >= 8, false, false)
    stage1_native_obj_emit_u8(b, 0x89)
    if disp >= 0 and disp <= 127 then {
        stage1_native_obj_emit_modrm(b, 1, reg, 4)
        stage1_native_obj_emit_u8(b, 0x24)
        stage1_native_obj_emit_u8(b, disp & 255)
    } else {
        stage1_native_obj_emit_modrm(b, 2, reg, 4)
        stage1_native_obj_emit_u8(b, 0x24)
        stage1_native_obj_emit_u32(b, disp)
    }
}

// ---------------------------------------------------------------- operations

function stage1_native_obj_emit_unary_op(mutable b: Stage1NativeObjBuilder, op: string) {
    if op == "+" then {
        return
    }
    if op == "-" then {
        stage1_native_obj_emit_unary_f7(b, 3, 0)
        return
    }
    if op == "~" then {
        stage1_native_obj_emit_unary_f7(b, 2, 0)
        return
    }
    if op == "not" then {
        stage1_native_obj_emit_alu_rr(b, 0x85, 0, 0)
        stage1_native_obj_emit_setcc_rax(b, 0x4)
        return
    }
    stage1_native_obj_fail_lowering(b.nob_func, "unsupported unary operator `" + op + "`")
}

// Guarded signed 64-bit division: rax = dividend, rcx = divisor; quotient in
// rax.  Traps with ud2 on divisor == 0 or INT64_MIN / -1.
function stage1_native_obj_emit_div_op(mutable b: Stage1NativeObjBuilder) {
    let trap = stage1_native_obj_new_internal_label(b)
    let ok = stage1_native_obj_new_internal_label(b)
    let done = stage1_native_obj_new_internal_label(b)
    stage1_native_obj_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_obj_emit_jcc_to(b, 0x4, trap)
    stage1_native_obj_emit_mov_r_imm64(b, 2, -9223372036854775807 - 1)
    stage1_native_obj_emit_alu_rr(b, 0x39, 0, 2)
    stage1_native_obj_emit_jcc_to(b, 0x5, ok)
    stage1_native_obj_emit_cmp_rcx_imm8(b, -1)
    stage1_native_obj_emit_jcc_to(b, 0x4, trap)
    stage1_native_obj_define_internal_label(b, ok)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x99)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0xF7)
    stage1_native_obj_emit_u8(b, 0xF9)
    stage1_native_obj_emit_jmp_to(b, done)
    stage1_native_obj_define_internal_label(b, trap)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x0B)
    stage1_native_obj_emit_u8(b, 0x31)
    stage1_native_obj_emit_u8(b, 0xC0)
    stage1_native_obj_define_internal_label(b, done)
}

// Guarded signed 64-bit remainder: rax = dividend, rcx = divisor; remainder in
// rax.  Traps on divisor == 0; INT64_MIN % -1 returns 0.
function stage1_native_obj_emit_mod_op(mutable b: Stage1NativeObjBuilder) {
    let trap = stage1_native_obj_new_internal_label(b)
    let normal = stage1_native_obj_new_internal_label(b)
    let done = stage1_native_obj_new_internal_label(b)
    stage1_native_obj_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_obj_emit_jcc_to(b, 0x4, trap)
    stage1_native_obj_emit_mov_r_imm64(b, 2, -9223372036854775807 - 1)
    stage1_native_obj_emit_alu_rr(b, 0x39, 0, 2)
    stage1_native_obj_emit_jcc_to(b, 0x5, normal)
    stage1_native_obj_emit_cmp_rcx_imm8(b, -1)
    stage1_native_obj_emit_jcc_to(b, 0x5, normal)
    stage1_native_obj_emit_u8(b, 0x31)
    stage1_native_obj_emit_u8(b, 0xC0)
    stage1_native_obj_emit_jmp_to(b, done)
    stage1_native_obj_define_internal_label(b, normal)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x99)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0xF7)
    stage1_native_obj_emit_u8(b, 0xF9)
    stage1_native_obj_emit_mov_rr(b, 0, 2)
    stage1_native_obj_emit_jmp_to(b, done)
    stage1_native_obj_define_internal_label(b, trap)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x0B)
    stage1_native_obj_emit_u8(b, 0x31)
    stage1_native_obj_emit_u8(b, 0xC0)
    stage1_native_obj_define_internal_label(b, done)
}

// Guarded shift: rax = value, rcx = count.  op is "<<" (shl, wrapping) or
// ">>" (sar, arithmetic); an unsigned count >= 64 traps with ud2.
function stage1_native_obj_emit_shift_op(mutable b: Stage1NativeObjBuilder, op: string) {
    let trap = stage1_native_obj_new_internal_label(b)
    let done = stage1_native_obj_new_internal_label(b)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x83)
    stage1_native_obj_emit_u8(b, 0xF9)
    stage1_native_obj_emit_u8(b, 0x40)
    stage1_native_obj_emit_jcc_to(b, 0x3, trap)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0xD3)
    if op == "<<" then {
        stage1_native_obj_emit_u8(b, 0xE0)
    } else {
        stage1_native_obj_emit_u8(b, 0xF8)
    }
    stage1_native_obj_emit_jmp_to(b, done)
    stage1_native_obj_define_internal_label(b, trap)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x0B)
    stage1_native_obj_emit_u8(b, 0x31)
    stage1_native_obj_emit_u8(b, 0xC0)
    stage1_native_obj_define_internal_label(b, done)
}

// rax already holds left and rcx already holds right; result is placed in rax.
function stage1_native_obj_emit_binary_op(mutable b: Stage1NativeObjBuilder, op: string) {
    if op == "+" then {
        stage1_native_obj_emit_alu_rr(b, 0x01, 0, 1)
        return
    }
    if op == "-" then {
        stage1_native_obj_emit_alu_rr(b, 0x29, 0, 1)
        return
    }
    if op == "*" then {
        stage1_native_obj_emit_imul_rr(b, 0, 1)
        return
    }
    if op == "/" then {
        stage1_native_obj_emit_div_op(b)
        return
    }
    if op == "%" then {
        stage1_native_obj_emit_mod_op(b)
        return
    }
    if op == "<<" or op == ">>" then {
        stage1_native_obj_emit_shift_op(b, op)
        return
    }
    if op == "&" or op == "and" then {
        stage1_native_obj_emit_alu_rr(b, 0x21, 0, 1)
        return
    }
    if op == "|" or op == "or" then {
        stage1_native_obj_emit_alu_rr(b, 0x09, 0, 1)
        return
    }
    if op == "^" then {
        stage1_native_obj_emit_alu_rr(b, 0x31, 0, 1)
        return
    }
    if op == "==" then {
        stage1_native_obj_emit_alu_rr(b, 0x39, 0, 1)
        stage1_native_obj_emit_setcc_rax(b, 0x4)
        return
    }
    if op == "!=" then {
        stage1_native_obj_emit_alu_rr(b, 0x39, 0, 1)
        stage1_native_obj_emit_setcc_rax(b, 0x5)
        return
    }
    if op == "<" then {
        stage1_native_obj_emit_alu_rr(b, 0x39, 0, 1)
        stage1_native_obj_emit_setcc_rax(b, 0xC)
        return
    }
    if op == "<=" then {
        stage1_native_obj_emit_alu_rr(b, 0x39, 0, 1)
        stage1_native_obj_emit_setcc_rax(b, 0xE)
        return
    }
    if op == ">" then {
        stage1_native_obj_emit_alu_rr(b, 0x39, 0, 1)
        stage1_native_obj_emit_setcc_rax(b, 0xF)
        return
    }
    if op == ">=" then {
        stage1_native_obj_emit_alu_rr(b, 0x39, 0, 1)
        stage1_native_obj_emit_setcc_rax(b, 0xD)
        return
    }
    stage1_native_obj_fail_lowering(b.nob_func, "unsupported binary operator `" + op + "`")
}

// ---------------------------------------------------------------- string operations

function stage1_native_obj_string_cmp_cc(op: string) -> integer {
    if op == "==" then { return 0x4 }
    if op == "!=" then { return 0x5 }
    if op == "<" then { return 0x2 }
    if op == "<=" then { return 0x6 }
    if op == ">" then { return 0x7 }
    if op == ">=" then { return 0x3 }
    return -1
}

// rax = left NativeString* and rcx = right NativeString* -> rax = canonical
// 0/1 result of `op` (length check + unsigned bytewise comparison, then length
// order, matching the C runtime and stage1_native).
function stage1_native_obj_emit_string_compare_op(mutable b: Stage1NativeObjBuilder, op: string) {
    let cc = stage1_native_obj_string_cmp_cc(op)
    if cc < 0 then {
        stage1_native_obj_fail_lowering(b.nob_func, "unsupported string comparison operator `" + op + "`")
    }
    let scan_loop = stage1_native_obj_new_internal_label(b)
    let min_done = stage1_native_obj_new_internal_label(b)
    let diff = stage1_native_obj_new_internal_label(b)
    let len_cmp = stage1_native_obj_new_internal_label(b)
    let finish = stage1_native_obj_new_internal_label(b)
    let done = stage1_native_obj_new_internal_label(b)
    stage1_native_obj_emit_mov_r64_deref(b, 2, 0)
    stage1_native_obj_emit_mov_r64_deref(b, 6, 1)
    stage1_native_obj_emit_alu64_imm8(b, 0, 0, 8)
    stage1_native_obj_emit_alu64_imm8(b, 0, 1, 8)
    stage1_native_obj_emit_mov_rr(b, 8, 2)
    stage1_native_obj_emit_alu_rr(b, 0x39, 6, 8)
    stage1_native_obj_emit_jcc_to(b, 0x3, min_done)
    stage1_native_obj_emit_mov_rr(b, 8, 6)
    stage1_native_obj_define_internal_label(b, min_done)
    stage1_native_obj_emit_alu_rr(b, 0x31, 7, 7)
    stage1_native_obj_define_internal_label(b, scan_loop)
    stage1_native_obj_emit_alu_rr(b, 0x39, 7, 8)
    stage1_native_obj_emit_jcc_to(b, 0x3, len_cmp)
    stage1_native_obj_emit_movzx_byte_base_index(b, 9, 0, 7)
    stage1_native_obj_emit_movzx_byte_base_index(b, 10, 1, 7)
    stage1_native_obj_emit_alu_rr(b, 0x39, 9, 10)
    stage1_native_obj_emit_jcc_to(b, 0x5, diff)
    stage1_native_obj_emit_alu64_imm8(b, 0, 7, 1)
    stage1_native_obj_emit_jmp_to(b, scan_loop)
    stage1_native_obj_define_internal_label(b, diff)
    stage1_native_obj_emit_jmp_to(b, finish)
    stage1_native_obj_define_internal_label(b, len_cmp)
    stage1_native_obj_emit_alu_rr(b, 0x39, 2, 6)
    stage1_native_obj_define_internal_label(b, finish)
    stage1_native_obj_emit_setcc_rax(b, cc)
    stage1_native_obj_emit_jmp_to(b, done)
    stage1_native_obj_define_internal_label(b, done)
}

// rax = NativeString* -> rax = UTF-8 code point count (counts bytes whose top
// two bits are not 10, matching x_utf8_len).
function stage1_native_obj_emit_string_length(mutable b: Stage1NativeObjBuilder) {
    let scan_loop = stage1_native_obj_new_internal_label(b)
    let skip = stage1_native_obj_new_internal_label(b)
    let done = stage1_native_obj_new_internal_label(b)
    stage1_native_obj_emit_mov_r64_deref(b, 2, 0)
    stage1_native_obj_emit_alu64_imm8(b, 0, 0, 8)
    stage1_native_obj_emit_mov_rr(b, 6, 0)
    stage1_native_obj_emit_mov_rr(b, 7, 6)
    stage1_native_obj_emit_alu_rr(b, 0x01, 7, 2)
    stage1_native_obj_emit_alu_rr(b, 0x31, 0, 0)
    stage1_native_obj_define_internal_label(b, scan_loop)
    stage1_native_obj_emit_alu_rr(b, 0x39, 6, 7)
    stage1_native_obj_emit_jcc_to(b, 0x3, done)
    stage1_native_obj_emit_movzx_byte_base_disp(b, 1, 6, 0)
    stage1_native_obj_emit_alu32_imm32(b, 4, 1, 0xC0)
    stage1_native_obj_emit_alu32_imm32(b, 7, 1, 0x80)
    stage1_native_obj_emit_jcc_to(b, 0x4, skip)
    stage1_native_obj_emit_alu64_imm8(b, 0, 0, 1)
    stage1_native_obj_define_internal_label(b, skip)
    stage1_native_obj_emit_alu64_imm8(b, 0, 6, 1)
    stage1_native_obj_emit_jmp_to(b, scan_loop)
    stage1_native_obj_define_internal_label(b, done)
}

// ---------------------------------------------------------------- OS builtin emission

// Inline Linux x86_64 write(1, ptr + 8, *(u64 *)ptr) for write_string.
function stage1_native_obj_emit_linux_write_string(mutable b: Stage1NativeObjBuilder, slot: integer) {
    stage1_native_obj_emit_load_slot(b, slot, 6)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x8B)
    stage1_native_obj_emit_u8(b, 0x16)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x83)
    stage1_native_obj_emit_u8(b, 0xC6)
    stage1_native_obj_emit_u8(b, 0x08)
    stage1_native_obj_emit_u8(b, 0xBF)
    stage1_native_obj_emit_u32(b, 1)
    stage1_native_obj_emit_u8(b, 0xB8)
    stage1_native_obj_emit_u32(b, 1)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x05)
}

// Inline Linux x86_64 print: write the string bytes then one '\n' byte.
function stage1_native_obj_emit_linux_print(mutable b: Stage1NativeObjBuilder, slot: integer) {
    stage1_native_obj_emit_load_slot(b, slot, 6)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x8B)
    stage1_native_obj_emit_u8(b, 0x16)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x83)
    stage1_native_obj_emit_u8(b, 0xC6)
    stage1_native_obj_emit_u8(b, 0x08)
    stage1_native_obj_emit_u8(b, 0xBF)
    stage1_native_obj_emit_u32(b, 1)
    stage1_native_obj_emit_u8(b, 0xB8)
    stage1_native_obj_emit_u32(b, 1)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x05)
    stage1_native_obj_emit_u8(b, 0x6A)
    stage1_native_obj_emit_u8(b, 0x0A)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x89)
    stage1_native_obj_emit_u8(b, 0xE6)
    stage1_native_obj_emit_u8(b, 0xBA)
    stage1_native_obj_emit_u32(b, 1)
    stage1_native_obj_emit_u8(b, 0xBF)
    stage1_native_obj_emit_u32(b, 1)
    stage1_native_obj_emit_u8(b, 0xB8)
    stage1_native_obj_emit_u32(b, 1)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x05)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x83)
    stage1_native_obj_emit_u8(b, 0xC4)
    stage1_native_obj_emit_u8(b, 0x08)
}

function stage1_native_obj_helper_builder(name: string) -> Stage1NativeObjBuilder {
    let empty_strings: [string] = []
    let empty_offsets: [integer] = []
    let empty_kinds: [Stage1XirScalarKind] = []
    let empty_defined: [string] = []
    let empty_sigs: [Stage1NativeObjFuncSig] = []
    let empty_globals: [string] = []
    let empty_global_strings: [boolean] = []
    let empty_global_kinds: [Stage1XirScalarKind] = []
    let empty_records: [Stage1XirRecordMeta] = []
    let empty_record_kinds: [Stage1NativeObjRecordFieldKind] = []
    let empty_record_strings: [boolean] = []
    return stage1_native_obj_builder_new(
        Stage1NativeObjTarget.not_coff, 0, name, empty_strings, empty_offsets, empty_kinds,
        empty_defined, Stage1XirScalarKind.sk_unknown, empty_sigs,
        empty_globals, empty_global_strings, empty_global_kinds,
        empty_records, empty_record_kinds, empty_record_strings, false)
}

// Emits a Win64 IAT call: FF 15 disp32, with a nork_pe_import_call relocation
// recorded for the linker to patch against kernel32!name in .idata.
function stage1_native_obj_emit_pe_import_call(mutable b: Stage1NativeObjBuilder, import_name: string) {
    stage1_native_obj_emit_u8(b, 0xFF)
    stage1_native_obj_emit_u8(b, 0x15)
    let offset = bytes.length(b.nob_out)
    stage1_native_obj_emit_u32(b, 0)
    b.nob_relocs.push(Stage1NativeObjLocalReloc(
        nolr_offset: offset,
        nolr_symbol: STAGE1_NATIVE_OBJ_IMPORT_SYMBOL_PREFIX + import_name,
        nolr_kind: Stage1NativeObjRelocKind.nork_pe_import_call,
        nolr_string_index: -1))
    return
}

// Win64 print helper: writes the NativeString bytes then '\n' using
// kernel32!GetStdHandle and two kernel32!WriteFile calls.
function stage1_native_obj_build_print_helper() -> Stage1NativeObjBuiltFunction {
    let name = STAGE1_NATIVE_OBJ_HELPER_PRINT
    let mutable b = stage1_native_obj_helper_builder(name)
    stage1_native_obj_emit_prologue(b, 80)
    stage1_native_obj_emit_rbp_mem(b, 0x89, 1, -8)
    stage1_native_obj_emit_u8(b, 0xC6)
    stage1_native_obj_emit_u8(b, 0x45)
    stage1_native_obj_emit_u8(b, 0xE0)
    stage1_native_obj_emit_u8(b, 0x0A)
    stage1_native_obj_emit_u8(b, 0xB9)
    stage1_native_obj_emit_u32(b, 0xFFFFFFF5)
    stage1_native_obj_emit_pe_import_call(b, "GetStdHandle")
    stage1_native_obj_emit_rbp_mem(b, 0x89, 0, -16)
    stage1_native_obj_emit_mov_rr(b, 1, 0)
    stage1_native_obj_emit_rbp_mem(b, 0x8B, 2, -8)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x83)
    stage1_native_obj_emit_u8(b, 0xC2)
    stage1_native_obj_emit_u8(b, 0x08)
    stage1_native_obj_emit_rbp_mem(b, 0x8B, 0, -8)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x8B)
    stage1_native_obj_emit_u8(b, 0x00)
    stage1_native_obj_emit_mov_rr(b, 8, 0)
    stage1_native_obj_emit_u8(b, 0x4C)
    stage1_native_obj_emit_u8(b, 0x8D)
    stage1_native_obj_emit_u8(b, 0x4D)
    stage1_native_obj_emit_u8(b, 0xE8)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0xC7)
    stage1_native_obj_emit_u8(b, 0x44)
    stage1_native_obj_emit_u8(b, 0x24)
    stage1_native_obj_emit_u8(b, 0x20)
    stage1_native_obj_emit_u32(b, 0)
    stage1_native_obj_emit_pe_import_call(b, "WriteFile")
    stage1_native_obj_emit_rbp_mem(b, 0x8B, 1, -16)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x8D)
    stage1_native_obj_emit_u8(b, 0x55)
    stage1_native_obj_emit_u8(b, 0xE0)
    stage1_native_obj_emit_u8(b, 0x41)
    stage1_native_obj_emit_u8(b, 0xB8)
    stage1_native_obj_emit_u32(b, 1)
    stage1_native_obj_emit_u8(b, 0x4C)
    stage1_native_obj_emit_u8(b, 0x8D)
    stage1_native_obj_emit_u8(b, 0x4D)
    stage1_native_obj_emit_u8(b, 0xE8)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0xC7)
    stage1_native_obj_emit_u8(b, 0x44)
    stage1_native_obj_emit_u8(b, 0x24)
    stage1_native_obj_emit_u8(b, 0x20)
    stage1_native_obj_emit_u32(b, 0)
    stage1_native_obj_emit_pe_import_call(b, "WriteFile")
    stage1_native_obj_emit_return_none(b)
    stage1_native_obj_resolve_fixups(b)
    return Stage1NativeObjBuiltFunction(
        nobf_name: name,
        nobf_code: b.nob_out,
        nobf_frame_size: 80,
        nobf_relocs: stage1_native_obj_sort_relocs(b.nob_relocs))
}

// Win64 write_string helper: skips empty strings, then writes the bytes with
// kernel32!GetStdHandle and one kernel32!WriteFile call.
function stage1_native_obj_build_write_helper() -> Stage1NativeObjBuiltFunction {
    let name = STAGE1_NATIVE_OBJ_HELPER_WRITE
    let mutable b = stage1_native_obj_helper_builder(name)
    stage1_native_obj_emit_prologue(b, 80)
    stage1_native_obj_emit_rbp_mem(b, 0x89, 1, -8)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x8B)
    stage1_native_obj_emit_u8(b, 0x01)
    stage1_native_obj_emit_alu_rr(b, 0x85, 0, 0)
    let done = stage1_native_obj_new_internal_label(b)
    stage1_native_obj_emit_jcc_to(b, 0x4, done)
    stage1_native_obj_emit_u8(b, 0xB9)
    stage1_native_obj_emit_u32(b, 0xFFFFFFF5)
    stage1_native_obj_emit_pe_import_call(b, "GetStdHandle")
    stage1_native_obj_emit_rbp_mem(b, 0x89, 0, -16)
    stage1_native_obj_emit_mov_rr(b, 1, 0)
    stage1_native_obj_emit_rbp_mem(b, 0x8B, 2, -8)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x83)
    stage1_native_obj_emit_u8(b, 0xC2)
    stage1_native_obj_emit_u8(b, 0x08)
    stage1_native_obj_emit_rbp_mem(b, 0x8B, 0, -8)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0x8B)
    stage1_native_obj_emit_u8(b, 0x00)
    stage1_native_obj_emit_mov_rr(b, 8, 0)
    stage1_native_obj_emit_u8(b, 0x4C)
    stage1_native_obj_emit_u8(b, 0x8D)
    stage1_native_obj_emit_u8(b, 0x4D)
    stage1_native_obj_emit_u8(b, 0xE8)
    stage1_native_obj_emit_u8(b, 0x48)
    stage1_native_obj_emit_u8(b, 0xC7)
    stage1_native_obj_emit_u8(b, 0x44)
    stage1_native_obj_emit_u8(b, 0x24)
    stage1_native_obj_emit_u8(b, 0x20)
    stage1_native_obj_emit_u32(b, 0)
    stage1_native_obj_emit_pe_import_call(b, "WriteFile")
    stage1_native_obj_define_internal_label(b, done)
    stage1_native_obj_emit_return_none(b)
    stage1_native_obj_resolve_fixups(b)
    return Stage1NativeObjBuiltFunction(
        nobf_name: name,
        nobf_code: b.nob_out,
        nobf_frame_size: 80,
        nobf_relocs: stage1_native_obj_sort_relocs(b.nob_relocs))
}

// Win64 exit helper: calls kernel32!ExitProcess with status in rcx.
function stage1_native_obj_build_exit_helper() -> Stage1NativeObjBuiltFunction {
    let name = STAGE1_NATIVE_OBJ_HELPER_EXIT
    let mutable b = stage1_native_obj_helper_builder(name)
    stage1_native_obj_emit_prologue(b, 32)
    stage1_native_obj_emit_pe_import_call(b, "ExitProcess")
    stage1_native_obj_emit_return_none(b)
    stage1_native_obj_resolve_fixups(b)
    return Stage1NativeObjBuiltFunction(
        nobf_name: name,
        nobf_code: b.nob_out,
        nobf_frame_size: 32,
        nobf_relocs: stage1_native_obj_sort_relocs(b.nob_relocs))
}

// Builder for the heap allocator helper: target-specific, no strings, globals,
// records or function signatures, and no defined functions.
function stage1_native_obj_heap_helper_builder(name: string, target: Stage1NativeObjTarget) -> Stage1NativeObjBuilder {
    let empty_strings: [string] = []
    let empty_offsets: [integer] = []
    let empty_kinds: [Stage1XirScalarKind] = []
    let empty_defined: [string] = []
    let empty_sigs: [Stage1NativeObjFuncSig] = []
    let empty_globals: [string] = []
    let empty_global_strings: [boolean] = []
    let empty_global_kinds: [Stage1XirScalarKind] = []
    let empty_records: [Stage1XirRecordMeta] = []
    let empty_record_kinds: [Stage1NativeObjRecordFieldKind] = []
    let empty_record_strings: [boolean] = []
    return stage1_native_obj_builder_new(
        target, 0, name, empty_strings, empty_offsets, empty_kinds,
        empty_defined, Stage1XirScalarKind.sk_unknown, empty_sigs,
        empty_globals, empty_global_strings, empty_global_kinds,
        empty_records, empty_record_kinds, empty_record_strings, false)
}

// Pure-native bump heap allocator helper ".L.native.heap_alloc" (mirrors
// stage1_native's __x_native_heap_alloc): alloc(size) rounds size up to 16
// bytes (minimum 16), bumps a 16-byte `{ cursor, limit }` heap state located
// at the local ".L.heap_state" symbol in ".data" (referenced by absolute
// relocations), and obtains a fresh chunk of max(page-rounded need, 64 KiB)
// with kernel32!VirtualAlloc on COFF targets or the Linux mmap(2) syscall on
// ELF targets.  Allocation failure or size overflow executes ud2.  The helper
// uses only caller-saved registers and keeps rsp 16-byte aligned at nested
// calls.
function stage1_native_obj_build_heap_alloc_helper(target: Stage1NativeObjTarget) -> Stage1NativeObjBuiltFunction {
    let name = STAGE1_NATIVE_OBJ_HEAP_ALLOC_HELPER
    let mutable b = stage1_native_obj_heap_helper_builder(name, target)
    let trap = stage1_native_obj_new_internal_label(b)
    let grow = stage1_native_obj_new_internal_label(b)
    let need_ok = stage1_native_obj_new_internal_label(b)
    let chunk_ok = stage1_native_obj_new_internal_label(b)
    let done = stage1_native_obj_new_internal_label(b)
    stage1_native_obj_emit_prologue(b, 48)
    // rax = size (first integer argument)
    stage1_native_obj_emit_mov_rr(b, 0, stage1_native_obj_param_reg(target, 0))
    // rdx = size + 15; trap on overflow; rdx &= -16; if 0 -> 16
    stage1_native_obj_emit_mov_rr(b, 2, 0)
    stage1_native_obj_emit_alu64_imm8(b, 0, 2, 15)
    stage1_native_obj_emit_jcc_to(b, 0x2, trap)
    stage1_native_obj_emit_alu64_imm8(b, 4, 2, 0xF0)
    stage1_native_obj_emit_alu_rr(b, 0x85, 2, 2)
    stage1_native_obj_emit_jcc_to(b, 0x5, need_ok)
    stage1_native_obj_emit_mov_r_imm64(b, 2, 16)
    stage1_native_obj_define_internal_label(b, need_ok)
    // [rbp-8] = aligned need
    stage1_native_obj_emit_rbp_mem(b, 0x89, 2, -8)
    // r8 = heap state; r9 = cursor; r11 = limit
    stage1_native_obj_emit_heap_state_address(b, 8)
    stage1_native_obj_emit_mov_r64_base_disp(b, 9, 8, 0)
    stage1_native_obj_emit_mov_r64_base_disp(b, 11, 8, 8)
    // r10 = cursor + need; overflow -> grow
    stage1_native_obj_emit_mov_rr(b, 10, 9)
    stage1_native_obj_emit_alu_rr(b, 0x01, 10, 2)
    stage1_native_obj_emit_jcc_to(b, 0x2, grow)
    // if new cursor > limit -> grow
    stage1_native_obj_emit_alu_rr(b, 0x39, 10, 11)
    stage1_native_obj_emit_jcc_to(b, 0x7, grow)
    // state.cursor = new cursor; return old cursor
    stage1_native_obj_emit_store_r64_base_disp(b, 8, 0, 10)
    stage1_native_obj_emit_mov_rr(b, 0, 9)
    stage1_native_obj_emit_jmp_to(b, done)
    stage1_native_obj_define_internal_label(b, grow)
    // rdx = max(round_up_page(need), 65536)
    stage1_native_obj_emit_rbp_mem(b, 0x8B, 2, -8)
    stage1_native_obj_emit_mov_r32_imm32(b, 1, 4095)
    stage1_native_obj_emit_alu_rr(b, 0x01, 2, 1)
    stage1_native_obj_emit_jcc_to(b, 0x2, trap)
    stage1_native_obj_emit_shift64_imm8(b, 5, 2, 12)
    stage1_native_obj_emit_shift64_imm8(b, 4, 2, 12)
    stage1_native_obj_emit_mov_r32_imm32(b, 1, STAGE1_NATIVE_OBJ_HEAP_CHUNK_SIZE)
    stage1_native_obj_emit_alu_rr(b, 0x39, 2, 1)
    stage1_native_obj_emit_jcc_to(b, 0x3, chunk_ok)
    stage1_native_obj_emit_mov_r32_imm32(b, 2, STAGE1_NATIVE_OBJ_HEAP_CHUNK_SIZE)
    stage1_native_obj_define_internal_label(b, chunk_ok)
    // [rbp-16] = chunk size
    stage1_native_obj_emit_rbp_mem(b, 0x89, 2, -16)
    if stage1_native_obj_target_is_elf(target) then {
        // mmap(NULL, chunk_size, PROT_READ|PROT_WRITE, MAP_PRIVATE|MAP_ANONYMOUS, -1, 0)
        stage1_native_obj_emit_mov_r32_imm32(b, 0, 9)
        stage1_native_obj_emit_alu_rr(b, 0x31, 7, 7)
        stage1_native_obj_emit_rbp_mem(b, 0x8B, 6, -16)
        stage1_native_obj_emit_mov_r32_imm32(b, 2, 3)
        stage1_native_obj_emit_mov_r32_imm32(b, 10, 0x22)
        stage1_native_obj_emit_mov_r_imm64(b, 8, -1)
        stage1_native_obj_emit_alu_rr(b, 0x31, 9, 9)
        stage1_native_obj_emit_u8(b, 0x0F)
        stage1_native_obj_emit_u8(b, 0x05)
        stage1_native_obj_emit_alu_rr(b, 0x85, 0, 0)
        stage1_native_obj_emit_jcc_to(b, 0x8, trap)
    } else {
        // VirtualAlloc(NULL, chunk_size, MEM_COMMIT|MEM_RESERVE, PAGE_READWRITE)
        stage1_native_obj_emit_alu_rr(b, 0x31, 1, 1)
        stage1_native_obj_emit_rbp_mem(b, 0x8B, 2, -16)
        stage1_native_obj_emit_mov_r32_imm32(b, 8, 0x3000)
        stage1_native_obj_emit_mov_r32_imm32(b, 9, 4)
        stage1_native_obj_emit_pe_import_call(b, "VirtualAlloc")
        stage1_native_obj_emit_alu_rr(b, 0x85, 0, 0)
        stage1_native_obj_emit_jcc_to(b, 0x4, trap)
    }
    // rax = chunk base.  r11 = base + chunk_size; r10 = base + need
    stage1_native_obj_emit_rbp_mem(b, 0x8B, 2, -16)
    stage1_native_obj_emit_mov_rr(b, 11, 0)
    stage1_native_obj_emit_alu_rr(b, 0x01, 11, 2)
    stage1_native_obj_emit_jcc_to(b, 0x2, trap)
    stage1_native_obj_emit_rbp_mem(b, 0x8B, 2, -8)
    stage1_native_obj_emit_mov_rr(b, 10, 0)
    stage1_native_obj_emit_alu_rr(b, 0x01, 10, 2)
    stage1_native_obj_emit_jcc_to(b, 0x2, trap)
    stage1_native_obj_emit_heap_state_address(b, 8)
    stage1_native_obj_emit_store_r64_base_disp(b, 8, 0, 10)
    stage1_native_obj_emit_store_r64_base_disp(b, 8, 8, 11)
    stage1_native_obj_emit_jmp_to(b, done)
    stage1_native_obj_define_internal_label(b, trap)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x0B)
    stage1_native_obj_emit_u8(b, 0x31)
    stage1_native_obj_emit_u8(b, 0xC0)
    stage1_native_obj_define_internal_label(b, done)
    stage1_native_obj_emit_epilogue(b)
    stage1_native_obj_resolve_fixups(b)
    return Stage1NativeObjBuiltFunction(
        nobf_name: name,
        nobf_code: b.nob_out,
        nobf_frame_size: 48,
        nobf_relocs: stage1_native_obj_sort_relocs(b.nob_relocs))
}

// ---------------------------------------------------------------- instruction lowering

// Loads src into rax, tests it, and emits a rel32 condition code jump.
function stage1_native_obj_emit_jump_if(mutable b: Stage1NativeObjBuilder, src: integer, cc: integer, label: integer) {
    stage1_native_obj_emit_load_slot(b, src, 0)
    stage1_native_obj_emit_alu_rr(b, 0x85, 0, 0)
    let offset = stage1_native_obj_emit_jcc_placeholder(b, cc)
    b.nob_fixups.push(Stage1NativeObjFixup(nofx_offset: offset, nofx_label: label))
}

// Inline UTF-8 scalar lookup for i_typed_string_get.  The object slot holds a
// NativeString pointer { u64 len; u8 bytes[len] } and the index slot a signed
// 64-bit character index; the code point is left zero-extended in rax.
// Negative or out-of-range indices branch to an inline ud2 trap.  This mirrors
// the stage1_native implementation byte-for-byte in behavior.
function stage1_native_obj_emit_typed_string_get(mutable b: Stage1NativeObjBuilder, obj_slot: integer, index_slot: integer) {
    let count_loop = stage1_native_obj_new_internal_label(b)
    let count_done = stage1_native_obj_new_internal_label(b)
    let count_skip = stage1_native_obj_new_internal_label(b)
    let scan_loop = stage1_native_obj_new_internal_label(b)
    let inner = stage1_native_obj_new_internal_label(b)
    let inner_done = stage1_native_obj_new_internal_label(b)
    let decode = stage1_native_obj_new_internal_label(b)
    let try3 = stage1_native_obj_new_internal_label(b)
    let try4 = stage1_native_obj_new_internal_label(b)
    let trap = stage1_native_obj_new_internal_label(b)
    let done = stage1_native_obj_new_internal_label(b)
    // rsi = NativeString*, rcx = index
    stage1_native_obj_emit_load_slot(b, obj_slot, 6)
    stage1_native_obj_emit_load_slot(b, index_slot, 1)
    // if index < 0 -> trap
    stage1_native_obj_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_obj_emit_jcc_to(b, 0x8, trap)
    // rdx = len; rsi = data; rdi = end = data + len
    stage1_native_obj_emit_mov_r64_deref(b, 2, 6)
    stage1_native_obj_emit_alu64_imm8(b, 0, 6, 8)
    stage1_native_obj_emit_mov_rr(b, 7, 6)
    stage1_native_obj_emit_alu_rr(b, 0x01, 7, 2)
    // Pass 1: rax = x_utf8_len(data, len): count bytes whose top two bits
    // are not 10.  r8 is the scan cursor.
    stage1_native_obj_emit_u8(b, 0x31)
    stage1_native_obj_emit_u8(b, 0xC0)
    stage1_native_obj_emit_mov_rr(b, 8, 6)
    stage1_native_obj_define_internal_label(b, count_loop)
    stage1_native_obj_emit_alu_rr(b, 0x39, 8, 7)
    stage1_native_obj_emit_jcc_to(b, 0x3, count_done)
    stage1_native_obj_emit_movzx_byte_base_disp(b, 2, 8, 0)
    stage1_native_obj_emit_alu32_imm32(b, 4, 2, 0xC0)
    stage1_native_obj_emit_alu32_imm32(b, 7, 2, 0x80)
    stage1_native_obj_emit_jcc_to(b, 0x4, count_skip)
    stage1_native_obj_emit_alu64_imm8(b, 0, 0, 1)
    stage1_native_obj_define_internal_label(b, count_skip)
    stage1_native_obj_emit_alu64_imm8(b, 0, 8, 1)
    stage1_native_obj_emit_jmp_to(b, count_loop)
    stage1_native_obj_define_internal_label(b, count_done)
    // if index >= codepoint count -> trap
    stage1_native_obj_emit_alu_rr(b, 0x39, 1, 0)
    stage1_native_obj_emit_jcc_to(b, 0x3, trap)
    stage1_native_obj_define_internal_label(b, scan_loop)
    // if cur >= end -> trap (bounds safety for malformed continuation runs)
    stage1_native_obj_emit_alu_rr(b, 0x39, 6, 7)
    stage1_native_obj_emit_jcc_to(b, 0x3, trap)
    // if count == 0 -> decode
    stage1_native_obj_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_obj_emit_jcc_to(b, 0x4, decode)
    // advance to the next scalar: cur++ then skip continuation bytes
    stage1_native_obj_emit_alu64_imm8(b, 0, 6, 1)
    stage1_native_obj_define_internal_label(b, inner)
    stage1_native_obj_emit_alu_rr(b, 0x39, 6, 7)
    stage1_native_obj_emit_jcc_to(b, 0x3, inner_done)
    stage1_native_obj_emit_movzx_byte_base_disp(b, 0, 6, 0)
    stage1_native_obj_emit_alu32_imm32(b, 4, 0, 0xC0)
    stage1_native_obj_emit_alu32_imm32(b, 7, 0, 0x80)
    stage1_native_obj_emit_jcc_to(b, 0x5, inner_done)
    stage1_native_obj_emit_alu64_imm8(b, 0, 6, 1)
    stage1_native_obj_emit_jmp_to(b, inner)
    stage1_native_obj_define_internal_label(b, inner_done)
    stage1_native_obj_emit_alu64_imm8(b, 5, 1, 1)
    stage1_native_obj_emit_jmp_to(b, scan_loop)
    stage1_native_obj_define_internal_label(b, decode)
    // eax = b0
    stage1_native_obj_emit_movzx_byte_base_disp(b, 0, 6, 0)
    // b0 < 0x80 -> done (eax already the code point)
    stage1_native_obj_emit_alu32_imm32(b, 7, 0, 0x80)
    stage1_native_obj_emit_jcc_to(b, 0x2, done)
    // 2-byte sequence: (b0 & 0xE0) == 0xC0
    stage1_native_obj_emit_mov_rr(b, 2, 0)
    stage1_native_obj_emit_alu32_imm32(b, 4, 2, 0xE0)
    stage1_native_obj_emit_alu32_imm32(b, 7, 2, 0xC0)
    stage1_native_obj_emit_jcc_to(b, 0x5, try3)
    // require cur + 1 < end
    stage1_native_obj_emit_mov_rr(b, 2, 6)
    stage1_native_obj_emit_alu64_imm8(b, 0, 2, 1)
    stage1_native_obj_emit_alu_rr(b, 0x39, 2, 7)
    stage1_native_obj_emit_jcc_to(b, 0x3, done)
    // ecx = byte[cur + 1]; require continuation byte
    stage1_native_obj_emit_movzx_byte_base_disp(b, 1, 6, 1)
    stage1_native_obj_emit_mov_rr(b, 2, 1)
    stage1_native_obj_emit_alu32_imm32(b, 4, 2, 0xC0)
    stage1_native_obj_emit_alu32_imm32(b, 7, 2, 0x80)
    stage1_native_obj_emit_jcc_to(b, 0x5, done)
    // cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
    stage1_native_obj_emit_alu32_imm32(b, 4, 0, 0x1F)
    stage1_native_obj_emit_shl32_imm8(b, 0, 6)
    stage1_native_obj_emit_alu32_imm32(b, 4, 1, 0x3F)
    stage1_native_obj_emit_alu_rr(b, 0x09, 0, 1)
    stage1_native_obj_emit_jmp_to(b, done)
    // 3-byte sequence: (b0 & 0xF0) == 0xE0
    stage1_native_obj_define_internal_label(b, try3)
    stage1_native_obj_emit_mov_rr(b, 2, 0)
    stage1_native_obj_emit_alu32_imm32(b, 4, 2, 0xF0)
    stage1_native_obj_emit_alu32_imm32(b, 7, 2, 0xE0)
    stage1_native_obj_emit_jcc_to(b, 0x5, try4)
    // require cur + 2 < end
    stage1_native_obj_emit_mov_rr(b, 2, 6)
    stage1_native_obj_emit_alu64_imm8(b, 0, 2, 2)
    stage1_native_obj_emit_alu_rr(b, 0x39, 2, 7)
    stage1_native_obj_emit_jcc_to(b, 0x3, done)
    // ecx = byte[cur + 1]; require continuation byte
    stage1_native_obj_emit_movzx_byte_base_disp(b, 1, 6, 1)
    stage1_native_obj_emit_mov_rr(b, 2, 1)
    stage1_native_obj_emit_alu32_imm32(b, 4, 2, 0xC0)
    stage1_native_obj_emit_alu32_imm32(b, 7, 2, 0x80)
    stage1_native_obj_emit_jcc_to(b, 0x5, done)
    // edx = byte[cur + 2]; continuation check using edi (end no longer needed)
    stage1_native_obj_emit_movzx_byte_base_disp(b, 2, 6, 2)
    stage1_native_obj_emit_mov_rr(b, 7, 2)
    stage1_native_obj_emit_alu32_imm32(b, 4, 7, 0xC0)
    stage1_native_obj_emit_alu32_imm32(b, 7, 7, 0x80)
    stage1_native_obj_emit_jcc_to(b, 0x5, done)
    // cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
    stage1_native_obj_emit_alu32_imm32(b, 4, 0, 0x0F)
    stage1_native_obj_emit_shl32_imm8(b, 0, 12)
    stage1_native_obj_emit_alu32_imm32(b, 4, 1, 0x3F)
    stage1_native_obj_emit_shl32_imm8(b, 1, 6)
    stage1_native_obj_emit_alu_rr(b, 0x09, 0, 1)
    stage1_native_obj_emit_alu32_imm32(b, 4, 2, 0x3F)
    stage1_native_obj_emit_alu_rr(b, 0x09, 0, 2)
    stage1_native_obj_emit_jmp_to(b, done)
    // 4-byte sequence: (b0 & 0xF8) == 0xF0
    stage1_native_obj_define_internal_label(b, try4)
    stage1_native_obj_emit_mov_rr(b, 2, 0)
    stage1_native_obj_emit_alu32_imm32(b, 4, 2, 0xF8)
    stage1_native_obj_emit_alu32_imm32(b, 7, 2, 0xF0)
    stage1_native_obj_emit_jcc_to(b, 0x5, done)
    // require cur + 3 < end
    stage1_native_obj_emit_mov_rr(b, 2, 6)
    stage1_native_obj_emit_alu64_imm8(b, 0, 2, 3)
    stage1_native_obj_emit_alu_rr(b, 0x39, 2, 7)
    stage1_native_obj_emit_jcc_to(b, 0x3, done)
    // ecx = byte[cur + 1]; require continuation byte
    stage1_native_obj_emit_movzx_byte_base_disp(b, 1, 6, 1)
    stage1_native_obj_emit_mov_rr(b, 2, 1)
    stage1_native_obj_emit_alu32_imm32(b, 4, 2, 0xC0)
    stage1_native_obj_emit_alu32_imm32(b, 7, 2, 0x80)
    stage1_native_obj_emit_jcc_to(b, 0x5, done)
    // edx = byte[cur + 2]; continuation check using edi
    stage1_native_obj_emit_movzx_byte_base_disp(b, 2, 6, 2)
    stage1_native_obj_emit_mov_rr(b, 7, 2)
    stage1_native_obj_emit_alu32_imm32(b, 4, 7, 0xC0)
    stage1_native_obj_emit_alu32_imm32(b, 7, 7, 0x80)
    stage1_native_obj_emit_jcc_to(b, 0x5, done)
    // edi = byte[cur + 3]; continuation check using esi (cur no longer needed)
    stage1_native_obj_emit_movzx_byte_base_disp(b, 7, 6, 3)
    stage1_native_obj_emit_mov_rr(b, 6, 7)
    stage1_native_obj_emit_alu32_imm32(b, 4, 6, 0xC0)
    stage1_native_obj_emit_alu32_imm32(b, 7, 6, 0x80)
    stage1_native_obj_emit_jcc_to(b, 0x5, done)
    // cp = ((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F)
    stage1_native_obj_emit_alu32_imm32(b, 4, 0, 0x07)
    stage1_native_obj_emit_shl32_imm8(b, 0, 18)
    stage1_native_obj_emit_alu32_imm32(b, 4, 1, 0x3F)
    stage1_native_obj_emit_shl32_imm8(b, 1, 12)
    stage1_native_obj_emit_alu_rr(b, 0x09, 0, 1)
    stage1_native_obj_emit_alu32_imm32(b, 4, 2, 0x3F)
    stage1_native_obj_emit_shl32_imm8(b, 2, 6)
    stage1_native_obj_emit_alu_rr(b, 0x09, 0, 2)
    stage1_native_obj_emit_alu32_imm32(b, 4, 7, 0x3F)
    stage1_native_obj_emit_alu_rr(b, 0x09, 0, 7)
    stage1_native_obj_emit_jmp_to(b, done)
    // trap: ud2 ; xor eax, eax
    stage1_native_obj_define_internal_label(b, trap)
    stage1_native_obj_emit_u8(b, 0x0F)
    stage1_native_obj_emit_u8(b, 0x0B)
    stage1_native_obj_emit_u8(b, 0x31)
    stage1_native_obj_emit_u8(b, 0xC0)
    stage1_native_obj_define_internal_label(b, done)
}

// ---------------------------------------------------------------- instruction lowering

// Calls the pure-native heap allocator helper (.L.native.heap_alloc) with
// `size` bytes; the returned 16-byte-aligned pointer is left in rax.
function stage1_native_obj_emit_record_alloc(mutable b: Stage1NativeObjBuilder, size: integer) {
    let arg0 = stage1_native_obj_param_reg(b.nob_target, 0)
    stage1_native_obj_emit_mov_r_imm64(b, arg0, size)
    let offset = stage1_native_obj_emit_call_placeholder(b)
    b.nob_relocs.push(Stage1NativeObjLocalReloc(
        nolr_offset: offset,
        nolr_symbol: STAGE1_NATIVE_OBJ_HEAP_ALLOC_HELPER,
        nolr_kind: Stage1NativeObjRelocKind.nork_call_internal,
        nolr_string_index: -1))
}

// True when a slot holds a float either by static kind or by dynamic slot-type
// tracking (the latter covers hand-built/init XIR without static kinds).
function stage1_native_obj_builder_slot_float_like(b: Stage1NativeObjBuilder, slot: integer) -> boolean {
    if stage1_native_obj_kind_is_float(stage1_native_obj_kind_at(b.nob_kinds, slot)) then {
        return true
    }
    return stage1_native_obj_slot_type_at(b, slot) == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT
}

function stage1_native_obj_lower_instr(mutable b: Stage1NativeObjBuilder, instr: Stage1XirInstr) {
    when instr is {
        Stage1XirInstr.i_label(label: label) => {
            if stage1_native_obj_is_internal_label(label) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "label L" + string(label) + " is in the reserved internal label range")
            }
            if stage1_native_obj_has_label(b.nob_labels, label) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "duplicate label L" + string(label))
            }
            b.nob_labels.push(Stage1NativeObjLabel(nol_label: label, nol_offset: bytes.length(b.nob_out)))
        }
        Stage1XirInstr.i_nop => { }
        Stage1XirInstr.i_const_int(payload: p) => {
            let dst_kind = stage1_native_obj_kind_at(b.nob_kinds, p.dst)
            if stage1_native_obj_kind_is_float(dst_kind) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_const_int destination slot t" + string(p.dst) + " has float kind; use i_const_float_bits")
            }
            stage1_native_obj_emit_mov_r_imm64(b, 0, p.value)
            stage1_native_obj_emit_store_slot(b, p.dst, 0)
            stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT)
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            let dst_kind = stage1_native_obj_kind_at(b.nob_kinds, p.dst)
            if stage1_native_obj_kind_is_known_nonfloat(dst_kind) or stage1_native_obj_slot_is_string(b.nob_string_slots, p.dst) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_const_float_bits destination slot t" + string(p.dst) + " has kind " + stage1_native_obj_slot_kind_text(b, p.dst) + "; expected float")
            }
            stage1_native_obj_emit_mov_r_imm64(b, 0, p.bits)
            stage1_native_obj_emit_store_slot(b, p.dst, 0)
            stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT)
            stage1_native_obj_slot_set_string(b.nob_string_slots, p.dst, false)
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            let dst_kind = stage1_native_obj_kind_at(b.nob_kinds, p.dst)
            if stage1_native_obj_kind_is_float(dst_kind) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_const_bool destination slot t" + string(p.dst) + " has float kind")
            }
            stage1_native_obj_emit_mov_r_imm64(b, 0, stage1_native_obj_bool_int(p.value))
            stage1_native_obj_emit_store_slot(b, p.dst, 0)
            stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT)
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            let dst_kind = stage1_native_obj_kind_at(b.nob_kinds, p.dst)
            if stage1_native_obj_kind_is_float(dst_kind) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_const_char destination slot t" + string(p.dst) + " has float kind")
            }
            stage1_native_obj_emit_mov_r_imm64(b, 0, p.value)
            stage1_native_obj_emit_store_slot(b, p.dst, 0)
            stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT)
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            if stage1_native_obj_kind_is_float(stage1_native_obj_kind_at(b.nob_kinds, p.dst)) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_const_string destination slot t" + string(p.dst) + " has float kind")
            }
            let idx = stage1_native_obj_find_string(b.nob_string_table, p.text)
            if idx < 0 or idx >= b.nob_string_offsets.length() then {
                stage1_native_obj_fail_internal("string constant is missing from the object string pool in function `" + b.nob_func + "`")
            }
            // mov rax, imm64 (48 B8 + 8 zero bytes); the imm64 field at
            // offset +2 receives the absolute string address via relocation.
            let field_offset = bytes.length(b.nob_out) + 2
            stage1_native_obj_emit_mov_r_imm64(b, 0, 0)
            stage1_native_obj_emit_store_slot(b, p.dst, 0)
            if p.dst >= 0 and p.dst < b.nob_nslots then {
                b.nob_string_slots[p.dst] = true
                b.nob_slot_types[p.dst] = STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT
            }
            b.nob_relocs.push(Stage1NativeObjLocalReloc(
                nolr_offset: field_offset,
                nolr_symbol: stage1_native_obj_string_symbol(idx),
                nolr_kind: Stage1NativeObjRelocKind.nork_string_address,
                nolr_string_index: idx))
        }
        Stage1XirInstr.i_move(payload: p) => {
            let src_str = stage1_native_obj_slot_is_string(b.nob_string_slots, p.src)
            let dst_str = stage1_native_obj_slot_is_string(b.nob_string_slots, p.dst)
            let src_kind = stage1_native_obj_kind_at(b.nob_kinds, p.src)
            let dst_kind = stage1_native_obj_kind_at(b.nob_kinds, p.dst)
            let src_type = stage1_native_obj_slot_type_at(b, p.src)
            let dst_type = stage1_native_obj_slot_type_at(b, p.dst)
            if src_str and not dst_str and stage1_native_obj_kind_is_known_nonfloat(dst_kind) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_move between slot t" + string(p.dst) + " (kind " + stage1_native_obj_kind_label(dst_kind) + ") and string slot t" + string(p.src) + " mixes string and numeric kinds")
            }
            if dst_str and not src_str then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_move between slot t" + string(p.dst) + " (string) and non-string slot t" + string(p.src) + " mixes string and numeric kinds")
            }
            if src_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT and dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_move between slot t" + string(p.dst) + " (kind " + stage1_native_obj_slot_kind_text(b, p.dst) + ") and slot t" + string(p.src) + " (kind " + stage1_native_obj_slot_kind_text(b, p.src) + ") mixes float and non-float kinds")
            }
            if src_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT and dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_move between slot t" + string(p.dst) + " (kind " + stage1_native_obj_slot_kind_text(b, p.dst) + ") and slot t" + string(p.src) + " (kind " + stage1_native_obj_slot_kind_text(b, p.src) + ") mixes float and non-float kinds")
            }
            if src_str and dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_move between slot t" + string(p.dst) + " (float) and string slot t" + string(p.src) + " mixes string and float kinds")
            }
            if dst_str and src_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_move between slot t" + string(p.dst) + " (string) and float slot t" + string(p.src) + " mixes string and float kinds")
            }
            stage1_native_obj_emit_load_slot(b, p.src, 0)
            stage1_native_obj_emit_store_slot(b, p.dst, 0)
            if p.dst >= 0 and p.dst < b.nob_nslots then {
                b.nob_string_slots[p.dst] = src_str
                let mutable merged = dst_type
                if src_type != STAGE1_NATIVE_OBJ_SLOT_TYPE_UNKNOWN then {
                    merged = src_type
                }
                if src_str then {
                    merged = STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT
                }
                b.nob_slot_types[p.dst] = merged
            }
        }
        Stage1XirInstr.i_unary(payload: p) => {
            let op = p.op
            if op != "+" and op != "-" and op != "~" and op != "not" then {
                stage1_native_obj_fail_lowering(b.nob_func, "unsupported unary operator `" + op + "`")
            }
            if stage1_native_obj_slot_is_string(b.nob_string_slots, p.src) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "operator `" + op + "` does not support string operand t" + string(p.src))
            }
            if stage1_native_obj_slot_is_string(b.nob_string_slots, p.dst) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "operator `" + op + "` cannot store its result in string slot t" + string(p.dst))
            }
            let src_type = stage1_native_obj_slot_type_at(b, p.src)
            let dst_type = stage1_native_obj_slot_type_at(b, p.dst)
            if src_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT then {
                if op == "~" or op == "not" then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "unary operator `" + op + "` does not support float operand t" + string(p.src))
                }
                if dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "unary operator `" + op + "` mixes float and non-float slot kinds")
                }
                stage1_native_obj_emit_load_slot(b, p.src, 0)
                if op == "-" then {
                    stage1_native_obj_emit_float_neg_op(b)
                }
                stage1_native_obj_emit_store_slot(b, p.dst, 0)
                stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT)
                return
            }
            if dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT then {
                if op == "~" or op == "not" then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "unary operator `" + op + "` cannot store its result in float slot t" + string(p.dst))
                }
                stage1_native_obj_fail_lowering(b.nob_func,
                    "unary operator `" + op + "` mixes float and non-float slot kinds")
            }
            stage1_native_obj_emit_load_slot(b, p.src, 0)
            stage1_native_obj_emit_unary_op(b, op)
            stage1_native_obj_emit_store_slot(b, p.dst, 0)
            stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT)
        }
        Stage1XirInstr.i_binary(payload: p) => {
            let op = p.op
            let is_cmp = op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">" or op == ">="
            let is_arith = op == "+" or op == "-" or op == "*" or op == "/"
            let mutable supported = is_cmp or is_arith
            if op == "%" or op == "&" or op == "|" or op == "^" or op == "<<" or op == ">>" or op == "and" or op == "or" then {
                supported = true
            }
            if not supported then {
                stage1_native_obj_fail_lowering(b.nob_func, "unsupported binary operator `" + op + "`")
            }
            let left_str = stage1_native_obj_slot_is_string(b.nob_string_slots, p.left)
            let right_str = stage1_native_obj_slot_is_string(b.nob_string_slots, p.right)
            let dst_str = stage1_native_obj_slot_is_string(b.nob_string_slots, p.dst)
            if is_cmp then {
                if dst_str then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "operator `" + op + "` cannot store its result in string slot t" + string(p.dst))
                }
                if left_str and right_str then {
                    let compare_dst_type = stage1_native_obj_slot_type_at(b, p.dst)
                    let compare_dst_kind = stage1_native_obj_kind_at(b.nob_kinds, p.dst)
                    if compare_dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or stage1_native_obj_kind_is_float(compare_dst_kind) then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "binary operator `" + op + "` cannot store its result in float slot t" + string(p.dst))
                    }
                    stage1_native_obj_emit_load_slot(b, p.left, 0)
                    stage1_native_obj_emit_load_slot(b, p.right, 1)
                    stage1_native_obj_emit_string_compare_op(b, op)
                    stage1_native_obj_emit_store_slot(b, p.dst, 0)
                    stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT)
                    return
                }
                if left_str or right_str then {
                    if left_str then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "binary operator `" + op + "` cannot compare string slot t" + string(p.left) + " with non-string slot t" + string(p.right) + " (kind " + stage1_native_obj_slot_kind_text(b, p.right) + ")")
                    }
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "binary operator `" + op + "` cannot compare non-string slot t" + string(p.left) + " (kind " + stage1_native_obj_slot_kind_text(b, p.left) + ") with string slot t" + string(p.right) + " (kind string)")
                }
            } else {
                if left_str then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "operator `" + op + "` does not support string operand t" + string(p.left))
                }
                if right_str then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "operator `" + op + "` does not support string operand t" + string(p.right))
                }
                if dst_str then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "operator `" + op + "` cannot store its result in string slot t" + string(p.dst))
                }
            }
            let left_type = stage1_native_obj_slot_type_at(b, p.left)
            let right_type = stage1_native_obj_slot_type_at(b, p.right)
            let dst_type = stage1_native_obj_slot_type_at(b, p.dst)
            let any_float = left_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or right_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT
            if any_float then {
                if is_cmp then {
                    if left_type != STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or right_type != STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "binary operator `" + op + "` mixes float and non-float operands")
                    }
                    if dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "binary operator `" + op + "` cannot store its result in float slot t" + string(p.dst))
                    }
                    stage1_native_obj_emit_load_slot(b, p.left, 0)
                    stage1_native_obj_emit_load_slot(b, p.right, 1)
                    stage1_native_obj_emit_float_compare_op(b, op)
                    stage1_native_obj_emit_store_slot(b, p.dst, 0)
                    stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT)
                    return
                }
                if is_arith then {
                    if left_type != STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or right_type != STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "binary operator `" + op + "` requires float operands and destination")
                    }
                    if dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "binary operator `" + op + "` requires float operands and destination")
                    }
                    stage1_native_obj_emit_load_slot(b, p.left, 0)
                    stage1_native_obj_emit_load_slot(b, p.right, 1)
                    stage1_native_obj_emit_float_arith_op(b, op)
                    stage1_native_obj_emit_store_slot(b, p.dst, 0)
                    stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT)
                    return
                }
                if left_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "operator `" + op + "` does not support float operand t" + string(p.left))
                }
                if right_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "operator `" + op + "` does not support float operand t" + string(p.right))
                }
                stage1_native_obj_fail_lowering(b.nob_func,
                    "operator `" + op + "` cannot store its result in float slot t" + string(p.dst))
            }
            stage1_native_obj_emit_load_slot(b, p.left, 0)
            stage1_native_obj_emit_load_slot(b, p.right, 1)
            stage1_native_obj_emit_binary_op(b, op)
            stage1_native_obj_emit_store_slot(b, p.dst, 0)
            stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT)
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            let src_kind = stage1_native_obj_kind_at(b.nob_kinds, p.src)
            let dst_kind = stage1_native_obj_kind_at(b.nob_kinds, p.dst)
            let src_type = stage1_native_obj_slot_type_at(b, p.src)
            let dst_type = stage1_native_obj_slot_type_at(b, p.dst)
            let src_str = stage1_native_obj_slot_is_string(b.nob_string_slots, p.src)
            let dst_str = stage1_native_obj_slot_is_string(b.nob_string_slots, p.dst)
            when p.ty is {
                Stage1XirTypetest.tt_float => {
                    if dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT or dst_str or stage1_native_obj_kind_is_known_nonfloat(dst_kind) then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "as_type to float requires float destination slot t" + string(p.dst) + " (kind " + stage1_native_obj_slot_kind_text(b, p.dst) + ")")
                    }
                    if src_str then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "as_type to float requires int or float source slot t" + string(p.src) + " (kind string)")
                    }
                    if src_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT then {
                        stage1_native_obj_emit_load_slot(b, p.src, 0)
                        stage1_native_obj_emit_store_slot(b, p.dst, 0)
                        stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT)
                        return
                    }
                    if src_type != STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT and stage1_native_obj_kind_allows_integer(src_kind) then {
                        stage1_native_obj_emit_load_slot(b, p.src, 0)
                        stage1_native_obj_emit_int_to_float_op(b)
                        stage1_native_obj_emit_store_slot(b, p.dst, 0)
                        stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT)
                        return
                    }
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "as_type to float requires int or float source slot t" + string(p.src) + " (kind " + stage1_native_obj_slot_kind_text(b, p.src) + ")")
                }
                Stage1XirTypetest.tt_integer => {
                    if dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or dst_str or stage1_native_obj_kind_is_float(dst_kind) then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "as_type to integer requires integer destination slot t" + string(p.dst) + " (kind " + stage1_native_obj_slot_kind_text(b, p.dst) + ")")
                    }
                    if not stage1_native_obj_kind_allows_integer(dst_kind) then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "as_type to integer requires integer destination slot t" + string(p.dst) + " (kind " + stage1_native_obj_slot_kind_text(b, p.dst) + ")")
                    }
                    if src_str then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "as_type to integer requires int or float source slot t" + string(p.src) + " (kind string)")
                    }
                    if src_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT then {
                        stage1_native_obj_emit_load_slot(b, p.src, 0)
                        stage1_native_obj_emit_float_to_int_op(b)
                        stage1_native_obj_emit_store_slot(b, p.dst, 0)
                        stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT)
                        return
                    }
                    if stage1_native_obj_kind_allows_integer(src_kind) then {
                        stage1_native_obj_emit_load_slot(b, p.src, 0)
                        stage1_native_obj_emit_store_slot(b, p.dst, 0)
                        stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT)
                        return
                    }
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "as_type to integer requires int or float source slot t" + string(p.src) + " (kind " + stage1_native_obj_slot_kind_text(b, p.src) + ")")
                }
                _ => {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "as_type target `" + stage1_xir.typetest_text(p.ty) + "` is not supported in function `" + b.nob_func + "`")
                }
            }
        }
        Stage1XirInstr.i_jump(label: label) => {
            let offset = stage1_native_obj_emit_jmp_placeholder(b)
            b.nob_fixups.push(Stage1NativeObjFixup(nofx_offset: offset, nofx_label: label))
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            if stage1_native_obj_slot_type_at(b, p.src) == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or stage1_native_obj_kind_is_float(stage1_native_obj_kind_at(b.nob_kinds, p.src)) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "jump condition slot t" + string(p.src) + " has float kind")
            }
            stage1_native_obj_emit_jump_if(b, p.src, 0x4, p.label)
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            if stage1_native_obj_slot_type_at(b, p.src) == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or stage1_native_obj_kind_is_float(stage1_native_obj_kind_at(b.nob_kinds, p.src)) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "jump condition slot t" + string(p.src) + " has float kind")
            }
            stage1_native_obj_emit_jump_if(b, p.src, 0x5, p.label)
        }
        Stage1XirInstr.i_call(payload: p) => {
            let nargs = p.args.length()
            let sig_idx = stage1_native_obj_find_sig(b.nob_sigs, p.name)
            if sig_idx >= 0 then {
                let sig = b.nob_sigs[sig_idx]
                let mutable check_n = nargs
                if check_n > sig.nofs_param_kinds.length() then {
                    check_n = sig.nofs_param_kinds.length()
                }
                let mutable ai2 = 0
                while ai2 < check_n {
                    let arg_slot = p.args[ai2]
                    let arg_type = stage1_native_obj_slot_type_at(b, arg_slot)
                    let arg_kind = stage1_native_obj_kind_at(b.nob_kinds, arg_slot)
                    let arg_str = stage1_native_obj_slot_is_string(b.nob_string_slots, arg_slot)
                    let pk = sig.nofs_param_kinds[ai2]
                    let mutable param_is_str = false
                    if ai2 < sig.nofs_param_strings.length() then {
                        param_is_str = sig.nofs_param_strings[ai2]
                    }
                    if param_is_str then {
                        if not arg_str then {
                            stage1_native_obj_fail_lowering(b.nob_func,
                                "call to `" + p.name + "` passes argument " + string(ai2) + " with kind " + stage1_native_obj_slot_kind_text(b, arg_slot) + "; expected string")
                        }
                    } else if stage1_native_obj_kind_is_float(pk) then {
                        if arg_str then {
                            stage1_native_obj_fail_lowering(b.nob_func,
                                "call to `" + p.name + "` passes argument " + string(ai2) + " with string slot t" + string(arg_slot) + "; expected float")
                        }
                        if arg_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT or stage1_native_obj_kind_is_known_nonfloat(arg_kind) then {
                            stage1_native_obj_fail_lowering(b.nob_func,
                                "call to `" + p.name + "` passes argument " + string(ai2) + " with kind " + stage1_native_obj_slot_kind_text(b, arg_slot) + "; expected float")
                        }
                    } else if stage1_native_obj_kind_is_known_nonfloat(pk) then {
                        if arg_str then {
                            stage1_native_obj_fail_lowering(b.nob_func,
                                "call to `" + p.name + "` passes argument " + string(ai2) + " with string slot t" + string(arg_slot) + "; expected " + stage1_native_obj_kind_label(pk))
                        }
                        if arg_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or stage1_native_obj_kind_is_float(arg_kind) then {
                            stage1_native_obj_fail_lowering(b.nob_func,
                                "call to `" + p.name + "` passes argument " + string(ai2) + " with float slot t" + string(arg_slot) + "; expected " + stage1_native_obj_kind_label(pk))
                        }
                    }
                    ai2 += 1
                }
                let dst_type = stage1_native_obj_slot_type_at(b, p.dst)
                let dst_kind = stage1_native_obj_kind_at(b.nob_kinds, p.dst)
                let dst_str = stage1_native_obj_slot_is_string(b.nob_string_slots, p.dst)
                if stage1_native_obj_kind_is_float(sig.nofs_ret_kind) then {
                    if dst_str then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "call to `" + p.name + "` returns float but destination slot t" + string(p.dst) + " is a string")
                    }
                    if dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT or stage1_native_obj_kind_is_known_nonfloat(dst_kind) then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "call to `" + p.name + "` returns kind float but destination slot t" + string(p.dst) + " has kind " + stage1_native_obj_slot_kind_text(b, p.dst))
                    }
                } else if stage1_native_obj_kind_is_known_nonfloat(sig.nofs_ret_kind) then {
                    if dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or stage1_native_obj_kind_is_float(dst_kind) then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "call to `" + p.name + "` returns kind " + stage1_native_obj_kind_label(sig.nofs_ret_kind) + " but destination slot t" + string(p.dst) + " has float kind")
                    }
                } else if sig.nofs_ret_is_string then {
                    if dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or stage1_native_obj_kind_is_float(dst_kind) then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "call to `" + p.name + "` returns a string but destination slot t" + string(p.dst) + " has float kind")
                    }
                    if stage1_native_obj_kind_is_known_nonfloat(dst_kind) then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "call to `" + p.name + "` returns a string but destination slot t" + string(p.dst) + " has kind " + stage1_native_obj_kind_label(dst_kind))
                    }
                }
            }
            let is_elf = stage1_native_obj_target_is_elf(b.nob_target)
            let mutable stack_total = 0
            let mutable stack_base = 0
            if nargs > 4 then {
                if is_elf then {
                    stack_total = stage1_native_obj_align16(8 * (nargs - 4))
                    stack_base = 0
                } else {
                    stack_total = stage1_native_obj_align16(STAGE1_NATIVE_OBJ_WIN64_SHADOW_SPACE + 8 * (nargs - 4))
                    stack_base = STAGE1_NATIVE_OBJ_WIN64_SHADOW_SPACE
                }
            } else if not is_elf then {
                // Win64 ABI: the caller always provides the 32-byte shadow
                // (home) space, including calls with <= 4 arguments.  Internal
                // generated callees ignore it; external Win64 callees rely on it.
                stack_total = STAGE1_NATIVE_OBJ_WIN64_SHADOW_SPACE
                stack_base = STAGE1_NATIVE_OBJ_WIN64_SHADOW_SPACE
            }
            if stack_total > 0 then {
                stage1_native_obj_emit_sub_rsp(b, stack_total)
            }
            let mutable si = 4
            while si < nargs {
                stage1_native_obj_emit_load_slot(b, p.args[si], 0)
                let disp = stack_base + 8 * (si - 4)
                stage1_native_obj_emit_store_rsp_disp(b, disp, 0)
                si += 1
            }
            let mutable reg_count = nargs
            if reg_count > 4 then {
                reg_count = 4
            }
            let mutable ai = 0
            while ai < reg_count {
                let reg = stage1_native_obj_param_reg(b.nob_target, ai)
                stage1_native_obj_emit_load_slot(b, p.args[ai], reg)
                ai += 1
            }
            let offset = stage1_native_obj_emit_call_placeholder(b)
            let mutable kind = Stage1NativeObjRelocKind.nork_call_external
            if stage1_native_obj_contains_name(b.nob_defined_functions, p.name) then {
                kind = Stage1NativeObjRelocKind.nork_call_internal
            }
            b.nob_relocs.push(Stage1NativeObjLocalReloc(
                nolr_offset: offset,
                nolr_symbol: p.name,
                nolr_kind: kind,
                nolr_string_index: -1))
            if stack_total > 0 then {
                stage1_native_obj_emit_add_rsp(b, stack_total)
            }
            stage1_native_obj_emit_store_slot(b, p.dst, 0)
            if sig_idx >= 0 then {
                let sig2 = b.nob_sigs[sig_idx]
                if stage1_native_obj_kind_is_float(sig2.nofs_ret_kind) then {
                    stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT)
                    stage1_native_obj_slot_set_string(b.nob_string_slots, p.dst, false)
                } else if sig2.nofs_ret_is_string then {
                    stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT)
                    stage1_native_obj_slot_set_string(b.nob_string_slots, p.dst, true)
                } else if stage1_native_obj_kind_is_known_nonfloat(sig2.nofs_ret_kind) then {
                    stage1_native_obj_slot_set_type(b, p.dst, STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT)
                }
            }
        }
        Stage1XirInstr.i_return(value: v) => {
            when v is {
                Option.some(value: slot) => {
                    let slot_type = stage1_native_obj_slot_type_at(b, slot)
                    let slot_kind = stage1_native_obj_kind_at(b.nob_kinds, slot)
                    let slot_str = stage1_native_obj_slot_is_string(b.nob_string_slots, slot)
                    if stage1_native_obj_kind_is_float(b.nob_ret_kind) then {
                        if slot_str then {
                            stage1_native_obj_fail_lowering(b.nob_func,
                                "i_return slot t" + string(slot) + " is a string but function `" + b.nob_func + "` returns kind float")
                        }
                        if slot_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT or stage1_native_obj_kind_is_known_nonfloat(slot_kind) then {
                            stage1_native_obj_fail_lowering(b.nob_func,
                                "i_return slot t" + string(slot) + " has kind " + stage1_native_obj_slot_kind_text(b, slot) + " but function `" + b.nob_func + "` returns kind float")
                        }
                    } else {
                        if slot_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or stage1_native_obj_kind_is_float(slot_kind) then {
                            stage1_native_obj_fail_lowering(b.nob_func,
                                "i_return slot t" + string(slot) + " has kind float but function `" + b.nob_func + "` returns kind " + stage1_native_obj_kind_label(b.nob_ret_kind))
                        }
                    }
                    stage1_native_obj_emit_load_slot(b, slot, 0)
                    stage1_native_obj_emit_epilogue(b)
                }
                Option.none => {
                    stage1_native_obj_emit_return_none(b)
                }
            }
        }
        Stage1XirInstr.i_typed_string_get(payload: p) => {
            if p.obj < 0 or p.obj >= b.nob_nslots or not b.nob_string_slots[p.obj] then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "instruction i_typed_string_get requires a string object (slot t" + string(p.obj) + " is not a known string)")
            }
            if p.index < 0 or p.index >= b.nob_nslots then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "slot t" + string(p.index) + " out of range (slots=" + string(b.nob_nslots) + ")")
            }
            if b.nob_string_slots[p.index] then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "instruction i_typed_string_get requires an integer index (slot t" + string(p.index) + " is a string)")
            }
            let index_kind = stage1_native_obj_kind_at(b.nob_kinds, p.index)
            if stage1_native_obj_slot_type_at(b, p.index) == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or not stage1_native_obj_kind_allows_integer(index_kind) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "instruction i_typed_string_get requires an integer index (slot t" + string(p.index) + " is not an integer)")
            }
            stage1_native_obj_emit_typed_string_get(b, p.obj, p.index)
            stage1_native_obj_emit_store_slot(b, p.dst, 0)
            if p.dst >= 0 and p.dst < b.nob_nslots then {
                b.nob_string_slots[p.dst] = false
                b.nob_slot_types[p.dst] = STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            let is_elf = stage1_native_obj_target_is_elf(b.nob_target)
            if p.name == "print" then {
                if p.args.length() != 1 then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "builtin `print` expects 1 argument, got " + string(p.args.length()))
                }
                let print_slot = p.args[0]
                if print_slot < 0 or print_slot >= b.nob_nslots or not b.nob_string_slots[print_slot] then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "builtin `print` requires a string argument (slot t" + string(print_slot) + " is not a known string)")
                }
                if is_elf then {
                    stage1_native_obj_emit_linux_print(b, print_slot)
                } else {
                    stage1_native_obj_emit_load_slot(b, print_slot, 1)
                    let offset = stage1_native_obj_emit_call_placeholder(b)
                    b.nob_relocs.push(Stage1NativeObjLocalReloc(
                        nolr_offset: offset,
                        nolr_symbol: STAGE1_NATIVE_OBJ_HELPER_PRINT,
                        nolr_kind: Stage1NativeObjRelocKind.nork_call_internal,
                        nolr_string_index: -1))
                }
                if p.dst >= 0 and p.dst < b.nob_nslots then {
                    stage1_native_obj_emit_mov_r_imm64(b, 0, 0)
                    stage1_native_obj_emit_store_slot(b, p.dst, 0)
                    b.nob_string_slots[p.dst] = false
                    b.nob_slot_types[p.dst] = STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT
                }
                return
            }
            if p.name == "write_string" then {
                if p.args.length() != 1 then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "builtin `write_string` expects 1 argument, got " + string(p.args.length()))
                }
                let ws_slot = p.args[0]
                if ws_slot < 0 or ws_slot >= b.nob_nslots or not b.nob_string_slots[ws_slot] then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "builtin `write_string` requires a string argument (slot t" + string(ws_slot) + " is not a known string)")
                }
                if is_elf then {
                    stage1_native_obj_emit_linux_write_string(b, ws_slot)
                } else {
                    stage1_native_obj_emit_load_slot(b, ws_slot, 1)
                    let offset = stage1_native_obj_emit_call_placeholder(b)
                    b.nob_relocs.push(Stage1NativeObjLocalReloc(
                        nolr_offset: offset,
                        nolr_symbol: STAGE1_NATIVE_OBJ_HELPER_WRITE,
                        nolr_kind: Stage1NativeObjRelocKind.nork_call_internal,
                        nolr_string_index: -1))
                }
                if p.dst >= 0 and p.dst < b.nob_nslots then {
                    stage1_native_obj_emit_mov_r_imm64(b, 0, 0)
                    stage1_native_obj_emit_store_slot(b, p.dst, 0)
                    b.nob_string_slots[p.dst] = false
                    b.nob_slot_types[p.dst] = STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT
                }
                return
            }
            if p.name == "length" then {
                if p.args.length() != 1 then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "builtin `length` expects 1 argument, got " + string(p.args.length()))
                }
                let len_slot = p.args[0]
                if len_slot < 0 or len_slot >= b.nob_nslots or not b.nob_string_slots[len_slot] then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "builtin `length` requires a string argument (slot t" + string(len_slot) + " is not a known string)")
                }
                if p.dst < 0 or p.dst >= b.nob_nslots then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "slot t" + string(p.dst) + " out of range (slots=" + string(b.nob_nslots) + ")")
                }
                if b.nob_string_slots[p.dst] then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "builtin `length` cannot store its result in string slot t" + string(p.dst))
                }
                let len_dst_kind = stage1_native_obj_kind_at(b.nob_kinds, p.dst)
                if stage1_native_obj_slot_type_at(b, p.dst) == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or not stage1_native_obj_kind_allows_integer(len_dst_kind) then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "builtin `length` requires an integer destination slot t" + string(p.dst) + " (kind " + stage1_native_obj_slot_kind_text(b, p.dst) + ")")
                }
                stage1_native_obj_emit_load_slot(b, len_slot, 0)
                stage1_native_obj_emit_string_length(b)
                stage1_native_obj_emit_store_slot(b, p.dst, 0)
                b.nob_string_slots[p.dst] = false
                b.nob_slot_types[p.dst] = STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT
                return
            }
            if p.name == "exit_program" or p.name == "exit" then {
                if p.args.length() != 1 then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "builtin `" + p.name + "` expects 1 argument, got " + string(p.args.length()))
                }
                let exit_slot = p.args[0]
                if exit_slot < 0 or exit_slot >= b.nob_nslots then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "slot t" + string(exit_slot) + " out of range (slots=" + string(b.nob_nslots) + ")")
                }
                if b.nob_string_slots[exit_slot] then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "builtin `" + p.name + "` requires an integer argument (slot t" + string(exit_slot) + " is a string)")
                }
                let exit_kind = stage1_native_obj_kind_at(b.nob_kinds, exit_slot)
                if stage1_native_obj_slot_type_at(b, exit_slot) == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or not stage1_native_obj_kind_allows_integer(exit_kind) then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "builtin `" + p.name + "` requires an integer argument (slot t" + string(exit_slot) + " is not an integer)")
                }
                if is_elf then {
                    stage1_native_obj_emit_load_slot(b, exit_slot, 7)
                    stage1_native_obj_emit_u8(b, 0xB8)
                    stage1_native_obj_emit_u32(b, 231)
                    stage1_native_obj_emit_u8(b, 0x0F)
                    stage1_native_obj_emit_u8(b, 0x05)
                } else {
                    stage1_native_obj_emit_load_slot(b, exit_slot, 1)
                    let offset = stage1_native_obj_emit_call_placeholder(b)
                    b.nob_relocs.push(Stage1NativeObjLocalReloc(
                        nolr_offset: offset,
                        nolr_symbol: STAGE1_NATIVE_OBJ_HELPER_EXIT,
                        nolr_kind: Stage1NativeObjRelocKind.nork_call_internal,
                        nolr_string_index: -1))
                }
                if p.dst >= 0 and p.dst < b.nob_nslots then {
                    stage1_native_obj_emit_mov_r_imm64(b, 0, 0)
                    stage1_native_obj_emit_store_slot(b, p.dst, 0)
                    b.nob_string_slots[p.dst] = false
                    b.nob_slot_types[p.dst] = STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT
                }
                return
            }
            stage1_native_obj_fail_lowering(b.nob_func,
                "unsupported builtin `" + p.name + "`")
        }
        Stage1XirInstr.i_get_global(payload: p) => {
            let gi = stage1_native_obj_find_string(b.nob_globals, p.name)
            if gi < 0 then {
                stage1_native_obj_fail_lowering(b.nob_func, "unknown global `" + p.name + "`")
            }
            if p.dst < 0 or p.dst >= b.nob_nslots then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "slot t" + string(p.dst) + " out of range (slots=" + string(b.nob_nslots) + ")")
            }
            let is_str = stage1_native_obj_global_is_string_at(b.nob_global_is_string, gi)
            let global_kind = stage1_native_obj_global_kind_at(b.nob_global_kinds, gi)
            let dst_type = stage1_native_obj_slot_type_at(b, p.dst)
            let dst_kind = stage1_native_obj_kind_at(b.nob_kinds, p.dst)
            if is_str then {
                if dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or stage1_native_obj_kind_is_float(dst_kind) then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "global `" + p.name + "` is a string but destination slot t" + string(p.dst) + " has float kind")
                }
            } else if stage1_native_obj_kind_is_float(global_kind) then {
                if stage1_native_obj_slot_is_string(b.nob_string_slots, p.dst) then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "global `" + p.name + "` has float kind but destination slot t" + string(p.dst) + " is a string")
                }
                if dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT or stage1_native_obj_kind_is_known_nonfloat(dst_kind) then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "global `" + p.name + "` has float kind but destination slot t" + string(p.dst) + " has kind " + stage1_native_obj_slot_kind_text(b, p.dst))
                }
            } else if stage1_native_obj_kind_is_known_nonfloat(global_kind) then {
                if dst_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or stage1_native_obj_kind_is_float(dst_kind) then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "global `" + p.name + "` has kind " + stage1_native_obj_kind_label(global_kind) + " but destination slot t" + string(p.dst) + " has float kind")
                }
            }
            let field_offset = bytes.length(b.nob_out) + 2
            stage1_native_obj_emit_mov_r_imm64(b, 0, 0)
            stage1_native_obj_emit_mov_r64_deref(b, 0, 0)
            stage1_native_obj_emit_store_slot(b, p.dst, 0)
            b.nob_relocs.push(Stage1NativeObjLocalReloc(
                nolr_offset: field_offset,
                nolr_symbol: stage1_native_obj_global_symbol(gi),
                nolr_kind: Stage1NativeObjRelocKind.nork_global_address,
                nolr_string_index: gi))
            b.nob_string_slots[p.dst] = is_str
            if is_str then {
                b.nob_slot_types[p.dst] = STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT
            } else if stage1_native_obj_kind_is_float(global_kind) then {
                b.nob_slot_types[p.dst] = STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT
            } else if stage1_native_obj_kind_is_known_nonfloat(global_kind) then {
                b.nob_slot_types[p.dst] = STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_set_global(payload: p) => {
            let gi = stage1_native_obj_find_string(b.nob_globals, p.name)
            if gi < 0 then {
                stage1_native_obj_fail_lowering(b.nob_func, "unknown global `" + p.name + "`")
            }
            if p.src < 0 or p.src >= b.nob_nslots then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "slot t" + string(p.src) + " out of range (slots=" + string(b.nob_nslots) + ")")
            }
            let is_str = stage1_native_obj_global_is_string_at(b.nob_global_is_string, gi)
            let global_kind = stage1_native_obj_global_kind_at(b.nob_global_kinds, gi)
            let src_is_str = b.nob_string_slots[p.src]
            let src_kind = stage1_native_obj_kind_at(b.nob_kinds, p.src)
            let src_type = stage1_native_obj_slot_type_at(b, p.src)
            if is_str then {
                if not src_is_str then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "global `" + p.name + "` requires a string value (slot t" + string(p.src) + " is not a string)")
                }
            } else {
                if src_is_str then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "global `" + p.name + "` requires a numeric value (slot t" + string(p.src) + " is a string)")
                }
                if stage1_native_obj_kind_is_float(global_kind) then {
                    if src_type != STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or stage1_native_obj_kind_is_known_nonfloat(src_kind) then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "global `" + p.name + "` requires a float value (slot t" + string(p.src) + " is not a float)")
                    }
                } else {
                    if src_type == STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT or stage1_native_obj_kind_is_float(src_kind) then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "global `" + p.name + "` does not support float operand t" + string(p.src))
                    }
                }
            }
            stage1_native_obj_emit_load_slot(b, p.src, 0)
            let field_offset = bytes.length(b.nob_out) + 2
            stage1_native_obj_emit_mov_r_imm64(b, 1, 0)
            stage1_native_obj_emit_store_r64_deref(b, 1, 0)
            b.nob_relocs.push(Stage1NativeObjLocalReloc(
                nolr_offset: field_offset,
                nolr_symbol: stage1_native_obj_global_symbol(gi),
                nolr_kind: Stage1NativeObjRelocKind.nork_global_address,
                nolr_string_index: gi))
        }
        Stage1XirInstr.i_record_new(payload: p) => {
            if b.nob_in_init_body then {
                stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                    "record and choice instructions are not supported in init_body (constant initializers) by stage1_native_obj (instruction: "
                        + stage1_xir.instr_text(instr) + ")")
            }
            if p.dst < 0 or p.dst >= b.nob_nslots then {
                stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                    "i_record_new dst slot t" + string(p.dst) + " out of range in function `"
                        + b.nob_func + "` (slots=" + string(b.nob_nslots) + ")")
            }
            if stage1_native_obj_builder_slot_float_like(b, p.dst) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_record_new destination slot t" + string(p.dst)
                        + " has float kind; expected a non-float slot")
            }
            if b.nob_string_slots[p.dst] then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_record_new destination slot t" + string(p.dst)
                        + " is a string; expected a record pointer slot")
            }
            let rm = stage1_native_obj_require_record(b.nob_records, b.nob_func, p.record_id, "i_record_new")
            if p.fields.length() != rm.rm_fields.length() then {
                stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                    "i_record_new for record '" + rm.rm_name + "' (#" + string(rm.rm_id)
                        + ") provides " + string(p.fields.length()) + " field value(s), expected "
                        + string(rm.rm_fields.length()) + " in function `" + b.nob_func + "`")
            }
            let mutable j = 0
            while j < p.fields.length() {
                let fslot = p.fields[j]
                if fslot < 0 or fslot >= b.nob_nslots then {
                    stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                        "i_record_new field " + string(j) + " slot t" + string(fslot)
                            + " out of range in function `" + b.nob_func + "` (slots="
                            + string(b.nob_nslots) + ")")
                }
                let fname = rm.rm_fields[j]
                let is_str = stage1_native_obj_record_field_is_string(b.nob_records, b.nob_record_field_strings, p.record_id, j)
                let is_float = stage1_native_obj_record_field_is_float(b.nob_record_field_kinds, p.record_id, j)
                let fkind = stage1_native_obj_kind_at(b.nob_kinds, fslot)
                let fstr = b.nob_string_slots[fslot]
                if is_str then {
                    if not fstr or stage1_native_obj_kind_is_known_nonfloat(fkind) or stage1_native_obj_builder_slot_float_like(b, fslot) then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "i_record_new field " + string(j) + " for string field '" + fname
                                + "' requires a string value (slot t" + string(fslot) + " has kind "
                                + stage1_native_obj_slot_kind_text(b, fslot) + ")")
                    }
                } else if is_float then {
                    if not stage1_native_obj_kind_is_float(fkind) or fstr then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "i_record_new field " + string(j) + " for float field '" + fname
                                + "' requires a float value slot; slot t" + string(fslot) + " has kind "
                                + stage1_native_obj_slot_kind_text(b, fslot))
                    }
                } else {
                    if stage1_native_obj_builder_slot_float_like(b, fslot) then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "i_record_new field " + string(j) + " for non-float field '" + fname
                                + "' cannot use float slot t" + string(fslot))
                    }
                    if fstr then {
                        stage1_native_obj_fail_lowering(b.nob_func,
                            "i_record_new field " + string(j) + " for non-string field '" + fname
                                + "' cannot use string slot t" + string(fslot))
                    }
                }
                j += 1
            }
            let mutable alloc_size = 8 * p.fields.length()
            if alloc_size == 0 then { alloc_size = 8 }
            stage1_native_obj_emit_record_alloc(b, alloc_size)
            // r8 = record base (no calls while fields are copied).
            stage1_native_obj_emit_mov_rr(b, 8, 0)
            j = 0
            while j < p.fields.length() {
                stage1_native_obj_emit_load_slot(b, p.fields[j], 1)
                stage1_native_obj_emit_store_r64_base_disp(b, 8, 8 * j, 1)
                j += 1
            }
            stage1_native_obj_emit_store_slot(b, p.dst, 8)
            if p.dst >= 0 and p.dst < b.nob_nslots then {
                b.nob_string_slots[p.dst] = false
                b.nob_slot_types[p.dst] = STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_typed_field_get(payload: p) => {
            if b.nob_in_init_body then {
                stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                    "record and choice instructions are not supported in init_body (constant initializers) by stage1_native_obj (instruction: "
                        + stage1_xir.instr_text(instr) + ")")
            }
            if p.dst < 0 or p.dst >= b.nob_nslots then {
                stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                    "i_typed_field_get dst slot t" + string(p.dst) + " out of range in function `"
                        + b.nob_func + "` (slots=" + string(b.nob_nslots) + ")")
            }
            if p.obj < 0 or p.obj >= b.nob_nslots then {
                stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                    "i_typed_field_get obj slot t" + string(p.obj) + " out of range in function `"
                        + b.nob_func + "` (slots=" + string(b.nob_nslots) + ")")
            }
            if b.nob_string_slots[p.obj] then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_typed_field_get record object slot t" + string(p.obj)
                        + " is a string; expected a record pointer slot")
            }
            if stage1_native_obj_builder_slot_float_like(b, p.obj) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_typed_field_get record object slot t" + string(p.obj)
                        + " has float kind; expected a record pointer slot")
            }
            stage1_native_obj_require_record_field(b.nob_records, b.nob_func, p.record_id, p.index, p.name, "i_typed_field_get")
            let is_str = stage1_native_obj_record_field_is_string(b.nob_records, b.nob_record_field_strings, p.record_id, p.index)
            let is_float = stage1_native_obj_record_field_is_float(b.nob_record_field_kinds, p.record_id, p.index)
            let dst_kind = stage1_native_obj_kind_at(b.nob_kinds, p.dst)
            let dst_str = b.nob_string_slots[p.dst]
            if is_str then {
                if stage1_native_obj_kind_is_known_nonfloat(dst_kind) or stage1_native_obj_builder_slot_float_like(b, p.dst) then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "i_typed_field_get for string field '" + p.name
                            + "' requires a string destination slot; slot t" + string(p.dst)
                            + " has kind " + stage1_native_obj_slot_kind_text(b, p.dst))
                }
            } else if is_float then {
                if not stage1_native_obj_kind_is_float(dst_kind) or dst_str then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "i_typed_field_get for float field '" + p.name
                            + "' requires a float destination slot; slot t" + string(p.dst)
                            + " has kind " + stage1_native_obj_slot_kind_text(b, p.dst))
                }
            } else {
                if stage1_native_obj_builder_slot_float_like(b, p.dst) then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "i_typed_field_get for non-float field '" + p.name
                            + "' cannot store into float slot t" + string(p.dst))
                }
                if dst_str then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "i_typed_field_get for non-string field '" + p.name
                            + "' cannot store into string slot t" + string(p.dst))
                }
            }
            stage1_native_obj_emit_load_slot(b, p.obj, 0)
            stage1_native_obj_emit_mov_r64_base_disp(b, 0, 0, 8 * p.index)
            stage1_native_obj_emit_store_slot(b, p.dst, 0)
            if p.dst >= 0 and p.dst < b.nob_nslots then {
                b.nob_string_slots[p.dst] = is_str
                if is_float then {
                    b.nob_slot_types[p.dst] = STAGE1_NATIVE_OBJ_SLOT_TYPE_FLOAT
                } else {
                    b.nob_slot_types[p.dst] = STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT
                }
            }
        }
        Stage1XirInstr.i_typed_field_set(payload: p) => {
            if b.nob_in_init_body then {
                stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                    "record and choice instructions are not supported in init_body (constant initializers) by stage1_native_obj (instruction: "
                        + stage1_xir.instr_text(instr) + ")")
            }
            if p.obj < 0 or p.obj >= b.nob_nslots then {
                stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                    "i_typed_field_set obj slot t" + string(p.obj) + " out of range in function `"
                        + b.nob_func + "` (slots=" + string(b.nob_nslots) + ")")
            }
            if p.value < 0 or p.value >= b.nob_nslots then {
                stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                    "i_typed_field_set value slot t" + string(p.value) + " out of range in function `"
                        + b.nob_func + "` (slots=" + string(b.nob_nslots) + ")")
            }
            if b.nob_string_slots[p.obj] then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_typed_field_set record object slot t" + string(p.obj)
                        + " is a string; expected a record pointer slot")
            }
            if stage1_native_obj_builder_slot_float_like(b, p.obj) then {
                stage1_native_obj_fail_lowering(b.nob_func,
                    "i_typed_field_set record object slot t" + string(p.obj)
                        + " has float kind; expected a record pointer slot")
            }
            stage1_native_obj_require_record_field(b.nob_records, b.nob_func, p.record_id, p.index, p.name, "i_typed_field_set")
            let is_str = stage1_native_obj_record_field_is_string(b.nob_records, b.nob_record_field_strings, p.record_id, p.index)
            let is_float = stage1_native_obj_record_field_is_float(b.nob_record_field_kinds, p.record_id, p.index)
            let vkind = stage1_native_obj_kind_at(b.nob_kinds, p.value)
            let vstr = b.nob_string_slots[p.value]
            if is_str then {
                if not vstr or stage1_native_obj_kind_is_known_nonfloat(vkind) or stage1_native_obj_builder_slot_float_like(b, p.value) then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "i_typed_field_set for string field '" + p.name
                            + "' requires a string value (slot t" + string(p.value) + " has kind "
                            + stage1_native_obj_slot_kind_text(b, p.value) + ")")
                }
            } else if is_float then {
                if not stage1_native_obj_kind_is_float(vkind) or vstr then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "i_typed_field_set for float field '" + p.name
                            + "' requires a float value slot; slot t" + string(p.value) + " has kind "
                            + stage1_native_obj_slot_kind_text(b, p.value))
                }
            } else {
                if stage1_native_obj_builder_slot_float_like(b, p.value) then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "i_typed_field_set for non-float field '" + p.name
                            + "' cannot store float slot t" + string(p.value))
                }
                if vstr then {
                    stage1_native_obj_fail_lowering(b.nob_func,
                        "i_typed_field_set for non-string field '" + p.name
                            + "' cannot store string slot t" + string(p.value))
                }
            }
            stage1_native_obj_emit_load_slot(b, p.obj, 0)
            stage1_native_obj_emit_load_slot(b, p.value, 1)
            stage1_native_obj_emit_store_r64_base_disp(b, 0, 8 * p.index, 1)
        }
        Stage1XirInstr.i_field_get(payload: _p) => {
            stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                "untyped field access (i_field_get, used for choices/tuples or records without static type metadata) is not supported by stage1_native_obj")
        }
        Stage1XirInstr.i_field_set(payload: _p) => {
            stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                "untyped field assignment (i_field_set, used for choices/tuples or records without static type metadata) is not supported by stage1_native_obj")
        }
        Stage1XirInstr.i_member_get(payload: _p) => {
            stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                "untyped member access (i_member_get) is not supported by stage1_native_obj (use typed record field instructions)")
        }
        Stage1XirInstr.i_member_set(payload: _p) => {
            stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                "untyped member assignment (i_member_set) is not supported by stage1_native_obj (use typed record field instructions)")
        }
        Stage1XirInstr.i_choice_new(payload: _p) => {
            stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                "choice construction (i_choice_new) is not supported by stage1_native_obj")
        }
        Stage1XirInstr.i_choice_test(payload: _p) => {
            stage1_native_obj_fail_unsupported_instruction(b.nob_func,
                "choice tests (i_choice_test) are not supported by stage1_native_obj")
        }
        Stage1XirInstr.i_jump_if_throw(label: _label) => {
            // Accepted subset calls cannot throw, so the throw flag is
            // statically clear; matches stage1_native.x and the LLVM backend.
        }
        Stage1XirInstr.i_rethrow => {
            stage1_native_obj_emit_u8(b, 0x0F)
            stage1_native_obj_emit_u8(b, 0x0B)
            stage1_native_obj_emit_return_none(b)
        }
        _ => {
            stage1_native_obj_fail_unsupported_instruction(b.nob_func, stage1_xir.instr_text(instr))
        }
    }
}

// ---------------------------------------------------------------- validation

function stage1_native_obj_validate_function(func: Stage1XirFunc) {
    if func.xnaked then {
        stage1_native_obj_fail_unsupported_function(func.xname, "naked functions are not supported")
    }
    if func.xcapture_count != 0 then {
        stage1_native_obj_fail_unsupported_function(func.xname, "closure captures are not supported")
    }
    if func.xnslots < 0 or func.xnslots > 1048576 then {
        stage1_native_obj_fail_unsupported_function(func.xname,
            "invalid slot count " + string(func.xnslots))
    }
    let mutable i = 0
    while i < func.xparams.length() {
        let slot = func.xparams[i]
        if slot < 0 or slot >= func.xnslots then {
            stage1_native_obj_fail_unsupported_function(func.xname,
                "parameter slot t" + string(slot) + " out of range")
        }
        let mutable j = 0
        while j < i {
            if func.xparams[j] == slot then {
                stage1_native_obj_fail_unsupported_function(func.xname,
                    "duplicate parameter slot t" + string(slot))
            }
            j += 1
        }
        i += 1
    }
}

function stage1_native_obj_unary_op_supported(op: string) -> boolean {
    if op == "+" then { return true }
    if op == "-" then { return true }
    if op == "~" then { return true }
    if op == "not" then { return true }
    return false
}

function stage1_native_obj_binary_op_supported(op: string) -> boolean {
    if op == "+" then { return true }
    if op == "-" then { return true }
    if op == "*" then { return true }
    if op == "/" then { return true }
    if op == "%" then { return true }
    if op == "<<" then { return true }
    if op == ">>" then { return true }
    if op == "&" then { return true }
    if op == "|" then { return true }
    if op == "^" then { return true }
    if op == "and" then { return true }
    if op == "or" then { return true }
    if op == "==" then { return true }
    if op == "!=" then { return true }
    if op == "<" then { return true }
    if op == "<=" then { return true }
    if op == ">" then { return true }
    if op == ">=" then { return true }
    return false
}

function stage1_native_obj_check_instr(func_name: string, instr: Stage1XirInstr) {
    when instr is {
        Stage1XirInstr.i_label(label: _) => { }
        Stage1XirInstr.i_nop => { }
        Stage1XirInstr.i_const_int(payload: _) => { }
        Stage1XirInstr.i_const_float_bits(payload: _) => { }
        Stage1XirInstr.i_const_bool(payload: _) => { }
        Stage1XirInstr.i_const_char(payload: _) => { }
        Stage1XirInstr.i_const_string(payload: _) => { }
        Stage1XirInstr.i_move(payload: _) => { }
        Stage1XirInstr.i_unary(payload: p) => {
            if not stage1_native_obj_unary_op_supported(p.op) then {
                stage1_native_obj_fail_unsupported_instruction(func_name,
                    "unsupported unary operator `" + p.op + "`")
            }
        }
        Stage1XirInstr.i_binary(payload: p) => {
            if not stage1_native_obj_binary_op_supported(p.op) then {
                stage1_native_obj_fail_unsupported_instruction(func_name,
                    "unsupported binary operator `" + p.op + "`")
            }
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            when p.ty is {
                Stage1XirTypetest.tt_float => { }
                Stage1XirTypetest.tt_integer => { }
                _ => {
                    stage1_native_obj_fail_unsupported_instruction(func_name,
                        "as_type target `" + stage1_xir.typetest_text(p.ty) + "` is not supported")
                }
            }
        }
        Stage1XirInstr.i_jump(label: _) => { }
        Stage1XirInstr.i_jump_if_false(payload: _) => { }
        Stage1XirInstr.i_jump_if_true(payload: _) => { }
        Stage1XirInstr.i_call(payload: p) => {
            stage1_native_obj_check_user_symbol("call target", p.name)
        }
        Stage1XirInstr.i_return(value: _) => { }
        Stage1XirInstr.i_typed_string_get(payload: _) => { }
        Stage1XirInstr.i_get_global(payload: _) => { }
        Stage1XirInstr.i_set_global(payload: _) => { }
        Stage1XirInstr.i_builtin(payload: p) => {
            if p.name != "print" and p.name != "write_string" and p.name != "length" and p.name != "exit_program" and p.name != "exit" then {
                stage1_native_obj_fail_unsupported_instruction(func_name,
                    "unsupported builtin `" + p.name + "`")
            }
        }
        Stage1XirInstr.i_jump_if_throw(label: _) => { }
        Stage1XirInstr.i_rethrow => { }
        Stage1XirInstr.i_record_new(payload: _) => { }
        Stage1XirInstr.i_typed_field_get(payload: _) => { }
        Stage1XirInstr.i_typed_field_set(payload: _) => { }
        Stage1XirInstr.i_field_get(payload: _) => {
            stage1_native_obj_fail_unsupported_instruction(func_name,
                "untyped field access (i_field_get, used for choices/tuples or records without static type metadata) is not supported by stage1_native_obj")
        }
        Stage1XirInstr.i_field_set(payload: _) => {
            stage1_native_obj_fail_unsupported_instruction(func_name,
                "untyped field assignment (i_field_set, used for choices/tuples or records without static type metadata) is not supported by stage1_native_obj")
        }
        Stage1XirInstr.i_member_get(payload: _) => {
            stage1_native_obj_fail_unsupported_instruction(func_name,
                "untyped member access (i_member_get) is not supported by stage1_native_obj (use typed record field instructions)")
        }
        Stage1XirInstr.i_member_set(payload: _) => {
            stage1_native_obj_fail_unsupported_instruction(func_name,
                "untyped member assignment (i_member_set) is not supported by stage1_native_obj (use typed record field instructions)")
        }
        Stage1XirInstr.i_choice_new(payload: _) => {
            stage1_native_obj_fail_unsupported_instruction(func_name,
                "choice construction (i_choice_new) is not supported by stage1_native_obj")
        }
        Stage1XirInstr.i_choice_test(payload: _) => {
            stage1_native_obj_fail_unsupported_instruction(func_name,
                "choice tests (i_choice_test) are not supported by stage1_native_obj")
        }
        _ => {
            stage1_native_obj_fail_unsupported_instruction(func_name, stage1_xir.instr_text(instr))
        }
    }
}

function stage1_native_obj_validate_program(program: Stage1XirProgram) {
    if program.global_asm.length() > 0 then {
        stage1_native_obj_fail_unsupported_program("global assembly is not supported")
    }
    if program.main_name == "" then {
        stage1_native_obj_fail_unsupported_program("program has no main function name")
    }
    if program.globals.length() != program.global_kinds.length() then {
        stage1_native_obj_fail_unsupported_program(
            "global_kinds length " + string(program.global_kinds.length())
                + " does not match globals length " + string(program.globals.length()))
    }
    let mutable gi = 0
    while gi < program.globals.length() {
        let gname = program.globals[gi]
        if gname == "" then {
            stage1_native_obj_fail_invalid_symbol("global", gname, "global name must not be empty")
        }
        let mutable di = 0
        while di < gi {
            if program.globals[di] == gname then {
                stage1_native_obj_fail_invalid_symbol("global", gname, "duplicate global name")
            }
            di += 1
        }
        gi += 1
    }
    let mutable i = 0
    while i < program.functions.length() {
        let name = program.functions[i].xname
        stage1_native_obj_check_user_symbol("function", name)
        let mutable j = 0
        while j < i {
            if program.functions[j].xname == name then {
                stage1_native_obj_fail_invalid_symbol("function", name, "duplicate function name")
            }
            j += 1
        }
        i += 1
    }
    if program.init_body.length() > 0 then {
        let mutable ri = 0
        while ri < program.functions.length() {
            if program.functions[ri].xname == STAGE1_NATIVE_OBJ_INIT_FUNCTION_NAME then {
                stage1_native_obj_fail_unsupported_program(
                    "user function name `" + STAGE1_NATIVE_OBJ_INIT_FUNCTION_NAME + "` is reserved for init_body")
            }
            ri += 1
        }
    }
    let mutable main_found = false
    i = 0
    while i < program.functions.length() {
        if program.functions[i].xname == program.main_name then {
            main_found = true
        }
        i += 1
    }
    if not main_found then {
        stage1_native_obj_fail_unsupported_program("main function `" + program.main_name + "` not found in program")
    }
}

// ---------------------------------------------------------------- function build

function stage1_native_obj_sort_relocs(relocs: [Stage1NativeObjLocalReloc]) -> [Stage1NativeObjLocalReloc] {
    let mutable sorted: [Stage1NativeObjLocalReloc] = []
    let mutable i = 0
    while i < relocs.length() {
        sorted.push(relocs[i])
        i += 1
    }
    // Stable insertion sort by offset; equal offsets keep insertion order.
    let mutable a = 1
    while a < sorted.length() {
        let key = sorted[a]
        let mutable j = a - 1
        let mutable shifting = true
        while shifting {
            if j >= 0 then {
                if sorted[j].nolr_offset > key.nolr_offset then {
                    sorted[j + 1] = sorted[j]
                    j -= 1
                } else {
                    shifting = false
                }
            } else {
                shifting = false
            }
        }
        sorted[j + 1] = key
        a += 1
    }
    return sorted
}

function stage1_native_obj_lower_function(
    func: Stage1XirFunc,
    target: Stage1NativeObjTarget,
    string_table: [string],
    string_offsets: [integer],
    defined_functions: [string],
    sigs: [Stage1NativeObjFuncSig],
    globals: [string],
    global_is_string: [boolean],
    global_kinds: [Stage1XirScalarKind],
    records: [Stage1XirRecordMeta],
    record_field_kinds: [Stage1NativeObjRecordFieldKind],
    record_field_strings: [boolean]) -> Stage1NativeObjBuiltFunction {
    let frame_size = stage1_native_obj_frame_size(func.xnslots)
    let mutable b = stage1_native_obj_builder_new(
        target, func.xnslots, func.xname, string_table, string_offsets, func.xslot_kinds,
        defined_functions, func.xret_kind, sigs, globals, global_is_string, global_kinds,
        records, record_field_kinds, record_field_strings, false)
    // Seed parameter string provenance from the program-wide analysis so
    // comparisons/length/print on string parameters work inside callees.
    let sig_idx = stage1_native_obj_find_sig(sigs, func.xname)
    if sig_idx >= 0 then {
        let sig = sigs[sig_idx]
        let mutable psi = 0
        while psi < func.xparams.length() and psi < sig.nofs_param_strings.length() {
            if sig.nofs_param_strings[psi] then {
                let pslot = func.xparams[psi]
                if pslot >= 0 and pslot < func.xnslots then {
                    b.nob_string_slots[pslot] = true
                    b.nob_slot_types[pslot] = STAGE1_NATIVE_OBJ_SLOT_TYPE_NONFLOAT
                }
            }
            psi += 1
        }
    }
    stage1_native_obj_emit_prologue(b, frame_size)
    let mutable pi = 0
    while pi < func.xparams.length() {
        if pi < 4 then {
            let reg = stage1_native_obj_param_reg(target, pi)
            stage1_native_obj_emit_store_slot(b, func.xparams[pi], reg)
        } else {
            let mutable stack_base = STAGE1_NATIVE_OBJ_WIN64_STACK_PARAM_BASE
            if stage1_native_obj_target_is_elf(target) then {
                stack_base = STAGE1_NATIVE_OBJ_SYSV_STACK_PARAM_BASE
            }
            let disp = stack_base + 8 * (pi - 4)
            stage1_native_obj_emit_rbp_mem(b, 0x8B, 0, disp)
            stage1_native_obj_emit_store_slot(b, func.xparams[pi], 0)
        }
        pi += 1
    }
    let mutable i = 0
    while i < func.xbody.length() {
        stage1_native_obj_lower_instr(b, func.xbody[i])
        i += 1
    }
    // Fallthrough (including any trailing label) returns 0 deterministically.
    stage1_native_obj_emit_return_none(b)
    stage1_native_obj_resolve_fixups(b)
    let sorted = stage1_native_obj_sort_relocs(b.nob_relocs)
    return Stage1NativeObjBuiltFunction(
        nobf_name: func.xname,
        nobf_code: b.nob_out,
        nobf_frame_size: frame_size,
        nobf_relocs: sorted)
}

// Compiles program.init_body as the reserved exported function
// `__x_native_init` (no parameters, max(init_slots,1) slots, unknown slot
// kinds, falls off returning 0).  The object linker calls it once before the
// entry function when present.
function stage1_native_obj_build_init_function(
    target: Stage1NativeObjTarget,
    init_slots: integer,
    init_body: [Stage1XirInstr],
    string_table: [string],
    string_offsets: [integer],
    defined_functions: [string],
    sigs: [Stage1NativeObjFuncSig],
    globals: [string],
    global_is_string: [boolean],
    global_kinds: [Stage1XirScalarKind]) -> Stage1NativeObjBuiltFunction {
    if init_slots < 0 or init_slots > 1048576 then {
        stage1_native_obj_fail_unsupported_program("invalid init slot count " + string(init_slots))
    }
    let mutable nslots = init_slots
    if nslots < 1 then {
        nslots = 1
    }
    let frame_size = stage1_native_obj_frame_size(nslots)
    let empty_kinds: [Stage1XirScalarKind] = []
    let empty_records: [Stage1XirRecordMeta] = []
    let empty_record_kinds: [Stage1NativeObjRecordFieldKind] = []
    let empty_record_strings: [boolean] = []
    let mutable b = stage1_native_obj_builder_new(
        target, nslots, STAGE1_NATIVE_OBJ_INIT_FUNCTION_NAME,
        string_table, string_offsets, empty_kinds, defined_functions,
        Stage1XirScalarKind.sk_unknown, sigs, globals, global_is_string, global_kinds,
        empty_records, empty_record_kinds, empty_record_strings, true)
    stage1_native_obj_emit_prologue(b, frame_size)
    let mutable i = 0
    while i < init_body.length() {
        stage1_native_obj_lower_instr(b, init_body[i])
        i += 1
    }
    stage1_native_obj_emit_return_none(b)
    stage1_native_obj_resolve_fixups(b)
    let sorted = stage1_native_obj_sort_relocs(b.nob_relocs)
    return Stage1NativeObjBuiltFunction(
        nobf_name: STAGE1_NATIVE_OBJ_INIT_FUNCTION_NAME,
        nobf_code: b.nob_out,
        nobf_frame_size: frame_size,
        nobf_relocs: sorted)
}

function stage1_native_obj_body_uses_builtin(body: [Stage1XirInstr], builtin_name: string) -> boolean {
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_builtin(payload: p) => {
                if p.name == builtin_name then {
                    return true
                }
            }
            _ => { }
        }
        i += 1
    }
    return false
}

function stage1_native_obj_program_uses_builtin(program: Stage1XirProgram, builtin_name: string) -> boolean {
    let mutable fi = 0
    while fi < program.functions.length() {
        if stage1_native_obj_body_uses_builtin(program.functions[fi].xbody, builtin_name) then {
            return true
        }
        fi += 1
    }
    return stage1_native_obj_body_uses_builtin(program.init_body, builtin_name)
}

function stage1_native_obj_program_uses_exit(program: Stage1XirProgram) -> boolean {
    if stage1_native_obj_program_uses_builtin(program, "exit_program") then {
        return true
    }
    return stage1_native_obj_program_uses_builtin(program, "exit")
}

// ---------------------------------------------------------------- object builders

function stage1_native_obj_build_coff(
    text: Bytes,
    pool: Bytes,
    has_strings: boolean,
    data: Bytes,
    has_data: boolean,
    global_count: integer,
    heap_state_offset: integer,
    has_heap: boolean,
    functions: [Stage1NativeObjFunction],
    string_entries: [Stage1NativeObjString],
    external_symbols: [string],
    text_relocs: [Stage1NativeObjTextReloc]) -> Bytes {
    let rodata_section = 2
    let mutable data_section = 0
    if has_data then {
        if has_strings then {
            data_section = 3
        } else {
            data_section = 2
        }
    }
    let mutable relocs: [Stage1EmitCoffRelocation] = []
    let mutable i = 0
    while i < text_relocs.length() {
        let tr = text_relocs[i]
        relocs.push(stage1_emit_coff.relocation(tr.ntr_offset, tr.ntr_symbol, tr.ntr_type))
        i += 1
    }
    let text_sec = stage1_emit_coff.with_relocations(
        stage1_emit_coff.code_section(".text", text, STAGE1_NATIVE_OBJ_TEXT_ALIGNMENT),
        relocs)
    let mutable sections: [Stage1EmitCoffSection] = [text_sec]
    if has_strings then {
        sections.push(stage1_emit_coff.rdata_section(".rdata", pool, STAGE1_NATIVE_OBJ_RODATA_ALIGNMENT))
    }
    if has_data then {
            sections.push(stage1_emit_coff.data_section(".data", data, STAGE1_NATIVE_OBJ_DATA_ALIGNMENT))
    }
    let mutable symbols: [Stage1EmitCoffSymbol] = []
    i = 0
    while i < string_entries.length() {
        symbols.push(stage1_emit_coff.symbol_static(
            string_entries[i].nos_symbol,
            rodata_section,
            string_entries[i].nos_offset,
            false))
        i += 1
    }
    if has_data then {
        i = 0
        while i < global_count {
            symbols.push(stage1_emit_coff.symbol_static(
                stage1_native_obj_global_symbol(i),
                data_section,
                i * 8,
                false))
            i += 1
        }
    }
    if has_heap then {
        symbols.push(stage1_emit_coff.symbol_static(
            STAGE1_NATIVE_OBJ_HEAP_STATE_SYMBOL,
            data_section,
            heap_state_offset,
            false))
    }
    i = 0
    while i < functions.length() {
        let fname = functions[i].nof_symbol
        if strings.starts_with(fname, STAGE1_NATIVE_OBJ_RESERVED_PREFIX) then {
            symbols.push(stage1_emit_coff.symbol_static(
                fname,
                STAGE1_NATIVE_OBJ_TEXT_SECTION_NUMBER,
                functions[i].nof_offset,
                true))
        } else {
            symbols.push(stage1_emit_coff.symbol_external(
                fname,
                STAGE1_NATIVE_OBJ_TEXT_SECTION_NUMBER,
                functions[i].nof_offset,
                true))
        }
        i += 1
    }
    i = 0
    while i < external_symbols.length() {
        symbols.push(stage1_emit_coff.symbol_undefined(external_symbols[i]))
        i += 1
    }
    when stage1_emit_coff.build_sections(sections, symbols) is {
        Result.ok(value: out) => { return out.image }
        Result.error(problem: e) => {
            throw Stage1NativeObjError.noe_coff_error(message: stage1_emit_coff.error_text(e))
        }
    }
    throw Stage1NativeObjError.noe_internal_error(message: "unreachable COFF build")
}

function stage1_native_obj_elf_expect_unit(result: Result<unit, Stage1EmitElfObjError>, what: string) {
    when result is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => {
            throw Stage1NativeObjError.noe_elf_error(message: what + ": " + stage1_emit_elf_obj.error_text(e))
        }
    }
}

function stage1_native_obj_elf_expect_handle(result: Result<integer, Stage1EmitElfObjError>, what: string) -> integer {
    when result is {
        Result.ok(value: handle) => { return handle }
        Result.error(problem: e) => {
            throw Stage1NativeObjError.noe_elf_error(message: what + ": " + stage1_emit_elf_obj.error_text(e))
        }
    }
    throw Stage1NativeObjError.noe_internal_error(message: "unreachable ELF symbol handle")
}

function stage1_native_obj_build_elf(
    text: Bytes,
    pool: Bytes,
    has_strings: boolean,
    data: Bytes,
    has_data: boolean,
    global_count: integer,
    heap_state_offset: integer,
    has_heap: boolean,
    functions: [Stage1NativeObjFunction],
    string_entries: [Stage1NativeObjString],
    external_symbols: [string],
    text_relocs: [Stage1NativeObjTextReloc]) -> Bytes {
    let text_section = STAGE1_NATIVE_OBJ_TEXT_SECTION_NUMBER
    let mutable rodata_section = 0
    if has_strings then {
        rodata_section = 2
    }
    let mutable data_section = 0
    if has_data then {
        if has_strings then {
            data_section = 3
        } else {
            data_section = 2
        }
    }
    let mutable b = stage1_emit_elf_obj.new()
    stage1_native_obj_elf_expect_unit(
        stage1_emit_elf_obj.add_section_aligned(b, ".text", text, true, true, false,
            STAGE1_NATIVE_OBJ_TEXT_ALIGNMENT),
        "add .text")
    if has_strings then {
        stage1_native_obj_elf_expect_unit(
            stage1_emit_elf_obj.add_section_aligned(b, ".rodata", pool, true, false, false,
                STAGE1_NATIVE_OBJ_RODATA_ALIGNMENT),
            "add .rodata")
    }
    if has_data then {
        stage1_native_obj_elf_expect_unit(
            stage1_emit_elf_obj.add_section_aligned(b, ".data", data, true, false, true,
                STAGE1_NATIVE_OBJ_DATA_ALIGNMENT),
            "add .data")
    }
    let function_names = stage1_native_obj_function_symbols(functions)
    let mutable string_handles: [integer] = []
    let mutable i = 0
    while i < string_entries.length() {
        let h = stage1_native_obj_elf_expect_handle(
            stage1_emit_elf_obj.add_local(b, string_entries[i].nos_symbol,
                stage1_emit_elf_obj.STT_OBJECT, rodata_section,
                string_entries[i].nos_offset, string_entries[i].nos_size),
            "add string symbol " + string_entries[i].nos_symbol)
        string_handles.push(h)
        i += 1
    }
    let mutable global_handles: [integer] = []
    if has_data then {
        i = 0
        while i < global_count {
            let gsym = stage1_native_obj_global_symbol(i)
            let h = stage1_native_obj_elf_expect_handle(
                stage1_emit_elf_obj.add_local(b, gsym,
                    stage1_emit_elf_obj.STT_OBJECT, data_section, i * 8, 8),
                "add global symbol " + gsym)
            global_handles.push(h)
            i += 1
        }
    }
    let mutable heap_state_handle = -1
    if has_heap then {
        heap_state_handle = stage1_native_obj_elf_expect_handle(
            stage1_emit_elf_obj.add_local(b, STAGE1_NATIVE_OBJ_HEAP_STATE_SYMBOL,
                stage1_emit_elf_obj.STT_OBJECT, data_section, heap_state_offset,
                STAGE1_NATIVE_OBJ_HEAP_STATE_SIZE),
            "add heap state symbol " + STAGE1_NATIVE_OBJ_HEAP_STATE_SYMBOL)
    }
    let mutable function_handles: [integer] = []
    i = 0
    while i < functions.length() {
        let fname = functions[i].nof_symbol
        let mutable h = -1
        if strings.starts_with(fname, STAGE1_NATIVE_OBJ_RESERVED_PREFIX) then {
            h = stage1_native_obj_elf_expect_handle(
                stage1_emit_elf_obj.add_local(b, fname,
                    stage1_emit_elf_obj.STT_FUNC, text_section,
                    functions[i].nof_offset, functions[i].nof_size),
                "add local function symbol " + fname)
        } else {
            h = stage1_native_obj_elf_expect_handle(
                stage1_emit_elf_obj.add_global(b, fname,
                    stage1_emit_elf_obj.STT_FUNC, text_section,
                    functions[i].nof_offset, functions[i].nof_size),
                "add function symbol " + fname)
        }
        function_handles.push(h)
        i += 1
    }
    let mutable external_handles: [integer] = []
    i = 0
    while i < external_symbols.length() {
        let h = stage1_native_obj_elf_expect_handle(
            stage1_emit_elf_obj.add_undef(b, external_symbols[i]),
            "add undefined symbol " + external_symbols[i])
        external_handles.push(h)
        i += 1
    }
    i = 0
    while i < text_relocs.length() {
        let tr = text_relocs[i]
        let mutable handle = -1
        when tr.ntr_kind is {
            Stage1NativeObjRelocKind.nork_string_address => {
                if tr.ntr_string_index < 0 or tr.ntr_string_index >= string_handles.length() then {
                    throw Stage1NativeObjError.noe_internal_error(message:
                        "string relocation has invalid string index " + string(tr.ntr_string_index))
                }
                handle = string_handles[tr.ntr_string_index]
            }
            Stage1NativeObjRelocKind.nork_global_address => {
                if tr.ntr_string_index < 0 or tr.ntr_string_index >= global_handles.length() then {
                    throw Stage1NativeObjError.noe_internal_error(message:
                        "global relocation has invalid global index " + string(tr.ntr_string_index))
                }
                handle = global_handles[tr.ntr_string_index]
            }
            Stage1NativeObjRelocKind.nork_heap_state_address => {
                if not has_heap or heap_state_handle < 0 then {
                    throw Stage1NativeObjError.noe_internal_error(message:
                        "heap state relocation emitted without heap state")
                }
                handle = heap_state_handle
            }
            Stage1NativeObjRelocKind.nork_call_internal => {
                let idx = stage1_native_obj_find_name(function_names, tr.ntr_symbol)
                if idx < 0 or idx >= function_handles.length() then {
                    throw Stage1NativeObjError.noe_internal_error(message:
                        "internal call relocation references unknown function `" + tr.ntr_symbol + "`")
                }
                handle = function_handles[idx]
            }
            Stage1NativeObjRelocKind.nork_call_external => {
                let idx = stage1_native_obj_find_name(external_symbols, tr.ntr_symbol)
                if idx < 0 or idx >= external_handles.length() then {
                    throw Stage1NativeObjError.noe_internal_error(message:
                        "external call relocation references unknown symbol `" + tr.ntr_symbol + "`")
                }
                handle = external_handles[idx]
            }
            Stage1NativeObjRelocKind.nork_pe_import_call => {
                throw Stage1NativeObjError.noe_internal_error(message:
                    "PE import relocation cannot be emitted in an ELF object")
            }
        }
        stage1_native_obj_elf_expect_unit(
            stage1_emit_elf_obj.add_relocation(b, text_section, tr.ntr_offset,
                handle, tr.ntr_type, tr.ntr_addend),
            "add relocation at offset " + string(tr.ntr_offset))
        i += 1
    }
    when stage1_emit_elf_obj.build(b) is {
        Result.ok(value: image) => { return image }
        Result.error(problem: e) => {
            throw Stage1NativeObjError.noe_elf_error(message: stage1_emit_elf_obj.error_text(e))
        }
    }
    throw Stage1NativeObjError.noe_internal_error(message: "unreachable ELF build")
}

// Collect function symbol names for handle lookup.
function stage1_native_obj_function_symbols(functions: [Stage1NativeObjFunction]) -> [string] {
    let mutable names: [string] = []
    let mutable i = 0
    while i < functions.length() {
        names.push(functions[i].nof_symbol)
        i += 1
    }
    return names
}

// ---------------------------------------------------------------- program compile

function stage1_native_obj_compile_program_impl(program: Stage1XirProgram, target: Stage1NativeObjTarget) -> Stage1NativeObjOutput {
    when target is {
        Stage1NativeObjTarget.not_unknown(name: name) => {
            throw Stage1NativeObjError.noe_unsupported_target(target: name)
        }
        _ => { }
    }
    let is_elf = stage1_native_obj_target_is_elf(target)
    stage1_native_obj_validate_program(program)
    // Records/choices are rejected in init_body (constant initializers),
    // matching stage1_native.  Checked before record metadata validation so a
    // record constant reports the record/init_body limit.
    let mutable ibi0 = 0
    while ibi0 < program.init_body.length() {
        if stage1_native_obj_instr_is_record_like(program.init_body[ibi0]) then {
            stage1_native_obj_fail_unsupported_program(
                "record and choice instructions are not supported in init_body (constant initializers) by stage1_native_obj (instruction at index "
                    + string(ibi0) + ")")
        }
        ibi0 += 1
    }
    let record_field_kinds = stage1_native_obj_analyze_records(program)
    let (global_is_string, global_has_nonstring) = stage1_native_obj_analyze_init_globals(program)
    let mutable gi = 0
    while gi < program.globals.length() {
        let gkind = program.global_kinds[gi]
        if not stage1_native_obj_global_kind_allowed(gkind, global_is_string[gi], global_has_nonstring[gi]) then {
            stage1_native_obj_fail_unsupported_program(
                "unsupported global kind (" + stage1_native_obj_kind_label(gkind)
                    + ") for global `" + program.globals[gi] + "`")
        }
        gi += 1
    }
    let mutable defined_functions: [string] = []
    let mutable fi = 0
    while fi < program.functions.length() {
        let func = program.functions[fi]
        stage1_native_obj_validate_function(func)
        let mutable ii = 0
        while ii < func.xbody.length() {
            stage1_native_obj_check_instr(func.xname, func.xbody[ii])
            ii += 1
        }
        defined_functions.push(func.xname)
        fi += 1
    }
    let has_init = program.init_body.length() > 0
    if has_init then {
        if program.init_slots < 0 or program.init_slots > 1048576 then {
            stage1_native_obj_fail_unsupported_program("invalid init slot count " + string(program.init_slots))
        }
        let mutable ibi = 0
        while ibi < program.init_body.length() {
            stage1_native_obj_check_instr(STAGE1_NATIVE_OBJ_INIT_FUNCTION_NAME, program.init_body[ibi])
            ibi += 1
        }
        defined_functions.push(STAGE1_NATIVE_OBJ_INIT_FUNCTION_NAME)
    }
    let uses_print = stage1_native_obj_program_uses_builtin(program, "print")
    let uses_write = stage1_native_obj_program_uses_builtin(program, "write_string")
    let uses_exit = stage1_native_obj_program_uses_exit(program)
    let uses_heap = stage1_native_obj_program_uses_record_new(program)
    if not is_elf then {
        if uses_print then {
            defined_functions.push(STAGE1_NATIVE_OBJ_HELPER_PRINT)
        }
        if uses_write then {
            defined_functions.push(STAGE1_NATIVE_OBJ_HELPER_WRITE)
        }
        if uses_exit then {
            defined_functions.push(STAGE1_NATIVE_OBJ_HELPER_EXIT)
        }
    }
    if uses_heap then {
        defined_functions.push(STAGE1_NATIVE_OBJ_HEAP_ALLOC_HELPER)
    }
    let string_sigs = stage1_native_obj_analyze_string_sigs(
        program.functions, program.init_body, program.init_slots,
        program.globals, global_is_string, program.records)
    let mutable sigs: [Stage1NativeObjFuncSig] = []
    let mutable param_base = 0
    fi = 0
    while fi < program.functions.length() {
        let sf = program.functions[fi]
        let mutable param_kinds: [Stage1XirScalarKind] = []
        let mutable param_strings: [boolean] = []
        let mutable spi = 0
        while spi < sf.xparams.length() {
            param_kinds.push(stage1_native_obj_kind_at(sf.xslot_kinds, sf.xparams[spi]))
            let mutable pstr = false
            if param_base + spi < string_sigs.noss_param_strings.length() then {
                pstr = string_sigs.noss_param_strings[param_base + spi]
            }
            param_strings.push(pstr)
            spi += 1
        }
        let mutable ret_str = false
        if fi < string_sigs.noss_ret_strings.length() then {
            ret_str = string_sigs.noss_ret_strings[fi]
        }
        sigs.push(Stage1NativeObjFuncSig(
            nofs_name: sf.xname,
            nofs_param_kinds: param_kinds,
            nofs_ret_kind: sf.xret_kind,
            nofs_param_strings: param_strings,
            nofs_ret_is_string: ret_str))
        param_base += sf.xparams.length()
        fi += 1
    }
    let string_table = stage1_native_obj_collect_strings(program)
    let string_offsets = stage1_native_obj_string_offsets(string_table)
    let pool = stage1_native_obj_string_pool_bytes(string_table)
    let has_strings = string_table.length() > 0
    let globals_data = stage1_native_obj_globals_data(program)
    let global_count = program.globals.length()
    // ".data" = zero-filled global slots followed (when records are
    // constructed) by the 16-byte heap state.
    let mutable data = bytes.new(0)
    bytes.append_bytes(data, globals_data)
    let heap_state_offset = bytes.length(data)
    if uses_heap then {
        let mutable hsi = 0
        while hsi < STAGE1_NATIVE_OBJ_HEAP_STATE_SIZE {
            bytes.append(data, 0)
            hsi += 1
        }
    }
    let has_data = bytes.length(data) > 0
    let mutable built: [Stage1NativeObjBuiltFunction] = []
    fi = 0
    while fi < program.functions.length() {
        built.push(stage1_native_obj_lower_function(
            program.functions[fi], target, string_table, string_offsets,
            defined_functions, sigs, program.globals, global_is_string, program.global_kinds,
            program.records, record_field_kinds, string_sigs.noss_record_field_strings))
        fi += 1
    }
    if has_init then {
        built.push(stage1_native_obj_build_init_function(
            target, program.init_slots, program.init_body, string_table, string_offsets,
            defined_functions, sigs, program.globals, global_is_string, program.global_kinds))
    }
    if not is_elf then {
        if uses_print then {
            built.push(stage1_native_obj_build_print_helper())
        }
        if uses_write then {
            built.push(stage1_native_obj_build_write_helper())
        }
        if uses_exit then {
            built.push(stage1_native_obj_build_exit_helper())
        }
    }
    if uses_heap then {
        built.push(stage1_native_obj_build_heap_alloc_helper(target))
    }
    let mutable plans: [Stage1NativeObjFunctionPlan] = []
    let mutable text = bytes.new(64)
    let mutable offset = 0
    fi = 0
    while fi < built.length() {
        let size = bytes.length(built[fi].nobf_code)
        plans.push(Stage1NativeObjFunctionPlan(
            nofp_name: built[fi].nobf_name,
            nofp_offset: offset,
            nofp_size: size,
            nofp_frame_size: built[fi].nobf_frame_size))
        bytes.append_bytes(text, built[fi].nobf_code)
        offset += size
        fi += 1
    }
    let mutable main_offset = -1
    fi = 0
    while fi < plans.length() {
        if plans[fi].nofp_name == program.main_name then {
            main_offset = plans[fi].nofp_offset
        }
        fi += 1
    }
    let mutable text_relocs: [Stage1NativeObjTextReloc] = []
    let mutable external_symbols: [string] = []
    fi = 0
    while fi < built.length() {
        let base = plans[fi].nofp_offset
        let rels = built[fi].nobf_relocs
        let mutable ri = 0
        while ri < rels.length() {
            let rel = rels[ri]
            let abs_offset = base + rel.nolr_offset
            let mutable rtype = 0
            let mutable addend = 0
            when rel.nolr_kind is {
                Stage1NativeObjRelocKind.nork_string_address => {
                    if is_elf then {
                        rtype = stage1_emit_elf_obj.R_X86_64_64
                    } else {
                        rtype = stage1_emit_coff.REL_AMD64_ADDR64
                    }
                    addend = 0
                }
                Stage1NativeObjRelocKind.nork_global_address => {
                    if is_elf then {
                        rtype = stage1_emit_elf_obj.R_X86_64_64
                    } else {
                        rtype = stage1_emit_coff.REL_AMD64_ADDR64
                    }
                    addend = 0
                }
                Stage1NativeObjRelocKind.nork_heap_state_address => {
                    if is_elf then {
                        rtype = stage1_emit_elf_obj.R_X86_64_64
                    } else {
                        rtype = stage1_emit_coff.REL_AMD64_ADDR64
                    }
                    addend = 0
                }
                Stage1NativeObjRelocKind.nork_call_internal => {
                    if is_elf then {
                        rtype = stage1_emit_elf_obj.R_X86_64_PC32
                        addend = -4
                    } else {
                        rtype = stage1_emit_coff.REL_AMD64_REL32
                        addend = 0
                    }
                }
                Stage1NativeObjRelocKind.nork_call_external => {
                    if is_elf then {
                        rtype = stage1_emit_elf_obj.R_X86_64_PLT32
                        addend = -4
                    } else {
                        rtype = stage1_emit_coff.REL_AMD64_REL32
                        addend = 0
                    }
                    if stage1_native_obj_find_name(external_symbols, rel.nolr_symbol) < 0 then {
                        external_symbols.push(rel.nolr_symbol)
                    }
                }
                Stage1NativeObjRelocKind.nork_pe_import_call => {
                    if is_elf then {
                        throw Stage1NativeObjError.noe_internal_error(message:
                            "PE import relocation emitted for an ELF object")
                    }
                    rtype = stage1_emit_coff.REL_AMD64_REL32
                    addend = 0
                    if stage1_native_obj_find_name(external_symbols, rel.nolr_symbol) < 0 then {
                        external_symbols.push(rel.nolr_symbol)
                    }
                }
            }
            text_relocs.push(Stage1NativeObjTextReloc(
                ntr_offset: abs_offset,
                ntr_symbol: rel.nolr_symbol,
                ntr_kind: rel.nolr_kind,
                ntr_string_index: rel.nolr_string_index,
                ntr_type: rtype,
                ntr_addend: addend))
            ri += 1
        }
        fi += 1
    }
    let mutable functions_out: [Stage1NativeObjFunction] = []
    fi = 0
    while fi < plans.length() {
        functions_out.push(Stage1NativeObjFunction(
            nof_name: plans[fi].nofp_name,
            nof_symbol: plans[fi].nofp_name,
            nof_offset: plans[fi].nofp_offset,
            nof_size: plans[fi].nofp_size,
            nof_frame_size: plans[fi].nofp_frame_size))
        fi += 1
    }
    let mutable strings_out: [Stage1NativeObjString] = []
    let mutable si = 0
    while si < string_table.length() {
        let size = stage1_native_obj_string_entry_size(string_offsets, bytes.length(pool), si)
        strings_out.push(Stage1NativeObjString(
            nos_symbol: stage1_native_obj_string_symbol(si),
            nos_index: si,
            nos_offset: string_offsets[si],
            nos_size: size))
        si += 1
    }
    let mutable image = bytes.new(0)
    if is_elf then {
        image = stage1_native_obj_build_elf(text, pool, has_strings,
            data, has_data, global_count, heap_state_offset, uses_heap,
            functions_out, strings_out, external_symbols, text_relocs)
    } else {
        image = stage1_native_obj_build_coff(text, pool, has_strings,
            data, has_data, global_count, heap_state_offset, uses_heap,
            functions_out, strings_out, external_symbols, text_relocs)
    }
    return Stage1NativeObjOutput(
        no_image: image,
        no_target: target,
        no_text: text,
        no_rodata: pool,
        no_has_rodata: has_strings,
        no_functions: functions_out,
        no_strings: strings_out,
        no_external_symbols: external_symbols,
        no_text_relocations: text_relocs,
        no_main_symbol: program.main_name,
        no_main_offset: main_offset,
        no_relocation_count: text_relocs.length())
}

function stage1_native_obj_compile_program(program: Stage1XirProgram, target: Stage1NativeObjTarget) -> Result<Stage1NativeObjOutput, Stage1NativeObjError> {
    try {
        return Result.ok(value: stage1_native_obj_compile_program_impl(program, target))
    } catch e: Stage1NativeObjError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1NativeObjError.noe_internal_error(message: "unreachable compile_program"))
}

function stage1_native_obj_compile_program_bytes(program: Stage1XirProgram, target: Stage1NativeObjTarget) -> Result<Bytes, Stage1NativeObjError> {
    when stage1_native_obj_compile_program(program, target) is {
        Result.ok(value: out) => { return Result.ok(value: out.no_image) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: Stage1NativeObjError.noe_internal_error(message: "unreachable compile_program_bytes"))
}
