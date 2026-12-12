// strconv acceptance tests.
//
// Every expected line below is Go's output for the same call:
//   strconv.FormatInt(255, 16)                 -> "ff"
//   strconv.FormatUint(^uint64(0), 10)         -> "18446744073709551615"
//   strconv.ParseInt("-9223372036854775808")   -> -9223372036854775808
//   strconv.FormatFloat(3.14159265, 'g', -1, 64) -> "3.14159265"
//   strconv.Quote("a\tb")                      -> "\"a\\tb\""
// Result classes stand in for Go's (T, error) returns: `err` is the
// NumError; null means success.

import std.strconv

function main() -> integer {
    // ---- ParseBool / FormatBool -------------------------------------------
    let bt = strconv.parse_bool("true")
    println(bt.value)
    println(bt.err == null)
    let bf = strconv.parse_bool("False")
    println(bf.value)
    let b1 = strconv.parse_bool("1")
    println(b1.value)
    let bbad = strconv.parse_bool("yes")
    println(bbad.err != null)
    println(bbad.err.message)
    println(strconv.format_bool(true))
    println(strconv.format_bool(false))

    // ---- Atoi / ParseInt / ParseUint --------------------------------------
    println(strconv.atoi("42").value)
    println(strconv.atoi("-7").value)
    println(strconv.atoi("+13").value)
    println(strconv.atoi("").err != null)
    println(strconv.atoi(" 1").err != null)
    println(strconv.atoi("9223372036854775807").value)
    println(strconv.atoi("-9223372036854775808").value)
    println(strconv.atoi("9223372036854775808").value)
    println(strconv.atoi("9223372036854775808").err.message)

    let pu = strconv.parse_uint("18446744073709551615", 10, 64)
    println(strconv.format_uint(pu.value, 10))
    println(pu.err == null)
    let pov = strconv.parse_uint("18446744073709551616", 10, 64)
    println(strconv.format_uint(pov.value, 10))
    println(pov.err.message)

    println(strconv.parse_int("0x1f", 0, 64).value)
    println(strconv.parse_uint("0b101", 0, 8).value)
    println(strconv.parse_uint("0o17", 0, 8).value)
    println(strconv.parse_uint("017", 0, 8).value)
    println(strconv.parse_int("1_000", 0, 64).value)
    println(strconv.parse_int("_1000", 0, 64).err != null)
    println(strconv.parse_int("10", 1, 64).err.message)
    println(strconv.parse_int("10", 10, 65).err.message)
    println(strconv.parse_uint("-1", 10, 64).err != null)

    // ---- FormatInt / FormatUint / Itoa ------------------------------------
    println(strconv.format_int(255, 16))
    println(strconv.format_int(-255, 10))
    println(strconv.format_int(-255, 16))
    println(strconv.format_int(255, 2))
    println(strconv.format_uint(0 - 1, 10))
    println(strconv.format_uint(35, 36))
    println(strconv.itoa(-12345))
    println(strconv.itoa(0))
    // Deviation: Go's FormatInt panics on base < 2; X has no panic, so
    // format_int returns "".  The test uses a legal base here.
    println(strconv.format_int(1, 2))
    println(strconv.format_int(-9223372036854775807 - 1, 10))

    // ---- ParseFloat -------------------------------------------------------
    let pf = strconv.parse_float("1.5e300", 64)
    println(pf.err == null)
    println(strconv.format_float(pf.value, 103, -1, 64))
    println(strconv.format_float(strconv.parse_float("0.1", 64).value, 103, -1, 64))
    println(strconv.format_float(strconv.parse_float("-2.5e-3", 64).value, 103, -1, 64))
    println(strconv.format_float(strconv.parse_float("5e-324", 64).value, 98, -1, 64))
    println(strconv.format_float(strconv.parse_float("5e-324", 64).value, 103, -1, 64))
    println(strconv.format_float(strconv.parse_float("1.7976931348623157e308", 64).value, 103, -1, 64))
    println(strconv.format_float(strconv.parse_float("0x1.8p3", 64).value, 103, -1, 64))
    println(strconv.format_float(strconv.parse_float("0x1p-1074", 64).value, 98, -1, 64))
    println(strconv.parse_float("1e400", 64).err != null)
    println(strconv.format_float(strconv.parse_float("1e400", 64).value, 103, -1, 64))
    println(strconv.parse_float("1.2.3", 64).err.message)
    println(strconv.parse_float("", 64).err != null)
    println(strconv.format_float(strconv.parse_float("NaN", 64).value, 103, -1, 64))
    println(strconv.format_float(strconv.parse_float("-inf", 64).value, 103, -1, 64))
    println(strconv.format_float(strconv.parse_float("-0.0", 64).value, 102, 1, 64))
    println(strconv.format_float(strconv.parse_float("1.1", 32).value, 103, -1, 32))

    // ---- FormatFloat: 'g', 'e', 'f', 'b', 'x', 'X' ------------------------
    println(strconv.format_float(3.14159265, 103, -1, 64))
    println(strconv.format_float(1.0 / 3.0, 101, -1, 64))
    println(strconv.format_float(1.5, 102, 2, 64))
    println(strconv.format_float(1234.5678, 103, 2, 64))
    println(strconv.format_float(0.00001234, 103, -1, 64))
    println(strconv.format_float(123456789.0, 103, -1, 64))
    println(strconv.format_float(1.0e21, 103, -1, 64))
    println(strconv.format_float(1.0e100, 103, -1, 64))
    println(strconv.format_float(100.0, 102, -1, 64))
    println(strconv.format_float(0.0, 102, 3, 64))
    println(strconv.format_float(-1.5, 103, 3, 64))
    println(strconv.format_float(1.0, 101, 10, 64))
    println(strconv.format_float(1.0, 120, -1, 64))
    println(strconv.format_float(1.0, 88, -1, 64))
    println(strconv.format_float(1.0, 98, -1, 64))
    println(strconv.format_float(255.5, 98, -1, 64))
    println(strconv.format_float(-3.5, 120, 3, 64))
    println(strconv.format_float(1.1754943508222875e-38, 103, -1, 32))
    println(strconv.format_float(1.401298464324817e-45, 103, -1, 32))
    println(strconv.format_float(3.4028234663852886e38, 103, -1, 32))
    println(strconv.format_float(1.0e39, 103, -1, 32))
    println(strconv.format_float(0.1, 102, -1, 32))

    // ---- Quote ------------------------------------------------------------
    println(strconv.quote("a\tb"))
    println(strconv.quote("hi"))
    println(strconv.quote("\\"))
    println(strconv.quote("é"))
    println(strconv.quote_to_ascii("é"))
    println(strconv.quote("😀"))
    println(strconv.quote_to_ascii("😀"))
    println(strconv.quote("a\nb\"c"))
    println(strconv.quote_rune(65))
    println(strconv.quote_rune(10))
    println(strconv.quote_rune(39))
    println(strconv.quote_rune(-1))
    println(strconv.quote_rune_to_ascii(233))

    // ---- Unquote / UnquoteChar / QuotedPrefix -----------------------------
    let u1 = strconv.unquote("\"hi\"")
    println(u1.value)
    println(u1.err == null)
    println(strconv.unquote("\"a\\tb\"").value)
    println(strconv.unquote("\"\\u00e9\"").value)
    println(strconv.quote(strconv.unquote("`raw\\n`").value))
    println(strconv.unquote("hello").err != null)
    println(strconv.unquote("'a'").value)
    println(strconv.unquote("'\\x41'").value)
    println(strconv.unquote("\"\\101\"").value)
    println(strconv.quote(strconv.unquote("\"\\xff\"").value))
    println(strconv.unquote("\"a\\\"b\"").value)
    println(strconv.unquote("\"\\U0001F600\"").value)
    println(strconv.unquote("\"\\u12\"").err != null)
    println(strconv.unquote("'ab'").err != null)
    println(strconv.quoted_prefix("\"ab\"cd").value)
    println(strconv.quoted_prefix("`x`y").value)
    let uc = strconv.unquote_char("\\nxyz", 34)
    println(uc.value)
    println(uc.tail)
    println(strconv.unquote_char("é", 34).value)
    println(strconv.unquote_char("é", 34).multibyte)
    println(strconv.unquote_char("\\q", 34).err != null)
    let oc = strconv.unquote_char("\\101z", 34)
    println(oc.value)
    println(oc.tail)

    // ---- CanBackquote / IsPrint / IsGraphic --------------------------------
    println(strconv.can_backquote("hello"))
    println(strconv.can_backquote("a\tb"))
    println(strconv.can_backquote("a`b"))
    println(strconv.can_backquote("a\nb"))
    println(strconv.is_print(65))
    println(strconv.is_print(10))
    println(strconv.is_print(233))
    println(strconv.is_graphic(233))
    println(strconv.is_print(0x00AD))
    println(strconv.is_graphic(0x00A0))

    0
}
