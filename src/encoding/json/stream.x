// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/stream.go
module json

import bytes
import errors
import io

// A Decoder reads and decodes JSON values from an input stream.
export struct Decoder {
    r: io::Reader,
    buf: [byte],
    d: DecodeState,
    scanp: integer,
    scanned: int64,
    scan: Scanner,
    err: Error,
    token_state: integer,
    token_stack: [integer],
}

// new_decoder returns a new decoder that reads from r.
// The decoder introduces its own buffering and may
// read data from r beyond the JSON values requested.
export function new_decoder(r: io::Reader) -> &Decoder {
    return &Decoder { r: r }
}

// Decoder.use_number causes the Decoder to unmarshal a number into an
// interface value as a [Number] instead of as a float64.
export function (mutable dec: &Decoder).use_number() {
    dec.d.use_number = true
}

// Decoder.disallow_unknown_fields causes the Decoder to return an error when the destination
// is a struct and the input contains object keys which do not match any
// non-ignored, exported fields in the destination.
export function (mutable dec: &Decoder).disallow_unknown_fields() {
    dec.d.disallow_unknown_fields = true
}

// Decoder.decode reads the next JSON-encoded value from its
// input and stores it in the value pointed to by v.
// See the documentation for [Unmarshal] for details about
// the conversion of JSON into a Go value.
export function (mutable dec: &Decoder).decode(v: any) -> Error {
    if dec.err != nil {
        return dec.err
    }
    {
        let err = dec.token_prepare_for_decode()
        if err != nil {
            return err
        }
    }
    if not dec.token_value_allowed() {
        return &SyntaxError { msg: "not at beginning of value", offset: dec.input_offset() }
    }
    let (n, mutable err) = dec.read_value()
    if err != nil {
        return err
    }
    dec.d.init(dec.buf[dec.scanp..<dec.scanp + n])
    dec.scanp += n
    err = dec.d.unmarshal(v)
    dec.token_value_end()
    return err
}

// Decoder.buffered returns a reader of the data remaining in the unread buffer,
// which may contain zero or more bytes.
// This is the data already consumed from the input `io::Reader`,
// but not yet read by a `Decoder.decode` or `Decoder.token` call.
// It may contain bytes that do not form valid JSON as it has not yet
// been validated according to the JSON grammar.
// The exact amount of buffered data is an implementation detail
// of the Decoder and may change over time.
// It is the caller's responsibility to concatenate this buffer with
// the remainder of the input Reader to obtain the full sequence
// of bytes after the last decoded JSON value.
// The reader is valid until the next call to `Decoder.decode` or `Decoder.token`.
export function (dec: &Decoder).buffered() -> io::Reader {
    return bytes::new_reader(dec.buf[dec.scanp..])
}

// Decoder.read_value reads a JSON value into dec.buf.
// It returns the length of the encoding.
function (mutable dec: &Decoder).read_value() -> (integer, Error) {
    dec.scan.reset()
    let mutable scanp = dec.scanp
    let mutable err: Error = nil
    label 'input:
    while scanp >= 0 {
        while scanp < dec.buf.length() {
            let c = dec.buf[scanp]
            dec.scan.bytes += 1
            when dec.scan.step(&dec.scan, c) is {
                scan_end => {
                    dec.scan.bytes -= 1
                    break 'input
                }
                scan_end_object | scan_end_array => {
                    if state_end_value(&dec.scan, ' ') == scan_end {
                        scanp += 1
                        break 'input
                    }
                }
                scan_error => {
                    dec.err = dec.scan.err
                    return (0, dec.scan.err)
                }
            }
            scanp += 1
        }
        if err != nil {
            if err == io::eof {
                if dec.scan.step(&dec.scan, ' ') == scan_end {
                    break 'input
                }
                if non_space(dec.buf) {
                    err = io::err_unexpected_eof
                }
            }
            dec.err = err
            return (0, err)
        }
        let n = scanp - dec.scanp
        err = dec.refill()
        scanp = dec.scanp + n
    }
    return (scanp - dec.scanp, nil)
}

function (mutable dec: &Decoder).refill() -> Error {
    if dec.scanp > 0 {
        dec.scanned += dec.scanp as int64
        let n = dec.buf.copy_from(dec.buf[dec.scanp..])
        dec.buf = dec.buf[..<n]
        dec.scanp = 0
    }
    // Grow buffer if not large enough.
    const MIN_READ = 512
    if dec.buf.capacity() - dec.buf.length() < MIN_READ {
        let new_buf = ([byte])::with_length_and_capacity(dec.buf.length(), 2 * dec.buf.capacity() + MIN_READ)
        new_buf.copy_from(dec.buf)
        dec.buf = new_buf
    }
    let (n, err) = dec.r.read(dec.buf[dec.buf.length()..<dec.buf.capacity()])
    dec.buf = dec.buf[0..<dec.buf.length() + n]
    return err
}

function non_space(b: [byte]) -> boolean {
    for c in b {
        if not is_space(c) {
            return true
        }
    }
    return false
}

// An Encoder writes JSON values to an output stream.
export struct Encoder {
    w: io::Writer,
    err: Error,
    escape_html: boolean,
    indent_buf: [byte],
    indent_prefix: string,
    indent_value: string,
}

// new_encoder returns a new encoder that writes to w.
export function new_encoder(w: io::Writer) -> &Encoder {
    return &Encoder { w: w, escape_html: true }
}

// Encoder.encode writes the JSON encoding of v to the stream,
// with insignificant space characters elided,
// followed by a newline character.
// See the documentation for [Marshal] for details about the
// conversion of Go values to JSON.
export function (mutable enc: &Encoder).encode(v: any) -> Error {
    if enc.err != nil {
        return enc.err
    }
    let e = new_encode_state()
    defer encode_state_pool.put(e)
    let mutable err = e.marshal(v, EncOpts { escape_html: enc.escape_html })
    if err != nil {
        return err
    }
    e.write_byte('\n')
    let mutable b = e.bytes()
    if enc.indent_prefix != "" or enc.indent_value != "" {
        (enc.indent_buf, err) = append_indent(enc.indent_buf[..<0], b, enc.indent_prefix, enc.indent_value)
        if err != nil {
            return err
        }
        b = enc.indent_buf
    }
    {
        (_, err) = enc.w.write(b)
        if err != nil {
            enc.err = err
        }
    }
    return err
}

// Encoder.set_indent instructs the encoder to format each subsequent encoded
// value as if indented by the package-level function Indent(dst, src, prefix, indent).
// Calling SetIndent("", "") disables indentation.
export function (mutable enc: &Encoder).set_indent(prefix: string, indent: string) {
    enc.indent_prefix = prefix
    enc.indent_value = indent
}

// Encoder.set_escape_html specifies whether problematic HTML characters
// should be escaped inside JSON quoted strings.
// The default behavior is to escape &, <, and > to \u0026, \u003c, and \u003e
// to avoid certain safety problems that can arise when embedding JSON in HTML.
// In non-HTML settings where the escaping interferes with the readability
// of the output, SetEscapeHTML(false) disables this behavior.
export function (mutable enc: &Encoder).set_escape_html(on: boolean) {
    enc.escape_html = on
}

// RawMessage is a raw encoded JSON value.
// It implements [Marshaler] and [Unmarshaler] and can
// be used to delay JSON decoding or precompute a JSON encoding.
export type RawMessage = [byte]

// RawMessage.marshal_json returns m as the JSON encoding of m.
export function (m: RawMessage).marshal_json() -> ([byte], Error) {
    if m == nil {
        return ("null" as [byte], nil)
    }
    return (m, nil)
}

// RawMessage.unmarshal_json sets *m to a copy of data.
export function (mutable m: &RawMessage).unmarshal_json(data: [byte]) -> Error {
    if m == nil {
        return errors::new("json.RawMessage: UnmarshalJSON on nil pointer")
    }
    *m = (*m)[0..<0].extend(data)
    return nil
}

// A Token holds a value of one of these types:
// - `Delim`, for the four JSON delimiters [ ] { }
// - bool, for JSON booleans
// - float64, for JSON numbers
// - [Number], for JSON numbers
// - string, for JSON string literals
// - nil, for JSON null
export type Token = any

const TOKEN_TOP_VALUE = 0

const TOKEN_ARRAY_START = 1

const TOKEN_ARRAY_VALUE = 2

const TOKEN_ARRAY_COMMA = 3

const TOKEN_OBJECT_START = 4

const TOKEN_OBJECT_KEY = 5

const TOKEN_OBJECT_COLON = 6

const TOKEN_OBJECT_VALUE = 7

const TOKEN_OBJECT_COMMA = 8

// advance tokenstate from a separator state to a value state
function (mutable dec: &Decoder).token_prepare_for_decode() -> Error {
    when dec.token_state is {
        TOKEN_ARRAY_COMMA => {
            let (c, err) = dec.peek()
            if err != nil {
                return err
            }
            if c != ',' {
                return &SyntaxError { "expected comma after array element", dec.input_offset() }
            }
            dec.scanp += 1
            dec.token_state = TOKEN_ARRAY_VALUE
        }
        TOKEN_OBJECT_COLON => {
            let (c, err) = dec.peek()
            if err != nil {
                return err
            }
            if c != ':' {
                return &SyntaxError { "expected colon after object key", dec.input_offset() }
            }
            dec.scanp += 1
            dec.token_state = TOKEN_OBJECT_VALUE
        }
    }
    return nil
}

function (dec: &Decoder).token_value_allowed() -> boolean {
    when dec.token_state is {
        TOKEN_TOP_VALUE | TOKEN_ARRAY_START | TOKEN_ARRAY_VALUE | TOKEN_OBJECT_VALUE => {
            return true
        }
    }
    return false
}

function (mutable dec: &Decoder).token_value_end() {
    when dec.token_state is {
        TOKEN_ARRAY_START | TOKEN_ARRAY_VALUE => {
            dec.token_state = TOKEN_ARRAY_COMMA
        }
        TOKEN_OBJECT_VALUE => {
            dec.token_state = TOKEN_OBJECT_COMMA
        }
    }
}

// A Delim is a JSON array or object delimiter, one of [ ] { or }.
export type Delim = character

export function (d: Delim).string() -> string {
    return d as string
}

// Decoder.token returns the next JSON token in the input stream.
// At the end of the input stream, Token returns nil, `io::eof`.
// Token guarantees that the delimiters [ ] { } it returns are
// properly nested and matched: if Token encounters an unexpected
// delimiter in the input, it will return an error.
// The input stream consists of basic JSON values—bool, string,
// number, and null—along with delimiters [ ] { } of type `Delim`
// to mark the start and end of arrays and objects.
// Commas and colons are elided.
export function (mutable dec: &Decoder).token() -> (Token, Error) {
    loop {
        let (c, err) = dec.peek()
        if err != nil {
            return (nil, err)
        }
        when c is {
            '[' => {
                if not dec.token_value_allowed() {
                    return dec.token_error(c)
                }
                dec.scanp += 1
                dec.token_stack = dec.token_stack.appending(dec.token_state)
                dec.token_state = TOKEN_ARRAY_START
                return ('[' as Delim, nil)
            }
            ']' => {
                if dec.token_state != TOKEN_ARRAY_START and dec.token_state != TOKEN_ARRAY_COMMA {
                    return dec.token_error(c)
                }
                dec.scanp += 1
                dec.token_state = dec.token_stack[dec.token_stack.length() - 1]
                dec.token_stack = dec.token_stack[..<dec.token_stack.length() - 1]
                dec.token_value_end()
                return (']' as Delim, nil)
            }
            '{' => {
                if not dec.token_value_allowed() {
                    return dec.token_error(c)
                }
                dec.scanp += 1
                dec.token_stack = dec.token_stack.appending(dec.token_state)
                dec.token_state = TOKEN_OBJECT_START
                return ('{' as Delim, nil)
            }
            '}' => {
                if dec.token_state != TOKEN_OBJECT_START and dec.token_state != TOKEN_OBJECT_COMMA {
                    return dec.token_error(c)
                }
                dec.scanp += 1
                dec.token_state = dec.token_stack[dec.token_stack.length() - 1]
                dec.token_stack = dec.token_stack[..<dec.token_stack.length() - 1]
                dec.token_value_end()
                return ('}' as Delim, nil)
            }
            ':' => {
                if dec.token_state != TOKEN_OBJECT_COLON {
                    return dec.token_error(c)
                }
                dec.scanp += 1
                dec.token_state = TOKEN_OBJECT_VALUE
                continue
            }
            ',' => {
                if dec.token_state == TOKEN_ARRAY_COMMA {
                    dec.scanp += 1
                    dec.token_state = TOKEN_ARRAY_VALUE
                    continue
                }
                if dec.token_state == TOKEN_OBJECT_COMMA {
                    dec.scanp += 1
                    dec.token_state = TOKEN_OBJECT_KEY
                    continue
                }
                return dec.token_error(c)
            }
            '"' => {
                if dec.token_state == TOKEN_OBJECT_START or dec.token_state == TOKEN_OBJECT_KEY {
                    let mutable x: string = ""
                    let old = dec.token_state
                    dec.token_state = TOKEN_TOP_VALUE
                    let err = dec.decode(&x)
                    dec.token_state = old
                    if err != nil {
                        return (nil, err)
                    }
                    dec.token_state = TOKEN_OBJECT_COLON
                    return (x, nil)
                }
                {
                    if not dec.token_value_allowed() {
                        return dec.token_error(c)
                    }
                    let mutable x: any = nil
                    {
                        let err = dec.decode(&x)
                        if err != nil {
                            return (nil, err)
                        }
                    }
                    return (x, nil)
                }
            }
            _ => {
                if not dec.token_value_allowed() {
                    return dec.token_error(c)
                }
                let mutable x: any = nil
                {
                    let err = dec.decode(&x)
                    if err != nil {
                        return (nil, err)
                    }
                }
                return (x, nil)
            }
        }
    }
}

function (mutable dec: &Decoder).token_error(c: byte) -> (Token, Error) {
    let mutable context: string = ""
    when dec.token_state is {
        TOKEN_TOP_VALUE => {
            context = " looking for beginning of value"
        }
        TOKEN_ARRAY_START | TOKEN_ARRAY_VALUE | TOKEN_OBJECT_VALUE => {
            context = " looking for beginning of value"
        }
        TOKEN_ARRAY_COMMA => {
            context = " after array element"
        }
        TOKEN_OBJECT_KEY => {
            context = " looking for beginning of object key string"
        }
        TOKEN_OBJECT_COLON => {
            context = " after object key"
        }
        TOKEN_OBJECT_COMMA => {
            context = " after object key:value pair"
        }
    }
    return (nil, &SyntaxError { "invalid character " + quote_char(c) + context, dec.input_offset() })
}

// Decoder.more reports whether there is another element in the
// current array or object being parsed.
export function (mutable dec: &Decoder).more() -> boolean {
    let (c, err) = dec.peek()
    return err == nil and c != ']' and c != '}'
}

function (mutable dec: &Decoder).peek() -> (byte, Error) {
    let mutable err: Error = nil
    loop {
        {
            let mutable i = dec.scanp
            while i < dec.buf.length() {
                let c = dec.buf[i]
                if is_space(c) {
                    i += 1
                    continue
                }
                dec.scanp = i
                return (c, nil)
                i += 1
            }
        }
        if err != nil {
            return (0, err)
        }
        err = dec.refill()
    }
}

// Decoder.input_offset returns the input stream byte offset of the current decoder position.
// The offset gives the location of the end of the most recently returned token
// and the beginning of the next token.
export function (dec: &Decoder).input_offset() -> int64 {
    return dec.scanned + (dec.scanp as int64)
}
