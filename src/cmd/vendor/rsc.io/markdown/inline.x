// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/rsc.io/markdown/inline.go
module markdown

import bytes
import fmt
import strings
import unicode
import unicode.utf8

export interface Inline {
    function print_html(_: &bytes::Buffer)
    function print_text(_: &bytes::Buffer)
    private function print_markdown(_: &bytes::Buffer)
}

export struct Plain {
    export text: string,
}

export function (&Plain).inline() {
}

export function (x: &Plain).print_html(buf: &bytes::Buffer) {
    html_escaper.write_string(buf, x.text)
}

function (x: &Plain).print_markdown(mutable buf: &bytes::Buffer) {
    buf.write_string(x.text)
}

export function (x: &Plain).print_text(buf: &bytes::Buffer) {
    html_escaper.write_string(buf, x.text)
}

struct OpenPlain {
    export plain: Plain,
    i: integer,
}

export function (self_recv: &OpenPlain).inline() {
    self_recv.plain.inline()
}

export function (self_recv: &OpenPlain).print_html(buf: &bytes::Buffer) {
    self_recv.plain.print_html(buf)
}

export function (self_recv: &OpenPlain).print_text(buf: &bytes::Buffer) {
    self_recv.plain.print_text(buf)
}

function (self_recv: &OpenPlain).print_markdown(buf: &bytes::Buffer) {
    self_recv.plain.print_markdown(buf)
}

struct EmphPlain {
    export plain: Plain,
    can_open: boolean,
    can_close: boolean,
    i: integer,
    n: integer,
}

export function (self_recv: &EmphPlain).inline() {
    self_recv.plain.inline()
}

export function (self_recv: &EmphPlain).print_html(buf: &bytes::Buffer) {
    self_recv.plain.print_html(buf)
}

export function (self_recv: &EmphPlain).print_text(buf: &bytes::Buffer) {
    self_recv.plain.print_text(buf)
}

function (self_recv: &EmphPlain).print_markdown(buf: &bytes::Buffer) {
    self_recv.plain.print_markdown(buf)
}

export struct Escaped {
    export plain: Plain,
}

export function (self_recv: &Escaped).inline() {
    self_recv.plain.inline()
}

export function (self_recv: &Escaped).print_html(buf: &bytes::Buffer) {
    self_recv.plain.print_html(buf)
}

export function (self_recv: &Escaped).print_text(buf: &bytes::Buffer) {
    self_recv.plain.print_text(buf)
}

function (mutable x: &Escaped).print_markdown(mutable buf: &bytes::Buffer) {
    buf.write_byte('\\')
    x.plain.print_markdown(buf)
}

export struct Code {
    export text: string,
}

export function (&Code).inline() {
}

export function (x: &Code).print_html(buf: &bytes::Buffer) {
    fmt::fprintf(buf, "<code>%s</code>", html_escaper.replace(x.text))
}

function (x: &Code).print_markdown(mutable buf: &bytes::Buffer) {
    if x.text.length() == 0 {
        return
    }
    let ticks = strings::repeat("`", longest_sequence(x.text, '`') + 1)
    buf.write_string(ticks)
    if x.text[0] == '`' {
        buf.write_byte(' ')
    }
    buf.write_string(x.text)
    if x.text[x.text.length() - 1] == '`' {
        buf.write_byte(' ')
    }
    buf.write_string(ticks)
}

// longest_sequence returns the length of the longest sequence of consecutive bytes b in s.
function longest_sequence(s: string, b: byte) -> integer {
    let mutable max = 0
    let mutable cur = 0
    for (i, _) in s {
        if s[i] == b {
            cur += 1
        } else {
            if cur > max {
                max = cur
            }
            cur = 0
        }
    }
    if cur > max {
        max = cur
    }
    return max
}

export function (x: &Code).print_text(buf: &bytes::Buffer) {
    html_escaper.write_string(buf, x.text)
}

export struct Strong {
    export marker: string,
    export inner: [Inline],
}

export function (x: &Strong).inline() {
}

export function (x: &Strong).print_html(mutable buf: &bytes::Buffer) {
    buf.write_string("<strong>")
    for c in x.inner {
        c.print_html(buf)
    }
    buf.write_string("</strong>")
}

function (x: &Strong).print_markdown(mutable buf: &bytes::Buffer) {
    buf.write_string(x.marker)
    for c in x.inner {
        c.print_markdown(buf)
    }
    buf.write_string(x.marker)
}

export function (x: &Strong).print_text(buf: &bytes::Buffer) {
    for c in x.inner {
        c.print_text(buf)
    }
}

export struct Del {
    export marker: string,
    export inner: [Inline],
}

export function (x: &Del).inline() {
}

export function (x: &Del).print_html(mutable buf: &bytes::Buffer) {
    buf.write_string("<del>")
    for c in x.inner {
        c.print_html(buf)
    }
    buf.write_string("</del>")
}

function (x: &Del).print_markdown(mutable buf: &bytes::Buffer) {
    buf.write_string(x.marker)
    for c in x.inner {
        c.print_markdown(buf)
    }
    buf.write_string(x.marker)
}

export function (x: &Del).print_text(buf: &bytes::Buffer) {
    for c in x.inner {
        c.print_text(buf)
    }
}

export struct Emph {
    export marker: string,
    export inner: [Inline],
}

export function (&Emph).inline() {
}

export function (x: &Emph).print_html(mutable buf: &bytes::Buffer) {
    buf.write_string("<em>")
    for c in x.inner {
        c.print_html(buf)
    }
    buf.write_string("</em>")
}

function (x: &Emph).print_markdown(mutable buf: &bytes::Buffer) {
    buf.write_string(x.marker)
    for c in x.inner {
        c.print_markdown(buf)
    }
    buf.write_string(x.marker)
}

export function (x: &Emph).print_text(buf: &bytes::Buffer) {
    for c in x.inner {
        c.print_text(buf)
    }
}

function (mutable p: &ParseState).emit(i: integer) {
    if p.emitted < i {
        p.list = p.list.appending(&Plain { text: p.s[p.emitted..<i] })
        p.emitted = i
    }
}

function (mutable p: &ParseState).skip(i: integer) {
    p.emitted = i
}

function (mutable p: &ParseState).inline(mutable s: string) -> [Inline] {
    s = trim_space_tab(s)
    p.s = s
    p.list = nil
    p.emitted = 0
    let mutable opens: [integer] = nil
    let mutable last_link_open: integer = 0
    let mutable backticks = false
    let mutable i = 0
    while i < s.length() {
        let mutable parser: (&ParseState, string, integer) -> (Inline, integer, integer, boolean) = nil
        when s[i] is {
            '\\' => {
                parser = parse_escape
            }
            '`' => {
                if not backticks {
                    backticks = true
                    p.backticks.reset()
                }
                parser = p.backticks.parse_code_span
            }
            '<' => {
                parser = parse_auto_link_or_html
            }
            '[' => {
                parser = parse_link_open
            }
            '!' => {
                parser = parse_image_open
            }
            '_' | '*' => {
                parser = parse_emph
            }
            '.' => {
                if p.parser.smart_dot {
                    parser = parse_dot
                }
            }
            '-' => {
                if p.parser.smart_dash {
                    parser = parse_dash
                }
            }
            '"' | '\'' => {
                if p.parser.smart_quote {
                    parser = parse_emph
                }
            }
            '~' => {
                if p.parser.strikethrough {
                    parser = parse_emph
                }
            }
            '\n' => {
                parser = parse_break
            }
            '&' => {
                parser = parse_html_entity
            }
            ':' => {
                if p.parser.emoji {
                    parser = parse_emoji
                }
            }
        }
        if parser != nil {
            {
                let (x, start, end, ok) = parser(p, s, i)
                if ok {
                    p.emit(start)
                    {
                        let (_, ok) = try_as<&OpenPlain>(x)
                        if ok {
                            opens = opens.appending(p.list.length())
                        }
                    }
                    p.list = p.list.appending(x)
                    i = end
                    p.skip(i)
                    continue
                }
            }
        }
        if s[i] == ']' and opens.length() > 0 {
            let oi = opens[opens.length() - 1]
            let open = assert_as<&OpenPlain>(p.list[oi])
            opens = opens[..<opens.length() - 1]
            if open.plain.text[0] == '!' or last_link_open <= open.i {
                {
                    let (mutable x, end, ok) = p.parse_link_close(s, i, open)
                    if ok {
                        p.corner = p.corner or x.corner or link_corner(x.url)
                        p.emit(i)
                        x.inner = p.emph(nil, p.list[oi + 1..])
                        if open.plain.text[0] == '!' {
                            p.list[oi] = x as &Image
                        } else {
                            p.list[oi] = x
                        }
                        p.list = p.list[..<oi + 1]
                        p.skip(end)
                        i = end
                        if open.plain.text[0] == '[' {
                            last_link_open = open.i
                        }
                        continue
                    }
                }
            }
        }
        i += 1
    }
    p.emit(s.length())
    p.list = p.emph(p.list[..<0], p.list)
    p.list = p.merge_plain(p.list)
    p.list = p.auto_link_text(p.list)
    return p.list
}

function (ps: &ParseState).emph(mutable dst: [Inline], src: [Inline]) -> [Inline] {
    const CHARS = "_*~\"'"
    let mutable stack: [[&EmphPlain]; CHARS.length()] = ([[&EmphPlain]; 5])::zero()
    let stack_of = function(c: byte) -> integer {
        return strings::index_byte(CHARS, c)
    }
    let trim_stack = function() {
        for i in 0..<stack.length() {
            let mutable stk = &stack[i]
            while (*stk).length() > 0 and (*stk)[(*stk).length() - 1].i >= dst.length() {
                *stk = (*stk)[..<(*stk).length() - 1]
            }
        }
    }
    label 'src:
    let mutable i = 0
    while i < src.length() {
        {
            let (mutable open, ok) = try_as<&OpenPlain>(src[i])
            if ok {
                dst = dst.appending(&open.plain)
                i += 1
                continue
            }
        }
        let (mutable p, ok) = try_as<&EmphPlain>(src[i])
        if not ok {
            dst = dst.appending(src[i])
            i += 1
            continue
        }
        if p.can_close {
            let mutable stk = &stack[stack_of(p.plain.text[0])]
            label 'loop:
            while p.plain.text != "" {
                {
                    let mutable i = (*stk).length() - 1
                    while i >= 0 {
                        let mutable start = (*stk)[i]
                        if (p.plain.text[0] == '*' or p.plain.text[0] == '_') and ((p.can_open and p.can_close) or (start.can_open and start.can_close)) and (p.n + start.n) % 3 == 0 and (p.n % 3 != 0 or start.n % 3 != 0) {
                            i -= 1
                            continue
                        }
                        if p.plain.text[0] == '~' and p.plain.text.length() != start.plain.text.length() {
                            i -= 1
                            continue
                        }
                        if p.plain.text[0] == '"' {
                            (assert_as<&EmphPlain>(dst[start.i])).plain.text = "“"
                            p.plain.text = "”"
                            dst = dst.appending(p)
                            *stk = (*stk)[..<i]
                            i += 1
                            continue 'src
                        }
                        if p.plain.text[0] == '\'' {
                            (assert_as<&EmphPlain>(dst[start.i])).plain.text = "‘"
                            p.plain.text = "’"
                            dst = dst.appending(p)
                            *stk = (*stk)[..<i]
                            i += 1
                            continue 'src
                        }
                        let mutable d: integer = 0
                        if p.plain.text.length() >= 2 and start.plain.text.length() >= 2 {
                            d = 2
                        } else {
                            d = 1
                        }
                        let del = p.plain.text[0] == '~'
                        let x = &Emph { marker: p.plain.text[..<d], inner: (nil as [Inline]).extend(dst[start.i + 1..]) }
                        start.plain.text = start.plain.text[..<start.plain.text.length() - d]
                        p.plain.text = p.plain.text[d..]
                        if start.plain.text == "" {
                            dst = dst[..<start.i]
                        } else {
                            dst = dst[..<start.i + 1]
                        }
                        trim_stack()
                        if del {
                            dst = dst.appending(x as &Del)
                        } else if d == 2 {
                            dst = dst.appending(x as &Strong)
                        } else {
                            dst = dst.appending(x)
                        }
                        continue 'loop
                        i -= 1
                    }
                }
                break
            }
        }
        if p.plain.text != "" {
            let mutable stk = &stack[stack_of(p.plain.text[0])]
            if p.plain.text == "'" {
                p.plain.text = "’"
            }
            if p.plain.text == "\"" {
                if p.can_close {
                    p.plain.text = "”"
                } else {
                    p.plain.text = "“"
                }
            }
            if p.can_open {
                p.i = dst.length()
                dst = dst.appending(p)
                *stk = (*stk).appending(p)
            } else {
                dst = dst.appending(&p.plain)
            }
        }
        i += 1
    }
    return dst
}

function md_unescape(s: string) -> string {
    if not strings::contains(s, "\\") and not strings::contains(s, "&") {
        return s
    }
    return md_unescaper.replace(s)
}

let mutable md_unescaper = function() -> &strings::Replacer {
    let mutable list = [
        "\\!", "!", "\\\"", "\"", "\\#", "#", "\\$", "$", "\\%", "%", "\\&", "&", "\\'", "'",
        "\\(", "(", "\\)", ")", "\\*", "*", "\\+", "+", "\\,", ",", "\\-", "-", "\\.", ".", "\\/",
        "/", "\\:", ":", "\\;", ";", "\\<", "<", "\\=", "=", "\\>", ">", "\\?", "?", "\\@", "@",
        "\\[", "[", "\\\\", "\\", "\\]", "]", "\\^", "^", "\\_", "_", "\\`", "`", "\\{", "{",
        "\\|", "|", "\\}", "}", "\\~", "~"
    ]
    for (name, repl) in html_entity {
        list = list.appending_all([name, repl])
    }
    return strings::new_replacer(list...)
}()

function is_punct(c: byte) -> boolean {
    return ('!' <= c and c <= '/') or (':' <= c and c <= '@') or ('[' <= c and c <= '`') or ('{' <= c and c <= '~')
}

function parse_escape(mutable p: &ParseState, s: string, i: integer) -> (Inline, integer, integer, boolean) {
    if i + 1 < s.length() {
        let c = s[i + 1]
        if is_punct(c) {
            return (&Escaped { plain: Plain { text: s[i + 1..<i + 2] } }, i, i + 2, true)
        }
        if c == '\n' {
            if i > 0 and s[i - 1] == '\\' {
                p.corner = true
            }
            let mutable end = i + 2
            while end < s.length() and (s[end] == ' ' or s[end] == '\t') {
                end += 1
            }
            return (&HardBreak {}, i, end, true)
        }
    }
    return (nil, 0, 0, false)
}

function parse_dot(p: &ParseState, s: string, i: integer) -> (Inline, integer, integer, boolean) {
    if i + 2 < s.length() and s[i + 1] == '.' and s[i + 2] == '.' {
        return (&Plain { text: "…" }, i, i + 3, true)
    }
    return (nil, 0, 0, false)
}

function parse_dash(p: &ParseState, s: string, i: integer) -> (Inline, integer, integer, boolean) {
    if i + 1 >= s.length() or s[i + 1] != '-' {
        return (nil, 0, 0, false)
    }
    let mutable n = 2
    while i + n < s.length() and s[i + n] == '-' {
        n += 1
    }
    let mutable em = 0
    let mutable en = 0
    when {
        n % 3 == 0 => {
            em = n / 3
        }
        n % 2 == 0 => {
            en = n / 2
        }
        n % 3 == 2 => {
            em = (n - 2) / 3
            en = 1
        }
        n % 3 == 1 => {
            em = (n - 4) / 3
            en = 2
        }
    }
    return (&Plain { text: strings::repeat("—", em) + strings::repeat("–", en) }, i, i + n, true)
}

// Inline code span markers must fit on punched cards, to match cmark-gfm.
const MAX_BACKTICKS = 80

struct BacktickParser {
    last: [integer; MAX_BACKTICKS],
    scanned: boolean,
}

function (mutable b: &BacktickParser).reset() {
    *b = BacktickParser {}
}

function (mutable b: &BacktickParser).parse_code_span(p: &ParseState, s: string, i: integer) -> (Inline, integer, integer, boolean) {
    let start = i
    let mutable n = 1
    while i + n < s.length() and s[i + n] == '`' {
        n += 1
    }
    if n > b.last.length() or (b.scanned and b.last[n - 1] < i + n) {
        jump 'no_match
    }
    {
        let mutable end = i + n
        while end < s.length() {
            if s[end] != '`' {
                end += 1
                continue
            }
            let estart = end
            while end < s.length() and s[end] == '`' {
                end += 1
            }
            let m = end - estart
            if not b.scanned and m < b.last.length() {
                b.last[m - 1] = estart
            }
            if m == n {
                let mutable text = s[i + n..<estart]
                text = strings::replace_all(text, "\n", " ")
                if text.length() >= 2 and text[0] == ' ' and text[text.length() - 1] == ' ' and trim_space(text) != "" {
                    text = text[1..<text.length() - 1]
                }
                return (&Code { text: text }, start, end, true)
            }
        }
    }
    b.scanned = true
    label 'no_match:
    return (&Plain { text: s[i..<i + n] }, start, i + n, true)
}

function parse_auto_link_or_html(p: &ParseState, s: string, i: integer) -> (Inline, integer, integer, boolean) {
    {
        let (x, end, ok) = parse_auto_link_uri(s, i)
        if ok {
            return (x, i, end, true)
        }
    }
    {
        let (x, end, ok) = parse_auto_link_email(s, i)
        if ok {
            return (x, i, end, true)
        }
    }
    {
        let (x, end, ok) = parse_html_tag(p, s, i)
        if ok {
            return (x, i, end, true)
        }
    }
    return (nil, 0, 0, false)
}

function is_letter(c: byte) -> boolean {
    return ('A' <= c and c <= 'Z') or ('a' <= c and c <= 'z')
}

function is_ldh(c: byte) -> boolean {
    return is_letter_digit(c) or c == '-'
}

function is_letter_digit(c: byte) -> boolean {
    return ('A' <= c and c <= 'Z') or ('a' <= c and c <= 'z') or ('0' <= c and c <= '9')
}

function parse_link_open(_: &ParseState, s: string, i: integer) -> (Inline, integer, integer, boolean) {
    return (&OpenPlain { plain: Plain { text: s[i..<i + 1] }, i: i + 1 }, i, i + 1, true)
}

function parse_image_open(_: &ParseState, s: string, i: integer) -> (Inline, integer, integer, boolean) {
    if i + 1 < s.length() and s[i + 1] == '[' {
        return (&OpenPlain { plain: Plain { text: s[i..<i + 2] }, i: i + 2 }, i, i + 2, true)
    }
    return (nil, 0, 0, false)
}

function parse_emph(mutable p: &ParseState, s: string, i: integer) -> (Inline, integer, integer, boolean) {
    let c = s[i]
    let mutable j = i + 1
    if c == '*' or c == '~' or c == '_' {
        while j < s.length() and s[j] == c {
            j += 1
        }
    }
    if c == '~' and j - i != 2 {
        p.corner = true
    }
    if c == '~' and j - i > 2 {
        return (&Plain { text: s[i..<j] }, i, j, true)
    }
    let mutable before: character = '\0'
    let mutable after: character = '\0'
    if i == 0 {
        before = ' '
    } else {
        (before, _) = utf8::decode_last_rune_in_string(s[..<i])
    }
    if j >= s.length() {
        after = ' '
    } else {
        (after, _) = utf8::decode_rune_in_string(s[j..])
    }
    let left_flank = not is_unicode_space(after) and (not is_unicode_punct(after) or is_unicode_space(before) or is_unicode_punct(before))
    let right_flank = not is_unicode_space(before) and (not is_unicode_punct(before) or is_unicode_space(after) or is_unicode_punct(after))
    let mutable can_open: boolean = false
    let mutable can_close: boolean = false
    when c is {
        '\'' | '"' => {
            can_open = left_flank and not right_flank and before != ']' and before != ')'
            can_close = right_flank
        }
        '*' | '~' => {
            can_open = left_flank
            can_close = right_flank
        }
        '_' => {
            can_open = left_flank and (not right_flank or is_unicode_punct(before))
            can_close = right_flank and (not left_flank or is_unicode_punct(after))
        }
    }
    return (&EmphPlain { plain: Plain { text: s[i..<j] }, can_open: can_open, can_close: can_close, n: j - i }, i, j, true)
}

function is_unicode_space(r: character) -> boolean {
    if r < 0x80 {
        return r == ' ' or r == '\t' or r == '\f' or r == '\n'
    }
    return unicode::in(r, unicode::zs)
}

function is_unicode_punct(r: character) -> boolean {
    if r < 0x80 {
        return is_punct(r as byte)
    }
    return unicode::in(r, unicode::punct)
}

function (p: &ParseState).parse_link_close(s: string, i: integer, open: &OpenPlain) -> (&Link, integer, boolean) {
    if i + 1 < s.length() {
        when s[i + 1] is {
            '(' => {
                let mutable i = skip_space(s, i + 2)
                let mutable dest: string = ""
                let mutable title: string = ""
                let mutable title_char: byte = 0
                let mutable corner: boolean = false
                if i < s.length() and s[i] != ')' {
                    let mutable ok: boolean = false
                    (dest, i, ok) = parse_link_dest(s, i)
                    if not ok {
                        break
                    }
                    i = skip_space(s, i)
                    if i < s.length() and s[i] != ')' {
                        (title, title_char, i, ok) = parse_link_title(s, i)
                        if title == "" {
                            corner = true
                        }
                        if not ok {
                            break
                        }
                        i = skip_space(s, i)
                    }
                }
                if i < s.length() and s[i] == ')' {
                    return (&Link { url: dest, title: title, title_char: title_char, corner: corner }, i + 1, true)
                }
            }
            '[' => {
                let (label, i, ok) = parse_link_label(p, s, i + 1)
                if not ok {
                    break
                }
                {
                    let (link, ok) = p.links[normalize_label(label)]
                    if ok {
                        return (&Link { url: link.url, title: link.title, corner: link.corner }, i, true)
                    }
                }
                return (nil, 0, false)
            }
        }
    }
    let mutable end = i + 1
    if strings::has_prefix(s[end..], "[]") {
        end += 2
    }
    {
        let (link, ok) = p.links[normalize_label(s[open.i..<i])]
        if ok {
            return (&Link { url: link.url, title: link.title, corner: link.corner }, end, true)
        }
    }
    return (nil, 0, false)
}

function skip_space(s: string, mutable i: integer) -> integer {
    while i < s.length() and (s[i] == ' ' or s[i] == '\t' or s[i] == '\n') {
        i += 1
    }
    return i
}

function link_corner(url: string) -> boolean {
    {
        let mutable i = 0
        while i < url.length() {
            if url[i] == '%' {
                if i + 2 >= url.length() or not is_hex_digit(url[i + 1]) or not is_hex_digit(url[i + 2]) {
                    return true
                }
            }
            i += 1
        }
    }
    return false
}

function (p: &ParseState).merge_plain(list: [Inline]) -> [Inline] {
    let mutable out = list[..<0]
    let mutable start = 0
    {
        let mutable i = 0
        loop {
            if i < list.length() and to_plain(list[i]) != nil {
                i += 1
                continue
            }
            if start < i {
                out = out.appending(merge_plain1(list[start..<i]))
            }
            if i >= list.length() {
                break
            }
            out = out.appending(list[i])
            start = i + 1
            i += 1
        }
    }
    return out
}

function to_plain(x: Inline) -> &Plain {
    when x is {
        &Plain as x => {
            return x
        }
        &EmphPlain as x => {
            return &x.plain
        }
        &OpenPlain as x => {
            return &x.plain
        }
    }
    return nil
}

function merge_plain1(list: [Inline]) -> &Plain {
    if list.length() == 1 {
        return to_plain(list[0])
    }
    let mutable all: [string] = nil
    for pl in list {
        all = all.appending(to_plain(pl).text)
    }
    return &Plain { text: strings::join(all, "") }
}

function parse_emoji(p: &ParseState, s: string, i: integer) -> (Inline, integer, integer, boolean) {
    {
        let mutable j = i + 1
        loop {
            if j >= s.length() or j - i > 2 + MAX_EMOJI_LEN {
                break
            }
            if s[j] == ':' {
                let name = s[i + 1..<j]
                {
                    let (utf, ok) = emoji[name]
                    if ok {
                        return (&Emoji { name: s[i..<j + 1], text: utf }, i, j + 1, true)
                    }
                }
                break
            }
            j += 1
        }
    }
    return (nil, 0, 0, false)
}

export struct Emoji {
    export name: string,
    export text: string,
}

export function (&Emoji).inline() {
}

export function (x: &Emoji).print_html(buf: &bytes::Buffer) {
    html_escaper.write_string(buf, x.text)
}

function (x: &Emoji).print_markdown(mutable buf: &bytes::Buffer) {
    buf.write_string(x.text)
}

export function (x: &Emoji).print_text(buf: &bytes::Buffer) {
    html_escaper.write_string(buf, x.text)
}
