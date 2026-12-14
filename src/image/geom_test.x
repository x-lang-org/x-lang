// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/image/geom_test.go
module image

import fmt
import testing

export function test_rectangle(mutable t: &testing::T) {
    let in = function(f: Rectangle, g: Rectangle) -> Error {
        if not f.in(g) {
            return fmt::errorf("f=%s, f.In(%s): got false, want true", f, g)
        }
        {
            let mutable y = f.min.y
            while y < f.max.y {
                {
                    let mutable x = f.min.x
                    while x < f.max.x {
                        let p = Point { x: x, y: y }
                        if not p.in(g) {
                            return fmt::errorf("p=%s, p.In(%s): got false, want true", p, g)
                        }
                        x += 1
                    }
                }
                y += 1
            }
        }
        return nil
    }
    let rects: [Rectangle] = [
        rect(0, 0, 10, 10), rect(10, 0, 20, 10), rect(1, 2, 3, 4), rect(4, 6, 10, 10),
        rect(2, 3, 12, 5), rect(-1, -2, 0, 0), rect(-1, -2, 4, 6), rect(-10, -20, 30, 40),
        rect(8, 8, 8, 8), rect(88, 88, 88, 88), rect(6, 5, 4, 3)
    ]
    for r in rects {
        for s in rects {
            let got = r.eq(s)
            let want = in(r, s) == nil and in(s, r) == nil
            if got != want {
                t.common.errorf("Eq: r=%s, s=%s: got %t, want %t", r, s, got, want)
            }
        }
    }
    for r in rects {
        for s in rects {
            let a = r.intersect(s)
            {
                let err = in(a, r)
                if err != nil {
                    t.common.errorf("Intersect: r=%s, s=%s, a=%s, a not in r: %v", r, s, a, err)
                }
            }
            {
                let err = in(a, s)
                if err != nil {
                    t.common.errorf("Intersect: r=%s, s=%s, a=%s, a not in s: %v", r, s, a, err)
                }
            }
            {
                let is_zero = a == Rectangle {}
                let overlaps = r.overlaps(s)
                if is_zero == overlaps {
                    t.common.errorf("Intersect: r=%s, s=%s, a=%s: isZero=%t same as overlaps=%t", r, s, a, is_zero, overlaps)
                }
            }
            let mutable larger_than_a: [Rectangle; 4] = [a, a, a, a]
            larger_than_a[0].min.x -= 1
            larger_than_a[1].min.y -= 1
            larger_than_a[2].max.x += 1
            larger_than_a[3].max.y += 1
            for (i, b) in larger_than_a {
                if b.empty() {
                    continue
                }
                if in(b, r) == nil and in(b, s) == nil {
                    t.common.errorf("Intersect: r=%s, s=%s, a=%s, b=%s, i=%d: intersection could be larger", r, s, a, b, i)
                }
            }
        }
    }
    for r in rects {
        for s in rects {
            let a = r.union(s)
            {
                let err = in(r, a)
                if err != nil {
                    t.common.errorf("Union: r=%s, s=%s, a=%s, r not in a: %v", r, s, a, err)
                }
            }
            {
                let err = in(s, a)
                if err != nil {
                    t.common.errorf("Union: r=%s, s=%s, a=%s, s not in a: %v", r, s, a, err)
                }
            }
            if a.empty() {
                continue
            }
            let mutable smaller_than_a: [Rectangle; 4] = [a, a, a, a]
            smaller_than_a[0].min.x += 1
            smaller_than_a[1].min.y += 1
            smaller_than_a[2].max.x -= 1
            smaller_than_a[3].max.y -= 1
            for (i, b) in smaller_than_a {
                if in(r, b) == nil and in(s, b) == nil {
                    t.common.errorf("Union: r=%s, s=%s, a=%s, b=%s, i=%d: union could be smaller", r, s, a, b, i)
                }
            }
        }
    }
}
