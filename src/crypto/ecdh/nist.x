// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/ecdh/nist.go
module ecdh

import bytes
import crypto.internal.boring
import crypto.internal.fips140.ecdh
import crypto.internal.fips140only
import crypto.internal.rand
import errors
import io

struct NistCurve {
    name: string,
    generate: (io::Reader) -> (&ecdh::PrivateKey, Error),
    new_private_key_field: ([byte]) -> (&ecdh::PrivateKey, Error),
    new_public_key_field: ([byte]) -> (&ecdh::PublicKey, Error),
    shared_secret: (&ecdh::PrivateKey, &ecdh::PublicKey) -> ([byte], Error),
}

export function (c: &NistCurve).string() -> string {
    return c.name
}

export function (c: &NistCurve).generate_key(mutable r: io::Reader) -> (&PrivateKey, Error) {
    if boring::ENABLED and rand::is_default_reader(r) {
        let (mutable key, bytes, mutable err) = boring::generate_key_ecdh(c.name)
        if err != nil {
            return (nil, err)
        }
        let mutable pub: &boring::PublicKeyECDH = nil
        (pub, err) = key.public_key()
        if err != nil {
            return (nil, err)
        }
        let k = &PrivateKey {
            curve_field: c,
            private_key: bytes,
            public_key_field: &PublicKey { curve_field: c, public_key: pub.bytes(), boring: pub },
            boring: key,
        }
        return (k, nil)
    }
    r = rand::custom_reader(r)
    if fips140only::enforced() and not fips140only::approved_random_reader(r) {
        return (nil, errors::new("crypto/ecdh: only crypto/rand.Reader is allowed in FIPS 140-only mode"))
    }
    let (mutable private_key, err) = c.generate(r)
    if err != nil {
        return (nil, err)
    }
    let mutable k = &PrivateKey {
        curve_field: c,
        private_key: private_key.bytes(),
        fips: private_key,
        public_key_field: &PublicKey { curve_field: c, public_key: private_key.public_key().bytes(), fips: private_key.public_key() },
    }
    if boring::ENABLED {
        let (mutable bk, mutable err) = boring::new_private_key_ecdh(c.name, k.private_key)
        if err != nil {
            return (nil, err)
        }
        let mutable pub: &boring::PublicKeyECDH = nil
        (pub, err) = bk.public_key()
        if err != nil {
            return (nil, err)
        }
        k.boring = bk
        k.public_key_field.boring = pub
    }
    return (k, nil)
}

export function (c: &NistCurve).new_private_key(key: [byte]) -> (&PrivateKey, Error) {
    if boring::ENABLED {
        let (mutable bk, mutable err) = boring::new_private_key_ecdh(c.name, key)
        if err != nil {
            return (nil, errors::new("crypto/ecdh: invalid private key"))
        }
        let mutable pub: &boring::PublicKeyECDH = nil
        (pub, err) = bk.public_key()
        if err != nil {
            return (nil, errors::new("crypto/ecdh: invalid private key"))
        }
        let k = &PrivateKey {
            curve_field: c,
            private_key: bytes::clone(key),
            public_key_field: &PublicKey { curve_field: c, public_key: pub.bytes(), boring: pub },
            boring: bk,
        }
        return (k, nil)
    }
    let (mutable fk, err) = c.new_private_key_field(key)
    if err != nil {
        return (nil, err)
    }
    let k = &PrivateKey {
        curve_field: c,
        private_key: bytes::clone(key),
        fips: fk,
        public_key_field: &PublicKey { curve_field: c, public_key: fk.public_key().bytes(), fips: fk.public_key() },
    }
    return (k, nil)
}

export function (c: &NistCurve).new_public_key(key: [byte]) -> (&PublicKey, Error) {
    if key.length() == 0 or key[0] != 4 {
        return (nil, errors::new("crypto/ecdh: invalid public key"))
    }
    let mutable k = &PublicKey { curve_field: c, public_key: bytes::clone(key) }
    if boring::ENABLED {
        let (bk, err) = boring::new_public_key_ecdh(c.name, k.public_key)
        if err != nil {
            return (nil, errors::new("crypto/ecdh: invalid public key"))
        }
        k.boring = bk
    } else {
        let (fk, err) = c.new_public_key_field(key)
        if err != nil {
            return (nil, err)
        }
        k.fips = fk
    }
    return (k, nil)
}

function (c: &NistCurve).ecdh(local: &PrivateKey, remote: &PublicKey) -> ([byte], Error) {
    if boring::ENABLED {
        return boring::ecdh(local.boring, remote.boring)
    }
    return c.shared_secret(local.fips, remote.fips)
}

// p256 returns a `Curve` which implements NIST P-256 (FIPS 186-3, section D.2.3),
// also known as secp256r1 or prime256v1.
// Multiple invocations of this function will return the same value, which can
// be used for equality checks and switch statements.
export function p256() -> Curve {
    return p256_inner
}

let p256_inner = &NistCurve {
    name: "P-256",
    generate: function(r: io::Reader) -> (&ecdh::PrivateKey, Error) {
        return ecdh::generate_key(ecdh::p256(), r)
    },
    new_private_key_field: function(b: [byte]) -> (&ecdh::PrivateKey, Error) {
        return ecdh::new_private_key(ecdh::p256(), b)
    },
    new_public_key_field: function(public_key: [byte]) -> (&ecdh::PublicKey, Error) {
        return ecdh::new_public_key(ecdh::p256(), public_key)
    },
    shared_secret: function(priv: &ecdh::PrivateKey, pub: &ecdh::PublicKey) -> ([byte], Error) {
        return ecdh::ecdh(ecdh::p256(), priv, pub)
    },
}

// p384 returns a `Curve` which implements NIST P-384 (FIPS 186-3, section D.2.4),
// also known as secp384r1.
// Multiple invocations of this function will return the same value, which can
// be used for equality checks and switch statements.
export function p384() -> Curve {
    return p384_inner
}

let p384_inner = &NistCurve {
    name: "P-384",
    generate: function(r: io::Reader) -> (&ecdh::PrivateKey, Error) {
        return ecdh::generate_key(ecdh::p384(), r)
    },
    new_private_key_field: function(b: [byte]) -> (&ecdh::PrivateKey, Error) {
        return ecdh::new_private_key(ecdh::p384(), b)
    },
    new_public_key_field: function(public_key: [byte]) -> (&ecdh::PublicKey, Error) {
        return ecdh::new_public_key(ecdh::p384(), public_key)
    },
    shared_secret: function(priv: &ecdh::PrivateKey, pub: &ecdh::PublicKey) -> ([byte], Error) {
        return ecdh::ecdh(ecdh::p384(), priv, pub)
    },
}

// p521 returns a `Curve` which implements NIST P-521 (FIPS 186-3, section D.2.5),
// also known as secp521r1.
// Multiple invocations of this function will return the same value, which can
// be used for equality checks and switch statements.
export function p521() -> Curve {
    return p521_inner
}

let p521_inner = &NistCurve {
    name: "P-521",
    generate: function(r: io::Reader) -> (&ecdh::PrivateKey, Error) {
        return ecdh::generate_key(ecdh::p521(), r)
    },
    new_private_key_field: function(b: [byte]) -> (&ecdh::PrivateKey, Error) {
        return ecdh::new_private_key(ecdh::p521(), b)
    },
    new_public_key_field: function(public_key: [byte]) -> (&ecdh::PublicKey, Error) {
        return ecdh::new_public_key(ecdh::p521(), public_key)
    },
    shared_secret: function(priv: &ecdh::PrivateKey, pub: &ecdh::PublicKey) -> ([byte], Error) {
        return ecdh::ecdh(ecdh::p521(), priv, pub)
    },
}
