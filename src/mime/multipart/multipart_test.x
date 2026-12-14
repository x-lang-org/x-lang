// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/multipart/multipart_test.go
module multipart

import bytes
import encoding.json
import fmt
import io
import net.textproto
import os
import reflect
import strings
import testing

export function test_boundary_line(mutable t: &testing::T) {
    let mutable mr = new_reader(strings::new_reader(""), "myBoundary")
    if not mr.is_boundary_delimiter_line("--myBoundary\r\n" as [byte]) {
        t.common.error("expected")
    }
    if not mr.is_boundary_delimiter_line("--myBoundary \r\n" as [byte]) {
        t.common.error("expected")
    }
    if not mr.is_boundary_delimiter_line("--myBoundary \n" as [byte]) {
        t.common.error("expected")
    }
    if mr.is_boundary_delimiter_line("--myBoundary bogus \n" as [byte]) {
        t.common.error("expected fail")
    }
    if mr.is_boundary_delimiter_line("--myBoundary bogus--" as [byte]) {
        t.common.error("expected fail")
    }
}

function escape_string(v: string) -> string {
    let (bytes, _) = json::marshal(v)
    return bytes as string
}

function expect_eq(mutable t: &testing::T, expected: string, actual: string, what: string) {
    if expected == actual {
        return
    }
    t.common.errorf("Unexpected value for %s; got %s (len %d) but expected: %s (len %d)", what, escape_string(actual), actual.length(), escape_string(expected), expected.length())
}

export function test_name_accessors(mutable t: &testing::T) {
    let tests: [[string; 3]; 17] = [
        ["form-data; name=\"foo\"", "foo", ""], [" form-data ; name=foo", "foo", ""],
        ["FORM-DATA;name=\"foo\"", "foo", ""], [" FORM-DATA ; name=\"foo\"", "foo", ""],
        [" FORM-DATA ; name=\"foo\"", "foo", ""], [" FORM-DATA ; name=foo", "foo", ""],
        [" FORM-DATA ; filename=\"foo.txt\"; name=foo; baz=quux", "foo", "foo.txt"],
        [" not-form-data ; filename=\"bar.txt\"; name=foo; baz=quux", "", "bar.txt"],
        [" form-data ; name=\"foo\"; filename*=UTF-8''bar-%c3%a4.txt", "foo", "bar-ä.txt"],
        [" form-data ; name=\"foo\"; filename=\"fallback.txt\"; filename*=UTF-8''bar-%c3%a4.txt", "foo", "bar-ä.txt"],
        [" form-data ; name=\"foo\"; filename=\"fallback.txt\"; filename*=ISO-8859-1''bar.txt", "foo", "fallback.txt"],
        [" form-data ; name=\"foo\"; filename*0=\"bar\"; filename*1=\".txt\"", "foo", ""],
        [" form-data ; name=\"foo\"; name=\"bar\"", "", ""],
        [" form-data ; name=\"foo\"; name=\"foo\"", "foo", ""],
        [" attachment ; filename*=UTF-8''foo-%c3%a4.txt", "", "foo-ä.txt"],
        [" attachment ; filename*0=\"foo\"; filename*1=\".txt\"", "", ""],
        [" form-data ; filename=\"foo.txt\"; bogus", "", ""]
    ]
    for (i, test) in tests {
        let mutable p = &Part { header: ({string: [string]})::new() }
        p.header.set("Content-Disposition", test[0])
        {
            let g = p.form_name()
            let e = test[1]
            if g != e {
                t.common.errorf("test %d: FormName() = %q; want %q", i, g, e)
            }
        }
        {
            let g = p.file_name()
            let e = test[2]
            if g != e {
                t.common.errorf("test %d: FileName() = %q; want %q", i, g, e)
            }
        }
    }
}

let long_line = strings::repeat("\n\n\r\r\r\n\r\000", (1 << 20) / 8)

function test_multipart_body(sep: string) -> string {
    let mutable test_body = "\nThis is a multi-part message.  This line is ignored.\n--MyBoundary\nHeader1: value1\nHEADER2: value2\nfoo-bar: baz\n\nMy value\nThe end.\n--MyBoundary\nname: bigsection\n\n[longline]\n--MyBoundary\nHeader1: value1b\nHEADER2: value2b\nfoo-bar: bazb\n\nLine 1\nLine 2\nLine 3 ends in a newline, but just one.\n\n--MyBoundary\n\nnever read data\n--MyBoundary--\n\n\nuseless trailer\n"
    test_body = strings::replace_all(test_body, "\n", sep)
    return strings::replace(test_body, "[longline]", long_line, 1)
}

export function test_multipart(t: &testing::T) {
    let body_reader = strings::new_reader(test_multipart_body("\r\n"))
    test_multipart_inner(t, body_reader, false)
}

export function test_multipart_only_newlines(t: &testing::T) {
    let body_reader = strings::new_reader(test_multipart_body("\n"))
    test_multipart_inner(t, body_reader, true)
}

export function test_multipart_slow_input(t: &testing::T) {
    let body_reader = strings::new_reader(test_multipart_body("\r\n"))
    test_multipart_inner(t, &SlowReader { r: body_reader }, false)
}

function test_multipart_inner(mutable t: &testing::T, r: io::Reader, only_newlines: boolean) {
    t.parallel()
    let mutable reader = new_reader(r, "MyBoundary")
    let mutable buf = &strings::Builder {}
    let (mutable part, mutable err) = reader.next_part()
    if part == nil or err != nil {
        t.common.error("Expected part1")
        return
    }
    {
        let x = part.header.get("Header1")
        if x != "value1" {
            t.common.errorf("part.Header.Get(%q) = %q, want %q", "Header1", x, "value1")
        }
    }
    {
        let x = part.header.get("foo-bar")
        if x != "baz" {
            t.common.errorf("part.Header.Get(%q) = %q, want %q", "foo-bar", x, "baz")
        }
    }
    {
        let x = part.header.get("Foo-Bar")
        if x != "baz" {
            t.common.errorf("part.Header.Get(%q) = %q, want %q", "Foo-Bar", x, "baz")
        }
    }
    buf.reset()
    {
        let (_, err) = io::copy(buf, part)
        if err != nil {
            t.common.errorf("part 1 copy: %v", err)
        }
    }
    let adjust_newlines = function(s: string) -> string {
        if only_newlines {
            return strings::replace_all(s, "\r\n", "\n")
        }
        return s
    }
    expect_eq(t, adjust_newlines("My value\r\nThe end."), buf.string(), "Value of first part")
    (part, err) = reader.next_part()
    if err != nil {
        t.common.fatalf("Expected part2; got: %v", err)
        return
    }
    {
        let e = "bigsection"
        let g = part.header.get("name")
        if e != g {
            t.common.errorf("part2's name header: expected %q, got %q", e, g)
        }
    }
    buf.reset()
    {
        let (_, err) = io::copy(buf, part)
        if err != nil {
            t.common.errorf("part 2 copy: %v", err)
        }
    }
    let s = buf.string()
    if s.length() != long_line.length() {
        t.common.errorf("part2 body expected long line of length %d; got length %d", long_line.length(), s.length())
    }
    if s != long_line {
        t.common.errorf("part2 long body didn't match")
    }
    (part, err) = reader.next_part()
    if part == nil or err != nil {
        t.common.error("Expected part3")
        return
    }
    if part.header.get("foo-bar") != "bazb" {
        t.common.error("Expected foo-bar: bazb")
    }
    buf.reset()
    {
        let (_, err) = io::copy(buf, part)
        if err != nil {
            t.common.errorf("part 3 copy: %v", err)
        }
    }
    expect_eq(t, adjust_newlines("Line 1\r\nLine 2\r\nLine 3 ends in a newline, but just one.\r\n"), buf.string(), "body of part 3")
    (part, err) = reader.next_part()
    if part == nil or err != nil {
        t.common.error("Expected part 4 without errors")
        return
    }
    (part, err) = reader.next_part()
    if part != nil {
        t.common.error("Didn't expect a fifth part.")
    }
    if err != io::eof {
        t.common.errorf("On fifth part expected io.EOF; got %v", err)
    }
}

export function test_various_text_line_endings(mutable t: &testing::T) {
    let tests: [string; 7] = [
        "Foo\nBar", "Foo\nBar\n", "Foo\r\nBar", "Foo\r\nBar\r\n", "Foo\rBar", "Foo\rBar\r",
        "\x00\x01\x02\x09\x0a\x0b\x0c\x0d\x0e\x0f\x10"
    ]
    for (test_num, expected_body) in tests {
        let body = "--BOUNDARY\r\n" + "Content-Disposition: form-data; name=\"value\"\r\n" + "\r\n" + expected_body + "\r\n--BOUNDARY--\r\n"
        let body_reader = strings::new_reader(body)
        let mutable reader = new_reader(body_reader, "BOUNDARY")
        let mutable buf = &bytes::Buffer {}
        let (mutable part, mutable err) = reader.next_part()
        if part == nil {
            t.common.errorf("Expected a body part on text %d", test_num)
            continue
        }
        if err != nil {
            t.common.errorf("Unexpected error on text %d: %v", test_num, err)
            continue
        }
        let mutable written: int64 = 0
        (written, err) = io::copy(buf, part)
        expect_eq(t, expected_body, buf.string(), fmt::sprintf("test %d", test_num))
        if err != nil {
            t.common.errorf("Error copying multipart; bytes=%v, error=%v", written, err)
        }
        (part, err) = reader.next_part()
        if part != nil {
            t.common.errorf("Unexpected part in test %d", test_num)
        }
        if err != io::eof {
            t.common.errorf("On test %d expected io.EOF; got %v", test_num, err)
        }
    }
}

struct MaliciousReader {
    t: &testing::T,
    n: integer,
}

const MAX_READ_THRESHOLD = 1 << 20

export function (mutable mr: &MaliciousReader).read(b: [byte]) -> (integer, Error) {
    mr.n += b.length()
    if mr.n >= MAX_READ_THRESHOLD {
        mr.t.common.fatal("too much was read")
        return (0, io::eof)
    }
    return (b.length(), nil)
}

export function test_line_limit(mutable t: &testing::T) {
    let mr = &MaliciousReader { t: t }
    let mutable r = new_reader(mr, "fooBoundary")
    let (part, err) = r.next_part()
    if part != nil {
        t.common.errorf("unexpected part read")
    }
    if err == nil {
        t.common.errorf("expected an error")
    }
    if mr.n >= MAX_READ_THRESHOLD {
        t.common.errorf("expected to read < %d bytes; read %d", MAX_READ_THRESHOLD, mr.n)
    }
}

export function test_multipart_truncated(mutable t: &testing::T) {
    for body in ["\nThis is a multi-part message.  This line is ignored.\n--MyBoundary\nfoo-bar: baz\n\nOh no, premature EOF!\n", "\nThis is a multi-part message.  This line is ignored.\n--MyBoundary\nfoo-bar: baz\n\nOh no, premature EOF!\n--MyBoundary-"] {
        body = strings::replace_all(body, "\n", "\r\n")
        let body_reader = strings::new_reader(body)
        let mutable r = new_reader(body_reader, "MyBoundary")
        let (part, mutable err) = r.next_part()
        if err != nil {
            t.common.fatalf("didn't get a part")
        }
        (_, err) = io::copy(io::discard, part)
        if err != io::err_unexpected_eof {
            t.common.fatalf("expected error io.ErrUnexpectedEOF; got %v", err)
        }
    }
}

struct SlowReader {
    r: io::Reader,
}

export function (s: &SlowReader).read(p: [byte]) -> (integer, Error) {
    if p.length() == 0 {
        return s.r.read(p)
    }
    return s.r.read(p[..<1])
}

struct SentinelReader {
    done: Channel<struct {}>,
}

export function (mutable s: &SentinelReader).read(_: [byte]) -> (integer, Error) {
    if s.done != nil {
        s.done.close()
        s.done = nil
    }
    return (0, io::eof)
}

// test_multipart_stream_readahead tests that PartReader does not block
// on reading past the end of a part, ensuring that it can be used on
// a stream like multipart/x-mixed-replace. See golang.org/issue/15431
export function test_multipart_stream_readahead(mutable t: &testing::T) {
    let test_body1 = "\nThis is a multi-part message.  This line is ignored.\n--MyBoundary\nfoo-bar: baz\n\nBody\n--MyBoundary\n"
    let test_body2 = "foo-bar: bop\n\nBody 2\n--MyBoundary--\n"
    let done1 = Channel<struct {}>::new()
    let mutable reader = new_reader(io::multi_reader(strings::new_reader(test_body1), &SentinelReader { done: done1 }, strings::new_reader(test_body2)), "MyBoundary")
    let mutable i: integer = 0
    let read_part = function(hdr: textproto::MIMEHeader, body: string) {
        let (part, mutable err) = reader.next_part()
        if part == nil or err != nil {
            t.common.fatalf("Part %d: NextPart failed: %v", i, err)
        }
        if not reflect::deep_equal(part.header, hdr) {
            t.common.errorf("Part %d: part.Header = %v, want %v", i, part.header, hdr)
        }
        let mutable data: [byte] = nil
        (data, err) = io::read_all(part)
        expect_eq(t, body, data as string, fmt::sprintf("Part %d body", i))
        if err != nil {
            t.common.fatalf("Part %d: ReadAll failed: %v", i, err)
        }
        i += 1
    }
    read_part({ "Foo-Bar": ["baz"] }, "Body")
    wait race {
        done1.receive() => {
            t.common.errorf("Reader read past second boundary")
        }
        _ => {
        }
    }
    read_part({ "Foo-Bar": ["bop"] }, "Body 2")
}

export function test_line_continuation(mutable t: &testing::T) {
    let test_body = "\n--Apple-Mail-2-292336769\nContent-Transfer-Encoding: 7bit\nContent-Type: text/plain;\n\tcharset=US-ASCII;\n\tdelsp=yes;\n\tformat=flowed\n\nI'm finding the same thing happening on my system (10.4.1).\n\n\n--Apple-Mail-2-292336769\nContent-Transfer-Encoding: quoted-printable\nContent-Type: text/html;\n\tcharset=ISO-8859-1\n\n<HTML><BODY>I'm finding the same thing =\nhappening on my system (10.4.1).=A0 But I built it with XCode =\n2.0.</BODY></=\nHTML>=\n\r\n--Apple-Mail-2-292336769--\n"
    let mutable r = new_reader(strings::new_reader(test_body), "Apple-Mail-2-292336769")
    {
        let mutable i = 0
        while i < 2 {
            let (part, mutable err) = r.next_part()
            if err != nil {
                t.common.fatalf("didn't get a part")
            }
            let mutable buf = strings::Builder {}
            let mutable n: int64 = 0
            (n, err) = io::copy(&buf, part)
            if err != nil {
                t.common.errorf("error reading part: %v\nread so far: %q", err, buf.string())
            }
            if n <= 0 {
                t.common.errorf("read %d bytes; expected >0", n)
            }
            i += 1
        }
    }
}

export function test_quoted_printable_encoding(mutable t: &testing::T) {
    for cte in ["quoted-printable", "Quoted-PRINTABLE"] {
        t.run(cte, function(t: &testing::T) {
            test_quoted_printable_encoding_inner(t, cte)
        })
    }
}

function test_quoted_printable_encoding_inner(mutable t: &testing::T, cte: string) {
    let body = "--0016e68ee29c5d515f04cedf6733\r\nContent-Type: text/plain; charset=ISO-8859-1\r\nContent-Disposition: form-data; name=text\r\nContent-Transfer-Encoding: " + cte + "\r\n\r\nwords words words words words words words words words words words words wor=\r\nds words words words words words words words words words words words words =\r\nwords words words words words words words words words words words words wor=\r\nds words words words words words words words words words words words words =\r\nwords words words words words words words words words\r\n--0016e68ee29c5d515f04cedf6733\r\nContent-Type: text/plain; charset=ISO-8859-1\r\nContent-Disposition: form-data; name=submit\r\n\r\nSubmit\r\n--0016e68ee29c5d515f04cedf6733--"
    let mutable r = new_reader(strings::new_reader(body), "0016e68ee29c5d515f04cedf6733")
    let (part, mutable err) = r.next_part()
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (te, ok) = part.header["Content-Transfer-Encoding"]
        if ok {
            t.common.errorf("unexpected Content-Transfer-Encoding of %q", te)
        }
    }
    let mutable buf = strings::Builder {}
    (_, err) = io::copy(&buf, part)
    if err != nil {
        t.common.error(err)
    }
    let got = buf.string()
    let want = "words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words words"
    if got != want {
        t.common.errorf("wrong part value:\n got: %q\nwant: %q", got, want)
    }
}

export function test_raw_part(mutable t: &testing::T) {
    let body = strings::replace("--0016e68ee29c5d515f04cedf6733\nContent-Type: text/plain; charset=\"utf-8\"\nContent-Transfer-Encoding: quoted-printable\n\n<div dir=3D\"ltr\">Hello World.</div>\n--0016e68ee29c5d515f04cedf6733\nContent-Type: text/plain; charset=\"utf-8\"\nContent-Transfer-Encoding: quoted-printable\n\n<div dir=3D\"ltr\">Hello World.</div>\n--0016e68ee29c5d515f04cedf6733--", "\n", "\r\n", -1)
    let mutable r = new_reader(strings::new_reader(body), "0016e68ee29c5d515f04cedf6733")
    let (mutable part, mutable err) = r.next_raw_part()
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (_, ok) = part.header["Content-Transfer-Encoding"]
        if not ok {
            t.common.errorf("missing Content-Transfer-Encoding")
        }
    }
    let mutable buf = strings::Builder {}
    (_, err) = io::copy(&buf, part)
    if err != nil {
        t.common.error(err)
    }
    let mutable got = buf.string()
    let mutable want = "<div dir=3D\"ltr\">Hello World.</div>"
    if got != want {
        t.common.errorf("wrong part value:\n got: %q\nwant: %q", got, want)
    }
    (part, err) = r.next_part()
    if err != nil {
        t.common.fatal(err)
    }
    {
        let (te, ok) = part.header["Content-Transfer-Encoding"]
        if ok {
            t.common.errorf("unexpected Content-Transfer-Encoding of %q", te)
        }
    }
    buf.reset()
    (_, err) = io::copy(&buf, part)
    if err != nil {
        t.common.error(err)
    }
    got = buf.string()
    want = "<div dir=\"ltr\">Hello World.</div>"
    if got != want {
        t.common.errorf("wrong part value:\n got: %q\nwant: %q", got, want)
    }
}

// Test parsing an image attachment from gmail, which previously failed.
export function test_nested(mutable t: &testing::T) {
    let (mutable f, mutable err) = os::open("testdata/nested-mime")
    if err != nil {
        t.common.fatal(err)
    }
    defer f.close()
    let mutable mr = new_reader(f, "e89a8ff1c1e83553e304be640612")
    let mutable p: &Part = nil
    (p, err) = mr.next_part()
    if err != nil {
        t.common.fatalf("error reading first section (alternative): %v", err)
    }
    let mutable mr2 = new_reader(p, "e89a8ff1c1e83553e004be640610")
    (p, err) = mr2.next_part()
    if err != nil {
        t.common.fatalf("reading text/plain part: %v", err)
    }
    {
        let (b, err) = io::read_all(p)
        if b as string != "*body*\r\n" or err != nil {
            t.common.fatalf("reading text/plain part: got %q, %v", b, err)
        }
    }
    (p, err) = mr2.next_part()
    if err != nil {
        t.common.fatalf("reading text/html part: %v", err)
    }
    {
        let (b, err) = io::read_all(p)
        if b as string != "<b>body</b>\r\n" or err != nil {
            t.common.fatalf("reading text/html part: got %q, %v", b, err)
        }
    }
    (p, err) = mr2.next_part()
    if err != io::eof {
        t.common.fatalf("final inner NextPart = %v; want io.EOF", err)
    }
    (_, err) = mr.next_part()
    if err != nil {
        t.common.fatalf("error reading the image attachment at the end: %v", err)
    }
    (_, err) = mr.next_part()
    if err != io::eof {
        t.common.fatalf("final outer NextPart = %v; want io.EOF", err)
    }
}

struct HeaderBody {
    header: textproto::MIMEHeader,
    body: string,
}

function form_data(key: string, value: string) -> HeaderBody {
    return HeaderBody { header: { "Content-Type": ["text/plain; charset=ISO-8859-1"], "Content-Disposition": ["form-data; name=" + key] }, body: value }
}

struct ParseTest {
    name: string,
    in: string,
    sep: string,
    want: [HeaderBody],
}

let parse_tests: [ParseTest] = [ParseTest {
    name: "App Engine post",
    sep: "00151757727e9583fd04bfbca4c6",
    in: "--00151757727e9583fd04bfbca4c6\r\nContent-Type: text/plain; charset=ISO-8859-1\r\nContent-Disposition: form-data; name=otherEmpty1\r\n\r\n--00151757727e9583fd04bfbca4c6\r\nContent-Type: text/plain; charset=ISO-8859-1\r\nContent-Disposition: form-data; name=otherFoo1\r\n\r\nfoo\r\n--00151757727e9583fd04bfbca4c6\r\nContent-Type: text/plain; charset=ISO-8859-1\r\nContent-Disposition: form-data; name=otherFoo2\r\n\r\nfoo\r\n--00151757727e9583fd04bfbca4c6\r\nContent-Type: text/plain; charset=ISO-8859-1\r\nContent-Disposition: form-data; name=otherEmpty2\r\n\r\n--00151757727e9583fd04bfbca4c6\r\nContent-Type: text/plain; charset=ISO-8859-1\r\nContent-Disposition: form-data; name=otherRepeatFoo\r\n\r\nfoo\r\n--00151757727e9583fd04bfbca4c6\r\nContent-Type: text/plain; charset=ISO-8859-1\r\nContent-Disposition: form-data; name=otherRepeatFoo\r\n\r\nfoo\r\n--00151757727e9583fd04bfbca4c6\r\nContent-Type: text/plain; charset=ISO-8859-1\r\nContent-Disposition: form-data; name=otherRepeatEmpty\r\n\r\n--00151757727e9583fd04bfbca4c6\r\nContent-Type: text/plain; charset=ISO-8859-1\r\nContent-Disposition: form-data; name=otherRepeatEmpty\r\n\r\n--00151757727e9583fd04bfbca4c6\r\nContent-Type: text/plain; charset=ISO-8859-1\r\nContent-Disposition: form-data; name=submit\r\n\r\nSubmit\r\n--00151757727e9583fd04bfbca4c6\r\nContent-Type: message/external-body; charset=ISO-8859-1; blob-key=AHAZQqG84qllx7HUqO_oou5EvdYQNS3Mbbkb0RjjBoM_Kc1UqEN2ygDxWiyCPulIhpHRPx-VbpB6RX4MrsqhWAi_ZxJ48O9P2cTIACbvATHvg7IgbvZytyGMpL7xO1tlIvgwcM47JNfv_tGhy1XwyEUO8oldjPqg5Q\r\nContent-Disposition: form-data; name=file; filename=\"fall.png\"\r\n\r\nContent-Type: image/png\r\nContent-Length: 232303\r\nX-AppEngine-Upload-Creation: 2012-05-10 23:14:02.715173\r\nContent-MD5: MzRjODU1ZDZhZGU1NmRlOWEwZmMwMDdlODBmZTA0NzA=\r\nContent-Disposition: form-data; name=file; filename=\"fall.png\"\r\n\r\n\r\n--00151757727e9583fd04bfbca4c6--",
    want: [
        form_data("otherEmpty1", ""), form_data("otherFoo1", "foo"), form_data("otherFoo2", "foo"),
        form_data("otherEmpty2", ""), form_data("otherRepeatFoo", "foo"),
        form_data("otherRepeatFoo", "foo"), form_data("otherRepeatEmpty", ""),
        form_data("otherRepeatEmpty", ""), form_data("submit", "Submit"),
        HeaderBody { header: { "Content-Type": ["message/external-body; charset=ISO-8859-1; blob-key=AHAZQqG84qllx7HUqO_oou5EvdYQNS3Mbbkb0RjjBoM_Kc1UqEN2ygDxWiyCPulIhpHRPx-VbpB6RX4MrsqhWAi_ZxJ48O9P2cTIACbvATHvg7IgbvZytyGMpL7xO1tlIvgwcM47JNfv_tGhy1XwyEUO8oldjPqg5Q"], "Content-Disposition": ["form-data; name=file; filename=\"fall.png\""] }, body: "Content-Type: image/png\r\nContent-Length: 232303\r\nX-AppEngine-Upload-Creation: 2012-05-10 23:14:02.715173\r\nContent-MD5: MzRjODU1ZDZhZGU1NmRlOWEwZmMwMDdlODBmZTA0NzA=\r\nContent-Disposition: form-data; name=file; filename=\"fall.png\"\r\n\r\n" }
    ],
}, ParseTest {
    name: "single empty part, --boundary",
    sep: "abc",
    in: "--abc\r\nFoo: bar\r\n\r\n--abc--",
    want: [HeaderBody { header: { "Foo": ["bar"] }, body: "" }],
}, ParseTest {
    name: "single empty part, \r\n--boundary",
    sep: "abc",
    in: "--abc\r\nFoo: bar\r\n\r\n\r\n--abc--",
    want: [HeaderBody { header: { "Foo": ["bar"] }, body: "" }],
}, ParseTest {
    name: "final part empty",
    sep: "abc",
    in: "--abc\r\nFoo: bar\r\n\r\n--abc\r\nFoo2: bar2\r\n\r\n--abc--",
    want: [HeaderBody { header: { "Foo": ["bar"] }, body: "" }, HeaderBody { header: { "Foo2": ["bar2"] }, body: "" }],
}, ParseTest {
    name: "final part empty then crlf",
    sep: "abc",
    in: "--abc\r\nFoo: bar\r\n\r\n--abc--\r\n",
    want: [HeaderBody { header: { "Foo": ["bar"] }, body: "" }],
}, ParseTest {
    name: "final part empty then lwsp",
    sep: "abc",
    in: "--abc\r\nFoo: bar\r\n\r\n--abc-- \t",
    want: [HeaderBody { header: { "Foo": ["bar"] }, body: "" }],
}, ParseTest {
    name: "no parts",
    sep: "----WebKitFormBoundaryQfEAfzFOiSemeHfA",
    in: "------WebKitFormBoundaryQfEAfzFOiSemeHfA--\r\n",
    want: [],
}, ParseTest {
    name: "fake separator as data",
    sep: "sep",
    in: "--sep\r\nFoo: bar\r\n\r\n--sepFAKE\r\n--sep--",
    want: [HeaderBody { header: { "Foo": ["bar"] }, body: "--sepFAKE" }],
}, ParseTest {
    name: "boundary with whitespace",
    sep: "sep",
    in: "--sep \r\nFoo: bar\r\n\r\ntext\r\n--sep--",
    want: [HeaderBody { header: { "Foo": ["bar"] }, body: "text" }],
}, ParseTest {
    name: "leading line",
    sep: "MyBoundary",
    in: strings::replace("This is a multi-part message.  This line is ignored.\n--MyBoundary\nfoo: bar\n\n\n--MyBoundary--", "\n", "\r\n", -1),
    want: [HeaderBody { header: { "Foo": ["bar"] }, body: "" }],
}, ParseTest {
    name: "issue 10616 minimal",
    sep: "sep",
    in: "--sep \r\nFoo: bar\r\n\r\n" + "a\r\n" + "--sep_alt\r\n" + "b\r\n" + "\r\n--sep--",
    want: [HeaderBody { header: { "Foo": ["bar"] }, body: "a\r\n--sep_alt\r\nb\r\n" }],
}, ParseTest {
    name: "nested separator prefix is outer separator",
    sep: "----=_NextPart_4c2fbafd7ec4c8bf08034fe724b608d9",
    in: strings::replace("------=_NextPart_4c2fbafd7ec4c8bf08034fe724b608d9\nContent-Type: multipart/alternative; boundary=\"----=_NextPart_4c2fbafd7ec4c8bf08034fe724b608d9_alt\"\n\n------=_NextPart_4c2fbafd7ec4c8bf08034fe724b608d9_alt\nContent-Type: text/plain; charset=\"utf-8\"\nContent-Transfer-Encoding: 8bit\n\nThis is a multi-part message in MIME format.\n\n------=_NextPart_4c2fbafd7ec4c8bf08034fe724b608d9_alt\nContent-Type: text/html; charset=\"utf-8\"\nContent-Transfer-Encoding: 8bit\n\nhtml things\n------=_NextPart_4c2fbafd7ec4c8bf08034fe724b608d9_alt--\n------=_NextPart_4c2fbafd7ec4c8bf08034fe724b608d9--", "\n", "\r\n", -1),
    want: [HeaderBody { header: { "Content-Type": ["multipart/alternative; boundary=\"----=_NextPart_4c2fbafd7ec4c8bf08034fe724b608d9_alt\""] }, body: strings::replace("------=_NextPart_4c2fbafd7ec4c8bf08034fe724b608d9_alt\nContent-Type: text/plain; charset=\"utf-8\"\nContent-Transfer-Encoding: 8bit\n\nThis is a multi-part message in MIME format.\n\n------=_NextPart_4c2fbafd7ec4c8bf08034fe724b608d9_alt\nContent-Type: text/html; charset=\"utf-8\"\nContent-Transfer-Encoding: 8bit\n\nhtml things\n------=_NextPart_4c2fbafd7ec4c8bf08034fe724b608d9_alt--", "\n", "\r\n", -1) }],
}, ParseTest {
    name: "peek buffer boundary condition",
    sep: "00ffded004d4dd0fdf945fbdef9d9050cfd6a13a821846299b27fc71b9db",
    in: strings::replace("--00ffded004d4dd0fdf945fbdef9d9050cfd6a13a821846299b27fc71b9db\nContent-Disposition: form-data; name=\"block\"; filename=\"block\"\nContent-Type: application/octet-stream\n\n" + strings::repeat("A", PEEK_BUFFER_SIZE - 65) + "\n--00ffded004d4dd0fdf945fbdef9d9050cfd6a13a821846299b27fc71b9db--", "\n", "\r\n", -1),
    want: [HeaderBody { header: { "Content-Type": ["application/octet-stream"], "Content-Disposition": ["form-data; name=\"block\"; filename=\"block\""] }, body: strings::repeat("A", PEEK_BUFFER_SIZE - 65) }],
}, ParseTest {
    name: "peek buffer boundary condition",
    sep: "00ffded004d4dd0fdf945fbdef9d9050cfd6a13a821846299b27fc71b9db",
    in: strings::replace("--00ffded004d4dd0fdf945fbdef9d9050cfd6a13a821846299b27fc71b9db\nContent-Disposition: form-data; name=\"block\"; filename=\"block\"\nContent-Type: application/octet-stream\n\n" + strings::repeat("A", PEEK_BUFFER_SIZE - 65) + "\n--00ffded004d4dd0fdf945fbdef9d9050cfd6a13a821846299b27fc71b9db--\n", "\n", "\r\n", -1),
    want: [HeaderBody { header: { "Content-Type": ["application/octet-stream"], "Content-Disposition": ["form-data; name=\"block\"; filename=\"block\""] }, body: strings::repeat("A", PEEK_BUFFER_SIZE - 65) }],
}, ParseTest {
    name: "peek buffer boundary condition",
    sep: "aaaaaaaaaa00ffded004d4dd0fdf945fbdef9d9050cfd6a13a821846299b27fc71b9db",
    in: strings::replace("--aaaaaaaaaa00ffded004d4dd0fdf945fbdef9d9050cfd6a13a821846299b27fc71b9db\nContent-Disposition: form-data; name=\"block\"; filename=\"block\"\nContent-Type: application/octet-stream\n\n" + strings::repeat("A", PEEK_BUFFER_SIZE) + "\n--aaaaaaaaaa00ffded004d4dd0fdf945fbdef9d9050cfd6a13a821846299b27fc71b9db--", "\n", "\r\n", -1),
    want: [HeaderBody { header: { "Content-Type": ["application/octet-stream"], "Content-Disposition": ["form-data; name=\"block\"; filename=\"block\""] }, body: strings::repeat("A", PEEK_BUFFER_SIZE) }],
}, ParseTest {
    name: "safeCount off by one",
    sep: "08b84578eabc563dcba967a945cdf0d9f613864a8f4a716f0e81caa71a74",
    in: strings::replace("--08b84578eabc563dcba967a945cdf0d9f613864a8f4a716f0e81caa71a74\nContent-Disposition: form-data; name=\"myfile\"; filename=\"my-file.txt\"\nContent-Type: application/octet-stream\n\n", "\n", "\r\n", -1) + strings::repeat("A", PEEK_BUFFER_SIZE - ("\n--".length() + "08b84578eabc563dcba967a945cdf0d9f613864a8f4a716f0e81caa71a74".length() + "\r".length() + 1)) + strings::replace("\n--08b84578eabc563dcba967a945cdf0d9f613864a8f4a716f0e81caa71a74\nContent-Disposition: form-data; name=\"key\"\n\nval\n--08b84578eabc563dcba967a945cdf0d9f613864a8f4a716f0e81caa71a74--\n", "\n", "\r\n", -1),
    want: [HeaderBody { header: { "Content-Type": ["application/octet-stream"], "Content-Disposition": ["form-data; name=\"myfile\"; filename=\"my-file.txt\""] }, body: strings::repeat("A", PEEK_BUFFER_SIZE - ("\n--".length() + "08b84578eabc563dcba967a945cdf0d9f613864a8f4a716f0e81caa71a74".length() + "\r".length() + 1)) }, HeaderBody { header: { "Content-Disposition": ["form-data; name=\"key\""] }, body: "val" }],
}, ParseTest {
    name: "nested separator prefix is outer separator followed by a dash",
    sep: "foo",
    in: strings::replace("--foo\nContent-Type: multipart/alternative; boundary=\"foo-bar\"\n\n--foo-bar\n\nBody\n--foo-bar\n\nBody2\n--foo-bar--\n--foo--", "\n", "\r\n", -1),
    want: [HeaderBody { header: { "Content-Type": ["multipart/alternative; boundary=\"foo-bar\""] }, body: strings::replace("--foo-bar\n\nBody\n--foo-bar\n\nBody2\n--foo-bar--", "\n", "\r\n", -1) }],
}, ParseTest {
    name: "nested separator prefix is outer separator followed by double dash",
    sep: "foo",
    in: strings::replace("--foo\nContent-Type: multipart/alternative; boundary=\"foo--\"\n\n--foo--\n\nBody\n\n--foo--", "\n", "\r\n", -1),
    want: [HeaderBody { header: { "Content-Type": ["multipart/alternative; boundary=\"foo--\""] }, body: "" }],
}, round_trip_parse_test()]

export function test_parse(mutable t: &testing::T) {
    label 'cases:
    for tt in parse_tests {
        let mutable r = new_reader(strings::new_reader(tt.in), tt.sep)
        let mutable got = []
        loop {
            let (p, mutable err) = r.next_part()
            if err == io::eof {
                break
            }
            if err != nil {
                t.common.errorf("in test %q, NextPart: %v", tt.name, err)
                continue 'cases
            }
            let mutable pbody: [byte] = nil
            (pbody, err) = io::read_all(p)
            if err != nil {
                t.common.errorf("in test %q, error reading part: %v", tt.name, err)
                continue 'cases
            }
            got = got.appending(HeaderBody { header: p.header, body: pbody as string })
        }
        if not reflect::deep_equal(tt.want, got) {
            t.common.errorf("test %q:\n got: %v\nwant: %v", tt.name, got, tt.want)
            if tt.want.length() != got.length() {
                t.common.errorf("test %q: got %d parts, want %d", tt.name, got.length(), tt.want.length())
            } else if got.length() > 1 {
                for (pi, want_part) in tt.want {
                    if not reflect::deep_equal(want_part, got[pi]) {
                        t.common.errorf("test %q, part %d:\n got: %v\nwant: %v", tt.name, pi, got[pi], want_part)
                    }
                }
            }
        }
    }
}

function parts_from_reader(mutable r: &Reader) -> ([HeaderBody], Error) {
    let mutable got = []
    loop {
        let (p, mutable err) = r.next_part()
        if err == io::eof {
            return (got, nil)
        }
        if err != nil {
            return (nil, fmt::errorf("NextPart: %v", err))
        }
        let mutable pbody: [byte] = nil
        (pbody, err) = io::read_all(p)
        if err != nil {
            return (nil, fmt::errorf("error reading part: %v", err))
        }
        got = got.appending(HeaderBody { header: p.header, body: pbody as string })
    }
}

export function test_parse_all_sizes(mutable t: &testing::T) {
    t.parallel()
    let mutable max_size = 5 << 10
    if testing::short() {
        max_size = 512
    }
    let mutable buf = bytes::Buffer {}
    let body = strings::repeat("a", max_size)
    let bodyb = body as [byte]
    {
        let mutable size = 0
        while size < max_size {
            buf.reset()
            let mutable w = new_writer(&buf)
            let (mutable part, _) = w.create_form_field("f")
            part.write(bodyb[..<size])
            (part, _) = w.create_form_field("key")
            part.write("val" as [byte])
            w.close()
            let r = new_reader(&buf, w.boundary())
            let (got, err) = parts_from_reader(r)
            if err != nil {
                t.common.errorf("For size %d: %v", size, err)
                size += 1
                continue
            }
            if got.length() != 2 {
                t.common.errorf("For size %d, num parts = %d; want 2", size, got.length())
                size += 1
                continue
            }
            if got[0].body != body[..<size] {
                t.common.errorf("For size %d, got unexpected len %d: %q", size, got[0].body.length(), got[0].body)
            }
            size += 1
        }
    }
}

function round_trip_parse_test() -> ParseTest {
    let mutable t = ParseTest { name: "round trip", want: [
        form_data("empty", ""), form_data("lf", "\n"), form_data("cr", "\r"),
        form_data("crlf", "\r\n"), form_data("foo", "bar")
    ] }
    let mutable buf = strings::Builder {}
    let mutable w = new_writer(&buf)
    for p in t.want {
        let (pw, mutable err) = w.create_part(p.header)
        if err != nil {
            panic(err)
        }
        (_, err) = pw.write(p.body as [byte])
        if err != nil {
            panic(err)
        }
    }
    w.close()
    t.in = buf.string()
    t.sep = w.boundary()
    return t
}

export function test_no_boundary(mutable t: &testing::T) {
    let mutable mr = new_reader(strings::new_reader(""), "")
    let (_, err) = mr.next_part()
    {
        let got = fmt::sprint(err)
        let want = "multipart: boundary is empty"
        if got != want {
            t.common.errorf("NextPart error = %v; want %v", got, want)
        }
    }
}
