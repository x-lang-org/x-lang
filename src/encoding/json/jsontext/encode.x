// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/jsontext/encode.go
module jsontext

import bytes
import io
import math.bits
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts
import encoding.json.internal.jsonwire
import encoding.json.internal as internal_pkg

// Encoder is a streaming encoder to raw JSON tokens and values.
// It is used to write a stream of top-level JSON values,
// each terminated with a newline character.
// `Encoder.write_token` and `Encoder.write_value` calls may be interleaved.
// For example, the following JSON value:
// {"name":"value","array":[null,false,true,3.14159],"object":{"k":"v"}}
// can be composed with the following calls (ignoring errors for brevity):
// e.WriteToken(BeginObject)        // {
// e.WriteToken(String("name"))     // "name"
// e.WriteToken(String("value"))    // "value"
// e.WriteValue(Value(`"array"`))   // "array"
// e.WriteToken(BeginArray)         // [
// e.WriteToken(Null)               // null
// e.WriteToken(False)              // false
// e.WriteValue(Value("true"))      // true
// e.WriteToken(Float(3.14159))     // 3.14159
// e.WriteToken(EndArray)           // ]
// e.WriteValue(Value(`"object"`))  // "object"
// e.WriteValue(Value(`{"k":"v"}`)) // {"k":"v"}
// e.WriteToken(EndObject)          // }
// The above is one of many possible sequences of calls and
// may not represent the most sensible method to call for any given token/value.
// For example, it is probably more common to call `Encoder.write_token` with a string
// for object names.
export struct Encoder {
    s: EncoderState,
}

// EncoderState is the low-level state of Encoder.
// It has exported fields and methods for use by the "json" package.
struct EncoderState {
    export state: State,
    export encode_buffer: EncodeBuffer,
    export struct: jsonopts::Struct,
    export seen_pointers: {any: struct {}},
}

export function (self_recv: &EncoderState).initialize_multiline() {
    self_recv.struct.initialize_multiline()
}

export function (self_recv: &EncoderState).json_options(p_0: internal_pkg::NotForPublicUse) {
    self_recv.struct.json_options(p_0)
}

export function (self_recv: &EncoderState).join(srcs: jsonopts::Options...) {
    self_recv.struct.join(srcs...)
}

function (self_recv: &EncoderState).need_object_value() -> boolean {
    return self_recv.state.need_object_value()
}

function (self_recv: &EncoderState).offset_at(pos: integer) -> int64 {
    return self_recv.encode_buffer.offset_at(pos)
}

function (self_recv: &EncoderState).previous_offset_end() -> int64 {
    return self_recv.encode_buffer.previous_offset_end()
}

function (self_recv: &EncoderState).unflushed_buffer() -> [byte] {
    return self_recv.encode_buffer.unflushed_buffer()
}

// EncodeBuffer is a buffer split into 2 segments:
// - buf[0:buf.length()]        // written (but unflushed) portion of the buffer
// - buf[buf.length():buf.capacity()] // unused portion of the buffer
struct EncodeBuffer {
    export buf: [byte],
    base_offset: int64,
    wr: io::Writer,
    max_value: integer,
    avail_buffer: [byte],
    buf_stats: BufferStatistics,
}

// new_encoder constructs a new streaming encoder writing to w
// configured with the provided options.
// It flushes the internal buffer when the buffer is sufficiently full or
// when a top-level value has been written.
// If w is a `bytes::Buffer`, then the encoder appends directly into the buffer
// without copying the contents from an intermediate buffer.
export function new_encoder(w: io::Writer, opts: [Options]...) -> &Encoder {
    let mutable e = &Encoder {}
    e.reset(w, opts...)
    return e
}

// Encoder.reset resets an encoder such that it is writing afresh to w and
// configured with the provided options. Reset must not be called on
// an Encoder passed to the [encoding/json/v2.MarshalerTo.MarshalJSONTo] method
// or the [encoding/json/v2.MarshalToFunc] function.
export function (mutable e: &Encoder).reset(w: io::Writer, opts: [Options]...) {
    when {
        e == nil => {
            panic("jsontext: invalid nil Encoder")
        }
        w == nil => {
            panic("jsontext: invalid nil io.Writer")
        }
        e.s.struct.flags.get(jsonflags::WITHIN_ARSHAL_CALL) => {
            panic("jsontext: cannot reset Encoder passed to json.MarshalerTo")
        }
    }
    let mutable b = e.s.encode_buffer.buf[..<0]
    {
        let (_, ok) = try_as<&bytes::Buffer>(e.s.encode_buffer.wr)
        if ok {
            b = nil
        }
    }
    e.s.reset(b, w, opts...)
}

function (mutable e: &EncoderState).reset(b: [byte], w: io::Writer, opts: [Options]...) {
    e.state.reset()
    e.encode_buffer = EncodeBuffer { buf: b, wr: w, avail_buffer: e.encode_buffer.avail_buffer, buf_stats: e.encode_buffer.buf_stats }
    {
        let (mutable bb, ok) = try_as<&bytes::Buffer>(w)
        if ok and bb != nil {
            e.encode_buffer.buf = bb.available_buffer()
        }
    }
    let mutable opts2 = jsonopts::Struct {}
    opts2.join(opts...)
    e.struct = opts2
    if e.struct.flags.get(jsonflags::MULTILINE) {
        e.struct.initialize_multiline()
    }
}

// Encoder.options returns the options used to construct the encoder and
// may additionally contain semantic options passed to a
// [encoding/json/v2.MarshalEncode] call.
// If operating within
// a [encoding/json/v2.MarshalerTo.MarshalJSONTo] method call or
// a [encoding/json/v2.MarshalToFunc] function call,
// then the returned options are only valid within the call.
export function (mutable e: &Encoder).options() -> Options {
    return &e.s.struct
}

function (mutable e: &EncoderState).options() -> &jsonopts::Struct {
    return &e.struct
}

// EncoderState.need_flush determines whether to flush at this point.
export function (e: &EncoderState).need_flush() -> boolean {
    return e.encode_buffer.wr != nil and (e.state.tokens.depth() == 1 or e.encode_buffer.buf.length() > 3 * e.encode_buffer.buf.capacity() / 4)
}

// EncoderState.flush flushes the buffer to the underlying io.Writer.
// It may append a trailing newline after the top-level value.
export function (mutable e: &EncoderState).flush() -> Error {
    if e.encode_buffer.wr == nil or e.avoid_flush() {
        return nil
    }
    if e.state.tokens.depth() == 1 and not e.struct.flags.get(jsonflags::OMIT_TOP_LEVEL_NEWLINE) {
        e.encode_buffer.buf = e.encode_buffer.buf.appending('\n')
    }
    e.state.names.copy_quoted_buffer(e.encode_buffer.buf)
    {
        let (mutable bb, ok) = try_as<&bytes::Buffer>(e.encode_buffer.wr)
        if ok {
            let (n, _) = bb.write(e.encode_buffer.buf)
            e.encode_buffer.base_offset += n as int64
            {
                let avail = bb.available()
                if avail < bb.len() / 4 {
                    bb.grow(avail + 1)
                }
            }
            e.encode_buffer.buf = bb.available_buffer()
            return nil
        }
    }
    let (n, err) = e.encode_buffer.wr.write(e.encode_buffer.buf)
    e.encode_buffer.base_offset += n as int64
    if err != nil {
        if n > 0 {
            e.encode_buffer.buf = e.encode_buffer.buf[..<e.encode_buffer.buf.copy_from(e.encode_buffer.buf[n..])]
        }
        return &IoError { action: "write", err: err }
    }
    e.encode_buffer.buf = e.encode_buffer.buf[..<0]
    // Check whether to grow the buffer.
    // Note that e.Buf.capacity() may already exceed maxBufferSize since
    // an append elsewhere already grew it to store a large token.
    const MAX_BUFFER_SIZE = 4 << 10
    const GROWTH_SIZE_FACTOR = 2
    const GROWTH_RATE_FACTOR = 2
    let mutable grow = e.encode_buffer.buf.capacity() <= MAX_BUFFER_SIZE / GROWTH_SIZE_FACTOR
    grow = grow and e.encode_buffer.buf.capacity() as int64 < e.encode_buffer.previous_offset_end() / GROWTH_RATE_FACTOR
    if grow {
        e.encode_buffer.buf = ([byte])::with_capacity(e.encode_buffer.buf.capacity() * GROWTH_SIZE_FACTOR)
    }
    return nil
}

function (e: &EncodeBuffer).offset_at(pos: integer) -> int64 {
    return e.base_offset + (pos as int64)
}

function (e: &EncodeBuffer).previous_offset_end() -> int64 {
    return e.base_offset + (e.buf.length() as int64)
}

function (e: &EncodeBuffer).unflushed_buffer() -> [byte] {
    return e.buf
}

// EncoderState.avoid_flush indicates whether to avoid flushing to ensure there is always
// enough in the buffer to unwrite the last object member if it were empty.
function (e: &EncoderState).avoid_flush() -> boolean {
    when {
        e.state.tokens.last.length() == 0 => {
            return true
        }
        e.state.tokens.last.need_object_value() => {
            return true
        }
        e.state.tokens.last.need_object_name() and e.encode_buffer.buf.length() >= 2 => {
            when e.encode_buffer.buf[e.encode_buffer.buf.length() - 2..] as string is {
                "ll" | "\"\"" | "{}" | "[]" => {
                    return true
                }
            }
        }
    }
    return false
}

// EncoderState.unwrite_empty_object_member unwrites the last object member if it is empty
// and reports whether it performed an unwrite operation.
export function (mutable e: &EncoderState).unwrite_empty_object_member(prev_name: &string) -> boolean {
    {
        let last = e.state.tokens.last
        if not last.is_object() or not last.need_object_name() or last.length() == 0 {
            panic("BUG: must be called on an object after writing a value")
        }
    }
    let mutable b = e.encode_buffer.unflushed_buffer()
    let mutable n: integer = 0
    if b.length() >= 3 {
        when b[b.length() - 2..] as string is {
            "ll" => {
                n = "null".length()
            }
            "\"\"" => {
                if b[b.length() - 3] == '\\' {
                    return false
                }
                n = "\"\"".length()
            }
            "{}" => {
                n = "{}".length()
            }
            "[]" => {
                n = "[]".length()
            }
        }
    }
    if n == 0 {
        return false
    }
    b = b[..<b.length() - n]
    b = jsonwire::trim_suffix_whitespace(b)
    b = jsonwire::trim_suffix_byte(b, ':')
    b = jsonwire::trim_suffix_string(b)
    b = jsonwire::trim_suffix_whitespace(b)
    b = jsonwire::trim_suffix_byte(b, ',')
    e.encode_buffer.buf = b
    e.state.tokens.last.decrement()
    e.state.tokens.last.decrement()
    if not e.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
        if e.state.tokens.last.is_active_namespace() {
            e.state.namespaces.last().remove_last()
        }
    }
    e.state.names.clear_last()
    if prev_name != nil {
        e.state.names.copy_quoted_buffer(e.encode_buffer.buf)
        e.state.names.replace_last_unquoted_name(*prev_name)
    }
    return true
}

// EncoderState.unwrite_only_object_member_name unwrites the only object member name
// and returns the unquoted name.
export function (mutable e: &EncoderState).unwrite_only_object_member_name() -> string {
    {
        let last = e.state.tokens.last
        if not last.is_object() or last.length() != 1 {
            panic("BUG: must be called on an object after writing first name")
        }
    }
    let b = jsonwire::trim_suffix_string(e.encode_buffer.buf)
    let is_verbatim = bytes::index_byte(e.encode_buffer.buf[b.length()..], '\\') < 0
    let name = jsonwire::unquote_may_copy(e.encode_buffer.buf[b.length()..], is_verbatim) as string
    e.encode_buffer.buf = jsonwire::trim_suffix_whitespace(b)
    e.state.tokens.last.decrement()
    if not e.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
        if e.state.tokens.last.is_active_namespace() {
            e.state.namespaces.last().remove_last()
        }
    }
    e.state.names.clear_last()
    return name
}

// Encoder.write_token writes the next token and advances the internal write offset.
// The provided token kind must be consistent with the JSON grammar.
// For example, it is an error to provide a number when the encoder
// is expecting an object name (which is always a string), or
// to provide an end object delimiter when the encoder is finishing an array.
// If the provided token is invalid, then WriteToken reports a `SyntacticError` and
// the internal state remains unchanged. The offset reported
// in `SyntacticError` will be the `Encoder.output_offset` plus any delimiter
// or whitespace characters that would have preceded the provided token.
export function (mutable e: &Encoder).write_token(t: Token) -> Error {
    return e.s.write_token(t)
}

export function (mutable e: &EncoderState).write_token(t: Token) -> Error {
    let k = t.kind()
    let mutable b = e.encode_buffer.buf
    b = e.state.tokens.may_append_delim(b, k)
    if e.struct.flags.get(jsonflags::ANY_WHITESPACE) {
        b = e.append_whitespace(b, k)
    }
    let pos = b.length()
    let mutable err: Error = nil
    when k is {
        'n' => {
            b = b.extend("null")
            err = e.state.tokens.append_literal()
        }
        'f' => {
            b = b.extend("false")
            err = e.state.tokens.append_literal()
        }
        't' => {
            b = b.extend("true")
            err = e.state.tokens.append_literal()
        }
        '"' => {
            {
                (b, err) = t.append_string(b, &e.struct.flags)
                if err != nil {
                    break
                }
            }
            if e.state.tokens.last.need_object_name() {
                if not e.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
                    if not e.state.tokens.last.is_valid_namespace() {
                        err = err_invalid_namespace
                        break
                    }
                    if e.state.tokens.last.is_active_namespace() and not e.state.namespaces.last().insert_quoted(b[pos..], false) {
                        err = wrap_with_object_name(err_duplicate_name, b[pos..])
                        break
                    }
                }
                e.state.names.replace_last_quoted_offset(pos)
            }
            err = e.state.tokens.append_string()
        }
        '0' => {
            {
                (b, err) = t.append_number(b, &e.struct.flags)
                if err != nil {
                    break
                }
            }
            err = e.state.tokens.append_number()
        }
        '{' => {
            b = b.appending('{')
            {
                err = e.state.tokens.push_object()
                if err != nil {
                    break
                }
            }
            e.state.names.push()
            if not e.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
                e.state.namespaces.push()
            }
            e.struct.flags.clear(jsonflags::TAG_FLAGS)
        }
        '}' => {
            b = b.appending('}')
            {
                err = e.state.tokens.pop_object()
                if err != nil {
                    break
                }
            }
            e.state.names.pop()
            if not e.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
                e.state.namespaces.pop()
            }
        }
        '[' => {
            b = b.appending('[')
            err = e.state.tokens.push_array()
            e.struct.flags.clear(jsonflags::TAG_FLAGS)
        }
        ']' => {
            b = b.appending(']')
            err = e.state.tokens.pop_array()
        }
        _ => {
            err = err_invalid_token
        }
    }
    if err != nil {
        return wrap_syntactic_error(e, err, pos, +1)
    }
    e.encode_buffer.buf = b
    if e.need_flush() {
        return e.flush()
    }
    return nil
}

// EncoderState.append_raw appends either a raw string (without double quotes) or number.
// Specify safeASCII if the string output is guaranteed to be ASCII
// without any characters (including '<', '>', and '&') that need escaping,
// otherwise this will validate whether the string needs escaping.
// The appended bytes for a JSON number must be valid.
// This is a specialized implementation of Encoder.WriteValue
// that allows appending directly into the buffer.
// It is only called from marshal logic in the "json" package.
export function (mutable e: &EncoderState).append_raw(k: Kind, safe_ascii: boolean, append_fn: ([byte]) -> ([byte], Error)) -> Error {
    let mutable b = e.encode_buffer.buf
    b = e.state.tokens.may_append_delim(b, k)
    if e.struct.flags.get(jsonflags::ANY_WHITESPACE) {
        b = e.append_whitespace(b, k)
    }
    let pos = b.length()
    let mutable err: Error = nil
    when k is {
        '"' => {
            b = b.appending('"')
            {
                (b, err) = append_fn(b)
                if err != nil {
                    return err
                }
            }
            b = b.appending('"')
            let is_verbatim = safe_ascii or not jsonwire::need_escape(b[pos + "\"".length()..<b.length() - "\"".length()])
            if not is_verbatim {
                let mutable err: Error = nil
                let b2 = e.encode_buffer.avail_buffer.extend(b[pos + "\"".length()..<b.length() - "\"".length()])
                (b, err) = jsonwire::append_quote(b[..<pos], b2, &e.struct.flags)
                e.encode_buffer.avail_buffer = b2[..<0]
                if err != nil {
                    return wrap_syntactic_error(e, err, pos, +1)
                }
            }
            if e.state.tokens.last.need_object_name() {
                if not e.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
                    if not e.state.tokens.last.is_valid_namespace() {
                        return wrap_syntactic_error(e, err_invalid_namespace, pos, +1)
                    }
                    if e.state.tokens.last.is_active_namespace() and not e.state.namespaces.last().insert_quoted(b[pos..], is_verbatim) {
                        err = wrap_with_object_name(err_duplicate_name, b[pos..])
                        return wrap_syntactic_error(e, err, pos, +1)
                    }
                }
                e.state.names.replace_last_quoted_offset(pos)
            }
            {
                let err = e.state.tokens.append_string()
                if err != nil {
                    return wrap_syntactic_error(e, err, pos, +1)
                }
            }
        }
        '0' => {
            {
                (b, err) = append_fn(b)
                if err != nil {
                    return err
                }
            }
            {
                let err = e.state.tokens.append_number()
                if err != nil {
                    return wrap_syntactic_error(e, err, pos, +1)
                }
            }
        }
        _ => {
            panic("BUG: invalid kind")
        }
    }
    e.encode_buffer.buf = b
    if e.need_flush() {
        return e.flush()
    }
    return nil
}

// Encoder.write_value writes the next raw value and advances the internal write offset.
// The Encoder does not simply copy the provided value verbatim, but
// parses it to ensure that it is syntactically valid and reformats it
// according to how the Encoder is configured to format whitespace and strings.
// If `allow_invalid_utf8` is specified, then any invalid UTF-8 is mangled
// as the Unicode replacement character, U+FFFD.
// The provided value kind must be consistent with the JSON grammar
// (see examples on `Encoder.write_token`). If the provided value is invalid,
// then WriteValue reports a `SyntacticError` and the internal state remains unchanged.
// The offset reported in `SyntacticError` will be the `Encoder.output_offset`
// plus the offset into v of any encountered syntax error.
export function (mutable e: &Encoder).write_value(v: Value) -> Error {
    return e.s.write_value(v)
}

export function (mutable e: &EncoderState).write_value(v: Value) -> Error {
    e.encode_buffer.max_value |= v.length()
    let k = v.kind()
    let mutable b = e.encode_buffer.buf
    b = e.state.tokens.may_append_delim(b, k)
    if e.struct.flags.get(jsonflags::ANY_WHITESPACE) {
        b = e.append_whitespace(b, k)
    }
    let pos = b.length()
    let mutable n: integer = 0
    n += jsonwire::consume_whitespace(v[n..])
    let mutable m: integer = 0
    let mutable err: Error = nil
    (b, m, err) = e.reformat_value(b, v[n..], e.state.tokens.depth())
    if err != nil {
        return wrap_syntactic_error(e, err, pos + n + m, +1)
    }
    n += m
    n += jsonwire::consume_whitespace(v[n..])
    if v.length() > n {
        err = jsonwire::new_invalid_character_error(v[n..], "after top-level value")
        return wrap_syntactic_error(e, err, pos + n, 0)
    }
    when k is {
        'n' | 'f' | 't' => {
            err = e.state.tokens.append_literal()
        }
        '"' => {
            if e.state.tokens.last.need_object_name() {
                if not e.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
                    if not e.state.tokens.last.is_valid_namespace() {
                        err = err_invalid_namespace
                        break
                    }
                    if e.state.tokens.last.is_active_namespace() and not e.state.namespaces.last().insert_quoted(b[pos..], false) {
                        err = wrap_with_object_name(err_duplicate_name, b[pos..])
                        break
                    }
                }
                e.state.names.replace_last_quoted_offset(pos)
            }
            err = e.state.tokens.append_string()
        }
        '0' => {
            err = e.state.tokens.append_number()
        }
        '{' => {
            {
                err = e.state.tokens.push_object()
                if err != nil {
                    break
                }
            }
            {
                err = e.state.tokens.pop_object()
                if err != nil {
                    panic("BUG: popObject should never fail immediately after pushObject: " + err.error())
                }
            }
            if e.struct.flags.get(jsonflags::REORDER_RAW_OBJECTS) {
                must_reorder_objects(b[pos..])
            }
        }
        '[' => {
            {
                err = e.state.tokens.push_array()
                if err != nil {
                    break
                }
            }
            {
                err = e.state.tokens.pop_array()
                if err != nil {
                    panic("BUG: popArray should never fail immediately after pushArray: " + err.error())
                }
            }
            if e.struct.flags.get(jsonflags::REORDER_RAW_OBJECTS) {
                must_reorder_objects(b[pos..])
            }
        }
    }
    if err != nil {
        return wrap_syntactic_error(e, err, pos, +1)
    }
    e.encode_buffer.buf = b
    if e.need_flush() {
        return e.flush()
    }
    return nil
}

// EncoderState.count_next_delim_whitespace counts the number of bytes of delimiter and
// whitespace bytes assuming the upcoming token is a JSON value.
// This method is used for error reporting at the semantic layer.
export function (e: &EncoderState).count_next_delim_whitespace() -> integer {
    let mutable n: integer = 0
    const NEXT = '"' as Kind
    let delim = e.state.tokens.need_delim(NEXT)
    if delim > 0 {
        n += ",".length() | ":".length()
    }
    if delim == ':' {
        if e.struct.flags.get(jsonflags::SPACE_AFTER_COLON) {
            n += " ".length()
        }
    } else {
        if delim == ',' and e.struct.flags.get(jsonflags::SPACE_AFTER_COMMA) {
            n += " ".length()
        }
        if e.struct.flags.get(jsonflags::MULTILINE) {
            {
                let m = e.state.tokens.need_indent(NEXT)
                if m > 0 {
                    n += "\n".length() + e.struct.coder_values.indent_prefix.length() + (m - 1) * e.struct.coder_values.indent.length()
                }
            }
        }
    }
    return n
}

// EncoderState.append_whitespace appends whitespace that immediately precedes the next token.
function (mutable e: &EncoderState).append_whitespace(mutable b: [byte], next: Kind) -> [byte] {
    {
        let delim = e.state.tokens.need_delim(next)
        if delim == ':' {
            if e.struct.flags.get(jsonflags::SPACE_AFTER_COLON) {
                b = b.appending(' ')
            }
        } else {
            if delim == ',' and e.struct.flags.get(jsonflags::SPACE_AFTER_COMMA) {
                b = b.appending(' ')
            }
            if e.struct.flags.get(jsonflags::MULTILINE) {
                b = e.append_indent(b, e.state.tokens.need_indent(next))
            }
        }
    }
    return b
}

// EncoderState.append_indent appends the appropriate number of indentation characters
// for the current nested level, n.
export function (e: &EncoderState).append_indent(mutable b: [byte], mutable n: integer) -> [byte] {
    if n == 0 {
        return b
    }
    b = b.appending('\n')
    b = b.extend(e.struct.coder_values.indent_prefix)
    while n > 1 {
        b = b.extend(e.struct.coder_values.indent)
        n -= 1
    }
    return b
}

// EncoderState.reformat_value parses a JSON value from the start of src and
// appends it to the end of dst, reformatting whitespace and strings as needed.
// It returns the extended dst buffer and the number of consumed input bytes.
function (mutable e: &EncoderState).reformat_value(mutable dst: [byte], src: Value, depth: integer) -> ([byte], integer, Error) {
    if src.length() == 0 {
        return (dst, 0, io::err_unexpected_eof)
    }
    {
        let k = (src[0] as Kind).normalize()
        when k is {
            'n' => {
                if jsonwire::consume_null(src) == 0 {
                    let (n, err) = jsonwire::consume_literal(src, "null")
                    return (dst, n, err)
                }
                return (dst.extend("null"), "null".length(), nil)
            }
            'f' => {
                if jsonwire::consume_false(src) == 0 {
                    let (n, err) = jsonwire::consume_literal(src, "false")
                    return (dst, n, err)
                }
                return (dst.extend("false"), "false".length(), nil)
            }
            't' => {
                if jsonwire::consume_true(src) == 0 {
                    let (n, err) = jsonwire::consume_literal(src, "true")
                    return (dst, n, err)
                }
                return (dst.extend("true"), "true".length(), nil)
            }
            '"' => {
                {
                    let n = jsonwire::consume_simple_string(src)
                    if n > 0 {
                        dst = dst.extend(src[..<n])
                        return (dst, n, nil)
                    }
                }
                return jsonwire::reformat_string(dst, src, &e.struct.flags)
            }
            '0' => {
                {
                    let n = jsonwire::consume_simple_number(src)
                    if n > 0 and not e.struct.flags.get(jsonflags::CANONICALIZE_NUMBERS) {
                        dst = dst.extend(src[..<n])
                        return (dst, n, nil)
                    }
                }
                return jsonwire::reformat_number(dst, src, &e.struct.flags)
            }
            '{' => {
                return e.reformat_object(dst, src, depth)
            }
            '[' => {
                return e.reformat_array(dst, src, depth)
            }
            _ => {
                return (dst, 0, jsonwire::new_invalid_character_error(src, "at start of value"))
            }
        }
    }
}

// EncoderState.reformat_object parses a JSON object from the start of src and
// appends it to the end of dst, reformatting whitespace and strings as needed.
// It returns the extended dst buffer and the number of consumed input bytes.
function (mutable e: &EncoderState).reformat_object(mutable dst: [byte], src: Value, mutable depth: integer) -> ([byte], integer, Error) {
    if src.length() == 0 or src[0] != '{' {
        panic("BUG: reformatObject must be called with a buffer that starts with '{'")
    } else if depth == MAX_NESTING_DEPTH + 1 {
        return (dst, 0, err_max_depth)
    }
    dst = dst.appending('{')
    let mutable n = "{".length()
    n += jsonwire::consume_whitespace(src[n..])
    if src.length() as uint <= n as uint {
        return (dst, n, io::err_unexpected_eof)
    }
    if src[n] == '}' {
        dst = dst.appending('}')
        n += "}".length()
        return (dst, n, nil)
    }
    let mutable err: Error = nil
    let mutable names: &ObjectNamespace = nil
    if not e.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) {
        e.state.namespaces.push()
        defer e.state.namespaces.pop()
        names = e.state.namespaces.last()
    }
    depth += 1
    loop {
        if e.struct.flags.get(jsonflags::MULTILINE) {
            dst = e.append_indent(dst, depth)
        }
        n += jsonwire::consume_whitespace(src[n..])
        if src.length() as uint <= n as uint {
            return (dst, n, io::err_unexpected_eof)
        }
        let mutable m = jsonwire::consume_simple_string(src[n..])
        let is_verbatim = m > 0
        if is_verbatim {
            dst = dst.extend(src[n..<n + m])
        } else {
            (dst, m, err) = jsonwire::reformat_string(dst, src[n..], &e.struct.flags)
            if err != nil {
                return (dst, n + m, err)
            }
        }
        let quoted_name = src[n..<n + m]
        if not e.struct.flags.get(jsonflags::ALLOW_DUPLICATE_NAMES) and not names.insert_quoted(quoted_name, is_verbatim) {
            return (dst, n, wrap_with_object_name(err_duplicate_name, quoted_name))
        }
        n += m
        n += jsonwire::consume_whitespace(src[n..])
        if src.length() as uint <= n as uint {
            return (dst, n, wrap_with_object_name(io::err_unexpected_eof, quoted_name))
        }
        if src[n] != ':' {
            err = jsonwire::new_invalid_character_error(src[n..], "after object name (expecting ':')")
            return (dst, n, wrap_with_object_name(err, quoted_name))
        }
        dst = dst.appending(':')
        n += ":".length()
        if e.struct.flags.get(jsonflags::SPACE_AFTER_COLON) {
            dst = dst.appending(' ')
        }
        n += jsonwire::consume_whitespace(src[n..])
        if src.length() as uint <= n as uint {
            return (dst, n, wrap_with_object_name(io::err_unexpected_eof, quoted_name))
        }
        (dst, m, err) = e.reformat_value(dst, src[n..], depth)
        if err != nil {
            return (dst, n + m, wrap_with_object_name(err, quoted_name))
        }
        n += m
        n += jsonwire::consume_whitespace(src[n..])
        if src.length() as uint <= n as uint {
            return (dst, n, io::err_unexpected_eof)
        }
        when src[n] is {
            ',' => {
                dst = dst.appending(',')
                if e.struct.flags.get(jsonflags::SPACE_AFTER_COMMA) {
                    dst = dst.appending(' ')
                }
                n += ",".length()
                continue
            }
            '}' => {
                if e.struct.flags.get(jsonflags::MULTILINE) {
                    dst = e.append_indent(dst, depth - 1)
                }
                dst = dst.appending('}')
                n += "}".length()
                return (dst, n, nil)
            }
            _ => {
                return (dst, n, jsonwire::new_invalid_character_error(src[n..], "after object value (expecting ',' or '}')"))
            }
        }
    }
}

// EncoderState.reformat_array parses a JSON array from the start of src and
// appends it to the end of dst, reformatting whitespace and strings as needed.
// It returns the extended dst buffer and the number of consumed input bytes.
function (mutable e: &EncoderState).reformat_array(mutable dst: [byte], src: Value, mutable depth: integer) -> ([byte], integer, Error) {
    if src.length() == 0 or src[0] != '[' {
        panic("BUG: reformatArray must be called with a buffer that starts with '['")
    } else if depth == MAX_NESTING_DEPTH + 1 {
        return (dst, 0, err_max_depth)
    }
    dst = dst.appending('[')
    let mutable n = "[".length()
    n += jsonwire::consume_whitespace(src[n..])
    if src.length() as uint <= n as uint {
        return (dst, n, io::err_unexpected_eof)
    }
    if src[n] == ']' {
        dst = dst.appending(']')
        n += "]".length()
        return (dst, n, nil)
    }
    let mutable idx: int64 = 0
    let mutable err: Error = nil
    depth += 1
    loop {
        if e.struct.flags.get(jsonflags::MULTILINE) {
            dst = e.append_indent(dst, depth)
        }
        n += jsonwire::consume_whitespace(src[n..])
        if src.length() as uint <= n as uint {
            return (dst, n, io::err_unexpected_eof)
        }
        let mutable m: integer = 0
        (dst, m, err) = e.reformat_value(dst, src[n..], depth)
        if err != nil {
            return (dst, n + m, wrap_with_array_index(err, idx))
        }
        n += m
        n += jsonwire::consume_whitespace(src[n..])
        if src.length() as uint <= n as uint {
            return (dst, n, io::err_unexpected_eof)
        }
        when src[n] is {
            ',' => {
                dst = dst.appending(',')
                if e.struct.flags.get(jsonflags::SPACE_AFTER_COMMA) {
                    dst = dst.appending(' ')
                }
                n += ",".length()
                idx += 1
                continue
            }
            ']' => {
                if e.struct.flags.get(jsonflags::MULTILINE) {
                    dst = e.append_indent(dst, depth - 1)
                }
                dst = dst.appending(']')
                n += "]".length()
                return (dst, n, nil)
            }
            _ => {
                return (dst, n, jsonwire::new_invalid_character_error(src[n..], "after array value (expecting ',' or ']')"))
            }
        }
    }
}

// Encoder.output_offset returns the current output byte offset. It gives the location
// of the next byte immediately after the most recently written token or value.
// The number of bytes actually written to the underlying `io::Writer` may be less
// than this offset due to internal buffering.
export function (mutable e: &Encoder).output_offset() -> int64 {
    return e.s.encode_buffer.previous_offset_end()
}

// Encoder.available_buffer returns a zero-length buffer with a possible non-zero capacity.
// This buffer is intended to be used to populate a `Value`
// being passed to an immediately succeeding `Encoder.write_value` call.
// Example usage:
// b := e.AvailableBuffer()
// b = append(b, '"')
// b = appendString(b, v) // append the string formatting of v
// b = append(b, '"')
// ... := e.WriteValue(b)
// Note that WriteValue expects a valid JSON value. Constructing a value in a
// raw [byte] requires more care than using constructor functions like
// `string_val`, which always return valid `Token`s or `Value`s.
export function (mutable e: &Encoder).available_buffer() -> [byte] {
    let n = 1 << bits::len((e.s.encode_buffer.max_value | 63) as uint)
    if e.s.encode_buffer.avail_buffer.capacity() < n {
        e.s.encode_buffer.avail_buffer = ([byte])::with_capacity(n)
    }
    return e.s.encode_buffer.avail_buffer
}

// Encoder.stack_depth returns the depth of the state machine for written JSON data.
// Each level on the stack represents a nested JSON object or array.
// It is incremented whenever a `begin_object` or `begin_array` token is encountered
// and decremented whenever an `end_object` or `end_array` token is encountered.
// StackDepth returns 0 when not inside any object or array.
// In particular, it returns 0 before any tokens have been written,
// after any top-level value has been written, and between values
// when encoding a stream of top-level values (e.g., NDJSON).
// StackDepth returns 1 inside a top-level object or array,
// 2 inside a nested object or array, and so on.
// For example, consider encoding the following JSON:
// {"a": [1, 2], "b": {"c": 3}}
// While encoding, StackDepth would report the following:
// - At the start, StackDepth reports 0.
// - After encoding the outer '{', StackDepth reports 1.
// - After encoding the inner '[', StackDepth reports 2.
// - After encoding the inner ']', StackDepth reports 1.
// - After encoding the outer '}', StackDepth reports 0.
export function (e: &Encoder).stack_depth() -> integer {
    return e.s.state.tokens.depth() - 1
}

// Encoder.stack_index returns information about the specified stack level.
// It must be a number between 0 and `Encoder.stack_depth`, inclusive.
// For each level, it reports the kind:
// - `KIND_INVALID` for a level of zero,
// - `KIND_BEGIN_OBJECT` for a level representing a JSON object, and
// - `KIND_BEGIN_ARRAY` for a level representing a JSON array.
// It also reports the length of that JSON object or array encoded so far.
// Each name and value in a JSON object is counted separately,
// so the effective number of members is half the length.
// A complete JSON object must have an even length.
export function (mutable e: &Encoder).stack_index(i: integer) -> (Kind, int64) {
    {
        let s = e.s.state.tokens.index(i)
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

// Encoder.stack_pointer returns a JSON Pointer (RFC 6901) to the most recently written value.
export function (mutable e: &Encoder).stack_pointer() -> Pointer {
    return e.s.append_stack_pointer(nil, -1) as Pointer
}

export function (mutable e: &EncoderState).append_stack_pointer(b: [byte], where: integer) -> [byte] {
    e.state.names.copy_quoted_buffer(e.encode_buffer.buf)
    return e.state.append_stack_pointer(b, where)
}
