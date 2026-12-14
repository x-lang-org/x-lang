// run
// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package orderedmap provides an ordered map, implemented as a binary tree.

// X 0.0.1 — test/typeparam/orderedmap.x
module main

import bytes
import context
import fmt
import runtime

export interface Ordered = integer | int8 | int16 | int32 | int64 | uint | uint8 | uint16 | uint32 | uint64 | uintptr | float32 | float | string

// Map is an ordered map.
struct Map<K, V> {
    root: &Node<K, V>,
    compare: (K, K) -> integer,
}

// Node is the type of a node in the binary tree.
struct Node<K, V> {
    key: K,
    val: V,
    left: &Node<K, V>,
    right: &Node<K, V>,
}

// new returns a new map. It takes a comparison function that compares two
// keys and returns < 0 if the first is less, == 0 if they are equal,
// > 0 if the first is greater.
function new<K, V>(compare: (K, K) -> integer) -> &Map<K, V> {
    return &Map<K, V> { compare: compare }
}

// new_ordered returns a new map whose key is an ordered type.
// This is like _New, but does not require providing a compare function.
// The map compare function uses the obvious key ordering.
function new_ordered<K: Ordered, V>() -> &Map<K, V> {
    return new<K, V>(function(k1: K, k2: K) -> integer {
        when {
            k1 < k2 => {
                return -1
            }
            k1 == k2 => {
                return 0
            }
            _ => {
                return 1
            }
        }
    })
}

// Map.find_inner looks up key in the map, returning either a pointer to the slot of the
// node holding key, or a pointer to the slot where should a node would go.
function (mutable m: &Map<K, V>).find_inner(key: K) -> &&Node<K, V> {
    let mutable pn = &m.root
    while *pn != nil {
        {
            let cmp = m.compare(key, (*pn).key)
            when {
                cmp < 0 => {
                    pn = &(*pn).left
                }
                cmp > 0 => {
                    pn = &(*pn).right
                }
                _ => {
                    return pn
                }
            }
        }
    }
    return pn
}

// Map.insert inserts a new key/value into the map.
// If the key is already present, the value is replaced.
// Reports whether this is a new key.
export function (mutable m: &Map<K, V>).insert(key: K, val: V) -> boolean {
    let mutable pn = m.find(key)
    if *pn != nil {
        (*pn).val = val
        return false
    }
    *pn = &Node<K, V> { key: key, val: val }
    return true
}

// Map.find returns the value associated with a key, or the zero value
// if not present. The found result reports whether the key was found.
export function (mutable m: &Map<K, V>).find(key: K) -> (V, boolean) {
    let pn = m.find(key)
    if *pn == nil {
        let zero: V = V::zero()
        return (zero, false)
    }
    return ((*pn).val, true)
}

// KeyValue is a pair of key and value used while iterating.
struct KeyValue<K, V> {
    key: K,
    val: V,
}

// iterate returns an iterator that traverses the map.
export function (m: &Map<K, V>).iterate() -> &Iterator<K, V> {
    let (mutable sender, receiver) = ranger<KeyValue<K, V>>()
    let mutable f: (&Node<K, V>) -> boolean = nil
    f = function(n: &Node<K, V>) -> boolean {
        if n == nil {
            return true
        }
        return f(n.left) and sender.send(context::background(), KeyValue<K, V> { key: n.key, val: n.val }) and f(n.right)
    }
    concurrently { function() {
        f(m.root)
        sender.close()
    }() }
    return &Iterator<K, V> { r: receiver }
}

// Iterator is used to iterate over the map.
struct Iterator<K, V> {
    r: &Receiver<KeyValue<K, V>>,
}

// Iterator.next returns the next key and value pair, and a boolean that reports
// whether they are valid. If not valid, we have reached the end of the map.
export function (mutable it: &Iterator<K, V>).next() -> (K, V, boolean) {
    let (keyval, ok) = it.r.next(context::background())
    if not ok {
        let zerok: K = K::zero()
        let zerov: V = V::zero()
        return (zerok, zerov, false)
    }
    return (keyval.key, keyval.val, true)
}

export function test_map() {
    let mutable m = new<[byte], integer>(bytes::compare)
    {
        let (_, found) = m.find("a" as [byte])
        if found {
            panic(fmt::sprintf("unexpectedly found %q in empty map", "a" as [byte]))
        }
    }
    if not m.insert("a" as [byte], 'a') {
        panic(fmt::sprintf("key %q unexpectedly already present", "a" as [byte]))
    }
    if not m.insert("c" as [byte], 'c') {
        panic(fmt::sprintf("key %q unexpectedly already present", "c" as [byte]))
    }
    if not m.insert("b" as [byte], 'b') {
        panic(fmt::sprintf("key %q unexpectedly already present", "b" as [byte]))
    }
    if m.insert("c" as [byte], 'x') {
        panic(fmt::sprintf("key %q unexpectedly not present", "c" as [byte]))
    }
    {
        let (v, found) = m.find("a" as [byte])
        if not found {
            panic(fmt::sprintf("did not find %q", "a" as [byte]))
        } else if v != 'a' {
            panic(fmt::sprintf("key %q returned wrong value %c, expected %c", "a" as [byte], v, 'a'))
        }
    }
    {
        let (v, found) = m.find("c" as [byte])
        if not found {
            panic(fmt::sprintf("did not find %q", "c" as [byte]))
        } else if v != 'x' {
            panic(fmt::sprintf("key %q returned wrong value %c, expected %c", "c" as [byte], v, 'x'))
        }
    }
    {
        let (_, found) = m.find("d" as [byte])
        if found {
            panic(fmt::sprintf("unexpectedly found %q", "d" as [byte]))
        }
    }
    let gather = function(mutable it: &Iterator<[byte], integer>) -> [integer] {
        let mutable r: [integer] = nil
        loop {
            let (_, v, ok) = it.next()
            if not ok {
                return r
            }
            r = r.appending(v)
        }
    }
    let got = gather(m.iterate())
    let want = ['a', 'b', 'x']
    if not slice_equal(got, want) {
        panic(fmt::sprintf("Iterate returned %v, want %v", got, want))
    }
}

function main() {
    test_map()
}

// _Equal reports whether two slices are equal: the same length and all
// elements equal. All floating point NaNs are considered equal.
function slice_equal<Elem: Comparable>(s1: [Elem], s2: [Elem]) -> boolean {
    if s1.length() != s2.length() {
        return false
    }
    for (i, v1) in s1 {
        let v2 = s2[i]
        if v1 != v2 {
            let is_nan = function(f: Elem) -> boolean {
                return f != f
            }
            if not is_nan(v1) or not is_nan(v2) {
                return false
            }
        }
    }
    return true
}

// Ranger returns a Sender and a Receiver. The Receiver provides a
// Next method to retrieve values. The Sender provides a Send method
// to send values and a Close method to stop sending values. The Next
// method indicates when the Sender has been closed, and the Send
// method indicates when the Receiver has been freed.
// This is a convenient way to exit a task sending values when
// the receiver stops reading them.
function ranger<Elem>() -> (&Sender<Elem>, &Receiver<Elem>) {
    let c = Channel<Elem>::new()
    let d = Channel<struct {}>::new()
    let s = &Sender<Elem> { values: c, done: d }
    let r = &Receiver<Elem> { values: c, done: d }
    runtime::set_finalizer(r, (&Receiver<Elem>)::finalize)
    return (s, r)
}

// A _Sender is used to send values to a Receiver.
struct Sender<Elem> {
    values: Channel<Elem>,
    done: Channel<struct {}>,
}

// Sender.send sends a value to the receiver. It reports whether the value was sent.
// The value will not be sent if the context is closed or the receiver
// is freed.
export function (s: &Sender<Elem>).send(ctx: context::Context, v: Elem) -> boolean {
    wait race {
        ctx.done().receive() => {
            return false
        }
        s.values.send(v) => {
            return true
        }
        s.done.receive() => {
            return false
        }
    }
}

// Sender.close tells the receiver that no more values will arrive.
// After Close is called, the _Sender may no longer be used.
export function (s: &Sender<Elem>).close() {
    s.values.close()
}

// A _Receiver receives values from a _Sender.
struct Receiver<Elem> {
    values: Channel<Elem>,
    done: Channel<struct {}>,
}

// Receiver.next returns the next value from the channel. The bool result indicates
// whether the value is valid.
export function (r: &Receiver<Elem>).next(ctx: context::Context) -> (Elem, boolean) {
    let mutable v: Elem = Elem::zero()
    let mutable ok: boolean = false
    wait race {
        ctx.done().receive() => {
        }
        (v, ok) = r.values.receive() => {
        }
    }
    return (v, ok)
}

// Receiver.finalize is a finalizer for the receiver.
function (r: &Receiver<Elem>).finalize() {
    r.done.close()
}
