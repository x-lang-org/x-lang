// Copyright 2012 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/transfer_test.go
module http

import bufio
import bytes
import crypto.rand
import fmt
import io
import os
import reflect
import strings
import testing

export function test_body_read_bad_trailer(mutable t: &testing::T) {
    let mutable b = &Body { src: strings::new_reader("foobar"), hdr: true, r: bufio::new_reader(strings::new_reader("")) }
    let buf = ([byte])::with_length(7)
    let (mutable n, mutable err) = b.read(buf[..<3])
    let mutable got = buf[..<n] as string
    if got != "foo" or err != nil {
        t.common.fatalf("first Read = %d (%q), %v; want 3 (\"foo\")", n, got, err)
    }
    (n, err) = b.read(buf[..])
    got = buf[..<n] as string
    if got != "bar" or err != nil {
        t.common.fatalf("second Read = %d (%q), %v; want 3 (\"bar\")", n, got, err)
    }
    (n, err) = b.read(buf[..])
    got = buf[..<n] as string
    if err == nil {
        t.common.errorf("final Read was successful (%q), expected error from trailer read", got)
    }
}

export function test_final_chunked_body_read_eof(mutable t: &testing::T) {
    let (res, mutable err) = read_response(bufio::new_reader(strings::new_reader("HTTP/1.1 200 OK\r\n" + "Transfer-Encoding: chunked\r\n" + "\r\n" + "0a\r\n" + "Body here\n\r\n" + "09\r\n" + "continued\r\n" + "0\r\n" + "\r\n")), nil)
    if err != nil {
        t.common.fatal(err)
    }
    let want = "Body here\ncontinued"
    let buf = ([byte])::with_length(want.length())
    let mutable n: integer = 0
    (n, err) = res.body.read(buf)
    if n != want.length() or err != io::eof {
        t.common.logf("body = %#v", res.body)
        t.common.errorf("Read = %v, %v; want %d, EOF", n, err, want.length())
    }
    if buf as string != want {
        t.common.errorf("buf = %q; want %q", buf, want)
    }
}

export function test_detect_in_memory_readers(mutable t: &testing::T) {
    let (pr, _) = io::pipe()
    let tests: [struct { r: io::Reader, want: boolean }] = [
        struct { r: io::Reader, want: boolean } { r: pr, want: false },
        struct { r: io::Reader, want: boolean } { r: bytes::new_reader(nil), want: true },
        struct { r: io::Reader, want: boolean } { r: bytes::new_buffer(nil), want: true },
        struct { r: io::Reader, want: boolean } { r: strings::new_reader(""), want: true },
        struct { r: io::Reader, want: boolean } { r: io::nop_closer(pr), want: false },
        struct { r: io::Reader, want: boolean } { r: io::nop_closer(bytes::new_reader(nil)), want: true },
        struct { r: io::Reader, want: boolean } { r: io::nop_closer(bytes::new_buffer(nil)), want: true },
        struct { r: io::Reader, want: boolean } { r: io::nop_closer(strings::new_reader("")), want: true }
    ]
    for (i, tt) in tests {
        let got = is_known_in_memory_reader(tt.r)
        if got != tt.want {
            t.common.errorf("%d: got = %v; want %v", i, got, tt.want)
        }
    }
}

struct MockTransferWriter {
    export called_reader: io::Reader,
    export write_called: boolean,
}

export function (mutable w: &MockTransferWriter).read_from(r: io::Reader) -> (int64, Error) {
    w.called_reader = r
    return io::copy(io::discard, r)
}

export function (mutable w: &MockTransferWriter).write(p: [byte]) -> (integer, Error) {
    w.write_called = true
    return io::discard.write(p)
}

export function test_transfer_writer_write_body_reader_types(mutable t: &testing::T) {
    let file_type = reflect::type_for<&os::File>()
    let buffer_type = reflect::type_for<&bytes::Buffer>()
    let n_bytes = (1 << 10) as int64
    let new_file_func = function() -> (io::Reader, () -> unit, Error) {
        let mutable done: () -> unit = nil
        let mutable err: Error = nil
        let mutable f: &os::File = nil
        (f, err) = os::create_temp("", "net-http-newfilefunc")
        if err != nil {
            return (nil, nil, err)
        }
        {
            let (_, err) = io::copy_n(f, rand::reader, n_bytes)
            if err != nil {
                return (nil, nil, fmt::errorf("failed to write data to file: %v", err))
            }
        }
        {
            let (_, err) = f.seek(0, 0)
            if err != nil {
                return (nil, nil, fmt::errorf("failed to seek to front: %v", err))
            }
        }
        done = function() {
            f.close()
            os::remove(f.name())
        }
        return (f, done, nil)
    }
    let new_buffer_func = function() -> (io::Reader, () -> unit, Error) {
        return (bytes::new_buffer(([byte])::with_length(n_bytes)), function() {
        }, nil)
    }
    let cases: [struct { name: string, body_func: () -> (io::Reader, () -> unit, Error), method: string, content_length: int64, transfer_encoding: [string], limited_reader: boolean, expected_reader: reflect::Type, expected_write: boolean }] = [struct { name: string, body_func: () -> (io::Reader, () -> unit, Error), method: string, content_length: int64, transfer_encoding: [string], limited_reader: boolean, expected_reader: reflect::Type, expected_write: boolean } {
        name: "file, non-chunked, size set",
        body_func: new_file_func,
        method: "PUT",
        content_length: n_bytes,
        limited_reader: true,
        expected_reader: file_type,
    }, struct { name: string, body_func: () -> (io::Reader, () -> unit, Error), method: string, content_length: int64, transfer_encoding: [string], limited_reader: boolean, expected_reader: reflect::Type, expected_write: boolean } {
        name: "file, non-chunked, size set, nopCloser wrapped",
        method: "PUT",
        body_func: function() -> (io::Reader, () -> unit, Error) {
            let (r, cleanup, err) = new_file_func()
            return (io::nop_closer(r), cleanup, err)
        },
        content_length: n_bytes,
        limited_reader: true,
        expected_reader: file_type,
    }, struct { name: string, body_func: () -> (io::Reader, () -> unit, Error), method: string, content_length: int64, transfer_encoding: [string], limited_reader: boolean, expected_reader: reflect::Type, expected_write: boolean } {
        name: "file, non-chunked, negative size",
        method: "PUT",
        body_func: new_file_func,
        content_length: -1,
        expected_reader: file_type,
    }, struct { name: string, body_func: () -> (io::Reader, () -> unit, Error), method: string, content_length: int64, transfer_encoding: [string], limited_reader: boolean, expected_reader: reflect::Type, expected_write: boolean } {
        name: "file, non-chunked, CONNECT, negative size",
        method: "CONNECT",
        body_func: new_file_func,
        content_length: -1,
        expected_reader: file_type,
    }, struct { name: string, body_func: () -> (io::Reader, () -> unit, Error), method: string, content_length: int64, transfer_encoding: [string], limited_reader: boolean, expected_reader: reflect::Type, expected_write: boolean } {
        name: "file, chunked",
        method: "PUT",
        body_func: new_file_func,
        transfer_encoding: ["chunked"],
        expected_write: true,
    }, struct { name: string, body_func: () -> (io::Reader, () -> unit, Error), method: string, content_length: int64, transfer_encoding: [string], limited_reader: boolean, expected_reader: reflect::Type, expected_write: boolean } {
        name: "buffer, non-chunked, size set",
        body_func: new_buffer_func,
        method: "PUT",
        content_length: n_bytes,
        limited_reader: true,
        expected_reader: buffer_type,
    }, struct { name: string, body_func: () -> (io::Reader, () -> unit, Error), method: string, content_length: int64, transfer_encoding: [string], limited_reader: boolean, expected_reader: reflect::Type, expected_write: boolean } {
        name: "buffer, non-chunked, size set, nopCloser wrapped",
        method: "PUT",
        body_func: function() -> (io::Reader, () -> unit, Error) {
            let (r, cleanup, err) = new_buffer_func()
            return (io::nop_closer(r), cleanup, err)
        },
        content_length: n_bytes,
        limited_reader: true,
        expected_reader: buffer_type,
    }, struct { name: string, body_func: () -> (io::Reader, () -> unit, Error), method: string, content_length: int64, transfer_encoding: [string], limited_reader: boolean, expected_reader: reflect::Type, expected_write: boolean } {
        name: "buffer, non-chunked, negative size",
        method: "PUT",
        body_func: new_buffer_func,
        content_length: -1,
        expected_write: true,
    }, struct { name: string, body_func: () -> (io::Reader, () -> unit, Error), method: string, content_length: int64, transfer_encoding: [string], limited_reader: boolean, expected_reader: reflect::Type, expected_write: boolean } {
        name: "buffer, non-chunked, CONNECT, negative size",
        method: "CONNECT",
        body_func: new_buffer_func,
        content_length: -1,
        expected_write: true,
    }, struct { name: string, body_func: () -> (io::Reader, () -> unit, Error), method: string, content_length: int64, transfer_encoding: [string], limited_reader: boolean, expected_reader: reflect::Type, expected_write: boolean } {
        name: "buffer, chunked",
        method: "PUT",
        body_func: new_buffer_func,
        transfer_encoding: ["chunked"],
        expected_write: true,
    }]
    for tc in cases {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (body, cleanup, err) = tc.body_func()
            if err != nil {
                t.common.fatal(err)
            }
            defer cleanup()
            let mw = &MockTransferWriter {}
            let mutable tw = &TransferWriter { body: body, content_length: tc.content_length, transfer_encoding: tc.transfer_encoding }
            {
                let err = tw.write_body(mw)
                if err != nil {
                    t.common.fatal(err)
                }
            }
            if tc.expected_reader != nil {
                if mw.called_reader == nil {
                    t.common.fatal("did not call ReadFrom")
                }
                let mutable actual_reader: reflect::Type = nil
                let (lr, ok) = try_as<&io::LimitedReader>(mw.called_reader)
                if ok and tc.limited_reader {
                    actual_reader = reflect::type_of(lr.r)
                } else {
                    actual_reader = reflect::type_of(mw.called_reader)
                    if actual_reader.kind() == reflect::STRUCT and actual_reader.pkg_path() == "os" and actual_reader.name() == "fileWithoutWriteTo" {
                        actual_reader = actual_reader.field(1).type
                    }
                }
                if tc.expected_reader != actual_reader {
                    t.common.fatalf("got reader %s want %s", actual_reader, tc.expected_reader)
                }
            }
            if tc.expected_write and not mw.write_called {
                t.common.fatal("did not invoke Write")
            }
        })
    }
}

export function test_parse_transfer_encoding(mutable t: &testing::T) {
    let tests: [struct { hdr: Header, want_err: Error }] = [
        struct { hdr: Header, want_err: Error } { hdr: { "Transfer-Encoding": ["fugazi"] }, want_err: &UnsupportedTEError { err: "unsupported transfer encoding: \"fugazi\"" } },
        struct { hdr: Header, want_err: Error } { hdr: { "Transfer-Encoding": ["chunked, chunked", "identity", "chunked"] }, want_err: &UnsupportedTEError { err: "too many transfer encodings: [\"chunked, chunked\" \"identity\" \"chunked\"]" } },
        struct { hdr: Header, want_err: Error } { hdr: { "Transfer-Encoding": [""] }, want_err: &UnsupportedTEError { err: "unsupported transfer encoding: \"\"" } },
        struct { hdr: Header, want_err: Error } { hdr: { "Transfer-Encoding": ["chunked, identity"] }, want_err: &UnsupportedTEError { err: "unsupported transfer encoding: \"chunked, identity\"" } },
        struct { hdr: Header, want_err: Error } { hdr: { "Transfer-Encoding": ["chunked", "identity"] }, want_err: &UnsupportedTEError { err: "too many transfer encodings: [\"chunked\" \"identity\"]" } },
        struct { hdr: Header, want_err: Error } { hdr: { "Transfer-Encoding": ["\x0bchunked"] }, want_err: &UnsupportedTEError { err: "unsupported transfer encoding: \"\\vchunked\"" } },
        struct { hdr: Header, want_err: Error } { hdr: { "Transfer-Encoding": ["chunked"] }, want_err: nil }
    ]
    for (i, tt) in tests {
        let mutable tr = &TransferReader { header: tt.hdr, proto_major: 1, proto_minor: 1 }
        let got_err = tr.parse_transfer_encoding()
        if not reflect::deep_equal(got_err, tt.want_err) {
            t.common.errorf("%d.\ngot error:\n%v\nwant error:\n%v\n\n", i, got_err, tt.want_err)
        }
    }
}

// issue 39017 - disallow Content-Length values such as "+3"
export function test_parse_content_length(mutable t: &testing::T) {
    let tests: [struct { cl: string, want_err: Error }] = [
        struct { cl: string, want_err: Error } { cl: "", want_err: bad_string_error("invalid empty Content-Length", "") },
        struct { cl: string, want_err: Error } { cl: "3", want_err: nil },
        struct { cl: string, want_err: Error } { cl: "+3", want_err: bad_string_error("bad Content-Length", "+3") },
        struct { cl: string, want_err: Error } { cl: "-3", want_err: bad_string_error("bad Content-Length", "-3") },
        struct { cl: string, want_err: Error } { cl: "9223372036854775807", want_err: nil },
        struct { cl: string, want_err: Error } { cl: "9223372036854775808", want_err: bad_string_error("bad Content-Length", "9223372036854775808") }
    ]
    for tt in tests {
        {
            let (_, got_err) = parse_content_length([tt.cl])
            if not reflect::deep_equal(got_err, tt.want_err) {
                t.common.errorf("%q:\n\tgot=%v\n\twant=%v", tt.cl, got_err, tt.want_err)
            }
        }
    }
}
