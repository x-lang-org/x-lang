// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/compile/internal/types2/trie.go
module types2

import sort

// A trie[V] maps keys to values V, similar to a map.
// A key is a list of integers; two keys collide if one of them is a prefix of the other.
// For instance, [1, 2] and [1, 2, 3] collide, but [1, 2, 3] and [1, 2, 4] do not.
// If all keys have length 1, a trie degenerates into an ordinary map[int]V.
type Trie<V> = {integer: any}

// Trie.insert inserts a value with a key into the trie; key must not be empty.
// If key doesn't collide with any other key in the trie, insert succeeds
// and returns (val, 0). Otherwise, insert fails and returns (alt, n) where
// alt is an unspecified but deterministically chosen value with a colliding
// key and n is the length > 0 of the common key prefix. The trie is not
// changed in this case.
function (mutable tr: Trie<V>).insert(key: [integer], val: V) -> (V, integer) {
    for (l, index) in key {
        {
            let (v, exists) = tr[index]
            if exists {
                when v is {
                    Trie<V> as v => {
                        tr = v
                    }
                    V as v => {
                        return (v, l + 1)
                    }
                    nil => {
                        let zero: V = V::zero()
                        return (zero, l + 1)
                    }
                    _ => {
                        panic("trie.insert: invalid entry")
                    }
                }
            } else {
                if l == key.length() - 1 {
                    tr[index] = val
                    return (val, 0)
                }
                let node = Trie<V>::new()
                tr[index] = node
                tr = node
            }
        }
    }
    if key.length() == 0 {
        panic("trie.insert: key must not be empty")
    }
    while tr.length() != 0 {
        when tr.pick_value() is {
            Trie<V> as v => {
                tr = v
            }
            V as v => {
                return (v, key.length())
            }
            nil => {
                let zero: V = V::zero()
                return (zero, key.length())
            }
            _ => {
                panic("trie.insert: invalid entry")
            }
        }
    }
    panic("trie.insert: unreachable")
}

// Trie.pick_value deterministically picks a value of the trie and returns it.
// Only called in case of a collision.
// The trie must not be empty.
function (tr: Trie<V>).pick_value() -> any {
    let mutable keys: [integer] = nil
    for k in tr.keys() {
        keys = keys.appending(k)
    }
    sort::ints(keys)
    return tr[keys[0]]
}
