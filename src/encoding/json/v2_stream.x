// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2_stream.go
module json

import bytes
import errors
import io
import reflect
import encoding.json.jsontext
import encoding.json.v2 as jsonv2

// A Decoder reads and decodes JSON values from an input stream.
export struct Decoder {
    dec: &jsontext::Decoder,
    opts: jsonv2::Options,
    err: Error,
    had_peeked: boolean,
    had_eof: boolean,
}

// new_decoder returns a new decoder that reads from r.
// The decoder introduces its own buffering and may
// read data from r beyond the JSON values requested.
export function new_decoder(mutable r: io::Reader) -> &Decoder {
    {
        let (_, ok) = try_as<&bytes::Buffer>(r)
        if ok {
            r = Anon_v2_stream_0 { reader: r }
        }
    }
    let mutable dec = &Decoder {}
    dec.opts = default_options_v1()
    dec.dec = jsontext::new_decoder(r, dec.opts)
    return dec
}

// Decoder.use_number causes the Decoder to unmarshal a number into an
// interface value as a `Number` instead of as a float64.
export function (mutable dec: &Decoder).use_number() {
    {
        let (use_number, _) = jsonv2::get_option(dec.opts, unmarshal_any_with_raw_number)
        if not use_number {
            dec.opts = jsonv2::join_options(dec.opts, unmarshal_any_with_raw_number(true))
        }
    }
}

// Decoder.disallow_unknown_fields causes the Decoder to return an error when the destination
// is a struct and the input contains object keys which do not match any
// non-ignored, exported fields in the destination.
export function (mutable dec: &Decoder).disallow_unknown_fields() {
    {
        let (reject, _) = jsonv2::get_option(dec.opts, jsonv2::reject_unknown_members)
        if not reject {
            dec.opts = jsonv2::join_options(dec.opts, jsonv2::reject_unknown_members(true))
        }
    }
}

// Decoder.decode reads the next JSON-encoded value from its
// input and stores it in the value pointed to by v.
// See the documentation for `unmarshal` for details about
// the conversion of JSON into a Go value.
export function (mutable dec: &Decoder).decode(v: any) -> Error {
    if dec.err != nil {
        return dec.err
    }
    let (b, err) = dec.dec.read_value()
    if err != nil {
        dec.err = transform_syntactic_error(err)
        if dec.err.error() == err_unexpected_end.error() {
            dec.err = io::err_unexpected_eof
        }
        return dec.err
    }
    dec.had_peeked = false
    dec.had_eof = false
    return jsonv2::unmarshal(b, v, dec.opts)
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
export function (mutable dec: &Decoder).buffered() -> io::Reader {
    return bytes::new_reader(dec.dec.unread_buffer())
}

// An Encoder writes JSON values to an output stream.
export struct Encoder {
    w: io::Writer,
    opts: jsonv2::Options,
    err: Error,
    indent_buf: bytes::Buffer,
    indent_prefix: string,
    indent_value: string,
}

// new_encoder returns a new encoder that writes to w.
export function new_encoder(w: io::Writer) -> &Encoder {
    let mutable enc = &Encoder {}
    enc.w = w
    enc.opts = default_options_v1()
    return enc
}

// Encoder.encode writes the JSON encoding of v to the stream,
// followed by a newline character.
// See the documentation for `marshal` for details about the
// conversion of Go values to JSON.
export function (mutable enc: &Encoder).encode(v: any) -> Error {
    if enc.err != nil {
        return enc.err
    }
    let e = export_item.get_buffered_encoder(enc.opts)
    defer export_item.put_buffered_encoder(e)
    {
        let err = jsonv2::marshal_encode(e, v)
        if err != nil {
            return err
        }
    }
    let mutable b = export_item.encoder(e).encode_buffer.buf
    if enc.indent_prefix.length() + enc.indent_value.length() > 0 {
        enc.indent_buf.reset()
        {
            let err = indent(&enc.indent_buf, b, enc.indent_prefix, enc.indent_value)
            if err != nil {
                return err
            }
        }
        b = enc.indent_buf.bytes()
    }
    b = b.appending('\n')
    {
        let (_, err) = enc.w.write(b)
        if err != nil {
            enc.err = err
            return err
        }
    }
    return nil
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
    {
        let (escape, _) = jsonv2::get_option(enc.opts, jsontext::escape_for_html)
        if escape != on {
            enc.opts = jsonv2::join_options(enc.opts, jsontext::escape_for_html(on))
        }
    }
}

// RawMessage is a raw encoded JSON value.
// It implements `Marshaler` and `Unmarshaler` and can
// be used to delay JSON decoding or precompute a JSON encoding.
export alias RawMessage = jsontext::Value

// A Token holds a value of one of these types:
// - `Delim`, for the four JSON delimiters [ ] { }
// - bool, for JSON booleans
// - float64, for JSON numbers
// - `Number`, for JSON numbers
// - string, for JSON string literals
// - nil, for JSON null
export type Token = any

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
    if dec.err != nil {
        return (nil, dec.err)
    }
    let (tok, err) = dec.dec.read_token()
    if err != nil {
        if errors::is(err, io::err_unexpected_eof) and not export_item.is_io_error(err) {
            if bytes::trim(dec.dec.unread_buffer(), " \r\n\t,:").length() == 0 {
                dec.had_eof = true
                return (nil, io::eof)
            }
            return (nil, io::err_unexpected_eof)
        }
        return (nil, transform_syntactic_error(err))
    }
    dec.had_peeked = false
    dec.had_eof = false
    {
        let k = tok.kind()
        when k is {
            'n' => {
                return (nil, nil)
            }
            'f' => {
                return (false, nil)
            }
            't' => {
                return (true, nil)
            }
            '"' => {
                return (tok.string(), nil)
            }
            '0' => {
                {
                    let (use_number, _) = jsonv2::get_option(dec.opts, unmarshal_any_with_raw_number)
                    if use_number {
                        return (tok.string() as Number, nil)
                    }
                }
                let (v, err) = tok.float()
                if err != nil {
                    return (nil, &UnmarshalTypeError { value: "number " + tok.string(), type: reflect::type_for<float>(), offset: dec.input_offset() })
                }
                return (v, nil)
            }
            '{' | '}' | '[' | ']' => {
                return (k as Delim, nil)
            }
            _ => {
                panic("unreachable")
            }
        }
    }
}

// Decoder.more reports whether there is another element in the
// current array or object being parsed.
export function (mutable dec: &Decoder).more() -> boolean {
    dec.had_peeked = true
    let k = dec.dec.peek_kind()
    if k == 0 {
        if dec.err == nil {
            let (_, mutable err) = dec.dec.read_token()
            if err == nil {
                err = errors::new("json: successful read after failed peek")
            }
            dec.err = transform_syntactic_error(err)
        }
        return dec.err != io::eof
    }
    return k != ']' and k != '}'
}

// Decoder.input_offset returns the input stream byte offset of the current decoder position.
// The offset gives the location of the end of the most recently returned token
// and the beginning of the next token.
export function (mutable dec: &Decoder).input_offset() -> int64 {
    let mutable offset = dec.dec.input_offset()
    if dec.had_peeked or dec.had_eof {
        let unread_buffer = dec.dec.unread_buffer()
        let trailing_tokens = bytes::trim_left(unread_buffer, " \n\r\t")
        if trailing_tokens.length() > 0 {
            let leading_whitespace = unread_buffer.length() - trailing_tokens.length()
            offset += leading_whitespace as int64
            if dec.had_eof and (trailing_tokens[0] == ',' or trailing_tokens[0] == ':') {
                offset += 1
            }
        }
    }
    return offset
}

struct Anon_v2_stream_0 {
    export reader: io::Reader,
}

export function (self_recv: Anon_v2_stream_0).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}
