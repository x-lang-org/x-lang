// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/doc/comment/print.x
module comment

import bytes
import fmt
import strings

// A Printer is a doc comment printer.
// The fields in the struct can be filled in before calling
// any of the printing methods
// in order to customize the details of the printing process.
export struct Printer {
    export heading_level: integer,
    export heading_id: (&Heading) -> string,
    export doc_link_url: (&DocLink) -> string,
    export doc_link_base_url: string,
    export text_prefix: string,
    export text_code_prefix: string,
    export text_width: integer,
}

function (p: &Printer).heading_level_inner() -> integer {
    if p.heading_level <= 0 {
        return 3
    }
    return p.heading_level
}

function (p: &Printer).heading_id_inner(mutable h: &Heading) -> string {
    if p.heading_id == nil {
        return h.default_id()
    }
    return p.heading_id(h)
}

function (p: &Printer).doc_link_url_inner(mutable link: &DocLink) -> string {
    if p.doc_link_url != nil {
        return p.doc_link_url(link)
    }
    return link.default_url(p.doc_link_base_url)
}

// DocLink.default_url constructs and returns the documentation URL for l,
// using baseURL as a prefix for links to other packages.
// The possible forms returned by DefaultURL are:
// - baseURL/ImportPath, for a link to another package
// - baseURL/ImportPath#Name, for a link to a const, func, type, or var in another package
// - baseURL/ImportPath#Recv.Name, for a link to a method in another package
// - #Name, for a link to a const, func, type, or var in this package
// - #Recv.Name, for a link to a method in this package
// If baseURL ends in a trailing slash, then DefaultURL inserts
// a slash between ImportPath and # in the anchored forms.
// For example, here are some baseURL values and URLs they can generate:
// "/pkg/" → "/pkg/math/#Sqrt"
// "/pkg"  → "/pkg/math#Sqrt"
// "/"     → "/math/#Sqrt"
// ""      → "/math#Sqrt"
export function (l: &DocLink).default_url(mutable base_url: string) -> string {
    if l.import_path != "" {
        let mutable slash = ""
        if strings::has_suffix(base_url, "/") {
            slash = "/"
        } else {
            base_url += "/"
        }
        when {
            l.name == "" => {
                return base_url + l.import_path + slash
            }
            l.recv != "" => {
                return base_url + l.import_path + slash + "#" + l.recv + "." + l.name
            }
            _ => {
                return base_url + l.import_path + slash + "#" + l.name
            }
        }
    }
    if l.recv != "" {
        return "#" + l.recv + "." + l.name
    }
    return "#" + l.name
}

// Heading.default_id returns the default anchor ID for the heading h.
// The default anchor ID is constructed by converting every
// character that is not alphanumeric ASCII to an underscore
// and then adding the prefix “hdr-”.
// For example, if the heading text is “Go Doc Comments”,
// the default ID is “hdr-Go_Doc_Comments”.
export function (h: &Heading).default_id() -> string {
    let mutable out = strings::Builder {}
    let mutable p = TextPrinter {}
    p.one_long_line(&out, h.text)
    let s = strings::trim_space(out.string())
    if s == "" {
        return ""
    }
    out.reset()
    out.write_string("hdr-")
    for r in s {
        if r < 0x80 and is_ident_ascii(r as byte) {
            out.write_byte(r as byte)
        } else {
            out.write_byte('_')
        }
    }
    return out.string()
}

struct CommentPrinter {
    export printer: &Printer,
}

export function (self_recv: CommentPrinter).comment(d: &Doc) -> [byte] {
    return self_recv.printer.comment(d)
}

export function (self_recv: CommentPrinter).html(d: &Doc) -> [byte] {
    return self_recv.printer.html(d)
}

export function (self_recv: CommentPrinter).markdown(d: &Doc) -> [byte] {
    return self_recv.printer.markdown(d)
}

export function (self_recv: CommentPrinter).text(d: &Doc) -> [byte] {
    return self_recv.printer.text(d)
}

function (self_recv: CommentPrinter).doc_link_url_inner(link: &DocLink) -> string {
    return self_recv.printer.doc_link_url_inner(link)
}

function (self_recv: CommentPrinter).heading_id_inner(h: &Heading) -> string {
    return self_recv.printer.heading_id_inner(h)
}

function (self_recv: CommentPrinter).heading_level_inner() -> integer {
    return self_recv.printer.heading_level_inner()
}

// Printer.comment returns the standard Go formatting of the `Doc`,
// without any comment markers.
export function (p: &Printer).comment(d: &Doc) -> [byte] {
    let mutable cp = &CommentPrinter { printer: p }
    let mutable out = bytes::Buffer {}
    for (i, x) in d.content {
        if i > 0 and blank_before(x) {
            out.write_string("\n")
        }
        cp.block(&out, x)
    }
    {
        let mutable i = 0
        while i < 2 {
            let used = i == 0
            let mutable first = true
            for def in d.links {
                if def.used == used {
                    if first {
                        out.write_string("\n")
                        first = false
                    }
                    out.write_string("[")
                    out.write_string(def.text)
                    out.write_string("]: ")
                    out.write_string(def.url)
                    out.write_string("\n")
                }
            }
            i += 1
        }
    }
    return out.bytes()
}

// blank_before reports whether the block x requires a blank line before it.
// All blocks do, except for Lists that return false from x.BlankBefore().
function blank_before(x: Block) -> boolean {
    {
        let (mutable x, ok) = try_as<&List>(x)
        if ok {
            return x.blank_before()
        }
    }
    return true
}

// CommentPrinter.block prints the block x to out.
function (mutable p: &CommentPrinter).block(mutable out: &bytes::Buffer, x: Block) {
    {
        let x = x
        when x is {
            _ => {
                fmt::fprintf(out, "?%T", x)
            }
            &Paragraph as x => {
                p.text_inner(out, "", x.text)
                out.write_string("\n")
            }
            &Heading as x => {
                out.write_string("# ")
                p.text_inner(out, "", x.text)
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
                    out.write_string(" ")
                    if item.number == "" {
                        out.write_string(" - ")
                    } else {
                        out.write_string(item.number)
                        out.write_string(". ")
                    }
                    for (i, blk) in item.content {
                        const FOUR_SPACE = "    "
                        if i > 0 {
                            out.write_string("\n" + FOUR_SPACE)
                        }
                        p.text_inner(out, FOUR_SPACE, (assert_as<&Paragraph>(blk)).text)
                        out.write_string("\n")
                    }
                }
            }
        }
    }
}

// CommentPrinter.text_inner prints the text sequence x to out.
function (mutable p: &CommentPrinter).text_inner(mutable out: &bytes::Buffer, indent: string, x: [Text]) {
    for t in x {
        when t is {
            Plain as t => {
                p.indent(out, indent, t as string)
            }
            Italic as t => {
                p.indent(out, indent, t as string)
            }
            &Link as t => {
                if t.auto {
                    p.text_inner(out, indent, t.text)
                } else {
                    out.write_string("[")
                    p.text_inner(out, indent, t.text)
                    out.write_string("]")
                }
            }
            &DocLink as t => {
                out.write_string("[")
                p.text_inner(out, indent, t.text)
                out.write_string("]")
            }
        }
    }
}

// CommentPrinter.indent prints s to out, indenting with the indent string
// after each newline in s.
function (p: &CommentPrinter).indent(mutable out: &bytes::Buffer, indent: string, mutable s: string) {
    while s != "" {
        let (line, rest, ok) = strings::cut(s, "\n")
        out.write_string(line)
        if ok {
            out.write_string("\n")
            out.write_string(indent)
        }
        s = rest
    }
}
