// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/rsc.io/markdown/code.go
module markdown

import bytes
import fmt
import strings

export struct CodeBlock {
    export position: Position,
    export fence: string,
    export info: string,
    export text: [string],
}

export function (self_recv: CodeBlock).pos() -> Position {
    return self_recv.position.pos()
}

export function (mutable b: &CodeBlock).print_html(mutable buf: &bytes::Buffer) {
    if buf.len() > 0 and buf.bytes()[buf.len() - 1] != '\n' {
        buf.write_string("\n")
    }
    buf.write_string("<pre><code")
    if b.info != "" {
        let mutable lang = b.info
        for (i, c) in lang {
            if is_unicode_space(c) {
                lang = lang[..<i]
                break
            }
        }
        fmt::fprintf(buf, " class=\"language-%s\"", html_quote_escaper.replace(lang))
    }
    buf.write_string(">")
    if b.fence == "" {
        while b.text.length() > 0 and trim_space_tab(b.text[b.text.length() - 1]) == "" {
            b.text = b.text[..<b.text.length() - 1]
        }
    }
    for s in b.text {
        buf.write_string(html_escaper.replace(s))
        buf.write_string("\n")
    }
    buf.write_string("</code></pre>\n")
}

function (b: &CodeBlock).print_markdown(buf: &bytes::Buffer, s: MdState) {
    let mutable prefix1 = s.prefix1
    if prefix1 == "" {
        prefix1 = s.prefix
    }
    if b.fence == "" {
        for (i, line) in b.text {
            if i == b.text.length() - 1 and line.length() == 0 {
                break
            }
            let mutable pre = s.prefix
            if i == 0 {
                pre = prefix1
            }
            fmt::fprintf(buf, "%s%s%s\n", pre, "    ", line)
        }
    } else {
        fmt::fprintf(buf, "%s%s\n", prefix1, b.fence)
        for line in b.text {
            fmt::fprintf(buf, "%s%s\n", s.prefix, line)
        }
        fmt::fprintf(buf, "%s%s\n", s.prefix, b.fence)
    }
}

function new_pre(mutable p: &ParseState, s: Line) -> (Line, boolean) {
    let mutable peek2 = s
    if p.para() == nil and peek2.trim_space(4, 4, false) and not peek2.is_blank() {
        let mutable b = &PreBuilder {}
        p.add_block(b)
        p.corner = p.corner or peek2.nl != '\n'
        b.text = b.text.appending(peek2.string())
        return (Line {}, true)
    }
    return (s, false)
}

function new_fence(mutable p: &ParseState, s: Line) -> (Line, boolean) {
    let mutable fence: string = ""
    let mutable info: string = ""
    let mutable n: integer = 0
    let mutable peek = s
    if peek.trim_fence(&fence, &info, &n) {
        if fence[0] == '~' and info != "" {
            p.corner = true
        } else if info != "" and not is_letter(info[0]) {
            p.corner = true
        }
        for c in info {
            if is_unicode_space(c) {
                if c != ' ' {
                    p.corner = true
                }
                break
            }
        }
        p.add_block(&FenceBuilder { fence: fence, info: info, n: n, text: nil })
        return (Line {}, true)
    }
    return (s, false)
}

function (mutable s: &Line).trim_fence(mutable fence: &string, mutable info: &string, mutable n: &integer) -> boolean {
    let mutable t = *s
    *n = 0
    while *n < 3 and t.trim_space(1, 1, false) {
        *n += 1
    }
    {
        let c = t.peek()
        when c is {
            '`' | '~' => {
                let f = t.string()
                let mutable n = 0
                {
                    let mutable i = 0
                    loop {
                        if not t.trim(c) {
                            if i >= 3 {
                                break
                            }
                            return false
                        }
                        n += 1
                        i += 1
                    }
                }
                let mutable txt = md_unescaper.replace(t.trim_string())
                if c == '`' and strings::contains(txt, "`") {
                    return false
                }
                txt = trim_space_tab(txt)
                *info = txt
                *fence = f[..<n]
                *s = Line {}
                return true
            }
        }
    }
    return false
}

// For indented code blocks.
struct PreBuilder {
    indent: string,
    text: [string],
}

function (mutable c: &PreBuilder).extend(mutable p: &ParseState, mutable s: Line) -> (Line, boolean) {
    if not s.trim_space(4, 4, true) {
        return (s, false)
    }
    c.text = c.text.appending(s.string())
    p.corner = p.corner or s.nl != '\n'
    return (Line {}, true)
}

function (b: &PreBuilder).build(p: BuildState) -> Block {
    return &CodeBlock { position: p.pos(), fence: "", info: "", text: b.text }
}

struct FenceBuilder {
    fence: string,
    info: string,
    n: integer,
    text: [string],
}

function (mutable c: &FenceBuilder).extend(mutable p: &ParseState, mutable s: Line) -> (Line, boolean) {
    let mutable fence: string = ""
    let mutable info: string = ""
    let mutable n: integer = 0
    {
        let mutable t = s
        if t.trim_fence(&fence, &info, &n) and strings::has_prefix(fence, c.fence) and info == "" {
            return (Line {}, false)
        }
    }
    if not s.trim_space(c.n, c.n, false) {
        p.corner = true
        s.trim_space(0, c.n, false)
    }
    c.text = c.text.appending(s.string())
    p.corner = p.corner or s.nl != '\n'
    return (Line {}, true)
}

function (c: &FenceBuilder).build(p: BuildState) -> Block {
    return &CodeBlock { position: p.pos(), fence: c.fence, info: c.info, text: c.text }
}
