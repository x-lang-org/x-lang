// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/v2_indent.go
module json

import bytes
import strings
import encoding.json.jsontext

// html_escape appends to dst the JSON-encoded src with <, >, &, U+2028 and U+2029
// characters inside string literals changed to \u003c, \u003e, \u0026, \u2028, \u2029
// so that the JSON will be safe to embed inside HTML <script> tags.
// For historical reasons, web browsers don't honor standard HTML
// escaping within <script> tags, so an alternative JSON encoding must be used.
export function html_escape(mutable dst: &bytes::Buffer, src: [byte]) {
    dst.grow(src.length())
    dst.write(append_html_escape(dst.available_buffer(), src))
}

function append_html_escape(mutable dst: [byte], src: [byte]) -> [byte] {
    const HEX = "0123456789abcdef"
    let mutable start = 0
    for (i, c) in src {
        if c == '<' or c == '>' or c == '&' {
            dst = dst.extend(src[start..<i])
            dst = dst.appending_all(['\\', 'u', '0', '0', HEX[c >> 4], HEX[c & 0xF]])
            start = i + 1
        }
        if c == 0xE2 and i + 2 < src.length() and src[i + 1] == 0x80 and src[i + 2] & ~(1 as byte) == 0xA8 {
            dst = dst.extend(src[start..<i])
            dst = dst.appending_all(['\\', 'u', '2', '0', '2', HEX[src[i + 2] & 0xF]])
            start = i + "\u2029".length()
        }
    }
    return dst.extend(src[start..])
}

// compact appends to dst the JSON-encoded src with
// insignificant space characters elided.
export function compact(mutable dst: &bytes::Buffer, src: [byte]) -> Error {
    dst.grow(src.length())
    let mutable b = dst.available_buffer()
    let mutable err: Error = nil
    (b, err) = jsontext::append_format(b, src, report_errors_with_legacy_semantics(true), jsontext::allow_duplicate_names(true), jsontext::allow_invalid_utf8(true), jsontext::preserve_raw_strings(true))
    if err != nil {
        return transform_syntactic_error(err)
    }
    dst.write(b)
    return nil
}

// INDENT_GROWTH_FACTOR specifies the growth factor of indenting JSON input.
// Empirically, the growth factor was measured to be between 1.4x to 1.8x
// for some set of compacted JSON with the indent being a single tab.
// Specify a growth factor slightly larger than what is observed
// to reduce probability of allocation in appendIndent.
// A factor no higher than 2 ensures that wasted space never exceeds 50%.
const INDENT_GROWTH_FACTOR = 2

// indent appends to dst an indented form of the JSON-encoded src.
// Each element in a JSON object or array begins on a new,
// indented line beginning with prefix followed by one or more
// copies of indent according to the indentation nesting.
// The data appended to dst does not begin with the prefix nor
// any indentation, to make it easier to embed inside other formatted JSON data.
// Although leading space characters (space, tab, carriage return, newline)
// at the beginning of src are dropped, trailing space characters
// at the end of src are preserved and copied to dst.
// For example, if src has no trailing spaces, neither will dst;
// if src ends in a trailing newline, so will dst.
export function indent(mutable dst: &bytes::Buffer, src: [byte], prefix: string, indent: string) -> Error {
    dst.grow(INDENT_GROWTH_FACTOR * src.length())
    let mutable b = dst.available_buffer()
    let mutable err: Error = nil
    (b, err) = append_indent(b, src, prefix, indent)
    dst.write(b)
    return err
}

function append_indent(mutable dst: [byte], src: [byte], mutable prefix: string, mutable indent: string) -> ([byte], Error) {
    let dst_len = dst.length()
    let invalid_prefix = prefix
    let invalid_indent = indent
    let replace_indent = strings::trim(prefix, " \t").length() + strings::trim(indent, " \t").length() > 0
    if replace_indent {
        prefix = strings::repeat(" ", prefix.length())
        indent = strings::repeat(" ", indent.length())
    }
    let mutable err: Error = nil
    (dst, err) = jsontext::append_format(dst, src, report_errors_with_legacy_semantics(true), jsontext::allow_duplicate_names(true), jsontext::allow_invalid_utf8(true), jsontext::preserve_raw_strings(true), jsontext::multiline(true), jsontext::with_indent_prefix(prefix), jsontext::with_indent(indent))
    if err != nil {
        return (dst[..<dst_len], transform_syntactic_error(err))
    }
    if replace_indent {
        let mutable b = dst[dst_len..]
        {
            let mutable i = bytes::index_byte(b, '\n')
            while i >= 0 {
                b = b[i + "\n".length()..]
                let n = b.length() - bytes::trim_left(b, " ").length()
                let mutable spaces = b[..<n]
                spaces = spaces[spaces.copy_from(invalid_prefix)..]
                while spaces.length() > 0 {
                    spaces = spaces[spaces.copy_from(invalid_indent)..]
                }
                b = b[n..]
                i = bytes::index_byte(b, '\n')
            }
        }
    }
    {
        let n = src.length() - bytes::trim_right(src, " \n\r\t").length()
        if n > 0 {
            dst = dst.extend(src[src.length() - n..])
        }
    }
    return (dst, nil)
}
