// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package printer implements printing of AST nodes.

// Translated from go1.27.5 src/go/printer/printer.go
module printer

import fmt
import go.ast
import go.build.constraint
import go.token
import io
import os
import strings
import sync
import text.tabwriter
import unicode

const MAX_NEWLINES = 2

const DEBUG = false

const INFINITY = 1 << 30

type WhiteSpace = byte

const IGNORE = 0 as WhiteSpace

const BLANK = ' ' as WhiteSpace

const VTAB = '\v' as WhiteSpace

const NEWLINE = '\n' as WhiteSpace

const FORMFEED = '\f' as WhiteSpace

const INDENT = '>' as WhiteSpace

const UNINDENT = '<' as WhiteSpace

// A pmode value represents the current printer mode.
type Pmode = integer

const NO_EXTRA_BLANK: Pmode = 1

const NO_EXTRA_LINEBREAK: Pmode = 2

struct CommentInfo {
    cindex: integer,
    comment: &ast::CommentGroup,
    comment_offset: integer,
    comment_newline: boolean,
}

struct Printer {
    export config: Config,
    fset: &token::FileSet,
    output: [byte],
    indent: integer,
    level: integer,
    mode: Pmode,
    end_alignment: boolean,
    implied_semi: boolean,
    last_tok: token::Token,
    prev_open: token::Token,
    wsbuf: [WhiteSpace],
    go_build: [integer],
    plus_build: [integer],
    pos: token::Position,
    out: token::Position,
    last: token::Position,
    line_ptr: &integer,
    source_pos_err: Error,
    comments: [&ast::CommentGroup],
    use_node_comments: boolean,
    comment_info: CommentInfo,
    node_sizes: {ast::Node: integer},
    cached_pos: token::Pos,
    cached_line: integer,
}

export function (self_recv: &Printer).fprint(output: io::Writer, fset: &token::FileSet, node: any) -> Error {
    return self_recv.config.fprint(output, fset, node)
}

function (self_recv: &Printer).fprint_inner(output: io::Writer, fset: &token::FileSet, node: any, node_sizes: {ast::Node: integer}) -> Error {
    return self_recv.config.fprint_inner(output, fset, node, node_sizes)
}

function (p: &Printer).internal_error(msg: [any]...) {
    if DEBUG {
        fmt::print(p.pos.string() + ": ")
        fmt::println(msg...)
        panic("go/printer")
    }
}

// Printer.comments_have_newline reports whether a list of comments belonging to
// an *ast.CommentGroup contains newlines. Because the position information
// may only be partially correct, we also have to read the comment text.
function (mutable p: &Printer).comments_have_newline(mutable list: [&ast::Comment]) -> boolean {
    let line = p.line_for(list[0].pos())
    for (i, c) in list {
        if i > 0 and p.line_for(list[i].pos()) != line {
            return true
        }
        {
            let t = c.text
            if t.length() >= 2 and (t[1] == '/' or strings::contains(t, "\n")) {
                return true
            }
        }
    }
    _ = line
    return false
}

function (mutable p: &Printer).next_comment() {
    while p.comment_info.cindex < p.comments.length() {
        let c = p.comments[p.comment_info.cindex]
        p.comment_info.cindex += 1
        {
            let mutable list = c.list
            if list.length() > 0 {
                p.comment_info.comment = c
                p.comment_info.comment_offset = p.pos_for(list[0].pos()).offset
                p.comment_info.comment_newline = p.comments_have_newline(list)
                return
            }
        }
    }
    p.comment_info.comment_offset = INFINITY
}

// Printer.comment_before reports whether the current comment group occurs
// before the next position in the source code and printing it does
// not introduce implicit semicolons.
function (p: &Printer).comment_before(next: token::Position) -> boolean {
    return p.comment_info.comment_offset < next.offset and (not p.implied_semi or not p.comment_info.comment_newline)
}

// Printer.comment_size_before returns the estimated size of the
// comments on the same line before the next position.
function (mutable p: &Printer).comment_size_before(next: token::Position) -> integer {
    defer function(info: CommentInfo) {
        p.comment_info = info
    }(p.comment_info)
    let mutable size = 0
    while p.comment_before(next) {
        for c in p.comment_info.comment.list {
            size += c.text.length()
        }
        p.next_comment()
    }
    return size
}

// Printer.record_line records the output line number for the next non-whitespace
// token in *linePtr. It is used to compute an accurate line number for a
// formatted construct, independent of pending (not yet emitted) whitespace
// or comments.
function (mutable p: &Printer).record_line(line_ptr: &integer) {
    p.line_ptr = line_ptr
}

// Printer.lines_from returns the number of output lines between the current
// output line and the line argument, ignoring any pending (not yet
// emitted) whitespace or comments. It is used to compute an accurate
// size (in number of lines) for a formatted construct.
function (p: &Printer).lines_from(line: integer) -> integer {
    return p.out.line - line
}

function (mutable p: &Printer).pos_for(pos: token::Pos) -> token::Position {
    return p.fset.position_for(pos, false)
}

function (mutable p: &Printer).line_for(pos: token::Pos) -> integer {
    if pos != p.cached_pos {
        p.cached_pos = pos
        p.cached_line = p.fset.position_for(pos, false).line
    }
    return p.cached_line
}

// Printer.write_line_directive writes a //line directive if necessary.
function (mutable p: &Printer).write_line_directive(mutable pos: token::Position) {
    if pos.is_valid() and (p.out.line != pos.line or p.out.filename != pos.filename) {
        if strings::contains_any(pos.filename, "\r\n") {
            if p.source_pos_err == nil {
                p.source_pos_err = fmt::errorf("go/printer: source filename contains unexpected newline character: %q", pos.filename)
            }
            return
        }
        p.output = p.output.appending(tabwriter::ESCAPE)
        p.output = p.output.extend(fmt::sprintf("//line %s:%d\n", pos.filename, pos.line))
        p.output = p.output.appending(tabwriter::ESCAPE)
        p.out.filename = pos.filename
        p.out.line = pos.line
    }
}

// Printer.write_indent writes indentation.
function (mutable p: &Printer).write_indent() {
    let n = p.config.indent + p.indent
    {
        let mutable i = 0
        while i < n {
            p.output = p.output.appending('\t')
            i += 1
        }
    }
    p.pos.offset += n
    p.pos.column += n
    p.out.column += n
}

// Printer.write_byte writes ch n times to p.output and updates p.pos.
// Only used to write formatting (white space) characters.
function (mutable p: &Printer).write_byte(mutable ch: byte, n: integer) {
    if p.end_alignment {
        when ch is {
            '\t' | '\v' => {
                ch = ' '
            }
            '\n' | '\f' => {
                ch = '\f'
                p.end_alignment = false
            }
        }
    }
    if p.out.column == 1 {
        p.write_indent()
    }
    {
        let mutable i = 0
        while i < n {
            p.output = p.output.appending(ch)
            i += 1
        }
    }
    p.pos.offset += n
    if ch == '\n' or ch == '\f' {
        p.pos.line += n
        p.out.line += n
        p.pos.column = 1
        p.out.column = 1
        return
    }
    p.pos.column += n
    p.out.column += n
}

// Printer.write_string writes the string s to p.output and updates p.pos, p.out,
// and p.last. If isLit is set, s is escaped w/ tabwriter.Escape characters
// to protect s from being interpreted by the tabwriter.
// Note: writeString is only used to write Go tokens, literals, and
// comments, all of which must be written literally. Thus, it is correct
// to always set isLit = true. However, setting it explicitly only when
// needed (i.e., when we don't know that s contains no tabs or line breaks)
// avoids processing extra escape characters and reduces run time of the
// printer benchmark by up to 10%.
function (mutable p: &Printer).write_string(mutable pos: token::Position, s: string, is_lit: boolean) {
    if p.out.column == 1 {
        if p.config.mode & SOURCE_POS != 0 {
            p.write_line_directive(pos)
        }
        p.write_indent()
    }
    if pos.is_valid() {
        p.pos = pos
    }
    if is_lit {
        p.output = p.output.appending(tabwriter::ESCAPE)
    }
    if DEBUG {
        p.output = p.output.extend(fmt::sprintf("/*%s*/", pos))
    }
    p.output = p.output.extend(s)
    let mutable nlines = 0
    let mutable li: integer = 0
    {
        let mutable i = 0
        while i < s.length() {
            {
                let ch = s[i]
                if ch == '\n' or ch == '\f' {
                    nlines += 1
                    li = i
                    p.end_alignment = true
                }
            }
            i += 1
        }
    }
    p.pos.offset += s.length()
    if nlines > 0 {
        p.pos.line += nlines
        p.out.line += nlines
        let c = s.length() - li
        p.pos.column = c
        p.out.column = c
    } else {
        p.pos.column += s.length()
        p.out.column += s.length()
    }
    if is_lit {
        p.output = p.output.appending(tabwriter::ESCAPE)
    }
    p.last = p.pos
}

// Printer.write_comment_prefix writes the whitespace before a comment.
// If there is any pending whitespace, it consumes as much of
// it as is likely to help position the comment nicely.
// pos is the comment position, next the position of the item
// after all pending comments, prev is the previous comment in
// a group of comments (or nil), and tok is the next token.
function (mutable p: &Printer).write_comment_prefix(mutable pos: token::Position, next: token::Position, prev: &ast::Comment, tok: token::Token) {
    if p.output.length() == 0 {
        return
    }
    if pos.is_valid() and pos.filename != p.last.filename {
        p.write_byte('\f', MAX_NEWLINES)
        return
    }
    if pos.line == p.last.line and (prev == nil or prev.text[1] != '/') {
        let mutable has_sep = false
        if prev == nil {
            let mutable j = 0
            for (i, ch) in p.wsbuf {
                when ch is {
                    BLANK => {
                        p.wsbuf[i] = IGNORE
                        continue
                    }
                    VTAB => {
                        has_sep = true
                        continue
                    }
                    INDENT => {
                        continue
                    }
                }
                j = i
                break
            }
            p.write_whitespace(j)
        }
        if not has_sep {
            let mutable sep = '\t' as byte
            if pos.line == next.line {
                sep = ' '
            }
            p.write_byte(sep, 1)
        }
    } else {
        let mutable dropped_linebreak = false
        let mutable j = 0
        for (i, ch) in p.wsbuf {
            when ch is {
                BLANK | VTAB => {
                    p.wsbuf[i] = IGNORE
                    continue
                }
                INDENT => {
                    continue
                }
                UNINDENT => {
                    if i + 1 < p.wsbuf.length() and p.wsbuf[i + 1] == UNINDENT {
                        continue
                    }
                    if tok != token::RBRACE and pos.column == next.column {
                        continue
                    }
                }
                NEWLINE | FORMFEED => {
                    p.wsbuf[i] = IGNORE
                    dropped_linebreak = prev == nil
                }
            }
            j = i
            break
        }
        p.write_whitespace(j)
        let mutable n = 0
        if pos.is_valid() and p.last.is_valid() {
            n = pos.line - p.last.line
            if n < 0 {
                n = 0
            }
        }
        if p.indent == 0 and dropped_linebreak {
            n += 1
        }
        if n == 0 and prev != nil and prev.text[1] == '/' {
            n = 1
        }
        if n > 0 {
            p.write_byte('\f', nlimit(n))
        }
    }
}

// Returns true if s contains only white space
// (only tabs and blanks can appear in the printer's context).
function is_blank(s: string) -> boolean {
    {
        let mutable i = 0
        while i < s.length() {
            if s[i] > ' ' {
                return false
            }
            i += 1
        }
    }
    return true
}

// common_prefix returns the common prefix of a and b.
function common_prefix(a: string, b: string) -> string {
    let mutable i = 0
    while i < a.length() and i < b.length() and a[i] == b[i] and (a[i] <= ' ' or a[i] == '*') {
        i += 1
    }
    return a[0..<i]
}

// trim_right returns s with trailing whitespace removed.
function trim_right(s: string) -> string {
    return strings::trim_right_func(s, unicode::is_space)
}

// strip_common_prefix removes a common prefix from /*-style comment lines (unless no
// comment line is indented, all but the first line have some form of space prefix).
// The prefix is computed using heuristics such that is likely that the comment
// contents are nicely laid out after re-printing each line using the printer's
// current indentation.
function strip_common_prefix(mutable lines: [string]) {
    if lines.length() <= 1 {
        return
    }
    let mutable prefix = ""
    let mutable prefix_set = false
    if lines.length() > 2 {
        for (i, line) in lines[1..<lines.length() - 1] {
            if is_blank(line) {
                lines[1 + i] = ""
            } else {
                if not prefix_set {
                    prefix = line
                    prefix_set = true
                }
                prefix = common_prefix(prefix, line)
            }
        }
    }
    if not prefix_set {
        let line = lines[lines.length() - 1]
        prefix = common_prefix(line, line)
    }
    let mutable line_of_stars = false
    {
        let (p, _, ok) = strings::cut(prefix, "*")
        if ok {
            prefix = strings::trim_suffix(p, " ")
            line_of_stars = true
        } else {
            let first = lines[0]
            if is_blank(first[2..]) {
                let mutable i = prefix.length()
                {
                    let mutable n = 0
                    while n < 3 and i > 0 and prefix[i - 1] == ' ' {
                        i -= 1
                        n += 1
                    }
                }
                if i == prefix.length() and i > 0 and prefix[i - 1] == '\t' {
                    i -= 1
                }
                prefix = prefix[0..<i]
            } else {
                let mutable suffix = ([byte])::with_length(first.length())
                let mutable n = 2
                while n < first.length() and first[n] <= ' ' {
                    suffix[n] = first[n]
                    n += 1
                }
                if n > 2 and suffix[2] == '\t' {
                    suffix = suffix[2..<n]
                } else {
                    (suffix[0], suffix[1]) = (' ', ' ')
                    suffix = suffix[0..<n]
                }
                prefix = strings::trim_suffix(prefix, suffix as string)
            }
        }
    }
    let last = lines[lines.length() - 1]
    let mutable closing = "*/"
    let (before, _, _) = strings::cut(last, closing)
    if is_blank(before) {
        if line_of_stars {
            closing = " */"
        }
        lines[lines.length() - 1] = prefix + closing
    } else {
        prefix = common_prefix(prefix, last)
    }
    for (i, line) in lines {
        if i > 0 and line != "" {
            lines[i] = line[prefix.length()..]
        }
    }
}

function (mutable p: &Printer).write_comment(mutable comment: &ast::Comment) {
    let text = comment.text
    let mutable pos = p.pos_for(comment.pos())
    const LINE_PREFIX = "//line "
    if strings::has_prefix(text, LINE_PREFIX) and (not pos.is_valid() or pos.column == 1) {
        defer function(indent: integer) {
            p.indent = indent
        }(p.indent)
        p.indent = 0
    }
    if text[1] == '/' {
        if constraint::is_go_build(text) {
            p.go_build = p.go_build.appending(p.output.length())
        } else if constraint::is_plus_build(text) {
            p.plus_build = p.plus_build.appending(p.output.length())
        }
        p.write_string(pos, trim_right(text), true)
        return
    }
    let mutable lines = strings::split(text, "\n")
    if pos.is_valid() and pos.column == 1 and p.indent > 0 {
        for (i, line) in lines[1..] {
            lines[1 + i] = "   " + line
        }
    }
    strip_common_prefix(lines)
    for (i, line) in lines {
        if i > 0 {
            p.write_byte('\f', 1)
            pos = p.pos
        }
        if line.length() > 0 {
            p.write_string(pos, trim_right(line), true)
        }
    }
}

// Printer.write_comment_suffix writes a line break after a comment if indicated
// and processes any leftover indentation information. If a line break
// is needed, the kind of break (newline vs formfeed) depends on the
// pending whitespace. The writeCommentSuffix result indicates if a
// newline was written or if a formfeed was dropped from the whitespace
// buffer.
function (mutable p: &Printer).write_comment_suffix(mutable needs_linebreak: boolean) -> (boolean, boolean) {
    let mutable wrote_newline: boolean = false
    let mutable dropped_ff: boolean = false
    for (i, ch) in p.wsbuf {
        when ch is {
            BLANK | VTAB => {
                p.wsbuf[i] = IGNORE
            }
            INDENT | UNINDENT => {
            }
            NEWLINE | FORMFEED => {
                if needs_linebreak {
                    needs_linebreak = false
                    wrote_newline = true
                } else {
                    if ch == FORMFEED {
                        dropped_ff = true
                    }
                    p.wsbuf[i] = IGNORE
                }
            }
        }
    }
    p.write_whitespace(p.wsbuf.length())
    if needs_linebreak {
        p.write_byte('\n', 1)
        wrote_newline = true
    }
    return (wrote_newline, dropped_ff)
}

// Printer.contains_linebreak reports whether the whitespace buffer contains any line breaks.
function (p: &Printer).contains_linebreak() -> boolean {
    for ch in p.wsbuf {
        if ch == NEWLINE or ch == FORMFEED {
            return true
        }
    }
    return false
}

// Printer.intersperse_comments consumes all comments that appear before the next token
// tok and prints it together with the buffered whitespace (i.e., the whitespace
// that needs to be written before the next token). A heuristic is used to mix
// the comments and whitespace. The intersperseComments result indicates if a
// newline was written or if a formfeed was dropped from the whitespace buffer.
function (mutable p: &Printer).intersperse_comments(next: token::Position, tok: token::Token) -> (boolean, boolean) {
    let wrote_newline: boolean = false
    let dropped_ff: boolean = false
    let mutable last: &ast::Comment = nil
    while p.comment_before(next) {
        let mutable list = p.comment_info.comment.list
        let mutable changed = false
        if tok != token::IDENT and p.last_tok != token::IMPORT and p.pos_for(p.comment_info.comment.pos()).column == 1 and p.pos_for(p.comment_info.comment.end() + 1) == next {
            list = format_doc_comment(list)
            changed = true
            if p.comment_info.comment.list.length() > 0 and list.length() == 0 {
                p.write_comment_prefix(p.pos_for(p.comment_info.comment.pos()), next, last, tok)
                p.pos = next
                p.last = next
                p.next_comment()
                return p.write_comment_suffix(false)
            }
        }
        for c in list {
            p.write_comment_prefix(p.pos_for(c.pos()), next, last, tok)
            p.write_comment(c)
            last = c
        }
        if p.comment_info.comment.list.length() > 0 and changed {
            last = p.comment_info.comment.list[p.comment_info.comment.list.length() - 1]
            p.pos = p.pos_for(last.end())
            p.last = p.pos
        }
        p.next_comment()
    }
    if last != nil {
        let mutable needs_linebreak = false
        if p.mode & NO_EXTRA_BLANK == 0 and last.text[1] == '*' and p.line_for(last.pos()) == next.line and tok != token::COMMA and (tok != token::RPAREN or p.prev_open == token::LPAREN) and (tok != token::RBRACK or p.prev_open == token::LBRACK) {
            if p.contains_linebreak() and p.mode & NO_EXTRA_LINEBREAK == 0 and p.level == 0 {
                needs_linebreak = true
            } else {
                p.write_byte(' ', 1)
            }
        }
        if last.text[1] == '/' or tok == token::EOF or (tok == token::RBRACE and p.mode & NO_EXTRA_LINEBREAK == 0) {
            needs_linebreak = true
        }
        return p.write_comment_suffix(needs_linebreak)
    }
    p.internal_error("intersperseComments called without pending comments")
    return (wrote_newline, dropped_ff)
}

// Printer.write_whitespace writes the first n whitespace entries.
function (mutable p: &Printer).write_whitespace(n: integer) {
    {
        let mutable i = 0
        while i < n {
            {
                let ch = p.wsbuf[i]
                when ch is {
                    IGNORE => {
                    }
                    INDENT => {
                        p.indent += 1
                    }
                    UNINDENT => {
                        p.indent -= 1
                        if p.indent < 0 {
                            p.internal_error("negative indentation:", p.indent)
                            p.indent = 0
                        }
                    }
                    NEWLINE | FORMFEED => {
                        if i + 1 < n and p.wsbuf[i + 1] == UNINDENT {
                            (p.wsbuf[i], p.wsbuf[i + 1]) = (UNINDENT, FORMFEED)
                            i -= 1
                            i += 1
                            continue
                        }
                        {
                            p.write_byte(ch as byte, 1)
                        }
                    }
                    _ => {
                        p.write_byte(ch as byte, 1)
                    }
                }
            }
            i += 1
        }
    }
    let l = p.wsbuf.copy_from(p.wsbuf[n..])
    p.wsbuf = p.wsbuf[..<l]
}

// nlimit limits n to maxNewlines.
function nlimit(n: integer) -> integer {
    return min(n, MAX_NEWLINES)
}

function may_combine(prev: token::Token, next: byte) -> boolean {
    let mutable b: boolean = false
    when prev is {
        token::INT => {
            b = next == '.'
        }
        token::ADD => {
            b = next == '+'
        }
        token::SUB => {
            b = next == '-'
        }
        token::QUO => {
            b = next == '*'
        }
        token::LSS => {
            b = next == '-' or next == '<'
        }
        token::AND => {
            b = next == '&' or next == '^'
        }
    }
    return b
}

function (mutable p: &Printer).set_pos(pos: token::Pos) {
    if pos.is_valid() {
        p.pos = p.pos_for(pos)
    }
}

// Printer.print prints a list of "items" (roughly corresponding to syntactic
// tokens, but also including whitespace and formatting information).
// It is the only print function that should be called directly from
// any of the AST printing functions in nodes.go.
// Whitespace is accumulated until a non-whitespace token appears. Any
// comments that need to appear before that token are printed first,
// taking into account the amount and structure of any pending white-
// space for best comment placement. Then, any leftover whitespace is
// printed, followed by the actual token.
function (mutable p: &Printer).print(args: [any]...) {
    for arg in args {
        let mutable data: string = ""
        let mutable is_lit: boolean = false
        let mutable implied_semi: boolean = false
        when p.last_tok is {
            token::ILLEGAL => {
            }
            token::LPAREN | token::LBRACK => {
                p.prev_open = p.last_tok
            }
            _ => {
                p.prev_open = token::ILLEGAL
            }
        }
        when arg is {
            Pmode as x => {
                p.mode ^= x
                continue
            }
            WhiteSpace as x => {
                if x == IGNORE {
                    continue
                }
                let mutable i = p.wsbuf.length()
                if i == p.wsbuf.capacity() {
                    p.write_whitespace(i)
                    i = 0
                }
                p.wsbuf = p.wsbuf[0..<i + 1]
                p.wsbuf[i] = x
                if x == NEWLINE or x == FORMFEED {
                    p.implied_semi = false
                }
                p.last_tok = token::ILLEGAL
                continue
            }
            &ast::Ident as x => {
                data = x.name
                implied_semi = true
                p.last_tok = token::IDENT
            }
            &ast::BasicLit as x => {
                data = x.value
                is_lit = true
                implied_semi = true
                p.last_tok = x.kind
            }
            token::Token as x => {
                let s = x.string()
                if may_combine(p.last_tok, s[0]) {
                    if p.wsbuf.length() != 0 {
                        p.internal_error("whitespace buffer not empty")
                    }
                    p.wsbuf = p.wsbuf[0..<1]
                    p.wsbuf[0] = ' '
                }
                data = s
                when x is {
                    token::BREAK | token::CONTINUE | token::FALLTHROUGH | token::RETURN | token::INC | token::DEC | token::RPAREN | token::RBRACK | token::RBRACE => {
                        implied_semi = true
                    }
                }
                p.last_tok = x
            }
            string as x => {
                data = x
                is_lit = true
                implied_semi = true
                p.last_tok = token::STRING
            }
            _ => {
                fmt::fprintf(os::stderr, "print: unsupported argument %v (%T)\n", arg, arg)
                panic("go/printer type")
            }
        }
        let next = p.pos
        let (wrote_newline, dropped_ff) = p.flush(next, p.last_tok)
        if not p.implied_semi {
            let mutable n = nlimit(next.line - p.pos.line)
            if wrote_newline and n == MAX_NEWLINES {
                n = MAX_NEWLINES - 1
            }
            if n > 0 {
                let mutable ch = '\n' as byte
                if dropped_ff {
                    ch = '\f'
                }
                p.write_byte(ch, n)
                implied_semi = false
            }
        }
        if p.line_ptr != nil {
            *p.line_ptr = p.out.line
            p.line_ptr = nil
        }
        p.write_string(next, data, is_lit)
        p.implied_semi = implied_semi
    }
}

// Printer.flush prints any pending comments and whitespace occurring textually
// before the position of the next token tok. The flush result indicates
// if a newline was written or if a formfeed was dropped from the whitespace
// buffer.
function (mutable p: &Printer).flush(next: token::Position, tok: token::Token) -> (boolean, boolean) {
    let mutable wrote_newline: boolean = false
    let mutable dropped_ff: boolean = false
    if p.comment_before(next) {
        (wrote_newline, dropped_ff) = p.intersperse_comments(next, tok)
    } else {
        p.write_whitespace(p.wsbuf.length())
    }
    return (wrote_newline, dropped_ff)
}

// get_doc returns the ast.CommentGroup associated with n, if any.
function get_doc(n: ast::Node) -> &ast::CommentGroup {
    when n is {
        &ast::Field as n => {
            return n.doc
        }
        &ast::ImportSpec as n => {
            return n.doc
        }
        &ast::ValueSpec as n => {
            return n.doc
        }
        &ast::TypeSpec as n => {
            return n.doc
        }
        &ast::GenDecl as n => {
            return n.doc
        }
        &ast::FuncDecl as n => {
            return n.doc
        }
        &ast::File as n => {
            return n.doc
        }
    }
    return nil
}

function get_last_comment(n: ast::Node) -> &ast::CommentGroup {
    when n is {
        &ast::Field as n => {
            return n.comment
        }
        &ast::ImportSpec as n => {
            return n.comment
        }
        &ast::ValueSpec as n => {
            return n.comment
        }
        &ast::TypeSpec as n => {
            return n.comment
        }
        &ast::GenDecl as n => {
            if n.specs.length() > 0 {
                return get_last_comment(n.specs[n.specs.length() - 1])
            }
        }
        &ast::File as n => {
            if n.comments.length() > 0 {
                return n.comments[n.comments.length() - 1]
            }
        }
    }
    return nil
}

function (mutable p: &Printer).print_node(mutable node: any) -> Error {
    let mutable comments: [&ast::CommentGroup] = nil
    {
        let (cnode, ok) = try_as<&CommentedNode>(node)
        if ok {
            node = cnode.node
            comments = cnode.comments
        }
    }
    if comments != nil {
        let (n, ok) = try_as<ast::Node>(node)
        if not ok {
            jump 'unsupported
        }
        let mutable beg = n.pos()
        let mutable end = n.end()
        {
            let mutable doc = get_doc(n)
            if doc != nil {
                beg = doc.pos()
            }
        }
        {
            let mutable com = get_last_comment(n)
            if com != nil {
                {
                    let e = com.end()
                    if e > end {
                        end = e
                    }
                }
            }
        }
        let mutable i = 0
        while i < comments.length() and comments[i].end() < beg {
            i += 1
        }
        let mutable j = i
        while j < comments.length() and comments[j].pos() < end {
            j += 1
        }
        if i < j {
            p.comments = comments[i..<j]
        }
    } else {
        {
            let (n, ok) = try_as<&ast::File>(node)
            if ok {
                p.comments = n.comments
            }
        }
    }
    p.use_node_comments = p.comments == nil
    p.next_comment()
    p.print(0 as Pmode)
    when node is {
        ast::Expr as n => {
            p.expr(n)
        }
        ast::Stmt as n => {
            {
                let (_, ok) = try_as<&ast::LabeledStmt>(n)
                if ok {
                    p.indent = 1
                }
            }
            p.stmt(n, false)
        }
        ast::Decl as n => {
            p.decl(n)
        }
        ast::Spec as n => {
            p.spec(n, 1, false)
        }
        [ast::Stmt] as n => {
            for s in n {
                {
                    let (_, ok) = try_as<&ast::LabeledStmt>(s)
                    if ok {
                        p.indent = 1
                    }
                }
            }
            p.stmt_list(n, 0, false)
        }
        [ast::Decl] as n => {
            p.decl_list(n)
        }
        &ast::File as n => {
            p.file(n)
        }
        _ => {
            jump 'unsupported
        }
    }
    return p.source_pos_err
    label 'unsupported:
    return fmt::errorf("go/printer: unsupported node type %T", node)
}

// A trimmer is an io.Writer filter for stripping tabwriter.Escape
// characters, trailing blanks and tabs, and for converting formfeed
// and vtab characters into newlines and htabs (in case no tabwriter
// is used). Text bracketed by tabwriter.Escape characters is passed
// through unchanged.
struct Trimmer {
    output: io::Writer,
    state: integer,
    space: [byte],
}

const IN_SPACE = 0

const IN_ESCAPE = 1

const IN_TEXT = 2

function (mutable p: &Trimmer).reset_space() {
    p.state = IN_SPACE
    p.space = p.space[0..<0]
}

let a_newline = "\n" as [byte]

export function (mutable p: &Trimmer).write(data: [byte]) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let mutable m = 0
    let mutable b: byte = 0
    for (_range_k, _range_v) in data {
        n = _range_k
        b = _range_v
        if b == '\v' {
            b = '\t'
        }
        when p.state is {
            IN_SPACE => {
                when b is {
                    '\t' | ' ' => {
                        p.space = p.space.appending(b)
                    }
                    '\n' | '\f' => {
                        p.reset_space()
                        (_, err) = p.output.write(a_newline)
                    }
                    tabwriter::ESCAPE => {
                        (_, err) = p.output.write(p.space)
                        p.state = IN_ESCAPE
                        m = n + 1
                    }
                    _ => {
                        (_, err) = p.output.write(p.space)
                        p.state = IN_TEXT
                        m = n
                    }
                }
            }
            IN_ESCAPE => {
                if b == tabwriter::ESCAPE {
                    (_, err) = p.output.write(data[m..<n])
                    p.reset_space()
                }
            }
            IN_TEXT => {
                when b is {
                    '\t' | ' ' => {
                        (_, err) = p.output.write(data[m..<n])
                        p.reset_space()
                        p.space = p.space.appending(b)
                    }
                    '\n' | '\f' => {
                        (_, err) = p.output.write(data[m..<n])
                        p.reset_space()
                        if err == nil {
                            (_, err) = p.output.write(a_newline)
                        }
                    }
                    tabwriter::ESCAPE => {
                        (_, err) = p.output.write(data[m..<n])
                        p.state = IN_ESCAPE
                        m = n + 1
                    }
                }
            }
            _ => {
                panic("unreachable")
            }
        }
        if err != nil {
            return (n, err)
        }
    }
    n = data.length()
    when p.state is {
        IN_ESCAPE | IN_TEXT => {
            (_, err) = p.output.write(data[m..<n])
            p.reset_space()
        }
    }
    return (n, err)
}

// A Mode value is a set of flags (or 0). They control printing.
export type Mode = uint

export const RAW_FORMAT: Mode = 1

export const TAB_INDENT: Mode = 2

export const USE_SPACES: Mode = 4

export const SOURCE_POS: Mode = 8

// NORMALIZE_NUMBERS means to canonicalize number
// literal prefixes and exponents while printing.
// This value is known in and used by go/format and cmd/gofmt.
// It is currently more convenient and performant for those
// packages to apply number normalization during printing,
// rather than by modifying the AST in advance.
const NORMALIZE_NUMBERS: Mode = 1 << 30

// A Config node controls the output of Fprint.
export struct Config {
    export mode: Mode,
    export tabwidth: integer,
    export indent: integer,
}

let mutable printer_pool = sync::Pool { new: function() -> any {
    return &Printer { wsbuf: ([WhiteSpace])::with_capacity(16), output: ([byte])::with_capacity(16 << 10) }
} }

function new_printer(cfg: &Config, fset: &token::FileSet, node_sizes: {ast::Node: integer}) -> &Printer {
    let mutable p = assert_as<&Printer>(printer_pool.get())
    *p = Printer {
        config: *cfg,
        fset: fset,
        pos: token::Position { line: 1, column: 1 },
        out: token::Position { line: 1, column: 1 },
        wsbuf: p.wsbuf[..<0],
        node_sizes: node_sizes,
        cached_pos: -1,
        output: p.output[..<0],
    }
    return p
}

function (p: &Printer).free() {
    if p.output.capacity() > 64 << 10 {
        return
    }
    printer_pool.put(p)
}

// Config.fprint_inner implements Fprint and takes a nodesSizes map for setting up the printer state.
function (cfg: &Config).fprint_inner(mutable output: io::Writer, fset: &token::FileSet, node: any, node_sizes: {ast::Node: integer}) -> Error {
    let mutable err: Error = nil
    let mutable p = new_printer(cfg, fset, node_sizes)
    defer p.free()
    {
        err = p.print_node(node)
        if err != nil {
            return err
        }
    }
    p.implied_semi = false
    p.flush(token::Position { offset: INFINITY, line: INFINITY }, token::EOF)
    p.fix_go_build_lines()
    output = &Trimmer { output: output }
    if cfg.mode & RAW_FORMAT == 0 {
        let mutable minwidth = cfg.tabwidth
        let mutable padchar = '\t' as byte
        if cfg.mode & USE_SPACES != 0 {
            padchar = ' '
        }
        let mutable twmode = tabwriter::DISCARD_EMPTY_COLUMNS
        if cfg.mode & TAB_INDENT != 0 {
            minwidth = 0
            twmode |= tabwriter::TAB_INDENT
        }
        output = tabwriter::new_writer(output, minwidth, cfg.tabwidth, 1, padchar, twmode)
    }
    {
        (_, err) = output.write(p.output)
        if err != nil {
            return err
        }
    }
    {
        let (mutable tw, _) = try_as<&tabwriter::Writer>(output)
        if tw != nil {
            err = tw.flush()
        }
    }
    return err
}

// A CommentedNode bundles an AST node and corresponding comments.
// It may be provided as argument to any of the `fprint` functions.
export struct CommentedNode {
    export node: any,
    export comments: [&ast::CommentGroup],
}

// Config.fprint "pretty-prints" an AST node to output for a given configuration cfg.
// Position information is interpreted relative to the file set fset.
// The node type must be *`ast::File`, *`CommentedNode`, []`ast::Decl`, []`ast::Stmt`,
// or assignment-compatible to `ast::Expr`, `ast::Decl`, `ast::Spec`, or `ast::Stmt`.
export function (mutable cfg: &Config).fprint(output: io::Writer, fset: &token::FileSet, node: any) -> Error {
    return cfg.fprint_inner(output, fset, node, ({ast::Node: integer})::new())
}

// fprint "pretty-prints" an AST node to output.
// It calls `Config.fprint` with default settings.
// Note that gofmt uses tabs for indentation but spaces for alignment;
// use format.Node (package go/format) for output that matches gofmt.
export function fprint(output: io::Writer, fset: &token::FileSet, node: any) -> Error {
    return (&Config { tabwidth: 8 }).fprint(output, fset, node)
}
