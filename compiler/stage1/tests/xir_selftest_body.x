// X stage1 self-hosting compiler: XIR selftest body (template)
//
// Assertions for the flat bundle compiled into tests/xir_selftest.x by
// tools/xir_generate_selftest.py.  The body has no module declaration and no
// imports; it relies on the bundle banner importing errors, floattext, strings,
// testing and bytes and on the flat stage1_xir_* function names.
//
// Run from the repository root (no X_STDLIB required):
//   ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/xir_selftest.x

function xir_expect_instr(label: string, instr: Stage1XirInstr, expected: string) {
    testing.equal(stage1_xir_instr_text(instr), expected, label + ": instruction text mismatch")
}

function xir_expect_string(label: string, actual: string, expected: string) {
    testing.equal(actual, expected, label + ": string mismatch")
}

// ---------------------------------------------------------------- typetest text

function test_typetest_text() {
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_integer), "integer", "tt_integer")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_float), "float", "tt_float")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_boolean), "boolean", "tt_boolean")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_character), "character", "tt_character")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_string), "string", "tt_string")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_unit), "unit", "tt_unit")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_none), "none", "tt_none")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_list), "list", "tt_list")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_map), "map", "tt_map")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_record(id: 7)), "record#7", "tt_record")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_choice(id: 12)), "choice#12", "tt_choice")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_tuple), "tuple", "tt_tuple")
    testing.equal(stage1_xir_typetest_text(Stage1XirTypetest.tt_any), "any", "tt_any")
}

// ---------------------------------------------------------------- string escaping

function test_string_escaping() {
    xir_expect_string("empty", stage1_xir_string_literal_text(""), `""`)
    xir_expect_string("plain", stage1_xir_string_literal_text("plain"), `"plain"`)

    // Quotes, backslashes, newline, tab, carriage return, backspace, NUL,
    // 0x01, 0x1f, 0x7f and raw byte 0xff (from \xff) all follow OCaml %S.
    let tricky = "q\"q\\b\nn\tt\rr\bb\0z\x01c\x1fd\x7fe\xfff"
    xir_expect_string("tricky", stage1_xir_string_literal_text(tricky),
        `"q\"q\\b\nn\tt\rr\bb\000z\001c\031d\127e\255f"`)

    // Non-ASCII scalars are escaped as their UTF-8 bytes in decimal.
    let unicode_text = "caf\u00e9 \U0001F600 end"
    xir_expect_string("unicode", stage1_xir_string_literal_text(unicode_text),
        `"caf\195\169 \240\159\152\128 end"`)

    // Single quotes are not escaped; backticks are literal; {{ }} decode to
    // single braces in the input string.
    let quote_text = "'single' `backtick` {{x}}"
    xir_expect_string("quote/backtick/braces", stage1_xir_string_literal_text(quote_text),
        "\"'single' `backtick` {{x}}\"")

    // Form feed, vertical tab, bell, ESC, tilde, DEL and space.
    let controls = "\f\v\a\x1b\x7e\x7f ~ "
    xir_expect_string("controls", stage1_xir_string_literal_text(controls),
        `"\012\011\007\027~\127 ~ "`)

    // string_literal_text never truncates; const_string_text truncates at 40
    // raw bytes and appends "..." inside the quotes.
    let s40 = "0123456789012345678901234567890123456789"
    let s41 = s40 + "X"
    xir_expect_string("literal full 41", stage1_xir_string_literal_text(s41),
        `"0123456789012345678901234567890123456789X"`)
    xir_expect_string("const 40", stage1_xir_const_string_text(s40),
        `"0123456789012345678901234567890123456789"`)
    xir_expect_string("const 41", stage1_xir_const_string_text(s41),
        `"0123456789012345678901234567890123456789..."`)

    // Truncation counts bytes, not scalars: 39 'a' + U+00E9 is 41 bytes and
    // cuts after the first byte (0xC3) of the two-byte UTF-8 sequence.
    let a39 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    let a38 = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    let e_acute = "\u00e9"
    xir_expect_string("const 39a+e", stage1_xir_const_string_text(a39 + e_acute),
        `"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\195..."`)
    xir_expect_string("const 38a+e", stage1_xir_const_string_text(a38 + e_acute),
        `"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\195\169"`)
    xir_expect_string("const 39a+ff", stage1_xir_const_string_text(a39 + "\xff"),
        `"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\255"`)

    // Unsigned 64-bit hex formatting for %Lx.
    xir_expect_string("hex 0", stage1_xir_int64_hex_text(0), "0")
    xir_expect_string("hex 1", stage1_xir_int64_hex_text(1), "1")
    xir_expect_string("hex 1.0 bits", stage1_xir_int64_hex_text(0x3ff0000000000000), "3ff0000000000000")
    xir_expect_string("hex -1.0 bits", stage1_xir_int64_hex_text(0xbff0000000000000), "bff0000000000000")
    xir_expect_string("hex -1", stage1_xir_int64_hex_text(-1), "ffffffffffffffff")
    xir_expect_string("hex min", stage1_xir_int64_hex_text(-9223372036854775807 - 1), "8000000000000000")
    xir_expect_string("hex max", stage1_xir_int64_hex_text(9223372036854775807), "7fffffffffffffff")
}

// ---------------------------------------------------------------- slice text

function test_slice_text() {
    xir_expect_instr("slice none/none",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 2, obj: 1,
            start: Stage1XirSliceStart.start_none,
            stop: Stage1XirSliceStop.stop_none)),
        `  t2 = t1[]`)
    xir_expect_instr("slice from/until",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 9, obj: 1,
            start: Stage1XirSliceStart.start_slot(slot: 7),
            stop: Stage1XirSliceStop.stop_until(slot: 8))),
        `  t9 = t1[from t7 until t8]`)
    xir_expect_instr("slice from/through",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 13, obj: 1,
            start: Stage1XirSliceStart.start_slot(slot: 11),
            stop: Stage1XirSliceStop.stop_through(slot: 12))),
        `  t13 = t1[from t11 through t12]`)
    xir_expect_instr("slice none/until",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 16, obj: 1,
            start: Stage1XirSliceStart.start_none,
            stop: Stage1XirSliceStop.stop_until(slot: 15))),
        `  t16 = t1[until t15]`)
    xir_expect_instr("slice none/through",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 19, obj: 1,
            start: Stage1XirSliceStart.start_none,
            stop: Stage1XirSliceStop.stop_through(slot: 18))),
        `  t19 = t1[through t18]`)
    // Start without stop keeps the trailing space before `]`, matching xir.ml.
    xir_expect_instr("slice from/none",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 4, obj: 1,
            start: Stage1XirSliceStart.start_slot(slot: 3),
            stop: Stage1XirSliceStop.stop_none)),
        `  t4 = t1[from t3 ]`)
}

// ---------------------------------------------------------------- every instruction

function test_every_instruction() {
    let min_value = -9223372036854775807 - 1
    let s40 = "0123456789012345678901234567890123456789"
    let s41 = s40 + "X"

    xir_expect_instr("label", Stage1XirInstr.i_label(label: 0), `L0:`)

    xir_expect_instr("const_int",
        Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 42)),
        `  t0 = int 42`)
    xir_expect_instr("const_int min",
        Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 1, value: min_value)),
        `  t1 = int -9223372036854775808`)

    xir_expect_instr("const_float_bits",
        Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(dst: 2, bits: 0x3ff0000000000000)),
        `  t2 = float 0x3ff0000000000000`)
    xir_expect_instr("const_float_bits negative",
        Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(dst: 3, bits: -1)),
        `  t3 = float 0xffffffffffffffff`)
    xir_expect_instr("const_float_bits zero",
        Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(dst: 4, bits: 0)),
        `  t4 = float 0x0`)

    xir_expect_instr("const_bool true",
        Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: 5, value: true)),
        `  t5 = true`)
    xir_expect_instr("const_bool false",
        Stage1XirInstr.i_const_bool(payload: Stage1XirConstBool(dst: 6, value: false)),
        `  t6 = false`)

    xir_expect_instr("const_char",
        Stage1XirInstr.i_const_char(payload: Stage1XirConstChar(dst: 7, value: 65)),
        `  t7 = char 65`)

    xir_expect_instr("const_string escape",
        Stage1XirInstr.i_const_string(payload: Stage1XirConstString(dst: 8, text: "hi\n")),
        `  t8 = string "hi\n"`)
    xir_expect_instr("const_string quote/backslash",
        Stage1XirInstr.i_const_string(payload: Stage1XirConstString(dst: 9, text: "a\"b\\c")),
        `  t9 = string "a\"b\\c"`)
    xir_expect_instr("const_string truncate",
        Stage1XirInstr.i_const_string(payload: Stage1XirConstString(dst: 10, text: s41)),
        `  t10 = string "0123456789012345678901234567890123456789..."`)

    xir_expect_instr("const_unit", Stage1XirInstr.i_const_unit(dst: 11), `  t11 = ()`)
    xir_expect_instr("const_none", Stage1XirInstr.i_const_none(dst: 12), `  t12 = none`)

    xir_expect_instr("move",
        Stage1XirInstr.i_move(payload: Stage1XirMove(dst: 13, src: 1)),
        `  t13 = t1`)

    xir_expect_instr("unary",
        Stage1XirInstr.i_unary(payload: Stage1XirUnary(dst: 14, op: "-", src: 13)),
        `  t14 = - t13`)
    xir_expect_instr("binary",
        Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: 15, op: "+", left: 4, right: 5)),
        `  t15 = t4 + t5`)

    xir_expect_instr("make_range until",
        Stage1XirInstr.i_make_range(payload: Stage1XirMakeRange(dst: 16, start: 1, stop: 2, inclusive: false)),
        `  t16 = range t1 until t2`)
    xir_expect_instr("make_range through",
        Stage1XirInstr.i_make_range(payload: Stage1XirMakeRange(dst: 17, start: 1, stop: 2, inclusive: true)),
        `  t17 = range t1 through t2`)

    xir_expect_instr("is_type record",
        Stage1XirInstr.i_is_type(payload: Stage1XirIsType(dst: 18, src: 1, ty: Stage1XirTypetest.tt_record(id: 3))),
        `  t18 = t1 is record#3`)
    xir_expect_instr("as_type choice",
        Stage1XirInstr.i_as_type(payload: Stage1XirAsType(dst: 19, src: 1, ty: Stage1XirTypetest.tt_choice(id: 4))),
        `  t19 = t1 as choice#4`)

    xir_expect_instr("to_string_value",
        Stage1XirInstr.i_to_string_value(payload: Stage1XirToStringValue(dst: 20, src: 1)),
        `  t20 = string(t1)`)
    xir_expect_instr("concat_string",
        Stage1XirInstr.i_concat_string(payload: Stage1XirConcatString(dst: 21, left: 1, right: 2)),
        `  t21 = concat t1 t2`)

    xir_expect_instr("make_list",
        Stage1XirInstr.i_make_list(payload: Stage1XirMakeList(dst: 22, items: [1, 2, 3])),
        `  t22 = [t1, t2, t3]`)
    xir_expect_instr("make_map",
        Stage1XirInstr.i_make_map(payload: Stage1XirMakeMap(dst: 23, entries: [
            Stage1XirMapEntry(key: 1, value: 2),
            Stage1XirMapEntry(key: 3, value: 4),
        ])),
        `  t23 = {t1: t2, t3: t4}`)
    xir_expect_instr("make_tuple",
        Stage1XirInstr.i_make_tuple(payload: Stage1XirMakeTuple(dst: 24, items: [1, 2])),
        `  t24 = (t1, t2)`)

    xir_expect_instr("index_get",
        Stage1XirInstr.i_index_get(payload: Stage1XirIndexGet(dst: 25, obj: 1, index: 2)),
        `  t25 = t1[t2]`)
    xir_expect_instr("index_set",
        Stage1XirInstr.i_index_set(payload: Stage1XirIndexSet(obj: 1, index: 2, value: 3)),
        `  t1[t2] = t3`)

    xir_expect_instr("typed_index_get",
        Stage1XirInstr.i_typed_index_get(payload: Stage1XirTypedIndexGet(dst: 26, obj: 1, index: 2)),
        `  t26 = list[t1] t2`)
    xir_expect_instr("typed_index_set",
        Stage1XirInstr.i_typed_index_set(payload: Stage1XirTypedIndexSet(obj: 1, index: 2, value: 3)),
        `  list[t1][t2] = t3`)
    xir_expect_instr("typed_string_get",
        Stage1XirInstr.i_typed_string_get(payload: Stage1XirTypedStringGet(dst: 27, obj: 1, index: 2)),
        `  t27 = string[t1] t2`)
    xir_expect_instr("typed_list_length",
        Stage1XirInstr.i_typed_list_length(payload: Stage1XirTypedListLength(dst: 28, obj: 1)),
        `  t28 = list_length t1`)
    xir_expect_instr("typed_builder_clear",
        Stage1XirInstr.i_typed_builder_clear(payload: Stage1XirTypedBuilderClear(dst: 29, obj: 1)),
        `  t29 = builder_clear t1`)
    xir_expect_instr("typed_builder_append_char",
        Stage1XirInstr.i_typed_builder_append_char(payload: Stage1XirTypedBuilderAppendChar(dst: 30, obj: 1, value: 2)),
        `  t30 = builder_append_char t1 t2`)
    xir_expect_instr("typed_builder_to_string",
        Stage1XirInstr.i_typed_builder_to_string(payload: Stage1XirTypedBuilderToString(dst: 31, obj: 1)),
        `  t31 = builder_to_string t1`)

    xir_expect_instr("slice_get",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 32, obj: 1,
            start: Stage1XirSliceStart.start_slot(slot: 2),
            stop: Stage1XirSliceStop.stop_until(slot: 3))),
        `  t32 = t1[from t2 until t3]`)

    xir_expect_instr("field_get",
        Stage1XirInstr.i_field_get(payload: Stage1XirFieldGet(dst: 33, obj: 1, index: 2)),
        `  t33 = field(t1, 2)`)
    xir_expect_instr("field_set",
        Stage1XirInstr.i_field_set(payload: Stage1XirFieldSet(obj: 1, index: 2, value: 3)),
        `  field(t1, 2) = t3`)
    xir_expect_instr("typed_field_get",
        Stage1XirInstr.i_typed_field_get(payload: Stage1XirTypedFieldGet(
            dst: 34, obj: 1, name: "x", record_id: 0, index: 2)),
        `  t34 = typed_field(t1, x, record#0, 2)`)
    xir_expect_instr("typed_field_set",
        Stage1XirInstr.i_typed_field_set(payload: Stage1XirTypedFieldSet(
            obj: 1, name: "x", record_id: 0, index: 2, value: 3)),
        `  typed_field(t1, x, record#0, 2) = t3`)

    xir_expect_instr("member_get",
        Stage1XirInstr.i_member_get(payload: Stage1XirMemberGet(dst: 35, obj: 1, name: "sum")),
        `  t35 = t1.sum`)
    xir_expect_instr("member_set",
        Stage1XirInstr.i_member_set(payload: Stage1XirMemberSet(obj: 1, name: "x", value: 2)),
        `  t1.x = t2`)

    xir_expect_instr("record_new",
        Stage1XirInstr.i_record_new(payload: Stage1XirRecordNew(dst: 36, record_id: 0, fields: [1, 2])),
        `  t36 = record#0(t1, t2)`)
    xir_expect_instr("choice_new",
        Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(
            dst: 37, choice_id: 1, variant_id: 2, fields: [3, 4])),
        `  t37 = choice#1.2(t3, t4)`)
    xir_expect_instr("choice_test",
        Stage1XirInstr.i_choice_test(payload: Stage1XirChoiceTest(
            dst: 38, src: 1, choice_id: 1, variant_id: 2)),
        `  t38 = choice?#1.2(t1)`)

    xir_expect_instr("tuple_get",
        Stage1XirInstr.i_tuple_get(payload: Stage1XirTupleGet(dst: 39, obj: 1, index: 2)),
        `  t39 = t1.2`)

    xir_expect_instr("call",
        Stage1XirInstr.i_call(payload: Stage1XirCall(dst: 40, name: "Point#shift", args: [1, 2])),
        `  t40 = call Point#shift(t1, t2)`)
    xir_expect_instr("call_closure",
        Stage1XirInstr.i_call_closure(payload: Stage1XirCallClosure(dst: 41, fn: 1, args: [
            Stage1XirClosureArg(arg_name: Option.none, slot: 2),
            Stage1XirClosureArg(arg_name: Option.some(value: "x"), slot: 3),
        ])),
        `  t41 = call_closure t1(t2, x: t3)`)
    xir_expect_instr("make_closure",
        Stage1XirInstr.i_make_closure(payload: Stage1XirMakeClosure(dst: 42, name: "$anon_0", captures: [1, 2])),
        `  t42 = closure $anon_0[t1, t2]`)

    xir_expect_instr("box_new",
        Stage1XirInstr.i_box_new(payload: Stage1XirBoxNew(dst: 43, init: 1)),
        `  t43 = box(t1)`)
    xir_expect_instr("box_get",
        Stage1XirInstr.i_box_get(payload: Stage1XirBoxGet(dst: 44, box: 1)),
        `  t44 = box_get(t1)`)
    xir_expect_instr("box_set",
        Stage1XirInstr.i_box_set(payload: Stage1XirBoxSet(box: 1, value: 2)),
        `  box_set(t1, t2)`)

    xir_expect_instr("channel_new", Stage1XirInstr.i_channel_new(dst: 45), `  t45 = channel_new()`)
    xir_expect_instr("channel_send",
        Stage1XirInstr.i_channel_send(payload: Stage1XirChannelSend(channel: 1, value: 2)),
        `  channel_send(t1, t2)`)
    xir_expect_instr("channel_receive",
        Stage1XirInstr.i_channel_receive(payload: Stage1XirChannelReceive(dst: 46, channel: 1)),
        `  t46 = channel_receive(t1)`)

    xir_expect_instr("builtin",
        Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(dst: 47, name: "print", args: [1])),
        `  t47 = builtin print(t1)`)

    xir_expect_instr("inline_asm",
        Stage1XirInstr.i_inline_asm(payload: Stage1XirInlineAsm(
            dst: 48,
            template: "mov $0, $1\n",
            outputs: [Stage1XirAsmOperand(operand: "=r", slot: 1)],
            inputs: [Stage1XirAsmOperand(operand: "r", slot: 2)],
            clobbers: ["cc", "memory"])),
        `  t48 = asm "mov $0, $1\n" outs[=r t1] ins[r t2] clobbers[cc, memory]`)

    xir_expect_instr("method_call",
        Stage1XirInstr.i_method_call(payload: Stage1XirMethodCall(
            dst: 49, receiver: 1, name: "sum", args: [2, 3])),
        `  t49 = t1.sum(t2, t3)`)

    xir_expect_instr("iter_new",
        Stage1XirInstr.i_iter_new(payload: Stage1XirIterNew(dst: 50, src: 1)),
        `  t50 = iterator(t1)`)
    xir_expect_instr("iter_step",
        Stage1XirInstr.i_iter_step(payload: Stage1XirIterStep(dst: 51, iter: 1, key: 2, value: 3)),
        `  t51 = iterate t1 -> t2, t3`)

    xir_expect_instr("get_global",
        Stage1XirInstr.i_get_global(payload: Stage1XirGetGlobal(dst: 52, name: "LIMIT")),
        `  t52 = global LIMIT`)
    xir_expect_instr("set_global",
        Stage1XirInstr.i_set_global(payload: Stage1XirSetGlobal(name: "LIMIT", src: 1)),
        `  global LIMIT = t1`)

    xir_expect_instr("jump", Stage1XirInstr.i_jump(label: 7), `  jump L7`)
    xir_expect_instr("jump_if_false",
        Stage1XirInstr.i_jump_if_false(payload: Stage1XirJumpIfFalse(src: 1, label: 7)),
        `  if not t1 jump L7`)
    xir_expect_instr("jump_if_true",
        Stage1XirInstr.i_jump_if_true(payload: Stage1XirJumpIfTrue(src: 1, label: 7)),
        `  if t1 jump L7`)

    xir_expect_instr("return none", Stage1XirInstr.i_return(value: Option.none), `  return`)
    xir_expect_instr("return some",
        Stage1XirInstr.i_return(value: Option.some(value: 1)),
        `  return t1`)

    xir_expect_instr("throw", Stage1XirInstr.i_throw(src: 1), `  throw t1`)
    xir_expect_instr("set_throw", Stage1XirInstr.i_set_throw(src: 1), `  set_throw t1`)
    xir_expect_instr("clear_throw", Stage1XirInstr.i_clear_throw, `  clear_throw`)
    xir_expect_instr("get_thrown", Stage1XirInstr.i_get_thrown(dst: 1), `  t1 = get_thrown`)
    xir_expect_instr("jump_if_throw", Stage1XirInstr.i_jump_if_throw(label: 7), `  if throw jump L7`)
    xir_expect_instr("rethrow", Stage1XirInstr.i_rethrow, `  rethrow`)

    xir_expect_instr("fail escape",
        Stage1XirInstr.i_fail(message: "bad \"x\"\n"),
        `  fail "bad \"x\"\n"`)
    xir_expect_instr("fail when message",
        Stage1XirInstr.i_fail(message: "no matching branch in `when`"),
        "  fail \"no matching branch in `when`\"")

    xir_expect_instr("nop", Stage1XirInstr.i_nop, `  nop`)
}

// ---------------------------------------------------------------- fixture-shaped lines

function test_fixture_shapes() {
    // Lines observed in compiler/tests/lower_codegen/fixtures/positive/*.x
    // via `x.exe xir` (records, slices_builder, when_choice, closure_shared,
    // finally_paths, module_constants).
    xir_expect_instr("records record_new",
        Stage1XirInstr.i_record_new(payload: Stage1XirRecordNew(dst: 2, record_id: 0, fields: [0, 1])),
        `  t2 = record#0(t0, t1)`)
    xir_expect_instr("records typed_field_set",
        Stage1XirInstr.i_typed_field_set(payload: Stage1XirTypedFieldSet(
            obj: 3, name: "x", record_id: 0, index: 0, value: 6)),
        `  typed_field(t3, x, record#0, 0) = t6`)
    xir_expect_instr("records call",
        Stage1XirInstr.i_call(payload: Stage1XirCall(dst: 20, name: "Point#shift", args: [3, 18, 19])),
        `  t20 = call Point#shift(t3, t18, t19)`)

    xir_expect_instr("slices_builder slice none",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 2, obj: 1,
            start: Stage1XirSliceStart.start_none,
            stop: Stage1XirSliceStop.stop_none)),
        `  t2 = t1[]`)
    xir_expect_instr("slices_builder slice from/until",
        Stage1XirInstr.i_slice_get(payload: Stage1XirSliceGet(
            dst: 9, obj: 1,
            start: Stage1XirSliceStart.start_slot(slot: 7),
            stop: Stage1XirSliceStop.stop_until(slot: 8))),
        `  t9 = t1[from t7 until t8]`)
    xir_expect_instr("slices_builder typed_index_set",
        Stage1XirInstr.i_typed_index_set(payload: Stage1XirTypedIndexSet(obj: 35, index: 40, value: 41)),
        `  list[t35][t40] = t41`)
    xir_expect_instr("slices_builder builder_append_char",
        Stage1XirInstr.i_typed_builder_append_char(payload: Stage1XirTypedBuilderAppendChar(
            dst: 70, obj: 64, value: 69)),
        `  t70 = builder_append_char t64 t69`)
    xir_expect_instr("slices_builder typed_string_get",
        Stage1XirInstr.i_typed_string_get(payload: Stage1XirTypedStringGet(dst: 5, obj: 1, index: 4)),
        `  t5 = string[t1] t4`)
    xir_expect_instr("slices_builder list_length",
        Stage1XirInstr.i_typed_list_length(payload: Stage1XirTypedListLength(dst: 60, obj: 59)),
        `  t60 = list_length t59`)

    xir_expect_instr("when_choice choice_test",
        Stage1XirInstr.i_choice_test(payload: Stage1XirChoiceTest(dst: 2, src: 0, choice_id: 0, variant_id: 0)),
        `  t2 = choice?#0.0(t0)`)
    xir_expect_instr("when_choice choice_new",
        Stage1XirInstr.i_choice_new(payload: Stage1XirChoiceNew(
            dst: 10, choice_id: 0, variant_id: 1, fields: [8, 9])),
        `  t10 = choice#0.1(t8, t9)`)
    xir_expect_instr("when_choice field_get",
        Stage1XirInstr.i_field_get(payload: Stage1XirFieldGet(dst: 3, obj: 0, index: 0)),
        `  t3 = field(t0, 0)`)

    xir_expect_instr("closure_shared make_closure",
        Stage1XirInstr.i_make_closure(payload: Stage1XirMakeClosure(dst: 2, name: "$anon_0", captures: [1])),
        `  t2 = closure $anon_0[t1]`)
    xir_expect_instr("closure_shared call_closure",
        Stage1XirInstr.i_call_closure(payload: Stage1XirCallClosure(dst: 6, fn: 4, args: [
            Stage1XirClosureArg(arg_name: Option.none, slot: 5),
        ])),
        `  t6 = call_closure t4(t5)`)
    xir_expect_instr("closure_shared box_set",
        Stage1XirInstr.i_box_set(payload: Stage1XirBoxSet(box: 0, value: 3)),
        `  box_set(t0, t3)`)

    xir_expect_instr("finally_paths get_thrown", Stage1XirInstr.i_get_thrown(dst: 9), `  t9 = get_thrown`)
    xir_expect_instr("finally_paths clear_throw", Stage1XirInstr.i_clear_throw, `  clear_throw`)
    xir_expect_instr("finally_paths set_throw", Stage1XirInstr.i_set_throw(src: 23), `  set_throw t23`)
    xir_expect_instr("finally_paths rethrow", Stage1XirInstr.i_rethrow, `  rethrow`)
    xir_expect_instr("finally_paths jump_if_throw", Stage1XirInstr.i_jump_if_throw(label: 0), `  if throw jump L0`)

    xir_expect_instr("module_constants set_global",
        Stage1XirInstr.i_set_global(payload: Stage1XirSetGlobal(name: "LIMITS_BITINT_MAXWIDTH", src: 137)),
        `  global LIMITS_BITINT_MAXWIDTH = t137`)
    xir_expect_instr("module_constants float",
        Stage1XirInstr.i_const_float_bits(payload: Stage1XirConstFloatBits(dst: 9, bits: 0x7fefffffffffffff)),
        `  t9 = float 0x7fefffffffffffff`)
    xir_expect_instr("module_constants string",
        Stage1XirInstr.i_const_string(payload: Stage1XirConstString(dst: 5, text: "fin-return=")),
        `  t5 = string "fin-return="`)
    xir_expect_instr("module_constants builtin",
        Stage1XirInstr.i_builtin(payload: Stage1XirBuiltin(dst: 3, name: "print", args: [2])),
        `  t3 = builtin print(t2)`)
}

// ---------------------------------------------------------------- function dump

function test_dump_function() {
    let func = Stage1XirFunc(
        xname: "main",
        xparams: [0, 2],
        xnslots: 5,
        xbody: [
            Stage1XirInstr.i_label(label: 0),
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 1, value: 5)),
            Stage1XirInstr.i_return(value: Option.some(value: 1)),
        ],
        xpos: Stage1AstPos(line: 10, column: 3),
        xslot_kinds: [
            Stage1XirScalarKind.sk_unknown,
            Stage1XirScalarKind.sk_int,
            Stage1XirScalarKind.sk_float,
            Stage1XirScalarKind.sk_bool,
            Stage1XirScalarKind.sk_char,
        ],
        xret_kind: Stage1XirScalarKind.sk_int,
        xcapture_count: 2,
        xparam_names: ["a", "b"],
        xnaked: true)
    let expected = `function main(slots=5, params=[t0, t2]):
L0:
  t1 = int 5
  return t1
`
    testing.equal(stage1_xir_dump_function(func), expected, "dump function")

    let empty_func = Stage1XirFunc(
        xname: "f",
        xparams: [],
        xnslots: 0,
        xbody: [],
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: [],
        xret_kind: Stage1XirScalarKind.sk_unknown,
        xcapture_count: 0,
        xparam_names: [],
        xnaked: false)
    let empty_expected = `function f(slots=0, params=[]):
`
    testing.equal(stage1_xir_dump_function(empty_func), empty_expected, "dump empty function")
}

// ---------------------------------------------------------------- program dump

function test_dump_program() {
    let main_func = Stage1XirFunc(
        xname: "main",
        xparams: [],
        xnslots: 1,
        xbody: [
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 1)),
            Stage1XirInstr.i_return(value: Option.some(value: 0)),
        ],
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: [Stage1XirScalarKind.sk_int],
        xret_kind: Stage1XirScalarKind.sk_unknown,
        xcapture_count: 0,
        xparam_names: [],
        xnaked: false)
    let program = Stage1XirProgram(
        functions: [main_func],
        globals: ["LIMIT"],
        global_kinds: [Stage1XirScalarKind.sk_int],
        init_slots: 1,
        init_body: [
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 7)),
            Stage1XirInstr.i_set_global(payload: Stage1XirSetGlobal(name: "LIMIT", src: 0)),
        ],
        records: [
            Stage1XirRecordMeta(rm_name: "Point", rm_id: 0, rm_fields: ["x", "y"]),
            Stage1XirRecordMeta(rm_name: "Segment", rm_id: 1, rm_fields: ["start", "end"]),
        ],
        choices: [
            Stage1XirChoiceMeta(cm_name: "Shape", cm_id: 2, cm_variants: [
                Stage1XirVariantMeta(vm_name: "circle", vm_id: 0, vm_fields: ["r"]),
                Stage1XirVariantMeta(vm_name: "point", vm_id: 1, vm_fields: []),
            ]),
        ],
        global_asm: ["nop"],
        main_name: "main")
    let expected = `record Point #0
record Segment #1
choice Shape #2
  variant circle #0
  variant point #1
constant initialization:
  t0 = int 7
  global LIMIT = t0
function main(slots=1, params=[]):
  t0 = int 1
  return t0
`
    testing.equal(stage1_xir_dump_program(program), expected, "dump program")

    let empty_program = Stage1XirProgram(
        functions: [],
        globals: [],
        global_kinds: [],
        init_slots: 0,
        init_body: [],
        records: [],
        choices: [],
        global_asm: [],
        main_name: "main")
    let empty_expected = `constant initialization:
`
    testing.equal(stage1_xir_dump_program(empty_program), empty_expected, "dump empty program")
}

// ---------------------------------------------------------------- error helper

function test_raise_type() {
    let mutable caught = false
    try {
        stage1_xir_raise_type("boom")
    } catch e: Stage1XirError {
        caught = true
        testing.equal(e.message, "boom", "raise_type message")
    }
    testing.is_true(caught, "raise_type should throw Stage1XirError")
}

function main() {
    test_typetest_text()
    print("ok typetest text")
    test_string_escaping()
    print("ok string escaping")
    test_slice_text()
    print("ok slice text")
    test_every_instruction()
    print("ok every instruction")
    test_fixture_shapes()
    print("ok fixture shapes")
    test_dump_function()
    print("ok dump function")
    test_dump_program()
    print("ok dump program")
    test_raise_type()
    print("ok raise_type")
    print("stage1 xir selftest: all checks passed")
}
