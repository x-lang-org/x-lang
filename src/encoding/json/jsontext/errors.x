// Copyright 2020 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/jsontext/errors.go
module jsontext

import bytes
import io
import strconv
import encoding.json.internal.jsonflags
import encoding.json.internal.jsonopts
import encoding.json.internal.jsonwire

const ERROR_PREFIX = "jsontext: "

struct IoError {
    action: string,
    err: Error,
}

export function (e: &IoError).error() -> string {
    return ERROR_PREFIX + e.action + " error: " + e.err.error()
}

export function (e: &IoError).unwrap() -> Error {
    return e.err
}

struct NumError {
    accessor: string,
    value: string,
    err: Error,
}

export function (e: &NumError).error() -> string {
    return "jsontext.Token(" + e.value + ")." + e.accessor + " error: " + e.err.error()
}

export function (e: &NumError).unwrap() -> Error {
    return e.err
}

// SyntacticError is a description of an error that occurred when
// encoding or decoding JSON according to the grammar.
// The contents of this error as produced by this package may change over time.
export struct SyntacticError {
    require_keyed_literals: RequireKeyedLiterals,
    non_comparable: NonComparable,
    export byte_offset: int64,
    export json_pointer: Pointer,
    export err: Error,
}

// wrap_syntactic_error wraps an error and annotates it with a precise location
// using the provided `EncoderState` or `DecoderState`.
// If err is an `IoError` or `io::eof`, then it is not wrapped.
// It takes a relative offset pos that can be resolved into
// an absolute offset using state.offsetAt.
// It takes a where that specifies how the JSON pointer is derived.
// If the underlying error is a `PointerSuffixError`,
// then the suffix is appended to the derived pointer.
function wrap_syntactic_error(state: interface { private function options() -> &jsonopts::Struct; private function offset_at(pos: integer) -> int64; function append_stack_pointer(b: [byte], where: integer) -> [byte] }, mutable err: Error, pos: integer, where: integer) -> Error {
    {
        let (_, ok) = try_as<&IoError>(err)
        if err == io::eof or ok {
            return err
        }
    }
    let mutable offset = state.offset_at(pos)
    let mutable ptr = state.append_stack_pointer(nil, where)
    {
        let (mutable serr, ok) = try_as<&PointerSuffixError>(err)
        if ok {
            ptr = serr.append_pointer(ptr)
            err = serr.error_field
        }
    }
    {
        let (d, ok) = try_as<&DecoderState>(state)
        if ok and err == err_mismatch_delim {
            let mutable where = "at start of value"
            if d.state.tokens.stack.length() > 0 and d.state.tokens.last.length() > 0 {
                when {
                    d.state.tokens.last.is_array() => {
                        where = "after array element (expecting ',' or ']')"
                        ptr = (ptr as Pointer).parent() as [byte]
                    }
                    d.state.tokens.last.is_object() => {
                        where = "after object value (expecting ',' or '}')"
                        ptr = (ptr as Pointer).parent() as [byte]
                    }
                }
            }
            err = jsonwire::new_invalid_character_error(d.decode_buffer.buf[pos..], where)
        }
    }
    if state.options().flags.get(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS) and err != io::err_unexpected_eof {
        {
            let (werr, ok) = try_as<&jsonwire::InvalidTextError>(err)
            if ok and werr != nil {
                offset += werr.what.length() as int64
            } else {
                offset += 1
            }
        }
    }
    return &SyntacticError { byte_offset: offset, json_pointer: ptr as Pointer, err: err }
}

export function (e: &SyntacticError).error() -> string {
    let mutable pointer = e.json_pointer
    let mutable offset = e.byte_offset
    let mutable b = ERROR_PREFIX as [byte]
    if e.err != nil {
        b = b.extend(e.err.error())
        if e.err == err_duplicate_name {
            b = strconv::append_quote(b.appending(' '), pointer.last_token())
            pointer = pointer.parent()
            offset = 0
        }
    } else {
        b = b.extend("syntactic error")
    }
    if pointer != "" {
        b = strconv::append_quote(b.extend(" within "), jsonwire::truncate_pointer(pointer as string, 100))
    }
    if offset > 0 {
        b = strconv::append_int(b.extend(" after offset "), offset, 10)
    }
    return b as string
}

export function (e: &SyntacticError).unwrap() -> Error {
    return e.err
}

// PointerSuffixError represents a JSON pointer suffix to be appended
// to `SyntacticError.json_pointer`. It is an internal error type
// used within this package and does not appear in the public API.
// This type is primarily used to annotate errors in Encoder.WriteValue
// and Decoder.ReadValue with precise positions.
// At the time WriteValue or ReadValue is called, a JSON pointer to the
// upcoming value can be constructed using the Encoder/Decoder state.
// However, tracking pointers within values during normal operation
// would incur a performance penalty in the error-free case.
// To provide precise error locations without this overhead,
// the error is wrapped with object names or array indices
// as the call stack is popped when an error occurs.
// Since this happens in reverse order, pointerSuffixError holds
// the pointer in reverse and is only later reversed when appending to
// the pointer prefix.
// For example, if the encoder is at "/alpha/bravo/charlie"
// and an error occurs in WriteValue at "/xray/yankee/zulu", then
// the final pointer should be "/alpha/bravo/charlie/xray/yankee/zulu".
// As pointerSuffixError is populated during the error return path,
// it first contains "/zulu", then "/zulu/yankee",
// and finally "/zulu/yankee/xray".
// These tokens are reversed and concatenated to "/alpha/bravo/charlie"
// to form the full pointer.
struct PointerSuffixError {
    error_field: Error,
    reverse_pointer: [byte],
}

export function (self_recv: PointerSuffixError).error() -> string {
    return self_recv.error_field.error()
}

// wrap_with_object_name wraps err with a JSON object name access,
// which must be a valid quoted JSON string.
function wrap_with_object_name(err: Error, quoted_name: [byte]) -> Error {
    let (mutable serr, _) = try_as<&PointerSuffixError>(err)
    if serr == nil {
        serr = &PointerSuffixError { error_field: err }
    }
    let name = jsonwire::unquote_may_copy(quoted_name, false)
    serr.reverse_pointer = append_escape_pointer_name(serr.reverse_pointer.appending('/'), name)
    return serr
}

// wrap_with_array_index wraps err with a JSON array index access.
function wrap_with_array_index(err: Error, index: int64) -> Error {
    let (mutable serr, _) = try_as<&PointerSuffixError>(err)
    if serr == nil {
        serr = &PointerSuffixError { error_field: err }
    }
    serr.reverse_pointer = strconv::append_uint(serr.reverse_pointer.appending('/'), index as uint64, 10)
    return serr
}

// PointerSuffixError.append_pointer appends the path encoded in e to the end of pointer.
function (e: &PointerSuffixError).append_pointer(pointer: [byte]) -> [byte] {
    let mutable bi = e.reverse_pointer
    let mutable bo = pointer
    while bi.length() > 0 {
        let i = bytes::last_index_byte(bi, '/')
        (bi, bo) = (bi[..<i], bo.extend(bi[i..]))
    }
    return bo
}
