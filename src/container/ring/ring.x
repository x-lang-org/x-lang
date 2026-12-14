// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package ring implements operations on circular lists.

// Translated from go1.27.5 src/container/ring/ring.go
module ring

// A Ring is an element of a circular list, or ring.
// Rings do not have a beginning or end; a pointer to any ring element
// serves as reference to the entire ring. Empty rings are represented
// as nil Ring pointers. The zero value for a Ring is a one-element
// ring with a nil Value.
export struct Ring {
    next_field: &Ring,
    prev_field: &Ring,
    export value: any,
}

function (mutable r: &Ring).init() -> &Ring {
    r.next_field = r
    r.prev_field = r
    return r
}

// Ring.next returns the next ring element. r must not be empty.
export function (mutable r: &Ring).next() -> &Ring {
    if r.next_field == nil {
        return r.init()
    }
    return r.next_field
}

// Ring.prev returns the previous ring element. r must not be empty.
export function (mutable r: &Ring).prev() -> &Ring {
    if r.next_field == nil {
        return r.init()
    }
    return r.prev_field
}

// Ring.move moves n % r.Len() elements backward (n < 0) or forward (n >= 0)
// in the ring and returns that ring element. r must not be empty.
export function (mutable r: &Ring).move(mutable n: integer) -> &Ring {
    if r.next_field == nil {
        return r.init()
    }
    when {
        n < 0 => {
            while n < 0 {
                r = r.prev_field
                n += 1
            }
        }
        n > 0 => {
            while n > 0 {
                r = r.next_field
                n -= 1
            }
        }
    }
    return r
}

// new creates a ring of n elements.
export function new(n: integer) -> &Ring {
    if n <= 0 {
        return nil
    }
    let mutable r = &Ring {}
    let mutable p = r
    {
        let mutable i = 1
        while i < n {
            p.next_field = &Ring { prev_field: p }
            p = p.next_field
            i += 1
        }
    }
    p.next_field = r
    r.prev_field = p
    return r
}

// Ring.link connects ring r with ring s such that r.Next()
// becomes s and returns the original value for r.Next().
// r must not be empty.
// If r and s point to the same ring, linking
// them removes the elements between r and s from the ring.
// The removed elements form a subring and the result is a
// reference to that subring (if no elements were removed,
// the result is still the original value for r.Next(),
// and not nil).
// If r and s point to different rings, linking
// them creates a single ring with the elements of s inserted
// after r. The result points to the element following the
// last element of s after insertion.
export function (mutable r: &Ring).link(mutable s: &Ring) -> &Ring {
    let mutable n = r.next()
    if s != nil {
        let mutable p = s.prev()
        r.next_field = s
        s.prev_field = r
        n.prev_field = p
        p.next_field = n
    }
    return n
}

// Ring.unlink removes n % r.Len() elements from the ring r, starting
// at r.Next(). If n % r.Len() == 0, r remains unchanged.
// The result is the removed subring. r must not be empty.
export function (mutable r: &Ring).unlink(n: integer) -> &Ring {
    if n <= 0 {
        return nil
    }
    return r.link(r.move(n + 1))
}

// Ring.len computes the number of elements in ring r.
// It executes in time proportional to the number of elements.
export function (mutable r: &Ring).len() -> integer {
    let mutable n = 0
    if r != nil {
        n = 1
        {
            let mutable p = r.next()
            while p != r {
                n += 1
                p = p.next_field
            }
        }
    }
    return n
}

// Ring.do calls function f on each element of the ring, in forward order.
// The behavior of Do is undefined if f changes *r.
export function (mutable r: &Ring).do(f: (any) -> unit) {
    if r != nil {
        f(r.value)
        {
            let mutable p = r.next()
            while p != r {
                f(p.value)
                p = p.next_field
            }
        }
    }
}
