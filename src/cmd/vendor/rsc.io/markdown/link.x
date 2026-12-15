// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/cmd/vendor/rsc.io/markdown/link.x
module markdown

import bytes
import fmt
import strings
import unicode.utf8
import "golang.org/x/text/cases"

function parse_link_ref_def(p: BuildState, s: string) -> (integer, boolean) {
    let mutable i = skip_space(s, 0)
    let (mutable label, _re_0_1, mutable ok) = parse_link_label(assert_as<&ParseState>(p), s, i)
    i = _re_0_1
    if not ok or i >= s.length() or s[i] != ':' {
        return (0, false)
    }
    i = skip_space(s, i + 1)
    let suf = s[i..]
    let (dest, _re_1_1, _re_2_2) = parse_link_dest(s, i)
    i = _re_1_1
    ok = _re_2_2
    if not ok {
        if suf != "" and suf[0] == '<' {
            (assert_as<&ParseState>(p)).corner = true
        }
        return (0, false)
    }
    let mutable moved = false
    while i < s.length() and (s[i] == ' ' or s[i] == '\t') {
        moved = true
        i += 1
    }
    let mutable j = i
    if j >= s.length() or s[j] == '\n' {
        moved = true
        if j < s.length() {
            j += 1
        }
    }
    let mutable title: string = ""
    let mutable title_char: byte = 0
    let mutable corner: boolean = false
    if moved {
        while j < s.length() and (s[j] == ' ' or s[j] == '\t') {
            j += 1
        }
        {
            let (t, c, mutable j, ok) = parse_link_title(s, j)
            if ok {
                while j < s.length() and (s[j] == ' ' or s[j] == '\t') {
                    j += 1
                }
                if j >= s.length() or s[j] == '\n' {
                    i = j
                    if t == "" {
                        corner = true
                    }
                    title = t
                    title_char = c
                }
            }
        }
    }
    if i < s.length() and s[i] != '\n' {
        return (0, false)
    }
    if i < s.length() {
        i += 1
    }
    label = normalize_label(label)
    if p.link(label) == nil {
        p.define_link(label, &Link { url: dest, title: title, title_char: title_char, corner: corner })
    }
    return (i, true)
}

function parse_link_title(s: string, i: integer) -> (string, byte, integer, boolean) {
    if i < s.length() and (s[i] == '"' or s[i] == '\'' or s[i] == '(') {
        let mutable want = s[i]
        if want == '(' {
            want = ')'
        }
        let mutable j = i + 1
        while j < s.length() {
            if s[j] == want {
                let title = s[i + 1..<j]
                return (md_unescaper.replace(title), want, j + 1, true)
            }
            if s[j] == '(' and want == ')' {
                break
            }
            if s[j] == '\\' and j + 1 < s.length() {
                j += 1
            }
            j += 1
        }
    }
    return ("", 0, 0, false)
}

function parse_link_label(mutable p: &ParseState, s: string, i: integer) -> (string, integer, boolean) {
    if i >= s.length() or s[i] != '[' {
        return ("", 0, false)
    }
    let mutable j = i + 1
    while j < s.length() {
        if s[j] == ']' {
            if j - (i + 1) > 999 {
                p.corner = true
                break
            }
            {
                let label = trim_space_tab_newline(s[i + 1..<j])
                if label != "" {
                    return (label, j + 1, true)
                }
            }
            break
        }
        if s[j] == '[' {
            break
        }
        if s[j] == '\\' and j + 1 < s.length() {
            j += 1
        }
        j += 1
    }
    return ("", 0, false)
}

function normalize_label(mutable s: string) -> string {
    if strings::contains(s, "[") or strings::contains(s, "]") {
        return ""
    }
    s = trim_space_tab_newline(s)
    let mutable b = strings::Builder {}
    let mutable space = false
    let mutable hi = false
    {
        let mutable i = 0
        while i < s.length() {
            let mutable c = s[i]
            when c is {
                ' ' | '\t' | '\n' => {
                    space = true
                    i += 1
                    continue
                }
                _ => {
                    if space {
                        b.write_byte(' ')
                        space = false
                    }
                    if 'A' <= c and c <= 'Z' {
                        c += 'a' - 'A'
                    }
                    if c >= 0x80 {
                        hi = true
                    }
                    b.write_byte(c)
                }
            }
            i += 1
        }
    }
    s = b.string()
    if hi {
        s = cases::fold().string(s)
    }
    return s
}

function parse_link_dest(s: string, i: integer) -> (string, integer, boolean) {
    if i >= s.length() {
        return ("", 0, false)
    }
    if s[i] == '<' {
        {
            let mutable j = i + 1
            loop {
                if j >= s.length() or s[j] == '\n' or s[j] == '<' {
                    return ("", 0, false)
                }
                if s[j] == '>' {
                    return (md_unescape(s[i + 1..<j]), j + 1, true)
                }
                if s[j] == '\\' {
                    j += 1
                }
                j += 1
            }
        }
    }
    let mutable depth = 0
    let mutable j = i
    label 'loop:
    while j < s.length() {
        when s[j] is {
            '(' => {
                depth += 1
                if depth > 32 {
                    return ("", 0, false)
                }
            }
            ')' => {
                if depth == 0 {
                    break 'loop
                }
                depth -= 1
            }
            '\\' => {
                if j + 1 < s.length() {
                    if s[j + 1] == ' ' or s[j + 1] == '\t' {
                        return ("", 0, false)
                    }
                    j += 1
                }
            }
            ' ' | '\t' | '\n' => {
                break 'loop
            }
        }
        j += 1
    }
    let dest = s[i..<j]
    return (md_unescape(dest), j, true)
}

function parse_auto_link_uri(s: string, i: integer) -> (Inline, integer, boolean) {
    let mutable j = i
    if j + 1 >= s.length() or s[j] != '<' or not is_letter(s[j + 1]) {
        return (nil, 0, false)
    }
    j += 1
    while j < s.length() and is_scheme(s[j]) and j - (i + 1) <= 32 {
        j += 1
    }
    if j - (i + 1) < 2 or j - (i + 1) > 32 or j >= s.length() or s[j] != ':' {
        return (nil, 0, false)
    }
    j += 1
    while j < s.length() and is_url(s[j]) {
        j += 1
    }
    if j >= s.length() or s[j] != '>' {
        return (nil, 0, false)
    }
    let link = s[i + 1..<j]
    return (&AutoLink { text: link, url: link }, j + 1, true)
}

function parse_auto_link_email(s: string, i: integer) -> (Inline, integer, boolean) {
    let mutable j = i
    if j + 1 >= s.length() or s[j] != '<' or not is_user(s[j + 1]) {
        return (nil, 0, false)
    }
    j += 1
    while j < s.length() and is_user(s[j]) {
        j += 1
    }
    if j >= s.length() or s[j] != '@' {
        return (nil, 0, false)
    }
    loop {
        j += 1
        let (n, ok) = skip_domain_elem(s[j..])
        if not ok {
            return (nil, 0, false)
        }
        j += n
        if j >= s.length() or (s[j] != '.' and s[j] != '>') {
            return (nil, 0, false)
        }
        if s[j] == '>' {
            break
        }
    }
    let email = s[i + 1..<j]
    return (&AutoLink { text: email, url: "mailto:" + email }, j + 1, true)
}

function is_user(c: byte) -> boolean {
    if is_letter_digit(c) {
        return true
    }
    let s = ".!#$%&'*+/=?^_`{|}~-"
    {
        let mutable i = 0
        while i < s.length() {
            if c == s[i] {
                return true
            }
            i += 1
        }
    }
    return false
}

function is_hex_digit(c: byte) -> boolean {
    return ('A' <= c and c <= 'F') or ('a' <= c and c <= 'f') or ('0' <= c and c <= '9')
}

function is_digit(c: byte) -> boolean {
    return '0' <= c and c <= '9'
}

function skip_domain_elem(s: string) -> (integer, boolean) {
    if s.length() < 1 or not is_letter_digit(s[0]) {
        return (0, false)
    }
    let mutable i = 1
    while i < s.length() and is_ldh(s[i]) and i <= 63 {
        i += 1
    }
    if i > 63 or not is_letter_digit(s[i - 1]) {
        return (0, false)
    }
    return (i, true)
}

function is_scheme(c: byte) -> boolean {
    return is_letter_digit(c) or c == '+' or c == '.' or c == '-'
}

function is_url(c: byte) -> boolean {
    return c > ' ' and c != '<' and c != '>'
}

export struct AutoLink {
    export text: string,
    export url: string,
}

export function (&AutoLink).inline() {
}

export function (x: &AutoLink).print_html(buf: &bytes::Buffer) {
    fmt::fprintf(buf, "<a href=\"%s\">%s</a>", html_link_escaper.replace(x.url), html_escaper.replace(x.text))
}

function (x: &AutoLink).print_markdown(buf: &bytes::Buffer) {
    fmt::fprintf(buf, "<%s>", x.text)
}

export function (x: &AutoLink).print_text(buf: &bytes::Buffer) {
    fmt::fprintf(buf, "%s", html_escaper.replace(x.text))
}

export struct Link {
    export inner: [Inline],
    export url: string,
    export title: string,
    export title_char: byte,
    corner: boolean,
}

export function (&Link).inline() {
}

export function (x: &Link).print_html(mutable buf: &bytes::Buffer) {
    fmt::fprintf(buf, "<a href=\"%s\"", html_link_escaper.replace(x.url))
    if x.title != "" {
        fmt::fprintf(buf, " title=\"%s\"", html_quote_escaper.replace(x.title))
    }
    buf.write_string(">")
    for c in x.inner {
        c.print_html(buf)
    }
    buf.write_string("</a>")
}

function (mutable x: &Link).print_markdown(mutable buf: &bytes::Buffer) {
    buf.write_byte('[')
    x.print_remaining_markdown(buf)
}

function (x: &Link).print_remaining_markdown(mutable buf: &bytes::Buffer) {
    for c in x.inner {
        c.print_markdown(buf)
    }
    buf.write_string("](")
    buf.write_string(x.url)
    print_link_title_markdown(buf, x.title, x.title_char)
    buf.write_byte(')')
}

function print_link_title_markdown(buf: &bytes::Buffer, title: string, title_char: byte) {
    if title == "" {
        return
    }
    let close_char = title_char
    let mutable open_char = close_char
    if open_char == ')' {
        open_char = '('
    }
    fmt::fprintf(buf, " %c%s%c", open_char, title, close_char)
}

export function (x: &Link).print_text(buf: &bytes::Buffer) {
    for c in x.inner {
        c.print_text(buf)
    }
}

export struct Image {
    export inner: [Inline],
    export url: string,
    export title: string,
    export title_char: byte,
    corner: boolean,
}

export function (&Image).inline() {
}

export function (x: &Image).print_html(mutable buf: &bytes::Buffer) {
    fmt::fprintf(buf, "<img src=\"%s\"", html_link_escaper.replace(x.url))
    fmt::fprintf(buf, " alt=\"")
    let mutable i = buf.len()
    for c in x.inner {
        c.print_text(buf)
    }
    let mutable out = buf.bytes()
    while i < out.length() {
        if out[i] == '\n' {
            out[i] = ' '
        }
        i += 1
    }
    fmt::fprintf(buf, "\"")
    if x.title != "" {
        fmt::fprintf(buf, " title=\"%s\"", html_quote_escaper.replace(x.title))
    }
    buf.write_string(" />")
}

function (x: &Image).print_markdown(mutable buf: &bytes::Buffer) {
    buf.write_string("![")
    (x as &Link).print_remaining_markdown(buf)
}

export function (x: &Image).print_text(buf: &bytes::Buffer) {
    for c in x.inner {
        c.print_text(buf)
    }
}

// autoLinkMore rewrites any extended autolinks in the body
// and returns the result.
// body is a list of Plain, Emph, Strong, and Del nodes.
// Two Plains only appear consecutively when one is a
// potential emphasis marker that ended up being plain after all, like "_" or "**".
// There are no Link nodes.
// The GitHub “spec” declares that “autolinks can only come at the
// beginning of a line, after whitespace, or any of the delimiting
// characters *, _, ~, and (”. However, the GitHub web site does not
// enforce this rule: text like "$abc@def.ghi is my email" links the
// text following the $ as an email address. It appears the actual rule
// is that autolinks cannot come after ASCII letters, although they can
// come after numbers or Unicode letters.
// Since the only point of implementing GitHub Flavored Markdown
// is to match GitHub's behavior, we do what they do, not what they say,
// at least for now.
function (mutable p: &ParseState).auto_link_text(list: [Inline]) -> [Inline] {
    if not p.parser.auto_link_text {
        return list
    }
    let mutable out: [Inline] = nil
    for (i, x) in list {
        when x is {
            &Plain as x => {
                {
                    let rewrite = p.auto_link_plain(x.text)
                    if rewrite != nil {
                        if out == nil {
                            out = out.extend(list[..<i])
                        }
                        out = out.extend(rewrite)
                        continue
                    }
                }
            }
            &Strong as x => {
                x.inner = p.auto_link_text(x.inner)
            }
            &Del as x => {
                x.inner = p.auto_link_text(x.inner)
            }
            &Emph as x => {
                x.inner = p.auto_link_text(x.inner)
            }
        }
        if out != nil {
            out = out.appending(x)
        }
    }
    if out == nil {
        return list
    }
    return out
}

function (mutable p: &ParseState).auto_link_plain(mutable s: string) -> [Inline] {
    let mutable vd = &ValidDomainChecker { s: s }
    let mutable out: [Inline] = nil
    label 'restart:
    let mutable i = 0
    while i < s.length() {
        let c = s[i]
        if c == '@' {
            {
                let (before, link, after, ok) = p.parse_auto_email(s, i)
                if ok {
                    if before != "" {
                        out = out.appending(&Plain { text: before })
                    }
                    out = out.appending(link)
                    vd.skip(s.length() - after.length())
                    s = after
                    jump 'restart
                }
            }
        }
        if (c == 'h' or c == 'm' or c == 'x' or c == 'w') and (i == 0 or not is_letter(s[i - 1])) {
            {
                let (link, after, ok) = p.parse_auto_proto(s, i, vd)
                if ok {
                    if i > 0 {
                        out = out.appending(&Plain { text: s[..<i] })
                    }
                    out = out.appending(link)
                    vd.skip(s.length() - after.length())
                    s = after
                    jump 'restart
                }
            }
        }
        i += 1
    }
    if out == nil {
        return nil
    }
    out = out.appending(&Plain { text: s })
    return out
}

function (mutable p: &ParseState).parse_auto_proto(s: string, i: integer, vd: &ValidDomainChecker) -> (&Link, string, boolean) {
    let link: &Link = nil
    let after: string = ""
    let found: boolean = false
    if s == "" {
        return (link, after, found)
    }
    when s[i] is {
        'h' => {
            let mutable n: integer = 0
            if strings::has_prefix(s[i..], "https://") {
                n = "https://".length()
            } else if strings::has_prefix(s[i..], "http://") {
                n = "http://".length()
            } else {
                return (link, after, found)
            }
            return p.parse_auto_http(s[i..<i + n], s, i, i + n, i + n + 1, vd)
        }
        'w' => {
            if not strings::has_prefix(s[i..], "www.") {
                return (link, after, found)
            }
            let mutable scheme = "https://"
            if p.parser.auto_link_assume_http {
                scheme = "http://"
            }
            return p.parse_auto_http(scheme, s, i, i, i + 3, vd)
        }
        'm' => {
            if not strings::has_prefix(s[i..], "mailto:") {
                return (link, after, found)
            }
            return p.parse_auto_mailto(s, i)
        }
        'x' => {
            if not strings::has_prefix(s[i..], "xmpp:") {
                return (link, after, found)
            }
            return p.parse_auto_xmpp(s, i)
        }
    }
    return (link, after, found)
}

// parseAutoWWW parses an extended www autolink.
// https://github.github.com/gfm/#extended-www-autolink
function (p: &ParseState).parse_auto_http(scheme: string, s: string, textstart: integer, start: integer, min: integer, mutable vd: &ValidDomainChecker) -> (&Link, string, boolean) {
    let mutable link: &Link = nil
    let after: string = ""
    let found: boolean = false
    let (n, ok) = vd.parse_valid_domain(start)
    if not ok {
        return (link, after, found)
    }
    let mutable i = start + n
    let dom_end = i
    let mutable paren = 0
    while i < s.length() {
        let (r, n) = utf8::decode_rune_in_string(s[i..])
        if is_unicode_space(r) or r == '<' {
            break
        }
        if r == '(' {
            paren += 1
        }
        if r == ')' {
            paren -= 1
        }
        i += n
    }
    label 'trim:
    while i > min {
        when s[i - 1] is {
            '?' | '!' | '.' | ',' | ':' | '@' | '_' | '~' => {
                i -= 1
                continue 'trim
            }
            ')' => {
                if paren < 0 {
                    while s[i - 1] == ')' and paren < 0 {
                        paren += 1
                        i -= 1
                    }
                    continue 'trim
                }
            }
            ';' => {
                {
                    let mutable j = i - 2
                    while j > start {
                        if j < i - 2 and s[j] == '&' {
                            i = j
                            continue 'trim
                        }
                        if not is_letter_digit(s[j]) {
                            break 'trim
                        }
                        j -= 1
                    }
                }
            }
        }
        break 'trim
    }
    if textstart == start and i > dom_end and s[dom_end] != '/' {
        i = dom_end
    }
    if i < min {
        return (link, after, found)
    }
    link = &Link { inner: [&Plain { text: s[textstart..<i] }], url: scheme + s[start..<i] }
    return (link, s[i..], true)
}

struct ValidDomainChecker {
    s: string,
    cut: integer,
}

function (mutable v: &ValidDomainChecker).skip(i: integer) {
    v.s = v.s[i..]
    v.cut -= i
}

// ValidDomainChecker.parse_valid_domain parses a valid domain.
// https://github.github.com/gfm/#valid-domain
// If s starts with a valid domain, parseValidDomain returns
// the length of that domain and true. If s does not start with
// a valid domain, parseValidDomain returns n, false,
// where n is the length of a prefix guaranteed not to be acceptable
// to any future call to parseValidDomain.
// “A valid domain consists of segments of alphanumeric characters,
// underscores (_) and hyphens (-) separated by periods (.).
// There must be at least one period, and no underscores may be
// present in the last two segments of the domain.”
// The spec does not spell out whether segments can be empty.
// Empirically, in GitHub's implementation they can.
function (mutable v: &ValidDomainChecker).parse_valid_domain(start: integer) -> (integer, boolean) {
    if start < v.cut {
        return (0, false)
    }
    let mutable i = start
    let mutable dots = 0
    while i < v.s.length() {
        let c = v.s[i]
        if c == '_' {
            dots = -2
            i += 1
            continue
        }
        if c == '.' {
            dots += 1
            i += 1
            continue
        }
        if not is_ldh(c) {
            break
        }
        i += 1
    }
    if dots >= 0 and i > start {
        return (i - start, true)
    }
    v.cut = i
    return (0, false)
}

function (p: &ParseState).parse_auto_email(s: string, i: integer) -> (string, &Link, string, boolean) {
    let before: string = ""
    let mutable link: &Link = nil
    let after: string = ""
    let ok: boolean = false
    if s[i] != '@' {
        return (before, link, after, ok)
    }
    let mutable j = i
    while j > 0 and (is_ldh(s[j - 1]) or s[j - 1] == '_' or s[j - 1] == '+' or s[j - 1] == '.') {
        j -= 1
    }
    if i - j < 1 {
        return (before, link, after, ok)
    }
    let mutable dots = 0
    let mutable k = i + 1
    while k < s.length() and (is_ldh(s[k]) or s[k] == '_' or s[k] == '.') {
        if s[k] == '.' {
            if s[k - 1] == '.' {
                break
            }
            dots += 1
        }
        k += 1
    }
    if s[k - 1] == '.' {
        dots -= 1
        k -= 1
    }
    if s[k - 1] == '-' or s[k - 1] == '_' {
        return (before, link, after, ok)
    }
    if k - (i + 1) - dots < 2 or dots < 1 {
        return (before, link, after, ok)
    }
    link = &Link { inner: [&Plain { text: s[j..<k] }], url: "mailto:" + s[j..<k] }
    return (s[..<j], link, s[k..], true)
}

function (mutable p: &ParseState).parse_auto_mailto(s: string, i: integer) -> (&Link, string, boolean) {
    let mutable link: &Link = nil
    let mutable after: string = ""
    let mutable ok: boolean = false
    let mutable j = i + "mailto:".length()
    while j < s.length() and (is_ldh(s[j]) or s[j] == '_' or s[j] == '+' or s[j] == '.') {
        j += 1
    }
    if j >= s.length() or s[j] != '@' {
        return (link, after, ok)
    }
    let (before, _re_3_1, _re_4_2, _re_5_3) = p.parse_auto_email(s[i..], j - i)
    link = _re_3_1
    after = _re_4_2
    ok = _re_5_3
    if before != "mailto:" or not ok {
        return (nil, "", false)
    }
    link.inner[0] = &Plain { text: s[i..<s.length() - after.length()] }
    return (link, after, true)
}

function (mutable p: &ParseState).parse_auto_xmpp(s: string, i: integer) -> (&Link, string, boolean) {
    let mutable link: &Link = nil
    let mutable after: string = ""
    let mutable ok: boolean = false
    let mutable j = i + "xmpp:".length()
    while j < s.length() and (is_ldh(s[j]) or s[j] == '_' or s[j] == '+' or s[j] == '.') {
        j += 1
    }
    if j >= s.length() or s[j] != '@' {
        return (link, after, ok)
    }
    let (before, _re_6_1, _re_7_2, _re_8_3) = p.parse_auto_email(s[i..], j - i)
    link = _re_6_1
    after = _re_7_2
    ok = _re_8_3
    if before != "xmpp:" or not ok {
        return (nil, "", false)
    }
    if after != "" and after[0] == '/' {
        let mutable k = 1
        while k < after.length() and (is_letter_digit(after[k]) or after[k] == '@' or after[k] == '.') {
            k += 1
        }
        after = after[k..]
    }
    let url = s[i..<s.length() - after.length()]
    link.inner[0] = &Plain { text: url }
    link.url = url
    return (link, after, true)
}
