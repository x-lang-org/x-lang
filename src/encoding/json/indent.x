// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !goexperiment.jsonv2

// Translated from go1.27.5 src/encoding/json/indent.go
module json

import bytes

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
    let mutable start = 0
    for (i, c) in src {
        if c == '<' or c == '>' or c == '&' {
            dst = dst.extend(src[start..<i])
            dst = dst.appending_all(['\\', 'u', '0', '0', hex[c >> 4], hex[c & 0xF]])
            start = i + 1
        }
        if c == 0xE2 and i + 2 < src.length() and src[i + 1] == 0x80 and src[i + 2] & ~(1 as byte) == 0xA8 {
            dst = dst.extend(src[start..<i])
            dst = dst.appending_all(['\\', 'u', '2', '0', '2', hex[src[i + 2] & 0xF]])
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
    (b, err) = append_compact(b, src, false)
    dst.write(b)
    return err
}

function append_compact(mutable dst: [byte], src: [byte], escape: boolean) -> ([byte], Error) {
    let orig_len = dst.length()
    let scan = new_scanner()
    defer free_scanner(scan)
    let mutable start = 0
    for (i, c) in src {
        if escape and (c == '<' or c == '>' or c == '&') {
            if start < i {
                dst = dst.extend(src[start..<i])
            }
            dst = dst.appending_all(['\\', 'u', '0', '0', hex[c >> 4], hex[c & 0xF]])
            start = i + 1
        }
        if escape and c == 0xE2 and i + 2 < src.length() and src[i + 1] == 0x80 and src[i + 2] & ~(1 as byte) == 0xA8 {
            if start < i {
                dst = dst.extend(src[start..<i])
            }
            dst = dst.appending_all(['\\', 'u', '2', '0', '2', hex[src[i + 2] & 0xF]])
            start = i + 3
        }
        let v = scan.step(scan, c)
        if v >= scan_skip_space {
            if v == scan_error {
                break
            }
            if start < i {
                dst = dst.extend(src[start..<i])
            }
            start = i + 1
        }
    }
    if scan.eof() == scan_error {
        return (dst[..<orig_len], scan.err)
    }
    if start < src.length() {
        dst = dst.extend(src[start..])
    }
    return (dst, nil)
}

function append_newline(mutable dst: [byte], prefix: string, indent: string, depth: integer) -> [byte] {
    dst = dst.appending('\n')
    dst = dst.extend(prefix)
    {
        let mutable i = 0
        while i < depth {
            dst = dst.extend(indent)
            i += 1
        }
    }
    return dst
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

function append_indent(mutable dst: [byte], src: [byte], prefix: string, indent: string) -> ([byte], Error) {
    let orig_len = dst.length()
    let mutable scan = new_scanner()
    defer free_scanner(scan)
    let mutable need_indent = false
    let mutable depth = 0
    for c in src {
        scan.bytes += 1
        let v = scan.step(scan, c)
        if v == scan_skip_space {
            continue
        }
        if v == scan_error {
            break
        }
        if need_indent and v != scan_end_object and v != scan_end_array {
            need_indent = false
            depth += 1
            dst = append_newline(dst, prefix, indent, depth)
        }
        if v == scan_continue {
            dst = dst.appending(c)
            continue
        }
        when c is {
            '{' | '[' => {
                need_indent = true
                dst = dst.appending(c)
            }
            ',' => {
                dst = dst.appending(c)
                dst = append_newline(dst, prefix, indent, depth)
            }
            ':' => {
                dst = dst.appending_all([c, ' '])
            }
            '}' | ']' => {
                if need_indent {
                    need_indent = false
                } else {
                    depth -= 1
                    dst = append_newline(dst, prefix, indent, depth)
                }
                dst = dst.appending(c)
            }
            _ => {
                dst = dst.appending(c)
            }
        }
    }
    if scan.eof() == scan_error {
        return (dst[..<orig_len], scan.err)
    }
    return (dst, nil)
}
