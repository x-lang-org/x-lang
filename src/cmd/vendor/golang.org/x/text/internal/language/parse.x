// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/text/internal/language/parse.go
module language

import bytes
import errors
import fmt
import sort
import "golang.org/x/text/internal/tag"

// is_alpha returns true if the byte is not a digit.
// b must be an ASCII letter or digit.
function is_alpha(b: byte) -> boolean {
    return b > '9'
}

// is_alpha_num returns true if the string contains only ASCII letters or digits.
function is_alpha_num(s: [byte]) -> boolean {
    for c in s {
        if not (('a' <= c and c <= 'z') or ('A' <= c and c <= 'Z') or ('0' <= c and c <= '9')) {
            return false
        }
    }
    return true
}

// err_syntax is returned by any of the parsing functions when the
// input is not well-formed, according to BCP 47.
// TODO: return the position at which the syntax error occurred?
export let err_syntax = errors::new("language: tag is not well-formed")

// err_duplicate_key is returned when a tag contains the same key twice with
// different values in the -u section.
export let err_duplicate_key = errors::new("language: different values for same key in -u extension")

// ValueError is returned by any of the parsing functions when the
// input is well-formed but the respective subtag is not recognized
// as a valid value.
export struct ValueError {
    v: [byte; 8],
}

// new_value_error creates a new ValueError.
export function new_value_error(tag: [byte]) -> ValueError {
    let e = ValueError {}
    e.v[..].copy_from(tag)
    return e
}

function (e: ValueError).tag() -> [byte] {
    let mutable n = bytes::index_byte(e.v[..], 0)
    if n == -1 {
        n = 8
    }
    return e.v[..<n]
}

// ValueError.error implements the error interface.
export function (e: ValueError).error() -> string {
    return fmt::sprintf("language: subtag %q is well-formed but unknown", e.tag())
}

// ValueError.subtag returns the subtag for which the error occurred.
export function (e: ValueError).subtag() -> string {
    return e.tag() as string
}

// Scanner is used to scan BCP 47 tokens, which are separated by _ or -.
struct Scanner {
    b: [byte],
    bytes: [byte; MAX99TH_PERCENTILE_SIZE],
    token: [byte],
    start: integer,
    end: integer,
    next: integer,
    err: Error,
    done: boolean,
}

function make_scanner_string(s: string) -> Scanner {
    let mutable scan = Scanner {}
    if s.length() <= scan.bytes.length() {
        scan.b = scan.bytes[..<scan.bytes[..].copy_from(s)]
    } else {
        scan.b = s as [byte]
    }
    scan.init()
    return scan
}

// make_scanner returns a scanner using b as the input buffer.
// b is not copied and may be modified by the scanner routines.
function make_scanner(b: [byte]) -> Scanner {
    let mutable scan = Scanner { b: b }
    scan.init()
    return scan
}

function (mutable s: &Scanner).init() {
    for (i, c) in s.b {
        if c == '_' {
            s.b[i] = '-'
        }
    }
    s.scan()
}

// restToLower converts the string between start and end to lower case.
function (mutable s: &Scanner).to_lower(start: integer, end: integer) {
    {
        let mutable i = start
        while i < end {
            let c = s.b[i]
            if 'A' <= c and c <= 'Z' {
                s.b[i] += 'a' - 'A'
            }
            i += 1
        }
    }
}

function (mutable s: &Scanner).set_error(e: Error) {
    if s.err == nil or (e == err_syntax and s.err != err_syntax) {
        s.err = e
    }
}

// Scanner.resize_range shrinks or grows the array at position oldStart such that
// a new string of size newSize can fit between oldStart and oldEnd.
// Sets the scan point to after the resized range.
function (mutable s: &Scanner).resize_range(old_start: integer, old_end: integer, new_size: integer) {
    s.start = old_start
    {
        let end = old_start + new_size
        if end != old_end {
            let diff = end - old_end
            let mutable b: [byte] = nil
            {
                let n = s.b.length() + diff
                if n > s.b.capacity() {
                    b = ([byte])::with_length(n)
                    b.copy_from(s.b[..<old_start])
                } else {
                    b = s.b[..<n]
                }
            }
            b[end..].copy_from(s.b[old_end..])
            s.b = b
            s.next = end + s.next - s.end
            s.end = end
        }
    }
}

// Scanner.replace replaces the current token with repl.
function (mutable s: &Scanner).replace(repl: string) {
    s.resize_range(s.start, s.end, repl.length())
    s.b[s.start..].copy_from(repl)
}

// Scanner.gobble removes the current token from the input.
// Caller must call scan after calling gobble.
function (mutable s: &Scanner).gobble(e: Error) {
    s.set_error(e)
    if s.start == 0 {
        s.b = s.b[..<+s.b.copy_from(s.b[s.next..])]
        s.end = 0
    } else {
        s.b = s.b[..<s.start - 1 + s.b[s.start - 1..].copy_from(s.b[s.end..])]
        s.end = s.start - 1
    }
    s.next = s.start
}

// Scanner.delete_range removes the given range from s.b before the current token.
function (mutable s: &Scanner).delete_range(start: integer, end: integer) {
    s.b = s.b[..<start + s.b[start..].copy_from(s.b[end..])]
    let diff = end - start
    s.next -= diff
    s.start -= diff
    s.end -= diff
}

// Scanner.scan parses the next token of a BCP 47 string.  Tokens that are larger
// than 8 characters or include non-alphanumeric characters result in an error
// and are gobbled and removed from the output.
// It returns the end position of the last token consumed.
function (mutable s: &Scanner).scan() -> integer {
    let mutable end: integer = 0
    end = s.end
    s.token = nil
    {
        s.start = s.next
        while s.next < s.b.length() {
            let mutable i = bytes::index_byte(s.b[s.next..], '-')
            if i == -1 {
                s.end = s.b.length()
                s.next = s.b.length()
                i = s.end - s.start
            } else {
                s.end = s.next + i
                s.next = s.end + 1
            }
            let token = s.b[s.start..<s.end]
            if i < 1 or i > 8 or not is_alpha_num(token) {
                s.gobble(err_syntax)
                continue
            }
            s.token = token
            return end
        }
    }
    {
        let n = s.b.length()
        if n > 0 and s.b[n - 1] == '-' {
            s.set_error(err_syntax)
            s.b = s.b[..<s.b.length() - 1]
        }
    }
    s.done = true
    return end
}

// Scanner.accept_min_size parses multiple tokens of the given size or greater.
// It returns the end position of the last token consumed.
function (mutable s: &Scanner).accept_min_size(min: integer) -> integer {
    let mutable end: integer = 0
    end = s.end
    s.scan()
    while s.token.length() >= min {
        end = s.end
        s.scan()
    }
    return end
}

// parse parses the given BCP 47 string and returns a valid Tag. If parsing
// failed it returns an error and any part of the tag that could be parsed.
// If parsing succeeded but an unknown value was found, it returns
// ValueError. The Tag returned in this case is just stripped of the unknown
// value. All other values are preserved. It accepts tags in the BCP 47 format
// and extensions to this standard defined in
// https://www.unicode.org/reports/tr35/#Unicode_Language_and_Locale_Identifiers.
export function parse(s: string) -> (Tag, Error) {
    let mutable t = Tag {}
    _ = t
    let mutable err: Error = nil
    _ = err
    if s == "" {
        return (und, err_syntax)
    }
    defer function() {
        if recover() != nil {
            t = und
            err = err_syntax
            return
        }
    }()
    if s.length() <= MAX_ALT_TAGLEN {
        let mutable b = ([byte; MAX_ALT_TAGLEN])::zero()
        for (i, c) in s {
            if 'A' <= c and c <= 'Z' {
                c += 'a' - 'A'
            } else if c == '_' {
                c = '-'
            }
            b[i] = c as byte
        }
        {
            let (t, ok) = grandfathered(b)
            if ok {
                return (t, nil)
            }
        }
    }
    let mutable scan = make_scanner_string(s)
    return parse_inner(&scan, s)
}

function parse_inner(mutable scan: &Scanner, mutable s: string) -> (Tag, Error) {
    let mutable t = Tag {}
    t = und
    let mutable end: integer = 0
    {
        let n = scan.token.length()
        if n <= 1 {
            scan.to_lower(0, scan.b.length())
            if n == 0 or scan.token[0] != 'x' {
                return (t, err_syntax)
            }
            end = parse_extensions(scan)
        } else if n >= 4 {
            return (und, err_syntax)
        } else {
            (t, end) = parse_tag(scan, true)
            {
                let n = scan.token.length()
                if n == 1 {
                    t.p_ext = end as uint16
                    end = parse_extensions(scan)
                } else if end < scan.b.length() {
                    scan.set_error(err_syntax)
                    scan.b = scan.b[..<end]
                }
            }
        }
    }
    if t.p_variant as integer < scan.b.length() {
        if end < s.length() {
            s = s[..<end]
        }
        if s.length() > 0 and tag::compare(s, scan.b) == 0 {
            t.str = s
        } else {
            t.str = scan.b as string
        }
    } else {
        (t.p_variant, t.p_ext) = (0, 0)
    }
    return (t, scan.err)
}

// parse_tag parses language, script, region and variants.
// It returns a Tag and the end position in the input that was parsed.
// If doNorm is true, then <lang>-<extlang> will be normalized to <extlang>.
function parse_tag(mutable scan: &Scanner, do_norm: boolean) -> (Tag, integer) {
    let mutable t = Tag {}
    let mutable end: integer = 0
    let mutable e: Error = nil
    (t.lang_id, e) = get_lang_id(scan.token)
    scan.set_error(e)
    scan.replace(t.lang_id.string())
    let lang_start = scan.start
    end = scan.scan()
    while scan.token.length() == 3 and is_alpha(scan.token[0]) {
        if do_norm {
            let (lang, e) = get_lang_id(scan.token)
            if lang != 0 {
                t.lang_id = lang
                let lang_str = lang.string()
                scan.b[lang_start..].copy_from(lang_str)
                scan.b[lang_start + lang_str.length()] = '-'
                scan.start = lang_start + lang_str.length() + 1
            }
            scan.gobble(e)
        }
        end = scan.scan()
    }
    if scan.token.length() == 4 and is_alpha(scan.token[0]) {
        (t.script_id, e) = get_script_id(SCRIPT, scan.token)
        if t.script_id == 0 {
            scan.gobble(e)
        }
        end = scan.scan()
    }
    {
        let n = scan.token.length()
        if n >= 2 and n <= 3 {
            (t.region_id, e) = get_region_id(scan.token)
            if t.region_id == 0 {
                scan.gobble(e)
            } else {
                scan.replace(t.region_id.string())
            }
            end = scan.scan()
        }
    }
    scan.to_lower(scan.start, scan.b.length())
    t.p_variant = end as byte
    end = parse_variants(scan, end, t)
    t.p_ext = end as uint16
    return (t, end)
}

let separator: [byte] = ['-']

// parse_variants scans tokens as long as each token is a valid variant string.
// Duplicate variants are removed.
function parse_variants(mutable scan: &Scanner, mutable end: integer, t: Tag) -> integer {
    let start = scan.start
    let var_id_buf = ([uint8; 4])::zero()
    let variant_buf = ([[byte]; 4])::zero()
    let mutable var_id = var_id_buf[..<0]
    let mutable variant = variant_buf[..<0]
    let mutable last = -1
    let mutable need_sort = false
    while scan.token.length() >= 4 {
        let (v, ok) = variant_index[scan.token as string]
        if not ok {
            scan.gobble(new_value_error(scan.token))
            scan.scan()
            continue
        }
        var_id = var_id.appending(v)
        variant = variant.appending(scan.token)
        if not need_sort {
            if last < v as integer {
                last = v as integer
            } else {
                need_sort = true
                // There is no legal combinations of more than 7 variants
                // (and this is by no means a useful sequence).
                const MAX_VARIANTS = 8
                if var_id.length() > MAX_VARIANTS {
                    break
                }
            }
        }
        end = scan.end
        scan.scan()
    }
    if need_sort {
        sort::sort(VariantsSort { i: var_id, v: variant })
        let mutable k = 0
        let mutable l = -1
        for (i, v) in var_id {
            let w = v as integer
            if l == w {
                continue
            }
            var_id[k] = var_id[i]
            variant[k] = variant[i]
            k += 1
            l = w
        }
        {
            let str = bytes::join(variant[..<k], separator)
            if str.length() == 0 {
                end = start - 1
            } else {
                scan.resize_range(start, end, str.length())
                scan.b[scan.start..].copy_from(str)
                end = scan.end
            }
        }
    }
    return end
}

struct VariantsSort {
    i: [uint8],
    v: [[byte]],
}

export function (s: VariantsSort).len() -> integer {
    return s.i.length()
}

export function (mutable s: VariantsSort).swap(i: integer, j: integer) {
    (s.i[i], s.i[j]) = (s.i[j], s.i[i])
    (s.v[i], s.v[j]) = (s.v[j], s.v[i])
}

export function (s: VariantsSort).less(i: integer, j: integer) -> boolean {
    return s.i[i] < s.i[j]
}

struct BytesSort {
    b: [[byte]],
    n: integer,
}

export function (b: BytesSort).len() -> integer {
    return b.b.length()
}

export function (mutable b: BytesSort).swap(i: integer, j: integer) {
    (b.b[i], b.b[j]) = (b.b[j], b.b[i])
}

export function (b: BytesSort).less(i: integer, j: integer) -> boolean {
    {
        let mutable k = 0
        while k < b.n {
            if b.b[i][k] == b.b[j][k] {
                k += 1
                continue
            }
            return b.b[i][k] < b.b[j][k]
            k += 1
        }
    }
    return false
}

// parse_extensions parses and normalizes the extensions in the buffer.
// It returns the last position of scan.b that is part of any extension.
// It also trims scan.b to remove excess parts accordingly.
function parse_extensions(mutable scan: &Scanner) -> integer {
    let start = scan.start
    let mutable exts: [[byte]] = []
    let mutable private: [byte] = []
    let mutable end = scan.end
    while scan.token.length() == 1 {
        let ext_start = scan.start
        let ext = scan.token[0]
        end = parse_extension_inner(scan)
        let extension = scan.b[ext_start..<end]
        if extension.length() < 3 or (ext != 'x' and extension.length() < 4) {
            scan.set_error(err_syntax)
            end = ext_start
            continue
        } else if start == ext_start and (ext == 'x' or scan.start == scan.b.length()) {
            scan.b = scan.b[..<end]
            return end
        } else if ext == 'x' {
            private = extension
            break
        }
        exts = exts.appending(extension)
    }
    sort::sort(BytesSort { b: exts, n: 1 })
    if private.length() > 0 {
        exts = exts.appending(private)
    }
    scan.b = scan.b[..<start]
    if exts.length() > 0 {
        scan.b = scan.b.extend(bytes::join(exts, separator))
    } else if start > 0 {
        scan.b = scan.b[..<start - 1]
    }
    return end
}

// parse_extension_inner parses a single extension and returns the position of
// the extension end.
function parse_extension_inner(mutable scan: &Scanner) -> integer {
    let start = scan.start
    let mutable end = scan.end
    when scan.token[0] is {
        'u' => {
            let attr_start = end
            scan.scan()
            {
                let mutable last: [byte] = []
                while scan.token.length() > 2 {
                    if bytes::compare(scan.token, last) != -1 {
                        let p = attr_start + 1
                        scan.next = p
                        let mutable attrs: [[byte]] = []
                        {
                            scan.scan()
                            while scan.token.length() > 2 {
                                attrs = attrs.appending(scan.token)
                                end = scan.end
                                scan.scan()
                            }
                        }
                        sort::sort(BytesSort { b: attrs, n: 3 })
                        scan.b[p..].copy_from(bytes::join(attrs, separator))
                        break
                    }
                    last = scan.token
                    end = scan.end
                    scan.scan()
                }
            }
            let mutable last: [byte] = nil
            let mutable key: [byte] = nil
            {
                let attr_end = end
                while scan.token.length() == 2 {
                    key = scan.token
                    end = scan.end
                    {
                        scan.scan()
                        while end < scan.end and scan.token.length() > 2 {
                            end = scan.end
                            scan.scan()
                        }
                    }
                    if bytes::compare(key, last) != 1 or scan.err != nil {
                        let p = attr_end + 1
                        scan.next = p
                        let mutable keys: [[byte]] = []
                        {
                            scan.scan()
                            while scan.token.length() == 2 {
                                let key_start = scan.start
                                end = scan.end
                                {
                                    scan.scan()
                                    while end < scan.end and scan.token.length() > 2 {
                                        end = scan.end
                                        scan.scan()
                                    }
                                }
                                keys = keys.appending(scan.b[key_start..<end])
                            }
                        }
                        sort::stable(BytesSort { b: keys, n: 2 })
                        {
                            let n = keys.length()
                            if n > 0 {
                                let mutable k = 0
                                {
                                    let mutable i = 1
                                    while i < n {
                                        if not bytes::equal(keys[k][..<2], keys[i][..<2]) {
                                            k += 1
                                            keys[k] = keys[i]
                                        } else if not bytes::equal(keys[k], keys[i]) {
                                            scan.set_error(err_duplicate_key)
                                        }
                                        i += 1
                                    }
                                }
                                keys = keys[..<k + 1]
                            }
                        }
                        let reordered = bytes::join(keys, separator)
                        {
                            let e = p + reordered.length()
                            if e < end {
                                scan.delete_range(e, end)
                                end = e
                            }
                        }
                        scan.b[p..].copy_from(reordered)
                        break
                    }
                    last = key
                }
            }
        }
        't' => {
            scan.scan()
            {
                let n = scan.token.length()
                if n >= 2 and n <= 3 and is_alpha(scan.token[1]) {
                    (_, end) = parse_tag(scan, false)
                    scan.to_lower(start, end)
                }
            }
            while scan.token.length() == 2 and not is_alpha(scan.token[1]) {
                end = scan.accept_min_size(3)
            }
        }
        'x' => {
            end = scan.accept_min_size(1)
        }
        _ => {
            end = scan.accept_min_size(2)
        }
    }
    return end
}

// get_extension returns the name, body and end position of the extension.
function get_extension(s: string, mutable p: integer) -> (integer, string) {
    let mutable end: integer = 0
    if s[p] == '-' {
        p += 1
    }
    if s[p] == 'x' {
        return (s.length(), s[p..])
    }
    end = next_extension(s, p)
    return (end, s[p..<end])
}

// next_extension finds the next extension within the string, searching
// for the -<char>- pattern from position p.
// In the fast majority of cases, language tags will have at most
// one extension and extensions tend to be small.
function next_extension(s: string, mutable p: integer) -> integer {
    {
        let n = s.length() - 3
        while p < n {
            if s[p] == '-' {
                if s[p + 2] == '-' {
                    return p
                }
                p += 3
            } else {
                p += 1
            }
        }
    }
    return s.length()
}
