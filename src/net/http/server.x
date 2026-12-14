// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// HTTP server. See RFC 7230 through 7235.

// Translated from go1.27.5 src/net/http/server.go
module http

import bufio
import bytes
import context
import crypto.tls
import errors
import fmt
import internal.godebug
import io
import log
import maps
import math.rand.v2 as rand
import net
import net.http.internal
import net.textproto
import net.url
import net.url as urlpkg
import path
import runtime
import slices
import strconv
import strings
import sync
import sync.atomic
import time
import unsafe as _
import "golang.org/x/net/http/httpguts"

//go:linkname err_body_not_allowed net/http.ErrBodyNotAllowed
// err_body_not_allowed is returned by ResponseWriter.Write calls
// when the HTTP method or response code does not permit a
// body.
export let err_body_not_allowed = internal::err_body_not_allowed

//go:linkname err_hijacked net/http.ErrHijacked
// err_hijacked is returned by ResponseWriter.Write calls when
// the underlying connection has been hijacked using the
// Hijacker interface. A zero-byte write on a hijacked
// connection will return ErrHijacked without any other side
// effects.
export let err_hijacked = errors::new("http: connection has been hijacked")

//go:linkname err_content_length net/http.ErrContentLength
// err_content_length is returned by ResponseWriter.Write calls
// when a Handler set a Content-Length response header with a
// declared size and then attempted to write more bytes than
// declared.
export let err_content_length = errors::new("http: wrote more than the declared Content-Length")

//go:linkname err_write_after_flush net/http.ErrWriteAfterFlush
// Deprecated: ErrWriteAfterFlush is no longer returned by
// anything in the net/http package. Callers should not
// compare errors against this variable.
export let err_write_after_flush = errors::new("unused")

// A Handler responds to an HTTP request.
// `Handler.serve_http` should write reply headers and data to the `ResponseWriter`
// and then return. Returning signals that the request is finished; it
// is not valid to use the `ResponseWriter` or read from the
// `Request.body` after or concurrently with the completion of the
// ServeHTTP call.
// Depending on the HTTP client software, HTTP protocol version, and
// any intermediaries between the client and the Go server, it may not
// be possible to read from the `Request.body` after writing to the
// `ResponseWriter`. Cautious handlers should read the `Request.body`
// first, and then reply.
// Except for reading the body, handlers should not modify the
// provided Request.
// If ServeHTTP panics, the server (the caller of ServeHTTP) assumes
// that the effect of the panic was isolated to the active request.
// It recovers the panic, logs a stack trace to the server error log,
// and either closes the network connection or sends an HTTP/2
// RST_STREAM, depending on the HTTP protocol. To abort a handler so
// the client sees an interrupted response but the server doesn't log
// an error, panic with the value `err_abort_handler`.
export interface Handler {
    function serve_http(_: ResponseWriter, _: &Request)
}

// A ResponseWriter interface is used by an HTTP handler to
// construct an HTTP response.
// A ResponseWriter may not be used after `Handler.serve_http` has returned.
export interface ResponseWriter {
    function header() -> Header
    function write(_: [byte]) -> (integer, Error)
    function write_header(status_code: integer)
}

// The Flusher interface is implemented by ResponseWriters that allow
// an HTTP handler to flush buffered data to the client.
// The default HTTP/1.x and HTTP/2 `ResponseWriter` implementations
// support `Flusher`, but ResponseWriter wrappers may not. Handlers
// should always test for this ability at runtime.
// Note that even for ResponseWriters that support Flush,
// if the client is connected through an HTTP proxy,
// the buffered data may not reach the client until the response
// completes.
export interface Flusher {
    function flush()
}

// The Hijacker interface is implemented by ResponseWriters that allow
// an HTTP handler to take over the connection.
// The default `ResponseWriter` for HTTP/1.x connections supports
// Hijacker, but HTTP/2 connections intentionally do not.
// ResponseWriter wrappers may also not support Hijacker. Handlers
// should always test for this ability at runtime.
export interface Hijacker {
    function hijack() -> (net::Conn, &bufio::ReadWriter, Error)
}

// The CloseNotifier interface is implemented by ResponseWriters which
// allow detecting when the underlying connection has gone away.
// This mechanism can be used to cancel long operations on the server
// if the client has disconnected before the response is ready.
// Deprecated: the CloseNotifier interface predates Go's context package.
// New code should use `Request.context` instead.
export interface CloseNotifier {
    function close_notify() -> Channel<boolean>
}

//go:linkname server_context_key net/http.ServerContextKey
// server_context_key is a context key. It can be used in HTTP
// handlers with Context.Value to access the server that
// started the handler. The associated value will be of
// type *Server.
export let server_context_key = &ContextKey { name: "http-server" }

//go:linkname local_addr_context_key net/http.LocalAddrContextKey
// local_addr_context_key is a context key. It can be used in
// HTTP handlers with Context.Value to access the local
// address the connection arrived on.
// The associated value will be of type net.Addr.
export let local_addr_context_key = &ContextKey { name: "local-addr" }

// A conn represents the server side of an HTTP connection.
struct Conn {
    server: &Server,
    cancel_ctx: context::CancelFunc,
    rwc: net::Conn,
    remote_addr: string,
    tls_state: &tls::ConnectionState,
    werr: Error,
    r: &ConnReader,
    bufr: &bufio::Reader,
    bufw: &bufio::Writer,
    last_method: string,
    cur_req: atomic::Pointer<Response_inner>,
    cur_state: atomic::Uint64,
    mu: sync::Mutex,
    hijackedv: boolean,
}

function (mutable c: &Conn).hijacked() -> boolean {
    c.mu.lock()
    defer c.mu.unlock()
    return c.hijackedv
}

// c.mu must be held.
function (mutable c: &Conn).hijack_locked() -> (net::Conn, &bufio::ReadWriter, Error) {
    let mutable rwc: net::Conn = nil
    let mutable buf: &bufio::ReadWriter = nil
    let err: Error = nil
    if c.hijackedv {
        return (nil, nil, err_hijacked)
    }
    c.r.abort_pending_read()
    c.hijackedv = true
    rwc = c.rwc
    rwc.set_deadline(time::Time {})
    if c.r.has_byte {
        {
            let (_, err) = c.bufr.peek(c.bufr.buffered() + 1)
            if err != nil {
                return (nil, nil, fmt::errorf("unexpected Peek failure reading buffered byte: %v", err))
            }
        }
    }
    c.bufw.reset(rwc)
    buf = bufio::new_read_writer(c.bufr, c.bufw)
    c.set_state(rwc, STATE_HIJACKED, RUN_HOOKS)
    return (rwc, buf, err)
}

// This should be >= 512 bytes for DetectContentType,
// but otherwise it's somewhat arbitrary.
const BUFFER_BEFORE_CHUNKING_SIZE = 2048

// ChunkWriter writes to a response's conn buffer, and is the writer
// wrapped by the response.w buffered writer.
// chunkWriter also is responsible for finalizing the Header, including
// conditionally setting the Content-Type and setting a Content-Length
// in cases where the handler's final output is smaller than the buffer
// size. It also conditionally adds chunk headers, when in chunking mode.
// See the comment above (*response).Write for the entire write flow.
struct ChunkWriter {
    res: &Response_inner,
    header: Header,
    wrote_header: boolean,
    chunking: boolean,
}

let crlf = "\r\n" as [byte]

//go:linkname colon_space net/http.colonSpace
let colon_space = ": " as [byte]

export function (mutable cw: &ChunkWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if not cw.wrote_header {
        cw.write_header(p)
    }
    if cw.res.req.method == "HEAD" {
        return (p.length(), nil)
    }
    if cw.chunking {
        (_, err) = fmt::fprintf(cw.res.conn.bufw, "%x\r\n", p.length())
        if err != nil {
            cw.res.conn.rwc.close()
            return (n, err)
        }
    }
    (n, err) = cw.res.conn.bufw.write(p)
    if cw.chunking and err == nil {
        (_, err) = cw.res.conn.bufw.write(crlf)
    }
    if err != nil {
        cw.res.conn.rwc.close()
    }
    return (n, err)
}

function (mutable cw: &ChunkWriter).flush() -> Error {
    if not cw.wrote_header {
        cw.write_header(nil)
    }
    return cw.res.conn.bufw.flush()
}

function (mutable cw: &ChunkWriter).close() {
    if not cw.wrote_header {
        cw.write_header(nil)
    }
    if cw.chunking {
        let mutable bw = cw.res.conn.bufw
        bw.write_string("0\r\n")
        {
            let trailers = cw.res.final_trailers()
            if trailers != nil {
                trailers.write(bw)
            }
        }
        bw.write_string("\r\n")
    }
}

// A response represents the server side of an HTTP response.
struct Response_inner {
    conn: &Conn,
    req: &Request,
    req_body: &Body,
    cancel_ctx: context::CancelFunc,
    wrote_header: boolean,
    wants10_keep_alive: boolean,
    wants_close: boolean,
    ec_reader: &ExpectContinueReader,
    write_continue_mu: sync::Mutex,
    can_write_continue: atomic::Bool,
    w: &bufio::Writer,
    cw: ChunkWriter,
    handler_header: Header,
    called_header: boolean,
    written: int64,
    content_length: int64,
    status: integer,
    close_after_reply: boolean,
    full_duplex: boolean,
    request_body_limit_hit: atomic::Bool,
    trailers: [string],
    handler_done: atomic::Bool,
    date_buf: [byte; TIME_FORMAT.length()],
    clen_buf: [byte; 10],
    status_buf: [byte; 3],
    lazy_close_notify_mu: sync::Mutex,
    close_notify_ch: Channel<boolean>,
    close_notify_triggered: boolean,
}

export function (c: &Response_inner).set_read_deadline(deadline: time::Time) -> Error {
    return c.conn.rwc.set_read_deadline(deadline)
}

export function (c: &Response_inner).set_write_deadline(deadline: time::Time) -> Error {
    return c.conn.rwc.set_write_deadline(deadline)
}

export function (mutable c: &Response_inner).enable_full_duplex() -> Error {
    c.full_duplex = true
    return nil
}

// TRAILER_PREFIX is a magic prefix for `ResponseWriter.header` map keys
// that, if present, signals that the map entry is actually for
// the response trailers, and not the response headers. The prefix
// is stripped after the ServeHTTP call finishes and the values are
// sent in the trailers.
// This mechanism is intended only for trailers that are not known
// prior to the headers being written. If the set of trailers is fixed
// or known before the header is written, the normal Go trailers mechanism
// is preferred:
// https://pkg.go.dev/net/http#ResponseWriter
// https://pkg.go.dev/net/http#example-ResponseWriter-Trailers
export const TRAILER_PREFIX = "Trailer:"

// Response.final_trailers is called after the Handler exits and returns a non-nil
// value if the Handler set any trailers.
function (w: &Response_inner).final_trailers() -> Header {
    let mutable t: Header = nil
    for (k, vv) in w.handler_header {
        {
            let (kk, found) = strings::cut_prefix(k, TRAILER_PREFIX)
            if found {
                if t == nil {
                    t = Header::new()
                }
                t[kk] = vv
            }
        }
    }
    for k in w.trailers {
        if t == nil {
            t = Header::new()
        }
        for v in w.handler_header[k] {
            t.add(k, v)
        }
    }
    return t
}

// Response.declare_trailer is called for each Trailer header when the
// response header is written. It notes that a header will need to be
// written in the trailers at the end of the response.
function (mutable w: &Response_inner).declare_trailer(mutable k: string) {
    k = canonical_header_key(k)
    if not httpguts::valid_trailer_header(k) {
        return
    }
    w.trailers = w.trailers.appending(k)
}

// Response.request_too_large is called by maxBytesReader when too much input has
// been read from the client.
function (mutable w: &Response_inner).request_too_large() {
    w.request_body_limit_hit.store(true)
}

// Response.disable_write_continue stops Request.Body.Read from sending an automatic
// 100 Continue. As the name implies, it is only useful when the request
// expects a 100 Continue and the body is wrapped in an expectContinueReader;
// otherwise, it is a no-op.
// If a 100-Continue is being written, it waits for it to complete before
// continuing. If skipDrain is true, it also prevents the server from draining
// the request body and flags the connection to be closed after the reply, as
// the client will never send the body.
function (mutable w: &Response_inner).disable_write_continue(skip_drain: boolean) {
    if w.ec_reader == nil {
        return
    }
    w.write_continue_mu.lock()
    if w.can_write_continue.load() {
        w.can_write_continue.store(false)
        if skip_drain {
            w.close_after_reply = true
            w.ec_reader.closed.store(true)
        }
    }
    w.write_continue_mu.unlock()
}

// WriterOnly hides an io.Writer value's optional ReadFrom method
// from io.Copy.
struct WriterOnly {
    export writer: io::Writer,
}

export function (self_recv: WriterOnly).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

// Response.read_from is here to optimize copying from an `&os::File` regular file
// to a `&net::TCPConn` with sendfile, or from a supported src type such
// as a *net.TCPConn on Linux with splice.
export function (mutable w: &Response_inner).read_from(mutable src: io::Reader) -> (int64, Error) {
    let mutable n: int64 = 0
    let mutable err: Error = nil
    let buf = get_copy_buf()
    defer put_copy_buf(buf)
    let (rf, ok) = try_as<io::ReaderFrom>(w.conn.rwc)
    if not ok {
        return io::copy_buffer(WriterOnly { writer: w }, src, buf)
    }
    if not w.cw.wrote_header {
        let (n0, err) = io::copy_buffer(WriterOnly { writer: w }, io::limit_reader(src, internal::SNIFF_LEN), buf)
        n += n0
        if err != nil or n0 < internal::SNIFF_LEN {
            return (n, err)
        }
    }
    w.w.flush()
    w.cw.flush()
    if not w.cw.chunking and w.body_allowed() and w.req.method != "HEAD" {
        if w.content_length != -1 {
            defer function(original_reader: io::Reader) {
                if w.written != w.content_length {
                    return
                }
                {
                    let (n, _) = original_reader.read([0])
                    if err == nil and n != 0 {
                        err = err_content_length
                    }
                }
            }(src)
            {
                let (mutable lr, ok) = try_as<&io::LimitedReader>(src)
                if ok {
                    {
                        let len_diff = lr.n - (w.content_length - w.written)
                        if len_diff > 0 {
                            defer function() {
                                lr.n += len_diff
                            }()
                            lr.n -= len_diff
                        }
                    }
                } else {
                    src = io::limit_reader(src, w.content_length - w.written)
                }
            }
        }
        let (n0, err) = rf.read_from(src)
        n += n0
        w.written += n0
        return (n, err)
    }
    let mutable n0: int64 = 0
    (n0, err) = io::copy_buffer(WriterOnly { writer: w }, src, buf)
    n += n0
    return (n, err)
}

// DEBUG_SERVER_CONNECTIONS controls whether all server connections are wrapped
// with a verbose logging wrapper.
const DEBUG_SERVER_CONNECTIONS = false

// Create new connection from rwc.
function (s: &Server).new_conn(rwc: net::Conn) -> &Conn {
    let mutable c = &Conn { server: s, rwc: rwc }
    if DEBUG_SERVER_CONNECTIONS {
        c.rwc = new_logging_conn("server", c.rwc)
    }
    return c
}

struct ReadResult {
    _incomparable: Incomparable,
    n: integer,
    err: Error,
    b: byte,
}

// ConnReader is the io.Reader wrapper used by *conn. It combines a
// selectively-activated io.LimitedReader (to bound request header
// read sizes) with support for selectively keeping an io.Reader.Read
// call blocked in a background task to wait for activity and
// trigger a CloseNotifier channel.
// After a Handler has hijacked the conn and exited, connReader behaves like a
// proxy for the net.Conn and the aforementioned behavior is bypassed.
struct ConnReader {
    rwc: net::Conn,
    mu: sync::Mutex,
    conn: &Conn,
    has_byte: boolean,
    byte_buf: [byte; 1],
    cond: &sync::Cond,
    in_read: boolean,
    aborted: boolean,
    remain: int64,
}

function (mutable cr: &ConnReader).lock() {
    cr.mu.lock()
    if cr.cond == nil {
        cr.cond = sync::new_cond(&cr.mu)
    }
}

function (mutable cr: &ConnReader).unlock() {
    cr.mu.unlock()
}

function (mutable cr: &ConnReader).release_conn() {
    cr.lock()
    defer cr.unlock()
    cr.conn = nil
}

function (mutable cr: &ConnReader).start_background_read() {
    cr.lock()
    defer cr.unlock()
    if cr.in_read {
        panic("invalid concurrent Body.Read call")
    }
    if cr.has_byte {
        return
    }
    cr.in_read = true
    cr.rwc.set_read_deadline(time::Time {})
    concurrently { cr.background_read() }
}

function (mutable cr: &ConnReader).background_read() {
    let (n, err) = cr.rwc.read(cr.byte_buf[..])
    cr.lock()
    if n == 1 {
        cr.has_byte = true
    }
    {
        let (ne, ok) = try_as<net::ErrorValue>(err)
        if ok and cr.aborted and ne.timeout() {
        } else if err != nil {
            cr.handle_read_error_locked(err)
        }
    }
    cr.aborted = false
    cr.in_read = false
    cr.unlock()
    cr.cond.broadcast()
}

function (mutable cr: &ConnReader).abort_pending_read() {
    cr.lock()
    defer cr.unlock()
    if not cr.in_read {
        return
    }
    cr.aborted = true
    cr.rwc.set_read_deadline(a_long_time_ago)
    while cr.in_read {
        cr.cond.wait()
    }
    cr.rwc.set_read_deadline(time::Time {})
}

function (mutable cr: &ConnReader).set_read_limit(remain: int64) {
    cr.remain = remain
}

function (mutable cr: &ConnReader).set_infinite_read_limit() {
    cr.remain = MAX_INT64
}

function (cr: &ConnReader).hit_read_limit() -> boolean {
    return cr.remain <= 0
}

// ConnReader.handle_read_error_locked is called whenever a Read from the client returns a
// non-nil error.
// The provided non-nil err is almost always io.EOF or a "use of
// closed network connection". In any case, the error is not
// particularly interesting, except perhaps for debugging during
// development. Any error means the connection is dead and we should
// down its context.
// The caller must hold connReader.mu.
function (mutable cr: &ConnReader).handle_read_error_locked(_: Error) {
    if cr.conn == nil {
        return
    }
    cr.conn.cancel_ctx()
    {
        let mutable res = cr.conn.cur_req.load()
        if res != nil {
            res.close_notify_inner()
        }
    }
}

export function (mutable cr: &ConnReader).read(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    cr.lock()
    if cr.conn == nil {
        cr.unlock()
        return cr.rwc.read(p)
    }
    if cr.in_read {
        let hijacked = cr.conn.hijacked()
        cr.unlock()
        if hijacked {
            panic("invalid Body.Read call. After hijacked, the original Request must not be used")
        }
        panic("invalid concurrent Body.Read call")
    }
    if cr.hit_read_limit() {
        cr.unlock()
        return (0, io::eof)
    }
    if p.length() == 0 {
        cr.unlock()
        return (0, nil)
    }
    if p.length() as int64 > cr.remain {
        p = p[..<cr.remain]
    }
    if cr.has_byte {
        p[0] = cr.byte_buf[0]
        cr.has_byte = false
        cr.unlock()
        return (1, nil)
    }
    cr.in_read = true
    cr.unlock()
    (n, err) = cr.rwc.read(p)
    cr.lock()
    cr.in_read = false
    if err != nil {
        cr.handle_read_error_locked(err)
    }
    cr.remain -= n as int64
    cr.unlock()
    cr.cond.broadcast()
    return (n, err)
}

//go:linkname bufio_reader_pool net/http.bufioReaderPool
let mutable bufio_reader_pool: sync::Pool

//go:linkname bufio_writer2k_pool net/http.bufioWriter2kPool
let mutable bufio_writer2k_pool: sync::Pool

//go:linkname bufio_writer4k_pool net/http.bufioWriter4kPool
let mutable bufio_writer4k_pool: sync::Pool

const COPY_BUF_POOL_SIZE = 32 * 1024

//go:linkname copy_buf_pool net/http.copyBufPool
let mutable copy_buf_pool = sync::Pool { new: function() -> any {
    return &([byte; COPY_BUF_POOL_SIZE])::zero()
} }

//go:linkname get_copy_buf net/http.getCopyBuf
function get_copy_buf() -> [byte] {
    return assert_as<&[byte; COPY_BUF_POOL_SIZE]>(copy_buf_pool.get())[..]
}

//go:linkname put_copy_buf net/http.putCopyBuf
function put_copy_buf(b: [byte]) {
    if b.length() != COPY_BUF_POOL_SIZE {
        panic("trying to put back buffer of the wrong size in the copyBufPool")
    }
    copy_buf_pool.put(b as &[byte; COPY_BUF_POOL_SIZE])
}

//go:linkname bufio_writer_pool net/http.bufioWriterPool
function bufio_writer_pool(size: integer) -> &sync::Pool {
    when size is {
        2 << 10 => {
            return &bufio_writer2k_pool
        }
        4 << 10 => {
            return &bufio_writer4k_pool
        }
    }
    return nil
}

//go:linkname new_bufio_reader net/http.newBufioReader
function new_bufio_reader(r: io::Reader) -> &bufio::Reader {
    {
        let v = bufio_reader_pool.get()
        if v != nil {
            let mutable br = assert_as<&bufio::Reader>(v)
            br.reset(r)
            return br
        }
    }
    return bufio::new_reader(r)
}

//go:linkname put_bufio_reader net/http.putBufioReader
function put_bufio_reader(mutable br: &bufio::Reader) {
    br.reset(nil)
    bufio_reader_pool.put(br)
}

//go:linkname new_bufio_writer_size net/http.newBufioWriterSize
function new_bufio_writer_size(w: io::Writer, size: integer) -> &bufio::Writer {
    let mutable pool = bufio_writer_pool(size)
    if pool != nil {
        {
            let v = pool.get()
            if v != nil {
                let mutable bw = assert_as<&bufio::Writer>(v)
                bw.reset(w)
                return bw
            }
        }
    }
    return bufio::new_writer_size(w, size)
}

//go:linkname put_bufio_writer net/http.putBufioWriter
function put_bufio_writer(mutable bw: &bufio::Writer) {
    bw.reset(nil)
    {
        let mutable pool = bufio_writer_pool(bw.available())
        if pool != nil {
            pool.put(bw)
        }
    }
}

// DEFAULT_MAX_HEADER_BYTES is the maximum permitted size of the headers
// in an HTTP request.
// This can be overridden by setting `Server.max_header_bytes`.
export const DEFAULT_MAX_HEADER_BYTES = 1 << 20

// DEFAULT_MAX_HEADER_VALUE_COUNT is the maximum permitted number of
// header values in an HTTP request.
// This can be overridden by setting `Server.max_header_value_count`.
export const DEFAULT_MAX_HEADER_VALUE_COUNT = 500

function (s: &Server).max_header_bytes_inner() -> integer {
    if s.max_header_bytes > 0 {
        return s.max_header_bytes
    }
    return DEFAULT_MAX_HEADER_BYTES
}

function (s: &Server).max_header_value_count_inner() -> integer {
    if s.max_header_value_count > 0 {
        return s.max_header_value_count
    }
    return DEFAULT_MAX_HEADER_VALUE_COUNT
}

function (mutable s: &Server).initial_read_limit_size() -> int64 {
    return (s.max_header_bytes_inner() as int64) + 4096
}

// Server.tls_handshake_timeout returns the time limit permitted for the TLS
// handshake, or zero for unlimited.
// It returns the minimum of any positive ReadHeaderTimeout,
// ReadTimeout, or WriteTimeout.
function (s: &Server).tls_handshake_timeout() -> time::Duration {
    let mutable ret: time::Duration = 0
    for v in ([time::Duration; 3]) { s.read_header_timeout, s.read_timeout, s.write_timeout } {
        if v <= 0 {
            continue
        }
        if ret == 0 or v < ret {
            ret = v
        }
    }
    return ret
}

// wrapper around io.ReadCloser which on first read, sends an
// HTTP/1.1 100 Continue header
struct ExpectContinueReader {
    resp: &Response_inner,
    read_closer: io::ReadCloser,
    closed: atomic::Bool,
}

export function (mutable ecr: &ExpectContinueReader).read(p: [byte]) -> (integer, Error) {
    if ecr.closed.load() {
        return (0, err_body_read_after_close)
    }
    let mutable w = ecr.resp
    if w.can_write_continue.load() {
        w.write_continue_mu.lock()
        if w.can_write_continue.load() {
            w.conn.bufw.write_string("HTTP/1.1 100 Continue\r\n\r\n")
            w.conn.bufw.flush()
            w.can_write_continue.store(false)
        }
        w.write_continue_mu.unlock()
    }
    return ecr.read_closer.read(p)
}

export function (mutable ecr: &ExpectContinueReader).close() -> Error {
    if ecr.resp.can_write_continue.load() {
        ecr.resp.disable_write_continue(true)
    }
    if ecr.closed.swap(true) {
        return nil
    }
    return ecr.read_closer.close()
}

// TIME_FORMAT is the time format to use when generating times in HTTP
// headers. It is like `time::RFC1123` but hard-codes GMT as the time
// zone. The time being formatted must be in UTC for Format to
// generate the correct format.
// For parsing this time format, see `parse_time`.
export const TIME_FORMAT = "Mon, 02 Jan 2006 15:04:05 GMT"

//go:linkname err_too_large net/http.errTooLarge
let err_too_large = errors::new("http: request too large")

// Read next request from connection.
function (mutable c: &Conn).read_request(mutable ctx: context::Context) -> (&Response_inner, Error) {
    let mutable w: &Response_inner = nil
    let mutable err: Error = nil
    if c.hijacked() {
        return (nil, err_hijacked)
    }
    let t0 = time::now()
    let mutable whole_req_deadline = time::Time {}
    {
        let d = c.server.read_timeout
        if d > 0 {
            whole_req_deadline = t0.add(d)
        }
    }
    {
        let d = c.server.write_timeout
        if d > 0 {
            defer function() {
                c.rwc.set_write_deadline(time::now().add(d))
            }()
        }
    }
    c.r.set_read_limit(c.server.initial_read_limit_size())
    if c.last_method == "POST" {
        let (peek, _) = c.bufr.peek(4)
        c.bufr.discard(num_leading_c_ror_lf(peek))
    }
    let mutable req: &Request = nil
    (req, err) = read_request_limit(c.bufr, c.server.max_header_value_count_inner() as int64)
    if err != nil {
        if c.r.hit_read_limit() {
            return (nil, err_too_large)
        }
        return (nil, err)
    }
    if not http1_server_supports_request(req) {
        return (nil, StatusError { code: STATUS_HTTP_VERSION_NOT_SUPPORTED, text: "unsupported protocol version" })
    }
    c.last_method = req.method
    c.r.set_infinite_read_limit()
    let (hosts, have_host) = req.header["Host"]
    let is_h2_upgrade = req.is_h2_upgrade()
    if req.proto_at_least(1, 1) and (not have_host or hosts.length() == 0) and not is_h2_upgrade and req.method != "CONNECT" {
        return (nil, bad_request_error("missing required Host header"))
    }
    if hosts.length() == 1 and not httpguts::valid_host_header(hosts[0]) {
        return (nil, bad_request_error("malformed Host header"))
    }
    for (k, vv) in req.header {
        if not httpguts::valid_header_field_name(k) {
            return (nil, bad_request_error("invalid header name"))
        }
        for v in vv {
            if not httpguts::valid_header_field_value(v) {
                return (nil, bad_request_error("invalid header value"))
            }
        }
    }
    req.header.remove("Host")
    let mutable cancel_ctx: context::CancelFunc = nil
    (ctx, cancel_ctx) = context::with_cancel(ctx)
    req.ctx = ctx
    req.remote_addr = c.remote_addr
    req.tls = c.tls_state
    let mutable req_body: &Body = nil
    when req.body is {
        NoBody => {
        }
        &Body as b => {
            req_body = b
            req_body.do_early_close = true
        }
        _ => {
            panic(fmt::errorf("http: unexpected request body type %T", req.body))
        }
    }
    c.rwc.set_read_deadline(whole_req_deadline)
    w = &Response_inner {
        conn: c,
        cancel_ctx: cancel_ctx,
        req: req,
        req_body: req_body,
        handler_header: Header::new(),
        content_length: -1,
        wants10_keep_alive: req.wants_http10_keep_alive(),
        wants_close: req.wants_close(),
    }
    if is_h2_upgrade {
        w.close_after_reply = true
    }
    w.cw.res = w
    w.w = new_bufio_writer_size(&w.cw, BUFFER_BEFORE_CHUNKING_SIZE)
    return (w, nil)
}

//go:linkname http1_server_supports_request net/http.http1ServerSupportsRequest
// http1_server_supports_request reports whether Go's HTTP/1.x server
// supports the given request.
function http1_server_supports_request(req: &Request) -> boolean {
    if req.proto_major == 1 {
        return true
    }
    if req.proto_major == 2 and req.proto_minor == 0 and req.method == "PRI" and req.request_uri == "*" {
        return true
    }
    return false
}

export function (mutable w: &Response_inner).header() -> Header {
    if w.cw.header == nil and w.wrote_header and not w.cw.wrote_header {
        w.cw.header = w.handler_header.clone()
    }
    w.called_header = true
    return w.handler_header
}

// MAX_POST_HANDLER_READ_BYTES is the max number of Request.Body bytes not
// consumed by a handler that the server will read from the client
// in order to keep a connection alive. If there are more bytes
// than this, the server, to be paranoid, instead sends a
// "Connection close" response.
// This number is approximately what a typical machine's TCP buffer
// size is anyway.  (if we have the bytes on the machine, we might as
// well read them)
const MAX_POST_HANDLER_READ_BYTES = 256 << 10

//go:linkname check_write_header_code net/http.checkWriteHeaderCode
function check_write_header_code(code: integer) {
    if code < 100 or code > 999 {
        panic(fmt::sprintf("invalid WriteHeader code %v", code))
    }
}

//go:linkname relevant_caller net/http.relevantCaller
// relevant_caller searches the call stack for the first function outside of net/http.
// The purpose of this function is to provide more helpful error messages.
function relevant_caller() -> runtime::Frame {
    let pc = ([uintptr])::with_length(16)
    let n = runtime::callers(1, pc)
    let mutable frames = runtime::callers_frames(pc[..<n])
    let mutable frame = runtime::Frame {}
    loop {
        let mutable more: boolean = false
        (frame, more) = frames.next()
        if not strings::has_prefix(frame.function, "net/http.") {
            return frame
        }
        if not more {
            break
        }
    }
    return frame
}

export function (mutable w: &Response_inner).write_header(code: integer) {
    if w.conn.hijacked() {
        let caller = relevant_caller()
        w.conn.server.logf("http: response.WriteHeader on hijacked connection from %s (%s:%d)", caller.function, path::base(caller.file), caller.line)
        return
    }
    if w.wrote_header {
        let caller = relevant_caller()
        w.conn.server.logf("http: superfluous response.WriteHeader call from %s (%s:%d)", caller.function, path::base(caller.file), caller.line)
        return
    }
    check_write_header_code(code)
    if code == 100 or code >= 200 {
        w.disable_write_continue(code >= 200)
    }
    if code >= 100 and code <= 199 and code != STATUS_SWITCHING_PROTOCOLS {
        write_status_line(w.conn.bufw, w.req.proto_at_least(1, 1), code, w.status_buf[..])
        w.handler_header.write_subset(w.conn.bufw, excluded_headers_no_body)
        w.conn.bufw.write(crlf)
        w.conn.bufw.flush()
        return
    }
    w.wrote_header = true
    w.status = code
    if w.called_header and w.cw.header == nil {
        w.cw.header = w.handler_header.clone()
    }
    {
        let cl = w.handler_header.get_inner("Content-Length")
        if cl != "" {
            let (v, err) = strconv::parse_int(cl, 10, 64)
            if err == nil and v >= 0 {
                w.content_length = v
            } else {
                w.conn.server.logf("http: invalid Content-Length of %q", cl)
                w.handler_header.del("Content-Length")
            }
        }
    }
}

// ExtraHeader is the set of headers sometimes added by chunkWriter.writeHeader.
// This type is used to avoid extra allocations from cloning and/or populating
// the response Header map and all its 1-element slices.
struct ExtraHeader {
    content_type: string,
    connection: string,
    transfer_encoding: string,
    date: [byte],
    content_length: [byte],
}

//go:linkname extra_header_keys net/http.extraHeaderKeys
// Sorted the same as extraHeader.Write's loop.
let extra_header_keys: [[byte]] = ["Content-Type" as [byte], "Connection" as [byte], "Transfer-Encoding" as [byte]]

//go:linkname header_content_length net/http.headerContentLength
let header_content_length = "Content-Length: " as [byte]

//go:linkname header_date net/http.headerDate
let header_date = "Date: " as [byte]

// ExtraHeader.write writes the headers described in h to w.
// This method has a value receiver, despite the somewhat large size
// of h, because it prevents an allocation. The escape analysis isn't
// smart enough to realize this function doesn't mutate h.
export function (h: ExtraHeader).write(mutable w: &bufio::Writer) {
    if h.date != nil {
        w.write(header_date)
        w.write(h.date)
        w.write(crlf)
    }
    if h.content_length != nil {
        w.write(header_content_length)
        w.write(h.content_length)
        w.write(crlf)
    }
    for (i, v) in [h.content_type, h.connection, h.transfer_encoding] {
        if v != "" {
            w.write(extra_header_keys[i])
            w.write(colon_space)
            w.write_string(v)
            w.write(crlf)
        }
    }
}

// ChunkWriter.write_header finalizes the header sent to the client and writes it
// to cw.res.conn.bufw.
// p is not written by writeHeader, but is the first chunk of the body
// that will be written. It is sniffed for a Content-Type if none is
// set explicitly. It's also used to set the Content-Length, if the
// total body size was small and the handler has already finished
// running.
function (mutable cw: &ChunkWriter).write_header(p: [byte]) {
    if cw.wrote_header {
        return
    }
    cw.wrote_header = true
    let mutable w = cw.res
    let keep_alives_enabled = w.conn.server.do_keep_alives()
    let is_head = w.conn.last_method == "HEAD"
    let is_connect = w.conn.last_method == "CONNECT"
    let mutable header = cw.header
    let owned = header != nil
    if not owned {
        header = w.handler_header
    }
    let mutable exclude_header: {string: boolean} = nil
    let del_header = function(key: string) {
        if owned {
            header.del(key)
            return
        }
        {
            let (_, ok) = header[key]
            if not ok {
                return
            }
        }
        if exclude_header == nil {
            exclude_header = ({string: boolean})::new()
        }
        exclude_header[key] = true
    }
    let mutable set_header = ExtraHeader {}
    let mutable trailers = false
    for k in cw.header.keys() {
        if strings::has_prefix(k, TRAILER_PREFIX) {
            if exclude_header == nil {
                exclude_header = ({string: boolean})::new()
            }
            exclude_header[k] = true
            trailers = true
        }
    }
    for v in cw.header["Trailer"] {
        trailers = true
        foreach_header_element(v, cw.res.declare_trailer)
    }
    let te = header.get_inner("Transfer-Encoding")
    let has_te = te != ""
    if w.handler_done.load() and not trailers and not has_te and body_allowed_for_status(w.status) and not header.has("Content-Length") and (not is_head or p.length() > 0) {
        w.content_length = p.length() as int64
        set_header.content_length = strconv::append_int(cw.res.clen_buf[..<0], p.length() as int64, 10)
    }
    if w.wants10_keep_alive and keep_alives_enabled {
        let sent_length = header.get_inner("Content-Length") != ""
        if sent_length and header.get_inner("Connection") == "keep-alive" {
            w.close_after_reply = false
        }
    }
    let mutable has_cl = w.content_length != -1
    if w.wants10_keep_alive and (is_head or has_cl or not body_allowed_for_status(w.status)) {
        let (_, connection_header_set) = header["Connection"]
        if not connection_header_set {
            set_header.connection = "keep-alive"
        }
    } else if not w.req.proto_at_least(1, 1) or w.wants_close {
        w.close_after_reply = true
    }
    if header.get_inner("Connection") == "close" or not keep_alives_enabled {
        w.close_after_reply = true
    }
    if w.ec_reader != nil and w.req_body.body_remains() {
        w.close_after_reply = true
    }
    if is_connect {
        w.close_after_reply = true
    }
    if w.request_body_limit_hit.load() {
        w.close_after_reply = true
    }
    if w.req.content_length != 0 and w.req_body != nil and not w.close_after_reply and not w.full_duplex {
        let mutable discard: boolean = false
        let mutable too_big: boolean = false
        w.req_body.mu.lock()
        when {
            w.req_body.closed => {
                if not w.req_body.saw_eof {
                    w.close_after_reply = true
                }
            }
            w.req_body.unread_data_size_locked() >= MAX_POST_HANDLER_READ_BYTES => {
                too_big = true
            }
            _ => {
                discard = true
            }
        }
        w.req_body.mu.unlock()
        if discard {
            w.req_body.close()
            if w.req_body.did_early_close() {
                w.close_after_reply = true
            }
        }
        if too_big {
            w.request_too_large()
            del_header("Connection")
            set_header.connection = "close"
        }
    }
    let code = w.status
    if body_allowed_for_status(code) {
        let (_, have_type) = header["Content-Type"]
        let ce = header.get("Content-Encoding")
        let has_ce = ce.length() > 0
        if not has_ce and not have_type and not has_te and p.length() > 0 {
            set_header.content_type = detect_content_type(p)
        }
    } else {
        for k in suppressed_headers(code) {
            del_header(k)
        }
    }
    if not header.has("Date") {
        set_header.date = time::now().utc().append_format(cw.res.date_buf[..<0], TIME_FORMAT)
    }
    if has_cl and has_te and te != "identity" {
        w.conn.server.logf("http: WriteHeader called with both Transfer-Encoding of %q and a Content-Length of %d", te, w.content_length)
        del_header("Content-Length")
        has_cl = false
    }
    let is_successful_connect = is_connect and code >= 200 and code < 300
    if is_successful_connect {
        del_header("Transfer-Encoding")
        del_header("Content-Length")
        set_header.content_length = nil
    } else if is_head or not body_allowed_for_status(code) or code == STATUS_NO_CONTENT {
        del_header("Transfer-Encoding")
    } else if has_cl {
        del_header("Transfer-Encoding")
    } else if w.req.proto_at_least(1, 1) {
        if has_te and te == "identity" {
            cw.chunking = false
            w.close_after_reply = true
            del_header("Transfer-Encoding")
        } else {
            cw.chunking = true
            set_header.transfer_encoding = "chunked"
            if has_te and te == "chunked" {
                del_header("Transfer-Encoding")
            }
        }
    } else {
        w.close_after_reply = true
        del_header("Transfer-Encoding")
    }
    if cw.chunking {
        del_header("Content-Length")
    }
    if not w.req.proto_at_least(1, 0) {
        return
    }
    if w.request_body_limit_hit.load() {
        w.close_after_reply = true
    }
    let del_connection_header = w.close_after_reply and (not keep_alives_enabled or not has_token(cw.header.get_inner("Connection"), "close")) and not is_protocol_switch_response(w.status, header)
    if del_connection_header {
        del_header("Connection")
        if w.req.proto_at_least(1, 1) and not is_successful_connect {
            set_header.connection = "close"
        } else {
            set_header.connection = ""
        }
    }
    write_status_line(w.conn.bufw, w.req.proto_at_least(1, 1), code, w.status_buf[..])
    cw.header.write_subset(w.conn.bufw, exclude_header)
    set_header.write(w.conn.bufw)
    w.conn.bufw.write(crlf)
}

//go:linkname foreach_header_element net/http.foreachHeaderElement
// foreach_header_element splits v according to the "#rule" construction
// in RFC 7230 section 7 and calls fn for each non-empty element.
function foreach_header_element(mutable v: string, fn: (string) -> unit) {
    v = textproto::trim_string(v)
    if v == "" {
        return
    }
    if not strings::contains(v, ",") {
        fn(v)
        return
    }
    for f in strings::split_seq(v, ",") {
        {
            f = textproto::trim_string(f)
            if f != "" {
                fn(f)
            }
        }
    }
}

//go:linkname write_status_line net/http.writeStatusLine
// write_status_line writes an HTTP/1.x Status-Line (RFC 7230 Section 3.1.2)
// to bw. is11 is whether the HTTP request is HTTP/1.1. false means HTTP/1.0.
// code is the response status code.
// scratch is an optional scratch buffer. If it has at least capacity 3, it's used.
function write_status_line(mutable bw: &bufio::Writer, is11: boolean, code: integer, scratch: [byte]) {
    if is11 {
        bw.write_string("HTTP/1.1 ")
    } else {
        bw.write_string("HTTP/1.0 ")
    }
    {
        let text = status_text(code)
        if text != "" {
            bw.write(strconv::append_int(scratch[..<0], code as int64, 10))
            bw.write_byte(' ')
            bw.write_string(text)
            bw.write_string("\r\n")
        } else {
            fmt::fprintf(bw, "%03d status code %d\r\n", code, code)
        }
    }
}

// Response.body_allowed reports whether a Write is allowed for this response type.
// It's illegal to call this before the header has been flushed.
function (w: &Response_inner).body_allowed() -> boolean {
    if not w.wrote_header {
        panic("net/http: bodyAllowed called before the header was written")
    }
    return body_allowed_for_status(w.status)
}

// The Life Of A Write is like this:
// Handler starts. No header has been sent. The handler can either
// write a header, or just start writing. Writing before sending a header
// sends an implicitly empty 200 OK header.
// If the handler didn't declare a Content-Length up front, we either
// go into chunking mode or, if the handler finishes running before
// the chunking buffer size, we compute a Content-Length and send that
// in the header instead.
// Likewise, if the handler didn't set a Content-Type, we sniff that
// from the initial chunk of output.
// The Writers are wired together like:
// 1. *response (the ResponseWriter) ->
// 2. (*response).w, a `&bufio::Writer` of bufferBeforeChunkingSize bytes ->
// 3. chunkWriter.Writer (whose writeHeader finalizes Content-Length/Type)
// and which writes the chunk headers, if needed ->
// 4. conn.bufw, a *bufio.Writer of default (4kB) bytes, writing to ->
// 5. checkConnErrorWriter{c}, which notes any non-nil error on Write
// and populates c.werr with it if so, but otherwise writes to ->
// 6. the rwc, the `net::Conn`.
// TODO(bradfitz): short-circuit some of the buffering when the
// initial header contains both a Content-Type and Content-Length.
// Also short-circuit in (1) when the header's been sent and not in
// chunking mode, writing directly to (4) instead, if (2) has no
// buffered data. More generally, we could short-circuit from (1) to
// (3) even in chunking mode if the write size from (1) is over some
// threshold and nothing is in (2).  The answer might be mostly making
// bufferBeforeChunkingSize smaller and having bufio's fast-paths deal
// with this instead.
export function (mutable w: &Response_inner).write(data: [byte]) -> (integer, Error) {
    return w.write_inner(data.length(), data, "")
}

export function (mutable w: &Response_inner).write_string(data: string) -> (integer, Error) {
    return w.write_inner(data.length(), nil, data)
}

// either dataB or dataS is non-zero.
function (mutable w: &Response_inner).write_inner(len_data: integer, data_b: [byte], data_s: string) -> (integer, Error) {
    if w.conn.hijacked() {
        if len_data > 0 {
            let caller = relevant_caller()
            w.conn.server.logf("http: response.Write on hijacked connection from %s (%s:%d)", caller.function, path::base(caller.file), caller.line)
        }
        return (0, err_hijacked)
    }
    if w.can_write_continue.load() {
        w.disable_write_continue(true)
    }
    if not w.wrote_header {
        w.write_header(STATUS_OK)
    }
    if len_data == 0 {
        return (0, nil)
    }
    if not w.body_allowed() {
        return (0, err_body_not_allowed)
    }
    w.written += len_data as int64
    if w.content_length != -1 and w.written > w.content_length {
        return (0, err_content_length)
    }
    if data_b != nil {
        return w.w.write(data_b)
    } else {
        return w.w.write_string(data_s)
    }
}

function (mutable w: &Response_inner).finish_request() {
    w.handler_done.store(true)
    if not w.wrote_header {
        w.write_header(STATUS_OK)
    }
    w.w.flush()
    put_bufio_writer(w.w)
    w.cw.close()
    w.conn.bufw.flush()
    w.conn.r.abort_pending_read()
    w.req_body.register_on_hit_eof(nil)
    if w.can_write_continue.load() {
        w.disable_write_continue(true)
    }
    w.req_body.close()
    if w.req.multipart_form != nil {
        w.req.multipart_form.remove_all()
    }
}

// Response.should_reuse_connection reports whether the underlying TCP connection can be reused.
// It must only be called after the handler is done executing.
function (mutable w: &Response_inner).should_reuse_connection() -> boolean {
    if w.close_after_reply or w.request_body_limit_hit.load() {
        return false
    }
    if w.req.method != "HEAD" and w.content_length != -1 and w.body_allowed() and w.content_length != w.written {
        return false
    }
    if w.conn.werr != nil {
        return false
    }
    if w.closed_request_body_early() {
        return false
    }
    return true
}

function (mutable w: &Response_inner).closed_request_body_early() -> boolean {
    return w.req_body != nil and w.req_body.did_early_close()
}

export function (mutable w: &Response_inner).flush() {
    w.flush_error()
}

export function (mutable w: &Response_inner).flush_error() -> Error {
    if not w.wrote_header {
        w.write_header(STATUS_OK)
    }
    let mutable err = w.w.flush()
    let e2 = w.cw.flush()
    if err == nil {
        err = e2
    }
    return err
}

function (mutable c: &Conn).final_flush() {
    if c.bufr != nil {
        put_bufio_reader(c.bufr)
        c.bufr = nil
    }
    if c.bufw != nil {
        c.bufw.flush()
        put_bufio_writer(c.bufw)
        c.bufw = nil
    }
}

// Close the connection.
function (mutable c: &Conn).close() {
    c.final_flush()
    c.rwc.close()
}

//go:linkname rst_avoidance_delay net/http.rstAvoidanceDelay
// rst_avoidance_delay is the amount of time we sleep after closing the
// write side of a TCP connection before closing the entire socket.
// By sleeping, we increase the chances that the client sees our FIN
// and processes its final data before they process the subsequent RST
// from closing a connection with known unread data.
// This RST seems to occur mostly on BSD systems. (And Windows?)
// This timeout is somewhat arbitrary (~latency around the planet),
// and may be modified by tests.
// TODO(bcmills): This should arguably be a server configuration parameter,
// not a hard-coded value.
let rst_avoidance_delay = 500 * time::MILLISECOND

interface CloseWriter {
    function close_write() -> Error
}

// Conn.close_write_and_wait flushes any outstanding data and sends a FIN packet (if
// client is connected via TCP), signaling that we're done. We then
// pause for a bit, hoping the client processes it before any
// subsequent RST.
// See https://golang.org/issue/3595
function (mutable c: &Conn).close_write_and_wait() {
    c.final_flush()
    {
        let (tcp, ok) = try_as<CloseWriter>(c.rwc)
        if ok {
            tcp.close_write()
        }
    }
    time::sleep(rst_avoidance_delay)
}

//go:linkname valid_next_proto net/http.validNextProto
// valid_next_proto reports whether the proto is a valid ALPN protocol name.
// Everything is valid except the empty string and built-in protocol types,
// so that those can't be overridden with alternate implementations.
function valid_next_proto(proto: string) -> boolean {
    when proto is {
        "" | "http/1.1" | "http/1.0" => {
            return false
        }
    }
    return true
}

const RUN_HOOKS = true

const SKIP_HOOKS = false

function (mutable c: &Conn).set_state(nc: net::Conn, state: ConnState, run_hook: boolean) {
    let mutable srv = c.server
    when state is {
        STATE_NEW => {
            srv.track_conn(c, true)
        }
        STATE_HIJACKED | STATE_CLOSED => {
            srv.track_conn(c, false)
        }
    }
    if state > 0xff or state < 0 {
        panic("internal error")
    }
    let packed_state = ((time::now().unix() << 8) as uint64) | (state as uint64)
    c.cur_state.store(packed_state)
    if not run_hook {
        return
    }
    {
        let hook = srv.conn_state
        if hook != nil {
            hook(nc, state)
        }
    }
}

function (mutable c: &Conn).get_state() -> (ConnState, int64) {
    let packed_state = c.cur_state.load()
    return ((packed_state & 0xff) as ConnState, (packed_state >> 8) as int64)
}

//go:linkname bad_request_error net/http.badRequestError
// bad_request_error is a literal string (used by in the server in HTML,
// unescaped) to tell the user why their request was bad. It should
// be plain text without user info or other embedded errors.
function bad_request_error(e: string) -> Error {
    return StatusError { code: STATUS_BAD_REQUEST, text: e }
}

// StatusError is an error used to respond to a request with an HTTP status.
// The text should be plain text without user info or other embedded errors.
struct StatusError {
    code: integer,
    text: string,
}

export function (e: StatusError).error() -> string {
    return status_text(e.code) + ": " + e.text
}

//go:linkname err_abort_handler net/http.ErrAbortHandler
// err_abort_handler is a sentinel panic value to abort a handler.
// While any panic from ServeHTTP aborts the response to the client,
// panicking with ErrAbortHandler also suppresses logging of a stack
// trace to the server's error log.
export let err_abort_handler = internal::err_abort_handler

//go:linkname is_common_net_read_error net/http.isCommonNetReadError
// is_common_net_read_error reports whether err is a common error
// encountered during reading a request off the network when the
// client has gone away or had its read fail somehow. This is used to
// determine which logs are interesting enough to log about.
function is_common_net_read_error(err: Error) -> boolean {
    if err == io::eof {
        return true
    }
    {
        let (neterr, ok) = try_as<net::ErrorValue>(err)
        if ok and neterr.timeout() {
            return true
        }
    }
    {
        let (oe, ok) = try_as<&net::OpError>(err)
        if ok and oe.op == "read" {
            return true
        }
    }
    return false
}

// Serve a new connection.
function (mutable c: &Conn).serve(mutable ctx: context::Context) {
    {
        let ra = c.rwc.remote_addr()
        if ra != nil {
            c.remote_addr = ra.string()
        }
    }
    ctx = context::with_value(ctx, local_addr_context_key, c.rwc.local_addr())
    let mutable in_flight_response: &Response_inner = nil
    defer function() {
        {
            let err = recover()
            if err != nil and err != err_abort_handler {
                const SIZE = 64 << 10
                let mutable buf = ([byte])::with_length(SIZE)
                buf = buf[..<runtime::stack(buf, false)]
                c.server.logf("http: panic serving %v: %v\n%s", c.remote_addr, err, buf)
            }
        }
        if in_flight_response != nil {
            in_flight_response.cancel_ctx()
            in_flight_response.disable_write_continue(true)
        }
        if not c.hijacked() {
            if in_flight_response != nil {
                in_flight_response.conn.r.abort_pending_read()
                in_flight_response.req_body.close()
            }
            c.close()
            c.set_state(c.rwc, STATE_CLOSED, RUN_HOOKS)
        }
    }()
    interface ConnectionStater {
        function connection_state() -> tls::ConnectionState
    }
    interface HandshakeContexter {
        function handshake_context(ctx: context::Context) -> Error
    }
    {
        let (conn_stater, ok) = try_as<ConnectionStater>(c.rwc)
        if ok {
            let tls_to = c.server.tls_handshake_timeout()
            if tls_to > 0 {
                let dl = time::now().add(tls_to)
                c.rwc.set_read_deadline(dl)
                c.rwc.set_write_deadline(dl)
            }
            let mutable err: Error = nil
            {
                let (handshaker, ok) = try_as<HandshakeContexter>(c.rwc)
                if ok {
                    err = handshaker.handshake_context(ctx)
                }
            }
            if err != nil {
                let mutable reason: string = ""
                {
                    let (re, ok) = try_as<tls::RecordHeaderError>(err)
                    if ok and re.conn != nil and tls_record_header_looks_like_http(re.record_header) {
                        io::write_string(re.conn, "HTTP/1.0 400 Bad Request\r\n\r\nClient sent an HTTP request to an HTTPS server.\n")
                        re.conn.close()
                        reason = "client sent an HTTP request to an HTTPS server"
                    } else {
                        reason = err.error()
                    }
                }
                c.server.logf("http: TLS handshake error from %s: %v", c.rwc.remote_addr(), reason)
                return
            }
            if tls_to > 0 {
                c.rwc.set_read_deadline(time::Time {})
                c.rwc.set_write_deadline(time::Time {})
            }
            c.tls_state = &tls::ConnectionState {}
            *c.tls_state = conn_stater.connection_state()
            let proto = c.tls_state.negotiated_protocol
            if proto == "h2" and c.server.h2 != nil {
                c.set_state(c.rwc, STATE_ACTIVE, SKIP_HOOKS)
                const SAW_CLIENT_PREFACE = false
                c.server.serve_http2_conn(ctx, c.rwc, ServerHandler { srv: c.server }, SAW_CLIENT_PREFACE, nil, nil)
                return
            }
            let (tls_conn, tls_conn_ok) = try_as<&tls::Conn>(c.rwc)
            if valid_next_proto(proto) and tls_conn_ok {
                {
                    let fn = c.server.tls_next_proto[proto]
                    if fn != nil {
                        let h = InitALPNRequest { ctx: ctx, c: tls_conn, h: ServerHandler { srv: c.server } }
                        c.set_state(c.rwc, STATE_ACTIVE, SKIP_HOOKS)
                        fn(c.server, tls_conn, h)
                    }
                }
                return
            }
        }
    }
    if c.tls_state == nil {
        {
            let (tc, ok) = try_as<ConnectionStater>(c.rwc)
            if ok {
                c.tls_state = &tls::ConnectionState {}
                *c.tls_state = tc.connection_state()
            }
        }
    }
    let mutable cancel_ctx: context::CancelFunc = nil
    (ctx, cancel_ctx) = context::with_cancel(ctx)
    c.cancel_ctx = cancel_ctx
    defer cancel_ctx()
    c.r = &ConnReader { conn: c, rwc: c.rwc }
    c.bufr = new_bufio_reader(c.r)
    c.bufw = new_bufio_writer_size(CheckConnErrorWriter { c: c }, 4 << 10)
    {
        let d = c.server.read_header_timeout_inner()
        if d > 0 {
            c.rwc.set_read_deadline(time::now().add(d))
        }
    }
    let protos = c.server.protocols_inner()
    if c.tls_state == nil and protos.unencrypted_http2() {
        if c.maybe_serve_unencrypted_http2(ctx) {
            return
        }
    }
    if not protos.http1() {
        return
    }
    loop {
        let (mutable w, err) = c.read_request(ctx)
        if c.r.remain != c.server.initial_read_limit_size() {
            c.set_state(c.rwc, STATE_ACTIVE, RUN_HOOKS)
        }
        if c.server.shutting_down() {
            return
        }
        if err != nil {
            const ERROR_HEADERS = "\r\nContent-Type: text/plain; charset=utf-8\r\nConnection: close\r\n\r\n"
            when {
                err == err_too_large => {
                    // Their HTTP client may or may not be
                    // able to read this if we're
                    // responding to them and hanging up
                    // while they're still writing their
                    // request. Undefined behavior.
                    const PUBLIC_ERR = "431 Request Header Fields Too Large"
                    fmt::fprintf(c.rwc, "HTTP/1.1 " + PUBLIC_ERR + ERROR_HEADERS + PUBLIC_ERR)
                    c.close_write_and_wait()
                    return
                }
                is_unsupported_te_error(err) => {
                    let code = STATUS_NOT_IMPLEMENTED
                    fmt::fprintf(c.rwc, "HTTP/1.1 %d %s%sUnsupported transfer encoding", code, status_text(code), ERROR_HEADERS)
                    return
                }
                is_common_net_read_error(err) => {
                    return
                }
                _ => {
                    {
                        let (v, ok) = try_as<StatusError>(err)
                        if ok {
                            fmt::fprintf(c.rwc, "HTTP/1.1 %d %s: %s%s%d %s: %s", v.code, status_text(v.code), v.text, ERROR_HEADERS, v.code, status_text(v.code), v.text)
                            return
                        }
                    }
                    const PUBLIC_ERR = "400 Bad Request"
                    fmt::fprintf(c.rwc, "HTTP/1.1 " + PUBLIC_ERR + ERROR_HEADERS + PUBLIC_ERR)
                    return
                }
            }
        }
        let mutable req = w.req
        if req.expects_continue() {
            if req.proto_at_least(1, 1) and req.content_length != 0 {
                w.ec_reader = &ExpectContinueReader { read_closer: req.body, resp: w }
                w.can_write_continue.store(true)
                req.body = w.ec_reader
            }
        } else if req.header.get_inner("Expect") != "" {
            w.send_expectation_failed()
            return
        }
        c.cur_req.store(w)
        if w.req_body.body_remains() {
            w.req_body.register_on_hit_eof(w.conn.r.start_background_read)
        } else {
            w.conn.r.start_background_read()
        }
        in_flight_response = w
        ServerHandler { srv: c.server }.serve_http(w, w.req)
        in_flight_response = nil
        w.cancel_ctx()
        if c.hijacked() {
            c.r.release_conn()
            return
        }
        w.finish_request()
        c.rwc.set_write_deadline(time::Time {})
        if not w.should_reuse_connection() {
            if w.request_body_limit_hit.load() or w.closed_request_body_early() {
                c.close_write_and_wait()
            }
            return
        }
        c.set_state(c.rwc, STATE_IDLE, RUN_HOOKS)
        c.cur_req.store(nil)
        if not w.conn.server.do_keep_alives() {
            return
        }
        {
            let d = c.server.idle_timeout_inner()
            if d > 0 {
                c.rwc.set_read_deadline(time::now().add(d))
            } else {
                c.rwc.set_read_deadline(time::Time {})
            }
        }
        {
            let (_, err) = c.bufr.peek(4)
            if err != nil {
                return
            }
        }
        {
            let d = c.server.read_header_timeout_inner()
            if d > 0 {
                c.rwc.set_read_deadline(time::now().add(d))
            } else {
                c.rwc.set_read_deadline(time::Time {})
            }
        }
    }
}

// UnencryptedHTTP2Request is an HTTP handler that initializes
// certain uninitialized fields in its *Request.
// It's the unencrypted version of initALPNRequest.
struct UnencryptedHTTP2Request {
    ctx: context::Context,
    c: net::Conn,
    h: ServerHandler,
}

export function (h: UnencryptedHTTP2Request).base_context() -> context::Context {
    return h.ctx
}

export function (h: UnencryptedHTTP2Request).serve_http(rw: ResponseWriter, mutable req: &Request) {
    if req.body == nil {
        req.body = no_body
    }
    if req.remote_addr == "" {
        req.remote_addr = h.c.remote_addr().string()
    }
    h.h.serve_http(rw, req)
}

// UnencryptedNetConnInTLSConn is used to pass an unencrypted net.Conn to
// functions that only accept a *tls.Conn.
struct UnencryptedNetConnInTLSConn {
    export conn: net::Conn,
    conn: net::Conn,
}

export function (self_recv: UnencryptedNetConnInTLSConn).close() -> Error {
    return self_recv.conn.close()
}

export function (self_recv: UnencryptedNetConnInTLSConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: UnencryptedNetConnInTLSConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: UnencryptedNetConnInTLSConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: UnencryptedNetConnInTLSConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: UnencryptedNetConnInTLSConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: UnencryptedNetConnInTLSConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (self_recv: UnencryptedNetConnInTLSConn).write(b: [byte]) -> (integer, Error) {
    return self_recv.conn.write(b)
}

export function (c: UnencryptedNetConnInTLSConn).unencrypted_net_conn() -> net::Conn {
    return c.conn
}

//go:linkname unencrypted_tls_conn net/http.unencryptedTLSConn
function unencrypted_tls_conn(c: net::Conn) -> &tls::Conn {
    return tls::client(UnencryptedNetConnInTLSConn { conn: c }, nil)
}

// TLSNextProto key to use for unencrypted HTTP/2 connections.
// Not actually a TLS-negotiated protocol.
const NEXT_PROTO_UNENCRYPTED_HTTP2 = "unencrypted_http2"

function (mutable c: &Conn).maybe_serve_unencrypted_http2(ctx: context::Context) -> boolean {
    let mutable next_func: (&Server, &tls::Conn, Handler) -> unit = nil
    if c.server.h2 == nil {
        let mutable ok: boolean = false
        (next_func, ok) = c.server.tls_next_proto[NEXT_PROTO_UNENCRYPTED_HTTP2]
        if not ok {
            return false
        }
    }
    let has_preface = function(mutable c: &Conn, preface: [byte]) -> boolean {
        c.r.set_read_limit((preface.length() as int64) - (c.bufr.buffered() as int64))
        let (got, err) = c.bufr.peek(preface.length())
        c.r.set_infinite_read_limit()
        return err == nil and bytes::equal(got, preface)
    }
    if not has_preface(c, "PRI * HTTP/2.0" as [byte]) {
        return false
    }
    if not has_preface(c, "PRI * HTTP/2.0\r\n\r\nSM\r\n\r\n" as [byte]) {
        return false
    }
    c.set_state(c.rwc, STATE_ACTIVE, SKIP_HOOKS)
    if c.server.h2 != nil {
        const SAW_CLIENT_PREFACE = true
        c.server.serve_http2_conn(ctx, c.rwc, ServerHandler { srv: c.server }, SAW_CLIENT_PREFACE, nil, nil)
    } else {
        c.rwc.set_read_deadline(time::Time {})
        c.rwc.set_write_deadline(time::Time {})
        let h = UnencryptedHTTP2Request { ctx: ctx, c: c.rwc, h: ServerHandler { srv: c.server } }
        next_func(c.server, unencrypted_tls_conn(c.rwc), h)
    }
    return true
}

function (mutable w: &Response_inner).send_expectation_failed() {
    w.header().set("Connection", "close")
    w.write_header(STATUS_EXPECTATION_FAILED)
    w.finish_request()
}

// Response.hijack implements the `Hijacker.hijack` method. Our response is both a `ResponseWriter`
// and a `Hijacker`.
export function (mutable w: &Response_inner).hijack() -> (net::Conn, &bufio::ReadWriter, Error) {
    let mutable rwc: net::Conn = nil
    let mutable buf: &bufio::ReadWriter = nil
    let mutable err: Error = nil
    if w.handler_done.load() {
        panic("net/http: Hijack called after ServeHTTP finished")
    }
    w.disable_write_continue(false)
    if w.wrote_header {
        w.cw.flush()
    }
    let mutable c = w.conn
    c.mu.lock()
    defer c.mu.unlock()
    (rwc, buf, err) = c.hijack_locked()
    if err == nil {
        put_bufio_writer(w.w)
        w.w = nil
    }
    return (rwc, buf, err)
}

export function (mutable w: &Response_inner).close_notify() -> Channel<boolean> {
    w.lazy_close_notify_mu.lock()
    defer w.lazy_close_notify_mu.unlock()
    if w.handler_done.load() {
        panic("net/http: CloseNotify called after ServeHTTP finished")
    }
    if w.close_notify_ch == nil {
        w.close_notify_ch = Channel<boolean>::new(1)
        if w.close_notify_triggered {
            w.close_notify_ch.send(true)
        }
    }
    return w.close_notify_ch
}

function (mutable w: &Response_inner).close_notify_inner() {
    w.lazy_close_notify_mu.lock()
    defer w.lazy_close_notify_mu.unlock()
    if w.close_notify_triggered {
        return
    }
    w.close_notify_triggered = true
    if w.close_notify_ch != nil {
        w.close_notify_ch.send(true)
    }
}

// The HandlerFunc type is an adapter to allow the use of
// ordinary functions as HTTP handlers. If f is a function
// with the appropriate signature, HandlerFunc(f) is a
// `Handler` that calls f.
export type HandlerFunc = (ResponseWriter, &Request) -> unit

// HandlerFunc.serve_http calls f(w, r).
export function (f: HandlerFunc).serve_http(w: ResponseWriter, r: &Request) {
    f(w, r)
}

//go:linkname error_val net/http.Error
// error_val replies to the request with the specified error message and HTTP code.
// It does not otherwise end the request; the caller should ensure no further
// writes are done to w.
// The error message should be plain text.
// Error deletes the Content-Length header,
// sets Content-Type to “text/plain; charset=utf-8”,
// and sets X-Content-Type-Options to “nosniff”.
// This configures the header properly for the error message,
// in case the caller had set it up expecting a successful output.
export function error_val(w: ResponseWriter, error_val: string, code: integer) {
    let h = w.header()
    h.del("Content-Length")
    h.set("Content-Type", "text/plain; charset=utf-8")
    h.set("X-Content-Type-Options", "nosniff")
    w.write_header(code)
    fmt::fprintln(w, error_val)
}

//go:linkname not_found net/http.NotFound
// not_found replies to the request with an HTTP 404 not found error.
export function not_found(w: ResponseWriter, r: &Request) {
    error_val(w, "404 page not found", STATUS_NOT_FOUND)
}

//go:linkname not_found_handler net/http.NotFoundHandler
// not_found_handler returns a simple request handler
// that replies to each request with a “404 page not found” reply.
export function not_found_handler() -> Handler {
    return not_found as HandlerFunc
}

//go:linkname strip_prefix net/http.StripPrefix
// strip_prefix returns a handler that serves HTTP requests by removing the
// given prefix from the request URL's Path (and RawPath if set) and invoking
// the handler h. StripPrefix handles a request for a path that doesn't begin
// with prefix by replying with an HTTP 404 not found error. The prefix must
// match exactly: if the prefix in the request contains escaped characters
// the reply is also an HTTP 404 not found error.
export function strip_prefix(prefix: string, h: Handler) -> Handler {
    if prefix == "" {
        return h
    }
    return function(w: ResponseWriter, r: &Request) {
        let p = strings::trim_prefix(r.url.path, prefix)
        let rp = strings::trim_prefix(r.url.raw_path, prefix)
        if p.length() < r.url.path.length() and (r.url.raw_path == "" or rp.length() < r.url.raw_path.length()) {
            let mutable r2 = &Request {}
            *r2 = *r
            r2.url = &url::URL {}
            *r2.url = *r.url
            r2.url.path = p
            r2.url.raw_path = rp
            h.serve_http(w, r2)
        } else {
            not_found(w, r)
        }
    } as HandlerFunc
}

//go:linkname redirect net/http.Redirect
// redirect replies to the request with a redirect to url,
// which may be a path relative to the request path.
// Any non-ASCII characters in url will be percent-encoded,
// but existing percent encodings will not be changed.
// The provided code should be in the 3xx range and is usually
// `STATUS_MOVED_PERMANENTLY`, `STATUS_FOUND` or `STATUS_SEE_OTHER`.
// If the Content-Type header has not been set, `redirect` sets it
// to "text/html; charset=utf-8" and writes a small HTML body.
// Setting the Content-Type header to any value, including nil,
// disables that behavior.
export function redirect(w: ResponseWriter, mutable r: &Request, mutable url: string, code: integer) {
    {
        let (u, err) = url::parse(url)
        if err == nil {
            if u.scheme == "" and u.host == "" {
                let mutable oldpath = r.url.escaped_path()
                if oldpath == "" {
                    oldpath = "/"
                }
                if url == "" or url[0] != '/' {
                    let (olddir, _) = path::split(oldpath)
                    url = olddir + url
                }
                let mutable query: string = ""
                {
                    let i = strings::index(url, "?")
                    if i != -1 {
                        (url, query) = (url[..<i], url[i..])
                    }
                }
                let trailing = strings::has_suffix(url, "/")
                url = path::clean(url)
                if trailing and not strings::has_suffix(url, "/") {
                    url += "/"
                }
                url += query
            }
        }
    }
    let h = w.header()
    let (_, had_ct) = h["Content-Type"]
    h.set("Location", hex_escape_non_ascii(url))
    if not had_ct and (r.method == "GET" or r.method == "HEAD") {
        h.set("Content-Type", "text/html; charset=utf-8")
    }
    w.write_header(code)
    if not had_ct and r.method == "GET" {
        let body = "<a href=\"" + html_escape(url) + "\">" + status_text(code) + "</a>.\n"
        fmt::fprintln(w, body)
    }
}

//go:linkname html_replacer net/http.htmlReplacer
let mutable html_replacer = strings::new_replacer("&", "&amp;", "<", "&lt;", ">", "&gt;", "\"", "&#34;", "'", "&#39;")

//go:linkname html_escape net/http.htmlEscape
function html_escape(s: string) -> string {
    return html_replacer.replace(s)
}

// Redirect to a fixed URL
struct RedirectHandler {
    url: string,
    code: integer,
}

export function (rh: &RedirectHandler).serve_http(w: ResponseWriter, r: &Request) {
    redirect(w, r, rh.url, rh.code)
}

//go:linkname redirect_handler net/http.RedirectHandler
// redirect_handler returns a request handler that redirects
// each request it receives to the given url using the given
// status code.
// The provided code should be in the 3xx range and is usually
// `STATUS_MOVED_PERMANENTLY`, `STATUS_FOUND` or `STATUS_SEE_OTHER`.
export function redirect_handler(url: string, code: integer) -> Handler {
    return &RedirectHandler { url: url, code: code }
}

// ServeMux is an HTTP request multiplexer.
// It matches the URL of each incoming request against a list of registered
// patterns and calls the handler for the pattern that
// most closely matches the URL.
// # Patterns
// Patterns can match the method, host and path of a request.
// Some examples:
// - "/index.html" matches the path "/index.html" for any host and method.
// - "GET /static/" matches a GET request whose path begins with "/static/".
// - "example.com/" matches any request to the host "example.com".
// - "example.com/{$}" matches requests with host "example.com" and path "/".
// - "/b/{bucket}/o/{objectname...}" matches paths whose first segment is "b"
// and whose third segment is "o". The name "bucket" denotes the second
// segment and "objectname" denotes the remainder of the path.
// In general, a pattern looks like
// [METHOD ][HOST]/[PATH]
// All three parts are optional; "/" is a valid pattern.
// If METHOD is present, it must be followed by at least one space or tab.
// Literal (that is, non-wildcard) parts of a pattern match
// the corresponding parts of a request case-sensitively.
// A pattern with no method matches every method. A pattern
// with the method GET matches both GET and HEAD requests.
// Otherwise, the method must match exactly.
// A pattern with no host matches every host.
// A pattern with a host matches URLs on that host only.
// A path can include wildcard segments of the form {NAME} or {NAME...}.
// For example, "/b/{bucket}/o/{objectname...}".
// The wildcard name must be a valid Go identifier.
// Wildcards must be full path segments: they must be preceded by a slash and followed by
// either a slash or the end of the string.
// For example, "/b_{bucket}" is not a valid pattern.
// Normally a wildcard matches only a single path segment,
// ending at the next literal slash (not %2F) in the request URL.
// But if the "..." is present, then the wildcard matches the remainder of the URL path, including slashes.
// (Therefore it is invalid for a "..." wildcard to appear anywhere but at the end of a pattern.)
// The match for a wildcard can be obtained by calling `Request.path_value` with the wildcard's name.
// A trailing slash in a path acts as an anonymous "..." wildcard.
// The special wildcard {$} matches only the end of the URL.
// For example, the pattern "/{$}" matches only the path "/",
// whereas the pattern "/" matches every path.
// For matching, both pattern paths and incoming request paths are unescaped segment by segment.
// So, for example, the path "/a%2Fb/100%25" is treated as having two segments, "a/b" and "100%".
// The pattern "/a%2fb/" matches it, but the pattern "/a/b/" does not.
// # Precedence
// If two or more patterns match a request, then the most specific pattern takes precedence.
// A pattern P1 is more specific than P2 if P1 matches a strict subset of P2’s requests;
// that is, if P2 matches all the requests of P1 and more.
// If neither is more specific, then the patterns conflict.
// There is one exception to this rule, for backwards compatibility:
// if two patterns would otherwise conflict and one has a host while the other does not,
// then the pattern with the host takes precedence.
// If a pattern passed to `ServeMux.handle` or `ServeMux.handle_func` conflicts with
// another pattern that is already registered, those functions panic.
// As an example of the general rule, "/images/thumbnails/" is more specific than "/images/",
// so both can be registered.
// The former matches paths beginning with "/images/thumbnails/"
// and the latter will match any other path in the "/images/" subtree.
// As another example, consider the patterns "GET /" and "/index.html":
// both match a GET request for "/index.html", but the former pattern
// matches all other GET and HEAD requests, while the latter matches any
// request for "/index.html" that uses a different method.
// The patterns conflict.
// # Trailing-slash redirection
// Consider a `ServeMux` with a handler for a subtree, registered using a trailing slash or "..." wildcard.
// If the ServeMux receives a request for the subtree root without a trailing slash,
// it redirects the request by adding the trailing slash.
// This behavior can be overridden with a separate registration for the path without
// the trailing slash or "..." wildcard. For example, registering "/images/" causes ServeMux
// to redirect a request for "/images" to "/images/", unless "/images" has
// been registered separately.
// # Request sanitizing
// ServeMux also takes care of sanitizing the URL request path and the Host
// header, stripping the port number and redirecting any request containing . or
// .. segments or repeated slashes to an equivalent, cleaner URL.
// Escaped path elements such as "%2e" for "." and "%2f" for "/" are preserved
// and aren't considered separators for request routing.
// # Compatibility
// The pattern syntax and matching behavior of ServeMux changed significantly
// in Go 1.22. To restore the old behavior, set the GODEBUG environment variable
// to "httpmuxgo121=1". This setting is read once, at program startup; changes
// during execution will be ignored.
// The backwards-incompatible changes include:
// - Wildcards are just ordinary literal path segments in 1.21.
// For example, the pattern "/{x}" will match only that path in 1.21,
// but will match any one-segment path in 1.22.
// - In 1.21, no pattern was rejected, unless it was empty or conflicted with an existing pattern.
// In 1.22, syntactically invalid patterns will cause `ServeMux.handle` and `ServeMux.handle_func` to panic.
// For example, in 1.21, the patterns "/{"  and "/a{x}" match themselves,
// but in 1.22 they are invalid and will cause a panic when registered.
// - In 1.22, each segment of a pattern is unescaped; this was not done in 1.21.
// For example, in 1.22 the pattern "/%61" matches the path "/a" ("%61" being the URL escape sequence for "a"),
// but in 1.21 it would match only the path "/%2561" (where "%25" is the escape for the percent sign).
// - When matching patterns to paths, in 1.22 each segment of the path is unescaped; in 1.21, the entire path is unescaped.
// This change mostly affects how paths with %2F escapes adjacent to slashes are treated.
// See https://go.dev/issue/21955 for details.
export struct ServeMux {
    mu: sync::RWMutex,
    tree: RoutingNode,
    index: RoutingIndex,
    mux121: ServeMux121,
}

//go:linkname new_serve_mux net/http.NewServeMux
// new_serve_mux allocates and returns a new `ServeMux`.
export function new_serve_mux() -> &ServeMux {
    return &ServeMux {}
}

//go:linkname default_serve_mux net/http.DefaultServeMux
// default_serve_mux is the default `ServeMux` used by `serve`.
export let mutable default_serve_mux = &default_serve_mux_inner

//go:linkname default_serve_mux_inner net/http.defaultServeMux
let mutable default_serve_mux_inner: ServeMux

//go:linkname clean_path net/http.cleanPath
// clean_path returns the canonical path for p, eliminating . and .. elements.
function clean_path(mutable p: string) -> string {
    if p == "" {
        return "/"
    }
    if p[0] != '/' {
        p = "/" + p
    }
    let mutable np = path::clean(p)
    if p[p.length() - 1] == '/' and np != "/" {
        if p.length() == np.length() + 1 and strings::has_prefix(p, np) {
            np = p
        } else {
            np += "/"
        }
    }
    return np
}

//go:linkname strip_host_port net/http.stripHostPort
// strip_host_port returns h without any trailing ":<port>".
function strip_host_port(h: string) -> string {
    if not strings::contains(h, ":") {
        return h
    }
    let (host, _, err) = net::split_host_port(h)
    if err != nil {
        return h
    }
    return host
}

// ServeMux.handler returns the handler to use for the given request,
// consulting r.Method, r.Host, and r.URL.Path. It always returns
// a non-nil handler. If the path is not in its canonical form, the
// handler will be an internally-generated handler that redirects
// to the canonical path. If the host contains a port, it is ignored
// when matching handlers.
// The path and host are used unchanged for CONNECT requests.
// Handler also returns the registered pattern that matches the
// request or, in the case of internally-generated redirects,
// the path that will match after following the redirect.
// If there is no registered handler that applies to the request,
// Handler returns a “page not found” or “method not supported”
// handler and an empty pattern.
// Handler does not modify its argument. In particular, it does not
// populate named path wildcards, so r.PathValue will always return
// the empty string.
export function (mutable mux: &ServeMux).handler(r: &Request) -> (Handler, string) {
    let mutable h: Handler = nil
    if use121 {
        return mux.mux121.find_handler(r)
    }
    let mutable p: string = ""
    (h, p, _, _) = mux.find_handler(r)
    return (h, p)
}

// ServeMux.find_handler finds a handler for a request.
// If there is a matching handler, it returns it and the pattern that matched.
// Otherwise it returns a Redirect or NotFound handler with the path that would match
// after the redirect.
function (mutable mux: &ServeMux).find_handler(mutable r: &Request) -> (Handler, string, &Pattern, [string]) {
    let mutable matches: [string] = nil
    let mutable n: &RoutingNode = nil
    let mutable host = r.url.host
    let escaped_path = r.url.escaped_path()
    let mutable path = escaped_path
    if r.method == "CONNECT" {
        let (_, _, mutable u) = mux.match_or_redirect(host, r.method, path, r.url)
        if u != nil {
            return (redirect_handler(u.string(), STATUS_TEMPORARY_REDIRECT), u.path, nil, nil)
        }
        (n, matches, _) = mux.match_or_redirect(r.host, r.method, path, nil)
    } else {
        host = strip_host_port(r.host)
        path = clean_path(path)
        let mutable u: &url::URL = nil
        (n, matches, u) = mux.match_or_redirect(host, r.method, path, r.url)
        if u != nil {
            return (redirect_handler(u.string(), STATUS_TEMPORARY_REDIRECT), n.pattern.string(), nil, nil)
        }
        if path != escaped_path {
            let mutable pat_str = ""
            if n != nil {
                pat_str = n.pattern.string()
            }
            let mutable u = url_from_escaped(path, r.url.raw_query)
            return (redirect_handler(u.string(), STATUS_TEMPORARY_REDIRECT), pat_str, nil, nil)
        }
    }
    if n == nil {
        let allowed_methods = mux.matching_methods(host, path)
        if allowed_methods.length() > 0 {
            return (function(w: ResponseWriter, r: &Request) {
                w.header().set("Allow", strings::join(allowed_methods, ", "))
                error_val(w, status_text(STATUS_METHOD_NOT_ALLOWED), STATUS_METHOD_NOT_ALLOWED)
            } as HandlerFunc, "", nil, nil)
        }
        return (not_found_handler(), "", nil, nil)
    }
    return (n.handler, n.pattern.string(), n.pattern, matches)
}

// ServeMux.match_or_redirect looks up a node in the tree that matches the host, method and path.
// If the url argument is non-nil, handler also deals with trailing-slash
// redirection: when a path doesn't match exactly, the match is tried again
// after appending "/" to the path. If that second match succeeds, the last
// return value is the URL to redirect to.
function (mutable mux: &ServeMux).match_or_redirect(host: string, method: string, mutable path: string, u: &url::URL) -> (&RoutingNode, [string], &url::URL) {
    let mutable matches: [string] = nil
    mux.mu.r_lock()
    defer mux.mu.r_unlock()
    let mutable n: &RoutingNode = nil
    (n, matches) = mux.tree.match(host, method, path)
    if not exact_match(n, path) and u != nil and not strings::has_suffix(path, "/") and path != "" {
        path += "/"
        let (n2, _) = mux.tree.match(host, method, path)
        if exact_match(n2, path) {
            return (n2, nil, url_from_escaped(path, u.raw_query))
        }
    }
    return (n, matches, nil)
}

//go:linkname url_from_escaped net/http.urlFromEscaped
// url_from_escaped returns a url.URL constructed from an escaped path and a raw
// query.
// It ensures that the Path and RawPath fields are in sync by unescaping the
// escaped path. Populating only the Path field and leaving RawPath empty (or
// failing to keep them in sync) can cause url.URL.String to produce a URL with
// either unexpected escaping (e.g., double-escaping "%" into "%25" in an
// already escaped path) or a lack thereof (e.g., losing the escaping of "%2f"
// and turning it into a literal path separator "/").
function url_from_escaped(escaped: string, raw_query: string) -> &url::URL {
    let (mutable unescaped, err) = url::path_unescape(escaped)
    if err != nil {
        unescaped = escaped
    }
    return &url::URL { path: unescaped, raw_path: escaped, raw_query: raw_query }
}

//go:linkname exact_match net/http.exactMatch
// exact_match reports whether the node's pattern exactly matches the path.
// As a special case, if the node is nil, exactMatch return false.
// Before wildcards were introduced, it was clear that an exact match meant
// that the pattern and path were the same string. The only other possibility
// was that a trailing-slash pattern, like "/", matched a path longer than
// it, like "/a".
// With wildcards, we define an inexact match as any one where a multi wildcard
// matches a non-empty string. All other matches are exact.
// For example, these are all exact matches:
// pattern   path
// /a        /a
// /{x}      /a
// /a/{$}    /a/
// /a/       /a/
// The last case has a multi wildcard (implicitly), but the match is exact because
// the wildcard matches the empty string.
// Examples of matches that are not exact:
// pattern   path
// /         /a
// /a/{x...} /a/b
function exact_match(mutable n: &RoutingNode, path: string) -> boolean {
    if n == nil {
        return false
    }
    if not n.pattern.last_segment().multi {
        return true
    }
    if path.length() > 0 and path[path.length() - 1] != '/' {
        return false
    }
    return n.pattern.segments.length() == strings::count(path, "/")
}

// ServeMux.matching_methods return a sorted list of all methods that would match with the given host and path.
function (mutable mux: &ServeMux).matching_methods(host: string, path: string) -> [string] {
    mux.mu.r_lock()
    defer mux.mu.r_unlock()
    let ms = ({string: boolean})::new()
    mux.tree.matching_methods(host, path, ms)
    if not strings::has_suffix(path, "/") {
        mux.tree.matching_methods(host, path + "/", ms)
    }
    return slices::sorted(maps::keys(ms))
}

// ServeMux.serve_http dispatches the request to the handler whose
// pattern most closely matches the request URL.
export function (mutable mux: &ServeMux).serve_http(w: ResponseWriter, mutable r: &Request) {
    if r.request_uri == "*" {
        if r.proto_at_least(1, 1) {
            w.header().set("Connection", "close")
        }
        w.write_header(STATUS_BAD_REQUEST)
        return
    }
    let mutable h: Handler = nil
    if use121 {
        (h, _) = mux.mux121.find_handler(r)
    } else {
        (h, r.pattern, r.pat, r.matches) = mux.find_handler(r)
    }
    h.serve_http(w, r)
}

// ServeMux.handle registers the handler for the given pattern.
// If the given pattern conflicts with one that is already registered
// or if the pattern is invalid, Handle panics.
// See `ServeMux` for details on valid patterns and conflict rules.
export function (mutable mux: &ServeMux).handle(pattern: string, handler: Handler) {
    if use121 {
        mux.mux121.handle(pattern, handler)
    } else {
        mux.register(pattern, handler)
    }
}

// ServeMux.handle_func registers the handler function for the given pattern.
// If the given pattern conflicts with one that is already registered
// or if the pattern is invalid, HandleFunc panics.
// See `ServeMux` for details on valid patterns and conflict rules.
export function (mutable mux: &ServeMux).handle_func(pattern: string, handler: (ResponseWriter, &Request) -> unit) {
    if use121 {
        mux.mux121.handle_func(pattern, handler)
    } else {
        mux.register(pattern, handler as HandlerFunc)
    }
}

//go:linkname handle net/http.Handle
// handle registers the handler for the given pattern in `default_serve_mux`.
// The documentation for `ServeMux` explains how patterns are matched.
export function handle(pattern: string, handler: Handler) {
    if use121 {
        default_serve_mux.mux121.handle(pattern, handler)
    } else {
        default_serve_mux.register(pattern, handler)
    }
}

//go:linkname handle_func net/http.HandleFunc
// handle_func registers the handler function for the given pattern in `default_serve_mux`.
// The documentation for `ServeMux` explains how patterns are matched.
export function handle_func(pattern: string, handler: (ResponseWriter, &Request) -> unit) {
    if use121 {
        default_serve_mux.mux121.handle_func(pattern, handler)
    } else {
        default_serve_mux.register(pattern, handler as HandlerFunc)
    }
}

function (mutable mux: &ServeMux).register(pattern: string, handler: Handler) {
    {
        let err = mux.register_err(pattern, handler)
        if err != nil {
            panic(err)
        }
    }
}

function (mutable mux: &ServeMux).register_err(patstr: string, handler: Handler) -> Error {
    if patstr == "" {
        return errors::new("http: invalid pattern")
    }
    if handler == nil {
        return errors::new("http: nil handler")
    }
    {
        let (f, ok) = try_as<HandlerFunc>(handler)
        if ok and f == nil {
            return errors::new("http: nil handler")
        }
    }
    let (mutable pat, err) = parse_pattern(patstr)
    if err != nil {
        return fmt::errorf("parsing %q: %w", patstr, err)
    }
    let (_, file, line, ok) = runtime::caller(3)
    if not ok {
        pat.loc = "unknown location"
    } else {
        pat.loc = fmt::sprintf("%s:%d", file, line)
    }
    mux.mu.lock()
    defer mux.mu.unlock()
    {
        let err = mux.index.possibly_conflicting_patterns(pat, function(pat2: &Pattern) -> Error {
            if pat.conflicts_with(pat2) {
                let d = describe_conflict(pat, pat2)
                return fmt::errorf("pattern %q (registered at %s) conflicts with pattern %q (registered at %s):\n%s", pat, pat.loc, pat2, pat2.loc, d)
            }
            return nil
        })
        if err != nil {
            return err
        }
    }
    mux.tree.add_pattern(pat, handler)
    mux.index.add_pattern(pat)
    return nil
}

//go:linkname serve net/http.Serve
// serve accepts incoming HTTP connections on the listener l,
// creating a new service task for each. The service tasks
// read requests and then call handler to reply to them.
// The handler is typically nil, in which case `default_serve_mux` is used.
// HTTP/2 support is only enabled if the Listener returns `&tls::Conn`
// connections or connections which implement the same ConnectionState
// method as *tls.Conn, and the connection state indicates that the "h2"
// protocol was negotiated by ALPN.
// Serve always returns a non-nil error.
export function serve(l: net::Listener, handler: Handler) -> Error {
    let mutable srv = &Server { handler: handler }
    return srv.serve(l)
}

//go:linkname serve_tls net/http.ServeTLS
// serve_tls accepts incoming HTTPS connections on the listener l,
// creating a new service task for each. The service tasks
// read requests and then call handler to reply to them.
// The handler is typically nil, in which case `default_serve_mux` is used.
// Additionally, files containing a certificate and matching private key
// for the server must be provided. If the certificate is signed by a
// certificate authority, the certFile should be the concatenation
// of the server's certificate, any intermediates, and the CA's certificate.
// ServeTLS always returns a non-nil error.
export function serve_tls(l: net::Listener, handler: Handler, cert_file: string, key_file: string) -> Error {
    let mutable srv = &Server { handler: handler }
    return srv.serve_tls(l, cert_file, key_file)
}

// A Server defines parameters for running an HTTP server.
// The zero value for Server is a valid configuration.
export struct Server {
    export addr: string,
    export handler: Handler,
    export disable_general_options_handler: boolean,
    export tls_config: &tls::Config,
    export read_timeout: time::Duration,
    export read_header_timeout: time::Duration,
    export write_timeout: time::Duration,
    export idle_timeout: time::Duration,
    export max_header_bytes: integer,
    export max_header_value_count: integer,
    export tls_next_proto: {string: (&Server, &tls::Conn, Handler) -> unit},
    export conn_state: (net::Conn, ConnState) -> unit,
    export error_log: &log::Logger,
    export base_context: (net::Listener) -> context::Context,
    export conn_context: (context::Context, net::Conn) -> context::Context,
    export http2: &HTTP2Config,
    export protocols: &Protocols,
    export disable_client_priority: boolean,
    in_shutdown: atomic::Bool,
    disable_keep_alives: atomic::Bool,
    next_proto_once: sync::Once,
    next_proto_err: Error,
    mu: sync::Mutex,
    listeners: {&net::Listener: struct {}},
    active_conn: {&Conn: struct {}},
    on_shutdown: [() -> unit],
    h2: &Http2Server,
    h2_config: Http2ExternalServerConfig,
    h2_idle_timeout: time::Duration,
    h3: &Http3ServerHandler,
    listener_group: sync::WaitGroup,
}

// Server.close immediately closes all active net.Listeners and any
// connections in state `STATE_NEW`, `STATE_ACTIVE`, or `STATE_IDLE`. For a
// graceful shutdown, use `Server.shutdown`.
// Close does not attempt to close (and does not even know about)
// any hijacked connections, such as WebSockets.
// Close returns any error returned from closing the `Server`'s
// underlying Listener(s).
export function (mutable s: &Server).close() -> Error {
    s.in_shutdown.store(true)
    s.mu.lock()
    defer s.mu.unlock()
    let err = s.close_listeners_locked()
    s.mu.unlock()
    s.listener_group.wait()
    s.mu.lock()
    for c in s.active_conn.keys() {
        c.rwc.close()
        s.active_conn.remove(c)
    }
    return err
}

// SHUTDOWN_POLL_INTERVAL_MAX is the max polling interval when checking
// quiescence during Server.Shutdown. Polling starts with a small
// interval and backs off to the max.
// Ideally we could find a solution that doesn't involve polling,
// but which also doesn't have a high runtime cost (and doesn't
// involve any contentious mutexes), but that is left as an
// exercise for the reader.
const SHUTDOWN_POLL_INTERVAL_MAX = 500 * time::MILLISECOND

// Server.shutdown gracefully shuts down the server without interrupting any
// active connections. Shutdown works by first closing all open
// listeners, then closing all idle connections, and then waiting
// indefinitely for connections to return to idle and then shut down.
// If the provided context expires before the shutdown is complete,
// Shutdown returns the context's error, otherwise it returns any
// error returned from closing the `Server`'s underlying Listener(s).
// When Shutdown is called, `serve`, `serve_tls`, `listen_and_serve`, and
// `listen_and_serve_tls` immediately return `err_server_closed`. Make sure the
// program doesn't exit and waits instead for Shutdown to return.
// Shutdown does not attempt to close nor wait for hijacked
// connections such as WebSockets. The caller of Shutdown should
// separately notify such long-lived connections of shutdown and wait
// for them to close, if desired. See `Server.register_on_shutdown` for a way to
// register shutdown notification functions.
// Once Shutdown has been called on a server, it may not be reused;
// future calls to methods such as Serve will return ErrServerClosed.
export function (mutable s: &Server).shutdown(ctx: context::Context) -> Error {
    s.in_shutdown.store(true)
    s.mu.lock()
    if s.h3 != nil {
        s.h3.shutdown_ctx = ctx
    }
    let lnerr = s.close_listeners_locked()
    for f in s.on_shutdown {
        concurrently { f() }
    }
    s.mu.unlock()
    s.listener_group.wait()
    let mutable poll_interval_base = time::MILLISECOND
    let next_poll_interval = function() -> time::Duration {
        let interval = poll_interval_base + (rand::int_n((poll_interval_base / 10) as integer) as time::Duration)
        poll_interval_base *= 2
        if poll_interval_base > SHUTDOWN_POLL_INTERVAL_MAX {
            poll_interval_base = SHUTDOWN_POLL_INTERVAL_MAX
        }
        return interval
    }
    let mutable timer = time::new_timer(next_poll_interval())
    defer timer.stop()
    loop {
        if s.close_idle_conns() {
            return lnerr
        }
        wait race {
            ctx.done().receive() => {
                return ctx.err()
            }
            timer.c.receive() => {
                timer.reset(next_poll_interval())
            }
        }
    }
}

// Server.register_on_shutdown registers a function to call on `Server.shutdown`.
// This can be used to gracefully shutdown connections that have
// undergone ALPN protocol upgrade or that have been hijacked.
// This function should start protocol-specific graceful shutdown,
// but should not wait for shutdown to complete.
export function (mutable s: &Server).register_on_shutdown(f: () -> unit) {
    s.mu.lock()
    s.on_shutdown = s.on_shutdown.appending(f)
    s.mu.unlock()
}

// Server.close_idle_conns closes all idle connections and reports whether the
// server is quiescent.
function (mutable s: &Server).close_idle_conns() -> boolean {
    s.mu.lock()
    defer s.mu.unlock()
    let mutable quiescent = true
    for c in s.active_conn.keys() {
        let (mutable st, unix_sec) = c.get_state()
        if st == STATE_NEW and unix_sec < time::now().unix() - 5 {
            st = STATE_IDLE
        }
        if st != STATE_IDLE or unix_sec == 0 {
            quiescent = false
            continue
        }
        c.rwc.close()
        s.active_conn.remove(c)
    }
    return quiescent
}

function (s: &Server).close_listeners_locked() -> Error {
    let mutable err: Error = nil
    for ln in s.listeners.keys() {
        {
            let cerr = (*ln).close()
            if cerr != nil and err == nil {
                err = cerr
            }
        }
    }
    return err
}

// A ConnState represents the state of a client connection to a server.
// It's used by the optional `Server.conn_state` hook.
export type ConnState = integer

// STATE_NEW represents a new connection that is expected to
// send a request immediately. Connections begin at this
// state and then transition to either StateActive or
// StateClosed.
export const STATE_NEW: ConnState = 0

// STATE_ACTIVE represents a connection that has read 1 or more
// bytes of a request. The Server.ConnState hook for
// StateActive fires before the request has entered a handler
// and doesn't fire again until the request has been
// handled. After the request is handled, the state
// transitions to StateClosed, StateHijacked, or StateIdle.
// For HTTP/2, StateActive fires on the transition from zero
// to one active request, and only transitions away once all
// active requests are complete. That means that ConnState
// cannot be used to do per-request work; ConnState only notes
// the overall state of the connection.
export const STATE_ACTIVE: ConnState = 1

// STATE_IDLE represents a connection that has finished
// handling a request and is in the keep-alive state, waiting
// for a new request. Connections transition from StateIdle
// to either StateActive or StateClosed.
export const STATE_IDLE: ConnState = 2

// STATE_HIJACKED represents a hijacked connection.
// This is a terminal state. It does not transition to StateClosed.
export const STATE_HIJACKED: ConnState = 3

// STATE_CLOSED represents a closed connection.
// This is a terminal state. Hijacked connections do not
// transition to StateClosed.
export const STATE_CLOSED: ConnState = 4

//go:linkname state_name net/http.stateName
let state_name = {
    STATE_NEW: "new",
    STATE_ACTIVE: "active",
    STATE_IDLE: "idle",
    STATE_HIJACKED: "hijacked",
    STATE_CLOSED: "closed",
}

export function (c: ConnState).string() -> string {
    return state_name[c]
}

// ServerHandler delegates to either the server's Handler or
// DefaultServeMux and also handles "OPTIONS *" requests.
struct ServerHandler {
    srv: &Server,
}

// ServerHandler.serve_http should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/erda-project/erda-infra
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname bad_serve_http net/http.serverHandler.ServeHTTP
export function (sh: ServerHandler).serve_http(rw: ResponseWriter, req: &Request) {
    let mutable handler = sh.srv.handler
    if handler == nil {
        handler = default_serve_mux
    }
    if not sh.srv.disable_general_options_handler and req.request_uri == "*" and req.method == "OPTIONS" {
        handler = GlobalOptionsHandler {}
    }
    handler.serve_http(rw, req)
}

extern function bad_serve_http(_: ServerHandler, _: ResponseWriter, _: &Request)

//go:linkname allow_query_semicolons net/http.AllowQuerySemicolons
// allow_query_semicolons returns a handler that serves requests by converting any
// unescaped semicolons in the URL query to ampersands, and invoking the handler h.
// This restores the pre-Go 1.17 behavior of splitting query parameters on both
// semicolons and ampersands. (See golang.org/issue/25192). Note that this
// behavior doesn't match that of many proxies, and the mismatch can lead to
// security issues.
// AllowQuerySemicolons should be invoked before `Request.parse_form` is called.
export function allow_query_semicolons(h: Handler) -> Handler {
    return function(w: ResponseWriter, r: &Request) {
        if strings::contains(r.url.raw_query, ";") {
            let mutable r2 = &Request {}
            *r2 = *r
            r2.url = &url::URL {}
            *r2.url = *r.url
            r2.url.raw_query = strings::replace_all(r.url.raw_query, ";", "&")
            h.serve_http(w, r2)
        } else {
            h.serve_http(w, r)
        }
    } as HandlerFunc
}

// Server.listen_and_serve listens on the TCP network address s.Addr and then
// calls `serve` to handle requests on incoming connections.
// Accepted connections are configured to enable TCP keep-alives.
// If s.Addr is blank, ":http" is used.
// ListenAndServe always returns a non-nil error. After `Server.shutdown` or `Server.close`,
// the returned error is `err_server_closed`.
export function (mutable s: &Server).listen_and_serve() -> Error {
    if s.shutting_down() {
        return err_server_closed
    }
    let mutable addr = s.addr
    if addr == "" {
        addr = ":http"
    }
    let (ln, err) = net::listen("tcp", addr)
    if err != nil {
        return err
    }
    return s.serve(ln)
}

//go:linkname test_hook_server_serve net/http.testHookServerServe
let mutable test_hook_server_serve: (&Server, net::Listener) -> unit

// Server.should_configure_http2_for_serve reports whether Server.Serve should configure
// automatic HTTP/2. (which sets up the s.TLSNextProto map)
function (mutable s: &Server).should_configure_http2_for_serve() -> boolean {
    if s.tls_config == nil {
        return true
    }
    if s.protocols_inner().unencrypted_http2() {
        return true
    }
    return slices::contains(s.tls_config.next_protos, "h2")
}

//go:linkname err_server_closed net/http.ErrServerClosed
// err_server_closed is returned by the `Server.serve`, `serve_tls`, `listen_and_serve`,
// and `listen_and_serve_tls` methods after a call to `Server.shutdown` or `Server.close`.
export let err_server_closed = errors::new("http: Server closed")

// Server.serve accepts incoming connections on the Listener l, creating a
// new service task for each. The service tasks read requests and
// then call s.Handler to reply to them.
// HTTP/2 support is only enabled if the Listener returns `&tls::Conn`
// connections and they were configured with "h2" in the TLS
// Config.NextProtos.
// Serve always returns a non-nil error and closes l.
// After `Server.shutdown` or `Server.close`, the returned error is `err_server_closed`.
export function (mutable s: &Server).serve(mutable l: net::Listener) -> Error {
    {
        let (conf, ok) = try_as<Http2ExternalServerConfig>(l)
        if ok {
            s.set_http2_config(conf)
            return nil
        }
    }
    {
        let fn = test_hook_server_serve
        if fn != nil {
            fn(s, l)
        }
    }
    let orig_listener = l
    l = &OnceCloseListener { listener: l }
    defer l.close()
    {
        let err = s.setup_http2_serve()
        if err != nil {
            return err
        }
    }
    if not s.track_listener(&l, true) {
        return err_server_closed
    }
    defer s.track_listener(&l, false)
    let mutable base_ctx = context::background()
    if s.base_context != nil {
        base_ctx = s.base_context(orig_listener)
        if base_ctx == nil {
            panic("BaseContext returned a nil context")
        }
    }
    let mutable temp_delay: time::Duration = 0
    let ctx = context::with_value(base_ctx, server_context_key, s)
    loop {
        let (rw, err) = l.accept()
        if err != nil {
            if s.shutting_down() {
                return err_server_closed
            }
            {
                let (ne, ok) = try_as<net::ErrorValue>(err)
                if ok and ne.temporary() {
                    if temp_delay == 0 {
                        temp_delay = 5 * time::MILLISECOND
                    } else {
                        temp_delay *= 2
                    }
                    {
                        let max = 1 * time::SECOND
                        if temp_delay > max {
                            temp_delay = max
                        }
                    }
                    s.logf("http: Accept error: %v; retrying in %v", err, temp_delay)
                    time::sleep(temp_delay)
                    continue
                }
            }
            return err
        }
        let mutable conn_ctx = ctx
        {
            let cc = s.conn_context
            if cc != nil {
                conn_ctx = cc(conn_ctx, rw)
                if conn_ctx == nil {
                    panic("ConnContext returned nil")
                }
            }
        }
        temp_delay = 0
        let mutable c = s.new_conn(rw)
        c.set_state(c.rwc, STATE_NEW, RUN_HOOKS)
        concurrently { c.serve(conn_ctx) }
    }
}

function (s: &Server).setup_tls_config(cert_file: string, key_file: string, next_protos: [string]) -> (&tls::Config, Error) {
    let mutable config = clone_tls_config(s.tls_config)
    config.next_protos = next_protos
    let config_has_cert = config.certificates.length() > 0 or config.get_certificate != nil or config.get_config_for_client != nil
    if not config_has_cert or cert_file != "" or key_file != "" {
        let mutable err: Error = nil
        config.certificates = ([tls::Certificate])::with_length(1)
        (config.certificates[0], err) = tls::load_x509_key_pair(cert_file, key_file)
        if err != nil {
            return (nil, err)
        }
    }
    return (config, nil)
}

// Server.serve_tls accepts incoming connections on the Listener l, creating a
// new service task for each. The service tasks perform TLS
// setup and then read requests, calling s.Handler to reply to them.
// Files containing a certificate and matching private key for the
// server must be provided if neither the `Server`'s
// TLSConfig.Certificates, TLSConfig.GetCertificate nor
// config.GetConfigForClient are populated.
// If the certificate is signed by a certificate authority, the
// certFile should be the concatenation of the server's certificate,
// any intermediates, and the CA's certificate.
// ServeTLS always returns a non-nil error. After `Server.shutdown` or `Server.close`, the
// returned error is `err_server_closed`.
export function (mutable s: &Server).serve_tls(l: net::Listener, cert_file: string, key_file: string) -> Error {
    {
        let err = s.setup_http2_serve_tls()
        if err != nil {
            return err
        }
    }
    let mutable next_protos: [string] = nil
    if s.tls_config != nil {
        next_protos = s.tls_config.next_protos
    }
    let (config, err) = s.setup_tls_config(cert_file, key_file, adjust_next_protos(next_protos, s.protocols_inner()))
    if err != nil {
        return err
    }
    let tls_listener = tls::new_listener(l, config)
    return s.serve(tls_listener)
}

function (s: &Server).protocols_inner() -> Protocols {
    if s.protocols != nil {
        if s.protocols.empty() {
            let mutable p = Protocols {}
            p.set_http1(true)
            return p
        }
        return *s.protocols
    }
    let (_, has_h2) = s.tls_next_proto["h2"]
    let mutable http2_disabled = s.tls_next_proto != nil and not has_h2
    if http2server.value() == "0" and not has_h2 {
        http2_disabled = true
    }
    let mutable p = Protocols {}
    p.set_http1(true)
    if not http2_disabled {
        p.set_http2(true)
    }
    return p
}

//go:linkname adjust_next_protos net/http.adjustNextProtos
// adjust_next_protos adds or removes "http/1.1" and "h2" entries from
// a tls.Config.NextProtos list, according to the set of protocols in protos.
function adjust_next_protos(mutable next_protos: [string], protos: Protocols) -> [string] {
    next_protos = slices::clone(next_protos)
    let mutable have = Protocols {}
    next_protos = slices::delete_func(next_protos, function(s: string) -> boolean {
        when s is {
            "http/1.1" => {
                if not protos.http1() {
                    return true
                }
                have.set_http1(true)
            }
            "h2" => {
                if not protos.http2() {
                    return true
                }
                have.set_http2(true)
            }
        }
        return false
    })
    if protos.http2() and not have.http2() {
        next_protos = next_protos.appending("h2")
    }
    if protos.http1() and not have.http1() {
        next_protos = next_protos.appending("http/1.1")
    }
    return next_protos
}

// Server.track_listener adds or removes a net.Listener to the set of tracked
// listeners.
// We store a pointer to interface in the map set, in case the
// net.Listener is not comparable. This is safe because we only call
// trackListener via Serve and can track+defer untrack the same
// pointer to local variable there. We never need to compare a
// Listener from another caller.
// It reports whether the server is still up (not Shutdown or Closed).
function (mutable s: &Server).track_listener(ln: &net::Listener, add: boolean) -> boolean {
    s.mu.lock()
    defer s.mu.unlock()
    if s.listeners == nil {
        s.listeners = ({&net::Listener: struct {}})::new()
    }
    if add {
        if s.shutting_down() {
            return false
        }
        s.listeners[ln] = struct {}
        s.listener_group.add(1)
    } else {
        s.listeners.remove(ln)
        s.listener_group.done()
    }
    return true
}

function (mutable s: &Server).track_conn(c: &Conn, add: boolean) {
    s.mu.lock()
    defer s.mu.unlock()
    if s.active_conn == nil {
        s.active_conn = ({&Conn: struct {}})::new()
    }
    if add {
        s.active_conn[c] = struct {}
    } else {
        s.active_conn.remove(c)
    }
}

function (s: &Server).idle_timeout_inner() -> time::Duration {
    if s.idle_timeout != 0 {
        return s.idle_timeout
    }
    return s.read_timeout
}

function (s: &Server).read_header_timeout_inner() -> time::Duration {
    if s.read_header_timeout != 0 {
        return s.read_header_timeout
    }
    return s.read_timeout
}

function (mutable s: &Server).do_keep_alives() -> boolean {
    return not s.disable_keep_alives.load() and not s.shutting_down()
}

function (mutable s: &Server).shutting_down() -> boolean {
    return s.in_shutdown.load()
}

// Server.set_keep_alives_enabled controls whether HTTP keep-alives are enabled.
// By default, keep-alives are always enabled. Only very
// resource-constrained environments or servers in the process of
// shutting down should disable them.
export function (mutable s: &Server).set_keep_alives_enabled(v: boolean) {
    if v {
        s.disable_keep_alives.store(false)
        return
    }
    s.disable_keep_alives.store(true)
    s.close_idle_conns()
}

function (mutable s: &Server).logf(format: string, args: [any]...) {
    if s.error_log != nil {
        s.error_log.printf(format, args...)
    } else {
        log::printf(format, args...)
    }
}

// logf prints to the ErrorLog of the *Server associated with request r
// via ServerContextKey. If there's no associated server, or if ErrorLog
// is nil, logging is done via the log package's standard logger.
function logf(mutable r: &Request, format: string, args: [any]...) {
    let (mutable s, _) = try_as<&Server>(r.context().value(server_context_key))
    if s != nil and s.error_log != nil {
        s.error_log.printf(format, args...)
    } else {
        log::printf(format, args...)
    }
}

//go:linkname listen_and_serve net/http.ListenAndServe
// listen_and_serve listens on the TCP network address addr and then calls
// `serve` with handler to handle requests on incoming connections.
// Accepted connections are configured to enable TCP keep-alives.
// The handler is typically nil, in which case `default_serve_mux` is used.
// ListenAndServe always returns a non-nil error.
export function listen_and_serve(addr: string, handler: Handler) -> Error {
    let mutable server = &Server { addr: addr, handler: handler }
    return server.listen_and_serve()
}

//go:linkname listen_and_serve_tls net/http.ListenAndServeTLS
// listen_and_serve_tls acts identically to `listen_and_serve`, except that it
// expects HTTPS connections. Additionally, files containing a certificate and
// matching private key for the server must be provided. If the certificate
// is signed by a certificate authority, the certFile should be the concatenation
// of the server's certificate, any intermediates, and the CA's certificate.
export function listen_and_serve_tls(addr: string, cert_file: string, key_file: string, handler: Handler) -> Error {
    let mutable server = &Server { addr: addr, handler: handler }
    return server.listen_and_serve_tls(cert_file, key_file)
}

// Http3ServerHandler implements an interface in an external library that
// supports HTTP/3, allowing an external implementation of HTTP/3 to be used
// via net/http. See https://go.dev/issue/77440 for details.
// This is currently only used with golang.org/x/net/internal/http3, to allow
// us to test our HTTP/3 implementation against tests in net/http. HTTP/3 is
// not yet accessible to end-users.
struct Http3ServerHandler {
    handler: ServerHandler,
    tls_config_field: &tls::Config,
    base_ctx: context::Context,
    errc: Channel<Error>,
    shutdown_ctx: context::Context,
}

// Http3ServerHandler.serve_http ensures that http3ServerHandler implements the Handler interface,
// and gives an HTTP/3 server implementation access to the net/http handler.
export function (h: &Http3ServerHandler).serve_http(w: ResponseWriter, r: &Request) {
    h.handler.serve_http(w, r)
}

// Http3ServerHandler.addr gives an HTTP/3 server implementation the address that it should listen
// on.
export function (h: &Http3ServerHandler).addr() -> string {
    return h.handler.srv.addr
}

// Http3ServerHandler.tls_config gives an HTTP/3 server implementation the *tls.Config that it
// should use.
export function (h: &Http3ServerHandler).tls_config() -> &tls::Config {
    return h.tls_config_field
}

// Http3ServerHandler.base_context gives an HTTP/3 server implementation the base context to use
// for server requests.
export function (h: &Http3ServerHandler).base_context() -> context::Context {
    return h.base_ctx
}

// Http3ServerHandler.listen_err_hook should be called by an HTTP/3 server implementation to
// propagate any error it encounters when trying to listen, if any, to
// net/http.
export function (h: &Http3ServerHandler).listen_err_hook(err: Error) {
    h.errc.send(err)
}

// Http3ServerHandler.shutdown_context gives an HTTP/3 server implementation the context that is
// used when `Server.shutdown` is called. This allows an HTTP/3 server
// implementation to know how long it can take to gracefully shutdown in the
// function it registers with `Server.register_on_shutdown`. Callers must not use
// this method for any other purpose.
export function (h: &Http3ServerHandler).shutdown_context() -> context::Context {
    return h.shutdown_ctx
}

// Server.listen_and_serve_tls listens on the TCP network address s.Addr and
// then calls `serve_tls` to handle requests on incoming TLS connections.
// Accepted connections are configured to enable TCP keep-alives.
// Filenames containing a certificate and matching private key for the
// server must be provided if neither the `Server`'s TLSConfig.Certificates
// nor TLSConfig.GetCertificate are populated. If the certificate is
// signed by a certificate authority, the certFile should be the
// concatenation of the server's certificate, any intermediates, and
// the CA's certificate.
// If s.Addr is blank, ":https" is used.
// ListenAndServeTLS always returns a non-nil error. After `Server.shutdown` or
// `Server.close`, the returned error is `err_server_closed`.
export function (mutable s: &Server).listen_and_serve_tls(cert_file: string, key_file: string) -> Error {
    if s.shutting_down() {
        return err_server_closed
    }
    let mutable addr = s.addr
    if addr == "" {
        addr = ":https"
    }
    let p = s.protocols_inner()
    if p.http3() {
        let (fn, ok) = s.tls_next_proto["http/3"]
        if not ok {
            return errors::new("http: Server.Protocols contains HTTP3, but Server does not support HTTP/3")
        }
        let (config, err) = s.setup_tls_config(cert_file, key_file, ["h3"])
        if err != nil {
            return err
        }
        let errc = Channel<Error>::new(1)
        s.mu.lock()
        s.h3 = &Http3ServerHandler {
            handler: ServerHandler { srv: s },
            tls_config_field: config,
            base_ctx: context::with_value(context::background(), server_context_key, s),
            errc: errc,
        }
        s.mu.unlock()
        concurrently { fn(s, nil, s.h3) }
        {
            let err = errc.receive()
            if err != nil {
                return err
            }
        }
    }
    if not p.http1() and not p.http2() and not p.unencrypted_http2() {
        return nil
    }
    let (ln, err) = net::listen("tcp", addr)
    if err != nil {
        return err
    }
    defer ln.close()
    return s.serve_tls(ln, cert_file, key_file)
}

// Server.setup_http2_serve_tls conditionally configures HTTP/2 on
// s and reports whether there was an error setting it up. If it is
// not configured for policy reasons, nil is returned.
function (mutable s: &Server).setup_http2_serve_tls() -> Error {
    s.next_proto_once.do(s.once_set_next_proto_defaults)
    return s.next_proto_err
}

// Server.setup_http2_serve is called from (*Server).Serve and conditionally
// configures HTTP/2 on s using a more conservative policy than
// setupHTTP2_ServeTLS because Serve is called after tls.Listen,
// and may be called concurrently. See shouldConfigureHTTP2ForServe.
// The tests named TestTransportAutomaticHTTP2* and
// TestConcurrentServerServe in server_test.go demonstrate some
// of the supported use cases and motivations.
function (mutable s: &Server).setup_http2_serve() -> Error {
    s.next_proto_once.do(s.once_set_next_proto_defaults_serve)
    return s.next_proto_err
}

function (mutable s: &Server).once_set_next_proto_defaults_serve() {
    if s.should_configure_http2_for_serve() {
        s.once_set_next_proto_defaults()
    }
}

let mutable http2server = godebug::new("http2server")

// Server.once_set_next_proto_defaults configures HTTP/2, if the user hasn't
// configured otherwise. (by setting s.TLSNextProto non-nil)
// It must only be called via s.nextProtoOnce (use s.setupHTTP2_*).
function (mutable s: &Server).once_set_next_proto_defaults() {
    if omit_bundled_http2 {
        return
    }
    let p = s.protocols_inner()
    if not p.http2() and not p.unencrypted_http2() {
        return
    }
    if http2server.value() == "0" {
        http2server.inc_non_default()
        return
    }
    {
        let (_, ok) = s.tls_next_proto["h2"]
        if ok {
            return
        }
    }
    s.configure_http2()
}

//go:linkname timeout_handler net/http.TimeoutHandler
// timeout_handler returns a `Handler` that runs h with the given time limit.
// The new Handler calls h.ServeHTTP to handle each request, but if a
// call runs for longer than its time limit, the handler responds with
// a 503 Service Unavailable error and the given message in its body.
// (If msg is empty, a suitable default message will be sent.)
// After such a timeout, writes by h to its `ResponseWriter` will return
// `err_handler_timeout`.
// TimeoutHandler supports the `Pusher` interface but does not support
// the `Hijacker` or `Flusher` interfaces.
export function timeout_handler(h: Handler, dt: time::Duration, msg: string) -> Handler {
    return &TimeoutHandler { handler: h, body: msg, dt: dt }
}

//go:linkname err_handler_timeout net/http.ErrHandlerTimeout
// err_handler_timeout is returned on `ResponseWriter` Write calls
// in handlers which have timed out.
export let err_handler_timeout = errors::new("http: Handler timeout")

struct TimeoutHandler {
    handler: Handler,
    body: string,
    dt: time::Duration,
    test_context: context::Context,
}

function (h: &TimeoutHandler).error_body() -> string {
    if h.body != "" {
        return h.body
    }
    return "<html><head><title>Timeout</title></head><body><h1>Timeout</h1></body></html>"
}

export function (mutable h: &TimeoutHandler).serve_http(w: ResponseWriter, mutable r: &Request) {
    let mutable ctx = h.test_context
    if ctx == nil {
        let mutable cancel_ctx: context::CancelFunc = nil
        (ctx, cancel_ctx) = context::with_timeout(r.context(), h.dt)
        defer cancel_ctx()
    }
    r = r.with_context(ctx)
    let done = Channel<struct {}>::new()
    let mutable tw = &TimeoutWriter { w: w, h: Header::new(), req: r }
    let panic_chan = Channel<any>::new(1)
    concurrently { function() {
        defer function() {
            {
                let p = recover()
                if p != nil {
                    panic_chan.send(p)
                }
            }
        }()
        h.handler.serve_http(tw, r)
        done.close()
    }() }
    wait race {
        let p = panic_chan.receive() => {
            panic(p)
        }
        done.receive() => {
            tw.mu.lock()
            defer tw.mu.unlock()
            let dst = w.header()
            maps::copy(dst, tw.h)
            if not tw.wrote_header {
                tw.code = STATUS_OK
            }
            w.write_header(tw.code)
            w.write(tw.wbuf.bytes())
        }
        ctx.done().receive() => {
            tw.mu.lock()
            defer tw.mu.unlock()
            {
                let err = ctx.err()
                when err is {
                    context::deadline_exceeded => {
                        w.write_header(STATUS_SERVICE_UNAVAILABLE)
                        io::write_string(w, h.error_body())
                        tw.err = err_handler_timeout
                    }
                    _ => {
                        w.write_header(STATUS_SERVICE_UNAVAILABLE)
                        tw.err = err
                    }
                }
            }
        }
    }
}

struct TimeoutWriter {
    w: ResponseWriter,
    h: Header,
    wbuf: bytes::Buffer,
    req: &Request,
    mu: sync::Mutex,
    err: Error,
    wrote_header: boolean,
    code: integer,
}

// TimeoutWriter.push implements the `Pusher` interface.
export function (tw: &TimeoutWriter).push(target: string, opts: &PushOptions) -> Error {
    {
        let (pusher, ok) = try_as<Pusher>(tw.w)
        if ok {
            return pusher.push(target, opts)
        }
    }
    return err_not_supported
}

export function (tw: &TimeoutWriter).header() -> Header {
    return tw.h
}

export function (mutable tw: &TimeoutWriter).write(p: [byte]) -> (integer, Error) {
    tw.mu.lock()
    defer tw.mu.unlock()
    if tw.err != nil {
        return (0, tw.err)
    }
    if not tw.wrote_header {
        tw.write_header_locked(STATUS_OK)
    }
    return tw.wbuf.write(p)
}

function (mutable tw: &TimeoutWriter).write_header_locked(code: integer) {
    check_write_header_code(code)
    when {
        tw.err != nil => {
            return
        }
        tw.wrote_header => {
            if tw.req != nil {
                let caller = relevant_caller()
                logf(tw.req, "http: superfluous response.WriteHeader call from %s (%s:%d)", caller.function, path::base(caller.file), caller.line)
            }
        }
        _ => {
            tw.wrote_header = true
            tw.code = code
        }
    }
}

export function (mutable tw: &TimeoutWriter).write_header(code: integer) {
    tw.mu.lock()
    defer tw.mu.unlock()
    tw.write_header_locked(code)
}

// OnceCloseListener wraps a net.Listener, protecting it from
// multiple Close calls.
struct OnceCloseListener {
    export listener: net::Listener,
    once: sync::Once,
    close_err: Error,
}

export function (self_recv: OnceCloseListener).accept() -> (net::Conn, Error) {
    return self_recv.listener.accept()
}

export function (self_recv: OnceCloseListener).addr() -> net::Addr {
    return self_recv.listener.addr()
}

export function (mutable oc: &OnceCloseListener).close() -> Error {
    oc.once.do(oc.close_inner)
    return oc.close_err
}

function (mutable oc: &OnceCloseListener).close_inner() {
    oc.close_err = oc.listener.close()
}

// GlobalOptionsHandler responds to "OPTIONS *" requests.
struct GlobalOptionsHandler {}

export function (GlobalOptionsHandler).serve_http(w: ResponseWriter, r: &Request) {
    w.header().set("Content-Length", "0")
    if r.content_length != 0 {
        let mb = max_bytes_reader(w, r.body, 4 << 10)
        io::copy(io::discard, mb)
    }
}

// InitALPNRequest is an HTTP handler that initializes certain
// uninitialized fields in its *Request. Such partially-initialized
// Requests come from ALPN protocol handlers.
struct InitALPNRequest {
    ctx: context::Context,
    c: &tls::Conn,
    h: ServerHandler,
}

// InitALPNRequest.base_context is an exported but unadvertised [http.Handler] method
// recognized by x/net/http2 to pass down a context; the TLSNextProto
// API predates context support so we shoehorn through the only
// interface we have available.
export function (h: InitALPNRequest).base_context() -> context::Context {
    return h.ctx
}

export function (mutable h: InitALPNRequest).serve_http(rw: ResponseWriter, mutable req: &Request) {
    if req.tls == nil {
        req.tls = &tls::ConnectionState {}
        *req.tls = h.c.connection_state()
    }
    if req.body == nil {
        req.body = no_body
    }
    if req.remote_addr == "" {
        req.remote_addr = h.c.remote_addr().string()
    }
    h.h.serve_http(rw, req)
}

// LoggingConn is used for debugging.
struct LoggingConn {
    name: string,
    export conn: net::Conn,
}

export function (self_recv: LoggingConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: LoggingConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: LoggingConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: LoggingConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: LoggingConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

//go:linkname uniq_name_mu net/http.uniqNameMu
let mutable uniq_name_mu: sync::Mutex

//go:linkname uniq_name_next net/http.uniqNameNext
let mutable uniq_name_next = ({string: integer})::new()

//go:linkname new_logging_conn net/http.newLoggingConn
function new_logging_conn(base_name: string, c: net::Conn) -> net::Conn {
    uniq_name_mu.lock()
    defer uniq_name_mu.unlock()
    uniq_name_next[base_name] += 1
    return &LoggingConn { name: fmt::sprintf("%s-%d", base_name, uniq_name_next[base_name]), conn: c }
}

export function (c: &LoggingConn).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    log::printf("%s.Write(%d) = ....", c.name, p.length())
    (n, err) = c.conn.write(p)
    log::printf("%s.Write(%d) = %d, %v", c.name, p.length(), n, err)
    return (n, err)
}

export function (c: &LoggingConn).read(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    log::printf("%s.Read(%d) = ....", c.name, p.length())
    (n, err) = c.conn.read(p)
    log::printf("%s.Read(%d) = %d, %v", c.name, p.length(), n, err)
    return (n, err)
}

export function (c: &LoggingConn).close() -> Error {
    let mutable err: Error = nil
    log::printf("%s.Close() = ...", c.name)
    err = c.conn.close()
    log::printf("%s.Close() = %v", c.name, err)
    return err
}

// CheckConnErrorWriter writes to c.rwc and records any write errors to c.werr.
// It only contains one field (and a pointer field at that), so it
// fits in an interface value without an extra allocation.
struct CheckConnErrorWriter {
    c: &Conn,
}

export function (mutable w: CheckConnErrorWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = w.c.rwc.write(p)
    if err != nil and w.c.werr == nil {
        w.c.werr = err
        w.c.cancel_ctx()
    }
    return (n, err)
}

//go:linkname num_leading_c_ror_lf net/http.numLeadingCRorLF
function num_leading_c_ror_lf(v: [byte]) -> integer {
    let mutable n: integer = 0
    for b in v {
        if b == '\r' or b == '\n' {
            n += 1
            continue
        }
        break
    }
    return n
}

//go:linkname tls_record_header_looks_like_http net/http.tlsRecordHeaderLooksLikeHTTP
// tls_record_header_looks_like_http reports whether a TLS record header
// looks like it might've been a misdirected plaintext HTTP request.
function tls_record_header_looks_like_http(hdr: [byte; 5]) -> boolean {
    when hdr[..] as string is {
        "GET /" | "HEAD " | "POST " | "PUT /" | "OPTIO" => {
            return true
        }
    }
    return false
}

//go:linkname max_bytes_handler net/http.MaxBytesHandler
// max_bytes_handler returns a `Handler` that runs h with its `ResponseWriter` and `Request.body` wrapped by a MaxBytesReader.
export function max_bytes_handler(h: Handler, n: int64) -> Handler {
    return function(w: ResponseWriter, r: &Request) {
        let mutable r2 = *r
        r2.body = max_bytes_reader(w, r.body, n)
        h.serve_http(w, &r2)
    } as HandlerFunc
}
