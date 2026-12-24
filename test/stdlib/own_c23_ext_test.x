// Focused C23 semantics tests for owner c23 ext/platform modules:
//   cstdio (formatting corners, %b/%o/#, NaN/Inf, zero-padding, freopen),
//   cwchar (c16/mbrtoc16, c8/mbrtoc8, Annex K wcs*), cthreads (thrd_exit,
//   TSS destructors, cnd_destroy, thrd_sleep), ctime (time bases, strftime).
import bytes
import cstdio
import cthreads
import ctime
import cwchar
import errors
import fenv
import filesystem
import io
import math
import testing
import threadx
import time

function pf(format_text: string, args: [CFormatValue], expected: string) {
    when cstdio.printf(format_text, args) is {
        Result.ok(value: text) => { testing.equal(text, expected) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function main() {
    // ---- cstdio: integer formatting corners ----
    // zero padding goes after sign and base prefix
    pf("%06d", [CFormatValue.fmt_int(value: -42)], "-00042")
    pf("%+06d", [CFormatValue.fmt_int(value: 42)], "+00042")
    pf("%#08x", [CFormatValue.fmt_int(value: 255)], "0x0000ff")
    pf("%#08X", [CFormatValue.fmt_int(value: 255)], "0X0000FF")
    // precision overrides the 0 flag and disables prefix suppression of octal #
    pf("%#8.4x", [CFormatValue.fmt_int(value: 10)], "  0x000a")
    pf("%#.0o", [CFormatValue.fmt_int(value: 0)], "0")
    pf("%#.4o", [CFormatValue.fmt_int(value: 10)], "0012")
    pf("%#o", [CFormatValue.fmt_int(value: 0)], "0")
    pf("%#o", [CFormatValue.fmt_int(value: 8)], "010")
    // C23 binary conversions
    pf("%b", [CFormatValue.fmt_int(value: 5)], "101")
    pf("%#b", [CFormatValue.fmt_int(value: 5)], "0b101")
    pf("%#B", [CFormatValue.fmt_int(value: 5)], "0B101")
    pf("%B", [CFormatValue.fmt_int(value: 5)], "101")
    pf("%08b", [CFormatValue.fmt_int(value: 5)], "00000101")
    // negative field width means left-justify
    pf("%*d|", [CFormatValue.fmt_int(value: -5), CFormatValue.fmt_int(value: 9)], "9    |")
    // negative precision is treated as absent
    pf("%.*f", [CFormatValue.fmt_int(value: -2), CFormatValue.fmt_float(value: 3.14159)], "3.141590")
    // string precision and width
    pf("%.0s|", [CFormatValue.fmt_text(value: "abc")], "|")
    pf("%6.2s|", [CFormatValue.fmt_text(value: "abcdef")], "    ab|")

    // ---- cstdio: float formatting corners ----
    let inf = 1.0 / 0.0
    let nan = 0.0 / 0.0
    // zero padding is suppressed with an explicit precision, and for inf/nan
    pf("%8.3f", [CFormatValue.fmt_float(value: 1.5)], "   1.500")
    pf("%08.2f", [CFormatValue.fmt_float(value: 1.5)], "00001.50")
    pf("%+08.2f", [CFormatValue.fmt_float(value: 1.5)], "+0001.50")
    pf("%08f", [CFormatValue.fmt_float(value: inf)], "     inf")
    pf("%-8f|", [CFormatValue.fmt_float(value: inf)], "inf     |")
    pf("%f", [CFormatValue.fmt_float(value: inf)], "inf")
    pf("%F", [CFormatValue.fmt_float(value: -inf)], "-INF")
    pf("%+f", [CFormatValue.fmt_float(value: inf)], "+inf")
    pf("%f", [CFormatValue.fmt_float(value: nan)], "nan")
    pf("%F", [CFormatValue.fmt_float(value: nan)], "NAN")
    pf("%+f", [CFormatValue.fmt_float(value: nan)], "+nan")
    // '#' keeps the decimal point in f/e/g
    pf("%#.0f", [CFormatValue.fmt_float(value: 1.0)], "1.")
    pf("%#.0e", [CFormatValue.fmt_float(value: 1.0)], "1.e+00")
    pf("%#.4g", [CFormatValue.fmt_float(value: 1.0)], "1.000")
    pf("%#g", [CFormatValue.fmt_float(value: 0.0)], "0.00000")
    // %g boundary/rounding cases
    pf("%g", [CFormatValue.fmt_float(value: 0.0001)], "0.0001")
    pf("%g", [CFormatValue.fmt_float(value: 0.00001)], "1e-05")
    pf("%g", [CFormatValue.fmt_float(value: 999999.0)], "999999")
    pf("%g", [CFormatValue.fmt_float(value: 1000000.0)], "1e+06")
    pf("%.3g", [CFormatValue.fmt_float(value: 999.9)], "1e+03")
    pf("%.1g", [CFormatValue.fmt_float(value: 0.00009)], "9e-05")
    pf("%g", [CFormatValue.fmt_float(value: 0.0)], "0")
    pf("%.3g", [CFormatValue.fmt_float(value: 100.0)], "100")
    // %a hex float
    pf("%a", [CFormatValue.fmt_float(value: 1.5)], "0x1.8p+0")
    pf("%a", [CFormatValue.fmt_float(value: 0.0)], "0x0p+0")
    pf("%a", [CFormatValue.fmt_float(value: -1.0)], "-0x1p+0")
    pf("%#a", [CFormatValue.fmt_float(value: 1.5)], "0x1.8000000000000p+0")

    // ---- cstdio: scanf whitespace rules and %b ----
    // %c does not skip whitespace; %s and %d do
    when cstdio.sscanf(" a", "%c") is {
        Result.ok(value: v) => { testing.equal(v.texts[0], " ") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cstdio.sscanf("1011 0x1f", "%b %i") is {
        Result.ok(value: v) => {
            testing.equal(v.ints[0], 11)
            testing.equal(v.ints[1], 31)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // %n records characters consumed without skipping whitespace
    when cstdio.sscanf("abc def", "abc%n %s") is {
        Result.ok(value: v) => {
            testing.equal(v.ints[0], 3)
            testing.equal(v.texts[0], "def")
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // "0x" without hex digits scans as the single digit 0
    when cstdio.sscanf("0xg", "%i") is {
        Result.ok(value: v) => {
            testing.equal(v.ints[0], 0)
            testing.equal(v.consumed, 1)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // ---- cstdio: freopen ----
    let tmp = _runtime_fs_temp_directory() + "/own_c23_freopen_test.txt"
    when filesystem.remove_file(tmp) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { }
    }
    when cstdio.freopen(tmp, "w+", 0) is {
        Result.ok(value: h) => {
            testing.is_true(h > 0)
            when cstdio.fprintf(h, "line %d\n", [CFormatValue.fmt_int(value: 1)]) is {
                Result.ok(value: n) => { testing.equal(n, 7) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when cstdio.freopen(tmp, "a", h) is {
                Result.ok(value: h2) => {
                    when cstdio.fprintf(h2, "two %d\n", [CFormatValue.fmt_int(value: 2)]) is {
                        Result.ok(value: n) => { testing.equal(n, 6) }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                    let _ = io.flush(h2)
                    when filesystem.read_text(tmp) is {
                        Result.ok(value: content) => { testing.equal(content, "line 1\ntwo 2\n") }
                        Result.error(problem: e) => { testing.fail(e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // invalid mode is rejected
    when cstdio.freopen(tmp, "q", 0) is {
        Result.ok(value: _) => { testing.fail("invalid mode") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    when cstdio.freopen("", "r", 0) is {
        Result.ok(value: _) => { testing.fail("empty path with invalid handle") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    when filesystem.remove_file(tmp) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { }
    }

    // ---- cwchar: UTF-16/UTF-8 conversions ----
    // U+1F600 -> high surrogate 0xD83D then low surrogate 0xDE00
    when cwchar.mbrtoc16("\U0001F600") is {
        Result.ok(value: pair) => {
            let (unit, used) = pair
            testing.equal(unit, 0xD83D)
            testing.equal(used, 1)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cwchar.c16rtomb_pair(0xD83D, 0xDE00) is {
        Result.ok(value: s) => { testing.equal(s, "\U0001F600") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cwchar.c16rtomb(0xD83D) is {
        Result.ok(value: _) => { testing.fail("high surrogate alone") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_data)) }
    }
    when cwchar.c16rtomb(0xDE00) is {
        Result.ok(value: _) => { testing.fail("low surrogate alone") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_data)) }
    }
    when cwchar.mbrtoc8(bytes.from_string("é")) is {
        Result.ok(value: p) => {
            let (b, next) = p
            testing.equal(b, 0xC3)
            testing.equal(next, 2)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cwchar.c8rtomb(127) is {
        Result.ok(value: data) => { testing.equal(bytes.to_string(data).value, "\x7F") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cwchar.c8rtomb(200) is {
        Result.ok(value: _) => { testing.fail("lone lead byte") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    when cwchar.c8rtomb_scalar(0xE9) is {
        Result.ok(value: data) => {
            when bytes.to_string(data) is {
                Result.ok(value: s) => { testing.equal(s, "é") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Annex K wide string copy checks
    let wbuf = bytes_new_zero(32)
    when cwchar.wcsncpy_s(wbuf, 8, "hello", 5) is {
        Result.ok(value: n) => { testing.equal(n, 5) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cwchar.wcsncpy_s(wbuf, 8, "hello", 3) is {
        Result.ok(value: _) => { testing.fail("truncation must fail") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    when cwchar.wcsncat_s(wbuf, 8, "!", 1) is {
        Result.ok(value: n) => { testing.equal(n, 6) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when cwchar.wcsncat_s(wbuf, 8, "!", 8) is {
        Result.ok(value: _) => { testing.fail("count >= dst_size") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.out_of_range)) }
    }
    testing.equal(cwchar.wide_from_bytes(wbuf), "hello!")

    // ---- cthreads: thrd_exit and TSS destructors ----
    // thrd_exit sets the thread result to the exit value
    let made = cthreads.thrd_create(function () -> integer {
        cthreads.thrd_exit(77)
        return 0
    })
    when made is {
        Result.ok(value: th) => {
            let mutable out: [integer] = []
            when cthreads.thrd_join(th, out) is {
                Result.ok(value: _) => { testing.equal(out[0], 77) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // TSS destructor runs on thread exit with the stored value; the value is
    // cleared before the destructor runs (a destructor storing a new value
    // triggers another iteration, bounded by TSS_DTOR_ITERATIONS).
    let key_res = cthreads.tss_create(function (value: integer) -> unit {
        log_dtor(value)
    })
    when key_res is {
        Result.ok(value: key) => {
            let worker = cthreads.thrd_create(function () -> integer {
                let _ = cthreads.tss_set(key, 5)
                return 1
            })
            when worker is {
                Result.ok(value: th) => {
                    let mutable out: [integer] = []
                    let _ = cthreads.thrd_join(th, out)
                }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            log_flush()
            testing.is_true(log_contains(5))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // thrd_sleep validates nanoseconds
    testing.equal(cthreads.thrd_sleep(0.0, 1000000), 0)
    testing.equal(cthreads.thrd_sleep(0.0, -1), -1)
    testing.equal(cthreads.thrd_sleep(0.0, 1000000000), -1)
    // cnd_init/cnd_destroy round trip through the runtime
    let c = cthreads.cnd_init()
    when cthreads.cnd_destroy(c) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // ---- ctime: C23 time bases and extended strftime ----
    testing.equal(ctime.TIME_UTC, 1)
    testing.is_true(ctime.TIME_MONOTONIC != ctime.TIME_UTC)
    testing.is_true(ctime.TIME_ACTIVE != ctime.TIME_MONOTONIC)
    testing.is_true(ctime.TIME_THREAD_ACTIVE != ctime.TIME_ACTIVE)
    when ctime.timespec_get(ctime.TIME_MONOTONIC) is {
        Result.ok(value: p) => {
            let (s, ns) = p
            testing.is_true(s >= 0)
            testing.is_true(ns >= 0 and ns < 1000000000)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ctime.timespec_get(ctime.TIME_ACTIVE) is {
        Result.ok(value: p) => {
            let (s, ns) = p
            testing.is_true(s >= 0 and ns >= 0 and ns < 1000000000)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ctime.timespec_get(ctime.TIME_THREAD_ACTIVE) is {
        Result.ok(value: p) => {
            let (s, ns) = p
            testing.is_true(s >= 0 and ns >= 0 and ns < 1000000000)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ctime.timespec_get(99) is {
        Result.ok(value: _) => { testing.fail("invalid base") }
        Result.error(problem: e) => { testing.is_true(errors.is_kind(Result.error(problem: e), ErrorKind.invalid_input)) }
    }
    when ctime.timespec_getres(ctime.TIME_MONOTONIC) is {
        Result.ok(value: p) => {
            let (s, ns) = p
            testing.is_true(ns > 0)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when time.from_unix_seconds(0, 0, 0) is {
        Result.ok(value: epoch) => {
            when ctime.strftime("%C %u %w %U %W %s", epoch) is {
                Result.ok(value: text) => { testing.equal(text, "19 4 4 00 00 0") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when ctime.strftime("%r", epoch) is {
                Result.ok(value: text) => { testing.equal(text, "12:00:00 AM") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
            when ctime.strftime("%l %k %P", epoch) is {
                Result.ok(value: text) => { testing.equal(text, "12  0 am") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("own c23 ext ok")
}

constant LOG_ENTRIES: [integer] = []

function log_dtor(value: integer) {
    LOG_ENTRIES.push(value)
}

function log_flush() {
}

function log_contains(value: integer) -> boolean {
    let mutable i = 0
    while i < LOG_ENTRIES.length() {
        if LOG_ENTRIES[i] == value then {
            return true
        }
        i += 1
    }
    return false
}

function bytes_new_zero(n: integer) -> Bytes {
    let b = bytes.new()
    bytes.append_byte_times(b, 0, n)
    return b
}
