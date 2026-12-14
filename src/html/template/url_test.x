// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/url_test.go
module template

import testing

export function test_url_normalizer(mutable t: &testing::T) {
    let tests: [struct { url: string, want: string }] = [
        struct { url: string, want: string } { url: "", want: "" },
        struct { url: string, want: string } { url: "http://example.com:80/foo/bar?q=foo%20&bar=x+y#frag", want: "http://example.com:80/foo/bar?q=foo%20&bar=x+y#frag" },
        struct { url: string, want: string } { url: " ", want: "%20" },
        struct { url: string, want: string } { url: "%7c", want: "%7c" },
        struct { url: string, want: string } { url: "%7C", want: "%7C" },
        struct { url: string, want: string } { url: "%2", want: "%252" },
        struct { url: string, want: string } { url: "%", want: "%25" },
        struct { url: string, want: string } { url: "%z", want: "%25z" },
        struct { url: string, want: string } { url: "/foo|bar/%5c\u1234", want: "/foo%7cbar/%5c%e1%88%b4" }
    ]
    for test in tests {
        {
            let got = url_normalizer(test.url)
            if test.want != got {
                t.common.errorf("%q: want\n\t%q\nbut got\n\t%q", test.url, test.want, got)
            }
        }
        if test.want != url_normalizer(test.want) {
            t.common.errorf("not idempotent: %q", test.want)
        }
    }
}

export function test_url_filters(mutable t: &testing::T) {
    let input = "\x00\x01\x02\x03\x04\x05\x06\x07\x08\t\n\x0b\x0c\r\x0e\x0f" + "\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f" + " !\"#$%&'()*+,-./" + "0123456789:;<=>?" + "@ABCDEFGHIJKLMNO" + "PQRSTUVWXYZ[\\]^_" + "`abcdefghijklmno" + "pqrstuvwxyz{|}~\x7f" + "\u00A0\u0100\u2028\u2029\ufeff\U0001D11E"
    let tests: [struct { name: string, escaper: ([any]) -> string, escaped: string }] = [struct { name: string, escaper: ([any]) -> string, escaped: string } { name: "urlEscaper", escaper: url_escaper, escaped: "%00%01%02%03%04%05%06%07%08%09%0a%0b%0c%0d%0e%0f" + "%10%11%12%13%14%15%16%17%18%19%1a%1b%1c%1d%1e%1f" + "%20%21%22%23%24%25%26%27%28%29%2a%2b%2c-.%2f" + "0123456789%3a%3b%3c%3d%3e%3f" + "%40ABCDEFGHIJKLMNO" + "PQRSTUVWXYZ%5b%5c%5d%5e_" + "%60abcdefghijklmno" + "pqrstuvwxyz%7b%7c%7d~%7f" + "%c2%a0%c4%80%e2%80%a8%e2%80%a9%ef%bb%bf%f0%9d%84%9e" }, struct { name: string, escaper: ([any]) -> string, escaped: string } { name: "urlNormalizer", escaper: url_normalizer, escaped: "%00%01%02%03%04%05%06%07%08%09%0a%0b%0c%0d%0e%0f" + "%10%11%12%13%14%15%16%17%18%19%1a%1b%1c%1d%1e%1f" + "%20!%22#$%25&%27%28%29*+,-./" + "0123456789:;%3c=%3e?" + "@ABCDEFGHIJKLMNO" + "PQRSTUVWXYZ[%5c]%5e_" + "%60abcdefghijklmno" + "pqrstuvwxyz%7b%7c%7d~%7f" + "%c2%a0%c4%80%e2%80%a8%e2%80%a9%ef%bb%bf%f0%9d%84%9e" }]
    for test in tests {
        {
            let s = test.escaper(input)
            if s != test.escaped {
                t.common.errorf("%s: want\n\t%q\ngot\n\t%q", test.name, test.escaped, s)
                continue
            }
        }
    }
}

export function test_srcset_filter(mutable t: &testing::T) {
    let tests: [struct { name: string, input: string, want: string }] = [
        struct { name: string, input: string, want: string } { name: "one ok", input: "http://example.com/img.png", want: "http://example.com/img.png" },
        struct { name: string, input: string, want: string } { name: "one ok with metadata", input: " /img.png 200w", want: " /img.png 200w" },
        struct { name: string, input: string, want: string } { name: "one bad", input: "javascript:alert(1) 200w", want: "#ZgotmplZ" },
        struct { name: string, input: string, want: string } { name: "two ok", input: "foo.png, bar.png", want: "foo.png, bar.png" },
        struct { name: string, input: string, want: string } { name: "left bad", input: "javascript:alert(1), /foo.png", want: "#ZgotmplZ, /foo.png" },
        struct { name: string, input: string, want: string } { name: "right bad", input: "/bogus#, javascript:alert(1)", want: "/bogus#,#ZgotmplZ" }
    ]
    for test in tests {
        {
            let got = srcset_filter_and_escaper(test.input)
            if got != test.want {
                t.common.errorf("%s: srcsetFilterAndEscaper(%q) want %q != %q", test.name, test.input, test.want, got)
            }
        }
    }
}

export function benchmark_url_escaper(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            url_escaper("http://example.com:80/foo?q=bar%20&baz=x+y#frag")
            i += 1
        }
    }
}

export function benchmark_url_escaper_no_specials(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            url_escaper("TheQuickBrownFoxJumpsOverTheLazyDog.")
            i += 1
        }
    }
}

export function benchmark_url_normalizer(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            url_normalizer("The quick brown fox jumps over the lazy dog.\n")
            i += 1
        }
    }
}

export function benchmark_url_normalizer_no_specials(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            url_normalizer("http://example.com:80/foo?q=bar%20&baz=x+y#frag")
            i += 1
        }
    }
}

export function benchmark_srcset_filter(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            srcset_filter_and_escaper(" /foo/bar.png 200w, /baz/boo(1).png")
            i += 1
        }
    }
}

export function benchmark_srcset_filter_no_specials(b: &testing::B) {
    {
        let mutable i = 0
        while i < b.n {
            srcset_filter_and_escaper("http://example.com:80/foo?q=bar%20&baz=x+y#frag")
            i += 1
        }
    }
}
