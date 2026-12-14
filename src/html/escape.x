// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package html provides functions for escaping and unescaping HTML text.

// Translated from go1.27.5 src/html/escape.go
module html

import strings
import unicode.utf8

// These replacements permit compatibility with old numeric entities that
// assumed Windows-1252 encoding.
// https://html.spec.whatwg.org/multipage/parsing.html#numeric-character-reference-end-state
let replacement_table: [int32; 32] = [
    '\u20AC', '\u0081', '\u201A', '\u0192', '\u201E', '\u2026', '\u2020', '\u2021', '\u02C6',
    '\u2030', '\u0160', '\u2039', '\u0152', '\u008D', '\u017D', '\u008F', '\u0090', '\u2018',
    '\u2019', '\u201C', '\u201D', '\u2022', '\u2013', '\u2014', '\u02DC', '\u2122', '\u0161',
    '\u203A', '\u0153', '\u009D', '\u017E', '\u0178'
]

// unescape_entity reads an entity like "&lt;" from b[src:] and writes the
// corresponding "<" to b[dst:], returning the incremented dst and src cursors.
// Precondition: b[src] == '&' && dst <= src.
function unescape_entity(mutable b: [byte], dst: integer, src: integer, entity: {string: character}, entity2: {string: [character; 2]}) -> (integer, integer) {
    let mutable dst1: integer = 0
    let mutable src1: integer = 0
    const ATTRIBUTE = false
    let mutable i = 1
    let s = b[src..]
    if s.length() <= 1 {
        b[dst] = b[src]
        return (dst + 1, src + 1)
    }
    if s[i] == '#' {
        if s.length() <= 3 {
            b[dst] = b[src]
            return (dst + 1, src + 1)
        }
        i += 1
        let mutable c = s[i]
        let mutable hex = false
        if c == 'x' or c == 'X' {
            hex = true
            i += 1
        }
        let mutable x = '\x00'
        while i < s.length() {
            c = s[i]
            i += 1
            if hex {
                if '0' <= c and c <= '9' {
                    x = 16 * x + (c as character) - '0'
                    continue
                } else if 'a' <= c and c <= 'f' {
                    x = 16 * x + (c as character) - 'a' + 10
                    continue
                } else if 'A' <= c and c <= 'F' {
                    x = 16 * x + (c as character) - 'A' + 10
                    continue
                }
            } else if '0' <= c and c <= '9' {
                x = 10 * x + (c as character) - '0'
                continue
            }
            if c != ';' {
                i -= 1
            }
            break
        }
        if i <= 3 {
            b[dst] = b[src]
            return (dst + 1, src + 1)
        }
        if 0x80 <= x and x <= 0x9F {
            x = replacement_table[x - 0x80]
        } else if x == 0 or (0xD800 <= x and x <= 0xDFFF) or x > 0x10FFFF {
            x = '\uFFFD'
        }
        return (dst + utf8::encode_rune(b[dst..], x), src + i)
    }
    while i < s.length() {
        let c = s[i]
        i += 1
        if ('a' <= c and c <= 'z') or ('A' <= c and c <= 'Z') or ('0' <= c and c <= '9') {
            continue
        }
        if c != ';' {
            i -= 1
        }
        break
    }
    let entity_name = s[1..<i]
    if entity_name.length() == 0 {
    } else if ATTRIBUTE and entity_name[entity_name.length() - 1] != ';' and s.length() > i and s[i] == '=' {
    } else {
        {
            let x = entity[entity_name as string]
            if x != 0 {
                return (dst + utf8::encode_rune(b[dst..], x), src + i)
            } else {
                {
                    let x = entity2[entity_name as string]
                    if x[0] != 0 {
                        let dst1 = dst + utf8::encode_rune(b[dst..], x[0])
                        return (dst1 + utf8::encode_rune(b[dst1..], x[1]), src + i)
                    } else if not ATTRIBUTE {
                        let mutable max_len = entity_name.length() - 1
                        if max_len > LONGEST_ENTITY_WITHOUT_SEMICOLON {
                            max_len = LONGEST_ENTITY_WITHOUT_SEMICOLON
                        }
                        {
                            let mutable j = max_len
                            while j > 1 {
                                {
                                    let x = entity[entity_name[..<j] as string]
                                    if x != 0 {
                                        return (dst + utf8::encode_rune(b[dst..], x), src + j + 1)
                                    }
                                }
                                j -= 1
                            }
                        }
                    }
                }
            }
        }
    }
    (dst1, src1) = (dst + i, src + i)
    b[dst..<dst1].copy_from(b[src..<src1])
    return (dst1, src1)
}

let mutable html_escaper = strings::new_replacer("&", "&amp;", "'", "&#39;", "<", "&lt;", ">", "&gt;", "\"", "&#34;")

// escape_string escapes special characters like "<" to become "&lt;". It
// escapes only five such characters: <, >, &, ' and ".
// [UnescapeString](EscapeString(s)) == s always holds, but the converse isn't
// always true.
export function escape_string(s: string) -> string {
    return html_escaper.replace(s)
}

// unescape_string unescapes entities like "&lt;" to become "<". It unescapes a
// larger range of entities than `escape_string` escapes. For example, "&aacute;"
// unescapes to "á", as does "&#225;" and "&#xE1;".
// UnescapeString([EscapeString](s)) == s always holds, but the converse isn't
// always true.
export function unescape_string(s: string) -> string {
    let mutable i = strings::index_byte(s, '&')
    if i < 0 {
        return s
    }
    let b = s as [byte]
    let (entity, entity2) = entity_maps()
    let (mutable dst, mutable src) = unescape_entity(b, i, i, entity, entity2)
    while s[src..].length() > 0 {
        if s[src] == '&' {
            i = 0
        } else {
            i = strings::index_byte(s[src..], '&')
        }
        if i < 0 {
            dst += b[dst..].copy_from(s[src..])
            break
        }
        if i > 0 {
            b[dst..].copy_from(s[src..<src + i])
        }
        (dst, src) = unescape_entity(b, dst + i, src + i, entity, entity2)
    }
    return b[..<dst] as string
}
