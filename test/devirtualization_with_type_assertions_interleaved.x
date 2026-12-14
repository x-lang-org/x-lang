// errorcheck -0 -m
// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/devirtualization_with_type_assertions_interleaved.x
module escape

interface HashIface {
    function sum() -> [byte]
}

interface CloneableHashIface extends HashIface {
    function clone() -> HashIface
}

struct Hash {
    state: [byte; 32],
}

export function (h: &Hash).sum() -> [byte] {
    return ([byte])::with_length(32)
}

export function (h: &Hash).clone() -> HashIface {
    let mutable c = *h
    return &c
}

struct Hash2 {
    state: [byte; 32],
}

export function (h: &Hash2).sum() -> [byte] {
    return ([byte])::with_length(32)
}

export function (h: &Hash2).clone() -> HashIface {
    let mutable c = *h
    return &c
}

function new_hash() -> HashIface {
    return &Hash {}
}

function clone_hash1(h: HashIface) -> HashIface {
    {
        let (h, ok) = try_as<CloneableHashIface>(h)
        if ok {
            return h.clone()
        }
    }
    return &Hash {}
}

function clone_hash2(h: HashIface) -> HashIface {
    {
        let (h, ok) = try_as<CloneableHashIface>(h)
        if ok {
            return h.clone()
        }
    }
    return nil
}

function clone_hash3(h: HashIface) -> HashIface {
    {
        let (h, ok) = try_as<CloneableHashIface>(h)
        if ok {
            return h.clone()
        }
    }
    return &Hash2 {}
}

function clone_hash_with_bool1(h: HashIface) -> (HashIface, boolean) {
    {
        let (h, ok) = try_as<CloneableHashIface>(h)
        if ok {
            return (h.clone(), true)
        }
    }
    return (&Hash {}, false)
}

function clone_hash_with_bool2(h: HashIface) -> (HashIface, boolean) {
    {
        let (h, ok) = try_as<CloneableHashIface>(h)
        if ok {
            return (h.clone(), true)
        }
    }
    return (nil, false)
}

function clone_hash_with_bool3(h: HashIface) -> (HashIface, boolean) {
    {
        let (h, ok) = try_as<CloneableHashIface>(h)
        if ok {
            return (h.clone(), true)
        }
    }
    return (&Hash2 {}, false)
}

function interleaved_with_type_assertions() {
    let h1 = new_hash()
    _ = h1.sum()
    let h2 = clone_hash1(h1)
    _ = h2.sum()
    let h3 = clone_hash2(h1)
    _ = h3.sum()
    let h4 = clone_hash3(h1)
    _ = h4.sum()
    let (h5, _) = clone_hash_with_bool1(h1)
    _ = h5.sum()
    let (h6, _) = clone_hash_with_bool2(h1)
    _ = h6.sum()
    let (h7, _) = clone_hash_with_bool3(h1)
    _ = h7.sum()
}

interface CloneableHashError extends HashIface {
    function clone() -> (HashIface, Error)
}

struct Hash3 {
    state: [byte; 32],
}

function new_hash3() -> HashIface {
    return &Hash3 {}
}

export function (h: &Hash3).sum() -> [byte] {
    return ([byte])::with_length(32)
}

export function (h: &Hash3).clone() -> (HashIface, Error) {
    let mutable c = *h
    return (&c, nil)
}

function interleaved_cloneable_hash_error() {
    let h1 = new_hash3()
    _ = h1.sum()
    {
        let (h1, ok) = try_as<CloneableHashError>(h1)
        if ok {
            let (h2, err) = h1.clone()
            if err == nil {
                _ = h2.sum()
            }
        }
    }
}
