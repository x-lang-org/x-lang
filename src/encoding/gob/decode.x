// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go run decgen.go -output dec_helpers.go

// Translated from go1.27.5 src/encoding/gob/decode.go
module gob

import encoding
import errors
import internal.saferio
import io
import math
import math.bits
import reflect

let err_bad_uint = errors::new("gob: encoded unsigned integer out of range")

let err_bad_type = errors::new("gob: unknown type id or corrupted data")

let err_range = errors::new("gob: bad data: field numbers out of bounds")

type DecHelper = (&DecoderState, reflect::Value, integer, Error) -> boolean

// DecoderState is the execution state of an instance of the decoder. A new state
// is created for nested objects.
struct DecoderState {
    dec: &Decoder,
    b: &DecBuffer,
    fieldnum: integer,
    next: &DecoderState,
}

// DecBuffer is an extremely simple, fast implementation of a read-only byte buffer.
// It is initialized by calling Size and then copying the data into the slice returned by Bytes().
struct DecBuffer {
    data: [byte],
    offset: integer,
}

export function (mutable d: &DecBuffer).read(p: [byte]) -> (integer, Error) {
    let n = p.copy_from(d.data[d.offset..])
    if n == 0 and p.length() != 0 {
        return (0, io::eof)
    }
    d.offset += n
    return (n, nil)
}

export function (mutable d: &DecBuffer).drop(n: integer) {
    if n > d.len() {
        panic("drop")
    }
    d.offset += n
}

export function (mutable d: &DecBuffer).read_byte() -> (byte, Error) {
    if d.offset >= d.data.length() {
        return (0, io::eof)
    }
    let c = d.data[d.offset]
    d.offset += 1
    return (c, nil)
}

export function (d: &DecBuffer).len() -> integer {
    return d.data.length() - d.offset
}

export function (d: &DecBuffer).bytes() -> [byte] {
    return d.data[d.offset..]
}

// DecBuffer.set_bytes sets the buffer to the bytes, discarding any existing data.
export function (mutable d: &DecBuffer).set_bytes(data: [byte]) {
    d.data = data
    d.offset = 0
}

export function (mutable d: &DecBuffer).reset() {
    d.data = d.data[0..<0]
    d.offset = 0
}

// We pass the bytes.Buffer separately for easier testing of the infrastructure
// without requiring a full Decoder.
function (mutable dec: &Decoder).new_decoder_state(buf: &DecBuffer) -> &DecoderState {
    let mutable d = dec.free_list
    if d == nil {
        d = &DecoderState {}
        d.dec = dec
    } else {
        dec.free_list = d.next
    }
    d.b = buf
    return d
}

function (mutable dec: &Decoder).free_decoder_state(mutable d: &DecoderState) {
    d.next = dec.free_list
    dec.free_list = d
}

function overflow(name: string) -> Error {
    return errors::new("value for \"" + name + "\" out of range")
}

// decode_uint_reader reads an encoded unsigned integer from an io.Reader.
// Used only by the Decoder to read the message length.
function decode_uint_reader(r: io::Reader, buf: [byte]) -> (uint64, integer, Error) {
    let mutable x: uint64 = 0
    let mutable width: integer = 0
    let mutable err: Error = nil
    width = 1
    let mutable n: integer = 0
    (n, err) = io::read_full(r, buf[0..<width])
    if n == 0 {
        return (x, width, err)
    }
    let b = buf[0]
    if b <= 0x7f {
        return (b as uint64, width, nil)
    }
    n = -(b as int8 as integer)
    if n > UINT64_SIZE {
        err = err_bad_uint
        return (x, width, err)
    }
    (width, err) = io::read_full(r, buf[0..<n])
    if err != nil {
        if err == io::eof {
            err = io::err_unexpected_eof
        }
        return (x, width, err)
    }
    for b in buf[0..<width] {
        x = (x << 8) | (b as uint64)
    }
    width += 1
    return (x, width, err)
}

// DecoderState.decode_uint reads an encoded unsigned integer from state.r.
// Does not check for overflow.
function (mutable state: &DecoderState).decode_uint() -> uint64 {
    let mutable x: uint64 = 0
    let (b, err) = state.b.read_byte()
    if err != nil {
        error_(err)
    }
    if b <= 0x7f {
        return b as uint64
    }
    let n = -(b as int8 as integer)
    if n > UINT64_SIZE {
        error_(err_bad_uint)
    }
    let buf = state.b.bytes()
    if buf.length() < n {
        errorf("invalid uint data length %d: exceeds input size %d", n, buf.length())
    }
    for b in buf[0..<n] {
        x = (x << 8) | (b as uint64)
    }
    state.b.drop(n)
    return x
}

// DecoderState.decode_int reads an encoded signed integer from state.r.
// Does not check for overflow.
function (mutable state: &DecoderState).decode_int() -> int64 {
    let x = state.decode_uint()
    if x & 1 != 0 {
        return ~((x >> 1) as int64)
    }
    return (x >> 1) as int64
}

// DecoderState.get_length decodes the next uint and makes sure it is a possible
// size for a data item that follows, which means it must fit in a
// non-negative int and fit in the buffer.
function (mutable state: &DecoderState).get_length() -> (integer, boolean) {
    let n = state.decode_uint() as integer
    if n < 0 or state.b.len() < n or TOO_BIG <= n {
        return (0, false)
    }
    return (n, true)
}

// DecOp is the signature of a decoding operator for a given type.
type DecOp = (&DecInstr, &DecoderState, reflect::Value) -> unit

// The 'instructions' of the decoding machine
struct DecInstr {
    op: DecOp,
    field: integer,
    index: [integer],
    ovfl: Error,
}

// ignore_uint discards a uint value with no destination.
function ignore_uint(i: &DecInstr, mutable state: &DecoderState, v: reflect::Value) {
    state.decode_uint()
}

// ignore_two_uints discards a uint value with no destination. It's used to skip
// complex values.
function ignore_two_uints(i: &DecInstr, mutable state: &DecoderState, v: reflect::Value) {
    state.decode_uint()
    state.decode_uint()
}

// dec_alloc takes a value and returns a settable value that can
// be assigned to. If the value is a pointer, decAlloc guarantees it points to storage.
// The callers to the individual decoders are expected to have used decAlloc.
// The individual decoders don't need it.
function dec_alloc(mutable v: reflect::Value) -> reflect::Value {
    while v.kind() == reflect::POINTER {
        if v.is_nil() {
            v.set(reflect::new(v.type().elem()))
        }
        v = v.elem()
    }
    return v
}

// dec_bool decodes a uint and stores it as a boolean in value.
function dec_bool(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    value.set_bool(state.decode_uint() != 0)
}

// dec_int8 decodes an integer and stores it as an int8 in value.
function dec_int8(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    let v = state.decode_int()
    if v < math::MIN_INT8 or math::MAX_INT8 < v {
        error_(i.ovfl)
    }
    value.set_int(v)
}

// dec_uint8 decodes an unsigned integer and stores it as a uint8 in value.
function dec_uint8(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    let v = state.decode_uint()
    if math::MAX_UINT8 < v {
        error_(i.ovfl)
    }
    value.set_uint(v)
}

// dec_int16 decodes an integer and stores it as an int16 in value.
function dec_int16(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    let v = state.decode_int()
    if v < math::MIN_INT16 or math::MAX_INT16 < v {
        error_(i.ovfl)
    }
    value.set_int(v)
}

// dec_uint16 decodes an unsigned integer and stores it as a uint16 in value.
function dec_uint16(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    let v = state.decode_uint()
    if math::MAX_UINT16 < v {
        error_(i.ovfl)
    }
    value.set_uint(v)
}

// dec_int32 decodes an integer and stores it as an int32 in value.
function dec_int32(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    let v = state.decode_int()
    if v < math::MIN_INT32 or math::MAX_INT32 < v {
        error_(i.ovfl)
    }
    value.set_int(v)
}

// dec_uint32 decodes an unsigned integer and stores it as a uint32 in value.
function dec_uint32(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    let v = state.decode_uint()
    if math::MAX_UINT32 < v {
        error_(i.ovfl)
    }
    value.set_uint(v)
}

// dec_int64 decodes an integer and stores it as an int64 in value.
function dec_int64(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    let v = state.decode_int()
    value.set_int(v)
}

// dec_uint64 decodes an unsigned integer and stores it as a uint64 in value.
function dec_uint64(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    let v = state.decode_uint()
    value.set_uint(v)
}

// Floating-point numbers are transmitted as uint64s holding the bits
// of the underlying representation. They are sent byte-reversed, with
// the exponent end coming out first, so integer floating point numbers
// (for example) transmit more compactly. This routine does the
// unswizzling.
function float64_from_bits(u: uint64) -> float {
    let v = bits::reverse_bytes64(u)
    return math::float64frombits(v)
}

// float32_from_bits decodes an unsigned integer, treats it as a 32-bit floating-point
// number, and returns it. It's a helper function for float32 and complex64.
// It returns a float64 because that's what reflection needs, but its return
// value is known to be accurately representable in a float32.
function float32_from_bits(u: uint64, ovfl: Error) -> float {
    let v = float64_from_bits(u)
    let mutable av = v
    if av < 0 {
        av = -av
    }
    if math::MAX_FLOAT32 < av and av <= math::MAX_FLOAT64 {
        error_(ovfl)
    }
    return v
}

// dec_float32 decodes an unsigned integer, treats it as a 32-bit floating-point
// number, and stores it in value.
function dec_float32(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    value.set_float(float32_from_bits(state.decode_uint(), i.ovfl))
}

// dec_float64 decodes an unsigned integer, treats it as a 64-bit floating-point
// number, and stores it in value.
function dec_float64(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    value.set_float(float64_from_bits(state.decode_uint()))
}

// dec_complex64 decodes a pair of unsigned integers, treats them as a
// pair of floating point numbers, and stores them as a complex64 in value.
// The real part comes first.
function dec_complex64(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    let real = float32_from_bits(state.decode_uint(), i.ovfl)
    let imag = float32_from_bits(state.decode_uint(), i.ovfl)
    value.set_complex(complex(real, imag))
}

// dec_complex128 decodes a pair of unsigned integers, treats them as a
// pair of floating point numbers, and stores them as a complex128 in value.
// The real part comes first.
function dec_complex128(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    let real = float64_from_bits(state.decode_uint())
    let imag = float64_from_bits(state.decode_uint())
    value.set_complex(complex(real, imag))
}

// dec_uint8_slice decodes a byte slice and stores in value a slice header
// describing the data.
// uint8 slices are encoded as an unsigned count followed by the raw bytes.
function dec_uint8_slice(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    let (n, ok) = state.get_length()
    if not ok {
        errorf("bad %s slice length: %d", value.type(), n)
    }
    if value.cap() < n {
        let safe = saferio::slice_cap<byte>(n as uint64)
        if safe < 0 {
            errorf("%s slice too big: %d elements", value.type(), n)
        }
        value.set(reflect::make_slice(value.type(), safe, safe))
        let mutable ln = safe
        let mutable i = 0
        while i < n {
            if i >= ln {
                value.grow(1)
            }
            ln = value.cap()
            if ln > n {
                ln = n
            }
            value.set_len(ln)
            let sub = value.slice(i, ln)
            {
                let (_, err) = state.b.read(sub.bytes())
                if err != nil {
                    errorf("error decoding []byte at %d: %s", i, err)
                }
            }
            i = ln
        }
    } else {
        value.set_len(n)
        {
            let (_, err) = state.b.read(value.bytes())
            if err != nil {
                errorf("error decoding []byte: %s", err)
            }
        }
    }
}

// dec_string decodes byte array and stores in value a string header
// describing the data.
// Strings are encoded as an unsigned count followed by the raw bytes.
function dec_string(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    let (n, ok) = state.get_length()
    if not ok {
        errorf("bad %s slice length: %d", value.type(), n)
    }
    let data = state.b.bytes()
    if data.length() < n {
        errorf("invalid string length %d: exceeds input size %d", n, data.length())
    }
    let s = data[..<n] as string
    state.b.drop(n)
    value.set_string(s)
}

// ignore_uint8_array skips over the data for a byte slice value with no destination.
function ignore_uint8_array(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
    let (n, ok) = state.get_length()
    if not ok {
        errorf("slice length too large")
    }
    let bn = state.b.len()
    if bn < n {
        errorf("invalid slice length %d: exceeds input size %d", n, bn)
    }
    state.b.drop(n)
}

// The encoder engine is an array of instructions indexed by field number of the incoming
// decoder. It is executed with random access according to field number.
struct DecEngine {
    instr: [DecInstr],
    num_instr: integer,
}

// Decoder.decode_single decodes a top-level value that is not a struct and stores it in value.
// Such values are preceded by a zero, making them have the memory layout of a
// struct field (although with an illegal field number).
function (mutable dec: &Decoder).decode_single(mutable engine: &DecEngine, value: reflect::Value) {
    let mutable state = dec.new_decoder_state(&dec.buf)
    defer dec.free_decoder_state(state)
    state.fieldnum = SINGLETON_FIELD
    if state.decode_uint() != 0 {
        errorf("decode: corrupted data: non-zero delta for singleton")
    }
    let instr = &engine.instr[SINGLETON_FIELD]
    instr.op(instr, state, value)
}

// Decoder.decode_struct decodes a top-level struct and stores it in value.
// Indir is for the value, not the type. At the time of the call it may
// differ from ut.indir, which was computed when the engine was built.
// This state cannot arise for decodeSingle, which is called directly
// from the user's value, not from the innards of an engine.
function (mutable dec: &Decoder).decode_struct(mutable engine: &DecEngine, value: reflect::Value) {
    let mutable state = dec.new_decoder_state(&dec.buf)
    defer dec.free_decoder_state(state)
    state.fieldnum = -1
    while state.b.len() > 0 {
        let delta = state.decode_uint() as integer
        if delta < 0 {
            errorf("decode: corrupted data: negative delta")
        }
        if delta == 0 {
            break
        }
        if state.fieldnum >= engine.instr.length() - delta {
            error_(err_range)
        }
        let fieldnum = state.fieldnum + delta
        let instr = &engine.instr[fieldnum]
        let mutable field = reflect::Value {}
        if instr.index != nil {
            field = value.field_by_index(instr.index)
            if field.kind() == reflect::POINTER {
                field = dec_alloc(field)
            }
        }
        instr.op(instr, state, field)
        state.fieldnum = fieldnum
    }
}

let mutable no_value = reflect::Value {}

// Decoder.ignore_struct discards the data for a struct with no destination.
function (mutable dec: &Decoder).ignore_struct(mutable engine: &DecEngine) {
    let mutable state = dec.new_decoder_state(&dec.buf)
    defer dec.free_decoder_state(state)
    state.fieldnum = -1
    while state.b.len() > 0 {
        let delta = state.decode_uint() as integer
        if delta < 0 {
            errorf("ignore decode: corrupted data: negative delta")
        }
        if delta == 0 {
            break
        }
        let fieldnum = state.fieldnum + delta
        if fieldnum >= engine.instr.length() {
            error_(err_range)
        }
        let instr = &engine.instr[fieldnum]
        instr.op(instr, state, no_value)
        state.fieldnum = fieldnum
    }
}

// Decoder.ignore_single discards the data for a top-level non-struct value with no
// destination. It's used when calling Decode with a nil value.
function (mutable dec: &Decoder).ignore_single(mutable engine: &DecEngine) {
    let mutable state = dec.new_decoder_state(&dec.buf)
    defer dec.free_decoder_state(state)
    state.fieldnum = SINGLETON_FIELD
    let delta = state.decode_uint() as integer
    if delta != 0 {
        errorf("decode: corrupted data: non-zero delta for singleton")
    }
    let instr = &engine.instr[SINGLETON_FIELD]
    instr.op(instr, state, no_value)
}

// Decoder.decode_array_helper does the work for decoding arrays and slices.
function (dec: &Decoder).decode_array_helper(mutable state: &DecoderState, value: reflect::Value, elem_op: DecOp, length: integer, ovfl: Error, helper: DecHelper) {
    if helper != nil and helper(state, value, length, ovfl) {
        return
    }
    let instr = &DecInstr { op: elem_op, field: 0, index: nil, ovfl: ovfl }
    let is_ptr = value.type().elem().kind() == reflect::POINTER
    let mutable ln = value.len()
    {
        let mutable i = 0
        while i < length {
            if state.b.len() == 0 {
                errorf("decoding array or slice: length exceeds input size (%d elements)", length)
            }
            if i >= ln {
                value.grow(1)
                let mutable cp = value.cap()
                if cp > length {
                    cp = length
                }
                value.set_len(cp)
                ln = cp
            }
            let mutable v = value.index(i)
            if is_ptr {
                v = dec_alloc(v)
            }
            elem_op(instr, state, v)
            i += 1
        }
    }
}

// Decoder.decode_array decodes an array and stores it in value.
// The length is an unsigned integer preceding the elements. Even though the length is redundant
// (it's part of the type), it's a useful check and is included in the encoding.
function (mutable dec: &Decoder).decode_array(mutable state: &DecoderState, value: reflect::Value, elem_op: DecOp, length: integer, ovfl: Error, helper: DecHelper) {
    {
        let n = state.decode_uint()
        if n != length as uint64 {
            errorf("length mismatch in decodeArray")
        }
    }
    dec.decode_array_helper(state, value, elem_op, length, ovfl, helper)
}

// decode_into_value is a helper for map decoding.
function decode_into_value(state: &DecoderState, op: DecOp, is_ptr: boolean, value: reflect::Value, instr: &DecInstr) -> reflect::Value {
    let mutable v = value
    if is_ptr {
        v = dec_alloc(value)
    }
    op(instr, state, v)
    return value
}

// Decoder.decode_map decodes a map and stores it in value.
// Maps are encoded as a length followed by key:value pairs.
// Because the internals of maps are not visible to us, we must
// use reflection rather than pointer magic.
function (dec: &Decoder).decode_map(mtyp: reflect::Type, mutable state: &DecoderState, value: reflect::Value, key_op: DecOp, elem_op: DecOp, ovfl: Error) {
    let n = state.decode_uint() as integer
    if value.is_nil() {
        let mutable safe = saferio::slice_cap_with_size(mtyp.elem().size() as uint64, n as uint64)
        if safe < 0 {
            safe = 1
        }
        value.set(reflect::make_map_with_size(mtyp, safe))
    }
    let key_is_ptr = mtyp.key().kind() == reflect::POINTER
    let elem_is_ptr = mtyp.elem().kind() == reflect::POINTER
    let key_instr = &DecInstr { op: key_op, field: 0, index: nil, ovfl: ovfl }
    let elem_instr = &DecInstr { op: elem_op, field: 0, index: nil, ovfl: ovfl }
    let key_p = reflect::new(mtyp.key())
    let elem_p = reflect::new(mtyp.elem())
    {
        let mutable i = 0
        while i < n {
            let key = decode_into_value(state, key_op, key_is_ptr, key_p.elem(), key_instr)
            let elem = decode_into_value(state, elem_op, elem_is_ptr, elem_p.elem(), elem_instr)
            value.set_map_index(key, elem)
            key_p.elem().set_zero()
            elem_p.elem().set_zero()
            i += 1
        }
    }
}

// Decoder.ignore_array_helper does the work for discarding arrays and slices.
function (dec: &Decoder).ignore_array_helper(mutable state: &DecoderState, elem_op: DecOp, length: integer) {
    let instr = &DecInstr { op: elem_op, field: 0, index: nil, ovfl: errors::new("no error") }
    {
        let mutable i = 0
        while i < length {
            if state.b.len() == 0 {
                errorf("decoding array or slice: length exceeds input size (%d elements)", length)
            }
            elem_op(instr, state, no_value)
            i += 1
        }
    }
}

// Decoder.ignore_array discards the data for an array value with no destination.
function (mutable dec: &Decoder).ignore_array(mutable state: &DecoderState, elem_op: DecOp, length: integer) {
    {
        let n = state.decode_uint()
        if n != length as uint64 {
            errorf("length mismatch in ignoreArray")
        }
    }
    dec.ignore_array_helper(state, elem_op, length)
}

// Decoder.ignore_map discards the data for a map value with no destination.
function (dec: &Decoder).ignore_map(mutable state: &DecoderState, key_op: DecOp, elem_op: DecOp) {
    let n = state.decode_uint() as integer
    let key_instr = &DecInstr { op: key_op, field: 0, index: nil, ovfl: errors::new("no error") }
    let elem_instr = &DecInstr { op: elem_op, field: 0, index: nil, ovfl: errors::new("no error") }
    {
        let mutable i = 0
        while i < n {
            key_op(key_instr, state, no_value)
            elem_op(elem_instr, state, no_value)
            i += 1
        }
    }
}

// Decoder.decode_slice decodes a slice and stores it in value.
// Slices are encoded as an unsigned length followed by the elements.
function (mutable dec: &Decoder).decode_slice(mutable state: &DecoderState, value: reflect::Value, elem_op: DecOp, ovfl: Error, helper: DecHelper) {
    let u = state.decode_uint()
    let typ = value.type()
    let size = typ.elem().size() as uint64
    let n_bytes = u * size
    let n = u as integer
    if n < 0 or n as uint64 != u or n_bytes > TOO_BIG or (size > 0 and n_bytes / size != u) {
        errorf("%s slice too big: %d elements of %d bytes", typ.elem(), u, size)
    }
    if value.cap() < n {
        let safe = saferio::slice_cap_with_size(size, n as uint64)
        if safe < 0 {
            errorf("%s slice too big: %d elements of %d bytes", typ.elem(), u, size)
        }
        value.set(reflect::make_slice(typ, safe, safe))
    } else {
        value.set_len(n)
    }
    dec.decode_array_helper(state, value, elem_op, n, ovfl, helper)
}

// Decoder.ignore_slice skips over the data for a slice value with no destination.
function (mutable dec: &Decoder).ignore_slice(mutable state: &DecoderState, elem_op: DecOp) {
    dec.ignore_array_helper(state, elem_op, state.decode_uint() as integer)
}

// Decoder.decode_interface decodes an interface value and stores it in value.
// Interfaces are encoded as the name of a concrete type followed by a value.
// If the name is empty, the value is nil and no value is sent.
function (mutable dec: &Decoder).decode_interface(ityp: reflect::Type, mutable state: &DecoderState, value: reflect::Value) {
    let nr = state.decode_uint()
    if nr > 1 << 31 {
        errorf("invalid type name length %d", nr)
    }
    if nr > state.b.len() as uint64 {
        errorf("invalid type name length %d: exceeds input size", nr)
    }
    let n = nr as integer
    let name = state.b.bytes()[..<n]
    state.b.drop(n)
    if name.length() == 0 {
        value.set_zero()
        return
    }
    if name.length() > 1024 {
        errorf("name too long (%d bytes): %.20q...", name.length(), name)
    }
    let (typi, ok) = name_to_concrete_type.load(name as string)
    if not ok {
        errorf("name not registered for interface: %q", name)
    }
    let typ = assert_as<reflect::Type>(typi)
    let concrete_id = dec.decode_type_sequence(true)
    if concrete_id < 0 {
        error_(dec.err)
    }
    state.decode_uint()
    let v = alloc_value(typ)
    dec.decode_value_inner(concrete_id, v)
    if dec.err != nil {
        error_(dec.err)
    }
    if not typ.assignable_to(ityp) {
        errorf("%s is not assignable to type %s", typ, ityp)
    }
    value.set(v)
}

// Decoder.ignore_interface discards the data for an interface value with no destination.
function (mutable dec: &Decoder).ignore_interface(mutable state: &DecoderState) {
    let (mutable n, mutable ok) = state.get_length()
    if not ok {
        errorf("bad interface encoding: name too large for buffer")
    }
    let bn = state.b.len()
    if bn < n {
        errorf("invalid interface value length %d: exceeds input size %d", n, bn)
    }
    state.b.drop(n)
    let id = dec.decode_type_sequence(true)
    if id < 0 {
        error_(dec.err)
    }
    (n, ok) = state.get_length()
    if not ok {
        errorf("bad interface encoding: data length too large for buffer")
    }
    state.b.drop(n)
}

// Decoder.decode_gob_decoder decodes something implementing the GobDecoder interface.
// The data is encoded as a byte slice.
function (dec: &Decoder).decode_gob_decoder(ut: &UserTypeInfo, mutable state: &DecoderState, value: reflect::Value) {
    let (n, ok) = state.get_length()
    if not ok {
        errorf("GobDecoder: length too large for buffer")
    }
    let mutable b = state.b.bytes()
    if b.length() < n {
        errorf("GobDecoder: invalid data length %d: exceeds input size %d", n, b.length())
    }
    b = b[..<n]
    state.b.drop(n)
    let mutable err: Error = nil
    when ut.external_dec is {
        X_GOB => {
            let (gob_decoder, _) = reflect::type_assert<GobDecoder>(value)
            err = gob_decoder.gob_decode(b)
        }
        X_BINARY => {
            let (binary_unmarshaler, _) = reflect::type_assert<encoding::BinaryUnmarshaler>(value)
            err = binary_unmarshaler.unmarshal_binary(b)
        }
        X_TEXT => {
            let (text_unmarshaler, _) = reflect::type_assert<encoding::TextUnmarshaler>(value)
            err = text_unmarshaler.unmarshal_text(b)
        }
    }
    if err != nil {
        error_(err)
    }
}

// Decoder.ignore_gob_decoder discards the data for a GobDecoder value with no destination.
function (dec: &Decoder).ignore_gob_decoder(mutable state: &DecoderState) {
    let (n, ok) = state.get_length()
    if not ok {
        errorf("GobDecoder: length too large for buffer")
    }
    let bn = state.b.len()
    if bn < n {
        errorf("GobDecoder: invalid data length %d: exceeds input size %d", n, bn)
    }
    state.b.drop(n)
}

// Index by Go types.
let mutable dec_op_table: [DecOp; 25] = [
    nil, dec_bool, nil, dec_int8, dec_int16, dec_int32, dec_int64, nil, dec_uint8, dec_uint16,
    dec_uint32, dec_uint64, nil, dec_float32, dec_float64, dec_complex64, dec_complex128, nil,
    nil, nil, nil, nil, nil, nil, dec_string
]

// Indexed by gob types.  tComplex will be added during type.init().
let dec_ignore_op_map = {
    t_bool: ignore_uint,
    t_int: ignore_uint,
    t_uint: ignore_uint,
    t_float: ignore_uint,
    t_bytes: ignore_uint8_array,
    t_string: ignore_uint8_array,
    t_complex: ignore_two_uints,
}

// Decoder.dec_op_for returns the decoding op for the base type under rt and
// the indirection count to reach it.
function (mutable dec: &Decoder).dec_op_for(wire_id: TypeId, rt: reflect::Type, mutable name: string, mutable in_progress: {reflect::Type: &DecOp}) -> &DecOp {
    let ut = user_type(rt)
    if ut.external_dec != 0 {
        return dec.gob_decode_op_for(ut)
    }
    {
        let op_ptr = in_progress[rt]
        if op_ptr != nil {
            return op_ptr
        }
    }
    let typ = ut.base
    let mutable op: DecOp = nil
    let k = typ.kind()
    if k as integer < dec_op_table.length() {
        op = dec_op_table[k]
    }
    if op == nil {
        in_progress[rt] = &op
        {
            let t = typ
            when t.kind() is {
                reflect::ARRAY => {
                    name = "element of " + name
                    let elem_id = dec.wire_type[wire_id].array_t.elem
                    let elem_op = dec.dec_op_for(elem_id, t.elem(), name, in_progress)
                    let ovfl = overflow(name)
                    let helper = dec_array_helper[t.elem().kind()]
                    op = function(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
                        state.dec.decode_array(state, value, *elem_op, t.len(), ovfl, helper)
                    }
                }
                reflect::MAP => {
                    let key_id = dec.wire_type[wire_id].map_t.key
                    let elem_id = dec.wire_type[wire_id].map_t.elem
                    let key_op = dec.dec_op_for(key_id, t.key(), "key of " + name, in_progress)
                    let elem_op = dec.dec_op_for(elem_id, t.elem(), "element of " + name, in_progress)
                    let ovfl = overflow(name)
                    op = function(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
                        state.dec.decode_map(t, state, value, *key_op, *elem_op, ovfl)
                    }
                }
                reflect::SLICE => {
                    name = "element of " + name
                    if t.elem().kind() == reflect::UINT8 {
                        op = dec_uint8_slice
                        break
                    }
                    let mutable elem_id: TypeId = 0
                    {
                        let tt = builtin_id_to_type(wire_id)
                        if tt != nil {
                            elem_id = (assert_as<&SliceType>(tt)).elem
                        } else {
                            elem_id = dec.wire_type[wire_id].slice_t.elem
                        }
                    }
                    let elem_op = dec.dec_op_for(elem_id, t.elem(), name, in_progress)
                    let ovfl = overflow(name)
                    let helper = dec_slice_helper[t.elem().kind()]
                    op = function(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
                        state.dec.decode_slice(state, value, *elem_op, ovfl, helper)
                    }
                }
                reflect::STRUCT => {
                    let ut = user_type(typ)
                    let (engine_ptr, err) = dec.get_dec_engine_ptr(wire_id, ut)
                    if err != nil {
                        error_(err)
                    }
                    op = function(i: &DecInstr, state: &DecoderState, value: reflect::Value) {
                        dec.decode_struct(*engine_ptr, value)
                    }
                }
                reflect::INTERFACE => {
                    op = function(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
                        state.dec.decode_interface(t, state, value)
                    }
                }
            }
        }
    }
    if op == nil {
        errorf("decode can't handle type %s", rt)
    }
    return &op
}

let max_ignore_nesting_depth = 10000

// Decoder.dec_ignore_op_for returns the decoding op for a field that has no destination.
function (mutable dec: &Decoder).dec_ignore_op_for(wire_id: TypeId, mutable in_progress: {TypeId: &DecOp}) -> &DecOp {
    dec.ignore_depth += 1
    defer function() {
        dec.ignore_depth -= 1
    }()
    if dec.ignore_depth > max_ignore_nesting_depth {
        error_(errors::new("invalid nesting depth"))
    }
    {
        let op_ptr = in_progress[wire_id]
        if op_ptr != nil {
            return op_ptr
        }
    }
    let (mutable op, ok) = dec_ignore_op_map[wire_id]
    if not ok {
        in_progress[wire_id] = &op
        if wire_id == t_interface {
            op = function(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
                state.dec.ignore_interface(state)
            }
            return &op
        }
        let wire = dec.wire_type[wire_id]
        when {
            wire == nil => {
                errorf("bad data: undefined type %s", wire_id.string())
            }
            wire.array_t != nil => {
                let elem_id = wire.array_t.elem
                let elem_op = dec.dec_ignore_op_for(elem_id, in_progress)
                op = function(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
                    state.dec.ignore_array(state, *elem_op, wire.array_t.len)
                }
            }
            wire.map_t != nil => {
                let key_id = dec.wire_type[wire_id].map_t.key
                let elem_id = dec.wire_type[wire_id].map_t.elem
                let key_op = dec.dec_ignore_op_for(key_id, in_progress)
                let elem_op = dec.dec_ignore_op_for(elem_id, in_progress)
                op = function(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
                    state.dec.ignore_map(state, *key_op, *elem_op)
                }
            }
            wire.slice_t != nil => {
                let elem_id = wire.slice_t.elem
                let elem_op = dec.dec_ignore_op_for(elem_id, in_progress)
                op = function(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
                    state.dec.ignore_slice(state, *elem_op)
                }
            }
            wire.struct_t != nil => {
                let (engine_ptr, err) = dec.get_ignore_engine_ptr(wire_id)
                if err != nil {
                    error_(err)
                }
                op = function(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
                    state.dec.ignore_struct(*engine_ptr)
                }
            }
            wire.gob_encoder_t != nil | wire.binary_marshaler_t != nil | wire.text_marshaler_t != nil => {
                op = function(i: &DecInstr, mutable state: &DecoderState, value: reflect::Value) {
                    state.dec.ignore_gob_decoder(state)
                }
            }
        }
    }
    if op == nil {
        errorf("bad data: ignore can't handle type %s", wire_id.string())
    }
    return &op
}

// Decoder.gob_decode_op_for returns the op for a type that is known to implement
// GobDecoder.
function (dec: &Decoder).gob_decode_op_for(ut: &UserTypeInfo) -> &DecOp {
    let mutable rcvr_type = ut.user
    if ut.dec_indir == -1 {
        rcvr_type = reflect::pointer_to(rcvr_type)
    } else if ut.dec_indir > 0 {
        {
            let mutable i = 0 as int8
            while i < ut.dec_indir {
                rcvr_type = rcvr_type.elem()
                i += 1
            }
        }
    }
    let mutable op: DecOp = nil
    op = function(i: &DecInstr, mutable state: &DecoderState, mutable value: reflect::Value) {
        if value.kind() != reflect::POINTER and rcvr_type.kind() == reflect::POINTER {
            value = value.addr()
        }
        state.dec.decode_gob_decoder(ut, state, value)
    }
    return &op
}

// Decoder.compatible_type asks: Are these two gob Types compatible?
// Answers the question for basic types, arrays, maps and slices, plus
// GobEncoder/Decoder pairs.
// Structs are considered ok; fields will be checked later.
function (mutable dec: &Decoder).compatible_type(fr: reflect::Type, fw: TypeId, mutable in_progress: {reflect::Type: TypeId}) -> boolean {
    {
        let (rhs, ok) = in_progress[fr]
        if ok {
            return rhs == fw
        }
    }
    in_progress[fr] = fw
    let ut = user_type(fr)
    let (wire, ok) = dec.wire_type[fw]
    if (ut.external_dec == X_GOB) != (ok and wire.gob_encoder_t != nil) or (ut.external_dec == X_BINARY) != (ok and wire.binary_marshaler_t != nil) or (ut.external_dec == X_TEXT) != (ok and wire.text_marshaler_t != nil) {
        return false
    }
    if ut.external_dec != 0 {
        return true
    }
    {
        let t = ut.base
        when t.kind() is {
            reflect::BOOL => {
                return fw == t_bool
            }
            reflect::INT | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 => {
                return fw == t_int
            }
            reflect::UINT | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::UINTPTR => {
                return fw == t_uint
            }
            reflect::FLOAT32 | reflect::FLOAT64 => {
                return fw == t_float
            }
            reflect::COMPLEX64 | reflect::COMPLEX128 => {
                return fw == t_complex
            }
            reflect::STRING => {
                return fw == t_string
            }
            reflect::INTERFACE => {
                return fw == t_interface
            }
            reflect::ARRAY => {
                if not ok or wire.array_t == nil {
                    return false
                }
                let array = wire.array_t
                return t.len() == array.len and dec.compatible_type(t.elem(), array.elem, in_progress)
            }
            reflect::MAP => {
                if not ok or wire.map_t == nil {
                    return false
                }
                let map_type = wire.map_t
                return dec.compatible_type(t.key(), map_type.key, in_progress) and dec.compatible_type(t.elem(), map_type.elem, in_progress)
            }
            reflect::SLICE => {
                if t.elem().kind() == reflect::UINT8 {
                    return fw == t_bytes
                }
                let mutable sw: &SliceType = nil
                {
                    let tt = builtin_id_to_type(fw)
                    if tt != nil {
                        (sw, _) = try_as<&SliceType>(tt)
                    } else if wire != nil {
                        sw = wire.slice_t
                    }
                }
                let elem = user_type(t.elem()).base
                return sw != nil and dec.compatible_type(elem, sw.elem, in_progress)
            }
            reflect::STRUCT => {
                return true
            }
            _ => {
                return false
            }
        }
    }
}

// Decoder.type_string returns a human-readable description of the type identified by remoteId.
function (mutable dec: &Decoder).type_string(remote_id: TypeId) -> string {
    type_lock.lock()
    defer type_lock.unlock()
    {
        let t = id_to_type(remote_id)
        if t != nil {
            return t.string()
        }
    }
    return dec.wire_type[remote_id].string()
}

// Decoder.compile_single compiles the decoder engine for a non-struct top-level value, including
// GobDecoders.
function (mutable dec: &Decoder).compile_single(remote_id: TypeId, ut: &UserTypeInfo) -> (&DecEngine, Error) {
    let mutable engine: &DecEngine = nil
    let err: Error = nil
    let rt = ut.user
    engine = &DecEngine {}
    engine.instr = ([DecInstr])::with_length(1)
    let name = rt.string()
    if not dec.compatible_type(rt, remote_id, ({reflect::Type: TypeId})::new()) {
        let remote_type = dec.type_string(remote_id)
        if ut.base.kind() == reflect::INTERFACE and remote_id != t_interface {
            return (nil, errors::new("gob: local interface type " + name + " can only be decoded from remote interface type; received concrete type " + remote_type))
        }
        return (nil, errors::new("gob: decoding into local type " + name + ", received remote type " + remote_type))
    }
    let op = dec.dec_op_for(remote_id, rt, name, ({reflect::Type: &DecOp})::new())
    let ovfl = errors::new("value for \"" + name + "\" out of range")
    engine.instr[SINGLETON_FIELD] = DecInstr { op: *op, field: SINGLETON_FIELD, index: nil, ovfl: ovfl }
    engine.num_instr = 1
    return (engine, err)
}

// Decoder.compile_ignore_single compiles the decoder engine for a non-struct top-level value that will be discarded.
function (mutable dec: &Decoder).compile_ignore_single(remote_id: TypeId) -> &DecEngine {
    let mutable engine = &DecEngine {}
    engine.instr = ([DecInstr])::with_length(1)
    let op = dec.dec_ignore_op_for(remote_id, ({TypeId: &DecOp})::new())
    let ovfl = overflow(dec.type_string(remote_id))
    engine.instr[0] = DecInstr { op: *op, field: 0, index: nil, ovfl: ovfl }
    engine.num_instr = 1
    return engine
}

// Decoder.compile_dec compiles the decoder engine for a value. If the value is not a struct,
// it calls out to compileSingle.
function (mutable dec: &Decoder).compile_dec(remote_id: TypeId, ut: &UserTypeInfo) -> (&DecEngine, Error) {
    let mutable engine: &DecEngine = nil
    let mutable err: Error = nil
    defer catch_error(&err)
    let rt = ut.base
    let srt = rt
    if srt.kind() != reflect::STRUCT or ut.external_dec != 0 {
        return dec.compile_single(remote_id, ut)
    }
    let mutable wire_struct: &StructType = nil
    {
        let t = builtin_id_to_type(remote_id)
        if t != nil {
            (wire_struct, _) = try_as<&StructType>(t)
        } else {
            let wire = dec.wire_type[remote_id]
            if wire == nil {
                error_(err_bad_type)
            }
            wire_struct = wire.struct_t
        }
    }
    if wire_struct == nil {
        errorf("type mismatch in decoder: want struct type %s; got non-struct", rt)
    }
    engine = &DecEngine {}
    engine.instr = ([DecInstr])::with_length(wire_struct.field.length())
    let seen = ({reflect::Type: &DecOp})::new()
    {
        let mutable fieldnum = 0
        while fieldnum < wire_struct.field.length() {
            let wire_field = wire_struct.field[fieldnum]
            if wire_field.name == "" {
                errorf("empty name for remote field of type %s", wire_struct.common_type.name)
            }
            let ovfl = overflow(wire_field.name)
            let (local_field, present) = srt.field_by_name(wire_field.name)
            if not present or not is_exported(wire_field.name) {
                let op = dec.dec_ignore_op_for(wire_field.id, ({TypeId: &DecOp})::new())
                engine.instr[fieldnum] = DecInstr { op: *op, field: fieldnum, index: nil, ovfl: ovfl }
                fieldnum += 1
                continue
            }
            if not dec.compatible_type(local_field.type, wire_field.id, ({reflect::Type: TypeId})::new()) {
                errorf("wrong type (%s) for received field %s.%s", local_field.type, wire_struct.common_type.name, wire_field.name)
            }
            let op = dec.dec_op_for(wire_field.id, local_field.type, local_field.name, seen)
            engine.instr[fieldnum] = DecInstr { op: *op, field: fieldnum, index: local_field.index, ovfl: ovfl }
            engine.num_instr += 1
            fieldnum += 1
        }
    }
    return (engine, err)
}

// Decoder.get_dec_engine_ptr returns the engine for the specified type.
function (mutable dec: &Decoder).get_dec_engine_ptr(remote_id: TypeId, ut: &UserTypeInfo) -> (&&DecEngine, Error) {
    let mutable engine_ptr: &&DecEngine = nil
    let mutable err: Error = nil
    let rt = ut.user
    let (mutable decoder_map, mutable ok) = dec.decoder_cache[rt]
    if not ok {
        decoder_map = ({TypeId: &&DecEngine})::new()
        dec.decoder_cache[rt] = decoder_map
    }
    {
        (engine_ptr, ok) = decoder_map[remote_id]
        if not ok {
            engine_ptr = &(&DecEngine)::zero()
            decoder_map[remote_id] = engine_ptr
            (*engine_ptr, err) = dec.compile_dec(remote_id, ut)
            if err != nil {
                decoder_map.remove(remote_id)
            }
        }
    }
    return (engine_ptr, err)
}

// EmptyStruct is the type we compile into when ignoring a struct value.
struct EmptyStruct {}

let empty_struct_type = reflect::type_for<EmptyStruct>()

// Decoder.get_ignore_engine_ptr returns the engine for the specified type when the value is to be discarded.
function (mutable dec: &Decoder).get_ignore_engine_ptr(wire_id: TypeId) -> (&&DecEngine, Error) {
    let mutable engine_ptr: &&DecEngine = nil
    let mutable err: Error = nil
    let mutable ok: boolean = false
    {
        (engine_ptr, ok) = dec.ignorer_cache[wire_id]
        if not ok {
            engine_ptr = &(&DecEngine)::zero()
            dec.ignorer_cache[wire_id] = engine_ptr
            let wire = dec.wire_type[wire_id]
            if wire != nil and wire.struct_t != nil {
                (*engine_ptr, err) = dec.compile_dec(wire_id, user_type(empty_struct_type))
            } else {
                *engine_ptr = dec.compile_ignore_single(wire_id)
            }
            if err != nil {
                dec.ignorer_cache.remove(wire_id)
            }
        }
    }
    return (engine_ptr, err)
}

// Decoder.decode_value_inner decodes the data stream representing a value and stores it in value.
function (mutable dec: &Decoder).decode_value_inner(wire_id: TypeId, mutable value: reflect::Value) {
    defer catch_error(&dec.err)
    if not value.is_valid() {
        dec.decode_ignored_value(wire_id)
        return
    }
    let ut = user_type(value.type())
    let base = ut.base
    let mutable engine_ptr: &&DecEngine = nil
    (engine_ptr, dec.err) = dec.get_dec_engine_ptr(wire_id, ut)
    if dec.err != nil {
        return
    }
    value = dec_alloc(value)
    let engine = *engine_ptr
    {
        let st = base
        if st.kind() == reflect::STRUCT and ut.external_dec == 0 {
            let wt = dec.wire_type[wire_id]
            if engine.num_instr == 0 and st.num_field() > 0 and wt != nil and wt.struct_t.field.length() > 0 {
                let name = base.name()
                errorf("type mismatch: no fields matched compiling decoder for %s", name)
            }
            dec.decode_struct(engine, value)
        } else {
            dec.decode_single(engine, value)
        }
    }
}

// Decoder.decode_ignored_value decodes the data stream representing a value of the specified type and discards it.
function (mutable dec: &Decoder).decode_ignored_value(wire_id: TypeId) {
    let mutable engine_ptr: &&DecEngine = nil
    (engine_ptr, dec.err) = dec.get_ignore_engine_ptr(wire_id)
    if dec.err != nil {
        return
    }
    let wire = dec.wire_type[wire_id]
    if wire != nil and wire.struct_t != nil {
        dec.ignore_struct(*engine_ptr)
    } else {
        dec.ignore_single(*engine_ptr)
    }
}

const INT_BITS = 32 << (~(0 as uint) >> 63)

const UINTPTR_BITS = 32 << (~(0 as uintptr) >> 63)

function init() {
    let mutable iop: DecOp = nil
    let mutable uop: DecOp = nil
    when INT_BITS is {
        32 => {
            iop = dec_int32
            uop = dec_uint32
        }
        64 => {
            iop = dec_int64
            uop = dec_uint64
        }
        _ => {
            panic("gob: unknown size of int/uint")
        }
    }
    dec_op_table[reflect::INT] = iop
    dec_op_table[reflect::UINT] = uop
    when UINTPTR_BITS is {
        32 => {
            uop = dec_uint32
        }
        64 => {
            uop = dec_uint64
        }
        _ => {
            panic("gob: unknown size of uintptr")
        }
    }
    dec_op_table[reflect::UINTPTR] = uop
}

// Gob depends on being able to take the address
// of zeroed Values it creates, so use this wrapper instead
// of the standard reflect.Zero.
// Each call allocates once.
function alloc_value(t: reflect::Type) -> reflect::Value {
    return reflect::new(t).elem()
}
