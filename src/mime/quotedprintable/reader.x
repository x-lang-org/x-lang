// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package quotedprintable implements quoted-printable encoding as specified by
// RFC 2045.

// Translated from go1.27.5 src/mime/quotedprintable/reader.go
module quotedprintable

import bufio
import bytes
import fmt
import io

// Reader is a quoted-printable decoder.
export struct Reader {
    br: &bufio::Reader,
    rerr: Error,
    line: [byte],
}

// new_reader returns a quoted-printable reader, decoding from r.
export function new_reader(r: io::Reader) -> &Reader {
    return &Reader { br: bufio::new_reader(r) }
}

function from_hex(b: byte) -> (byte, Error) {
    when {
        b >= '0' and b <= '9' => {
            return (b - '0', nil)
        }
        b >= 'A' and b <= 'F' => {
            return (b - 'A' + 10, nil)
        }
        b >= 'a' and b <= 'f' => {
            return (b - 'a' + 10, nil)
        }
    }
    return (0, fmt::errorf("quotedprintable: invalid hex byte 0x%02x", b))
}

function read_hex_byte(v: [byte]) -> (byte, Error) {
    let mutable err: Error = nil
    if v.length() < 2 {
        return (0, io::err_unexpected_eof)
    }
    let mutable hb: byte = 0
    let mutable lb: byte = 0
    {
        (hb, err) = from_hex(v[0])
        if err != nil {
            return (0, err)
        }
    }
    {
        (lb, err) = from_hex(v[1])
        if err != nil {
            return (0, err)
        }
    }
    return ((hb << 4) | lb, nil)
}

function is_qp_discard_whitespace(r: character) -> boolean {
    when r is {
        '\n' | '\r' | ' ' | '\t' => {
            return true
        }
    }
    return false
}

let crlf = "\r\n" as [byte]

let lf = "\n" as [byte]

let soft_suffix = "=" as [byte]

let lwsp_char = " \t"

// Reader.read reads and decodes quoted-printable data from the underlying reader.
export function (mutable r: &Reader).read(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    while p.length() > 0 {
        if r.line.length() == 0 {
            if r.rerr != nil {
                return (n, r.rerr)
            }
            (r.line, r.rerr) = r.br.read_slice('\n')
            let has_lf = bytes::has_suffix(r.line, lf)
            let has_cr = bytes::has_suffix(r.line, crlf)
            let whole_line = r.line
            r.line = bytes::trim_right_func(whole_line, is_qp_discard_whitespace)
            if bytes::has_suffix(r.line, soft_suffix) {
                let right_stripped = bytes::trim_left(whole_line[r.line.length()..], lwsp_char)
                r.line = r.line[..<r.line.length() - 1]
                if not bytes::has_prefix(right_stripped, lf) and not bytes::has_prefix(right_stripped, crlf) and not (right_stripped.length() == 0 and r.line.length() > 0 and r.rerr == io::eof) {
                    r.rerr = fmt::errorf("quotedprintable: invalid bytes after =: %q", right_stripped)
                }
            } else if has_lf {
                if has_cr {
                    r.line = r.line.appending_all(['\r', '\n'])
                } else {
                    r.line = r.line.appending('\n')
                }
            }
            continue
        }
        let mutable b = r.line[0]
        when {
            b == '=' => {
                (b, err) = read_hex_byte(r.line[1..])
                if err != nil {
                    if r.line.length() >= 2 and r.line[1] != '\r' and r.line[1] != '\n' {
                        b = '='
                        break
                    }
                    return (n, err)
                }
                r.line = r.line[2..]
            }
            b == '\t' or b == '\r' or b == '\n' => {
                break
            }
            b >= 0x80 => {
                break
            }
            b < ' ' or b > '~' => {
                return (n, fmt::errorf("quotedprintable: invalid unescaped byte 0x%02x in body", b))
            }
        }
        p[0] = b
        p = p[1..]
        r.line = r.line[1..]
        n += 1
    }
    return (n, nil)
}
