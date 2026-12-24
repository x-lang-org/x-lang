// X standard library: C-style formatted output and input (module cstdio)
//
// A real printf/scanf engine implemented in pure X.  Conversions follow the
// C23 <stdio.h> grammar (%[flags][width][.precision][length]conversion) but
// arguments are passed in a typed list because X has no C varargs.
//
// Supported printf conversions: d i u o x X b B c s p f F e E g G a A n %% with
// flags - + space # 0, width, precision and length modifiers h hh l ll j z t L.
// Supported scanf conversions: d i u o x X c s f e g plus suppressed (*).

module cstdio

import bigint
import errors
import filesystem
import format
import io
import limits
import math
import parse
import strings

alias CFormatArg = CFormatValue
alias PrintfArgs = [CFormatValue]

choice CFormatValue {
    fmt_int(value: integer),
    fmt_float(value: float),
    fmt_text(value: string),
    fmt_char(value: character),
    fmt_bool(value: boolean),
}

record CFormatted {
    text: string,
    written: integer,
}

record CScanValues {
    ints: [integer],
    floats: [float],
    texts: [string],
    chars: [character],
    consumed: integer,
}

// ---- unsigned 64-bit rendering -------------------------------------------

// Renders an X integer's 64-bit two's-complement bit pattern as an unsigned
// value in the given base (2..36).  Negative integers map to value + 2^64.
function cstdio_uint_text(value: integer, base: integer, uppercase: boolean) -> string {
    if value >= 0 then {
        when bigint.to_string_base(bigint.from_integer(value), base, uppercase) is {
            Result.ok(value: text) => { return text }
            Result.error(problem: e) => { return format.integer(value, base) }
        }
    }
    let magnitude = -(value + 1)
    let mut_big = bigint.from_integer(magnitude)
    let with_one = bigint.add(mut_big, bigint.from_integer(1))
    let two32 = bigint.from_integer(4294967296)
    let two64 = bigint.mul(two32, two32)
    let unsigned_value = bigint.sub(two64, with_one)
    when bigint.to_string_base(unsigned_value, base, uppercase) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: e) => { return "0" }
    }
}

// ---- printf parsing helpers -----------------------------------------------

function cstdio_parse_flags(spec: string, start: integer) -> (string, integer) {
    let mutable flags = ""
    let mutable i = start
    let n = spec.length()
    while i < n {
        let ch = spec[i]
        if ch == '-' or ch == '+' or ch == ' ' or ch == '#' or ch == '0' then {
            flags = flags + string(ch)
            i += 1
        } else {
            break
        }
    }
    return (flags, i)
}

// Returns (value, next_position).  -1 signals `*` (taken from the arg list);
// -2 means absent.
function cstdio_parse_size(spec: string, start: integer) -> (integer, integer) {
    let n = spec.length()
    let mutable i = start
    if i >= n then {
        return (-2, i)
    }
    let ch = spec[i]
    if ch == '*' then {
        return (-1, i + 1)
    }
    let code = ch as integer
    if code < 48 or code > 57 then {
        return (-2, i)
    }
    let mutable value = 0
    while i < n {
        let c = spec[i] as integer
        if c < 48 or c > 57 then {
            break
        }
        value = value * 10 + (c - 48)
        i += 1
    }
    return (value, i)
}

// Length modifier code: 0 none, 1 hh, 2 h, 3 ll, 4 l, 5 j, 6 z, 7 t, 8 L.
function cstdio_parse_length(spec: string, start: integer) -> (integer, integer) {
    let n = spec.length()
    let mutable i = start
    if i >= n then {
        return (0, i)
    }
    let ch = spec[i]
    if ch == 'h' then {
        if i + 1 < n and spec[i + 1] == 'h' then {
            return (1, i + 2)
        }
        return (2, i + 1)
    }
    if ch == 'l' then {
        if i + 1 < n and spec[i + 1] == 'l' then {
            return (3, i + 2)
        }
        return (4, i + 1)
    }
    if ch == 'j' then { return (5, i + 1) }
    if ch == 'z' then { return (6, i + 1) }
    if ch == 't' then { return (7, i + 1) }
    if ch == 'L' then { return (8, i + 1) }
    return (0, i)
}

function cstdio_has_flag(flags: string, flag: character) -> boolean {
    let n = flags.length()
    let mutable i = 0
    while i < n {
        if flags[i] == flag then {
            return true
        }
        i += 1
    }
    return false
}

function cstdio_int_body(value: integer, conversion: character, flags: string, precision: integer, has_precision: boolean) -> string {
    let mutable sign = ""
    let mutable magnitude = ""
    let is_signed = conversion == 'd' or conversion == 'i'
    if is_signed then {
        if value < 0 then {
            sign = "-"
            when bigint.to_string_base(bigint.negate(bigint.from_integer(value)), 10, false) is {
                Result.ok(value: text) => { magnitude = text }
                Result.error(problem: e) => { magnitude = "0" }
            }
        } else {
            magnitude = format.integer(value, 10)
            if cstdio_has_flag(flags, '+') then {
                sign = "+"
            } else if cstdio_has_flag(flags, ' ') then {
                sign = " "
            }
        }
    } else if conversion == 'u' then {
        magnitude = cstdio_uint_text(value, 10, false)
    } else if conversion == 'o' then {
        magnitude = cstdio_uint_text(value, 8, false)
    } else if conversion == 'x' then {
        magnitude = cstdio_uint_text(value, 16, false)
    } else if conversion == 'b' then {
        magnitude = cstdio_uint_text(value, 2, false)
    } else if conversion == 'B' then {
        magnitude = cstdio_uint_text(value, 2, true)
    } else {
        magnitude = cstdio_uint_text(value, 16, true)
    }
    let mutable prefix = sign
    if not is_signed and cstdio_has_flag(flags, '#') and value != 0 then {
        if conversion == 'x' then {
            prefix = "0x"
        } else if conversion == 'X' then {
            prefix = "0X"
        } else if conversion == 'b' then {
            prefix = "0b"
        } else if conversion == 'B' then {
            prefix = "0B"
        }
    }
    let mutable body = magnitude
    if has_precision and precision == 0 and body == "0" then {
        body = ""
    }
    if has_precision and precision > body.length() then {
        body = strings.repeat("0", precision - body.length()) + body
    }
    // For the octal alternate form the leading zero is part of the digits and
    // is not suppressed by an explicit precision (C23 7.23.6.1).
    if conversion == 'o' and cstdio_has_flag(flags, '#') then {
        if body.length() == 0 then {
            body = "0"
        } else if body[0] != '0' then {
            prefix = "0"
        }
    }
    return prefix + body
}

function cstdio_pad(text: string, flags: string, width: integer, zero_ok: boolean) -> string {
    let length = text.length()
    if width <= length then {
        return text
    }
    let missing = width - length
    if cstdio_has_flag(flags, '-') then {
        return text + strings.repeat(" ", missing)
    }
    if zero_ok and cstdio_has_flag(flags, '0') then {
        let mutable lead = ""
        let mutable rest = text
        if length > 0 and (text[0] == '-' or text[0] == '+' or text[0] == ' ') then {
            lead = string(text[0])
            rest = text[from 1 until length]
        }
        if rest.length() >= 2 and rest[0] == '0' and (rest[1] == 'x' or rest[1] == 'X' or rest[1] == 'b' or rest[1] == 'B') then {
            lead = lead + rest[from 0 until 2]
            rest = rest[from 2 until rest.length()]
        }
        return lead + strings.repeat("0", missing) + rest
    }
    return strings.repeat(" ", missing) + text
}

function cstdio_strip_fraction_zeros(text: string) -> string {
    let mutable dotted = false
    let mutable scan = 0
    while scan < text.length() {
        if text[scan] == '.' then {
            dotted = true
        }
        scan += 1
    }
    if not dotted then {
        return text
    }
    let mutable end = text.length()
    while end > 0 and text[end - 1] == '0' {
        end -= 1
    }
    if end > 0 and text[end - 1] == '.' then {
        end -= 1
    }
    if end == 0 then {
        return text
    }
    return text[from 0 until end]
}

function cstdio_trim_hex_tail(tail: string) -> string {
    let mutable end = tail.length()
    while end > 1 and tail[end - 1] == '0' {
        end -= 1
    }
    if end > 1 and tail[end - 1] == '.' then {
        end -= 1
    }
    if end <= 1 then {
        return ""
    }
    return tail[from 0 until end]
}

function cstdio_hex_float(value: float, alternate: boolean) -> string {
    // C99 %a: [-](0x|<lead>).<hex fraction>p[+-]exp
    let bits = math.to_bits(value)
    let negative = bits < 0
    let magnitude = bits & limits.INTEGER_MAX
    let exponent = (magnitude >> 52) & 2047
    let fraction = magnitude & 4503599627370495
    let mutable prefix = ""
    if negative then {
        prefix = "-"
    }
    if math.is_nan(value) then {
        return "nan"
    }
    if math.is_infinite(value) then {
        return prefix + "inf"
    }
    if exponent == 0 and fraction == 0 then {
        if alternate then {
            return prefix + "0x0.0000000000000p+0"
        }
        return prefix + "0x0p+0"
    }
    let mutable lead = "1"
    let mutable e = exponent - 1023
    if exponent == 0 then {
        lead = "0"
        e = -1022
    }
    let hex_digits = "0123456789abcdef"
    let mutable tail_body = ""
    let mutable remaining = fraction
    let mutable count = 0
    while count < 13 {
        let digit = (remaining >> 48) & 15
        tail_body = tail_body + string(hex_digits[digit])
        remaining = (remaining << 4) & 4503599627370495
        count += 1
    }
    let mutable tail = ""
    if alternate then {
        tail = "." + tail_body
    } else {
        let trimmed = cstdio_trim_hex_tail("." + tail_body)
        tail = trimmed
    }
    let mutable exp_text = string(e)
    if e >= 0 then {
        exp_text = "+" + exp_text
    }
    return prefix + "0x" + lead + tail + "p" + exp_text
}

function cstdio_float_special(value: float, conversion: character, flags: string) -> string {
    let mutable mut_body = ""
    if math.is_nan(value) then {
        if cstdio_has_flag(flags, '+') then {
            mut_body = "+nan"
        } else if cstdio_has_flag(flags, ' ') then {
            mut_body = " nan"
        } else {
            mut_body = "nan"
        }
    } else if cstdio_has_flag(flags, '+') then {
        mut_body = "+inf"
    } else if cstdio_has_flag(flags, ' ') then {
        mut_body = " inf"
    } else {
        mut_body = "inf"
    }
    if conversion == 'F' or conversion == 'E' or conversion == 'G' or conversion == 'A' then {
        return strings.to_ascii_upper(mut_body)
    }
    return mut_body
}

// Sign prefix for a finite value: '-' when the sign bit is set, else '+' or
// ' ' when the corresponding flags are present.
function cstdio_sign_prefix(flags: string, negative: boolean) -> string {
    if negative then {
        return "-"
    }
    if cstdio_has_flag(flags, '+') then {
        return "+"
    }
    if cstdio_has_flag(flags, ' ') then {
        return " "
    }
    return ""
}

function cstdio_decimal_exponent(text: string) -> integer {
    let epos = strings.find(text, "e")
    when epos is {
        Option.some(value: at) => {
            let tail = text[from at + 1 until text.length()]
            when parse.integer(tail, 10) is {
                Result.ok(value: parsed) => { return parsed }
                Result.error(problem: err) => { return 0 }
            }
        }
        Option.none => { return 0 }
    }
    return 0
}

// Renders the unsigned numeric body of %f/%F/%e/%E/%g/%G/%a/%A for a finite
// non-negative magnitude, applying precision and '#' rules.
function cstdio_float_abs_body(magnitude: float, conversion: character, alternate: boolean, p: integer, gprec: integer) -> string {
    if conversion == 'f' or conversion == 'F' then {
        let mutable text = format.fixed(magnitude, p)
        if alternate and p == 0 then {
            text = text + "."
        }
        return text
    }
    if conversion == 'e' or conversion == 'E' then {
        let mutable text = format.scientific(magnitude, p)
        if alternate and p == 0 then {
            let found = strings.find(text, "e")
            when found is {
                Option.some(value: at) => {
                    text = text[from 0 until at] + "." + text[from at until text.length()]
                }
                Option.none => { }
            }
        }
        return text
    }
    if conversion == 'g' or conversion == 'G' then {
        if magnitude == 0.0 then {
            if alternate then {
                let mutable zeros = strings.repeat("0", gprec - 1)
                return "0." + zeros
            }
            return "0"
        }
        // Determine the exponent after rounding to gprec significant digits so
        // that a carry across a power of ten (e.g. 9.999999 -> 10) selects the
        // fixed rather than scientific style, matching C printf %g.
        let probe = format.scientific(magnitude, gprec - 1)
        let e = cstdio_decimal_exponent(probe)
        if e < -4 or e >= gprec then {
            let mutable text = probe
            let at_opt = strings.find(text, "e")
            when at_opt is {
                Option.some(value: at) => {
                    let head = text[from 0 until at]
                    let tail = text[from at until text.length()]
                    if alternate then {
                        if not strings.contains(head, ".") then {
                            text = head + "." + tail
                        }
                    } else {
                        text = cstdio_strip_fraction_zeros(head) + tail
                    }
                }
                Option.none => { }
            }
            return text
        }
        let mutable fd = gprec - 1 - e
        if fd < 0 then {
            fd = 0
        }
        let mutable text = format.fixed(magnitude, fd)
        if alternate then {
            if not strings.contains(text, ".") then {
                text = text + "."
            }
        } else {
            text = cstdio_strip_fraction_zeros(text)
        }
        return text
    }
    if conversion == 'a' or conversion == 'A' then {
        return cstdio_hex_float(magnitude, alternate)
    }
    return format.fixed(magnitude, p)
}

// Renders %f/%e/%g/%a body for a finite value, including sign prefix.
function cstdio_float_finite(value: float, conversion: character, flags: string, precision: integer, has_precision: boolean) -> string {
    let mutable mut_p = 6
    if has_precision then {
        mut_p = precision
    }
    let mutable mut_gprec = mut_p
    if mut_gprec == 0 then {
        mut_gprec = 1
    }
    let alternate = cstdio_has_flag(flags, '#')
    let negative = math.signbit(value)
    let magnitude = abs(value)
    let prefix = cstdio_sign_prefix(flags, negative)
    let unsigned_body = cstdio_float_abs_body(magnitude, conversion, alternate, mut_p, mut_gprec)
    return prefix + unsigned_body
}

function cstdio_float_body(value: float, conversion: character, flags: string, precision: integer, has_precision: boolean) -> string {
    if math.is_nan(value) or math.is_infinite(value) then {
        let mutable special = cstdio_float_special(value, conversion, flags)
        if math.signbit(value) and not strings.starts_with(special, "-") then {
            special = "-" + special
        }
        return special
    }
    let mutable body = cstdio_float_finite(value, conversion, flags, precision, has_precision)
    if conversion == 'F' or conversion == 'E' or conversion == 'G' or conversion == 'A' then {
        body = strings.to_ascii_upper(body)
    }
    return body
}

function cstdio_value_text(arg: CFormatValue) -> string {
    when arg is {
        CFormatValue.fmt_int(value: v) => { return string(v) }
        CFormatValue.fmt_float(value: v) => { return string(v) }
        CFormatValue.fmt_text(value: v) => { return v }
        CFormatValue.fmt_char(value: v) => { return string(v) }
        CFormatValue.fmt_bool(value: v) => {
            if v then { return "true" }
            return "false"
        }
    }
}

function cstdio_value_int(arg: CFormatValue) -> integer {
    when arg is {
        CFormatValue.fmt_int(value: v) => { return v }
        CFormatValue.fmt_float(value: v) => { return math.floor(v) as integer }
        CFormatValue.fmt_text(value: v) => { return cstdio_parse_int_or_zero(v) }
        CFormatValue.fmt_char(value: v) => { return v as integer }
        CFormatValue.fmt_bool(value: v) => {
            if v then { return 1 }
            return 0
        }
    }
}

function cstdio_parse_int_or_zero(text: string) -> integer {
    when parse.integer(text, 10) is {
        Result.ok(value: v) => { return v }
        Result.error(problem: e) => { return 0 }
    }
}

function cstdio_value_float(arg: CFormatValue) -> float {
    when arg is {
        CFormatValue.fmt_int(value: v) => { return v as float }
        CFormatValue.fmt_float(value: v) => { return v }
        CFormatValue.fmt_text(value: v) => {
            when parse.float(v) is {
                Result.ok(value: f) => { return f }
                Result.error(problem: e) => { return 0.0 }
            }
        }
        CFormatValue.fmt_char(value: v) => { return (v as integer) as float }
        CFormatValue.fmt_bool(value: v) => {
            if v then { return 1.0 }
            return 0.0
        }
    }
}

function cstdio_printf_format(spec: string, args: [CFormatValue]) -> Result<CFormatted, Error> {
    let mutable out = new_string_builder()
    let mutable arg_index = 0
    let mutable i = 0
    let n = spec.length()
    let mutable produced = 0
    while i < n {
        let ch = spec[i]
        if ch != '%' then {
            out.append_char(ch)
            produced += 1
            i += 1
            continue
        }
        i += 1
        if i >= n then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.printf: trailing %"))
        }
        if spec[i] == '%' then {
            out.append_char('%')
            produced += 1
            i += 1
            continue
        }
        let (flags_raw, flag_next) = cstdio_parse_flags(spec, i)
        let mutable flags = flags_raw
        let mutable pos = flag_next
        let (width_raw, width_next) = cstdio_parse_size(spec, pos)
        let mutable width = width_raw
        pos = width_next
        if width == -1 then {
            if arg_index >= args.length() then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.printf: missing width argument"))
            }
            width = cstdio_value_int(args[arg_index])
            arg_index += 1
        }
        if width != -2 and width < 0 then {
            width = -width
            if not cstdio_has_flag(flags, '-') then {
                flags = flags + "-"
            }
        }
        if width == -2 then {
            width = 0
        }
        let mutable has_precision = false
        let mutable precision = 0
        if pos < n and spec[pos] == '.' then {
            has_precision = true
            pos += 1
            let (precision_raw, precision_next) = cstdio_parse_size(spec, pos)
            pos = precision_next
            if precision_raw == -1 then {
                if arg_index >= args.length() then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.printf: missing precision argument"))
                }
                precision = cstdio_value_int(args[arg_index])
                arg_index += 1
                if precision < 0 then {
                    has_precision = false
                    precision = 0
                }
            } else if precision_raw >= 0 then {
                precision = precision_raw
            }
        }
        let (length_code, length_next) = cstdio_parse_length(spec, pos)
        pos = length_next
        if pos >= n then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.printf: incomplete format specifier"))
        }
        let conversion = spec[pos]
        pos += 1
        i = pos
        let mutable rendered = ""
        if conversion == 'd' or conversion == 'i' or conversion == 'u' or conversion == 'o' or conversion == 'x' or conversion == 'X' or conversion == 'b' or conversion == 'B' then {
            if arg_index >= args.length() then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.printf: missing integer argument"))
            }
            let int_value = cstdio_value_int(args[arg_index])
            arg_index += 1
            let body = cstdio_int_body(int_value, conversion, flags, precision, has_precision)
            rendered = cstdio_pad(body, flags, width, not has_precision)
        } else if conversion == 'c' then {
            if arg_index >= args.length() then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.printf: missing character argument"))
            }
            let arg = args[arg_index]
            arg_index += 1
            let mutable text = ""
            when arg is {
                CFormatValue.fmt_text(value: v) => {
                    if v.length() > 0 then { text = string(v[0]) }
                }
                CFormatValue.fmt_char(value: v) => { text = string(v) }
                CFormatValue.fmt_int(value: v) => { text = string(((v & 255)) as character) }
                CFormatValue.fmt_float(value: v) => { text = string((v as integer) as character) }
                CFormatValue.fmt_bool(value: v) => {
                    if v then { text = "1" } else { text = "0" }
                }
            }
            rendered = cstdio_pad(text, flags, width, false)
        } else if conversion == 's' then {
            if arg_index >= args.length() then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.printf: missing string argument"))
            }
            let mutable text = cstdio_value_text(args[arg_index])
            arg_index += 1
            if has_precision and precision < text.length() then {
                text = text[from 0 until precision]
            }
            rendered = cstdio_pad(text, flags, width, false)
        } else if conversion == 'f' or conversion == 'F' or conversion == 'e' or conversion == 'E' or conversion == 'g' or conversion == 'G' or conversion == 'a' or conversion == 'A' then {
            if arg_index >= args.length() then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.printf: missing float argument"))
            }
            let fv = cstdio_value_float(args[arg_index])
            arg_index += 1
            let body = cstdio_float_body(fv, conversion, flags, precision, has_precision)
            let zero_allowed = not (math.is_nan(fv) or math.is_infinite(fv))
            rendered = cstdio_pad(body, flags, width, zero_allowed)
        } else if conversion == 'p' then {
            if arg_index < args.length() then {
                let pv = cstdio_value_int(args[arg_index])
                arg_index += 1
                if pv == 0 then {
                    rendered = "(nil)"
                } else {
                    rendered = "0x" + cstdio_uint_text(pv, 16, false)
                }
            } else {
                rendered = "(nil)"
            }
            rendered = cstdio_pad(rendered, flags, width, false)
        } else if conversion == 'n' then {
            rendered = ""
        } else {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.printf: unsupported conversion " + string(conversion)))
        }
        out.append(rendered)
        produced += rendered.length()
    }
    return Result.ok(value: CFormatted(text: out.to_string(), written: produced))
}

// ---- public printf-family wrappers ----------------------------------------

function cstdio_printf(format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    when cstdio_printf_format(format_text, args) is {
        Result.ok(value: formatted) => { return Result.ok(value: formatted.text) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function cstdio_sprintf(format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio_printf(format_text, args)
}

function cstdio_snprintf(buffer_size: integer, format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    let result = cstdio_printf(format_text, args)
    when result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => {
            let mutable limit = buffer_size
            if limit < 0 then {
                limit = 0
            }
            if text.length() <= limit then {
                return Result.ok(value: text)
            }
            return Result.ok(value: text[from 0 until limit])
        }
    }
}

function cstdio_fprintf(handle: integer, format_text: string, args: [CFormatValue]) -> Result<integer, Error> {
    let result = cstdio_printf(format_text, args)
    when result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => {
            when io.write_text(handle, text) is {
                Result.ok(value: _) => { return Result.ok(value: text.length()) }
                Result.error(problem: e) => { return Result.error(problem: e) }
            }
        }
    }
}

// v* variants accept the same typed argument list.
function cstdio_vprintf(format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio_printf(format_text, args)
}

function cstdio_vfprintf(handle: integer, format_text: string, args: [CFormatValue]) -> Result<integer, Error> {
    return cstdio_fprintf(handle, format_text, args)
}

function cstdio_vsprintf(format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio_printf(format_text, args)
}

function cstdio_vsnprintf(buffer_size: integer, format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio_snprintf(buffer_size, format_text, args)
}

function cstdio_perror(message: string) -> Result<unit, Error> {
    let text = message + "\n"
    when io.write_text(io.stderr(), text) is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function cstdio_puts(text: string) -> Result<unit, Error> {
    let line = text + "\n"
    when io.write_text(io.stdout(), line) is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function cstdio_putchar(ch: character) -> Result<character, Error> {
    when io.write_text(io.stdout(), string(ch)) is {
        Result.ok(value: _) => { return Result.ok(value: ch) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

constant CSTDIO_IOFBF = 0
constant CSTDIO_IOLBF = 1
constant CSTDIO_IONBF = 2
constant CSTDIO_BUFSIZ = 8192
constant CSTDIO_EOF = -1
constant CSTDIO_FOPEN_MAX = 20
constant CSTDIO_FILENAME_MAX = 260
constant CSTDIO_L_TMPNAM = 20
constant CSTDIO_TMP_MAX = 238328
constant CSTDIO_SEEK_SET = 0
constant CSTDIO_SEEK_CUR = 1
constant CSTDIO_SEEK_END = 2

function cstdio_setvbuf(handle: integer, mode: integer, size: integer) -> Result<integer, Error> {
    if mode != 0 and mode != 1 and mode != 2 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.setvbuf: invalid mode"))
    }
    if handle <= 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.setvbuf: invalid handle"))
    }
    return Result.ok(value: 0)
}

function cstdio_setbuf(handle: integer, size: integer) -> Result<unit, Error> {
    when cstdio_setvbuf(handle, 0, size) is {
        Result.ok(value: _) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

// ---- scanf engine ---------------------------------------------------------

function cstdio_is_space(ch: character) -> boolean {
    let code = ch as integer
    return code == 32 or (code >= 9 and code <= 13)
}

function cstdio_scan_skip_space(text: string, start: integer) -> integer {
    let mutable i = start
    let n = text.length()
    while i < n and cstdio_is_space(text[i]) {
        i += 1
    }
    return i
}

function cstdio_hex_value(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 97 and code <= 102 then { return code - 87 }
    if code >= 65 and code <= 70 then { return code - 55 }
    return -1
}

function cstdio_scan_integer_at(text: string, start: integer, base: integer, max_width: integer) -> (integer, integer, boolean) {
    let n = text.length()
    let mutable i = start
    let mutable negative = false
    if i < n and (text[i] == '+' or text[i] == '-') then {
        if text[i] == '-' then {
            negative = true
        }
        i += 1
    }
    let mutable radix = base
    if radix == 0 then {
        radix = 10
        if i + 1 < n and text[i] == '0' then {
            if text[i + 1] == 'x' or text[i + 1] == 'X' then {
                // Only consume the 0x prefix when at least one hex digit follows;
                // otherwise scanf matches the single leading "0".
                if i + 2 < n and cstdio_hex_value(text[i + 2]) >= 0 then {
                    radix = 16
                    i += 2
                } else {
                    radix = 8
                }
            } else if text[i + 1] == 'o' or text[i + 1] == 'O' then {
                if i + 2 < n and cstdio_hex_value(text[i + 2]) >= 0 and cstdio_hex_value(text[i + 2]) < 8 then {
                    radix = 8
                    i += 2
                } else {
                    radix = 8
                }
            } else if text[i + 1] == 'b' or text[i + 1] == 'B' then {
                if i + 2 < n and (text[i + 2] == '0' or text[i + 2] == '1') then {
                    radix = 2
                    i += 2
                } else {
                    radix = 2
                }
            } else {
                radix = 8
            }
        }
    } else if radix == 16 then {
        if i + 1 < n and text[i] == '0' and (text[i + 1] == 'x' or text[i + 1] == 'X') then {
            if i + 2 < n and cstdio_hex_value(text[i + 2]) >= 0 then {
                i += 2
            }
        }
    }
    let mutable acc = 0
    let mutable count = 0
    while i < n {
        if max_width > 0 and (i - start) >= max_width then {
            break
        }
        let code = text[i] as integer
        let mutable digit = -1
        if code >= 48 and code <= 57 then {
            digit = code - 48
        } else if code >= 97 and code <= 122 then {
            digit = code - 87
        } else if code >= 65 and code <= 90 then {
            digit = code - 55
        }
        if digit < 0 or digit >= radix then {
            break
        }
        acc = acc * radix + digit
        count += 1
        i += 1
    }
    if count == 0 then {
        return (0, start, false)
    }
    if negative then {
        acc = -acc
    }
    return (acc, i, true)
}

function cstdio_scan_float_at(text: string, start: integer, max_width: integer) -> (float, integer, boolean) {
    let n = text.length()
    let mutable limit = n
    if max_width > 0 and start + max_width < limit then {
        limit = start + max_width
    }
    let mutable end = start
    let mutable best = start
    let mutable best_value = 0.0
    let mutable found = false
    while end < limit {
        let ch = text[end]
        let code = ch as integer
        let is_digit = code >= 48 and code <= 57
        let is_sign = ch == '+' or ch == '-'
        let is_point = ch == '.'
        let is_exp = ch == 'e' or ch == 'E'
        if not (is_digit or is_sign or is_point or is_exp) then {
            break
        }
        end += 1
        let candidate = text[from start until end]
        when parse.float(candidate) is {
            Result.ok(value: v) => {
                best = end
                best_value = v
                found = true
            }
            Result.error(problem: e) => { }
        }
    }
    if not found then {
        return (0.0, start, false)
    }
    return (best_value, best, true)
}

function cstdio_scan_parse(spec: string, text: string) -> Result<CScanValues, Error> {
    let mutable ints: [integer] = []
    let mutable floats: [float] = []
    let mutable texts: [string] = []
    let mutable chars: [character] = []
    let mutable consumed = 0
    let mutable i = 0
    let n = spec.length()
    let mutable pos = 0
    let text_length = text.length()
    while i < n {
        let ch = spec[i]
        if cstdio_is_space(ch) then {
            pos = cstdio_scan_skip_space(text, pos)
            while i < n and cstdio_is_space(spec[i]) {
                i += 1
            }
            continue
        }
        if ch != '%' then {
            if pos >= text_length or text[pos] != ch then {
                return Result.ok(value: CScanValues(ints: ints, floats: floats, texts: texts, chars: chars, consumed: consumed))
            }
            pos += 1
            consumed = pos
            i += 1
            continue
        }
        i += 1
        if i >= n then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.sscanf: trailing %"))
        }
        if spec[i] == '%' then {
            pos = cstdio_scan_skip_space(text, pos)
            if pos >= text_length or text[pos] != '%' then {
                return Result.ok(value: CScanValues(ints: ints, floats: floats, texts: texts, chars: chars, consumed: consumed))
            }
            pos += 1
            consumed = pos
            i += 1
            continue
        }
        let mutable suppress = false
        if spec[i] == '*' then {
            suppress = true
            i += 1
        }
        let (max_width_raw, max_width_next) = cstdio_parse_size(spec, i)
        let mutable max_width = max_width_raw
        i = max_width_next
        if max_width == -2 then {
            max_width = 0
        }
        let (length_code, length_next) = cstdio_parse_length(spec, i)
        i = length_next
        if i >= n then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.sscanf: incomplete format specifier"))
        }
        let conversion = spec[i]
        i += 1
        if conversion == 'n' then {
            if not suppress then {
                ints.push(consumed)
            }
            continue
        }
        if conversion == 'c' then {
            let mutable take = max_width
            if take == 0 then {
                take = 1
            }
            if pos + take > text_length then {
                return Result.ok(value: CScanValues(ints: ints, floats: floats, texts: texts, chars: chars, consumed: consumed))
            }
            if not suppress then {
                texts.push(text[from pos until pos + take])
            }
            pos += take
            consumed = pos
            continue
        }
        pos = cstdio_scan_skip_space(text, pos)
        if conversion == 's' then {
            let mutable end = pos
            let mutable limit = text_length
            if max_width > 0 and pos + max_width < limit then {
                limit = pos + max_width
            }
            while end < text_length and end < limit and not cstdio_is_space(text[end]) {
                end += 1
            }
            if end == pos then {
                return Result.ok(value: CScanValues(ints: ints, floats: floats, texts: texts, chars: chars, consumed: consumed))
            }
            if not suppress then {
                texts.push(text[from pos until end])
            }
            pos = end
            consumed = pos
            continue
        }
        if conversion == 'd' or conversion == 'i' or conversion == 'u' or conversion == 'o' or conversion == 'x' or conversion == 'X' or conversion == 'b' or conversion == 'B' then {
            let mutable base = 10
            if conversion == 'i' then { base = 0 }
            if conversion == 'o' then { base = 8 }
            if conversion == 'x' or conversion == 'X' then { base = 16 }
            if conversion == 'b' or conversion == 'B' then { base = 2 }
            let (scan_value, scan_next, scan_ok) = cstdio_scan_integer_at(text, pos, base, max_width)
            if not scan_ok then {
                return Result.ok(value: CScanValues(ints: ints, floats: floats, texts: texts, chars: chars, consumed: consumed))
            }
            if not suppress then {
                ints.push(scan_value)
            }
            pos = scan_next
            consumed = pos
            continue
        }
        if conversion == 'f' or conversion == 'F' or conversion == 'e' or conversion == 'E' or conversion == 'g' or conversion == 'G' or conversion == 'a' or conversion == 'A' then {
            let (scan_value, scan_next, scan_ok) = cstdio_scan_float_at(text, pos, max_width)
            if not scan_ok then {
                return Result.ok(value: CScanValues(ints: ints, floats: floats, texts: texts, chars: chars, consumed: consumed))
            }
            if not suppress then {
                floats.push(scan_value)
            }
            pos = scan_next
            consumed = pos
            continue
        }
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.sscanf: unsupported conversion " + string(conversion)))
    }
    return Result.ok(value: CScanValues(ints: ints, floats: floats, texts: texts, chars: chars, consumed: consumed))
}

function cstdio_sscanf(text: string, format_text: string) -> Result<CScanValues, Error> {
    return cstdio_scan_parse(format_text, text)
}

function cstdio_fscan_data(handle: integer, format_text: string) -> Result<CScanValues, Error> {
    let data = io.read_all_text(handle)
    when data is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: text) => {
            return cstdio_scan_parse(format_text, text)
        }
    }
}

function cstdio_scanf(format_text: string) -> Result<CScanValues, Error> {
    return cstdio_fscan_data(io.stdin(), format_text)
}

function cstdio_vsscanf(text: string, format_text: string) -> Result<CScanValues, Error> {
    return cstdio_sscanf(text, format_text)
}

function cstdio_vfscanf(handle: integer, format_text: string) -> Result<CScanValues, Error> {
    return cstdio_fscan_data(handle, format_text)
}

function cstdio_vscanf(format_text: string) -> Result<CScanValues, Error> {
    return cstdio_scanf(format_text)
}


// ---- *_s secure variants ------------------------------------------------
// X memory is garbage-collected, so buffers are range-checked by the runtime;
// the *_s entry points therefore delegate to the checked core engine.

function cstdio_printf_s(format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio_printf(format_text, args)
}

function cstdio_fprintf_s(handle: integer, format_text: string, args: [CFormatValue]) -> Result<integer, Error> {
    return cstdio_fprintf(handle, format_text, args)
}

function cstdio_sprintf_s(format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio_sprintf(format_text, args)
}

function cstdio_snprintf_s(buffer_size: integer, format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio_snprintf(buffer_size, format_text, args)
}

function cstdio_vprintf_s(format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio_printf(format_text, args)
}

function cstdio_vfprintf_s(handle: integer, format_text: string, args: [CFormatValue]) -> Result<integer, Error> {
    return cstdio_fprintf(handle, format_text, args)
}

function cstdio_vsprintf_s(format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio_sprintf(format_text, args)
}

function cstdio_vsnprintf_s(buffer_size: integer, format_text: string, args: [CFormatValue]) -> Result<string, Error> {
    return cstdio_snprintf(buffer_size, format_text, args)
}

function cstdio_fscanf(handle: integer, format_text: string) -> Result<CScanValues, Error> {
    return cstdio_fscan_data(handle, format_text)
}

function cstdio_scanf_s(format_text: string) -> Result<CScanValues, Error> {
    return cstdio_scanf(format_text)
}

function cstdio_fscanf_s(handle: integer, format_text: string) -> Result<CScanValues, Error> {
    return cstdio_fscan_data(handle, format_text)
}

function cstdio_sscanf_s(text: string, format_text: string) -> Result<CScanValues, Error> {
    return cstdio_sscanf(text, format_text)
}

function cstdio_vscanf_s(format_text: string) -> Result<CScanValues, Error> {
    return cstdio_scanf(format_text)
}

function cstdio_vfscanf_s(handle: integer, format_text: string) -> Result<CScanValues, Error> {
    return cstdio_fscan_data(handle, format_text)
}

function cstdio_vsscanf_s(text: string, format_text: string) -> Result<CScanValues, Error> {
    return cstdio_sscanf(text, format_text)
}

// freopen: closes the stream bound to handle (if any) and reopens path with
// the given C mode ("r", "w", "a", "r+", "w+", "a+", with optional "b"/"x").
// Returns the handle now bound to the new stream (the same slot when the old
// stream was closed successfully, otherwise a fresh handle).  An empty path
// behaves like "change the mode of the existing stream" and is rejected when
// the stream is not open.
function cstdio_freopen(path: string, mode: string, handle: integer) -> Result<integer, Error> {
    if path.length() == 0 then {
        if handle <= 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.freopen: invalid handle"))
        }
        if io.is_closed(handle) then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "cstdio.freopen: stream is closed"))
        }
        return Result.ok(value: handle)
    }
    let n = mode.length()
    if n == 0 then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.freopen: empty mode"))
    }
    let first = mode[0]
    if first != 'r' and first != 'w' and first != 'a' then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.freopen: mode must start with r, w or a"))
    }
    let mutable plus = false
    let mutable i = 1
    while i < n {
        let ch = mode[i]
        if ch == '+' then {
            if plus then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.freopen: duplicate + in mode"))
            }
            plus = true
        } else if ch != 'b' and ch != 'x' then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "cstdio.freopen: invalid mode character"))
        }
        i += 1
    }
    let mutable want_read = false
    let mutable want_write = false
    let mutable want_append = false
    let mutable want_truncate = false
    let mutable want_create = false
    if first == 'r' then {
        want_read = true
        want_write = plus
    } else if first == 'w' then {
        want_read = plus
        want_write = true
        want_truncate = true
        want_create = true
    } else {
        want_read = plus
        want_write = true
        want_append = true
        want_create = true
    }
    if handle > 0 and not io.is_closed(handle) then {
        when io.flush(handle) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { }
        }
        when io.close(handle) is {
            Result.ok(value: _) => { }
            Result.error(problem: e) => { }
        }
    }
    when filesystem_open(path, want_read, want_write and not want_append, want_append, want_create, want_truncate) is {
        Result.ok(value: file) => { return Result.ok(value: file.handle) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function cstdio_freopen_s(path: string, mode: string, handle: integer) -> Result<integer, Error> {
    return cstdio_freopen(path, mode, handle)
}

constant CSTDIO_L_TMPNAM_S = 20
constant CSTDIO_TMP_MAX_S = 238328
constant CSTDIO_PRINTF_NAN_LEN_MAX = 26
constant CSTDIO_FPOS_TYPE = "integer"
