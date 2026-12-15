// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/net/http/sniff_test.x
module http_test

import bytes
import fmt
import io
import log
import net.http as .
import slices
import strconv
import strings
import testing
import net.http as http_pkg

let sniff_tests: [struct { desc: string, data: [byte], content_type: string }] = [
    struct { desc: string, data: [byte], content_type: string } { desc: "Empty", data: ([byte])::with_length(0), content_type: "text/plain; charset=utf-8" },
    struct { desc: string, data: [byte], content_type: string } { desc: "Binary", data: [1, 2, 3], content_type: "application/octet-stream" },
    struct { desc: string, data: [byte], content_type: string } { desc: "HTML document #1", data: "<HtMl><bOdY>blah blah blah</body></html>" as [byte], content_type: "text/html; charset=utf-8" },
    struct { desc: string, data: [byte], content_type: string } { desc: "HTML document #2", data: "<HTML></HTML>" as [byte], content_type: "text/html; charset=utf-8" },
    struct { desc: string, data: [byte], content_type: string } { desc: "HTML document #3 (leading whitespace)", data: "   <!DOCTYPE HTML>..." as [byte], content_type: "text/html; charset=utf-8" },
    struct { desc: string, data: [byte], content_type: string } { desc: "HTML document #4 (leading CRLF)", data: "\r\n<html>..." as [byte], content_type: "text/html; charset=utf-8" },
    struct { desc: string, data: [byte], content_type: string } { desc: "Plain text", data: "This is not HTML. It has ☃ though." as [byte], content_type: "text/plain; charset=utf-8" },
    struct { desc: string, data: [byte], content_type: string } { desc: "XML", data: "\n<?xml!" as [byte], content_type: "text/xml; charset=utf-8" },
    struct { desc: string, data: [byte], content_type: string } { desc: "Windows icon", data: "\x00\x00\x01\x00" as [byte], content_type: "image/x-icon" },
    struct { desc: string, data: [byte], content_type: string } { desc: "Windows cursor", data: "\x00\x00\x02\x00" as [byte], content_type: "image/x-icon" },
    struct { desc: string, data: [byte], content_type: string } { desc: "BMP image", data: "BM..." as [byte], content_type: "image/bmp" },
    struct { desc: string, data: [byte], content_type: string } { desc: "GIF 87a", data: "GIF87a" as [byte], content_type: "image/gif" },
    struct { desc: string, data: [byte], content_type: string } { desc: "GIF 89a", data: "GIF89a..." as [byte], content_type: "image/gif" },
    struct { desc: string, data: [byte], content_type: string } { desc: "WEBP image", data: "RIFF\x00\x00\x00\x00WEBPVP" as [byte], content_type: "image/webp" },
    struct { desc: string, data: [byte], content_type: string } { desc: "PNG image", data: "\x89PNG\x0D\x0A\x1A\x0A" as [byte], content_type: "image/png" },
    struct { desc: string, data: [byte], content_type: string } { desc: "JPEG image", data: "\xFF\xD8\xFF" as [byte], content_type: "image/jpeg" },
    struct { desc: string, data: [byte], content_type: string } { desc: "MIDI audio", data: "MThd\x00\x00\x00\x06\x00\x01" as [byte], content_type: "audio/midi" },
    struct { desc: string, data: [byte], content_type: string } { desc: "MP3 audio/MPEG audio", data: "ID3\x03\x00\x00\x00\x00\x0f" as [byte], content_type: "audio/mpeg" },
    struct { desc: string, data: [byte], content_type: string } { desc: "WAV audio #1", data: "RIFFb\xb8\x00\x00WAVEfmt \x12\x00\x00\x00\x06" as [byte], content_type: "audio/wave" },
    struct { desc: string, data: [byte], content_type: string } { desc: "WAV audio #2", data: "RIFF,\x00\x00\x00WAVEfmt \x12\x00\x00\x00\x06" as [byte], content_type: "audio/wave" },
    struct { desc: string, data: [byte], content_type: string } { desc: "AIFF audio #1", data: "FORM\x00\x00\x00\x00AIFFCOMM\x00\x00\x00\x12\x00\x01\x00\x00\x57\x55\x00\x10\x40\x0d\xf3\x34" as [byte], content_type: "audio/aiff" },
    struct { desc: string, data: [byte], content_type: string } { desc: "OGG audio", data: "OggS\x00\x02\x00\x00\x00\x00\x00\x00\x00\x00\x7e\x46\x00\x00\x00\x00\x00\x00\x1f\xf6\xb4\xfc\x01\x1e\x01\x76\x6f\x72" as [byte], content_type: "application/ogg" },
    struct { desc: string, data: [byte], content_type: string } { desc: "Must not match OGG", data: "owow\x00" as [byte], content_type: "application/octet-stream" },
    struct { desc: string, data: [byte], content_type: string } { desc: "Must not match OGG", data: "oooS\x00" as [byte], content_type: "application/octet-stream" },
    struct { desc: string, data: [byte], content_type: string } { desc: "Must not match OGG", data: "oggS\x00" as [byte], content_type: "application/octet-stream" },
    struct { desc: string, data: [byte], content_type: string } { desc: "MP4 video", data: "\x00\x00\x00\x18ftypmp42\x00\x00\x00\x00mp42isom<\x06t\xbfmdat" as [byte], content_type: "video/mp4" },
    struct { desc: string, data: [byte], content_type: string } { desc: "AVI video #1", data: "RIFF,O\n\x00AVI LISTÀ" as [byte], content_type: "video/avi" },
    struct { desc: string, data: [byte], content_type: string } { desc: "AVI video #2", data: "RIFF,\n\x00\x00AVI LISTÀ" as [byte], content_type: "video/avi" },
    struct { desc: string, data: [byte], content_type: string } { desc: "TTF sample  I", data: "\x00\x01\x00\x00\x00\x17\x01\x00\x00\x04\x01\x60\x4f" as [byte], content_type: "font/ttf" },
    struct { desc: string, data: [byte], content_type: string } { desc: "TTF sample II", data: "\x00\x01\x00\x00\x00\x0e\x00\x80\x00\x03\x00\x60\x46" as [byte], content_type: "font/ttf" },
    struct { desc: string, data: [byte], content_type: string } { desc: "OTTO sample  I", data: "\x4f\x54\x54\x4f\x00\x0e\x00\x80\x00\x03\x00\x60\x42\x41\x53\x45" as [byte], content_type: "font/otf" },
    struct { desc: string, data: [byte], content_type: string } { desc: "woff sample  I", data: "\x77\x4f\x46\x46\x00\x01\x00\x00\x00\x00\x30\x54\x00\x0d\x00\x00" as [byte], content_type: "font/woff" },
    struct { desc: string, data: [byte], content_type: string } { desc: "woff2 sample", data: "\x77\x4f\x46\x32\x00\x01\x00\x00\x00" as [byte], content_type: "font/woff2" },
    struct { desc: string, data: [byte], content_type: string } { desc: "wasm sample", data: "\x00\x61\x73\x6d\x01\x00" as [byte], content_type: "application/wasm" },
    struct { desc: string, data: [byte], content_type: string } { desc: "RAR v1.5-v4.0", data: "Rar!\x1A\x07\x00" as [byte], content_type: "application/x-rar-compressed" },
    struct { desc: string, data: [byte], content_type: string } { desc: "RAR v5+", data: "Rar!\x1A\x07\x01\x00" as [byte], content_type: "application/x-rar-compressed" },
    struct { desc: string, data: [byte], content_type: string } { desc: "Incorrect RAR v1.5-v4.0", data: "Rar \x1A\x07\x00" as [byte], content_type: "application/octet-stream" },
    struct { desc: string, data: [byte], content_type: string } { desc: "Incorrect RAR v5+", data: "Rar \x1A\x07\x01\x00" as [byte], content_type: "application/octet-stream" }
]

export function test_detect_content_type(mutable t: &testing::T) {
    for tt in sniff_tests {
        let ct = detect_content_type(tt.data)
        if ct != tt.content_type {
            t.errorf("%v: DetectContentType = %q, want %q", tt.desc, ct, tt.content_type)
        }
    }
}

export function test_server_content_type_sniff(t: &testing::T) {
    run(t, test_server_content_type_sniff_inner)
}

function test_server_content_type_sniff_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        let (i, _) = strconv::atoi(r.form_value("i"))
        let tt = sniff_tests[i]
        let (n, err) = w.write(tt.data)
        if n != tt.data.length() or err != nil {
            log::fatalf("%v: Write(%q) = %v, %v want %d, nil", tt.desc, tt.data, n, err, tt.data.length())
        }
    } as HandlerFunc)
    defer cst.close()
    for (i, tt) in sniff_tests {
        let (resp, mutable err) = cst.c.get(cst.ts.url + "/?i=" + strconv::itoa(i))
        if err != nil {
            t.errorf("%v: %v", tt.desc, err)
            continue
        }
        let mutable want_content_type = tt.content_type
        if tt.data.length() == 0 {
            want_content_type = ""
        }
        {
            let ct = resp.header.get("Content-Type")
            if ct != want_content_type {
                t.errorf("%v: Content-Type = %q, want %q", tt.desc, ct, want_content_type)
            }
        }
        let (data, _re_0_1) = io::read_all(resp.body)
        err = _re_0_1
        if err != nil {
            t.errorf("%v: reading body: %v", tt.desc, err)
        } else if not bytes::equal(data, tt.data) {
            t.errorf("%v: data is %q, want %q", tt.desc, data, tt.data)
        }
        resp.body.close()
    }
}

// Issue 5953: shouldn't sniff if the handler set a Content-Type header,
// even if it's the empty string.
export function test_server_issue5953(t: &testing::T) {
    run(t, test_server_issue5953_inner)
}

function test_server_issue5953_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, r: &Request) {
        w.header()["Content-Type"] = [""]
        fmt::fprintf(w, "<html><head></head><body>hi</body></html>")
    } as HandlerFunc)
    let (resp, err) = cst.c.get(cst.ts.url)
    if err != nil {
        t.fatal(err)
    }
    let got = resp.header["Content-Type"]
    let want = [""]
    if not slices::equal(got, want) {
        t.errorf("Content-Type = %q; want %q", got, want)
    }
    resp.body.close()
}

struct ByteAtATimeReader {
    buf: [byte],
}

export function (mutable b: &ByteAtATimeReader).read(mutable p: [byte]) -> (integer, Error) {
    if p.length() < 1 {
        return (0, nil)
    }
    if b.buf.length() == 0 {
        return (0, io::eof)
    }
    p[0] = b.buf[0]
    b.buf = b.buf[1..]
    return (1, nil)
}

export function test_content_type_with_various_sources(t: &testing::T) {
    run(t, test_content_type_with_various_sources_inner)
}

function test_content_type_with_various_sources_inner(mutable t: &testing::T, mode: TestMode) {
    const INPUT = "\n<html>\n\t<head>\n"
    const EXPECTED = "text/html; charset=utf-8"
    for test in (([struct { name: string, handler: (ResponseWriter, &Request) -> unit }]) { struct { name: string, handler: (http_pkg::ResponseWriter, &http_pkg::Request) -> unit } { name: "write", handler: function(w: ResponseWriter, r: &Request) {
        let (n, err) = w.write(INPUT as [byte])
        if n as integer != INPUT.length() or err != nil {
            t.errorf("w.Write(%q) = %v, %v want %d, nil", INPUT, n, err, INPUT.length())
        }
    } }, struct { name: string, handler: (http_pkg::ResponseWriter, &http_pkg::Request) -> unit } { name: "write one byte at a time", handler: function(w: ResponseWriter, r: &Request) {
        let buf = INPUT as [byte]
        for i in 0..<buf.length() {
            let (n, err) = w.write(buf[i..<i + 1])
            if n != 1 or err != nil {
                t.errorf("w.Write(%q) = %v, %v want 1, nil", INPUT, n, err)
            }
        }
    } }, struct { name: string, handler: (http_pkg::ResponseWriter, &http_pkg::Request) -> unit } { name: "copy from Reader", handler: function(w: ResponseWriter, r: &Request) {
        let buf = bytes::new_buffer(INPUT as [byte])
        let (n, err) = io::copy(w, ReaderOnly_sniff_test_2 { reader: buf })
        if n as integer != INPUT.length() or err != nil {
            t.errorf("io.Copy(w, %q) = %v, %v want %d, nil", INPUT, n, err, INPUT.length())
        }
    } }, struct { name: string, handler: (http_pkg::ResponseWriter, &http_pkg::Request) -> unit } { name: "copy from bytes.Buffer", handler: function(w: ResponseWriter, r: &Request) {
        let buf = bytes::new_buffer(INPUT as [byte])
        let (n, err) = io::copy(w, buf)
        if n as integer != INPUT.length() or err != nil {
            t.errorf("io.Copy(w, %q) = %v, %v want %d, nil", INPUT, n, err, INPUT.length())
        }
    } }, struct { name: string, handler: (http_pkg::ResponseWriter, &http_pkg::Request) -> unit } { name: "copy one byte at a time", handler: function(w: ResponseWriter, r: &Request) {
        let (n, err) = io::copy(w, &ByteAtATimeReader { buf: INPUT as [byte] })
        if n as integer != INPUT.length() or err != nil {
            t.errorf("io.Copy(w, %q) = %v, %v want %d, nil", INPUT, n, err, INPUT.length())
        }
    } } }) {
        t.run(test.name, function(mutable t: &testing::T) {
            let mutable cst = new_client_server_test(t, mode, test.handler as HandlerFunc)
            let (resp, mutable err) = cst.c.get(cst.ts.url)
            if err != nil {
                t.fatalf("Get: %v", err)
            }
            {
                let ct = resp.header.get("Content-Type")
                if ct != EXPECTED {
                    t.errorf("Content-Type = %q, want %q", ct, EXPECTED)
                }
            }
            {
                let want = resp.header.get("Content-Length")
                let got = fmt::sprint(INPUT.length())
                if want != got and mode != HTTP3_MODE {
                    t.errorf("Content-Length = %q, want %q", want, got)
                }
            }
            let (data, _re_1_1) = io::read_all(resp.body)
            err = _re_1_1
            if err != nil {
                t.errorf("reading body: %v", err)
            } else if not bytes::equal(data, INPUT as [byte]) {
                t.errorf("data is %q, want %q", data, INPUT)
            }
            resp.body.close()
        })
    }
}

export function test_sniff_write_size(t: &testing::T) {
    run(t, test_sniff_write_size_inner)
}

function test_sniff_write_size_inner(mutable t: &testing::T, mode: TestMode) {
    let mutable cst = new_client_server_test(t, mode, function(w: ResponseWriter, mutable r: &Request) {
        let (size, _) = strconv::atoi(r.form_value("size"))
        let (written, err) = io::write_string(w, strings::repeat("a", size))
        if err != nil {
            t.errorf("write of %d bytes: %v", size, err)
            return
        }
        if written != size {
            t.errorf("write of %d bytes wrote %d bytes", size, written)
        }
    } as HandlerFunc)
    for size in (([integer]) { 0, 1, 200, 600, 999, 1000, 1023, 1024, 512 << 10, 1 << 20 }) {
        let (res, err) = cst.c.get(fmt::sprintf("%s/?size=%d", cst.ts.url, size))
        if err != nil {
            t.fatalf("size %d: %v", size, err)
        }
        {
            let (_, err) = io::copy(io::discard, res.body)
            if err != nil {
                t.fatalf("size %d: io.Copy of body = %v", size, err)
            }
        }
        {
            let err = res.body.close()
            if err != nil {
                t.fatalf("size %d: body Close = %v", size, err)
            }
        }
    }
}

// Use io.Copy from a plain Reader.
struct ReaderOnly_sniff_test_2 {
    export reader: io::Reader,
}

export function (self_recv: ReaderOnly_sniff_test_2).read(p: [byte]) -> (integer, Error) {
    return self_recv.reader.read(p)
}
