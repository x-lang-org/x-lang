// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Delete the next line to include in the gob package.
//
//go:build ignore

// Translated from go1.27.5 src/encoding/gob/debug.go
module gob

import bytes
import fmt
import io
import os
import strings
import sync

let dump_bytes = false

// Init installs the debugging facility. If this file is not compiled in the
// package, the tests in codec_test.go are no-ops.
function init() {
    debug_func = debug
}

let blanks = bytes::repeat([' '], 3 * 10)

let empty = ": <empty>\n" as [byte]

let tabs = strings::repeat("\t", 100)

// Tab indents itself when printed.
type Tab = integer

export function (t: Tab).string() -> string {
    let mutable n = t as integer
    if n > tabs.length() {
        n = tabs.length()
    }
    return tabs[0..<n]
}

function (t: Tab).print() {
    fmt::fprint(os::stderr, t)
}

// A peekReader wraps an io.Reader, allowing one to peek ahead to see
// what's coming without stealing the data from the client of the Reader.
struct PeekReader {
    r: io::Reader,
    data: [byte],
}

// new_peek_reader returns a peekReader that wraps r.
function new_peek_reader(r: io::Reader) -> &PeekReader {
    return &PeekReader { r: r }
}

// PeekReader.read is the usual method. It will first take data that has been read ahead.
export function (mutable p: &PeekReader).read(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    if p.data.length() == 0 {
        return p.r.read(b)
    }
    n = b.copy_from(p.data)
    p.data.copy_from(p.data[n..])
    p.data = p.data[..<p.data.length() - n]
    return (n, err)
}

// PeekReader.peek returns as many bytes as possible from the unread
// portion of the stream, up to the length of b.
function (mutable p: &PeekReader).peek(mutable b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let err: Error = nil
    if p.data.length() > 0 {
        n = b.copy_from(p.data)
        if n == b.length() {
            return (n, err)
        }
        b = b[n..]
    }
    if b.length() == 0 {
        return (n, err)
    }
    let (m, mutable e) = io::read_full(p.r, b)
    if m > 0 {
        p.data = p.data.extend(b[..<m])
    }
    n += m
    if e == io::err_unexpected_eof {
        if n > 0 {
            e = nil
        } else {
            e = io::eof
        }
    }
    return (n, e)
}

struct Debugger {
    mutex: sync::Mutex,
    remain: integer,
    remaining_known: boolean,
    r: &PeekReader,
    wire_type: {TypeId: &WireType},
    tmp: [byte],
}

// Debugger.dump prints the next nBytes of the input.
// It arranges to print the output aligned from call to
// call, to make it easy to see what has been consumed.
function (mutable deb: &Debugger).dump(format: string, args: [any]...) {
    if not dump_bytes {
        return
    }
    fmt::fprintf(os::stderr, format + " ", args...)
    if not deb.remaining_known {
        return
    }
    if deb.remain < 0 {
        fmt::fprintf(os::stderr, "remaining byte count is negative! %d\n", deb.remain)
        return
    }
    let mutable data = ([byte])::with_length(deb.remain)
    let (n, _) = deb.r.peek(data)
    if n == 0 {
        os::stderr.write(empty)
        return
    }
    let mutable b = &bytes::Buffer {}
    fmt::fprintf(b, "[%d]{\n", deb.remain)
    let mutable line_length = 0
    {
        let n = data.length()
        if n % 10 != 0 {
            line_length = 10 - n % 10
            fmt::fprintf(b, "\t%s", blanks[..<line_length * 3])
        }
    }
    while data.length() > 0 {
        if line_length == 0 {
            fmt::fprint(b, "\t")
        }
        let mutable m = 10 - line_length
        line_length = 0
        if m > data.length() {
            m = data.length()
        }
        fmt::fprintf(b, "% x\n", data[..<m])
        data = data[m..]
    }
    fmt::fprint(b, "}\n")
    os::stderr.write(b.bytes())
}

// debug prints a human-readable representation of the gob data read from r.
// It is a no-op unless debugging was enabled when the package was built.
export function debug(r: io::Reader) {
    let err = debug_inner(r)
    if err != nil {
        fmt::fprintf(os::stderr, "gob debug: %s\n", err)
    }
}

// debug_inner implements Debug, but catches panics and returns
// them as errors to be printed by Debug.
function debug_inner(r: io::Reader) -> Error {
    let mutable err: Error = nil
    defer catch_error(&err)
    fmt::fprintln(os::stderr, "Start of debugging")
    let mutable deb = &Debugger { r: new_peek_reader(r), wire_type: ({TypeId: &WireType})::new(), tmp: ([byte])::with_length(16) }
    {
        let (mutable b, ok) = try_as<&bytes::Buffer>(r)
        if ok {
            deb.remain = b.len()
            deb.remaining_known = true
        }
    }
    deb.gob_stream()
    return err
}

// note that we've consumed some bytes
function (mutable deb: &Debugger).consumed(n: integer) {
    if deb.remaining_known {
        deb.remain -= n
    }
}

// Debugger.int64 decodes and returns the next integer, which must be present.
// Don't call this if you could be at EOF.
function (mutable deb: &Debugger).int64() -> int64 {
    return to_int(deb.uint64())
}

// Debugger.uint64 returns and decodes the next unsigned integer, which must be present.
// Don't call this if you could be at EOF.
// TODO: handle errors better.
function (mutable deb: &Debugger).uint64() -> uint64 {
    let (n, w, err) = decode_uint_reader(deb.r, deb.tmp)
    if err != nil {
        errorf("debug: read error: %s", err)
    }
    deb.consumed(w)
    return n
}

// GobStream:
// DelimitedMessage* (until EOF)
function (mutable deb: &Debugger).gob_stream() {
    deb.mutex.lock()
    defer deb.mutex.unlock()
    while deb.delimited_message(0) {
    }
}

// DelimitedMessage:
// uint(lengthOfMessage) Message
function (mutable deb: &Debugger).delimited_message(indent: Tab) -> boolean {
    loop {
        let n = deb.load_block(true)
        if n < 0 {
            return false
        }
        deb.dump("Delimited message of length %d", n)
        deb.message(indent)
    }
    return true
}

// Debugger.load_block preps us to read a message
// of the length specified next in the input. It returns
// the length of the block. The argument tells whether
// an EOF is acceptable now. If it is and one is found,
// the return value is negative.
function (mutable deb: &Debugger).load_block(eof_ok: boolean) -> integer {
    let (n64, w, err) = decode_uint_reader(deb.r, deb.tmp)
    if err != nil {
        if eof_ok and err == io::eof {
            return -1
        }
        errorf("debug: unexpected error: %s", err)
    }
    deb.consumed(w)
    let n = n64 as integer
    if n < 0 {
        errorf("huge value for message length: %d", n64)
    }
    return n as integer
}

// Message:
// TypeSequence TypedValue
// TypeSequence
// (TypeDefinition DelimitedTypeDefinition*)?
// DelimitedTypeDefinition:
// uint(lengthOfTypeDefinition) TypeDefinition
// TypedValue:
// int(typeId) Value
function (mutable deb: &Debugger).message(indent: Tab) -> boolean {
    loop {
        let uid = deb.int64()
        let id = type_id(uid)
        deb.dump("type id=%d", id)
        if id < 0 {
            deb.type_definition(indent, -id)
            let n = deb.load_block(false)
            deb.dump("Message of length %d", n)
            continue
        } else {
            deb.value(indent, id)
            break
        }
    }
    return true
}

// Debugger.common returns the CommonType at the input point.
function (mutable deb: &Debugger).common() -> CommonType {
    let mutable field_num = -1
    let mutable name = ""
    let mutable id = type_id(0)
    loop {
        let delta = deb.delta(-1)
        if delta == 0 {
            break
        }
        field_num += delta
        when field_num is {
            0 => {
                name = deb.string()
            }
            1 => {
                id = deb.type_id()
            }
            _ => {
                errorf("corrupted CommonType, delta is %d fieldNum is %d", delta, field_num)
            }
        }
    }
    return CommonType { name, id }
}

// Debugger.uint returns the unsigned int at the input point, as a uint (not uint64).
function (mutable deb: &Debugger).uint() -> uint {
    return deb.uint64() as uint
}

// Debugger.int returns the signed int at the input point, as an int (not int64).
function (mutable deb: &Debugger).int() -> integer {
    return deb.int64() as integer
}

// Debugger.type_id returns the type id at the input point.
function (mutable deb: &Debugger).type_id() -> TypeId {
    return type_id(deb.int64())
}

// Debugger.string returns the string at the input point.
function (mutable deb: &Debugger).string() -> string {
    let x = deb.uint64() as integer
    let b = ([byte])::with_length(x)
    let (nb, _) = deb.r.read(b)
    if nb != x {
        errorf("corrupted type")
    }
    deb.consumed(nb)
    return b as string
}

// Debugger.delta returns the field delta at the input point. The expect argument,
// if non-negative, identifies what the value should be.
function (mutable deb: &Debugger).delta(expect: integer) -> integer {
    let delta = deb.uint64() as integer
    if delta < 0 or (expect >= 0 and delta != expect) {
        errorf("decode: corrupted type: delta %d expected %d", delta, expect)
    }
    return delta
}

// TypeDefinition:
// [int(-typeId) (already read)] encodingOfWireType
function (mutable deb: &Debugger).type_definition(indent: Tab, id: TypeId) {
    deb.dump("type definition for id %d", id)
    let mutable field_num = -1
    let mutable wire = &WireType::zero()
    let delta = deb.delta(-1)
    field_num += delta
    when field_num is {
        0 => {
            deb.delta(1)
            let com = deb.common()
            deb.delta(1)
            let id = deb.type_id()
            deb.delta(1)
            let length = deb.int()
            wire.array_t = &ArrayType { com, id, length }
        }
        1 => {
            deb.delta(1)
            let com = deb.common()
            deb.delta(1)
            let id = deb.type_id()
            wire.slice_t = &SliceType { com, id }
        }
        2 => {
            deb.delta(1)
            let com = deb.common()
            deb.delta(1)
            let num_field = deb.uint() as integer
            let mutable field = ([&FieldType])::with_length(num_field)
            {
                let mutable i = 0
                while i < num_field {
                    field[i] = &FieldType::zero()
                    deb.delta(1)
                    field[i].name = deb.string()
                    deb.delta(1)
                    field[i].id = deb.type_id()
                    deb.delta(0)
                    i += 1
                }
            }
            wire.struct_t = &StructType { com, field }
        }
        3 => {
            deb.delta(1)
            let com = deb.common()
            deb.delta(1)
            let key_id = deb.type_id()
            deb.delta(1)
            let elem_id = deb.type_id()
            wire.map_t = &MapType { com, key_id, elem_id }
        }
        4 => {
            deb.delta(1)
            let com = deb.common()
            wire.gob_encoder_t = &GobEncoderType { com }
        }
        5 => {
            deb.delta(1)
            let com = deb.common()
            wire.binary_marshaler_t = &GobEncoderType { com }
        }
        6 => {
            deb.delta(1)
            let com = deb.common()
            wire.text_marshaler_t = &GobEncoderType { com }
        }
        _ => {
            errorf("bad field in type %d", field_num)
        }
    }
    deb.print_wire_type(indent, wire)
    deb.delta(0)
    deb.delta(0)
    deb.wire_type[id] = wire
}

// Value:
// SingletonValue | StructValue
function (mutable deb: &Debugger).value(indent: Tab, id: TypeId) {
    let (wire, ok) = deb.wire_type[id]
    if ok and wire.struct_t != nil {
        deb.struct_value(indent, id)
    } else {
        deb.singleton_value(indent, id)
    }
}

// SingletonValue:
// uint(0) FieldValue
function (mutable deb: &Debugger).singleton_value(indent: Tab, id: TypeId) {
    deb.dump("Singleton value")
    let wire = deb.wire_type[id]
    if builtin_id_to_type(id) == nil and wire == nil {
        errorf("type id %d not defined", id)
    }
    let m = deb.uint64()
    if m != 0 {
        errorf("expected zero; got %d", m)
    }
    deb.field_value(indent, id)
}

// InterfaceValue:
// NilInterfaceValue | NonNilInterfaceValue
function (mutable deb: &Debugger).interface_value(indent: Tab) {
    deb.dump("Start of interface value")
    {
        let name_len = deb.uint64()
        if name_len == 0 {
            deb.nil_interface_value(indent)
        } else {
            deb.non_nil_interface_value(indent, name_len as integer)
        }
    }
}

// NilInterfaceValue:
// uint(0) [already read]
function (deb: &Debugger).nil_interface_value(indent: Tab) -> integer {
    fmt::fprintf(os::stderr, "%snil interface\n", indent)
    return 0
}

// NonNilInterfaceValue:
// ConcreteTypeName TypeSequence InterfaceContents
// ConcreteTypeName:
// uint(lengthOfName) [already read=n] name
// InterfaceContents:
// int(concreteTypeId) DelimitedValue
// DelimitedValue:
// uint(length) Value
function (mutable deb: &Debugger).non_nil_interface_value(indent: Tab, name_len: integer) {
    let b = ([byte])::with_length(name_len)
    deb.r.read(b)
    deb.consumed(name_len)
    let name = b as string
    loop {
        let id = deb.type_id()
        if id < 0 {
            deb.type_definition(indent, -id)
            let n = deb.load_block(false)
            deb.dump("Nested message of length %d", n)
        } else {
            let x = deb.uint64()
            fmt::fprintf(os::stderr, "%sinterface value, type %q id=%d; valueLength %d\n", indent, name, id, x)
            deb.value(indent, id)
            break
        }
    }
}

// Debugger.print_common_type prints a common type; used by printWireType.
function (deb: &Debugger).print_common_type(indent: Tab, kind: string, common: &CommonType) {
    indent.print()
    fmt::fprintf(os::stderr, "%s %q id=%d\n", kind, common.name, common.id)
}

// Debugger.print_wire_type prints the contents of a wireType.
function (mutable deb: &Debugger).print_wire_type(mutable indent: Tab, mutable wire: &WireType) {
    fmt::fprintf(os::stderr, "%stype definition {\n", indent)
    indent += 1
    when {
        wire.array_t != nil => {
            deb.print_common_type(indent, "array", &wire.array_t.common_type)
            fmt::fprintf(os::stderr, "%slen %d\n", indent + 1, wire.array_t.len)
            fmt::fprintf(os::stderr, "%selemid %d\n", indent + 1, wire.array_t.elem)
        }
        wire.map_t != nil => {
            deb.print_common_type(indent, "map", &wire.map_t.common_type)
            fmt::fprintf(os::stderr, "%skey id=%d\n", indent + 1, wire.map_t.key)
            fmt::fprintf(os::stderr, "%selem id=%d\n", indent + 1, wire.map_t.elem)
        }
        wire.slice_t != nil => {
            deb.print_common_type(indent, "slice", &wire.slice_t.common_type)
            fmt::fprintf(os::stderr, "%selem id=%d\n", indent + 1, wire.slice_t.elem)
        }
        wire.struct_t != nil => {
            deb.print_common_type(indent, "struct", &wire.struct_t.common_type)
            for (i, field) in wire.struct_t.field {
                fmt::fprintf(os::stderr, "%sfield %d:\t%s\tid=%d\n", indent + 1, i, field.name, field.id)
            }
        }
        wire.gob_encoder_t != nil => {
            deb.print_common_type(indent, "GobEncoder", &wire.gob_encoder_t.common_type)
        }
    }
    indent -= 1
    fmt::fprintf(os::stderr, "%s}\n", indent)
}

// Debugger.field_value prints a value of any type, such as a struct field.
// FieldValue:
// builtinValue | ArrayValue | MapValue | SliceValue | StructValue | InterfaceValue
function (mutable deb: &Debugger).field_value(indent: Tab, id: TypeId) {
    if builtin_id_to_type(id) != nil {
        if id == t_interface {
            deb.interface_value(indent)
        } else {
            deb.print_builtin(indent, id)
        }
        return
    }
    let (wire, ok) = deb.wire_type[id]
    if not ok {
        errorf("type id %d not defined", id)
    }
    when {
        wire.array_t != nil => {
            deb.array_value(indent, wire)
        }
        wire.map_t != nil => {
            deb.map_value(indent, wire)
        }
        wire.slice_t != nil => {
            deb.slice_value(indent, wire)
        }
        wire.struct_t != nil => {
            deb.struct_value(indent, id)
        }
        wire.gob_encoder_t != nil => {
            deb.gob_encoder_value(indent, id)
        }
        _ => {
            panic("bad wire type for field")
        }
    }
}

// Debugger.print_builtin prints a value not of a fundamental type, that is,
// one whose type is known to gobs at bootstrap time.
function (mutable deb: &Debugger).print_builtin(indent: Tab, id: TypeId) {
    when id is {
        t_bool => {
            let x = deb.int64()
            if x == 0 {
                fmt::fprintf(os::stderr, "%sfalse\n", indent)
            } else {
                fmt::fprintf(os::stderr, "%strue\n", indent)
            }
        }
        t_int => {
            let x = deb.int64()
            fmt::fprintf(os::stderr, "%s%d\n", indent, x)
        }
        t_uint => {
            let x = deb.uint64()
            fmt::fprintf(os::stderr, "%s%d\n", indent, x)
        }
        t_float => {
            let x = deb.uint64()
            fmt::fprintf(os::stderr, "%s%g\n", indent, float64_from_bits(x))
        }
        t_complex => {
            let r = deb.uint64()
            let i = deb.uint64()
            fmt::fprintf(os::stderr, "%s%g+%gi\n", indent, float64_from_bits(r), float64_from_bits(i))
        }
        t_bytes => {
            let x = deb.uint64() as integer
            let b = ([byte])::with_length(x)
            deb.r.read(b)
            deb.consumed(x)
            fmt::fprintf(os::stderr, "%s{% x}=%q\n", indent, b, b)
        }
        t_string => {
            let x = deb.uint64() as integer
            let b = ([byte])::with_length(x)
            deb.r.read(b)
            deb.consumed(x)
            fmt::fprintf(os::stderr, "%s%q\n", indent, b)
        }
        _ => {
            panic("unknown builtin")
        }
    }
}

// ArrayValue:
// uint(n) FieldValue*n
function (mutable deb: &Debugger).array_value(indent: Tab, wire: &WireType) {
    let elem_id = wire.array_t.elem
    let u = deb.uint64()
    let length = u as integer
    {
        let mutable i = 0
        while i < length {
            deb.field_value(indent, elem_id)
            i += 1
        }
    }
    if length != wire.array_t.len {
        fmt::fprintf(os::stderr, "%s(wrong length for array: %d should be %d)\n", indent, length, wire.array_t.len)
    }
}

// MapValue:
// uint(n) (FieldValue FieldValue)*n  [n (key, value) pairs]
function (mutable deb: &Debugger).map_value(indent: Tab, wire: &WireType) {
    let key_id = wire.map_t.key
    let elem_id = wire.map_t.elem
    let u = deb.uint64()
    let length = u as integer
    {
        let mutable i = 0
        while i < length {
            deb.field_value(indent + 1, key_id)
            deb.field_value(indent + 1, elem_id)
            i += 1
        }
    }
}

// SliceValue:
// uint(n) (n FieldValue)
function (mutable deb: &Debugger).slice_value(indent: Tab, wire: &WireType) {
    let elem_id = wire.slice_t.elem
    let u = deb.uint64()
    let length = u as integer
    deb.dump("Start of slice of length %d", length)
    {
        let mutable i = 0
        while i < length {
            deb.field_value(indent, elem_id)
            i += 1
        }
    }
}

// StructValue:
// (uint(fieldDelta) FieldValue)*
function (mutable deb: &Debugger).struct_value(mutable indent: Tab, id: TypeId) {
    deb.dump("Start of struct value of %q id=%d\n<<\n", id.name(), id)
    fmt::fprintf(os::stderr, "%s%s struct {\n", indent, id.name())
    let (wire, ok) = deb.wire_type[id]
    if not ok {
        errorf("type id %d not defined", id)
    }
    let strct = wire.struct_t
    let mutable field_num = -1
    indent += 1
    loop {
        let delta = deb.uint64()
        if delta == 0 {
            break
        }
        field_num += delta as integer
        if field_num < 0 or field_num >= strct.field.length() {
            deb.dump("field number out of range: prevField=%d delta=%d", field_num - (delta as integer), delta)
            break
        }
        fmt::fprintf(os::stderr, "%sfield %d:\t%s\n", indent, field_num, wire.struct_t.field[field_num].name)
        deb.field_value(indent + 1, strct.field[field_num].id)
    }
    indent -= 1
    fmt::fprintf(os::stderr, "%s} // end %s struct\n", indent, id.name())
    deb.dump(">> End of struct value of type %d %q", id, id.name())
}

// GobEncoderValue:
// uint(n) byte*n
function (mutable deb: &Debugger).gob_encoder_value(indent: Tab, id: TypeId) {
    let len = deb.uint64()
    deb.dump("GobEncoder value of %q id=%d, length %d\n", id.name(), id, len)
    fmt::fprintf(os::stderr, "%s%s (implements GobEncoder)\n", indent, id.name())
    let data = ([byte])::with_length(len)
    let (_, err) = deb.r.read(data)
    if err != nil {
        errorf("gobEncoder data read: %s", err)
    }
    fmt::fprintf(os::stderr, "%s[% .2x]\n", indent + 1, data)
}
