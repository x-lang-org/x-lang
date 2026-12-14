// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto

// Translated from go1.27.5 src/crypto/rsa/boring.go
module rsa

import crypto.internal.boring
import crypto.internal.boring.bbig
import crypto.internal.boring.bcache
import math.big

struct BoringPub {
    key: &boring::PublicKeyRSA,
    orig: PublicKey,
}

let mutable pub_cache: bcache::Cache<PublicKey, BoringPub> = any::zero()

let mutable priv_cache: bcache::Cache<PrivateKey, BoringPriv> = any::zero()

function init() {
    pub_cache.register()
    priv_cache.register()
}

function boring_public_key(pub: &PublicKey) -> (&boring::PublicKeyRSA, Error) {
    let mutable b = pub_cache.get(pub)
    if b != nil and public_key_equal(&b.orig, pub) {
        return (b.key, nil)
    }
    b = &BoringPub {}
    b.orig = copy_public_key(pub)
    let (key, err) = boring::new_public_key_rsa(bbig::enc(b.orig.n), bbig::enc(big::new_int(b.orig.e as int64)))
    if err != nil {
        return (nil, err)
    }
    b.key = key
    pub_cache.put(pub, b)
    return (key, nil)
}

struct BoringPriv {
    key: &boring::PrivateKeyRSA,
    orig: PrivateKey,
}

function boring_private_key(priv: &PrivateKey) -> (&boring::PrivateKeyRSA, Error) {
    let mutable b = priv_cache.get(priv)
    if b != nil and private_key_equal(&b.orig, priv) {
        return (b.key, nil)
    }
    b = &BoringPriv {}
    b.orig = copy_private_key(priv)
    let mutable n: &big::Int = nil
    let mutable e: &big::Int = nil
    let mutable d: &big::Int = nil
    let mutable p: &big::Int = nil
    let mutable q: &big::Int = nil
    let mutable dp: &big::Int = nil
    let mutable dq: &big::Int = nil
    let mutable qinv: &big::Int = nil
    n = b.orig.n
    e = big::new_int(b.orig.e as int64)
    d = b.orig.d
    if b.orig.primes.length() == 2 {
        p = b.orig.primes[0]
        q = b.orig.primes[1]
        dp = b.orig.precomputed.dp
        dq = b.orig.precomputed.dq
        qinv = b.orig.precomputed.qinv
    }
    let (key, err) = boring::new_private_key_rsa(bbig::enc(n), bbig::enc(e), bbig::enc(d), bbig::enc(p), bbig::enc(q), bbig::enc(dp), bbig::enc(dq), bbig::enc(qinv))
    if err != nil {
        return (nil, err)
    }
    b.key = key
    priv_cache.put(priv, b)
    return (key, nil)
}

function public_key_equal(k1: &PublicKey, k2: &PublicKey) -> boolean {
    return k1.n != nil and k1.n.cmp(k2.n) == 0 and k1.e == k2.e
}

function copy_public_key(k: &PublicKey) -> PublicKey {
    return PublicKey { (&big::Int {}).set(k.n), k.e }
}

function private_key_equal(mutable k1: &PrivateKey, mutable k2: &PrivateKey) -> boolean {
    return public_key_equal(&k1.public_key, &k2.public_key) and k1.d.cmp(k2.d) == 0
}

function copy_private_key(mutable k: &PrivateKey) -> PrivateKey {
    let mutable dst = PrivateKey { copy_public_key(&k.public_key), (&big::Int {}).set(k.d) }
    dst.primes = ([&big::Int])::with_length(k.primes.length())
    for (i, p) in k.primes {
        dst.primes[i] = (&big::Int {}).set(p)
    }
    {
        let x = k.precomputed.dp
        if x != nil {
            dst.precomputed.dp = (&big::Int {}).set(x)
        }
    }
    {
        let x = k.precomputed.dq
        if x != nil {
            dst.precomputed.dq = (&big::Int {}).set(x)
        }
    }
    {
        let x = k.precomputed.qinv
        if x != nil {
            dst.precomputed.qinv = (&big::Int {}).set(x)
        }
    }
    return dst
}
