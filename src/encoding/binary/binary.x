// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package binary implements simple translation between numbers and byte
// sequences and encoding and decoding of varints.
//
// Numbers are translated by reading and writing fixed-size values.
// A fixed-size value is either a fixed-size arithmetic
// type (bool, int8, uint8, int16, float32, complex64, ...)
// or an array or struct containing only fixed-size values.
//
// The varint functions encode and decode single integer values using
// a variable-length encoding; smaller values require fewer bytes.
// For a specification, see
// https://developers.google.com/protocol-buffers/docs/encoding.
//
// This package favors simplicity over efficiency. Clients that require
// high-performance serialization, especially for large data structures,
// should look at more advanced solutions such as the [encoding/gob]
// package or [google.golang.org/protobuf] for protocol buffers.

// Translated from go1.27.5 src/encoding/binary/binary.go
module binary

import errors
import io
import math
import reflect
import slices
import sync

let err_buffer_too_small = errors::new("buffer too small")

// A ByteOrder specifies how to convert byte slices into
// 16-, 32-, or 64-bit unsigned integers.
// It is implemented by `little_endian`, `big_endian`, and `native_endian`.
export interface ByteOrder {
    function uint16(_: [byte]) -> uint16
    function uint32(_: [byte]) -> uint32
    function uint64(_: [byte]) -> uint64
    function put_uint16(_: [byte], _: uint16)
    function put_uint32(_: [byte], _: uint32)
    function put_uint64(_: [byte], _: uint64)
    function string() -> string
}

// AppendByteOrder specifies how to append 16-, 32-, or 64-bit unsigned integers
// into a byte slice.
// It is implemented by `little_endian`, `big_endian`, and `native_endian`.
export interface AppendByteOrder {
    function append_uint16(_: [byte], _: uint16) -> [byte]
    function append_uint32(_: [byte], _: uint32) -> [byte]
    function append_uint64(_: [byte], _: uint64) -> [byte]
    function string() -> string
}

// little_endian is the little-endian implementation of `ByteOrder` and `AppendByteOrder`.
export let mutable little_endian = LittleEndian {}

// big_endian is the big-endian implementation of `ByteOrder` and `AppendByteOrder`.
export let mutable big_endian = BigEndian {}

struct LittleEndian {}

// LittleEndian.uint16 returns the uint16 representation of b[0:2].
export function (LittleEndian).uint16(b: [byte]) -> uint16 {
    _ = b[1]
    return (b[0] as uint16) | ((b[1] as uint16) << 8)
}

// LittleEndian.put_uint16 stores v into b[0:2].
export function (LittleEndian).put_uint16(mutable b: [byte], v: uint16) {
    _ = b[1]
    b[0] = v as byte
    b[1] = (v >> 8) as byte
}

// LittleEndian.append_uint16 appends the bytes of v to b and returns the appended slice.
export function (LittleEndian).append_uint16(b: [byte], v: uint16) -> [byte] {
    return b.appending_all([v as byte, (v >> 8) as byte])
}

// LittleEndian.uint32 returns the uint32 representation of b[0:4].
export function (LittleEndian).uint32(b: [byte]) -> uint32 {
    _ = b[3]
    return (b[0] as uint32) | ((b[1] as uint32) << 8) | ((b[2] as uint32) << 16) | ((b[3] as uint32) << 24)
}

// LittleEndian.put_uint32 stores v into b[0:4].
export function (LittleEndian).put_uint32(mutable b: [byte], v: uint32) {
    _ = b[3]
    b[0] = v as byte
    b[1] = (v >> 8) as byte
    b[2] = (v >> 16) as byte
    b[3] = (v >> 24) as byte
}

// LittleEndian.append_uint32 appends the bytes of v to b and returns the appended slice.
export function (LittleEndian).append_uint32(b: [byte], v: uint32) -> [byte] {
    return b.appending_all([v as byte, (v >> 8) as byte, (v >> 16) as byte, (v >> 24) as byte])
}

// LittleEndian.uint64 returns the uint64 representation of b[0:8].
export function (LittleEndian).uint64(b: [byte]) -> uint64 {
    _ = b[7]
    return (b[0] as uint64) | ((b[1] as uint64) << 8) | ((b[2] as uint64) << 16) | ((b[3] as uint64) << 24) | ((b[4] as uint64) << 32) | ((b[5] as uint64) << 40) | ((b[6] as uint64) << 48) | ((b[7] as uint64) << 56)
}

// LittleEndian.put_uint64 stores v into b[0:8].
export function (LittleEndian).put_uint64(mutable b: [byte], v: uint64) {
    _ = b[7]
    b[0] = v as byte
    b[1] = (v >> 8) as byte
    b[2] = (v >> 16) as byte
    b[3] = (v >> 24) as byte
    b[4] = (v >> 32) as byte
    b[5] = (v >> 40) as byte
    b[6] = (v >> 48) as byte
    b[7] = (v >> 56) as byte
}

// LittleEndian.append_uint64 appends the bytes of v to b and returns the appended slice.
export function (LittleEndian).append_uint64(b: [byte], v: uint64) -> [byte] {
    return b.appending_all([
        v as byte, (v >> 8) as byte, (v >> 16) as byte, (v >> 24) as byte, (v >> 32) as byte,
        (v >> 40) as byte, (v >> 48) as byte, (v >> 56) as byte
    ])
}

export function (LittleEndian).string() -> string {
    return "LittleEndian"
}

export function (LittleEndian).go_string() -> string {
    return "binary.LittleEndian"
}

struct BigEndian {}

// BigEndian.uint16 returns the uint16 representation of b[0:2].
export function (BigEndian).uint16(b: [byte]) -> uint16 {
    _ = b[1]
    return (b[1] as uint16) | ((b[0] as uint16) << 8)
}

// BigEndian.put_uint16 stores v into b[0:2].
export function (BigEndian).put_uint16(mutable b: [byte], v: uint16) {
    _ = b[1]
    b[0] = (v >> 8) as byte
    b[1] = v as byte
}

// BigEndian.append_uint16 appends the bytes of v to b and returns the appended slice.
export function (BigEndian).append_uint16(b: [byte], v: uint16) -> [byte] {
    return b.appending_all([(v >> 8) as byte, v as byte])
}

// BigEndian.uint32 returns the uint32 representation of b[0:4].
export function (BigEndian).uint32(b: [byte]) -> uint32 {
    _ = b[3]
    return (b[3] as uint32) | ((b[2] as uint32) << 8) | ((b[1] as uint32) << 16) | ((b[0] as uint32) << 24)
}

// BigEndian.put_uint32 stores v into b[0:4].
export function (BigEndian).put_uint32(mutable b: [byte], v: uint32) {
    _ = b[3]
    b[0] = (v >> 24) as byte
    b[1] = (v >> 16) as byte
    b[2] = (v >> 8) as byte
    b[3] = v as byte
}

// BigEndian.append_uint32 appends the bytes of v to b and returns the appended slice.
export function (BigEndian).append_uint32(b: [byte], v: uint32) -> [byte] {
    return b.appending_all([(v >> 24) as byte, (v >> 16) as byte, (v >> 8) as byte, v as byte])
}

// BigEndian.uint64 returns the uint64 representation of b[0:8].
export function (BigEndian).uint64(b: [byte]) -> uint64 {
    _ = b[7]
    return (b[7] as uint64) | ((b[6] as uint64) << 8) | ((b[5] as uint64) << 16) | ((b[4] as uint64) << 24) | ((b[3] as uint64) << 32) | ((b[2] as uint64) << 40) | ((b[1] as uint64) << 48) | ((b[0] as uint64) << 56)
}

// BigEndian.put_uint64 stores v into b[0:8].
export function (BigEndian).put_uint64(mutable b: [byte], v: uint64) {
    _ = b[7]
    b[0] = (v >> 56) as byte
    b[1] = (v >> 48) as byte
    b[2] = (v >> 40) as byte
    b[3] = (v >> 32) as byte
    b[4] = (v >> 24) as byte
    b[5] = (v >> 16) as byte
    b[6] = (v >> 8) as byte
    b[7] = v as byte
}

// BigEndian.append_uint64 appends the bytes of v to b and returns the appended slice.
export function (BigEndian).append_uint64(b: [byte], v: uint64) -> [byte] {
    return b.appending_all([
        (v >> 56) as byte, (v >> 48) as byte, (v >> 40) as byte, (v >> 32) as byte,
        (v >> 24) as byte, (v >> 16) as byte, (v >> 8) as byte, v as byte
    ])
}

export function (BigEndian).string() -> string {
    return "BigEndian"
}

export function (BigEndian).go_string() -> string {
    return "binary.BigEndian"
}

export function (NativeEndian).string() -> string {
    return "NativeEndian"
}

export function (NativeEndian).go_string() -> string {
    return "binary.NativeEndian"
}

// read reads structured binary data from r into data.
// Data must be a pointer to a fixed-size value or a slice
// of fixed-size values.
// Bytes read from r are decoded using the specified byte order
// and written to successive fields of the data.
// When decoding boolean values, a zero byte is decoded as false, and
// any other non-zero byte is decoded as true.
// When reading into structs, the field data for fields with
// blank (_) field names is skipped; i.e., blank field names
// may be used for padding.
// When reading into a struct, all non-blank fields must be exported
// or Read may panic.
// The error is `io::eof` only if no bytes were read.
// If an `io::eof` happens after reading some but not all the bytes,
// Read returns `io::err_unexpected_eof`.
export function read(r: io::Reader, order: ByteOrder, data: any) -> Error {
    {
        let (n, _) = int_data_size(data)
        if n != 0 {
            let bs = ([byte])::with_length(n)
            {
                let (_, err) = io::read_full(r, bs)
                if err != nil {
                    return err
                }
            }
            if decode_fast(bs, order, data) {
                return nil
            }
        }
    }
    let mutable v = reflect::value_of(data)
    let mutable size = -1
    when v.kind() is {
        reflect::POINTER => {
            v = v.elem()
            size = data_size(v)
        }
        reflect::SLICE => {
            size = data_size(v)
        }
    }
    if size < 0 {
        return errors::new("binary.Read: invalid type " + reflect::type_of(data).string())
    }
    let mutable d = &Decoder { order: order, buf: ([byte])::with_length(size) }
    {
        let (_, err) = io::read_full(r, d.buf)
        if err != nil {
            return err
        }
    }
    d.value(v)
    return nil
}

// decode decodes binary data from buf into data according to
// the given byte order.
// It returns an error if buf is too small, otherwise the number of
// bytes consumed from buf.
export function decode(buf: [byte], order: ByteOrder, data: any) -> (integer, Error) {
    {
        let (n, _) = int_data_size(data)
        if n != 0 {
            if buf.length() < n {
                return (0, err_buffer_too_small)
            }
            if decode_fast(buf, order, data) {
                return (n, nil)
            }
        }
    }
    let mutable v = reflect::value_of(data)
    let mutable size = -1
    when v.kind() is {
        reflect::POINTER => {
            v = v.elem()
            size = data_size(v)
        }
        reflect::SLICE => {
            size = data_size(v)
        }
    }
    if size < 0 {
        return (0, errors::new("binary.Decode: invalid type " + reflect::type_of(data).string()))
    }
    if buf.length() < size {
        return (0, err_buffer_too_small)
    }
    let mutable d = &Decoder { order: order, buf: buf[..<size] }
    d.value(v)
    return (size, nil)
}

function decode_fast(bs: [byte], order: ByteOrder, data: any) -> boolean {
    when data is {
        &boolean as data => {
            *data = bs[0] != 0
        }
        &int8 as data => {
            *data = bs[0] as int8
        }
        &uint8 as data => {
            *data = bs[0]
        }
        &int16 as data => {
            *data = order.uint16(bs) as int16
        }
        &uint16 as data => {
            *data = order.uint16(bs)
        }
        &int32 as data => {
            *data = order.uint32(bs) as int32
        }
        &uint32 as data => {
            *data = order.uint32(bs)
        }
        &int64 as data => {
            *data = order.uint64(bs) as int64
        }
        &uint64 as data => {
            *data = order.uint64(bs)
        }
        &float32 as data => {
            *data = math::float32frombits(order.uint32(bs))
        }
        &float as data => {
            *data = math::float64frombits(order.uint64(bs))
        }
        [boolean] as data => {
            for (i, x) in bs {
                data[i] = x != 0
            }
        }
        [int8] as data => {
            for (i, x) in bs {
                data[i] = x as int8
            }
        }
        [uint8] as data => {
            data.copy_from(bs)
        }
        [int16] as data => {
            for i in 0..<data.length() {
                data[i] = order.uint16(bs[2 * i..]) as int16
            }
        }
        [uint16] as data => {
            for i in 0..<data.length() {
                data[i] = order.uint16(bs[2 * i..])
            }
        }
        [int32] as data => {
            for i in 0..<data.length() {
                data[i] = order.uint32(bs[4 * i..]) as int32
            }
        }
        [uint32] as data => {
            for i in 0..<data.length() {
                data[i] = order.uint32(bs[4 * i..])
            }
        }
        [int64] as data => {
            for i in 0..<data.length() {
                data[i] = order.uint64(bs[8 * i..]) as int64
            }
        }
        [uint64] as data => {
            for i in 0..<data.length() {
                data[i] = order.uint64(bs[8 * i..])
            }
        }
        [float32] as data => {
            for i in 0..<data.length() {
                data[i] = math::float32frombits(order.uint32(bs[4 * i..]))
            }
        }
        [float] as data => {
            for i in 0..<data.length() {
                data[i] = math::float64frombits(order.uint64(bs[8 * i..]))
            }
        }
        _ => {
            return false
        }
    }
    return true
}

// write writes the binary representation of data into w.
// Data must be a fixed-size value or a slice of fixed-size
// values, or a pointer to such data.
// Boolean values encode as one byte: 1 for true, and 0 for false.
// Bytes written to w are encoded using the specified byte order
// and read from successive fields of the data.
// When writing structs, zero values are written for fields
// with blank (_) field names.
export function write(w: io::Writer, order: ByteOrder, data: any) -> Error {
    {
        let (n, mutable bs) = int_data_size(data)
        if n != 0 {
            if bs == nil {
                bs = ([byte])::with_length(n)
                encode_fast(bs, order, data)
            }
            let (_, err) = w.write(bs)
            return err
        }
    }
    let v = reflect::indirect(reflect::value_of(data))
    let size = data_size(v)
    if size < 0 {
        return errors::new("binary.Write: some values are not fixed-sized in type " + reflect::type_of(data).string())
    }
    let buf = ([byte])::with_length(size)
    let mutable e = &Encoder { order: order, buf: buf }
    e.value(v)
    let (_, err) = w.write(buf)
    return err
}

// encode encodes the binary representation of data into buf according to
// the given byte order.
// It returns an error if buf is too small, otherwise the number of
// bytes written into buf.
export function encode(buf: [byte], order: ByteOrder, data: any) -> (integer, Error) {
    {
        let (n, _) = int_data_size(data)
        if n != 0 {
            if buf.length() < n {
                return (0, err_buffer_too_small)
            }
            encode_fast(buf, order, data)
            return (n, nil)
        }
    }
    let v = reflect::indirect(reflect::value_of(data))
    let size = data_size(v)
    if size < 0 {
        return (0, errors::new("binary.Encode: some values are not fixed-sized in type " + reflect::type_of(data).string()))
    }
    if buf.length() < size {
        return (0, err_buffer_too_small)
    }
    let mutable e = &Encoder { order: order, buf: buf }
    e.value(v)
    return (size, nil)
}

// append appends the binary representation of data to buf.
// buf may be nil, in which case a new buffer will be allocated.
// See `write` on which data are acceptable.
// It returns the (possibly extended) buffer containing data or an error.
export function append(mutable buf: [byte], order: ByteOrder, data: any) -> ([byte], Error) {
    {
        let (n, _) = int_data_size(data)
        if n != 0 {
            let (buf, pos) = ensure(buf, n)
            encode_fast(pos, order, data)
            return (buf, nil)
        }
    }
    let v = reflect::indirect(reflect::value_of(data))
    let size = data_size(v)
    if size < 0 {
        return (nil, errors::new("binary.Append: some values are not fixed-sized in type " + reflect::type_of(data).string()))
    }
    let mutable pos: [byte] = nil
    (buf, pos) = ensure(buf, size)
    let mutable e = &Encoder { order: order, buf: pos }
    e.value(v)
    return (buf, nil)
}

function encode_fast(mutable bs: [byte], order: ByteOrder, data: any) {
    when data is {
        &boolean as v => {
            if *v {
                bs[0] = 1
            } else {
                bs[0] = 0
            }
        }
        boolean as v => {
            if v {
                bs[0] = 1
            } else {
                bs[0] = 0
            }
        }
        [boolean] as v => {
            for (i, x) in v {
                if x {
                    bs[i] = 1
                } else {
                    bs[i] = 0
                }
            }
        }
        &int8 as v => {
            bs[0] = (*v) as byte
        }
        int8 as v => {
            bs[0] = v as byte
        }
        [int8] as v => {
            for (i, x) in v {
                bs[i] = x as byte
            }
        }
        &uint8 as v => {
            bs[0] = *v
        }
        uint8 as v => {
            bs[0] = v
        }
        [uint8] as v => {
            bs.copy_from(v)
        }
        &int16 as v => {
            order.put_uint16(bs, (*v) as uint16)
        }
        int16 as v => {
            order.put_uint16(bs, v as uint16)
        }
        [int16] as v => {
            for (i, x) in v {
                order.put_uint16(bs[2 * i..], x as uint16)
            }
        }
        &uint16 as v => {
            order.put_uint16(bs, *v)
        }
        uint16 as v => {
            order.put_uint16(bs, v)
        }
        [uint16] as v => {
            for (i, x) in v {
                order.put_uint16(bs[2 * i..], x)
            }
        }
        &int32 as v => {
            order.put_uint32(bs, (*v) as uint32)
        }
        int32 as v => {
            order.put_uint32(bs, v as uint32)
        }
        [int32] as v => {
            for (i, x) in v {
                order.put_uint32(bs[4 * i..], x as uint32)
            }
        }
        &uint32 as v => {
            order.put_uint32(bs, *v)
        }
        uint32 as v => {
            order.put_uint32(bs, v)
        }
        [uint32] as v => {
            for (i, x) in v {
                order.put_uint32(bs[4 * i..], x)
            }
        }
        &int64 as v => {
            order.put_uint64(bs, (*v) as uint64)
        }
        int64 as v => {
            order.put_uint64(bs, v as uint64)
        }
        [int64] as v => {
            for (i, x) in v {
                order.put_uint64(bs[8 * i..], x as uint64)
            }
        }
        &uint64 as v => {
            order.put_uint64(bs, *v)
        }
        uint64 as v => {
            order.put_uint64(bs, v)
        }
        [uint64] as v => {
            for (i, x) in v {
                order.put_uint64(bs[8 * i..], x)
            }
        }
        &float32 as v => {
            order.put_uint32(bs, math::float32bits(*v))
        }
        float32 as v => {
            order.put_uint32(bs, math::float32bits(v))
        }
        [float32] as v => {
            for (i, x) in v {
                order.put_uint32(bs[4 * i..], math::float32bits(x))
            }
        }
        &float as v => {
            order.put_uint64(bs, math::float64bits(*v))
        }
        float as v => {
            order.put_uint64(bs, math::float64bits(v))
        }
        [float] as v => {
            for (i, x) in v {
                order.put_uint64(bs[8 * i..], math::float64bits(x))
            }
        }
    }
}

// size returns how many bytes `write` would generate to encode the value v, which
// must be a fixed-size value or a slice of fixed-size values, or a pointer to such data.
// If v is neither of these, Size returns -1.
export function size(v: any) -> integer {
    when v is {
        boolean | int8 | uint8 => {
            return 1
        }
        &boolean as data => {
            if data == nil {
                return -1
            }
            return 1
        }
        &int8 as data => {
            if data == nil {
                return -1
            }
            return 1
        }
        &uint8 as data => {
            if data == nil {
                return -1
            }
            return 1
        }
        [boolean] as data => {
            return data.length()
        }
        [int8] as data => {
            return data.length()
        }
        [uint8] as data => {
            return data.length()
        }
        int16 | uint16 => {
            return 2
        }
        &int16 as data => {
            if data == nil {
                return -1
            }
            return 2
        }
        &uint16 as data => {
            if data == nil {
                return -1
            }
            return 2
        }
        [int16] as data => {
            return 2 * data.length()
        }
        [uint16] as data => {
            return 2 * data.length()
        }
        int32 | uint32 => {
            return 4
        }
        &int32 as data => {
            if data == nil {
                return -1
            }
            return 4
        }
        &uint32 as data => {
            if data == nil {
                return -1
            }
            return 4
        }
        [int32] as data => {
            return 4 * data.length()
        }
        [uint32] as data => {
            return 4 * data.length()
        }
        int64 | uint64 => {
            return 8
        }
        &int64 as data => {
            if data == nil {
                return -1
            }
            return 8
        }
        &uint64 as data => {
            if data == nil {
                return -1
            }
            return 8
        }
        [int64] as data => {
            return 8 * data.length()
        }
        [uint64] as data => {
            return 8 * data.length()
        }
        float32 => {
            return 4
        }
        &float32 as data => {
            if data == nil {
                return -1
            }
            return 4
        }
        float => {
            return 8
        }
        &float as data => {
            if data == nil {
                return -1
            }
            return 8
        }
        [float32] as data => {
            return 4 * data.length()
        }
        [float] as data => {
            return 8 * data.length()
        }
    }
    return data_size(reflect::indirect(reflect::value_of(v)))
}

let mutable struct_size = sync::Map {}

// data_size returns the number of bytes the actual data represented by v occupies in memory.
// For compound structures, it sums the sizes of the elements. Thus, for instance, for a slice
// it returns the length of the slice times the element size and does not count the memory
// occupied by the header. If the type of v is not acceptable, dataSize returns -1.
function data_size(v: reflect::Value) -> integer {
    when v.kind() is {
        reflect::SLICE | reflect::ARRAY => {
            let t = v.type().elem()
            {
                let (size, ok) = struct_size.load(t)
                if ok {
                    return assert_as<integer>(size) * v.len()
                }
            }
            let size = sizeof(t)
            if size >= 0 {
                if t.kind() == reflect::STRUCT {
                    struct_size.store(t, size)
                }
                return size * v.len()
            }
        }
        reflect::STRUCT => {
            let t = v.type()
            {
                let (size, ok) = struct_size.load(t)
                if ok {
                    return assert_as<integer>(size)
                }
            }
            let size = sizeof(t)
            struct_size.store(t, size)
            return size
        }
        _ => {
            if v.is_valid() {
                return sizeof(v.type())
            }
        }
    }
    return -1
}

// sizeof returns the size >= 0 of variables for the given type or -1 if the type is not acceptable.
function sizeof(t: reflect::Type) -> integer {
    when t.kind() is {
        reflect::ARRAY => {
            {
                let s = sizeof(t.elem())
                if s >= 0 {
                    return s * t.len()
                }
            }
        }
        reflect::STRUCT => {
            let mutable sum = 0
            {
                let mutable i = 0
                let n = t.num_field()
                while i < n {
                    let s = sizeof(t.field(i).type)
                    if s < 0 {
                        return -1
                    }
                    sum += s
                    i += 1
                }
            }
            return sum
        }
        reflect::BOOL | reflect::UINT8 | reflect::UINT16 | reflect::UINT32 | reflect::UINT64 | reflect::INT8 | reflect::INT16 | reflect::INT32 | reflect::INT64 | reflect::FLOAT32 | reflect::FLOAT64 | reflect::COMPLEX64 | reflect::COMPLEX128 => {
            return t.size() as integer
        }
    }
    return -1
}

struct Coder {
    order: ByteOrder,
    buf: [byte],
    offset: integer,
}

type Decoder = Coder

type Encoder = Coder

function (mutable d: &Decoder).bool() -> boolean {
    let x = d.buf[d.offset]
    d.offset += 1
    return x != 0
}

function (mutable e: &Encoder).bool(x: boolean) {
    if x {
        e.buf[e.offset] = 1
    } else {
        e.buf[e.offset] = 0
    }
    e.offset += 1
}

function (mutable d: &Decoder).uint8() -> uint8 {
    let x = d.buf[d.offset]
    d.offset += 1
    return x
}

function (mutable e: &Encoder).uint8(x: uint8) {
    e.buf[e.offset] = x
    e.offset += 1
}

function (mutable d: &Decoder).uint16() -> uint16 {
    let x = d.order.uint16(d.buf[d.offset..<d.offset + 2])
    d.offset += 2
    return x
}

function (mutable e: &Encoder).uint16(x: uint16) {
    e.order.put_uint16(e.buf[e.offset..<e.offset + 2], x)
    e.offset += 2
}

function (mutable d: &Decoder).uint32() -> uint32 {
    let x = d.order.uint32(d.buf[d.offset..<d.offset + 4])
    d.offset += 4
    return x
}

function (mutable e: &Encoder).uint32(x: uint32) {
    e.order.put_uint32(e.buf[e.offset..<e.offset + 4], x)
    e.offset += 4
}

function (mutable d: &Decoder).uint64() -> uint64 {
    let x = d.order.uint64(d.buf[d.offset..<d.offset + 8])
    d.offset += 8
    return x
}

function (mutable e: &Encoder).uint64(x: uint64) {
    e.order.put_uint64(e.buf[e.offset..<e.offset + 8], x)
    e.offset += 8
}

function (mutable d: &Decoder).int8() -> int8 {
    return d.uint8() as int8
}

function (mutable e: &Encoder).int8(x: int8) {
    e.uint8(x as uint8)
}

function (mutable d: &Decoder).int16() -> int16 {
    return d.uint16() as int16
}

function (mutable e: &Encoder).int16(x: int16) {
    e.uint16(x as uint16)
}

function (mutable d: &Decoder).int32() -> int32 {
    return d.uint32() as int32
}

function (mutable e: &Encoder).int32(x: int32) {
    e.uint32(x as uint32)
}

function (mutable d: &Decoder).int64() -> int64 {
    return d.uint64() as int64
}

function (mutable e: &Encoder).int64(x: int64) {
    e.uint64(x as uint64)
}

function (mutable d: &Decoder).value(v: reflect::Value) {
    when v.kind() is {
        reflect::ARRAY => {
            let l = v.len()
            {
                let mutable i = 0
                while i < l {
                    d.value(v.index(i))
                    i += 1
                }
            }
        }
        reflect::STRUCT => {
            let t = v.type()
            let l = v.num_field()
            {
                let mutable i = 0
                while i < l {
                    {
                        let v = v.field(i)
                        if v.can_set() or t.field(i).name != "_" {
                            d.value(v)
                        } else {
                            d.skip(v)
                        }
                    }
                    i += 1
                }
            }
        }
        reflect::SLICE => {
            let l = v.len()
            {
                let mutable i = 0
                while i < l {
                    d.value(v.index(i))
                    i += 1
                }
            }
        }
        reflect::BOOL => {
            v.set_bool(d.bool())
        }
        reflect::INT8 => {
            v.set_int(d.int8() as int64)
        }
        reflect::INT16 => {
            v.set_int(d.int16() as int64)
        }
        reflect::INT32 => {
            v.set_int(d.int32() as int64)
        }
        reflect::INT64 => {
            v.set_int(d.int64())
        }
        reflect::UINT8 => {
            v.set_uint(d.uint8() as uint64)
        }
        reflect::UINT16 => {
            v.set_uint(d.uint16() as uint64)
        }
        reflect::UINT32 => {
            v.set_uint(d.uint32() as uint64)
        }
        reflect::UINT64 => {
            v.set_uint(d.uint64())
        }
        reflect::FLOAT32 => {
            v.set_float(math::float32frombits(d.uint32()) as float)
        }
        reflect::FLOAT64 => {
            v.set_float(math::float64frombits(d.uint64()))
        }
        reflect::COMPLEX64 => {
            v.set_complex(complex(math::float32frombits(d.uint32()) as float, math::float32frombits(d.uint32()) as float))
        }
        reflect::COMPLEX128 => {
            v.set_complex(complex(math::float64frombits(d.uint64()), math::float64frombits(d.uint64())))
        }
    }
}

function (mutable e: &Encoder).value(v: reflect::Value) {
    when v.kind() is {
        reflect::ARRAY => {
            let l = v.len()
            {
                let mutable i = 0
                while i < l {
                    e.value(v.index(i))
                    i += 1
                }
            }
        }
        reflect::STRUCT => {
            let t = v.type()
            let l = v.num_field()
            {
                let mutable i = 0
                while i < l {
                    {
                        let v = v.field(i)
                        if v.can_set() or t.field(i).name != "_" {
                            e.value(v)
                        } else {
                            e.skip(v)
                        }
                    }
                    i += 1
                }
            }
        }
        reflect::SLICE => {
            let l = v.len()
            {
                let mutable i = 0
                while i < l {
                    e.value(v.index(i))
                    i += 1
                }
            }
        }
        reflect::BOOL => {
            e.bool(v.bool())
        }
        reflect::INT8 => {
            e.int8(v.int() as int8)
        }
        reflect::INT16 => {
            e.int16(v.int() as int16)
        }
        reflect::INT32 => {
            e.int32(v.int() as int32)
        }
        reflect::INT64 => {
            e.int64(v.int())
        }
        reflect::UINT8 => {
            e.uint8(v.uint() as uint8)
        }
        reflect::UINT16 => {
            e.uint16(v.uint() as uint16)
        }
        reflect::UINT32 => {
            e.uint32(v.uint() as uint32)
        }
        reflect::UINT64 => {
            e.uint64(v.uint())
        }
        reflect::FLOAT32 => {
            e.uint32(math::float32bits(v.float() as float32))
        }
        reflect::FLOAT64 => {
            e.uint64(math::float64bits(v.float()))
        }
        reflect::COMPLEX64 => {
            let x = v.complex()
            e.uint32(math::float32bits(x.real() as float32))
            e.uint32(math::float32bits(x.imag() as float32))
        }
        reflect::COMPLEX128 => {
            let x = v.complex()
            e.uint64(math::float64bits(x.real()))
            e.uint64(math::float64bits(x.imag()))
        }
    }
}

function (mutable d: &Decoder).skip(v: reflect::Value) {
    d.offset += data_size(v)
}

function (mutable e: &Encoder).skip(v: reflect::Value) {
    let n = data_size(v)
    e.buf[e.offset..<e.offset + n].clear()
    e.offset += n
}

// int_data_size returns the size of the data required to represent the data when encoded,
// and optionally a byte slice containing the encoded data if no conversion is necessary.
// It returns zero, nil if the type cannot be implemented by the fast path in Read or Write.
function int_data_size(data: any) -> (integer, [byte]) {
    when data is {
        boolean | int8 | uint8 | &boolean | &int8 | &uint8 => {
            return (1, nil)
        }
        [boolean] as data => {
            return (data.length(), nil)
        }
        [int8] as data => {
            return (data.length(), nil)
        }
        [uint8] as data => {
            return (data.length(), data)
        }
        int16 | uint16 | &int16 | &uint16 => {
            return (2, nil)
        }
        [int16] as data => {
            return (2 * data.length(), nil)
        }
        [uint16] as data => {
            return (2 * data.length(), nil)
        }
        int32 | uint32 | &int32 | &uint32 => {
            return (4, nil)
        }
        [int32] as data => {
            return (4 * data.length(), nil)
        }
        [uint32] as data => {
            return (4 * data.length(), nil)
        }
        int64 | uint64 | &int64 | &uint64 => {
            return (8, nil)
        }
        [int64] as data => {
            return (8 * data.length(), nil)
        }
        [uint64] as data => {
            return (8 * data.length(), nil)
        }
        float32 | &float32 => {
            return (4, nil)
        }
        float | &float => {
            return (8, nil)
        }
        [float32] as data => {
            return (4 * data.length(), nil)
        }
        [float] as data => {
            return (8 * data.length(), nil)
        }
    }
    return (0, nil)
}

// ensure grows buf to length buf.length() + n and returns the grown buffer
// and a slice starting at the original length of buf (that is, buf2[buf.length():]).
function ensure(mutable buf: [byte], n: integer) -> ([byte], [byte]) {
    let l = buf.length()
    buf = slices::grow(buf, n)[..<l + n]
    return (buf, buf[l..])
}
