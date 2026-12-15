// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/doc/comment/html.x
module comment

import bytes
import fmt
import strconv

// An htmlPrinter holds the state needed for printing a `Doc` as HTML.
struct HtmlPrinter {
    export printer: &Printer,
    tight: boolean,
}

export function (self_recv: HtmlPrinter).comment(d: &Doc) -> [byte] {
    return self_recv.printer.comment(d)
}

export function (self_recv: HtmlPrinter).html(d: &Doc) -> [byte] {
    return self_recv.printer.html(d)
}

export function (self_recv: HtmlPrinter).markdown(d: &Doc) -> [byte] {
    return self_recv.printer.markdown(d)
}

export function (self_recv: HtmlPrinter).text(d: &Doc) -> [byte] {
    return self_recv.printer.text(d)
}

function (self_recv: HtmlPrinter).doc_link_url_inner(link: &DocLink) -> string {
    return self_recv.printer.doc_link_url_inner(link)
}

function (self_recv: HtmlPrinter).heading_id_inner(h: &Heading) -> string {
    return self_recv.printer.heading_id_inner(h)
}

function (self_recv: HtmlPrinter).heading_level_inner() -> integer {
    return self_recv.printer.heading_level_inner()
}

// Printer.html returns an HTML formatting of the `Doc`.
// See the `Printer` documentation for ways to customize the HTML output.
export function (p: &Printer).html(d: &Doc) -> [byte] {
    let mutable hp = &HtmlPrinter { printer: p }
    let mutable out = bytes::Buffer {}
    for x in d.content {
        hp.block(&out, x)
    }
    return out.bytes()
}

// HtmlPrinter.block prints the block x to out.
function (mutable p: &HtmlPrinter).block(mutable out: &bytes::Buffer, x: Block) {
    {
        let x = x
        when x is {
            _ => {
                fmt::fprintf(out, "?%T", x)
            }
            &Paragraph as x => {
                if not p.tight {
                    out.write_string("<p>")
                }
                p.text_inner(out, x.text)
                out.write_string("\n")
            }
            &Heading as x => {
                out.write_string("<h")
                let h = strconv::itoa(p.printer.heading_level_inner())
                out.write_string(h)
                {
                    let id = p.printer.heading_id_inner(x)
                    if id != "" {
                        out.write_string(" id=\"")
                        p.escape(out, id)
                        out.write_string("\"")
                    }
                }
                out.write_string(">")
                p.text_inner(out, x.text)
                out.write_string("</h")
                out.write_string(h)
                out.write_string(">\n")
            }
            &Code as x => {
                out.write_string("<pre>")
                p.escape(out, x.text)
                out.write_string("</pre>\n")
            }
            &List as x => {
                let mutable kind = "ol>\n"
                if x.items[0].number == "" {
                    kind = "ul>\n"
                }
                out.write_string("<")
                out.write_string(kind)
                let mutable next = "1"
                for item in x.items {
                    out.write_string("<li")
                    {
                        let n = item.number
                        if n != "" {
                            if n != next {
                                out.write_string(" value=\"")
                                out.write_string(n)
                                out.write_string("\"")
                                next = n
                            }
                            next = inc(next)
                        }
                    }
                    out.write_string(">")
                    p.tight = not x.blank_between()
                    for blk in item.content {
                        p.block(out, blk)
                    }
                    p.tight = false
                }
                out.write_string("</")
                out.write_string(kind)
            }
        }
    }
}

// inc increments the decimal string s.
// For example, inc("1199") == "1200".
function inc(s: string) -> string {
    let mutable b = s as [byte]
    {
        let mutable i = b.length() - 1
        while i >= 0 {
            if b[i] < '9' {
                b[i] += 1
                return b as string
            }
            b[i] = '0'
            i -= 1
        }
    }
    return "1" + (b as string)
}

// HtmlPrinter.text_inner prints the text sequence x to out.
function (mutable p: &HtmlPrinter).text_inner(mutable out: &bytes::Buffer, x: [Text]) {
    for t in x {
        when t is {
            Plain as t => {
                p.escape(out, t as string)
            }
            Italic as t => {
                out.write_string("<i>")
                p.escape(out, t as string)
                out.write_string("</i>")
            }
            &Link as t => {
                out.write_string("<a href=\"")
                p.escape(out, t.url)
                out.write_string("\">")
                p.text_inner(out, t.text)
                out.write_string("</a>")
            }
            &DocLink as t => {
                let url = p.printer.doc_link_url_inner(t)
                if url != "" {
                    out.write_string("<a href=\"")
                    p.escape(out, url)
                    out.write_string("\">")
                }
                p.text_inner(out, t.text)
                if url != "" {
                    out.write_string("</a>")
                }
            }
        }
    }
}

// HtmlPrinter.escape prints s to out as plain text,
// escaping < & " ' and > to avoid being misinterpreted
// in larger HTML constructs.
function (p: &HtmlPrinter).escape(mutable out: &bytes::Buffer, s: string) {
    let mutable start = 0
    {
        let mutable i = 0
        while i < s.length() {
            when s[i] is {
                '<' => {
                    out.write_string(s[start..<i])
                    out.write_string("&lt;")
                    start = i + 1
                }
                '&' => {
                    out.write_string(s[start..<i])
                    out.write_string("&amp;")
                    start = i + 1
                }
                '"' => {
                    out.write_string(s[start..<i])
                    out.write_string("&quot;")
                    start = i + 1
                }
                '\'' => {
                    out.write_string(s[start..<i])
                    out.write_string("&apos;")
                    start = i + 1
                }
                '>' => {
                    out.write_string(s[start..<i])
                    out.write_string("&gt;")
                    start = i + 1
                }
            }
            i += 1
        }
    }
    out.write_string(s[start..])
}
