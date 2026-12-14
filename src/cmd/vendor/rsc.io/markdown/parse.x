// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/rsc.io/markdown/parse.go
module markdown

import bytes
import fmt
import reflect
import slices
import strings

// Block is implemented by:
// CodeBLock
// Document
// Empty
// HTMLBlock
// Heading
// Item
// List
// Paragraph
// Quote
// Text
// ThematicBreak
export interface Block {
    function pos() -> Position
    function print_html(buf: &bytes::Buffer)
    private function print_markdown(buf: &bytes::Buffer, s: MdState)
}

struct MdState {
    prefix: string,
    prefix1: string,
    bullet: character,
    num: integer,
}

export struct Position {
    export start_line: integer,
    export end_line: integer,
}

export function (p: Position).pos() -> Position {
    return p
}

interface BuildState {
    private function blocks() -> [Block]
    private function pos() -> Position
    private function last() -> Block
    private function delete_last()
    private function link(label: string) -> &Link
    private function define_link(label: string, link: &Link)
    private function new_text(pos: Position, text: string) -> &Text
}

interface BlockBuilder {
    private function extend(p: &ParseState, s: Line) -> (Line, boolean)
    private function build(_: BuildState) -> Block
}

struct OpenBlock {
    builder: BlockBuilder,
    inner: [Block],
    pos: Position,
}

struct ItemBuilder {
    list: &ListBuilder,
    width: integer,
    have_content: boolean,
}

function (mutable p: &ParseState).last() -> Block {
    let ob = &p.stack[p.stack.length() - 1]
    return ob.inner[ob.inner.length() - 1]
}

function (mutable p: &ParseState).delete_last() {
    let mutable ob = &p.stack[p.stack.length() - 1]
    ob.inner = ob.inner[..<ob.inner.length() - 1]
}

export struct Text {
    export position: Position,
    export inline: [Inline],
    raw: string,
}

export function (self_recv: Text).pos() -> Position {
    return self_recv.position.pos()
}

export function (b: &Text).print_html(buf: &bytes::Buffer) {
    for x in b.inline {
        x.print_html(buf)
    }
}

function (b: &Text).print_markdown(mutable buf: &bytes::Buffer, s: MdState) {
    if s.prefix1 != "" {
        buf.write_string(s.prefix1)
    } else {
        buf.write_string(s.prefix)
    }
    let mutable prev: Inline = nil
    for x in b.inline {
        when prev is {
            &SoftBreak | &HardBreak => {
                buf.write_string(s.prefix)
            }
        }
        x.print_markdown(buf)
        prev = x
    }
    buf.write_byte('\n')
}

struct RootBuilder {}

function (b: &RootBuilder).build(p: BuildState) -> Block {
    return &Document { position: p.pos(), blocks: p.blocks(), links: (assert_as<&ParseState>(p)).links }
}

export struct Document {
    export position: Position,
    export blocks: [Block],
    export links: {string: &Link},
}

export function (self_recv: Document).pos() -> Position {
    return self_recv.position.pos()
}

// A Parser is a Markdown parser.
// The exported fields in the struct can be filled in before calling
// `Parser.parse` in order to customize the details of the parsing process.
// A Parser is safe for concurrent use by multiple tasks.
export struct Parser {
    export heading_i_ds: boolean,
    export strikethrough: boolean,
    export task_list_items: boolean,
    export auto_link_text: boolean,
    export auto_link_assume_http: boolean,
    export table: boolean,
    export emoji: boolean,
    export smart_dot: boolean,
    export smart_dash: boolean,
    export smart_quote: boolean,
}

struct ParseState {
    export parser: &Parser,
    root: &Document,
    links: {string: &Link},
    lineno: integer,
    stack: [OpenBlock],
    line_depth: integer,
    corner: boolean,
    s: string,
    emitted: integer,
    list: [Inline],
    lists: [&List],
    texts: [&Text],
    backticks: BacktickParser,
}

export function (self_recv: ParseState).parse(text: string) -> &Document {
    return self_recv.parser.parse(text)
}

function (self_recv: ParseState).parse_inner(text: string) -> (&Document, boolean) {
    return self_recv.parser.parse_inner(text)
}

function (mutable p: &ParseState).new_text(pos: Position, text: string) -> &Text {
    let b = &Text { position: pos, raw: text }
    p.texts = p.texts.appending(b)
    return b
}

function (mutable p: &ParseState).blocks() -> [Block] {
    let b = &p.stack[p.stack.length() - 1]
    return b.inner
}

function (mutable p: &ParseState).pos() -> Position {
    let b = &p.stack[p.stack.length() - 1]
    return b.pos
}

export function (mutable p: &Parser).parse(text: string) -> &Document {
    let (d, _) = p.parse_inner(text)
    return d
}

function (p: &Parser).parse_inner(mutable text: string) -> (&Document, boolean) {
    let mutable ps = ParseState {}
    ps.parser = p
    if strings::contains(text, "\x00") {
        text = strings::replace_all(text, "\x00", "\uFFFD")
        ps.corner = true
    }
    ps.line_depth = -1
    ps.add_block(&RootBuilder {})
    while text != "" {
        let mutable ln: string = ""
        let i = strings::index(text, "\n")
        let j = strings::index(text, "\r")
        let mutable nl: byte = 0
        when {
            j >= 0 and (i < 0 or j < i) => {
                ln = text[..<j]
                if i == j + 1 {
                    text = text[j + 2..]
                    nl = '\r' + '\n'
                } else {
                    text = text[j + 1..]
                    nl = '\r'
                }
            }
            i >= 0 => {
                (ln, text) = (text[..<i], text[i + 1..])
                nl = '\n'
            }
            _ => {
                (ln, text) = (text, "")
            }
        }
        ps.lineno += 1
        ps.add_line(Line { text: ln, nl: nl })
    }
    ps.trim_stack(0)
    for t in ps.texts {
        t.inline = ps.inline(t.raw)
    }
    if p.task_list_items {
        for list in ps.lists {
            ps.task_list(list)
        }
    }
    return (ps.root, ps.corner)
}

function (p: &ParseState).cur_b() -> BlockBuilder {
    if p.line_depth < p.stack.length() {
        return p.stack[p.line_depth].builder
    }
    return nil
}

function (p: &ParseState).next_b() -> BlockBuilder {
    if p.line_depth + 1 < p.stack.length() {
        return p.stack[p.line_depth + 1].builder
    }
    return nil
}

function (mutable p: &ParseState).trim_stack(depth: integer) {
    if p.stack.length() < depth {
        panic("trimStack")
    }
    while p.stack.length() > depth {
        p.close_block()
    }
}

function (mutable p: &ParseState).add_block(c: BlockBuilder) {
    p.trim_stack(p.line_depth + 1)
    p.stack = p.stack.appending(OpenBlock {})
    let mutable ob = &p.stack[p.stack.length() - 1]
    ob.builder = c
    ob.pos.start_line = p.lineno
    ob.pos.end_line = p.lineno
}

function (mutable p: &ParseState).done_block(b: Block) {
    p.trim_stack(p.line_depth + 1)
    let mutable ob = &p.stack[p.stack.length() - 1]
    ob.inner = ob.inner.appending(b)
}

function (p: &ParseState).para() -> &ParaBuilder {
    {
        let (b, ok) = try_as<&ParaBuilder>(p.stack[p.stack.length() - 1].builder)
        if ok {
            return b
        }
    }
    return nil
}

function (mutable p: &ParseState).close_block() -> Block {
    let b = &p.stack[p.stack.length() - 1]
    if b.builder == nil {
        println("closeBlock", p.stack.length() - 1)
    }
    let blk = b.builder.build(p)
    {
        let (list, ok) = try_as<&List>(blk)
        if ok {
            p.corner = p.corner or list_corner(list)
            if p.parser.task_list_items {
                p.lists = p.lists.appending(list)
            }
        }
    }
    p.stack = p.stack[..<p.stack.length() - 1]
    if p.stack.length() > 0 {
        let mutable b = &p.stack[p.stack.length() - 1]
        b.inner = b.inner.appending(blk)
    } else {
        p.root = assert_as<&Document>(blk)
    }
    return blk
}

function (p: &ParseState).link(label: string) -> &Link {
    return p.links[label]
}

function (mutable p: &ParseState).define_link(label: string, link: &Link) {
    if p.links == nil {
        p.links = ({string: &Link})::new()
    }
    p.links[label] = link
}

struct Line {
    spaces: integer,
    i: integer,
    tab: integer,
    text: string,
    nl: byte,
}

function (mutable p: &ParseState).add_line(mutable s: Line) {
    p.line_depth = 0
    while p.line_depth + 1 < p.stack.length() {
        let mutable old = s
        let mutable ok: boolean = false
        (s, ok) = p.stack[p.line_depth + 1].builder.extend(p, s)
        if not old.is_blank() and (ok or s != old) {
            p.stack[p.line_depth + 1].pos.end_line = p.lineno
        }
        if not ok {
            break
        }
        p.line_depth += 1
    }
    if s.is_blank() {
        p.trim_stack(p.line_depth + 1)
        return
    }
    label 'prefixes:
    for fn in news {
        {
            let (l, ok) = fn(p, s)
            if ok {
                s = l
                if s.is_blank() {
                    return
                }
                p.line_depth += 1
                jump 'prefixes
            }
        }
    }
    new_para(p, s)
}

function (c: &RootBuilder).extend(p: &ParseState, s: Line) -> (Line, boolean) {
    panic("root extend")
}

let news: [(&ParseState, Line) -> (Line, boolean)] = [
    new_quote, new_atx_heading, new_setext_heading, new_hr, new_list_item, new_html, new_fence,
    new_pre
]

function (s: &Line).peek() -> byte {
    if s.spaces > 0 {
        return ' '
    }
    if s.i >= s.text.length() {
        return 0
    }
    return s.text[s.i]
}

function (mutable s: &Line).skip_space() {
    s.spaces = 0
    while s.i < s.text.length() and (s.text[s.i] == ' ' or s.text[s.i] == '\t') {
        s.i += 1
    }
}

function (mutable s: &Line).trim_space(min: integer, max: integer, eol_ok: boolean) -> boolean {
    let mutable t = *s
    {
        let mutable n = 0
        while n < max {
            if t.spaces > 0 {
                t.spaces -= 1
                n += 1
                continue
            }
            if t.i >= t.text.length() and eol_ok {
                n += 1
                continue
            }
            if t.i < t.text.length() {
                when t.text[t.i] is {
                    '\t' => {
                        t.spaces = 4 - ((t.i - t.tab) & 3) - 1
                        t.i += 1
                        t.tab = t.i
                        n += 1
                        continue
                    }
                    ' ' => {
                        t.i += 1
                        n += 1
                        continue
                    }
                }
            }
            if n >= min {
                break
            }
            return false
            n += 1
        }
    }
    *s = t
    return true
}

function (mutable s: &Line).trim(c: byte) -> boolean {
    if s.spaces > 0 {
        if c == ' ' {
            s.spaces -= 1
            return true
        }
        return false
    }
    if s.i < s.text.length() and s.text[s.i] == c {
        s.i += 1
        return true
    }
    return false
}

function (s: &Line).string() -> string {
    when s.spaces is {
        0 => {
            return s.text[s.i..]
        }
        1 => {
            return " " + s.text[s.i..]
        }
        2 => {
            return "  " + s.text[s.i..]
        }
        3 => {
            return "   " + s.text[s.i..]
        }
    }
    panic("bad spaces")
}

function trim_left_space_tab(s: string) -> string {
    let mutable i = 0
    while i < s.length() and (s[i] == ' ' or s[i] == '\t') {
        i += 1
    }
    return s[i..]
}

function trim_right_space_tab(s: string) -> string {
    let mutable j = s.length()
    while j > 0 and (s[j - 1] == ' ' or s[j - 1] == '\t') {
        j -= 1
    }
    return s[..<j]
}

function trim_space_tab(mutable s: string) -> string {
    let mutable i = 0
    while i < s.length() and (s[i] == ' ' or s[i] == '\t') {
        i += 1
    }
    s = s[i..]
    let mutable j = s.length()
    while j > 0 and (s[j - 1] == ' ' or s[j - 1] == '\t') {
        j -= 1
    }
    return s[..<j]
}

function trim_space(mutable s: string) -> string {
    let mutable i = 0
    while i < s.length() and (s[i] == ' ' or s[i] == '\t') {
        i += 1
    }
    s = s[i..]
    let mutable j = s.length()
    while j > 0 and (s[j - 1] == ' ' or s[j - 1] == '\t') {
        j -= 1
    }
    return s[..<j]
}

function trim_space_tab_newline(mutable s: string) -> string {
    let mutable i = 0
    while i < s.length() and (s[i] == ' ' or s[i] == '\t' or s[i] == '\n') {
        i += 1
    }
    s = s[i..]
    let mutable j = s.length()
    while j > 0 and (s[j - 1] == ' ' or s[j - 1] == '\t' or s[j - 1] == '\n') {
        j -= 1
    }
    return s[..<j]
}

function (s: &Line).is_blank() -> boolean {
    return trim_left_space_tab(s.text[s.i..]) == ""
}

function (s: &Line).eof() -> boolean {
    return s.i >= s.text.length()
}

function (s: &Line).trim_space_string() -> string {
    return trim_left_space_tab(s.text[s.i..])
}

function (s: &Line).trim_string() -> string {
    return trim_space_tab(s.text[s.i..])
}

export function to_html(b: Block) -> string {
    let mutable buf = bytes::Buffer {}
    b.print_html(&buf)
    return buf.string()
}

export function to_markdown(b: Block) -> string {
    let mutable buf = bytes::Buffer {}
    b.print_markdown(&buf, MdState {})
    let mutable s = buf.string()
    if strings::has_suffix(s, "\n\n") {
        s = s[..<s.length() - 1]
    }
    return s
}

export function (b: &Document).print_html(buf: &bytes::Buffer) {
    for c in b.blocks {
        c.print_html(buf)
    }
}

function (b: &Document).print_markdown(mutable buf: &bytes::Buffer, s: MdState) {
    print_markdown_blocks(b.blocks, buf, s)
    let mutable keys: [string] = nil
    for k in b.links.keys() {
        keys = keys.appending(k)
    }
    slices::sort(keys)
    for k in keys {
        let l = b.links[k]
        fmt::fprintf(buf, "[%s]: %s", k, l.url)
        print_link_title_markdown(buf, l.title, l.title_char)
        buf.write_byte('\n')
    }
}

function print_markdown_blocks(bs: [Block], mutable buf: &bytes::Buffer, mutable s: MdState) {
    let mutable prev_end = 0
    for b in bs {
        if prev_end > 0 {
            {
                let mutable i = prev_end + 1
                while i < b.pos().start_line {
                    buf.write_string(trim_right_space_tab(s.prefix))
                    buf.write_byte('\n')
                    i += 1
                }
            }
        }
        b.print_markdown(buf, s)
        prev_end = b.pos().end_line
        s.prefix1 = ""
    }
}

let block_type = reflect::type_of(&Block::zero()).elem()

let blocks_type = reflect::type_of(&([Block])::zero()).elem()

let inlines_type = reflect::type_of(&([Inline])::zero()).elem()

function printb(buf: &bytes::Buffer, b: Block, mutable prefix: string) {
    fmt::fprintf(buf, "(%T", b)
    let mutable v = reflect::value_of(b)
    v = reflect::indirect(v)
    if v.kind() != reflect::STRUCT {
        fmt::fprintf(buf, " %v", b)
    }
    let t = v.type()
    {
        let mutable i = 0
        while i < t.num_field() {
            let tf = t.field(i)
            if not tf.is_exported() {
                i += 1
                continue
            }
            if tf.type == inlines_type {
                printis(buf, assert_as<[Inline]>(v.field(i).interface()))
            } else if tf.type.kind() == reflect::SLICE and tf.type.elem().kind() == reflect::STRING {
                fmt::fprintf(buf, " %s:%q", tf.name, v.field(i))
            } else if tf.type != blocks_type and not tf.type.implements(block_type) and tf.type.kind() != reflect::SLICE {
                fmt::fprintf(buf, " %s:%v", tf.name, v.field(i))
            }
            i += 1
        }
    }
    prefix += "\t"
    {
        let mutable i = 0
        while i < t.num_field() {
            let tf = t.field(i)
            if not tf.is_exported() {
                i += 1
                continue
            }
            if tf.type.implements(block_type) {
                fmt::fprintf(buf, "\n%s", prefix)
                printb(buf, assert_as<Block>(v.field(i).interface()), prefix)
            } else if tf.type == blocks_type {
                let vf = v.field(i)
                {
                    let mutable i = 0
                    while i < vf.len() {
                        fmt::fprintf(buf, "\n%s", prefix)
                        printb(buf, assert_as<Block>(vf.index(i).interface()), prefix)
                        i += 1
                    }
                }
            } else if tf.type.kind() == reflect::SLICE and tf.type != inlines_type and tf.type.elem().kind() != reflect::STRING {
                fmt::fprintf(buf, "\n%s%s:", prefix, t.field(i).name)
                printslice(buf, v.field(i), prefix)
            }
            i += 1
        }
    }
    fmt::fprintf(buf, ")")
}

function printslice(buf: &bytes::Buffer, v: reflect::Value, prefix: string) {
    if v.type().elem().kind() == reflect::SLICE {
        {
            let mutable i = 0
            while i < v.len() {
                fmt::fprintf(buf, "\n%s#%d:", prefix, i)
                printslice(buf, v.index(i), prefix + "\t")
                i += 1
            }
        }
        return
    }
    {
        let mutable i = 0
        while i < v.len() {
            fmt::fprintf(buf, " ")
            printb(buf, assert_as<Block>(v.index(i).interface()), prefix + "\t")
            i += 1
        }
    }
}

function printi(mutable buf: &bytes::Buffer, in: Inline) {
    fmt::fprintf(buf, "%T(", in)
    let v = reflect::value_of(in).elem()
    let text = v.field_by_name("Text")
    if text.is_valid() {
        fmt::fprintf(buf, "%q", text)
    }
    let inner = v.field_by_name("Inner")
    if inner.is_valid() {
        printis(buf, assert_as<[Inline]>(inner.interface()))
    }
    buf.write_string(")")
}

function printis(mutable buf: &bytes::Buffer, ins: [Inline]) {
    for in in ins {
        buf.write_byte(' ')
        printi(buf, in)
    }
}

function dump(b: Block) -> string {
    let mutable buf = bytes::Buffer {}
    printb(&buf, b, "")
    return buf.string()
}
