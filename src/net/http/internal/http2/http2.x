// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package http2 implements the HTTP/2 protocol.
//
// This package is low-level and intended to be used directly by very
// few people. Most users will use it indirectly through the automatic
// use by the net/http package (from Go 1.6 and later).
// For use in earlier Go versions see ConfigureServer. (Transport support
// requires Go 1.6 or later)
//
// See https://http2.github.io/ for more information on HTTP/2.

// X 0.0.1 — src/net/http/internal/http2/http2.x
module http2

import bufio
import crypto.tls
import errors
import fmt
import net
import os
import slices
import strconv
import strings
import sync
import time
import "golang.org/x/net/http/httpguts"

export let mutable verbose_logs: boolean

let mutable log_frame_writes_inner: boolean

let mutable log_frame_reads_inner: boolean

// Enabling extended CONNECT by causes browsers to attempt to use
// WebSockets-over-HTTP/2. This results in problems when the server's websocket
// package doesn't support extended CONNECT.
// Disable extended CONNECT by default for now.
// Issue #71128.
let mutable disable_extended_connect_protocol = true

let in_tests = false

function init() {
    let e = os::getenv("GODEBUG")
    if strings::contains(e, "http2debug=1") {
        verbose_logs = true
    }
    if strings::contains(e, "http2debug=2") {
        verbose_logs = true
        log_frame_writes_inner = true
        log_frame_reads_inner = true
    }
    if strings::contains(e, "http2xconnect=1") {
        disable_extended_connect_protocol = false
    }
}

// CLIENT_PREFACE is the string that must be sent by new
// connections from clients.
export const CLIENT_PREFACE = "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n"

// SETTINGS_MAX_FRAME_SIZE default
// https://httpwg.org/specs/rfc7540.html#rfc.section.6.5.2
const INITIAL_MAX_FRAME_SIZE = 16384

// NEXT_PROTO_TLS is the NPN/ALPN protocol negotiated during
// HTTP/2's TLS setup.
export const NEXT_PROTO_TLS = "h2"

// https://httpwg.org/specs/rfc7540.html#SettingValues
const INITIAL_HEADER_TABLE_SIZE_inner = 4096

const INITIAL_WINDOW_SIZE_inner = 65535

const DEFAULT_MAX_READ_FRAME_SIZE_inner = 1 << 20

let client_preface = CLIENT_PREFACE as [byte]

type StreamState_inner = integer

const STATE_IDLE_inner: StreamState_inner = 0

const STATE_OPEN_inner: StreamState_inner = 1

const STATE_HALF_CLOSED_LOCAL_inner: StreamState_inner = 2

const STATE_HALF_CLOSED_REMOTE_inner: StreamState_inner = 3

const STATE_CLOSED_inner: StreamState_inner = 4

let state_name = ([string; 5]) { "Idle", "Open", "HalfClosedLocal", "HalfClosedRemote", "Closed" }

export function (st: StreamState_inner).string() -> string {
    return state_name[st]
}

// Setting is a setting parameter: which setting it is, and its value.
export struct Setting {
    export id: SettingID,
    export val: uint32,
}

export function (s: Setting).string() -> string {
    return fmt::sprintf("[%v = %d]", s.id, s.val)
}

// Setting.valid reports whether the setting is valid.
export function (s: Setting).valid() -> Error {
    when s.id is {
        SETTING_ENABLE_PUSH => {
            if s.val != 1 and s.val != 0 {
                return ERR_CODE_PROTOCOL as ConnectionError
            }
        }
        SETTING_INITIAL_WINDOW_SIZE => {
            if s.val > (1 << 31) - 1 {
                return ERR_CODE_FLOW_CONTROL as ConnectionError
            }
        }
        SETTING_MAX_FRAME_SIZE => {
            if s.val < 16384 or s.val > (1 << 24) - 1 {
                return ERR_CODE_PROTOCOL as ConnectionError
            }
        }
        SETTING_ENABLE_CONNECT_PROTOCOL => {
            if s.val != 1 and s.val != 0 {
                return ERR_CODE_PROTOCOL as ConnectionError
            }
        }
    }
    return nil
}

// A SettingID is an HTTP/2 setting as defined in
// https://httpwg.org/specs/rfc7540.html#iana-settings
export type SettingID = uint16

export const SETTING_HEADER_TABLE_SIZE: SettingID = 0x1

export const SETTING_ENABLE_PUSH: SettingID = 0x2

export const SETTING_MAX_CONCURRENT_STREAMS: SettingID = 0x3

export const SETTING_INITIAL_WINDOW_SIZE: SettingID = 0x4

export const SETTING_MAX_FRAME_SIZE: SettingID = 0x5

export const SETTING_MAX_HEADER_LIST_SIZE: SettingID = 0x6

export const SETTING_ENABLE_CONNECT_PROTOCOL: SettingID = 0x8

export const SETTING_NO_RFC7540_PRIORITIES: SettingID = 0x9

let setting_name: {SettingID: string} = {
    SETTING_HEADER_TABLE_SIZE: "HEADER_TABLE_SIZE",
    SETTING_ENABLE_PUSH: "ENABLE_PUSH",
    SETTING_MAX_CONCURRENT_STREAMS: "MAX_CONCURRENT_STREAMS",
    SETTING_INITIAL_WINDOW_SIZE: "INITIAL_WINDOW_SIZE",
    SETTING_MAX_FRAME_SIZE: "MAX_FRAME_SIZE",
    SETTING_MAX_HEADER_LIST_SIZE: "MAX_HEADER_LIST_SIZE",
    SETTING_ENABLE_CONNECT_PROTOCOL: "ENABLE_CONNECT_PROTOCOL",
    SETTING_NO_RFC7540_PRIORITIES: "NO_RFC7540_PRIORITIES",
}

export function (s: SettingID).string() -> string {
    {
        let (v, ok) = setting_name[s]
        if ok {
            return v
        }
    }
    return fmt::sprintf("UNKNOWN_SETTING_%d", s as uint16)
}

// valid_wire_header_field_name reports whether v is a valid header field
// name (key). See httpguts.ValidHeaderName for the base rules.
// Further, http2 says:
// "Just as in HTTP/1.x, header field names are strings of ASCII
// characters that are compared in a case-insensitive
// fashion. However, header field names MUST be converted to
// lowercase prior to their encoding in HTTP/2. "
function valid_wire_header_field_name(v: string) -> boolean {
    if v.length() == 0 {
        return false
    }
    for r in v {
        if not httpguts::is_token_rune(r) {
            return false
        }
        if 'A' <= r and r <= 'Z' {
            return false
        }
    }
    return true
}

// TODO: avoid alloc when code is neither 200 nor 404.
function http_code_string(code: integer) -> string {
    when code is {
        200 => {
            return "200"
        }
        404 => {
            return "404"
        }
    }
    return strconv::itoa(code)
}

// A closeWaiter is like a sync.WaitGroup but only goes 1 to 0 (open to closed).
type CloseWaiter = Channel<struct {}>

// CloseWaiter.init makes a closeWaiter usable.
// It exists because so a closeWaiter value can be placed inside a
// larger struct and have the Mutex and Cond's memory in the same
// allocation.
export function (mutable cw: &CloseWaiter).init() {
    *cw = Channel<struct {}>::new()
}

// CloseWaiter.close marks the closeWaiter as closed and unblocks any waiters.
export function (cw: CloseWaiter).close() {
    (cw as Channel<struct {}>).close()
}

// CloseWaiter.wait waits for the closeWaiter to become closed.
export function (cw: CloseWaiter).wait() {
    cw.receive()
}

// BufferedWriter is a buffered writer that writes to w.
// Its buffered writer is lazily allocated as needed, to minimize
// idle memory usage with many connections.
struct BufferedWriter {
    _: Incomparable,
    conn: net::Conn,
    bw: &bufio::Writer,
    byte_timeout: time::Duration,
    werr: Error,
}

function new_buffered_writer(conn: net::Conn, timeout: time::Duration) -> &BufferedWriter {
    return &BufferedWriter { conn: conn, byte_timeout: timeout }
}

// BUF_WRITER_POOL_BUFFER_SIZE is the size of bufio.Writer's
// buffers created using bufWriterPool.
// TODO: pick a less arbitrary value? this is a bit under
// (3 x typical 1500 byte MTU) at least. Other than that,
// not much thought went into it.
const BUF_WRITER_POOL_BUFFER_SIZE = 4 << 10

let mutable buf_writer_pool = sync::Pool { new: function() -> any {
    return bufio::new_writer_size(nil, BUF_WRITER_POOL_BUFFER_SIZE)
} }

export function (mutable w: &BufferedWriter).available() -> integer {
    if w.bw == nil {
        return BUF_WRITER_POOL_BUFFER_SIZE
    }
    return w.bw.available()
}

export function (mutable w: &BufferedWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    if w.werr != nil {
        return (0, w.werr)
    }
    if w.bw == nil {
        let mutable bw = assert_as<&bufio::Writer>(buf_writer_pool.get())
        bw.reset(w as &BufferedWriterTimeoutWriter)
        w.bw = bw
    }
    (n, w.werr) = w.bw.write(p)
    return (n, w.werr)
}

export function (mutable w: &BufferedWriter).flush() -> Error {
    let mutable bw = w.bw
    if bw == nil {
        return nil
    }
    if w.werr != nil {
        return w.werr
    }
    w.werr = bw.flush()
    bw.reset(nil)
    buf_writer_pool.put(bw)
    w.bw = nil
    return w.werr
}

type BufferedWriterTimeoutWriter = BufferedWriter

export function (w: &BufferedWriterTimeoutWriter).write(p: [byte]) -> (integer, Error) {
    return write_with_byte_timeout(w.conn, w.byte_timeout, p)
}

// write_with_byte_timeout writes to conn.
// If more than timeout passes without any bytes being written to the connection,
// the write fails.
function write_with_byte_timeout(conn: net::Conn, timeout: time::Duration, p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    if timeout <= 0 {
        return conn.write(p)
    }
    loop {
        conn.set_write_deadline(time::now().add(timeout))
        let (nn, err) = conn.write(p[n..])
        n += nn
        if n == p.length() or nn == 0 or not errors::is(err, os::err_deadline_exceeded) {
            conn.set_write_deadline(time::Time {})
            return (n, err)
        }
    }
}

function must_uint31(v: int32) -> uint32 {
    if v < 0 or v > 2147483647 {
        panic("out of range")
    }
    return v as uint32
}

// body_allowed_for_status reports whether a given response status code
// permits a body. See RFC 7230, section 3.3.
function body_allowed_for_status(status: integer) -> boolean {
    when {
        status >= 100 and status <= 199 => {
            return false
        }
        status == 204 => {
            return false
        }
        status == 304 => {
            return false
        }
    }
    return true
}

struct HttpError {
    _: Incomparable,
    msg: string,
    timeout_field: boolean,
}

export function (e: &HttpError).error() -> string {
    return e.msg
}

export function (e: &HttpError).timeout() -> boolean {
    return e.timeout_field
}

export function (e: &HttpError).temporary() -> boolean {
    return true
}

let err_timeout: Error = &HttpError { msg: "http2: timeout awaiting response headers", timeout_field: true }

interface ConnectionStater {
    function connection_state() -> tls::ConnectionState
}

let mutable sorter_pool = sync::Pool { new: function() -> any {
    return &Sorter {}
} }

struct Sorter {
    v: [string],
}

// Sorter.keys returns the sorted keys of h.
// The returned slice is only valid until s used again or returned to
// its pool.
export function (mutable s: &Sorter).keys(h: Header) -> [string] {
    let mutable keys = s.v[..<0]
    for k in h.keys() {
        keys = keys.appending(k)
    }
    s.v = keys
    slices::sort(s.v)
    return keys
}

// Incomparable is a zero-width, non-comparable type. Adding it to a struct
// makes that struct also non-comparable, and generally doesn't add
// any size (as long as it's first).
type Incomparable = [() -> unit; 0]
