// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.3 — src/internal/diff/diff.x
module diff

import bytes
import fmt
import sort
import strings

// A pair is a pair of values tracked for both the x and y side of a diff.
// It is typically a pair of line indexes.
struct Pair {
    x: integer,
    y: integer,
}

// diff returns an anchored diff of the two texts old and new
// in the “unified diff” format. If old and new are identical,
// Diff returns a nil slice (no output).
// Unix diff implementations typically look for a diff with
// the smallest number of lines inserted and removed,
// which can in the worst case take time quadratic in the
// number of lines in the texts. As a result, many implementations
// either can be made to run for a long time or cut off the search
// after a predetermined amount of work.
// In contrast, this implementation looks for a diff with the
// smallest number of “unique” lines inserted and removed,
// where unique means a line that appears just once in both old and new.
// We call this an “anchored diff” because the unique lines anchor
// the chosen matching regions. An anchored diff is usually clearer
// than a standard diff, because the algorithm does not try to
// reuse unrelated blank lines or closing braces.
// The algorithm also guarantees to run in O(n log n) time
// instead of the standard O(n²) time.
// Some systems call this approach a “patience diff,” named for
// the “patience sorting” algorithm, itself named for a solitaire card game.
// We avoid that name for two reasons. First, the name has been used
// for a few different variants of the algorithm, so it is imprecise.
// Second, the name is frequently interpreted as meaning that you have
// to wait longer (to be patient) for the diff, meaning that it is a slower algorithm,
// when in fact the algorithm is faster than the standard one.
export function diff(old_name: string, old: [byte], new_name: string, new: [byte]) -> [byte] {
    if bytes::equal(old, new) {
        return nil
    }
    let x = lines(old)
    let y = lines(new)
    let mutable out = bytes::Buffer {}
    fmt::fprintf(&out, "diff %s %s\n", old_name, new_name)
    fmt::fprintf(&out, "--- %s\n", old_name)
    fmt::fprintf(&out, "+++ %s\n", new_name)
    let mutable done = Pair {}
    let mutable chunk = Pair {}
    let mutable count = Pair {}
    let mutable ctext: [string] = nil
    for m in tgs(x, y) {
        if m.x < done.x {
            continue
        }
        let mutable start = m
        while start.x > done.x and start.y > done.y and x[start.x - 1] == y[start.y - 1] {
            start.x -= 1
            start.y -= 1
        }
        let mutable end = m
        while end.x < x.length() and end.y < y.length() and x[end.x] == y[end.y] {
            end.x += 1
            end.y += 1
        }
        for s in x[done.x..<start.x] {
            ctext = ctext.appending("-" + s)
            count.x += 1
        }
        for s in y[done.y..<start.y] {
            ctext = ctext.appending("+" + s)
            count.y += 1
        }
        // If we're not at EOF and have too few common lines,
        // the chunk includes all the common lines and continues.
        const C = 3
        if (end.x < x.length() or end.y < y.length()) and (end.x - start.x < C or (ctext.length() > 0 and end.x - start.x < 2 * C)) {
            for s in x[start.x..<end.x] {
                ctext = ctext.appending(" " + s)
                count.x += 1
                count.y += 1
            }
            done = end
            continue
        }
        if ctext.length() > 0 {
            let mutable n = end.x - start.x
            if n > C {
                n = C
            }
            for s in x[start.x..<start.x + n] {
                ctext = ctext.appending(" " + s)
                count.x += 1
                count.y += 1
            }
            done = Pair { x: start.x + n, y: start.y + n }
            if count.x > 0 {
                chunk.x += 1
            }
            if count.y > 0 {
                chunk.y += 1
            }
            fmt::fprintf(&out, "@@ -%d,%d +%d,%d @@\n", chunk.x, count.x, chunk.y, count.y)
            for s in ctext {
                out.write_string(s)
            }
            count.x = 0
            count.y = 0
            ctext = ctext[..<0]
        }
        if end.x >= x.length() and end.y >= y.length() {
            break
        }
        chunk = Pair { x: end.x - C, y: end.y - C }
        for s in x[chunk.x..<end.x] {
            ctext = ctext.appending(" " + s)
            count.x += 1
            count.y += 1
        }
        done = end
    }
    return out.bytes()
}

// lines returns the lines in the file x, including newlines.
// If the file does not end in a newline, one is supplied
// along with a warning about the missing newline.
function lines(x: [byte]) -> [string] {
    let mutable l = strings::split_after(x as string, "\n")
    if l[l.length() - 1] == "" {
        l = l[..<l.length() - 1]
    } else {
        l[l.length() - 1] += "\n\\ No newline at end of file\n"
    }
    return l
}

// tgs returns the pairs of indexes of the longest common subsequence
// of unique lines in x and y, where a unique line is one that appears
// once in x and once in y.
// The longest common subsequence algorithm is as described in
// Thomas G. Szymanski, “A Special Case of the Maximal Common
// Subsequence Problem,” Princeton TR #170 (January 1975),
// available at https://research.swtch.com/tgs170.pdf.
function tgs(x: [string], y: [string]) -> [Pair] {
    let mutable m = ({string: integer})::new()
    for s in x {
        {
            let c = m[s]
            if c > -2 {
                m[s] = c - 1
            }
        }
    }
    for s in y {
        {
            let c = m[s]
            if c > -8 {
                m[s] = c - 4
            }
        }
    }
    let mutable xi: [integer] = nil
    let mutable yi: [integer] = nil
    let mutable inv: [integer] = nil
    for (i, s) in y {
        if m[s] == -1 + -4 {
            m[s] = yi.length()
            yi = yi.appending(i)
        }
    }
    for (i, s) in x {
        {
            let (j, ok) = m[s]
            if ok and j >= 0 {
                xi = xi.appending(i)
                inv = inv.appending(j)
            }
        }
    }
    let j_1 = inv
    let n = xi.length()
    let mutable t = ([integer])::with_length(n)
    let mutable l = ([integer])::with_length(n)
    for i in 0..<t.length() {
        t[i] = n + 1
    }
    {
        let mutable i_iter_0 = 0
        while i_iter_0 < n {
            let mutable i = i_iter_0
            let k = sort::search(n, function(k: integer) -> boolean {
                return t[k] >= j_1[i]
            })
            t[k] = j_1[i]
            l[i] = k + 1
            i_iter_0 += 1
        }
    }
    let mutable k = 0
    for v in l {
        if k < v {
            k = v
        }
    }
    let mutable seq = ([Pair])::with_length(2 + k)
    seq[1 + k] = Pair { x: x.length(), y: y.length() }
    let lastj = n
    {
        let mutable i = n - 1
        while i >= 0 {
            if l[i] == k and j_1[i] < lastj {
                seq[k] = Pair { x: xi[i], y: yi[j_1[i]] }
                k -= 1
            }
            i -= 1
        }
    }
    seq[0] = Pair { x: 0, y: 0 }
    return seq
}
