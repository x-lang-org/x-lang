// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/vendor/golang.org/x/net/quic/rangeset.go
module quic

// A rangeset is a set of int64s, stored as an ordered list of non-overlapping,
// non-empty ranges.
// Rangesets are efficient for small numbers of ranges,
// which is expected to be the common case.
type Rangeset<T: int64> = [I64range<T>]

struct I64range<T: int64> {
    start: T,
    end: T,
}

// I64range.size returns the size of the range.
function (r: I64range<T>).size() -> T {
    return r.end - r.start
}

// I64range.contains reports whether v is in the range.
function (r: I64range<T>).contains(v: T) -> boolean {
    return r.start <= v and v < r.end
}

// Rangeset.add adds [start, end) to the set, combining it with existing ranges if necessary.
function (mutable s: &Rangeset<T>).add(start: T, end: T) {
    if start == end {
        return
    }
    for i in 0..<(*s).length() {
        let mutable r = &(*s)[i]
        if r.start > end {
            s.insertrange(i, start, end)
            return
        }
        if start > r.end {
            continue
        }
        if start < r.start {
            r.start = start
        }
        if end <= r.end {
            return
        }
        r.end = end
        let mutable j = i + 1
        while j < (*s).length() and r.end >= (*s)[j].start {
            {
                let e = (*s)[j].end
                if e > r.end {
                    r.end = e
                }
            }
            j += 1
        }
        s.removeranges(i + 1, j)
        return
    }
    *s = (*s).appending(I64range<T> { start: start, end: end })
}

// Rangeset.sub removes [start, end) from the set.
function (mutable s: &Rangeset<T>).sub(start: T, end: T) {
    let mutable removefrom = -1
    let mutable removeto = -1
    for i in 0..<(*s).length() {
        let mutable r = &(*s)[i]
        if end < r.start {
            break
        }
        if r.end < start {
            continue
        }
        when {
            start <= r.start and end >= r.end => {
                if removefrom == -1 {
                    removefrom = i
                }
                removeto = i + 1
            }
            start <= r.start => {
                r.start = end
            }
            end >= r.end => {
                r.end = start
            }
            _ => {
                let rend = r.end
                r.end = start
                s.insertrange(i + 1, end, rend)
                return
            }
        }
    }
    if removefrom != -1 {
        s.removeranges(removefrom, removeto)
    }
}

// Rangeset.contains reports whether s contains v.
function (s: Rangeset<T>).contains(v: T) -> boolean {
    for r in s {
        if v >= r.end {
            continue
        }
        if r.start <= v {
            return true
        }
        return false
    }
    return false
}

// Rangeset.range_containing returns the range containing v, or the range [0,0) if v is not in s.
function (s: Rangeset<T>).range_containing(v: T) -> I64range<T> {
    for r in s {
        if v >= r.end {
            continue
        }
        if r.start <= v {
            return r
        }
        break
    }
    return I64range<T> { start: 0, end: 0 }
}

// Rangeset.min returns the minimum value in the set, or 0 if empty.
function (s: Rangeset<T>).min() -> T {
    if s.length() == 0 {
        return 0
    }
    return s[0].start
}

// Rangeset.max returns the maximum value in the set, or 0 if empty.
function (s: Rangeset<T>).max() -> T {
    if s.length() == 0 {
        return 0
    }
    return s[s.length() - 1].end - 1
}

// Rangeset.end returns the end of the last range in the set, or 0 if empty.
function (s: Rangeset<T>).end() -> T {
    if s.length() == 0 {
        return 0
    }
    return s[s.length() - 1].end
}

// Rangeset.num_ranges returns the number of ranges in the rangeset.
function (s: Rangeset<T>).num_ranges() -> integer {
    return s.length()
}

// Rangeset.size returns the size of all ranges in the rangeset.
function (s: Rangeset<T>).size() -> T {
    let mutable total: T = T::zero()
    for r in s {
        total += r.size()
    }
    return total
}

// Rangeset.isrange reports if the rangeset covers exactly the range [start, end).
function (s: Rangeset<T>).isrange(start: T, end: T) -> boolean {
    when s.length() is {
        0 => {
            return start == 0 and end == 0
        }
        1 => {
            return s[0].start == start and s[0].end == end
        }
    }
    return false
}

// Rangeset.removeranges removes ranges [i,j).
function (mutable s: &Rangeset<T>).removeranges(i: integer, j: integer) {
    if i == j {
        return
    }
    (*s)[i..].copy_from((*s)[j..])
    *s = (*s)[..<(*s).length() - (j - i)]
}

// insert adds a new range at index i.
function (mutable s: &Rangeset<T>).insertrange(i: integer, start: T, end: T) {
    *s = (*s).appending(I64range<T> {})
    (*s)[i + 1..].copy_from((*s)[i..])
    (*s)[i] = I64range<T> { start: start, end: end }
}
