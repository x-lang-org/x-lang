// X standard library: Go encoding/json/jsontext primitives (module jsontext)
//
// Implements the jsontext value model: RFC 8259 JSON kinds and tokens
// (BeginObject/EndObject/BeginArray/EndArray, booleans, null, strings,
// numbers), JSON pointer manipulation, syntactic error records, and the
// Options/formatting helpers (indentation, spacing, canonicalization,
// duplicate-name and UTF-8 flags).
//
// jsontext_value_format applies the option set while formatting raw JSON:
//   - PreserveRawStrings keeps the raw spelling of string tokens (escapes,
//     malformed surrogate escapes accepted by AllowInvalidUTF8, and invalid
//     UTF-8 bytes) while still applying EscapeForHTML/EscapeForJS and
//     ASCIIOnly to raw characters that need escaping.
//   - AllowDuplicateNames keeps duplicate object members in order; member
//     names are compared after unescaping, and duplicate names are rejected
//     with invalid_data without the option.
//   - AllowInvalidUTF8 accepts malformed UTF-8 bytes inside strings and
//     unpaired surrogate escapes. Decoded output replaces each invalid byte
//     or unpaired surrogate with U+FFFD; PreserveRawStrings emits the raw
//     bytes or escapes instead.
//   - ASCIIOnly writes every non-ASCII scalar in strings and object names as
//     \uXXXX (surrogate pairs above U+FFFF). It takes precedence over raw
//     preservation for non-ASCII characters and invalid bytes (which become
//     \ufffd), so the output contains only ASCII bytes.
//   - CanonicalizeRawInts/CanonicalizeRawFloats, ReorderRawObjects (UTF-16
//     name ordering), EscapeForHTML/EscapeForJS, SpaceAfterColon/
//     SpaceAfterComma and Multiline/WithIndent/WithIndentPrefix are applied
//     as well.
//
// Decoder stack tracking is populated by jsontext_decoder_read_token and
// jsontext_decoder_skip_value, which maintain per-level token counts as
// tokens are consumed. jsontext_decode_token operates on a bare
// JsonDecodeState and cannot update a JsonTextDecoder stack.
//
// Limitations: jsontext_encoder_available_buffer always returns "" because X
// strings are immutable values with no spare-capacity buffer; call
// jsontext_encoder_string after writing tokens/values. jsontext_token_float32
// parses directly to binary32 (exact decimal rounding, with underflow to zero
// succeeding) but reports overflow as out_of_range instead of returning
// +/-Inf together with an error. token_float/token_float32 accept number
// tokens only (no "NaN"/"Infinity" string tokens).

module jsontext

import bigint
import bytes
import errors
import floattext
import json
import jsoncore
import jsonio
import math

constant JSONTEXT_KIND_INVALID = 0
constant JSONTEXT_KIND_NULL = 1
constant JSONTEXT_KIND_FALSE = 2
constant JSONTEXT_KIND_TRUE = 3
constant JSONTEXT_KIND_NUMBER = 4
constant JSONTEXT_KIND_STRING = 5
constant JSONTEXT_KIND_BEGIN_OBJECT = 6
constant JSONTEXT_KIND_END_OBJECT = 7
constant JSONTEXT_KIND_BEGIN_ARRAY = 8
constant JSONTEXT_KIND_END_ARRAY = 9

constant JSONTEXT_TOKEN_KIND_INVALID = 0
constant JSONTEXT_TOKEN_KIND_NULL = 1
constant JSONTEXT_TOKEN_KIND_FALSE = 2
constant JSONTEXT_TOKEN_KIND_TRUE = 3
constant JSONTEXT_TOKEN_KIND_NUMBER = 4
constant JSONTEXT_TOKEN_KIND_STRING = 5
constant JSONTEXT_TOKEN_KIND_BEGIN_OBJECT = 6
constant JSONTEXT_TOKEN_KIND_END_OBJECT = 7
constant JSONTEXT_TOKEN_KIND_BEGIN_ARRAY = 8
constant JSONTEXT_TOKEN_KIND_END_ARRAY = 9

record JsonTextOptions {
    flags: [string],
    indent: string,
    indent_prefix: string,
}

record JsonTextToken {
    kind: integer,
    text: string,
}

record JsonTextValue {
    raw: string,
    kind: integer,
}

record JsonTextSyntacticError {
    byte_offset: integer,
    json_pointer: string,
    message: string,
}

record JsonTextPointer {
    tokens: [string],
}

function jsontext_options() -> JsonTextOptions {
    return JsonTextOptions(flags: [], indent: "", indent_prefix: "")
}

function jsontext_copy_options(options: JsonTextOptions) -> JsonTextOptions {
    let mutable flags: [string] = []
    let mutable i = 0
    while i < options.flags.length() {
        flags.push(options.flags[i])
        i += 1
    }
    return JsonTextOptions(flags: flags, indent: options.indent, indent_prefix: options.indent_prefix)
}

function jsontext_add_option(options: JsonTextOptions, flag: string) -> JsonTextOptions {
    let mutable opts = jsontext_copy_options(options)
    opts.flags.push(flag)
    return opts
}

function jsontext_has_option(options: JsonTextOptions, flag: string) -> boolean {
    let mutable i = 0
    while i < options.flags.length() {
        if options.flags[i] == flag then { return true }
        i += 1
    }
    return false
}

function jsontext_allow_duplicate_names(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "AllowDuplicateNames") }
function jsontext_allow_invalid_utf8(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "AllowInvalidUTF8") }
function jsontext_canonicalize_raw_floats(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "CanonicalizeRawFloats") }
function jsontext_canonicalize_raw_ints(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "CanonicalizeRawInts") }
function jsontext_preserve_raw_strings(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "PreserveRawStrings") }
function jsontext_reorder_raw_objects(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "ReorderRawObjects") }
function jsontext_multiline(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "Multiline") }
function jsontext_space_after_colon(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "SpaceAfterColon") }
function jsontext_space_after_comma(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "SpaceAfterComma") }
function jsontext_with_indent(o: JsonTextOptions, indent: string) -> JsonTextOptions {
    let mutable opts = jsontext_copy_options(o)
    opts.indent = indent
    return opts
}
function jsontext_with_indent_prefix(o: JsonTextOptions, prefix: string) -> JsonTextOptions {
    let mutable opts = jsontext_copy_options(o)
    opts.indent_prefix = prefix
    return opts
}
function jsontext_with_ascii_only(o: JsonTextOptions) -> JsonTextOptions { return jsontext_add_option(o, "ASCIIOnly") }

function jsontext_kind_string(kind: integer) -> string {
    if kind == JSONTEXT_KIND_INVALID then { return "Invalid" }
    if kind == JSONTEXT_KIND_NULL then { return "Null" }
    if kind == JSONTEXT_KIND_FALSE then { return "False" }
    if kind == JSONTEXT_KIND_TRUE then { return "True" }
    if kind == JSONTEXT_KIND_NUMBER then { return "Number" }
    if kind == JSONTEXT_KIND_STRING then { return "String" }
    if kind == JSONTEXT_KIND_BEGIN_OBJECT then { return "BeginObject" }
    if kind == JSONTEXT_KIND_END_OBJECT then { return "EndObject" }
    if kind == JSONTEXT_KIND_BEGIN_ARRAY then { return "BeginArray" }
    if kind == JSONTEXT_KIND_END_ARRAY then { return "EndArray" }
    return "Invalid"
}

function jsontext_kind_valid(kind: integer) -> boolean {
    return kind >= JSONTEXT_KIND_NULL and kind <= JSONTEXT_KIND_END_ARRAY
}

function jsontext_kind_is_scalar(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_NULL or kind == JSONTEXT_KIND_FALSE or kind == JSONTEXT_KIND_TRUE or kind == JSONTEXT_KIND_NUMBER or kind == JSONTEXT_KIND_STRING
}

function jsontext_token_kind(tok: JsonTextToken) -> integer {
    return tok.kind
}

function jsontext_token_bool(tok: JsonTextToken) -> Result<boolean, Error> {
    if tok.kind == JSONTEXT_KIND_TRUE then { return Result.ok(value: true) }
    if tok.kind == JSONTEXT_KIND_FALSE then { return Result.ok(value: false) }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: token is not a boolean"))
}

function jsontext_token_string(tok: JsonTextToken) -> Result<string, Error> {
    if tok.kind != JSONTEXT_KIND_STRING then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: token is not a string"))
    }
    return jsonio.unquote_string(tok.text)
}

function jsontext_token_int(tok: JsonTextToken) -> Result<integer, Error> {
    if tok.kind != JSONTEXT_KIND_NUMBER then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: token is not a number"))
    }
    return jsonio.parse_int_token(tok.text)
}

function jsontext_token_uint(tok: JsonTextToken) -> Result<integer, Error> {
    let value = jsontext_token_int(tok)
    when value is {
        Result.ok(value: v) => {
            if v < 0 then {
                return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "jsontext: negative uint"))
            }
            return Result.ok(value: v)
        }
        Result.error(problem: e) => { return value }
    }
}

function jsontext_token_float(tok: JsonTextToken) -> Result<float, Error> {
    if tok.kind != JSONTEXT_KIND_NUMBER then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: token is not a number"))
    }
    return jsonio.parse_float_token(tok.text)
}

// Parses a strict decimal number directly to binary32 with exact
// round-to-nearest-even rounding.  Underflow to zero succeeds (returning a
// signed zero), matching strconv.ParseFloat with 32-bit precision, while
// overflow is reported as out_of_range.
function jsontext_parse_float32(text: string) -> Result<float, Error> {
    let length = text.length()
    let mutable pos = 0
    let mutable negative = false
    if pos < length then {
        let first = text[0]
        if first == '+' then {
            pos = 1
        } else if first == '-' then {
            negative = true
            pos = 1
        }
    }
    let mutable all_digits = new_string_builder()
    let mutable integer_length = 0
    let mutable fraction_length = 0
    while pos < length and floattext.is_digit(text[pos]) {
        all_digits.append_char(text[pos])
        integer_length += 1
        pos += 1
    }
    if pos < length and text[pos] == '.' then {
        pos += 1
        while pos < length and floattext.is_digit(text[pos]) {
            all_digits.append_char(text[pos])
            fraction_length += 1
            pos += 1
        }
    }
    let digit_count = integer_length + fraction_length
    let mutable exp_negative = false
    let mutable exp_value = 0
    if pos < length and (text[pos] == 'e' or text[pos] == 'E') then {
        pos += 1
        if pos < length and (text[pos] == '+' or text[pos] == '-') then {
            if text[pos] == '-' then { exp_negative = true }
            pos += 1
        }
        let mutable exp_digits = 0
        while pos < length and floattext.is_digit(text[pos]) {
            let code = text[pos] as integer
            if exp_value < 1000000 then {
                exp_value = exp_value * 10 + (code - 48)
                if exp_value > 1000000 then { exp_value = 1000000 }
            }
            exp_digits += 1
            pos += 1
        }
        if exp_digits == 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: invalid number"))
        }
    }
    if digit_count == 0 or pos != length then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: invalid number"))
    }
    let digits_text = all_digits.to_string()
    let total = digits_text.length()
    let mutable first = -1
    let mutable i = 0
    while i < total and first < 0 {
        if (digits_text[i] as integer) != 48 then { first = i }
        i += 1
    }
    if first < 0 then {
        return Result.ok(value: floattext.signed_zero(negative))
    }
    let sig_length = total - first
    let mutable exponent_value = exp_value
    if exp_negative then { exponent_value = -exp_value }
    let leading_exponent = exponent_value - fraction_length + sig_length - 1
    if leading_exponent > 38 then {
        return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "jsontext: number out of float32 range"))
    }
    if leading_exponent < -60 then {
        return Result.ok(value: floattext.signed_zero(negative))
    }
    let mutable keep = sig_length
    if sig_length > 850 then { keep = 850 }
    let kept = digits_text[from first until first + keep]
    let mutable sticky = false
    if sig_length > keep then {
        let mutable j = first + keep
        while j < total {
            if (digits_text[j] as integer) != 48 then { sticky = true }
            j += 1
        }
    }
    let dropped = sig_length - keep
    let e10 = exponent_value - fraction_length + dropped
    let mutable num = bigint.parse(kept)
    let mutable den = bigint.from_integer(1)
    if e10 >= 0 then {
        num = bigint.mul(num, bigint.pow(bigint.from_integer(10), e10))
    } else {
        den = bigint.pow(bigint.from_integer(10), -e10)
    }
    // Find floor(log2(num / den)).
    let mutable lo = -220
    let mutable hi = 160
    while hi - lo > 1 {
        let mid = (lo + hi) / 2
        if floattext.compare_pow2(num, den, mid) >= 0 then {
            lo = mid
        } else {
            hi = mid
        }
    }
    let e2 = lo
    let mutable target_exp = e2 - 23
    let mutable is_subnormal = false
    if e2 < -126 then {
        target_exp = -149
        is_subnormal = true
    }
    let mutable a = num
    let mutable b = den
    if target_exp >= 0 then {
        b = bigint.shift_left(b, target_exp)
    } else {
        a = bigint.shift_left(a, -target_exp)
    }
    let division = bigint.divmod(a, b)
    let quotient = division.quotient
    let remainder = division.remainder
    let twice_remainder = bigint.add(remainder, remainder)
    let cmp = bigint.compare(twice_remainder, b)
    let mutable round_up = false
    if cmp > 0 then {
        round_up = true
    } else if cmp == 0 then {
        if sticky then {
            round_up = true
        } else if bigint.is_odd(quotient) then {
            round_up = true
        }
    }
    let mutable rounded = quotient
    if round_up then {
        rounded = bigint.add(quotient, bigint.from_integer(1))
    }
    let mutable q_int = bigint.to_integer(rounded)
    let mutable final_exp = target_exp
    if is_subnormal then {
        if q_int == 0 then {
            return Result.ok(value: floattext.signed_zero(negative))
        }
    } else {
        if q_int == 16777216 then {
            q_int = 8388608
            final_exp += 1
        }
        if final_exp > 104 then {
            return Result.error(problem: errors.new(kind: ErrorKind.out_of_range, message: "jsontext: number out of float32 range"))
        }
    }
    let mutable result = q_int as float
    let mutable step = 0
    if final_exp >= 0 then {
        while step < final_exp {
            result = result * 2.0
            step += 1
        }
    } else {
        while step < -final_exp {
            result = result / 2.0
            step += 1
        }
    }
    if negative then { result = -result }
    return Result.ok(value: result)
}

function jsontext_token_float32(tok: JsonTextToken) -> Result<float, Error> {
    if tok.kind != JSONTEXT_KIND_NUMBER then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: token is not a number"))
    }
    return jsontext_parse_float32(tok.text)
}

function jsontext_token_clone(tok: JsonTextToken) -> JsonTextToken {
    return JsonTextToken(kind: tok.kind, text: tok.text)
}

function jsontext_token_raw(tok: JsonTextToken) -> string {
    return tok.text
}

function jsontext_syntactic_error_string(e: JsonTextSyntacticError) -> string {
    return "jsontext: syntax error at byte " + string(e.byte_offset) + " (" + e.json_pointer + "): " + e.message
}

function jsontext_error_duplicate_name() -> string { return "jsontext: duplicate name" }

// --- JSON Pointer ---

function jsontext_pointer_new() -> JsonTextPointer {
    return JsonTextPointer(tokens: [])
}

function jsontext_pointer_from_string(text: string) -> Result<JsonTextPointer, Error> {
    if text.length() == 0 then {
        return Result.ok(value: JsonTextPointer(tokens: []))
    }
    if text[0] != '/' then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: pointer must start with /"))
    }
    let mutable pointer = JsonTextPointer(tokens: [])
    let mutable i = 1
    let mutable start = 1
    while i <= text.length() {
        if i == text.length() or text[i] == '/' then {
            let segment = text[from start until i]
            let mutable j = 0
            while j < segment.length() {
                if segment[j] == '~' then {
                    if j + 1 >= segment.length() or (segment[j + 1] != '0' and segment[j + 1] != '1') then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "jsontext: invalid pointer escape"))
                    }
                    j += 2
                } else {
                    j += 1
                }
            }
            pointer.tokens.push(jsontext_pointer_unescape(segment))
            start = i + 1
        }
        i += 1
    }
    return Result.ok(value: pointer)
}

function jsontext_pointer_unescape(token: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < token.length() {
        if token[i] == '~' and i + 1 < token.length() then {
            let next = token[i + 1]
            if next == '1' then {
                out.append_char('/')
                i += 2
                continue
            } else if next == '0' then {
                out.append_char('~')
                i += 2
                continue
            }
        }
        out.append_char(token[i])
        i += 1
    }
    return out.to_string()
}

function jsontext_pointer_escape(token: string) -> string {
    let mutable out = new_string_builder()
    let mutable i = 0
    while i < token.length() {
        if token[i] == '~' then { out.append("~0") }
        else if token[i] == '/' then { out.append("~1") }
        else { out.append_char(token[i]) }
        i += 1
    }
    return out.to_string()
}

function jsontext_pointer_string(p: JsonTextPointer) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < p.tokens.length() {
        out = out + "/" + jsontext_pointer_escape(p.tokens[i])
        i += 1
    }
    return out
}

function jsontext_pointer_token_is_valid(token: string) -> boolean {
    let mutable i = 0
    while i < token.length() {
        let code = token[i] as integer
        if code < 0 or code > 1114111 then { return false }
        if code >= 55296 and code <= 57343 then { return false }
        if code == 65533 then { return false }
        i += 1
    }
    return true
}

function jsontext_pointer_is_valid(p: JsonTextPointer) -> boolean {
    let mutable i = 0
    while i < p.tokens.length() {
        if not jsontext_pointer_token_is_valid(p.tokens[i]) then {
            return false
        }
        i += 1
    }
    return true
}

function jsontext_pointer_tokens(p: JsonTextPointer) -> [string] {
    let mutable out: [string] = []
    let mutable i = 0
    while i < p.tokens.length() {
        out.push(p.tokens[i])
        i += 1
    }
    return out
}

function jsontext_pointer_append_token(p: JsonTextPointer, token: string) -> JsonTextPointer {
    let mutable result = JsonTextPointer(tokens: p.tokens)
    result.tokens.push(token)
    return result
}

function jsontext_pointer_parent(p: JsonTextPointer) -> Option<JsonTextPointer> {
    if p.tokens.length() == 0 then {
        return Option.none
    }
    let mutable out: [string] = []
    let mutable i = 0
    while i < p.tokens.length() - 1 {
        out.push(p.tokens[i])
        i += 1
    }
    return Option.some(value: JsonTextPointer(tokens: out))
}

function jsontext_pointer_last_token(p: JsonTextPointer) -> Option<string> {
    if p.tokens.length() == 0 then {
        return Option.none
    }
    return Option.some(value: p.tokens[p.tokens.length() - 1])
}

function jsontext_pointer_contains(p: JsonTextPointer, other: JsonTextPointer) -> boolean {
    if other.tokens.length() == 0 then { return true }
    if p.tokens.length() > other.tokens.length() then { return false }
    let mutable i = 0
    while i < p.tokens.length() {
        if p.tokens[i] != other.tokens[i] then { return false }
        i += 1
    }
    return true
}

// --- Value ---

function jsontext_value(raw: string) -> Result<JsonTextValue, Error> {
    return jsontext_value_format(raw, jsontext_options())
}

function jsontext_value_is_valid(raw: string) -> boolean {
    return errors.is_ok(jsontext_raw_parse(raw, false, false))
}

function jsontext_value_kind(value: JsonTextValue) -> integer {
    return value.kind
}

function jsontext_value_string(value: JsonTextValue) -> string {
    return value.raw
}

function jsontext_value_clone(value: JsonTextValue) -> JsonTextValue {
    return JsonTextValue(raw: value.raw, kind: value.kind)
}

function jsontext_value_compact(value: JsonTextValue) -> Result<string, Error> {
    return jsonio.compact("", value.raw)
}

function jsontext_value_indent(value: JsonTextValue, prefix: string, indent: string) -> Result<string, Error> {
    return jsonio.indent("", value.raw, prefix, indent)
}

// Returns the decimal exponent of the leading significant digit of a JSON
// number, or a very small value when the number is zero.  Used to tell an
// overflow (clamped to MaxFloat64) from an underflow to zero after
// floattext.parse reports out-of-range input.
function jsontext_number_leading_exponent(text: string) -> integer {
    let length = text.length()
    let mutable pos = 0
    if pos < length and text[pos] == '-' then { pos += 1 }
    let mutable digit_count = 0
    let mutable first_nonzero = -1
    while pos < length and (text[pos] as integer) >= 48 and (text[pos] as integer) <= 57 {
        if first_nonzero < 0 and (text[pos] as integer) != 48 then { first_nonzero = digit_count }
        digit_count += 1
        pos += 1
    }
    let mutable fraction_length = 0
    if pos < length and text[pos] == '.' then {
        pos += 1
        while pos < length and (text[pos] as integer) >= 48 and (text[pos] as integer) <= 57 {
            if first_nonzero < 0 and (text[pos] as integer) != 48 then { first_nonzero = digit_count }
            digit_count += 1
            fraction_length += 1
            pos += 1
        }
    }
    if first_nonzero < 0 then { return -1000000 }
    let sig_length = digit_count - first_nonzero
    let mutable exponent_value = 0
    if pos < length and (text[pos] == 'e' or text[pos] == 'E') then {
        pos += 1
        let mutable exp_negative = false
        if pos < length and (text[pos] == '+' or text[pos] == '-') then {
            if text[pos] == '-' then { exp_negative = true }
            pos += 1
        }
        while pos < length and (text[pos] as integer) >= 48 and (text[pos] as integer) <= 57 {
            if exponent_value < 1000000 then {
                exponent_value = exponent_value * 10 + ((text[pos] as integer) - 48)
                if exponent_value > 1000000 then { exponent_value = 1000000 }
            }
            pos += 1
        }
        if exp_negative then { exponent_value = -exponent_value }
    }
    return exponent_value - fraction_length + sig_length - 1
}

// RFC 8785 canonical number text: every JSON number is interpreted as an
// IEEE 754 binary64 value, formatted with the shortest round-trip ES6 form
// (jsoncore.marshal_float), with -0 normalized to 0 and values beyond the
// binary64 range clamped to +/- MaxFloat64.
function jsontext_canonical_number(text: string) -> string {
    let (status, parsed) = floattext.parse(text)
    if status == 0 then {
        if parsed == 0.0 then { return "0" }
        return jsoncore.marshal_float(parsed)
    }
    if jsontext_number_leading_exponent(text) >= 0 then {
        if text.length() > 0 and text[0] == '-' then { return "-1.7976931348623157e+308" }
        return "1.7976931348623157e+308"
    }
    return "0"
}

// Compares two strings by UTF-16 code units, the ordering required by
// RFC 8785 section 3.2.3 for JSON object member names.
function jsontext_utf16_compare(a: string, b: string) -> integer {
    let mutable i = 0
    let mutable j = 0
    let mutable pending_a = -1
    let mutable pending_b = -1
    while true {
        let mutable ua = -1
        if pending_a >= 0 then {
            ua = pending_a
            pending_a = -1
        } else if i < a.length() then {
            let cp = a[i] as integer
            i += 1
            if cp > 65535 then {
                let v = cp - 65536
                ua = 55296 + (v >> 10)
                pending_a = 56320 + (v & 1023)
            } else {
                ua = cp
            }
        }
        let mutable ub = -1
        if pending_b >= 0 then {
            ub = pending_b
            pending_b = -1
        } else if j < b.length() then {
            let cp = b[j] as integer
            j += 1
            if cp > 65535 then {
                let v = cp - 65536
                ub = 55296 + (v >> 10)
                pending_b = 56320 + (v & 1023)
            } else {
                ub = cp
            }
        }
        if ua < 0 and ub < 0 then { return 0 }
        if ua < 0 then { return -1 }
        if ub < 0 then { return 1 }
        if ua < ub then { return -1 }
        if ua > ub then { return 1 }
    }
    return 0
}

function jsontext_sort_fields(fields: [JsonField]) -> [JsonField] {
    let mutable out: [JsonField] = []
    let mutable index = 0
    while index < fields.length() {
        out.push(fields[index])
        index += 1
    }
    let mutable position = 1
    while position < out.length() {
        let current = out[position]
        let mutable cursor = position
        while cursor > 0 and jsontext_utf16_compare(current.name, out[cursor - 1].name) < 0 {
            out[cursor] = out[cursor - 1]
            cursor -= 1
        }
        out[cursor] = current
        position += 1
    }
    return out
}

function jsontext_canonical_value(value: JsonValue) -> JsonValue {
    when value is {
        JsonValue.json_null => { return JsonValue.json_null }
        JsonValue.json_boolean(value: flag) => { return JsonValue.json_boolean(value: flag) }
        JsonValue.json_number(value: number) => {
            let text = jsontext_canonical_number(number.text)
            return JsonValue.json_number(value: JsonNumber(text: text))
        }
        JsonValue.json_string(value: text) => { return JsonValue.json_string(value: text) }
        JsonValue.json_array(items: items) => {
            let mutable out: [JsonValue] = []
            let mutable index = 0
            while index < items.length() {
                out.push(jsontext_canonical_value(items[index]))
                index += 1
            }
            return JsonValue.json_array(items: out)
        }
        JsonValue.json_object(fields: fields) => {
            let mutable out: [JsonField] = []
            let mutable index = 0
            while index < fields.length() {
                out.push(JsonField(name: fields[index].name, value: jsontext_canonical_value(fields[index].value)))
                index += 1
            }
            return JsonValue.json_object(fields: jsontext_sort_fields(out))
        }
    }
}

// ReformatNumber semantics from Go jsontext: canonicalize only the selected
// number kinds; "-0" is always normalized to "0", and small integers are
// copied verbatim because their canonical form is identical.
function jsontext_format_number(text: string, canonicalize_ints: boolean, canonicalize_floats: boolean) -> string {
    if text == "-0" then { return "0" }
    let mutable is_float = false
    let mutable index = 0
    while index < text.length() {
        let ch = text[index]
        if ch == '.' or ch == 'e' or ch == 'E' then {
            is_float = true
            break
        }
        index += 1
    }
    if is_float then {
        if canonicalize_floats then { return jsontext_canonical_number(text) }
        return text
    }
    if canonicalize_ints and text.length() >= 16 then {
        return jsontext_canonical_number(text)
    }
    return text
}

function jsontext_format_line(indent: string, prefix: string, depth: integer, mutable out: StringBuilder) {
    out.append(prefix)
    let mutable index = 0
    while index < depth {
        out.append(indent)
        index += 1
    }
}

function jsontext_format_emit(
    value: JsonValue,
    depth: integer,
    multiline: boolean,
    prefix: string,
    indent: string,
    space_colon: boolean,
    space_comma: boolean,
    escape_html: boolean,
    escape_js: boolean,
    sort_keys: boolean,
    canonicalize_ints: boolean,
    canonicalize_floats: boolean,
    mutable out: StringBuilder) {
    when value is {
        JsonValue.json_null => { out.append("null") }
        JsonValue.json_boolean(value: flag) => {
            if flag then { out.append("true") } else { out.append("false") }
        }
        JsonValue.json_number(value: number) => {
            out.append(jsontext_format_number(number.text, canonicalize_ints, canonicalize_floats))
        }
        JsonValue.json_string(value: text) => {
            json.json_write_string_mode(text, escape_html, escape_js, out)
        }
        JsonValue.json_array(items: items) => {
            if items.length() == 0 then {
                out.append("[]")
            } else {
                out.append("[")
                let mutable index = 0
                while index < items.length() {
                    if index > 0 then {
                        out.append(",")
                        if space_comma then { out.append(" ") }
                    }
                    if multiline then {
                        out.append("\n")
                        jsontext_format_line(indent, prefix, depth + 1, out)
                    }
                    jsontext_format_emit(items[index], depth + 1, multiline, prefix, indent, space_colon, space_comma, escape_html, escape_js, sort_keys, canonicalize_ints, canonicalize_floats, out)
                    index += 1
                }
                if multiline then {
                    out.append("\n")
                    jsontext_format_line(indent, prefix, depth, out)
                }
                out.append("]")
            }
        }
        JsonValue.json_object(fields: fields) => {
            if fields.length() == 0 then {
                out.append("{{}}")
            } else {
                let mutable ordered = fields
                if sort_keys then { ordered = jsontext_sort_fields(fields) }
                out.append("{{")
                let mutable index = 0
                while index < ordered.length() {
                    if index > 0 then {
                        out.append(",")
                        if space_comma then { out.append(" ") }
                    }
                    if multiline then {
                        out.append("\n")
                        jsontext_format_line(indent, prefix, depth + 1, out)
                    }
                    json.json_write_string_mode(ordered[index].name, escape_html, escape_js, out)
                    out.append(":")
                    if space_colon then { out.append(" ") }
                    jsontext_format_emit(ordered[index].value, depth + 1, multiline, prefix, indent, space_colon, space_comma, escape_html, escape_js, sort_keys, canonicalize_ints, canonicalize_floats, out)
                    index += 1
                }
                if multiline then {
                    out.append("\n")
                    jsontext_format_line(indent, prefix, depth, out)
                }
                out.append("}}")
            }
        }
    }
}

function jsontext_value_canonicalize(value: JsonTextValue) -> Result<string, Error> {
    // Reject duplicate names and invalid UTF-8/surrogates that the
    // character-based json parser could not detect (e.g. raw invalid bytes).
    when jsontext_raw_parse(value.raw, false, false) is {
        Result.error(problem: _) => {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: invalid JSON value"))
        }
        Result.ok(value: _) => { }
    }
    when json.parse(value.raw) is {
        Result.ok(value: parsed) => {
            let canonical = jsontext_canonical_value(parsed)
            // JCS uses minimal string escapes (no HTML/JS escaping), sorted
            // object names, canonical binary64 numbers and no whitespace.
            return Result.ok(value: json.stringify_ext(canonical, false, false, false, "", "", false, false))
        }
        Result.error(problem: e) => {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: invalid JSON value"))
        }
    }
}

// --- Raw value parsing and option-aware formatting ---

constant JSONTEXT_BYTE_QUOTE = 34
constant JSONTEXT_BYTE_BACKSLASH = 92
constant JSONTEXT_BYTE_LBRACE = 123
constant JSONTEXT_BYTE_RBRACE = 125
constant JSONTEXT_BYTE_LBRACKET = 91
constant JSONTEXT_BYTE_RBRACKET = 93
constant JSONTEXT_BYTE_COLON = 58
constant JSONTEXT_BYTE_COMMA = 44

choice JsonTextRawValue {
    jt_raw_null,
    jt_raw_false,
    jt_raw_true,
    jt_raw_number(value: string),
    jt_raw_string(value: string, raw: Bytes),
    jt_raw_array(items: [JsonTextRawValue]),
    jt_raw_object(fields: [JsonTextRawField]),
}

record JsonTextRawField {
    name: string,
    raw_name: Bytes,
    value: JsonTextRawValue,
}

record JsonTextRawParser {
    data: Bytes,
    length: integer,
    pos: integer,
    allow_duplicate_names: boolean,
    allow_invalid_utf8: boolean,
}

function jsontext_raw_syntax_error() -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: "jsontext: invalid JSON value")
}

function jsontext_byte_at(data: Bytes, index: integer) -> integer {
    return bytes.at(data, index) & 255
}

function jsontext_raw_byte(state: JsonTextRawParser, at: integer) -> integer {
    return jsontext_byte_at(state.data, at)
}

function jsontext_raw_is_digit(b: integer) -> boolean {
    return b >= 48 and b <= 57
}

function jsontext_raw_hex_digit(b: integer) -> integer {
    if b >= 48 and b <= 57 then { return b - 48 }
    if b >= 65 and b <= 70 then { return b - 55 }
    if b >= 97 and b <= 102 then { return b - 87 }
    return -1
}

function jsontext_raw_skip_ws(mutable state: JsonTextRawParser) {
    while state.pos < state.length {
        let b = jsontext_raw_byte(state, state.pos)
        if b == 32 or b == 9 or b == 10 or b == 13 then {
            state.pos += 1
        } else {
            break
        }
    }
}

function jsontext_raw_read_hex4(mutable state: JsonTextRawParser) -> Result<integer, Error> {
    if state.pos + 4 > state.length then {
        return Result.error(problem: jsontext_raw_syntax_error())
    }
    let mutable value = 0
    let mutable index = 0
    while index < 4 {
        let digit = jsontext_raw_hex_digit(jsontext_raw_byte(state, state.pos))
        if digit < 0 then {
            return Result.error(problem: jsontext_raw_syntax_error())
        }
        value = value * 16 + digit
        state.pos += 1
        index += 1
    }
    return Result.ok(value: value)
}

function jsontext_raw_peek_hex4(state: JsonTextRawParser, at: integer) -> integer {
    if at < 0 or at + 4 > state.length then { return -1 }
    let mutable value = 0
    let mutable index = 0
    while index < 4 {
        let digit = jsontext_raw_hex_digit(jsontext_raw_byte(state, at + index))
        if digit < 0 then { return -1 }
        value = value * 16 + digit
        index += 1
    }
    return value
}

function jsontext_bytes_is_cont(b: integer) -> boolean {
    return b >= 128 and b <= 191
}

// Returns the byte width of a strict UTF-8 scalar starting at `at`, or 0 when
// the bytes do not form a valid minimal UTF-8 sequence.
function jsontext_bytes_utf8_width(data: Bytes, length: integer, at: integer) -> integer {
    if at < 0 or at >= length then { return 0 }
    let b0 = jsontext_byte_at(data, at)
    if b0 < 128 then { return 1 }
    if b0 >= 194 and b0 <= 223 then {
        if at + 1 < length and jsontext_bytes_is_cont(jsontext_byte_at(data, at + 1)) then { return 2 }
        return 0
    }
    if b0 >= 224 and b0 <= 239 then {
        if at + 2 >= length then { return 0 }
        let b1 = jsontext_byte_at(data, at + 1)
        let b2 = jsontext_byte_at(data, at + 2)
        if not jsontext_bytes_is_cont(b2) then { return 0 }
        if b0 == 224 then {
            if b1 < 160 or b1 > 191 then { return 0 }
        } else if b0 == 237 then {
            if b1 < 128 or b1 > 159 then { return 0 }
        } else if not jsontext_bytes_is_cont(b1) then {
            return 0
        }
        return 3
    }
    if b0 >= 240 and b0 <= 244 then {
        if at + 3 >= length then { return 0 }
        let b1 = jsontext_byte_at(data, at + 1)
        let b2 = jsontext_byte_at(data, at + 2)
        let b3 = jsontext_byte_at(data, at + 3)
        if not jsontext_bytes_is_cont(b2) or not jsontext_bytes_is_cont(b3) then { return 0 }
        if b0 == 240 then {
            if b1 < 144 or b1 > 191 then { return 0 }
        } else if b0 == 244 then {
            if b1 < 128 or b1 > 143 then { return 0 }
        } else if not jsontext_bytes_is_cont(b1) then {
            return 0
        }
        return 4
    }
    return 0
}

function jsontext_bytes_utf8_decode(data: Bytes, at: integer, width: integer) -> integer {
    let b0 = jsontext_byte_at(data, at)
    if width == 2 then {
        return ((b0 & 31) << 6) | (jsontext_byte_at(data, at + 1) & 63)
    }
    if width == 3 then {
        return ((b0 & 15) << 12) | ((jsontext_byte_at(data, at + 1) & 63) << 6) | (jsontext_byte_at(data, at + 2) & 63)
    }
    if width == 4 then {
        return ((b0 & 7) << 18) | ((jsontext_byte_at(data, at + 1) & 63) << 12) | ((jsontext_byte_at(data, at + 2) & 63) << 6) | (jsontext_byte_at(data, at + 3) & 63)
    }
    return b0
}

// Parses a JSON string token and returns (decoded text, raw token bytes
// including the surrounding quotes).
function jsontext_raw_parse_string(mutable state: JsonTextRawParser) -> Result<(string, Bytes), Error> {
    let start = state.pos
    if state.pos >= state.length or jsontext_raw_byte(state, state.pos) != JSONTEXT_BYTE_QUOTE then {
        return Result.error(problem: jsontext_raw_syntax_error())
    }
    state.pos += 1
    let mutable decoded = new_string_builder()
    let mutable done = false
    while not done {
        if state.pos >= state.length then {
            return Result.error(problem: jsontext_raw_syntax_error())
        }
        let b = jsontext_raw_byte(state, state.pos)
        if b == JSONTEXT_BYTE_QUOTE then {
            state.pos += 1
            done = true
        } else if b == JSONTEXT_BYTE_BACKSLASH then {
            state.pos += 1
            if state.pos >= state.length then {
                return Result.error(problem: jsontext_raw_syntax_error())
            }
            let esc = jsontext_raw_byte(state, state.pos)
            state.pos += 1
            if esc == 34 then { decoded.append_char('"') }
            else if esc == 92 then { decoded.append_char('\\') }
            else if esc == 47 then { decoded.append_char('/') }
            else if esc == 98 then { decoded.append_char(8 as character) }
            else if esc == 102 then { decoded.append_char(12 as character) }
            else if esc == 110 then { decoded.append_char('\n') }
            else if esc == 114 then { decoded.append_char('\r') }
            else if esc == 116 then { decoded.append_char('\t') }
            else if esc == 117 then {
                let first = jsontext_raw_read_hex4(state)
                when first is {
                    Result.ok(value: code) => {
                        if code >= 55296 and code <= 56319 then {
                            if state.pos + 6 <= state.length and jsontext_raw_byte(state, state.pos) == JSONTEXT_BYTE_BACKSLASH and jsontext_raw_byte(state, state.pos + 1) == 117 then {
                                let low = jsontext_raw_peek_hex4(state, state.pos + 2)
                                if low >= 56320 and low <= 57343 then {
                                    state.pos += 6
                                    let combined = 65536 + (code - 55296) * 1024 + (low - 56320)
                                    decoded.append_char(combined as character)
                                } else if state.allow_invalid_utf8 then {
                                    decoded.append("\uFFFD")
                                } else {
                                    return Result.error(problem: jsontext_raw_syntax_error())
                                }
                            } else if state.allow_invalid_utf8 then {
                                decoded.append("\uFFFD")
                            } else {
                                return Result.error(problem: jsontext_raw_syntax_error())
                            }
                        } else if code >= 56320 and code <= 57343 then {
                            if state.allow_invalid_utf8 then {
                                decoded.append("\uFFFD")
                            } else {
                                return Result.error(problem: jsontext_raw_syntax_error())
                            }
                        } else {
                            decoded.append_char(code as character)
                        }
                    }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            } else {
                return Result.error(problem: jsontext_raw_syntax_error())
            }
        } else if b < 32 then {
            return Result.error(problem: jsontext_raw_syntax_error())
        } else if b < 128 then {
            decoded.append_char(b as character)
            state.pos += 1
        } else {
            let width = jsontext_bytes_utf8_width(state.data, state.length, state.pos)
            if width > 0 then {
                let cp = jsontext_bytes_utf8_decode(state.data, state.pos, width)
                decoded.append_char(cp as character)
                state.pos += width
            } else if state.allow_invalid_utf8 then {
                decoded.append("\uFFFD")
                state.pos += 1
            } else {
                return Result.error(problem: jsontext_raw_syntax_error())
            }
        }
    }
    let raw = bytes.slice(state.data, start, state.pos)
    return Result.ok(value: (decoded.to_string(), raw))
}

function jsontext_raw_ascii_slice(data: Bytes, start: integer, end: integer) -> string {
    let mutable out = new_string_builder()
    let mutable index = start
    while index < end {
        out.append_char(jsontext_byte_at(data, index) as character)
        index += 1
    }
    return out.to_string()
}

function jsontext_raw_parse_number(mutable state: JsonTextRawParser) -> Result<string, Error> {
    let start = state.pos
    let mutable pos = state.pos
    if pos < state.length and jsontext_raw_byte(state, pos) == 45 then { pos += 1 }
    if pos >= state.length then {
        return Result.error(problem: jsontext_raw_syntax_error())
    }
    let first = jsontext_raw_byte(state, pos)
    if first == 48 then {
        pos += 1
        if pos < state.length and jsontext_raw_is_digit(jsontext_raw_byte(state, pos)) then {
            return Result.error(problem: jsontext_raw_syntax_error())
        }
    } else if first >= 49 and first <= 57 then {
        pos += 1
        while pos < state.length and jsontext_raw_is_digit(jsontext_raw_byte(state, pos)) {
            pos += 1
        }
    } else {
        return Result.error(problem: jsontext_raw_syntax_error())
    }
    if pos < state.length and jsontext_raw_byte(state, pos) == 46 then {
        pos += 1
        if pos >= state.length or not jsontext_raw_is_digit(jsontext_raw_byte(state, pos)) then {
            return Result.error(problem: jsontext_raw_syntax_error())
        }
        while pos < state.length and jsontext_raw_is_digit(jsontext_raw_byte(state, pos)) {
            pos += 1
        }
    }
    if pos < state.length and (jsontext_raw_byte(state, pos) == 101 or jsontext_raw_byte(state, pos) == 69) then {
        pos += 1
        if pos < state.length and (jsontext_raw_byte(state, pos) == 43 or jsontext_raw_byte(state, pos) == 45) then { pos += 1 }
        if pos >= state.length or not jsontext_raw_is_digit(jsontext_raw_byte(state, pos)) then {
            return Result.error(problem: jsontext_raw_syntax_error())
        }
        while pos < state.length and jsontext_raw_is_digit(jsontext_raw_byte(state, pos)) {
            pos += 1
        }
    }
    state.pos = pos
    return Result.ok(value: jsontext_raw_ascii_slice(state.data, start, pos))
}

function jsontext_raw_match_literal(state: JsonTextRawParser, literal: string) -> boolean {
    if state.pos + literal.length() > state.length then { return false }
    let mutable index = 0
    while index < literal.length() {
        if jsontext_raw_byte(state, state.pos + index) != (literal[index] as integer) then {
            return false
        }
        index += 1
    }
    return true
}

function jsontext_raw_parse_value(mutable state: JsonTextRawParser) -> Result<JsonTextRawValue, Error> {
    jsontext_raw_skip_ws(state)
    if state.pos >= state.length then {
        return Result.error(problem: jsontext_raw_syntax_error())
    }
    let b = jsontext_raw_byte(state, state.pos)
    if b == JSONTEXT_BYTE_LBRACE then {
        return jsontext_raw_parse_object(state)
    }
    if b == JSONTEXT_BYTE_LBRACKET then {
        return jsontext_raw_parse_array(state)
    }
    if b == JSONTEXT_BYTE_QUOTE then {
        when jsontext_raw_parse_string(state) is {
            Result.ok(value: pair) => {
                let (decoded, raw) = pair
                return Result.ok(value: JsonTextRawValue.jt_raw_string(value: decoded, raw: raw))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    if b == 116 then {
        if jsontext_raw_match_literal(state, "true") then {
            state.pos += 4
            return Result.ok(value: JsonTextRawValue.jt_raw_true)
        }
        return Result.error(problem: jsontext_raw_syntax_error())
    }
    if b == 102 then {
        if jsontext_raw_match_literal(state, "false") then {
            state.pos += 5
            return Result.ok(value: JsonTextRawValue.jt_raw_false)
        }
        return Result.error(problem: jsontext_raw_syntax_error())
    }
    if b == 110 then {
        if jsontext_raw_match_literal(state, "null") then {
            state.pos += 4
            return Result.ok(value: JsonTextRawValue.jt_raw_null)
        }
        return Result.error(problem: jsontext_raw_syntax_error())
    }
    if b == 45 or jsontext_raw_is_digit(b) then {
        when jsontext_raw_parse_number(state) is {
            Result.ok(value: number) => {
                return Result.ok(value: JsonTextRawValue.jt_raw_number(value: number))
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    return Result.error(problem: jsontext_raw_syntax_error())
}

function jsontext_raw_parse_array(mutable state: JsonTextRawParser) -> Result<JsonTextRawValue, Error> {
    state.pos += 1
    jsontext_raw_skip_ws(state)
    let mutable items: [JsonTextRawValue] = []
    if state.pos < state.length and jsontext_raw_byte(state, state.pos) == JSONTEXT_BYTE_RBRACKET then {
        state.pos += 1
        return Result.ok(value: JsonTextRawValue.jt_raw_array(items: items))
    }
    let mutable done = false
    while not done {
        let item = jsontext_raw_parse_value(state)
        when item is {
            Result.ok(value: value) => { items.push(value) }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        jsontext_raw_skip_ws(state)
        if state.pos >= state.length then {
            return Result.error(problem: jsontext_raw_syntax_error())
        }
        let separator = jsontext_raw_byte(state, state.pos)
        if separator == JSONTEXT_BYTE_COMMA then {
            state.pos += 1
        } else if separator == JSONTEXT_BYTE_RBRACKET then {
            state.pos += 1
            done = true
        } else {
            return Result.error(problem: jsontext_raw_syntax_error())
        }
    }
    return Result.ok(value: JsonTextRawValue.jt_raw_array(items: items))
}

function jsontext_raw_field_exists(fields: [JsonTextRawField], name: string) -> boolean {
    let mutable index = 0
    while index < fields.length() {
        if fields[index].name == name then { return true }
        index += 1
    }
    return false
}

function jsontext_raw_parse_object(mutable state: JsonTextRawParser) -> Result<JsonTextRawValue, Error> {
    state.pos += 1
    jsontext_raw_skip_ws(state)
    let mutable fields: [JsonTextRawField] = []
    if state.pos < state.length and jsontext_raw_byte(state, state.pos) == JSONTEXT_BYTE_RBRACE then {
        state.pos += 1
        return Result.ok(value: JsonTextRawValue.jt_raw_object(fields: fields))
    }
    let mutable done = false
    while not done {
        jsontext_raw_skip_ws(state)
        if state.pos >= state.length or jsontext_raw_byte(state, state.pos) != JSONTEXT_BYTE_QUOTE then {
            return Result.error(problem: jsontext_raw_syntax_error())
        }
        let key_result = jsontext_raw_parse_string(state)
        let mutable key_name = ""
        let mutable raw_name: Bytes = bytes.new()
        when key_result is {
            Result.ok(value: pair) => {
                let (decoded, raw) = pair
                key_name = decoded
                raw_name = raw
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        jsontext_raw_skip_ws(state)
        if state.pos >= state.length or jsontext_raw_byte(state, state.pos) != JSONTEXT_BYTE_COLON then {
            return Result.error(problem: jsontext_raw_syntax_error())
        }
        state.pos += 1
        jsontext_raw_skip_ws(state)
        let field_value = jsontext_raw_parse_value(state)
        let mutable parsed_value = JsonTextRawValue.jt_raw_null
        when field_value is {
            Result.ok(value: value) => { parsed_value = value }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
        if not state.allow_duplicate_names and jsontext_raw_field_exists(fields, key_name) then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: jsontext_error_duplicate_name()))
        }
        fields.push(JsonTextRawField(name: key_name, raw_name: raw_name, value: parsed_value))
        jsontext_raw_skip_ws(state)
        if state.pos >= state.length then {
            return Result.error(problem: jsontext_raw_syntax_error())
        }
        let separator = jsontext_raw_byte(state, state.pos)
        if separator == JSONTEXT_BYTE_COMMA then {
            state.pos += 1
        } else if separator == JSONTEXT_BYTE_RBRACE then {
            state.pos += 1
            done = true
        } else {
            return Result.error(problem: jsontext_raw_syntax_error())
        }
    }
    return Result.ok(value: JsonTextRawValue.jt_raw_object(fields: fields))
}

function jsontext_raw_parse(text: string, allow_duplicate_names: boolean, allow_invalid_utf8: boolean) -> Result<JsonTextRawValue, Error> {
    let data = bytes.from_string(text)
    let mutable state = JsonTextRawParser(data: data, length: bytes.length(data), pos: 0, allow_duplicate_names: allow_duplicate_names, allow_invalid_utf8: allow_invalid_utf8)
    jsontext_raw_skip_ws(state)
    if state.pos >= state.length then {
        return Result.error(problem: jsontext_raw_syntax_error())
    }
    let parsed = jsontext_raw_parse_value(state)
    when parsed is {
        Result.ok(value: value) => {
            jsontext_raw_skip_ws(state)
            if state.pos != state.length then {
                return Result.error(problem: jsontext_raw_syntax_error())
            }
            return Result.ok(value: value)
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: jsontext_raw_syntax_error())
}

function jsontext_raw_value_kind(value: JsonTextRawValue) -> integer {
    when value is {
        JsonTextRawValue.jt_raw_null => { return JSONTEXT_KIND_NULL }
        JsonTextRawValue.jt_raw_false => { return JSONTEXT_KIND_FALSE }
        JsonTextRawValue.jt_raw_true => { return JSONTEXT_KIND_TRUE }
        JsonTextRawValue.jt_raw_number(value: _) => { return JSONTEXT_KIND_NUMBER }
        JsonTextRawValue.jt_raw_string(value: _, raw: _) => { return JSONTEXT_KIND_STRING }
        JsonTextRawValue.jt_raw_array(items: _) => { return JSONTEXT_KIND_BEGIN_ARRAY }
        JsonTextRawValue.jt_raw_object(fields: _) => { return JSONTEXT_KIND_BEGIN_OBJECT }
    }
    return JSONTEXT_KIND_INVALID
}

function jsontext_append_hex4(mutable out: StringBuilder, value: integer) {
    let hex = "0123456789abcdef"
    out.append_char(hex[(value >> 12) & 15])
    out.append_char(hex[(value >> 8) & 15])
    out.append_char(hex[(value >> 4) & 15])
    out.append_char(hex[value & 15])
}

function jsontext_append_unicode_escape(mutable out: StringBuilder, code: integer) {
    if code <= 65535 then {
        out.append("\\u")
        jsontext_append_hex4(out, code)
    } else {
        let value = code - 65536
        out.append("\\u")
        jsontext_append_hex4(out, 55296 + (value >> 10))
        out.append("\\u")
        jsontext_append_hex4(out, 56320 + (value & 1023))
    }
}

function jsontext_write_decoded_string(text: string, escape_html: boolean, escape_js: boolean, ascii_only: boolean, mutable out: StringBuilder) {
    out.append_char('"')
    let mutable index = 0
    while index < text.length() {
        let ch = text[index]
        let code = ch as integer
        if ch == '"' then {
            out.append("\\\"")
        } else if ch == '\\' then {
            out.append("\\\\")
        } else if ch == '\n' then {
            out.append("\\n")
        } else if ch == '\r' then {
            out.append("\\r")
        } else if ch == '\t' then {
            out.append("\\t")
        } else if code == 8 then {
            out.append("\\b")
        } else if code == 12 then {
            out.append("\\f")
        } else if escape_html and ch == '<' then {
            out.append("\\u003c")
        } else if escape_html and ch == '>' then {
            out.append("\\u003e")
        } else if escape_html and ch == '&' then {
            out.append("\\u0026")
        } else if escape_js and code == 8232 then {
            out.append("\\u2028")
        } else if escape_js and code == 8233 then {
            out.append("\\u2029")
        } else if code < 32 then {
            jsontext_append_unicode_escape(out, code)
        } else if ascii_only and code > 127 then {
            jsontext_append_unicode_escape(out, code)
        } else {
            out.append_char(ch)
        }
        index += 1
    }
    out.append_char('"')
}

// Writes a raw JSON string token (including its quotes) preserving escape
// sequences and raw non-ASCII/invalid bytes, while still applying HTML, JS
// and ASCII-only escaping to raw characters.
function jsontext_write_raw_string(raw: Bytes, escape_html: boolean, escape_js: boolean, ascii_only: boolean, mutable out: StringBuilder) {
    let count = bytes.length(raw)
    out.append_byte(JSONTEXT_BYTE_QUOTE)
    let last = count - 1
    let mutable index = 1
    while index < last {
        let b = jsontext_byte_at(raw, index)
        if b == JSONTEXT_BYTE_BACKSLASH then {
            out.append_byte(b)
            if index + 1 < last then {
                out.append_byte(jsontext_byte_at(raw, index + 1))
                index += 2
            } else {
                index += 1
            }
        } else if escape_html and b == 60 then {
            out.append("\\u003c")
            index += 1
        } else if escape_html and b == 62 then {
            out.append("\\u003e")
            index += 1
        } else if escape_html and b == 38 then {
            out.append("\\u0026")
            index += 1
        } else if escape_js and b == 226 and index + 2 < last and jsontext_byte_at(raw, index + 1) == 128 and (jsontext_byte_at(raw, index + 2) == 168 or jsontext_byte_at(raw, index + 2) == 169) then {
            if jsontext_byte_at(raw, index + 2) == 168 then {
                out.append("\\u2028")
            } else {
                out.append("\\u2029")
            }
            index += 3
        } else if ascii_only and b >= 128 then {
            let width = jsontext_bytes_utf8_width(raw, last, index)
            if width > 0 then {
                let cp = jsontext_bytes_utf8_decode(raw, index, width)
                jsontext_append_unicode_escape(out, cp)
                index += width
            } else {
                jsontext_append_unicode_escape(out, 65533)
                index += 1
            }
        } else {
            out.append_byte(b)
            index += 1
        }
    }
    out.append_byte(JSONTEXT_BYTE_QUOTE)
}

function jsontext_sort_raw_fields(fields: [JsonTextRawField]) -> [JsonTextRawField] {
    let mutable out: [JsonTextRawField] = []
    let mutable index = 0
    while index < fields.length() {
        out.push(fields[index])
        index += 1
    }
    let mutable position = 1
    while position < out.length() {
        let current = out[position]
        let mutable cursor = position
        while cursor > 0 and jsontext_utf16_compare(current.name, out[cursor - 1].name) < 0 {
            out[cursor] = out[cursor - 1]
            cursor -= 1
        }
        out[cursor] = current
        position += 1
    }
    return out
}

function jsontext_raw_emit(
    value: JsonTextRawValue,
    depth: integer,
    multiline: boolean,
    prefix: string,
    indent: string,
    space_colon: boolean,
    space_comma: boolean,
    escape_html: boolean,
    escape_js: boolean,
    ascii_only: boolean,
    preserve_raw: boolean,
    sort_keys: boolean,
    canonicalize_ints: boolean,
    canonicalize_floats: boolean,
    mutable out: StringBuilder) {
    when value is {
        JsonTextRawValue.jt_raw_null => { out.append("null") }
        JsonTextRawValue.jt_raw_false => { out.append("false") }
        JsonTextRawValue.jt_raw_true => { out.append("true") }
        JsonTextRawValue.jt_raw_number(value: number) => {
            out.append(jsontext_format_number(number, canonicalize_ints, canonicalize_floats))
        }
        JsonTextRawValue.jt_raw_string(value: text, raw: raw) => {
            if preserve_raw then {
                jsontext_write_raw_string(raw, escape_html, escape_js, ascii_only, out)
            } else {
                jsontext_write_decoded_string(text, escape_html, escape_js, ascii_only, out)
            }
        }
        JsonTextRawValue.jt_raw_array(items: items) => {
            if items.length() == 0 then {
                out.append("[]")
            } else {
                out.append("[")
                let mutable index = 0
                while index < items.length() {
                    if index > 0 then {
                        out.append(",")
                        if space_comma then { out.append(" ") }
                    }
                    if multiline then {
                        out.append("\n")
                        jsontext_format_line(indent, prefix, depth + 1, out)
                    }
                    jsontext_raw_emit(items[index], depth + 1, multiline, prefix, indent, space_colon, space_comma, escape_html, escape_js, ascii_only, preserve_raw, sort_keys, canonicalize_ints, canonicalize_floats, out)
                    index += 1
                }
                if multiline then {
                    out.append("\n")
                    jsontext_format_line(indent, prefix, depth, out)
                }
                out.append("]")
            }
        }
        JsonTextRawValue.jt_raw_object(fields: fields) => {
            if fields.length() == 0 then {
                out.append("{{}}")
            } else {
                let mutable ordered = fields
                if sort_keys then { ordered = jsontext_sort_raw_fields(fields) }
                out.append("{{")
                let mutable index = 0
                while index < ordered.length() {
                    if index > 0 then {
                        out.append(",")
                        if space_comma then { out.append(" ") }
                    }
                    if multiline then {
                        out.append("\n")
                        jsontext_format_line(indent, prefix, depth + 1, out)
                    }
                    if preserve_raw then {
                        jsontext_write_raw_string(ordered[index].raw_name, escape_html, escape_js, ascii_only, out)
                    } else {
                        jsontext_write_decoded_string(ordered[index].name, escape_html, escape_js, ascii_only, out)
                    }
                    out.append(":")
                    if space_colon then { out.append(" ") }
                    jsontext_raw_emit(ordered[index].value, depth + 1, multiline, prefix, indent, space_colon, space_comma, escape_html, escape_js, ascii_only, preserve_raw, sort_keys, canonicalize_ints, canonicalize_floats, out)
                    index += 1
                }
                if multiline then {
                    out.append("\n")
                    jsontext_format_line(indent, prefix, depth, out)
                }
                out.append("}}")
            }
        }
    }
}

function jsontext_value_format(raw: string, options: JsonTextOptions) -> Result<JsonTextValue, Error> {
    let allow_duplicates = jsontext_has_option(options, "AllowDuplicateNames")
    let allow_invalid_utf8 = jsontext_has_option(options, "AllowInvalidUTF8")
    when jsontext_raw_parse(raw, allow_duplicates, allow_invalid_utf8) is {
        Result.ok(value: parsed) => {
            let multiline = jsontext_has_option(options, "Multiline") or options.indent.length() > 0 or options.indent_prefix.length() > 0
            let mutable indent = options.indent
            if multiline and indent.length() == 0 then { indent = "\t" }
            let space_colon = multiline or jsontext_has_option(options, "SpaceAfterColon")
            let space_comma = jsontext_has_option(options, "SpaceAfterComma")
            let escape_html = jsontext_has_option(options, "EscapeForHTML")
            let escape_js = jsontext_has_option(options, "EscapeForJS")
            let sort_keys = jsontext_has_option(options, "ReorderRawObjects")
            let canonicalize_ints = jsontext_has_option(options, "CanonicalizeRawInts")
            let canonicalize_floats = jsontext_has_option(options, "CanonicalizeRawFloats")
            let ascii_only = jsontext_has_option(options, "ASCIIOnly")
            let preserve_raw = jsontext_has_option(options, "PreserveRawStrings")
            let mutable out = new_string_builder()
            jsontext_raw_emit(parsed, 0, multiline, options.indent_prefix, indent, space_colon, space_comma, escape_html, escape_js, ascii_only, preserve_raw, sort_keys, canonicalize_ints, canonicalize_floats, out)
            return Result.ok(value: JsonTextValue(raw: out.to_string(), kind: jsontext_raw_value_kind(parsed)))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: jsontext_raw_syntax_error())
}

// --- Token reading ---

function jsontext_decode_token(state: JsonDecodeState) -> Result<JsonTextToken, Error> {
    when jsonio.next_token(state) is {
        Result.ok(value: t) => {
            let mutable kind = JSONTEXT_KIND_INVALID
            if t.kind == jsonio.TOKEN_STRING then { kind = JSONTEXT_KIND_STRING }
            else if t.kind == jsonio.TOKEN_NUMBER then { kind = JSONTEXT_KIND_NUMBER }
            else if t.kind == jsonio.TOKEN_BOOL then {
                if t.text == "true" then { kind = JSONTEXT_KIND_TRUE } else { kind = JSONTEXT_KIND_FALSE }
            } else if t.kind == jsonio.TOKEN_NULL then { kind = JSONTEXT_KIND_NULL }
            else if t.kind == jsonio.DELIM_LEFT then {
                if t.text == "{{" then { kind = JSONTEXT_KIND_BEGIN_OBJECT } else { kind = JSONTEXT_KIND_BEGIN_ARRAY }
            } else if t.kind == jsonio.DELIM_RIGHT then {
                if t.text == "}}" then { kind = JSONTEXT_KIND_END_OBJECT } else { kind = JSONTEXT_KIND_END_ARRAY }
            }
            return Result.ok(value: JsonTextToken(kind: kind, text: t.text))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function jsontext_decode_peek_kind(mutable state: JsonDecodeState) -> Result<integer, Error> {
    let saved_pos = state.pos
    let saved_offset = state.offset
    let result = jsontext_decode_token(state)
    state.pos = saved_pos
    state.offset = saved_offset
    when result is {
        Result.ok(value: t) => { return Result.ok(value: t.kind) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function jsontext_decode_input_offset(state: JsonDecodeState) -> integer {
    return state.offset
}

// ---- encoder/decoder extras (Go encoding/json/jsontext surface) ----

constant JSONTEXT_BEGIN_ARRAY = 8
constant JSONTEXT_BEGIN_OBJECT = 6
constant JSONTEXT_END_ARRAY = 9
constant JSONTEXT_END_OBJECT = 7
constant JSONTEXT_TRUE = 3
constant JSONTEXT_FALSE = 2
constant JSONTEXT_NULL = 1
constant JSONTEXT_INTERNAL = 0
constant JSONTEXT_ERROR_DUPLICATE_NAME = "jsontext: duplicate name"
constant JSONTEXT_ERROR_NON_STRING_NAME = "jsontext: non-string object name"

function jsontext_true(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_TRUE
}

function jsontext_false(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_FALSE
}

function jsontext_null(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_NULL
}

function jsontext_begin_array(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_BEGIN_ARRAY
}

function jsontext_begin_object(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_BEGIN_OBJECT
}

function jsontext_end_array(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_END_ARRAY
}

function jsontext_end_object(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_END_OBJECT
}

function jsontext_uint(kind: integer) -> boolean {
    return kind == JSONTEXT_KIND_NUMBER
}

// Rounds a binary64 value to the nearest representable binary32 value
// (round-to-nearest-even), keeping negative zero and mapping overflow to
// +/-Inf; callers that need JSON range checking inspect the result.
function jsontext_float32(value: float) -> float {
    return math.f32_from_bits(math.f32_bits_from_float(value))
}

record JsonTextEncoder {
    options: JsonTextOptions,
    out: string,
    stack: [integer],
    kinds: [integer],
    expecting_name: boolean,
    open: boolean,
    output_offset: integer,
}

record JsonTextDecoder {
    state: JsonDecodeState,
    unread: string,
    stack: [integer],
    kinds: [integer],
    raw_input: string,
}

function jsontext_new_encoder(options: JsonTextOptions = jsontext_options()) -> JsonTextEncoder {
    let mutable stack: [integer] = []
    let mutable kinds: [integer] = []
    return JsonTextEncoder(options: options, out: "", stack: stack, kinds: kinds, expecting_name: false, open: true, output_offset: 0)
}

function jsontext_encoder_options(encoder: JsonTextEncoder) -> JsonTextOptions {
    return encoder.options
}

// X strings are immutable values without spare capacity, so no mutable
// scratch buffer can be exposed; like Go's zero-length AvailableBuffer this
// returns "" and callers should build values as strings before WriteValue.
function jsontext_encoder_available_buffer(encoder: JsonTextEncoder) -> string {
    let _ = encoder
    return ""
}

function jsontext_encoder_output_offset(encoder: JsonTextEncoder) -> integer {
    return encoder.output_offset
}

function jsontext_encoder_reset(mutable encoder: JsonTextEncoder, options: JsonTextOptions = jsontext_options()) {
    encoder.options = options
    encoder.out = ""
    encoder.stack = []
    encoder.kinds = []
    encoder.expecting_name = false
    encoder.output_offset = 0
    encoder.open = true
}

function jsontext_encoder_stack_depth(encoder: JsonTextEncoder) -> integer {
    return encoder.stack.length()
}

function jsontext_encoder_stack_index(encoder: JsonTextEncoder) -> integer {
    if encoder.stack.length() == 0 then { return -1 }
    return encoder.stack[encoder.stack.length() - 1]
}

function jsontext_encoder_stack_pointer(encoder: JsonTextEncoder) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < encoder.stack.length() {
        out = out + "/" + string(encoder.stack[i])
        i += 1
    }
    return out
}

function jsontext_encoder_write_token(mutable encoder: JsonTextEncoder, token: JsonTextToken) -> Result<unit, Error> {
    let kind = token.kind
    if kind == JSONTEXT_TOKEN_KIND_INVALID then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: invalid token"))
    }
    let options = encoder.options
    let multiline = jsontext_has_option(options, "Multiline") or options.indent.length() > 0 or options.indent_prefix.length() > 0
    let mutable indent = options.indent
    if multiline and indent.length() == 0 then { indent = "\t" }
    let space_colon = multiline or jsontext_has_option(options, "SpaceAfterColon")
    let space_comma = jsontext_has_option(options, "SpaceAfterComma")
    let mutable delimiter = ""
    let depth = encoder.stack.length()
    if kind == JSONTEXT_TOKEN_KIND_END_OBJECT or kind == JSONTEXT_TOKEN_KIND_END_ARRAY then {
        if depth == 0 then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: unmatched closing token"))
        }
        let top_kind = encoder.kinds[depth - 1]
        if kind == JSONTEXT_TOKEN_KIND_END_OBJECT and top_kind != JSONTEXT_TOKEN_KIND_BEGIN_OBJECT then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: mismatched closing object"))
        }
        if kind == JSONTEXT_TOKEN_KIND_END_ARRAY and top_kind != JSONTEXT_TOKEN_KIND_BEGIN_ARRAY then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: mismatched closing array"))
        }
        if top_kind == JSONTEXT_TOKEN_KIND_BEGIN_OBJECT and not encoder.expecting_name then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: object member missing value"))
        }
        if multiline and encoder.stack[depth - 1] > 0 then {
            delimiter = "\n" + options.indent_prefix
            let mutable level = depth - 1
            while level > 0 {
                delimiter = delimiter + indent
                level -= 1
            }
        }
        let _ = encoder.stack.pop()
        let _ = encoder.kinds.pop()
        if encoder.kinds.length() > 0 then {
            encoder.expecting_name = encoder.kinds[encoder.kinds.length() - 1] == JSONTEXT_TOKEN_KIND_BEGIN_OBJECT
        } else {
            encoder.expecting_name = false
        }
    } else {
        let mutable is_value_after_colon = false
        let mutable is_name = false
        if depth > 0 then {
            let top_kind = encoder.kinds[depth - 1]
            if top_kind == JSONTEXT_TOKEN_KIND_BEGIN_OBJECT then {
                if encoder.expecting_name then {
                    if kind != JSONTEXT_TOKEN_KIND_STRING then {
                        return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: non-string object name"))
                    }
                    is_name = true
                    if encoder.stack[depth - 1] > 0 then {
                        delimiter = ","
                        if space_comma then { delimiter = delimiter + " " }
                    }
                } else {
                    is_value_after_colon = true
                    delimiter = ":"
                    if space_colon then { delimiter = delimiter + " " }
                }
            } else {
                if encoder.stack[depth - 1] > 0 then {
                    delimiter = ","
                    if space_comma then { delimiter = delimiter + " " }
                }
            }
        }
        if depth > 0 and multiline and not is_value_after_colon then {
            delimiter = delimiter + "\n" + options.indent_prefix
            let mutable level = depth
            while level > 0 {
                delimiter = delimiter + indent
                level -= 1
            }
        }
        if depth > 0 then {
            encoder.stack[depth - 1] = encoder.stack[depth - 1] + 1
            if encoder.kinds[depth - 1] == JSONTEXT_TOKEN_KIND_BEGIN_OBJECT then {
                if is_name then {
                    encoder.expecting_name = false
                } else if is_value_after_colon then {
                    encoder.expecting_name = true
                }
            }
        }
        if kind == JSONTEXT_TOKEN_KIND_BEGIN_OBJECT or kind == JSONTEXT_TOKEN_KIND_BEGIN_ARRAY then {
            encoder.stack.push(0)
            encoder.kinds.push(kind)
            encoder.expecting_name = kind == JSONTEXT_TOKEN_KIND_BEGIN_OBJECT
        }
    }
    let appended = delimiter + token.text
    encoder.out = encoder.out + appended
    encoder.output_offset = encoder.output_offset + appended.length()
    return Result.ok(value: ())
}

function jsontext_encoder_write_value(mutable encoder: JsonTextEncoder, value: JsonTextValue) -> Result<unit, Error> {
    let options = encoder.options
    let multiline = jsontext_has_option(options, "Multiline") or options.indent.length() > 0 or options.indent_prefix.length() > 0
    let mutable indent = options.indent
    if multiline and indent.length() == 0 then { indent = "\t" }
    let space_colon = multiline or jsontext_has_option(options, "SpaceAfterColon")
    let space_comma = jsontext_has_option(options, "SpaceAfterComma")
    let mutable delimiter = ""
    let depth = encoder.stack.length()
    if depth > 0 then {
        let top_kind = encoder.kinds[depth - 1]
        if top_kind == JSONTEXT_TOKEN_KIND_BEGIN_OBJECT then {
            if encoder.expecting_name then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: object member name expected"))
            }
            delimiter = ":"
            if space_colon then { delimiter = delimiter + " " }
        } else {
            if encoder.stack[depth - 1] > 0 then {
                delimiter = ","
                if space_comma then { delimiter = delimiter + " " }
            }
            if multiline then {
                delimiter = delimiter + "\n" + options.indent_prefix
                let mutable level = depth
                while level > 0 {
                    delimiter = delimiter + indent
                    level -= 1
                }
            }
        }
        encoder.stack[depth - 1] = encoder.stack[depth - 1] + 1
        if top_kind == JSONTEXT_TOKEN_KIND_BEGIN_OBJECT then {
            encoder.expecting_name = true
        }
    }
    let appended = delimiter + value.raw
    encoder.out = encoder.out + appended
    encoder.output_offset = encoder.output_offset + appended.length()
    return Result.ok(value: ())
}

function jsontext_encoder_string(encoder: JsonTextEncoder) -> string {
    return encoder.out
}

function jsontext_new_token_decoder(text: string) -> JsonTextDecoder {
    let mutable stack: [integer] = []
    let mutable kinds: [integer] = []
    return JsonTextDecoder(state: jsonio.new_decode_state(text), unread: "", stack: stack, kinds: kinds, raw_input: text)
}

function jsontext_decoder_reset(mutable decoder: JsonTextDecoder, text: string) {
    decoder.state = jsonio.new_decode_state(text)
    decoder.unread = ""
    decoder.stack = []
    decoder.kinds = []
    decoder.raw_input = text
}

function jsontext_decoder_unread_buffer(decoder: JsonTextDecoder) -> string {
    let state = decoder.state
    if state.pos >= state.length then { return "" }
    return state.text[from state.pos until state.length]
}

// Decoder-bound token read: like jsontext_decode_token this consumes the next
// JSON token from decoder.state, and additionally maintains decoder.stack as
// per-level token counts (each object name and value counts separately) so
// decoder_stack_depth/decoder_stack_index reflect consumed tokens.
function jsontext_decoder_read_token(mutable decoder: JsonTextDecoder) -> Result<JsonTextToken, Error> {
    let result = jsontext_decode_token(decoder.state)
    when result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: token) => {
            let kind = token.kind
            if kind == JSONTEXT_TOKEN_KIND_INVALID then {
                return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: invalid token"))
            }
            let depth = decoder.stack.length()
            if kind == JSONTEXT_TOKEN_KIND_END_OBJECT or kind == JSONTEXT_TOKEN_KIND_END_ARRAY then {
                if depth == 0 then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: unmatched closing token"))
                }
                let top_kind = decoder.kinds[depth - 1]
                if kind == JSONTEXT_TOKEN_KIND_END_OBJECT and top_kind != JSONTEXT_TOKEN_KIND_BEGIN_OBJECT then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: mismatched closing object"))
                }
                if kind == JSONTEXT_TOKEN_KIND_END_ARRAY and top_kind != JSONTEXT_TOKEN_KIND_BEGIN_ARRAY then {
                    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: mismatched closing array"))
                }
                let _ = decoder.stack.pop()
                let _ = decoder.kinds.pop()
            } else {
                if depth > 0 then {
                    decoder.stack[depth - 1] = decoder.stack[depth - 1] + 1
                }
                if kind == JSONTEXT_TOKEN_KIND_BEGIN_OBJECT or kind == JSONTEXT_TOKEN_KIND_BEGIN_ARRAY then {
                    decoder.stack.push(0)
                    decoder.kinds.push(kind)
                }
            }
            return Result.ok(value: token)
        }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: invalid token"))
}

function jsontext_decoder_skip_value(mutable decoder: JsonTextDecoder) -> Result<unit, Error> {
    let first = jsontext_decoder_read_token(decoder)
    when first is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: token) => {
            let kind = token.kind
            if kind == JSONTEXT_TOKEN_KIND_BEGIN_OBJECT or kind == JSONTEXT_TOKEN_KIND_BEGIN_ARRAY then {
                let target = kind
                let mutable close_kind = JSONTEXT_TOKEN_KIND_END_ARRAY
                if target == JSONTEXT_TOKEN_KIND_BEGIN_OBJECT then { close_kind = JSONTEXT_TOKEN_KIND_END_OBJECT }
                let mutable depth = 1
                while depth > 0 {
                    let next = jsontext_decoder_read_token(decoder)
                    when next is {
                        Result.error(problem: e) => { return Result.error(problem: e) }
                        Result.ok(value: inner) => {
                            if inner.kind == target then { depth += 1 }
                            else if inner.kind == close_kind then { depth -= 1 }
                        }
                    }
                }
            }
            return Result.ok(value: ())
        }
    }
    return Result.error(problem: errors.new(kind: ErrorKind.invalid_data, message: "jsontext: invalid token"))
}

function jsontext_decoder_stack_depth(decoder: JsonTextDecoder) -> integer {
    return decoder.stack.length()
}

function jsontext_decoder_stack_index(decoder: JsonTextDecoder) -> integer {
    if decoder.stack.length() == 0 then { return -1 }
    return decoder.stack[decoder.stack.length() - 1]
}

function jsontext_decoder_stack_pointer(decoder: JsonTextDecoder) -> string {
    let mutable out = ""
    let mutable i = 0
    while i < decoder.stack.length() {
        out = out + "/" + string(decoder.stack[i])
        i += 1
    }
    return out
}

function jsontext_syntactic_error_unwrap(problem: JsonTextSyntacticError) -> Error {
    return errors.new(kind: ErrorKind.invalid_data, message: problem.message)
}

function jsontext_value_marshal_json(value: JsonTextValue) -> string {
    return value.raw
}

function jsontext_value_unmarshal_json(raw: string) -> Result<JsonTextValue, Error> {
    return jsontext_value(raw)
}
