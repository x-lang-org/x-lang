// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package pem implements the PEM data encoding, which originated in Privacy
// Enhanced Mail. The most common use of PEM encoding today is in TLS keys and
// certificates. See RFC 1421.

// X 0.0.1 — src/encoding/pem/pem.x
module pem

import bytes
import encoding.base64
import errors
import io
import slices
import strings

// A Block represents a PEM encoded structure.
// The encoded form is:
// -----BEGIN Type-----
// Headers
// base64-encoded Bytes
// -----END Type-----
// where `Block.headers` is a possibly empty sequence of Key: Value lines.
export struct Block {
    export type: string,
    export headers: {string: string},
    export bytes: [byte],
}

// get_line results the first \r\n or \n delineated line from the given byte
// array. The line does not include trailing whitespace or the trailing new
//line bytes. The remainder of the byte array (also not including the new line
// bytes) is also returned and this will always be smaller than the original
// argument.
function get_line(data: [byte]) -> ([byte], [byte], integer) {
    let mutable i = bytes::index_byte(data, '\n')
    let mutable j: integer = 0
    if i < 0 {
        i = data.length()
        j = i
    } else {
        j = i + 1
        if i > 0 and data[i - 1] == '\r' {
            i -= 1
        }
    }
    return (bytes::trim_right(data[0..<i], " \t"), data[j..], j)
}

// remove_spaces_and_tabs returns a copy of its input with all spaces and tabs
// removed, if there were any. Otherwise, the input is returned unchanged.
// The base64 decoder already skips newline characters, so we don't need to
// filter them out here.
function remove_spaces_and_tabs(data: [byte]) -> [byte] {
    if not bytes::contains_any(data, " \t") {
        return data
    }
    let mutable result = ([byte])::with_length(data.length())
    let mutable n = 0
    for b in data {
        if b == ' ' or b == '\t' {
            continue
        }
        result[n] = b
        n += 1
    }
    return result[0..<n]
}

let pem_start = "\n-----BEGIN " as [byte]

let pem_end = "\n-----END " as [byte]

let pem_end_of_line = "-----" as [byte]

let colon = ":" as [byte]

// decode will find the next PEM formatted block (certificate, private key
// etc) in the input. It returns that block and the remainder of the input. If
// no PEM data is found, p is nil and the whole of the input is returned in
// rest. Blocks must start at the beginning of a line and end at the end of a line.
export function decode(data: [byte]) -> (&Block, [byte]) {
    let mutable p: &Block = nil
    let mutable rest: [byte] = nil
    rest = data
    let mutable end_trailer_index = 0
    loop {
        if end_trailer_index < 0 or end_trailer_index > rest.length() {
            return (nil, data)
        }
        rest = rest[end_trailer_index..]
        let mutable end_index = bytes::index(rest, pem_end)
        if end_index < 0 {
            return (nil, data)
        }
        end_trailer_index = end_index + pem_end.length()
        let begin_index = bytes::last_index(rest[..<end_index], pem_start[1..])
        if begin_index < 0 or (begin_index > 0 and rest[begin_index - 1] != '\n') {
            continue
        }
        rest = rest[begin_index + pem_start.length() - 1..]
        end_index -= begin_index + pem_start.length() - 1
        end_trailer_index -= begin_index + pem_start.length() - 1
        let mutable type_line: [byte] = nil
        let mutable consumed: integer = 0
        (type_line, rest, consumed) = get_line(rest)
        end_index -= consumed
        end_trailer_index -= consumed
        if not bytes::has_suffix(type_line, pem_end_of_line) {
            continue
        }
        type_line = type_line[0..<type_line.length() - pem_end_of_line.length()]
        p = &Block { headers: ({string: string})::new(), type: type_line as string }
        loop {
            if rest.length() == 0 {
                return (nil, data)
            }
            let (line, next, consumed) = get_line(rest)
            let (mutable key, mutable val, ok) = bytes::cut(line, colon)
            if not ok {
                break
            }
            key = bytes::trim_space(key)
            val = bytes::trim_space(val)
            p.headers[key as string] = val as string
            rest = next
            end_index -= consumed
            end_trailer_index -= consumed
        }
        if p.headers.length() > 0 and end_index < 0 {
            continue
        }
        let mutable end_trailer = rest[end_trailer_index..]
        let end_trailer_len = type_line.length() + pem_end_of_line.length()
        if end_trailer.length() < end_trailer_len {
            continue
        }
        let rest_of_end_line = end_trailer[end_trailer_len..]
        end_trailer = end_trailer[..<end_trailer_len]
        if not bytes::has_prefix(end_trailer, type_line) or not bytes::has_suffix(end_trailer, pem_end_of_line) {
            continue
        }
        {
            let (s, _, _) = get_line(rest_of_end_line)
            if s.length() != 0 {
                continue
            }
        }
        p.bytes = ([byte])::with_length(0)
        if end_index > 0 {
            let base64_data = remove_spaces_and_tabs(rest[..<end_index])
            p.bytes = ([byte])::with_length(base64::std_encoding.decoded_len(base64_data.length()))
            let (n, err) = base64::std_encoding.decode(p.bytes, base64_data)
            if err != nil {
                continue
            }
            p.bytes = p.bytes[..<n]
        }
        (_, rest, _) = get_line(rest[end_index + pem_end.length() - 1..])
        return (p, rest)
    }
}

const PEM_LINE_LENGTH = 64

struct LineBreaker {
    line: [byte; PEM_LINE_LENGTH],
    used: integer,
    out: io::Writer,
}

let nl: [byte] = ['\n']

export function (mutable l: &LineBreaker).write(b: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if l.used + b.length() < PEM_LINE_LENGTH {
        l.line[l.used..].copy_from(b)
        l.used += b.length()
        return (b.length(), nil)
    }
    (n, err) = l.out.write(l.line[0..<l.used])
    if err != nil {
        return (n, err)
    }
    let excess = PEM_LINE_LENGTH - l.used
    l.used = 0
    (n, err) = l.out.write(b[0..<excess])
    if err != nil {
        return (n, err)
    }
    (n, err) = l.out.write(nl)
    if err != nil {
        return (n, err)
    }
    return l.write(b[excess..])
}

export function (l: &LineBreaker).close() -> Error {
    let mutable err: Error = nil
    if l.used > 0 {
        (_, err) = l.out.write(l.line[0..<l.used])
        if err != nil {
            return err
        }
        (_, err) = l.out.write(nl)
    }
    return err
}

function write_header(out: io::Writer, k: string, v: string) -> Error {
    let (_, err) = out.write((k + ": " + v + "\n") as [byte])
    return err
}

// encode writes the PEM encoding of b to out.
export function encode(out: io::Writer, b: &Block) -> Error {
    for k in b.headers.keys() {
        if strings::contains(k, ":") {
            return errors::new("pem: cannot encode a header key that contains a colon")
        }
    }
    {
        let (_, err) = out.write(pem_start[1..])
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = out.write((b.type + "-----\n") as [byte])
        if err != nil {
            return err
        }
    }
    if b.headers.length() > 0 {
        const PROC_TYPE = "Proc-Type"
        let mutable h = ([string])::with_capacity(b.headers.length())
        let mutable has_proc_type = false
        for k in b.headers.keys() {
            if k == PROC_TYPE {
                has_proc_type = true
                continue
            }
            h = h.appending(k)
        }
        if has_proc_type {
            {
                let err = write_header(out, PROC_TYPE, b.headers[PROC_TYPE])
                if err != nil {
                    return err
                }
            }
        }
        slices::sort(h)
        for k in h {
            {
                let err = write_header(out, k, b.headers[k])
                if err != nil {
                    return err
                }
            }
        }
        {
            let (_, err) = out.write(nl)
            if err != nil {
                return err
            }
        }
    }
    let mutable breaker = LineBreaker {}
    breaker.out = out
    let b64 = base64::new_encoder(base64::std_encoding, &breaker)
    {
        let (_, err) = b64.write(b.bytes)
        if err != nil {
            return err
        }
    }
    {
        let err = b64.close()
        if err != nil {
            return err
        }
    }
    {
        let err = breaker.close()
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = out.write(pem_end[1..])
        if err != nil {
            return err
        }
    }
    let (_, err) = out.write((b.type + "-----\n") as [byte])
    return err
}

// encode_to_memory returns the PEM encoding of b.
// If b has invalid headers and cannot be encoded,
// EncodeToMemory returns nil. If it is important to
// report details about this error case, use `encode` instead.
export function encode_to_memory(b: &Block) -> [byte] {
    let mutable buf = bytes::Buffer {}
    {
        let err = encode(&buf, b)
        if err != nil {
            return nil
        }
    }
    return buf.bytes()
}
