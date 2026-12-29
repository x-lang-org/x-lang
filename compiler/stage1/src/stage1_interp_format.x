// X stage1 pure-X XIR interpreter: value formatting, type tests, conversions,
// operators, indexing, slicing and iteration support (module
// stage1_interp_format)
//
// Implements the runtime-observable semantics of `compiler/lib/runtime_source.ml`
// (`x_format_value`, `x_to_string_val`, `x_equal_val`, `x_compare_vals`,
// `x_is_type`, `x_convert`, arithmetic/bitwise/comparison slow paths,
// `x_index_get`/`x_index_set`, `x_slice_get`, `x_builtin_length`, `x_in_op`)
// over interpreter values: native X scalars (integer, float, boolean,
// character, string, unit, none) and `InterpRef` heap objects managed by
// `stage1_interp_heap.x`.
//
// Every failing operation raises the non-catchable `InterpSig.sig_trap`
// signal with the exact runtime panic message, mirroring `x_panic` (the C
// runtime prints "X runtime error: <message>" and exits 1).  Interpreted
// program `throw`/`try`/`catch` is handled by the evaluator through XIR
// i_throw / i_get_thrown / i_clear_throw and never uses host exceptions.
//
// Public API (qualified as stage1_interp_format.<name>):
//   value_to_string(state, v) -> string          // runtime x_format_value
//   value_to_string_val(state, v) -> string      // x_to_string_val
//   is_type(state, v, ty) -> boolean             // x_is_type
//   as_type(state, v, ty) -> any                 // x_convert
//   unary(state, op, a) -> any                   // x_neg/x_pos/x_not/x_bitnot
//   binary(state, op, a, b) -> any               // x_add..x_shr/x_in_op/x_bool_and/or
//   equal_value(state, a, b) -> boolean          // x_equal_val
//   compare_values(state, a, b) -> integer       // x_compare_vals
//   contains_op(state, left, right) -> boolean   // x_in_op
//   length_of(state, v) -> integer               // x_builtin_length
//   index_get(state, obj, index) -> any          // x_index_get
//   index_set(state, obj, index, value) -> unit  // x_index_set
//   slice_get(state, obj, start, stop, stop_kind) -> any
//   i64_parse_text(text) -> (boolean, integer)
//   parse_float_text(text) -> (boolean, float)
//   parse_integer_builtin(text) -> integer       // panics like x_builtin
//   character_of_code(state, code) -> any        // validated integer -> char

module stage1_interp_format

import errors
import stage1_interp_heap
import stage1_xir

// ---------------------------------------------------------------- small type predicates on raw any

function stage1_interp_format_is_integer(v: any) -> boolean {
    if v is integer then { return true }
    return false
}

function stage1_interp_format_is_float(v: any) -> boolean {
    if v is float then { return true }
    return false
}

function stage1_interp_format_is_boolean(v: any) -> boolean {
    if v is boolean then { return true }
    return false
}

function stage1_interp_format_is_character(v: any) -> boolean {
    if v is character then { return true }
    return false
}

function stage1_interp_format_is_string(v: any) -> boolean {
    if v is string then { return true }
    return false
}

function stage1_interp_format_is_unit(v: any) -> boolean {
    if v is () then { return true }
    return false
}

function stage1_interp_format_is_none(v: any) -> boolean {
    if v == none then { return true }
    return false
}

function stage1_interp_format_is_ref(v: any) -> boolean {
    if v is InterpRef then { return true }
    return false
}

function stage1_interp_format_ref_kind(st: Stage1XrtInterpState, v: any) -> integer {
    if v is InterpRef then {
        let h = (v as InterpRef).h
        if h >= 0 and h < st.st_objs.length() then {
            return st.st_objs[h].o_kind
        }
    }
    return 0
}

// ---------------------------------------------------------------- integer text helpers

// Parses a signed decimal integer like C strtoll(s, &end, 10) with the
// runtime's x_parse_int64 acceptance rule: optional leading ASCII whitespace
// (space, \t, \n, \v, \f, \r), optional '+'/'-', one or more digits, and
// nothing else after the digits.  Returns (ok, value); out-of-range fails.
function stage1_interp_format_i64_parse_text(text: string) -> (boolean, integer) {
    let n = text.length()
    let mutable i = 0
    while i < n {
        let c = text[i] as integer
        if c == 32 or c == 9 or c == 10 or c == 11 or c == 12 or c == 13 then {
            i += 1
        } else {
            break
        }
    }
    let mutable neg = false
    if i < n then {
        let sign = text[i] as integer
        if sign == 45 then {
            neg = true
            i += 1
        } else if sign == 43 then {
            i += 1
        }
    }
    let mutable digits = 0
    let mutable acc = 0
    let mutable overflow = false
    let floor_div = -922337203685477580
    while i < n and not overflow {
        let ch = text[i] as integer
        if ch < 48 or ch > 57 then {
            return (false, 0)
        }
        let digit = ch - 48
        if acc < floor_div then {
            overflow = true
        } else if acc == floor_div and digit > 8 then {
            overflow = true
        } else {
            acc = acc * 10 - digit
            digits += 1
        }
        i += 1
    }
    if overflow or digits == 0 then {
        return (false, 0)
    }
    if neg then {
        return (true, acc)
    }
    if acc == (-9223372036854775807 - 1) then {
        return (false, 0)
    }
    return (true, -acc)
}

// Strict decimal float text accepted by the runtime's `_runtime_parse_float`
// (plus the strtod special words inf/infinity/nan, which C strtod accepts).
// Returns (ok, value).  Used only for the dynamic `string as float` conversion.
function stage1_interp_format_parse_float_text(text: string) -> (boolean, float) {
    let n = text.length()
    let mutable i = 0
    while i < n {
        let c = text[i] as integer
        if c == 32 or c == 9 or c == 10 or c == 11 or c == 12 or c == 13 then {
            i += 1
        } else {
            break
        }
    }
    if i >= n then {
        return (false, 0.0)
    }
    let trimmed = text[from i]
    let lower = trimmed
    let first = trimmed[0] as integer
    // Special words (ASCII, case-insensitive).
    let mutable word = ""
    let mutable wi = 0
    let ln = trimmed.length()
    while wi < ln {
        let c = trimmed[wi] as integer
        if c >= 65 and c <= 90 then {
            word = word + ((c + 32) as character)
        } else {
            word = word + (c as character)
        }
        wi += 1
    }
    if word == "inf" or word == "+inf" or word == "infinity" or word == "+infinity" then {
        return (true, 1.0 / 0.0)
    }
    if word == "-inf" or word == "-infinity" then {
        return (true, 0.0 - 1.0 / 0.0)
    }
    if word == "nan" or word == "+nan" or word == "-nan" then {
        return (true, 0.0 / 0.0)
    }
    let r: any = _runtime_parse_float(trimmed)
    let (status, value) = r
    let stt = status as integer
    if stt == 0 then {
        return (true, value as float)
    }
    return (false, 0.0)
}

// ---------------------------------------------------------------- character helper

function stage1_interp_format_character_of_code(code: integer) -> any {
    if code < 0 or code > 1114111 or (code >= 55296 and code <= 57343) then {
        stage1_interp_heap_panic("integer is not a valid character code")
    }
    let ch: character = code as character
    return ch
}

// ---------------------------------------------------------------- formatting

function stage1_interp_format_value_to_string(st: Stage1XrtInterpState, v: any) -> string {
    if v is InterpRef then {
        return stage1_interp_format_format_obj(st, (v as InterpRef).h)
    }
    return string(v)
}

function stage1_interp_format_value_to_string_val(st: Stage1XrtInterpState, v: any) -> string {
    if v is string then {
        return v as string
    }
    return stage1_interp_format_value_to_string(st, v)
}

function stage1_interp_format_format_obj(st: Stage1XrtInterpState, h: integer) -> string {
    let obj = st.st_objs[h]
    let kind = obj.o_kind
    if kind == STAGE1_INTERP_KIND_LIST then {
        let mutable out = new_string_builder()
        out.append_char('[')
        let mutable i = 0
        while i < obj.o_fields.length() {
            if i > 0 then {
                out.append(", ")
            }
            out.append(stage1_interp_format_value_to_string(st, obj.o_fields[i]))
            i += 1
        }
        out.append_char(']')
        return out.to_string()
    }
    if kind == STAGE1_INTERP_KIND_MAP then {
        let mutable out = new_string_builder()
        out.append_char('{')
        let xs = obj.o_fields
        let mutable i = 0
        while i + 1 < xs.length() {
            if i > 0 then {
                out.append(", ")
            }
            out.append(stage1_interp_format_value_to_string(st, xs[i]))
            out.append(": ")
            out.append(stage1_interp_format_value_to_string(st, xs[i + 1]))
            i += 2
        }
        out.append_char('}')
        return out.to_string()
    }
    if kind == STAGE1_INTERP_KIND_TUPLE then {
        let mutable out = new_string_builder()
        out.append_char('(')
        let mutable i = 0
        while i < obj.o_fields.length() {
            if i > 0 then {
                out.append(", ")
            }
            out.append(stage1_interp_format_value_to_string(st, obj.o_fields[i]))
            i += 1
        }
        out.append_char(')')
        return out.to_string()
    }
    if kind == STAGE1_INTERP_KIND_RECORD then {
        let mutable out = new_string_builder()
        out.append(obj.o_name)
        out.append_char('(')
        let mutable i = 0
        while i < obj.o_fields.length() {
            if i > 0 then {
                out.append(", ")
            }
            out.append(stage1_interp_format_value_to_string(st, obj.o_fields[i]))
            i += 1
        }
        out.append_char(')')
        return out.to_string()
    }
    if kind == STAGE1_INTERP_KIND_CHOICE then {
        let mutable out = new_string_builder()
        out.append(obj.o_name)
        out.append_char('.')
        out.append(obj.o_any as string)
        out.append_char('(')
        let mutable i = 0
        while i < obj.o_fields.length() {
            if i > 0 then {
                out.append(", ")
            }
            out.append(stage1_interp_format_value_to_string(st, obj.o_fields[i]))
            i += 1
        }
        out.append_char(')')
        return out.to_string()
    }
    if kind == STAGE1_INTERP_KIND_CLOSURE then {
        return "<function>"
    }
    if kind == STAGE1_INTERP_KIND_BOX or kind == STAGE1_INTERP_KIND_CELL then {
        return "<box>"
    }
    if kind == STAGE1_INTERP_KIND_CHANNEL then {
        return "<channel>"
    }
    if kind == STAGE1_INTERP_KIND_TASKGROUP then {
        return "<task group>"
    }
    if kind == STAGE1_INTERP_KIND_RANGE then {
        let mutable out = new_string_builder()
        out.append(stage1_interp_format_value_to_string(st, obj.o_fields[0]))
        if obj.o_aux == 1 then {
            out.append(" through ")
        } else {
            out.append(" until ")
        }
        out.append(stage1_interp_format_value_to_string(st, obj.o_fields[1]))
        return out.to_string()
    }
    if kind == STAGE1_INTERP_KIND_BUILDER then {
        let sb: any = obj.o_any
        let text: string = sb.to_string()
        return text
    }
    if kind == STAGE1_INTERP_KIND_BYTES then {
        let n = _runtime_bytes_length(obj.o_any)
        return "bytes(" + string(n) + ")"
    }
    return "<object>"
}

// ---------------------------------------------------------------- type tests

function stage1_interp_format_is_type(st: Stage1XrtInterpState, v: any, ty: Stage1XirTypetest) -> boolean {
    when ty is {
        Stage1XirTypetest.tt_integer => { return stage1_interp_format_is_integer(v) }
        Stage1XirTypetest.tt_float => { return stage1_interp_format_is_float(v) }
        Stage1XirTypetest.tt_boolean => { return stage1_interp_format_is_boolean(v) }
        Stage1XirTypetest.tt_character => { return stage1_interp_format_is_character(v) }
        Stage1XirTypetest.tt_string => { return stage1_interp_format_is_string(v) }
        Stage1XirTypetest.tt_unit => { return stage1_interp_format_is_unit(v) }
        Stage1XirTypetest.tt_none => { return stage1_interp_format_is_none(v) }
        Stage1XirTypetest.tt_list => { return stage1_interp_format_ref_kind(st, v) == STAGE1_INTERP_KIND_LIST }
        Stage1XirTypetest.tt_map => { return stage1_interp_format_ref_kind(st, v) == STAGE1_INTERP_KIND_MAP }
        Stage1XirTypetest.tt_record(id: rid) => {
            if stage1_interp_format_ref_kind(st, v) == STAGE1_INTERP_KIND_RECORD then {
                return st.st_objs[(v as InterpRef).h].o_aux == rid
            }
            return false
        }
        Stage1XirTypetest.tt_choice(id: cid) => {
            if stage1_interp_format_ref_kind(st, v) == STAGE1_INTERP_KIND_CHOICE then {
                return st.st_objs[(v as InterpRef).h].o_aux == cid
            }
            return false
        }
        Stage1XirTypetest.tt_tuple => { return stage1_interp_format_ref_kind(st, v) == STAGE1_INTERP_KIND_TUPLE }
        Stage1XirTypetest.tt_any => { return true }
    }
    return false
}

// ---------------------------------------------------------------- conversions (x_convert)

function stage1_interp_format_convert_integer(st: Stage1XrtInterpState, v: any) -> any {
    if v is integer then {
        return v
    }
    if v is float then {
        let d: float = v as float
        if d >= -9223372036854775808.0 and d < 9223372036854775808.0 then {
            let i: integer = d as integer
            return i
        }
        stage1_interp_heap_panic("float cannot be converted to integer: out of range")
    }
    if v is character then {
        let c: character = v as character
        let code: integer = c as integer
        return code
    }
    if v is string then {
        let r = stage1_interp_format_i64_parse_text(v as string)
        let (ok, n) = r
        if ok then {
            return n
        }
        stage1_interp_heap_panic("string cannot be converted to integer")
    }
    stage1_interp_heap_panic("value cannot be converted to integer")
    return 0
}

function stage1_interp_format_convert_float(st: Stage1XrtInterpState, v: any) -> any {
    if v is float then {
        return v
    }
    if v is integer then {
        let i: integer = v as integer
        let f: float = i as float
        return f
    }
    if v is string then {
        let r = stage1_interp_format_parse_float_text(v as string)
        let (ok, f) = r
        if ok then {
            return f
        }
        stage1_interp_heap_panic("string cannot be converted to float")
    }
    stage1_interp_heap_panic("value cannot be converted to float")
    return 0.0
}

function stage1_interp_format_convert_character(st: Stage1XrtInterpState, v: any) -> any {
    if v is character then {
        return v
    }
    if v is integer then {
        let i: integer = v as integer
        if i < 0 or i > 1114111 or (i >= 55296 and i <= 57343) then {
            stage1_interp_heap_panic("integer is not a valid character code")
        }
        let ch: character = i as character
        return ch
    }
    if v is string then {
        let s: string = v as string
        if s.length() == 0 then {
            stage1_interp_heap_panic("empty string cannot be converted to character")
        }
        let ch = s[0]
        return ch
    }
    stage1_interp_heap_panic("value cannot be converted to character")
    return ' '
}

function stage1_interp_format_as_type(st: Stage1XrtInterpState, v: any, ty: Stage1XirTypetest) -> any {
    when ty is {
        Stage1XirTypetest.tt_integer => { return stage1_interp_format_convert_integer(st, v) }
        Stage1XirTypetest.tt_float => { return stage1_interp_format_convert_float(st, v) }
        Stage1XirTypetest.tt_boolean => {
            if stage1_interp_format_is_boolean(v) then { return v }
            stage1_interp_heap_panic("value cannot be converted to boolean")
        }
        Stage1XirTypetest.tt_character => { return stage1_interp_format_convert_character(st, v) }
        Stage1XirTypetest.tt_string => { return stage1_interp_format_value_to_string_val(st, v) }
        Stage1XirTypetest.tt_unit => {
            if stage1_interp_format_is_unit(v) then { return v }
            stage1_interp_heap_panic("value cannot be converted to unit")
        }
        Stage1XirTypetest.tt_none => {
            if stage1_interp_format_is_none(v) then { return v }
            stage1_interp_heap_panic("value cannot be converted to none")
        }
        Stage1XirTypetest.tt_list => {
            if stage1_interp_format_ref_kind(st, v) == STAGE1_INTERP_KIND_LIST then { return v }
            stage1_interp_heap_panic("value cannot be converted to a list")
        }
        Stage1XirTypetest.tt_map => {
            if stage1_interp_format_ref_kind(st, v) == STAGE1_INTERP_KIND_MAP then { return v }
            stage1_interp_heap_panic("value cannot be converted to a map")
        }
        Stage1XirTypetest.tt_record(id: rid) => {
            if stage1_interp_format_ref_kind(st, v) == STAGE1_INTERP_KIND_RECORD and st.st_objs[(v as InterpRef).h].o_aux == rid then {
                return v
            }
            stage1_interp_heap_panic("value cannot be converted to the expected record type")
        }
        Stage1XirTypetest.tt_choice(id: cid) => {
            if stage1_interp_format_ref_kind(st, v) == STAGE1_INTERP_KIND_CHOICE and st.st_objs[(v as InterpRef).h].o_aux == cid then {
                return v
            }
            stage1_interp_heap_panic("value cannot be converted to the expected choice type")
        }
        Stage1XirTypetest.tt_tuple => {
            if stage1_interp_format_ref_kind(st, v) == STAGE1_INTERP_KIND_TUPLE then { return v }
            stage1_interp_heap_panic("value cannot be converted to a tuple")
        }
        Stage1XirTypetest.tt_any => { return v }
    }
    return v
}

// ---------------------------------------------------------------- equality and ordering

function stage1_interp_format_bytes_equal(st: Stage1XrtInterpState, a_h: integer, b_h: integer) -> boolean {
    let a = st.st_objs[a_h].o_any
    let b = st.st_objs[b_h].o_any
    let an = _runtime_bytes_length(a)
    let bn = _runtime_bytes_length(b)
    if an != bn then { return false }
    let mutable i = 0
    while i < an {
        let x = _runtime_bytes_get(a, i) as integer
        let y = _runtime_bytes_get(b, i) as integer
        if x != y then { return false }
        i += 1
    }
    return true
}

function stage1_interp_format_bytes_compare(st: Stage1XrtInterpState, a_h: integer, b_h: integer) -> integer {
    let a = st.st_objs[a_h].o_any
    let b = st.st_objs[b_h].o_any
    let an = _runtime_bytes_length(a)
    let bn = _runtime_bytes_length(b)
    let mutable lim = an
    if bn < lim then { lim = bn }
    let mutable i = 0
    while i < lim {
        let x = _runtime_bytes_get(a, i) as integer
        let y = _runtime_bytes_get(b, i) as integer
        if x < y then { return -1 }
        if x > y then { return 1 }
        i += 1
    }
    if an < bn then { return -1 }
    if an > bn then { return 1 }
    return 0
}

// Mirrors runtime x_equal_val over interpreter values.
function stage1_interp_format_equal_value(st: Stage1XrtInterpState, a: any, b: any) -> boolean {
    if a is InterpRef or b is InterpRef then {
        if not (a is InterpRef) or not (b is InterpRef) then {
            return false
        }
        let ha = (a as InterpRef).h
        let hb = (b as InterpRef).h
        if ha == hb then {
            return true
        }
        let ka = stage1_interp_format_ref_kind(st, a)
        let kb = stage1_interp_format_ref_kind(st, b)
        if ka == STAGE1_INTERP_KIND_BYTES and kb == STAGE1_INTERP_KIND_BYTES then {
            return stage1_interp_format_bytes_equal(st, ha, hb)
        }
        if ka == STAGE1_INTERP_KIND_BUILDER and kb == STAGE1_INTERP_KIND_BUILDER then {
            // Runtime x_equal_val compares Bytes content; builders are pointer
            // objects (same object only), so distinct builders are unequal.
            return false
        }
        return false
    }
    if stage1_interp_format_is_integer(a) and stage1_interp_format_is_integer(b) then {
        return a == b
    }
    if stage1_interp_format_is_integer(a) or stage1_interp_format_is_integer(b) then {
        return false
    }
    if stage1_interp_format_is_float(a) and stage1_interp_format_is_float(b) then {
        return a == b
    }
    if stage1_interp_format_is_float(a) or stage1_interp_format_is_float(b) then {
        return false
    }
    if stage1_interp_format_is_character(a) and stage1_interp_format_is_character(b) then {
        return a == b
    }
    if stage1_interp_format_is_boolean(a) and stage1_interp_format_is_boolean(b) then {
        return a == b
    }
    if stage1_interp_format_is_unit(a) and stage1_interp_format_is_unit(b) then {
        return true
    }
    if stage1_interp_format_is_none(a) and stage1_interp_format_is_none(b) then {
        return true
    }
    if stage1_interp_format_is_string(a) and stage1_interp_format_is_string(b) then {
        return a == b
    }
    return false
}

// Mirrors runtime x_compare_vals (only the total-order-capable types; anything
// else panics like the runtime).
function stage1_interp_format_compare_values(st: Stage1XrtInterpState, a: any, b: any) -> integer {
    if stage1_interp_format_is_integer(a) and stage1_interp_format_is_integer(b) then {
        if a < b then { return -1 }
        if a > b then { return 1 }
        return 0
    }
    if stage1_interp_format_is_float(a) and stage1_interp_format_is_float(b) then {
        let da: float = a as float
        let db: float = b as float
        if da < db then { return -1 }
        if da > db then { return 1 }
        return 0
    }
    if stage1_interp_format_is_string(a) and stage1_interp_format_is_string(b) then {
        if a < b then { return -1 }
        if a > b then { return 1 }
        return 0
    }
    if stage1_interp_format_ref_kind(st, a) == STAGE1_INTERP_KIND_BYTES and stage1_interp_format_ref_kind(st, b) == STAGE1_INTERP_KIND_BYTES then {
        return stage1_interp_format_bytes_compare(st, (a as InterpRef).h, (b as InterpRef).h)
    }
    if stage1_interp_format_is_character(a) and stage1_interp_format_is_character(b) then {
        let ca: integer = (a as character) as integer
        let cb: integer = (b as character) as integer
        if ca < cb then { return -1 }
        if ca > cb then { return 1 }
        return 0
    }
    stage1_interp_heap_panic("comparison needs two integers, two floats, two strings, or two characters")
    return 0
}

// ---------------------------------------------------------------- checked scalar arithmetic

function stage1_interp_format_i64_neg(st: Stage1XrtInterpState, a: integer) -> integer {
    if a == (-9223372036854775807 - 1) then {
        stage1_interp_heap_panic("integer negation overflow")
    }
    return -a
}

function stage1_interp_format_i64_add(st: Stage1XrtInterpState, a: integer, b: integer) -> integer {
    let w = _runtime_math_wrapping_add(a, b)
    if ((a ^ w) & (b ^ w)) < 0 then {
        stage1_interp_heap_panic("integer addition overflow")
    }
    return w
}

function stage1_interp_format_i64_sub(st: Stage1XrtInterpState, a: integer, b: integer) -> integer {
    let w = _runtime_math_wrapping_sub(a, b)
    if ((a ^ b) & (a ^ w)) < 0 then {
        stage1_interp_heap_panic("integer subtraction overflow")
    }
    return w
}

function stage1_interp_format_i64_mul(st: Stage1XrtInterpState, a: integer, b: integer) -> integer {
    if a == 0 or b == 0 then {
        return 0
    }
    if (a == (-9223372036854775807 - 1) and b == -1) or (b == (-9223372036854775807 - 1) and a == -1) then {
        stage1_interp_heap_panic("integer multiplication overflow")
    }
    let w = _runtime_math_wrapping_mul(a, b)
    if w / b != a then {
        stage1_interp_heap_panic("integer multiplication overflow")
    }
    return w
}

function stage1_interp_format_i64_div(st: Stage1XrtInterpState, a: integer, b: integer) -> integer {
    if b == 0 then {
        stage1_interp_heap_panic("division by zero")
    }
    if a == (-9223372036854775807 - 1) and b == -1 then {
        stage1_interp_heap_panic("integer division overflow")
    }
    return a / b
}

function stage1_interp_format_i64_mod(st: Stage1XrtInterpState, a: integer, b: integer) -> integer {
    if b == 0 then {
        stage1_interp_heap_panic("remainder by zero")
    }
    if a == (-9223372036854775807 - 1) and b == -1 then {
        return 0
    }
    return a % b
}

function stage1_interp_format_i64_shl(st: Stage1XrtInterpState, a: integer, b: integer) -> integer {
    if b < 0 or b >= 64 then {
        stage1_interp_heap_panic("shift amount must be between 0 and 63")
    }
    return a << b
}

function stage1_interp_format_i64_shr(st: Stage1XrtInterpState, a: integer, b: integer) -> integer {
    if b < 0 or b >= 64 then {
        stage1_interp_heap_panic("shift amount must be between 0 and 63")
    }
    return a >> b
}

// ---------------------------------------------------------------- unary / binary operators

function stage1_interp_format_unary(st: Stage1XrtInterpState, op: string, a: any) -> any {
    if op == "not" then {
        if not stage1_interp_format_is_boolean(a) then {
            stage1_interp_heap_panic("`not` needs a boolean")
        }
        let b: boolean = a as boolean
        if not b then { return true }
        return false
    }
    if op == "-" then {
        if stage1_interp_format_is_integer(a) then {
            let ai: integer = a as integer
            return stage1_interp_format_i64_neg(st, ai)
        }
        if stage1_interp_format_is_float(a) then {
            let d: float = a as float
            return 0.0 - d
        }
        stage1_interp_heap_panic("unary `-` needs a number")
        return 0
    }
    if op == "+" then {
        if stage1_interp_format_is_integer(a) or stage1_interp_format_is_float(a) then {
            return a
        }
        stage1_interp_heap_panic("unary `+` needs a number")
    }
    if op == "~" then {
        if not stage1_interp_format_is_integer(a) then {
            stage1_interp_heap_panic("`~` needs an integer")
        }
        let ai: integer = a as integer
        let r: integer = ~ai
        return r
    }
    stage1_interp_heap_panic("interpreter: unknown unary operator `" + op + "`")
    return 0
}

function stage1_interp_format_binary(st: Stage1XrtInterpState, op: string, a: any, b: any) -> any {
    if op == "+" then {
        if stage1_interp_format_is_integer(a) and stage1_interp_format_is_integer(b) then {
            return stage1_interp_format_i64_add(st, a as integer, b as integer)
        }
        if stage1_interp_format_is_float(a) and stage1_interp_format_is_float(b) then {
            let da: float = a as float
            let db: float = b as float
            return da + db
        }
        if stage1_interp_format_is_string(a) and stage1_interp_format_is_string(b) then {
            let sa: string = a as string
            let sb: string = b as string
            return sa + sb
        }
        stage1_interp_heap_panic("`+` needs two integers, two floats, or two strings")
    }
    if op == "-" then {
        if stage1_interp_format_is_integer(a) and stage1_interp_format_is_integer(b) then {
            return stage1_interp_format_i64_sub(st, a as integer, b as integer)
        }
        if stage1_interp_format_is_float(a) and stage1_interp_format_is_float(b) then {
            let da: float = a as float
            let db: float = b as float
            return da - db
        }
        stage1_interp_heap_panic("`-` needs two integers or two floats")
    }
    if op == "*" then {
        if stage1_interp_format_is_integer(a) and stage1_interp_format_is_integer(b) then {
            return stage1_interp_format_i64_mul(st, a as integer, b as integer)
        }
        if stage1_interp_format_is_float(a) and stage1_interp_format_is_float(b) then {
            let da: float = a as float
            let db: float = b as float
            return da * db
        }
        stage1_interp_heap_panic("`*` needs two integers or two floats")
    }
    if op == "/" then {
        if stage1_interp_format_is_integer(a) and stage1_interp_format_is_integer(b) then {
            return stage1_interp_format_i64_div(st, a as integer, b as integer)
        }
        if stage1_interp_format_is_float(a) and stage1_interp_format_is_float(b) then {
            let da: float = a as float
            let db: float = b as float
            return da / db
        }
        stage1_interp_heap_panic("`/` needs two integers or two floats")
    }
    if op == "%" then {
        if stage1_interp_format_is_integer(a) and stage1_interp_format_is_integer(b) then {
            return stage1_interp_format_i64_mod(st, a as integer, b as integer)
        }
        stage1_interp_heap_panic("`%` needs two integers")
    }
    if op == "==" then {
        return stage1_interp_format_equal_value(st, a, b)
    }
    if op == "!=" then {
        if stage1_interp_format_equal_value(st, a, b) then { return false }
        return true
    }
    if op == "<" then {
        return stage1_interp_format_compare_values(st, a, b) < 0
    }
    if op == "<=" then {
        return stage1_interp_format_compare_values(st, a, b) <= 0
    }
    if op == ">" then {
        return stage1_interp_format_compare_values(st, a, b) > 0
    }
    if op == ">=" then {
        return stage1_interp_format_compare_values(st, a, b) >= 0
    }
    if op == "&" then {
        if not (stage1_interp_format_is_integer(a) and stage1_interp_format_is_integer(b)) then {
            stage1_interp_heap_panic("`&` needs integers")
        }
        return (a as integer) & (b as integer)
    }
    if op == "|" then {
        if not (stage1_interp_format_is_integer(a) and stage1_interp_format_is_integer(b)) then {
            stage1_interp_heap_panic("`|` needs integers")
        }
        return (a as integer) | (b as integer)
    }
    if op == "^" then {
        if not (stage1_interp_format_is_integer(a) and stage1_interp_format_is_integer(b)) then {
            stage1_interp_heap_panic("`^` needs integers")
        }
        return (a as integer) ^ (b as integer)
    }
    if op == "<<" then {
        if not (stage1_interp_format_is_integer(a) and stage1_interp_format_is_integer(b)) then {
            stage1_interp_heap_panic("`<<` needs integers")
        }
        return stage1_interp_format_i64_shl(st, a as integer, b as integer)
    }
    if op == ">>" then {
        if not (stage1_interp_format_is_integer(a) and stage1_interp_format_is_integer(b)) then {
            stage1_interp_heap_panic("`>>` needs integers")
        }
        return stage1_interp_format_i64_shr(st, a as integer, b as integer)
    }
    if op == "in" then {
        return stage1_interp_format_contains_op(st, a, b)
    }
    if op == "and" then {
        if not (stage1_interp_format_is_boolean(a) and stage1_interp_format_is_boolean(b)) then {
            stage1_interp_heap_panic("`and` needs booleans")
        }
        let ba: boolean = a as boolean
        let bb: boolean = b as boolean
        if ba and bb then { return true }
        return false
    }
    if op == "or" then {
        if not (stage1_interp_format_is_boolean(a) and stage1_interp_format_is_boolean(b)) then {
            stage1_interp_heap_panic("`or` needs booleans")
        }
        let ba: boolean = a as boolean
        let bb: boolean = b as boolean
        if ba or bb then { return true }
        return false
    }
    stage1_interp_heap_panic("interpreter: unknown binary operator `" + op + "`")
    return 0
}

// Mirrors runtime x_in_op (right-hand side list / map / string / range).
function stage1_interp_format_contains_op(st: Stage1XrtInterpState, left: any, right: any) -> boolean {
    if not (right is InterpRef) then {
        if stage1_interp_format_is_string(right) then {
            if not stage1_interp_format_is_string(left) then {
                stage1_interp_heap_panic("`in` over a string needs a string on the left")
            }
            let hay: string = right as string
            let needle: string = left as string
            if needle == "" then { return true }
            return hay.contains(needle)
        }
        stage1_interp_heap_panic("`in` needs a list, map, string, or range on the right")
    }
    let h = (right as InterpRef).h
    let obj = st.st_objs[h]
    if obj.o_kind == STAGE1_INTERP_KIND_LIST then {
        let xs = obj.o_fields
        let mutable i = 0
        while i < xs.length() {
            if stage1_interp_format_equal_value(st, xs[i], left) then {
                return true
            }
            i += 1
        }
        return false
    }
    if obj.o_kind == STAGE1_INTERP_KIND_MAP then {
        let m: {any: any} = obj.o_any as {any: any}
        return left in m
    }
    if obj.o_kind == STAGE1_INTERP_KIND_RANGE then {
        if not stage1_interp_format_is_integer(left) then {
            stage1_interp_heap_panic("`in` over a range needs an integer on the left")
        }
        let v: integer = left as integer
        if not (stage1_interp_format_is_integer(obj.o_fields[0]) and stage1_interp_format_is_integer(obj.o_fields[1])) then {
            stage1_interp_heap_panic("range start must be an integer")
        }
        let a: integer = obj.o_fields[0] as integer
        let b: integer = obj.o_fields[1] as integer
        if a > b then { return false }
        if v < a then { return false }
        if obj.o_aux == 1 then { return v <= b }
        return v < b
    }
    stage1_interp_heap_panic("`in` needs a list, map, string, or range on the right")
    return false
}

// ---------------------------------------------------------------- length

function stage1_interp_format_length_of(st: Stage1XrtInterpState, v: any) -> integer {
    if v is string then {
        let s: string = v as string
        return s.length()
    }
    if v is InterpRef then {
        let obj = st.st_objs[(v as InterpRef).h]
        if obj.o_kind == STAGE1_INTERP_KIND_LIST then {
            return obj.o_fields.length()
        }
        if obj.o_kind == STAGE1_INTERP_KIND_MAP then {
            return obj.o_aux2
        }
        if obj.o_kind == STAGE1_INTERP_KIND_BUILDER then {
            let sb: any = obj.o_any
            return sb.length()
        }
        if obj.o_kind == STAGE1_INTERP_KIND_BYTES then {
            return _runtime_bytes_length(obj.o_any)
        }
    }
    stage1_interp_heap_panic("length needs a list, map, string, or builder")
    return 0
}

// ---------------------------------------------------------------- indexing

function stage1_interp_format_string_scalar_get(st: Stage1XrtInterpState, s: string, index: any) -> any {
    if not stage1_interp_format_is_integer(index) then {
        stage1_interp_heap_panic("a string index must be an integer")
    }
    let i: integer = index as integer
    if i < 0 or i >= s.length() then {
        stage1_interp_heap_panic("string index is out of range")
    }
    let ch = s[i]
    return ch
}

function stage1_interp_format_index_get(st: Stage1XrtInterpState, objv: any, index: any) -> any {
    if stage1_interp_format_is_string(objv) then {
        return stage1_interp_format_string_scalar_get(st, objv as string, index)
    }
    if objv is InterpRef then {
        let obj = st.st_objs[(objv as InterpRef).h]
        if obj.o_kind == STAGE1_INTERP_KIND_LIST then {
            if not stage1_interp_format_is_integer(index) then {
                stage1_interp_heap_panic("a list index must be an integer")
            }
            let i: integer = index as integer
            if i < 0 or i >= obj.o_fields.length() then {
                stage1_interp_heap_panic("list index is out of range")
            }
            return obj.o_fields[i]
        }
        if obj.o_kind == STAGE1_INTERP_KIND_MAP then {
            let m: {any: any} = obj.o_any as {any: any}
            if index in m then {
                let ki = m[index] as integer
                return obj.o_fields[ki * 2 + 1]
            }
            stage1_interp_heap_panic("map has no such key")
        }
    }
    stage1_interp_heap_panic("indexing needs a list, map, or string")
    return 0
}

function stage1_interp_format_index_set(mutable st: Stage1XrtInterpState, objv: any, index: any, value: any) {
    if objv is InterpRef then {
        let h = (objv as InterpRef).h
        let obj = st.st_objs[h]
        if obj.o_kind == STAGE1_INTERP_KIND_LIST then {
            if not stage1_interp_format_is_integer(index) then {
                stage1_interp_heap_panic("a list index must be an integer")
            }
            let i: integer = index as integer
            if i < 0 or i >= obj.o_fields.length() then {
                stage1_interp_heap_panic("list index is out of range")
            }
            stage1_interp_heap_edge_set(st, h, i, value)
            return
        }
        if obj.o_kind == STAGE1_INTERP_KIND_MAP then {
            stage1_interp_heap_map_store(st, h, index, value)
            return
        }
    }
    stage1_interp_heap_panic("indexed assignment needs a list or map")
}

// ---------------------------------------------------------------- slicing

function stage1_interp_format_slice_get(st: Stage1XrtInterpState, objv: any, startv: any, stopv: any, stop_kind: integer) -> any {
    let mutable is_list = false
    let mutable is_string = false
    if stage1_interp_format_is_string(objv) then {
        is_string = true
    } else if objv is InterpRef then {
        if stage1_interp_format_ref_kind(st, objv) == STAGE1_INTERP_KIND_LIST then {
            is_list = true
        }
    }
    if not is_list and not is_string then {
        stage1_interp_heap_panic("slicing needs a list or string")
    }
    let mutable total = 0
    if is_list then {
        total = st.st_objs[(objv as InterpRef).h].o_fields.length()
    } else {
        let s: string = objv as string
        total = s.length()
    }
    let mutable start = 0
    if not stage1_interp_format_is_none(startv) then {
        if not stage1_interp_format_is_integer(startv) then {
            stage1_interp_heap_panic("a slice start must be an integer")
        }
        let sv: integer = startv as integer
        if sv < 0 or sv > total then {
            stage1_interp_heap_panic("slice start is out of range")
        }
        start = sv
    }
    let mutable end = total
    if stop_kind != 0 then {
        if not stage1_interp_format_is_integer(stopv) then {
            stage1_interp_heap_panic("a slice end must be an integer")
        }
        let ev: integer = stopv as integer
        if ev < 0 or ev > total then {
            stage1_interp_heap_panic("slice end is out of range")
        }
        if stop_kind == 1 then {
            if ev < start then {
                stage1_interp_heap_panic("slice end is before its start")
            }
            end = ev
        } else {
            if ev >= total then {
                stage1_interp_heap_panic("slice end is out of range")
            }
            if ev < start then {
                stage1_interp_heap_panic("slice end is before its start")
            }
            end = ev + 1
        }
    }
    if start > end or end > total then {
        stage1_interp_heap_panic("slice bounds are out of range")
    }
    if is_string then {
        let s: string = objv as string
        let part = s[from start until end]
        return part
    }
    let xs = st.st_objs[(objv as InterpRef).h].o_fields
    let mutable out: [any] = []
    let mutable i = start
    while i < end {
        out.push(xs[i])
        i += 1
    }
    when stage1_interp_heap_new_list(st, out) is {
        Result.ok(value: r) => { return r }
        Result.error(problem: msg) => { stage1_interp_heap_panic(msg) }
    }
    return 0
}

// ---------------------------------------------------------------- builtin text helpers

function stage1_interp_format_parse_integer_builtin(text: string) -> integer {
    let r = stage1_interp_format_i64_parse_text(text)
    let (ok, n) = r
    if ok then { return n }
    stage1_interp_heap_panic("parse_integer: not a valid integer")
    return 0
}
