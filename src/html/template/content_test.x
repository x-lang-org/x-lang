// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/content_test.go
module template

import bytes
import fmt
import strings
import testing

export function test_typed_content(mutable t: &testing::T) {
    let data: [any] = [
        "<b> \"foo%\" O'Reilly &bar;", "a[href =~ \"//example.com\"]#foo" as CSS,
        "Hello, <b>World</b> &amp;tc!" as HTML, " dir=\"ltr\"" as HTMLAttr,
        "c && alert(\"Hello, World!\");" as JS, "Hello, World & O'Reilly\\u0021" as JSStr,
        "greeting=H%69,&addressee=(World)" as URL,
        "greeting=H%69,&addressee=(World) 2x, https://golang.org/favicon.ico 500.5w" as Srcset,
        ",foo/," as URL
    ]
    let tests: [struct { input: string, want: [string] }] = [struct { input: string, want: [string] } { input: "<style>{{.}} { color: blue }</style>", want: [
        "ZgotmplZ", "a[href =~ \"//example.com\"]#foo", "ZgotmplZ", "ZgotmplZ", "ZgotmplZ",
        "ZgotmplZ", "ZgotmplZ", "ZgotmplZ", "ZgotmplZ"
    ] }, struct { input: string, want: [string] } { input: "<div style=\"{{.}}\">", want: [
        "ZgotmplZ", "a[href =~ &#34;//example.com&#34;]#foo", "ZgotmplZ", "ZgotmplZ", "ZgotmplZ",
        "ZgotmplZ", "ZgotmplZ", "ZgotmplZ", "ZgotmplZ"
    ] }, struct { input: string, want: [string] } { input: "{{.}}", want: [
        "&lt;b&gt; &#34;foo%&#34; O&#39;Reilly &amp;bar;",
        "a[href =~ &#34;//example.com&#34;]#foo", "Hello, <b>World</b> &amp;tc!",
        " dir=&#34;ltr&#34;", "c &amp;&amp; alert(&#34;Hello, World!&#34;);",
        "Hello, World &amp; O&#39;Reilly\\u0021", "greeting=H%69,&amp;addressee=(World)",
        "greeting=H%69,&amp;addressee=(World) 2x, https://golang.org/favicon.ico 500.5w", ",foo/,"
    ] }, struct { input: string, want: [string] } { input: "<a{{.}}>", want: [
        "ZgotmplZ", "ZgotmplZ", "ZgotmplZ", " dir=\"ltr\"", "ZgotmplZ", "ZgotmplZ", "ZgotmplZ",
        "ZgotmplZ", "ZgotmplZ"
    ] }, struct { input: string, want: [string] } { input: "<a title={{.}}>", want: [
        "&lt;b&gt;&#32;&#34;foo%&#34;&#32;O&#39;Reilly&#32;&amp;bar;",
        "a[href&#32;&#61;~&#32;&#34;//example.com&#34;]#foo", "Hello,&#32;World&#32;&amp;tc!",
        "&#32;dir&#61;&#34;ltr&#34;", "c&#32;&amp;&amp;&#32;alert(&#34;Hello,&#32;World!&#34;);",
        "Hello,&#32;World&#32;&amp;&#32;O&#39;Reilly\\u0021",
        "greeting&#61;H%69,&amp;addressee&#61;(World)",
        "greeting&#61;H%69,&amp;addressee&#61;(World)&#32;2x,&#32;https://golang.org/favicon.ico&#32;500.5w",
        ",foo/,"
    ] }, struct { input: string, want: [string] } { input: "<a title='{{.}}'>", want: [
        "&lt;b&gt; &#34;foo%&#34; O&#39;Reilly &amp;bar;",
        "a[href =~ &#34;//example.com&#34;]#foo", "Hello, World &amp;tc!", " dir=&#34;ltr&#34;",
        "c &amp;&amp; alert(&#34;Hello, World!&#34;);", "Hello, World &amp; O&#39;Reilly\\u0021",
        "greeting=H%69,&amp;addressee=(World)",
        "greeting=H%69,&amp;addressee=(World) 2x, https://golang.org/favicon.ico 500.5w", ",foo/,"
    ] }, struct { input: string, want: [string] } { input: "<textarea>{{.}}</textarea>", want: [
        "&lt;b&gt; &#34;foo%&#34; O&#39;Reilly &amp;bar;",
        "a[href =~ &#34;//example.com&#34;]#foo", "Hello, &lt;b&gt;World&lt;/b&gt; &amp;tc!",
        " dir=&#34;ltr&#34;", "c &amp;&amp; alert(&#34;Hello, World!&#34;);",
        "Hello, World &amp; O&#39;Reilly\\u0021", "greeting=H%69,&amp;addressee=(World)",
        "greeting=H%69,&amp;addressee=(World) 2x, https://golang.org/favicon.ico 500.5w", ",foo/,"
    ] }, struct { input: string, want: [string] } { input: "<script>alert({{.}})</script>", want: [
        "\"\\u003cb\\u003e \\\"foo%\\\" O'Reilly \\u0026bar;\"",
        "\"a[href =~ \\\"//example.com\\\"]#foo\"",
        "\"Hello, \\u003cb\\u003eWorld\\u003c/b\\u003e \\u0026amp;tc!\"", "\" dir=\\\"ltr\\\"\"",
        "c && alert(\"Hello, World!\");", "\"Hello, World & O'Reilly\\u0021\"",
        "\"greeting=H%69,\\u0026addressee=(World)\"",
        "\"greeting=H%69,\\u0026addressee=(World) 2x, https://golang.org/favicon.ico 500.5w\"",
        "\",foo/,\""
    ] }, struct { input: string, want: [string] } { input: "<button onclick=\"alert({{.}})\">", want: [
        "&#34;\\u003cb\\u003e \\&#34;foo%\\&#34; O&#39;Reilly \\u0026bar;&#34;",
        "&#34;a[href =~ \\&#34;//example.com\\&#34;]#foo&#34;",
        "&#34;Hello, \\u003cb\\u003eWorld\\u003c/b\\u003e \\u0026amp;tc!&#34;",
        "&#34; dir=\\&#34;ltr\\&#34;&#34;", "c &amp;&amp; alert(&#34;Hello, World!&#34;);",
        "&#34;Hello, World &amp; O&#39;Reilly\\u0021&#34;",
        "&#34;greeting=H%69,\\u0026addressee=(World)&#34;",
        "&#34;greeting=H%69,\\u0026addressee=(World) 2x, https://golang.org/favicon.ico 500.5w&#34;",
        "&#34;,foo/,&#34;"
    ] }, struct { input: string, want: [string] } { input: "<script>alert(\"{{.}}\")</script>", want: [
        "\\u003cb\\u003e \\u0022foo%\\u0022 O\\u0027Reilly \\u0026bar;",
        "a[href =~ \\u0022\\/\\/example.com\\u0022]#foo",
        "Hello, \\u003cb\\u003eWorld\\u003c\\/b\\u003e \\u0026amp;tc!", " dir=\\u0022ltr\\u0022",
        "c \\u0026\\u0026 alert(\\u0022Hello, World!\\u0022);",
        "Hello, World \\u0026 O\\u0027Reilly\\u0021", "greeting=H%69,\\u0026addressee=(World)",
        "greeting=H%69,\\u0026addressee=(World) 2x, https:\\/\\/golang.org\\/favicon.ico 500.5w",
        ",foo\\/,"
    ] }, struct { input: string, want: [string] } { input: "<script type=\"text/javascript\">alert(\"{{.}}\")</script>", want: [
        "\\u003cb\\u003e \\u0022foo%\\u0022 O\\u0027Reilly \\u0026bar;",
        "a[href =~ \\u0022\\/\\/example.com\\u0022]#foo",
        "Hello, \\u003cb\\u003eWorld\\u003c\\/b\\u003e \\u0026amp;tc!", " dir=\\u0022ltr\\u0022",
        "c \\u0026\\u0026 alert(\\u0022Hello, World!\\u0022);",
        "Hello, World \\u0026 O\\u0027Reilly\\u0021", "greeting=H%69,\\u0026addressee=(World)",
        "greeting=H%69,\\u0026addressee=(World) 2x, https:\\/\\/golang.org\\/favicon.ico 500.5w",
        ",foo\\/,"
    ] }, struct { input: string, want: [string] } { input: "<script type=\"text/javascript\">alert({{.}})</script>", want: [
        "\"\\u003cb\\u003e \\\"foo%\\\" O'Reilly \\u0026bar;\"",
        "\"a[href =~ \\\"//example.com\\\"]#foo\"",
        "\"Hello, \\u003cb\\u003eWorld\\u003c/b\\u003e \\u0026amp;tc!\"", "\" dir=\\\"ltr\\\"\"",
        "c && alert(\"Hello, World!\");", "\"Hello, World & O'Reilly\\u0021\"",
        "\"greeting=H%69,\\u0026addressee=(World)\"",
        "\"greeting=H%69,\\u0026addressee=(World) 2x, https://golang.org/favicon.ico 500.5w\"",
        "\",foo/,\""
    ] }, struct { input: string, want: [string] } { input: "<script type=\"text/template\">{{.}}</script>", want: [
        "&lt;b&gt; &#34;foo%&#34; O&#39;Reilly &amp;bar;",
        "a[href =~ &#34;//example.com&#34;]#foo", "Hello, <b>World</b> &amp;tc!",
        " dir=&#34;ltr&#34;", "c &amp;&amp; alert(&#34;Hello, World!&#34;);",
        "Hello, World &amp; O&#39;Reilly\\u0021", "greeting=H%69,&amp;addressee=(World)",
        "greeting=H%69,&amp;addressee=(World) 2x, https://golang.org/favicon.ico 500.5w", ",foo/,"
    ] }, struct { input: string, want: [string] } { input: "<button onclick='alert(\"{{.}}\")'>", want: [
        "\\u003cb\\u003e \\u0022foo%\\u0022 O\\u0027Reilly \\u0026bar;",
        "a[href =~ \\u0022\\/\\/example.com\\u0022]#foo",
        "Hello, \\u003cb\\u003eWorld\\u003c\\/b\\u003e \\u0026amp;tc!", " dir=\\u0022ltr\\u0022",
        "c \\u0026\\u0026 alert(\\u0022Hello, World!\\u0022);",
        "Hello, World \\u0026 O\\u0027Reilly\\u0021", "greeting=H%69,\\u0026addressee=(World)",
        "greeting=H%69,\\u0026addressee=(World) 2x, https:\\/\\/golang.org\\/favicon.ico 500.5w",
        ",foo\\/,"
    ] }, struct { input: string, want: [string] } { input: "<a href=\"?q={{.}}\">", want: [
        "%3cb%3e%20%22foo%25%22%20O%27Reilly%20%26bar%3b",
        "a%5bhref%20%3d~%20%22%2f%2fexample.com%22%5d%23foo",
        "Hello%2c%20%3cb%3eWorld%3c%2fb%3e%20%26amp%3btc%21", "%20dir%3d%22ltr%22",
        "c%20%26%26%20alert%28%22Hello%2c%20World%21%22%29%3b",
        "Hello%2c%20World%20%26%20O%27Reilly%5cu0021", "greeting=H%69,&amp;addressee=%28World%29",
        "greeting%3dH%2569%2c%26addressee%3d%28World%29%202x%2c%20https%3a%2f%2fgolang.org%2ffavicon.ico%20500.5w",
        ",foo/,"
    ] }, struct { input: string, want: [string] } { input: "<style>body { background: url('?img={{.}}') }</style>", want: [
        "%3cb%3e%20%22foo%25%22%20O%27Reilly%20%26bar%3b",
        "a%5bhref%20%3d~%20%22%2f%2fexample.com%22%5d%23foo",
        "Hello%2c%20%3cb%3eWorld%3c%2fb%3e%20%26amp%3btc%21", "%20dir%3d%22ltr%22",
        "c%20%26%26%20alert%28%22Hello%2c%20World%21%22%29%3b",
        "Hello%2c%20World%20%26%20O%27Reilly%5cu0021", "greeting=H%69,&addressee=%28World%29",
        "greeting%3dH%2569%2c%26addressee%3d%28World%29%202x%2c%20https%3a%2f%2fgolang.org%2ffavicon.ico%20500.5w",
        ",foo/,"
    ] }, struct { input: string, want: [string] } { input: "<img srcset=\"{{.}}\">", want: [
        "#ZgotmplZ", "#ZgotmplZ", "Hello,#ZgotmplZ", " dir=%22ltr%22", "#ZgotmplZ, World!%22%29;",
        "Hello,#ZgotmplZ", "greeting=H%69%2c&amp;addressee=%28World%29",
        "greeting=H%69,&amp;addressee=(World) 2x, https://golang.org/favicon.ico 500.5w",
        "%2cfoo/%2c"
    ] }, struct { input: string, want: [string] } { input: "<img srcset={{.}}>", want: [
        "#ZgotmplZ", "#ZgotmplZ", "Hello,#ZgotmplZ", "&#32;dir&#61;%22ltr%22",
        "#ZgotmplZ,&#32;World!%22%29;", "Hello,#ZgotmplZ",
        "greeting&#61;H%69%2c&amp;addressee&#61;%28World%29",
        "greeting&#61;H%69,&amp;addressee&#61;(World)&#32;2x,&#32;https://golang.org/favicon.ico&#32;500.5w",
        "%2cfoo/%2c"
    ] }, struct { input: string, want: [string] } { input: "<img srcset=\"{{.}} 2x, https://golang.org/ 500.5w\">", want: [
        "#ZgotmplZ", "#ZgotmplZ", "Hello,#ZgotmplZ", " dir=%22ltr%22", "#ZgotmplZ, World!%22%29;",
        "Hello,#ZgotmplZ", "greeting=H%69%2c&amp;addressee=%28World%29",
        "greeting=H%69,&amp;addressee=(World) 2x, https://golang.org/favicon.ico 500.5w",
        "%2cfoo/%2c"
    ] }, struct { input: string, want: [string] } { input: "<img srcset=\"http://godoc.org/ {{.}}, https://golang.org/ 500.5w\">", want: [
        "#ZgotmplZ", "#ZgotmplZ", "Hello,#ZgotmplZ", " dir=%22ltr%22", "#ZgotmplZ, World!%22%29;",
        "Hello,#ZgotmplZ", "greeting=H%69%2c&amp;addressee=%28World%29",
        "greeting=H%69,&amp;addressee=(World) 2x, https://golang.org/favicon.ico 500.5w",
        "%2cfoo/%2c"
    ] }, struct { input: string, want: [string] } { input: "<img srcset=\"http://godoc.org/?q={{.}} 2x, https://golang.org/ 500.5w\">", want: [
        "#ZgotmplZ", "#ZgotmplZ", "Hello,#ZgotmplZ", " dir=%22ltr%22", "#ZgotmplZ, World!%22%29;",
        "Hello,#ZgotmplZ", "greeting=H%69%2c&amp;addressee=%28World%29",
        "greeting=H%69,&amp;addressee=(World) 2x, https://golang.org/favicon.ico 500.5w",
        "%2cfoo/%2c"
    ] }, struct { input: string, want: [string] } { input: "<img srcset=\"http://godoc.org/ 2x, {{.}} 500.5w\">", want: [
        "#ZgotmplZ", "#ZgotmplZ", "Hello,#ZgotmplZ", " dir=%22ltr%22", "#ZgotmplZ, World!%22%29;",
        "Hello,#ZgotmplZ", "greeting=H%69%2c&amp;addressee=%28World%29",
        "greeting=H%69,&amp;addressee=(World) 2x, https://golang.org/favicon.ico 500.5w",
        "%2cfoo/%2c"
    ] }, struct { input: string, want: [string] } { input: "<img srcset=\"http://godoc.org/ 2x, https://golang.org/ {{.}}\">", want: [
        "#ZgotmplZ", "#ZgotmplZ", "Hello,#ZgotmplZ", " dir=%22ltr%22", "#ZgotmplZ, World!%22%29;",
        "Hello,#ZgotmplZ", "greeting=H%69%2c&amp;addressee=%28World%29",
        "greeting=H%69,&amp;addressee=(World) 2x, https://golang.org/favicon.ico 500.5w",
        "%2cfoo/%2c"
    ] }]
    for test in tests {
        let mutable tmpl = must(new("x").parse(test.input))
        let pre = strings::index(test.input, "{{.}}")
        let post = test.input.length() - (pre + 5)
        let mutable b = strings::Builder {}
        for (i, x) in data {
            b.reset()
            {
                let err = tmpl.execute(&b, x)
                if err != nil {
                    t.common.errorf("%q with %v: %s", test.input, x, err)
                    continue
                }
            }
            {
                let want = test.want[i]
                let got = b.string()[pre..<b.len() - post]
                if want != got {
                    t.common.errorf("%q with %v:\nwant\n\t%q,\ngot\n\t%q\n", test.input, x, want, got)
                    continue
                }
            }
        }
    }
}

// Test that we print using the String method. Was issue 3073.
struct MyStringer {
    v: integer,
}

export function (s: &MyStringer).string() -> string {
    return fmt::sprintf("string=%d", s.v)
}

struct Errorer {
    v: integer,
}

export function (s: &Errorer).error() -> string {
    return fmt::sprintf("error=%d", s.v)
}

export function test_stringer(mutable t: &testing::T) {
    let s = &MyStringer { v: 3 }
    let mutable b = &strings::Builder {}
    let mutable tmpl = must(new("x").parse("{{.}}"))
    {
        let err = tmpl.execute(b, s)
        if err != nil {
            t.common.fatal(err)
        }
    }
    let mutable expect = "string=3"
    if b.string() != expect {
        t.common.errorf("expected %q got %q", expect, b.string())
    }
    let e = &Errorer { v: 7 }
    b.reset()
    {
        let err = tmpl.execute(b, e)
        if err != nil {
            t.common.fatal(err)
        }
    }
    expect = "error=7"
    if b.string() != expect {
        t.common.errorf("expected %q got %q", expect, b.string())
    }
}

// https://golang.org/issue/5982
export function test_escaping_nil_nonempty_interfaces(mutable t: &testing::T) {
    let mutable tmpl = must(new("x").parse("{{.E}}"))
    let mutable got = &bytes::Buffer {}
    let test_data = struct { export e: Error } {}
    tmpl.execute(got, test_data)
    let mutable want = &bytes::Buffer {}
    let data = struct { export e: any } {}
    tmpl.execute(want, data)
    if not bytes::equal(want.bytes(), got.bytes()) {
        t.common.errorf("expected %q got %q", want.bytes() as string, got.bytes() as string)
    }
}
