// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/cmd/vendor/golang.org/x/text/internal/language/lookup.x
module language

import bytes
import fmt
import sort
import strconv
import "golang.org/x/text/internal/tag"

// find_index tries to find the given tag in idx and returns a standardized error
// if it could not be found.
function find_index(idx: tag::Index, key: [byte], form: string) -> (integer, Error) {
    if not tag::fix_case(form, key) {
        return (0, err_syntax)
    }
    let i = idx.index(key)
    if i == -1 {
        return (0, new_value_error(key))
    }
    return (i, nil)
}

function search_uint(imap: [uint16], key: uint16) -> integer {
    return sort::search(imap.length(), function(i: integer) -> boolean {
        return imap[i] >= key
    })
}

export type Language = uint16

// get_lang_id returns the langID of s if s is a canonical subtag
// or langUnknown if s is not a canonical subtag.
function get_lang_id(s: [byte]) -> (Language, Error) {
    if s.length() == 2 {
        return get_lang_iso2(s)
    }
    return get_lang_iso3(s)
}

export function (id: Language).canonicalize() -> (Language, AliasType) {
    return norm_lang(id)
}

// norm_lang returns the mapped langID of id according to mapping m.
function norm_lang(id: Language) -> (Language, AliasType) {
    let k = sort::search(alias_map.length(), function(i: integer) -> boolean {
        return alias_map[i].from >= id as uint16
    })
    if k < alias_map.length() and alias_map[k].from == id as uint16 {
        return (alias_map[k].to as Language, alias_types[k])
    }
    return (id, ALIAS_TYPE_UNKNOWN)
}

// get_lang_iso2 returns the langID for the given 2-letter ISO language code
// or unknownLang if this does not exist.
function get_lang_iso2(s: [byte]) -> (Language, Error) {
    if not tag::fix_case("zz", s) {
        return (0, err_syntax)
    }
    {
        let i = LANG.index(s)
        if i != -1 and LANG.elem(i)[3] != 0 {
            return (i as Language, nil)
        }
    }
    return (0, new_value_error(s))
}

const BASE = 'z' - 'a' + 1

function str_to_int(s: [byte]) -> uint {
    let mutable v = 0 as uint
    {
        let mutable i = 0
        while i < s.length() {
            v *= BASE
            v += (s[i] - 'a') as uint
            i += 1
        }
    }
    return v
}

// converts the given integer to the original ASCII string passed to strToInt.
// s.length() must match the number of characters obtained.
function int_to_str(mutable v: uint, mutable s: [byte]) {
    {
        let mutable i = s.length() - 1
        while i >= 0 {
            s[i] = ((v % BASE) as byte) + 'a'
            v /= BASE
            i -= 1
        }
    }
}

// get_lang_iso3 returns the langID for the given 3-letter ISO language code
// or unknownLang if this does not exist.
function get_lang_iso3(s: [byte]) -> (Language, Error) {
    if tag::fix_case("und", s) {
        {
            let mutable i = LANG.index(s[..<2])
            while i != -1 {
                {
                    let e = LANG.elem(i)
                    if e[3] == 0 and e[2] == s[2] {
                        let id = i as Language
                        if id == NON_CANONICAL_UND {
                            return (0, nil)
                        }
                        return (id, nil)
                    }
                }
                i = LANG.next(s[..<2], i)
            }
        }
        {
            let i = ALT_LANG_ISO3.index(s)
            if i != -1 {
                return (alt_lang_index[ALT_LANG_ISO3.elem(i)[3]] as Language, nil)
            }
        }
        let n = str_to_int(s)
        if lang_no_index[n / 8] & (1 << (n % 8)) != 0 {
            return ((n as Language) + LANG_NO_INDEX_OFFSET, nil)
        }
        {
            let mutable i = LANG.index(s[..<1])
            while i != -1 {
                {
                    let e = LANG.elem(i)
                    if e[2] == s[1] and e[3] == s[2] {
                        return (i as Language, nil)
                    }
                }
                i = LANG.next(s[..<1], i)
            }
        }
        return (0, new_value_error(s))
    }
    return (0, err_syntax)
}

// Language.string_to_buf writes the string to b and returns the number of bytes
// written.  b.capacity() must be >= 3.
export function (id: Language).string_to_buf(b: [byte]) -> integer {
    if id >= LANG_NO_INDEX_OFFSET {
        int_to_str((id as uint) - LANG_NO_INDEX_OFFSET, b[..<3])
        return 3
    } else if id == 0 {
        return b.copy_from("und")
    }
    let l = LANG[id << 2..]
    if l[3] == 0 {
        return b.copy_from(l[..<3])
    }
    return b.copy_from(l[..<2])
}

// Language.string returns the BCP 47 representation of the langID.
// Use b as variable name, instead of id, to ensure the variable
// used is consistent with that of Base in which this type is embedded.
export function (mutable b: Language).string() -> string {
    if b == 0 {
        return "und"
    } else if b >= LANG_NO_INDEX_OFFSET {
        b -= LANG_NO_INDEX_OFFSET
        let buf = ([byte; 3])::zero()
        int_to_str(b as uint, buf[..])
        return buf[..] as string
    }
    let l = LANG.elem(b as integer)
    if l[3] == 0 {
        return l[..<3]
    }
    return l[..<2]
}

// Language.iso3 returns the ISO 639-3 language code.
export function (b: Language).iso3() -> string {
    if b == 0 or b >= LANG_NO_INDEX_OFFSET {
        return b.string()
    }
    let l = LANG.elem(b as integer)
    if l[3] == 0 {
        return l[..<3]
    } else if l[2] == 0 {
        return ALT_LANG_ISO3.elem(l[3] as integer)[..<3]
    }
    return l[0..<1] + l[2..<4]
}

// Language.is_private_use reports whether this language code is reserved for private use.
export function (b: Language).is_private_use() -> boolean {
    return LANG_PRIVATE_START <= b and b <= LANG_PRIVATE_END
}

// Language.suppress_script returns the script marked as SuppressScript in the IANA
// language tag repository, or 0 if there is no such script.
export function (b: Language).suppress_script() -> Script {
    if b < LANG_NO_INDEX_OFFSET {
        return suppress_script[b] as Script
    }
    return 0
}

export type Region = uint16

// get_region_id returns the region id for s if s is a valid 2-letter region code
// or unknownRegion.
function get_region_id(s: [byte]) -> (Region, Error) {
    if s.length() == 3 {
        if is_alpha(s[0]) {
            return get_region_iso3(s)
        }
        {
            let (i, err) = strconv::parse_uint(s as string, 10, 10)
            if err == nil {
                return get_region_m49(i as integer)
            }
        }
    }
    return get_region_iso2(s)
}

// get_region_iso2 returns the regionID for the given 2-letter ISO country code
// or unknownRegion if this does not exist.
function get_region_iso2(s: [byte]) -> (Region, Error) {
    let (i, err) = find_index(REGION_ISO, s, "ZZ")
    if err != nil {
        return (0, err)
    }
    return ((i as Region) + ISO_REGION_OFFSET, nil)
}

// get_region_iso3 returns the regionID for the given 3-letter ISO country code
// or unknownRegion if this does not exist.
function get_region_iso3(s: [byte]) -> (Region, Error) {
    if tag::fix_case("ZZZ", s) {
        {
            let mutable i = REGION_ISO.index(s[..<1])
            while i != -1 {
                {
                    let e = REGION_ISO.elem(i)
                    if e[2] == s[1] and e[3] == s[2] {
                        return ((i as Region) + ISO_REGION_OFFSET, nil)
                    }
                }
                i = REGION_ISO.next(s[..<1], i)
            }
        }
        {
            let mutable i = 0
            while i < ALT_REGION_ISO3.length() {
                if tag::compare(ALT_REGION_ISO3[i..<i + 3], s) == 0 {
                    return (alt_region_i_ds[i / 3] as Region, nil)
                }
                i += 3
            }
        }
        return (0, new_value_error(s))
    }
    return (0, err_syntax)
}

function get_region_m49(n: integer) -> (Region, Error) {
    if 0 < n and n <= 999 {
        const SEARCH_BITS = 7
        const REGION_BITS = 9
        const REGION_MASK = (1 << REGION_BITS) - 1
        let idx = n >> SEARCH_BITS
        let buf = from_m49[m49_index[idx]..<m49_index[idx + 1]]
        let val = (n as uint16) << REGION_BITS
        let i = sort::search(buf.length(), function(i: integer) -> boolean {
            return buf[i] >= val
        })
        {
            let r = from_m49[(m49_index[idx] as integer) + i]
            if r & ~(REGION_MASK as uint16) == val {
                return ((r & REGION_MASK) as Region, nil)
            }
        }
    }
    let e = ValueError {}
    fmt::fprint(bytes::new_buffer(e.v[..] as [byte]), n)
    return (0, e)
}

// norm_region returns a region if r is deprecated or 0 otherwise.
// TODO: consider supporting BYS (-> BLR), CSK (-> 200 or CZ), PHI (-> PHL) and AFI (-> DJ).
// TODO: consider mapping split up regions to new most populous one (like CLDR).
function norm_region(r: Region) -> Region {
    let m = region_old_map
    let k = sort::search(m.length(), function(i: integer) -> boolean {
        return m[i].from >= r as uint16
    })
    if k < m.length() and m[k].from == r as uint16 {
        return m[k].to as Region
    }
    return 0
}

const ISO3166_USER_ASSIGNED = 1

const CC_TLD = 2

const BCP47_REGION = 4

function (r: Region).typ() -> byte {
    return region_types[r]
}

// Region.string returns the BCP 47 representation for the region.
// It returns "ZZ" for an unspecified region.
export function (mutable r: Region).string() -> string {
    if r < ISO_REGION_OFFSET {
        if r == 0 {
            return "ZZ"
        }
        return fmt::sprintf("%03d", r.m49())
    }
    r -= ISO_REGION_OFFSET
    return REGION_ISO.elem(r as integer)[..<2]
}

// Region.iso3 returns the 3-letter ISO code of r.
// Note that not all regions have a 3-letter ISO code.
// In such cases this method returns "ZZZ".
export function (mutable r: Region).iso3() -> string {
    if r < ISO_REGION_OFFSET {
        return "ZZZ"
    }
    r -= ISO_REGION_OFFSET
    let reg = REGION_ISO.elem(r as integer)
    when reg[2] is {
        0 => {
            return ALT_REGION_ISO3[reg[3]..][..<3]
        }
        ' ' => {
            return "ZZZ"
        }
    }
    return reg[0..<1] + reg[2..<4]
}

// Region.m49 returns the UN M.49 encoding of r, or 0 if this encoding
// is not defined for r.
export function (r: Region).m49() -> integer {
    return m49[r] as integer
}

// Region.is_private_use reports whether r has the ISO 3166 User-assigned status. This
// may include private-use tags that are assigned by CLDR and used in this
// implementation. So IsPrivateUse and IsCountry can be simultaneously true.
export function (r: Region).is_private_use() -> boolean {
    return r.typ() & ISO3166_USER_ASSIGNED != 0
}

export type Script = uint16

// get_script_id returns the script id for string s. It assumes that s
// is of the format [A-Z][a-z]{3}.
function get_script_id(idx: tag::Index, s: [byte]) -> (Script, Error) {
    let (i, err) = find_index(idx, s, "Zzzz")
    return (i as Script, err)
}

// Script.string returns the script code in title case.
// It returns "Zzzz" for an unspecified script.
export function (s: Script).string() -> string {
    if s == 0 {
        return "Zzzz"
    }
    return SCRIPT.elem(s as integer)
}

// Script.is_private_use reports whether this script code is reserved for private use.
export function (s: Script).is_private_use() -> boolean {
    return QAAA <= s and s <= QABX
}

const MAX_ALT_TAGLEN = "en-US-POSIX".length()

const MAX_LEN = MAX_ALT_TAGLEN

// grandfathered_map holds a mapping from legacy and grandfathered tags to
// their base language or index to more elaborate tag.
let grandfathered_map: {[byte; MAX_LEN]: int16} = {
    ([byte; MAX_LEN]) { 'a', 'r', 't', '-', 'l', 'o', 'j', 'b', 'a', 'n' }: JBO,
    ([byte; MAX_LEN]) { 'i', '-', 'a', 'm', 'i' }: AMI,
    ([byte; MAX_LEN]) { 'i', '-', 'b', 'n', 'n' }: BNN,
    ([byte; MAX_LEN]) { 'i', '-', 'h', 'a', 'k' }: HAK,
    ([byte; MAX_LEN]) { 'i', '-', 'k', 'l', 'i', 'n', 'g', 'o', 'n' }: TLH,
    ([byte; MAX_LEN]) { 'i', '-', 'l', 'u', 'x' }: LB,
    ([byte; MAX_LEN]) { 'i', '-', 'n', 'a', 'v', 'a', 'j', 'o' }: NV,
    ([byte; MAX_LEN]) { 'i', '-', 'p', 'w', 'n' }: PWN,
    ([byte; MAX_LEN]) { 'i', '-', 't', 'a', 'o' }: TAO,
    ([byte; MAX_LEN]) { 'i', '-', 't', 'a', 'y' }: TAY,
    ([byte; MAX_LEN]) { 'i', '-', 't', 's', 'u' }: TSU,
    ([byte; MAX_LEN]) { 'n', 'o', '-', 'b', 'o', 'k' }: NB,
    ([byte; MAX_LEN]) { 'n', 'o', '-', 'n', 'y', 'n' }: NN,
    ([byte; MAX_LEN]) { 's', 'g', 'n', '-', 'b', 'e', '-', 'f', 'r' }: SFB,
    ([byte; MAX_LEN]) { 's', 'g', 'n', '-', 'b', 'e', '-', 'n', 'l' }: VGT,
    ([byte; MAX_LEN]) { 's', 'g', 'n', '-', 'c', 'h', '-', 'd', 'e' }: SGG,
    ([byte; MAX_LEN]) { 'z', 'h', '-', 'g', 'u', 'o', 'y', 'u' }: CMN,
    ([byte; MAX_LEN]) { 'z', 'h', '-', 'h', 'a', 'k', 'k', 'a' }: HAK,
    ([byte; MAX_LEN]) { 'z', 'h', '-', 'm', 'i', 'n', '-', 'n', 'a', 'n' }: NAN,
    ([byte; MAX_LEN]) { 'z', 'h', '-', 'x', 'i', 'a', 'n', 'g' }: HSN,
    ([byte; MAX_LEN]) { 'c', 'e', 'l', '-', 'g', 'a', 'u', 'l', 'i', 's', 'h' }: -1,
    ([byte; MAX_LEN]) { 'e', 'n', '-', 'g', 'b', '-', 'o', 'e', 'd' }: -2,
    ([byte; MAX_LEN]) { 'i', '-', 'd', 'e', 'f', 'a', 'u', 'l', 't' }: -3,
    ([byte; MAX_LEN]) { 'i', '-', 'e', 'n', 'o', 'c', 'h', 'i', 'a', 'n' }: -4,
    ([byte; MAX_LEN]) { 'i', '-', 'm', 'i', 'n', 'g', 'o' }: -5,
    ([byte; MAX_LEN]) { 'z', 'h', '-', 'm', 'i', 'n' }: -6,
    ([byte; MAX_LEN]) { 'r', 'o', 'o', 't' }: 0,
    ([byte; MAX_LEN]) { 'e', 'n', '-', 'u', 's', '-', 'p', 'o', 's', 'i', 'x' }: -7,
}

let alt_tag_index = ([byte; 8]) { 0, 17, 31, 45, 61, 74, 86, 102 }

let alt_tags = "xtg-x-cel-gaulishen-GB-oxendicten-x-i-defaultund-x-i-enochiansee-x-i-mingonan-x-zh-minen-US-u-va-posix"

function grandfathered(s: [byte; MAX_ALT_TAGLEN]) -> (Tag, boolean) {
    let mutable t = Tag {}
    {
        let (v, ok) = grandfathered_map[s]
        if ok {
            if v < 0 {
                return (make(alt_tags[alt_tag_index[-v - 1]..<alt_tag_index[-v]]), true)
            }
            t.lang_id = v as Language
            return (t, true)
        }
    }
    return (t, false)
}
