// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:generate go run gen.go gen_common.go -output tables.go

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/internal/language/language.go
module language

import errors
import fmt
import strings

// MAX_CORE_SIZE is the maximum size of a BCP 47 tag without variants and
// extensions. Equals max lang (3) + script (4) + max reg (3) + 2 dashes.
const MAX_CORE_SIZE = 12

// MAX99TH_PERCENTILE_SIZE is a somewhat arbitrary buffer size that presumably
// is large enough to hold at least 99% of the BCP 47 tags.
const MAX99TH_PERCENTILE_SIZE = 32

// MAX_SIMPLE_U_EXTENSION_SIZE is the maximum size of a -u extension with one
// key-type pair. Equals len("-u-") + key (2) + dash + max value (8).
const MAX_SIMPLE_U_EXTENSION_SIZE = 14

// Tag represents a BCP 47 language tag. It is used to specify an instance of a
// specific language or locale. All language tag values are guaranteed to be
// well-formed. The zero value of Tag is Und.
export struct Tag {
    export lang_id: Language,
    export region_id: Region,
    export script_id: Script,
    p_variant: byte,
    p_ext: uint16,
    str: string,
}

// make is a convenience wrapper for Parse that omits the error.
// In case of an error, a sensible default is returned.
export function make(s: string) -> Tag {
    let (t, _) = parse(s)
    return t
}

// Tag.raw returns the raw base language, script and region, without making an
// attempt to infer their values.
// TODO: consider removing
export function (t: Tag).raw() -> (Language, Script, Region) {
    return (t.lang_id, t.script_id, t.region_id)
}

// Tag.equal_tags compares language, script and region subtags only.
function (t: Tag).equal_tags(a: Tag) -> boolean {
    return t.lang_id == a.lang_id and t.script_id == a.script_id and t.region_id == a.region_id
}

// Tag.is_root returns true if t is equal to language "und".
export function (t: Tag).is_root() -> boolean {
    if t.p_variant as integer < t.str.length() {
        return false
    }
    return t.equal_tags(und)
}

// Tag.is_private_use reports whether the Tag consists solely of an IsPrivateUse use
// tag.
export function (t: Tag).is_private_use() -> boolean {
    return t.str != "" and t.p_variant == 0
}

// Tag.remake_string is used to update t.str in case lang, script or region changed.
// It is assumed that pExt and pVariant still point to the start of the
// respective parts.
export function (mutable t: &Tag).remake_string() {
    if t.str == "" {
        return
    }
    let mutable extra = t.str[t.p_variant..]
    if t.p_variant > 0 {
        extra = extra[1..]
    }
    if t.equal_tags(und) and strings::has_prefix(extra, "x-") {
        t.str = extra
        t.p_variant = 0
        t.p_ext = 0
        return
    }
    let buf: [byte; MAX99TH_PERCENTILE_SIZE] = ([byte; 32])::zero()
    let mutable b = buf[..<t.gen_core_bytes(buf[..])]
    if extra != "" {
        let diff = b.length() - (t.p_variant as integer)
        b = b.appending('-')
        b = b.extend(extra)
        t.p_variant = ((t.p_variant as integer) + diff) as uint8
        t.p_ext = ((t.p_ext as integer) + diff) as uint16
    } else {
        t.p_variant = b.length() as uint8
        t.p_ext = b.length() as uint16
    }
    t.str = b as string
}

// Tag.gen_core_bytes writes a string for the base languages, script and region tags
// to the given buffer and returns the number of bytes written. It will never
// write more than maxCoreSize bytes.
function (t: &Tag).gen_core_bytes(buf: [byte]) -> integer {
    let mutable n = t.lang_id.string_to_buf(buf[..])
    if t.script_id != 0 {
        n += buf[n..].copy_from("-")
        n += buf[n..].copy_from(t.script_id.string())
    }
    if t.region_id != 0 {
        n += buf[n..].copy_from("-")
        n += buf[n..].copy_from(t.region_id.string())
    }
    return n
}

// Tag.string returns the canonical string representation of the language tag.
export function (mutable t: Tag).string() -> string {
    if t.str != "" {
        return t.str
    }
    if t.script_id == 0 and t.region_id == 0 {
        return t.lang_id.string()
    }
    let buf = ([byte; MAX_CORE_SIZE])::zero()
    return buf[..<t.gen_core_bytes(buf[..])] as string
}

// Tag.marshal_text implements encoding.TextMarshaler.
export function (mutable t: Tag).marshal_text() -> ([byte], Error) {
    let mutable text: [byte] = nil
    if t.str != "" {
        text = text.extend(t.str)
    } else if t.script_id == 0 and t.region_id == 0 {
        text = text.extend(t.lang_id.string())
    } else {
        let buf = ([byte; MAX_CORE_SIZE])::zero()
        text = buf[..<t.gen_core_bytes(buf[..])]
    }
    return (text, nil)
}

// Tag.unmarshal_text implements encoding.TextUnmarshaler.
export function (mutable t: &Tag).unmarshal_text(text: [byte]) -> Error {
    let (tag, err) = parse(text as string)
    *t = tag
    return err
}

// Tag.variants returns the part of the tag holding all variants or the empty string
// if there are no variants defined.
export function (t: Tag).variants() -> string {
    if t.p_variant == 0 {
        return ""
    }
    return t.str[t.p_variant..<t.p_ext]
}

// Tag.variant_or_private_use_tags returns variants or private use tags.
export function (t: Tag).variant_or_private_use_tags() -> string {
    if t.p_ext > 0 {
        return t.str[t.p_variant..<t.p_ext]
    }
    return t.str[t.p_variant..]
}

// Tag.has_string reports whether this tag defines more than just the raw
// components.
export function (t: Tag).has_string() -> boolean {
    return t.str != ""
}

// Tag.parent returns the CLDR parent of t. In CLDR, missing fields in data for a
// specific language are substituted with fields from the parent language.
// The parent for a language may change for newer versions of CLDR.
export function (mutable t: Tag).parent() -> Tag {
    if t.str != "" {
        let (b, s, r) = t.raw()
        t = Tag { lang_id: b, script_id: s, region_id: r }
        if t.region_id == 0 and t.script_id != 0 and t.lang_id != 0 {
            let (base, _) = add_tags(Tag { lang_id: t.lang_id })
            if base.script_id == t.script_id {
                return Tag { lang_id: t.lang_id }
            }
        }
        return t
    }
    if t.lang_id != 0 {
        if t.region_id != 0 {
            let mutable max_script = t.script_id
            if max_script == 0 {
                let (max, _) = add_tags(t)
                max_script = max.script_id
            }
            for i in 0..<parents.length() {
                if parents[i].lang as Language == t.lang_id and parents[i].max_script as Script == max_script {
                    for r in parents[i].from_region {
                        if r as Region == t.region_id {
                            return Tag { lang_id: t.lang_id, script_id: parents[i].script as Script, region_id: parents[i].to_region as Region }
                        }
                    }
                }
            }
            let (base, _) = add_tags(Tag { lang_id: t.lang_id })
            if base.script_id != max_script {
                return Tag { lang_id: t.lang_id, script_id: max_script }
            }
            return Tag { lang_id: t.lang_id }
        } else if t.script_id != 0 {
            let (base, _) = add_tags(Tag { lang_id: t.lang_id })
            if base.script_id != t.script_id {
                return und
            }
            return Tag { lang_id: t.lang_id }
        }
    }
    return und
}

// parse_extension parses s as an extension and returns it on success.
export function parse_extension(s: string) -> (string, Error) {
    let mutable ext: string = ""
    _ = ext
    let mutable err: Error = nil
    _ = err
    defer function() {
        if recover() != nil {
            ext = ""
            err = err_syntax
        }
    }()
    let mutable scan = make_scanner_string(s)
    let mutable end: integer = 0
    {
        let n = scan.token.length()
        if n != 1 {
            return ("", err_syntax)
        }
    }
    scan.to_lower(0, scan.b.length())
    end = parse_extension_inner(&scan)
    if end != s.length() {
        return ("", err_syntax)
    }
    return (scan.b as string, nil)
}

// Tag.has_variants reports whether t has variants.
export function (t: Tag).has_variants() -> boolean {
    return t.p_variant as uint16 < t.p_ext
}

// Tag.has_extensions reports whether t has extensions.
export function (t: Tag).has_extensions() -> boolean {
    return t.p_ext as integer < t.str.length()
}

// Tag.extension returns the extension of type x for tag t. It will return
// false for ok if t does not have the requested extension. The returned
// extension will be invalid in this case.
export function (t: Tag).extension(x: byte) -> (string, boolean) {
    {
        let mutable i = t.p_ext as integer
        while i < t.str.length() - 1 {
            let mutable ext: string = ""
            (i, ext) = get_extension(t.str, i)
            if ext[0] == x {
                return (ext, true)
            }
        }
    }
    return ("", false)
}

// Tag.extensions returns all extensions of t.
export function (t: Tag).extensions() -> [string] {
    let mutable e: [string] = []
    {
        let mutable i = t.p_ext as integer
        while i < t.str.length() - 1 {
            let mutable ext: string = ""
            (i, ext) = get_extension(t.str, i)
            e = e.appending(ext)
        }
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
export function (t: Tag).type_for_key(key: string) -> string {
    {
        let (_, start, end, _) = t.find_type_for_key(key)
        if end != start {
            let mutable s = t.str[start..<end]
            {
                let p = strings::index_byte(s, '-')
                if p >= 0 {
                    s = s[..<p]
                }
            }
            return s
        }
    }
    return ""
}

let err_private_use = errors::new("cannot set a key on a private use tag")

let err_invalid_arguments = errors::new("invalid key or type")

// Tag.set_type_for_key returns a new Tag with the key set to type, where key and type
// are of the allowed values defined for the Unicode locale extension ('u') in
// https://www.unicode.org/reports/tr35/#Unicode_Language_and_Locale_Identifiers.
// An empty value removes an existing pair with the same key.
export function (mutable t: Tag).set_type_for_key(key: string, value: string) -> (Tag, Error) {
    if t.is_private_use() {
        return (t, err_private_use)
    }
    if key.length() != 2 {
        return (t, err_invalid_arguments)
    }
    if value == "" {
        let (mutable start, sep, end, _) = t.find_type_for_key(key)
        if start != sep {
            when {
                t.str[start - 2] != '-' => {
                }
                end == t.str.length() | end + 2 < t.str.length() and t.str[end + 2] == '-' => {
                    start -= 2
                }
            }
            if start == t.p_variant as integer and end == t.str.length() {
                t.str = ""
                (t.p_variant, t.p_ext) = (0, 0)
            } else {
                t.str = fmt::sprintf("%s%s", t.str[..<start], t.str[end..])
            }
        }
        return (t, nil)
    }
    if value.length() < 3 or value.length() > 8 {
        return (t, err_invalid_arguments)
    }
    let mutable buf: [byte; MAX_CORE_SIZE + MAX_SIMPLE_U_EXTENSION_SIZE] = ([byte; 26])::zero()
    let mutable u_start: integer = 0
    if t.str == "" {
        u_start = t.gen_core_bytes(buf[..])
        buf[u_start] = '-'
        u_start += 1
    }
    let mutable b = buf[u_start..]
    b.copy_from("u-")
    b[2..].copy_from(key)
    b[4] = '-'
    b = b[..<5 + b[5..].copy_from(value)]
    let mutable scan = make_scanner(b)
    {
        parse_extensions(&scan)
        if scan.err != nil {
            return (t, scan.err)
        }
    }
    if t.str == "" {
        (t.p_variant, t.p_ext) = ((u_start - 1) as byte, (u_start - 1) as uint16)
        t.str = buf[..<u_start + b.length()] as string
    } else {
        let s = t.str
        let (start, sep, end, has_ext) = t.find_type_for_key(key)
        if start == sep {
            if has_ext {
                b = b[2..]
            }
            t.str = fmt::sprintf("%s-%s%s", s[..<sep], b, s[end..])
        } else {
            t.str = fmt::sprintf("%s-%s%s", s[..<start + 3], value, s[end..])
        }
    }
    return (t, nil)
}

// Tag.find_type_for_key returns the start and end position for the type corresponding
// to key or the point at which to insert the key-value pair if the type
// wasn't found. The hasExt return value reports whether an -u extension was present.
// Note: the extensions are typically very small and are likely to contain
// only one key-type pair.
function (t: Tag).find_type_for_key(key: string) -> (integer, integer, integer, boolean) {
    let mutable start: integer = 0
    let mutable sep: integer = 0
    let mutable end: integer = 0
    let mutable p = t.p_ext as integer
    if key.length() != 2 or p == t.str.length() or p == 0 {
        return (p, p, p, false)
    }
    let s = t.str
    {
        p += 1
        while s[p] != 'u' {
            if s[p] > 'u' {
                p -= 1
                return (p, p, p, false)
            }
            {
                p = next_extension(s, p)
                if p == s.length() {
                    return (s.length(), s.length(), s.length(), false)
                }
            }
            p += 1
        }
    }
    p += 1
    let mutable cur_key = ""
    loop {
        end = p
        {
            p += 1
            while p < s.length() and s[p] != '-' {
                p += 1
            }
        }
        let n = p - end - 1
        if n <= 2 and cur_key == key {
            if sep < end {
                sep += 1
            }
            return (start, sep, end, true)
        }
        when n is {
            0 | 1 => {
                return (end, end, end, true)
            }
            2 => {
                cur_key = s[end + 1..<p]
                if cur_key > key {
                    return (end, end, end, true)
                }
                start = end
                sep = p
            }
        }
    }
}

// parse_base parses a 2- or 3-letter ISO 639 code.
// It returns a ValueError if s is a well-formed but unknown language identifier
// or another error if another error occurred.
export function parse_base(s: string) -> (Language, Error) {
    let mutable l: Language = 0
    _ = l
    let mutable err: Error = nil
    _ = err
    defer function() {
        if recover() != nil {
            l = 0
            err = err_syntax
        }
    }()
    {
        let n = s.length()
        if n < 2 or 3 < n {
            return (0, err_syntax)
        }
    }
    let buf: [byte; 3] = ([byte; 3])::zero()
    return get_lang_id(buf[..<buf[..].copy_from(s)])
}

// parse_script parses a 4-letter ISO 15924 code.
// It returns a ValueError if s is a well-formed but unknown script identifier
// or another error if another error occurred.
export function parse_script(s: string) -> (Script, Error) {
    let mutable scr: Script = 0
    _ = scr
    let mutable err: Error = nil
    _ = err
    defer function() {
        if recover() != nil {
            scr = 0
            err = err_syntax
        }
    }()
    if s.length() != 4 {
        return (0, err_syntax)
    }
    let buf: [byte; 4] = ([byte; 4])::zero()
    return get_script_id(SCRIPT, buf[..<buf[..].copy_from(s)])
}

// encode_m49 returns the Region for the given UN M.49 code.
// It returns an error if r is not a valid code.
export function encode_m49(r: integer) -> (Region, Error) {
    return get_region_m49(r)
}

// parse_region parses a 2- or 3-letter ISO 3166-1 or a UN M.49 code.
// It returns a ValueError if s is a well-formed but unknown region identifier
// or another error if another error occurred.
export function parse_region(s: string) -> (Region, Error) {
    let mutable r: Region = 0
    _ = r
    let mutable err: Error = nil
    _ = err
    defer function() {
        if recover() != nil {
            r = 0
            err = err_syntax
        }
    }()
    {
        let n = s.length()
        if n < 2 or 3 < n {
            return (0, err_syntax)
        }
    }
    let buf: [byte; 3] = ([byte; 3])::zero()
    return get_region_id(buf[..<buf[..].copy_from(s)])
}

// Region.is_country returns whether this region is a country or autonomous area. This
// includes non-standard definitions from CLDR.
export function (r: Region).is_country() -> boolean {
    if r == 0 or r.is_group() or (r.is_private_use() and r != XK) {
        return false
    }
    return true
}

// Region.is_group returns whether this region defines a collection of regions. This
// includes non-standard definitions from CLDR.
export function (r: Region).is_group() -> boolean {
    if r == 0 {
        return false
    }
    return region_inclusion[r] as integer < region_containment.length()
}

// Region.contains returns whether Region c is contained by Region r. It returns true
// if c == r.
export function (r: Region).contains(c: Region) -> boolean {
    if r == c {
        return true
    }
    let g = region_inclusion[r]
    if g >= N_REGION_GROUPS {
        return false
    }
    let m = region_containment[g]
    let d = region_inclusion[c]
    let b = region_inclusion_bits[d]
    if d >= N_REGION_GROUPS {
        return b & m != 0
    }
    return b & ~m == 0
}

let err_no_tld = errors::new("language: region is not a valid ccTLD")

// Region.tld returns the country code top-level domain (ccTLD). UK is returned for GB.
// In all other cases it returns either the region itself or an error.
// This method may return an error for a region for which there exists a
// canonical form with a ccTLD. To get that ccTLD canonicalize r first. The
// region will already be canonicalized it was obtained from a Tag that was
// obtained using any of the default methods.
export function (mutable r: Region).tld() -> (Region, Error) {
    if r == GB {
        r = UK
    }
    if r.typ() & CC_TLD == 0 {
        return (0, err_no_tld)
    }
    return (r, nil)
}

// Region.canonicalize returns the region or a possible replacement if the region is
// deprecated. It will not return a replacement for deprecated regions that
// are split into multiple regions.
export function (r: Region).canonicalize() -> Region {
    {
        let cr = norm_region(r)
        if cr != 0 {
            return cr
        }
    }
    return r
}

// Variant represents a registered variant of a language as defined by BCP 47.
export struct Variant {
    export id: uint8,
    str: string,
}

// parse_variant parses and returns a Variant. An error is returned if s is not
// a valid variant.
export function parse_variant(mutable s: string) -> (Variant, Error) {
    let mutable v = Variant {}
    _ = v
    let mutable err: Error = nil
    _ = err
    defer function() {
        if recover() != nil {
            v = Variant {}
            err = err_syntax
        }
    }()
    s = strings::to_lower(s)
    {
        let (id, ok) = variant_index[s]
        if ok {
            return (Variant { id: id, str: s }, nil)
        }
    }
    return (Variant {}, new_value_error(s as [byte]))
}

// Variant.string returns the string representation of the variant.
export function (v: Variant).string() -> string {
    return v.str
}
