// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/doc/comment/markdown.x
module comment

import bytes
import fmt
import strings

// An mdPrinter holds the state needed for printing a Doc as Markdown.
struct MdPrinter {
    export printer: &Printer,
    heading_prefix: string,
    raw: bytes::Buffer,
}

export function (self_recv: MdPrinter).comment(d: &Doc) -> [byte] {
    return self_recv.printer.comment(d)
}

export function (self_recv: MdPrinter).html(d: &Doc) -> [byte] {
    return self_recv.printer.html(d)
}

export function (self_recv: MdPrinter).markdown(d: &Doc) -> [byte] {
    return self_recv.printer.markdown(d)
}

export function (self_recv: MdPrinter).text(d: &Doc) -> [byte] {
    return self_recv.printer.text(d)
}

function (self_recv: MdPrinter).doc_link_url_inner(link: &DocLink) -> string {
    return self_recv.printer.doc_link_url_inner(link)
}

function (self_recv: MdPrinter).heading_id_inner(h: &Heading) -> string {
    return self_recv.printer.heading_id_inner(h)
}

function (self_recv: MdPrinter).heading_level_inner() -> integer {
    return self_recv.printer.heading_level_inner()
}

// Printer.markdown returns a Markdown formatting of the Doc.
// See the `Printer` documentation for ways to customize the Markdown output.
export function (mutable p: &Printer).markdown(d: &Doc) -> [byte] {
    let mutable mp = &MdPrinter { printer: p, heading_prefix: strings::repeat("#", p.heading_level_inner()) + " " }
    let mutable out = bytes::Buffer {}
    for (i, x) in d.content {
        if i > 0 {
            out.write_byte('\n')
        }
        mp.block(&out, x)
    }
    return out.bytes()
}

// MdPrinter.block prints the block x to out.
function (mutable p: &MdPrinter).block(mutable out: &bytes::Buffer, x: Block) {
    {
        let x = x
        when x is {
            _ => {
                fmt::fprintf(out, "?%T", x)
            }
            &Paragraph as x => {
                p.text_inner(out, x.text)
                out.write_string("\n")
            }
            &Heading as x => {
                out.write_string(p.heading_prefix)
                p.text_inner(out, x.text)
                {
                    let id = p.printer.heading_id_inner(x)
                    if id != "" {
                        out.write_string(" {#")
                        out.write_string(id)
                        out.write_string("}")
                    }
                }
                out.write_string("\n")
            }
            &Code as x => {
                let mutable md = x.text
                while md != "" {
                    let mutable line: string = ""
                    (line, md, _) = strings::cut(md, "\n")
                    if line != "" {
                        out.write_string("\t")
                        out.write_string(line)
                    }
                    out.write_string("\n")
                }
            }
            &List as x => {
                let loose = x.blank_between()
                for (i, item) in x.items {
                    if i > 0 and loose {
                        out.write_string("\n")
                    }
                    {
                        let n = item.number
                        if n != "" {
                            out.write_string(" ")
                            out.write_string(n)
                            out.write_string(". ")
                        } else {
                            out.write_string("  - ")
                        }
                    }
                    for (i, blk) in item.content {
                        const FOUR_SPACE = "    "
                        if i > 0 {
                            out.write_string("\n" + FOUR_SPACE)
                        }
                        p.text_inner(out, (assert_as<&Paragraph>(blk)).text)
                        out.write_string("\n")
                    }
                }
            }
        }
    }
}

// MdPrinter.text_inner prints the text sequence x to out.
function (mutable p: &MdPrinter).text_inner(mutable out: &bytes::Buffer, x: [Text]) {
    p.raw.reset()
    p.raw_text(&p.raw, x)
    let mutable line = bytes::trim_space(p.raw.bytes())
    if line.length() == 0 {
        return
    }
    when line[0] is {
        '+' | '-' | '*' | '#' => {
            out.write_byte('\\')
        }
        '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => {
            let mutable i = 1
            while i < line.length() and '0' <= line[i] and line[i] <= '9' {
                i += 1
            }
            if i < line.length() and (line[i] == '.' or line[i] == ')') {
                out.write(line[..<i])
                out.write_byte('\\')
                line = line[i..]
            }
        }
    }
    out.write(line)
}

// MdPrinter.raw_text prints the text sequence x to out,
// without worrying about escaping characters
// that have special meaning at the start of a Markdown line.
function (mutable p: &MdPrinter).raw_text(mutable out: &bytes::Buffer, x: [Text]) {
    for t in x {
        when t is {
            Plain as t => {
                p.escape(out, t as string)
            }
            Italic as t => {
                out.write_string("*")
                p.escape(out, t as string)
                out.write_string("*")
            }
            &Link as t => {
                out.write_string("[")
                p.raw_text(out, t.text)
                out.write_string("](")
                out.write_string(t.url)
                out.write_string(")")
            }
            &DocLink as t => {
                let mutable url = p.printer.doc_link_url_inner(t)
                if url != "" {
                    out.write_string("[")
                }
                p.raw_text(out, t.text)
                if url != "" {
                    out.write_string("](")
                    url = strings::replace_all(url, "(", "%28")
                    url = strings::replace_all(url, ")", "%29")
                    out.write_string(url)
                    out.write_string(")")
                }
            }
        }
    }
}

// MdPrinter.escape prints s to out as plain text,
// escaping special characters to avoid being misinterpreted
// as Markdown markup sequences.
function (p: &MdPrinter).escape(mutable out: &bytes::Buffer, s: string) {
    let mutable start = 0
    {
        let mutable i = 0
        while i < s.length() {
            when s[i] is {
                '\n' => {
                    out.write_string(s[start..<i])
                    out.write_byte(' ')
                    start = i + 1
                    i += 1
                    continue
                }
                '`' | '_' | '*' | '[' | '<' | '\\' => {
                    out.write_string(s[start..<i])
                    out.write_byte('\\')
                    out.write_byte(s[i])
                    start = i + 1
                }
            }
            i += 1
        }
    }
    out.write_string(s[start..])
}
