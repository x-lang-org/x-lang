// X standard library: Go reflection model (module goreflect)
//
// Implements the public data model of Go's reflect package in X: Kind
// constants and names, dynamically described Type values (basic kinds,
// pointers, slices, arrays, maps, structs with named fields, functions with
// parameter/result lists, channels, interfaces), Value wrappers over dynamic
// data (or explicit typed holders), TypeOf/ValueOf/TypeFor/TypeAssert,
// DeepEqual, Zero, Swizzle, struct-tag parsing, and method/struct metadata.

module goreflect

import complex
import math
import errors
import strings
import utf8

constant GOREFLECT_INVALID = 0
constant GOREFLECT_BOOL = 1
constant GOREFLECT_INT = 2
constant GOREFLECT_INT8 = 3
constant GOREFLECT_INT16 = 4
constant GOREFLECT_INT32 = 5
constant GOREFLECT_INT64 = 6
constant GOREFLECT_UINT = 7
constant GOREFLECT_UINT8 = 8
constant GOREFLECT_UINT16 = 9
constant GOREFLECT_UINT32 = 10
constant GOREFLECT_UINT64 = 11
constant GOREFLECT_UINTPTR = 12
constant GOREFLECT_FLOAT32 = 13
constant GOREFLECT_FLOAT64 = 14
constant GOREFLECT_COMPLEX64 = 15
constant GOREFLECT_COMPLEX128 = 16
constant GOREFLECT_ARRAY = 17
constant GOREFLECT_CHAN = 18
constant GOREFLECT_FUNC = 19
constant GOREFLECT_INTERFACE = 20
constant GOREFLECT_MAP = 21
constant GOREFLECT_PTR = 22
constant GOREFLECT_SLICE = 23
constant GOREFLECT_STRING = 24
constant GOREFLECT_STRUCT = 25
constant GOREFLECT_UNSAFEPOINTER = 26

constant GOREFLECT_SENDDIR = 1
constant GOREFLECT_RECVDIR = 2
constant GOREFLECT_BOTHDIR = 3

constant GOREFLECT_SELECTSEND = 1
constant GOREFLECT_SELECTRECV = 2
constant GOREFLECT_SELECTDEFAULT = 3

alias GoReflectKind = integer
alias GoReflectChanDir = integer

record ReflectStructField {
    name: string,
    pkg_path: string,
    type_node: ReflectType,
    tag: string,
    offset: integer,
    index: [integer],
    anonymous: boolean,
}

record ReflectMethod {
    name: string,
    pkg_path: string,
    type_node: ReflectType,
    func_node: integer,
    index: integer,
    callable: Option<function(ReflectValue, [ReflectValue]) -> [ReflectValue]>,
}

record ReflectType {
    kind: integer,
    name: string,
    pkg_path: string,
    elem: Option<ReflectType>,
    key: Option<ReflectType>,
    len: integer,
    fields: [ReflectStructField],
    in_types: [ReflectType],
    out_types: [ReflectType],
    variadic: boolean,
    chan_dir: integer,
    methods: [ReflectMethod],
    bits: integer,
    align: integer,
    field_align: integer,
    size: integer,
    comparable: boolean,
}

record ReflectValue {
    kind: integer,
    type_node: ReflectType,
    valid: boolean,
    int_value: integer,
    float_value: float,
    bool_value: boolean,
    string_value: string,
    bytes_value: Bytes,
    items: [ReflectValue],
    fields: [ReflectFieldValue],
    addressable: boolean,
    nil: boolean,
    func_value: Option<integer>,
    cap_value: integer,
    closed: boolean,
    pending: Option<ReflectValue>,
    has_pending: boolean,
    recv_waiters: integer,
    elem_value: Option<ReflectValue>,
    func_impl: Option<function([ReflectValue]) -> [ReflectValue]>,
    imag_value: float,
}

record ReflectFieldValue {
    name: string,
    value: ReflectValue,
}

record ReflectStructTag {
    text: string,
}

record ReflectMapIter {
    entries: [ReflectFieldValue],
    index: integer,
}

record ReflectTypeHolder {
    type_node: ReflectType,
}

function goreflect_kind_string(kind: integer) -> string {
    let names: [string] = ["invalid", "bool", "int", "int8", "int16", "int32", "int64", "uint", "uint8", "uint16", "uint32", "uint64", "uintptr", "float32", "float64", "complex64", "complex128", "array", "chan", "func", "interface", "map", "ptr", "slice", "string", "struct", "unsafe.Pointer"]
    if kind < 0 or kind >= names.length() then { return "invalid" }
    return names[kind]
}

function goreflect_chan_dir_string(dir: integer) -> string {
    if dir == GOREFLECT_SENDDIR then { return "chan<-" }
    if dir == GOREFLECT_RECVDIR then { return "<-chan" }
    return "chan"
}

constant GOREFLECT_MAX_FLOAT32 = 3.4028234663852886e38
constant GOREFLECT_MAX_FLOAT64 = 1.7976931348623157e308

function goreflect_kind_is_integer(kind: integer) -> boolean {
    return kind >= GOREFLECT_INT and kind <= GOREFLECT_UINTPTR
}

function goreflect_kind_is_float(kind: integer) -> boolean {
    return kind == GOREFLECT_FLOAT32 or kind == GOREFLECT_FLOAT64
}

function goreflect_kind_is_complex(kind: integer) -> boolean {
    return kind == GOREFLECT_COMPLEX64 or kind == GOREFLECT_COMPLEX128
}

function goreflect_kind_is_basic(kind: integer) -> boolean {
    return (kind >= GOREFLECT_BOOL and kind <= GOREFLECT_COMPLEX128) or kind == GOREFLECT_STRING
}

function goreflect_overflow_float32(x: float) -> boolean {
    let mutable value = x
    if value < 0.0 then { value = 0.0 - value }
    return GOREFLECT_MAX_FLOAT32 < value
}

function goreflect_package_name(path: string) -> string {
    let mutable start = 0
    let mutable i = 0
    while i < path.length() {
        if path[i] == '/' then { start = i + 1 }
        i += 1
    }
    return path[from start until path.length()]
}

function goreflect_quote_tag(tag: string) -> string {
    let mutable out = new_string_builder()
    out.append_char('"')
    let mutable i = 0
    while i < tag.length() {
        let ch = tag[i]
        let code = ch as integer
        if ch == '\\' then {
            out.append_char('\\'); out.append_char('\\')
        } else if ch == '"' then {
            out.append_char('\\'); out.append_char('"')
        } else if code == 10 then {
            out.append_char('\\'); out.append_char('n')
        } else if code == 13 then {
            out.append_char('\\'); out.append_char('r')
        } else if code == 9 then {
            out.append_char('\\'); out.append_char('t')
        } else if code < 32 or code == 127 then {
            out.append_char('\\'); out.append_char('x')
            let hi = (code / 16) & 15
            let lo = code & 15
            if hi < 10 then { out.append_char((48 + hi) as character) } else { out.append_char((87 + hi) as character) }
            if lo < 10 then { out.append_char((48 + lo) as character) } else { out.append_char((87 + lo) as character) }
        } else {
            out.append_char(ch)
        }
        i += 1
    }
    out.append_char('"')
    return out.to_string()
}

function goreflect_elem_or_invalid(t: ReflectType) -> ReflectType {
    when t.elem is {
        Option.some(value: e) => { return e }
        Option.none => { return goreflect_kind_type(GOREFLECT_INVALID) }
    }
    return goreflect_kind_type(GOREFLECT_INVALID)
}

function goreflect_key_or_invalid(t: ReflectType) -> ReflectType {
    when t.key is {
        Option.some(value: k) => { return k }
        Option.none => { return goreflect_kind_type(GOREFLECT_INVALID) }
    }
    return goreflect_kind_type(GOREFLECT_INVALID)
}

function goreflect_signature_string(t: ReflectType) -> string {
    let mutable out = "("
    let mutable i = 0
    while i < t.in_types.length() {
        if i > 0 then { out = out + ", " }
        if t.variadic and i == t.in_types.length() - 1 then {
            let inner = t.in_types[i]
            if inner.kind == GOREFLECT_SLICE then {
                out = out + "..." + goreflect_type_string(goreflect_elem_or_invalid(inner))
            } else {
                out = out + "..." + goreflect_type_string(inner)
            }
        } else {
            out = out + goreflect_type_string(t.in_types[i])
        }
        i += 1
    }
    out = out + ")"
    if t.out_types.length() == 1 then {
        out = out + " " + goreflect_type_string(t.out_types[0])
    } else if t.out_types.length() > 1 then {
        out = out + " ("
        let mutable j = 0
        while j < t.out_types.length() {
            if j > 0 then { out = out + ", " }
            out = out + goreflect_type_string(t.out_types[j])
            j += 1
        }
        out = out + ")"
    }
    return out
}

function goreflect_struct_field_string(f: ReflectStructField) -> string {
    let mutable out = ""
    if f.anonymous then {
        out = goreflect_type_string(f.type_node)
    } else {
        out = f.name + " " + goreflect_type_string(f.type_node)
    }
    if f.tag.length() > 0 then {
        out = out + " " + goreflect_quote_tag(f.tag)
    }
    return out
}

function goreflect_interface_string(t: ReflectType) -> string {
    if t.methods.length() == 0 and t.embeddeds.length() == 0 then { return "interface {{}}" }
    let mutable out = "interface {{ "
    let mutable first = true
    let mutable i = 0
    while i < t.embeddeds.length() {
        if not first then { out = out + "; " }
        first = false
        out = out + goreflect_type_string(t.embeddeds[i])
        i += 1
    }
    i = 0
    while i < t.methods.length() {
        if not first then { out = out + "; " }
        first = false
        let m = t.methods[i]
        if not goreflect_method_is_exported(m) and m.pkg_path.length() > 0 then {
            out = out + goreflect_package_name(m.pkg_path) + "."
        }
        out = out + m.name
        if m.type_node.kind == GOREFLECT_FUNC then {
            out = out + goreflect_signature_string(m.type_node)
        } else {
            out = out + " " + goreflect_type_string(m.type_node)
        }
        i += 1
    }
    return out + " }}"
}

function goreflect_underlying_identical(a: ReflectType, b: ReflectType, ignore_tags: boolean) -> boolean {
    if a.kind != b.kind then { return false }
    if a.kind == GOREFLECT_PTR or a.kind == GOREFLECT_SLICE then {
        return goreflect_type_identical(goreflect_elem_or_invalid(a), goreflect_elem_or_invalid(b))
    }
    if a.kind == GOREFLECT_ARRAY then {
        return a.len == b.len and goreflect_type_identical(goreflect_elem_or_invalid(a), goreflect_elem_or_invalid(b))
    }
    if a.kind == GOREFLECT_MAP then {
        return goreflect_type_identical(goreflect_key_or_invalid(a), goreflect_key_or_invalid(b)) and goreflect_type_identical(goreflect_elem_or_invalid(a), goreflect_elem_or_invalid(b))
    }
    if a.kind == GOREFLECT_CHAN then {
        return a.chan_dir == b.chan_dir and goreflect_type_identical(goreflect_elem_or_invalid(a), goreflect_elem_or_invalid(b))
    }
    if a.kind == GOREFLECT_FUNC then {
        if a.in_types.length() != b.in_types.length() or a.out_types.length() != b.out_types.length() or a.variadic != b.variadic then { return false }
        let mutable i = 0
        while i < a.in_types.length() {
            if not goreflect_type_identical(a.in_types[i], b.in_types[i]) then { return false }
            i += 1
        }
        i = 0
        while i < a.out_types.length() {
            if not goreflect_type_identical(a.out_types[i], b.out_types[i]) then { return false }
            i += 1
        }
        return true
    }
    if a.kind == GOREFLECT_STRUCT then {
        if a.fields.length() != b.fields.length() then { return false }
        let mutable i = 0
        while i < a.fields.length() {
            let fa = a.fields[i]
            let fb = b.fields[i]
            if fa.name != fb.name or fa.anonymous != fb.anonymous then { return false }
            if not ignore_tags and fa.tag != fb.tag then { return false }
            if not goreflect_type_identical(fa.type_node, fb.type_node) then { return false }
            i += 1
        }
        return true
    }
    if a.kind == GOREFLECT_INTERFACE then {
        return goreflect_interface_identical(a, b)
    }
    return true
}

function goreflect_interface_identical(a: ReflectType, b: ReflectType) -> boolean {
    if a.kind != GOREFLECT_INTERFACE or b.kind != GOREFLECT_INTERFACE then { return false }
    if a.methods.length() != b.methods.length() or a.embeddeds.length() != b.embeddeds.length() then { return false }
    let mutable i = 0
    while i < a.methods.length() {
        let m = a.methods[i]
        let mutable found = false
        let mutable j = 0
        while j < b.methods.length() {
            if b.methods[j].name == m.name and goreflect_type_identical(b.methods[j].type_node, m.type_node) then {
                found = true
                break
            }
            j += 1
        }
        if not found then { return false }
        i += 1
    }
    i = 0
    while i < a.embeddeds.length() {
        let mutable found = false
        let mutable j = 0
        while j < b.embeddeds.length() {
            if goreflect_type_identical(a.embeddeds[i], b.embeddeds[j]) then {
                found = true
                break
            }
            j += 1
        }
        if not found then { return false }
        i += 1
    }
    return true
}

function goreflect_can_range_func(t: ReflectType, arity: integer) -> boolean {
    if t.kind != GOREFLECT_FUNC then { return false }
    if t.in_types.length() != 1 or t.out_types.length() != 0 then { return false }
    let yield_type = t.in_types[0]
    if yield_type.kind != GOREFLECT_FUNC then { return false }
    if yield_type.in_types.length() != arity or yield_type.out_types.length() != 1 then { return false }
    let result_type = yield_type.out_types[0]
    if result_type.kind != GOREFLECT_BOOL then { return false }
    if result_type.pkg_path.length() != 0 then { return false }
    return true
}

function goreflect_truncate_int(kind: integer, x: integer) -> integer {
    if kind == GOREFLECT_INT8 then { return ((x + 128) & 255) - 128 }
    if kind == GOREFLECT_UINT8 then { return x & 255 }
    if kind == GOREFLECT_INT16 then { return ((x + 32768) & 65535) - 32768 }
    if kind == GOREFLECT_UINT16 then { return x & 65535 }
    if kind == GOREFLECT_INT32 then { return ((x + 2147483648) & 4294967295) - 2147483648 }
    if kind == GOREFLECT_UINT32 then { return x & 4294967295 }
    return x
}

function goreflect_clone_value(v: ReflectValue) -> ReflectValue {
    let mutable out = goreflect_value_invalid()
    goreflect_copy_value_fields(out, v)
    out.type_node = v.type_node
    out.addressable = v.addressable
    return out
}


function goreflect_kind_type(kind: integer) -> ReflectType {
    let mutable t = ReflectType(kind: kind, name: "", pkg_path: "", elem: Option.none, key: Option.none, len: 0, fields: [], in_types: [], out_types: [], variadic: false, chan_dir: 0, methods: [], bits: 0, align: 1, field_align: 1, size: 0, comparable: false)
    if kind == GOREFLECT_INVALID then {
        t.size = 0; t.align = 1; t.field_align = 1; t.comparable = false
    } else if kind == GOREFLECT_BOOL then {
        t.name = "bool"; t.size = 1; t.align = 1; t.field_align = 1; t.comparable = true
    } else if kind == GOREFLECT_INT or kind == GOREFLECT_INT64 or kind == GOREFLECT_UINT or kind == GOREFLECT_UINT64 then {
        t.name = goreflect_kind_string(kind); t.size = 8; t.align = 8; t.field_align = 8; t.bits = 64; t.comparable = true
    } else if kind == GOREFLECT_INT8 or kind == GOREFLECT_UINT8 then {
        t.name = goreflect_kind_string(kind); t.size = 1; t.align = 1; t.field_align = 1; t.bits = 8; t.comparable = true
    } else if kind == GOREFLECT_INT16 or kind == GOREFLECT_UINT16 then {
        t.name = goreflect_kind_string(kind); t.size = 2; t.align = 2; t.field_align = 2; t.bits = 16; t.comparable = true
    } else if kind == GOREFLECT_INT32 or kind == GOREFLECT_UINT32 or kind == GOREFLECT_FLOAT32 then {
        t.name = goreflect_kind_string(kind); t.size = 4; t.align = 4; t.field_align = 4; t.bits = 32; t.comparable = true
    } else if kind == GOREFLECT_UINTPTR then {
        t.name = "uintptr"; t.size = 8; t.align = 8; t.field_align = 8; t.bits = 64; t.comparable = true
    } else if kind == GOREFLECT_FLOAT64 then {
        t.name = "float64"; t.size = 8; t.align = 8; t.field_align = 8; t.bits = 64; t.comparable = true
    } else if kind == GOREFLECT_COMPLEX64 then {
        t.name = "complex64"; t.size = 8; t.align = 4; t.field_align = 4; t.bits = 64; t.comparable = true
    } else if kind == GOREFLECT_COMPLEX128 then {
        t.name = "complex128"; t.size = 16; t.align = 8; t.field_align = 8; t.bits = 128; t.comparable = true
    } else if kind == GOREFLECT_STRING then {
        t.name = "string"; t.size = 16; t.align = 8; t.field_align = 8; t.comparable = true
    } else if kind == GOREFLECT_PTR or kind == GOREFLECT_UNSAFEPOINTER or kind == GOREFLECT_CHAN or kind == GOREFLECT_MAP or kind == GOREFLECT_FUNC then {
        t.size = 8; t.align = 8; t.field_align = 8
        t.comparable = kind == GOREFLECT_PTR or kind == GOREFLECT_UNSAFEPOINTER or kind == GOREFLECT_CHAN
        if kind == GOREFLECT_UNSAFEPOINTER then { t.name = "Pointer"; t.pkg_path = "unsafe" }
    } else if kind == GOREFLECT_SLICE then {
        t.size = 24; t.align = 8; t.field_align = 8; t.comparable = false
    } else if kind == GOREFLECT_INTERFACE then {
        t.size = 16; t.align = 8; t.field_align = 8; t.comparable = true
    } else if kind == GOREFLECT_ARRAY then {
        t.size = 0; t.align = 1; t.field_align = 1; t.comparable = false
    } else if kind == GOREFLECT_STRUCT then {
        t.size = 0; t.align = 1; t.field_align = 1; t.comparable = true
    }
    return t
}

function goreflect_type_of_kind(kind: integer) -> ReflectType {
    return goreflect_kind_type(kind)
}

function goreflect_pointer_to(elem: ReflectType) -> ReflectType {
    let t = goreflect_kind_type(GOREFLECT_PTR)
    let mutable out = t
    out.elem = Option.some(value: elem)
    return out
}

function goreflect_slice_of(elem: ReflectType) -> ReflectType {
    let mutable out = goreflect_kind_type(GOREFLECT_SLICE)
    out.elem = Option.some(value: elem)
    return out
}

function goreflect_array_of(length: integer, elem: ReflectType) -> ReflectType {
    let mutable out = goreflect_kind_type(GOREFLECT_ARRAY)
    let mutable size_len = length
    if size_len < 0 then { size_len = 0 }
    out.elem = Option.some(value: elem)
    out.len = size_len
    out.size = size_len * elem.size
    if elem.align > 0 then {
        out.align = elem.align
        out.field_align = elem.align
    }
    out.comparable = elem.comparable
    return out
}

function goreflect_map_of(key: ReflectType, elem: ReflectType) -> ReflectType {
    let mutable out = goreflect_kind_type(GOREFLECT_MAP)
    out.key = Option.some(value: key)
    out.elem = Option.some(value: elem)
    return out
}

function goreflect_chan_of(dir: integer, elem: ReflectType) -> ReflectType {
    let mutable out = goreflect_kind_type(GOREFLECT_CHAN)
    out.chan_dir = dir
    out.elem = Option.some(value: elem)
    return out
}

function goreflect_func_of(in_types: [ReflectType], out_types: [ReflectType], variadic: boolean) -> ReflectType {
    let mutable out = goreflect_kind_type(GOREFLECT_FUNC)
    out.in_types = in_types
    out.out_types = out_types
    out.variadic = variadic
    return out
}

function goreflect_struct_of(fields: [ReflectStructField]) -> ReflectType {
    let mutable out = goreflect_kind_type(GOREFLECT_STRUCT)
    let mutable offset = 0
    let mutable max_align = 1
    let mutable comparable = true
    let mutable i = 0
    while i < fields.length() {
        let f = fields[i]
        let ft = f.type_node
        let mutable a = ft.align
        if a < 1 then { a = 1 }
        let mutable sz = ft.size
        if sz < 0 then { sz = 0 }
        offset = ((offset + a - 1) / a) * a
        let mutable nf = f
        nf.offset = offset
        nf.index = [i]
        out.fields.push(nf)
        offset += sz
        if a > max_align then { max_align = a }
        if not ft.comparable then { comparable = false }
        i += 1
    }
    if fields.length() > 0 and fields[fields.length() - 1].type_node.size == 0 then {
        offset += 1
    }
    out.size = ((offset + max_align - 1) / max_align) * max_align
    out.align = max_align
    out.field_align = max_align
    out.comparable = comparable
    return out
}

function goreflect_type_string(t: ReflectType) -> string {
    if t.kind == GOREFLECT_INVALID then { return "" }
    if t.name.length() > 0 then {
        if t.kind == GOREFLECT_UNSAFEPOINTER then { return "unsafe.Pointer" }
        if t.pkg_path.length() > 0 then {
            return goreflect_package_name(t.pkg_path) + "." + t.name
        }
        return t.name
    }
    if t.kind == GOREFLECT_PTR then {
        return "*" + goreflect_type_string(goreflect_elem_or_invalid(t))
    }
    if t.kind == GOREFLECT_SLICE then { return "[]" + goreflect_type_string(goreflect_elem_or_invalid(t)) }
    if t.kind == GOREFLECT_ARRAY then {
        return "[" + string(t.len) + "]" + goreflect_type_string(goreflect_elem_or_invalid(t))
    }
    if t.kind == GOREFLECT_MAP then {
        return "map[" + goreflect_type_string(goreflect_key_or_invalid(t)) + "]" + goreflect_type_string(goreflect_elem_or_invalid(t))
    }
    if t.kind == GOREFLECT_CHAN then {
        let elem = goreflect_elem_or_invalid(t)
        let mutable elem_text = goreflect_type_string(elem)
        if t.chan_dir == GOREFLECT_BOTHDIR and elem.kind == GOREFLECT_CHAN and elem.chan_dir == GOREFLECT_RECVDIR then {
            elem_text = "(" + elem_text + ")"
        }
        return goreflect_chan_dir_string(t.chan_dir) + " " + elem_text
    }
    if t.kind == GOREFLECT_STRUCT then {
        if t.fields.length() == 0 then { return "struct {{}}" }
        let mutable out = "struct {{ "
        let mutable i = 0
        while i < t.fields.length() {
            if i > 0 then { out = out + "; " }
            out = out + goreflect_struct_field_string(t.fields[i])
            i += 1
        }
        return out + " }}"
    }
    if t.kind == GOREFLECT_FUNC then {
        return "func" + goreflect_signature_string(t)
    }
    if t.kind == GOREFLECT_INTERFACE then { return goreflect_interface_string(t) }
    if t.kind == GOREFLECT_UNSAFEPOINTER then { return "unsafe.Pointer" }
    return goreflect_kind_string(t.kind)
}

function goreflect_elem_string(t: ReflectType) -> string {
    when t.elem is {
        Option.some(value: e) => { return goreflect_type_string(e) }
        Option.none => { return "" }
    }
}

function goreflect_key_string(t: ReflectType) -> string {
    when t.key is {
        Option.some(value: k) => { return goreflect_type_string(k) }
        Option.none => { return "" }
    }
}

function goreflect_type_name(t: ReflectType) -> string {
    if t.kind == GOREFLECT_INVALID then { return "" }
    return t.name
}

function goreflect_type_pkg_path(t: ReflectType) -> string {
    return t.pkg_path
}

function goreflect_type_kind(t: ReflectType) -> integer {
    return t.kind
}

function goreflect_type_bits(t: ReflectType) -> integer {
    return t.bits
}

function goreflect_type_size(t: ReflectType) -> integer {
    return t.size
}

function goreflect_type_align(t: ReflectType) -> integer {
    return t.align
}

function goreflect_type_field_align(t: ReflectType) -> integer {
    return t.field_align
}

function goreflect_type_comparable(t: ReflectType) -> boolean {
    return t.comparable
}

function goreflect_type_elem(t: ReflectType) -> ReflectType {
    when t.elem is {
        Option.some(value: e) => { return e }
        Option.none => { return goreflect_kind_type(GOREFLECT_INVALID) }
    }
}

function goreflect_type_key(t: ReflectType) -> ReflectType {
    when t.key is {
        Option.some(value: k) => { return k }
        Option.none => { return goreflect_kind_type(GOREFLECT_INVALID) }
    }
}

function goreflect_type_len(t: ReflectType) -> integer {
    return t.len
}

function goreflect_type_num_field(t: ReflectType) -> integer {
    return t.fields.length()
}

function goreflect_type_field(t: ReflectType, i: integer) -> ReflectStructField {
    return t.fields[i]
}

record ReflectFieldLookup {
    field: ReflectStructField,
    ok: boolean,
}

function goreflect_type_field_by_name(t: ReflectType, name: string) -> ReflectFieldLookup {
    let empty = ReflectStructField(name: "", pkg_path: "", type_node: goreflect_kind_type(GOREFLECT_INVALID), tag: "", offset: 0, index: [], anonymous: false)
    if t.kind != GOREFLECT_STRUCT then { return ReflectFieldLookup(field: empty, ok: false) }
    let fields = goreflect_visible_fields(t)
    let mutable best = empty
    let mutable best_depth = 0
    let mutable count = 0
    let mutable i = 0
    while i < fields.length() {
        let f = fields[i]
        if f.name == name then {
            let depth = f.index.length()
            if count == 0 or depth < best_depth then {
                best = f
                best_depth = depth
                count = 1
            } else if depth == best_depth then {
                count += 1
            }
        }
        i += 1
    }
    if count == 1 then { return ReflectFieldLookup(field: best, ok: true) }
    return ReflectFieldLookup(field: empty, ok: false)
}

function goreflect_type_field_by_index(t: ReflectType, index: [integer]) -> ReflectStructField {
    let empty = ReflectStructField(name: "", pkg_path: "", type_node: goreflect_kind_type(GOREFLECT_INVALID), tag: "", offset: 0, index: [], anonymous: false)
    if index.length() == 0 then { return empty }
    let mutable current = t
    let mutable field = empty
    let mutable i = 0
    while i < index.length() {
        if current.kind != GOREFLECT_STRUCT then { return empty }
        let idx = index[i]
        if idx < 0 or idx >= current.fields.length() then { return empty }
        field = current.fields[idx]
        current = field.type_node
        i += 1
    }
    return field
}

function goreflect_type_num_method(t: ReflectType) -> integer {
    return t.methods.length()
}

function goreflect_type_method(t: ReflectType, i: integer) -> ReflectMethod {
    return t.methods[i]
}

record ReflectMethodLookup {
    method: ReflectMethod,
    ok: boolean,
}

function goreflect_type_method_by_name(t: ReflectType, name: string) -> ReflectMethodLookup {
    let empty = ReflectMethod(name: "", pkg_path: "", type_node: goreflect_kind_type(GOREFLECT_INVALID), func_node: 0, index: 0, callable: Option.none)
    let mutable i = 0
    while i < t.methods.length() {
        if t.methods[i].name == name then { return ReflectMethodLookup(method: t.methods[i], ok: true) }
        i += 1
    }
    return ReflectMethodLookup(method: empty, ok: false)
}

function goreflect_type_num_in(t: ReflectType) -> integer {
    return t.in_types.length()
}

function goreflect_type_num_out(t: ReflectType) -> integer {
    return t.out_types.length()
}

function goreflect_type_in(t: ReflectType, i: integer) -> ReflectType {
    return t.in_types[i]
}

function goreflect_type_out(t: ReflectType, i: integer) -> ReflectType {
    return t.out_types[i]
}

function goreflect_type_is_variadic(t: ReflectType) -> boolean {
    return t.variadic
}

function goreflect_type_chan_dir(t: ReflectType) -> integer {
    return t.chan_dir
}

function goreflect_type_assignable_to(t: ReflectType, u: ReflectType) -> boolean {
    if t.kind == GOREFLECT_INVALID or u.kind == GOREFLECT_INVALID then {
        return goreflect_type_identical(t, u)
    }
    if goreflect_type_identical(t, u) then { return true }
    if u.kind == GOREFLECT_INTERFACE then {
        return goreflect_type_implements(t, u)
    }
    if t.kind == GOREFLECT_CHAN and u.kind == GOREFLECT_CHAN then {
        if t.chan_dir == GOREFLECT_BOTHDIR and (u.chan_dir == GOREFLECT_SENDDIR or u.chan_dir == GOREFLECT_RECVDIR) and goreflect_type_identical(goreflect_elem_or_invalid(t), goreflect_elem_or_invalid(u)) then {
            if t.name.length() == 0 or u.name.length() == 0 then { return true }
        }
    }
    if t.kind == u.kind and (t.name.length() == 0 or u.name.length() == 0) then {
        return goreflect_underlying_identical(t, u, false)
    }
    return false
}

function goreflect_type_identical(a: ReflectType, b: ReflectType) -> boolean {
    if a.kind != b.kind then { return false }
    if a.name != b.name or a.pkg_path != b.pkg_path then { return false }
    if a.name.length() > 0 then { return true }
    if a.kind == GOREFLECT_PTR or a.kind == GOREFLECT_SLICE then {
        return goreflect_type_identical(goreflect_elem_or_invalid(a), goreflect_elem_or_invalid(b))
    }
    if a.kind == GOREFLECT_ARRAY then {
        return a.len == b.len and goreflect_type_identical(goreflect_elem_or_invalid(a), goreflect_elem_or_invalid(b))
    }
    if a.kind == GOREFLECT_MAP then {
        return goreflect_type_identical(goreflect_key_or_invalid(a), goreflect_key_or_invalid(b)) and goreflect_type_identical(goreflect_elem_or_invalid(a), goreflect_elem_or_invalid(b))
    }
    if a.kind == GOREFLECT_CHAN then {
        return a.chan_dir == b.chan_dir and goreflect_type_identical(goreflect_elem_or_invalid(a), goreflect_elem_or_invalid(b))
    }
    if a.kind == GOREFLECT_STRUCT then {
        if a.fields.length() != b.fields.length() then { return false }
        let mutable i = 0
        while i < a.fields.length() {
            let fa = a.fields[i]
            let fb = b.fields[i]
            if fa.name != fb.name then { return false }
            if fa.pkg_path != fb.pkg_path then { return false }
            if fa.tag != fb.tag or fa.anonymous != fb.anonymous then { return false }
            if not goreflect_type_identical(fa.type_node, fb.type_node) then { return false }
            i += 1
        }
        return true
    }
    if a.kind == GOREFLECT_FUNC then {
        if a.in_types.length() != b.in_types.length() or a.out_types.length() != b.out_types.length() then { return false }
        if a.variadic != b.variadic then { return false }
        let mutable i = 0
        while i < a.in_types.length() {
            if not goreflect_type_identical(a.in_types[i], b.in_types[i]) then { return false }
            i += 1
        }
        i = 0
        while i < a.out_types.length() {
            if not goreflect_type_identical(a.out_types[i], b.out_types[i]) then { return false }
            i += 1
        }
        return true
    }
    if a.kind == GOREFLECT_INTERFACE then {
        return goreflect_interface_identical(a, b)
    }
    return true
}

function goreflect_type_convertible_to(t: ReflectType, u: ReflectType) -> boolean {
    if t.kind == GOREFLECT_INVALID or u.kind == GOREFLECT_INVALID then {
        return goreflect_type_identical(t, u)
    }
    if goreflect_type_assignable_to(t, u) then { return true }
    if goreflect_underlying_identical(t, u, true) then { return true }
    let t_int = goreflect_kind_is_integer(t.kind)
    let u_int = goreflect_kind_is_integer(u.kind)
    let t_float = goreflect_kind_is_float(t.kind)
    let u_float = goreflect_kind_is_float(u.kind)
    if (t_int or t_float) and (u_int or u_float) then { return true }
    if goreflect_kind_is_complex(t.kind) and goreflect_kind_is_complex(u.kind) then { return true }
    if t_int and u.kind == GOREFLECT_STRING then { return true }
    if t.kind == GOREFLECT_STRING and u.kind == GOREFLECT_SLICE then {
        let elem = goreflect_elem_or_invalid(u)
        if elem.kind == GOREFLECT_UINT8 or elem.kind == GOREFLECT_INT32 then { return true }
    }
    if t.kind == GOREFLECT_SLICE and u.kind == GOREFLECT_STRING then {
        let elem = goreflect_elem_or_invalid(t)
        if elem.kind == GOREFLECT_UINT8 or elem.kind == GOREFLECT_INT32 then { return true }
    }
    if t.kind == GOREFLECT_SLICE and u.kind == GOREFLECT_ARRAY then {
        return goreflect_type_identical(goreflect_elem_or_invalid(t), goreflect_elem_or_invalid(u))
    }
    if t.kind == GOREFLECT_SLICE and u.kind == GOREFLECT_PTR then {
        let ptr_elem = goreflect_elem_or_invalid(u)
        if ptr_elem.kind == GOREFLECT_ARRAY then {
            return goreflect_type_identical(goreflect_elem_or_invalid(t), goreflect_elem_or_invalid(ptr_elem))
        }
    }
    if t.kind == GOREFLECT_PTR and u.kind == GOREFLECT_PTR and t.name.length() == 0 and u.name.length() == 0 then {
        return goreflect_underlying_identical(goreflect_elem_or_invalid(t), goreflect_elem_or_invalid(u), true)
    }
    return false
}

function goreflect_type_implements(t: ReflectType, u: ReflectType) -> boolean {
    if u.kind != GOREFLECT_INTERFACE then { return false }
    if u.methods.length() == 0 and u.embeddeds.length() == 0 then { return true }
    let mutable i = 0
    while i < u.methods.length() {
        let required = u.methods[i]
        let found = goreflect_type_method_by_name(t, required.name)
        if not found.ok then { return false }
        if not goreflect_type_identical(found.method.type_node, required.type_node) then { return false }
        i += 1
    }
    i = 0
    while i < u.embeddeds.length() {
        let embedded = u.embeddeds[i]
        if embedded.kind == GOREFLECT_INTERFACE then {
            if not goreflect_type_implements(t, embedded) then { return false }
        } else {
            return false
        }
        i += 1
    }
    return true
}

function goreflect_type_can_seq(t: ReflectType) -> boolean {
    if goreflect_kind_is_integer(t.kind) then { return true }
    if t.kind == GOREFLECT_ARRAY or t.kind == GOREFLECT_SLICE or t.kind == GOREFLECT_CHAN or t.kind == GOREFLECT_STRING or t.kind == GOREFLECT_MAP then { return true }
    if t.kind == GOREFLECT_FUNC then { return goreflect_can_range_func(t, 1) }
    if t.kind == GOREFLECT_PTR then {
        let elem = goreflect_elem_or_invalid(t)
        return elem.kind == GOREFLECT_ARRAY
    }
    return false
}
function goreflect_type_can_seq2(t: ReflectType) -> boolean {
    if t.kind == GOREFLECT_ARRAY or t.kind == GOREFLECT_SLICE or t.kind == GOREFLECT_STRING or t.kind == GOREFLECT_MAP then { return true }
    if t.kind == GOREFLECT_FUNC then { return goreflect_can_range_func(t, 2) }
    if t.kind == GOREFLECT_PTR then {
        let elem = goreflect_elem_or_invalid(t)
        return elem.kind == GOREFLECT_ARRAY
    }
    return false
}

function goreflect_type_overflow_int(t: ReflectType, x: integer) -> boolean {
    if t.kind == GOREFLECT_INT8 then { return x < -128 or x > 127 }
    if t.kind == GOREFLECT_INT16 then { return x < -32768 or x > 32767 }
    if t.kind == GOREFLECT_INT32 then { return x < -2147483648 or x > 2147483647 }
    return false
}
function goreflect_type_overflow_uint(t: ReflectType, x: integer) -> boolean {
    if t.kind == GOREFLECT_UINT8 then { return x < 0 or x > 255 }
    if t.kind == GOREFLECT_UINT16 then { return x < 0 or x > 65535 }
    if t.kind == GOREFLECT_UINT32 then { return x < 0 or x > 4294967295 }
    if t.kind == GOREFLECT_UINT or t.kind == GOREFLECT_UINT64 or t.kind == GOREFLECT_UINTPTR then { return x < 0 }
    return false
}
function goreflect_type_overflow_float(t: ReflectType, x: float) -> boolean {
    if t.kind == GOREFLECT_FLOAT32 then { return goreflect_overflow_float32(x) }
    return false
}
function goreflect_type_overflow_complex(t: ReflectType, x: float) -> boolean {
    if t.kind == GOREFLECT_COMPLEX64 then { return goreflect_overflow_float32(x) }
    return false
}

function goreflect_type_for(kind: integer) -> ReflectType {
    return goreflect_kind_type(kind)
}

record ReflectTagLookup {
    value: string,
    ok: boolean,
}


function goreflect_hex_digit(c: integer) -> integer {
    if c >= 48 and c <= 57 then { return c - 48 }
    if c >= 97 and c <= 102 then { return c - 87 }
    if c >= 65 and c <= 70 then { return c - 55 }
    return -1
}

function goreflect_struct_tag_lookup(tag: ReflectStructTag, key: string) -> ReflectTagLookup {
    let text = tag.text
    let mutable i = 0
    while i < text.length() {
        while i < text.length() and (text[i] == ' ' or (text[i] as integer) == 9) {
            i += 1
        }
        if i >= text.length() then { break }
        let name_start = i
        let mutable valid = true
        while i < text.length() and (text[i] as integer) > 32 and (text[i] as integer) != 58 and (text[i] as integer) != 34 and (text[i] as integer) != 127 {
            i += 1
        }
        let name = text[from name_start until i]
        if name.length() == 0 then {
            valid = false
        }
        if i < text.length() and text[i] == ':' then {
            i += 1
            if i >= text.length() or text[i] != '"' then {
                valid = false
            } else {
                i += 1
                let mutable value = new_string_builder()
                let mutable closed = false
                while i < text.length() {
                    let ch = text[i]
                    if ch == '\\' then {
                        if i + 1 >= text.length() then {
                            valid = false
                            i += 1
                        } else {
                            i += 1
                            let esc = text[i]
                            if esc == 'a' then { value.append_char((7 as character)) }
                            else if esc == 'b' then { value.append_char((8 as character)) }
                            else if esc == 'f' then { value.append_char((12 as character)) }
                            else if esc == 'n' then { value.append_char('\n') }
                            else if esc == 'r' then { value.append_char('\r') }
                            else if esc == 't' then { value.append_char('\t') }
                            else if esc == 'v' then { value.append_char((11 as character)) }
                            else if esc == 'x' then {
                                if i + 2 >= text.length() then {
                                    valid = false
                                    i += 1
                                } else {
                                    let h1 = goreflect_hex_digit(text[i + 1] as integer)
                                    let h2 = goreflect_hex_digit(text[i + 2] as integer)
                                    if h1 < 0 or h2 < 0 then {
                                        valid = false
                                    } else {
                                        value.append_char((h1 * 16 + h2) as character)
                                    }
                                    i += 2
                                }
                            } else if esc == 'u' then {
                                if i + 4 >= text.length() then {
                                    valid = false
                                    i += 1
                                } else {
                                    let mutable code = 0
                                    let mutable u = 1
                                    while u <= 4 {
                                        let h = goreflect_hex_digit(text[i + u] as integer)
                                        if h < 0 then { valid = false } else { code = code * 16 + h }
                                        u += 1
                                    }
                                    if valid and utf8.is_valid_scalar(code) then { value.append_char(code as character) } else { valid = false }
                                    i += 4
                                }
                            } else if esc == 'U' then {
                                if i + 8 >= text.length() then {
                                    valid = false
                                    i += 1
                                } else {
                                    let mutable code = 0
                                    let mutable u = 1
                                    while u <= 8 {
                                        let h = goreflect_hex_digit(text[i + u] as integer)
                                        if h < 0 then { valid = false } else { code = code * 16 + h }
                                        u += 1
                                    }
                                    if valid and utf8.is_valid_scalar(code) then { value.append_char(code as character) } else { valid = false }
                                    i += 8
                                }
                            } else if esc == '"' or esc == '\\' then {
                                value.append_char(esc)
                            } else if esc >= 48 and esc <= 55 then {
                                let mutable code = esc as integer - 48
                                let mutable o = 1
                                while o < 3 and i + 1 < text.length() and (text[i + 1] as integer) >= 48 and (text[i + 1] as integer) <= 55 {
                                    code = code * 8 + ((text[i + 1] as integer) - 48)
                                    i += 1
                                    o += 1
                                }
                                if code > 255 then { valid = false } else { value.append_char(code as character) }
                            } else {
                                valid = false
                            }
                        }
                    } else if ch == '"' then {
                        closed = true
                    } else if (ch as integer) < 32 or (ch as integer) == 127 then {
                        valid = false
                    } else {
                        value.append_char(ch)
                    }
                    if closed then { break }
                    i += 1
                }
                if closed then { i += 1 } else { valid = false }
                if not valid then {
                    return ReflectTagLookup(value: "", ok: false)
                }
                if name == key then {
                    return ReflectTagLookup(value: value.to_string(), ok: true)
                }
            }
        }
        if not valid then {
            return ReflectTagLookup(value: "", ok: false)
        }
    }
    return ReflectTagLookup(value: "", ok: false)
}

function goreflect_struct_tag_get(tag: ReflectStructTag, key: string) -> string {
    let found = goreflect_struct_tag_lookup(tag, key)
    if found.ok then { return found.value }
    return ""
}

// --- Dynamic values ---

function goreflect_value_of_int(type_node: ReflectType, x: integer) -> ReflectValue {
    let mutable k = type_node.kind
    if k == GOREFLECT_INVALID then { k = GOREFLECT_INT }
    return ReflectValue(kind: k, type_node: type_node, valid: true, int_value: x, float_value: 0.0, bool_value: false, string_value: "", bytes_value: _runtime_bytes_new(0), items: [], fields: [], addressable: false, nil: false, func_value: Option.none, cap_value: 0, closed: false, pending: Option.none, has_pending: false, recv_waiters: 0, elem_value: Option.none, func_impl: Option.none, imag_value: 0.0)
}

function goreflect_value_of_string(type_node: ReflectType, x: string) -> ReflectValue {
    let mutable k = type_node.kind
    if k == GOREFLECT_INVALID then { k = GOREFLECT_STRING }
    return ReflectValue(kind: k, type_node: type_node, valid: true, int_value: 0, float_value: 0.0, bool_value: false, string_value: x, bytes_value: _runtime_bytes_new(0), items: [], fields: [], addressable: false, nil: false, func_value: Option.none, cap_value: 0, closed: false, pending: Option.none, has_pending: false, recv_waiters: 0, elem_value: Option.none, func_impl: Option.none, imag_value: 0.0)
}

function goreflect_value_of_bool(type_node: ReflectType, x: boolean) -> ReflectValue {
    let mutable k = type_node.kind
    if k == GOREFLECT_INVALID then { k = GOREFLECT_BOOL }
    return ReflectValue(kind: k, type_node: type_node, valid: true, int_value: 0, float_value: 0.0, bool_value: x, string_value: "", bytes_value: _runtime_bytes_new(0), items: [], fields: [], addressable: false, nil: false, func_value: Option.none, cap_value: 0, closed: false, pending: Option.none, has_pending: false, recv_waiters: 0, elem_value: Option.none, func_impl: Option.none, imag_value: 0.0)
}

function goreflect_value_of_float(type_node: ReflectType, x: float) -> ReflectValue {
    let mutable k = type_node.kind
    if k == GOREFLECT_INVALID then { k = GOREFLECT_FLOAT64 }
    return ReflectValue(kind: k, type_node: type_node, valid: true, int_value: 0, float_value: x, bool_value: false, string_value: "", bytes_value: _runtime_bytes_new(0), items: [], fields: [], addressable: false, nil: false, func_value: Option.none, cap_value: 0, closed: false, pending: Option.none, has_pending: false, recv_waiters: 0, elem_value: Option.none, func_impl: Option.none, imag_value: 0.0)
}

function goreflect_value_invalid() -> ReflectValue {
    return ReflectValue(kind: GOREFLECT_INVALID, type_node: goreflect_kind_type(GOREFLECT_INVALID), valid: false, int_value: 0, float_value: 0.0, bool_value: false, string_value: "", bytes_value: _runtime_bytes_new(0), items: [], fields: [], addressable: false, nil: false, func_value: Option.none, cap_value: 0, closed: false, pending: Option.none, has_pending: false, recv_waiters: 0, elem_value: Option.none, func_impl: Option.none, imag_value: 0.0)
}

function goreflect_value_is_valid(v: ReflectValue) -> boolean {
    return v.valid
}

function goreflect_value_kind(v: ReflectValue) -> integer {
    return v.kind
}

function goreflect_value_type(v: ReflectValue) -> ReflectType {
    return v.type_node
}

function goreflect_value_bool(v: ReflectValue) -> boolean {
    return v.bool_value
}

function goreflect_value_int(v: ReflectValue) -> integer {
    return v.int_value
}

function goreflect_value_int64(v: ReflectValue) -> integer {
    return v.int_value
}

function goreflect_value_uint(v: ReflectValue) -> integer {
    return v.int_value
}

function goreflect_value_uint64(v: ReflectValue) -> integer {
    return v.int_value
}

function goreflect_value_float(v: ReflectValue) -> float {
    return v.float_value
}

function goreflect_value_string(v: ReflectValue) -> string {
    return v.string_value
}

function goreflect_value_bytes(v: ReflectValue) -> Bytes {
    if v.kind == GOREFLECT_STRING then { return _runtime_bytes_from_string(v.string_value) }
    if v.kind == GOREFLECT_SLICE or v.kind == GOREFLECT_ARRAY then {
        if _runtime_bytes_length(v.bytes_value) > 0 then { return v.bytes_value }
        let out = _runtime_bytes_new(v.items.length())
        let mutable i = 0
        while i < v.items.length() {
            _runtime_bytes_set(out, i, v.items[i].int_value & 255)
            i += 1
        }
        return out
    }
    return _runtime_bytes_new(0)
}

function bytes_from_text(text: string) -> Bytes {
    return _runtime_bytes_from_string(text)
}

function goreflect_value_len(v: ReflectValue) -> integer {
    if v.kind == GOREFLECT_STRING then {
        return _runtime_bytes_length(_runtime_bytes_from_string(v.string_value))
    }
    if v.kind == GOREFLECT_SLICE or v.kind == GOREFLECT_ARRAY then { return v.items.length() }
    if v.kind == GOREFLECT_MAP then { return v.fields.length() }
    if v.kind == GOREFLECT_CHAN then { return v.items.length() }
    return 0
}

function goreflect_value_cap(v: ReflectValue) -> integer {
    if v.kind == GOREFLECT_CHAN then { return v.cap_value }
    if v.kind == GOREFLECT_SLICE or v.kind == GOREFLECT_ARRAY then {
        if v.cap_value > v.items.length() then { return v.cap_value }
        return v.items.length()
    }
    return goreflect_value_len(v)
}

function goreflect_value_index(v: ReflectValue, i: integer) -> ReflectValue {
    if v.kind == GOREFLECT_SLICE or v.kind == GOREFLECT_ARRAY then {
        if i >= 0 and i < v.items.length() then { return v.items[i] }
        return goreflect_value_invalid()
    }
    if v.kind == GOREFLECT_STRING then {
        let data = _runtime_bytes_from_string(v.string_value)
        if i < 0 or i >= _runtime_bytes_length(data) then { return goreflect_value_invalid() }
        return goreflect_value_of_int(goreflect_kind_type(GOREFLECT_UINT8), _runtime_bytes_get(data, i) & 255)
    }
    return goreflect_value_invalid()
}

function ReflectiveStringChar(code: integer) -> ReflectValue {
    return goreflect_value_of_int(goreflect_kind_type(GOREFLECT_UINT8), code)
}

function goreflect_value_map_index(v: ReflectValue, key: string) -> ReflectValue {
    let mutable i = 0
    while i < v.fields.length() {
        if v.fields[i].name == key then { return v.fields[i].value }
        i += 1
    }
    return ReflectValue(kind: GOREFLECT_INVALID, type_node: goreflect_kind_type(GOREFLECT_INVALID), valid: false, int_value: 0, float_value: 0.0, bool_value: false, string_value: "", bytes_value: _runtime_bytes_new(0), items: [], fields: [], addressable: false, nil: true, func_value: Option.none, cap_value: 0, closed: false, pending: Option.none, has_pending: false, recv_waiters: 0, elem_value: Option.none, func_impl: Option.none, imag_value: 0.0)
}

function goreflect_value_map_keys(v: ReflectValue) -> [ReflectValue] {
    let mutable out: [ReflectValue] = []
    let mutable i = 0
    while i < v.fields.length() {
        out.push(goreflect_value_of_string(goreflect_kind_type(GOREFLECT_STRING), v.fields[i].name))
        i += 1
    }
    return out
}

function goreflect_value_field_by_name(v: ReflectValue, name: string) -> ReflectValue {
    let mutable i = 0
    while i < v.fields.length() {
        if v.fields[i].name == name then { return v.fields[i].value }
        i += 1
    }
    return goreflect_value_invalid()
}

function goreflect_value_num_field(v: ReflectValue) -> integer {
    return v.fields.length()
}

function goreflect_value_field(v: ReflectValue, i: integer) -> ReflectValue {
    return v.fields[i].value
}

function goreflect_value_is_nil(v: ReflectValue) -> boolean {
    return v.nil
}

function goreflect_value_is_zero(v: ReflectValue) -> boolean {
    if v.kind == GOREFLECT_INVALID then { return true }
    if goreflect_kind_is_integer(v.kind) then { return v.int_value == 0 }
    if v.kind == GOREFLECT_FLOAT32 or v.kind == GOREFLECT_FLOAT64 then { return v.float_value == 0.0 }
    if v.kind == GOREFLECT_COMPLEX64 or v.kind == GOREFLECT_COMPLEX128 then { return v.float_value == 0.0 and v.imag_value == 0.0 }
    if v.kind == GOREFLECT_BOOL then { return not v.bool_value }
    if v.kind == GOREFLECT_STRING then { return v.string_value.length() == 0 }
    if v.kind == GOREFLECT_PTR or v.kind == GOREFLECT_CHAN or v.kind == GOREFLECT_FUNC or v.kind == GOREFLECT_INTERFACE or v.kind == GOREFLECT_MAP or v.kind == GOREFLECT_SLICE or v.kind == GOREFLECT_UNSAFEPOINTER then {
        return v.nil
    }
    if v.kind == GOREFLECT_ARRAY then {
        if v.items.length() != v.type_node.len then { return false }
        let mutable i = 0
        while i < v.items.length() {
            if not goreflect_value_is_zero(v.items[i]) then { return false }
            i += 1
        }
        return true
    }
    if v.kind == GOREFLECT_STRUCT then {
        let mutable i = 0
        while i < v.fields.length() {
            if not goreflect_value_is_zero(v.fields[i].value) then { return false }
            i += 1
        }
        return true
    }
    return false
}

function goreflect_value_can_addr(v: ReflectValue) -> boolean { return v.addressable }
function goreflect_value_can_set(v: ReflectValue) -> boolean { return v.addressable }
function goreflect_value_can_interface(v: ReflectValue) -> boolean { return not v.nil }
function goreflect_value_interface(v: ReflectValue) -> integer { return v.int_value }

function goreflect_value_set_int(v: ReflectValue, x: integer) -> ReflectValue {
    let mutable out = goreflect_clone_value(v)
    out.int_value = x
    out.valid = true
    return out
}
function goreflect_value_set_string(v: ReflectValue, x: string) -> ReflectValue {
    let mutable out = goreflect_clone_value(v)
    out.string_value = x
    out.valid = true
    return out
}
function goreflect_value_set_bool(v: ReflectValue, x: boolean) -> ReflectValue {
    let mutable out = goreflect_clone_value(v)
    out.bool_value = x
    out.valid = true
    return out
}
function goreflect_value_set_float(v: ReflectValue, x: float) -> ReflectValue {
    let mutable out = goreflect_clone_value(v)
    out.float_value = x
    out.valid = true
    return out
}

function goreflect_zero(t: ReflectType) -> ReflectValue {
    if t.kind == GOREFLECT_INVALID then { return goreflect_value_invalid() }
    if t.kind == GOREFLECT_BOOL then { return goreflect_value_of_bool(t, false) }
    if t.kind == GOREFLECT_STRING then { return goreflect_value_of_string(t, "") }
    if t.kind == GOREFLECT_FLOAT32 or t.kind == GOREFLECT_FLOAT64 then { return goreflect_value_of_float(t, 0.0) }
    if goreflect_kind_is_integer(t.kind) then { return goreflect_value_of_int(t, 0) }
    if t.kind == GOREFLECT_COMPLEX64 or t.kind == GOREFLECT_COMPLEX128 then {
        let mutable v = goreflect_value_of_int(t, 0)
        v.kind = t.kind
        v.float_value = 0.0
        v.imag_value = 0.0
        return v
    }
    if t.kind == GOREFLECT_ARRAY then {
        let mutable v = goreflect_value_invalid()
        v.kind = GOREFLECT_ARRAY
        v.type_node = t
        v.valid = true
        let elem = goreflect_elem_or_invalid(t)
        let mutable i = 0
        while i < t.len {
            v.items.push(goreflect_zero(elem))
            i += 1
        }
        return v
    }
    if t.kind == GOREFLECT_STRUCT then {
        let mutable v = goreflect_value_invalid()
        v.kind = GOREFLECT_STRUCT
        v.type_node = t
        v.valid = true
        let mutable i = 0
        while i < t.fields.length() {
            v.fields.push(ReflectFieldValue(name: t.fields[i].name, value: goreflect_zero(t.fields[i].type_node)))
            i += 1
        }
        return v
    }
    if t.kind == GOREFLECT_PTR or t.kind == GOREFLECT_CHAN or t.kind == GOREFLECT_MAP or t.kind == GOREFLECT_INTERFACE or t.kind == GOREFLECT_FUNC or t.kind == GOREFLECT_SLICE or t.kind == GOREFLECT_UNSAFEPOINTER then {
        let mutable v = goreflect_value_of_int(t, 0)
        v.kind = t.kind
        v.type_node = t
        v.nil = true
        return v
    }
    let mutable v = goreflect_value_of_int(t, 0)
    v.kind = t.kind
    v.type_node = t
    return v
}

function goreflect_deep_equal(a: ReflectValue, b: ReflectValue) -> boolean {
    if not a.valid and not b.valid then { return true }
    if not a.valid or not b.valid then { return false }
    if a.kind != b.kind then { return false }
    if not goreflect_type_identical(a.type_node, b.type_node) then { return false }
    if a.kind == GOREFLECT_BOOL then { return a.bool_value == b.bool_value }
    if a.kind == GOREFLECT_STRING then { return a.string_value == b.string_value }
    if goreflect_kind_is_integer(a.kind) then { return a.int_value == b.int_value }
    if a.kind == GOREFLECT_FLOAT32 or a.kind == GOREFLECT_FLOAT64 then { return a.float_value == b.float_value }
    if a.kind == GOREFLECT_COMPLEX64 or a.kind == GOREFLECT_COMPLEX128 then {
        return a.float_value == b.float_value and a.imag_value == b.imag_value
    }
    if a.kind == GOREFLECT_SLICE then {
        if a.nil or b.nil then { return a.nil and b.nil }
        if a.items.length() != b.items.length() then { return false }
        let mutable i = 0
        while i < a.items.length() {
            if not goreflect_deep_equal(a.items[i], b.items[i]) then { return false }
            i += 1
        }
        return true
    }
    if a.kind == GOREFLECT_ARRAY then {
        if a.items.length() != b.items.length() then { return false }
        let mutable i = 0
        while i < a.items.length() {
            if not goreflect_deep_equal(a.items[i], b.items[i]) then { return false }
            i += 1
        }
        return true
    }
    if a.kind == GOREFLECT_MAP then {
        if a.nil or b.nil then { return a.nil and b.nil }
        if a.fields.length() != b.fields.length() then { return false }
        let mutable i = 0
        while i < a.fields.length() {
            let entry = a.fields[i]
            let mutable found = false
            let mutable j = 0
            while j < b.fields.length() {
                if b.fields[j].name == entry.name then {
                    if not goreflect_deep_equal(entry.value, b.fields[j].value) then { return false }
                    found = true
                    break
                }
                j += 1
            }
            if not found then { return false }
            i += 1
        }
        return true
    }
    if a.kind == GOREFLECT_STRUCT then {
        if a.fields.length() != b.fields.length() then { return false }
        let mutable i = 0
        while i < a.fields.length() {
            if not goreflect_deep_equal(a.fields[i].value, b.fields[i].value) then { return false }
            i += 1
        }
        return true
    }
    if a.kind == GOREFLECT_PTR then {
        if a.nil or b.nil then { return a.nil and b.nil }
        if a.int_value != 0 and a.int_value == b.int_value then { return true }
        when a.elem_value is {
            Option.some(value: ae) => {
                when b.elem_value is {
                    Option.some(value: be) => { return goreflect_deep_equal(ae, be) }
                    Option.none => { return false }
                }
            }
            Option.none => { return false }
        }
        return false
    }
    if a.kind == GOREFLECT_CHAN or a.kind == GOREFLECT_UNSAFEPOINTER then {
        if a.nil or b.nil then { return a.nil and b.nil }
        return a.int_value != 0 and a.int_value == b.int_value
    }
    if a.kind == GOREFLECT_FUNC then {
        return a.nil and b.nil
    }
    if a.kind == GOREFLECT_INTERFACE then {
        if a.nil or b.nil then { return a.nil and b.nil }
        when a.elem_value is {
            Option.some(value: ae) => {
                when b.elem_value is {
                    Option.some(value: be) => { return goreflect_deep_equal(ae, be) }
                    Option.none => { return false }
                }
            }
            Option.none => { }
        }
        return a.int_value == b.int_value
    }
    return false
}

function goreflect_indirect(v: ReflectValue) -> ReflectValue {
    if v.kind == GOREFLECT_PTR then {
        if v.nil then { return goreflect_value_invalid() }
        when v.elem_value is {
            Option.some(value: inner) => { return inner }
            Option.none => { return goreflect_value_invalid() }
        }
    }
    return v
}

function goreflect_new_at(t: ReflectType) -> ReflectValue {
    let mutable v = goreflect_zero(t)
    v.addressable = true
    return v
}

function goreflect_new(t: ReflectType) -> ReflectValue {
    return goreflect_new_at(t)
}

function goreflect_make_slice(t: ReflectType, length: integer, capacity: integer) -> ReflectValue {
    let mutable items: [ReflectValue] = []
    let elem_t = goreflect_type_elem(t)
    let mutable i = 0
    while i < length {
        items.push(goreflect_zero(elem_t))
        i += 1
    }
    let mutable v = goreflect_zero(t)
    v.items = items
    v.nil = false
    v.cap_value = capacity
    if v.cap_value < length then { v.cap_value = length }
    v.int_value = goreflect_register_handle(v)
    return v
}

function goreflect_make_map(t: ReflectType) -> ReflectValue {
    let mutable v = goreflect_zero(t)
    v.fields = []
    v.nil = false
    v.int_value = goreflect_register_handle(v)
    return v
}

function goreflect_make_map_with_size(t: ReflectType, size: integer) -> ReflectValue {
    return goreflect_make_map(t)
}

function goreflect_slice_capacity(v: ReflectValue) -> integer {
    if v.kind == GOREFLECT_ARRAY then { return v.items.length() }
    if v.cap_value > v.items.length() then { return v.cap_value }
    return v.items.length()
}

function goreflect_slice(v: ReflectValue, low: integer, high: integer) -> ReflectValue {
    if v.kind == GOREFLECT_STRING then {
        let data = _runtime_bytes_from_string(v.string_value)
        if low < 0 or high < low or high > _runtime_bytes_length(data) then { return goreflect_value_invalid() }
        let sliced = _runtime_bytes_slice(data, low, high)
        let converted = _runtime_bytes_to_string(sliced)
        if converted is string then {
            return goreflect_value_of_string(v.type_node, converted)
        }
        return goreflect_value_invalid()
    }
    if v.kind != GOREFLECT_SLICE and v.kind != GOREFLECT_ARRAY then { return goreflect_value_invalid() }
    let cap = goreflect_slice_capacity(v)
    if low < 0 or high < low or high > cap then { return goreflect_value_invalid() }
    let mutable result_type = v.type_node
    if v.kind == GOREFLECT_ARRAY then {
        result_type = goreflect_slice_of(goreflect_elem_or_invalid(v.type_node))
    }
    let mutable out = goreflect_zero(result_type)
    out.kind = GOREFLECT_SLICE
    out.type_node = result_type
    out.valid = true
    out.nil = v.nil and high == low and low == 0
    out.cap_value = cap - low
    let elem = goreflect_elem_or_invalid(result_type)
    let mutable i = low
    while i < high {
        if i < v.items.length() then {
            out.items.push(v.items[i])
        } else {
            out.items.push(goreflect_zero(elem))
        }
        i += 1
    }
    return out
}

function goreflect_to_float32(x: float) -> float {
    let bits = math_f32_bits_from_float(x) as integer
    return math_f32_from_bits(bits) as float
}

function goreflect_rune_to_string(code: integer) -> string {
    let mutable builder = new_string_builder()
    if utf8.is_valid_scalar(code) then {
        builder.append_char(code as character)
    } else {
        builder.append_char(utf8.replacement_character())
    }
    return builder.to_string()
}

function goreflect_convert(v: ReflectValue, t: ReflectType) -> ReflectValue {
    if t.kind == GOREFLECT_INVALID then { return goreflect_value_invalid() }
    if v.kind == t.kind and goreflect_type_identical(v.type_node, t) then {
        let mutable same = goreflect_clone_value(v)
        same.type_node = t
        return same
    }
    let t_int = goreflect_kind_is_integer(t.kind)
    let t_float = goreflect_kind_is_float(t.kind)
    let v_int = goreflect_kind_is_integer(v.kind)
    let v_float = goreflect_kind_is_float(v.kind)
    if t_int then {
        if v_int then {
            return goreflect_value_of_int(t, goreflect_truncate_int(t.kind, v.int_value))
        }
        if v_float then {
            return goreflect_value_of_int(t, goreflect_truncate_int(t.kind, v.float_value as integer))
        }
    }
    if t_float then {
        let mutable f = v.float_value
        if v_int then { f = v.int_value as float }
        if v_float or v_int then {
            if t.kind == GOREFLECT_FLOAT32 then { f = goreflect_to_float32(f) }
            return goreflect_value_of_float(t, f)
        }
    }
    if goreflect_kind_is_complex(t.kind) and goreflect_kind_is_complex(v.kind) then {
        let mutable out = goreflect_zero(t)
        let mutable re = v.float_value
        let mutable im = v.imag_value
        if t.kind == GOREFLECT_COMPLEX64 then {
            re = goreflect_to_float32(re)
            im = goreflect_to_float32(im)
        }
        out.float_value = re
        out.imag_value = im
        return out
    }
    if t.kind == GOREFLECT_STRING and v_int then {
        return goreflect_value_of_string(t, goreflect_rune_to_string(v.int_value))
    }
    if t.kind == GOREFLECT_STRING and (v.kind == GOREFLECT_SLICE or v.kind == GOREFLECT_ARRAY) then {
        let elem = goreflect_elem_or_invalid(v.type_node)
        if elem.kind == GOREFLECT_UINT8 then {
            let data = _runtime_bytes_new(v.items.length())
            let mutable i = 0
            while i < v.items.length() {
                _runtime_bytes_set(data, i, v.items[i].int_value & 255)
                i += 1
            }
            let converted = _runtime_bytes_to_string(data)
            if converted is string then {
                return goreflect_value_of_string(t, converted)
            }
            return goreflect_value_of_string(t, "")
        }
        if elem.kind == GOREFLECT_INT32 then {
            let mutable builder = new_string_builder()
            let mutable i = 0
            while i < v.items.length() {
                let code = v.items[i].int_value
                if utf8.is_valid_scalar(code) then {
                    builder.append_char(code as character)
                } else {
                    builder.append_char(utf8.replacement_character())
                }
                i += 1
            }
            return goreflect_value_of_string(t, builder.to_string())
        }
    }
    if v.kind == GOREFLECT_STRING and t.kind == GOREFLECT_SLICE then {
        let elem = goreflect_elem_or_invalid(t)
        if elem.kind == GOREFLECT_UINT8 then {
            let data = _runtime_bytes_from_string(v.string_value)
            let mutable out = goreflect_zero(t)
            out.kind = GOREFLECT_SLICE
            out.type_node = t
            out.valid = true
            out.nil = false
            out.cap_value = _runtime_bytes_length(data)
            let mutable i = 0
            while i < _runtime_bytes_length(data) {
                out.items.push(goreflect_value_of_int(elem, _runtime_bytes_get(data, i) & 255))
                i += 1
            }
            return out
        }
        if elem.kind == GOREFLECT_INT32 then {
            let mutable out = goreflect_zero(t)
            out.kind = GOREFLECT_SLICE
            out.type_node = t
            out.valid = true
            out.nil = false
            out.cap_value = v.string_value.length()
            let mutable i = 0
            while i < v.string_value.length() {
                out.items.push(goreflect_value_of_int(elem, v.string_value[i] as integer))
                i += 1
            }
            return out
        }
    }
    if v.kind == GOREFLECT_SLICE and t.kind == GOREFLECT_ARRAY then {
        if goreflect_type_identical(goreflect_elem_or_invalid(v.type_node), goreflect_elem_or_invalid(t)) then {
            let mutable out = goreflect_zero(t)
            let mutable i = 0
            while i < out.items.length() and i < v.items.length() {
                out.items[i] = v.items[i]
                i += 1
            }
            return out
        }
    }
    if v.kind == GOREFLECT_SLICE and t.kind == GOREFLECT_PTR then {
        let arr_type = goreflect_elem_or_invalid(t)
        if arr_type.kind == GOREFLECT_ARRAY and goreflect_type_identical(goreflect_elem_or_invalid(v.type_node), goreflect_elem_or_invalid(arr_type)) then {
            let mutable arr_val = goreflect_zero(arr_type)
            let mutable i = 0
            while i < arr_val.items.length() and i < v.items.length() {
                arr_val.items[i] = v.items[i]
                i += 1
            }
            let mutable ptr = goreflect_value_addr(arr_val)
            ptr.type_node = t
            return ptr
        }
    }
    let mutable out = goreflect_clone_value(v)
    out.type_node = t
    out.kind = t.kind
    return out
}

function goreflect_type_assert(v: ReflectValue, t: ReflectType) -> ReflectValue {
    if goreflect_type_identical(v.type_node, t) then { return v }
    return goreflect_value_invalid()
}

function goreflect_append(slice_val: ReflectValue, values: [ReflectValue]) -> ReflectValue {
    if slice_val.kind != GOREFLECT_SLICE then { return slice_val }
    let mutable out = goreflect_clone_value(slice_val)
    let mutable items: [ReflectValue] = []
    let mutable i = 0
    while i < slice_val.items.length() {
        items.push(slice_val.items[i])
        i += 1
    }
    i = 0
    while i < values.length() {
        items.push(values[i])
        i += 1
    }
    let needed = items.length()
    if out.cap_value < needed then {
        let mutable cap = out.cap_value
        if cap < slice_val.items.length() then { cap = slice_val.items.length() }
        if cap == 0 then { cap = 1 }
        while cap < needed { cap = cap * 2 }
        out.cap_value = cap
    }
    out.items = items
    out.nil = false
    return out
}

function goreflect_copy(mutable dst: ReflectValue, src: ReflectValue) -> integer {
    let n = min_int(dst.items.length(), src.items.length())
    let mutable i = 0
    while i < n {
        dst.items[i] = src.items[i]
        i += 1
    }
    return n
}

function min_int(a: integer, b: integer) -> integer {
    if a < b then { return a }
    return b
}

function goreflect_swapper(mutable slice_val: ReflectValue) -> function(integer, integer) -> unit {
    if slice_val.kind != GOREFLECT_SLICE then {
        _runtime_fail("reflect: call of Swapper on non-slice Value")
    }
    let swap = function(i: integer, j: integer) {
        if i < 0 or j < 0 or i >= slice_val.items.length() or j >= slice_val.items.length() then {
            _runtime_fail("reflect: swap index out of range")
        }
        let tmp = slice_val.items[i]
        slice_val.items[i] = slice_val.items[j]
        slice_val.items[j] = tmp
    }
    return swap
}

function goreflect_ptr_to(t: ReflectType) -> ReflectType {
    return goreflect_pointer_to(t)
}

function goreflect_pointer_to_fn(t: ReflectType) -> ReflectType {
    return goreflect_pointer_to(t)
}

function goreflect_struct_field_is_exported(f: ReflectStructField) -> boolean {
    if f.name.length() == 0 then { return false }
    let ch = f.name[0]
    return ch >= 'A' and ch <= 'Z'
}

function goreflect_method_is_exported(m: ReflectMethod) -> boolean {
    if m.name.length() == 0 then { return false }
    let ch = m.name[0]
    return ch >= 'A' and ch <= 'Z'
}

record ReflectMethodValue {
    value: ReflectValue,
    ok: boolean,
}

function goreflect_value_method_by_name(v: ReflectValue, name: string) -> ReflectMethodValue {
    let found = goreflect_value_method_named(v, name)
    if found.valid then { return ReflectMethodValue(value: found, ok: true) }
    return ReflectMethodValue(value: goreflect_value_invalid(), ok: false)
}

function goreflect_map_iter_key(iter: ReflectMapIter) -> ReflectValue {
    if iter.index >= iter.entries.length() then { return goreflect_value_invalid() }
    return goreflect_value_of_string(goreflect_kind_type(GOREFLECT_STRING), iter.entries[iter.index].name)
}

function goreflect_map_iter_value(iter: ReflectMapIter) -> ReflectValue {
    if iter.index >= iter.entries.length() then { return goreflect_value_invalid() }
    return iter.entries[iter.index].value
}

function goreflect_map_iter_next(mutable iter: ReflectMapIter) {
    iter.index += 1
}

function goreflect_map_iter_reset(mutable iter: ReflectMapIter) {
    iter.index = 0
}

// --- Extended accessors (Go 1.26+ reflect surface) ---

record ReflectSliceHeader {
    data: integer,
    len: integer,
    cap: integer,
}

record ReflectStringHeader {
    data: integer,
    len: integer,
}

record ReflectSelectCase {
    chan: ReflectValue,
    dir: integer,
    send: ReflectValue,
}

record ReflectValueError {
    method: string,
    kind: integer,
}

function goreflect_value_error_string(e: ReflectValueError) -> string {
    return "reflect: call of " + e.method + " on " + goreflect_kind_string(e.kind) + " Value"
}

function goreflect_type_fields(t: ReflectType) -> [ReflectStructField] {
    return t.fields
}

function goreflect_type_methods(t: ReflectType) -> [ReflectMethod] {
    return t.methods
}

function goreflect_type_ins(t: ReflectType) -> [ReflectType] {
    return t.in_types
}

function goreflect_type_outs(t: ReflectType) -> [ReflectType] {
    return t.out_types
}

function goreflect_value_can_int(v: ReflectValue) -> boolean {
    return v.kind >= GOREFLECT_INT and v.kind <= GOREFLECT_INT64
}

function goreflect_value_can_uint(v: ReflectValue) -> boolean {
    return v.kind >= GOREFLECT_UINT and v.kind <= GOREFLECT_UINTPTR
}

function goreflect_value_can_float(v: ReflectValue) -> boolean {
    return v.kind == GOREFLECT_FLOAT32 or v.kind == GOREFLECT_FLOAT64
}

function goreflect_value_can_complex(v: ReflectValue) -> boolean {
    return v.kind == GOREFLECT_COMPLEX64 or v.kind == GOREFLECT_COMPLEX128
}

function goreflect_value_can_convert(v: ReflectValue, t: ReflectType) -> boolean {
    return goreflect_type_convertible_to(v.type_node, t)
}

function goreflect_value_convert(v: ReflectValue, t: ReflectType) -> ReflectValue {
    return goreflect_convert(v, t)
}

function goreflect_value_equal(a: ReflectValue, b: ReflectValue) -> boolean {
    return goreflect_deep_equal(a, b)
}

function goreflect_value_set_zero(v: ReflectValue) -> ReflectValue {
    let z = goreflect_zero(v.type_node)
    let mutable out = goreflect_clone_value(v)
    goreflect_copy_value_fields(out, z)
    out.type_node = v.type_node
    out.addressable = v.addressable
    return out
}

function goreflect_value_clear(v: ReflectValue) -> ReflectValue {
    return goreflect_value_set_zero(v)
}

function goreflect_int_bits(kind: integer) -> integer {
    if kind == GOREFLECT_INT8 or kind == GOREFLECT_UINT8 then { return 8 }
    if kind == GOREFLECT_INT16 or kind == GOREFLECT_UINT16 then { return 16 }
    if kind == GOREFLECT_INT32 or kind == GOREFLECT_UINT32 then { return 32 }
    return 64
}

function goreflect_value_overflow_int(v: ReflectValue, x: integer) -> boolean {
    let bits = goreflect_type_bits(v.type_node)
    if bits == 0 or bits >= 64 then { return false }
    let limit = 1 << (bits - 1)
    return x < -limit or x >= limit
}

function goreflect_value_overflow_uint(v: ReflectValue, x: integer) -> boolean {
    if x < 0 then { return true }
    let bits = goreflect_type_bits(v.type_node)
    if bits == 0 or bits >= 64 then { return false }
    let limit = 1 << bits
    return x >= limit
}

function goreflect_value_overflow_float(v: ReflectValue, x: float) -> boolean {
    if v.kind == GOREFLECT_FLOAT32 then { return goreflect_overflow_float32(x) }
    return false
}

function goreflect_value_overflow_complex(v: ReflectValue, x: float) -> boolean {
    if v.kind == GOREFLECT_COMPLEX64 then { return goreflect_overflow_float32(x) }
    return false
}

// --- Additional Value/Type operations ---

function goreflect_type_field_by_name_func(t: ReflectType, f: function(string) -> boolean) -> ReflectFieldLookup {
    let empty = ReflectStructField(name: "", pkg_path: "", type_node: goreflect_kind_type(GOREFLECT_INVALID), tag: "", offset: 0, index: [], anonymous: false)
    if t.kind != GOREFLECT_STRUCT then { return ReflectFieldLookup(field: empty, ok: false) }
    let fields = goreflect_visible_fields(t)
    let mutable best = empty
    let mutable best_depth = 0
    let mutable count = 0
    let mutable i = 0
    while i < fields.length() {
        let field = fields[i]
        if f(field.name) then {
            let depth = field.index.length()
            if count == 0 or depth < best_depth then {
                best = field
                best_depth = depth
                count = 1
            } else if depth == best_depth then {
                count += 1
            }
        }
        i += 1
    }
    if count == 1 then { return ReflectFieldLookup(field: best, ok: true) }
    return ReflectFieldLookup(field: empty, ok: false)
}

function goreflect_visible_fields_rec(t: ReflectType, prefix: [integer], mutable out: [ReflectStructField]) {
    let mutable i = 0
    while i < t.fields.length() {
        let field = t.fields[i]
        let mutable index_path: [integer] = prefix
        index_path.push(i)
        let mutable promoted = field
        promoted.index = index_path
        out.push(promoted)
        if field.anonymous then {
            if field.type_node.kind == GOREFLECT_STRUCT then {
                goreflect_visible_fields_rec(field.type_node, index_path, out)
            } else if field.type_node.kind == GOREFLECT_PTR then {
                when field.type_node.elem is {
                    Option.some(value: inner) => {
                        if inner.kind == GOREFLECT_STRUCT then {
                            goreflect_visible_fields_rec(inner, index_path, out)
                        }
                    }
                    Option.none => { }
                }
            }
        }
        i += 1
    }
}

function goreflect_visible_fields(t: ReflectType) -> [ReflectStructField] {
    let mutable out: [ReflectStructField] = []
    if t.kind == GOREFLECT_STRUCT then {
        let empty: [integer] = []
        goreflect_visible_fields_rec(t, empty, out)
    }
    return out
}

function goreflect_value_field_by_index(v: ReflectValue, index: [integer]) -> ReflectValue {
    let mutable current = v
    let mutable i = 0
    let mutable ok = true
    while i < index.length() and ok {
        let idx = index[i]
        if idx >= 0 and idx < current.fields.length() then {
            current = current.fields[idx].value
        } else {
            ok = false
        }
        i += 1
    }
    if not ok then { return goreflect_value_invalid() }
    return current
}

function goreflect_value_fields(v: ReflectValue) -> [ReflectFieldValue] {
    return v.fields
}

function goreflect_value_field_by_name_func(v: ReflectValue, f: function(string) -> boolean) -> ReflectValue {
    let mutable i = 0
    while i < v.fields.length() {
        if f(v.fields[i].name) then { return v.fields[i].value }
        i += 1
    }
    return goreflect_value_invalid()
}

function goreflect_value_map_range(v: ReflectValue) -> ReflectMapIter {
    return ReflectMapIter(entries: v.fields, index: 0)
}

function goreflect_value_set_map_index(v: ReflectValue, key: string, value: ReflectValue) -> ReflectValue {
    let mutable out = v
    let mutable fields = v.fields
    let mutable i = 0
    let mutable replaced = false
    while i < fields.length() {
        if fields[i].name == key then {
            fields[i].value = value
            replaced = true
        }
        i += 1
    }
    if not replaced then {
        fields.push(ReflectFieldValue(name: key, value: value))
    }
    out.fields = fields
    return out
}

function goreflect_value_set(v: ReflectValue, x: ReflectValue) -> ReflectValue {
    if not goreflect_type_assignable_to(x.type_node, v.type_node) then {
        return v
    }
    let mutable out = goreflect_clone_value(v)
    goreflect_copy_value_fields(out, x)
    out.type_node = v.type_node
    out.addressable = v.addressable
    out.valid = true
    return out
}

function goreflect_value_comparable(v: ReflectValue) -> boolean {
    if v.kind == GOREFLECT_SLICE or v.kind == GOREFLECT_MAP or v.kind == GOREFLECT_FUNC then { return false }
    if not v.type_node.comparable then { return false }
    if v.kind == GOREFLECT_INTERFACE then {
        when v.elem_value is {
            Option.some(value: inner) => { return goreflect_value_comparable(inner) }
            Option.none => { return true }
        }
    }
    return true
}

function goreflect_value_slice3(v: ReflectValue, low: integer, high: integer, max: integer) -> ReflectValue {
    if v.kind != GOREFLECT_SLICE and v.kind != GOREFLECT_ARRAY then { return goreflect_value_invalid() }
    let cap = goreflect_slice_capacity(v)
    if low < 0 or high < low or max < high or max > cap then { return goreflect_value_invalid() }
    let sliced = goreflect_slice(v, low, high)
    if not sliced.valid then { return sliced }
    let mutable out = sliced
    out.cap_value = max - low
    return out
}

function goreflect_value_set_bytes(v: ReflectValue, data: Bytes) -> ReflectValue {
    let mutable out = goreflect_clone_value(v)
    out.bytes_value = data
    out.kind = GOREFLECT_SLICE
    out.valid = true
    out.nil = false
    let count = _runtime_bytes_length(data)
    out.cap_value = count
    let elem = goreflect_kind_type(GOREFLECT_UINT8)
    let mutable items: [ReflectValue] = []
    let mutable i = 0
    while i < count {
        items.push(goreflect_value_of_int(elem, _runtime_bytes_get(data, i) & 255))
        i += 1
    }
    out.items = items
    return out
}

function goreflect_value_set_len(v: ReflectValue, n: integer) -> ReflectValue {
    if n < 0 or v.kind != GOREFLECT_SLICE then { return v }
    let mutable out = goreflect_clone_value(v)
    let mutable items: [ReflectValue] = []
    let count = v.items.length()
    if n <= count then {
        let mutable i = 0
        while i < n {
            items.push(v.items[i])
            i += 1
        }
    } else {
        let mutable i = 0
        while i < count {
            items.push(v.items[i])
            i += 1
        }
        let elem = goreflect_elem_or_invalid(v.type_node)
        while i < n {
            items.push(goreflect_zero(elem))
            i += 1
        }
    }
    out.items = items
    if out.cap_value < n then { out.cap_value = n }
    return out
}

// --- Go 1.27 reflect: channels, select, pointers, calls, iterators ---

alias GoReflectSelectDir = integer

record ReflectPtrEntry {
    handle: integer,
    value: ReflectValue,
}

record ReflectPtrRegistry {
    entries: [ReflectPtrEntry],
    next: integer,
}

constant GOREFLECT_PTR_REGISTRY = ReflectPtrRegistry(entries: [], next: 1)

record ReflectChanTry {
    ready: boolean,
    value: ReflectValue,
    ok: boolean,
}

record ReflectSelectResult {
    chosen: integer,
    recv: ReflectValue,
    recv_ok: boolean,
}

record ReflectSeq {
    items: [ReflectValue],
}

record ReflectSeq2 {
    keys: [ReflectValue],
    values: [ReflectValue],
}

record ReflectMethodEntry {
    method: ReflectMethod,
    value: ReflectValue,
}

record ReflectMethodSeq {
    entries: [ReflectMethodEntry],
}

function goreflect_registry_next() -> integer {
    let mutable reg = GOREFLECT_PTR_REGISTRY
    let handle = reg.next
    reg.next = handle + 1
    return handle
}

function goreflect_register_handle(v: ReflectValue) -> integer {
    let handle = goreflect_registry_next()
    let mutable reg = GOREFLECT_PTR_REGISTRY
    reg.entries.push(ReflectPtrEntry(handle: handle, value: v))
    return handle
}

function goreflect_lookup_handle(handle: integer) -> Option<ReflectValue> {
    let reg = GOREFLECT_PTR_REGISTRY
    let mutable i = 0
    while i < reg.entries.length() {
        if reg.entries[i].handle == handle then {
            return Option.some(value: reg.entries[i].value)
        }
        i += 1
    }
    return Option.none
}

// --- channels ---

function goreflect_make_chan(t: ReflectType, buffer: integer) -> ReflectValue {
    if t.kind != GOREFLECT_CHAN or buffer < 0 then {
        return goreflect_value_invalid()
    }
    let mutable v = goreflect_zero(t)
    v.kind = GOREFLECT_CHAN
    v.type_node = t
    v.valid = true
    v.nil = false
    v.cap_value = buffer
    v.closed = false
    v.items = []
    v.has_pending = false
    v.pending = Option.none
    v.recv_waiters = 0
    v.int_value = goreflect_register_handle(v)
    return v
}

function goreflect_chan_pop(ch: ReflectValue) -> ReflectValue {
    let value = ch.items[0]
    let mutable rest: [ReflectValue] = []
    let mutable i = 1
    while i < ch.items.length() {
        rest.push(ch.items[i])
        i += 1
    }
    let mutable c = ch
    c.items = rest
    return value
}

function goreflect_chan_try_send(ch: ReflectValue, value: ReflectValue) -> boolean {
    if not ch.valid or ch.kind != GOREFLECT_CHAN or ch.closed then { return false }
    let mutable c = ch
    if c.cap_value == 0 then {
        if c.recv_waiters <= 0 or c.has_pending then { return false }
        c.pending = Option.some(value: value)
        c.has_pending = true
        return true
    }
    if c.items.length() >= c.cap_value then { return false }
    c.items.push(value)
    return true
}

function goreflect_value_try_send(ch: ReflectValue, value: ReflectValue) -> boolean {
    return goreflect_chan_try_send(ch, value)
}

function goreflect_value_send(ch: ReflectValue, value: ReflectValue) -> Result<unit, Error> {
    if not ch.valid or ch.kind != GOREFLECT_CHAN then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_input, message: "reflect: Send on non-chan Value"))
    }
    let mutable c = ch
    if c.cap_value == 0 then {
        while c.has_pending and not c.closed {
            _runtime_thread_yield()
        }
        if c.closed then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "reflect: send on closed channel"))
        }
        c.pending = Option.some(value: value)
        c.has_pending = true
        while c.has_pending and not c.closed {
            _runtime_thread_yield()
        }
        if c.has_pending then {
            return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "reflect: send on closed channel"))
        }
        return Result.ok(value: ())
    }
    while not c.closed and c.items.length() >= c.cap_value {
        _runtime_thread_yield()
    }
    if c.closed then {
        return Result.error(problem: errors.new(kind: ErrorKind.invalid_state, message: "reflect: send on closed channel"))
    }
    c.items.push(value)
    return Result.ok(value: ())
}

function goreflect_chan_try_recv_full(ch: ReflectValue) -> ReflectChanTry {
    let invalid = goreflect_value_invalid()
    if not ch.valid or ch.kind != GOREFLECT_CHAN then {
        return ReflectChanTry(ready: false, value: invalid, ok: false)
    }
    let elem_type = goreflect_type_elem(ch.type_node)
    let mutable c = ch
    if c.cap_value > 0 then {
        if c.items.length() > 0 then {
            let value = goreflect_chan_pop(c)
            return ReflectChanTry(ready: true, value: value, ok: true)
        }
        if c.closed then {
            return ReflectChanTry(ready: true, value: goreflect_zero(elem_type), ok: false)
        }
        return ReflectChanTry(ready: false, value: invalid, ok: false)
    }
    if c.has_pending then {
        let mutable value = invalid
        when c.pending is {
            Option.some(value: pending_value) => { value = pending_value }
            Option.none => { }
        }
        c.pending = Option.none
        c.has_pending = false
        return ReflectChanTry(ready: true, value: value, ok: true)
    }
    if c.closed then {
        return ReflectChanTry(ready: true, value: goreflect_zero(elem_type), ok: false)
    }
    return ReflectChanTry(ready: false, value: invalid, ok: false)
}

function goreflect_value_try_recv(ch: ReflectValue) -> (ReflectValue, boolean) {
    let result = goreflect_chan_try_recv_full(ch)
    if result.ready then {
        return (result.value, result.ok)
    }
    if not ch.valid or ch.kind != GOREFLECT_CHAN then {
        return (goreflect_value_invalid(), false)
    }
    return (goreflect_zero(goreflect_type_elem(ch.type_node)), false)
}

function goreflect_value_recv(ch: ReflectValue) -> (ReflectValue, boolean) {
    if not ch.valid or ch.kind != GOREFLECT_CHAN then {
        return (goreflect_value_invalid(), false)
    }
    let mutable c = ch
    let elem_type = goreflect_type_elem(c.type_node)
    if c.cap_value > 0 then {
        while not c.closed and c.items.length() == 0 {
            _runtime_thread_yield()
        }
    } else {
        c.recv_waiters += 1
        while not c.has_pending and not c.closed {
            _runtime_thread_yield()
        }
        c.recv_waiters -= 1
    }
    let result = goreflect_chan_try_recv_full(c)
    if result.ready then {
        return (result.value, result.ok)
    }
    return (goreflect_zero(elem_type), false)
}

function goreflect_value_close(ch: ReflectValue) {
    if ch.valid and ch.kind == GOREFLECT_CHAN then {
        let mutable c = ch
        c.closed = true
    }
}

function goreflect_select(cases: [ReflectSelectCase]) -> ReflectSelectResult {
    let mutable default_index = -1
    let mutable looping = true
    while looping {
        let mutable i = 0
        while i < cases.length() {
            let c = cases[i]
            if c.dir == GOREFLECT_SELECTDEFAULT then {
                default_index = i
            } else if c.dir == GOREFLECT_SELECTRECV then {
                let result = goreflect_chan_try_recv_full(c.chan)
                if result.ready then {
                    return ReflectSelectResult(chosen: i, recv: result.value, recv_ok: result.ok)
                }
            } else if c.dir == GOREFLECT_SELECTSEND then {
                if goreflect_chan_try_send(c.chan, c.send) then {
                    return ReflectSelectResult(chosen: i, recv: goreflect_value_invalid(), recv_ok: false)
                }
            }
            i += 1
        }
        if default_index >= 0 then {
            return ReflectSelectResult(chosen: default_index, recv: goreflect_value_invalid(), recv_ok: false)
        }
        _runtime_thread_yield()
    }
    return ReflectSelectResult(chosen: -1, recv: goreflect_value_invalid(), recv_ok: false)
}

// --- pointers and identity handles ---

function goreflect_value_addr(v: ReflectValue) -> ReflectValue {
    if not v.valid then { return goreflect_value_invalid() }
    let ptr_type = goreflect_pointer_to(v.type_node)
    let mutable p = goreflect_zero(ptr_type)
    p.kind = GOREFLECT_PTR
    p.type_node = ptr_type
    p.valid = true
    p.nil = false
    p.addressable = true
    p.elem_value = Option.some(value: v)
    p.int_value = goreflect_register_handle(v)
    return p
}

function goreflect_value_elem(v: ReflectValue) -> ReflectValue {
    if not v.valid then { return goreflect_value_invalid() }
    if v.kind == GOREFLECT_PTR or v.kind == GOREFLECT_INTERFACE then {
        when v.elem_value is {
            Option.some(value: inner) => { return inner }
            Option.none => { return goreflect_value_invalid() }
        }
    }
    return goreflect_value_invalid()
}

function goreflect_value_pointer(v: ReflectValue) -> integer {
    if v.nil then { return 0 }
    if v.kind == GOREFLECT_PTR or v.kind == GOREFLECT_CHAN or v.kind == GOREFLECT_FUNC or v.kind == GOREFLECT_MAP or v.kind == GOREFLECT_SLICE or v.kind == GOREFLECT_UNSAFEPOINTER then {
        if v.int_value != 0 then { return v.int_value }
        let mutable updated_ref = v
        updated_ref.int_value = goreflect_register_handle(v)
        return updated_ref.int_value
    }
    return 0
}

function goreflect_value_unsafe_addr(v: ReflectValue) -> integer {
    if not v.valid then { return 0 }
    if v.kind == GOREFLECT_PTR and v.int_value != 0 then { return v.int_value }
    return goreflect_register_handle(v)
}

function goreflect_value_unsafe_pointer(v: ReflectValue) -> integer {
    return goreflect_value_pointer(v)
}

function goreflect_value_set_pointer(v: ReflectValue, ptr: integer) -> ReflectValue {
    let mutable out = v
    out.int_value = ptr
    if ptr == 0 then {
        out.nil = true
        out.elem_value = Option.none
        return out
    }
    out.nil = false
    when goreflect_lookup_handle(ptr) is {
        Option.some(value: target) => { out.elem_value = Option.some(value: target) }
        Option.none => { }
    }
    return out
}

function goreflect_value_interface_data(v: ReflectValue) -> (integer, integer) {
    return (v.type_node.kind, v.int_value)
}

// --- complex values ---

function goreflect_value_complex(v: ReflectValue) -> Complex {
    return complex.new(real: v.float_value, imaginary: v.imag_value)
}

function goreflect_value_set_complex(v: ReflectValue, z: Complex) -> ReflectValue {
    let mutable out = v
    out.float_value = z.real
    out.imag_value = z.imaginary
    if out.kind != GOREFLECT_COMPLEX64 and out.kind != GOREFLECT_COMPLEX128 then {
        out.kind = GOREFLECT_COMPLEX128
    }
    out.valid = true
    return out
}

// --- function values and method values ---

function goreflect_make_func(t: ReflectType, fn: function([ReflectValue]) -> [ReflectValue]) -> ReflectValue {
    let mutable v = goreflect_zero(t)
    v.kind = GOREFLECT_FUNC
    v.type_node = t
    v.valid = true
    v.nil = false
    v.func_impl = Option.some(value: fn)
    v.int_value = goreflect_register_handle(v)
    return v
}

function goreflect_invoke_func_impl(fn: function([ReflectValue]) -> [ReflectValue], args: [ReflectValue]) -> [ReflectValue] {
    return fn(args)
}

function goreflect_value_call(v: ReflectValue, args: [ReflectValue]) -> [ReflectValue] {
    if not v.valid or v.kind != GOREFLECT_FUNC then { return [] }
    when v.func_impl is {
        Option.some(value: fn) => { return goreflect_invoke_func_impl(fn, args) }
        Option.none => { return [] }
    }
    return []
}

function goreflect_value_call_slice(v: ReflectValue, args: [ReflectValue]) -> [ReflectValue] {
    if v.type_node.variadic and args.length() > 0 then {
        let mutable expanded: [ReflectValue] = []
        let mutable i = 0
        while i < args.length() - 1 {
            expanded.push(args[i])
            i += 1
        }
        let last = args[args.length() - 1]
        if last.kind == GOREFLECT_SLICE or last.kind == GOREFLECT_ARRAY then {
            let mutable k = 0
            while k < last.items.length() {
                expanded.push(last.items[k])
                k += 1
            }
        } else {
            expanded.push(last)
        }
        return goreflect_value_call(v, expanded)
    }
    return goreflect_value_call(v, args)
}

function goreflect_invoke_method_impl(impl: function(ReflectValue, [ReflectValue]) -> [ReflectValue], recv: ReflectValue, args: [ReflectValue]) -> [ReflectValue] {
    return impl(recv, args)
}

function goreflect_bind_method(v: ReflectValue, m: ReflectMethod) -> ReflectValue {
    let mutable out = goreflect_zero(m.type_node)
    out.kind = GOREFLECT_FUNC
    out.type_node = m.type_node
    out.valid = true
    out.nil = false
    out.int_value = goreflect_register_handle(out)
    when m.callable is {
        Option.some(value: impl) => {
            let receiver = v
            out.func_impl = Option.some(value: function(args: [ReflectValue]) -> [ReflectValue] {
                return goreflect_invoke_method_impl(impl, receiver, args)
            })
        }
        Option.none => { }
    }
    return out
}

function goreflect_value_num_method(v: ReflectValue) -> integer {
    let mutable count = 0
    let mutable i = 0
    while i < v.type_node.methods.length() {
        if goreflect_method_is_exported(v.type_node.methods[i]) then { count += 1 }
        i += 1
    }
    return count
}

function goreflect_value_method(v: ReflectValue, index: integer) -> ReflectValue {
    let mutable count = 0
    let mutable i = 0
    while i < v.type_node.methods.length() {
        let m = v.type_node.methods[i]
        if goreflect_method_is_exported(m) then {
            if count == index then { return goreflect_bind_method(v, m) }
            count += 1
        }
        i += 1
    }
    return goreflect_value_invalid()
}

function goreflect_value_method_named(v: ReflectValue, name: string) -> ReflectValue {
    let mutable i = 0
    while i < v.type_node.methods.length() {
        let m = v.type_node.methods[i]
        if goreflect_method_is_exported(m) and m.name == name then {
            return goreflect_bind_method(v, m)
        }
        i += 1
    }
    return goreflect_value_invalid()
}

function goreflect_value_methods(v: ReflectValue) -> ReflectMethodSeq {
    let mutable entries: [ReflectMethodEntry] = []
    let mutable i = 0
    while i < v.type_node.methods.length() {
        let m = v.type_node.methods[i]
        if goreflect_method_is_exported(m) then {
            entries.push(ReflectMethodEntry(method: m, value: goreflect_bind_method(v, m)))
        }
        i += 1
    }
    return ReflectMethodSeq(entries: entries)
}

function goreflect_method_seq_each(seq: ReflectMethodSeq, yield: function(ReflectMethod, ReflectValue) -> boolean) {
    let mutable i = 0
    let mutable continuing = true
    while i < seq.entries.length() and continuing {
        if yield(seq.entries[i].method, seq.entries[i].value) == false then {
            continuing = false
        } else {
            i += 1
        }
    }
}

// --- iterators Seq / Seq2 and MapIter assignment ---

function goreflect_value_seq(v: ReflectValue) -> ReflectSeq {
    let mutable out: [ReflectValue] = []
    let int_type = goreflect_kind_type(GOREFLECT_INT)
    if goreflect_kind_is_integer(v.kind) then {
        let mutable n = v.int_value
        if n < 0 then { n = 0 }
        let value_type = v.type_node
        let mutable i = 0
        while i < n {
            out.push(goreflect_value_of_int(value_type, i))
            i += 1
        }
    } else if v.kind == GOREFLECT_ARRAY or v.kind == GOREFLECT_SLICE then {
        let mutable i = 0
        while i < v.items.length() {
            out.push(goreflect_value_of_int(int_type, i))
            i += 1
        }
    } else if v.kind == GOREFLECT_STRING then {
        let data = _runtime_bytes_from_string(v.string_value)
        let count = _runtime_bytes_length(data)
        let mutable offset = 0
        while offset < count {
            out.push(goreflect_value_of_int(int_type, offset))
            let decoded = utf8.decode_scalar(data, offset)
            when decoded is {
                Result.ok(value: scalar) => { offset = scalar.next_offset }
                Result.error(problem: e) => { offset += 1 }
            }
        }
    } else if v.kind == GOREFLECT_MAP then {
        let key_type = goreflect_key_or_invalid(v.type_node)
        let mutable i = 0
        while i < v.fields.length() {
            if key_type.kind == GOREFLECT_STRING then {
                out.push(goreflect_value_of_string(key_type, v.fields[i].name))
            } else {
                out.push(goreflect_value_of_string(goreflect_kind_type(GOREFLECT_STRING), v.fields[i].name))
            }
            i += 1
        }
    } else if v.kind == GOREFLECT_CHAN then {
        let mutable draining = true
        while draining {
            let (value, ok) = goreflect_value_recv(v)
            if ok then {
                out.push(value)
            } else {
                draining = false
            }
        }
    } else if v.kind == GOREFLECT_PTR then {
        when v.elem_value is {
            Option.some(value: inner) => {
                if inner.kind == GOREFLECT_ARRAY then {
                    let mutable i = 0
                    while i < inner.items.length() {
                        out.push(goreflect_value_of_int(int_type, i))
                        i += 1
                    }
                }
            }
            Option.none => { }
        }
    } else if v.kind == GOREFLECT_FUNC then {
        if goreflect_can_range_func(v.type_node, 1) then {
            let yield_type = v.type_node.in_types[0]
            let bool_type = goreflect_kind_type(GOREFLECT_BOOL)
            let yield_fn = goreflect_make_func(yield_type, function(args: [ReflectValue]) -> [ReflectValue] {
                if args.length() >= 1 then { out.push(args[0]) }
                return [goreflect_value_of_bool(bool_type, true)]
            })
            let ignored = goreflect_value_call(v, [yield_fn])
        }
    }
    return ReflectSeq(items: out)
}

function goreflect_value_seq2(v: ReflectValue) -> ReflectSeq2 {
    let mutable keys: [ReflectValue] = []
    let mutable values: [ReflectValue] = []
    let int_type = goreflect_kind_type(GOREFLECT_INT)
    let mutable source = v
    if v.kind == GOREFLECT_PTR then {
        when v.elem_value is {
            Option.some(value: inner) => { source = inner }
            Option.none => { }
        }
    }
    if source.kind == GOREFLECT_ARRAY or source.kind == GOREFLECT_SLICE then {
        let mutable i = 0
        while i < source.items.length() {
            keys.push(goreflect_value_of_int(int_type, i))
            values.push(source.items[i])
            i += 1
        }
    } else if source.kind == GOREFLECT_STRING then {
        let data = _runtime_bytes_from_string(source.string_value)
        let count = _runtime_bytes_length(data)
        let rune_type = goreflect_kind_type(GOREFLECT_INT32)
        let mutable offset = 0
        while offset < count {
            keys.push(goreflect_value_of_int(int_type, offset))
            let decoded = utf8.decode_scalar(data, offset)
            when decoded is {
                Result.ok(value: scalar) => {
                    values.push(goreflect_value_of_int(rune_type, scalar.character as integer))
                    offset = scalar.next_offset
                }
                Result.error(problem: e) => {
                    values.push(goreflect_value_of_int(rune_type, 65533))
                    offset += 1
                }
            }
        }
    } else if source.kind == GOREFLECT_MAP then {
        let key_type = goreflect_key_or_invalid(source.type_node)
        let mutable i = 0
        while i < source.fields.length() {
            if key_type.kind == GOREFLECT_STRING then {
                keys.push(goreflect_value_of_string(key_type, source.fields[i].name))
            } else {
                keys.push(goreflect_value_of_string(goreflect_kind_type(GOREFLECT_STRING), source.fields[i].name))
            }
            values.push(source.fields[i].value)
            i += 1
        }
    } else if source.kind == GOREFLECT_FUNC then {
        if goreflect_can_range_func(source.type_node, 2) then {
            let yield_type = source.type_node.in_types[0]
            let bool_type = goreflect_kind_type(GOREFLECT_BOOL)
            let yield_fn = goreflect_make_func(yield_type, function(args: [ReflectValue]) -> [ReflectValue] {
                if args.length() >= 2 then {
                    keys.push(args[0])
                    values.push(args[1])
                }
                return [goreflect_value_of_bool(bool_type, true)]
            })
            let ignored = goreflect_value_call(source, [yield_fn])
        }
    }
    return ReflectSeq2(keys: keys, values: values)
}

function goreflect_seq_each(seq: ReflectSeq, yield: function(ReflectValue) -> boolean) {
    let mutable i = 0
    let mutable continuing = true
    while i < seq.items.length() and continuing {
        if yield(seq.items[i]) == false then {
            continuing = false
        } else {
            i += 1
        }
    }
}

function goreflect_seq2_each(seq: ReflectSeq2, yield: function(ReflectValue, ReflectValue) -> boolean) {
    let mutable i = 0
    let mutable continuing = true
    while i < seq.keys.length() and continuing {
        if yield(seq.keys[i], seq.values[i]) == false then {
            continuing = false
        } else {
            i += 1
        }
    }
}

function goreflect_copy_value_fields(out: ReflectValue, src: ReflectValue) {
    let mutable o = out
    o.kind = src.kind
    o.valid = src.valid
    o.int_value = src.int_value
    o.float_value = src.float_value
    o.bool_value = src.bool_value
    o.string_value = src.string_value
    o.bytes_value = src.bytes_value
    o.items = src.items
    o.fields = src.fields
    o.nil = src.nil
    o.cap_value = src.cap_value
    o.closed = src.closed
    o.pending = src.pending
    o.has_pending = src.has_pending
    o.recv_waiters = src.recv_waiters
    o.elem_value = src.elem_value
    o.func_impl = src.func_impl
    o.imag_value = src.imag_value
}

function goreflect_value_set_iter_key(v: ReflectValue, iter: ReflectMapIter) -> ReflectValue {
    let key = goreflect_map_iter_key(iter)
    goreflect_copy_value_fields(v, key)
    return v
}

function goreflect_value_set_iter_value(v: ReflectValue, iter: ReflectMapIter) -> ReflectValue {
    let value = goreflect_map_iter_value(iter)
    goreflect_copy_value_fields(v, value)
    return v
}

// --- capacity, growth and SliceAt ---

function goreflect_value_grow(v: ReflectValue, n: integer) -> ReflectValue {
    if n < 0 or v.kind != GOREFLECT_SLICE then { return v }
    let mutable out = goreflect_clone_value(v)
    let needed = out.items.length() + n
    if out.cap_value < needed then {
        let mutable cap = out.cap_value
        if cap < out.items.length() then { cap = out.items.length() }
        if cap == 0 then { cap = 1 }
        while cap < needed { cap = cap * 2 }
        out.cap_value = cap
    }
    if n > 0 then { out.nil = false }
    return out
}

function goreflect_value_set_cap(v: ReflectValue, n: integer) -> ReflectValue {
    if v.kind != GOREFLECT_SLICE then { return v }
    let cap = goreflect_slice_capacity(v)
    if n < v.items.length() or n > cap then { return v }
    let mutable out = goreflect_clone_value(v)
    out.cap_value = n
    return out
}

function goreflect_slice_at(t: ReflectType, p: integer, n: integer) -> ReflectValue {
    if n < 0 then { return goreflect_value_invalid() }
    if p == 0 and n > 0 then { return goreflect_value_invalid() }
    let slice_type = goreflect_slice_of(t)
    let mutable v = goreflect_zero(slice_type)
    v.kind = GOREFLECT_SLICE
    v.type_node = slice_type
    v.valid = true
    v.nil = p == 0 and n == 0
    v.cap_value = n
    v.int_value = p
    let mutable items: [ReflectValue] = []
    let mutable i = 0
    while i < n {
        items.push(goreflect_zero(t))
        i += 1
    }
    v.items = items
    return v
}
