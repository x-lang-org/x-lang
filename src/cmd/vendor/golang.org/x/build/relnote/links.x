// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/build/relnote/links.go
module relnote

import fmt
import strings
import unicode
import unicode.utf8
import "golang.org/x/mod/module" as module_val
import "rsc.io/markdown" as md

// add_symbol_links looks for text like [Buffer] and
// [math.Max] and replaces them with links to standard library
// symbols and packages.
// It uses the given default package for links without a package.
function add_symbol_links(doc: &md::Document, default_package: string) {
    add_symbol_links_blocks(doc.blocks, default_package)
}

function add_symbol_links_blocks(bs: [md::Block], default_package: string) {
    for b in bs {
        add_symbol_links_block(b, default_package)
    }
}

function add_symbol_links_block(b: md::Block, default_package: string) {
    {
        let b = b
        when b is {
            &md::Heading as b => {
                add_symbol_links_block(b.text, default_package)
            }
            &md::Text as b => {
                b.inline = add_symbol_links_inlines(b.inline, default_package)
            }
            &md::List as b => {
                add_symbol_links_blocks(b.items, default_package)
            }
            &md::Item as b => {
                add_symbol_links_blocks(b.blocks, default_package)
            }
            &md::Paragraph as b => {
                add_symbol_links_block(b.text, default_package)
            }
            &md::Quote as b => {
                add_symbol_links_blocks(b.blocks, default_package)
            }
            &md::CodeBlock => {
            }
            &md::HTMLBlock => {
            }
            &md::Empty => {
            }
            &md::ThematicBreak => {
            }
            _ => {
                panic(fmt::sprintf("unknown block type %T", b))
            }
        }
    }
}

// add_symbol_links_inlines looks for symbol links in the slice of inline markdown
// elements. It returns a new slice of inline elements with links added.
function add_symbol_links_inlines(mutable ins: [md::Inline], default_package: string) -> [md::Inline] {
    ins = split_at_brackets(ins)
    let mutable res: [md::Inline] = nil
    {
        let mutable i = 0
        while i < ins.length() {
            {
                let txt = symbol_link_text(i, ins)
                if txt != "" {
                    let (link, ok) = symbol_link(txt, default_package)
                    if ok {
                        res = res.appending(link)
                        i += 2
                        i += 1
                        continue
                    }
                }
            }
            {
                let in = ins[i]
                when in is {
                    &md::Strong as in => {
                        res = res.appending(&md::Strong { marker: in.marker, inner: add_symbol_links_inlines(in.inner, default_package) })
                    }
                    &md::Emph as in => {
                        res = res.appending(&md::Emph { marker: in.marker, inner: add_symbol_links_inlines(in.inner, default_package) })
                    }
                    &md::Del as in => {
                        res = res.appending(&md::Del { marker: in.marker, inner: add_symbol_links_inlines(in.inner, default_package) })
                    }
                    _ => {
                        res = res.appending(in)
                    }
                }
            }
            i += 1
        }
    }
    return res
}

// split_at_brackets rewrites ins so that every '[' and ']' is the only character
// of its Plain.
// For example, the element
// [Plain("the [Buffer] is")]
// is rewritten to
// [Plain("the "), Plain("["), Plain("Buffer"), Plain("]"), Plain(" is")]
// This transformation simplifies looking for symbol links.
function split_at_brackets(ins: [md::Inline]) -> [md::Inline] {
    let mutable res: [md::Inline] = nil
    for in in ins {
        {
            let (p, ok) = try_as<&md::Plain>(in)
            if ok {
                let mutable text = p.text
                while text.length() > 0 {
                    let i = strings::index_any(text, "[]")
                    if i < 0 {
                        res = res.appending(&md::Plain { text: text })
                        break
                    }
                    if i > 0 {
                        res = res.appending(&md::Plain { text: text[..<i] })
                    }
                    res = res.appending(&md::Plain { text: text[i..<i + 1] })
                    text = text[i + 1..]
                }
            } else {
                res = res.appending(in)
            }
        }
    }
    return res
}

// symbol_link_text returns the text of a possible symbol link.
// It is given a slice of Inline elements and an index into the slice.
// If the index refers to a sequence of elements
// [Plain("["), Plain_or_Code(text), Plain("]")]
// and the brackets are adjacent to the right kind of characters for a link, then
// symbolLinkText returns the text of the middle element.
// Otherwise it returns the empty string.
function symbol_link_text(i: integer, ins: [md::Inline]) -> string {
    let plain_text = function(j: integer) -> string {
        if j < 0 or j >= ins.length() {
            return ""
        }
        {
            let (p, ok) = try_as<&md::Plain>(ins[j])
            if ok {
                return p.text
            }
        }
        return ""
    }
    if plain_text(i) != "[" {
        return ""
    }
    {
        let t = plain_text(i - 1)
        if t != "" {
            let (r, _) = utf8::decode_last_rune_in_string(t)
            if not is_link_adjacent_rune(r) {
                return ""
            }
        }
    }
    if plain_text(i + 2) != "]" {
        return ""
    }
    {
        let t = plain_text(i + 3)
        if t != "" {
            let (r, _) = utf8::decode_rune_in_string(t)
            if not is_link_adjacent_rune(r) {
                return ""
            }
        }
    }
    if i + 1 >= ins.length() {
        return ""
    }
    when ins[i + 1] is {
        &md::Plain as in => {
            return in.text
        }
        &md::Code as in => {
            return in.text
        }
        _ => {
            return ""
        }
    }
}

// symbol_link converts s into a Link and returns it and true, or nil and false if
// s is not a valid link or is surrounded by characters that disqualify it from being
// converted to a link.
// The argument s is the text between '[' and ']'.
function symbol_link(s: string, default_package: string) -> (md::Inline, boolean) {
    let (mutable pkg, mutable sym, ok) = split_ref(s)
    if not ok {
        return (nil, false)
    }
    if pkg == "" {
        if default_package == "" {
            return (nil, false)
        }
        pkg = default_package
    }
    if sym != "" {
        sym = "#" + sym
    }
    return (&md::Link { inner: [&md::Code { text: s }], url: fmt::sprintf("/pkg/%s%s", pkg, sym) }, true)
}

// is_link_adjacent_rune reports whether r can be adjacent to a symbol link.
// The logic is the same as the go/doc/comment package.
function is_link_adjacent_rune(r: character) -> boolean {
    return unicode::is_punct(r) or r == ' ' or r == '\t' or r == '\n'
}

// split_ref splits s into a package and possibly a symbol.
// Examples:
// splitRef("math.Max") => ("math", "Max", true)
// splitRef("bytes.Buffer.String") => ("bytes", "Buffer.String", true)
// splitRef("math") => ("math", "", true)
function split_ref(mutable s: string) -> (string, string, boolean) {
    let mutable pkg: string = ""
    let mutable name: string = ""
    let mutable ok: boolean = false
    s = strings::trim_prefix(s, "*")
    (pkg, name, ok) = split_doc_name(s)
    let mutable recv: string = ""
    if ok {
        (pkg, recv, _) = split_doc_name(pkg)
    }
    if pkg != "" {
        {
            let err = module_val::check_import_path(pkg)
            if err != nil {
                return ("", "", false)
            }
        }
    }
    if recv != "" {
        name = recv + "." + name
    }
    return (pkg, name, true)
}

// If text is of the form before.Name, where Name is a capitalized Go identifier,
// then splitDocName returns before, name, true.
// Otherwise it returns text, "", false.
function split_doc_name(text: string) -> (string, string, boolean) {
    let mutable before: string = ""
    let mutable name: string = ""
    let i = strings::last_index(text, ".")
    name = text[i + 1..]
    if not is_name(name) {
        return (text, "", false)
    }
    if i >= 0 {
        before = text[..<i]
    }
    return (before, name, true)
}

// is_name reports whether s is a capitalized Go identifier (like Name).
function is_name(s: string) -> boolean {
    let (t, ok) = ident(s)
    if not ok or t != s {
        return false
    }
    let (r, _) = utf8::decode_rune_in_string(s)
    return unicode::is_upper(r)
}

// ident checks whether s begins with a Go identifier.
// If so, it returns the identifier, which is a prefix of s, and ok == true.
// Otherwise it returns "", false.
// The caller should skip over the first id.length() bytes of s
// before further processing.
function ident(s: string) -> (string, boolean) {
    let mutable n = 0
    while n < s.length() {
        {
            let c = s[n]
            if c < utf8::RUNE_SELF {
                if is_ident_ascii(c) and (n > 0 or c < '0' or c > '9') {
                    n += 1
                    continue
                }
                break
            }
        }
        let (r, nr) = utf8::decode_rune_in_string(s[n..])
        if unicode::is_letter(r) {
            n += nr
            continue
        }
        break
    }
    return (s[..<n], n > 0)
}

// is_ident_ascii reports whether c is an ASCII identifier byte.
function is_ident_ascii(c: byte) -> boolean {
    // MASK is a 128-bit bitmap with 1s for allowed bytes,
    // so that the byte c can be tested with a shift and an and.
    // If c > 128, then 1<<c and 1<<(c-64) will both be zero,
    // and this function will return false.
    const MASK = 0 | (((1 << 26) - 1) << 'A') | (((1 << 26) - 1) << 'a') | (((1 << 10) - 1) << '0') | (1 << '_')
    return (((1 as uint64) << c) & (MASK & ((1 << 64) - 1))) | (((1 as uint64) << (c - 64)) & (MASK >> 64)) != 0
}
