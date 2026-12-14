// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/runtime/pprof/map.go
module pprof

import unsafe

// A profMap is a map from (stack, tag) to mapEntry.
// It grows without bound, but that's assumed to be OK.
struct ProfMap {
    hash: {uintptr: &ProfMapEntry},
    all: &ProfMapEntry,
    last: &ProfMapEntry,
    free: [ProfMapEntry],
    free_stk: [uintptr],
}

// A profMapEntry is a single entry in the profMap.
struct ProfMapEntry {
    next_hash: &ProfMapEntry,
    next_all: &ProfMapEntry,
    stk: [uintptr],
    tag: unsafe::Pointer,
    count: int64,
}

function (mutable m: &ProfMap).lookup(stk: [uint64], tag: unsafe::Pointer) -> &ProfMapEntry {
    let mutable h = 0 as uintptr
    for x in stk {
        h = (h << 8) | (h >> (8 * (unsafe::sizeof(h) - 1)))
        h += (x as uintptr) * 41
    }
    h = (h << 8) | (h >> (8 * (unsafe::sizeof(h) - 1)))
    h += (tag as uintptr) * 41
    let mutable last: &ProfMapEntry = nil
    label 'search:
    let mutable e = m.hash[h]
    while e != nil {
        if e.stk.length() != stk.length() or e.tag != tag {
            (last, e) = (e, e.next_hash)
            continue
        }
        for j in 0..<stk.length() {
            if e.stk[j] != stk[j] as uintptr {
                (last, e) = (e, e.next_hash)
                continue 'search
            }
        }
        if last != nil {
            last.next_hash = e.next_hash
            e.next_hash = m.hash[h]
            m.hash[h] = e
        }
        return e
        (last, e) = (e, e.next_hash)
    }
    if m.free.length() < 1 {
        m.free = ([ProfMapEntry])::with_length(128)
    }
    let mutable e = &m.free[0]
    m.free = m.free[1..]
    e.next_hash = m.hash[h]
    e.tag = tag
    if m.free_stk.length() < stk.length() {
        m.free_stk = ([uintptr])::with_length(1024)
    }
    e.stk = m.free_stk[..<stk.length()].clip()
    m.free_stk = m.free_stk[stk.length()..]
    for j in 0..<stk.length() {
        e.stk[j] = stk[j] as uintptr
    }
    if m.hash == nil {
        m.hash = ({uintptr: &ProfMapEntry})::new()
    }
    m.hash[h] = e
    if m.all == nil {
        m.all = e
        m.last = e
    } else {
        m.last.next_all = e
        m.last = e
    }
    return e
}
