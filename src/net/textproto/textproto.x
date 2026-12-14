// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package textproto implements generic support for text-based request/response
// protocols in the style of HTTP, NNTP, and SMTP.
//
// This package enforces the HTTP/1.1 character set defined by
// RFC 9112 for header keys and values.
//
// The package provides:
//
// [Error], which represents a numeric error response from
// a server.
//
// [Pipeline], to manage pipelined requests and responses
// in a client.
//
// [Reader], to read numeric response code lines,
// key: value headers, lines wrapped with leading spaces
// on continuation lines, and whole text blocks ending
// with a dot on a line by itself.
//
// [Writer], to write dot-encoded text blocks.
//
// [Conn], a convenient packaging of [Reader], [Writer], and [Pipeline] for use
// with a single network connection.

// Translated from go1.27.5 src/net/textproto/textproto.go
module textproto

import bufio
import fmt
import io
import net

// An Error represents a numeric error response from a server.
export struct ErrorValue {
    export code: integer,
    export msg: string,
}

export function (e: &ErrorValue).error() -> string {
    return fmt::sprintf("%03d %q", e.code, e.msg)
}

// A ProtocolError describes a protocol violation such
// as an invalid response or a hung-up connection.
export type ProtocolError = string

export function (p: ProtocolError).error() -> string {
    return p as string
}

// A Conn represents a textual network protocol connection.
// It consists of a `Reader` and `Writer` to manage I/O
// and a `Pipeline` to sequence concurrent requests on the connection.
// These embedded types carry methods with them;
// see the documentation of those types for details.
export struct Conn {
    export reader: Reader,
    export writer: Writer,
    export pipeline: Pipeline,
    conn: io::ReadWriteCloser,
}

export function (self_recv: &Conn).dot_reader() -> io::Reader {
    return self_recv.reader.dot_reader()
}

export function (self_recv: &Conn).dot_writer() -> io::WriteCloser {
    return self_recv.writer.dot_writer()
}

export function (self_recv: &Conn).end_request(id: uint) {
    self_recv.pipeline.end_request(id)
}

export function (self_recv: &Conn).end_response(id: uint) {
    self_recv.pipeline.end_response(id)
}

export function (self_recv: &Conn).next() -> uint {
    return self_recv.pipeline.next()
}

export function (self_recv: &Conn).printf_line(format: string, args: any...) -> Error {
    return self_recv.writer.printf_line(format, args...)
}

export function (self_recv: &Conn).read_code_line(expect_code: integer) -> (integer, string, Error) {
    return self_recv.reader.read_code_line(expect_code)
}

export function (self_recv: &Conn).read_continued_line() -> (string, Error) {
    return self_recv.reader.read_continued_line()
}

export function (self_recv: &Conn).read_continued_line_bytes() -> ([byte], Error) {
    return self_recv.reader.read_continued_line_bytes()
}

export function (self_recv: &Conn).read_dot_bytes() -> ([byte], Error) {
    return self_recv.reader.read_dot_bytes()
}

export function (self_recv: &Conn).read_dot_lines() -> ([string], Error) {
    return self_recv.reader.read_dot_lines()
}

export function (self_recv: &Conn).read_line() -> (string, Error) {
    return self_recv.reader.read_line()
}

export function (self_recv: &Conn).read_line_bytes() -> ([byte], Error) {
    return self_recv.reader.read_line_bytes()
}

export function (self_recv: &Conn).read_mime_header() -> (MIMEHeader, Error) {
    return self_recv.reader.read_mime_header()
}

export function (self_recv: &Conn).read_response(expect_code: integer) -> (integer, string, Error) {
    return self_recv.reader.read_response(expect_code)
}

export function (self_recv: &Conn).start_request(id: uint) {
    self_recv.pipeline.start_request(id)
}

export function (self_recv: &Conn).start_response(id: uint) {
    self_recv.pipeline.start_response(id)
}

function (self_recv: &Conn).read_code_line_inner(expect_code: integer) -> (integer, boolean, string, Error) {
    return self_recv.reader.read_code_line_inner(expect_code)
}

function (self_recv: &Conn).read_continued_line_slice(lim: int64, validate_first_line: ([byte]) -> Error) -> ([byte], Error) {
    return self_recv.reader.read_continued_line_slice(lim, validate_first_line)
}

function (self_recv: &Conn).read_line_slice(lim: int64) -> ([byte], Error) {
    return self_recv.reader.read_line_slice(lim)
}

function (self_recv: &Conn).skip_space() -> integer {
    return self_recv.reader.skip_space()
}

function (self_recv: &Conn).upcoming_header_keys() -> integer {
    return self_recv.reader.upcoming_header_keys()
}

// new_conn returns a new `Conn` using conn for I/O.
export function new_conn(conn: io::ReadWriteCloser) -> &Conn {
    return &Conn { reader: Reader { r: bufio::new_reader(conn) }, writer: Writer { w: bufio::new_writer(conn) }, conn: conn }
}

// Conn.close closes the connection.
export function (c: &Conn).close() -> Error {
    return c.conn.close()
}

// dial connects to the given address on the given network using `net::dial`
// and then returns a new `Conn` for the connection.
export function dial(network: string, addr: string) -> (&Conn, Error) {
    let (c, err) = net::dial(network, addr)
    if err != nil {
        return (nil, err)
    }
    return (new_conn(c), nil)
}

// Conn.cmd is a convenience method that sends a command after
// waiting its turn in the pipeline. The command text is the
// result of formatting format with args and appending \r\n.
// Cmd returns the id of the command, for use with StartResponse and EndResponse.
// For example, a client might run a HELP command that returns a dot-body
// by using:
// id, err := c.Cmd("HELP")
// if err != nil {
// return nil, err
// }
// c.StartResponse(id)
// defer c.EndResponse(id)
// if _, _, err = c.ReadCodeLine(110); err != nil {
// return nil, err
// }
// text, err := c.ReadDotBytes()
// if err != nil {
// return nil, err
// }
// return c.ReadCodeLine(250)
export function (mutable c: &Conn).cmd(format: string, args: [any]...) -> (uint, Error) {
    let mutable id: uint = 0
    let mutable err: Error = nil
    id = c.pipeline.next()
    c.pipeline.start_request(id)
    err = c.writer.printf_line(format, args...)
    c.pipeline.end_request(id)
    if err != nil {
        return (0, err)
    }
    return (id, nil)
}

// trim_string returns s without leading and trailing ASCII space.
export function trim_string(mutable s: string) -> string {
    while s.length() > 0 and is_ascii_space(s[0]) {
        s = s[1..]
    }
    while s.length() > 0 and is_ascii_space(s[s.length() - 1]) {
        s = s[..<s.length() - 1]
    }
    return s
}

// trim_bytes returns b without leading and trailing ASCII space.
export function trim_bytes(mutable b: [byte]) -> [byte] {
    while b.length() > 0 and is_ascii_space(b[0]) {
        b = b[1..]
    }
    while b.length() > 0 and is_ascii_space(b[b.length() - 1]) {
        b = b[..<b.length() - 1]
    }
    return b
}

function is_ascii_space(b: byte) -> boolean {
    return b == ' ' or b == '\t' or b == '\n' or b == '\r'
}

function is_ascii_letter(mutable b: byte) -> boolean {
    b |= 0x20
    return 'a' <= b and b <= 'z'
}
