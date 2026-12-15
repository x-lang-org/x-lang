// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.2 — src/maps/iter_test.x
module maps

import slices
import testing

export function test_all(mutable t: &testing::T) {
    {
        let mutable size = 0
        while size < 10 {
            let mutable m = ({integer: integer})::new()
            for i in 0..<size {
                m[i] = i
            }
            let mutable cnt = 0
            for (i, v) in all(m) {
                let (v1, ok) = m[i]
                if not ok or v != v1 {
                    t.errorf("at iteration %d got %d, %d want %d, %d", cnt, i, v, i, v1)
                }
                cnt += 1
            }
            if cnt != size {
                t.errorf("read %d values expected %d", cnt, size)
            }
            size += 1
        }
    }
}

export function test_keys(mutable t: &testing::T) {
    {
        let mutable size = 0
        while size < 10 {
            let mutable want: [integer] = nil
            let mutable m = ({integer: integer})::new()
            for i in 0..<size {
                m[i] = i
                want = want.appending(i)
            }
            let mutable got: [integer] = nil
            for k in keys(m) {
                got = got.appending(k)
            }
            slices::sort(got)
            if not slices::equal(got, want) {
                t.errorf("Keys(%v) = %v, want %v", m, got, want)
            }
            size += 1
        }
    }
}

export function test_values(mutable t: &testing::T) {
    {
        let mutable size = 0
        while size < 10 {
            let mutable want: [integer] = nil
            let mutable m = ({integer: integer})::new()
            for i in 0..<size {
                m[i] = i
                want = want.appending(i)
            }
            let mutable got: [integer] = nil
            for v in values(m) {
                got = got.appending(v)
            }
            slices::sort(got)
            if not slices::equal(got, want) {
                t.errorf("Values(%v) = %v, want %v", m, got, want)
            }
            size += 1
        }
    }
}

export function test_insert(mutable t: &testing::T) {
    let got: {integer: integer} = { 1: 1, 2: 1 }
    insert(got, function(yield: (integer, integer) -> boolean) {
        {
            let mutable i = 0
            while i < 10 {
                if not yield(i, i + 1) {
                    return
                }
                i += 2
            }
        }
    })
    let mutable want: {integer: integer} = { 1: 1, 2: 1 }
    for (i, v) in (({integer: integer}) { 0: 1, 2: 3, 4: 5, 6: 7, 8: 9 }) {
        want[i] = v
    }
    if not equal(got, want) {
        t.errorf("Insert got: %v, want: %v", got, want)
    }
}

export function test_collect(mutable t: &testing::T) {
    let m: {integer: integer} = { 0: 1, 2: 3, 4: 5, 6: 7, 8: 9 }
    let got = collect(all(m))
    if not equal(got, m) {
        t.errorf("Collect got: %v, want: %v", got, m)
    }
}
