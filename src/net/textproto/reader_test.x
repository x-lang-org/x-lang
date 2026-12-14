// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/net/textproto/reader_test.go
module textproto

import bufio
import bytes
import io
import net
import reflect
import runtime
import slices
import strings
import sync
import testing

function reader(s: string) -> &Reader {
    return new_reader(bufio::new_reader(strings::new_reader(s)))
}

export function test_read_line(mutable t: &testing::T) {
    let mutable r = reader("line1\nline2\n")
    let (mutable s, mutable err) = r.read_line()
    if s != "line1" or err != nil {
        t.common.fatalf("Line 1: %s, %v", s, err)
    }
    (s, err) = r.read_line()
    if s != "line2" or err != nil {
        t.common.fatalf("Line 2: %s, %v", s, err)
    }
    (s, err) = r.read_line()
    if s != "" or err != io::eof {
        t.common.fatalf("EOF: %s, %v", s, err)
    }
}

export function test_read_line_long_line(mutable t: &testing::T) {
    let line = strings::repeat("12345", 10000)
    let mutable r = reader(line + "\r\n")
    let (s, err) = r.read_line()
    if err != nil {
        t.common.fatalf("Line 1: %v", err)
    }
    if s != line {
        t.common.fatalf("%v-byte line does not match expected %v-byte line", s.length(), line.length())
    }
}

export function test_read_continued_line(mutable t: &testing::T) {
    let mutable r = reader("line1\nline\n 2\nline3\n")
    let (mutable s, mutable err) = r.read_continued_line()
    if s != "line1" or err != nil {
        t.common.fatalf("Line 1: %s, %v", s, err)
    }
    (s, err) = r.read_continued_line()
    if s != "line 2" or err != nil {
        t.common.fatalf("Line 2: %s, %v", s, err)
    }
    (s, err) = r.read_continued_line()
    if s != "line3" or err != nil {
        t.common.fatalf("Line 3: %s, %v", s, err)
    }
    (s, err) = r.read_continued_line()
    if s != "" or err != io::eof {
        t.common.fatalf("EOF: %s, %v", s, err)
    }
}

export function test_read_code_line(mutable t: &testing::T) {
    let mutable r = reader("123 hi\n234 bye\n345 no way\n")
    let (mutable code, mutable msg, mutable err) = r.read_code_line(0)
    if code != 123 or msg != "hi" or err != nil {
        t.common.fatalf("Line 1: %d, %s, %v", code, msg, err)
    }
    (code, msg, err) = r.read_code_line(23)
    if code != 234 or msg != "bye" or err != nil {
        t.common.fatalf("Line 2: %d, %s, %v", code, msg, err)
    }
    (code, msg, err) = r.read_code_line(346)
    if code != 345 or msg != "no way" or err == nil {
        t.common.fatalf("Line 3: %d, %s, %v", code, msg, err)
    }
    {
        let (e, ok) = try_as<&ErrorValue>(err)
        if not ok or e.code != code or e.msg != msg {
            t.common.fatalf("Line 3: wrong error %v\n", err)
        }
    }
    (code, msg, err) = r.read_code_line(1)
    if code != 0 or msg != "" or err != io::eof {
        t.common.fatalf("EOF: %d, %s, %v", code, msg, err)
    }
}

export function test_read_dot_lines(mutable t: &testing::T) {
    let mutable r = reader("dotlines\r\n.foo\r\n..bar\n...baz\nquux\r\n\r\n.\r\nanother\n")
    let (mutable s, mutable err) = r.read_dot_lines()
    let mutable want = ["dotlines", "foo", ".bar", "..baz", "quux", ""]
    if not slices::equal(s, want) or err != nil {
        t.common.fatalf("ReadDotLines: %v, %v", s, err)
    }
    (s, err) = r.read_dot_lines()
    want = ["another"]
    if not slices::equal(s, want) or err != io::err_unexpected_eof {
        t.common.fatalf("ReadDotLines2: %v, %v", s, err)
    }
}

export function test_read_dot_bytes(mutable t: &testing::T) {
    let mutable r = reader("dotlines\r\n.foo\r\n..bar\n...baz\nquux\r\n\r\n.\r\nanot.her\r\n")
    let (mutable b, mutable err) = r.read_dot_bytes()
    let mutable want = "dotlines\nfoo\n.bar\n..baz\nquux\n\n" as [byte]
    if not slices::equal(b, want) or err != nil {
        t.common.fatalf("ReadDotBytes: %q, %v", b, err)
    }
    (b, err) = r.read_dot_bytes()
    want = "anot.her\n" as [byte]
    if not slices::equal(b, want) or err != io::err_unexpected_eof {
        t.common.fatalf("ReadDotBytes2: %q, %v", b, err)
    }
}

export function test_read_mime_header(mutable t: &testing::T) {
    let mutable r = reader("my-key: Value 1  \r\nLong-key: Even \n Longer Value\r\nmy-Key: Value 2\r\n\n")
    let (m, err) = r.read_mime_header()
    let want = { "My-Key": ["Value 1", "Value 2"], "Long-Key": ["Even Longer Value"] }
    if not reflect::deep_equal(m, want) or err != nil {
        t.common.fatalf("ReadMIMEHeader: %v, %v; want %v", m, err, want)
    }
}

export function test_read_mime_header_single(mutable t: &testing::T) {
    let mutable r = reader("Foo: bar\n\n")
    let (m, err) = r.read_mime_header()
    let want = { "Foo": ["bar"] }
    if not reflect::deep_equal(m, want) or err != nil {
        t.common.fatalf("ReadMIMEHeader: %v, %v; want %v", m, err, want)
    }
}

// test_reader_upcoming_header_keys is testing an internal function, but it's very
// difficult to test well via the external API.
export function test_reader_upcoming_header_keys(mutable t: &testing::T) {
    for test in [
        struct { input: string, want: integer } { input: "", want: 0 },
        struct { input: string, want: integer } { input: "A: v", want: 1 },
        struct { input: string, want: integer } { input: "A: v\r\nB: v\r\n", want: 2 },
        struct { input: string, want: integer } { input: "A: v\nB: v\n", want: 2 },
        struct { input: string, want: integer } { input: "A: v\r\n  continued\r\n  still continued\r\nB: v\r\n\r\n", want: 2 },
        struct { input: string, want: integer } { input: "A: v\r\n\r\nB: v\r\nC: v\r\n", want: 1 },
        struct { input: string, want: integer } { input: "A: v" + strings::repeat("\n", 1000), want: 1 }
    ] {
        let mutable r = reader(test.input)
        let got = r.upcoming_header_keys()
        if test.want != got {
            t.common.fatalf("upcomingHeaderKeys(%q): %v; want %v", test.input, got, test.want)
        }
    }
}

export function test_read_mime_header_no_key(mutable t: &testing::T) {
    let mutable r = reader(": bar\ntest-1: 1\n\n")
    let (m, err) = r.read_mime_header()
    let want = MIMEHeader::new()
    if not reflect::deep_equal(m, want) or err == nil {
        t.common.fatalf("ReadMIMEHeader: %v, %v; want %v", m, err, want)
    }
}

export function test_large_read_mime_header(mutable t: &testing::T) {
    let mutable data = ([byte])::with_length(16 * 1024)
    {
        let mutable i = 0
        while i < data.length() {
            data[i] = 'x'
            i += 1
        }
    }
    let sdata = data as string
    let mutable r = reader("Cookie: " + sdata + "\r\n\n")
    let (m, err) = r.read_mime_header()
    if err != nil {
        t.common.fatalf("ReadMIMEHeader: %v", err)
    }
    let cookie = m.get("Cookie")
    if cookie != sdata {
        t.common.fatalf("ReadMIMEHeader: %v bytes, want %v bytes", cookie.length(), sdata.length())
    }
}

// test_read_mime_header_non_compliant checks that we don't normalize headers
// with spaces before colons, and accept spaces in keys.
export function test_read_mime_header_non_compliant(mutable t: &testing::T) {
    let mutable r = reader("Foo: bar\r\n" + "Content-Language: en\r\n" + "SID : 0\r\n" + "Audio Mode : None\r\n" + "Privilege : 127\r\n\r\n")
    let (m, err) = r.read_mime_header()
    let want = {
        "Foo": ["bar"],
        "Content-Language": ["en"],
        "SID ": ["0"],
        "Audio Mode ": ["None"],
        "Privilege ": ["127"],
    }
    if not reflect::deep_equal(m, want) or err != nil {
        t.common.fatalf("ReadMIMEHeader =\n%v, %v; want:\n%v", m, err, want)
    }
}

export function test_read_mime_header_malformed(mutable t: &testing::T) {
    let inputs = [
        "No colon first line\r\nFoo: foo\r\n\r\n",
        " No colon first line with leading space\r\nFoo: foo\r\n\r\n",
        "\tNo colon first line with leading tab\r\nFoo: foo\r\n\r\n",
        " First: line with leading space\r\nFoo: foo\r\n\r\n",
        "\tFirst: line with leading tab\r\nFoo: foo\r\n\r\n",
        "Foo: foo\r\nNo colon second line\r\n\r\n", "Foo-\n\tBar: foo\r\n\r\n",
        "Foo-\r\n\tBar: foo\r\n\r\n", "Foo\r\n\t: foo\r\n\r\n", "Foo-\n\tBar",
        "Foo \tBar: foo\r\n\r\n", ": empty key\r\n\r\n"
    ]
    for input in inputs {
        let mutable r = reader(input)
        {
            let (m, err) = r.read_mime_header()
            if err == nil or err == io::eof {
                t.common.errorf("ReadMIMEHeader(%q) = %v, %v; want nil, err", input, m, err)
            }
        }
    }
}

export function test_read_mime_header_bytes(mutable t: &testing::T) {
    {
        let mutable i = 0
        while i <= 0xff {
            let s = "Foo" + (i as character as string) + "Bar: foo\r\n\r\n"
            let mutable r = reader(s)
            let mutable want_err = true
            when {
                i >= '0' and i <= '9' => {
                    want_err = false
                }
                i >= 'a' and i <= 'z' => {
                    want_err = false
                }
                i >= 'A' and i <= 'Z' => {
                    want_err = false
                }
                i == '!' or i == '#' or i == '$' or i == '%' or i == '&' or i == '\'' or i == '*' or i == '+' or i == '-' or i == '.' or i == '^' or i == '_' or i == '`' or i == '|' or i == '~' => {
                    want_err = false
                }
                i == ':' => {
                    want_err = false
                }
                i == ' ' => {
                    want_err = false
                }
            }
            let (m, err) = r.read_mime_header()
            if (err != nil) != want_err {
                t.common.errorf("ReadMIMEHeader(%q) = %v, %v; want error=%v", s, m, err, want_err)
            }
            i += 1
        }
    }
    {
        let mutable i = 0
        while i <= 0xff {
            let s = "Foo: foo" + (i as character as string) + "bar\r\n\r\n"
            let mutable r = reader(s)
            let mutable want_err = true
            when {
                i >= 0x21 and i <= 0x7e => {
                    want_err = false
                }
                i == ' ' => {
                    want_err = false
                }
                i == '\t' => {
                    want_err = false
                }
                i >= 0x80 and i <= 0xff => {
                    want_err = false
                }
            }
            let (m, err) = r.read_mime_header()
            if (err != nil) != want_err {
                t.common.errorf("ReadMIMEHeader(%q) = %v, %v; want error=%v", s, m, err, want_err)
            }
            i += 1
        }
    }
}

// Test that continued lines are properly trimmed. Issue 11204.
export function test_read_mime_header_trim_continued(mutable t: &testing::T) {
    let mutable r = reader("" + "a:\n" + " 0 \r\n" + "b:1 \t\r\n" + "c: 2\r\n" + " 3\t\n" + "  \t 4  \r\n\n")
    let (m, err) = r.read_mime_header()
    if err != nil {
        t.common.fatal(err)
    }
    let want = { "A": ["0"], "B": ["1"], "C": ["2 3 4"] }
    if not reflect::deep_equal(m, want) {
        t.common.fatalf("ReadMIMEHeader mismatch.\n got: %q\nwant: %q", m, want)
    }
}

// Test that reading a header doesn't overallocate. Issue 58975.
export function test_read_mime_header_allocations(mutable t: &testing::T) {
    let mutable total_alloc: uint64 = 0
    const COUNT = 200
    {
        let mutable i = 0
        while i < COUNT {
            let mutable r = reader("A: b\r\n\r\n" + strings::repeat("\n", 4096))
            let mutable m1 = runtime::MemStats {}
            let mutable m2 = runtime::MemStats {}
            runtime::read_mem_stats(&m1)
            let (_, err) = r.read_mime_header()
            if err != nil {
                t.common.fatalf("ReadMIMEHeader: %v", err)
            }
            runtime::read_mem_stats(&m2)
            total_alloc += m2.total_alloc - m1.total_alloc
            i += 1
        }
    }
    {
        let got = total_alloc / COUNT
        let want = 32768 as uint64
        if got > want {
            t.common.fatalf("ReadMIMEHeader allocated %v bytes, want < %v", got, want)
        }
    }
}

struct TestReader {
    read_field: ([byte]) -> (integer, Error),
}

export function (r: TestReader).read(p: [byte]) -> (integer, Error) {
    return r.read_field(p)
}

export function test_read_mime_header_short_limit_long_line(mutable t: &testing::T) {
    let r = new_reader(bufio::new_reader(io::multi_reader(strings::new_reader("K:"), TestReader { read_field: function(mutable p: [byte]) -> (integer, Error) {
        for i in 0..<p.length() {
            p[i] = ' '
        }
        return (p.length(), nil)
    } })))
    let (_, err) = read_mime_header(r, 1, 1)
    if err != err_message_too_large {
        t.common.fatalf("readMIMEHeader = %v, want errMessageTooLarge", err)
    }
}

struct ReadResponseTest {
    in: string,
    in_code: integer,
    want_code: integer,
    want_msg: string,
}

let read_response_tests: [ReadResponseTest] = [ReadResponseTest {
    in: "230-Anonymous access granted, restrictions apply\n" + "Read the file README.txt,\n" + "230  please",
    in_code: 23,
    want_code: 230,
    want_msg: "Anonymous access granted, restrictions apply\nRead the file README.txt,\n please",
}, ReadResponseTest {
    in: "230 Anonymous access granted, restrictions apply\n",
    in_code: 23,
    want_code: 230,
    want_msg: "Anonymous access granted, restrictions apply",
}, ReadResponseTest { in: "400-A\n400-B\n400 C", in_code: 4, want_code: 400, want_msg: "A\nB\nC" }, ReadResponseTest { in: "400-A\r\n400-B\r\n400 C\r\n", in_code: 4, want_code: 400, want_msg: "A\nB\nC" }]

// See https://www.ietf.org/rfc/rfc959.txt page 36.
export function test_rfc959_lines(mutable t: &testing::T) {
    for (i, tt) in read_response_tests {
        let mutable r = reader(tt.in + "\nFOLLOWING DATA")
        let (code, msg, err) = r.read_response(tt.in_code)
        if err != nil {
            t.common.errorf("#%d: ReadResponse: %v", i, err)
            continue
        }
        if code != tt.want_code {
            t.common.errorf("#%d: code=%d, want %d", i, code, tt.want_code)
        }
        if msg != tt.want_msg {
            t.common.errorf("#%d: msg=%q, want %q", i, msg, tt.want_msg)
        }
    }
}

// Test that multi-line errors are appropriately and fully read. Issue 10230.
export function test_read_multi_line_error(mutable t: &testing::T) {
    let mutable r = reader("550-5.1.1 The email account that you tried to reach does not exist. Please try\n" + "550-5.1.1 double-checking the recipient's email address for typos or\n" + "550-5.1.1 unnecessary spaces. Learn more at\n" + "Unexpected but legal text!\n" + "550 5.1.1 https://support.google.com/mail/answer/6596 h20si25154304pfd.166 - gsmtp\n")
    let want_msg = "5.1.1 The email account that you tried to reach does not exist. Please try\n" + "5.1.1 double-checking the recipient's email address for typos or\n" + "5.1.1 unnecessary spaces. Learn more at\n" + "Unexpected but legal text!\n" + "5.1.1 https://support.google.com/mail/answer/6596 h20si25154304pfd.166 - gsmtp"
    let want_error = "550 \"5.1.1 The email account that you tried to reach does not exist. Please try\\n5.1.1 double-checking the recipient's email address for typos or\\n5.1.1 unnecessary spaces. Learn more at\\nUnexpected but legal text!\\n5.1.1 https://support.google.com/mail/answer/6596 h20si25154304pfd.166 - gsmtp\""
    let (code, msg, err) = r.read_response(250)
    if err == nil {
        t.common.errorf("ReadResponse: no error, want error")
    }
    if code != 550 {
        t.common.errorf("ReadResponse: code=%d, want %d", code, 550)
    }
    if msg != want_msg {
        t.common.errorf("ReadResponse: msg=%q, want %q", msg, want_msg)
    }
    if err != nil and err.error() != want_error {
        t.common.errorf("ReadResponse: error=%q, want %q", err.error(), want_error)
    }
}

export function test_common_headers(mutable t: &testing::T) {
    common_header_once.do(init_common_header)
    for h in common_header.keys() {
        if h != canonical_mime_header_key(h) {
            t.common.errorf("Non-canonical header %q in commonHeader", h)
        }
    }
    let b = "content-Length" as [byte]
    let want = "Content-Length"
    let n = testing::allocs_per_run(200, function() {
        {
            let (x, _) = canonical_mime_header_key_inner(b)
            if x != want {
                t.common.fatalf("canonicalMIMEHeaderKey(%q) = %q; want %q", b, x, want)
            }
        }
    })
    if n > 0 {
        t.common.errorf("canonicalMIMEHeaderKey allocs = %v; want 0", n)
    }
}

export function test_issue46363(mutable t: &testing::T) {
    common_header_once = sync::Once {}
    common_header = nil
    let (r, w) = net::pipe()
    concurrently { function() {
        new_conn(r).reader.read_mime_header()
    }() }
    w.write("A: 1\r\nB: 2\r\nC: 3\r\n\r\n" as [byte])
    canonical_mime_header_key("a")
    if common_header == nil {
        t.common.fatal("CanonicalMIMEHeaderKey should initialize commonHeader")
    }
}

let client_headers = strings::replace("Host: golang.org\nConnection: keep-alive\nCache-Control: max-age=0\nAccept: application/xml,application/xhtml+xml,text/html;q=0.9,text/plain;q=0.8,image/png,*/*;q=0.5\nUser-Agent: Mozilla/5.0 (X11; U; Linux x86_64; en-US) AppleWebKit/534.3 (KHTML, like Gecko) Chrome/6.0.472.63 Safari/534.3\nAccept-Encoding: gzip,deflate,sdch\nAccept-Language: en-US,en;q=0.8,fr-CH;q=0.6\nAccept-Charset: ISO-8859-1,utf-8;q=0.7,*;q=0.3\nCOOKIE: __utma=000000000.0000000000.0000000000.0000000000.0000000000.00; __utmb=000000000.0.00.0000000000; __utmc=000000000; __utmz=000000000.0000000000.00.0.utmcsr=code.google.com|utmccn=(referral)|utmcmd=referral|utmcct=/p/go/issues/detail\nNon-Interned: test\n\n", "\n", "\r\n", -1)

let server_headers = strings::replace("Content-Type: text/html; charset=utf-8\nContent-Encoding: gzip\nDate: Thu, 27 Sep 2012 09:03:33 GMT\nServer: Google Frontend\nCache-Control: private\nContent-Length: 2298\nVIA: 1.1 proxy.example.com:80 (XXX/n.n.n-nnn)\nConnection: Close\nNon-Interned: test\n\n", "\n", "\r\n", -1)

export function benchmark_read_mime_header(mutable b: &testing::B) {
    b.report_allocs()
    for set in [struct { name: string, headers: string } { name: "client_headers", headers: client_headers }, struct { name: string, headers: string } { name: "server_headers", headers: server_headers }] {
        b.run(set.name, function(mutable b: &testing::B) {
            let mutable buf = bytes::Buffer {}
            let br = bufio::new_reader(&buf)
            let mutable r = new_reader(br)
            {
                let mutable i = 0
                while i < b.n {
                    buf.write_string(set.headers)
                    {
                        let (_, err) = r.read_mime_header()
                        if err != nil {
                            b.common.fatal(err)
                        }
                    }
                    i += 1
                }
            }
        })
    }
}

export function benchmark_uncommon(mutable b: &testing::B) {
    b.report_allocs()
    let mutable buf = bytes::Buffer {}
    let br = bufio::new_reader(&buf)
    let mutable r = new_reader(br)
    {
        let mutable i = 0
        while i < b.n {
            buf.write_string("uncommon-header-for-benchmark: foo\r\n\r\n")
            let (h, err) = r.read_mime_header()
            if err != nil {
                b.common.fatal(err)
            }
            {
                let (_, ok) = h["Uncommon-Header-For-Benchmark"]
                if not ok {
                    b.common.fatal("Missing result header.")
                }
            }
            i += 1
        }
    }
}
