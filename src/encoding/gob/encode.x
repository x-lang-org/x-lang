// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go run encgen.go -output enc_helpers.go

// Translated from go1.27.5 src/encoding/gob/encode.go
module gob

import encoding
import encoding.binary
import math
import math.bits
import reflect
import sync

const UINT64_SIZE = 8

type EncHelper = (&EncoderState, reflect::Value) -> boolean

// EncoderState is the global execution state of an instance of the encoder.
// Field numbers are delta encoded and always increase. The field
// number is initialized to -1 so 0 comes out as delta(1). A delta of
// 0 terminates the structure.
struct EncoderState {
    enc: &Encoder,
    b: &EncBuffer,
    send_zero: boolean,
    fieldnum: integer,
    buf: [byte; 1 + UINT64_SIZE],
    next: &EncoderState,
}

// EncBuffer is an extremely simple, fast implementation of a write-only byte buffer.
// It never returns a non-nil error, but Write returns an error value so it matches io.Writer.
struct EncBuffer {
    data: [byte],
    scratch: [byte; 64],
}

let mutable enc_buffer_pool = sync::Pool { new: function() -> any {
    let mutable e = &EncBuffer {}
    e.data = e.scratch[0..<0]
    return e
} }

function (mutable e: &EncBuffer).write_byte(c: byte) {
    e.data = e.data.appending(c)
}

export function (mutable e: &EncBuffer).write(p: [byte]) -> (integer, Error) {
    e.data = e.data.extend(p)
    return (p.length(), nil)
}

export function (mutable e: &EncBuffer).write_string(s: string) {
    e.data = e.data.extend(s)
}

export function (e: &EncBuffer).len() -> integer {
    return e.data.length()
}

export function (e: &EncBuffer).bytes() -> [byte] {
    return e.data
}

export function (mutable e: &EncBuffer).reset() {
    if e.data.length() >= TOO_BIG {
        e.data = e.scratch[0..<0]
    } else {
        e.data = e.data[0..<0]
    }
}

function (mutable enc: &Encoder).new_encoder_state(mutable b: &EncBuffer) -> &EncoderState {
    let mutable e = enc.free_list
    if e == nil {
        e = &EncoderState {}
        e.enc = enc
    } else {
        enc.free_list = e.next
    }
    e.send_zero = false
    e.fieldnum = 0
    e.b = b
    if b.data.length() == 0 {
        b.data = b.scratch[0..<0]
    }
    return e
}

function (mutable enc: &Encoder).free_encoder_state(mutable e: &EncoderState) {
    e.next = enc.free_list
    enc.free_list = e
}

// EncoderState.encode_uint writes an encoded unsigned integer to state.b.
function (mutable state: &EncoderState).encode_uint(x: uint64) {
    if x <= 0x7F {
        state.b.write_byte(x as uint8)
        return
    }
    binary::big_endian.put_uint64(state.buf[1..], x)
    let bc = bits::leading_zeros64(x) >> 3
    state.buf[bc] = (bc - UINT64_SIZE) as uint8
    state.b.write(state.buf[bc..<UINT64_SIZE + 1])
}

// EncoderState.encode_int writes an encoded signed integer to state.w.
// The low bit of the encoding says whether to bit complement the (other bits of the)
// uint to recover the int.
function (mutable state: &EncoderState).encode_int(i: int64) {
    let mutable x: uint64 = 0
    if i < 0 {
        x = ((~i << 1) as uint64) | 1
    } else {
        x = (i << 1) as uint64
    }
    state.encode_uint(x)
}

// EncOp is the signature of an encoding operator for a given type.
type EncOp = (&EncInstr, &EncoderState, reflect::Value) -> unit

// The 'instructions' of the encoding machine
struct EncInstr {
    op: EncOp,
    field: integer,
    index: [integer],
    indir: integer,
}

// EncoderState.update emits a field number and updates the state to record its value for delta encoding.
// If the instruction pointer is nil, it does nothing
function (mutable state: &EncoderState).update(instr: &EncInstr) {
    if instr != nil {
        state.encode_uint((instr.field - state.fieldnum) as uint64)
        state.fieldnum = instr.field
    }
}

// enc_indirect dereferences pv indir times and returns the result.
function enc_indirect(mutable pv: reflect::Value, mutable indir: integer) -> reflect::Value {
    while indir > 0 {
        if pv.is_nil() {
            break
        }
        pv = pv.elem()
        indir -= 1
    }
    return pv
}

// enc_bool encodes the bool referenced by v as an unsigned 0 or 1.
function enc_bool(i: &EncInstr, mutable state: &EncoderState, v: reflect::Value) {
    let b = v.bool()
    if b or state.send_zero {
        state.update(i)
        if b {
            state.encode_uint(1)
        } else {
            state.encode_uint(0)
        }
    }
}

// enc_int encodes the signed integer (int int8 int16 int32 int64) referenced by v.
function enc_int(i: &EncInstr, mutable state: &EncoderState, v: reflect::Value) {
    let value = v.int()
    if value != 0 or state.send_zero {
        state.update(i)
        state.encode_int(value)
    }
}

// enc_uint encodes the unsigned integer (uint uint8 uint16 uint32 uint64 uintptr) referenced by v.
function enc_uint(i: &EncInstr, mutable state: &EncoderState, v: reflect::Value) {
    let value = v.uint()
    if value != 0 or state.send_zero {
        state.update(i)
        state.encode_uint(value)
    }
}

// float_bits returns a uint64 holding the bits of a floating-point number.
// Floating-point numbers are transmitted as uint64s holding the bits
// of the underlying representation. They are sent byte-reversed, with
// the exponent end coming out first, so integer floating point numbers
// (for example) transmit more compactly. This routine does the
// swizzling.
function float_bits(f: float) -> uint64 {
    let u = math::float64bits(f)
    return bits::reverse_bytes64(u)
}

// enc_float encodes the floating point value (float32 float64) referenced by v.
function enc_float(i: &EncInstr, mutable state: &EncoderState, v: reflect::Value) {
    let f = v.float()
    if f != 0 or state.send_zero {
        let bits = float_bits(f)
        state.update(i)
        state.encode_uint(bits)
    }
}

// enc_complex encodes the complex value (complex64 complex128) referenced by v.
// Complex numbers are just a pair of floating-point numbers, real part first.
function enc_complex(i: &EncInstr, mutable state: &EncoderState, v: reflect::Value) {
    let c = v.complex()
    if c != 0 + 0i or state.send_zero {
        let rpart = float_bits(c.real())
        let ipart = float_bits(c.imag())
        state.update(i)
        state.encode_uint(rpart)
        state.encode_uint(ipart)
    }
}

// enc_uint8_array encodes the byte array referenced by v.
// Byte arrays are encoded as an unsigned count followed by the raw bytes.
function enc_uint8_array(i: &EncInstr, mutable state: &EncoderState, v: reflect::Value) {
    let b = v.bytes()
    if b.length() > 0 or state.send_zero {
        state.update(i)
        state.encode_uint(b.length() as uint64)
        state.b.write(b)
    }
}

// enc_string encodes the string referenced by v.
// Strings are encoded as an unsigned count followed by the raw bytes.
function enc_string(i: &EncInstr, mutable state: &EncoderState, v: reflect::Value) {
    let s = v.string()
    if s.length() > 0 or state.send_zero {
        state.update(i)
        state.encode_uint(s.length() as uint64)
        state.b.write_string(s)
    }
}

// enc_struct_terminator encodes the end of an encoded struct
// as delta field number of 0.
function enc_struct_terminator(i: &EncInstr, mutable state: &EncoderState, v: reflect::Value) {
    state.encode_uint(0)
}

// EncEngine an array of instructions indexed by field number of the encoding
// data, typically a struct. It is executed top to bottom, walking the struct.
struct EncEngine {
    instr: [EncInstr],
}

const SINGLETON_FIELD = 0

// valid reports whether the value is valid and a non-nil pointer.
// (Slices, maps, and chans take care of themselves.)
function valid(v: reflect::Value) -> boolean {
    when v.kind() is {
        reflect::INVALID => {
            return false
        }
        reflect::POINTER => {
            return not v.is_nil()
        }
    }
    return true
}

// Encoder.encode_single encodes a single top-level non-struct value.
function (mutable enc: &Encoder).encode_single(b: &EncBuffer, mutable engine: &EncEngine, mutable value: reflect::Value) {
    let mutable state = enc.new_encoder_state(b)
    defer enc.free_encoder_state(state)
    state.fieldnum = SINGLETON_FIELD
    state.send_zero = true
    let instr = &engine.instr[SINGLETON_FIELD]
    if instr.indir > 0 {
        value = enc_indirect(value, instr.indir)
    }
    if valid(value) {
        instr.op(instr, state, value)
    }
}

// Encoder.encode_struct encodes a single struct value.
function (mutable enc: &Encoder).encode_struct(b: &EncBuffer, mutable engine: &EncEngine, value: reflect::Value) {
    if not valid(value) {
        return
    }
    let mutable state = enc.new_encoder_state(b)
    defer enc.free_encoder_state(state)
    state.fieldnum = -1
    {
        let mutable i = 0
        while i < engine.instr.length() {
            let instr = &engine.instr[i]
            if i >= value.num_field() {
                instr.op(instr, state, reflect::Value {})
                break
            }
            let mutable field = value.field_by_index(instr.index)
            if instr.indir > 0 {
                field = enc_indirect(field, instr.indir)
                if not valid(field) {
                    i += 1
                    continue
                }
            }
            instr.op(instr, state, field)
            i += 1
        }
    }
}

// Encoder.encode_array encodes an array.
function (mutable enc: &Encoder).encode_array(b: &EncBuffer, value: reflect::Value, op: EncOp, elem_indir: integer, length: integer, helper: EncHelper) {
    let mutable state = enc.new_encoder_state(b)
    defer enc.free_encoder_state(state)
    state.fieldnum = -1
    state.send_zero = true
    state.encode_uint(length as uint64)
    if helper != nil and helper(state, value) {
        return
    }
    {
        let mutable i = 0
        while i < length {
            let mutable elem = value.index(i)
            if elem_indir > 0 {
                elem = enc_indirect(elem, elem_indir)
                if not valid(elem) {
                    errorf("encodeArray: nil element")
                }
            }
            op(nil, state, elem)
            i += 1
        }
    }
}

// encode_reflect_value is a helper for maps. It encodes the value v.
function encode_reflect_value(state: &EncoderState, mutable v: reflect::Value, op: EncOp, indir: integer) {
    {
        let mutable i = 0
        while i < indir and v.is_valid() {
            v = reflect::indirect(v)
            i += 1
        }
    }
    if not v.is_valid() {
        errorf("encodeReflectValue: nil element")
    }
    op(nil, state, v)
}

// Encoder.encode_map encodes a map as unsigned count followed by key:value pairs.
function (mutable enc: &Encoder).encode_map(b: &EncBuffer, mv: reflect::Value, key_op: EncOp, elem_op: EncOp, key_indir: integer, elem_indir: integer) {
    let mutable state = enc.new_encoder_state(b)
    state.fieldnum = -1
    state.send_zero = true
    state.encode_uint(mv.len() as uint64)
    let mutable mi = mv.map_range()
    while mi.next() {
        encode_reflect_value(state, mi.key(), key_op, key_indir)
        encode_reflect_value(state, mi.value(), elem_op, elem_indir)
    }
    enc.free_encoder_state(state)
}

// Encoder.encode_interface encodes the interface value iv.
// To send an interface, we send a string identifying the concrete type, followed
// by the type identifier (which might require defining that type right now), followed
// by the concrete value. A nil value gets sent as the empty string for the name,
// followed by no value.
function (mutable enc: &Encoder).encode_interface(b: &EncBuffer, iv: reflect::Value) {
    let elem = iv.elem()
    if elem.kind() == reflect::POINTER and elem.is_nil() {
        errorf("gob: cannot encode nil pointer of type %s inside interface", iv.elem().type())
    }
    let mutable state = enc.new_encoder_state(b)
    state.fieldnum = -1
    state.send_zero = true
    if iv.is_nil() {
        state.encode_uint(0)
        return
    }
    let ut = user_type(iv.elem().type())
    let (namei, ok) = concrete_type_to_name.load(ut.base)
    if not ok {
        errorf("type not registered for interface: %s", ut.base)
    }
    let name = assert_as<string>(namei)
    state.encode_uint(name.length() as uint64)
    state.b.write_string(name)
    enc.send_type_descriptor(enc.writer(), state, ut)
    enc.send_type_id(state, ut)
    enc.push_writer(b)
    let mutable data = assert_as<&EncBuffer>(enc_buffer_pool.get())
    data.write(space_for_length)
    enc.encode_inner(data, elem, ut)
    if enc.err != nil {
        error_(enc.err)
    }
    enc.pop_writer()
    enc.write_message(b, data)
    data.reset()
    enc_buffer_pool.put(data)
    if enc.err != nil {
        error_(enc.err)
    }
    enc.free_encoder_state(state)
}

// Encoder.encode_gob_encoder encodes a value that implements the GobEncoder interface.
// The data is sent as a byte array.
function (mutable enc: &Encoder).encode_gob_encoder(b: &EncBuffer, ut: &UserTypeInfo, v: reflect::Value) {
    let mutable data: [byte] = nil
    let mutable err: Error = nil
    when ut.external_enc is {
        X_GOB => {
            let (gob_encoder, _) = reflect::type_assert<GobEncoder>(v)
            (data, err) = gob_encoder.gob_encode()
        }
        X_BINARY => {
            let (binary_marshaler, _) = reflect::type_assert<encoding::BinaryMarshaler>(v)
            (data, err) = binary_marshaler.marshal_binary()
        }
        X_TEXT => {
            let (text_marshaler, _) = reflect::type_assert<encoding::TextMarshaler>(v)
            (data, err) = text_marshaler.marshal_text()
        }
    }
    if err != nil {
        error_(err)
    }
    let mutable state = enc.new_encoder_state(b)
    state.fieldnum = -1
    state.encode_uint(data.length() as uint64)
    state.b.write(data)
    enc.free_encoder_state(state)
}

let enc_op_table = ([EncOp; 25]) { nil, enc_bool, enc_int, enc_int, enc_int, enc_int, enc_int, enc_uint, enc_uint, enc_uint, enc_uint, enc_uint, enc_uint, enc_float, enc_float, enc_complex, enc_complex, nil, nil, nil, nil, nil, nil, nil, enc_string }

// enc_op_for returns (a pointer to) the encoding op for the base type under rt and
// the indirection count to reach it.
function enc_op_for(rt: reflect::Type, mutable in_progress: {reflect::Type: &EncOp}, building: {&TypeInfo: boolean}) -> (&EncOp, integer) {
    let ut = user_type(rt)
    if ut.external_enc != 0 {
        return gob_encode_op_for(ut)
    }
    {
        let op_ptr = in_progress[rt]
        if op_ptr != nil {
            return (op_ptr, ut.indir)
        }
    }
    let typ = ut.base
    let indir = ut.indir
    let k = typ.kind()
    let mutable op: EncOp = nil
    if k as integer < enc_op_table.length() {
        op = enc_op_table[k]
    }
    if op == nil {
        in_progress[rt] = &op
        {
            let t = typ
            when t.kind() is {
                reflect::SLICE => {
                    if t.elem().kind() == reflect::UINT8 {
                        op = enc_uint8_array
                        break
                    }
                    let (elem_op, elem_indir) = enc_op_for(t.elem(), in_progress, building)
                    let helper = enc_slice_helper[t.elem().kind()]
                    op = function(i: &EncInstr, mutable state: &EncoderState, slice: reflect::Value) {
                        if not state.send_zero and slice.len() == 0 {
                            return
                        }
                        state.update(i)
                        state.enc.encode_array(state.b, slice, *elem_op, elem_indir, slice.len(), helper)
                    }
                }
                reflect::ARRAY => {
                    let (elem_op, elem_indir) = enc_op_for(t.elem(), in_progress, building)
                    let helper = enc_array_helper[t.elem().kind()]
                    op = function(i: &EncInstr, mutable state: &EncoderState, array: reflect::Value) {
                        state.update(i)
                        state.enc.encode_array(state.b, array, *elem_op, elem_indir, array.len(), helper)
                    }
                }
                reflect::MAP => {
                    let (key_op, key_indir) = enc_op_for(t.key(), in_progress, building)
                    let (elem_op, elem_indir) = enc_op_for(t.elem(), in_progress, building)
                    op = function(i: &EncInstr, mutable state: &EncoderState, mv: reflect::Value) {
                        if not state.send_zero and mv.is_nil() {
                            return
                        }
                        state.update(i)
                        state.enc.encode_map(state.b, mv, *key_op, *elem_op, key_indir, elem_indir)
                    }
                }
                reflect::STRUCT => {
                    get_enc_engine(user_type(typ), building)
                    let mutable info = must_get_type_info(typ)
                    op = function(i: &EncInstr, mutable state: &EncoderState, sv: reflect::Value) {
                        state.update(i)
                        let enc = info.encoder.load()
                        state.enc.encode_struct(state.b, enc, sv)
                    }
                }
                reflect::INTERFACE => {
                    op = function(i: &EncInstr, mutable state: &EncoderState, iv: reflect::Value) {
                        if not state.send_zero and (not iv.is_valid() or iv.is_nil()) {
                            return
                        }
                        state.update(i)
                        state.enc.encode_interface(state.b, iv)
                    }
                }
            }
        }
    }
    if op == nil {
        errorf("can't happen: encode type %s", rt)
    }
    return (&op, indir)
}

// gob_encode_op_for returns the op for a type that is known to implement GobEncoder.
function gob_encode_op_for(ut: &UserTypeInfo) -> (&EncOp, integer) {
    let mutable rt = ut.user
    if ut.enc_indir == -1 {
        rt = reflect::pointer_to(rt)
    } else if ut.enc_indir > 0 {
        {
            let mutable i = 0 as int8
            while i < ut.enc_indir {
                rt = rt.elem()
                i += 1
            }
        }
    }
    let mutable op: EncOp = nil
    op = function(i: &EncInstr, mutable state: &EncoderState, mutable v: reflect::Value) {
        if ut.enc_indir == -1 {
            if not v.can_addr() {
                errorf("unaddressable value of type %s", rt)
            }
            v = v.addr()
        }
        if not state.send_zero and v.is_zero() {
            return
        }
        state.update(i)
        state.enc.encode_gob_encoder(state.b, ut, v)
    }
    return (&op, ut.enc_indir as integer)
}

// compile_enc returns the engine to compile the type.
function compile_enc(ut: &UserTypeInfo, building: {&TypeInfo: boolean}) -> &EncEngine {
    let srt = ut.base
    let mutable engine = &EncEngine {}
    let seen = ({reflect::Type: &EncOp})::new()
    let mutable rt = ut.base
    if ut.external_enc != 0 {
        rt = ut.user
    }
    if ut.external_enc == 0 and srt.kind() == reflect::STRUCT {
        {
            let mutable field_num = 0
            let mutable wire_field_num = 0
            while field_num < srt.num_field() {
                let mutable f = srt.field(field_num)
                if not is_sent(&f) {
                    field_num += 1
                    continue
                }
                let (op, indir) = enc_op_for(f.type, seen, building)
                engine.instr = engine.instr.appending(EncInstr { op: *op, field: wire_field_num, index: f.index, indir: indir })
                wire_field_num += 1
                field_num += 1
            }
        }
        if srt.num_field() > 0 and engine.instr.length() == 0 {
            errorf("type %s has no exported fields", rt)
        }
        engine.instr = engine.instr.appending(EncInstr { op: enc_struct_terminator, field: 0, index: nil, indir: 0 })
    } else {
        engine.instr = ([EncInstr])::with_length(1)
        let (op, indir) = enc_op_for(rt, seen, building)
        engine.instr[0] = EncInstr { op: *op, field: SINGLETON_FIELD, index: nil, indir: indir }
    }
    return engine
}

// get_enc_engine returns the engine to compile the type.
function get_enc_engine(ut: &UserTypeInfo, building: {&TypeInfo: boolean}) -> &EncEngine {
    let (mutable info, err) = get_type_info(ut)
    if err != nil {
        error_(err)
    }
    let mutable enc = info.encoder.load()
    if enc == nil {
        enc = build_enc_engine(info, ut, building)
    }
    return enc
}

function build_enc_engine(mutable info: &TypeInfo, ut: &UserTypeInfo, mutable building: {&TypeInfo: boolean}) -> &EncEngine {
    if building != nil and building[info] {
        return nil
    }
    info.enc_init.lock()
    defer info.enc_init.unlock()
    let mutable enc = info.encoder.load()
    if enc == nil {
        if building == nil {
            building = ({&TypeInfo: boolean})::new()
        }
        building[info] = true
        enc = compile_enc(ut, building)
        info.encoder.store(enc)
    }
    return enc
}

function (mutable enc: &Encoder).encode_inner(b: &EncBuffer, mutable value: reflect::Value, ut: &UserTypeInfo) {
    defer catch_error(&enc.err)
    let engine = get_enc_engine(ut, nil)
    let mutable indir = ut.indir
    if ut.external_enc != 0 {
        indir = ut.enc_indir as integer
    }
    {
        let mutable i = 0
        while i < indir {
            value = reflect::indirect(value)
            i += 1
        }
    }
    if ut.external_enc == 0 and value.kind() == reflect::STRUCT {
        enc.encode_struct(b, engine, value)
    } else {
        enc.encode_single(b, engine, value)
    }
}
