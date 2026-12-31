// X stage1 self-hosting compiler: pure-X LLVM IR text backend prototype
// (module stage1_emit_llvm)
//
// Emits deterministic, human-readable LLVM IR textual assembly for a strict
// scalar+record+choice subset of Stage1XirProgram.  It has no dependencies
// beyond the XIR type definitions in stage1_xir.x, Stage1AstPos from
// stage1_ast.x (used for the synthetic init function) and stdlib `bytes` for
// raw string bytes; no C/LLVM libraries are used.
//
// Supported subset (integer/bool/char/float scalars, string constants and
// string operations, print/write_string, program globals, init_body, records
// with scalar/pointer fields, and choices with tagged variants and
// scalar/pointer payloads):
//   - Functions with slot parameters and any number of i64/double slots.  Record
//     and choice values use i64 slots holding heap object pointers (like string
//     pointers).
//   - Slot representation: every slot is an `alloca i64` (integers, booleans,
//     characters) or an `alloca double` (IEEE-754 float slots) in the `entry`
//     block.  Integers use two's-complement 64-bit representation; booleans
//     use canonical i64 values 0 (false) and 1 (true); characters use their
//     integer code point as i64 (the same representation as stage1_native);
//     floats use IEEE-754 binary64.  Loads/stores preserve XIR slot semantics
//     across branches and loops; the allocas are deliberately kept in the
//     entry block so LLVM mem2reg can promote them to SSA.
//   - Function parameters and returns are typed `double` for float slots/kinds
//     and `i64` otherwise; float internal calls pass/return `double`.
//   - i_const_int, i_const_bool, i_const_char, i_const_string, i_move, i_nop.
//   - i_const_char requires a char (or untyped/unknown) destination slot;
//     i_const_int and i_const_bool reject char destination slots.
//   - i_const_float_bits: requires a float destination slot and stores the
//     exact 64-bit IEEE-754 pattern as LLVM hex `double 0x<16 hex digits>`
//     (preserves -0.0, infinities and NaN payloads).
//   - i_unary: "+" (identity), "-" (negation; `fneg` for float), "~" (bitwise
//     not), "not" (bool).  Characters accept only unary "+" (an identity
//     copy); "-", "~" and "not" on char sources or char destinations are
//     rejected.  Float values accept only "+" and "-" (`fneg`); "~" and "not"
//     on float sources/destinations are rejected.
//   - i_binary:
//       arithmetic  "+" "-" "*"      -> add/sub/mul (mod 2^64 wrapping) or
//                                       fadd/fsub/fmul for float
//       signed      "/" "%"          -> guarded sdiv/srem (i64 only) or
//                                       IEEE fdiv for float
//       bitwise     "&" "|" "^"      -> and/or/xor
//       shifts      "<<" ">>"        -> guarded shl/ashr
//       comparisons "==" "!=" "<" "<=" ">" ">=" -> icmp eq/ne/slt/sle/sgt/sge
//                                       for int/char, or fcmp oeq/une/olt/ole/
//                                       ogt/oge for float (NaN compares false
//                                       except `!=` which is true), or
//                                       content-based NativeString comparison
//                                       when both operands are known string
//                                       slots (see below)
//       concat      "+" (known string operands only) -> calls the emitted
//                                       helper `@x_native_string_concat`
//                                       (fresh heap NativeString), matching
//                                       stage1_native string `+`
//       bool logic  "and" "or"       -> normalized boolean and/or (0/1)
//     Comparisons work on integer and char operands (char code points compare
//     as signed i64, matching stage1_native), on two float operands (result
//     stored in a non-float bool/i64 slot), or on two known string slots.
//     Mixing char/non-char, float/non-float, string/non-string or
//     string/numeric operands is rejected; comparisons whose operands have
//     unknown kind and are not known strings are also rejected so unknown
//     values are never silently pointer-compared.  Known string comparisons
//     compare content, never pointers: `==`/`!=` call the emitted helper
//     `@x_native_string_eq` (byte length and byte equality, matching the C
//     runtime `x_equal_val`), while `<`/`<=`/`>`/`>=` call
//     `@x_native_string_cmp` (unsigned byte lexicographic order then length,
//     matching `x_compare_vals`, which for valid UTF-8 equals code point
//     order).  Every arithmetic, bitwise, shift and and/or operator rejects
//     char operands and known string operands (except float arithmetic,
//     which requires all-float operands and destination), and non-comparison
//     results cannot be stored in char/float slots, mirroring the MIR/LIR
//     rules.
//   - i_as_type: int<->float conversions only.  `as float` from float is a
//     copy and from int emits `sitofp i64 to double` (round-to-nearest-even);
//     `as integer` from int is a copy and from float emits a guarded
//     `fptosi double to i64` (truncation toward zero) with the same range
//     check as the C runtime (`-2^63 <= d < 2^63`), branching to the shared
//     trap block for out-of-range values and NaN.  Other target types and
//     source/destination kind mismatches are typed errors.
//   - i_label, i_jump, i_jump_if_false, i_jump_if_true; labels are emitted as
//     basic blocks named `xL<id>`.  Every block is explicitly terminated:
//     falling from one label block into the next label emits a branch.
//   - i_call to another function defined in the same program (forward calls
//     and recursion included; external functions and builtins are rejected).
//     Char argument/parameter and result/destination kinds must agree
//     (mixing a known char slot with a known int/bool/float slot is rejected);
//     float argument/parameter and result/destination kinds must also agree.
//   - i_return: `Option.some(slot)` returns the slot's value as `double` for
//     float functions and `i64` otherwise; `Option.none` returns zero of the
//     function's return type (i64 0 or double 0x0000000000000000).  Returning
//     a float slot from a non-float function (or vice versa), or mixing char
//     with a known non-char kind, is rejected.
//   - i_const_string: every distinct string literal becomes a module-level
//     constant global `@x_str_<n>` in first-occurrence order (functions in
//     program order, instructions in body order, then init_body instructions
//     in order; duplicates share one global).  The global uses the
//     NativeString layout shared with stage1_native:
//     `{ i64 len; [N x i8] bytes }` emitted as the LLVM struct
//     `{ i64, [N x i8] }` with `align 8`, whose natural tail padding matches
//     the native pool's 8-byte alignment (len is the UTF-8 byte length; the
//     array holds the exact raw string bytes).  The instruction lowers to
//     `ptrtoint ptr @x_str_<n> to i64` and stores that pointer value in the
//     destination i64 slot, so string pointers can be moved, passed and
//     returned as i64 values; known string slots are compared by content via
//     the emitted helpers below, never as raw pointers.
//   - i_builtin "print" (one argument): loads the NativeString pointer from
//     the argument slot, converts it with `inttoptr i64 ... to ptr`, calls
//     the external runtime helper `@x_native_print_string(ptr)` and stores 0
//     in the destination slot (matching stage1_native's dst = 0).  The module
//     declares `declare void @x_native_print_string(ptr)` only when the
//     program contains a print builtin.  The helper body is intentionally not
//     emitted: a runtime/linker must define
//     `void x_native_print_string(const NativeString *s)`, writing the string
//     bytes followed by one newline byte (the C runtime `x_builtin_print` and
//     the Win64 native helper `__x_native_print_string` contract).  XIR slot
//     kinds do not distinguish strings, so there is no static provenance
//     check: the argument slot must hold a NativeString pointer at runtime.
//   - i_builtin "length" (one argument): requires the argument slot to be a
//     known string (see the string-provenance tracking below), converts its
//     i64 pointer value with `inttoptr`, calls the emitted helper
//     `@x_native_string_length(ptr)`, and stores the returned i64 in the
//     destination slot.  The helper counts bytes whose top two bits are not
//     `10`, exactly matching the C runtime `x_utf8_len` (the UTF-8 code point
//     count; ASCII length is a special case).  Wrong arity (`bad_call`),
//     out-of-range slots (`bad_slot`), non-string/unknown-provenance
//     arguments and float/char destinations are rejected with typed errors.
//   - i_builtin "write_string" (one argument): like `print`, but calls the
//     external runtime helper `@x_native_write_string(ptr)` (bytes without a
//     trailing newline) and stores 0 in the destination slot; the module
//     declares `declare void @x_native_write_string(ptr)` only when used.  Like
//     `print` there is no static provenance check (only non-float argument and
//     destination slots); wrong arity (`bad_call`), bad slots and float
//     arguments/destinations are typed errors.
//   - String operations (wave 8; shared NativeString layout `{ i64 len; bytes
//     at +8 }`):
//       * i_concat_string and binary `+` on two known string slots call the
//         emitted helper `@x_native_string_concat(ptr, ptr) -> ptr`, which
//         allocates a fresh immutable NativeString via `@x_str_alloc` (libc
//         `@calloc`, trapping on allocation failure or length/size overflow)
//         and copies left bytes then right bytes.  Both operands must be known
//         strings; mixed string/non-string or string/float operands and float
//         or known-scalar (int/bool/char) destination slots are rejected
//         (`kind_mismatch`).  The destination is marked string-provenance.
//       * i_slice_get: string slices only.  start/stop bounds are UTF-8 code
//         point indices with the C runtime `x_slice_get` / `x_utf8_len` /
//         `x_utf8_offset` semantics: `start_none` means 0, `stop_until` is
//         exclusive, `stop_through` is inclusive, `stop_none` means the end.
//         Lowers to `@x_native_string_slice(ptr, i64 start, i64 stop, i64
//         kind)` (kind 0 omitted / 1 until / 2 through) using the emitted
//         `@x_native_string_offset` helper; out-of-range or negative bounds,
//         stop < start, invalid stop kind and size overflow trap via
//         `llvm.trap`.  Non-string objects, non-integer (string/float/known
//         non-int) bounds, bad slots, float/known-scalar destinations and
//         list/array slices are rejected with typed errors.  The result is a
//         fresh heap string marked string-provenance.
//       * i_to_string_value: string identity for known string sources; int
//         sources format signed base-10 via `@x_native_i64_to_string`; bool
//         sources select the module constants `@x_bool_str_true` /
//         `@x_bool_str_false`; char sources encode UTF-8 via
//         `@x_native_char_to_string` (out-of-range/negative/surrogate code
//         points become U+FFFD).  Float sources are rejected (`unsupported_op`;
//         no float formatting) and unknown non-string sources are rejected
//         (`kind_mismatch`).  The result is marked string-provenance.
//       * i_typed_string_get: one known string object and one integer index;
//         lowers to `@x_native_string_get(ptr, i64) -> i64`, decoding the UTF-8
//         scalar at the code point index (same 1/2/3/4-byte validity checks as
//         `x_utf8_decode_at`, falling back to the lead byte for malformed
//         sequences).  Negative or out-of-range indices trap.  The result is a
//         non-string char value.
//       * String builders (i_typed_builder_clear/append_char/to_string), list
//         slices, and string interpolation of float values remain outside this
//         prototype and are rejected with typed errors.
//   - String provenance tracking: like the existing string-global tracking,
//     each function/init_body keeps a linear (instruction-order) per-slot
//     `is_string` flag.  `i_const_string` marks its destination string;
//     `i_move` copies the source flag; `i_get_global` of a string global
//     marks its destination string (and `i_set_global` uses the same flag
//     rules described below); `i_concat_string`, string `+`,
//     `i_to_string_value` and `i_slice_get` (of a string) mark their
//     destinations string; `i_typed_string_get` clears it.  Every other
//     defining instruction (constants, unary, non-concat binary, conversions,
//     calls, builtins) clears the destination flag.  Values arriving through
//     function parameters or call results are therefore not known strings,
//     even when their kind is sk_unknown.  Linear tracking is intentionally
//     not flow-sensitive across branches or loops, matching the existing
//     global provenance model; programs with string assignments in multiple
//     branches should compare/length strings directly after their definition
//     or through moves/globals.  Comparisons, `length`, concat, slice and
//     `typed_string_get` never silently pointer-compare or treat non-string
//     values as NativeStrings: they require known string provenance and reject
//     mismatches with typed errors.
//   - i_jump_if_throw and i_rethrow (the exception propagation nodes lowering
//     inserts after calls): every instruction that can raise, set, clear,
//     inspect or catch a throw is rejected, so accepted programs have
//     statically clear pending-throw state.  i_jump_if_throw is therefore a
//     no-op fallthrough (its label must still exist) and i_rethrow branches to
//     the shared trap block.  i_fail (used by lowered `when` no-match paths and
//     runtime panics) also branches to the shared trap block; its message text
//     is not printed.  i_throw, i_set_throw, i_clear_throw, i_get_thrown and
//     catch-related instructions remain rejected.
//   - Program globals and constant initialization (init_body):
//       * Each entry of program.globals becomes a module-level mutable LLVM
//         global `@x_global_<index>` in program.globals order, aligned to 8
//         bytes and zero-initialized.  Layout/type by declared global_kinds:
//           sk_int / sk_bool / sk_char -> `internal global i64 0` (the same
//             i64 slot representation used for functions: bool is 0/1, char
//             is its code point);
//           sk_float -> `internal global double 0x0000000000000000` (IEEE-754
//             binary64, matching double slots and stage1_native float globals);
//           sk_unknown -> `internal global i64 0`, the string-pointer slot:
//             the value is a NativeString pointer produced by ptrtoint in
//             init_body (i_const_string + i_set_global), or any other i64
//             string pointer set later.
//         global_kinds length must match globals length; duplicate global
//         names are rejected.  sk_unknown is accepted only when init_body
//         initializes that global from a string constant (directly or through
//         moves / other string globals) and never from a non-string value,
//         mirroring stage1_native's global-kind rule.  Aggregates, records,
//         lists, maps, tuples, choices, closures, boxes and channels are not
//         supported as globals (no global kind represents them).
//       * i_get_global (payload {dst, name}) loads `@x_global_<index>` into
//         slot dst; i_set_global (payload {name, src}) stores slot src into
//         `@x_global_<index>`.  Unknown names are rejected with
//         `le_unknown_global`.  Type checks: float globals require float
//         slots and non-float globals require non-float slots; char globals
//         and known non-char slots are rejected when mixed, matching the
//         move/call kind rules; string provenance is tracked linearly per
//         function/init_body (i_const_string marks a slot string; i_move and
//         i_get_global of a string global propagate it; other defining
//         instructions clear it), so string globals reject non-string sources
//         and numeric globals reject string sources.  Because XIR scalar kinds
//         do not distinguish strings, values arriving through parameters,
//         calls or returns are treated as non-string, and loading a string
//         global into a non-float slot is allowed without provenance.
//       * init_body (when non-empty) is compiled as the internal LLVM
//         function `define internal void @x_init()` placed after the user
//         functions (no parameters, `init_slots` slots, at least one; slot
//         types are inferred forward from constants, globals, moves,
//         arithmetic, conversions and calls, defaulting to i64).  Its body
//         stores the global initializers and falls through to `ret void`; an
//         explicit i_return in init_body also emits `ret void`.  `init_slots`
//         must be in 0..1048576 (0 is clamped to 1).  When init_body is
//         non-empty, a user function named `__x_native_init` is rejected as
//         reserved (parity with stage1_native; LLVM symbols are otherwise
//         index-based so `@x_init` cannot collide with `@x_fn_<i>`).
//       * When `prog.main_name` resolves, the `@main` wrapper calls
//         `call void @x_init()` once before calling the user main function
//         whenever init_body is non-empty.  When init_body is empty, no init
//         function or call is emitted and the wrapper text is unchanged.
//   - Records (record metadata from `prog.records`, plus i_record_new,
//     i_typed_field_get and i_typed_field_set):
//       * Record values are heap-allocated pointer objects referenced from i64
//         slots (ptrtoint/inttoptr), giving the same reference/aliasing
//         semantics as the C23 backend: i_move, parameters, returns and
//         record fields copy the pointer, and a field assignment mutates the
//         shared object visible through every alias.  Each record object is a
//         flat block of `rm_fields.length()` eight-byte i64 field slots
//         allocated with `@calloc` through the emitted internal helper
//         `@x_rec_alloc` (null allocation traps via `llvm.trap`); it is never
//         freed, matching the C runtime's managed objects.  Empty records
//         still allocate one eight-byte slot so every construction has a
//         distinct non-null identity.
//       * Field representation: int, bool, char, string pointers and nested
//         record pointers are stored as i64; float fields are stored as the
//         exact IEEE-754 double bit pattern (`bitcast double to i64` on store,
//         `bitcast i64 to double` on load).  Non-float slots keep the existing
//         i64 representation.
//       * Because XIR record metadata (`Stage1XirRecordMeta`) carries only field
//         names, field storage kinds are inferred across the whole program
//         from every use: i_record_new argument slot kinds, i_typed_field_get
//         destination slot kinds and i_typed_field_set value slot kinds.
//         A field observed as float cannot also be observed as non-float or
//         unknown (unknown provenance could hold a non-float pointer value),
//         and a field cannot mix distinct known non-float scalar kinds
//         (int/bool/char); such mixes fail with `le_kind_mismatch`.  Unknown
//         slot kinds alongside one known non-float kind are accepted and use
//         i64 storage (this covers strings, nested record pointers and
//         untyped values).  An untouched field defaults to i64 storage.
//       * Validation: record ids and field names must match the metadata
//         (unknown ids fail `le_unknown_record`; out-of-range indices, name /
//         index mismatches and wrong i_record_new arity fail `le_bad_field`);
//         duplicate record names/ids or duplicate field names fail
//         `le_invalid_program`.  Record destination/object/value slots must
//         use non-float slots where a record pointer or non-float field is
//         expected and float slots for float field values; mismatches fail
//         `le_kind_mismatch`.  Out-of-range slots fail `le_bad_slot`.
//       * Record construction uses positional fields in `rm_fields` order,
//         matching the lowerer.  Strings stored in non-float
//         fields print through `i_builtin print` as NativeString pointers, but
//         string provenance is not tracked through record fields, so string
//         comparisons/length on field-derived slots are rejected (linear
//         provenance stays false).  Nested record pointers can be passed back
//         to i_typed_field_get/i_typed_field_set as object slots.
//       * Limits (typed errors, never silent miscompilation): untyped field
//         assignment (i_field_set) and member access (i_member_get/
//         i_member_set) are rejected with `le_unsupported_instr`; records and
//         choices in init_body (constant initializers) are rejected with
//         `le_unsupported_program`, and program globals only carry scalar
//         kinds (X record/choice constants lower to init_body and are
//         rejected).  Record provenance is not tracked through scalar globals
//         or calls.  Record objects carry no runtime type tag or null check
//         beyond the allocation trap, so field accesses trust statically
//         validated XIR record values.  Records cannot be stored in scalar
//         program globals.
//       * The emitted LLVM module declares `declare ptr @calloc(i64, i64)` and
//         emits `define internal ptr @x_rec_alloc(i64 %n)` only when record or
//         choice construction is emitted (choices share the helper); modules
//         without record/choice construction keep byte-identical text (an
//         optional `; records: ...` banner comment is added only when record
//         instructions are emitted, and `; choices: ...` only when choice
//         instructions are emitted).
//   - Choices (choice metadata from `prog.choices`, plus i_choice_new,
//     i_choice_test and choice-pattern payload extraction via i_field_get):
//       * Choice values are heap-allocated tagged pointer objects referenced
//         from i64 slots (ptrtoint/inttoptr), with the same reference/aliasing
//         semantics as records: i_move, parameters, returns and payload fields
//         copy the pointer.  Each object is a flat block of `1 + payload
//         count` eight-byte i64 slots allocated through the shared internal
//         helper `@x_rec_alloc` (libc `@calloc`; null allocation traps via
//         `llvm.trap`) and never freed.  Slot 0 holds the tag
//         `choice_id * 2^32 + variant_id` (both ids validated in 0..2^31-1 so
//         the tag is a non-negative i64 constant unique across choices and
//         variants); slots 1..N hold the variant payload fields in
//         `vm_fields` order, matching the C runtime's variant field indexing.
//         Empty variants still allocate one tag slot, so every construction
//         has a distinct non-null identity.
//       * Payload representation: int, bool, char, string pointers and nested
//         record/choice pointers are stored as i64; float payloads are stored
//         as the exact IEEE-754 double bit pattern (`bitcast double to i64` on
//         store, `bitcast i64 to double` on load), exactly like record fields.
//       * Payload storage kinds are inferred across the whole program from
//         every i_choice_new field slot kind and every i_field_get destination
//         slot kind (metadata carries field names only), with the same mixing
//         rules as record fields: float cannot mix with non-float/unknown,
//         distinct known non-float scalar kinds cannot mix, unknown alongside
//         one known non-float kind uses i64 storage, untouched fields default
//         to i64; mixes fail with `le_kind_mismatch`.
//       * i_choice_new: validates a non-float destination slot, known choice
//         id (`le_unknown_choice`), known variant id (`le_bad_variant`), field
//         count against the variant metadata (`le_bad_field`) and in-range
//         field slots (`le_bad_slot`); emits `@x_rec_alloc(1 + N)`, stores the
//         tag at object word 0, stores each payload at word `j + 1`
//         (bitcasting float payloads) and stores ptrtoint in dst.
//       * i_choice_test: validates a non-float/non-char boolean destination
//         slot and non-float source choice-pointer slot, known choice/variant,
//         then loads the tag word and stores canonical i64 0/1 (`icmp eq` +
//         `zext`) in dst.
//       * i_field_get (payload extraction): accepted only when the object slot
//         is statically known to hold a specific choice variant.  Variant
//         knowledge is tracked linearly per slot: i_choice_new marks dst with
//         its variant, i_move copies knowledge, and a fall-through from
//         i_jump_if_false on an i_choice_test result marks the tested source
//         slot with the tested variant; every XIR label resets variant and
//         pending-test knowledge (conservative across control-flow joins).
//         The index must be in range for the known variant (`le_bad_field`),
//         and dst kind must match the inferred payload storage kind
//         (`le_kind_mismatch`); the emitter loads payload word `index + 1`
//         (bitcasting float payloads).  This covers the exact `when` matching
//         sequence the lowerer emits (i_choice_test, i_jump_if_false,
//         i_field_get, labels/jumps).  i_field_get on a slot without static
//         variant knowledge, i_field_set and generic member access
//         (i_member_get/i_member_set) are rejected with `le_unsupported_instr`.
//       * i_fail (lowered `when` no-match paths and runtime panics) branches
//         to the shared trap block (`@llvm.trap()` + `unreachable`); the panic
//         message text is not printed, and reaching it aborts.
//       * Validation and limits: duplicate choice ids/names, duplicate variant
//         ids/names, duplicate variant field names, empty names and ids
//         outside 0..2^31-1 fail `le_invalid_program`; unknown choice ids fail
//         `le_unknown_choice`; unknown variant ids fail `le_bad_variant`.
//         Choice objects carry no runtime kind/null check beyond the tag
//         comparison, so tests/extractions trust statically validated XIR
//         choice values.  String provenance is not tracked through payload
//         fields: payload strings print through `i_builtin print`, but string
//         comparisons/length on payload-derived slots are rejected.  Choices
//         cannot be stored in scalar program globals and choice instructions
//         in init_body (constant initializers) are rejected with
//         `le_unsupported_program`.
//       * Choice construction reuses the existing libc `@calloc` declaration
//         and `@x_rec_alloc` helper (no new runtime dependency); they are
//         emitted only when record or choice construction is used.  An
//         optional `; choices: ...` banner comment is added only when choice
//         instructions are emitted, so modules without choices keep
//         byte-identical text.
//   - If `prog.main_name` names a zero-parameter function in the program, a
//     wrapper `define i32 @main()` calls it as `@x_fn_<index>`.  When the
//     main function's return kind is sk_int, sk_bool or sk_char, its i64
//     result is truncated to i32 and returned as the process status
//     (`%status = trunc i64 %result to i32; ret i32 %status`); otherwise
//     (unit/unknown/float) the wrapper returns 0 (a float main's `double`
//     result is ignored, matching the C runtime's `(void)x_fn_main();`).  If
//     `main_name` is empty or does not resolve to a function, no wrapper is
//     emitted (library module).
//
// Function symbols are always `@x_fn_<index>` (the order in prog.functions),
// following stage1_codegen's naming; the X-specific name is only used in
// diagnostics.  The module declares `@llvm.trap()` for guard paths.  No target
// triple is emitted by `emit_program`; callers that want one can use
// `emit_program_with_triple(prog, triple)` (allowed characters: ASCII letters,
// digits, `.`, `_`, `-`; empty triple omits the line).
//
// Module layout (deterministic):
//   [optional target triple]
//   declare void @llvm.trap()
//   [declare void @x_native_print_string(ptr)   if print is used]
//   [declare void @x_native_write_string(ptr)   if write_string is used]
//   [declare ptr @calloc(i64, i64)              if record/choice construction
//                                                or a heap-allocating string
//                                                op (concat/slice/int or char
//                                                to_string) is used]
//   [internal alloc helpers:
//      @x_rec_alloc      if record or choice construction is used
//      @x_str_alloc      if a heap-allocating string op is used]
//   [internal string helper definitions, fixed order and only when used:
//      @x_native_string_eq, @x_native_string_cmp, @x_native_string_length,
//      @x_native_string_offset, @x_native_string_get,
//      @x_native_string_concat, @x_native_string_slice,
//      @x_native_i64_to_string, @x_native_char_to_string]
//   [@x_str_0 = ... string globals, one per distinct string, if any]
//   [@x_bool_str_true / @x_bool_str_false bool formatting constants, if
//    i_to_string_value is used on a bool]
//   [@x_global_0 = ... program globals, one per program.globals entry, if any]
//   functions @x_fn_<i> in program order
//   [define internal void @x_init() init function, if init_body is non-empty]
//   [define i32 @main() wrapper, if main_name resolves]
//
// The string helper definitions are self-contained LLVM IR over the
// NativeString layout `{ i64 len; [len x i8] bytes }` (bytes at pointer
// offset 8); the heap-allocating helpers share `@x_str_alloc`, which allocates
// bytes through libc `@calloc` and traps on null.  The only external runtime
// dependencies are `@x_native_print_string` / `@x_native_write_string` (for
// print/write_string) and libc `@calloc` (for records/choices/string heap).
// Helpers are emitted only when the program uses the corresponding operation,
// so modules without the new string operations keep the exact previous text.
//
// Error model:
//   `stage1_emit_llvm_emit_program(prog)` returns
//   Result<string, Stage1EmitLlvmError>; it never throws for malformed or
//   unsupported input.  Errors carry a kind, function name/index, instruction
//   index (-1 when not instruction-specific) and a human-readable message.
//   Unsupported instructions, operators, char/float/string arithmetic or
//   bitwise combinations, mixed-kind mismatches (`kind_mismatch`), mixed or
//   unknown-kind string comparisons, non-string `length` arguments, mixed or
//   non-string concat/slice operands, invalid slice bounds, float `string()`
//   formatting, string-builder instructions, builtins other than
//   print/length/write_string, malformed print/length/write_string calls
//   (`bad_call`), unknown globals (`unknown_global`), duplicate/mismatched/
//   unsupported global declarations, unknown record ids (`unknown_record`), bad
//   record fields/arity (`bad_field`), record field kind mixing
//   (`kind_mismatch`), unknown choice ids (`unknown_choice`), unknown variant
//   ids (`bad_variant`), duplicate/invalid choice or variant metadata
//   (`invalid_program`), choice payload field kind mixing (`kind_mismatch`),
//   generic untyped field access without static choice context and field
//   assignment/member access (`unsupported_instr`), records/choices in
//   init_body (`unsupported_program`) and inline-asm blocks are rejected
//   rather than silently mistranslated.  Tuples, lists, maps, closures, boxes,
//   channels, type tests and builtins other than print/length/write_string are
//   outside this prototype; exception handling other than the non-throwing
//   jump_if_throw/rethrow protocol and trapping i_fail is rejected.
//
// Arithmetic and trap semantics (important):
//   X checks integer +, -, * and unary - overflow at runtime and panics in the
//   C backend.  This prototype emits plain wrapping LLVM `add`/`sub`/`mul`
//   (and `sub 0, x` for negation): NO nsw/nuw flags and no LLVM UB, so results
//   are well-defined mod 2^64, but overflow does NOT trap as it does in X's C
//   runtime.  Programs that rely on overflow panics are outside this subset.
//   Division by zero, INT64_MIN / -1, and shift counts outside 0..63 are
//   guarded and branch to a shared `bb.trap` block that calls `@llvm.trap()`
//   before `unreachable`, so no LLVM poison/UB occurs; valid-operand behavior
//   matches X: truncating signed division, remainder with dividend's sign,
//   remainder INT64_MIN % -1 == 0, wrapping 64-bit left shift, arithmetic
//   right shift.  Char comparisons use the same signed i64 icmp predicates.
//   Float arithmetic is plain IEEE-754 `fadd`/`fsub`/`fmul`/`fdiv` with no
//   fast-math flags (division by zero yields inf/NaN, never traps), unary
//   minus is `fneg` (sign-bit flip, preserving -0.0 and NaN sign), and float
//   comparisons are `fcmp` with oeq/une/olt/ole/ogt/oge so NaN is false for
//   all ordered comparisons and true for `!=`.  Float->int conversion is
//   guarded because LLVM `fptosi` is poison out of range/NaN while X panics:
//   the guard checks `d >= -2^63 && d < 2^63` using exact hex double bounds
//   and branches to the shared trap block otherwise.  Int->float is
//   `sitofp` (default round-to-nearest-even, matching C `(double)i`).
//
// Public API (module-qualified calls use the `stage1_emit_llvm.` prefix):
//   stage1_emit_llvm_emit_program(prog) -> Result<string, Stage1EmitLlvmError>
//   stage1_emit_llvm_emit_program_with_triple(prog, triple)
//       -> Result<string, Stage1EmitLlvmError>
//   stage1_emit_llvm_error_tag(kind) -> string
//
// Determinism: function order, slot order, instruction order, temporary names
// (`%t0`, `%t1`, ... per function), generated block names (`bb.<kind>.<n>`),
// string global numbering (function bodies in program order first, then
// init_body), program global numbering (program.globals order) and the fixed
// header/declaration/global/init layout depend only on the input program.

module stage1_emit_llvm

import bytes
import maps
import stage1_ast
import stage1_xir
import stage1_emit_llvm_xval

// ---------------------------------------------------------------- errors

choice Stage1EmitLlvmErrorKind {
    le_invalid_program,
    le_unsupported_program,
    le_unsupported_instr,
    le_unsupported_op,
    le_unsupported_slot,
    le_kind_mismatch,
    le_unknown_label,
    le_unknown_function,
    le_unknown_global,
    le_bad_call,
    le_bad_slot,
    le_unknown_record,
    le_bad_field,
    le_unknown_choice,
    le_bad_variant,
}

record Stage1EmitLlvmError {
    kind: Stage1EmitLlvmErrorKind,
    function_name: string,
    function_index: integer,
    instr_index: integer,
    message: string,
}

function stage1_emit_llvm_error_tag(kind: Stage1EmitLlvmErrorKind) -> string {
    when kind is {
        Stage1EmitLlvmErrorKind.le_invalid_program => { return "invalid_program" }
        Stage1EmitLlvmErrorKind.le_unsupported_program => { return "unsupported_program" }
        Stage1EmitLlvmErrorKind.le_unsupported_instr => { return "unsupported_instr" }
        Stage1EmitLlvmErrorKind.le_unsupported_op => { return "unsupported_op" }
        Stage1EmitLlvmErrorKind.le_unsupported_slot => { return "unsupported_slot" }
        Stage1EmitLlvmErrorKind.le_kind_mismatch => { return "kind_mismatch" }
        Stage1EmitLlvmErrorKind.le_unknown_label => { return "unknown_label" }
        Stage1EmitLlvmErrorKind.le_unknown_function => { return "unknown_function" }
        Stage1EmitLlvmErrorKind.le_unknown_global => { return "unknown_global" }
        Stage1EmitLlvmErrorKind.le_bad_call => { return "bad_call" }
        Stage1EmitLlvmErrorKind.le_bad_slot => { return "bad_slot" }
        Stage1EmitLlvmErrorKind.le_unknown_record => { return "unknown_record" }
        Stage1EmitLlvmErrorKind.le_bad_field => { return "bad_field" }
        Stage1EmitLlvmErrorKind.le_unknown_choice => { return "unknown_choice" }
        Stage1EmitLlvmErrorKind.le_bad_variant => { return "bad_variant" }
    }
    return "unknown"
}

function stage1_emit_llvm_fail(
    kind: Stage1EmitLlvmErrorKind,
    function_name: string,
    function_index: integer,
    instr_index: integer,
    message: string) {
    throw Stage1EmitLlvmError(
        kind: kind,
        function_name: function_name,
        function_index: function_index,
        instr_index: instr_index,
        message: message)
}

// ---------------------------------------------------------------- emission state

// Linear, per-slot static knowledge for choice values.  sv_known records the
// exact choice variant a slot is known to hold (from i_choice_new, i_move, or
// a successful i_choice_test fallthrough); cti_known records that a slot holds
// the boolean result of i_choice_test on cti_src for (cti_choice_id,
// cti_variant_id).  Both are reset at every XIR label because block entry can
// come from several predecessors (conservative, like slot_is_string).
record Stage1EmitLlvmSlotVariant {
    sv_known: boolean,
    sv_choice_id: integer,
    sv_variant_id: integer,
}

record Stage1EmitLlvmChoiceTestInfo {
    cti_known: boolean,
    cti_src: integer,
    cti_choice_id: integer,
    cti_variant_id: integer,
}

record Stage1EmitLlvmChoiceTrack {
    ct_variants: [Stage1EmitLlvmSlotVariant],
    ct_tests: [Stage1EmitLlvmChoiceTestInfo],
}

record Stage1EmitLlvmStringFormula {
    sf_const: boolean,
    sf_params: integer,
    sf_lists: integer,
}

record Stage1EmitLlvmStringField {
    sfs_record_id: integer,
    sfs_index: integer,
    sfs_is_string: boolean,
}

record Stage1EmitLlvmChoiceStringField {
    csf_choice_id: integer,
    csf_variant_id: integer,
    csf_index: integer,
    csf_is_string: boolean,
}

record Stage1EmitLlvmStringSummary {
    ssm_params: [boolean],
    ssm_param_lists: [boolean],
    ssm_param_nonstring: [boolean],
    ssm_ret: Stage1EmitLlvmStringFormula,
}

record Stage1EmitLlvmStringInfo {
    lsi_summaries: [Stage1EmitLlvmStringSummary],
    lsi_record_fields: [Stage1EmitLlvmStringField],
    lsi_choice_field_string: boolean,
    lsi_choice_fields: [Stage1EmitLlvmChoiceStringField],
    lsi_conflict: boolean,
}

record Stage1EmitLlvmMapSummary {
    msm_params: [boolean],
    msm_ret: boolean,
}

record Stage1EmitLlvmMapInfo {
    lmi_summaries: [Stage1EmitLlvmMapSummary],
}

record Stage1EmitLlvmState {
    next_temp: integer,
    next_block: integer,
    uses_trap: boolean,
    slot_is_string: [boolean],
    slot_list_is_string: [boolean],
    slot_iter_string: [boolean],
    slot_is_map: [boolean],
    slot_is_builder: [boolean],
    slot_maybe_string: [boolean],
    slot_is_thrown: [boolean],
    global_is_string: [boolean],
    choice_track: Stage1EmitLlvmChoiceTrack,
    string_info: Stage1EmitLlvmStringInfo,
    map_info: Stage1EmitLlvmMapInfo,
    fn_index: integer,
    gc_root_slots: [integer],
    gc_persistent: boolean,
}


// Inferred storage kind of one record field, collected across all uses in the
// program.  Bit mask: 1 float, 2 int, 4 bool, 8 char, 16 unknown.
record Stage1EmitLlvmRecordFieldKind {
    rfk_record_id: integer,
    rfk_index: integer,
    rfk_bits: integer,
}

// Inferred storage kind of one choice variant payload field, collected across
// all uses in the program.  Same bit mask as record fields.
record Stage1EmitLlvmChoiceFieldKind {
    cfk_choice_id: integer,
    cfk_variant_id: integer,
    cfk_index: integer,
    cfk_bits: integer,
}

// Module-wide helper usage flags, updated while function/init bodies are
// emitted and consulted when assembling the deterministic module layout.
// uses_record_alloc covers both record and choice construction: choices share
// the emitted internal @x_rec_alloc helper and libc @calloc.
record Stage1EmitLlvmChoiceSingleton {
    cs_choice_id: integer,
    cs_variant_id: integer,
    cs_tag: integer,
}

record Stage1EmitLlvmModuleState {
    uses_gc: boolean,
    fn_may_alloc: [boolean],
    init_may_alloc: boolean,
    choice_singletons: [Stage1EmitLlvmChoiceSingleton],
    uses_string_eq: boolean,
    uses_string_cmp: boolean,
    uses_string_length: boolean,
    uses_string_offset: boolean,
    uses_string_get: boolean,
    uses_string_concat: boolean,
    uses_string_slice: boolean,
    uses_int_to_string: boolean,
    uses_char_to_string: boolean,
    uses_bool_strings: boolean,
    uses_string_alloc: boolean,
    uses_write_string: boolean,
    uses_records: boolean,
    uses_record_alloc: boolean,
    uses_choices: boolean,
    uses_list: boolean,
    uses_builder: boolean,
    uses_realloc: boolean,
    uses_format_fixed: boolean,
    uses_float_to_string: boolean,
    uses_argument: boolean,
    uses_sqrt: boolean,
    uses_closure: boolean,
    uses_throw: boolean,
    uses_map: boolean,
    uses_iter: boolean,
    uses_read_stdin: boolean,
    uses_rt_tuple: boolean,
    is_release: boolean,
    closure_targets: [string],
    record_field_kinds: [Stage1EmitLlvmRecordFieldKind],
    choice_field_kinds: [Stage1EmitLlvmChoiceFieldKind],
    string_info: Stage1EmitLlvmStringInfo,
    map_info: Stage1EmitLlvmMapInfo,
}

function stage1_emit_llvm_bool_slots(count: integer) -> [boolean] {
    let mutable out: [boolean] = []
    while out.length() < count {
        out.push(false)
    }
    return out
}

function stage1_emit_llvm_slot_is_string(slots: [boolean], slot: integer) -> boolean {
    if slot >= 0 and slot < slots.length() then {
        return slots[slot]
    }
    return false
}

// ---------------------------------------------------------------- choice state

function stage1_emit_llvm_choice_unknown_variant() -> Stage1EmitLlvmSlotVariant {
    return Stage1EmitLlvmSlotVariant(sv_known: false, sv_choice_id: -1, sv_variant_id: -1)
}

function stage1_emit_llvm_choice_unknown_test() -> Stage1EmitLlvmChoiceTestInfo {
    return Stage1EmitLlvmChoiceTestInfo(
        cti_known: false, cti_src: -1, cti_choice_id: -1, cti_variant_id: -1)
}

function stage1_emit_llvm_choice_track_new(count: integer) -> Stage1EmitLlvmChoiceTrack {
    let mutable variants: [Stage1EmitLlvmSlotVariant] = []
    let mutable tests: [Stage1EmitLlvmChoiceTestInfo] = []
    let mutable i = 0
    while i < count {
        variants.push(Stage1EmitLlvmSlotVariant(
            sv_known: false, sv_choice_id: -1, sv_variant_id: -1))
        tests.push(Stage1EmitLlvmChoiceTestInfo(
            cti_known: false, cti_src: -1, cti_choice_id: -1, cti_variant_id: -1))
        i += 1
    }
    return Stage1EmitLlvmChoiceTrack(ct_variants: variants, ct_tests: tests)
}

function stage1_emit_llvm_choice_variant_at(
    track: Stage1EmitLlvmChoiceTrack,
    slot: integer) -> Stage1EmitLlvmSlotVariant {
    if slot >= 0 and slot < track.ct_variants.length() then {
        return track.ct_variants[slot]
    }
    return stage1_emit_llvm_choice_unknown_variant()
}

function stage1_emit_llvm_choice_clear_slot(mutable track: Stage1EmitLlvmChoiceTrack, slot: integer) {
    if slot >= 0 and slot < track.ct_variants.length() then {
        track.ct_variants[slot] = stage1_emit_llvm_choice_unknown_variant()
    }
    if slot >= 0 and slot < track.ct_tests.length() then {
        track.ct_tests[slot] = stage1_emit_llvm_choice_unknown_test()
    }
}

function stage1_emit_llvm_choice_reset_all(mutable track: Stage1EmitLlvmChoiceTrack) {
    let mutable i = 0
    while i < track.ct_variants.length() {
        track.ct_variants[i] = stage1_emit_llvm_choice_unknown_variant()
        i += 1
    }
    i = 0
    while i < track.ct_tests.length() {
        track.ct_tests[i] = stage1_emit_llvm_choice_unknown_test()
        i += 1
    }
}

function stage1_emit_llvm_choice_set_variant(
    mutable track: Stage1EmitLlvmChoiceTrack,
    slot: integer,
    choice_id: integer,
    variant_id: integer) {
    if slot >= 0 and slot < track.ct_variants.length() then {
        track.ct_variants[slot] = Stage1EmitLlvmSlotVariant(
            sv_known: true, sv_choice_id: choice_id, sv_variant_id: variant_id)
    }
    if slot >= 0 and slot < track.ct_tests.length() then {
        track.ct_tests[slot] = stage1_emit_llvm_choice_unknown_test()
    }
}

function stage1_emit_llvm_choice_set_test(
    mutable track: Stage1EmitLlvmChoiceTrack,
    dst: integer,
    src: integer,
    choice_id: integer,
    variant_id: integer) {
    if dst >= 0 and dst < track.ct_variants.length() then {
        track.ct_variants[dst] = stage1_emit_llvm_choice_unknown_variant()
    }
    if dst >= 0 and dst < track.ct_tests.length() then {
        track.ct_tests[dst] = Stage1EmitLlvmChoiceTestInfo(
            cti_known: true, cti_src: src, cti_choice_id: choice_id, cti_variant_id: variant_id)
    }
}

function stage1_emit_llvm_choice_copy_slot(
    mutable track: Stage1EmitLlvmChoiceTrack,
    dst: integer,
    src: integer) {
    if dst == src then {
        return
    }
    let sv = stage1_emit_llvm_choice_variant_at(track, src)
    let mutable test_info = stage1_emit_llvm_choice_unknown_test()
    if src >= 0 and src < track.ct_tests.length() then {
        test_info = track.ct_tests[src]
    }
    if dst >= 0 and dst < track.ct_variants.length() then {
        track.ct_variants[dst] = sv
    }
    if dst >= 0 and dst < track.ct_tests.length() then {
        track.ct_tests[dst] = test_info
    }
}

// After `i_jump_if_false` on a slot holding an i_choice_test result, the
// fall-through path is the test-true path, so the tested source slot is known
// to hold that choice variant until the next label resets knowledge.
function stage1_emit_llvm_choice_note_jump_false(
    mutable track: Stage1EmitLlvmChoiceTrack,
    test_slot: integer) {
    if test_slot < 0 or test_slot >= track.ct_tests.length() then {
        return
    }
    let info = track.ct_tests[test_slot]
    if not info.cti_known then {
        return
    }
    stage1_emit_llvm_choice_set_variant(track, info.cti_src, info.cti_choice_id, info.cti_variant_id)
}

function stage1_emit_llvm_fresh_temp(mutable st: Stage1EmitLlvmState) -> string {
    let name = "%t" + string(st.next_temp)
    st.next_temp += 1
    return name
}

function stage1_emit_llvm_fresh_block(mutable st: Stage1EmitLlvmState, prefix: string) -> string {
    let name = "bb." + prefix + "." + string(st.next_block)
    st.next_block += 1
    return name
}

function stage1_emit_llvm_label_name(label: integer) -> string {
    return "xL" + string(label)
}

// ---------------------------------------------------------------- validation helpers

function stage1_emit_llvm_find_function(functions: [Stage1XirFunc], name: string) -> integer {
    let mutable i = 0
    while i < functions.length() {
        if functions[i].xname == name then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_emit_llvm_find_global(globals: [string], name: string) -> integer {
    let mutable i = 0
    while i < globals.length() {
        if globals[i] == name then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_emit_llvm_labels_has(labels: [integer], label: integer) -> boolean {
    let mutable i = 0
    while i < labels.length() {
        if labels[i] == label then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_emit_llvm_collect_labels(fn: Stage1XirFunc, fn_index: integer) -> [integer] {
    let mutable labels: [integer] = []
    let mutable i = 0
    while i < fn.xbody.length() {
        when fn.xbody[i] is {
            Stage1XirInstr.i_label(label: lbl) => {
                if lbl < 0 then {
                    stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                        fn.xname, fn_index, i,
                        "label L" + string(lbl) + " in function '" + fn.xname + "' must be non-negative")
                }
                if stage1_emit_llvm_labels_has(labels, lbl) then {
                    stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                        fn.xname, fn_index, i,
                        "duplicate XIR label L" + string(lbl) + " in function '" + fn.xname + "'")
                }
                labels.push(lbl)
            }
            _ => { }
        }
        i += 1
    }
    return labels
}

function stage1_emit_llvm_slot_kind_at(fn: Stage1XirFunc, slot: integer) -> Stage1XirScalarKind {
    if slot >= 0 and slot < fn.xslot_kinds.length() then {
        return fn.xslot_kinds[slot]
    }
    return Stage1XirScalarKind.sk_unknown
}

function stage1_emit_llvm_kind_text(kind: Stage1XirScalarKind) -> string {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return "unknown" }
        Stage1XirScalarKind.sk_int => { return "int" }
        Stage1XirScalarKind.sk_float => { return "float" }
        Stage1XirScalarKind.sk_bool => { return "bool" }
        Stage1XirScalarKind.sk_char => { return "char" }
    }
    return "unknown"
}

function stage1_emit_llvm_kind_is_char(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_char => { return true }
        _ => { return false }
    }
    return false
}

function stage1_emit_llvm_kind_is_float(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_float => { return true }
        _ => { return false }
    }
    return false
}

function stage1_emit_llvm_kind_is_int(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_int => { return true }
        _ => { return false }
    }
    return false
}

function stage1_emit_llvm_kind_is_bool(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_bool => { return true }
        _ => { return false }
    }
    return false
}

// True for the known non-char scalar value kinds (int/bool/float).  Unknown
// is not treated as a known value kind so callers can stay lenient when kind
// metadata is missing.
function stage1_emit_llvm_kind_is_non_char_value(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_int => { return true }
        Stage1XirScalarKind.sk_bool => { return true }
        Stage1XirScalarKind.sk_float => { return true }
        _ => { return false }
    }
    return false
}

function stage1_emit_llvm_kind_is_known_value(kind: Stage1XirScalarKind) -> boolean {
    if stage1_emit_llvm_kind_is_char(kind) then {
        return true
    }
    return stage1_emit_llvm_kind_is_non_char_value(kind)
}

function stage1_emit_llvm_kind_is_unknown(kind: Stage1XirScalarKind) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_unknown => { return true }
        _ => { return false }
    }
    return false
}

// ---------------------------------------------------------------- global analysis

// Allowed program global kinds in the LLVM backend: sk_int, sk_bool, sk_char
// and sk_float (LLVM supports double globals, matching stage1_native float
// globals).  The
// lowerer assigns sk_unknown to string constants, so sk_unknown is accepted
// only when init_body initializes the global from a string constant and never
// from a non-string value (the same rule as stage1_native).
function stage1_emit_llvm_global_kind_allowed(
    kind: Stage1XirScalarKind,
    is_string: boolean,
    has_nonstring: boolean) -> boolean {
    when kind is {
        Stage1XirScalarKind.sk_int => { return true }
        Stage1XirScalarKind.sk_bool => { return true }
        Stage1XirScalarKind.sk_char => { return true }
        Stage1XirScalarKind.sk_float => { return true }
        Stage1XirScalarKind.sk_unknown => { return true }
    }
    return false
}

// Dataflow over program.init_body: returns parallel arrays (is_string,
// has_nonstring) indexed by global.  A global assigned a value from a string
// slot (const_string, i_move, another string global, i_concat_string, string
// `+`, i_slice_get of a string, or i_to_string_value) is marked string; any
// other i_set_global marks has_nonstring.
function stage1_emit_llvm_analyze_init_globals(prog: Stage1XirProgram) -> ([boolean], [boolean]) {
    let n = prog.globals.length()
    let mutable is_string: [boolean] = []
    let mutable has_nonstring: [boolean] = []
    let mutable i = 0
    while i < n {
        is_string.push(false)
        has_nonstring.push(false)
        i += 1
    }
    let body = prog.init_body
    if body.length() == 0 then {
        return (is_string, has_nonstring)
    }
    let mutable nslots = prog.init_slots
    if nslots < 1 then {
        nslots = 1
    }
    let mutable slots: [boolean] = stage1_emit_llvm_bool_slots(nslots)
    let mutable bi = 0
    while bi < body.length() {
        when body[bi] is {
            Stage1XirInstr.i_const_string(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then {
                    slots[p.dst] = true
                }
            }
            Stage1XirInstr.i_move(payload: p) => {
                let mutable v = false
                if p.src >= 0 and p.src < nslots then {
                    v = slots[p.src]
                }
                if p.dst >= 0 and p.dst < nslots then {
                    slots[p.dst] = v
                }
            }
            Stage1XirInstr.i_get_global(payload: p) => {
                let gi = stage1_emit_llvm_find_global(prog.globals, p.name)
                let mutable v = false
                if gi >= 0 and gi < n then {
                    v = is_string[gi]
                }
                if p.dst >= 0 and p.dst < nslots then {
                    slots[p.dst] = v
                }
            }
            Stage1XirInstr.i_set_global(payload: p) => {
                let gi = stage1_emit_llvm_find_global(prog.globals, p.name)
                if gi >= 0 and gi < n then {
                    let mutable src_str = false
                    if p.src >= 0 and p.src < nslots then {
                        src_str = slots[p.src]
                    }
                    if src_str then {
                        is_string[gi] = true
                    } else {
                        has_nonstring[gi] = true
                    }
                }
            }
            Stage1XirInstr.i_const_int(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { slots[p.dst] = false }
            }
            Stage1XirInstr.i_const_bool(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { slots[p.dst] = false }
            }
            Stage1XirInstr.i_const_char(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { slots[p.dst] = false }
            }
            Stage1XirInstr.i_const_float_bits(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { slots[p.dst] = false }
            }
            Stage1XirInstr.i_unary(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { slots[p.dst] = false }
            }
            Stage1XirInstr.i_binary(payload: p) => {
                let mutable v = false
                if p.op == "+" and p.left >= 0 and p.left < nslots and p.right >= 0 and p.right < nslots then {
                    v = slots[p.left] and slots[p.right]
                }
                if p.dst >= 0 and p.dst < nslots then { slots[p.dst] = v }
            }
            Stage1XirInstr.i_concat_string(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { slots[p.dst] = true }
            }
            Stage1XirInstr.i_slice_get(payload: p) => {
                let mutable v = false
                if p.obj >= 0 and p.obj < nslots then {
                    v = slots[p.obj]
                }
                if p.dst >= 0 and p.dst < nslots then { slots[p.dst] = v }
            }
            Stage1XirInstr.i_to_string_value(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { slots[p.dst] = true }
            }
            Stage1XirInstr.i_typed_string_get(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { slots[p.dst] = false }
            }
            Stage1XirInstr.i_as_type(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { slots[p.dst] = false }
            }
            Stage1XirInstr.i_call(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { slots[p.dst] = false }
            }
            Stage1XirInstr.i_builtin(payload: p) => {
                if p.dst >= 0 and p.dst < nslots then { slots[p.dst] = false }
            }
            _ => { }
        }
        bi += 1
    }
    return (is_string, has_nonstring)
}

// ---------------------------------------------------------------- string taint analysis

function stage1_emit_llvm_string_formula_zero() -> Stage1EmitLlvmStringFormula {
    return Stage1EmitLlvmStringFormula(sf_const: false, sf_params: 0, sf_lists: 0)
}

function stage1_emit_llvm_string_formula_const() -> Stage1EmitLlvmStringFormula {
    return Stage1EmitLlvmStringFormula(sf_const: true, sf_params: 0, sf_lists: 0)
}

function stage1_emit_llvm_string_formula_merge(
    a: Stage1EmitLlvmStringFormula,
    b: Stage1EmitLlvmStringFormula) -> Stage1EmitLlvmStringFormula {
    return Stage1EmitLlvmStringFormula(
        sf_const: a.sf_const or b.sf_const,
        sf_params: a.sf_params | b.sf_params,
        sf_lists: a.sf_lists | b.sf_lists)
}

function stage1_emit_llvm_string_formula_may(f: Stage1EmitLlvmStringFormula) -> boolean {
    return f.sf_const or f.sf_params != 0 or f.sf_lists != 0
}

function stage1_emit_llvm_string_formula_equal(
    a: Stage1EmitLlvmStringFormula,
    b: Stage1EmitLlvmStringFormula) -> boolean {
    return a.sf_const == b.sf_const and a.sf_params == b.sf_params and a.sf_lists == b.sf_lists
}

function stage1_emit_llvm_string_formula_at(
    arr: [Stage1EmitLlvmStringFormula],
    idx: integer) -> Stage1EmitLlvmStringFormula {
    if idx >= 0 and idx < arr.length() then {
        return arr[idx]
    }
    return stage1_emit_llvm_string_formula_zero()
}

function stage1_emit_llvm_string_formula_apply(
    ret: Stage1EmitLlvmStringFormula,
    arg_vals: [Stage1EmitLlvmStringFormula],
    arg_lists: [Stage1EmitLlvmStringFormula]) -> Stage1EmitLlvmStringFormula {
    let mutable r = Stage1EmitLlvmStringFormula(
        sf_const: ret.sf_const, sf_params: 0, sf_lists: 0)
    let mutable i = 0
    while i < arg_vals.length() and i < 62 {
        let bit = 1 << i
        if (ret.sf_params & bit) != 0 then {
            r = stage1_emit_llvm_string_formula_merge(r, arg_vals[i])
        }
        if (ret.sf_lists & bit) != 0 then {
            r = stage1_emit_llvm_string_formula_merge(r, arg_lists[i])
        }
        i += 1
    }
    return r
}

function stage1_emit_llvm_string_formula_actual(
    f: Stage1EmitLlvmStringFormula,
    summary: Stage1EmitLlvmStringSummary) -> boolean {
    if f.sf_const then {
        return true
    }
    let mutable i = 0
    while i < summary.ssm_params.length() and i < 62 {
        let bit = 1 << i
        if (f.sf_params & bit) != 0 and summary.ssm_params[i] then {
            return true
        }
        if (f.sf_lists & bit) != 0 and summary.ssm_param_lists[i] then {
            return true
        }
        i += 1
    }
    return false
}

function stage1_emit_llvm_field_string_index(
    fields: [Stage1EmitLlvmStringField],
    record_id: integer,
    index: integer) -> integer {
    let mutable i = 0
    while i < fields.length() {
        if fields[i].sfs_record_id == record_id and fields[i].sfs_index == index then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_emit_llvm_field_string_is(
    fields: [Stage1EmitLlvmStringField],
    record_id: integer,
    index: integer) -> boolean {
    let idx = stage1_emit_llvm_field_string_index(fields, record_id, index)
    if idx >= 0 then {
        return fields[idx].sfs_is_string
    }
    return false
}

function stage1_emit_llvm_field_string_mark(
    mutable fields: [Stage1EmitLlvmStringField],
    record_id: integer,
    index: integer) -> boolean {
    let idx = stage1_emit_llvm_field_string_index(fields, record_id, index)
    if idx >= 0 and not fields[idx].sfs_is_string then {
        fields[idx] = Stage1EmitLlvmStringField(
            sfs_record_id: record_id,
            sfs_index: index,
            sfs_is_string: true)
        return true
    }
    return false
}

// Whole-program string provenance analysis.  For every function we compute a
// return formula over its parameter string / string-list-element properties;
// call sites instantiate that formula with the actual argument formulas, so
// generic identity/pair_second/first-style functions keep precise string
// provenance per call instead of tainting a function globally.  Record field
// stringness and a conservative choice payload flag are iterated to a fixed
// point alongside function summaries.
function stage1_emit_llvm_analyze_string_info(prog: Stage1XirProgram) -> Stage1EmitLlvmStringInfo {
    let (global_is_string, _unused_nonstring) = stage1_emit_llvm_analyze_init_globals(prog)
    let mutable summaries: [Stage1EmitLlvmStringSummary] = []
    let mutable fi = 0
    while fi < prog.functions.length() {
        let fn = prog.functions[fi]
        let mutable ps: [boolean] = []
        let mutable pl: [boolean] = []
        let mutable pn: [boolean] = []
        let mutable pi = 0
        while pi < fn.xparams.length() {
            ps.push(false)
            pl.push(false)
            pn.push(false)
            pi += 1
        }
        summaries.push(Stage1EmitLlvmStringSummary(
            ssm_params: ps,
            ssm_param_lists: pl,
            ssm_param_nonstring: pn,
            ssm_ret: stage1_emit_llvm_string_formula_zero()))
        fi += 1
    }
    let mutable conflict = false
    let mutable record_fields: [Stage1EmitLlvmStringField] = []
    let mutable ri = 0
    while ri < prog.records.length() {
        let rm = prog.records[ri]
        let mutable rfi = 0
        while rfi < rm.rm_fields.length() {
            record_fields.push(Stage1EmitLlvmStringField(
                sfs_record_id: rm.rm_id, sfs_index: rfi, sfs_is_string: false))
            rfi += 1
        }
        ri += 1
    }
    let mutable choice_fields: [Stage1EmitLlvmChoiceStringField] = []
    ri = 0
    while ri < prog.choices.length() {
        let cm = prog.choices[ri]
        let mutable cvi = 0
        while cvi < cm.cm_variants.length() {
            let vm = cm.cm_variants[cvi]
            let mutable cfi = 0
            while cfi < vm.vm_fields.length() {
                choice_fields.push(Stage1EmitLlvmChoiceStringField(
                    csf_choice_id: cm.cm_id, csf_variant_id: vm.vm_id,
                    csf_index: cfi, csf_is_string: false))
                cfi += 1
            }
            cvi += 1
        }
        ri += 1
    }
    let closure_names = stage1_emit_llvm_collect_closure_targets(prog)
    let mutable closure_is_target: [boolean] = []
    let mutable ctfi = 0
    while ctfi < prog.functions.length() {
        let mutable ct_hit = false
        let mutable ctj = 0
        while ctj < closure_names.length() {
            if closure_names[ctj] == prog.functions[ctfi].xname then { ct_hit = true }
            ctj += 1
        }
        closure_is_target.push(ct_hit)
        ctfi += 1
    }
    let mutable choice_any_string = false
    let mutable changed = true
    let mutable guard = 0
    while changed and guard < 80 {
        changed = false
        fi = 0
        while fi < prog.functions.length() {
            let fn = prog.functions[fi]
            let nslots = fn.xnslots
            let mutable vals: [Stage1EmitLlvmStringFormula] = []
            let mutable lists: [Stage1EmitLlvmStringFormula] = []
            let mutable iters: [Stage1EmitLlvmStringFormula] = []
            let mutable tup1: [boolean] = []
            let mutable si = 0
            while si < nslots {
                vals.push(stage1_emit_llvm_string_formula_zero())
                lists.push(stage1_emit_llvm_string_formula_zero())
                iters.push(stage1_emit_llvm_string_formula_zero())
                tup1.push(false)
                si += 1
            }
            let mutable ctrack = stage1_emit_llvm_choice_track_new(nslots)
            let mutable pi = 0
            while pi < fn.xparams.length() {
                let ps = fn.xparams[pi]
                let pk = stage1_emit_llvm_slot_kind_at(fn, ps)
                if ps >= 0 and ps < nslots and pi < 62 and stage1_emit_llvm_kind_is_unknown(pk) then {
                    let bit = 1 << pi
                    vals[ps] = stage1_emit_llvm_string_formula_merge(
                        vals[ps],
                        Stage1EmitLlvmStringFormula(sf_const: false, sf_params: bit, sf_lists: 0))
                    lists[ps] = stage1_emit_llvm_string_formula_merge(
                        lists[ps],
                        Stage1EmitLlvmStringFormula(sf_const: false, sf_params: 0, sf_lists: bit))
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
                    Stage1XirInstr.i_make_range(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_is_type(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_as_type(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_to_string_value(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_concat_string(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_make_list(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_make_map(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_make_tuple(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_index_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_typed_index_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_typed_string_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_typed_list_length(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_typed_builder_to_string(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_slice_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_field_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_typed_field_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_member_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_record_new(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_choice_new(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_choice_test(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_tuple_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_call(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_call_closure(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_make_closure(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_box_new(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_box_get(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_channel_new(dst: d) => { dst = d }
                    Stage1XirInstr.i_channel_receive(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_builtin(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_inline_asm(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_method_call(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_iter_new(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_iter_step(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_get_global(payload: p) => { dst = p.dst }
                    Stage1XirInstr.i_get_thrown(dst: d) => { dst = d }
                    _ => { }
                }
                let mutable new_val = stage1_emit_llvm_string_formula_zero()
                let mutable new_list = stage1_emit_llvm_string_formula_zero()
                let mutable new_iter = stage1_emit_llvm_string_formula_zero()
                let mutable new_tup1 = false
                when instr is {
                    Stage1XirInstr.i_label(label: _lbl) => {
                        stage1_emit_llvm_choice_reset_all(ctrack)
                    }
                    Stage1XirInstr.i_const_string(payload: p) => {
                        new_val = stage1_emit_llvm_string_formula_const()
                    }
                    Stage1XirInstr.i_move(payload: p) => {
                        new_val = stage1_emit_llvm_string_formula_at(vals, p.src)
                        new_list = stage1_emit_llvm_string_formula_at(lists, p.src)
                        new_iter = stage1_emit_llvm_string_formula_at(iters, p.src)
                        if p.src >= 0 and p.src < nslots then { new_tup1 = tup1[p.src] }
                        stage1_emit_llvm_choice_copy_slot(ctrack, p.dst, p.src)
                    }
                    Stage1XirInstr.i_binary(payload: p) => {
                        if p.op == "+" then {
                            new_val = stage1_emit_llvm_string_formula_merge(
                                stage1_emit_llvm_string_formula_at(vals, p.left),
                                stage1_emit_llvm_string_formula_at(vals, p.right))
                        }
                    }
                    Stage1XirInstr.i_to_string_value(payload: _p) => {
                        new_val = stage1_emit_llvm_string_formula_const()
                    }
                    Stage1XirInstr.i_concat_string(payload: _p) => {
                        new_val = stage1_emit_llvm_string_formula_const()
                    }
                    Stage1XirInstr.i_slice_get(payload: p) => {
                        new_val = stage1_emit_llvm_string_formula_at(vals, p.obj)
                        new_list = stage1_emit_llvm_string_formula_at(lists, p.obj)
                    }
                    Stage1XirInstr.i_make_list(payload: p) => {
                        let mutable f = stage1_emit_llvm_string_formula_zero()
                        let mutable j = 0
                        while j < p.items.length() {
                            f = stage1_emit_llvm_string_formula_merge(
                                f, stage1_emit_llvm_string_formula_at(vals, p.items[j]))
                            j += 1
                        }
                        new_list = f
                    }
                    Stage1XirInstr.i_index_get(payload: p) => {
                        new_val = stage1_emit_llvm_string_formula_at(lists, p.obj)
                    }
                    Stage1XirInstr.i_typed_index_get(payload: p) => {
                        new_val = stage1_emit_llvm_string_formula_at(lists, p.obj)
                    }
                    Stage1XirInstr.i_iter_new(payload: p) => {
                        new_iter = stage1_emit_llvm_string_formula_at(lists, p.src)
                    }
                    Stage1XirInstr.i_iter_step(payload: p) => {
                        if p.value >= 0 and p.value < nslots then {
                            vals[p.value] = stage1_emit_llvm_string_formula_at(iters, p.iter)
                        }
                        if p.key >= 0 and p.key < nslots then {
                            vals[p.key] = stage1_emit_llvm_string_formula_zero()
                        }
                    }
                    Stage1XirInstr.i_tuple_get(payload: p) => {
                        if p.index == 1 and p.obj >= 0 and p.obj < nslots and tup1[p.obj] then {
                            new_val = stage1_emit_llvm_string_formula_const()
                        }
                    }
                    Stage1XirInstr.i_typed_builder_to_string(payload: _p) => {
                        new_val = stage1_emit_llvm_string_formula_const()
                    }
                    Stage1XirInstr.i_method_call(payload: p) => {
                        if p.name == "to_string" then {
                            new_val = stage1_emit_llvm_string_formula_const()
                        }
                    }
                    Stage1XirInstr.i_typed_field_get(payload: p) => {
                        if stage1_emit_llvm_field_string_is(record_fields, p.record_id, p.index) then {
                            new_val = stage1_emit_llvm_string_formula_const()
                        }
                    }

                    Stage1XirInstr.i_record_new(payload: p) => {
                        let mutable j = 0
                        while j < p.fields.length() {
                            if stage1_emit_llvm_string_formula_actual(
                                stage1_emit_llvm_string_formula_at(vals, p.fields[j]), summaries[fi]) then {
                                if stage1_emit_llvm_field_string_mark(record_fields, p.record_id, j) then {
                                    changed = true
                                }
                            }
                            j += 1
                        }
                    }
                    Stage1XirInstr.i_typed_field_set(payload: p) => {
                        if stage1_emit_llvm_string_formula_actual(
                            stage1_emit_llvm_string_formula_at(vals, p.value), summaries[fi]) then {
                            if stage1_emit_llvm_field_string_mark(record_fields, p.record_id, p.index) then {
                                changed = true
                            }
                        }
                    }
                    Stage1XirInstr.i_choice_new(payload: p) => {
                        let mutable j = 0
                        while j < p.fields.length() {
                            if stage1_emit_llvm_string_formula_may(
                                stage1_emit_llvm_string_formula_at(vals, p.fields[j])) then {
                                if not choice_any_string then {
                                    choice_any_string = true
                                    changed = true
                                }
                                if stage1_emit_llvm_choice_field_string_mark(
                                    choice_fields, p.choice_id, p.variant_id, j) then {
                                    changed = true
                                }
                            }
                            j += 1
                        }
                        stage1_emit_llvm_choice_set_variant(ctrack, p.dst, p.choice_id, p.variant_id)
                    }
                    Stage1XirInstr.i_choice_test(payload: p) => {
                        stage1_emit_llvm_choice_set_test(ctrack, p.dst, p.src, p.choice_id, p.variant_id)
                    }
                    Stage1XirInstr.i_jump_if_false(payload: p) => {
                        stage1_emit_llvm_choice_note_jump_false(ctrack, p.src)
                    }
                    Stage1XirInstr.i_field_get(payload: p) => {
                        let sv = stage1_emit_llvm_choice_variant_at(ctrack, p.obj)
                        if sv.sv_known then {
                            if stage1_emit_llvm_choice_field_is_string(
                                choice_fields, sv.sv_choice_id, sv.sv_variant_id, p.index) then {
                                new_val = stage1_emit_llvm_string_formula_const()
                            }
                        }
                        stage1_emit_llvm_choice_clear_slot(ctrack, p.dst)
                    }
                    Stage1XirInstr.i_field_set(payload: p) => {
                        if stage1_emit_llvm_string_formula_may(
                            stage1_emit_llvm_string_formula_at(vals, p.value)) then {
                            if not choice_any_string then {
                                choice_any_string = true
                                changed = true
                            }
                        }
                    }
                    Stage1XirInstr.i_get_global(payload: p) => {
                        let gi = stage1_emit_llvm_find_global(prog.globals, p.name)
                        if gi >= 0 and gi < global_is_string.length() and global_is_string[gi] then {
                            new_val = stage1_emit_llvm_string_formula_const()
                        }
                    }
                    Stage1XirInstr.i_as_type(payload: p) => {
                        when p.ty is {
                            Stage1XirTypetest.tt_string => {
                                new_val = stage1_emit_llvm_string_formula_const()
                            }
                            _ => { }
                        }
                    }
                    Stage1XirInstr.i_builtin(payload: p) => {
                        if p.name == "format_fixed" or p.name == "strings.fixed" or p.name == "_runtime_format_fixed" or p.name == "argument_string" or p.name == "read_stdin_all" or p.name == "strings.join" or p.name == "strings.pad_left" or p.name == "_runtime_format_scientific" or p.name == "_runtime_bytes_to_string" then {
                            new_val = stage1_emit_llvm_string_formula_const()
                        }
                        if p.name == "_runtime_os_environment" or p.name == "_runtime_fs_read_all" then {
                            new_tup1 = true
                        }
                    }
                    Stage1XirInstr.i_call(payload: p) => {
                        let ci = stage1_emit_llvm_find_function(prog.functions, p.name)
                        if ci >= 0 then {
                            let mutable summary = summaries[ci]
                            let mutable argv: [Stage1EmitLlvmStringFormula] = []
                            let mutable argl: [Stage1EmitLlvmStringFormula] = []
                            let mutable j = 0
                            while j < p.args.length() {
                                argv.push(stage1_emit_llvm_string_formula_at(vals, p.args[j]))
                                argl.push(stage1_emit_llvm_string_formula_at(lists, p.args[j]))
                                j += 1
                            }
                            new_val = stage1_emit_llvm_string_formula_apply(summary.ssm_ret, argv, argl)
                            j = 0
                            while j < p.args.length() and j < summary.ssm_params.length() {
                                let callee_fn = prog.functions[ci]
                                let callee_pk = stage1_emit_llvm_slot_kind_at(callee_fn, callee_fn.xparams[j])
                                let caller_summary = summaries[fi]
                                if stage1_emit_llvm_kind_is_unknown(callee_pk) and stage1_emit_llvm_string_formula_actual(stage1_emit_llvm_string_formula_at(vals, p.args[j]), caller_summary) and not summary.ssm_params[j] then {
                                    summary.ssm_params[j] = true
                                    changed = true
                                }
                                if stage1_emit_llvm_kind_is_unknown(callee_pk) and not stage1_emit_llvm_kind_is_unknown(stage1_emit_llvm_slot_kind_at(fn, p.args[j])) then {
                                    if not summary.ssm_param_nonstring[j] then {
                                        summary.ssm_param_nonstring[j] = true
                                        changed = true
                                    }
                                }
                                if j < summary.ssm_params.length() and j < summary.ssm_param_nonstring.length() and summary.ssm_params[j] and summary.ssm_param_nonstring[j] then {
                                    if not conflict then {
                                        conflict = true
                                        changed = true
                                    }
                                }
                                if stage1_emit_llvm_kind_is_unknown(callee_pk) and stage1_emit_llvm_string_formula_actual(stage1_emit_llvm_string_formula_at(lists, p.args[j]), caller_summary) and not summary.ssm_param_lists[j] then {
                                    summary.ssm_param_lists[j] = true
                                    changed = true
                                }
                                j += 1
                            }
                        }
                    }
                    Stage1XirInstr.i_call_closure(payload: p) => {
                        let mutable argv: [Stage1EmitLlvmStringFormula] = []
                        let mutable argl: [Stage1EmitLlvmStringFormula] = []
                        let mutable j = 0
                        while j < p.args.length() {
                            argv.push(stage1_emit_llvm_string_formula_at(vals, p.args[j].slot))
                            argl.push(stage1_emit_llvm_string_formula_at(lists, p.args[j].slot))
                            j += 1
                        }
                        let mutable ci = 0
                        while ci < summaries.length() {
                            if ci < closure_is_target.length() and closure_is_target[ci] then {
                                let applied = stage1_emit_llvm_string_formula_apply(
                                    summaries[ci].ssm_ret, argv, argl)
                                new_val = stage1_emit_llvm_string_formula_merge(new_val, applied)
                            }
                            ci += 1
                        }
                    }
                    _ => { }
                }
                if dst >= 0 and dst < nslots then {
                    let dst_kind_here = stage1_emit_llvm_slot_kind_at(fn, dst)
                    if stage1_emit_llvm_kind_is_known_value(dst_kind_here) then {
                        new_val = stage1_emit_llvm_string_formula_zero()
                        new_list = stage1_emit_llvm_string_formula_zero()
                        new_iter = stage1_emit_llvm_string_formula_zero()
                    }
                    vals[dst] = new_val
                    lists[dst] = new_list
                    iters[dst] = new_iter
                    tup1[dst] = new_tup1
                }
                ii += 1
            }
            let mutable ret_f = stage1_emit_llvm_string_formula_zero()
            let mutable bi2 = 0
            while bi2 < fn.xbody.length() {
                when fn.xbody[bi2] is {
                    Stage1XirInstr.i_return(value: rv) => {
                        when rv is {
                            Option.some(value: slot) => {
                                ret_f = stage1_emit_llvm_string_formula_merge(
                                    ret_f, stage1_emit_llvm_string_formula_at(vals, slot))
                            }
                            Option.none => { }
                        }
                    }
                    _ => { }
                }
                bi2 += 1
            }
            if stage1_emit_llvm_kind_is_known_value(fn.xret_kind) then {
                ret_f = stage1_emit_llvm_string_formula_zero()
            }
            let old = summaries[fi].ssm_ret
            if not stage1_emit_llvm_string_formula_equal(old, ret_f) then {
                summaries[fi] = Stage1EmitLlvmStringSummary(
                    ssm_params: summaries[fi].ssm_params,
                    ssm_param_lists: summaries[fi].ssm_param_lists,
                    ssm_param_nonstring: summaries[fi].ssm_param_nonstring,
                    ssm_ret: ret_f)
                changed = true
            }
            fi += 1
        }
        guard += 1
    }
    return Stage1EmitLlvmStringInfo(
        lsi_summaries: summaries,
        lsi_record_fields: record_fields,
        lsi_choice_field_string: choice_any_string,
        lsi_choice_fields: choice_fields,
        lsi_conflict: conflict)
}

function stage1_emit_llvm_string_info_record_field_is_string(
    info: Stage1EmitLlvmStringInfo,
    record_id: integer,
    index: integer) -> boolean {
    return stage1_emit_llvm_field_string_is(info.lsi_record_fields, record_id, index)
}

function stage1_emit_llvm_choice_field_string_find(
    fields: [Stage1EmitLlvmChoiceStringField],
    choice_id: integer,
    variant_id: integer,
    index: integer) -> integer {
    let mutable i = 0
    while i < fields.length() {
        if fields[i].csf_choice_id == choice_id and fields[i].csf_variant_id == variant_id and fields[i].csf_index == index then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_emit_llvm_choice_field_string_mark(
    mutable fields: [Stage1EmitLlvmChoiceStringField],
    choice_id: integer,
    variant_id: integer,
    index: integer) -> boolean {
    let pos = stage1_emit_llvm_choice_field_string_find(fields, choice_id, variant_id, index)
    if pos < 0 then {
        fields.push(Stage1EmitLlvmChoiceStringField(
            csf_choice_id: choice_id,
            csf_variant_id: variant_id,
            csf_index: index,
            csf_is_string: true))
        return true
    }
    if not fields[pos].csf_is_string then {
        fields[pos].csf_is_string = true
        return true
    }
    return false
}

function stage1_emit_llvm_choice_field_is_string(
    fields: [Stage1EmitLlvmChoiceStringField],
    choice_id: integer,
    variant_id: integer,
    index: integer) -> boolean {
    let pos = stage1_emit_llvm_choice_field_string_find(fields, choice_id, variant_id, index)
    if pos >= 0 then { return fields[pos].csf_is_string }
    return false
}

// Simple map-reachability analysis: marks slots holding maps and function
// parameters/returns carrying maps so index/binary/in/iterator lowering can
// choose map helpers instead of list helpers without runtime tags.
function stage1_emit_llvm_analyze_map_info(prog: Stage1XirProgram) -> Stage1EmitLlvmMapInfo {
    let mutable summaries: [Stage1EmitLlvmMapSummary] = []
    let mutable fi = 0
    while fi < prog.functions.length() {
        let fn = prog.functions[fi]
        let mutable ps: [boolean] = []
        let mutable pi = 0
        while pi < fn.xparams.length() {
            ps.push(false)
            pi += 1
        }
        summaries.push(Stage1EmitLlvmMapSummary(msm_params: ps, msm_ret: false))
        fi += 1
    }
    let mutable changed = true
    let mutable guard = 0
    while changed and guard < 40 {
        changed = false
        fi = 0
        while fi < prog.functions.length() {
            let fn = prog.functions[fi]
            let nslots = fn.xnslots
            let mutable maps: [boolean] = stage1_emit_llvm_bool_slots(nslots)
            let mutable pi = 0
            while pi < fn.xparams.length() {
                let ps = fn.xparams[pi]
                if ps >= 0 and ps < nslots and pi < summaries[fi].msm_params.length() then {
                    if summaries[fi].msm_params[pi] then { maps[ps] = true }
                }
                pi += 1
            }
            let mutable ii = 0
            while ii < fn.xbody.length() {
                let instr = fn.xbody[ii]
                when instr is {
                    Stage1XirInstr.i_make_map(payload: p) => {
                        if p.dst >= 0 and p.dst < nslots then { maps[p.dst] = true }
                    }
                    Stage1XirInstr.i_move(payload: p) => {
                        let mutable v = false
                        if p.src >= 0 and p.src < nslots then { v = maps[p.src] }
                        if p.dst >= 0 and p.dst < nslots then { maps[p.dst] = v }
                    }
                    Stage1XirInstr.i_call(payload: p) => {
                        let ci = stage1_emit_llvm_find_function(prog.functions, p.name)
                        let mutable retm = false
                        if ci >= 0 then {
                            retm = summaries[ci].msm_ret
                            let callee = prog.functions[ci]
                            let mutable j = 0
                            while j < p.args.length() and j < callee.xparams.length() {
                                let a = p.args[j]
                                let mutable am = false
                                if a >= 0 and a < nslots then { am = maps[a] }
                                if am and j < summaries[ci].msm_params.length() and not summaries[ci].msm_params[j] then {
                                    summaries[ci].msm_params[j] = true
                                    changed = true
                                }
                                j += 1
                            }
                        }
                        if p.dst >= 0 and p.dst < nslots then { maps[p.dst] = retm }
                    }
                    Stage1XirInstr.i_typed_field_get(payload: p) => {
                        if p.dst >= 0 and p.dst < nslots then { maps[p.dst] = false }
                    }
                    Stage1XirInstr.i_get_global(payload: g) => {
                        if g.dst >= 0 and g.dst < nslots then { maps[g.dst] = false }
                    }
                    _ => {
                        when stage1_emit_llvm_instr_dst_slot(instr) is {
                            Option.some(value: d) => {
                                if d >= 0 and d < nslots then { maps[d] = false }
                            }
                            Option.none => { }
                        }
                    }
                }
                ii += 1
            }
            let mutable retm = false
            let mutable bi = 0
            while bi < fn.xbody.length() {
                when fn.xbody[bi] is {
                    Stage1XirInstr.i_return(value: rv) => {
                        when rv is {
                            Option.some(value: slot) => {
                                if slot >= 0 and slot < nslots and maps[slot] then { retm = true }
                            }
                            Option.none => { }
                        }
                    }
                    _ => { }
                }
                bi += 1
            }
            if retm and not summaries[fi].msm_ret then {
                summaries[fi] = Stage1EmitLlvmMapSummary(
                    msm_params: summaries[fi].msm_params, msm_ret: true)
                changed = true
            }
            fi += 1
        }
        guard += 1
    }
    return Stage1EmitLlvmMapInfo(lmi_summaries: summaries)
}

function stage1_emit_llvm_kind_at_kinds(kinds: [Stage1XirScalarKind], slot: integer) -> Stage1XirScalarKind {
    if slot >= 0 and slot < kinds.length() then {
        return kinds[slot]
    }
    return Stage1XirScalarKind.sk_unknown
}

// Sets kinds[slot] only when it is still sk_unknown; returns true when a
// change was made (used for fixed-point init slot inference).
function stage1_emit_llvm_merge_kind(
    mutable kinds: [Stage1XirScalarKind],
    slot: integer,
    kind: Stage1XirScalarKind) -> boolean {
    if slot < 0 or slot >= kinds.length() then {
        return false
    }
    if not stage1_emit_llvm_kind_is_unknown(kinds[slot]) then {
        return false
    }
    if stage1_emit_llvm_kind_is_unknown(kind) then {
        return false
    }
    kinds[slot] = kind
    return true
}

// Forward fixed-point inference of init_body slot kinds.  init_body carries no
// slot kind metadata (like the C runtime's untyped init frame), so kinds are
// inferred from constants, global kinds, moves, float arithmetic/conversions
// and called function signatures; slots that stay unknown use i64 (which also
// covers string pointers).  This lets init_body initialize float globals with
// i_const_float_bits while preserving i64 typing for int/bool/char/string.
function stage1_emit_llvm_infer_init_kinds(prog: Stage1XirProgram) -> [Stage1XirScalarKind] {
    let mutable nslots = prog.init_slots
    if nslots < 1 then {
        nslots = 1
    }
    let mutable kinds: [Stage1XirScalarKind] = []
    let mutable i = 0
    while i < nslots {
        kinds.push(Stage1XirScalarKind.sk_unknown)
        i += 1
    }
    let body = prog.init_body
    let mutable changed = true
    let mutable guard = 0
    while changed and guard < nslots + 8 {
        changed = false
        let mutable bi = 0
        while bi < body.length() {
            when body[bi] is {
                Stage1XirInstr.i_const_int(payload: p) => {
                    if stage1_emit_llvm_merge_kind(kinds, p.dst, Stage1XirScalarKind.sk_int) then { changed = true }
                }
                Stage1XirInstr.i_const_bool(payload: p) => {
                    if stage1_emit_llvm_merge_kind(kinds, p.dst, Stage1XirScalarKind.sk_bool) then { changed = true }
                }
                Stage1XirInstr.i_const_char(payload: p) => {
                    if stage1_emit_llvm_merge_kind(kinds, p.dst, Stage1XirScalarKind.sk_char) then { changed = true }
                }
                Stage1XirInstr.i_const_float_bits(payload: p) => {
                    if stage1_emit_llvm_merge_kind(kinds, p.dst, Stage1XirScalarKind.sk_float) then { changed = true }
                }
                Stage1XirInstr.i_move(payload: p) => {
                    let dk = stage1_emit_llvm_kind_at_kinds(kinds, p.dst)
                    let sk = stage1_emit_llvm_kind_at_kinds(kinds, p.src)
                    let d_unknown = stage1_emit_llvm_kind_is_unknown(dk)
                    let s_unknown = stage1_emit_llvm_kind_is_unknown(sk)
                    if d_unknown and not s_unknown then {
                        if stage1_emit_llvm_merge_kind(kinds, p.dst, sk) then { changed = true }
                    }
                    if s_unknown and not d_unknown then {
                        if stage1_emit_llvm_merge_kind(kinds, p.src, dk) then { changed = true }
                    }
                }
                Stage1XirInstr.i_get_global(payload: p) => {
                    let gi = stage1_emit_llvm_find_global(prog.globals, p.name)
                    if gi >= 0 and gi < prog.global_kinds.length() then {
                        if stage1_emit_llvm_merge_kind(kinds, p.dst, prog.global_kinds[gi]) then { changed = true }
                    }
                }
                Stage1XirInstr.i_set_global(payload: p) => {
                    let gi = stage1_emit_llvm_find_global(prog.globals, p.name)
                    if gi >= 0 and gi < prog.global_kinds.length() then {
                        if stage1_emit_llvm_merge_kind(kinds, p.src, prog.global_kinds[gi]) then { changed = true }
                    }
                }
                Stage1XirInstr.i_unary(payload: p) => {
                    if p.op == "+" or p.op == "-" then {
                        let dk = stage1_emit_llvm_kind_at_kinds(kinds, p.dst)
                        let sk = stage1_emit_llvm_kind_at_kinds(kinds, p.src)
                        let d_unknown = stage1_emit_llvm_kind_is_unknown(dk)
                        let s_unknown = stage1_emit_llvm_kind_is_unknown(sk)
                        if p.op == "+" or stage1_emit_llvm_kind_is_float(dk) or stage1_emit_llvm_kind_is_float(sk) then {
                            if d_unknown and not s_unknown then {
                                if stage1_emit_llvm_merge_kind(kinds, p.dst, sk) then { changed = true }
                            }
                            if s_unknown and not d_unknown then {
                                if stage1_emit_llvm_merge_kind(kinds, p.src, dk) then { changed = true }
                            }
                        }
                    }
                }
                Stage1XirInstr.i_binary(payload: p) => {
                    let op = p.op
                    let is_float_arith = op == "+" or op == "-" or op == "*" or op == "/"
                    let is_cmp = op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">" or op == ">="
                    let lk = stage1_emit_llvm_kind_at_kinds(kinds, p.left)
                    let rk = stage1_emit_llvm_kind_at_kinds(kinds, p.right)
                    let dk = stage1_emit_llvm_kind_at_kinds(kinds, p.dst)
                    let any_float = stage1_emit_llvm_kind_is_float(lk) or stage1_emit_llvm_kind_is_float(rk) or stage1_emit_llvm_kind_is_float(dk)
                    if is_float_arith and any_float then {
                        if stage1_emit_llvm_merge_kind(kinds, p.left, Stage1XirScalarKind.sk_float) then { changed = true }
                        if stage1_emit_llvm_merge_kind(kinds, p.right, Stage1XirScalarKind.sk_float) then { changed = true }
                        if stage1_emit_llvm_merge_kind(kinds, p.dst, Stage1XirScalarKind.sk_float) then { changed = true }
                    }
                    if is_cmp and (stage1_emit_llvm_kind_is_float(lk) or stage1_emit_llvm_kind_is_float(rk)) then {
                        if stage1_emit_llvm_merge_kind(kinds, p.left, Stage1XirScalarKind.sk_float) then { changed = true }
                        if stage1_emit_llvm_merge_kind(kinds, p.right, Stage1XirScalarKind.sk_float) then { changed = true }
                    }
                }
                Stage1XirInstr.i_as_type(payload: p) => {
                    when p.ty is {
                        Stage1XirTypetest.tt_float => {
                            if stage1_emit_llvm_merge_kind(kinds, p.dst, Stage1XirScalarKind.sk_float) then { changed = true }
                        }
                        Stage1XirTypetest.tt_integer => {
                            if stage1_emit_llvm_merge_kind(kinds, p.dst, Stage1XirScalarKind.sk_int) then { changed = true }
                        }
                        _ => { }
                    }
                }
                Stage1XirInstr.i_call(payload: p) => {
                    let callee_index = stage1_emit_llvm_find_function(prog.functions, p.name)
                    if callee_index >= 0 then {
                        let callee = prog.functions[callee_index]
                        if stage1_emit_llvm_merge_kind(kinds, p.dst, callee.xret_kind) then { changed = true }
                        let mutable j = 0
                        while j < p.args.length() and j < callee.xparams.length() {
                            let param_kind = stage1_emit_llvm_slot_kind_at(callee, callee.xparams[j])
                            if stage1_emit_llvm_merge_kind(kinds, p.args[j], param_kind) then { changed = true }
                            j += 1
                        }
                    }
                }
                _ => { }
            }
            bi += 1
        }
        guard += 1
    }
    return kinds
}

function stage1_emit_llvm_slot_kind_is_char(fn: Stage1XirFunc, slot: integer) -> boolean {
    return stage1_emit_llvm_kind_is_char(stage1_emit_llvm_slot_kind_at(fn, slot))
}

function stage1_emit_llvm_slot_kind_is_float(fn: Stage1XirFunc, slot: integer) -> boolean {
    return stage1_emit_llvm_kind_is_float(stage1_emit_llvm_slot_kind_at(fn, slot))
}

// LLVM storage type for a slot: double for float slots, i64 for all others.
function stage1_emit_llvm_slot_llvm_type(fn: Stage1XirFunc, slot: integer) -> string {
    if stage1_emit_llvm_slot_kind_is_float(fn, slot) then {
        return "double"
    }
    return "i64"
}

function stage1_emit_llvm_ret_llvm_type(fn: Stage1XirFunc) -> string {
    if stage1_emit_llvm_kind_is_float(fn.xret_kind) then {
        return "double"
    }
    return "i64"
}

function stage1_emit_llvm_check_slot(
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    slot: integer,
    role: string) {
    if slot < 0 or slot >= fn.xnslots then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_slot,
            fn.xname, fn_index, instr_index,
            "slot " + string(slot) + " (" + role + ") is out of range for "
            + string(fn.xnslots) + " slots in function '" + fn.xname + "'")
    }
}

function stage1_emit_llvm_check_label(
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    labels: [integer],
    label: integer,
    role: string) {
    if not stage1_emit_llvm_labels_has(labels, label) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unknown_label,
            fn.xname, fn_index, instr_index,
            role + " targets undefined label L" + string(label) + " in function '" + fn.xname + "'")
    }
}

function stage1_emit_llvm_instr_is_record_like(instr: Stage1XirInstr) -> boolean {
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

// Destination slot defined by an instruction, if any.  Used to clear linear
// choice-variant/test knowledge whenever a slot is overwritten.
function stage1_emit_llvm_instr_dst_slot(instr: Stage1XirInstr) -> Option<integer> {
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_const_float_bits(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_const_bool(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_const_char(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_const_string(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_const_unit(dst: dst) => { return Option.some(value: dst) }
        Stage1XirInstr.i_const_none(dst: dst) => { return Option.some(value: dst) }
        Stage1XirInstr.i_move(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_unary(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_binary(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_make_range(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_is_type(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_as_type(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_to_string_value(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_concat_string(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_make_list(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_make_map(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_make_tuple(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_index_get(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_typed_index_get(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_typed_string_get(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_typed_list_length(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_slice_get(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_field_get(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_typed_field_get(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_member_get(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_record_new(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_choice_new(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_choice_test(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_tuple_get(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_call(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_call_closure(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_make_closure(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_box_new(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_box_get(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_channel_new(dst: dst) => { return Option.some(value: dst) }
        Stage1XirInstr.i_channel_receive(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_builtin(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_inline_asm(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_method_call(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_iter_new(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_iter_step(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_get_global(payload: p) => { return Option.some(value: p.dst) }
        Stage1XirInstr.i_get_thrown(dst: dst) => { return Option.some(value: dst) }
        _ => { return Option.none }
    }
    return Option.none
}

function stage1_emit_llvm_validate_program(prog: Stage1XirProgram) {
    if prog.init_body.length() > 0 then {
        if prog.init_slots < 0 or prog.init_slots > 1048576 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                "", -1, -1, "invalid init slot count " + string(prog.init_slots))
        }
    }
    if prog.globals.length() != prog.global_kinds.length() then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
            "", -1, -1,
            "global_kinds length " + string(prog.global_kinds.length())
            + " does not match globals length " + string(prog.globals.length()))
    }
    let mutable gi = 0
    while gi < prog.globals.length() {
        let gname = prog.globals[gi]
        let mutable di = 0
        while di < gi {
            if prog.globals[di] == gname then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                    "", -1, -1,
                    "duplicate global name '" + gname + "' (indices "
                    + string(di) + " and " + string(gi) + ")")
            }
            di += 1
        }
        gi += 1
    }
    let (global_is_string, global_has_nonstring) = stage1_emit_llvm_analyze_init_globals(prog)
    gi = 0
    while gi < prog.globals.length() {
        let gkind = prog.global_kinds[gi]
        if not stage1_emit_llvm_global_kind_allowed(gkind, global_is_string[gi], global_has_nonstring[gi]) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_program,
                "", -1, -1,
                "unsupported global kind (" + stage1_emit_llvm_kind_text(gkind)
                + ") for global '" + prog.globals[gi] + "'")
        }
        gi += 1
    }
    if prog.init_body.length() > 0 then {
        let mutable ri = 0
        while ri < prog.functions.length() {
            if prog.functions[ri].xname == "__x_native_init" then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                    prog.functions[ri].xname, ri, -1,
                    "user function name '__x_native_init' is reserved for the init helper")
            }
            ri += 1
        }
    }
    let mutable i = 0
    while i < prog.functions.length() {
        let fn = prog.functions[i]
        if fn.xname.length() == 0 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                "", i, -1, "function at index " + string(i) + " has an empty name")
        }
        let mutable j = 0
        while j < i {
            if prog.functions[j].xname == fn.xname then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                    fn.xname, i, -1,
                    "duplicate function name '" + fn.xname + "' (indices "
                    + string(j) + " and " + string(i) + ")")
            }
            j += 1
        }
        if fn.xnslots < 0 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                fn.xname, i, -1,
                "function '" + fn.xname + "' has negative slot count " + string(fn.xnslots))
        }
        let mutable p = 0
        while p < fn.xparams.length() {
            let slot = fn.xparams[p]
            stage1_emit_llvm_check_slot(fn, i, -1, slot, "parameter " + string(p))
            let mutable q = 0
            while q < p {
                if fn.xparams[q] == slot then {
                    stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                        fn.xname, i, -1,
                        "function '" + fn.xname + "' maps parameters "
                        + string(q) + " and " + string(p) + " to the same slot " + string(slot))
                }
                q += 1
            }
            p += 1
        }
        i += 1
    }
}

function stage1_emit_llvm_validate_triple(triple: string) {
    let mutable i = 0
    while i < triple.length() {
        let code = triple[i] as integer
        let is_alpha = (code >= 65 and code <= 90) or (code >= 97 and code <= 122)
        let is_digit = code >= 48 and code <= 57
        let is_punct = code == 45 or code == 46 or code == 95
        if not (is_alpha or is_digit or is_punct) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                "", -1, -1,
                "target triple contains unsupported character at index " + string(i))
        }
        i += 1
    }
}

// ---------------------------------------------------------------- record analysis

function stage1_emit_llvm_find_record(records: [Stage1XirRecordMeta], record_id: integer) -> integer {
    let mutable i = 0
    while i < records.length() {
        if records[i].rm_id == record_id then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_emit_llvm_find_record_field_kind(
    kinds: [Stage1EmitLlvmRecordFieldKind],
    record_id: integer,
    index: integer) -> integer {
    let mutable i = 0
    while i < kinds.length() {
        if kinds[i].rfk_record_id == record_id and kinds[i].rfk_index == index then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_emit_llvm_record_field_is_float(
    kinds: [Stage1EmitLlvmRecordFieldKind],
    record_id: integer,
    index: integer) -> boolean {
    let pos = stage1_emit_llvm_find_record_field_kind(kinds, record_id, index)
    if pos >= 0 then {
        return kinds[pos].rfk_bits == 1
    }
    return false
}

function stage1_emit_llvm_kind_bits(kind: Stage1XirScalarKind) -> integer {
    when kind is {
        Stage1XirScalarKind.sk_float => { return 1 }
        Stage1XirScalarKind.sk_int => { return 2 }
        Stage1XirScalarKind.sk_bool => { return 4 }
        Stage1XirScalarKind.sk_char => { return 8 }
        Stage1XirScalarKind.sk_unknown => { return 16 }
    }
    return 16
}

// A field is stored as double bits only when every observed use is float.
// Float mixed with non-float/unknown, or two distinct known non-float scalar
// kinds, would make one storage representation silently misread values.
function stage1_emit_llvm_record_field_bits_ok(bits: integer) -> boolean {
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
    return true
}

function stage1_emit_llvm_validate_record_meta(records: [Stage1XirRecordMeta]) {
    let mutable i = 0
    while i < records.length() {
        let rm = records[i]
        if rm.rm_id < 0 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                "", -1, -1,
                "record metadata at index " + string(i) + " has negative id " + string(rm.rm_id))
        }
        if rm.rm_name.length() == 0 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                "", -1, -1,
                "record metadata at index " + string(i) + " has an empty name")
        }
        let mutable j = 0
        while j < i {
            if records[j].rm_id == rm.rm_id then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                    "", -1, -1,
                    "duplicate record id " + string(rm.rm_id) + " (records '"
                    + records[j].rm_name + "' and '" + rm.rm_name + "')")
            }
            if records[j].rm_name == rm.rm_name then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                    "", -1, -1,
                    "duplicate record name '" + rm.rm_name + "' (indices "
                    + string(j) + " and " + string(i) + ")")
            }
            j += 1
        }
        let mutable fi = 0
        while fi < rm.rm_fields.length() {
            let mutable fj = 0
            while fj < fi {
                if rm.rm_fields[fj] == rm.rm_fields[fi] then {
                    stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                        "", -1, -1,
                        "record '" + rm.rm_name + "' has duplicate field name '"
                        + rm.rm_fields[fi] + "' (indices " + string(fj)
                        + " and " + string(fi) + ")")
                }
                fj += 1
            }
            fi += 1
        }
        i += 1
    }
}

function stage1_emit_llvm_require_record(
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    record_id: integer,
    instr_desc: string) -> Stage1XirRecordMeta {
    let ri = stage1_emit_llvm_find_record(prog.records, record_id)
    if ri < 0 then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unknown_record,
            fn.xname, fn_index, instr_index,
            instr_desc + " references unknown record id " + string(record_id)
            + " in function '" + fn.xname + "'")
    }
    return prog.records[ri]
}

function stage1_emit_llvm_require_record_field(
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    record_id: integer,
    field_index: integer,
    field_name: string,
    instr_desc: string) -> Stage1XirRecordMeta {
    let rm = stage1_emit_llvm_require_record(prog, fn, fn_index, instr_index, record_id, instr_desc)
    if field_index < 0 or field_index >= rm.rm_fields.length() then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_field,
            fn.xname, fn_index, instr_index,
            instr_desc + " field index " + string(field_index)
            + " is out of range for record '" + rm.rm_name + "' ("
            + string(rm.rm_fields.length()) + " field(s)) in function '" + fn.xname + "'")
    }
    if rm.rm_fields[field_index] != field_name then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_field,
            fn.xname, fn_index, instr_index,
            instr_desc + " field name '" + field_name + "' does not match record '"
            + rm.rm_name + "' field index " + string(field_index) + " ('"
            + rm.rm_fields[field_index] + "') in function '" + fn.xname + "'")
    }
    return rm
}

function stage1_emit_llvm_record_note_field(
    mutable kinds: [Stage1EmitLlvmRecordFieldKind],
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    record_meta: Stage1XirRecordMeta,
    index: integer,
    slot_kind: Stage1XirScalarKind) {
    let bits = stage1_emit_llvm_kind_bits(slot_kind)
    let pos = stage1_emit_llvm_find_record_field_kind(kinds, record_meta.rm_id, index)
    if pos < 0 then {
        kinds.push(Stage1EmitLlvmRecordFieldKind(
            rfk_record_id: record_meta.rm_id,
            rfk_index: index,
            rfk_bits: bits))
        return
    }
    let old_bits = kinds[pos].rfk_bits
    let merged = old_bits | bits
    if not stage1_emit_llvm_record_field_bits_ok(merged) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "record '" + record_meta.rm_name + "' field '" + record_meta.rm_fields[index]
            + "' (index " + string(index) + ") mixes incompatible scalar kinds in function '"
            + fn.xname + "' (new use has kind "
            + stage1_emit_llvm_kind_text(slot_kind)
            + "); field values must use one LLVM representation (float bits or i64) across the program")
    }
    kinds[pos].rfk_bits = merged
}

function stage1_emit_llvm_analyze_records(prog: Stage1XirProgram) -> [Stage1EmitLlvmRecordFieldKind] {
    stage1_emit_llvm_validate_record_meta(prog.records)
    let mutable kinds: [Stage1EmitLlvmRecordFieldKind] = []
    let mutable fi = 0
    while fi < prog.functions.length() {
        let fn = prog.functions[fi]
        let mutable ii = 0
        while ii < fn.xbody.length() {
            let instr = fn.xbody[ii]
            when instr is {
                Stage1XirInstr.i_record_new(payload: p) => {
                    stage1_emit_llvm_check_slot(fn, fi, ii, p.dst, "i_record_new dst")
                    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
                    if stage1_emit_llvm_kind_is_float(dst_kind) then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                            fn.xname, fi, ii,
                            "i_record_new destination slot " + string(p.dst)
                            + " has float kind; expected a non-float slot in function '" + fn.xname + "'")
                    }
                    let rm = stage1_emit_llvm_require_record(prog, fn, fi, ii, p.record_id, "i_record_new")
                    if p.fields.length() != rm.rm_fields.length() then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_field,
                            fn.xname, fi, ii,
                            "i_record_new for record '" + rm.rm_name + "' (#" + string(rm.rm_id)
                            + ") provides " + string(p.fields.length()) + " field value(s), expected "
                            + string(rm.rm_fields.length()) + " in function '" + fn.xname + "'")
                    }
                    let mutable j = 0
                    while j < p.fields.length() {
                        stage1_emit_llvm_check_slot(fn, fi, ii, p.fields[j], "i_record_new field " + string(j))
                        let fk = stage1_emit_llvm_slot_kind_at(fn, p.fields[j])
                        stage1_emit_llvm_record_note_field(kinds, fn, fi, ii, rm, j, fk)
                        j += 1
                    }
                }
                Stage1XirInstr.i_typed_field_get(payload: p) => {
                    stage1_emit_llvm_check_slot(fn, fi, ii, p.dst, "i_typed_field_get dst")
                    stage1_emit_llvm_check_slot(fn, fi, ii, p.obj, "i_typed_field_get obj")
                    let obj_kind = stage1_emit_llvm_slot_kind_at(fn, p.obj)
                    if stage1_emit_llvm_kind_is_float(obj_kind) then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                            fn.xname, fi, ii,
                            "i_typed_field_get record object slot " + string(p.obj)
                            + " has float kind; expected a record pointer slot in function '"
                            + fn.xname + "'")
                    }
                    let rm = stage1_emit_llvm_require_record_field(prog, fn, fi, ii,
                        p.record_id, p.index, p.name, "i_typed_field_get")
                    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
                    stage1_emit_llvm_record_note_field(kinds, fn, fi, ii, rm, p.index, dst_kind)
                }
                Stage1XirInstr.i_typed_field_set(payload: p) => {
                    stage1_emit_llvm_check_slot(fn, fi, ii, p.obj, "i_typed_field_set obj")
                    stage1_emit_llvm_check_slot(fn, fi, ii, p.value, "i_typed_field_set value")
                    let obj_kind = stage1_emit_llvm_slot_kind_at(fn, p.obj)
                    if stage1_emit_llvm_kind_is_float(obj_kind) then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                            fn.xname, fi, ii,
                            "i_typed_field_set record object slot " + string(p.obj)
                            + " has float kind; expected a record pointer slot in function '"
                            + fn.xname + "'")
                    }
                    let rm = stage1_emit_llvm_require_record_field(prog, fn, fi, ii,
                        p.record_id, p.index, p.name, "i_typed_field_set")
                    let value_kind = stage1_emit_llvm_slot_kind_at(fn, p.value)
                    stage1_emit_llvm_record_note_field(kinds, fn, fi, ii, rm, p.index, value_kind)
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    return kinds
}

// ---------------------------------------------------------------- choice analysis

function stage1_emit_llvm_find_choice(choices: [Stage1XirChoiceMeta], choice_id: integer) -> integer {
    let mutable i = 0
    while i < choices.length() {
        if choices[i].cm_id == choice_id then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_emit_llvm_find_variant(cm: Stage1XirChoiceMeta, variant_id: integer) -> integer {
    let mutable i = 0
    while i < cm.cm_variants.length() {
        if cm.cm_variants[i].vm_id == variant_id then {
            return i
        }
        i += 1
    }
    return -1
}

// Tag stored in payload slot -1 (object word 0): choice_id * 2^32 + variant_id.
// Metadata validation limits both ids to 0..2^31-1 so the tag is a non-negative
// i64 constant and cannot collide across choices/variants.
function stage1_emit_llvm_choice_tag(choice_id: integer, variant_id: integer) -> integer {
    return choice_id * 4294967296 + variant_id
}

function stage1_emit_llvm_find_choice_field_kind(
    kinds: [Stage1EmitLlvmChoiceFieldKind],
    choice_id: integer,
    variant_id: integer,
    index: integer) -> integer {
    let mutable i = 0
    while i < kinds.length() {
        if kinds[i].cfk_choice_id == choice_id and kinds[i].cfk_variant_id == variant_id and kinds[i].cfk_index == index then {
            return i
        }
        i += 1
    }
    return -1
}

function stage1_emit_llvm_choice_field_is_float(
    kinds: [Stage1EmitLlvmChoiceFieldKind],
    choice_id: integer,
    variant_id: integer,
    index: integer) -> boolean {
    let pos = stage1_emit_llvm_find_choice_field_kind(kinds, choice_id, variant_id, index)
    if pos >= 0 then {
        return kinds[pos].cfk_bits == 1
    }
    return false
}

function stage1_emit_llvm_validate_choice_meta(choices: [Stage1XirChoiceMeta]) {
    let mutable i = 0
    while i < choices.length() {
        let cm = choices[i]
        if cm.cm_id < 0 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                "", -1, -1,
                "choice metadata at index " + string(i) + " has negative id " + string(cm.cm_id))
        }
        if cm.cm_id > 2147483647 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                "", -1, -1,
                "choice metadata at index " + string(i) + " has id " + string(cm.cm_id)
                + " outside the supported tag range 0..2147483647")
        }
        if cm.cm_name.length() == 0 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                "", -1, -1,
                "choice metadata at index " + string(i) + " has an empty name")
        }
        let mutable j = 0
        while j < i {
            if choices[j].cm_id == cm.cm_id then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                    "", -1, -1,
                    "duplicate choice id " + string(cm.cm_id) + " (choices '"
                    + choices[j].cm_name + "' and '" + cm.cm_name + "')")
            }
            if choices[j].cm_name == cm.cm_name then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                    "", -1, -1,
                    "duplicate choice name '" + cm.cm_name + "' (indices "
                    + string(j) + " and " + string(i) + ")")
            }
            j += 1
        }
        let mutable vi = 0
        while vi < cm.cm_variants.length() {
            let vm = cm.cm_variants[vi]
            if vm.vm_id < 0 then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                    "", -1, -1,
                    "choice '" + cm.cm_name + "' variant at index " + string(vi)
                    + " has negative id " + string(vm.vm_id))
            }
            if vm.vm_id > 2147483647 then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                    "", -1, -1,
                    "choice '" + cm.cm_name + "' variant at index " + string(vi)
                    + " has id " + string(vm.vm_id)
                    + " outside the supported tag range 0..2147483647")
            }
            if vm.vm_name.length() == 0 then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                    "", -1, -1,
                    "choice '" + cm.cm_name + "' variant at index " + string(vi)
                    + " has an empty name")
            }
            let mutable vj = 0
            while vj < vi {
                if cm.cm_variants[vj].vm_id == vm.vm_id then {
                    stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                        "", -1, -1,
                        "choice '" + cm.cm_name + "' has duplicate variant id "
                        + string(vm.vm_id) + " (variants '"
                        + cm.cm_variants[vj].vm_name + "' and '" + vm.vm_name + "')")
                }
                if cm.cm_variants[vj].vm_name == vm.vm_name then {
                    stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                        "", -1, -1,
                        "choice '" + cm.cm_name + "' has duplicate variant name '"
                        + vm.vm_name + "' (indices " + string(vj) + " and " + string(vi) + ")")
                }
                vj += 1
            }
            let mutable fi = 0
            while fi < vm.vm_fields.length() {
                let mutable fj = 0
                while fj < fi {
                    if vm.vm_fields[fj] == vm.vm_fields[fi] then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                            "", -1, -1,
                            "choice '" + cm.cm_name + "' variant '" + vm.vm_name
                            + "' has duplicate field name '" + vm.vm_fields[fi]
                            + "' (indices " + string(fj) + " and " + string(fi) + ")")
                    }
                    fj += 1
                }
                fi += 1
            }
            vi += 1
        }
        i += 1
    }
}

function stage1_emit_llvm_require_choice(
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    choice_id: integer,
    instr_desc: string) -> Stage1XirChoiceMeta {
    let ci = stage1_emit_llvm_find_choice(prog.choices, choice_id)
    if ci < 0 then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unknown_choice,
            fn.xname, fn_index, instr_index,
            instr_desc + " references unknown choice id " + string(choice_id)
            + " in function '" + fn.xname + "'")
    }
    return prog.choices[ci]
}

function stage1_emit_llvm_require_variant(
    cm: Stage1XirChoiceMeta,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    variant_id: integer,
    instr_desc: string) -> Stage1XirVariantMeta {
    let vi = stage1_emit_llvm_find_variant(cm, variant_id)
    if vi < 0 then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_variant,
            fn.xname, fn_index, instr_index,
            instr_desc + " references unknown variant id " + string(variant_id)
            + " for choice '" + cm.cm_name + "' in function '" + fn.xname + "'")
    }
    return cm.cm_variants[vi]
}

function stage1_emit_llvm_choice_note_field(
    mutable kinds: [Stage1EmitLlvmChoiceFieldKind],
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    cm: Stage1XirChoiceMeta,
    vm: Stage1XirVariantMeta,
    index: integer,
    slot_kind: Stage1XirScalarKind) {
    let bits = stage1_emit_llvm_kind_bits(slot_kind)
    let pos = stage1_emit_llvm_find_choice_field_kind(kinds, cm.cm_id, vm.vm_id, index)
    if pos < 0 then {
        kinds.push(Stage1EmitLlvmChoiceFieldKind(
            cfk_choice_id: cm.cm_id,
            cfk_variant_id: vm.vm_id,
            cfk_index: index,
            cfk_bits: bits))
        return
    }
    let old_bits = kinds[pos].cfk_bits
    let merged = old_bits | bits
    // Generic choices (Option<T>, Result<T, E>, ...) are instantiated with
    // different payload types across the program.  Payload words are always
    // i64; float values are bitcast at each construction/extraction site based
    // on that slot's kind, so mixed instantiations remain well-defined.
    kinds[pos].cfk_bits = merged
}

// Validates choice metadata and instructions and infers payload storage kinds
// across the whole program.  A linear per-slot tracker mirrors the emission
// pass: i_choice_new and i_move propagate a known choice variant,
// i_choice_test records a pending test, and i_jump_if_false on that test marks
// the tested slot with the tested variant on the fall-through path; every
// label resets knowledge.  i_field_get is accepted only on a slot whose
// variant is statically known, so generic untyped field access is rejected.
function stage1_emit_llvm_analyze_choices(prog: Stage1XirProgram) -> [Stage1EmitLlvmChoiceFieldKind] {
    stage1_emit_llvm_validate_choice_meta(prog.choices)
    let mutable kinds: [Stage1EmitLlvmChoiceFieldKind] = []
    let mutable fi = 0
    while fi < prog.functions.length() {
        let fn = prog.functions[fi]
        let mutable track = stage1_emit_llvm_choice_track_new(fn.xnslots)
        let mutable ii = 0
        while ii < fn.xbody.length() {
            let instr = fn.xbody[ii]
            when instr is {
                Stage1XirInstr.i_label(label: _lbl) => {
                    stage1_emit_llvm_choice_reset_all(track)
                }
                Stage1XirInstr.i_move(payload: p) => {
                    stage1_emit_llvm_check_slot(fn, fi, ii, p.dst, "i_move dst")
                    stage1_emit_llvm_check_slot(fn, fi, ii, p.src, "i_move src")
                    stage1_emit_llvm_choice_copy_slot(track, p.dst, p.src)
                }
                Stage1XirInstr.i_choice_new(payload: p) => {
                    stage1_emit_llvm_check_slot(fn, fi, ii, p.dst, "i_choice_new dst")
                    if prog.choices.length() == 0 then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_instr,
                            fn.xname, fi, ii,
                            "choice construction (i_choice_new) is not supported without choice metadata in function '"
                            + fn.xname + "'")
                    }
                    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
                    if stage1_emit_llvm_kind_is_float(dst_kind) then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                            fn.xname, fi, ii,
                            "i_choice_new destination slot " + string(p.dst)
                            + " has float kind; expected a non-float slot in function '" + fn.xname + "'")
                    }
                    let cm = stage1_emit_llvm_require_choice(prog, fn, fi, ii, p.choice_id, "i_choice_new")
                    let vm = stage1_emit_llvm_require_variant(cm, fn, fi, ii, p.variant_id, "i_choice_new")
                    if p.fields.length() != vm.vm_fields.length() then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_field,
                            fn.xname, fi, ii,
                            "i_choice_new for choice '" + cm.cm_name + "' variant '" + vm.vm_name
                            + "' (#" + string(vm.vm_id) + ") provides " + string(p.fields.length())
                            + " field value(s), expected " + string(vm.vm_fields.length())
                            + " in function '" + fn.xname + "'")
                    }
                    let mutable j = 0
                    while j < p.fields.length() {
                        stage1_emit_llvm_check_slot(fn, fi, ii, p.fields[j],
                            "i_choice_new field " + string(j))
                        let fk = stage1_emit_llvm_slot_kind_at(fn, p.fields[j])
                        stage1_emit_llvm_choice_note_field(kinds, fn, fi, ii, cm, vm, j, fk)
                        j += 1
                    }
                    stage1_emit_llvm_choice_set_variant(track, p.dst, p.choice_id, p.variant_id)
                }
                Stage1XirInstr.i_choice_test(payload: p) => {
                    stage1_emit_llvm_check_slot(fn, fi, ii, p.dst, "i_choice_test dst")
                    stage1_emit_llvm_check_slot(fn, fi, ii, p.src, "i_choice_test src")
                    if prog.choices.length() == 0 then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_instr,
                            fn.xname, fi, ii,
                            "choice tests (i_choice_test) are not supported without choice metadata in function '"
                            + fn.xname + "'")
                    }
                    let src_kind = stage1_emit_llvm_slot_kind_at(fn, p.src)
                    if stage1_emit_llvm_kind_is_float(src_kind) then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                            fn.xname, fi, ii,
                            "i_choice_test source slot " + string(p.src)
                            + " has float kind; expected a choice pointer slot in function '"
                            + fn.xname + "'")
                    }
                    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
                    if stage1_emit_llvm_kind_is_float(dst_kind) then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                            fn.xname, fi, ii,
                            "i_choice_test destination slot " + string(p.dst)
                            + " has float kind; expected a non-float boolean slot in function '"
                            + fn.xname + "'")
                    }
                    if stage1_emit_llvm_kind_is_char(dst_kind) then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                            fn.xname, fi, ii,
                            "i_choice_test destination slot " + string(p.dst)
                            + " has char kind; expected a boolean slot in function '"
                            + fn.xname + "'")
                    }
                    let cm = stage1_emit_llvm_require_choice(prog, fn, fi, ii, p.choice_id, "i_choice_test")
                    stage1_emit_llvm_require_variant(cm, fn, fi, ii, p.variant_id, "i_choice_test")
                    stage1_emit_llvm_choice_set_test(track, p.dst, p.src, p.choice_id, p.variant_id)
                }
                Stage1XirInstr.i_jump_if_false(payload: p) => {
                    stage1_emit_llvm_choice_note_jump_false(track, p.src)
                }
                Stage1XirInstr.i_field_get(payload: p) => {
                    stage1_emit_llvm_check_slot(fn, fi, ii, p.dst, "i_field_get dst")
                    stage1_emit_llvm_check_slot(fn, fi, ii, p.obj, "i_field_get obj")
                    let sv = stage1_emit_llvm_choice_variant_at(track, p.obj)
                    if not sv.sv_known then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_instr,
                            fn.xname, fi, ii,
                            "untyped field access (i_field_get) is not supported by stage1_emit_llvm unless the object slot is a statically tested choice value in function '"
                            + fn.xname + "'")
                    }
                    let cm = stage1_emit_llvm_require_choice(prog, fn, fi, ii,
                        sv.sv_choice_id, "i_field_get")
                    let vm = stage1_emit_llvm_require_variant(cm, fn, fi, ii,
                        sv.sv_variant_id, "i_field_get")
                    if p.index < 0 or p.index >= vm.vm_fields.length() then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_field,
                            fn.xname, fi, ii,
                            "i_field_get field index " + string(p.index)
                            + " is out of range for choice '" + cm.cm_name + "' variant '"
                            + vm.vm_name + "' (" + string(vm.vm_fields.length())
                            + " field(s)) in function '" + fn.xname + "'")
                    }
                    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
                    stage1_emit_llvm_choice_note_field(kinds, fn, fi, ii, cm, vm, p.index, dst_kind)
                    stage1_emit_llvm_choice_clear_slot(track, p.dst)
                }
                Stage1XirInstr.i_field_set(payload: _p) => {
                    stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_instr,
                        fn.xname, fi, ii,
                        "untyped field assignment (i_field_set, used for choices/tuples or records without static type metadata) is not supported by stage1_emit_llvm in function '"
                        + fn.xname + "'")
                }
                _ => {
                    when stage1_emit_llvm_instr_dst_slot(instr) is {
                        Option.some(value: dst) => {
                            stage1_emit_llvm_choice_clear_slot(track, dst)
                        }
                        Option.none => { }
                    }
                }
            }
            ii += 1
        }
        fi += 1
    }
    return kinds
}

// ---------------------------------------------------------------- string pool and print detection

function stage1_emit_llvm_find_string(string_table: [string], text: string) -> integer {
    let mutable i = 0
    while i < string_table.length() {
        if string_table[i] == text then {
            return i
        }
        i += 1
    }
    return -1
}

// Collects distinct string literals in first-occurrence order: function bodies
// in program order (instructions in body order), then init_body instructions
// in order (matching stage1_native).  Duplicates share one global.
function stage1_emit_llvm_collect_strings(prog: Stage1XirProgram) -> [string] {
    let mutable result: [string] = []
    let mutable fi = 0
    while fi < prog.functions.length() {
        let body = prog.functions[fi].xbody
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_const_string(payload: p) => {
                    if stage1_emit_llvm_find_string(result, p.text) < 0 then {
                        result.push(p.text)
                    }
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    let init_body = prog.init_body
    let mutable bi = 0
    while bi < init_body.length() {
        when init_body[bi] is {
            Stage1XirInstr.i_const_string(payload: p) => {
                if stage1_emit_llvm_find_string(result, p.text) < 0 then {
                    result.push(p.text)
                }
            }
            _ => { }
        }
        bi += 1
    }
    return result
}

function stage1_emit_llvm_program_uses_print(prog: Stage1XirProgram) -> boolean {
    let mutable fi = 0
    while fi < prog.functions.length() {
        let body = prog.functions[fi].xbody
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_builtin(payload: p) => {
                    if p.name == "print" then {
                        return true
                    }
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    let init_body = prog.init_body
    let mutable bi = 0
    while bi < init_body.length() {
        when init_body[bi] is {
            Stage1XirInstr.i_builtin(payload: p) => {
                if p.name == "print" then {
                    return true
                }
            }
            _ => { }
        }
        bi += 1
    }
    return false
}

function stage1_emit_llvm_hex_digit(value: integer) -> character {
    let hex_chars = "0123456789ABCDEF"
    return hex_chars[value & 15]
}

// Formats an IEEE-754 double bit pattern as the fixed-width 16-digit LLVM hex
// floating constant (`0x3FF0000000000000` for 1.0).  LLVM interprets this as
// the exact bit pattern, so -0.0, infinities and NaN payloads round-trip.
function stage1_emit_llvm_float_hex(bits: integer) -> string {
    let hex_chars = "0123456789ABCDEF"
    let mutable out = new_string_builder()
    out.append("0x")
    let mutable shift = 60
    while shift >= 0 {
        let digit = (bits >> shift) & 15
        out.append_char(hex_chars[digit])
        shift -= 4
    }
    return out.to_string()
}

// Appends an LLVM c"..." string literal holding the exact raw bytes of text.
// Printable ASCII except `"` and `\` stays verbatim; every other byte is
// written as a two-digit uppercase \XX hex escape.
function stage1_emit_llvm_append_c_string(mutable out: StringBuilder, text: string) {
    let data = bytes.from_string(text)
    let nbytes = bytes.length(data)
    out.append("c\"")
    let mutable i = 0
    while i < nbytes {
        when bytes.get(data, i) is {
            Option.some(value: byte_value) => {
                if byte_value >= 32 and byte_value <= 126 and byte_value != 34 and byte_value != 92 then {
                    out.append_char(byte_value as character)
                } else {
                    out.append("\\")
                    out.append_char(stage1_emit_llvm_hex_digit((byte_value >> 4) & 15))
                    out.append_char(stage1_emit_llvm_hex_digit(byte_value & 15))
                }
            }
            Option.none => { }
        }
        i += 1
    }
    out.append("\"")
}

// Emits one NativeString-layout constant:
//   @x_str_<index> = private unnamed_addr constant { i64, [N x i8] } { i64 N, [N x i8] c"...", align 8
// LLVM lays out { i64, [N x i8] } with offset 8 for the bytes and 8-byte
// aligned size round_up(8 + N, 8), matching stage1_native's string pool.
function stage1_emit_llvm_string_global_text(index: integer, text: string) -> string {
    let data = bytes.from_string(text)
    let nbytes = bytes.length(data)
    let mutable ascii_flag = 1
    let mutable ai = 0
    while ai < text.length() {
        if (text[ai] as integer) >= 128 then {
            ascii_flag = 0
        }
        ai += 1
    }
    let mutable out = new_string_builder()
    out.append("@x_str_")
    out.append(string(index))
    out.append(" = private unnamed_addr constant {{ i64, i64, [")
    out.append(string(nbytes))
    out.append(" x i8] }} {{ i64 ")
    out.append(string(ascii_flag))
    out.append(", i64 ")
    out.append(string(nbytes))
    out.append(", [")
    out.append(string(nbytes))
    out.append(" x i8] ")
    stage1_emit_llvm_append_c_string(out, text)
    out.append(" }}, align 8\n")
    return out.to_string()
}

// Emits one mutable program global, zero-initialized and 8-byte aligned:
//   @x_global_<index> = internal global i64 0, align 8           (int/bool/char/string slot)
//   @x_global_<index> = internal global double 0x0000000000000000, align 8  (float)
// Strings use i64 slots holding NativeString pointer values (ptrtoint).
function stage1_emit_llvm_program_global_text(index: integer, kind: Stage1XirScalarKind) -> string {
    let mutable out = new_string_builder()
    out.append("@x_global_")
    out.append(string(index))
    out.append(" = internal global ")
    if stage1_emit_llvm_kind_is_float(kind) then {
        out.append("double 0x0000000000000000, align 8\n")
    } else {
        out.append("i64 0, align 8\n")
    }
    return out.to_string()
}

function stage1_emit_llvm_append_quoted_string(mutable out: StringBuilder, text: string) {
    let data = bytes.from_string(text)
    let nbytes = bytes.length(data)
    out.append("\"")
    let mutable i = 0
    while i < nbytes {
        when bytes.get(data, i) is {
            Option.some(value: byte_value) => {
                if byte_value >= 32 and byte_value <= 126 and byte_value != 34 and byte_value != 92 then {
                    out.append_char(byte_value as character)
                } else {
                    out.append("\\")
                    out.append_char(stage1_emit_llvm_hex_digit((byte_value >> 4) & 15))
                    out.append_char(stage1_emit_llvm_hex_digit(byte_value & 15))
                }
            }
            Option.none => { }
        }
        i += 1
    }
    out.append("\"")
}

function stage1_emit_llvm_asm_template_convert(
    template: string,
    nouts: integer,
    nplus: integer) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    let n = template.length()
    while i < n {
        let ch = template[i]
        if ch == '$' then {
            out.append("$$")
            i += 1
        } else if ch == '%' then {
            if i + 1 < n and template[i + 1] == '%' then {
                out.append("%")
                i += 2
            } else {
                let mutable j = i + 1
                let mutable mod = ""
                if j < n then {
                    let mc = template[j] as integer
                    let is_mod = mc == 107 or mc == 113 or mc == 98 or mc == 119 or mc == 104
                    if is_mod then {
                        mod = string(template[j])
                        j += 1
                    }
                }
                let mutable num = 0
                let mutable digits = 0
                while j < n {
                    let c = template[j] as integer
                    if c >= 48 and c <= 57 then {
                        num = num * 10 + (c - 48)
                        digits += 1
                        j += 1
                    } else {
                        break
                    }
                }
                if digits > 0 then {
                    let mutable mapped = num
                    if num >= nouts then {
                        mapped = num + nplus
                    }
                    if mod.length() > 0 then {
                        out.append("$")
                        out.append("{{")
                        out.append(string(mapped))
                        out.append(":")
                        out.append(mod)
                        out.append("}}")
                    } else {
                        out.append("$")
                        out.append(string(mapped))
                    }
                    i = j
                } else {
                    out.append("%")
                    i += 1
                }
            }
        } else {
            out.append(ch)
            i += 1
        }
    }
    return out.to_string()
}

function stage1_emit_llvm_emit_inline_asm(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirInlineAsm) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_inline_asm dst")
    let nouts = p.outputs.length()
    let nins = p.inputs.length()
    let mutable nplus = 0
    let mutable oi = 0
    while oi < nouts {
        let op = p.outputs[oi].operand
        if op.length() > 0 and op[0] == '+' then {
            nplus += 1
        }
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.outputs[oi].slot, "i_inline_asm output " + string(oi))
        oi += 1
    }
    let mutable ii = 0
    while ii < nins {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.inputs[ii].slot, "i_inline_asm input " + string(ii))
        ii += 1
    }
    let tpl = stage1_emit_llvm_asm_template_convert(p.template, nouts, nplus)
    let mutable cons = new_string_builder()
    oi = 0
    while oi < nouts {
        if oi > 0 then { cons.append(",") }
        let op = p.outputs[oi].operand
        if op.length() > 0 and op[0] == '+' then {
            cons.append("=")
            cons.append(op[from 1 until op.length()])
        } else {
            cons.append(op)
        }
        oi += 1
    }
    oi = 0
    while oi < nouts {
        let op = p.outputs[oi].operand
        if op.length() > 0 and op[0] == '+' then {
            if cons.to_string().length() > 0 then { cons.append(",") }
            cons.append(string(oi))
        }
        oi += 1
    }
    ii = 0
    while ii < nins {
        if cons.to_string().length() > 0 then { cons.append(",") }
        cons.append(p.inputs[ii].operand)
        ii += 1
    }
    let mutable ci = 0
    while ci < p.clobbers.length() {
        if cons.to_string().length() > 0 then { cons.append(",") }
        let c = p.clobbers[ci]
        if c == "memory" then {
            cons.append("~{{memory}}")
        } else if c == "cc" then {
            cons.append("~{{dirflag}},~{{fpsr}},~{{flags}}")
        } else {
            cons.append("~{{")
            cons.append(c)
            cons.append("}}")
        }
        ci += 1
    }
    let mutable args = new_string_builder()
    let mutable need_arg = false
    oi = 0
    while oi < nouts {
        let op = p.outputs[oi].operand
        if op.length() > 0 and op[0] == '+' then {
            let v = stage1_emit_llvm_slot_bits_load(out, st, fn, p.outputs[oi].slot)
            if need_arg then { args.append(", ") }
            args.append("i64 ")
            args.append(v)
            need_arg = true
        }
        oi += 1
    }
    ii = 0
    while ii < nins {
        let v = stage1_emit_llvm_slot_bits_load(out, st, fn, p.inputs[ii].slot)
        if need_arg then { args.append(", ") }
        args.append("i64 ")
        args.append(v)
        need_arg = true
        ii += 1
    }
    let cons_text = cons.to_string()
    if nouts == 0 then {
        out.append("  call void asm sideeffect ")
        stage1_emit_llvm_append_quoted_string(out, tpl)
        out.append(", ")
        stage1_emit_llvm_append_quoted_string(out, cons_text)
        out.append("(")
        out.append(args.to_string())
        out.append(")\n")
    } else if nouts == 1 then {
        let r = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(r)
        out.append(" = call i64 asm sideeffect ")
        stage1_emit_llvm_append_quoted_string(out, tpl)
        out.append(", ")
        stage1_emit_llvm_append_quoted_string(out, cons_text)
        out.append("(")
        out.append(args.to_string())
        out.append(")\n")
        stage1_emit_llvm_bits_to_float_slot(out, st, fn, p.outputs[0].slot, r)
    } else {
        out.append("  %asmres_")
        out.append(string(st.next_temp))
        out.append(" = call {{")
        let mutable ti = 0
        while ti < nouts {
            if ti > 0 then { out.append(", ") }
            out.append("i64")
            ti += 1
        }
        out.append("}} asm sideeffect ")
        stage1_emit_llvm_append_quoted_string(out, tpl)
        out.append(", ")
        stage1_emit_llvm_append_quoted_string(out, cons_text)
        out.append("(")
        out.append(args.to_string())
        out.append(")\n")
        let resname = "%asmres_" + string(st.next_temp)
        st.next_temp += 1
        oi = 0
        while oi < nouts {
            let ex = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(ex)
            out.append(" = extractvalue {{")
            let mutable ti2 = 0
            while ti2 < nouts {
                if ti2 > 0 then { out.append(", ") }
                out.append("i64")
                ti2 += 1
            }
            out.append("}} ")
            out.append(resname)
            out.append(", ")
            out.append(string(oi))
            out.append("\n")
            stage1_emit_llvm_bits_to_float_slot(out, st, fn, p.outputs[oi].slot, ex)
            oi += 1
        }
    }
    stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
}

// ---------------------------------------------------------------- liveness / GC roots

record Stage1EmitLlvmUsesDefs {
    uses: [integer],
    defs: [integer],
}

function stage1_emit_llvm_list_contains_int(items: [integer], value: integer) -> boolean {
    let mutable i = 0
    while i < items.length() {
        if items[i] == value then { return true }
        i += 1
    }
    return false
}

function stage1_emit_llvm_uses_defs(instr: Stage1XirInstr) -> Stage1EmitLlvmUsesDefs {
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [], defs: [p.dst]) }
        Stage1XirInstr.i_const_float_bits(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [], defs: [p.dst]) }
        Stage1XirInstr.i_const_bool(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [], defs: [p.dst]) }
        Stage1XirInstr.i_const_char(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [], defs: [p.dst]) }
        Stage1XirInstr.i_const_string(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [], defs: [p.dst]) }
        Stage1XirInstr.i_const_unit(dst: dst) => { return Stage1EmitLlvmUsesDefs(uses: [], defs: [dst]) }
        Stage1XirInstr.i_const_none(dst: dst) => { return Stage1EmitLlvmUsesDefs(uses: [], defs: [dst]) }
        Stage1XirInstr.i_get_global(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [], defs: [p.dst]) }
        Stage1XirInstr.i_get_thrown(dst: dst) => { return Stage1EmitLlvmUsesDefs(uses: [], defs: [dst]) }
        Stage1XirInstr.i_move(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.src], defs: [p.dst]) }
        Stage1XirInstr.i_unary(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.src], defs: [p.dst]) }
        Stage1XirInstr.i_binary(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.left, p.right], defs: [p.dst]) }
        Stage1XirInstr.i_make_range(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.start, p.stop], defs: [p.dst]) }
        Stage1XirInstr.i_is_type(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.src], defs: [p.dst]) }
        Stage1XirInstr.i_as_type(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.src], defs: [p.dst]) }
        Stage1XirInstr.i_to_string_value(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.src], defs: [p.dst]) }
        Stage1XirInstr.i_concat_string(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.left, p.right], defs: [p.dst]) }
        Stage1XirInstr.i_make_list(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: p.items, defs: [p.dst]) }
        Stage1XirInstr.i_make_tuple(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: p.items, defs: [p.dst]) }
        Stage1XirInstr.i_record_new(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: p.fields, defs: [p.dst]) }
        Stage1XirInstr.i_choice_new(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: p.fields, defs: [p.dst]) }
        Stage1XirInstr.i_make_map(payload: p) => {
            let mutable uses: [integer] = []
            let mutable i = 0
            while i < p.entries.length() {
                uses.push(p.entries[i].key)
                uses.push(p.entries[i].value)
                i += 1
            }
            return Stage1EmitLlvmUsesDefs(uses: uses, defs: [p.dst])
        }
        Stage1XirInstr.i_index_get(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj, p.index], defs: [p.dst]) }
        Stage1XirInstr.i_typed_index_get(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj, p.index], defs: [p.dst]) }
        Stage1XirInstr.i_typed_string_get(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj, p.index], defs: [p.dst]) }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj, p.value], defs: [p.dst]) }
        Stage1XirInstr.i_index_set(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj, p.index, p.value], defs: []) }
        Stage1XirInstr.i_typed_index_set(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj, p.index, p.value], defs: []) }
        Stage1XirInstr.i_slice_get(payload: p) => {
            let mutable uses: [integer] = [p.obj]
            when p.start is {
                Stage1XirSliceStart.start_slot(slot: start_slot) => { uses.push(start_slot) }
                Stage1XirSliceStart.start_none => { }
            }
            when p.stop is {
                Stage1XirSliceStop.stop_until(slot: stop_slot) => { uses.push(stop_slot) }
                Stage1XirSliceStop.stop_through(slot: stop_slot) => { uses.push(stop_slot) }
                Stage1XirSliceStop.stop_none => { }
            }
            return Stage1EmitLlvmUsesDefs(uses: uses, defs: [p.dst])
        }
        Stage1XirInstr.i_field_get(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj], defs: [p.dst]) }
        Stage1XirInstr.i_tuple_get(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj], defs: [p.dst]) }
        Stage1XirInstr.i_typed_field_get(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj], defs: [p.dst]) }
        Stage1XirInstr.i_member_get(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj], defs: [p.dst]) }
        Stage1XirInstr.i_field_set(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj, p.value], defs: []) }
        Stage1XirInstr.i_member_set(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj, p.value], defs: []) }
        Stage1XirInstr.i_typed_field_set(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj, p.value], defs: []) }
        Stage1XirInstr.i_choice_test(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.src], defs: [p.dst]) }
        Stage1XirInstr.i_call(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: p.args, defs: [p.dst]) }
        Stage1XirInstr.i_builtin(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: p.args, defs: [p.dst]) }
        Stage1XirInstr.i_inline_asm(payload: p) => {
            let mutable uses: [integer] = []
            let mutable i = 0
            while i < p.inputs.length() {
                uses.push(p.inputs[i].slot)
                i += 1
            }
            i = 0
            while i < p.outputs.length() {
                let operand = p.outputs[i].operand
                if operand.length() > 0 and (operand[0] as integer) == 43 then {
                    uses.push(p.outputs[i].slot)
                }
                i += 1
            }
            let mutable defs: [integer] = [p.dst]
            i = 0
            while i < p.outputs.length() {
                defs.push(p.outputs[i].slot)
                i += 1
            }
            return Stage1EmitLlvmUsesDefs(uses: uses, defs: defs)
        }
        Stage1XirInstr.i_call_closure(payload: p) => {
            let mutable uses: [integer] = [p.fn]
            let mutable i = 0
            while i < p.args.length() {
                uses.push(p.args[i].slot)
                i += 1
            }
            return Stage1EmitLlvmUsesDefs(uses: uses, defs: [p.dst])
        }
        Stage1XirInstr.i_make_closure(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: p.captures, defs: [p.dst]) }
        Stage1XirInstr.i_box_new(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.init], defs: [p.dst]) }
        Stage1XirInstr.i_box_get(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.box], defs: [p.dst]) }
        Stage1XirInstr.i_box_set(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.box, p.value], defs: []) }
        Stage1XirInstr.i_channel_new(dst: dst) => { return Stage1EmitLlvmUsesDefs(uses: [], defs: [dst]) }
        Stage1XirInstr.i_channel_send(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.channel, p.value], defs: []) }
        Stage1XirInstr.i_channel_receive(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.channel], defs: [p.dst]) }
        Stage1XirInstr.i_method_call(payload: p) => {
            let mutable uses: [integer] = [p.receiver]
            let mutable i = 0
            while i < p.args.length() {
                uses.push(p.args[i])
                i += 1
            }
            return Stage1EmitLlvmUsesDefs(uses: uses, defs: [p.dst])
        }
        Stage1XirInstr.i_typed_list_length(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj], defs: [p.dst]) }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj], defs: [p.dst]) }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.obj], defs: [p.dst]) }
        Stage1XirInstr.i_iter_new(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.src], defs: [p.dst]) }
        Stage1XirInstr.i_iter_step(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.iter], defs: [p.dst, p.key, p.value]) }
        Stage1XirInstr.i_set_global(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.src], defs: []) }
        Stage1XirInstr.i_jump_if_false(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.src], defs: []) }
        Stage1XirInstr.i_jump_if_true(payload: p) => { return Stage1EmitLlvmUsesDefs(uses: [p.src], defs: []) }
        Stage1XirInstr.i_throw(src: src) => { return Stage1EmitLlvmUsesDefs(uses: [src], defs: []) }
        Stage1XirInstr.i_set_throw(src: src) => { return Stage1EmitLlvmUsesDefs(uses: [src], defs: []) }
        Stage1XirInstr.i_return(value: value) => {
            when value is {
                Option.some(value: slot) => { return Stage1EmitLlvmUsesDefs(uses: [slot], defs: []) }
                Option.none => { return Stage1EmitLlvmUsesDefs(uses: [], defs: []) }
            }
        }
        _ => { return Stage1EmitLlvmUsesDefs(uses: [], defs: []) }
    }
    return Stage1EmitLlvmUsesDefs(uses: [], defs: [])
}

function stage1_emit_llvm_bitset_has(words: [integer], slot: integer) -> boolean {
    let w = slot / 62
    let bit = slot % 62
    return ((words[w] >> bit) & 1) != 0
}

function stage1_emit_llvm_find_label_index(body: [Stage1XirInstr], label: integer) -> Option<integer> {
    let mutable i = body.length() - 1
    while i >= 0 {
        when body[i] is {
            Stage1XirInstr.i_label(label: found) => {
                if found == label then { return Option.some(value: i) }
            }
            _ => { }
        }
        i -= 1
    }
    return Option.none
}

function stage1_emit_llvm_instr_succs(body: [Stage1XirInstr], index: integer) -> [integer] {
    let mutable out: [integer] = []
    let n = body.length()
    when body[index] is {
        Stage1XirInstr.i_jump(label: label) => {
            when stage1_emit_llvm_find_label_index(body, label) is {
                Option.some(value: target) => { out.push(target) }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            if index + 1 < n then { out.push(index + 1) }
            when stage1_emit_llvm_find_label_index(body, p.label) is {
                Option.some(value: target) => { out.push(target) }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            if index + 1 < n then { out.push(index + 1) }
            when stage1_emit_llvm_find_label_index(body, p.label) is {
                Option.some(value: target) => { out.push(target) }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_jump_if_throw(label: label) => {
            if index + 1 < n then { out.push(index + 1) }
            when stage1_emit_llvm_find_label_index(body, label) is {
                Option.some(value: target) => { out.push(target) }
                Option.none => { }
            }
        }
        Stage1XirInstr.i_return(value: _value) => { }
        Stage1XirInstr.i_throw(src: _src) => { }
        Stage1XirInstr.i_rethrow => { }
        Stage1XirInstr.i_fail(message: _message) => { }
        _ => {
            if index + 1 < n then { out.push(index + 1) }
        }
    }
    return out
}

record Stage1EmitLlvmLiveness {
    ll_roots: [[integer]],
    ll_max_roots: integer,
}

function stage1_emit_llvm_pointer_slots(f: Stage1XirFunc) -> [integer] {
    let mutable out: [integer] = []
    let mutable s = 0
    while s < f.xnslots {
        if stage1_emit_llvm_kind_is_unknown(stage1_emit_llvm_slot_kind_at(f, s)) then {
            out.push(s)
        }
        s += 1
    }
    return out
}

function stage1_emit_llvm_gc_pop_persistent(mutable out: StringBuilder, mutable st: Stage1EmitLlvmState) {
    if not st.gc_persistent then { return }
    let prev = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(prev)
    out.append(" = load i64, ptr %gc_rootframe\n")
    out.append("  store i64 ")
    out.append(prev)
    out.append(", ptr @x_gc_frames\n")
}

function stage1_emit_llvm_compute_liveness(f: Stage1XirFunc) -> Stage1EmitLlvmLiveness {
    let mutable ns = f.xnslots
    if ns < 1 then { ns = 1 }
    let body = f.xbody
    let n = body.length()
    let mutable roots: [[integer]] = []
    let mutable max_roots = 0
    if n == 0 then { return Stage1EmitLlvmLiveness(ll_roots: roots, ll_max_roots: max_roots) }
    let nw = (ns + 61) / 62
    let mutable succs: [[integer]] = []
    let mutable uses_rows: [[integer]] = []
    let mutable defs_rows: [[integer]] = []
    let mutable i = 0
    while i < n {
        succs.push(stage1_emit_llvm_instr_succs(body, i))
        let ud = stage1_emit_llvm_uses_defs(body[i])
        uses_rows.push(ud.uses)
        defs_rows.push(ud.defs)
        i += 1
    }
    let mutable live_in: [[integer]] = []
    let mutable live_out: [[integer]] = []
    i = 0
    while i < n {
        let mutable row_in: [integer] = []
        let mutable row_out: [integer] = []
        let mutable w = 0
        while w < nw {
            row_in.push(0)
            row_out.push(0)
            w += 1
        }
        live_in.push(row_in)
        live_out.push(row_out)
        i += 1
    }
    let mutable changed = true
    while changed {
        changed = false
        let mutable ii = n - 1
        while ii >= 0 {
            let mutable scratch_out: [integer] = []
            let mutable w = 0
            while w < nw {
                scratch_out.push(0)
                w += 1
            }
            let slist = succs[ii]
            let mutable k = 0
            while k < slist.length() {
                let j = slist[k]
                let succ_live = live_in[j]
                w = 0
                while w < nw {
                    scratch_out[w] = scratch_out[w] | succ_live[w]
                    w += 1
                }
                k += 1
            }
            let mutable lo = live_out[ii]
            let mutable out_changed = false
            w = 0
            while w < nw {
                if scratch_out[w] != lo[w] then {
                    lo[w] = scratch_out[w]
                    out_changed = true
                }
                w += 1
            }
            let mutable scratch_inn: [integer] = []
            w = 0
            while w < nw {
                scratch_inn.push(scratch_out[w])
                w += 1
            }
            let defs_i = defs_rows[ii]
            k = 0
            while k < defs_i.length() {
                let def_slot = defs_i[k]
                if def_slot >= 0 and def_slot < ns then {
                    let wi = def_slot / 62
                    let bit = 1 << (def_slot % 62)
                    scratch_inn[wi] = scratch_inn[wi] & (~bit)
                }
                k += 1
            }
            let uses_i = uses_rows[ii]
            k = 0
            while k < uses_i.length() {
                let use_slot = uses_i[k]
                if use_slot >= 0 and use_slot < ns then {
                    let wi = use_slot / 62
                    let bit = 1 << (use_slot % 62)
                    scratch_inn[wi] = scratch_inn[wi] | bit
                }
                k += 1
            }
            let mutable li = live_in[ii]
            let mutable in_changed = false
            w = 0
            while w < nw {
                if scratch_inn[w] != li[w] then {
                    li[w] = scratch_inn[w]
                    in_changed = true
                }
                w += 1
            }
            if out_changed or in_changed then { changed = true }
            ii -= 1
        }
    }
    i = 0
    while i < n {
        let mutable rlist: [integer] = []
        let li = live_in[i]
        let uses_i = uses_rows[i]
        let defs_i = defs_rows[i]
        let mutable sl = 0
        while sl < ns {
            let kind = stage1_emit_llvm_slot_kind_at(f, sl)
            if stage1_emit_llvm_kind_is_unknown(kind) then {
                let used = stage1_emit_llvm_list_contains_int(uses_i, sl)
                let defined = stage1_emit_llvm_list_contains_int(defs_i, sl)
                let live = stage1_emit_llvm_bitset_has(li, sl)
                if used or (live and not defined) then {
                    rlist.push(sl)
                }
            }
            sl += 1
        }
        if rlist.length() > max_roots then { max_roots = rlist.length() }
        roots.push(rlist)
        i += 1
    }
    return Stage1EmitLlvmLiveness(ll_roots: roots, ll_max_roots: max_roots)
}

function stage1_emit_llvm_instr_direct_alloc(fn: Stage1XirFunc, instr: Stage1XirInstr) -> boolean {
    when instr is {
        Stage1XirInstr.i_record_new(payload: _p) => { return true }
        Stage1XirInstr.i_choice_new(payload: _p) => { return true }
        Stage1XirInstr.i_make_list(payload: _p) => { return true }
        Stage1XirInstr.i_make_map(payload: _p) => { return true }
        Stage1XirInstr.i_make_tuple(payload: _p) => { return true }
        Stage1XirInstr.i_make_closure(payload: _p) => { return true }
        Stage1XirInstr.i_box_new(payload: _p) => { return true }
        Stage1XirInstr.i_concat_string(payload: _p) => { return true }
        Stage1XirInstr.i_to_string_value(payload: _p) => { return true }
        Stage1XirInstr.i_slice_get(payload: _p) => { return true }
        Stage1XirInstr.i_typed_builder_to_string(payload: _p) => { return true }
        Stage1XirInstr.i_as_type(payload: p) => {
            when p.ty is {
                Stage1XirTypetest.tt_string => { return true }
                _ => { }
            }
        }
        Stage1XirInstr.i_binary(payload: p) => {
            if p.op == "+" then {
                let lk = stage1_emit_llvm_slot_kind_at(fn, p.left)
                let rk = stage1_emit_llvm_slot_kind_at(fn, p.right)
                if stage1_emit_llvm_kind_is_unknown(lk) or stage1_emit_llvm_kind_is_unknown(rk) then { return true }
            }
        }
        Stage1XirInstr.i_method_call(payload: p) => {
            if p.name == "keys" or p.name == "values" or p.name == "to_string" or p.name == "append_integer" or p.name == "append" or p.name == "append_string" then { return true }
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            if p.name == "print" or p.name == "write_string" or p.name == "format_fixed" or p.name == "strings.fixed" or p.name == "_runtime_format_fixed" or p.name == "new_string_builder" or p.name == "StringBuilder" or p.name == "strings.join" or p.name == "strings.pad_left" or p.name == "_runtime_format_scientific" or p.name == "argument_string" then { return true }
            if p.name == "_runtime_bytes_new" or p.name == "_runtime_bytes_from_string" or p.name == "_runtime_bytes_copy" or p.name == "_runtime_bytes_slice" or p.name == "_runtime_bytes_to_string" or p.name == "_runtime_fs_read_all" or p.name == "_runtime_os_environment" then { return true }
        }
        _ => { }
    }
    return false
}

function stage1_emit_llvm_body_direct_alloc(fn: Stage1XirFunc, body: [Stage1XirInstr]) -> boolean {
    let mutable i = 0
    while i < body.length() {
        if stage1_emit_llvm_instr_direct_alloc(fn, body[i]) then { return true }
        i += 1
    }
    return false
}

function stage1_emit_llvm_compute_may_alloc(prog: Stage1XirProgram) -> [boolean] {
    let n = prog.functions.length()
    let mutable flags: [boolean] = []
    let mutable i = 0
    while i < n {
        flags.push(stage1_emit_llvm_body_direct_alloc(prog.functions[i], prog.functions[i].xbody))
        i += 1
    }
    let mutable changed = true
    while changed {
        changed = false
        i = 0
        while i < n {
            if not flags[i] then {
                let body = prog.functions[i].xbody
                let mutable ii = 0
                while ii < body.length() {
                    when body[ii] is {
                        Stage1XirInstr.i_call(payload: p) => {
                            let ci = stage1_emit_llvm_find_function(prog.functions, p.name)
                            if ci >= 0 and flags[ci] then {
                                if not stage1_emit_llvm_func_is_noreturn(prog.functions[ci]) then {
                                    flags[i] = true
                                    changed = true
                                }
                            }
                        }
                        Stage1XirInstr.i_call_closure(payload: _p) => {
                            flags[i] = true
                            changed = true
                        }
                        _ => { }
                    }
                    ii += 1
                }
            }
            i += 1
        }
    }
    return flags
}

function stage1_emit_llvm_body_has_loop(body: [Stage1XirInstr]) -> boolean {
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_jump(label: lbl) => {
                when stage1_emit_llvm_find_label_index(body, lbl) is {
                    Option.some(value: target) => { if target <= i then { return true } }
                    Option.none => { }
                }
            }
            Stage1XirInstr.i_jump_if_false(payload: p) => {
                when stage1_emit_llvm_find_label_index(body, p.label) is {
                    Option.some(value: target) => { if target <= i then { return true } }
                    Option.none => { }
                }
            }
            Stage1XirInstr.i_jump_if_true(payload: p) => {
                when stage1_emit_llvm_find_label_index(body, p.label) is {
                    Option.some(value: target) => { if target <= i then { return true } }
                    Option.none => { }
                }
            }
            Stage1XirInstr.i_jump_if_throw(label: lbl) => {
                when stage1_emit_llvm_find_label_index(body, lbl) is {
                    Option.some(value: target) => { if target <= i then { return true } }
                    Option.none => { }
                }
            }
            _ => { }
        }
        i += 1
    }
    return false
}

// Conservative no-return detection for panic/exit wrappers: the function must
// execute an exit/exit_program builtin on the straight-line path, with no
// ordinary conditional/forward branch before it that could bypass the exit,
// and only throw-propagation/return/label instructions after it.  Such callees
// never return to the caller, so callers do not need GC root frames around the
// call (the callee still roots its own slots while it runs).
function stage1_emit_llvm_func_is_noreturn(fn: Stage1XirFunc) -> boolean {
    let body = fn.xbody
    let mutable mut_k = -1
    let mutable i = 0
    while i < body.length() and mut_k < 0 {
        when body[i] is {
            Stage1XirInstr.i_builtin(payload: p) => {
                if p.name == "exit_program" or p.name == "exit" then { mut_k = i }
            }
            _ => { }
        }
        i += 1
    }
    if mut_k < 0 then { return false }
    i = 0
    while i < mut_k {
        when body[i] is {
            Stage1XirInstr.i_jump(label: _l) => { return false }
            Stage1XirInstr.i_jump_if_false(payload: _p) => { return false }
            Stage1XirInstr.i_jump_if_true(payload: _p) => { return false }
            _ => { }
        }
        i += 1
    }
    i = mut_k + 1
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_jump_if_throw(label: _l) => { }
            Stage1XirInstr.i_return(value: _v) => { }
            Stage1XirInstr.i_rethrow => { }
            Stage1XirInstr.i_label(label: _l) => { }
            Stage1XirInstr.i_nop => { }
            _ => { return false }
        }
        i += 1
    }
    return true
}

function stage1_emit_llvm_body_may_alloc(prog: Stage1XirProgram, fn: Stage1XirFunc, body: [Stage1XirInstr], flags: [boolean]) -> boolean {
    let mutable i = 0
    while i < body.length() {
        if stage1_emit_llvm_instr_direct_alloc(fn, body[i]) then { return true }
        when body[i] is {
            Stage1XirInstr.i_call(payload: p) => {
                let ci = stage1_emit_llvm_find_function(prog.functions, p.name)
                if ci >= 0 and ci < flags.length() and flags[ci] then {
                    if not stage1_emit_llvm_func_is_noreturn(prog.functions[ci]) then {
                        return true
                    }
                }
            }
            Stage1XirInstr.i_call_closure(payload: _p) => { return true }
            _ => { }
        }
        i += 1
    }
    return false
}

function stage1_emit_llvm_body_uses_throw(body: [Stage1XirInstr]) -> boolean {
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_throw(src: _s) => { return true }
            Stage1XirInstr.i_rethrow => { return true }
            _ => { }
        }
        i += 1
    }
    return false
}

function stage1_emit_llvm_program_uses_throw(prog: Stage1XirProgram) -> boolean {
    if stage1_emit_llvm_body_uses_throw(prog.init_body) then { return true }
    let mutable i = 0
    while i < prog.functions.length() {
        if stage1_emit_llvm_body_uses_throw(prog.functions[i].xbody) then { return true }
        i += 1
    }
    return false
}

function stage1_emit_llvm_program_uses_gc(prog: Stage1XirProgram) -> boolean {
    let init_fn = stage1_emit_llvm_make_init_func(prog)
    if stage1_emit_llvm_body_direct_alloc(init_fn, prog.init_body) then { return true }
    let mutable i = 0
    while i < prog.functions.length() {
        if stage1_emit_llvm_body_direct_alloc(prog.functions[i], prog.functions[i].xbody) then { return true }
        i += 1
    }
    return false
}

function stage1_emit_llvm_collect_choice_singletons(prog: Stage1XirProgram) -> [Stage1EmitLlvmChoiceSingleton] {
    let mutable out: [Stage1EmitLlvmChoiceSingleton] = []
    let mutable scan_body = true
    let mutable fi = 0
    while fi <= prog.functions.length() {
        let mutable body: [Stage1XirInstr] = prog.init_body
        if fi < prog.functions.length() then { body = prog.functions[fi].xbody }
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_choice_new(payload: p) => {
                    if p.fields.length() == 0 then {
                        let tag = stage1_emit_llvm_choice_tag(p.choice_id, p.variant_id)
                        let mutable found = false
                        let mutable k = 0
                        while k < out.length() {
                            if out[k].cs_tag == tag then { found = true }
                            k += 1
                        }
                        if not found then {
                            out.push(Stage1EmitLlvmChoiceSingleton(
                                cs_choice_id: p.choice_id,
                                cs_variant_id: p.variant_id,
                                cs_tag: tag))
                        }
                    }
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    return out
}

function stage1_emit_llvm_gc_begin_roots(mutable out: StringBuilder, mutable st: Stage1EmitLlvmState, mod_st: Stage1EmitLlvmModuleState) {
    if not mod_st.uses_gc then { return }
    if st.gc_persistent then { return }
    if st.gc_root_slots.length() == 0 then { return }
    let prev = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(prev)
    out.append(" = load i64, ptr @x_gc_frames\n")
    out.append("  store i64 ")
    out.append(prev)
    out.append(", ptr %gc_rootframe\n")
    let cp = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(cp)
    out.append(" = getelementptr i64, ptr %gc_rootframe, i64 1\n")
    out.append("  store i64 ")
    out.append(string(st.gc_root_slots.length()))
    out.append(", ptr ")
    out.append(cp)
    out.append("\n")
    let mutable j = 0
    while j < st.gc_root_slots.length() {
        let sl = st.gc_root_slots[j]
        let v = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(v)
        out.append(" = load i64, ptr %slot")
        out.append(string(sl))
        out.append("\n")
        let vp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(vp)
        out.append(" = getelementptr i64, ptr %gc_rootframe, i64 ")
        out.append(string(2 + j))
        out.append("\n")
        out.append("  store i64 ")
        out.append(v)
        out.append(", ptr ")
        out.append(vp)
        out.append("\n")
        j += 1
    }
    let fi = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(fi)
    out.append(" = ptrtoint ptr %gc_rootframe to i64\n")
    out.append("  store i64 ")
    out.append(fi)
    out.append(", ptr @x_gc_frames\n")
}

function stage1_emit_llvm_gc_end_roots(mutable out: StringBuilder, mutable st: Stage1EmitLlvmState, mod_st: Stage1EmitLlvmModuleState) {
    if not mod_st.uses_gc then { return }
    if st.gc_persistent then { return }
    if st.gc_root_slots.length() == 0 then { return }
    let prev = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(prev)
    out.append(" = load i64, ptr %gc_rootframe\n")
    out.append("  store i64 ")
    out.append(prev)
    out.append(", ptr @x_gc_frames\n")
}

// ---------------------------------------------------------------- GC runtime IR

function stage1_emit_llvm_gc_mode_of(gc_kind: string) -> integer {
    if gc_kind == "zgc" then { return 1 }
    if gc_kind == "greentea" then { return 2 }
    if gc_kind == "datas" then { return 3 }
    return 0
}

function stage1_emit_llvm_gc_mode_name(gc_kind: string) -> string {
    let m = stage1_emit_llvm_gc_mode_of(gc_kind)
    if m == 1 then { return "zgc" }
    if m == 2 then { return "greentea" }
    if m == 3 then { return "datas" }
    return "lxr"
}

function stage1_emit_llvm_gc_runtime_text(prog: Stage1XirProgram, gc_default_mode: integer) -> string {
    let mutable out = new_string_builder()
    out.append("@x_gc_default_mode = internal global i32 ")
    out.append(string(gc_default_mode))
    out.append(", align 4\n")
    out.append(`@x_gc_arenas = internal global ptr null, align 8
@x_gc_cur_arena = internal global ptr null, align 8
@x_gc_frames = internal global i64 0, align 8
@x_gc_stack = internal global ptr null, align 8
@x_gc_stack_len = internal global i64 0, align 8
@x_gc_stack_cap = internal global i64 0, align 8
@x_gc_live = internal global i64 0, align 8
@x_gc_since = internal global i64 0, align 8
@x_gc_threshold = internal global i64 16777216, align 8
@x_gc_free = internal global [1024 x ptr] zeroinitializer, align 16

define internal ptr @x_gc_new_arena(i64 %need) {
entry:
  %min = add i64 %need, 32
  %big = icmp ult i64 %min, 1073741824
  %size0 = select i1 %big, i64 1073741824, i64 %min
  %al = add i64 %size0, 15
  %size = and i64 %al, -16
  %base = call ptr @malloc(i64 %size)
  %null = icmp eq ptr %base, null
  br i1 %null, label %trap, label %ok
trap:
  call void @llvm.trap()
  unreachable
ok:
  %start = getelementptr i8, ptr %base, i64 32
  %end = getelementptr i8, ptr %base, i64 %size
  %old = load ptr, ptr @x_gc_arenas
  store ptr %old, ptr %base
  %sp = getelementptr i8, ptr %base, i64 8
  store ptr %start, ptr %sp
  %up = getelementptr i8, ptr %base, i64 16
  store ptr %start, ptr %up
  %ep = getelementptr i8, ptr %base, i64 24
  store ptr %end, ptr %ep
  store ptr %base, ptr @x_gc_arenas
  store ptr %base, ptr @x_gc_cur_arena
  ret ptr %base
}

define internal ptr @x_gc_bump(i64 %total) {
entry:
  br label %loop
loop:
  %cur = load ptr, ptr @x_gc_cur_arena
  %has = icmp ne ptr %cur, null
  br i1 %has, label %check, label %new
check:
  %up = getelementptr i8, ptr %cur, i64 16
  %used = load ptr, ptr %up
  %ep = getelementptr i8, ptr %cur, i64 24
  %end = load ptr, ptr %ep
  %newused = getelementptr i8, ptr %used, i64 %total
  %fits = icmp ule ptr %newused, %end
  br i1 %fits, label %found, label %new
new:
  %need = add i64 %total, 32
  %na = call ptr @x_gc_new_arena(i64 %need)
  br label %loop
found:
  store ptr %newused, ptr %up
  ret ptr %used
}

define internal ptr @x_gc_alloc(i64 %payload, i32 %kind) {
entry:
  %since = load i64, ptr @x_gc_since
  %thr = load i64, ptr @x_gc_threshold
  %dogc = icmp sgt i64 %since, %thr
  br i1 %dogc, label %gc, label %after
gc:
  call void @x_gc()
  br label %after
after:
  %raw = add i64 %payload, 8
  %al = add i64 %raw, 15
  %total = and i64 %al, -16
  %su = lshr i64 %total, 4
  %toobig = icmp ugt i64 %su, 16777215
  br i1 %toobig, label %trap, label %lookup
trap:
  call void @llvm.trap()
  unreachable
lookup:
  %small = icmp ult i64 %su, 1024
  br i1 %small, label %tryfree, label %bump
tryfree:
  %flp = getelementptr [1024 x ptr], ptr @x_gc_free, i64 0, i64 %su
  %head = load ptr, ptr %flp
  %has = icmp ne ptr %head, null
  br i1 %has, label %pop, label %bump
pop:
  %hp = getelementptr i8, ptr %head, i64 8
  %fn = load ptr, ptr %hp
  store ptr %fn, ptr %flp
  br label %init
bump:
  %b = call ptr @x_gc_bump(i64 %total)
  br label %init
init:
  %blk = phi ptr [ %head, %pop ], [ %b, %bump ]
  %magic = or i64 3106018879864832, %su
  %k64 = zext i32 %kind to i64
  %kshift = shl i64 %k64, 24
  %hdr = or i64 %magic, %kshift
  store i64 %hdr, ptr %blk
  %since2 = load i64, ptr @x_gc_since
  %since3 = add i64 %since2, %total
  store i64 %since3, ptr @x_gc_since
  %live0 = load i64, ptr @x_gc_live
  %live1 = add i64 %live0, %total
  store i64 %live1, ptr @x_gc_live
  %payloadp = getelementptr i8, ptr %blk, i64 8
  ret ptr %payloadp
}

define internal void @x_gc_push(ptr %base) {
entry:
  %hdr = load i64, ptr %base
  %mark = and i64 %hdr, 268435456
  %marked = icmp ne i64 %mark, 0
  br i1 %marked, label %ret, label %do
do:
  %hdr2 = or i64 %hdr, 268435456
  store i64 %hdr2, ptr %base
  %len = load i64, ptr @x_gc_stack_len
  %cap = load i64, ptr @x_gc_stack_cap
  %full = icmp sge i64 %len, %cap
  br i1 %full, label %grow, label %store
grow:
  %cap2 = mul i64 %cap, 2
  %smallcap = icmp slt i64 %cap, 16
  %cap3 = select i1 %smallcap, i64 16, i64 %cap2
  %sp = load ptr, ptr @x_gc_stack
  %bytes = mul i64 %cap3, 8
  %nsp = call ptr @realloc(ptr %sp, i64 %bytes)
  %null = icmp eq ptr %nsp, null
  br i1 %null, label %trap, label %growok
trap:
  call void @llvm.trap()
  unreachable
growok:
  store ptr %nsp, ptr @x_gc_stack
  store i64 %cap3, ptr @x_gc_stack_cap
  br label %store
store:
  %sp2 = load ptr, ptr @x_gc_stack
  %ep = getelementptr ptr, ptr %sp2, i64 %len
  store ptr %base, ptr %ep
  %len2 = add i64 %len, 1
  store i64 %len2, ptr @x_gc_stack_len
  br label %ret
ret:
  ret void
}

define internal void @x_gc_mark_value(i64 %v) {
entry:
  %iszero = icmp eq i64 %v, 0
  br i1 %iszero, label %ret, label %scan
scan:
  %c = load ptr, ptr @x_gc_arenas
  br label %loop
loop:
  %cur = phi ptr [ %c, %scan ], [ %next, %next_iter ]
  %done = icmp eq ptr %cur, null
  br i1 %done, label %ret, label %check
check:
  %sp = getelementptr i8, ptr %cur, i64 8
  %start = load ptr, ptr %sp
  %starti = ptrtoint ptr %start to i64
  %up = getelementptr i8, ptr %cur, i64 16
  %used = load ptr, ptr %up
  %usedi = ptrtoint ptr %used to i64
  %vge = icmp uge i64 %v, %starti
  %vlt = icmp ult i64 %v, %usedi
  %vin = and i1 %vge, %vlt
  br i1 %vin, label %found, label %next_iter
next_iter:
  %next = load ptr, ptr %cur
  br label %loop
found:
  %h1i = sub i64 %v, 8
  %h1 = inttoptr i64 %h1i to ptr
  %hdr1 = load i64, ptr %h1
  %mag1 = lshr i64 %hdr1, 29
  %ok1 = icmp eq i64 %mag1, 5785411
  br i1 %ok1, label %kind1, label %trystr
kind1:
  %k1 = lshr i64 %hdr1, 24
  %k1m = and i64 %k1, 15
  %nz1 = icmp ne i64 %k1m, 0
  br i1 %nz1, label %mark1, label %trystr
mark1:
  call void @x_gc_push(ptr %h1)
  ret void
trystr:
  %h2i = sub i64 %v, 16
  %h2 = inttoptr i64 %h2i to ptr
  %hdr2 = load i64, ptr %h2
  %mag2 = lshr i64 %hdr2, 29
  %ok2 = icmp eq i64 %mag2, 5785411
  br i1 %ok2, label %kind2, label %ret
kind2:
  %k2 = lshr i64 %hdr2, 24
  %k2m = and i64 %k2, 15
  %is2 = icmp eq i64 %k2m, 2
  %is7 = icmp eq i64 %k2m, 7
  %isstr = or i1 %is2, %is7
  br i1 %isstr, label %mark2, label %ret
mark2:
  call void @x_gc_push(ptr %h2)
  ret void
ret:
  ret void
}

define internal void @x_gc_lxr_collect() {
entry:
  %fi = load i64, ptr @x_gc_frames
  br label %frame_loop
frame_loop:
  %fcur = phi i64 [ %fi, %entry ], [ %fprev, %frame_next ]
  %fdone = icmp eq i64 %fcur, 0
  br i1 %fdone, label %scan_prog, label %frame_body
frame_body:
  %fp = inttoptr i64 %fcur to ptr
  %fprev = load i64, ptr %fp
  %fcntp = getelementptr i8, ptr %fp, i64 8
  %fcnt = load i64, ptr %fcntp
  %fneg = icmp slt i64 %fcnt, 0
  br i1 %fneg, label %frame_persist, label %frame_inline
frame_persist:
  %pn = sub i64 0, %fcnt
  %ppp = getelementptr i8, ptr %fp, i64 16
  %parr = load ptr, ptr %ppp
  br label %pslot_loop
pslot_loop:
  %psi = phi i64 [ 0, %frame_persist ], [ %psinext, %pslot_body ]
  %psdon = icmp sge i64 %psi, %pn
  br i1 %psdon, label %frame_next, label %pslot_body
pslot_body:
  %ppp2 = getelementptr i64, ptr %parr, i64 %psi
  %psa = load i64, ptr %ppp2
  %psp = inttoptr i64 %psa to ptr
  %psv = load i64, ptr %psp
  call void @x_gc_mark_value(i64 %psv)
  %psinext = add i64 %psi, 1
  br label %pslot_loop
frame_inline:
  %fvals = getelementptr i8, ptr %fp, i64 16
  br label %slot_loop
slot_loop:
  %si = phi i64 [ 0, %frame_inline ], [ %sinext, %slot_body ]
  %sdon = icmp sge i64 %si, %fcnt
  br i1 %sdon, label %frame_next, label %slot_body
slot_body:
  %slotp = getelementptr i64, ptr %fvals, i64 %si
  %val = load i64, ptr %slotp
  call void @x_gc_mark_value(i64 %val)
  %sinext = add i64 %si, 1
  br label %slot_loop
frame_next:
  br label %frame_loop
scan_prog:
  call void @x_gc_scan_program_roots()
  br label %work_loop
work_loop:
  %wlen = load i64, ptr @x_gc_stack_len
  %wdone = icmp sle i64 %wlen, 0
  br i1 %wdone, label %sweep, label %work_pop
work_pop:
  %wlen2 = sub i64 %wlen, 1
  store i64 %wlen2, ptr @x_gc_stack_len
  %wsp = load ptr, ptr @x_gc_stack
  %wep = getelementptr ptr, ptr %wsp, i64 %wlen2
  %h = load ptr, ptr %wep
  %hdr = load i64, ptr %h
  %k = lshr i64 %hdr, 24
  %km = and i64 %k, 15
  %su = and i64 %hdr, 16777215
  %payload = getelementptr i8, ptr %h, i64 8
  switch i64 %km, label %work_loop [ i64 1, label %scan_rec i64 3, label %scan_list i64 4, label %scan_map i64 6, label %scan_iter ]
scan_rec:
  %rw = mul i64 %su, 2
  %rw2 = sub i64 %rw, 1
  br label %rec_loop
rec_loop:
  %ri = phi i64 [ 0, %scan_rec ], [ %rinext, %rec_body ]
  %rdone = icmp sge i64 %ri, %rw2
  br i1 %rdone, label %work_loop, label %rec_body
rec_body:
  %rp = getelementptr i64, ptr %payload, i64 %ri
  %rv = load i64, ptr %rp
  call void @x_gc_mark_value(i64 %rv)
  %rinext = add i64 %ri, 1
  br label %rec_loop
scan_list:
  %lcp = getelementptr i8, ptr %payload, i64 8
  %lcap = load i64, ptr %lcp
  %ldp = getelementptr i8, ptr %payload, i64 16
  %ldata = load ptr, ptr %ldp
  br label %l_loop
l_loop:
  %li = phi i64 [ 0, %scan_list ], [ %linext, %l_body ]
  %ldone = icmp sge i64 %li, %lcap
  br i1 %ldone, label %work_loop, label %l_body
l_body:
  %lp = getelementptr i64, ptr %ldata, i64 %li
  %lv_l = load i64, ptr %lp
  call void @x_gc_mark_value(i64 %lv_l)
  %linext = add i64 %li, 1
  br label %l_loop
scan_map:
  %mcp = getelementptr i8, ptr %payload, i64 8
  %mcap = load i64, ptr %mcp
  %mkp = getelementptr i8, ptr %payload, i64 16
  %mkarr = load ptr, ptr %mkp
  %mvp = getelementptr i8, ptr %payload, i64 24
  %mvarr = load ptr, ptr %mvp
  br label %m_loop
m_loop:
  %mi = phi i64 [ 0, %scan_map ], [ %minext, %m_body ]
  %mdone = icmp sge i64 %mi, %mcap
  br i1 %mdone, label %work_loop, label %m_body
m_body:
  %mkp2 = getelementptr i64, ptr %mkarr, i64 %mi
  %mkv = load i64, ptr %mkp2
  call void @x_gc_mark_value(i64 %mkv)
  %mvp2 = getelementptr i64, ptr %mvarr, i64 %mi
  %mvv = load i64, ptr %mvp2
  call void @x_gc_mark_value(i64 %mvv)
  %minext = add i64 %mi, 1
  br label %m_loop
scan_iter:
  br label %it_loop
it_loop:
  %iti = phi i64 [ 0, %scan_iter ], [ %itinext, %it_body ]
  %itdone = icmp sge i64 %iti, 5
  br i1 %itdone, label %work_loop, label %it_body
it_body:
  %itp = getelementptr i64, ptr %payload, i64 %iti
  %itv = load i64, ptr %itp
  call void @x_gc_mark_value(i64 %itv)
  %itinext = add i64 %iti, 1
  br label %it_loop
sweep:
  store i64 0, ptr @x_gc_live
  %a0 = load ptr, ptr @x_gc_arenas
  br label %arena_loop
arena_loop:
  %ar = phi ptr [ %a0, %sweep ], [ %arnext, %arena_next ]
  %ardone = icmp eq ptr %ar, null
  br i1 %ardone, label %finish, label %arena_body
arena_body:
  %asp = getelementptr i8, ptr %ar, i64 8
  %bstart = load ptr, ptr %asp
  %aup = getelementptr i8, ptr %ar, i64 16
  %bend = load ptr, ptr %aup
  br label %block_loop
block_loop:
  %p = phi ptr [ %bstart, %arena_body ], [ %pnext, %block_advance ]
  %bdone = icmp uge ptr %p, %bend
  br i1 %bdone, label %arena_next, label %block_body
block_body:
  %bhdr = load i64, ptr %p
  %bmag = lshr i64 %bhdr, 29
  %bok = icmp eq i64 %bmag, 5785411
  br i1 %bok, label %block_ok, label %arena_next
block_ok:
  %bsu = and i64 %bhdr, 16777215
  %bs = shl i64 %bsu, 4
  %pnext = getelementptr i8, ptr %p, i64 %bs
  %bkm = lshr i64 %bhdr, 24
  %bkm2 = and i64 %bkm, 15
  %isfree = icmp eq i64 %bkm2, 0
  br i1 %isfree, label %block_advance, label %livecheck
livecheck:
  %markbit = and i64 %bhdr, 268435456
  %alive = icmp ne i64 %markbit, 0
  br i1 %alive, label %aliveblk, label %deadblk
aliveblk:
  %hdrclear = and i64 %bhdr, -268435457
  store i64 %hdrclear, ptr %p
  %lva = load i64, ptr @x_gc_live
  %lv2 = add i64 %lva, %bs
  store i64 %lv2, ptr @x_gc_live
  br label %block_advance
deadblk:
  switch i64 %bkm2, label %dead_after [ i64 3, label %dead_list i64 4, label %dead_map i64 5, label %dead_builder i64 7, label %dead_builder ]
dead_list:
  %dlp = getelementptr i8, ptr %p, i64 24
  %dld = load ptr, ptr %dlp
  call void @free(ptr %dld)
  br label %dead_after
dead_map:
  %dmkp = getelementptr i8, ptr %p, i64 24
  %dmk = load ptr, ptr %dmkp
  call void @free(ptr %dmk)
  %dmvp = getelementptr i8, ptr %p, i64 32
  %dmv = load ptr, ptr %dmvp
  call void @free(ptr %dmv)
  br label %dead_after
dead_builder:
  %dbp = getelementptr i8, ptr %p, i64 24
  %dbd = load ptr, ptr %dbp
  call void @free(ptr %dbd)
  br label %dead_after
dead_after:
  %freehdr = and i64 %bhdr, -520093697
  store i64 %freehdr, ptr %p
  %fsmall = icmp ult i64 %bsu, 1024
  br i1 %fsmall, label %addfree, label %block_advance
addfree:
  %flp2 = getelementptr [1024 x ptr], ptr @x_gc_free, i64 0, i64 %bsu
  %fh = load ptr, ptr %flp2
  %fnp = getelementptr i8, ptr %p, i64 8
  store ptr %fh, ptr %fnp
  store ptr %p, ptr %flp2
  br label %block_advance
block_advance:
  br label %block_loop
arena_next:
  %arnp = getelementptr i8, ptr %ar, i64 0
  %arnext = load ptr, ptr %arnp
  br label %arena_loop
finish:
  store i64 0, ptr @x_gc_since
  %lv3 = load i64, ptr @x_gc_live
  %thr0 = mul i64 %lv3, 2
  %thr1 = icmp slt i64 %thr0, 16777216
  %thr2 = select i1 %thr1, i64 16777216, i64 %thr0
  %thr3 = icmp sgt i64 %thr2, 268435456
  %thr4 = select i1 %thr3, i64 268435456, i64 %thr2
  store i64 %thr4, ptr @x_gc_threshold
  ret void
}

define internal void @x_gc_scan_program_roots() {
entry:
  store ptr null, ptr @x_str_get_last_ptr
  store ptr null, ptr @x_str_len_last_ptr
  store ptr null, ptr @x_off_last_ptr
  store ptr null, ptr @x_small_str_ptr
  store ptr null, ptr @x_large_str_ptr
  %thrown = load i64, ptr @x_thrown_val
  call void @x_gc_mark_value(i64 %thrown)
`)
    let mutable gi = 0
    while gi < prog.globals.length() {
        when prog.global_kinds[gi] is {
            Stage1XirScalarKind.sk_float => { }
            _ => {
                out.append("  %gv")
                out.append(string(gi))
                out.append(" = load i64, ptr @x_global_")
                out.append(string(gi))
                out.append("\n")
                out.append("  call void @x_gc_mark_value(i64 %gv")
                out.append(string(gi))
                out.append(")\n")
            }
        }
        gi += 1
    }
    out.append("  ret void\n}}\n\n")
    out.append(`@x_gc_mode = internal global i32 0, align 4
@x_gc_str_env = private unnamed_addr constant [5 x i8] c"X_GC\00"
@x_gc_str_lxr = private unnamed_addr constant [4 x i8] c"lxr\00"
@x_gc_str_zgc = private unnamed_addr constant [4 x i8] c"zgc\00"
@x_gc_str_greentea = private unnamed_addr constant [9 x i8] c"greentea\00"
@x_gc_str_datas = private unnamed_addr constant [6 x i8] c"datas\00"
@x_gc_mode_table = private unnamed_addr constant [4 x ptr] [ptr @x_gc_str_lxr, ptr @x_gc_str_zgc, ptr @x_gc_str_greentea, ptr @x_gc_str_datas], align 8
@x_gc_strategy_counters = internal global [4 x i64] zeroinitializer, align 16
@x_gc_zgc_epoch = internal global i32 0, align 4
@x_gc_zgc_barrier_hits = internal global i64 0, align 8
@x_gc_zgc_relocated = internal global i64 0, align 8
@x_gc_greentea_pages = internal global i64 0, align 8
@x_gc_greentea_bitmap = internal global i64 0, align 8
@x_gc_datas_budget = internal global i64 1048576, align 8
@x_gc_datas_alloc_last = internal global i64 0, align 8
@x_gc_datas_survival = internal global i64 0, align 8

define internal void @x_gc_runtime_init() {
entry:
  %d = load i32, ptr @x_gc_default_mode
  store i32 %d, ptr @x_gc_mode
  %is_lxr = icmp eq i32 %d, 0
  br i1 %is_lxr, label %bb.after_env, label %bb.set_initial
bb.set_initial:
  %is_zgc = icmp eq i32 %d, 1
  br i1 %is_zgc, label %bb.init_zgc, label %bb.init_not_zgc
bb.init_zgc:
  store i64 100663296, ptr @x_gc_threshold
  br label %bb.after_env
bb.init_not_zgc:
  %is_gt = icmp eq i32 %d, 2
  br i1 %is_gt, label %bb.init_gt, label %bb.init_datas
bb.init_gt:
  store i64 67108864, ptr @x_gc_threshold
  br label %bb.after_env
bb.init_datas:
  store i64 67108864, ptr @x_gc_threshold
  br label %bb.after_env
bb.after_env:
  %e = call ptr @getenv(ptr @x_gc_str_env)
  %has = icmp ne ptr %e, null
  br i1 %has, label %bb.check, label %bb.done
bb.check:
  %c0 = call i32 @strcmp(ptr %e, ptr @x_gc_str_lxr)
  %i0 = icmp eq i32 %c0, 0
  br i1 %i0, label %bb.set0, label %bb.chk1
bb.set0:
  store i32 0, ptr @x_gc_mode
  br label %bb.done
bb.chk1:
  %c1 = call i32 @strcmp(ptr %e, ptr @x_gc_str_zgc)
  %i1 = icmp eq i32 %c1, 0
  br i1 %i1, label %bb.set1, label %bb.chk2
bb.set1:
  store i32 1, ptr @x_gc_mode
  store i64 100663296, ptr @x_gc_threshold
  br label %bb.done
bb.chk2:
  %c2 = call i32 @strcmp(ptr %e, ptr @x_gc_str_greentea)
  %i2 = icmp eq i32 %c2, 0
  br i1 %i2, label %bb.set2, label %bb.chk3
bb.set2:
  store i32 2, ptr @x_gc_mode
  store i64 67108864, ptr @x_gc_threshold
  br label %bb.done
bb.chk3:
  %c3 = call i32 @strcmp(ptr %e, ptr @x_gc_str_datas)
  %i3 = icmp eq i32 %c3, 0
  br i1 %i3, label %bb.set3, label %bb.done
bb.set3:
  store i32 3, ptr @x_gc_mode
  store i64 67108864, ptr @x_gc_threshold
  br label %bb.done
bb.done:
  ret void
}

define internal i64 @x_gc_zgc_read_barrier(i64 %v) {
entry:
  %hits = load i64, ptr @x_gc_zgc_barrier_hits
  %nh = add i64 %hits, 1
  store i64 %nh, ptr @x_gc_zgc_barrier_hits
  %isptr = and i64 %v, 15
  %aligned = icmp eq i64 %isptr, 0
  %masked = and i64 %v, -4
  %res = select i1 %aligned, i64 %masked, i64 %v
  ret i64 %res
}

define internal void @x_gc_policy_lxr() {
entry:
  %p = getelementptr i64, ptr @x_gc_strategy_counters, i64 0
  %c = load i64, ptr %p
  %nc = add i64 %c, 1
  store i64 %nc, ptr %p
  ret void
}

define internal void @x_gc_policy_zgc() {
entry:
  %ep = load i32, ptr @x_gc_zgc_epoch
  %nep = add i32 %ep, 1
  store i32 %nep, ptr @x_gc_zgc_epoch
  %p = getelementptr i64, ptr @x_gc_strategy_counters, i64 1
  %c = load i64, ptr %p
  %nc = add i64 %c, 1
  store i64 %nc, ptr %p
  ret void
}

define internal void @x_gc_policy_greentea() {
entry:
  %p = getelementptr i64, ptr @x_gc_strategy_counters, i64 2
  %c = load i64, ptr %p
  %nc = add i64 %c, 1
  store i64 %nc, ptr %p
  ret void
}

define internal void @x_gc_policy_datas() {
entry:
  %p = getelementptr i64, ptr @x_gc_strategy_counters, i64 3
  %c = load i64, ptr %p
  %nc = add i64 %c, 1
  store i64 %nc, ptr %p
  ret void
}

define internal void @x_gc_lxr_policy() {
entry:
  call void @x_gc_policy_lxr()
  call void @x_gc_lxr_collect()
  ret void
}

define internal void @x_gc_zgc_collect() {
entry:
  call void @x_gc_policy_zgc()
  call void @x_gc_lxr_collect()
  %live = load i64, ptr @x_gc_live
  %rel = load i64, ptr @x_gc_zgc_relocated
  %nrel = add i64 %rel, %live
  store i64 %nrel, ptr @x_gc_zgc_relocated
  store i64 0, ptr @x_gc_zgc_barrier_hits
  %budget = mul i64 %live, 3
  %minok = icmp slt i64 %budget, 67108864
  %b0 = select i1 %minok, i64 67108864, i64 %budget
  %maxok = icmp sgt i64 %b0, 201326592
  %b1 = select i1 %maxok, i64 201326592, i64 %b0
  store i64 %b1, ptr @x_gc_threshold
  ret void
}

define internal void @x_gc_greentea_collect() {
entry:
  call void @x_gc_policy_greentea()
  %bm = alloca i64, align 8
  store i64 0, ptr %bm
  %head = load ptr, ptr @x_gc_arenas
  br label %bb.outer
bb.outer:
  %ar = phi ptr [ %head, %entry ], [ %next, %bb.after_arena ]
  %done = icmp eq ptr %ar, null
  br i1 %done, label %bb.finish, label %bb.pages
bb.pages:
  %start = getelementptr i8, ptr %ar, i64 32
  %endp0 = getelementptr i8, ptr %ar, i64 24
  %endp = load ptr, ptr %endp0
  br label %bb.page
bb.page:
  %pg = phi ptr [ %start, %bb.pages ], [ %pgnext, %bb.page_next ]
  %cnt = phi i64 [ 0, %bb.pages ], [ %cntnext, %bb.page_next ]
  %over = icmp uge ptr %pg, %endp
  br i1 %over, label %bb.after_arena, label %bb.page_body
bb.page_body:
  %word = load i64, ptr %pg
  %nz = icmp ne i64 %word, 0
  %idx = and i64 %cnt, 63
  %bit = shl i64 1, %idx
  %addbit = select i1 %nz, i64 %bit, i64 0
  %old = load i64, ptr %bm
  %new = or i64 %old, %addbit
  store i64 %new, ptr %bm
  br label %bb.page_next
bb.page_next:
  %pgnext = getelementptr i8, ptr %pg, i64 4096
  %cntnext = add i64 %cnt, 1
  br label %bb.page
bb.after_arena:
  store i64 %cnt, ptr @x_gc_greentea_pages
  %bmv = load i64, ptr %bm
  store i64 %bmv, ptr @x_gc_greentea_bitmap
  %nextp = getelementptr i8, ptr %ar, i64 0
  %next = load ptr, ptr %nextp
  br label %bb.outer
bb.finish:
  call void @x_gc_lxr_collect()
  %live = load i64, ptr @x_gc_live
  %th = shl i64 %live, 1
  %minok = icmp slt i64 %th, 67108864
  %t0 = select i1 %minok, i64 67108864, i64 %th
  %maxok = icmp sgt i64 %t0, 134217728
  %t1 = select i1 %maxok, i64 134217728, i64 %t0
  store i64 %t1, ptr @x_gc_threshold
  ret void
}

define internal void @x_gc_datas_collect() {
entry:
  call void @x_gc_policy_datas()
  call void @x_gc_lxr_collect()
  %live = load i64, ptr @x_gc_live
  %alloc = load i64, ptr @x_gc_since
  %prev = load i64, ptr @x_gc_datas_alloc_last
  %rate = add i64 %alloc, %prev
  %rate4 = lshr i64 %rate, 2
  %live2 = shl i64 %live, 1
  %budget0 = add i64 %live2, %rate4
  %budget1 = add i64 %budget0, 1048576
  %minok = icmp slt i64 %budget1, 16777216
  %b0 = select i1 %minok, i64 16777216, i64 %budget1
  %maxok = icmp sgt i64 %b0, 268435456
  %b1 = select i1 %maxok, i64 268435456, i64 %b0
  store i64 %b1, ptr @x_gc_datas_budget
  store i64 %alloc, ptr @x_gc_datas_alloc_last
  %tot = add i64 %live, %rate
  %zero = icmp eq i64 %tot, 0
  %ratio = udiv i64 %live, %tot
  %sel = select i1 %zero, i64 0, i64 %ratio
  %surv = mul i64 %sel, 1000
  store i64 %surv, ptr @x_gc_datas_survival
  store i64 %b1, ptr @x_gc_threshold
  ret void
}

define internal void @x_gc_dispatch() {
entry:
  %m = load i32, ptr @x_gc_mode
  switch i32 %m, label %bb.lxr [
    i32 0, label %bb.lxr
    i32 1, label %bb.zgc
    i32 2, label %bb.gt
    i32 3, label %bb.datas
  ]
bb.lxr:
  call void @x_gc_lxr_policy()
  br label %bb.done
bb.zgc:
  call void @x_gc_zgc_collect()
  br label %bb.done
bb.gt:
  call void @x_gc_greentea_collect()
  br label %bb.done
bb.datas:
  call void @x_gc_datas_collect()
  br label %bb.done
bb.done:
  ret void
}

define internal void @x_gc() {
entry:
  call void @x_gc_dispatch()
  ret void
}
`)
    return out.to_string()
}

// ---------------------------------------------------------------- record helpers

// String data view helpers: small strings keep inline bytes at ptr+8 while
// large strings (> 8192 bytes) store a malloc-backed pointer at ptr+8 with
// flag bit 1 set (GC kind 7 frees that pointer during sweep).  x_str_data
// returns the actual byte pointer for either representation; x_str_set_ascii
// updates the ASCII flag while preserving the external marker bit.
function stage1_emit_llvm_str_view_helper_text() -> string {
    return `define internal ptr @x_str_data(ptr nonnull %s) {
entry:
  %fp = getelementptr i8, ptr %s, i64 -8
  %fl = load i64, ptr %fp, !tbaa !9013
  %eb = and i64 %fl, 2
  %ext = icmp ne i64 %eb, 0
  br i1 %ext, label %yes, label %no
yes:
  %pp = getelementptr i8, ptr %s, i64 8
  %p = load ptr, ptr %pp, !tbaa !9012
  ret ptr %p
no:
  %inl = getelementptr i8, ptr %s, i64 8
  ret ptr %inl
}
define internal void @x_str_set_ascii(ptr nonnull %s, i64 %ascii) {
entry:
  %fp = getelementptr i8, ptr %s, i64 -8
  %old = load i64, ptr %fp, !tbaa !9013
  %keep = and i64 %old, 2
  %a = and i64 %ascii, 1
  %new = or i64 %keep, %a
  store i64 %new, ptr %fp, !tbaa !9013
  ret void
}
`
}

// Heap allocation helper for record objects.  @x_rec_alloc(n) allocates a
// fresh block of n eight-byte i64 field slots (one slot for empty records so
// every construction has a distinct non-null pointer) via libc @calloc and
// traps on allocation failure.  Emitted only when a record is constructed.
function stage1_emit_llvm_record_alloc_helper_text() -> string {
    return `define internal ptr @x_rec_alloc(i64 %n) {
entry:
  %is_zero = icmp eq i64 %n, 0
  %count = select i1 %is_zero, i64 1, i64 %n
  %bytes = mul i64 %count, 8
  %raw = call ptr @x_gc_alloc(i64 %bytes, i32 1)
  ret ptr %raw
}
`
}

// ---------------------------------------------------------------- string helpers

// Self-contained NativeString helper definitions.  A NativeString pointer
// points at `{ i64 len; [len x i8] bytes }` (bytes at byte offset 8), the
// layout emitted for @x_str_<n> globals and expected by
// @x_native_print_string.  Each helper is emitted only when used.

// Content equality: 1 when lengths and all bytes match, else 0 (C runtime
// x_equal_val string branch).
function stage1_emit_llvm_string_eq_helper_text() -> string {
    return `define internal i64 @x_native_string_eq(ptr %a, ptr %b) {
entry:
  %a_len_ptr = getelementptr i8, ptr %a, i64 0
  %a_len = load i64, ptr %a_len_ptr, !tbaa !9010
  %b_len_ptr = getelementptr i8, ptr %b, i64 0
  %b_len = load i64, ptr %b_len_ptr, !tbaa !9010
  %len_eq = icmp eq i64 %a_len, %b_len
  br i1 %len_eq, label %bb.len.ok, label %bb.ret.false
bb.len.ok:
  %a_data = call ptr @x_str_data(ptr %a)
  %b_data = call ptr @x_str_data(ptr %b)
  br label %bb.loop
bb.loop:
  %i = phi i64 [ 0, %bb.len.ok ], [ %i.next, %bb.cont ]
  %done = icmp sge i64 %i, %a_len
  br i1 %done, label %bb.ret.true, label %bb.body
bb.body:
  %a_elem = getelementptr i8, ptr %a_data, i64 %i
  %a_byte = load i8, ptr %a_elem, !tbaa !9014
  %b_elem = getelementptr i8, ptr %b_data, i64 %i
  %b_byte = load i8, ptr %b_elem, !tbaa !9014
  %byte_eq = icmp eq i8 %a_byte, %b_byte
  br i1 %byte_eq, label %bb.cont, label %bb.ret.false
bb.cont:
  %i.next = add i64 %i, 1
  br label %bb.loop
bb.ret.true:
  ret i64 1
bb.ret.false:
  ret i64 0
}
`
}

// Ordering: -1 / 0 / 1 by unsigned byte lexicographic order over the common
// prefix, then by byte length (C runtime x_compare_vals string branch, which
// matches code point order for valid UTF-8).
function stage1_emit_llvm_string_cmp_helper_text() -> string {
    return `define internal i64 @x_native_string_cmp(ptr %a, ptr %b) {
entry:
  %a_len_ptr = getelementptr i8, ptr %a, i64 0
  %a_len = load i64, ptr %a_len_ptr, !tbaa !9010
  %b_len_ptr = getelementptr i8, ptr %b, i64 0
  %b_len = load i64, ptr %b_len_ptr, !tbaa !9010
  %a_data = call ptr @x_str_data(ptr %a)
  %b_data = call ptr @x_str_data(ptr %b)
  %a_lt_b = icmp slt i64 %a_len, %b_len
  %min_len = select i1 %a_lt_b, i64 %a_len, i64 %b_len
  br label %bb.loop
bb.loop:
  %i = phi i64 [ 0, %entry ], [ %i.next, %bb.cont ]
  %done = icmp sge i64 %i, %min_len
  br i1 %done, label %bb.lengths, label %bb.body
bb.body:
  %a_elem = getelementptr i8, ptr %a_data, i64 %i
  %a_byte = load i8, ptr %a_elem, !tbaa !9014
  %b_elem = getelementptr i8, ptr %b_data, i64 %i
  %b_byte = load i8, ptr %b_elem, !tbaa !9014
  %byte_eq = icmp eq i8 %a_byte, %b_byte
  br i1 %byte_eq, label %bb.cont, label %bb.diff
bb.cont:
  %i.next = add i64 %i, 1
  br label %bb.loop
bb.diff:
  %byte_lt = icmp ult i8 %a_byte, %b_byte
  br i1 %byte_lt, label %bb.ret.neg, label %bb.ret.pos
bb.lengths:
  %len_lt = icmp slt i64 %a_len, %b_len
  br i1 %len_lt, label %bb.ret.neg, label %bb.len_ge
bb.len_ge:
  %len_gt = icmp sgt i64 %a_len, %b_len
  br i1 %len_gt, label %bb.ret.pos, label %bb.ret.zero
bb.ret.neg:
  ret i64 -1
bb.ret.zero:
  ret i64 0
bb.ret.pos:
  ret i64 1
}
`
}

// UTF-8 code point count: counts bytes whose top two bits are not `10`
// (C runtime x_utf8_len; ASCII fast path is equivalent).
function stage1_emit_llvm_string_length_helper_text() -> string {
    return `define internal i64 @x_native_string_length(ptr %s) {
entry:
  %lflagp = getelementptr i8, ptr %s, i64 -8
  %lflag = load i64, ptr %lflagp, !tbaa !9013
  %lflag1 = and i64 %lflag, 1
  %lisascii = icmp ne i64 %lflag1, 0
  br i1 %lisascii, label %bb.asciilen, label %bb.full
bb.asciilen:
  %alen = load i64, ptr %s, !tbaa !9010
  ret i64 %alen
bb.full:
  %lp = load ptr, ptr @x_str_len_last_ptr
  %same = icmp eq ptr %lp, %s
  br i1 %same, label %bb.hit, label %bb.miss
bb.hit:
  %lv = load i64, ptr @x_str_len_last_val
  ret i64 %lv
bb.miss:
  %len_ptr = getelementptr i8, ptr %s, i64 0
  %len = load i64, ptr %len_ptr, !tbaa !9010
  %data = call ptr @x_str_data(ptr %s)
  br label %bb.loop
bb.loop:
  %i = phi i64 [ 0, %bb.miss ], [ %i.next, %bb.body ]
  %count = phi i64 [ 0, %bb.miss ], [ %count.next, %bb.body ]
  %done = icmp sge i64 %i, %len
  br i1 %done, label %bb.exit, label %bb.body
bb.body:
  %elem = getelementptr i8, ptr %data, i64 %i
  %byte = load i8, ptr %elem, !tbaa !9014
  %masked = and i8 %byte, 192
  %is_cont = icmp eq i8 %masked, 128
  %inc = select i1 %is_cont, i64 0, i64 1
  %count.next = add i64 %count, %inc
  %i.next = add i64 %i, 1
  br label %bb.loop
bb.exit:
  store ptr %s, ptr @x_str_len_last_ptr
  store i64 %count, ptr @x_str_len_last_val
  ret i64 %count
}
`
}

// Byte allocator for heap strings.  @x_str_alloc(size) allocates `size` bytes
// of string payload plus an 8-byte prefix holding the string flags (bit 0 =
// ASCII-only) and returns a pointer to the `{ i64 len; bytes at +8 }` view
// (flags live at ptr-8).  Traps on allocation failure.  It is emitted only
// when a heap-allocating string operation (concat, slice, int/char formatting)
// is used; the string helpers below share it.
function stage1_emit_llvm_str_alloc_helper_text() -> string {
    return `define internal ptr @x_str_alloc(i64 %size) {
entry:
  %len = sub i64 %size, 8
  %big = icmp ugt i64 %len, 8192
  br i1 %big, label %ext, label %inl
inl:
  %payload = add i64 %size, 8
  %base = call ptr @x_gc_alloc(i64 %payload, i32 2)
  %sp = getelementptr i8, ptr %base, i64 8
  %ifp = getelementptr i8, ptr %sp, i64 -8
  store i64 0, ptr %ifp, !tbaa !9013
  ret ptr %sp
ext:
  %alloclen = add i64 %len, 1
  %d = call ptr @malloc(i64 %alloclen)
  %isnull = icmp eq ptr %d, null
  br i1 %isnull, label %trap, label %ok
trap:
  call void @llvm.trap()
  unreachable
ok:
  %base2 = call ptr @x_gc_alloc(i64 24, i32 7)
  %sp2 = getelementptr i8, ptr %base2, i64 8
  %pp = getelementptr i8, ptr %sp2, i64 8
  store ptr %d, ptr %pp
  %fp = getelementptr i8, ptr %sp2, i64 -8
  store i64 2, ptr %fp
  %since = load i64, ptr @x_gc_since
  %since2 = add i64 %since, %len
  store i64 %since2, ptr @x_gc_since
  ret ptr %sp2
}
`
}

// UTF-8 code point index -> byte offset, matching the C runtime x_utf8_offset:
// walk bytes, returning the current byte index when the code point counter
// equals the requested index, then skip continuation bytes (10xxxxxx) after
// each scalar; returns the byte length when the index is at/past the end.
// Used by the slice and typed_string_get helpers.
function stage1_emit_llvm_string_offset_helper_text() -> string {
    return `define internal i64 @x_native_string_offset(ptr %s, i64 %cp) {
entry:
  %oflagp = getelementptr i8, ptr %s, i64 -8
  %oflag = load i64, ptr %oflagp, !tbaa !9013
  %oflag1 = and i64 %oflag, 1
  %oisascii = icmp ne i64 %oflag1, 0
  br i1 %oisascii, label %bb.ascii.off, label %bb.full
bb.ascii.off:
  %alen = load i64, ptr %s, !tbaa !9010
  %alt0 = icmp slt i64 %cp, 0
  %age = icmp sge i64 %cp, %alen
  %aoob = or i1 %alt0, %age
  %aoff = select i1 %aoob, i64 %alen, i64 %cp
  ret i64 %aoff
bb.full:
  %len_ptr = getelementptr i8, ptr %s, i64 0
  %len = load i64, ptr %len_ptr, !tbaa !9010
  %data = call ptr @x_str_data(ptr %s)
  %ip = alloca i64
  %cpv = alloca i64
  %lp = load ptr, ptr @x_off_last_ptr
  %same = icmp eq ptr %lp, %s
  %lc = load i64, ptr @x_off_last_cp
  %ge = icmp sge i64 %cp, %lc
  %fast = and i1 %same, %ge
  br i1 %fast, label %bb.fast, label %bb.slow
bb.fast:
  %lb = load i64, ptr @x_off_last_byte
  store i64 %lb, ptr %ip
  store i64 %lc, ptr %cpv
  br label %bb.loop
bb.slow:
  store i64 0, ptr %ip
  store i64 0, ptr %cpv
  br label %bb.loop
bb.loop:
  %i = load i64, ptr %ip
  %c = load i64, ptr %cpv
  %done = icmp sge i64 %i, %len
  br i1 %done, label %bb.exit, label %bb.body
bb.body:
  %at = icmp eq i64 %c, %cp
  br i1 %at, label %bb.exit, label %bb.advance
bb.advance:
  %i1 = add i64 %i, 1
  br label %bb.skip
bb.skip:
  %si = phi i64 [ %i1, %bb.advance ], [ %si.next, %bb.skip.body ]
  %s_done = icmp sge i64 %si, %len
  br i1 %s_done, label %bb.next, label %bb.skip.body
bb.skip.body:
  %selem = getelementptr i8, ptr %data, i64 %si
  %sbyte = load i8, ptr %selem, !tbaa !9014
  %smasked = and i8 %sbyte, 192
  %scont = icmp eq i8 %smasked, 128
  %si.next = add i64 %si, 1
  br i1 %scont, label %bb.skip, label %bb.next
bb.next:
  %i.next = phi i64 [ %si, %bb.skip ], [ %si, %bb.skip.body ]
  %c.next = add i64 %c, 1
  store i64 %i.next, ptr %ip
  store i64 %c.next, ptr %cpv
  br label %bb.loop
bb.exit:
  %ri = load i64, ptr %ip
  %rc = load i64, ptr %cpv
  store ptr %s, ptr @x_off_last_ptr
  store i64 %rc, ptr @x_off_last_cp
  store i64 %ri, ptr @x_off_last_byte
  ret i64 %ri
}
`
}

function stage1_emit_llvm_string_get_helper_text() -> string {
    return `define internal i64 @x_native_string_get(ptr %s, i64 %index) {
entry:
  %gflagp = getelementptr i8, ptr %s, i64 -8
  %gflag = load i64, ptr %gflagp, !tbaa !9013
  %gflag1 = and i64 %gflag, 1
  %gisascii = icmp ne i64 %gflag1, 0
  br i1 %gisascii, label %bb.ascii.check, label %bb.full
bb.ascii.check:
  %alen_ptr = getelementptr i8, ptr %s, i64 0
  %alen = load i64, ptr %alen_ptr, !tbaa !9010
  %aneg = icmp slt i64 %index, 0
  %age = icmp sge i64 %index, %alen
  %abad = or i1 %aneg, %age
  br i1 %abad, label %bb.trap, label %bb.ascii.ret
bb.ascii.ret:
  %adata = call ptr @x_str_data(ptr %s)
  %aelem = getelementptr i8, ptr %adata, i64 %index
  %abyte = load i8, ptr %aelem, !tbaa !9014
  %az = zext i8 %abyte to i64
  ret i64 %az
bb.full:
  %len_ptr = getelementptr i8, ptr %s, i64 0
  %len = load i64, ptr %len_ptr, !tbaa !9010
  %data = call ptr @x_str_data(ptr %s)
  %offp = alloca i64
  %neg = icmp slt i64 %index, 0
  br i1 %neg, label %bb.trap, label %bb.lencheck
bb.lencheck:
  %small = icmp sle i64 %len, 256
  br i1 %small, label %bb.small.init, label %bb.init
bb.small.init:
  %sp = load ptr, ptr @x_small_str_ptr
  %samep = icmp eq ptr %sp, %s
  br i1 %samep, label %bb.small.flag, label %bb.small.scan.init
bb.small.flag:
  %sf = load i64, ptr @x_small_str_ascii
  %ok = icmp ne i64 %sf, 0
  br i1 %ok, label %bb.small.direct, label %bb.slow
bb.small.scan.init:
  br label %bb.small.scan
bb.small.scan:
  %ssi = phi i64 [ 0, %bb.small.scan.init ], [ %ssi1, %bb.small.scan.body ]
  %sascii = phi i1 [ true, %bb.small.scan.init ], [ %snext, %bb.small.scan.body ]
  %sdone = icmp sge i64 %ssi, %len
  br i1 %sdone, label %bb.small.scan.done, label %bb.small.scan.body
bb.small.scan.body:
  %se = getelementptr i8, ptr %data, i64 %ssi
  %sb = load i8, ptr %se, !tbaa !9014
  %shi = and i8 %sb, 128
  %sok = icmp eq i8 %shi, 0
  %snext = and i1 %sascii, %sok
  %ssi1 = add i64 %ssi, 1
  br label %bb.small.scan
bb.small.scan.done:
  store ptr %s, ptr @x_small_str_ptr
  %sflag = zext i1 %sascii to i64
  store i64 %sflag, ptr @x_small_str_ascii
  br i1 %sascii, label %bb.small.direct, label %bb.slow
bb.small.direct:
  %soob = icmp uge i64 %index, %len
  br i1 %soob, label %bb.trap, label %bb.small.ret
bb.small.ret:
  %sde = getelementptr i8, ptr %data, i64 %index
  %sdb = load i8, ptr %sde, !tbaa !9014
  %sdz = zext i8 %sdb to i64
  ret i64 %sdz
bb.init:
  %lap = load ptr, ptr @x_large_str_ptr
  %lasame = icmp eq ptr %lap, %s
  br i1 %lasame, label %bb.large.flag, label %bb.large.scan.init
bb.large.flag:
  %laf = load i64, ptr @x_large_str_ascii
  %laok = icmp ne i64 %laf, 0
  br i1 %laok, label %bb.large.direct, label %bb.large.cache
bb.large.scan.init:
  br label %bb.large.scan
bb.large.scan:
  %lsi = phi i64 [ 0, %bb.large.scan.init ], [ %lsi1, %bb.large.scan.body ]
  %lascii = phi i1 [ true, %bb.large.scan.init ], [ %lanext, %bb.large.scan.body ]
  %lsdone = icmp sge i64 %lsi, %len
  br i1 %lsdone, label %bb.large.scan.done, label %bb.large.scan.body
bb.large.scan.body:
  %lse = getelementptr i8, ptr %data, i64 %lsi
  %lsb = load i8, ptr %lse, !tbaa !9014
  %lshi = and i8 %lsb, 128
  %lsok = icmp eq i8 %lshi, 0
  %lanext = and i1 %lascii, %lsok
  %lsi1 = add i64 %lsi, 1
  br label %bb.large.scan
bb.large.scan.done:
  store ptr %s, ptr @x_large_str_ptr
  %laflag = zext i1 %lascii to i64
  store i64 %laflag, ptr @x_large_str_ascii
  br i1 %lascii, label %bb.large.direct, label %bb.large.cache
bb.large.direct:
  %loob = icmp uge i64 %index, %len
  br i1 %loob, label %bb.trap, label %bb.large.ret
bb.large.ret:
  %lde = getelementptr i8, ptr %data, i64 %index
  %ldb = load i8, ptr %lde, !tbaa !9014
  %ldz = zext i8 %ldb to i64
  ret i64 %ldz
bb.large.cache:
  %lp = load ptr, ptr @x_str_get_last_ptr
  %same = icmp eq ptr %lp, %s
  %li = load i64, ptr @x_str_get_last_idx
  %li1 = add i64 %li, 1
  %seq = icmp eq i64 %li1, %index
  %fast = and i1 %same, %seq
  %seqs = icmp eq i64 %li, %index
  %fasts = and i1 %same, %seqs
  %liprev = sub i64 %li, 1
  %seqb = icmp eq i64 %liprev, %index
  %fastb = and i1 %same, %seqb
  br i1 %fast, label %bb.fast, label %bb.check.same
bb.check.same:
  br i1 %fasts, label %bb.same, label %bb.check.back
bb.same:
  %slo = load i64, ptr @x_str_get_last_off
  store i64 %slo, ptr %offp
  br label %bb.decode
bb.check.back:
  br i1 %fastb, label %bb.back, label %bb.slow
bb.back:
  %blo = load i64, ptr @x_str_get_last_off
  %bp = sub i64 %blo, 1
  br label %bb.back.skip
bb.back.skip:
  %bo = phi i64 [ %bp, %bb.back ], [ %bo1, %bb.back.skip.body ]
  %bneg = icmp slt i64 %bo, 0
  br i1 %bneg, label %bb.trap, label %bb.back.check
bb.back.check:
  %be = getelementptr i8, ptr %data, i64 %bo
  %bb = load i8, ptr %be, !tbaa !9014
  %bm = and i8 %bb, 192
  %bc = icmp eq i8 %bm, 128
  br i1 %bc, label %bb.back.skip.body, label %bb.back.ok
bb.back.skip.body:
  %bo1 = sub i64 %bo, 1
  br label %bb.back.skip
bb.back.ok:
  store i64 %bo, ptr %offp
  br label %bb.decode
bb.fast:
  %lo = load i64, ptr @x_str_get_last_off
  %adv = add i64 %lo, 1
  br label %bb.fast.skip
bb.fast.skip:
  %fo = phi i64 [ %adv, %bb.fast ], [ %fo1, %bb.fast.skip.body ]
  %fend = icmp sge i64 %fo, %len
  br i1 %fend, label %bb.trap, label %bb.fast.check
bb.fast.check:
  %fe = getelementptr i8, ptr %data, i64 %fo
  %fb = load i8, ptr %fe, !tbaa !9014
  %fm = and i8 %fb, 192
  %fc = icmp eq i8 %fm, 128
  br i1 %fc, label %bb.fast.skip.body, label %bb.fast.ok
bb.fast.skip.body:
  %fo1 = add i64 %fo, 1
  br label %bb.fast.skip
bb.fast.ok:
  store i64 %fo, ptr %offp
  br label %bb.decode
bb.slow:
  br label %bb.scan
bb.scan:
  %si = phi i64 [ 0, %bb.slow ], [ %si_next, %bb.scan.next ]
  %sc = phi i64 [ 0, %bb.slow ], [ %sc_next, %bb.scan.next ]
  %s_done = icmp sge i64 %si, %len
  br i1 %s_done, label %bb.trap, label %bb.scan.body
bb.scan.body:
  %at = icmp eq i64 %sc, %index
  br i1 %at, label %bb.scan.found, label %bb.scan.advance
bb.scan.found:
  store i64 %si, ptr %offp
  br label %bb.decode
bb.scan.advance:
  %si1 = add i64 %si, 1
  br label %bb.scan.skip
bb.scan.skip:
  %sk = phi i64 [ %si1, %bb.scan.advance ], [ %sk1, %bb.scan.skip.body ]
  %skdone = icmp sge i64 %sk, %len
  br i1 %skdone, label %bb.scan.next, label %bb.scan.skip.body
bb.scan.skip.body:
  %ske = getelementptr i8, ptr %data, i64 %sk
  %skb = load i8, ptr %ske, !tbaa !9014
  %skm = and i8 %skb, 192
  %skc = icmp eq i8 %skm, 128
  %sk1 = add i64 %sk, 1
  br i1 %skc, label %bb.scan.skip, label %bb.scan.next
bb.scan.next:
  %si_next = phi i64 [ %sk, %bb.scan.skip ], [ %sk, %bb.scan.skip.body ]
  %sc_next = add i64 %sc, 1
  br label %bb.scan
bb.decode:
  %off = load i64, ptr %offp
  %do_cache = icmp sgt i64 %len, 256
  br i1 %do_cache, label %bb.cache.up, label %bb.cache.skip
bb.cache.up:
  store ptr %s, ptr @x_str_get_last_ptr
  store i64 %index, ptr @x_str_get_last_idx
  store i64 %off, ptr @x_str_get_last_off
  br label %bb.cache.go
bb.cache.skip:
  br label %bb.cache.go
bb.cache.go:
  %off1 = add i64 %off, 1
  %off2 = add i64 %off, 2
  %off3 = add i64 %off, 3
  %elem = getelementptr i8, ptr %data, i64 %off
  %b0z = load i8, ptr %elem, !tbaa !9014
  %b0 = zext i8 %b0z to i64
  %res = alloca i64
  store i64 %b0, ptr %res
  %is_ascii = icmp ult i64 %b0, 128
  br i1 %is_ascii, label %bb.done, label %bb.try2
bb.try2:
  %m2 = and i64 %b0, 224
  %is2 = icmp eq i64 %m2, 192
  br i1 %is2, label %bb.check2, label %bb.try3
bb.check2:
  %in2 = icmp slt i64 %off1, %len
  br i1 %in2, label %bb.load2, label %bb.done
bb.load2:
  %e2 = getelementptr i8, ptr %data, i64 %off1
  %b1z = load i8, ptr %e2, !tbaa !9014
  %b1 = zext i8 %b1z to i64
  %c1m = and i64 %b1, 192
  %c1ok = icmp eq i64 %c1m, 128
  br i1 %c1ok, label %bb.calc2, label %bb.done
bb.calc2:
  %p2a = and i64 %b0, 31
  %p2b = shl i64 %p2a, 6
  %p2c = and i64 %b1, 63
  %r2 = or i64 %p2b, %p2c
  store i64 %r2, ptr %res
  br label %bb.done
bb.try3:
  %m3 = and i64 %b0, 240
  %is3 = icmp eq i64 %m3, 224
  br i1 %is3, label %bb.check3, label %bb.try4
bb.check3:
  %in3 = icmp slt i64 %off2, %len
  br i1 %in3, label %bb.load3, label %bb.done
bb.load3:
  %e3a = getelementptr i8, ptr %data, i64 %off1
  %b1z3 = load i8, ptr %e3a, !tbaa !9014
  %b1_3 = zext i8 %b1z3 to i64
  %c1m3 = and i64 %b1_3, 192
  %c1ok3 = icmp eq i64 %c1m3, 128
  br i1 %c1ok3, label %bb.load3b, label %bb.done
bb.load3b:
  %e3b = getelementptr i8, ptr %data, i64 %off2
  %b2z = load i8, ptr %e3b, !tbaa !9014
  %b2_3 = zext i8 %b2z to i64
  %c2m3 = and i64 %b2_3, 192
  %c2ok3 = icmp eq i64 %c2m3, 128
  br i1 %c2ok3, label %bb.calc3, label %bb.done
bb.calc3:
  %p3a0 = and i64 %b0, 15
  %p3a = shl i64 %p3a0, 12
  %p3b0 = and i64 %b1_3, 63
  %p3b = shl i64 %p3b0, 6
  %p3ab = or i64 %p3a, %p3b
  %p3c = and i64 %b2_3, 63
  %r3 = or i64 %p3ab, %p3c
  store i64 %r3, ptr %res
  br label %bb.done
bb.try4:
  %m4 = and i64 %b0, 248
  %is4 = icmp eq i64 %m4, 240
  br i1 %is4, label %bb.check4, label %bb.done
bb.check4:
  %in4 = icmp slt i64 %off3, %len
  br i1 %in4, label %bb.load4, label %bb.done
bb.load4:
  %e4a = getelementptr i8, ptr %data, i64 %off1
  %b1z4 = load i8, ptr %e4a, !tbaa !9014
  %b1_4 = zext i8 %b1z4 to i64
  %c1m4 = and i64 %b1_4, 192
  %c1ok4 = icmp eq i64 %c1m4, 128
  br i1 %c1ok4, label %bb.load4b, label %bb.done
bb.load4b:
  %e4b = getelementptr i8, ptr %data, i64 %off2
  %b2z4 = load i8, ptr %e4b, !tbaa !9014
  %b2_4 = zext i8 %b2z4 to i64
  %c2m4 = and i64 %b2_4, 192
  %c2ok4 = icmp eq i64 %c2m4, 128
  br i1 %c2ok4, label %bb.load4c, label %bb.done
bb.load4c:
  %e4c = getelementptr i8, ptr %data, i64 %off3
  %b3z4 = load i8, ptr %e4c, !tbaa !9014
  %b3_4 = zext i8 %b3z4 to i64
  %c3m4 = and i64 %b3_4, 192
  %c3ok4 = icmp eq i64 %c3m4, 128
  br i1 %c3ok4, label %bb.calc4, label %bb.done
bb.calc4:
  %p4a0 = and i64 %b0, 7
  %p4a = shl i64 %p4a0, 18
  %p4b0 = and i64 %b1_4, 63
  %p4b = shl i64 %p4b0, 12
  %p4ab = or i64 %p4a, %p4b
  %p4c0 = and i64 %b2_4, 63
  %p4c = shl i64 %p4c0, 6
  %p4abc = or i64 %p4ab, %p4c
  %p4d = and i64 %b3_4, 63
  %r4 = or i64 %p4abc, %p4d
  store i64 %r4, ptr %res
  br label %bb.done
bb.done:
  %result = load i64, ptr %res
  ret i64 %result
bb.trap:
  call void @llvm.trap()
  unreachable
}
`
}

// String concatenation: fresh NativeString with len = left.len + right.len and
// left bytes followed by right bytes, matching stage1_native's
// __x_native_concat / the C runtime x_concat_strings.  Negative or overflowing
// lengths trap.  Result layout `{ i64 len; bytes at +8 }`.
function stage1_emit_llvm_string_concat_helper_text() -> string {
    return `define internal ptr @x_native_string_concat(ptr %a, ptr %b) {
entry:
  %a_len_ptr = getelementptr i8, ptr %a, i64 0
  %a_len = load i64, ptr %a_len_ptr, !tbaa !9010
  %b_len_ptr = getelementptr i8, ptr %b, i64 0
  %b_len = load i64, ptr %b_len_ptr, !tbaa !9010
  %a_neg = icmp slt i64 %a_len, 0
  %b_neg = icmp slt i64 %b_len, 0
  %sum = add i64 %a_len, %b_len
  %sum_wrap = icmp ult i64 %sum, %a_len
  %bad0 = or i1 %a_neg, %b_neg
  %bad1 = or i1 %bad0, %sum_wrap
  %too_big = icmp ugt i64 %sum, 9223372036854775799
  %bad = or i1 %bad1, %too_big
  %size = add i64 %sum, 8
  br i1 %bad, label %bb.trap, label %bb.alloc
bb.alloc:
  %raw = call ptr @x_str_alloc(i64 %size)
  store i64 %sum, ptr %raw, !tbaa !9010
  %a_flagp = getelementptr i8, ptr %a, i64 -8
  %a_flag = load i64, ptr %a_flagp, !tbaa !9013
  %b_flagp = getelementptr i8, ptr %b, i64 -8
  %b_flag = load i64, ptr %b_flagp, !tbaa !9013
  %r_flag = and i64 %a_flag, %b_flag
  call void @x_str_set_ascii(ptr %raw, i64 %r_flag)
  %a_data = call ptr @x_str_data(ptr %a)
  %b_data = call ptr @x_str_data(ptr %b)
  %out_data = call ptr @x_str_data(ptr %raw)
  %a_gt = icmp sgt i64 %a_len, 0
  br i1 %a_gt, label %bb.copy.a, label %bb.after.a
bb.copy.a:
  call void @llvm.memcpy.p0.p0.i64(ptr %out_data, ptr %a_data, i64 %a_len, i1 false)
  br label %bb.after.a
bb.after.a:
  %b_out = getelementptr i8, ptr %out_data, i64 %a_len
  %b_gt = icmp sgt i64 %b_len, 0
  br i1 %b_gt, label %bb.copy.b, label %bb.ret
bb.copy.b:
  call void @llvm.memcpy.p0.p0.i64(ptr %b_out, ptr %b_data, i64 %b_len, i1 false)
  br label %bb.ret
bb.ret:
  ret ptr %raw
bb.trap:
  call void @llvm.trap()
  unreachable
}
`
}

// String slice: @x_native_string_slice(obj, start, stop, stop_kind) -> ptr.
// stop_kind: 0 = omitted end (stop ignored), 1 = until (exclusive),
// 2 = through (inclusive).  Bounds are UTF-8 code point indices with the C
// runtime x_slice_get / x_utf8_len / x_utf8_offset semantics: start in
// [0, total], until stop in [start, total], through stop in [start, total-1].
// Out-of-range/negative bounds, invalid stop_kind, stop < start and allocation
// size overflow trap.  Result is a fresh immutable NativeString.
function stage1_emit_llvm_string_slice_helper_text() -> string {
    return `define internal ptr @x_native_string_slice(ptr %s, i64 %start, i64 %stop, i64 %kind) {
entry:
  %start_neg = icmp slt i64 %start, 0
  br i1 %start_neg, label %bb.trap, label %bb.count.init
bb.count.init:
  %len_ptr = getelementptr i8, ptr %s, i64 0
  %len = load i64, ptr %len_ptr, !tbaa !9010
  %data = call ptr @x_str_data(ptr %s)
  %total = call i64 @x_native_string_length(ptr %s)
  br label %bb.bounds
bb.bounds:
  %start_gt = icmp sgt i64 %start, %total
  br i1 %start_gt, label %bb.trap, label %bb.kind
bb.kind:
  %kind_none = icmp eq i64 %kind, 0
  br i1 %kind_none, label %bb.end.done, label %bb.kind.check
bb.kind.check:
  %stop_neg = icmp slt i64 %stop, 0
  %stop_gt = icmp sgt i64 %stop, %total
  %stop_bad = or i1 %stop_neg, %stop_gt
  br i1 %stop_bad, label %bb.trap, label %bb.kind.until
bb.kind.until:
  %kind_until = icmp eq i64 %kind, 1
  br i1 %kind_until, label %bb.until.check, label %bb.kind.through
bb.until.check:
  %until_bad = icmp slt i64 %stop, %start
  br i1 %until_bad, label %bb.trap, label %bb.until.ok
bb.until.ok:
  br label %bb.end.done
bb.kind.through:
  %kind_through = icmp eq i64 %kind, 2
  br i1 %kind_through, label %bb.through.check, label %bb.trap
bb.through.check:
  %through_ge = icmp sge i64 %stop, %total
  %through_lt = icmp slt i64 %stop, %start
  %through_bad = or i1 %through_ge, %through_lt
  br i1 %through_bad, label %bb.trap, label %bb.through.ok
bb.through.ok:
  %stop_plus1 = add i64 %stop, 1
  br label %bb.end.done
bb.end.done:
  %end = phi i64 [ %total, %bb.kind ], [ %stop, %bb.until.ok ], [ %stop_plus1, %bb.through.ok ]
  %full0 = icmp eq i64 %start, 0
  %full1 = icmp eq i64 %end, %total
  %isfull = and i1 %full0, %full1
  br i1 %isfull, label %bb.same, label %bb.offsets
bb.same:
  ret ptr %s
bb.offsets:
  %b0 = call i64 @x_native_string_offset(ptr %s, i64 %start)
  %b1 = call i64 @x_native_string_offset(ptr %s, i64 %end)
  %b0_gt = icmp sgt i64 %b0, %b1
  br i1 %b0_gt, label %bb.trap, label %bb.alloc
bb.alloc:
  %byte_len = sub i64 %b1, %b0
  %too_big = icmp ugt i64 %byte_len, 9223372036854775799
  %size = add i64 %byte_len, 8
  br i1 %too_big, label %bb.trap, label %bb.alloc.ok
bb.alloc.ok:
  %raw = call ptr @x_str_alloc(i64 %size)
  store i64 %byte_len, ptr %raw, !tbaa !9010
  %s_flagp = getelementptr i8, ptr %s, i64 -8
  %s_flag = load i64, ptr %s_flagp, !tbaa !9013
  %s_flag1 = and i64 %s_flag, 1
  call void @x_str_set_ascii(ptr %raw, i64 %s_flag1)
  %src_base = getelementptr i8, ptr %data, i64 %b0
  %out_data = call ptr @x_str_data(ptr %raw)
  %cgt = icmp sgt i64 %byte_len, 0
  br i1 %cgt, label %bb.copy, label %bb.ret
bb.copy:
  call void @llvm.memcpy.p0.p0.i64(ptr %out_data, ptr %src_base, i64 %byte_len, i1 false)
  br label %bb.ret
bb.ret:
  ret ptr %raw
bb.trap:
  call void @llvm.trap()
  unreachable
}
define internal ptr @x_native_string_slice_opt(ptr %s, i64 %start, i64 %stop, i64 %kind) {
entry:
  %k1 = icmp eq i64 %kind, 1
  %s0 = icmp eq i64 %start, 0
  %ok0 = and i1 %k1, %s0
  br i1 %ok0, label %chk, label %slow
chk:
  %fp = getelementptr i8, ptr %s, i64 -8
  %fl = load i64, ptr %fp, !tbaa !9013
  %asc = and i64 %fl, 1
  %ext = and i64 %fl, 2
  %okasc = icmp ne i64 %asc, 0
  %okext = icmp ne i64 %ext, 0
  %ok1 = and i1 %okasc, %okext
  br i1 %ok1, label %chk2, label %slow
chk2:
  %len = load i64, ptr %s, !tbaa !9010
  %isneg = icmp slt i64 %stop, 0
  %iseq = icmp eq i64 %stop, %len
  %islt = icmp slt i64 %stop, %len
  br i1 %iseq, label %full, label %partial
full:
  ret ptr %s
partial:
  %okpart = and i1 %islt, %isneg
  %badpart = or i1 %isneg, %islt
  br i1 %isneg, label %slow, label %chklt
chklt:
  br i1 %islt, label %take, label %slow
take:
  %pp = getelementptr i8, ptr %s, i64 8
  %d = load ptr, ptr %pp, !tbaa !9012
  %dnull = icmp eq ptr %d, null
  br i1 %dnull, label %slow, label %move
move:
  store ptr null, ptr %pp, !tbaa !9012
  %base2 = call ptr @x_gc_alloc(i64 24, i32 7)
  %sp2 = getelementptr i8, ptr %base2, i64 8
  store i64 %stop, ptr %sp2, !tbaa !9010
  %dp2 = getelementptr i8, ptr %sp2, i64 8
  store ptr %d, ptr %dp2, !tbaa !9012
  %fl2p = getelementptr i8, ptr %sp2, i64 -8
  store i64 3, ptr %fl2p, !tbaa !9013
  ret ptr %sp2
slow:
  %r = call ptr @x_native_string_slice(ptr %s, i64 %start, i64 %stop, i64 %kind)
  ret ptr %r
}
`
}

// Signed 64-bit decimal formatting: fresh NativeString holding the base-10
// representation of %v (INT64_MIN -> "-9223372036854775808"), matching the C
// runtime x_format_value integer branch.
function stage1_emit_llvm_i64_to_string_helper_text() -> string {
    return `define internal ptr @x_native_i64_to_string(i64 %v) {
entry:
  %neg = icmp slt i64 %v, 0
  %negv = sub i64 0, %v
  %mag = select i1 %neg, i64 %negv, i64 %v
  %buf = alloca i8, i64 20
  %end = getelementptr i8, ptr %buf, i64 20
  br label %bb.loop
bb.loop:
  %pos = phi ptr [ %end, %entry ], [ %pos.prev, %bb.loop ]
  %n = phi i64 [ %mag, %entry ], [ %q, %bb.loop ]
  %q = udiv i64 %n, 10
  %r = urem i64 %n, 10
  %d = trunc i64 %r to i8
  %c = add i8 %d, 48
  %pos.prev = getelementptr i8, ptr %pos, i64 -1
  store i8 %c, ptr %pos.prev
  %more = icmp ugt i64 %q, 0
  br i1 %more, label %bb.loop, label %bb.after
bb.after:
  br i1 %neg, label %bb.sign, label %bb.alloc
bb.sign:
  %pos.sign = getelementptr i8, ptr %pos.prev, i64 -1
  store i8 45, ptr %pos.sign
  br label %bb.alloc
bb.alloc:
  %start = phi ptr [ %pos.prev, %bb.after ], [ %pos.sign, %bb.sign ]
  %start_i = ptrtoint ptr %start to i64
  %end_i = ptrtoint ptr %end to i64
  %nlen = sub i64 %end_i, %start_i
  %size = add i64 %nlen, 8
  %raw = call ptr @x_str_alloc(i64 %size)
  store i64 %nlen, ptr %raw, !tbaa !9010
  call void @x_str_set_ascii(ptr %raw, i64 1)
  %out = call ptr @x_str_data(ptr %raw)
  br label %bb.copy
bb.copy:
  %i = phi i64 [ 0, %bb.alloc ], [ %i.next, %bb.copy.body ]
  %done = icmp sge i64 %i, %nlen
  br i1 %done, label %bb.ret, label %bb.copy.body
bb.copy.body:
  %sp = getelementptr i8, ptr %start, i64 %i
  %byte = load i8, ptr %sp
  %dp = getelementptr i8, ptr %out, i64 %i
  store i8 %byte, ptr %dp, !tbaa !9014
  %i.next = add i64 %i, 1
  br label %bb.copy
bb.ret:
  ret ptr %raw
}
`
}

// Character (Unicode scalar) to UTF-8 string: fresh NativeString holding the
// 1-4 byte encoding of %cp.  Out-of-range values, negative values and UTF-16
// surrogate code points (0xD800..0xDFFF) encode U+FFFD (65533), matching the
// C runtime x_utf8_encode / x_format_value character branch.
function stage1_emit_llvm_char_to_string_helper_text() -> string {
    return `define internal ptr @x_native_char_to_string(i64 %cp) {
entry:
  %neg = icmp slt i64 %cp, 0
  %too_big = icmp ugt i64 %cp, 1114111
  %sur_lo = icmp sge i64 %cp, 55296
  %sur_hi = icmp sle i64 %cp, 57343
  %is_sur = and i1 %sur_lo, %sur_hi
  %bad0 = or i1 %neg, %too_big
  %bad = or i1 %bad0, %is_sur
  %norm = select i1 %bad, i64 65533, i64 %cp
  %is1 = icmp slt i64 %norm, 128
  br i1 %is1, label %bb.len1, label %bb.ge2
bb.ge2:
  %is2 = icmp slt i64 %norm, 2048
  br i1 %is2, label %bb.len2, label %bb.ge3
bb.ge3:
  %is3 = icmp slt i64 %norm, 65536
  br i1 %is3, label %bb.len3, label %bb.len4
bb.len1:
  %raw1 = call ptr @x_str_alloc(i64 9)
  store i64 1, ptr %raw1, !tbaa !9010
  call void @x_str_set_ascii(ptr %raw1, i64 1)
  %o1 = call ptr @x_str_data(ptr %raw1)
  %c1 = trunc i64 %norm to i8
  store i8 %c1, ptr %o1, !tbaa !9014
  br label %bb.ret
bb.len2:
  %raw2 = call ptr @x_str_alloc(i64 10)
  store i64 2, ptr %raw2, !tbaa !9010
  call void @x_str_set_ascii(ptr %raw2, i64 0)
  %o2 = call ptr @x_str_data(ptr %raw2)
  %s2 = lshr i64 %norm, 6
  %s2o = or i64 %s2, 192
  %t2a = trunc i64 %s2o to i8
  store i8 %t2a, ptr %o2, !tbaa !9014
  %m2 = and i64 %norm, 63
  %m2o = or i64 %m2, 128
  %t2b = trunc i64 %m2o to i8
  %o2b = getelementptr i8, ptr %raw2, i64 9
  store i8 %t2b, ptr %o2b, !tbaa !9014
  br label %bb.ret
bb.len3:
  %raw3 = call ptr @x_str_alloc(i64 11)
  store i64 3, ptr %raw3, !tbaa !9010
  call void @x_str_set_ascii(ptr %raw3, i64 0)
  %o3 = call ptr @x_str_data(ptr %raw3)
  %s3 = lshr i64 %norm, 12
  %s3o = or i64 %s3, 224
  %t3a = trunc i64 %s3o to i8
  store i8 %t3a, ptr %o3, !tbaa !9014
  %m3a = lshr i64 %norm, 6
  %m3a1 = and i64 %m3a, 63
  %m3ao = or i64 %m3a1, 128
  %t3b = trunc i64 %m3ao to i8
  %o3b = getelementptr i8, ptr %raw3, i64 9
  store i8 %t3b, ptr %o3b, !tbaa !9014
  %m3b = and i64 %norm, 63
  %m3bo = or i64 %m3b, 128
  %t3c = trunc i64 %m3bo to i8
  %o3c = getelementptr i8, ptr %raw3, i64 10
  store i8 %t3c, ptr %o3c, !tbaa !9014
  br label %bb.ret
bb.len4:
  %raw4 = call ptr @x_str_alloc(i64 12)
  store i64 4, ptr %raw4, !tbaa !9010
  call void @x_str_set_ascii(ptr %raw4, i64 0)
  %o4 = call ptr @x_str_data(ptr %raw4)
  %s4 = lshr i64 %norm, 18
  %s4o = or i64 %s4, 240
  %t4a = trunc i64 %s4o to i8
  store i8 %t4a, ptr %o4, !tbaa !9014
  %m4a = lshr i64 %norm, 12
  %m4a1 = and i64 %m4a, 63
  %m4ao = or i64 %m4a1, 128
  %t4b = trunc i64 %m4ao to i8
  %o4b = getelementptr i8, ptr %raw4, i64 9
  store i8 %t4b, ptr %o4b, !tbaa !9014
  %m4b = lshr i64 %norm, 6
  %m4b1 = and i64 %m4b, 63
  %m4bo = or i64 %m4b1, 128
  %t4c = trunc i64 %m4bo to i8
  %o4c = getelementptr i8, ptr %raw4, i64 10
  store i8 %t4c, ptr %o4c, !tbaa !9014
  %m4c = and i64 %norm, 63
  %m4co = or i64 %m4c, 128
  %t4d = trunc i64 %m4co to i8
  %o4d = getelementptr i8, ptr %raw4, i64 11
  store i8 %t4d, ptr %o4d, !tbaa !9014
  br label %bb.ret
bb.ret:
  %result = phi ptr [ %raw1, %bb.len1 ], [ %raw2, %bb.len2 ], [ %raw3, %bb.len3 ], [ %raw4, %bb.len4 ]
  ret ptr %result
}
`
}

// ---------------------------------------------------------------- extended runtime helper IR

function stage1_emit_llvm_unhandled_throw_helper_text() -> string {
    return `@x_unhandled_prefix = private unnamed_addr constant [34 x i8] c"X runtime error: unhandled throw: "
@x_unhandled_value = private unnamed_addr constant [7 x i8] c"<value>"
@x_unhandled_nl = private unnamed_addr constant [1 x i8] c"\0A"

define internal void @x_unhandled_throw_main() {
entry:
  %out = call ptr @__acrt_iob_func(i32 1)
  %fl = call i32 @fflush(ptr %out)
  %err = call ptr @__acrt_iob_func(i32 2)
  %w0 = call i64 @fwrite(ptr @x_unhandled_prefix, i64 1, i64 34, ptr %err)
  %tag = load i64, ptr @x_thrown_tag
  %iss = icmp eq i64 %tag, 5
  br i1 %iss, label %bb.msg, label %bb.other
bb.msg:
  %tv = load i64, ptr @x_thrown_val
  %sp = inttoptr i64 %tv to ptr
  %len = load i64, ptr %sp
  %data = getelementptr i8, ptr %sp, i64 8
  %w1 = call i64 @fwrite(ptr %data, i64 1, i64 %len, ptr %err)
  br label %bb.done
bb.other:
  %w2 = call i64 @fwrite(ptr @x_unhandled_value, i64 1, i64 7, ptr %err)
  br label %bb.done
bb.done:
  %w3 = call i64 @fwrite(ptr @x_unhandled_nl, i64 1, i64 1, ptr %err)
  call void @exit(i32 1)
  unreachable
}
`
}

function stage1_emit_llvm_io_helpers_text() -> string {
    return `define internal void @x_native_write_string(ptr %s) {
entry:
  %len = load i64, ptr %s, !tbaa !9010
  %data = call ptr @x_str_data(ptr %s)
  %gt0 = icmp sgt i64 %len, 0
  br i1 %gt0, label %do.write, label %exit
do.write:
  %fp = call ptr @__acrt_iob_func(i32 1)
  %w = call i64 @fwrite(ptr %data, i64 1, i64 %len, ptr %fp)
  br label %exit
exit:
  ret void
}
define internal void @x_native_print_string(ptr %s) {
entry:
  call void @x_native_write_string(ptr %s)
  %fp = call ptr @__acrt_iob_func(i32 1)
  %w = call i64 @fwrite(ptr @x_nl, i64 1, i64 1, ptr %fp)
  ret void
}
`
}

function stage1_emit_llvm_map_helpers_text() -> string {
    return `define internal i64 @x_map_find(ptr %m, i64 %key) {
entry:
  %cp0 = getelementptr i8, ptr %m, i64 8
  %cap = load i64, ptr %cp0
  %kp0 = getelementptr i8, ptr %m, i64 16
  %karr = load ptr, ptr %kp0
  %mask = sub i64 %cap, 1
  %hmul = mul i64 %key, 6364136223846793005
  %h = and i64 %hmul, %mask
  br label %loop
loop:
  %idx = phi i64 [ %h, %entry ], [ %next, %probe ]
  %ep = getelementptr i64, ptr %karr, i64 %idx
  %k = load i64, ptr %ep
  %empty = icmp eq i64 %k, -9223372036854775808
  br i1 %empty, label %miss, label %check
check:
  %eq = icmp eq i64 %k, %key
  br i1 %eq, label %found, label %probe
probe:
  %idx1 = add i64 %idx, 1
  %next = and i64 %idx1, %mask
  br label %loop
found:
  ret i64 %idx
miss:
  ret i64 -1
}
define internal i64 @x_map_insert_slot(ptr %karr, i64 %cap, i64 %key) {
entry:
  %mask = sub i64 %cap, 1
  %hmul = mul i64 %key, 6364136223846793005
  %h = and i64 %hmul, %mask
  br label %loop
loop:
  %idx = phi i64 [ %h, %entry ], [ %next, %step ]
  %ep = getelementptr i64, ptr %karr, i64 %idx
  %k = load i64, ptr %ep
  %empty = icmp eq i64 %k, -9223372036854775808
  br i1 %empty, label %ret, label %step
step:
  %idx1 = add i64 %idx, 1
  %next = and i64 %idx1, %mask
  br label %loop
ret:
  ret i64 %idx
}
define internal ptr @x_map_new() {
entry:
  %m = call ptr @x_gc_alloc(i64 32, i32 4)
  %null = icmp eq ptr %m, null
  br i1 %null, label %bb.trap, label %ok
ok:
  %k = call ptr @calloc(i64 16, i64 8)
  %knull = icmp eq ptr %k, null
  br i1 %knull, label %bb.trap, label %ok2
ok2:
  %v = call ptr @calloc(i64 16, i64 8)
  %vnull = icmp eq ptr %v, null
  br i1 %vnull, label %bb.trap, label %fill
fill:
  %fi = phi i64 [ 0, %ok2 ], [ %fi1, %fill.body ]
  %fdone = icmp sge i64 %fi, 16
  br i1 %fdone, label %done, label %fill.body
fill.body:
  %fp = getelementptr i64, ptr %k, i64 %fi
  store i64 -9223372036854775808, ptr %fp
  %fi1 = add i64 %fi, 1
  br label %fill
done:
  store i64 0, ptr %m
  %cp = getelementptr i8, ptr %m, i64 8
  store i64 16, ptr %cp
  %kp = getelementptr i8, ptr %m, i64 16
  store ptr %k, ptr %kp
  %vp = getelementptr i8, ptr %m, i64 24
  store ptr %v, ptr %vp
  ret ptr %m
bb.trap:
  call void @llvm.trap()
  unreachable
}
define internal void @x_map_rehash(ptr %m, i64 %newcap) {
entry:
  %cp0 = getelementptr i8, ptr %m, i64 8
  %oldcap = load i64, ptr %cp0
  %kp0 = getelementptr i8, ptr %m, i64 16
  %oldk = load ptr, ptr %kp0
  %vp0 = getelementptr i8, ptr %m, i64 24
  %oldv = load ptr, ptr %vp0
  %nk = call ptr @calloc(i64 %newcap, i64 8)
  %nknull = icmp eq ptr %nk, null
  br i1 %nknull, label %bb.trap, label %nv
nv:
  %nv0 = call ptr @calloc(i64 %newcap, i64 8)
  %nvnull = icmp eq ptr %nv0, null
  br i1 %nvnull, label %bb.trap, label %fill
fill:
  %fi = phi i64 [ 0, %nv ], [ %fi1, %fill.body ]
  %fdone = icmp sge i64 %fi, %newcap
  br i1 %fdone, label %copy.init, label %fill.body
fill.body:
  %fp = getelementptr i64, ptr %nk, i64 %fi
  store i64 -9223372036854775808, ptr %fp
  %fi1 = add i64 %fi, 1
  br label %fill
copy.init:
  %idxp = alloca i64
  store i64 0, ptr %idxp
  br label %copy.loop
copy.loop:
  %ci = load i64, ptr %idxp
  %cdone = icmp sge i64 %ci, %oldcap
  br i1 %cdone, label %done, label %copy.body
copy.body:
  %okp = getelementptr i64, ptr %oldk, i64 %ci
  %k = load i64, ptr %okp
  %empty = icmp eq i64 %k, -9223372036854775808
  br i1 %empty, label %skip, label %insert
insert:
  %slot = call i64 @x_map_insert_slot(ptr %nk, i64 %newcap, i64 %k)
  %nkp = getelementptr i64, ptr %nk, i64 %slot
  store i64 %k, ptr %nkp
  %ovp = getelementptr i64, ptr %oldv, i64 %ci
  %val = load i64, ptr %ovp
  %nvp = getelementptr i64, ptr %nv0, i64 %slot
  store i64 %val, ptr %nvp
  br label %skip
skip:
  %ci1 = add i64 %ci, 1
  store i64 %ci1, ptr %idxp
  br label %copy.loop
done:
  store i64 %newcap, ptr %cp0
  store ptr %nk, ptr %kp0
  store ptr %nv0, ptr %vp0
  call void @free(ptr %oldk)
  call void @free(ptr %oldv)
  ret void
bb.trap:
  call void @llvm.trap()
  unreachable
}
define internal void @x_map_set(ptr %m, i64 %key, i64 %val) {
entry:
  %lenp = getelementptr i8, ptr %m, i64 0
  %len0 = load i64, ptr %lenp
  %cp0 = getelementptr i8, ptr %m, i64 8
  %cap0 = load i64, ptr %cp0
  %twice = mul i64 %len0, 2
  %grow = icmp sge i64 %twice, %cap0
  br i1 %grow, label %do.grow, label %after.grow
do.grow:
  %nc = mul i64 %cap0, 2
  call void @x_map_rehash(ptr %m, i64 %nc)
  br label %after.grow
after.grow:
  %slot = call i64 @x_map_find(ptr %m, i64 %key)
  %found = icmp sge i64 %slot, 0
  br i1 %found, label %set.val, label %set.new
set.val:
  %vp = getelementptr i8, ptr %m, i64 24
  %varr = load ptr, ptr %vp
  %ep = getelementptr i64, ptr %varr, i64 %slot
  store i64 %val, ptr %ep
  ret void
set.new:
  %cap = load i64, ptr %cp0
  %kp = getelementptr i8, ptr %m, i64 16
  %karr = load ptr, ptr %kp
  %slot2 = call i64 @x_map_insert_slot(ptr %karr, i64 %cap, i64 %key)
  %kp2 = getelementptr i64, ptr %karr, i64 %slot2
  store i64 %key, ptr %kp2
  %vp2 = getelementptr i8, ptr %m, i64 24
  %varr2 = load ptr, ptr %vp2
  %vp3 = getelementptr i64, ptr %varr2, i64 %slot2
  store i64 %val, ptr %vp3
  %len1 = add i64 %len0, 1
  store i64 %len1, ptr %lenp
  ret void
}
define internal i64 @x_map_get(ptr %m, i64 %key) {
entry:
  %slot = call i64 @x_map_find(ptr %m, i64 %key)
  %found = icmp sge i64 %slot, 0
  br i1 %found, label %hit, label %miss
hit:
  %vp = getelementptr i8, ptr %m, i64 24
  %varr = load ptr, ptr %vp
  %ep = getelementptr i64, ptr %varr, i64 %slot
  %v = load i64, ptr %ep
  ret i64 %v
miss:
  ret i64 0
}
define internal i64 @x_map_has(ptr %m, i64 %key) {
entry:
  %slot = call i64 @x_map_find(ptr %m, i64 %key)
  %found = icmp sge i64 %slot, 0
  %z = zext i1 %found to i64
  ret i64 %z
}
define internal ptr @x_map_keys(ptr %m) {
entry:
  %len = load i64, ptr %m
  %lst = call ptr @x_list_new(i64 %len)
  %cp = getelementptr i8, ptr %m, i64 8
  %cap = load i64, ptr %cp
  %kp = getelementptr i8, ptr %m, i64 16
  %karr = load ptr, ptr %kp
  %idxp = alloca i64
  store i64 0, ptr %idxp
  br label %loop
loop:
  %i = load i64, ptr %idxp
  %done = icmp sge i64 %i, %cap
  br i1 %done, label %ret, label %body
body:
  %ep = getelementptr i64, ptr %karr, i64 %i
  %k = load i64, ptr %ep
  %empty = icmp eq i64 %k, -9223372036854775808
  br i1 %empty, label %skip, label %push
push:
  call void @x_list_push(ptr %lst, i64 %k)
  br label %skip
skip:
  %i1 = add i64 %i, 1
  store i64 %i1, ptr %idxp
  br label %loop
ret:
  ret ptr %lst
}
define internal ptr @x_map_values(ptr %m) {
entry:
  %len = load i64, ptr %m
  %lst = call ptr @x_list_new(i64 %len)
  %cp = getelementptr i8, ptr %m, i64 8
  %cap = load i64, ptr %cp
  %kp = getelementptr i8, ptr %m, i64 16
  %karr = load ptr, ptr %kp
  %vp = getelementptr i8, ptr %m, i64 24
  %varr = load ptr, ptr %vp
  %idxp = alloca i64
  store i64 0, ptr %idxp
  br label %loop
loop:
  %i = load i64, ptr %idxp
  %done = icmp sge i64 %i, %cap
  br i1 %done, label %ret, label %body
body:
  %ep = getelementptr i64, ptr %karr, i64 %i
  %k = load i64, ptr %ep
  %empty = icmp eq i64 %k, -9223372036854775808
  br i1 %empty, label %skip, label %push
push:
  %vpl = getelementptr i64, ptr %varr, i64 %i
  %v = load i64, ptr %vpl
  call void @x_list_push(ptr %lst, i64 %v)
  br label %skip
skip:
  %i1 = add i64 %i, 1
  store i64 %i1, ptr %idxp
  br label %loop
ret:
  ret ptr %lst
}
`
}

function stage1_emit_llvm_iter_helpers_text() -> string {
    return `define internal ptr @x_iter_new(ptr %src, i64 %kind) {
entry:
  %it = call ptr @x_gc_alloc(i64 40, i32 6)
  %null = icmp eq ptr %it, null
  br i1 %null, label %bb.trap, label %ok
ok:
  store i64 %kind, ptr %it
  %ip = getelementptr i8, ptr %it, i64 8
  store i64 0, ptr %ip
  %sp = getelementptr i8, ptr %it, i64 16
  store ptr %src, ptr %sp
  %kp = getelementptr i8, ptr %it, i64 24
  store i64 0, ptr %kp
  %vp = getelementptr i8, ptr %it, i64 32
  store i64 0, ptr %vp
  ret ptr %it
bb.trap:
  call void @llvm.trap()
  unreachable
}
define internal i64 @x_iter_next(ptr %it) {
entry:
  %loopidx = alloca i64
  %kindp = getelementptr i8, ptr %it, i64 0
  %kind = load i64, ptr %kindp
  %islist = icmp eq i64 %kind, 0
  br i1 %islist, label %list.entry, label %notlist
list.entry:
  %lsp = getelementptr i8, ptr %it, i64 16
  %lsrc = load ptr, ptr %lsp
  %llen = load i64, ptr %lsrc
  %lip = getelementptr i8, ptr %it, i64 8
  %lidx = load i64, ptr %lip
  %ldone = icmp sge i64 %lidx, %llen
  br i1 %ldone, label %ret0, label %list.body
list.body:
  %ldpp = getelementptr i8, ptr %lsrc, i64 16
  %ldp = load ptr, ptr %ldpp
  %lep = getelementptr i64, ptr %ldp, i64 %lidx
  %lv = load i64, ptr %lep
  %lkp = getelementptr i8, ptr %it, i64 24
  store i64 %lidx, ptr %lkp
  %lvp = getelementptr i8, ptr %it, i64 32
  store i64 %lv, ptr %lvp
  %lidx1 = add i64 %lidx, 1
  store i64 %lidx1, ptr %lip
  ret i64 1
notlist:
  %ismap = icmp eq i64 %kind, 1
  br i1 %ismap, label %map.entry, label %string.entry
map.entry:
  %msp = getelementptr i8, ptr %it, i64 16
  %msrc = load ptr, ptr %msp
  %mcp0 = getelementptr i8, ptr %msrc, i64 8
  %mcap = load i64, ptr %mcp0
  %mip = getelementptr i8, ptr %it, i64 8
  %midx0 = load i64, ptr %mip
  store i64 %midx0, ptr %loopidx
  br label %map.loop
map.loop:
  %midx = load i64, ptr %loopidx
  %mdone = icmp sge i64 %midx, %mcap
  br i1 %mdone, label %ret0, label %map.body
map.body:
  %mkpp = getelementptr i8, ptr %msrc, i64 16
  %mkarr = load ptr, ptr %mkpp
  %mep = getelementptr i64, ptr %mkarr, i64 %midx
  %mk = load i64, ptr %mep
  %mempty = icmp eq i64 %mk, -9223372036854775808
  br i1 %mempty, label %map.next, label %map.found
map.next:
  %midx1 = add i64 %midx, 1
  store i64 %midx1, ptr %loopidx
  br label %map.loop
map.found:
  %mvpp = getelementptr i8, ptr %msrc, i64 24
  %mvarr = load ptr, ptr %mvpp
  %mep2 = getelementptr i64, ptr %mvarr, i64 %midx
  %mv = load i64, ptr %mep2
  %mkp = getelementptr i8, ptr %it, i64 24
  store i64 %midx, ptr %mkp
  %mvp = getelementptr i8, ptr %it, i64 32
  store i64 %mv, ptr %mvp
  %midx2 = add i64 %midx, 1
  store i64 %midx2, ptr %mip
  ret i64 1
string.entry:
  %ssp = getelementptr i8, ptr %it, i64 16
  %ssrc = load ptr, ptr %ssp
  %slen = call i64 @x_native_string_length(ptr %ssrc)
  %sip = getelementptr i8, ptr %it, i64 8
  %sidx = load i64, ptr %sip
  %sdone = icmp sge i64 %sidx, %slen
  br i1 %sdone, label %ret0, label %string.body
string.body:
  %sv = call i64 @x_native_string_get(ptr %ssrc, i64 %sidx)
  %skp = getelementptr i8, ptr %it, i64 24
  store i64 %sidx, ptr %skp
  %svp = getelementptr i8, ptr %it, i64 32
  store i64 %sv, ptr %svp
  %sidx1 = add i64 %sidx, 1
  store i64 %sidx1, ptr %sip
  ret i64 1
ret0:
  ret i64 0
}
define internal i64 @x_iter_key(ptr %it) {
entry:
  %kp = getelementptr i8, ptr %it, i64 24
  %k = load i64, ptr %kp
  ret i64 %k
}
define internal i64 @x_iter_value(ptr %it) {
entry:
  %vp = getelementptr i8, ptr %it, i64 32
  %v = load i64, ptr %vp
  ret i64 %v
}
`
}

function stage1_emit_llvm_list_contains_helper_text() -> string {
    return `define internal i64 @x_list_contains(ptr %l, i64 %v) {
entry:
  %len = load i64, ptr %l
  %dp = getelementptr i8, ptr %l, i64 16
  %data = load ptr, ptr %dp
  %idxp = alloca i64
  store i64 0, ptr %idxp
  br label %loop
loop:
  %i = load i64, ptr %idxp
  %done = icmp sge i64 %i, %len
  br i1 %done, label %miss, label %body
body:
  %ep = getelementptr i64, ptr %data, i64 %i
  %x = load i64, ptr %ep
  %eq = icmp eq i64 %x, %v
  br i1 %eq, label %hit, label %next
next:
  %i1 = add i64 %i, 1
  store i64 %i1, ptr %idxp
  br label %loop
hit:
  ret i64 1
miss:
  ret i64 0
}
`
}

function stage1_emit_llvm_read_stdin_helper_text() -> string {
    return `define internal ptr @x_read_stdin_all() {
entry:
  %mode = call i32 @_setmode(i32 0, i32 32768)
  %fp = call ptr @__acrt_iob_func(i32 0)
  %basep = alloca ptr
  %lenp = alloca i64
  %capp = alloca i64
  %b0 = call ptr @calloc(i64 1, i64 1048592)
  %bnull = icmp eq ptr %b0, null
  br i1 %bnull, label %bb.trap, label %init
init:
  store ptr %b0, ptr %basep
  store i64 0, ptr %lenp
  store i64 1048576, ptr %capp
  br label %loop
loop:
  %len = load i64, ptr %lenp
  %cap = load i64, ptr %capp
  %need = add i64 %len, 1048576
  %too = icmp sgt i64 %need, %cap
  br i1 %too, label %grow, label %read
grow:
  %cap2 = mul i64 %cap, 2
  %base = load ptr, ptr %basep
  %total2 = add i64 %cap2, 16
  %nb = call ptr @realloc(ptr %base, i64 %total2)
  %nbnull = icmp eq ptr %nb, null
  br i1 %nbnull, label %bb.trap, label %grow.ok
grow.ok:
  store ptr %nb, ptr %basep
  store i64 %cap2, ptr %capp
  br label %loop
read:
  %base2 = load ptr, ptr %basep
  %data = getelementptr i8, ptr %base2, i64 16
  %dst = getelementptr i8, ptr %data, i64 %len
  %n = call i64 @fread(ptr %dst, i64 1, i64 1048576, ptr %fp)
  %zero = icmp eq i64 %n, 0
  br i1 %zero, label %done, label %more
more:
  %nl = add i64 %len, %n
  store i64 %nl, ptr %lenp
  br label %loop
done:
  %final_len = load i64, ptr %lenp
  %base3 = load ptr, ptr %basep
  %hdr = getelementptr i8, ptr %base3, i64 8
  store i64 %final_len, ptr %hdr
  %d3 = getelementptr i8, ptr %base3, i64 16
  br label %scan
scan:
  %i = phi i64 [ 0, %done ], [ %i1, %scan.body ]
  %all = phi i1 [ true, %done ], [ %allnext, %scan.body ]
  %scan_done = icmp sge i64 %i, %final_len
  br i1 %scan_done, label %finish, label %scan.body
scan.body:
  %ep = getelementptr i8, ptr %d3, i64 %i
  %ch = load i8, ptr %ep
  %ok = icmp ult i8 %ch, 128
  %allnext = and i1 %all, %ok
  %i1 = add i64 %i, 1
  br label %scan
finish:
  %flag = zext i1 %all to i64
  store i64 %flag, ptr %base3
  %ret = getelementptr i8, ptr %base3, i64 8
  ret ptr %ret
bb.trap:
  call void @llvm.trap()
  unreachable
}
`
}

function stage1_emit_llvm_list_helpers_text() -> string {
    return `define internal ptr @x_list_new(i64 %cap) {
entry:
  %lt4 = icmp slt i64 %cap, 4
  %cap0 = select i1 %lt4, i64 4, i64 %cap
  %l = call ptr @x_gc_alloc(i64 24, i32 3)
  %null = icmp eq ptr %l, null
  br i1 %null, label %bb.trap, label %ok
ok:
  %d = call ptr @calloc(i64 %cap0, i64 8)
  %dnull = icmp eq ptr %d, null
  br i1 %dnull, label %bb.trap, label %ok2
ok2:
  %lnb = mul i64 %cap0, 8
  %ls0 = load i64, ptr @x_gc_since
  %ls1 = add i64 %ls0, %lnb
  store i64 %ls1, ptr @x_gc_since
  store i64 0, ptr %l, !tbaa !9010
  %cp = getelementptr i8, ptr %l, i64 8
  store i64 %cap0, ptr %cp, !tbaa !9011
  %dp = getelementptr i8, ptr %l, i64 16
  store ptr %d, ptr %dp, !tbaa !9012
  ret ptr %l
bb.trap:
  call void @llvm.trap()
  unreachable
}
define internal void @x_list_push(ptr nonnull dereferenceable(24) %l, i64 %v) {
entry:
  %lp = getelementptr i8, ptr %l, i64 0
  %len = load i64, ptr %lp, !tbaa !9010
  %cp = getelementptr i8, ptr %l, i64 8
  %cap = load i64, ptr %cp, !tbaa !9011
  %full = icmp sge i64 %len, %cap
  br i1 %full, label %grow, label %store
grow:
  %c2 = mul i64 %cap, 2
  %sm = icmp slt i64 %c2, 4
  %nc = select i1 %sm, i64 4, i64 %c2
  %bytes = mul i64 %nc, 8
  %dp0 = getelementptr i8, ptr %l, i64 16
  %d0 = load ptr, ptr %dp0, !tbaa !9012
  %nd = call ptr @realloc(ptr %d0, i64 %bytes)
  %ndnull = icmp eq ptr %nd, null
  br i1 %ndnull, label %bb.trap, label %grow.ok
grow.ok:
  %gold = mul i64 %cap, 8
  %gnew = mul i64 %nc, 8
  %gdelta = sub i64 %gnew, %gold
  %gs0 = load i64, ptr @x_gc_since
  %gs1 = add i64 %gs0, %gdelta
  store i64 %gs1, ptr @x_gc_since
  store ptr %nd, ptr %dp0, !tbaa !9012
  store i64 %nc, ptr %cp, !tbaa !9011
  br label %store
store:
  %dp = getelementptr i8, ptr %l, i64 16
  %d = load ptr, ptr %dp, !tbaa !9012
  %ep = getelementptr i64, ptr %d, i64 %len
  store i64 %v, ptr %ep, !tbaa !9014
  %len2 = add i64 %len, 1
  store i64 %len2, ptr %lp, !tbaa !9010
  ret void
bb.trap:
  call void @llvm.trap()
  unreachable
}
define internal void @x_list_reserve_extra(ptr nonnull dereferenceable(24) %l, i64 %extra) {
entry:
  %lp = getelementptr i8, ptr %l, i64 0
  %cp = getelementptr i8, ptr %l, i64 8
  %len = load i64, ptr %lp, !tbaa !9010
  %need = add i64 %len, %extra
  %cap0 = load i64, ptr %cp, !tbaa !9011
  %enough = icmp sge i64 %cap0, %need
  br i1 %enough, label %ret, label %loop.pre
loop.pre:
  br label %loop
loop:
  %cap = phi i64 [ %cap0, %loop.pre ], [ %cn, %step ]
  %capok = icmp sge i64 %cap, %need
  br i1 %capok, label %grow, label %step
step:
  %c2 = mul i64 %cap, 2
  %sm = icmp slt i64 %c2, 4
  %cn = select i1 %sm, i64 4, i64 %c2
  br label %loop
grow:
  %bytes = mul i64 %cap, 8
  %dp0 = getelementptr i8, ptr %l, i64 16
  %d0 = load ptr, ptr %dp0, !tbaa !9012
  %nd = call ptr @realloc(ptr %d0, i64 %bytes)
  %ndnull = icmp eq ptr %nd, null
  br i1 %ndnull, label %trap, label %ok
ok:
  %oldbytes = mul i64 %cap0, 8
  %newbytes = mul i64 %cap, 8
  %delta = sub i64 %newbytes, %oldbytes
  %s0 = load i64, ptr @x_gc_since
  %s1 = add i64 %s0, %delta
  store i64 %s1, ptr @x_gc_since
  store ptr %nd, ptr %dp0, !tbaa !9012
  store i64 %cap, ptr %cp, !tbaa !9011
  br label %ret
ret:
  ret void
trap:
  call void @llvm.trap()
  unreachable
}
define internal i64 @x_list_get(ptr nonnull dereferenceable(24) %l, i64 %i) {
entry:
  %len = load i64, ptr %l, !tbaa !9010
  %neg = icmp slt i64 %i, 0
  %ge = icmp sge i64 %i, %len
  %bad = or i1 %neg, %ge
  br i1 %bad, label %bb.trap, label %ok
ok:
  %dp = getelementptr i8, ptr %l, i64 16
  %d = load ptr, ptr %dp, !tbaa !9012
  %ep = getelementptr i64, ptr %d, i64 %i
  %v = load i64, ptr %ep, !tbaa !9014
  ret i64 %v
bb.trap:
  call void @llvm.trap()
  unreachable
}
define internal void @x_list_set(ptr nonnull dereferenceable(24) %l, i64 %i, i64 %v) {
entry:
  %len = load i64, ptr %l, !tbaa !9010
  %neg = icmp slt i64 %i, 0
  %ge = icmp sge i64 %i, %len
  %bad = or i1 %neg, %ge
  br i1 %bad, label %bb.trap, label %ok
ok:
  %dp = getelementptr i8, ptr %l, i64 16
  %d = load ptr, ptr %dp, !tbaa !9012
  %ep = getelementptr i64, ptr %d, i64 %i
  store i64 %v, ptr %ep, !tbaa !9014
  ret void
bb.trap:
  call void @llvm.trap()
  unreachable
}
define internal ptr @x_list_slice(ptr %l, i64 %start, i64 %stop, i64 %kind) {
entry:
  %len = load i64, ptr %l
  %sneg = icmp slt i64 %start, 0
  br i1 %sneg, label %bb.trap, label %clipstart
clipstart:
  %sgt = icmp sgt i64 %start, %len
  %s = select i1 %sgt, i64 %len, i64 %start
  %isnone = icmp eq i64 %kind, 0
  br i1 %isnone, label %common, label %withstop
withstop:
  %isthru = icmp eq i64 %kind, 2
  %sp1 = add i64 %stop, 1
  %stopraw = select i1 %isthru, i64 %sp1, i64 %stop
  %stoplt = icmp slt i64 %stopraw, 0
  %stopc = select i1 %stoplt, i64 0, i64 %stopraw
  %stopgt = icmp sgt i64 %stopc, %len
  %e = select i1 %stopgt, i64 %len, i64 %stopc
  br label %common
common:
  %end = phi i64 [ %len, %clipstart ], [ %e, %withstop ]
  %lt = icmp slt i64 %end, %s
  br i1 %lt, label %bb.trap, label %alloc
alloc:
  %count = sub i64 %end, %s
  %out = call ptr @x_list_new(i64 %count)
  br label %loop
loop:
  %i = phi i64 [ 0, %alloc ], [ %inext, %loop.body ]
  %done = icmp sge i64 %i, %count
  br i1 %done, label %exit, label %loop.body
loop.body:
  %idx = add i64 %s, %i
  %v = call i64 @x_list_get(ptr %l, i64 %idx)
  call void @x_list_push(ptr %out, i64 %v)
  %inext = add i64 %i, 1
  br label %loop
exit:
  ret ptr %out
bb.trap:
  call void @llvm.trap()
  unreachable
}
`
}

function stage1_emit_llvm_builder_write_helper_text() -> string {
    return `define internal void @x_builder_write(ptr %b) {
entry:
  %len = load i64, ptr %b
  %dp = getelementptr i8, ptr %b, i64 16
  %data = load ptr, ptr %dp
  %fp = call ptr @__acrt_iob_func(i32 1)
  %w = call i64 @fwrite(ptr %data, i64 1, i64 %len, ptr %fp)
  ret void
}
`
}

function stage1_emit_llvm_builder_helpers_text() -> string {
    return `define internal ptr @x_builder_new() {
entry:
  %b = call ptr @x_gc_alloc(i64 24, i32 5)
  %null = icmp eq ptr %b, null
  br i1 %null, label %bb.trap, label %ok
ok:
  %d = call ptr @calloc(i64 1, i64 32)
  %dnull = icmp eq ptr %d, null
  br i1 %dnull, label %bb.trap, label %ok2
ok2:
  %bns0 = load i64, ptr @x_gc_since
  %bns1 = add i64 %bns0, 32
  store i64 %bns1, ptr @x_gc_since
  store i64 0, ptr %b, !tbaa !9010
  %cp = getelementptr i8, ptr %b, i64 8
  store i64 32, ptr %cp, !tbaa !9011
  %dp = getelementptr i8, ptr %b, i64 16
  store ptr %d, ptr %dp, !tbaa !9012
  ret ptr %b
bb.trap:
  call void @llvm.trap()
  unreachable
}
define internal void @x_builder_reserve(ptr nonnull dereferenceable(24) %b, i64 %extra) {
entry:
  %len = load i64, ptr %b, !tbaa !9010
  %need = add i64 %len, %extra
  %need1 = add i64 %need, 1
  %cp = getelementptr i8, ptr %b, i64 8
  %cap0 = load i64, ptr %cp, !tbaa !9011
  br label %loop
loop:
  %cap = phi i64 [ %cap0, %entry ], [ %capnext, %step ]
  %enough = icmp sge i64 %cap, %need1
  br i1 %enough, label %done, label %step
step:
  %c2 = mul i64 %cap, 2
  %sm = icmp slt i64 %c2, 16
  %capnext = select i1 %sm, i64 16, i64 %c2
  br label %loop
done:
  %changed = icmp sgt i64 %cap, %cap0
  br i1 %changed, label %do.realloc, label %exit
do.realloc:
  %dp = getelementptr i8, ptr %b, i64 16
  %d = load ptr, ptr %dp, !tbaa !9012
  %nd = call ptr @realloc(ptr %d, i64 %cap)
  %ndnull = icmp eq ptr %nd, null
  br i1 %ndnull, label %bb.trap, label %ok
ok:
  %bdelta = sub i64 %cap, %cap0
  %bs0 = load i64, ptr @x_gc_since
  %bs1 = add i64 %bs0, %bdelta
  store i64 %bs1, ptr @x_gc_since
  store ptr %nd, ptr %dp, !tbaa !9012
  store i64 %cap, ptr %cp, !tbaa !9011
  br label %exit
exit:
  ret void
bb.trap:
  call void @llvm.trap()
  unreachable
}
define internal void @x_builder_append_byte(ptr nonnull dereferenceable(24) %b, i64 %byte) {
entry:
  call void @x_builder_reserve(ptr %b, i64 1)
  %len = load i64, ptr %b, !tbaa !9010
  %dp = getelementptr i8, ptr %b, i64 16
  %d = load ptr, ptr %dp, !tbaa !9012
  %p = getelementptr i8, ptr %d, i64 %len
  %v = trunc i64 %byte to i8
  store i8 %v, ptr %p, !tbaa !9014
  %len1 = add i64 %len, 1
  store i64 %len1, ptr %b, !tbaa !9010
  %p2 = getelementptr i8, ptr %d, i64 %len1
  store i8 0, ptr %p2, !tbaa !9014
  ret void
}
define internal void @x_builder_append_string(ptr nonnull dereferenceable(24) %b, ptr %s) {
entry:
  %slen = load i64, ptr %s, !tbaa !9010
  %sdata = call ptr @x_str_data(ptr %s)
  call void @x_builder_reserve(ptr %b, i64 %slen)
  %blen = load i64, ptr %b, !tbaa !9010
  %bdp = getelementptr i8, ptr %b, i64 16
  %bd = load ptr, ptr %bdp, !tbaa !9012
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %inext, %body ]
  %done = icmp sge i64 %i, %slen
  br i1 %done, label %exit, label %body
body:
  %sp = getelementptr i8, ptr %sdata, i64 %i
  %ch = load i8, ptr %sp, !tbaa !9014
  %off = add i64 %blen, %i
  %dp = getelementptr i8, ptr %bd, i64 %off
  store i8 %ch, ptr %dp, !tbaa !9014
  %inext = add i64 %i, 1
  br label %loop
exit:
  %newlen = add i64 %blen, %slen
  store i64 %newlen, ptr %b, !tbaa !9010
  %np = getelementptr i8, ptr %bd, i64 %newlen
  store i8 0, ptr %np
  ret void
}
define internal void @x_builder_append_i64(ptr nonnull dereferenceable(24) %b, i64 %v) {
entry:
  %sp = call ptr @x_native_i64_to_string(i64 %v)
  call void @x_builder_append_string(ptr %b, ptr %sp)
  ret void
}
define internal void @x_builder_append_char(ptr nonnull dereferenceable(24) %b, i64 %cp) {
entry:
  %neg = icmp slt i64 %cp, 0
  %big = icmp ugt i64 %cp, 1114111
  %slo = icmp sge i64 %cp, 55296
  %shi = icmp sle i64 %cp, 57343
  %sur = and i1 %slo, %shi
  %bad0 = or i1 %neg, %big
  %bad = or i1 %bad0, %sur
  %norm = select i1 %bad, i64 65533, i64 %cp
  %is1 = icmp slt i64 %norm, 128
  br i1 %is1, label %len1, label %ge2
ge2:
  %is2 = icmp slt i64 %norm, 2048
  br i1 %is2, label %len2, label %ge3
ge3:
  %is3 = icmp slt i64 %norm, 65536
  br i1 %is3, label %len3, label %len4
len1:
  call void @x_builder_append_byte(ptr %b, i64 %norm)
  br label %done
len2:
  %a2 = lshr i64 %norm, 6
  %a2o = or i64 %a2, 192
  call void @x_builder_append_byte(ptr %b, i64 %a2o)
  %b2 = and i64 %norm, 63
  %b2o = or i64 %b2, 128
  call void @x_builder_append_byte(ptr %b, i64 %b2o)
  br label %done
len3:
  %a3 = lshr i64 %norm, 12
  %a3o = or i64 %a3, 224
  call void @x_builder_append_byte(ptr %b, i64 %a3o)
  %b3 = lshr i64 %norm, 6
  %b3a = and i64 %b3, 63
  %b3o = or i64 %b3a, 128
  call void @x_builder_append_byte(ptr %b, i64 %b3o)
  %c3 = and i64 %norm, 63
  %c3o = or i64 %c3, 128
  call void @x_builder_append_byte(ptr %b, i64 %c3o)
  br label %done
len4:
  %a4 = lshr i64 %norm, 18
  %a4o = or i64 %a4, 240
  call void @x_builder_append_byte(ptr %b, i64 %a4o)
  %b4 = lshr i64 %norm, 12
  %b4a = and i64 %b4, 63
  %b4o = or i64 %b4a, 128
  call void @x_builder_append_byte(ptr %b, i64 %b4o)
  %c4 = lshr i64 %norm, 6
  %c4a = and i64 %c4, 63
  %c4o = or i64 %c4a, 128
  call void @x_builder_append_byte(ptr %b, i64 %c4o)
  %d4 = and i64 %norm, 63
  %d4o = or i64 %d4, 128
  call void @x_builder_append_byte(ptr %b, i64 %d4o)
  br label %done
done:
  ret void
}
define internal void @x_builder_clear(ptr nonnull dereferenceable(24) %b) {
entry:
  store i64 0, ptr %b, !tbaa !9010
  %dp = getelementptr i8, ptr %b, i64 16
  %d = load ptr, ptr %dp, !tbaa !9012
  store i8 0, ptr %d, !tbaa !9014
  ret void
}
define internal ptr @x_builder_to_string(ptr nonnull dereferenceable(24) %b) {
entry:
  %len = load i64, ptr %b, !tbaa !9010
  %dp = getelementptr i8, ptr %b, i64 16
  %d = load ptr, ptr %dp, !tbaa !9012
  %size = add i64 %len, 8
  %raw = call ptr @x_str_alloc(i64 %size)
  store i64 %len, ptr %raw, !tbaa !9010
  %out = call ptr @x_str_data(ptr %raw)
  %gt = icmp sgt i64 %len, 0
  br i1 %gt, label %copy, label %wpre
copy:
  call void @llvm.memcpy.p0.p0.i64(ptr %out, ptr %d, i64 %len, i1 false)
  br label %wpre
wpre:
  %len8 = sub i64 %len, 8
  %has8 = icmp sge i64 %len, 8
  br i1 %has8, label %wstart, label %binit0
wstart:
  br label %wloop
wloop:
  %wi = phi i64 [ 0, %wstart ], [ %wi1, %wnext ]
  %wlim = icmp sle i64 %wi, %len8
  br i1 %wlim, label %wbody, label %wtail
wbody:
  %wp = getelementptr i8, ptr %out, i64 %wi
  %word = load i64, ptr %wp, align 1, !tbaa !9014
  %hn = and i64 %word, -9187201950435737472
  %nonz = icmp ne i64 %hn, 0
  br i1 %nonz, label %set_zero, label %wnext
wnext:
  %wi1 = add i64 %wi, 8
  br label %wloop
wtail:
  br label %binit
binit0:
  br label %binit
binit:
  %bi0 = phi i64 [ %wi, %wtail ], [ 0, %binit0 ]
  br label %bloop
bloop:
  %bi = phi i64 [ %bi0, %binit ], [ %bi1, %bnext ]
  %bdone = icmp sge i64 %bi, %len
  br i1 %bdone, label %all_ascii, label %bbody
bbody:
  %bp = getelementptr i8, ptr %out, i64 %bi
  %ch = load i8, ptr %bp, !tbaa !9014
  %lt = icmp ult i8 %ch, 128
  br i1 %lt, label %bnext, label %set_zero
bnext:
  %bi1 = add i64 %bi, 1
  br label %bloop
all_ascii:
  call void @x_str_set_ascii(ptr %raw, i64 1)
  ret ptr %raw
set_zero:
  call void @x_str_set_ascii(ptr %raw, i64 0)
  ret ptr %raw
}
define internal ptr @x_legacy_bytes_new(i64 %cap) {
entry:
  %b = call ptr @x_builder_new()
  %neg = icmp slt i64 %cap, 0
  br i1 %neg, label %bad, label %ok
bad:
  call void @llvm.trap()
  unreachable
ok:
  call void @x_builder_reserve(ptr %b, i64 %cap)
  ret ptr %b
}
define internal ptr @x_legacy_bytes_from_string(ptr %s) {
entry:
  %len = load i64, ptr %s, !tbaa !9010
  %src = call ptr @x_str_data(ptr %s)
  %b = call ptr @x_builder_new()
  call void @x_builder_reserve(ptr %b, i64 %len)
  %bdp = getelementptr i8, ptr %b, i64 16
  %bd = load ptr, ptr %bdp, !tbaa !9012
  %gt = icmp sgt i64 %len, 0
  br i1 %gt, label %copy, label %done
copy:
  call void @llvm.memcpy.p0.p0.i64(ptr %bd, ptr %src, i64 %len, i1 false)
  br label %done
done:
  store i64 %len, ptr %b, !tbaa !9010
  %np = getelementptr i8, ptr %bd, i64 %len
  store i8 0, ptr %np, !tbaa !9014
  ret ptr %b
}
define internal ptr @x_legacy_bytes_adopt(ptr %s) {
entry:
  %fp = getelementptr i8, ptr %s, i64 -8
  %fl = load i64, ptr %fp, !tbaa !9013
  %eb = and i64 %fl, 2
  %ext = icmp ne i64 %eb, 0
  br i1 %ext, label %yes, label %no
yes:
  %pp = getelementptr i8, ptr %s, i64 8
  %d = load ptr, ptr %pp, !tbaa !9012
  %dnull = icmp eq ptr %d, null
  br i1 %dnull, label %no, label %take
take:
  %len = load i64, ptr %s, !tbaa !9010
  store ptr null, ptr %pp, !tbaa !9012
  %b = call ptr @x_gc_alloc(i64 24, i32 5)
  store i64 %len, ptr %b, !tbaa !9010
  %cap = add i64 %len, 1
  %cp = getelementptr i8, ptr %b, i64 8
  store i64 %cap, ptr %cp, !tbaa !9011
  %dp = getelementptr i8, ptr %b, i64 16
  store ptr %d, ptr %dp, !tbaa !9012
  %np = getelementptr i8, ptr %d, i64 %len
  store i8 0, ptr %np, !tbaa !9014
  ret ptr %b
no:
  ret ptr null
}
define internal ptr @x_legacy_bytes_from_string_opt(ptr %s) {
entry:
  %a = call ptr @x_legacy_bytes_adopt(ptr %s)
  %ok = icmp ne ptr %a, null
  br i1 %ok, label %hit, label %miss
hit:
  ret ptr %a
miss:
  %b = call ptr @x_legacy_bytes_from_string(ptr %s)
  ret ptr %b
}
define internal ptr @x_legacy_bytes_copy(ptr %src) {
entry:
  %len = load i64, ptr %src, !tbaa !9010
  %sdp = getelementptr i8, ptr %src, i64 16
  %sd = load ptr, ptr %sdp, !tbaa !9012
  %b = call ptr @x_builder_new()
  call void @x_builder_reserve(ptr %b, i64 %len)
  %bdp = getelementptr i8, ptr %b, i64 16
  %bd = load ptr, ptr %bdp, !tbaa !9012
  %gt = icmp sgt i64 %len, 0
  br i1 %gt, label %copy, label %done
copy:
  call void @llvm.memcpy.p0.p0.i64(ptr %bd, ptr %sd, i64 %len, i1 false)
  br label %done
done:
  store i64 %len, ptr %b, !tbaa !9010
  %np = getelementptr i8, ptr %bd, i64 %len
  store i8 0, ptr %np, !tbaa !9014
  ret ptr %b
}
define internal ptr @x_legacy_bytes_slice(ptr %src, i64 %start, i64 %end) {
entry:
  %len = load i64, ptr %src, !tbaa !9010
  %sneg = icmp slt i64 %start, 0
  %lt = icmp slt i64 %end, %start
  %gt = icmp ugt i64 %end, %len
  %b1 = or i1 %sneg, %lt
  %bad = or i1 %b1, %gt
  br i1 %bad, label %trap, label %ok
trap:
  call void @llvm.trap()
  unreachable
ok:
  %n = sub i64 %end, %start
  %b = call ptr @x_builder_new()
  call void @x_builder_reserve(ptr %b, i64 %n)
  %bdp = getelementptr i8, ptr %b, i64 16
  %bd = load ptr, ptr %bdp, !tbaa !9012
  %sdp = getelementptr i8, ptr %src, i64 16
  %sd = load ptr, ptr %sdp, !tbaa !9012
  %sp = getelementptr i8, ptr %sd, i64 %start
  %g0 = icmp sgt i64 %n, 0
  br i1 %g0, label %copy, label %done
copy:
  call void @llvm.memcpy.p0.p0.i64(ptr %bd, ptr %sp, i64 %n, i1 false)
  br label %done
done:
  store i64 %n, ptr %b, !tbaa !9010
  %np = getelementptr i8, ptr %bd, i64 %n
  store i8 0, ptr %np, !tbaa !9014
  ret ptr %b
}
define internal i64 @x_legacy_bytes_get(ptr nonnull dereferenceable(24) %b, i64 %i) {
entry:
  %len = load i64, ptr %b, !tbaa !9010
  %neg = icmp slt i64 %i, 0
  %ge = icmp sge i64 %i, %len
  %bad = or i1 %neg, %ge
  br i1 %bad, label %trap, label %ok
trap:
  call void @llvm.trap()
  unreachable
ok:
  %bdp = getelementptr i8, ptr %b, i64 16
  %bd = load ptr, ptr %bdp, !tbaa !9012
  %ep = getelementptr i8, ptr %bd, i64 %i
  %v = load i8, ptr %ep, !tbaa !9014
  %z = zext i8 %v to i64
  ret i64 %z
}
define internal void @x_legacy_bytes_set(ptr nonnull dereferenceable(24) %b, i64 %i, i64 %v) {
entry:
  %len = load i64, ptr %b, !tbaa !9010
  %neg = icmp slt i64 %i, 0
  %ge = icmp sge i64 %i, %len
  %vneg = icmp slt i64 %v, 0
  %vgt = icmp sgt i64 %v, 255
  %b1 = or i1 %neg, %ge
  %b2 = or i1 %vneg, %vgt
  %bad = or i1 %b1, %b2
  br i1 %bad, label %trap, label %ok
trap:
  call void @llvm.trap()
  unreachable
ok:
  %bdp = getelementptr i8, ptr %b, i64 16
  %bd = load ptr, ptr %bdp, !tbaa !9012
  %ep = getelementptr i8, ptr %bd, i64 %i
  %v8 = trunc i64 %v to i8
  store i8 %v8, ptr %ep, !tbaa !9014
  ret void
}
define internal void @x_legacy_bytes_append_bytes(ptr %b, ptr %src) {
entry:
  %blen = load i64, ptr %b, !tbaa !9010
  %slen = load i64, ptr %src, !tbaa !9010
  call void @x_builder_reserve(ptr %b, i64 %slen)
  %bdp = getelementptr i8, ptr %b, i64 16
  %bd = load ptr, ptr %bdp, !tbaa !9012
  %same = icmp eq ptr %b, %src
  br i1 %same, label %alias, label %other
alias:
  br label %merge
other:
  %sdp = getelementptr i8, ptr %src, i64 16
  %sd = load ptr, ptr %sdp, !tbaa !9012
  br label %merge
merge:
  %sdata = phi ptr [ %bd, %alias ], [ %sd, %other ]
  %g0 = icmp sgt i64 %slen, 0
  br i1 %g0, label %copy, label %done
copy:
  %dst = getelementptr i8, ptr %bd, i64 %blen
  call void @llvm.memcpy.p0.p0.i64(ptr %dst, ptr %sdata, i64 %slen, i1 false)
  br label %done
done:
  %nlen = add i64 %blen, %slen
  store i64 %nlen, ptr %b, !tbaa !9010
  %np = getelementptr i8, ptr %bd, i64 %nlen
  store i8 0, ptr %np, !tbaa !9014
  ret void
}
define internal void @x_legacy_bytes_append_string(ptr %b, ptr %s) {
entry:
  %slen = load i64, ptr %s, !tbaa !9010
  %sdata = call ptr @x_str_data(ptr %s)
  %blen = load i64, ptr %b, !tbaa !9010
  call void @x_builder_reserve(ptr %b, i64 %slen)
  %bdp = getelementptr i8, ptr %b, i64 16
  %bd = load ptr, ptr %bdp, !tbaa !9012
  %g0 = icmp sgt i64 %slen, 0
  br i1 %g0, label %copy, label %done
copy:
  %dst = getelementptr i8, ptr %bd, i64 %blen
  call void @llvm.memcpy.p0.p0.i64(ptr %dst, ptr %sdata, i64 %slen, i1 false)
  br label %done
done:
  %nlen = add i64 %blen, %slen
  store i64 %nlen, ptr %b, !tbaa !9010
  %np = getelementptr i8, ptr %bd, i64 %nlen
  store i8 0, ptr %np, !tbaa !9014
  ret void
}
define internal zeroext i1 @x_legacy_all_ascii(ptr %d, i64 %n) {
entry:
  %len8 = sub i64 %n, 8
  %has8 = icmp sge i64 %n, 8
  br i1 %has8, label %wstart, label %tstart
wstart:
  br label %wloop
wloop:
  %wi = phi i64 [ 0, %wstart ], [ %wi1, %wnext ]
  %wlim = icmp sle i64 %wi, %len8
  br i1 %wlim, label %wbody, label %wtail
wbody:
  %wp = getelementptr i8, ptr %d, i64 %wi
  %word = load i64, ptr %wp, align 1, !tbaa !9014
  %hn = and i64 %word, -9187201950435737472
  %nonz = icmp ne i64 %hn, 0
  br i1 %nonz, label %ret_false, label %wnext
wnext:
  %wi1 = add i64 %wi, 8
  br label %wloop
wtail:
  br label %tstart
tstart:
  %ti0 = phi i64 [ %wi, %wtail ], [ 0, %entry ]
  br label %tloop
tloop:
  %ti = phi i64 [ %ti0, %tstart ], [ %ti1, %tnext ]
  %tdone = icmp sge i64 %ti, %n
  br i1 %tdone, label %ret_true, label %tbody
tbody:
  %tp = getelementptr i8, ptr %d, i64 %ti
  %tb = load i8, ptr %tp, !tbaa !9014
  %tlt = icmp ult i8 %tb, 128
  br i1 %tlt, label %tnext, label %ret_false
tnext:
  %ti1 = add i64 %ti, 1
  br label %tloop
ret_true:
  ret i1 true
ret_false:
  ret i1 false
}
define internal zeroext i1 @x_legacy_utf8_valid(ptr %d, i64 %n) {
entry:
  %fast = call zeroext i1 @x_legacy_all_ascii(ptr %d, i64 %n)
  br i1 %fast, label %fast_ok, label %slow_init
fast_ok:
  ret i1 true
slow_init:
  br label %loop
loop:
  %i = phi i64 [ 0, %slow_init ], [ %inext, %next ], [ %i2, %step2 ], [ %i4, %step3 ], [ %i5, %step4 ]
  %done = icmp sge i64 %i, %n
  br i1 %done, label %ret_true, label %body
ret_true:
  ret i1 true
body:
  %p = getelementptr i8, ptr %d, i64 %i
  %b0 = load i8, ptr %p, !tbaa !9014
  %z0 = zext i8 %b0 to i32
  %is1 = icmp ult i32 %z0, 128
  br i1 %is1, label %next, label %c2
next:
  %inext = add i64 %i, 1
  br label %loop
c2:
  %is2a = icmp uge i32 %z0, 194
  %is2b = icmp ule i32 %z0, 223
  %is2 = and i1 %is2a, %is2b
  br i1 %is2, label %chk2, label %c3
chk2:
  %i1 = add i64 %i, 1
  %ok2len = icmp slt i64 %i1, %n
  br i1 %ok2len, label %chk2b, label %ret_false
chk2b:
  %p1 = getelementptr i8, ptr %d, i64 %i1
  %b1 = load i8, ptr %p1, !tbaa !9014
  %m1 = and i8 %b1, 192
  %okc1 = icmp eq i8 %m1, 128
  br i1 %okc1, label %step2, label %ret_false
step2:
  %i2 = add i64 %i, 2
  br label %loop
c3:
  %is3a = icmp uge i32 %z0, 224
  %is3b = icmp ule i32 %z0, 239
  %is3 = and i1 %is3a, %is3b
  br i1 %is3, label %chk3, label %c4
chk3:
  %i3a = add i64 %i, 2
  %ok3len = icmp slt i64 %i3a, %n
  br i1 %ok3len, label %chk3b, label %ret_false
chk3b:
  %p3a = getelementptr i8, ptr %d, i64 %i
  %b3a = load i8, ptr %p3a, !tbaa !9014
  %z3a = zext i8 %b3a to i32
  %i3b = add i64 %i, 1
  %p3b = getelementptr i8, ptr %d, i64 %i3b
  %b3b = load i8, ptr %p3b, !tbaa !9014
  %z3b = zext i8 %b3b to i32
  %p3c = getelementptr i8, ptr %d, i64 %i3a
  %b3c = load i8, ptr %p3c, !tbaa !9014
  %m3c = and i8 %b3c, 192
  %ok3c = icmp eq i8 %m3c, 128
  br i1 %ok3c, label %chk3range, label %ret_false
chk3range:
  %is_e0 = icmp eq i32 %z3a, 224
  br i1 %is_e0, label %r_e0, label %chk3_ed
r_e0:
  %e0lo = icmp uge i32 %z3b, 160
  %e0hi = icmp ule i32 %z3b, 191
  %e0ok = and i1 %e0lo, %e0hi
  br i1 %e0ok, label %step3, label %ret_false
chk3_ed:
  %is_ed = icmp eq i32 %z3a, 237
  br i1 %is_ed, label %r_ed, label %chk3_other
r_ed:
  %edlo = icmp uge i32 %z3b, 128
  %edhi = icmp ule i32 %z3b, 159
  %edok = and i1 %edlo, %edhi
  br i1 %edok, label %step3, label %ret_false
chk3_other:
  %m3b = and i8 %b3b, 192
  %ok3b = icmp eq i8 %m3b, 128
  br i1 %ok3b, label %step3, label %ret_false
step3:
  %i4 = add i64 %i, 3
  br label %loop
c4:
  %is4a = icmp uge i32 %z0, 240
  %is4b = icmp ule i32 %z0, 244
  %is4 = and i1 %is4a, %is4b
  br i1 %is4, label %chk4, label %ret_false
chk4:
  %i4a = add i64 %i, 3
  %ok4len = icmp slt i64 %i4a, %n
  br i1 %ok4len, label %chk4b, label %ret_false
chk4b:
  %i4b = add i64 %i, 1
  %p4b = getelementptr i8, ptr %d, i64 %i4b
  %b4b = load i8, ptr %p4b, !tbaa !9014
  %z4b = zext i8 %b4b to i32
  %i4c = add i64 %i, 2
  %p4c = getelementptr i8, ptr %d, i64 %i4c
  %b4c = load i8, ptr %p4c, !tbaa !9014
  %m4c = and i8 %b4c, 192
  %ok4c = icmp eq i8 %m4c, 128
  %p4d = getelementptr i8, ptr %d, i64 %i4a
  %b4d = load i8, ptr %p4d, !tbaa !9014
  %m4d = and i8 %b4d, 192
  %ok4d = icmp eq i8 %m4d, 128
  %ok4cd = and i1 %ok4c, %ok4d
  br i1 %ok4cd, label %chk4range, label %ret_false
chk4range:
  %is_f0 = icmp eq i32 %z0, 240
  br i1 %is_f0, label %r_f0, label %chk4_f4
r_f0:
  %f0lo = icmp uge i32 %z4b, 144
  %f0hi = icmp ule i32 %z4b, 191
  %f0ok = and i1 %f0lo, %f0hi
  br i1 %f0ok, label %step4, label %ret_false
chk4_f4:
  %is_f4 = icmp eq i32 %z0, 244
  br i1 %is_f4, label %r_f4, label %r_other4
r_f4:
  %f4lo = icmp uge i32 %z4b, 128
  %f4hi = icmp ule i32 %z4b, 143
  %f4ok = and i1 %f4lo, %f4hi
  br i1 %f4ok, label %step4, label %ret_false
r_other4:
  %m4b = and i8 %b4b, 192
  %ok4b = icmp eq i8 %m4b, 128
  br i1 %ok4b, label %step4, label %ret_false
step4:
  %i5 = add i64 %i, 4
  br label %loop
ret_false:
  ret i1 false
}
define internal ptr @x_legacy_bytes_to_string_checked(ptr %b) {
entry:
  %len = load i64, ptr %b, !tbaa !9010
  %bdp = getelementptr i8, ptr %b, i64 16
  %bd = load ptr, ptr %bdp, !tbaa !9012
  %ok = call zeroext i1 @x_legacy_utf8_valid(ptr %bd, i64 %len)
  br i1 %ok, label %good, label %bad
bad:
  ret ptr null
good:
  %s = call ptr @x_builder_to_string(ptr %b)
  ret ptr %s
}
define internal ptr @x_legacy_make_string(ptr %src, i64 %len) {
entry:
  %size = add i64 %len, 8
  %raw = call ptr @x_str_alloc(i64 %size)
  store i64 %len, ptr %raw, !tbaa !9010
  %out = call ptr @x_str_data(ptr %raw)
  %gt = icmp sgt i64 %len, 0
  br i1 %gt, label %copy, label %scan
copy:
  call void @llvm.memcpy.p0.p0.i64(ptr %out, ptr %src, i64 %len, i1 false)
  br label %scan
scan:
  %i = phi i64 [ 0, %copy ], [ 0, %entry ], [ %inext, %snext ]
  %all = phi i1 [ true, %copy ], [ true, %entry ], [ %allnext, %snext ]
  %sdone = icmp sge i64 %i, %len
  br i1 %sdone, label %finish, label %sbody
sbody:
  %sp = getelementptr i8, ptr %out, i64 %i
  %ch = load i8, ptr %sp, !tbaa !9014
  %ok = icmp ult i8 %ch, 128
  %allnext = and i1 %all, %ok
  %inext = add i64 %i, 1
  br label %snext
snext:
  br label %scan
finish:
  %flag = zext i1 %all to i64
  call void @x_str_set_ascii(ptr %raw, i64 %flag)
  ret ptr %raw
}
define internal ptr @x_legacy_string_from_cstr(ptr %c) {
entry:
  %len = call i64 @strlen(ptr %c)
  %s = call ptr @x_legacy_make_string(ptr %c, i64 %len)
  ret ptr %s
}
define internal i64 @x_legacy_tuple2_rooted(i64 %a, i64 %b, i64 %rootval) {
entry:
  %rf = alloca [4 x i64], align 8
  %prev = load i64, ptr @x_gc_frames
  %p0 = getelementptr i64, ptr %rf, i64 0
  store i64 %prev, ptr %p0
  %p1 = getelementptr i64, ptr %rf, i64 1
  store i64 2, ptr %p1
  %p2 = getelementptr i64, ptr %rf, i64 2
  store i64 %a, ptr %p2
  %p3 = getelementptr i64, ptr %rf, i64 3
  store i64 %b, ptr %p3
  %rfi = ptrtoint ptr %rf to i64
  store i64 %rfi, ptr @x_gc_frames
  %tp = call ptr @x_rec_alloc(i64 2)
  %f0 = getelementptr i64, ptr %tp, i64 0
  store i64 %a, ptr %f0
  %f1 = getelementptr i64, ptr %tp, i64 1
  store i64 %b, ptr %f1
  %cur = load i64, ptr @x_gc_frames
  %oldp = getelementptr i64, ptr %rf, i64 0
  %old = load i64, ptr %oldp
  store i64 %old, ptr @x_gc_frames
  %ti = ptrtoint ptr %tp to i64
  ret i64 %ti
}
define internal i64 @x_legacy_os_environment(ptr %key) {
entry:
  %klen = load i64, ptr %key, !tbaa !9010
  %kdata = call ptr @x_str_data(ptr %key)
  %klen1 = add i64 %klen, 1
  %kalloc = call ptr @malloc(i64 %klen1)
  %kn = icmp eq ptr %kalloc, null
  br i1 %kn, label %trap, label %cp
trap:
  call void @llvm.trap()
  unreachable
cp:
  %kgt = icmp sgt i64 %klen, 0
  br i1 %kgt, label %docp, label %term
docp:
  call void @llvm.memcpy.p0.p0.i64(ptr %kalloc, ptr %kdata, i64 %klen, i1 false)
  br label %term
term:
  %kp = getelementptr i8, ptr %kalloc, i64 %klen
  store i8 0, ptr %kp
  %env = call ptr @getenv(ptr %kalloc)
  call void @free(ptr %kalloc)
  %present = icmp ne ptr %env, null
  br i1 %present, label %has, label %none
has:
  %sv = call ptr @x_legacy_string_from_cstr(ptr %env)
  %svi = ptrtoint ptr %sv to i64
  br label %mk
none:
  %ev = call ptr @x_legacy_make_string(ptr %kdata, i64 0)
  %evi = ptrtoint ptr %ev to i64
  br label %mk
mk:
  %sval = phi i64 [ %svi, %has ], [ %evi, %none ]
  %pi = zext i1 %present to i64
  %t = call i64 @x_legacy_tuple2_rooted(i64 %pi, i64 %sval, i64 0)
  ret i64 %t
}
define internal i64 @x_legacy_fs_read_all(ptr %path) {
entry:
  %plen = load i64, ptr %path, !tbaa !9010
  %pdata = call ptr @x_str_data(ptr %path)
  %plen1 = add i64 %plen, 1
  %pbuf = call ptr @malloc(i64 %plen1)
  %pnull = icmp eq ptr %pbuf, null
  br i1 %pnull, label %trap, label %cp
trap:
  call void @llvm.trap()
  unreachable
cp:
  %pgt = icmp sgt i64 %plen, 0
  br i1 %pgt, label %docp, label %term
docp:
  call void @llvm.memcpy.p0.p0.i64(ptr %pbuf, ptr %pdata, i64 %plen, i1 false)
  br label %term
term:
  %pp = getelementptr i8, ptr %pbuf, i64 %plen
  store i8 0, ptr %pp
  %f = call ptr @fopen(ptr %pbuf, ptr @x_legacy_rb)
  call void @free(ptr %pbuf)
  %fnull = icmp eq ptr %f, null
  br i1 %fnull, label %fail, label %openok
fail:
  %emsg = call ptr @x_legacy_make_string(ptr @x_legacy_err_open, i64 16)
  %emsgi = ptrtoint ptr %emsg to i64
  %ft = call i64 @x_legacy_tuple2_rooted(i64 1, i64 %emsgi, i64 0)
  ret i64 %ft
openok:
  %b = call ptr @x_builder_new()
  br label %rdloop
rdloop:
  %blen = load i64, ptr %b, !tbaa !9010
  call void @x_builder_reserve(ptr %b, i64 65536)
  %bdp = getelementptr i8, ptr %b, i64 16
  %bd = load ptr, ptr %bdp, !tbaa !9012
  %dst = getelementptr i8, ptr %bd, i64 %blen
  %n = call i64 @fread(ptr %dst, i64 1, i64 65536, ptr %f)
  %ngt = icmp sgt i64 %n, 0
  br i1 %ngt, label %rdbody, label %rdone
rdbody:
  %blen1 = add i64 %blen, %n
  store i64 %blen1, ptr %b, !tbaa !9010
  br label %rdloop
rdone:
  %cl = call i32 @fclose(ptr %f)
  %finlen = load i64, ptr %b, !tbaa !9010
  %fdp = getelementptr i8, ptr %b, i64 16
  %fd = load ptr, ptr %fdp
  %fnp = getelementptr i8, ptr %fd, i64 %finlen
  store i8 0, ptr %fnp, !tbaa !9014
  %bi = ptrtoint ptr %b to i64
  %okt = call i64 @x_legacy_tuple2_rooted(i64 0, i64 %bi, i64 0)
  ret i64 %okt
}
@x_legacy_rb = private unnamed_addr constant [3 x i8] c"rb\00", align 1
@x_legacy_err_open = private unnamed_addr constant [17 x i8] c"cannot open file\00", align 1
`
}

function stage1_emit_llvm_format_fixed_helper_text() -> string {
    return `define internal ptr @x_format_fixed(double %v, i64 %digits) {
entry:
  %lo = icmp slt i64 %digits, 0
  %d0 = select i1 %lo, i64 0, i64 %digits
  %hi = icmp sgt i64 %d0, 1000
  %d = select i1 %hi, i64 1000, i64 %d0
  %di = trunc i64 %d to i32
  %buf = alloca i8, i64 4096
  %n = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %buf, i64 4096, ptr @x_fmt_fixed, i32 %di, double %v)
  %nneg = icmp slt i32 %n, 0
  %n0 = select i1 %nneg, i32 0, i32 %n
  %n64 = sext i32 %n0 to i64
  %size = add i64 %n64, 8
  %raw = call ptr @x_str_alloc(i64 %size)
  store i64 %n64, ptr %raw, !tbaa !9010
  call void @x_str_set_ascii(ptr %raw, i64 1)
  %out = call ptr @x_str_data(ptr %raw)
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %inext, %body ]
  %done = icmp sge i64 %i, %n64
  br i1 %done, label %exit, label %body
body:
  %sp = getelementptr i8, ptr %buf, i64 %i
  %ch = load i8, ptr %sp
  %tp = getelementptr i8, ptr %out, i64 %i
  store i8 %ch, ptr %tp, !tbaa !9014
  %inext = add i64 %i, 1
  br label %loop
exit:
  ret ptr %raw
}
`
}

function stage1_emit_llvm_float_to_string_helper_text() -> string {
    return `define internal ptr @x_float_to_string(double %v) {
entry:
  %buf = alloca i8, i64 128
  %n = call i32 (ptr, i64, ptr, ...) @snprintf(ptr %buf, i64 128, ptr @x_fmt_g, double %v)
  %nneg = icmp slt i32 %n, 0
  %n0 = select i1 %nneg, i32 0, i32 %n
  %n64 = sext i32 %n0 to i64
  %size = add i64 %n64, 8
  %raw = call ptr @x_str_alloc(i64 %size)
  store i64 %n64, ptr %raw, !tbaa !9010
  call void @x_str_set_ascii(ptr %raw, i64 1)
  %out = call ptr @x_str_data(ptr %raw)
  br label %loop
loop:
  %i = phi i64 [ 0, %entry ], [ %inext, %body ]
  %done = icmp sge i64 %i, %n64
  br i1 %done, label %exit, label %body
body:
  %sp = getelementptr i8, ptr %buf, i64 %i
  %ch = load i8, ptr %sp
  %tp = getelementptr i8, ptr %out, i64 %i
  store i8 %ch, ptr %tp, !tbaa !9014
  %inext = add i64 %i, 1
  br label %loop
exit:
  ret ptr %raw
}
`
}

function stage1_emit_llvm_argument_helpers_text() -> string {
    return `define internal i64 @x_argument_integer(i64 %idx, i64 %fallback) {
entry:
  %argc = load i64, ptr @x_argc
  %neg = icmp slt i64 %idx, 0
  %ge = icmp sge i64 %idx, %argc
  %bad = or i1 %neg, %ge
  br i1 %bad, label %fb, label %parse
parse:
  %argv = load ptr, ptr @x_argv
  %pp = getelementptr ptr, ptr %argv, i64 %idx
  %ps = load ptr, ptr %pp
  %v = call i64 @strtoll(ptr %ps, ptr null, i32 10)
  ret i64 %v
fb:
  ret i64 %fallback
}
`
}

function stage1_emit_llvm_bool_reset_all(mutable flags: [boolean]) {
    let mutable i = 0
    while i < flags.length() {
        flags[i] = false
        i += 1
    }
}

function stage1_emit_llvm_collect_closure_targets(prog: Stage1XirProgram) -> [string] {
    let mutable out: [string] = []
    let mutable fi = 0
    while fi < prog.functions.length() {
        let body = prog.functions[fi].xbody
        let mutable ii = 0
        while ii < body.length() {
            when body[ii] is {
                Stage1XirInstr.i_make_closure(payload: p) => {
                    let mutable found = false
                    let mutable k = 0
                    while k < out.length() {
                        if out[k] == p.name then { found = true }
                        k += 1
                    }
                    if not found then { out.push(p.name) }
                }
                _ => { }
            }
            ii += 1
        }
        fi += 1
    }
    let mutable ii2 = 0
    while ii2 < prog.init_body.length() {
        when prog.init_body[ii2] is {
            Stage1XirInstr.i_make_closure(payload: p) => {
                let mutable found2 = false
                let mutable k2 = 0
                while k2 < out.length() {
                    if out[k2] == p.name then { found2 = true }
                    k2 += 1
                }
                if not found2 then { out.push(p.name) }
            }
            _ => { }
        }
        ii2 += 1
    }
    return out
}

function stage1_emit_llvm_closure_dispatch_text(prog: Stage1XirProgram, targets: [string]) -> string {
    let mutable out = new_string_builder()
    out.append("define internal i64 @x_closure_call(i64 %cl_v, i64 %argc, ptr %args) {{\n")
    out.append("entry:\n")
    out.append("  %cl = inttoptr i64 %cl_v to ptr\n")
    out.append("  %fid = load i64, ptr %cl\n")
    let mutable ti = 0
    while ti < targets.length() {
        let fi = stage1_emit_llvm_find_function(prog.functions, targets[ti])
        if fi >= 0 then {
            out.append("  %chk")
            out.append(string(ti))
            out.append(" = icmp eq i64 %fid, ")
            out.append(string(fi))
            out.append("\n")
            out.append("  br i1 %chk")
            out.append(string(ti))
            out.append(", label %cl.case.")
            out.append(string(ti))
            out.append(", label %cl.next.")
            out.append(string(ti))
            out.append("\n")
            out.append("cl.next.")
            out.append(string(ti))
            out.append(":\n")
        }
        ti += 1
    }
    out.append("  br label %cl.fail\n")
    ti = 0
    while ti < targets.length() {
        let fi = stage1_emit_llvm_find_function(prog.functions, targets[ti])
        if fi >= 0 then {
            let fn = prog.functions[fi]
            out.append("cl.case.")
            out.append(string(ti))
            out.append(":\n")
            let cap = fn.xcapture_count
            let ntotal = fn.xparams.length()
            let mutable args_text = ""
            let mutable pi = 0
            while pi < ntotal {
                if pi > 0 then { args_text = args_text + ", " }
                let is_cap = pi < cap
                let kind = stage1_emit_llvm_slot_kind_at(fn, fn.xparams[pi])
                let mutable bits = ""
                if is_cap then {
                    out.append("  %cp")
                    out.append(string(ti))
                    out.append("_")
                    out.append(string(pi))
                    out.append(" = getelementptr i64, ptr %cl, i64 ")
                    out.append(string(1 + pi))
                    out.append("\n")
                    out.append("  %cv")
                    out.append(string(ti))
                    out.append("_")
                    out.append(string(pi))
                    out.append(" = load i64, ptr %cp")
                    out.append(string(ti))
                    out.append("_")
                    out.append(string(pi))
                    out.append("\n")
                    bits = "%cv" + string(ti) + "_" + string(pi)
                } else {
                    let uj = pi - cap
                    out.append("  %ap")
                    out.append(string(ti))
                    out.append("_")
                    out.append(string(uj))
                    out.append(" = getelementptr i64, ptr %args, i64 ")
                    out.append(string(uj))
                    out.append("\n")
                    out.append("  %av")
                    out.append(string(ti))
                    out.append("_")
                    out.append(string(uj))
                    out.append(" = load i64, ptr %ap")
                    out.append(string(ti))
                    out.append("_")
                    out.append(string(uj))
                    out.append("\n")
                    bits = "%av" + string(ti) + "_" + string(uj)
                }
                if stage1_emit_llvm_kind_is_float(kind) then {
                    out.append("  %ad")
                    out.append(string(ti))
                    out.append("_")
                    out.append(string(pi))
                    out.append(" = bitcast i64 ")
                    out.append(bits)
                    out.append(" to double\n")
                    args_text = args_text + "double %ad" + string(ti) + "_" + string(pi)
                } else {
                    args_text = args_text + "i64 " + bits
                }
                pi += 1
            }
            out.append("  %cres")
            out.append(string(ti))
            out.append(" = call ")
            out.append(stage1_emit_llvm_ret_llvm_type(fn))
            out.append(" @x_fn_")
            out.append(string(fi))
            out.append("(")
            out.append(args_text)
            out.append(")\n")
            if stage1_emit_llvm_kind_is_float(fn.xret_kind) then {
                out.append("  %crb")
                out.append(string(ti))
                out.append(" = bitcast double %cres")
                out.append(string(ti))
                out.append(" to i64\n")
                out.append("  ret i64 %crb")
                out.append(string(ti))
                out.append("\n")
            } else {
                out.append("  ret i64 %cres")
                out.append(string(ti))
                out.append("\n")
            }
        }
        ti += 1
    }
    out.append("cl.fail:\n")
    out.append("  call void @llvm.trap()\n")
    out.append("  unreachable\n")
    out.append("}}\n")
    return out.to_string()
}

// ---------------------------------------------------------------- IR line helpers

function stage1_emit_llvm_emit_load(mutable out: StringBuilder, mutable st: Stage1EmitLlvmState, fn: Stage1XirFunc, slot: integer) -> string {
    let t = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(t)
    out.append(" = load ")
    out.append(stage1_emit_llvm_slot_llvm_type(fn, slot))
    out.append(", ptr %slot")
    out.append(string(slot))
    out.append("\n")
    return t
}

function stage1_emit_llvm_emit_store(mutable out: StringBuilder, fn: Stage1XirFunc, slot: integer, value: string) {
    out.append("  store ")
    out.append(stage1_emit_llvm_slot_llvm_type(fn, slot))
    out.append(" ")
    out.append(value)
    out.append(", ptr %slot")
    out.append(string(slot))
    out.append("\n")
}

function stage1_emit_llvm_emit_store_imm(mutable out: StringBuilder, fn: Stage1XirFunc, slot: integer, literal: string) {
    out.append("  store ")
    out.append(stage1_emit_llvm_slot_llvm_type(fn, slot))
    out.append(" ")
    out.append(literal)
    out.append(", ptr %slot")
    out.append(string(slot))
    out.append("\n")
}

function stage1_emit_llvm_emit_bin_inst(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    inst: string,
    ty: string,
    a: string,
    b: string) -> string {
    let t = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(t)
    out.append(" = ")
    out.append(inst)
    out.append(" ")
    out.append(ty)
    out.append(" ")
    out.append(a)
    out.append(", ")
    out.append(b)
    out.append("\n")
    return t
}

// Emits `%c = fneg double <x>` and returns the double temp.
function stage1_emit_llvm_emit_fneg(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    x: string) -> string {
    let t = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(t)
    out.append(" = fneg double ")
    out.append(x)
    out.append("\n")
    return t
}

// Emits `%c = icmp <pred> i64 <a>, <b>` and returns the i1 temp.
function stage1_emit_llvm_emit_icmp_bool(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    pred: string,
    a: string,
    b: string) -> string {
    let c = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(c)
    out.append(" = icmp ")
    out.append(pred)
    out.append(" i64 ")
    out.append(a)
    out.append(", ")
    out.append(b)
    out.append("\n")
    return c
}

// Emits `%c = fcmp <pred> double <a>, <b>` and returns the i1 temp.
function stage1_emit_llvm_emit_fcmp_bool(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    pred: string,
    a: string,
    b: string) -> string {
    let c = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(c)
    out.append(" = fcmp ")
    out.append(pred)
    out.append(" double ")
    out.append(a)
    out.append(", ")
    out.append(b)
    out.append("\n")
    return c
}

// Emits `%c = <op> i1 <a>, <b>` and returns the i1 temp.
function stage1_emit_llvm_emit_bool_bin(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    op: string,
    a: string,
    b: string) -> string {
    let c = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(c)
    out.append(" = ")
    out.append(op)
    out.append(" i1 ")
    out.append(a)
    out.append(", ")
    out.append(b)
    out.append("\n")
    return c
}

function stage1_emit_llvm_emit_zext(mutable out: StringBuilder, mutable st: Stage1EmitLlvmState, value: string) -> string {
    let z = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(z)
    out.append(" = zext i1 ")
    out.append(value)
    out.append(" to i64\n")
    return z
}

// ---------------------------------------------------------------- instruction emitters

function stage1_emit_llvm_emit_divrem(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    op: string,
    a: string,
    b: string,
    dst: integer) {
    if op == "/" then {
        // Trap on divisor == 0 or (dividend == INT64_MIN and divisor == -1).
        let eq0 = stage1_emit_llvm_emit_icmp_bool(out, st, "eq", b, "0")
        let eqmin = stage1_emit_llvm_emit_icmp_bool(out, st, "eq", a, "-9223372036854775808")
        let eqneg1 = stage1_emit_llvm_emit_icmp_bool(out, st, "eq", b, "-1")
        let both = stage1_emit_llvm_emit_bool_bin(out, st, "and", eqmin, eqneg1)
        let bad = stage1_emit_llvm_emit_bool_bin(out, st, "or", eq0, both)
        let ok = stage1_emit_llvm_fresh_block(st, "div.ok")
        let merge = stage1_emit_llvm_fresh_block(st, "div.merge")
        out.append("  br i1 ")
        out.append(bad)
        out.append(", label %bb.trap, label %")
        out.append(ok)
        out.append("\n")
        out.append(ok)
        out.append(":\n")
        let q = stage1_emit_llvm_emit_bin_inst(out, st, "sdiv", "i64", a, b)
        stage1_emit_llvm_emit_store(out, fn, dst, q)
        out.append("  br label %")
        out.append(merge)
        out.append("\n")
        out.append(merge)
        out.append(":\n")
        st.uses_trap = true
    } else {
        // Remainder: trap on divisor == 0; INT64_MIN % -1 is 0 as in X runtime.
        let eq0 = stage1_emit_llvm_emit_icmp_bool(out, st, "eq", b, "0")
        let chk = stage1_emit_llvm_fresh_block(st, "rem.chk")
        let zero = stage1_emit_llvm_fresh_block(st, "rem.zero")
        let ok = stage1_emit_llvm_fresh_block(st, "rem.ok")
        let merge = stage1_emit_llvm_fresh_block(st, "rem.merge")
        out.append("  br i1 ")
        out.append(eq0)
        out.append(", label %bb.trap, label %")
        out.append(chk)
        out.append("\n")
        out.append(chk)
        out.append(":\n")
        let eqmin = stage1_emit_llvm_emit_icmp_bool(out, st, "eq", a, "-9223372036854775808")
        let eqneg1 = stage1_emit_llvm_emit_icmp_bool(out, st, "eq", b, "-1")
        let both = stage1_emit_llvm_emit_bool_bin(out, st, "and", eqmin, eqneg1)
        out.append("  br i1 ")
        out.append(both)
        out.append(", label %")
        out.append(zero)
        out.append(", label %")
        out.append(ok)
        out.append("\n")
        out.append(zero)
        out.append(":\n")
        stage1_emit_llvm_emit_store_imm(out, fn, dst, "0")
        out.append("  br label %")
        out.append(merge)
        out.append("\n")
        out.append(ok)
        out.append(":\n")
        let r = stage1_emit_llvm_emit_bin_inst(out, st, "srem", "i64", a, b)
        stage1_emit_llvm_emit_store(out, fn, dst, r)
        out.append("  br label %")
        out.append(merge)
        out.append("\n")
        out.append(merge)
        out.append(":\n")
        st.uses_trap = true
    }
}

function stage1_emit_llvm_emit_shift(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    op: string,
    a: string,
    b: string,
    dst: integer) {
    // X requires a shift count in 0..63; unsigned >= 64 catches negatives too.
    let bad = stage1_emit_llvm_emit_icmp_bool(out, st, "uge", b, "64")
    let ok = stage1_emit_llvm_fresh_block(st, "shift.ok")
    let merge = stage1_emit_llvm_fresh_block(st, "shift.merge")
    out.append("  br i1 ")
    out.append(bad)
    out.append(", label %bb.trap, label %")
    out.append(ok)
    out.append("\n")
    out.append(ok)
    out.append(":\n")
    let mutable inst = "shl"
    if op == ">>" then {
        inst = "ashr"
    }
    let r = stage1_emit_llvm_emit_bin_inst(out, st, inst, "i64", a, b)
    stage1_emit_llvm_emit_store(out, fn, dst, r)
    out.append("  br label %")
    out.append(merge)
    out.append("\n")
    out.append(merge)
    out.append(":\n")
    st.uses_trap = true
}

function stage1_emit_llvm_emit_binary(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirBinary) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_binary dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.left, "i_binary left")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.right, "i_binary right")
    let op = p.op
    let mutable is_cmp = false
    if op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">" or op == ">=" then {
        is_cmp = true
    }
    let mutable is_float_arith = false
    if op == "+" or op == "-" or op == "*" or op == "/" then {
        is_float_arith = true
    }
    let mutable is_supported = is_cmp
    if op == "+" or op == "-" or op == "*" or op == "/" or op == "%" then {
        is_supported = true
    }
    if op == "&" or op == "|" or op == "^" or op == "<<" or op == ">>" or op == "and" or op == "or" or op == "in" then {
        is_supported = true
    }
    if not is_supported then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_op,
            fn.xname, fn_index, instr_index,
            "unsupported binary operator '" + op + "' in function '" + fn.xname + "'")
    }
    let left_kind = stage1_emit_llvm_slot_kind_at(fn, p.left)
    let right_kind = stage1_emit_llvm_slot_kind_at(fn, p.right)
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    let left_char = stage1_emit_llvm_kind_is_char(left_kind)
    let right_char = stage1_emit_llvm_kind_is_char(right_kind)
    let dst_char = stage1_emit_llvm_kind_is_char(dst_kind)
    let left_float = stage1_emit_llvm_kind_is_float(left_kind)
    let right_float = stage1_emit_llvm_kind_is_float(right_kind)
    let dst_float = stage1_emit_llvm_kind_is_float(dst_kind)
    let left_known = stage1_emit_llvm_kind_is_known_value(left_kind)
    let right_known = stage1_emit_llvm_kind_is_known_value(right_kind)

    // Float kind/operator validation: only float arithmetic (+ - * /) and
    // comparisons accept float slots, and they require consistent floatness.
    if is_float_arith or is_cmp then {
        if left_float or right_float or dst_float then {
            if is_cmp and dst_float then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "binary operator '" + op + "' cannot store its result in float slot "
                    + string(p.dst) + " in function '" + fn.xname + "'")
            }
        }
    } else {
        if left_float or right_float then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_op,
                fn.xname, fn_index, instr_index,
                "binary operator '" + op + "' does not support float operands in function '" + fn.xname + "'")
        }
        if dst_float then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_op,
                fn.xname, fn_index, instr_index,
                "binary operator '" + op + "' cannot store its result in float slot "
                + string(p.dst) + " in function '" + fn.xname + "'")
        }
    }

    // String provenance handling for comparisons and rejection of string
    // operands in non-comparison operators.  Known strings compare by content
    // through the emitted internal helpers; mixed string/non-string operands
    // and comparisons of unknown-kind slots (which could be strings at
    // runtime) are rejected rather than pointer-compared.  This runs before
    // char validation because XIR scalar kinds do not represent strings (a
    // string slot may carry sk_unknown or even a numeric kind).
    if op == "in" then {
        if left_float or right_float or dst_float then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "operator 'in' does not support float operands in function '" + fn.xname + "'")
        }
        let rb = stage1_emit_llvm_slot_bits_load(out, st, fn, p.right)
        let rp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(rp)
        out.append(" = inttoptr i64 ")
        out.append(rb)
        out.append(" to ptr\n")
        let lb = stage1_emit_llvm_slot_bits_load(out, st, fn, p.left)
        let r = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(r)
        if stage1_emit_llvm_slot_is_string(st.slot_is_map, p.right) then {
            mod_st.uses_map = true
            out.append(" = call i64 @x_map_has(ptr ")
        } else {
            mod_st.uses_list = true
            mod_st.uses_realloc = true
            out.append(" = call i64 @x_list_contains(ptr ")
        }
        out.append(rp)
        out.append(", i64 ")
        out.append(lb)
        out.append(")\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, r)
        return
    }
    let left_str = stage1_emit_llvm_slot_is_string(st.slot_is_string, p.left)
    let right_str = stage1_emit_llvm_slot_is_string(st.slot_is_string, p.right)
    if is_cmp then {
        if left_str or right_str then {
            if not (left_str and right_str) then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "binary operator '" + op + "' cannot compare string and non-string operands in function '" + fn.xname + "'")
            }
            if left_float or right_float then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "binary operator '" + op + "' cannot compare string and float operands in function '" + fn.xname + "'")
            }
            let sa = stage1_emit_llvm_emit_load(out, st, fn, p.left)
            let sb = stage1_emit_llvm_emit_load(out, st, fn, p.right)
            let pa = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(pa)
            out.append(" = inttoptr i64 ")
            out.append(sa)
            out.append(" to ptr\n")
            let pb = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(pb)
            out.append(" = inttoptr i64 ")
            out.append(sb)
            out.append(" to ptr\n")
            if op == "==" or op == "!=" then {
                mod_st.uses_string_eq = true
                let r = stage1_emit_llvm_fresh_temp(st)
                out.append("  ")
                out.append(r)
                out.append(" = call i64 @x_native_string_eq(ptr ")
                out.append(pa)
                out.append(", ptr ")
                out.append(pb)
                out.append(")\n")
                if op == "==" then {
                    stage1_emit_llvm_emit_store(out, fn, p.dst, r)
                } else {
                    let c = stage1_emit_llvm_emit_icmp_bool(out, st, "eq", r, "0")
                    let z = stage1_emit_llvm_emit_zext(out, st, c)
                    stage1_emit_llvm_emit_store(out, fn, p.dst, z)
                }
            } else {
                mod_st.uses_string_cmp = true
                let r = stage1_emit_llvm_fresh_temp(st)
                out.append("  ")
                out.append(r)
                out.append(" = call i64 @x_native_string_cmp(ptr ")
                out.append(pa)
                out.append(", ptr ")
                out.append(pb)
                out.append(")\n")
                let mutable pred = "slt"
                if op == "<=" then {
                    pred = "sle"
                } else if op == ">" then {
                    pred = "sgt"
                } else if op == ">=" then {
                    pred = "sge"
                }
                let c = stage1_emit_llvm_emit_icmp_bool(out, st, pred, r, "0")
                let z = stage1_emit_llvm_emit_zext(out, st, c)
                stage1_emit_llvm_emit_store(out, fn, p.dst, z)
            }
            return
        }
        // Unknown-kind comparisons fall through to signed i64 comparison.
    } else {
        if left_str or right_str then {
            if op != "+" then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_op,
                    fn.xname, fn_index, instr_index,
                    "binary operator '" + op + "' does not support string operands in function '" + fn.xname + "'")
            }
            // String `+` is concatenation: both operands must be known strings
            // and the destination a non-float, non-known-scalar (string) slot.
            // Allow unknown-provenance slots (e.g. function parameters) on the
            // other side of a known string: they are treated as NativeString
            // pointers, matching the dynamic X runtime.
            if left_float or right_float then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "binary operator '+' cannot concatenate string and float operands in function '" + fn.xname + "'")
            }
            if dst_float then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "binary operator '+' cannot store a string result in float slot "
                    + string(p.dst) + " in function '" + fn.xname + "'")
            }
            if stage1_emit_llvm_kind_is_known_value(dst_kind) then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "binary operator '+' cannot store a string result in non-string slot "
                    + string(p.dst) + " (kind " + stage1_emit_llvm_kind_text(dst_kind)
                    + ") in function '" + fn.xname + "'")
            }
            let sa = stage1_emit_llvm_emit_load(out, st, fn, p.left)
            let sb = stage1_emit_llvm_emit_load(out, st, fn, p.right)
            let pa = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(pa)
            out.append(" = inttoptr i64 ")
            out.append(sa)
            out.append(" to ptr\n")
            let pb = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(pb)
            out.append(" = inttoptr i64 ")
            out.append(sb)
            out.append(" to ptr\n")
            mod_st.uses_string_concat = true
            mod_st.uses_string_alloc = true
            let rp = stage1_emit_llvm_fresh_temp(st)
            stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
            out.append("  ")
            out.append(rp)
            out.append(" = call ptr @x_native_string_concat(ptr ")
            out.append(pa)
            out.append(", ptr ")
            out.append(pb)
            out.append(")\n")
            stage1_emit_llvm_gc_end_roots(out, st, mod_st)
            let ri = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(ri)
            out.append(" = ptrtoint ptr ")
            out.append(rp)
            out.append(" to i64\n")
            stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
            return
        }
    }

    // Char validation for non-float combinations (non-string operands).
    if is_cmp then {
        if left_char != right_char and left_known and right_known then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_op,
                fn.xname, fn_index, instr_index,
                "binary operator '" + op + "' cannot compare char and non-char operands in function '" + fn.xname + "'")
        }
    } else {
        if left_char or right_char then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_op,
                fn.xname, fn_index, instr_index,
                "binary operator '" + op + "' does not support char operands in function '" + fn.xname + "'")
        }
        if dst_char then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_op,
                fn.xname, fn_index, instr_index,
                "binary operator '" + op + "' cannot store its result in char slot "
                + string(p.dst) + " in function '" + fn.xname + "'")
        }
    }

    let a = stage1_emit_llvm_emit_load(out, st, fn, p.left)
    let b = stage1_emit_llvm_emit_load(out, st, fn, p.right)
    if is_float_arith and (left_float or right_float or dst_float) then {
        let mutable da = a
        let mutable db = b
        if not left_float then {
            let t = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(t)
            if stage1_emit_llvm_kind_is_unknown(left_kind) then {
                out.append(" = bitcast i64 ")
            } else {
                out.append(" = sitofp i64 ")
            }
            out.append(a)
            out.append(" to double\n")
            da = t
        }
        if not right_float then {
            let t2 = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(t2)
            if stage1_emit_llvm_kind_is_unknown(right_kind) then {
                out.append(" = bitcast i64 ")
            } else {
                out.append(" = sitofp i64 ")
            }
            out.append(b)
            out.append(" to double\n")
            db = t2
        }
        let mutable inst = "fadd"
        if op == "-" then {
            inst = "fsub"
        } else if op == "*" then {
            inst = "fmul"
        } else if op == "/" then {
            inst = "fdiv"
        }
        let r = stage1_emit_llvm_emit_bin_inst(out, st, inst, "double", da, db)
        if stage1_emit_llvm_kind_is_float(dst_kind) then {
            stage1_emit_llvm_emit_store(out, fn, p.dst, r)
        } else {
            let rb = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(rb)
            out.append(" = bitcast double ")
            out.append(r)
            out.append(" to i64\n")
            stage1_emit_llvm_emit_store(out, fn, p.dst, rb)
        }
        return
    }
    if is_cmp and (left_float or right_float) and not dst_float then {
        let mutable da = a
        let mutable db = b
        if not left_float then {
            let t = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(t)
            if stage1_emit_llvm_kind_is_unknown(left_kind) then {
                out.append(" = bitcast i64 ")
            } else {
                out.append(" = sitofp i64 ")
            }
            out.append(a)
            out.append(" to double\n")
            da = t
        }
        if not right_float then {
            let t2 = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(t2)
            if stage1_emit_llvm_kind_is_unknown(right_kind) then {
                out.append(" = bitcast i64 ")
            } else {
                out.append(" = sitofp i64 ")
            }
            out.append(b)
            out.append(" to double\n")
            db = t2
        }
        // Ordered float comparisons: NaN is false for ==, <, <=, >, >= and
        // true for != (`une` is unordered-or-not-equal).
        let mutable pred = "oeq"
        if op == "!=" then {
            pred = "une"
        } else if op == "<" then {
            pred = "olt"
        } else if op == "<=" then {
            pred = "ole"
        } else if op == ">" then {
            pred = "ogt"
        } else if op == ">=" then {
            pred = "oge"
        }
        let c = stage1_emit_llvm_emit_fcmp_bool(out, st, pred, da, db)
        let z = stage1_emit_llvm_emit_zext(out, st, c)
        stage1_emit_llvm_emit_store(out, fn, p.dst, z)
        return
    }
    if op == "+" or op == "-" or op == "*" or op == "&" or op == "|" or op == "^" then {
        let mutable inst = "add"
        if op == "-" then {
            inst = "sub"
        } else if op == "*" then {
            inst = "mul"
        } else if op == "&" then {
            inst = "and"
        } else if op == "|" then {
            inst = "or"
        } else if op == "^" then {
            inst = "xor"
        }
        let r = stage1_emit_llvm_emit_bin_inst(out, st, inst, "i64", a, b)
        stage1_emit_llvm_emit_store(out, fn, p.dst, r)
        return
    }
    if op == "/" or op == "%" then {
        stage1_emit_llvm_emit_divrem(out, st, fn, fn_index, instr_index, op, a, b, p.dst)
        return
    }
    if op == "<<" or op == ">>" then {
        stage1_emit_llvm_emit_shift(out, st, fn, op, a, b, p.dst)
        return
    }
    if op == "==" or op == "!=" or op == "<" or op == "<=" or op == ">" or op == ">=" then {
        let mutable pred = "eq"
        if op == "!=" then {
            pred = "ne"
        } else if op == "<" then {
            pred = "slt"
        } else if op == "<=" then {
            pred = "sle"
        } else if op == ">" then {
            pred = "sgt"
        } else if op == ">=" then {
            pred = "sge"
        }
        let c = stage1_emit_llvm_emit_icmp_bool(out, st, pred, a, b)
        let z = stage1_emit_llvm_emit_zext(out, st, c)
        stage1_emit_llvm_emit_store(out, fn, p.dst, z)
        return
    }
    if op == "and" or op == "or" then {
        let ca = stage1_emit_llvm_emit_icmp_bool(out, st, "ne", a, "0")
        let cb = stage1_emit_llvm_emit_icmp_bool(out, st, "ne", b, "0")
        let mutable inst = "and"
        if op == "or" then {
            inst = "or"
        }
        let c = stage1_emit_llvm_emit_bool_bin(out, st, inst, ca, cb)
        let z = stage1_emit_llvm_emit_zext(out, st, c)
        stage1_emit_llvm_emit_store(out, fn, p.dst, z)
        return
    }
}

function stage1_emit_llvm_emit_unary(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirUnary) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_unary dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.src, "i_unary src")
    let op = p.op
    if op != "+" and op != "-" and op != "~" and op != "not" then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_op,
            fn.xname, fn_index, instr_index,
            "unsupported unary operator '" + op + "' in function '" + fn.xname + "'")
    }
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    let src_kind = stage1_emit_llvm_slot_kind_at(fn, p.src)
    let dst_char = stage1_emit_llvm_kind_is_char(dst_kind)
    let src_char = stage1_emit_llvm_kind_is_char(src_kind)
    let dst_float = stage1_emit_llvm_kind_is_float(dst_kind)
    let src_float = stage1_emit_llvm_kind_is_float(src_kind)
    let dst_known = stage1_emit_llvm_kind_is_known_value(dst_kind)
    let src_known = stage1_emit_llvm_kind_is_known_value(src_kind)
    if op == "+" then {
        // Unary "+" is an identity move, so it follows the move kind rules.
        if src_float != dst_float and (src_float or dst_float) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "unary operator '+' mixes float and non-float slot kinds in function '" + fn.xname + "'")
        }
        if dst_char != src_char and dst_known and src_known then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "unary operator '+' between slot " + string(p.dst) + " (kind "
                + stage1_emit_llvm_kind_text(dst_kind) + ") and slot " + string(p.src)
                + " (kind " + stage1_emit_llvm_kind_text(src_kind)
                + ") mixes char and non-char kinds in function '" + fn.xname + "'")
        }
    } else {
        if src_float or dst_float then {
            if op != "-" then {
                if src_float then {
                    stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_op,
                        fn.xname, fn_index, instr_index,
                        "unary operator '" + op + "' does not support float operands in function '" + fn.xname + "'")
                }
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_op,
                    fn.xname, fn_index, instr_index,
                    "unary operator '" + op + "' cannot store its result in float slot "
                    + string(p.dst) + " in function '" + fn.xname + "'")
            }
            if src_float != dst_float then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "unary operator '-' mixes float and non-float slot kinds in function '" + fn.xname + "'")
            }
        }
        // Characters only accept unary "+" (an identity copy).
        if src_char then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_op,
                fn.xname, fn_index, instr_index,
                "unary operator '" + op + "' does not support char operands in function '" + fn.xname + "'")
        }
        if dst_char then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_op,
                fn.xname, fn_index, instr_index,
                "unary operator '" + op + "' cannot store its result in char slot "
                + string(p.dst) + " in function '" + fn.xname + "'")
        }
    }
    let x = stage1_emit_llvm_emit_load(out, st, fn, p.src)
    if op == "+" then {
        stage1_emit_llvm_emit_store(out, fn, p.dst, x)
        return
    }
    if op == "-" then {
        if src_float and dst_float then {
            let r = stage1_emit_llvm_emit_fneg(out, st, x)
            stage1_emit_llvm_emit_store(out, fn, p.dst, r)
            return
        }
        let r = stage1_emit_llvm_emit_bin_inst(out, st, "sub", "i64", "0", x)
        stage1_emit_llvm_emit_store(out, fn, p.dst, r)
        return
    }
    if op == "~" then {
        let r = stage1_emit_llvm_emit_bin_inst(out, st, "xor", "i64", x, "-1")
        stage1_emit_llvm_emit_store(out, fn, p.dst, r)
        return
    }
    if op == "not" then {
        let c = stage1_emit_llvm_emit_icmp_bool(out, st, "eq", x, "0")
        let z = stage1_emit_llvm_emit_zext(out, st, c)
        stage1_emit_llvm_emit_store(out, fn, p.dst, z)
        return
    }
}

function stage1_emit_llvm_emit_call(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirCall) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_call dst")
    let callee_index = stage1_emit_llvm_find_function(prog.functions, p.name)
    if callee_index < 0 then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unknown_function,
            fn.xname, fn_index, instr_index,
            "call to unknown function '" + p.name + "' in function '" + fn.xname
            + "' (only internal functions are supported)")
    }
    let callee = prog.functions[callee_index]
    if p.args.length() != callee.xparams.length() then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
            fn.xname, fn_index, instr_index,
            "call to '" + p.name + "' in function '" + fn.xname + "' passes "
            + string(p.args.length()) + " argument(s), expected " + string(callee.xparams.length()))
    }
    let mutable j = 0
    while j < p.args.length() {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[j], "i_call arg " + string(j))
        let arg_kind = stage1_emit_llvm_slot_kind_at(fn, p.args[j])
        let param_kind = stage1_emit_llvm_slot_kind_at(callee, callee.xparams[j])
        let arg_float = stage1_emit_llvm_kind_is_float(arg_kind)
        let param_float = stage1_emit_llvm_kind_is_float(param_kind)
        // Numeric argument conversions are handled at codegen below.
        let arg_char = stage1_emit_llvm_kind_is_char(arg_kind)
        let param_char = stage1_emit_llvm_kind_is_char(param_kind)
        let arg_known = stage1_emit_llvm_kind_is_known_value(arg_kind)
        let param_known = stage1_emit_llvm_kind_is_known_value(param_kind)
        if arg_char != param_char and arg_known and param_known then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "call to '" + p.name + "' in function '" + fn.xname + "' passes argument " + string(j)
                + " with kind " + stage1_emit_llvm_kind_text(arg_kind)
                + "; expected " + stage1_emit_llvm_kind_text(param_kind))
        }
        j += 1
    }
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    let ret_kind = callee.xret_kind
    let dst_float = stage1_emit_llvm_kind_is_float(dst_kind)
    let ret_float = stage1_emit_llvm_kind_is_float(ret_kind)
    let dst_char = stage1_emit_llvm_kind_is_char(dst_kind)
    let ret_char = stage1_emit_llvm_kind_is_char(ret_kind)
    let dst_known = stage1_emit_llvm_kind_is_known_value(dst_kind)
    let ret_known = stage1_emit_llvm_kind_is_known_value(ret_kind)
    if dst_char != ret_char and dst_known and ret_known then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "call to '" + p.name + "' in function '" + fn.xname + "' returns kind "
            + stage1_emit_llvm_kind_text(ret_kind) + " but destination slot "
            + string(p.dst) + " has kind " + stage1_emit_llvm_kind_text(dst_kind))
    }
    let mutable callee_may_alloc = false
    if callee_index >= 0 and callee_index < mod_st.fn_may_alloc.length() then {
        callee_may_alloc = mod_st.fn_may_alloc[callee_index]
    }
    if callee_may_alloc and not stage1_emit_llvm_func_is_noreturn(callee) then {
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
    }
    if not dst_float and p.args.length() == 1 and stage1_emit_llvm_func_is_bytes_from_string_wrapper(callee) then {
        if stage1_emit_llvm_bytes_from_string_can_adopt(fn, instr_index, p.args[0]) then {
            let av = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
            let ap = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(ap)
            out.append(" = inttoptr i64 ")
            out.append(av)
            out.append(" to ptr\n")
            let rp = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(rp)
            out.append(" = call ptr @x_legacy_bytes_from_string_opt(ptr ")
            out.append(ap)
            out.append(")\n")
            if callee_may_alloc and not stage1_emit_llvm_func_is_noreturn(callee) then {
                stage1_emit_llvm_gc_end_roots(out, st, mod_st)
            }
            let ri = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(ri)
            out.append(" = ptrtoint ptr ")
            out.append(rp)
            out.append(" to i64\n")
            stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
            st.slot_is_string[p.dst] = false
            st.slot_list_is_string[p.dst] = false
            st.slot_iter_string[p.dst] = false
            st.slot_is_map[p.dst] = false
            st.slot_is_builder[p.dst] = false
            st.slot_maybe_string[p.dst] = false
            st.slot_is_thrown[p.dst] = false
            st.slot_is_string[p.dst] = false
            return
        }
    }
    let mutable arg_text = ""
    j = 0
    while j < p.args.length() {
        let ak = stage1_emit_llvm_slot_kind_at(fn, p.args[j])
        let pk = stage1_emit_llvm_slot_kind_at(callee, callee.xparams[j])
        let af = stage1_emit_llvm_kind_is_float(ak)
        let pf = stage1_emit_llvm_kind_is_float(pk)
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.args[j])
        let mutable cvt = v
        if pf and not af then {
            let t = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(t)
            if stage1_emit_llvm_kind_is_int(ak) or stage1_emit_llvm_kind_is_bool(ak) or stage1_emit_llvm_kind_is_char(ak) then {
                out.append(" = sitofp i64 ")
                out.append(v)
                out.append(" to double\n")
            } else {
                out.append(" = bitcast i64 ")
                out.append(v)
                out.append(" to double\n")
            }
            cvt = t
        } else if af and not pf then {
            let t = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(t)
            out.append(" = bitcast double ")
            out.append(v)
            out.append(" to i64\n")
            cvt = t
        }
        if j > 0 then {
            arg_text = arg_text + ", "
        }
        arg_text = arg_text + stage1_emit_llvm_slot_llvm_type(callee, callee.xparams[j]) + " " + cvt
        j += 1
    }
    let t = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(t)
    out.append(" = call ")
    out.append(stage1_emit_llvm_ret_llvm_type(callee))
    out.append(" @x_fn_")
    out.append(string(callee_index))
    out.append("(")
    out.append(arg_text)
    out.append(")\n")
    if ret_float and not dst_float then {
        let b = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(b)
        out.append(" = bitcast double ")
        out.append(t)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, b)
    } else if not ret_float and dst_float then {
        let b = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(b)
        out.append(" = bitcast i64 ")
        out.append(t)
        out.append(" to double\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, b)
    } else {
        stage1_emit_llvm_emit_store(out, fn, p.dst, t)
    }
    if callee_may_alloc and not stage1_emit_llvm_func_is_noreturn(callee) then {
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
    }
    let mutable argv: [Stage1EmitLlvmStringFormula] = []
    let mutable argl: [Stage1EmitLlvmStringFormula] = []
    let mutable sj = 0
    while sj < p.args.length() {
        let av = stage1_emit_llvm_slot_is_string(st.slot_is_string, p.args[sj])
        let al = stage1_emit_llvm_slot_is_string(st.slot_list_is_string, p.args[sj])
        if av then {
            argv.push(stage1_emit_llvm_string_formula_const())
        } else {
            argv.push(stage1_emit_llvm_string_formula_zero())
        }
        if al then {
            argl.push(stage1_emit_llvm_string_formula_const())
        } else {
            argl.push(stage1_emit_llvm_string_formula_zero())
        }
        sj += 1
    }
    let result_formula = stage1_emit_llvm_string_formula_apply(
        st.string_info.lsi_summaries[callee_index].ssm_ret, argv, argl)
    let mutable call_result_string = stage1_emit_llvm_string_formula_may(result_formula)
    if stage1_emit_llvm_kind_is_known_value(stage1_emit_llvm_slot_kind_at(fn, p.dst)) or stage1_emit_llvm_kind_is_known_value(callee.xret_kind) then {
        call_result_string = false
    }
    st.slot_is_string[p.dst] = call_result_string
    st.slot_list_is_string[p.dst] = false
    st.slot_iter_string[p.dst] = false
    let mutable call_ret_map = false
    if callee_index < st.map_info.lmi_summaries.length() then {
        call_ret_map = st.map_info.lmi_summaries[callee_index].msm_ret
    }
    st.slot_is_map[p.dst] = call_ret_map
}

function stage1_emit_llvm_func_is_bytes_from_string_wrapper(callee: Stage1XirFunc) -> boolean {
    if callee.xparams.length() != 1 then { return false }
    let body = callee.xbody
    let mutable found_builtin = false
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_builtin(payload: p) => {
                if p.name == "_runtime_bytes_from_string" and p.args.length() == 1 then {
                    found_builtin = true
                } else {
                    return false
                }
            }
            Stage1XirInstr.i_call(payload: _p) => { return false }
            Stage1XirInstr.i_call_closure(payload: _p) => { return false }
            Stage1XirInstr.i_method_call(payload: _p) => { return false }
            _ => { }
        }
        i += 1
    }
    return found_builtin
}

function stage1_emit_llvm_slice_can_move(fn: Stage1XirFunc, instr_index: integer, base: integer) -> boolean {
    let body = fn.xbody
    if base < 0 or instr_index < 0 or instr_index >= body.length() then { return false }
    let mutable pi = 0
    while pi < fn.xparams.length() {
        if fn.xparams[pi] == base then { return false }
        pi += 1
    }
    // base must not be read or rewritten after the slice
    let mutable j = instr_index + 1
    while j < body.length() {
        let ud = stage1_emit_llvm_uses_defs(body[j])
        if stage1_emit_llvm_list_contains_int(ud.uses, base) then { return false }
        if stage1_emit_llvm_list_contains_int(ud.defs, base) then { return false }
        j += 1
    }
    let nslots = fn.xnslots
    let mutable i = 0
    while i <= instr_index {
        let ud = stage1_emit_llvm_uses_defs(body[i])
        let defs_base = stage1_emit_llvm_list_contains_int(ud.defs, base)
        when body[i] is {
            Stage1XirInstr.i_const_string(payload: _p) => { }
            Stage1XirInstr.i_concat_string(payload: _p) => { }
            Stage1XirInstr.i_binary(payload: p) => {
                if defs_base and p.op != "+" then { return false }
            }
            Stage1XirInstr.i_move(payload: m) => {
                if m.src == base and m.dst != base then { return false }
                if m.dst == base and m.src != base then {
                    let mutable inparams = false
                    let mutable ppi = 0
                    while ppi < fn.xparams.length() {
                        if fn.xparams[ppi] == m.src then { inparams = true }
                        ppi += 1
                    }
                    if inparams then { return false }
                    let mutable bj = 0
                    while bj < body.length() {
                        if bj != i then {
                            let ud2 = stage1_emit_llvm_uses_defs(body[bj])
                            if stage1_emit_llvm_list_contains_int(ud2.uses, m.src) then { return false }
                        }
                        bj += 1
                    }
                    let mutable saw_def = false
                    bj = 0
                    while bj < body.length() {
                        let ud3 = stage1_emit_llvm_uses_defs(body[bj])
                        if stage1_emit_llvm_list_contains_int(ud3.defs, m.src) then {
                            saw_def = true
                            when body[bj] is {
                                Stage1XirInstr.i_const_string(payload: _p) => { }
                                Stage1XirInstr.i_concat_string(payload: _p) => { }
                                Stage1XirInstr.i_binary(payload: p) => {
                                    if p.op != "+" then { return false }
                                }
                                _ => { return false }
                            }
                        }
                        bj += 1
                    }
                    if not saw_def then { return false }
                }
            }
            Stage1XirInstr.i_slice_get(payload: p) => {
                if i != instr_index then {
                    if p.obj == base then { return false }
                    when p.start is {
                        Stage1XirSliceStart.start_slot(slot: ss) => { if ss == base then { return false } }
                        Stage1XirSliceStart.start_none => { }
                    }
                    when p.stop is {
                        Stage1XirSliceStop.stop_until(slot: ss) => { if ss == base then { return false } }
                        Stage1XirSliceStop.stop_through(slot: ss) => { if ss == base then { return false } }
                        Stage1XirSliceStop.stop_none => { }
                    }
                } else {
                    when p.start is {
                        Stage1XirSliceStart.start_slot(slot: ss) => { if ss == base then { return false } }
                        Stage1XirSliceStart.start_none => { }
                    }
                    when p.stop is {
                        Stage1XirSliceStop.stop_until(slot: ss) => { if ss == base then { return false } }
                        Stage1XirSliceStop.stop_through(slot: ss) => { if ss == base then { return false } }
                        Stage1XirSliceStop.stop_none => { }
                    }
                }
            }
            Stage1XirInstr.i_label(label: _l) => { }
            Stage1XirInstr.i_jump(label: _l) => { }
            Stage1XirInstr.i_jump_if_false(payload: _p) => { }
            Stage1XirInstr.i_jump_if_true(payload: _p) => { }
            Stage1XirInstr.i_jump_if_throw(label: _l) => { }
            Stage1XirInstr.i_nop => { }
            Stage1XirInstr.i_rethrow => { }
            Stage1XirInstr.i_return(value: _v) => { }
            Stage1XirInstr.i_const_int(payload: _p) => { }
            Stage1XirInstr.i_const_bool(payload: _p) => { }
            Stage1XirInstr.i_const_char(payload: _p) => { }
            Stage1XirInstr.i_const_float_bits(payload: _p) => { }
            Stage1XirInstr.i_const_unit(dst: _d) => { }
            Stage1XirInstr.i_const_none(dst: _d) => { }
            Stage1XirInstr.i_unary(payload: _p) => { }
            _ => {
                if stage1_emit_llvm_list_contains_int(ud.uses, base) then { return false }
                if defs_base then { return false }
            }
        }
        i += 1
    }
    return true
}

// Conservative local copy-elision check for `_runtime_bytes_from_string`:
// when the argument is the result of an immediately preceding string slice
// and both the slice result and its source slot are provably dead after this
// call (and the source never escaped), the runtime may adopt the external
// string buffer as the mutable Bytes storage instead of copying it.
function stage1_emit_llvm_bytes_from_string_can_adopt(
    fn: Stage1XirFunc,
    instr_index: integer,
    arg_slot: integer) -> boolean {
    let body = fn.xbody
    if instr_index <= 0 or instr_index >= body.length() or arg_slot < 0 then { return false }
    let mutable base = -1
    when body[instr_index - 1] is {
        Stage1XirInstr.i_slice_get(payload: sp) => {
            if sp.dst == arg_slot then { base = sp.obj }
        }
        _ => { }
    }
    if base < 0 then { return false }
    // base must not be a function parameter
    let mutable pi = 0
    while pi < fn.xparams.length() {
        if fn.xparams[pi] == base then { return false }
        pi += 1
    }
    // post-call instructions may only propagate the call result and return
    let mutable tainted: [boolean] = []
    let mutable si = 0
    while si < fn.xnslots {
        tainted.push(false)
        si += 1
    }
    let mut_dst = stage1_emit_llvm_instr_dst_slot(body[instr_index])
    when mut_dst is {
        Option.some(value: d) => { if d >= 0 and d < fn.xnslots then { tainted[d] = true } else { return false } }
        Option.none => { return false }
    }
    let mutable j = instr_index + 1
    while j < body.length() {
        when body[j] is {
            Stage1XirInstr.i_jump_if_throw(label: _l) => { }
            Stage1XirInstr.i_label(label: _l) => { }
            Stage1XirInstr.i_nop => { }
            Stage1XirInstr.i_rethrow => { }
            Stage1XirInstr.i_return(value: rv) => {
                when rv is {
                    Option.some(value: slot) => { if slot < 0 or slot >= fn.xnslots or not tainted[slot] then { return false } }
                    Option.none => { }
                }
            }
            Stage1XirInstr.i_move(payload: m) => {
                if m.src < 0 or m.src >= fn.xnslots or not tainted[m.src] then { return false }
                if m.dst >= 0 and m.dst < fn.xnslots then { tainted[m.dst] = true } else { return false }
            }
            _ => { return false }
        }
        j += 1
    }
    // base must not escape/alias other live slots or be stored into aggregates
    let mutable bi = 0
    while bi < body.length() {
        when body[bi] is {
            Stage1XirInstr.i_move(payload: m) => {
                if m.src == base and m.dst != base then { return false }
            }
            Stage1XirInstr.i_binary(payload: _p) => { }
            Stage1XirInstr.i_const_string(payload: p) => {
                if p.dst == base then { } else { }
            }
            Stage1XirInstr.i_label(label: _l) => { }
            Stage1XirInstr.i_jump(label: _l) => { }
            Stage1XirInstr.i_jump_if_false(payload: p) => {
                if p.src == base then { return false }
            }
            Stage1XirInstr.i_jump_if_true(payload: p) => {
                if p.src == base then { return false }
            }
            Stage1XirInstr.i_jump_if_throw(label: _l) => { }
            Stage1XirInstr.i_nop => { }
            Stage1XirInstr.i_slice_get(payload: p) => {
                if bi != instr_index - 1 then {
                    if p.obj == base then { return false }
                    when p.start is {
                        Stage1XirSliceStart.start_slot(slot: ss) => { if ss == base then { return false } }
                        Stage1XirSliceStart.start_none => { }
                    }
                    when p.stop is {
                        Stage1XirSliceStop.stop_until(slot: ss) => { if ss == base then { return false } }
                        Stage1XirSliceStop.stop_through(slot: ss) => { if ss == base then { return false } }
                        Stage1XirSliceStop.stop_none => { }
                    }
                }
            }
            _ => {
                let ud = stage1_emit_llvm_uses_defs(body[bi])
                if stage1_emit_llvm_list_contains_int(ud.uses, base) then { return false }
            }
        }
        bi += 1
    }
    // The slice result must not be used anywhere else in the function.
    bi = 0
    while bi < body.length() {
        if bi != instr_index and bi != instr_index - 1 then {
            let ud = stage1_emit_llvm_uses_defs(body[bi])
            if stage1_emit_llvm_list_contains_int(ud.uses, arg_slot) then { return false }
        }
        bi += 1
    }
    // Restrict how the source slot is (re)defined: only fresh string values,
    // string concatenation, or moves from single-use temporaries are allowed.
    bi = 0
    while bi < body.length() {
        let udd = stage1_emit_llvm_uses_defs(body[bi])
        let defs_base = stage1_emit_llvm_list_contains_int(udd.defs, base)
        when body[bi] is {
            Stage1XirInstr.i_const_string(payload: _p) => { }
            Stage1XirInstr.i_concat_string(payload: _p) => { }
            Stage1XirInstr.i_binary(payload: p) => {
                if defs_base and p.op != "+" then { return false }
            }
            Stage1XirInstr.i_move(payload: m) => {
                if m.dst == base and m.src != base then {
                    let mutable inparams = false
                    let mutable ppi = 0
                    while ppi < fn.xparams.length() {
                        if fn.xparams[ppi] == m.src then { inparams = true }
                        ppi += 1
                    }
                    if inparams then { return false }
                    let mutable bj = 0
                    while bj < body.length() {
                        if bj != bi then {
                            let ud2 = stage1_emit_llvm_uses_defs(body[bj])
                            if stage1_emit_llvm_list_contains_int(ud2.uses, m.src) then { return false }
                        }
                        bj += 1
                    }
                    let mutable saw_src_def = false
                    bj = 0
                    while bj < body.length() {
                        let ud3 = stage1_emit_llvm_uses_defs(body[bj])
                        if stage1_emit_llvm_list_contains_int(ud3.defs, m.src) then {
                            saw_src_def = true
                            when body[bj] is {
                                Stage1XirInstr.i_const_string(payload: _p) => { }
                                Stage1XirInstr.i_concat_string(payload: _p) => { }
                                Stage1XirInstr.i_binary(payload: p) => {
                                    if p.op != "+" then { return false }
                                }
                                Stage1XirInstr.i_move(payload: mm) => {
                                    if mm.src == m.src and mm.dst == base then { }
                                    else if mm.dst == m.src and mm.src != base then { }
                                    else { }
                                }
                                _ => { return false }
                            }
                        }
                        bj += 1
                    }
                    if not saw_src_def then { return false }
                }
            }
            Stage1XirInstr.i_label(label: _l) => { }
            Stage1XirInstr.i_jump(label: _l) => { }
            Stage1XirInstr.i_jump_if_false(payload: _p) => { }
            Stage1XirInstr.i_jump_if_true(payload: _p) => { }
            Stage1XirInstr.i_jump_if_throw(label: _l) => { }
            Stage1XirInstr.i_nop => { }
            Stage1XirInstr.i_rethrow => { }
            Stage1XirInstr.i_return(value: _v) => { }
            Stage1XirInstr.i_slice_get(payload: _p) => { }
            _ => {
                if defs_base then { return false }
            }
        }
        bi += 1
    }
    return true
}

function stage1_emit_llvm_emit_builtin(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirBuiltin) {
    if p.name == "length" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin length dst")
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index,
                "builtin 'length' expects 1 argument, got " + string(p.args.length())
                + " in function '" + fn.xname + "'")
        }
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[0], "i_builtin length arg 0")
        if stage1_emit_llvm_slot_kind_is_float(fn, p.args[0]) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "builtin 'length' argument slot " + string(p.args[0])
                + " has float kind; expected a string slot in function '" + fn.xname + "'")
        }

        if stage1_emit_llvm_slot_kind_is_float(fn, p.dst) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "builtin 'length' cannot store its result in float slot "
                + string(p.dst) + " in function '" + fn.xname + "'")
        }
        if stage1_emit_llvm_slot_kind_is_char(fn, p.dst) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "builtin 'length' cannot store its result in char slot "
                + string(p.dst) + " in function '" + fn.xname + "'")
        }
        mod_st.uses_string_length = true
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let ptr = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ptr)
        out.append(" = inttoptr i64 ")
        out.append(v)
        out.append(" to ptr\n")
        let r = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(r)
        out.append(" = call i64 @x_native_string_length(ptr ")
        out.append(ptr)
        out.append(")\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, r)
        return
    }
    if p.name == "write_string" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin write_string dst")
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index,
                "builtin 'write_string' expects 1 argument, got " + string(p.args.length())
                + " in function '" + fn.xname + "'")
        }
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[0], "i_builtin write_string arg 0")
        if stage1_emit_llvm_slot_kind_is_float(fn, p.args[0]) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "builtin 'write_string' argument slot " + string(p.args[0])
                + " has float kind; expected a non-float slot in function '" + fn.xname + "'")
        }
        if stage1_emit_llvm_slot_kind_is_float(fn, p.dst) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "builtin 'write_string' cannot store its result in float slot "
                + string(p.dst) + " in function '" + fn.xname + "'")
        }
        mod_st.uses_write_string = true
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let ptr = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ptr)
        out.append(" = inttoptr i64 ")
        out.append(v)
        out.append(" to ptr\n")
        if stage1_emit_llvm_slot_is_string(st.slot_is_builder, p.args[0]) then {
            mod_st.uses_builder = true
            out.append("  call void @x_builder_write(ptr ")
        } else {
            out.append("  call void @x_native_write_string(ptr ")
        }
        out.append(ptr)
        out.append(")\n")
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        return
    }
    if p.name == "sqrt" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin sqrt dst")
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index,
                "builtin 'sqrt' expects 1 argument in function '" + fn.xname + "'")
        }
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[0], "i_builtin sqrt arg 0")
        let ak = stage1_emit_llvm_slot_kind_at(fn, p.args[0])
        let dk = stage1_emit_llvm_slot_kind_at(fn, p.dst)
        mod_st.uses_sqrt = true
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let mutable dv = v
        if stage1_emit_llvm_kind_is_int(ak) then {
            let t = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(t)
            out.append(" = sitofp i64 ")
            out.append(v)
            out.append(" to double\n")
            dv = t
        }
        let r = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(r)
        out.append(" = call double @llvm.sqrt.f64(double ")
        out.append(dv)
        out.append(")\n")
        if stage1_emit_llvm_kind_is_float(dk) then {
            stage1_emit_llvm_emit_store(out, fn, p.dst, r)
        } else {
            let b = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(b)
            out.append(" = bitcast double ")
            out.append(r)
            out.append(" to i64\n")
            stage1_emit_llvm_emit_store(out, fn, p.dst, b)
        }
        return
    }
    if p.name == "format_fixed" or p.name == "strings.fixed" or p.name == "_runtime_format_fixed" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin format_fixed dst")
        if p.args.length() != 2 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index,
                "builtin 'format_fixed' expects 2 arguments in function '" + fn.xname + "'")
        }
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[0], "i_builtin format_fixed arg 0")
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[1], "i_builtin format_fixed arg 1")
        mod_st.uses_format_fixed = true
        mod_st.uses_string_alloc = true
        let ak = stage1_emit_llvm_slot_kind_at(fn, p.args[0])
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let mutable dv = v
        if stage1_emit_llvm_kind_is_int(ak) then {
            let t = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(t)
            out.append(" = sitofp i64 ")
            out.append(v)
            out.append(" to double\n")
            dv = t
        }
        let dg = stage1_emit_llvm_emit_load(out, st, fn, p.args[1])
        let rp = stage1_emit_llvm_fresh_temp(st)
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(rp)
        out.append(" = call ptr @x_format_fixed(double ")
        out.append(dv)
        out.append(", i64 ")
        out.append(dg)
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr ")
        out.append(rp)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if p.name == "new_string_builder" or p.name == "StringBuilder" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin new_string_builder dst")
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        let rp = stage1_emit_llvm_fresh_temp(st)
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(rp)
        out.append(" = call ptr @x_builder_new()\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr ")
        out.append(rp)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if p.name == "argument_integer" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin argument_integer dst")
        if p.args.length() != 2 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index,
                "builtin 'argument_integer' expects 2 arguments in function '" + fn.xname + "'")
        }
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[0], "i_builtin argument_integer arg 0")
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[1], "i_builtin argument_integer arg 1")
        mod_st.uses_argument = true
        let a0 = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let a1 = stage1_emit_llvm_emit_load(out, st, fn, p.args[1])
        let r = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(r)
        out.append(" = call i64 @x_argument_integer(i64 ")
        out.append(a0)
        out.append(", i64 ")
        out.append(a1)
        out.append(")\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, r)
        return
    }
    if p.name == "abs" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin abs dst")
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index,
                "builtin 'abs' expects 1 argument in function '" + fn.xname + "'")
        }
        let ak = stage1_emit_llvm_slot_kind_at(fn, p.args[0])
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        if stage1_emit_llvm_kind_is_float(ak) then {
            let av = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(av)
            out.append(" = call double @llvm.fabs.f64(double ")
            out.append(v)
            out.append(")\n")
            stage1_emit_llvm_emit_store(out, fn, p.dst, av)
        } else {
            let neg = stage1_emit_llvm_emit_icmp_bool(out, st, "slt", v, "0")
            let nv = stage1_emit_llvm_emit_bin_inst(out, st, "sub", "i64", "0", v)
            let sel = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(sel)
            out.append(" = select i1 ")
            out.append(neg)
            out.append(", i64 ")
            out.append(nv)
            out.append(", i64 ")
            out.append(v)
            out.append("\n")
            stage1_emit_llvm_emit_store(out, fn, p.dst, sel)
        }
        return
    }
    if p.name == "exit_program" or p.name == "exit" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin exit dst")
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin 'exit_program' expects 1 argument")
        }
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let t = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(t)
        out.append(" = trunc i64 ")
        out.append(v)
        out.append(" to i32\n")
        out.append("  call void @exit(i32 ")
        out.append(t)
        out.append(")\n")
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        return
    }
    if p.name == "read_stdin_all" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin read_stdin_all dst")
        if p.args.length() != 0 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin 'read_stdin_all' expects 0 arguments")
        }
        mod_st.uses_read_stdin = true
        mod_st.uses_string_alloc = true
        let rp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(rp)
        out.append(" = call ptr @x_read_stdin_all()\n")
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr ")
        out.append(rp)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if p.name == "_runtime_bytes_new" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin bytes_new dst")
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_bytes_new' expects 1 argument")
        }
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[0], "i_builtin bytes_new arg 0")
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        let cap = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let rp = stage1_emit_llvm_fresh_temp(st)
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(rp)
        out.append(" = call ptr @x_legacy_bytes_new(i64 ")
        out.append(cap)
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr ")
        out.append(rp)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if p.name == "_runtime_bytes_from_string" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin bytes_from_string dst")
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_bytes_from_string' expects 1 argument")
        }
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[0], "i_builtin bytes_from_string arg 0")
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let sp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(sp)
        out.append(" = inttoptr i64 ")
        out.append(v)
        out.append(" to ptr\n")
        let rp = stage1_emit_llvm_fresh_temp(st)
        let mutable adopt_name = "x_legacy_bytes_from_string"
        if stage1_emit_llvm_bytes_from_string_can_adopt(fn, instr_index, p.args[0]) then {
            adopt_name = "x_legacy_bytes_from_string_opt"
        }
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(rp)
        out.append(" = call ptr @")
        out.append(adopt_name)
        out.append("(ptr ")
        out.append(sp)
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr ")
        out.append(rp)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if p.name == "_runtime_bytes_length" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin bytes_length dst")
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_bytes_length' expects 1 argument")
        }
        let b = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let bp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(bp)
        out.append(" = inttoptr i64 ")
        out.append(b)
        out.append(" to ptr\n")
        let r = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(r)
        out.append(" = load i64, ptr ")
        out.append(bp)
        out.append(", !tbaa !9010\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, r)
        return
    }
    if p.name == "_runtime_bytes_get" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin bytes_get dst")
        if p.args.length() != 2 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_bytes_get' expects 2 arguments")
        }
        let b = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let idx = stage1_emit_llvm_emit_load(out, st, fn, p.args[1])
        let bp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(bp)
        out.append(" = inttoptr i64 ")
        out.append(b)
        out.append(" to ptr\n")
        let r = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(r)
        out.append(" = call i64 @x_legacy_bytes_get(ptr ")
        out.append(bp)
        out.append(", i64 ")
        out.append(idx)
        out.append(")\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, r)
        return
    }
    if p.name == "_runtime_bytes_set" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin bytes_set dst")
        if p.args.length() != 3 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_bytes_set' expects 3 arguments")
        }
        let b = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let idx = stage1_emit_llvm_emit_load(out, st, fn, p.args[1])
        let val = stage1_emit_llvm_emit_load(out, st, fn, p.args[2])
        let bp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(bp)
        out.append(" = inttoptr i64 ")
        out.append(b)
        out.append(" to ptr\n")
        out.append("  call void @x_legacy_bytes_set(ptr ")
        out.append(bp)
        out.append(", i64 ")
        out.append(idx)
        out.append(", i64 ")
        out.append(val)
        out.append(")\n")
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        return
    }
    if p.name == "_runtime_bytes_copy" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin bytes_copy dst")
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_bytes_copy' expects 1 argument")
        }
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        let b = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let bp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(bp)
        out.append(" = inttoptr i64 ")
        out.append(b)
        out.append(" to ptr\n")
        let rp = stage1_emit_llvm_fresh_temp(st)
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(rp)
        out.append(" = call ptr @x_legacy_bytes_copy(ptr ")
        out.append(bp)
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr ")
        out.append(rp)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if p.name == "_runtime_bytes_clear" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin bytes_clear dst")
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_bytes_clear' expects 1 argument")
        }
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        let b = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let bp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(bp)
        out.append(" = inttoptr i64 ")
        out.append(b)
        out.append(" to ptr\n")
        out.append("  call void @x_builder_clear(ptr ")
        out.append(bp)
        out.append(")\n")
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        return
    }
    if p.name == "_runtime_bytes_slice" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin bytes_slice dst")
        if p.args.length() != 3 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_bytes_slice' expects 3 arguments")
        }
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        let b = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let stv = stage1_emit_llvm_emit_load(out, st, fn, p.args[1])
        let env = stage1_emit_llvm_emit_load(out, st, fn, p.args[2])
        let bp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(bp)
        out.append(" = inttoptr i64 ")
        out.append(b)
        out.append(" to ptr\n")
        let rp = stage1_emit_llvm_fresh_temp(st)
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(rp)
        out.append(" = call ptr @x_legacy_bytes_slice(ptr ")
        out.append(bp)
        out.append(", i64 ")
        out.append(stv)
        out.append(", i64 ")
        out.append(env)
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr ")
        out.append(rp)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if p.name == "_runtime_bytes_append_byte" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin bytes_append_byte dst")
        if p.args.length() != 2 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_bytes_append_byte' expects 2 arguments")
        }
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        let b = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let val = stage1_emit_llvm_emit_load(out, st, fn, p.args[1])
        let bp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(bp)
        out.append(" = inttoptr i64 ")
        out.append(b)
        out.append(" to ptr\n")
        out.append("  call void @x_builder_append_byte(ptr ")
        out.append(bp)
        out.append(", i64 ")
        out.append(val)
        out.append(")\n")
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        return
    }
    if p.name == "_runtime_bytes_append_bytes" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin bytes_append_bytes dst")
        if p.args.length() != 2 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_bytes_append_bytes' expects 2 arguments")
        }
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        let b = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let o = stage1_emit_llvm_emit_load(out, st, fn, p.args[1])
        let bp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(bp)
        out.append(" = inttoptr i64 ")
        out.append(b)
        out.append(" to ptr\n")
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(o)
        out.append(" to ptr\n")
        out.append("  call void @x_legacy_bytes_append_bytes(ptr ")
        out.append(bp)
        out.append(", ptr ")
        out.append(op)
        out.append(")\n")
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        return
    }
    if p.name == "_runtime_bytes_append_string" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin bytes_append_string dst")
        if p.args.length() != 2 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_bytes_append_string' expects 2 arguments")
        }
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        let b = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let s = stage1_emit_llvm_emit_load(out, st, fn, p.args[1])
        let bp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(bp)
        out.append(" = inttoptr i64 ")
        out.append(b)
        out.append(" to ptr\n")
        let sp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(sp)
        out.append(" = inttoptr i64 ")
        out.append(s)
        out.append(" to ptr\n")
        out.append("  call void @x_legacy_bytes_append_string(ptr ")
        out.append(bp)
        out.append(", ptr ")
        out.append(sp)
        out.append(")\n")
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        return
    }
    if p.name == "_runtime_bytes_to_string" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin bytes_to_string dst")
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_bytes_to_string' expects 1 argument")
        }
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        mod_st.uses_string_alloc = true
        let b = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let bp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(bp)
        out.append(" = inttoptr i64 ")
        out.append(b)
        out.append(" to ptr\n")
        let rp = stage1_emit_llvm_fresh_temp(st)
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(rp)
        out.append(" = call ptr @x_legacy_bytes_to_string_checked(ptr ")
        out.append(bp)
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr ")
        out.append(rp)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if p.name == "_runtime_os_environment" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin os_environment dst")
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_os_environment' expects 1 argument")
        }
        mod_st.uses_string_alloc = true
        mod_st.uses_record_alloc = true
        let k = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let kp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(kp)
        out.append(" = inttoptr i64 ")
        out.append(k)
        out.append(" to ptr\n")
        let r = stage1_emit_llvm_fresh_temp(st)
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(r)
        out.append(" = call i64 @x_legacy_os_environment(ptr ")
        out.append(kp)
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        stage1_emit_llvm_emit_store(out, fn, p.dst, r)
        return
    }
    if p.name == "_runtime_fs_read_all" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin fs_read_all dst")
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_fs_read_all' expects 1 argument")
        }
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        mod_st.uses_string_alloc = true
        mod_st.uses_record_alloc = true
        let path = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let pp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(pp)
        out.append(" = inttoptr i64 ")
        out.append(path)
        out.append(" to ptr\n")
        let r = stage1_emit_llvm_fresh_temp(st)
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(r)
        out.append(" = call i64 @x_legacy_fs_read_all(ptr ")
        out.append(pp)
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        stage1_emit_llvm_emit_store(out, fn, p.dst, r)
        return
    }
    if p.name == "_runtime_io_flush" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin io_flush dst")
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_io_flush' expects 1 argument")
        }
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[0], "i_builtin io_flush arg 0")
        mod_st.uses_rt_tuple = true
        mod_st.uses_write_string = true
        let h = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let is3 = stage1_emit_llvm_emit_icmp_bool(out, st, "eq", h, "3")
        let idx = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(idx)
        out.append(" = select i1 ")
        out.append(is3)
        out.append(", i32 2, i32 1\n")
        let fp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(fp)
        out.append(" = call ptr @__acrt_iob_func(i32 ")
        out.append(idx)
        out.append(")\n")
        let fr = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(fr)
        out.append(" = call i32 @fflush(ptr ")
        out.append(fp)
        out.append(")\n")
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr @x_rt_ok_tuple to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if p.name == "_runtime_io_write" then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin io_write dst")
        if p.args.length() != 2 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "builtin '_runtime_io_write' expects 2 arguments")
        }
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[0], "i_builtin io_write arg 0")
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[1], "i_builtin io_write arg 1")
        mod_st.uses_rt_tuple = true
        mod_st.uses_write_string = true
        let h = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        let dv = stage1_emit_llvm_emit_load(out, st, fn, p.args[1])
        let dp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(dp)
        out.append(" = inttoptr i64 ")
        out.append(dv)
        out.append(" to ptr\n")
        let len = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(len)
        out.append(" = load i64, ptr ")
        out.append(dp)
        out.append(", !tbaa !9010\n")
        let data = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(data)
        out.append(" = call ptr @x_str_data(ptr ")
        out.append(dp)
        out.append(")\n")
        let is3 = stage1_emit_llvm_emit_icmp_bool(out, st, "eq", h, "3")
        let idx = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(idx)
        out.append(" = select i1 ")
        out.append(is3)
        out.append(", i32 2, i32 1\n")
        let fp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(fp)
        out.append(" = call ptr @__acrt_iob_func(i32 ")
        out.append(idx)
        out.append(")\n")
        let wr = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(wr)
        out.append(" = call i64 @fwrite(ptr ")
        out.append(data)
        out.append(", i64 1, i64 ")
        out.append(len)
        out.append(", ptr ")
        out.append(fp)
        out.append(")\n")
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr @x_rt_ok_tuple to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if p.name != "print" then {
        // Runtime primitive fallback: imported stdlib error paths may mention
        // platform primitives in functions that are never called.  Keep the
        // LLVM module valid by returning a zero value in the destination slot
        // instead of rejecting the whole program.
        let sk = stage1_emit_llvm_slot_kind_at(fn, p.dst)
        if stage1_emit_llvm_kind_is_float(sk) then {
            stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0x0000000000000000")
        } else {
            stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        }
        return
    }
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_builtin print dst")
    if p.args.length() != 1 then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
            fn.xname, fn_index, instr_index,
            "builtin 'print' expects 1 argument, got " + string(p.args.length())
            + " in function '" + fn.xname + "'")
    }
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[0], "i_builtin print arg 0")
    if stage1_emit_llvm_slot_kind_is_float(fn, p.args[0]) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "builtin 'print' argument slot " + string(p.args[0])
            + " has float kind; expected a non-float slot in function '" + fn.xname + "'")
    }
    if stage1_emit_llvm_slot_kind_is_float(fn, p.dst) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "builtin 'print' cannot store its result in float slot "
            + string(p.dst) + " in function '" + fn.xname + "'")
    }
    stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
    let ptr = stage1_emit_llvm_value_to_string_ptr(out, st, mod_st, fn, p.args[0])
    stage1_emit_llvm_gc_end_roots(out, st, mod_st)
    out.append("  call void @x_native_print_string(ptr ")
    out.append(ptr)
    out.append(")\n")
    stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
}

function stage1_emit_llvm_emit_concat_string(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirConcatString) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_concat_string dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.left, "i_concat_string left")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.right, "i_concat_string right")
    if stage1_emit_llvm_slot_kind_is_float(fn, p.left) or stage1_emit_llvm_slot_kind_is_float(fn, p.right) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "instruction i_concat_string requires non-float operands in function '" + fn.xname + "'")
    }
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    if stage1_emit_llvm_kind_is_float(dst_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "instruction i_concat_string cannot store its result in float slot t" + string(p.dst)
            + " in function '" + fn.xname + "'")
    }
    if stage1_emit_llvm_kind_is_known_value(dst_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "instruction i_concat_string cannot store its result in non-string slot t"
            + string(p.dst) + " (kind " + stage1_emit_llvm_kind_text(dst_kind)
            + ") in function '" + fn.xname + "'")
    }
    mod_st.uses_string_concat = true
    mod_st.uses_string_alloc = true
    let a = stage1_emit_llvm_emit_load(out, st, fn, p.left)
    let b = stage1_emit_llvm_emit_load(out, st, fn, p.right)
    let pa = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(pa)
    out.append(" = inttoptr i64 ")
    out.append(a)
    out.append(" to ptr\n")
    let pb = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(pb)
    out.append(" = inttoptr i64 ")
    out.append(b)
    out.append(" to ptr\n")
    let rp = stage1_emit_llvm_fresh_temp(st)
    stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
    out.append("  ")
    out.append(rp)
    out.append(" = call ptr @x_native_string_concat(ptr ")
    out.append(pa)
    out.append(", ptr ")
    out.append(pb)
    out.append(")\n")
    stage1_emit_llvm_gc_end_roots(out, st, mod_st)
    let ri = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(ri)
    out.append(" = ptrtoint ptr ")
    out.append(rp)
    out.append(" to i64\n")
    stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
}

function stage1_emit_llvm_emit_slice_get(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirSliceGet) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_slice_get dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.obj, "i_slice_get obj")
    if not stage1_emit_llvm_slot_is_string(st.slot_is_string, p.obj) then {
        let mutable lstart = -1
        when p.start is {
            Stage1XirSliceStart.start_none => { }
            Stage1XirSliceStart.start_slot(slot: s) => { lstart = s }
        }
        let mutable lstop = -1
        let mutable lkind = 0
        when p.stop is {
            Stage1XirSliceStop.stop_none => { }
            Stage1XirSliceStop.stop_until(slot: s) => { lstop = s; lkind = 1 }
            Stage1XirSliceStop.stop_through(slot: s) => { lstop = s; lkind = 2 }
        }
        if lstart >= 0 then { stage1_emit_llvm_check_slot(fn, fn_index, instr_index, lstart, "i_slice_get start") }
        if lstop >= 0 then { stage1_emit_llvm_check_slot(fn, fn_index, instr_index, lstop, "i_slice_get stop") }
        let ldst = stage1_emit_llvm_slot_kind_at(fn, p.dst)
        if stage1_emit_llvm_kind_is_float(ldst) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "list slice destination slot has float kind in function '" + fn.xname + "'")
        }
        mod_st.uses_list = true
        mod_st.uses_realloc = true
        let ov = stage1_emit_llvm_emit_load(out, st, fn, p.obj)
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(ov)
        out.append(" to ptr\n")
        let mutable lsv = "0"
        if lstart >= 0 then { lsv = stage1_emit_llvm_emit_load(out, st, fn, lstart) }
        let mutable lev = "0"
        if lstop >= 0 then { lev = stage1_emit_llvm_emit_load(out, st, fn, lstop) }
        let lrp = stage1_emit_llvm_fresh_temp(st)
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(lrp)
        out.append(" = call ptr @x_list_slice(ptr ")
        out.append(op)
        out.append(", i64 ")
        out.append(lsv)
        out.append(", i64 ")
        out.append(lev)
        out.append(", i64 ")
        out.append(string(lkind))
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        let lri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(lri)
        out.append(" = ptrtoint ptr ")
        out.append(lrp)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, lri)
        return
    }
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
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, start_slot, "i_slice_get start")
        if stage1_emit_llvm_slot_is_string(st.slot_is_string, start_slot) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "instruction i_slice_get requires an integer start (slot t" + string(start_slot)
                + " is a string) in function '" + fn.xname + "'")
        }
        let start_kind = stage1_emit_llvm_slot_kind_at(fn, start_slot)
        if stage1_emit_llvm_kind_is_float(start_kind) or not (stage1_emit_llvm_kind_is_unknown(start_kind) or stage1_emit_llvm_kind_is_int(start_kind)) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "instruction i_slice_get requires an integer start (slot t" + string(start_slot)
                + " is not an integer) in function '" + fn.xname + "'")
        }
    }
    if stop_slot >= 0 then {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, stop_slot, "i_slice_get stop")
        if stage1_emit_llvm_slot_is_string(st.slot_is_string, stop_slot) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "instruction i_slice_get requires an integer slice end (slot t" + string(stop_slot)
                + " is a string) in function '" + fn.xname + "'")
        }
        let stop_kind_slot = stage1_emit_llvm_slot_kind_at(fn, stop_slot)
        if stage1_emit_llvm_kind_is_float(stop_kind_slot) or not (stage1_emit_llvm_kind_is_unknown(stop_kind_slot) or stage1_emit_llvm_kind_is_int(stop_kind_slot)) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "instruction i_slice_get requires an integer slice end (slot t" + string(stop_slot)
                + " is not an integer) in function '" + fn.xname + "'")
        }
    }
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    if stage1_emit_llvm_kind_is_float(dst_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "instruction i_slice_get cannot store its result in float slot t" + string(p.dst)
            + " in function '" + fn.xname + "'")
    }
    if stage1_emit_llvm_kind_is_known_value(dst_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "instruction i_slice_get cannot store its result in non-string slot t"
            + string(p.dst) + " (kind " + stage1_emit_llvm_kind_text(dst_kind)
            + ") in function '" + fn.xname + "'")
    }
    mod_st.uses_string_slice = true
    mod_st.uses_string_offset = true
    mod_st.uses_string_alloc = true
    let obj_v = stage1_emit_llvm_emit_load(out, st, fn, p.obj)
    let obj_ptr = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(obj_ptr)
    out.append(" = inttoptr i64 ")
    out.append(obj_v)
    out.append(" to ptr\n")
    let mutable start_v = "0"
    if start_slot >= 0 then {
        start_v = stage1_emit_llvm_emit_load(out, st, fn, start_slot)
    }
    let mutable stop_v = "0"
    if stop_slot >= 0 then {
        stop_v = stage1_emit_llvm_emit_load(out, st, fn, stop_slot)
    }
    let rp = stage1_emit_llvm_fresh_temp(st)
    let mutable slice_fn = "x_native_string_slice"
    if stage1_emit_llvm_slice_can_move(fn, instr_index, p.obj) then {
        slice_fn = "x_native_string_slice_opt"
    }
    stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
    out.append("  ")
    out.append(rp)
    out.append(" = call ptr @")
    out.append(slice_fn)
    out.append("(ptr ")
    out.append(obj_ptr)
    out.append(", i64 ")
    out.append(start_v)
    out.append(", i64 ")
    out.append(stop_v)
    out.append(", i64 ")
    out.append(string(stop_kind))
    out.append(")\n")
    stage1_emit_llvm_gc_end_roots(out, st, mod_st)
    let ri = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(ri)
    out.append(" = ptrtoint ptr ")
    out.append(rp)
    out.append(" to i64\n")
    stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
}

function stage1_emit_llvm_emit_to_string_value(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirToStringValue) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_to_string_value dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.src, "i_to_string_value src")
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    if stage1_emit_llvm_kind_is_float(dst_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "instruction i_to_string_value cannot store its result in float slot t" + string(p.dst)
            + " in function '" + fn.xname + "'")
    }
    if stage1_emit_llvm_kind_is_known_value(dst_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "instruction i_to_string_value cannot store its result in non-string slot t"
            + string(p.dst) + " (kind " + stage1_emit_llvm_kind_text(dst_kind)
            + ") in function '" + fn.xname + "'")
    }
    if stage1_emit_llvm_slot_is_string(st.slot_is_string, p.src) then {
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
        stage1_emit_llvm_emit_store(out, fn, p.dst, v)
        return
    }
    let src_kind = stage1_emit_llvm_slot_kind_at(fn, p.src)
    if stage1_emit_llvm_kind_is_int(src_kind) then {
        mod_st.uses_int_to_string = true
        mod_st.uses_string_alloc = true
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
        let rp = stage1_emit_llvm_fresh_temp(st)
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(rp)
        out.append(" = call ptr @x_native_i64_to_string(i64 ")
        out.append(v)
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr ")
        out.append(rp)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if stage1_emit_llvm_kind_is_bool(src_kind) then {
        mod_st.uses_bool_strings = true
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
        let nz = stage1_emit_llvm_emit_icmp_bool(out, st, "ne", v, "0")
        let tp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(tp)
        out.append(" = getelementptr i8, ptr @x_bool_str_true, i64 8\n")
        let fp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(fp)
        out.append(" = getelementptr i8, ptr @x_bool_str_false, i64 8\n")
        let sel = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(sel)
        out.append(" = select i1 ")
        out.append(nz)
        out.append(", ptr ")
        out.append(tp)
        out.append(", ptr ")
        out.append(fp)
        out.append("\n")
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr ")
        out.append(sel)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if stage1_emit_llvm_kind_is_char(src_kind) then {
        mod_st.uses_char_to_string = true
        mod_st.uses_string_alloc = true
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
        let rp = stage1_emit_llvm_fresh_temp(st)
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(rp)
        out.append(" = call ptr @x_native_char_to_string(i64 ")
        out.append(v)
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr ")
        out.append(rp)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if stage1_emit_llvm_kind_is_float(src_kind) then {
        mod_st.uses_float_to_string = true
        mod_st.uses_string_alloc = true
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
        let rp = stage1_emit_llvm_fresh_temp(st)
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(rp)
        out.append(" = call ptr @x_float_to_string(double ")
        out.append(v)
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr ")
        out.append(rp)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    mod_st.uses_int_to_string = true
    mod_st.uses_string_alloc = true
    let uv = stage1_emit_llvm_emit_load(out, st, fn, p.src)
    let urp = stage1_emit_llvm_fresh_temp(st)
    stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
    out.append("  ")
    out.append(urp)
    out.append(" = call ptr @x_native_i64_to_string(i64 ")
    out.append(uv)
    out.append(")\n")
    stage1_emit_llvm_gc_end_roots(out, st, mod_st)
    let uri = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(uri)
    out.append(" = ptrtoint ptr ")
    out.append(urp)
    out.append(" to i64\n")
    stage1_emit_llvm_emit_store(out, fn, p.dst, uri)
}

function stage1_emit_llvm_tbaa_field_tag(index: integer) -> string {
    if index >= 0 and index < 32 then {
        return string(9200 + index)
    }
    return "9015"
}

function stage1_emit_llvm_tbaa_metadata_text() -> string {
    let mutable out = new_string_builder()
    out.append("!9000 = !{{!\"Simple C/C++ TBAA\"}}\n")
    out.append("!9001 = !{{!\"x_hdr_len\", !9000, i64 0}}\n")
    out.append("!9002 = !{{!\"x_hdr_cap\", !9000, i64 0}}\n")
    out.append("!9003 = !{{!\"x_hdr_ptr\", !9000, i64 0}}\n")
    out.append("!9004 = !{{!\"x_hdr_flag\", !9000, i64 0}}\n")
    out.append("!9005 = !{{!\"x_buf_data\", !9000, i64 0}}\n")
    out.append("!9006 = !{{!\"x_field_generic\", !9000, i64 0}}\n")
    out.append("!9010 = !{{!9001, !9001, i64 0}}\n")
    out.append("!9011 = !{{!9002, !9002, i64 0}}\n")
    out.append("!9012 = !{{!9003, !9003, i64 0}}\n")
    out.append("!9013 = !{{!9004, !9004, i64 0}}\n")
    out.append("!9014 = !{{!9005, !9005, i64 0}}\n")
    out.append("!9015 = !{{!9006, !9006, i64 0}}\n")
    let mutable i = 0
    while i < 32 {
        out.append("!")
        out.append(string(9100 + i))
        out.append(" = !{{!\"x_field_")
        out.append(string(i))
        out.append("\", !9000, i64 0}}\n")
        out.append("!")
        out.append(string(9200 + i))
        out.append(" = !{{!")
        out.append(string(9100 + i))
        out.append(", !")
        out.append(string(9100 + i))
        out.append(", i64 0}}\n")
        i += 1
    }
    return out.to_string()
}

function stage1_emit_llvm_emit_string_get_fast(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    obj_ptr: string,
    idx_v: string) -> string {
    let neg = stage1_emit_llvm_emit_icmp_bool(out, st, "slt", idx_v, "0")
    let len = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(len)
    out.append(" = load i64, ptr ")
    out.append(obj_ptr)
    out.append(", !tbaa !9010\n")
    let ge = stage1_emit_llvm_emit_icmp_bool(out, st, "sge", idx_v, len)
    let bad = stage1_emit_llvm_emit_bool_bin(out, st, "or", neg, ge)
    let check = stage1_emit_llvm_fresh_block(st, "strget.chk")
    let slow = stage1_emit_llvm_fresh_block(st, "strget.slow")
    let direct = stage1_emit_llvm_fresh_block(st, "strget.direct")
    let merge = stage1_emit_llvm_fresh_block(st, "strget.merge")
    out.append("  br i1 ")
    out.append(bad)
    out.append(", label %bb.trap, label %")
    out.append(check)
    out.append("\n")
    out.append(check)
    out.append(":\n")
    let fp = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(fp)
    out.append(" = getelementptr i8, ptr ")
    out.append(obj_ptr)
    out.append(", i64 -8\n")
    let flag = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(flag)
    out.append(" = load i64, ptr ")
    out.append(fp)
    out.append(", !tbaa !9013\n")
    let f1 = stage1_emit_llvm_emit_bin_inst(out, st, "and", "i64", flag, "1")
    let isa = stage1_emit_llvm_emit_icmp_bool(out, st, "ne", f1, "0")
    out.append("  br i1 ")
    out.append(isa)
    out.append(", label %")
    out.append(direct)
    out.append(", label %")
    out.append(slow)
    out.append("\n")
    out.append(direct)
    out.append(":\n")
    let data = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(data)
    out.append(" = call ptr @x_str_data(ptr ")
    out.append(obj_ptr)
    out.append(")\n")
    let ep = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(ep)
    out.append(" = getelementptr i8, ptr ")
    out.append(data)
    out.append(", i64 ")
    out.append(idx_v)
    out.append("\n")
    let b = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(b)
    out.append(" = load i8, ptr ")
    out.append(ep)
    out.append(", !tbaa !9014\n")
    let z = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(z)
    out.append(" = zext i8 ")
    out.append(b)
    out.append(" to i64\n")
    out.append("  br label %")
    out.append(merge)
    out.append("\n")
    out.append(slow)
    out.append(":\n")
    let sv = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(sv)
    out.append(" = call i64 @x_native_string_get(ptr ")
    out.append(obj_ptr)
    out.append(", i64 ")
    out.append(idx_v)
    out.append(")\n")
    out.append("  br label %")
    out.append(merge)
    out.append("\n")
    out.append(merge)
    out.append(":\n")
    let r = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(r)
    out.append(" = phi i64 [ ")
    out.append(z)
    out.append(", %")
    out.append(direct)
    out.append(" ], [ ")
    out.append(sv)
    out.append(", %")
    out.append(slow)
    out.append(" ]\n")
    st.uses_trap = true
    mod_st.uses_string_get = true
    return r
}

function stage1_emit_llvm_emit_builder_append_char_fast(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    bptr: string,
    cp: string) {
    let len = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(len)
    out.append(" = load i64, ptr ")
    out.append(bptr)
    out.append("\n")
    let cap_ptr = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(cap_ptr)
    out.append(" = getelementptr i8, ptr ")
    out.append(bptr)
    out.append(", i64 8\n")
    let cap = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(cap)
    out.append(" = load i64, ptr ")
    out.append(cap_ptr)
    out.append("\n")
    let len1 = stage1_emit_llvm_emit_bin_inst(out, st, "add", "i64", len, "1")
    let room = stage1_emit_llvm_emit_icmp_bool(out, st, "slt", len1, cap)
    let cp0 = stage1_emit_llvm_emit_icmp_bool(out, st, "sge", cp, "0")
    let cp1 = stage1_emit_llvm_emit_icmp_bool(out, st, "slt", cp, "128")
    let isascii = stage1_emit_llvm_emit_bool_bin(out, st, "and", cp0, cp1)
    let fast = stage1_emit_llvm_emit_bool_bin(out, st, "and", room, isascii)
    let flabel = stage1_emit_llvm_fresh_block(st, "bappend.fast")
    let slabel = stage1_emit_llvm_fresh_block(st, "bappend.slow")
    let mlabel = stage1_emit_llvm_fresh_block(st, "bappend.merge")
    out.append("  br i1 ")
    out.append(fast)
    out.append(", label %")
    out.append(flabel)
    out.append(", label %")
    out.append(slabel)
    out.append("\n")
    out.append(flabel)
    out.append(":\n")
    let dptrp = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(dptrp)
    out.append(" = getelementptr i8, ptr ")
    out.append(bptr)
    out.append(", i64 16\n")
    let dptr = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(dptr)
    out.append(" = load ptr, ptr ")
    out.append(dptrp)
    out.append("\n")
    let p = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(p)
    out.append(" = getelementptr i8, ptr ")
    out.append(dptr)
    out.append(", i64 ")
    out.append(len)
    out.append("\n")
    let b = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(b)
    out.append(" = trunc i64 ")
    out.append(cp)
    out.append(" to i8\n")
    out.append("  store i8 ")
    out.append(b)
    out.append(", ptr ")
    out.append(p)
    out.append("\n")
    out.append("  store i64 ")
    out.append(len1)
    out.append(", ptr ")
    out.append(bptr)
    out.append("\n")
    let np = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(np)
    out.append(" = getelementptr i8, ptr ")
    out.append(dptr)
    out.append(", i64 ")
    out.append(len1)
    out.append("\n")
    out.append("  store i8 0, ptr ")
    out.append(np)
    out.append("\n")
    out.append("  br label %")
    out.append(mlabel)
    out.append("\n")
    out.append(slabel)
    out.append(":\n")
    out.append("  call void @x_builder_append_char(ptr ")
    out.append(bptr)
    out.append(", i64 ")
    out.append(cp)
    out.append(")\n")
    out.append("  br label %")
    out.append(mlabel)
    out.append("\n")
    out.append(mlabel)
    out.append(":\n")
}

function stage1_emit_llvm_emit_typed_string_get(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirTypedStringGet) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_typed_string_get dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.obj, "i_typed_string_get obj")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.index, "i_typed_string_get index")
    if not stage1_emit_llvm_slot_is_string(st.slot_is_string, p.obj) then {
        if stage1_emit_llvm_slot_kind_is_float(fn, p.obj) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "instruction i_typed_string_get requires a non-float string slot in function '" + fn.xname + "'")
        }
    }
    if stage1_emit_llvm_slot_is_string(st.slot_is_string, p.index) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "instruction i_typed_string_get requires an integer index (slot t" + string(p.index)
            + " is a string) in function '" + fn.xname + "'")
    }
    let index_kind = stage1_emit_llvm_slot_kind_at(fn, p.index)
    if stage1_emit_llvm_kind_is_float(index_kind) or not (stage1_emit_llvm_kind_is_unknown(index_kind) or stage1_emit_llvm_kind_is_int(index_kind)) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "instruction i_typed_string_get requires an integer index (slot t" + string(p.index)
            + " is not an integer) in function '" + fn.xname + "'")
    }
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    if stage1_emit_llvm_kind_is_float(dst_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "instruction i_typed_string_get cannot store its result in float slot t" + string(p.dst)
            + " in function '" + fn.xname + "'")
    }
    let obj_v = stage1_emit_llvm_emit_load(out, st, fn, p.obj)
    let obj_ptr = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(obj_ptr)
    out.append(" = inttoptr i64 ")
    out.append(obj_v)
    out.append(" to ptr\n")
    let idx_v = stage1_emit_llvm_emit_load(out, st, fn, p.index)
    let r = stage1_emit_llvm_emit_string_get_fast(out, st, mod_st, obj_ptr, idx_v)
    stage1_emit_llvm_emit_store(out, fn, p.dst, r)
}

function stage1_emit_llvm_emit_cond_jump(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    labels: [integer],
    src_slot: integer,
    target_label: integer,
    jump_on_true: boolean,
    next_label: Option<integer>) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, src_slot, "jump condition")
    stage1_emit_llvm_check_label(fn, fn_index, instr_index, labels, target_label, "jump condition")
    if stage1_emit_llvm_slot_kind_is_float(fn, src_slot) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "jump condition slot " + string(src_slot)
            + " has float kind; expected a non-float condition in function '" + fn.xname + "'")
    }
    let v = stage1_emit_llvm_emit_load(out, st, fn, src_slot)
    let cond = stage1_emit_llvm_emit_icmp_bool(out, st, "ne", v, "0")
    let target_name = stage1_emit_llvm_label_name(target_label)
    let mutable fall_name = ""
    let mutable direct_label = false
    when next_label is {
        Option.some(value: nl) => {
            fall_name = stage1_emit_llvm_label_name(nl)
            direct_label = true
        }
        Option.none => {
            fall_name = stage1_emit_llvm_fresh_block(st, "fall")
            direct_label = false
        }
    }
    out.append("  br i1 ")
    out.append(cond)
    if jump_on_true then {
        out.append(", label %")
        out.append(target_name)
        out.append(", label %")
        out.append(fall_name)
    } else {
        out.append(", label %")
        out.append(fall_name)
        out.append(", label %")
        out.append(target_name)
    }
    out.append("\n")
    if not direct_label then {
        out.append(fall_name)
        out.append(":\n")
    }
}

function stage1_emit_llvm_emit_as_type(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirAsType) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_as_type dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.src, "i_as_type src")
    let src_kind = stage1_emit_llvm_slot_kind_at(fn, p.src)
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    let src_float = stage1_emit_llvm_kind_is_float(src_kind)
    let dst_float = stage1_emit_llvm_kind_is_float(dst_kind)
    when p.ty is {
        Stage1XirTypetest.tt_float => {
            if not dst_float then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "as_type to float requires float destination slot " + string(p.dst)
                    + " (kind " + stage1_emit_llvm_kind_text(dst_kind) + ") in function '" + fn.xname + "'")
            }
            if src_float then {
                let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
                stage1_emit_llvm_emit_store(out, fn, p.dst, v)
                return
            }
            if not (stage1_emit_llvm_kind_is_int(src_kind) or stage1_emit_llvm_kind_is_unknown(src_kind)) then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "as_type to float requires int or float source slot " + string(p.src)
                    + " (kind " + stage1_emit_llvm_kind_text(src_kind) + ") in function '" + fn.xname + "'")
            }
            let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
            let r = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(r)
            out.append(" = sitofp i64 ")
            out.append(v)
            out.append(" to double\n")
            stage1_emit_llvm_emit_store(out, fn, p.dst, r)
            return
        }
        Stage1XirTypetest.tt_integer => {
            if not stage1_emit_llvm_kind_is_int(dst_kind) then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "as_type to integer requires integer destination slot " + string(p.dst)
                    + " (kind " + stage1_emit_llvm_kind_text(dst_kind) + ") in function '" + fn.xname + "'")
            }
            if stage1_emit_llvm_kind_is_int(src_kind) then {
                let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
                stage1_emit_llvm_emit_store(out, fn, p.dst, v)
                return
            }
            if stage1_emit_llvm_kind_is_char(src_kind) or stage1_emit_llvm_kind_is_unknown(src_kind) then {
                let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
                stage1_emit_llvm_emit_store(out, fn, p.dst, v)
                return
            }
            if not src_float then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "as_type to integer requires int, char or float source slot " + string(p.src)
                    + " (kind " + stage1_emit_llvm_kind_text(src_kind) + ") in function '" + fn.xname + "'")
            }
            // X float->int: panic unless -2^63 <= d < 2^63, then truncate
            // toward zero.  NaN fails both ordered comparisons and traps.
            let d = stage1_emit_llvm_emit_load(out, st, fn, p.src)
            let ge = stage1_emit_llvm_emit_fcmp_bool(out, st, "oge", d, "0xC3E0000000000000")
            let lt = stage1_emit_llvm_emit_fcmp_bool(out, st, "olt", d, "0x43E0000000000000")
            let ok_cond = stage1_emit_llvm_emit_bool_bin(out, st, "and", ge, lt)
            let ok = stage1_emit_llvm_fresh_block(st, "cvt.ok")
            let merge = stage1_emit_llvm_fresh_block(st, "cvt.merge")
            out.append("  br i1 ")
            out.append(ok_cond)
            out.append(", label %")
            out.append(ok)
            out.append(", label %bb.trap\n")
            out.append(ok)
            out.append(":\n")
            let i = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(i)
            out.append(" = fptosi double ")
            out.append(d)
            out.append(" to i64\n")
            stage1_emit_llvm_emit_store(out, fn, p.dst, i)
            out.append("  br label %")
            out.append(merge)
            out.append("\n")
            out.append(merge)
            out.append(":\n")
            st.uses_trap = true
            return
        }
        Stage1XirTypetest.tt_any => {
            let sk = stage1_emit_llvm_slot_kind_at(fn, p.src)
            let dk = stage1_emit_llvm_slot_kind_at(fn, p.dst)
            if stage1_emit_llvm_kind_is_float(sk) and not stage1_emit_llvm_kind_is_float(dk) then {
                let d = stage1_emit_llvm_emit_load(out, st, fn, p.src)
                let b = stage1_emit_llvm_fresh_temp(st)
                out.append("  ")
                out.append(b)
                out.append(" = bitcast double ")
                out.append(d)
                out.append(" to i64\n")
                stage1_emit_llvm_emit_store(out, fn, p.dst, b)
            } else if not stage1_emit_llvm_kind_is_float(sk) and stage1_emit_llvm_kind_is_float(dk) then {
                let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
                let d = stage1_emit_llvm_fresh_temp(st)
                out.append("  ")
                out.append(d)
                out.append(" = bitcast i64 ")
                out.append(v)
                out.append(" to double\n")
                stage1_emit_llvm_emit_store(out, fn, p.dst, d)
            } else {
                let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
                stage1_emit_llvm_emit_store(out, fn, p.dst, v)
            }
        }
        Stage1XirTypetest.tt_character => {
            if not (stage1_emit_llvm_kind_is_char(src_kind) or stage1_emit_llvm_kind_is_int(src_kind) or stage1_emit_llvm_kind_is_unknown(src_kind)) then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "as_type to character requires char/integer source slot " + string(p.src)
                    + " (kind " + stage1_emit_llvm_kind_text(src_kind) + ") in function '" + fn.xname + "'")
            }
            let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
            stage1_emit_llvm_emit_store(out, fn, p.dst, v)
        }
        Stage1XirTypetest.tt_string => {
            stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
            let sp = stage1_emit_llvm_value_to_string_ptr(out, st, mod_st, fn, p.src)
            stage1_emit_llvm_gc_end_roots(out, st, mod_st)
            let ri = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(ri)
            out.append(" = ptrtoint ptr ")
            out.append(sp)
            out.append(" to i64\n")
            stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        }
        _ => {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_op,
                fn.xname, fn_index, instr_index,
                "as_type target '" + stage1_xir.typetest_text(p.ty)
                + "' is not supported by stage1_emit_llvm in function '" + fn.xname + "'")
        }
    }
}

function stage1_emit_llvm_emit_record_new(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirRecordNew) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_record_new dst")
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    if stage1_emit_llvm_kind_is_float(dst_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_record_new destination slot " + string(p.dst)
            + " has float kind; expected a non-float slot in function '" + fn.xname + "'")
    }
    let ri = stage1_emit_llvm_find_record(prog.records, p.record_id)
    if ri < 0 then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unknown_record,
            fn.xname, fn_index, instr_index,
            "i_record_new references unknown record id " + string(p.record_id)
            + " in function '" + fn.xname + "'")
    }
    let rm = prog.records[ri]
    if p.fields.length() != rm.rm_fields.length() then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_field,
            fn.xname, fn_index, instr_index,
            "i_record_new for record '" + rm.rm_name + "' (#" + string(rm.rm_id)
            + ") provides " + string(p.fields.length()) + " field value(s), expected "
            + string(rm.rm_fields.length()) + " in function '" + fn.xname + "'")
    }
    let mutable j = 0
    while j < p.fields.length() {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.fields[j], "i_record_new field " + string(j))
        j += 1
    }
    mod_st.uses_records = true
    mod_st.uses_record_alloc = true
    let raw = stage1_emit_llvm_fresh_temp(st)
    stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
    out.append("  ")
    out.append(raw)
    out.append(" = call ptr @x_rec_alloc(i64 ")
    out.append(string(p.fields.length()))
    out.append(")\n")
    stage1_emit_llvm_gc_end_roots(out, st, mod_st)
    j = 0
    while j < p.fields.length() {
        let mutable bits = ""
        if stage1_emit_llvm_record_field_is_float(mod_st.record_field_kinds, p.record_id, j) then {
            let d = stage1_emit_llvm_emit_load(out, st, fn, p.fields[j])
            let b = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(b)
            out.append(" = bitcast double ")
            out.append(d)
            out.append(" to i64\n")
            bits = b
        } else {
            bits = stage1_emit_llvm_emit_load(out, st, fn, p.fields[j])
        }
        let gep = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(gep)
        out.append(" = getelementptr i64, ptr ")
        out.append(raw)
        out.append(", i64 ")
        out.append(string(j))
        out.append("\n")
        out.append("  store i64 ")
        out.append(bits)
        out.append(", ptr ")
        out.append(gep)
        out.append(", !tbaa !")
        out.append(stage1_emit_llvm_tbaa_field_tag(j))
        out.append("\n")
        j += 1
    }
    let addr = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(addr)
    out.append(" = ptrtoint ptr ")
    out.append(raw)
    out.append(" to i64\n")
    stage1_emit_llvm_emit_store(out, fn, p.dst, addr)
}

function stage1_emit_llvm_emit_typed_field_get(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirTypedFieldGet) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_typed_field_get dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.obj, "i_typed_field_get obj")
    let obj_kind = stage1_emit_llvm_slot_kind_at(fn, p.obj)
    if stage1_emit_llvm_kind_is_float(obj_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_typed_field_get record object slot " + string(p.obj)
            + " has float kind; expected a record pointer slot in function '" + fn.xname + "'")
    }
    stage1_emit_llvm_require_record_field(prog, fn, fn_index, instr_index,
        p.record_id, p.index, p.name, "i_typed_field_get")
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    let is_float = stage1_emit_llvm_record_field_is_float(mod_st.record_field_kinds, p.record_id, p.index)
    if is_float then {
        if not stage1_emit_llvm_kind_is_float(dst_kind) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "i_typed_field_get for float field '" + p.name + "' requires a float destination slot; slot "
                + string(p.dst) + " has kind " + stage1_emit_llvm_kind_text(dst_kind)
                + " in function '" + fn.xname + "'")
        }
    } else {
        if stage1_emit_llvm_kind_is_float(dst_kind) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "i_typed_field_get for non-float field '" + p.name
                + "' cannot store into float slot " + string(p.dst)
                + " in function '" + fn.xname + "'")
        }
    }
    mod_st.uses_records = true
    let obj_bits = stage1_emit_llvm_emit_load(out, st, fn, p.obj)
    let obj_ptr = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(obj_ptr)
    out.append(" = inttoptr i64 ")
    out.append(obj_bits)
    out.append(" to ptr\n")
    let elem = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(elem)
    out.append(" = getelementptr i64, ptr ")
    out.append(obj_ptr)
    out.append(", i64 ")
    out.append(string(p.index))
    out.append("\n")
    let raw = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(raw)
    out.append(" = load i64, ptr ")
    out.append(elem)
    out.append(", !tbaa !")
    out.append(stage1_emit_llvm_tbaa_field_tag(p.index))
    out.append("\n")
    if is_float then {
        let d = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(d)
        out.append(" = bitcast i64 ")
        out.append(raw)
        out.append(" to double\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, d)
    } else {
        stage1_emit_llvm_emit_store(out, fn, p.dst, raw)
    }
}

function stage1_emit_llvm_emit_typed_field_set(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirTypedFieldSet) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.obj, "i_typed_field_set obj")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.value, "i_typed_field_set value")
    let obj_kind = stage1_emit_llvm_slot_kind_at(fn, p.obj)
    if stage1_emit_llvm_kind_is_float(obj_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_typed_field_set record object slot " + string(p.obj)
            + " has float kind; expected a record pointer slot in function '" + fn.xname + "'")
    }
    stage1_emit_llvm_require_record_field(prog, fn, fn_index, instr_index,
        p.record_id, p.index, p.name, "i_typed_field_set")
    let value_kind = stage1_emit_llvm_slot_kind_at(fn, p.value)
    let is_float = stage1_emit_llvm_record_field_is_float(mod_st.record_field_kinds, p.record_id, p.index)
    if is_float then {
        if not stage1_emit_llvm_kind_is_float(value_kind) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "i_typed_field_set for float field '" + p.name + "' requires a float value slot; slot "
                + string(p.value) + " has kind " + stage1_emit_llvm_kind_text(value_kind)
                + " in function '" + fn.xname + "'")
        }
    } else {
        if stage1_emit_llvm_kind_is_float(value_kind) then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "i_typed_field_set for non-float field '" + p.name
                + "' cannot store float slot " + string(p.value)
                + " in function '" + fn.xname + "'")
        }
    }
    mod_st.uses_records = true
    let obj_bits = stage1_emit_llvm_emit_load(out, st, fn, p.obj)
    let obj_ptr = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(obj_ptr)
    out.append(" = inttoptr i64 ")
    out.append(obj_bits)
    out.append(" to ptr\n")
    let elem = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(elem)
    out.append(" = getelementptr i64, ptr ")
    out.append(obj_ptr)
    out.append(", i64 ")
    out.append(string(p.index))
    out.append("\n")
    if is_float then {
        let d = stage1_emit_llvm_emit_load(out, st, fn, p.value)
        let bits = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(bits)
        out.append(" = bitcast double ")
        out.append(d)
        out.append(" to i64\n")
        out.append("  store i64 ")
        out.append(bits)
        out.append(", ptr ")
        out.append(elem)
        out.append(", !tbaa !")
        out.append(stage1_emit_llvm_tbaa_field_tag(p.index))
        out.append("\n")
    } else {
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.value)
        out.append("  store i64 ")
        out.append(v)
        out.append(", ptr ")
        out.append(elem)
        out.append(", !tbaa !")
        out.append(stage1_emit_llvm_tbaa_field_tag(p.index))
        out.append("\n")
    }
}

function stage1_emit_llvm_emit_choice_new(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirChoiceNew) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_choice_new dst")
    if prog.choices.length() == 0 then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_instr,
            fn.xname, fn_index, instr_index,
            "choice construction (i_choice_new) is not supported without choice metadata in function '"
            + fn.xname + "'")
    }
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    if stage1_emit_llvm_kind_is_float(dst_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_choice_new destination slot " + string(p.dst)
            + " has float kind; expected a non-float slot in function '" + fn.xname + "'")
    }
    let cm = stage1_emit_llvm_require_choice(prog, fn, fn_index, instr_index, p.choice_id, "i_choice_new")
    let vm = stage1_emit_llvm_require_variant(cm, fn, fn_index, instr_index, p.variant_id, "i_choice_new")
    if p.fields.length() != vm.vm_fields.length() then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_field,
            fn.xname, fn_index, instr_index,
            "i_choice_new for choice '" + cm.cm_name + "' variant '" + vm.vm_name
            + "' (#" + string(vm.vm_id) + ") provides " + string(p.fields.length())
            + " field value(s), expected " + string(vm.vm_fields.length())
            + " in function '" + fn.xname + "'")
    }
    let mutable j = 0
    while j < p.fields.length() {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.fields[j],
            "i_choice_new field " + string(j))
        j += 1
    }
    mod_st.uses_choices = true
    if p.fields.length() == 0 then {
        let mutable si = -1
        let tag = stage1_emit_llvm_choice_tag(p.choice_id, p.variant_id)
        let mutable k = 0
        while k < mod_st.choice_singletons.length() {
            if mod_st.choice_singletons[k].cs_tag == tag then { si = k }
            k += 1
        }
        if si >= 0 then {
            let addr = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(addr)
            out.append(" = ptrtoint ptr @x_choice_sing_")
            out.append(string(si))
            out.append(" to i64\n")
            stage1_emit_llvm_emit_store(out, fn, p.dst, addr)
            return
        }
    }
    mod_st.uses_record_alloc = true
    let raw = stage1_emit_llvm_fresh_temp(st)
    stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
    out.append("  ")
    out.append(raw)
    out.append(" = call ptr @x_rec_alloc(i64 ")
    out.append(string(p.fields.length() + 1))
    out.append(")\n")
    stage1_emit_llvm_gc_end_roots(out, st, mod_st)
    out.append("  store i64 ")
    out.append(string(stage1_emit_llvm_choice_tag(p.choice_id, p.variant_id)))
    out.append(", ptr ")
    out.append(raw)
    out.append(", !tbaa !9015\n")
    j = 0
    while j < p.fields.length() {
        let mutable bits = ""
        let field_kind = stage1_emit_llvm_slot_kind_at(fn, p.fields[j])
        if stage1_emit_llvm_kind_is_float(field_kind) then {
            let d = stage1_emit_llvm_emit_load(out, st, fn, p.fields[j])
            let b = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(b)
            out.append(" = bitcast double ")
            out.append(d)
            out.append(" to i64\n")
            bits = b
        } else {
            bits = stage1_emit_llvm_emit_load(out, st, fn, p.fields[j])
        }
        let gep = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(gep)
        out.append(" = getelementptr i64, ptr ")
        out.append(raw)
        out.append(", i64 ")
        out.append(string(j + 1))
        out.append("\n")
        out.append("  store i64 ")
        out.append(bits)
        out.append(", ptr ")
        out.append(gep)
        out.append(", !tbaa !")
        out.append(stage1_emit_llvm_tbaa_field_tag(j))
        out.append("\n")
        j += 1
    }
    let addr = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(addr)
    out.append(" = ptrtoint ptr ")
    out.append(raw)
    out.append(" to i64\n")
    stage1_emit_llvm_emit_store(out, fn, p.dst, addr)
}

function stage1_emit_llvm_emit_choice_test(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirChoiceTest) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_choice_test dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.src, "i_choice_test src")
    if prog.choices.length() == 0 then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_instr,
            fn.xname, fn_index, instr_index,
            "choice tests (i_choice_test) are not supported without choice metadata in function '"
            + fn.xname + "'")
    }
    let src_kind = stage1_emit_llvm_slot_kind_at(fn, p.src)
    if stage1_emit_llvm_kind_is_float(src_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_choice_test source slot " + string(p.src)
            + " has float kind; expected a choice pointer slot in function '" + fn.xname + "'")
    }
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    if stage1_emit_llvm_kind_is_float(dst_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_choice_test destination slot " + string(p.dst)
            + " has float kind; expected a non-float boolean slot in function '" + fn.xname + "'")
    }
    if stage1_emit_llvm_kind_is_char(dst_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_choice_test destination slot " + string(p.dst)
            + " has char kind; expected a boolean slot in function '" + fn.xname + "'")
    }
    let cm = stage1_emit_llvm_require_choice(prog, fn, fn_index, instr_index, p.choice_id, "i_choice_test")
    stage1_emit_llvm_require_variant(cm, fn, fn_index, instr_index, p.variant_id, "i_choice_test")
    mod_st.uses_choices = true
    let src_bits = stage1_emit_llvm_emit_load(out, st, fn, p.src)
    let obj_ptr = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(obj_ptr)
    out.append(" = inttoptr i64 ")
    out.append(src_bits)
    out.append(" to ptr\n")
    let tag = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(tag)
    out.append(" = load i64, ptr ")
    out.append(obj_ptr)
    out.append(", !tbaa !9015\n")
    let cmp = stage1_emit_llvm_emit_icmp_bool(out, st, "eq", tag,
        string(stage1_emit_llvm_choice_tag(p.choice_id, p.variant_id)))
    let z = stage1_emit_llvm_emit_zext(out, st, cmp)
    stage1_emit_llvm_emit_store(out, fn, p.dst, z)
}

function stage1_emit_llvm_emit_field_get(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirFieldGet) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_field_get dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.obj, "i_field_get obj")
    let obj_kind = stage1_emit_llvm_slot_kind_at(fn, p.obj)
    if stage1_emit_llvm_kind_is_float(obj_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_field_get object slot " + string(p.obj)
            + " has float kind; expected a choice pointer slot in function '" + fn.xname + "'")
    }
    let sv = stage1_emit_llvm_choice_variant_at(st.choice_track, p.obj)
    if not sv.sv_known then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_instr,
            fn.xname, fn_index, instr_index,
            "untyped field access (i_field_get) is not supported by stage1_emit_llvm unless the object slot is a statically tested choice value in function '"
            + fn.xname + "'")
    }
    let cm = stage1_emit_llvm_require_choice(prog, fn, fn_index, instr_index,
        sv.sv_choice_id, "i_field_get")
    let vm = stage1_emit_llvm_require_variant(cm, fn, fn_index, instr_index,
        sv.sv_variant_id, "i_field_get")
    if p.index < 0 or p.index >= vm.vm_fields.length() then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_field,
            fn.xname, fn_index, instr_index,
            "i_field_get field index " + string(p.index) + " is out of range for choice '"
            + cm.cm_name + "' variant '" + vm.vm_name + "' ("
            + string(vm.vm_fields.length()) + " field(s)) in function '" + fn.xname + "'")
    }
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    let is_float = stage1_emit_llvm_kind_is_float(dst_kind)
    mod_st.uses_choices = true
    let obj_bits = stage1_emit_llvm_emit_load(out, st, fn, p.obj)
    let obj_ptr = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(obj_ptr)
    out.append(" = inttoptr i64 ")
    out.append(obj_bits)
    out.append(" to ptr\n")
    let elem = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(elem)
    out.append(" = getelementptr i64, ptr ")
    out.append(obj_ptr)
    out.append(", i64 ")
    out.append(string(p.index + 1))
    out.append("\n")
    let raw = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(raw)
    out.append(" = load i64, ptr ")
    out.append(elem)
    out.append(", !tbaa !")
    out.append(stage1_emit_llvm_tbaa_field_tag(p.index))
    out.append("\n")
    if is_float then {
        let d = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(d)
        out.append(" = bitcast i64 ")
        out.append(raw)
        out.append(" to double\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, d)
    } else {
        stage1_emit_llvm_emit_store(out, fn, p.dst, raw)
    }
}

function stage1_emit_llvm_emit_get_global(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirGetGlobal) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_get_global dst")
    let gi = stage1_emit_llvm_find_global(prog.globals, p.name)
    if gi < 0 then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unknown_global,
            fn.xname, fn_index, instr_index,
            "i_get_global references unknown global '" + p.name + "' in function '" + fn.xname + "'")
    }
    let gkind = prog.global_kinds[gi]
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    let global_float = stage1_emit_llvm_kind_is_float(gkind)
    let dst_float = stage1_emit_llvm_kind_is_float(dst_kind)
    if global_float != dst_float then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_get_global for global '" + p.name + "' (kind " + stage1_emit_llvm_kind_text(gkind)
            + ") cannot store into slot " + string(p.dst) + " (kind "
            + stage1_emit_llvm_kind_text(dst_kind) + ") in function '" + fn.xname + "'")
    }
    let global_char = stage1_emit_llvm_kind_is_char(gkind)
    let dst_char = stage1_emit_llvm_kind_is_char(dst_kind)
    let global_known = stage1_emit_llvm_kind_is_known_value(gkind)
    let dst_known = stage1_emit_llvm_kind_is_known_value(dst_kind)
    if global_char and dst_known and not dst_char then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_get_global for char global '" + p.name + "' cannot store into non-char slot "
            + string(p.dst) + " (kind " + stage1_emit_llvm_kind_text(dst_kind)
            + ") in function '" + fn.xname + "'")
    }
    if dst_char and global_known and not global_char then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_get_global for non-char global '" + p.name + "' cannot store into char slot "
            + string(p.dst) + " in function '" + fn.xname + "'")
    }
    let mutable ty = "i64"
    if global_float then {
        ty = "double"
    }
    let t = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(t)
    out.append(" = load ")
    out.append(ty)
    out.append(", ptr @x_global_")
    out.append(string(gi))
    out.append("\n")
    stage1_emit_llvm_emit_store(out, fn, p.dst, t)
    let mutable is_str = false
    if gi < st.global_is_string.length() then {
        is_str = st.global_is_string[gi]
    }
    st.slot_is_string[p.dst] = is_str
}

function stage1_emit_llvm_emit_set_global(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirSetGlobal) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.src, "i_set_global src")
    let gi = stage1_emit_llvm_find_global(prog.globals, p.name)
    if gi < 0 then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unknown_global,
            fn.xname, fn_index, instr_index,
            "i_set_global references unknown global '" + p.name + "' in function '" + fn.xname + "'")
    }
    let gkind = prog.global_kinds[gi]
    let src_kind = stage1_emit_llvm_slot_kind_at(fn, p.src)
    let mutable global_is_str = false
    if gi < st.global_is_string.length() then {
        global_is_str = st.global_is_string[gi]
    }
    let src_is_str = stage1_emit_llvm_slot_is_string(st.slot_is_string, p.src)
    if global_is_str then {
        if not src_is_str then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "global '" + p.name + "' requires a string value (slot t" + string(p.src)
                + " is not a string) in function '" + fn.xname + "'")
        }
    } else {
        if src_is_str then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                fn.xname, fn_index, instr_index,
                "global '" + p.name + "' requires a numeric value (slot t" + string(p.src)
                + " is a string) in function '" + fn.xname + "'")
        }
    }
    let global_float = stage1_emit_llvm_kind_is_float(gkind)
    let src_float = stage1_emit_llvm_kind_is_float(src_kind)
    if global_float != src_float then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_set_global for global '" + p.name + "' (kind " + stage1_emit_llvm_kind_text(gkind)
            + ") cannot store slot " + string(p.src) + " (kind "
            + stage1_emit_llvm_kind_text(src_kind) + ") in function '" + fn.xname + "'")
    }
    let global_char = stage1_emit_llvm_kind_is_char(gkind)
    let src_char = stage1_emit_llvm_kind_is_char(src_kind)
    let global_known = stage1_emit_llvm_kind_is_known_value(gkind)
    let src_known = stage1_emit_llvm_kind_is_known_value(src_kind)
    if global_char and src_known and not src_char then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_set_global for char global '" + p.name + "' cannot store non-char slot "
            + string(p.src) + " (kind " + stage1_emit_llvm_kind_text(src_kind)
            + ") in function '" + fn.xname + "'")
    }
    if src_char and global_known and not global_char then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_set_global for non-char global '" + p.name + "' cannot store char slot "
            + string(p.src) + " in function '" + fn.xname + "'")
    }
    let mutable ty = "i64"
    if global_float then {
        ty = "double"
    }
    let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
    out.append("  store ")
    out.append(ty)
    out.append(" ")
    out.append(v)
    out.append(", ptr @x_global_")
    out.append(string(gi))
    out.append("\n")
}

function stage1_emit_llvm_slot_bits_load(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    slot: integer) -> string {
    let sk = stage1_emit_llvm_slot_kind_at(fn, slot)
    if stage1_emit_llvm_kind_is_float(sk) then {
        let d = stage1_emit_llvm_emit_load(out, st, fn, slot)
        let b = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(b)
        out.append(" = bitcast double ")
        out.append(d)
        out.append(" to i64\n")
        return b
    }
    return stage1_emit_llvm_emit_load(out, st, fn, slot)
}

function stage1_emit_llvm_slot_bits_store(
    mutable out: StringBuilder,
    fn: Stage1XirFunc,
    slot: integer,
    bits: string) {
    let sk = stage1_emit_llvm_slot_kind_at(fn, slot)
    if stage1_emit_llvm_kind_is_float(sk) then {
        out.append("  store double ")
        out.append(bits)
        out.append(", ptr %slot")
        out.append(string(slot))
        out.append("\n")
        return
    }
    out.append("  store i64 ")
    out.append(bits)
    out.append(", ptr %slot")
    out.append(string(slot))
    out.append("\n")
}

// Store a double-converted from i64 bits into a float slot (helper used with
// bitcast temp).
function stage1_emit_llvm_bits_to_float_slot(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    slot: integer,
    bits: string) {
    let sk = stage1_emit_llvm_slot_kind_at(fn, slot)
    if stage1_emit_llvm_kind_is_float(sk) then {
        let d = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(d)
        out.append(" = bitcast i64 ")
        out.append(bits)
        out.append(" to double\n")
        stage1_emit_llvm_emit_store(out, fn, slot, d)
        return
    }
    stage1_emit_llvm_emit_store(out, fn, slot, bits)
}

function stage1_emit_llvm_emit_make_map(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirMakeMap) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_make_map dst")
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    if stage1_emit_llvm_kind_is_float(dst_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_make_map destination slot has float kind in function '" + fn.xname + "'")
    }
    let mutable j = 0
    while j < p.entries.length() {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.entries[j].key, "i_make_map key " + string(j))
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.entries[j].value, "i_make_map value " + string(j))
        j += 1
    }
    mod_st.uses_map = true
    mod_st.uses_list = true
    mod_st.uses_realloc = true
    let ptr = stage1_emit_llvm_fresh_temp(st)
    stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
    out.append("  ")
    out.append(ptr)
    out.append(" = call ptr @x_map_new()\n")
    stage1_emit_llvm_gc_end_roots(out, st, mod_st)
    j = 0
    while j < p.entries.length() {
        let kb = stage1_emit_llvm_slot_bits_load(out, st, fn, p.entries[j].key)
        let vb = stage1_emit_llvm_slot_bits_load(out, st, fn, p.entries[j].value)
        out.append("  call void @x_map_set(ptr ")
        out.append(ptr)
        out.append(", i64 ")
        out.append(kb)
        out.append(", i64 ")
        out.append(vb)
        out.append(")\n")
        j += 1
    }
    let i = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(i)
    out.append(" = ptrtoint ptr ")
    out.append(ptr)
    out.append(" to i64\n")
    stage1_emit_llvm_emit_store(out, fn, p.dst, i)
}

function stage1_emit_llvm_emit_iter_new(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirIterNew) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_iter_new dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.src, "i_iter_new src")
    let mutable kind = 0
    if stage1_emit_llvm_slot_is_string(st.slot_is_map, p.src) then {
        kind = 1
        mod_st.uses_map = true
    } else if stage1_emit_llvm_slot_is_string(st.slot_is_string, p.src) then {
        kind = 2
        mod_st.uses_string_length = true
        mod_st.uses_string_get = true
        mod_st.uses_string_offset = true
    } else {
        mod_st.uses_list = true
        mod_st.uses_realloc = true
    }
    mod_st.uses_iter = true
    let sv = stage1_emit_llvm_emit_load(out, st, fn, p.src)
    let sp = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(sp)
    out.append(" = inttoptr i64 ")
    out.append(sv)
    out.append(" to ptr\n")
    let rp = stage1_emit_llvm_fresh_temp(st)
    stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
    out.append("  ")
    out.append(rp)
    out.append(" = call ptr @x_iter_new(ptr ")
    out.append(sp)
    out.append(", i64 ")
    out.append(string(kind))
    out.append(")\n")
    stage1_emit_llvm_gc_end_roots(out, st, mod_st)
    let ri = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(ri)
    out.append(" = ptrtoint ptr ")
    out.append(rp)
    out.append(" to i64\n")
    stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
}

function stage1_emit_llvm_emit_iter_step(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirIterStep) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_iter_step dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.iter, "i_iter_step iter")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.key, "i_iter_step key")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.value, "i_iter_step value")
    mod_st.uses_iter = true
    let iv = stage1_emit_llvm_emit_load(out, st, fn, p.iter)
    let ip = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(ip)
    out.append(" = inttoptr i64 ")
    out.append(iv)
    out.append(" to ptr\n")
    let r = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(r)
    out.append(" = call i64 @x_iter_next(ptr ")
    out.append(ip)
    out.append(")\n")
    stage1_emit_llvm_emit_store(out, fn, p.dst, r)
    let kv = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(kv)
    out.append(" = call i64 @x_iter_key(ptr ")
    out.append(ip)
    out.append(")\n")
    stage1_emit_llvm_bits_to_float_slot(out, st, fn, p.key, kv)
    let vv = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(vv)
    out.append(" = call i64 @x_iter_value(ptr ")
    out.append(ip)
    out.append(")\n")
    stage1_emit_llvm_bits_to_float_slot(out, st, fn, p.value, vv)
}

function stage1_emit_llvm_emit_make_list(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirMakeList) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_make_list dst")
    let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    if stage1_emit_llvm_kind_is_float(dst_kind) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_make_list destination slot has float kind in function '" + fn.xname + "'")
    }
    let mutable j = 0
    while j < p.items.length() {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.items[j], "i_make_list item " + string(j))
        j += 1
    }
    mod_st.uses_list = true
    mod_st.uses_realloc = true
    let mutable cap = 4
    if p.items.length() > cap then { cap = p.items.length() }
    let ptr = stage1_emit_llvm_fresh_temp(st)
    stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
    out.append("  ")
    out.append(ptr)
    out.append(" = call ptr @x_list_new(i64 ")
    out.append(string(cap))
    out.append(")\n")
    stage1_emit_llvm_gc_end_roots(out, st, mod_st)
    j = 0
    while j < p.items.length() {
        let bits = stage1_emit_llvm_slot_bits_load(out, st, fn, p.items[j])
        out.append("  call void @x_list_push(ptr ")
        out.append(ptr)
        out.append(", i64 ")
        out.append(bits)
        out.append(")\n")
        j += 1
    }
    let i = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(i)
    out.append(" = ptrtoint ptr ")
    out.append(ptr)
    out.append(" to i64\n")
    stage1_emit_llvm_emit_store(out, fn, p.dst, i)
}

function stage1_emit_llvm_emit_make_tuple(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirMakeTuple) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_make_tuple dst")
    let mutable j = 0
    while j < p.items.length() {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.items[j], "i_make_tuple item " + string(j))
        j += 1
    }
    mod_st.uses_record_alloc = true
    let ptr = stage1_emit_llvm_fresh_temp(st)
    stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
    out.append("  ")
    out.append(ptr)
    out.append(" = call ptr @x_rec_alloc(i64 ")
    out.append(string(p.items.length()))
    out.append(")\n")
    stage1_emit_llvm_gc_end_roots(out, st, mod_st)
    j = 0
    while j < p.items.length() {
        let bits = stage1_emit_llvm_slot_bits_load(out, st, fn, p.items[j])
        let gep = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(gep)
        out.append(" = getelementptr i64, ptr ")
        out.append(ptr)
        out.append(", i64 ")
        out.append(string(j))
        out.append("\n")
        out.append("  store i64 ")
        out.append(bits)
        out.append(", ptr ")
        out.append(gep)
        out.append(", !tbaa !")
        out.append(stage1_emit_llvm_tbaa_field_tag(j))
        out.append("\n")
        j += 1
    }
    let i = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(i)
    out.append(" = ptrtoint ptr ")
    out.append(ptr)
    out.append(" to i64\n")
    stage1_emit_llvm_emit_store(out, fn, p.dst, i)
}

function stage1_emit_llvm_emit_tuple_get(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirTupleGet) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_tuple_get dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.obj, "i_tuple_get obj")
    let obj_v = stage1_emit_llvm_emit_load(out, st, fn, p.obj)
    let ptr = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(ptr)
    out.append(" = inttoptr i64 ")
    out.append(obj_v)
    out.append(" to ptr\n")
    let gep = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(gep)
    out.append(" = getelementptr i64, ptr ")
    out.append(ptr)
    out.append(", i64 ")
    out.append(string(p.index))
    out.append("\n")
    let bits = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(bits)
    out.append(" = load i64, ptr ")
    out.append(gep)
    out.append(", !tbaa !")
    out.append(stage1_emit_llvm_tbaa_field_tag(p.index))
    out.append("\n")
    stage1_emit_llvm_bits_to_float_slot(out, st, fn, p.dst, bits)
}

function stage1_emit_llvm_emit_index_get(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    dst: integer,
    obj: integer,
    index: integer,
    desc: string) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, dst, desc + " dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, obj, desc + " obj")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, index, desc + " index")
    if stage1_emit_llvm_slot_is_string(st.slot_is_string, obj) then {
        let ov = stage1_emit_llvm_emit_load(out, st, fn, obj)
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(ov)
        out.append(" to ptr\n")
        let iv = stage1_emit_llvm_emit_load(out, st, fn, index)
        let r = stage1_emit_llvm_emit_string_get_fast(out, st, mod_st, op, iv)
        stage1_emit_llvm_bits_to_float_slot(out, st, fn, dst, r)
        return
    }
    if stage1_emit_llvm_slot_is_string(st.slot_is_map, obj) then {
        mod_st.uses_map = true
        let ov = stage1_emit_llvm_emit_load(out, st, fn, obj)
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(ov)
        out.append(" to ptr\n")
        let iv = stage1_emit_llvm_emit_load(out, st, fn, index)
        let r = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(r)
        out.append(" = call i64 @x_map_get(ptr ")
        out.append(op)
        out.append(", i64 ")
        out.append(iv)
        out.append(")\n")
        stage1_emit_llvm_bits_to_float_slot(out, st, fn, dst, r)
        return
    }
    mod_st.uses_list = true
    mod_st.uses_realloc = true
    let ov = stage1_emit_llvm_emit_load(out, st, fn, obj)
    let op = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(op)
    out.append(" = inttoptr i64 ")
    out.append(ov)
    out.append(" to ptr\n")
    let iv = stage1_emit_llvm_emit_load(out, st, fn, index)
    let r = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(r)
    out.append(" = call i64 @x_list_get(ptr ")
    out.append(op)
    out.append(", i64 ")
    out.append(iv)
    out.append(")\n")
    stage1_emit_llvm_bits_to_float_slot(out, st, fn, dst, r)
}

function stage1_emit_llvm_emit_index_set(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    obj: integer,
    index: integer,
    value: integer,
    desc: string) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, obj, desc + " obj")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, index, desc + " index")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, value, desc + " value")
    if stage1_emit_llvm_slot_is_string(st.slot_is_map, obj) then {
        mod_st.uses_map = true
        let ov = stage1_emit_llvm_emit_load(out, st, fn, obj)
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(ov)
        out.append(" to ptr\n")
        let iv = stage1_emit_llvm_emit_load(out, st, fn, index)
        let vb = stage1_emit_llvm_slot_bits_load(out, st, fn, value)
        out.append("  call void @x_map_set(ptr ")
        out.append(op)
        out.append(", i64 ")
        out.append(iv)
        out.append(", i64 ")
        out.append(vb)
        out.append(")\n")
        return
    }
    mod_st.uses_list = true
    mod_st.uses_realloc = true
    let ov = stage1_emit_llvm_emit_load(out, st, fn, obj)
    let op = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(op)
    out.append(" = inttoptr i64 ")
    out.append(ov)
    out.append(" to ptr\n")
    let iv = stage1_emit_llvm_emit_load(out, st, fn, index)
    let vb = stage1_emit_llvm_slot_bits_load(out, st, fn, value)
    out.append("  call void @x_list_set(ptr ")
    out.append(op)
    out.append(", i64 ")
    out.append(iv)
    out.append(", i64 ")
    out.append(vb)
    out.append(")\n")
}

function stage1_emit_llvm_emit_typed_list_length(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirTypedListLength) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_typed_list_length dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.obj, "i_typed_list_length obj")
    let ov = stage1_emit_llvm_emit_load(out, st, fn, p.obj)
    let op = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(op)
    out.append(" = inttoptr i64 ")
    out.append(ov)
    out.append(" to ptr\n")
    let r = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(r)
    out.append(" = load i64, ptr ")
    out.append(op)
    out.append(", !tbaa !9010\n")
    stage1_emit_llvm_emit_store(out, fn, p.dst, r)
}

function stage1_emit_llvm_value_to_string_ptr(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    slot: integer) -> string {
    if stage1_emit_llvm_slot_is_string(st.slot_is_string, slot) then {
        let v = stage1_emit_llvm_emit_load(out, st, fn, slot)
        let p = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(p)
        out.append(" = inttoptr i64 ")
        out.append(v)
        out.append(" to ptr\n")
        return p
    }
    let sk = stage1_emit_llvm_slot_kind_at(fn, slot)
    if stage1_emit_llvm_kind_is_int(sk) then {
        mod_st.uses_int_to_string = true
        mod_st.uses_string_alloc = true
        let v = stage1_emit_llvm_emit_load(out, st, fn, slot)
        let r = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(r)
        out.append(" = call ptr @x_native_i64_to_string(i64 ")
        out.append(v)
        out.append(")\n")
        return r
    }
    if stage1_emit_llvm_kind_is_bool(sk) then {
        mod_st.uses_bool_strings = true
        let v = stage1_emit_llvm_emit_load(out, st, fn, slot)
        let nz = stage1_emit_llvm_emit_icmp_bool(out, st, "ne", v, "0")
        let tp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(tp)
        out.append(" = getelementptr i8, ptr @x_bool_str_true, i64 8\n")
        let fp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(fp)
        out.append(" = getelementptr i8, ptr @x_bool_str_false, i64 8\n")
        let sel = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(sel)
        out.append(" = select i1 ")
        out.append(nz)
        out.append(", ptr ")
        out.append(tp)
        out.append(", ptr ")
        out.append(fp)
        out.append("\n")
        return sel
    }
    if stage1_emit_llvm_kind_is_char(sk) then {
        mod_st.uses_char_to_string = true
        mod_st.uses_string_alloc = true
        let v = stage1_emit_llvm_emit_load(out, st, fn, slot)
        let r = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(r)
        out.append(" = call ptr @x_native_char_to_string(i64 ")
        out.append(v)
        out.append(")\n")
        return r
    }
    if stage1_emit_llvm_kind_is_float(sk) then {
        mod_st.uses_float_to_string = true
        mod_st.uses_string_alloc = true
        let v = stage1_emit_llvm_emit_load(out, st, fn, slot)
        let r = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(r)
        out.append(" = call ptr @x_float_to_string(double ")
        out.append(v)
        out.append(")\n")
        return r
    }
    mod_st.uses_int_to_string = true
    mod_st.uses_string_alloc = true
    let v = stage1_emit_llvm_emit_load(out, st, fn, slot)
    let r = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(r)
    out.append(" = call ptr @x_native_i64_to_string(i64 ")
    out.append(v)
    out.append(")\n")
    return r
}

function stage1_emit_llvm_emit_method_call(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirMethodCall) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_method_call dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.receiver, "i_method_call obj")
    let mutable j = 0
    while j < p.args.length() {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[j], "i_method_call arg " + string(j))
        j += 1
    }
    if p.name == "keys" or p.name == "values" then {
        mod_st.uses_map = true
        mod_st.uses_list = true
        mod_st.uses_realloc = true
        let ov = stage1_emit_llvm_emit_load(out, st, fn, p.receiver)
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(ov)
        out.append(" to ptr\n")
        let rp = stage1_emit_llvm_fresh_temp(st)
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(rp)
        out.append(" = call ptr @")
        if p.name == "keys" then { out.append("x_map_keys") } else { out.append("x_map_values") }
        out.append("(ptr ")
        out.append(op)
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr ")
        out.append(rp)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if p.name == "push" then {
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "method 'push' expects 1 argument")
        }
        mod_st.uses_list = true
        mod_st.uses_realloc = true
        let ov = stage1_emit_llvm_emit_load(out, st, fn, p.receiver)
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(ov)
        out.append(" to ptr\n")
        let vb = stage1_emit_llvm_slot_bits_load(out, st, fn, p.args[0])
        out.append("  call void @x_list_push(ptr ")
        out.append(op)
        out.append(", i64 ")
        out.append(vb)
        out.append(")\n")
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        return
    }
    if p.name == "pop" then {
        mod_st.uses_list = true
        mod_st.uses_realloc = true
        let ov = stage1_emit_llvm_emit_load(out, st, fn, p.receiver)
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(ov)
        out.append(" to ptr\n")
        let len = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(len)
        out.append(" = load i64, ptr ")
        out.append(op)
        out.append("\n")
        let len1 = stage1_emit_llvm_emit_bin_inst(out, st, "sub", "i64", len, "1")
        let r = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(r)
        out.append(" = call i64 @x_list_get(ptr ")
        out.append(op)
        out.append(", i64 ")
        out.append(len1)
        out.append(")\n")
        out.append("  store i64 ")
        out.append(len1)
        out.append(", ptr ")
        out.append(op)
        out.append("\n")
        stage1_emit_llvm_bits_to_float_slot(out, st, fn, p.dst, r)
        return
    }
    if p.name == "length" then {
        if stage1_emit_llvm_slot_is_string(st.slot_is_string, p.receiver) then {
            mod_st.uses_string_length = true
            let ov = stage1_emit_llvm_emit_load(out, st, fn, p.receiver)
            let op = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(op)
            out.append(" = inttoptr i64 ")
            out.append(ov)
            out.append(" to ptr\n")
            let r = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(r)
            out.append(" = call i64 @x_native_string_length(ptr ")
            out.append(op)
            out.append(")\n")
            stage1_emit_llvm_emit_store(out, fn, p.dst, r)
            return
        }
        let ov = stage1_emit_llvm_emit_load(out, st, fn, p.receiver)
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(ov)
        out.append(" to ptr\n")
        let r = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(r)
        out.append(" = load i64, ptr ")
        out.append(op)
        out.append(", !tbaa !9010\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, r)
        return
    }
    if p.name == "clear" then {
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        let ov = stage1_emit_llvm_emit_load(out, st, fn, p.receiver)
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(ov)
        out.append(" to ptr\n")
        out.append("  call void @x_builder_clear(ptr ")
        out.append(op)
        out.append(")\n")
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        return
    }
    if p.name == "to_string" then {
        if stage1_emit_llvm_slot_is_string(st.slot_is_string, p.receiver) then {
            let v = stage1_emit_llvm_emit_load(out, st, fn, p.receiver)
            stage1_emit_llvm_emit_store(out, fn, p.dst, v)
            return
        }
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        mod_st.uses_string_alloc = true
        let ov = stage1_emit_llvm_emit_load(out, st, fn, p.receiver)
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(ov)
        out.append(" to ptr\n")
        let rp = stage1_emit_llvm_fresh_temp(st)
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  ")
        out.append(rp)
        out.append(" = call ptr @x_builder_to_string(ptr ")
        out.append(op)
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        let ri = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(ri)
        out.append(" = ptrtoint ptr ")
        out.append(rp)
        out.append(" to i64\n")
        stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
        return
    }
    if p.name == "append" or p.name == "append_string" then {
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "method 'append' expects 1 argument")
        }
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        let ov = stage1_emit_llvm_emit_load(out, st, fn, p.receiver)
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(ov)
        out.append(" to ptr\n")
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        let sp = stage1_emit_llvm_value_to_string_ptr(out, st, mod_st, fn, p.args[0])
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        out.append("  call void @x_builder_append_string(ptr ")
        out.append(op)
        out.append(", ptr ")
        out.append(sp)
        out.append(")\n")
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        return
    }
    if p.name == "append_integer" then {
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "method 'append_integer' expects 1 argument")
        }
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        mod_st.uses_int_to_string = true
        mod_st.uses_string_alloc = true
        let ov = stage1_emit_llvm_emit_load(out, st, fn, p.receiver)
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(ov)
        out.append(" to ptr\n")
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
        out.append("  call void @x_builder_append_i64(ptr ")
        out.append(op)
        out.append(", i64 ")
        out.append(v)
        out.append(")\n")
        stage1_emit_llvm_gc_end_roots(out, st, mod_st)
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        return
    }
    if p.name == "append_char" then {
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "method 'append_char' expects 1 argument")
        }
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        let ov = stage1_emit_llvm_emit_load(out, st, fn, p.receiver)
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(ov)
        out.append(" to ptr\n")
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        stage1_emit_llvm_emit_builder_append_char_fast(out, st, mod_st, op, v)
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        return
    }
    if p.name == "append_byte" then {
        if p.args.length() != 1 then {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_call,
                fn.xname, fn_index, instr_index, "method 'append_byte' expects 1 argument")
        }
        mod_st.uses_builder = true
        mod_st.uses_realloc = true
        let ov = stage1_emit_llvm_emit_load(out, st, fn, p.receiver)
        let op = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(op)
        out.append(" = inttoptr i64 ")
        out.append(ov)
        out.append(" to ptr\n")
        let v = stage1_emit_llvm_emit_load(out, st, fn, p.args[0])
        out.append("  call void @x_builder_append_byte(ptr ")
        out.append(op)
        out.append(", i64 ")
        out.append(v)
        out.append(")\n")
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        return
    }
    stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_instr,
        fn.xname, fn_index, instr_index,
        "unsupported method '" + p.name + "' in function '" + fn.xname + "'")
}

function stage1_emit_llvm_return_zero(mutable out: StringBuilder, fn: Stage1XirFunc) {
    if fn.xname == "$init" then {
        out.append("  ret void\n")
        return
    }
    if stage1_emit_llvm_kind_is_float(fn.xret_kind) then {
        out.append("  ret double 0x0000000000000000\n")
    } else {
        out.append("  ret i64 0\n")
    }
}

function stage1_emit_llvm_emit_is_type(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirIsType) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_is_type dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.src, "i_is_type src")
    let dk = stage1_emit_llvm_slot_kind_at(fn, p.dst)
    if stage1_emit_llvm_kind_is_float(dk) then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
            fn.xname, fn_index, instr_index,
            "i_is_type destination slot has float kind in function '" + fn.xname + "'")
    }
    let mutable code = 0
    let mutable is_any = false
    when p.ty is {
        Stage1XirTypetest.tt_integer => { code = 1 }
        Stage1XirTypetest.tt_float => { code = 2 }
        Stage1XirTypetest.tt_boolean => { code = 3 }
        Stage1XirTypetest.tt_character => { code = 4 }
        Stage1XirTypetest.tt_string => { code = 5 }
        Stage1XirTypetest.tt_unit => { code = 6 }
        Stage1XirTypetest.tt_none => { code = 7 }
        Stage1XirTypetest.tt_list => { code = 8 }
        Stage1XirTypetest.tt_map => { code = 9 }
        Stage1XirTypetest.tt_record(_) => { code = 10 }
        Stage1XirTypetest.tt_choice(_) => { code = 11 }
        Stage1XirTypetest.tt_tuple => { code = 12 }
        Stage1XirTypetest.tt_any => { is_any = true }
    }
    if is_any then {
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "1")
        return
    }
    if stage1_emit_llvm_slot_is_string(st.slot_is_thrown, p.src) then {
        let tag = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(tag)
        out.append(" = load i64, ptr @x_thrown_tag\n")
        let c = stage1_emit_llvm_emit_icmp_bool(out, st, "eq", tag, string(code))
        let z = stage1_emit_llvm_emit_zext(out, st, c)
        stage1_emit_llvm_emit_store(out, fn, p.dst, z)
        return
    }
    let sk = stage1_emit_llvm_slot_kind_at(fn, p.src)
    let is_str = stage1_emit_llvm_slot_is_string(st.slot_is_string, p.src)
    let maybe_str = stage1_emit_llvm_slot_is_string(st.slot_maybe_string, p.src)
    if maybe_str then {
        when p.ty is {
            Stage1XirTypetest.tt_string => {
                let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
                let nz = stage1_emit_llvm_emit_icmp_bool(out, st, "ne", v, "0")
                let z = stage1_emit_llvm_emit_zext(out, st, nz)
                stage1_emit_llvm_emit_store(out, fn, p.dst, z)
                return
            }
            _ => { }
        }
    }
    let mutable result = false
    when p.ty is {
        Stage1XirTypetest.tt_string => { result = is_str }
        Stage1XirTypetest.tt_integer => { result = not is_str and stage1_emit_llvm_kind_is_int(sk) }
        Stage1XirTypetest.tt_float => { result = stage1_emit_llvm_kind_is_float(sk) }
        Stage1XirTypetest.tt_boolean => { result = not is_str and stage1_emit_llvm_kind_is_bool(sk) }
        Stage1XirTypetest.tt_character => { result = not is_str and stage1_emit_llvm_kind_is_char(sk) }
        _ => { result = false }
    }
    if result then {
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "1")
    } else {
        stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
    }
}

function stage1_emit_llvm_emit_box_new(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirBoxNew) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_box_new dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.init, "i_box_new init")
    mod_st.uses_record_alloc = true
    let ptr = stage1_emit_llvm_fresh_temp(st)
    stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
    out.append("  ")
    out.append(ptr)
    out.append(" = call ptr @x_rec_alloc(i64 1)\n")
    stage1_emit_llvm_gc_end_roots(out, st, mod_st)
    let bits = stage1_emit_llvm_slot_bits_load(out, st, fn, p.init)
    out.append("  store i64 ")
    out.append(bits)
    out.append(", ptr ")
    out.append(ptr)
    out.append("\n")
    let i = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(i)
    out.append(" = ptrtoint ptr ")
    out.append(ptr)
    out.append(" to i64\n")
    stage1_emit_llvm_emit_store(out, fn, p.dst, i)
}

function stage1_emit_llvm_emit_box_get(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirBoxGet) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_box_get dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.box, "i_box_get box")
    let bv = stage1_emit_llvm_emit_load(out, st, fn, p.box)
    let ptr = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(ptr)
    out.append(" = inttoptr i64 ")
    out.append(bv)
    out.append(" to ptr\n")
    let bits = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(bits)
    out.append(" = load i64, ptr ")
    out.append(ptr)
    out.append("\n")
    stage1_emit_llvm_bits_to_float_slot(out, st, fn, p.dst, bits)
}

function stage1_emit_llvm_emit_box_set(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirBoxSet) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.box, "i_box_set box")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.value, "i_box_set value")
    let bv = stage1_emit_llvm_emit_load(out, st, fn, p.box)
    let ptr = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(ptr)
    out.append(" = inttoptr i64 ")
    out.append(bv)
    out.append(" to ptr\n")
    let bits = stage1_emit_llvm_slot_bits_load(out, st, fn, p.value)
    out.append("  store i64 ")
    out.append(bits)
    out.append(", ptr ")
    out.append(ptr)
    out.append("\n")
}

function stage1_emit_llvm_emit_make_closure(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirMakeClosure) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_make_closure dst")
    let ti = stage1_emit_llvm_find_function(prog.functions, p.name)
    if ti < 0 then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unknown_function,
            fn.xname, fn_index, instr_index,
            "closure target '" + p.name + "' is not defined in function '" + fn.xname + "'")
    }
    let mutable j = 0
    while j < p.captures.length() {
        stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.captures[j], "i_make_closure capture " + string(j))
        j += 1
    }
    mod_st.uses_closure = true
    mod_st.uses_record_alloc = true
    let nf = 1 + p.captures.length()
    let ptr = stage1_emit_llvm_fresh_temp(st)
    stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
    out.append("  ")
    out.append(ptr)
    out.append(" = call ptr @x_rec_alloc(i64 ")
    out.append(string(nf))
    out.append(")\n")
    stage1_emit_llvm_gc_end_roots(out, st, mod_st)
    out.append("  store i64 ")
    out.append(string(ti))
    out.append(", ptr ")
    out.append(ptr)
    out.append("\n")
    j = 0
    while j < p.captures.length() {
        let bits = stage1_emit_llvm_slot_bits_load(out, st, fn, p.captures[j])
        let gep = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(gep)
        out.append(" = getelementptr i64, ptr ")
        out.append(ptr)
        out.append(", i64 ")
        out.append(string(1 + j))
        out.append("\n")
        out.append("  store i64 ")
        out.append(bits)
        out.append(", ptr ")
        out.append(gep)
        out.append("\n")
        j += 1
    }
    let i = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(i)
    out.append(" = ptrtoint ptr ")
    out.append(ptr)
    out.append(" to i64\n")
    stage1_emit_llvm_emit_store(out, fn, p.dst, i)
}

function stage1_emit_llvm_emit_call_closure(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirCallClosure) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_call_closure dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.fn, "i_call_closure fn")
    mod_st.uses_closure = true
    let nargs = p.args.length()
    let mutable abuf = "null"
    if nargs > 0 then {
        let a = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(a)
        out.append(" = alloca i64, i64 ")
        out.append(string(nargs))
        out.append("\n")
        let mutable j = 0
        while j < nargs {
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.args[j].slot, "i_call_closure arg " + string(j))
            let bits = stage1_emit_llvm_slot_bits_load(out, st, fn, p.args[j].slot)
            let ep = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(ep)
            out.append(" = getelementptr i64, ptr ")
            out.append(a)
            out.append(", i64 ")
            out.append(string(j))
            out.append("\n")
            out.append("  store i64 ")
            out.append(bits)
            out.append(", ptr ")
            out.append(ep)
            out.append("\n")
            j += 1
        }
        abuf = a
    }
    let fv = stage1_emit_llvm_emit_load(out, st, fn, p.fn)
    stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
    let r = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(r)
    out.append(" = call i64 @x_closure_call(i64 ")
    out.append(fv)
    out.append(", i64 ")
    out.append(string(nargs))
    out.append(", ptr ")
    out.append(abuf)
    out.append(")\n")
    stage1_emit_llvm_gc_end_roots(out, st, mod_st)
    stage1_emit_llvm_bits_to_float_slot(out, st, fn, p.dst, r)
    let mutable argv: [Stage1EmitLlvmStringFormula] = []
    let mutable argl: [Stage1EmitLlvmStringFormula] = []
    let mutable sj = 0
    while sj < nargs {
        let av = stage1_emit_llvm_slot_is_string(st.slot_is_string, p.args[sj].slot)
        let al = stage1_emit_llvm_slot_is_string(st.slot_list_is_string, p.args[sj].slot)
        if av then {
            argv.push(stage1_emit_llvm_string_formula_const())
        } else {
            argv.push(stage1_emit_llvm_string_formula_zero())
        }
        if al then {
            argl.push(stage1_emit_llvm_string_formula_const())
        } else {
            argl.push(stage1_emit_llvm_string_formula_zero())
        }
        sj += 1
    }
    let mutable rf = stage1_emit_llvm_string_formula_zero()
    let mutable ci = 0
    while ci < mod_st.closure_targets.length() {
        let target_fi = stage1_emit_llvm_find_function(prog.functions, mod_st.closure_targets[ci])
        if target_fi >= 0 and target_fi < st.string_info.lsi_summaries.length() then {
            rf = stage1_emit_llvm_string_formula_merge(
                rf,
                stage1_emit_llvm_string_formula_apply(
                    st.string_info.lsi_summaries[target_fi].ssm_ret, argv, argl))
        }
        ci += 1
    }
    let mutable closure_result_string = stage1_emit_llvm_string_formula_may(rf)
    if stage1_emit_llvm_kind_is_known_value(stage1_emit_llvm_slot_kind_at(fn, p.dst)) then {
        closure_result_string = false
    }
    st.slot_is_string[p.dst] = closure_result_string
    st.slot_list_is_string[p.dst] = false
}

function stage1_emit_llvm_emit_set_throw(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    src: integer) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, src, "i_set_throw src")
    let bits = stage1_emit_llvm_slot_bits_load(out, st, fn, src)
    let mutable tag_val = "1"
    let mutable tag_imm = true
    if stage1_emit_llvm_slot_is_string(st.slot_is_thrown, src) then {
        tag_imm = false
    } else if stage1_emit_llvm_slot_is_string(st.slot_is_string, src) then {
        tag_val = "5"
    } else {
        let sk = stage1_emit_llvm_slot_kind_at(fn, src)
        if stage1_emit_llvm_kind_is_float(sk) then { tag_val = "2" }
        else if stage1_emit_llvm_kind_is_bool(sk) then { tag_val = "3" }
        else if stage1_emit_llvm_kind_is_char(sk) then { tag_val = "4" }
        else { tag_val = "1" }
    }
    if tag_imm then {
        out.append("  store i64 ")
        out.append(tag_val)
        out.append(", ptr @x_thrown_tag\n")
    }
    // When re-throwing a previously caught value, keep the existing tag (the
    // tag global is preserved across clear_throw).
    out.append("  store i64 ")
    out.append(bits)
    out.append(", ptr @x_thrown_val\n")
    out.append("  store i64 1, ptr @x_throw_flag\n")
}

function stage1_emit_llvm_emit_jump_if_throw(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    labels: [integer],
    target: integer,
    next_label: Option<integer>) {
    stage1_emit_llvm_check_label(fn, fn_index, instr_index, labels, target, "i_jump_if_throw")
    let flag = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(flag)
    out.append(" = load i64, ptr @x_throw_flag\n")
    let cond = stage1_emit_llvm_emit_icmp_bool(out, st, "ne", flag, "0")
    let target_name = stage1_emit_llvm_label_name(target)
    let mutable fall_name = ""
    let mutable direct_label = false
    when next_label is {
        Option.some(value: nl) => {
            fall_name = stage1_emit_llvm_label_name(nl)
            direct_label = true
        }
        Option.none => {
            fall_name = stage1_emit_llvm_fresh_block(st, "fall")
            direct_label = false
        }
    }
    out.append("  br i1 ")
    out.append(cond)
    out.append(", label %")
    out.append(target_name)
    out.append(", label %")
    out.append(fall_name)
    out.append("\n")
    if not direct_label then {
        out.append(fall_name)
        out.append(":\n")
    }
}

function stage1_emit_llvm_member_field_index(prog: Stage1XirProgram, name: string) -> integer {
    let mutable fi = 0
    while fi < prog.records.length() {
        let rm = prog.records[fi]
        let mutable j = 0
        while j < rm.rm_fields.length() {
            if rm.rm_fields[j] == name then {
                return j
            }
            j += 1
        }
        fi += 1
    }
    return -1
}

function stage1_emit_llvm_emit_member_get(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirMemberGet) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_member_get dst")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.obj, "i_member_get obj")
    let idx = stage1_emit_llvm_member_field_index(prog, p.name)
    if idx < 0 then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_field,
            fn.xname, fn_index, instr_index,
            "unknown member '" + p.name + "' in function '" + fn.xname + "'")
    }
    let ov = stage1_emit_llvm_emit_load(out, st, fn, p.obj)
    let op = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(op)
    out.append(" = inttoptr i64 ")
    out.append(ov)
    out.append(" to ptr\n")
    let gep = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(gep)
    out.append(" = getelementptr i64, ptr ")
    out.append(op)
    out.append(", i64 ")
    out.append(string(idx))
    out.append("\n")
    let bits = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(bits)
    out.append(" = load i64, ptr ")
    out.append(gep)
    out.append("\n")
    stage1_emit_llvm_bits_to_float_slot(out, st, fn, p.dst, bits)
}

function stage1_emit_llvm_emit_member_set(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    prog: Stage1XirProgram,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirMemberSet) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.obj, "i_member_set obj")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.value, "i_member_set value")
    let idx = stage1_emit_llvm_member_field_index(prog, p.name)
    if idx < 0 then {
        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_bad_field,
            fn.xname, fn_index, instr_index,
            "unknown member '" + p.name + "' in function '" + fn.xname + "'")
    }
    let ov = stage1_emit_llvm_emit_load(out, st, fn, p.obj)
    let op = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(op)
    out.append(" = inttoptr i64 ")
    out.append(ov)
    out.append(" to ptr\n")
    let gep = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(gep)
    out.append(" = getelementptr i64, ptr ")
    out.append(op)
    out.append(", i64 ")
    out.append(string(idx))
    out.append("\n")
    let bits = stage1_emit_llvm_slot_bits_load(out, st, fn, p.value)
    out.append("  store i64 ")
    out.append(bits)
    out.append(", ptr ")
    out.append(gep)
    out.append("\n")
}

function stage1_emit_llvm_emit_field_set(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    fn: Stage1XirFunc,
    fn_index: integer,
    instr_index: integer,
    p: Stage1XirFieldSet) {
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.obj, "i_field_set obj")
    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.value, "i_field_set value")
    let ov = stage1_emit_llvm_emit_load(out, st, fn, p.obj)
    let op = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(op)
    out.append(" = inttoptr i64 ")
    out.append(ov)
    out.append(" to ptr\n")
    let gep = stage1_emit_llvm_fresh_temp(st)
    out.append("  ")
    out.append(gep)
    out.append(" = getelementptr i64, ptr ")
    out.append(op)
    out.append(", i64 ")
    out.append(string(p.index))
    out.append("\n")
    let bits = stage1_emit_llvm_slot_bits_load(out, st, fn, p.value)
    out.append("  store i64 ")
    out.append(bits)
    out.append(", ptr ")
    out.append(gep)
    out.append(", !tbaa !")
    out.append(stage1_emit_llvm_tbaa_field_tag(p.index))
    out.append("\n")
}

function stage1_emit_llvm_emit_instr(
    mutable out: StringBuilder,
    mutable st: Stage1EmitLlvmState,
    mutable mod_st: Stage1EmitLlvmModuleState,
    prog: Stage1XirProgram,
    strings: [string],
    fn: Stage1XirFunc,
    fn_index: integer,
    labels: [integer],
    instr_index: integer,
    instr: Stage1XirInstr,
    next_label: Option<integer>) {
    let dst_opt = stage1_emit_llvm_instr_dst_slot(instr)
    let mutable is_move_instr = false
    let mutable is_field_get_instr = false
    let mutable is_get_thrown_instr = false
    when instr is {
        Stage1XirInstr.i_move(payload: _p) => { is_move_instr = true }
        Stage1XirInstr.i_field_get(payload: _p) => { is_field_get_instr = true }
        Stage1XirInstr.i_get_thrown(dst: _d) => { is_get_thrown_instr = true }
        _ => { }
    }
    when dst_opt is {
        Option.some(value: dst_slot) => {
            if not is_move_instr and not is_field_get_instr then {
                stage1_emit_llvm_choice_clear_slot(st.choice_track, dst_slot)
            }
            if not is_move_instr and not is_get_thrown_instr then {
                if dst_slot >= 0 and dst_slot < st.slot_is_thrown.length() then {
                    st.slot_is_thrown[dst_slot] = false
                }
            }
            if not is_move_instr then {
                if dst_slot >= 0 and dst_slot < st.slot_is_map.length() then {
                    st.slot_is_map[dst_slot] = false
                    st.slot_iter_string[dst_slot] = false
                    st.slot_is_builder[dst_slot] = false
                    st.slot_maybe_string[dst_slot] = false
                }
            }
        }
        Option.none => { }
    }
    when instr is {
        Stage1XirInstr.i_const_int(payload: p) => {
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_const_int dst")
            if stage1_emit_llvm_slot_kind_is_char(fn, p.dst) then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "i_const_int destination slot " + string(p.dst)
                    + " has char kind; use i_const_char in function '" + fn.xname + "'")
            }
            if stage1_emit_llvm_slot_kind_is_float(fn, p.dst) then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "i_const_int destination slot " + string(p.dst)
                    + " has float kind; use i_const_float_bits in function '" + fn.xname + "'")
            }
            stage1_emit_llvm_emit_store_imm(out, fn, p.dst, string(p.value))
            st.slot_is_string[p.dst] = false
        }
        Stage1XirInstr.i_const_bool(payload: p) => {
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_const_bool dst")
            if stage1_emit_llvm_slot_kind_is_char(fn, p.dst) then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "i_const_bool destination slot " + string(p.dst)
                    + " has char kind in function '" + fn.xname + "'")
            }
            if stage1_emit_llvm_slot_kind_is_float(fn, p.dst) then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "i_const_bool destination slot " + string(p.dst)
                    + " has float kind in function '" + fn.xname + "'")
            }
            if p.value then {
                stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "1")
            } else {
                stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
            }
            st.slot_is_string[p.dst] = false
        }
        Stage1XirInstr.i_const_char(payload: p) => {
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_const_char dst")
            let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
            let dst_char = stage1_emit_llvm_kind_is_char(dst_kind)
            let dst_unknown = stage1_emit_llvm_kind_is_unknown(dst_kind)
            if not dst_char and not dst_unknown then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "i_const_char destination slot " + string(p.dst) + " has kind "
                    + stage1_emit_llvm_kind_text(dst_kind) + "; expected char in function '" + fn.xname + "'")
            }
            stage1_emit_llvm_emit_store_imm(out, fn, p.dst, string(p.value))
            st.slot_is_string[p.dst] = false
        }
        Stage1XirInstr.i_const_unit(dst: d) => {
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, d, "i_const_unit dst")
            if stage1_emit_llvm_slot_kind_is_float(fn, d) then {
                stage1_emit_llvm_emit_store_imm(out, fn, d, "0x0000000000000000")
            } else {
                stage1_emit_llvm_emit_store_imm(out, fn, d, "0")
            }
            st.slot_is_string[d] = false
            st.slot_list_is_string[d] = false
        }
        Stage1XirInstr.i_const_none(dst: d) => {
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, d, "i_const_none dst")
            if stage1_emit_llvm_slot_kind_is_float(fn, d) then {
                stage1_emit_llvm_emit_store_imm(out, fn, d, "0x0000000000000000")
            } else {
                stage1_emit_llvm_emit_store_imm(out, fn, d, "0")
            }
            st.slot_is_string[d] = false
            st.slot_list_is_string[d] = false
        }
        Stage1XirInstr.i_const_string(payload: p) => {
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_const_string dst")
            if stage1_emit_llvm_slot_kind_is_float(fn, p.dst) then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "i_const_string destination slot " + string(p.dst)
                    + " has float kind in function '" + fn.xname + "'")
            }
            let idx = stage1_emit_llvm_find_string(strings, p.text)
            if idx < 0 then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                    fn.xname, fn_index, instr_index,
                    "string constant is missing from the module string pool in function '" + fn.xname + "'")
            }
            let sp = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(sp)
            out.append(" = getelementptr i8, ptr @x_str_")
            out.append(string(idx))
            out.append(", i64 8\n")
            let t = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(t)
            out.append(" = ptrtoint ptr ")
            out.append(sp)
            out.append(" to i64\n")
            stage1_emit_llvm_emit_store(out, fn, p.dst, t)
            st.slot_is_string[p.dst] = true
        }
        Stage1XirInstr.i_const_float_bits(payload: p) => {
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_const_float_bits dst")
            let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
            if not stage1_emit_llvm_kind_is_float(dst_kind) then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "i_const_float_bits destination slot " + string(p.dst) + " has kind "
                    + stage1_emit_llvm_kind_text(dst_kind) + "; expected float in function '" + fn.xname + "'")
            }
            stage1_emit_llvm_emit_store_imm(out, fn, p.dst, stage1_emit_llvm_float_hex(p.bits))
            st.slot_is_string[p.dst] = false
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_move(payload: p) => {
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.dst, "i_move dst")
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.src, "i_move src")
            let dst_kind = stage1_emit_llvm_slot_kind_at(fn, p.dst)
            let src_kind = stage1_emit_llvm_slot_kind_at(fn, p.src)
            let dst_char = stage1_emit_llvm_kind_is_char(dst_kind)
            let src_char = stage1_emit_llvm_kind_is_char(src_kind)
            let dst_float = stage1_emit_llvm_kind_is_float(dst_kind)
            let src_float = stage1_emit_llvm_kind_is_float(src_kind)
            let dst_known = stage1_emit_llvm_kind_is_known_value(dst_kind)
            let src_known = stage1_emit_llvm_kind_is_known_value(src_kind)

            if dst_char != src_char and dst_known and src_known then {
                stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                    fn.xname, fn_index, instr_index,
                    "i_move between slot " + string(p.dst) + " (kind "
                    + stage1_emit_llvm_kind_text(dst_kind) + ") and slot " + string(p.src)
                    + " (kind " + stage1_emit_llvm_kind_text(src_kind)
                    + ") mixes char and non-char kinds in function '" + fn.xname + "'")
            }
            let v = stage1_emit_llvm_emit_load(out, st, fn, p.src)
            if dst_float != src_float then {
                let c = stage1_emit_llvm_fresh_temp(st)
                out.append("  ")
                out.append(c)
                if dst_float then {
                    out.append(" = bitcast i64 ")
                    out.append(v)
                    out.append(" to double\n")
                } else {
                    out.append(" = bitcast double ")
                    out.append(v)
                    out.append(" to i64\n")
                }
                stage1_emit_llvm_emit_store(out, fn, p.dst, c)
            } else {
                stage1_emit_llvm_emit_store(out, fn, p.dst, v)
            }
            st.slot_is_string[p.dst] = stage1_emit_llvm_slot_is_string(st.slot_is_string, p.src)
            st.slot_list_is_string[p.dst] = stage1_emit_llvm_slot_is_string(st.slot_list_is_string, p.src)
            st.slot_iter_string[p.dst] = stage1_emit_llvm_slot_is_string(st.slot_iter_string, p.src)
            st.slot_is_map[p.dst] = stage1_emit_llvm_slot_is_string(st.slot_is_map, p.src)
            st.slot_is_builder[p.dst] = stage1_emit_llvm_slot_is_string(st.slot_is_builder, p.src)
            st.slot_maybe_string[p.dst] = stage1_emit_llvm_slot_is_string(st.slot_maybe_string, p.src)
            if p.dst >= 0 and p.dst < st.slot_is_thrown.length() and p.src >= 0 and p.src < st.slot_is_thrown.length() then {
                st.slot_is_thrown[p.dst] = st.slot_is_thrown[p.src]
            }
            stage1_emit_llvm_choice_copy_slot(st.choice_track, p.dst, p.src)
        }
        Stage1XirInstr.i_unary(payload: p) => {
            stage1_emit_llvm_emit_unary(out, st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_binary(payload: p) => {
            let left_str = stage1_emit_llvm_slot_is_string(st.slot_is_string, p.left)
            let right_str = stage1_emit_llvm_slot_is_string(st.slot_is_string, p.right)
            stage1_emit_llvm_emit_binary(out, st, mod_st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = p.op == "+" and (left_str or right_str)
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_concat_string(payload: p) => {
            stage1_emit_llvm_emit_concat_string(out, st, mod_st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = true
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_slice_get(payload: p) => {
            let slice_obj_str = stage1_emit_llvm_slot_is_string(st.slot_is_string, p.obj)
            let slice_obj_list = stage1_emit_llvm_slot_is_string(st.slot_list_is_string, p.obj)
            stage1_emit_llvm_emit_slice_get(out, st, mod_st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = slice_obj_str
            st.slot_list_is_string[p.dst] = slice_obj_list and not slice_obj_str
        }
        Stage1XirInstr.i_to_string_value(payload: p) => {
            stage1_emit_llvm_emit_to_string_value(out, st, mod_st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = true
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_typed_string_get(payload: p) => {
            stage1_emit_llvm_emit_typed_string_get(out, st, mod_st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_make_list(payload: p) => {
            stage1_emit_llvm_emit_make_list(out, st, mod_st, fn, fn_index, instr_index, p)
            let mutable all_items_str = p.items.length() > 0
            let mutable li = 0
            while li < p.items.length() {
                if not stage1_emit_llvm_slot_is_string(st.slot_is_string, p.items[li]) then {
                    all_items_str = false
                }
                li += 1
            }
            st.slot_is_string[p.dst] = false
            st.slot_list_is_string[p.dst] = all_items_str
        }
        Stage1XirInstr.i_make_map(payload: p) => {
            stage1_emit_llvm_emit_make_map(out, st, mod_st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
            st.slot_list_is_string[p.dst] = false
            st.slot_is_map[p.dst] = true
        }
        Stage1XirInstr.i_make_tuple(payload: p) => {
            stage1_emit_llvm_emit_make_tuple(out, st, mod_st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
        }
        Stage1XirInstr.i_tuple_get(payload: p) => {
            stage1_emit_llvm_emit_tuple_get(out, st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
        }
        Stage1XirInstr.i_index_get(payload: p) => {
            stage1_emit_llvm_emit_index_get(out, st, mod_st, fn, fn_index, instr_index, p.dst, p.obj, p.index, "i_index_get")
            st.slot_is_string[p.dst] = stage1_emit_llvm_slot_is_string(st.slot_list_is_string, p.obj)
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_typed_index_get(payload: p) => {
            stage1_emit_llvm_emit_index_get(out, st, mod_st, fn, fn_index, instr_index, p.dst, p.obj, p.index, "i_typed_index_get")
            st.slot_is_string[p.dst] = stage1_emit_llvm_slot_is_string(st.slot_list_is_string, p.obj)
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_index_set(payload: p) => {
            stage1_emit_llvm_emit_index_set(out, st, mod_st, fn, fn_index, instr_index, p.obj, p.index, p.value, "i_index_set")
        }
        Stage1XirInstr.i_typed_index_set(payload: p) => {
            stage1_emit_llvm_emit_index_set(out, st, mod_st, fn, fn_index, instr_index, p.obj, p.index, p.value, "i_typed_index_set")
        }
        Stage1XirInstr.i_typed_list_length(payload: p) => {
            stage1_emit_llvm_emit_typed_list_length(out, st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_typed_builder_clear(payload: p) => {
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.obj, "i_typed_builder_clear obj")
            mod_st.uses_builder = true
            mod_st.uses_realloc = true
            let ov = stage1_emit_llvm_emit_load(out, st, fn, p.obj)
            let op = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(op)
            out.append(" = inttoptr i64 ")
            out.append(ov)
            out.append(" to ptr\n")
            out.append("  call void @x_builder_clear(ptr ")
            out.append(op)
            out.append(")\n")
            stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        }
        Stage1XirInstr.i_typed_builder_append_char(payload: p) => {
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.obj, "i_typed_builder_append_char obj")
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.value, "i_typed_builder_append_char value")
            mod_st.uses_builder = true
            mod_st.uses_realloc = true
            let ov = stage1_emit_llvm_emit_load(out, st, fn, p.obj)
            let op = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(op)
            out.append(" = inttoptr i64 ")
            out.append(ov)
            out.append(" to ptr\n")
            let vv = stage1_emit_llvm_emit_load(out, st, fn, p.value)
            stage1_emit_llvm_emit_builder_append_char_fast(out, st, mod_st, op, vv)
            stage1_emit_llvm_emit_store_imm(out, fn, p.dst, "0")
        }
        Stage1XirInstr.i_typed_builder_to_string(payload: p) => {
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, p.obj, "i_typed_builder_to_string obj")
            mod_st.uses_builder = true
            mod_st.uses_realloc = true
            mod_st.uses_string_alloc = true
            let ov = stage1_emit_llvm_emit_load(out, st, fn, p.obj)
            let op = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(op)
            out.append(" = inttoptr i64 ")
            out.append(ov)
            out.append(" to ptr\n")
            let rp = stage1_emit_llvm_fresh_temp(st)
            stage1_emit_llvm_gc_begin_roots(out, st, mod_st)
            out.append("  ")
            out.append(rp)
            out.append(" = call ptr @x_builder_to_string(ptr ")
            out.append(op)
            out.append(")\n")
            stage1_emit_llvm_gc_end_roots(out, st, mod_st)
            let ri = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(ri)
            out.append(" = ptrtoint ptr ")
            out.append(rp)
            out.append(" to i64\n")
            stage1_emit_llvm_emit_store(out, fn, p.dst, ri)
            st.slot_is_string[p.dst] = true
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_method_call(payload: p) => {
            stage1_emit_llvm_emit_method_call(out, st, mod_st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = p.name == "to_string"
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_is_type(payload: p) => {
            stage1_emit_llvm_emit_is_type(out, st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
        }
        Stage1XirInstr.i_box_new(payload: p) => {
            stage1_emit_llvm_emit_box_new(out, st, mod_st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
        }
        Stage1XirInstr.i_box_get(payload: p) => {
            stage1_emit_llvm_emit_box_get(out, st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
        }
        Stage1XirInstr.i_box_set(payload: p) => {
            stage1_emit_llvm_emit_box_set(out, st, fn, fn_index, instr_index, p)
        }
        Stage1XirInstr.i_make_closure(payload: p) => {
            stage1_emit_llvm_emit_make_closure(out, st, mod_st, prog, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
        }
        Stage1XirInstr.i_call_closure(payload: p) => {
            stage1_emit_llvm_emit_call_closure(out, st, mod_st, prog, fn, fn_index, instr_index, p)
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_as_type(payload: p) => {
            stage1_emit_llvm_emit_as_type(out, st, mod_st, fn, fn_index, instr_index, p)
            let mutable mut_is_str = false
            when p.ty is {
                Stage1XirTypetest.tt_string => { mut_is_str = true }
                _ => { }
            }
            st.slot_is_string[p.dst] = mut_is_str
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_record_new(payload: p) => {
            stage1_emit_llvm_emit_record_new(out, st, mod_st, prog, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
        }
        Stage1XirInstr.i_typed_field_get(payload: p) => {
            stage1_emit_llvm_emit_typed_field_get(out, st, mod_st, prog, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = stage1_emit_llvm_string_info_record_field_is_string(
                st.string_info, p.record_id, p.index)
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_typed_field_set(payload: p) => {
            stage1_emit_llvm_emit_typed_field_set(out, st, mod_st, prog, fn, fn_index, instr_index, p)
        }
        Stage1XirInstr.i_choice_new(payload: p) => {
            stage1_emit_llvm_emit_choice_new(out, st, mod_st, prog, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
            stage1_emit_llvm_choice_set_variant(st.choice_track, p.dst, p.choice_id, p.variant_id)
        }
        Stage1XirInstr.i_choice_test(payload: p) => {
            stage1_emit_llvm_emit_choice_test(out, st, mod_st, prog, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
            stage1_emit_llvm_choice_set_test(st.choice_track, p.dst, p.src, p.choice_id, p.variant_id)
        }
        Stage1XirInstr.i_field_get(payload: p) => {
            let fsv = stage1_emit_llvm_choice_variant_at(st.choice_track, p.obj)
            stage1_emit_llvm_emit_field_get(out, st, mod_st, prog, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = fsv.sv_known and stage1_emit_llvm_choice_field_is_string(
                st.string_info.lsi_choice_fields, fsv.sv_choice_id, fsv.sv_variant_id, p.index)
            st.slot_list_is_string[p.dst] = false
            stage1_emit_llvm_choice_clear_slot(st.choice_track, p.dst)
        }
        Stage1XirInstr.i_field_set(payload: p) => {
            stage1_emit_llvm_emit_field_set(out, st, fn, fn_index, instr_index, p)
        }
        Stage1XirInstr.i_member_get(payload: p) => {
            stage1_emit_llvm_emit_member_get(out, st, prog, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
        }
        Stage1XirInstr.i_member_set(payload: p) => {
            stage1_emit_llvm_emit_member_set(out, st, prog, fn, fn_index, instr_index, p)
        }
        Stage1XirInstr.i_call(payload: p) => {
            stage1_emit_llvm_emit_call(out, st, mod_st, prog, fn, fn_index, instr_index, p)
        }
        Stage1XirInstr.i_builtin(payload: p) => {
            stage1_emit_llvm_emit_builtin(out, st, mod_st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = p.name == "format_fixed" or p.name == "strings.fixed" or p.name == "_runtime_format_fixed" or p.name == "argument_string" or p.name == "read_stdin_all" or p.name == "strings.join" or p.name == "strings.pad_left" or p.name == "_runtime_format_scientific" or p.name == "_runtime_bytes_to_string"
            st.slot_list_is_string[p.dst] = false
            st.slot_is_builder[p.dst] = p.name == "new_string_builder" or p.name == "StringBuilder"
            st.slot_maybe_string[p.dst] = p.name == "_runtime_bytes_to_string"
        }
        Stage1XirInstr.i_get_global(payload: p) => {
            stage1_emit_llvm_emit_get_global(out, st, prog, fn, fn_index, instr_index, p)
        }
        Stage1XirInstr.i_set_global(payload: p) => {
            stage1_emit_llvm_emit_set_global(out, st, prog, fn, fn_index, instr_index, p)
        }
        Stage1XirInstr.i_iter_new(payload: p) => {
            let iter_src_is_list = st.slot_list_is_string[p.src]
            stage1_emit_llvm_emit_iter_new(out, st, mod_st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
            st.slot_list_is_string[p.dst] = false
            st.slot_iter_string[p.dst] = iter_src_is_list
        }
        Stage1XirInstr.i_iter_step(payload: p) => {
            stage1_emit_llvm_emit_iter_step(out, st, mod_st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
            st.slot_list_is_string[p.dst] = false
            st.slot_is_string[p.key] = false
            st.slot_is_string[p.value] = st.slot_iter_string[p.iter]
        }
        Stage1XirInstr.i_inline_asm(payload: p) => {
            stage1_emit_llvm_emit_inline_asm(out, st, fn, fn_index, instr_index, p)
            st.slot_is_string[p.dst] = false
            st.slot_list_is_string[p.dst] = false
        }
        Stage1XirInstr.i_jump(label: target) => {
            stage1_emit_llvm_check_label(fn, fn_index, instr_index, labels, target, "i_jump")
            out.append("  br label %")
            out.append(stage1_emit_llvm_label_name(target))
            out.append("\n")
        }
        Stage1XirInstr.i_jump_if_false(payload: p) => {
            stage1_emit_llvm_emit_cond_jump(out, st, fn, fn_index, instr_index, labels,
                p.src, p.label, false, next_label)
            stage1_emit_llvm_choice_note_jump_false(st.choice_track, p.src)
        }
        Stage1XirInstr.i_jump_if_true(payload: p) => {
            stage1_emit_llvm_emit_cond_jump(out, st, fn, fn_index, instr_index, labels,
                p.src, p.label, true, next_label)
        }
        Stage1XirInstr.i_jump_if_throw(label: target) => {
            stage1_emit_llvm_emit_jump_if_throw(out, st, fn, fn_index, instr_index, labels, target, next_label)
        }
        Stage1XirInstr.i_set_throw(src: src) => {
            stage1_emit_llvm_emit_set_throw(out, st, fn, fn_index, instr_index, src)
        }
        Stage1XirInstr.i_clear_throw => {
            out.append("  store i64 0, ptr @x_throw_flag\n")
        }
        Stage1XirInstr.i_get_thrown(dst: dst) => {
            stage1_emit_llvm_check_slot(fn, fn_index, instr_index, dst, "i_get_thrown dst")
            let tv = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(tv)
            out.append(" = load i64, ptr @x_thrown_val\n")
            stage1_emit_llvm_bits_to_float_slot(out, st, fn, dst, tv)
            if dst >= 0 and dst < st.slot_is_thrown.length() then {
                st.slot_is_thrown[dst] = true
            }
        }
        Stage1XirInstr.i_throw(src: src) => {
            stage1_emit_llvm_emit_set_throw(out, st, fn, fn_index, instr_index, src)
            stage1_emit_llvm_gc_pop_persistent(out, st)
            stage1_emit_llvm_return_zero(out, fn)
        }
        Stage1XirInstr.i_rethrow => {
            stage1_emit_llvm_gc_pop_persistent(out, st)
            stage1_emit_llvm_return_zero(out, fn)
        }
        Stage1XirInstr.i_fail(message: _message) => {
            // Lowered `when` no-match paths and runtime panics branch to the
            // shared trap block; the panic message text is not printed.
            st.uses_trap = true
            out.append("  br label %bb.trap\n")
        }
        Stage1XirInstr.i_return(value: ret_value) => {
            stage1_emit_llvm_gc_pop_persistent(out, st)
            when ret_value is {
                Option.some(value: slot) => {
                    stage1_emit_llvm_check_slot(fn, fn_index, instr_index, slot, "i_return value")
                    let slot_kind = stage1_emit_llvm_slot_kind_at(fn, slot)
                    let slot_float = stage1_emit_llvm_kind_is_float(slot_kind)
                    let ret_float = stage1_emit_llvm_kind_is_float(fn.xret_kind)
                    let slot_char = stage1_emit_llvm_kind_is_char(slot_kind)
                    let ret_char = stage1_emit_llvm_kind_is_char(fn.xret_kind)
                    let slot_known = stage1_emit_llvm_kind_is_known_value(slot_kind)
                    let ret_known = stage1_emit_llvm_kind_is_known_value(fn.xret_kind)

                    if slot_char != ret_char and slot_known and ret_known then {
                        stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_kind_mismatch,
                            fn.xname, fn_index, instr_index,
                            "i_return slot " + string(slot) + " has kind "
                            + stage1_emit_llvm_kind_text(slot_kind) + " but function '"
                            + fn.xname + "' returns kind " + stage1_emit_llvm_kind_text(fn.xret_kind))
                    }
                    let v = stage1_emit_llvm_emit_load(out, st, fn, slot)
                    if slot_float != ret_float then {
                        let c = stage1_emit_llvm_fresh_temp(st)
                        out.append("  ")
                        out.append(c)
                        if ret_float then {
                            out.append(" = bitcast i64 ")
                            out.append(v)
                            out.append(" to double\n")
                        } else {
                            out.append(" = bitcast double ")
                            out.append(v)
                            out.append(" to i64\n")
                        }
                        out.append("  ret ")
                        out.append(stage1_emit_llvm_ret_llvm_type(fn))
                        out.append(" ")
                        out.append(c)
                        out.append("\n")
                    } else {
                        out.append("  ret ")
                        out.append(stage1_emit_llvm_ret_llvm_type(fn))
                        out.append(" ")
                        out.append(v)
                        out.append("\n")
                    }
                }
                Option.none => {
                    if stage1_emit_llvm_kind_is_float(fn.xret_kind) then {
                        out.append("  ret double 0x0000000000000000\n")
                    } else {
                        out.append("  ret i64 0\n")
                    }
                }
            }
        }
        Stage1XirInstr.i_nop => { }
        _ => {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_unsupported_instr,
                fn.xname, fn_index, instr_index,
                "unsupported XIR instruction at index " + string(instr_index)
                + " in function '" + fn.xname + "'")
        }
    }
}

// ---------------------------------------------------------------- function / program

record Stage1EmitLlvmPushLoop {
    plv_instr: integer,
    plv_list_slot: integer,
    plv_iv_slot: integer,
    plv_bound_slot: integer,
    plv_inclusive: boolean,
}

// Recognize simple counted push loops of the form
//   L: c = iv < bound (or <=); if not c jump E; <pure expr>; list.push(v); iv = iv + 1; jump L
// and return preheader reserve hints.  The optimization is purely a capacity
// hint (the normal push growth path still handles any dynamic mismatch).
function stage1_emit_llvm_analyze_push_loops(fn: Stage1XirFunc) -> [Stage1EmitLlvmPushLoop] {
    let body = fn.xbody
    let nslots = fn.xnslots
    let mutable out: [Stage1EmitLlvmPushLoop] = []
    if body.length() > 600 or nslots > 600 then { return out }
    let mutable has_push = false
    let mutable hp = 0
    while hp < body.length() {
        when body[hp] is {
            Stage1XirInstr.i_method_call(payload: p) => {
                if p.name == "push" then { has_push = true }
            }
            _ => { }
        }
        hp += 1
    }
    if not has_push then { return out }
    let mutable li = 0
    while li < body.length() {
        let mutable is_lbl = false
        let mutable lbl = 0
        when body[li] is {
            Stage1XirInstr.i_label(label: l) => { is_lbl = true; lbl = l }
            _ => { }
        }
        if is_lbl then {
            let mutable be = -1
            let mutable target_count = 0
            let mutable j = 0
            while j < body.length() {
                when body[j] is {
                    Stage1XirInstr.i_jump(label: t) => {
                        if t == lbl then {
                            target_count += 1
                            if j > li then { be = j }
                        }
                    }
                    Stage1XirInstr.i_jump_if_false(payload: p) => {
                        if p.label == lbl then { target_count += 1 }
                    }
                    Stage1XirInstr.i_jump_if_true(payload: p) => {
                        if p.label == lbl then { target_count += 1 }
                    }
                    _ => { }
                }
                j += 1
            }
            if target_count == 1 and be > li + 2 then {
                let mutable ok = true
                let mutable cond_jump = -1
                let mutable cond_label = 0
                let mutable push_count = 0
                let mutable list_slot = -1
                let mutable cond_slot = -1
                let mutable k = li + 1
                while k < be and ok {
                    when body[k] is {
                        Stage1XirInstr.i_const_int(payload: _p) => { }
                        Stage1XirInstr.i_const_bool(payload: _p) => { }
                        Stage1XirInstr.i_const_char(payload: _p) => { }
                        Stage1XirInstr.i_const_float_bits(payload: _p) => { }
                        Stage1XirInstr.i_const_unit(dst: _d) => { }
                        Stage1XirInstr.i_const_none(dst: _d) => { }
                        Stage1XirInstr.i_move(payload: _p) => { }
                        Stage1XirInstr.i_unary(payload: _p) => { }
                        Stage1XirInstr.i_binary(payload: _p) => { }
                        Stage1XirInstr.i_method_call(payload: p) => {
                            if p.name == "push" and p.args.length() == 1 then {
                                push_count += 1
                                list_slot = p.receiver
                            } else {
                                ok = false
                            }
                        }
                        Stage1XirInstr.i_jump_if_false(payload: p) => {
                            if cond_jump >= 0 then { ok = false }
                            else {
                                cond_jump = k
                                cond_label = p.label
                                cond_slot = p.src
                            }
                        }
                        _ => { ok = false }
                    }
                    k += 1
                }
                if ok and push_count == 1 and cond_jump > li then {
                    // verify exit label is after loop
                    let mutable exit_after = false
                    let mutable ej = be + 1
                    while ej < body.length() {
                        when body[ej] is {
                            Stage1XirInstr.i_label(label: el) => {
                                if el == cond_label then { exit_after = true }
                            }
                            _ => { }
                        }
                        ej += 1
                    }
                    if not exit_after then { ok = false }
                } else {
                    ok = false
                }
                if ok then {
                    // find comparison defining cond_slot with op < or <=
                    let mutable iv_slot = -1
                    let mutable bound_slot = -1
                    let mutable incl = false
                    let mutable k = li + 1
                    while k < cond_jump {
                        when body[k] is {
                            Stage1XirInstr.i_binary(payload: p) => {
                                if p.dst == cond_slot and (p.op == "<" or p.op == "<=") then {
                                    iv_slot = p.left
                                    bound_slot = p.right
                                    if p.op == "<=" then { incl = true }
                                }
                            }
                            _ => { }
                        }
                        k += 1
                    }
                    if iv_slot < 0 or bound_slot < 0 or iv_slot == bound_slot or list_slot < 0 then {
                        ok = false
                    }
                    if ok then {
                        // symbolic block-local evaluation to prove iv final value == iv+1
                        let mutable ek: [integer] = []
                        let mutable ev: [integer] = []
                        let mutable si = 0
                        while si < nslots {
                            ek.push(0)
                            ev.push(0)
                            si += 1
                        }
                        if iv_slot < nslots then { ek[iv_slot] = 1 }
                        let mutable k = li + 1
                        while k < be {
                            when body[k] is {
                                Stage1XirInstr.i_const_int(payload: p) => {
                                    if p.dst >= 0 and p.dst < nslots then {
                                        ek[p.dst] = 3
                                        ev[p.dst] = p.value
                                    }
                                }
                                Stage1XirInstr.i_move(payload: p) => {
                                    if p.dst >= 0 and p.dst < nslots and p.src >= 0 and p.src < nslots then {
                                        ek[p.dst] = ek[p.src]
                                        ev[p.dst] = ev[p.src]
                                    } else if p.dst >= 0 and p.dst < nslots then {
                                        ek[p.dst] = 0
                                    }
                                }
                                Stage1XirInstr.i_binary(payload: p) => {
                                    let mutable rk = 0
                                    let mutable rv = 0
                                    if p.dst >= 0 and p.dst < nslots then {
                                        if p.op == "+" then {
                                            if p.left >= 0 and p.left < nslots and p.right >= 0 and p.right < nslots then {
                                                if ek[p.left] == 1 and ek[p.right] == 3 and ev[p.right] == 1 then {
                                                    rk = 2
                                                } else if ek[p.right] == 1 and ek[p.left] == 3 and ev[p.left] == 1 then {
                                                    rk = 2
                                                } else if ek[p.left] == 3 and ek[p.right] == 3 then {
                                                    rk = 3
                                                    rv = ev[p.left] + ev[p.right]
                                                }
                                            }
                                        }
                                        ek[p.dst] = rk
                                        ev[p.dst] = rv
                                    }
                                }
                                Stage1XirInstr.i_method_call(payload: p) => {
                                    if p.dst >= 0 and p.dst < nslots then { ek[p.dst] = 0 }
                                    if p.receiver == bound_slot or p.receiver == iv_slot then { ok = false }
                                }
                                Stage1XirInstr.i_const_bool(payload: p) => {
                                    if p.dst >= 0 and p.dst < nslots then { ek[p.dst] = 0 }
                                }
                                Stage1XirInstr.i_const_char(payload: p) => {
                                    if p.dst >= 0 and p.dst < nslots then { ek[p.dst] = 0 }
                                }
                                Stage1XirInstr.i_const_float_bits(payload: p) => {
                                    if p.dst >= 0 and p.dst < nslots then { ek[p.dst] = 0 }
                                }
                                Stage1XirInstr.i_const_unit(dst: d) => {
                                    if d >= 0 and d < nslots then { ek[d] = 0 }
                                }
                                Stage1XirInstr.i_const_none(dst: d) => {
                                    if d >= 0 and d < nslots then { ek[d] = 0 }
                                }
                                Stage1XirInstr.i_unary(payload: p) => {
                                    if p.dst >= 0 and p.dst < nslots then { ek[p.dst] = 0 }
                                }
                                _ => { }
                            }
                            k += 1
                        }
                        if iv_slot >= nslots or ek[iv_slot] != 2 then { ok = false }
                        // bound slot must not be modified in body
                        let mutable k2 = li + 1
                        while k2 < be {
                            when body[k2] is {
                                Stage1XirInstr.i_move(payload: p) => { if p.dst == bound_slot then { ok = false } }
                                Stage1XirInstr.i_binary(payload: p) => { if p.dst == bound_slot then { ok = false } }
                                Stage1XirInstr.i_method_call(payload: p) => { if p.dst == bound_slot then { ok = false } }
                                _ => { }
                            }
                            k2 += 1
                        }
                        if ok then {
                            out.push(Stage1EmitLlvmPushLoop(
                                plv_instr: li,
                                plv_list_slot: list_slot,
                                plv_iv_slot: iv_slot,
                                plv_bound_slot: bound_slot,
                                plv_inclusive: incl))
                        }
                    }
                }
            }
        }
        li += 1
    }
    return out
}

function stage1_emit_llvm_emit_function_body(
    prog: Stage1XirProgram,
    strings: [string],
    global_is_string: [boolean],
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn: Stage1XirFunc,
    fn_index: integer,
    symbol_name: string,
    linkage: string,
    ret_type: string,
    init_void: boolean) -> string {
    let labels = stage1_emit_llvm_collect_labels(fn, fn_index)
    let pslots = stage1_emit_llvm_pointer_slots(fn)
    let mutable persistent = false
    if mod_st.uses_gc and fn.xnslots > 384 and pslots.length() > 0 then {
        persistent = true
    }
    let mutable liveness = Stage1EmitLlvmLiveness(ll_roots: [], ll_max_roots: 0)
    if not persistent then {
        liveness = stage1_emit_llvm_compute_liveness(fn)
    }
    let mutable out = new_string_builder()
    let mutable st = Stage1EmitLlvmState(
        next_temp: 0,
        next_block: 0,
        uses_trap: false,
        slot_is_string: stage1_emit_llvm_bool_slots(fn.xnslots),
        slot_list_is_string: stage1_emit_llvm_bool_slots(fn.xnslots),
        slot_iter_string: stage1_emit_llvm_bool_slots(fn.xnslots),
        slot_is_map: stage1_emit_llvm_bool_slots(fn.xnslots),
        slot_is_builder: stage1_emit_llvm_bool_slots(fn.xnslots),
        slot_maybe_string: stage1_emit_llvm_bool_slots(fn.xnslots),
        slot_is_thrown: stage1_emit_llvm_bool_slots(fn.xnslots),
        global_is_string: global_is_string,
        choice_track: stage1_emit_llvm_choice_track_new(fn.xnslots),
        string_info: mod_st.string_info,
        map_info: mod_st.map_info,
        fn_index: fn_index,
        gc_root_slots: [],
        gc_persistent: persistent)
    if fn_index >= 0 and fn_index < mod_st.string_info.lsi_summaries.length() then {
        let ssum = mod_st.string_info.lsi_summaries[fn_index]
        let mutable pseed = 0
        while pseed < fn.xparams.length() and pseed < ssum.ssm_params.length() {
            let ps = fn.xparams[pseed]
            if ps >= 0 and ps < fn.xnslots then {
                let mutable ps_str = ssum.ssm_params[pseed]
                let mutable ps_lstr = ssum.ssm_param_lists[pseed]
                if stage1_emit_llvm_kind_is_known_value(stage1_emit_llvm_slot_kind_at(fn, ps)) then {
                    ps_str = false
                    ps_lstr = false
                }
                st.slot_is_string[ps] = ps_str
                st.slot_list_is_string[ps] = ps_lstr
            }
            pseed += 1
        }
    }
    if fn_index >= 0 and fn_index < mod_st.map_info.lmi_summaries.length() then {
        let msum = mod_st.map_info.lmi_summaries[fn_index]
        let mutable mseed = 0
        while mseed < fn.xparams.length() and mseed < msum.msm_params.length() {
            let ps = fn.xparams[mseed]
            if ps >= 0 and ps < fn.xnslots and msum.msm_params[mseed] then {
                st.slot_is_map[ps] = true
            }
            mseed += 1
        }
    }
    if fn.xnaked then {
        out.append("define ")
        out.append(linkage)
        out.append(ret_type)
        out.append(" @")
        out.append(symbol_name)
        out.append("(")
        let mutable np = 0
        while np < fn.xparams.length() {
            if np > 0 then { out.append(", ") }
            out.append(stage1_emit_llvm_slot_llvm_type(fn, fn.xparams[np]))
            out.append(" %p")
            out.append(string(np))
            np += 1
        }
        out.append(") naked noinline {{\nentry:\n")
        let mutable ni = 0
        while ni < fn.xbody.length() {
            when fn.xbody[ni] is {
                Stage1XirInstr.i_inline_asm(payload: p) => {
                    let tpl = stage1_emit_llvm_asm_template_convert(p.template, p.outputs.length(), 0)
                    out.append("  call void asm sideeffect ")
                    stage1_emit_llvm_append_quoted_string(out, tpl)
                    out.append(", \"\"()\n")
                }
                _ => { }
            }
            ni += 1
        }
        out.append("  unreachable\n}}\n")
        return out.to_string()
    }
    out.append("define ")
    out.append(linkage)
    out.append(ret_type)
    out.append(" @")
    out.append(symbol_name)
    out.append("(")
    let mutable p = 0
    while p < fn.xparams.length() {
        if p > 0 then {
            out.append(", ")
        }
        out.append(stage1_emit_llvm_slot_llvm_type(fn, fn.xparams[p]))
        out.append(" %p")
        out.append(string(p))
        p += 1
    }
    out.append(")")
    if stage1_emit_llvm_func_is_noreturn(fn) then {
        out.append(" noreturn")
    }
    if not mod_st.is_release then {
        out.append(" #0")
    }
    out.append(" {{\n")
    out.append("entry:\n")
    let mutable s = 0
    while s < fn.xnslots {
        out.append("  %slot")
        out.append(string(s))
        out.append(" = alloca ")
        out.append(stage1_emit_llvm_slot_llvm_type(fn, s))
        out.append("\n")
        s += 1
    }
    if persistent then {
        out.append("  %gc_rootframe = alloca [3 x i64], align 8\n")
        out.append("  %gc_slotptrs = alloca [")
        out.append(string(pslots.length()))
        out.append(" x i64], align 8\n")
        let mutable pk = 0
        while pk < pslots.length() {
            let sl = pslots[pk]
            out.append("  store i64 0, ptr %slot")
            out.append(string(sl))
            out.append("\n")
            let ap = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(ap)
            out.append(" = getelementptr i64, ptr %gc_slotptrs, i64 ")
            out.append(string(pk))
            out.append("\n")
            let spv = stage1_emit_llvm_fresh_temp(st)
            out.append("  ")
            out.append(spv)
            out.append(" = ptrtoint ptr %slot")
            out.append(string(sl))
            out.append(" to i64\n")
            out.append("  store i64 ")
            out.append(spv)
            out.append(", ptr ")
            out.append(ap)
            out.append("\n")
            pk += 1
        }
        let rprev = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(rprev)
        out.append(" = load i64, ptr @x_gc_frames\n")
        out.append("  store i64 ")
        out.append(rprev)
        out.append(", ptr %gc_rootframe\n")
        let rcp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(rcp)
        out.append(" = getelementptr i64, ptr %gc_rootframe, i64 1\n")
        out.append("  store i64 -")
        out.append(string(pslots.length()))
        out.append(", ptr ")
        out.append(rcp)
        out.append("\n")
        let rpp = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(rpp)
        out.append(" = getelementptr i64, ptr %gc_rootframe, i64 2\n")
        let rpv = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(rpv)
        out.append(" = ptrtoint ptr %gc_slotptrs to i64\n")
        out.append("  store i64 ")
        out.append(rpv)
        out.append(", ptr ")
        out.append(rpp)
        out.append("\n")
        let rfi = stage1_emit_llvm_fresh_temp(st)
        out.append("  ")
        out.append(rfi)
        out.append(" = ptrtoint ptr %gc_rootframe to i64\n")
        out.append("  store i64 ")
        out.append(rfi)
        out.append(", ptr @x_gc_frames\n")
    } else if liveness.ll_max_roots > 0 then {
        out.append("  %gc_rootframe = alloca [")
        out.append(string(2 + liveness.ll_max_roots))
        out.append(" x i64], align 8\n")
    }
    p = 0
    while p < fn.xparams.length() {
        out.append("  store ")
        out.append(stage1_emit_llvm_slot_llvm_type(fn, fn.xparams[p]))
        out.append(" %p")
        out.append(string(p))
        out.append(", ptr %slot")
        out.append(string(fn.xparams[p]))
        out.append("\n")
        p += 1
    }
    let push_loops = stage1_emit_llvm_analyze_push_loops(fn)
    let mutable terminated = false
    let mutable i = 0
    while i < fn.xbody.length() {
        let instr = fn.xbody[i]
        let mutable is_label = false
        let mutable label_id = 0
        when instr is {
            Stage1XirInstr.i_label(label: lbl) => {
                is_label = true
                label_id = lbl
            }
            _ => { }
        }
        if is_label then {
            if not terminated then {
                let mutable pending = -1
                let mutable pli = 0
                while pli < push_loops.length() {
                    if push_loops[pli].plv_instr == i then { pending = pli }
                    pli += 1
                }
                if pending >= 0 then {
                    let pl = push_loops[pending]
                    let ivv = stage1_emit_llvm_emit_load(out, st, fn, pl.plv_iv_slot)
                    let bvv = stage1_emit_llvm_emit_load(out, st, fn, pl.plv_bound_slot)
                    let extra = stage1_emit_llvm_emit_bin_inst(out, st, "sub", "i64", bvv, ivv)
                    let mutable ex = extra
                    if pl.plv_inclusive then {
                        ex = stage1_emit_llvm_emit_bin_inst(out, st, "add", "i64", extra, "1")
                    }
                    let pos = stage1_emit_llvm_emit_icmp_bool(out, st, "sgt", ex, "0")
                    let res_lbl = "bb.pres." + string(st.next_block)
                    st.next_block += 1
                    let done_lbl = "bb.pres.done." + string(st.next_block)
                    st.next_block += 1
                    out.append("  br i1 ")
                    out.append(pos)
                    out.append(", label %")
                    out.append(res_lbl)
                    out.append(", label %")
                    out.append(done_lbl)
                    out.append("\n")
                    out.append(res_lbl)
                    out.append(":\n")
                    let lv = stage1_emit_llvm_emit_load(out, st, fn, pl.plv_list_slot)
                    let lp = stage1_emit_llvm_fresh_temp(st)
                    out.append("  ")
                    out.append(lp)
                    out.append(" = inttoptr i64 ")
                    out.append(lv)
                    out.append(" to ptr\n")
                    out.append("  call void @x_list_reserve_extra(ptr ")
                    out.append(lp)
                    out.append(", i64 ")
                    out.append(ex)
                    out.append(")\n")
                    out.append("  br label %")
                    out.append(done_lbl)
                    out.append("\n")
                    out.append(done_lbl)
                    out.append(":\n")
                }
                out.append("  br label %")
                out.append(stage1_emit_llvm_label_name(label_id))
                out.append("\n")
            }
            out.append(stage1_emit_llvm_label_name(label_id))
            out.append(":\n")
            terminated = false
            stage1_emit_llvm_choice_reset_all(st.choice_track)
        } else {
            if terminated then {
                out.append("bb.dead.")
                out.append(string(st.next_block))
                out.append(":\n")
                st.next_block += 1
                terminated = false
            }
            let mutable next_label_opt: Option<integer> = Option.none
            if i + 1 < fn.xbody.length() then {
                when fn.xbody[i + 1] is {
                    Stage1XirInstr.i_label(label: nl) => {
                        next_label_opt = Option.some(value: nl)
                    }
                    _ => { }
                }
            }
            let mutable handled = false
            if init_void then {
                when instr is {
                    Stage1XirInstr.i_return(value: _ret) => {
                        stage1_emit_llvm_gc_pop_persistent(out, st)
                        out.append("  ret void\n")
                        handled = true
                    }
                    _ => { }
                }
            }
            if not handled then {
                st.gc_root_slots = []
                if i < liveness.ll_roots.length() then {
                    st.gc_root_slots = liveness.ll_roots[i]
                }
                stage1_emit_llvm_emit_instr(out, st, mod_st, prog, strings, fn, fn_index, labels, i, instr, next_label_opt)
            }
            when instr is {
                Stage1XirInstr.i_jump(label: _lbl) => {
                    terminated = true
                }
                Stage1XirInstr.i_return(value: _ret) => {
                    terminated = true
                }
                Stage1XirInstr.i_jump_if_false(payload: _p) => {
                    when next_label_opt is {
                        Option.some(value: _nl) => { terminated = true }
                        Option.none => { terminated = false }
                    }
                }
                Stage1XirInstr.i_jump_if_true(payload: _p) => {
                    when next_label_opt is {
                        Option.some(value: _nl) => { terminated = true }
                        Option.none => { terminated = false }
                    }
                }
                Stage1XirInstr.i_jump_if_throw(label: _t) => {
                    when next_label_opt is {
                        Option.some(value: _nl) => { terminated = true }
                        Option.none => { terminated = false }
                    }
                }
                Stage1XirInstr.i_throw(src: _s) => {
                    terminated = true
                }
                Stage1XirInstr.i_rethrow => {
                    terminated = true
                }
                Stage1XirInstr.i_fail(message: _message) => {
                    terminated = true
                }
                _ => { }
            }
        }
        i += 1
    }
    if not terminated then {
        if init_void then {
            stage1_emit_llvm_gc_pop_persistent(out, st)
            out.append("  ret void\n")
        } else {
            stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                fn.xname, fn_index, -1,
                "function '" + fn.xname + "' falls through at end of body without a terminator")
        }
    }
    if st.uses_trap then {
        out.append("bb.trap:\n")
        out.append("  call void @llvm.trap()\n")
        out.append("  unreachable\n")
    }
    out.append("}}\n")
    return out.to_string()
}

function stage1_emit_llvm_emit_function(
    prog: Stage1XirProgram,
    strings: [string],
    global_is_string: [boolean],
    mutable mod_st: Stage1EmitLlvmModuleState,
    fn_index: integer) -> string {
    let fn = prog.functions[fn_index]
    return stage1_emit_llvm_emit_function_body(prog, strings, global_is_string, mod_st, fn, fn_index,
        "x_fn_" + string(fn_index), "", stage1_emit_llvm_ret_llvm_type(fn), false)
}

function stage1_emit_llvm_make_init_func(prog: Stage1XirProgram) -> Stage1XirFunc {
    let mutable nslots = prog.init_slots
    if nslots < 1 then {
        nslots = 1
    }
    let kinds = stage1_emit_llvm_infer_init_kinds(prog)
    return Stage1XirFunc(
        xname: "$init",
        xparams: [],
        xnslots: nslots,
        xbody: prog.init_body,
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: kinds,
        xret_kind: Stage1XirScalarKind.sk_unknown,
        xcapture_count: 0,
        xparam_names: [],
        xnaked: false)
}

function stage1_emit_llvm_emit_init_function(
    prog: Stage1XirProgram,
    strings: [string],
    global_is_string: [boolean],
    mutable mod_st: Stage1EmitLlvmModuleState) -> string {
    let init_fn = stage1_emit_llvm_make_init_func(prog)
    return stage1_emit_llvm_emit_function_body(prog, strings, global_is_string, mod_st, init_fn, -1,
        "x_init", "internal ", "void", true)
}

function stage1_emit_llvm_emit_program_with_triple_mode_gc(
    prog: Stage1XirProgram,
    triple: string,
    is_release: boolean,
    gc_kind: string) -> Result<string, Stage1EmitLlvmError> {
    try {
        stage1_emit_llvm_validate_triple(triple)
        stage1_emit_llvm_validate_program(prog)
        let record_field_kinds = stage1_emit_llvm_analyze_records(prog)
        let choice_field_kinds = stage1_emit_llvm_analyze_choices(prog)
        let uses_print = stage1_emit_llvm_program_uses_print(prog)
        let strings = stage1_emit_llvm_collect_strings(prog)
        let closure_targets = stage1_emit_llvm_collect_closure_targets(prog)
        let (global_is_string, _global_has_nonstring) = stage1_emit_llvm_analyze_init_globals(prog)
        let string_info = stage1_emit_llvm_analyze_string_info(prog)
        let map_info = stage1_emit_llvm_analyze_map_info(prog)
        let uses_gc = stage1_emit_llvm_program_uses_gc(prog)
        let gc_default_mode = stage1_emit_llvm_gc_mode_of(gc_kind)
        let gc_mode_name = stage1_emit_llvm_gc_mode_name(gc_kind)
        let uses_throw = stage1_emit_llvm_program_uses_throw(prog)
        let fn_may_alloc = stage1_emit_llvm_compute_may_alloc(prog)
        let choice_singletons = stage1_emit_llvm_collect_choice_singletons(prog)
        let init_probe_fn = stage1_emit_llvm_make_init_func(prog)
        let init_may_alloc = stage1_emit_llvm_body_may_alloc(prog, init_probe_fn, prog.init_body, fn_may_alloc)
        let mutable mod_st = Stage1EmitLlvmModuleState(
            uses_gc: uses_gc,
            fn_may_alloc: fn_may_alloc,
            init_may_alloc: init_may_alloc,
            choice_singletons: choice_singletons,
            uses_string_eq: false,
            uses_string_cmp: false,
            uses_string_length: false,
            uses_string_offset: false,
            uses_string_get: false,
            uses_string_concat: false,
            uses_string_slice: false,
            uses_int_to_string: false,
            uses_char_to_string: false,
            uses_bool_strings: false,
            uses_string_alloc: false,
            uses_write_string: false,
            uses_records: false,
            uses_record_alloc: false,
            uses_choices: false,
            uses_list: false,
            uses_builder: false,
            uses_realloc: false,
            uses_format_fixed: false,
            uses_float_to_string: false,
            uses_argument: false,
            uses_sqrt: false,
            uses_closure: false,
            uses_throw: false,
            uses_map: false,
            uses_iter: false,
            uses_read_stdin: false,
            uses_rt_tuple: false,
            is_release: is_release,
            closure_targets: closure_targets,
            record_field_kinds: record_field_kinds,
            choice_field_kinds: choice_field_kinds,
            string_info: string_info,
            map_info: map_info)
        let mutable fn_texts: [string] = []
        let mutable fi = 0
        while fi < prog.functions.length() {
            fn_texts.push(stage1_emit_llvm_emit_function(prog, strings, global_is_string, mod_st, fi))
            fi += 1
        }
        let mutable init_text = ""
        if prog.init_body.length() > 0 then {
            init_text = stage1_emit_llvm_emit_init_function(prog, strings, global_is_string, mod_st)
        }
        let mutable main_text = ""
        let mutable has_main = false
        if prog.main_name.length() > 0 then {
            let main_index = stage1_emit_llvm_find_function(prog.functions, prog.main_name)
            if main_index >= 0 then {
                let main_fn = prog.functions[main_index]
                if main_fn.xparams.length() != 0 then {
                    stage1_emit_llvm_fail(Stage1EmitLlvmErrorKind.le_invalid_program,
                        main_fn.xname, main_index, -1,
                        "main function '" + main_fn.xname + "' must not take parameters")
                }
                let mutable returns_status = false
                when main_fn.xret_kind is {
                    Stage1XirScalarKind.sk_int => { returns_status = true }
                    Stage1XirScalarKind.sk_bool => { returns_status = true }
                    Stage1XirScalarKind.sk_char => { returns_status = true }
                    _ => { }
                }
                let mutable mb = new_string_builder()
                mb.append("define i32 @main(i32 %argc, ptr %argv)")
                if not mod_st.is_release then {
                    mb.append(" #0")
                }
                mb.append(" {{\n")
                mb.append("entry:\n")
                mb.append("  %sm = call i32 @_setmode(i32 1, i32 32768)\n")
                mb.append("  call void @x_gc_runtime_init()\n")
                if mod_st.uses_argument then {
                    mb.append("  %argc64 = sext i32 %argc to i64\n")
                    mb.append("  store i64 %argc64, ptr @x_argc\n")
                    mb.append("  store ptr %argv, ptr @x_argv\n")
                }
                if prog.init_body.length() > 0 then {
                    mb.append("  call void @x_init()\n")
                    if uses_throw then {
                        mb.append("  %tf_init = load i64, ptr @x_throw_flag\n")
                        mb.append("  %th_init = icmp ne i64 %tf_init, 0\n")
                        mb.append("  br i1 %th_init, label %bb.unhandled, label %bb.after_init\n")
                        mb.append("bb.after_init:\n")
                    }
                }
                mb.append("  %result = call ")
                mb.append(stage1_emit_llvm_ret_llvm_type(main_fn))
                mb.append(" @x_fn_")
                mb.append(string(main_index))
                mb.append("()\n")
                if uses_throw then {
                    mb.append("  %tf_main = load i64, ptr @x_throw_flag\n")
                    mb.append("  %th_main = icmp ne i64 %tf_main, 0\n")
                    mb.append("  br i1 %th_main, label %bb.unhandled, label %bb.after_main\n")
                    mb.append("bb.after_main:\n")
                }
                if returns_status then {
                    mb.append("  %status = trunc i64 %result to i32\n")
                    mb.append("  ret i32 %status\n")
                } else {
                    mb.append("  ret i32 0\n")
                }
                if uses_throw then {
                    mb.append("bb.unhandled:\n")
                    mb.append("  call void @x_unhandled_throw_main()\n")
                    mb.append("  unreachable\n")
                }
                mb.append("}}\n")
                main_text = mb.to_string()
                has_main = true
            }
        }
        if mod_st.uses_builder then {
            mod_st.uses_int_to_string = true
            mod_st.uses_string_alloc = true
        }
        if mod_st.uses_map then {
            mod_st.uses_list = true
            mod_st.uses_realloc = true
        }
        if mod_st.uses_iter then {
            mod_st.uses_string_length = true
            mod_st.uses_string_get = true
            mod_st.uses_string_offset = true
        }
        let mutable out = new_string_builder()
        out.append("; stage1_emit_llvm: XIR scalar subset (integers, booleans, characters and IEEE-754 doubles; bool is 0/1, char is its code point)\n")
        out.append("; gc: default=" + gc_mode_name + " mode=" + string(gc_default_mode) + " selectable X_GC=lxr|zgc|greentea|datas policy=LXR|ZGC|GREENTEA|DATAS dispatch=@x_gc_dispatch\n")
        out.append("; arithmetic wraps mod 2^64; div/rem/shift and float->int conversions guard invalid operands with llvm.trap\n")
        if mod_st.uses_records then {
            out.append("; records: heap-allocated blocks of i64 field slots referenced by pointer-in-i64 (float fields bitcast to/from double)\n")
        }
        if mod_st.uses_choices then {
            out.append("; choices: heap-allocated tagged blocks (i64 tag = choice_id * 4294967296 + variant_id, then i64 payload slots; float payloads bitcast to/from double)\n")
        }
        out.append("\n")
        if triple.length() > 0 then {
            out.append("target triple = \"")
            out.append(triple)
            out.append("\"\n\n")
        }
        let mutable gai = 0
        while gai < prog.global_asm.length() {
            out.append("module asm ")
            stage1_emit_llvm_append_quoted_string(out, prog.global_asm[gai])
            out.append("\n")
            gai += 1
        }
        if prog.global_asm.length() > 0 then {
            out.append("\n")
        }
        out.append("declare void @llvm.trap()\n")
        out.append("declare void @llvm.memcpy.p0.p0.i64(ptr, ptr, i64, i1)\n")
        out.append("declare double @llvm.fabs.f64(double)\n")
        out.append("declare i32 @_setmode(i32, i32)\n")
        out.append("declare void @exit(i32) noreturn\n\n")
        if uses_print or mod_st.uses_write_string or mod_st.uses_read_stdin or uses_throw then {
            out.append("declare ptr @__acrt_iob_func(i32)\n")
            out.append("declare i64 @fwrite(ptr, i64, i64, ptr)\n")
            out.append("declare i32 @fflush(ptr)\n")
            if mod_st.uses_read_stdin then {
                out.append("declare i64 @fread(ptr, i64, i64, ptr)\n")
                out.append("declare ptr @memcpy(ptr, ptr, i64)\n")
            }
            out.append("\n")
        }
        if mod_st.uses_format_fixed or mod_st.uses_float_to_string then {
            out.append("declare i32 @snprintf(ptr, i64, ptr, ...)\n\n")
        }
        if mod_st.uses_argument then {
            out.append("declare i64 @strtoll(ptr, ptr, i32)\n")
            out.append("declare i64 @strlen(ptr)\n\n")
        }
        if mod_st.uses_closure then {
            out.append(stage1_emit_llvm_closure_dispatch_text(prog, mod_st.closure_targets))
            out.append("\n")
        }
        if mod_st.uses_sqrt then {
            out.append("declare double @llvm.sqrt.f64(double)\n\n")
        }
        if mod_st.uses_record_alloc or mod_st.uses_string_alloc or mod_st.uses_list or mod_st.uses_builder or mod_st.uses_map or mod_st.uses_iter or mod_st.uses_read_stdin then {
            out.append("declare ptr @calloc(i64, i64)\n\n")
        }
        out.append("declare ptr @malloc(i64)\n\n")
        out.append("declare ptr @realloc(ptr, i64)\n\n")
        out.append("declare void @free(ptr)\n\n")
        out.append("declare ptr @getenv(ptr)\n")
        out.append("declare i32 @strcmp(ptr, ptr)\n")
        if not mod_st.uses_argument then {
            out.append("declare i64 @strlen(ptr)\n")
        }
        out.append("declare ptr @fopen(ptr, ptr)\n")
        out.append("declare i32 @fclose(ptr)\n")
        if not mod_st.uses_read_stdin then {
            out.append("declare i64 @fread(ptr, i64, i64, ptr)\n")
        }
        out.append("\n")
        out.append(stage1_emit_llvm_str_view_helper_text())
        out.append("\n")
        if mod_st.uses_record_alloc or mod_st.uses_builder then {
            out.append(stage1_emit_llvm_record_alloc_helper_text())
            out.append("\n")
        }
        if mod_st.uses_string_alloc or mod_st.uses_builder then {
            out.append(stage1_emit_llvm_str_alloc_helper_text())
            out.append("\n")
        }
        if uses_print or mod_st.uses_write_string or mod_st.uses_read_stdin then {
            out.append(stage1_emit_llvm_io_helpers_text())
            out.append("\n")
        }
        if uses_throw then {
            out.append(stage1_emit_llvm_unhandled_throw_helper_text())
            out.append("\n")
        }
        if mod_st.uses_read_stdin then {
            out.append(stage1_emit_llvm_read_stdin_helper_text())
            out.append("\n")
        }
        if mod_st.uses_argument then {
            out.append(stage1_emit_llvm_argument_helpers_text())
            out.append("\n")
        }
        if mod_st.uses_list then {
            out.append(stage1_emit_llvm_list_helpers_text())
            out.append("\n")
            out.append(stage1_emit_llvm_list_contains_helper_text())
            out.append("\n")
        }
        if mod_st.uses_iter then {
            out.append(stage1_emit_llvm_iter_helpers_text())
            out.append("\n")
        }
        if mod_st.uses_map then {
            out.append(stage1_emit_llvm_map_helpers_text())
            out.append("\n")
        }
        if mod_st.uses_builder then {
            out.append(stage1_emit_llvm_builder_helpers_text())
            out.append("\n")
            out.append(stage1_emit_llvm_builder_write_helper_text())
            out.append("\n")
        }
        if mod_st.uses_format_fixed then {
            out.append(stage1_emit_llvm_format_fixed_helper_text())
            out.append("\n")
        }
        if mod_st.uses_float_to_string then {
            out.append(stage1_emit_llvm_float_to_string_helper_text())
            out.append("\n")
        }
        let mutable helpers: [string] = []
        if mod_st.uses_string_eq then {
            helpers.push(stage1_emit_llvm_string_eq_helper_text())
        }
        if mod_st.uses_string_cmp then {
            helpers.push(stage1_emit_llvm_string_cmp_helper_text())
        }
        if mod_st.uses_string_length or mod_st.uses_string_slice then {
            helpers.push(stage1_emit_llvm_string_length_helper_text())
        }
        if mod_st.uses_string_offset then {
            helpers.push(stage1_emit_llvm_string_offset_helper_text())
        }
        if mod_st.uses_string_get then {
            helpers.push(stage1_emit_llvm_string_get_helper_text())
        }
        if mod_st.uses_string_concat then {
            helpers.push(stage1_emit_llvm_string_concat_helper_text())
        }
        if mod_st.uses_string_slice then {
            helpers.push(stage1_emit_llvm_string_slice_helper_text())
        }
        if mod_st.uses_int_to_string then {
            helpers.push(stage1_emit_llvm_i64_to_string_helper_text())
        }
        if mod_st.uses_char_to_string then {
            helpers.push(stage1_emit_llvm_char_to_string_helper_text())
        }
        if helpers.length() > 0 then {
            let mutable hi = 0
            while hi < helpers.length() {
                if hi > 0 then {
                    out.append("\n")
                }
                out.append(helpers[hi])
                hi += 1
            }
            out.append("\n")
        }
        out.append(stage1_emit_llvm_gc_runtime_text(prog, gc_default_mode))
        out.append("\n")
        let mutable csi = 0
        while csi < mod_st.choice_singletons.length() {
            out.append("@x_choice_sing_")
            out.append(string(csi))
            out.append(" = private unnamed_addr constant [1 x i64] [i64 ")
            out.append(string(mod_st.choice_singletons[csi].cs_tag))
            out.append("], align 8\n")
            csi += 1
        }
        let mutable g = 0
        while g < strings.length() {
            out.append(stage1_emit_llvm_string_global_text(g, strings[g]))
            g += 1
        }
        out.append("@x_throw_flag = internal global i64 0\n")
        out.append("@x_thrown_tag = internal global i64 0\n")
        out.append("@x_thrown_val = internal global i64 0\n")
        out.append("@x_str_get_last_ptr = internal global ptr null\n")
        out.append("@x_str_get_last_idx = internal global i64 -1\n")
        out.append("@x_str_get_last_off = internal global i64 0\n")
        out.append("@x_str_len_last_ptr = internal global ptr null\n")
        out.append("@x_str_len_last_val = internal global i64 0\n")
        out.append("@x_off_last_ptr = internal global ptr null\n")
        out.append("@x_off_last_cp = internal global i64 -1\n")
        out.append("@x_off_last_byte = internal global i64 0\n")
        out.append("@x_small_str_ptr = internal global ptr null\n")
        out.append("@x_small_str_ascii = internal global i64 0\n")
        out.append("@x_large_str_ptr = internal global ptr null\n")
        out.append("@x_large_str_ascii = internal global i64 0\n")
        if mod_st.uses_bool_strings then {
            out.append("@x_bool_str_true = private unnamed_addr constant {{ i64, i64, [4 x i8] }} {{ i64 1, i64 4, [4 x i8] c\"true\" }}, align 8\n")
            out.append("@x_bool_str_false = private unnamed_addr constant {{ i64, i64, [5 x i8] }} {{ i64 1, i64 5, [5 x i8] c\"false\" }}, align 8\n")
        }
        if uses_print or mod_st.uses_write_string then {
            out.append("@x_nl = private unnamed_addr constant [1 x i8] c\"\\0A\"\n")
        }
        if mod_st.uses_format_fixed then {
            out.append("@x_fmt_fixed = private unnamed_addr constant [5 x i8] c\"%.*f\\00\"\n")
        }
        if mod_st.uses_float_to_string then {
            out.append("@x_fmt_g = private unnamed_addr constant [6 x i8] c\"%.15g\\00\"\n")
        }
        if mod_st.uses_argument then {
            out.append("@x_argc = internal global i64 0\n")
            out.append("@x_argv = internal global ptr null\n")
        }
        if mod_st.uses_rt_tuple then {
            out.append("@x_rt_ok_tuple = internal global [2 x i64] zeroinitializer, align 8\n")
        }
        let mutable gi = 0
        while gi < prog.globals.length() {
            out.append(stage1_emit_llvm_program_global_text(gi, prog.global_kinds[gi]))
            gi += 1
        }
        if (strings.length() > 0 or prog.globals.length() > 0 or mod_st.uses_bool_strings) and (prog.functions.length() > 0 or prog.init_body.length() > 0) then {
            out.append("\n")
        }
        let mutable sections = 0
        let mutable i = 0
        while i < prog.functions.length() {
            if sections > 0 then {
                out.append("\n")
            }
            out.append(fn_texts[i])
            sections += 1
            i += 1
        }
        if prog.init_body.length() > 0 then {
            if sections > 0 then {
                out.append("\n")
            }
            out.append(init_text)
            sections += 1
        }
        if has_main then {
            if sections > 0 then {
                out.append("\n")
            }
            out.append(main_text)
            sections += 1
        }
        let mutable result_text = out.to_string()
        if mod_st.is_release then {
            result_text = stage1_emit_llvm_replace_all(result_text, " = getelementptr ", " = getelementptr inbounds ")
        } else {
            result_text = result_text + "\nattributes #0 = {{ noinline optnone \"frame-pointer\"=\"all\" }}\n"
            result_text = result_text + "!llvm.dbg.cu = !{{!0}}\n"
            result_text = result_text + "!llvm.module.flags = !{{!1}}\n"
            result_text = result_text + "!0 = distinct !DICompileUnit(language: DW_LANG_C99, file: !2, emissionKind: NoDebug)\n"
            result_text = result_text + "!1 = !{{i32 2, !\"Debug Info Version\", i32 3}}\n"
            result_text = result_text + "!2 = !DIFile(filename: \"x.ll\", directory: \".\")\n"
        }
        if stage1_emit_llvm_find_text(result_text, "!tbaa !") >= 0 then {
            result_text = result_text + "\n" + stage1_emit_llvm_tbaa_metadata_text()
        }
        return Result.ok(value: result_text)
    } catch err: Stage1EmitLlvmError {
        return Result.error(problem: err)
    }
    return Result.error(problem: Stage1EmitLlvmError(
        kind: Stage1EmitLlvmErrorKind.le_invalid_program,
        function_name: "",
        function_index: -1,
        instr_index: -1,
        message: "unreachable"))
}

function stage1_emit_llvm_emit_program_with_triple_mode(
    prog: Stage1XirProgram,
    triple: string,
    is_release: boolean) -> Result<string, Stage1EmitLlvmError> {
    return stage1_emit_llvm_emit_program_with_triple_mode_gc(prog, triple, is_release, "lxr")
}

// ---------------------------------------------------------------- XVal fast paths

// General-purpose runtime fast paths for the uniform XVal LLVM backend.
// These are emitted only for release builds and are attached to the end of
// the module produced by stage1_emit_llvm_xval.  Every fast path checks the
// same NaN-boxed tags / object layout as the frozen runtime and falls back to
// the original helper whenever the fast preconditions do not hold, so the
// observable semantics (including panics, overflow boxing, UTF-8 handling and
// GC accounting) are unchanged.
function stage1_emit_llvm_xval_fast_ir_text() -> string {
    return `@x_fast_oom = private unnamed_addr constant [14 x i8] c"out of memory\00", align 1
attributes #40 = { noinline nounwind uwtable }

define internal i64 @x_fast_unbox_i48(i64 %v) #26 {
entry:
  %s = shl i64 %v, 16
  %r = ashr i64 %s, 16
  ret i64 %r
}

define internal i1 @x_fast_fits_i48(i64 %x) #26 {
entry:
  %s = shl i64 %x, 16
  %r = ashr i64 %s, 16
  %ok = icmp eq i64 %r, %x
  ret i1 %ok
}

define internal i64 @x_fast_pack_i48(i64 %x) #26 {
entry:
  %m = and i64 %x, 281474976710655
  %r = or i64 -1970324836974592, %m
  ret i64 %r
}

define internal i64 @x_fast_ptr_val(ptr %p) #26 {
entry:
  %pi = ptrtoint ptr %p to i64
  %m = and i64 %pi, 281474976710655
  %r = or i64 -2251799813685248, %m
  ret i64 %r
}

define internal i64 @x_fast_box_int(i64 %v) #26 {
entry:
  %lo = icmp sge i64 %v, -140737488355328
  %hi = icmp sle i64 %v, 140737488355327
  %ok = and i1 %lo, %hi
  br i1 %ok, label %fast, label %slow
fast:
  %r = call i64 @x_fast_pack_i48(i64 %v)
  ret i64 %r
slow:
  %r2 = call i64 @x_int_slow(i64 %v)
  ret i64 %r2
}

define internal i64 @x_fast_bool(i1 %c) #26 {
entry:
  %z = zext i1 %c to i64
  %r = add i64 -1407374883553280, %z
  ret i64 %r
}

define internal i64 @x_fast_char(i32 %c) #26 {
entry:
  %z = zext i32 %c to i64
  %m = and i64 %z, 2097151
  %r = or i64 -1688849860263936, %m
  ret i64 %r
}

define internal i64 @x_fast_add(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %s = add i64 %xa, %xb
  %ok = call i1 @x_fast_fits_i48(i64 %s)
  br i1 %ok, label %fast, label %slow
fast:
  %r = call i64 @x_fast_pack_i48(i64 %s)
  ret i64 %r
slow:
  %r2 = call i64 @x_add(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_sub(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %s = sub i64 %xa, %xb
  %ok = call i1 @x_fast_fits_i48(i64 %s)
  br i1 %ok, label %fast, label %slow
fast:
  %r = call i64 @x_fast_pack_i48(i64 %s)
  ret i64 %r
slow:
  %r2 = call i64 @x_sub(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_mul(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %s = mul i64 %xa, %xb
  %ok = call i1 @x_fast_fits_i48(i64 %s)
  br i1 %ok, label %fast, label %slow
fast:
  %r = call i64 @x_fast_pack_i48(i64 %s)
  ret i64 %r
slow:
  %r2 = call i64 @x_mul(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_div(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %nz = icmp ne i64 %xb, 0
  br i1 %nz, label %do, label %slow
do:
  %q = sdiv i64 %xa, %xb
  %ok = call i1 @x_fast_fits_i48(i64 %q)
  br i1 %ok, label %fast, label %slow
fast:
  %r = call i64 @x_fast_pack_i48(i64 %q)
  ret i64 %r
slow:
  %r2 = call i64 @x_div(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_mod(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %nz = icmp ne i64 %xb, 0
  br i1 %nz, label %do, label %slow
do:
  %q = srem i64 %xa, %xb
  %ok = call i1 @x_fast_fits_i48(i64 %q)
  br i1 %ok, label %fast, label %slow
fast:
  %r = call i64 @x_fast_pack_i48(i64 %q)
  ret i64 %r
slow:
  %r2 = call i64 @x_mod(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_bitand(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %s = and i64 %xa, %xb
  %ok = call i1 @x_fast_fits_i48(i64 %s)
  br i1 %ok, label %fast, label %slow
fast:
  %r = call i64 @x_fast_pack_i48(i64 %s)
  ret i64 %r
slow:
  %r2 = call i64 @x_bitand(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_bitor(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %s = or i64 %xa, %xb
  %ok = call i1 @x_fast_fits_i48(i64 %s)
  br i1 %ok, label %fast, label %slow
fast:
  %r = call i64 @x_fast_pack_i48(i64 %s)
  ret i64 %r
slow:
  %r2 = call i64 @x_bitor(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_bitxor(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %s = xor i64 %xa, %xb
  %ok = call i1 @x_fast_fits_i48(i64 %s)
  br i1 %ok, label %fast, label %slow
fast:
  %r = call i64 @x_fast_pack_i48(i64 %s)
  ret i64 %r
slow:
  %r2 = call i64 @x_bitxor(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_shl(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %ge0 = icmp sge i64 %xb, 0
  %lt64 = icmp slt i64 %xb, 64
  %shok = and i1 %ge0, %lt64
  br i1 %shok, label %do, label %slow
do:
  %sh = trunc i64 %xb to i32
  %sh64 = zext i32 %sh to i64
  %s = shl i64 %xa, %sh64
  %ok = call i1 @x_fast_fits_i48(i64 %s)
  br i1 %ok, label %fast, label %slow
fast:
  %r = call i64 @x_fast_pack_i48(i64 %s)
  ret i64 %r
slow:
  %r2 = call i64 @x_shl(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_shr(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %ge0 = icmp sge i64 %xb, 0
  %lt64 = icmp slt i64 %xb, 64
  %shok = and i1 %ge0, %lt64
  br i1 %shok, label %do, label %slow
do:
  %sh = trunc i64 %xb to i32
  %sh64 = zext i32 %sh to i64
  %s = ashr i64 %xa, %sh64
  %ok = call i1 @x_fast_fits_i48(i64 %s)
  br i1 %ok, label %fast, label %slow
fast:
  %r = call i64 @x_fast_pack_i48(i64 %s)
  ret i64 %r
slow:
  %r2 = call i64 @x_shr(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_eq(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %c = icmp eq i64 %xa, %xb
  %r = call i64 @x_fast_bool(i1 %c)
  ret i64 %r
slow:
  %r2 = call i64 @x_eq(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_ne(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %c = icmp ne i64 %xa, %xb
  %r = call i64 @x_fast_bool(i1 %c)
  ret i64 %r
slow:
  %r2 = call i64 @x_ne(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_lt(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %c = icmp slt i64 %xa, %xb
  %r = call i64 @x_fast_bool(i1 %c)
  ret i64 %r
slow:
  %r2 = call i64 @x_lt(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_le(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %c = icmp sle i64 %xa, %xb
  %r = call i64 @x_fast_bool(i1 %c)
  ret i64 %r
slow:
  %r2 = call i64 @x_le(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_gt(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %c = icmp sgt i64 %xa, %xb
  %r = call i64 @x_fast_bool(i1 %c)
  ret i64 %r
slow:
  %r2 = call i64 @x_gt(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_ge(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65529
  %ib = icmp eq i64 %tb, 65529
  %both = and i1 %ia, %ib
  br i1 %both, label %int, label %slow
int:
  %xa = call i64 @x_fast_unbox_i48(i64 %a)
  %xb = call i64 @x_fast_unbox_i48(i64 %b)
  %c = icmp sge i64 %xa, %xb
  %r = call i64 @x_fast_bool(i1 %c)
  ret i64 %r
slow:
  %r2 = call i64 @x_ge(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_bool_and(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65531
  %ib = icmp eq i64 %tb, 65531
  %both = and i1 %ia, %ib
  br i1 %both, label %fast, label %slow
fast:
  %r = and i64 %a, %b
  ret i64 %r
slow:
  %r2 = call i64 @x_bool_and(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_bool_or(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %ia = icmp eq i64 %ta, 65531
  %ib = icmp eq i64 %tb, 65531
  %both = and i1 %ia, %ib
  br i1 %both, label %fast, label %slow
fast:
  %r = or i64 %a, %b
  ret i64 %r
slow:
  %r2 = call i64 @x_bool_or(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_not(i64 %a) #26 {
entry:
  %t = lshr i64 %a, 48
  %isb = icmp eq i64 %t, 65531
  br i1 %isb, label %fast, label %slow
fast:
  %r = xor i64 %a, 1
  ret i64 %r
slow:
  %r2 = call i64 @x_not(i64 %a)
  ret i64 %r2
}

define internal i64 @x_fast_neg(i64 %a) #26 {
entry:
  %t = lshr i64 %a, 48
  %isi = icmp eq i64 %t, 65529
  br i1 %isi, label %int, label %slow
int:
  %x = call i64 @x_fast_unbox_i48(i64 %a)
  %n = sub i64 0, %x
  %ok = call i1 @x_fast_fits_i48(i64 %n)
  br i1 %ok, label %fast, label %slow
fast:
  %r = call i64 @x_fast_pack_i48(i64 %n)
  ret i64 %r
slow:
  %r2 = call i64 @x_neg(i64 %a)
  ret i64 %r2
}

define internal i64 @x_fast_pos(i64 %a) #26 {
entry:
  %t = lshr i64 %a, 48
  %isi = icmp eq i64 %t, 65529
  br i1 %isi, label %fast, label %slow
fast:
  ret i64 %a
slow:
  %r = call i64 @x_pos(i64 %a)
  ret i64 %r
}

define internal i64 @x_fast_bitnot(i64 %a) #26 {
entry:
  %t = lshr i64 %a, 48
  %isi = icmp eq i64 %t, 65529
  br i1 %isi, label %fast, label %slow
fast:
  %x = call i64 @x_fast_unbox_i48(i64 %a)
  %n = xor i64 %x, -1
  %r = call i64 @x_fast_pack_i48(i64 %n)
  ret i64 %r
slow:
  %r2 = call i64 @x_bitnot(i64 %a)
  ret i64 %r2
}

define internal i64 @x_fast_convert(i64 %v, i32 %to, i32 %tid) #26 {
entry:
  %isint = icmp eq i32 %to, 1
  br i1 %isint, label %toint, label %chkchar
toint:
  %tag = lshr i64 %v, 48
  %tint = icmp eq i64 %tag, 65529
  br i1 %tint, label %retv, label %tchar
tchar:
  %tagc = icmp eq i64 %tag, 65530
  br i1 %tagc, label %c2i, label %slow
c2i:
  %raw = and i64 %v, 2097151
  %b = call i64 @x_fast_pack_i48(i64 %raw)
  ret i64 %b
chkchar:
  %ischar = icmp eq i32 %to, 4
  br i1 %ischar, label %char4, label %slow
char4:
  %tag4 = lshr i64 %v, 48
  %isc4 = icmp eq i64 %tag4, 65530
  br i1 %isc4, label %retv, label %slow
retv:
  ret i64 %v
slow:
  %r = call i64 @x_convert(i64 %v, i32 %to, i32 %tid)
  ret i64 %r
}

define internal i1 @x_fast_has_throw() #26 {
entry:
  %t = call align 8 ptr @llvm.threadlocal.address.p0(ptr align 8 @x_thread_self)
  %p = getelementptr i8, ptr %t, i64 16
  %v = load i8, ptr %p
  %b = trunc i8 %v to i1
  ret i1 %b
}

define internal void @x_fast_emit_frame_push(ptr %slots, i32 %n, ptr %frame) #26 {
entry:
  %sp = getelementptr i8, ptr %frame, i64 0
  store ptr %slots, ptr %sp
  %np = getelementptr i8, ptr %frame, i64 8
  store i32 %n, ptr %np
  %tls = call align 8 ptr @llvm.threadlocal.address.p0(ptr align 8 @x_thread_self)
  %tp = getelementptr i8, ptr %tls, i64 8
  %prev = load ptr, ptr %tp
  %pp = getelementptr i8, ptr %frame, i64 16
  store ptr %prev, ptr %pp
  store ptr %frame, ptr %tp
  ret void
}

define internal void @x_fast_emit_frame_pop(ptr %frame) #26 {
entry:
  %pp = getelementptr i8, ptr %frame, i64 16
  %prev = load ptr, ptr %pp
  %tls = call align 8 ptr @llvm.threadlocal.address.p0(ptr align 8 @x_thread_self)
  %tp = getelementptr i8, ptr %tls, i64 8
  store ptr %prev, ptr %tp
  ret void
}

define internal i64 @x_slow_typed_field_get(i64 %v, ptr %name, i32 %rid, i32 %idx) #40 {
entry:
  %r = call i64 @x_typed_field_get(i64 %v, ptr %name, i32 %rid, i32 %idx)
  ret i64 %r
}

define internal i64 @x_slow_typed_field_set(i64 %v, ptr %name, i32 %rid, i32 %idx, i64 %val) #40 {
entry:
  %r = call i64 @x_typed_field_set(i64 %v, ptr %name, i32 %rid, i32 %idx, i64 %val)
  ret i64 %r
}

define internal i64 @x_fast_typed_field_get(i64 %v, ptr %name, i32 %rid, i32 %idx) #26 {
entry:
  %tag = lshr i64 %v, 48
  %isp = icmp eq i64 %tag, 65528
  br i1 %isp, label %obj, label %slow
obj:
  %op = and i64 %v, 281474976710655
  %p = inttoptr i64 %op to ptr
  %tp = getelementptr i8, ptr %p, i64 12
  %type = load i32, ptr %tp
  %kind = and i32 %type, 31
  %isk = icmp eq i32 %kind, 9
  %tid = and i32 %type, 2097088
  %tid2 = lshr i32 %tid, 6
  %ist = icmp eq i32 %tid2, %rid
  %ok = and i1 %isk, %ist
  br i1 %ok, label %bounds, label %slow
bounds:
  %nt = load i32, ptr @x_ntype_descs
  %ridok = icmp ult i32 %rid, %nt
  br i1 %ridok, label %bounds2, label %slow
bounds2:
  %rid64 = zext i32 %rid to i64
  %dp = getelementptr %struct.XTypeDesc, ptr @x_type_descs, i64 %rid64
  %nfp = getelementptr %struct.XTypeDesc, ptr %dp, i32 0, i32 2
  %nf = load i32, ptr %nfp
  %idxok = icmp ult i32 %idx, %nf
  br i1 %idxok, label %load, label %slow
load:
  %fbase = getelementptr i8, ptr %p, i64 16
  %idx64 = sext i32 %idx to i64
  %ep = getelementptr i64, ptr %fbase, i64 %idx64
  %val = load i64, ptr %ep
  ret i64 %val
slow:
  %r = call i64 @x_slow_typed_field_get(i64 %v, ptr %name, i32 %rid, i32 %idx)
  ret i64 %r
}

define internal i64 @x_fast_typed_field_set(i64 %v, ptr %name, i32 %rid, i32 %idx, i64 %val) #26 {
entry:
  %tag = lshr i64 %v, 48
  %isp = icmp eq i64 %tag, 65528
  br i1 %isp, label %obj, label %slow
obj:
  %op = and i64 %v, 281474976710655
  %p = inttoptr i64 %op to ptr
  %tp = getelementptr i8, ptr %p, i64 12
  %type = load i32, ptr %tp
  %kind = and i32 %type, 31
  %isk = icmp eq i32 %kind, 9
  %tid = and i32 %type, 2097088
  %tid2 = lshr i32 %tid, 6
  %ist = icmp eq i32 %tid2, %rid
  %ok = and i1 %isk, %ist
  br i1 %ok, label %bounds, label %slow
bounds:
  %nt = load i32, ptr @x_ntype_descs
  %ridok = icmp ult i32 %rid, %nt
  br i1 %ridok, label %bounds2, label %slow
bounds2:
  %rid64 = zext i32 %rid to i64
  %dp = getelementptr %struct.XTypeDesc, ptr @x_type_descs, i64 %rid64
  %nfp = getelementptr %struct.XTypeDesc, ptr %dp, i32 0, i32 2
  %nf = load i32, ptr %nfp
  %idxok = icmp ult i32 %idx, %nf
  br i1 %idxok, label %store, label %slow
store:
  %fbase = getelementptr i8, ptr %p, i64 16
  %idx64 = sext i32 %idx to i64
  %ep = getelementptr i64, ptr %fbase, i64 %idx64
  store i64 %val, ptr %ep
  ret i64 -1125899906842624
slow:
  %r = call i64 @x_slow_typed_field_set(i64 %v, ptr %name, i32 %rid, i32 %idx, i64 %val)
  ret i64 %r
}

define internal i64 @x_fast_index_get(i64 %obj, i64 %idx) #26 {
entry:
  %otag = lshr i64 %obj, 48
  %itag = lshr i64 %idx, 48
  %oisp = icmp eq i64 %otag, 65528
  %iisint = icmp eq i64 %itag, 65529
  %ok = and i1 %oisp, %iisint
  br i1 %ok, label %go, label %slow
go:
  %op = and i64 %obj, 281474976710655
  %pp = inttoptr i64 %op to ptr
  %tp = getelementptr i8, ptr %pp, i64 12
  %type = load i32, ptr %tp
  %kind = and i32 %type, 31
  %ix = call i64 @x_fast_unbox_i48(i64 %idx)
  switch i32 %kind, label %slow [ i32 1, label %str i32 2, label %lgen i32 3, label %lint i32 4, label %ldbl i32 5, label %lchar i32 6, label %lbool ]
str:
  %slenp = getelementptr i8, ptr %pp, i64 24
  %slen = load i64, ptr %slenp
  %sinb = icmp ult i64 %ix, %slen
  br i1 %sinb, label %str2, label %slow
str2:
  %sascp = getelementptr i8, ptr %pp, i64 32
  %sasc = load i8, ptr %sascp
  %sisa = icmp ne i8 %sasc, 0
  br i1 %sisa, label %str3, label %slow
str3:
  %sdpp = getelementptr i8, ptr %pp, i64 16
  %sdp = load ptr, ptr %sdpp
  %sep = getelementptr i8, ptr %sdp, i64 %ix
  %sb = load i8, ptr %sep
  %sbz = zext i8 %sb to i64
  %sch = or i64 -1688849860263936, %sbz
  ret i64 %sch
lgen:
  %glp = getelementptr i8, ptr %pp, i64 24
  %glen = load i64, ptr %glp
  %ginb = icmp ult i64 %ix, %glen
  br i1 %ginb, label %lgen2, label %slow
lgen2:
  %gdpp = getelementptr i8, ptr %pp, i64 16
  %gdp = load ptr, ptr %gdpp
  %gep = getelementptr i64, ptr %gdp, i64 %ix
  %gv = load i64, ptr %gep
  ret i64 %gv
lint:
  %ilp = getelementptr i8, ptr %pp, i64 24
  %ilen = load i64, ptr %ilp
  %iinb = icmp ult i64 %ix, %ilen
  br i1 %iinb, label %lint2, label %slow
lint2:
  %idpp = getelementptr i8, ptr %pp, i64 16
  %idp = load ptr, ptr %idpp
  %iep = getelementptr i64, ptr %idp, i64 %ix
  %iv = load i64, ptr %iep
  %ibox = call i64 @x_fast_box_int(i64 %iv)
  ret i64 %ibox
ldbl:
  %dlp = getelementptr i8, ptr %pp, i64 24
  %dlen = load i64, ptr %dlp
  %dinb = icmp ult i64 %ix, %dlen
  br i1 %dinb, label %ldbl2, label %slow
ldbl2:
  %ddpp = getelementptr i8, ptr %pp, i64 16
  %ddp = load ptr, ptr %ddpp
  %dep = getelementptr i64, ptr %ddp, i64 %ix
  %dbits = load i64, ptr %dep
  %dbig = icmp uge i64 %dbits, -2251799813685248
  %dnorm = select i1 %dbig, i64 9221120237041090560, i64 %dbits
  ret i64 %dnorm
lchar:
  %clp = getelementptr i8, ptr %pp, i64 24
  %clen = load i64, ptr %clp
  %cinb = icmp ult i64 %ix, %clen
  br i1 %cinb, label %lchar2, label %slow
lchar2:
  %cdpp = getelementptr i8, ptr %pp, i64 16
  %cdp = load ptr, ptr %cdpp
  %cep = getelementptr i32, ptr %cdp, i64 %ix
  %cv32 = load i32, ptr %cep
  %cvz = zext i32 %cv32 to i64
  %cvm = and i64 %cvz, 2097151
  %chr = or i64 -1688849860263936, %cvm
  ret i64 %chr
lbool:
  %blp = getelementptr i8, ptr %pp, i64 24
  %blen = load i64, ptr %blp
  %binb = icmp ult i64 %ix, %blen
  br i1 %binb, label %lbool2, label %slow
lbool2:
  %bdpp = getelementptr i8, ptr %pp, i64 16
  %bdp = load ptr, ptr %bdpp
  %bep = getelementptr i8, ptr %bdp, i64 %ix
  %bv8 = load i8, ptr %bep
  %bv1 = and i8 %bv8, 1
  %bvz = zext i8 %bv1 to i64
  %br = add i64 -1407374883553280, %bvz
  ret i64 %br
slow:
  %r = call i64 @x_index_get_slow(i64 %obj, i64 %idx)
  ret i64 %r
}

define internal void @x_fast_index_set(i64 %obj, i64 %idx, i64 %val) #26 {
entry:
  %otag = lshr i64 %obj, 48
  %itag = lshr i64 %idx, 48
  %oisp = icmp eq i64 %otag, 65528
  %iisint = icmp eq i64 %itag, 65529
  %ok = and i1 %oisp, %iisint
  br i1 %ok, label %go, label %slow
go:
  %op = and i64 %obj, 281474976710655
  %pp = inttoptr i64 %op to ptr
  %tp = getelementptr i8, ptr %pp, i64 12
  %type = load i32, ptr %tp
  %kind = and i32 %type, 31
  %ix = call i64 @x_fast_unbox_i48(i64 %idx)
  switch i32 %kind, label %slow [ i32 2, label %lgen i32 3, label %lint i32 4, label %ldbl i32 5, label %lchar i32 6, label %lbool ]
lgen:
  %glp = getelementptr i8, ptr %pp, i64 24
  %glen = load i64, ptr %glp
  %ginb = icmp ult i64 %ix, %glen
  br i1 %ginb, label %lgen2, label %slow
lgen2:
  %gdpp = getelementptr i8, ptr %pp, i64 16
  %gdp = load ptr, ptr %gdpp
  %gep = getelementptr i64, ptr %gdp, i64 %ix
  store i64 %val, ptr %gep
  ret void
lint:
  %vt = lshr i64 %val, 48
  %vint = icmp eq i64 %vt, 65529
  br i1 %vint, label %lint0, label %slow
lint0:
  %ilp = getelementptr i8, ptr %pp, i64 24
  %ilen = load i64, ptr %ilp
  %iinb = icmp ult i64 %ix, %ilen
  br i1 %iinb, label %lint2, label %slow
lint2:
  %raw = call i64 @x_fast_unbox_i48(i64 %val)
  %idpp = getelementptr i8, ptr %pp, i64 16
  %idp = load ptr, ptr %idpp
  %iep = getelementptr i64, ptr %idp, i64 %ix
  store i64 %raw, ptr %iep
  ret void
ldbl:
  %vt2 = lshr i64 %val, 48
  %vdbl = icmp ult i64 %vt2, 65528
  br i1 %vdbl, label %ldbl0, label %slow
ldbl0:
  %dlp = getelementptr i8, ptr %pp, i64 24
  %dlen = load i64, ptr %dlp
  %dinb = icmp ult i64 %ix, %dlen
  br i1 %dinb, label %ldbl2, label %slow
ldbl2:
  %ddpp = getelementptr i8, ptr %pp, i64 16
  %ddp = load ptr, ptr %ddpp
  %dep = getelementptr i64, ptr %ddp, i64 %ix
  store i64 %val, ptr %dep
  ret void
lchar:
  %vt3 = lshr i64 %val, 48
  %vchr = icmp eq i64 %vt3, 65530
  br i1 %vchr, label %lchar0, label %slow
lchar0:
  %clp = getelementptr i8, ptr %pp, i64 24
  %clen = load i64, ptr %clp
  %cinb = icmp ult i64 %ix, %clen
  br i1 %cinb, label %lchar2, label %slow
lchar2:
  %cdpp = getelementptr i8, ptr %pp, i64 16
  %cdp = load ptr, ptr %cdpp
  %cep = getelementptr i32, ptr %cdp, i64 %ix
  %cv32 = trunc i64 %val to i32
  %cvm = and i32 %cv32, 2097151
  store i32 %cvm, ptr %cep
  ret void
lbool:
  %vt4 = lshr i64 %val, 48
  %vbool = icmp eq i64 %vt4, 65531
  br i1 %vbool, label %lbool0, label %slow
lbool0:
  %blp = getelementptr i8, ptr %pp, i64 24
  %blen = load i64, ptr %blp
  %binb = icmp ult i64 %ix, %blen
  br i1 %binb, label %lbool2, label %slow
lbool2:
  %bdpp = getelementptr i8, ptr %pp, i64 16
  %bdp = load ptr, ptr %bdpp
  %bep = getelementptr i8, ptr %bdp, i64 %ix
  %bv8 = trunc i64 %val to i8
  %bv1 = and i8 %bv8, 1
  store i8 %bv1, ptr %bep
  ret void
slow:
  call void @x_index_set_slow_v(i64 %obj, i64 %idx, i64 %val)
  ret void
}

define internal i64 @x_fast_builtin_length(i64 %v) #26 {
entry:
  %tag = lshr i64 %v, 48
  %isp = icmp eq i64 %tag, 65528
  br i1 %isp, label %go, label %slow
go:
  %op = and i64 %v, 281474976710655
  %pp = inttoptr i64 %op to ptr
  %tp = getelementptr i8, ptr %pp, i64 12
  %type = load i32, ptr %tp
  %kind = and i32 %type, 31
  %islist1 = icmp uge i32 %kind, 2
  %islist2 = icmp ule i32 %kind, 6
  %islist = and i1 %islist1, %islist2
  br i1 %islist, label %listlen, label %other
listlen:
  %lp = getelementptr i8, ptr %pp, i64 24
  %len = load i64, ptr %lp
  %r = call i64 @x_fast_box_int(i64 %len)
  ret i64 %r
other:
  %isstr = icmp eq i32 %kind, 1
  br i1 %isstr, label %strlen, label %chkbytes
strlen:
  %ascp = getelementptr i8, ptr %pp, i64 32
  %asc = load i8, ptr %ascp
  %isasc = icmp ne i8 %asc, 0
  br i1 %isasc, label %directlen, label %slow
chkbytes:
  %isbytes = icmp eq i32 %kind, 15
  %isbuilder = icmp eq i32 %kind, 12
  %bldok = or i1 %isbytes, %isbuilder
  br i1 %bldok, label %directlen, label %slow
directlen:
  %dlp = getelementptr i8, ptr %pp, i64 24
  %dlen = load i64, ptr %dlp
  %r2 = call i64 @x_fast_box_int(i64 %dlen)
  ret i64 %r2
slow:
  %r3 = call i64 @x_builtin_length(i64 %v)
  ret i64 %r3
}

define internal i64 @x_fast_builtin_bytes_length(i64 %b) #26 {
entry:
  %tag = lshr i64 %b, 48
  %isp = icmp eq i64 %tag, 65528
  br i1 %isp, label %go, label %slow
go:
  %op = and i64 %b, 281474976710655
  %pp = inttoptr i64 %op to ptr
  %tp = getelementptr i8, ptr %pp, i64 12
  %type = load i32, ptr %tp
  %kind = and i32 %type, 31
  %is15 = icmp eq i32 %kind, 15
  br i1 %is15, label %fast, label %slow
fast:
  %lp = getelementptr i8, ptr %pp, i64 24
  %len = load i64, ptr %lp
  %r = call i64 @x_fast_box_int(i64 %len)
  ret i64 %r
slow:
  %r2 = call i64 @x_builtin_bytes_length(i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_builtin_bytes_get(i64 %b, i64 %i) #26 {
entry:
  %bt = lshr i64 %b, 48
  %it = lshr i64 %i, 48
  %bp = icmp eq i64 %bt, 65528
  %ip = icmp eq i64 %it, 65529
  %ok = and i1 %bp, %ip
  br i1 %ok, label %go, label %slow
go:
  %op = and i64 %b, 281474976710655
  %pp = inttoptr i64 %op to ptr
  %tp = getelementptr i8, ptr %pp, i64 12
  %type = load i32, ptr %tp
  %kind = and i32 %type, 31
  %is15 = icmp eq i32 %kind, 15
  br i1 %is15, label %chk, label %slow
chk:
  %ix = call i64 @x_fast_unbox_i48(i64 %i)
  %lp = getelementptr i8, ptr %pp, i64 24
  %len = load i64, ptr %lp
  %neg = icmp slt i64 %ix, 0
  %ge = icmp sge i64 %ix, %len
  %bad = or i1 %neg, %ge
  br i1 %bad, label %slow, label %fast
fast:
  %dpp = getelementptr i8, ptr %pp, i64 16
  %dp = load ptr, ptr %dpp
  %ep = getelementptr i8, ptr %dp, i64 %ix
  %bv = load i8, ptr %ep
  %bz = zext i8 %bv to i64
  %r = or i64 -1970324836974592, %bz
  ret i64 %r
slow:
  %r2 = call i64 @x_builtin_bytes_get(i64 %b, i64 %i)
  ret i64 %r2
}

define internal i64 @x_fast_builtin_bytes_set(i64 %b, i64 %i, i64 %v) #26 {
entry:
  %bt = lshr i64 %b, 48
  %it = lshr i64 %i, 48
  %vt = lshr i64 %v, 48
  %bp = icmp eq i64 %bt, 65528
  %ip = icmp eq i64 %it, 65529
  %vp = icmp eq i64 %vt, 65529
  %ok1 = and i1 %bp, %ip
  %ok = and i1 %ok1, %vp
  br i1 %ok, label %go, label %slow
go:
  %op = and i64 %b, 281474976710655
  %pp = inttoptr i64 %op to ptr
  %tp = getelementptr i8, ptr %pp, i64 12
  %type = load i32, ptr %tp
  %kind = and i32 %type, 31
  %is15 = icmp eq i32 %kind, 15
  br i1 %is15, label %chk, label %slow
chk:
  %ix = call i64 @x_fast_unbox_i48(i64 %i)
  %vv = call i64 @x_fast_unbox_i48(i64 %v)
  %lp = getelementptr i8, ptr %pp, i64 24
  %len = load i64, ptr %lp
  %neg = icmp slt i64 %ix, 0
  %ge = icmp sge i64 %ix, %len
  %bad1 = or i1 %neg, %ge
  %vneg = icmp slt i64 %vv, 0
  %vgt = icmp sgt i64 %vv, 255
  %bad2 = or i1 %vneg, %vgt
  %bad = or i1 %bad1, %bad2
  br i1 %bad, label %slow, label %fast
fast:
  %dpp = getelementptr i8, ptr %pp, i64 16
  %dp = load ptr, ptr %dpp
  %ep = getelementptr i8, ptr %dp, i64 %ix
  %b8 = trunc i64 %vv to i8
  store i8 %b8, ptr %ep
  ret i64 -1125899906842624
slow:
  %r2 = call i64 @x_builtin_bytes_set(i64 %b, i64 %i, i64 %v)
  ret i64 %r2
}

define internal i64 @x_fast_builtin_bytes_new(i64 %n) #26 {
entry:
  %tag = lshr i64 %n, 48
  %isint = icmp eq i64 %tag, 65529
  br i1 %isint, label %go, label %slow
go:
  %cap = call i64 @x_fast_unbox_i48(i64 %n)
  %neg = icmp slt i64 %cap, 0
  %big = icmp sgt i64 %cap, 1073741824
  %bad = or i1 %neg, %big
  br i1 %bad, label %slow, label %alloc
alloc:
  %p = call ptr @x_bytes_alloc(i64 0, i64 %cap)
  %r = call i64 @x_fast_ptr_val(ptr %p)
  ret i64 %r
slow:
  %r2 = call i64 @x_builtin_bytes_new(i64 %n)
  ret i64 %r2
}

define internal i64 @x_fast_builtin_bytes_from_string(i64 %s) #26 {
entry:
  %tag = lshr i64 %s, 48
  %isp = icmp eq i64 %tag, 65528
  br i1 %isp, label %chk, label %slow
chk:
  %op = and i64 %s, 281474976710655
  %pp = inttoptr i64 %op to ptr
  %tp = getelementptr i8, ptr %pp, i64 12
  %type = load i32, ptr %tp
  %kind = and i32 %type, 31
  %isstr = icmp eq i32 %kind, 1
  br i1 %isstr, label %go, label %slow
go:
  %lp = getelementptr i8, ptr %pp, i64 24
  %len = load i64, ptr %lp
  %dp = getelementptr i8, ptr %pp, i64 16
  %src = load ptr, ptr %dp
  %len1 = add i64 %len, 1
  %bld = call ptr @x_bytes_alloc(i64 %len, i64 %len1)
  %bdpp = getelementptr i8, ptr %bld, i64 16
  %bdp = load ptr, ptr %bdpp
  %gt0 = icmp sgt i64 %len, 0
  br i1 %gt0, label %copy, label %done
copy:
  call void @llvm.memcpy.p0.p0.i64(ptr %bdp, ptr %src, i64 %len, i1 false)
  br label %done
done:
  %r = call i64 @x_fast_ptr_val(ptr %bld)
  ret i64 %r
slow:
  %r2 = call i64 @x_builtin_bytes_from_string(i64 %s)
  ret i64 %r2
}

define internal i64 @x_fast_string_alloc1(ptr %src, i64 %len, i64 %ascii) {
entry:
  %alloc = add i64 %len, 1
  %raw = call ptr @malloc(i64 %alloc)
  %isnull = icmp eq ptr %raw, null
  br i1 %isnull, label %oom, label %copy
oom:
  call void @x_panic(ptr @x_fast_oom)
  unreachable
copy:
  %gt0 = icmp sgt i64 %len, 0
  br i1 %gt0, label %docopy, label %after
docopy:
  call void @llvm.memcpy.p0.p0.i64(ptr %raw, ptr %src, i64 %len, i1 false)
  br label %after
after:
  %term = getelementptr i8, ptr %raw, i64 %len
  store i8 0, ptr %term
  %obj = call ptr @x_obj_alloc(i64 40)
  %tpp = getelementptr i8, ptr %obj, i64 12
  store i32 1, ptr %tpp
  %dpp = getelementptr i8, ptr %obj, i64 16
  store ptr %raw, ptr %dpp
  %lp = getelementptr i8, ptr %obj, i64 24
  store i64 %len, ptr %lp
  %ap = getelementptr i8, ptr %obj, i64 32
  %as8 = trunc i64 %ascii to i8
  store i8 %as8, ptr %ap
  %pay = add i64 %len, 1
  call void @x_payload_add(i64 %pay)
  %res = call i64 @x_fast_ptr_val(ptr %obj)
  ret i64 %res
}

define internal i64 @x_fast_string_alloc2(ptr %src1, i64 %l1, ptr %src2, i64 %l2, i64 %ascii) {
entry:
  %sum = add i64 %l1, %l2
  %alloc = add i64 %sum, 1
  %raw = call ptr @malloc(i64 %alloc)
  %isnull = icmp eq ptr %raw, null
  br i1 %isnull, label %oom, label %copy1
oom:
  call void @x_panic(ptr @x_fast_oom)
  unreachable
copy1:
  %g1 = icmp sgt i64 %l1, 0
  br i1 %g1, label %do1, label %after1
do1:
  call void @llvm.memcpy.p0.p0.i64(ptr %raw, ptr %src1, i64 %l1, i1 false)
  br label %after1
after1:
  %dst2 = getelementptr i8, ptr %raw, i64 %l1
  %g2 = icmp sgt i64 %l2, 0
  br i1 %g2, label %do2, label %after2
do2:
  call void @llvm.memcpy.p0.p0.i64(ptr %dst2, ptr %src2, i64 %l2, i1 false)
  br label %after2
after2:
  %term = getelementptr i8, ptr %raw, i64 %sum
  store i8 0, ptr %term
  %obj = call ptr @x_obj_alloc(i64 40)
  %tpp = getelementptr i8, ptr %obj, i64 12
  store i32 1, ptr %tpp
  %dpp = getelementptr i8, ptr %obj, i64 16
  store ptr %raw, ptr %dpp
  %lp = getelementptr i8, ptr %obj, i64 24
  store i64 %sum, ptr %lp
  %ap = getelementptr i8, ptr %obj, i64 32
  %as8 = trunc i64 %ascii to i8
  store i8 %as8, ptr %ap
  %pay = add i64 %sum, 1
  call void @x_payload_add(i64 %pay)
  %res = call i64 @x_fast_ptr_val(ptr %obj)
  ret i64 %res
}

define internal i64 @x_fast_make_string(ptr %src, i64 %len) {
entry:
  br label %scan
scan:
  %i = phi i64 [ 0, %entry ], [ %inext, %next ]
  %done = icmp sge i64 %i, %len
  br i1 %done, label %asc_ok, label %body
body:
  %bp = getelementptr i8, ptr %src, i64 %i
  %ch = load i8, ptr %bp
  %isa = icmp ult i8 %ch, 128
  br i1 %isa, label %next, label %asc_no
next:
  %inext = add i64 %i, 1
  br label %scan
asc_ok:
  br label %mk
asc_no:
  br label %mk
mk:
  %asc = phi i64 [ 1, %asc_ok ], [ 0, %asc_no ]
  %r = call i64 @x_fast_string_alloc1(ptr %src, i64 %len, i64 %asc)
  ret i64 %r
}

define internal i64 @x_fast_concat_strings(i64 %a, i64 %b) #26 {
entry:
  %ta = lshr i64 %a, 48
  %tb = lshr i64 %b, 48
  %pa = icmp eq i64 %ta, 65528
  %pb = icmp eq i64 %tb, 65528
  %both = and i1 %pa, %pb
  br i1 %both, label %chk, label %slow
chk:
  %oa = and i64 %a, 281474976710655
  %ob = and i64 %b, 281474976710655
  %ppa = inttoptr i64 %oa to ptr
  %ppb = inttoptr i64 %ob to ptr
  %tpa = getelementptr i8, ptr %ppa, i64 12
  %typea = load i32, ptr %tpa
  %ka = and i32 %typea, 31
  %is1 = icmp eq i32 %ka, 1
  %tpb = getelementptr i8, ptr %ppb, i64 12
  %typeb = load i32, ptr %tpb
  %kb = and i32 %typeb, 31
  %is2 = icmp eq i32 %kb, 1
  %ok = and i1 %is1, %is2
  br i1 %ok, label %go, label %slow
go:
  %lap = getelementptr i8, ptr %ppa, i64 24
  %la = load i64, ptr %lap
  %lbp = getelementptr i8, ptr %ppb, i64 24
  %lb = load i64, ptr %lbp
  %sum = add i64 %la, %lb
  %wraps = icmp ult i64 %sum, %la
  %neg = icmp slt i64 %sum, 0
  %bad = or i1 %wraps, %neg
  br i1 %bad, label %slow, label %good
good:
  %dap = getelementptr i8, ptr %ppa, i64 16
  %da = load ptr, ptr %dap
  %dbp = getelementptr i8, ptr %ppb, i64 16
  %db = load ptr, ptr %dbp
  %aap = getelementptr i8, ptr %ppa, i64 32
  %aa8 = load i8, ptr %aap
  %abp = getelementptr i8, ptr %ppb, i64 32
  %ab8 = load i8, ptr %abp
  %aaz = zext i8 %aa8 to i64
  %abz = zext i8 %ab8 to i64
  %asc = and i64 %aaz, %abz
  %r = call i64 @x_fast_string_alloc2(ptr %da, i64 %la, ptr %db, i64 %lb, i64 %asc)
  ret i64 %r
slow:
  %r2 = call i64 @x_concat_strings(i64 %a, i64 %b)
  ret i64 %r2
}

define internal i64 @x_fast_slice_get(i64 %v, i64 %start, i64 %stop, i32 %kind) #26 {
entry:
  %isuntil = icmp eq i32 %kind, 1
  br i1 %isuntil, label %chkobj, label %slow
chkobj:
  %tag = lshr i64 %v, 48
  %isp = icmp eq i64 %tag, 65528
  br i1 %isp, label %chkstr, label %slow
chkstr:
  %op = and i64 %v, 281474976710655
  %pp = inttoptr i64 %op to ptr
  %tp = getelementptr i8, ptr %pp, i64 12
  %type = load i32, ptr %tp
  %kind0 = and i32 %type, 31
  %isstr = icmp eq i32 %kind0, 1
  br i1 %isstr, label %chkstart, label %slow
chkstart:
  %sttag = lshr i64 %start, 48
  %stisint = icmp eq i64 %sttag, 65529
  %stisnone = icmp eq i64 %start, -844424930131968
  br i1 %stisint, label %getstart, label %chknone
chknone:
  br i1 %stisnone, label %startzero, label %slow
getstart:
  %sv = call i64 @x_fast_unbox_i48(i64 %start)
  br label %chkstop
startzero:
  br label %chkstop
chkstop:
  %sval = phi i64 [ %sv, %getstart ], [ 0, %startzero ]
  %eptag = lshr i64 %stop, 48
  %episint = icmp eq i64 %eptag, 65529
  br i1 %episint, label %getstop, label %slow
getstop:
  %ev = call i64 @x_fast_unbox_i48(i64 %stop)
  br label %checks
checks:
  %lp = getelementptr i8, ptr %pp, i64 24
  %len = load i64, ptr %lp
  %sneg = icmp slt i64 %sval, 0
  %eneg = icmp slt i64 %ev, 0
  %sgt = icmp sgt i64 %sval, %ev
  %eover = icmp ugt i64 %ev, %len
  %bad1 = or i1 %sneg, %eneg
  %bad2 = or i1 %sgt, %eover
  %bad = or i1 %bad1, %bad2
  br i1 %bad, label %slow, label %chkascii
chkascii:
  %ascp = getelementptr i8, ptr %pp, i64 32
  %asc = load i8, ptr %ascp
  %isasc = icmp ne i8 %asc, 0
  br i1 %isasc, label %chkfull, label %slow
chkfull:
  %iszero = icmp eq i64 %sval, 0
  %isfull = icmp eq i64 %ev, %len
  %same = and i1 %iszero, %isfull
  br i1 %same, label %retorig, label %alloc
retorig:
  ret i64 %v
alloc:
  %n = sub i64 %ev, %sval
  %dpp = getelementptr i8, ptr %pp, i64 16
  %dp = load ptr, ptr %dpp
  %src = getelementptr i8, ptr %dp, i64 %sval
  %r = call i64 @x_fast_string_alloc1(ptr %src, i64 %n, i64 1)
  ret i64 %r
slow:
  %r2 = call i64 @x_slice_get(i64 %v, i64 %start, i64 %stop, i32 %kind)
  ret i64 %r2
}

define internal i64 @x_fast_method_call_id(i64 %recv, i32 %code, i32 %nargs, ptr %args) #26 {
entry:
  %c0 = icmp eq i32 %code, 0
  br i1 %c0, label %mclen, label %chk2
mclen:
  %nc0 = icmp eq i32 %nargs, 0
  br i1 %nc0, label %mclen2, label %slow
mclen2:
  %r0 = call i64 @x_fast_builtin_length(i64 %recv)
  ret i64 %r0
chk2:
  %c2 = icmp eq i32 %code, 2
  br i1 %c2, label %push, label %slow
push:
  %na1 = icmp eq i32 %nargs, 1
  %hasargs = icmp ne ptr %args, null
  %okargs = and i1 %na1, %hasargs
  br i1 %okargs, label %push2, label %slow
push2:
  %rtag = lshr i64 %recv, 48
  %risp = icmp eq i64 %rtag, 65528
  br i1 %risp, label %push3, label %slow
push3:
  %rp = and i64 %recv, 281474976710655
  %rpp = inttoptr i64 %rp to ptr
  %rtp = getelementptr i8, ptr %rpp, i64 12
  %rtype = load i32, ptr %rtp
  %rkind = and i32 %rtype, 31
  %ge2 = icmp uge i32 %rkind, 2
  %le6 = icmp ule i32 %rkind, 6
  %islist = and i1 %ge2, %le6
  br i1 %islist, label %push4, label %slow
push4:
  %valp = getelementptr i64, ptr %args, i64 0
  %val = load i64, ptr %valp
  %lp = getelementptr i8, ptr %rpp, i64 24
  %len = load i64, ptr %lp
  %cp = getelementptr i8, ptr %rpp, i64 32
  %cap = load i64, ptr %cp
  %hasroom = icmp slt i64 %len, %cap
  br i1 %hasroom, label %push5, label %push_grow
push5:
  switch i32 %rkind, label %push_grow [ i32 2, label %push_gen i32 3, label %push_int i32 4, label %push_dbl i32 5, label %push_char i32 6, label %push_bool ]
push_gen:
  %gdpp = getelementptr i8, ptr %rpp, i64 16
  %gdp = load ptr, ptr %gdpp
  %gep = getelementptr i64, ptr %gdp, i64 %len
  store i64 %val, ptr %gep
  br label %push_done
push_int:
  %ivt = lshr i64 %val, 48
  %ivint = icmp eq i64 %ivt, 65529
  br i1 %ivint, label %push_int2, label %push_grow
push_int2:
  %raw = call i64 @x_fast_unbox_i48(i64 %val)
  %idpp = getelementptr i8, ptr %rpp, i64 16
  %idp = load ptr, ptr %idpp
  %iep = getelementptr i64, ptr %idp, i64 %len
  store i64 %raw, ptr %iep
  br label %push_done
push_dbl:
  %dvt = lshr i64 %val, 48
  %dvd = icmp ult i64 %dvt, 65528
  br i1 %dvd, label %push_dbl2, label %push_grow
push_dbl2:
  %ddpp = getelementptr i8, ptr %rpp, i64 16
  %ddp = load ptr, ptr %ddpp
  %dep = getelementptr i64, ptr %ddp, i64 %len
  store i64 %val, ptr %dep
  br label %push_done
push_char:
  %cvt = lshr i64 %val, 48
  %cvc = icmp eq i64 %cvt, 65530
  br i1 %cvc, label %push_char2, label %push_grow
push_char2:
  %cdpp = getelementptr i8, ptr %rpp, i64 16
  %cdp = load ptr, ptr %cdpp
  %cep = getelementptr i32, ptr %cdp, i64 %len
  %cv32 = trunc i64 %val to i32
  %cvm = and i32 %cv32, 2097151
  store i32 %cvm, ptr %cep
  br label %push_done
push_bool:
  %bvt = lshr i64 %val, 48
  %bvb = icmp eq i64 %bvt, 65531
  br i1 %bvb, label %push_bool2, label %push_grow
push_bool2:
  %bdpp = getelementptr i8, ptr %rpp, i64 16
  %bdp = load ptr, ptr %bdpp
  %bep = getelementptr i8, ptr %bdp, i64 %len
  %bv8 = trunc i64 %val to i8
  %bv1 = and i8 %bv8, 1
  store i8 %bv1, ptr %bep
  br label %push_done
push_done:
  %len1 = add i64 %len, 1
  store i64 %len1, ptr %lp
  ret i64 -1125899906842624
push_grow:
  call void @x_list_push_val(ptr %rpp, i64 %val)
  ret i64 -1125899906842624
slow:
  %r = call i64 @x_method_call_id(i64 %recv, i32 %code, i32 %nargs, ptr %args)
  ret i64 %r
}
`
}

function stage1_emit_llvm_find_text(text: string, needle: string) -> integer {
    let n = text.length()
    let m = needle.length()
    if m == 0 then { return 0 }
    let mutable i = 0
    while i + m <= n {
        let mutable k = 0
        let mutable ok = true
        while k < m and ok {
            if text[i + k] != needle[k] then { ok = false }
            k += 1
        }
        if ok then { return i }
        i += 1
    }
    return -1
}

function stage1_emit_llvm_xval_apply_fast_paths(text: string, is_release: boolean) -> string {
    if not is_release then { return text }
    let marker = "\n; gc: default="
    let pos = stage1_emit_llvm_find_text(text, marker)
    if pos < 0 then { return text }
    let head = text[from 0 until pos]
    let mutable tail = text[from pos until text.length()]
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_emit_box_int(", "call i64 @x_fast_box_int(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_bool(", "call i64 @x_fast_bool(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_char(", "call i64 @x_fast_char(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_add(", "call i64 @x_fast_add(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_sub(", "call i64 @x_fast_sub(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_mul(", "call i64 @x_fast_mul(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_div(", "call i64 @x_fast_div(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_mod(", "call i64 @x_fast_mod(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_bitand(", "call i64 @x_fast_bitand(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_bitor(", "call i64 @x_fast_bitor(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_bitxor(", "call i64 @x_fast_bitxor(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_shl(", "call i64 @x_fast_shl(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_shr(", "call i64 @x_fast_shr(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_eq(", "call i64 @x_fast_eq(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_ne(", "call i64 @x_fast_ne(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_lt(", "call i64 @x_fast_lt(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_le(", "call i64 @x_fast_le(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_gt(", "call i64 @x_fast_gt(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_ge(", "call i64 @x_fast_ge(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_bool_and(", "call i64 @x_fast_bool_and(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_bool_or(", "call i64 @x_fast_bool_or(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_not(", "call i64 @x_fast_not(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_neg(", "call i64 @x_fast_neg(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_pos(", "call i64 @x_fast_pos(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_bitnot(", "call i64 @x_fast_bitnot(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_convert(", "call i64 @x_fast_convert(")
    tail = stage1_emit_llvm_replace_all(tail, "call i1 @x_has_throw(", "call i1 @x_fast_has_throw(")
    tail = stage1_emit_llvm_replace_all(tail, "call zeroext i1 @x_has_throw(", "call zeroext i1 @x_fast_has_throw(")
    tail = stage1_emit_llvm_replace_all(tail, "call void @x_emit_frame_push(", "call void @x_fast_emit_frame_push(")
    tail = stage1_emit_llvm_replace_all(tail, "call void @x_emit_frame_pop(", "call void @x_fast_emit_frame_pop(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_typed_field_get(", "call i64 @x_fast_typed_field_get(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_typed_field_set(", "call i64 @x_fast_typed_field_set(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_index_get(", "call i64 @x_fast_index_get(")
    tail = stage1_emit_llvm_replace_all(tail, "call void @x_index_set(", "call void @x_fast_index_set(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_method_call_id(", "call i64 @x_fast_method_call_id(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_builtin_length(", "call i64 @x_fast_builtin_length(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_builtin_bytes_new(", "call i64 @x_fast_builtin_bytes_new(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_builtin_bytes_from_string(", "call i64 @x_fast_builtin_bytes_from_string(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_builtin_bytes_length(", "call i64 @x_fast_builtin_bytes_length(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_builtin_bytes_get(", "call i64 @x_fast_builtin_bytes_get(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_builtin_bytes_set(", "call i64 @x_fast_builtin_bytes_set(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_make_string(", "call i64 @x_fast_make_string(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_concat_strings(", "call i64 @x_fast_concat_strings(")
    tail = stage1_emit_llvm_replace_all(tail, "call i64 @x_slice_get(", "call i64 @x_fast_slice_get(")
    return head + tail + stage1_emit_llvm_xval_fast_ir_text()
}

function stage1_emit_llvm_replace_all(text: string, from_str: string, to: string) -> string {
    let n = text.length()
    let fl = from_str.length()
    if fl == 0 then { return text }
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < n {
        let mutable matched = false
        if i + fl <= n then {
            let mutable k = 0
            let mutable ok = true
            while k < fl and ok {
                if text[i + k] != from_str[k] then { ok = false }
                k += 1
            }
            if ok then { matched = true }
        }
        if matched then {
            out.append(to)
            i += fl
        } else {
            out.append(string(text[i]))
            i += 1
        }
    }
    return out.to_string()
}

function stage1_emit_llvm_emit_program_with_triple(
    prog: Stage1XirProgram,
    triple: string) -> Result<string, Stage1EmitLlvmError> {
    return stage1_emit_llvm_emit_program_with_triple_mode(prog, triple, false)
}

function stage1_emit_llvm_collect_callees(body: [Stage1XirInstr], mutable work: [string]) {
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_call(payload: p) => { work.push(p.name) }
            Stage1XirInstr.i_make_closure(payload: p) => { work.push(p.name) }
            _ => { }
        }
        i += 1
    }
}

// Remove functions that are not reachable from main / init_body.  This is a
// general dead-function elimination step shared by both LLVM backends: large
// stdlib imports (for example unicode tables pulled in by regex) no longer
// force small programs onto the boxed XVal path.
function stage1_emit_llvm_prune_program(prog: Stage1XirProgram) -> Stage1XirProgram {
    let n = prog.functions.length()
    if n == 0 then { return prog }
    let mutable index_of: {string: integer} = {}
    let mutable i = 0
    while i < n {
        maps.set(index_of, prog.functions[i].xname, i)
        i += 1
    }
    let mutable work: [string] = []
    if prog.main_name.length() > 0 then {
        work.push(prog.main_name)
    }
    stage1_emit_llvm_collect_callees(prog.init_body, work)
    if work.length() == 0 then { return prog }
    let mutable reachable: [boolean] = []
    i = 0
    while i < n {
        reachable.push(false)
        i += 1
    }
    let mutable wi = 0
    while wi < work.length() {
        let name = work[wi]
        wi += 1
        when maps.get(index_of, name) is {
            Option.some(value: idx) => {
                if not reachable[idx] then {
                    reachable[idx] = true
                    stage1_emit_llvm_collect_callees(prog.functions[idx].xbody, work)
                }
            }
            Option.none => { }
        }
    }
    let mutable kept: [Stage1XirFunc] = []
    i = 0
    while i < n {
        if reachable[i] then {
            kept.push(prog.functions[i])
        }
        i += 1
    }
    return Stage1XirProgram(
        functions: kept,
        globals: prog.globals,
        global_kinds: prog.global_kinds,
        init_slots: prog.init_slots,
        init_body: prog.init_body,
        records: prog.records,
        choices: prog.choices,
        global_asm: prog.global_asm,
        main_name: prog.main_name)
}

function stage1_emit_llvm_builtin_main_supported(name: string) -> boolean {
    if name == "print" or name == "write_string" or name == "length" or name == "sqrt" or name == "abs" then {
        return true
    }
    if name == "exit_program" or name == "exit" or name == "read_stdin_all" then {
        return true
    }
    if name == "format_fixed" or name == "strings.fixed" or name == "_runtime_format_fixed" then {
        return true
    }
    if name == "new_string_builder" or name == "StringBuilder" or name == "argument_integer" then {
        return true
    }
    if name == "_runtime_bytes_from_string" or name == "_runtime_io_flush" or name == "_runtime_io_write" then {
        return true
    }
    if name == "_runtime_bytes_new" or name == "_runtime_bytes_length" or name == "_runtime_bytes_get" or name == "_runtime_bytes_set" or name == "_runtime_bytes_copy" or name == "_runtime_bytes_clear" or name == "_runtime_bytes_slice" or name == "_runtime_bytes_append_byte" or name == "_runtime_bytes_append_bytes" or name == "_runtime_bytes_append_string" or name == "_runtime_bytes_to_string" then {
        return true
    }
    if name == "_runtime_fs_read_all" or name == "_runtime_os_environment" then {
        return true
    }
    return false
}

function stage1_emit_llvm_method_main_supported(name: string) -> boolean {
    if name == "keys" or name == "values" or name == "push" or name == "pop" then { return true }
    if name == "length" or name == "clear" or name == "to_string" then { return true }
    if name == "append" or name == "append_string" or name == "append_integer" or name == "append_char" or name == "append_byte" then { return true }
    return false
}

function stage1_emit_llvm_body_requires_xval(body: [Stage1XirInstr]) -> boolean {
    let mutable i = 0
    while i < body.length() {
        when body[i] is {
            Stage1XirInstr.i_builtin(payload: p) => {
                if not stage1_emit_llvm_builtin_main_supported(p.name) then { return true }
            }
            Stage1XirInstr.i_method_call(payload: p) => {
                if not stage1_emit_llvm_method_main_supported(p.name) then { return true }
            }
            Stage1XirInstr.i_make_range(payload: _p) => { return true }
            Stage1XirInstr.i_channel_new(dst: _d) => { return true }
            Stage1XirInstr.i_channel_send(payload: _p) => { return true }
            Stage1XirInstr.i_channel_receive(payload: _p) => { return true }
            _ => { }
        }
        i += 1
    }
    return false
}

function stage1_emit_llvm_program_requires_xval(prog: Stage1XirProgram) -> boolean {
    if stage1_emit_llvm_body_requires_xval(prog.init_body) then { return true }
    let mutable fi = 0
    while fi < prog.functions.length() {
        if stage1_emit_llvm_body_requires_xval(prog.functions[fi].xbody) then { return true }
        fi += 1
    }
    if prog.functions.length() < 4096 then {
        let sinfo = stage1_emit_llvm_analyze_string_info(prog)
        if sinfo.lsi_conflict then { return true }
    }
    return false
}

function stage1_emit_llvm_emit_program_mode_gc(
    prog: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<string, Stage1EmitLlvmError> {
    let pruned = stage1_emit_llvm_prune_program(prog)
    if pruned.functions.length() >= 4096 or stage1_emit_llvm_program_requires_xval(pruned) then {
        when stage1_emit_llvm_xval_emit_program_result_gc(pruned, is_release, gc_kind) is {
            Result.ok(value: text) => {
                if pruned.functions.length() >= 4096 then {
                    return Result.ok(value: text)
                }
                return Result.ok(value: stage1_emit_llvm_xval_apply_fast_paths(text, is_release))
            }
            Result.error(problem: message) => {
                return Result.error(problem: Stage1EmitLlvmError(
                    kind: Stage1EmitLlvmErrorKind.le_unsupported_program,
                    function_name: "",
                    function_index: -1,
                    instr_index: -1,
                    message: message))
            }
        }
    }
    return stage1_emit_llvm_emit_program_with_triple_mode_gc(pruned, "", is_release, gc_kind)
}

function stage1_emit_llvm_emit_program_mode(
    prog: Stage1XirProgram,
    is_release: boolean) -> Result<string, Stage1EmitLlvmError> {
    return stage1_emit_llvm_emit_program_mode_gc(prog, is_release, "lxr")
}

function stage1_emit_llvm_program_with_gc(
    prog: Stage1XirProgram,
    is_release: boolean,
    gc_kind: string) -> Result<string, Stage1EmitLlvmError> {
    return stage1_emit_llvm_emit_program_mode_gc(prog, is_release, gc_kind)
}

function stage1_emit_llvm_emit_program(prog: Stage1XirProgram) -> Result<string, Stage1EmitLlvmError> {
    return stage1_emit_llvm_emit_program_with_triple_mode(prog, "", false)
}
