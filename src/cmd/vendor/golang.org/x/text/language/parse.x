// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/language/parse.go
module language

import errors
import sort
import strconv
import strings
import "golang.org/x/text/internal/language"

// ValueError is returned by any of the parsing functions when the
// input is well-formed but the respective subtag is not recognized
// as a valid value.
export interface ValueError extends Error {
    function subtag() -> string
}

// parse parses the given BCP 47 string and returns a valid Tag. If parsing
// failed it returns an error and any part of the tag that could be parsed.
// If parsing succeeded but an unknown value was found, it returns
// ValueError. The Tag returned in this case is just stripped of the unknown
// value. All other values are preserved. It accepts tags in the BCP 47 format
// and extensions to this standard defined in
// https://www.unicode.org/reports/tr35/#Unicode_Language_and_Locale_Identifiers.
// The resulting tag is canonicalized using the default canonicalization type.
export function parse(s: string) -> (Tag, Error) {
    return DEFAULT.parse(s)
}

// CanonType.parse parses the given BCP 47 string and returns a valid Tag. If parsing
// failed it returns an error and any part of the tag that could be parsed.
// If parsing succeeded but an unknown value was found, it returns
// ValueError. The Tag returned in this case is just stripped of the unknown
// value. All other values are preserved. It accepts tags in the BCP 47 format
// and extensions to this standard defined in
// https://www.unicode.org/reports/tr35/#Unicode_Language_and_Locale_Identifiers.
// The resulting tag is canonicalized using the canonicalization type c.
export function (c: CanonType).parse(s: string) -> (Tag, Error) {
    let mutable t = Tag {}
    _ = t
    let mutable err: Error = nil
    defer function() {
        if recover() != nil {
            t = Tag {}
            err = language::err_syntax
        }
    }()
    let mutable tt = language::Tag {}
    (tt, err) = language::parse(s)
    if err != nil {
        return (make_tag(tt), err)
    }
    let mutable changed: boolean = false
    (tt, changed) = canonicalize(c, tt)
    if changed {
        tt.remake_string()
    }
    return (make_tag(tt), nil)
}

// compose creates a Tag from individual parts, which may be of type Tag, Base,
// Script, Region, Variant, []Variant, Extension, []Extension or error. If a
// Base, Script or Region or slice of type Variant or Extension is passed more
// than once, the latter will overwrite the former. Variants and Extensions are
// accumulated, but if two extensions of the same type are passed, the latter
// will replace the former. For -u extensions, though, the key-type pairs are
// added, where later values overwrite older ones. A Tag overwrites all former
// values and typically only makes sense as the first argument. The resulting
// tag is returned after canonicalizing using the Default CanonType. If one or
// more errors are encountered, one of the errors is returned.
export function compose(part: [any]...) -> (Tag, Error) {
    return DEFAULT.compose(part...)
}

// CanonType.compose creates a Tag from individual parts, which may be of type Tag, Base,
// Script, Region, Variant, []Variant, Extension, []Extension or error. If a
// Base, Script or Region or slice of type Variant or Extension is passed more
// than once, the latter will overwrite the former. Variants and Extensions are
// accumulated, but if two extensions of the same type are passed, the latter
// will replace the former. For -u extensions, though, the key-type pairs are
// added, where later values overwrite older ones. A Tag overwrites all former
// values and typically only makes sense as the first argument. The resulting
// tag is returned after canonicalizing using CanonType c. If one or more errors
// are encountered, one of the errors is returned.
export function (c: CanonType).compose(part: [any]...) -> (Tag, Error) {
    let mutable t = Tag {}
    _ = t
    let mutable err: Error = nil
    defer function() {
        if recover() != nil {
            t = Tag {}
            err = language::err_syntax
        }
    }()
    let mutable b = language::Builder {}
    {
        err = update(&b, part...)
        if err != nil {
            return (und_inner, err)
        }
    }
    (b.tag, _) = canonicalize(c, b.tag)
    return (make_tag(b.make()), err)
}

let err_invalid_argument = errors::new("invalid Extension or Variant")

function update(mutable b: &language::Builder, part: [any]...) -> Error {
    let mutable err: Error = nil
    for x in part {
        when x is {
            Tag as v => {
                b.set_tag(v.tag())
            }
            Base as v => {
                b.tag.lang_id = v.lang_id
            }
            Script as v => {
                b.tag.script_id = v.script_id
            }
            Region as v => {
                b.tag.region_id = v.region_id
            }
            Variant as v => {
                if v.variant == "" {
                    err = err_invalid_argument
                    break
                }
                b.add_variant(v.variant)
            }
            Extension as v => {
                if v.s == "" {
                    err = err_invalid_argument
                    break
                }
                b.set_ext(v.s)
            }
            [Variant] as v => {
                b.clear_variants()
                for v in v {
                    b.add_variant(v.variant)
                }
            }
            [Extension] as v => {
                b.clear_extensions()
                for e in v {
                    b.set_ext(e.s)
                }
            }
            Error as v => {
                if v != nil {
                    err = v
                }
            }
        }
    }
    return err
}

let err_invalid_weight = errors::new("ParseAcceptLanguage: invalid weight")

let err_tag_list_too_large = errors::new("tag list exceeds max length")

// parse_accept_language parses the contents of an Accept-Language header as
// defined in http://www.ietf.org/rfc/rfc2616.txt and returns a list of Tags and
// a list of corresponding quality weights. It is more permissive than RFC 2616
// and may return non-nil slices even if the input is not valid.
// The Tags will be sorted by highest weight first and then by first occurrence.
// Tags with a weight of zero will be dropped. An error will be returned if the
// input could not be parsed.
export function parse_accept_language(mutable s: string) -> ([Tag], [float32], Error) {
    let mutable tag: [Tag] = nil
    let mutable q: [float32] = nil
    let mutable err: Error = nil
    _ = err
    defer function() {
        if recover() != nil {
            tag = nil
            q = nil
            err = language::err_syntax
        }
    }()
    if strings::count(s, "-") > 1000 {
        return (nil, nil, err_tag_list_too_large)
    }
    let mutable entry: string = ""
    while s != "" {
        {
            (entry, s) = split(s, ',')
            if entry == "" {
                continue
            }
        }
        let (entry, mutable weight) = split(entry, ';')
        let (mutable t, mutable err) = parse(entry)
        if err != nil {
            let (id, ok) = accept_fallback[entry]
            if not ok {
                return (nil, nil, err)
            }
            t = make_tag(language::Tag { lang_id: id })
        }
        let mutable w = 1.0
        if weight != "" {
            weight = consume(weight, 'q')
            weight = consume(weight, '=')
            {
                (w, err) = strconv::parse_float(weight, 32)
                if err != nil {
                    return (nil, nil, err_invalid_weight)
                }
            }
            if w <= 0 {
                continue
            }
        }
        tag = tag.appending(t)
        q = q.appending(w as float32)
    }
    sort::stable(&TagSort { tag: tag, q: q })
    return (tag, q, nil)
}

// consume removes a leading token c from s and returns the result or the empty
// string if there is no such token.
function consume(s: string, c: byte) -> string {
    if s == "" or s[0] != c {
        return ""
    }
    return strings::trim_space(s[1..])
}

function split(s: string, c: byte) -> (string, string) {
    {
        let i = strings::index_byte(s, c)
        if i >= 0 {
            return (strings::trim_space(s[..<i]), strings::trim_space(s[i + 1..]))
        }
    }
    return (strings::trim_space(s), "")
}

// Add hack mapping to deal with a small number of cases that occur
// in Accept-Language (with reasonable frequency).
let accept_fallback = { "english": EN, "deutsch": DE, "italian": IT, "french": FR, "*": MUL }

struct TagSort {
    tag: [Tag],
    q: [float32],
}

export function (s: &TagSort).len() -> integer {
    return s.q.length()
}

export function (s: &TagSort).less(i: integer, j: integer) -> boolean {
    return s.q[i] > s.q[j]
}

export function (mutable s: &TagSort).swap(i: integer, j: integer) {
    (s.tag[i], s.tag[j]) = (s.tag[j], s.tag[i])
    (s.q[i], s.q[j]) = (s.q[j], s.q[i])
}
