// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package unicode provides data and functions to test some properties of
// Unicode code points.

// Translated from go1.27.5 src/unicode/letter.go
module unicode

export const MAX_RUNE = '\U0010FFFF'

export const REPLACEMENT_CHAR = '\uFFFD'

export const MAX_ASCII = '\u007F'

export const MAX_LATIN1 = '\u00FF'

// RangeTable defines a set of Unicode code points by listing the ranges of
// code points within the set. The ranges are listed in two slices
// to save space: a slice of 16-bit ranges and a slice of 32-bit ranges.
// The two slices must be in sorted order and non-overlapping.
// Also, R32 should contain only values >= 0x10000 (1<<16).
export struct RangeTable {
    export r16: [Range16],
    export r32: [Range32],
    export latin_offset: integer,
}

// Range16 represents of a range of 16-bit Unicode code points. The range runs from Lo to Hi
// inclusive and has the specified stride.
export struct Range16 {
    export lo: uint16,
    export hi: uint16,
    export stride: uint16,
}

// Range32 represents of a range of Unicode code points and is used when one or
// more of the values will not fit in 16 bits. The range runs from Lo to Hi
// inclusive and has the specified stride. Lo and Hi must always be >= 1<<16.
export struct Range32 {
    export lo: uint32,
    export hi: uint32,
    export stride: uint32,
}

// CaseRange represents a range of Unicode code points for simple (one
// code point to one code point) case conversion.
// The range runs from Lo to Hi inclusive, with a fixed stride of 1. Deltas
// are the number to add to the code point to reach the code point for a
// different case for that character. They may be negative. If zero, it
// means the character is in the corresponding case. There is a special
// case representing sequences of alternating corresponding Upper and Lower
// pairs. It appears with a fixed Delta of
// {UpperLower, UpperLower, UpperLower}
// The constant UpperLower has an otherwise impossible delta value.
export struct CaseRange {
    export lo: uint32,
    export hi: uint32,
    export delta: D,
}

// SpecialCase represents language-specific case mappings such as Turkish.
// Methods of SpecialCase customize (by overriding) the standard mappings.
export type SpecialCase = [CaseRange]

export const UPPER_CASE = 0

export const LOWER_CASE = 1

export const TITLE_CASE = 2

export const MAX_CASE = 3

type D = [character; MAX_CASE]

// If the Delta field of a `CaseRange` is UpperLower, it means
// this CaseRange represents a sequence of the form (say)
// `upper` `lower` `upper` `lower`.
export const UPPER_LOWER = MAX_RUNE + 1

// LINEAR_MAX is the maximum size table for linear search for non-Latin1 character.
// Derived by running 'go test -calibrate'.
const LINEAR_MAX = 18

// is16 reports whether r is in the sorted slice of 16-bit ranges.
function is16(mutable ranges: [Range16], r: uint16) -> boolean {
    if ranges.length() <= LINEAR_MAX or r <= MAX_LATIN1 {
        for i in 0..<ranges.length() {
            let range_ = &ranges[i]
            if r < range_.lo {
                return false
            }
            if r <= range_.hi {
                return range_.stride == 1 or (r - range_.lo) % range_.stride == 0
            }
        }
        return false
    }
    let mutable lo = 0
    let mutable hi = ranges.length()
    while lo < hi {
        let m = (((lo + hi) as uint) >> 1) as integer
        let range_ = &ranges[m]
        if range_.lo <= r and r <= range_.hi {
            return range_.stride == 1 or (r - range_.lo) % range_.stride == 0
        }
        if r < range_.lo {
            hi = m
        } else {
            lo = m + 1
        }
    }
    return false
}

// is32 reports whether r is in the sorted slice of 32-bit ranges.
function is32(mutable ranges: [Range32], r: uint32) -> boolean {
    if ranges.length() <= LINEAR_MAX {
        for i in 0..<ranges.length() {
            let range_ = &ranges[i]
            if r < range_.lo {
                return false
            }
            if r <= range_.hi {
                return range_.stride == 1 or (r - range_.lo) % range_.stride == 0
            }
        }
        return false
    }
    let mutable lo = 0
    let mutable hi = ranges.length()
    while lo < hi {
        let m = (((lo + hi) as uint) >> 1) as integer
        let range_ = ranges[m]
        if range_.lo <= r and r <= range_.hi {
            return range_.stride == 1 or (r - range_.lo) % range_.stride == 0
        }
        if r < range_.lo {
            hi = m
        } else {
            lo = m + 1
        }
    }
    return false
}

// is reports whether the character is in the specified table of ranges.
export function is(range_tab: &RangeTable, r: character) -> boolean {
    let r16 = range_tab.r16
    if r16.length() > 0 and r as uint32 <= r16[r16.length() - 1].hi as uint32 {
        return is16(r16, r as uint16)
    }
    let r32 = range_tab.r32
    if r32.length() > 0 and r >= r32[0].lo as character {
        return is32(r32, r as uint32)
    }
    return false
}

function is_excluding_latin(range_tab: &RangeTable, r: character) -> boolean {
    let r16 = range_tab.r16
    {
        let off = range_tab.latin_offset
        if r16.length() > off and r as uint32 <= r16[r16.length() - 1].hi as uint32 {
            return is16(r16[off..], r as uint16)
        }
    }
    let r32 = range_tab.r32
    if r32.length() > 0 and r >= r32[0].lo as character {
        return is32(r32, r as uint32)
    }
    return false
}

// is_upper reports whether the character is an upper case letter.
export function is_upper(r: character) -> boolean {
    if r as uint32 <= MAX_LATIN1 {
        return properties_inner[r as uint8] & P_LMASK == P_LU
    }
    return is_excluding_latin(upper, r)
}

// is_lower reports whether the character is a lower case letter.
export function is_lower(r: character) -> boolean {
    if r as uint32 <= MAX_LATIN1 {
        return properties_inner[r as uint8] & P_LMASK == P_LL
    }
    return is_excluding_latin(lower, r)
}

// is_title reports whether the character is a title case letter.
export function is_title(r: character) -> boolean {
    if r <= MAX_LATIN1 {
        return false
    }
    return is_excluding_latin(title, r)
}

// lookup_case_range returns the CaseRange mapping for character r or nil if no
// mapping exists for r.
function lookup_case_range(r: character, mutable case_range: [CaseRange]) -> &CaseRange {
    let mutable lo = 0
    let mutable hi = case_range.length()
    while lo < hi {
        let m = (((lo + hi) as uint) >> 1) as integer
        let cr = &case_range[m]
        if cr.lo as character <= r and r <= cr.hi as character {
            return cr
        }
        if r < cr.lo as character {
            hi = m
        } else {
            lo = m + 1
        }
    }
    return nil
}

// convert_case converts r to _case using CaseRange cr.
function convert_case(case: integer, r: character, cr: &CaseRange) -> character {
    let delta = cr.delta[case]
    if delta > MAX_RUNE {
        return (cr.lo as character) + (((r - (cr.lo as character)) & ~1) | ((case & 1) as character))
    }
    return r + delta
}

// to_inner maps the character using the specified case mapping.
// It additionally reports whether caseRange contained a mapping for r.
function to_inner(case: integer, r: character, case_range: [CaseRange]) -> (character, boolean) {
    if case < 0 or MAX_CASE <= case {
        return (REPLACEMENT_CHAR, false)
    }
    {
        let cr = lookup_case_range(r, case_range)
        if cr != nil {
            return (convert_case(case, r, cr), true)
        }
    }
    return (r, false)
}

// to maps the character to the specified case: `UPPER_CASE`, `LOWER_CASE`, or `TITLE_CASE`.
export function to(case: integer, mutable r: character) -> character {
    (r, _) = to_inner(case, r, case_ranges)
    return r
}

// to_upper maps the character to upper case.
export function to_upper(mutable r: character) -> character {
    if r <= MAX_ASCII {
        if 'a' <= r and r <= 'z' {
            r -= 'a' - 'A'
        }
        return r
    }
    return to(UPPER_CASE, r)
}

// to_lower maps the character to lower case.
export function to_lower(mutable r: character) -> character {
    if r <= MAX_ASCII {
        if 'A' <= r and r <= 'Z' {
            r += 'a' - 'A'
        }
        return r
    }
    return to(LOWER_CASE, r)
}

// to_title maps the character to title case.
export function to_title(mutable r: character) -> character {
    if r <= MAX_ASCII {
        if 'a' <= r and r <= 'z' {
            r -= 'a' - 'A'
        }
        return r
    }
    return to(TITLE_CASE, r)
}

// SpecialCase.to_upper maps the character to upper case giving priority to the special mapping.
export function (special: SpecialCase).to_upper(r: character) -> character {
    let (mutable r1, had_mapping) = to_inner(UPPER_CASE, r, special as [CaseRange])
    if r1 == r and not had_mapping {
        r1 = to_upper(r)
    }
    return r1
}

// SpecialCase.to_title maps the character to title case giving priority to the special mapping.
export function (special: SpecialCase).to_title(r: character) -> character {
    let (mutable r1, had_mapping) = to_inner(TITLE_CASE, r, special as [CaseRange])
    if r1 == r and not had_mapping {
        r1 = to_title(r)
    }
    return r1
}

// SpecialCase.to_lower maps the character to lower case giving priority to the special mapping.
export function (special: SpecialCase).to_lower(r: character) -> character {
    let (mutable r1, had_mapping) = to_inner(LOWER_CASE, r, special as [CaseRange])
    if r1 == r and not had_mapping {
        r1 = to_lower(r)
    }
    return r1
}

// caseOrbit is defined in tables.go as []foldPair. Right now all the
// entries fit in uint16, so use uint16. If that changes, compilation
// will fail (the constants in the composite literal will not fit in uint16)
// and the types here can change to uint32.
struct FoldPair {
    export from: uint16,
    export to: uint16,
}

// simple_fold iterates over Unicode code points equivalent under
// the Unicode-defined simple case folding. Among the code points
// equivalent to character (including character itself), SimpleFold returns the
// smallest character > r if one exists, or else the smallest character >= 0.
// If r is not a valid Unicode code point, SimpleFold(r) returns r.
// For example:
// SimpleFold('A') = 'a'
// SimpleFold('a') = 'A'
// SimpleFold('K') = 'k'
// SimpleFold('k') = '\u212A' (Kelvin symbol, K)
// SimpleFold('\u212A') = 'K'
// SimpleFold('1') = '1'
// SimpleFold(-2) = -2
export function simple_fold(r: character) -> character {
    if r < 0 or r > MAX_RUNE {
        return r
    }
    if r as integer < ascii_fold.length() {
        return ascii_fold[r] as character
    }
    let mutable lo = 0
    let mutable hi = case_orbit.length()
    while lo < hi {
        let m = (((lo + hi) as uint) >> 1) as integer
        if case_orbit[m].from as character < r {
            lo = m + 1
        } else {
            hi = m
        }
    }
    if lo < case_orbit.length() and case_orbit[lo].from as character == r {
        return case_orbit[lo].to as character
    }
    {
        let cr = lookup_case_range(r, case_ranges)
        if cr != nil {
            {
                let l = convert_case(LOWER_CASE, r, cr)
                if l != r {
                    return l
                }
            }
            return convert_case(UPPER_CASE, r, cr)
        }
    }
    return r
}
