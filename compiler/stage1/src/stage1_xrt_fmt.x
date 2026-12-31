// X stage1 runtime-core pure-X formatting helpers (module stage1_xrt_fmt)
//
// STATUS: WIRED (Round 3, pure-X runtime assembly).  This module is a standalone pure-X companion to
// `compiler/stage1/src/stage1_xrt.x` for a future X-implemented runtime's
// `to_string`/print/format surface.  Wired into the pure-X runtime assembly (`stage1_xrt_runtime.x`) and consumed by the Round 3 pure-X XIR interpreter (`stage1_interp.x` / `stage1_xrt_gc_facade.x`); it is only exercised by
// `compiler/stage1/tests/xrt_fmt_smoke.x` and
// `compiler/stage1/tests/xrt_fmt_wave6_smoke.x`.
//
// Design constraints:
//   - Pure X source only; no `_runtime_*` calls and no built-in `string(...)`
//     value conversion is used.  Integer/UTF-8/buffer/text primitives come
//     from `stage1_xrt`; exact binary64 decimal conversion and parsing
//     delegate to the pure-X sibling module `stage1_xrt_float` (which itself
//     imports only the stdlib `errors` choice/Result types and makes no
//     `_runtime_*` calls).  This module layers the C runtime's semantics on
//     top: `float_to_string` is `%.15g`; `format_fixed` clamps digits like
//     runtime `format_fixed`; `format_scientific` validates the runtime
//     0..1000 digit range and returns Result.error instead of panicking;
//     `parse_float` enforces the exact strict decimal grammar of runtime
//     `_runtime_parse_float` (rejecting whitespace, inf/nan words, hex
//     floats, and underscores) and maps syntax/range failures; `parse_i64`
//     mirrors runtime `parse_integer`/`x_parse_int64`'s `strtoll(..., 10)`
//     decimal semantics (leading ASCII whitespace, optional sign,
//     NUL-terminated input view, overflow rejection).
//   - Deterministic and locale-independent: no locale, time, or hash-map
//     ordering dependencies.
//   - Value formatting is total over every integer, boolean, character,
//     unit, string, and binary64 float value.  Width-based padding helpers
//     and digit-count based format/parse helpers return Result errors for
//     invalid inputs instead of panicking or hanging.
//
// Public API (qualified as stage1_xrt_fmt.<name>):
//
//   Value formatting to UTF-8 strings (mirrors runtime x_to_string_val /
//   x_format_value in compiler/lib/runtime_source.ml):
//     i64_to_string(value) -> string             // decimal, full signed range
//     bool_to_string(value) -> string            // "true" / "false"
//     char_to_string(value) -> string            // raw UTF-8 scalar, no quotes
//     string_to_string(text) -> string           // raw identity (no escaping)
//     unit_to_string(value) -> string            // "()"
//     float_to_string(value: float) -> string    // runtime "%.15g" precision-15
//                                                // general format; total
//
//   Float formatting/parsing (runtime-aligned; see error rules below):
//     format_fixed(value: float, digits: integer)
//       -> Result<string, Stage1XrtError>        // printf "%.*f"; digits
//                                                // clamped to 0..1000 like
//                                                // runtime `format_fixed`
//     format_scientific(value: float, digits: integer)
//       -> Result<string, Stage1XrtError>        // printf "%.*e"; digits
//                                                // 0..1000, else Result.error
//     format_general(value: float, significant_digits: integer)
//       -> Result<string, Stage1XrtError>        // C "%g"-style; 1..1000 sig
//                                                // digits, else Result.error
//     parse_float(text: string) -> Result<float, Stage1XrtError>
//                                                // runtime `_runtime_parse_float`
//                                                // grammar/range semantics
//
//   Integer parsing:
//     parse_i64(text: string) -> Result<integer, Stage1XrtError>
//                                                // runtime `parse_integer` /
//                                                // strtoll(..., 10) semantics
//
//   Float text semantics (verified against the stage0/C23 runtime oracle):
//     float_to_string matches runtime x_format_value's `snprintf("%.15g", v)`:
//       zero/-0 -> "0"/"-0"; 1.0 -> "1"; 0.1 -> "0.1";
//       1/3 -> "0.333333333333333"; 1e-4 -> "0.0001"; 1e-5 -> "1e-05";
//       1e14 -> "100000000000000"; 1e15 -> "1e+15";
//       max finite -> "1.79769313486232e+308";
//       5e-324 -> "4.94065645841247e-324";
//       NaN -> "nan"; +/-inf -> "inf"/"-inf".
//     It is NOT shortest-roundtrip: precision is fixed at 15 significant
//     digits (same as the current runtime); use
//     format_scientific(value, 16) (17 significant digits) or
//     format_general(value, 17) for binary64 round trips.
//     format_fixed and format_scientific match `_runtime_format_fixed` /
//     `_runtime_format_scientific` (and printf) with round-half-to-even for
//     all in-range digit counts, including NaN/inf/-0 spelling.
//     parse_float accepts [+-]? (digits ['.' digits?] | '.' digits)
//       ([eE] [+-]? digits)? with no whitespace, underscores, hex floats, or
//       "nan"/"inf" words; decimal values round to nearest binary64 with ties
//       to even; overflow and underflow-to-zero return Result.error; nonzero
//       subnormals are accepted (verified against the host strtod: "5e-324"
//       and "2.225073858507201e-308" parse, "2.4e-324" and "1e-324" are out
//       of range).
//
//   Error messages for the new helpers (all prefixed "stage1_xrt_fmt: "):
//     parse_i64 invalid  -> "stage1_xrt_fmt: parse_i64: invalid integer"
//     parse_i64 overflow -> "stage1_xrt_fmt: parse_i64: integer out of range"
//     parse_float syntax -> "stage1_xrt_fmt: parse_float: invalid syntax at index N"
//     parse_float range  -> "stage1_xrt_fmt: parse_float: number out of range"
//     format_scientific  -> "stage1_xrt_fmt: format_scientific: digit count N must be between 0 and 1000"
//     format_general     -> "stage1_xrt_fmt: format_general: significant digit count N must be between 1 and 1000"
//     format_fixed never returns an error for any integer digits (clamped to
//       0..1000 before conversion); an unexpected internal failure maps to
//       "stage1_xrt_fmt: format_fixed: formatting failed".
//     parse_i64 mirrors runtime `parse_integer` semantics but returns
//     Result.error instead of panicking: leading C-locale ASCII whitespace
//     (' ', '\t', '\n', '\v', '\f', '\r') is skipped, an optional '+'/'-'
//     sign is accepted, at least one ASCII decimal digit is required, and
//     trailing characters/whitespace are rejected.  An embedded NUL ends the
//     input view exactly like the runtime's C-string strtoll path ("12\0x"
//     parses as 12; "\0" is invalid).  Out-of-range values return the
//     overflow error.  For strict no-whitespace parsing use
//     stage1_xrt.i64_parse directly.
//
//   Exported constant:
//     MAX_PAD_WIDTH = 1048576                    // maximum pad field width
//
//   Width/padding helpers (width counts Unicode scalar characters, never
//   truncates, and pads with the UTF-8 encoding of `pad`; invalid scalar pad
//   codes normalize to U+FFFD through stage1_xrt, so each pad contributes one
//   scalar):
//     pad_string(text, width, pad = ' ', align_right = true)
//       -> Result<string, Stage1XrtError>
//     i64_padded(value, width, pad = ' ', align_right = true)
//       -> Result<string, Stage1XrtError>        // pad_string(i64_to_string)
//     i64_zero_padded(value, width)
//       -> Result<string, Stage1XrtError>        // sign-aware printf %0Nd
//
//     Error rules: width < 0 or width > MAX_PAD_WIDTH (1,048,576) returns
//     Result.error with a deterministic message; width <= text width returns
//     the text unchanged.  i64_padded with pad = '0' is plain left padding
//     ("-42" at width 5 becomes "00-42"); use i64_zero_padded for sign-aware
//     zero padding ("-0042").
//
//   Joining:
//     join_strings(items, separator = "") -> string  // thin wrapper over
//                                                    // stage1_xrt.string_join
//
//   Writer over Stage1XrtBuffer (record Stage1XrtFmtWriter, field `buffer`):
//     writer_new(capacity = 0) -> Stage1XrtFmtWriter
//     writer_buffer(writer) -> Stage1XrtBuffer
//     writer_length(writer) -> integer          // byte length
//     writer_clear(mutable writer)
//     writer_write_str(mutable writer, text)
//     writer_write_i64(mutable writer, value)
//     writer_write_bool(mutable writer, value)
//     writer_write_char(mutable writer, value)
//     writer_write_unit(mutable writer)
//     writer_write_float(mutable writer, value: float)
//                                               // float_to_string(value)
//     writer_write_newline(mutable writer)      // single LF (0x0A)
//     writer_write_line(mutable writer, text)   // text + '\n'
//     writer_write_formatted_line(mutable writer, parts, separator = "")
//                                               // joined parts + '\n'
//     writer_to_string(writer) -> Result<string, Stage1XrtError>
//                                               // stage1_xrt.buf_to_string
//
//   Runtime semantics checked against stage0/C runtime output:
//     integer: decimal "%lld" (e.g. -5 -> "-5", INT64_MIN ->
//       "-9223372036854775808")
//     boolean: "true" / "false"
//     character: raw UTF-8 bytes of the scalar with no quotes or escaping
//       ('a' -> "a", '\n' -> newline, '中' -> "中", '\0' -> one NUL byte);
//       runtime x_utf8_encode normalizes surrogate/out-of-range scalars to
//       U+FFFD and stage1_xrt does the same
//     string: raw identity, including empty strings, embedded NULs, and
//       already-UTF-8 text; no quoting or escaping is added
//     unit: "()"
//     float: runtime snprintf "%.15g" text (special values "nan", "inf",
//       "-inf", "-0"); no shortest-roundtrip guarantee (see above)
//
// Explicit limitations:
//   - No tuples, lists, records, choices, options, bytes, or maps are
//     formatted here; only the scalar building blocks above.  (Runtime
//     x_format_value's container/record output is outside this module.)
//   - No format-string parser; writer_write_formatted_line joins an explicit
//     list of already-formatted strings with a separator.
//   - Float text conversion requires the pure-X `stage1_xrt_float` module
//     (exact base-10 big-integer decimal expansion and parsing).  It is not
//     shortest-roundtrip (neither is runtime "%.15g"); values needing more
//     than 15 significant digits do not round-trip through float_to_string.
//     Use format_scientific(value, 16) or format_general(value, 17) for a
//     guaranteed binary64 round trip.
//   - format_scientific digit counts outside 0..1000 and format_general
//     significant digit counts outside 1..1000 return Result.error, whereas
//     the C runtime panics; in-range counts match printf("%.*e") / %g
//     exactly.  format_fixed clamps digits to 0..1000 like the runtime
//     builtin (stage1_xrt_float.f64_format_fixed itself rejects out-of-range
//     counts, so the clamp lives here).
//   - parse_float accepts only the runtime strict decimal grammar (no
//     "nan"/"inf"/"infinity" words even though stage1_xrt_float.f64_parse
//     accepts them, no whitespace, no hex floats, no underscores, no locale
//     decimal separators).  Underflow-to-zero and overflow return
//     Result.error; nonzero subnormals are accepted, matching the verified
//     host strtod behavior.  Rounding uses stage1_xrt_float's exact
//     nearest/tie-to-even parser (inputs with more than 850 significant
//     digits are truncated with a sticky bit as documented there).
//   - parse_i64 intentionally matches the runtime C `strtoll(..., 10)` path
//     rather than strict stage1_xrt.i64_parse: it skips leading ASCII
//     whitespace and treats an embedded NUL as the end of the input (the
//     runtime passes a NUL-terminated C string).  Trailing characters or
//     whitespace, non-decimal syntax, and signed 64-bit overflow return
//     Result.error.
//   - NaN sign is canonicalized positive (X canonicalizes NaN bit patterns);
//     the verified runtime prints "nan" for both z/z and -(z/z).  A C
//     library that prints "-nan" for a negative NaN would differ, but X
//     cannot currently observe a negative NaN.
//   - Formatting is exact but prototype-speed and list-backed; high
//     precision outputs (up to 1000 digits) allocate long strings, and memory
//     exhaustion is not recoverable.  No f32, decimal, format-string parser,
//     or shortest-roundtrip algorithm is provided.
//   - Padding width is bounded by MAX_PAD_WIDTH (1,048,576 scalars) because
//     the prototype buffer is list-backed; larger widths return Result.error.
//     Width is measured in Unicode scalar characters (not bytes), matching
//     X string length semantics, and does not attempt grapheme clustering.
//   - writer_to_string strict-validates the buffer as UTF-8 via
//     stage1_xrt.buf_to_string and propagates the Stage1XrtError unchanged
//     (message: "stage1_xrt: buffer bytes are not valid UTF-8").  The writer
//     exposes its `buffer` field for advanced callers; appending arbitrary
//     bytes through that field can make writer_to_string fail.  Normal writer
//     methods only emit valid UTF-8 (char scalars are normalized by
//     stage1_xrt).
//   - The writer is single-threaded and not shared-growth safe, inheriting
//     Stage1XrtBuffer's memory caveats (memory exhaustion is not recoverable).
//   - Character values in X normally cannot be constructed from invalid
//     scalar codes (integer -> character casts reject them at runtime); the
//     normalization path is still maintained for callers that hold such a
//     character value from lower-level code.

module stage1_xrt_fmt

import stage1_xrt
import stage1_xrt_float

// ---------------------------------------------------------------- constants

// Maximum padding field width in Unicode scalars.  Widths above this are
// rejected with Result.error so a bad width cannot trigger unbounded
// list-backed buffer growth.
constant STAGE1_XRT_FMT_MAX_PAD_WIDTH = 1048576
constant STAGE1_XRT_FMT_LF = 10

// ---------------------------------------------------------------- value formatting

// Decimal representation of a signed 64-bit integer, including INT64_MIN.
function stage1_xrt_fmt_i64_to_string(value: integer) -> string {
    return stage1_xrt.i64_to_string(value)
}

// Matches runtime x_format_value: true -> "true", false -> "false".
function stage1_xrt_fmt_bool_to_string(value: boolean) -> string {
    if value then {
        return "true"
    }
    return "false"
}

// Raw UTF-8 encoding of a character scalar with no quotes or escaping,
// matching runtime x_to_string_val/to_string.  Invalid scalar codes normalize
// to U+FFFD through stage1_xrt, so this never fails.
function stage1_xrt_fmt_char_to_string(value: character) -> string {
    let mutable out = stage1_xrt.buf_new(4)
    stage1_xrt.utf8_encode_into(out, value as integer)
    return stage1_xrt_fmt_internal_buf_string(out)
}

// Raw string identity (runtime x_to_string_val returns strings unchanged).
// No quoting or escaping is added; embedded NULs and UTF-8 pass through.
function stage1_xrt_fmt_string_to_string(text: string) -> string {
    return text
}

// Matches runtime x_format_value: unit -> "()".
function stage1_xrt_fmt_unit_to_string(value: unit) -> string {
    return "()"
}

// ---------------------------------------------------------------- float text

// Total runtime float-to-string conversion: matches x_format_value's
// snprintf("%.15g", value) shape (15 significant digits, scientific notation
// when the decimal exponent is < -4 or >= 15, trailing zeros trimmed).
// Special values are "nan", "inf", "-inf", and "-0".  Not shortest-roundtrip;
// delegates exact decimal conversion to stage1_xrt_float.
function stage1_xrt_fmt_float_to_string(value: float) -> string {
    return stage1_xrt_float.f64_to_string(value)
}

// Formats a float like printf("%.*f", digits, value), matching runtime
// `format_fixed`: digits are clamped to 0..1000 rather than rejected.
// Rounding is exact binary-value round-half-to-even; NaN/inf/-0 spellings
// match the runtime ("nan", "inf", "-inf", "-0.00").
function stage1_xrt_fmt_format_fixed(value: float, digits: integer) -> Result<string, Stage1XrtError> {
    let mutable count = digits
    if count < 0 then {
        count = 0
    }
    if count > 1000 then {
        count = 1000
    }
    when stage1_xrt_float.f64_format_fixed(value, count) is {
        Result.ok(value: text) => { return Result.ok(value: text) }
        Result.error(problem: _) => {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_fmt: format_fixed: formatting failed"))
        }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt_fmt: format_fixed: formatting failed"))
}

// Formats a float like printf("%.*e", digits, value), matching runtime
// `_runtime_format_scientific` for digit counts 0..1000.  Unlike the C
// runtime, which panics outside that range, this returns a deterministic
// Result.error instead.  Exponent always carries a sign and at least two
// digits (for example "1.23e+04", "4.94066e-324").
function stage1_xrt_fmt_format_scientific(value: float, digits: integer) -> Result<string, Stage1XrtError> {
    if digits < 0 or digits > 1000 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_fmt: format_scientific: digit count " + stage1_xrt.i64_to_string(digits) + " must be between 0 and 1000"))
    }
    when stage1_xrt_float.f64_format_scientific(value, digits) is {
        Result.ok(value: text) => { return Result.ok(value: text) }
        Result.error(problem: _) => {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_fmt: format_scientific: formatting failed"))
        }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt_fmt: format_scientific: formatting failed"))
}

// C "%g"-style formatting with `significant_digits` significant digits
// (1..1000; the runtime's float_to_string is general format with 15).
// Scientific notation is selected when the decimal exponent is < -4 or >=
// significant_digits; trailing fractional zeros and a trailing decimal point
// are removed.  Out-of-range digit counts return Result.error.
function stage1_xrt_fmt_format_general(value: float, significant_digits: integer) -> Result<string, Stage1XrtError> {
    if significant_digits < 1 or significant_digits > 1000 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_fmt: format_general: significant digit count " + stage1_xrt.i64_to_string(significant_digits) + " must be between 1 and 1000"))
    }
    when stage1_xrt_float.f64_format_general(value, significant_digits) is {
        Result.ok(value: text) => { return Result.ok(value: text) }
        Result.error(problem: _) => {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_fmt: format_general: formatting failed"))
        }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt_fmt: format_general: formatting failed"))
}

// ---------------------------------------------------------------- integer parsing

// C-locale ASCII whitespace accepted by strtoll: space, \t, \n, \v, \f, \r.
function stage1_xrt_fmt_internal_is_ascii_space(code: integer) -> boolean {
    if code == 32 then {
        return true
    }
    if code >= 9 and code <= 13 then {
        return true
    }
    return false
}

// Runtime C strings end at the first NUL byte.  X strings are length-counted
// and may contain embedded NULs, so parsing helpers truncate their view at the
// first NUL scalar to reproduce the runtime's x_parse_int64 / strtoll path.
function stage1_xrt_fmt_internal_nul_terminated_length(text: string) -> integer {
    let length = text.length()
    let mutable index = 0
    while index < length {
        if (text[index] as integer) == 0 then {
            return index
        }
        index += 1
    }
    return length
}

// Strict decimal signed 64-bit parse matching the runtime's x_parse_int64 /
// strtoll(..., 10) behavior: skip leading ASCII whitespace, accept an
// optional '+'/'-', require one or more ASCII decimal digits, reject any
// remaining characters (including trailing whitespace), and treat an embedded
// NUL as the end of the input.  Overflow and malformed input return
// Result.error; the runtime's parse_integer builtin panics instead.
function stage1_xrt_fmt_parse_i64(text: string) -> Result<integer, Stage1XrtError> {
    let limit = stage1_xrt_fmt_internal_nul_terminated_length(text)
    let mutable pos = 0
    while pos < limit and stage1_xrt_fmt_internal_is_ascii_space(text[pos] as integer) {
        pos += 1
    }
    if pos >= limit then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_fmt: parse_i64: invalid integer"))
    }
    let start = pos
    let sign_code = text[pos] as integer
    if sign_code == 43 or sign_code == 45 then {
        pos += 1
    }
    if pos >= limit then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_fmt: parse_i64: invalid integer"))
    }
    let digits_start = pos
    while pos < limit {
        let code = text[pos] as integer
        if code < 48 or code > 57 then {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_fmt: parse_i64: invalid integer"))
        }
        pos += 1
    }
    if pos == digits_start then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_fmt: parse_i64: invalid integer"))
    }
    // Syntax is already validated; reuse stage1_xrt's exact signed 64-bit
    // accumulator/sign logic.  Any error here is an overflow.
    when stage1_xrt.string_substring(text, start, limit) is {
        Result.ok(value: slice) => {
            when stage1_xrt.i64_parse(slice) is {
                Result.ok(value: parsed) => { return Result.ok(value: parsed) }
                Result.error(problem: _) => {
                    return Result.error(problem: Stage1XrtError(
                        message: "stage1_xrt_fmt: parse_i64: integer out of range"))
                }
            }
        }
        Result.error(problem: _) => {
            return Result.error(problem: Stage1XrtError(
                message: "stage1_xrt_fmt: parse_i64: invalid integer"))
        }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt_fmt: parse_i64: invalid integer"))
}

// ---------------------------------------------------------------- float parsing

// Checks the exact runtime `_runtime_parse_float` grammar (which is stricter
// than stage1_xrt_float.f64_parse: no inf/nan words):
//   [+-]? ( digits [ '.' digits? ] | '.' digits ) ( [eE] [+-]? digits )?
// Returns -1 when valid, otherwise the scalar index where scanning failed
// (0..text.length()).  No whitespace, underscores, hex prefixes, or locale
// separators are accepted; an embedded NUL is an ordinary invalid character.
function stage1_xrt_fmt_internal_check_float_syntax(text: string) -> integer {
    let length = text.length()
    let mutable pos = 0
    if pos < length then {
        let first = text[pos] as integer
        if first == 43 or first == 45 then {
            pos += 1
        }
    }
    let mutable digits = 0
    let mutable scanning = true
    while pos < length and scanning {
        let code = text[pos] as integer
        if code >= 48 and code <= 57 then {
            digits += 1
            pos += 1
        } else {
            scanning = false
        }
    }
    if pos < length and (text[pos] as integer) == 46 then {
        pos += 1
        let mutable frac_scanning = true
        while pos < length and frac_scanning {
            let code = text[pos] as integer
            if code >= 48 and code <= 57 then {
                digits += 1
                pos += 1
            } else {
                frac_scanning = false
            }
        }
    }
    if digits == 0 then {
        return pos
    }
    if pos < length then {
        let marker = text[pos] as integer
        if marker == 101 or marker == 69 then {
            pos += 1
            if pos < length then {
                let sign = text[pos] as integer
                if sign == 43 or sign == 45 then {
                    pos += 1
                }
            }
            let mutable exp_digits = 0
            let mutable exp_scanning = true
            while pos < length and exp_scanning {
                let code = text[pos] as integer
                if code >= 48 and code <= 57 then {
                    exp_digits += 1
                    pos += 1
                } else {
                    exp_scanning = false
                }
            }
            if exp_digits == 0 then {
                return pos
            }
        }
    }
    if pos != length then {
        return pos
    }
    return -1
}

// Strict decimal float parse matching runtime `_runtime_parse_float`:
// grammar checked above; finite decimal values are rounded to the nearest
// binary64 (ties to even) by stage1_xrt_float; overflow and underflow to zero
// return Result.error (runtime status 2); nonzero subnormals are accepted;
// NaN/infinity words, whitespace, hex floats, and underscores are rejected
// (runtime status 1).  Optional sign and signed zero are preserved.
function stage1_xrt_fmt_parse_float(text: string) -> Result<float, Stage1XrtError> {
    let bad_offset = stage1_xrt_fmt_internal_check_float_syntax(text)
    if bad_offset >= 0 then {
        return Result.error(problem: Stage1XrtError(
            message: "stage1_xrt_fmt: parse_float: invalid syntax at index " + stage1_xrt.i64_to_string(bad_offset)))
    }
    when stage1_xrt_float.f64_parse(text) is {
        Result.ok(value: parsed) => { return Result.ok(value: parsed) }
        Result.error(problem: e) => {
            when e.kind is {
                Stage1XrtFloatErrorKind.invalid_syntax => {
                    return Result.error(problem: Stage1XrtError(
                        message: "stage1_xrt_fmt: parse_float: invalid syntax at index " + stage1_xrt.i64_to_string(e.offset)))
                }
                Stage1XrtFloatErrorKind.out_of_range => {
                    return Result.error(problem: Stage1XrtError(
                        message: "stage1_xrt_fmt: parse_float: number out of range"))
                }
                Stage1XrtFloatErrorKind.invalid_digits => {
                    return Result.error(problem: Stage1XrtError(
                        message: "stage1_xrt_fmt: parse_float: invalid digit count"))
                }
            }
        }
    }
    return Result.error(problem: Stage1XrtError(
        message: "stage1_xrt_fmt: parse_float: number out of range"))
}

// Internal unwrap for buffers known to contain valid UTF-8 (char_to_string
// encodes one normalized scalar, which is always valid UTF-8).
function stage1_xrt_fmt_internal_buf_string(buf: Stage1XrtBuffer) -> string {
    when stage1_xrt.buf_to_string(buf) is {
        Result.ok(value: text) => { return text }
        Result.error(problem: _) => { return "" }
    }
    return ""
}

// ---------------------------------------------------------------- width/padding

// Shared width validation: returns a deterministic error for negative widths
// and widths above MAX_PAD_WIDTH, otherwise Option.none.
function stage1_xrt_fmt_internal_width_error(width: integer) -> Option<Stage1XrtError> {
    if width < 0 then {
        return Option.some(value: Stage1XrtError(
            message: "stage1_xrt_fmt: pad width " + stage1_xrt.i64_to_string(width) + " must not be negative"))
    }
    if width > STAGE1_XRT_FMT_MAX_PAD_WIDTH then {
        return Option.some(value: Stage1XrtError(
            message: "stage1_xrt_fmt: pad width " + stage1_xrt.i64_to_string(width) + " exceeds " + stage1_xrt.i64_to_string(STAGE1_XRT_FMT_MAX_PAD_WIDTH)))
    }
    return Option.none
}

// Pads text to at least `width` Unicode scalar characters with the UTF-8
// encoding of `pad` (left padding when align_right is true, right padding
// otherwise).  Never truncates: width <= scalar length returns text unchanged.
// Negative widths and widths above MAX_PAD_WIDTH return Result.error.
function stage1_xrt_fmt_pad_string(text: string, width: integer, pad: character = ' ', align_right: boolean = true) -> Result<string, Stage1XrtError> {
    when stage1_xrt_fmt_internal_width_error(width) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let text_width = stage1_xrt.string_scalar_length(text)
    let pad_count = width - text_width
    if pad_count <= 0 then {
        return Result.ok(value: text)
    }
    let mutable out = stage1_xrt.buf_new(0)
    if align_right then {
        let mutable index = 0
        while index < pad_count {
            stage1_xrt.utf8_encode_into(out, pad as integer)
            index += 1
        }
        stage1_xrt.buf_append_string(out, text)
    } else {
        stage1_xrt.buf_append_string(out, text)
        let mutable index = 0
        while index < pad_count {
            stage1_xrt.utf8_encode_into(out, pad as integer)
            index += 1
        }
    }
    return stage1_xrt.buf_to_string(out)
}

// Formats the integer and pads it with pad_string.  Pad padding is plain
// field padding: with pad = '0', -42 at width 5 yields "00-42"; use
// i64_zero_padded for printf-style sign-aware "-0042".
function stage1_xrt_fmt_i64_padded(value: integer, width: integer, pad: character = ' ', align_right: boolean = true) -> Result<string, Stage1XrtError> {
    let text = stage1_xrt_fmt_i64_to_string(value)
    return stage1_xrt_fmt_pad_string(text, width, pad, align_right)
}

// Sign-aware zero padding to a total field width, matching printf "%0Nd":
// 42 at width 5 -> "00042"; -42 at width 5 -> "-0042"; values whose decimal
// representation is at least width characters are returned unchanged.
function stage1_xrt_fmt_i64_zero_padded(value: integer, width: integer) -> Result<string, Stage1XrtError> {
    when stage1_xrt_fmt_internal_width_error(width) is {
        Option.some(value: problem) => { return Result.error(problem: problem) }
        Option.none => { }
    }
    let text = stage1_xrt_fmt_i64_to_string(value)
    let text_width = stage1_xrt.string_scalar_length(text)
    if width <= text_width then {
        return Result.ok(value: text)
    }
    if value >= 0 then {
        return stage1_xrt_fmt_pad_string(text, width, '0', true)
    }
    // Negative values keep '-' first and zero-pad the magnitude to width - 1.
    when stage1_xrt.string_substring(text, 1, text_width) is {
        Result.ok(value: magnitude) => {
            when stage1_xrt_fmt_pad_string(magnitude, width - 1, '0', true) is {
                Result.ok(value: padded) => {
                    return Result.ok(value: stage1_xrt.string_concat("-", padded))
                }
                Result.error(problem: problem) => { return Result.error(problem: problem) }
            }
        }
        Result.error(problem: problem) => { return Result.error(problem: problem) }
    }
    return Result.ok(value: text)
}

// ---------------------------------------------------------------- joining

// Joins strings with separator (default ""); delegates to
// stage1_xrt.string_join.  An empty list yields "", and a single item is
// returned without any separator.
function stage1_xrt_fmt_join_strings(items: [string], separator: string = "") -> string {
    return stage1_xrt.string_join(items, separator)
}

// ---------------------------------------------------------------- writer

// Growable text writer backed by a Stage1XrtBuffer.  `buffer` holds the
// invariants established by stage1_xrt.buf_new; callers should append through
// the writer functions (or stage1_xrt.buf_* helpers if they need raw access).
record Stage1XrtFmtWriter {
    buffer: Stage1XrtBuffer,
}

function stage1_xrt_fmt_writer_new(capacity: integer = 0) -> Stage1XrtFmtWriter {
    return Stage1XrtFmtWriter(buffer: stage1_xrt.buf_new(capacity))
}

function stage1_xrt_fmt_writer_buffer(writer: Stage1XrtFmtWriter) -> Stage1XrtBuffer {
    return writer.buffer
}

// Current byte length of the writer contents.
function stage1_xrt_fmt_writer_length(writer: Stage1XrtFmtWriter) -> integer {
    return stage1_xrt.buf_length(writer.buffer)
}

// Drops the contents but keeps the allocated capacity for reuse.
function stage1_xrt_fmt_writer_clear(mutable writer: Stage1XrtFmtWriter) {
    stage1_xrt.buf_clear(writer.buffer)
    return
}

// Appends a string's UTF-8 bytes unchanged (embedded NULs included).
function stage1_xrt_fmt_writer_write_str(mutable writer: Stage1XrtFmtWriter, text: string) {
    stage1_xrt.buf_append_string(writer.buffer, text)
    return
}

// Appends the signed decimal representation of value (including INT64_MIN).
function stage1_xrt_fmt_writer_write_i64(mutable writer: Stage1XrtFmtWriter, value: integer) {
    stage1_xrt.buf_append_i64(writer.buffer, value)
    return
}

// Appends "true" or "false".
function stage1_xrt_fmt_writer_write_bool(mutable writer: Stage1XrtFmtWriter, value: boolean) {
    if value then {
        stage1_xrt.buf_append_string(writer.buffer, "true")
    } else {
        stage1_xrt.buf_append_string(writer.buffer, "false")
    }
    return
}

// Appends the raw UTF-8 encoding of the character scalar (no quotes), with
// invalid scalar codes normalized to U+FFFD by stage1_xrt.
function stage1_xrt_fmt_writer_write_char(mutable writer: Stage1XrtFmtWriter, value: character) {
    stage1_xrt.buf_append_utf8_scalar(writer.buffer, value as integer)
    return
}

// Appends "()".
function stage1_xrt_fmt_writer_write_unit(mutable writer: Stage1XrtFmtWriter) {
    stage1_xrt.buf_append_string(writer.buffer, "()")
    return
}

// Appends the runtime %.15g text of value (float_to_string).
function stage1_xrt_fmt_writer_write_float(mutable writer: Stage1XrtFmtWriter, value: float) {
    stage1_xrt.buf_append_string(writer.buffer, stage1_xrt_fmt_float_to_string(value))
    return
}

// Appends a single LF byte (0x0A).
function stage1_xrt_fmt_writer_write_newline(mutable writer: Stage1XrtFmtWriter) {
    stage1_xrt.buf_append_byte(writer.buffer, STAGE1_XRT_FMT_LF)
    return
}

// Appends text followed by a single LF byte.
function stage1_xrt_fmt_writer_write_line(mutable writer: Stage1XrtFmtWriter, text: string) {
    stage1_xrt.buf_append_string(writer.buffer, text)
    stage1_xrt.buf_append_byte(writer.buffer, STAGE1_XRT_FMT_LF)
    return
}

// Appends parts joined by separator, followed by a single LF byte.  An empty
// parts list writes just the LF.
function stage1_xrt_fmt_writer_write_formatted_line(mutable writer: Stage1XrtFmtWriter, parts: [string], separator: string = "") {
    let count = parts.length()
    let mutable index = 0
    while index < count {
        if index > 0 then {
            stage1_xrt.buf_append_string(writer.buffer, separator)
        }
        stage1_xrt.buf_append_string(writer.buffer, parts[index])
        index += 1
    }
    stage1_xrt.buf_append_byte(writer.buffer, STAGE1_XRT_FMT_LF)
    return
}

// Converts the writer contents to a string via stage1_xrt.buf_to_string,
// which strict-validates UTF-8.  Non-UTF-8 bytes written through the exposed
// `buffer` field propagate Stage1XrtError unchanged; normal writer methods
// always emit valid UTF-8.
function stage1_xrt_fmt_writer_to_string(writer: Stage1XrtFmtWriter) -> Result<string, Stage1XrtError> {
    return stage1_xrt.buf_to_string(writer.buffer)
}
