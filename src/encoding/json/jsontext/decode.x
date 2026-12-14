// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/jsontext/decode.go
module jsontext

import bytes
import errors
import io
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts
import encoding.json.internal.jsonwire
import encoding.json.internal as internal_pkg

// Decoder is a streaming decoder for raw JSON tokens and values.
// It is used to read a stream of top-level JSON values,
// each separated by optional whitespace characters.
// `Decoder.read_token` and `Decoder.read_value` calls may be interleaved.
// For example, the following JSON value:
// {"name":"value","array":[null,false,true,3.14159],"object":{"k":"v"}}
// can be parsed with the following calls (ignoring errors for brevity):
// d.ReadToken() // {
// d.ReadToken() // "name"
// d.ReadToken() // "value"
// d.ReadValue() // "array"
// d.ReadToken() // [
// d.ReadToken() // null
// d.ReadToken() // false
// d.ReadValue() // true
// d.ReadToken() // 3.14159
// d.ReadToken() // ]
// d.ReadValue() // "object"
// d.ReadValue() // {"k":"v"}
// d.ReadToken() // }
// The above is one of many possible sequences of calls and
// may not represent the most sensible method to call for any given token/value.
// For example, it is probably more common to call `Decoder.read_token` to obtain a
// string token for object names.
export struct Decoder {
    s: DecoderState,
}

// DecoderState is the low-level state of Decoder.
// It has exported fields and methods for use by the "json" package.
struct DecoderState {
    export state: State,
    decode_buffer: DecodeBuffer,
    export struct: jsonopts::Struct,
    export string_cache: &[string; 256],
    export has_prior_err: boolean,
}

export function (self_recv: &DecoderState).initialize_multiline() {
    self_recv.struct.initialize_multiline()
}

export function (self_recv: &DecoderState).json_options(p_0: internal_pkg::NotForPublicUse) {
    self_recv.struct.json_options(p_0)
}

export function (self_recv: &DecoderState).join(srcs: jsonopts::Options...) {
    self_recv.struct.join(srcs...)
}

export function (self_recv: &DecoderState).previous_token_or_value() -> [byte] {
    return self_recv.decode_buffer.previous_token_or_value()
}

function (self_recv: &DecoderState).invalidate_previous_read() {
    self_recv.decode_buffer.invalidate_previous_read()
}

function (self_recv: &DecoderState).need_more(pos: integer) -> boolean {
    return self_recv.decode_buffer.need_more(pos)
}

function (self_recv: &DecoderState).need_object_value() -> boolean {
    return self_recv.state.need_object_value()
}

function (self_recv: &DecoderState).offset_at(pos: integer) -> int64 {
    return self_recv.decode_buffer.offset_at(pos)
}

function (self_recv: &DecoderState).previous_buffer() -> [byte] {
    return self_recv.decode_buffer.previous_buffer()
}

function (self_recv: &DecoderState).previous_offset_end() -> int64 {
    return self_recv.decode_buffer.previous_offset_end()
}

function (self_recv: &DecoderState).previous_offset_start() -> int64 {
    return self_recv.decode_buffer.previous_offset_start()
}

function (self_recv: &DecoderState).unread_buffer() -> [byte] {
    return self_recv.decode_buffer.unread_buffer()
}

// DecodeBuffer is a buffer split into 4 segments:
// - buf[0:prevEnd]         // already read portion of the buffer
// - buf[prevStart:prevEnd] // previously read value
// - buf[prevEnd:buf.length()]  // unread portion of the buffer
// - buf[buf.length():buf.capacity()] // unused portion of the buffer
// Invariants:
// 0 ≤ prevStart ≤ prevEnd ≤ buf.length() ≤ buf.capacity()
struct DecodeBuffer {
    peek_pos: integer,
    peek_err: Error,
    buf: [byte],
    prev_start: integer,
    prev_end: integer,
    base_offset: int64,
    rd: io::Reader,
}

// new_decoder constructs a new streaming decoder reading from r.
// If r is a `bytes::Buffer`, then the decoder parses directly from the buffer
// without first copying the contents to an intermediate buffer.
// Additional writes to the buffer must not occur while the decoder is in use.
export function new_decoder(r: io::Reader, opts: [Options]...) -> &Decoder {
    let mutable d = &Decoder {}
    d.reset(r, opts...)
    return d
}

// Decoder.reset resets a decoder such that it is reading afresh from r and
// configured with the provided options. Reset must not be called on
// a Decoder passed to the [encoding/json/v2.UnmarshalerFrom.UnmarshalJSONFrom] method
// or the [encoding/json/v2.UnmarshalFromFunc] function.
export function (mutable d: &Decoder).reset(r: io::Reader, opts: [Options]...) {
    when {
        d == nil => {
            panic("jsontext: invalid nil Decoder")
        }
        r == nil => {
            panic("jsontext: invalid nil io.Reader")
        }
        d.s.struct.flags.get(jsonflags::WITHIN_ARSHAL_CALL) => {
            panic("jsontext: cannot reset Decoder passed to json.UnmarshalerFrom")
        }
    }
    let mutable b = d.s.decode_buffer.buf[..<0]
    {
        let (_, ok) = try_as<&bytes::Buffer>(d.s.decode_buffer.rd)
        if ok {
            b = nil
        }
    }
    d.s.reset(b, r, opts...)
}

function (mutable d: &DecoderState).reset(b: [byte], r: io::Reader, opts: [Options]...) {
    d.state.reset()
    d.decode_buffer = DecodeBuffer { buf: b, rd: r }
    d.has_prior_err = false
    let mutable opts2 = jsonopts::Struct {}
    opts2.join(opts...)
    d.struct = opts2
}

// Decoder.options returns the options used to construct the decoder and
// may additionally contain semantic options passed to a
// [encoding/json/v2.UnmarshalDecode] call.
// If operating within
// a [encoding/json/v2.UnmarshalerFrom.UnmarshalJSONFrom] method call or
// a [encoding/json/v2.UnmarshalFromFunc] function call,
// then the returned options are only valid within the call.
export function (mutable d: &Decoder).options() -> Options {
    return &d.s.struct
}

function (mutable d: &DecoderState).options() -> &jsonopts::Struct {
    return &d.struct
}

let err_buffer_write_after_next = errors::new("invalid bytes.Buffer.Write call after calling bytes.Buffer.Next")

// DecoderState.fetch reads at least 1 byte from the underlying io.Reader.
// It returns io.ErrUnexpectedEOF if zero bytes were read and io.EOF was seen.
function (mutable d: &DecoderState).fetch() -> Error {
    if d.decode_buffer.rd == nil {
        return io::err_unexpected_eof
    }
    d.state.names.copy_quoted_buffer(d.decode_buffer.buf)
    {
        let (mutable bb, ok) = try_as<&bytes::Buffer>(d.decode_buffer.rd)
        if ok {
            when {
                bb.len() == 0 => {
                    return io::err_unexpected_eof
                }
                d.decode_buffer.buf.length() == 0 => {
                    d.decode_buffer.buf = bb.next(bb.len())
                    return nil
                }
                _ => {
                    return &IoError { action: "read", err: err_buffer_write_after_next }
                }
            }
        }
    }
    if d.decode_buffer.buf.capacity() == 0 {
        d.decode_buffer.buf = ([byte])::with_capacity(64)
    }
    // Check whether to grow the buffer.
    const MAX_BUFFER_SIZE = 4 << 10
    const GROWTH_SIZE_FACTOR = 2
    const GROWTH_RATE_FACTOR = 2
    let mutable grow = d.decode_buffer.buf.capacity() <= MAX_BUFFER_SIZE / GROWTH_SIZE_FACTOR
    grow = grow and d.decode_buffer.buf.capacity() as int64 < d.decode_buffer.previous_offset_end() / GROWTH_RATE_FACTOR
    grow = grow or (d.decode_buffer.prev_start == 0 and d.decode_buffer.buf.length() >= 3 * d.decode_buffer.buf.capacity() / 4)
    if grow {
        let buf = ([byte])::with_capacity(d.decode_buffer.buf.capacity() * GROWTH_SIZE_FACTOR)
        d.decode_buffer.buf = buf.extend(d.decode_buffer.buf[d.decode_buffer.prev_start..])
    } else {
        let n = d.decode_buffer.buf[..<d.decode_buffer.buf.capacity()].copy_from(d.decode_buffer.buf[d.decode_buffer.prev_start..])
        d.decode_buffer.buf = d.decode_buffer.buf[..<n]
    }
    d.decode_buffer.base_offset += d.decode_buffer.prev_start as int64
    d.decode_buffer.prev_end -= d.decode_buffer.prev_start
    d.decode_buffer.prev_start = 0
    loop {
        let (n, err) = d.decode_buffer.rd.read(d.decode_buffer.buf[d.decode_buffer.buf.length()..<d.decode_buffer.buf.capacity()])
        when {
            n > 0 => {
                d.decode_buffer.buf = d.decode_buffer.buf[..<d.decode_buffer.buf.length() + n]
                return nil
            }
            err == io::eof => {
                return io::err_unexpected_eof
            }
            err != nil => {
                return &IoError { action: "read", err: err }
            }
            _ => {
                continue
            }
        }
    }
}

const INVALIDATE_BUFFER_BYTE = '#'

// DecodeBuffer.invalidate_previous_read invalidates buffers returned by Peek and Read calls
// so that the first byte is an invalid character.
// This Hyrum-proofs the API against faulty application code that assumes
// values returned by ReadValue remain valid past subsequent Read calls.
function (mutable d: &DecodeBuffer).invalidate_previous_read() {
    let is_bytes_buffer = function(r: io::Reader) -> boolean {
        let (_, ok) = try_as<&bytes::Buffer>(r)
        return ok
    }
    if d.rd != nil and not is_bytes_buffer(d.rd) and d.prev_start < d.prev_end and d.prev_start as uint < d.buf.length() as uint {
        d.buf[d.prev_start] = INVALIDATE_BUFFER_BYTE
        d.prev_start = d.prev_end
    }
}

// DecodeBuffer.need_more reports whether there are no more unread bytes.
function (d: &DecodeBuffer).need_more(pos: integer) -> boolean {
    return pos == d.buf.length()
}

function (d: &DecodeBuffer).offset_at(pos: integer) -> int64 {
    return d.base_offset + (pos as int64)
}

function (d: &DecodeBuffer).previous_offset_start() -> int64 {
    return d.base_offset + (d.prev_start as int64)
}

function (d: &DecodeBuffer).previous_offset_end() -> int64 {
    return d.base_offset + (d.prev_end as int64)
}

function (d: &DecodeBuffer).previous_buffer() -> [byte] {
    return d.buf[d.prev_start..<d.prev_end]
}

function (d: &DecodeBuffer).unread_buffer() -> [byte] {
    return d.buf[d.prev_end..<d.buf.length()]
}

// DecodeBuffer.previous_token_or_value returns the previously read token or value
// unless it has been invalidated by a call to PeekKind.
// If a token is just a delimiter, then this returns a 1-byte buffer.
// This method is used for error reporting at the semantic layer.
export function (mutable d: &DecodeBuffer).previous_token_or_value() -> [byte] {
    let mutable b = d.previous_buffer()
    if d.peek_pos > 0 or (b.length() > 0 and b[0] == INVALIDATE_BUFFER_BYTE) {
        return nil
    }
    if b.length() == 0 {
        b = d.buf[..<d.prev_end]
        for tok in ["null", "false", "true", "{", "}", "[", "]"] {
            if b.length() >= tok.length() and b[b.length() - tok.length()..] as string == tok {
                return b[b.length() - tok.length()..]
            }
        }
    }
    return b
}

// Decoder.peek_kind retrieves the next token kind, but does not advance the read offset.
// It returns `KIND_INVALID` if an error occurs. Any such error is cached until
// the next read call and it is the caller's responsibility to eventually
// follow up a PeekKind call with a read call.
export function (mutable d: &Decoder).peek_kind() -> Kind {
    return d.s.peek_kind()
}

export function (mutable d: &DecoderState).peek_kind() -> Kind {
    if d.decode_buffer.peek_pos > 0 {
        return (d.decode_buffer.buf[d.decode_buffer.peek_pos] as Kind).normalize()
    }
    let mutable err: Error = nil
    d.decode_buffer.invalidate_previous_read()
    let mutable pos = d.decode_buffer.prev_end
    pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
    if d.decode_buffer.need_more(pos) {
        {
            (pos, err) = d.consume_whitespace(pos)
            if err != nil {
                if err == io::err_unexpected_eof and d.state.tokens.depth() == 1 {
                    err = io::eof
                }
                (d.decode_buffer.peek_pos, d.decode_buffer.peek_err) = (-1, wrap_syntactic_error(d, err, pos, 0))
                return INVALID_KIND
            }
        }
    }
    let mutable delim: byte = 0
    {
        let c = d.decode_buffer.buf[pos]
        if c == ':' or c == ',' {
            delim = c
            pos += 1
            pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
            if d.decode_buffer.need_more(pos) {
                {
                    (pos, err) = d.consume_whitespace(pos)
                    if err != nil {
                        err = wrap_syntactic_error(d, err, pos, 0)
                        (d.decode_buffer.peek_pos, d.decode_buffer.peek_err) = (-1, d.check_delim_before_io_error(delim, err))
                        return INVALID_KIND
                    }
                }
            }
        }
    }
    let next = (d.decode_buffer.buf[pos] as Kind).normalize()
    if d.state.tokens.need_delim(next) != delim {
        (d.decode_buffer.peek_pos, d.decode_buffer.peek_err) = (-1, d.check_delim(delim, next))
        return INVALID_KIND
    }
    (d.decode_buffer.peek_pos, d.decode_buffer.peek_err) = (pos, nil)
    return next
}

// DecoderState.check_delim_before_io_error checks whether the delim is even valid
// before returning an IO error, which occurs after the delim.
function (mutable d: &DecoderState).check_delim_before_io_error(delim: byte, mutable err: Error) -> Error {
    // Since an IO error occurred, we do not know what the next kind is.
    // However, knowing the next kind is necessary to validate
    // whether the current delim is at least potentially valid.
    // Since a JSON string is always valid as the next token,
    // conservatively assume that is the next kind for validation.
    const NEXT = '"' as Kind
    if d.state.tokens.need_delim(NEXT) != delim {
        err = d.check_delim(delim, NEXT)
    }
    return err
}

// DecoderState.count_next_delim_whitespace counts the number of upcoming bytes of
// delimiter or whitespace characters.
// This method is used for error reporting at the semantic layer.
export function (mutable d: &DecoderState).count_next_delim_whitespace() -> integer {
    d.peek_kind()
    return d.decode_buffer.unread_buffer().length() - bytes::trim_left(d.decode_buffer.unread_buffer(), ",: \n\r\t").length()
}

// DecoderState.check_delim checks whether delim is valid for the given next kind.
function (d: &DecoderState).check_delim(delim: byte, next: Kind) -> Error {
    let mutable where = "at start of value"
    when d.state.tokens.need_delim(next) is {
        delim => {
            return nil
        }
        ':' => {
            where = "after object name (expecting ':')"
        }
        ',' => {
            if d.state.tokens.last.is_object() {
                where = "after object value (expecting ',' or '}')"
            } else {
                where = "after array element (expecting ',' or ']')"
            }
        }
    }
    let mutable pos = d.decode_buffer.prev_end
    pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
    let err = jsonwire::new_invalid_character_error(d.decode_buffer.buf[pos..], where)
    return wrap_syntactic_error(d, err, pos, 0)
}

// Decoder.skip_value is semantically equivalent to calling `Decoder.read_value` and discarding
// the result, except that memory is not wasted trying to hold the entire result.
export function (mutable d: &Decoder).skip_value() -> Error {
    return d.s.skip_value()
}

export function (mutable d: &DecoderState).skip_value() -> Error {
    when d.peek_kind() is {
        '{' | '[' => {
            let depth = d.state.tokens.depth()
            loop {
                {
                    let (_, err) = d.read_token()
                    if err != nil {
                        return err
                    }
                }
                if depth >= d.state.tokens.depth() {
                    return nil
                }
            }
        }
        _ => {
            let mutable flags: jsonwire::ValueFlags = 0
            {
                let (_, err) = d.read_value(&flags)
                if err != nil {
                    return err
                }
            }
            return nil
        }
    }
}

// DecoderState.skip_value_remainder skips the remainder of a value
// after reading a '{' or '[' token.
export function (mutable d: &DecoderState).skip_value_remainder() -> Error {
    if d.state.tokens.depth() - 1 > 0 and d.state.tokens.last.length() == 0 {
        {
            let n = d.state.tokens.depth()
            while d.state.tokens.depth() >= n {
                {
                    let (_, err) = d.read_token()
                    if err != nil {
                        return err
                    }
                }
            }
        }
    }
    return nil
}

// DecoderState.skip_until skips all tokens until the state machine
// is at or past the specified depth and length.
export function (mutable d: &DecoderState).skip_until(depth: integer, length: int64) -> Error {
    while d.state.tokens.depth() > depth or (d.state.tokens.depth() == depth and d.state.tokens.last.length() < length) {
        {
            let (_, err) = d.read_token()
            if err != nil {
                return err
            }
        }
    }
    return nil
}

// Decoder.read_token reads the next `Token`, advancing the read offset.
// The returned token is only valid until the next Peek, Read, or Skip call.
// It returns `io::eof` if there are no more tokens.
export function (mutable d: &Decoder).read_token() -> (Token, Error) {
    return d.s.read_token()
}

export function (mutable d: &DecoderState).read_token() -> (Token, Error) {
    let mutable err: Error = nil
    let mutable next: Kind = 0
    let mutable pos = d.decode_buffer.peek_pos
    if pos != 0 {
        if d.decode_buffer.peek_err != nil {
            let err = d.decode_buffer.peek_err
            (d.decode_buffer.peek_pos, d.decode_buffer.peek_err) = (0, nil)
            return (Token {}, err)
        }
        next = (d.decode_buffer.buf[pos] as Kind).normalize()
        d.decode_buffer.peek_pos = 0
    } else {
        d.decode_buffer.invalidate_previous_read()
        pos = d.decode_buffer.prev_end
        pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
        if d.decode_buffer.need_more(pos) {
            {
                (pos, err) = d.consume_whitespace(pos)
                if err != nil {
                    if err == io::err_unexpected_eof and d.state.tokens.depth() == 1 {
                        err = io::eof
                    }
                    return (Token {}, wrap_syntactic_error(d, err, pos, 0))
                }
            }
        }
        let mutable delim: byte = 0
        {
            let c = d.decode_buffer.buf[pos]
            if c == ':' or c == ',' {
                delim = c
                pos += 1
                pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
                if d.decode_buffer.need_more(pos) {
                    {
                        (pos, err) = d.consume_whitespace(pos)
                        if err != nil {
                            err = wrap_syntactic_error(d, err, pos, 0)
                            return (Token {}, d.check_delim_before_io_error(delim, err))
                        }
                    }
                }
            }
        }
        next = (d.decode_buffer.buf[pos] as Kind).normalize()
        if d.state.tokens.need_delim(next) != delim {
            return (Token {}, d.check_delim(delim, next))
        }
    }
    let mutable n: integer = 0
    when next is {
        'n' => {
            if jsonwire::consume_null(d.decode_buffer.buf[pos..]) == 0 {
                (pos, err) = d.consume_literal(pos, "null")
                if err != nil {
                    return (Token {}, wrap_syntactic_error(d, err, pos, +1))
                }
            } else {
                pos += "null".length()
            }
            {
                err = d.state.tokens.append_literal()
                if err != nil {
                    return (Token {}, wrap_syntactic_error(d, err, pos - "null".length(), +1))
                }
            }
            (d.decode_buffer.prev_start, d.decode_buffer.prev_end) = (pos, pos)
            return (null, nil)
        }
        'f' => {
            if jsonwire::consume_false(d.decode_buffer.buf[pos..]) == 0 {
                (pos, err) = d.consume_literal(pos, "false")
                if err != nil {
                    return (Token {}, wrap_syntactic_error(d, err, pos, +1))
                }
            } else {
                pos += "false".length()
            }
            {
                err = d.state.tokens.append_literal()
                if err != nil {
                    return (Token {}, wrap_syntactic_error(d, err, pos - "false".length(), +1))
                }
            }
            (d.decode_buffer.prev_start, d.decode_buffer.prev_end) = (pos, pos)
            return (false_val, nil)
        }
        't' => {
            if jsonwire::consume_true(d.decode_buffer.buf[pos..]) == 0 {
                (pos, err) = d.consume_literal(pos, "true")
                if err != nil {
                    return (Token {}, wrap_syntactic_error(d, err, pos, +1))
                }
            } else {
                pos += "true".length()
            }
            {
                err = d.state.tokens.append_literal()
                if err != nil {
                    return (Token {}, wrap_syntactic_error(d, err, pos - "true".length(), +1))
                }
            }
            (d.decode_buffer.prev_start, d.decode_buffer.prev_end) = (pos, pos)
            return (true_val, nil)
        }
        '"' => {
            let mutable flags: jsonwire::ValueFlags = 0
            {
                n = jsonwire::consume_simple_string(d.decode_buffer.buf[pos..])
                if n == 0 {
                    let old_abs_pos = d.decode_buffer.base_offset + (pos as int64)
                    (pos, err) = d.consume_string(&flags, pos)
                    let new_abs_pos = d.decode_buffer.base_offset + (pos as int64)
                    n = (new_abs_pos - old_abs_pos) as integer
                    if err != nil {
                        return (Token {}, wrap_syntactic_error(d, err, pos, +1))
                    }
                } else {
                    pos += n
                }
            }
            if d.state.tokens.last.need_object_name() {
                if not d.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
                    if not d.state.tokens.last.is_valid_namespace() {
                        return (Token {}, wrap_syntactic_error(d, err_invalid_namespace, pos - n, +1))
                    }
                    if d.state.tokens.last.is_active_namespace() and not d.state.namespaces.last().insert_quoted(d.decode_buffer.buf[pos - n..<pos], flags.is_verbatim()) {
                        err = wrap_with_object_name(err_duplicate_name, d.decode_buffer.buf[pos - n..<pos])
                        return (Token {}, wrap_syntactic_error(d, err, pos - n, +1))
                    }
                }
                d.state.names.replace_last_quoted_offset(pos - n)
            }
            {
                err = d.state.tokens.append_string()
                if err != nil {
                    return (Token {}, wrap_syntactic_error(d, err, pos - n, +1))
                }
            }
            (d.decode_buffer.prev_start, d.decode_buffer.prev_end) = (pos - n, pos)
            return (Token { raw: &d.decode_buffer, num: d.decode_buffer.previous_offset_start() as uint64 }, nil)
        }
        '0' => {
            {
                n = jsonwire::consume_simple_number(d.decode_buffer.buf[pos..])
                if n == 0 or d.decode_buffer.need_more(pos + n) {
                    let old_abs_pos = d.decode_buffer.base_offset + (pos as int64)
                    (pos, err) = d.consume_number(pos)
                    let new_abs_pos = d.decode_buffer.base_offset + (pos as int64)
                    n = (new_abs_pos - old_abs_pos) as integer
                    if err != nil {
                        return (Token {}, wrap_syntactic_error(d, err, pos, +1))
                    }
                } else {
                    pos += n
                }
            }
            {
                err = d.state.tokens.append_number()
                if err != nil {
                    return (Token {}, wrap_syntactic_error(d, err, pos - n, +1))
                }
            }
            (d.decode_buffer.prev_start, d.decode_buffer.prev_end) = (pos - n, pos)
            return (Token { raw: &d.decode_buffer, num: d.decode_buffer.previous_offset_start() as uint64 }, nil)
        }
        '{' => {
            {
                err = d.state.tokens.push_object()
                if err != nil {
                    return (Token {}, wrap_syntactic_error(d, err, pos, +1))
                }
            }
            d.state.names.push()
            if not d.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
                d.state.namespaces.push()
            }
            d.struct.flags.clear(jsonflags::TAG_FLAGS)
            pos += 1
            (d.decode_buffer.prev_start, d.decode_buffer.prev_end) = (pos, pos)
            return (begin_object, nil)
        }
        '}' => {
            {
                err = d.state.tokens.pop_object()
                if err != nil {
                    return (Token {}, wrap_syntactic_error(d, err, pos, +1))
                }
            }
            d.state.names.pop()
            if not d.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
                d.state.namespaces.pop()
            }
            pos += 1
            (d.decode_buffer.prev_start, d.decode_buffer.prev_end) = (pos, pos)
            return (end_object, nil)
        }
        '[' => {
            {
                err = d.state.tokens.push_array()
                if err != nil {
                    return (Token {}, wrap_syntactic_error(d, err, pos, +1))
                }
            }
            d.struct.flags.clear(jsonflags::TAG_FLAGS)
            pos += 1
            (d.decode_buffer.prev_start, d.decode_buffer.prev_end) = (pos, pos)
            return (begin_array, nil)
        }
        ']' => {
            {
                err = d.state.tokens.pop_array()
                if err != nil {
                    return (Token {}, wrap_syntactic_error(d, err, pos, +1))
                }
            }
            pos += 1
            (d.decode_buffer.prev_start, d.decode_buffer.prev_end) = (pos, pos)
            return (end_array, nil)
        }
        _ => {
            err = jsonwire::new_invalid_character_error(d.decode_buffer.buf[pos..], "at start of value")
            return (Token {}, wrap_syntactic_error(d, err, pos, +1))
        }
    }
}

// Decoder.read_value returns the next raw JSON value, advancing the read offset.
// The value is stripped of any leading or trailing whitespace and
// contains the exact bytes of the input, which may contain invalid UTF-8
// if `allow_invalid_utf8` is specified.
// The returned value is only valid until the next Peek, Read, or Skip call and
// may not be mutated while the Decoder remains in use.
// If the decoder is currently at the end token for an object or array,
// then it reports a `SyntacticError` and the internal state remains unchanged.
// It returns `io::eof` if there are no more values.
export function (mutable d: &Decoder).read_value() -> (Value, Error) {
    let mutable flags: jsonwire::ValueFlags = 0
    return d.s.read_value(&flags)
}

export function (mutable d: &DecoderState).read_value(flags: &jsonwire::ValueFlags) -> (Value, Error) {
    let mutable err: Error = nil
    let mutable next: Kind = 0
    let mutable pos = d.decode_buffer.peek_pos
    if pos != 0 {
        if d.decode_buffer.peek_err != nil {
            let err = d.decode_buffer.peek_err
            (d.decode_buffer.peek_pos, d.decode_buffer.peek_err) = (0, nil)
            return (nil, err)
        }
        next = (d.decode_buffer.buf[pos] as Kind).normalize()
        d.decode_buffer.peek_pos = 0
    } else {
        d.decode_buffer.invalidate_previous_read()
        pos = d.decode_buffer.prev_end
        pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
        if d.decode_buffer.need_more(pos) {
            {
                (pos, err) = d.consume_whitespace(pos)
                if err != nil {
                    if err == io::err_unexpected_eof and d.state.tokens.depth() == 1 {
                        err = io::eof
                    }
                    return (nil, wrap_syntactic_error(d, err, pos, 0))
                }
            }
        }
        let mutable delim: byte = 0
        {
            let c = d.decode_buffer.buf[pos]
            if c == ':' or c == ',' {
                delim = c
                pos += 1
                pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
                if d.decode_buffer.need_more(pos) {
                    {
                        (pos, err) = d.consume_whitespace(pos)
                        if err != nil {
                            err = wrap_syntactic_error(d, err, pos, 0)
                            return (nil, d.check_delim_before_io_error(delim, err))
                        }
                    }
                }
            }
        }
        next = (d.decode_buffer.buf[pos] as Kind).normalize()
        if d.state.tokens.need_delim(next) != delim {
            return (nil, d.check_delim(delim, next))
        }
    }
    let old_abs_pos = d.decode_buffer.base_offset + (pos as int64)
    (pos, err) = d.consume_value(flags, pos, d.state.tokens.depth())
    let new_abs_pos = d.decode_buffer.base_offset + (pos as int64)
    let n = (new_abs_pos - old_abs_pos) as integer
    if err != nil {
        return (nil, wrap_syntactic_error(d, err, pos, +1))
    }
    when next is {
        'n' | 't' | 'f' => {
            err = d.state.tokens.append_literal()
        }
        '"' => {
            if d.state.tokens.last.need_object_name() {
                if not d.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
                    if not d.state.tokens.last.is_valid_namespace() {
                        err = err_invalid_namespace
                        break
                    }
                    if d.state.tokens.last.is_active_namespace() and not d.state.namespaces.last().insert_quoted(d.decode_buffer.buf[pos - n..<pos], flags.is_verbatim()) {
                        err = wrap_with_object_name(err_duplicate_name, d.decode_buffer.buf[pos - n..<pos])
                        break
                    }
                }
                d.state.names.replace_last_quoted_offset(pos - n)
            }
            err = d.state.tokens.append_string()
        }
        '0' => {
            err = d.state.tokens.append_number()
        }
        '{' => {
            {
                err = d.state.tokens.push_object()
                if err != nil {
                    break
                }
            }
            {
                err = d.state.tokens.pop_object()
                if err != nil {
                    panic("BUG: popObject should never fail immediately after pushObject: " + err.error())
                }
            }
        }
        '[' => {
            {
                err = d.state.tokens.push_array()
                if err != nil {
                    break
                }
            }
            {
                err = d.state.tokens.pop_array()
                if err != nil {
                    panic("BUG: popArray should never fail immediately after pushArray: " + err.error())
                }
            }
        }
    }
    if err != nil {
        return (nil, wrap_syntactic_error(d, err, pos - n, +1))
    }
    d.decode_buffer.prev_end = pos
    d.decode_buffer.prev_start = pos - n
    return (d.decode_buffer.buf[pos - n..<pos].clip(), nil)
}

// DecoderState.check_next_value checks whether the next value is syntactically valid,
// but does not advance the read offset.
// If last, it verifies that the stream cleanly terminates with `io::eof`.
export function (mutable d: &DecoderState).check_next_value(last: boolean) -> Error {
    d.peek_kind()
    let pos = d.decode_buffer.peek_pos
    let err = d.decode_buffer.peek_err
    (d.decode_buffer.peek_pos, d.decode_buffer.peek_err) = (0, nil)
    if err != nil {
        return err
    }
    let mutable flags: jsonwire::ValueFlags = 0
    {
        let (pos, err) = d.consume_value(&flags, pos, d.state.tokens.depth())
        if err != nil {
            return wrap_syntactic_error(d, err, pos, +1)
        } else if last {
            return d.check_eof_inner(pos)
        }
    }
    return nil
}

// DecoderState.at_eof reports whether the decoder is at EOF.
export function (mutable d: &DecoderState).at_eof() -> boolean {
    let (_, err) = d.consume_whitespace(d.decode_buffer.prev_end)
    return err == io::err_unexpected_eof
}

// DecoderState.check_eof verifies that the input has no more data.
export function (mutable d: &DecoderState).check_eof() -> Error {
    return d.check_eof_inner(d.decode_buffer.prev_end)
}

function (mutable d: &DecoderState).check_eof_inner(pos: integer) -> Error {
    {
        let (pos, err) = d.consume_whitespace(pos)
        when err is {
            nil => {
                let err = jsonwire::new_invalid_character_error(d.decode_buffer.buf[pos..], "after top-level value")
                return wrap_syntactic_error(d, err, pos, 0)
            }
            io::err_unexpected_eof => {
                return nil
            }
            _ => {
                return err
            }
        }
    }
}

// DecoderState.consume_whitespace consumes all whitespace starting at d.buf[pos:].
// It returns the new position in d.buf immediately after the last whitespace.
// If it returns nil, there is guaranteed to at least be one unread byte.
// The following pattern is common in this implementation:
// pos += jsonwire.ConsumeWhitespace(d.buf[pos:])
// if d.needMore(pos) {
// if pos, err = d.consumeWhitespace(pos); err != nil {
// return ...
// }
// }
// It is difficult to simplify this without sacrificing performance since
// consumeWhitespace must be inlined. The body of the if statement is
// executed only in rare situations where we need to fetch more data.
// Since fetching may return an error, we also need to check the error.
function (mutable d: &DecoderState).consume_whitespace(mutable pos: integer) -> (integer, Error) {
    let mutable err: Error = nil
    loop {
        pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
        if d.decode_buffer.need_more(pos) {
            let abs_pos = d.decode_buffer.base_offset + (pos as int64)
            err = d.fetch()
            pos = (abs_pos - d.decode_buffer.base_offset) as integer
            if err != nil {
                return (pos, err)
            }
            continue
        }
        return (pos, nil)
    }
}

// DecoderState.consume_value consumes a single JSON value starting at d.buf[pos:].
// It returns the new position in d.buf immediately after the value.
function (mutable d: &DecoderState).consume_value(flags: &jsonwire::ValueFlags, mutable pos: integer, depth: integer) -> (integer, Error) {
    loop {
        let mutable n: integer = 0
        let mutable err: Error = nil
        {
            let next = (d.decode_buffer.buf[pos] as Kind).normalize()
            when next is {
                'n' => {
                    {
                        n = jsonwire::consume_null(d.decode_buffer.buf[pos..])
                        if n == 0 {
                            (n, err) = jsonwire::consume_literal(d.decode_buffer.buf[pos..], "null")
                        }
                    }
                }
                'f' => {
                    {
                        n = jsonwire::consume_false(d.decode_buffer.buf[pos..])
                        if n == 0 {
                            (n, err) = jsonwire::consume_literal(d.decode_buffer.buf[pos..], "false")
                        }
                    }
                }
                't' => {
                    {
                        n = jsonwire::consume_true(d.decode_buffer.buf[pos..])
                        if n == 0 {
                            (n, err) = jsonwire::consume_literal(d.decode_buffer.buf[pos..], "true")
                        }
                    }
                }
                '"' => {
                    {
                        n = jsonwire::consume_simple_string(d.decode_buffer.buf[pos..])
                        if n == 0 {
                            return d.consume_string(flags, pos)
                        }
                    }
                }
                '0' => {
                    {
                        n = jsonwire::consume_simple_number(d.decode_buffer.buf[pos..])
                        if n == 0 or d.decode_buffer.need_more(pos + n) {
                            return d.consume_number(pos)
                        }
                    }
                }
                '{' => {
                    return d.consume_object(flags, pos, depth)
                }
                '[' => {
                    return d.consume_array(flags, pos, depth)
                }
                _ => {
                    if (d.state.tokens.last.is_object() and next == ']') or (d.state.tokens.last.is_array() and next == '}') {
                        return (pos, err_mismatch_delim)
                    }
                    return (pos, jsonwire::new_invalid_character_error(d.decode_buffer.buf[pos..], "at start of value"))
                }
            }
        }
        if err == io::err_unexpected_eof {
            let abs_pos = d.decode_buffer.base_offset + (pos as int64)
            err = d.fetch()
            pos = (abs_pos - d.decode_buffer.base_offset) as integer
            if err != nil {
                return (pos + n, err)
            }
            continue
        }
        return (pos + n, err)
    }
}

// DecoderState.consume_literal consumes a single JSON literal starting at d.buf[pos:].
// It returns the new position in d.buf immediately after the literal.
function (mutable d: &DecoderState).consume_literal(mutable pos: integer, lit: string) -> (integer, Error) {
    loop {
        let (n, mutable err) = jsonwire::consume_literal(d.decode_buffer.buf[pos..], lit)
        if err == io::err_unexpected_eof {
            let abs_pos = d.decode_buffer.base_offset + (pos as int64)
            err = d.fetch()
            pos = (abs_pos - d.decode_buffer.base_offset) as integer
            if err != nil {
                return (pos + n, err)
            }
            continue
        }
        return (pos + n, err)
    }
}

// DecoderState.consume_string consumes a single JSON string starting at d.buf[pos:].
// It returns the new position in d.buf immediately after the string.
function (mutable d: &DecoderState).consume_string(flags: &jsonwire::ValueFlags, mutable pos: integer) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable n: integer = 0
    loop {
        (n, err) = jsonwire::consume_string_resumable(flags, d.decode_buffer.buf[pos..], n, not d.struct.flags.get(jsonflags::ALLOW_INVALID_UTF8))
        if err == io::err_unexpected_eof {
            let abs_pos = d.decode_buffer.base_offset + (pos as int64)
            err = d.fetch()
            pos = (abs_pos - d.decode_buffer.base_offset) as integer
            if err != nil {
                return (pos + n, err)
            }
            continue
        }
        return (pos + n, err)
    }
}

// DecoderState.consume_number consumes a single JSON number starting at d.buf[pos:].
// It returns the new position in d.buf immediately after the number.
function (mutable d: &DecoderState).consume_number(mutable pos: integer) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable n: integer = 0
    let mutable state: jsonwire::ConsumeNumberState = 0
    loop {
        (n, state, err) = jsonwire::consume_number_resumable(d.decode_buffer.buf[pos..], n, state)
        if err == io::err_unexpected_eof or d.decode_buffer.need_more(pos + n) {
            let may_terminate = err == nil
            let abs_pos = d.decode_buffer.base_offset + (pos as int64)
            err = d.fetch()
            pos = (abs_pos - d.decode_buffer.base_offset) as integer
            if err != nil {
                if may_terminate and err == io::err_unexpected_eof {
                    return (pos + n, nil)
                }
                return (pos, err)
            }
            continue
        }
        return (pos + n, err)
    }
}

// DecoderState.consume_object consumes a single JSON object starting at d.buf[pos:].
// It returns the new position in d.buf immediately after the object.
function (mutable d: &DecoderState).consume_object(mutable flags: &jsonwire::ValueFlags, mutable pos: integer, mutable depth: integer) -> (integer, Error) {
    let mutable err: Error = nil
    let mutable n: integer = 0
    let mutable names: &ObjectNamespace = nil
    if not d.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
        d.state.namespaces.push()
        defer d.state.namespaces.pop()
        names = d.state.namespaces.last()
    }
    if pos as uint >= d.decode_buffer.buf.length() as uint or d.decode_buffer.buf[pos] != '{' {
        panic("BUG: consumeObject must be called with a buffer that starts with '{'")
    } else if depth == MAX_NESTING_DEPTH + 1 {
        return (pos, err_max_depth)
    }
    pos += 1
    pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
    if d.decode_buffer.need_more(pos) {
        {
            (pos, err) = d.consume_whitespace(pos)
            if err != nil {
                return (pos, err)
            }
        }
    }
    if d.decode_buffer.buf[pos] == '}' {
        pos += 1
        return (pos, nil)
    }
    depth += 1
    loop {
        pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
        if d.decode_buffer.need_more(pos) {
            {
                (pos, err) = d.consume_whitespace(pos)
                if err != nil {
                    return (pos, err)
                }
            }
        }
        let mutable flags2: jsonwire::ValueFlags = 0
        {
            n = jsonwire::consume_simple_string(d.decode_buffer.buf[pos..])
            if n == 0 {
                let old_abs_pos = d.decode_buffer.base_offset + (pos as int64)
                (pos, err) = d.consume_string(&flags2, pos)
                let new_abs_pos = d.decode_buffer.base_offset + (pos as int64)
                n = (new_abs_pos - old_abs_pos) as integer
                flags.join(flags2)
                if err != nil {
                    return (pos, err)
                }
            } else {
                pos += n
            }
        }
        let quoted_name = d.decode_buffer.buf[pos - n..<pos]
        if not d.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) and not names.insert_quoted(quoted_name, flags2.is_verbatim()) {
            return (pos - n, wrap_with_object_name(err_duplicate_name, quoted_name))
        }
        pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
        if d.decode_buffer.need_more(pos) {
            {
                (pos, err) = d.consume_whitespace(pos)
                if err != nil {
                    return (pos, wrap_with_object_name(err, quoted_name))
                }
            }
        }
        if d.decode_buffer.buf[pos] != ':' {
            let err = jsonwire::new_invalid_character_error(d.decode_buffer.buf[pos..], "after object name (expecting ':')")
            return (pos, wrap_with_object_name(err, quoted_name))
        }
        pos += 1
        pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
        if d.decode_buffer.need_more(pos) {
            {
                (pos, err) = d.consume_whitespace(pos)
                if err != nil {
                    return (pos, wrap_with_object_name(err, quoted_name))
                }
            }
        }
        (pos, err) = d.consume_value(flags, pos, depth)
        if err != nil {
            return (pos, wrap_with_object_name(err, quoted_name))
        }
        pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
        if d.decode_buffer.need_more(pos) {
            {
                (pos, err) = d.consume_whitespace(pos)
                if err != nil {
                    return (pos, err)
                }
            }
        }
        when d.decode_buffer.buf[pos] is {
            ',' => {
                pos += 1
                continue
            }
            '}' => {
                pos += 1
                return (pos, nil)
            }
            _ => {
                return (pos, jsonwire::new_invalid_character_error(d.decode_buffer.buf[pos..], "after object value (expecting ',' or '}')"))
            }
        }
    }
}

// DecoderState.consume_array consumes a single JSON array starting at d.buf[pos:].
// It returns the new position in d.buf immediately after the array.
function (mutable d: &DecoderState).consume_array(flags: &jsonwire::ValueFlags, mutable pos: integer, mutable depth: integer) -> (integer, Error) {
    let mutable err: Error = nil
    if pos as uint >= d.decode_buffer.buf.length() as uint or d.decode_buffer.buf[pos] != '[' {
        panic("BUG: consumeArray must be called with a buffer that starts with '['")
    } else if depth == MAX_NESTING_DEPTH + 1 {
        return (pos, err_max_depth)
    }
    pos += 1
    pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
    if d.decode_buffer.need_more(pos) {
        {
            (pos, err) = d.consume_whitespace(pos)
            if err != nil {
                return (pos, err)
            }
        }
    }
    if d.decode_buffer.buf[pos] == ']' {
        pos += 1
        return (pos, nil)
    }
    let mutable idx: int64 = 0
    depth += 1
    loop {
        pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
        if d.decode_buffer.need_more(pos) {
            {
                (pos, err) = d.consume_whitespace(pos)
                if err != nil {
                    return (pos, err)
                }
            }
        }
        (pos, err) = d.consume_value(flags, pos, depth)
        if err != nil {
            return (pos, wrap_with_array_index(err, idx))
        }
        pos += jsonwire::consume_whitespace(d.decode_buffer.buf[pos..])
        if d.decode_buffer.need_more(pos) {
            {
                (pos, err) = d.consume_whitespace(pos)
                if err != nil {
                    return (pos, err)
                }
            }
        }
        when d.decode_buffer.buf[pos] is {
            ',' => {
                pos += 1
                idx += 1
                continue
            }
            ']' => {
                pos += 1
                return (pos, nil)
            }
            _ => {
                return (pos, jsonwire::new_invalid_character_error(d.decode_buffer.buf[pos..], "after array element (expecting ',' or ']')"))
            }
        }
    }
}

// Decoder.input_offset returns the current input byte offset. It gives the location
// of the next byte immediately after the most recently returned token or value.
// The number of bytes actually read from the underlying `io::Reader` may be more
// than this offset due to internal buffering.
export function (mutable d: &Decoder).input_offset() -> int64 {
    return d.s.decode_buffer.previous_offset_end()
}

// Decoder.unread_buffer returns the data remaining in the unread buffer,
// which may contain zero or more bytes.
// This is the data already consumed from the input `io::Reader`,
// but not yet read by a `Decoder.read_token` or `Decoder.read_value` call.
// It may contain bytes that do not form valid JSON, since it has not yet
// been validated according to the JSON grammar.
// The exact amount of buffered data is an implementation detail
// of the Decoder and may change over time.
// It is the caller's responsibility to concatenate this buffer with
// the remainder of the input Reader to obtain the full sequence
// of bytes after the last read JSON token or value.
// The returned buffer must not be mutated while Decoder continues to be used.
// The buffer contents are valid until the next Peek, Read, or Skip call.
export function (mutable d: &Decoder).unread_buffer() -> [byte] {
    return d.s.decode_buffer.unread_buffer()
}

// Decoder.stack_depth returns the depth of the state machine for JSON data
// that has already been read.
// Each level on the stack represents a nested JSON object or array.
// It is incremented whenever a `begin_object` or `begin_array` token is encountered
// and decremented whenever an `end_object` or `end_array` token is encountered.
// StackDepth returns 0 when not inside any object or array.
// In particular, it returns 0 before any tokens have been read,
// after any top-level value has been read, and between values
// when decoding a stream of top-level values (e.g., NDJSON).
// StackDepth returns 1 inside a top-level object or array,
// 2 inside a nested object or array, and so on.
// For example, consider decoding the following JSON:
// {"a": [1, 2], "b": {"c": 3}}
// While decoding, StackDepth would report the following:
// - At the start, StackDepth reports 0.
// - After decoding the outer '{', StackDepth reports 1.
// - After decoding the inner '[', StackDepth reports 2.
// - After decoding the inner ']', StackDepth reports 1.
// - After decoding the outer '}', StackDepth reports 0.
export function (d: &Decoder).stack_depth() -> integer {
    return d.s.state.tokens.depth() - 1
}

// Decoder.stack_index returns information about the specified stack level.
// It must be a number between 0 and `Decoder.stack_depth`, inclusive.
// For each level, it reports the kind:
// - `KIND_INVALID` for a level of zero,
// - `KIND_BEGIN_OBJECT` for a level representing a JSON object, and
// - `KIND_BEGIN_ARRAY` for a level representing a JSON array.
// It also reports the length of that JSON object or array decoded so far.
// Each name and value in a JSON object is counted separately,
// so the effective number of members is half the length.
// A complete JSON object must have an even length.
export function (mutable d: &Decoder).stack_index(i: integer) -> (Kind, int64) {
    {
        let s = d.s.state.tokens.index(i)
        when {
            i > 0 and s.is_object() => {
                return ('{', s.length())
            }
            i > 0 and s.is_array() => {
                return ('[', s.length())
            }
            _ => {
                return (0, s.length())
            }
        }
    }
}

// Decoder.stack_pointer returns a JSON Pointer (RFC 6901) to the most recently read value.
export function (mutable d: &Decoder).stack_pointer() -> Pointer {
    return d.s.append_stack_pointer(nil, -1) as Pointer
}

export function (mutable d: &DecoderState).append_stack_pointer(b: [byte], where: integer) -> [byte] {
    d.state.names.copy_quoted_buffer(d.decode_buffer.buf)
    return d.state.append_stack_pointer(b, where)
}
