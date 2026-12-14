// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/cases/map.go
module cases

import strings
import unicode
import unicode.utf8
import "golang.org/x/text/internal"
import "golang.org/x/text/language"
import "golang.org/x/text/transform"
import "golang.org/x/text/unicode/norm"

// A mapFunc takes a context set to the current character and writes the mapped
// version to the same context. It may advance the context to the next character. It
// returns whether a checkpoint is possible: whether the pDst bytes written to
// dst so far won't need changing as we see more source bytes.
type MapFunc = (&Context) -> boolean

// A spanFunc takes a context set to the current character and returns whether this
// character would be altered when written to the output. It may advance the context
// to the next character. It returns whether a checkpoint is possible.
type SpanFunc = (&Context) -> boolean

// MAX_IGNORABLE defines the maximum number of ignorables to consider for
// lookahead operations.
const MAX_IGNORABLE = 30

// SUPPORTED lists the language tags for which we have tailorings.
const SUPPORTED = "und af az el lt nl tr"

function init() {
    let mutable tags: [language::Tag] = []
    for s in strings::split(SUPPORTED, " ") {
        tags = tags.appending(language::must_parse(s))
    }
    matcher = internal::new_inheritance_matcher(tags)
    supported = language::new_coverage(tags)
}

let mutable matcher: &internal::InheritanceMatcher

export let mutable supported: language::Coverage

// Some uppercase mappers are stateless, so we can precompute the
// Transformers and save a bit on runtime allocations.
let upper_func: [struct { upper: MapFunc, span: SpanFunc }] = [
    struct { upper: MapFunc, span: SpanFunc } { upper: nil, span: nil },
    struct { upper: MapFunc, span: SpanFunc } { upper: nil, span: nil },
    struct { upper: MapFunc, span: SpanFunc } { upper: aztr_upper(upper_inner), span: is_upper },
    struct { upper: MapFunc, span: SpanFunc } { upper: el_upper, span: no_span },
    struct { upper: MapFunc, span: SpanFunc } { upper: lt_upper(upper_inner), span: no_span },
    struct { upper: MapFunc, span: SpanFunc } { upper: nil, span: nil },
    struct { upper: MapFunc, span: SpanFunc } { upper: aztr_upper(upper_inner), span: is_upper }
]

let und_upper: transform::SpanningTransformer = &UndUpperCaser {}

let und_lower: transform::SpanningTransformer = &UndLowerCaser {}

let und_lower_ignore_sigma: transform::SpanningTransformer = &UndLowerIgnoreSigmaCaser {}

let lower_func: [MapFunc] = [nil, nil, aztr_lower, nil, lt_lower, nil, aztr_lower]

let mutable title_infos: [struct { title: MapFunc, lower: MapFunc, title_span: SpanFunc, rewrite: (&Context) -> unit }] = [struct { title: MapFunc, lower: MapFunc, title_span: SpanFunc, rewrite: (&Context) -> unit } {
    title: title_inner,
    lower: lower_inner,
    title_span: is_title,
    rewrite: nil,
}, struct { title: MapFunc, lower: MapFunc, title_span: SpanFunc, rewrite: (&Context) -> unit } {
    title: title_inner,
    lower: lower_inner,
    title_span: is_title,
    rewrite: afnl_rewrite,
}, struct { title: MapFunc, lower: MapFunc, title_span: SpanFunc, rewrite: (&Context) -> unit } {
    title: aztr_upper(title_inner),
    lower: aztr_lower,
    title_span: is_title,
    rewrite: nil,
}, struct { title: MapFunc, lower: MapFunc, title_span: SpanFunc, rewrite: (&Context) -> unit } {
    title: title_inner,
    lower: lower_inner,
    title_span: is_title,
    rewrite: nil,
}, struct { title: MapFunc, lower: MapFunc, title_span: SpanFunc, rewrite: (&Context) -> unit } {
    title: lt_upper(title_inner),
    lower: lt_lower,
    title_span: no_span,
    rewrite: nil,
}, struct { title: MapFunc, lower: MapFunc, title_span: SpanFunc, rewrite: (&Context) -> unit } {
    title: nl_title,
    lower: lower_inner,
    title_span: nl_title_span,
    rewrite: afnl_rewrite,
}, struct { title: MapFunc, lower: MapFunc, title_span: SpanFunc, rewrite: (&Context) -> unit } {
    title: aztr_upper(title_inner),
    lower: aztr_lower,
    title_span: is_title,
    rewrite: nil,
}]

function make_upper(t: language::Tag, o: Options) -> transform::SpanningTransformer {
    let (_, i, _) = matcher.match(t)
    let f = upper_func[i].upper
    if f == nil {
        return und_upper
    }
    return &SimpleCaser { f: f, span_field: upper_func[i].span }
}

function make_lower(t: language::Tag, o: Options) -> transform::SpanningTransformer {
    let (_, i, _) = matcher.match(t)
    let f = lower_func[i]
    if f == nil {
        if o.ignore_final_sigma {
            return und_lower_ignore_sigma
        }
        return und_lower
    }
    if o.ignore_final_sigma {
        return &SimpleCaser { f: f, span_field: is_lower }
    }
    return &LowerCaser { first: f, mid_word: final_sigma(f) }
}

function make_title(t: language::Tag, o: Options) -> transform::SpanningTransformer {
    let (_, i, _) = matcher.match(t)
    let x = &title_infos[i]
    let mutable lower = x.lower
    if o.no_lower {
        lower = (&Context)::copy
    } else if not o.ignore_final_sigma {
        lower = final_sigma(lower)
    }
    return &TitleCaser { title: x.title, lower: lower, title_span: x.title_span, rewrite: x.rewrite }
}

function no_span(mutable c: &Context) -> boolean {
    c.err = transform::err_end_of_span
    return false
}

struct UndUpperCaser {
    export nop_resetter: transform::NopResetter,
}

export function (self_recv: UndUpperCaser).reset() {
    self_recv.nop_resetter.reset()
}

// undUpperCaser implements the Transformer interface for doing an upper case
// mapping for the root locale (und). It eliminates the need for an allocation
// as it prevents escaping by not using function pointers.
export function (t: UndUpperCaser).transform(dst: [byte], src: [byte], at_eof: boolean) -> (integer, integer, Error) {
    let mutable c = Context { dst: dst, src: src, at_eof: at_eof }
    while c.next() {
        upper_inner(&c)
        c.checkpoint()
    }
    return c.ret()
}

export function (t: UndUpperCaser).span(src: [byte], at_eof: boolean) -> (integer, Error) {
    let mutable c = Context { src: src, at_eof: at_eof }
    while c.next() and is_upper(&c) {
        c.checkpoint()
    }
    return c.ret_span()
}

// UndLowerIgnoreSigmaCaser implements the Transformer interface for doing
// a lower case mapping for the root locale (und) ignoring final sigma
// handling. This casing algorithm is used in some performance-critical packages
// like secure/precis and x/net/http/idna, which warrants its special-casing.
struct UndLowerIgnoreSigmaCaser {
    export nop_resetter: transform::NopResetter,
}

export function (self_recv: UndLowerIgnoreSigmaCaser).reset() {
    self_recv.nop_resetter.reset()
}

export function (t: UndLowerIgnoreSigmaCaser).transform(dst: [byte], src: [byte], at_eof: boolean) -> (integer, integer, Error) {
    let mutable c = Context { dst: dst, src: src, at_eof: at_eof }
    while c.next() and lower_inner(&c) {
        c.checkpoint()
    }
    return c.ret()
}

// UndLowerIgnoreSigmaCaser.span implements a generic lower-casing. This is possible as isLower works
// for all lowercasing variants. All lowercase variants only vary in how they
// transform a non-lowercase letter. They will never change an already lowercase
// letter. In addition, there is no state.
export function (t: UndLowerIgnoreSigmaCaser).span(src: [byte], at_eof: boolean) -> (integer, Error) {
    let mutable c = Context { src: src, at_eof: at_eof }
    while c.next() and is_lower(&c) {
        c.checkpoint()
    }
    return c.ret_span()
}

struct SimpleCaser {
    context: Context,
    f: MapFunc,
    span_field: SpanFunc,
}

export function (self_recv: &SimpleCaser).reset() {
    self_recv.context.reset()
}

function (self_recv: &SimpleCaser).case_type() -> Info {
    return self_recv.context.case_type()
}

function (self_recv: &SimpleCaser).checkpoint() {
    self_recv.context.checkpoint()
}

function (self_recv: &SimpleCaser).copy() -> boolean {
    return self_recv.context.copy()
}

function (self_recv: &SimpleCaser).copy_xor() -> boolean {
    return self_recv.context.copy_xor()
}

function (self_recv: &SimpleCaser).has_prefix(s: string) -> boolean {
    return self_recv.context.has_prefix(s)
}

function (self_recv: &SimpleCaser).next() -> boolean {
    return self_recv.context.next()
}

function (self_recv: &SimpleCaser).ret() -> (integer, integer, Error) {
    return self_recv.context.ret()
}

function (self_recv: &SimpleCaser).ret_span() -> (integer, Error) {
    return self_recv.context.ret_span()
}

function (self_recv: &SimpleCaser).unread_rune() {
    self_recv.context.unread_rune()
}

function (self_recv: &SimpleCaser).write_bytes(b: [byte]) -> boolean {
    return self_recv.context.write_bytes(b)
}

function (self_recv: &SimpleCaser).write_string(s: string) -> boolean {
    return self_recv.context.write_string(s)
}

// simpleCaser implements the Transformer interface for doing a case operation
// on a character-by-character basis.
export function (t: &SimpleCaser).transform(dst: [byte], src: [byte], at_eof: boolean) -> (integer, integer, Error) {
    let mutable c = Context { dst: dst, src: src, at_eof: at_eof }
    while c.next() and t.f(&c) {
        c.checkpoint()
    }
    return c.ret()
}

export function (t: &SimpleCaser).span(src: [byte], at_eof: boolean) -> (integer, Error) {
    let mutable c = Context { src: src, at_eof: at_eof }
    while c.next() and t.span_field(&c) {
        c.checkpoint()
    }
    return c.ret_span()
}

// UndLowerCaser implements the Transformer interface for doing a lower case
// mapping for the root locale (und) ignoring final sigma handling. This casing
// algorithm is used in some performance-critical packages like secure/precis
// and x/net/http/idna, which warrants its special-casing.
struct UndLowerCaser {
    export nop_resetter: transform::NopResetter,
}

export function (self_recv: UndLowerCaser).reset() {
    self_recv.nop_resetter.reset()
}

export function (t: UndLowerCaser).transform(dst: [byte], src: [byte], at_eof: boolean) -> (integer, integer, Error) {
    let mutable c = Context { dst: dst, src: src, at_eof: at_eof }
    {
        let mutable is_inter_word = true
        while c.next() {
            if is_inter_word {
                if c.info.is_cased() {
                    if not lower_inner(&c) {
                        break
                    }
                    is_inter_word = false
                } else if not c.copy() {
                    break
                }
            } else {
                if c.info.is_not_cased_and_not_case_ignorable() {
                    if not c.copy() {
                        break
                    }
                    is_inter_word = true
                } else if not c.has_prefix("Σ") {
                    if not lower_inner(&c) {
                        break
                    }
                } else if not final_sigma_body(&c) {
                    break
                }
            }
            c.checkpoint()
        }
    }
    return c.ret()
}

export function (t: UndLowerCaser).span(src: [byte], at_eof: boolean) -> (integer, Error) {
    let mutable c = Context { src: src, at_eof: at_eof }
    while c.next() and is_lower(&c) {
        c.checkpoint()
    }
    return c.ret_span()
}

// LowerCaser implements the Transformer interface. The default Unicode lower
// casing requires different treatment for the first and subsequent characters
// of a word, most notably to handle the Greek final Sigma.
struct LowerCaser {
    export und_lower_ignore_sigma_caser: UndLowerIgnoreSigmaCaser,
    context: Context,
    first: MapFunc,
    mid_word: MapFunc,
}

export function (self_recv: &LowerCaser).reset() {
    self_recv.context.reset()
}

export function (self_recv: LowerCaser).span(src: [byte], at_eof: boolean) -> (integer, Error) {
    return self_recv.und_lower_ignore_sigma_caser.span(src, at_eof)
}

function (self_recv: &LowerCaser).case_type() -> Info {
    return self_recv.context.case_type()
}

function (self_recv: &LowerCaser).checkpoint() {
    self_recv.context.checkpoint()
}

function (self_recv: &LowerCaser).copy() -> boolean {
    return self_recv.context.copy()
}

function (self_recv: &LowerCaser).copy_xor() -> boolean {
    return self_recv.context.copy_xor()
}

function (self_recv: &LowerCaser).has_prefix(s: string) -> boolean {
    return self_recv.context.has_prefix(s)
}

function (self_recv: &LowerCaser).next() -> boolean {
    return self_recv.context.next()
}

function (self_recv: &LowerCaser).ret() -> (integer, integer, Error) {
    return self_recv.context.ret()
}

function (self_recv: &LowerCaser).ret_span() -> (integer, Error) {
    return self_recv.context.ret_span()
}

function (self_recv: &LowerCaser).unread_rune() {
    self_recv.context.unread_rune()
}

function (self_recv: &LowerCaser).write_bytes(b: [byte]) -> boolean {
    return self_recv.context.write_bytes(b)
}

function (self_recv: &LowerCaser).write_string(s: string) -> boolean {
    return self_recv.context.write_string(s)
}

export function (mutable t: &LowerCaser).transform(dst: [byte], src: [byte], at_eof: boolean) -> (integer, integer, Error) {
    t.context = Context { dst: dst, src: src, at_eof: at_eof }
    let mutable c = &t.context
    {
        let mutable is_inter_word = true
        while c.next() {
            if is_inter_word {
                if c.info.is_cased() {
                    if not t.first(c) {
                        break
                    }
                    is_inter_word = false
                } else if not c.copy() {
                    break
                }
            } else {
                if c.info.is_not_cased_and_not_case_ignorable() {
                    if not c.copy() {
                        break
                    }
                    is_inter_word = true
                } else if not t.mid_word(c) {
                    break
                }
            }
            c.checkpoint()
        }
    }
    return c.ret()
}

// TitleCaser implements the Transformer interface. Title casing algorithms
// distinguish between the first letter of a word and subsequent letters of the
// same word. It uses state to avoid requiring a potentially infinite lookahead.
struct TitleCaser {
    context: Context,
    title: MapFunc,
    lower: MapFunc,
    title_span: SpanFunc,
    rewrite: (&Context) -> unit,
}

export function (self_recv: &TitleCaser).reset() {
    self_recv.context.reset()
}

function (self_recv: &TitleCaser).case_type() -> Info {
    return self_recv.context.case_type()
}

function (self_recv: &TitleCaser).checkpoint() {
    self_recv.context.checkpoint()
}

function (self_recv: &TitleCaser).copy() -> boolean {
    return self_recv.context.copy()
}

function (self_recv: &TitleCaser).copy_xor() -> boolean {
    return self_recv.context.copy_xor()
}

function (self_recv: &TitleCaser).has_prefix(s: string) -> boolean {
    return self_recv.context.has_prefix(s)
}

function (self_recv: &TitleCaser).next() -> boolean {
    return self_recv.context.next()
}

function (self_recv: &TitleCaser).ret() -> (integer, integer, Error) {
    return self_recv.context.ret()
}

function (self_recv: &TitleCaser).ret_span() -> (integer, Error) {
    return self_recv.context.ret_span()
}

function (self_recv: &TitleCaser).unread_rune() {
    self_recv.context.unread_rune()
}

function (self_recv: &TitleCaser).write_bytes(b: [byte]) -> boolean {
    return self_recv.context.write_bytes(b)
}

function (self_recv: &TitleCaser).write_string(s: string) -> boolean {
    return self_recv.context.write_string(s)
}

// TitleCaser.transform implements the standard Unicode title case algorithm as defined in
// Chapter 3 of The Unicode Standard:
// toTitlecase(X): Find the word boundaries in X according to Unicode Standard
// Annex #29, "Unicode Text Segmentation." For each word boundary, find the
// first cased character F following the word boundary. If F exists, map F to
// Titlecase_Mapping(F); then map all characters C between F and the following
// word boundary to Lowercase_Mapping(C).
export function (mutable t: &TitleCaser).transform(dst: [byte], src: [byte], at_eof: boolean) -> (integer, integer, Error) {
    t.context = Context { dst: dst, src: src, at_eof: at_eof, is_mid_word: t.context.is_mid_word }
    let mutable c = &t.context
    if not c.next() {
        return c.ret()
    }
    loop {
        let p = c.info
        if t.rewrite != nil {
            t.rewrite(c)
        }
        let was_mid = p.is_mid()
        if p.is_cased() {
            if not c.is_mid_word {
                if not t.title(c) {
                    break
                }
                c.is_mid_word = true
            } else if not t.lower(c) {
                break
            }
        } else if not c.copy() {
            break
        } else if p.is_break() {
            c.is_mid_word = false
        }
        if not (c.is_mid_word and was_mid) {
            c.checkpoint()
        }
        if not c.next() {
            break
        }
        if was_mid and c.info.is_mid() {
            c.is_mid_word = false
        }
    }
    return c.ret()
}

export function (mutable t: &TitleCaser).span(src: [byte], at_eof: boolean) -> (integer, Error) {
    t.context = Context { src: src, at_eof: at_eof, is_mid_word: t.context.is_mid_word }
    let mutable c = &t.context
    if not c.next() {
        return c.ret_span()
    }
    loop {
        let p = c.info
        if t.rewrite != nil {
            t.rewrite(c)
        }
        let was_mid = p.is_mid()
        if p.is_cased() {
            if not c.is_mid_word {
                if not t.title_span(c) {
                    break
                }
                c.is_mid_word = true
            } else if not is_lower(c) {
                break
            }
        } else if p.is_break() {
            c.is_mid_word = false
        }
        if not (c.is_mid_word and was_mid) {
            c.checkpoint()
        }
        if not c.next() {
            break
        }
        if was_mid and c.info.is_mid() {
            c.is_mid_word = false
        }
    }
    return c.ret_span()
}

// final_sigma adds Greek final Sigma handing to another casing function. It
// determines whether a lowercased sigma should be σ or ς, by looking ahead for
// case-ignorables and a cased letters.
function final_sigma(f: MapFunc) -> MapFunc {
    return function(mutable c: &Context) -> boolean {
        if not c.has_prefix("Σ") {
            return f(c)
        }
        return final_sigma_body(c)
    }
}

function final_sigma_body(mutable c: &Context) -> boolean {
    let p = c.p_dst
    c.write_string("ς")
    let mutable was_mid = false
    {
        let mutable i = 0
        while i < MAX_IGNORABLE + 1 {
            if not c.next() {
                return false
            }
            if not c.info.is_case_ignorable() {
                if c.info.is_cased() {
                    c.dst[p + 1] += 1
                }
                c.unread_rune()
                return true
            }
            let is_mid = c.info.is_mid()
            if (was_mid and is_mid) or c.info.is_break() {
                c.is_mid_word = false
            }
            was_mid = is_mid
            c.copy()
            i += 1
        }
    }
    return true
}

// el_upper implements Greek upper casing, which entails removing a predefined
// set of non-blocked modifiers. Note that these accents should not be removed
// for title casing!
// Example: "Οδός" -> "ΟΔΟΣ".
function el_upper(mutable c: &Context) -> boolean {
    let (r, _) = utf8::decode_rune(c.src[c.p_src..])
    let old_p_dst = c.p_dst
    if not upper_inner(c) {
        return false
    }
    if not unicode::is(unicode::greek, r) {
        return true
    }
    let mutable i = 0
    {
        let b = norm::NFD.properties(c.dst[old_p_dst..]).decomposition()
        if b != nil {
            let (r, sz) = utf8::decode_rune(b)
            if r <= 0xFF {
                return true
            }
            c.p_dst = old_p_dst
            c.write_bytes(b[..<sz])
            i = b[sz..].length() / 2
        }
    }
    while i < MAX_IGNORABLE and c.next() {
        {
            let (r, _) = utf8::decode_rune(c.src[c.p_src..])
            when r is {
                0x0300 | 0x0301 | 0x0304 | 0x0306 | 0x0308 | 0x0313 | 0x0314 | 0x0342 | 0x0345 => {
                }
                _ => {
                    {
                        let (v, _) = trie.lookup(c.src[c.p_src..])
                        when (v as Info).ccc_type() is {
                            CCC_ZERO => {
                                c.unread_rune()
                                return true
                            }
                            CCC_ABOVE => {
                                return c.copy()
                            }
                            _ => {
                                c.copy()
                            }
                        }
                    }
                }
            }
        }
        i += 1
    }
    return i == MAX_IGNORABLE
}

function lt_lower(mutable c: &Context) -> boolean {
    let mutable i = 0
    {
        let r = c.src[c.p_src]
        if r < utf8::RUNE_SELF {
            lower_inner(c)
            if r != 'I' and r != 'J' {
                return true
            }
        } else {
            let p = norm::NFD.properties(c.src[c.p_src..])
            {
                let d = p.decomposition()
                if d.length() >= 3 and (d[0] == 'I' or d[0] == 'J') {
                    if d[1] == 0xCC and d[2] <= 0x91 {
                        if not c.write_bytes(d[..<1]) {
                            return false
                        }
                        c.dst[c.p_dst - 1] += 'a' - 'A'
                        return c.write_string("\u0307") and c.write_bytes(d[1..])
                    }
                    lower_inner(c)
                    i = 1
                } else {
                    return lower_inner(c)
                }
            }
        }
    }
    while i < MAX_IGNORABLE and c.next() {
        when c.info.ccc_type() is {
            CCC_ZERO => {
                c.unread_rune()
                return true
            }
            CCC_ABOVE => {
                return c.write_string("\u0307") and c.copy()
            }
            _ => {
                c.copy()
            }
        }
        i += 1
    }
    return i == MAX_IGNORABLE
}

function lt_upper(f: MapFunc) -> MapFunc {
    return function(mutable c: &Context) -> boolean {
        let (r, _) = utf8::decode_rune(c.src[c.p_src..])
        let old_p_dst = c.p_dst
        if not f(c) {
            return false
        }
        if not unicode::is(unicode::soft_dotted, r) {
            return true
        }
        let mutable i = 0
        while i < MAX_IGNORABLE and c.next() {
            when c.info.ccc_type() is {
                CCC_ZERO => {
                    c.unread_rune()
                    return true
                }
                CCC_ABOVE => {
                    if c.has_prefix("\u0307") {
                        if not c.next() {
                            return false
                        }
                        if c.dst[old_p_dst] == 'I' and c.p_dst == old_p_dst + 1 and c.src[c.p_src] == 0xcc {
                            let mutable s = ""
                            when c.src[c.p_src + 1] is {
                                0x80 => {
                                    s = "\u00cc"
                                }
                                0x81 => {
                                    s = "\u00cd"
                                }
                                0x83 => {
                                    s = "\u0128"
                                }
                                0x88 => {
                                    s = "\u00cf"
                                }
                                _ => {
                                }
                            }
                            if s != "" {
                                c.p_dst = old_p_dst
                                return c.write_string(s)
                            }
                        }
                    }
                    return c.copy()
                }
                _ => {
                    c.copy()
                }
            }
            i += 1
        }
        return i == MAX_IGNORABLE
    }
}

function aztr_upper(f: MapFunc) -> MapFunc {
    return function(mutable c: &Context) -> boolean {
        if c.src[c.p_src] == 'i' {
            return c.write_string("İ")
        }
        return f(c)
    }
}

function aztr_lower(mutable c: &Context) -> boolean {
    let mutable done: boolean = false
    if c.has_prefix("\u0130") {
        return c.write_string("i")
    }
    if c.src[c.p_src] != 'I' {
        return lower_inner(c)
    }
    let start = c.p_src + c.sz
    let mutable i = 0
    label 'loop:
    while i < MAX_IGNORABLE and c.next() {
        when c.info.ccc_type() is {
            CCC_ABOVE => {
                if c.has_prefix("\u0307") {
                    return c.write_string("i") and c.write_bytes(c.src[start..<c.p_src])
                }
                done = true
                break 'loop
            }
            CCC_ZERO => {
                c.unread_rune()
                done = true
                break 'loop
            }
            _ => {
            }
        }
        i += 1
    }
    if i == MAX_IGNORABLE {
        done = true
    }
    return c.write_string("ı") and c.write_bytes(c.src[start..<c.p_src + c.sz]) and done
}

function nl_title(mutable c: &Context) -> boolean {
    if c.src[c.p_src] != 'I' and c.src[c.p_src] != 'i' {
        return title_inner(c)
    }
    if not c.write_string("I") or not c.next() {
        return false
    }
    if c.src[c.p_src] == 'j' or c.src[c.p_src] == 'J' {
        return c.write_string("J")
    }
    c.unread_rune()
    return true
}

function nl_title_span(mutable c: &Context) -> boolean {
    if c.src[c.p_src] != 'I' {
        return is_title(c)
    }
    if not c.next() or c.src[c.p_src] == 'j' {
        return false
    }
    if c.src[c.p_src] != 'J' {
        c.unread_rune()
    }
    return true
}

// Not part of CLDR, but see https://unicode.org/cldr/trac/ticket/7078.
function afnl_rewrite(mutable c: &Context) {
    if c.has_prefix("'") or c.has_prefix("’") {
        c.is_mid_word = true
    }
}
