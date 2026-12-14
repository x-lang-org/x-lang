// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/fcgi/fcgi_test.go
module fcgi

import bytes
import errors
import io
import net.http
import strings
import testing
import time

let size_tests: [struct { size: uint32, bytes: [byte] }] = [
    struct { size: uint32, bytes: [byte] } { size: 0, bytes: [0x00] },
    struct { size: uint32, bytes: [byte] } { size: 127, bytes: [0x7F] },
    struct { size: uint32, bytes: [byte] } { size: 128, bytes: [0x80, 0x00, 0x00, 0x80] },
    struct { size: uint32, bytes: [byte] } { size: 1000, bytes: [0x80, 0x00, 0x03, 0xE8] },
    struct { size: uint32, bytes: [byte] } { size: 33554431, bytes: [0x81, 0xFF, 0xFF, 0xFF] }
]

export function test_size(mutable t: &testing::T) {
    let b = ([byte])::with_length(4)
    for (i, test) in size_tests {
        let mutable n = encode_size(b, test.size)
        if not bytes::equal(b[..<n], test.bytes) {
            t.common.errorf("%d expected %x, encoded %x", i, test.bytes, b)
        }
        let mutable size: uint32 = 0
        (size, n) = read_size(test.bytes)
        if size != test.size {
            t.common.errorf("%d expected %d, read %d", i, test.size, size)
        }
        if test.bytes.length() != n {
            t.common.errorf("%d did not consume all the bytes", i)
        }
    }
}

let stream_tests: [struct { desc: string, rec_type: RecType, req_id: uint16, content: [byte], raw: [byte] }] = [struct { desc: string, rec_type: RecType, req_id: uint16, content: [byte], raw: [byte] } {
    desc: "single record",
    rec_type: TYPE_STDOUT,
    req_id: 1,
    content: nil,
    raw: [1, TYPE_STDOUT as byte, 0, 1, 0, 0, 0, 0],
}, struct { desc: string, rec_type: RecType, req_id: uint16, content: [byte], raw: [byte] } {
    desc: "two records",
    rec_type: TYPE_STDIN,
    req_id: 300,
    content: ([byte])::with_length(66000),
    raw: bytes::join([
        [1, TYPE_STDIN as byte, 0x01, 0x2C, 0xFF, 0xFF, 1, 0], ([byte])::with_length(65536),
        [1, TYPE_STDIN as byte, 0x01, 0x2C, 0x01, 0xD1, 7, 0], ([byte])::with_length(472),
        [1, TYPE_STDIN as byte, 0x01, 0x2C, 0, 0, 0, 0]
    ], nil),
}]

struct NilCloser {
    export read_writer: io::ReadWriter,
}

export function (self_recv: NilCloser).read(p: [byte]) -> (integer, Error) {
    return self_recv.read_writer.read(p)
}

export function (self_recv: NilCloser).write(p: [byte]) -> (integer, Error) {
    return self_recv.read_writer.write(p)
}

export function (c: &NilCloser).close() -> Error {
    return nil
}

export function test_streams(mutable t: &testing::T) {
    let mutable rec = Record {}
    label 'outer:
    for test in stream_tests {
        let mutable buf = bytes::new_buffer(test.raw)
        let mutable content: [byte] = nil
        while buf.len() > 0 {
            {
                let err = rec.read(buf)
                if err != nil {
                    t.common.errorf("%s: error reading record: %v", test.desc, err)
                    continue 'outer
                }
            }
            content = content.extend(rec.content())
        }
        if rec.h.type != test.rec_type {
            t.common.errorf("%s: got type %d expected %d", test.desc, rec.h.type, test.rec_type)
            continue
        }
        if rec.h.id != test.req_id {
            t.common.errorf("%s: got request ID %d expected %d", test.desc, rec.h.id, test.req_id)
            continue
        }
        if not bytes::equal(content, test.content) {
            t.common.errorf("%s: read wrong content", test.desc)
            continue
        }
        buf.reset()
        let c = new_conn(&NilCloser { read_writer: buf })
        let mutable w = new_writer(c, test.rec_type, test.req_id)
        {
            let (_, err) = w.writer.write(test.content)
            if err != nil {
                t.common.errorf("%s: error writing record: %v", test.desc, err)
                continue
            }
        }
        {
            let err = w.close()
            if err != nil {
                t.common.errorf("%s: error closing stream: %v", test.desc, err)
                continue
            }
        }
        if not bytes::equal(buf.bytes(), test.raw) {
            t.common.errorf("%s: wrote wrong content", test.desc)
        }
    }
}

struct WriteOnlyConn {
    buf: [byte],
}

export function (mutable c: &WriteOnlyConn).write(p: [byte]) -> (integer, Error) {
    c.buf = c.buf.extend(p)
    return (p.length(), nil)
}

export function (c: &WriteOnlyConn).read(p: [byte]) -> (integer, Error) {
    return (0, errors::new("conn is write-only"))
}

export function (c: &WriteOnlyConn).close() -> Error {
    return nil
}

export function test_get_values(mutable t: &testing::T) {
    let mutable rec = Record {}
    rec.h.type = TYPE_GET_VALUES
    let wc = &WriteOnlyConn {}
    let mutable c = new_child(wc, nil)
    let err = c.handle_record(&rec)
    if err != nil {
        t.common.fatalf("handleRecord: %v", err)
    }
    const WANT = "\x01\n\x00\x00\x00\x12\x06\x00" + "\x0f\x01FCGI_MPXS_CONNS1" + "\x00\x00\x00\x00\x00\x00\x01\n\x00\x00\x00\x00\x00\x00"
    {
        let got = wc.buf as string
        if got != WANT {
            t.common.errorf(" got: %q\nwant: %q\n", got, WANT)
        }
    }
}

function name_value_pair11(name_data: string, value_data: string) -> [byte] {
    return bytes::join([[name_data.length() as byte, value_data.length() as byte], name_data as [byte], value_data as [byte]], nil)
}

function make_record(record_type: RecType, request_id: uint16, content_data: [byte]) -> [byte] {
    let request_id_b1 = (request_id >> 8) as byte
    let request_id_b0 = request_id as byte
    let content_length = content_data.length()
    let content_length_b1 = (content_length >> 8) as byte
    let content_length_b0 = content_length as byte
    return bytes::join([[1, record_type as byte, request_id_b1, request_id_b0, content_length_b1, content_length_b0, 0, 0], content_data], nil)
}

// a series of FastCGI records that start a request and begin sending the
// request body
let stream_begin_type_stdin = bytes::join([
    make_record(TYPE_BEGIN_REQUEST, 1, [0, ROLE_RESPONDER as byte, 0, 0, 0, 0, 0, 0]),
    make_record(TYPE_PARAMS, 1, name_value_pair11("REQUEST_METHOD", "GET")),
    make_record(TYPE_PARAMS, 1, name_value_pair11("SERVER_PROTOCOL", "HTTP/1.1")),
    make_record(TYPE_PARAMS, 1, nil), make_record(TYPE_STDIN, 1, "0123456789abcdef" as [byte])
], nil)

let clean_up_tests: [struct { input: [byte], err: Error }] = [struct { input: [byte], err: Error } { input: bytes::join([stream_begin_type_stdin, make_record(TYPE_ABORT_REQUEST, 1, nil)], nil), err: err_request_aborted }, struct { input: [byte], err: Error } { input: bytes::join([stream_begin_type_stdin, nil], nil), err: err_conn_closed }]

struct NopWriteCloser {
    export reader: io::Reader,
}

export function (self_recv: NopWriteCloser).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

export function (NopWriteCloser).write(buf: [byte]) -> (integer, Error) {
    return (buf.length(), nil)
}

export function (NopWriteCloser).close() -> Error {
    return nil
}

// Test that child.serve closes the bodies of aborted requests and closes the
// bodies of all requests before returning. Causes deadlock if either condition
// isn't met. See issue 6934.
export function test_child_serve_cleans_up(mutable t: &testing::T) {
    for tt in clean_up_tests {
        let input = ([byte])::with_length(tt.input.length())
        input.copy_from(tt.input)
        let rc = NopWriteCloser { reader: bytes::new_reader(input) }
        let done = Channel<struct {}>::new()
        let mutable c = new_child(rc, function(w: http::ResponseWriter, r: &http::Request) {
            let (_, err) = io::copy(io::discard, r.body)
            if err != tt.err {
                t.common.errorf("Expected %#v, got %#v", tt.err, err)
            }
            done.close()
        } as http::HandlerFunc)
        c.serve()
        done.receive()
    }
}

struct RwNopCloser {
    export reader: io::Reader,
    export writer: io::Writer,
}

export function (self_recv: RwNopCloser).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}

export function (self_recv: RwNopCloser).write(p: [byte]) -> (integer, Error) {
    return self_recv.writer.write(p)
}

export function (RwNopCloser).close() -> Error {
    return nil
}

// Verifies it doesn't crash. 	Issue 11824.
export function test_malformed_params(t: &testing::T) {
    let input: [byte] = [
        1, 1, 0, 1, 0, 8, 0, 0, 0, 1, 1, 0, 0, 0, 0, 0, 1, 4, 0, 1, 0, 10, 0, 0, 50, 50, 3, 4, 5,
        6, 7, 8, 9, 10, 1, 4, 0, 1, 0, 0, 0, 0
    ]
    let rw = RwNopCloser { reader: bytes::new_reader(input), writer: io::discard }
    let mutable c = new_child(rw, http::default_serve_mux)
    c.serve()
}

// a series of FastCGI records that start and end a request
let stream_full_request_stdin = bytes::join([
    make_record(TYPE_BEGIN_REQUEST, 1, [0, ROLE_RESPONDER as byte, 0, 0, 0, 0, 0, 0]),
    make_record(TYPE_PARAMS, 1, name_value_pair11("REQUEST_METHOD", "GET")),
    make_record(TYPE_PARAMS, 1, name_value_pair11("SERVER_PROTOCOL", "HTTP/1.1")),
    make_record(TYPE_PARAMS, 1, name_value_pair11("REMOTE_USER", "jane.doe")),
    make_record(TYPE_PARAMS, 1, name_value_pair11("QUERY_STRING", "/foo/bar")),
    make_record(TYPE_PARAMS, 1, nil), make_record(TYPE_STDIN, 1, "0123456789abcdef" as [byte]),
    make_record(TYPE_END_REQUEST, 1, nil)
], nil)

let env_var_tests: [struct { input: [byte], env_var: string, expected_val: string, expected_filtered_out: boolean }] = [struct { input: [byte], env_var: string, expected_val: string, expected_filtered_out: boolean } {
    input: stream_full_request_stdin,
    env_var: "REMOTE_USER",
    expected_val: "jane.doe",
    expected_filtered_out: false,
}, struct { input: [byte], env_var: string, expected_val: string, expected_filtered_out: boolean } {
    input: stream_full_request_stdin,
    env_var: "QUERY_STRING",
    expected_val: "",
    expected_filtered_out: true,
}]

// Test that environment variables set for a request can be
// read by a handler. Ensures that variables not set will not
// be exposed to a handler.
export function test_child_serve_reads_env_vars(mutable t: &testing::T) {
    for tt in env_var_tests {
        let input = ([byte])::with_length(tt.input.length())
        input.copy_from(tt.input)
        let rc = NopWriteCloser { reader: bytes::new_reader(input) }
        let done = Channel<struct {}>::new()
        let mutable c = new_child(rc, function(w: http::ResponseWriter, r: &http::Request) {
            let env = process_env(r)
            {
                let (_, ok) = env[tt.env_var]
                if ok and tt.expected_filtered_out {
                    t.common.errorf("Expected environment variable %s to not be set, but set to %s", tt.env_var, env[tt.env_var])
                } else if env[tt.env_var] != tt.expected_val {
                    t.common.errorf("Expected %s, got %s", tt.expected_val, env[tt.env_var])
                }
            }
            done.close()
        } as http::HandlerFunc)
        c.serve()
        done.receive()
    }
}

export function test_response_writer_sniffs_content_type(mutable t: &testing::T) {
    let tests: [struct { name: string, body: string, want_ct: string }] = [struct { name: string, body: string, want_ct: string } { name: "no body", want_ct: "text/plain; charset=utf-8" }, struct { name: string, body: string, want_ct: string } { name: "html", body: "<html><head><title>test page</title></head><body>This is a body</body></html>", want_ct: "text/html; charset=utf-8" }, struct { name: string, body: string, want_ct: string } { name: "text", body: strings::repeat("gopher", 86), want_ct: "text/plain; charset=utf-8" }, struct { name: string, body: string, want_ct: string } { name: "jpg", body: "\xFF\xD8\xFF" + strings::repeat("B", 1024), want_ct: "image/jpeg" }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let input = ([byte])::with_length(stream_full_request_stdin.length())
            input.copy_from(stream_full_request_stdin)
            let rc = NopWriteCloser { reader: bytes::new_reader(input) }
            let done = Channel<struct {}>::new()
            let mutable resp: &Response = nil
            let mutable c = new_child(rc, function(w: http::ResponseWriter, r: &http::Request) {
                io::write_string(w, tt.body)
                resp = assert_as<&Response>(w)
                done.close()
            } as http::HandlerFunc)
            c.serve()
            done.receive()
            {
                let got = resp.header().get("Content-Type")
                if got != tt.want_ct {
                    t.common.errorf("got a Content-Type of %q; expected it to start with %q", got, tt.want_ct)
                }
            }
        })
    }
}

struct SignalingNopWriteCloser {
    export read_closer: io::ReadCloser,
    closed: Channel<boolean>,
}

export function (self_recv: SignalingNopWriteCloser).read(p: [byte]) -> (integer, Error) {
    return self_recv.read_closer.read(p)
}

export function (&SignalingNopWriteCloser).write(buf: [byte]) -> (integer, Error) {
    return (buf.length(), nil)
}

export function (rc: &SignalingNopWriteCloser).close() -> Error {
    rc.closed.close()
    return rc.read_closer.close()
}

// Test whether server properly closes connection when processing slow
// requests
export function test_slow_request(mutable t: &testing::T) {
    let (pr, mutable pw) = io::pipe()
    let writer_done = Channel<struct {}>::new()
    concurrently { function() {
        for buf in [stream_begin_type_stdin, make_record(TYPE_STDIN, 1, nil)] {
            pw.write(buf)
            time::sleep(100 * time::MILLISECOND)
        }
        writer_done.close()
    }() }
    defer function() {
        writer_done.receive()
        pw.close()
    }()
    let rc = &SignalingNopWriteCloser { read_closer: pr, closed: Channel<boolean>::new() }
    let handler_done = Channel<boolean>::new()
    let mutable c = new_child(rc, function(w: http::ResponseWriter, r: &http::Request) {
        w.write_header(200)
        handler_done.close()
    } as http::HandlerFunc)
    c.serve()
    handler_done.receive()
    rc.closed.receive()
    t.common.log("FastCGI child closed connection")
}
