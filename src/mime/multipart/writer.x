// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/multipart/writer.go
module multipart

import bytes
import crypto.rand
import errors
import fmt
import io
import maps
import net.textproto
import slices
import strings

// A Writer generates multipart messages.
export struct Writer {
    w: io::Writer,
    boundary_field: string,
    lastpart: &Part_inner,
}

// new_writer returns a new multipart `Writer` with a random boundary,
// writing to w.
export function new_writer(w: io::Writer) -> &Writer {
    return &Writer { w: w, boundary_field: random_boundary() }
}

// Writer.boundary returns the `Writer`'s boundary.
export function (w: &Writer).boundary() -> string {
    return w.boundary_field
}

// Writer.set_boundary overrides the `Writer`'s default randomly-generated
// boundary separator with an explicit value.
// SetBoundary must be called before any parts are created, may only
// contain certain ASCII characters, and must be non-empty and
// at most 70 bytes long.
export function (mutable w: &Writer).set_boundary(boundary: string) -> Error {
    if w.lastpart != nil {
        return errors::new("mime: SetBoundary called after write")
    }
    if boundary.length() < 1 or boundary.length() > 70 {
        return errors::new("mime: invalid boundary length")
    }
    let end = boundary.length() - 1
    for (i, b) in boundary {
        if ('A' <= b and b <= 'Z') or ('a' <= b and b <= 'z') or ('0' <= b and b <= '9') {
            continue
        }
        when b is {
            '\'' | '(' | ')' | '+' | '_' | ',' | '-' | '.' | '/' | ':' | '=' | '?' => {
                continue
            }
            ' ' => {
                if i != end {
                    continue
                }
            }
        }
        return errors::new("mime: invalid boundary character")
    }
    w.boundary_field = boundary
    return nil
}

// Writer.form_data_content_type returns the Content-Type for an HTTP
// multipart/form-data with this `Writer`'s Boundary.
export function (w: &Writer).form_data_content_type() -> string {
    let mutable b = w.boundary_field
    if strings::contains_any(b, "()<>@,;:\\\"/[]?= ") {
        b = "\"" + b + "\""
    }
    return "multipart/form-data; boundary=" + b
}

function random_boundary() -> string {
    let buf: [byte; 30] = ([byte; 30])::zero()
    let (_, err) = io::read_full(rand::reader, buf[..])
    if err != nil {
        panic(err)
    }
    return fmt::sprintf("%x", buf[..])
}

// Writer.create_part creates a new multipart section with the provided
// header. The body of the part should be written to the returned
// `Writer`. After calling CreatePart, any previous part may no longer
// be written to.
export function (mutable w: &Writer).create_part(header: textproto::MIMEHeader) -> (io::Writer, Error) {
    if w.lastpart != nil {
        {
            let err = w.lastpart.close()
            if err != nil {
                return (nil, err)
            }
        }
    }
    let mutable b = bytes::Buffer {}
    if w.lastpart != nil {
        fmt::fprintf(&b, "\r\n--%s\r\n", w.boundary_field)
    } else {
        fmt::fprintf(&b, "--%s\r\n", w.boundary_field)
    }
    for k in slices::sorted(maps::keys(header)) {
        for v in header[k] {
            fmt::fprintf(&b, "%s: %s\r\n", k, v)
        }
    }
    fmt::fprintf(&b, "\r\n")
    let (_, err) = io::copy(w.w, &b)
    if err != nil {
        return (nil, err)
    }
    let p = &Part_inner { mw: w }
    w.lastpart = p
    return (p, nil)
}

let mutable quote_escaper = strings::new_replacer("\\", "\\\\", "\"", "\\\"", "\r", "%0D", "\n", "%0A")

// escape_quotes escapes special characters in field parameter values.
// For historical reasons, this uses \ escaping for " and \ characters,
// and percent encoding for CR and LF.
// The WhatWG specification for form data encoding suggests that we should
// use percent encoding for " (%22), and should not escape \.
// https://html.spec.whatwg.org/multipage/form-control-infrastructure.html#multipart/form-data-encoding-algorithm
// Empirically, as of the time this comment was written, it is necessary
// to escape \ characters or else Chrome (and possibly other browsers) will
// interpet the unescaped \ as an escape.
function escape_quotes(s: string) -> string {
    return quote_escaper.replace(s)
}

// Writer.create_form_file is a convenience wrapper around `Writer.create_part`. It creates
// a new form-data header with the provided field name and file name.
export function (mutable w: &Writer).create_form_file(fieldname: string, filename: string) -> (io::Writer, Error) {
    let h = textproto::MIMEHeader::new()
    h.set("Content-Disposition", file_content_disposition(fieldname, filename))
    h.set("Content-Type", "application/octet-stream")
    return w.create_part(h)
}

// Writer.create_form_field calls `Writer.create_part` with a header using the
// given field name.
export function (mutable w: &Writer).create_form_field(fieldname: string) -> (io::Writer, Error) {
    let h = textproto::MIMEHeader::new()
    h.set("Content-Disposition", fmt::sprintf("form-data; name=\"%s\"", escape_quotes(fieldname)))
    return w.create_part(h)
}

// file_content_disposition returns the value of a Content-Disposition header
// with the provided field name and file name.
export function file_content_disposition(fieldname: string, filename: string) -> string {
    return fmt::sprintf("form-data; name=\"%s\"; filename=\"%s\"", escape_quotes(fieldname), escape_quotes(filename))
}

// Writer.write_field calls `Writer.create_form_field` and then writes the given value.
export function (mutable w: &Writer).write_field(fieldname: string, value: string) -> Error {
    let (p, mutable err) = w.create_form_field(fieldname)
    if err != nil {
        return err
    }
    (_, err) = p.write(value as [byte])
    return err
}

// Writer.close finishes the multipart message and writes the trailing
// boundary end line to the output.
export function (mutable w: &Writer).close() -> Error {
    if w.lastpart != nil {
        {
            let err = w.lastpart.close()
            if err != nil {
                return err
            }
        }
        w.lastpart = nil
    }
    let (_, err) = fmt::fprintf(w.w, "\r\n--%s--\r\n", w.boundary_field)
    return err
}

struct Part_inner {
    mw: &Writer,
    closed: boolean,
    we: Error,
}

function (mutable p: &Part_inner).close() -> Error {
    p.closed = true
    return p.we
}

export function (mutable p: &Part_inner).write(d: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if p.closed {
        return (0, errors::new("multipart: can't write to finished part"))
    }
    (n, err) = p.mw.w.write(d)
    if err != nil {
        p.we = err
    }
    return (n, err)
}
