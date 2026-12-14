// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/html_test.go
module template

import html
import strings
import testing

export function test_html_nospace_escaper(mutable t: &testing::T) {
    let input = "\x00\x01\x02\x03\x04\x05\x06\x07\x08\t\n\x0b\x0c\r\x0e\x0f" + "\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f" + " !\"#$%&'()*+,-./" + "0123456789:;<=>?" + "@ABCDEFGHIJKLMNO" + "PQRSTUVWXYZ[\\]^_" + "`abcdefghijklmno" + "pqrstuvwxyz{|}~\x7f" + "\u00A0\u0100\u2028\u2029\ufeff\ufdec\U0001D11E" + "erroneous\x960"
    let mutable want = "&#xfffd;\x01\x02\x03\x04\x05\x06\x07" + "\x08&#9;&#10;&#11;&#12;&#13;\x0E\x0F" + "\x10\x11\x12\x13\x14\x15\x16\x17" + "\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f" + "&#32;!&#34;#$%&amp;&#39;()*&#43;,-./" + "0123456789:;&lt;&#61;&gt;?" + "@ABCDEFGHIJKLMNO" + "PQRSTUVWXYZ[\\]^_" + "&#96;abcdefghijklmno" + "pqrstuvwxyz{|}~" + "\u007f" + "\u00A0\u0100\u2028\u2029\ufeff&#xfdec;\U0001D11E" + "erroneous&#xfffd;0"
    let mutable got = html_nospace_escaper(input)
    if got != want {
        t.common.errorf("encode: want\n\t%q\nbut got\n\t%q", want, got)
    }
    let mutable r = strings::new_replacer("\x00", "\ufffd", "\x96", "\ufffd")
    (got, want) = (html::unescape_string(got), r.replace(input))
    if want != got {
        t.common.errorf("decode: want\n\t%q\nbut got\n\t%q", want, got)
    }
}

export function test_strip_tags(mutable t: &testing::T) {
    let tests: [struct { input: string, want: string }] = [
        struct { input: string, want: string } { input: "", want: "" },
        struct { input: string, want: string } { input: "Hello, World!", want: "Hello, World!" },
        struct { input: string, want: string } { input: "foo&amp;bar", want: "foo&amp;bar" },
        struct { input: string, want: string } { input: "Hello <a href=\"www.example.com/\">World</a>!", want: "Hello World!" },
        struct { input: string, want: string } { input: "Foo <textarea>Bar</textarea> Baz", want: "Foo Bar Baz" },
        struct { input: string, want: string } { input: "Foo <!-- Bar --> Baz", want: "Foo  Baz" },
        struct { input: string, want: string } { input: "<", want: "<" },
        struct { input: string, want: string } { input: "foo < bar", want: "foo < bar" },
        struct { input: string, want: string } { input: "Foo<script type=\"text/javascript\">alert(1337)</script>Bar", want: "FooBar" },
        struct { input: string, want: string } { input: "Foo<div title=\"1>2\">Bar", want: "FooBar" },
        struct { input: string, want: string } { input: "I <3 Ponies!", want: "I <3 Ponies!" },
        struct { input: string, want: string } { input: "<script>foo()</script>", want: "" }
    ]
    for test in tests {
        {
            let got = strip_tags(test.input)
            if got != test.want {
                t.common.errorf("%q: want %q, got %q", test.input, test.want, got)
            }
        }
    }
}

export function benchmark_html_nospace_escaper(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            html_nospace_escaper("The <i>quick</i>,\r\n<span style='color:brown'>brown</span> fox jumps\u2028over the <canine class=\"lazy\">dog</canine>")
            i += 1
        }
    }
}

export function benchmark_html_nospace_escaper_no_specials(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            html_nospace_escaper("The_quick,_brown_fox_jumps_over_the_lazy_dog.")
            i += 1
        }
    }
}

export function benchmark_strip_tags(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            strip_tags("The <i>quick</i>,\r\n<span style='color:brown'>brown</span> fox jumps\u2028over the <canine class=\"lazy\">dog</canine>")
            i += 1
        }
    }
}

export function benchmark_strip_tags_no_specials(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            strip_tags("The quick, brown fox jumps over the lazy dog.")
            i += 1
        }
    }
}
