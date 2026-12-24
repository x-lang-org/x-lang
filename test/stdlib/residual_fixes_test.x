import bigint
import cmath
import cwchar
import errors
import fenv
import gotypes
import jsonio
import mem3x
import sql
import sync3x
import testing
import time
import transmutex
import zbigalg
import zfmtalg
import zmetaalg

function encode_json_string_ok(text: string) -> boolean {
    when jsonio.next_token(jsonio.new_decode_state(text)) is {
        Result.ok(value: token) => { return token.kind == jsonio.TOKEN_STRING }
        Result.error(problem: e) => { return false }
    }
    return false
}

function next_token_is_error(text: string) -> boolean {
    when jsonio.next_token(jsonio.new_decode_state(text)) is {
        Result.ok(value: token) => { return false }
        Result.error(problem: e) => { return errors.is_kind(jsonio.next_token(jsonio.new_decode_state(text)), ErrorKind.invalid_data) }
    }
    return false
}

function mk_sql_db(opened: integer, last_used: integer, lifetime: integer, idle: integer) -> SqlDB {
    return SqlDB(
        tables: [],
        closed: false,
        last_insert_id: 0,
        max_open_conns: 1,
        max_idle_conns: 1,
        driver_name: "mem",
        conn_max_lifetime_ns: lifetime,
        conn_max_idle_time_ns: idle,
        opened_at_ns: opened,
        last_used_at_ns: last_used)
}

function main() {
    // zfmtalg: arbitrary used_args indices use a sparse high-index list.
    let s0 = zfmtalg.arg_state_new(130)
    let (r63, s1) = zfmtalg.arg_state_next_arg(s0, Option.some(value: 63))
    let (r64, s2) = zfmtalg.arg_state_next_arg(s1, Option.some(value: 64))
    let (r64dup, s3) = zfmtalg.arg_state_next_arg(s2, Option.some(value: 64))
    let (r100, s4) = zfmtalg.arg_state_next_arg(s3, Option.some(value: 100))
    testing.equal(zfmtalg.arg_state_used_count(s4), 3)
    testing.equal(s4.used_high.length(), 2)
    testing.equal(zfmtalg.popcount(s4.used_args), 1)
    testing.is_true(zfmtalg.arg_state_has_unused_args(s4))
    let s5 = zfmtalg.arg_state_new(66)
    let mutable cur = s5
    let mutable i = 0
    while i < 66 {
        let (got, next) = zfmtalg.arg_state_next_arg(cur, Option.some(value: i))
        cur = next
        i += 1
    }
    testing.is_false(zfmtalg.arg_state_has_unused_args(cur))
    testing.equal(zfmtalg.arg_state_used_count(cur), 66)

    // zmetaalg: struct size rounds up to alignment (tail padding).
    let packed = zmetaalg.make_struct_info("Packed", 1,
        [ZigMetaFieldInfo(name: "a", type_name: "u8", offset: 0),
         ZigMetaFieldInfo(name: "b", type_name: "u8", offset: 1)], [], [])
    testing.equal(packed.size, 2)
    let padded8 = zmetaalg.make_struct_info("Padded8", 8,
        [ZigMetaFieldInfo(name: "flag", type_name: "u8", offset: 0)], [], [])
    testing.equal(padded8.size, 8)
    let padded4 = zmetaalg.make_struct_info("Padded4", 4,
        [ZigMetaFieldInfo(name: "flag", type_name: "u8", offset: 0),
         ZigMetaFieldInfo(name: "code", type_name: "u16", offset: 4)], [], [])
    testing.equal(padded4.size, 8)
    let empty8 = zmetaalg.make_struct_info("Empty8", 8, [], [], [])
    testing.equal(empty8.size, 0)
    testing.equal(zmetaalg.align_up(6, 4), 8)
    testing.equal(zmetaalg.align_up(8, 4), 8)
    testing.equal(zmetaalg.align_up(5, 1), 5)
    testing.equal(zmetaalg.align_up(5, 0), 5)

    // zbigalg: dead is_pow2 computation removed; twos-comp counts stay correct.
    testing.equal(zbigalg.bit_count_twos_comp(bigint.from_integer(-1)), 1)
    testing.equal(zbigalg.bit_count_twos_comp(bigint.from_integer(-4)), 3)
    testing.equal(zbigalg.bit_count_twos_comp(bigint.from_integer(-3)), 3)
    testing.equal(zbigalg.bit_count_twos_comp(bigint.from_integer(-5)), 4)
    testing.is_true(zbigalg.bigint_to_popcount_is_one(bigint.from_integer(8)))
    testing.is_false(zbigalg.bigint_to_popcount_is_one(bigint.from_integer(12)))

    // mem3x: reflection stubs remain explicit zero contracts (no fake reflection).
    testing.equal(mem3x.variant_count(), 0)
    testing.equal(mem3x.discriminant_value(42).value, 0)
    testing.equal(mem3x.discriminant_new(7).value, 7)

    // transmutex: executable capability table is queryable and honest.
    let table = transmutex.capability_table()
    testing.is_true(table.length() >= 10)
    testing.is_true(transmutex.capability_supported("transmute"))
    testing.is_true(transmutex.capability_supported("autodiff"))
    testing.is_false(transmutex.capability_supported("maybeuninit_as_bytes_mut"))
    testing.is_false(transmutex.capability_supported("not_a_capability"))
    when transmutex.capability_find("transmute") is {
        Option.some(value: cap) => {
            testing.equal(cap.category, "scalar")
            testing.equal(cap.helper, "transmutex_transmute")
        }
        Option.none => { testing.fail("missing transmute capability") }
    }

    // gotypes: struct field offsets and size include alignment padding.
    let u8 = gotypes.basic(GOTYPES_UINT8)
    let i16 = gotypes.basic(GOTYPES_INT16)
    let i32 = gotypes.basic(GOTYPES_INT32)
    let sz8 = gotypes.sizes_for("amd64")
    let mixed = gotypes.new_struct([
        GoStructField(name: "a", type_node: u8, tag: "", embedded: false, offset: 0, exported: true),
        GoStructField(name: "b", type_node: i32, tag: "", embedded: false, offset: 0, exported: true),
        GoStructField(name: "c", type_node: u8, tag: "", embedded: false, offset: 0, exported: true)])
    let offs = gotypes.sizes_offsetsof(sz8, mixed)
    testing.equal(offs.length(), 3)
    testing.equal(offs[0], 0)
    testing.equal(offs[1], 4)
    testing.equal(offs[2], 8)
    testing.equal(gotypes.sizes_sizeof(sz8, mixed), 12)
    testing.equal(gotypes.sizes_alignof(sz8, mixed), 4)
    let tail = gotypes.new_struct([
        GoStructField(name: "a", type_node: i32, tag: "", embedded: false, offset: 0, exported: true),
        GoStructField(name: "b", type_node: i16, tag: "", embedded: false, offset: 0, exported: true)])
    let tail_offs = gotypes.sizes_offsetsof(sz8, tail)
    testing.equal(tail_offs[0], 0)
    testing.equal(tail_offs[1], 4)
    testing.equal(gotypes.sizes_sizeof(sz8, tail), 8)
    let tail2 = gotypes.new_struct([
        GoStructField(name: "a", type_node: u8, tag: "", embedded: false, offset: 0, exported: true),
        GoStructField(name: "b", type_node: i16, tag: "", embedded: false, offset: 0, exported: true)])
    let tail2_offs = gotypes.sizes_offsetsof(sz8, tail2)
    testing.equal(tail2_offs[1], 2)
    testing.equal(gotypes.sizes_sizeof(sz8, tail2), 4)

    // sql: separate opened_at_ns (lifetime) and last_used_at_ns (idle).
    let now = time.monotonic().nanoseconds
    let lifetime_expired = mk_sql_db(now - 5000000000, now - 1000, 1000000000, 500000000)
    testing.is_true(sql.db_connection_expired(lifetime_expired))
    let idle_expired = mk_sql_db(now - 1000, now - 5000000000, 1000000000, 500000000)
    testing.is_true(sql.db_connection_expired(idle_expired))
    let fresh = mk_sql_db(now - 1000, now - 1000, 1000000000, 500000000)
    testing.is_false(sql.db_connection_expired(fresh))
    let idle_only = mk_sql_db(0, now - 5000000000, 0, 500000000)
    testing.is_true(sql.db_connection_expired(idle_only))
    let mutable to_expire = mk_sql_db(now - 5000000000, now - 5000000000, 1000000000, 500000000)
    sql.db_expire_if_needed(to_expire)
    testing.is_true(to_expire.opened_at_ns >= now)
    testing.is_true(to_expire.last_used_at_ns >= now)
    testing.is_false(sql.db_connection_expired(to_expire))

    // sql: float-to-int conversions are range/finiteness checked.
    let mutable int_target = SqlScannerTarget(kind: "int64", text: "", integer_value: 0, float_value: 0.0, boolean_value: false, valid: false)
    when sql.scanner_scan(int_target, SqlValue.float_value(value: 2.9)) is {
        Result.ok(value: _) => { testing.equal(int_target.integer_value, 2) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let nan = 0.0 / 0.0
    let inf = 1.0 / 0.0
    testing.is_true(errors.is_kind(sql.scanner_scan(int_target, SqlValue.float_value(value: nan)), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(sql.scanner_scan(int_target, SqlValue.float_value(value: inf)), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(sql.scanner_scan(int_target, SqlValue.float_value(value: 9223372036854775808.0)), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(sql.convert_assign(SqlValue.integer_value(value: 0), SqlValue.float_value(value: 9223372036854775808.0)), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(sql.convert_assign(SqlValue.integer_value(value: 0), SqlValue.float_value(value: nan)), ErrorKind.invalid_input))
    when sql.convert_assign(SqlValue.integer_value(value: 0), SqlValue.float_value(value: -2.9)) is {
        Result.ok(value: out) => {
            when out is {
                SqlValue.integer_value(value: v) => { testing.equal(v, -2) }
                SqlValue.null_value => { testing.fail("unexpected null") }
                SqlValue.float_value(value: _) => { testing.fail("unexpected float") }
                SqlValue.text_value(value: _) => { testing.fail("unexpected text") }
                SqlValue.bytes_value(value: _) => { testing.fail("unexpected bytes") }
                SqlValue.boolean_value(value: _) => { testing.fail("unexpected bool") }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // sql: text-to-bool scan accepts the same spellings as convert_assign.
    let bool_spellings = ["1", "t", "T", "true", "TRUE", "True"]
    let mutable bi = 0
    while bi < bool_spellings.length() {
        let mutable bool_target = SqlScannerTarget(kind: "bool", text: "", integer_value: 0, float_value: 0.0, boolean_value: false, valid: false)
        when sql.scanner_scan(bool_target, SqlValue.text_value(value: bool_spellings[bi])) is {
            Result.ok(value: _) => {
                testing.is_true(bool_target.boolean_value)
                testing.is_true(bool_target.valid)
            }
            Result.error(problem: e) => { testing.fail(e.message) }
        }
        bi += 1
    }
    let false_spellings = ["0", "f", "F", "false", "FALSE", "False"]
    bi = 0
    while bi < false_spellings.length() {
        let mutable bool_target = SqlScannerTarget(kind: "bool", text: "", integer_value: 0, float_value: 0.0, boolean_value: true, valid: false)
        when sql.scanner_scan(bool_target, SqlValue.text_value(value: false_spellings[bi])) is {
            Result.ok(value: _) => {
                testing.is_false(bool_target.boolean_value)
                testing.is_true(bool_target.valid)
            }
            Result.error(problem: e) => { testing.fail(e.message) }
        }
        bi += 1
    }

    // sync3x: downgrade keeps an exclusive gate across write->read transition.
    let rw = sync3x.rwlock_new(77)
    let wg = sync3x.rwlock_write(rw)
    let rg = sync3x.rwlock_writeguard_downgrade(wg)
    testing.equal(sync3x.rwlock_readguard_get(rg), 77)
    let mutable writer_done = false
    let writer = _runtime_thread_spawn(function() -> unit {
        let lg = sync3x.rwlock_write(rw)
        writer_done = true
        sync3x.rwlock_writeguard_unlock(lg)
    })
    time.sleep(time.milliseconds(10))
    testing.is_false(writer_done)
    sync3x.rwlock_readguard_unlock(rg)
    let (join_status, _) = _runtime_thread_join(writer)
    testing.equal(join_status, 0)
    testing.is_true(writer_done)
    let rg2 = sync3x.rwlock_read(rw)
    testing.equal(sync3x.rwlock_readguard_get(rg2), 77)
    sync3x.rwlock_readguard_unlock(rg2)

    // jsonio: empty objects/arrays stay compact under indent.
    when jsonio.indent("", "{{}}", "", "  ") is {
        Result.ok(value: s) => { testing.equal(s, "{{}}") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when jsonio.indent("", "{{ }}", "", "  ") is {
        Result.ok(value: s) => { testing.equal(s, "{{}}") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when jsonio.indent("", "[]", "", "  ") is {
        Result.ok(value: s) => { testing.equal(s, "[]") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when jsonio.indent("", "{{\"a\":{{}}}}", "", " ") is {
        Result.ok(value: s) => { testing.equal(s, "{{\n \"a\": {{}}\n}}") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when jsonio.indent("", "{{\"a\":1}}", "", "  ") is {
        Result.ok(value: s) => { testing.equal(s, "{{\n  \"a\": 1\n}}") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // jsonio: string token scan rejects raw controls and invalid escapes.
    testing.is_true(encode_json_string_ok("\"ok\""))
    testing.is_true(encode_json_string_ok("\"a\\n\\u0041\""))
    testing.is_false(encode_json_string_ok("\"a\nb\""))
    testing.is_false(encode_json_string_ok("\"a\tb\""))
    testing.is_false(encode_json_string_ok("\"a\\xb\""))
    testing.is_false(encode_json_string_ok("\"\\u12\""))
    testing.is_false(encode_json_string_ok("\"\\u12G4\""))
    testing.is_false(encode_json_string_ok("\"abc"))
    testing.is_true(next_token_is_error("\"a\nb\""))
    testing.is_true(next_token_is_error("\"a\\xb\""))
    testing.is_true(next_token_is_error("\"\\u12\""))

    // jsonio: decode state offset tracks the end of the last decoded token.
    let mutable st = jsonio.new_decode_state("{{\"a\":1}}")
    testing.equal(st.offset, 0)
    when jsonio.next_token(st) is {
        Result.ok(value: t) => { testing.equal(t.kind, jsonio.DELIM_LEFT); testing.equal(st.offset, 1) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when jsonio.next_token(st) is {
        Result.ok(value: t) => { testing.equal(t.kind, jsonio.TOKEN_STRING); testing.equal(st.offset, 4) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when jsonio.next_token(st) is {
        Result.ok(value: t) => { testing.equal(t.kind, jsonio.TOKEN_NUMBER); testing.equal(st.offset, 6) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when jsonio.next_token(st) is {
        Result.ok(value: t) => { testing.equal(t.kind, jsonio.DELIM_RIGHT); testing.equal(st.offset, 7) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // cmath: unsigned fromfp allows zero and reports negative clearly.
    when cmath.ufromfp(0.0, fenv.TONEAREST, 0) is {
        Result.ok(value: v) => { testing.equal(v, 0) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cmath.ufromfp(-1.0, fenv.TONEAREST, 0) is {
        Result.ok(value: _) => { testing.fail("negative accepted") }
        Result.error(problem: e) => {
            testing.equal(e.message, "cmath.ufromfp: rounded value is negative")
        }
    }

    // cwchar: stateful mbrtoc16 returns high surrogate then pending low (-3).
    let mutable mb = cwchar.mbstate_zero()
    testing.is_true(cwchar.mbsinit(mb))
    when cwchar.mbrtoc16_state(mb, "\U0001F600") is {
        Result.ok(value: pair) => {
            let (unit, used) = pair
            testing.equal(unit, 0xD83D)
            testing.equal(used, 1)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_false(cwchar.mbsinit(mb))
    when cwchar.mbrtoc16_state(mb, "") is {
        Result.ok(value: pair) => {
            let (unit, used) = pair
            testing.equal(unit, 0xDE00)
            testing.equal(used, -3)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(cwchar.mbsinit(mb))
    when cwchar.mbrtoc16_state(mb, "") is {
        Result.ok(value: pair) => {
            let (unit, used) = pair
            testing.equal(unit, 0)
            testing.equal(used, 0)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cwchar.mbrtoc16("\U0001F600") is {
        Result.ok(value: pair) => {
            let (unit, used) = pair
            testing.equal(unit, 0xD83D)
            testing.equal(used, 1)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    print("residual fixes ok")
}
