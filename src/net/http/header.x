// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/header.go
module http

import io
import net.http.httptrace
import net.http.internal.ascii
import net.textproto
import slices
import strings
import sync
import time
import "golang.org/x/net/http/httpguts"

// A Header represents the key-value pairs in an HTTP header.
// The keys should be in canonical form, as returned by
// `canonical_header_key`.
export type Header = {string: [string]}

// Header.add adds the key, value pair to the header.
// It appends to any existing values associated with key.
// The key is case insensitive; it is canonicalized by
// `canonical_header_key`.
export function (h: Header).add(key: string, value: string) {
    (h as textproto::MIMEHeader).add(key, value)
}

// Header.set sets the header entries associated with key to the
// single element value. It replaces any existing values
// associated with key. The key is case insensitive; it is
// canonicalized by `textproto::canonical_mime_header_key`.
// To use non-canonical keys, assign to the map directly.
export function (h: Header).set(key: string, value: string) {
    (h as textproto::MIMEHeader).set(key, value)
}

// Header.get gets the first value associated with the given key. If
// there are no values associated with the key, Get returns "".
// It is case insensitive; `textproto::canonical_mime_header_key` is
// used to canonicalize the provided key. Get assumes that all
// keys are stored in canonical form. To use non-canonical keys,
// access the map directly.
export function (h: Header).get(key: string) -> string {
    return (h as textproto::MIMEHeader).get(key)
}

// Header.values returns all values associated with the given key.
// It is case insensitive; `textproto::canonical_mime_header_key` is
// used to canonicalize the provided key. To use non-canonical
// keys, access the map directly.
// The returned slice is not a copy.
export function (h: Header).values(key: string) -> [string] {
    return (h as textproto::MIMEHeader).values(key)
}

// Header.get_inner is like Get, but key must already be in CanonicalHeaderKey form.
function (h: Header).get_inner(key: string) -> string {
    {
        let v = h[key]
        if v.length() > 0 {
            return v[0]
        }
    }
    return ""
}

// Header.has reports whether h has the provided key defined, even if it's
// set to 0-length slice.
function (h: Header).has(key: string) -> boolean {
    let (_, ok) = h[key]
    return ok
}

// Header.del deletes the values associated with key.
// The key is case insensitive; it is canonicalized by
// `canonical_header_key`.
export function (h: Header).del(key: string) {
    (h as textproto::MIMEHeader).del(key)
}

// Header.write writes a header in wire format.
export function (h: Header).write(w: io::Writer) -> Error {
    return h.write_inner(w, nil)
}

function (h: Header).write_inner(w: io::Writer, trace: &httptrace::ClientTrace) -> Error {
    return h.write_subset_inner(w, nil, trace)
}

// Header.clone returns a copy of h or nil if h is nil.
export function (h: Header).clone() -> Header {
    if h == nil {
        return nil
    }
    let mutable nv = 0
    for vv in h.values() {
        nv += vv.length()
    }
    let mutable sv = ([string])::with_length(nv)
    let mutable h2 = Header::with_capacity(h.length())
    for (k, vv) in h {
        if vv == nil {
            h2[k] = nil
            continue
        }
        let n = sv.copy_from(vv)
        h2[k] = sv[..<n].clip()
        sv = sv[n..]
    }
    return h2
}

let time_formats = [TIME_FORMAT, time::RFC850, time::ANSIC]

// parse_time parses a time header (such as the Date: header),
// trying each of the three formats allowed by HTTP/1.1:
// `TIME_FORMAT`, `time::RFC850`, and `time::ANSIC`.
export function parse_time(text: string) -> (time::Time, Error) {
    let mutable t = time::Time {}
    let mutable err: Error = nil
    for layout in time_formats {
        (t, err) = time::parse(layout, text)
        if err == nil {
            return (t, err)
        }
    }
    return (t, err)
}

let mutable header_newline_to_space = strings::new_replacer("\n", " ", "\r", " ")

// StringWriter implements WriteString on a Writer.
struct StringWriter {
    w: io::Writer,
}

export function (w: StringWriter).write_string(s: string) -> (integer, Error) {
    return w.w.write(s as [byte])
}

struct KeyValues {
    key: string,
    values: [string],
}

// HeaderSorter contains a slice of keyValues sorted by keyValues.key.
struct HeaderSorter {
    kvs: [KeyValues],
}

let mutable header_sorter_pool = sync::Pool { new: function() -> any {
    return &HeaderSorter {}
} }

// Header.sorted_key_values returns h's keys sorted in the returned kvs
// slice. The headerSorter used to sort is also returned, for possible
// return to headerSorterCache.
function (h: Header).sorted_key_values(exclude: {string: boolean}) -> ([KeyValues], &HeaderSorter) {
    let mutable kvs: [KeyValues] = nil
    let mutable hs: &HeaderSorter = nil
    hs = assert_as<&HeaderSorter>(header_sorter_pool.get())
    if hs.kvs.capacity() < h.length() {
        hs.kvs = ([KeyValues])::with_capacity(h.length())
    }
    kvs = hs.kvs[..<0]
    for (k, vv) in h {
        if not exclude[k] {
            kvs = kvs.appending(KeyValues { key: k, values: vv })
        }
    }
    hs.kvs = kvs
    slices::sort_func(hs.kvs, function(a: KeyValues, b: KeyValues) -> integer {
        return strings::compare(a.key, b.key)
    })
    return (kvs, hs)
}

// Header.write_subset writes a header in wire format.
// If exclude is not nil, keys where exclude[key] == true are not written.
// Keys are not canonicalized before checking the exclude map.
export function (h: Header).write_subset(w: io::Writer, exclude: {string: boolean}) -> Error {
    return h.write_subset_inner(w, exclude, nil)
}

function (h: Header).write_subset_inner(w: io::Writer, exclude: {string: boolean}, trace: &httptrace::ClientTrace) -> Error {
    let (mutable ws, ok) = try_as<io::StringWriter>(w)
    if not ok {
        ws = StringWriter { w: w }
    }
    let (kvs, sorter) = h.sorted_key_values(exclude)
    let mutable formatted_vals: [string] = nil
    for kv in kvs {
        if not httpguts::valid_header_field_name(kv.key) {
            continue
        }
        for v in kv.values {
            v = header_newline_to_space.replace(v)
            v = textproto::trim_string(v)
            for s in [kv.key, ": ", v, "\r\n"] {
                {
                    let (_, err) = ws.write_string(s)
                    if err != nil {
                        header_sorter_pool.put(sorter)
                        return err
                    }
                }
            }
            if trace != nil and trace.wrote_header_field != nil {
                formatted_vals = formatted_vals.appending(v)
            }
        }
        if trace != nil and trace.wrote_header_field != nil {
            trace.wrote_header_field(kv.key, formatted_vals)
            formatted_vals = nil
        }
    }
    header_sorter_pool.put(sorter)
    return nil
}

// canonical_header_key returns the canonical format of the
// header key s. The canonicalization converts the first
// letter and any letter following a hyphen to upper case;
// the rest are converted to lowercase. For example, the
// canonical key for "accept-encoding" is "Accept-Encoding".
// If s contains a space or invalid header field bytes, it is
// returned without modifications.
export function canonical_header_key(s: string) -> string {
    return textproto::canonical_mime_header_key(s)
}

// has_token reports whether token appears with v, ASCII
// case-insensitive, with space or comma boundaries.
// token must be all lowercase.
// v may contain mixed cased.
function has_token(v: string, token: string) -> boolean {
    if token.length() > v.length() or token == "" {
        return false
    }
    if v == token {
        return true
    }
    {
        let mutable sp = 0
        while sp <= v.length() - token.length() {
            {
                let b = v[sp]
                if b != token[0] and b | 0x20 != token[0] {
                    sp += 1
                    continue
                }
            }
            if sp > 0 and not is_token_boundary(v[sp - 1]) {
                sp += 1
                continue
            }
            {
                let end_pos = sp + token.length()
                if end_pos != v.length() and not is_token_boundary(v[end_pos]) {
                    sp += 1
                    continue
                }
            }
            if ascii::equal_fold(v[sp..<sp + token.length()], token) {
                return true
            }
            sp += 1
        }
    }
    return false
}

function is_token_boundary(b: byte) -> boolean {
    return b == ' ' or b == ',' or b == '\t'
}
