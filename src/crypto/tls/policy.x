// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/policy.go
module tls

import crypto
import crypto.ecdsa
import crypto.elliptic
import crypto.fips140
import crypto.mldsa
import crypto.rsa
import crypto.x509
import fmt
import internal.godebug

let kex_policy = policy_setting("tlskex", "all")

let auth_policy = policy_setting("tlsauth", "all")

function policy_setting(name: string, default_value: string) -> string {
    {
        let v = godebug::new(name).value()
        when v is {
            "" => {
                return default_value
            }
            "all" | "no256ecc" => {
                return v
            }
            "pq" => {
                if name == "tlsauth" and fips140::version() == "v1.0.0" {
                    panic("crypto/tls: GODEBUG setting tlsauth=pq requires ML-DSA, which is not available in FIPS 140-3 module v1.0.0")
                }
                return v
            }
            _ => {
                panic("crypto/tls: unknown GODEBUG setting " + name + "=" + v)
            }
        }
    }
}

// kex_policy_allows_curve reports whether the tlskex GODEBUG setting allows the
// key exchange c.
function kex_policy_allows_curve(c: CurveID) -> boolean {
    when kex_policy is {
        "all" => {
            return true
        }
        "no256ecc" => {
            when c is {
                CURVE_P384 | CURVE_P521 | X25519_MLKEM768 | SEC_P256R1_MLKEM768 | SEC_P384R1_MLKEM1024 | MLKEM1024 => {
                    return true
                }
            }
            return false
        }
        "pq" => {
            when c is {
                X25519_MLKEM768 | SEC_P256R1_MLKEM768 | SEC_P384R1_MLKEM1024 | MLKEM1024 => {
                    return true
                }
            }
            return false
        }
        _ => {
            panic("tls: internal error: unknown tlskex policy")
        }
    }
}

// kex_policy_allows_kem reports whether the tlskex GODEBUG setting allows the HPKE
// KEM with the given ID to be used for Encrypted Client Hello.
function kex_policy_allows_kem(id: uint16) -> boolean {
    when kex_policy is {
        "all" => {
            return true
        }
        "no256ecc" => {
            when id is {
                0x0011 | 0x0012 | 0x0041 | 0x0042 | 0x0050 | 0x0051 | 0x647a => {
                    return true
                }
            }
            return false
        }
        "pq" => {
            when id is {
                0x0041 | 0x0042 | 0x0050 | 0x0051 | 0x647a => {
                    return true
                }
            }
            return false
        }
        _ => {
            panic("tls: internal error: unknown tlskex policy")
        }
    }
}

// auth_policy_allows_signature_algorithm reports whether the tlsauth GODEBUG
// setting allows the signature algorithm s at the given protocol version.
function auth_policy_allows_signature_algorithm(version: uint16, s: SignatureScheme) -> boolean {
    when auth_policy is {
        "all" => {
            return true
        }
        "no256ecc" => {
            when s is {
                MLDSA44 | MLDSA65 | MLDSA87 | PSS_WITH_SHA256 | PSS_WITH_SHA384 | PSS_WITH_SHA512 | PKCS1_WITH_SHA256 | PKCS1_WITH_SHA384 | PKCS1_WITH_SHA512 | ECDSA_WITH_P384_AND_SHA384 | ECDSA_WITH_P521_AND_SHA512 => {
                    return true
                }
                ECDSA_WITH_P256_AND_SHA256 => {
                    return version < VERSION_TLS13
                }
                PKCS1_WITH_SHA1 | ECDSA_WITH_SHA1 => {
                    return true
                }
            }
            return false
        }
        "pq" => {
            when s is {
                MLDSA44 | MLDSA65 | MLDSA87 => {
                    return true
                }
            }
            return false
        }
        _ => {
            panic("tls: internal error: unknown tlsauth policy")
        }
    }
}

// auth_policy_allows_public_key reports whether the tlsauth GODEBUG setting allows
// certificates with the public key pub.
function auth_policy_allows_public_key(pub: crypto::PublicKey) -> boolean {
    when auth_policy is {
        "all" => {
            return true
        }
        "no256ecc" => {
            when pub is {
                &rsa::PublicKey | &mldsa::PublicKey => {
                    return true
                }
                &ecdsa::PublicKey as pub => {
                    return pub.curve == elliptic::p384() or pub.curve == elliptic::p521()
                }
            }
            return false
        }
        "pq" => {
            let (_, ok) = try_as<&mldsa::PublicKey>(pub)
            return ok
        }
        _ => {
            panic("tls: internal error: unknown tlsauth policy")
        }
    }
}

// PolicyError is the error for something rejected by the tlskex or tlsauth
// GODEBUG setting.
struct PolicyError {
    setting: string,
    value: string,
    msg: string,
    tls13: boolean,
}

export function (e: &PolicyError).error() -> string {
    if e.tls13 {
        return fmt::sprintf("%s (GODEBUG setting %s=%s requires TLS 1.3)", e.msg, e.setting, e.value)
    }
    return fmt::sprintf("%s is not allowed by GODEBUG setting %s=%s", e.msg, e.setting, e.value)
}

// auth_policy_allowed_chains returns the chains in which every certificate has a
// public key allowed by the tlsauth GODEBUG setting. If this results in no
// chains it returns an error.
function auth_policy_allowed_chains(chains: [[&x509::Certificate]]) -> ([[&x509::Certificate]], Error) {
    if auth_policy == "all" {
        return (chains, nil)
    }
    let mutable permitted_chains = ([[&x509::Certificate]])::with_capacity(chains.length())
    label 'chains:
    for chain in chains {
        for cert in chain {
            if not auth_policy_allows_public_key(cert.public_key) {
                continue 'chains
            }
        }
        permitted_chains = permitted_chains.appending(chain)
    }
    if permitted_chains.length() == 0 {
        return (nil, &PolicyError { setting: "tlsauth", value: auth_policy, msg: "tls: certificate chain" })
    }
    return (permitted_chains, nil)
}

// kex_policy_allows_session reports whether the tlskex GODEBUG setting allows
// resuming a session of the given version that was established with the
// key exchange curveID.
// Up to TLS 1.2, resumption reuses the master secret of the original
// connection, so the original key exchange must be allowed. A zero curveID
// is the RSA key exchange, which is allowed.
// In TLS 1.3, resumption runs a new key exchange, subject to tlskex, so
// sessions are always resumed. Two things still rest on the original key
// exchange, through the PSK:
// - Early data. It is protected only by the original key exchange, not
// the fresh key exchange subject to tlskex. We accept this.
// - Authentication. The PSK replaces the certificate, and tickets from
// resumed connections extend the session indefinitely, so breaking the
// original key exchange allows impersonating the peer. We accept this.
// TODO(filippo, nealpatel): Determine what the acceptable tradeoff is here.
function kex_policy_allows_session(version: uint16, curve_id: CurveID) -> boolean {
    if version >= VERSION_TLS13 or curve_id == 0 {
        return true
    }
    return kex_policy_allows_curve(curve_id)
}

// auth_policy_session returns a session with only the verified chains allowed by
// tlsauth, or nil if the session cannot be resumed. Filter before rechecking
// trust so that the chain that is still trusted must also satisfy tlsauth.
function auth_policy_session(s: &SessionState) -> &SessionState {
    if auth_policy == "all" or s.peer_certificates.length() == 0 {
        return s
    }
    if not auth_policy_allows_public_key(s.peer_certificates[0].public_key) {
        return nil
    }
    if s.verified_chains.length() == 0 {
        return s
    }
    let (chains, err) = auth_policy_allowed_chains(s.verified_chains)
    if err != nil {
        return nil
    }
    if chains.length() == s.verified_chains.length() {
        return s
    }
    let mutable filtered = *s
    filtered.verified_chains = chains
    return &filtered
}
