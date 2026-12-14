// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/cases/context.go
module cases

import "golang.org/x/text/transform"

// A context is used for iterating over source bytes, fetching case info and
// writing to a destination buffer.
// Casing operations may need more than one character of context to decide how a character
// should be cased. Casing implementations should call checkpoint on context
// whenever it is known to be safe to return the characters processed so far.
// It is recommended for implementations to not allow for more than 30 case
// ignorables as lookahead (analogous to the limit in norm) and to use state if
// unbounded lookahead is needed for cased characters.
struct Context {
    dst: [byte],
    src: [byte],
    at_eof: boolean,
    p_dst: integer,
    p_src: integer,
    n_dst: integer,
    n_src: integer,
    err: Error,
    sz: integer,
    info: Info,
    is_mid_word: boolean,
}

export function (mutable c: &Context).reset() {
    c.is_mid_word = false
}

// Context.ret returns the return values for the Transform method. It checks whether
// there were insufficient bytes in src to complete and introduces an error
// accordingly, if necessary.
function (c: &Context).ret() -> (integer, integer, Error) {
    if c.err != nil or c.n_src == c.src.length() {
        return (c.n_dst, c.n_src, c.err)
    }
    if c.at_eof and c.p_src == c.src.length() {
        return (c.p_dst, c.p_src, nil)
    }
    return (c.n_dst, c.n_src, transform::err_short_src)
}

// Context.ret_span returns the return values for the Span method. It checks whether
// there were insufficient bytes in src to complete and introduces an error
// accordingly, if necessary.
function (mutable c: &Context).ret_span() -> (integer, Error) {
    let mutable err: Error = nil
    let mutable n_src: integer = 0
    (_, n_src, err) = c.ret()
    return (n_src, err)
}

// Context.checkpoint sets the return value buffer points for Transform to the current
// positions.
function (mutable c: &Context).checkpoint() {
    if c.err == nil {
        (c.n_dst, c.n_src) = (c.p_dst, c.p_src + c.sz)
    }
}

// Context.unread_rune causes the last character read by next to be reread on the next
// invocation of next. Only one unreadRune may be called after a call to next.
function (mutable c: &Context).unread_rune() {
    c.sz = 0
}

function (mutable c: &Context).next() -> boolean {
    c.p_src += c.sz
    if c.p_src == c.src.length() or c.err != nil {
        (c.info, c.sz) = (0, 0)
        return false
    }
    let (v, sz) = trie.lookup(c.src[c.p_src..])
    (c.info, c.sz) = (v as Info, sz)
    if c.sz == 0 {
        if c.at_eof {
            c.sz = 1
        } else {
            c.err = transform::err_short_src
            return false
        }
    }
    return true
}

// Context.write_bytes adds bytes to dst.
function (mutable c: &Context).write_bytes(b: [byte]) -> boolean {
    if c.dst.length() - c.p_dst < b.length() {
        c.err = transform::err_short_dst
        return false
    }
    for ch in b {
        c.dst[c.p_dst] = ch
        c.p_dst += 1
    }
    return true
}

// Context.write_string writes the given string to dst.
function (mutable c: &Context).write_string(s: string) -> boolean {
    if c.dst.length() - c.p_dst < s.length() {
        c.err = transform::err_short_dst
        return false
    }
    {
        let mutable i = 0
        while i < s.length() {
            c.dst[c.p_dst] = s[i]
            c.p_dst += 1
            i += 1
        }
    }
    return true
}

// Context.copy writes the current character to dst.
function (mutable c: &Context).copy() -> boolean {
    return c.write_bytes(c.src[c.p_src..<c.p_src + c.sz])
}

// Context.copy_xor copies the current character to dst and modifies it by applying the XOR
// pattern of the case info. It is the responsibility of the caller to ensure
// that this is a character with a XOR pattern defined.
function (mutable c: &Context).copy_xor() -> boolean {
    if not c.copy() {
        return false
    }
    if c.info & XOR_INDEX_BIT == 0 {
        c.dst[c.p_dst - 1] ^= (c.info >> XOR_SHIFT) as byte
    } else {
        let mutable idx = c.info >> XOR_SHIFT
        {
            let mutable p = c.p_dst - 1
            loop {
                c.dst[p] ^= xor_data[idx]
                idx -= 1
                if xor_data[idx] == 0 {
                    break
                }
                p -= 1
            }
        }
    }
    return true
}

// Context.has_prefix returns true if src[pSrc:] starts with the given string.
function (c: &Context).has_prefix(s: string) -> boolean {
    let b = c.src[c.p_src..]
    if b.length() < s.length() {
        return false
    }
    for (i, c) in b[..<s.length()] {
        if c != s[i] {
            return false
        }
    }
    return true
}

// Context.case_type returns an info with only the case bits, normalized to either
// cLower, cUpper, cTitle or cUncased.
function (c: &Context).case_type() -> Info {
    let cm = c.info & 0x7
    if cm < 4 {
        return cm
    }
    if cm >= C_XOR_CASE {
        let b = c.src[c.p_src + c.sz - 1]
        return ((b & 1) as Info) ^ (cm & 0x3)
    }
    if cm == C_IGNORABLE_CASED {
        return C_LOWER
    }
    return C_UNCASED
}

// lower_inner writes the lowercase version of the current character to dst.
function lower_inner(mutable c: &Context) -> boolean {
    let ct = c.case_type()
    if c.info & HAS_MAPPING_MASK == 0 or ct == C_LOWER {
        return c.copy()
    }
    if c.info & EXCEPTION_BIT == 0 {
        return c.copy_xor()
    }
    let e = exceptions[c.info >> EXCEPTION_SHIFT..]
    let offset = 2 + (e[0] & LENGTH_MASK)
    {
        let n_lower = (e[1] >> LENGTH_BITS) & LENGTH_MASK
        if n_lower != NO_CHANGE {
            return c.write_string(e[offset..<offset + n_lower])
        }
    }
    return c.copy()
}

function is_lower(mutable c: &Context) -> boolean {
    let ct = c.case_type()
    if c.info & HAS_MAPPING_MASK == 0 or ct == C_LOWER {
        return true
    }
    if c.info & EXCEPTION_BIT == 0 {
        c.err = transform::err_end_of_span
        return false
    }
    let e = exceptions[c.info >> EXCEPTION_SHIFT..]
    {
        let n_lower = (e[1] >> LENGTH_BITS) & LENGTH_MASK
        if n_lower != NO_CHANGE {
            c.err = transform::err_end_of_span
            return false
        }
    }
    return true
}

// upper_inner writes the uppercase version of the current character to dst.
function upper_inner(mutable c: &Context) -> boolean {
    let ct = c.case_type()
    if c.info & HAS_MAPPING_MASK == 0 or ct == C_UPPER {
        return c.copy()
    }
    if c.info & EXCEPTION_BIT == 0 {
        return c.copy_xor()
    }
    let mutable e = exceptions[c.info >> EXCEPTION_SHIFT..]
    let offset = 2 + (e[0] & LENGTH_MASK)
    let mutable n = (e[1] >> LENGTH_BITS) & LENGTH_MASK
    if ct == C_TITLE {
        if n == NO_CHANGE {
            n = 0
        }
        (n, e) = (e[1] & LENGTH_MASK, e[n..])
    }
    if n != NO_CHANGE {
        return c.write_string(e[offset..<offset + n])
    }
    return c.copy()
}

// is_upper writes the isUppercase version of the current character to dst.
function is_upper(mutable c: &Context) -> boolean {
    let ct = c.case_type()
    if c.info & HAS_MAPPING_MASK == 0 or ct == C_UPPER {
        return true
    }
    if c.info & EXCEPTION_BIT == 0 {
        c.err = transform::err_end_of_span
        return false
    }
    let e = exceptions[c.info >> EXCEPTION_SHIFT..]
    let mutable n = (e[1] >> LENGTH_BITS) & LENGTH_MASK
    if ct == C_TITLE {
        n = e[1] & LENGTH_MASK
    }
    if n != NO_CHANGE {
        c.err = transform::err_end_of_span
        return false
    }
    return true
}

// title_inner writes the title case version of the current character to dst.
function title_inner(mutable c: &Context) -> boolean {
    let ct = c.case_type()
    if c.info & HAS_MAPPING_MASK == 0 or ct == C_TITLE {
        return c.copy()
    }
    if c.info & EXCEPTION_BIT == 0 {
        if ct == C_LOWER {
            return c.copy_xor()
        }
        return c.copy()
    }
    let mutable e = exceptions[c.info >> EXCEPTION_SHIFT..]
    let offset = 2 + (e[0] & LENGTH_MASK)
    let n_first = (e[1] >> LENGTH_BITS) & LENGTH_MASK
    {
        let n_title = e[1] & LENGTH_MASK
        if n_title != NO_CHANGE {
            if n_first != NO_CHANGE {
                e = e[n_first..]
            }
            return c.write_string(e[offset..<offset + n_title])
        }
    }
    if ct == C_LOWER and n_first != NO_CHANGE {
        return c.write_string(e[offset..<offset + n_first])
    }
    return c.copy()
}

// is_title reports whether the current character is in title case.
function is_title(mutable c: &Context) -> boolean {
    let ct = c.case_type()
    if c.info & HAS_MAPPING_MASK == 0 or ct == C_TITLE {
        return true
    }
    if c.info & EXCEPTION_BIT == 0 {
        if ct == C_LOWER {
            c.err = transform::err_end_of_span
            return false
        }
        return true
    }
    let e = exceptions[c.info >> EXCEPTION_SHIFT..]
    {
        let n_title = e[1] & LENGTH_MASK
        if n_title != NO_CHANGE {
            c.err = transform::err_end_of_span
            return false
        }
    }
    let n_first = (e[1] >> LENGTH_BITS) & LENGTH_MASK
    if ct == C_LOWER and n_first != NO_CHANGE {
        c.err = transform::err_end_of_span
        return false
    }
    return true
}

// fold_full writes the foldFull version of the current character to dst.
function fold_full(mutable c: &Context) -> boolean {
    if c.info & HAS_MAPPING_MASK == 0 {
        return c.copy()
    }
    let ct = c.case_type()
    if c.info & EXCEPTION_BIT == 0 {
        if ct != C_LOWER or c.info & INVERSE_FOLD_BIT != 0 {
            return c.copy_xor()
        }
        return c.copy()
    }
    let e = exceptions[c.info >> EXCEPTION_SHIFT..]
    let mutable n = e[0] & LENGTH_MASK
    if n == 0 {
        if ct == C_LOWER {
            return c.copy()
        }
        n = (e[1] >> LENGTH_BITS) & LENGTH_MASK
    }
    return c.write_string(e[2..<2 + n])
}

// is_fold_full reports whether the current run is mapped to foldFull
function is_fold_full(mutable c: &Context) -> boolean {
    if c.info & HAS_MAPPING_MASK == 0 {
        return true
    }
    let ct = c.case_type()
    if c.info & EXCEPTION_BIT == 0 {
        if ct != C_LOWER or c.info & INVERSE_FOLD_BIT != 0 {
            c.err = transform::err_end_of_span
            return false
        }
        return true
    }
    let e = exceptions[c.info >> EXCEPTION_SHIFT..]
    let n = e[0] & LENGTH_MASK
    if n == 0 and ct == C_LOWER {
        return true
    }
    c.err = transform::err_end_of_span
    return false
}
