// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/sync/export_test.go
module sync

import internal.abi
import unsafe

// new_bad_hash_trie_map creates a new HashTrieMap for the provided key and value
// but with an intentionally bad hash function.
export function new_bad_hash_trie_map<K: Comparable, V: Comparable>() -> &HashTrieMap<K, V> {
    let mutable m = HashTrieMap<K, V> {}
    m.init()
    m.key_hash = function(_: unsafe::Pointer, _: uintptr) -> uintptr {
        return 0
    }
    return &m
}

// new_trunc_hash_trie_map creates a new HashTrieMap for the provided key and value
// but with an intentionally bad hash function.
export function new_trunc_hash_trie_map<K: Comparable, V: Comparable>() -> &HashTrieMap<K, V> {
    let mutable m = HashTrieMap<K, V> {}
    let mx: {string: integer} = nil
    let map_type = abi::type_of(mx).map_type()
    let hasher = map_type.hasher
    m.key_hash = function(p: unsafe::Pointer, n: uintptr) -> uintptr {
        return hasher(p, n) & (((1 as uintptr) << 4) - 1)
    }
    return &m
}
