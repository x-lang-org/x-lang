// X stage1 self-hosting compiler: prototype native x86_64 lowering from XIR
// (module stage1_native)
//
// Self-contained, pure-X lowering of the scalar/string/record XIR subset of
// Stage1XirProgram directly to x86_64 machine code.  No C compiler, assembler,
// linker, libc, objects, or exceptions are involved (string literals, program
// globals, init_body, heap-allocated records and a pure-X mark-sweep GC
// runtime emitted from stage1_native_gc are supported as described below).  The module
// carries its own minimal x86_64 encoders (REX / ModRM / disp / imm, rel32
// fixups) so the backend can later be swapped onto shared encoders/emitters
// (stage1_x64_asm, stage1_emit_pe, stage1_emit_elf) without changing the
// public API shape.
//
// Supported XIR subset (everything else returns Result.error with a typed
// Stage1NativeError; no instruction is silently miscompiled):
//   - functions with any number of parameters on both targets (parameters 5+
//     are passed on the stack, see below).  Float parameters, float return
//     kinds and float slots/locals are supported (IEEE-754 binary64 stored as
//     raw 64-bit patterns in the same 8-byte stack slots as other scalars).
//     Naked functions and closure captures (xcapture_count != 0) are rejected.
//   - i_label, i_nop
//   - i_const_int, i_const_bool (0/1), i_const_char (code point as int64)
//   - i_const_float_bits (stores the exact 64-bit IEEE-754 pattern; -0.0,
//     infinities and NaN payloads are preserved)
//   - i_move (propagates float kind and string provenance; mixes of
//     float/non-float or string/numeric slot kinds are rejected)
//   - i_unary: "+", "-", "~", "not".  For float slots only "+" (identity) and
//     "-" (sign-bit flip via xor with 0x8000000000000000) are accepted; "~"
//     and "not" on float operands/destinations are rejected.
//   - i_binary: "+", "-", "*", "/", "%", "<<", ">>", "&", "|", "^", "and", "or",
//     "==", "!=", "<", "<=", ">", ">=" (logical and/or are bitwise AND/OR on
//     canonical 0/1 bool slots).  For float operands, only "+", "-", "*", "/"
//     (SSE2 addsd/subsd/mulsd/divsd; IEEE semantics, division by zero yields
//     inf/NaN without trapping) and the six comparisons (ordered ucomisd
//     semantics: NaN compares false for ==, <, <=, >, >= and true for !=;
//     result is canonical 0/1) are supported.  When both operands are known
//     string slots, the six comparisons implement the C runtime string
//     equality/ordering semantics (length check + unsigned bytewise memcmp
//     over the common prefix, then length order; UTF-8 byte order matches code
//     point order for valid UTF-8), and `+` allocates a fresh immutable
//     `{u64 len; bytes}` string containing left followed by right (matching
//     x_concat_strings) and marks the destination slot as a string.  Mixed
//     string/non-string/unknown comparisons and `+` concatenations, string
//     results stored into numeric/float slots, and string operands of the
//     other arithmetic/bitwise operators are rejected with typed errors.
//     Float "%", shifts, bitwise operators, and/or, char arithmetic and mixed
//     float/non-float kinds are rejected with typed errors.
//   - i_as_type: int<->float conversions only.  `as float` from int emits
//     cvtsi2sd (round-to-nearest-even); from float it is a bit copy.
//     `as integer` from float emits a range/NaN guard matching the LLVM
//     prototype (`-2^63 <= x < 2^63`, trap via inline ud2 otherwise) followed
//     by cvttsd2si (truncation toward zero); from int it is a bit copy.  Other
//     targets and mixed source/destination kinds are rejected.
//   - i_jump, i_jump_if_false, i_jump_if_true (float condition slots are
//     rejected), i_return(Some | None)
//   - i_call with any number of arguments on both targets (arguments 5+ are
//     passed on the stack).  Calls use rel32 and are resolved inside
//     compile_program; compile_function reports unresolved call sites.  Call
//     argument/parameter and return/destination kinds are checked against the
//     program's function signatures when available (mixed float/non-float
//     kinds are rejected).
//   - i_builtin: `print` (one known string; bytes + trailing '\n'),
//     `write_string` (one known string; bytes without a newline),
//     `length` (one known string; UTF-8 code point count matching the C runtime
//     x_builtin_length / x_utf8_len; result stored in an integer slot), and
//     `exit_program` / `exit` (one integer status; terminates the process).
//   - i_typed_string_get: one known string object and one integer character
//     index; returns the UTF-8 scalar code point as a char value.  Negative or
//     out-of-range indices branch to an inline ud2 trap (the C runtime panics
//     "string index is out of range").
//   - i_concat_string: two known string operands; allocates a fresh immutable
//     `{u64 len; bytes}` string via the runtime heap and marks the destination
//     slot as string-provenance.  Non-string operands, float/numeric
//     destinations and length overflow are rejected/trapped.
//   - i_slice_get: string slices only.  start/stop bounds are UTF-8 code point
//     indices (matching the C runtime x_slice_get / x_utf8_len /
//     x_utf8_offset); stop_until is exclusive, stop_through inclusive, omitted
//     start means 0 and omitted stop means the end.  The result is a fresh
//     heap string.  Non-string objects, non-integer bounds, invalid
//     destinations and out-of-range bounds (runtime ud2) are rejected/trapped.
//     List/array slices are not supported.
//   - i_to_string_value: string identity only (known string source copied to a
//     string destination slot); integer/boolean/character/float formatting is
//     not implemented and is rejected with a typed error.
//   - Runtime heap (wave 8 GC wiring): generated code for string concat/slice
//     and record construction includes __x_native_heap_alloc (KIND_BYTES
//     payloads for `{ u64 len; bytes }` strings), __x_native_gc_alloc_refs
//     (KIND_REFS payloads for record field words), __x_native_gc_alloc_common,
//     __x_native_gc_collect, __x_native_gc_init and the machine-code blob
//     __x_native_gc_runtime emitted from stage1_native_gc (entries xgc_init,
//     xgc_alloc, xgc_collect_ranges, ...); concat/slice also include
//     __x_native_concat and __x_native_slice when used.  The linkers reserve
//     a 256-byte heap/GC state block in writable .data: stack_top (entry rsp
//     captured by the linker entry stub), last_collect_alloc_bytes and the
//     176-byte Stage1NativeGcState.  __x_native_gc_init obtains one fixed
//     16 MiB arena plus a 4 MiB mark worklist from kernel32!VirtualAlloc
//     (MEM_COMMIT | MEM_RESERVE, PAGE_READWRITE) on Windows or inline Linux
//     mmap(2) (PROT_READ|PROT_WRITE, MAP_PRIVATE|MAP_ANONYMOUS), and calls
//     xgc_init; the block is never grown, shrunk or freed.  Every allocation
//     goes through xgc_alloc; a cumulative-allocation-pressure threshold
//     (1 MiB of handed-out block bytes since the last collection) triggers a
//     mark-sweep collection before allocating, and an allocation failure
//     triggers one collection plus retry.  A second failure (arena exhausted,
//     no free-list block large enough, or mark worklist overflow) traps via
//     ud2.  Root scanning is conservative: __x_native_gc_collect scans every
//     8-byte word of the active stack range [collector rbp, entry rsp) and
//     of the program globals range through xgc_collect_ranges; record payload
//     words are traced as candidate pointers, strings are opaque KIND_BYTES
//     payloads.  Candidate values are validated (alignment, arena bounds,
//     header size/kind/bounds) before any dereference, so non-pointer words
//     are skipped (counted as invalid roots/refs); stale aligned values that
//     look like valid payload pointers may conservatively retain objects.
//     The collector's own frame below rbp, callee-saved register contents not
//     spilled to stack slots, and heap objects other than KIND_REFS payload
//     words are not scanned.  Free blocks are not coalesced.  Programs that
//     use no heap operation (no string concat/`+`/slice and no i_record_new)
//     emit no GC helpers/blob/state/imports and stay byte-stable.
//   - program globals and constant initialization (init_body):
//       * globals are 8-byte slots in a writable data region supplied by the
//         caller (address passed as globals_address; slot i is at
//         globals_address + 8*i).  The linker emits a zero-initialized .data
//         section for them.  Allowed global kinds are sk_int, sk_bool,
//         sk_char and sk_float (float slots hold raw IEEE-754 bits; the
//         zero-initialized value is +0.0).  sk_unknown (the kind the X
//         lowerer assigns to string constants) is accepted only when
//         init_body initializes that global from a string constant (directly
//         or through moves / other string globals); otherwise it is rejected
//         with a typed error.  Duplicate names and mismatched global_kinds
//         length are rejected.
//       * i_get_global loads the global's 64-bit word into its dst slot;
//         i_set_global stores its src slot's 64-bit word into the global.
//         Both validate that the name exists in program.globals.  String
//         globals propagate string-slot tracking so `print` / `write_string` /
//         string comparisons / `length` accept a value loaded from a string
//         global; numeric/float globals reject string sources and mixed
//         float/non-float sources.
//       * init_body (when non-empty) is compiled as a separate internal
//         function named `__x_native_init` (reserved; user functions may not
//         use that name when init_body is non-empty).  Linkers call it once
//         before main (see stage1_native_link / stage1_native_link_elf).
//         Float constants, moves, arithmetic, comparisons and int<->float
//         conversions work in init_body (slot kinds are unknown there, so the
//         builder tracks float slots dynamically).
//       * global_asm must still be empty; record metadata is validated and
//         record instructions are supported in function bodies (see Records
//         below), but record/choice instructions in init_body are rejected
//         with a typed error; choices metadata is otherwise ignored
//         (instructions that reference choices are rejected); main_name must
//         name an existing function.
//   - String provenance is inferred program-wide for parameters and return
//     values: const_string, moves, string globals, string-returning calls,
//     i_concat_string / string `+` results, i_slice_get results and
//     i_to_string_value string identities propagate forward; parameters used in
//     string positions (print, write_string, length, string comparison,
//     typed_string_get, concat/slice operands, string global stores,
//     string-returning calls/returns) and callers passing string arguments are
//     iterated to a fixed point.  Record fields participate in the same fixed
//     point (see Records below).  Slots that remain unknown (no provenance)
//     keep numeric behavior; mixing them with a known string operand in a
//     comparison or `+` is a typed error.  Calls to functions with inferred
//     string parameters reject non-string arguments, and string return values
//     are validated against destination slot kinds.
//   - Records (program.records metadata plus i_record_new, i_typed_field_get
//     and i_typed_field_set):
//       * Record values are heap-allocated pointer objects carried in 64-bit
//         slots, matching C23 reference/aliasing semantics: i_move, parameters,
//         returns and record fields copy the pointer, and field assignment
//         mutates the shared object visible through every alias.  Each object
//         is a flat block of rm_fields.length() 8-byte field words at fixed
//         offsets 0, 8, 16, ... (disp8/disp32 addressing) allocated through
//         __x_native_gc_alloc_refs as a KIND_REFS GC object (no libc/C
//         runtime).  Empty records allocate one 8-byte payload word so every
//         construction has a distinct non-null identity while live.  Record
//         objects are reclaimed by the mark-sweep collector once unreachable;
//         allocation failure/size overflow traps via ud2.
//       * Field representation: int/bool/char, string pointers and nested
//         record pointers are stored as their raw 64-bit slot word; float
//         fields store the exact IEEE-754 binary64 bit pattern (no conversion
//         on field access).  Field storage kinds are inferred across the whole
//         program from i_record_new argument kinds, i_typed_field_get
//         destination kinds and i_typed_field_set value kinds, mirroring
//         stage1_emit_llvm: a field is float only when every observed use is
//         float; float mixed with non-float/unknown or two distinct known
//         non-float kinds (int/bool/char) is rejected; unknown alongside one
//         known non-float kind uses i64 storage; untouched fields default to
//         i64 storage.
//       * String provenance extends to record fields: a field is a string
//         field when any construction argument or assignment value has string
//         provenance or any read destination is demanded as a string (print,
//         write_string, length, string comparison, concat/slice, string
//         global/call/return positions); reads of string fields then carry
//         string provenance and string positions propagate demand back to
//         construction/set operands and parameters to a fixed point.  String
//         fields require string values and string destination slots (static
//         non-float kinds and float slots are rejected); non-string fields
//         reject string/float slots.  Heap feature detection (concat/slice
//         helpers) follows provenance through field reads.
//       * Validation: record ids and field names must match metadata (unknown
//         id, out-of-range index, name/index mismatch, wrong constructor
//         arity); duplicate/negative record ids, duplicate record names and
//         duplicate field names are rejected.  Record pointer slots must be
//         non-float non-string slots; record destinations cannot be float or
//         string.  Records and choices in init_body (constant initializers,
//         including record constants/globals that lower to init_body) are
//         rejected with a typed error, as are choices (i_choice_new/
//         i_choice_test) and untyped field/member access (i_field_get/
//         i_field_set/i_member_get/i_member_set).  Record metadata itself is
//         validated even when unused; programs without record instructions keep
//         byte-identical scalar code, and programs with no i_record_new emit no
//         heap helper.
//       * compile_function has no program record metadata, so record
//         instructions there fail with an unknown record id typed error.
//       * Limits: record objects carry no runtime type tag or null check
//         beyond the allocation trap, so field accesses trust statically
//         validated XIR record values; record provenance is not tracked through
//         scalar program globals or calls; choices and untyped generic field/
//         member access are unsupported; record globals/constants are rejected
//         through the init_body limit.
//   - Remaining limits: no global_asm, no string-valued global unless it is
//     initialized from a string constant or string-producing concat/slice
//     operation in init_body (untyped constants whose initializer is a
//     call/length still lower to sk_unknown and are rejected), and no
//     list/choice/closure globals (record globals/constants lower to init_body
//     record instructions and are rejected).  String interpolation of
//     non-string values (`i_to_string_value` on int/bool/char/float) and
//     string-builder instructions are unsupported; list slices are unsupported;
//     the heap is a fixed 16 MiB mark-sweep arena with a 4 MiB mark worklist,
//     conservative stack/global root scanning, no block coalescing, no heap
//     growth beyond the arena and no finalizers; heap programs rely on the
//     linker entry stub to capture the process-entry rsp (stack_top) and call
//     __x_native_gc_init before init_body/main.  Float
//     support is limited to the scalar operations above (no float
//     remainder/bitwise/shift/and/or, unary ~/not, jump conditions, or
//     non-int/float `as` targets; no mixed float/non-float kinds; no external
//     float ABI).  The internal call ABI passes/returns float values as raw
//     64-bit patterns in the same integer registers/stack slots used for
//     scalar arguments; generated callers and callees agree, but this is not a
//     platform C ABI.
//
// Semantics notes:
//   - Slots live in a conventional rbp frame: slot i is the 64-bit word at
//     [rbp - 8*(i+1)].  The frame is 16-byte aligned at calls: the prologue
//     pushes rbp and subtracts align16(xnslots * 8).
//   - Parameters are copied from the target ABI registers at entry:
//       windows: rcx, rdx, r8, r9      linux: rdi, rsi, rdx, rcx
//     The backend uses four integer argument registers on both targets; extra
//     parameters (index 4 and above) are passed on the stack.
//     On Windows the remaining parameters come from the Win64 stack argument
//     area.  The caller stores argument i (0-based, i >= 4) at
//     [rsp + 32 + 8*(i-4)] in its 32-byte shadow space + stack-argument area
//     and executes `call`.  After `call` pushes the return address and the
//     callee executes `push rbp; mov rbp, rsp`, that word is at
//     [rbp + 16 (return address + saved rbp) + 32 (shadow space) + 8*(i-4)]
//     = [rbp + 48 + 8*(i-4)].  (A callee that does not account for the
//     32-byte shadow space would be off by 32.)
//     On Linux (SysV) the caller allocates align16(8*(nargs-4)) bytes on the
//     stack (a 16-byte multiple, so rsp stays 16-byte aligned at `call`),
//     stores argument i >= 4 at [rsp + 8*(i-4)], and restores rsp afterwards.
//     After `call` pushes the return address the callee's `push rbp; mov rbp,
//     rsp` leaves that first stack argument at [rbp + 16], so parameter i >= 4
//     lives at [rbp + 16 + 8*(i-4)].  The ELF `_start` stub (14 bytes without
//     init_body, 19 bytes when init_body is present) issues its calls from the
//     kernel-provided 16-byte-aligned stack, giving each callee the standard
//     SysV entry alignment (rsp % 16 == 8); every generated prologue pushes
//     rbp and subtracts a 16-byte multiple, keeping rsp 16-byte aligned at all
//     call sites.
//     The return value is passed in rax; i_return(None) and falling off the end
//     of a body return 0.
//   - Internal float ABI: every slot is still an 8-byte stack word.  Float
//     slots store the raw IEEE-754 binary64 bit pattern and float values are
//     passed as arguments and returned as their raw 64-bit bit pattern in the
//     same integer registers/stack argument slots used for scalar arguments
//     (rax for the return value).  Generated callers and callees therefore
//     agree without any XMM-register ABI; this is an internal ABI only and is
//     not compatible with external C/Win64/SysV float calling conventions.
//     The linkers ignore a float `main` result (exit status 0), matching the
//     LLVM prototype's wrapper.
//   - Arithmetic uses native two's-complement 64-bit x86 instructions and WRAPS
//     modulo 2^64 on overflow, whereas the current C runtime traps integer
//     overflow.  Comparisons are signed 64-bit (setcc l/le/g/ge/e/ne).  Float
//     arithmetic uses SSE2 addsd/subsd/mulsd/divsd (operands transferred with
//     movq xmm, r64 / movq r64, xmm) and follows IEEE-754 semantics; float
//     division by zero produces inf/NaN without trapping.  Float unary "-"
//     flips the sign bit (xor 0x8000000000000000), preserving -0.0 and NaN
//     payloads.  Float comparisons use ucomisd and ordered predicates: NaN is
//     false for ==, <, <=, >, >= and true for !=; results are canonical 0/1.
//   - i_as_type int->float emits cvtsi2sd (round-to-nearest-even); float->int
//     checks -2^63 <= d < 2^63 with ordered ucomisd against the exact double
//     bounds 0xC3E0000000000000 and 0x43E0000000000000 (NaN fails the first
//     check), branches to the same inline ud2 trap on failure, and otherwise
//     emits cvttsd2si (truncation toward zero).
//   - "/" and "%" are signed 64-bit truncating division/remainder (quotient
//     truncates toward zero, remainder takes the dividend's sign; cqo; idiv
//     rcx).  Both guard divisor == 0 with a branch to an inline trap sequence
//     (ud2; xor eax,eax) before idiv, so no hardware divide exception (#DE)
//     can be raised.  "/" also traps on INT64_MIN / -1 (the X runtime panics
//     "integer division overflow"); "%" returns 0 for INT64_MIN % -1 before
//     idiv (the X runtime returns 0).
//   - "<<" shifts left logically (wrapping mod 2^64) and ">>" shifts right
//     arithmetically, matching the X runtime.  The shift count is used as an
//     unsigned value and counts >= 64 (including negative counts) branch to the
//     same ud2 trap before the shift, matching the X runtime panic
//     "shift amount must be between 0 and 63".
//   - On a trap (division by zero, INT64_MIN / -1, invalid shift count, or an
//     out-of-range/NaN float->int conversion) the CPU raises an
//     illegal-instruction fault (STATUS_ILLEGAL_INSTRUCTION on Windows, SIGILL
//     on Linux) rather than printing the X runtime panic message; this matches
//     the stage1 LLVM prototype's guarded `llvm.trap`.  The `xor eax, eax`
//     after ud2 is deterministic dead fallback code (it is never reached
//     because ud2 faults first).
//   - Tags: bool slots are 0/1; char slots are their integer code point;
//     float slots are raw IEEE-754 binary64 bits.  Dynamic slot-type tracking
//     (unknown/float/non-float) propagates through moves, globals, calls and
//     arithmetic so hand-built/init_body XIR without static slot kinds still
//     rejects mixed float/non-float operations.
//   - Only rax, rcx, rdx, rsi, rdi and the ABI parameter registers are used as
//     scratch; callee-saved registers other than rbp are untouched.
//   - Calls (i_call) follow the selected ABI's integer argument registers and
//     keep rsp 16-byte aligned.  Calls with at most 4 arguments emit no stack
//     adjustment and no Win64 shadow space (byte-for-byte identical to the
//     original subset; callees are this module's generated functions, which
//     never read shadow space).  Calls with more than 4 arguments subtract an
//     aligned stack-argument area from rsp, store arguments 4.. at the target's
//     stack locations, load the first four into the ABI registers, call, and
//     restore rsp with add.  On Windows the allocation is
//     align16(32 + 8*(nargs-4)) and arguments start at [rsp + 32]; on Linux it
//     is align16(8*(nargs-4)) and arguments start at [rsp + 0].  Both
//     allocations are multiples of 16, so rsp stays 16-byte aligned at the
//     call instruction.
//   - `i_builtin print` writes the string's UTF-8 bytes followed by one '\n'
//     byte (matching the C runtime `print` builtin): on Windows through a
//     generated Win64 helper importing kernel32!GetStdHandle and WriteFile,
//     and on Linux inline code issuing write(2) syscalls directly;
//     the XIR dst slot receives 0.
//   - `i_builtin write_string` writes the string's UTF-8 bytes without a
//     trailing newline (matching the C runtime `write_string`, which skips the
//     write for an empty string): on Windows through a generated Win64 helper
//     importing kernel32!GetStdHandle and WriteFile, and on Linux inline
//     write(2) code; the XIR dst slot receives 0.
//   - `i_builtin exit_program` (alias `exit`) validates one integer status and
//     terminates the process, matching the C runtime `exit_program` builtin
//     (which flushes stdout, calls exit((int)code), and never returns): on
//     Windows it calls a generated Win64 helper importing kernel32!ExitProcess;
//     on Linux it issues exit_group(231) with the status in edi after loading
//     the 64-bit slot.  Output from print/write_string is unbuffered in the
//     native backend, so there is no user-space buffer to flush.  If the call
//     ever returned, the dst slot receives 0.
//   - String comparisons (`i_binary` with both operands known string slots)
//     compare `{u64 len; bytes}` objects directly: lengths are loaded from the
//     header, bytes are compared with zero-extended unsigned loads over
//     min(left_len, right_len) (memcmp order), and if all common bytes match the
//     lengths decide the result.  Equality requires equal lengths and equal
//     bytes.  Results are canonical 0/1.
//   - `i_builtin length` on a known string counts bytes whose top two bits are
//     not 10 (i.e. skips UTF-8 continuation bytes 0x80..0xBF), matching
//     x_utf8_len; for ASCII this equals the byte length.  The result is stored
//     in an integer slot.
//   - `i_typed_string_get` reads the UTF-8 scalar at an integer character
//     index, matching the C runtime x_string_get_i64 / x_index_get_slow
//     non-ASCII path: the scalar offset skips continuation bytes and the code
//     point is decoded at that byte offset (falling back to the lead byte for
//     malformed sequences).  A negative or out-of-range index branches to an
//     inline ud2 trap.
//   - String concatenation/slicing helpers copy byte payloads into the new
//     `{u64 len; bytes}` object (header at offset 0, bytes at offset 8),
//     matching the literal pool layout; slice bounds count UTF-8 code points
//     via the same continuation-byte scan as x_utf8_len / x_utf8_offset.
//   - Windows runtime helpers import only kernel32!GetStdHandle, WriteFile,
//     ExitProcess and (when the heap is used) VirtualAlloc; the Linux target
//     uses only inline syscalls (write, exit_group, mmap).
//   - Layout: compile_program concatenates functions in program.functions order
//     with no padding, then (when init_body is non-empty) the internal
//     `__x_native_init` function, then the Windows runtime helpers, then (when
//     used) the heap allocator/concat/slice helpers; calls are patched rel32 to
//     callee starts.
//   - Internal branch labels used by guarded div/rem/shift sequences are
//     allocated in a reserved negative range and filtered out of
//     Stage1NativeFunction.nf_labels (which still lists only XIR labels).
//
// Public API:
//   stage1_native_compile_function(func, target)
//       -> Result<Stage1NativeFunction, Stage1NativeError>
//      Emits one function as Bytes with resolved local label offsets and
//      unresolved call sites (rel32 field bytes are zero placeholders and
//      nc_resolved is Option.none).  It has no program record metadata, so
//      record instructions fail with an unknown record id typed error.
//   stage1_native_compile_program_with_addresses(program, target,
//                                               string_address, globals_address)
//       -> Result<Stage1NativeProgram, Stage1NativeError>
//      Emits all functions into one contiguous code buffer; every internal call
//      is resolved (nc_resolved = Option.some(callee program offset)).
//      string_address is the absolute address of the string pool (const_string
//      objects); globals_address is the absolute address of global slot 0.
//   stage1_native_compile_program_with_heap_addresses(program, target,
//       string_address, globals_address, heap_state_address)
//      Same, with heap_state_address giving the absolute address of the
//      16-byte `{ cursor, limit }` heap state when the program uses string
//      concat/slice or constructs records (the compatibility wrappers pass 0
//      for compile-only use).
//   stage1_native_uses_heap(program) -> boolean
//      True when the program contains a heap-allocating operation
//      (i_concat_string, string `+`, i_slice_get, or i_record_new); linkers use
//      this to reserve the heap state in `.data` and patch VirtualAlloc
//      imports.
//   stage1_native_heap_state_size() -> integer   (16 bytes)
//   stage1_native_compile_program_with_data(program, target, data_address)
//      Compatibility wrapper that uses data_address for both the string pool
//      and the globals region (linkers use compile_program_with_addresses so
//      the two regions can live in separate .rdata/.data sections).
//   stage1_native_compile_program(program, target)
//      Same with both addresses zero (no data/global relocation address).
//   stage1_native_globals_size(program) -> integer
//   stage1_native_globals_data(program) -> Bytes
//      Size (8 bytes per global) and zero-initialized .data payload for
//      program.globals; linkers use these to build the writable data section.
//   stage1_native_target_name(target) -> string   ("windows" / "linux")
//   stage1_native_hex(data) -> string
//      Deterministic lowercase hex dump (2 characters per byte).
//
// Output is deterministic: identical input and target produce identical bytes.

module stage1_native

import bytes
import stage1_native_gc
import stage1_xir

// Reserved name of the internal function compiled from program.init_body.
constant STAGE1_NATIVE_INIT_FUNCTION_NAME = "__x_native_init"
// Reserved names of the generated native heap/string runtime helpers.  Heap
// allocations are served by the pure-X mark-sweep collector emitted from
// stage1_native_gc (see below); these helper names are kept stable.
constant STAGE1_NATIVE_HEAP_ALLOC_HELPER = "__x_native_heap_alloc"
constant STAGE1_NATIVE_CONCAT_HELPER = "__x_native_concat"
constant STAGE1_NATIVE_SLICE_HELPER = "__x_native_slice"
constant STAGE1_NATIVE_I64_TO_STRING_HELPER = "__x_native_i64_to_string"
constant STAGE1_NATIVE_BOOL_TO_STRING_HELPER = "__x_native_bool_to_string"
constant STAGE1_NATIVE_CHAR_TO_STRING_HELPER = "__x_native_char_to_string"
constant STAGE1_NATIVE_FLOAT_TO_STRING_HELPER = "__x_native_float_to_string"
constant STAGE1_NATIVE_LIST_NEW_HELPER = "__x_native_list_new"
constant STAGE1_NATIVE_LIST_GET_HELPER = "__x_native_list_get"
constant STAGE1_NATIVE_LIST_SET_HELPER = "__x_native_list_set"
constant STAGE1_NATIVE_LIST_SLICE_HELPER = "__x_native_list_slice"
constant STAGE1_NATIVE_BUILDER_NEW_HELPER = "__x_native_builder_new"
constant STAGE1_NATIVE_BUILDER_APPEND_STR_HELPER = "__x_native_builder_append_str"
constant STAGE1_NATIVE_BUILDER_APPEND_BYTE_HELPER = "__x_native_builder_append_byte"
constant STAGE1_NATIVE_BUILDER_CLEAR_HELPER = "__x_native_builder_clear"
constant STAGE1_NATIVE_BUILDER_TO_STRING_HELPER = "__x_native_builder_to_string"
// Exception state lives in the reserved tail of the 256-byte heap/GC state
// block: +192 throw flag, +200 thrown value, +208 thrown tag.
constant STAGE1_NATIVE_THROW_FLAG_OFFSET = 192
constant STAGE1_NATIVE_THROW_VALUE_OFFSET = 200
constant STAGE1_NATIVE_THROW_TAG_OFFSET = 208
// GC wiring (wave 8).  The writable heap state block reserved by the linkers
// (stage1_native.heap_state_size() bytes) has this layout:
//   offset   0: stack_top (u64, entry rsp captured by the linker entry stub)
//   offset   8: last_collect_alloc_bytes (u64, allocation-pressure watermark)
//   offset  16: Stage1NativeGcState (176 bytes, passed as `state` to xgc_*)
//   offset 192..255: reserved zero padding
constant STAGE1_NATIVE_HEAP_STATE_SIZE = 256
constant STAGE1_NATIVE_HEAP_CHUNK_SIZE = 65536
constant STAGE1_NATIVE_GC_STACK_TOP_OFFSET = 0
constant STAGE1_NATIVE_GC_LAST_COLLECT_OFFSET = 8
constant STAGE1_NATIVE_GC_STATE_OFFSET = 16
constant STAGE1_NATIVE_GC_INIT_HELPER = "__x_native_gc_init"
constant STAGE1_NATIVE_GC_COLLECT_HELPER = "__x_native_gc_collect"
constant STAGE1_NATIVE_GC_ALLOC_COMMON_HELPER = "__x_native_gc_alloc_common"
constant STAGE1_NATIVE_GC_ALLOC_REFS_HELPER = "__x_native_gc_alloc_refs"
constant STAGE1_NATIVE_GC_RUNTIME_FUNCTION = "__x_native_gc_runtime"
// Single fixed GC arena obtained from VirtualAlloc (Windows) or inline mmap(2)
// (Linux): 16 MiB of object space plus a 4 MiB mark worklist (524288 entries,
// enough for the worst case of 16 MiB / 32-byte minimum blocks).  Both are
// demand-zeroed virtual pages; the arena is never grown or freed.
constant STAGE1_NATIVE_GC_ARENA_SIZE = 16777216
constant STAGE1_NATIVE_GC_MARK_STACK_ENTRIES = 524288
constant STAGE1_NATIVE_GC_MARK_STACK_BYTES = 4194304
constant STAGE1_NATIVE_GC_ALLOC_BYTES = 20971520
// Allocation-pressure threshold: cumulative bytes handed out since the last
// completed collection at which the next allocation triggers a collection.
constant STAGE1_NATIVE_GC_THRESHOLD = 1048576
// Record field count guard (matches stage1_native_gc max count for refs).
constant STAGE1_NATIVE_GC_MAX_COUNT_REFS = 33554432
constant STAGE1_NATIVE_GC_ENV_HELPER = "__x_native_gc_env_init"
constant STAGE1_NATIVE_GC_GREENTEA_HELPER = "__x_native_gc_greentea_scan"
constant STAGE1_NATIVE_GC_MODE_OFFSET = 216
constant STAGE1_NATIVE_GC_ZGC_EPOCH_OFFSET = 224
constant STAGE1_NATIVE_GC_DATAS_BUDGET_OFFSET = 232
constant STAGE1_NATIVE_GC_DATAS_LAST_OFFSET = 240
constant STAGE1_NATIVE_GC_GT_PAGES_OFFSET = 248
constant STAGE1_NATIVE_GC_ZGC_RELOCATED_OFFSET = 184

// Internal branch labels used by guarded div/rem/shift sequences are
// allocated in a reserved negative range and filtered out of the public
// nf_labels list.  XIR lowering labels are non-negative.
constant STAGE1_NATIVE_SYNTH_LABEL_BASE = -4000000000
constant STAGE1_NATIVE_SYNTH_LABEL_SPAN = 1000000

// Win64 stack argument geometry: the 32-byte shadow (home) space and the
// saved rbp + return address (16 bytes) place argument index 4 (the fifth
// parameter) at [rbp + 48] after `push rbp; mov rbp, rsp`.
constant STAGE1_NATIVE_WIN64_SHADOW_SPACE = 32
constant STAGE1_NATIVE_WIN64_STACK_PARAM_BASE = 48
// SysV (Linux) stack argument geometry: there is no shadow space, so after
// `call` (return address at [rbp+8]) and `push rbp; mov rbp, rsp`, argument
// index 4 (the fifth parameter) lives at [rbp + 16].
constant STAGE1_NATIVE_SYSV_STACK_PARAM_BASE = 16

// Dynamic slot type classes used for float-kind validation and propagation.
// The initial value is derived from the static Stage1XirScalarKind metadata;
// instructions then refine unknown slots (important for init_body, where all
// slot kinds are unknown, and for hand-built XIR).
constant STAGE1_NATIVE_SLOT_TYPE_UNKNOWN = 0
constant STAGE1_NATIVE_SLOT_TYPE_FLOAT = 1
constant STAGE1_NATIVE_SLOT_TYPE_NONFLOAT = 2

// Exact double bit patterns for the float->int range guard (-2^63 and 2^63).
constant STAGE1_NATIVE_F64_NEG_2_63_BITS = -4332462841530417152
constant STAGE1_NATIVE_F64_POS_2_63_BITS = 4890909195324358656

// ---------------------------------------------------------------- public types

choice Stage1NativeTarget {
    nt_windows,
    nt_linux,
}

record Stage1NativeError {
    message: string,
}

// One resolved local label: nl_offset is relative to the function start.
record Stage1NativeLabel {
    nl_label: integer,
    nl_offset: integer,
}

// One call site.  nc_offset is the offset of the rel32 immediate field within
// the function code; nc_next = nc_offset + 4 is the address of the following
// instruction that the rel32 is relative to.  nc_resolved is Option.none for
// compile_function (bytes hold a zero placeholder), or the callee's program
// offset for compile_program.
record Stage1NativeCallSite {
    nc_offset: integer,
    nc_next: integer,
    nc_target: string,
    nc_resolved: Option<integer>,
}

record Stage1NativeFunction {
    nf_name: string,
    nf_code: Bytes,
    nf_labels: [Stage1NativeLabel],
    nf_calls: [Stage1NativeCallSite],
    nf_frame_size: integer,
}

record Stage1NativeFunctionInfo {
    nfi_name: string,
    nfi_offset: integer,
    nfi_size: integer,
    nfi_frame_size: integer,
    nfi_labels: [Stage1NativeLabel],
    nfi_calls: [Stage1NativeCallSite],
}

record Stage1NativeExternalCall {
    nec_name: string,
    nec_offset: integer,
}

record Stage1NativeProgram {
    np_target: Stage1NativeTarget,
    np_code: Bytes,
    np_functions: [Stage1NativeFunctionInfo],
    np_main_name: string,
    np_main_offset: integer,
    np_external_calls: [Stage1NativeExternalCall],
}

// ---------------------------------------------------------------- internal state

record Stage1NativeFixup {
    nfx_offset: integer,
    nfx_label: integer,
}

// Function signature metadata used to validate internal call argument and
// return kinds (float vs non-float) while lowering a program.  String
// provenance inferred for parameters and return values is carried alongside
// the static scalar kinds so calls can propagate string slots and reject
// numeric/unknown arguments passed to string parameters.
record Stage1NativeFuncSig {
    nfs_name: string,
    nfs_param_kinds: [Stage1XirScalarKind],
    nfs_ret_kind: Stage1XirScalarKind,
    nfs_param_strings: [boolean],
    nfs_param_lists: [boolean],
    nfs_ret_formula: Stage1NativeStringFormula,
    nfs_ret_is_string: boolean,
}

record Stage1NativeStringFormula {
    nsf_const: boolean,
    nsf_params: integer,
    nsf_lists: integer,
}

record Stage1NativeStringSummary {
    nsm_params: [boolean],
    nsm_param_lists: [boolean],
    nsm_ret: Stage1NativeStringFormula,
}

record Stage1NativeStringSigs {
    nss_param_strings: [boolean],
    nss_ret_strings: [boolean],
    // Flat array over program.records fields (records in metadata order,
    // fields in rm_fields order): true when a record field carries a string
    // pointer value.  Inferred by the same fixed-point analysis as string
    // parameters/returns; record operations use it for provenance checks.
    nss_record_field_strings: [boolean],
    // Per-function formula summaries (indexed like program.functions) used by
    // call/call_closure lowering to instantiate string provenance per call.
    nss_summaries: [Stage1NativeStringSummary],
}

// Inferred storage kind of one record field, collected across every use in
// the program (mirrors stage1_emit_llvm).  Bit 0 = float, bit 1 = int,
// bit 2 = bool, bit 3 = char, bit 4 = unknown.  A field is stored as raw
// float bits only when every observed use is float; otherwise it uses the
// shared 64-bit slot word (strings, nested record pointers, scalars).
record Stage1NativeRecordFieldKind {
    nrf_record_id: integer,
    nrf_index: integer,
    nrf_bits: integer,
}

record Stage1NativeBuilder {
    nb_out: Bytes,
    nb_labels: [Stage1NativeLabel],
    nb_fixups: [Stage1NativeFixup],
    nb_calls: [Stage1NativeCallSite],
    nb_target: Stage1NativeTarget,
    nb_nslots: integer,
    nb_func: string,
    nb_strings: [string],
    nb_string_offsets: [integer],
    nb_data_address: integer,
    nb_has_data: boolean,
    nb_kinds: [Stage1XirScalarKind],
    nb_string_slots: [boolean],
    nb_list_string_slots: [boolean],
    nb_thrown_slots: [boolean],
    nb_slot_types: [integer],
    nb_synth_next: integer,
    nb_globals: [string],
    nb_global_is_string: [boolean],
    nb_global_kinds: [Stage1XirScalarKind],
    nb_globals_address: integer,
    nb_ret_kind: Stage1XirScalarKind,
    nb_sigs: [Stage1NativeFuncSig],
    nb_records: [Stage1XirRecordMeta],
    nb_record_field_kinds: [Stage1NativeRecordFieldKind],
    nb_record_field_strings: [boolean],
    nb_in_init_body: boolean,
    nb_release: boolean,
    nb_const_known: [boolean],
    nb_const_values: [integer],
    nb_closure_targets: [integer],
    nb_heap_state_address: integer,
}

record Stage1NativeHelper {
    nh_code: Bytes,
    nh_external_calls: [Stage1NativeExternalCall],
    nh_calls: [Stage1NativeCallSite],
}

// Generated helper metadata attached to a compiled program; the name is used
// after code layout to rebase the helper's external call offsets.
record Stage1NativeHelperEntry {
    nhe_name: string,
    nhe_external_calls: [Stage1NativeExternalCall],
}

function stage1_native_fail(message: string) {
    throw Stage1NativeError(message: message)
}

// ---------------------------------------------------------------- target helpers

function stage1_native_target_is_linux(target: Stage1NativeTarget) -> boolean {
    when target is {
        Stage1NativeTarget.nt_windows => { return false }
        Stage1NativeTarget.nt_linux => { return true }
    }
    return false
}

function stage1_native_target_name(target: Stage1NativeTarget) -> string {
    when target is {
        Stage1NativeTarget.nt_windows => { return "windows" }
        Stage1NativeTarget.nt_linux => { return "linux" }
    }
    return "unknown"
}

// Register numbers for the first four integer arguments of the selected ABI:
//   windows (Win64): rcx=1, rdx=2, r8=8, r9=9
//   linux   (SysV):  rdi=7, rsi=6, rdx=2, rcx=1
function stage1_native_param_reg(target: Stage1NativeTarget, index: integer) -> integer {
    if stage1_native_target_is_linux(target) then {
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

// ---------------------------------------------------------------- kind helpers

function stage1_native_kind_at(kinds: [Stage1XirScalarKind], slot: integer) -> Stage1XirScalarKind {
    if slot >= 0 and slot < kinds.length() then {
        return kinds[slot]
    }
    return Stage1XirScalarKind.sk_unknown
}

function stage1_native_kind_is_float(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_float => { return true }
        _ => { return false }
    }
    return false
}

function stage1_native_kind_is_char(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_char => { return true }
        _ => { return false }
    }
    return false
}

// Known non-float scalar kinds.  sk_unknown stays lenient (hand-built XIR
// fixtures and init_body use unknown slot kinds).
function stage1_native_kind_is_known_nonfloat(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_int => { return true }
        Stage1XirScalarKind.sk_bool => { return true }
        Stage1XirScalarKind.sk_char => { return true }
        _ => { return false }
    }
    return false
}

function stage1_native_kind_is_known_value(kind: Stage1XirScalarKind) -> boolean {
    if stage1_native_kind_is_float(kind) then {
        return true
    }
    return stage1_native_kind_is_known_nonfloat(kind)
}

// True when a slot kind does not statically rule out an integer operand.
// sk_unknown occurs in hand-built XIR fixtures and is accepted, matching the
// runtime check performed by the C backend.
function stage1_native_kind_allows_integer(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return true }
        Stage1XirScalarKind.sk_int => { return true }
        _ => { return false }
    }
    return false
}

function stage1_native_bool_int(value: boolean) -> integer {
    if value then {
        return 1
    }
    return 0
}

function stage1_native_kind_label(kind: Stage1XirScalarKind) -> string {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return "unknown" }
        Stage1XirScalarKind.sk_int => { return "int" }
        Stage1XirScalarKind.sk_float => { return "float" }
        Stage1XirScalarKind.sk_bool => { return "bool" }
        Stage1XirScalarKind.sk_char => { return "char" }
    }
    return "unknown"
}

// Allowed global kinds are sk_int, sk_bool, sk_char and sk_float (float slots
// hold raw IEEE-754 bits in an 8-byte .data slot).  sk_unknown is the kind the
// X lowerer assigns to string constants, so it is accepted only when
// init_body initializes the global from a string constant and never from a
// non-string value.
function stage1_native_global_kind_allowed(kind: Stage1XirScalarKind, is_string: boolean, has_nonstring: boolean) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_int => { return true }
        Stage1XirScalarKind.sk_bool => { return true }
        Stage1XirScalarKind.sk_char => { return true }
        Stage1XirScalarKind.sk_float => { return true }
        Stage1XirScalarKind.sk_unknown => {
            return true
        }
    }
    return false
}

function stage1_native_slot_is_string(slots: [boolean], slot: integer) -> boolean {
    if slot >= 0 and slot < slots.length() then {
        return slots[slot]
    }
    return false
}

function stage1_native_slot_set_string(mutable slots: [boolean], slot: integer, value: boolean) {
    if slot >= 0 and slot < slots.length() then {
        slots[slot] = value
    }
}

// Dataflow over program.init_body: returns parallel arrays (is_string,
// has_nonstring) indexed by global.  A global assigned a value from a
// const_string slot (directly, via i_move, or via another string global) is
// marked string; any other i_set_global marks has_nonstring.
function stage1_native_analyze_init_globals(program: Stage1XirProgram) -> ([boolean], [boolean]) {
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
                stage1_native_slot_set_string(slots, p.dst, true)
            }
            Stage1XirInstr.i_move(payload: p) => {
                stage1_native_slot_set_string(slots, p.dst, stage1_native_slot_is_string(slots, p.src))
            }
            Stage1XirInstr.i_get_global(payload: p) => {
                let gi = stage1_native_find_string(program.globals, p.name)
                let mutable v = false
                if gi >= 0 and gi < is_string.length() then {
                    v = is_string[gi]
                }
                stage1_native_slot_set_string(slots, p.dst, v)
            }
            Stage1XirInstr.i_set_global(payload: p) => {
                let gi = stage1_native_find_string(program.globals, p.name)
                if gi >= 0 and gi < is_string.length() then {
                    if stage1_native_slot_is_string(slots, p.src) then {
                        is_string[gi] = true
                    } else {
                        has_nonstring[gi] = true
                    }
                }
            }
            Stage1XirInstr.i_const_int(payload: p) => {
                stage1_native_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_const_bool(payload: p) => {
                stage1_native_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_const_char(payload: p) => {
                stage1_native_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_const_float_bits(payload: p) => {
                stage1_native_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_const_unit(dst: d) => {
                stage1_native_slot_set_string(slots, d, false)
            }
            Stage1XirInstr.i_const_none(dst: d) => {
                stage1_native_slot_set_string(slots, d, false)
            }
            Stage1XirInstr.i_unary(payload: p) => {
                stage1_native_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_binary(payload: p) => {
                let mutable v = false
                if p.op == "+" and stage1_native_slot_is_string(slots, p.left) and stage1_native_slot_is_string(slots, p.right) then {
                    v = true
                }
                stage1_native_slot_set_string(slots, p.dst, v)
            }
            Stage1XirInstr.i_concat_string(payload: p) => {
                stage1_native_slot_set_string(slots, p.dst, true)
            }
            Stage1XirInstr.i_slice_get(payload: p) => {
                stage1_native_slot_set_string(slots, p.dst, stage1_native_slot_is_string(slots, p.obj))
            }
            Stage1XirInstr.i_to_string_value(payload: p) => {
                stage1_native_slot_set_string(slots, p.dst, stage1_native_slot_is_string(slots, p.src))
            }
        Stage1XirInstr.i_as_type(payload: p) => {
                stage1_native_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_call(payload: p) => {
                stage1_native_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_builtin(payload: p) => {
                stage1_native_slot_set_string(slots, p.dst, false)
            }
            Stage1XirInstr.i_typed_string_get(payload: p) => {
                stage1_native_slot_set_string(slots, p.dst, false)
            }
            _ => { }
        }
        bi += 1
    }
    return (is_string, has_nonstring)
}

function stage1_native_globals_size(program: Stage1XirProgram) -> integer {
    return program.globals.length() * 8
}

function stage1_native_gc_mode_from_globals(globals: [string]) -> integer {
    let mutable i = 0
    while i < globals.length() {
        let g = globals[i]
        if g == "__x_gc_default_mode_1" or g == "__x_gc_default_mode_zgc" then { return 1 }
        if g == "__x_gc_default_mode_2" or g == "__x_gc_default_mode_greentea" then { return 2 }
        if g == "__x_gc_default_mode_3" or g == "__x_gc_default_mode_datas" then { return 3 }
        if g == "__x_gc_default_mode_0" or g == "__x_gc_default_mode_lxr" then { return 0 }
        i += 1
    }
    return 0
}

function stage1_native_globals_data(program: Stage1XirProgram) -> Bytes {
    let size = stage1_native_globals_size(program)
    let mutable out = bytes.new(size)
    let mutable i = 0
    while i < size {
        bytes.append(out, 0)
        i += 1
    }
    let mutable gi = 0
    while gi < program.globals.length() {
        let g = program.globals[gi]
        let mutable label = ""
        if g == "__x_gc_default_mode_0" or g == "__x_gc_default_mode_lxr" then { label = "lxr" }
        else if g == "__x_gc_default_mode_1" or g == "__x_gc_default_mode_zgc" then { label = "zgc" }
        else if g == "__x_gc_default_mode_2" or g == "__x_gc_default_mode_greentea" then { label = "greentea" }
        else if g == "__x_gc_default_mode_3" or g == "__x_gc_default_mode_datas" then { label = "datas" }
        if label.length() > 0 then {
            let data = bytes.from_string(label)
            let mutable k = 0
            while k < bytes.length(data) and k < 8 {
                bytes.set(out, gi * 8 + k, bytes.at(data, k))
                k += 1
            }
        }
        gi += 1
    }
    return out
}

// ---------------------------------------------------------------- record analysis

// True for every XIR instruction that mentions record/choice metadata.  Used
// to reject record/choice instructions in init_body (constant initializers)
// and to validate record uses program-wide.
function stage1_native_instr_is_record_like(instr: Stage1XirInstr) -> boolean {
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

function stage1_native_find_record(records: [Stage1XirRecordMeta], record_id: integer) -> integer {
    let mutable i = 0
    while i < records.length() {
        if records[i].rm_id == record_id then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_native_validate_record_meta(records: [Stage1XirRecordMeta]) {
    let mutable i = 0
    while i < records.length() {
        let rm = records[i]
        if rm.rm_id < 0 then {
            stage1_native_fail("record metadata at index " + string(i) + " has negative id " + string(rm.rm_id))
        }
        if rm.rm_name.length() == 0 then {
            stage1_native_fail("record metadata at index " + string(i) + " has an empty name")
        }
        let mutable j = 0
        while j < i {
            if records[j].rm_id == rm.rm_id then {
                stage1_native_fail("duplicate record id " + string(rm.rm_id) + " (records '" + records[j].rm_name + "' and '" + rm.rm_name + "')")
            }
            if records[j].rm_name == rm.rm_name then {
                stage1_native_fail("duplicate record name '" + rm.rm_name + "' (indices " + string(j) + " and " + string(i) + ")")
            }
            j += 1
        }
        let mutable fi = 0
        while fi < rm.rm_fields.length() {
            let mutable fj = 0
            while fj < fi {
                if rm.rm_fields[fj] == rm.rm_fields[fi] then {
                    stage1_native_fail("record '" + rm.rm_name + "' has duplicate field name '" + rm.rm_fields[fi] + "' (indices " + string(fj) + " and " + string(fi) + ")")
                }
                fj += 1
            }
            fi += 1
        }
        i += 1
    }
}

function stage1_native_record_field_count(records: [Stage1XirRecordMeta]) -> integer {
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
function stage1_native_record_field_flat_index(records: [Stage1XirRecordMeta], record_id: integer, index: integer) -> integer {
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

function stage1_native_record_field_is_string(records: [Stage1XirRecordMeta], field_strings: [boolean], record_id: integer, index: integer) -> boolean {
    let flat = stage1_native_record_field_flat_index(records, record_id, index)
    if flat >= 0 and flat < field_strings.length() then {
        return field_strings[flat]
    }
    return false
}

function stage1_native_record_kind_bits(kind: Stage1XirScalarKind) -> integer {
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
function stage1_native_record_field_bits_ok(bits: integer) -> boolean {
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

function stage1_native_find_record_field_kind(
    kinds: [Stage1NativeRecordFieldKind],
    record_id: integer,
    index: integer) -> integer {
    let mutable i = 0
    while i < kinds.length() {
        if kinds[i].nrf_record_id == record_id and kinds[i].nrf_index == index then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_native_record_field_is_float(
    kinds: [Stage1NativeRecordFieldKind],
    record_id: integer,
    index: integer) -> boolean {
    let pos = stage1_native_find_record_field_kind(kinds, record_id, index)
    if pos >= 0 then {
        return kinds[pos].nrf_bits == 1
    }
    return false
}

function stage1_native_record_note_field(
    mutable kinds: [Stage1NativeRecordFieldKind],
    func_name: string,
    record_meta: Stage1XirRecordMeta,
    index: integer,
    slot_kind: Stage1XirScalarKind) {
    let bits = stage1_native_record_kind_bits(slot_kind)
    let pos = stage1_native_find_record_field_kind(kinds, record_meta.rm_id, index)
    if pos < 0 then {
        kinds.push(Stage1NativeRecordFieldKind(
            nrf_record_id: record_meta.rm_id,
            nrf_index: index,
            nrf_bits: bits))
        return
    }
    let old_bits = kinds[pos].nrf_bits
    let merged = old_bits | bits
    if not stage1_native_record_field_bits_ok(merged) then {
        stage1_native_fail("record '" + record_meta.rm_name + "' field '" + record_meta.rm_fields[index]
            + "' (index " + string(index) + ") mixes incompatible scalar kinds in function `"
            + func_name + "` (new use has kind " + stage1_native_kind_label(slot_kind)
            + "); field values must use one storage representation (float bits or i64) across the program")
    }
    kinds[pos].nrf_bits = merged
}

function stage1_native_require_record(
    records: [Stage1XirRecordMeta],
    func_name: string,
    record_id: integer,
    instr_desc: string) -> Stage1XirRecordMeta {
    let ri = stage1_native_find_record(records, record_id)
    if ri < 0 then {
        stage1_native_fail(instr_desc + " references unknown record id " + string(record_id)
            + " in function `" + func_name + "`")
    }
    return records[ri]
}

function stage1_native_require_record_field(
    records: [Stage1XirRecordMeta],
    func_name: string,
    record_id: integer,
    field_index: integer,
    field_name: string,
    instr_desc: string) -> Stage1XirRecordMeta {
    let rm = stage1_native_require_record(records, func_name, record_id, instr_desc)
    if field_index < 0 or field_index >= rm.rm_fields.length() then {
        stage1_native_fail(instr_desc + " field index " + string(field_index)
            + " is out of range for record '" + rm.rm_name + "' ("
            + string(rm.rm_fields.length()) + " field(s)) in function `" + func_name + "`")
    }
    if rm.rm_fields[field_index] != field_name then {
        stage1_native_fail(instr_desc + " field name '" + field_name + "' does not match record '"
            + rm.rm_name + "' field index " + string(field_index) + " ('"
            + rm.rm_fields[field_index] + "') in function `" + func_name + "`")
    }
    return rm
}

function stage1_native_require_record_slot(func: Stage1XirFunc, slot: integer, desc: string) {
    if slot < 0 or slot >= func.xnslots then {
        stage1_native_fail(desc + " slot t" + string(slot) + " out of range in function `"
            + func.xname + "` (slots=" + string(func.xnslots) + ")")
    }
}

// Validates record metadata and all record instructions in program functions
// and infers each field's storage kind (float bits vs i64 word) across the
// whole program.  Untouched fields default to i64 storage.  Unsupported record
// forms (untyped field/member access, choices) are rejected here with typed
// errors; record/choice instructions in init_body are rejected separately by
// compile_program.
function stage1_native_analyze_records(program: Stage1XirProgram) -> [Stage1NativeRecordFieldKind] {
    stage1_native_validate_record_meta(program.records)
    let mutable kinds: [Stage1NativeRecordFieldKind] = []
    let mutable fi = 0
    while fi < program.functions.length() {
        let fn = program.functions[fi]
        let mutable ii = 0
        while ii < fn.xbody.length() {
            let instr = fn.xbody[ii]
            when instr is {
                Stage1XirInstr.i_record_new(payload: p) => {
                    stage1_native_require_record_slot(fn, p.dst, "i_record_new dst")
                    if stage1_native_kind_is_float(stage1_native_kind_at(fn.xslot_kinds, p.dst)) then {
                        stage1_native_fail("i_record_new destination slot t" + string(p.dst)
                            + " has float kind; expected a non-float slot in function `" + fn.xname + "`")
                    }
                    let rm = stage1_native_require_record(program.records, fn.xname, p.record_id, "i_record_new")
                    if p.fields.length() != rm.rm_fields.length() then {
                        stage1_native_fail("i_record_new for record '" + rm.rm_name + "' (#" + string(rm.rm_id)
                            + ") provides " + string(p.fields.length()) + " field value(s), expected "
                            + string(rm.rm_fields.length()) + " in function `" + fn.xname + "`")
                    }
                    let mutable j = 0
                    while j < p.fields.length() {
                        stage1_native_require_record_slot(fn, p.fields[j], "i_record_new field " + string(j))
                        stage1_native_record_note_field(kinds, fn.xname, rm, j,
                            stage1_native_kind_at(fn.xslot_kinds, p.fields[j]))
                        j += 1
                    }
                }
                Stage1XirInstr.i_typed_field_get(payload: p) => {
                    stage1_native_require_record_slot(fn, p.dst, "i_typed_field_get dst")
                    stage1_native_require_record_slot(fn, p.obj, "i_typed_field_get obj")
                    if stage1_native_kind_is_float(stage1_native_kind_at(fn.xslot_kinds, p.obj)) then {
                        stage1_native_fail("i_typed_field_get record object slot t" + string(p.obj)
                            + " has float kind; expected a record pointer slot in function `" + fn.xname + "`")
                    }
                    let rm = stage1_native_require_record_field(program.records, fn.xname,
                        p.record_id, p.index, p.name, "i_typed_field_get")
                    stage1_native_record_note_field(kinds, fn.xname, rm, p.index,
                        stage1_native_kind_at(fn.xslot_kinds, p.dst))
                }
                Stage1XirInstr.i_typed_field_set(payload: p) => {
                    stage1_native_require_record_slot(fn, p.obj, "i_typed_field_set obj")
                    stage1_native_require_record_slot(fn, p.value, "i_typed_field_set value")
                    if stage1_native_kind_is_float(stage1_native_kind_at(fn.xslot_kinds, p.obj)) then {
                        stage1_native_fail("i_typed_field_set record object slot t" + string(p.obj)
                            + " has float kind; expected a record pointer slot in function `" + fn.xname + "`")
                    }
                    let rm = stage1_native_require_record_field(program.records, fn.xname,
                        p.record_id, p.index, p.name, "i_typed_field_set")
                    stage1_native_record_note_field(kinds, fn.xname, rm, p.index,
                        stage1_native_kind_at(fn.xslot_kinds, p.value))
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    return kinds
}

// True when any function body constructs a record (linkers use this via
// uses_heap to reserve the heap state and allocator helper).
function stage1_native_program_uses_record_new(program: Stage1XirProgram) -> boolean {
    let mutable fi = 0
    while fi < program.functions.length() {
        let body = program.functions[fi].xbody
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_record_new(payload: _p) => { return true }
                Stage1XirInstr.i_choice_new(payload: _p) => { return true }
                Stage1XirInstr.i_make_tuple(payload: _p) => { return true }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    return false
}

// ---------------------------------------------------------------- builder

function stage1_native_bool_slots(n: integer) -> [boolean] {
    let mutable out: [boolean] = []
    while out.length() < n {
        out.push(false)
    }
    return out
}

function stage1_native_zero_slots(n: integer) -> [integer] {
    let mutable out: [integer] = []
    while out.length() < n {
        out.push(0)
    }
    return out
}

function stage1_native_member_index(records: [Stage1XirRecordMeta], name: string) -> integer {
    let mutable ri = 0
    while ri < records.length() {
        let rm = records[ri]
        let mutable fi = 0
        while fi < rm.rm_fields.length() {
            if rm.rm_fields[fi] == name then { return fi }
            fi += 1
        }
        ri += 1
    }
    return -1
}

// ---------------------------------------------------------------- string provenance analysis

function stage1_native_find_xir_func_index(functions: [Stage1XirFunc], name: string) -> integer {
    let mutable i = 0
    while i < functions.length() {
        if functions[i].xname == name then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_native_param_offsets(functions: [Stage1XirFunc]) -> [integer] {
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

function stage1_native_kind_is_unknown(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return true }
        _ => { return false }
    }
    return false
}

// Marks callee parameter ai as string-provenance when the caller passes a
// string-provenance argument and the parameter's static kind permits strings
// (sk_unknown).  Returns true when the flag changed.
function stage1_native_mark_callee_param_string(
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
    if not stage1_native_kind_is_unknown(stage1_native_kind_at(callee.xslot_kinds, pslot)) then {
        return false
    }
    param_strings[pidx] = true
    return true
}

// One fixed-point pass over a function body: forward string provenance (from
// parameters, const_string, moves, string globals and string-returning calls),
// call-argument propagation into callee parameters, return stringness, and a
// backward demand pass that promotes parameters used in string positions
// (print/write_string/length/string comparison/typed_string_get/string global
// stores/string-returning calls and returns) to string-provenance.
function stage1_native_analyze_string_function(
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
        flags = stage1_native_bool_slots(nslots)
    }
    // Seed parameter provenance from the current fixed-point state.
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
                let gi = stage1_native_find_string(globals, p.name)
                let mutable v = false
                if gi >= 0 and gi < global_is_string.length() then { v = global_is_string[gi] }
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = v }
            }
            Stage1XirInstr.i_call(payload: p) => {
                let ci = stage1_native_find_xir_func_index(functions, p.name)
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
                            if stage1_native_mark_callee_param_string(param_strings, offsets, functions, ci, ai) then {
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
                if p.dst >= 0 and p.dst < nslots then {
                    let mutable v = false
                    if p.op == "+" and p.left >= 0 and p.left < nslots and p.right >= 0 and p.right < nslots then {
                        if flags[p.left] and flags[p.right] then { v = true }
                    }
                    flags[p.dst] = v
                }
            }
            Stage1XirInstr.i_concat_string(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = true }
            }
            Stage1XirInstr.i_slice_get(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = true }
            }
            Stage1XirInstr.i_to_string_value(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then {
                    let mutable v = false
                    if p.src >= 0 and p.src < nslots then { v = flags[p.src] }
                    flags[p.dst] = v
                }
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
                    let flat = stage1_native_record_field_flat_index(records, p.record_id, j)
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
                    let fstr = stage1_native_record_field_is_string(records, field_strings, p.record_id, p.index)
                    flags[p.dst] = fstr
                }
            }
            Stage1XirInstr.i_typed_field_set(payload: p) => {
                let flat = stage1_native_record_field_flat_index(records, p.record_id, p.index)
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
    // A function returns a string when it has at least one value return and
    // every value return is string-provenance (fallthrough `return` with no
    // value emitted by the lowerer is ignored).  Only sk_unknown return kinds
    // can represent strings in XIR.
    if any_ret and all_ret_string and fi >= 0 and fi < ret_strings.length() and not ret_strings[fi] then {
        if stage1_native_kind_is_unknown(f.xret_kind) then {
            ret_strings[fi] = true
            changed = true
        }
    }
    // Backward demand pass for string-required slots.
    let mutable req: [boolean] = []
    if nslots > 0 then {
        req = stage1_native_bool_slots(nslots)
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
                    if p.op == "+" and p.left >= 0 and p.left < nslots and p.right >= 0 and p.right < nslots then {
                        let dst_demanded = p.dst >= 0 and p.dst < nslots and req[p.dst]
                        let ls = flags[p.left] or req[p.left]
                        let rs = flags[p.right] or req[p.right]
                        if (ls and not req[p.right]) or dst_demanded then {
                            if not req[p.right] then {
                                req[p.right] = true
                                req_changed = true
                            }
                        }
                        if (rs and not req[p.left]) or dst_demanded then {
                            if not req[p.left] then {
                                req[p.left] = true
                                req_changed = true
                            }
                        }
                    }
                }
                Stage1XirInstr.i_concat_string(payload: p) => {
                    if p.left >= 0 and p.left < nslots and not req[p.left] then {
                        req[p.left] = true
                        req_changed = true
                    }
                    if p.right >= 0 and p.right < nslots and not req[p.right] then {
                        req[p.right] = true
                        req_changed = true
                    }
                }
                Stage1XirInstr.i_slice_get(payload: p) => {
                    if p.obj >= 0 and p.obj < nslots and not req[p.obj] then {
                        req[p.obj] = true
                        req_changed = true
                    }
                }
                Stage1XirInstr.i_to_string_value(payload: p) => {
                    if p.src >= 0 and p.src < nslots and not req[p.src] then {
                        req[p.src] = true
                        req_changed = true
                    }
                }
                Stage1XirInstr.i_set_global(payload: p) => {
                    let gi = stage1_native_find_string(globals, p.name)
                    let mutable gs = false
                    if gi >= 0 and gi < global_is_string.length() then { gs = global_is_string[gi] }
                    if gs and p.src >= 0 and p.src < nslots and not req[p.src] then {
                        req[p.src] = true
                        req_changed = true
                    }
                }
                Stage1XirInstr.i_call(payload: p) => {
                    let ci = stage1_native_find_xir_func_index(functions, p.name)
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
                        let flat = stage1_native_record_field_flat_index(records, p.record_id, j)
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
                        let flat = stage1_native_record_field_flat_index(records, p.record_id, p.index)
                        if flat >= 0 and flat < field_strings.length() and not field_strings[flat] then {
                            field_strings[flat] = true
                            changed = true
                            req_changed = true
                        }
                    }
                }
                Stage1XirInstr.i_typed_field_set(payload: p) => {
                    let flat = stage1_native_record_field_flat_index(records, p.record_id, p.index)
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
    // Demanded parameter slots become string-provenance when their static kind
    // permits strings (sk_unknown).
    let mutable pi2 = 0
    while pi2 < f.xparams.length() {
        let pslot = f.xparams[pi2]
        let pidx = offsets[fi] + pi2
        let mutable demanded = false
        if pslot >= 0 and pslot < nslots then { demanded = req[pslot] }
        if demanded and pidx >= 0 and pidx < param_strings.length() and not param_strings[pidx] then {
            if stage1_native_kind_is_unknown(stage1_native_kind_at(f.xslot_kinds, pslot)) then {
                param_strings[pidx] = true
                changed = true
            }
        }
        pi2 += 1
    }
    return changed
}

// Fixed-point pass over program.init_body: propagates string constants, moves,
// string globals and string-returning calls into call arguments (init_body has
// no parameters or returns).  String operations in init_body are validated by
// the builder using global_is_string and the resulting function signatures.
function stage1_native_analyze_string_init_body(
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
        flags = stage1_native_bool_slots(nslots)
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
                let gi = stage1_native_find_string(globals, p.name)
                let mutable v = false
                if gi >= 0 and gi < global_is_string.length() then { v = global_is_string[gi] }
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = v }
            }
            Stage1XirInstr.i_call(payload: p) => {
                let ci = stage1_native_find_xir_func_index(functions, p.name)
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
                            if stage1_native_mark_callee_param_string(param_strings, offsets, functions, ci, ai) then {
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
                if p.dst >= 0 and p.dst < nslots then {
                    let mutable v = false
                    if p.op == "+" and p.left >= 0 and p.left < nslots and p.right >= 0 and p.right < nslots then {
                        if flags[p.left] and flags[p.right] then { v = true }
                    }
                    flags[p.dst] = v
                }
            }
            Stage1XirInstr.i_concat_string(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = true }
            }
            Stage1XirInstr.i_slice_get(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = true }
            }
            Stage1XirInstr.i_to_string_value(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then {
                    let mutable v = false
                    if p.src >= 0 and p.src < nslots then { v = flags[p.src] }
                    flags[p.dst] = v
                }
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

function stage1_native_formula_zero() -> Stage1NativeStringFormula {
    return Stage1NativeStringFormula(nsf_const: false, nsf_params: 0, nsf_lists: 0)
}

function stage1_native_formula_const() -> Stage1NativeStringFormula {
    return Stage1NativeStringFormula(nsf_const: true, nsf_params: 0, nsf_lists: 0)
}

function stage1_native_formula_merge(a: Stage1NativeStringFormula, b: Stage1NativeStringFormula) -> Stage1NativeStringFormula {
    return Stage1NativeStringFormula(
        nsf_const: a.nsf_const or b.nsf_const,
        nsf_params: a.nsf_params | b.nsf_params,
        nsf_lists: a.nsf_lists | b.nsf_lists)
}

function stage1_native_formula_may(f: Stage1NativeStringFormula) -> boolean {
    return f.nsf_const or f.nsf_params != 0 or f.nsf_lists != 0
}

function stage1_native_formula_equal(a: Stage1NativeStringFormula, b: Stage1NativeStringFormula) -> boolean {
    return a.nsf_const == b.nsf_const and a.nsf_params == b.nsf_params and a.nsf_lists == b.nsf_lists
}

function stage1_native_formula_at(arr: [Stage1NativeStringFormula], idx: integer) -> Stage1NativeStringFormula {
    if idx >= 0 and idx < arr.length() then {
        return arr[idx]
    }
    return stage1_native_formula_zero()
}

function stage1_native_formula_apply(
    ret: Stage1NativeStringFormula,
    arg_vals: [Stage1NativeStringFormula],
    arg_lists: [Stage1NativeStringFormula]) -> Stage1NativeStringFormula {
    let mutable r = Stage1NativeStringFormula(nsf_const: ret.nsf_const, nsf_params: 0, nsf_lists: 0)
    let mutable i = 0
    while i < arg_vals.length() and i < 62 {
        let bit = 1 << i
        if (ret.nsf_params & bit) != 0 then {
            r = stage1_native_formula_merge(r, arg_vals[i])
        }
        if (ret.nsf_lists & bit) != 0 then {
            r = stage1_native_formula_merge(r, arg_lists[i])
        }
        i += 1
    }
    return r
}

function stage1_native_formula_actual(f: Stage1NativeStringFormula, summary: Stage1NativeStringSummary) -> boolean {
    if f.nsf_const then {
        return true
    }
    let mutable i = 0
    while i < summary.nsm_params.length() and i < 62 {
        let bit = 1 << i
        if (f.nsf_params & bit) != 0 and summary.nsm_params[i] then {
            return true
        }
        if (f.nsf_lists & bit) != 0 and summary.nsm_param_lists[i] then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_native_closure_target_flags(
    functions: [Stage1XirFunc],
    init_body: [Stage1XirInstr]) -> [boolean] {
    let mutable flags = stage1_native_bool_slots(functions.length())
    let mutable fi = 0
    while fi < functions.length() {
        let body = functions[fi].xbody
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_make_closure(payload: p) => {
                    let ci = stage1_native_find_xir_func_index(functions, p.name)
                    if ci >= 0 and ci < flags.length() then { flags[ci] = true }
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    let mutable bi = 0
    while bi < init_body.length() {
        when init_body[bi] is {
            Stage1XirInstr.i_make_closure(payload: p) => {
                let ci = stage1_native_find_xir_func_index(functions, p.name)
                if ci >= 0 and ci < flags.length() then { flags[ci] = true }
            }
            _ => { }
        }
        bi += 1
    }
    return flags
}

function stage1_native_analyze_string_sigs(
    functions: [Stage1XirFunc],
    init_body: [Stage1XirInstr],
    init_slots: integer,
    globals: [string],
    global_is_string: [boolean],
    records: [Stage1XirRecordMeta]) -> Stage1NativeStringSigs {
    let offsets = stage1_native_param_offsets(functions)
    let mutable total_params = 0
    let mutable i = 0
    while i < functions.length() {
        total_params += functions[i].xparams.length()
        i += 1
    }
    let mutable summaries: [Stage1NativeStringSummary] = []
    i = 0
    while i < functions.length() {
        let fn = functions[i]
        let mutable ps: [boolean] = []
        let mutable pl: [boolean] = []
        let mutable pi = 0
        while pi < fn.xparams.length() {
            ps.push(false)
            pl.push(false)
            pi += 1
        }
        summaries.push(Stage1NativeStringSummary(
            nsm_params: ps,
            nsm_param_lists: pl,
            nsm_ret: stage1_native_formula_zero()))
        i += 1
    }
    let closure_target_flags = stage1_native_closure_target_flags(functions, init_body)
    let total_record_fields = stage1_native_record_field_count(records)
    let mutable field_strings: [boolean] = []
    i = 0
    while i < total_record_fields {
        field_strings.push(false)
        i += 1
    }
    let mutable changed = true
    let mutable guard = 0
    while changed and guard < 80 {
        changed = false
        guard += 1
        let mutable fi = 0
        while fi < functions.length() {
            let fn = functions[fi]
            let nslots = fn.xnslots
            let mutable vals: [Stage1NativeStringFormula] = []
            let mutable lists: [Stage1NativeStringFormula] = []
            let mutable si = 0
            while si < nslots {
                vals.push(stage1_native_formula_zero())
                lists.push(stage1_native_formula_zero())
                si += 1
            }
            let mutable pi = 0
            while pi < fn.xparams.length() {
                let ps = fn.xparams[pi]
                let pk = stage1_native_kind_at(fn.xslot_kinds, ps)
                if ps >= 0 and ps < nslots and pi < 62 and stage1_native_kind_is_unknown(pk) then {
                    let bit = 1 << pi
                    vals[ps] = stage1_native_formula_merge(
                        vals[ps],
                        Stage1NativeStringFormula(nsf_const: false, nsf_params: bit, nsf_lists: 0))
                    lists[ps] = stage1_native_formula_merge(
                        lists[ps],
                        Stage1NativeStringFormula(nsf_const: false, nsf_params: 0, nsf_lists: bit))
                }
                pi += 1
            }
            let mutable ii = 0
            while ii < fn.xbody.length() {
                let instr = fn.xbody[ii]
                let mutable dst = -1
                when instr is {
                    Stage1XirInstr.i_const_string(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_const_int(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_const_float_bits(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_const_bool(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_const_char(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_const_unit(dst: d) => { dst = d }
                    Stage1XirInstr.i_const_none(dst: d) => { dst = d }
                    Stage1XirInstr.i_move(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_unary(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_binary(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_is_type(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_as_type(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_to_string_value(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_concat_string(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_slice_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_typed_string_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_make_list(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_make_tuple(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_index_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_typed_index_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_typed_list_length(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_typed_builder_to_string(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_typed_builder_clear(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_typed_builder_append_char(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_method_call(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_builtin(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_box_new(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_box_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_make_closure(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_call_closure(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_call(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_record_new(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_typed_field_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_choice_new(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_choice_test(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_field_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_tuple_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_get_global(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_get_thrown(dst: d) => { dst = d }
                    _ => { }
                }
                let mutable new_val = stage1_native_formula_zero()
                let mutable new_list = stage1_native_formula_zero()
                when instr is {
                    Stage1XirInstr.i_const_string(payload: _p) => {
                        new_val = stage1_native_formula_const()
                    }
                    Stage1XirInstr.i_move(payload: p) => {
                        new_val = stage1_native_formula_at(vals, p.src)
                        new_list = stage1_native_formula_at(lists, p.src)
                    }
                    Stage1XirInstr.i_binary(payload: p) => {
                        if p.op == "+" then {
                            new_val = stage1_native_formula_merge(
                                stage1_native_formula_at(vals, p.left),
                                stage1_native_formula_at(vals, p.right))
                        }
                    }
                    Stage1XirInstr.i_to_string_value(payload: _p) => {
                        new_val = stage1_native_formula_const()
                    }
                    Stage1XirInstr.i_as_type(payload: p) => {
                        when p.ty is {
                            Stage1XirTypetest.tt_string => { new_val = stage1_native_formula_const() }
                            _ => { }
                        }
                    }
                    Stage1XirInstr.i_concat_string(payload: _p) => {
                        new_val = stage1_native_formula_const()
                    }
                    Stage1XirInstr.i_slice_get(payload: p) => {
                        new_val = stage1_native_formula_at(vals, p.obj)
                        new_list = stage1_native_formula_at(lists, p.obj)
                    }
                    Stage1XirInstr.i_make_list(payload: p) => {
                        let mutable f = stage1_native_formula_zero()
                        let mutable j = 0
                        while j < p.items.length() {
                            f = stage1_native_formula_merge(
                                f, stage1_native_formula_at(vals, p.items[j]))
                            j += 1
                        }
                        new_list = f
                    }
                    Stage1XirInstr.i_index_get(payload: p) => {
                        new_val = stage1_native_formula_at(lists, p.obj)
                    }
                    Stage1XirInstr.i_typed_index_get(payload: p) => {
                        new_val = stage1_native_formula_at(lists, p.obj)
                    }
                    Stage1XirInstr.i_typed_builder_to_string(payload: _p) => {
                        new_val = stage1_native_formula_const()
                    }
                    Stage1XirInstr.i_method_call(payload: p) => {
                        if p.name == "to_string" then {
                            new_val = stage1_native_formula_const()
                        }
                    }
                    Stage1XirInstr.i_typed_field_get(payload: p) => {
                        if stage1_native_record_field_is_string(records, field_strings, p.record_id, p.index) then {
                            new_val = stage1_native_formula_const()
                        }
                    }
                    Stage1XirInstr.i_record_new(payload: p) => {
                        let mutable j = 0
                        while j < p.fields.length() {
                            if stage1_native_formula_actual(
                                stage1_native_formula_at(vals, p.fields[j]), summaries[fi]) then {
                                let flat = stage1_native_record_field_flat_index(records, p.record_id, j)
                                if flat >= 0 and flat < field_strings.length() and not field_strings[flat] then {
                                    field_strings[flat] = true
                                    changed = true
                                }
                            }
                            j += 1
                        }
                    }
                    Stage1XirInstr.i_typed_field_set(payload: p) => {
                        if stage1_native_formula_actual(
                            stage1_native_formula_at(vals, p.value), summaries[fi]) then {
                            let flat = stage1_native_record_field_flat_index(records, p.record_id, p.index)
                            if flat >= 0 and flat < field_strings.length() and not field_strings[flat] then {
                                field_strings[flat] = true
                                changed = true
                            }
                        }
                    }
                    Stage1XirInstr.i_get_global(payload: p) => {
                        let gi = stage1_native_find_string(globals, p.name)
                        if gi >= 0 and gi < global_is_string.length() and global_is_string[gi] then {
                            new_val = stage1_native_formula_const()
                        }
                    }
                    Stage1XirInstr.i_builtin(payload: p) => {
                        if p.name == "format_fixed" or p.name == "strings.fixed" or p.name == "_runtime_format_fixed" or p.name == "argument_string" or p.name == "read_stdin_all" or p.name == "strings.join" or p.name == "strings.pad_left" or p.name == "_runtime_format_scientific" then {
                            new_val = stage1_native_formula_const()
                        }
                    }
                    Stage1XirInstr.i_call(payload: p) => {
                        let ci = stage1_native_find_xir_func_index(functions, p.name)
                        if ci >= 0 then {
                            let mutable summary = summaries[ci]
                            let mutable argv: [Stage1NativeStringFormula] = []
                            let mutable argl: [Stage1NativeStringFormula] = []
                            let mutable j = 0
                            while j < p.args.length() {
                                argv.push(stage1_native_formula_at(vals, p.args[j]))
                                argl.push(stage1_native_formula_at(lists, p.args[j]))
                                j += 1
                            }
                            new_val = stage1_native_formula_apply(summary.nsm_ret, argv, argl)
                            let callee_fn = functions[ci]
                            j = 0
                            while j < p.args.length() and j < summary.nsm_params.length() {
                                let callee_pk = stage1_native_kind_at(callee_fn.xslot_kinds, callee_fn.xparams[j])
                                if stage1_native_kind_is_unknown(callee_pk) and stage1_native_formula_actual(argv[j], summaries[fi]) and not summary.nsm_params[j] then {
                                    summary.nsm_params[j] = true
                                    changed = true
                                }
                                if stage1_native_kind_is_unknown(callee_pk) and stage1_native_formula_actual(argl[j], summaries[fi]) and not summary.nsm_param_lists[j] then {
                                    summary.nsm_param_lists[j] = true
                                    changed = true
                                }
                                j += 1
                            }
                        }
                    }
                    Stage1XirInstr.i_call_closure(payload: p) => {
                        let mutable argv: [Stage1NativeStringFormula] = []
                        let mutable argl: [Stage1NativeStringFormula] = []
                        let mutable j = 0
                        while j < p.args.length() {
                            argv.push(stage1_native_formula_at(vals, p.args[j].slot))
                            argl.push(stage1_native_formula_at(lists, p.args[j].slot))
                            j += 1
                        }
                        let mutable ci2 = 0
                        while ci2 < summaries.length() {
                            if ci2 < closure_target_flags.length() and closure_target_flags[ci2] then {
                                let applied = stage1_native_formula_apply(summaries[ci2].nsm_ret, argv, argl)
                                new_val = stage1_native_formula_merge(new_val, applied)
                            }
                            ci2 += 1
                        }
                    }
                    _ => { }
                }
                if dst >= 0 and dst < nslots then {
                    if stage1_native_kind_is_known_value(stage1_native_kind_at(fn.xslot_kinds, dst)) then {
                        new_val = stage1_native_formula_zero()
                        new_list = stage1_native_formula_zero()
                    }
                    vals[dst] = new_val
                    lists[dst] = new_list
                }
                ii += 1
            }
            let mutable ret_f = stage1_native_formula_zero()
            let mutable bi = 0
            while bi < fn.xbody.length() {
                when fn.xbody[bi] is {
                    Stage1XirInstr.i_return(value: rv) => {
                        when rv is {
                            Option.some(value: slot) => {
                                ret_f = stage1_native_formula_merge(
                                    ret_f, stage1_native_formula_at(vals, slot))
                            }
                            Option.none => { }
                        }
                    }
                    _ => { }
                }
                bi += 1
            }
            if stage1_native_kind_is_known_value(fn.xret_kind) then {
                ret_f = stage1_native_formula_zero()
            }
            let old = summaries[fi].nsm_ret
            if not stage1_native_formula_equal(old, ret_f) then {
                summaries[fi] = Stage1NativeStringSummary(
                    nsm_params: summaries[fi].nsm_params,
                    nsm_param_lists: summaries[fi].nsm_param_lists,
                    nsm_ret: ret_f)
                changed = true
            }
            fi += 1
        }
    }
    let mutable param_strings: [boolean] = []
    let mutable ret_strings: [boolean] = []
    let mutable fi2 = 0
    while fi2 < functions.length() {
        let summary = summaries[fi2]
        let mutable pi = 0
        while pi < summary.nsm_params.length() {
            param_strings.push(summary.nsm_params[pi])
            pi += 1
        }
        ret_strings.push(stage1_native_formula_may(summary.nsm_ret))
        fi2 += 1
    }
    return Stage1NativeStringSigs(
        nss_param_strings: param_strings,
        nss_ret_strings: ret_strings,
        nss_record_field_strings: field_strings,
        nss_summaries: summaries)
}

// Scans one function/init body with the same forward string-provenance rules
// as the fixed-point analysis and reports which heap-allocating string
// operations occur: (uses_concat, uses_slice).  `flags` is seeded by the
// caller (parameters for functions; empty for init_body).
function stage1_native_scan_heap_body(
    body: [Stage1XirInstr],
    nslots: integer,
    mutable flags: [boolean],
    functions: [Stage1XirFunc],
    offsets: [integer],
    string_sigs: Stage1NativeStringSigs,
    globals: [string],
    global_is_string: [boolean],
    records: [Stage1XirRecordMeta]) -> (boolean, boolean, boolean) {
    let mutable uses_concat = false
    let mutable uses_slice = false
    let mutable uses_extra = false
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
                let gi = stage1_native_find_string(globals, p.name)
                let mutable v = false
                if gi >= 0 and gi < global_is_string.length() then { v = global_is_string[gi] }
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = v }
            }
            Stage1XirInstr.i_call(payload: p) => {
                let ci = stage1_native_find_xir_func_index(functions, p.name)
                let mutable v = false
                if ci >= 0 and ci < string_sigs.nss_ret_strings.length() then {
                    v = string_sigs.nss_ret_strings[ci]
                }
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = v }
            }
            Stage1XirInstr.i_binary(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then {
                    let mutable v = false
                    if p.op == "+" and p.left >= 0 and p.left < nslots and p.right >= 0 and p.right < nslots then {
                        if flags[p.left] and flags[p.right] then {
                            v = true
                            uses_concat = true
                        } else if flags[p.left] or flags[p.right] then {
                            v = true
                            uses_concat = true
                        }
                    }
                    flags[p.dst] = v
                }
            }
            Stage1XirInstr.i_concat_string(payload: p) => {
                uses_concat = true
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = true }
            }
            Stage1XirInstr.i_slice_get(payload: p) => {
                uses_slice = true
                uses_extra = true
                if p.dst >= 0 and p.dst < nslots then {
                    let mutable v = false
                    if p.obj >= 0 and p.obj < nslots then { v = flags[p.obj] }
                    flags[p.dst] = v
                }
            }
            Stage1XirInstr.i_to_string_value(payload: p) => {
                uses_extra = true
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = true }
            }
            Stage1XirInstr.i_as_type(payload: p) => {
                when p.ty is {
                    Stage1XirTypetest.tt_string => {
                        uses_extra = true
                        if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = true }
                    }
                    _ => {
                        if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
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
            Stage1XirInstr.i_builtin(payload: p) => {
                if p.name == "new_string_builder" or p.name == "format_fixed" or p.name == "strings.fixed" or p.name == "_runtime_format_fixed" then {
                    uses_extra = true
                }
                if p.name == "format_fixed" or p.name == "strings.fixed" or p.name == "_runtime_format_fixed" then {
                    if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = true }
                } else {
                    if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
                }
                if p.name == "print" or p.name == "write_string" then {
                    if p.args.length() >= 1 then {
                        let a = p.args[0]
                        let mutable astr = false
                        if a >= 0 and a < nslots then { astr = flags[a] }
                        if not astr then { uses_extra = true }
                    }
                }
            }
            Stage1XirInstr.i_typed_string_get(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_record_new(payload: p) => {
                uses_extra = true
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_choice_new(payload: p) => {
                uses_extra = true
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_make_tuple(payload: p) => {
                uses_extra = true
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_make_list(payload: p) => {
                uses_extra = true
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_box_new(payload: p) => {
                uses_extra = true
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_box_get(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_make_closure(payload: p) => {
                uses_extra = true
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_call_closure(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_index_get(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_typed_index_get(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_typed_list_length(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_typed_builder_clear(payload: p) => {
                uses_extra = true
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
                uses_extra = true
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = false }
            }
            Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
                uses_extra = true
                if p.dst >= 0 and p.dst < nslots then { flags[p.dst] = true }
            }
            Stage1XirInstr.i_method_call(payload: p) => {
                uses_extra = true
                if p.dst >= 0 and p.dst < nslots then {
                    flags[p.dst] = p.name == "to_string"
                }
            }
            Stage1XirInstr.i_set_throw(src: _s) => {
                uses_extra = true
            }
            Stage1XirInstr.i_throw(src: _s) => {
                uses_extra = true
            }
            Stage1XirInstr.i_get_thrown(dst: d) => {
                uses_extra = true
                if d >= 0 and d < nslots then { flags[d] = false }
            }
            // Throw-state checks/clears read or write the heap state block even
            // when the program allocates nothing (e.g. `write_string` is
            // followed by `jump_if_throw`), so reserve the state block whenever
            // they appear.
            Stage1XirInstr.i_jump_if_throw(label: _l) => {
                uses_extra = true
            }
            Stage1XirInstr.i_clear_throw => {
                uses_extra = true
            }
            Stage1XirInstr.i_rethrow => {
                uses_extra = true
            }
            Stage1XirInstr.i_typed_field_get(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then {
                    flags[p.dst] = stage1_native_record_field_is_string(
                        records, string_sigs.nss_record_field_strings, p.record_id, p.index)
                }
            }
            _ => { }
        }
        ii += 1
    }
    return (uses_concat, uses_slice, uses_extra)
}

function stage1_native_program_heap_features_with_sigs(
    program: Stage1XirProgram,
    global_is_string: [boolean],
    string_sigs: Stage1NativeStringSigs) -> (boolean, boolean, boolean) {
    let functions = program.functions
    let offsets = stage1_native_param_offsets(functions)
    let mutable uses_concat = false
    let mutable uses_slice = false
    let mutable uses_extra = false
    let mutable fi = 0
    while fi < functions.length() {
        let f = functions[fi]
        let mutable flags = stage1_native_bool_slots(f.xnslots)
        let mutable pi = 0
        while pi < f.xparams.length() {
            let pidx = offsets[fi] + pi
            if pidx >= 0 and pidx < string_sigs.nss_param_strings.length() and string_sigs.nss_param_strings[pidx] then {
                let pslot = f.xparams[pi]
                if pslot >= 0 and pslot < f.xnslots then { flags[pslot] = true }
            }
            pi += 1
        }
        let (c, s, e) = stage1_native_scan_heap_body(
            f.xbody, f.xnslots, flags, functions, offsets, string_sigs,
            program.globals, global_is_string, program.records)
        if c then { uses_concat = true }
        if s then { uses_slice = true }
        if e then { uses_extra = true }
        fi += 1
    }
    let mutable init_nslots = program.init_slots
    if init_nslots < 0 then { init_nslots = 0 }
    let mutable init_flags = stage1_native_bool_slots(init_nslots)
    let (ic, slice_hit, init_extra) = stage1_native_scan_heap_body(
        program.init_body, init_nslots, init_flags, functions, offsets, string_sigs,
        program.globals, global_is_string, program.records)
    if ic then { uses_concat = true }
    if slice_hit then { uses_slice = true }
    if init_extra then { uses_extra = true }
    return (uses_concat, uses_slice, uses_extra)
}

function stage1_native_uses_heap(program: Stage1XirProgram) -> boolean {
    let pruned = stage1_native_prune_program(program)
    let (global_is_string, global_has_nonstring) = stage1_native_analyze_init_globals(pruned)
    let string_sigs = stage1_native_analyze_string_sigs(
        pruned.functions, pruned.init_body, pruned.init_slots,
        pruned.globals, global_is_string, pruned.records)
    let (uses_concat, uses_slice, uses_extra) = stage1_native_program_heap_features_with_sigs(
        pruned, global_is_string, string_sigs)
    return uses_concat or uses_slice or uses_extra or stage1_native_program_uses_record_new(pruned)
}

function stage1_native_heap_state_size() -> integer {
    return STAGE1_NATIVE_HEAP_STATE_SIZE
}

// Initializes dynamic slot type classes from the static slot kinds.  Slots
// without a static kind start as unknown; instructions refine them.
function stage1_native_slot_types_init(nslots: integer, kinds: [Stage1XirScalarKind]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < nslots {
        let kind = stage1_native_kind_at(kinds, i)
        let mutable t = STAGE1_NATIVE_SLOT_TYPE_UNKNOWN
        if stage1_native_kind_is_float(kind) then {
            t = STAGE1_NATIVE_SLOT_TYPE_FLOAT
        } else if stage1_native_kind_is_known_nonfloat(kind) then {
            t = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
        }
        out.push(t)
        i += 1
    }
    return out
}

function stage1_native_builder_new(
    target: Stage1NativeTarget,
    nslots: integer,
    fname: string,
    string_table: [string],
    string_offsets: [integer],
    data_address: integer,
    has_data: boolean,
    kinds: [Stage1XirScalarKind],
    globals: [string],
    global_is_string: [boolean],
    global_kinds: [Stage1XirScalarKind],
    globals_address: integer,
    ret_kind: Stage1XirScalarKind,
    sigs: [Stage1NativeFuncSig],
    records: [Stage1XirRecordMeta],
    record_field_kinds: [Stage1NativeRecordFieldKind],
    record_field_strings: [boolean],
    in_init_body: boolean,
    release: boolean = false,
    closure_targets: [integer] = [],
    heap_state_address: integer = 0) -> Stage1NativeBuilder {
    let labels: [Stage1NativeLabel] = []
    let fixups: [Stage1NativeFixup] = []
    let calls: [Stage1NativeCallSite] = []
    return Stage1NativeBuilder(
        nb_out: bytes.new(64),
        nb_labels: labels,
        nb_fixups: fixups,
        nb_calls: calls,
        nb_target: target,
        nb_nslots: nslots,
        nb_func: fname,
        nb_strings: string_table,
        nb_string_offsets: string_offsets,
        nb_data_address: data_address,
        nb_has_data: has_data,
        nb_kinds: kinds,
        nb_string_slots: stage1_native_bool_slots(nslots),
        nb_list_string_slots: stage1_native_bool_slots(nslots),
        nb_thrown_slots: stage1_native_bool_slots(nslots),
        nb_slot_types: stage1_native_slot_types_init(nslots, kinds),
        nb_synth_next: STAGE1_NATIVE_SYNTH_LABEL_BASE,
        nb_globals: globals,
        nb_global_is_string: global_is_string,
        nb_global_kinds: global_kinds,
        nb_globals_address: globals_address,
        nb_ret_kind: ret_kind,
        nb_sigs: sigs,
        nb_records: records,
        nb_record_field_kinds: record_field_kinds,
        nb_record_field_strings: record_field_strings,
        nb_in_init_body: in_init_body,
        nb_release: release,
        nb_const_known: stage1_native_bool_slots(nslots),
        nb_const_values: stage1_native_zero_slots(nslots),
        nb_closure_targets: closure_targets,
        nb_heap_state_address: heap_state_address)
}

function stage1_native_slot_type_at(b: Stage1NativeBuilder, slot: integer) -> integer {
    if slot >= 0 and slot < b.nb_slot_types.length() then {
        return b.nb_slot_types[slot]
    }
    return STAGE1_NATIVE_SLOT_TYPE_UNKNOWN
}

function stage1_native_slot_set_type(mutable b: Stage1NativeBuilder, slot: integer, value: integer) {
    if slot >= 0 and slot < b.nb_slot_types.length() then {
        b.nb_slot_types[slot] = value
    }
}

function stage1_native_find_sig(sigs: [Stage1NativeFuncSig], name: string) -> Option<Stage1NativeFuncSig> {
    let mutable i = 0
    while i < sigs.length() {
        if sigs[i].nfs_name == name then {
            return Option.some(value: sigs[i])
        }
        i += 1
    }
    return Option.none
}

function stage1_native_find_string(string_table: [string], text: string) -> integer {
    let mutable i = 0
    while i < string_table.length() {
        if string_table[i] == text then {
            return i
        }
        i += 1
    }
    return -1
}

// ---------------------------------------------------------------- raw emitters

function stage1_native_patch_i32(data: Bytes, offset: integer, value: integer) {
    bytes.set(data, offset, value & 255)
    bytes.set(data, offset + 1, (value >> 8) & 255)
    bytes.set(data, offset + 2, (value >> 16) & 255)
    bytes.set(data, offset + 3, (value >> 24) & 255)
}

function stage1_native_emit_u8(mutable b: Stage1NativeBuilder, value: integer) {
    bytes.append(b.nb_out, value & 255)
}

function stage1_native_emit_u32(mutable b: Stage1NativeBuilder, value: integer) {
    bytes.append(b.nb_out, value & 255)
    bytes.append(b.nb_out, (value >> 8) & 255)
    bytes.append(b.nb_out, (value >> 16) & 255)
    bytes.append(b.nb_out, (value >> 24) & 255)
}

function stage1_native_emit_u64(mutable b: Stage1NativeBuilder, value: integer) {
    bytes.append(b.nb_out, value & 255)
    bytes.append(b.nb_out, (value >> 8) & 255)
    bytes.append(b.nb_out, (value >> 16) & 255)
    bytes.append(b.nb_out, (value >> 24) & 255)
    bytes.append(b.nb_out, (value >> 32) & 255)
    bytes.append(b.nb_out, (value >> 40) & 255)
    bytes.append(b.nb_out, (value >> 48) & 255)
    bytes.append(b.nb_out, (value >> 56) & 255)
}

// REX prefix: 0100 W R X B.  R extends the ModRM.reg field, X the SIB index,
// B the ModRM.rm field (or the low 3 bits of a register opcode).
function stage1_native_emit_rex(mutable b: Stage1NativeBuilder, w: boolean, r: boolean, x: boolean, base: boolean) {
    let mutable rex = 64
    if w then { rex += 8 }
    if r then { rex += 4 }
    if x then { rex += 2 }
    if base then { rex += 1 }
    stage1_native_emit_u8(b, rex)
}

function stage1_native_emit_modrm(mutable b: Stage1NativeBuilder, mod: integer, reg: integer, rm: integer) {
    stage1_native_emit_u8(b, (mod << 6) | ((reg & 7) << 3) | (rm & 7))
}

// 64-bit memory operand [rbp + disp] with reg in the ModRM.reg field.
// disp uses the compact disp8 form whenever it fits in -128..127.
function stage1_native_emit_rbp_mem(mutable b: Stage1NativeBuilder, opcode: integer, reg: integer, disp: integer) {
    stage1_native_emit_rex(b, true, reg >= 8, false, false)
    stage1_native_emit_u8(b, opcode)
    if disp >= -128 and disp <= 127 then {
        stage1_native_emit_modrm(b, 1, reg, 5)
        stage1_native_emit_u8(b, disp & 255)
    } else {
        stage1_native_emit_modrm(b, 2, reg, 5)
        stage1_native_emit_u32(b, disp)
    }
}

// mov dst, src (64-bit, 0x89 /r: r/m64 <- r64).
function stage1_native_emit_mov_rr(mutable b: Stage1NativeBuilder, dst: integer, src: integer) {
    stage1_native_emit_rex(b, true, src >= 8, false, dst >= 8)
    stage1_native_emit_u8(b, 0x89)
    stage1_native_emit_modrm(b, 3, src, dst)
}

// mov reg, imm64 (REX.W + B8+rd).
function stage1_native_emit_mov_r_imm64(mutable b: Stage1NativeBuilder, reg: integer, value: integer) {
    stage1_native_emit_rex(b, true, false, false, reg >= 8)
    stage1_native_emit_u8(b, 0xB8 + (reg & 7))
    stage1_native_emit_u64(b, value)
}

function stage1_native_emit_mov_r_imm32_sext64(mutable b: Stage1NativeBuilder, reg: integer, value: integer) {
    stage1_native_emit_rex(b, true, false, false, reg >= 8)
    stage1_native_emit_u8(b, 0xC7)
    stage1_native_emit_modrm(b, 3, 0, reg)
    stage1_native_emit_u32(b, value)
}

function stage1_native_emit_const_imm(mutable b: Stage1NativeBuilder, reg: integer, value: integer) {
    if b.nb_release and value >= -2147483648 and value <= 2147483647 then {
        stage1_native_emit_mov_r_imm32_sext64(b, reg, value)
    } else {
        stage1_native_emit_mov_r_imm64(b, reg, value)
    }
}

// op dst, src (64-bit r/m64,r64 form: opcode = 01 add, 29 sub, 21 and, 09 or,
// 31 xor, 39 cmp, 85 test).  For 85 (test) the operand order is irrelevant.
function stage1_native_emit_alu_rr(mutable b: Stage1NativeBuilder, opcode: integer, dst: integer, src: integer) {
    stage1_native_emit_rex(b, true, src >= 8, false, dst >= 8)
    stage1_native_emit_u8(b, opcode)
    stage1_native_emit_modrm(b, 3, src, dst)
}

// imul dst, src (64-bit, REX.W 0F AF /r with reg = dst, rm = src).
function stage1_native_emit_imul_rr(mutable b: Stage1NativeBuilder, dst: integer, src: integer) {
    stage1_native_emit_rex(b, true, dst >= 8, false, src >= 8)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0xAF)
    stage1_native_emit_modrm(b, 3, dst, src)
}

// REX.W F7 /digit on reg: digit 2 = not, digit 3 = neg.
function stage1_native_emit_unary_f7(mutable b: Stage1NativeBuilder, digit: integer, reg: integer) {
    stage1_native_emit_rex(b, true, false, false, reg >= 8)
    stage1_native_emit_u8(b, 0xF7)
    stage1_native_emit_modrm(b, 3, digit, reg)
}

// setcc al; movzx rax, al  (cc is the low nibble: 4 = e, 5 = ne, C = l,
// E = le, F = g, D = ge).
function stage1_native_emit_setcc_rax(mutable b: Stage1NativeBuilder, cc: integer) {
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x90 + cc)
    stage1_native_emit_u8(b, 0xC0)
    stage1_native_emit_rex(b, true, false, false, false)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0xB6)
    stage1_native_emit_u8(b, 0xC0)
}

// setcc r/m8 (mod=3).  Only al (rm=0) and cl (rm=1) are used here.
function stage1_native_emit_setcc_byte(mutable b: Stage1NativeBuilder, cc: integer, rm: integer) {
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x90 + cc)
    stage1_native_emit_modrm(b, 3, 0, rm)
}

// movzx rax, al
function stage1_native_emit_movzx_rax_al(mutable b: Stage1NativeBuilder) {
    stage1_native_emit_rex(b, true, false, false, false)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0xB6)
    stage1_native_emit_u8(b, 0xC0)
}

// 66 REX.W 0F 6E /r: movq xmm, r64 (low 64 bits, no conversion).
function stage1_native_emit_movq_xmm_gpr(mutable b: Stage1NativeBuilder, xmm: integer, gpr: integer) {
    stage1_native_emit_u8(b, 0x66)
    stage1_native_emit_rex(b, true, xmm >= 8, false, gpr >= 8)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x6E)
    stage1_native_emit_modrm(b, 3, xmm, gpr)
}

// 66 REX.W 0F 7E /r: movq r64, xmm (low 64 bits, no conversion).
function stage1_native_emit_movq_gpr_xmm(mutable b: Stage1NativeBuilder, gpr: integer, xmm: integer) {
    stage1_native_emit_u8(b, 0x66)
    stage1_native_emit_rex(b, true, xmm >= 8, false, gpr >= 8)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x7E)
    stage1_native_emit_modrm(b, 3, xmm, gpr)
}

// F2 0F <opcode> /r: scalar double SSE2 operation xmm_dst <- xmm_dst op xmm_src.
// opcode: 58 add, 5C sub, 59 mul, 5E div.
function stage1_native_emit_sse_binop(mutable b: Stage1NativeBuilder, opcode: integer, dst_xmm: integer, src_xmm: integer) {
    stage1_native_emit_u8(b, 0xF2)
    if dst_xmm >= 8 or src_xmm >= 8 then {
        stage1_native_emit_rex(b, false, dst_xmm >= 8, false, src_xmm >= 8)
    }
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, opcode)
    stage1_native_emit_modrm(b, 3, dst_xmm, src_xmm)
}

// 66 0F 2E /r: ucomisd xmm_dst, xmm_src (sets ZF/PF/CF; unordered => all 1).
function stage1_native_emit_ucomisd(mutable b: Stage1NativeBuilder, dst_xmm: integer, src_xmm: integer) {
    stage1_native_emit_u8(b, 0x66)
    if dst_xmm >= 8 or src_xmm >= 8 then {
        stage1_native_emit_rex(b, false, dst_xmm >= 8, false, src_xmm >= 8)
    }
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x2E)
    stage1_native_emit_modrm(b, 3, dst_xmm, src_xmm)
}

// rax = left bits, rcx = right bits -> rax = left op right (SSE2 double).
function stage1_native_emit_float_arith_op(mutable b: Stage1NativeBuilder, op: string) {
    stage1_native_emit_movq_xmm_gpr(b, 0, 0)
    stage1_native_emit_movq_xmm_gpr(b, 1, 1)
    let mutable opcode = 0x58
    if op == "-" then {
        opcode = 0x5C
    } else if op == "*" then {
        opcode = 0x59
    } else if op == "/" then {
        opcode = 0x5E
    }
    stage1_native_emit_sse_binop(b, opcode, 0, 1)
    stage1_native_emit_movq_gpr_xmm(b, 0, 0)
}

// rax = left bits, rcx = right bits -> rax = canonical 0/1 ordered comparison.
// NaN is false for ==, <, <=, >, >= and true for != (ordered semantics).
function stage1_native_emit_float_compare_op(mutable b: Stage1NativeBuilder, op: string) {
    stage1_native_emit_movq_xmm_gpr(b, 0, 0)
    stage1_native_emit_movq_xmm_gpr(b, 1, 1)
    stage1_native_emit_ucomisd(b, 0, 1)
    if op == "==" then {
        // ordered equal: ZF=1 and PF=0
        stage1_native_emit_setcc_byte(b, 0x4, 0)
        stage1_native_emit_setcc_byte(b, 0xB, 1)
        stage1_native_emit_u8(b, 0x20)
        stage1_native_emit_u8(b, 0xC8)
        stage1_native_emit_movzx_rax_al(b)
        return
    }
    if op == "!=" then {
        // unordered or not equal: ZF=0 or PF=1
        stage1_native_emit_setcc_byte(b, 0x5, 0)
        stage1_native_emit_setcc_byte(b, 0xA, 1)
        stage1_native_emit_u8(b, 0x08)
        stage1_native_emit_u8(b, 0xC8)
        stage1_native_emit_movzx_rax_al(b)
        return
    }
    if op == "<" then {
        // ordered less: CF=1 and PF=0
        stage1_native_emit_setcc_byte(b, 0x2, 0)
        stage1_native_emit_setcc_byte(b, 0xB, 1)
        stage1_native_emit_u8(b, 0x20)
        stage1_native_emit_u8(b, 0xC8)
        stage1_native_emit_movzx_rax_al(b)
        return
    }
    if op == "<=" then {
        // ordered less-or-equal: (CF=1 or ZF=1) and PF=0
        stage1_native_emit_setcc_byte(b, 0x6, 0)
        stage1_native_emit_setcc_byte(b, 0xB, 1)
        stage1_native_emit_u8(b, 0x20)
        stage1_native_emit_u8(b, 0xC8)
        stage1_native_emit_movzx_rax_al(b)
        return
    }
    if op == ">" then {
        // ordered greater: CF=0 and ZF=0 (unordered has CF=1)
        stage1_native_emit_setcc_byte(b, 0x7, 0)
        stage1_native_emit_movzx_rax_al(b)
        return
    }
    if op == ">=" then {
        // ordered greater-or-equal: CF=0 (unordered has CF=1)
        stage1_native_emit_setcc_byte(b, 0x3, 0)
        stage1_native_emit_movzx_rax_al(b)
        return
    }
    stage1_native_fail("unsupported float comparison operator `" + op + "` in function `" + b.nb_func + "`")
}

// rax = raw float bits -> rax = sign bit flipped (xor 0x8000000000000000).
function stage1_native_emit_float_neg_op(mutable b: Stage1NativeBuilder) {
    stage1_native_emit_mov_r_imm64(b, 1, -9223372036854775807 - 1)
    stage1_native_emit_alu_rr(b, 0x31, 0, 1)
}

// rax = int64 -> rax = IEEE-754 double bits (cvtsi2sd, round-to-nearest-even).
function stage1_native_emit_int_to_float_op(mutable b: Stage1NativeBuilder) {
    stage1_native_emit_u8(b, 0xF2)
    stage1_native_emit_rex(b, true, false, false, false)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x2A)
    stage1_native_emit_modrm(b, 3, 0, 0)
    stage1_native_emit_movq_gpr_xmm(b, 0, 0)
}

// rax = float bits -> rax = int64 (truncation toward zero).  Guards
// -2^63 <= d < 2^63 with ordered ucomisd checks (NaN fails the first) and
// branches to an inline ud2 trap otherwise, matching the LLVM prototype.
function stage1_native_emit_float_to_int_op(mutable b: Stage1NativeBuilder) {
    let trap = stage1_native_new_internal_label(b)
    let done = stage1_native_new_internal_label(b)
    stage1_native_emit_movq_xmm_gpr(b, 0, 0)
    // rcx = -2^63 double bits; ucomisd d, -2^63; jb trap (CF=1: d < -2^63 or NaN)
    stage1_native_emit_mov_r_imm64(b, 1, STAGE1_NATIVE_F64_NEG_2_63_BITS)
    stage1_native_emit_movq_xmm_gpr(b, 1, 1)
    stage1_native_emit_ucomisd(b, 0, 1)
    stage1_native_emit_jcc_to(b, 0x2, trap)
    // rdx = 2^63 double bits; ucomisd d, 2^63; jae trap (CF=0: d >= 2^63)
    stage1_native_emit_mov_r_imm64(b, 2, STAGE1_NATIVE_F64_POS_2_63_BITS)
    stage1_native_emit_movq_xmm_gpr(b, 2, 2)
    stage1_native_emit_ucomisd(b, 0, 2)
    stage1_native_emit_jcc_to(b, 0x3, trap)
    // cvttsd2si rax, xmm0 (F2 REX.W 0F 2C /r)
    stage1_native_emit_u8(b, 0xF2)
    stage1_native_emit_rex(b, true, false, false, false)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x2C)
    stage1_native_emit_modrm(b, 3, 0, 0)
    stage1_native_emit_jmp_to(b, done)
    stage1_native_define_internal_label(b, trap)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x0B)
    stage1_native_emit_u8(b, 0x31)
    stage1_native_emit_u8(b, 0xC0)
    stage1_native_define_internal_label(b, done)
}

// REX.W 83 /digit ib: 64-bit ALU with sign-extended imm8.
// digit: 0 = add, 4 = and, 5 = sub, 7 = cmp.
function stage1_native_emit_alu64_imm8(mutable b: Stage1NativeBuilder, digit: integer, reg: integer, value: integer) {
    stage1_native_emit_rex(b, true, false, false, reg >= 8)
    stage1_native_emit_u8(b, 0x83)
    stage1_native_emit_modrm(b, 3, digit, reg)
    stage1_native_emit_u8(b, value & 255)
}

// 81 /digit id: 32-bit ALU with imm32 (zero-extends the result into r64).
// digit: 1 = or, 4 = and, 7 = cmp.
function stage1_native_emit_alu32_imm32(mutable b: Stage1NativeBuilder, digit: integer, reg: integer, value: integer) {
    if reg >= 8 then {
        stage1_native_emit_u8(b, 0x41)
    }
    stage1_native_emit_u8(b, 0x81)
    stage1_native_emit_modrm(b, 3, digit, reg)
    stage1_native_emit_u32(b, value)
}

// C1 /4 ib: shift r32 left by imm8 (zero-extends the result into r64).
function stage1_native_emit_shl32_imm8(mutable b: Stage1NativeBuilder, reg: integer, count: integer) {
    if reg >= 8 then {
        stage1_native_emit_u8(b, 0x41)
    }
    stage1_native_emit_u8(b, 0xC1)
    stage1_native_emit_modrm(b, 3, 4, reg)
    stage1_native_emit_u8(b, count & 255)
}

// movzx r32, byte ptr [base + disp] (base must not be rsp/rbp/r12/r13; only
// rsi/rdi are used).  disp is restricted to 0..127 here.
function stage1_native_emit_movzx_byte_base_disp(mutable b: Stage1NativeBuilder, dst: integer, base: integer, disp: integer) {
    if dst >= 8 or base >= 8 then {
        stage1_native_emit_rex(b, false, dst >= 8, false, base >= 8)
    }
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0xB6)
    if disp == 0 then {
        stage1_native_emit_modrm(b, 0, dst, base)
    } else {
        stage1_native_emit_modrm(b, 1, dst, base)
        stage1_native_emit_u8(b, disp & 255)
    }
}

// movzx r32, byte ptr [base + index] (scale 1).  base must not be
// rsp/rbp/r12/r13 and index must not be rsp/r12; the string comparison helper
// uses rax/rcx as bases and rdi as the index.  The 32-bit destination
// zero-extends into the 64-bit register.
function stage1_native_emit_movzx_byte_base_index(mutable b: Stage1NativeBuilder, dst: integer, base: integer, index: integer) {
    stage1_native_emit_rex(b, false, dst >= 8, index >= 8, base >= 8)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0xB6)
    stage1_native_emit_modrm(b, 0, dst, 4)
    stage1_native_emit_u8(b, ((index & 7) << 3) | (base & 7))
}

// mov r64, [base] (base must not be rsp/rbp/r12/r13; only rsi/rdi are used).
function stage1_native_emit_mov_r64_deref(mutable b: Stage1NativeBuilder, dst: integer, base: integer) {
    stage1_native_emit_rex(b, true, dst >= 8, false, base >= 8)
    stage1_native_emit_u8(b, 0x8B)
    stage1_native_emit_modrm(b, 0, dst, base)
}

// mov [base], r64 (0x89 /r; base must not be rsp/rbp/r12/r13; rcx/rax are used).
function stage1_native_emit_store_r64_deref(mutable b: Stage1NativeBuilder, base: integer, src: integer) {
    stage1_native_emit_rex(b, true, src >= 8, false, base >= 8)
    stage1_native_emit_u8(b, 0x89)
    stage1_native_emit_modrm(b, 0, src, base)
}

// mov r64, [base + disp] (0x8B /r).  base must not be rsp/rbp/r12/r13; the
// heap/string helpers use r8..r11/rax bases.
function stage1_native_emit_mov_r64_base_disp(mutable b: Stage1NativeBuilder, dst: integer, base: integer, disp: integer) {
    stage1_native_emit_rex(b, true, dst >= 8, false, base >= 8)
    stage1_native_emit_u8(b, 0x8B)
    if disp == 0 and (base & 7) != 5 then {
        stage1_native_emit_modrm(b, 0, dst, base)
    } else if disp >= -128 and disp <= 127 then {
        stage1_native_emit_modrm(b, 1, dst, base)
        stage1_native_emit_u8(b, disp & 255)
    } else {
        stage1_native_emit_modrm(b, 2, dst, base)
        stage1_native_emit_u32(b, disp)
    }
}

// mov [base + disp], r64 (0x89 /r).  Same base restrictions as above.
function stage1_native_emit_store_r64_base_disp(mutable b: Stage1NativeBuilder, base: integer, disp: integer, src: integer) {
    stage1_native_emit_rex(b, true, src >= 8, false, base >= 8)
    stage1_native_emit_u8(b, 0x89)
    if disp == 0 and (base & 7) != 5 then {
        stage1_native_emit_modrm(b, 0, src, base)
    } else if disp >= -128 and disp <= 127 then {
        stage1_native_emit_modrm(b, 1, src, base)
        stage1_native_emit_u8(b, disp & 255)
    } else {
        stage1_native_emit_modrm(b, 2, src, base)
        stage1_native_emit_u32(b, disp)
    }
}

// mov byte ptr [base], src8 (0x88 /r, mod=0).  base must not be rsp/rbp/r12/r13.
function stage1_native_emit_store_byte_base(mutable b: Stage1NativeBuilder, base: integer, src: integer) {
    stage1_native_emit_rex(b, false, src >= 8, false, base >= 8)
    stage1_native_emit_u8(b, 0x88)
    stage1_native_emit_modrm(b, 0, src, base)
}

// mov byte ptr [rbp + disp], src8
function stage1_native_emit_store_byte_rbp_disp(mutable b: Stage1NativeBuilder, disp: integer, src: integer) {
    if src >= 8 then {
        stage1_native_emit_rex(b, false, true, false, false)
    }
    stage1_native_emit_u8(b, 0x88)
    if disp >= -128 and disp <= 127 then {
        stage1_native_emit_modrm(b, 1, src, 5)
        stage1_native_emit_u8(b, disp & 255)
    } else {
        stage1_native_emit_modrm(b, 2, src, 5)
        stage1_native_emit_u32(b, disp)
    }
}

// mov r32, imm32 (REX.B + B8+rd id); zero-extends into the 64-bit register.
function stage1_native_emit_mov_r32_imm32(mutable b: Stage1NativeBuilder, reg: integer, value: integer) {
    if reg >= 8 then {
        stage1_native_emit_rex(b, false, false, false, true)
    }
    stage1_native_emit_u8(b, 0xB8 + (reg & 7))
    stage1_native_emit_u32(b, value)
}

// REX.W C1 /digit ib: 64-bit shift by imm8.  digit 4 = shl, 5 = shr, 7 = sar.
function stage1_native_emit_shift64_imm8(mutable b: Stage1NativeBuilder, digit: integer, reg: integer, count: integer) {
    stage1_native_emit_rex(b, true, false, false, reg >= 8)
    stage1_native_emit_u8(b, 0xC1)
    stage1_native_emit_modrm(b, 3, digit, reg)
    stage1_native_emit_u8(b, count & 255)
}

// Emits a 4-byte zero placeholder and returns the offset of its first byte.
function stage1_native_emit_rel32_placeholder(mutable b: Stage1NativeBuilder) -> integer {
    let offset = bytes.length(b.nb_out)
    stage1_native_emit_u32(b, 0)
    return offset
}

// jmp rel32; returns the offset of the rel32 field.
function stage1_native_emit_jmp_placeholder(mutable b: Stage1NativeBuilder) -> integer {
    stage1_native_emit_u8(b, 0xE9)
    return stage1_native_emit_rel32_placeholder(b)
}

// jcc rel32 (0F 80+cc); returns the offset of the rel32 field.
function stage1_native_emit_jcc_placeholder(mutable b: Stage1NativeBuilder, cc: integer) -> integer {
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x80 + cc)
    return stage1_native_emit_rel32_placeholder(b)
}

// call rel32; returns the offset of the rel32 field.
function stage1_native_emit_call_placeholder(mutable b: Stage1NativeBuilder) -> integer {
    stage1_native_emit_u8(b, 0xE8)
    return stage1_native_emit_rel32_placeholder(b)
}

// ---------------------------------------------------------------- internal labels

function stage1_native_is_internal_label(label: integer) -> boolean {
    return label <= STAGE1_NATIVE_SYNTH_LABEL_BASE and label > STAGE1_NATIVE_SYNTH_LABEL_BASE - STAGE1_NATIVE_SYNTH_LABEL_SPAN
}

function stage1_native_new_internal_label(mutable b: Stage1NativeBuilder) -> integer {
    b.nb_synth_next -= 1
    if not stage1_native_is_internal_label(b.nb_synth_next) then {
        stage1_native_fail("too many internal labels in function `" + b.nb_func + "`")
    }
    return b.nb_synth_next
}

function stage1_native_define_internal_label(mutable b: Stage1NativeBuilder, label: integer) {
    b.nb_labels.push(Stage1NativeLabel(nl_label: label, nl_offset: bytes.length(b.nb_out)))
}

function stage1_native_emit_jmp_to(mutable b: Stage1NativeBuilder, label: integer) {
    let offset = stage1_native_emit_jmp_placeholder(b)
    b.nb_fixups.push(Stage1NativeFixup(nfx_offset: offset, nfx_label: label))
}

function stage1_native_emit_jcc_to(mutable b: Stage1NativeBuilder, cc: integer, label: integer) {
    let offset = stage1_native_emit_jcc_placeholder(b, cc)
    b.nb_fixups.push(Stage1NativeFixup(nfx_offset: offset, nfx_label: label))
}

// ---------------------------------------------------------------- slot access

function stage1_native_slot_disp(b: Stage1NativeBuilder, slot: integer) -> integer {
    if slot < 0 or slot >= b.nb_nslots then {
        stage1_native_fail("slot t" + string(slot) + " out of range in function `" + b.nb_func + "` (slots=" + string(b.nb_nslots) + ")")
    }
    return -8 * (slot + 1)
}

// mov reg, [rbp + slot_disp(slot)]   (0x8B /r)
function stage1_native_emit_load_slot(mutable b: Stage1NativeBuilder, slot: integer, reg: integer) {
    let disp = stage1_native_slot_disp(b, slot)
    stage1_native_emit_rbp_mem(b, 0x8B, reg, disp)
}

// mov [rbp + slot_disp(slot)], reg   (0x89 /r)
function stage1_native_emit_store_slot(mutable b: Stage1NativeBuilder, slot: integer, reg: integer) {
    let disp = stage1_native_slot_disp(b, slot)
    stage1_native_emit_rbp_mem(b, 0x89, reg, disp)
}

// ---------------------------------------------------------------- labels

function stage1_native_find_label(labels: [Stage1NativeLabel], label: integer) -> Option<integer> {
    let mutable i = 0
    while i < labels.length() {
        if labels[i].nl_label == label then {
            return Option.some(value: labels[i].nl_offset)
        }
        i += 1
    }
    return Option.none
}

function stage1_native_has_label(labels: [Stage1NativeLabel], label: integer) -> boolean {
    when stage1_native_find_label(labels, label) is {
        Option.some(value: _) => { return true }
        Option.none => { return false }
    }
    return false
}

function stage1_native_resolve_fixups(mutable b: Stage1NativeBuilder) {
    let mutable i = 0
    while i < b.nb_fixups.length() {
        let fx = b.nb_fixups[i]
        when stage1_native_find_label(b.nb_labels, fx.nfx_label) is {
            Option.some(value: target_offset) => {
                let rel = target_offset - (fx.nfx_offset + 4)
                stage1_native_patch_i32(b.nb_out, fx.nfx_offset, rel)
            }
            Option.none => {
                stage1_native_fail("undefined label L" + string(fx.nfx_label) + " in function `" + b.nb_func + "`")
            }
        }
        i += 1
    }
}

// ---------------------------------------------------------------- prologue / epilogue

function stage1_native_frame_size(nslots: integer) -> integer {
    let needed = nslots * 8
    return ((needed + 15) / 16) * 16
}

// push rbp; mov rbp, rsp; sub rsp, frame_size (omitted when frame_size is 0).
function stage1_native_emit_prologue(mutable b: Stage1NativeBuilder, frame_size: integer) {
    stage1_native_emit_u8(b, 0x55)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x89)
    stage1_native_emit_u8(b, 0xE5)
    if frame_size > 0 then {
        if frame_size <= 127 then {
            stage1_native_emit_u8(b, 0x48)
            stage1_native_emit_u8(b, 0x83)
            stage1_native_emit_u8(b, 0xEC)
            stage1_native_emit_u8(b, frame_size & 255)
        } else {
            stage1_native_emit_u8(b, 0x48)
            stage1_native_emit_u8(b, 0x81)
            stage1_native_emit_u8(b, 0xEC)
            stage1_native_emit_u32(b, frame_size)
        }
    }
}

// leave; ret
function stage1_native_emit_epilogue(mutable b: Stage1NativeBuilder) {
    stage1_native_emit_u8(b, 0xC9)
    stage1_native_emit_u8(b, 0xC3)
}

// xor eax, eax; leave; ret
function stage1_native_emit_return_none(mutable b: Stage1NativeBuilder) {
    stage1_native_emit_u8(b, 0x31)
    stage1_native_emit_u8(b, 0xC0)
    stage1_native_emit_epilogue(b)
}

// ---------------------------------------------------------------- Win64 stack helpers

function stage1_native_align16(value: integer) -> integer {
    return ((value + 15) / 16) * 16
}

// cmp rcx, imm8 (REX.W 83 /7 ib, sign-extended).
function stage1_native_emit_cmp_rcx_imm8(mutable b: Stage1NativeBuilder, value: integer) {
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x83)
    stage1_native_emit_u8(b, 0xF9)
    stage1_native_emit_u8(b, value & 255)
}

// sub rsp, amount (imm8 form when amount <= 127, imm32 otherwise).
function stage1_native_emit_sub_rsp(mutable b: Stage1NativeBuilder, amount: integer) {
    if amount <= 127 then {
        stage1_native_emit_u8(b, 0x48)
        stage1_native_emit_u8(b, 0x83)
        stage1_native_emit_u8(b, 0xEC)
        stage1_native_emit_u8(b, amount & 255)
    } else {
        stage1_native_emit_u8(b, 0x48)
        stage1_native_emit_u8(b, 0x81)
        stage1_native_emit_u8(b, 0xEC)
        stage1_native_emit_u32(b, amount)
    }
}

// add rsp, amount (imm8 form when amount <= 127, imm32 otherwise).
function stage1_native_emit_add_rsp(mutable b: Stage1NativeBuilder, amount: integer) {
    if amount <= 127 then {
        stage1_native_emit_u8(b, 0x48)
        stage1_native_emit_u8(b, 0x83)
        stage1_native_emit_u8(b, 0xC4)
        stage1_native_emit_u8(b, amount & 255)
    } else {
        stage1_native_emit_u8(b, 0x48)
        stage1_native_emit_u8(b, 0x81)
        stage1_native_emit_u8(b, 0xC4)
        stage1_native_emit_u32(b, amount)
    }
}

// mov [rsp + disp], reg  (disp >= 0; disp8 form with SIB when disp <= 127).
function stage1_native_emit_store_rsp_disp(mutable b: Stage1NativeBuilder, disp: integer, reg: integer) {
    stage1_native_emit_rex(b, true, reg >= 8, false, false)
    stage1_native_emit_u8(b, 0x89)
    if disp >= 0 and disp <= 127 then {
        stage1_native_emit_modrm(b, 1, reg, 4)
        stage1_native_emit_u8(b, 0x24)
        stage1_native_emit_u8(b, disp & 255)
    } else {
        stage1_native_emit_modrm(b, 2, reg, 4)
        stage1_native_emit_u8(b, 0x24)
        stage1_native_emit_u32(b, disp)
    }
}

// ---------------------------------------------------------------- operations

// rax already holds the operand.
function stage1_native_check_numeric_operand(b: Stage1NativeBuilder, slot: integer, op: string) {
    if slot < 0 or slot >= b.nb_nslots then {
        return
    }
    if b.nb_string_slots[slot] then {
        stage1_native_fail("operator `" + op + "` does not support string operand t" + string(slot) + " in function `" + b.nb_func + "`")
    }
    let kind = stage1_native_kind_at(b.nb_kinds, slot)
    if stage1_native_kind_is_float(kind) then {
        stage1_native_fail("operator `" + op + "` does not support float operand t" + string(slot) + " in function `" + b.nb_func + "`")
    }
}

// Human-readable slot kind for diagnostics: string provenance wins, otherwise
// the static slot kind label (unknown when metadata is absent).
function stage1_native_slot_kind_text(b: Stage1NativeBuilder, slot: integer) -> string {
    if stage1_native_slot_is_string(b.nb_string_slots, slot) then {
        return "string"
    }
    return stage1_native_kind_label(stage1_native_kind_at(b.nb_kinds, slot))
}

function stage1_native_emit_unary_op(mutable b: Stage1NativeBuilder, op: string) {
    if op == "+" then {
        return
    }
    if op == "-" then {
        stage1_native_emit_unary_f7(b, 3, 0)
        return
    }
    if op == "~" then {
        stage1_native_emit_unary_f7(b, 2, 0)
        return
    }
    if op == "not" then {
        stage1_native_emit_alu_rr(b, 0x85, 0, 0)
        stage1_native_emit_setcc_rax(b, 0x4)
        return
    }
    stage1_native_fail("unsupported unary operator `" + op + "` in function `" + b.nb_func + "`")
}

// Guarded signed 64-bit division: rax = dividend, rcx = divisor; quotient ends
// up in rax.  Branches to an inline ud2 trap on divisor == 0 or on
// INT64_MIN / -1 (both are X runtime panics, and the latter would raise #DE).
function stage1_native_emit_div_op(mutable b: Stage1NativeBuilder) {
    let trap = stage1_native_new_internal_label(b)
    let ok = stage1_native_new_internal_label(b)
    let done = stage1_native_new_internal_label(b)
    // test rcx, rcx ; jz trap
    stage1_native_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_emit_jcc_to(b, 0x4, trap)
    // mov rdx, INT64_MIN ; cmp rax, rdx ; jne ok
    stage1_native_emit_mov_r_imm64(b, 2, -9223372036854775807 - 1)
    stage1_native_emit_alu_rr(b, 0x39, 0, 2)
    stage1_native_emit_jcc_to(b, 0x5, ok)
    // cmp rcx, -1 ; je trap
    stage1_native_emit_cmp_rcx_imm8(b, -1)
    stage1_native_emit_jcc_to(b, 0x4, trap)
    // ok: cqo ; idiv rcx ; jmp done
    stage1_native_define_internal_label(b, ok)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x99)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0xF7)
    stage1_native_emit_u8(b, 0xF9)
    stage1_native_emit_jmp_to(b, done)
    // trap: ud2 ; xor eax, eax
    stage1_native_define_internal_label(b, trap)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x0B)
    stage1_native_emit_u8(b, 0x31)
    stage1_native_emit_u8(b, 0xC0)
    stage1_native_define_internal_label(b, done)
}

// Guarded signed 64-bit remainder: rax = dividend, rcx = divisor; remainder
// ends up in rax.  Traps on divisor == 0; INT64_MIN % -1 returns 0 without
// executing idiv (the X runtime defines this as 0 instead of raising #DE).
function stage1_native_emit_mod_op(mutable b: Stage1NativeBuilder) {
    let trap = stage1_native_new_internal_label(b)
    let normal = stage1_native_new_internal_label(b)
    let done = stage1_native_new_internal_label(b)
    // test rcx, rcx ; jz trap
    stage1_native_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_emit_jcc_to(b, 0x4, trap)
    // mov rdx, INT64_MIN ; cmp rax, rdx ; jne normal
    stage1_native_emit_mov_r_imm64(b, 2, -9223372036854775807 - 1)
    stage1_native_emit_alu_rr(b, 0x39, 0, 2)
    stage1_native_emit_jcc_to(b, 0x5, normal)
    // cmp rcx, -1 ; jne normal
    stage1_native_emit_cmp_rcx_imm8(b, -1)
    stage1_native_emit_jcc_to(b, 0x5, normal)
    // INT64_MIN % -1 == 0
    stage1_native_emit_u8(b, 0x31)
    stage1_native_emit_u8(b, 0xC0)
    stage1_native_emit_jmp_to(b, done)
    // normal: cqo ; idiv rcx ; mov rax, rdx ; jmp done
    stage1_native_define_internal_label(b, normal)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x99)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0xF7)
    stage1_native_emit_u8(b, 0xF9)
    stage1_native_emit_mov_rr(b, 0, 2)
    stage1_native_emit_jmp_to(b, done)
    // trap: ud2 ; xor eax, eax
    stage1_native_define_internal_label(b, trap)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x0B)
    stage1_native_emit_u8(b, 0x31)
    stage1_native_emit_u8(b, 0xC0)
    stage1_native_define_internal_label(b, done)
}

// Guarded shift: rax = value, rcx = count.  op is "<<" (shl, wrapping) or
// ">>" (sar, arithmetic).  An unsigned count >= 64 branches to the ud2 trap
// before the shift, matching the X runtime range check 0..63.
function stage1_native_emit_shift_op(mutable b: Stage1NativeBuilder, op: string) {
    let trap = stage1_native_new_internal_label(b)
    let done = stage1_native_new_internal_label(b)
    // cmp rcx, 64 ; jae trap  (unsigned: catches negative counts too)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x83)
    stage1_native_emit_u8(b, 0xF9)
    stage1_native_emit_u8(b, 0x40)
    stage1_native_emit_jcc_to(b, 0x3, trap)
    // shl rax, cl / sar rax, cl
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0xD3)
    if op == "<<" then {
        stage1_native_emit_u8(b, 0xE0)
    } else {
        stage1_native_emit_u8(b, 0xF8)
    }
    stage1_native_emit_jmp_to(b, done)
    // trap: ud2 ; xor eax, eax
    stage1_native_define_internal_label(b, trap)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x0B)
    stage1_native_emit_u8(b, 0x31)
    stage1_native_emit_u8(b, 0xC0)
    stage1_native_define_internal_label(b, done)
}

// rax already holds left and rcx already holds right; result is placed in rax.
function stage1_native_emit_binary_op(mutable b: Stage1NativeBuilder, op: string) {
    if op == "+" then {
        stage1_native_emit_alu_rr(b, 0x01, 0, 1)
        return
    }
    if op == "-" then {
        stage1_native_emit_alu_rr(b, 0x29, 0, 1)
        return
    }
    if op == "*" then {
        stage1_native_emit_imul_rr(b, 0, 1)
        return
    }
    if op == "/" then {
        stage1_native_emit_div_op(b)
        return
    }
    if op == "%" then {
        stage1_native_emit_mod_op(b)
        return
    }
    if op == "<<" or op == ">>" then {
        stage1_native_emit_shift_op(b, op)
        return
    }
    if op == "&" or op == "and" then {
        stage1_native_emit_alu_rr(b, 0x21, 0, 1)
        return
    }
    if op == "|" or op == "or" then {
        stage1_native_emit_alu_rr(b, 0x09, 0, 1)
        return
    }
    if op == "^" then {
        stage1_native_emit_alu_rr(b, 0x31, 0, 1)
        return
    }
    if op == "==" then {
        stage1_native_emit_alu_rr(b, 0x39, 0, 1)
        stage1_native_emit_setcc_rax(b, 0x4)
        return
    }
    if op == "!=" then {
        stage1_native_emit_alu_rr(b, 0x39, 0, 1)
        stage1_native_emit_setcc_rax(b, 0x5)
        return
    }
    if op == "<" then {
        stage1_native_emit_alu_rr(b, 0x39, 0, 1)
        stage1_native_emit_setcc_rax(b, 0xC)
        return
    }
    if op == "<=" then {
        stage1_native_emit_alu_rr(b, 0x39, 0, 1)
        stage1_native_emit_setcc_rax(b, 0xE)
        return
    }
    if op == ">" then {
        stage1_native_emit_alu_rr(b, 0x39, 0, 1)
        stage1_native_emit_setcc_rax(b, 0xF)
        return
    }
    if op == ">=" then {
        stage1_native_emit_alu_rr(b, 0x39, 0, 1)
        stage1_native_emit_setcc_rax(b, 0xD)
        return
    }
    stage1_native_fail("unsupported binary operator `" + op + "` in function `" + b.nb_func + "`")
}

// Loads src into rax, tests it, and emits a rel32 condition code jump.
function stage1_native_emit_jump_if(mutable b: Stage1NativeBuilder, src: integer, cc: integer, label: integer) {
    stage1_native_emit_load_slot(b, src, 0)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    let offset = stage1_native_emit_jcc_placeholder(b, cc)
    b.nb_fixups.push(Stage1NativeFixup(nfx_offset: offset, nfx_label: label))
}

// Emits the inline UTF-8 scalar lookup for i_typed_string_get.  The object
// slot holds a NativeString pointer `{ u64 len; u8 bytes[len] }` and the index
// slot a signed 64-bit character index.  The code point is left zero-extended
// in rax.
//
// Index semantics mirror the C runtime x_string_get_i64 / x_index_get_slow
// non-ASCII path:
//   - negative index -> out of range
//   - count code points as bytes whose top two bits are not 10 (x_utf8_len);
//     index >= count -> out of range
//   - iterate `index` scalars, skipping continuation bytes after each lead
//     byte (x_utf8_offset), if the scan reaches the end first trap
//   - decode the scalar at the resulting offset with the same 1/2/3/4-byte
//     validity checks as x_utf8_decode_at, falling back to the lead byte for
//     malformed or truncated sequences
// Out-of-range indices branch to an inline ud2 trap (the C runtime panics
// "string index is out of range").  The scan is bounded by the string length
// even for huge indices.  Scratch registers: rax, rcx, rdx, rsi, rdi, r8
// (all caller-saved; r8 is an ABI parameter register on Windows and r8 is
// call-clobbered on Linux).
function stage1_native_emit_typed_string_get(mutable b: Stage1NativeBuilder, obj_slot: integer, index_slot: integer) {
    let count_loop = stage1_native_new_internal_label(b)
    let count_done = stage1_native_new_internal_label(b)
    let count_skip = stage1_native_new_internal_label(b)
    let scan_loop = stage1_native_new_internal_label(b)
    let inner = stage1_native_new_internal_label(b)
    let inner_done = stage1_native_new_internal_label(b)
    let decode = stage1_native_new_internal_label(b)
    let try3 = stage1_native_new_internal_label(b)
    let try4 = stage1_native_new_internal_label(b)
    let trap = stage1_native_new_internal_label(b)
    let done = stage1_native_new_internal_label(b)
    // rsi = NativeString*, rcx = index
    stage1_native_emit_load_slot(b, obj_slot, 6)
    stage1_native_emit_load_slot(b, index_slot, 1)
    // if index < 0 -> trap
    stage1_native_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_emit_jcc_to(b, 0x8, trap)
    // rdx = len; rsi = data; rdi = end = data + len
    stage1_native_emit_mov_r64_deref(b, 2, 6)
    stage1_native_emit_alu64_imm8(b, 0, 6, 8)
    stage1_native_emit_mov_rr(b, 7, 6)
    stage1_native_emit_alu_rr(b, 0x01, 7, 2)
    // Pass 1: rax = x_utf8_len(data, len): count bytes whose top two bits
    // are not 10.  This is the exact bound check used by x_index_get_slow
    // (negative indices were rejected above); r8 is the scan cursor.
    stage1_native_emit_u8(b, 0x31)
    stage1_native_emit_u8(b, 0xC0)
    stage1_native_emit_mov_rr(b, 8, 6)
    stage1_native_define_internal_label(b, count_loop)
    stage1_native_emit_alu_rr(b, 0x39, 8, 7)
    stage1_native_emit_jcc_to(b, 0x3, count_done)
    stage1_native_emit_movzx_byte_base_disp(b, 2, 8, 0)
    stage1_native_emit_alu32_imm32(b, 4, 2, 0xC0)
    stage1_native_emit_alu32_imm32(b, 7, 2, 0x80)
    stage1_native_emit_jcc_to(b, 0x4, count_skip)
    stage1_native_emit_alu64_imm8(b, 0, 0, 1)
    stage1_native_define_internal_label(b, count_skip)
    stage1_native_emit_alu64_imm8(b, 0, 8, 1)
    stage1_native_emit_jmp_to(b, count_loop)
    stage1_native_define_internal_label(b, count_done)
    // if index >= codepoint count -> trap
    stage1_native_emit_alu_rr(b, 0x39, 1, 0)
    stage1_native_emit_jcc_to(b, 0x3, trap)
    stage1_native_define_internal_label(b, scan_loop)
    // if cur >= end -> trap (bounds safety for malformed continuation runs)
    stage1_native_emit_alu_rr(b, 0x39, 6, 7)
    stage1_native_emit_jcc_to(b, 0x3, trap)
    // if count == 0 -> decode
    stage1_native_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_emit_jcc_to(b, 0x4, decode)
    // advance to the next scalar: cur++ then skip continuation bytes
    stage1_native_emit_alu64_imm8(b, 0, 6, 1)
    stage1_native_define_internal_label(b, inner)
    stage1_native_emit_alu_rr(b, 0x39, 6, 7)
    stage1_native_emit_jcc_to(b, 0x3, inner_done)
    stage1_native_emit_movzx_byte_base_disp(b, 0, 6, 0)
    stage1_native_emit_alu32_imm32(b, 4, 0, 0xC0)
    stage1_native_emit_alu32_imm32(b, 7, 0, 0x80)
    stage1_native_emit_jcc_to(b, 0x5, inner_done)
    stage1_native_emit_alu64_imm8(b, 0, 6, 1)
    stage1_native_emit_jmp_to(b, inner)
    stage1_native_define_internal_label(b, inner_done)
    stage1_native_emit_alu64_imm8(b, 5, 1, 1)
    stage1_native_emit_jmp_to(b, scan_loop)
    stage1_native_define_internal_label(b, decode)
    // eax = b0
    stage1_native_emit_movzx_byte_base_disp(b, 0, 6, 0)
    // b0 < 0x80 -> done (eax already the code point)
    stage1_native_emit_alu32_imm32(b, 7, 0, 0x80)
    stage1_native_emit_jcc_to(b, 0x2, done)
    // 2-byte sequence: (b0 & 0xE0) == 0xC0
    stage1_native_emit_mov_rr(b, 2, 0)
    stage1_native_emit_alu32_imm32(b, 4, 2, 0xE0)
    stage1_native_emit_alu32_imm32(b, 7, 2, 0xC0)
    stage1_native_emit_jcc_to(b, 0x5, try3)
    // require cur + 1 < end
    stage1_native_emit_mov_rr(b, 2, 6)
    stage1_native_emit_alu64_imm8(b, 0, 2, 1)
    stage1_native_emit_alu_rr(b, 0x39, 2, 7)
    stage1_native_emit_jcc_to(b, 0x3, done)
    // ecx = byte[cur + 1]; require continuation byte
    stage1_native_emit_movzx_byte_base_disp(b, 1, 6, 1)
    stage1_native_emit_mov_rr(b, 2, 1)
    stage1_native_emit_alu32_imm32(b, 4, 2, 0xC0)
    stage1_native_emit_alu32_imm32(b, 7, 2, 0x80)
    stage1_native_emit_jcc_to(b, 0x5, done)
    // cp = ((b0 & 0x1F) << 6) | (b1 & 0x3F)
    stage1_native_emit_alu32_imm32(b, 4, 0, 0x1F)
    stage1_native_emit_shl32_imm8(b, 0, 6)
    stage1_native_emit_alu32_imm32(b, 4, 1, 0x3F)
    stage1_native_emit_alu_rr(b, 0x09, 0, 1)
    stage1_native_emit_jmp_to(b, done)
    // 3-byte sequence: (b0 & 0xF0) == 0xE0
    stage1_native_define_internal_label(b, try3)
    stage1_native_emit_mov_rr(b, 2, 0)
    stage1_native_emit_alu32_imm32(b, 4, 2, 0xF0)
    stage1_native_emit_alu32_imm32(b, 7, 2, 0xE0)
    stage1_native_emit_jcc_to(b, 0x5, try4)
    // require cur + 2 < end
    stage1_native_emit_mov_rr(b, 2, 6)
    stage1_native_emit_alu64_imm8(b, 0, 2, 2)
    stage1_native_emit_alu_rr(b, 0x39, 2, 7)
    stage1_native_emit_jcc_to(b, 0x3, done)
    // ecx = byte[cur + 1]; require continuation byte
    stage1_native_emit_movzx_byte_base_disp(b, 1, 6, 1)
    stage1_native_emit_mov_rr(b, 2, 1)
    stage1_native_emit_alu32_imm32(b, 4, 2, 0xC0)
    stage1_native_emit_alu32_imm32(b, 7, 2, 0x80)
    stage1_native_emit_jcc_to(b, 0x5, done)
    // edx = byte[cur + 2]; continuation check using edi (end is no longer needed)
    stage1_native_emit_movzx_byte_base_disp(b, 2, 6, 2)
    stage1_native_emit_mov_rr(b, 7, 2)
    stage1_native_emit_alu32_imm32(b, 4, 7, 0xC0)
    stage1_native_emit_alu32_imm32(b, 7, 7, 0x80)
    stage1_native_emit_jcc_to(b, 0x5, done)
    // cp = ((b0 & 0x0F) << 12) | ((b1 & 0x3F) << 6) | (b2 & 0x3F)
    stage1_native_emit_alu32_imm32(b, 4, 0, 0x0F)
    stage1_native_emit_shl32_imm8(b, 0, 12)
    stage1_native_emit_alu32_imm32(b, 4, 1, 0x3F)
    stage1_native_emit_shl32_imm8(b, 1, 6)
    stage1_native_emit_alu_rr(b, 0x09, 0, 1)
    stage1_native_emit_alu32_imm32(b, 4, 2, 0x3F)
    stage1_native_emit_alu_rr(b, 0x09, 0, 2)
    stage1_native_emit_jmp_to(b, done)
    // 4-byte sequence: (b0 & 0xF8) == 0xF0
    stage1_native_define_internal_label(b, try4)
    stage1_native_emit_mov_rr(b, 2, 0)
    stage1_native_emit_alu32_imm32(b, 4, 2, 0xF8)
    stage1_native_emit_alu32_imm32(b, 7, 2, 0xF0)
    stage1_native_emit_jcc_to(b, 0x5, done)
    // require cur + 3 < end
    stage1_native_emit_mov_rr(b, 2, 6)
    stage1_native_emit_alu64_imm8(b, 0, 2, 3)
    stage1_native_emit_alu_rr(b, 0x39, 2, 7)
    stage1_native_emit_jcc_to(b, 0x3, done)
    // ecx = byte[cur + 1]; require continuation byte
    stage1_native_emit_movzx_byte_base_disp(b, 1, 6, 1)
    stage1_native_emit_mov_rr(b, 2, 1)
    stage1_native_emit_alu32_imm32(b, 4, 2, 0xC0)
    stage1_native_emit_alu32_imm32(b, 7, 2, 0x80)
    stage1_native_emit_jcc_to(b, 0x5, done)
    // edx = byte[cur + 2]; continuation check using edi
    stage1_native_emit_movzx_byte_base_disp(b, 2, 6, 2)
    stage1_native_emit_mov_rr(b, 7, 2)
    stage1_native_emit_alu32_imm32(b, 4, 7, 0xC0)
    stage1_native_emit_alu32_imm32(b, 7, 7, 0x80)
    stage1_native_emit_jcc_to(b, 0x5, done)
    // edi = byte[cur + 3]; continuation check using esi (cur no longer needed)
    stage1_native_emit_movzx_byte_base_disp(b, 7, 6, 3)
    stage1_native_emit_mov_rr(b, 6, 7)
    stage1_native_emit_alu32_imm32(b, 4, 6, 0xC0)
    stage1_native_emit_alu32_imm32(b, 7, 6, 0x80)
    stage1_native_emit_jcc_to(b, 0x5, done)
    // cp = ((b0 & 0x07) << 18) | ((b1 & 0x3F) << 12) | ((b2 & 0x3F) << 6) | (b3 & 0x3F)
    stage1_native_emit_alu32_imm32(b, 4, 0, 0x07)
    stage1_native_emit_shl32_imm8(b, 0, 18)
    stage1_native_emit_alu32_imm32(b, 4, 1, 0x3F)
    stage1_native_emit_shl32_imm8(b, 1, 12)
    stage1_native_emit_alu_rr(b, 0x09, 0, 1)
    stage1_native_emit_alu32_imm32(b, 4, 2, 0x3F)
    stage1_native_emit_shl32_imm8(b, 2, 6)
    stage1_native_emit_alu_rr(b, 0x09, 0, 2)
    stage1_native_emit_alu32_imm32(b, 4, 7, 0x3F)
    stage1_native_emit_alu_rr(b, 0x09, 0, 7)
    stage1_native_emit_jmp_to(b, done)
    // trap: ud2 ; xor eax, eax
    stage1_native_define_internal_label(b, trap)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x0B)
    stage1_native_emit_u8(b, 0x31)
    stage1_native_emit_u8(b, 0xC0)
    stage1_native_define_internal_label(b, done)
}

// Maps a string comparison operator to the unsigned x86 condition code used
// both for differing bytes (memcmp order) and for differing lengths.
function stage1_native_string_cmp_cc(op: string) -> integer {
    if op == "==" then { return 0x4 }
    if op == "!=" then { return 0x5 }
    if op == "<" then { return 0x2 }
    if op == "<=" then { return 0x6 }
    if op == ">" then { return 0x7 }
    if op == ">=" then { return 0x3 }
    return -1
}

// rax = left NativeString* and rcx = right NativeString* -> rax = canonical
// 0/1 result of `op`, matching the C runtime x_equal_val / x_compare_vals:
//   - equality: lengths equal and all bytes equal (memcmp == 0)
//   - ordering: memcmp over min(len) by unsigned byte, then length order
// UTF-8 bytewise order equals code point order for valid UTF-8; malformed
// sequences follow the same raw-byte comparison as memcmp.  Scratch registers:
// rax, rcx, rdx, rsi, rdi, r8, r9, r10 (all caller-saved on both targets).
function stage1_native_emit_string_compare_op(mutable b: Stage1NativeBuilder, op: string) {
    let cc = stage1_native_string_cmp_cc(op)
    if cc < 0 then {
        stage1_native_fail("unsupported string comparison operator `" + op + "` in function `" + b.nb_func + "`")
    }
    let scan_loop = stage1_native_new_internal_label(b)
    let min_done = stage1_native_new_internal_label(b)
    let diff = stage1_native_new_internal_label(b)
    let len_cmp = stage1_native_new_internal_label(b)
    let finish = stage1_native_new_internal_label(b)
    let done = stage1_native_new_internal_label(b)
    // rdx = left len, rsi = right len
    stage1_native_emit_mov_r64_deref(b, 2, 0)
    stage1_native_emit_mov_r64_deref(b, 6, 1)
    // rax = left data, rcx = right data
    stage1_native_emit_alu64_imm8(b, 0, 0, 8)
    stage1_native_emit_alu64_imm8(b, 0, 1, 8)
    // r8 = min(rdx, rsi)
    stage1_native_emit_mov_rr(b, 8, 2)
    stage1_native_emit_alu_rr(b, 0x39, 6, 8) // cmp rsi, r8
    stage1_native_emit_jcc_to(b, 0x3, min_done) // rsi >= r8 -> min stays r8
    stage1_native_emit_mov_rr(b, 8, 6)
    stage1_native_define_internal_label(b, min_done)
    // rdi = byte index 0
    stage1_native_emit_alu_rr(b, 0x31, 7, 7)
    stage1_native_define_internal_label(b, scan_loop)
    // if i >= min -> compare lengths
    stage1_native_emit_alu_rr(b, 0x39, 7, 8) // cmp rdi, r8
    stage1_native_emit_jcc_to(b, 0x3, len_cmp)
    // r9 = left[i], r10 = right[i] (zero-extended unsigned bytes)
    stage1_native_emit_movzx_byte_base_index(b, 9, 0, 7)
    stage1_native_emit_movzx_byte_base_index(b, 10, 1, 7)
    stage1_native_emit_alu_rr(b, 0x39, 9, 10) // cmp r9, r10
    stage1_native_emit_jcc_to(b, 0x5, diff)
    stage1_native_emit_alu64_imm8(b, 0, 7, 1)
    stage1_native_emit_jmp_to(b, scan_loop)
    stage1_native_define_internal_label(b, diff)
    stage1_native_emit_jmp_to(b, finish) // flags from byte cmp preserved
    stage1_native_define_internal_label(b, len_cmp)
    stage1_native_emit_alu_rr(b, 0x39, 2, 6) // cmp rdx, rsi
    stage1_native_define_internal_label(b, finish)
    stage1_native_emit_setcc_rax(b, cc)
    stage1_native_emit_jmp_to(b, done)
    stage1_native_define_internal_label(b, done)
}

// rax = NativeString* -> rax = UTF-8 code point count, matching the C runtime
// x_builtin_length / x_utf8_len: count bytes whose top two bits are not 10
// (continuation bytes 0x80..0xBF are skipped; ASCII has no such bytes, so the
// count equals the byte length).  Scratch registers: rax, rcx, rdx, rsi, rdi.
function stage1_native_emit_string_length(mutable b: Stage1NativeBuilder) {
    let scan_loop = stage1_native_new_internal_label(b)
    let skip = stage1_native_new_internal_label(b)
    let done = stage1_native_new_internal_label(b)
    // rdx = len; rax = data; rsi = cursor; rdi = end = data + len
    stage1_native_emit_mov_r64_deref(b, 2, 0)
    stage1_native_emit_alu64_imm8(b, 0, 0, 8)
    stage1_native_emit_mov_rr(b, 6, 0)
    stage1_native_emit_mov_rr(b, 7, 6)
    stage1_native_emit_alu_rr(b, 0x01, 7, 2)
    // rax = 0 (count)
    stage1_native_emit_alu_rr(b, 0x31, 0, 0)
    stage1_native_define_internal_label(b, scan_loop)
    stage1_native_emit_alu_rr(b, 0x39, 6, 7) // cmp rsi, rdi
    stage1_native_emit_jcc_to(b, 0x3, done)
    stage1_native_emit_movzx_byte_base_disp(b, 1, 6, 0) // ecx = byte [rsi]
    stage1_native_emit_alu32_imm32(b, 4, 1, 0xC0) // and ecx, 0xC0
    stage1_native_emit_alu32_imm32(b, 7, 1, 0x80) // cmp ecx, 0x80
    stage1_native_emit_jcc_to(b, 0x4, skip)
    stage1_native_emit_alu64_imm8(b, 0, 0, 1)
    stage1_native_define_internal_label(b, skip)
    stage1_native_emit_alu64_imm8(b, 0, 6, 1)
    stage1_native_emit_jmp_to(b, scan_loop)
    stage1_native_define_internal_label(b, done)
}

// ---------------------------------------------------------------- instruction lowering

// Calls the GC-aware refs allocator helper (__x_native_gc_alloc_refs) with
// `size / 8` 64-bit words; the returned 16-byte-aligned record payload pointer
// is left in rax.  The object is allocated as KIND_REFS so the collector
// traces every field word as a candidate pointer.
function stage1_native_emit_record_alloc(mutable b: Stage1NativeBuilder, size: integer) {
    let arg0 = stage1_native_param_reg(b.nb_target, 0)
    let mutable count = size / 8
    if count < 1 then { count = 1 }
    stage1_native_emit_mov_r_imm64(b, arg0, count)
    let offset = stage1_native_emit_call_placeholder(b)
    b.nb_calls.push(Stage1NativeCallSite(
        nc_offset: offset,
        nc_next: offset + 4,
        nc_target: STAGE1_NATIVE_GC_ALLOC_REFS_HELPER,
        nc_resolved: Option.none))
}

// Emits a rel32 call placeholder recorded as a call to the named function.
function stage1_native_emit_call_named(mutable b: Stage1NativeBuilder, name: string) {
    let offset = stage1_native_emit_call_placeholder(b)
    b.nb_calls.push(Stage1NativeCallSite(
        nc_offset: offset,
        nc_next: offset + 4,
        nc_target: name,
        nc_resolved: Option.none))
}

// Emits a rel32 jmp placeholder recorded with the same call-site shape as a
// call to the named function (linker-style rel32 patch: target - (field+4)).
function stage1_native_emit_jmp_named(mutable b: Stage1NativeBuilder, name: string) {
    let offset = stage1_native_emit_jmp_placeholder(b)
    b.nb_calls.push(Stage1NativeCallSite(
        nc_offset: offset,
        nc_next: offset + 4,
        nc_target: name,
        nc_resolved: Option.none))
}

// True when a slot holds a float either by static kind or by dynamic slot-type
// tracking (the latter covers hand-built/init XIR without static kinds).
function stage1_native_builder_slot_float_like(b: Stage1NativeBuilder, slot: integer) -> boolean {
    if stage1_native_kind_is_float(stage1_native_kind_at(b.nb_kinds, slot)) then {
        return true
    }
    return stage1_native_slot_type_at(b, slot) == STAGE1_NATIVE_SLOT_TYPE_FLOAT
}

function stage1_native_emit_value_to_string_call(mutable b: Stage1NativeBuilder, slot: integer) {
    if b.nb_string_slots[slot] then {
        stage1_native_emit_load_slot(b, slot, 0)
        return
    }
    let kind = stage1_native_kind_at(b.nb_kinds, slot)
    let arg0 = stage1_native_param_reg(b.nb_target, 0)
    if stage1_native_kind_is_float(kind) or stage1_native_slot_type_at(b, slot) == STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
        stage1_native_emit_load_slot(b, slot, arg0)
        let arg1 = stage1_native_param_reg(b.nb_target, 1)
        stage1_native_emit_mov_r_imm64(b, arg1, -1)
        stage1_native_emit_call_named(b, STAGE1_NATIVE_FLOAT_TO_STRING_HELPER)
        return
    }
    if stage1_native_kind_is_char(kind) then {
        stage1_native_emit_load_slot(b, slot, arg0)
        stage1_native_emit_call_named(b, STAGE1_NATIVE_CHAR_TO_STRING_HELPER)
        return
    }
    let mutable is_bool = false
    when kind is {
        Stage1XirScalarKind.sk_bool => { is_bool = true }
        _ => { }
    }
    if is_bool then {
        stage1_native_emit_load_slot(b, slot, arg0)
        stage1_native_emit_call_named(b, STAGE1_NATIVE_BOOL_TO_STRING_HELPER)
        return
    }
    stage1_native_emit_load_slot(b, slot, arg0)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_I64_TO_STRING_HELPER)
}

function stage1_native_emit_linux_write_ptr_rax(mutable b: Stage1NativeBuilder, add_newline: boolean) {
    stage1_native_emit_mov_rr(b, 6, 0)
    stage1_native_emit_mov_r64_deref(b, 2, 6)
    stage1_native_emit_add_imm64(b, 6, 8)
    stage1_native_emit_mov_r32_imm32(b, 7, 1)
    stage1_native_emit_mov_r32_imm32(b, 0, 1)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x05)
    if add_newline then {
        stage1_native_emit_sub_rsp(b, 16)
        stage1_native_emit_u8(b, 0xC6)
        stage1_native_emit_u8(b, 0x04)
        stage1_native_emit_u8(b, 0x24)
        stage1_native_emit_u8(b, 0x0A)
        stage1_native_emit_mov_rr(b, 6, 4)
        stage1_native_emit_mov_r32_imm32(b, 2, 1)
        stage1_native_emit_mov_r32_imm32(b, 7, 1)
        stage1_native_emit_mov_r32_imm32(b, 0, 1)
        stage1_native_emit_u8(b, 0x0F)
        stage1_native_emit_u8(b, 0x05)
        stage1_native_emit_add_rsp(b, 16)
    }
}

function stage1_native_typecode_of(ty: Stage1XirTypetest) -> integer {
    when ty is {
        Stage1XirTypetest.tt_integer => { return 1 }
        Stage1XirTypetest.tt_float => { return 2 }
        Stage1XirTypetest.tt_boolean => { return 3 }
        Stage1XirTypetest.tt_character => { return 4 }
        Stage1XirTypetest.tt_string => { return 5 }
        Stage1XirTypetest.tt_unit => { return 6 }
        Stage1XirTypetest.tt_none => { return 7 }
        Stage1XirTypetest.tt_list => { return 8 }
        Stage1XirTypetest.tt_map => { return 9 }
        Stage1XirTypetest.tt_record(_) => { return 10 }
        Stage1XirTypetest.tt_choice(_) => { return 11 }
        Stage1XirTypetest.tt_tuple => { return 12 }
        Stage1XirTypetest.tt_any => { return 13 }
    }
    return 0
}

function stage1_native_emit_set_throw_state(mutable b: Stage1NativeBuilder, src: integer) {
    let base = b.nb_heap_state_address
    stage1_native_emit_load_slot(b, src, 0)
    stage1_native_emit_mov_r_imm64(b, 1, base + STAGE1_NATIVE_THROW_VALUE_OFFSET)
    stage1_native_emit_store_r64_deref(b, 1, 0)
    if not b.nb_thrown_slots[src] then {
        let mutable tag = 1
        if b.nb_string_slots[src] then {
            tag = 5
        } else {
            let kind = stage1_native_kind_at(b.nb_kinds, src)
            when kind is {
                Stage1XirScalarKind.sk_float => { tag = 2 }
                Stage1XirScalarKind.sk_bool => { tag = 3 }
                Stage1XirScalarKind.sk_char => { tag = 4 }
                Stage1XirScalarKind.sk_int => { tag = 1 }
                _ => { tag = 1 }
            }
        }
        stage1_native_emit_mov_r32_imm32(b, 0, tag)
        stage1_native_emit_mov_r_imm64(b, 1, base + STAGE1_NATIVE_THROW_TAG_OFFSET)
        stage1_native_emit_store_r64_deref(b, 1, 0)
    }
    stage1_native_emit_mov_r32_imm32(b, 0, 1)
    stage1_native_emit_mov_r_imm64(b, 1, base + STAGE1_NATIVE_THROW_FLAG_OFFSET)
    stage1_native_emit_store_r64_deref(b, 1, 0)
}

function stage1_native_lower_instr(mutable b: Stage1NativeBuilder, instr: Stage1XirInstr) {
    when instr is {
        Stage1XirInstr.i_label(label: label) => {
            if stage1_native_is_internal_label(label) then {
                stage1_native_fail("label L" + string(label) + " is in the reserved native internal label range")
            }
            if stage1_native_has_label(b.nb_labels, label) then {
                stage1_native_fail("duplicate label L" + string(label) + " in function `" + b.nb_func + "`")
            }
            b.nb_labels.push(Stage1NativeLabel(nl_label: label, nl_offset: bytes.length(b.nb_out)))
        }
        Stage1XirInstr.i_nop => { }
        Stage1XirInstr.i_const_int(payload: p) => {
            let dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
            if stage1_native_kind_is_float(dst_kind) then {
                stage1_native_fail("i_const_int destination slot t" + string(p.dst) + " has float kind; use i_const_float_bits in function `" + b.nb_func + "`")
            }
            stage1_native_emit_const_imm(b, 0, p.value)
            stage1_native_emit_store_slot(b, p.dst, 0)
            stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_NONFLOAT)
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            let dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
            if stage1_native_kind_is_known_nonfloat(dst_kind) or stage1_native_slot_is_string(b.nb_string_slots, p.dst) then {
                stage1_native_fail("i_const_float_bits destination slot t" + string(p.dst) + " has kind " + stage1_native_slot_kind_text(b, p.dst) + "; expected float in function `" + b.nb_func + "`")
            }
            stage1_native_emit_mov_r_imm64(b, 0, p.bits)
            stage1_native_emit_store_slot(b, p.dst, 0)
            stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_FLOAT)
            stage1_native_slot_set_string(b.nb_string_slots, p.dst, false)
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            let dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
            if stage1_native_kind_is_float(dst_kind) then {
                stage1_native_fail("i_const_bool destination slot t" + string(p.dst) + " has float kind in function `" + b.nb_func + "`")
            }
            stage1_native_emit_const_imm(b, 0, stage1_native_bool_int(p.value))
            stage1_native_emit_store_slot(b, p.dst, 0)
            stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_NONFLOAT)
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            let dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
            if stage1_native_kind_is_float(dst_kind) then {
                stage1_native_fail("i_const_char destination slot t" + string(p.dst) + " has float kind in function `" + b.nb_func + "`")
            }
            stage1_native_emit_const_imm(b, 0, p.value)
            stage1_native_emit_store_slot(b, p.dst, 0)
            stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_NONFLOAT)
        }
        Stage1XirInstr.i_move(payload: p) => {
            if b.nb_release and p.dst == p.src then { return }
            let src_str = stage1_native_slot_is_string(b.nb_string_slots, p.src)
            let dst_str = stage1_native_slot_is_string(b.nb_string_slots, p.dst)
            let src_kind = stage1_native_kind_at(b.nb_kinds, p.src)
            let dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
            let src_type = stage1_native_slot_type_at(b, p.src)
            let dst_type = stage1_native_slot_type_at(b, p.dst)
            if src_str and not dst_str and stage1_native_kind_is_known_nonfloat(dst_kind) then {
                stage1_native_fail("i_move between slot t" + string(p.dst) + " (kind " + stage1_native_kind_label(dst_kind) + ") and string slot t" + string(p.src) + " mixes string and numeric kinds in function `" + b.nb_func + "`")
            }
            if dst_str and not src_str then {
                stage1_native_fail("i_move between slot t" + string(p.dst) + " (string) and non-string slot t" + string(p.src) + " mixes string and numeric kinds in function `" + b.nb_func + "`")
            }
            if src_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT and dst_type == STAGE1_NATIVE_SLOT_TYPE_NONFLOAT then {
                stage1_native_fail("i_move between slot t" + string(p.dst) + " (kind " + stage1_native_slot_kind_text(b, p.dst) + ") and slot t" + string(p.src) + " (kind " + stage1_native_slot_kind_text(b, p.src) + ") mixes float and non-float kinds in function `" + b.nb_func + "`")
            }
            if src_type == STAGE1_NATIVE_SLOT_TYPE_NONFLOAT and dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
                stage1_native_fail("i_move between slot t" + string(p.dst) + " (kind " + stage1_native_slot_kind_text(b, p.dst) + ") and slot t" + string(p.src) + " (kind " + stage1_native_slot_kind_text(b, p.src) + ") mixes float and non-float kinds in function `" + b.nb_func + "`")
            }
            if src_str and dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
                stage1_native_fail("i_move between slot t" + string(p.dst) + " (float) and string slot t" + string(p.src) + " mixes string and float kinds in function `" + b.nb_func + "`")
            }
            if dst_str and src_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
                stage1_native_fail("i_move between slot t" + string(p.dst) + " (string) and float slot t" + string(p.src) + " mixes string and float kinds in function `" + b.nb_func + "`")
            }
            stage1_native_emit_load_slot(b, p.src, 0)
            stage1_native_emit_store_slot(b, p.dst, 0)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = src_str
                let mutable src_list = false
                if p.src >= 0 and p.src < b.nb_nslots then { src_list = b.nb_list_string_slots[p.src] }
                b.nb_list_string_slots[p.dst] = src_list
                let mutable src_thrown = false
                if p.src >= 0 and p.src < b.nb_nslots then { src_thrown = b.nb_thrown_slots[p.src] }
                b.nb_thrown_slots[p.dst] = src_thrown
                let mutable merged = dst_type
                if src_type != STAGE1_NATIVE_SLOT_TYPE_UNKNOWN then {
                    merged = src_type
                }
                if src_str then {
                    merged = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
                }
                b.nb_slot_types[p.dst] = merged
            }
        }
        Stage1XirInstr.i_unary(payload: p) => {
            let op = p.op
            if op != "+" and op != "-" and op != "~" and op != "not" then {
                stage1_native_fail("unsupported unary operator `" + op + "` in function `" + b.nb_func + "`")
            }
            if stage1_native_slot_is_string(b.nb_string_slots, p.src) then {
                stage1_native_fail("operator `" + op + "` does not support string operand t" + string(p.src) + " in function `" + b.nb_func + "`")
            }
            if stage1_native_slot_is_string(b.nb_string_slots, p.dst) then {
                stage1_native_fail("operator `" + op + "` cannot store its result in string slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
            }
            let src_kind = stage1_native_kind_at(b.nb_kinds, p.src)
            let dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
            let src_char = stage1_native_kind_is_char(src_kind)
            let dst_char = stage1_native_kind_is_char(dst_kind)
            let src_known = stage1_native_kind_is_known_value(src_kind)
            let dst_known = stage1_native_kind_is_known_value(dst_kind)
            let src_type = stage1_native_slot_type_at(b, p.src)
            let dst_type = stage1_native_slot_type_at(b, p.dst)
            if src_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
                if op == "~" or op == "not" then {
                    stage1_native_fail("unary operator `" + op + "` does not support float operand t" + string(p.src) + " in function `" + b.nb_func + "`")
                }
                if dst_type == STAGE1_NATIVE_SLOT_TYPE_NONFLOAT then {
                    stage1_native_fail("unary operator `" + op + "` mixes float and non-float slot kinds in function `" + b.nb_func + "`")
                }
                stage1_native_emit_load_slot(b, p.src, 0)
                if op == "-" then {
                    stage1_native_emit_float_neg_op(b)
                }
                stage1_native_emit_store_slot(b, p.dst, 0)
                stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_FLOAT)
                return
            }
            if dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
                if op == "~" or op == "not" then {
                    stage1_native_fail("unary operator `" + op + "` cannot store its result in float slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
                }
                stage1_native_fail("unary operator `" + op + "` mixes float and non-float slot kinds in function `" + b.nb_func + "`")
            }
            if op != "+" then {
                if src_char then {
                    stage1_native_fail("unary operator `" + op + "` does not support char operand t" + string(p.src) + " in function `" + b.nb_func + "`")
                }
                if dst_char then {
                    stage1_native_fail("unary operator `" + op + "` cannot store its result in char slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
                }
            } else {
                if src_char != dst_char and src_known and dst_known then {
                    stage1_native_fail("unary operator `+` between slot t" + string(p.dst) + " (kind " + stage1_native_kind_label(dst_kind) + ") and slot t" + string(p.src) + " (kind " + stage1_native_kind_label(src_kind) + ") mixes char and non-char kinds in function `" + b.nb_func + "`")
                }
            }
            stage1_native_emit_load_slot(b, p.src, 0)
            stage1_native_emit_unary_op(b, op)
            stage1_native_emit_store_slot(b, p.dst, 0)
            stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_NONFLOAT)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = false
                b.nb_list_string_slots[p.dst] = false
                b.nb_thrown_slots[p.dst] = false
            }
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
                stage1_native_fail("unsupported binary operator `" + op + "` in function `" + b.nb_func + "`")
            }
            let left_str = stage1_native_slot_is_string(b.nb_string_slots, p.left)
            let right_str = stage1_native_slot_is_string(b.nb_string_slots, p.right)
            let dst_str = stage1_native_slot_is_string(b.nb_string_slots, p.dst)
            if is_cmp then {
                if dst_str then {
                    stage1_native_fail("operator `" + op + "` cannot store its result in string slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
                }
                if left_str and right_str then {
                    let dst_type = stage1_native_slot_type_at(b, p.dst)
                    let dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
                    if dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_float(dst_kind) then {
                        stage1_native_fail("binary operator `" + op + "` cannot store its result in float slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
                    }
                    stage1_native_emit_load_slot(b, p.left, 0)
                    stage1_native_emit_load_slot(b, p.right, 1)
                    stage1_native_emit_string_compare_op(b, op)
                    stage1_native_emit_store_slot(b, p.dst, 0)
                    stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_NONFLOAT)
                    return
                }
                if left_str or right_str then {
                    if left_str then {
                        stage1_native_fail("binary operator `" + op + "` cannot compare string slot t" + string(p.left) + " with non-string slot t" + string(p.right) + " (kind " + stage1_native_slot_kind_text(b, p.right) + ") in function `" + b.nb_func + "`")
                    }
                    stage1_native_fail("binary operator `" + op + "` cannot compare non-string slot t" + string(p.left) + " (kind " + stage1_native_slot_kind_text(b, p.left) + ") with string slot t" + string(p.right) + " in function `" + b.nb_func + "`")
                }
            } else if op == "+" and (left_str or right_str) then {
                let concat_dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
                let concat_dst_type = stage1_native_slot_type_at(b, p.dst)
                let left_k0 = stage1_native_kind_at(b.nb_kinds, p.left)
                let right_k0 = stage1_native_kind_at(b.nb_kinds, p.right)
                if concat_dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_float(concat_dst_kind) then {
                    stage1_native_fail("operator `+` cannot store its result in float slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
                }
                if stage1_native_kind_is_known_nonfloat(concat_dst_kind) then {
                    stage1_native_fail("operator `+` cannot store its result in non-string slot t" + string(p.dst) + " (kind " + stage1_native_kind_label(concat_dst_kind) + ") in function `" + b.nb_func + "`")
                }
                if stage1_native_kind_is_float(left_k0) or stage1_native_kind_is_float(right_k0) then {
                    stage1_native_fail("operator `+` cannot concatenate string and float operands in function `" + b.nb_func + "`")
                }
                let arg0 = stage1_native_param_reg(b.nb_target, 0)
                let arg1 = stage1_native_param_reg(b.nb_target, 1)
                stage1_native_emit_load_slot(b, p.left, arg0)
                stage1_native_emit_load_slot(b, p.right, arg1)
                let offset = stage1_native_emit_call_placeholder(b)
                b.nb_calls.push(Stage1NativeCallSite(
                    nc_offset: offset,
                    nc_next: offset + 4,
                    nc_target: STAGE1_NATIVE_CONCAT_HELPER,
                    nc_resolved: Option.none))
                stage1_native_emit_store_slot(b, p.dst, 0)
                if p.dst >= 0 and p.dst < b.nb_nslots then {
                    b.nb_string_slots[p.dst] = true
                    b.nb_list_string_slots[p.dst] = false
                    b.nb_thrown_slots[p.dst] = false
                    b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
                }
                return
            } else {
                if op == "+" and left_str then {
                    stage1_native_fail("operator `+` cannot concatenate string slot t" + string(p.left) + " with non-string slot t" + string(p.right) + " (kind " + stage1_native_slot_kind_text(b, p.right) + ") in function `" + b.nb_func + "`")
                }
                if op == "+" and right_str then {
                    stage1_native_fail("operator `+` cannot concatenate non-string slot t" + string(p.left) + " (kind " + stage1_native_slot_kind_text(b, p.left) + ") with string slot t" + string(p.right) + " in function `" + b.nb_func + "`")
                }
                if left_str then {
                    stage1_native_fail("operator `" + op + "` does not support string operand t" + string(p.left) + " in function `" + b.nb_func + "`")
                }
                if right_str then {
                    stage1_native_fail("operator `" + op + "` does not support string operand t" + string(p.right) + " in function `" + b.nb_func + "`")
                }
                if dst_str then {
                    stage1_native_fail("operator `" + op + "` cannot store its result in string slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
                }
            }
            let left_kind = stage1_native_kind_at(b.nb_kinds, p.left)
            let right_kind = stage1_native_kind_at(b.nb_kinds, p.right)
            let dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
            let left_char = stage1_native_kind_is_char(left_kind)
            let right_char = stage1_native_kind_is_char(right_kind)
            let dst_char = stage1_native_kind_is_char(dst_kind)
            let left_known = stage1_native_kind_is_known_value(left_kind)
            let right_known = stage1_native_kind_is_known_value(right_kind)
            let left_type = stage1_native_slot_type_at(b, p.left)
            let right_type = stage1_native_slot_type_at(b, p.right)
            let dst_type = stage1_native_slot_type_at(b, p.dst)
            let any_float = left_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or right_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT
            if any_float then {
                if is_cmp then {
                    if left_type != STAGE1_NATIVE_SLOT_TYPE_FLOAT or right_type != STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
                        stage1_native_fail("binary operator `" + op + "` mixes float and non-float operands in function `" + b.nb_func + "`")
                    }
                    if dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
                        stage1_native_fail("binary operator `" + op + "` cannot store its result in float slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
                    }
                    stage1_native_emit_load_slot(b, p.left, 0)
                    stage1_native_emit_load_slot(b, p.right, 1)
                    stage1_native_emit_float_compare_op(b, op)
                    stage1_native_emit_store_slot(b, p.dst, 0)
                    stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_NONFLOAT)
                    if p.dst >= 0 and p.dst < b.nb_nslots then {
                        b.nb_string_slots[p.dst] = false
                        b.nb_list_string_slots[p.dst] = false
                        b.nb_thrown_slots[p.dst] = false
                    }
                    return
                }
                if is_arith then {
                    if left_type != STAGE1_NATIVE_SLOT_TYPE_FLOAT or right_type != STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
                        stage1_native_fail("binary operator `" + op + "` requires float operands and destination in function `" + b.nb_func + "`")
                    }
                    if dst_type == STAGE1_NATIVE_SLOT_TYPE_NONFLOAT then {
                        stage1_native_fail("binary operator `" + op + "` requires float operands and destination in function `" + b.nb_func + "`")
                    }
                    stage1_native_emit_load_slot(b, p.left, 0)
                    stage1_native_emit_load_slot(b, p.right, 1)
                    stage1_native_emit_float_arith_op(b, op)
                    stage1_native_emit_store_slot(b, p.dst, 0)
                    stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_FLOAT)
                    if p.dst >= 0 and p.dst < b.nb_nslots then {
                        b.nb_string_slots[p.dst] = false
                        b.nb_list_string_slots[p.dst] = false
                        b.nb_thrown_slots[p.dst] = false
                    }
                    return
                }
                if left_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
                    stage1_native_fail("operator `" + op + "` does not support float operand t" + string(p.left) + " in function `" + b.nb_func + "`")
                }
                if right_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
                    stage1_native_fail("operator `" + op + "` does not support float operand t" + string(p.right) + " in function `" + b.nb_func + "`")
                }
                stage1_native_fail("operator `" + op + "` cannot store its result in float slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
            }
            if is_cmp then {
                if left_char != right_char and left_known and right_known then {
                    stage1_native_fail("binary operator `" + op + "` cannot compare char and non-char operands in function `" + b.nb_func + "`")
                }
            } else {
                if left_char then {
                    stage1_native_fail("binary operator `" + op + "` does not support char operand t" + string(p.left) + " in function `" + b.nb_func + "`")
                }
                if right_char then {
                    stage1_native_fail("binary operator `" + op + "` does not support char operand t" + string(p.right) + " in function `" + b.nb_func + "`")
                }
                if dst_char then {
                    stage1_native_fail("binary operator `" + op + "` cannot store its result in char slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
                }
            }
            stage1_native_emit_load_slot(b, p.left, 0)
            stage1_native_emit_load_slot(b, p.right, 1)
            stage1_native_emit_binary_op(b, op)
            stage1_native_emit_store_slot(b, p.dst, 0)
            stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_NONFLOAT)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = false
                b.nb_list_string_slots[p.dst] = false
                b.nb_thrown_slots[p.dst] = false
            }
        }
        Stage1XirInstr.i_is_type(payload: p) => {
        if p.dst < 0 or p.dst >= b.nb_nslots then {
            stage1_native_fail("i_is_type dst slot out of range in function `" + b.nb_func + "`")
        }
        let dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
        if stage1_native_kind_is_float(dst_kind) or stage1_native_slot_type_at(b, p.dst) == STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
            stage1_native_fail("i_is_type destination slot has float kind in function `" + b.nb_func + "`")
        }
        let code = stage1_native_typecode_of(p.ty)
        if b.nb_thrown_slots[p.src] then {
            stage1_native_emit_mov_r_imm64(b, 1, b.nb_heap_state_address + STAGE1_NATIVE_THROW_TAG_OFFSET)
            stage1_native_emit_mov_r64_deref(b, 0, 1)
            if code == 13 then {
                stage1_native_emit_mov_r32_imm32(b, 0, 1)
            } else {
                stage1_native_emit_mov_r32_imm32(b, 1, code)
                stage1_native_emit_alu_rr(b, 0x39, 0, 1)
                stage1_native_emit_setcc_rax(b, 0x4)
            }
            stage1_native_emit_store_slot(b, p.dst, 0)
        } else {
            let mutable result = 0
            let src_kind = stage1_native_kind_at(b.nb_kinds, p.src)
            let src_str = stage1_native_slot_is_string(b.nb_string_slots, p.src)
            when p.ty is {
                Stage1XirTypetest.tt_any => { result = 1 }
                Stage1XirTypetest.tt_string => {
                    if src_str then { result = 1 }
                }
                Stage1XirTypetest.tt_integer => {
                    if not src_str then {
                        when src_kind is {
                            Stage1XirScalarKind.sk_int => { result = 1 }
                            _ => { }
                        }
                    }
                }
                Stage1XirTypetest.tt_float => {
                    if not src_str and (stage1_native_kind_is_float(src_kind) or stage1_native_slot_type_at(b, p.src) == STAGE1_NATIVE_SLOT_TYPE_FLOAT) then { result = 1 }
                }
                Stage1XirTypetest.tt_boolean => {
                    if not src_str then {
                        when src_kind is {
                            Stage1XirScalarKind.sk_bool => { result = 1 }
                            _ => { }
                        }
                    }
                }
                Stage1XirTypetest.tt_character => {
                    if not src_str and stage1_native_kind_is_char(src_kind) then { result = 1 }
                }
                _ => { }
            }
            stage1_native_emit_mov_r32_imm32(b, 0, result)
            stage1_native_emit_store_slot(b, p.dst, 0)
        }
        if p.dst >= 0 and p.dst < b.nb_nslots then {
            b.nb_string_slots[p.dst] = false
            b.nb_list_string_slots[p.dst] = false
            b.nb_thrown_slots[p.dst] = false
            b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
        }
    }
        Stage1XirInstr.i_as_type(payload: p) => {
            let src_kind = stage1_native_kind_at(b.nb_kinds, p.src)
            let dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
            let src_type = stage1_native_slot_type_at(b, p.src)
            let dst_type = stage1_native_slot_type_at(b, p.dst)
            let src_str = stage1_native_slot_is_string(b.nb_string_slots, p.src)
            let dst_str = stage1_native_slot_is_string(b.nb_string_slots, p.dst)
            when p.ty is {
                Stage1XirTypetest.tt_float => {
                    if dst_type == STAGE1_NATIVE_SLOT_TYPE_NONFLOAT or dst_str or stage1_native_kind_is_known_nonfloat(dst_kind) then {
                        stage1_native_fail("as_type to float requires float destination slot t" + string(p.dst) + " (kind " + stage1_native_slot_kind_text(b, p.dst) + ") in function `" + b.nb_func + "`")
                    }
                    if src_str then {
                        stage1_native_fail("as_type to float requires int or float source slot t" + string(p.src) + " (kind string) in function `" + b.nb_func + "`")
                    }
                    if src_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
                        stage1_native_emit_load_slot(b, p.src, 0)
                        stage1_native_emit_store_slot(b, p.dst, 0)
                        stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_FLOAT)
                        return
                    }
                    if src_type != STAGE1_NATIVE_SLOT_TYPE_FLOAT and stage1_native_kind_allows_integer(src_kind) then {
                        stage1_native_emit_load_slot(b, p.src, 0)
                        stage1_native_emit_int_to_float_op(b)
                        stage1_native_emit_store_slot(b, p.dst, 0)
                        stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_FLOAT)
                        return
                    }
                    stage1_native_fail("as_type to float requires int or float source slot t" + string(p.src) + " (kind " + stage1_native_slot_kind_text(b, p.src) + ") in function `" + b.nb_func + "`")
                }
                Stage1XirTypetest.tt_string => {
                    if dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_float(dst_kind) then {
                        stage1_native_fail("as_type to string requires a non-float destination slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
                    }
                    stage1_native_emit_value_to_string_call(b, p.src)
                    stage1_native_emit_store_slot(b, p.dst, 0)
                    if p.dst >= 0 and p.dst < b.nb_nslots then {
                        b.nb_string_slots[p.dst] = true
                        b.nb_list_string_slots[p.dst] = false
                        b.nb_thrown_slots[p.dst] = false
                        b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
                    }
                    return
                }
                Stage1XirTypetest.tt_integer => {
                    if dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or dst_str or stage1_native_kind_is_float(dst_kind) then {
                        stage1_native_fail("as_type to integer requires integer destination slot t" + string(p.dst) + " (kind " + stage1_native_slot_kind_text(b, p.dst) + ") in function `" + b.nb_func + "`")
                    }
                    if not stage1_native_kind_allows_integer(dst_kind) then {
                        stage1_native_fail("as_type to integer requires integer destination slot t" + string(p.dst) + " (kind " + stage1_native_slot_kind_text(b, p.dst) + ") in function `" + b.nb_func + "`")
                    }
                    if src_str then {
                        stage1_native_fail("as_type to integer requires int or float source slot t" + string(p.src) + " (kind string) in function `" + b.nb_func + "`")
                    }
                    if src_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
                        stage1_native_emit_load_slot(b, p.src, 0)
                        stage1_native_emit_float_to_int_op(b)
                        stage1_native_emit_store_slot(b, p.dst, 0)
                        stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_NONFLOAT)
                        return
                    }
                    if stage1_native_kind_allows_integer(src_kind) then {
                        stage1_native_emit_load_slot(b, p.src, 0)
                        stage1_native_emit_store_slot(b, p.dst, 0)
                        stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_NONFLOAT)
                        return
                    }
                    stage1_native_fail("as_type to integer requires int or float source slot t" + string(p.src) + " (kind " + stage1_native_slot_kind_text(b, p.src) + ") in function `" + b.nb_func + "`")
                }
                _ => {
                    stage1_native_fail("as_type target `" + stage1_xir.typetest_text(p.ty) + "` is not supported by stage1_native in function `" + b.nb_func + "`")
                }
            }
        }
        Stage1XirInstr.i_jump(label: label) => {
            let offset = stage1_native_emit_jmp_placeholder(b)
            b.nb_fixups.push(Stage1NativeFixup(nfx_offset: offset, nfx_label: label))
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            if stage1_native_slot_type_at(b, p.src) == STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_float(stage1_native_kind_at(b.nb_kinds, p.src)) then {
                stage1_native_fail("jump condition slot t" + string(p.src) + " has float kind in function `" + b.nb_func + "`")
            }
            stage1_native_emit_jump_if(b, p.src, 0x4, p.label)
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            if stage1_native_slot_type_at(b, p.src) == STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_float(stage1_native_kind_at(b.nb_kinds, p.src)) then {
                stage1_native_fail("jump condition slot t" + string(p.src) + " has float kind in function `" + b.nb_func + "`")
            }
            stage1_native_emit_jump_if(b, p.src, 0x5, p.label)
        }
        Stage1XirInstr.i_call(payload: p) => {
            let nargs = p.args.length()
            let mutable sig_opt: Option<Stage1NativeFuncSig> = Option.none
            when stage1_native_find_sig(b.nb_sigs, p.name) is {
                Option.some(value: s) => { sig_opt = Option.some(value: s) }
                Option.none => { }
            }
            when sig_opt is {
                Option.some(value: sig) => {
                    let mutable check_n = nargs
                    if check_n > sig.nfs_param_kinds.length() then {
                        check_n = sig.nfs_param_kinds.length()
                    }
                    let mutable ai2 = 0
                    while ai2 < check_n {
                        let arg_slot = p.args[ai2]
                        let arg_type = stage1_native_slot_type_at(b, arg_slot)
                        let arg_kind = stage1_native_kind_at(b.nb_kinds, arg_slot)
                        let arg_str = stage1_native_slot_is_string(b.nb_string_slots, arg_slot)
                        let pk = sig.nfs_param_kinds[ai2]
                        if stage1_native_kind_is_float(pk) then {
                            if arg_str then {
                                stage1_native_fail("call to `" + p.name + "` passes argument " + string(ai2) + " with string slot t" + string(arg_slot) + "; expected float in function `" + b.nb_func + "`")
                            }
                            if arg_type == STAGE1_NATIVE_SLOT_TYPE_NONFLOAT or stage1_native_kind_is_known_nonfloat(arg_kind) then {
                                stage1_native_fail("call to `" + p.name + "` passes argument " + string(ai2) + " with kind " + stage1_native_slot_kind_text(b, arg_slot) + "; expected float in function `" + b.nb_func + "`")
                            }
                        } else if stage1_native_kind_is_known_nonfloat(pk) then {
                            if arg_str then {
                                stage1_native_fail("call to `" + p.name + "` passes argument " + string(ai2) + " with string slot t" + string(arg_slot) + "; expected " + stage1_native_kind_label(pk) + " in function `" + b.nb_func + "`")
                            }
                            if arg_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_float(arg_kind) then {
                                stage1_native_fail("call to `" + p.name + "` passes argument " + string(ai2) + " with float slot t" + string(arg_slot) + "; expected " + stage1_native_kind_label(pk) + " in function `" + b.nb_func + "`")
                            }
                        }
                        ai2 += 1
                    }
                    let dst_type = stage1_native_slot_type_at(b, p.dst)
                    let dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
                    let dst_str = stage1_native_slot_is_string(b.nb_string_slots, p.dst)
                    if stage1_native_kind_is_float(sig.nfs_ret_kind) then {
                        if dst_str then {
                            stage1_native_fail("call to `" + p.name + "` returns float but destination slot t" + string(p.dst) + " is a string in function `" + b.nb_func + "`")
                        }
                        if dst_type == STAGE1_NATIVE_SLOT_TYPE_NONFLOAT or stage1_native_kind_is_known_nonfloat(dst_kind) then {
                            stage1_native_fail("call to `" + p.name + "` returns kind float but destination slot t" + string(p.dst) + " has kind " + stage1_native_slot_kind_text(b, p.dst) + " in function `" + b.nb_func + "`")
                        }
                    } else if stage1_native_kind_is_known_nonfloat(sig.nfs_ret_kind) then {
                        if dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_float(dst_kind) then {
                            stage1_native_fail("call to `" + p.name + "` returns kind " + stage1_native_kind_label(sig.nfs_ret_kind) + " but destination slot t" + string(p.dst) + " has float kind in function `" + b.nb_func + "`")
                        }
                    }
                }
                Option.none => { }
            }
            // Calls with <= 4 arguments keep the original encoding (no stack
            // adjustment, no shadow space).  Calls with > 4 arguments allocate
            // a stack-argument area rounded up to a 16-byte multiple so rsp
            // stays 16-byte aligned: on Windows a 32-byte shadow space plus
            // stack arguments (first at [rsp+32]); on Linux the stack
            // arguments alone (first at [rsp+0]).
            let mutable stack_total = 0
            let mutable stack_base = 0
            if nargs > 4 then {
                if stage1_native_target_is_linux(b.nb_target) then {
                    stack_total = stage1_native_align16(8 * (nargs - 4))
                    stack_base = 0
                } else {
                    stack_total = stage1_native_align16(STAGE1_NATIVE_WIN64_SHADOW_SPACE + 8 * (nargs - 4))
                    stack_base = STAGE1_NATIVE_WIN64_SHADOW_SPACE
                }
                stage1_native_emit_sub_rsp(b, stack_total)
                let mutable si = 4
                while si < nargs {
                    stage1_native_emit_load_slot(b, p.args[si], 0)
                    let disp = stack_base + 8 * (si - 4)
                    stage1_native_emit_store_rsp_disp(b, disp, 0)
                    si += 1
                }
            }
            let mutable reg_count = nargs
            if reg_count > 4 then {
                reg_count = 4
            }
            let mutable ai = 0
            while ai < reg_count {
                let reg = stage1_native_param_reg(b.nb_target, ai)
                stage1_native_emit_load_slot(b, p.args[ai], reg)
                ai += 1
            }
            let offset = stage1_native_emit_call_placeholder(b)
            b.nb_calls.push(Stage1NativeCallSite(
                nc_offset: offset,
                nc_next: offset + 4,
                nc_target: p.name,
                nc_resolved: Option.none))
            if nargs > 4 then {
                stage1_native_emit_add_rsp(b, stack_total)
            }
            stage1_native_emit_store_slot(b, p.dst, 0)
            when sig_opt is {
                Option.some(value: sig2) => {
                    if stage1_native_kind_is_float(sig2.nfs_ret_kind) then {
                        stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_FLOAT)
                        stage1_native_slot_set_string(b.nb_string_slots, p.dst, false)
                        if p.dst >= 0 and p.dst < b.nb_nslots then {
                            b.nb_list_string_slots[p.dst] = false
                            b.nb_thrown_slots[p.dst] = false
                        }
                    } else {
                        let mutable argv: [Stage1NativeStringFormula] = []
                        let mutable argl: [Stage1NativeStringFormula] = []
                        let mutable aj = 0
                        while aj < p.args.length() {
                            let a = p.args[aj]
                            if a >= 0 and a < b.nb_nslots and b.nb_string_slots[a] then {
                                argv.push(stage1_native_formula_const())
                            } else {
                                argv.push(stage1_native_formula_zero())
                            }
                            if a >= 0 and a < b.nb_nslots and b.nb_list_string_slots[a] then {
                                argl.push(stage1_native_formula_const())
                            } else {
                                argl.push(stage1_native_formula_zero())
                            }
                            aj += 1
                        }
                        let rf = stage1_native_formula_apply(sig2.nfs_ret_formula, argv, argl)
                        let mutable ret_str = stage1_native_formula_may(rf)
                        if stage1_native_kind_is_known_value(stage1_native_kind_at(b.nb_kinds, p.dst)) or stage1_native_kind_is_known_value(sig2.nfs_ret_kind) then {
                            ret_str = false
                        }
                        if p.dst >= 0 and p.dst < b.nb_nslots then {
                            b.nb_string_slots[p.dst] = ret_str
                            b.nb_list_string_slots[p.dst] = false
                            b.nb_thrown_slots[p.dst] = false
                        }
                        if stage1_native_kind_is_known_nonfloat(sig2.nfs_ret_kind) or ret_str then {
                            stage1_native_slot_set_type(b, p.dst, STAGE1_NATIVE_SLOT_TYPE_NONFLOAT)
                        }
                    }
                }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_return(value: v) => {
            when v is {
                Option.some(value: slot) => {
                    let slot_type = stage1_native_slot_type_at(b, slot)
                    let slot_kind = stage1_native_kind_at(b.nb_kinds, slot)
                    let slot_str = stage1_native_slot_is_string(b.nb_string_slots, slot)
                    if stage1_native_kind_is_float(b.nb_ret_kind) then {
                        if slot_str then {
                            stage1_native_fail("i_return slot t" + string(slot) + " is a string but function `" + b.nb_func + "` returns kind float")
                        }
                        if slot_type == STAGE1_NATIVE_SLOT_TYPE_NONFLOAT or stage1_native_kind_is_known_nonfloat(slot_kind) then {
                            stage1_native_fail("i_return slot t" + string(slot) + " has kind " + stage1_native_slot_kind_text(b, slot) + " but function `" + b.nb_func + "` returns kind float")
                        }
                    } else {
                        if slot_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_float(slot_kind) then {
                            stage1_native_fail("i_return slot t" + string(slot) + " has kind float but function `" + b.nb_func + "` returns kind " + stage1_native_kind_label(b.nb_ret_kind))
                        }
                        let ret_char = stage1_native_kind_is_char(b.nb_ret_kind)
                        let slot_char = stage1_native_kind_is_char(slot_kind)
                        let ret_known = stage1_native_kind_is_known_value(b.nb_ret_kind)
                        let slot_known = stage1_native_kind_is_known_value(slot_kind)
                        if ret_char != slot_char and ret_known and slot_known then {
                            stage1_native_fail("i_return slot t" + string(slot) + " has kind " + stage1_native_kind_label(slot_kind) + " but function `" + b.nb_func + "` returns kind " + stage1_native_kind_label(b.nb_ret_kind))
                        }
                    }
                    stage1_native_emit_load_slot(b, slot, 0)
                    stage1_native_emit_epilogue(b)
                }
                Option.none => {
                    stage1_native_emit_return_none(b)
                }
            }
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            if not b.nb_has_data then {
                stage1_native_fail("unsupported instruction in function `" + b.nb_func + "`: " + stage1_xir.instr_text(instr))
            }
            if stage1_native_kind_is_float(stage1_native_kind_at(b.nb_kinds, p.dst)) then {
                stage1_native_fail("i_const_string destination slot t" + string(p.dst) + " has float kind in function `" + b.nb_func + "`")
            }
            let idx = stage1_native_find_string(b.nb_strings, p.text)
            if idx < 0 or idx >= b.nb_string_offsets.length() then {
                stage1_native_fail("string constant is missing from the native string pool in function `" + b.nb_func + "`")
            }
            stage1_native_emit_mov_r_imm64(b, 0, b.nb_data_address + b.nb_string_offsets[idx])
            stage1_native_emit_store_slot(b, p.dst, 0)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = true
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_typed_string_get(payload: p) => {
            if p.obj < 0 or p.obj >= b.nb_nslots or not b.nb_string_slots[p.obj] then {
                stage1_native_fail("instruction i_typed_string_get requires a string object (slot t" + string(p.obj) + " is not a known string) in function `" + b.nb_func + "`")
            }
            if p.index < 0 or p.index >= b.nb_nslots then {
                stage1_native_fail("slot t" + string(p.index) + " out of range in function `" + b.nb_func + "` (slots=" + string(b.nb_nslots) + ")")
            }
            if b.nb_string_slots[p.index] then {
                stage1_native_fail("instruction i_typed_string_get requires an integer index (slot t" + string(p.index) + " is a string) in function `" + b.nb_func + "`")
            }
            let index_kind = stage1_native_kind_at(b.nb_kinds, p.index)
            if stage1_native_slot_type_at(b, p.index) == STAGE1_NATIVE_SLOT_TYPE_FLOAT or not stage1_native_kind_allows_integer(index_kind) then {
                stage1_native_fail("instruction i_typed_string_get requires an integer index (slot t" + string(p.index) + " is not an integer) in function `" + b.nb_func + "`")
            }
            stage1_native_emit_typed_string_get(b, p.obj, p.index)
            stage1_native_emit_store_slot(b, p.dst, 0)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_concat_string(payload: p) => {
            if p.left < 0 or p.left >= b.nb_nslots or not b.nb_string_slots[p.left] then {
                stage1_native_fail("instruction i_concat_string requires string operands (slot t" + string(p.left) + " is not a known string) in function `" + b.nb_func + "`")
            }
            if p.right < 0 or p.right >= b.nb_nslots or not b.nb_string_slots[p.right] then {
                stage1_native_fail("instruction i_concat_string requires string operands (slot t" + string(p.right) + " is not a known string) in function `" + b.nb_func + "`")
            }
            let concat_dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
            let concat_dst_type = stage1_native_slot_type_at(b, p.dst)
            if concat_dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_float(concat_dst_kind) then {
                stage1_native_fail("instruction i_concat_string cannot store its result in float slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
            }
            if stage1_native_kind_is_known_nonfloat(concat_dst_kind) then {
                stage1_native_fail("instruction i_concat_string cannot store its result in non-string slot t" + string(p.dst) + " (kind " + stage1_native_kind_label(concat_dst_kind) + ") in function `" + b.nb_func + "`")
            }
            let arg0 = stage1_native_param_reg(b.nb_target, 0)
            let arg1 = stage1_native_param_reg(b.nb_target, 1)
            stage1_native_emit_load_slot(b, p.left, arg0)
            stage1_native_emit_load_slot(b, p.right, arg1)
            let offset = stage1_native_emit_call_placeholder(b)
            b.nb_calls.push(Stage1NativeCallSite(
                nc_offset: offset,
                nc_next: offset + 4,
                nc_target: STAGE1_NATIVE_CONCAT_HELPER,
                nc_resolved: Option.none))
            stage1_native_emit_store_slot(b, p.dst, 0)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = true
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_slice_get(payload: p) => {
            if p.obj < 0 or p.obj >= b.nb_nslots then {
                stage1_native_fail("instruction i_slice_get obj slot out of range in function `" + b.nb_func + "`")
            }
            let slice_is_str = b.nb_string_slots[p.obj]
            let mutable start_slot = -1
            when p.start is {
                Stage1XirSliceStart.start_none => { }
                Stage1XirSliceStart.start_slot(slot: s) => { start_slot = s }
            }
            let mutable stop_slot = -1
            let mutable stop_kind = 0
            when p.stop is {
                Stage1XirSliceStop.stop_none => { }
                Stage1XirSliceStop.stop_until(slot: s) => {
                    stop_slot = s
                    stop_kind = 1
                }
                Stage1XirSliceStop.stop_through(slot: s) => {
                    stop_slot = s
                    stop_kind = 2
                }
            }
            if start_slot >= 0 then {
                if start_slot >= b.nb_nslots then {
                    stage1_native_fail("slot t" + string(start_slot) + " out of range in function `" + b.nb_func + "` (slots=" + string(b.nb_nslots) + ")")
                }
                if b.nb_string_slots[start_slot] then {
                    stage1_native_fail("instruction i_slice_get requires an integer start (slot t" + string(start_slot) + " is a string) in function `" + b.nb_func + "`")
                }
                let start_kind = stage1_native_kind_at(b.nb_kinds, start_slot)
                if stage1_native_slot_type_at(b, start_slot) == STAGE1_NATIVE_SLOT_TYPE_FLOAT or not stage1_native_kind_allows_integer(start_kind) then {
                    stage1_native_fail("instruction i_slice_get requires an integer start (slot t" + string(start_slot) + " is not an integer) in function `" + b.nb_func + "`")
                }
            }
            if stop_slot >= 0 then {
                if stop_slot >= b.nb_nslots then {
                    stage1_native_fail("slot t" + string(stop_slot) + " out of range in function `" + b.nb_func + "` (slots=" + string(b.nb_nslots) + ")")
                }
                if b.nb_string_slots[stop_slot] then {
                    stage1_native_fail("instruction i_slice_get requires an integer slice end (slot t" + string(stop_slot) + " is a string) in function `" + b.nb_func + "`")
                }
                let stop_kind_slot = stage1_native_kind_at(b.nb_kinds, stop_slot)
                if stage1_native_slot_type_at(b, stop_slot) == STAGE1_NATIVE_SLOT_TYPE_FLOAT or not stage1_native_kind_allows_integer(stop_kind_slot) then {
                    stage1_native_fail("instruction i_slice_get requires an integer slice end (slot t" + string(stop_slot) + " is not an integer) in function `" + b.nb_func + "`")
                }
            }
            let slice_dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
            let slice_dst_type = stage1_native_slot_type_at(b, p.dst)
            if slice_dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_float(slice_dst_kind) then {
                stage1_native_fail("instruction i_slice_get cannot store its result in float slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
            }
            if slice_is_str and stage1_native_kind_is_known_nonfloat(slice_dst_kind) then {
                stage1_native_fail("instruction i_slice_get cannot store its result in non-string slot t" + string(p.dst) + " (kind " + stage1_native_kind_label(slice_dst_kind) + ") in function `" + b.nb_func + "`")
            }
            if not slice_is_str and b.nb_string_slots[p.dst] then {
                stage1_native_fail("instruction i_slice_get cannot store a list slice in string slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
            }
            let arg0 = stage1_native_param_reg(b.nb_target, 0)
            let arg1 = stage1_native_param_reg(b.nb_target, 1)
            let arg2 = stage1_native_param_reg(b.nb_target, 2)
            let arg3 = stage1_native_param_reg(b.nb_target, 3)
            stage1_native_emit_load_slot(b, p.obj, arg0)
            if start_slot >= 0 then {
                stage1_native_emit_load_slot(b, start_slot, arg1)
            } else {
                stage1_native_emit_mov_r_imm64(b, arg1, 0)
            }
            if stop_slot >= 0 then {
                stage1_native_emit_load_slot(b, stop_slot, arg2)
            } else {
                stage1_native_emit_mov_r_imm64(b, arg2, 0)
            }
            stage1_native_emit_mov_r32_imm32(b, arg3, stop_kind)
            let offset = stage1_native_emit_call_placeholder(b)
            let mutable helper_name = STAGE1_NATIVE_LIST_SLICE_HELPER
            if slice_is_str then { helper_name = STAGE1_NATIVE_SLICE_HELPER }
            b.nb_calls.push(Stage1NativeCallSite(
                nc_offset: offset,
                nc_next: offset + 4,
                nc_target: helper_name,
                nc_resolved: Option.none))
            stage1_native_emit_store_slot(b, p.dst, 0)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = slice_is_str
                if not slice_is_str then {
                    b.nb_list_string_slots[p.dst] = b.nb_list_string_slots[p.obj]
                } else {
                    b.nb_list_string_slots[p.dst] = false
                }
                b.nb_thrown_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_make_list(payload: p) => {
            if p.dst < 0 or p.dst >= b.nb_nslots then {
                stage1_native_fail("i_make_list dst slot out of range in function `" + b.nb_func + "`")
            }
            if stage1_native_builder_slot_float_like(b, p.dst) or b.nb_string_slots[p.dst] then {
                stage1_native_fail("i_make_list destination slot t" + string(p.dst) + " must be a non-float non-string slot in function `" + b.nb_func + "`")
            }
            let arg0 = stage1_native_param_reg(b.nb_target, 0)
            stage1_native_emit_mov_r_imm64(b, arg0, p.items.length())
            stage1_native_emit_call_named(b, STAGE1_NATIVE_LIST_NEW_HELPER)
            stage1_native_emit_store_slot(b, p.dst, 0)
            let mutable all_str = p.items.length() > 0
            let mutable j = 0
            while j < p.items.length() {
                let item = p.items[j]
                if item < 0 or item >= b.nb_nslots then {
                    stage1_native_fail("i_make_list item slot out of range in function `" + b.nb_func + "`")
                }
                if not b.nb_string_slots[item] then { all_str = false }
                stage1_native_emit_load_slot(b, p.dst, 10)
                stage1_native_emit_mov_r64_base_disp(b, 11, 10, 16)
                stage1_native_emit_load_slot(b, item, 0)
                stage1_native_emit_store_r64_base_disp(b, 11, 8 * j, 0)
                j += 1
            }
            stage1_native_emit_load_slot(b, p.dst, 10)
            stage1_native_emit_mov_r_imm64(b, 11, p.items.length())
            stage1_native_emit_store_r64_base_disp(b, 10, 0, 11)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = false
                b.nb_list_string_slots[p.dst] = all_str
                b.nb_thrown_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_index_get(payload: p) => {
            if p.dst < 0 or p.dst >= b.nb_nslots or p.obj < 0 or p.obj >= b.nb_nslots or p.index < 0 or p.index >= b.nb_nslots then {
                stage1_native_fail("i_index_get slot out of range in function `" + b.nb_func + "`")
            }
            if b.nb_string_slots[p.obj] then {
                stage1_native_emit_typed_string_get(b, p.obj, p.index)
                stage1_native_emit_store_slot(b, p.dst, 0)
                b.nb_string_slots[p.dst] = false
                b.nb_list_string_slots[p.dst] = false
            } else {
                let arg0 = stage1_native_param_reg(b.nb_target, 0)
                let arg1 = stage1_native_param_reg(b.nb_target, 1)
                stage1_native_emit_load_slot(b, p.obj, arg0)
                stage1_native_emit_load_slot(b, p.index, arg1)
                stage1_native_emit_call_named(b, STAGE1_NATIVE_LIST_GET_HELPER)
                stage1_native_emit_store_slot(b, p.dst, 0)
                b.nb_string_slots[p.dst] = b.nb_list_string_slots[p.obj]
                b.nb_list_string_slots[p.dst] = false
            }
            b.nb_thrown_slots[p.dst] = false
            if stage1_native_kind_is_float(stage1_native_kind_at(b.nb_kinds, p.dst)) then {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_FLOAT
            } else {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_typed_index_get(payload: p) => {
            if p.dst < 0 or p.dst >= b.nb_nslots or p.obj < 0 or p.obj >= b.nb_nslots or p.index < 0 or p.index >= b.nb_nslots then {
                stage1_native_fail("i_typed_index_get slot out of range in function `" + b.nb_func + "`")
            }
            if b.nb_string_slots[p.obj] then {
                stage1_native_emit_typed_string_get(b, p.obj, p.index)
                stage1_native_emit_store_slot(b, p.dst, 0)
                b.nb_string_slots[p.dst] = false
                b.nb_list_string_slots[p.dst] = false
            } else {
                let arg0 = stage1_native_param_reg(b.nb_target, 0)
                let arg1 = stage1_native_param_reg(b.nb_target, 1)
                stage1_native_emit_load_slot(b, p.obj, arg0)
                stage1_native_emit_load_slot(b, p.index, arg1)
                stage1_native_emit_call_named(b, STAGE1_NATIVE_LIST_GET_HELPER)
                stage1_native_emit_store_slot(b, p.dst, 0)
                b.nb_string_slots[p.dst] = b.nb_list_string_slots[p.obj]
                b.nb_list_string_slots[p.dst] = false
            }
            b.nb_thrown_slots[p.dst] = false
            if stage1_native_kind_is_float(stage1_native_kind_at(b.nb_kinds, p.dst)) then {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_FLOAT
            } else {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_index_set(payload: p) => {
            let arg0 = stage1_native_param_reg(b.nb_target, 0)
            let arg1 = stage1_native_param_reg(b.nb_target, 1)
            let arg2 = stage1_native_param_reg(b.nb_target, 2)
            stage1_native_emit_load_slot(b, p.obj, arg0)
            stage1_native_emit_load_slot(b, p.index, arg1)
            stage1_native_emit_load_slot(b, p.value, arg2)
            stage1_native_emit_call_named(b, STAGE1_NATIVE_LIST_SET_HELPER)
        }
        Stage1XirInstr.i_typed_index_set(payload: p) => {
            let arg0 = stage1_native_param_reg(b.nb_target, 0)
            let arg1 = stage1_native_param_reg(b.nb_target, 1)
            let arg2 = stage1_native_param_reg(b.nb_target, 2)
            stage1_native_emit_load_slot(b, p.obj, arg0)
            stage1_native_emit_load_slot(b, p.index, arg1)
            stage1_native_emit_load_slot(b, p.value, arg2)
            stage1_native_emit_call_named(b, STAGE1_NATIVE_LIST_SET_HELPER)
        }
        Stage1XirInstr.i_typed_list_length(payload: p) => {
            if p.obj < 0 or p.obj >= b.nb_nslots or p.dst < 0 or p.dst >= b.nb_nslots then {
                stage1_native_fail("i_typed_list_length slot out of range in function `" + b.nb_func + "`")
            }
            stage1_native_emit_load_slot(b, p.obj, 10)
            stage1_native_emit_mov_r64_deref(b, 0, 10)
            stage1_native_emit_store_slot(b, p.dst, 0)
            b.nb_string_slots[p.dst] = false
            b.nb_list_string_slots[p.dst] = false
            b.nb_thrown_slots[p.dst] = false
            b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
        }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => {
            let arg0 = stage1_native_param_reg(b.nb_target, 0)
            stage1_native_emit_load_slot(b, p.obj, arg0)
            stage1_native_emit_call_named(b, STAGE1_NATIVE_BUILDER_CLEAR_HELPER)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                stage1_native_emit_alu_rr(b, 0x31, 0, 0)
                stage1_native_emit_store_slot(b, p.dst, 0)
                b.nb_string_slots[p.dst] = false
                b.nb_list_string_slots[p.dst] = false
                b.nb_thrown_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
            stage1_native_emit_value_to_string_call(b, p.value)
            let arg1 = stage1_native_param_reg(b.nb_target, 1)
            let arg0 = stage1_native_param_reg(b.nb_target, 0)
            stage1_native_emit_mov_rr(b, arg1, 0)
            stage1_native_emit_load_slot(b, p.obj, arg0)
            stage1_native_emit_call_named(b, STAGE1_NATIVE_BUILDER_APPEND_STR_HELPER)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                stage1_native_emit_alu_rr(b, 0x31, 0, 0)
                stage1_native_emit_store_slot(b, p.dst, 0)
                b.nb_string_slots[p.dst] = false
                b.nb_list_string_slots[p.dst] = false
                b.nb_thrown_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
            let arg0 = stage1_native_param_reg(b.nb_target, 0)
            stage1_native_emit_load_slot(b, p.obj, arg0)
            stage1_native_emit_call_named(b, STAGE1_NATIVE_BUILDER_TO_STRING_HELPER)
            stage1_native_emit_store_slot(b, p.dst, 0)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = true
                b.nb_list_string_slots[p.dst] = false
                b.nb_thrown_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_box_new(payload: p) => {
            stage1_native_emit_record_alloc(b, 8)
            stage1_native_emit_load_slot(b, p.init, 1)
            stage1_native_emit_store_r64_deref(b, 0, 1)
            stage1_native_emit_store_slot(b, p.dst, 0)
            b.nb_string_slots[p.dst] = false
            b.nb_list_string_slots[p.dst] = false
            b.nb_thrown_slots[p.dst] = false
            b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
        }
        Stage1XirInstr.i_box_get(payload: p) => {
            stage1_native_emit_load_slot(b, p.box, 10)
            stage1_native_emit_mov_r64_deref(b, 0, 10)
            stage1_native_emit_store_slot(b, p.dst, 0)
            b.nb_string_slots[p.dst] = false
            b.nb_list_string_slots[p.dst] = false
            b.nb_thrown_slots[p.dst] = false
            if stage1_native_kind_is_float(stage1_native_kind_at(b.nb_kinds, p.dst)) then {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_FLOAT
            } else {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_box_set(payload: p) => {
            stage1_native_emit_load_slot(b, p.box, 10)
            stage1_native_emit_load_slot(b, p.value, 1)
            stage1_native_emit_store_r64_deref(b, 10, 1)
        }
        Stage1XirInstr.i_make_closure(payload: p) => {
            let mutable target_index = -1
            let mutable si = 0
            while si < b.nb_sigs.length() {
                if b.nb_sigs[si].nfs_name == p.name then { target_index = si }
                si += 1
            }
            if target_index < 0 then {
                stage1_native_fail("closure target `" + p.name + "` is not defined in function `" + b.nb_func + "`")
            }
            let nfields = 1 + p.captures.length()
            stage1_native_emit_record_alloc(b, 8 * nfields)
            stage1_native_emit_mov_rr(b, 8, 0)
            stage1_native_emit_mov_r_imm64(b, 1, target_index)
            stage1_native_emit_store_r64_base_disp(b, 8, 0, 1)
            let mutable j = 0
            while j < p.captures.length() {
                stage1_native_emit_load_slot(b, p.captures[j], 1)
                stage1_native_emit_store_r64_base_disp(b, 8, 8 * (j + 1), 1)
                j += 1
            }
            stage1_native_emit_store_slot(b, p.dst, 8)
            b.nb_string_slots[p.dst] = false
            b.nb_list_string_slots[p.dst] = false
            b.nb_thrown_slots[p.dst] = false
            b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
        }
        Stage1XirInstr.i_call_closure(payload: p) => {
            let nargs = p.args.length()
            let mutable argv: [Stage1NativeStringFormula] = []
            let mutable argl: [Stage1NativeStringFormula] = []
            let mutable aj = 0
            while aj < nargs {
                let a = p.args[aj].slot
                if a >= 0 and a < b.nb_nslots and b.nb_string_slots[a] then {
                    argv.push(stage1_native_formula_const())
                } else {
                    argv.push(stage1_native_formula_zero())
                }
                if a >= 0 and a < b.nb_nslots and b.nb_list_string_slots[a] then {
                    argl.push(stage1_native_formula_const())
                } else {
                    argl.push(stage1_native_formula_zero())
                }
                aj += 1
            }
            let mutable result_formula = stage1_native_formula_zero()
            let mutable ci = 0
            while ci < b.nb_closure_targets.length() {
                let target_idx = b.nb_closure_targets[ci]
                if target_idx >= 0 and target_idx < b.nb_sigs.length() then {
                    let applied = stage1_native_formula_apply(b.nb_sigs[target_idx].nfs_ret_formula, argv, argl)
                    result_formula = stage1_native_formula_merge(result_formula, applied)
                }
                ci += 1
            }
            let merge = stage1_native_new_internal_label(b)
            let trap = stage1_native_new_internal_label(b)
            stage1_native_emit_load_slot(b, p.fn, 10)
            stage1_native_emit_mov_r64_deref(b, 0, 10)
            let mutable ti = 0
            while ti < b.nb_closure_targets.length() {
                let target_idx = b.nb_closure_targets[ti]
                let next = stage1_native_new_internal_label(b)
                stage1_native_emit_mov_r32_imm32(b, 11, target_idx)
                stage1_native_emit_alu_rr(b, 0x39, 0, 11)
                stage1_native_emit_jcc_to(b, 0x5, next)
                if target_idx >= 0 and target_idx < b.nb_sigs.length() then {
                    let sig = b.nb_sigs[target_idx]
                    let nparams = sig.nfs_param_kinds.length()
                    let ncap = nparams - nargs
                    if ncap < 0 or nparams > 4 then {
                        stage1_native_emit_jmp_to(b, trap)
                    } else {
                        let mutable pi = 0
                        while pi < nparams {
                            let reg = stage1_native_param_reg(b.nb_target, pi)
                            if pi < ncap then {
                                stage1_native_emit_mov_r64_base_disp(b, reg, 10, 8 * (1 + pi))
                            } else {
                                stage1_native_emit_load_slot(b, p.args[pi - ncap].slot, reg)
                            }
                            pi += 1
                        }
                        stage1_native_emit_call_named(b, sig.nfs_name)
                        stage1_native_emit_jmp_to(b, merge)
                    }
                }
                stage1_native_define_internal_label(b, next)
                ti += 1
            }
            stage1_native_define_internal_label(b, trap)
            stage1_native_emit_u8(b, 0x0F)
            stage1_native_emit_u8(b, 0x0B)
            stage1_native_emit_alu_rr(b, 0x31, 0, 0)
            stage1_native_define_internal_label(b, merge)
            stage1_native_emit_store_slot(b, p.dst, 0)
            let mutable ret_str = stage1_native_formula_may(result_formula)
            if stage1_native_kind_is_known_value(stage1_native_kind_at(b.nb_kinds, p.dst)) then {
                ret_str = false
            }
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = ret_str
                b.nb_list_string_slots[p.dst] = false
                b.nb_thrown_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_to_string_value(payload: p) => {
            if p.src < 0 or p.src >= b.nb_nslots then {
                stage1_native_fail("i_to_string_value src slot out of range in function `" + b.nb_func + "`")
            }
            let tostr_dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
            let tostr_dst_type = stage1_native_slot_type_at(b, p.dst)
            if tostr_dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_float(tostr_dst_kind) then {
                stage1_native_fail("instruction i_to_string_value cannot store its result in float slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
            }
            if stage1_native_kind_is_known_nonfloat(tostr_dst_kind) then {
                stage1_native_fail("instruction i_to_string_value cannot store its result in non-string slot t" + string(p.dst) + " (kind " + stage1_native_kind_label(tostr_dst_kind) + ") in function `" + b.nb_func + "`")
            }
            stage1_native_emit_value_to_string_call(b, p.src)
            stage1_native_emit_store_slot(b, p.dst, 0)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = true
                b.nb_list_string_slots[p.dst] = false
                b.nb_thrown_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_record_new(payload: p) => {
            if p.dst < 0 or p.dst >= b.nb_nslots then {
                stage1_native_fail("i_record_new dst slot t" + string(p.dst) + " out of range in function `" + b.nb_func + "` (slots=" + string(b.nb_nslots) + ")")
            }
            if stage1_native_builder_slot_float_like(b, p.dst) then {
                stage1_native_fail("i_record_new destination slot t" + string(p.dst) + " has float kind; expected a non-float slot in function `" + b.nb_func + "`")
            }
            if b.nb_string_slots[p.dst] then {
                stage1_native_fail("i_record_new destination slot t" + string(p.dst) + " is a string; expected a record pointer slot in function `" + b.nb_func + "`")
            }
            let rm = stage1_native_require_record(b.nb_records, b.nb_func, p.record_id, "i_record_new")
            if p.fields.length() != rm.rm_fields.length() then {
                stage1_native_fail("i_record_new for record '" + rm.rm_name + "' (#" + string(rm.rm_id)
                    + ") provides " + string(p.fields.length()) + " field value(s), expected "
                    + string(rm.rm_fields.length()) + " in function `" + b.nb_func + "`")
            }
            let mutable j = 0
            while j < p.fields.length() {
                let fslot = p.fields[j]
                if fslot < 0 or fslot >= b.nb_nslots then {
                    stage1_native_fail("i_record_new field " + string(j) + " slot t" + string(fslot)
                        + " out of range in function `" + b.nb_func + "` (slots=" + string(b.nb_nslots) + ")")
                }
                let fname = rm.rm_fields[j]
                let is_str = stage1_native_record_field_is_string(b.nb_records, b.nb_record_field_strings, p.record_id, j)
                let is_float = stage1_native_record_field_is_float(b.nb_record_field_kinds, p.record_id, j)
                let fkind = stage1_native_kind_at(b.nb_kinds, fslot)
                let fstr = b.nb_string_slots[fslot]
                if is_str then {
                    if not fstr or stage1_native_kind_is_known_nonfloat(fkind) or stage1_native_builder_slot_float_like(b, fslot) then {
                        stage1_native_fail("i_record_new field " + string(j) + " for string field '" + fname
                            + "' requires a string value (slot t" + string(fslot) + " has kind "
                            + stage1_native_slot_kind_text(b, fslot) + ") in function `" + b.nb_func + "`")
                    }
                } else if is_float then {
                    if not stage1_native_kind_is_float(fkind) or fstr then {
                        stage1_native_fail("i_record_new field " + string(j) + " for float field '" + fname
                            + "' requires a float value slot; slot t" + string(fslot) + " has kind "
                            + stage1_native_slot_kind_text(b, fslot) + " in function `" + b.nb_func + "`")
                    }
                } else {
                    if stage1_native_builder_slot_float_like(b, fslot) then {
                        stage1_native_fail("i_record_new field " + string(j) + " for non-float field '" + fname
                            + "' cannot use float slot t" + string(fslot) + " in function `" + b.nb_func + "`")
                    }
                    if fstr then {
                        stage1_native_fail("i_record_new field " + string(j) + " for non-string field '" + fname
                            + "' cannot use string slot t" + string(fslot) + " in function `" + b.nb_func + "`")
                    }
                }
                j += 1
            }
            let mutable alloc_size = 8 * p.fields.length()
            if alloc_size == 0 then { alloc_size = 8 }
            stage1_native_emit_record_alloc(b, alloc_size)
            // r8 = record base (no calls while fields are copied).
            stage1_native_emit_mov_rr(b, 8, 0)
            j = 0
            while j < p.fields.length() {
                stage1_native_emit_load_slot(b, p.fields[j], 1)
                stage1_native_emit_store_r64_base_disp(b, 8, 8 * j, 1)
                j += 1
            }
            stage1_native_emit_store_slot(b, p.dst, 8)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_typed_field_get(payload: p) => {
            if p.dst < 0 or p.dst >= b.nb_nslots then {
                stage1_native_fail("i_typed_field_get dst slot t" + string(p.dst) + " out of range in function `" + b.nb_func + "` (slots=" + string(b.nb_nslots) + ")")
            }
            if p.obj < 0 or p.obj >= b.nb_nslots then {
                stage1_native_fail("i_typed_field_get obj slot t" + string(p.obj) + " out of range in function `" + b.nb_func + "` (slots=" + string(b.nb_nslots) + ")")
            }
            if b.nb_string_slots[p.obj] then {
                stage1_native_fail("i_typed_field_get record object slot t" + string(p.obj) + " is a string; expected a record pointer slot in function `" + b.nb_func + "`")
            }
            if stage1_native_builder_slot_float_like(b, p.obj) then {
                stage1_native_fail("i_typed_field_get record object slot t" + string(p.obj) + " has float kind; expected a record pointer slot in function `" + b.nb_func + "`")
            }
            stage1_native_require_record_field(b.nb_records, b.nb_func, p.record_id, p.index, p.name, "i_typed_field_get")
            let is_str = stage1_native_record_field_is_string(b.nb_records, b.nb_record_field_strings, p.record_id, p.index)
            let is_float = stage1_native_record_field_is_float(b.nb_record_field_kinds, p.record_id, p.index)
            let dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
            let dst_str = b.nb_string_slots[p.dst]
            if is_str then {
                if stage1_native_kind_is_known_nonfloat(dst_kind) or stage1_native_builder_slot_float_like(b, p.dst) then {
                    stage1_native_fail("i_typed_field_get for string field '" + p.name
                        + "' requires a string destination slot; slot t" + string(p.dst) + " has kind "
                        + stage1_native_slot_kind_text(b, p.dst) + " in function `" + b.nb_func + "`")
                }
            } else if is_float then {
                if not stage1_native_kind_is_float(dst_kind) or dst_str then {
                    stage1_native_fail("i_typed_field_get for float field '" + p.name
                        + "' requires a float destination slot; slot t" + string(p.dst) + " has kind "
                        + stage1_native_slot_kind_text(b, p.dst) + " in function `" + b.nb_func + "`")
                }
            } else {
                if stage1_native_builder_slot_float_like(b, p.dst) then {
                    stage1_native_fail("i_typed_field_get for non-float field '" + p.name
                        + "' cannot store into float slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
                }
                if dst_str then {
                    stage1_native_fail("i_typed_field_get for non-string field '" + p.name
                        + "' cannot store into string slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
                }
            }
            stage1_native_emit_load_slot(b, p.obj, 0)
            stage1_native_emit_mov_r64_base_disp(b, 0, 0, 8 * p.index)
            stage1_native_emit_store_slot(b, p.dst, 0)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = is_str
                if is_float then {
                    b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_FLOAT
                } else {
                    b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
                }
            }
        }
        Stage1XirInstr.i_typed_field_set(payload: p) => {
            if p.obj < 0 or p.obj >= b.nb_nslots then {
                stage1_native_fail("i_typed_field_set obj slot t" + string(p.obj) + " out of range in function `" + b.nb_func + "` (slots=" + string(b.nb_nslots) + ")")
            }
            if p.value < 0 or p.value >= b.nb_nslots then {
                stage1_native_fail("i_typed_field_set value slot t" + string(p.value) + " out of range in function `" + b.nb_func + "` (slots=" + string(b.nb_nslots) + ")")
            }
            if b.nb_string_slots[p.obj] then {
                stage1_native_fail("i_typed_field_set record object slot t" + string(p.obj) + " is a string; expected a record pointer slot in function `" + b.nb_func + "`")
            }
            if stage1_native_builder_slot_float_like(b, p.obj) then {
                stage1_native_fail("i_typed_field_set record object slot t" + string(p.obj) + " has float kind; expected a record pointer slot in function `" + b.nb_func + "`")
            }
            stage1_native_require_record_field(b.nb_records, b.nb_func, p.record_id, p.index, p.name, "i_typed_field_set")
            let is_str = stage1_native_record_field_is_string(b.nb_records, b.nb_record_field_strings, p.record_id, p.index)
            let is_float = stage1_native_record_field_is_float(b.nb_record_field_kinds, p.record_id, p.index)
            let vkind = stage1_native_kind_at(b.nb_kinds, p.value)
            let vstr = b.nb_string_slots[p.value]
            if is_str then {
                if not vstr or stage1_native_kind_is_known_nonfloat(vkind) or stage1_native_builder_slot_float_like(b, p.value) then {
                    stage1_native_fail("i_typed_field_set for string field '" + p.name
                        + "' requires a string value (slot t" + string(p.value) + " has kind "
                        + stage1_native_slot_kind_text(b, p.value) + ") in function `" + b.nb_func + "`")
                }
            } else if is_float then {
                if not stage1_native_kind_is_float(vkind) or vstr then {
                    stage1_native_fail("i_typed_field_set for float field '" + p.name
                        + "' requires a float value slot; slot t" + string(p.value) + " has kind "
                        + stage1_native_slot_kind_text(b, p.value) + " in function `" + b.nb_func + "`")
                }
            } else {
                if stage1_native_builder_slot_float_like(b, p.value) then {
                    stage1_native_fail("i_typed_field_set for non-float field '" + p.name
                        + "' cannot store float slot t" + string(p.value) + " in function `" + b.nb_func + "`")
                }
                if vstr then {
                    stage1_native_fail("i_typed_field_set for non-string field '" + p.name
                        + "' cannot store string slot t" + string(p.value) + " in function `" + b.nb_func + "`")
                }
            }
            stage1_native_emit_load_slot(b, p.obj, 0)
            stage1_native_emit_load_slot(b, p.value, 1)
            stage1_native_emit_store_r64_base_disp(b, 0, 8 * p.index, 1)
        }
        Stage1XirInstr.i_field_get(payload: p) => {
            if p.obj < 0 or p.obj >= b.nb_nslots or p.dst < 0 or p.dst >= b.nb_nslots then {
                stage1_native_fail("i_field_get slot out of range in function `" + b.nb_func + "`")
            }
            stage1_native_emit_load_slot(b, p.obj, 0)
            stage1_native_emit_mov_r64_base_disp(b, 0, 0, 8 * (p.index + 1))
            stage1_native_emit_store_slot(b, p.dst, 0)
            b.nb_string_slots[p.dst] = false
            if stage1_native_kind_is_float(stage1_native_kind_at(b.nb_kinds, p.dst)) then {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_FLOAT
            } else {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_field_set(payload: p) => {
            if p.obj < 0 or p.obj >= b.nb_nslots or p.value < 0 or p.value >= b.nb_nslots then {
                stage1_native_fail("i_field_set slot out of range in function `" + b.nb_func + "`")
            }
            stage1_native_emit_load_slot(b, p.obj, 0)
            stage1_native_emit_load_slot(b, p.value, 1)
            stage1_native_emit_store_r64_base_disp(b, 0, 8 * (p.index + 1), 1)
        }
        Stage1XirInstr.i_member_get(payload: p) => {
            let idx = stage1_native_member_index(b.nb_records, p.name)
            if idx < 0 then {
                stage1_native_fail("unknown member `" + p.name + "` in function `" + b.nb_func + "`")
            }
            if p.obj < 0 or p.obj >= b.nb_nslots or p.dst < 0 or p.dst >= b.nb_nslots then {
                stage1_native_fail("i_member_get slot out of range in function `" + b.nb_func + "`")
            }
            stage1_native_emit_load_slot(b, p.obj, 0)
            stage1_native_emit_mov_r64_base_disp(b, 0, 0, 8 * idx)
            stage1_native_emit_store_slot(b, p.dst, 0)
            b.nb_string_slots[p.dst] = false
            if stage1_native_kind_is_float(stage1_native_kind_at(b.nb_kinds, p.dst)) then {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_FLOAT
            } else {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_member_set(payload: p) => {
            let idx = stage1_native_member_index(b.nb_records, p.name)
            if idx < 0 then {
                stage1_native_fail("unknown member `" + p.name + "` in function `" + b.nb_func + "`")
            }
            if p.obj < 0 or p.obj >= b.nb_nslots or p.value < 0 or p.value >= b.nb_nslots then {
                stage1_native_fail("i_member_set slot out of range in function `" + b.nb_func + "`")
            }
            stage1_native_emit_load_slot(b, p.obj, 0)
            stage1_native_emit_load_slot(b, p.value, 1)
            stage1_native_emit_store_r64_base_disp(b, 0, 8 * idx, 1)
        }
        Stage1XirInstr.i_choice_new(payload: p) => {
            if p.dst < 0 or p.dst >= b.nb_nslots then {
                stage1_native_fail("i_choice_new dst slot out of range in function `" + b.nb_func + "`")
            }
            let mutable j = 0
            while j < p.fields.length() {
                if p.fields[j] < 0 or p.fields[j] >= b.nb_nslots then {
                    stage1_native_fail("i_choice_new field slot out of range in function `" + b.nb_func + "`")
                }
                j += 1
            }
            let alloc_size = 8 * (p.fields.length() + 1)
            stage1_native_emit_record_alloc(b, alloc_size)
            stage1_native_emit_mov_rr(b, 8, 0)
            let tag = p.choice_id * 4294967296 + p.variant_id
            stage1_native_emit_mov_r_imm64(b, 1, tag)
            stage1_native_emit_store_r64_base_disp(b, 8, 0, 1)
            j = 0
            while j < p.fields.length() {
                stage1_native_emit_load_slot(b, p.fields[j], 1)
                stage1_native_emit_store_r64_base_disp(b, 8, 8 * (j + 1), 1)
                j += 1
            }
            stage1_native_emit_store_slot(b, p.dst, 8)
            b.nb_string_slots[p.dst] = false
            b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
        }
        Stage1XirInstr.i_choice_test(payload: p) => {
            if p.src < 0 or p.src >= b.nb_nslots or p.dst < 0 or p.dst >= b.nb_nslots then {
                stage1_native_fail("i_choice_test slot out of range in function `" + b.nb_func + "`")
            }
            stage1_native_emit_load_slot(b, p.src, 0)
            stage1_native_emit_mov_r64_base_disp(b, 1, 0, 0)
            let tag = p.choice_id * 4294967296 + p.variant_id
            stage1_native_emit_mov_r_imm64(b, 2, tag)
            stage1_native_emit_alu_rr(b, 0x39, 1, 2)
            stage1_native_emit_setcc_rax(b, 0x4)
            stage1_native_emit_store_slot(b, p.dst, 0)
            b.nb_string_slots[p.dst] = false
            b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
        }
        Stage1XirInstr.i_make_tuple(payload: p) => {
            if p.dst < 0 or p.dst >= b.nb_nslots then {
                stage1_native_fail("i_make_tuple dst slot out of range in function `" + b.nb_func + "`")
            }
            let mutable j = 0
            while j < p.items.length() {
                if p.items[j] < 0 or p.items[j] >= b.nb_nslots then {
                    stage1_native_fail("i_make_tuple item slot out of range in function `" + b.nb_func + "`")
                }
                j += 1
            }
            let mutable alloc_size = 8 * p.items.length()
            if alloc_size == 0 then { alloc_size = 8 }
            stage1_native_emit_record_alloc(b, alloc_size)
            stage1_native_emit_mov_rr(b, 8, 0)
            j = 0
            while j < p.items.length() {
                stage1_native_emit_load_slot(b, p.items[j], 1)
                stage1_native_emit_store_r64_base_disp(b, 8, 8 * j, 1)
                j += 1
            }
            stage1_native_emit_store_slot(b, p.dst, 8)
            b.nb_string_slots[p.dst] = false
            b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
        }
        Stage1XirInstr.i_tuple_get(payload: p) => {
            if p.obj < 0 or p.obj >= b.nb_nslots or p.dst < 0 or p.dst >= b.nb_nslots then {
                stage1_native_fail("i_tuple_get slot out of range in function `" + b.nb_func + "`")
            }
            stage1_native_emit_load_slot(b, p.obj, 0)
            stage1_native_emit_mov_r64_base_disp(b, 0, 0, 8 * p.index)
            stage1_native_emit_store_slot(b, p.dst, 0)
            b.nb_string_slots[p.dst] = false
            if stage1_native_kind_is_float(stage1_native_kind_at(b.nb_kinds, p.dst)) then {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_FLOAT
            } else {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_fail(message: _msg) => {
            stage1_native_emit_u8(b, 0x0F)
            stage1_native_emit_u8(b, 0x0B)
            stage1_native_emit_return_none(b)
        }
    Stage1XirInstr.i_method_call(payload: p) => {
        let arg0 = stage1_native_param_reg(b.nb_target, 0)
        let arg1 = stage1_native_param_reg(b.nb_target, 1)
        if p.name == "length" then {
            if b.nb_string_slots[p.receiver] then {
                stage1_native_emit_load_slot(b, p.receiver, 0)
                stage1_native_emit_string_length(b)
            } else {
                stage1_native_emit_load_slot(b, p.receiver, 10)
                stage1_native_emit_mov_r64_deref(b, 0, 10)
            }
            stage1_native_emit_store_slot(b, p.dst, 0)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = false
                b.nb_list_string_slots[p.dst] = false
                b.nb_thrown_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
            return
        }
        if p.name == "to_string" then {
            if b.nb_string_slots[p.receiver] then {
                stage1_native_emit_load_slot(b, p.receiver, 0)
            } else {
                stage1_native_emit_load_slot(b, p.receiver, arg0)
                stage1_native_emit_call_named(b, STAGE1_NATIVE_BUILDER_TO_STRING_HELPER)
            }
            stage1_native_emit_store_slot(b, p.dst, 0)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                b.nb_string_slots[p.dst] = true
                b.nb_list_string_slots[p.dst] = false
                b.nb_thrown_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
            return
        }
        if p.name == "clear" then {
            stage1_native_emit_load_slot(b, p.receiver, arg0)
            stage1_native_emit_call_named(b, STAGE1_NATIVE_BUILDER_CLEAR_HELPER)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                stage1_native_emit_alu_rr(b, 0x31, 0, 0)
                stage1_native_emit_store_slot(b, p.dst, 0)
                b.nb_string_slots[p.dst] = false
                b.nb_list_string_slots[p.dst] = false
                b.nb_thrown_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
            return
        }
        if p.name == "append" or p.name == "append_string" or p.name == "append_integer" or p.name == "append_char" then {
            if p.args.length() != 1 then {
                stage1_native_fail("method `" + p.name + "` expects 1 argument in function `" + b.nb_func + "`")
            }
            stage1_native_emit_value_to_string_call(b, p.args[0])
            stage1_native_emit_mov_rr(b, arg1, 0)
            stage1_native_emit_load_slot(b, p.receiver, arg0)
            stage1_native_emit_call_named(b, STAGE1_NATIVE_BUILDER_APPEND_STR_HELPER)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                stage1_native_emit_alu_rr(b, 0x31, 0, 0)
                stage1_native_emit_store_slot(b, p.dst, 0)
                b.nb_string_slots[p.dst] = false
                b.nb_list_string_slots[p.dst] = false
                b.nb_thrown_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
            return
        }
        if p.name == "append_byte" then {
            if p.args.length() != 1 then {
                stage1_native_fail("method `append_byte` expects 1 argument in function `" + b.nb_func + "`")
            }
            stage1_native_emit_load_slot(b, p.receiver, arg0)
            stage1_native_emit_load_slot(b, p.args[0], arg1)
            stage1_native_emit_call_named(b, STAGE1_NATIVE_BUILDER_APPEND_BYTE_HELPER)
            if p.dst >= 0 and p.dst < b.nb_nslots then {
                stage1_native_emit_alu_rr(b, 0x31, 0, 0)
                stage1_native_emit_store_slot(b, p.dst, 0)
                b.nb_string_slots[p.dst] = false
                b.nb_list_string_slots[p.dst] = false
                b.nb_thrown_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
            return
        }
        stage1_native_fail("unsupported method `" + p.name + "` in function `" + b.nb_func + "`")
    }
        Stage1XirInstr.i_builtin(payload: p) => {
            if p.name == "print" then {
                if p.args.length() != 1 then {
                    stage1_native_fail("builtin `print` expects 1 argument, got " + string(p.args.length()))
                }
                let print_slot = p.args[0]
                if print_slot < 0 or print_slot >= b.nb_nslots then {
                    stage1_native_fail("builtin `print` argument slot out of range in function `" + b.nb_func + "`")
                }
                if b.nb_string_slots[print_slot] then {
                    if stage1_native_target_is_linux(b.nb_target) then {
                        stage1_native_emit_linux_print(b, print_slot)
                    } else {
                        let arg0 = stage1_native_param_reg(b.nb_target, 0)
                        stage1_native_emit_load_slot(b, print_slot, arg0)
                        stage1_native_emit_call_named(b, "__x_native_print_string")
                    }
                } else {
                    stage1_native_emit_value_to_string_call(b, print_slot)
                    if stage1_native_target_is_linux(b.nb_target) then {
                        stage1_native_emit_linux_write_ptr_rax(b, true)
                    } else {
                        let arg0 = stage1_native_param_reg(b.nb_target, 0)
                        stage1_native_emit_mov_rr(b, arg0, 0)
                        stage1_native_emit_call_named(b, "__x_native_print_string")
                    }
                }
                if p.dst >= 0 and p.dst < b.nb_nslots then {
                    stage1_native_emit_mov_r_imm64(b, 0, 0)
                    stage1_native_emit_store_slot(b, p.dst, 0)
                    b.nb_string_slots[p.dst] = false
                    b.nb_list_string_slots[p.dst] = false
                    b.nb_thrown_slots[p.dst] = false
                    b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
                }
                return
            }
            if p.name == "write_string" then {
                if p.args.length() != 1 then {
                    stage1_native_fail("builtin `write_string` expects 1 argument, got " + string(p.args.length()))
                }
                let ws_slot = p.args[0]
                if ws_slot < 0 or ws_slot >= b.nb_nslots then {
                    stage1_native_fail("builtin `write_string` argument slot out of range in function `" + b.nb_func + "`")
                }
                if b.nb_string_slots[ws_slot] then {
                    if stage1_native_target_is_linux(b.nb_target) then {
                        stage1_native_emit_linux_write_string(b, ws_slot)
                    } else {
                        let arg0 = stage1_native_param_reg(b.nb_target, 0)
                        stage1_native_emit_load_slot(b, ws_slot, arg0)
                        stage1_native_emit_call_named(b, "__x_native_write_string")
                    }
                } else {
                    stage1_native_emit_value_to_string_call(b, ws_slot)
                    if stage1_native_target_is_linux(b.nb_target) then {
                        stage1_native_emit_linux_write_ptr_rax(b, false)
                    } else {
                        let arg0 = stage1_native_param_reg(b.nb_target, 0)
                        stage1_native_emit_mov_rr(b, arg0, 0)
                        stage1_native_emit_call_named(b, "__x_native_write_string")
                    }
                }
                if p.dst >= 0 and p.dst < b.nb_nslots then {
                    stage1_native_emit_mov_r_imm64(b, 0, 0)
                    stage1_native_emit_store_slot(b, p.dst, 0)
                    b.nb_string_slots[p.dst] = false
                    b.nb_list_string_slots[p.dst] = false
                    b.nb_thrown_slots[p.dst] = false
                    b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
                }
                return
            }
            if p.name == "length" then {
                if p.args.length() != 1 then {
                    stage1_native_fail("builtin `length` expects 1 argument, got " + string(p.args.length()))
                }
                let len_slot = p.args[0]
                if len_slot < 0 or len_slot >= b.nb_nslots or not b.nb_string_slots[len_slot] then {
                    stage1_native_fail("builtin `length` requires a string argument (slot t" + string(len_slot) + " is not a known string) in function `" + b.nb_func + "`")
                }
                if p.dst < 0 or p.dst >= b.nb_nslots then {
                    stage1_native_fail("slot t" + string(p.dst) + " out of range in function `" + b.nb_func + "` (slots=" + string(b.nb_nslots) + ")")
                }
                if b.nb_string_slots[p.dst] then {
                    stage1_native_fail("builtin `length` cannot store its result in string slot t" + string(p.dst) + " in function `" + b.nb_func + "`")
                }
                let len_dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
                if stage1_native_slot_type_at(b, p.dst) == STAGE1_NATIVE_SLOT_TYPE_FLOAT or not stage1_native_kind_allows_integer(len_dst_kind) then {
                    stage1_native_fail("builtin `length` requires an integer destination slot t" + string(p.dst) + " (kind " + stage1_native_slot_kind_text(b, p.dst) + ") in function `" + b.nb_func + "`")
                }
                stage1_native_emit_load_slot(b, len_slot, 0)
                stage1_native_emit_string_length(b)
                stage1_native_emit_store_slot(b, p.dst, 0)
                b.nb_string_slots[p.dst] = false
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
                return
            }
            if p.name == "exit_program" or p.name == "exit" then {
                if p.args.length() != 1 then {
                    stage1_native_fail("builtin `" + p.name + "` expects 1 argument, got " + string(p.args.length()))
                }
                let exit_slot = p.args[0]
                if exit_slot < 0 or exit_slot >= b.nb_nslots then {
                    stage1_native_fail("slot t" + string(exit_slot) + " out of range in function `" + b.nb_func + "` (slots=" + string(b.nb_nslots) + ")")
                }
                if b.nb_string_slots[exit_slot] then {
                    stage1_native_fail("builtin `" + p.name + "` requires an integer argument (slot t" + string(exit_slot) + " is a string) in function `" + b.nb_func + "`")
                }
                let exit_kind = stage1_native_kind_at(b.nb_kinds, exit_slot)
                if stage1_native_slot_type_at(b, exit_slot) == STAGE1_NATIVE_SLOT_TYPE_FLOAT or not stage1_native_kind_allows_integer(exit_kind) then {
                    stage1_native_fail("builtin `" + p.name + "` requires an integer argument (slot t" + string(exit_slot) + " is not an integer) in function `" + b.nb_func + "`")
                }
                if stage1_native_target_is_linux(b.nb_target) then {
                    stage1_native_emit_load_slot(b, exit_slot, 7)
                    // mov eax, 231 (SYS_exit_group); syscall
                    stage1_native_emit_u8(b, 0xB8)
                    stage1_native_emit_u32(b, 231)
                    stage1_native_emit_u8(b, 0x0F)
                    stage1_native_emit_u8(b, 0x05)
                } else {
                    stage1_native_emit_load_slot(b, exit_slot, 1)
                    let offset = stage1_native_emit_call_placeholder(b)
                    b.nb_calls.push(Stage1NativeCallSite(
                        nc_offset: offset,
                        nc_next: offset + 4,
                        nc_target: "__x_native_exit_process",
                        nc_resolved: Option.none))
                }
                if p.dst >= 0 and p.dst < b.nb_nslots then {
                    stage1_native_emit_mov_r_imm64(b, 0, 0)
                    stage1_native_emit_store_slot(b, p.dst, 0)
                    b.nb_string_slots[p.dst] = false
                    b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
                }
                return
            }
            if p.name == "new_string_builder" or p.name == "StringBuilder" then {
                stage1_native_emit_call_named(b, STAGE1_NATIVE_BUILDER_NEW_HELPER)
                stage1_native_emit_store_slot(b, p.dst, 0)
                if p.dst >= 0 and p.dst < b.nb_nslots then {
                    b.nb_string_slots[p.dst] = false
                    b.nb_list_string_slots[p.dst] = false
                    b.nb_thrown_slots[p.dst] = false
                    b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
                }
                return
            }
            if p.name == "format_fixed" or p.name == "strings.fixed" or p.name == "_runtime_format_fixed" then {
                if p.args.length() != 2 then {
                    stage1_native_fail("builtin `" + p.name + "` expects 2 arguments in function `" + b.nb_func + "`")
                }
                let arg0 = stage1_native_param_reg(b.nb_target, 0)
                let arg1 = stage1_native_param_reg(b.nb_target, 1)
                stage1_native_emit_load_slot(b, p.args[0], arg0)
                stage1_native_emit_load_slot(b, p.args[1], arg1)
                stage1_native_emit_call_named(b, STAGE1_NATIVE_FLOAT_TO_STRING_HELPER)
                stage1_native_emit_store_slot(b, p.dst, 0)
                if p.dst >= 0 and p.dst < b.nb_nslots then {
                    b.nb_string_slots[p.dst] = true
                    b.nb_list_string_slots[p.dst] = false
                    b.nb_thrown_slots[p.dst] = false
                    b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
                }
                return
            }
            if p.name == "argument_integer" then {
                if p.args.length() != 2 then {
                    stage1_native_fail("builtin `argument_integer` expects 2 arguments in function `" + b.nb_func + "`")
                }
                stage1_native_emit_mov_r32_imm32(b, 0, 0)
                stage1_native_emit_store_slot(b, p.dst, 0)
                if p.dst >= 0 and p.dst < b.nb_nslots then {
                    b.nb_string_slots[p.dst] = false
                    b.nb_list_string_slots[p.dst] = false
                    b.nb_thrown_slots[p.dst] = false
                    b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
                }
                return
            }
            if p.name == "abs" then {
                if p.args.length() != 1 then {
                    stage1_native_fail("builtin `abs` expects 1 argument in function `" + b.nb_func + "`")
                }
                let ak = stage1_native_kind_at(b.nb_kinds, p.args[0])
                if stage1_native_kind_is_float(ak) or stage1_native_slot_type_at(b, p.args[0]) == STAGE1_NATIVE_SLOT_TYPE_FLOAT then {
                    stage1_native_emit_load_slot(b, p.args[0], 0)
                    stage1_native_emit_mov_r_imm64(b, 1, -9223372036854775807 - 1)
                    stage1_native_emit_alu_rr(b, 0x31, 0, 1)
                    stage1_native_emit_store_slot(b, p.dst, 0)
                    b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_FLOAT
                } else {
                    stage1_native_emit_load_slot(b, p.args[0], 0)
                    let neg = stage1_native_new_internal_label(b)
                    let done = stage1_native_new_internal_label(b)
                    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
                    stage1_native_emit_jcc_to(b, 0x9, done)
                    stage1_native_emit_unary_f7(b, 3, 0)
                    stage1_native_define_internal_label(b, done)
                    stage1_native_emit_store_slot(b, p.dst, 0)
                    b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
                }
                if p.dst >= 0 and p.dst < b.nb_nslots then {
                    b.nb_string_slots[p.dst] = false
                    b.nb_list_string_slots[p.dst] = false
                    b.nb_thrown_slots[p.dst] = false
                }
                return
            }
            stage1_native_fail("unsupported builtin `" + p.name + "` in function `" + b.nb_func + "`")
        }
        Stage1XirInstr.i_get_global(payload: p) => {
            let gi = stage1_native_find_string(b.nb_globals, p.name)
            if gi < 0 then {
                stage1_native_fail("unknown global `" + p.name + "` in function `" + b.nb_func + "`")
            }
            if p.dst < 0 or p.dst >= b.nb_nslots then {
                stage1_native_fail("slot t" + string(p.dst) + " out of range in function `" + b.nb_func + "` (slots=" + string(b.nb_nslots) + ")")
            }
            let mutable is_str = false
            if gi < b.nb_global_is_string.length() then {
                is_str = b.nb_global_is_string[gi]
            }
            let global_kind = stage1_native_kind_at(b.nb_global_kinds, gi)
            let dst_type = stage1_native_slot_type_at(b, p.dst)
            let dst_kind = stage1_native_kind_at(b.nb_kinds, p.dst)
            if is_str then {
                if dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_float(dst_kind) then {
                    stage1_native_fail("global `" + p.name + "` is a string but destination slot t" + string(p.dst) + " has float kind in function `" + b.nb_func + "`")
                }
            } else if stage1_native_kind_is_float(global_kind) then {
                if stage1_native_slot_is_string(b.nb_string_slots, p.dst) then {
                    stage1_native_fail("global `" + p.name + "` has float kind but destination slot t" + string(p.dst) + " is a string in function `" + b.nb_func + "`")
                }
                if dst_type == STAGE1_NATIVE_SLOT_TYPE_NONFLOAT or stage1_native_kind_is_known_nonfloat(dst_kind) then {
                    stage1_native_fail("global `" + p.name + "` has float kind but destination slot t" + string(p.dst) + " has kind " + stage1_native_slot_kind_text(b, p.dst) + " in function `" + b.nb_func + "`")
                }
            } else if stage1_native_kind_is_known_nonfloat(global_kind) then {
                if dst_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_float(dst_kind) then {
                    stage1_native_fail("global `" + p.name + "` has kind " + stage1_native_kind_label(global_kind) + " but destination slot t" + string(p.dst) + " has float kind in function `" + b.nb_func + "`")
                }
            }
            let addr = b.nb_globals_address + 8 * gi
            stage1_native_emit_mov_r_imm64(b, 0, addr)
            stage1_native_emit_mov_r64_deref(b, 0, 0)
            stage1_native_emit_store_slot(b, p.dst, 0)
            b.nb_string_slots[p.dst] = is_str
            if is_str then {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            } else if stage1_native_kind_is_float(global_kind) then {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_FLOAT
            } else if stage1_native_kind_is_known_nonfloat(global_kind) then {
                b.nb_slot_types[p.dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
            }
        }
        Stage1XirInstr.i_set_global(payload: p) => {
            let gi = stage1_native_find_string(b.nb_globals, p.name)
            if gi < 0 then {
                stage1_native_fail("unknown global `" + p.name + "` in function `" + b.nb_func + "`")
            }
            if p.src < 0 or p.src >= b.nb_nslots then {
                stage1_native_fail("slot t" + string(p.src) + " out of range in function `" + b.nb_func + "` (slots=" + string(b.nb_nslots) + ")")
            }
            let mutable is_str = false
            if gi < b.nb_global_is_string.length() then {
                is_str = b.nb_global_is_string[gi]
            }
            let global_kind = stage1_native_kind_at(b.nb_global_kinds, gi)
            let src_is_str = b.nb_string_slots[p.src]
            let src_kind = stage1_native_kind_at(b.nb_kinds, p.src)
            let src_type = stage1_native_slot_type_at(b, p.src)
            if is_str then {
                if not src_is_str then {
                    stage1_native_fail("global `" + p.name + "` requires a string value (slot t" + string(p.src) + " is not a string) in function `" + b.nb_func + "`")
                }
            } else {
                if src_is_str then {
                    stage1_native_fail("global `" + p.name + "` requires a numeric value (slot t" + string(p.src) + " is a string) in function `" + b.nb_func + "`")
                }
                if stage1_native_kind_is_float(global_kind) then {
                    if src_type != STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_known_nonfloat(src_kind) then {
                        stage1_native_fail("global `" + p.name + "` requires a float value (slot t" + string(p.src) + " is not a float) in function `" + b.nb_func + "`")
                    }
                } else {
                    if src_type == STAGE1_NATIVE_SLOT_TYPE_FLOAT or stage1_native_kind_is_float(src_kind) then {
                        stage1_native_fail("global `" + p.name + "` does not support float operand t" + string(p.src) + " in function `" + b.nb_func + "`")
                    }
                }
            }
            let addr = b.nb_globals_address + 8 * gi
            stage1_native_emit_load_slot(b, p.src, 0)
            stage1_native_emit_mov_r_imm64(b, 1, addr)
            stage1_native_emit_store_r64_deref(b, 1, 0)
        }
        Stage1XirInstr.i_set_throw(src: src) => {
            stage1_native_emit_set_throw_state(b, src)
        }
        Stage1XirInstr.i_throw(src: src) => {
            stage1_native_emit_set_throw_state(b, src)
            stage1_native_emit_return_none(b)
        }
        Stage1XirInstr.i_clear_throw => {
            stage1_native_emit_alu_rr(b, 0x31, 0, 0)
            stage1_native_emit_mov_r_imm64(b, 1, b.nb_heap_state_address + STAGE1_NATIVE_THROW_FLAG_OFFSET)
            stage1_native_emit_store_r64_deref(b, 1, 0)
        }
        Stage1XirInstr.i_get_thrown(dst: dst) => {
            if dst < 0 or dst >= b.nb_nslots then {
                stage1_native_fail("i_get_thrown dst slot out of range in function `" + b.nb_func + "`")
            }
            stage1_native_emit_mov_r_imm64(b, 1, b.nb_heap_state_address + STAGE1_NATIVE_THROW_VALUE_OFFSET)
            stage1_native_emit_mov_r64_deref(b, 0, 1)
            stage1_native_emit_store_slot(b, dst, 0)
            b.nb_string_slots[dst] = false
            b.nb_list_string_slots[dst] = false
            b.nb_thrown_slots[dst] = true
            b.nb_slot_types[dst] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
        }
        Stage1XirInstr.i_jump_if_throw(label: label) => {
            stage1_native_emit_mov_r_imm64(b, 1, b.nb_heap_state_address + STAGE1_NATIVE_THROW_FLAG_OFFSET)
            stage1_native_emit_mov_r64_deref(b, 0, 1)
            stage1_native_emit_alu_rr(b, 0x85, 0, 0)
            let offset = stage1_native_emit_jcc_placeholder(b, 0x5)
            b.nb_fixups.push(Stage1NativeFixup(nfx_offset: offset, nfx_label: label))
        }
        Stage1XirInstr.i_rethrow => {
            stage1_native_emit_return_none(b)
        }
        _ => {
            stage1_native_fail("unsupported instruction in function `" + b.nb_func + "`: " + stage1_xir.instr_text(instr))
        }
    }
}

// ---------------------------------------------------------------- function build

function stage1_native_validate_function(func: Stage1XirFunc, target: Stage1NativeTarget) {
    if func.xnaked then {
        stage1_native_fail("naked function `" + func.xname + "` is not supported")
    }
    if func.xnslots < 0 or func.xnslots > 1048576 then {
        stage1_native_fail("invalid slot count " + string(func.xnslots) + " in function `" + func.xname + "`")
    }
    let mutable i = 0
    while i < func.xparams.length() {
        let slot = func.xparams[i]
        if slot < 0 or slot >= func.xnslots then {
            stage1_native_fail("parameter slot t" + string(slot) + " out of range in function `" + func.xname + "`")
        }
        let mutable j = 0
        while j < i {
            if func.xparams[j] == slot then {
                stage1_native_fail("duplicate parameter slot t" + string(slot) + " in function `" + func.xname + "`")
            }
            j += 1
        }
        i += 1
    }
}

function stage1_native_build_function(
    func: Stage1XirFunc,
    target: Stage1NativeTarget,
    string_table: [string],
    string_offsets: [integer],
    data_address: integer,
    has_data: boolean,
    globals: [string],
    global_is_string: [boolean],
    global_kinds: [Stage1XirScalarKind],
    globals_address: integer,
    sigs: [Stage1NativeFuncSig],
    records: [Stage1XirRecordMeta],
    record_field_kinds: [Stage1NativeRecordFieldKind],
    record_field_strings: [boolean],
    release: boolean = false,
    closure_targets: [integer] = [],
    heap_state_address: integer = 0) -> Stage1NativeFunction {
    stage1_native_validate_function(func, target)
    let frame_size = stage1_native_frame_size(func.xnslots)
    let mutable b = stage1_native_builder_new(target, func.xnslots, func.xname, string_table, string_offsets, data_address, has_data, func.xslot_kinds, globals, global_is_string, global_kinds, globals_address, func.xret_kind, sigs, records, record_field_kinds, record_field_strings, false, release, closure_targets, heap_state_address)
    // Seed parameter string provenance from the program-wide analysis so
    // comparisons/length/print on string parameters work inside callees.
    when stage1_native_find_sig(sigs, func.xname) is {
        Option.some(value: sig) => {
            let mutable psi = 0
            while psi < func.xparams.length() and psi < sig.nfs_param_strings.length() {
                let pslot = func.xparams[psi]
                let pkind = stage1_native_kind_at(func.xslot_kinds, pslot)
                if sig.nfs_param_strings[psi] and stage1_native_kind_is_unknown(pkind) then {
                    if pslot >= 0 and pslot < func.xnslots then {
                        b.nb_string_slots[pslot] = true
                        b.nb_slot_types[pslot] = STAGE1_NATIVE_SLOT_TYPE_NONFLOAT
                    }
                }
                if psi < sig.nfs_param_lists.length() and sig.nfs_param_lists[psi] and stage1_native_kind_is_unknown(pkind) then {
                    if pslot >= 0 and pslot < func.xnslots then {
                        b.nb_list_string_slots[pslot] = true
                    }
                }
                psi += 1
            }
        }
        Option.none => { }
    }
    stage1_native_emit_prologue(b, frame_size)
    let mutable pi = 0
    while pi < func.xparams.length() {
        if pi < 4 then {
            let reg = stage1_native_param_reg(target, pi)
            stage1_native_emit_store_slot(b, func.xparams[pi], reg)
        } else {
            // Stack parameters: Windows after the 32-byte shadow space
            // ([rbp + 48 + 8*(pi-4)]); Linux SysV without shadow space
            // ([rbp + 16 + 8*(pi-4)]).
            let mutable stack_base = STAGE1_NATIVE_WIN64_STACK_PARAM_BASE
            if stage1_native_target_is_linux(target) then {
                stack_base = STAGE1_NATIVE_SYSV_STACK_PARAM_BASE
            }
            let disp = stack_base + 8 * (pi - 4)
            stage1_native_emit_rbp_mem(b, 0x8B, 0, disp)
            stage1_native_emit_store_slot(b, func.xparams[pi], 0)
        }
        pi += 1
    }
    let mutable i = 0
    while i < func.xbody.length() {
        stage1_native_lower_instr(b, func.xbody[i])
        i += 1
    }
    // Fallthrough (including any trailing label) returns 0 deterministically.
    stage1_native_emit_return_none(b)
    stage1_native_resolve_fixups(b)
    let mutable public_labels: [Stage1NativeLabel] = []
    let mutable li = 0
    while li < b.nb_labels.length() {
        if not stage1_native_is_internal_label(b.nb_labels[li].nl_label) then {
            public_labels.push(b.nb_labels[li])
        }
        li += 1
    }
    return Stage1NativeFunction(
        nf_name: func.xname,
        nf_code: b.nb_out,
        nf_labels: public_labels,
        nf_calls: b.nb_calls,
        nf_frame_size: frame_size)
}

function stage1_native_compile_function(func: Stage1XirFunc, target: Stage1NativeTarget) -> Result<Stage1NativeFunction, Stage1NativeError> {
    try {
        let empty_strings: [string] = []
        let empty_offsets: [integer] = []
        let empty_globals: [string] = []
        let empty_global_strings: [boolean] = []
        let empty_global_kinds: [Stage1XirScalarKind] = []
        let empty_sigs: [Stage1NativeFuncSig] = []
        let empty_records: [Stage1XirRecordMeta] = []
        let empty_record_kinds: [Stage1NativeRecordFieldKind] = []
        let empty_record_strings: [boolean] = []
        return Result.ok(value: stage1_native_build_function(func, target, empty_strings, empty_offsets, 0, false, empty_globals, empty_global_strings, empty_global_kinds, 0, empty_sigs, empty_records, empty_record_kinds, empty_record_strings))
    } catch e: Stage1NativeError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1NativeError(message: "unreachable"))
}

// Compiles program.init_body as the reserved internal function
// `__x_native_init`.  It has no parameters, `init_slots` slots (at least one),
// unknown slot kinds (matching the C backend's init frame), and falls off the
// end returning 0.  Linkers call it once before main.
function stage1_native_build_init_function(
    target: Stage1NativeTarget,
    init_slots: integer,
    init_body: [Stage1XirInstr],
    string_table: [string],
    string_offsets: [integer],
    data_address: integer,
    has_data: boolean,
    globals: [string],
    global_is_string: [boolean],
    global_kinds: [Stage1XirScalarKind],
    globals_address: integer,
    sigs: [Stage1NativeFuncSig],
    records: [Stage1XirRecordMeta],
    record_field_kinds: [Stage1NativeRecordFieldKind],
    record_field_strings: [boolean],
    release: boolean = false,
    closure_targets: [integer] = [],
    heap_state_address: integer = 0) -> Stage1NativeFunction {
    if init_slots < 0 or init_slots > 1048576 then {
        stage1_native_fail("invalid init slot count " + string(init_slots))
    }
    let mutable nslots = init_slots
    if nslots < 1 then {
        nslots = 1
    }
    let frame_size = stage1_native_frame_size(nslots)
    let empty_kinds: [Stage1XirScalarKind] = []
    let mutable b = stage1_native_builder_new(
        target, nslots, STAGE1_NATIVE_INIT_FUNCTION_NAME, string_table, string_offsets,
        data_address, has_data, empty_kinds, globals, global_is_string, global_kinds, globals_address,
        Stage1XirScalarKind.sk_unknown, sigs, records, record_field_kinds, record_field_strings, true, release,
        closure_targets, heap_state_address)
    stage1_native_emit_prologue(b, frame_size)
    let mutable i = 0
    while i < init_body.length() {
        stage1_native_lower_instr(b, init_body[i])
        i += 1
    }
    stage1_native_emit_return_none(b)
    stage1_native_resolve_fixups(b)
    let mutable public_labels: [Stage1NativeLabel] = []
    let mutable li = 0
    while li < b.nb_labels.length() {
        if not stage1_native_is_internal_label(b.nb_labels[li].nl_label) then {
            public_labels.push(b.nb_labels[li])
        }
        li += 1
    }
    return Stage1NativeFunction(
        nf_name: STAGE1_NATIVE_INIT_FUNCTION_NAME,
        nf_code: b.nb_out,
        nf_labels: public_labels,
        nf_calls: b.nb_calls,
        nf_frame_size: frame_size)
}

// ---------------------------------------------------------------- string pool and runtime helpers

function stage1_native_string_offsets(string_table: [string]) -> [integer] {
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

function stage1_native_string_pool_size(string_table: [string]) -> integer {
    let offsets = stage1_native_string_offsets(string_table)
    let mutable total = 0
    let mutable i = 0
    while i < string_table.length() {
        let data = bytes.from_string(string_table[i])
        let raw = 8 + bytes.length(data)
        let aligned = ((raw + 7) / 8) * 8
        total = offsets[i] + aligned
        i += 1
    }
    return total
}

function stage1_native_string_pool_bytes(string_table: [string]) -> Bytes {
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

function stage1_native_collect_strings(program: Stage1XirProgram) -> [string] {
    let mutable result: [string] = []
    let mutable fi = 0
    while fi < program.functions.length() {
        let body = program.functions[fi].xbody
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_const_string(payload: p) => {
                    if stage1_native_find_string(result, p.text) < 0 then {
                        result.push(p.text)
                    }
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    let init_body = program.init_body
    let mutable bi = 0
    while bi < init_body.length() {
        when init_body[bi] is {
            Stage1XirInstr.i_const_string(payload: p) => {
                if stage1_native_find_string(result, p.text) < 0 then {
                    result.push(p.text)
                }
            }
            _ => { }
        }
        bi += 1
    }
    return result
}

function stage1_native_program_uses_builtin(program: Stage1XirProgram, builtin_name: string) -> boolean {
    let mutable fi = 0
    while fi < program.functions.length() {
        let body = program.functions[fi].xbody
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_builtin(payload: p) => {
                    if p.name == builtin_name then {
                        return true
                    }
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    let init_body = program.init_body
    let mutable bi = 0
    while bi < init_body.length() {
        when init_body[bi] is {
            Stage1XirInstr.i_builtin(payload: p) => {
                if p.name == builtin_name then {
                    return true
                }
            }
            _ => { }
        }
        bi += 1
    }
    return false
}

function stage1_native_program_uses_exit(program: Stage1XirProgram) -> boolean {
    if stage1_native_program_uses_builtin(program, "exit_program") then {
        return true
    }
    return stage1_native_program_uses_builtin(program, "exit")
}

// Emits inline Linux x86_64 `write_string` code using the write(2) syscall:
//   write(1, ptr + 8, *(u64 *)ptr)   // string bytes, no newline
// Only caller-saved registers are touched.  Matches the C runtime
// x_builtin_write_string (which skips fwrite for a zero-length string; a
// zero-length write syscall is also a no-op).
function stage1_native_emit_linux_write_string(mutable b: Stage1NativeBuilder, slot: integer) {
    // mov rsi, [rbp + slot]; mov rdx, [rsi]; add rsi, 8
    stage1_native_emit_load_slot(b, slot, 6)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x8B)
    stage1_native_emit_u8(b, 0x16)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x83)
    stage1_native_emit_u8(b, 0xC6)
    stage1_native_emit_u8(b, 0x08)
    // mov edi, 1 (fd = stdout); mov eax, 1 (SYS_write); syscall
    stage1_native_emit_u8(b, 0xBF)
    stage1_native_emit_u32(b, 1)
    stage1_native_emit_u8(b, 0xB8)
    stage1_native_emit_u32(b, 1)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x05)
}

// Emits inline Linux x86_64 `print` code using the write(2) syscall directly:
//   write(1, ptr + 8, *(u64 *)ptr)   // string bytes
//   write(1, "\n", 1)                // trailing newline, matching the C runtime
// The newline byte is pushed on the stack for the second write.  This uses no
// libc, C runtime, or external import; only caller-saved registers (rax, rcx,
// rdi, rsi, rdx, r11) are touched.  The NativeString layout is { u64 len; u8
// bytes[len] } shared with the Windows helper and the native string pool.
function stage1_native_emit_linux_print(mutable b: Stage1NativeBuilder, slot: integer) {
    // mov rsi, [rbp + slot]; mov rdx, [rsi]; add rsi, 8
    // (lpBuffer = ptr + 8, len read from the NativeString header)
    stage1_native_emit_load_slot(b, slot, 6)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x8B)
    stage1_native_emit_u8(b, 0x16)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x83)
    stage1_native_emit_u8(b, 0xC6)
    stage1_native_emit_u8(b, 0x08)
    // mov edi, 1  (fd = stdout)
    stage1_native_emit_u8(b, 0xBF)
    stage1_native_emit_u32(b, 1)
    // mov eax, 1  (SYS_write)
    stage1_native_emit_u8(b, 0xB8)
    stage1_native_emit_u32(b, 1)
    // syscall
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x05)
    // push 0x0A; mov rsi, rsp; mov edx, 1; mov edi, 1; mov eax, 1; syscall; add rsp, 8
    stage1_native_emit_u8(b, 0x6A)
    stage1_native_emit_u8(b, 0x0A)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x89)
    stage1_native_emit_u8(b, 0xE6)
    stage1_native_emit_u8(b, 0xBA)
    stage1_native_emit_u32(b, 1)
    stage1_native_emit_u8(b, 0xBF)
    stage1_native_emit_u32(b, 1)
    stage1_native_emit_u8(b, 0xB8)
    stage1_native_emit_u32(b, 1)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x05)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x83)
    stage1_native_emit_u8(b, 0xC4)
    stage1_native_emit_u8(b, 0x08)
}

function stage1_native_helper_builder(name: string, target: Stage1NativeTarget) -> Stage1NativeBuilder {
    let labels: [Stage1NativeLabel] = []
    let fixups: [Stage1NativeFixup] = []
    let calls: [Stage1NativeCallSite] = []
    let empty_strings: [string] = []
    let empty_offsets: [integer] = []
    let empty_kinds: [Stage1XirScalarKind] = []
    let empty_globals: [string] = []
    let empty_global_strings: [boolean] = []
    let empty_global_kinds: [Stage1XirScalarKind] = []
    let empty_sigs: [Stage1NativeFuncSig] = []
    let empty_records: [Stage1XirRecordMeta] = []
    let empty_record_kinds: [Stage1NativeRecordFieldKind] = []
    let empty_record_strings: [boolean] = []
    return Stage1NativeBuilder(
        nb_out: bytes.new(128),
        nb_labels: labels,
        nb_fixups: fixups,
        nb_calls: calls,
        nb_target: target,
        nb_nslots: 0,
        nb_func: name,
        nb_strings: empty_strings,
        nb_string_offsets: empty_offsets,
        nb_data_address: 0,
        nb_has_data: false,
        nb_kinds: empty_kinds,
        nb_string_slots: [],
        nb_list_string_slots: [],
        nb_thrown_slots: [],
        nb_slot_types: [],
        nb_synth_next: STAGE1_NATIVE_SYNTH_LABEL_BASE,
        nb_globals: empty_globals,
        nb_global_is_string: empty_global_strings,
        nb_global_kinds: empty_global_kinds,
        nb_globals_address: 0,
        nb_ret_kind: Stage1XirScalarKind.sk_unknown,
        nb_sigs: empty_sigs,
        nb_records: empty_records,
        nb_record_field_kinds: empty_record_kinds,
        nb_record_field_strings: empty_record_strings,
        nb_in_init_body: false,
        nb_release: false,
        nb_const_known: [],
        nb_const_values: [],
        nb_closure_targets: [],
        nb_heap_state_address: 0)
}

// Emits the Win64 print helper:
//   void __x_native_print_string(ptr: *const NativeString)
// where NativeString is { u64 len; u8 bytes[len]; }.  It writes the string
// bytes followed by one '\n' byte, matching the C runtime `print` builtin
// (x_builtin_print writes the data then '\n'), using kernel32!GetStdHandle
// and two kernel32!WriteFile calls directly; no libc or C runtime is linked.
// External call rel32 fields are recorded for the linker to patch against the
// PE import address table.
function stage1_native_build_print_helper() -> Stage1NativeHelper {
    let labels: [Stage1NativeLabel] = []
    let fixups: [Stage1NativeFixup] = []
    let calls: [Stage1NativeCallSite] = []
    let empty_strings: [string] = []
    let empty_offsets: [integer] = []
    let empty_kinds: [Stage1XirScalarKind] = []
    let empty_globals: [string] = []
    let empty_global_strings: [boolean] = []
    let empty_global_kinds: [Stage1XirScalarKind] = []
    let empty_sigs: [Stage1NativeFuncSig] = []
    let empty_records: [Stage1XirRecordMeta] = []
    let empty_record_kinds: [Stage1NativeRecordFieldKind] = []
    let empty_record_strings: [boolean] = []
    let mutable b = Stage1NativeBuilder(
        nb_out: bytes.new(128),
        nb_labels: labels,
        nb_fixups: fixups,
        nb_calls: calls,
        nb_target: Stage1NativeTarget.nt_windows,
        nb_nslots: 0,
        nb_func: "__x_native_print_string",
        nb_strings: empty_strings,
        nb_string_offsets: empty_offsets,
        nb_data_address: 0,
        nb_has_data: false,
        nb_kinds: empty_kinds,
        nb_string_slots: [],
        nb_list_string_slots: [],
        nb_thrown_slots: [],
        nb_slot_types: [],
        nb_synth_next: STAGE1_NATIVE_SYNTH_LABEL_BASE,
        nb_globals: empty_globals,
        nb_global_is_string: empty_global_strings,
        nb_global_kinds: empty_global_kinds,
        nb_globals_address: 0,
        nb_ret_kind: Stage1XirScalarKind.sk_unknown,
        nb_sigs: empty_sigs,
        nb_records: empty_records,
        nb_record_field_kinds: empty_record_kinds,
        nb_record_field_strings: empty_record_strings,
        nb_in_init_body: false,
        nb_release: false,
        nb_const_known: [],
        nb_const_values: [],
        nb_closure_targets: [],
        nb_heap_state_address: 0)
    let mutable external_calls: [Stage1NativeExternalCall] = []
    stage1_native_emit_prologue(b, 80)
    // mov [rbp-8], rcx  (save NativeString pointer)
    stage1_native_emit_rbp_mem(b, 0x89, 1, -8)
    // mov byte ptr [rbp-32], 0x0A  (newline byte appended by `print`)
    stage1_native_emit_u8(b, 0xC6)
    stage1_native_emit_u8(b, 0x45)
    stage1_native_emit_u8(b, 0xE0)
    stage1_native_emit_u8(b, 0x0A)
    // mov ecx, 0xFFFFFFF5  (STD_OUTPUT_HANDLE = -11 as DWORD)
    stage1_native_emit_u8(b, 0xB9)
    stage1_native_emit_u32(b, 0xFFFFFFF5)
    // call qword ptr [rip + GetStdHandle IAT]
    stage1_native_emit_u8(b, 0xFF)
    stage1_native_emit_u8(b, 0x15)
    let off_get = bytes.length(b.nb_out)
    stage1_native_emit_u32(b, 0)
    external_calls.push(Stage1NativeExternalCall(nec_name: "GetStdHandle", nec_offset: off_get))
    // mov [rbp-16], rax
    stage1_native_emit_rbp_mem(b, 0x89, 0, -16)
    // mov rcx, rax  (hFile)
    stage1_native_emit_mov_rr(b, 1, 0)
    // mov rdx, [rbp-8]; add rdx, 8  (lpBuffer = ptr + 8)
    stage1_native_emit_rbp_mem(b, 0x8B, 2, -8)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x83)
    stage1_native_emit_u8(b, 0xC2)
    stage1_native_emit_u8(b, 0x08)
    // mov rax, [rbp-8]; mov rax, [rax]; mov r8, rax  (nNumberOfBytesToWrite = len)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -8)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x8B)
    stage1_native_emit_u8(b, 0x00)
    stage1_native_emit_mov_rr(b, 8, 0)
    // lea r9, [rbp-24]  (lpNumberOfBytesWritten)
    stage1_native_emit_u8(b, 0x4C)
    stage1_native_emit_u8(b, 0x8D)
    stage1_native_emit_u8(b, 0x4D)
    stage1_native_emit_u8(b, 0xE8)
    // mov qword ptr [rsp+32], 0  (lpOverlapped)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0xC7)
    stage1_native_emit_u8(b, 0x44)
    stage1_native_emit_u8(b, 0x24)
    stage1_native_emit_u8(b, 0x20)
    stage1_native_emit_u32(b, 0)
    // call qword ptr [rip + WriteFile IAT]
    stage1_native_emit_u8(b, 0xFF)
    stage1_native_emit_u8(b, 0x15)
    let off_write = bytes.length(b.nb_out)
    stage1_native_emit_u32(b, 0)
    external_calls.push(Stage1NativeExternalCall(nec_name: "WriteFile", nec_offset: off_write))
    // Second WriteFile: write the single trailing newline byte.  All argument
    // registers are reloaded because the first call may clobber them.
    // mov rcx, [rbp-16]  (hFile)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -16)
    // lea rdx, [rbp-32]  (lpBuffer = &newline)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x8D)
    stage1_native_emit_u8(b, 0x55)
    stage1_native_emit_u8(b, 0xE0)
    // mov r8d, 1  (nNumberOfBytesToWrite = 1, zero-extended into r8)
    stage1_native_emit_u8(b, 0x41)
    stage1_native_emit_u8(b, 0xB8)
    stage1_native_emit_u32(b, 1)
    // lea r9, [rbp-24]  (lpNumberOfBytesWritten)
    stage1_native_emit_u8(b, 0x4C)
    stage1_native_emit_u8(b, 0x8D)
    stage1_native_emit_u8(b, 0x4D)
    stage1_native_emit_u8(b, 0xE8)
    // mov qword ptr [rsp+32], 0  (lpOverlapped)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0xC7)
    stage1_native_emit_u8(b, 0x44)
    stage1_native_emit_u8(b, 0x24)
    stage1_native_emit_u8(b, 0x20)
    stage1_native_emit_u32(b, 0)
    // call qword ptr [rip + WriteFile IAT]
    stage1_native_emit_u8(b, 0xFF)
    stage1_native_emit_u8(b, 0x15)
    let off_newline = bytes.length(b.nb_out)
    stage1_native_emit_u32(b, 0)
    external_calls.push(Stage1NativeExternalCall(nec_name: "WriteFile", nec_offset: off_newline))
    stage1_native_emit_return_none(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: external_calls, nh_calls: calls)
}

// Emits the Win64 write_string helper:
//   void __x_native_write_string(ptr: *const NativeString)
// It writes the string bytes without a trailing newline (matching
// x_builtin_write_string, which skips fwrite when the length is zero), using
// kernel32!GetStdHandle and one kernel32!WriteFile call.
function stage1_native_build_write_string_helper() -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder("__x_native_write_string", Stage1NativeTarget.nt_windows)
    let mutable external_calls: [Stage1NativeExternalCall] = []
    stage1_native_emit_prologue(b, 80)
    // mov [rbp-8], rcx  (save NativeString pointer)
    stage1_native_emit_rbp_mem(b, 0x89, 1, -8)
    // mov rax, [rcx]  (len); test rax, rax; jz done (empty string no-op)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x8B)
    stage1_native_emit_u8(b, 0x01)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    let done = stage1_native_new_internal_label(b)
    stage1_native_emit_jcc_to(b, 0x4, done)
    // mov ecx, 0xFFFFFFF5  (STD_OUTPUT_HANDLE = -11 as DWORD)
    stage1_native_emit_u8(b, 0xB9)
    stage1_native_emit_u32(b, 0xFFFFFFF5)
    // call qword ptr [rip + GetStdHandle IAT]
    stage1_native_emit_u8(b, 0xFF)
    stage1_native_emit_u8(b, 0x15)
    let off_get = bytes.length(b.nb_out)
    stage1_native_emit_u32(b, 0)
    external_calls.push(Stage1NativeExternalCall(nec_name: "GetStdHandle", nec_offset: off_get))
    // mov [rbp-16], rax
    stage1_native_emit_rbp_mem(b, 0x89, 0, -16)
    // mov rcx, rax  (hFile)
    stage1_native_emit_mov_rr(b, 1, 0)
    // mov rdx, [rbp-8]; add rdx, 8  (lpBuffer = ptr + 8)
    stage1_native_emit_rbp_mem(b, 0x8B, 2, -8)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x83)
    stage1_native_emit_u8(b, 0xC2)
    stage1_native_emit_u8(b, 0x08)
    // mov rax, [rbp-8]; mov rax, [rax]; mov r8, rax  (nNumberOfBytesToWrite)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -8)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0x8B)
    stage1_native_emit_u8(b, 0x00)
    stage1_native_emit_mov_rr(b, 8, 0)
    // lea r9, [rbp-24]  (lpNumberOfBytesWritten)
    stage1_native_emit_u8(b, 0x4C)
    stage1_native_emit_u8(b, 0x8D)
    stage1_native_emit_u8(b, 0x4D)
    stage1_native_emit_u8(b, 0xE8)
    // mov qword ptr [rsp+32], 0  (lpOverlapped)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0xC7)
    stage1_native_emit_u8(b, 0x44)
    stage1_native_emit_u8(b, 0x24)
    stage1_native_emit_u8(b, 0x20)
    stage1_native_emit_u32(b, 0)
    // call qword ptr [rip + WriteFile IAT]
    stage1_native_emit_u8(b, 0xFF)
    stage1_native_emit_u8(b, 0x15)
    let off_write = bytes.length(b.nb_out)
    stage1_native_emit_u32(b, 0)
    external_calls.push(Stage1NativeExternalCall(nec_name: "WriteFile", nec_offset: off_write))
    stage1_native_define_internal_label(b, done)
    stage1_native_emit_return_none(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: external_calls, nh_calls: b.nb_calls)
}

// Emits the Win64 exit helper:
//   void __x_native_exit_process(int64_t status)  (status arrives in rcx)
// The 32-byte frame is exactly the Win64 shadow space for the ExitProcess
// call.  The call never returns; the fallback returns 0.
function stage1_native_build_exit_helper() -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder("__x_native_exit_process", Stage1NativeTarget.nt_windows)
    let mutable external_calls: [Stage1NativeExternalCall] = []
    stage1_native_emit_prologue(b, 32)
    // call qword ptr [rip + ExitProcess IAT]  (rcx already holds the status)
    stage1_native_emit_u8(b, 0xFF)
    stage1_native_emit_u8(b, 0x15)
    let off_exit = bytes.length(b.nb_out)
    stage1_native_emit_u32(b, 0)
    external_calls.push(Stage1NativeExternalCall(nec_name: "ExitProcess", nec_offset: off_exit))
    stage1_native_emit_return_none(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: external_calls, nh_calls: b.nb_calls)
}

// Emits the UTF-8 code point index -> byte offset scan used by the string
// slice helper, mirroring the C runtime x_utf8_offset(s, len, cp_index):
// iterate bytes, skipping continuation bytes (0x80..0xBF) after each lead byte,
// and return the byte offset of the requested code point or len when the index
// is at/after the end.  Reads the object pointer from [rbp + obj_disp], the
// code point index from [rbp + idx_disp], and stores the byte offset at
// [rbp + out_disp].  Scratch: rax, rcx, r8, r9, r10, r11.
function stage1_native_emit_utf8_offset(
    mutable b: Stage1NativeBuilder,
    obj_disp: integer,
    idx_disp: integer,
    out_disp: integer) {
    let outer = stage1_native_new_internal_label(b)
    let skip_loop = stage1_native_new_internal_label(b)
    let skip_done = stage1_native_new_internal_label(b)
    let ret_len = stage1_native_new_internal_label(b)
    let ret_i = stage1_native_new_internal_label(b)
    let offset_done = stage1_native_new_internal_label(b)
    // r8 = data pointer; r9 = byte length; r10 = target code point index
    stage1_native_emit_rbp_mem(b, 0x8B, 8, obj_disp)
    stage1_native_emit_mov_r64_deref(b, 9, 8)
    stage1_native_emit_alu64_imm8(b, 0, 8, 8)
    stage1_native_emit_rbp_mem(b, 0x8B, 10, idx_disp)
    // r11 = byte cursor i = 0; rax = code point counter c = 0
    stage1_native_emit_alu_rr(b, 0x31, 11, 11)
    stage1_native_emit_alu_rr(b, 0x31, 0, 0)
    stage1_native_define_internal_label(b, outer)
    stage1_native_emit_alu_rr(b, 0x39, 11, 9)
    stage1_native_emit_jcc_to(b, 0x3, ret_len)
    stage1_native_emit_alu_rr(b, 0x39, 0, 10)
    stage1_native_emit_jcc_to(b, 0x4, ret_i)
    stage1_native_emit_alu64_imm8(b, 0, 11, 1)
    stage1_native_define_internal_label(b, skip_loop)
    stage1_native_emit_alu_rr(b, 0x39, 11, 9)
    stage1_native_emit_jcc_to(b, 0x3, skip_done)
    stage1_native_emit_movzx_byte_base_index(b, 1, 8, 11)
    stage1_native_emit_alu32_imm32(b, 4, 1, 0xC0)
    stage1_native_emit_alu32_imm32(b, 7, 1, 0x80)
    stage1_native_emit_jcc_to(b, 0x5, skip_done)
    stage1_native_emit_alu64_imm8(b, 0, 11, 1)
    stage1_native_emit_jmp_to(b, skip_loop)
    stage1_native_define_internal_label(b, skip_done)
    stage1_native_emit_alu64_imm8(b, 0, 0, 1)
    stage1_native_emit_jmp_to(b, outer)
    stage1_native_define_internal_label(b, ret_len)
    stage1_native_emit_mov_rr(b, 0, 9)
    stage1_native_emit_jmp_to(b, offset_done)
    stage1_native_define_internal_label(b, ret_i)
    stage1_native_emit_mov_rr(b, 0, 11)
    stage1_native_define_internal_label(b, offset_done)
    stage1_native_emit_rbp_mem(b, 0x89, 0, out_disp)
}

// ---------------------------------------------------------------- GC runtime helpers
//
// Wave 8: heap allocations in native programs go through the pure-X
// mark-sweep collector emitted by stage1_native_gc (blob
// `__x_native_gc_runtime`, entry symbols `xgc_init`, `xgc_alloc`,
// `xgc_collect_ranges`).  The writable heap state block at heap_state_address
// has the layout described next to STAGE1_NATIVE_HEAP_STATE_SIZE.  Linker
// entry stubs capture the process-entry rsp into stack_top and call
// __x_native_gc_init before init_body/main whenever a program uses the heap.
//
// Root scanning is conservative (no precise stack maps): __x_native_gc_collect
// scans every 8-byte word in the active stack range [collector rbp, stack_top)
// and in the program globals range; record objects are allocated as KIND_REFS
// so their payload words are traced, while strings are opaque KIND_BYTES
// payloads.  Candidate values are validated strictly by xgc_collect_ranges
// before any dereference, so non-pointer words are skipped (and counted as
// invalid roots); a stale aligned value that looks like a valid payload
// pointer may conservatively retain an object.

// Maps the native target choice onto the stage1_native_gc target choice.
function stage1_native_gc_target_for(target: Stage1NativeTarget) -> Stage1NativeGcTarget {
    when target is {
        Stage1NativeTarget.nt_windows => { return Stage1NativeGcTarget.gt_windows }
        Stage1NativeTarget.nt_linux => { return Stage1NativeGcTarget.gt_linux }
    }
    return Stage1NativeGcTarget.gt_windows
}

function stage1_native_bytes_from_ints(values: [integer]) -> Bytes {
    let mutable out = bytes.new(0)
    let mutable i = 0
    while i < values.length() {
        bytes.append(out, values[i] & 255)
        i += 1
    }
    return out
}

// Builds the extended GC image (the original nine helpers plus
// xgc_collect_ranges), turning assembler errors into typed Stage1NativeError
// failures.
function stage1_native_gc_image_for(target: Stage1NativeTarget) -> Stage1NativeGcImage {
    when stage1_native_gc.build_result_with_ranges(stage1_native_gc_target_for(target)) is {
        Result.ok(value: img) => { return img }
        Result.error(problem: e) => {
            stage1_native_fail("native GC runtime: " + e.message)
        }
    }
    let empty_code: [integer] = []
    let empty_entries: [Stage1NativeGcEntry] = []
    let empty_relocs: [Stage1NativeGcReloc] = []
    return Stage1NativeGcImage(
        gi_target: Stage1NativeGcTarget.gt_windows,
        gi_code: empty_code,
        gi_entries: empty_entries,
        gi_relocations: empty_relocs,
        gi_state_size: 176,
        gi_header_size: 32,
        gi_payload_offset: 32,
        gi_frame_size: 24)
}

function stage1_native_emit_env_cmp(mutable b: Stage1NativeBuilder, base: integer, disp: integer, expected: integer, fail_label: integer) {
    stage1_native_emit_movzx_byte_base_disp(b, 0, base, disp)
    stage1_native_emit_alu64_imm8(b, 7, 0, expected)
    stage1_native_emit_jcc_to(b, 0x5, fail_label)
}

function stage1_native_emit_env_store_mode(mutable b: Stage1NativeBuilder, heap_state_address: integer, mode: integer, done_label: integer) {
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address + STAGE1_NATIVE_GC_MODE_OFFSET)
    stage1_native_emit_mov_r32_imm32(b, 0, mode)
    stage1_native_emit_store_r64_base_disp(b, 11, 0, 0)
    stage1_native_emit_jmp_to(b, done_label)
}

// Parses the runtime X_GC environment variable without any external imports
// (PE: PEB ProcessParameters Environment UTF-16 block via gs:[0x60], ELF:
// envp pointer array starting after argc/argv on the process entry stack).
function stage1_native_build_gc_env_helper(target: Stage1NativeTarget, heap_state_address: integer) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_GC_ENV_HELPER, target)
    let done = stage1_native_new_internal_label(b)
    let env_loop = stage1_native_new_internal_label(b)
    let chk_zgc = stage1_native_new_internal_label(b)
    let chk_gt = stage1_native_new_internal_label(b)
    let chk_datas = stage1_native_new_internal_label(b)
    let skip = stage1_native_new_internal_label(b)
    let skip_loop = stage1_native_new_internal_label(b)
    let skip_inc = stage1_native_new_internal_label(b)
    let skip_end = stage1_native_new_internal_label(b)
    let is_win = not stage1_native_target_is_linux(target)
    let mutable step = 2
    if not is_win then { step = 1 }
    stage1_native_emit_prologue(b, 0)
    // embedded env-name marker bytes "X_GC" (little-endian imm64)
    stage1_native_emit_mov_r_imm64(b, 11, 0x0043475F58)
    if is_win then {
        // mov rax, gs:[0x60]; mov rax,[rax+0x20]; mov r8,[rax+0x80]
        stage1_native_emit_u8(b, 0x65)
        stage1_native_emit_u8(b, 0x48)
        stage1_native_emit_u8(b, 0x8B)
        stage1_native_emit_u8(b, 0x04)
        stage1_native_emit_u8(b, 0x25)
        stage1_native_emit_u32(b, 0x60)
        stage1_native_emit_mov_r64_base_disp(b, 0, 0, 0x20)
        stage1_native_emit_mov_r64_base_disp(b, 8, 0, 0x80)
    } else {
        // r8 = envp = stack_top + 8*(argc+2)
        stage1_native_emit_mov_r_imm64(b, 11, heap_state_address)
        stage1_native_emit_mov_r64_base_disp(b, 8, 11, 0)
        stage1_native_emit_mov_r64_deref(b, 9, 8)
        stage1_native_emit_alu64_imm8(b, 0, 9, 2)
        stage1_native_emit_shift64_imm8(b, 4, 9, 3)
        stage1_native_emit_alu_rr(b, 0x01, 8, 9)
    }
    stage1_native_emit_jmp_to(b, env_loop)
    stage1_native_define_internal_label(b, env_loop)
    let mutable cand = 8
    if not is_win then { cand = 9 }
    if not is_win then {
        stage1_native_emit_mov_r64_deref(b, 9, 8)
        stage1_native_emit_alu_rr(b, 0x85, 9, 9)
        stage1_native_emit_jcc_to(b, 0x4, done)
        stage1_native_emit_add_imm64(b, 8, 8)
    } else {
        stage1_native_emit_movzx_byte_base_disp(b, 0, 8, 0)
        stage1_native_emit_alu_rr(b, 0x85, 0, 0)
        stage1_native_emit_jcc_to(b, 0x4, done)
    }
    // prefix X_GC=
    stage1_native_emit_env_cmp(b, cand, 0 * step, 88, skip)
    stage1_native_emit_env_cmp(b, cand, 1 * step, 95, skip)
    stage1_native_emit_env_cmp(b, cand, 2 * step, 71, skip)
    stage1_native_emit_env_cmp(b, cand, 3 * step, 67, skip)
    stage1_native_emit_env_cmp(b, cand, 4 * step, 61, skip)
    // r10 = value pointer
    stage1_native_emit_mov_rr(b, 10, cand)
    stage1_native_emit_add_imm64(b, 10, 5 * step)
    // lxr
    stage1_native_emit_env_cmp(b, 10, 0 * step, 108, chk_zgc)
    stage1_native_emit_env_cmp(b, 10, 1 * step, 120, chk_zgc)
    stage1_native_emit_env_cmp(b, 10, 2 * step, 114, chk_zgc)
    stage1_native_emit_env_cmp(b, 10, 3 * step, 0, chk_zgc)
    stage1_native_emit_env_store_mode(b, heap_state_address, 0, done)
    stage1_native_define_internal_label(b, chk_zgc)
    stage1_native_emit_env_cmp(b, 10, 0 * step, 122, chk_gt)
    stage1_native_emit_env_cmp(b, 10, 1 * step, 103, chk_gt)
    stage1_native_emit_env_cmp(b, 10, 2 * step, 99, chk_gt)
    stage1_native_emit_env_cmp(b, 10, 3 * step, 0, chk_gt)
    stage1_native_emit_env_store_mode(b, heap_state_address, 1, done)
    stage1_native_define_internal_label(b, chk_gt)
    stage1_native_emit_env_cmp(b, 10, 0 * step, 103, chk_datas)
    stage1_native_emit_env_cmp(b, 10, 1 * step, 114, chk_datas)
    stage1_native_emit_env_cmp(b, 10, 2 * step, 101, chk_datas)
    stage1_native_emit_env_cmp(b, 10, 3 * step, 101, chk_datas)
    stage1_native_emit_env_cmp(b, 10, 4 * step, 110, chk_datas)
    stage1_native_emit_env_cmp(b, 10, 5 * step, 116, chk_datas)
    stage1_native_emit_env_cmp(b, 10, 6 * step, 101, chk_datas)
    stage1_native_emit_env_cmp(b, 10, 7 * step, 97, chk_datas)
    stage1_native_emit_env_cmp(b, 10, 8 * step, 0, chk_datas)
    stage1_native_emit_env_store_mode(b, heap_state_address, 2, done)
    stage1_native_define_internal_label(b, chk_datas)
    stage1_native_emit_env_cmp(b, 10, 0 * step, 100, skip)
    stage1_native_emit_env_cmp(b, 10, 1 * step, 97, skip)
    stage1_native_emit_env_cmp(b, 10, 2 * step, 116, skip)
    stage1_native_emit_env_cmp(b, 10, 3 * step, 97, skip)
    stage1_native_emit_env_cmp(b, 10, 4 * step, 115, skip)
    stage1_native_emit_env_cmp(b, 10, 5 * step, 0, skip)
    stage1_native_emit_env_store_mode(b, heap_state_address, 3, done)
    stage1_native_define_internal_label(b, skip)
    stage1_native_emit_mov_rr(b, 10, cand)
    stage1_native_define_internal_label(b, skip_loop)
    stage1_native_emit_movzx_byte_base_disp(b, 0, 10, 0)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    if is_win then {
        stage1_native_emit_jcc_to(b, 0x5, skip_inc)
        stage1_native_emit_movzx_byte_base_disp(b, 0, 10, 1)
        stage1_native_emit_alu_rr(b, 0x85, 0, 0)
        stage1_native_emit_jcc_to(b, 0x5, skip_inc)
        stage1_native_emit_jmp_to(b, skip_end)
    } else {
        stage1_native_emit_jcc_to(b, 0x4, skip_end)
        stage1_native_emit_jmp_to(b, skip_inc)
    }
    stage1_native_define_internal_label(b, skip_inc)
    stage1_native_emit_add_imm64(b, 10, step)
    stage1_native_emit_jmp_to(b, skip_loop)
    stage1_native_define_internal_label(b, skip_end)
    stage1_native_emit_add_imm64(b, 10, step)
    if is_win then {
        stage1_native_emit_movzx_byte_base_disp(b, 0, 10, 0)
        stage1_native_emit_alu_rr(b, 0x85, 0, 0)
        stage1_native_emit_jcc_to(b, 0x4, done)
        stage1_native_emit_mov_rr(b, 8, 10)
    } else {
        stage1_native_emit_movzx_byte_base_disp(b, 0, 10, 0)
        stage1_native_emit_alu_rr(b, 0x85, 0, 0)
        stage1_native_emit_jcc_to(b, 0x4, done)
        stage1_native_emit_mov_rr(b, 8, 10)
    }
    stage1_native_emit_jmp_to(b, env_loop)
    stage1_native_define_internal_label(b, done)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// Green Tea page-span sweep helper: walks the arena in 4096-byte page spans
// and builds a 64-bit occupancy bitmap, recording page count and bitmap in
// the reserved heap-state tail.
function stage1_native_build_gc_greentea_scan_helper(target: Stage1NativeTarget, heap_state_address: integer) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_GC_GREENTEA_HELPER, target)
    let gt_loop = stage1_native_new_internal_label(b)
    let skip_set = stage1_native_new_internal_label(b)
    let done = stage1_native_new_internal_label(b)
    stage1_native_emit_prologue(b, 0)
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address + STAGE1_NATIVE_GC_STATE_OFFSET)
    stage1_native_emit_mov_r64_base_disp(b, 10, 11, stage1_native_gc.STAGE1_NATIVE_GC_OFF_ARENA_BASE)
    stage1_native_emit_mov_r64_base_disp(b, 9, 11, stage1_native_gc.STAGE1_NATIVE_GC_OFF_ARENA_CURSOR)
    stage1_native_emit_alu_rr(b, 0x31, 8, 8)
    stage1_native_emit_alu_rr(b, 0x31, 7, 7)
    stage1_native_define_internal_label(b, gt_loop)
    stage1_native_emit_alu_rr(b, 0x39, 10, 9)
    stage1_native_emit_jcc_to(b, 0x3, done)
    stage1_native_emit_mov_r64_deref(b, 0, 10)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x4, skip_set)
    stage1_native_emit_mov_rr(b, 1, 7)
    stage1_native_emit_alu64_imm8(b, 4, 1, 63)
    stage1_native_emit_mov_r32_imm32(b, 0, 1)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0xD3)
    stage1_native_emit_u8(b, 0xE0)
    stage1_native_emit_alu_rr(b, 0x09, 8, 0)
    stage1_native_define_internal_label(b, skip_set)
    stage1_native_emit_alu64_imm8(b, 0, 7, 1)
    stage1_native_emit_add_imm64(b, 10, 4096)
    stage1_native_emit_jmp_to(b, gt_loop)
    stage1_native_define_internal_label(b, done)
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address + STAGE1_NATIVE_GC_GT_PAGES_OFFSET)
    stage1_native_emit_store_r64_base_disp(b, 11, 0, 7)
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address + STAGE1_NATIVE_GC_ZGC_RELOCATED_OFFSET)
    stage1_native_emit_store_r64_base_disp(b, 11, 0, 8)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// Emits the GC initialization helper:
//   __x_native_gc_init() -> void   (idempotent; traps on failure)
// Allocates one VirtualAlloc (Windows) / inline mmap(2) (Linux) block of
// ARENA_SIZE + MARK_STACK_BYTES, splits it into arena and mark worklist, and
// calls xgc_init(state, arena, ARENA_SIZE, mark, MARK_STACK_ENTRIES).  Does
// nothing when the state magic is already set.
function stage1_native_build_gc_init_helper(target: Stage1NativeTarget, heap_state_address: integer, default_mode: integer) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_GC_INIT_HELPER, target)
    let mutable external_calls: [Stage1NativeExternalCall] = []
    let trap = stage1_native_new_internal_label(b)
    let done = stage1_native_new_internal_label(b)
    stage1_native_emit_prologue(b, 64)
    // r11 = state ptr; skip when the magic is already set
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address + STAGE1_NATIVE_GC_STATE_OFFSET)
    stage1_native_emit_mov_r64_base_disp(b, 0, 11, 0)
    stage1_native_emit_mov_r32_imm32(b, 10, 0x58474331)
    stage1_native_emit_alu_rr(b, 0x39, 0, 10)
    stage1_native_emit_jcc_to(b, 0x4, done)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -24)
    if stage1_native_target_is_linux(target) then {
        // mmap(NULL, ALLOC_BYTES, PROT_READ|PROT_WRITE, MAP_PRIVATE|MAP_ANONYMOUS, -1, 0)
        stage1_native_emit_mov_r32_imm32(b, 0, 9)
        stage1_native_emit_alu_rr(b, 0x31, 7, 7)
        stage1_native_emit_mov_r32_imm32(b, 6, STAGE1_NATIVE_GC_ALLOC_BYTES)
        stage1_native_emit_mov_r32_imm32(b, 2, 3)
        stage1_native_emit_mov_r32_imm32(b, 10, 0x22)
        stage1_native_emit_mov_r_imm64(b, 8, -1)
        stage1_native_emit_alu_rr(b, 0x31, 9, 9)
        stage1_native_emit_u8(b, 0x0F)
        stage1_native_emit_u8(b, 0x05)
        stage1_native_emit_alu_rr(b, 0x85, 0, 0)
        stage1_native_emit_jcc_to(b, 0x8, trap)
    } else {
        // VirtualAlloc(NULL, ALLOC_BYTES, MEM_COMMIT|MEM_RESERVE, PAGE_READWRITE)
        stage1_native_emit_alu_rr(b, 0x31, 1, 1)
        stage1_native_emit_mov_r32_imm32(b, 2, STAGE1_NATIVE_GC_ALLOC_BYTES)
        stage1_native_emit_mov_r32_imm32(b, 8, 0x3000)
        stage1_native_emit_mov_r32_imm32(b, 9, 4)
        stage1_native_emit_u8(b, 0xFF)
        stage1_native_emit_u8(b, 0x15)
        let off_va = bytes.length(b.nb_out)
        stage1_native_emit_u32(b, 0)
        external_calls.push(Stage1NativeExternalCall(nec_name: "VirtualAlloc", nec_offset: off_va))
        stage1_native_emit_alu_rr(b, 0x85, 0, 0)
        stage1_native_emit_jcc_to(b, 0x4, trap)
    }
    // rax = block base; [rbp-8] = arena_base, [rbp-16] = mark_base
    stage1_native_emit_rbp_mem(b, 0x89, 0, -8)
    stage1_native_emit_mov_rr(b, 10, 0)
    stage1_native_emit_mov_r32_imm32(b, 9, STAGE1_NATIVE_GC_ARENA_SIZE)
    stage1_native_emit_alu_rr(b, 0x01, 10, 9)
    stage1_native_emit_rbp_mem(b, 0x89, 10, -16)
    if stage1_native_target_is_linux(target) then {
        // SysV: rdi=state, rsi=arena_base, rdx=ARENA_SIZE, rcx=mark_base, r8=entries
        stage1_native_emit_rbp_mem(b, 0x8B, 7, -24)
        stage1_native_emit_rbp_mem(b, 0x8B, 6, -8)
        stage1_native_emit_mov_r32_imm32(b, 2, STAGE1_NATIVE_GC_ARENA_SIZE)
        stage1_native_emit_rbp_mem(b, 0x8B, 1, -16)
        stage1_native_emit_mov_r32_imm32(b, 8, STAGE1_NATIVE_GC_MARK_STACK_ENTRIES)
        stage1_native_emit_call_named(b, "xgc_init")
    } else {
        // Win64: rcx, rdx, r8, r9, 5th arg at [rsp+32] (48-byte arg area)
        stage1_native_emit_sub_rsp(b, 48)
        stage1_native_emit_mov_r32_imm32(b, 0, STAGE1_NATIVE_GC_MARK_STACK_ENTRIES)
        stage1_native_emit_store_rsp_disp(b, 32, 0)
        stage1_native_emit_rbp_mem(b, 0x8B, 1, -24)
        stage1_native_emit_rbp_mem(b, 0x8B, 2, -8)
        stage1_native_emit_mov_r32_imm32(b, 8, STAGE1_NATIVE_GC_ARENA_SIZE)
        stage1_native_emit_rbp_mem(b, 0x8B, 9, -16)
        stage1_native_emit_call_named(b, "xgc_init")
        stage1_native_emit_add_rsp(b, 48)
    }
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x5, trap)
    // reset the allocation-pressure watermark and initialize GC mode state
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address)
    stage1_native_emit_alu_rr(b, 0x31, 0, 0)
    stage1_native_emit_store_r64_base_disp(b, 11, STAGE1_NATIVE_GC_LAST_COLLECT_OFFSET, 0)
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address + STAGE1_NATIVE_GC_MODE_OFFSET)
    stage1_native_emit_mov_r32_imm32(b, 0, default_mode)
    stage1_native_emit_store_r64_base_disp(b, 11, 0, 0)
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address)
    stage1_native_emit_alu_rr(b, 0x31, 0, 0)
    stage1_native_emit_store_r64_base_disp(b, 11, STAGE1_NATIVE_GC_ZGC_EPOCH_OFFSET, 0)
    stage1_native_emit_mov_r32_imm32(b, 0, STAGE1_NATIVE_GC_THRESHOLD)
    stage1_native_emit_store_r64_base_disp(b, 11, STAGE1_NATIVE_GC_DATAS_BUDGET_OFFSET, 0)
    stage1_native_emit_alu_rr(b, 0x31, 0, 0)
    stage1_native_emit_store_r64_base_disp(b, 11, STAGE1_NATIVE_GC_DATAS_LAST_OFFSET, 0)
    stage1_native_emit_store_r64_base_disp(b, 11, STAGE1_NATIVE_GC_GT_PAGES_OFFSET, 0)
    stage1_native_emit_store_r64_base_disp(b, 11, STAGE1_NATIVE_GC_ZGC_RELOCATED_OFFSET, 0)
    stage1_native_emit_store_r64_base_disp(b, 11, STAGE1_NATIVE_GC_GT_PAGES_OFFSET, 0)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_GC_ENV_HELPER)
    stage1_native_emit_jmp_to(b, done)
    stage1_native_define_internal_label(b, trap)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x0B)
    stage1_native_emit_u8(b, 0x31)
    stage1_native_emit_u8(b, 0xC0)
    stage1_native_define_internal_label(b, done)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: external_calls, nh_calls: b.nb_calls)
}

// Emits the conservative root-scanning collection helper:
//   __x_native_gc_collect() -> status
// Builds two 16-byte range descriptors on its frame:
//   range 0: [rbp, stack_top)  -- every active frame from the caller upward
//   range 1: [globals_address, globals_address + globals_size) when globals exist
// and calls xgc_collect_ranges(state, ranges, count), then updates the
// allocation-pressure watermark to state.stats_alloc_bytes.  The helper's own
// frame below rbp is not scanned; all XIR values live in caller stack slots,
// so active heap pointers are covered conservatively.
function stage1_native_build_gc_collect_helper(
    target: Stage1NativeTarget,
    heap_state_address: integer,
    globals_address: integer,
    globals_size: integer) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_GC_COLLECT_HELPER, target)
    let mutable range_count = 1
    if globals_size > 0 then { range_count = 2 }
    stage1_native_emit_prologue(b, 96)
    // range0 at [rbp-96] = { rbp (stack_lo), stack_top }
    stage1_native_emit_rbp_mem(b, 0x89, 5, -96)
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address + STAGE1_NATIVE_GC_STACK_TOP_OFFSET)
    stage1_native_emit_mov_r64_base_disp(b, 0, 11, 0)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -88)
    // range1 at [rbp-80] = { globals_address, globals_address + globals_size }
    if globals_size > 0 then {
        stage1_native_emit_mov_r_imm64(b, 0, globals_address)
        stage1_native_emit_rbp_mem(b, 0x89, 0, -80)
        stage1_native_emit_mov_r_imm64(b, 1, globals_address + globals_size)
        stage1_native_emit_rbp_mem(b, 0x89, 1, -72)
    }
    // state pointer at [rbp-24]
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address + STAGE1_NATIVE_GC_STATE_OFFSET)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -24)
    // per-collector prelude (zgc epoch flip / greentea page-span bitmap)
    let mode_zgc = stage1_native_new_internal_label(b)
    let mode_gt = stage1_native_new_internal_label(b)
    let mode_post = stage1_native_new_internal_label(b)
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address + STAGE1_NATIVE_GC_MODE_OFFSET)
    stage1_native_emit_mov_r64_base_disp(b, 0, 11, 0)
    stage1_native_emit_alu64_imm8(b, 7, 0, 1)
    stage1_native_emit_jcc_to(b, 0x4, mode_zgc)
    stage1_native_emit_alu64_imm8(b, 7, 0, 2)
    stage1_native_emit_jcc_to(b, 0x4, mode_gt)
    stage1_native_emit_jmp_to(b, mode_post)
    stage1_native_define_internal_label(b, mode_zgc)
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address + STAGE1_NATIVE_GC_ZGC_EPOCH_OFFSET)
    stage1_native_emit_mov_r64_base_disp(b, 0, 11, 0)
    stage1_native_emit_alu64_imm8(b, 0, 0, 1)
    stage1_native_emit_store_r64_base_disp(b, 11, 0, 0)
    stage1_native_emit_jmp_to(b, mode_post)
    stage1_native_define_internal_label(b, mode_gt)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_GC_GREENTEA_HELPER)
    stage1_native_define_internal_label(b, mode_post)
    if stage1_native_target_is_linux(target) then {
        // SysV: rdi=state, rsi=&range0, rdx=count
        stage1_native_emit_rbp_mem(b, 0x8B, 7, -24)
        stage1_native_emit_mov_rr(b, 6, 5)
        stage1_native_emit_alu64_imm8(b, 5, 6, 96)
        stage1_native_emit_mov_r32_imm32(b, 2, range_count)
        stage1_native_emit_call_named(b, "xgc_collect_ranges")
    } else {
        // Win64: rcx=state, rdx=&range0, r8=count
        stage1_native_emit_rbp_mem(b, 0x8B, 1, -24)
        stage1_native_emit_mov_rr(b, 2, 5)
        stage1_native_emit_alu64_imm8(b, 5, 2, 96)
        stage1_native_emit_mov_r32_imm32(b, 8, range_count)
        stage1_native_emit_call_named(b, "xgc_collect_ranges")
    }
    // update last_collect_alloc_bytes = state.stats_alloc_bytes; capture old
    // watermark in [rbp-40] for DATAS adaptive budget calculation.
    stage1_native_emit_rbp_mem(b, 0x89, 0, -32)
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -24)
    stage1_native_emit_mov_r64_base_disp(b, 9, 8, stage1_native_gc.STAGE1_NATIVE_GC_OFF_STATS_ALLOC_BYTES)
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address)
    stage1_native_emit_mov_r64_base_disp(b, 10, 11, STAGE1_NATIVE_GC_LAST_COLLECT_OFFSET)
    stage1_native_emit_rbp_mem(b, 0x89, 10, -40)
    stage1_native_emit_store_r64_base_disp(b, 11, STAGE1_NATIVE_GC_LAST_COLLECT_OFFSET, 9)
    // DATAS / ZGC / Green Tea post-collection policy update
    let post_done = stage1_native_new_internal_label(b)
    let post_datas = stage1_native_new_internal_label(b)
    let post_zgc = stage1_native_new_internal_label(b)
    stage1_native_emit_mov_r64_base_disp(b, 0, 11, STAGE1_NATIVE_GC_MODE_OFFSET)
    stage1_native_emit_alu64_imm8(b, 7, 0, 1)
    stage1_native_emit_jcc_to(b, 0x4, post_zgc)
    stage1_native_emit_alu64_imm8(b, 7, 0, 3)
    stage1_native_emit_jcc_to(b, 0x4, post_datas)
    stage1_native_emit_jmp_to(b, post_done)
    stage1_native_define_internal_label(b, post_zgc)
    stage1_native_emit_mov_r64_base_disp(b, 9, 8, stage1_native_gc.STAGE1_NATIVE_GC_OFF_STATS_LIVE_BYTES)
    stage1_native_emit_mov_r64_base_disp(b, 10, 11, STAGE1_NATIVE_GC_ZGC_RELOCATED_OFFSET)
    stage1_native_emit_alu_rr(b, 0x01, 10, 9)
    stage1_native_emit_store_r64_base_disp(b, 11, STAGE1_NATIVE_GC_ZGC_RELOCATED_OFFSET, 10)
    stage1_native_emit_jmp_to(b, post_done)
    stage1_native_define_internal_label(b, post_datas)
    stage1_native_emit_mov_r64_base_disp(b, 9, 8, stage1_native_gc.STAGE1_NATIVE_GC_OFF_STATS_LIVE_BYTES)
    stage1_native_emit_rbp_mem(b, 0x8B, 10, -40)
    stage1_native_emit_mov_rr(b, 0, 9)
    stage1_native_emit_alu_rr(b, 0x29, 0, 10)
    stage1_native_emit_shift64_imm8(b, 5, 0, 2)
    stage1_native_emit_alu_rr(b, 0x01, 0, 9)
    stage1_native_emit_alu_rr(b, 0x01, 0, 9)
    stage1_native_emit_add_imm64(b, 0, 262144)
    let datas_min_ok = stage1_native_new_internal_label(b)
    let datas_max_ok = stage1_native_new_internal_label(b)
    stage1_native_emit_mov_r32_imm32(b, 10, 262144)
    stage1_native_emit_alu_rr(b, 0x39, 0, 10)
    stage1_native_emit_jcc_to(b, 0x3, datas_min_ok)
    stage1_native_emit_mov_rr(b, 0, 10)
    stage1_native_define_internal_label(b, datas_min_ok)
    stage1_native_emit_mov_r32_imm32(b, 10, 8388608)
    stage1_native_emit_alu_rr(b, 0x39, 0, 10)
    stage1_native_emit_jcc_to(b, 0x6, datas_max_ok)
    stage1_native_emit_mov_rr(b, 0, 10)
    stage1_native_define_internal_label(b, datas_max_ok)
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address)
    stage1_native_emit_store_r64_base_disp(b, 11, STAGE1_NATIVE_GC_DATAS_BUDGET_OFFSET, 0)
    stage1_native_emit_mov_r64_base_disp(b, 9, 8, stage1_native_gc.STAGE1_NATIVE_GC_OFF_STATS_ALLOC_BYTES)
    stage1_native_emit_store_r64_base_disp(b, 11, STAGE1_NATIVE_GC_DATAS_LAST_OFFSET, 9)
    stage1_native_define_internal_label(b, post_done)
    // return the collector status
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -32)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// Emits the shared GC allocation helper:
//   __x_native_gc_alloc_common(payload_bytes: u64, kind: u64) -> ptr
// Checks the allocation-pressure watermark (stats_alloc_bytes -
// last_collect_alloc_bytes >= THRESHOLD -> collect first), calls
// xgc_alloc(state, payload_bytes, kind), and on failure collects once and
// retries.  At most one collection per call; a second failure traps via ud2.
function stage1_native_build_gc_alloc_common_helper(target: Stage1NativeTarget, heap_state_address: integer) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_GC_ALLOC_COMMON_HELPER, target)
    let trap = stage1_native_new_internal_label(b)
    let attempt = stage1_native_new_internal_label(b)
    let do_collect = stage1_native_new_internal_label(b)
    let done = stage1_native_new_internal_label(b)
    let reg0 = stage1_native_param_reg(target, 0)
    let reg1 = stage1_native_param_reg(target, 1)
    stage1_native_emit_prologue(b, 64)
    // [rbp-8] payload, [rbp-16] kind, [rbp-24] state, [rbp-32] collected flag
    stage1_native_emit_mov_rr(b, 0, reg0)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -8)
    stage1_native_emit_mov_rr(b, 0, reg1)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -16)
    stage1_native_emit_alu_rr(b, 0x31, 0, 0)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -32)
    // pressure watermark: rax = stats_alloc_bytes - last_collect_alloc_bytes
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address + STAGE1_NATIVE_GC_STATE_OFFSET)
    stage1_native_emit_mov_r64_base_disp(b, 8, 11, stage1_native_gc.STAGE1_NATIVE_GC_OFF_STATS_ALLOC_BYTES)
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address)
    stage1_native_emit_mov_r64_base_disp(b, 9, 11, STAGE1_NATIVE_GC_LAST_COLLECT_OFFSET)
    stage1_native_emit_mov_rr(b, 0, 8)
    stage1_native_emit_alu_rr(b, 0x29, 0, 9)
    // mode-specific scheduling threshold: lxr 1MiB, zgc 2MiB, greentea 512KiB,
    // datas reads the adaptive budget (state tail +208).
    let thr_have = stage1_native_new_internal_label(b)
    let thr_zgc = stage1_native_new_internal_label(b)
    let thr_not_zgc = stage1_native_new_internal_label(b)
    let thr_gt = stage1_native_new_internal_label(b)
    let thr_not_gt = stage1_native_new_internal_label(b)
    let thr_datas = stage1_native_new_internal_label(b)
    let thr_lxr = stage1_native_new_internal_label(b)
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address + STAGE1_NATIVE_GC_MODE_OFFSET)
    stage1_native_emit_mov_r64_base_disp(b, 8, 11, 0)
    stage1_native_emit_alu64_imm8(b, 7, 8, 1)
    stage1_native_emit_jcc_to(b, 0x4, thr_zgc)
    stage1_native_emit_alu64_imm8(b, 7, 8, 2)
    stage1_native_emit_jcc_to(b, 0x4, thr_gt)
    stage1_native_emit_alu64_imm8(b, 7, 8, 3)
    stage1_native_emit_jcc_to(b, 0x4, thr_datas)
    stage1_native_emit_jmp_to(b, thr_lxr)
    stage1_native_define_internal_label(b, thr_zgc)
    stage1_native_emit_mov_r32_imm32(b, 10, 2097152)
    stage1_native_emit_jmp_to(b, thr_have)
    stage1_native_define_internal_label(b, thr_gt)
    stage1_native_emit_mov_r32_imm32(b, 10, 524288)
    stage1_native_emit_jmp_to(b, thr_have)
    stage1_native_define_internal_label(b, thr_datas)
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address + STAGE1_NATIVE_GC_DATAS_BUDGET_OFFSET)
    stage1_native_emit_mov_r64_base_disp(b, 10, 11, 0)
    stage1_native_emit_jmp_to(b, thr_have)
    stage1_native_define_internal_label(b, thr_lxr)
    stage1_native_emit_mov_r32_imm32(b, 10, STAGE1_NATIVE_GC_THRESHOLD)
    stage1_native_define_internal_label(b, thr_have)
    stage1_native_emit_alu_rr(b, 0x39, 0, 10)
    stage1_native_emit_jcc_to(b, 0x3, do_collect)
    stage1_native_define_internal_label(b, attempt)
    stage1_native_emit_mov_r_imm64(b, 11, heap_state_address + STAGE1_NATIVE_GC_STATE_OFFSET)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -24)
    if stage1_native_target_is_linux(target) then {
        // SysV: rdi=state, rsi=payload, rdx=kind
        stage1_native_emit_rbp_mem(b, 0x8B, 7, -24)
        stage1_native_emit_rbp_mem(b, 0x8B, 6, -8)
        stage1_native_emit_rbp_mem(b, 0x8B, 2, -16)
    } else {
        // Win64: rcx=state, rdx=payload, r8=kind
        stage1_native_emit_rbp_mem(b, 0x8B, 1, -24)
        stage1_native_emit_rbp_mem(b, 0x8B, 2, -8)
        stage1_native_emit_rbp_mem(b, 0x8B, 8, -16)
    }
    stage1_native_emit_call_named(b, "xgc_alloc")
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x5, done)
    // allocation failed: trap when a collection already ran in this call
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -32)
    stage1_native_emit_alu_rr(b, 0x85, 8, 8)
    stage1_native_emit_jcc_to(b, 0x5, trap)
    stage1_native_define_internal_label(b, do_collect)
    stage1_native_emit_mov_r32_imm32(b, 8, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 8, -32)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_GC_COLLECT_HELPER)
    stage1_native_emit_jmp_to(b, attempt)
    stage1_native_define_internal_label(b, trap)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x0B)
    stage1_native_emit_u8(b, 0x31)
    stage1_native_emit_u8(b, 0xC0)
    stage1_native_define_internal_label(b, done)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// Emits the stable heap allocator entry point:
//   __x_native_heap_alloc(size: u64) -> ptr
// Allocates `size` payload bytes as opaque KIND_BYTES through the GC allocator
// (string concat/slice pass len+8 bytes and write the length themselves).
function stage1_native_build_heap_alloc_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_HEAP_ALLOC_HELPER, target)
    let reg1 = stage1_native_param_reg(target, 1)
    stage1_native_emit_prologue(b, 0)
    stage1_native_emit_mov_r32_imm32(b, reg1, 1)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_GC_ALLOC_COMMON_HELPER)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// Emits the GC refs allocator helper used by i_record_new:
//   __x_native_gc_alloc_refs(count: u64) -> ptr
// Allocates count 8-byte payload words as KIND_REFS (payload = 8*count), so
// the collector traces every field word.  Counts above the stage1_native_gc
// refs limit trap.
function stage1_native_build_gc_alloc_refs_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_GC_ALLOC_REFS_HELPER, target)
    let trap = stage1_native_new_internal_label(b)
    let reg0 = stage1_native_param_reg(target, 0)
    let reg1 = stage1_native_param_reg(target, 1)
    stage1_native_emit_prologue(b, 16)
    stage1_native_emit_mov_rr(b, 0, reg0)
    stage1_native_emit_mov_r32_imm32(b, 10, STAGE1_NATIVE_GC_MAX_COUNT_REFS)
    stage1_native_emit_alu_rr(b, 0x39, 0, 10)
    stage1_native_emit_jcc_to(b, 0x7, trap)
    stage1_native_emit_shift64_imm8(b, 4, 0, 3)
    stage1_native_emit_mov_rr(b, reg0, 0)
    stage1_native_emit_mov_r32_imm32(b, reg1, 3)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_GC_ALLOC_COMMON_HELPER)
    stage1_native_emit_epilogue(b)
    stage1_native_define_internal_label(b, trap)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x0B)
    stage1_native_emit_u8(b, 0x31)
    stage1_native_emit_u8(b, 0xC0)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// Emits the string concatenation helper:
//   __x_native_concat(left: *const NativeString, right: *const NativeString)
//       -> *NativeString
// Allocates a fresh immutable `{ u64 len; bytes }` object with
// len = left.len + right.len and copies both byte payloads.  Calls the heap
// allocator helper; traps on length/allocation overflow.
function stage1_native_build_concat_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_CONCAT_HELPER, target)
    let trap = stage1_native_new_internal_label(b)
    let left_loop = stage1_native_new_internal_label(b)
    let left_done = stage1_native_new_internal_label(b)
    let right_loop = stage1_native_new_internal_label(b)
    let right_done = stage1_native_new_internal_label(b)
    stage1_native_emit_prologue(b, 64)
    // [rbp-8] = left, [rbp-16] = right
    stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, 0))
    stage1_native_emit_rbp_mem(b, 0x89, 0, -8)
    stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, 1))
    stage1_native_emit_rbp_mem(b, 0x89, 0, -16)
    // rdx = left.len; r10 = right.len
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -8)
    stage1_native_emit_mov_r64_deref(b, 2, 8)
    stage1_native_emit_rbp_mem(b, 0x8B, 9, -16)
    stage1_native_emit_mov_r64_deref(b, 10, 9)
    // total = left.len + right.len; trap on overflow; [rbp-24] = total
    stage1_native_emit_alu_rr(b, 0x01, 2, 10)
    stage1_native_emit_jcc_to(b, 0x2, trap)
    stage1_native_emit_rbp_mem(b, 0x89, 2, -24)
    // size = total + 8; trap on overflow; call alloc(size)
    stage1_native_emit_mov_rr(b, 0, 2)
    stage1_native_emit_alu64_imm8(b, 0, 0, 8)
    stage1_native_emit_jcc_to(b, 0x2, trap)
    stage1_native_emit_mov_rr(b, stage1_native_param_reg(target, 0), 0)
    let off_alloc = stage1_native_emit_call_placeholder(b)
    b.nb_calls.push(Stage1NativeCallSite(
        nc_offset: off_alloc,
        nc_next: off_alloc + 4,
        nc_target: STAGE1_NATIVE_HEAP_ALLOC_HELPER,
        nc_resolved: Option.none))
    // rax = new pointer; header len = total
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -24)
    stage1_native_emit_store_r64_deref(b, 0, 1)
    // copy left bytes: r8 = left + 8, r9 = new + 8, r10 = left.len
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -8)
    stage1_native_emit_mov_r64_deref(b, 10, 8)
    stage1_native_emit_alu64_imm8(b, 0, 8, 8)
    stage1_native_emit_mov_rr(b, 9, 0)
    stage1_native_emit_alu64_imm8(b, 0, 9, 8)
    stage1_native_define_internal_label(b, left_loop)
    stage1_native_emit_alu_rr(b, 0x85, 10, 10)
    stage1_native_emit_jcc_to(b, 0x4, left_done)
    stage1_native_emit_movzx_byte_base_disp(b, 11, 8, 0)
    stage1_native_emit_store_byte_base(b, 9, 11)
    stage1_native_emit_alu64_imm8(b, 0, 8, 1)
    stage1_native_emit_alu64_imm8(b, 0, 9, 1)
    stage1_native_emit_alu64_imm8(b, 5, 10, 1)
    stage1_native_emit_jmp_to(b, left_loop)
    stage1_native_define_internal_label(b, left_done)
    // copy right bytes; r9 continues after the copied left payload
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -16)
    stage1_native_emit_mov_r64_deref(b, 10, 8)
    stage1_native_emit_alu64_imm8(b, 0, 8, 8)
    stage1_native_define_internal_label(b, right_loop)
    stage1_native_emit_alu_rr(b, 0x85, 10, 10)
    stage1_native_emit_jcc_to(b, 0x4, right_done)
    stage1_native_emit_movzx_byte_base_disp(b, 11, 8, 0)
    stage1_native_emit_store_byte_base(b, 9, 11)
    stage1_native_emit_alu64_imm8(b, 0, 8, 1)
    stage1_native_emit_alu64_imm8(b, 0, 9, 1)
    stage1_native_emit_alu64_imm8(b, 5, 10, 1)
    stage1_native_emit_jmp_to(b, right_loop)
    stage1_native_define_internal_label(b, right_done)
    stage1_native_emit_epilogue(b)
    stage1_native_define_internal_label(b, trap)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x0B)
    stage1_native_emit_u8(b, 0x31)
    stage1_native_emit_u8(b, 0xC0)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// Emits the string slice helper:
//   __x_native_slice(obj, start, stop, stop_kind) -> *NativeString
// stop_kind: 0 = omitted end, 1 = until (exclusive), 2 = through (inclusive).
// Character indices count UTF-8 code points (x_utf8_len/x_utf8_offset order),
// matching the C runtime x_slice_get for strings.  Out-of-range bounds,
// negative indices, invalid stop_kind and allocation failure execute ud2.
// The result is a fresh immutable `{ u64 len; bytes }` heap string.
function stage1_native_build_slice_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_SLICE_HELPER, target)
    let trap = stage1_native_new_internal_label(b)
    let count_loop = stage1_native_new_internal_label(b)
    let count_skip = stage1_native_new_internal_label(b)
    let count_done = stage1_native_new_internal_label(b)
    let kind_none = stage1_native_new_internal_label(b)
    let kind_through = stage1_native_new_internal_label(b)
    let end_done = stage1_native_new_internal_label(b)
    let copy_loop = stage1_native_new_internal_label(b)
    let copy_done = stage1_native_new_internal_label(b)
    stage1_native_emit_prologue(b, 96)
    // copy args: [rbp-8] obj, [rbp-16] start, [rbp-24] stop, [rbp-32] kind
    let mutable ai = 0
    while ai < 4 {
        stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, ai))
        stage1_native_emit_rbp_mem(b, 0x89, 0, -8 * (ai + 1))
        ai += 1
    }
    // start < 0 -> trap
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -16)
    stage1_native_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_emit_jcc_to(b, 0x8, trap)
    // total = count bytes whose top two bits are not 10
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -8)
    stage1_native_emit_mov_r64_deref(b, 9, 8)
    stage1_native_emit_alu64_imm8(b, 0, 8, 8)
    stage1_native_emit_mov_rr(b, 10, 8)
    stage1_native_emit_alu_rr(b, 0x01, 10, 9)
    stage1_native_emit_mov_rr(b, 11, 8)
    stage1_native_emit_alu_rr(b, 0x31, 0, 0)
    stage1_native_define_internal_label(b, count_loop)
    stage1_native_emit_alu_rr(b, 0x39, 11, 10)
    stage1_native_emit_jcc_to(b, 0x3, count_done)
    stage1_native_emit_movzx_byte_base_disp(b, 1, 11, 0)
    stage1_native_emit_alu32_imm32(b, 4, 1, 0xC0)
    stage1_native_emit_alu32_imm32(b, 7, 1, 0x80)
    stage1_native_emit_jcc_to(b, 0x4, count_skip)
    stage1_native_emit_alu64_imm8(b, 0, 0, 1)
    stage1_native_define_internal_label(b, count_skip)
    stage1_native_emit_alu64_imm8(b, 0, 11, 1)
    stage1_native_emit_jmp_to(b, count_loop)
    stage1_native_define_internal_label(b, count_done)
    // [rbp-40] = total
    stage1_native_emit_rbp_mem(b, 0x89, 0, -40)
    // start > total -> trap
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -16)
    stage1_native_emit_alu_rr(b, 0x39, 1, 0)
    stage1_native_emit_jcc_to(b, 0x7, trap)
    // compute exclusive end in [rbp-24]
    stage1_native_emit_rbp_mem(b, 0x8B, 2, -32)
    stage1_native_emit_alu_rr(b, 0x85, 2, 2)
    stage1_native_emit_jcc_to(b, 0x4, kind_none)
    // e = stop; e < 0 -> trap
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -24)
    stage1_native_emit_alu_rr(b, 0x85, 8, 8)
    stage1_native_emit_jcc_to(b, 0x8, trap)
    stage1_native_emit_rbp_mem(b, 0x8B, 9, -40)
    // kind == 1 -> until; else must be 2 (through)
    stage1_native_emit_alu64_imm8(b, 7, 2, 1)
    stage1_native_emit_jcc_to(b, 0x5, kind_through)
    // until: e > total -> trap
    stage1_native_emit_alu_rr(b, 0x39, 8, 9)
    stage1_native_emit_jcc_to(b, 0x7, trap)
    // e < start -> trap
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -16)
    stage1_native_emit_alu_rr(b, 0x39, 8, 1)
    stage1_native_emit_jcc_to(b, 0x2, trap)
    stage1_native_emit_rbp_mem(b, 0x89, 8, -24)
    stage1_native_emit_jmp_to(b, end_done)
    stage1_native_define_internal_label(b, kind_through)
    stage1_native_emit_alu64_imm8(b, 7, 2, 2)
    stage1_native_emit_jcc_to(b, 0x5, trap)
    // through: e >= total -> trap
    stage1_native_emit_alu_rr(b, 0x39, 8, 9)
    stage1_native_emit_jcc_to(b, 0x3, trap)
    // e < start -> trap
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -16)
    stage1_native_emit_alu_rr(b, 0x39, 8, 1)
    stage1_native_emit_jcc_to(b, 0x2, trap)
    stage1_native_emit_alu64_imm8(b, 0, 8, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 8, -24)
    stage1_native_emit_jmp_to(b, end_done)
    stage1_native_define_internal_label(b, kind_none)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -24)
    stage1_native_define_internal_label(b, end_done)
    // byte offsets b0 -> [rbp-48], b1 -> [rbp-56]
    stage1_native_emit_utf8_offset(b, -8, -16, -48)
    stage1_native_emit_utf8_offset(b, -8, -24, -56)
    // b0 > b1 -> trap
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -48)
    stage1_native_emit_rbp_mem(b, 0x8B, 9, -56)
    stage1_native_emit_alu_rr(b, 0x39, 8, 9)
    stage1_native_emit_jcc_to(b, 0x7, trap)
    // byte_len = b1 - b0; size = byte_len + 8; call alloc
    stage1_native_emit_mov_rr(b, 2, 9)
    stage1_native_emit_alu_rr(b, 0x29, 2, 8)
    stage1_native_emit_mov_rr(b, 0, 2)
    stage1_native_emit_alu64_imm8(b, 0, 0, 8)
    stage1_native_emit_jcc_to(b, 0x2, trap)
    stage1_native_emit_mov_rr(b, stage1_native_param_reg(target, 0), 0)
    let off_alloc = stage1_native_emit_call_placeholder(b)
    b.nb_calls.push(Stage1NativeCallSite(
        nc_offset: off_alloc,
        nc_next: off_alloc + 4,
        nc_target: STAGE1_NATIVE_HEAP_ALLOC_HELPER,
        nc_resolved: Option.none))
    // rax = new pointer; write header len = b1 - b0
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -56)
    stage1_native_emit_rbp_mem(b, 0x8B, 2, -48)
    stage1_native_emit_alu_rr(b, 0x29, 1, 2)
    stage1_native_emit_store_r64_deref(b, 0, 1)
    // copy bytes: r8 = obj + 8 + b0, r9 = new + 8, r10 = b1 - b0
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -8)
    stage1_native_emit_alu64_imm8(b, 0, 8, 8)
    stage1_native_emit_rbp_mem(b, 0x8B, 11, -48)
    stage1_native_emit_alu_rr(b, 0x01, 8, 11)
    stage1_native_emit_mov_rr(b, 9, 0)
    stage1_native_emit_alu64_imm8(b, 0, 9, 8)
    stage1_native_emit_rbp_mem(b, 0x8B, 10, -56)
    stage1_native_emit_rbp_mem(b, 0x8B, 11, -48)
    stage1_native_emit_alu_rr(b, 0x29, 10, 11)
    stage1_native_define_internal_label(b, copy_loop)
    stage1_native_emit_alu_rr(b, 0x85, 10, 10)
    stage1_native_emit_jcc_to(b, 0x4, copy_done)
    stage1_native_emit_movzx_byte_base_disp(b, 11, 8, 0)
    stage1_native_emit_store_byte_base(b, 9, 11)
    stage1_native_emit_alu64_imm8(b, 0, 8, 1)
    stage1_native_emit_alu64_imm8(b, 0, 9, 1)
    stage1_native_emit_alu64_imm8(b, 5, 10, 1)
    stage1_native_emit_jmp_to(b, copy_loop)
    stage1_native_define_internal_label(b, copy_done)
    stage1_native_emit_epilogue(b)
    stage1_native_define_internal_label(b, trap)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x0B)
    stage1_native_emit_u8(b, 0x31)
    stage1_native_emit_u8(b, 0xC0)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}


// Emits a tiny helper to append one immediate byte through rdi and advance it.
function stage1_native_emit_putc_imm(mutable b: Stage1NativeBuilder, code: integer) {
    stage1_native_emit_mov_r32_imm32(b, 11, code)
    stage1_native_emit_store_byte_base(b, 7, 11)
    stage1_native_emit_alu64_imm8(b, 0, 7, 1)
}

function stage1_native_emit_putc_reg(mutable b: Stage1NativeBuilder, reg: integer) {
    stage1_native_emit_alu64_imm8(b, 0, reg, 48)
    stage1_native_emit_store_byte_base(b, 7, reg)
    stage1_native_emit_alu64_imm8(b, 0, 7, 1)
}

function stage1_native_emit_add_imm64(mutable b: Stage1NativeBuilder, reg: integer, value: integer) {
    if value >= -128 and value <= 127 then {
        stage1_native_emit_alu64_imm8(b, 0, reg, value)
    } else if reg == 11 then {
        stage1_native_emit_mov_r_imm64(b, 10, value)
        stage1_native_emit_alu_rr(b, 0x01, reg, 10)
    } else {
        stage1_native_emit_mov_r_imm64(b, 11, value)
        stage1_native_emit_alu_rr(b, 0x01, reg, 11)
    }
}

function stage1_native_emit_load_f64_const(mutable b: Stage1NativeBuilder, xmm: integer, bits: integer) {
    stage1_native_emit_mov_r_imm64(b, 11, bits)
    stage1_native_emit_movq_xmm_gpr(b, xmm, 11)
}

function stage1_native_emit_cvttsd2si_rax_xmm0(mutable b: Stage1NativeBuilder) {
    stage1_native_emit_u8(b, 0xF2)
    stage1_native_emit_rex(b, true, false, false, false)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x2C)
    stage1_native_emit_modrm(b, 3, 0, 0)
}

function stage1_native_emit_div_rax_by_reg(mutable b: Stage1NativeBuilder, reg: integer) {
    stage1_native_emit_rex(b, true, false, false, reg >= 8)
    stage1_native_emit_u8(b, 0xF7)
    stage1_native_emit_modrm(b, 3, 6, reg)
}

// Emits a copy loop: rsi = source, rdi = dest, rcx = count.
function stage1_native_emit_copy_loop(mutable b: Stage1NativeBuilder) {
    let lp = stage1_native_new_internal_label(b)
    let done = stage1_native_new_internal_label(b)
    stage1_native_define_internal_label(b, lp)
    stage1_native_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_emit_jcc_to(b, 0x4, done)
    stage1_native_emit_movzx_byte_base_disp(b, 11, 6, 0)
    stage1_native_emit_store_byte_base(b, 7, 11)
    stage1_native_emit_alu64_imm8(b, 0, 6, 1)
    stage1_native_emit_alu64_imm8(b, 0, 7, 1)
    stage1_native_emit_alu64_imm8(b, 5, 1, 1)
    stage1_native_emit_jmp_to(b, lp)
    stage1_native_define_internal_label(b, done)
}

// __x_native_i64_to_string(value: i64) -> *NativeString
function stage1_native_build_i64_to_string_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_I64_TO_STRING_HELPER, target)
    let lp = stage1_native_new_internal_label(b)
    let after = stage1_native_new_internal_label(b)
    let not_neg = stage1_native_new_internal_label(b)
    let no_sign = stage1_native_new_internal_label(b)
    stage1_native_emit_prologue(b, 96)
    stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, 0))
    stage1_native_emit_rbp_mem(b, 0x89, 0, -8)
    stage1_native_emit_mov_r32_imm32(b, 0, 0)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -16)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -8)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x9, not_neg)
    stage1_native_emit_mov_r32_imm32(b, 11, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -16)
    stage1_native_emit_unary_f7(b, 3, 0)
    stage1_native_define_internal_label(b, not_neg)
    // rsi = end pointer rbp - 48 (digits grow downward from here)
    stage1_native_emit_mov_rr(b, 6, 5)
    stage1_native_emit_alu64_imm8(b, 0, 6, -48)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x5, lp)
    stage1_native_emit_alu64_imm8(b, 0, 6, -1)
    stage1_native_emit_mov_r32_imm32(b, 2, 48)
    stage1_native_emit_store_byte_base(b, 6, 2)
    stage1_native_emit_jmp_to(b, after)
    stage1_native_define_internal_label(b, lp)
    stage1_native_emit_alu_rr(b, 0x31, 2, 2)
    stage1_native_emit_mov_r32_imm32(b, 1, 10)
    stage1_native_emit_u8(b, 0x48)
    stage1_native_emit_u8(b, 0xF7)
    stage1_native_emit_u8(b, 0xF1)
    stage1_native_emit_alu64_imm8(b, 0, 2, 48)
    stage1_native_emit_alu64_imm8(b, 0, 6, -1)
    stage1_native_emit_store_byte_base(b, 6, 2)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x5, lp)
    stage1_native_define_internal_label(b, after)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -16)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x4, no_sign)
    stage1_native_emit_alu64_imm8(b, 0, 6, -1)
    stage1_native_emit_mov_r32_imm32(b, 2, 45)
    stage1_native_emit_store_byte_base(b, 6, 2)
    stage1_native_define_internal_label(b, no_sign)
    stage1_native_emit_rbp_mem(b, 0x89, 6, -24)
    // len = (rbp - 48) - start
    stage1_native_emit_mov_rr(b, 10, 5)
    stage1_native_emit_alu64_imm8(b, 0, 10, -48)
    stage1_native_emit_mov_rr(b, 0, 10)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -24)
    stage1_native_emit_alu_rr(b, 0x29, 0, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -40)
    stage1_native_emit_alu64_imm8(b, 0, 0, 8)
    stage1_native_emit_mov_rr(b, stage1_native_param_reg(target, 0), 0)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_HEAP_ALLOC_HELPER)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -40)
    stage1_native_emit_store_r64_deref(b, 0, 1)
    stage1_native_emit_rbp_mem(b, 0x8B, 6, -24)
    stage1_native_emit_mov_rr(b, 7, 0)
    stage1_native_emit_alu64_imm8(b, 0, 7, 8)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -40)
    stage1_native_emit_copy_loop(b)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// __x_native_bool_to_string(value: i64) -> *NativeString
function stage1_native_build_bool_to_string_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_BOOL_TO_STRING_HELPER, target)
    let false_lbl = stage1_native_new_internal_label(b)
    let alloc_lbl = stage1_native_new_internal_label(b)
    let true_lbl = stage1_native_new_internal_label(b)
    stage1_native_emit_prologue(b, 48)
    stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, 0))
    stage1_native_emit_rbp_mem(b, 0x89, 0, -8)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x4, false_lbl)
    stage1_native_define_internal_label(b, true_lbl)
    stage1_native_emit_mov_r32_imm32(b, 11, 0x65757274)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -16)
    stage1_native_emit_mov_r32_imm32(b, 11, 4)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -24)
    stage1_native_emit_jmp_to(b, alloc_lbl)
    stage1_native_define_internal_label(b, false_lbl)
    stage1_native_emit_mov_r32_imm32(b, 11, 0x736C6166)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -16)
    stage1_native_emit_mov_r32_imm32(b, 11, 101)
    stage1_native_emit_store_byte_rbp_disp(b, -12, 11)
    stage1_native_emit_mov_r32_imm32(b, 11, 5)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -24)
    stage1_native_define_internal_label(b, alloc_lbl)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -24)
    stage1_native_emit_alu64_imm8(b, 0, 0, 8)
    stage1_native_emit_mov_rr(b, stage1_native_param_reg(target, 0), 0)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_HEAP_ALLOC_HELPER)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -24)
    stage1_native_emit_store_r64_deref(b, 0, 1)
    stage1_native_emit_mov_rr(b, 6, 5)
    stage1_native_emit_alu64_imm8(b, 0, 6, -16)
    stage1_native_emit_mov_rr(b, 7, 0)
    stage1_native_emit_alu64_imm8(b, 0, 7, 8)
    stage1_native_emit_copy_loop(b)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// __x_native_char_to_string(cp: i64) -> *NativeString
function stage1_native_build_char_to_string_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_CHAR_TO_STRING_HELPER, target)
    let repl = stage1_native_new_internal_label(b)
    let not_sur = stage1_native_new_internal_label(b)
    let len1 = stage1_native_new_internal_label(b)
    let len2 = stage1_native_new_internal_label(b)
    let len3 = stage1_native_new_internal_label(b)
    let len4 = stage1_native_new_internal_label(b)
    let built = stage1_native_new_internal_label(b)
    stage1_native_emit_prologue(b, 64)
    stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, 0))
    stage1_native_emit_rbp_mem(b, 0x89, 0, -8)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -16)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x8, repl)
    stage1_native_emit_mov_r_imm64(b, 11, 1114111)
    stage1_native_emit_alu_rr(b, 0x39, 0, 11)
    stage1_native_emit_jcc_to(b, 0xF, repl)
    stage1_native_emit_mov_r_imm64(b, 11, 55296)
    stage1_native_emit_alu_rr(b, 0x39, 0, 11)
    stage1_native_emit_jcc_to(b, 0xC, not_sur)
    stage1_native_emit_mov_r_imm64(b, 11, 57343)
    stage1_native_emit_alu_rr(b, 0x39, 0, 11)
    stage1_native_emit_jcc_to(b, 0xE, repl)
    stage1_native_emit_jmp_to(b, not_sur)
    stage1_native_define_internal_label(b, repl)
    stage1_native_emit_mov_r_imm64(b, 0, 65533)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -16)
    stage1_native_define_internal_label(b, not_sur)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -16)
    stage1_native_emit_mov_r32_imm32(b, 1, 128)
    stage1_native_emit_alu_rr(b, 0x39, 0, 1)
    stage1_native_emit_jcc_to(b, 0xC, len1)
    stage1_native_emit_mov_r32_imm32(b, 1, 2048)
    stage1_native_emit_alu_rr(b, 0x39, 0, 1)
    stage1_native_emit_jcc_to(b, 0xC, len2)
    stage1_native_emit_mov_r32_imm32(b, 1, 65536)
    stage1_native_emit_alu_rr(b, 0x39, 0, 1)
    stage1_native_emit_jcc_to(b, 0xC, len3)
    stage1_native_emit_jmp_to(b, len4)
    stage1_native_define_internal_label(b, len1)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -16)
    stage1_native_emit_store_byte_rbp_disp(b, -32, 0)
    stage1_native_emit_mov_r32_imm32(b, 11, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -24)
    stage1_native_emit_jmp_to(b, built)
    stage1_native_define_internal_label(b, len2)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -16)
    stage1_native_emit_mov_rr(b, 2, 0)
    stage1_native_emit_shift64_imm8(b, 5, 2, 6)
    stage1_native_emit_mov_r32_imm32(b, 11, 0xC0)
    stage1_native_emit_alu_rr(b, 0x09, 2, 11)
    stage1_native_emit_store_byte_rbp_disp(b, -32, 2)
    stage1_native_emit_mov_rr(b, 2, 0)
    stage1_native_emit_mov_r32_imm32(b, 11, 63)
    stage1_native_emit_alu_rr(b, 0x21, 2, 11)
    stage1_native_emit_mov_r32_imm32(b, 11, 0x80)
    stage1_native_emit_alu_rr(b, 0x09, 2, 11)
    stage1_native_emit_store_byte_rbp_disp(b, -31, 2)
    stage1_native_emit_mov_r32_imm32(b, 11, 2)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -24)
    stage1_native_emit_jmp_to(b, built)
    stage1_native_define_internal_label(b, len3)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -16)
    stage1_native_emit_mov_rr(b, 2, 0)
    stage1_native_emit_shift64_imm8(b, 5, 2, 12)
    stage1_native_emit_mov_r32_imm32(b, 11, 0xE0)
    stage1_native_emit_alu_rr(b, 0x09, 2, 11)
    stage1_native_emit_store_byte_rbp_disp(b, -32, 2)
    stage1_native_emit_mov_rr(b, 2, 0)
    stage1_native_emit_shift64_imm8(b, 5, 2, 6)
    stage1_native_emit_mov_r32_imm32(b, 11, 63)
    stage1_native_emit_alu_rr(b, 0x21, 2, 11)
    stage1_native_emit_mov_r32_imm32(b, 11, 0x80)
    stage1_native_emit_alu_rr(b, 0x09, 2, 11)
    stage1_native_emit_store_byte_rbp_disp(b, -31, 2)
    stage1_native_emit_mov_rr(b, 2, 0)
    stage1_native_emit_mov_r32_imm32(b, 11, 63)
    stage1_native_emit_alu_rr(b, 0x21, 2, 11)
    stage1_native_emit_mov_r32_imm32(b, 11, 0x80)
    stage1_native_emit_alu_rr(b, 0x09, 2, 11)
    stage1_native_emit_store_byte_rbp_disp(b, -30, 2)
    stage1_native_emit_mov_r32_imm32(b, 11, 3)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -24)
    stage1_native_emit_jmp_to(b, built)
    stage1_native_define_internal_label(b, len4)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -16)
    stage1_native_emit_mov_rr(b, 2, 0)
    stage1_native_emit_shift64_imm8(b, 5, 2, 18)
    stage1_native_emit_mov_r32_imm32(b, 11, 0xF0)
    stage1_native_emit_alu_rr(b, 0x09, 2, 11)
    stage1_native_emit_store_byte_rbp_disp(b, -32, 2)
    stage1_native_emit_mov_rr(b, 2, 0)
    stage1_native_emit_shift64_imm8(b, 5, 2, 12)
    stage1_native_emit_mov_r32_imm32(b, 11, 63)
    stage1_native_emit_alu_rr(b, 0x21, 2, 11)
    stage1_native_emit_mov_r32_imm32(b, 11, 0x80)
    stage1_native_emit_alu_rr(b, 0x09, 2, 11)
    stage1_native_emit_store_byte_rbp_disp(b, -31, 2)
    stage1_native_emit_mov_rr(b, 2, 0)
    stage1_native_emit_shift64_imm8(b, 5, 2, 6)
    stage1_native_emit_mov_r32_imm32(b, 11, 63)
    stage1_native_emit_alu_rr(b, 0x21, 2, 11)
    stage1_native_emit_mov_r32_imm32(b, 11, 0x80)
    stage1_native_emit_alu_rr(b, 0x09, 2, 11)
    stage1_native_emit_store_byte_rbp_disp(b, -30, 2)
    stage1_native_emit_mov_rr(b, 2, 0)
    stage1_native_emit_mov_r32_imm32(b, 11, 63)
    stage1_native_emit_alu_rr(b, 0x21, 2, 11)
    stage1_native_emit_mov_r32_imm32(b, 11, 0x80)
    stage1_native_emit_alu_rr(b, 0x09, 2, 11)
    stage1_native_emit_store_byte_rbp_disp(b, -29, 2)
    stage1_native_emit_mov_r32_imm32(b, 11, 4)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -24)
    stage1_native_define_internal_label(b, built)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -24)
    stage1_native_emit_alu64_imm8(b, 0, 0, 8)
    stage1_native_emit_mov_rr(b, stage1_native_param_reg(target, 0), 0)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_HEAP_ALLOC_HELPER)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -24)
    stage1_native_emit_store_r64_deref(b, 0, 1)
    stage1_native_emit_mov_rr(b, 6, 5)
    stage1_native_emit_alu64_imm8(b, 0, 6, -32)
    stage1_native_emit_mov_rr(b, 7, 0)
    stage1_native_emit_alu64_imm8(b, 0, 7, 8)
    stage1_native_emit_copy_loop(b)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// __x_native_list_new(cap: i64) -> header ptr  { len=0, cap, data }
function stage1_native_build_list_new_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_LIST_NEW_HELPER, target)
    stage1_native_emit_prologue(b, 64)
    stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, 0))
    stage1_native_emit_alu64_imm8(b, 7, 0, 1)
    let cap_ok = stage1_native_new_internal_label(b)
    stage1_native_emit_jcc_to(b, 0xD, cap_ok)
    stage1_native_emit_mov_r32_imm32(b, 0, 1)
    stage1_native_define_internal_label(b, cap_ok)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -8)
    stage1_native_emit_mov_rr(b, stage1_native_param_reg(target, 0), 0)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_GC_ALLOC_REFS_HELPER)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -16)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -8)
    stage1_native_emit_mov_rr(b, stage1_native_param_reg(target, 0), 0)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_GC_ALLOC_REFS_HELPER)
    stage1_native_emit_rbp_mem(b, 0x8B, 10, -16)
    stage1_native_emit_alu_rr(b, 0x31, 11, 11)
    stage1_native_emit_store_r64_base_disp(b, 10, 0, 11)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -8)
    stage1_native_emit_store_r64_base_disp(b, 10, 8, 1)
    stage1_native_emit_store_r64_base_disp(b, 10, 16, 0)
    stage1_native_emit_mov_rr(b, 0, 10)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// __x_native_list_get(list: ptr, idx: i64) -> value
function stage1_native_build_list_get_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_LIST_GET_HELPER, target)
    let trap = stage1_native_new_internal_label(b)
    let ok = stage1_native_new_internal_label(b)
    stage1_native_emit_prologue(b, 0)
    stage1_native_emit_mov_rr(b, 10, stage1_native_param_reg(target, 0))
    stage1_native_emit_mov_rr(b, 1, stage1_native_param_reg(target, 1))
    stage1_native_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_emit_jcc_to(b, 0x8, trap)
    stage1_native_emit_mov_r64_base_disp(b, 2, 10, 0)
    stage1_native_emit_alu_rr(b, 0x39, 1, 2)
    stage1_native_emit_jcc_to(b, 0xC, ok)
    stage1_native_define_internal_label(b, trap)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x0B)
    stage1_native_emit_alu_rr(b, 0x31, 0, 0)
    stage1_native_emit_epilogue(b)
    stage1_native_define_internal_label(b, ok)
    stage1_native_emit_mov_r64_base_disp(b, 11, 10, 16)
    stage1_native_emit_mov_rr(b, 0, 1)
    stage1_native_emit_shift64_imm8(b, 4, 0, 3)
    stage1_native_emit_alu_rr(b, 0x01, 11, 0)
    stage1_native_emit_mov_r64_deref(b, 0, 11)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// __x_native_list_set(list: ptr, idx: i64, val: i64) -> void
function stage1_native_build_list_set_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_LIST_SET_HELPER, target)
    let trap = stage1_native_new_internal_label(b)
    let ok = stage1_native_new_internal_label(b)
    stage1_native_emit_prologue(b, 0)
    stage1_native_emit_mov_rr(b, 10, stage1_native_param_reg(target, 0))
    stage1_native_emit_mov_rr(b, 1, stage1_native_param_reg(target, 1))
    stage1_native_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_emit_jcc_to(b, 0x8, trap)
    stage1_native_emit_mov_r64_base_disp(b, 2, 10, 0)
    stage1_native_emit_alu_rr(b, 0x39, 1, 2)
    stage1_native_emit_jcc_to(b, 0xC, ok)
    stage1_native_define_internal_label(b, trap)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x0B)
    stage1_native_emit_epilogue(b)
    stage1_native_define_internal_label(b, ok)
    stage1_native_emit_mov_r64_base_disp(b, 11, 10, 16)
    stage1_native_emit_mov_rr(b, 0, 1)
    stage1_native_emit_shift64_imm8(b, 4, 0, 3)
    stage1_native_emit_alu_rr(b, 0x01, 11, 0)
    stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, 2))
    stage1_native_emit_store_r64_deref(b, 11, 0)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// __x_native_list_slice(list, start, stop, kind) -> new list
function stage1_native_build_list_slice_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_LIST_SLICE_HELPER, target)
    let trap = stage1_native_new_internal_label(b)
    let kind_none = stage1_native_new_internal_label(b)
    let kind_through = stage1_native_new_internal_label(b)
    let end_done = stage1_native_new_internal_label(b)
    let copy_loop = stage1_native_new_internal_label(b)
    let copy_done = stage1_native_new_internal_label(b)
    stage1_native_emit_prologue(b, 96)
    let mutable ai = 0
    while ai < 4 {
        stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, ai))
        stage1_native_emit_rbp_mem(b, 0x89, 0, -8 * (ai + 1))
        ai += 1
    }
    // list at -8, start -16, stop -24, kind -32
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -16)
    stage1_native_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_emit_jcc_to(b, 0x8, trap)
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -8)
    stage1_native_emit_mov_r64_deref(b, 9, 8)
    // start <= len
    stage1_native_emit_alu_rr(b, 0x39, 1, 9)
    stage1_native_emit_jcc_to(b, 0x7, trap)
    // kind == 0 -> end = len
    stage1_native_emit_rbp_mem(b, 0x8B, 2, -32)
    stage1_native_emit_alu_rr(b, 0x85, 2, 2)
    stage1_native_emit_jcc_to(b, 0x4, kind_none)
    // stop must be >=0
    stage1_native_emit_rbp_mem(b, 0x8B, 10, -24)
    stage1_native_emit_alu_rr(b, 0x85, 10, 10)
    stage1_native_emit_jcc_to(b, 0x8, trap)
    // kind == 1 until else must be 2
    stage1_native_emit_alu64_imm8(b, 7, 2, 1)
    stage1_native_emit_jcc_to(b, 0x5, kind_through)
    // until: stop <= len, stop >= start
    stage1_native_emit_alu_rr(b, 0x39, 10, 9)
    stage1_native_emit_jcc_to(b, 0x7, trap)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -16)
    stage1_native_emit_alu_rr(b, 0x39, 10, 1)
    stage1_native_emit_jcc_to(b, 0x2, trap)
    stage1_native_emit_rbp_mem(b, 0x89, 10, -24)
    stage1_native_emit_jmp_to(b, end_done)
    stage1_native_define_internal_label(b, kind_through)
    stage1_native_emit_alu64_imm8(b, 7, 2, 2)
    stage1_native_emit_jcc_to(b, 0x5, trap)
    // through: stop < len, stop >= start, end = stop + 1
    stage1_native_emit_alu_rr(b, 0x39, 10, 9)
    stage1_native_emit_jcc_to(b, 0x3, trap)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -16)
    stage1_native_emit_alu_rr(b, 0x39, 10, 1)
    stage1_native_emit_jcc_to(b, 0x2, trap)
    stage1_native_emit_alu64_imm8(b, 0, 10, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 10, -24)
    stage1_native_emit_jmp_to(b, end_done)
    stage1_native_define_internal_label(b, kind_none)
    stage1_native_emit_rbp_mem(b, 0x89, 9, -24)
    stage1_native_define_internal_label(b, end_done)
    // count = end - start
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -24)
    stage1_native_emit_rbp_mem(b, 0x8B, 9, -16)
    stage1_native_emit_alu_rr(b, 0x29, 8, 9)
    stage1_native_emit_rbp_mem(b, 0x89, 8, -40)
    // call list_new(count)
    stage1_native_emit_mov_rr(b, stage1_native_param_reg(target, 0), 8)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_LIST_NEW_HELPER)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -48)
    // copy words: old list -8, old data; new list -48, new data
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -8)
    stage1_native_emit_mov_r64_base_disp(b, 8, 8, 16)
    stage1_native_emit_rbp_mem(b, 0x8B, 9, -16)
    stage1_native_emit_shift64_imm8(b, 4, 9, 3)
    stage1_native_emit_alu_rr(b, 0x01, 8, 9)
    stage1_native_emit_rbp_mem(b, 0x8B, 10, -48)
    stage1_native_emit_mov_r64_base_disp(b, 10, 10, 16)
    stage1_native_emit_mov_rr(b, 1, 0)
    stage1_native_emit_alu_rr(b, 0x31, 1, 1)
    stage1_native_define_internal_label(b, copy_loop)
    stage1_native_emit_rbp_mem(b, 0x8B, 11, -40)
    stage1_native_emit_alu_rr(b, 0x39, 1, 11)
    stage1_native_emit_jcc_to(b, 0xD, copy_done)
    stage1_native_emit_mov_rr(b, 0, 1)
    stage1_native_emit_shift64_imm8(b, 4, 0, 3)
    stage1_native_emit_mov_rr(b, 2, 8)
    stage1_native_emit_alu_rr(b, 0x01, 2, 0)
    stage1_native_emit_mov_r64_deref(b, 11, 2)
    stage1_native_emit_mov_rr(b, 2, 10)
    stage1_native_emit_alu_rr(b, 0x01, 2, 0)
    stage1_native_emit_store_r64_deref(b, 2, 11)
    stage1_native_emit_alu64_imm8(b, 0, 1, 1)
    stage1_native_emit_jmp_to(b, copy_loop)
    stage1_native_define_internal_label(b, copy_done)
    stage1_native_emit_rbp_mem(b, 0x8B, 10, -48)
    stage1_native_emit_rbp_mem(b, 0x8B, 11, -40)
    stage1_native_emit_store_r64_base_disp(b, 10, 0, 11)
    stage1_native_emit_mov_rr(b, 0, 10)
    stage1_native_emit_epilogue(b)
    stage1_native_define_internal_label(b, trap)
    stage1_native_emit_u8(b, 0x0F)
    stage1_native_emit_u8(b, 0x0B)
    stage1_native_emit_alu_rr(b, 0x31, 0, 0)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// __x_native_builder_new() -> header ptr { len=0, cap=32, data }
function stage1_native_build_builder_new_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_BUILDER_NEW_HELPER, target)
    stage1_native_emit_prologue(b, 48)
    stage1_native_emit_mov_r32_imm32(b, stage1_native_param_reg(target, 0), 3)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_GC_ALLOC_REFS_HELPER)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -8)
    stage1_native_emit_mov_r32_imm32(b, stage1_native_param_reg(target, 0), 32)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_HEAP_ALLOC_HELPER)
    stage1_native_emit_rbp_mem(b, 0x8B, 10, -8)
    stage1_native_emit_alu_rr(b, 0x31, 11, 11)
    stage1_native_emit_store_r64_base_disp(b, 10, 0, 11)
    stage1_native_emit_mov_r32_imm32(b, 1, 32)
    stage1_native_emit_store_r64_base_disp(b, 10, 8, 1)
    stage1_native_emit_store_r64_base_disp(b, 10, 16, 0)
    stage1_native_emit_mov_rr(b, 0, 10)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// __x_native_builder_append_str(builder: ptr, str: ptr) -> void
function stage1_native_build_builder_append_str_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_BUILDER_APPEND_STR_HELPER, target)
    let grow_loop = stage1_native_new_internal_label(b)
    let grow_done = stage1_native_new_internal_label(b)
    let copy_loop = stage1_native_new_internal_label(b)
    let copy_done = stage1_native_new_internal_label(b)
    let copy2_loop = stage1_native_new_internal_label(b)
    let copy2_done = stage1_native_new_internal_label(b)
    let alloc_ok = stage1_native_new_internal_label(b)
    stage1_native_emit_prologue(b, 96)
    // -8 builder, -16 str, -24 slen, -32 blen, -40 need, -48 cap, -56 newdata
    stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, 0))
    stage1_native_emit_rbp_mem(b, 0x89, 0, -8)
    stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, 1))
    stage1_native_emit_rbp_mem(b, 0x89, 0, -16)
    stage1_native_emit_mov_r64_deref(b, 1, 0)
    stage1_native_emit_rbp_mem(b, 0x89, 1, -24)
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -8)
    stage1_native_emit_mov_r64_deref(b, 9, 8)
    stage1_native_emit_rbp_mem(b, 0x89, 9, -32)
    stage1_native_emit_mov_rr(b, 10, 9)
    stage1_native_emit_alu_rr(b, 0x01, 10, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 10, -40)
    stage1_native_emit_mov_r64_base_disp(b, 11, 8, 8)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -48)
    stage1_native_emit_alu64_imm8(b, 0, 10, 1)
    stage1_native_emit_alu_rr(b, 0x39, 10, 11)
    stage1_native_emit_jcc_to(b, 0xE, grow_done)
    stage1_native_define_internal_label(b, grow_loop)
    stage1_native_emit_alu64_imm8(b, 0, 11, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -48)
    stage1_native_emit_alu_rr(b, 0x39, 10, 11)
    stage1_native_emit_jcc_to(b, 0xF, grow_loop)
    stage1_native_emit_mov_rr(b, stage1_native_param_reg(target, 0), 11)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_HEAP_ALLOC_HELPER)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -56)
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -8)
    stage1_native_emit_mov_r64_base_disp(b, 6, 8, 16)
    stage1_native_emit_rbp_mem(b, 0x8B, 7, -56)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -32)
    stage1_native_define_internal_label(b, copy_loop)
    stage1_native_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_emit_jcc_to(b, 0x4, copy_done)
    stage1_native_emit_movzx_byte_base_disp(b, 11, 6, 0)
    stage1_native_emit_store_byte_base(b, 7, 11)
    stage1_native_emit_alu64_imm8(b, 0, 6, 1)
    stage1_native_emit_alu64_imm8(b, 0, 7, 1)
    stage1_native_emit_alu64_imm8(b, 5, 1, 1)
    stage1_native_emit_jmp_to(b, copy_loop)
    stage1_native_define_internal_label(b, copy_done)
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -8)
    stage1_native_emit_rbp_mem(b, 0x8B, 11, -48)
    stage1_native_emit_store_r64_base_disp(b, 8, 8, 11)
    stage1_native_emit_rbp_mem(b, 0x8B, 11, -56)
    stage1_native_emit_store_r64_base_disp(b, 8, 16, 11)
    stage1_native_define_internal_label(b, grow_done)
    // copy source string bytes to builder data + blen
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -8)
    stage1_native_emit_mov_r64_base_disp(b, 7, 8, 16)
    stage1_native_emit_rbp_mem(b, 0x8B, 9, -32)
    stage1_native_emit_alu_rr(b, 0x01, 7, 9)
    stage1_native_emit_rbp_mem(b, 0x8B, 6, -16)
    stage1_native_emit_alu64_imm8(b, 0, 6, 8)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -24)
    stage1_native_define_internal_label(b, copy2_loop)
    stage1_native_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_emit_jcc_to(b, 0x4, copy2_done)
    stage1_native_emit_movzx_byte_base_disp(b, 11, 6, 0)
    stage1_native_emit_store_byte_base(b, 7, 11)
    stage1_native_emit_alu64_imm8(b, 0, 6, 1)
    stage1_native_emit_alu64_imm8(b, 0, 7, 1)
    stage1_native_emit_alu64_imm8(b, 5, 1, 1)
    stage1_native_emit_jmp_to(b, copy2_loop)
    stage1_native_define_internal_label(b, copy2_done)
    stage1_native_emit_rbp_mem(b, 0x8B, 8, -8)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -40)
    stage1_native_emit_store_r64_base_disp(b, 8, 0, 1)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// __x_native_builder_append_byte(builder: ptr, byte: i64) -> void
function stage1_native_build_builder_append_byte_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_BUILDER_APPEND_BYTE_HELPER, target)
    stage1_native_emit_prologue(b, 32)
    stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, 0))
    stage1_native_emit_rbp_mem(b, 0x89, 0, -24)
    stage1_native_emit_mov_r32_imm32(b, 11, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -16)
    stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, 1))
    stage1_native_emit_store_byte_rbp_disp(b, -8, 0)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -24)
    stage1_native_emit_mov_rr(b, stage1_native_param_reg(target, 0), 1)
    // arg1 = ptr rbp-16
    stage1_native_emit_mov_rr(b, 6, 5)
    stage1_native_emit_alu64_imm8(b, 0, 6, -16)
    stage1_native_emit_mov_rr(b, stage1_native_param_reg(target, 1), 6)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_BUILDER_APPEND_STR_HELPER)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// __x_native_builder_clear(builder: ptr) -> void
function stage1_native_build_builder_clear_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_BUILDER_CLEAR_HELPER, target)
    stage1_native_emit_prologue(b, 0)
    stage1_native_emit_mov_rr(b, 10, stage1_native_param_reg(target, 0))
    stage1_native_emit_alu_rr(b, 0x31, 11, 11)
    stage1_native_emit_store_r64_deref(b, 10, 11)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// __x_native_builder_to_string(builder: ptr) -> *NativeString
function stage1_native_build_builder_to_string_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_BUILDER_TO_STRING_HELPER, target)
    stage1_native_emit_prologue(b, 64)
    stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, 0))
    stage1_native_emit_rbp_mem(b, 0x89, 0, -16)
    stage1_native_emit_mov_r64_deref(b, 1, 0)
    stage1_native_emit_rbp_mem(b, 0x89, 1, -8)
    stage1_native_emit_mov_rr(b, 0, 1)
    stage1_native_emit_alu64_imm8(b, 0, 0, 8)
    stage1_native_emit_mov_rr(b, stage1_native_param_reg(target, 0), 0)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_HEAP_ALLOC_HELPER)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -8)
    stage1_native_emit_store_r64_deref(b, 0, 1)
    stage1_native_emit_rbp_mem(b, 0x8B, 10, -16)
    stage1_native_emit_mov_r64_base_disp(b, 6, 10, 16)
    stage1_native_emit_mov_rr(b, 7, 0)
    stage1_native_emit_alu64_imm8(b, 0, 7, 8)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -8)
    stage1_native_emit_copy_loop(b)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}


// __x_native_float_to_string(bits: i64, digits: i64) -> *NativeString
// digits < 0 selects %.15g-style formatting; digits >= 0 selects fixed
// formatting with that many fractional digits.
function stage1_native_build_float_to_string_helper(target: Stage1NativeTarget) -> Stage1NativeHelper {
    let mutable b = stage1_native_helper_builder(STAGE1_NATIVE_FLOAT_TO_STRING_HELPER, target)
    let nonzero = stage1_native_new_internal_label(b)
    let not_zero = stage1_native_new_internal_label(b)
    let zero_no_sign = stage1_native_new_internal_label(b)
    let gen_no_sign = stage1_native_new_internal_label(b)
    let sci_exp_neg = stage1_native_new_internal_label(b)
    let fixed_no_sign = stage1_native_new_internal_label(b)
    let fixed_d_ok = stage1_native_new_internal_label(b)
    let fixed_d_store = stage1_native_new_internal_label(b)
    let fixed_lbl = stage1_native_new_internal_label(b)
    let norm_loop = stage1_native_new_internal_label(b)
    let norm_div = stage1_native_new_internal_label(b)
    let norm_mul = stage1_native_new_internal_label(b)
    let norm_done = stage1_native_new_internal_label(b)
    let scale_loop = stage1_native_new_internal_label(b)
    let scale_mul = stage1_native_new_internal_label(b)
    let scale_div = stage1_native_new_internal_label(b)
    let scale_done = stage1_native_new_internal_label(b)
    let mant_ok = stage1_native_new_internal_label(b)
    let gen_digits_loop = stage1_native_new_internal_label(b)
    let trim_loop = stage1_native_new_internal_label(b)
    let trim_done = stage1_native_new_internal_label(b)
    let gen_sci = stage1_native_new_internal_label(b)
    let gen_fixed = stage1_native_new_internal_label(b)
    let gen_fixed_pos = stage1_native_new_internal_label(b)
    let gen_fixed_neg = stage1_native_new_internal_label(b)
    let gen_fixed_pos_short = stage1_native_new_internal_label(b)
    let gen_fixed_pos_long = stage1_native_new_internal_label(b)
    let gen_fixed_neg_zeros = stage1_native_new_internal_label(b)
    let gen_fixed_neg_copy = stage1_native_new_internal_label(b)
    let sci_after_d0 = stage1_native_new_internal_label(b)
    let sci_after_digits = stage1_native_new_internal_label(b)
    let sci_after_sign = stage1_native_new_internal_label(b)
    let sci_exp_ge100 = stage1_native_new_internal_label(b)
    let sci_exp_lt10 = stage1_native_new_internal_label(b)
    let sci_exp_two = stage1_native_new_internal_label(b)
    let sci_exp_done = stage1_native_new_internal_label(b)
    let out_done = stage1_native_new_internal_label(b)
    let finish = stage1_native_new_internal_label(b)
    let short_zeros = stage1_native_new_internal_label(b)
    let short_zeros_done = stage1_native_new_internal_label(b)
    let limit_loop = stage1_native_new_internal_label(b)
    let limit_done = stage1_native_new_internal_label(b)
    let frac_ok = stage1_native_new_internal_label(b)
    let fixed_gen_loop = stage1_native_new_internal_label(b)
    let fixed_scale_loop = stage1_native_new_internal_label(b)
    let fixed_scale_done = stage1_native_new_internal_label(b)
    let fixed_no_frac = stage1_native_new_internal_label(b)
    let frac_loop = stage1_native_new_internal_label(b)
    stage1_native_emit_prologue(b, 224)
    // -8 bits, -16 digits, -24 neg, -32 e, -40 len, -48 frac_int,
    // -56 intpart, -64 outlen, -72 scratch
    stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, 0))
    stage1_native_emit_rbp_mem(b, 0x89, 0, -8)
    stage1_native_emit_mov_rr(b, 0, stage1_native_param_reg(target, 1))
    stage1_native_emit_rbp_mem(b, 0x89, 0, -16)
    stage1_native_emit_alu_rr(b, 0x31, 0, 0)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -24)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -8)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x9, nonzero)
    stage1_native_emit_mov_r32_imm32(b, 0, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -24)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -8)
    stage1_native_emit_mov_r_imm64(b, 11, -9223372036854775807 - 1)
    stage1_native_emit_alu_rr(b, 0x31, 0, 11)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -8)
    stage1_native_define_internal_label(b, nonzero)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -8)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x5, not_zero)
    // zero output
    stage1_native_emit_mov_rr(b, 7, 5)
    stage1_native_emit_add_imm64(b, 7, -224)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -24)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x4, zero_no_sign)
    stage1_native_emit_putc_imm(b, 45)
    stage1_native_define_internal_label(b, zero_no_sign)
    stage1_native_emit_putc_imm(b, 48)
    stage1_native_emit_jmp_to(b, out_done)
    stage1_native_define_internal_label(b, not_zero)
    stage1_native_emit_mov_rr(b, 0, 0)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -8)
    stage1_native_emit_movq_xmm_gpr(b, 0, 0)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -16)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x9, fixed_lbl)
    // ---- general %.15g path ----
    stage1_native_emit_alu_rr(b, 0x31, 0, 0)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -32)
    stage1_native_emit_load_f64_const(b, 1, 0x4024000000000000)
    stage1_native_define_internal_label(b, norm_loop)
    stage1_native_emit_ucomisd(b, 0, 1)
    stage1_native_emit_jcc_to(b, 0x3, norm_div)
    stage1_native_emit_load_f64_const(b, 2, 0x3FF0000000000000)
    stage1_native_emit_ucomisd(b, 0, 2)
    stage1_native_emit_jcc_to(b, 0x2, norm_mul)
    stage1_native_emit_jmp_to(b, norm_done)
    stage1_native_define_internal_label(b, norm_div)
    stage1_native_emit_sse_binop(b, 0x5E, 0, 1)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -32)
    stage1_native_emit_alu64_imm8(b, 0, 0, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -32)
    stage1_native_emit_jmp_to(b, norm_loop)
    stage1_native_define_internal_label(b, norm_mul)
    stage1_native_emit_sse_binop(b, 0x59, 0, 1)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -32)
    stage1_native_emit_alu64_imm8(b, 5, 0, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -32)
    stage1_native_emit_jmp_to(b, norm_loop)
    stage1_native_define_internal_label(b, norm_done)
    stage1_native_emit_mov_r32_imm32(b, 0, 14)
    stage1_native_emit_rbp_mem(b, 0x8B, 11, -32)
    stage1_native_emit_alu_rr(b, 0x29, 0, 11)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -72)
    stage1_native_emit_movq_gpr_xmm(b, 11, 0)
    stage1_native_emit_movq_xmm_gpr(b, 2, 11)
    stage1_native_emit_load_f64_const(b, 1, 0x4024000000000000)
    stage1_native_define_internal_label(b, scale_loop)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -72)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x4, scale_done)
    stage1_native_emit_jcc_to(b, 0xF, scale_mul)
    stage1_native_emit_jmp_to(b, scale_div)
    stage1_native_define_internal_label(b, scale_mul)
    stage1_native_emit_sse_binop(b, 0x59, 2, 1)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -72)
    stage1_native_emit_alu64_imm8(b, 5, 0, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -72)
    stage1_native_emit_jmp_to(b, scale_loop)
    stage1_native_define_internal_label(b, scale_div)
    stage1_native_emit_sse_binop(b, 0x5E, 2, 1)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -72)
    stage1_native_emit_alu64_imm8(b, 0, 0, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -72)
    stage1_native_emit_jmp_to(b, scale_loop)
    stage1_native_define_internal_label(b, scale_done)
    stage1_native_emit_movq_gpr_xmm(b, 11, 2)
    stage1_native_emit_movq_xmm_gpr(b, 0, 11)
    stage1_native_emit_load_f64_const(b, 1, 0x3FE0000000000000)
    stage1_native_emit_sse_binop(b, 0x58, 0, 1)
    stage1_native_emit_cvttsd2si_rax_xmm0(b)
    stage1_native_emit_mov_r_imm64(b, 11, 1000000000000000)
    stage1_native_emit_alu_rr(b, 0x39, 0, 11)
    stage1_native_emit_jcc_to(b, 0xC, mant_ok)
    stage1_native_emit_alu_rr(b, 0x31, 2, 2)
    stage1_native_emit_mov_r32_imm32(b, 1, 10)
    stage1_native_emit_div_rax_by_reg(b, 1)
    stage1_native_emit_rbp_mem(b, 0x8B, 11, -32)
    stage1_native_emit_alu64_imm8(b, 0, 11, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -32)
    stage1_native_define_internal_label(b, mant_ok)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -48)
    stage1_native_emit_mov_rr(b, 6, 5)
    stage1_native_emit_add_imm64(b, 6, -129)
    stage1_native_emit_mov_r32_imm32(b, 10, 15)
    stage1_native_emit_mov_r32_imm32(b, 7, 10)
    stage1_native_define_internal_label(b, gen_digits_loop)
    stage1_native_emit_alu_rr(b, 0x31, 2, 2)
    stage1_native_emit_div_rax_by_reg(b, 7)
    stage1_native_emit_alu64_imm8(b, 0, 2, 48)
    stage1_native_emit_alu64_imm8(b, 0, 6, -1)
    stage1_native_emit_store_byte_base(b, 6, 2)
    stage1_native_emit_alu64_imm8(b, 5, 10, 1)
    stage1_native_emit_jcc_to(b, 0x5, gen_digits_loop)
    stage1_native_emit_rbp_mem(b, 0x89, 6, -72)
    stage1_native_emit_mov_r32_imm32(b, 1, 15)
    stage1_native_define_internal_label(b, trim_loop)
    stage1_native_emit_alu64_imm8(b, 7, 1, 1)
    stage1_native_emit_jcc_to(b, 0xE, trim_done)
    stage1_native_emit_mov_rr(b, 11, 6)
    stage1_native_emit_alu_rr(b, 0x01, 11, 1)
    stage1_native_emit_alu64_imm8(b, 0, 11, -1)
    stage1_native_emit_movzx_byte_base_disp(b, 0, 11, 0)
    stage1_native_emit_mov_r32_imm32(b, 10, 48)
    stage1_native_emit_alu_rr(b, 0x39, 0, 10)
    stage1_native_emit_jcc_to(b, 0x5, trim_done)
    stage1_native_emit_alu64_imm8(b, 5, 1, 1)
    stage1_native_emit_jmp_to(b, trim_loop)
    stage1_native_define_internal_label(b, trim_done)
    stage1_native_emit_rbp_mem(b, 0x89, 1, -40)
    stage1_native_emit_mov_rr(b, 7, 5)
    stage1_native_emit_add_imm64(b, 7, -224)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -24)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x4, gen_no_sign)
    stage1_native_emit_putc_imm(b, 45)
    stage1_native_define_internal_label(b, gen_no_sign)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -32)
    stage1_native_emit_mov_r_imm64(b, 11, -4)
    stage1_native_emit_alu_rr(b, 0x39, 0, 11)
    stage1_native_emit_jcc_to(b, 0xC, gen_sci)
    stage1_native_emit_mov_r32_imm32(b, 11, 15)
    stage1_native_emit_alu_rr(b, 0x39, 0, 11)
    stage1_native_emit_jcc_to(b, 0xD, gen_sci)
    stage1_native_emit_jmp_to(b, gen_fixed)
    // scientific
    stage1_native_define_internal_label(b, gen_sci)
    stage1_native_emit_rbp_mem(b, 0x8B, 6, -72)
    stage1_native_emit_movzx_byte_base_disp(b, 11, 6, 0)
    stage1_native_emit_store_byte_base(b, 7, 11)
    stage1_native_emit_alu64_imm8(b, 0, 7, 1)
    stage1_native_emit_alu64_imm8(b, 0, 6, 1)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -40)
    stage1_native_emit_alu64_imm8(b, 7, 1, 1)
    stage1_native_emit_jcc_to(b, 0xE, sci_after_digits)
    stage1_native_emit_putc_imm(b, 46)
    stage1_native_emit_alu64_imm8(b, 5, 1, 1)
    stage1_native_emit_copy_loop(b)
    stage1_native_define_internal_label(b, sci_after_digits)
    stage1_native_emit_putc_imm(b, 101)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -32)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x8, sci_exp_neg)
    stage1_native_emit_putc_imm(b, 43)
    stage1_native_emit_jmp_to(b, sci_after_sign)
    stage1_native_define_internal_label(b, sci_exp_neg)
    stage1_native_emit_unary_f7(b, 3, 0)
    stage1_native_emit_putc_imm(b, 45)
    stage1_native_define_internal_label(b, sci_after_sign)
    stage1_native_emit_mov_r32_imm32(b, 11, 100)
    stage1_native_emit_alu_rr(b, 0x39, 0, 11)
    stage1_native_emit_jcc_to(b, 0xD, sci_exp_ge100)
    stage1_native_emit_mov_r32_imm32(b, 11, 10)
    stage1_native_emit_alu_rr(b, 0x39, 0, 11)
    stage1_native_emit_jcc_to(b, 0xC, sci_exp_lt10)
    stage1_native_emit_alu_rr(b, 0x31, 2, 2)
    stage1_native_emit_mov_r32_imm32(b, 1, 10)
    stage1_native_emit_div_rax_by_reg(b, 1)
    stage1_native_emit_putc_reg(b, 0)
    stage1_native_emit_mov_rr(b, 0, 2)
    stage1_native_emit_putc_reg(b, 0)
    stage1_native_emit_jmp_to(b, sci_exp_done)
    stage1_native_define_internal_label(b, sci_exp_lt10)
    stage1_native_emit_putc_imm(b, 48)
    stage1_native_emit_putc_reg(b, 0)
    stage1_native_emit_jmp_to(b, sci_exp_done)
    stage1_native_define_internal_label(b, sci_exp_ge100)
    stage1_native_emit_alu_rr(b, 0x31, 2, 2)
    stage1_native_emit_mov_r32_imm32(b, 1, 100)
    stage1_native_emit_div_rax_by_reg(b, 1)
    stage1_native_emit_putc_reg(b, 0)
    stage1_native_emit_mov_rr(b, 0, 2)
    stage1_native_emit_alu_rr(b, 0x31, 2, 2)
    stage1_native_emit_mov_r32_imm32(b, 1, 10)
    stage1_native_emit_div_rax_by_reg(b, 1)
    stage1_native_emit_putc_reg(b, 0)
    stage1_native_emit_mov_rr(b, 0, 2)
    stage1_native_emit_putc_reg(b, 0)
    stage1_native_define_internal_label(b, sci_exp_done)
    stage1_native_emit_jmp_to(b, out_done)
    // fixed %.15g
    stage1_native_define_internal_label(b, gen_fixed)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -32)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x8, gen_fixed_neg)
    stage1_native_emit_mov_rr(b, 10, 0)
    stage1_native_emit_alu64_imm8(b, 0, 10, 1)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -40)
    stage1_native_emit_alu_rr(b, 0x39, 1, 10)
    stage1_native_emit_jcc_to(b, 0xE, gen_fixed_pos_short)
    // long
    stage1_native_emit_rbp_mem(b, 0x8B, 6, -72)
    stage1_native_emit_mov_rr(b, 11, 1)
    stage1_native_emit_alu_rr(b, 0x29, 11, 10)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -72)
    stage1_native_emit_mov_rr(b, 1, 10)
    stage1_native_emit_copy_loop(b)
    stage1_native_emit_putc_imm(b, 46)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -72)
    stage1_native_emit_copy_loop(b)
    stage1_native_emit_jmp_to(b, out_done)
    stage1_native_define_internal_label(b, gen_fixed_pos_short)
    stage1_native_emit_rbp_mem(b, 0x8B, 6, -72)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -40)
    stage1_native_emit_mov_rr(b, 11, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -72)
    stage1_native_emit_copy_loop(b)
    stage1_native_emit_rbp_mem(b, 0x8B, 11, -72)
    stage1_native_emit_alu_rr(b, 0x29, 10, 11)
    stage1_native_define_internal_label(b, short_zeros)
    stage1_native_emit_alu_rr(b, 0x85, 10, 10)
    stage1_native_emit_jcc_to(b, 0x4, short_zeros_done)
    stage1_native_emit_putc_imm(b, 48)
    stage1_native_emit_alu64_imm8(b, 5, 10, 1)
    stage1_native_emit_jmp_to(b, short_zeros)
    stage1_native_define_internal_label(b, short_zeros_done)
    stage1_native_emit_jmp_to(b, out_done)
    stage1_native_define_internal_label(b, gen_fixed_neg)
    stage1_native_emit_putc_imm(b, 48)
    stage1_native_emit_putc_imm(b, 46)
    stage1_native_emit_unary_f7(b, 3, 0)
    stage1_native_emit_alu64_imm8(b, 5, 0, 1)
    stage1_native_emit_mov_rr(b, 10, 0)
    stage1_native_define_internal_label(b, gen_fixed_neg_zeros)
    stage1_native_emit_alu_rr(b, 0x85, 10, 10)
    stage1_native_emit_jcc_to(b, 0x4, gen_fixed_neg_copy)
    stage1_native_emit_putc_imm(b, 48)
    stage1_native_emit_alu64_imm8(b, 5, 10, 1)
    stage1_native_emit_jmp_to(b, gen_fixed_neg_zeros)
    stage1_native_define_internal_label(b, gen_fixed_neg_copy)
    stage1_native_emit_rbp_mem(b, 0x8B, 6, -72)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -40)
    stage1_native_emit_copy_loop(b)
    stage1_native_emit_jmp_to(b, out_done)
    // ---- fixed-digits path ----
    stage1_native_define_internal_label(b, fixed_lbl)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -16)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0xD, fixed_d_ok)
    stage1_native_emit_alu_rr(b, 0x31, 0, 0)
    stage1_native_define_internal_label(b, fixed_d_ok)
    stage1_native_emit_mov_r32_imm32(b, 11, 12)
    stage1_native_emit_alu_rr(b, 0x39, 0, 11)
    stage1_native_emit_jcc_to(b, 0xE, fixed_d_store)
    stage1_native_emit_mov_rr(b, 0, 11)
    stage1_native_define_internal_label(b, fixed_d_store)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -16)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -8)
    stage1_native_emit_movq_xmm_gpr(b, 0, 0)
    stage1_native_emit_cvttsd2si_rax_xmm0(b)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -56)
    // intpart -> double in xmm1
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -56)
    stage1_native_emit_int_to_float_op(b)
    stage1_native_emit_movq_xmm_gpr(b, 1, 0)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -8)
    stage1_native_emit_movq_xmm_gpr(b, 0, 0)
    stage1_native_emit_sse_binop(b, 0x5C, 0, 1)
    stage1_native_emit_load_f64_const(b, 1, 0x4024000000000000)
    stage1_native_emit_rbp_mem(b, 0x8B, 10, -16)
    stage1_native_define_internal_label(b, fixed_scale_loop)
    stage1_native_emit_alu_rr(b, 0x85, 10, 10)
    stage1_native_emit_jcc_to(b, 0x4, fixed_scale_done)
    stage1_native_emit_sse_binop(b, 0x59, 0, 1)
    stage1_native_emit_alu64_imm8(b, 5, 10, 1)
    stage1_native_emit_jmp_to(b, fixed_scale_loop)
    stage1_native_define_internal_label(b, fixed_scale_done)
    stage1_native_emit_load_f64_const(b, 1, 0x3FE0000000000000)
    stage1_native_emit_sse_binop(b, 0x58, 0, 1)
    stage1_native_emit_cvttsd2si_rax_xmm0(b)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -48)
    stage1_native_emit_mov_r32_imm32(b, 10, 1)
    stage1_native_emit_mov_r32_imm32(b, 11, 10)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -16)
    stage1_native_define_internal_label(b, limit_loop)
    stage1_native_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_emit_jcc_to(b, 0x4, limit_done)
    stage1_native_emit_imul_rr(b, 10, 11)
    stage1_native_emit_alu64_imm8(b, 5, 1, 1)
    stage1_native_emit_jmp_to(b, limit_loop)
    stage1_native_define_internal_label(b, limit_done)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -48)
    stage1_native_emit_alu_rr(b, 0x39, 0, 10)
    stage1_native_emit_jcc_to(b, 0xC, frac_ok)
    stage1_native_emit_alu_rr(b, 0x29, 0, 10)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -48)
    stage1_native_emit_rbp_mem(b, 0x8B, 11, -56)
    stage1_native_emit_alu64_imm8(b, 0, 11, 1)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -56)
    stage1_native_define_internal_label(b, frac_ok)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -56)
    stage1_native_emit_mov_rr(b, 6, 5)
    stage1_native_emit_add_imm64(b, 6, -129)
    stage1_native_emit_mov_r32_imm32(b, 7, 10)
    stage1_native_define_internal_label(b, fixed_gen_loop)
    stage1_native_emit_alu_rr(b, 0x31, 2, 2)
    stage1_native_emit_div_rax_by_reg(b, 7)
    stage1_native_emit_alu64_imm8(b, 0, 2, 48)
    stage1_native_emit_alu64_imm8(b, 0, 6, -1)
    stage1_native_emit_store_byte_base(b, 6, 2)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x5, fixed_gen_loop)
    stage1_native_emit_rbp_mem(b, 0x89, 6, -72)
    stage1_native_emit_mov_rr(b, 11, 5)
    stage1_native_emit_add_imm64(b, 11, -129)
    stage1_native_emit_alu_rr(b, 0x29, 11, 6)
    stage1_native_emit_rbp_mem(b, 0x89, 11, -40)
    stage1_native_emit_mov_rr(b, 7, 5)
    stage1_native_emit_add_imm64(b, 7, -224)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -24)
    stage1_native_emit_alu_rr(b, 0x85, 0, 0)
    stage1_native_emit_jcc_to(b, 0x4, fixed_no_sign)
    stage1_native_emit_putc_imm(b, 45)
    stage1_native_define_internal_label(b, fixed_no_sign)
    stage1_native_emit_rbp_mem(b, 0x8B, 6, -72)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -40)
    stage1_native_emit_copy_loop(b)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -16)
    stage1_native_emit_alu_rr(b, 0x85, 1, 1)
    stage1_native_emit_jcc_to(b, 0x4, fixed_no_frac)
    stage1_native_emit_putc_imm(b, 46)
    stage1_native_emit_rbp_mem(b, 0x8B, 10, -16)
    stage1_native_emit_mov_rr(b, 6, 5)
    stage1_native_emit_add_imm64(b, 6, -144)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -48)
    stage1_native_emit_mov_rr(b, 1, 10)
    stage1_native_emit_mov_r32_imm32(b, 8, 10)
    stage1_native_define_internal_label(b, frac_loop)
    stage1_native_emit_alu_rr(b, 0x31, 2, 2)
    stage1_native_emit_div_rax_by_reg(b, 8)
    stage1_native_emit_alu64_imm8(b, 0, 2, 48)
    stage1_native_emit_alu64_imm8(b, 0, 6, -1)
    stage1_native_emit_store_byte_base(b, 6, 2)
    stage1_native_emit_alu64_imm8(b, 5, 1, 1)
    stage1_native_emit_jcc_to(b, 0x5, frac_loop)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -16)
    stage1_native_emit_copy_loop(b)
    stage1_native_define_internal_label(b, fixed_no_frac)
    stage1_native_define_internal_label(b, out_done)
    stage1_native_emit_mov_rr(b, 0, 7)
    stage1_native_emit_mov_rr(b, 11, 5)
    stage1_native_emit_add_imm64(b, 11, -224)
    stage1_native_emit_alu_rr(b, 0x29, 0, 11)
    stage1_native_emit_rbp_mem(b, 0x89, 0, -64)
    stage1_native_define_internal_label(b, finish)
    stage1_native_emit_rbp_mem(b, 0x8B, 0, -64)
    stage1_native_emit_alu64_imm8(b, 0, 0, 8)
    stage1_native_emit_mov_rr(b, stage1_native_param_reg(target, 0), 0)
    stage1_native_emit_call_named(b, STAGE1_NATIVE_HEAP_ALLOC_HELPER)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -64)
    stage1_native_emit_store_r64_deref(b, 0, 1)
    stage1_native_emit_mov_rr(b, 6, 5)
    stage1_native_emit_add_imm64(b, 6, -224)
    stage1_native_emit_mov_rr(b, 7, 0)
    stage1_native_emit_alu64_imm8(b, 0, 7, 8)
    stage1_native_emit_rbp_mem(b, 0x8B, 1, -64)
    stage1_native_emit_copy_loop(b)
    stage1_native_emit_epilogue(b)
    stage1_native_resolve_fixups(b)
    return Stage1NativeHelper(nh_code: b.nb_out, nh_external_calls: [], nh_calls: b.nb_calls)
}

// ---------------------------------------------------------------- program build

function stage1_native_find_function_index(fns: [Stage1NativeFunction], name: string) -> Option<integer> {
    let mutable i = 0
    while i < fns.length() {
        if fns[i].nf_name == name then {
            return Option.some(value: i)
        }
        i += 1
    }
    return Option.none
}

function stage1_native_check_reserved_helper_name(compiled: [Stage1NativeFunction], name: string) {
    when stage1_native_find_function_index(compiled, name) is {
        Option.some(value: _) => {
            stage1_native_fail("user function name `" + name + "` is reserved for a native runtime helper")
        }
        Option.none => { }
    }
}

function stage1_native_helper_function(name: string, helper: Stage1NativeHelper, frame_size: integer) -> Stage1NativeFunction {
    let no_labels: [Stage1NativeLabel] = []
    return Stage1NativeFunction(
        nf_name: name,
        nf_code: helper.nh_code,
        nf_labels: no_labels,
        nf_calls: helper.nh_calls,
        nf_frame_size: frame_size)
}

function stage1_native_scan_reachable_body(
    body: [Stage1XirInstr],
    functions: [Stage1XirFunc],
    mutable reach: [boolean],
    mutable queue: [integer]) {
    let mutable ii = 0
    while ii < body.length() {
        when body[ii] is {
            Stage1XirInstr.i_call(payload: p) => {
                let ci = stage1_native_find_xir_func_index(functions, p.name)
                if ci >= 0 and ci < reach.length() and not reach[ci] then {
                    reach[ci] = true
                    queue.push(ci)
                }
            }
            Stage1XirInstr.i_make_closure(payload: p) => {
                let ci = stage1_native_find_xir_func_index(functions, p.name)
                if ci >= 0 and ci < reach.length() and not reach[ci] then {
                    reach[ci] = true
                    queue.push(ci)
                }
            }
            _ => { }
        }
        ii += 1
    }
}

// Drops functions that are unreachable from main and the init body via direct
// calls or closure construction.  Keeps stdlib modules' unused functions out
// of native lowering (and out of the analysis passes).
function stage1_native_prune_program(program: Stage1XirProgram) -> Stage1XirProgram {
    if program.functions.length() == 0 then {
        return program
    }
    let functions = program.functions
    let mutable main_i = -1
    let mutable i = 0
    while i < functions.length() {
        if functions[i].xname == program.main_name then {
            main_i = i
        }
        i += 1
    }
    if main_i < 0 then {
        return program
    }
    let mutable reach = stage1_native_bool_slots(functions.length())
    let mutable queue: [integer] = []
    reach[main_i] = true
    queue.push(main_i)
    stage1_native_scan_reachable_body(program.init_body, functions, reach, queue)
    let mutable qi = 0
    while qi < queue.length() {
        let fi = queue[qi]
        qi += 1
        stage1_native_scan_reachable_body(functions[fi].xbody, functions, reach, queue)
    }
    let mutable kept: [Stage1XirFunc] = []
    i = 0
    while i < functions.length() {
        if reach[i] then {
            kept.push(functions[i])
        }
        i += 1
    }
    if kept.length() == functions.length() then {
        return program
    }
    return Stage1XirProgram(
        functions: kept,
        globals: program.globals,
        global_kinds: program.global_kinds,
        init_slots: program.init_slots,
        init_body: program.init_body,
        records: program.records,
        choices: program.choices,
        global_asm: program.global_asm,
        main_name: program.main_name)
}

function stage1_native_collect_closure_targets(program: Stage1XirProgram) -> [integer] {
    let functions = program.functions
    let mutable result: [integer] = []
    let mutable fi = 0
    while fi < functions.length() {
        let body = functions[fi].xbody
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_make_closure(payload: p) => {
                    let ci = stage1_native_find_xir_func_index(functions, p.name)
                    if ci >= 0 and stage1_native_find_string_int(result, ci) < 0 then {
                        result.push(ci)
                    }
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    let mutable bi = 0
    while bi < program.init_body.length() {
        when program.init_body[bi] is {
            Stage1XirInstr.i_make_closure(payload: p) => {
                let ci = stage1_native_find_xir_func_index(functions, p.name)
                if ci >= 0 and stage1_native_find_string_int(result, ci) < 0 then {
                    result.push(ci)
                }
            }
            _ => { }
        }
        bi += 1
    }
    return result
}

function stage1_native_find_string_int(arr: [integer], value: integer) -> integer {
    let mutable i = 0
    while i < arr.length() {
        if arr[i] == value then { return i }
        i += 1
    }
    return -1
}

function stage1_native_compile_program_inner(mutable program: Stage1XirProgram, target: Stage1NativeTarget, data_address: integer, globals_address: integer, heap_state_address: integer, release: boolean = false) -> Stage1NativeProgram {
    program = stage1_native_prune_program(program)
    if program.global_asm.length() > 0 then {
        stage1_native_fail("global assembly is not supported")
    }
    if program.main_name == "" then {
        stage1_native_fail("program has no main function name")
    }
    let record_field_kinds = stage1_native_analyze_records(program)
    if program.globals.length() != program.global_kinds.length() then {
        stage1_native_fail("global_kinds length " + string(program.global_kinds.length())
            + " does not match globals length " + string(program.globals.length()))
    }
    let mutable gi = 0
    while gi < program.globals.length() {
        let gname = program.globals[gi]
        let mutable di = 0
        while di < gi {
            if program.globals[di] == gname then {
                stage1_native_fail("duplicate global name `" + gname + "`")
            }
            di += 1
        }
        gi += 1
    }
    let (global_is_string, global_has_nonstring) = stage1_native_analyze_init_globals(program)
    let mutable gk = 0
    while gk < program.globals.length() {
        let gname = program.globals[gk]
        let gkind = program.global_kinds[gk]
        if not stage1_native_global_kind_allowed(gkind, global_is_string[gk], global_has_nonstring[gk]) then {
            stage1_native_fail("unsupported global kind (" + stage1_native_kind_label(gkind) + ") for global `" + gname + "`")
        }
        gk += 1
    }
    let string_table = stage1_native_collect_strings(program)
    let string_offsets = stage1_native_string_offsets(string_table)
    if string_table.length() > 0 and data_address <= 0 then {
        stage1_native_fail("string constants require a native data address")
    }
    let has_data = string_table.length() > 0
    let string_sigs = stage1_native_analyze_string_sigs(
        program.functions, program.init_body, program.init_slots,
        program.globals, global_is_string, program.records)
    let (uses_concat, uses_slice, uses_extra) = stage1_native_program_heap_features_with_sigs(
        program, global_is_string, string_sigs)
    let uses_heap = uses_concat or uses_slice or uses_extra or stage1_native_program_uses_record_new(program)
    let gc_default_mode = stage1_native_gc_mode_from_globals(program.globals)
    // Build the GC helper image once when the program allocates; its entries
    // are resolved by name after code layout alongside compiled functions.
    let mutable gc_entries: [Stage1NativeGcEntry] = []
    let mutable gc_code_ints: [integer] = []
    if uses_heap then {
        let gc_image = stage1_native_gc_image_for(target)
        gc_entries = gc_image.gi_entries
        gc_code_ints = gc_image.gi_code
    }
    let mutable sigs: [Stage1NativeFuncSig] = []
    let mutable sfi = 0
    while sfi < program.functions.length() {
        let sf = program.functions[sfi]
        let mutable param_kinds: [Stage1XirScalarKind] = []
        let mutable param_strings: [boolean] = []
        let mutable param_lists: [boolean] = []
        let mutable ssum = Stage1NativeStringSummary(
            nsm_params: [], nsm_param_lists: [], nsm_ret: stage1_native_formula_zero())
        if sfi < string_sigs.nss_summaries.length() then {
            ssum = string_sigs.nss_summaries[sfi]
        }
        let mutable spi = 0
        while spi < sf.xparams.length() {
            param_kinds.push(stage1_native_kind_at(sf.xslot_kinds, sf.xparams[spi]))
            let mutable pstr = false
            if spi < ssum.nsm_params.length() then {
                pstr = ssum.nsm_params[spi]
            }
            let mutable plist = false
            if spi < ssum.nsm_param_lists.length() then {
                plist = ssum.nsm_param_lists[spi]
            }
            param_strings.push(pstr)
            param_lists.push(plist)
            spi += 1
        }
        let ret_str = stage1_native_formula_may(ssum.nsm_ret)
        sigs.push(Stage1NativeFuncSig(
            nfs_name: sf.xname,
            nfs_param_kinds: param_kinds,
            nfs_ret_kind: sf.xret_kind,
            nfs_param_strings: param_strings,
            nfs_param_lists: param_lists,
            nfs_ret_formula: ssum.nsm_ret,
            nfs_ret_is_string: ret_str))
        sfi += 1
    }
    let closure_targets = stage1_native_collect_closure_targets(program)
    let mutable compiled: [Stage1NativeFunction] = []
    let mutable fi = 0
    while fi < program.functions.length() {
        let f = program.functions[fi]
        let mutable duplicate = false
        let mutable di = 0
        while di < compiled.length() {
            if compiled[di].nf_name == f.xname then {
                duplicate = true
            }
            di += 1
        }
        if duplicate then {
            stage1_native_fail("duplicate function name `" + f.xname + "`")
        }
        compiled.push(stage1_native_build_function(
            f, target, string_table, string_offsets, data_address, has_data,
            program.globals, global_is_string, program.global_kinds, globals_address, sigs,
            program.records, record_field_kinds, string_sigs.nss_record_field_strings, release,
            closure_targets, heap_state_address))
        fi += 1
    }
    if program.init_body.length() > 0 then {
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_INIT_FUNCTION_NAME)
        compiled.push(stage1_native_build_init_function(
            target, program.init_slots, program.init_body, string_table, string_offsets,
            data_address, has_data, program.globals, global_is_string, program.global_kinds,
            globals_address, sigs, program.records, record_field_kinds,
            string_sigs.nss_record_field_strings, release, closure_targets, heap_state_address))
    }
    let mutable helpers: [Stage1NativeHelperEntry] = []
    if not stage1_native_target_is_linux(target) then {
        if stage1_native_program_uses_builtin(program, "print") then {
            stage1_native_check_reserved_helper_name(compiled, "__x_native_print_string")
            let helper = stage1_native_build_print_helper()
            compiled.push(stage1_native_helper_function("__x_native_print_string", helper, 80))
            helpers.push(Stage1NativeHelperEntry(
                nhe_name: "__x_native_print_string",
                nhe_external_calls: helper.nh_external_calls))
        }
        if stage1_native_program_uses_builtin(program, "write_string") then {
            stage1_native_check_reserved_helper_name(compiled, "__x_native_write_string")
            let helper = stage1_native_build_write_string_helper()
            compiled.push(stage1_native_helper_function("__x_native_write_string", helper, 80))
            helpers.push(Stage1NativeHelperEntry(
                nhe_name: "__x_native_write_string",
                nhe_external_calls: helper.nh_external_calls))
        }
        if stage1_native_program_uses_exit(program) then {
            stage1_native_check_reserved_helper_name(compiled, "__x_native_exit_process")
            let helper = stage1_native_build_exit_helper()
            compiled.push(stage1_native_helper_function("__x_native_exit_process", helper, 32))
            helpers.push(Stage1NativeHelperEntry(
                nhe_name: "__x_native_exit_process",
                nhe_external_calls: helper.nh_external_calls))
        }
    }
    if uses_heap then {
        // Reserve runtime helper and GC entry symbol names.
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_HEAP_ALLOC_HELPER)
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_GC_INIT_HELPER)
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_GC_COLLECT_HELPER)
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_GC_ENV_HELPER)
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_GC_GREENTEA_HELPER)
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_GC_ALLOC_COMMON_HELPER)
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_GC_ALLOC_REFS_HELPER)
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_GC_RUNTIME_FUNCTION)
        stage1_native_check_reserved_helper_name(compiled, "xgc_init")
        stage1_native_check_reserved_helper_name(compiled, "xgc_alloc")
        stage1_native_check_reserved_helper_name(compiled, "xgc_collect_ranges")
        // GC init (called by the linker entry stub before init_body/main)
        let gc_init_helper = stage1_native_build_gc_init_helper(target, heap_state_address, gc_default_mode)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_GC_INIT_HELPER, gc_init_helper, 64))
        helpers.push(Stage1NativeHelperEntry(
            nhe_name: STAGE1_NATIVE_GC_INIT_HELPER,
            nhe_external_calls: gc_init_helper.nh_external_calls))
        // conservative root-scanning collector
        let mutable gc_globals_address = 0
        if program.globals.length() > 0 then { gc_globals_address = globals_address }
        let gc_globals_size = 8 * program.globals.length()
        let gc_collect_helper = stage1_native_build_gc_collect_helper(
            target, heap_state_address, gc_globals_address, gc_globals_size)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_GC_COLLECT_HELPER, gc_collect_helper, 96))
        helpers.push(Stage1NativeHelperEntry(
            nhe_name: STAGE1_NATIVE_GC_COLLECT_HELPER,
            nhe_external_calls: gc_collect_helper.nh_external_calls))
        let gc_env_helper = stage1_native_build_gc_env_helper(target, heap_state_address)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_GC_ENV_HELPER, gc_env_helper, 16))
        helpers.push(Stage1NativeHelperEntry(
            nhe_name: STAGE1_NATIVE_GC_ENV_HELPER,
            nhe_external_calls: gc_env_helper.nh_external_calls))
        let gc_gt_helper = stage1_native_build_gc_greentea_scan_helper(target, heap_state_address)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_GC_GREENTEA_HELPER, gc_gt_helper, 16))
        helpers.push(Stage1NativeHelperEntry(
            nhe_name: STAGE1_NATIVE_GC_GREENTEA_HELPER,
            nhe_external_calls: gc_gt_helper.nh_external_calls))
        // shared GC allocator (pressure collection + OOM retry)
        let gc_alloc_common = stage1_native_build_gc_alloc_common_helper(target, heap_state_address)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_GC_ALLOC_COMMON_HELPER, gc_alloc_common, 64))
        helpers.push(Stage1NativeHelperEntry(
            nhe_name: STAGE1_NATIVE_GC_ALLOC_COMMON_HELPER,
            nhe_external_calls: gc_alloc_common.nh_external_calls))
        // stable heap allocator entry (KIND_BYTES payloads for strings)
        let alloc_helper = stage1_native_build_heap_alloc_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_HEAP_ALLOC_HELPER, alloc_helper, 16))
        helpers.push(Stage1NativeHelperEntry(
            nhe_name: STAGE1_NATIVE_HEAP_ALLOC_HELPER,
            nhe_external_calls: alloc_helper.nh_external_calls))
        // record field allocator (KIND_REFS payloads)
        let refs_helper = stage1_native_build_gc_alloc_refs_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_GC_ALLOC_REFS_HELPER, refs_helper, 16))
        helpers.push(Stage1NativeHelperEntry(
            nhe_name: STAGE1_NATIVE_GC_ALLOC_REFS_HELPER,
            nhe_external_calls: refs_helper.nh_external_calls))
        if uses_concat then {
            stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_CONCAT_HELPER)
            let concat_helper = stage1_native_build_concat_helper(target)
            compiled.push(stage1_native_helper_function(STAGE1_NATIVE_CONCAT_HELPER, concat_helper, 64))
            helpers.push(Stage1NativeHelperEntry(
                nhe_name: STAGE1_NATIVE_CONCAT_HELPER,
                nhe_external_calls: concat_helper.nh_external_calls))
        }
        if uses_slice then {
            stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_SLICE_HELPER)
            let slice_helper = stage1_native_build_slice_helper(target)
            compiled.push(stage1_native_helper_function(STAGE1_NATIVE_SLICE_HELPER, slice_helper, 96))
            helpers.push(Stage1NativeHelperEntry(
                nhe_name: STAGE1_NATIVE_SLICE_HELPER,
                nhe_external_calls: slice_helper.nh_external_calls))
        }
        // Formatting, list and builder helpers (emitted together whenever the
        // program allocates; their calls are all resolved by name).
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_I64_TO_STRING_HELPER)
        let i64_helper = stage1_native_build_i64_to_string_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_I64_TO_STRING_HELPER, i64_helper, 96))
        helpers.push(Stage1NativeHelperEntry(nhe_name: STAGE1_NATIVE_I64_TO_STRING_HELPER, nhe_external_calls: i64_helper.nh_external_calls))
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_BOOL_TO_STRING_HELPER)
        let bool_helper = stage1_native_build_bool_to_string_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_BOOL_TO_STRING_HELPER, bool_helper, 48))
        helpers.push(Stage1NativeHelperEntry(nhe_name: STAGE1_NATIVE_BOOL_TO_STRING_HELPER, nhe_external_calls: bool_helper.nh_external_calls))
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_CHAR_TO_STRING_HELPER)
        let char_helper = stage1_native_build_char_to_string_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_CHAR_TO_STRING_HELPER, char_helper, 64))
        helpers.push(Stage1NativeHelperEntry(nhe_name: STAGE1_NATIVE_CHAR_TO_STRING_HELPER, nhe_external_calls: char_helper.nh_external_calls))
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_FLOAT_TO_STRING_HELPER)
        let float_helper = stage1_native_build_float_to_string_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_FLOAT_TO_STRING_HELPER, float_helper, 224))
        helpers.push(Stage1NativeHelperEntry(nhe_name: STAGE1_NATIVE_FLOAT_TO_STRING_HELPER, nhe_external_calls: float_helper.nh_external_calls))
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_LIST_NEW_HELPER)
        let list_new_helper = stage1_native_build_list_new_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_LIST_NEW_HELPER, list_new_helper, 64))
        helpers.push(Stage1NativeHelperEntry(nhe_name: STAGE1_NATIVE_LIST_NEW_HELPER, nhe_external_calls: list_new_helper.nh_external_calls))
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_LIST_GET_HELPER)
        let list_get_helper = stage1_native_build_list_get_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_LIST_GET_HELPER, list_get_helper, 16))
        helpers.push(Stage1NativeHelperEntry(nhe_name: STAGE1_NATIVE_LIST_GET_HELPER, nhe_external_calls: list_get_helper.nh_external_calls))
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_LIST_SET_HELPER)
        let list_set_helper = stage1_native_build_list_set_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_LIST_SET_HELPER, list_set_helper, 16))
        helpers.push(Stage1NativeHelperEntry(nhe_name: STAGE1_NATIVE_LIST_SET_HELPER, nhe_external_calls: list_set_helper.nh_external_calls))
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_LIST_SLICE_HELPER)
        let list_slice_helper = stage1_native_build_list_slice_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_LIST_SLICE_HELPER, list_slice_helper, 96))
        helpers.push(Stage1NativeHelperEntry(nhe_name: STAGE1_NATIVE_LIST_SLICE_HELPER, nhe_external_calls: list_slice_helper.nh_external_calls))
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_BUILDER_NEW_HELPER)
        let builder_new_helper = stage1_native_build_builder_new_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_BUILDER_NEW_HELPER, builder_new_helper, 48))
        helpers.push(Stage1NativeHelperEntry(nhe_name: STAGE1_NATIVE_BUILDER_NEW_HELPER, nhe_external_calls: builder_new_helper.nh_external_calls))
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_BUILDER_APPEND_STR_HELPER)
        let builder_append_helper = stage1_native_build_builder_append_str_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_BUILDER_APPEND_STR_HELPER, builder_append_helper, 96))
        helpers.push(Stage1NativeHelperEntry(nhe_name: STAGE1_NATIVE_BUILDER_APPEND_STR_HELPER, nhe_external_calls: builder_append_helper.nh_external_calls))
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_BUILDER_APPEND_BYTE_HELPER)
        let builder_append_byte_helper = stage1_native_build_builder_append_byte_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_BUILDER_APPEND_BYTE_HELPER, builder_append_byte_helper, 32))
        helpers.push(Stage1NativeHelperEntry(nhe_name: STAGE1_NATIVE_BUILDER_APPEND_BYTE_HELPER, nhe_external_calls: builder_append_byte_helper.nh_external_calls))
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_BUILDER_CLEAR_HELPER)
        let builder_clear_helper = stage1_native_build_builder_clear_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_BUILDER_CLEAR_HELPER, builder_clear_helper, 16))
        helpers.push(Stage1NativeHelperEntry(nhe_name: STAGE1_NATIVE_BUILDER_CLEAR_HELPER, nhe_external_calls: builder_clear_helper.nh_external_calls))
        stage1_native_check_reserved_helper_name(compiled, STAGE1_NATIVE_BUILDER_TO_STRING_HELPER)
        let builder_to_string_helper = stage1_native_build_builder_to_string_helper(target)
        compiled.push(stage1_native_helper_function(STAGE1_NATIVE_BUILDER_TO_STRING_HELPER, builder_to_string_helper, 64))
        helpers.push(Stage1NativeHelperEntry(nhe_name: STAGE1_NATIVE_BUILDER_TO_STRING_HELPER, nhe_external_calls: builder_to_string_helper.nh_external_calls))
        // GC machine-code image appended last; internal rel32 calls were
        // resolved by stage1_x64_asm relative to the blob start, and external
        // helper calls resolve to blob entries by symbol name.
        let gc_code = stage1_native_bytes_from_ints(gc_code_ints)
        let empty_labels: [Stage1NativeLabel] = []
        let empty_calls: [Stage1NativeCallSite] = []
        compiled.push(Stage1NativeFunction(
            nf_name: STAGE1_NATIVE_GC_RUNTIME_FUNCTION,
            nf_code: gc_code,
            nf_labels: empty_labels,
            nf_calls: empty_calls,
            nf_frame_size: 0))
    }
    let mutable main_index = -1
    let mutable mi = 0
    while mi < compiled.length() {
        if compiled[mi].nf_name == program.main_name then {
            main_index = mi
        }
        mi += 1
    }
    if main_index < 0 then {
        stage1_native_fail("main function `" + program.main_name + "` not found in program")
    }
    let mutable offsets: [integer] = []
    let mutable code = bytes.new(64)
    let mutable ci = 0
    while ci < compiled.length() {
        offsets.push(bytes.length(code))
        bytes.append_bytes(code, compiled[ci].nf_code)
        ci += 1
    }
    // Base offset of the GC helper blob so helper calls can resolve GC entry
    // symbols (`xgc_init`, `xgc_alloc`, `xgc_collect_ranges`) to blob offsets.
    let mutable gc_base = 0
    if uses_heap then {
        when stage1_native_find_function_index(compiled, STAGE1_NATIVE_GC_RUNTIME_FUNCTION) is {
            Option.some(value: gc_idx) => { gc_base = offsets[gc_idx] }
            Option.none => {
                stage1_native_fail("native GC runtime blob `" + STAGE1_NATIVE_GC_RUNTIME_FUNCTION + "` is missing")
            }
        }
    }
    let mutable infos: [Stage1NativeFunctionInfo] = []
    let mutable fi2 = 0
    while fi2 < compiled.length() {
        let fn = compiled[fi2]
        let base = offsets[fi2]
        let mutable calls: [Stage1NativeCallSite] = []
        let mutable k = 0
        while k < fn.nf_calls.length() {
            let cs = fn.nf_calls[k]
            when stage1_native_find_function_index(compiled, cs.nc_target) is {
                Option.some(value: target_index) => {
                    let target_offset = offsets[target_index]
                    let field_offset = base + cs.nc_offset
                    let rel = target_offset - (field_offset + 4)
                    stage1_native_patch_i32(code, field_offset, rel)
                    calls.push(Stage1NativeCallSite(
                        nc_offset: cs.nc_offset,
                        nc_next: cs.nc_next,
                        nc_target: cs.nc_target,
                        nc_resolved: Option.some(value: target_offset)))
                }
                Option.none => {
                    let mutable gc_target_offset = -1
                    if uses_heap then {
                        when stage1_native_gc.entry_offset(gc_entries, cs.nc_target) is {
                            Option.some(value: entry_off) => {
                                gc_target_offset = gc_base + entry_off
                            }
                            Option.none => { }
                        }
                    }
                    if gc_target_offset >= 0 then {
                        let field_offset = base + cs.nc_offset
                        let rel = gc_target_offset - (field_offset + 4)
                        stage1_native_patch_i32(code, field_offset, rel)
                        calls.push(Stage1NativeCallSite(
                            nc_offset: cs.nc_offset,
                            nc_next: cs.nc_next,
                            nc_target: cs.nc_target,
                            nc_resolved: Option.some(value: gc_target_offset)))
                    } else {
                        stage1_native_fail("call to undefined function `" + cs.nc_target + "` in function `" + fn.nf_name + "`")
                    }
                }
            }
            k += 1
        }
        infos.push(Stage1NativeFunctionInfo(
            nfi_name: fn.nf_name,
            nfi_offset: base,
            nfi_size: bytes.length(fn.nf_code),
            nfi_frame_size: fn.nf_frame_size,
            nfi_labels: fn.nf_labels,
            nfi_calls: calls))
        fi2 += 1
    }
    let mutable program_external: [Stage1NativeExternalCall] = []
    let mutable hi = 0
    while hi < helpers.length() {
        let entry = helpers[hi]
        when stage1_native_find_function_index(compiled, entry.nhe_name) is {
            Option.some(value: helper_index) => {
                let base = offsets[helper_index]
                let mutable ei = 0
                while ei < entry.nhe_external_calls.length() {
                    program_external.push(Stage1NativeExternalCall(
                        nec_name: entry.nhe_external_calls[ei].nec_name,
                        nec_offset: base + entry.nhe_external_calls[ei].nec_offset))
                    ei += 1
                }
            }
            Option.none => {
                stage1_native_fail("native helper `" + entry.nhe_name + "` is missing")
            }
        }
        hi += 1
    }
    return Stage1NativeProgram(
        np_target: target,
        np_code: code,
        np_functions: infos,
        np_main_name: program.main_name,
        np_main_offset: offsets[main_index],
        np_external_calls: program_external)
}

function stage1_native_compile_program_with_heap_addresses_mode(
    program: Stage1XirProgram,
    target: Stage1NativeTarget,
    string_data_address: integer,
    globals_address: integer,
    heap_state_address: integer,
    is_release: boolean) -> Result<Stage1NativeProgram, Stage1NativeError> {
    try {
        return Result.ok(value: stage1_native_compile_program_inner(program, target, string_data_address, globals_address, heap_state_address, is_release))
    } catch e: Stage1NativeError {
        return Result.error(problem: e)
    }
    return Result.error(problem: Stage1NativeError(message: "unreachable"))
}

function stage1_native_compile_program_with_heap_addresses(
    program: Stage1XirProgram,
    target: Stage1NativeTarget,
    string_data_address: integer,
    globals_address: integer,
    heap_state_address: integer) -> Result<Stage1NativeProgram, Stage1NativeError> {
    return stage1_native_compile_program_with_heap_addresses_mode(program, target, string_data_address, globals_address, heap_state_address, false)
}

function stage1_native_compile_program_with_addresses(
    program: Stage1XirProgram,
    target: Stage1NativeTarget,
    string_data_address: integer,
    globals_address: integer) -> Result<Stage1NativeProgram, Stage1NativeError> {
    return stage1_native_compile_program_with_heap_addresses(
        program, target, string_data_address, globals_address, 0)
}

function stage1_native_compile_program_with_data(program: Stage1XirProgram, target: Stage1NativeTarget, data_address: integer) -> Result<Stage1NativeProgram, Stage1NativeError> {
    return stage1_native_compile_program_with_addresses(program, target, data_address, data_address)
}

function stage1_native_compile_program(program: Stage1XirProgram, target: Stage1NativeTarget) -> Result<Stage1NativeProgram, Stage1NativeError> {
    return stage1_native_compile_program_with_addresses(program, target, 0, 0)
}

// ---------------------------------------------------------------- diagnostics

function stage1_native_hex(data: Bytes) -> string {
    let hex_chars = "0123456789abcdef"
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < bytes.length(data) {
        when bytes.get(data, i) is {
            Option.some(value: byte_value) => {
                out.append_char(hex_chars[(byte_value >> 4) & 15])
                out.append_char(hex_chars[byte_value & 15])
            }
            Option.none => { }
        }
        i += 1
    }
    return out.to_string()
}
