// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build boringcrypto

// Translated from go1.27.5 src/crypto/ecdsa/boring.go
module ecdsa

import crypto.internal.boring
import crypto.internal.boring.bbig
import crypto.internal.boring.bcache
import math.big

let mutable pub_cache: bcache::Cache<PublicKey, BoringPub>

let mutable priv_cache: bcache::Cache<PrivateKey, BoringPriv>

function init() {
    pub_cache.register()
    priv_cache.register()
}

struct BoringPub {
    key: &boring::PublicKeyECDSA,
    orig: PublicKey,
}

function boring_public_key(pub: &PublicKey) -> (&boring::PublicKeyECDSA, Error) {
    let mutable b = pub_cache.get(pub)
    if b != nil and public_key_equal(&b.orig, pub) {
        return (b.key, nil)
    }
    b = &BoringPub {}
    b.orig = copy_public_key(pub)
    let (key, err) = boring::new_public_key_ecdsa(b.orig.curve.params().name, bbig::enc(b.orig.x), bbig::enc(b.orig.y))
    if err != nil {
        return (nil, err)
    }
    b.key = key
    pub_cache.put(pub, b)
    return (key, nil)
}

struct BoringPriv {
    key: &boring::PrivateKeyECDSA,
    orig: PrivateKey,
}

function boring_private_key(priv: &PrivateKey) -> (&boring::PrivateKeyECDSA, Error) {
    let mutable b = priv_cache.get(priv)
    if b != nil and private_key_equal(&b.orig, priv) {
        return (b.key, nil)
    }
    b = &BoringPriv {}
    b.orig = copy_private_key(priv)
    let (key, err) = boring::new_private_key_ecdsa(b.orig.curve.params().name, bbig::enc(b.orig.x), bbig::enc(b.orig.y), bbig::enc(b.orig.d))
    if err != nil {
        return (nil, err)
    }
    b.key = key
    priv_cache.put(priv, b)
    return (key, nil)
}

function public_key_equal(k1: &PublicKey, k2: &PublicKey) -> boolean {
    return k1.x != nil and k1.curve.params() == k2.curve.params() and k1.x.cmp(k2.x) == 0 and k1.y.cmp(k2.y) == 0
}

function private_key_equal(mutable k1: &PrivateKey, mutable k2: &PrivateKey) -> boolean {
    return public_key_equal(&k1.public_key, &k2.public_key) and k1.d.cmp(k2.d) == 0
}

function copy_public_key(k: &PublicKey) -> PublicKey {
    return PublicKey { curve: k.curve, x: (&big::Int {}).set(k.x), y: (&big::Int {}).set(k.y) }
}

function copy_private_key(mutable k: &PrivateKey) -> PrivateKey {
    return PrivateKey { public_key: copy_public_key(&k.public_key), d: (&big::Int {}).set(k.d) }
}
