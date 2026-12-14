// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !fips140v1.0

// Translated from go1.27.5 src/crypto/mldsa/mldsa_fips140v1.26.go
module mldsa

import crypto
import crypto.internal.fips140.mldsa
import errors
import io

// PrivateKey is an in-memory ML-DSA private key. It implements `crypto::Signer`
// and the informal extended `crypto::PrivateKey` interface.
// A PrivateKey is safe for concurrent use.
export struct PrivateKey {
    k: mldsa::PrivateKey,
}

let err_invalid_parameters = errors::new("mldsa: invalid parameters")

// generate_key generates a new random ML-DSA private key.
export function generate_key(params: Parameters) -> (&PrivateKey, Error) {
    when params is {
        mldsa44() => {
            return (&PrivateKey { k: *mldsa::generate_key44() }, nil)
        }
        mldsa65() => {
            return (&PrivateKey { k: *mldsa::generate_key65() }, nil)
        }
        mldsa87() => {
            return (&PrivateKey { k: *mldsa::generate_key87() }, nil)
        }
        _ => {
            return (nil, err_invalid_parameters)
        }
    }
}

// new_private_key decodes an ML-DSA private key from the given seed.
// The seed must be exactly `PRIVATE_KEY_SIZE` bytes long.
export function new_private_key(params: Parameters, seed: [byte]) -> (&PrivateKey, Error) {
    let mutable err: Error = nil
    let mutable k: &mldsa::PrivateKey = nil
    when params is {
        mldsa44() => {
            (k, err) = mldsa::new_private_key44(seed)
        }
        mldsa65() => {
            (k, err) = mldsa::new_private_key65(seed)
        }
        mldsa87() => {
            (k, err) = mldsa::new_private_key87(seed)
        }
        _ => {
            return (nil, err_invalid_parameters)
        }
    }
    if err != nil {
        return (nil, err)
    }
    return (&PrivateKey { k: *k }, nil)
}

// PrivateKey.public returns the corresponding `PublicKey` for this private key.
// It implements the `crypto::Signer` interface.
export function (mutable sk: &PrivateKey).public() -> crypto::PublicKey {
    return sk.public_key()
}

// PrivateKey.equal reports whether sk and x are the same key (i.e. they are derived from
// the same seed).
// If x is not a *PrivateKey, Equal returns false.
export function (mutable sk: &PrivateKey).equal(x: crypto::PrivateKey) -> boolean {
    let (mutable other, ok) = try_as<&PrivateKey>(x)
    if not ok or other == nil {
        return false
    }
    return sk.k.equal(&other.k)
}

// PrivateKey.public_key returns the corresponding `PublicKey` for this private key.
export function (mutable sk: &PrivateKey).public_key() -> &PublicKey {
    return &PublicKey { p: *sk.k.public_key() }
}

// PrivateKey.bytes returns the private key seed.
export function (mutable sk: &PrivateKey).bytes() -> [byte] {
    return sk.k.bytes()
}

let err_invalid_signer_opts = errors::new("mldsa: invalid SignerOpts")

// PrivateKey.sign returns a signature of the given message using this private key.
// If opts is nil or opts.HashFunc returns zero, the message is signed directly.
// If opts.HashFunc returns `crypto::MLDSA_MU`, the provided message must be a
// [pre-hashed μ message representative]. opts can be of type *`Options` if a
// context string is desired along with a directly-signed message. The io.Reader
// argument is ignored.
// [pre-hashed μ message representative]: https://www.rfc-editor.org/rfc/rfc9881.html#externalmu
export function (mutable sk: &PrivateKey).sign(_: io::Reader, message: [byte], mutable opts: crypto::SignerOpts) -> ([byte], Error) {
    if sk.k == mldsa::PrivateKey {} {
        return (nil, errors::new("mldsa: zero private key"))
    }
    if opts == nil {
        opts = &Options {}
    }
    when opts.hash_func() is {
        0 => {
            let mutable context: string = ""
            {
                let (opts, ok) = try_as<&Options>(opts)
                if ok and opts != nil {
                    context = opts.context
                }
            }
            return mldsa::sign(&sk.k, message, context)
        }
        crypto::MLDSA_MU => {
            return mldsa::sign_external_mu(&sk.k, message)
        }
        _ => {
            return (nil, err_invalid_signer_opts)
        }
    }
}

// PrivateKey.sign_deterministic works like `PrivateKey.sign`, but the signature is
// deterministic.
export function (mutable sk: &PrivateKey).sign_deterministic(message: [byte], mutable opts: crypto::SignerOpts) -> ([byte], Error) {
    if sk.k == mldsa::PrivateKey {} {
        return (nil, errors::new("mldsa: zero private key"))
    }
    if opts == nil {
        opts = &Options {}
    }
    when opts.hash_func() is {
        0 => {
            let mutable context: string = ""
            {
                let (opts, ok) = try_as<&Options>(opts)
                if ok and opts != nil {
                    context = opts.context
                }
            }
            return mldsa::sign_deterministic(&sk.k, message, context)
        }
        crypto::MLDSA_MU => {
            return mldsa::sign_external_mu_deterministic(&sk.k, message)
        }
        _ => {
            return (nil, err_invalid_signer_opts)
        }
    }
}

// PublicKey is an ML-DSA public key. It implements the informal extended
// `crypto::PublicKey` interface.
// A PublicKey is safe for concurrent use.
export struct PublicKey {
    p: mldsa::PublicKey,
}

// new_public_key creates a new ML-DSA public key from the given encoding.
export function new_public_key(params: Parameters, encoding: [byte]) -> (&PublicKey, Error) {
    return new_public_key_inner(&PublicKey {}, params, encoding)
}

function new_public_key_inner(mutable pub: &PublicKey, params: Parameters, encoding: [byte]) -> (&PublicKey, Error) {
    let mutable err: Error = nil
    let mutable pk: &mldsa::PublicKey = nil
    when params is {
        mldsa44() => {
            (pk, err) = mldsa::new_public_key44(encoding)
        }
        mldsa65() => {
            (pk, err) = mldsa::new_public_key65(encoding)
        }
        mldsa87() => {
            (pk, err) = mldsa::new_public_key87(encoding)
        }
        _ => {
            return (nil, err_invalid_parameters)
        }
    }
    if err != nil {
        return (nil, err)
    }
    pub.p = *pk
    return (pub, nil)
}

// PublicKey.bytes returns the public key encoding.
export function (mutable pk: &PublicKey).bytes() -> [byte] {
    return pk.p.bytes()
}

// PublicKey.equal reports whether pk and x are the same key (i.e. they have the same
// encoding).
// If x is not a *PublicKey, Equal returns false.
export function (mutable pk: &PublicKey).equal(x: crypto::PublicKey) -> boolean {
    let (mutable other, ok) = try_as<&PublicKey>(x)
    if not ok or other == nil {
        return false
    }
    return pk.p.equal(&other.p)
}

// PublicKey.parameters returns the parameters associated with this public key.
export function (mutable pk: &PublicKey).parameters() -> Parameters {
    when pk.p.parameters() is {
        "ML-DSA-44" => {
            return mldsa44()
        }
        "ML-DSA-65" => {
            return mldsa65()
        }
        "ML-DSA-87" => {
            return mldsa87()
        }
        _ => {
            panic("mldsa: invalid parameters in public key")
        }
    }
}

// verify reports whether signature is a valid signature of message by pk.
// If opts is nil, it's equivalent to the zero value of Options.
export function verify(mutable pk: &PublicKey, message: [byte], signature: [byte], mutable opts: &Options) -> Error {
    if pk == nil {
        return errors::new("mldsa: nil public key")
    }
    if pk.p == mldsa::PublicKey {} {
        return errors::new("mldsa: zero public key")
    }
    if opts == nil {
        opts = &Options {}
    }
    return mldsa::verify(&pk.p, message, signature, opts.context)
}
