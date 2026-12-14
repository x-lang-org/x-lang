// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/key_schedule.go
module tls

import crypto
import crypto.ecdh
import crypto.fips140
import crypto.hmac
import crypto.internal.fips140.tls13
import crypto.mlkem
import errors
import hash
import io

// CipherSuiteTLS13.next_traffic_secret generates the next traffic secret, given the current one,
// according to RFC 8446, Section 7.2.
function (c: &CipherSuiteTLS13).next_traffic_secret(traffic_secret: [byte]) -> [byte] {
    return tls13::expand_label(c.hash.new, traffic_secret, "traffic upd", nil, c.hash.size())
}

// CipherSuiteTLS13.traffic_key generates traffic keys according to RFC 8446, Section 7.3.
function (c: &CipherSuiteTLS13).traffic_key(traffic_secret: [byte]) -> ([byte], [byte]) {
    let mutable key: [byte] = nil
    let mutable iv: [byte] = nil
    key = tls13::expand_label(c.hash.new, traffic_secret, "key", nil, c.key_len)
    iv = tls13::expand_label(c.hash.new, traffic_secret, "iv", nil, AEAD_NONCE_LENGTH)
    return (key, iv)
}

// CipherSuiteTLS13.finished_hash generates the Finished verify_data or PskBinderEntry according
// to RFC 8446, Section 4.4.4. See sections 4.4 and 4.2.11.2 for the baseKey
// selection.
function (c: &CipherSuiteTLS13).finished_hash(base_key: [byte], transcript: hash::Hash) -> [byte] {
    let finished_key = tls13::expand_label(c.hash.new, base_key, "finished", nil, c.hash.size())
    let verify_data = hmac::new(c.hash.new, finished_key)
    verify_data.write(transcript.sum(nil))
    return verify_data.sum(nil)
}

// CipherSuiteTLS13.export_keying_material implements RFC5705 exporters for TLS 1.3 according to
// RFC 8446, Section 7.5.
function (c: &CipherSuiteTLS13).export_keying_material(mutable s: &tls13::MasterSecret, transcript: hash::Hash) -> (string, [byte], integer) -> ([byte], Error) {
    let mutable exp_master_secret = s.exporter_master_secret(transcript)
    return function(label: string, context: [byte], length: integer) -> ([byte], Error) {
        return (exp_master_secret.exporter(label, context, length), nil)
    }
}

struct KeySharePrivateKeys {
    ecdhe: &ecdh::PrivateKey,
    mlkem: crypto::Decapsulator,
}

// A keyExchange implements a TLS 1.3 KEM.
interface KeyExchange {
    private function key_shares(rand: io::Reader) -> (&KeySharePrivateKeys, [KeyShare], Error)
    private function server_shared_secret(rand: io::Reader, client_key_share: [byte]) -> ([byte], KeyShare, Error)
    private function client_shared_secret(priv: &KeySharePrivateKeys, server_key_share: [byte]) -> ([byte], Error)
}

function key_exchange_for_curve_id(id: CurveID) -> (KeyExchange, Error) {
    let mlkem_generate_key768 = function() -> (crypto::Decapsulator, Error) {
        return mlkem::generate_key768()
    }
    let mlkem_generate_key1024 = function() -> (crypto::Decapsulator, Error) {
        return mlkem::generate_key1024()
    }
    let mlkem_new_public_key768 = function(b: [byte]) -> (crypto::Encapsulator, Error) {
        return mlkem::new_encapsulation_key768(b)
    }
    let mlkem_new_public_key1024 = function(b: [byte]) -> (crypto::Encapsulator, Error) {
        return mlkem::new_encapsulation_key1024(b)
    }
    when id is {
        X25519 => {
            return (&EcdhKeyExchange { id: id, curve: ecdh::x25519() }, nil)
        }
        CURVE_P256 => {
            return (&EcdhKeyExchange { id: id, curve: ecdh::p256() }, nil)
        }
        CURVE_P384 => {
            return (&EcdhKeyExchange { id: id, curve: ecdh::p384() }, nil)
        }
        CURVE_P521 => {
            return (&EcdhKeyExchange { id: id, curve: ecdh::p521() }, nil)
        }
        X25519_MLKEM768 => {
            return (&HybridKeyExchange {
                id: id,
                ecdh: EcdhKeyExchange { id: X25519, curve: ecdh::x25519() },
                ecdh_element_size: 32,
                mlkem_public_key_size: mlkem::ENCAPSULATION_KEY_SIZE768,
                mlkem_ciphertext_size: mlkem::CIPHERTEXT_SIZE768,
                mlkem_generate_key: mlkem_generate_key768,
                mlkem_new_public_key: mlkem_new_public_key768,
            }, nil)
        }
        SEC_P256R1_MLKEM768 => {
            return (&HybridKeyExchange {
                id: id,
                ecdh: EcdhKeyExchange { id: CURVE_P256, curve: ecdh::p256() },
                ecdh_element_size: 65,
                mlkem_public_key_size: mlkem::ENCAPSULATION_KEY_SIZE768,
                mlkem_ciphertext_size: mlkem::CIPHERTEXT_SIZE768,
                mlkem_generate_key: mlkem_generate_key768,
                mlkem_new_public_key: mlkem_new_public_key768,
            }, nil)
        }
        SEC_P384R1_MLKEM1024 => {
            return (&HybridKeyExchange {
                id: id,
                ecdh: EcdhKeyExchange { id: CURVE_P384, curve: ecdh::p384() },
                ecdh_element_size: 97,
                mlkem_public_key_size: mlkem::ENCAPSULATION_KEY_SIZE1024,
                mlkem_ciphertext_size: mlkem::CIPHERTEXT_SIZE1024,
                mlkem_generate_key: mlkem_generate_key1024,
                mlkem_new_public_key: mlkem_new_public_key1024,
            }, nil)
        }
        MLKEM1024 => {
            return (&Mlkem1024KeyExchange {}, nil)
        }
        _ => {
            return (nil, errors::new("tls: unsupported key exchange"))
        }
    }
}

struct Mlkem1024KeyExchange {}

function (ke: &Mlkem1024KeyExchange).key_shares(_: io::Reader) -> (&KeySharePrivateKeys, [KeyShare], Error) {
    let (mutable priv, err) = mlkem::generate_key1024()
    if err != nil {
        return (nil, nil, err)
    }
    return (&KeySharePrivateKeys { mlkem: priv }, [KeyShare { group: MLKEM1024, data: priv.encapsulation_key().bytes() }], nil)
}

function (ke: &Mlkem1024KeyExchange).server_shared_secret(_: io::Reader, client_key_share: [byte]) -> ([byte], KeyShare, Error) {
    let (mutable peer_key, err) = mlkem::new_encapsulation_key1024(client_key_share)
    if err != nil {
        return (nil, KeyShare {}, err)
    }
    let (shared_key, key_share_data) = peer_key.encapsulate()
    return (shared_key, KeyShare { group: MLKEM1024, data: key_share_data }, nil)
}

function (ke: &Mlkem1024KeyExchange).client_shared_secret(priv: &KeySharePrivateKeys, server_key_share: [byte]) -> ([byte], Error) {
    let (shared_key, err) = priv.mlkem.decapsulate(server_key_share)
    if err != nil {
        return (nil, err)
    }
    return (shared_key, nil)
}

struct EcdhKeyExchange {
    id: CurveID,
    curve: ecdh::Curve,
}

function (ke: &EcdhKeyExchange).key_shares(rand: io::Reader) -> (&KeySharePrivateKeys, [KeyShare], Error) {
    let (mutable priv, err) = ke.curve.generate_key(rand)
    if err != nil {
        return (nil, nil, err)
    }
    return (&KeySharePrivateKeys { ecdhe: priv }, [KeyShare { group: ke.id, data: priv.public_key().bytes() }], nil)
}

function (ke: &EcdhKeyExchange).server_shared_secret(rand: io::Reader, client_key_share: [byte]) -> ([byte], KeyShare, Error) {
    let (mutable key, mutable err) = ke.curve.generate_key(rand)
    if err != nil {
        return (nil, KeyShare {}, err)
    }
    let mutable peer_key: &ecdh::PublicKey = nil
    (peer_key, err) = ke.curve.new_public_key(client_key_share)
    if err != nil {
        return (nil, KeyShare {}, err)
    }
    let mutable shared_key: [byte] = nil
    (shared_key, err) = key.ecdh(peer_key)
    if err != nil {
        return (nil, KeyShare {}, err)
    }
    return (shared_key, KeyShare { group: ke.id, data: key.public_key().bytes() }, nil)
}

function (ke: &EcdhKeyExchange).client_shared_secret(mutable priv: &KeySharePrivateKeys, server_key_share: [byte]) -> ([byte], Error) {
    let (peer_key, mutable err) = ke.curve.new_public_key(server_key_share)
    if err != nil {
        return (nil, err)
    }
    let mutable shared_key: [byte] = nil
    (shared_key, err) = priv.ecdhe.ecdh(peer_key)
    if err != nil {
        return (nil, err)
    }
    return (shared_key, nil)
}

struct HybridKeyExchange {
    id: CurveID,
    ecdh: EcdhKeyExchange,
    ecdh_element_size: integer,
    mlkem_public_key_size: integer,
    mlkem_ciphertext_size: integer,
    mlkem_generate_key: () -> (crypto::Decapsulator, Error),
    mlkem_new_public_key: ([byte]) -> (crypto::Encapsulator, Error),
}

function (mutable ke: &HybridKeyExchange).key_shares(rand: io::Reader) -> (&KeySharePrivateKeys, [KeyShare], Error) {
    let mutable priv: &KeySharePrivateKeys = nil
    let mutable ecdh_shares: [KeyShare] = nil
    let mutable err: Error = nil
    fips140::without_enforcement(function() {
        (priv, ecdh_shares, err) = ke.ecdh.key_shares(rand)
    })
    if err != nil {
        return (nil, nil, err)
    }
    (priv.mlkem, err) = ke.mlkem_generate_key()
    if err != nil {
        return (nil, nil, err)
    }
    let mutable share_data: [byte] = nil
    if ke.id == X25519_MLKEM768 {
        share_data = priv.mlkem.encapsulator().bytes().extend(ecdh_shares[0].data)
    } else {
        share_data = ecdh_shares[0].data.extend(priv.mlkem.encapsulator().bytes())
    }
    return (priv, [KeyShare { group: ke.id, data: share_data }, ecdh_shares[0]], nil)
}

function (mutable ke: &HybridKeyExchange).server_shared_secret(rand: io::Reader, client_key_share: [byte]) -> ([byte], KeyShare, Error) {
    if client_key_share.length() != ke.ecdh_element_size + ke.mlkem_public_key_size {
        return (nil, KeyShare {}, errors::new("tls: invalid client key share length for hybrid key exchange"))
    }
    let mutable ecdh_share_data: [byte] = nil
    let mutable mlkem_share_data: [byte] = nil
    if ke.id == X25519_MLKEM768 {
        mlkem_share_data = client_key_share[..<ke.mlkem_public_key_size]
        ecdh_share_data = client_key_share[ke.mlkem_public_key_size..]
    } else {
        ecdh_share_data = client_key_share[..<ke.ecdh_element_size]
        mlkem_share_data = client_key_share[ke.ecdh_element_size..]
    }
    let mutable ecdh_shared_secret: [byte] = nil
    let mutable ks = KeyShare {}
    let mutable err: Error = nil
    fips140::without_enforcement(function() {
        (ecdh_shared_secret, ks, err) = ke.ecdh.server_shared_secret(rand, ecdh_share_data)
    })
    if err != nil {
        return (nil, KeyShare {}, err)
    }
    let mutable mlkem_peer_key: crypto::Encapsulator = nil
    (mlkem_peer_key, err) = ke.mlkem_new_public_key(mlkem_share_data)
    if err != nil {
        return (nil, KeyShare {}, err)
    }
    let (mlkem_shared_secret, mlkem_key_share) = mlkem_peer_key.encapsulate()
    let mutable shared_key: [byte] = nil
    if ke.id == X25519_MLKEM768 {
        shared_key = mlkem_shared_secret.extend(ecdh_shared_secret)
        ks.data = mlkem_key_share.extend(ks.data)
    } else {
        shared_key = ecdh_shared_secret.extend(mlkem_shared_secret)
        ks.data = ks.data.extend(mlkem_key_share)
    }
    ks.group = ke.id
    return (shared_key, ks, nil)
}

function (mutable ke: &HybridKeyExchange).client_shared_secret(priv: &KeySharePrivateKeys, server_key_share: [byte]) -> ([byte], Error) {
    if server_key_share.length() != ke.ecdh_element_size + ke.mlkem_ciphertext_size {
        return (nil, errors::new("tls: invalid server key share length for hybrid key exchange"))
    }
    let mutable ecdh_share_data: [byte] = nil
    let mutable mlkem_share_data: [byte] = nil
    if ke.id == X25519_MLKEM768 {
        mlkem_share_data = server_key_share[..<ke.mlkem_ciphertext_size]
        ecdh_share_data = server_key_share[ke.mlkem_ciphertext_size..]
    } else {
        ecdh_share_data = server_key_share[..<ke.ecdh_element_size]
        mlkem_share_data = server_key_share[ke.ecdh_element_size..]
    }
    let mutable ecdh_shared_secret: [byte] = nil
    let mutable err: Error = nil
    fips140::without_enforcement(function() {
        (ecdh_shared_secret, err) = ke.ecdh.client_shared_secret(priv, ecdh_share_data)
    })
    if err != nil {
        return (nil, err)
    }
    let mutable mlkem_shared_secret: [byte] = nil
    (mlkem_shared_secret, err) = priv.mlkem.decapsulate(mlkem_share_data)
    if err != nil {
        return (nil, err)
    }
    let mutable shared_key: [byte] = nil
    if ke.id == X25519_MLKEM768 {
        shared_key = mlkem_shared_secret.extend(ecdh_shared_secret)
    } else {
        shared_key = ecdh_shared_secret.extend(mlkem_shared_secret)
    }
    return (shared_key, nil)
}
