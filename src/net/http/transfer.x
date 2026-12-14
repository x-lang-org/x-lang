// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/transfer.go
module http

import bufio
import bytes
import errors
import fmt
import internal.godebug
import io
import maps
import math
import net.http.httptrace
import net.http.internal
import net.http.internal.ascii
import net.textproto
import reflect
import slices
import strconv
import strings
import sync
import time
import "golang.org/x/net/http/httpguts"

// err_line_too_long is returned when reading request or response bodies
// with malformed chunked encoding.
export let err_line_too_long = internal::err_line_too_long

struct ErrorReader {
    err: Error,
}

export function (r: ErrorReader).read(p: [byte]) -> (integer, Error) {
    return (0, r.err)
}

struct ByteReader {
    b: byte,
    done: boolean,
}

export function (mutable br: &ByteReader).read(mutable p: [byte]) -> (integer, Error) {
    if br.done {
        return (0, io::eof)
    }
    if p.length() == 0 {
        return (0, nil)
    }
    br.done = true
    p[0] = br.b
    return (1, io::eof)
}

// TransferWriter inspects the fields of a user-supplied Request or Response,
// sanitizes them without changing the user object and provides methods for
// writing the respective header, body and trailer in wire format.
struct TransferWriter {
    export method: string,
    export body: io::Reader,
    export body_closer: io::Closer,
    export response_to_head: boolean,
    export content_length: int64,
    export close: boolean,
    export transfer_encoding: [string],
    export header: Header,
    export trailer: Header,
    export is_response: boolean,
    body_read_error: Error,
    export flush_headers: boolean,
    export byte_read_ch: Channel<ReadResult>,
}

function new_transfer_writer(r: any) -> (&TransferWriter, Error) {
    let mutable t: &TransferWriter = nil
    t = &TransferWriter {}
    let mutable at_least_http11 = false
    when r is {
        &Request as rr => {
            if rr.content_length != 0 and rr.body == nil {
                return (nil, fmt::errorf("http: Request.ContentLength=%d with nil Body", rr.content_length))
            }
            t.method = value_or_default(rr.method, "GET")
            t.close = rr.close
            t.transfer_encoding = rr.transfer_encoding
            t.header = rr.header
            t.trailer = rr.trailer
            t.body = rr.body
            t.body_closer = rr.body
            t.content_length = rr.outgoing_length()
            if t.content_length < 0 and t.transfer_encoding.length() == 0 and t.should_send_chunked_request_body() {
                t.transfer_encoding = ["chunked"]
            }
            if t.content_length != 0 and not is_known_in_memory_reader(t.body) {
                t.flush_headers = true
            }
            at_least_http11 = true
        }
        &Response as rr => {
            t.is_response = true
            if rr.request != nil {
                t.method = rr.request.method
            }
            t.body = rr.body
            t.body_closer = rr.body
            t.content_length = rr.content_length
            t.close = rr.close
            t.transfer_encoding = rr.transfer_encoding
            t.header = rr.header
            t.trailer = rr.trailer
            at_least_http11 = rr.proto_at_least(1, 1)
            t.response_to_head = no_response_body_expected(t.method)
        }
    }
    if t.response_to_head {
        t.body = nil
        if chunked(t.transfer_encoding) {
            t.content_length = -1
        }
    } else {
        if not at_least_http11 or t.body == nil {
            t.transfer_encoding = nil
        }
        if chunked(t.transfer_encoding) {
            t.content_length = -1
        } else if t.body == nil {
            t.content_length = 0
        }
    }
    if not chunked(t.transfer_encoding) {
        t.trailer = nil
    }
    {
        let err = validate_headers(t.trailer)
        if err != "" {
            return (nil, fmt::errorf("net/http: invalid trailer %s", err))
        }
    }
    return (t, nil)
}

// TransferWriter.should_send_chunked_request_body reports whether we should try to send a
// chunked request body to the server. In particular, the case we really
// want to prevent is sending a GET or other typically-bodyless request to a
// server with a chunked body when the body has zero bytes, since GETs with
// bodies (while acceptable according to specs), even zero-byte chunked
// bodies, are approximately never seen in the wild and confuse most
// servers. See Issue 18257, as one example.
// The only reason we'd send such a request is if the user set the Body to a
// non-nil value (say, io.NopCloser(bytes.NewReader(nil))) and didn't
// set ContentLength, or NewRequest set it to -1 (unknown), so then we assume
// there's bytes to send.
// This code tries to read a byte from the Request.Body in such cases to see
// whether the body actually has content (super rare) or is actually just
// a non-nil content-less ReadCloser (the more common case). In that more
// common case, we act as if their Body were nil instead, and don't send
// a body.
function (mutable t: &TransferWriter).should_send_chunked_request_body() -> boolean {
    if t.content_length >= 0 or t.body == nil {
        return false
    }
    if t.method == "CONNECT" {
        return false
    }
    if request_method_usually_lacks_body(t.method) {
        t.probe_request_body()
        return t.body != nil
    }
    return true
}

// TransferWriter.probe_request_body reads a byte from t.Body to see whether it's empty
// (returns io.EOF right away).
// But because we've had problems with this blocking users in the past
// (issue 17480) when the body is a pipe (perhaps waiting on the response
// headers before the pipe is fed data), we need to be careful and bound how
// long we wait for it. This delay will only affect users if all the following
// are true:
// - the request body blocks
// - the content length is not set (or set to -1)
// - the method doesn't usually have a body (GET, HEAD, DELETE, ...)
// - there is no transfer-encoding=chunked already set.
// In other words, this delay will not normally affect anybody, and there
// are workarounds if it does.
function (mutable t: &TransferWriter).probe_request_body() {
    t.byte_read_ch = Channel<ReadResult>::new(1)
    concurrently { function(body: io::Reader) {
        let buf: [byte; 1] = ([byte; 1])::zero()
        let mutable rres = ReadResult {}
        (rres.n, rres.err) = body.read(buf[..])
        if rres.n == 1 {
            rres.b = buf[0]
        }
        t.byte_read_ch.send(rres)
        t.byte_read_ch.close()
    }(t.body) }
    let mutable timer = time::new_timer(200 * time::MILLISECOND)
    wait race {
        let rres = t.byte_read_ch.receive() => {
            timer.stop()
            if rres.n == 0 and rres.err == io::eof {
                t.body = nil
                t.content_length = 0
            } else if rres.n == 1 {
                if rres.err != nil {
                    t.body = io::multi_reader(&ByteReader { b: rres.b }, ErrorReader { err: rres.err })
                } else {
                    t.body = io::multi_reader(&ByteReader { b: rres.b }, t.body)
                }
            } else if rres.err != nil {
                t.body = ErrorReader { err: rres.err }
            }
        }
        timer.c.receive() => {
            t.body = io::multi_reader(FinishAsyncByteRead { tw: t }, t.body)
            t.flush_headers = true
        }
    }
}

function no_response_body_expected(request_method: string) -> boolean {
    return request_method == "HEAD"
}

function (t: &TransferWriter).should_send_content_length() -> boolean {
    if chunked(t.transfer_encoding) {
        return false
    }
    if t.content_length > 0 {
        return true
    }
    if t.content_length < 0 {
        return false
    }
    if t.method == "POST" or t.method == "PUT" or t.method == "PATCH" {
        return true
    }
    if t.content_length == 0 and is_identity(t.transfer_encoding) {
        if t.method == "GET" or t.method == "HEAD" {
            return false
        }
        return true
    }
    return false
}

function (mutable t: &TransferWriter).write_header(w: io::Writer, trace: &httptrace::ClientTrace) -> Error {
    if t.close and not has_token(t.header.get_inner("Connection"), "close") {
        {
            let (_, err) = io::write_string(w, "Connection: close\r\n")
            if err != nil {
                return err
            }
        }
        if trace != nil and trace.wrote_header_field != nil {
            trace.wrote_header_field("Connection", ["close"])
        }
    }
    if t.should_send_content_length() {
        {
            let (_, err) = io::write_string(w, "Content-Length: ")
            if err != nil {
                return err
            }
        }
        {
            let (_, err) = io::write_string(w, strconv::format_int(t.content_length, 10) + "\r\n")
            if err != nil {
                return err
            }
        }
        if trace != nil and trace.wrote_header_field != nil {
            trace.wrote_header_field("Content-Length", [strconv::format_int(t.content_length, 10)])
        }
    } else if chunked(t.transfer_encoding) {
        {
            let (_, err) = io::write_string(w, "Transfer-Encoding: chunked\r\n")
            if err != nil {
                return err
            }
        }
        if trace != nil and trace.wrote_header_field != nil {
            trace.wrote_header_field("Transfer-Encoding", ["chunked"])
        }
    }
    if t.trailer != nil {
        let mutable keys = ([string])::with_capacity(t.trailer.length())
        for k in t.trailer.keys() {
            k = canonical_header_key(k)
            when k is {
                "Transfer-Encoding" | "Trailer" | "Content-Length" => {
                    return bad_string_error("invalid Trailer key", k)
                }
            }
            keys = keys.appending(k)
        }
        if keys.length() > 0 {
            slices::sort(keys)
            {
                let (_, err) = io::write_string(w, "Trailer: " + strings::join(keys, ",") + "\r\n")
                if err != nil {
                    return err
                }
            }
            if trace != nil and trace.wrote_header_field != nil {
                trace.wrote_header_field("Trailer", keys)
            }
        }
    }
    return nil
}

// always closes t.BodyCloser
function (mutable t: &TransferWriter).write_body(mutable w: io::Writer) -> Error {
    let mutable err: Error = nil
    let mutable ncopy: int64 = 0
    let mutable closed = false
    defer function() {
        if closed or t.body_closer == nil {
            return
        }
        {
            let close_err = t.body_closer.close()
            if close_err != nil and err == nil {
                err = close_err
            }
        }
    }()
    if not t.response_to_head and t.body != nil {
        let body = t.unwrap_body()
        if chunked(t.transfer_encoding) {
            {
                let (bw, ok) = try_as<&bufio::Writer>(w)
                if ok and not t.is_response {
                    w = &internal::FlushAfterChunkWriter { writer: bw }
                }
            }
            let cw = internal::new_chunked_writer(w)
            (_, err) = t.do_body_copy(cw, body)
            if err == nil {
                err = cw.close()
            }
        } else if t.content_length == -1 {
            let mutable dst = w
            if t.method == "CONNECT" {
                dst = BufioFlushWriter { w: dst }
            }
            (ncopy, err) = t.do_body_copy(dst, body)
        } else {
            (ncopy, err) = t.do_body_copy(w, io::limit_reader(body, t.content_length))
            if err != nil {
                return err
            }
            let mutable nextra: int64 = 0
            (nextra, err) = t.do_body_copy(io::discard, body)
            ncopy += nextra
        }
        if err != nil {
            return err
        }
    }
    if t.body_closer != nil {
        closed = true
        {
            let err = t.body_closer.close()
            if err != nil {
                return err
            }
        }
    }
    if not t.response_to_head and t.content_length != -1 and t.content_length != ncopy {
        return fmt::errorf("http: ContentLength=%d with Body length %d", t.content_length, ncopy)
    }
    if not t.response_to_head and chunked(t.transfer_encoding) {
        if t.trailer != nil {
            {
                let err = t.trailer.write(w)
                if err != nil {
                    return err
                }
            }
        }
        (_, err) = io::write_string(w, "\r\n")
    }
    return err
}

// TransferWriter.do_body_copy wraps a copy operation, with any resulting error also
// being saved in bodyReadError.
// This function is only intended for use in writeBody.
function (mutable t: &TransferWriter).do_body_copy(dst: io::Writer, src: io::Reader) -> (int64, Error) {
    let mutable n: int64 = 0
    let mutable err: Error = nil
    let buf = get_copy_buf()
    defer put_copy_buf(buf)
    (n, err) = io::copy_buffer(dst, src, buf)
    if err != nil and err != io::eof {
        t.body_read_error = err
    }
    return (n, err)
}

// TransferWriter.unwrap_body unwraps the body's inner reader if it's a
// nopCloser. This is to ensure that body writes sourced from local
// files (*os.File types) are properly optimized.
// This function is only intended for use in writeBody.
function (t: &TransferWriter).unwrap_body() -> io::Reader {
    {
        let (r, ok) = unwrap_nop_closer(t.body)
        if ok {
            return r
        }
    }
    {
        let (mutable r, ok) = try_as<&ReadTrackingBody>(t.body)
        if ok {
            r.did_read = true
            return r.read_closer
        }
    }
    return t.body
}

struct TransferReader {
    export header: Header,
    export status_code: integer,
    export request_method: string,
    export proto_major: integer,
    export proto_minor: integer,
    export body: io::ReadCloser,
    export content_length: int64,
    export chunked: boolean,
    export close: boolean,
    export trailer: Header,
}

function (t: &TransferReader).proto_at_least(m: integer, n: integer) -> boolean {
    return t.proto_major > m or (t.proto_major == m and t.proto_minor >= n)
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

let suppressed_headers304 = ["Content-Type", "Content-Length", "Transfer-Encoding"]

let suppressed_headers_no_body = ["Content-Length", "Transfer-Encoding"]

let excluded_headers_no_body = { "Content-Length": true, "Transfer-Encoding": true }

function suppressed_headers(status: integer) -> [string] {
    when {
        status == 304 => {
            return suppressed_headers304
        }
        not body_allowed_for_status(status) => {
            return suppressed_headers_no_body
        }
    }
    return nil
}

// msg is *Request or *Response.
function read_transfer(msg: any, r: &bufio::Reader, max_trailer_headers: int64) -> Error {
    let mutable err: Error = nil
    let mutable t = &TransferReader { request_method: "GET" }
    let mutable is_response = false
    when msg is {
        &Response as rr => {
            t.header = rr.header
            t.status_code = rr.status_code
            t.proto_major = rr.proto_major
            t.proto_minor = rr.proto_minor
            t.close = should_close(t.proto_major, t.proto_minor, t.header, true)
            is_response = true
            if rr.request != nil {
                t.request_method = rr.request.method
            }
        }
        &Request as rr => {
            t.header = rr.header
            t.request_method = rr.method
            t.proto_major = rr.proto_major
            t.proto_minor = rr.proto_minor
            t.status_code = 200
            t.close = rr.close
        }
        _ => {
            panic("unexpected type")
        }
    }
    if t.proto_major == 0 and t.proto_minor == 0 {
        (t.proto_major, t.proto_minor) = (1, 1)
    }
    {
        let err = t.parse_transfer_encoding()
        if err != nil {
            return err
        }
    }
    let mutable real_length: int64 = 0
    (real_length, err) = fix_length(is_response, t.status_code, t.request_method, t.header, t.chunked)
    if err != nil {
        return err
    }
    if is_response and t.request_method == "HEAD" {
        {
            let (n, err) = parse_content_length(t.header["Content-Length"])
            if err != nil {
                return err
            } else {
                t.content_length = n
            }
        }
    } else {
        t.content_length = real_length
    }
    (t.trailer, err) = fix_trailer(t.header, t.chunked, max_trailer_headers)
    if err != nil {
        return err
    }
    when msg is {
        &Response => {
            if real_length == -1 and not t.chunked and body_allowed_for_status(t.status_code) {
                t.close = true
            }
        }
    }
    when {
        t.chunked => {
            if is_response and (no_response_body_expected(t.request_method) or not body_allowed_for_status(t.status_code)) {
                t.body = no_body
            } else {
                t.body = &Body {
                    src: internal::new_chunked_reader(r),
                    hdr: msg,
                    r: r,
                    closing: t.close,
                    max_trailer_headers: max_trailer_headers,
                }
            }
        }
        real_length == 0 => {
            t.body = no_body
        }
        real_length > 0 => {
            t.body = &Body { src: io::limit_reader(r, real_length), closing: t.close }
        }
        _ => {
            if t.close {
                t.body = &Body { src: r, closing: t.close }
            } else {
                t.body = no_body
            }
        }
    }
    when msg is {
        &Request as rr => {
            rr.body = t.body
            rr.content_length = t.content_length
            if t.chunked {
                rr.transfer_encoding = ["chunked"]
            }
            rr.close = t.close
            rr.trailer = t.trailer
        }
        &Response as rr => {
            rr.body = t.body
            rr.content_length = t.content_length
            if t.chunked {
                rr.transfer_encoding = ["chunked"]
            }
            rr.close = t.close
            rr.trailer = t.trailer
        }
    }
    return nil
}

// Checks whether chunked is part of the encodings stack.
function chunked(te: [string]) -> boolean {
    return te.length() > 0 and te[0] == "chunked"
}

// Checks whether the encoding is explicitly "identity".
function is_identity(te: [string]) -> boolean {
    return te.length() == 1 and te[0] == "identity"
}

// UnsupportedTEError reports unsupported transfer-encodings.
struct UnsupportedTEError {
    err: string,
}

export function (uste: &UnsupportedTEError).error() -> string {
    return uste.err
}

// is_unsupported_te_error checks if the error is of type
// unsupportedTEError. It is usually invoked with a non-nil err.
function is_unsupported_te_error(err: Error) -> boolean {
    let (_, ok) = try_as<&UnsupportedTEError>(err)
    return ok
}

// TransferReader.parse_transfer_encoding sets t.Chunked based on the Transfer-Encoding header.
function (mutable t: &TransferReader).parse_transfer_encoding() -> Error {
    let (raw, present) = t.header["Transfer-Encoding"]
    if not present {
        return nil
    }
    t.header.remove("Transfer-Encoding")
    if not t.proto_at_least(1, 1) {
        return nil
    }
    if raw.length() != 1 {
        return &UnsupportedTEError { err: fmt::sprintf("too many transfer encodings: %q", raw) }
    }
    if not ascii::equal_fold(raw[0], "chunked") {
        return &UnsupportedTEError { err: fmt::sprintf("unsupported transfer encoding: %q", raw[0]) }
    }
    t.chunked = true
    return nil
}

// Determine the expected body length, using RFC 7230 Section 3.3. This
// function is not a method, because ultimately it should be shared by
// ReadResponse and ReadRequest.
function fix_length(is_response: boolean, status: integer, request_method: string, header: Header, chunked: boolean) -> (int64, Error) {
    let mutable n: int64 = 0
    let mutable err: Error = nil
    let is_request = not is_response
    let mutable content_lens = header["Content-Length"]
    if content_lens.length() > 1 {
        let first = textproto::trim_string(content_lens[0])
        for ct in content_lens[1..] {
            if first != textproto::trim_string(ct) {
                return (0, fmt::errorf("http: message cannot contain multiple Content-Length headers; got %q", content_lens))
            }
        }
        header.del("Content-Length")
        header.add("Content-Length", first)
        content_lens = header["Content-Length"]
    }
    if content_lens.length() > 0 {
        (n, err) = parse_content_length(content_lens)
        if err != nil {
            return (-1, err)
        }
    }
    if is_response and no_response_body_expected(request_method) {
        return (0, nil)
    }
    if status / 100 == 1 {
        return (0, nil)
    }
    when status is {
        204 | 304 => {
            return (0, nil)
        }
    }
    if chunked {
        header.del("Content-Length")
        return (-1, nil)
    }
    if content_lens.length() > 0 {
        return (n, nil)
    }
    header.del("Content-Length")
    if is_request {
        return (0, nil)
    }
    return (-1, nil)
}

// Determine whether to hang up after sending a request and body, or
// receiving a response and body
// 'header' is the request headers.
function should_close(major: integer, minor: integer, header: Header, remove_close_header: boolean) -> boolean {
    if major < 1 {
        return true
    }
    let conv = header["Connection"]
    let has_close = httpguts::header_values_contains_token(conv, "close")
    if major == 1 and minor == 0 {
        return has_close or not httpguts::header_values_contains_token(conv, "keep-alive")
    }
    if has_close and remove_close_header {
        header.del("Connection")
    }
    return has_close
}

// Parse the trailer header.
function fix_trailer(header: Header, chunked: boolean, mutable max_headers: int64) -> (Header, Error) {
    let (vv, ok) = header["Trailer"]
    if not ok {
        return (nil, nil)
    }
    if not chunked {
        return (nil, nil)
    }
    header.del("Trailer")
    for v in vv {
        max_headers -= (strings::count(v, ",") + 1) as int64
        if max_headers < 0 {
            return (nil, err_too_large)
        }
    }
    let mutable trailer = Header::new()
    let mutable err: Error = nil
    for v in vv {
        foreach_header_element(v, function(mutable key: string) {
            key = canonical_header_key(key)
            when key is {
                "Transfer-Encoding" | "Trailer" | "Content-Length" => {
                    if err == nil {
                        err = bad_string_error("bad trailer key", key)
                        return
                    }
                }
            }
            trailer[key] = nil
        })
    }
    if err != nil {
        return (nil, err)
    }
    if trailer.length() == 0 {
        return (nil, nil)
    }
    return (trailer, nil)
}

// Body turns a Reader into a ReadCloser.
// Close ensures that the body has been fully read
// and then reads the trailer if necessary.
struct Body {
    src: io::Reader,
    hdr: any,
    r: &bufio::Reader,
    closing: boolean,
    do_early_close: boolean,
    max_trailer_headers: int64,
    mu: sync::Mutex,
    saw_eof: boolean,
    closed: boolean,
    early_close: boolean,
    drop_trailer: boolean,
    on_hit_eof: () -> unit,
}

// err_body_read_after_close is returned when reading a `Request` or `Response`
// Body after the body has been closed. This typically happens when the body is
// read after an HTTP `Handler` calls WriteHeader or Write on its
// `ResponseWriter`.
export let err_body_read_after_close = errors::new("http: invalid Read on closed Body")

export function (mutable b: &Body).read(p: [byte]) -> (integer, Error) {
    if b == nil {
        return (0, io::eof)
    }
    b.mu.lock()
    defer b.mu.unlock()
    if b.closed {
        return (0, err_body_read_after_close)
    }
    return b.read_locked(p)
}

// Must hold b.mu.
function (mutable b: &Body).read_locked(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if b.saw_eof {
        return (0, io::eof)
    }
    (n, err) = b.src.read(p)
    if err == io::eof {
        b.saw_eof = true
        if b.hdr != nil {
            {
                let e = b.read_trailer()
                if e != nil {
                    err = e
                    b.saw_eof = false
                    b.closed = true
                }
            }
            b.hdr = nil
        } else {
            {
                let (lr, ok) = try_as<&io::LimitedReader>(b.src)
                if ok and lr.n > 0 {
                    err = io::err_unexpected_eof
                }
            }
        }
    }
    if err == nil and n > 0 {
        {
            let (lr, ok) = try_as<&io::LimitedReader>(b.src)
            if ok and lr.n == 0 {
                err = io::eof
                b.saw_eof = true
            }
        }
    }
    if b.saw_eof and b.on_hit_eof != nil {
        b.on_hit_eof()
    }
    return (n, err)
}

let single_crlf = "\r\n" as [byte]

let double_crlf = "\r\n\r\n" as [byte]

function see_upcoming_double_crlf(mutable r: &bufio::Reader) -> boolean {
    {
        let mutable peek_size = 4
        loop {
            let (buf, err) = r.peek(peek_size)
            if bytes::has_suffix(buf, double_crlf) {
                return true
            }
            if err != nil {
                break
            }
            peek_size += 1
        }
    }
    return false
}

let err_trailer_eof = errors::new("http: unexpected EOF reading trailer")

function (mutable b: &Body).read_trailer() -> Error {
    let (buf, mutable err) = b.r.peek(2)
    if bytes::equal(buf, single_crlf) {
        b.r.discard(2)
        return nil
    }
    if buf.length() < 2 {
        return err_trailer_eof
    }
    if err != nil {
        return err
    }
    if not see_upcoming_double_crlf(b.r) {
        return errors::new("http: suspiciously long trailer after chunked body")
    }
    let mutable hdr: textproto::MIMEHeader = nil
    (hdr, err) = read_mime_header(textproto::new_reader(b.r), math::MAX_INT64, b.max_trailer_headers)
    if err != nil {
        if err == io::eof {
            return err_trailer_eof
        }
        return err
    }
    if b.drop_trailer {
        return nil
    }
    when b.hdr is {
        &Request as rr => {
            merge_set_header(&rr.trailer, hdr as Header)
        }
        &Response as rr => {
            merge_set_header(&rr.trailer, hdr as Header)
        }
    }
    return nil
}

function merge_set_header(mutable dst: &Header, src: Header) {
    if *dst == nil {
        *dst = src
        return
    }
    maps::copy(*dst, src)
}

function (mutable b: &Body).discard_trailer() {
    b.mu.lock()
    defer b.mu.unlock()
    b.drop_trailer = true
}

// Body.unread_data_size_locked returns the number of bytes of unread input.
// It returns -1 if unknown.
// b.mu must be held.
function (b: &Body).unread_data_size_locked() -> int64 {
    {
        let (lr, ok) = try_as<&io::LimitedReader>(b.src)
        if ok {
            return lr.n
        }
    }
    return -1
}

export function (mutable b: &Body).close() -> Error {
    if b == nil {
        return nil
    }
    b.mu.lock()
    defer b.mu.unlock()
    if b.closed {
        return nil
    }
    let mutable err: Error = nil
    when {
        b.saw_eof => {
        }
        b.hdr == nil and b.closing => {
        }
        b.do_early_close => {
            {
                let (lr, ok) = try_as<&io::LimitedReader>(b.src)
                if ok and lr.n > MAX_POST_HANDLER_READ_BYTES {
                    b.early_close = true
                } else {
                    let mutable n: int64 = 0
                    (n, err) = io::copy_n(io::discard, BodyLocked { b: b }, MAX_POST_HANDLER_READ_BYTES + 1)
                    b.early_close = true
                    if err == io::eof and n <= MAX_POST_HANDLER_READ_BYTES {
                        b.early_close = false
                        b.saw_eof = true
                        err = nil
                    }
                }
            }
        }
        _ => {
            (_, err) = io::copy(io::discard, BodyLocked { b: b })
        }
    }
    b.closed = true
    return err
}

function (mutable b: &Body).did_early_close() -> boolean {
    b.mu.lock()
    defer b.mu.unlock()
    return b.early_close
}

// Body.body_remains reports whether future Read calls might
// yield data.
function (mutable b: &Body).body_remains() -> boolean {
    if b == nil {
        return false
    }
    b.mu.lock()
    defer b.mu.unlock()
    return not b.saw_eof
}

function (mutable b: &Body).register_on_hit_eof(fn: () -> unit) {
    if b == nil {
        return
    }
    b.mu.lock()
    defer b.mu.unlock()
    b.on_hit_eof = fn
}

// BodyLocked is an io.Reader reading from a *body when its mutex is
// already held.
struct BodyLocked {
    b: &Body,
}

export function (mutable bl: BodyLocked).read(p: [byte]) -> (integer, Error) {
    if bl.b.closed {
        return (0, err_body_read_after_close)
    }
    return bl.b.read_locked(p)
}

let mutable httplaxcontentlength = godebug::new("httplaxcontentlength")

// parse_content_length checks that the header is valid and then trims
// whitespace. It returns -1 if no value is set otherwise the value
// if it's >= 0.
function parse_content_length(cl_headers: [string]) -> (int64, Error) {
    if cl_headers.length() == 0 {
        return (-1, nil)
    }
    let cl = textproto::trim_string(cl_headers[0])
    if cl == "" {
        if httplaxcontentlength.value() == "1" {
            httplaxcontentlength.inc_non_default()
            return (-1, nil)
        }
        return (0, bad_string_error("invalid empty Content-Length", cl))
    }
    let (n, err) = strconv::parse_uint(cl, 10, 63)
    if err != nil {
        return (0, bad_string_error("bad Content-Length", cl))
    }
    return (n as int64, nil)
}

// FinishAsyncByteRead finishes reading the 1-byte sniff
// from the ContentLength==0, Body!=nil case.
struct FinishAsyncByteRead {
    tw: &TransferWriter,
}

export function (fr: FinishAsyncByteRead).read(mutable p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    if p.length() == 0 {
        return (n, err)
    }
    let rres = fr.tw.byte_read_ch.receive()
    (n, err) = (rres.n, rres.err)
    if n == 1 {
        p[0] = rres.b
    }
    if err == nil {
        err = io::eof
    }
    return (n, err)
}

let nop_closer_type = reflect::type_of(io::nop_closer(nil))

let nop_closer_writer_to_type = reflect::type_of(io::nop_closer(Anon_transfer_0 {}))

// unwrap_nop_closer return the underlying reader and true if r is a NopCloser
// else it return false.
function unwrap_nop_closer(r: io::Reader) -> (io::Reader, boolean) {
    when reflect::type_of(r) is {
        nop_closer_type | nop_closer_writer_to_type => {
            return (assert_as<io::Reader>(reflect::value_of(r).field(0).interface()), true)
        }
        _ => {
            return (nil, false)
        }
    }
}

// is_known_in_memory_reader reports whether r is a type known to not
// block on Read. Its caller uses this as an optional optimization to
// send fewer TCP packets.
function is_known_in_memory_reader(r: io::Reader) -> boolean {
    when r is {
        &bytes::Reader | &bytes::Buffer | &strings::Reader => {
            return true
        }
    }
    {
        let (r, ok) = unwrap_nop_closer(r)
        if ok {
            return is_known_in_memory_reader(r)
        }
    }
    {
        let (r, ok) = try_as<&ReadTrackingBody>(r)
        if ok {
            return is_known_in_memory_reader(r.read_closer)
        }
    }
    return false
}

// BufioFlushWriter is an io.Writer wrapper that flushes all writes
// on its wrapped writer if it's a *bufio.Writer.
struct BufioFlushWriter {
    w: io::Writer,
}

export function (fw: BufioFlushWriter).write(p: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    (n, err) = fw.w.write(p)
    {
        let (mutable bw, ok) = try_as<&bufio::Writer>(fw.w)
        if n > 0 and ok {
            let ferr = bw.flush()
            if ferr != nil and err == nil {
                err = ferr
            }
        }
    }
    return (n, err)
}

struct Anon_transfer_0 {
    export reader: io::Reader,
    export writer_to: io::WriterTo,
}

export function (self_recv: Anon_transfer_0).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

export function (self_recv: Anon_transfer_0).write_to(w: io::Writer) -> (int64, Error) {
    return self_recv.writer_to.write_to(w)
}
