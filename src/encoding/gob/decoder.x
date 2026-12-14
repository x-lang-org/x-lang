// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/encoding/gob/decoder.go
module gob

import bufio
import errors
import internal.saferio
import io
import reflect
import sync

// TOO_BIG provides a sanity check for sizes; used in several places. Upper limit
// of is 1GB on 32-bit systems, 8GB on 64-bit, allowing room to grow a little
// without overflow.
const TOO_BIG = 1 << 30 << (~(0 as uint) >> 62)

// A Decoder manages the receipt of type and data information read from the
// remote side of a connection.  It is safe for concurrent use by multiple
// tasks.
// The Decoder does only basic sanity checking on decoded input sizes,
// and its limits are not configurable. Take caution when decoding gob data
// from untrusted sources.
export struct Decoder {
    mutex: sync::Mutex,
    r: io::Reader,
    buf: DecBuffer,
    wire_type: {TypeId: &WireType},
    decoder_cache: {reflect::Type: {TypeId: &&DecEngine}},
    ignorer_cache: {TypeId: &&DecEngine},
    free_list: &DecoderState,
    count_buf: [byte],
    err: Error,
    ignore_depth: integer,
}

// new_decoder returns a new decoder that reads from the `io::Reader`.
// If r does not also implement `io::ByteReader`, it will be wrapped in a
// `bufio::Reader`.
export function new_decoder(mutable r: io::Reader) -> &Decoder {
    let mutable dec = &Decoder {}
    {
        let (_, ok) = try_as<io::ByteReader>(r)
        if not ok {
            r = bufio::new_reader(r)
        }
    }
    dec.r = r
    dec.wire_type = ({TypeId: &WireType})::new()
    dec.decoder_cache = ({reflect::Type: {TypeId: &&DecEngine}})::new()
    dec.ignorer_cache = ({TypeId: &&DecEngine})::new()
    dec.count_buf = ([byte])::with_length(9)
    return dec
}

// Decoder.recv_type loads the definition of a type.
function (mutable dec: &Decoder).recv_type(id: TypeId) {
    if id < FIRST_USER_ID or dec.wire_type[id] != nil {
        dec.err = errors::new("gob: duplicate type received")
        return
    }
    let wire = &WireType {}
    dec.decode_value_inner(t_wire_type, reflect::value_of(wire))
    if dec.err != nil {
        return
    }
    dec.wire_type[id] = wire
}

let err_bad_count = errors::new("invalid message length")

// Decoder.recv_message reads the next count-delimited item from the input. It is the converse
// of Encoder.writeMessage. It returns false on EOF or other error reading the message.
function (mutable dec: &Decoder).recv_message() -> boolean {
    let (nbytes, _, err) = decode_uint_reader(dec.r, dec.count_buf)
    if err != nil {
        dec.err = err
        return false
    }
    if nbytes >= TOO_BIG {
        dec.err = err_bad_count
        return false
    }
    dec.read_message(nbytes as integer)
    return dec.err == nil
}

// Decoder.read_message reads the next nbytes bytes from the input.
function (mutable dec: &Decoder).read_message(nbytes: integer) {
    if dec.buf.len() != 0 {
        panic("non-empty decoder buffer")
    }
    let mutable buf: [byte] = nil
    (buf, dec.err) = saferio::read_data(dec.r, nbytes as uint64)
    dec.buf.set_bytes(buf)
    if dec.err == io::eof {
        dec.err = io::err_unexpected_eof
    }
}

// to_int turns an encoded uint64 into an int, according to the marshaling rules.
function to_int(x: uint64) -> int64 {
    let mutable i = (x >> 1) as int64
    if x & 1 != 0 {
        i = ~i
    }
    return i
}

function (mutable dec: &Decoder).next_int() -> int64 {
    let (n, _, err) = decode_uint_reader(&dec.buf, dec.count_buf)
    if err != nil {
        dec.err = err
    }
    return to_int(n)
}

function (mutable dec: &Decoder).next_uint() -> uint64 {
    let (n, _, err) = decode_uint_reader(&dec.buf, dec.count_buf)
    if err != nil {
        dec.err = err
    }
    return n
}

// Decoder.decode_type_sequence parses:
// TypeSequence
// (TypeDefinition DelimitedTypeDefinition*)?
// and returns the type id of the next value. It returns -1 at
// EOF.  Upon return, the remainder of dec.buf is the value to be
// decoded. If this is an interface value, it can be ignored by
// resetting that buffer.
function (mutable dec: &Decoder).decode_type_sequence(is_interface: boolean) -> TypeId {
    let mutable first_message = true
    while dec.err == nil {
        if dec.buf.len() == 0 {
            if not dec.recv_message() {
                if not first_message and dec.err == io::eof {
                    dec.err = io::err_unexpected_eof
                }
                break
            }
        }
        let id = dec.next_int() as TypeId
        if id >= 0 {
            return id
        }
        dec.recv_type(-id)
        if dec.err != nil {
            break
        }
        if dec.buf.len() > 0 {
            if not is_interface {
                dec.err = errors::new("extra data in buffer")
                break
            }
            dec.next_uint()
        }
        first_message = false
    }
    return -1
}

// Decoder.decode reads the next value from the input stream and stores
// it in the data represented by the empty interface value.
// If e is nil, the value will be discarded. Otherwise,
// the value underlying e must be a pointer to the
// correct type for the next data item received.
// If the input is at EOF, Decode returns `io::eof` and
// does not modify e.
export function (mutable dec: &Decoder).decode(e: any) -> Error {
    if e == nil {
        return dec.decode_value(reflect::Value {})
    }
    let value = reflect::value_of(e)
    if value.kind() != reflect::POINTER {
        dec.err = errors::new("gob: attempt to decode into a non-pointer")
        return dec.err
    }
    return dec.decode_value(value)
}

// Decoder.decode_value reads the next value from the input stream.
// If v is the zero reflect.Value (v.Kind() == Invalid), DecodeValue discards the value.
// Otherwise, it stores the value into v. In that case, v must represent
// a non-nil pointer to data or be an assignable reflect.Value (v.CanSet())
// If the input is at EOF, DecodeValue returns `io::eof` and
// does not modify v.
export function (mutable dec: &Decoder).decode_value(v: reflect::Value) -> Error {
    if v.is_valid() {
        if v.kind() == reflect::POINTER and not v.is_nil() {
        } else if not v.can_set() {
            return errors::new("gob: DecodeValue of unassignable value")
        }
    }
    dec.mutex.lock()
    defer dec.mutex.unlock()
    dec.buf.reset()
    dec.err = nil
    let id = dec.decode_type_sequence(false)
    if dec.err == nil {
        dec.decode_value_inner(id, v)
    }
    return dec.err
}

// If debug.go is compiled into the program, debugFunc prints a human-readable
// representation of the gob data read from r by calling that file's Debug function.
// Otherwise it is nil.
let mutable debug_func: (io::Reader) -> unit = nil
