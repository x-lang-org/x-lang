// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/mime/mediatype_test.go
module mime

import maps
import strings
import testing

struct MediaTypeTest {
    in: string,
    t: string,
    p: {string: string},
}

let mutable parse_media_type_tests: [MediaTypeTest] = nil

function init() {
    let m = function(s: [string]...) -> {string: string} {
        let mutable sm = ({string: string})::new()
        {
            let mutable i = 0
            while i < s.length() {
                sm[s[i]] = s[i + 1]
                i += 2
            }
        }
        return sm
    }
    let name_foo = { "name": "foo" }
    parse_media_type_tests = [
        MediaTypeTest { in: "form-data; name=\"foo\"", t: "form-data", p: name_foo },
        MediaTypeTest { in: " form-data ; name=foo", t: "form-data", p: name_foo },
        MediaTypeTest { in: "FORM-DATA;name=\"foo\"", t: "form-data", p: name_foo },
        MediaTypeTest { in: " FORM-DATA ; name=\"foo\"", t: "form-data", p: name_foo },
        MediaTypeTest { in: " FORM-DATA ; name=\"foo\"", t: "form-data", p: name_foo },
        MediaTypeTest { in: "form-data; key=value;  blah=\"value\";name=\"foo\" ", t: "form-data", p: m("key", "value", "blah", "value", "name", "foo") },
        MediaTypeTest { in: "foo; key=val1; key=the-key-appears-again-which-is-bogus", t: "", p: m() },
        MediaTypeTest { in: "application/x-stuff; title*=us-ascii'en-us'This%20is%20%2A%2A%2Afun%2A%2A%2A", t: "application/x-stuff", p: m("title", "This is ***fun***") },
        MediaTypeTest { in: "message/external-body; access-type=URL; " + "URL*0=\"ftp://\";" + "URL*1=\"cs.utk.edu/pub/moore/bulk-mailer/bulk-mailer.tar\"", t: "message/external-body", p: m("access-type", "URL", "url", "ftp://cs.utk.edu/pub/moore/bulk-mailer/bulk-mailer.tar") },
        MediaTypeTest { in: "application/x-stuff; " + "title*0*=us-ascii'en'This%20is%20even%20more%20; " + "title*1*=%2A%2A%2Afun%2A%2A%2A%20; " + "title*2=\"isn't it!\"", t: "application/x-stuff", p: m("title", "This is even more ***fun*** isn't it!") },
        MediaTypeTest { in: "attachment", t: "attachment", p: m() },
        MediaTypeTest { in: "ATTACHMENT", t: "attachment", p: m() },
        MediaTypeTest { in: "attachment; filename=\"foo.html\"", t: "attachment", p: m("filename", "foo.html") },
        MediaTypeTest { in: "attachment; filename=\"0000000000111111111122222\"", t: "attachment", p: m("filename", "0000000000111111111122222") },
        MediaTypeTest { in: "attachment; filename=\"00000000001111111111222222222233333\"", t: "attachment", p: m("filename", "00000000001111111111222222222233333") },
        MediaTypeTest { in: "attachment; filename=\"f\\oo.html\"", t: "attachment", p: m("filename", "f\\oo.html") },
        MediaTypeTest { in: "attachment; filename=\"\\\"quoting\\\" tested.html\"", t: "attachment", p: m("filename", "\"quoting\" tested.html") },
        MediaTypeTest { in: "attachment; filename=\"Here's a semicolon;.html\"", t: "attachment", p: m("filename", "Here's a semicolon;.html") },
        MediaTypeTest { in: "attachment; foo=\"bar\"; filename=\"foo.html\"", t: "attachment", p: m("foo", "bar", "filename", "foo.html") },
        MediaTypeTest { in: "attachment; foo=\"\\\"\\\\\";filename=\"foo.html\"", t: "attachment", p: m("foo", "\"\\", "filename", "foo.html") },
        MediaTypeTest { in: "attachment; FILENAME=\"foo.html\"", t: "attachment", p: m("filename", "foo.html") },
        MediaTypeTest { in: "attachment; filename=foo.html", t: "attachment", p: m("filename", "foo.html") },
        MediaTypeTest { in: "attachment; filename=foo.html ;", t: "attachment", p: m("filename", "foo.html") },
        MediaTypeTest { in: "attachment; filename='foo.html'", t: "attachment", p: m("filename", "'foo.html'") },
        MediaTypeTest { in: "attachment; filename=\"foo-ä.html\"", t: "attachment", p: m("filename", "foo-ä.html") },
        MediaTypeTest { in: "attachment; filename=\"foo-Ã¤.html\"", t: "attachment", p: m("filename", "foo-Ã¤.html") },
        MediaTypeTest { in: "attachment; filename=\"foo-%41.html\"", t: "attachment", p: m("filename", "foo-%41.html") },
        MediaTypeTest { in: "attachment; filename=\"50%.html\"", t: "attachment", p: m("filename", "50%.html") },
        MediaTypeTest { in: "attachment; filename=\"foo-%\\41.html\"", t: "attachment", p: m("filename", "foo-%\\41.html") },
        MediaTypeTest { in: "attachment; name=\"foo-%41.html\"", t: "attachment", p: m("name", "foo-%41.html") },
        MediaTypeTest { in: "attachment; name=\"ä-%41.html\"", t: "attachment", p: m("name", "ä-%41.html") },
        MediaTypeTest { in: "attachment; filename=\"foo-%c3%a4-%e2%82%ac.html\"", t: "attachment", p: m("filename", "foo-%c3%a4-%e2%82%ac.html") },
        MediaTypeTest { in: "attachment; filename =\"foo.html\"", t: "attachment", p: m("filename", "foo.html") },
        MediaTypeTest { in: "filename=foo.html", t: "", p: m() },
        MediaTypeTest { in: "x=y; filename=foo.html", t: "", p: m() },
        MediaTypeTest { in: "\"foo; filename=bar;baz\"; filename=qux", t: "", p: m() },
        MediaTypeTest { in: "filename=foo.html, filename=bar.html", t: "", p: m() },
        MediaTypeTest { in: "; filename=foo.html", t: "", p: m() },
        MediaTypeTest { in: ": inline; attachment; filename=foo.html", t: "", p: m() },
        MediaTypeTest { in: "inline; attachment; filename=foo.html", t: "", p: m() },
        MediaTypeTest { in: "attachment; inline; filename=foo.html", t: "", p: m() },
        MediaTypeTest { in: "attachment; filename=\"foo.html\".txt", t: "", p: m() },
        MediaTypeTest { in: "attachment; filename=\"bar", t: "", p: m() },
        MediaTypeTest { in: "attachment; filename=foo\"bar;baz\"qux", t: "", p: m() },
        MediaTypeTest { in: "attachment; filename=foo.html, attachment; filename=bar.html", t: "", p: m() },
        MediaTypeTest { in: "attachment; foo=foo filename=bar", t: "", p: m() },
        MediaTypeTest { in: "attachment; filename=bar foo=foo", t: "", p: m() },
        MediaTypeTest { in: "attachment filename=bar", t: "", p: m() },
        MediaTypeTest { in: "filename=foo.html; attachment", t: "", p: m() },
        MediaTypeTest { in: "attachment; xfilename=foo.html", t: "attachment", p: m("xfilename", "foo.html") },
        MediaTypeTest { in: "attachment; creation-date=\"Wed, 12 Feb 1997 16:29:51 -0500\"", t: "attachment", p: m("creation-date", "Wed, 12 Feb 1997 16:29:51 -0500") },
        MediaTypeTest { in: "attachment; modification-date=\"Wed, 12 Feb 1997 16:29:51 -0500\"", t: "attachment", p: m("modification-date", "Wed, 12 Feb 1997 16:29:51 -0500") },
        MediaTypeTest { in: "foobar", t: "foobar", p: m() },
        MediaTypeTest { in: "attachment; example=\"filename=example.txt\"", t: "attachment", p: m("example", "filename=example.txt") },
        MediaTypeTest { in: "attachment; filename*=UTF-8''foo-%c3%a4-%e2%82%ac.html", t: "attachment", p: m("filename", "foo-ä-€.html") },
        MediaTypeTest { in: "attachment; filename*=''foo-%c3%a4-%e2%82%ac.html", t: "attachment", p: m() },
        MediaTypeTest { in: "attachment; filename*=UTF-8''foo-a%cc%88.html", t: "attachment", p: m("filename", "foo-ä.html") },
        MediaTypeTest { in: "attachment; filename*= UTF-8''foo-%c3%a4.html", t: "attachment", p: m("filename", "foo-ä.html") },
        MediaTypeTest { in: "attachment; filename* =UTF-8''foo-%c3%a4.html", t: "attachment", p: m("filename", "foo-ä.html") },
        MediaTypeTest { in: "attachment; filename*=\"UTF-8''foo-%c3%a4.html\"", t: "attachment", p: m("filename", "foo-ä.html") },
        MediaTypeTest { in: "attachment; filename*=\"foo%20bar.html\"", t: "attachment", p: m() },
        MediaTypeTest { in: "attachment; filename*=UTF-8'foo-%c3%a4.html", t: "attachment", p: m() },
        MediaTypeTest { in: "attachment; filename*=UTF-8''foo%", t: "attachment", p: m() },
        MediaTypeTest { in: "attachment; filename*=UTF-8''f%oo.html", t: "attachment", p: m() },
        MediaTypeTest { in: "attachment; filename*=UTF-8''A-%2541.html", t: "attachment", p: m("filename", "A-%41.html") },
        MediaTypeTest { in: "attachment; filename*0=\"foo.\"; filename*1=\"html\"", t: "attachment", p: m("filename", "foo.html") },
        MediaTypeTest { in: "attachment; filename*0*=UTF-8''foo-%c3%a4; filename*1=\".html\"", t: "attachment", p: m("filename", "foo-ä.html") },
        MediaTypeTest { in: "attachment; filename*0=\"foo\"; filename*01=\"bar\"", t: "attachment", p: m("filename", "foo") },
        MediaTypeTest { in: "attachment; filename*0=\"foo\"; filename*2=\"bar\"", t: "attachment", p: m("filename", "foo") },
        MediaTypeTest { in: "attachment; filename*1=\"foo.\"; filename*2=\"html\"", t: "attachment", p: m() },
        MediaTypeTest { in: "attachment; filename*1=\"bar\"; filename*0=\"foo\"", t: "attachment", p: m("filename", "foobar") },
        MediaTypeTest { in: "attachment; filename=\"foo-ae.html\"; filename*=UTF-8''foo-%c3%a4.html", t: "attachment", p: m("filename", "foo-ä.html") },
        MediaTypeTest { in: "attachment; filename*=UTF-8''foo-%c3%a4.html; filename=\"foo-ae.html\"", t: "attachment", p: m("filename", "foo-ä.html") },
        MediaTypeTest { in: "attachment; filename*0*=ISO-8859-15''euro-sign%3d%a4; filename*=ISO-8859-1''currency-sign%3d%a4", t: "attachment", p: m() },
        MediaTypeTest { in: "attachment; foobar=x; filename=\"foo.html\"", t: "attachment", p: m("foobar", "x", "filename", "foo.html") },
        MediaTypeTest { in: "form-data; firstname=\"Брэд\"; lastname=\"Фицпатрик\"", t: "form-data", p: m("firstname", "Брэд", "lastname", "Фицпатрик") },
        MediaTypeTest { in: "foo; bar=\"\"", t: "foo", p: m("bar", "") },
        MediaTypeTest { in: "form-data; name=\"file\"; filename=\"C:\\dev\\go\\robots.txt\"", t: "form-data", p: m("name", "file", "filename", "C:\\dev\\go\\robots.txt") },
        MediaTypeTest { in: "form-data; name=\"file\"; filename=\"C:\\新建文件夹\\中文第二次测试.mp4\"", t: "form-data", p: m("name", "file", "filename", "C:\\新建文件夹\\中文第二次测试.mp4") },
        MediaTypeTest { in: "message/external-body; access-type=URL;\n\t\tURL*0=\"ftp://\";\n\t\tURL*1=\"cs.utk.edu/pub/moore/bulk-mailer/bulk-mailer.tar\";", t: "message/external-body", p: m("access-type", "URL", "url", "ftp://cs.utk.edu/pub/moore/bulk-mailer/bulk-mailer.tar") },
        MediaTypeTest { in: "text; charset=utf-8; charset=utf-8; format=fixed", t: "text", p: m("charset", "utf-8", "format", "fixed") },
        MediaTypeTest { in: "text; charset=utf-8; format=flowed; charset=utf-8", t: "text", p: m("charset", "utf-8", "format", "flowed") },
        MediaTypeTest { in: "attachment; filename={file}.png", t: "attachment", p: m("filename", "{file}.png") }
    ]
}

export function test_parse_media_type(mutable t: &testing::T) {
    for test in parse_media_type_tests {
        let (mt, params, err) = parse_media_type(test.in)
        if err != nil {
            if test.t != "" {
                t.common.errorf("for input %#q, unexpected error: %v", test.in, err)
                continue
            }
            continue
        }
        {
            let g = mt
            let e = test.t
            if g != e {
                t.common.errorf("for input %#q, expected type %q, got %q", test.in, e, g)
                continue
            }
        }
        if params.length() == 0 and test.p.length() == 0 {
            continue
        }
        if not maps::equal(params, test.p) {
            t.common.errorf("for input %#q, wrong params.\n" + "expected: %#v\n" + "     got: %#v", test.in, test.p, params)
        }
    }
}

export function benchmark_parse_media_type(b: &testing::B) {
    for _ in 0..<b.n {
        for test in parse_media_type_tests {
            parse_media_type(test.in)
        }
    }
}

struct BadMediaTypeTest {
    in: string,
    mt: string,
    err: string,
}

let bad_media_type_tests: [BadMediaTypeTest] = [
    BadMediaTypeTest { in: "bogus ;=========", mt: "bogus", err: "mime: invalid media parameter" },
    BadMediaTypeTest { in: "application/pdf; x-mac-type=\"3F3F3F3F\"; x-mac-creator=\"3F3F3F3F\" name=\"a.pdf\";", mt: "application/pdf", err: "mime: invalid media parameter" },
    BadMediaTypeTest { in: "bogus/<script>alert</script>", mt: "", err: "mime: expected token after slash" },
    BadMediaTypeTest { in: "bogus/bogus<script>alert</script>", mt: "", err: "mime: unexpected content after media subtype" },
    BadMediaTypeTest { in: "\"attachment\"", mt: "attachment", err: "mime: no media type" },
    BadMediaTypeTest { in: "attachment; filename=foo,bar.html", mt: "attachment", err: "mime: invalid media parameter" },
    BadMediaTypeTest { in: "attachment; ;filename=foo", mt: "attachment", err: "mime: invalid media parameter" },
    BadMediaTypeTest { in: "attachment; filename=foo bar.html", mt: "attachment", err: "mime: invalid media parameter" },
    BadMediaTypeTest { in: "attachment; filename=\"foo.html\"; filename=\"bar.html\"", mt: "attachment", err: "mime: duplicate parameter name" },
    BadMediaTypeTest { in: "attachment; filename=foo[1](2).html", mt: "attachment", err: "mime: invalid media parameter" },
    BadMediaTypeTest { in: "attachment; filename=foo-ä.html", mt: "attachment", err: "mime: invalid media parameter" },
    BadMediaTypeTest { in: "attachment; filename=foo-Ã¤.html", mt: "attachment", err: "mime: invalid media parameter" },
    BadMediaTypeTest { in: "attachment; filename *=UTF-8''foo-%c3%a4.html", mt: "attachment", err: "mime: invalid media parameter" }
]

export function test_parse_media_type_bogus(mutable t: &testing::T) {
    for tt in bad_media_type_tests {
        let (mt, params, err) = parse_media_type(tt.in)
        if err == nil {
            t.common.errorf("ParseMediaType(%q) = nil error; want parse error", tt.in)
            continue
        }
        if err.error() != tt.err {
            t.common.errorf("ParseMediaType(%q) = err %q; want %q", tt.in, err.error(), tt.err)
        }
        if params != nil {
            t.common.errorf("ParseMediaType(%q): got non-nil params on error", tt.in)
        }
        if err != err_invalid_media_parameter and mt != "" {
            t.common.errorf("ParseMediaType(%q): got unexpected non-empty media type string", tt.in)
        }
        if err == err_invalid_media_parameter and mt != tt.mt {
            t.common.errorf("ParseMediaType(%q): in case of invalid parameters: expected type %q, got %q", tt.in, tt.mt, mt)
        }
    }
}

export function benchmark_parse_media_type_bogus(b: &testing::B) {
    for _ in 0..<b.n {
        for test in bad_media_type_tests {
            parse_media_type(test.in)
        }
    }
}

struct FormatTest {
    typ: string,
    params: {string: string},
    want: string,
}

let format_tests: [FormatTest] = [
    FormatTest { typ: "noslash", params: { "X": "Y" }, want: "noslash; x=Y" },
    FormatTest { typ: "foo bar/baz", params: nil, want: "" },
    FormatTest { typ: "foo/bar baz", params: nil, want: "" },
    FormatTest { typ: "attachment", params: { "filename": "ĄĄŽŽČČŠŠ" }, want: "attachment; filename*=utf-8''%C4%84%C4%84%C5%BD%C5%BD%C4%8C%C4%8C%C5%A0%C5%A0" },
    FormatTest { typ: "attachment", params: { "filename": "ÁÁÊÊÇÇÎÎ" }, want: "attachment; filename*=utf-8''%C3%81%C3%81%C3%8A%C3%8A%C3%87%C3%87%C3%8E%C3%8E" },
    FormatTest { typ: "attachment", params: { "filename": "数据统计.png" }, want: "attachment; filename*=utf-8''%E6%95%B0%E6%8D%AE%E7%BB%9F%E8%AE%A1.png" },
    FormatTest { typ: "foo/BAR", params: nil, want: "foo/bar" },
    FormatTest { typ: "foo/BAR", params: { "X": "Y" }, want: "foo/bar; x=Y" },
    FormatTest { typ: "foo/BAR", params: { "space": "With space" }, want: "foo/bar; space=\"With space\"" },
    FormatTest { typ: "foo/BAR", params: { "quote": "With \"quote" }, want: "foo/bar; quote=\"With \\\"quote\"" },
    FormatTest { typ: "foo/BAR", params: { "bslash": "With \\backslash" }, want: "foo/bar; bslash=\"With \\\\backslash\"" },
    FormatTest { typ: "foo/BAR", params: { "both": "With \\backslash and \"quote" }, want: "foo/bar; both=\"With \\\\backslash and \\\"quote\"" },
    FormatTest { typ: "foo/BAR", params: { "": "empty attribute" }, want: "" },
    FormatTest { typ: "foo/BAR", params: { "bad attribute": "baz" }, want: "" },
    FormatTest { typ: "foo/BAR", params: { "nonascii": "not an ascii character: ä" }, want: "foo/bar; nonascii*=utf-8''not%20an%20ascii%20character%3A%20%C3%A4" },
    FormatTest { typ: "foo/BAR", params: { "ctl": "newline: \n nil: \000" }, want: "foo/bar; ctl*=utf-8''newline%3A%20%0A%20nil%3A%20%00" },
    FormatTest { typ: "foo/bar", params: { "a": "av", "b": "bv", "c": "cv" }, want: "foo/bar; a=av; b=bv; c=cv" },
    FormatTest { typ: "foo/bar", params: { "0": "'", "9": "'" }, want: "foo/bar; 0='; 9='" },
    FormatTest { typ: "foo", params: { "bar": "" }, want: "foo; bar=\"\"" }
]

export function test_format_media_type(mutable t: &testing::T) {
    for (i, tt) in format_tests {
        let got = format_media_type(tt.typ, tt.params)
        if got != tt.want {
            t.common.errorf("%d. FormatMediaType(%q, %v) = %q; want %q", i, tt.typ, tt.params, got, tt.want)
        }
        if got == "" {
            continue
        }
        let (typ, params, err) = parse_media_type(got)
        if err != nil {
            t.common.errorf("%d. ParseMediaType(%q) err: %v", i, got, err)
        }
        if typ != strings::to_lower(tt.typ) {
            t.common.errorf("%d. ParseMediaType(%q) typ = %q; want %q", i, got, typ, tt.typ)
        }
        for (k, v) in tt.params {
            k = strings::to_lower(k)
            if params[k] != v {
                t.common.errorf("%d. ParseMediaType(%q) params[%s] = %q; want %q", i, got, k, params[k], v)
            }
        }
    }
}
