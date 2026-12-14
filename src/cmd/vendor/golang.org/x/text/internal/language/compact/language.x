// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go run gen.go gen_index.go -output tables.go
//go:generate go run gen_parents.go

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/internal/language/compact/language.go
module compact

import strings
import "golang.org/x/text/internal/language"

// Tag represents a BCP 47 language tag. It is used to specify an instance of a
// specific language or locale. All language tag values are guaranteed to be
// well-formed.
export struct Tag {
    language: ID,
    locale: ID,
    full: FullTag,
}

const UND = 0

interface FullTag {
    function is_root() -> boolean
    function parent() -> language::Tag
}

// make a compact Tag from a fully specified internal language Tag.
export function make(mutable t: language::Tag) -> Tag {
    let mutable tag = Tag {}
    {
        let region = t.type_for_key("rg")
        if region.length() == 6 and region[2..] == "zzzz" {
            {
                let (r, err) = language::parse_region(region[..<2])
                if err == nil {
                    let t_full = t
                    (t, _) = t.set_type_for_key("rg", "")
                    let mutable exact1: boolean = false
                    let mutable exact2: boolean = false
                    (tag.language, exact1) = from_tag(t)
                    t.region_id = r
                    (tag.locale, exact2) = from_tag(t)
                    if not exact1 or not exact2 {
                        tag.full = t_full
                    }
                    return tag
                }
            }
        }
    }
    let (lang, ok) = from_tag(t)
    tag.language = lang
    tag.locale = lang
    if not ok {
        tag.full = t
    }
    return tag
}

// Tag.tag returns an internal language Tag version of this tag.
export function (t: Tag).tag() -> language::Tag {
    if t.full != nil {
        return assert_as<language::Tag>(t.full)
    }
    let mutable tag = t.language.tag()
    if t.language != t.locale {
        let loc = t.locale.tag()
        (tag, _) = tag.set_type_for_key("rg", strings::to_lower(loc.region_id.string()) + "zzzz")
    }
    return tag
}

// Tag.is_compact reports whether this tag is fully defined in terms of ID.
export function (t: &Tag).is_compact() -> boolean {
    return t.full == nil
}

// Tag.may_have_variants reports whether a tag may have variants. If it returns false
// it is guaranteed the tag does not have variants.
export function (t: Tag).may_have_variants() -> boolean {
    return t.full != nil or t.language as integer >= core_tags.length()
}

// Tag.may_have_extensions reports whether a tag may have extensions. If it returns
// false it is guaranteed the tag does not have them.
export function (t: Tag).may_have_extensions() -> boolean {
    return t.full != nil or t.language as integer >= core_tags.length() or t.language != t.locale
}

// Tag.is_root returns true if t is equal to language "und".
export function (t: Tag).is_root() -> boolean {
    if t.full != nil {
        return t.full.is_root()
    }
    return t.language == UND
}

// Tag.parent returns the CLDR parent of t. In CLDR, missing fields in data for a
// specific language are substituted with fields from the parent language.
// The parent for a language may change for newer versions of CLDR.
export function (t: Tag).parent() -> Tag {
    if t.full != nil {
        return make(t.full.parent())
    }
    if t.language != t.locale {
        return Tag { language: t.language, locale: t.language }
    }
    let (lang, _) = from_tag(t.language.tag().parent())
    return Tag { language: lang, locale: lang }
}

// next_token returns token t and the rest of the string.
function next_token(s: string) -> (string, string) {
    let mutable p = strings::index(s[1..], "-")
    if p == -1 {
        return (s[1..], "")
    }
    p += 1
    return (s[1..<p], s[p..])
}

// language_id returns an index, where 0 <= index < NumCompactTags, for tags
// for which data exists in the text repository.The index will change over time
// and should not be stored in persistent storage. If t does not match a compact
// index, exact will be false and the compact index will be returned for the
// first match after repeatedly taking the Parent of t.
export function language_id(t: Tag) -> (ID, boolean) {
    return (t.language, t.full == nil)
}

// regional_id returns the ID for the regional variant of this tag. This index is
// used to indicate region-specific overrides, such as default currency, default
// calendar and week data, default time cycle, and default measurement system
// and unit preferences.
// For instance, the tag en-GB-u-rg-uszzzz specifies British English with US
// settings for currency, number formatting, etc. The CompactIndex for this tag
// will be that for en-GB, while the RegionalID will be the one corresponding to
// en-US.
export function regional_id(t: Tag) -> (ID, boolean) {
    return (t.locale, t.full == nil)
}

// Tag.language_tag returns t stripped of regional variant indicators.
// At the moment this means it is stripped of a regional and variant subtag "rg"
// and "va" in the "u" extension.
export function (t: Tag).language_tag() -> Tag {
    if t.full == nil {
        return Tag { language: t.language, locale: t.language }
    }
    let tt = t.tag()
    tt.set_type_for_key("rg", "")
    tt.set_type_for_key("va", "")
    return make(tt)
}

// Tag.regional_tag returns the regional variant of the tag.
// At the moment this means that the region is set from the regional subtag
// "rg" in the "u" extension.
export function (t: Tag).regional_tag() -> Tag {
    let rt = Tag { language: t.locale, locale: t.locale }
    if t.full == nil {
        return rt
    }
    let mutable b = language::Builder {}
    let tag = t.tag()
    b.set_tag(t.locale.tag())
    {
        let v = tag.variants()
        if v != "" {
            for v in strings::split(v, "-") {
                b.add_variant(v)
            }
        }
    }
    for e in tag.extensions() {
        b.add_ext(e)
    }
    return t
}

// from_tag reports closest matching ID for an internal language Tag.
export function from_tag(mutable t: language::Tag) -> (ID, boolean) {
    let mutable exact: boolean = false
    exact = true
    let (b, s, r) = t.raw()
    if t.has_string() {
        if t.is_private_use() {
            return (0, false)
        }
        let mutable has_extra = false
        if t.has_variants() {
            if t.has_extensions() {
                let mutable build = language::Builder {}
                build.set_tag(language::Tag { lang_id: b, script_id: s, region_id: r })
                build.add_variant(t.variants())
                exact = false
                t = build.make()
            }
            has_extra = true
        } else {
            {
                let (_, ok) = t.extension('u')
                if ok {
                    let old = t
                    let variant = t.type_for_key("va")
                    t = language::Tag { lang_id: b, script_id: s, region_id: r }
                    if variant != "" {
                        (t, _) = t.set_type_for_key("va", variant)
                        has_extra = true
                    }
                    exact = old == t
                } else {
                    exact = false
                }
            }
        }
        if has_extra {
            for (i, s) in special_tags {
                if s == t {
                    return ((i + core_tags.length()) as ID, exact)
                }
            }
            exact = false
        }
    }
    {
        let (x, ok) = get_core_index(t)
        if ok {
            return (x, exact)
        }
    }
    exact = false
    if r != 0 and s == 0 {
        let (t, _) = t.maximize()
        {
            let (x, ok) = get_core_index(t)
            if ok {
                return (x, exact)
            }
        }
    }
    {
        t = t.parent()
        while t != root {
            {
                let (x, ok) = get_core_index(t)
                if ok {
                    return (x, exact)
                }
            }
            t = t.parent()
        }
    }
    return (0, exact)
}

let root = language::Tag {}
