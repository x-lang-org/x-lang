// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2_scanner.go
module json

import errors
import io
import strings
import encoding.json.internal
import encoding.json.internal.jsonflags
import encoding.json.jsontext

// export_item exposes internal functionality of the "jsontext" package.
let export_item = jsontext::internal.export(&internal::allow_internal_use)

// valid reports whether data is a valid JSON encoding.
export function valid(data: [byte]) -> boolean {
    return check_valid(data) == nil
}

function check_valid(data: [byte]) -> Error {
    let mutable d = export_item.get_buffered_decoder(data)
    defer export_item.put_buffered_decoder(d)
    let mutable xd = export_item.decoder(d)
    xd.struct.flags.set(jsonflags::REPORT_ERRORS_WITH_LEGACY_SEMANTICS | jsonflags::ALLOW_DUPLICATE_NAMES | jsonflags::ALLOW_INVALID_UTF8 | 1)
    {
        let (_, mutable err) = d.read_value()
        if err != nil {
            if err == io::eof {
                let offset = d.input_offset() + (d.unread_buffer().length() as int64)
                err = &jsontext::SyntacticError { byte_offset: offset, err: io::err_unexpected_eof }
            }
            return transform_syntactic_error(err)
        }
    }
    {
        let err = xd.check_eof()
        if err != nil {
            return transform_syntactic_error(err)
        }
    }
    return nil
}

// A SyntaxError is a description of a JSON syntax error.
// `unmarshal` will return a SyntaxError if the JSON can't be parsed.
export struct SyntaxError {
    msg: string,
    export offset: int64,
}

export function (e: &SyntaxError).error() -> string {
    return e.msg
}

let err_unexpected_end = errors::new("unexpected end of JSON input")

function transform_syntactic_error(err: Error) -> Error {
    {
        let (mutable serr, ok) = try_as<&jsontext::SyntacticError>(err)
        when {
            serr != nil => {
                if export_item.is_io_error(serr.err) {
                    return errors::unwrap(serr.err)
                }
                if serr.err == io::err_unexpected_eof {
                    serr.err = err_unexpected_end
                }
                let mutable msg = serr.err.error()
                {
                    let i = strings::index(msg, " (expecting")
                    if i >= 0 and not strings::contains(msg, " in literal") {
                        msg = msg[..<i]
                    }
                }
                return &SyntaxError { offset: serr.byte_offset, msg: syntax_error_replacer.replace(msg) }
            }
            ok => {
                return nil as &SyntaxError
            }
            export_item.is_io_error(err) => {
                return errors::unwrap(err)
            }
            _ => {
                return err
            }
        }
    }
}

// syntax_error_replacer replaces certain string literals in the v2 error
// to better match the historical string rendering of syntax errors.
// In particular, v2 uses the terminology "object name" to match RFC 8259,
// while v1 uses "object key", which is not a term found in JSON literature.
let mutable syntax_error_replacer = strings::new_replacer("object name", "object key", "at start of value", "looking for beginning of value", "at start of string", "looking for beginning of object key string", "after object value", "after object key:value pair", "in number", "in numeric literal")
