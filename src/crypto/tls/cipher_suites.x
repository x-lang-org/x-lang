// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/cipher_suites.go
module tls

import crypto
import crypto.aes
import crypto.cipher
import crypto.des
import crypto.hmac
import crypto.internal.boring
import crypto.internal.fips140.aes as fipsaes
import crypto.internal.fips140.aes.gcm
import crypto.rc4
import crypto.sha1
import crypto.sha256
import crypto.sha512 as _
import fmt
import hash
import internal.cpu
import runtime
import unsafe as _
import "golang.org/x/crypto/chacha20poly1305"

// CipherSuite is a TLS cipher suite. Note that most functions in this package
// accept and expose cipher suite IDs instead of this type.
export struct CipherSuite {
    export id: uint16,
    export name: string,
    export supported_versions: [uint16],
    export insecure: boolean,
}

//go:linkname supported_up_to_tls12 crypto/tls.supportedUpToTLS12
let supported_up_to_tls12: [uint16] = [VERSION_TLS10, VERSION_TLS11, VERSION_TLS12]

//go:linkname supported_only_tls12 crypto/tls.supportedOnlyTLS12
let supported_only_tls12: [uint16] = [VERSION_TLS12]

//go:linkname supported_only_tls13 crypto/tls.supportedOnlyTLS13
let supported_only_tls13: [uint16] = [VERSION_TLS13]

//go:linkname cipher_suites crypto/tls.CipherSuites
// cipher_suites returns a list of cipher suites currently implemented by this
// package, excluding those with security issues, which are returned by
// `insecure_cipher_suites`.
// The list is sorted by ID. Note that the default cipher suites selected by
// this package might depend on logic that can't be captured by a static list,
// and might not match those returned by this function.
export function cipher_suites() -> [&CipherSuite] {
    return [&CipherSuite {
        id: TLS_AES_128_GCM_SHA256,
        name: "TLS_AES_128_GCM_SHA256",
        supported_versions: supported_only_tls13,
        insecure: false,
    }, &CipherSuite {
        id: TLS_AES_256_GCM_SHA384,
        name: "TLS_AES_256_GCM_SHA384",
        supported_versions: supported_only_tls13,
        insecure: false,
    }, &CipherSuite {
        id: TLS_CHACHA20_POLY1305_SHA256,
        name: "TLS_CHACHA20_POLY1305_SHA256",
        supported_versions: supported_only_tls13,
        insecure: false,
    }, &CipherSuite {
        id: TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA,
        name: "TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA",
        supported_versions: supported_up_to_tls12,
        insecure: false,
    }, &CipherSuite {
        id: TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA,
        name: "TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA",
        supported_versions: supported_up_to_tls12,
        insecure: false,
    }, &CipherSuite {
        id: TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA,
        name: "TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA",
        supported_versions: supported_up_to_tls12,
        insecure: false,
    }, &CipherSuite {
        id: TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA,
        name: "TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA",
        supported_versions: supported_up_to_tls12,
        insecure: false,
    }, &CipherSuite {
        id: TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256,
        name: "TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256",
        supported_versions: supported_only_tls12,
        insecure: false,
    }, &CipherSuite {
        id: TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384,
        name: "TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384",
        supported_versions: supported_only_tls12,
        insecure: false,
    }, &CipherSuite {
        id: TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
        name: "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256",
        supported_versions: supported_only_tls12,
        insecure: false,
    }, &CipherSuite {
        id: TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,
        name: "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384",
        supported_versions: supported_only_tls12,
        insecure: false,
    }, &CipherSuite {
        id: TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
        name: "TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256",
        supported_versions: supported_only_tls12,
        insecure: false,
    }, &CipherSuite {
        id: TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256,
        name: "TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256",
        supported_versions: supported_only_tls12,
        insecure: false,
    }]
}

//go:linkname insecure_cipher_suites crypto/tls.InsecureCipherSuites
// insecure_cipher_suites returns a list of cipher suites currently implemented by
// this package and which have security issues.
// Most applications should not use the cipher suites in this list, and should
// only use those returned by `cipher_suites`.
export function insecure_cipher_suites() -> [&CipherSuite] {
    return [&CipherSuite {
        id: TLS_RSA_WITH_RC4_128_SHA,
        name: "TLS_RSA_WITH_RC4_128_SHA",
        supported_versions: supported_up_to_tls12,
        insecure: true,
    }, &CipherSuite {
        id: TLS_RSA_WITH_3_DES_EDE_CBC_SHA,
        name: "TLS_RSA_WITH_3DES_EDE_CBC_SHA",
        supported_versions: supported_up_to_tls12,
        insecure: true,
    }, &CipherSuite {
        id: TLS_RSA_WITH_AES_128_CBC_SHA,
        name: "TLS_RSA_WITH_AES_128_CBC_SHA",
        supported_versions: supported_up_to_tls12,
        insecure: true,
    }, &CipherSuite {
        id: TLS_RSA_WITH_AES_256_CBC_SHA,
        name: "TLS_RSA_WITH_AES_256_CBC_SHA",
        supported_versions: supported_up_to_tls12,
        insecure: true,
    }, &CipherSuite {
        id: TLS_RSA_WITH_AES_128_CBC_SHA256,
        name: "TLS_RSA_WITH_AES_128_CBC_SHA256",
        supported_versions: supported_only_tls12,
        insecure: true,
    }, &CipherSuite {
        id: TLS_RSA_WITH_AES_128_GCM_SHA256,
        name: "TLS_RSA_WITH_AES_128_GCM_SHA256",
        supported_versions: supported_only_tls12,
        insecure: true,
    }, &CipherSuite {
        id: TLS_RSA_WITH_AES_256_GCM_SHA384,
        name: "TLS_RSA_WITH_AES_256_GCM_SHA384",
        supported_versions: supported_only_tls12,
        insecure: true,
    }, &CipherSuite {
        id: TLS_ECDHE_ECDSA_WITH_RC4_128_SHA,
        name: "TLS_ECDHE_ECDSA_WITH_RC4_128_SHA",
        supported_versions: supported_up_to_tls12,
        insecure: true,
    }, &CipherSuite {
        id: TLS_ECDHE_RSA_WITH_RC4_128_SHA,
        name: "TLS_ECDHE_RSA_WITH_RC4_128_SHA",
        supported_versions: supported_up_to_tls12,
        insecure: true,
    }, &CipherSuite {
        id: TLS_ECDHE_RSA_WITH_3_DES_EDE_CBC_SHA,
        name: "TLS_ECDHE_RSA_WITH_3DES_EDE_CBC_SHA",
        supported_versions: supported_up_to_tls12,
        insecure: true,
    }, &CipherSuite {
        id: TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256,
        name: "TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256",
        supported_versions: supported_only_tls12,
        insecure: true,
    }, &CipherSuite {
        id: TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256,
        name: "TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256",
        supported_versions: supported_only_tls12,
        insecure: true,
    }]
}

//go:linkname cipher_suite_name crypto/tls.CipherSuiteName
// cipher_suite_name returns the standard name for the passed cipher suite ID
// (e.g. "TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256"), or a fallback representation
// of the ID value if the cipher suite is not implemented by this package.
export function cipher_suite_name(id: uint16) -> string {
    for c in cipher_suites() {
        if c.id == id {
            return c.name
        }
    }
    for c in insecure_cipher_suites() {
        if c.id == id {
            return c.name
        }
    }
    return fmt::sprintf("0x%04X", id)
}

// SUITE_ECDHE indicates that the cipher suite involves elliptic curve
// Diffie-Hellman. This means that it should only be selected when the
// client indicates that it supports ECC with a curve and point format
// that we're happy with.
const SUITE_ECDHE = 1

// SUITE_EC_SIGN indicates that the cipher suite involves an ECDSA or
// EdDSA signature and therefore may only be selected when the server's
// certificate is ECDSA or EdDSA. If this is not set then the cipher suite
// is RSA based.
const SUITE_EC_SIGN = 2

// SUITE_TLS12 indicates that the cipher suite should only be advertised
// and accepted when using TLS 1.2.
const SUITE_TLS12 = 4

// SUITE_SHA384 indicates that the cipher suite uses SHA384 as the
// handshake hash.
const SUITE_SHA384 = 8

// A cipherSuite is a TLS 1.0–1.2 cipher suite, and defines the key exchange
// mechanism, as well as the cipher+MAC pair or the AEAD.
struct CipherSuite_inner {
    id: uint16,
    key_len: integer,
    mac_len: integer,
    iv_len: integer,
    ka: (uint16) -> KeyAgreement,
    flags: integer,
    cipher: ([byte], [byte], boolean) -> any,
    mac: ([byte]) -> hash::Hash,
    aead: ([byte], [byte]) -> Aead,
}

//go:linkname cipher_suites_inner crypto/tls.cipherSuites
let cipher_suites_inner: [&CipherSuite_inner] = [&CipherSuite_inner {
    id: TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
    key_len: 32,
    mac_len: 0,
    iv_len: 12,
    ka: ecdhe_rsaka,
    flags: SUITE_ECDHE | SUITE_TLS12,
    cipher: nil,
    mac: nil,
    aead: aead_cha_cha20_poly1305,
}, &CipherSuite_inner {
    id: TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256,
    key_len: 32,
    mac_len: 0,
    iv_len: 12,
    ka: ecdhe_ecdsaka,
    flags: SUITE_ECDHE | SUITE_EC_SIGN | SUITE_TLS12,
    cipher: nil,
    mac: nil,
    aead: aead_cha_cha20_poly1305,
}, &CipherSuite_inner {
    id: TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
    key_len: 16,
    mac_len: 0,
    iv_len: 4,
    ka: ecdhe_rsaka,
    flags: SUITE_ECDHE | SUITE_TLS12,
    cipher: nil,
    mac: nil,
    aead: aead_aesgcm,
}, &CipherSuite_inner {
    id: TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256,
    key_len: 16,
    mac_len: 0,
    iv_len: 4,
    ka: ecdhe_ecdsaka,
    flags: SUITE_ECDHE | SUITE_EC_SIGN | SUITE_TLS12,
    cipher: nil,
    mac: nil,
    aead: aead_aesgcm,
}, &CipherSuite_inner {
    id: TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,
    key_len: 32,
    mac_len: 0,
    iv_len: 4,
    ka: ecdhe_rsaka,
    flags: SUITE_ECDHE | SUITE_TLS12 | SUITE_SHA384,
    cipher: nil,
    mac: nil,
    aead: aead_aesgcm,
}, &CipherSuite_inner {
    id: TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384,
    key_len: 32,
    mac_len: 0,
    iv_len: 4,
    ka: ecdhe_ecdsaka,
    flags: SUITE_ECDHE | SUITE_EC_SIGN | SUITE_TLS12 | SUITE_SHA384,
    cipher: nil,
    mac: nil,
    aead: aead_aesgcm,
}, &CipherSuite_inner {
    id: TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256,
    key_len: 16,
    mac_len: 32,
    iv_len: 16,
    ka: ecdhe_rsaka,
    flags: SUITE_ECDHE | SUITE_TLS12,
    cipher: cipher_aes,
    mac: mac_sha256,
    aead: nil,
}, &CipherSuite_inner {
    id: TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA,
    key_len: 16,
    mac_len: 20,
    iv_len: 16,
    ka: ecdhe_rsaka,
    flags: SUITE_ECDHE,
    cipher: cipher_aes,
    mac: mac_sha1,
    aead: nil,
}, &CipherSuite_inner {
    id: TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256,
    key_len: 16,
    mac_len: 32,
    iv_len: 16,
    ka: ecdhe_ecdsaka,
    flags: SUITE_ECDHE | SUITE_EC_SIGN | SUITE_TLS12,
    cipher: cipher_aes,
    mac: mac_sha256,
    aead: nil,
}, &CipherSuite_inner {
    id: TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA,
    key_len: 16,
    mac_len: 20,
    iv_len: 16,
    ka: ecdhe_ecdsaka,
    flags: SUITE_ECDHE | SUITE_EC_SIGN,
    cipher: cipher_aes,
    mac: mac_sha1,
    aead: nil,
}, &CipherSuite_inner {
    id: TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA,
    key_len: 32,
    mac_len: 20,
    iv_len: 16,
    ka: ecdhe_rsaka,
    flags: SUITE_ECDHE,
    cipher: cipher_aes,
    mac: mac_sha1,
    aead: nil,
}, &CipherSuite_inner {
    id: TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA,
    key_len: 32,
    mac_len: 20,
    iv_len: 16,
    ka: ecdhe_ecdsaka,
    flags: SUITE_ECDHE | SUITE_EC_SIGN,
    cipher: cipher_aes,
    mac: mac_sha1,
    aead: nil,
}, &CipherSuite_inner {
    id: TLS_RSA_WITH_AES_128_GCM_SHA256,
    key_len: 16,
    mac_len: 0,
    iv_len: 4,
    ka: rsa_ka,
    flags: SUITE_TLS12,
    cipher: nil,
    mac: nil,
    aead: aead_aesgcm,
}, &CipherSuite_inner {
    id: TLS_RSA_WITH_AES_256_GCM_SHA384,
    key_len: 32,
    mac_len: 0,
    iv_len: 4,
    ka: rsa_ka,
    flags: SUITE_TLS12 | SUITE_SHA384,
    cipher: nil,
    mac: nil,
    aead: aead_aesgcm,
}, &CipherSuite_inner {
    id: TLS_RSA_WITH_AES_128_CBC_SHA256,
    key_len: 16,
    mac_len: 32,
    iv_len: 16,
    ka: rsa_ka,
    flags: SUITE_TLS12,
    cipher: cipher_aes,
    mac: mac_sha256,
    aead: nil,
}, &CipherSuite_inner {
    id: TLS_RSA_WITH_AES_128_CBC_SHA,
    key_len: 16,
    mac_len: 20,
    iv_len: 16,
    ka: rsa_ka,
    flags: 0,
    cipher: cipher_aes,
    mac: mac_sha1,
    aead: nil,
}, &CipherSuite_inner {
    id: TLS_RSA_WITH_AES_256_CBC_SHA,
    key_len: 32,
    mac_len: 20,
    iv_len: 16,
    ka: rsa_ka,
    flags: 0,
    cipher: cipher_aes,
    mac: mac_sha1,
    aead: nil,
}, &CipherSuite_inner {
    id: TLS_ECDHE_RSA_WITH_3_DES_EDE_CBC_SHA,
    key_len: 24,
    mac_len: 20,
    iv_len: 8,
    ka: ecdhe_rsaka,
    flags: SUITE_ECDHE,
    cipher: cipher3_des,
    mac: mac_sha1,
    aead: nil,
}, &CipherSuite_inner {
    id: TLS_RSA_WITH_3_DES_EDE_CBC_SHA,
    key_len: 24,
    mac_len: 20,
    iv_len: 8,
    ka: rsa_ka,
    flags: 0,
    cipher: cipher3_des,
    mac: mac_sha1,
    aead: nil,
}, &CipherSuite_inner {
    id: TLS_RSA_WITH_RC4_128_SHA,
    key_len: 16,
    mac_len: 20,
    iv_len: 0,
    ka: rsa_ka,
    flags: 0,
    cipher: cipher_rc4,
    mac: mac_sha1,
    aead: nil,
}, &CipherSuite_inner {
    id: TLS_ECDHE_RSA_WITH_RC4_128_SHA,
    key_len: 16,
    mac_len: 20,
    iv_len: 0,
    ka: ecdhe_rsaka,
    flags: SUITE_ECDHE,
    cipher: cipher_rc4,
    mac: mac_sha1,
    aead: nil,
}, &CipherSuite_inner {
    id: TLS_ECDHE_ECDSA_WITH_RC4_128_SHA,
    key_len: 16,
    mac_len: 20,
    iv_len: 0,
    ka: ecdhe_ecdsaka,
    flags: SUITE_ECDHE | SUITE_EC_SIGN,
    cipher: cipher_rc4,
    mac: mac_sha1,
    aead: nil,
}]

//go:linkname select_cipher_suite crypto/tls.selectCipherSuite
// select_cipher_suite returns the first TLS 1.0–1.2 cipher suite from ids which
// is also in supportedIDs and passes the ok filter.
function select_cipher_suite(ids: [uint16], supported_i_ds: [uint16], ok: (&CipherSuite_inner) -> boolean) -> &CipherSuite_inner {
    for id in ids {
        let candidate = cipher_suite_by_id(id)
        if candidate == nil or not ok(candidate) {
            continue
        }
        for supp_id in supported_i_ds {
            if id == supp_id {
                return candidate
            }
        }
    }
    return nil
}

// A cipherSuiteTLS13 defines only the pair of the AEAD algorithm and hash
// algorithm to be used with HKDF. See RFC 8446, Appendix B.4.
struct CipherSuiteTLS13 {
    id: uint16,
    key_len: integer,
    aead: ([byte], [byte]) -> Aead,
    hash: crypto::Hash,
}

// cipher_suites_tls13 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/quic-go/quic-go
// - github.com/sagernet/quic-go
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname cipher_suites_tls13 crypto/tls.cipherSuitesTLS13
let cipher_suites_tls13: [&CipherSuiteTLS13] = [&CipherSuiteTLS13 { id: TLS_AES_128_GCM_SHA256, key_len: 16, aead: aead_aesgcmtls13, hash: crypto::SHA256 }, &CipherSuiteTLS13 { id: TLS_CHACHA20_POLY1305_SHA256, key_len: 32, aead: aead_cha_cha20_poly1305, hash: crypto::SHA256 }, &CipherSuiteTLS13 { id: TLS_AES_256_GCM_SHA384, key_len: 32, aead: aead_aesgcmtls13, hash: crypto::SHA384 }]

//go:linkname cipher_suites_preference_order crypto/tls.cipherSuitesPreferenceOrder
// cipher_suites_preference_order is the order in which we'll select (on the
// server) or advertise (on the client) TLS 1.0–1.2 cipher suites.
// Cipher suites are filtered but not reordered based on the application and
// peer's preferences, meaning we'll never select a suite lower in this list if
// any higher one is available. This makes it more defensible to keep weaker
// cipher suites enabled, especially on the server side where we get the last
// word, since there are no known downgrade attacks on cipher suites selection.
// The list is sorted by applying the following priority rules, stopping at the
// first (most important) applicable one:
// - Anything else comes before RC4
// RC4 has practically exploitable biases. See https://www.rc4nomore.com.
// - Anything else comes before CBC_SHA256
// SHA-256 variants of the CBC ciphersuites don't implement any Lucky13
// countermeasures. See https://www.isg.rhul.ac.uk/tls/Lucky13.html and
// https://www.imperialviolet.org/2013/02/04/luckythirteen.html.
// - Anything else comes before 3DES
// 3DES has 64-bit blocks, which makes it fundamentally susceptible to
// birthday attacks. See https://sweet32.info.
// - ECDHE comes before anything else
// Once we got the broken stuff out of the way, the most important
// property a cipher suite can have is forward secrecy. We don't
// implement FFDHE, so that means ECDHE.
// - AEADs come before CBC ciphers
// Even with Lucky13 countermeasures, MAC-then-Encrypt CBC cipher suites
// are fundamentally fragile, and suffered from an endless sequence of
// padding oracle attacks. See https://eprint.iacr.org/2015/1129,
// https://www.imperialviolet.org/2014/12/08/poodleagain.html, and
// https://blog.cloudflare.com/yet-another-padding-oracle-in-openssl-cbc-ciphersuites/.
// - AES comes before ChaCha20
// When AES hardware is available, AES-128-GCM and AES-256-GCM are faster
// than ChaCha20Poly1305.
// When AES hardware is not available, AES-128-GCM is one or more of: much
// slower, way more complex, and less safe (because not constant time)
// than ChaCha20Poly1305.
// We use this list if we think both peers have AES hardware, and
// cipherSuitesPreferenceOrderNoAES otherwise.
// - AES-128 comes before AES-256
// The only potential advantages of AES-256 are better multi-target
// margins, and hypothetical post-quantum properties. Neither apply to
// TLS, and AES-256 is slower due to its four extra rounds (which don't
// contribute to the advantages above).
// - ECDSA comes before RSA
// The relative order of ECDSA and RSA cipher suites doesn't matter,
// as they depend on the certificate. Pick one to get a stable order.
let cipher_suites_preference_order: [uint16] = [
    TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256, TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
    TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384, TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,
    TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256, TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
    TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA, TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA,
    TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA, TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA,
    TLS_RSA_WITH_AES_128_GCM_SHA256, TLS_RSA_WITH_AES_256_GCM_SHA384,
    TLS_RSA_WITH_AES_128_CBC_SHA, TLS_RSA_WITH_AES_256_CBC_SHA,
    TLS_ECDHE_RSA_WITH_3_DES_EDE_CBC_SHA, TLS_RSA_WITH_3_DES_EDE_CBC_SHA,
    TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256, TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256,
    TLS_RSA_WITH_AES_128_CBC_SHA256, TLS_ECDHE_ECDSA_WITH_RC4_128_SHA,
    TLS_ECDHE_RSA_WITH_RC4_128_SHA, TLS_RSA_WITH_RC4_128_SHA
]

//go:linkname cipher_suites_preference_order_no_aes crypto/tls.cipherSuitesPreferenceOrderNoAES
let cipher_suites_preference_order_no_aes: [uint16] = [
    TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256, TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256,
    TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256, TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256,
    TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384, TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384,
    TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA, TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA,
    TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA, TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA,
    TLS_RSA_WITH_AES_128_GCM_SHA256, TLS_RSA_WITH_AES_256_GCM_SHA384,
    TLS_RSA_WITH_AES_128_CBC_SHA, TLS_RSA_WITH_AES_256_CBC_SHA,
    TLS_ECDHE_RSA_WITH_3_DES_EDE_CBC_SHA, TLS_RSA_WITH_3_DES_EDE_CBC_SHA,
    TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256, TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256,
    TLS_RSA_WITH_AES_128_CBC_SHA256, TLS_ECDHE_ECDSA_WITH_RC4_128_SHA,
    TLS_ECDHE_RSA_WITH_RC4_128_SHA, TLS_RSA_WITH_RC4_128_SHA
]

//go:linkname disabled_cipher_suites crypto/tls.disabledCipherSuites
// disabled_cipher_suites are not used unless explicitly listed in Config.CipherSuites.
let disabled_cipher_suites = {
    TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256: true,
    TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256: true,
    TLS_RSA_WITH_AES_128_CBC_SHA256: true,
    TLS_ECDHE_ECDSA_WITH_RC4_128_SHA: true,
    TLS_ECDHE_RSA_WITH_RC4_128_SHA: true,
    TLS_RSA_WITH_RC4_128_SHA: true,
    TLS_RSA_WITH_3_DES_EDE_CBC_SHA: true,
    TLS_RSA_WITH_AES_128_CBC_SHA: true,
    TLS_RSA_WITH_AES_256_CBC_SHA: true,
    TLS_RSA_WITH_AES_128_GCM_SHA256: true,
    TLS_RSA_WITH_AES_256_GCM_SHA384: true,
    TLS_ECDHE_RSA_WITH_3_DES_EDE_CBC_SHA: true,
}

//go:linkname has_gcm_asm_amd64 crypto/tls.hasGCMAsmAMD64
// Keep in sync with crypto/internal/fips140/aes/gcm.supportsAESGCM.
let has_gcm_asm_amd64 = cpu::x86.has_aes and cpu::x86.has_pclmulqdq and cpu::x86.has_sse41 and cpu::x86.has_ssse3

//go:linkname has_gcm_asm_arm64 crypto/tls.hasGCMAsmARM64
let has_gcm_asm_arm64 = cpu::arm64.has_aes and cpu::arm64.has_pmull

//go:linkname has_gcm_asm_s390_x crypto/tls.hasGCMAsmS390X
let has_gcm_asm_s390_x = cpu::s390_x.has_aes and cpu::s390_x.has_aesctr and cpu::s390_x.has_ghash

//go:linkname has_gcm_asm_ppc64 crypto/tls.hasGCMAsmPPC64
let has_gcm_asm_ppc64 = runtime::GOARCH == "ppc64" or runtime::GOARCH == "ppc64le"

//go:linkname has_aesgcm_hardware_support crypto/tls.hasAESGCMHardwareSupport
let has_aesgcm_hardware_support = has_gcm_asm_amd64 or has_gcm_asm_arm64 or has_gcm_asm_s390_x or has_gcm_asm_ppc64

//go:linkname aesgcm_ciphers crypto/tls.aesgcmCiphers
let aesgcm_ciphers = {
    TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256: true,
    TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384: true,
    TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256: true,
    TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384: true,
    TLS_AES_128_GCM_SHA256: true,
    TLS_AES_256_GCM_SHA384: true,
}

//go:linkname is_aesgcm_preferred crypto/tls.isAESGCMPreferred
// is_aesgcm_preferred returns whether we have hardware support for AES-GCM, and the
// first known cipher in the peer's preference list is an AES-GCM cipher,
// implying the peer also has hardware support for it.
function is_aesgcm_preferred(ciphers: [uint16]) -> boolean {
    if not has_aesgcm_hardware_support {
        return false
    }
    for c_id in ciphers {
        {
            let c = cipher_suite_by_id(c_id)
            if c != nil {
                return aesgcm_ciphers[c_id]
            }
        }
        {
            let c = cipher_suite_tls13_by_id(c_id)
            if c != nil {
                return aesgcm_ciphers[c_id]
            }
        }
    }
    return false
}

//go:linkname cipher_rc4 crypto/tls.cipherRC4
function cipher_rc4(key: [byte], iv: [byte], is_read: boolean) -> any {
    let (cipher, _) = rc4::new_cipher(key)
    return cipher
}

//go:linkname cipher3_des crypto/tls.cipher3DES
function cipher3_des(key: [byte], iv: [byte], is_read: boolean) -> any {
    let (block, _) = des::new_triple_des_cipher(key)
    if is_read {
        return cipher::new_cbc_decrypter(block, iv)
    }
    return cipher::new_cbc_encrypter(block, iv)
}

//go:linkname cipher_aes crypto/tls.cipherAES
function cipher_aes(key: [byte], iv: [byte], is_read: boolean) -> any {
    let (block, _) = aes::new_cipher(key)
    if is_read {
        return cipher::new_cbc_decrypter(block, iv)
    }
    return cipher::new_cbc_encrypter(block, iv)
}

//go:linkname mac_sha1 crypto/tls.macSHA1
// mac_sha1 returns a SHA-1 based constant time MAC.
function mac_sha1(key: [byte]) -> hash::Hash {
    let mutable h = sha1::new
    if not boring::ENABLED {
        h = new_constant_time_hash(h)
    }
    return hmac::new(h, key)
}

//go:linkname mac_sha256 crypto/tls.macSHA256
// mac_sha256 returns a SHA-256 based MAC. This is only supported in TLS 1.2 and
// is currently only used in disabled-by-default cipher suites.
function mac_sha256(key: [byte]) -> hash::Hash {
    return hmac::new(sha256::new, key)
}

interface Aead extends cipher::AEAD {
    private function explicit_nonce_len() -> integer
}

const AEAD_NONCE_LENGTH = 12

const NONCE_PREFIX_LENGTH = 4

// PrefixNonceAEAD wraps an AEAD and prefixes a fixed portion of the nonce to
// each call.
struct PrefixNonceAEAD {
    nonce: [byte; AEAD_NONCE_LENGTH],
    aead: cipher::AEAD,
}

export function (f: &PrefixNonceAEAD).nonce_size() -> integer {
    return AEAD_NONCE_LENGTH - NONCE_PREFIX_LENGTH
}

export function (f: &PrefixNonceAEAD).overhead() -> integer {
    return f.aead.overhead()
}

function (mutable f: &PrefixNonceAEAD).explicit_nonce_len() -> integer {
    return f.nonce_size()
}

export function (f: &PrefixNonceAEAD).seal(out: [byte], nonce: [byte], plaintext: [byte], additional_data: [byte]) -> [byte] {
    f.nonce[4..].copy_from(nonce)
    return f.aead.seal(out, f.nonce[..], plaintext, additional_data)
}

export function (f: &PrefixNonceAEAD).open(out: [byte], nonce: [byte], ciphertext: [byte], additional_data: [byte]) -> ([byte], Error) {
    f.nonce[4..].copy_from(nonce)
    return f.aead.open(out, f.nonce[..], ciphertext, additional_data)
}

// XorNonceAEAD wraps an AEAD by XORing in a fixed pattern to the nonce
// before each call.
struct XorNonceAEAD {
    nonce_mask: [byte; AEAD_NONCE_LENGTH],
    aead: cipher::AEAD,
}

export function (f: &XorNonceAEAD).nonce_size() -> integer {
    return 8
}

export function (f: &XorNonceAEAD).overhead() -> integer {
    return f.aead.overhead()
}

function (f: &XorNonceAEAD).explicit_nonce_len() -> integer {
    return 0
}

export function (mutable f: &XorNonceAEAD).seal(out: [byte], nonce: [byte], plaintext: [byte], additional_data: [byte]) -> [byte] {
    for (i, b) in nonce {
        f.nonce_mask[4 + i] ^= b
    }
    let result = f.aead.seal(out, f.nonce_mask[..], plaintext, additional_data)
    for (i, b) in nonce {
        f.nonce_mask[4 + i] ^= b
    }
    return result
}

export function (mutable f: &XorNonceAEAD).open(out: [byte], nonce: [byte], ciphertext: [byte], additional_data: [byte]) -> ([byte], Error) {
    for (i, b) in nonce {
        f.nonce_mask[4 + i] ^= b
    }
    let (result, err) = f.aead.open(out, f.nonce_mask[..], ciphertext, additional_data)
    for (i, b) in nonce {
        f.nonce_mask[4 + i] ^= b
    }
    return (result, err)
}

//go:linkname aead_aesgcm crypto/tls.aeadAESGCM
function aead_aesgcm(key: [byte], nonce_prefix: [byte]) -> Aead {
    if nonce_prefix.length() != NONCE_PREFIX_LENGTH {
        panic("tls: internal error: wrong nonce length")
    }
    let (aes, mutable err) = aes::new_cipher(key)
    if err != nil {
        panic(err)
    }
    let mutable aead: cipher::AEAD = nil
    if boring::ENABLED {
        (aead, err) = boring::new_gcmtls(aes)
    } else {
        boring::unreachable()
        (aead, err) = gcm::new_gcm_for_tls12(assert_as<&fipsaes::Block>(aes))
    }
    if err != nil {
        panic(err)
    }
    let ret = &PrefixNonceAEAD { aead: aead }
    ret.nonce[..].copy_from(nonce_prefix)
    return ret
}

// aead_aesgcmtls13 should be an internal detail,
// but widely used packages access it using linkname.
// Notable members of the hall of shame include:
// - github.com/xtls/xray-core
// - github.com/v2fly/v2ray-core
// Do not remove or change the type signature.
// See go.dev/issue/67401.
//go:linkname aead_aesgcmtls13 crypto/tls.aeadAESGCMTLS13
function aead_aesgcmtls13(key: [byte], nonce_mask: [byte]) -> Aead {
    if nonce_mask.length() != AEAD_NONCE_LENGTH {
        panic("tls: internal error: wrong nonce length")
    }
    let (aes, mutable err) = aes::new_cipher(key)
    if err != nil {
        panic(err)
    }
    let mutable aead: cipher::AEAD = nil
    if boring::ENABLED {
        (aead, err) = boring::new_gcmtls13(aes)
    } else {
        boring::unreachable()
        (aead, err) = gcm::new_gcm_for_tls13(assert_as<&fipsaes::Block>(aes))
    }
    if err != nil {
        panic(err)
    }
    let ret = &XorNonceAEAD { aead: aead }
    ret.nonce_mask[..].copy_from(nonce_mask)
    return ret
}

//go:linkname aead_cha_cha20_poly1305 crypto/tls.aeadChaCha20Poly1305
function aead_cha_cha20_poly1305(key: [byte], nonce_mask: [byte]) -> Aead {
    if nonce_mask.length() != AEAD_NONCE_LENGTH {
        panic("tls: internal error: wrong nonce length")
    }
    let (aead, err) = chacha20poly1305::new(key)
    if err != nil {
        panic(err)
    }
    let ret = &XorNonceAEAD { aead: aead }
    ret.nonce_mask[..].copy_from(nonce_mask)
    return ret
}

interface ConstantTimeHash extends hash::Hash {
    function constant_time_sum(b: [byte]) -> [byte]
}

// CthWrapper wraps any hash.Hash that implements ConstantTimeSum, and replaces
// with that all calls to Sum. It's used to obtain a ConstantTimeSum-based HMAC.
struct CthWrapper {
    h: ConstantTimeHash,
}

export function (c: &CthWrapper).size() -> integer {
    return c.h.size()
}

export function (c: &CthWrapper).block_size() -> integer {
    return c.h.block_size()
}

export function (c: &CthWrapper).reset() {
    c.h.reset()
}

export function (c: &CthWrapper).write(p: [byte]) -> (integer, Error) {
    return c.h.write(p)
}

export function (c: &CthWrapper).sum(b: [byte]) -> [byte] {
    return c.h.constant_time_sum(b)
}

//go:linkname new_constant_time_hash crypto/tls.newConstantTimeHash
function new_constant_time_hash(h: () -> hash::Hash) -> () -> hash::Hash {
    boring::unreachable()
    return function() -> hash::Hash {
        return &CthWrapper { h: assert_as<ConstantTimeHash>(h()) }
    }
}

//go:linkname tls10_mac crypto/tls.tls10MAC
// tls10_mac implements the TLS 1.0 MAC function. RFC 2246, Section 6.2.3.
function tls10_mac(h: hash::Hash, out: [byte], seq: [byte], header: [byte], data: [byte], extra: [byte]) -> [byte] {
    h.reset()
    h.write(seq)
    h.write(header)
    h.write(data)
    let res = h.sum(out)
    if extra != nil {
        h.write(extra)
    }
    return res
}

//go:linkname rsa_ka crypto/tls.rsaKA
function rsa_ka(version: uint16) -> KeyAgreement {
    return RsaKeyAgreement {}
}

//go:linkname ecdhe_ecdsaka crypto/tls.ecdheECDSAKA
function ecdhe_ecdsaka(version: uint16) -> KeyAgreement {
    return &EcdheKeyAgreement { is_rsa: false, version: version }
}

//go:linkname ecdhe_rsaka crypto/tls.ecdheRSAKA
function ecdhe_rsaka(version: uint16) -> KeyAgreement {
    return &EcdheKeyAgreement { is_rsa: true, version: version }
}

//go:linkname mutual_cipher_suite crypto/tls.mutualCipherSuite
// mutual_cipher_suite returns a cipherSuite given a list of supported
// ciphersuites and the id requested by the peer.
function mutual_cipher_suite(have: [uint16], want: uint16) -> &CipherSuite_inner {
    for id in have {
        if id == want {
            return cipher_suite_by_id(id)
        }
    }
    return nil
}

//go:linkname cipher_suite_by_id crypto/tls.cipherSuiteByID
function cipher_suite_by_id(id: uint16) -> &CipherSuite_inner {
    for cipher_suite in cipher_suites_inner {
        if cipher_suite.id == id {
            return cipher_suite
        }
    }
    return nil
}

//go:linkname mutual_cipher_suite_tls13 crypto/tls.mutualCipherSuiteTLS13
function mutual_cipher_suite_tls13(have: [uint16], want: uint16) -> &CipherSuiteTLS13 {
    for id in have {
        if id == want {
            return cipher_suite_tls13_by_id(id)
        }
    }
    return nil
}

//go:linkname cipher_suite_tls13_by_id crypto/tls.cipherSuiteTLS13ByID
function cipher_suite_tls13_by_id(id: uint16) -> &CipherSuiteTLS13 {
    for cipher_suite in cipher_suites_tls13 {
        if cipher_suite.id == id {
            return cipher_suite
        }
    }
    return nil
}

// TLS 1.0 - 1.2 cipher suites.
export const TLS_RSA_WITH_RC4_128_SHA: uint16 = 0x0005

export const TLS_RSA_WITH_3_DES_EDE_CBC_SHA: uint16 = 0x000a

export const TLS_RSA_WITH_AES_128_CBC_SHA: uint16 = 0x002f

export const TLS_RSA_WITH_AES_256_CBC_SHA: uint16 = 0x0035

export const TLS_RSA_WITH_AES_128_CBC_SHA256: uint16 = 0x003c

export const TLS_RSA_WITH_AES_128_GCM_SHA256: uint16 = 0x009c

export const TLS_RSA_WITH_AES_256_GCM_SHA384: uint16 = 0x009d

export const TLS_ECDHE_ECDSA_WITH_RC4_128_SHA: uint16 = 0xc007

export const TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA: uint16 = 0xc009

export const TLS_ECDHE_ECDSA_WITH_AES_256_CBC_SHA: uint16 = 0xc00a

export const TLS_ECDHE_RSA_WITH_RC4_128_SHA: uint16 = 0xc011

export const TLS_ECDHE_RSA_WITH_3_DES_EDE_CBC_SHA: uint16 = 0xc012

export const TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA: uint16 = 0xc013

export const TLS_ECDHE_RSA_WITH_AES_256_CBC_SHA: uint16 = 0xc014

export const TLS_ECDHE_ECDSA_WITH_AES_128_CBC_SHA256: uint16 = 0xc023

export const TLS_ECDHE_RSA_WITH_AES_128_CBC_SHA256: uint16 = 0xc027

export const TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256: uint16 = 0xc02f

export const TLS_ECDHE_ECDSA_WITH_AES_128_GCM_SHA256: uint16 = 0xc02b

export const TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384: uint16 = 0xc030

export const TLS_ECDHE_ECDSA_WITH_AES_256_GCM_SHA384: uint16 = 0xc02c

export const TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256: uint16 = 0xcca8

export const TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256: uint16 = 0xcca9

// TLS 1.3 cipher suites.
export const TLS_AES_128_GCM_SHA256: uint16 = 0x1301

export const TLS_AES_256_GCM_SHA384: uint16 = 0x1302

export const TLS_CHACHA20_POLY1305_SHA256: uint16 = 0x1303

// TLS_FALLBACK_SCSV isn't a standard cipher suite but an indicator
// that the client is doing version fallback. See RFC 7507.
export const TLS_FALLBACK_SCSV: uint16 = 0x5600

// Legacy names for the corresponding cipher suites with the correct _SHA256
// suffix, retained for backward compatibility.
export const TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305 = TLS_ECDHE_RSA_WITH_CHACHA20_POLY1305_SHA256

export const TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305 = TLS_ECDHE_ECDSA_WITH_CHACHA20_POLY1305_SHA256
