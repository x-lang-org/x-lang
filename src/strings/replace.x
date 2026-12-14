// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/strings/replace.go
module strings

import io
import sync

// Replacer replaces a list of strings with replacements.
// It is safe for concurrent use by multiple tasks.
export struct Replacer {
    once: sync::Once,
    r: Replacer_inner,
    oldnew: [string],
}

// Replacer_inner is the interface that a replacement algorithm needs to implement.
interface Replacer_inner {
    function replace(s: string) -> string
    function write_string(w: io::Writer, s: string) -> (integer, Error)
}

// new_replacer returns a new `Replacer` from a list of old, new string
// pairs. Replacements are performed in the order they appear in the
// target string, without overlapping matches. The old string
// comparisons are done in argument order.
// NewReplacer panics if given an odd number of arguments.
export function new_replacer(oldnew: [string]...) -> &Replacer {
    if oldnew.length() % 2 == 1 {
        panic("strings.NewReplacer: odd argument count")
    }
    return &Replacer { oldnew: (nil as [string]).extend(oldnew) }
}

function (mutable r: &Replacer).build_once() {
    r.r = r.build()
    r.oldnew = nil
}

function (b: &Replacer).build() -> Replacer_inner {
    let oldnew = b.oldnew
    if oldnew.length() == 2 and oldnew[0].length() > 1 {
        return make_single_string_replacer(oldnew[0], oldnew[1])
    }
    let mutable all_new_bytes = true
    {
        let mutable i = 0
        while i < oldnew.length() {
            if oldnew[i].length() != 1 {
                return make_generic_replacer(oldnew)
            }
            if oldnew[i + 1].length() != 1 {
                all_new_bytes = false
            }
            i += 2
        }
    }
    if all_new_bytes {
        let mutable r = ByteReplacer::zero()
        for i in 0..<r.length() {
            r[i] = i as byte
        }
        {
            let mutable i = oldnew.length() - 2
            while i >= 0 {
                let o = oldnew[i][0]
                let n = oldnew[i + 1][0]
                r[o] = n
                i -= 2
            }
        }
        return &r
    }
    let mutable r = ByteStringReplacer { to_replace: ([string])::with_capacity(oldnew.length() / 2) }
    {
        let mutable i = oldnew.length() - 2
        while i >= 0 {
            let o = oldnew[i][0]
            let n = oldnew[i + 1]
            if r.replacements[o] == nil {
                r.to_replace = r.to_replace.appending([o] as string)
            }
            r.replacements[o] = n as [byte]
            i -= 2
        }
    }
    return &r
}

// Replacer.replace returns a copy of s with all replacements performed.
export function (mutable r: &Replacer).replace(s: string) -> string {
    r.once.do(r.build_once)
    return r.r.replace(s)
}

// Replacer.write_string writes s to w with all replacements performed.
export function (mutable r: &Replacer).write_string(w: io::Writer, s: string) -> (integer, Error) {
    r.once.do(r.build_once)
    return r.r.write_string(w, s)
}

// TrieNode is a node in a lookup trie for prioritized key/value pairs. Keys
// and values may be empty. For example, the trie containing keys "ax", "ay",
// "bcbc", "x" and "xy" could have eight nodes:
// n0  -
// n1  a-
// n2  .x+
// n3  .y+
// n4  b-
// n5  .cbc+
// n6  x+
// n7  .y+
// n0 is the root node, and its children are n1, n4 and n6; n1's children are
// n2 and n3; n4's child is n5; n6's child is n7. Nodes n0, n1 and n4 (marked
// with a trailing "-") are partial keys, and nodes n2, n3, n5, n6 and n7
// (marked with a trailing "+") are complete keys.
struct TrieNode {
    value: string,
    priority: integer,
    prefix: string,
    next: &TrieNode,
    table: [&TrieNode],
}

function (mutable t: &TrieNode).add(key: string, val: string, priority: integer, r: &GenericReplacer) {
    if key == "" {
        if t.priority == 0 {
            t.value = val
            t.priority = priority
        }
        return
    }
    if t.prefix != "" {
        let mutable n: integer = 0
        while n < t.prefix.length() and n < key.length() {
            if t.prefix[n] != key[n] {
                break
            }
            n += 1
        }
        if n == t.prefix.length() {
            t.next.add(key[n..], val, priority, r)
        } else if n == 0 {
            let mutable prefix_node: &TrieNode = nil
            if t.prefix.length() == 1 {
                prefix_node = t.next
            } else {
                prefix_node = &TrieNode { prefix: t.prefix[1..], next: t.next }
            }
            let mutable key_node = &TrieNode {}
            t.table = ([&TrieNode])::with_length(r.table_size)
            t.table[r.mapping[t.prefix[0]]] = prefix_node
            t.table[r.mapping[key[0]]] = key_node
            t.prefix = ""
            t.next = nil
            key_node.add(key[1..], val, priority, r)
        } else {
            let mutable next = &TrieNode { prefix: t.prefix[n..], next: t.next }
            t.prefix = t.prefix[..<n]
            t.next = next
            next.add(key[n..], val, priority, r)
        }
    } else if t.table != nil {
        let m = r.mapping[key[0]]
        if t.table[m] == nil {
            t.table[m] = &TrieNode {}
        }
        t.table[m].add(key[1..], val, priority, r)
    } else {
        t.prefix = key
        t.next = &TrieNode {}
        t.next.add("", val, priority, r)
    }
}

function (mutable r: &GenericReplacer).lookup(mutable s: string, ignore_root: boolean) -> (string, integer, boolean) {
    let mutable val: string = ""
    let mutable keylen: integer = 0
    let mutable found: boolean = false
    let mutable best_priority = 0
    let mutable node = &r.root
    let mutable n = 0
    while node != nil {
        if node.priority > best_priority and not (ignore_root and node == &r.root) {
            best_priority = node.priority
            val = node.value
            keylen = n
            found = true
        }
        if s == "" {
            break
        }
        if node.table != nil {
            let index = r.mapping[s[0]]
            if index as integer == r.table_size {
                break
            }
            node = node.table[index]
            s = s[1..]
            n += 1
        } else if node.prefix != "" and has_prefix(s, node.prefix) {
            n += node.prefix.length()
            s = s[node.prefix.length()..]
            node = node.next
        } else {
            break
        }
    }
    return (val, keylen, found)
}

// GenericReplacer is the fully generic algorithm.
// It's used as a fallback when nothing faster can be used.
struct GenericReplacer {
    root: TrieNode,
    table_size: integer,
    mapping: [byte; 256],
}

function make_generic_replacer(oldnew: [string]) -> &GenericReplacer {
    let mutable r = &GenericReplacer {}
    {
        let mutable i = 0
        while i < oldnew.length() {
            let key = oldnew[i]
            {
                let mutable j = 0
                while j < key.length() {
                    r.mapping[key[j]] = 1
                    j += 1
                }
            }
            i += 2
        }
    }
    for b in r.mapping {
        r.table_size += b as integer
    }
    let mutable index: byte = 0
    for (i, b) in r.mapping {
        if b == 0 {
            r.mapping[i] = r.table_size as byte
        } else {
            r.mapping[i] = index
            index += 1
        }
    }
    r.root.table = ([&TrieNode])::with_length(r.table_size)
    {
        let mutable i = 0
        while i < oldnew.length() {
            r.root.add(oldnew[i], oldnew[i + 1], oldnew.length() - i, r)
            i += 2
        }
    }
    return r
}

type AppendSliceWriter = [byte]

// AppendSliceWriter.write writes to the buffer to satisfy `io::Writer`.
export function (mutable w: &AppendSliceWriter).write(p: [byte]) -> (integer, Error) {
    *w = (*w).extend(p)
    return (p.length(), nil)
}

// AppendSliceWriter.write_string writes to the buffer without string->[byte]->string allocations.
export function (mutable w: &AppendSliceWriter).write_string(s: string) -> (integer, Error) {
    *w = (*w).extend(s)
    return (s.length(), nil)
}

struct StringWriter {
    w: io::Writer,
}

export function (w: StringWriter).write_string(s: string) -> (integer, Error) {
    return w.w.write(s as [byte])
}

function get_string_writer(w: io::Writer) -> io::StringWriter {
    let (mutable sw, ok) = try_as<io::StringWriter>(w)
    if not ok {
        sw = StringWriter { w: w }
    }
    return sw
}

export function (mutable r: &GenericReplacer).replace(s: string) -> string {
    let mutable buf = AppendSliceWriter::with_capacity(s.length())
    r.write_string(&buf, s)
    return buf as string
}

export function (mutable r: &GenericReplacer).write_string(w: io::Writer, s: string) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let sw = get_string_writer(w)
    let mutable last: integer = 0
    let mutable wn: integer = 0
    let mutable prev_match_empty: boolean = false
    {
        let mutable i = 0
        while i <= s.length() {
            if i != s.length() and r.root.priority == 0 {
                let index = r.mapping[s[i]] as integer
                if index == r.table_size or r.root.table[index] == nil {
                    i += 1
                    continue
                }
            }
            let (val, keylen, match) = r.lookup(s[i..], prev_match_empty)
            prev_match_empty = match and keylen == 0
            if match {
                (wn, err) = sw.write_string(s[last..<i])
                n += wn
                if err != nil {
                    return (n, err)
                }
                (wn, err) = sw.write_string(val)
                n += wn
                if err != nil {
                    return (n, err)
                }
                i += keylen
                last = i
                continue
            }
            i += 1
        }
    }
    if last != s.length() {
        (wn, err) = sw.write_string(s[last..])
        n += wn
    }
    return (n, err)
}

// SingleStringReplacer is the implementation that's used when there is only
// one string to replace (and that string has more than one byte).
struct SingleStringReplacer {
    finder: &StringFinder,
    value: string,
}

function make_single_string_replacer(pattern: string, value: string) -> &SingleStringReplacer {
    return &SingleStringReplacer { finder: make_string_finder(pattern), value: value }
}

export function (mutable r: &SingleStringReplacer).replace(s: string) -> string {
    let mutable buf = Builder {}
    let mutable i = 0
    let mutable matched = false
    loop {
        let match = r.finder.next(s[i..])
        if match == -1 {
            break
        }
        matched = true
        buf.grow(match + r.value.length())
        buf.write_string(s[i..<i + match])
        buf.write_string(r.value)
        i += match + r.finder.pattern.length()
    }
    if not matched {
        return s
    }
    buf.write_string(s[i..])
    return buf.string()
}

export function (mutable r: &SingleStringReplacer).write_string(w: io::Writer, s: string) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let sw = get_string_writer(w)
    let mutable i: integer = 0
    let mutable wn: integer = 0
    loop {
        let match = r.finder.next(s[i..])
        if match == -1 {
            break
        }
        (wn, err) = sw.write_string(s[i..<i + match])
        n += wn
        if err != nil {
            return (n, err)
        }
        (wn, err) = sw.write_string(r.value)
        n += wn
        if err != nil {
            return (n, err)
        }
        i += match + r.finder.pattern.length()
    }
    (wn, err) = sw.write_string(s[i..])
    n += wn
    return (n, err)
}

// ByteReplacer is the implementation that's used when all the "old"
// and "new" values are single ASCII bytes.
// The array contains replacement bytes indexed by old byte.
type ByteReplacer = [byte; 256]

export function (r: &ByteReplacer).replace(s: string) -> string {
    let mutable buf: [byte] = nil
    {
        let mutable i = 0
        while i < s.length() {
            let b = s[i]
            if r[b] != b {
                if buf == nil {
                    buf = s as [byte]
                }
                buf[i] = r[b]
            }
            i += 1
        }
    }
    if buf == nil {
        return s
    }
    return buf as string
}

export function (r: &ByteReplacer).write_string(w: io::Writer, s: string) -> (integer, Error) {
    let mutable n: integer = 0
    let sw = get_string_writer(w)
    let mutable last = 0
    {
        let mutable i = 0
        while i < s.length() {
            let b = s[i]
            if r[b] == b {
                i += 1
                continue
            }
            if last != i {
                let (wn, err) = sw.write_string(s[last..<i])
                n += wn
                if err != nil {
                    return (n, err)
                }
            }
            last = i + 1
            let (nw, err) = w.write(r[b..<(b as integer) + 1])
            n += nw
            if err != nil {
                return (n, err)
            }
            i += 1
        }
    }
    if last != s.length() {
        let (nw, err) = sw.write_string(s[last..])
        n += nw
        if err != nil {
            return (n, err)
        }
    }
    return (n, nil)
}

// ByteStringReplacer is the implementation that's used when all the
// "old" values are single ASCII bytes but the "new" values vary in size.
struct ByteStringReplacer {
    replacements: [[byte]; 256],
    to_replace: [string],
}

// COUNT_CUT_OFF controls the ratio of a string length to a number of replacements
// at which (*byteStringReplacer).Replace switches algorithms.
// For strings with higher ration of length to replacements than that value,
// we call Count, for each replacement from toReplace.
// For strings, with a lower ratio we use simple loop, because of Count overhead.
// countCutOff is an empirically determined overhead multiplier.
// TODO(tocarip) revisit once we have register-based abi/mid-stack inlining.
const COUNT_CUT_OFF = 8

export function (r: &ByteStringReplacer).replace(s: string) -> string {
    let mutable new_size = s.length()
    let mutable any_changes = false
    if r.to_replace.length() * COUNT_CUT_OFF <= s.length() {
        for x in r.to_replace {
            {
                let c = count(s, x)
                if c != 0 {
                    new_size += c * (r.replacements[x[0]].length() - 1)
                    any_changes = true
                }
            }
        }
    } else {
        {
            let mutable i = 0
            while i < s.length() {
                let b = s[i]
                if r.replacements[b] != nil {
                    new_size += r.replacements[b].length() - 1
                    any_changes = true
                }
                i += 1
            }
        }
    }
    if not any_changes {
        return s
    }
    let mutable buf = ([byte])::with_length(new_size)
    let mutable j = 0
    {
        let mutable i = 0
        while i < s.length() {
            let b = s[i]
            if r.replacements[b] != nil {
                j += buf[j..].copy_from(r.replacements[b])
            } else {
                buf[j] = b
                j += 1
            }
            i += 1
        }
    }
    return buf as string
}

export function (r: &ByteStringReplacer).write_string(w: io::Writer, s: string) -> (integer, Error) {
    let mutable n: integer = 0
    let mutable err: Error = nil
    let sw = get_string_writer(w)
    let mutable last = 0
    {
        let mutable i = 0
        while i < s.length() {
            let b = s[i]
            if r.replacements[b] == nil {
                i += 1
                continue
            }
            if last != i {
                let (nw, err) = sw.write_string(s[last..<i])
                n += nw
                if err != nil {
                    return (n, err)
                }
            }
            last = i + 1
            let (nw, err) = w.write(r.replacements[b])
            n += nw
            if err != nil {
                return (n, err)
            }
            i += 1
        }
    }
    if last != s.length() {
        let mutable nw: integer = 0
        (nw, err) = sw.write_string(s[last..])
        n += nw
    }
    return (n, err)
}
