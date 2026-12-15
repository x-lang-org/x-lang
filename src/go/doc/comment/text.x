// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/go/doc/comment/text.x
module comment

import bytes
import fmt
import sort
import strings
import unicode.utf8

// A textPrinter holds the state needed for printing a Doc as plain text.
struct TextPrinter {
    export printer: &Printer,
    long: strings::Builder,
    prefix: string,
    code_prefix: string,
    width: integer,
}

export function (self_recv: TextPrinter).comment(d: &Doc) -> [byte] {
    return self_recv.printer.comment(d)
}

export function (self_recv: TextPrinter).html(d: &Doc) -> [byte] {
    return self_recv.printer.html(d)
}

export function (self_recv: TextPrinter).markdown(d: &Doc) -> [byte] {
    return self_recv.printer.markdown(d)
}

export function (self_recv: TextPrinter).text(d: &Doc) -> [byte] {
    return self_recv.printer.text(d)
}

function (self_recv: TextPrinter).doc_link_url_inner(link: &DocLink) -> string {
    return self_recv.printer.doc_link_url_inner(link)
}

function (self_recv: TextPrinter).heading_id_inner(h: &Heading) -> string {
    return self_recv.printer.heading_id_inner(h)
}

function (self_recv: TextPrinter).heading_level_inner() -> integer {
    return self_recv.printer.heading_level_inner()
}

// Printer.text returns a textual formatting of the `Doc`.
// See the `Printer` documentation for ways to customize the text output.
export function (p: &Printer).text(d: &Doc) -> [byte] {
    let mutable tp = &TextPrinter { printer: p, prefix: p.text_prefix, code_prefix: p.text_code_prefix, width: p.text_width }
    if tp.code_prefix == "" {
        tp.code_prefix = p.text_prefix + "\t"
    }
    if tp.width == 0 {
        tp.width = 80 - utf8::rune_count_in_string(tp.prefix)
    }
    let mutable out = bytes::Buffer {}
    for (i, x) in d.content {
        if i > 0 and blank_before(x) {
            out.write_string(tp.prefix)
            write_nl(&out)
        }
        tp.block(&out, x)
    }
    let mutable any_used = false
    for def in d.links {
        if def.used {
            any_used = true
            break
        }
    }
    if any_used {
        write_nl(&out)
        for def in d.links {
            if def.used {
                fmt::fprintf(&out, "[%s]: %s\n", def.text, def.url)
            }
        }
    }
    return out.bytes()
}

// write_nl calls out.WriteByte('\n')
// but first trims trailing spaces on the previous line.
function write_nl(mutable out: &bytes::Buffer) {
    let data = out.bytes()
    let mutable n = 0
    while n < data.length() and (data[data.length() - n - 1] == ' ' or data[data.length() - n - 1] == '\t') {
        n += 1
    }
    if n > 0 {
        out.truncate(data.length() - n)
    }
    out.write_byte('\n')
}

// TextPrinter.block prints the block x to out.
function (mutable p: &TextPrinter).block(mutable out: &bytes::Buffer, x: Block) {
    {
        let x = x
        when x is {
            _ => {
                fmt::fprintf(out, "?%T\n", x)
            }
            &Paragraph as x => {
                out.write_string(p.prefix)
                p.text_inner(out, "", x.text)
            }
            &Heading as x => {
                out.write_string(p.prefix)
                out.write_string("# ")
                p.text_inner(out, "", x.text)
            }
            &Code as x => {
                let mutable text = x.text
                while text != "" {
                    let mutable line: string = ""
                    (line, text, _) = strings::cut(text, "\n")
                    if line != "" {
                        out.write_string(p.code_prefix)
                        out.write_string(line)
                    }
                    write_nl(out)
                }
            }
            &List as x => {
                let loose = x.blank_between()
                for (i, item) in x.items {
                    if i > 0 and loose {
                        out.write_string(p.prefix)
                        write_nl(out)
                    }
                    out.write_string(p.prefix)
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
                            write_nl(out)
                            out.write_string(p.prefix)
                            out.write_string(FOUR_SPACE)
                        }
                        p.text_inner(out, FOUR_SPACE, (assert_as<&Paragraph>(blk)).text)
                    }
                }
            }
        }
    }
}

// TextPrinter.text_inner prints the text sequence x to out.
function (mutable p: &TextPrinter).text_inner(mutable out: &bytes::Buffer, indent: string, x: [Text]) {
    p.one_long_line(&p.long, x)
    let words = strings::fields(p.long.string())
    p.long.reset()
    let mutable seq: [integer] = nil
    if p.width < 0 or words.length() == 0 {
        seq = [0, words.length()]
    } else {
        seq = wrap(words, p.width - utf8::rune_count_in_string(indent))
    }
    {
        let mutable i = 0
        while i + 1 < seq.length() {
            if i > 0 {
                out.write_string(p.prefix)
                out.write_string(indent)
            }
            for (j, w) in words[seq[i]..<seq[i + 1]] {
                if j > 0 {
                    out.write_string(" ")
                }
                out.write_string(w)
            }
            write_nl(out)
            i += 1
        }
    }
}

// TextPrinter.one_long_line prints the text sequence x to out as one long line,
// without worrying about line wrapping.
// Explicit links have the [ ] dropped to improve readability.
function (mutable p: &TextPrinter).one_long_line(mutable out: &strings::Builder, x: [Text]) {
    for t in x {
        when t is {
            Plain as t => {
                out.write_string(t as string)
            }
            Italic as t => {
                out.write_string(t as string)
            }
            &Link as t => {
                p.one_long_line(out, t.text)
            }
            &DocLink as t => {
                p.one_long_line(out, t.text)
            }
        }
    }
}

// wrap wraps words into lines of at most max characters,
// minimizing the sum of the squares of the leftover lengths
// at the end of each line (except the last, of course),
// with a preference for ending lines at punctuation (.,:;).
// The returned slice gives the indexes of the first words
// on each line in the wrapped text with a final entry of words.length().
// Thus the lines are words[seq[0]:seq[1]], words[seq[1]:seq[2]],
// ..., words[seq[seq.length()-2]:seq[seq.length()-1]].
// The implementation runs in O(n log n) time, where n = words.length(),
// using the algorithm described in D. S. Hirschberg and L. L. Larmore,
// “[The least weight subsequence problem],” FOCS 1985, pp. 137-143.
// [The least weight subsequence problem]: https://doi.org/10.1109/SFCS.1985.60
function wrap(words: [string], max: integer) -> [integer] {
    let mutable seq: [integer] = nil
    // A score is the score (also called weight) for a given line.
    // add and cmp add and compare scores.
    struct Score {
        hi: int64,
        lo: int64,
    }
    let add = function(s: Score, t: Score) -> Score {
        return Score { hi: s.hi + t.hi, lo: s.lo + t.lo }
    }
    let cmp = function(s: Score, t: Score) -> integer {
        when {
            s.hi < t.hi => {
                return -1
            }
            s.hi > t.hi => {
                return +1
            }
            s.lo < t.lo => {
                return -1
            }
            s.lo > t.lo => {
                return +1
            }
        }
        return 0
    }
    let mutable total = ([integer])::with_length(words.length() + 1)
    total[0] = 0
    for (i, s) in words {
        total[1 + i] = total[i] + utf8::rune_count_in_string(s) + 1
    }
    let weight = function(i: integer, j: integer) -> Score {
        let n = total[j] - 1 - total[i]
        if j == words.length() and n <= max {
            return Score { hi: 0, lo: 0 }
        }
        let p = wrap_penalty(words[j - 1])
        let v = ((max - n) as int64) * ((max - n) as int64)
        if n > max {
            return Score { hi: v, lo: p }
        }
        return Score { hi: 0, lo: v + p }
    }
    let mutable f: [Score] = [Score { hi: 0, lo: 0 }]
    let g = function(i: integer, j: integer) -> Score {
        return add(f[i], weight(i, j))
    }
    let bridge = function(a: integer, b: integer, c: integer) -> boolean {
        let k = c + sort::search(words.length() + 1 - c, function(mutable k: integer) -> boolean {
            k += c
            return cmp(g(a, k), g(b, k)) > 0
        })
        if k > words.length() {
            return true
        }
        return cmp(g(c, k), g(b, k)) <= 0
    }
    let mutable d = ([integer])::with_length_and_capacity(1, words.length())
    d[0] = 0
    let mutable bestleft = ([integer])::with_length_and_capacity(1, words.length())
    bestleft[0] = -1
    {
        let mutable m = 1
        while m < words.length() {
            f = f.appending(g(d[0], m))
            bestleft = bestleft.appending(d[0])
            while d.length() > 1 and cmp(g(d[1], m + 1), g(d[0], m + 1)) <= 0 {
                d = d[1..]
            }
            while d.length() > 1 and bridge(d[d.length() - 2], d[d.length() - 1], m) {
                d = d[..<d.length() - 1]
            }
            if cmp(g(m, words.length()), g(d[d.length() - 1], words.length())) < 0 {
                d = d.appending(m)
                if d.length() == 2 and cmp(g(d[1], m + 1), g(d[0], m + 1)) <= 0 {
                    d = d[1..]
                }
            }
            m += 1
        }
    }
    bestleft = bestleft.appending(d[0])
    let mutable n = 1
    {
        let mutable m = words.length()
        while m > 0 {
            n += 1
            m = bestleft[m]
        }
    }
    seq = ([integer])::with_length(n)
    {
        let mutable m = words.length()
        while m > 0 {
            n -= 1
            seq[n] = m
            m = bestleft[m]
        }
    }
    return seq
}

// wrap_penalty is the penalty for inserting a line break after word s.
function wrap_penalty(s: string) -> int64 {
    when s[s.length() - 1] is {
        '.' | ',' | ':' | ';' => {
            return 0
        }
    }
    return 64
}
