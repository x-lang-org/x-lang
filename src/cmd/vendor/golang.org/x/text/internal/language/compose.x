// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/internal/language/compose.go
module language

import sort
import strings

// A Builder allows constructing a Tag from individual components.
// Its main user is Compose in the top-level language package.
export struct Builder {
    export tag: Tag,
    private: string,
    variants: [string],
    extensions: [string],
}

// Builder.make returns a new Tag from the current settings.
export function (mutable b: &Builder).make() -> Tag {
    let mutable t = b.tag
    if b.extensions.length() > 0 or b.variants.length() > 0 {
        sort::sort(b.variants as SortVariants)
        sort::strings(b.extensions)
        if b.private != "" {
            b.extensions = b.extensions.appending(b.private)
        }
        let n = MAX_CORE_SIZE + token_len(b.variants...) + token_len(b.extensions...)
        let buf = ([byte])::with_length(n)
        let mutable p = t.gen_core_bytes(buf)
        t.p_variant = p as byte
        p += append_tokens(buf[p..], b.variants...)
        t.p_ext = p as uint16
        p += append_tokens(buf[p..], b.extensions...)
        t.str = buf[..<p] as string
        let mutable scan = make_scanner(buf[..<p])
        (t, _) = parse_inner(&scan, "")
        return t
    } else if b.private != "" {
        t.str = b.private
        t.remake_string()
    }
    return t
}

// Builder.set_tag copies all the settings from a given Tag. Any previously set values
// are discarded.
export function (mutable b: &Builder).set_tag(t: Tag) {
    b.tag.lang_id = t.lang_id
    b.tag.region_id = t.region_id
    b.tag.script_id = t.script_id
    b.variants = b.variants[..<0]
    {
        let variants = t.variants()
        if variants != "" {
            for vr in strings::split(variants[1..], "-") {
                b.variants = b.variants.appending(vr)
            }
        }
    }
    (b.extensions, b.private) = (b.extensions[..<0], "")
    for e in t.extensions() {
        b.add_ext(e)
    }
}

// Builder.add_ext adds extension e to the tag. e must be a valid extension as returned
// by Tag.Extension. If the extension already exists, it will be discarded,
// except for a -u extension, where non-existing key-type pairs will added.
export function (mutable b: &Builder).add_ext(e: string) {
    if e[0] == 'x' {
        if b.private == "" {
            b.private = e
        }
        return
    }
    for (i, s) in b.extensions {
        if s[0] == e[0] {
            if e[0] == 'u' {
                b.extensions[i] += e[1..]
            }
            return
        }
    }
    b.extensions = b.extensions.appending(e)
}

// Builder.set_ext sets the extension e to the tag. e must be a valid extension as
// returned by Tag.Extension. If the extension already exists, it will be
// overwritten, except for a -u extension, where the individual key-type pairs
// will be set.
export function (mutable b: &Builder).set_ext(e: string) {
    if e[0] == 'x' {
        b.private = e
        return
    }
    for (i, s) in b.extensions {
        if s[0] == e[0] {
            if e[0] == 'u' {
                b.extensions[i] = e + s[1..]
            } else {
                b.extensions[i] = e
            }
            return
        }
    }
    b.extensions = b.extensions.appending(e)
}

// Builder.add_variant adds any number of variants.
export function (mutable b: &Builder).add_variant(v: [string]...) {
    for v in v {
        if v != "" {
            b.variants = b.variants.appending(v)
        }
    }
}

// Builder.clear_variants removes any variants previously added, including those
// copied from a Tag in SetTag.
export function (mutable b: &Builder).clear_variants() {
    b.variants = b.variants[..<0]
}

// Builder.clear_extensions removes any extensions previously added, including those
// copied from a Tag in SetTag.
export function (mutable b: &Builder).clear_extensions() {
    b.private = ""
    b.extensions = b.extensions[..<0]
}

function token_len(token: [string]...) -> integer {
    let mutable n: integer = 0
    for t in token {
        n += t.length() + 1
    }
    return n
}

function append_tokens(mutable b: [byte], token: [string]...) -> integer {
    let mutable p = 0
    for t in token {
        b[p] = '-'
        b[p + 1..].copy_from(t)
        p += 1 + t.length()
    }
    return p
}

type SortVariants = [string]

export function (s: SortVariants).len() -> integer {
    return s.length()
}

export function (mutable s: SortVariants).swap(i: integer, j: integer) {
    (s[j], s[i]) = (s[i], s[j])
}

export function (s: SortVariants).less(i: integer, j: integer) -> boolean {
    return variant_index[s[i]] < variant_index[s[j]]
}
