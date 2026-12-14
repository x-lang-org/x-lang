// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go run gen.go -output tables.go

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/language/language.go
module language

import strings
import "golang.org/x/text/internal/language"
import "golang.org/x/text/internal/language/compact"

// Tag represents a BCP 47 language tag. It is used to specify an instance of a
// specific language or locale. All language tag values are guaranteed to be
// well-formed.
export type Tag = compact::Tag

function make_tag(t: language::Tag) -> Tag {
    return compact::make(t) as Tag
}

function (t: &Tag).tag() -> language::Tag {
    return (t as &compact::Tag).tag()
}

function (t: &Tag).is_compact() -> boolean {
    return (t as &compact::Tag).is_compact()
}

// TODO: improve performance.
function (mutable t: &Tag).lang() -> language::Language {
    return t.tag().lang_id
}

function (mutable t: &Tag).region_inner() -> language::Region {
    return t.tag().region_id
}

function (mutable t: &Tag).script_inner() -> language::Script {
    return t.tag().script_id
}

// make is a convenience wrapper for Parse that omits the error.
// In case of an error, a sensible default is returned.
export function make(s: string) -> Tag {
    return DEFAULT.make(s)
}

// CanonType.make is a convenience wrapper for c.Parse that omits the error.
// In case of an error, a sensible default is returned.
export function (c: CanonType).make(s: string) -> Tag {
    let (t, _) = c.parse(s)
    return t
}

// Tag.raw returns the raw base language, script and region, without making an
// attempt to infer their values.
export function (mutable t: Tag).raw() -> (Base, Script, Region) {
    let tt = t.tag()
    return (Base { lang_id: tt.lang_id }, Script { script_id: tt.script_id }, Region { region_id: tt.region_id })
}

// Tag.is_root returns true if t is equal to language "und".
export function (t: Tag).is_root() -> boolean {
    return (t as compact::Tag).is_root()
}

// CanonType can be used to enable or disable various types of canonicalization.
export type CanonType = integer

// Replace deprecated base languages with their preferred replacements.
export const DEPRECATED_BASE: CanonType = 1

// Replace deprecated scripts with their preferred replacements.
export const DEPRECATED_SCRIPT: CanonType = 2

// Replace deprecated regions with their preferred replacements.
export const DEPRECATED_REGION: CanonType = 4

// Remove redundant scripts.
export const SUPPRESS_SCRIPT: CanonType = 8

// Normalize legacy encodings. This includes legacy languages defined in
// CLDR as well as bibliographic codes defined in ISO-639.
export const LEGACY: CanonType = 16

// Map the dominant language of a macro language group to the macro language
// subtag. For example cmn -> zh.
export const MACRO: CanonType = 32

// The CLDR flag should be used if full compatibility with CLDR is required.
// There are a few cases where language.Tag may differ from CLDR. To follow all
// of CLDR's suggestions, use All|CLDR.
export const CLDR: CanonType = 64

// RAW can be used to Compose or Parse without Canonicalization.
export const RAW: CanonType = 0

// Replace all deprecated tags with their preferred replacements.
export const DEPRECATED = DEPRECATED_BASE | DEPRECATED_SCRIPT | DEPRECATED_REGION

// All canonicalizations recommended by BCP 47.
export const BCP47 = DEPRECATED | SUPPRESS_SCRIPT

// ALL canonicalizations.
export const ALL = BCP47 | LEGACY | MACRO

// DEFAULT is the canonicalization used by Parse, Make and Compose. To
// preserve as much information as possible, canonicalizations that remove
// potentially valuable information are not included. The Matcher is
// designed to recognize similar tags that would be the same if
// they were canonicalized using All.
export const DEFAULT = DEPRECATED | LEGACY

const CANON_LANG = DEPRECATED_BASE | LEGACY | MACRO

// canonicalize returns the canonicalized equivalent of the tag and
// whether there was any change.
function canonicalize(c: CanonType, mutable t: language::Tag) -> (language::Tag, boolean) {
    if c == RAW {
        return (t, false)
    }
    let mutable changed = false
    if c & SUPPRESS_SCRIPT != 0 {
        if t.lang_id.suppress_script() == t.script_id {
            t.script_id = 0
            changed = true
        }
    }
    if c & CANON_LANG != 0 {
        loop {
            {
                let (l, alias_type) = t.lang_id.canonicalize()
                if l != t.lang_id {
                    when alias_type is {
                        language::LEGACY => {
                            if c & LEGACY != 0 {
                                if t.lang_id == SH and t.script_id == 0 {
                                    t.script_id = LATN
                                }
                                t.lang_id = l
                                changed = true
                            }
                        }
                        language::MACRO => {
                            if c & MACRO != 0 {
                                if c & CLDR == 0 or t.lang_id != NB {
                                    changed = true
                                    t.lang_id = l
                                }
                            }
                        }
                        language::DEPRECATED => {
                            if c & DEPRECATED_BASE != 0 {
                                if t.lang_id == MO and t.region_id == 0 {
                                    t.region_id = MD
                                }
                                t.lang_id = l
                                changed = true
                                continue
                            }
                        }
                    }
                } else if c & LEGACY != 0 and t.lang_id == NO_inner and c & CLDR != 0 {
                    t.lang_id = NB
                    changed = true
                }
            }
            break
        }
    }
    if c & DEPRECATED_SCRIPT != 0 {
        if t.script_id == QAAI {
            changed = true
            t.script_id = ZINH
        }
    }
    if c & DEPRECATED_REGION != 0 {
        {
            let r = t.region_id.canonicalize()
            if r != t.region_id {
                changed = true
                t.region_id = r
            }
        }
    }
    return (t, changed)
}

// CanonType.canonicalize returns the canonicalized equivalent of the tag.
export function (c: CanonType).canonicalize(mutable t: Tag) -> (Tag, Error) {
    if t.is_compact() {
        {
            let (_, changed) = canonicalize(c, (t as compact::Tag).tag())
            if not changed {
                return (t, nil)
            }
        }
    }
    {
        let (mutable tag, changed) = canonicalize(c, t.tag())
        if changed {
            tag.remake_string()
            return (make_tag(tag), nil)
        }
    }
    return (t, nil)
}

// Confidence indicates the level of certainty for a given return value.
// For example, Serbian may be written in Cyrillic or Latin script.
// The confidence level indicates whether a value was explicitly specified,
// whether it is typically the only possible value, or whether there is
// an ambiguity.
export type Confidence = integer

export const NO: Confidence = 0

export const LOW: Confidence = 1

export const HIGH: Confidence = 2

export const EXACT: Confidence = 3

let conf_name = ["No", "Low", "High", "Exact"]

export function (c: Confidence).string() -> string {
    return conf_name[c]
}

// Tag.string returns the canonical string representation of the language tag.
export function (mutable t: Tag).string() -> string {
    return t.tag().string()
}

// Tag.marshal_text implements encoding.TextMarshaler.
export function (mutable t: Tag).marshal_text() -> ([byte], Error) {
    return t.tag().marshal_text()
}

// Tag.unmarshal_text implements encoding.TextUnmarshaler.
export function (mutable t: &Tag).unmarshal_text(text: [byte]) -> Error {
    let mutable tag = language::Tag {}
    let err = tag.unmarshal_text(text)
    *t = make_tag(tag)
    return err
}

// Tag.base returns the base language of the language tag. If the base language is
// unspecified, an attempt will be made to infer it from the context.
// It uses a variant of CLDR's Add Likely Subtags algorithm. This is subject to change.
export function (mutable t: Tag).base() -> (Base, Confidence) {
    {
        let b = t.lang()
        if b != 0 {
            return (Base { lang_id: b }, EXACT)
        }
    }
    let tt = t.tag()
    let mutable c = HIGH
    if tt.script_id == 0 and not tt.region_id.is_country() {
        c = LOW
    }
    {
        let (tag, err) = tt.maximize()
        if err == nil and tag.lang_id != 0 {
            return (Base { lang_id: tag.lang_id }, c)
        }
    }
    return (Base { lang_id: 0 }, NO)
}

// Tag.script infers the script for the language tag. If it was not explicitly given, it will infer
// a most likely candidate.
// If more than one script is commonly used for a language, the most likely one
// is returned with a low confidence indication. For example, it returns (Cyrl, Low)
// for Serbian.
// If a script cannot be inferred (Zzzz, No) is returned. We do not use Zyyy (undetermined)
// as one would suspect from the IANA registry for BCP 47. In a Unicode context Zyyy marks
// common characters (like 1, 2, 3, '.', etc.) and is therefore more like multiple scripts.
// See https://www.unicode.org/reports/tr24/#Values for more details. Zzzz is also used for
// unknown value in CLDR.  (Zzzz, Exact) is returned if Zzzz was explicitly specified.
// Note that an inferred script is never guaranteed to be the correct one. Latin is
// almost exclusively used for Afrikaans, but Arabic has been used for some texts
// in the past.  Also, the script that is commonly used may change over time.
// It uses a variant of CLDR's Add Likely Subtags algorithm. This is subject to change.
export function (mutable t: Tag).script() -> (Script, Confidence) {
    {
        let scr = t.script_inner()
        if scr != 0 {
            return (Script { script_id: scr }, EXACT)
        }
    }
    let mutable tt = t.tag()
    let mutable sc = ZZZZ as language::Script
    let mutable c = NO
    {
        let scr = tt.lang_id.suppress_script()
        if scr != 0 {
            if tt.region_id == 0 {
                return (Script { script_id: scr }, HIGH)
            }
            (sc, c) = (scr, HIGH)
        }
    }
    {
        let (tag, err) = tt.maximize()
        if err == nil {
            if tag.script_id != sc {
                (sc, c) = (tag.script_id, LOW)
            }
        } else {
            (tt, _) = canonicalize(DEPRECATED | MACRO, tt)
            {
                let (tag, err) = tt.maximize()
                if err == nil and tag.script_id != sc {
                    (sc, c) = (tag.script_id, LOW)
                }
            }
        }
    }
    return (Script { script_id: sc }, c)
}

// Tag.region returns the region for the language tag. If it was not explicitly given, it will
// infer a most likely candidate from the context.
// It uses a variant of CLDR's Add Likely Subtags algorithm. This is subject to change.
export function (mutable t: Tag).region() -> (Region, Confidence) {
    {
        let r = t.region_inner()
        if r != 0 {
            return (Region { region_id: r }, EXACT)
        }
    }
    let mutable tt = t.tag()
    {
        let (tt, err) = tt.maximize()
        if err == nil {
            return (Region { region_id: tt.region_id }, LOW)
        }
    }
    (tt, _) = canonicalize(DEPRECATED | MACRO, tt)
    {
        let (tag, err) = tt.maximize()
        if err == nil {
            return (Region { region_id: tag.region_id }, LOW)
        }
    }
    return (Region { region_id: ZZ }, NO)
}

// Tag.variants returns the variants specified explicitly for this language tag.
// or nil if no variant was specified.
export function (mutable t: Tag).variants() -> [Variant] {
    if not (t as compact::Tag).may_have_variants() {
        return nil
    }
    let mutable v: [Variant] = []
    let mutable x = ""
    let mutable str = t.tag().variants()
    while str != "" {
        (x, str) = next_token(str)
        v = v.appending(Variant { variant: x })
    }
    return v
}

// Tag.parent returns the CLDR parent of t. In CLDR, missing fields in data for a
// specific language are substituted with fields from the parent language.
// The parent for a language may change for newer versions of CLDR.
// Parent returns a tag for a less specific language that is mutually
// intelligible or Und if there is no such language. This may not be the same as
// simply stripping the last BCP 47 subtag. For instance, the parent of "zh-TW"
// is "zh-Hant", and the parent of "zh-Hant" is "und".
export function (t: Tag).parent() -> Tag {
    return (t as compact::Tag).parent() as Tag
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

// Extension is a single BCP 47 extension.
export struct Extension {
    s: string,
}

// Extension.string returns the string representation of the extension, including the
// type tag.
export function (e: Extension).string() -> string {
    return e.s
}

// parse_extension parses s as an extension and returns it on success.
export function parse_extension(s: string) -> (Extension, Error) {
    let mutable err: Error = nil
    let mutable ext: string = ""
    (ext, err) = language::parse_extension(s)
    return (Extension { s: ext }, err)
}

// Extension.type returns the one-byte extension type of e. It returns 0 for the zero
// exception.
export function (e: Extension).type() -> byte {
    if e.s == "" {
        return 0
    }
    return e.s[0]
}

// Extension.tokens returns the list of tokens of e.
export function (e: Extension).tokens() -> [string] {
    return strings::split(e.s, "-")
}

// Tag.extension returns the extension of type x for tag t. It will return
// false for ok if t does not have the requested extension. The returned
// extension will be invalid in this case.
export function (mutable t: Tag).extension(x: byte) -> (Extension, boolean) {
    let mutable ok: boolean = false
    if not (t as compact::Tag).may_have_extensions() {
        return (Extension {}, false)
    }
    let mutable e: string = ""
    (e, ok) = t.tag().extension(x)
    return (Extension { s: e }, ok)
}

// Tag.extensions returns all extensions of t.
export function (mutable t: Tag).extensions() -> [Extension] {
    if not (t as compact::Tag).may_have_extensions() {
        return nil
    }
    let mutable e: [Extension] = []
    for ext in t.tag().extensions() {
        e = e.appending(Extension { s: ext })
    }
    return e
}

// Tag.type_for_key returns the type associated with the given key, where key and type
// are of the allowed values defined for the Unicode locale extension ('u') in
// https://www.unicode.org/reports/tr35/#Unicode_Language_and_Locale_Identifiers.
// TypeForKey will traverse the inheritance chain to get the correct value.
// If there are multiple types associated with a key, only the first will be
// returned. If there is no type associated with a key, it returns the empty
// string.
export function (mutable t: Tag).type_for_key(key: string) -> string {
    if not (t as compact::Tag).may_have_extensions() {
        if key != "rg" and key != "va" {
            return ""
        }
    }
    return t.tag().type_for_key(key)
}

// Tag.set_type_for_key returns a new Tag with the key set to type, where key and type
// are of the allowed values defined for the Unicode locale extension ('u') in
// https://www.unicode.org/reports/tr35/#Unicode_Language_and_Locale_Identifiers.
// An empty value removes an existing pair with the same key.
export function (mutable t: Tag).set_type_for_key(key: string, value: string) -> (Tag, Error) {
    let (tt, err) = t.tag().set_type_for_key(key, value)
    return (make_tag(tt), err)
}

// NUM_COMPACT_TAGS is the number of compact tags. The maximum tag is
// NumCompactTags-1.
export const NUM_COMPACT_TAGS = compact::NUM_COMPACT_TAGS

// compact_index returns an index, where 0 <= index < NumCompactTags, for tags
// for which data exists in the text repository.The index will change over time
// and should not be stored in persistent storage. If t does not match a compact
// index, exact will be false and the compact index will be returned for the
// first match after repeatedly taking the Parent of t.
export function compact_index(t: Tag) -> (integer, boolean) {
    let mutable exact: boolean = false
    let mutable id: compact::ID = 0
    (id, exact) = compact::language_id(t as compact::Tag)
    return (id as integer, exact)
}

let root = language::Tag {}

// Base is an ISO 639 language code, used for encoding the base language
// of a language tag.
export struct Base {
    lang_id: language::Language,
}

// parse_base parses a 2- or 3-letter ISO 639 code.
// It returns a ValueError if s is a well-formed but unknown language identifier
// or another error if another error occurred.
export function parse_base(s: string) -> (Base, Error) {
    let (l, err) = language::parse_base(s)
    return (Base { lang_id: l }, err)
}

// Base.string returns the BCP 47 representation of the base language.
export function (b: Base).string() -> string {
    return b.lang_id.string()
}

// Base.iso3 returns the ISO 639-3 language code.
export function (b: Base).iso3() -> string {
    return b.lang_id.iso3()
}

// Base.is_private_use reports whether this language code is reserved for private use.
export function (b: Base).is_private_use() -> boolean {
    return b.lang_id.is_private_use()
}

// Script is a 4-letter ISO 15924 code for representing scripts.
// It is idiomatically represented in title case.
export struct Script {
    script_id: language::Script,
}

// parse_script parses a 4-letter ISO 15924 code.
// It returns a ValueError if s is a well-formed but unknown script identifier
// or another error if another error occurred.
export function parse_script(s: string) -> (Script, Error) {
    let (sc, err) = language::parse_script(s)
    return (Script { script_id: sc }, err)
}

// Script.string returns the script code in title case.
// It returns "Zzzz" for an unspecified script.
export function (s: Script).string() -> string {
    return s.script_id.string()
}

// Script.is_private_use reports whether this script code is reserved for private use.
export function (s: Script).is_private_use() -> boolean {
    return s.script_id.is_private_use()
}

// Region is an ISO 3166-1 or UN M.49 code for representing countries and regions.
export struct Region {
    region_id: language::Region,
}

// encode_m49 returns the Region for the given UN M.49 code.
// It returns an error if r is not a valid code.
export function encode_m49(r: integer) -> (Region, Error) {
    let (rid, err) = language::encode_m49(r)
    return (Region { region_id: rid }, err)
}

// parse_region parses a 2- or 3-letter ISO 3166-1 or a UN M.49 code.
// It returns a ValueError if s is a well-formed but unknown region identifier
// or another error if another error occurred.
export function parse_region(s: string) -> (Region, Error) {
    let (r, err) = language::parse_region(s)
    return (Region { region_id: r }, err)
}

// Region.string returns the BCP 47 representation for the region.
// It returns "ZZ" for an unspecified region.
export function (r: Region).string() -> string {
    return r.region_id.string()
}

// Region.iso3 returns the 3-letter ISO code of r.
// Note that not all regions have a 3-letter ISO code.
// In such cases this method returns "ZZZ".
export function (r: Region).iso3() -> string {
    return r.region_id.iso3()
}

// Region.m49 returns the UN M.49 encoding of r, or 0 if this encoding
// is not defined for r.
export function (r: Region).m49() -> integer {
    return r.region_id.m49()
}

// Region.is_private_use reports whether r has the ISO 3166 User-assigned status. This
// may include private-use tags that are assigned by CLDR and used in this
// implementation. So IsPrivateUse and IsCountry can be simultaneously true.
export function (r: Region).is_private_use() -> boolean {
    return r.region_id.is_private_use()
}

// Region.is_country returns whether this region is a country or autonomous area. This
// includes non-standard definitions from CLDR.
export function (r: Region).is_country() -> boolean {
    return r.region_id.is_country()
}

// Region.is_group returns whether this region defines a collection of regions. This
// includes non-standard definitions from CLDR.
export function (r: Region).is_group() -> boolean {
    return r.region_id.is_group()
}

// Region.contains returns whether Region c is contained by Region r. It returns true
// if c == r.
export function (r: Region).contains(c: Region) -> boolean {
    return r.region_id.contains(c.region_id)
}

// Region.tld returns the country code top-level domain (ccTLD). UK is returned for GB.
// In all other cases it returns either the region itself or an error.
// This method may return an error for a region for which there exists a
// canonical form with a ccTLD. To get that ccTLD canonicalize r first. The
// region will already be canonicalized it was obtained from a Tag that was
// obtained using any of the default methods.
export function (r: Region).tld() -> (Region, Error) {
    let (tld, err) = r.region_id.tld()
    return (Region { region_id: tld }, err)
}

// Region.canonicalize returns the region or a possible replacement if the region is
// deprecated. It will not return a replacement for deprecated regions that
// are split into multiple regions.
export function (r: Region).canonicalize() -> Region {
    return Region { region_id: r.region_id.canonicalize() }
}

// Variant represents a registered variant of a language as defined by BCP 47.
export struct Variant {
    variant: string,
}

// parse_variant parses and returns a Variant. An error is returned if s is not
// a valid variant.
export function parse_variant(s: string) -> (Variant, Error) {
    let (v, err) = language::parse_variant(s)
    return (Variant { variant: v.string() }, err)
}

// Variant.string returns the string representation of the variant.
export function (v: Variant).string() -> string {
    return v.variant
}
