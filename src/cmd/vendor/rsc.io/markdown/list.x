// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/rsc.io/markdown/list.go
module markdown

import bytes
import fmt
import strings

export struct List {
    export position: Position,
    export bullet: character,
    export start: integer,
    export loose: boolean,
    export items: [Block],
}

export function (self_recv: List).pos() -> Position {
    return self_recv.position.pos()
}

export struct Item {
    export position: Position,
    export blocks: [Block],
    width: integer,
}

export function (self_recv: Item).pos() -> Position {
    return self_recv.position.pos()
}

export function (b: &List).print_html(mutable buf: &bytes::Buffer) {
    if b.bullet == '.' or b.bullet == ')' {
        buf.write_string("<ol")
        if b.start != 1 {
            fmt::fprintf(buf, " start=\"%d\"", b.start)
        }
        buf.write_string(">\n")
    } else {
        buf.write_string("<ul>\n")
    }
    for c in b.items {
        c.print_html(buf)
    }
    if b.bullet == '.' or b.bullet == ')' {
        buf.write_string("</ol>\n")
    } else {
        buf.write_string("</ul>\n")
    }
}

function (b: &List).print_markdown(mutable buf: &bytes::Buffer, mutable s: MdState) {
    if buf.len() > 0 and buf.bytes()[buf.len() - 1] != '\n' {
        buf.write_byte('\n')
    }
    s.bullet = b.bullet
    s.num = b.start
    for (i, item) in b.items {
        if i > 0 and b.loose {
            buf.write_byte('\n')
        }
        item.print_markdown(buf, s)
        s.num += 1
    }
}

function (b: &Item).print_markdown(buf: &bytes::Buffer, mutable s: MdState) {
    let mutable marker: string = ""
    if s.bullet == '.' or s.bullet == ')' {
        marker = fmt::sprintf("%d%c ", s.num, s.bullet)
    } else {
        marker = fmt::sprintf("%c ", s.bullet)
    }
    marker = strings::repeat(" ", b.width - marker.length()) + marker
    s.prefix1 = s.prefix + marker
    s.prefix += strings::repeat(" ", marker.length())
    print_markdown_blocks(b.blocks, buf, s)
}

export function (b: &Item).print_html(mutable buf: &bytes::Buffer) {
    buf.write_string("<li>")
    if b.blocks.length() > 0 {
        {
            let (_, ok) = try_as<&Text>(b.blocks[0])
            if not ok {
                buf.write_string("\n")
            }
        }
    }
    for (i, c) in b.blocks {
        c.print_html(buf)
        if i + 1 < b.blocks.length() {
            {
                let (_, ok) = try_as<&Text>(c)
                if ok {
                    buf.write_string("\n")
                }
            }
        }
    }
    buf.write_string("</li>\n")
}

struct ListBuilder {
    bullet: character,
    num: integer,
    loose: boolean,
    item: &ItemBuilder,
    todo: () -> Line,
}

function (mutable b: &ListBuilder).build(p: BuildState) -> Block {
    let blocks = p.blocks()
    let mutable pos = p.pos()
    pos.end_line = blocks[blocks.length() - 1].pos().end_line
    label 'loose:
    for (i, c) in blocks {
        let c = assert_as<&Item>(c)
        if i + 1 < blocks.length() {
            if blocks[i + 1].pos().start_line - c.position.end_line > 1 {
                b.loose = true
                break 'loose
            }
        }
        for (j, d) in c.blocks {
            let end_line = d.pos().end_line
            if j + 1 < c.blocks.length() {
                if c.blocks[j + 1].pos().start_line - end_line > 1 {
                    b.loose = true
                    break 'loose
                }
            }
        }
    }
    if not b.loose {
        for c in blocks {
            let mutable c = assert_as<&Item>(c)
            for (i, d) in c.blocks {
                {
                    let (p, ok) = try_as<&Paragraph>(d)
                    if ok {
                        c.blocks[i] = p.text
                    }
                }
            }
        }
    }
    return &List { position: pos, bullet: b.bullet, start: b.num, loose: b.loose, items: p.blocks() }
}

function (mutable b: &ItemBuilder).build(p: BuildState) -> Block {
    b.list.item = nil
    return &Item { position: p.pos(), blocks: p.blocks(), width: b.width }
}

function (c: &ListBuilder).extend(p: &ParseState, mutable s: Line) -> (Line, boolean) {
    let d = c.item
    if (d != nil and s.trim_space(d.width, d.width, true)) or (d == nil and s.is_blank()) {
        return (s, true)
    }
    return (s, false)
}

function (mutable c: &ItemBuilder).extend(p: &ParseState, mutable s: Line) -> (Line, boolean) {
    if s.is_blank() and not c.have_content {
        return (s, false)
    }
    if s.is_blank() {
        return (Line {}, true)
    }
    if not s.is_blank() {
        c.have_content = true
    }
    return (s, true)
}

function new_list_item(mutable p: &ParseState, mutable s: Line) -> (Line, boolean) {
    {
        let (mutable list, ok) = try_as<&ListBuilder>(p.cur_b())
        if ok and list.todo != nil {
            s = list.todo()
            list.todo = nil
            return (s, true)
        }
    }
    if p.start_list_item(&s) {
        return (s, true)
    }
    return (s, false)
}

function (mutable p: &ParseState).start_list_item(s: &Line) -> boolean {
    let mutable t = *s
    let mutable n = 0
    {
        let mutable i = 0
        while i < 3 {
            if not t.trim_space(1, 1, false) {
                break
            }
            n += 1
            i += 1
        }
    }
    let mutable bullet = t.peek()
    let mutable num: integer = 0
    label 'switch:
    when bullet is {
        '-' | '*' | '+' => {
            t.trim(bullet)
            n += 1
        }
        '0' | '1' | '2' | '3' | '4' | '5' | '6' | '7' | '8' | '9' => {
            {
                let mutable j = t.i
                loop {
                    if j >= t.text.length() {
                        return false
                    }
                    let c = t.text[j]
                    if c == '.' or c == ')' {
                        bullet = c
                        j += 1
                        n += j - t.i
                        t.i = j
                        break 'switch
                    }
                    if c < '0' or '9' < c {
                        return false
                    }
                    if j - t.i >= 9 {
                        return false
                    }
                    num = num * 10 + (c as integer) - '0'
                    j += 1
                }
            }
        }
        _ => {
            return false
        }
    }
    if not t.trim_space(1, 1, true) {
        return false
    }
    n += 1
    let mutable tt = t
    let mutable m = 0
    {
        let mutable i = 0
        while i < 3 and tt.trim_space(1, 1, false) {
            m += 1
            i += 1
        }
    }
    if not tt.trim_space(1, 1, true) {
        n += m
        t = tt
    }
    let mutable list: &ListBuilder = nil
    {
        let (c, ok) = try_as<&ListBuilder>(p.next_b())
        if ok {
            list = c
        }
    }
    if list == nil or list.bullet != bullet as character {
        if list == nil and p.para() != nil and (t.is_blank() or ((bullet == '.' or bullet == ')') and num != 1)) {
            p.corner = true
            return false
        }
        list = &ListBuilder { bullet: bullet as character, num: num }
        p.add_block(list)
    }
    let b = &ItemBuilder { list: list, width: n, have_content: not t.is_blank() }
    list.todo = function() -> Line {
        p.add_block(b)
        list.item = b
        return t
    }
    return true
}

function (mutable p: &ParseState).task_list(list: &List) {
    for item in list.items {
        let item = assert_as<&Item>(item)
        if item.blocks.length() == 0 {
            continue
        }
        let mutable text: &Text = nil
        when item.blocks[0] is {
            _ => {
                continue
            }
            &Paragraph as b => {
                text = b.text
            }
            &Text as b => {
                text = b
            }
        }
        if text.inline.length() < 1 {
            continue
        }
        let (pl, ok) = try_as<&Plain>(text.inline[0])
        if not ok {
            continue
        }
        let s = pl.text
        if s.length() < 4 or s[0] != '[' or s[2] != ']' or (s[1] != ' ' and s[1] != 'x' and s[1] != 'X') {
            continue
        }
        if s[3] != ' ' and s[3] != '\t' {
            p.corner = true
            continue
        }
        text.inline = [&Task { checked: s[1] == 'x' or s[1] == 'X' }, &Plain { text: s["[x]".length()..] }].extend(text.inline[1..])
    }
}

function ins(first: Inline, mutable x: [Inline]) -> [Inline] {
    x = x.appending(nil)
    x[1..].copy_from(x)
    x[0] = first
    return x
}

export struct Task {
    export checked: boolean,
}

export function (x: &Task).inline() {
}

export function (x: &Task).print_html(mutable buf: &bytes::Buffer) {
    buf.write_string("<input ")
    if x.checked {
        buf.write_string("checked=\"\" ")
    }
    buf.write_string("disabled=\"\" type=\"checkbox\">")
}

function (mutable x: &Task).print_markdown(buf: &bytes::Buffer) {
    x.print_text(buf)
}

export function (x: &Task).print_text(mutable buf: &bytes::Buffer) {
    buf.write_byte('[')
    if x.checked {
        buf.write_byte('x')
    } else {
        buf.write_byte(' ')
    }
    buf.write_byte(']')
    buf.write_byte(' ')
}

function list_corner(list: &List) -> boolean {
    for item in list.items {
        let item = assert_as<&Item>(item)
        if item.blocks.length() == 0 {
            return true
        }
        when item.blocks[0] is {
            &List | &ThematicBreak | &CodeBlock => {
                return true
            }
        }
    }
    return false
}
