// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/encoding/gob/encoder.x
module gob

import errors
import io
import reflect
import sync

// An Encoder manages the transmission of type and data information to the
// other side of a connection.  It is safe for concurrent use by multiple
// tasks.
export struct Encoder {
    mutex: sync::Mutex,
    w: [io::Writer],
    sent: {reflect::Type: TypeId},
    count_state: &EncoderState,
    free_list: &EncoderState,
    byte_buf: EncBuffer,
    err: Error,
}

// Before we encode a message, we reserve space at the head of the
// buffer in which to encode its length. This means we can use the
// buffer to assemble the message without another allocation.
const MAX_LENGTH = 9

let space_for_length = ([byte])::with_length(MAX_LENGTH)

// new_encoder returns a new encoder that will transmit on the `io::Writer`.
export function new_encoder(w: io::Writer) -> &Encoder {
    let mutable enc = &Encoder {}
    enc.w = [w]
    enc.sent = ({reflect::Type: TypeId})::new()
    enc.count_state = enc.new_encoder_state(&EncBuffer {})
    return enc
}

// Encoder.writer returns the innermost writer the encoder is using.
function (enc: &Encoder).writer() -> io::Writer {
    return enc.w[enc.w.length() - 1]
}

// Encoder.push_writer adds a writer to the encoder.
function (mutable enc: &Encoder).push_writer(w: io::Writer) {
    enc.w = enc.w.appending(w)
}

// Encoder.pop_writer pops the innermost writer.
function (mutable enc: &Encoder).pop_writer() {
    enc.w = enc.w[0..<enc.w.length() - 1]
}

function (mutable enc: &Encoder).set_error(err: Error) {
    if enc.err == nil {
        enc.err = err
    }
}

// Encoder.write_message sends the data item preceded by an unsigned count of its length.
function (mutable enc: &Encoder).write_message(w: io::Writer, mutable b: &EncBuffer) {
    let message = b.bytes()
    let message_len = message.length() - MAX_LENGTH
    if message_len >= TOO_BIG {
        enc.set_error(errors::new("gob: encoder: message too big"))
        return
    }
    enc.count_state.b.reset()
    enc.count_state.encode_uint(message_len as uint64)
    let offset = MAX_LENGTH - enc.count_state.b.len()
    message[offset..].copy_from(enc.count_state.b.bytes())
    let (_, err) = w.write(message[offset..])
    b.reset()
    b.write(space_for_length)
    if err != nil {
        enc.set_error(err)
    }
}

// Encoder.send_actual_type sends the requested type, without further investigation, unless
// it's been sent before.
function (mutable enc: &Encoder).send_actual_type(w: io::Writer, mutable state: &EncoderState, ut: &UserTypeInfo, actual: reflect::Type) -> boolean {
    let sent: boolean = false
    {
        let (_, already_sent) = enc.sent[actual]
        if already_sent {
            return false
        }
    }
    let (info, err) = get_type_info(ut)
    if err != nil {
        enc.set_error(err)
        return sent
    }
    state.encode_int(-(info.id as int64))
    enc.encode_inner(state.b, reflect::value_of(info.wire), wire_type_user_info)
    enc.write_message(w, state.b)
    if enc.err != nil {
        return sent
    }
    enc.sent[ut.base] = info.id
    if ut.user != ut.base {
        enc.sent[ut.user] = info.id
    }
    {
        let st = actual
        when st.kind() is {
            reflect::STRUCT => {
                {
                    let mutable i = 0
                    while i < st.num_field() {
                        let f = st.field(i)
                        if f.is_exported() {
                            enc.send_type(w, state, f.type)
                        }
                        i += 1
                    }
                }
            }
            reflect::ARRAY | reflect::SLICE => {
                enc.send_type(w, state, st.elem())
            }
            reflect::MAP => {
                enc.send_type(w, state, st.key())
                enc.send_type(w, state, st.elem())
            }
        }
    }
    return true
}

// Encoder.send_type sends the type info to the other side, if necessary.
function (mutable enc: &Encoder).send_type(w: io::Writer, state: &EncoderState, origt: reflect::Type) -> boolean {
    let sent: boolean = false
    let ut = user_type(origt)
    if ut.external_enc != 0 {
        return enc.send_actual_type(w, state, ut, ut.base)
    }
    {
        let rt = ut.base
        when rt.kind() is {
            reflect::SLICE => {
                if rt.elem().kind() == reflect::UINT8 {
                    return sent
                }
                break
            }
            reflect::ARRAY => {
                break
            }
            reflect::MAP => {
                break
            }
            reflect::STRUCT => {
                break
            }
            reflect::CHAN | reflect::FUNC => {
                return sent
            }
            _ => {
                return sent
            }
        }
    }
    return enc.send_actual_type(w, state, ut, ut.base)
}

// Encoder.encode transmits the data item represented by the empty interface value,
// guaranteeing that all necessary type information has been transmitted first.
// Passing a nil pointer to Encoder will panic, as they cannot be transmitted by gob.
export function (mutable enc: &Encoder).encode(e: any) -> Error {
    return enc.encode_value(reflect::value_of(e))
}

// Encoder.send_type_descriptor makes sure the remote side knows about this type.
// It will send a descriptor if this is the first time the type has been
// sent.
function (mutable enc: &Encoder).send_type_descriptor(w: io::Writer, state: &EncoderState, ut: &UserTypeInfo) {
    let mutable rt = ut.base
    if ut.external_enc != 0 {
        rt = ut.user
    }
    {
        let (_, already_sent) = enc.sent[rt]
        if not already_sent {
            let sent = enc.send_type(w, state, rt)
            if enc.err != nil {
                return
            }
            if not sent {
                let (info, err) = get_type_info(ut)
                if err != nil {
                    enc.set_error(err)
                    return
                }
                enc.sent[rt] = info.id
            }
        }
    }
}

// Encoder.send_type_id sends the id, which must have already been defined.
function (enc: &Encoder).send_type_id(mutable state: &EncoderState, ut: &UserTypeInfo) {
    state.encode_int(enc.sent[ut.base] as int64)
}

// Encoder.encode_value transmits the data item represented by the reflection value,
// guaranteeing that all necessary type information has been transmitted first.
// Passing a nil pointer to EncodeValue will panic, as they cannot be transmitted by gob.
export function (mutable enc: &Encoder).encode_value(value: reflect::Value) -> Error {
    if value.kind() == reflect::INVALID {
        return errors::new("gob: cannot encode nil value")
    }
    if value.kind() == reflect::POINTER and value.is_nil() {
        panic("gob: cannot encode nil pointer of type " + value.type().string())
    }
    enc.mutex.lock()
    defer enc.mutex.unlock()
    enc.w = enc.w[0..<1]
    let (ut, err) = valid_user_type(value.type())
    if err != nil {
        return err
    }
    enc.err = nil
    enc.byte_buf.reset()
    enc.byte_buf.write(space_for_length)
    let state = enc.new_encoder_state(&enc.byte_buf)
    enc.send_type_descriptor(enc.writer(), state, ut)
    enc.send_type_id(state, ut)
    if enc.err != nil {
        return enc.err
    }
    enc.encode_inner(state.b, value, ut)
    if enc.err == nil {
        enc.write_message(enc.writer(), state.b)
    }
    enc.free_encoder_state(state)
    return enc.err
}
