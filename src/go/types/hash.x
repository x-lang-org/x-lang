// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/go/types/hash.go
module types

import fmt
import hash.maphash

// Hasher defines a hash function and equivalence relation
// for [Types] that is consistent with `identical`.
// Hashers are stateless.
export struct Hasher {}

// HasherIgnoreTags is a variant of `Hasher` that is
// consistent with `identical_ignore_tags`.
export struct HasherIgnoreTags {}

export function (Hasher).hash(mutable h: &maphash::Hash, t: Type) {
    h.write_byte(0)
    Hasher_inner { in_generic_sig: false }.hash(h, t)
}

export function (HasherIgnoreTags).hash(mutable h: &maphash::Hash, t: Type) {
    h.write_byte(1)
    Hasher_inner { in_generic_sig: false }.hash(h, t)
}

export function (Hasher).equal(x: Type, y: Type) -> boolean {
    return identical(x, y)
}

export function (HasherIgnoreTags).equal(x: Type, y: Type) -> boolean {
    return identical_ignore_tags(x, y)
}

// Hasher_inner holds the state of a single hash traversal, namely,
// whether we are inside the signature of a generic function.
// This is used to optimize `Hasher.hash_type_param`.
struct Hasher_inner {
    in_generic_sig: boolean,
}

function (mutable hr: Hasher_inner).hash(mutable h: &maphash::Hash, t: Type) {
    {
        let t = t
        when t is {
            &Alias as t => {
                hr.hash(h, unalias(t))
            }
            &Array as t => {
                h.write_byte('A')
                maphash::write_comparable(h, t.len())
                hr.hash(h, t.elem())
            }
            &Basic as t => {
                h.write_byte('B')
                h.write_byte(t.kind() as byte)
            }
            &Chan as t => {
                h.write_byte('C')
                h.write_byte(t.dir() as byte)
                hr.hash(h, t.elem())
            }
            &Interface as t => {
                h.write_byte('I')
                h.write_byte(t.num_methods() as byte)
                let mutable hash: uint64 = 0
                for m in t.methods() {
                    let mutable subh = maphash::Hash {}
                    subh.set_seed(h.seed())
                    subh.write_string(m.object.name())
                    hr.shallow_hash(&subh, m.object.type())
                    hash ^= subh.sum64()
                }
                maphash::write_comparable(h, hash)
            }
            &Map as t => {
                h.write_byte('M')
                hr.hash(h, t.key())
                hr.hash(h, t.elem())
            }
            &Named as t => {
                h.write_byte('N')
                hr.hash_type_name(h, t.obj())
                for targ in t.type_args().types() {
                    hr.hash(h, targ)
                }
            }
            &Pointer as t => {
                h.write_byte('P')
                hr.hash(h, t.elem())
            }
            &Signature as t => {
                h.write_byte('F')
                maphash::write_comparable(h, t.variadic())
                let mutable tparams = t.type_params()
                {
                    let n = tparams.len()
                    if n > 0 {
                        hr.in_generic_sig = true
                        maphash::write_comparable(h, n)
                        for tparam in tparams.type_params() {
                            hr.hash(h, tparam.constraint())
                        }
                    }
                }
                hr.hash_tuple(h, t.params())
                hr.hash_tuple(h, t.results())
            }
            &Slice as t => {
                h.write_byte('S')
                hr.hash(h, t.elem())
            }
            &Struct as t => {
                h.write_byte('R')
                let n = t.num_fields()
                h.write_byte(n as byte)
                for i in 0..<n {
                    let mutable f = t.field(i)
                    maphash::write_comparable(h, f.anonymous())
                    h.write_string(f.object.name())
                    hr.hash(h, f.object.type())
                }
            }
            &Tuple as t => {
                hr.hash_tuple(h, t)
            }
            &TypeParam as t => {
                hr.hash_type_param(h, t)
            }
            &Union => {
                h.write_byte('U')
            }
            _ => {
                panic(fmt::sprintf("%T: %v", t, t))
            }
        }
    }
}

function (hr: Hasher_inner).hash_tuple(mutable h: &maphash::Hash, mutable t: &Tuple) {
    h.write_byte('T')
    h.write_byte(t.len() as byte)
    for v in t.variables() {
        hr.hash(h, v.object.type())
    }
}

// Hasher.hash_type_param encodes a type parameter into hasher h.
function (hr: Hasher_inner).hash_type_param(mutable h: &maphash::Hash, mutable t: &TypeParam) {
    h.write_byte('P')
    if not hr.in_generic_sig {
        hr.hash_type_name(h, t.obj())
    } else {
        h.write_byte(t.index() as byte)
    }
}

// Hasher.hash_type_name hashes the pointer of tname.
function (Hasher_inner).hash_type_name(mutable h: &maphash::Hash, tname: &TypeName) {
    h.write_byte('N')
    maphash::write_comparable(h, tname)
}

// Hasher.shallow_hash computes a hash of t without looking at any of its
// element Types, to avoid potential anonymous cycles in the types of
// interface methods.
// When an unnamed non-empty interface type appears anywhere among the
// arguments or results of an interface method, there is a potential
// for endless recursion. Consider:
// type X interface { m() []*interface { X } }
// The problem is that the Methods of the interface in m's result type
// include m itself; there is no mention of the named type X that
// might help us break the cycle.
// (See comment in `identical`, case *Interface, for more.)
function (hr: Hasher_inner).shallow_hash(mutable h: &maphash::Hash, t: Type) {
    {
        let t = t
        when t is {
            &Alias as t => {
                hr.shallow_hash(h, unalias(t))
            }
            &Array as t => {
                h.write_byte('A')
                maphash::write_comparable(h, t.len())
            }
            &Basic as t => {
                h.write_byte('B')
                h.write_byte(t.kind() as byte)
            }
            &Chan => {
                h.write_byte('C')
            }
            &Interface => {
                h.write_byte('I')
            }
            &Map => {
                h.write_byte('M')
            }
            &Named as t => {
                hr.hash_type_name(h, t.obj())
            }
            &Pointer => {
                h.write_byte('P')
            }
            &Signature as t => {
                h.write_byte(btoi(t.variadic()) as byte)
                hr.shallow_hash(h, t.params())
                hr.shallow_hash(h, t.results())
            }
            &Slice => {
                h.write_byte('S')
            }
            &Struct as t => {
                h.write_byte('R')
                h.write_byte(t.num_fields() as byte)
            }
            &Tuple as t => {
                h.write_byte('T')
                h.write_byte(t.len() as byte)
                for v in t.variables() {
                    hr.shallow_hash(h, v.object.type())
                }
            }
            &TypeParam as t => {
                hr.hash_type_param(h, t)
            }
            &Union => {
                h.write_byte('U')
            }
            _ => {
                panic(fmt::sprintf("shallowHash: %T: %v", t, t))
            }
        }
    }
}

function btoi(b: boolean) -> integer {
    if b {
        return 1
    } else {
        return 0
    }
}
