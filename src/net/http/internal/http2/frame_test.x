// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/http/internal/http2/frame_test.go
module http2

import bytes
import fmt
import io
import reflect
import strings
import testing
import unsafe
import "golang.org/x/net/http2/hpack"

function test_framer() -> (&Framer, &bytes::Buffer) {
    let buf = &bytes::Buffer {}
    return (new_framer(buf, buf), buf)
}

export function test_frame_sizes(mutable t: &testing::T) {
    {
        let got = unsafe::sizeof(FrameHeader {}) as integer
        let want = 12
        if got != want {
            t.common.errorf("FrameHeader size = %d; want %d", got, want)
        }
    }
}

export function test_frame_type_string(mutable t: &testing::T) {
    let tests: [struct { ft: FrameType, want: string }] = [struct { ft: FrameType, want: string } { ft: FRAME_DATA, want: "DATA" }, struct { ft: FrameType, want: string } { ft: FRAME_PING, want: "PING" }, struct { ft: FrameType, want: string } { ft: FRAME_GO_AWAY, want: "GOAWAY" }, struct { ft: FrameType, want: string } { ft: 0x20, want: "UNKNOWN_FRAME_TYPE_32" }]
    for (i, tt) in tests {
        let got = tt.ft.string()
        if got != tt.want {
            t.common.errorf("%d. String(FrameType %d) = %q; want %q", i, tt.ft as integer, got, tt.want)
        }
    }
}

export function test_write_rst(mutable t: &testing::T) {
    let (mutable fr, mutable buf) = test_framer()
    let stream_id: uint32 = (1 << 24) + (2 << 16) + (3 << 8) + 4
    let err_code: uint32 = (7 << 24) + (6 << 16) + (5 << 8) + 4
    fr.write_rst_stream(stream_id, err_code as ErrCode)
    const WANT_ENC = "\x00\x00\x04\x03\x00\x01\x02\x03\x04\x07\x06\x05\x04"
    if buf.string() != WANT_ENC {
        t.common.errorf("encoded as %q; want %q", buf.bytes(), WANT_ENC)
    }
    let (f, err) = fr.read_frame()
    if err != nil {
        t.common.fatal(err)
    }
    let want = &RSTStreamFrame { frame_header: FrameHeader { valid: true, type: 0x3, flags: 0x0, length: 0x4, stream_id: 0x1020304 }, err_code: 0x7060504 }
    if not reflect::deep_equal(f, want) {
        t.common.errorf("parsed back %#v; want %#v", f, want)
    }
}

export function test_write_data(mutable t: &testing::T) {
    let (mutable fr, mutable buf) = test_framer()
    let stream_id: uint32 = (1 << 24) + (2 << 16) + (3 << 8) + 4
    let data = "ABC" as [byte]
    fr.write_data(stream_id, true, data)
    const WANT_ENC = "\x00\x00\x03\x00\x01\x01\x02\x03\x04ABC"
    if buf.string() != WANT_ENC {
        t.common.errorf("encoded as %q; want %q", buf.bytes(), WANT_ENC)
    }
    let (f, err) = fr.read_frame()
    if err != nil {
        t.common.fatal(err)
    }
    let (mutable df, ok) = try_as<&DataFrame>(f)
    if not ok {
        t.common.fatalf("got %T; want *DataFrame", f)
    }
    if not bytes::equal(df.data(), data) {
        t.common.errorf("got %q; want %q", df.data(), data)
    }
    if f.header().flags & 1 == 0 {
        t.common.errorf("didn't see END_STREAM flag")
    }
}

export function test_write_data_padded(mutable t: &testing::T) {
    let tests: [struct { stream_id: uint32, end_stream: boolean, data: [byte], pad: [byte], want_header: FrameHeader }; 3] = [struct { stream_id: uint32, end_stream: boolean, data: [byte], pad: [byte], want_header: FrameHeader } {
        stream_id: 1,
        end_stream: true,
        data: "foo" as [byte],
        pad: nil,
        want_header: FrameHeader { type: FRAME_DATA, flags: FLAG_DATA_END_STREAM, length: 3, stream_id: 1 },
    }, struct { stream_id: uint32, end_stream: boolean, data: [byte], pad: [byte], want_header: FrameHeader } {
        stream_id: 1,
        end_stream: true,
        data: "foo" as [byte],
        pad: [],
        want_header: FrameHeader { type: FRAME_DATA, flags: FLAG_DATA_END_STREAM | FLAG_DATA_PADDED, length: 4, stream_id: 1 },
    }, struct { stream_id: uint32, end_stream: boolean, data: [byte], pad: [byte], want_header: FrameHeader } {
        stream_id: 1,
        end_stream: false,
        data: "foo" as [byte],
        pad: [0, 0, 0],
        want_header: FrameHeader { type: FRAME_DATA, flags: FLAG_DATA_PADDED, length: 7, stream_id: 1 },
    }]
    for (i, tt) in tests {
        let (mutable fr, _) = test_framer()
        fr.write_data_padded(tt.stream_id, tt.end_stream, tt.data, tt.pad)
        let (f, err) = fr.read_frame()
        if err != nil {
            t.common.errorf("%d. ReadFrame: %v", i, err)
            continue
        }
        let got = f.header()
        tt.want_header.valid = true
        if not got.equal(tt.want_header) {
            t.common.errorf("%d. read %+v; want %+v", i, got, tt.want_header)
            continue
        }
        let mutable df = assert_as<&DataFrame>(f)
        if not bytes::equal(df.data(), tt.data) {
            t.common.errorf("%d. got %q; want %q", i, df.data(), tt.data)
        }
    }
}

export function (fh: FrameHeader).equal(b: FrameHeader) -> boolean {
    return fh.valid == b.valid and fh.type == b.type and fh.flags == b.flags and fh.length == b.length and fh.stream_id == b.stream_id
}

export function test_write_headers(mutable t: &testing::T) {
    let tests: [struct { name: string, p: HeadersFrameParam, want_enc: string, want_frame: &HeadersFrame }] = [struct { name: string, p: HeadersFrameParam, want_enc: string, want_frame: &HeadersFrame } {
        name: "basic",
        p: HeadersFrameParam { stream_id: 42, block_fragment: "abc" as [byte], priority: PriorityParam {} },
        want_enc: "\x00\x00\x03\x01\x00\x00\x00\x00*abc",
        want_frame: &HeadersFrame { frame_header: FrameHeader { valid: true, stream_id: 42, type: FRAME_HEADERS, length: "abc".length() as uint32 }, priority: PriorityParam {}, header_frag_buf: "abc" as [byte] },
    }, struct { name: string, p: HeadersFrameParam, want_enc: string, want_frame: &HeadersFrame } {
        name: "basic + end flags",
        p: HeadersFrameParam {
            stream_id: 42,
            block_fragment: "abc" as [byte],
            end_stream: true,
            end_headers: true,
            priority: PriorityParam {},
        },
        want_enc: "\x00\x00\x03\x01\x05\x00\x00\x00*abc",
        want_frame: &HeadersFrame { frame_header: FrameHeader {
            valid: true,
            stream_id: 42,
            type: FRAME_HEADERS,
            flags: FLAG_HEADERS_END_STREAM | FLAG_HEADERS_END_HEADERS,
            length: "abc".length() as uint32,
        }, priority: PriorityParam {}, header_frag_buf: "abc" as [byte] },
    }, struct { name: string, p: HeadersFrameParam, want_enc: string, want_frame: &HeadersFrame } {
        name: "with padding",
        p: HeadersFrameParam {
            stream_id: 42,
            block_fragment: "abc" as [byte],
            end_stream: true,
            end_headers: true,
            pad_length: 5,
            priority: PriorityParam {},
        },
        want_enc: "\x00\x00\t\x01\r\x00\x00\x00*\x05abc\x00\x00\x00\x00\x00",
        want_frame: &HeadersFrame { frame_header: FrameHeader {
            valid: true,
            stream_id: 42,
            type: FRAME_HEADERS,
            flags: FLAG_HEADERS_END_STREAM | FLAG_HEADERS_END_HEADERS | FLAG_HEADERS_PADDED,
            length: (1 + "abc".length() + 5) as uint32,
        }, priority: PriorityParam {}, header_frag_buf: "abc" as [byte] },
    }, struct { name: string, p: HeadersFrameParam, want_enc: string, want_frame: &HeadersFrame } {
        name: "with priority",
        p: HeadersFrameParam {
            stream_id: 42,
            block_fragment: "abc" as [byte],
            end_stream: true,
            end_headers: true,
            pad_length: 2,
            priority: PriorityParam { stream_dep: 15, exclusive: true, weight: 127 },
        },
        want_enc: "\x00\x00\v\x01-\x00\x00\x00*\x02\x80\x00\x00\x0f\u007fabc\x00\x00",
        want_frame: &HeadersFrame { frame_header: FrameHeader {
            valid: true,
            stream_id: 42,
            type: FRAME_HEADERS,
            flags: FLAG_HEADERS_END_STREAM | FLAG_HEADERS_END_HEADERS | FLAG_HEADERS_PADDED | FLAG_HEADERS_PRIORITY,
            length: (1 + 5 + "abc".length() + 2) as uint32,
        }, priority: PriorityParam { stream_dep: 15, exclusive: true, weight: 127 }, header_frag_buf: "abc" as [byte] },
    }, struct { name: string, p: HeadersFrameParam, want_enc: string, want_frame: &HeadersFrame } {
        name: "with priority stream dep zero",
        p: HeadersFrameParam {
            stream_id: 42,
            block_fragment: "abc" as [byte],
            end_stream: true,
            end_headers: true,
            pad_length: 2,
            priority: PriorityParam { stream_dep: 0, exclusive: true, weight: 127 },
        },
        want_enc: "\x00\x00\v\x01-\x00\x00\x00*\x02\x80\x00\x00\x00\u007fabc\x00\x00",
        want_frame: &HeadersFrame { frame_header: FrameHeader {
            valid: true,
            stream_id: 42,
            type: FRAME_HEADERS,
            flags: FLAG_HEADERS_END_STREAM | FLAG_HEADERS_END_HEADERS | FLAG_HEADERS_PADDED | FLAG_HEADERS_PRIORITY,
            length: (1 + 5 + "abc".length() + 2) as uint32,
        }, priority: PriorityParam { stream_dep: 0, exclusive: true, weight: 127 }, header_frag_buf: "abc" as [byte] },
    }, struct { name: string, p: HeadersFrameParam, want_enc: string, want_frame: &HeadersFrame } {
        name: "zero length",
        p: HeadersFrameParam { stream_id: 42, priority: PriorityParam {} },
        want_enc: "\x00\x00\x00\x01\x00\x00\x00\x00*",
        want_frame: &HeadersFrame { frame_header: FrameHeader { valid: true, stream_id: 42, type: FRAME_HEADERS, length: 0 }, priority: PriorityParam {} },
    }]
    for tt in tests {
        let (mutable fr, mutable buf) = test_framer()
        {
            let err = fr.write_headers(tt.p)
            if err != nil {
                t.common.errorf("test %q: %v", tt.name, err)
                continue
            }
        }
        if buf.string() != tt.want_enc {
            t.common.errorf("test %q: encoded %q; want %q", tt.name, buf.bytes(), tt.want_enc)
        }
        let (f, err) = fr.read_frame()
        if err != nil {
            t.common.errorf("test %q: failed to read the frame back: %v", tt.name, err)
            continue
        }
        if not reflect::deep_equal(f, tt.want_frame) {
            t.common.errorf("test %q: mismatch.\n got: %#v\nwant: %#v\n", tt.name, f, tt.want_frame)
        }
    }
}

export function test_write_invalid_stream_dep(mutable t: &testing::T) {
    let (mutable fr, _) = test_framer()
    let mutable err = fr.write_headers(HeadersFrameParam { stream_id: 42, priority: PriorityParam { stream_dep: 1 << 31 } })
    if err != err_dep_stream_id {
        t.common.errorf("header error = %v; want %q", err, err_dep_stream_id)
    }
    err = fr.write_priority(2, PriorityParam { stream_dep: 1 << 31 })
    if err != err_dep_stream_id {
        t.common.errorf("priority error = %v; want %q", err, err_dep_stream_id)
    }
}

export function test_write_continuation(mutable t: &testing::T) {
    const STREAM_ID = 42
    let tests: [struct { name: string, end: boolean, frag: [byte], want_frame: &ContinuationFrame }] = [struct { name: string, end: boolean, frag: [byte], want_frame: &ContinuationFrame } {
        name: "not end",
        end: false,
        frag: "abc" as [byte],
        want_frame: &ContinuationFrame { frame_header: FrameHeader { valid: true, stream_id: STREAM_ID, type: FRAME_CONTINUATION, length: "abc".length() as uint32 }, header_frag_buf: "abc" as [byte] },
    }, struct { name: string, end: boolean, frag: [byte], want_frame: &ContinuationFrame } {
        name: "end",
        end: true,
        frag: "def" as [byte],
        want_frame: &ContinuationFrame { frame_header: FrameHeader {
            valid: true,
            stream_id: STREAM_ID,
            type: FRAME_CONTINUATION,
            flags: FLAG_CONTINUATION_END_HEADERS,
            length: "def".length() as uint32,
        }, header_frag_buf: "def" as [byte] },
    }]
    for tt in tests {
        let (mutable fr, _) = test_framer()
        {
            let err = fr.write_continuation(STREAM_ID, tt.end, tt.frag)
            if err != nil {
                t.common.errorf("test %q: %v", tt.name, err)
                continue
            }
        }
        fr.allow_illegal_reads = true
        let (f, err) = fr.read_frame()
        if err != nil {
            t.common.errorf("test %q: failed to read the frame back: %v", tt.name, err)
            continue
        }
        if not reflect::deep_equal(f, tt.want_frame) {
            t.common.errorf("test %q: mismatch.\n got: %#v\nwant: %#v\n", tt.name, f, tt.want_frame)
        }
    }
}

export function test_parse_rfc9218_priority(mutable t: &testing::T) {
    let tests: [struct { name: string, priority_str: string, want: PriorityParam, want_ok: boolean }] = [struct { name: string, priority_str: string, want: PriorityParam, want_ok: boolean } {
        name: "with urgency",
        priority_str: "u=0",
        want: PriorityParam { urgency: 0, incremental: 0 },
        want_ok: true,
    }, struct { name: string, priority_str: string, want: PriorityParam, want_ok: boolean } {
        name: "with implicit incremental",
        priority_str: "i",
        want: PriorityParam { urgency: 3, incremental: 1 },
        want_ok: true,
    }, struct { name: string, priority_str: string, want: PriorityParam, want_ok: boolean } {
        name: "with explicit incremental",
        priority_str: "i=?1",
        want: PriorityParam { urgency: 3, incremental: 1 },
        want_ok: true,
    }, struct { name: string, priority_str: string, want: PriorityParam, want_ok: boolean } {
        name: "with urgency and incremental",
        priority_str: "i=?0, u=4",
        want: PriorityParam { urgency: 4, incremental: 0 },
        want_ok: true,
    }, struct { name: string, priority_str: string, want: PriorityParam, want_ok: boolean } {
        name: "with other valid dictionary data",
        priority_str: "some=data;someparam;u=fake, u=1;foo, i;bar",
        want: PriorityParam { urgency: 1, incremental: 1 },
        want_ok: true,
    }, struct { name: string, priority_str: string, want: PriorityParam, want_ok: boolean } {
        name: "repeated field",
        priority_str: "u=1,i,u=5,i=?0",
        want: PriorityParam { urgency: 5, incremental: 0 },
        want_ok: true,
    }, struct { name: string, priority_str: string, want: PriorityParam, want_ok: boolean } {
        name: "wrong field type",
        priority_str: "u=\"urgency will be ignored\", i",
        want: PriorityParam { urgency: 3, incremental: 1 },
        want_ok: true,
    }, struct { name: string, priority_str: string, want: PriorityParam, want_ok: boolean } { name: "invalid dictionary", priority_str: "u=1,i, but this is not a valid dictionary\"", want: default_rfc9218_priority(true) }, struct { name: string, priority_str: string, want: PriorityParam, want_ok: boolean } {
        name: "out of range value",
        priority_str: "u=8",
        want: default_rfc9218_priority(true),
        want_ok: true,
    }]
    for tt in tests {
        let (got, got_ok) = parse_rfc9218_priority(tt.priority_str, true)
        if got_ok != tt.want_ok {
            t.common.errorf("test %q: mismatch.\n got ok: %#v\nwant ok: %#v\n", tt.name, got, tt.want)
        }
        if got != tt.want {
            t.common.errorf("test %q: mismatch.\n got: %#v\nwant: %#v\n", tt.name, got, tt.want)
        }
    }
}

export function test_write_priority(mutable t: &testing::T) {
    const STREAM_ID = 42
    let tests: [struct { name: string, priority: PriorityParam, want_frame: &PriorityFrame }] = [struct { name: string, priority: PriorityParam, want_frame: &PriorityFrame } { name: "not exclusive", priority: PriorityParam { stream_dep: 2, exclusive: false, weight: 127 }, want_frame: &PriorityFrame { frame_header: FrameHeader { valid: true, stream_id: STREAM_ID, type: FRAME_PRIORITY, length: 5 }, priority_param: PriorityParam { stream_dep: 2, exclusive: false, weight: 127 } } }, struct { name: string, priority: PriorityParam, want_frame: &PriorityFrame } { name: "exclusive", priority: PriorityParam { stream_dep: 3, exclusive: true, weight: 77 }, want_frame: &PriorityFrame { frame_header: FrameHeader { valid: true, stream_id: STREAM_ID, type: FRAME_PRIORITY, length: 5 }, priority_param: PriorityParam { stream_dep: 3, exclusive: true, weight: 77 } } }]
    for tt in tests {
        let (mutable fr, _) = test_framer()
        {
            let err = fr.write_priority(STREAM_ID, tt.priority)
            if err != nil {
                t.common.errorf("test %q: %v", tt.name, err)
                continue
            }
        }
        let (f, err) = fr.read_frame()
        if err != nil {
            t.common.errorf("test %q: failed to read the frame back: %v", tt.name, err)
            continue
        }
        if not reflect::deep_equal(f, tt.want_frame) {
            t.common.errorf("test %q: mismatch.\n got: %#v\nwant: %#v\n", tt.name, f, tt.want_frame)
        }
    }
}

export function test_write_priority_update(mutable t: &testing::T) {
    const STREAM_ID = 42
    let tests: [struct { name: string, priority: string, want_frame: &PriorityUpdateFrame }] = [
        struct { name: string, priority: string, want_frame: &PriorityUpdateFrame } { name: "with urgency", priority: "u=0", want_frame: &PriorityUpdateFrame { frame_header: FrameHeader { valid: true, stream_id: 0, type: FRAME_PRIORITY_UPDATE, length: 7 }, priority: "u=0", prioritized_stream_id: STREAM_ID } },
        struct { name: string, priority: string, want_frame: &PriorityUpdateFrame } { name: "with incremental", priority: "i", want_frame: &PriorityUpdateFrame { frame_header: FrameHeader { valid: true, stream_id: 0, type: FRAME_PRIORITY_UPDATE, length: 5 }, priority: "i", prioritized_stream_id: STREAM_ID } },
        struct { name: string, priority: string, want_frame: &PriorityUpdateFrame } { name: "with urgency and incremental", priority: "u=7,i", want_frame: &PriorityUpdateFrame { frame_header: FrameHeader { valid: true, stream_id: 0, type: FRAME_PRIORITY_UPDATE, length: 9 }, priority: "u=7,i", prioritized_stream_id: STREAM_ID } },
        struct { name: string, priority: string, want_frame: &PriorityUpdateFrame } { name: "with other fields", priority: "a=123,u=7,i,b;a;b", want_frame: &PriorityUpdateFrame { frame_header: FrameHeader { valid: true, stream_id: 0, type: FRAME_PRIORITY_UPDATE, length: 21 }, priority: "a=123,u=7,i,b;a;b", prioritized_stream_id: STREAM_ID } },
        struct { name: string, priority: string, want_frame: &PriorityUpdateFrame } { name: "with string escapes", priority: "u=\"invalid\" , i", want_frame: &PriorityUpdateFrame { frame_header: FrameHeader { valid: true, stream_id: 0, type: FRAME_PRIORITY_UPDATE, length: 19 }, priority: "u=\"invalid\" , i", prioritized_stream_id: STREAM_ID } },
        struct { name: string, priority: string, want_frame: &PriorityUpdateFrame } { name: "with empty payload", priority: "", want_frame: &PriorityUpdateFrame { frame_header: FrameHeader { valid: true, stream_id: 0, type: FRAME_PRIORITY_UPDATE, length: 4 }, priority: "", prioritized_stream_id: STREAM_ID } }
    ]
    for tt in tests {
        let (mutable fr, _) = test_framer()
        {
            let err = fr.write_priority_update(STREAM_ID, tt.priority)
            if err != nil {
                t.common.errorf("test %q: %v", tt.name, err)
                continue
            }
        }
        let (f, err) = fr.read_frame()
        if err != nil {
            t.common.errorf("test %q: failed to read the frame back: %v", tt.name, err)
            continue
        }
        if not reflect::deep_equal(f, tt.want_frame) {
            t.common.errorf("test %q: mismatch.\n got: %#v\nwant: %#v\n", tt.name, f, tt.want_frame)
        }
    }
}

export function test_write_settings(mutable t: &testing::T) {
    let (mutable fr, mutable buf) = test_framer()
    let settings: [Setting] = [Setting { id: 1, val: 2 }, Setting { id: 3, val: 4 }]
    fr.write_settings(settings...)
    const WANT_ENC = "\x00\x00\f\x04\x00\x00\x00\x00\x00\x00\x01\x00\x00\x00\x02\x00\x03\x00\x00\x00\x04"
    if buf.string() != WANT_ENC {
        t.common.errorf("encoded as %q; want %q", buf.bytes(), WANT_ENC)
    }
    let (f, err) = fr.read_frame()
    if err != nil {
        t.common.fatal(err)
    }
    let (mutable sf, ok) = try_as<&SettingsFrame>(f)
    if not ok {
        t.common.fatalf("Got a %T; want a SettingsFrame", f)
    }
    let mutable got: [Setting] = nil
    sf.foreach_setting(function(s: Setting) -> Error {
        got = got.appending(s)
        let (val_back, ok) = sf.value(s.id)
        if not ok or val_back != s.val {
            t.common.errorf("Value(%d) = %v, %v; want %v, true", s.id, val_back, ok, s.val)
        }
        return nil
    })
    if not reflect::deep_equal(settings, got) {
        t.common.errorf("Read settings %+v != written settings %+v", got, settings)
    }
}

export function test_write_settings_ack(mutable t: &testing::T) {
    let (mutable fr, mutable buf) = test_framer()
    fr.write_settings_ack()
    const WANT_ENC = "\x00\x00\x00\x04\x01\x00\x00\x00\x00"
    if buf.string() != WANT_ENC {
        t.common.errorf("encoded as %q; want %q", buf.bytes(), WANT_ENC)
    }
}

export function test_write_window_update(mutable t: &testing::T) {
    let (mutable fr, mutable buf) = test_framer()
    const STREAM_ID = (1 << 24) + (2 << 16) + (3 << 8) + 4
    const INCR = (7 << 24) + (6 << 16) + (5 << 8) + 4
    {
        let err = fr.write_window_update(STREAM_ID, INCR)
        if err != nil {
            t.common.fatal(err)
        }
    }
    const WANT_ENC = "\x00\x00\x04\x08\x00\x01\x02\x03\x04\x07\x06\x05\x04"
    if buf.string() != WANT_ENC {
        t.common.errorf("encoded as %q; want %q", buf.bytes(), WANT_ENC)
    }
    let (f, err) = fr.read_frame()
    if err != nil {
        t.common.fatal(err)
    }
    let want = &WindowUpdateFrame { frame_header: FrameHeader { valid: true, type: 0x8, flags: 0x0, length: 0x4, stream_id: 0x1020304 }, increment: 0x7060504 }
    if not reflect::deep_equal(f, want) {
        t.common.errorf("parsed back %#v; want %#v", f, want)
    }
}

export function test_write_ping(t: &testing::T) {
    test_write_ping_inner(t, false)
}

export function test_write_ping_ack(t: &testing::T) {
    test_write_ping_inner(t, true)
}

function test_write_ping_inner(mutable t: &testing::T, ack: boolean) {
    let (mutable fr, mutable buf) = test_framer()
    {
        let err = fr.write_ping(ack, [1, 2, 3, 4, 5, 6, 7, 8])
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable want_flags: Flags = 0
    if ack {
        want_flags = FLAG_PING_ACK
    }
    let want_enc = "\x00\x00\x08\x06" + (want_flags as string) + "\x00\x00\x00\x00" + "\x01\x02\x03\x04\x05\x06\x07\x08"
    if buf.string() != want_enc {
        t.common.errorf("encoded as %q; want %q", buf.bytes(), want_enc)
    }
    let (f, err) = fr.read_frame()
    if err != nil {
        t.common.fatal(err)
    }
    let want = &PingFrame { frame_header: FrameHeader { valid: true, type: 0x6, flags: want_flags, length: 0x8, stream_id: 0 }, data: [1, 2, 3, 4, 5, 6, 7, 8] }
    if not reflect::deep_equal(f, want) {
        t.common.errorf("parsed back %#v; want %#v", f, want)
    }
}

export function test_read_frame_header(mutable t: &testing::T) {
    let tests: [struct { in: string, want: FrameHeader }] = [struct { in: string, want: FrameHeader } { in: "\x00\x00\x00" + "\x00" + "\x00" + "\x00\x00\x00\x00", want: FrameHeader {} }, struct { in: string, want: FrameHeader } { in: "\x01\x02\x03" + "\x04" + "\x05" + "\x06\x07\x08\x09", want: FrameHeader { length: 66051, type: 4, flags: 5, stream_id: 101124105 } }, struct { in: string, want: FrameHeader } { in: "\xff\xff\xff" + "\xff" + "\xff" + "\xff\xff\xff\xff", want: FrameHeader { length: 16777215, type: 255, flags: 255, stream_id: 2147483647 } }, struct { in: string, want: FrameHeader } { in: "\xff\xff\xff" + "\xff" + "\xff" + "\x7f\xff\xff\xff", want: FrameHeader { length: 16777215, type: 255, flags: 255, stream_id: 2147483647 } }]
    for (i, tt) in tests {
        let (got, err) = read_frame_header_inner(([byte])::with_length(9), strings::new_reader(tt.in))
        if err != nil {
            t.common.errorf("%d. readFrameHeader(%q) = %v", i, tt.in, err)
            continue
        }
        tt.want.valid = true
        if not got.equal(tt.want) {
            t.common.errorf("%d. readFrameHeader(%q) = %+v; want %+v", i, tt.in, got, tt.want)
        }
    }
}

export function test_read_write_frame_header(mutable t: &testing::T) {
    let tests: [struct { len: uint32, typ: FrameType, flags: Flags, stream_id: uint32 }] = [struct { len: uint32, typ: FrameType, flags: Flags, stream_id: uint32 } { len: 0, typ: 255, flags: 1, stream_id: 0 }, struct { len: uint32, typ: FrameType, flags: Flags, stream_id: uint32 } { len: 0, typ: 255, flags: 1, stream_id: 1 }, struct { len: uint32, typ: FrameType, flags: Flags, stream_id: uint32 } { len: 0, typ: 255, flags: 1, stream_id: 255 }, struct { len: uint32, typ: FrameType, flags: Flags, stream_id: uint32 } { len: 0, typ: 255, flags: 1, stream_id: 256 }, struct { len: uint32, typ: FrameType, flags: Flags, stream_id: uint32 } { len: 0, typ: 255, flags: 1, stream_id: 65535 }, struct { len: uint32, typ: FrameType, flags: Flags, stream_id: uint32 } { len: 0, typ: 255, flags: 1, stream_id: 65536 }, struct { len: uint32, typ: FrameType, flags: Flags, stream_id: uint32 } { len: 0, typ: 1, flags: 255, stream_id: 1 }, struct { len: uint32, typ: FrameType, flags: Flags, stream_id: uint32 } { len: 255, typ: 1, flags: 255, stream_id: 1 }, struct { len: uint32, typ: FrameType, flags: Flags, stream_id: uint32 } { len: 256, typ: 1, flags: 255, stream_id: 1 }, struct { len: uint32, typ: FrameType, flags: Flags, stream_id: uint32 } { len: 65535, typ: 1, flags: 255, stream_id: 1 }, struct { len: uint32, typ: FrameType, flags: Flags, stream_id: uint32 } { len: 65536, typ: 1, flags: 255, stream_id: 1 }, struct { len: uint32, typ: FrameType, flags: Flags, stream_id: uint32 } {
        len: 16777215,
        typ: 1,
        flags: 255,
        stream_id: 1,
    }]
    for tt in tests {
        let (mutable fr, buf) = test_framer()
        fr.start_write(tt.typ, tt.flags, tt.stream_id)
        fr.write_bytes(([byte])::with_length(tt.len))
        fr.end_write()
        let (fh, err) = read_frame_header(buf)
        if err != nil {
            t.common.errorf("ReadFrameHeader(%+v) = %v", tt, err)
            continue
        }
        if fh.type != tt.typ or fh.flags != tt.flags or fh.length != tt.len or fh.stream_id != tt.stream_id {
            t.common.errorf("ReadFrameHeader(%+v) = %+v; mismatch", tt, fh)
        }
    }
}

export function test_write_too_large_frame(mutable t: &testing::T) {
    let (mutable fr, _) = test_framer()
    fr.start_write(0, 1, 1)
    fr.write_bytes(([byte])::with_length(1 << 24))
    let err = fr.end_write()
    if err != err_frame_too_large {
        t.common.errorf("endWrite = %v; want errFrameTooLarge", err)
    }
}

export function test_write_go_away(mutable t: &testing::T) {
    const DEBUG = "foo"
    let (mutable fr, mutable buf) = test_framer()
    {
        let err = fr.write_go_away(0x01020304, 0x05060708, DEBUG as [byte])
        if err != nil {
            t.common.fatal(err)
        }
    }
    const WANT_ENC = "\x00\x00\v\a\x00\x00\x00\x00\x00\x01\x02\x03\x04\x05\x06\x07\x08" + DEBUG
    if buf.string() != WANT_ENC {
        t.common.errorf("encoded as %q; want %q", buf.bytes(), WANT_ENC)
    }
    let (f, err) = fr.read_frame()
    if err != nil {
        t.common.fatal(err)
    }
    let want = &GoAwayFrame {
        frame_header: FrameHeader { valid: true, type: 0x7, flags: 0, length: (4 + 4 + DEBUG.length()) as uint32, stream_id: 0 },
        last_stream_id: 0x01020304,
        err_code: 0x05060708,
        debug_data_field: DEBUG as [byte],
    }
    if not reflect::deep_equal(f, want) {
        t.common.fatalf("parsed back:\n%#v\nwant:\n%#v", f, want)
    }
    {
        let got = (assert_as<&GoAwayFrame>(f)).debug_data() as string
        if got != DEBUG {
            t.common.errorf("debug data = %q; want %q", got, DEBUG)
        }
    }
}

export function test_write_push_promise(mutable t: &testing::T) {
    let pp = PushPromiseParam { stream_id: 42, promise_id: 42, block_fragment: "abc" as [byte] }
    let (mutable fr, mutable buf) = test_framer()
    {
        let err = fr.write_push_promise(pp)
        if err != nil {
            t.common.fatal(err)
        }
    }
    const WANT_ENC = "\x00\x00\x07\x05\x00\x00\x00\x00*\x00\x00\x00*abc"
    if buf.string() != WANT_ENC {
        t.common.errorf("encoded as %q; want %q", buf.bytes(), WANT_ENC)
    }
    let (f, err) = fr.read_frame()
    if err != nil {
        t.common.fatal(err)
    }
    let (_, ok) = try_as<&PushPromiseFrame>(f)
    if not ok {
        t.common.fatalf("got %T; want *PushPromiseFrame", f)
    }
    let want = &PushPromiseFrame { frame_header: FrameHeader { valid: true, type: 0x5, flags: 0x0, length: 0x7, stream_id: 42 }, promise_id: 42, header_frag_buf: "abc" as [byte] }
    if not reflect::deep_equal(f, want) {
        t.common.fatalf("parsed back:\n%#v\nwant:\n%#v", f, want)
    }
}

// test checkFrameOrder and that HEADERS and CONTINUATION frames can't be intermingled.
export function test_read_frame_order(mutable t: &testing::T) {
    let head = function(mutable f: &Framer, id: uint32, end: boolean) {
        f.write_headers(HeadersFrameParam { stream_id: id, block_fragment: "foo" as [byte], end_headers: end })
    }
    let cont = function(mutable f: &Framer, id: uint32, end: boolean) {
        f.write_continuation(id, end, "foo" as [byte])
    }
    let tests: [struct { name: string, w: (&Framer) -> unit, at_least: integer, want_err: string }; 11] = [struct { name: string, w: (&Framer) -> unit, at_least: integer, want_err: string } { w: function(f: &Framer) {
        head(f, 1, true)
    } }, struct { name: string, w: (&Framer) -> unit, at_least: integer, want_err: string } { w: function(f: &Framer) {
        head(f, 1, true)
        head(f, 2, true)
    } }, struct { name: string, w: (&Framer) -> unit, at_least: integer, want_err: string } { want_err: "got HEADERS for stream 2; expected CONTINUATION following HEADERS for stream 1", w: function(f: &Framer) {
        head(f, 1, false)
        head(f, 2, true)
    } }, struct { name: string, w: (&Framer) -> unit, at_least: integer, want_err: string } { want_err: "got DATA for stream 1; expected CONTINUATION following HEADERS for stream 1", w: function(f: &Framer) {
        head(f, 1, false)
    } }, struct { name: string, w: (&Framer) -> unit, at_least: integer, want_err: string } { w: function(f: &Framer) {
        head(f, 1, false)
        cont(f, 1, true)
        head(f, 2, true)
    } }, struct { name: string, w: (&Framer) -> unit, at_least: integer, want_err: string } { want_err: "got CONTINUATION for stream 2; expected stream 1", w: function(f: &Framer) {
        head(f, 1, false)
        cont(f, 2, true)
        head(f, 2, true)
    } }, struct { name: string, w: (&Framer) -> unit, at_least: integer, want_err: string } { want_err: "unexpected CONTINUATION for stream 1", w: function(f: &Framer) {
        cont(f, 1, true)
    } }, struct { name: string, w: (&Framer) -> unit, at_least: integer, want_err: string } { want_err: "unexpected CONTINUATION for stream 1", w: function(f: &Framer) {
        cont(f, 1, false)
    } }, struct { name: string, w: (&Framer) -> unit, at_least: integer, want_err: string } { want_err: "HEADERS frame with stream ID 0", w: function(f: &Framer) {
        head(f, 0, true)
    } }, struct { name: string, w: (&Framer) -> unit, at_least: integer, want_err: string } { want_err: "unexpected CONTINUATION for stream 0", w: function(f: &Framer) {
        cont(f, 0, true)
    } }, struct { name: string, w: (&Framer) -> unit, at_least: integer, want_err: string } { want_err: "unexpected CONTINUATION for stream 1", at_least: 5, w: function(f: &Framer) {
        head(f, 1, false)
        cont(f, 1, false)
        cont(f, 1, false)
        cont(f, 1, false)
        cont(f, 1, true)
        cont(f, 1, false)
    } }]
    for (i, tt) in tests {
        let buf = &bytes::Buffer {}
        let mutable f = new_framer(buf, buf)
        f.allow_illegal_writes = true
        tt.w(f)
        f.write_data(1, true, nil)
        let mutable err: Error = nil
        let mutable n = 0
        let mutable log = bytes::Buffer {}
        loop {
            let mutable got: Frame = nil
            (got, err) = f.read_frame()
            fmt::fprintf(&log, "  read %v, %v\n", got, err)
            if err != nil {
                break
            }
            n += 1
        }
        if err == io::eof {
            err = nil
        }
        let ok = tt.want_err == ""
        if ok and err != nil {
            t.common.errorf("%d. after %d good frames, ReadFrame = %v; want success\n%s", i, n, err, log.bytes())
            continue
        }
        if not ok and err != ERR_CODE_PROTOCOL as ConnectionError {
            t.common.errorf("%d. after %d good frames, ReadFrame = %v; want ConnectionError(ErrCodeProtocol)\n%s", i, n, err, log.bytes())
            continue
        }
        if not ((f.err_detail == nil and tt.want_err == "") or fmt::sprint(f.err_detail) == tt.want_err) {
            t.common.errorf("%d. framer error = %q; want %q\n%s", i, f.err_detail, tt.want_err, log.bytes())
        }
        if n < tt.at_least {
            t.common.errorf("%d. framer only read %d frames; want at least %d\n%s", i, n, tt.at_least, log.bytes())
        }
    }
}

export function test_meta_frame_header(mutable t: &testing::T) {
    let write = function(mutable f: &Framer, frags: [[byte]]...) {
        for (i, frag) in frags {
            let end = i == frags.length() - 1
            if i == 0 {
                f.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: frag, end_headers: end })
            } else {
                f.write_continuation(1, end, frag)
            }
        }
    }
    let want = function(flags: Flags, length: uint32, mutable pairs: [string]...) -> &MetaHeadersFrame {
        let mutable mh = &MetaHeadersFrame { headers_frame: &HeadersFrame { frame_header: FrameHeader { type: FRAME_HEADERS, flags: flags, length: length, stream_id: 1 } }, fields: nil as [hpack::HeaderField] }
        while pairs.length() > 0 {
            mh.fields = mh.fields.appending(hpack::HeaderField { name: pairs[0], value: pairs[1] })
            pairs = pairs[2..]
        }
        return mh
    }
    let truncated = function(mutable mh: &MetaHeadersFrame) -> &MetaHeadersFrame {
        mh.truncated = true
        return mh
    }
    const NO_FLAGS: Flags = 0
    let one_kb_string = strings::repeat("a", 1 << 10)
    let mutable trailer_names: [string] = nil
    for i in 0..<20 {
        trailer_names = trailer_names.appending(fmt::sprintf("x-trailer-%d", i))
    }
    let trailer_decl = strings::join(trailer_names, ",")
    let tests: [struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 }; 15] = [struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } { name: "single_headers", w: function(f: &Framer) {
        let all = encode_header_raw_inner(t, ":method", "GET", ":path", "/")
        write(f, all)
    }, want: want(FLAG_HEADERS_END_HEADERS, 2, ":method", "GET", ":path", "/") }, struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } { name: "with_continuation", w: function(f: &Framer) {
        let all = encode_header_raw_inner(t, ":method", "GET", ":path", "/", "foo", "bar")
        write(f, all[..<1], all[1..])
    }, want: want(NO_FLAGS, 1, ":method", "GET", ":path", "/", "foo", "bar") }, struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } { name: "with_two_continuation", w: function(f: &Framer) {
        let all = encode_header_raw_inner(t, ":method", "GET", ":path", "/", "foo", "bar")
        write(f, all[..<2], all[2..<4], all[4..])
    }, want: want(NO_FLAGS, 2, ":method", "GET", ":path", "/", "foo", "bar") }, struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } { name: "big_string_okay", w: function(f: &Framer) {
        let all = encode_header_raw_inner(t, ":method", "GET", ":path", "/", "foo", one_kb_string)
        write(f, all[..<2], all[2..])
    }, want: want(NO_FLAGS, 2, ":method", "GET", ":path", "/", "foo", one_kb_string) }, struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } {
        name: "big_string_error",
        w: function(f: &Framer) {
            let all = encode_header_raw_inner(t, ":method", "GET", ":path", "/", "foo", one_kb_string)
            write(f, all[..<2], all[2..])
        },
        max_header_list_size: (1 << 10) / 2,
        want: ERR_CODE_COMPRESSION as ConnectionError,
    }, struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } {
        name: "max_header_list_truncated",
        w: function(f: &Framer) {
            let mutable pairs = [":method", "GET", ":path", "/"]
            for _ in 0..<100 {
                pairs = pairs.appending_all(["foo", "bar"])
            }
            let all = encode_header_raw_inner(t, pairs...)
            write(f, all[..<2], all[2..])
        },
        max_header_list_size: (1 << 10) / 2,
        want: truncated(want(NO_FLAGS, 2, ":method", "GET", ":path", "/", "foo", "bar", "foo", "bar", "foo", "bar", "foo", "bar", "foo", "bar", "foo", "bar", "foo", "bar", "foo", "bar", "foo", "bar", "foo", "bar", "foo", "bar")),
    }, struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } {
        name: "pseudo_order",
        w: function(f: &Framer) {
            write(f, encode_header_raw_inner(t, ":method", "GET", "foo", "bar", ":path", "/"))
        },
        want: stream_error(1, ERR_CODE_PROTOCOL),
        want_err_reason: "pseudo header field after regular",
    }, struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } {
        name: "pseudo_unknown",
        w: function(f: &Framer) {
            write(f, encode_header_raw_inner(t, ":unknown", "foo", "foo", "bar"))
        },
        want: stream_error(1, ERR_CODE_PROTOCOL),
        want_err_reason: "invalid pseudo-header \":unknown\"",
    }, struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } {
        name: "pseudo_mix_request_response",
        w: function(f: &Framer) {
            write(f, encode_header_raw_inner(t, ":method", "GET", ":status", "100"))
        },
        want: stream_error(1, ERR_CODE_PROTOCOL),
        want_err_reason: "mix of request and response pseudo headers",
    }, struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } {
        name: "pseudo_dup",
        w: function(f: &Framer) {
            write(f, encode_header_raw_inner(t, ":method", "GET", ":method", "POST"))
        },
        want: stream_error(1, ERR_CODE_PROTOCOL),
        want_err_reason: "duplicate pseudo-header \":method\"",
    }, struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } { name: "trailer_okay_no_pseudo", w: function(f: &Framer) {
        write(f, encode_header_raw_inner(t, "foo", "bar"))
    }, want: want(FLAG_HEADERS_END_HEADERS, 8, "foo", "bar") }, struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } {
        name: "invalid_field_name",
        w: function(f: &Framer) {
            write(f, encode_header_raw_inner(t, "CapitalBad", "x"))
        },
        want: stream_error(1, ERR_CODE_PROTOCOL),
        want_err_reason: "invalid header field name \"CapitalBad\"",
    }, struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } {
        name: "invalid_field_value",
        w: function(f: &Framer) {
            write(f, encode_header_raw_inner(t, "key", "bad_null\x00"))
        },
        want: stream_error(1, ERR_CODE_PROTOCOL),
        want_err_reason: "invalid header field value for \"key\"",
    }, struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } {
        name: "trailer_declaration_okay",
        w: function(f: &Framer) {
            write(f, encode_header_raw_inner(t, ":method", "GET", ":path", "/", "trailer", trailer_decl))
        },
        max_header_list_size: 1024,
        want: want(FLAG_HEADERS_END_HEADERS, 193, ":method", "GET", ":path", "/", "trailer", trailer_decl),
    }, struct { name: string, w: (&Framer) -> unit, want: any, want_err_reason: string, max_header_list_size: uint32 } {
        name: "trailer_declaration_truncated",
        w: function(f: &Framer) {
            write(f, encode_header_raw_inner(t, ":method", "GET", ":path", "/", "trailer", trailer_decl))
        },
        max_header_list_size: 512,
        want: truncated(want(FLAG_HEADERS_END_HEADERS, 193, ":method", "GET", ":path", "/")),
    }]
    for (i, tt) in tests {
        let buf = &bytes::Buffer {}
        let mutable f = new_framer(buf, buf)
        f.read_meta_headers = hpack::new_decoder(INITIAL_HEADER_TABLE_SIZE_inner, nil)
        f.max_header_list_size = tt.max_header_list_size
        tt.w(f)
        let mutable name = tt.name
        if name == "" {
            name = fmt::sprintf("test index %d", i)
        }
        let mutable got: any = nil
        let mutable err: Error = nil
        (got, err) = f.read_frame()
        if err != nil {
            got = err
            {
                let (mutable se, ok) = try_as<StreamError>(err)
                if ok and se.cause != nil and se.cause.error() == tt.want_err_reason {
                    se.cause = nil
                    got = se
                }
            }
        }
        if not reflect::deep_equal(got, tt.want) {
            {
                let (mhg, ok) = try_as<&MetaHeadersFrame>(got)
                if ok {
                    {
                        let (mhw, ok) = try_as<&MetaHeadersFrame>(tt.want)
                        if ok {
                            let hg = mhg.headers_frame
                            let hw = mhw.headers_frame
                            if hg != nil and hw != nil and not reflect::deep_equal(*hg, *hw) {
                                t.common.errorf("%s: headers differ:\n got: %+v\nwant: %+v\n", name, *hg, *hw)
                            }
                        }
                    }
                }
            }
            let str = function(v: any) -> string {
                {
                    let (_, ok) = try_as<Error>(v)
                    if ok {
                        return fmt::sprintf("error %v", v)
                    } else {
                        return fmt::sprintf("value %#v", v)
                    }
                }
            }
            t.common.errorf("%s:\n got: %v\nwant: %s", name, str(got), str(tt.want))
        }
        if tt.want_err_reason != "" and tt.want_err_reason != fmt::sprint(f.err_detail) {
            t.common.errorf("%s: got error reason %q; want %q", name, f.err_detail, tt.want_err_reason)
        }
    }
}

export function test_set_reuse_frames(mutable t: &testing::T) {
    let (mutable fr, buf) = test_framer()
    fr.set_reuse_frames()
    let mutable first_df = read_and_verify_data_frame("ABC", 3, fr, buf, t)
    for _ in 0..<10 {
        let mutable df = read_and_verify_data_frame("XYZ", 3, fr, buf, t)
        if df != first_df {
            t.common.errorf("Expected Framer to return references to the same DataFrame. Have %v and %v", &df, &first_df)
        }
    }
    for _ in 0..<10 {
        let mutable df = read_and_verify_data_frame("", 0, fr, buf, t)
        if df != first_df {
            t.common.errorf("Expected Framer to return references to the same DataFrame. Have %v and %v", &df, &first_df)
        }
    }
    for _ in 0..<10 {
        let mutable df = read_and_verify_data_frame("HHH", 3, fr, buf, t)
        if df != first_df {
            t.common.errorf("Expected Framer to return references to the same DataFrame. Have %v and %v", &df, &first_df)
        }
    }
}

export function test_set_reuse_frames_more_than_once(mutable t: &testing::T) {
    let (mutable fr, buf) = test_framer()
    fr.set_reuse_frames()
    let mutable first_df = read_and_verify_data_frame("ABC", 3, fr, buf, t)
    fr.set_reuse_frames()
    for _ in 0..<10 {
        let mutable df = read_and_verify_data_frame("XYZ", 3, fr, buf, t)
        fr.set_reuse_frames()
        if df != first_df {
            t.common.errorf("Expected Framer to return references to the same DataFrame. Have %v and %v", &df, &first_df)
        }
    }
}

export function test_no_set_reuse_frames(mutable t: &testing::T) {
    let (fr, buf) = test_framer()
    const NUM_NEW_DATA_FRAMES = 10
    let mutable df_so_far = ([any])::with_length(NUM_NEW_DATA_FRAMES)
    for i in 0..<NUM_NEW_DATA_FRAMES {
        let df = read_and_verify_data_frame("XYZ", 3, fr, buf, t)
        for item in df_so_far {
            if df == item {
                t.common.errorf("Expected Framer to return new DataFrames since SetNoReuseFrames not set.")
            }
        }
        df_so_far[i] = df
    }
}

function read_and_verify_data_frame(data: string, length: byte, mutable fr: &Framer, mutable buf: &bytes::Buffer, mutable t: &testing::T) -> &DataFrame {
    let stream_id: uint32 = (1 << 24) + (2 << 16) + (3 << 8) + 4
    fr.write_data(stream_id, true, data as [byte])
    let want_enc = "\x00\x00" + (length as string) + "\x00\x01\x01\x02\x03\x04" + data
    if buf.string() != want_enc {
        t.common.errorf("encoded as %q; want %q", buf.bytes(), want_enc)
    }
    let (f, err) = fr.read_frame()
    if err != nil {
        t.common.fatal(err)
    }
    let (mutable df, ok) = try_as<&DataFrame>(f)
    if not ok {
        t.common.fatalf("got %T; want *DataFrame", f)
    }
    if not bytes::equal(df.data(), data as [byte]) {
        t.common.errorf("got %q; want %q", df.data(), data as [byte])
    }
    if f.header().flags & 1 == 0 {
        t.common.errorf("didn't see END_STREAM flag")
    }
    return df
}

function encode_header_raw_inner(t: testing::TB, mutable headers: [string]...) -> [byte] {
    let mutable buf = bytes::Buffer {}
    let mutable enc = hpack::new_encoder(&buf)
    while headers.length() > 0 {
        let k = headers[0]
        let v = headers[1]
        let err = enc.write_field(hpack::HeaderField { name: k, value: v })
        if err != nil {
            t.fatalf("HPACK encoding error for %q/%q: %v", k, v, err)
        }
        headers = headers[2..]
    }
    return buf.bytes()
}

export function test_settings_duplicates(mutable t: &testing::T) {
    let tests: [struct { settings: [Setting], want: boolean }] = [struct { settings: [Setting], want: boolean } { settings: nil, want: false }, struct { settings: [Setting], want: boolean } { settings: [Setting { id: 1 }], want: false }, struct { settings: [Setting], want: boolean } { settings: [Setting { id: 1 }, Setting { id: 2 }], want: false }, struct { settings: [Setting], want: boolean } { settings: [Setting { id: 1 }, Setting { id: 2 }], want: false }, struct { settings: [Setting], want: boolean } { settings: [Setting { id: 1 }, Setting { id: 2 }, Setting { id: 3 }], want: false }, struct { settings: [Setting], want: boolean } { settings: [Setting { id: 1 }, Setting { id: 2 }, Setting { id: 3 }], want: false }, struct { settings: [Setting], want: boolean } { settings: [Setting { id: 1 }, Setting { id: 2 }, Setting { id: 3 }, Setting { id: 4 }], want: false }, struct { settings: [Setting], want: boolean } { settings: [Setting { id: 1 }, Setting { id: 2 }, Setting { id: 3 }, Setting { id: 2 }], want: true }, struct { settings: [Setting], want: boolean } { settings: [Setting { id: 4 }, Setting { id: 2 }, Setting { id: 3 }, Setting { id: 4 }], want: true }, struct { settings: [Setting], want: boolean } { settings: [
        Setting { id: 1 }, Setting { id: 2 }, Setting { id: 3 }, Setting { id: 4 },
        Setting { id: 5 }, Setting { id: 6 }, Setting { id: 7 }, Setting { id: 8 },
        Setting { id: 9 }, Setting { id: 10 }, Setting { id: 11 }, Setting { id: 12 }
    ], want: false }, struct { settings: [Setting], want: boolean } { settings: [
        Setting { id: 1 }, Setting { id: 2 }, Setting { id: 3 }, Setting { id: 4 },
        Setting { id: 5 }, Setting { id: 6 }, Setting { id: 7 }, Setting { id: 8 },
        Setting { id: 9 }, Setting { id: 10 }, Setting { id: 11 }, Setting { id: 11 }
    ], want: true }]
    for (i, tt) in tests {
        let (mutable fr, _) = test_framer()
        fr.write_settings(tt.settings...)
        let (f, err) = fr.read_frame()
        if err != nil {
            t.common.fatalf("%d. ReadFrame: %v", i, err)
        }
        let mutable sf = assert_as<&SettingsFrame>(f)
        let got = sf.has_duplicates()
        if got != tt.want {
            t.common.errorf("%d. HasDuplicates = %v; want %v", i, got, tt.want)
        }
    }
}

export function test_type_frame_parser(mutable t: &testing::T) {
    if frame_names.length() != frame_parsers.length() {
        t.common.errorf("expected len(frameNames)=%d to equal len(frameParsers)=%d", frame_names.length(), frame_parsers.length())
    }
    let unknown_frame_type = (FRAME_PRIORITY_UPDATE + 1) as FrameType
    let unknown_parser = type_frame_parser(unknown_frame_type)
    let (frame, err) = unknown_parser(nil, FrameHeader {}, nil, nil)
    if err != nil {
        t.common.errorf("unknownParser() must not return an error: %v", err)
    }
    {
        let (_, is_unknown) = try_as<&UnknownFrame>(frame)
        if not is_unknown {
            t.common.errorf("expected UnknownFrame, got %T", frame)
        }
    }
}

export function test_read_frame_header_and_body(mutable t: &testing::T) {
    let (mutable fr, _) = test_framer()
    let stream_id: uint32 = 1
    let data = "ABC" as [byte]
    {
        let err = fr.write_data(stream_id, true, data)
        if err != nil {
            t.common.fatalf("WriteData(%d, true, %q) failed: %v", stream_id, data, err)
        }
    }
    let (fh, mutable err) = fr.read_frame_header()
    if err != nil {
        t.common.fatalf("ReadFrameHeader failed: %v", err)
    }
    let want_header = FrameHeader { type: FRAME_DATA, flags: FLAG_DATA_END_STREAM, length: 3, stream_id: 1, valid: true }
    if not fh.equal(want_header) {
        t.common.fatalf("ReadFrameHeader = %+v; want %+v", fh, want_header)
    }
    let mutable f: Frame = nil
    (f, err) = fr.read_frame_for_header(fh)
    if err != nil {
        t.common.fatalf("ReadFrameForHeader failed: %v", err)
    }
    if not fh.equal(f.header()) {
        t.common.fatalf("Frame.Header() = %+v; want %+v", f.header(), fh)
    }
    let (mutable df, ok) = try_as<&DataFrame>(f)
    if not ok {
        t.common.fatalf("got %T; want *DataFrame", f)
    }
    {
        let got = df.data()
        let want = data
        if not bytes::equal(got, want) {
            t.common.errorf("DataFrame.Data() = %q; want %q", got as string, want as string)
        }
    }
    {
        let got = df.stream_ended()
        let want = true
        if got != want {
            t.common.errorf("DataFrame.StreamEnded() = %v; want %v", got, want)
        }
    }
}

export function test_read_frame_header_frame_too_large(mutable t: &testing::T) {
    let (mutable fr, _) = test_framer()
    fr.set_max_read_frame_size(2)
    {
        let err = fr.write_data(1, true, "ABC" as [byte])
        if err != nil {
            t.common.fatalf("WriteData failed: %v", err)
        }
    }
    let (fh, err) = fr.read_frame_header()
    {
        let got_err = err
        let want_err = err_frame_too_large
        if got_err != want_err {
            t.common.fatalf("ReadFrameHeader returned error %v; want %v", got_err, want_err)
        }
    }
    if fh.stream_id != 1 {
        t.common.errorf("ReadFrameHeader = %v, %v; want StreamID 1", fh, err)
    }
}

export function test_read_frame_header_bad_frame_order(mutable t: &testing::T) {
    let (mutable fr, _) = test_framer()
    {
        let err = fr.write_headers(HeadersFrameParam { stream_id: 1, block_fragment: "foo" as [byte], end_headers: false })
        if err != nil {
            t.common.fatalf("WriteHeaders failed: %v", err)
        }
    }
    {
        let err = fr.write_continuation(2, true, "foo" as [byte])
        if err != nil {
            t.common.fatalf("WriteContinuation failed: %v", err)
        }
    }
    let (fh, mutable err) = fr.read_frame_header()
    if err != nil {
        t.common.fatalf("ReadFrameHeader failed: %v", err)
    }
    {
        (_, err) = fr.read_frame_for_header(fh)
        if err != nil {
            t.common.fatalf("ReadFrameForHeader failed: %v", err)
        }
    }
    {
        let (_, err) = fr.read_frame_header()
        if err != ERR_CODE_PROTOCOL as ConnectionError {
            t.common.fatalf("ReadFrameHeader returned error %v; want ConnectionError(ErrCodeProtocol)", err)
        }
    }
}

export function test_read_frame_for_header_unexpected_eof(mutable t: &testing::T) {
    let (mutable fr, mutable b) = test_framer()
    {
        let err = fr.write_data(1, true, "ABC" as [byte])
        if err != nil {
            t.common.fatalf("WriteData failed: %v", err)
        }
    }
    let (fh, mutable err) = fr.read_frame_header()
    if err != nil {
        t.common.fatalf("ReadFrameHeader failed: %v", err)
    }
    b.truncate(b.len() - 1)
    (_, err) = fr.read_frame_for_header(fh)
    if err != io::err_unexpected_eof {
        t.common.fatalf("ReadFrameForHeader with short body = %v; want io.ErrUnexpectedEOF", err)
    }
}

export function test_type_frame_parser_hole_panic(mutable t: &testing::T) {
    let (mutable fr, _) = test_framer()
    {
        let err = fr.write_raw_frame(0x0a as FrameType, 0, 1, nil)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let (f, err) = fr.read_frame()
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (_, ok) = try_as<&UnknownFrame>(f)
        if not ok {
            t.common.errorf("got %T; want *UnknownFrame", f)
        }
    }
}
