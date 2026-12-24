// X standard library: Zig C-translation builtins and helpers (module zigct)
//
// Pure-X implementations of the C builtin functions and translation helpers
// used by std.zig.c_translation: integer/float math wrappers, bit operations,
// overflow checks, memory/string primitives, and C literal suffix helpers.

module zigct

import bits
import bytes
import format
import limits
import math
import strings

record CTranslationBuiltins {
    count: integer
}

record CTranslationHelpers {
    count: integer
}

alias ArithmeticConversion = string

constant ZIGCT_INT_MAX = 9223372036854775807
constant ZIGCT_INT_MIN = -9223372036854775807 - 1

function zigct_builtins() -> CTranslationBuiltins { return CTranslationBuiltins(count: 64) }
function zigct_helpers() -> CTranslationHelpers { return CTranslationHelpers(count: 18) }

function zigct_abs(value: integer) -> integer {
    if value == ZIGCT_INT_MIN then { return value }
    if value < 0 then { return -value }
    return value
}
function zigct_labs(value: integer) -> integer { return zigct_abs(value) }
function zigct_llabs(value: integer) -> integer { return zigct_abs(value) }

function zigct_add_overflow(a: integer, b: integer) -> (boolean, integer) {
    if b > 0 and a > ZIGCT_INT_MAX - b then {
        let delta = a - (ZIGCT_INT_MAX - b)
        return (true, ZIGCT_INT_MIN + delta - 1)
    }
    if b < 0 and a < ZIGCT_INT_MIN - b then {
        let delta = (ZIGCT_INT_MIN - b) - a
        return (true, ZIGCT_INT_MAX - delta + 1)
    }
    return (false, a + b)
}
function zigct_sub_overflow(a: integer, b: integer) -> (boolean, integer) {
    if b < 0 and a > ZIGCT_INT_MAX + b then {
        let delta = a - (ZIGCT_INT_MAX + b)
        return (true, ZIGCT_INT_MIN + delta - 1)
    }
    if b > 0 and a < ZIGCT_INT_MIN + b then {
        let delta = (ZIGCT_INT_MIN + b) - a
        return (true, ZIGCT_INT_MAX - delta + 1)
    }
    return (false, a - b)
}
function zigct_mul_overflow(a: integer, b: integer) -> (boolean, integer) {
    if a == 0 or b == 0 then { return (false, 0) }
    if (a == -1 and b == ZIGCT_INT_MIN) or (b == -1 and a == ZIGCT_INT_MIN) then {
        return (true, ZIGCT_INT_MIN)
    }
    let product = math.wrapping_mul(a, b)
    if product / a != b then { return (true, product) }
    return (false, product)
}

function zigct_assume(condition: boolean) -> boolean { return condition }
function zigct_expect(condition: boolean) -> boolean { return condition }
function zigct_constant_p(value: integer) -> boolean {
    let runtime_value = value
    if runtime_value < ZIGCT_INT_MIN or runtime_value > ZIGCT_INT_MAX then { return false }
    return true
}

function zigct_bswap16(value: integer) -> integer {
    return ((value & 0xFF) << 8) | ((value >> 8) & 0xFF)
}
function zigct_bswap32(value: integer) -> integer {
    return ((value & 0xFF) << 24) | ((value & 0xFF00) << 8) | ((value >> 8) & 0xFF00) | ((value >> 24) & 0xFF)
}
function zigct_bswap64(value: integer) -> integer {
    let mutable out = 0
    let mutable i = 0
    while i < 8 {
        out = out * 256 + ((value >> (i * 8)) & 0xFF)
        i = i + 1
    }
    return out
}

function zigct_ceil(value: float) -> float { return math.ceil(value) }
function zigct_ceilf(value: float) -> float { return math.ceil(value) }
function zigct_floor(value: float) -> float { return math.floor(value) }
function zigct_floorf(value: float) -> float { return math.floor(value) }
function zigct_round(value: float) -> float { return math.round(value) }
function zigct_roundf(value: float) -> float { return math.round(value) }
function zigct_trunc(value: float) -> float { return math.trunc(value) }
function zigct_truncf(value: float) -> float { return math.trunc(value) }
function zigct_fabs(value: float) -> float { return math.abs(value) }
function zigct_fabsf(value: float) -> float { return math.abs(value) }
function zigct_sqrt(value: float) -> float { return math.sqrt(value) }
function zigct_sqrtf(value: float) -> float { return math.sqrt(value) }
function zigct_sin(value: float) -> float { return math.sin(value) }
function zigct_sinf(value: float) -> float { return math.sin(value) }
function zigct_cos(value: float) -> float { return math.cos(value) }
function zigct_cosf(value: float) -> float { return math.cos(value) }
function zigct_exp(value: float) -> float { return math.exp(value) }
function zigct_expf(value: float) -> float { return math.exp(value) }
function zigct_exp2(value: float) -> float { return math.exp2(value) }
function zigct_exp2f(value: float) -> float { return math.exp2(value) }
function zigct_log(value: float) -> float { return math.log(value) }
function zigct_logf(value: float) -> float { return math.log(value) }
function zigct_log2(value: float) -> float { return math.log2(value) }
function zigct_log2f(value: float) -> float { return math.log2(value) }
function zigct_log10(value: float) -> float { return math.log10(value) }
function zigct_log10f(value: float) -> float { return math.log10(value) }

function zigct_clz(value: integer) -> integer { return bits.leading_zeros(value) }
function zigct_ctz(value: integer) -> integer { return bits.trailing_zeros(value) }
function zigct_popcount(value: integer) -> integer { return bits.count_ones(value) }
function zigct_elementwise_clzg(values: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < values.length() { out.push(bits.leading_zeros(values[i])); i = i + 1 }
    return out
}
function zigct_elementwise_ctzg(values: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < values.length() { out.push(bits.trailing_zeros(values[i])); i = i + 1 }
    return out
}
function zigct_elementwise_fshl(a: [integer], b: [integer], shift: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() and i < shift.length() {
        let count = shift[i] % 64
        let mutable v = a[i]
        if count != 0 then { v = (a[i] << count) | (b[i] >> (64 - count)) }
        out.push(v)
        i = i + 1
    }
    return out
}
function zigct_elementwise_fshr(a: [integer], b: [integer], shift: [integer]) -> [integer] {
    let mutable out: [integer] = []
    let mutable i = 0
    while i < a.length() and i < b.length() and i < shift.length() {
        let count = shift[i] % 64
        let mutable v = b[i]
        if count != 0 then { v = (b[i] >> count) | (a[i] << (64 - count)) }
        out.push(v)
        i = i + 1
    }
    return out
}

function zigct_isinf(value: float) -> boolean { return math.is_infinite(value) }
function zigct_isinf_sign(value: float) -> integer {
    if not math.is_infinite(value) then { return 0 }
    if math.signbit(value) then { return -1 }
    return 1
}
function zigct_isnan(value: float) -> boolean { return math.is_nan(value) }
function zigct_signbit(value: float) -> boolean { return math.signbit(value) }
function zigct_signbitf(value: float) -> boolean { return math.signbit(value) }
function zigct_huge_valf() -> float { return math.inf(1) }
function zigct_inff() -> float { return math.inf(1) }
function zigct_nanf() -> float { return math.nan() }

function zigct_memcpy(destination: Bytes, source: Bytes) -> Bytes {
    let mutable count = source.length()
    if count > destination.length() then { count = destination.length() }
    let mutable i = 0
    while i < count {
        let byte_value = bytes.get(source, i)
        when byte_value is {
            Option.some(value: b) => { bytes.set(destination, i, b) }
            Option.none => { }
        }
        i = i + 1
    }
    return destination
}
function zigct_memcpy_chk(destination: Bytes, source: Bytes, destination_size: integer) -> Bytes {
    if source.length() > destination_size then { return destination }
    return zigct_memcpy(destination, source)
}
function zigct_memset(destination: Bytes, value: integer, count: integer) -> Bytes {
    let mutable n = count
    if n > destination.length() then { n = destination.length() }
    if n < 0 then { n = 0 }
    let byte_value = value & 255
    let mutable i = 0
    while i < n { bytes.set(destination, i, byte_value); i = i + 1 }
    return destination
}
function zigct_memset_chk(destination: Bytes, value: integer, count: integer, destination_size: integer) -> Bytes {
    if count > destination_size then { return destination }
    return zigct_memset(destination, value, count)
}
function zigct_strcmp(a: string, b: string) -> integer { return strings.compare(a, b) }
function zigct_strlen(text: string) -> integer { return text.length() }
function zigct_object_size(known_object_size: integer) -> integer { return known_object_size }

function zigct_has_builtin(name: string) -> boolean {
    return zigct_builtin_at(name)
}

function zigct_builtin_at(name: string) -> boolean {
    if name == "abs" or name == "labs" or name == "llabs" then { return true }
    if name == "add_overflow" or name == "sub_overflow" or name == "mul_overflow" then { return true }
    if name == "assume" or name == "expect" or name == "constant_p" then { return true }
    if name == "bswap16" or name == "bswap32" or name == "bswap64" then { return true }
    if name == "ceil" or name == "ceilf" or name == "floor" or name == "floorf" then { return true }
    if name == "round" or name == "roundf" or name == "trunc" or name == "truncf" then { return true }
    if name == "fabs" or name == "fabsf" or name == "sqrt" or name == "sqrtf" then { return true }
    if name == "sin" or name == "sinf" or name == "cos" or name == "cosf" then { return true }
    if name == "exp" or name == "expf" or name == "exp2" or name == "exp2f" then { return true }
    if name == "log" or name == "logf" or name == "log2" or name == "log2f" or name == "log10" or name == "log10f" then { return true }
    if name == "clz" or name == "ctz" or name == "popcount" then { return true }
    if name == "elementwise_clzg" or name == "elementwise_ctzg" or name == "elementwise_fshl" or name == "elementwise_fshr" then { return true }
    if name == "isinf" or name == "isinf_sign" or name == "isnan" or name == "signbit" or name == "signbitf" then { return true }
    if name == "huge_valf" or name == "inff" or name == "nanf" then { return true }
    if name == "memcpy" or name == "memcpy_chk" or name == "memset" or name == "memset_chk" then { return true }
    if name == "strlen" or name == "strcmp" or name == "object_size" or name == "shuffle_vector_index" then { return true }
    if name == "div" or name == "rem" or name == "signed_remainder" then { return true }
    return false
}

function zigct_cast(value: integer) -> integer { return value }
function zigct_div(a: integer, b: integer) -> integer { return a / b }
function zigct_rem(a: integer, b: integer) -> integer { return a % b }
function zigct_signed_remainder(a: integer, b: integer) -> integer { return a % b }
function zigct_promote_int_literal(value: integer) -> integer { return value }
function zigct_sizeof(value: integer) -> integer { return 8 }
function zigct_shuffle_vector_index(index: integer, length: integer) -> integer {
    if index < 0 then { return -1 }
    if length <= 0 then { return index }
    if index < length then { return index }
    let b_index = index - length
    return -(b_index + 1)
}
function zigct_cast_or_call(value: string) -> string { return value }
function zigct_discard(value: string) -> string { return value }
function zigct_wl_container_of(pointer: string) -> string { return pointer }
function zigct_flexible_array_type(name: string) -> string { return name + "[0]" }
function zigct_f_suffix() -> string { return "f" }
function zigct_l_suffix() -> string { return "L" }
function zigct_ul_suffix() -> string { return "UL" }
function zigct_ll_suffix() -> string { return "LL" }
function zigct_ull_suffix() -> string { return "ULL" }
function zigct_u_suffix() -> string { return "U" }
