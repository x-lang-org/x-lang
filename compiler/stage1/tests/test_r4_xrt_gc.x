// X stage1 self-hosting compiler: Round 4 pure-X unit tests for the xrt_*
// runtime modules and the four pure-X garbage collectors (module layout via
// X_STDLIB).
//
// Run from the repository root:
//   X_STDLIB=compiler/stage1/src ./compiler/_build/default/bin/x.exe run compiler/stage1/tests/test_r4_xrt_gc.x
// or through the unified runner:
//   python -I compiler/stage1/tests/run_stage1_modules_test.py
//
// Modules covered (each imported and exercised here):
//   stage1_xrt                   core buffer / UTF-8 / integer text helpers
//   stage1_xrt_bits              bit ops (lz/tz/popcount/bit width/rotate)
//   stage1_xrt_bytes_primitives  primitive growable byte buffer
//   stage1_xrt_bytes_api         `Bytes` API facade
//   stage1_xrt_binary            f64/f32 bit-pattern conversions
//   stage1_xrt_encoding          UTF-16/UTF-32/ASCII/Latin-1 codecs
//   stage1_xrt_fenv              floating-point exception environment
//   stage1_xrt_float             f64 classification/abs/to_string
//   stage1_xrt_fmt               scalar formatting + parsing
//   stage1_xrt_list              growable generic vector
//   stage1_xrt_map               string -> int hash map
//   stage1_xrt_math              float classification/inf/nan/bits
//   stage1_xrt_mem               byte-addressed memory space
//   stage1_xrt_os                OS state (program name)
//   stage1_xrt_path              path clean/join/dirname/ext/stem
//   stage1_xrt_sync              mutex objects
//   stage1_xrt_time              calendar helpers
//   stage1_xrt_unicode           UTF-8 scalar helpers
//   stage1_xrt_fs                simulated filesystem table
//   stage1_xrt_io                simulated I/O table
//   stage1_xrt_stackmaps         frame/root/safepoint analysis of XIR
//   stage1_xrt_gc                GC selection: DEFAULT MUST BE LXR, four kinds
//   stage1_xrt_alloc             mark-sweep allocator
//   stage1_xrt_lxr               LXR reference-counting + Immix collector
//   stage1_xrt_zgc               ZGC region collector
//   stage1_xrt_greentea          Green Tea span collector
//   stage1_xrt_datas             DATAS generational collector
//   stage1_xrt_gc_facade         unified facade across the four collectors
//
// Every check calls `testing.fail` via `testing.*` on failure, so a non-zero
// exit or the first `FAIL` line identifies the broken contract.

module test_r4_xrt_gc

import bytes
import stage1_ast
import stage1_xir
import stage1_xrt
import stage1_xrt_alloc
import stage1_xrt_binary
import stage1_xrt_bits
import stage1_xrt_bytes_api
import stage1_xrt_bytes_primitives
import stage1_xrt_datas
import stage1_xrt_encoding
import stage1_xrt_fenv
import stage1_xrt_float
import stage1_xrt_fmt
import stage1_xrt_fs
import stage1_xrt_gc
import stage1_xrt_gc_facade
import stage1_xrt_greentea
import stage1_xrt_io
import stage1_xrt_list
import stage1_xrt_lxr
import stage1_xrt_map
import stage1_xrt_math
import stage1_xrt_mem
import stage1_xrt_os
import stage1_xrt_path
import stage1_xrt_stackmaps
import stage1_xrt_sync
import stage1_xrt_time
import stage1_xrt_unicode
import stage1_xrt_zgc
import strings
import testing

// ---------------------------------------------------------------- helpers

function r4x_ok_str(result: Result<string, Stage1XrtError>) -> string {
    when result is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { testing.fail("expected ok string, got error: " + e.message) }
    }
    return ""
}

function r4x_ok_int(result: Result<integer, Stage1XrtError>) -> integer {
    when result is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { testing.fail("expected ok int, got error: " + e.message) }
    }
    return -1
}

function r4x_bytes_len(result: Result<Bytes, Stage1XrtError>) -> integer {
    when result is {
        Result.ok(value: data) => { return bytes.length(data) }
        Result.error(problem: e) => { testing.fail("expected ok bytes, got error: " + e.message) }
    }
    return -1
}

function r4x_bytes_text(result: Result<Bytes, Stage1XrtError>) -> string {
    when result is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: text) => { return text }
                Result.error(problem: e) => { return "ERR:" + e.message }
            }
        }
        Result.error(problem: e) => { return "ERR:" + e.message }
    }
    return "ERR:unreachable"
}

function r4x_str_bytes_equal(a: Bytes, b: Bytes) -> boolean {
    return bytes.equal(a, b)
}

// ---------------------------------------------------------------- stage1_xrt (core)

function test_xrt_core() {
    // Buffer + append + to_string.
    let mutable buf = stage1_xrt.buf_new(8)
    stage1_xrt.buf_append_string(buf, "hello")
    stage1_xrt.buf_append_byte(buf, 44)
    stage1_xrt.buf_append_string(buf, " world")
    testing.equal(stage1_xrt.buf_length(buf), 12, "xrt: buffer length after appends")
    testing.equal(r4x_ok_str(stage1_xrt.buf_to_string(buf)), "hello, world", "xrt: buffer roundtrip text")
    testing.is_false(stage1_xrt.buf_is_empty(buf), "xrt: non-empty buffer")
    stage1_xrt.buf_clear(buf)
    testing.is_true(stage1_xrt.buf_is_empty(buf), "xrt: buffer clears")

    // Integer text helpers.
    testing.equal(stage1_xrt.i64_to_string(-42), "-42", "xrt: i64_to_string -42")
    testing.equal(stage1_xrt.hex_u64(255), "ff", "xrt: hex_u64 255")
    testing.equal(stage1_xrt.hex_u64(255, true, 4), "00FF", "xrt: hex_u64 uppercase min width")
    testing.equal(stage1_xrt.hex_i64(-1), "-1", "xrt: hex_i64 -1 (signed decimal?)")

    // UTF-8 / string helpers: "h\u00e9" is 3 bytes, 2 scalars.
    testing.equal(stage1_xrt.string_byte_length("h\u00e9"), 3, "xrt: string_byte_length multibyte")
    testing.equal(stage1_xrt.string_scalar_length("h\u00e9"), 2, "xrt: string_scalar_length multibyte")
    testing.equal(r4x_ok_str(stage1_xrt.string_substring("abcdef", 1, 4)), "bcd", "xrt: string_substring 1..4")
    testing.is_true(stage1_xrt.string_contains("hello", "ell"), "xrt: string_contains")
    testing.is_true(stage1_xrt.string_starts_with("hello", "he"), "xrt: string_starts_with")
    testing.is_true(stage1_xrt.string_ends_with("hello", "lo"), "xrt: string_ends_with")
    testing.equal(stage1_xrt.string_concat("a", "b"), "ab", "xrt: string_concat")
    testing.equal(stage1_xrt.string_join(["a", "b", "c"], "-"), "a-b-c", "xrt: string_join")
    testing.equal(r4x_ok_str(stage1_xrt.string_repeat("ab", 3)), "ababab", "xrt: string_repeat")

    // Deterministic FNV-1a hashes.
    testing.equal(stage1_xrt.fnv1a32_string("abc"), 440920331, "xrt: fnv1a32 abc")
    testing.equal(stage1_xrt.fnv1a64_string("abc"), -1792535898324117685, "xrt: fnv1a64 abc")
}

// ---------------------------------------------------------------- stage1_xrt_bits

function test_xrt_bits() {
    testing.equal(stage1_xrt_bits.bits_leading_zeros(1), 63, "bits: leading_zeros(1) = 63")
    testing.equal(stage1_xrt_bits.bits_trailing_zeros(8), 3, "bits: trailing_zeros(8) = 3")
    testing.equal(stage1_xrt_bits.bits_count_ones(255), 8, "bits: count_ones(255) = 8")
    testing.equal(stage1_xrt_bits.bits_bit_width(255), 8, "bits: bit_width(255) = 8")
    testing.equal(stage1_xrt_bits.bits_rotate_left(1, 1), 2, "bits: rotate_left(1,1) = 2")
    testing.equal(stage1_xrt_bits.bits_rotate_right(2, 1), 1, "bits: rotate_right(2,1) = 1")
    testing.is_true(stage1_xrt_bits.bits_has_single_bit(8), "bits: 8 has single bit")
    testing.is_false(stage1_xrt_bits.bits_has_single_bit(7), "bits: 7 does not have single bit")
    testing.equal(stage1_xrt_bits.bits_bit_floor(9), 8, "bits: bit_floor(9) = 8")
    testing.equal(stage1_xrt_bits.bits_bit_ceil(9), 16, "bits: bit_ceil(9) = 16")
    // Width-checked helpers.
    testing.equal(r4x_ok_int(stage1_xrt_bits.bits_count_ones_width_checked(255, 8)), 8, "bits: count_ones_width_checked 8-bit")
    testing.equal(r4x_ok_int(stage1_xrt_bits.bits_leading_zeros_width_checked(1, 8)), 7, "bits: leading_zeros_width_checked 8-bit")
    // Invalid width (> 64) is a Result error.
    when stage1_xrt_bits.bits_count_ones_width_checked(1, 65) is {
        Result.ok(value: _) => { testing.fail("bits: width 65 must be rejected") }
        Result.error(problem: _) => { }
    }
}

// ---------------------------------------------------------------- stage1_xrt_binary

function test_xrt_binary() {
    testing.equal(stage1_xrt.hex_u64(stage1_xrt_binary.binary_f64_bits_from_double(1.0)), "3ff0000000000000", "binary: f64 bits of 1.0")
    testing.equal(stage1_xrt_fmt.float_to_string(stage1_xrt_binary.binary_f64_from_bits(4607182418800017408)), "1", "binary: f64 1.0 roundtrip")
    testing.equal(stage1_xrt.hex_u64(stage1_xrt_binary.binary_f32_bits_from_double(1.0)), "3f800000", "binary: f32 bits of 1.0")
    // NaN canonicalization and negative zero sign bit.
    let nan_bits = stage1_xrt_binary.binary_f64_bits_from_double(stage1_xrt_math.math_nan())
    testing.is_true(nan_bits != 0, "binary: NaN bits non-zero")
    testing.equal(stage1_xrt_binary.binary_f64_bits_from_double(-0.0), -9223372036854775807 - 1, "binary: -0.0 sign bit pattern")
    // Checked f32 conversion rejects out-of-range patterns.
    when stage1_xrt_binary.binary_f32_from_bits_checked(4294967296) is {
        Result.ok(value: _) => { testing.fail("binary: f32_from_bits_checked out-of-range must fail") }
        Result.error(problem: _) => { }
    }
}

// ---------------------------------------------------------------- stage1_xrt_encoding

function test_xrt_encoding() {
    // UTF-16LE "hi" = 4 bytes, roundtrips to text.
    let encoded = stage1_xrt_encoding.utf16le_encode_string("hi")
    testing.equal(r4x_bytes_len(encoded), 4, "encoding: utf16le encoded length of 'hi'")
    when encoded is {
        Result.ok(value: data) => {
            testing.equal(r4x_ok_str(stage1_xrt_encoding.utf16le_to_string(data)), "hi", "encoding: utf16le roundtrip")
            testing.is_true(stage1_xrt_encoding.utf16le_is_valid(data), "encoding: utf16le valid")
        }
        Result.error(problem: e) => { testing.fail("encoding: encode failed: " + e.message) }
    }
    testing.equal(r4x_ok_str(stage1_xrt_encoding.ascii_to_string(items_bytes_abc())), "abc", "encoding: ascii decode")
    testing.is_true(stage1_xrt_encoding.ascii_is_valid(items_bytes_abc()), "encoding: ascii valid")
    testing.is_true(stage1_xrt_encoding.is_valid_scalar(97), "encoding: scalar 97 valid")
    testing.is_false(stage1_xrt_encoding.is_valid_scalar(55296), "encoding: surrogate scalar invalid")
    // UTF-16BE differs from LE for non-symmetric text; both decode back.
    let be = stage1_xrt_encoding.utf16be_encode_string("A")
    testing.equal(r4x_bytes_len(be), 2, "encoding: utf16be 'A' length 2")
    testing.equal(r4x_bytes_text(stage1_xrt_encoding.utf32le_encode_string("A")), "A\u0000\u0000\u0000", "encoding: utf32le 'A' bytes")
}

function items_bytes_abc() -> Bytes {
    return bytes.from_string("abc")
}

// ---------------------------------------------------------------- stage1_xrt_float / fmt / math

function test_xrt_float_fmt_math() {
    testing.is_true(stage1_xrt_float.f64_is_nan(stage1_xrt_math.math_nan()), "float: is_nan(nan)")
    testing.is_false(stage1_xrt_float.f64_is_nan(1.0), "float: 1.0 is not nan")
    testing.is_true(stage1_xrt_float.f64_is_finite(1.5), "float: 1.5 finite")
    testing.is_false(stage1_xrt_float.f64_is_finite(stage1_xrt_math.math_inf(1)), "float: inf not finite")
    testing.equal(stage1_xrt_float.f64_to_string(1.25), "1.25", "float: to_string 1.25")
    testing.equal(stage1_xrt_float.f64_to_string(stage1_xrt_float.f64_abs(-2.5)), "2.5", "float: abs(-2.5) -> 2.5")
    testing.is_true(stage1_xrt_math.math_is_infinite(stage1_xrt_math.math_inf(1)), "math: math_inf is infinite")
    testing.equal(stage1_xrt_math.math_to_bits(1.0), 4607182418800017408, "math: to_bits 1.0")
    // fmt scalar formatting.
    testing.equal(stage1_xrt_fmt.i64_to_string(123), "123", "fmt: i64_to_string")
    testing.equal(stage1_xrt_fmt.bool_to_string(true), "true", "fmt: bool_to_string true")
    testing.equal(stage1_xrt_fmt.float_to_string(1.5), "1.5", "fmt: float_to_string 1.5")
    testing.equal(r4x_ok_int(stage1_xrt_fmt.parse_i64("456")), 456, "fmt: parse_i64 456")
    when stage1_xrt_fmt.parse_i64("not-a-number") is {
        Result.ok(value: _) => { testing.fail("fmt: parse_i64 must reject non-numeric") }
        Result.error(problem: _) => { }
    }
}

// ---------------------------------------------------------------- stage1_xrt_map / list / mem

function test_xrt_map_list_mem() {
    let mutable m = stage1_xrt_map.new()
    let prev = stage1_xrt_map.put(m, "k", 7)
    testing.is_none(prev, "map: put new key returns none")
    testing.equal(stage1_xrt_map.length(m), 1, "map: length after put")
    testing.equal(stage1_xrt_map.get_or_default(m, "k", -1), 7, "map: get_or_default k = 7")
    testing.equal(stage1_xrt_map.get_or_default(m, "missing", -1), -1, "map: missing key returns fallback")
    testing.is_true(stage1_xrt_map.contains(m, "k"), "map: contains k")
    testing.is_false(stage1_xrt_map.contains(m, "other"), "map: does not contain other")
    when stage1_xrt_map.remove(m, "k") is {
        Option.some(value: _) => { }
        Option.none => { testing.fail("map: remove existing key should return the old value") }
    }
    testing.equal(stage1_xrt_map.length(m), 0, "map: length 0 after remove")

    // Generic vector: push / get / length.
    let mutable v2 = stage1_xrt_list.from_list([10, 20, 30])
    testing.equal(stage1_xrt_list.length(v2), 3, "list: from_list length 3")
    testing.equal(r4x_ok_int(stage1_xrt_list.get(v2, 1)), 20, "list: get index 1 = 20")
    when stage1_xrt_list.push(v2, 40) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("list: push failed: " + e.message) }
    }
    testing.equal(stage1_xrt_list.length(v2), 4, "list: length 4 after push")
    when stage1_xrt_list.pop(v2) is {
        Option.some(value: popped) => { testing.equal(popped, 40, "list: pop returns 40") }
        Option.none => { testing.fail("list: pop on non-empty vector should return some") }
    }

    // Memory space: first allocation, write, read back.
    let mutable space = stage1_xrt_mem.space_new()
    when stage1_xrt_mem.alloc(space, 16) is {
        Result.ok(value: addr) => {
            testing.equal(addr, 65536, "mem: first allocation address 0x10000")
            when stage1_xrt_mem.write(space, addr, bytes.from_string("abcd")) is {
                Result.ok(value: _) => {
                    when stage1_xrt_mem.read(space, addr, 4) is {
                        Result.ok(value: data) => { testing.equal(r4x_bytes_text(Result.ok(value: data)), "abcd", "mem: write/read roundtrip") }
                        Result.error(problem: e) => { testing.fail("mem: read failed: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("mem: write failed: " + e.message) }
            }
            testing.is_true(stage1_xrt_mem.is_live(space, addr), "mem: alloc is live")
            when stage1_xrt_mem.free(space, addr) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("mem: free failed: " + e.message) }
            }
            testing.is_false(stage1_xrt_mem.is_live(space, addr), "mem: freed address is not live")
        }
        Result.error(problem: e) => { testing.fail("mem: alloc failed: " + e.message) }
    }
}

// ---------------------------------------------------------------- stage1_xrt_path / time / os / sync

function test_xrt_path_time_os_sync() {
    testing.equal(r4x_ok_str(stage1_xrt_path.clean("/a/b/../c")), "/a/c", "path: clean /a/b/../c")
    testing.equal(r4x_ok_str(stage1_xrt_path.join_two("/a", "b")), "/a/b", "path: join /a + b")
    testing.equal(r4x_ok_str(stage1_xrt_path.dirname("/a/b/c.txt")), "/a/b", "path: dirname /a/b/c.txt")
    testing.equal(r4x_ok_str(stage1_xrt_path.ext("c.txt")), ".txt", "path: ext c.txt")
    testing.equal(r4x_ok_str(stage1_xrt_path.stem("c.txt")), "c", "path: stem c.txt")
    when stage1_xrt_path.is_absolute("/a") is {
        Result.ok(value: yes) => { testing.is_true(yes, "path: /a is absolute") }
        Result.error(problem: e) => { testing.fail("path: is_absolute failed: " + e.message) }
    }

    // Time: leap year and month lengths.
    testing.is_true(stage1_xrt_time.is_leap_year(2024), "time: 2024 is leap")
    testing.is_false(stage1_xrt_time.is_leap_year(2023), "time: 2023 is not leap")
    testing.equal(stage1_xrt_time.days_in_month(2024, 2), 29, "time: Feb 2024 has 29 days")
    testing.equal(stage1_xrt_time.days_in_month(2023, 2), 28, "time: Feb 2023 has 28 days")
    testing.is_true(stage1_xrt_time.valid_date(2024, 2, 29), "time: 2024-02-29 valid")
    testing.is_false(stage1_xrt_time.valid_date(2023, 2, 29), "time: 2023-02-29 invalid")
    testing.equal(r4x_ok_int(stage1_xrt_time.days_from_civil(1970, 1, 1)), 0, "time: days_from_civil epoch = 0")
    testing.equal(stage1_xrt_time.sleep_ns_valid(1000), true, "time: sleep_ns_valid(1000)")
    testing.is_false(stage1_xrt_time.sleep_ns_valid(-1), "time: sleep_ns_valid(-1) false")

    // OS state defaults.
    let osstate = stage1_xrt_os.new()
    testing.equal(stage1_xrt_os.program_name(osstate), "xrt", "os: default program name xrt")

    // Sync: mutex lifecycle.
    let mutable st = stage1_xrt_sync.state_new()
    when stage1_xrt_sync.mutex_new(st) is {
        Result.ok(value: handle) => {
            when stage1_xrt_sync.mutex_lock(st, handle) is {
                Result.ok(value: _) => {
                    when stage1_xrt_sync.mutex_unlock(st, handle) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("sync: unlock failed: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("sync: lock failed: " + e.message) }
            }
            when stage1_xrt_sync.destroy(st, handle) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("sync: destroy failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("sync: mutex_new failed: " + e.message) }
    }
}

// ---------------------------------------------------------------- stage1_xrt_unicode / bytes_api / bytes_primitives

function test_xrt_unicode_and_bytes() {
    testing.is_true(stage1_xrt_unicode.is_valid_scalar(65), "unicode: 65 valid scalar")
    testing.is_true(stage1_xrt_unicode.is_valid_scalar(233), "unicode: 233 valid scalar")
    testing.is_false(stage1_xrt_unicode.is_valid_scalar(1114112), "unicode: 0x110000 invalid scalar")
    // Encode U+00E9 (233) as UTF-8: C3 A9.
    when stage1_xrt_unicode.utf8_encode_scalar(233) is {
        Result.ok(value: cps) => {
            testing.equal(cps.length(), 2, "unicode: U+00E9 encodes to 2 bytes")
            testing.equal(cps[0], 195, "unicode: UTF-8 lead byte C3")
            testing.equal(cps[1], 169, "unicode: UTF-8 trail byte A9")
        }
        Result.error(problem: e) => { testing.fail("unicode: encode failed: " + e.message) }
    }
    // Decode a UTF-8 byte string.
    let utf8_bytes = bytes.from_string("h\u00e9")
    testing.is_true(stage1_xrt_unicode.utf8_is_valid(utf8_bytes), "unicode: 'h\\u00e9' UTF-8 valid")
    testing.equal(r4x_ok_int(stage1_xrt_unicode.string_scalar_count("h\u00e9")), 2, "unicode: string_scalar_count 2")
    when stage1_xrt_unicode.utf8_decode_all(utf8_bytes) is {
        Result.ok(value: cps) => {
            testing.equal(cps.length(), 2, "unicode: decode_all 2 scalars")
            testing.equal(cps[0], 104, "unicode: decode_all scalar 0 = h")
            testing.equal(cps[1], 233, "unicode: decode_all scalar 1 = e-acute")
        }
        Result.error(problem: e) => { testing.fail("unicode: decode_all failed: " + e.message) }
    }
    // Invalid UTF-8 byte sequence.
    let bad_bytes = bytes.new(0)
    bytes.append(bad_bytes, 255)
    bytes.append(bad_bytes, 254)
    testing.is_false(stage1_xrt_unicode.utf8_is_valid(bad_bytes), "unicode: lone 0xFF/0xFE bytes invalid UTF-8")

    // Bytes API: new/append/slice/equal/find/get.
    let mutable b = stage1_xrt_bytes_api.from_string("abcd")
    testing.equal(stage1_xrt_bytes_api.length(b), 4, "bytes_api: from_string length 4")
    when stage1_xrt_bytes_api.get(b, 2) is {
        Result.ok(value: v) => { testing.equal(v, 99, "bytes_api: get index 2 = 'c'") }
        Result.error(problem: e) => { testing.fail("bytes_api: get failed: " + e.message) }
    }
    when stage1_xrt_bytes_api.set(b, 0, 65) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("bytes_api: set failed: " + e.message) }
    }
    testing.equal(r4x_ok_str(stage1_xrt_bytes_api.to_string(b)), "Abcd", "bytes_api: set mutates and to_string")
    when stage1_xrt_bytes_api.find(b, stage1_xrt_bytes_api.from_string("bc")) is {
        Option.some(value: idx) => { testing.equal(idx, 1, "bytes_api: find 'bc' at index 1") }
        Option.none => { testing.fail("bytes_api: find 'bc' should locate") }
    }
    when stage1_xrt_bytes_api.slice(b, 1, 3) is {
        Result.ok(value: part) => { testing.equal(r4x_ok_str(stage1_xrt_bytes_api.to_string(part)), "bc", "bytes_api: slice 1..3") }
        Result.error(problem: e) => { testing.fail("bytes_api: slice failed: " + e.message) }
    }
    testing.is_true(stage1_xrt_bytes_api.equal(stage1_xrt_bytes_api.from_string("xy"), stage1_xrt_bytes_api.from_string("xy")), "bytes_api: equal identical content")
    testing.is_false(stage1_xrt_bytes_api.equal(stage1_xrt_bytes_api.from_string("xy"), stage1_xrt_bytes_api.from_string("xz")), "bytes_api: equal differs")

    // Primitives buffer.
    when stage1_xrt_bytes_primitives.prim_bytes_new(4) is {
        Result.ok(value: pb) => {
            let mutable prim = pb
            when stage1_xrt_bytes_primitives.prim_bytes_append_byte(prim, 7) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("bytes_primitives: append failed: " + e.message) }
            }
            testing.equal(stage1_xrt_bytes_primitives.prim_bytes_length(prim), 1, "bytes_primitives: length 1 after append")
            when stage1_xrt_bytes_primitives.prim_bytes_get(prim, 0) is {
                Result.ok(value: v) => { testing.equal(v, 7, "bytes_primitives: get 0 = 7") }
                Result.error(problem: e) => { testing.fail("bytes_primitives: get failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("bytes_primitives: new failed: " + e.message) }
    }
}

// ---------------------------------------------------------------- stage1_xrt_fenv / fs / io

function test_xrt_fenv_fs_io() {
    // fenv: new / flag raise / test / clear.
    let mutable fe = stage1_xrt_fenv.fenv_new()
    testing.equal(stage1_xrt_fenv.fenv_flag_count(fe), 0, "fenv: no flag handles before getexceptflag")
    testing.equal(stage1_xrt_fenv.fenv_environment_count(fe), 0, "fenv: no environment handles initially")
    when stage1_xrt_fenv.fenv_raise(fe, 1) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("fenv: raise failed: " + e.message) }
    }
    testing.equal(stage1_xrt_fenv.fenv_test(fe, 1), 1, "fenv: raised flag is set")
    when stage1_xrt_fenv.fenv_clear(fe, 1) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("fenv: clear failed: " + e.message) }
    }
    testing.equal(stage1_xrt_fenv.fenv_test(fe, 1), 0, "fenv: cleared flag is unset")
    testing.equal(stage1_xrt_fenv.fenv_getround(fe), 0, "fenv: default rounding mode nearest")

    // fs: simulated filesystem table.
    let mutable ft = stage1_xrt_fs.table_new()
    when stage1_xrt_fs.write_text(ft, "/a.txt", "hello") is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("fs: write_text failed: " + e.message) }
    }
    testing.is_true(stage1_xrt_fs.exists(ft, "/a.txt"), "fs: written file exists")
    when stage1_xrt_fs.read_text(ft, "/a.txt") is {
        Result.ok(value: text) => { testing.equal(text, "hello", "fs: read_text roundtrip") }
        Result.error(problem: e) => { testing.fail("fs: read_text failed: " + e.message) }
    }

    // io: in-memory stream.
    let mutable iot = stage1_xrt_io.table_new()
    when stage1_xrt_io.open_memory_text(iot, "xyz") is {
        Result.ok(value: handle) => {
            when stage1_xrt_io.read(iot, handle, 2) is {
                Result.ok(value: data) => {
                    when bytes.to_string(data) is {
                        Result.ok(value: text) => { testing.equal(text, "xy", "io: read 2 bytes from memory stream") }
                        Result.error(problem: e) => { testing.fail("io: bytes_to_string failed: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("io: read failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("io: open_memory_text failed: " + e.message) }
    }
}

// ---------------------------------------------------------------- stage1_xrt_stackmaps

function r4x_stack_xir() -> Stage1XirProgram {
    // add(a, b) = a + b ; main = add(20, 22)
    let add = Stage1XirFunc(
        xname: "add",
        xparams: [0, 1],
        xnslots: 3,
        xbody: [
            Stage1XirInstr.i_binary(payload: Stage1XirBinary(dst: 2, op: "+", left: 0, right: 1)),
            Stage1XirInstr.i_return(value: Option.some(value: 2)),
        ],
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: [Stage1XirScalarKind.sk_int, Stage1XirScalarKind.sk_int, Stage1XirScalarKind.sk_int],
        xret_kind: Stage1XirScalarKind.sk_int,
        xcapture_count: 0,
        xparam_names: ["a", "b"],
        xnaked: false)
    let mainf = Stage1XirFunc(
        xname: "main",
        xparams: [],
        xnslots: 3,
        xbody: [
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 0, value: 20)),
            Stage1XirInstr.i_const_int(payload: Stage1XirConstInt(dst: 1, value: 22)),
            Stage1XirInstr.i_call(payload: Stage1XirCall(dst: 2, name: "add", args: [0, 1])),
            Stage1XirInstr.i_return(value: Option.some(value: 2)),
        ],
        xpos: Stage1AstPos(line: 1, column: 1),
        xslot_kinds: [Stage1XirScalarKind.sk_int, Stage1XirScalarKind.sk_int, Stage1XirScalarKind.sk_int],
        xret_kind: Stage1XirScalarKind.sk_int,
        xcapture_count: 0,
        xparam_names: [],
        xnaked: false)
    return Stage1XirProgram(
        functions: [add, mainf],
        globals: [],
        global_kinds: [],
        init_slots: 0,
        init_body: [],
        records: [],
        choices: [],
        global_asm: [],
        main_name: "main")
}

function test_xrt_stackmaps() {
    testing.equal(stage1_xrt_stackmaps.slot_bytes(), 8, "stackmaps: slot_bytes 8")
    testing.equal(stage1_xrt_stackmaps.frame_alignment(), 16, "stackmaps: frame_alignment 16")
    testing.equal(stage1_xrt_stackmaps.slot_offset(0), -8, "stackmaps: slot_offset 0 = -8")
    testing.equal(stage1_xrt_stackmaps.slot_offset(1), -16, "stackmaps: slot_offset 1 = -16")
    when stage1_xrt_stackmaps.frame_for_slots(3) is {
        Result.ok(value: frame) => {
            testing.equal(frame.sf_slot_count, 3, "stackmaps: frame slot count 3")
            testing.equal(frame.sf_raw_bytes, 24, "stackmaps: frame raw bytes 24")
            testing.equal(frame.sf_aligned_bytes, 32, "stackmaps: frame aligned bytes 32")
        }
        Result.error(problem: e) => { testing.fail("stackmaps: frame_for_slots failed: " + e.message) }
    }
    when stage1_xrt_stackmaps.frame_for_slots(-1) is {
        Result.ok(value: _) => { testing.fail("stackmaps: negative slot count must fail") }
        Result.error(problem: _) => { }
    }
    // Analyze a real XIR program: function map, roots, safepoints, encoding.
    let prog = r4x_stack_xir()
    when stage1_xrt_stackmaps.analyze_program(prog) is {
        Result.ok(value: pmap) => {
            testing.equal(pmap.smp_functions.length(), 2, "stackmaps: two function maps")
            when stage1_xrt_stackmaps.lookup_function(pmap, "add") is {
                Option.some(value: fm) => {
                    testing.equal(fm.sm_name, "add", "stackmaps: lookup add by name")
                    testing.equal(fm.sm_instruction_count, 2, "stackmaps: add instruction count 2")
                    testing.equal(fm.sm_param_slots.length(), 2, "stackmaps: add has two param slots")
                }
                Option.none => { testing.fail("stackmaps: lookup_function add should find") }
            }
            testing.is_none(stage1_xrt_stackmaps.lookup_function(pmap, "no_such"), "stackmaps: lookup unknown -> none")
            let encoded = stage1_xrt_stackmaps.encode_program_map(pmap)
            testing.is_true(encoded.length() > 0, "stackmaps: encode_program_map non-empty")
            testing.is_true(strings.contains(encoded, "add"), "stackmaps: encoded map mentions add")
        }
        Result.error(problem: e) => { testing.fail("stackmaps: analyze_program failed: " + e.message) }
    }
    // Root table helpers.
    let roots = [
        Stage1XrtStackRoot(sr_slot: 0, sr_offset: -8, sr_kind: Stage1XirScalarKind.sk_int),
        Stage1XrtStackRoot(sr_slot: 2, sr_offset: -24, sr_kind: Stage1XirScalarKind.sk_float),
    ]
    testing.equal(stage1_xrt_stackmaps.root_slots(roots).length(), 2, "stackmaps: root_slots length 2")
    testing.is_true(stage1_xrt_stackmaps.root_contains_slot(roots, 2), "stackmaps: root_contains_slot 2")
    testing.is_false(stage1_xrt_stackmaps.root_contains_slot(roots, 9), "stackmaps: root_contains_slot 9 false")
    testing.is_true(stage1_xrt_stackmaps.kind_is_root_eligible(Stage1XirScalarKind.sk_unknown), "stackmaps: unknown kind root eligible")
    testing.is_false(stage1_xrt_stackmaps.kind_is_root_eligible(Stage1XirScalarKind.sk_int), "stackmaps: int kind is not root eligible")
    testing.equal(stage1_xrt_stackmaps.kind_name(Stage1XirScalarKind.sk_float), "float", "stackmaps: kind_name float")
}

// ---------------------------------------------------------------- stage1_xrt_gc selection (DEFAULT LXR HARD CHECK)

function test_xrt_gc_selection() {
    // HARD CHECK: the default GC must be LXR.
    testing.equal(stage1_xrt_gc.kind_name(stage1_xrt_gc.default_kind()), "lxr", "gc: default GC is lxr (hard check)")
    testing.equal(stage1_xrt_gc.kind_code(stage1_xrt_gc.default_kind()), 3, "gc: default kind code is lxr (3)")
    let kinds = stage1_xrt_gc.available_kinds()
    testing.is_true(kinds.length() >= 5, "gc: at least 5 available kinds")
    let mutable saw_zgc = false
    let mutable saw_greentea = false
    let mutable saw_dat_as = false
    let mutable saw_lxr = false
    let mutable i = 0
    while i < kinds.length() {
        let n = stage1_xrt_gc.kind_name(kinds[i])
        if n == "zgc" then { saw_zgc = true }
        if n == "greentea" then { saw_greentea = true }
        if n == "datas" then { saw_dat_as = true }
        if n == "lxr" then { saw_lxr = true }
        i += 1
    }
    testing.is_true(saw_lxr, "gc: lxr available")
    testing.is_true(saw_zgc, "gc: zgc available")
    testing.is_true(saw_greentea, "gc: greentea available")
    testing.is_true(saw_dat_as, "gc: datas available")

    // Kind parsing: canonical names and aliases.
    when stage1_xrt_gc.kind_parse("lxr") is {
        Option.some(value: k) => { testing.equal(stage1_xrt_gc.kind_name(k), "lxr", "gc: parse lxr") }
        Option.none => { testing.fail("gc: kind_parse lxr failed") }
    }
    when stage1_xrt_gc.kind_parse("zgc") is {
        Option.some(value: k) => { testing.equal(stage1_xrt_gc.kind_name(k), "zgc", "gc: parse zgc") }
        Option.none => { testing.fail("gc: kind_parse zgc failed") }
    }
    when stage1_xrt_gc.kind_parse("Go Green Tea") is {
        Option.some(value: k) => { testing.equal(stage1_xrt_gc.kind_name(k), "greentea", "gc: parse 'Go Green Tea' normalizes") }
        Option.none => { testing.fail("gc: kind_parse 'Go Green Tea' failed") }
    }
    when stage1_xrt_gc.kind_parse("DATAS") is {
        Option.some(value: k) => { testing.equal(stage1_xrt_gc.kind_name(k), "datas", "gc: parse DATAS case-insensitive") }
        Option.none => { testing.fail("gc: kind_parse DATAS failed") }
    }
    testing.is_none(stage1_xrt_gc.kind_parse("bogus-gc"), "gc: kind_parse unknown -> none")

    // kind_resolve: default/empty resolve to LXR; explicit resolves; unknown errors.
    when stage1_xrt_gc.kind_resolve("default") is {
        Result.ok(value: k) => { testing.equal(stage1_xrt_gc.kind_name(k), "lxr", "gc: resolve default -> lxr") }
        Result.error(problem: e) => { testing.fail("gc: resolve default failed: " + e.message) }
    }
    when stage1_xrt_gc.kind_resolve("") is {
        Result.ok(value: k) => { testing.equal(stage1_xrt_gc.kind_name(k), "lxr", "gc: resolve empty -> lxr") }
        Result.error(problem: e) => { testing.fail("gc: resolve empty failed: " + e.message) }
    }
    when stage1_xrt_gc.kind_resolve("zgc") is {
        Result.ok(value: k) => { testing.equal(stage1_xrt_gc.kind_name(k), "zgc", "gc: resolve zgc") }
        Result.error(problem: e) => { testing.fail("gc: resolve zgc failed: " + e.message) }
    }
    when stage1_xrt_gc.kind_resolve("greentea") is {
        Result.ok(value: k) => { testing.equal(stage1_xrt_gc.kind_name(k), "greentea", "gc: resolve greentea") }
        Result.error(problem: e) => { testing.fail("gc: resolve greentea failed: " + e.message) }
    }
    when stage1_xrt_gc.kind_resolve("datas") is {
        Result.ok(value: k) => { testing.equal(stage1_xrt_gc.kind_name(k), "datas", "gc: resolve datas") }
        Result.error(problem: e) => { testing.fail("gc: resolve datas failed: " + e.message) }
    }
    when stage1_xrt_gc.kind_resolve("bogus") is {
        Result.ok(value: _) => { testing.fail("gc: resolve unknown must error") }
        Result.error(problem: e) => {
            testing.is_true(strings.contains(e.message, "bogus"), "gc: unknown resolve error mentions name: " + e.message)
        }
    }

    // Descriptors: four named collectors + mark-sweep have coherent flags.
    let desc_lxr = stage1_xrt_gc.describe(stage1_xrt_gc.default_kind())
    testing.equal(desc_lxr.gd_name, "lxr", "gc: descriptor name lxr")
    testing.is_true(desc_lxr.gd_reference_counting, "gc: lxr descriptor is reference counting")
    testing.is_true(desc_lxr.gd_compacting, "gc: lxr descriptor is compacting")
    testing.equal(desc_lxr.gd_module, "stage1_xrt_lxr", "gc: lxr descriptor module")
    let desc_zgc = stage1_xrt_gc.describe(Stage1XrtGcKind.gck_zgc)
    testing.equal(desc_zgc.gd_name, "zgc", "gc: descriptor zgc")
    testing.is_true(desc_zgc.gd_concurrent, "gc: zgc is concurrent")
    testing.equal(desc_zgc.gd_module, "stage1_xrt_zgc", "gc: zgc descriptor module")
    let desc_gt = stage1_xrt_gc.describe(Stage1XrtGcKind.gck_greentea)
    testing.equal(desc_gt.gd_name, "greentea", "gc: descriptor greentea")
    testing.equal(desc_gt.gd_module, "stage1_xrt_greentea", "gc: greentea descriptor module")
    let desc_datas = stage1_xrt_gc.describe(Stage1XrtGcKind.gck_datas)
    testing.equal(desc_datas.gd_name, "datas", "gc: descriptor datas")
    testing.is_true(desc_datas.gd_generational, "gc: datas is generational")
    testing.equal(desc_datas.gd_module, "stage1_xrt_datas", "gc: datas descriptor module")
    let all_descs = stage1_xrt_gc.describe_all()
    testing.equal(all_descs.length(), kinds.length(), "gc: describe_all covers every kind")

    // Selection object: default is LXR; set_default switches; set_default_name works.
    let mutable sel = stage1_xrt_gc.selection_new()
    testing.equal(stage1_xrt_gc.kind_name(stage1_xrt_gc.selection_default(sel)), "lxr", "gc: fresh selection default lxr")
    when stage1_xrt_gc.selection_set_default(sel, Stage1XrtGcKind.gck_zgc) is {
        Result.ok(value: _) => {
            testing.equal(stage1_xrt_gc.kind_name(stage1_xrt_gc.selection_default(sel)), "zgc", "gc: selection_set_default zgc")
        }
        Result.error(problem: e) => { testing.fail("gc: selection_set_default failed: " + e.message) }
    }
    when stage1_xrt_gc.selection_set_default_name(sel, "datas") is {
        Result.ok(value: k) => { testing.equal(stage1_xrt_gc.kind_name(k), "datas", "gc: selection_set_default_name datas") }
        Result.error(problem: e) => { testing.fail("gc: selection_set_default_name failed: " + e.message) }
    }
    when stage1_xrt_gc.selection_resolve(sel, "default") is {
        Result.ok(value: k) => { testing.equal(stage1_xrt_gc.kind_name(k), "datas", "gc: selection_resolve default follows selection") }
        Result.error(problem: e) => { testing.fail("gc: selection_resolve failed: " + e.message) }
    }
    when stage1_xrt_gc.selection_resolve(sel, "lxr") is {
        Result.ok(value: k) => { testing.equal(stage1_xrt_gc.kind_name(k), "lxr", "gc: selection_resolve explicit lxr overrides") }
        Result.error(problem: e) => { testing.fail("gc: selection_resolve lxr failed: " + e.message) }
    }
}

// ---------------------------------------------------------------- stage1_xrt_alloc (mark-sweep)

function test_xrt_alloc_heap() {
    let mutable heap = stage1_xrt_alloc.heap_new()
    let a = r4x_ok_int(stage1_xrt_alloc.alloc_bytes(heap, 16, 0))
    let b = r4x_ok_int(stage1_xrt_alloc.alloc_words(heap, 2, 0))
    testing.is_true(stage1_xrt_alloc.is_live(heap, a), "alloc: object a live")
    testing.is_true(stage1_xrt_alloc.is_live(heap, b), "alloc: object b live")
    testing.equal(r4x_ok_int(stage1_xrt_alloc.object_bytes(heap, a)), 32, "alloc: object_bytes a = header 16 + payload 16")
    // Root a only: collect should reclaim b.
    when stage1_xrt_alloc.root_add(heap, a) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("alloc: root_add failed: " + e.message) }
    }
    let coll = stage1_xrt_alloc.collect(heap)
    testing.is_true(coll.reclaimed_objects >= 1, "alloc: collect reclaimed the unrooted object")
    testing.is_true(stage1_xrt_alloc.is_live(heap, a), "alloc: rooted object survives collection")
    testing.is_false(stage1_xrt_alloc.is_live(heap, b), "alloc: unrooted object freed after collection")
    when stage1_xrt_alloc.verify(heap) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("alloc: verify failed: " + e.message) }
    }
    let st = stage1_xrt_alloc.stats(heap)
    testing.equal(st.live_objects, 1, "alloc: stats live_objects 1 after collect")
    // Byte get/set roundtrip on object a.
    when stage1_xrt_alloc.set_byte(heap, a, 3, 200) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("alloc: set_byte failed: " + e.message) }
    }
    testing.equal(r4x_ok_int(stage1_xrt_alloc.get_byte(heap, a, 3)), 200, "alloc: get_byte after set_byte")
}

// ---------------------------------------------------------------- stage1_xrt_lxr (LXR)

function test_xrt_lxr_heap() {
    let mutable heap = stage1_xrt_lxr.heap_new()
    let a = r4x_ok_int(stage1_xrt_lxr.alloc_bytes(heap, 16, 0))
    let b = r4x_ok_int(stage1_xrt_lxr.alloc_bytes(heap, 24, 0))
    testing.is_true(stage1_xrt_lxr.is_live(heap, a), "lxr: object a live")
    testing.is_true(stage1_xrt_lxr.is_live(heap, b), "lxr: object b live")
    testing.equal(r4x_ok_int(stage1_xrt_lxr.object_bytes(heap, a)), 32, "lxr: object_bytes a = header 16 + payload 16")
    when stage1_xrt_lxr.root_add(heap, a) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("lxr: root_add failed: " + e.message) }
    }
    when stage1_xrt_lxr.collect(heap) is {
        Result.ok(value: cs) => {
            testing.is_true(cs.pause.reclaimed_objects >= 1, "lxr: collect reclaimed the unrooted object")
        }
        Result.error(problem: e) => { testing.fail("lxr: collect failed: " + e.message) }
    }
    testing.is_true(stage1_xrt_lxr.is_live(heap, a), "lxr: rooted object survives collection")
    testing.is_false(stage1_xrt_lxr.is_live(heap, b), "lxr: unrooted object reclaimed")
    when stage1_xrt_lxr.verify(heap) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("lxr: verify failed: " + e.message) }
    }
    let st = stage1_xrt_lxr.stats(heap)
    testing.equal(st.live_objects, 1, "lxr: stats live_objects 1 after collect")
    testing.is_true(st.rc_reclaimed + st.trace_reclaimed >= 1, "lxr: reclaimed counter incremented")
    testing.is_true(st.allocations >= 2, "lxr: allocations counter >= 2")
    // Byte roundtrip.
    when stage1_xrt_lxr.set_byte(heap, a, 2, 77) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("lxr: set_byte failed: " + e.message) }
    }
    testing.equal(r4x_ok_int(stage1_xrt_lxr.get_byte(heap, a, 2)), 77, "lxr: get_byte after set_byte")
    // Root removal + second collect reclaims a.
    testing.equal(stage1_xrt_lxr.root_remove(heap, a), true, "lxr: root_remove returns true")
    when stage1_xrt_lxr.collect(heap) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("lxr: second collect failed: " + e.message) }
    }
    testing.is_false(stage1_xrt_lxr.is_live(heap, a), "lxr: unrooted a reclaimed on second collect")
    testing.equal(stage1_xrt_lxr.stats(heap).live_objects, 0, "lxr: live_objects 0 after all collected")
    when stage1_xrt_lxr.verify(heap) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("lxr: verify after second collect failed: " + e.message) }
    }
}

// ---------------------------------------------------------------- stage1_xrt_zgc (ZGC)

function test_xrt_zgc_heap() {
    let mutable heap = stage1_xrt_zgc.heap_new()
    let a = r4x_ok_int(stage1_xrt_zgc.alloc_bytes(heap, 24, 0))
    let b = r4x_ok_int(stage1_xrt_zgc.alloc_bytes(heap, 24, 0))
    testing.is_true(stage1_xrt_zgc.is_live(heap, a), "zgc: object a live")
    testing.is_true(stage1_xrt_zgc.is_live(heap, b), "zgc: object b live")
    testing.equal(r4x_ok_int(stage1_xrt_zgc.object_bytes(heap, a)), 40, "zgc: object_bytes a = header 16 + payload 24")
    when stage1_xrt_zgc.root_add(heap, a) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("zgc: root_add failed: " + e.message) }
    }
    when stage1_xrt_zgc.collect(heap) is {
        Result.ok(value: cs) => {
            testing.is_true(cs.swept_objects >= 1, "zgc: collect swept the unrooted object")
        }
        Result.error(problem: e) => { testing.fail("zgc: collect failed: " + e.message) }
    }
    testing.is_true(stage1_xrt_zgc.is_live(heap, a), "zgc: rooted object survives collection")
    testing.is_false(stage1_xrt_zgc.is_live(heap, b), "zgc: unrooted object swept")
    when stage1_xrt_zgc.verify(heap) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("zgc: verify failed: " + e.message) }
    }
    let st = stage1_xrt_zgc.stats(heap)
    testing.equal(st.live_objects, 1, "zgc: stats live_objects 1 after collect")
    // Byte roundtrip.
    when stage1_xrt_zgc.set_byte(heap, a, 0, 55) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("zgc: set_byte failed: " + e.message) }
    }
    testing.equal(r4x_ok_int(stage1_xrt_zgc.get_byte(heap, a, 0)), 55, "zgc: get_byte after set_byte")
    // Root removal + second collect reclaims a.
    testing.equal(stage1_xrt_zgc.root_remove(heap, a), true, "zgc: root_remove returns true")
    when stage1_xrt_zgc.collect(heap) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("zgc: second collect failed: " + e.message) }
    }
    testing.is_false(stage1_xrt_zgc.is_live(heap, a), "zgc: unrooted a reclaimed on second collect")
}

// ---------------------------------------------------------------- stage1_xrt_greentea (Green Tea)

function test_xrt_greentea_heap() {
    let mutable heap = stage1_xrt_greentea.heap_new()
    let a = r4x_ok_int(stage1_xrt_greentea.alloc_bytes(heap, 24, 0))
    let b = r4x_ok_int(stage1_xrt_greentea.alloc_bytes(heap, 24, 0))
    testing.is_true(stage1_xrt_greentea.object_live(heap, a), "greentea: object a live")
    testing.is_true(stage1_xrt_greentea.object_live(heap, b), "greentea: object b live")
    when stage1_xrt_greentea.root_add(heap, a) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("greentea: root_add failed: " + e.message) }
    }
    when stage1_xrt_greentea.collect(heap) is {
        Result.ok(value: sr) => {
            testing.is_true(sr.reclaimed_objects >= 1, "greentea: collect reclaimed the unrooted object")
        }
        Result.error(problem: e) => { testing.fail("greentea: collect failed: " + e.message) }
    }
    testing.is_true(stage1_xrt_greentea.object_live(heap, a), "greentea: rooted object survives collection")
    testing.is_false(stage1_xrt_greentea.object_live(heap, b), "greentea: unrooted object reclaimed")
    when stage1_xrt_greentea.verify(heap) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("greentea: verify failed: " + e.message) }
    }
    let st = stage1_xrt_greentea.stats(heap)
    testing.equal(st.live_objects, 1, "greentea: stats live_objects 1 after collect")
    testing.is_true(st.allocations >= 2, "greentea: allocations counter >= 2")
    // String allocation roundtrip through the Green Tea heap.
    when stage1_xrt_greentea.alloc_string(heap, "hi") is {
        Result.ok(value: sid) => {
            when stage1_xrt_greentea.string_value(heap, sid) is {
                Result.ok(value: text) => { testing.equal(text, "hi", "greentea: string allocation roundtrips") }
                Result.error(problem: e) => { testing.fail("greentea: string_value failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("greentea: alloc_string failed: " + e.message) }
    }
}

// ---------------------------------------------------------------- stage1_xrt_datas (DATAS)

function test_xrt_datas_heap() {
    let mutable heap = stage1_xrt_datas.heap_new()
    let a = r4x_ok_int(stage1_xrt_datas.alloc_bytes(heap, 24, 0))
    let b = r4x_ok_int(stage1_xrt_datas.alloc_bytes(heap, 24, 0))
    testing.is_true(stage1_xrt_datas.is_live(heap, a), "datas: object a live")
    testing.is_true(stage1_xrt_datas.is_live(heap, b), "datas: object b live")
    when stage1_xrt_datas.root_add(heap, a) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("datas: root_add failed: " + e.message) }
    }
    let coll = stage1_xrt_datas.collect_full(heap)
    testing.is_true(coll.reclaimed_objects >= 1, "datas: collect_full reclaimed the unrooted object")
    testing.is_true(stage1_xrt_datas.is_live(heap, a), "datas: rooted object survives collection")
    testing.is_false(stage1_xrt_datas.is_live(heap, b), "datas: unrooted object reclaimed")
    when stage1_xrt_datas.verify(heap) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("datas: verify failed: " + e.message) }
    }
    let st = stage1_xrt_datas.stats(heap)
    testing.equal(st.live_objects, 1, "datas: stats live_objects 1 after collect")
    testing.is_true(st.allocations >= 2, "datas: allocations counter >= 2")
    // Generation-specific collections also work.
    let gen0 = stage1_xrt_datas.collect_gen0(heap)
    testing.is_true(gen0.live_objects >= 1, "datas: collect_gen0 keeps rooted object")
    // Byte roundtrip.
    when stage1_xrt_datas.set_byte(heap, a, 1, 66) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("datas: set_byte failed: " + e.message) }
    }
    testing.equal(r4x_ok_int(stage1_xrt_datas.get_byte(heap, a, 1)), 66, "datas: get_byte after set_byte")
}

// ---------------------------------------------------------------- stage1_xrt_gc_facade (all four)

function r4x_facade_alloc_root_collect(kind_name: string) {
    when stage1_xrt_gc_facade.create_with_name(kind_name) is {
        Result.ok(value: facade) => {
            let mutable f = facade
            testing.equal(stage1_xrt_gc_facade.active_name(f), kind_name, "facade: active_name " + kind_name)
            when stage1_xrt_gc_facade.alloc_bytes(f, 16, 0) is {
                Result.ok(value: id) => {
                    when stage1_xrt_gc_facade.root_add(f, id) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("facade(" + kind_name + "): root_add failed: " + e.message) }
                    }
                    // A handle tracks the object across collections (lxr may
                    // forward/evacuate, datas renumbers object ids).
                    let mutable handle = -1
                    when stage1_xrt_gc_facade.handle_create(f, id) is {
                        Result.ok(value: h) => { handle = h }
                        Result.error(problem: e) => { testing.fail("facade(" + kind_name + "): handle_create failed: " + e.message) }
                    }
                    when stage1_xrt_gc_facade.collect(f) is {
                        Result.ok(value: col) => {
                            testing.is_true(col.col_live_objects >= 1, "facade(" + kind_name + "): collect keeps rooted object")
                        }
                        Result.error(problem: e) => { testing.fail("facade(" + kind_name + "): collect failed: " + e.message) }
                    }
                    // Resolve the handle: the rooted object must still be live.
                    when stage1_xrt_gc_facade.handle_get(f, handle) is {
                        Result.ok(value: live_id) => {
                            testing.is_true(stage1_xrt_gc_facade.is_live(f, live_id),
                                "facade(" + kind_name + "): rooted object still live after collect (handle resolve)")
                        }
                        Result.error(problem: e) => { testing.fail("facade(" + kind_name + "): handle_get failed: " + e.message) }
                    }
                    let st = stage1_xrt_gc_facade.stats(f)
                    testing.equal(st.fs_kind, stage1_xrt_gc_facade.active_kind(f), "facade(" + kind_name + "): stats kind matches active kind")
                    testing.is_true(st.fs_allocations >= 1, "facade(" + kind_name + "): stats allocations >= 1")
                    when stage1_xrt_gc_facade.verify(f) is {
                        Result.ok(value: _) => { }
                        Result.error(problem: e) => { testing.fail("facade(" + kind_name + "): verify failed: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("facade(" + kind_name + "): alloc_bytes failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("facade: create_with_name " + kind_name + " failed: " + e.message) }
    }
}

function test_xrt_gc_facade() {
    // Default facade must be LXR.
    let default_facade = stage1_xrt_gc_facade.create()
    testing.equal(stage1_xrt_gc_facade.active_name(default_facade), "lxr", "facade: default facade is lxr (hard check)")
    let desc = stage1_xrt_gc_facade.active_descriptor(default_facade)
    testing.equal(desc.gd_name, "lxr", "facade: active descriptor lxr")
    // Capabilities for each kind (kind codes: 0 mark-sweep, 1 zgc,
    // 2 greentea, 3 lxr, 4 datas).
    let caps = stage1_xrt_gc_facade.capabilities_for_kind(Stage1XrtGcKind.gck_lxr)
    testing.is_true(caps.cap_byte_fill, "facade: lxr supports byte_fill")
    testing.is_true(caps.cap_resolve_id, "facade: lxr supports resolve_id")
    testing.is_true(caps.cap_handles, "facade: lxr supports handles")
    testing.is_false(caps.cap_alloc_string, "facade: lxr has no alloc_string (byte-fill alloc only)")
    let caps_ms = stage1_xrt_gc_facade.capabilities_for_kind(Stage1XrtGcKind.gck_marksweep)
    testing.is_true(caps_ms.cap_alloc_string, "facade: mark-sweep supports alloc_string")
    let caps_zgc = stage1_xrt_gc_facade.capabilities_for_kind(Stage1XrtGcKind.gck_zgc)
    testing.is_true(caps_zgc.cap_resolve_id, "facade: zgc supports resolve_id")
    testing.is_true(caps_zgc.cap_minor_collection, "facade: zgc supports minor collection")
    let caps_datas = stage1_xrt_gc_facade.capabilities_for_kind(Stage1XrtGcKind.gck_datas)
    testing.is_true(caps_datas.cap_handles, "facade: datas supports handles")
    testing.is_true(caps_datas.cap_minor_collection, "facade: datas supports minor collection")
    testing.is_false(caps_datas.cap_resolve_id, "facade: datas has no resolve_id")
    // All four collectors through the facade: alloc + root + collect + verify.
    r4x_facade_alloc_root_collect("lxr")
    r4x_facade_alloc_root_collect("zgc")
    r4x_facade_alloc_root_collect("greentea")
    r4x_facade_alloc_root_collect("datas")
    // create_with_kind rejects nothing for the valid four kinds.
    when stage1_xrt_gc_facade.create_with_kind(Stage1XrtGcKind.gck_datas) is {
        Result.ok(value: f) => {
            testing.equal(stage1_xrt_gc_facade.active_name(f), "datas", "facade: create_with_kind datas")
        }
        Result.error(problem: e) => { testing.fail("facade: create_with_kind datas failed: " + e.message) }
    }
    // create_with_name unknown -> error.
    when stage1_xrt_gc_facade.create_with_name("not-a-gc") is {
        Result.ok(value: _) => { testing.fail("facade: create_with_name unknown must fail") }
        Result.error(problem: _) => { }
    }
}

// ---------------------------------------------------------------- main

function main() {
    print("test_r4_xrt_gc: stage1_xrt core")
    test_xrt_core()
    print("test_r4_xrt_gc: stage1_xrt_bits")
    test_xrt_bits()
    print("test_r4_xrt_gc: stage1_xrt_binary")
    test_xrt_binary()
    print("test_r4_xrt_gc: stage1_xrt_encoding")
    test_xrt_encoding()
    print("test_r4_xrt_gc: stage1_xrt_float / fmt / math")
    test_xrt_float_fmt_math()
    print("test_r4_xrt_gc: stage1_xrt_map / list / mem")
    test_xrt_map_list_mem()
    print("test_r4_xrt_gc: stage1_xrt_path / time / os / sync")
    test_xrt_path_time_os_sync()
    print("test_r4_xrt_gc: stage1_xrt_unicode / bytes_api / bytes_primitives")
    test_xrt_unicode_and_bytes()
    print("test_r4_xrt_gc: stage1_xrt_fenv / fs / io")
    test_xrt_fenv_fs_io()
    print("test_r4_xrt_gc: stage1_xrt_stackmaps")
    test_xrt_stackmaps()
    print("test_r4_xrt_gc: stage1_xrt_gc selection (default lxr hard check)")
    test_xrt_gc_selection()
    print("test_r4_xrt_gc: stage1_xrt_alloc")
    test_xrt_alloc_heap()
    print("test_r4_xrt_gc: stage1_xrt_lxr")
    test_xrt_lxr_heap()
    print("test_r4_xrt_gc: stage1_xrt_zgc")
    test_xrt_zgc_heap()
    print("test_r4_xrt_gc: stage1_xrt_greentea")
    test_xrt_greentea_heap()
    print("test_r4_xrt_gc: stage1_xrt_datas")
    test_xrt_datas_heap()
    print("test_r4_xrt_gc: stage1_xrt_gc_facade")
    test_xrt_gc_facade()
    print("test_r4_xrt_gc: all checks passed")
}
