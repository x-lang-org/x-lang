// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/strings/export_test.go
module strings

export function (mutable r: &Replacer).replacer() -> any {
    r.once.do(r.build_once)
    return r.r
}

export function (mutable r: &Replacer).print_trie() -> string {
    r.once.do(r.build_once)
    let mutable gen = assert_as<&GenericReplacer>(r.r)
    return gen.print_node(&gen.root, 0)
}

function (mutable r: &GenericReplacer).print_node(t: &TrieNode, depth: integer) -> string {
    let mutable s: string = ""
    if t.priority > 0 {
        s += "+"
    } else {
        s += "-"
    }
    s += "\n"
    if t.prefix != "" {
        s += repeat(".", depth) + t.prefix
        s += r.print_node(t.next, depth + t.prefix.length())
    } else if t.table != nil {
        for (b, m) in r.mapping {
            if m as integer != r.table_size and t.table[m] != nil {
                s += repeat(".", depth) + ([b as byte] as string)
                s += r.print_node(t.table[m], depth + 1)
            }
        }
    }
    return s
}

export function string_find(pattern: string, text: string) -> integer {
    return make_string_finder(pattern).next(text)
}

export function dump_tables(pattern: string) -> ([integer], [integer]) {
    let finder = make_string_finder(pattern)
    return (finder.bad_char_skip[..], finder.good_suffix_skip)
}
