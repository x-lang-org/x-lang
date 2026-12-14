// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/key_agreement.go
module tls

import crypto
import crypto.ecdh
import crypto.md5
import crypto.rsa
import crypto.sha1
import crypto.x509
import errors
import fmt
import io
import slices

// A keyAgreement implements the client and server side of a TLS 1.0–1.2 key
// agreement protocol by generating and processing key exchange messages.
interface KeyAgreement {
    private function generate_server_key_exchange(_: &Config, _: &Certificate, _: &ClientHelloMsg, _: &ServerHelloMsg) -> (&ServerKeyExchangeMsg, Error)
    private function process_client_key_exchange(_: &Config, _: &Certificate, _: &ClientKeyExchangeMsg, _: uint16) -> ([byte], Error)
    private function process_server_key_exchange(_: &Config, _: &ClientHelloMsg, _: &ServerHelloMsg, _: &x509::Certificate, _: &ServerKeyExchangeMsg) -> Error
    private function generate_client_key_exchange(_: &Config, _: &ClientHelloMsg, _: &x509::Certificate) -> ([byte], &ClientKeyExchangeMsg, Error)
}

let err_client_key_exchange = errors::new("tls: invalid ClientKeyExchange message")

let err_server_key_exchange = errors::new("tls: invalid ServerKeyExchange message")

// RsaKeyAgreement implements the standard TLS key agreement where the client
// encrypts the pre-master secret to the server's public key.
struct RsaKeyAgreement {}

function (ka: RsaKeyAgreement).generate_server_key_exchange(config: &Config, cert: &Certificate, client_hello: &ClientHelloMsg, hello: &ServerHelloMsg) -> (&ServerKeyExchangeMsg, Error) {
    return (nil, nil)
}

function (ka: RsaKeyAgreement).process_client_key_exchange(mutable config: &Config, cert: &Certificate, ckx: &ClientKeyExchangeMsg, version: uint16) -> ([byte], Error) {
    if ckx.ciphertext.length() < 2 {
        return (nil, err_client_key_exchange)
    }
    let ciphertext_len = ((ckx.ciphertext[0] as integer) << 8) | (ckx.ciphertext[1] as integer)
    if ciphertext_len != ckx.ciphertext.length() - 2 {
        return (nil, err_client_key_exchange)
    }
    let ciphertext = ckx.ciphertext[2..]
    let (priv, ok) = try_as<crypto::Decrypter>(cert.private_key)
    if not ok {
        return (nil, errors::new("tls: certificate private key does not implement crypto.Decrypter"))
    }
    let (pre_master_secret, err) = priv.decrypt(config.rand_inner(), ciphertext, &rsa::PKCS1v15DecryptOptions { session_key_len: 48 })
    if err != nil {
        return (nil, err)
    }
    return (pre_master_secret, nil)
}

function (ka: RsaKeyAgreement).process_server_key_exchange(config: &Config, client_hello: &ClientHelloMsg, server_hello: &ServerHelloMsg, cert: &x509::Certificate, skx: &ServerKeyExchangeMsg) -> Error {
    return errors::new("tls: unexpected ServerKeyExchange")
}

function (ka: RsaKeyAgreement).generate_client_key_exchange(mutable config: &Config, client_hello: &ClientHelloMsg, cert: &x509::Certificate) -> ([byte], &ClientKeyExchangeMsg, Error) {
    let mutable pre_master_secret = ([byte])::with_length(48)
    pre_master_secret[0] = (client_hello.vers >> 8) as byte
    pre_master_secret[1] = client_hello.vers as byte
    let (_, mutable err) = io::read_full(config.rand_inner(), pre_master_secret[2..])
    if err != nil {
        return (nil, nil, err)
    }
    let (rsa_key, ok) = try_as<&rsa::PublicKey>(cert.public_key)
    if not ok {
        return (nil, nil, errors::new("tls: server certificate contains incorrect key type for selected ciphersuite"))
    }
    let mutable encrypted: [byte] = nil
    (encrypted, err) = rsa::encrypt_pkcs1v15(config.rand_inner(), rsa_key, pre_master_secret)
    if err != nil {
        return (nil, nil, err)
    }
    let mutable ckx = &ClientKeyExchangeMsg {}
    ckx.ciphertext = ([byte])::with_length(encrypted.length() + 2)
    ckx.ciphertext[0] = (encrypted.length() >> 8) as byte
    ckx.ciphertext[1] = encrypted.length() as byte
    ckx.ciphertext[2..].copy_from(encrypted)
    return (pre_master_secret, ckx, nil)
}

// sha1_hash calculates a SHA1 hash over the given byte slices.
function sha1_hash(slices: [[byte]]) -> [byte] {
    let hsha1 = sha1::new()
    for slice in slices {
        hsha1.write(slice)
    }
    return hsha1.sum(nil)
}

// md5_sha1_hash implements TLS 1.0's hybrid hash function which consists of the
// concatenation of an MD5 and SHA1 hash.
function md5_sha1_hash(slices: [[byte]]) -> [byte] {
    let md5sha1 = ([byte])::with_length(md5::SIZE + sha1::SIZE)
    let hmd5 = md5::new()
    for slice in slices {
        hmd5.write(slice)
    }
    md5sha1.copy_from(hmd5.sum(nil))
    md5sha1[md5::SIZE..].copy_from(sha1_hash(slices))
    return md5sha1
}

// hash_for_server_key_exchange hashes the given slices and returns their digest
// using a hash based on the sigType. It can only be used for TLS 1.0 and 1.1.
function hash_for_server_key_exchange(sig_type: uint8, slices: [[byte]]...) -> [byte] {
    if sig_type == SIGNATURE_ECDSA {
        return sha1_hash(slices)
    }
    return md5_sha1_hash(slices)
}

// EcdheKeyAgreement implements a TLS key agreement where the server
// generates an ephemeral EC public/private key pair and signs it. The
// pre-master secret is then calculated using ECDH. The signature may
// be ECDSA, Ed25519 or RSA.
struct EcdheKeyAgreement {
    version: uint16,
    is_rsa: boolean,
    ckx: &ClientKeyExchangeMsg,
    pre_master_secret: [byte],
    curve_id: CurveID,
    signature_algorithm: SignatureScheme,
    key: &ecdh::PrivateKey,
}

function (mutable ka: &EcdheKeyAgreement).generate_server_key_exchange(mutable config: &Config, cert: &Certificate, client_hello: &ClientHelloMsg, hello: &ServerHelloMsg) -> (&ServerKeyExchangeMsg, Error) {
    for c in client_hello.supported_curves {
        if config.supports_curve(ka.version, c) {
            ka.curve_id = c
            break
        }
    }
    if ka.curve_id == 0 {
        return (nil, errors::new("tls: no supported elliptic curves offered"))
    }
    {
        let (_, ok) = curve_for_curve_id(ka.curve_id)
        if not ok {
            return (nil, errors::new("tls: internal error: supportsCurve accepted unimplemented curve"))
        }
    }
    let (mutable key, mutable err) = generate_ecdhe_key(config.rand_inner(), ka.curve_id)
    if err != nil {
        return (nil, err)
    }
    ka.key = key
    let ecdhe_public = key.public_key().bytes()
    let mutable server_ecdhe_params = ([byte])::with_length(1 + 2 + 1 + ecdhe_public.length())
    server_ecdhe_params[0] = 3
    server_ecdhe_params[1] = (ka.curve_id >> 8) as byte
    server_ecdhe_params[2] = ka.curve_id as byte
    server_ecdhe_params[3] = ecdhe_public.length() as byte
    server_ecdhe_params[4..].copy_from(ecdhe_public)
    let (priv, ok) = try_as<crypto::Signer>(cert.private_key)
    if not ok {
        return (nil, fmt::errorf("tls: certificate private key of type %T does not implement crypto.Signer", cert.private_key))
    }
    let mutable sig: [byte] = nil
    if ka.version >= VERSION_TLS12 {
        (ka.signature_algorithm, err) = select_signature_scheme(ka.version, cert, client_hello.supported_signature_algorithms)
        if err != nil {
            return (nil, err)
        }
        let (sig_type, sig_hash, mutable err) = type_and_hash_from_signature_scheme(ka.signature_algorithm)
        if err != nil {
            return (nil, err)
        }
        if sig_hash == crypto::SHA1 {
            tlssha1.value()
            tlssha1.inc_non_default()
        }
        let signed = slices::concat(client_hello.random, hello.random, server_ecdhe_params)
        if (sig_type == SIGNATURE_PKCS1V15 or sig_type == SIGNATURE_RSAPSS) != ka.is_rsa {
            return (nil, errors::new("tls: certificate cannot be used with the selected cipher suite"))
        }
        let mutable sign_opts = sig_hash as crypto::SignerOpts
        if sig_type == SIGNATURE_RSAPSS {
            sign_opts = &rsa::PSSOptions { salt_length: rsa::PSS_SALT_LENGTH_EQUALS_HASH, hash: sig_hash }
        }
        (sig, err) = crypto::sign_message(priv, config.rand_inner(), signed, sign_opts)
        if err != nil {
            return (nil, errors::new("tls: failed to sign ECDHE parameters: " + err.error()))
        }
    } else {
        if not auth_policy_allows_public_key(priv.public()) {
            return (nil, &PolicyError { setting: "tlsauth", value: auth_policy, msg: "tls: certificate" })
        }
        let (sig_type, sig_hash, mutable err) = legacy_type_and_hash_from_public_key(priv.public())
        if err != nil {
            return (nil, err)
        }
        let signed = hash_for_server_key_exchange(sig_type, client_hello.random, hello.random, server_ecdhe_params)
        if (sig_type == SIGNATURE_PKCS1V15) != ka.is_rsa {
            return (nil, errors::new("tls: certificate cannot be used with the selected cipher suite"))
        }
        (sig, err) = priv.sign(config.rand_inner(), signed, sig_hash)
        if err != nil {
            return (nil, errors::new("tls: failed to sign ECDHE parameters: " + err.error()))
        }
    }
    let mutable skx = &ServerKeyExchangeMsg {}
    let mutable sig_and_hash_len = 0
    if ka.version >= VERSION_TLS12 {
        sig_and_hash_len = 2
    }
    skx.key = ([byte])::with_length(server_ecdhe_params.length() + sig_and_hash_len + 2 + sig.length())
    skx.key.copy_from(server_ecdhe_params)
    let mutable k = skx.key[server_ecdhe_params.length()..]
    if ka.version >= VERSION_TLS12 {
        k[0] = (ka.signature_algorithm >> 8) as byte
        k[1] = ka.signature_algorithm as byte
        k = k[2..]
    }
    k[0] = (sig.length() >> 8) as byte
    k[1] = sig.length() as byte
    k[2..].copy_from(sig)
    return (skx, nil)
}

function (mutable ka: &EcdheKeyAgreement).process_client_key_exchange(config: &Config, cert: &Certificate, ckx: &ClientKeyExchangeMsg, version: uint16) -> ([byte], Error) {
    if ckx.ciphertext.length() == 0 or ckx.ciphertext[0] as integer != ckx.ciphertext.length() - 1 {
        return (nil, err_client_key_exchange)
    }
    let (peer_key, mutable err) = ka.key.curve().new_public_key(ckx.ciphertext[1..])
    if err != nil {
        return (nil, err_client_key_exchange)
    }
    let mutable pre_master_secret: [byte] = nil
    (pre_master_secret, err) = ka.key.ecdh(peer_key)
    if err != nil {
        return (nil, err_client_key_exchange)
    }
    return (pre_master_secret, nil)
}

function (mutable ka: &EcdheKeyAgreement).process_server_key_exchange(mutable config: &Config, client_hello: &ClientHelloMsg, server_hello: &ServerHelloMsg, cert: &x509::Certificate, skx: &ServerKeyExchangeMsg) -> Error {
    if skx.key.length() < 4 {
        return err_server_key_exchange
    }
    if skx.key[0] != 3 {
        return errors::new("tls: server selected unsupported curve")
    }
    ka.curve_id = ((skx.key[1] as CurveID) << 8) | (skx.key[2] as CurveID)
    let public_len = skx.key[3] as integer
    if public_len + 4 > skx.key.length() {
        return err_server_key_exchange
    }
    let server_ecdhe_params = skx.key[..<4 + public_len]
    let public_key = server_ecdhe_params[4..]
    let mutable sig = skx.key[4 + public_len..]
    if sig.length() < 2 {
        return err_server_key_exchange
    }
    if ka.version >= VERSION_TLS12 {
        ka.signature_algorithm = ((sig[0] as SignatureScheme) << 8) | (sig[1] as SignatureScheme)
        sig = sig[2..]
        if sig.length() < 2 {
            return err_server_key_exchange
        }
        when ka.signature_algorithm is {
            MLDSA44 | MLDSA65 | MLDSA87 => {
                return errors::new("tls: server selected ML-DSA with TLS version < 1.3")
            }
        }
    }
    let sig_len = ((sig[0] as integer) << 8) | (sig[1] as integer)
    if sig_len + 2 != sig.length() {
        return err_server_key_exchange
    }
    sig = sig[2..]
    if not slices::contains(client_hello.supported_curves, ka.curve_id) {
        return errors::new("tls: server selected unoffered curve")
    }
    {
        let (_, ok) = curve_for_curve_id(ka.curve_id)
        if not ok {
            return errors::new("tls: server selected unsupported curve")
        }
    }
    let (mutable key, mutable err) = generate_ecdhe_key(config.rand_inner(), ka.curve_id)
    if err != nil {
        return err
    }
    ka.key = key
    let mutable peer_key: &ecdh::PublicKey = nil
    (peer_key, err) = key.curve().new_public_key(public_key)
    if err != nil {
        return err_server_key_exchange
    }
    (ka.pre_master_secret, err) = key.ecdh(peer_key)
    if err != nil {
        return err_server_key_exchange
    }
    let our_public_key = key.public_key().bytes()
    ka.ckx = &ClientKeyExchangeMsg {}
    ka.ckx.ciphertext = ([byte])::with_length(1 + our_public_key.length())
    ka.ckx.ciphertext[0] = our_public_key.length() as byte
    ka.ckx.ciphertext[1..].copy_from(our_public_key)
    let mutable sig_type: uint8 = 0
    let mutable sig_hash: crypto::Hash = 0
    if ka.version >= VERSION_TLS12 {
        if not is_supported_signature_algorithm(ka.signature_algorithm, client_hello.supported_signature_algorithms) {
            return errors::new("tls: certificate used with invalid signature algorithm")
        }
        (sig_type, sig_hash, err) = type_and_hash_from_signature_scheme(ka.signature_algorithm)
        if err != nil {
            return err
        }
        if sig_hash == crypto::SHA1 {
            tlssha1.value()
            tlssha1.inc_non_default()
        }
        if (sig_type == SIGNATURE_PKCS1V15 or sig_type == SIGNATURE_RSAPSS) != ka.is_rsa {
            return err_server_key_exchange
        }
        let signed = slices::concat(client_hello.random, server_hello.random, server_ecdhe_params)
        {
            let err = verify_handshake_signature(sig_type, cert.public_key, sig_hash, signed, sig)
            if err != nil {
                return errors::new("tls: invalid signature by the server certificate: " + err.error())
            }
        }
    } else {
        (sig_type, sig_hash, err) = legacy_type_and_hash_from_public_key(cert.public_key)
        if err != nil {
            return err
        }
        if (sig_type == SIGNATURE_PKCS1V15) != ka.is_rsa {
            return err_server_key_exchange
        }
        let signed = hash_for_server_key_exchange(sig_type, client_hello.random, server_hello.random, server_ecdhe_params)
        {
            let err = verify_legacy_handshake_signature(sig_type, cert.public_key, sig_hash, signed, sig)
            if err != nil {
                return errors::new("tls: invalid signature by the server certificate: " + err.error())
            }
        }
    }
    return nil
}

function (ka: &EcdheKeyAgreement).generate_client_key_exchange(config: &Config, client_hello: &ClientHelloMsg, cert: &x509::Certificate) -> ([byte], &ClientKeyExchangeMsg, Error) {
    if ka.ckx == nil {
        return (nil, nil, errors::new("tls: missing ServerKeyExchange message"))
    }
    return (ka.pre_master_secret, ka.ckx, nil)
}

// generate_ecdhe_key returns a PrivateKey that implements Diffie-Hellman
// according to RFC 8446, Section 4.2.8.2.
function generate_ecdhe_key(rand: io::Reader, curve_id: CurveID) -> (&ecdh::PrivateKey, Error) {
    let (curve, ok) = curve_for_curve_id(curve_id)
    if not ok {
        return (nil, errors::new("tls: internal error: unsupported curve"))
    }
    return curve.generate_key(rand)
}

function curve_for_curve_id(id: CurveID) -> (ecdh::Curve, boolean) {
    when id is {
        X25519 => {
            return (ecdh::x25519(), true)
        }
        CURVE_P256 => {
            return (ecdh::p256(), true)
        }
        CURVE_P384 => {
            return (ecdh::p384(), true)
        }
        CURVE_P521 => {
            return (ecdh::p521(), true)
        }
        _ => {
            return (nil, false)
        }
    }
}
