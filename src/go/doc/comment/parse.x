// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/doc/comment/parse.go
module comment

import slices
import strings
import unicode
import unicode.utf8

// A Doc is a parsed Go doc comment.
export struct Doc {
    export content: [Block],
    export links: [&LinkDef],
}

// A LinkDef is a single link definition.
export struct LinkDef {
    export text: string,
    export url: string,
    export used: boolean,
}

// A Block is block-level content in a doc comment,
// one of `&Code`, `&Heading`, `&List`, or `&Paragraph`.
export interface Block {
    private function block()
}

// A Heading is a doc comment heading.
export struct Heading {
    export text: [Text],
}

function (&Heading).block() {
}

// A List is a numbered or bullet list.
// Lists are always non-empty: Items.length() > 0.
// In a numbered list, every Items[i].Number is a non-empty string.
// In a bullet list, every Items[i].Number is an empty string.
export struct List {
    export items: [&ListItem],
    export force_blank_before: boolean,
    export force_blank_between: boolean,
}

function (&List).block() {
}

// List.blank_before reports whether a reformatting of the comment
// should include a blank line before the list.
// The default rule is the same as for [BlankBetween]:
// if the list item content contains any blank lines
// (meaning at least one item has multiple paragraphs)
// then the list itself must be preceded by a blank line.
// A preceding blank line can be forced by setting `List`.ForceBlankBefore.
export function (mutable l: &List).blank_before() -> boolean {
    return l.force_blank_before or l.blank_between()
}

// List.blank_between reports whether a reformatting of the comment
// should include a blank line between each pair of list items.
// The default rule is that if the list item content contains any blank lines
// (meaning at least one item has multiple paragraphs)
// then list items must themselves be separated by blank lines.
// Blank line separators can be forced by setting `List`.ForceBlankBetween.
export function (l: &List).blank_between() -> boolean {
    if l.force_blank_between {
        return true
    }
    for item in l.items {
        if item.content.length() != 1 {
            return true
        }
    }
    return false
}

// A ListItem is a single item in a numbered or bullet list.
export struct ListItem {
    export number: string,
    export content: [Block],
}

// A Paragraph is a paragraph of text.
export struct Paragraph {
    export text: [Text],
}

function (&Paragraph).block() {
}

// A Code is a preformatted code block.
export struct Code {
    export text: string,
}

function (&Code).block() {
}

// A Text is text-level content in a doc comment,
// one of `Plain`, `Italic`, `&Link`, or `&DocLink`.
export interface Text {
    private function text()
}

// A Plain is a string rendered as plain text (not italicized).
export type Plain = string

function (Plain).text() {
}

// An Italic is a string rendered as italicized text.
export type Italic = string

function (Italic).text() {
}

// A Link is a link to a specific URL.
export struct Link {
    export auto: boolean,
    export text: [Text],
    export url: string,
}

function (&Link).text_inner() {
}

// A DocLink is a link to documentation for a Go package or symbol.
export struct DocLink {
    export text: [Text],
    export import_path: string,
    export recv: string,
    export name: string,
}

function (&DocLink).text_inner() {
}

// A Parser is a doc comment parser.
// The fields in the struct can be filled in before calling `Parser.parse`
// in order to customize the details of the parsing process.
export struct Parser {
    export words: {string: string},
    export lookup_package: (string) -> (string, boolean),
    export lookup_sym: (string, string) -> boolean,
}

// ParseDoc is parsing state for a single doc comment.
struct ParseDoc {
    export parser: &Parser,
    export doc: &Doc,
    links: {string: &LinkDef},
    lines: [string],
    lookup_sym: (string, string) -> boolean,
}

export function (self_recv: ParseDoc).parse(text: string) -> &Doc {
    return self_recv.parser.parse(text)
}

// ParseDoc.lookup_pkg is called to look up the pkg in [pkg], [pkg.Name], and [pkg.Name.Recv].
// If pkg has a slash, it is assumed to be the full import path and is returned with ok = true.
// Otherwise, pkg is probably a simple package name like "rand" (not "crypto/rand" or "math/rand").
// d.LookupPackage provides a way for the caller to allow resolving such names with reference
// to the imports in the surrounding package.
// There is one collision between these two cases: single-element standard library names
// like "math" are full import paths but don't contain slashes. We let d.LookupPackage have
// the first chance to resolve it, in case there's a different package imported as math,
// and otherwise we refer to a built-in list of single-element standard library package names.
function (d: &ParseDoc).lookup_pkg(pkg: string) -> (string, boolean) {
    if strings::contains(pkg, "/") {
        if valid_import_path(pkg) {
            return (pkg, true)
        }
        return ("", false)
    }
    if d.parser.lookup_package != nil {
        {
            let (path, ok) = d.parser.lookup_package(pkg)
            if ok {
                return (path, true)
            }
        }
    }
    return default_lookup_package(pkg)
}

function is_std_pkg(path: string) -> boolean {
    let (_, ok) = slices::binary_search(std_pkgs, path)
    return ok
}

// default_lookup_package is the default package lookup
// function, used when `Parser.lookup_package` is nil.
// It recognizes names of the packages from the standard
// library with single-element import paths, such as math,
// which would otherwise be impossible to name.
// Note that the go/doc package provides a more sophisticated
// lookup based on the imports used in the current package.
export function default_lookup_package(name: string) -> (string, boolean) {
    if is_std_pkg(name) {
        return (name, true)
    }
    return ("", false)
}

// Parser.parse parses the doc comment text and returns the *`Doc` form.
// Comment markers (/* // and */) in the text must have already been removed.
export function (p: &Parser).parse(text: string) -> &Doc {
    let lines = unindent(strings::split(text, "\n"))
    let mutable d = &ParseDoc {
        parser: p,
        doc: &Doc {},
        links: ({string: &LinkDef})::new(),
        lines: lines,
        lookup_sym: function(recv: string, name: string) -> boolean {
            return false
        },
    }
    if p.lookup_sym != nil {
        d.lookup_sym = p.lookup_sym
    }
    let mutable prev = Span {}
    for s in parse_spans(lines) {
        let mutable b: Block = nil
        when s.kind is {
            SPAN_LIST => {
                b = d.list(lines[s.start..<s.end], prev.end < s.start)
            }
            SPAN_CODE => {
                b = d.code(lines[s.start..<s.end])
            }
            SPAN_OLD_HEADING => {
                b = d.old_heading(lines[s.start])
            }
            SPAN_HEADING => {
                b = d.heading(lines[s.start])
            }
            SPAN_PARA => {
                b = d.paragraph(lines[s.start..<s.end])
            }
            _ => {
                panic("go/doc/comment: internal error: unknown span kind")
            }
        }
        if b != nil {
            d.doc.content = d.doc.content.appending(b)
        }
        prev = s
    }
    for b in d.doc.content {
        when b is {
            &Paragraph as b => {
                b.text = d.parse_linked_text(assert_as<Plain>(b.text[0]) as string)
            }
            &List as b => {
                for i in b.items {
                    for c in i.content {
                        let mutable p = assert_as<&Paragraph>(c)
                        p.text = d.parse_linked_text(assert_as<Plain>(p.text[0]) as string)
                    }
                }
            }
        }
    }
    return d.doc
}

// A span represents a single span of comment lines (lines[start:end])
// of an identified kind (code, heading, paragraph, and so on).
struct Span {
    start: integer,
    end: integer,
    kind: SpanKind,
}

// A spanKind describes the kind of span.
type SpanKind = integer

const SPAN_CODE: SpanKind = 1

const SPAN_HEADING: SpanKind = 2

const SPAN_LIST: SpanKind = 3

const SPAN_OLD_HEADING: SpanKind = 4

const SPAN_PARA: SpanKind = 5

function parse_spans(lines: [string]) -> [Span] {
    let mutable spans: [Span] = nil
    let mutable watchdog = 2 * lines.length()
    let mutable i = 0
    let mutable force_indent = 0
    label 'spans:
    loop {
        while i < lines.length() and lines[i] == "" {
            i += 1
        }
        if i >= lines.length() {
            break
        }
        {
            watchdog -= 1
            if watchdog < 0 {
                panic("go/doc/comment: internal error: not making progress")
            }
        }
        let mutable kind: SpanKind = 0
        let start = i
        let mutable end = i
        if i < force_indent or indented(lines[i]) {
            let mutable unindented_list_ok = is_list(lines[i]) and i < force_indent
            i += 1
            while i < lines.length() and (lines[i] == "" or i < force_indent or indented(lines[i]) or (unindented_list_ok and is_list(lines[i]))) {
                if lines[i] == "" {
                    unindented_list_ok = false
                }
                i += 1
            }
            end = i
            while end > start and lines[end - 1] == "" {
                end -= 1
            }
            if end < lines.length() and strings::has_prefix(lines[end], "}") {
                end += 1
            }
            if is_list(lines[start]) {
                kind = SPAN_LIST
            } else {
                kind = SPAN_CODE
            }
        } else {
            i += 1
            while i < lines.length() and lines[i] != "" and not indented(lines[i]) {
                i += 1
            }
            end = i
            if i < lines.length() and lines[i] != "" and not is_list(lines[i]) {
                when {
                    is_list(lines[i - 1]) => {
                        force_indent = end
                        end -= 1
                        while end > start and is_list(lines[end - 1]) {
                            end -= 1
                        }
                    }
                    strings::has_suffix(lines[i - 1], "{") or strings::has_suffix(lines[i - 1], "\\") => {
                        force_indent = end
                        end -= 1
                    }
                }
                if start == end and force_indent > start {
                    i = start
                    continue 'spans
                }
            }
            if end - start == 1 and is_heading(lines[start]) {
                kind = SPAN_HEADING
            } else if end - start == 1 and is_old_heading(lines[start], lines, start) {
                kind = SPAN_OLD_HEADING
            } else {
                kind = SPAN_PARA
            }
        }
        spans = spans.appending(Span { start: start, end: end, kind: kind })
        i = end
    }
    return spans
}

// indented reports whether line is indented
// (starts with a leading space or tab).
function indented(line: string) -> boolean {
    return line != "" and (line[0] == ' ' or line[0] == '\t')
}

// unindent removes any common space/tab prefix
// from each line in lines, returning a copy of lines in which
// those prefixes have been trimmed from each line.
// It also replaces any lines containing only spaces with blank lines (empty strings).
function unindent(mutable lines: [string]) -> [string] {
    while lines.length() > 0 and is_blank(lines[0]) {
        lines = lines[1..]
    }
    while lines.length() > 0 and is_blank(lines[lines.length() - 1]) {
        lines = lines[..<lines.length() - 1]
    }
    if lines.length() == 0 {
        return nil
    }
    let mutable prefix = leading_space(lines[0])
    for line in lines[1..] {
        if not is_blank(line) {
            prefix = common_prefix(prefix, leading_space(line))
        }
    }
    let mutable out = ([string])::with_length(lines.length())
    for (i, line) in lines {
        line = strings::trim_prefix(line, prefix)
        if strings::trim_space(line) == "" {
            line = ""
        }
        out[i] = line
    }
    while out.length() > 0 and out[0] == "" {
        out = out[1..]
    }
    while out.length() > 0 and out[out.length() - 1] == "" {
        out = out[..<out.length() - 1]
    }
    return out
}

// is_blank reports whether s is a blank line.
function is_blank(s: string) -> boolean {
    return s.length() == 0 or (s.length() == 1 and s[0] == '\n')
}

// common_prefix returns the longest common prefix of a and b.
function common_prefix(a: string, b: string) -> string {
    let mutable i = 0
    while i < a.length() and i < b.length() and a[i] == b[i] {
        i += 1
    }
    return a[0..<i]
}

// leading_space returns the longest prefix of s consisting of spaces and tabs.
function leading_space(s: string) -> string {
    let mutable i = 0
    while i < s.length() and (s[i] == ' ' or s[i] == '\t') {
        i += 1
    }
    return s[..<i]
}

// is_old_heading reports whether line is an old-style section heading.
//line is all[off].
function is_old_heading(mutable line: string, all: [string], off: integer) -> boolean {
    if off <= 0 or all[off - 1] != "" or off + 2 >= all.length() or all[off + 1] != "" or leading_space(all[off + 2]) != "" {
        return false
    }
    line = strings::trim_space(line)
    let (mutable r, _) = utf8::decode_rune_in_string(line)
    if not unicode::is_letter(r) or not unicode::is_upper(r) {
        return false
    }
    (r, _) = utf8::decode_last_rune_in_string(line)
    if not unicode::is_letter(r) and not unicode::is_digit(r) {
        return false
    }
    if strings::contains_any(line, ";:!?+*/=[]{}_^°&§~%#@<\">\\") {
        return false
    }
    {
        let mutable b = line
        loop {
            let mutable ok: boolean = false
            {
                (_, b, ok) = strings::cut(b, "'")
                if not ok {
                    break
                }
            }
            if b != "s" and not strings::has_prefix(b, "s ") {
                return false
            }
        }
    }
    {
        let mutable b = line
        loop {
            let mutable ok: boolean = false
            {
                (_, b, ok) = strings::cut(b, ".")
                if not ok {
                    break
                }
            }
            if b == "" or strings::has_prefix(b, " ") {
                return false
            }
        }
    }
    return true
}

// ParseDoc.old_heading returns the *Heading for the given old-style section heading line.
function (d: &ParseDoc).old_heading(line: string) -> Block {
    return &Heading { text: [strings::trim_space(line) as Plain] }
}

// is_heading reports whether line is a new-style section heading.
function is_heading(line: string) -> boolean {
    return line.length() >= 2 and line[0] == '#' and (line[1] == ' ' or line[1] == '\t') and strings::trim_space(line) != "#"
}

// ParseDoc.heading returns the *Heading for the given new-style section heading line.
function (d: &ParseDoc).heading(line: string) -> Block {
    return &Heading { text: [strings::trim_space(line[1..]) as Plain] }
}

// ParseDoc.code returns a code block built from the lines.
function (d: &ParseDoc).code(lines: [string]) -> &Code {
    let mutable body = unindent(lines)
    body = body.appending("")
    return &Code { text: strings::join(body, "\n") }
}

// ParseDoc.paragraph returns a paragraph block built from the lines.
// If the lines are link definitions, paragraph adds them to d and returns nil.
function (mutable d: &ParseDoc).paragraph(lines: [string]) -> Block {
    let mutable defs: [&LinkDef] = nil
    for line in lines {
        let (def, ok) = parse_link(line)
        if not ok {
            jump 'no_defs
        }
        defs = defs.appending(def)
    }
    for def in defs {
        d.doc.links = d.doc.links.appending(def)
        if d.links[def.text] == nil {
            d.links[def.text] = def
        }
    }
    return nil
    label 'no_defs:
    return &Paragraph { text: [strings::join(lines, "\n") as Plain] }
}

// parse_link parses a single link definition line:
// [text]: url
// It returns the link definition and whether the line was well formed.
function parse_link(line: string) -> (&LinkDef, boolean) {
    if line == "" or line[0] != '[' {
        return (nil, false)
    }
    let i = strings::index(line, "]:")
    if i < 0 or i + 3 >= line.length() or (line[i + 2] != ' ' and line[i + 2] != '\t') {
        return (nil, false)
    }
    let text = line[1..<i]
    let url = strings::trim_space(line[i + 3..])
    let j = strings::index(url, "://")
    if j < 0 or not is_scheme(url[..<j]) {
        return (nil, false)
    }
    return (&LinkDef { text: text, url: url }, true)
}

// ParseDoc.list returns a list built from the indented lines,
// using forceBlankBefore as the value of the List's ForceBlankBefore field.
function (mutable d: &ParseDoc).list(lines: [string], force_blank_before: boolean) -> &List {
    let (num, _, _) = list_marker(lines[0])
    let mutable list: &List = &List { force_blank_before: force_blank_before }
    let mutable item: &ListItem = nil
    let mutable text: [string] = nil
    let flush = function() {
        if item != nil {
            {
                let para = d.paragraph(text)
                if para != nil {
                    item.content = item.content.appending(para)
                }
            }
        }
        text = nil
    }
    for line in lines {
        {
            let (n, after, ok) = list_marker(line)
            if ok and (n != "") == (num != "") {
                flush()
                item = &ListItem { number: n }
                list.items = list.items.appending(item)
                line = after
            }
        }
        line = strings::trim_space(line)
        if line == "" {
            list.force_blank_between = true
            flush()
            continue
        }
        text = text.appending(strings::trim_space(line))
    }
    flush()
    return list
}

// list_marker parses the line as beginning with a list marker.
// If it can do that, it returns the numeric marker ("" for a bullet list),
// the rest of the line, and ok == true.
// Otherwise, it returns "", "", false.
function list_marker(mutable line: string) -> (string, string, boolean) {
    let mutable num: string = ""
    let mutable rest: string = ""
    line = strings::trim_space(line)
    if line == "" {
        return ("", "", false)
    }
    {
        let (r, n) = utf8::decode_rune_in_string(line)
        if r == '•' or r == '*' or r == '+' or r == '-' {
            (num, rest) = ("", line[n..])
        } else if '0' <= line[0] and line[0] <= '9' {
            let mutable n = 1
            while n < line.length() and '0' <= line[n] and line[n] <= '9' {
                n += 1
            }
            if n >= line.length() or (line[n] != '.' and line[n] != ')') {
                return ("", "", false)
            }
            (num, rest) = (line[..<n], line[n + 1..])
        } else {
            return ("", "", false)
        }
    }
    if not indented(rest) or strings::trim_space(rest) == "" {
        return ("", "", false)
    }
    return (num, rest, true)
}

// is_list reports whether the line is the first line of a list,
// meaning starts with a list marker after any indentation.
// (The caller is responsible for checking the line is indented, as appropriate.)
function is_list(line: string) -> boolean {
    let (_, _, ok) = list_marker(line)
    return ok
}

// ParseDoc.parse_linked_text parses text that is allowed to contain explicit links,
// such as [math.Sin] or [Go home page], into a slice of Text items.
// A “pkg” is only assumed to be a full import path if it starts with
// a domain name (a path element with a dot) or is one of the packages
// from the standard library (“[os]”, “[encoding/json]”, and so on).
// To avoid problems with maps, generics, and array types, doc links
// must be both preceded and followed by punctuation, spaces, tabs,
// or the start or end of a line. An example problem would be treating
// map[ast.Expr]TypeAndValue as containing a link.
function (mutable d: &ParseDoc).parse_linked_text(text: string) -> [Text] {
    let mutable out: [Text] = nil
    let mutable wrote = 0
    let flush = function(i: integer) {
        if wrote < i {
            out = d.parse_text(out, text[wrote..<i], true)
            wrote = i
        }
    }
    let mutable start = -1
    let mutable buf: [byte] = nil
    {
        let mutable i = 0
        while i < text.length() {
            let mutable c = text[i]
            if c == '\n' or c == '\t' {
                c = ' '
            }
            when c is {
                '[' => {
                    start = i
                }
                ']' => {
                    if start >= 0 {
                        {
                            let (mutable def, ok) = d.links[buf as string]
                            if ok {
                                def.used = true
                                flush(start)
                                out = out.appending(&Link { text: d.parse_text(nil, text[start + 1..<i], false), url: def.url })
                                wrote = i + 1
                            } else {
                                {
                                    let (mutable link, ok) = d.doc_link(text[start + 1..<i], text[..<start], text[i + 1..])
                                    if ok {
                                        flush(start)
                                        link.text = d.parse_text(nil, text[start + 1..<i], false)
                                        out = out.appending(link)
                                        wrote = i + 1
                                    }
                                }
                            }
                        }
                    }
                    start = -1
                    buf = buf[..<0]
                }
            }
            if start >= 0 and i != start {
                buf = buf.appending(c)
            }
            i += 1
        }
    }
    flush(text.length())
    return out
}

// ParseDoc.doc_link parses text, which was found inside [ ] brackets,
// as a doc link if possible, returning the DocLink and ok == true
// or else nil, false.
// The before and after strings are the text before the [ and after the ]
// on the same line. Doc links must be preceded and followed by
// punctuation, spaces, tabs, or the start or end of a line.
function (mutable d: &ParseDoc).doc_link(mutable text: string, before: string, after: string) -> (&DocLink, boolean) {
    let mutable link: &DocLink = nil
    let mutable ok: boolean = false
    if before != "" {
        let (r, _) = utf8::decode_last_rune_in_string(before)
        if not unicode::is_punct(r) and r != ' ' and r != '\t' and r != '\n' {
            return (nil, false)
        }
    }
    if after != "" {
        let (r, _) = utf8::decode_rune_in_string(after)
        if not unicode::is_punct(r) and r != ' ' and r != '\t' and r != '\n' {
            return (nil, false)
        }
    }
    text = strings::trim_prefix(text, "*")
    let mutable pkg: string = ""
    let mutable name: string = ""
    (pkg, name, ok) = split_doc_name(text)
    let mutable recv: string = ""
    if ok {
        (pkg, recv, _) = split_doc_name(pkg)
    }
    if pkg != "" {
        {
            (pkg, ok) = d.lookup_pkg(pkg)
            if not ok {
                return (nil, false)
            }
        }
    } else {
        {
            ok = d.lookup_sym(recv, name)
            if not ok {
                return (nil, false)
            }
        }
    }
    link = &DocLink { import_path: pkg, recv: recv, name: name }
    return (link, true)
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

// ParseDoc.parse_text parses s as text and returns the result of appending
// those parsed Text elements to out.
// parseText does not handle explicit links like [math.Sin] or [Go home page]:
// those are handled by parseLinkedText.
// If autoLink is true, then parseText recognizes URLs and words from d.Words
// and converts those to links as appropriate.
function (d: &ParseDoc).parse_text(mutable out: [Text], s: string, auto_link: boolean) -> [Text] {
    let mutable w = strings::Builder {}
    let mutable wrote = 0
    let write_until = function(i: integer) {
        w.write_string(s[wrote..<i])
        wrote = i
    }
    let flush = function(i: integer) {
        write_until(i)
        if w.len() > 0 {
            out = out.appending(w.string() as Plain)
            w.reset()
        }
    }
    {
        let mutable i = 0
        while i < s.length() {
            let t = s[i..]
            if auto_link {
                {
                    let (url, ok) = auto_url(t)
                    if ok {
                        flush(i)
                        out = out.appending(&Link { auto: true, text: [url as Plain], url: url })
                        i += url.length()
                        wrote = i
                        continue
                    }
                }
                {
                    let (id, ok) = ident(t)
                    if ok {
                        let (url, italics) = d.parser.words[id]
                        if not italics {
                            i += id.length()
                            continue
                        }
                        flush(i)
                        if url == "" {
                            out = out.appending(id as Italic)
                        } else {
                            out = out.appending(&Link { auto: true, text: [id as Italic], url: url })
                        }
                        i += id.length()
                        wrote = i
                        continue
                    }
                }
            }
            when {
                strings::has_prefix(t, "``") => {
                    if t.length() >= 3 and t[2] == '`' {
                        i += 3
                        while i < t.length() and t[i] == '`' {
                            i += 1
                        }
                        break
                    }
                    write_until(i)
                    w.write_rune('“')
                    i += 2
                    wrote = i
                }
                strings::has_prefix(t, "''") => {
                    write_until(i)
                    w.write_rune('”')
                    i += 2
                    wrote = i
                }
                _ => {
                    i += 1
                }
            }
        }
    }
    flush(s.length())
    return out
}

// auto_url checks whether s begins with a URL that should be hyperlinked.
// If so, it returns the URL, which is a prefix of s, and ok == true.
// Otherwise it returns "", false.
// The caller should skip over the first url.length() bytes of s
// before further processing.
function auto_url(s: string) -> (string, boolean) {
    let mutable i: integer = 0
    when {
        s.length() < 7 => {
            return ("", false)
        }
        s[3] == ':' => {
            i = 3
        }
        s[4] == ':' => {
            i = 4
        }
        s[5] == ':' => {
            i = 5
        }
        s[6] == ':' => {
            i = 6
        }
        _ => {
            return ("", false)
        }
    }
    if i + 3 > s.length() or s[i..<i + 3] != "://" {
        return ("", false)
    }
    if not is_scheme(s[..<i]) {
        return ("", false)
    }
    i += 3
    if i >= s.length() or not is_host(s[i]) or is_punct(s[i]) {
        return ("", false)
    }
    i += 1
    let mutable end = i
    while i < s.length() and is_host(s[i]) {
        if not is_punct(s[i]) {
            end = i + 1
        }
        i += 1
    }
    i = end
    let mutable stk: [byte] = []
    end = i
    label 'path:
    while i < s.length() {
        if is_punct(s[i]) {
            i += 1
            continue
        }
        if not is_path(s[i]) {
            break
        }
        when s[i] is {
            '(' => {
                stk = stk.appending(')')
            }
            '{' => {
                stk = stk.appending('}')
            }
            '[' => {
                stk = stk.appending(']')
            }
            ')' | '}' | ']' => {
                if stk.length() == 0 or stk[stk.length() - 1] != s[i] {
                    break 'path
                }
                stk = stk[..<stk.length() - 1]
            }
        }
        if stk.length() == 0 {
            end = i + 1
        }
        i += 1
    }
    return (s[..<end], true)
}

// is_scheme reports whether s is a recognized URL scheme.
// Note that if strings of new length (beyond 3-7)
// are added here, the fast path at the top of autoURL will need updating.
function is_scheme(s: string) -> boolean {
    when s is {
        "file" | "ftp" | "gopher" | "http" | "https" | "mailto" | "nntp" => {
            return true
        }
    }
    return false
}

// is_host reports whether c is a byte that can appear in a URL host,
// like www.example.com or user@[::1]:8080
function is_host(c: byte) -> boolean {
    // MASK is a 128-bit bitmap with 1s for allowed bytes,
    // so that the byte c can be tested with a shift and an and.
    // If c > 128, then 1<<c and 1<<(c-64) will both be zero,
    // and this function will return false.
    const MASK = 0 | (((1 << 26) - 1) << 'A') | (((1 << 26) - 1) << 'a') | (((1 << 10) - 1) << '0') | (1 << '_') | (1 << '@') | (1 << '-') | (1 << '.') | (1 << '[') | (1 << ']') | (1 << ':')
    return (((1 as uint64) << c) & (MASK & ((1 << 64) - 1))) | (((1 as uint64) << (c - 64)) & (MASK >> 64)) != 0
}

// is_punct reports whether c is a punctuation byte that can appear
// inside a path but not at the end.
function is_punct(c: byte) -> boolean {
    // MASK is a 128-bit bitmap with 1s for allowed bytes,
    // so that the byte c can be tested with a shift and an and.
    // If c > 128, then 1<<c and 1<<(c-64) will both be zero,
    // and this function will return false.
    const MASK = 0 | (1 << '.') | (1 << ',') | (1 << ':') | (1 << ';') | (1 << '?') | (1 << '!')
    return (((1 as uint64) << c) & (MASK & ((1 << 64) - 1))) | (((1 as uint64) << (c - 64)) & (MASK >> 64)) != 0
}

// is_path reports whether c is a (non-punctuation) path byte.
function is_path(c: byte) -> boolean {
    // MASK is a 128-bit bitmap with 1s for allowed bytes,
    // so that the byte c can be tested with a shift and an and.
    // If c > 128, then 1<<c and 1<<(c-64) will both be zero,
    // and this function will return false.
    const MASK = 0 | (((1 << 26) - 1) << 'A') | (((1 << 26) - 1) << 'a') | (((1 << 10) - 1) << '0') | (1 << '$') | (1 << '\'') | (1 << '(') | (1 << ')') | (1 << '*') | (1 << '+') | (1 << '&') | (1 << '#') | (1 << '=') | (1 << '@') | (1 << '~') | (1 << '_') | (1 << '/') | (1 << '-') | (1 << '[') | (1 << ']') | (1 << '{') | (1 << '}') | (1 << '%')
    return (((1 as uint64) << c) & (MASK & ((1 << 64) - 1))) | (((1 as uint64) << (c - 64)) & (MASK >> 64)) != 0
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

// valid_import_path reports whether path is a valid import path.
// It is a lightly edited copy of golang.org/x/mod/module.CheckImportPath.
function valid_import_path(path: string) -> boolean {
    if not utf8::valid_string(path) {
        return false
    }
    if path == "" {
        return false
    }
    if path[0] == '-' {
        return false
    }
    if strings::contains(path, "//") {
        return false
    }
    if path[path.length() - 1] == '/' {
        return false
    }
    let mutable elem_start = 0
    for (i, r) in path {
        if r == '/' {
            if not valid_import_path_elem(path[elem_start..<i]) {
                return false
            }
            elem_start = i + 1
        }
    }
    return valid_import_path_elem(path[elem_start..])
}

function valid_import_path_elem(elem: string) -> boolean {
    if elem == "" or elem[0] == '.' or elem[elem.length() - 1] == '.' {
        return false
    }
    {
        let mutable i = 0
        while i < elem.length() {
            if not import_path_ok(elem[i]) {
                return false
            }
            i += 1
        }
    }
    return true
}

function import_path_ok(c: byte) -> boolean {
    // MASK is a 128-bit bitmap with 1s for allowed bytes,
    // so that the byte c can be tested with a shift and an and.
    // If c > 128, then 1<<c and 1<<(c-64) will both be zero,
    // and this function will return false.
    const MASK = 0 | (((1 << 26) - 1) << 'A') | (((1 << 26) - 1) << 'a') | (((1 << 10) - 1) << '0') | (1 << '-') | (1 << '.') | (1 << '~') | (1 << '_') | (1 << '+')
    return (((1 as uint64) << c) & (MASK & ((1 << 64) - 1))) | (((1 as uint64) << (c - 64)) & (MASK >> 64)) != 0
}
