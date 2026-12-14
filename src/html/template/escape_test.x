// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/html/template/escape_test.go
module template

import bytes
import encoding.json
import fmt
import internal.testenv
import os
import strings
import testing
import text.template
import text.template.parse

struct BadMarshaler {}

export function (x: &BadMarshaler).marshal_json() -> ([byte], Error) {
    return ("{ foo: 'not quite valid JSON' }" as [byte], nil)
}

struct GoodMarshaler {}

export function (x: &GoodMarshaler).marshal_json() -> ([byte], Error) {
    return ("{ \"<foo>\": \"O'Reilly\" }" as [byte], nil)
}

export function test_escape(mutable t: &testing::T) {
    let mutable data = struct { export f: boolean, export t: boolean, export c: string, export g: string, export h: string, export i: string, export a: [string], export e: [string], export b: json::Marshaler, export m: json::Marshaler, export n: integer, export u: any, export z: &integer, export w: HTML } {
        f: false,
        t: true,
        c: "<Cincinnati>",
        g: "<Goodbye>",
        h: "<Hello>",
        a: ["<a>", "<b>"],
        e: [],
        n: 42,
        b: &BadMarshaler {},
        m: &GoodMarshaler {},
        u: nil,
        z: nil,
        w: "&iexcl;<b class=\"foo\">Hello</b>, <textarea>O'World</textarea>!" as HTML,
        i: "${ asd `` }",
    }
    let pdata = &data
    let tests: [struct { name: string, input: string, output: string }] = [
        struct { name: string, input: string, output: string } { name: "if", input: "{{if .T}}Hello{{end}}, {{.C}}!", output: "Hello, &lt;Cincinnati&gt;!" },
        struct { name: string, input: string, output: string } { name: "else", input: "{{if .F}}{{.H}}{{else}}{{.G}}{{end}}!", output: "&lt;Goodbye&gt;!" },
        struct { name: string, input: string, output: string } { name: "overescaping1", input: "Hello, {{.C | html}}!", output: "Hello, &lt;Cincinnati&gt;!" },
        struct { name: string, input: string, output: string } { name: "overescaping2", input: "Hello, {{html .C}}!", output: "Hello, &lt;Cincinnati&gt;!" },
        struct { name: string, input: string, output: string } { name: "overescaping3", input: "{{with .C}}{{$msg := .}}Hello, {{$msg}}!{{end}}", output: "Hello, &lt;Cincinnati&gt;!" },
        struct { name: string, input: string, output: string } { name: "assignment", input: "{{if $x := .H}}{{$x}}{{end}}", output: "&lt;Hello&gt;" },
        struct { name: string, input: string, output: string } { name: "withBody", input: "{{with .H}}{{.}}{{end}}", output: "&lt;Hello&gt;" },
        struct { name: string, input: string, output: string } { name: "withElse", input: "{{with .E}}{{.}}{{else}}{{.H}}{{end}}", output: "&lt;Hello&gt;" },
        struct { name: string, input: string, output: string } { name: "rangeBody", input: "{{range .A}}{{.}}{{end}}", output: "&lt;a&gt;&lt;b&gt;" },
        struct { name: string, input: string, output: string } { name: "rangeElse", input: "{{range .E}}{{.}}{{else}}{{.H}}{{end}}", output: "&lt;Hello&gt;" },
        struct { name: string, input: string, output: string } { name: "nonStringValue", input: "{{.T}}", output: "true" },
        struct { name: string, input: string, output: string } { name: "untypedNilValue", input: "{{.U}}", output: "" },
        struct { name: string, input: string, output: string } { name: "typedNilValue", input: "{{.Z}}", output: "&lt;nil&gt;" },
        struct { name: string, input: string, output: string } { name: "constant", input: "<a href=\"/search?q={{\"'a<b'\"}}\">", output: "<a href=\"/search?q=%27a%3cb%27\">" },
        struct { name: string, input: string, output: string } { name: "multipleAttrs", input: "<a b=1 c={{.H}}>", output: "<a b=1 c=&lt;Hello&gt;>" },
        struct { name: string, input: string, output: string } { name: "urlStartRel", input: "<a href='{{\"/foo/bar?a=b&c=d\"}}'>", output: "<a href='/foo/bar?a=b&amp;c=d'>" },
        struct { name: string, input: string, output: string } { name: "urlStartAbsOk", input: "<a href='{{\"http://example.com/foo/bar?a=b&c=d\"}}'>", output: "<a href='http://example.com/foo/bar?a=b&amp;c=d'>" },
        struct { name: string, input: string, output: string } { name: "protocolRelativeURLStart", input: "<a href='{{\"//example.com:8000/foo/bar?a=b&c=d\"}}'>", output: "<a href='//example.com:8000/foo/bar?a=b&amp;c=d'>" },
        struct { name: string, input: string, output: string } { name: "pathRelativeURLStart", input: "<a href=\"{{\"/javascript:80/foo/bar\"}}\">", output: "<a href=\"/javascript:80/foo/bar\">" },
        struct { name: string, input: string, output: string } { name: "dangerousURLStart", input: "<a href='{{\"javascript:alert(%22pwned%22)\"}}'>", output: "<a href='#ZgotmplZ'>" },
        struct { name: string, input: string, output: string } { name: "dangerousURLStart2", input: "<a href='  {{\"javascript:alert(%22pwned%22)\"}}'>", output: "<a href='  #ZgotmplZ'>" },
        struct { name: string, input: string, output: string } { name: "nonHierURL", input: "<a href={{\"mailto:Muhammed \\\"The Greatest\\\" Ali <m.ali@example.com>\"}}>", output: "<a href=mailto:Muhammed%20%22The%20Greatest%22%20Ali%20%3cm.ali@example.com%3e>" },
        struct { name: string, input: string, output: string } { name: "urlPath", input: "<a href='http://{{\"javascript:80\"}}/foo'>", output: "<a href='http://javascript:80/foo'>" },
        struct { name: string, input: string, output: string } { name: "urlQuery", input: "<a href='/search?q={{.H}}'>", output: "<a href='/search?q=%3cHello%3e'>" },
        struct { name: string, input: string, output: string } { name: "urlFragment", input: "<a href='/faq#{{.H}}'>", output: "<a href='/faq#%3cHello%3e'>" },
        struct { name: string, input: string, output: string } { name: "urlBranch", input: "<a href=\"{{if .F}}/foo?a=b{{else}}/bar{{end}}\">", output: "<a href=\"/bar\">" },
        struct { name: string, input: string, output: string } { name: "urlBranchConflictMoot", input: "<a href=\"{{if .T}}/foo?a={{else}}/bar#{{end}}{{.C}}\">", output: "<a href=\"/foo?a=%3cCincinnati%3e\">" },
        struct { name: string, input: string, output: string } { name: "jsStrValue", input: "<button onclick='alert({{.H}})'>", output: "<button onclick='alert(&#34;\\u003cHello\\u003e&#34;)'>" },
        struct { name: string, input: string, output: string } { name: "jsNumericValue", input: "<button onclick='alert({{.N}})'>", output: "<button onclick='alert( 42 )'>" },
        struct { name: string, input: string, output: string } { name: "jsBoolValue", input: "<button onclick='alert({{.T}})'>", output: "<button onclick='alert( true )'>" },
        struct { name: string, input: string, output: string } { name: "jsNilValueTyped", input: "<button onclick='alert(typeof{{.Z}})'>", output: "<button onclick='alert(typeof null )'>" },
        struct { name: string, input: string, output: string } { name: "jsNilValueUntyped", input: "<button onclick='alert(typeof{{.U}})'>", output: "<button onclick='alert(typeof null )'>" },
        struct { name: string, input: string, output: string } { name: "jsObjValue", input: "<button onclick='alert({{.A}})'>", output: "<button onclick='alert([&#34;\\u003ca\\u003e&#34;,&#34;\\u003cb\\u003e&#34;])'>" },
        struct { name: string, input: string, output: string } { name: "jsObjValueScript", input: "<script>alert({{.A}})</script>", output: "<script>alert([\"\\u003ca\\u003e\",\"\\u003cb\\u003e\"])</script>" },
        struct { name: string, input: string, output: string } { name: "scriptTypeSpace", input: "<script type=\" \">{{.H}}</script>", output: "<script type=\" \">\"\\u003cHello\\u003e\"</script>" },
        struct { name: string, input: string, output: string } { name: "scriptTypeTab", input: "<script type=\"\t\">{{.H}}</script>", output: "<script type=\"\t\">\"\\u003cHello\\u003e\"</script>" },
        struct { name: string, input: string, output: string } { name: "scriptTypeEmpty", input: "<script type=\"\">{{.H}}</script>", output: "<script type=\"\">\"\\u003cHello\\u003e\"</script>" },
        struct { name: string, input: string, output: string } { name: "jsObjValueNotOverEscaped", input: "<button onclick='alert({{.A | html}})'>", output: "<button onclick='alert([&#34;\\u003ca\\u003e&#34;,&#34;\\u003cb\\u003e&#34;])'>" },
        struct { name: string, input: string, output: string } { name: "jsStr", input: "<button onclick='alert(&quot;{{.H}}&quot;)'>", output: "<button onclick='alert(&quot;\\u003cHello\\u003e&quot;)'>" },
        struct { name: string, input: string, output: string } { name: "badMarshaler", input: "<button onclick='alert(1/{{.B}}in numbers)'>", output: "<button onclick='alert(1/ /* json: error calling MarshalJSON for type *template.badMarshaler: invalid character &#39;f&#39; looking for beginning of object key string */null in numbers)'>" },
        struct { name: string, input: string, output: string } { name: "jsMarshaler", input: "<button onclick='alert({{.M}})'>", output: "<button onclick='alert({&#34;\\u003cfoo\\u003e&#34;:&#34;O&#39;Reilly&#34;})'>" },
        struct { name: string, input: string, output: string } { name: "jsStrNotUnderEscaped", input: "<button onclick='alert({{.C | urlquery}})'>", output: "<button onclick='alert(&#34;%3CCincinnati%3E&#34;)'>" },
        struct { name: string, input: string, output: string } { name: "jsRe", input: "<button onclick='alert(/{{\"foo+bar\"}}/.test(\"\"))'>", output: "<button onclick='alert(/foo\\u002bbar/.test(\"\"))'>" },
        struct { name: string, input: string, output: string } { name: "jsReBlank", input: "<script>alert(/{{\"\"}}/.test(\"\"));</script>", output: "<script>alert(/(?:)/.test(\"\"));</script>" },
        struct { name: string, input: string, output: string } { name: "jsReAmbigOk", input: "<script>{{if true}}var x = 1{{end}}</script>", output: "<script>var x = 1</script>" },
        struct { name: string, input: string, output: string } { name: "styleBidiKeywordPassed", input: "<p style=\"dir: {{\"ltr\"}}\">", output: "<p style=\"dir: ltr\">" },
        struct { name: string, input: string, output: string } { name: "styleBidiPropNamePassed", input: "<p style=\"border-{{\"left\"}}: 0; border-{{\"right\"}}: 1in\">", output: "<p style=\"border-left: 0; border-right: 1in\">" },
        struct { name: string, input: string, output: string } { name: "styleExpressionBlocked", input: "<p style=\"width: {{\"expression(alert(1337))\"}}\">", output: "<p style=\"width: ZgotmplZ\">" },
        struct { name: string, input: string, output: string } { name: "styleTagSelectorPassed", input: "<style>{{\"p\"}} { color: pink }</style>", output: "<style>p { color: pink }</style>" },
        struct { name: string, input: string, output: string } { name: "styleIDPassed", input: "<style>p{{\"#my-ID\"}} { font: Arial }</style>", output: "<style>p#my-ID { font: Arial }</style>" },
        struct { name: string, input: string, output: string } { name: "styleClassPassed", input: "<style>p{{\".my_class\"}} { font: Arial }</style>", output: "<style>p.my_class { font: Arial }</style>" },
        struct { name: string, input: string, output: string } { name: "styleQuantityPassed", input: "<a style=\"left: {{\"2em\"}}; top: {{0}}\">", output: "<a style=\"left: 2em; top: 0\">" },
        struct { name: string, input: string, output: string } { name: "stylePctPassed", input: "<table style=width:{{\"100%\"}}>", output: "<table style=width:100%>" },
        struct { name: string, input: string, output: string } { name: "styleColorPassed", input: "<p style=\"color: {{\"#8ff\"}}; background: {{\"#000\"}}\">", output: "<p style=\"color: #8ff; background: #000\">" },
        struct { name: string, input: string, output: string } { name: "styleObfuscatedExpressionBlocked", input: "<p style=\"width: {{\"  e\\\\78preS\\x00Sio/**/n(alert(1337))\"}}\">", output: "<p style=\"width: ZgotmplZ\">" },
        struct { name: string, input: string, output: string } { name: "styleMozBindingBlocked", input: "<p style=\"{{\"-moz-binding(alert(1337))\"}}: ...\">", output: "<p style=\"ZgotmplZ: ...\">" },
        struct { name: string, input: string, output: string } { name: "styleObfuscatedMozBindingBlocked", input: "<p style=\"{{\"  -mo\\\\7a-B\\x00I/**/nding(alert(1337))\"}}: ...\">", output: "<p style=\"ZgotmplZ: ...\">" },
        struct { name: string, input: string, output: string } { name: "styleFontNameString", input: "<p style='font-family: \"{{\"Times New Roman\"}}\"'>", output: "<p style='font-family: \"Times New Roman\"'>" },
        struct { name: string, input: string, output: string } { name: "styleFontNameString", input: "<p style='font-family: \"{{\"Times New Roman\"}}\", \"{{\"sans-serif\"}}\"'>", output: "<p style='font-family: \"Times New Roman\", \"sans-serif\"'>" },
        struct { name: string, input: string, output: string } { name: "styleFontNameUnquoted", input: "<p style='font-family: {{\"Times New Roman\"}}'>", output: "<p style='font-family: Times New Roman'>" },
        struct { name: string, input: string, output: string } { name: "styleURLQueryEncoded", input: "<p style=\"background: url(/img?name={{\"O'Reilly Animal(1)<2>.png\"}})\">", output: "<p style=\"background: url(/img?name=O%27Reilly%20Animal%281%29%3c2%3e.png)\">" },
        struct { name: string, input: string, output: string } { name: "styleQuotedURLQueryEncoded", input: "<p style=\"background: url('/img?name={{\"O'Reilly Animal(1)<2>.png\"}}')\">", output: "<p style=\"background: url('/img?name=O%27Reilly%20Animal%281%29%3c2%3e.png')\">" },
        struct { name: string, input: string, output: string } { name: "styleStrQueryEncoded", input: "<p style=\"background: '/img?name={{\"O'Reilly Animal(1)<2>.png\"}}'\">", output: "<p style=\"background: '/img?name=O%27Reilly%20Animal%281%29%3c2%3e.png'\">" },
        struct { name: string, input: string, output: string } { name: "styleURLBadProtocolBlocked", input: "<a style=\"background: url('{{\"javascript:alert(1337)\"}}')\">", output: "<a style=\"background: url('#ZgotmplZ')\">" },
        struct { name: string, input: string, output: string } { name: "styleStrBadProtocolBlocked", input: "<a style=\"background: '{{\"vbscript:alert(1337)\"}}'\">", output: "<a style=\"background: '#ZgotmplZ'\">" },
        struct { name: string, input: string, output: string } { name: "styleStrEncodedProtocolEncoded", input: "<a style=\"background: '{{\"javascript\\\\3a alert(1337)\"}}'\">", output: "<a style=\"background: 'javascript\\\\3a alert\\28 1337\\29 '\">" },
        struct { name: string, input: string, output: string } { name: "styleURLGoodProtocolPassed", input: "<a style=\"background: url('{{\"http://oreilly.com/O'Reilly Animals(1)<2>;{}.html\"}}')\">", output: "<a style=\"background: url('http://oreilly.com/O%27Reilly%20Animals%281%29%3c2%3e;%7b%7d.html')\">" },
        struct { name: string, input: string, output: string } { name: "styleStrGoodProtocolPassed", input: "<a style=\"background: '{{\"http://oreilly.com/O'Reilly Animals(1)<2>;{}.html\"}}'\">", output: "<a style=\"background: 'http\\3a\\2f\\2foreilly.com\\2fO\\27Reilly Animals\\28 1\\29\\3c 2\\3e\\3b\\7b\\7d.html'\">" },
        struct { name: string, input: string, output: string } { name: "styleURLEncodedForHTMLInAttr", input: "<a style=\"background: url('{{\"/search?img=foo&size=icon\"}}')\">", output: "<a style=\"background: url('/search?img=foo&amp;size=icon')\">" },
        struct { name: string, input: string, output: string } { name: "styleURLNotEncodedForHTMLInCdata", input: "<style>body { background: url('{{\"/search?img=foo&size=icon\"}}') }</style>", output: "<style>body { background: url('/search?img=foo&size=icon') }</style>" },
        struct { name: string, input: string, output: string } { name: "styleURLMixedCase", input: "<p style=\"background: URL(#{{.H}})\">", output: "<p style=\"background: URL(#%3cHello%3e)\">" },
        struct { name: string, input: string, output: string } { name: "stylePropertyPairPassed", input: "<a style='{{\"color: red\"}}'>", output: "<a style='color: red'>" },
        struct { name: string, input: string, output: string } { name: "styleStrSpecialsEncoded", input: "<a style=\"font-family: '{{\"/**/'\\\";:// \\\\\"}}', &quot;{{\"/**/'\\\";:// \\\\\"}}&quot;\">", output: "<a style=\"font-family: '\\2f**\\2f\\27\\22\\3b\\3a\\2f\\2f  \\\\', &quot;\\2f**\\2f\\27\\22\\3b\\3a\\2f\\2f  \\\\&quot;\">" },
        struct { name: string, input: string, output: string } { name: "styleURLSpecialsEncoded", input: "<a style=\"border-image: url({{\"/**/'\\\";:// \\\\\"}}), url(&quot;{{\"/**/'\\\";:// \\\\\"}}&quot;), url('{{\"/**/'\\\";:// \\\\\"}}'), 'http://www.example.com/?q={{\"/**/'\\\";:// \\\\\"}}''\">", output: "<a style=\"border-image: url(/**/%27%22;://%20%5c), url(&quot;/**/%27%22;://%20%5c&quot;), url('/**/%27%22;://%20%5c'), 'http://www.example.com/?q=%2f%2a%2a%2f%27%22%3b%3a%2f%2f%20%5c''\">" },
        struct { name: string, input: string, output: string } { name: "HTML comment", input: "<b>Hello, <!-- name of world -->{{.C}}</b>", output: "<b>Hello, &lt;Cincinnati&gt;</b>" },
        struct { name: string, input: string, output: string } { name: "HTML comment not first < in text node.", input: "<<!-- -->!--", output: "&lt;!--" },
        struct { name: string, input: string, output: string } { name: "HTML normalization 1", input: "a < b", output: "a &lt; b" },
        struct { name: string, input: string, output: string } { name: "HTML normalization 2", input: "a << b", output: "a &lt;&lt; b" },
        struct { name: string, input: string, output: string } { name: "HTML normalization 3", input: "a<<!-- --><!-- -->b", output: "a&lt;b" },
        struct { name: string, input: string, output: string } { name: "HTML doctype not normalized", input: "<!DOCTYPE html>Hello, World!", output: "<!DOCTYPE html>Hello, World!" },
        struct { name: string, input: string, output: string } { name: "HTML doctype not case-insensitive", input: "<!doCtYPE htMl>Hello, World!", output: "<!doCtYPE htMl>Hello, World!" },
        struct { name: string, input: string, output: string } { name: "No doctype injection", input: "<!{{\"DOCTYPE\"}}", output: "&lt;!DOCTYPE" },
        struct { name: string, input: string, output: string } { name: "Split HTML comment", input: "<b>Hello, <!-- name of {{if .T}}city -->{{.C}}{{else}}world -->{{.W}}{{end}}</b>", output: "<b>Hello, &lt;Cincinnati&gt;</b>" },
        struct { name: string, input: string, output: string } { name: "JS line comment", input: "<script>for (;;) { if (c()) break// foo not a label\n" + "foo({{.T}});}</script>", output: "<script>for (;;) { if (c()) break\n" + "foo( true );}</script>" },
        struct { name: string, input: string, output: string } { name: "JS multiline block comment", input: "<script>for (;;) { if (c()) break/* foo not a label\n" + " */foo({{.T}});}</script>", output: "<script>for (;;) { if (c()) break\n" + "foo( true );}</script>" },
        struct { name: string, input: string, output: string } { name: "JS single-line block comment", input: "<script>for (;;) {\n" + "if (c()) break/* foo a label */foo;" + "x({{.T}});}</script>", output: "<script>for (;;) {\n" + "if (c()) break foo;" + "x( true );}</script>" },
        struct { name: string, input: string, output: string } { name: "JS block comment flush with mathematical division", input: "<script>var a/*b*//c\nd</script>", output: "<script>var a /c\nd</script>" },
        struct { name: string, input: string, output: string } { name: "JS mixed comments", input: "<script>var a/*b*///c\nd</script>", output: "<script>var a \nd</script>" },
        struct { name: string, input: string, output: string } { name: "JS HTML-like comments", input: "<script>before <!-- beep\nbetween\nbefore-->boop\n</script>", output: "<script>before \nbetween\nbefore\n</script>" },
        struct { name: string, input: string, output: string } { name: "JS hashbang comment", input: "<script>#! beep\n</script>", output: "<script>\n</script>" },
        struct { name: string, input: string, output: string } { name: "Special tags in <script> string literals", input: "<script>var a = \"asd < 123 <!-- 456 < fgh <script jkl < 789 </script\"</script>", output: "<script>var a = \"asd < 123 \\x3C!-- 456 < fgh \\x3Cscript jkl < 789 \\x3C/script\"</script>" },
        struct { name: string, input: string, output: string } { name: "Special tags in <script> string literals (mixed case)", input: "<script>var a = \"<!-- <ScripT </ScripT\"</script>", output: "<script>var a = \"\\x3C!-- \\x3CScripT \\x3C/ScripT\"</script>" },
        struct { name: string, input: string, output: string } { name: "Special tags in <script> regex literals (mixed case)", input: "<script>var a = /<!-- <ScripT </ScripT/</script>", output: "<script>var a = /\\x3C!-- \\x3CScripT \\x3C/ScripT/</script>" },
        struct { name: string, input: string, output: string } { name: "CSS comments", input: "<style>p// paragraph\n" + "{border: 1px/* color */{{\"#00f\"}}}</style>", output: "<style>p\n" + "{border: 1px #00f}</style>" },
        struct { name: string, input: string, output: string } { name: "JS attr block comment", input: "<a onclick=\"f(&quot;&quot;); /* alert({{.H}}) */\">", output: "<a onclick=\"f(&quot;&quot;); /* alert() */\">" },
        struct { name: string, input: string, output: string } { name: "JS attr line comment", input: "<a onclick=\"// alert({{.G}})\">", output: "<a onclick=\"// alert()\">" },
        struct { name: string, input: string, output: string } { name: "CSS attr block comment", input: "<a style=\"/* color: {{.H}} */\">", output: "<a style=\"/* color:  */\">" },
        struct { name: string, input: string, output: string } { name: "CSS attr line comment", input: "<a style=\"// color: {{.G}}\">", output: "<a style=\"// color: \">" },
        struct { name: string, input: string, output: string } { name: "HTML substitution commented out", input: "<p><!-- {{.H}} --></p>", output: "<p></p>" },
        struct { name: string, input: string, output: string } { name: "Comment ends flush with start", input: "<!--{{.}}--><script>/*{{.}}*///{{.}}\n</script><style>/*{{.}}*///{{.}}\n</style><a onclick='/*{{.}}*///{{.}}' style='/*{{.}}*///{{.}}'>", output: "<script> \n</script><style> \n</style><a onclick='/**///' style='/**///'>" },
        struct { name: string, input: string, output: string } { name: "typed HTML in text", input: "{{.W}}", output: "&iexcl;<b class=\"foo\">Hello</b>, <textarea>O'World</textarea>!" },
        struct { name: string, input: string, output: string } { name: "typed HTML in attribute", input: "<div title=\"{{.W}}\">", output: "<div title=\"&iexcl;Hello, O&#39;World!\">" },
        struct { name: string, input: string, output: string } { name: "typed HTML in script", input: "<button onclick=\"alert({{.W}})\">", output: "<button onclick=\"alert(&#34;\\u0026iexcl;\\u003cb class=\\&#34;foo\\&#34;\\u003eHello\\u003c/b\\u003e, \\u003ctextarea\\u003eO&#39;World\\u003c/textarea\\u003e!&#34;)\">" },
        struct { name: string, input: string, output: string } { name: "typed HTML in RCDATA", input: "<textarea>{{.W}}</textarea>", output: "<textarea>&iexcl;&lt;b class=&#34;foo&#34;&gt;Hello&lt;/b&gt;, &lt;textarea&gt;O&#39;World&lt;/textarea&gt;!</textarea>" },
        struct { name: string, input: string, output: string } { name: "range in textarea", input: "<textarea>{{range .A}}{{.}}{{end}}</textarea>", output: "<textarea>&lt;a&gt;&lt;b&gt;</textarea>" },
        struct { name: string, input: string, output: string } { name: "No tag injection", input: "{{\"10$\"}}<{{\"script src,evil.org/pwnd.js\"}}...", output: "10$&lt;script src,evil.org/pwnd.js..." },
        struct { name: string, input: string, output: string } { name: "No comment injection", input: "<{{\"!--\"}}", output: "&lt;!--" },
        struct { name: string, input: string, output: string } { name: "No RCDATA end tag injection", input: "<textarea><{{\"/textarea \"}}...</textarea>", output: "<textarea>&lt;/textarea ...</textarea>" },
        struct { name: string, input: string, output: string } { name: "optional attrs", input: "<img class=\"{{\"iconClass\"}}\"" + "{{if .T}} id=\"{{\"<iconId>\"}}\"{{end}}" + " src=" + "{{if .T}}\"?{{\"<iconPath>\"}}\"" + "{{else}}\"images/cleardot.gif\"{{end}}" + "{{if .T}}title=\"{{\"<title>\"}}\"{{end}}" + " alt=\"" + "{{if .T}}{{\"<alt>\"}}" + "{{else}}{{if .F}}{{\"<title>\"}}{{end}}" + "{{end}}\"" + ">", output: "<img class=\"iconClass\" id=\"&lt;iconId&gt;\" src=\"?%3ciconPath%3e\"title=\"&lt;title&gt;\" alt=\"&lt;alt&gt;\">" },
        struct { name: string, input: string, output: string } { name: "conditional valueless attr name", input: "<input{{if .T}} checked{{end}} name=n>", output: "<input checked name=n>" },
        struct { name: string, input: string, output: string } { name: "conditional dynamic valueless attr name 1", input: "<input{{if .T}} {{\"checked\"}}{{end}} name=n>", output: "<input checked name=n>" },
        struct { name: string, input: string, output: string } { name: "conditional dynamic valueless attr name 2", input: "<input {{if .T}}{{\"checked\"}} {{end}}name=n>", output: "<input checked name=n>" },
        struct { name: string, input: string, output: string } { name: "dynamic attribute name", input: "<img on{{\"load\"}}=\"alert({{\"loaded\"}})\">", output: "<img onload=\"alert(&#34;loaded&#34;)\">" },
        struct { name: string, input: string, output: string } { name: "bad dynamic attribute name 1", input: "<input {{\"onchange\"}}=\"{{\"doEvil()\"}}\">", output: "<input ZgotmplZ=\"doEvil()\">" },
        struct { name: string, input: string, output: string } { name: "bad dynamic attribute name 2", input: "<div {{\"sTyle\"}}=\"{{\"color: expression(alert(1337))\"}}\">", output: "<div ZgotmplZ=\"color: expression(alert(1337))\">" },
        struct { name: string, input: string, output: string } { name: "bad dynamic attribute name 3", input: "<img {{\"src\"}}=\"{{\"javascript:doEvil()\"}}\">", output: "<img ZgotmplZ=\"javascript:doEvil()\">" },
        struct { name: string, input: string, output: string } { name: "bad dynamic attribute name 4", input: "<input checked {{\"\"}}=\"Whose value am I?\">", output: "<input checked ZgotmplZ=\"Whose value am I?\">" },
        struct { name: string, input: string, output: string } { name: "dynamic element name", input: "<h{{3}}><table><t{{\"head\"}}>...</h{{3}}>", output: "<h3><table><thead>...</h3>" },
        struct { name: string, input: string, output: string } { name: "bad dynamic element name", input: "<{{\"script\"}}>{{\"doEvil()\"}}</{{\"script\"}}>", output: "&lt;script>doEvil()&lt;/script>" },
        struct { name: string, input: string, output: string } { name: "srcset bad URL in second position", input: "<img srcset=\"{{\"/not-an-image#,javascript:alert(1)\"}}\">", output: "<img srcset=\"/not-an-image#,#ZgotmplZ\">" },
        struct { name: string, input: string, output: string } { name: "srcset buffer growth", input: "<img srcset={{\",,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,\"}}>", output: "<img srcset=,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,,>" },
        struct { name: string, input: string, output: string } { name: "unquoted empty attribute value (plaintext)", input: "<p name={{.U}}>", output: "<p name=ZgotmplZ>" },
        struct { name: string, input: string, output: string } { name: "unquoted empty attribute value (url)", input: "<p href={{.U}}>", output: "<p href=ZgotmplZ>" },
        struct { name: string, input: string, output: string } { name: "quoted empty attribute value", input: "<p name=\"{{.U}}\">", output: "<p name=\"\">" },
        struct { name: string, input: string, output: string } { name: "JS template lit special characters", input: "<script>var a = `{{.I}}`</script>", output: "<script>var a = `\\u0024\\u007b asd \\u0060\\u0060 \\u007d`</script>" },
        struct { name: string, input: string, output: string } { name: "JS template lit special characters, nested lit", input: "<script>var a = `${ `{{.I}}` }`</script>", output: "<script>var a = `${ `\\u0024\\u007b asd \\u0060\\u0060 \\u007d` }`</script>" },
        struct { name: string, input: string, output: string } { name: "JS template lit, nested JS", input: "<script>var a = `${ var a = \"{{\"a \\\" d\"}}\" }`</script>", output: "<script>var a = `${ var a = \"a \\u0022 d\" }`</script>" },
        struct { name: string, input: string, output: string } { name: "meta content attribute url", input: "<meta http-equiv=\"refresh\" content=\"asd; url={{\"javascript:alert(1)\"}}; asd; url={{\"vbscript:alert(1)\"}}; asd\">", output: "<meta http-equiv=\"refresh\" content=\"asd; url=#ZgotmplZ; asd; url=#ZgotmplZ; asd\">" },
        struct { name: string, input: string, output: string } { name: "meta content string", input: "<meta http-equiv=\"refresh\" content=\"{{\"asd: 123\"}}\">", output: "<meta http-equiv=\"refresh\" content=\"asd: 123\">" },
        struct { name: string, input: string, output: string } { name: "meta content url with whitespace before equals", input: "<meta http-equiv=\"refresh\" content=\"0;url ={{\"javascript:alert(1)\"}}\">", output: "<meta http-equiv=\"refresh\" content=\"0;url =#ZgotmplZ\">" },
        struct { name: string, input: string, output: string } { name: "meta content url with tab before equals", input: "<meta http-equiv=\"refresh\" content=\"0;url\t={{\"javascript:alert(1)\"}}\">", output: "<meta http-equiv=\"refresh\" content=\"0;url\t=#ZgotmplZ\">" },
        struct { name: string, input: string, output: string } { name: "meta content url with space after equals", input: "<meta http-equiv=\"refresh\" content=\"0;url= {{\"javascript:alert(1)\"}}\">", output: "<meta http-equiv=\"refresh\" content=\"0;url= #ZgotmplZ\">" },
        struct { name: string, input: string, output: string } { name: "meta content url with whitespace both sides of equals", input: "<meta http-equiv=\"refresh\" content=\"0;url \t= {{\"javascript:alert(1)\"}}\">", output: "<meta http-equiv=\"refresh\" content=\"0;url \t= #ZgotmplZ\">" }
    ]
    for test in tests {
        t.run(test.name, function(mutable t: &testing::T) {
            let mutable tmpl = new(test.name)
            tmpl = must(tmpl.parse(test.input))
            if tmpl.tree != tmpl.text.tree {
                t.common.fatalf("%s: tree not set properly", test.name)
            }
            let mutable b = &strings::Builder {}
            {
                let err = tmpl.execute(b, data)
                if err != nil {
                    t.common.fatalf("%s: template execution failed: %s", test.name, err)
                }
            }
            {
                let w = test.output
                let g = b.string()
                if w != g {
                    t.common.fatalf("%s: escaped output: want\n\t%q\ngot\n\t%q", test.name, w, g)
                }
            }
            b.reset()
            {
                let err = tmpl.execute(b, pdata)
                if err != nil {
                    t.common.fatalf("%s: template execution failed for pointer: %s", test.name, err)
                }
            }
            {
                let w = test.output
                let g = b.string()
                if w != g {
                    t.common.fatalf("%s: escaped output for pointer: want\n\t%q\ngot\n\t%q", test.name, w, g)
                }
            }
            if tmpl.tree != tmpl.text.tree {
                t.common.fatalf("%s: tree mismatch", test.name)
            }
        })
    }
}

export function test_escape_map(mutable t: &testing::T) {
    let data = { "html": "<h1>Hi!</h1>", "urlquery": "http://www.foo.com/index.html?title=main" }
    for test in [struct { desc: string, input: string, output: string } { desc: "field with predefined escaper name 1", input: "{{.html | print}}", output: "&lt;h1&gt;Hi!&lt;/h1&gt;" }, struct { desc: string, input: string, output: string } { desc: "field with predefined escaper name 2", input: "{{.urlquery | print}}", output: "http://www.foo.com/index.html?title=main" }] {
        let mutable tmpl = must(new("").parse(test.input))
        let mutable b = &strings::Builder {}
        {
            let err = tmpl.execute(b, data)
            if err != nil {
                t.common.errorf("%s: template execution failed: %s", test.desc, err)
                continue
            }
        }
        {
            let w = test.output
            let g = b.string()
            if w != g {
                t.common.errorf("%s: escaped output: want\n\t%q\ngot\n\t%q", test.desc, w, g)
                continue
            }
        }
    }
}

export function test_escape_set(mutable t: &testing::T) {
    struct DataItem {
        export children: [&DataItem],
        export x: string,
    }
    let data = DataItem { children: [&DataItem { "foo" }, &DataItem { "<bar>" }, &DataItem { [&DataItem { "baz" }] }] }
    let tests: [struct { inputs: {string: string}, want: string }] = [
        struct { inputs: {string: string}, want: string } { inputs: { "main": "" }, want: "" },
        struct { inputs: {string: string}, want: string } { inputs: { "main": "Hello, {{template \"helper\"}}!", "helper": "{{\"<World>\"}}" }, want: "Hello, &lt;World&gt;!" },
        struct { inputs: {string: string}, want: string } { inputs: { "main": "<a onclick='a = {{template \"helper\"}};'>", "helper": "{{\"<a>\"}}<b" }, want: "<a onclick='a = &#34;\\u003ca\\u003e&#34;<b;'>" },
        struct { inputs: {string: string}, want: string } { inputs: { "main": "{{range .Children}}{{template \"main\" .}}{{else}}{{.X}} {{end}}" }, want: "foo &lt;bar&gt; baz " },
        struct { inputs: {string: string}, want: string } { inputs: { "main": "{{template \"helper\" .}}", "helper": "{{if .Children}}<ul>{{range .Children}}<li>{{template \"main\" .}}</li>{{end}}</ul>{{else}}{{.X}}{{end}}" }, want: "<ul><li>foo</li><li>&lt;bar&gt;</li><li><ul><li>baz</li></ul></li></ul>" },
        struct { inputs: {string: string}, want: string } { inputs: { "main": "<blockquote>{{range .Children}}{{template \"helper\" .}}{{end}}</blockquote>", "helper": "{{if .Children}}{{template \"main\" .}}{{else}}{{.X}}<br>{{end}}" }, want: "<blockquote>foo<br>&lt;bar&gt;<br><blockquote>baz<br></blockquote></blockquote>" },
        struct { inputs: {string: string}, want: string } { inputs: { "main": "<button onclick=\"title='{{template \"helper\"}}'; ...\">{{template \"helper\"}}</button>", "helper": "{{11}} of {{\"<100>\"}}" }, want: "<button onclick=\"title='11 of \\u003c100\\u003e'; ...\">11 of &lt;100&gt;</button>" },
        struct { inputs: {string: string}, want: string } { inputs: { "main": "<script>var x={{template \"helper\"}}/{{\"42\"}};</script>", "helper": "{{126}}" }, want: "<script>var x= 126 /\"42\";</script>" },
        struct { inputs: {string: string}, want: string } { inputs: { "main": "<script>var x=[{{template \"countdown\" 4}}];</script>", "countdown": "{{.}}{{if .}},{{template \"countdown\" . | pred}}{{end}}" }, want: "<script>var x=[ 4 , 3 , 2 , 1 , 0 ];</script>" }
    ]
    let fns = { "pred": function(a: [any]...) -> (any, Error) {
        if a.length() == 1 {
            {
                let (i, _) = try_as<integer>(a[0])
                if i > 0 {
                    return (i - 1, nil)
                }
            }
        }
        return (nil, fmt::errorf("undefined pred(%v)", a))
    } }
    for test in tests {
        let mutable source = ""
        for (name, body) in test.inputs {
            source += fmt::sprintf("{{define %q}}%s{{end}} ", name, body)
        }
        let (mutable tmpl, err) = new("root").funcs(fns).parse(source)
        if err != nil {
            t.common.errorf("error parsing %q: %v", source, err)
            continue
        }
        let mutable b = strings::Builder {}
        {
            let err = tmpl.execute_template(&b, "main", data)
            if err != nil {
                t.common.errorf("%q executing %v", err.error(), tmpl.lookup("main"))
                continue
            }
        }
        {
            let got = b.string()
            if test.want != got {
                t.common.errorf("want\n\t%q\ngot\n\t%q", test.want, got)
            }
        }
    }
}

export function test_errors(mutable t: &testing::T) {
    let tests: [struct { input: string, err: string }] = [
        struct { input: string, err: string } { input: "{{if .Cond}}<a>{{else}}<b>{{end}}", err: "" },
        struct { input: string, err: string } { input: "{{if .Cond}}<a>{{end}}", err: "" },
        struct { input: string, err: string } { input: "{{if .Cond}}{{else}}<b>{{end}}", err: "" },
        struct { input: string, err: string } { input: "{{with .Cond}}<div>{{end}}", err: "" },
        struct { input: string, err: string } { input: "{{range .Items}}<a>{{end}}", err: "" },
        struct { input: string, err: string } { input: "<a href='/foo?{{range .Items}}&{{.K}}={{.V}}{{end}}'>", err: "" },
        struct { input: string, err: string } { input: "{{range .Items}}<a{{if .X}}{{end}}>{{end}}", err: "" },
        struct { input: string, err: string } { input: "{{range .Items}}<a{{if .X}}{{end}}>{{continue}}{{end}}", err: "" },
        struct { input: string, err: string } { input: "{{range .Items}}<a{{if .X}}{{end}}>{{break}}{{end}}", err: "" },
        struct { input: string, err: string } { input: "{{range .Items}}<a{{if .X}}{{end}}>{{if .X}}{{break}}{{end}}{{end}}", err: "" },
        struct { input: string, err: string } { input: "<script>var a = `${a+b}`</script>`", err: "" },
        struct { input: string, err: string } { input: "<script>var tmpl = `asd`;</script>", err: "" },
        struct { input: string, err: string } { input: "<script>var tmpl = `${1}`;</script>", err: "" },
        struct { input: string, err: string } { input: "<script>var tmpl = `${return ``}`;</script>", err: "" },
        struct { input: string, err: string } { input: "<script>var tmpl = `${return {{.}} }`;</script>", err: "" },
        struct { input: string, err: string } { input: "<script>var tmpl = `${ let a = {1:1} {{.}} }`;</script>", err: "" },
        struct { input: string, err: string } { input: "<script>var tmpl = `asd ${return \"{\"}`;</script>", err: "" },
        struct { input: string, err: string } { input: "{{if eq \"\" \"\"}}<meta>{{end}}", err: "" },
        struct { input: string, err: string } { input: "{{if eq \"\" \"\"}}<meta content=\"url={{\"asd\"}}\">{{end}}", err: "" },
        struct { input: string, err: string } { input: "{{if .Cond}}<a{{end}}", err: "z:1:5: {{if}} branches" },
        struct { input: string, err: string } { input: "{{if .Cond}}\n{{else}}\n<a{{end}}", err: "z:1:5: {{if}} branches" },
        struct { input: string, err: string } { input: "{{if .Cond}}<a href=\"foo\">{{else}}<a href=\"bar>{{end}}", err: "z:1:5: {{if}} branches" },
        struct { input: string, err: string } { input: "<a {{if .Cond}}href='{{else}}title='{{end}}{{.X}}'>", err: "z:1:8: {{if}} branches" },
        struct { input: string, err: string } { input: "\n{{with .X}}<a{{end}}", err: "z:2:7: {{with}} branches" },
        struct { input: string, err: string } { input: "\n{{with .X}}<a>{{else}}<a{{end}}", err: "z:2:7: {{with}} branches" },
        struct { input: string, err: string } { input: "{{range .Items}}<a{{end}}", err: "z:1: on range loop re-entry: \"<\" in attribute name: \"<a\"" },
        struct { input: string, err: string } { input: "\n{{range .Items}} x='<a{{end}}", err: "z:2:8: on range loop re-entry: {{range}} branches" },
        struct { input: string, err: string } { input: "{{range .Items}}<a{{if .X}}{{break}}{{end}}>{{end}}", err: "z:1:29: at range loop break: {{range}} branches end in different contexts" },
        struct { input: string, err: string } { input: "{{range .Items}}<a{{if .X}}{{continue}}{{end}}>{{end}}", err: "z:1:29: at range loop continue: {{range}} branches end in different contexts" },
        struct { input: string, err: string } { input: "{{range .Items}}{{if .X}}{{break}}{{end}}<a{{if .Y}}{{continue}}{{end}}>{{if .Z}}{{continue}}{{end}}{{end}}", err: "z:1:54: at range loop continue: {{range}} branches end in different contexts" },
        struct { input: string, err: string } { input: "<a b=1 c={{.H}}", err: "z: ends in a non-text context: {stateAttr delimSpaceOrTagEnd" },
        struct { input: string, err: string } { input: "<script>foo();", err: "z: ends in a non-text context: {stateJS" },
        struct { input: string, err: string } { input: "<a href=\"{{if .F}}/foo?a={{else}}/bar/{{end}}{{.H}}\">", err: "z:1:47: {{.H}} appears in an ambiguous context within a URL" },
        struct { input: string, err: string } { input: "<a onclick=\"alert('Hello \\", err: "unfinished escape sequence in JS string: \"Hello \\\\\"" },
        struct { input: string, err: string } { input: "<a onclick='alert(\"Hello\\, World\\", err: "unfinished escape sequence in JS string: \"Hello\\\\, World\\\\\"" },
        struct { input: string, err: string } { input: "<a onclick='alert(/x+\\", err: "unfinished escape sequence in JS string: \"x+\\\\\"" },
        struct { input: string, err: string } { input: "<a onclick=\"/foo[\\]/", err: "unfinished JS regexp charset: \"foo[\\\\]/\"" },
        struct { input: string, err: string } { input: "<script>{{if false}}var x = 1{{end}}/-{{\"1.5\"}}/i.test(x)</script>", err: "'/' could start a division or regexp: \"/-\"" },
        struct { input: string, err: string } { input: "{{template \"foo\"}}", err: "z:1:11: no such template \"foo\"" },
        struct { input: string, err: string } { input: "<div{{template \"y\"}}>" + "{{define \"y\"}} foo<b{{end}}", err: "\"<\" in attribute name: \" foo<b\"" },
        struct { input: string, err: string } { input: "<script>reverseList = [{{template \"t\"}}]</script>" + "{{define \"t\"}}{{if .Tail}}{{template \"t\" .Tail}}{{end}}{{.Head}}\",{{end}}", err: ": cannot compute output context for template t$htmltemplate_stateJS_elementScript" },
        struct { input: string, err: string } { input: "<input type=button value=onclick=>", err: "html/template:z: \"=\" in unquoted attr: \"onclick=\"" },
        struct { input: string, err: string } { input: "<input type=button value= onclick=>", err: "html/template:z: \"=\" in unquoted attr: \"onclick=\"" },
        struct { input: string, err: string } { input: "<input type=button value= 1+1=2>", err: "html/template:z: \"=\" in unquoted attr: \"1+1=2\"" },
        struct { input: string, err: string } { input: "<a class=`foo>", err: "html/template:z: \"`\" in unquoted attr: \"`foo\"" },
        struct { input: string, err: string } { input: "<a style=font:'Arial'>", err: "html/template:z: \"'\" in unquoted attr: \"font:'Arial'\"" },
        struct { input: string, err: string } { input: "<a=foo>", err: ": expected space, attr name, or end of tag, but got \"=foo>\"" },
        struct { input: string, err: string } { input: "Hello, {{. | urlquery | print}}!", err: "predefined escaper \"urlquery\" disallowed in template" },
        struct { input: string, err: string } { input: "Hello, {{. | html | print}}!", err: "predefined escaper \"html\" disallowed in template" },
        struct { input: string, err: string } { input: "Hello, {{html . | print}}!", err: "predefined escaper \"html\" disallowed in template" },
        struct { input: string, err: string } { input: "<div class={{. | html}}>Hello<div>", err: "predefined escaper \"html\" disallowed in template" },
        struct { input: string, err: string } { input: "Hello, {{. | urlquery | html}}!", err: "predefined escaper \"urlquery\" disallowed in template" },
        struct { input: string, err: string } { input: "<script>var a = `{{if .X}}`{{end}}", err: "{{if}} branches end in different contexts" },
        struct { input: string, err: string } { input: "<script>var a = `{{if .X}}a{{else}}`{{end}}", err: "{{if}} branches end in different contexts" },
        struct { input: string, err: string } { input: "<script>var a = `{{if .X}}a{{else}}b{{end}}`</script>", err: "" }
    ]
    for test in tests {
        let buf = &bytes::Buffer {}
        let (mutable tmpl, mutable err) = new("z").parse(test.input)
        if err != nil {
            t.common.errorf("input=%q: unexpected parse error %s\n", test.input, err)
            continue
        }
        err = tmpl.execute(buf, nil)
        let mutable got: string = ""
        if err != nil {
            got = err.error()
        }
        if test.err == "" {
            if got != "" {
                t.common.errorf("input=%q: unexpected error %q", test.input, got)
            }
            continue
        }
        if not strings::contains(got, test.err) {
            t.common.errorf("input=%q: error\n\t%q\ndoes not contain expected string\n\t%q", test.input, got, test.err)
            continue
        }
        {
            let err = tmpl.execute(buf, nil)
            if err == nil or err.error() != got {
                t.common.errorf("input=%q: unexpected error on second call %q", test.input, err)
            }
        }
    }
}

export function test_escape_text(mutable t: &testing::T) {
    let tests: [struct { input: string, output: Context }] = [
        struct { input: string, output: Context } { input: "", output: Context {} },
        struct { input: string, output: Context } { input: "Hello, World!", output: Context {} },
        struct { input: string, output: Context } { input: "I <3 Ponies!", output: Context {} },
        struct { input: string, output: Context } { input: "<a", output: Context { state: STATE_TAG } },
        struct { input: string, output: Context } { input: "<a ", output: Context { state: STATE_TAG } },
        struct { input: string, output: Context } { input: "<a>", output: Context { state: STATE_TEXT } },
        struct { input: string, output: Context } { input: "<a href", output: Context { state: STATE_ATTR_NAME, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a on", output: Context { state: STATE_ATTR_NAME, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a href ", output: Context { state: STATE_AFTER_NAME, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a style  =  ", output: Context { state: STATE_BEFORE_VALUE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a href=", output: Context { state: STATE_BEFORE_VALUE, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a href=x", output: Context { state: STATE_URL, delim: DELIM_SPACE_OR_TAG_END, url_part: URL_PART_PRE_QUERY, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a href=x ", output: Context { state: STATE_TAG } },
        struct { input: string, output: Context } { input: "<a href=>", output: Context { state: STATE_TEXT } },
        struct { input: string, output: Context } { input: "<a href=x>", output: Context { state: STATE_TEXT } },
        struct { input: string, output: Context } { input: "<a href ='", output: Context { state: STATE_URL, delim: DELIM_SINGLE_QUOTE, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a href=''", output: Context { state: STATE_TAG } },
        struct { input: string, output: Context } { input: "<a href= \"", output: Context { state: STATE_URL, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a href=\"\"", output: Context { state: STATE_TAG } },
        struct { input: string, output: Context } { input: "<a title=\"", output: Context { state: STATE_ATTR, delim: DELIM_DOUBLE_QUOTE } },
        struct { input: string, output: Context } { input: "<a HREF='http:", output: Context { state: STATE_URL, delim: DELIM_SINGLE_QUOTE, url_part: URL_PART_PRE_QUERY, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a Href='/", output: Context { state: STATE_URL, delim: DELIM_SINGLE_QUOTE, url_part: URL_PART_PRE_QUERY, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a href='\"", output: Context { state: STATE_URL, delim: DELIM_SINGLE_QUOTE, url_part: URL_PART_PRE_QUERY, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a href=\"'", output: Context { state: STATE_URL, delim: DELIM_DOUBLE_QUOTE, url_part: URL_PART_PRE_QUERY, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a href='&apos;", output: Context { state: STATE_URL, delim: DELIM_SINGLE_QUOTE, url_part: URL_PART_PRE_QUERY, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a href=\"&quot;", output: Context { state: STATE_URL, delim: DELIM_DOUBLE_QUOTE, url_part: URL_PART_PRE_QUERY, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a href=\"&#34;", output: Context { state: STATE_URL, delim: DELIM_DOUBLE_QUOTE, url_part: URL_PART_PRE_QUERY, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a href=&quot;", output: Context { state: STATE_URL, delim: DELIM_SPACE_OR_TAG_END, url_part: URL_PART_PRE_QUERY, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<img alt=\"1\">", output: Context { state: STATE_TEXT } },
        struct { input: string, output: Context } { input: "<img alt=\"1>\"", output: Context { state: STATE_TAG } },
        struct { input: string, output: Context } { input: "<img alt=\"1>\">", output: Context { state: STATE_TEXT } },
        struct { input: string, output: Context } { input: "<input checked type=\"checkbox\"", output: Context { state: STATE_TAG } },
        struct { input: string, output: Context } { input: "<a onclick=\"", output: Context { state: STATE_JS, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"//foo", output: Context { state: STATE_JS_LINE_CMT, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick='//\n", output: Context { state: STATE_JS, delim: DELIM_SINGLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick='//\r\n", output: Context { state: STATE_JS, delim: DELIM_SINGLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick='//\u2028", output: Context { state: STATE_JS, delim: DELIM_SINGLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"/*", output: Context { state: STATE_JS_BLOCK_CMT, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"/*/", output: Context { state: STATE_JS_BLOCK_CMT, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"/**/", output: Context { state: STATE_JS, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onkeypress=\"&quot;", output: Context { state: STATE_JS_DQ_STR, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick='&quot;foo&quot;", output: Context { state: STATE_JS, delim: DELIM_SINGLE_QUOTE, js_ctx: JS_CTX_DIV_OP, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=&#39;foo&#39;", output: Context { state: STATE_JS, delim: DELIM_SPACE_OR_TAG_END, js_ctx: JS_CTX_DIV_OP, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=&#39;foo", output: Context { state: STATE_JS_SQ_STR, delim: DELIM_SPACE_OR_TAG_END, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"&quot;foo'", output: Context { state: STATE_JS_DQ_STR, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"'foo&quot;", output: Context { state: STATE_JS_SQ_STR, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"`foo", output: Context { state: STATE_JS_TMPL_LIT, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<A ONCLICK=\"'", output: Context { state: STATE_JS_SQ_STR, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"/", output: Context { state: STATE_JS_REGEXP, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"'foo'", output: Context { state: STATE_JS, delim: DELIM_DOUBLE_QUOTE, js_ctx: JS_CTX_DIV_OP, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"'foo\\'", output: Context { state: STATE_JS_SQ_STR, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"'foo\\'", output: Context { state: STATE_JS_SQ_STR, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"/foo/", output: Context { state: STATE_JS, delim: DELIM_DOUBLE_QUOTE, js_ctx: JS_CTX_DIV_OP, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>/foo/ /=", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"1 /foo", output: Context { state: STATE_JS, delim: DELIM_DOUBLE_QUOTE, js_ctx: JS_CTX_DIV_OP, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"1 /*c*/ /foo", output: Context { state: STATE_JS, delim: DELIM_DOUBLE_QUOTE, js_ctx: JS_CTX_DIV_OP, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"/foo[/]", output: Context { state: STATE_JS_REGEXP, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"/foo\\/", output: Context { state: STATE_JS_REGEXP, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<a onclick=\"/foo/", output: Context { state: STATE_JS, delim: DELIM_DOUBLE_QUOTE, js_ctx: JS_CTX_DIV_OP, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<input checked style=\"", output: Context { state: STATE_CSS, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"//", output: Context { state: STATE_CSS_LINE_CMT, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"//</script>", output: Context { state: STATE_CSS_LINE_CMT, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style='//\n", output: Context { state: STATE_CSS, delim: DELIM_SINGLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style='//\r", output: Context { state: STATE_CSS, delim: DELIM_SINGLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"/*", output: Context { state: STATE_CSS_BLOCK_CMT, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"/*/", output: Context { state: STATE_CSS_BLOCK_CMT, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"/**/", output: Context { state: STATE_CSS, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"background: '", output: Context { state: STATE_CSS_SQ_STR, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"background: &quot;", output: Context { state: STATE_CSS_DQ_STR, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"background: '/foo?img=", output: Context { state: STATE_CSS_SQ_STR, delim: DELIM_DOUBLE_QUOTE, url_part: URL_PART_QUERY_OR_FRAG, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"background: '/", output: Context { state: STATE_CSS_SQ_STR, delim: DELIM_DOUBLE_QUOTE, url_part: URL_PART_PRE_QUERY, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"background: url(&#x22;/", output: Context { state: STATE_CSS_DQ_URL, delim: DELIM_DOUBLE_QUOTE, url_part: URL_PART_PRE_QUERY, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"background: url('/", output: Context { state: STATE_CSS_SQ_URL, delim: DELIM_DOUBLE_QUOTE, url_part: URL_PART_PRE_QUERY, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"background: url('/)", output: Context { state: STATE_CSS_SQ_URL, delim: DELIM_DOUBLE_QUOTE, url_part: URL_PART_PRE_QUERY, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"background: url('/ ", output: Context { state: STATE_CSS_SQ_URL, delim: DELIM_DOUBLE_QUOTE, url_part: URL_PART_PRE_QUERY, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"background: url(/", output: Context { state: STATE_CSSURL, delim: DELIM_DOUBLE_QUOTE, url_part: URL_PART_PRE_QUERY, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"background: url( ", output: Context { state: STATE_CSSURL, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"background: url( /image?name=", output: Context { state: STATE_CSSURL, delim: DELIM_DOUBLE_QUOTE, url_part: URL_PART_QUERY_OR_FRAG, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"background: url(x)", output: Context { state: STATE_CSS, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"background: url('x'", output: Context { state: STATE_CSS, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<a style=\"background: url( x ", output: Context { state: STATE_CSS, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<!-- foo", output: Context { state: STATE_HTML_CMT } },
        struct { input: string, output: Context } { input: "<!-->", output: Context { state: STATE_HTML_CMT } },
        struct { input: string, output: Context } { input: "<!--->", output: Context { state: STATE_HTML_CMT } },
        struct { input: string, output: Context } { input: "<!-- foo -->", output: Context { state: STATE_TEXT } },
        struct { input: string, output: Context } { input: "<script", output: Context { state: STATE_TAG, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script ", output: Context { state: STATE_TAG, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script src=\"foo.js\" ", output: Context { state: STATE_TAG, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script src='foo.js' ", output: Context { state: STATE_TAG, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script type=text/javascript ", output: Context { state: STATE_TAG, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>", output: Context { state: STATE_JS, js_ctx: JS_CTX_REGEXP, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>foo", output: Context { state: STATE_JS, js_ctx: JS_CTX_DIV_OP, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>foo</script>", output: Context { state: STATE_TEXT } },
        struct { input: string, output: Context } { input: "<script>foo</script><!--", output: Context { state: STATE_HTML_CMT } },
        struct { input: string, output: Context } { input: "<script>document.write(\"<p>foo</p>\");", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>document.write(\"<p>foo<\\/script>\");", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>document.write(\"<script>alert(1)</script>\");", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>document.write(\"<script>", output: Context { state: STATE_JS_DQ_STR, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>document.write(\"<script>alert(1)</script>", output: Context { state: STATE_JS_DQ_STR, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>document.write(\"<script>alert(1)<!--", output: Context { state: STATE_JS_DQ_STR, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>document.write(\"<script>alert(1)</Script>\");", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>document.write(\"<!--\");", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>let a = /</script", output: Context { state: STATE_JS_REGEXP, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>let a = /</script/", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT, js_ctx: JS_CTX_DIV_OP } },
        struct { input: string, output: Context } { input: "<script type=\"text/template\">", output: Context { state: STATE_TEXT } },
        struct { input: string, output: Context } { input: "<script type=\"TEXT/JAVASCRIPT\">", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script TYPE=\"text/template\">", output: Context { state: STATE_TEXT } },
        struct { input: string, output: Context } { input: "<script type=\"notjs\">", output: Context { state: STATE_TEXT } },
        struct { input: string, output: Context } { input: "<Script>", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<SCRIPT>foo", output: Context { state: STATE_JS, js_ctx: JS_CTX_DIV_OP, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<textarea>value", output: Context { state: STATE_RCDATA, element: ELEMENT_TEXTAREA } },
        struct { input: string, output: Context } { input: "<textarea>value</TEXTAREA>", output: Context { state: STATE_TEXT } },
        struct { input: string, output: Context } { input: "<textarea name=html><b", output: Context { state: STATE_RCDATA, element: ELEMENT_TEXTAREA } },
        struct { input: string, output: Context } { input: "<title>value", output: Context { state: STATE_RCDATA, element: ELEMENT_TITLE } },
        struct { input: string, output: Context } { input: "<style>value", output: Context { state: STATE_CSS, element: ELEMENT_STYLE } },
        struct { input: string, output: Context } { input: "<a xlink:href", output: Context { state: STATE_ATTR_NAME, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a xmlns", output: Context { state: STATE_ATTR_NAME, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a xmlns:foo", output: Context { state: STATE_ATTR_NAME, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a xmlnsxyz", output: Context { state: STATE_ATTR_NAME } },
        struct { input: string, output: Context } { input: "<a data-url", output: Context { state: STATE_ATTR_NAME, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a data-iconUri", output: Context { state: STATE_ATTR_NAME, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a data-urlItem", output: Context { state: STATE_ATTR_NAME, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a g:", output: Context { state: STATE_ATTR_NAME } },
        struct { input: string, output: Context } { input: "<a g:url", output: Context { state: STATE_ATTR_NAME, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a g:iconUri", output: Context { state: STATE_ATTR_NAME, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a g:urlItem", output: Context { state: STATE_ATTR_NAME, attr: ATTR_URL } },
        struct { input: string, output: Context } { input: "<a g:value", output: Context { state: STATE_ATTR_NAME } },
        struct { input: string, output: Context } { input: "<a svg:style='", output: Context { state: STATE_CSS, delim: DELIM_SINGLE_QUOTE, attr: ATTR_STYLE } },
        struct { input: string, output: Context } { input: "<svg:font-face", output: Context { state: STATE_TAG } },
        struct { input: string, output: Context } { input: "<svg:a svg:onclick=\"", output: Context { state: STATE_JS, delim: DELIM_DOUBLE_QUOTE, attr: ATTR_SCRIPT } },
        struct { input: string, output: Context } { input: "<svg:a svg:onclick=\"x()\">", output: Context {} },
        struct { input: string, output: Context } { input: "<script>var a = `", output: Context { state: STATE_JS_TMPL_LIT, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>var a = `${", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT, js_brace_depth: [0] } },
        struct { input: string, output: Context } { input: "<script>var a = `${}", output: Context { state: STATE_JS_TMPL_LIT, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>var a = `${`", output: Context { state: STATE_JS_TMPL_LIT, element: ELEMENT_SCRIPT, js_brace_depth: [0] } },
        struct { input: string, output: Context } { input: "<script>var a = `${var a = \"", output: Context { state: STATE_JS_DQ_STR, element: ELEMENT_SCRIPT, js_brace_depth: [0] } },
        struct { input: string, output: Context } { input: "<script>var a = `${var a = \"`", output: Context { state: STATE_JS_DQ_STR, element: ELEMENT_SCRIPT, js_brace_depth: [0] } },
        struct { input: string, output: Context } { input: "<script>var a = `${var a = \"}", output: Context { state: STATE_JS_DQ_STR, element: ELEMENT_SCRIPT, js_brace_depth: [0] } },
        struct { input: string, output: Context } { input: "<script>var a = `${``", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT, js_brace_depth: [0] } },
        struct { input: string, output: Context } { input: "<script>var a = `${`}", output: Context { state: STATE_JS_TMPL_LIT, element: ELEMENT_SCRIPT, js_brace_depth: [0] } },
        struct { input: string, output: Context } { input: "<script>`${ {} } asd`</script><script>`${ {} }", output: Context { state: STATE_JS_TMPL_LIT, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>var foo = `${ (_ => { return \"x\" })() + \"${", output: Context { state: STATE_JS_DQ_STR, element: ELEMENT_SCRIPT, js_brace_depth: [0] } },
        struct { input: string, output: Context } { input: "<script>var a = `${ {</script><script>var b = `${ x }", output: Context { state: STATE_JS_TMPL_LIT, element: ELEMENT_SCRIPT, js_ctx: JS_CTX_DIV_OP } },
        struct { input: string, output: Context } { input: "<script>var foo = `x` + \"${", output: Context { state: STATE_JS_DQ_STR, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>function f() { var a = `${}`; }", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>{`${}`}", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT } },
        struct { input: string, output: Context } { input: "<script>`${ function f() { return `${1}` }() }`", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT, js_ctx: JS_CTX_DIV_OP } },
        struct { input: string, output: Context } { input: "<script>function f() {`${ function f() { `${1}` } }`}", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT, js_ctx: JS_CTX_REGEXP } },
        struct { input: string, output: Context } { input: "<script>`${ { `` }", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT, js_brace_depth: [0] } },
        struct { input: string, output: Context } { input: "<script>`${ { }`", output: Context { state: STATE_JS_TMPL_LIT, element: ELEMENT_SCRIPT, js_brace_depth: [0] } },
        struct { input: string, output: Context } { input: "<script>var foo = `${ foo({ a: { c: `${", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT, js_brace_depth: [2, 0] } },
        struct { input: string, output: Context } { input: "<script>var foo = `${ foo({ a: { c: `${ {{.}} }` }, b: ", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT, js_brace_depth: [1] } },
        struct { input: string, output: Context } { input: "<script>`${ `}", output: Context { state: STATE_JS_TMPL_LIT, element: ELEMENT_SCRIPT, js_brace_depth: [0] } },
        struct { input: string, output: Context } { input: "<script>`${1}${", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT, js_ctx: JS_CTX_REGEXP, js_brace_depth: [0] } },
        struct { input: string, output: Context } { input: "<script>`${`${1}${", output: Context { state: STATE_JS, element: ELEMENT_SCRIPT, js_ctx: JS_CTX_REGEXP, js_brace_depth: [0, 0] } }
    ]
    for test in tests {
        let b = test.input as [byte]
        let mutable e = make_escaper(nil)
        let c = e.escape_text(Context {}, &parse::TextNode { node_type: parse::NODE_TEXT, text: b })
        if not test.output.eq(c) {
            t.common.errorf("input %q: want context\n\t%v\ngot\n\t%v", test.input, test.output, c)
            continue
        }
        if test.input != b as string {
            t.common.errorf("input %q: text node was modified: want %q got %q", test.input, test.input, b)
            continue
        }
    }
}

export function test_ensure_pipeline_contains(mutable t: &testing::T) {
    let tests: [struct { input: string, output: string, ids: [string] }] = [
        struct { input: string, output: string, ids: [string] } { input: "{{.X}}", output: ".X", ids: [] },
        struct { input: string, output: string, ids: [string] } { input: "{{.X | html}}", output: ".X | html", ids: [] },
        struct { input: string, output: string, ids: [string] } { input: "{{.X}}", output: ".X | html", ids: ["html"] },
        struct { input: string, output: string, ids: [string] } { input: "{{html .X}}", output: "_eval_args_ .X | html | urlquery", ids: ["html", "urlquery"] },
        struct { input: string, output: string, ids: [string] } { input: "{{html .X .Y .Z}}", output: "_eval_args_ .X .Y .Z | html | urlquery", ids: ["html", "urlquery"] },
        struct { input: string, output: string, ids: [string] } { input: "{{.X | print}}", output: ".X | print | urlquery", ids: ["urlquery"] },
        struct { input: string, output: string, ids: [string] } { input: "{{.X | print | urlquery}}", output: ".X | print | urlquery", ids: ["urlquery"] },
        struct { input: string, output: string, ids: [string] } { input: "{{.X | urlquery}}", output: ".X | html | urlquery", ids: ["html", "urlquery"] },
        struct { input: string, output: string, ids: [string] } { input: "{{.X | print 2 | .f 3}}", output: ".X | print 2 | .f 3 | urlquery | html", ids: ["urlquery", "html"] },
        struct { input: string, output: string, ids: [string] } { input: "{{.X | println.x }}", output: ".X | println.x | urlquery | html", ids: ["urlquery", "html"] },
        struct { input: string, output: string, ids: [string] } { input: "{{.X | (print 12 | println).x }}", output: ".X | (print 12 | println).x | urlquery | html", ids: ["urlquery", "html"] },
        struct { input: string, output: string, ids: [string] } { input: "{{.X | urlquery}}", output: ".X | _html_template_urlfilter | urlquery", ids: ["_html_template_urlfilter", "_html_template_urlnormalizer"] },
        struct { input: string, output: string, ids: [string] } { input: "{{.X | urlquery}}", output: ".X | urlquery | _html_template_urlfilter | _html_template_cssescaper", ids: ["_html_template_urlfilter", "_html_template_cssescaper"] },
        struct { input: string, output: string, ids: [string] } { input: "{{.X | urlquery}}", output: ".X | urlquery", ids: ["_html_template_urlnormalizer"] },
        struct { input: string, output: string, ids: [string] } { input: "{{.X | urlquery}}", output: ".X | urlquery", ids: ["_html_template_urlescaper"] },
        struct { input: string, output: string, ids: [string] } { input: "{{.X | html}}", output: ".X | html", ids: ["_html_template_htmlescaper"] },
        struct { input: string, output: string, ids: [string] } { input: "{{.X | html}}", output: ".X | html", ids: ["_html_template_rcdataescaper"] }
    ]
    for (i, test) in tests {
        let tmpl = template::must(template::new("test").parse(test.input))
        let (action, ok) = assert_as<&parse::ActionNode>(tmpl.tree.root.nodes[0])
        if not ok {
            t.common.errorf("First node is not an action: %s", test.input)
            continue
        }
        let mutable pipe = action.pipe
        let original_i_ds = ([string])::with_length(test.ids.length())
        original_i_ds.copy_from(test.ids)
        ensure_pipeline_contains(pipe, test.ids)
        let got = pipe.string()
        if got != test.output {
            t.common.errorf("#%d: %s, %v: want\n\t%s\ngot\n\t%s", i, test.input, original_i_ds, test.output, got)
        }
    }
}

export function test_escape_malformed_pipelines(mutable t: &testing::T) {
    let tests = ["{{ 0 | $ }}", "{{ 0 | $ | urlquery }}", "{{ 0 | (nil) }}", "{{ 0 | (nil) | html }}"]
    for test in tests {
        let mutable b = bytes::Buffer {}
        let (mutable tmpl, mutable err) = new("test").parse(test)
        if err != nil {
            t.common.errorf("failed to parse set: %q", err)
        }
        err = tmpl.execute(&b, nil)
        if err == nil {
            t.common.errorf("Expected error for %q", test)
        }
    }
}

export function test_escape_errors_not_ignorable(mutable t: &testing::T) {
    let mutable b = bytes::Buffer {}
    let (mutable tmpl, _) = new("dangerous").parse("<a")
    let err = tmpl.execute(&b, nil)
    if err == nil {
        t.common.errorf("Expected error")
    } else if b.len() != 0 {
        t.common.errorf("Emitted output despite escaping failure")
    }
}

export function test_escape_set_errors_not_ignorable(mutable t: &testing::T) {
    let mutable b = bytes::Buffer {}
    let (mutable tmpl, mutable err) = new("root").parse("{{define \"t\"}}<a{{end}}")
    if err != nil {
        t.common.errorf("failed to parse set: %q", err)
    }
    err = tmpl.execute_template(&b, "t", nil)
    if err == nil {
        t.common.errorf("Expected error")
    } else if b.len() != 0 {
        t.common.errorf("Emitted output despite escaping failure")
    }
}

export function test_redundant_funcs(mutable t: &testing::T) {
    let inputs: [any] = [
        "\x00\x01\x02\x03\x04\x05\x06\x07\x08\t\n\x0b\x0c\r\x0e\x0f" + "\x10\x11\x12\x13\x14\x15\x16\x17\x18\x19\x1a\x1b\x1c\x1d\x1e\x1f" + " !\"#$%&'()*+,-./" + "0123456789:;<=>?" + "@ABCDEFGHIJKLMNO" + "PQRSTUVWXYZ[\\]^_" + "`abcdefghijklmno" + "pqrstuvwxyz{|}~\x7f" + "\u00A0\u0100\u2028\u2029\ufeff\ufdec\ufffd\uffff\U0001D11E" + "&amp;%22\\",
        "a[href =~ \"//example.com\"]#foo" as CSS, "Hello, <b>World</b> &amp;tc!" as HTML,
        " dir=\"ltr\"" as HTMLAttr, "c && alert(\"Hello, World!\");" as JS,
        "Hello, World & O'Reilly\\x21" as JSStr, "greeting=H%69&addressee=(World)" as URL
    ]
    for (n0, m) in redundant_funcs {
        let f0 = assert_as<([any]) -> string>(func_map[n0])
        for n1 in m.keys() {
            let f1 = assert_as<([any]) -> string>(func_map[n1])
            for input in inputs {
                let want = f0(input)
                {
                    let got = f1(want)
                    if want != got {
                        t.common.errorf("%s %s with %T %q: want\n\t%q,\ngot\n\t%q", n0, n1, input, input, want, got)
                    }
                }
            }
        }
    }
}

export function test_indirect_print(mutable t: &testing::T) {
    let mutable a = 3
    let ap = &a
    let mutable b = "hello"
    let mutable bp = &b
    let bpp = &bp
    let mutable tmpl = must(new("t").parse("{{.}}"))
    let mutable buf = strings::Builder {}
    let mutable err = tmpl.execute(&buf, ap)
    if err != nil {
        t.common.errorf("Unexpected error: %s", err)
    } else if buf.string() != "3" {
        t.common.errorf("Expected \"3\"; got %q", buf.string())
    }
    buf.reset()
    err = tmpl.execute(&buf, bpp)
    if err != nil {
        t.common.errorf("Unexpected error: %s", err)
    } else if buf.string() != "hello" {
        t.common.errorf("Expected \"hello\"; got %q", buf.string())
    }
}

// This is a test for issue 3272.
export function test_empty_template_html(mutable t: &testing::T) {
    let mutable page = must(new("page").parse_files(os::DEV_NULL))
    {
        let err = page.execute_template(os::stdout, "page", "nothing")
        if err == nil {
            t.common.fatal("expected error")
        }
    }
}

export type Issue7379 = integer

export function (Issue7379).some_method(x: integer) -> string {
    return fmt::sprintf("<%d>", x)
}

// This is a test for issue 7379: type assertion error caused panic, and then
// the code to handle the panic breaks escaping. It's hard to see the second
// problem once the first is fixed, but its fix is trivial so we let that go. See
// the discussion for issue 7379.
export function test_pipe_to_method_is_escaped(mutable t: &testing::T) {
    let mutable tmpl = must(new("x").parse("<html>{{0 | .SomeMethod}}</html>\n"))
    let try_exec = function() -> string {
        defer function() {
            let panic_value = recover()
            if panic_value != nil {
                t.common.errorf("panicked: %v\n", panic_value)
            }
        }()
        let mutable b = strings::Builder {}
        tmpl.execute(&b, 0 as Issue7379)
        return b.string()
    }
    {
        let mutable i = 0
        while i < 3 {
            let str = try_exec()
            const EXPECT = "<html>&lt;0&gt;</html>\n"
            if str != EXPECT {
                t.common.errorf("expected %q got %q", EXPECT, str)
            }
            i += 1
        }
    }
}

// Unlike text/template, html/template crashed if given an incomplete
// template, that is, a template that had been named but not given any content.
// This is issue #10204.
export function test_error_on_undefined(mutable t: &testing::T) {
    let mutable tmpl = new("undefined")
    let err = tmpl.execute(nil, nil)
    if err == nil {
        t.common.error("expected error")
    } else if not strings::contains(err.error(), "incomplete") {
        t.common.errorf("expected error about incomplete template; got %s", err)
    }
}

// This covers issue #20842.
export function test_idempotent_execute(mutable t: &testing::T) {
    let mutable tmpl = must(new("").parse("{{define \"main\"}}<body>{{template \"hello\"}}</body>{{end}}"))
    must(tmpl.parse("{{define \"hello\"}}Hello, {{\"Ladies & Gentlemen!\"}}{{end}}"))
    let mutable got = &strings::Builder {}
    let mutable err: Error = nil
    let mutable want = "Hello, Ladies &amp; Gentlemen!"
    {
        let mutable i = 0
        while i < 2 {
            err = tmpl.execute_template(got, "hello", nil)
            if err != nil {
                t.common.errorf("unexpected error: %s", err)
            }
            if got.string() != want {
                t.common.errorf("after executing template \"hello\", got:\n\t%q\nwant:\n\t%q\n", got.string(), want)
            }
            got.reset()
            i += 1
        }
    }
    err = tmpl.execute_template(got, "main", nil)
    if err != nil {
        t.common.errorf("unexpected error: %s", err)
    }
    want = "<body>Hello, Ladies &amp; Gentlemen!</body>"
    if got.string() != want {
        t.common.errorf("after executing template \"main\", got:\n\t%q\nwant:\n\t%q\n", got.string(), want)
    }
}

export function benchmark_escaped_execute(mutable b: &testing::B) {
    let mutable tmpl = must(new("t").parse("<a onclick=\"alert('{{.}}')\">{{.}}</a>"))
    let mutable buf = bytes::Buffer {}
    b.reset_timer()
    {
        let mutable i = 0
        while i < b.n {
            tmpl.execute(&buf, "foo & 'bar' & baz")
            buf.reset()
            i += 1
        }
    }
}

// Covers issue 22780.
export function test_orphaned_template(mutable t: &testing::T) {
    let mutable t1 = must(new("foo").parse("<a href=\"{{.}}\">link1</a>"))
    let mutable t2 = must(t1.new("foo").parse("bar"))
    let mutable b = strings::Builder {}
    const WANT_ERROR = "template: \"foo\" is an incomplete or empty template"
    {
        let err = t1.execute(&b, "javascript:alert(1)")
        if err == nil {
            t.common.fatal("expected error executing t1")
        } else {
            {
                let got_error = err.error()
                if got_error != WANT_ERROR {
                    t.common.fatalf("got t1 execution error:\n\t%s\nwant:\n\t%s", got_error, WANT_ERROR)
                }
            }
        }
    }
    b.reset()
    {
        let err = t2.execute(&b, nil)
        if err != nil {
            t.common.fatalf("error executing t2: %s", err)
        }
    }
    const WANT = "bar"
    {
        let got = b.string()
        if got != WANT {
            t.common.fatalf("t2 rendered %q, want %q", got, WANT)
        }
    }
}

// Covers issue 21844.
export function test_aliased_parse_tree_does_not_overescape(mutable t: &testing::T) {
    const TMPL_TEXT = "{{.}}"
    const DATA = "<baz>"
    const WANT = "&lt;baz&gt;"
    let mutable tpl = must(new("foo").parse(TMPL_TEXT))
    {
        let (_, err) = tpl.add_parse_tree("bar", tpl.tree)
        if err != nil {
            t.common.fatalf("AddParseTree error: %v", err)
        }
    }
    let mutable b1 = strings::Builder {}
    let mutable b2 = strings::Builder {}
    {
        let err = tpl.execute_template(&b1, "foo", DATA)
        if err != nil {
            t.common.fatalf("ExecuteTemplate failed for \"foo\": %v", err)
        }
    }
    {
        let err = tpl.execute_template(&b2, "bar", DATA)
        if err != nil {
            t.common.fatalf("ExecuteTemplate failed for \"foo\": %v", err)
        }
    }
    let got1 = b1.string()
    let got2 = b2.string()
    if got1 != WANT {
        t.common.fatalf("Template \"foo\" rendered %q, want %q", got1, WANT)
    }
    if got1 != got2 {
        t.common.fatalf("Template \"foo\" and \"bar\" rendered %q and %q respectively, expected equal values", got1, got2)
    }
}

export function test_meta_content_escape_godebug(mutable t: &testing::T) {
    testenv::set_godebug(t, "htmlmetacontenturlescape=0")
    let mutable tmpl = must(new("").parse("<meta http-equiv=\"refresh\" content=\"asd; url={{\"javascript:alert(1)\"}}; asd; url={{\"vbscript:alert(1)\"}}; asd\">"))
    let mutable b = strings::Builder {}
    {
        let err = tmpl.execute(&b, nil)
        if err != nil {
            t.common.fatalf("unexpected error: %s", err)
        }
    }
    let want = "<meta http-equiv=\"refresh\" content=\"asd; url=javascript:alert(1); asd; url=vbscript:alert(1); asd\">"
    {
        let got = b.string()
        if got != want {
            t.common.fatalf("got %q, want %q", got, want)
        }
    }
}

export function test_issue81821(mutable t: &testing::T) {
    let mutable tmpl = must(new("test").parse("<script>const s = `${1}${/{{.}}/g}`</script>"))
    let mutable buf = bytes::Buffer {}
    {
        let err = tmpl.execute(&buf, "x/.exec(alert(1))}")
        if err != nil {
            t.common.fatalf("Execute: %v", err)
        }
    }
    let want = "<script>const s = `${1}${/x\\/\\.exec\\(alert\\(1\\)\\)\\}/g}`</script>"
    {
        let got = buf.string()
        if got != want {
            t.common.errorf("got:  %s\nwant: %s", got, want)
        }
    }
}

export function test_cve202656858(mutable t: &testing::T) {
    let tests: [struct { name: string, tmpl: string, input: string, want: string }] = [struct { name: string, tmpl: string, input: string, want: string } {
        name: "regexp after open brace in if block",
        tmpl: "<script>if(true){/{{.}}/g.test(\"x\")}</script>",
        input: "a.b",
        want: "<script>if(true){/a\\.b/g.test(\"x\")}</script>",
    }, struct { name: string, tmpl: string, input: string, want: string } {
        name: "regexp after close brace",
        tmpl: "<script>if(true){x=1}/{{.}}/g.test(\"x\")</script>",
        input: "a.b",
        want: "<script>if(true){x=1}/a\\.b/g.test(\"x\")</script>",
    }, struct { name: string, tmpl: string, input: string, want: string } {
        name: "regexp pathological attacker input",
        tmpl: "<script>if(true){/{{.}}/g.test(\"x\")}</script>",
        input: "./;alert(1);var q=/.",
        want: "<script>if(true){/\\.\\/;alert\\(1\\);var q=\\/\\./g.test(\"x\")}</script>",
    }, struct { name: string, tmpl: string, input: string, want: string } {
        name: "regexp after open brace in template literal",
        tmpl: "<script>`${ (function(){/{{.}}/g.test(x)}) }`</script>",
        input: "a.b",
        want: "<script>`${ (function(){/a\\.b/g.test(x)}) }`</script>",
    }, struct { name: string, tmpl: string, input: string, want: string } {
        name: "regexp after close brace in template literal",
        tmpl: "<script>`${ (function(){}/{{.}}/g.test(x)) }`</script>",
        input: "a.b",
        want: "<script>`${ (function(){}/a\\.b/g.test(x)) }`</script>",
    }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable tmpl = must(new("test").parse(tt.tmpl))
            let mutable buf = bytes::Buffer {}
            {
                let err = tmpl.execute(&buf, tt.input)
                if err != nil {
                    t.common.fatalf("Execute: %v", err)
                }
            }
            {
                let got = buf.string()
                if got != tt.want {
                    t.common.errorf("got:  %s\nwant: %s", got, tt.want)
                }
            }
        })
    }
}

export function test_issue81823(mutable t: &testing::T) {
    let tests: [struct { name: string, tmpl: string, input: string, want: string }] = [struct { name: string, tmpl: string, input: string, want: string } {
        name: "yield",
        tmpl: "<script>function* rules(){yield /{{.}}/g}</script>",
        input: "/;alert(1)//",
        want: "<script>function* rules(){yield /\\/;alert\\(1\\)\\/\\//g}</script>",
    }, struct { name: string, tmpl: string, input: string, want: string } {
        name: "property yield",
        tmpl: "<script>const pct = bond.yield / 100;\nconst user = {{.}}; // state\n</script>",
        input: "1;pwned=1;0",
        want: "<script>const pct = bond.yield / 100;\nconst user = \"1;pwned=1;0\"; \n</script>",
    }, struct { name: string, tmpl: string, input: string, want: string } {
        name: "private yield",
        tmpl: "<script>class Bond { #yield = 4; pct() { return this.#yield / 100; } }\nconst user = {{.}}; // state\n</script>",
        input: "1;pwned=1;0",
        want: "<script>class Bond { #yield = 4; pct() { return this.#yield / 100; } }\nconst user = \"1;pwned=1;0\"; \n</script>",
    }, struct { name: string, tmpl: string, input: string, want: string } {
        name: "property in",
        tmpl: "<script>const kb = traffic.in / 1024;\nconst user = {{.}}; // state\n</script>",
        input: "1;pwned=1;0",
        want: "<script>const kb = traffic.in / 1024;\nconst user = \"1;pwned=1;0\"; \n</script>",
    }]
    for tt in tests {
        t.run(tt.name, function(mutable t: &testing::T) {
            let mutable tmpl = must(new("test").parse(tt.tmpl))
            let mutable buf = strings::Builder {}
            {
                let err = tmpl.execute(&buf, tt.input)
                if err != nil {
                    t.common.fatalf("Execute: %v", err)
                }
            }
            {
                let got = buf.string()
                if got != tt.want {
                    t.common.errorf("got:  %s\nwant: %s", got, tt.want)
                }
            }
        })
    }
}
