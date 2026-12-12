module std.strings

import std.platform.c

// Source: golang/go @ 24e8bc0b481ecbe03dd253834fb1621796b4ce0c src/strings/strings.go
//         (with split/join helpers following split.go semantics in strings.go,
//         Replace in replace.go, Builder/Reader deferred)
// API map:
//   Count            -> strings_count
//   Contains         -> strings_contains
//   ContainsAny      -> strings_contains_any
//   ContainsRune     -> strings_contains_rune
//   HasPrefix        -> strings_has_prefix
//   HasSuffix        -> strings_has_suffix
//   Index            -> strings_index
//   IndexByte        -> strings_index_byte
//   IndexAny         -> strings_index_any
//   IndexRune        -> strings_index_rune
//   LastIndex        -> strings_last_index
//   LastIndexByte    -> strings_last_index_byte
//   LastIndexAny     -> strings_last_index_any
//   LastIndexRune    -> strings_last_index_rune
//   Split            -> strings_split
//   SplitN           -> strings_split_n
//   SplitAfter       -> strings_split_after
//   SplitAfterN      -> strings_split_after_n
//   Fields           -> strings_fields
//   Join             -> strings_join
//   Repeat           -> strings_repeat
//   TrimSpace        -> strings_trim_space
//   Trim             -> strings_trim
//   TrimLeft         -> strings_trim_left
//   TrimRight        -> strings_trim_right
//   TrimPrefix       -> strings_trim_prefix
//   TrimSuffix       -> strings_trim_suffix
//   ToUpper          -> strings_to_upper
//   ToLower          -> strings_to_lower
//   ToTitle          -> strings_to_title
//   Compare          -> strings_compare
//   EqualFold        -> strings_equal_fold
//   Clone            -> strings_clone
//   ReplaceAll       -> strings_replace_all
//   Replace          -> strings_replace
//   Cut              -> strings_cut          (returns CutResult instead of (string, string, bool))
//   CutPrefix        -> strings_cut_prefix
//   CutSuffix        -> strings_cut_suffix
// Deviations:
//   * Go's (T, bool) and (T, T, bool) multi-returns become explicit result
//     classes (CutResult) because the toolchain has no tuples.
//   * The func-valued API (IndexFunc, TrimFunc, Map, Title, FieldsFunc,
//     ContainsFunc ...) is deferred: function-typed parameters are supported
//     but `rune`-walking helpers are not needed by the Phase-1 packages.
//   * Replacements are byte-oriented; case mapping only covers ASCII,
//     Latin-1, Greek and Cyrillic (see std.unicode).
//   * Replace's empty-old form inserts the replacement before and after each
//     byte rather than each rune, matching the empty-separator Split note.
//   * Split with an empty separator splits into bytes, not runes, until the
//     utf8 decode helper is wired into this package (DEFERRED.md).

export class strings_CutResult {
    public let mutable before: string
    public let mutable after: string
    public let mutable found: boolean
    public new(before: string, after: string, found: boolean) {
        this.before = before
        this.after = after
        this.found = found
    }
}

// strings_byte reads byte `i` as an unsigned value (string indexing here
// sign-extends).
export function strings_byte(s: string, i: integer) -> integer {
    return (s[i] as integer) & 0xFF
}

export function strings_count(s: string, substr: string) -> integer {
    let n = string_length(substr)
    if n == 0 {
        return string_length(s) + 1
    }
    let mut count = 0
    let mut i = 0
    let total = string_length(s)
    while i + n <= total {
        if strings_match_at(s, i, substr, n) {
            count = count + 1
            i = i + n
        } else {
            i = i + 1
        }
    }
    return count
}

export function strings_contains(s: string, substr: string) -> boolean {
    return strings_index(s, substr) >= 0
}

export function strings_contains_any(s: string, chars: string) -> boolean {
    return strings_index_any(s, chars) >= 0
}

export function strings_contains_rune(s: string, r: integer) -> boolean {
    return strings_index_rune(s, r) >= 0
}

export function strings_has_prefix(s: string, prefix: string) -> boolean {
    let m = string_length(prefix)
    if m > string_length(s) {
        return false
    }
    return strings_match_at(s, 0, prefix, m)
}

export function strings_has_suffix(s: string, suffix: string) -> boolean {
    let m = string_length(suffix)
    let n = string_length(s)
    if m > n {
        return false
    }
    return strings_match_at(s, n - m, suffix, m)
}

function strings_match_at(s: string, at: integer, sub: string, m: integer) -> boolean {
    let mut k = 0
    while k < m {
        if strings_byte(s, at + k) != strings_byte(sub, k) {
            return false
        }
        k = k + 1
    }
    return true
}

export function strings_index(s: string, substr: string) -> integer {
    let n = string_length(substr)
    let total = string_length(s)
    if n == 0 {
        return 0
    }
    if n > total {
        return -1
    }
    let mut i = 0
    while i + n <= total {
        if strings_match_at(s, i, substr, n) {
            return i
        }
        i = i + 1
    }
    return -1
}

export function strings_index_byte(s: string, b: integer) -> integer {
    let total = string_length(s)
    let mut i = 0
    while i < total {
        if strings_byte(s, i) == (b & 0xFF) {
            return i
        }
        i = i + 1
    }
    return -1
}

export function strings_index_any(s: string, chars: string) -> integer {
    if string_length(chars) == 0 {
        return -1
    }
    let total = string_length(s)
    let mut i = 0
    while i < total {
        if strings_index_byte(chars, strings_byte(s, i)) >= 0 {
            return i
        }
        i = i + 1
    }
    return -1
}

export function strings_index_rune(s: string, r: integer) -> integer {
    if r >= 0 && r < 0x80 {
        return strings_index_byte(s, r)
    }
    // Encode the rune and search for its bytes.
    let encoded: [integer] = [] as [integer]
    let mut k = 0
    while k < 4 {
        encoded.push(0)
        k = k + 1
    }
    let width = strings_utf8_encode(encoded, 0, r)
    let pattern = strings_from_bytes(encoded, 0, width)
    return strings_index(s, pattern)
}

export function strings_last_index(s: string, substr: string) -> integer {
    let n = string_length(substr)
    let total = string_length(s)
    if n == 0 {
        return total
    }
    if n > total {
        return -1
    }
    let mut i = total - n
    while i >= 0 {
        if strings_match_at(s, i, substr, n) {
            return i
        }
        i = i - 1
    }
    return -1
}

export function strings_last_index_byte(s: string, b: integer) -> integer {
    let mut i = string_length(s) - 1
    while i >= 0 {
        if strings_byte(s, i) == (b & 0xFF) {
            return i
        }
        i = i - 1
    }
    return -1
}

export function strings_last_index_any(s: string, chars: string) -> integer {
    if string_length(chars) == 0 {
        return -1
    }
    let mut i = string_length(s) - 1
    while i >= 0 {
        if strings_index_byte(chars, strings_byte(s, i)) >= 0 {
            return i
        }
        i = i - 1
    }
    return -1
}

export function strings_last_index_rune(s: string, r: integer) -> integer {
    if r >= 0 && r < 0x80 {
        return strings_last_index_byte(s, r)
    }
    let encoded: [integer] = [] as [integer]
    let mut k = 0
    while k < 4 {
        encoded.push(0)
        k = k + 1
    }
    let width = strings_utf8_encode(encoded, 0, r)
    let pattern = strings_from_bytes(encoded, 0, width)
    return strings_last_index(s, pattern)
}

// ---- splitting ------------------------------------------------------------

function strings_gen_split(s: string, sep: string, sep_save: integer, n: integer) -> [string] {
    let out: [string] = [] as [string]
    if n == 0 {
        return out
    }
    if string_length(sep) == 0 {
        // Byte-wise split (Go splits by rune; see the file header).
        let total = string_length(s)
        let mut i = 0
        while i < total {
            if n > 0 && out.length() == n - 1 {
                out.push(s.substring(i, total))
                return out
            }
            out.push(s.substring(i, i + 1))
            i = i + 1
        }
        return out
    }
    let mut rest = s
    loop {
        if n > 0 && out.length() == n - 1 {
            out.push(rest)
            return out
        }
        let m = strings_index(rest, sep)
        if m < 0 {
            out.push(rest)
            return out
        }
        out.push(rest.substring(0, m + sep_save))
        rest = rest.substring(m + string_length(sep), string_length(rest))
    }
}

export function strings_split(s: string, sep: string) -> [string] {
    return strings_gen_split(s, sep, 0, -1)
}

export function strings_split_n(s: string, sep: string, n: integer) -> [string] {
    return strings_gen_split(s, sep, 0, n)
}

export function strings_split_after(s: string, sep: string) -> [string] {
    return strings_gen_split(s, sep, string_length(sep), -1)
}

export function strings_split_after_n(s: string, sep: string, n: integer) -> [string] {
    return strings_gen_split(s, sep, string_length(sep), n)
}

function strings_is_space_byte(b: integer) -> boolean {
    if b == 32 || b == 9 || b == 10 || b == 11 || b == 12 || b == 13 {
        return true
    }
    return false
}

export function strings_fields(s: string) -> [string] {
    let out: [string] = [] as [string]
    let total = string_length(s)
    let mut i = 0
    while i < total {
        if strings_is_space_byte(strings_byte(s, i)) {
            i = i + 1
        } else {
            let start = i
            while i < total && !strings_is_space_byte(strings_byte(s, i)) {
                i = i + 1
            }
            out.push(s.substring(start, i))
        }
    }
    return out
}

export function strings_join(elems: [string], sep: string) -> string {
    let n = elems.length()
    if n == 0 {
        return ""
    }
    if n == 1 {
        return elems[0]
    }
    let mut total = 0
    let mut i = 0
    while i < n {
        total = total + string_length(elems[i])
        i = i + 1
    }
    total = total + string_length(sep) * (n - 1)
    let buffer = c.calloc(total + 1, 1)
    let mut at = 0
    i = 0
    while i < n {
        if i > 0 {
            at = strings_write_string(buffer, at, sep)
        }
        at = strings_write_string(buffer, at, elems[i])
        i = i + 1
    }
    return buffer as string
}

export function strings_repeat(s: string, count: integer) -> string {
    if count < 0 {
        return ""
    }
    let n = string_length(s)
    if count == 0 || n == 0 {
        return ""
    }
    let buffer = c.calloc(n * count + 1, 1)
    let mut at = 0
    let mut k = 0
    while k < count {
        at = strings_write_string(buffer, at, s)
        k = k + 1
    }
    return buffer as string
}

// ---- trimming -------------------------------------------------------------

export function strings_trim_space(s: string) -> string {
    let n = string_length(s)
    let mut lo = 0
    while lo < n {
        let b = strings_byte(s, lo)
        if strings_is_space_byte(b) || b == 0x85 || b == 0xA0 {
            lo = lo + 1
        } else {
            break
        }
    }
    let mut hi = n
    while hi > lo {
        let b = strings_byte(s, hi - 1)
        if strings_is_space_byte(b) || b == 0x85 || b == 0xA0 {
            hi = hi - 1
        } else {
            break
        }
    }
    if lo == 0 && hi == n {
        return s
    }
    return s.substring(lo, hi)
}

export function strings_trim(s: string, cutset: string) -> string {
    if string_length(s) == 0 || string_length(cutset) == 0 {
        return s
    }
    return strings_trim_left(strings_trim_right(s, cutset), cutset)
}

export function strings_trim_left(s: string, cutset: string) -> string {
    let n = string_length(s)
    let mut lo = 0
    while lo < n && strings_index_byte(cutset, strings_byte(s, lo)) >= 0 {
        lo = lo + 1
    }
    if lo == 0 {
        return s
    }
    return s.substring(lo, n)
}

export function strings_trim_right(s: string, cutset: string) -> string {
    let mut hi = string_length(s)
    while hi > 0 && strings_index_byte(cutset, strings_byte(s, hi - 1)) >= 0 {
        hi = hi - 1
    }
    if hi == string_length(s) {
        return s
    }
    return s.substring(0, hi)
}

export function strings_trim_prefix(s: string, prefix: string) -> string {
    if strings_has_prefix(s, prefix) {
        return s.substring(string_length(prefix), string_length(s))
    }
    return s
}

export function strings_trim_suffix(s: string, suffix: string) -> string {
    if strings_has_suffix(s, suffix) {
        return s.substring(0, string_length(s) - string_length(suffix))
    }
    return s
}

// ---- case mapping and comparison ------------------------------------------

export function strings_to_upper(s: string) -> string {
    let n = string_length(s)
    let buffer = c.calloc(n + 1, 1)
    let mut i = 0
    while i < n {
        let b = strings_byte(s, i)
        if b >= 97 && b <= 122 {
            b = b - 32
        }
        c.memset(strings_offset(buffer, i), b, 1)
        i = i + 1
    }
    return buffer as string
}

export function strings_to_lower(s: string) -> string {
    let n = string_length(s)
    let buffer = c.calloc(n + 1, 1)
    let mut i = 0
    while i < n {
        let b = strings_byte(s, i)
        if b >= 65 && b <= 90 {
            b = b + 32
        }
        c.memset(strings_offset(buffer, i), b, 1)
        i = i + 1
    }
    return buffer as string
}

export function strings_to_title(s: string) -> string {
    return strings_to_upper(s)
}

export function strings_compare(a: string, b: string) -> integer {
    let n = string_length(a)
    let m = string_length(b)
    let limit = if n < m { n } else { m }
    let mut i = 0
    while i < limit {
        let ca = strings_byte(a, i)
        let cb = strings_byte(b, i)
        if ca < cb {
            return -1
        }
        if ca > cb {
            return 1
        }
        i = i + 1
    }
    if n < m {
        return -1
    }
    if n > m {
        return 1
    }
    return 0
}

export function strings_equal_fold(s: string, t: string) -> boolean {
    if string_length(s) != string_length(t) {
        return false
    }
    let n = string_length(s)
    let mut i = 0
    while i < n {
        let a = strings_fold_byte(strings_byte(s, i))
        let b = strings_fold_byte(strings_byte(t, i))
        if a != b {
            return false
        }
        i = i + 1
    }
    return true
}

function strings_fold_byte(b: integer) -> integer {
    if b >= 65 && b <= 90 {
        return b + 32
    }
    return b
}

export function strings_clone(s: string) -> string {
    let n = string_length(s)
    let buffer = c.calloc(n + 1, 1)
    if n > 0 {
        c.memcpy(buffer, s as *(), n)
    }
    return buffer as string
}

// ---- replace and cut ------------------------------------------------------

// strings_replace replaces up to n non-overlapping instances of `old`.
// n < 0 means no limit; n == 0 returns s unchanged.
export function strings_replace(s: string, old: string, replacement: string, n: integer) -> string {
    let m = string_length(old)
    if n == 0 {
        return s
    }
    if m == 0 {
        // Go inserts the replacement before and after each UTF-8 sequence.
        // This package walks bytes (same note as Split with an empty sep).
        let total = string_length(s)
        let out: [string] = [] as [string]
        out.push(replacement)
        let mut i = 0
        while i < total {
            out.push(s.substring(i, i + 1))
            out.push(replacement)
            i = i + 1
        }
        return strings_join(out, "")
    }
    if strings_index(s, old) < 0 {
        return s
    }
    let out: [string] = [] as [string]
    let mut rest = s
    let mut done = 0
    loop {
        let at = strings_index(rest, old)
        if at < 0 {
            out.push(rest)
            break
        }
        if n >= 0 && done >= n {
            out.push(rest)
            break
        }
        out.push(rest.substring(0, at))
        out.push(replacement)
        rest = rest.substring(at + m, string_length(rest))
        done = done + 1
    }
    return strings_join(out, "")
}

export function strings_replace_all(s: string, old: string, replacement: string) -> string {
    return strings_replace(s, old, replacement, -1)
}

export function strings_cut(s: string, sep: string) -> strings_CutResult {
    let at = strings_index(s, sep)
    if at < 0 {
        return strings_CutResult(s, "", false)
    }
    return strings_CutResult(
        s.substring(0, at),
        s.substring(at + string_length(sep), string_length(s)),
        true)
}

export function strings_cut_prefix(s: string, prefix: string) -> strings_CutResult {
    if strings_has_prefix(s, prefix) {
        return strings_CutResult("", s.substring(string_length(prefix), string_length(s)), true)
    }
    return strings_CutResult(s, "", false)
}

export function strings_cut_suffix(s: string, suffix: string) -> strings_CutResult {
    if strings_has_suffix(s, suffix) {
        return strings_CutResult(s.substring(0, string_length(s) - string_length(suffix)), "", true)
    }
    return strings_CutResult(s, "", false)
}

// ---- byte/string plumbing (internal) --------------------------------------

function strings_offset(buffer: *(), n: integer) -> *() {
    return ((buffer as integer) + n) as *()
}

function strings_write_string(buffer: *(), at: integer, text: string) -> integer {
    let n = string_length(text)
    if n > 0 {
        c.memcpy(strings_offset(buffer, at), text as *(), n)
    }
    return at + n
}

// strings_from_bytes builds a string from `count` bytes of `bytes` starting
// at `offset`.
export function strings_from_bytes(bytes: [integer], offset: integer, count: integer) -> string {
    let buffer = c.calloc(count + 1, 1)
    let mut i = 0
    while i < count {
        c.memset(strings_offset(buffer, i), bytes[offset + i] & 0xFF, 1)
        i = i + 1
    }
    return buffer as string
}

// strings_utf8_encode writes the UTF-8 form of code point `r` into `p` at
// `offset` and returns the byte width.  It is a local copy of
// std.unicode.utf8's encoder so strings can use it without a package cycle.
function strings_utf8_encode(p: [integer], offset: integer, r: integer) -> integer {
    if r < 0 || r > 0x10FFFF || (r >= 0xD800 && r <= 0xDFFF) {
        r = 0xFFFD
    }
    if r < 0x80 {
        p[offset] = r
        return 1
    }
    if r < 0x800 {
        p[offset] = 0xC0 | (r >> 6)
        p[offset + 1] = 0x80 | (r & 0x3F)
        return 2
    }
    if r < 0x10000 {
        p[offset] = 0xE0 | (r >> 12)
        p[offset + 1] = 0x80 | ((r >> 6) & 0x3F)
        p[offset + 2] = 0x80 | (r & 0x3F)
        return 3
    }
    p[offset] = 0xF0 | (r >> 18)
    p[offset + 1] = 0x80 | ((r >> 12) & 0x3F)
    p[offset + 2] = 0x80 | ((r >> 6) & 0x3F)
    p[offset + 3] = 0x80 | (r & 0x3F)
    return 4
}
