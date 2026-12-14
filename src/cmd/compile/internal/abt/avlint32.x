// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/abt/avlint32.go
module abt

import fmt
import strconv
import strings

export const LEAF_HEIGHT = 1

export const ZERO_HEIGHT = 0

export const NOT_KEY32 = (-0x80000000) as int32

// T is the exported applicative balanced tree data type.
// A T can be used as a value; updates to one copy of the value
// do not change other copies.
export struct T {
    root: &Node32,
    size_field: integer,
}

// Node32 is the internal tree node data type
struct Node32 {
    left: &Node32,
    right: &Node32,
    data: any,
    key: int32,
    height_: int8,
}

function make_node(key: int32) -> &Node32 {
    return &Node32 { key: key, height_: LEAF_HEIGHT }
}

// T.is_empty returns true iff t is empty.
export function (t: &T).is_empty() -> boolean {
    return t.root == nil
}

// T.is_single returns true iff t is a singleton (leaf).
export function (mutable t: &T).is_single() -> boolean {
    return t.root != nil and t.root.is_leaf()
}

// T.visit_in_order applies f to the key and data pairs in t,
// with keys ordered from smallest to largest.
export function (mutable t: &T).visit_in_order(f: (int32, any) -> unit) {
    if t.root == nil {
        return
    }
    t.root.visit_in_order(f)
}

function (n: &Node32).nil_or_data() -> any {
    if n == nil {
        return nil
    }
    return n.data
}

function (n: &Node32).nil_or_key_and_data() -> (int32, any) {
    let mutable k: int32 = 0
    let mutable d: any = nil
    if n == nil {
        k = NOT_KEY32
        d = nil
    } else {
        k = n.key
        d = n.data
    }
    return (k, d)
}

function (n: &Node32).height() -> int8 {
    if n == nil {
        return 0
    }
    return n.height_
}

// T.find returns the data associated with x in the tree, or
// nil if x is not in the tree.
export function (mutable t: &T).find(x: int32) -> any {
    return t.root.find(x).nil_or_data()
}

// T.insert either adds x to the tree if x was not previously
// a key in the tree, or updates the data for x in the tree if
// x was already a key in the tree.  The previous data associated
// with x is returned, and is nil if x was not previously a
// key in the tree.
export function (mutable t: &T).insert(x: int32, data: any) -> any {
    if x == NOT_KEY32 {
        panic("Cannot use sentinel value -0x80000000 as key")
    }
    let mutable n = t.root
    let mutable newroot: &Node32 = nil
    let mutable o: &Node32 = nil
    if n == nil {
        n = make_node(x)
        newroot = n
    } else {
        (newroot, n, o) = n.a_insert(x)
    }
    let mutable r: any = nil
    if o != nil {
        r = o.data
    } else {
        t.size_field += 1
    }
    n.data = data
    t.root = newroot
    return r
}

export function (t: &T).copy() -> &T {
    let mutable u = *t
    return &u
}

export function (mutable t: &T).delete(x: int32) -> any {
    let mutable n = t.root
    if n == nil {
        return nil
    }
    let (d, s) = n.a_delete(x)
    if d == nil {
        return nil
    }
    t.root = s
    t.size_field -= 1
    return d.data
}

export function (mutable t: &T).delete_min() -> (int32, any) {
    let mutable n = t.root
    if n == nil {
        return (NOT_KEY32, nil)
    }
    let (d, s) = n.a_delete_min()
    if d == nil {
        return (NOT_KEY32, nil)
    }
    t.root = s
    t.size_field -= 1
    return (d.key, d.data)
}

export function (mutable t: &T).delete_max() -> (int32, any) {
    let mutable n = t.root
    if n == nil {
        return (NOT_KEY32, nil)
    }
    let (d, s) = n.a_delete_max()
    if d == nil {
        return (NOT_KEY32, nil)
    }
    t.root = s
    t.size_field -= 1
    return (d.key, d.data)
}

export function (t: &T).size() -> integer {
    return t.size_field
}

// T.intersection returns the intersection of t and u, where the result
// data for any common keys is given by f(t's data, u's data) -- f need
// not be symmetric.  If f returns nil, then the key and data are not
// added to the result.  If f itself is nil, then whatever value was
// already present in the smaller set is used.
export function (mutable t: &T).intersection(mutable u: &T, f: (any, any) -> any) -> &T {
    if t.size() == 0 or u.size() == 0 {
        return &T {}
    }
    if t.size() <= u.size() {
        let mutable v = t.copy()
        {
            let mutable it = t.iterator()
            while not it.done() {
                let (k, d) = it.next()
                let e = u.find(k)
                if e == nil {
                    v.delete(k)
                    continue
                }
                if f == nil {
                    continue
                }
                {
                    let c = f(d, e)
                    if c != d {
                        if c == nil {
                            v.delete(k)
                        } else {
                            v.insert(k, c)
                        }
                    }
                }
            }
        }
        return v
    }
    let mutable v = u.copy()
    {
        let mutable it = u.iterator()
        while not it.done() {
            let (k, e) = it.next()
            let d = t.find(k)
            if d == nil {
                v.delete(k)
                continue
            }
            if f == nil {
                continue
            }
            {
                let c = f(d, e)
                if c != d {
                    if c == nil {
                        v.delete(k)
                    } else {
                        v.insert(k, c)
                    }
                }
            }
        }
    }
    return v
}

// T.union returns the union of t and u, where the result data for any common keys
// is given by f(t's data, u's data) -- f need not be symmetric.  If f returns nil,
// then the key and data are not added to the result.  If f itself is nil, then
// whatever value was already present in the larger set is used.
export function (mutable t: &T).union(mutable u: &T, f: (any, any) -> any) -> &T {
    if t.size() == 0 {
        return u
    }
    if u.size() == 0 {
        return t
    }
    if t.size() >= u.size() {
        let mutable v = t.copy()
        {
            let mutable it = u.iterator()
            while not it.done() {
                let (k, e) = it.next()
                let d = t.find(k)
                if d == nil {
                    v.insert(k, e)
                    continue
                }
                if f == nil {
                    continue
                }
                {
                    let c = f(d, e)
                    if c != d {
                        if c == nil {
                            v.delete(k)
                        } else {
                            v.insert(k, c)
                        }
                    }
                }
            }
        }
        return v
    }
    let mutable v = u.copy()
    {
        let mutable it = t.iterator()
        while not it.done() {
            let (k, d) = it.next()
            let e = u.find(k)
            if e == nil {
                v.insert(k, d)
                continue
            }
            if f == nil {
                continue
            }
            {
                let c = f(d, e)
                if c != d {
                    if c == nil {
                        v.delete(k)
                    } else {
                        v.insert(k, c)
                    }
                }
            }
        }
    }
    return v
}

// T.difference returns the difference of t and u, subject to the result
// of f applied to data corresponding to equal keys.  If f returns nil
// (or if f is nil) then the key+data are excluded, as usual.  If f
// returns not-nil, then that key+data pair is inserted. instead.
export function (mutable t: &T).difference(mutable u: &T, f: (any, any) -> any) -> &T {
    if t.size() == 0 {
        return &T {}
    }
    if u.size() == 0 {
        return t
    }
    let mutable v = t.copy()
    {
        let mutable it = t.iterator()
        while not it.done() {
            let (k, d) = it.next()
            let e = u.find(k)
            if e != nil {
                if f == nil {
                    v.delete(k)
                    continue
                }
                let c = f(d, e)
                if c == nil {
                    v.delete(k)
                    continue
                }
                if c != d {
                    v.insert(k, c)
                }
            }
        }
    }
    return v
}

export function (mutable t: &T).iterator() -> Iterator {
    return Iterator { it: t.root.iterator() }
}

export function (mutable t: &T).equals(mutable u: &T) -> boolean {
    if t == u {
        return true
    }
    if t.size() != u.size() {
        return false
    }
    return t.root.equals(u.root)
}

export function (mutable t: &T).string() -> string {
    let mutable b = strings::Builder {}
    let mutable first = true
    {
        let mutable it = t.iterator()
        while not it.done() {
            let (k, v) = it.next()
            if first {
                first = false
            } else {
                b.write_string("; ")
            }
            b.write_string(strconv::format_int(k as int64, 10))
            b.write_string(":")
            fmt::fprint(&b, v)
        }
    }
    return b.string()
}

function (mutable t: &Node32).equals(mutable u: &Node32) -> boolean {
    if t == u {
        return true
    }
    let mutable it = t.iterator()
    let mutable iu = u.iterator()
    while not it.done() and not iu.done() {
        let nt = it.next()
        let nu = iu.next()
        if nt == nu {
            continue
        }
        if nt.key != nu.key {
            return false
        }
        if nt.data != nu.data {
            return false
        }
    }
    return it.done() == iu.done()
}

export function (mutable t: &T).equiv(mutable u: &T, eqv: (any, any) -> boolean) -> boolean {
    if t == u {
        return true
    }
    if t.size() != u.size() {
        return false
    }
    return t.root.equiv(u.root, eqv)
}

function (mutable t: &Node32).equiv(mutable u: &Node32, eqv: (any, any) -> boolean) -> boolean {
    if t == u {
        return true
    }
    let mutable it = t.iterator()
    let mutable iu = u.iterator()
    while not it.done() and not iu.done() {
        let nt = it.next()
        let nu = iu.next()
        if nt == nu {
            continue
        }
        if nt.key != nu.key {
            return false
        }
        if not eqv(nt.data, nu.data) {
            return false
        }
    }
    return it.done() == iu.done()
}

struct Iterator_inner {
    parents: [&Node32],
}

export struct Iterator {
    it: Iterator_inner,
}

export function (mutable it: &Iterator).next() -> (int32, any) {
    let x = it.it.next()
    if x == nil {
        return (NOT_KEY32, nil)
    }
    return (x.key, x.data)
}

export function (it: &Iterator).done() -> boolean {
    return it.it.parents.length() == 0
}

function (mutable t: &Node32).iterator() -> Iterator_inner {
    if t == nil {
        return Iterator_inner {}
    }
    let mutable it = Iterator_inner { parents: ([&Node32])::with_capacity(t.height() as integer) }
    it.leftmost(t)
    return it
}

function (mutable it: &Iterator_inner).leftmost(mutable t: &Node32) {
    while t != nil {
        it.parents = it.parents.appending(t)
        t = t.left
    }
}

function (it: &Iterator_inner).done() -> boolean {
    return it.parents.length() == 0
}

function (mutable it: &Iterator_inner).next() -> &Node32 {
    let mutable l = it.parents.length()
    if l == 0 {
        return nil
    }
    let x = it.parents[l - 1]
    if x.right != nil {
        it.leftmost(x.right)
        return x
    }
    l -= 1
    it.parents = it.parents[..<l]
    let mutable y = x
    while l > 0 and y == it.parents[l - 1].right {
        y = it.parents[l - 1]
        l -= 1
        it.parents = it.parents[..<l]
    }
    return x
}

// T.min returns the minimum element of t.
// If t is empty, then (NOT_KEY32, nil) is returned.
export function (mutable t: &T).min() -> (int32, any) {
    return t.root.min().nil_or_key_and_data()
}

// T.max returns the maximum element of t.
// If t is empty, then (NOT_KEY32, nil) is returned.
export function (mutable t: &T).max() -> (int32, any) {
    return t.root.max().nil_or_key_and_data()
}

// T.glb returns the greatest-lower-bound-exclusive of x and the associated
// data.  If x has no glb in the tree, then (NOT_KEY32, nil) is returned.
export function (mutable t: &T).glb(x: int32) -> (int32, any) {
    return t.root.glb(x, false).nil_or_key_and_data()
}

// T.glb_eq returns the greatest-lower-bound-inclusive of x and the associated
// data.  If x has no glbEQ in the tree, then (NOT_KEY32, nil) is returned.
export function (mutable t: &T).glb_eq(x: int32) -> (int32, any) {
    return t.root.glb(x, true).nil_or_key_and_data()
}

// T.lub returns the least-upper-bound-exclusive of x and the associated
// data.  If x has no lub in the tree, then (NOT_KEY32, nil) is returned.
export function (mutable t: &T).lub(x: int32) -> (int32, any) {
    return t.root.lub(x, false).nil_or_key_and_data()
}

// T.lub_eq returns the least-upper-bound-inclusive of x and the associated
// data.  If x has no lubEq in the tree, then (NOT_KEY32, nil) is returned.
export function (mutable t: &T).lub_eq(x: int32) -> (int32, any) {
    return t.root.lub(x, true).nil_or_key_and_data()
}

function (t: &Node32).is_leaf() -> boolean {
    return t.left == nil and t.right == nil and t.height_ == LEAF_HEIGHT
}

function (mutable t: &Node32).visit_in_order(f: (int32, any) -> unit) {
    if t.left != nil {
        t.left.visit_in_order(f)
    }
    f(t.key, t.data)
    if t.right != nil {
        t.right.visit_in_order(f)
    }
}

function (mutable t: &Node32).find(key: int32) -> &Node32 {
    while t != nil {
        if key < t.key {
            t = t.left
        } else if key > t.key {
            t = t.right
        } else {
            return t
        }
    }
    return nil
}

function (mutable t: &Node32).min() -> &Node32 {
    if t == nil {
        return t
    }
    while t.left != nil {
        t = t.left
    }
    return t
}

function (mutable t: &Node32).max() -> &Node32 {
    if t == nil {
        return t
    }
    while t.right != nil {
        t = t.right
    }
    return t
}

function (mutable t: &Node32).glb(key: int32, allow_eq: boolean) -> &Node32 {
    let mutable best: &Node32 = nil
    while t != nil {
        if key <= t.key {
            if allow_eq and key == t.key {
                return t
            }
            t = t.left
        } else {
            best = t
            t = t.right
        }
    }
    return best
}

function (mutable t: &Node32).lub(key: int32, allow_eq: boolean) -> &Node32 {
    let mutable best: &Node32 = nil
    while t != nil {
        if key >= t.key {
            if allow_eq and key == t.key {
                return t
            }
            t = t.right
        } else {
            best = t
            t = t.left
        }
    }
    return best
}

function (mutable t: &Node32).a_insert(x: int32) -> (&Node32, &Node32, &Node32) {
    let mutable newroot: &Node32 = nil
    let mutable newnode: &Node32 = nil
    let mutable oldnode: &Node32 = nil
    if x == t.key {
        oldnode = t
        let mutable newt = *t
        newnode = &newt
        newroot = newnode
        return (newroot, newnode, oldnode)
    }
    if x < t.key {
        if t.left == nil {
            t = t.copy()
            let n = make_node(x)
            t.left = n
            newnode = n
            newroot = t
            t.height_ = 2
            return (newroot, newnode, oldnode)
        }
        let mutable new_l: &Node32 = nil
        (new_l, newnode, oldnode) = t.left.a_insert(x)
        t = t.copy()
        t.left = new_l
        if new_l.height() > 1 + t.right.height() {
            newroot = t.a_left_is_high(newnode)
        } else {
            t.height_ = 1 + max(t.left.height(), t.right.height())
            newroot = t
        }
    } else {
        if t.right == nil {
            t = t.copy()
            let n = make_node(x)
            t.right = n
            newnode = n
            newroot = t
            t.height_ = 2
            return (newroot, newnode, oldnode)
        }
        let mutable new_r: &Node32 = nil
        (new_r, newnode, oldnode) = t.right.a_insert(x)
        t = t.copy()
        t.right = new_r
        if new_r.height() > 1 + t.left.height() {
            newroot = t.a_right_is_high(newnode)
        } else {
            t.height_ = 1 + max(t.left.height(), t.right.height())
            newroot = t
        }
    }
    return (newroot, newnode, oldnode)
}

function (mutable t: &Node32).a_delete(key: int32) -> (&Node32, &Node32) {
    if t == nil {
        return (nil, nil)
    }
    if key < t.key {
        let oh = t.left.height()
        let (d, tleft) = t.left.a_delete(key)
        if tleft == t.left {
            return (d, t)
        }
        return (d, t.copy().a_rebalance_after_left_deletion(oh, tleft))
    } else if key > t.key {
        let oh = t.right.height()
        let (d, tright) = t.right.a_delete(key)
        if tright == t.right {
            return (d, t)
        }
        return (d, t.copy().a_rebalance_after_right_deletion(oh, tright))
    }
    if t.height() == LEAF_HEIGHT {
        return (t, nil)
    }
    if t.left.height() > t.right.height() {
        let oh = t.left.height()
        let (d, tleft) = t.left.a_delete_max()
        let r = t
        t = t.copy()
        (t.data, t.key) = (d.data, d.key)
        return (r, t.a_rebalance_after_left_deletion(oh, tleft))
    }
    let oh = t.right.height()
    let (d, tright) = t.right.a_delete_min()
    let r = t
    t = t.copy()
    (t.data, t.key) = (d.data, d.key)
    return (r, t.a_rebalance_after_right_deletion(oh, tright))
}

function (mutable t: &Node32).a_delete_min() -> (&Node32, &Node32) {
    if t == nil {
        return (nil, nil)
    }
    if t.left == nil {
        return (t, t.right)
    }
    let oh = t.left.height()
    let (d, tleft) = t.left.a_delete_min()
    if tleft == t.left {
        return (d, t)
    }
    return (d, t.copy().a_rebalance_after_left_deletion(oh, tleft))
}

function (mutable t: &Node32).a_delete_max() -> (&Node32, &Node32) {
    if t == nil {
        return (nil, nil)
    }
    if t.right == nil {
        return (t, t.left)
    }
    let oh = t.right.height()
    let (d, tright) = t.right.a_delete_max()
    if tright == t.right {
        return (d, t)
    }
    return (d, t.copy().a_rebalance_after_right_deletion(oh, tright))
}

function (mutable t: &Node32).a_rebalance_after_left_deletion(old_left_height: int8, mutable tleft: &Node32) -> &Node32 {
    t.left = tleft
    if old_left_height == tleft.height() or old_left_height == t.right.height() {
        return t
    }
    if old_left_height > t.right.height() {
        t.height_ -= 1
        return t
    }
    t.right = t.right.copy()
    return t.a_right_is_high(nil)
}

function (mutable t: &Node32).a_rebalance_after_right_deletion(old_right_height: int8, mutable tright: &Node32) -> &Node32 {
    t.right = tright
    if old_right_height == tright.height() or old_right_height == t.left.height() {
        return t
    }
    if old_right_height > t.left.height() {
        t.height_ -= 1
        return t
    }
    t.left = t.left.copy()
    return t.a_left_is_high(nil)
}

// Node32.a_right_is_high does rotations necessary to fix a high right child
// assume that t and t.right are already fresh copies.
function (mutable t: &Node32).a_right_is_high(newnode: &Node32) -> &Node32 {
    let mutable right = t.right
    if right.right.height() < right.left.height() {
        if newnode != right.left {
            right.left = right.left.copy()
        }
        t.right = right.left_to_root()
    }
    t = t.right_to_root()
    return t
}

// Node32.a_left_is_high does rotations necessary to fix a high left child
// assume that t and t.left are already fresh copies.
function (mutable t: &Node32).a_left_is_high(newnode: &Node32) -> &Node32 {
    let mutable left = t.left
    if left.left.height() < left.right.height() {
        if newnode != left.right {
            left.right = left.right.copy()
        }
        t.left = left.right_to_root()
    }
    t = t.left_to_root()
    return t
}

// Node32.right_to_root does that rotation, modifying t and t.right in the process.
function (mutable t: &Node32).right_to_root() -> &Node32 {
    let mutable right = t.right
    let mutable rl = right.left
    right.left = t
    t.right = rl
    t.height_ = 1 + max(rl.height(), t.left.height())
    right.height_ = 1 + max(t.height(), right.right.height())
    return right
}

// Node32.left_to_root does that rotation, modifying t and t.left in the process.
function (mutable t: &Node32).left_to_root() -> &Node32 {
    let mutable left = t.left
    let mutable lr = left.right
    left.right = t
    t.left = lr
    t.height_ = 1 + max(lr.height(), t.right.height())
    left.height_ = 1 + max(t.height(), left.left.height())
    return left
}

function (t: &Node32).copy() -> &Node32 {
    let mutable u = *t
    return &u
}
