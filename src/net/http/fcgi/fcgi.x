// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package fcgi implements the FastCGI protocol.
//
// See https://fast-cgi.github.io/ for an unofficial mirror of the
// original documentation.
//
// Currently only the responder role is supported.

// Translated from go1.27.5 src/net/http/fcgi/fcgi.go
module fcgi

import bufio
import bytes
import encoding.binary
import errors
import io
import sync

// RecType is a record type, as defined by
// https://web.archive.org/web/20150420080736/http://www.fastcgi.com/drupal/node/6?q=node/22#S8
type RecType = uint8

const TYPE_BEGIN_REQUEST: RecType = 1

const TYPE_ABORT_REQUEST: RecType = 2

const TYPE_END_REQUEST: RecType = 3

const TYPE_PARAMS: RecType = 4

const TYPE_STDIN: RecType = 5

const TYPE_STDOUT: RecType = 6

const TYPE_STDERR: RecType = 7

const TYPE_DATA: RecType = 8

const TYPE_GET_VALUES: RecType = 9

const TYPE_GET_VALUES_RESULT: RecType = 10

const TYPE_UNKNOWN_TYPE: RecType = 11

// keep the connection between web-server and responder open after request
const FLAG_KEEP_CONN = 1

const MAX_WRITE = 65535

const MAX_PAD = 255

const ROLE_RESPONDER = 1

const ROLE_AUTHORIZER = 2

const ROLE_FILTER = 3

const STATUS_REQUEST_COMPLETE = 0

const STATUS_CANT_MULTIPLEX = 1

const STATUS_OVERLOADED = 2

const STATUS_UNKNOWN_ROLE = 3

struct Header {
    export version: uint8,
    export type: RecType,
    export id: uint16,
    export content_length: uint16,
    export padding_length: uint8,
    export reserved: uint8,
}

struct BeginRequest {
    role: uint16,
    flags: uint8,
    reserved: [uint8; 5],
}

function (mutable br: &BeginRequest).read(content: [byte]) -> Error {
    if content.length() != 8 {
        return errors::new("fcgi: invalid begin request record")
    }
    br.role = binary::big_endian.uint16(content)
    br.flags = content[2]
    return nil
}

// for padding so we don't have to allocate all the time
// not synchronized because we don't care what the contents are
let mutable pad: [byte; 255] = ([byte; 255])::zero()

function (mutable h: &Header).init(rec_type: RecType, req_id: uint16, content_length: integer) {
    h.version = 1
    h.type = rec_type
    h.id = req_id
    h.content_length = content_length as uint16
    h.padding_length = (-content_length & 7) as uint8
}

// Conn sends records over rwc
struct Conn {
    mutex: sync::Mutex,
    rwc: io::ReadWriteCloser,
    close_err: Error,
    closed: boolean,
    buf: bytes::Buffer,
    h: Header,
}

function new_conn(rwc: io::ReadWriteCloser) -> &Conn {
    return &Conn { rwc: rwc }
}

// Conn.close closes the conn if it is not already closed.
export function (mutable c: &Conn).close() -> Error {
    c.mutex.lock()
    defer c.mutex.unlock()
    if not c.closed {
        c.close_err = c.rwc.close()
        c.closed = true
    }
    return c.close_err
}

struct Record {
    h: Header,
    buf: [byte; 65790],
}

function (mutable rec: &Record).read(r: io::Reader) -> Error {
    let mutable err: Error = nil
    {
        err = binary::read(r, binary::big_endian, &rec.h)
        if err != nil {
            return err
        }
    }
    if rec.h.version != 1 {
        return errors::new("fcgi: invalid header version")
    }
    let n = (rec.h.content_length as integer) + (rec.h.padding_length as integer)
    {
        (_, err) = io::read_full(r, rec.buf[..<n])
        if err != nil {
            return err
        }
    }
    return nil
}

function (r: &Record).content() -> [byte] {
    return r.buf[..<r.h.content_length]
}

// Conn.write_record writes and sends a single record.
function (mutable c: &Conn).write_record(rec_type: RecType, req_id: uint16, b: [byte]) -> Error {
    c.mutex.lock()
    defer c.mutex.unlock()
    c.buf.reset()
    c.h.init(rec_type, req_id, b.length())
    {
        let err = binary::write(&c.buf, binary::big_endian, c.h)
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = c.buf.write(b)
        if err != nil {
            return err
        }
    }
    {
        let (_, err) = c.buf.write(pad[..<c.h.padding_length])
        if err != nil {
            return err
        }
    }
    let (_, err) = c.rwc.write(c.buf.bytes())
    return err
}

function (mutable c: &Conn).write_end_request(req_id: uint16, app_status: integer, protocol_status: uint8) -> Error {
    let mutable b = ([byte])::with_length(8)
    binary::big_endian.put_uint32(b, app_status as uint32)
    b[4] = protocol_status
    return c.write_record(TYPE_END_REQUEST, req_id, b)
}

function (c: &Conn).write_pairs(rec_type: RecType, req_id: uint16, pairs: {string: string}) -> Error {
    let mutable w = new_writer(c, rec_type, req_id)
    let b = ([byte])::with_length(8)
    for (k, v) in pairs {
        let mutable n = encode_size(b, k.length() as uint32)
        n += encode_size(b[n..], v.length() as uint32)
        {
            let (_, err) = w.writer.write(b[..<n])
            if err != nil {
                return err
            }
        }
        {
            let (_, err) = w.writer.write_string(k)
            if err != nil {
                return err
            }
        }
        {
            let (_, err) = w.writer.write_string(v)
            if err != nil {
                return err
            }
        }
    }
    return w.close()
}

function read_size(s: [byte]) -> (uint32, integer) {
    if s.length() == 0 {
        return (0, 0)
    }
    let mutable size = s[0] as uint32
    let mutable n = 1
    if size & (1 << 7) != 0 {
        if s.length() < 4 {
            return (0, 0)
        }
        n = 4
        size = binary::big_endian.uint32(s)
        size &= ~((1 << 31) as uint32)
    }
    return (size, n)
}

function read_string(s: [byte], size: uint32) -> string {
    if size > s.length() as uint32 {
        return ""
    }
    return s[..<size] as string
}

function encode_size(mutable b: [byte], mutable size: uint32) -> integer {
    if size > 127 {
        size |= 1 << 31
        binary::big_endian.put_uint32(b, size)
        return 4
    }
    b[0] = size as byte
    return 1
}

// BufWriter encapsulates bufio.Writer but also closes the underlying stream when
// Closed.
struct BufWriter {
    closer: io::Closer,
    export writer: &bufio::Writer,
}

export function (self_recv: BufWriter).available() -> integer {
    return self_recv.writer.available()
}

export function (self_recv: BufWriter).available_buffer() -> [byte] {
    return self_recv.writer.available_buffer()
}

export function (self_recv: BufWriter).buffered() -> integer {
    return self_recv.writer.buffered()
}

export function (self_recv: BufWriter).flush() -> Error {
    return self_recv.writer.flush()
}

export function (self_recv: BufWriter).read_from(r: io::Reader) -> (int64, Error) {
    return self_recv.writer.read_from(r)
}

export function (self_recv: BufWriter).reset(w: io::Writer) {
    self_recv.writer.reset(w)
}

export function (self_recv: BufWriter).size() -> integer {
    return self_recv.writer.size()
}

export function (self_recv: BufWriter).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

export function (self_recv: BufWriter).write_byte(c: byte) -> Error {
    return self_recv.writer.write_byte(c)
}

export function (self_recv: BufWriter).write_rune(r: int32) -> (integer, Error) {
    return self_recv.writer.write_rune(r)
}

export function (self_recv: BufWriter).write_string(s: string) -> (integer, Error) {
    return self_recv.writer.write_string(s)
}

export function (mutable w: &BufWriter).close() -> Error {
    {
        let err = w.writer.flush()
        if err != nil {
            w.closer.close()
            return err
        }
    }
    return w.closer.close()
}

function new_writer(c: &Conn, rec_type: RecType, req_id: uint16) -> &BufWriter {
    let s = &StreamWriter { c: c, rec_type: rec_type, req_id: req_id }
    let w = bufio::new_writer_size(s, MAX_WRITE)
    return &BufWriter { closer: s, writer: w }
}

// StreamWriter abstracts out the separation of a stream into discrete records.
// It only writes maxWrite bytes at a time.
struct StreamWriter {
    c: &Conn,
    rec_type: RecType,
    req_id: uint16,
}

export function (mutable w: &StreamWriter).write(mutable p: [byte]) -> (integer, Error) {
    let mutable nn = 0
    while p.length() > 0 {
        let mutable n = p.length()
        if n > MAX_WRITE {
            n = MAX_WRITE
        }
        {
            let err = w.c.write_record(w.rec_type, w.req_id, p[..<n])
            if err != nil {
                return (nn, err)
            }
        }
        nn += n
        p = p[n..]
    }
    return (nn, nil)
}

export function (mutable w: &StreamWriter).close() -> Error {
    return w.c.write_record(w.rec_type, w.req_id, nil)
}
