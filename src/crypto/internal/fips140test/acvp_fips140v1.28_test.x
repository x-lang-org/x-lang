// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !fips140v1.0 && !fips140v1.26

// Translated from go1.27.5 src/crypto/internal/fips140test/acvp_fips140v1.28_test.go
module fipstest

import crypto.internal.fips140.bigmod
import crypto.internal.fips140.rsa
import crypto.internal.fips140.sha256
import crypto.internal.fips140.sha3
import crypto.internal.fips140.sha512
import crypto.rand
import embed as _
import encoding.binary
import errors
import fmt
import hash
import math.big

//go:embed acvp_capabilities_fips140v1.28.json
let mutable capabilities_json: [byte] = nil

let test_config_file = "acvp_test_fips140v1.28.config.json"

function init() {
    commands["RSA/keyGen/crt"] = cmd_rsa_key_gen_crt_aft()
    commands["RSA/sigGen/SHA2-224/pkcs1v1.5"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha256::new224()
    }, "SHA-224", false)
    commands["RSA/sigGen/SHA2-256/pkcs1v1.5"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha256::new()
    }, "SHA-256", false)
    commands["RSA/sigGen/SHA2-384/pkcs1v1.5"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha512::new384()
    }, "SHA-384", false)
    commands["RSA/sigGen/SHA2-512/pkcs1v1.5"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha512::new()
    }, "SHA-512", false)
    commands["RSA/sigGen/SHA2-512/224/pkcs1v1.5"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha512::new512_224()
    }, "SHA-512/224", false)
    commands["RSA/sigGen/SHA2-512/256/pkcs1v1.5"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha512::new512_256()
    }, "SHA-512/256", false)
    commands["RSA/sigGen/SHA3-224/pkcs1v1.5"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha3::new224()
    }, "SHA3-224", false)
    commands["RSA/sigGen/SHA3-256/pkcs1v1.5"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha3::new256()
    }, "SHA3-256", false)
    commands["RSA/sigGen/SHA3-384/pkcs1v1.5"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha3::new384()
    }, "SHA3-384", false)
    commands["RSA/sigGen/SHA3-512/pkcs1v1.5"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha3::new512()
    }, "SHA3-512", false)
    commands["RSA/sigGen/SHA2-512/224/pss"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha512::new512_224()
    }, "SHA-512/224", true)
    commands["RSA/sigGen/SHA2-512/256/pss"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha512::new512_256()
    }, "SHA-512/256", true)
    commands["RSA/sigGen/SHA3-224/pss"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha3::new224()
    }, "SHA3-224", true)
    commands["RSA/sigGen/SHA3-256/pss"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha3::new256()
    }, "SHA3-256", true)
    commands["RSA/sigGen/SHA3-384/pss"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha3::new384()
    }, "SHA3-384", true)
    commands["RSA/sigGen/SHA3-512/pss"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha3::new512()
    }, "SHA3-512", true)
    commands["RSA/sigGen/SHA2-224/pss"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha256::new224()
    }, "SHA-224", true)
    commands["RSA/sigGen/SHA2-256/pss"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha256::new()
    }, "SHA-256", true)
    commands["RSA/sigGen/SHA2-384/pss"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha512::new384()
    }, "SHA-384", true)
    commands["RSA/sigGen/SHA2-512/pss"] = cmd_rsa_sig_gen_salt_len_aft(function() -> hash::Hash {
        return sha512::new()
    }, "SHA-512", true)
    commands["RSA/sigVer/SHA2-224/pkcs1v1.5"] = cmd_rsa_sig_ver_rand_exp_aft(function() -> hash::Hash {
        return sha256::new224()
    }, "SHA-224", false)
    commands["RSA/sigVer/SHA2-256/pkcs1v1.5"] = cmd_rsa_sig_ver_rand_exp_aft(function() -> hash::Hash {
        return sha256::new()
    }, "SHA-256", false)
    commands["RSA/sigVer/SHA2-384/pkcs1v1.5"] = cmd_rsa_sig_ver_rand_exp_aft(function() -> hash::Hash {
        return sha512::new384()
    }, "SHA-384", false)
    commands["RSA/sigVer/SHA2-512/pkcs1v1.5"] = cmd_rsa_sig_ver_rand_exp_aft(function() -> hash::Hash {
        return sha512::new()
    }, "SHA-512", false)
    commands["RSA/sigVer/SHA2-512/224/pkcs1v1.5"] = cmd_rsa_sig_ver_rand_exp_aft(function() -> hash::Hash {
        return sha512::new512_224()
    }, "SHA-512/224", false)
    commands["RSA/sigVer/SHA2-512/256/pkcs1v1.5"] = cmd_rsa_sig_ver_rand_exp_aft(function() -> hash::Hash {
        return sha512::new512_256()
    }, "SHA-512/256", false)
    commands["RSA/sigVer/SHA2-224/pss"] = cmd_rsa_sig_ver_rand_exp_aft(function() -> hash::Hash {
        return sha256::new224()
    }, "SHA-224", true)
    commands["RSA/sigVer/SHA2-256/pss"] = cmd_rsa_sig_ver_rand_exp_aft(function() -> hash::Hash {
        return sha256::new()
    }, "SHA-256", true)
    commands["RSA/sigVer/SHA2-384/pss"] = cmd_rsa_sig_ver_rand_exp_aft(function() -> hash::Hash {
        return sha512::new384()
    }, "SHA-384", true)
    commands["RSA/sigVer/SHA2-512/pss"] = cmd_rsa_sig_ver_rand_exp_aft(function() -> hash::Hash {
        return sha512::new()
    }, "SHA-512", true)
    commands["RSA/sigVer/SHA2-512/224/pss"] = cmd_rsa_sig_ver_rand_exp_aft(function() -> hash::Hash {
        return sha512::new512_224()
    }, "SHA-512/224", true)
    commands["RSA/sigVer/SHA2-512/256/pss"] = cmd_rsa_sig_ver_rand_exp_aft(function() -> hash::Hash {
        return sha512::new512_256()
    }, "SHA-512/256", true)
    commands["KTS-IFC/SHA2-224/responder/crt"] = cmd_kts_ifc_responder_rand_exp_crt_aft(function() -> hash::Hash {
        return sha256::new224()
    })
    commands["KTS-IFC/SHA2-256/responder/crt"] = cmd_kts_ifc_responder_rand_exp_crt_aft(function() -> hash::Hash {
        return sha256::new()
    })
    commands["KTS-IFC/SHA2-384/responder/crt"] = cmd_kts_ifc_responder_rand_exp_crt_aft(function() -> hash::Hash {
        return sha512::new384()
    })
    commands["KTS-IFC/SHA2-512/responder/crt"] = cmd_kts_ifc_responder_rand_exp_crt_aft(function() -> hash::Hash {
        return sha512::new()
    })
    commands["KTS-IFC/SHA2-512/224/responder/crt"] = cmd_kts_ifc_responder_rand_exp_crt_aft(function() -> hash::Hash {
        return sha512::new512_224()
    })
    commands["KTS-IFC/SHA2-512/256/responder/crt"] = cmd_kts_ifc_responder_rand_exp_crt_aft(function() -> hash::Hash {
        return sha512::new512_256()
    })
    commands["KTS-IFC/SHA3-224/responder/crt"] = cmd_kts_ifc_responder_rand_exp_crt_aft(function() -> hash::Hash {
        return sha3::new224()
    })
    commands["KTS-IFC/SHA3-256/responder/crt"] = cmd_kts_ifc_responder_rand_exp_crt_aft(function() -> hash::Hash {
        return sha3::new256()
    })
    commands["KTS-IFC/SHA3-384/responder/crt"] = cmd_kts_ifc_responder_rand_exp_crt_aft(function() -> hash::Hash {
        return sha3::new384()
    })
    commands["KTS-IFC/SHA3-512/responder/crt"] = cmd_kts_ifc_responder_rand_exp_crt_aft(function() -> hash::Hash {
        return sha3::new512()
    })
}

function cmd_rsa_key_gen_crt_aft() -> Command {
    return Command { required_args: 1, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let bit_size = binary::little_endian.uint32(args[0])
        let (mutable key, err) = get_rsa_key(bit_size as integer)
        if err != nil {
            return (nil, fmt::errorf("generating RSA key: %w", err))
        }
        let (n, e, d, p, q, d_p, d_q, q_inv) = key.export()
        let e_bytes = ([byte])::with_length(4)
        binary::big_endian.put_uint32(e_bytes, e as uint32)
        return ([e_bytes, p, q, n, d, d_p, d_q, q_inv], nil)
    } }
}

function cmd_rsa_sig_gen_salt_len_aft(hash_func: () -> hash::Hash, hash_name: string, pss: boolean) -> Command {
    return Command { required_args: 3, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let bit_size = binary::little_endian.uint32(args[0])
        let msg = args[1]
        let salt_len = binary::little_endian.uint32(args[2])
        let (mutable key, mutable err) = get_rsa_key(bit_size as integer)
        if err != nil {
            return (nil, fmt::errorf("generating RSA key: %w", err))
        }
        let h = hash_func()
        h.write(msg)
        let digest = h.sum(nil)
        let mutable sig: [byte] = nil
        if not pss {
            (sig, err) = rsa::sign_pkcs1v15(key, hash_name, digest)
            if err != nil {
                return (nil, fmt::errorf("signing RSA message: %w", err))
            }
        } else {
            (sig, err) = rsa::sign_pss(rand::reader, key, hash_func(), digest, salt_len as integer)
            if err != nil {
                return (nil, fmt::errorf("signing RSA message: %w", err))
            }
        }
        let (n, e, _, _, _, _, _, _) = key.export()
        let e_bytes = ([byte])::with_length(4)
        binary::big_endian.put_uint32(e_bytes, e as uint32)
        return ([n, e_bytes, sig], nil)
    } }
}

function cmd_rsa_sig_ver_rand_exp_aft(hash_func: () -> hash::Hash, hash_name: string, pss: boolean) -> Command {
    return Command { required_args: 4, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let n_bytes = args[0]
        let e_bytes = args[1]
        let msg = args[2]
        let sig = args[3]
        let (n, mutable err) = bigmod::new_modulus(n_bytes)
        if err != nil {
            return (nil, fmt::errorf("invalid RSA modulus: %w", err))
        }
        let h = hash_func()
        h.write(msg)
        let digest = h.sum(nil)
        if e_bytes.length() < 32 / 8 or (e_bytes.length() == 32 / 8 and e_bytes[0] < 0x80) {
            let padded_e = ([byte])::with_length(4)
            padded_e[4 - e_bytes.length()..].copy_from(e_bytes)
            let e = binary::big_endian.uint32(padded_e) as integer
            let pub = &rsa::PublicKey { n: n, e: e }
            if not pss {
                err = rsa::verify_pkcs1v15(pub, hash_name, digest, sig)
            } else {
                err = rsa::verify_pss(pub, hash_func(), digest, sig)
            }
        } else {
            let pub = &rsa::TestingOnlyLargeExponentPublicKey { n: n, e: e_bytes }
            if not pss {
                err = rsa::testing_only_large_exponent_verify_pkcs1v15(pub, hash_name, digest, sig)
            } else {
                err = rsa::testing_only_large_exponent_verify_pss(pub, hash_func(), digest, sig)
            }
        }
        if err != nil {
            return ([[0]], nil)
        }
        return ([[1]], nil)
    } }
}

function cmd_kts_ifc_responder_rand_exp_crt_aft(h: () -> hash::Hash) -> Command {
    return Command { required_args: 8, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let n_bytes = args[0]
        let e_bytes = args[1]
        let p_bytes = args[2]
        let q_bytes = args[3]
        let dmp1_bytes = args[4]
        let dmq1_bytes = args[5]
        let iqmp_bytes = args[6]
        let c_bytes = args[7]
        let p = (&big::Int {}).set_bytes(p_bytes)
        let q = (&big::Int {}).set_bytes(q_bytes)
        let d_p = (&big::Int {}).set_bytes(dmp1_bytes)
        let d_q = (&big::Int {}).set_bytes(dmq1_bytes)
        let p_minus1 = (&big::Int {}).sub(p, big::new_int(1))
        let q_minus1 = (&big::Int {}).sub(q, big::new_int(1))
        let x = &big::Int {}
        let y = &big::Int {}
        let gcd = (&big::Int {}).gcd(x, y, p_minus1, q_minus1)
        let diff = (&big::Int {}).sub(d_q, d_p)
        if (&big::Int {}).mod(diff, gcd).sign() != 0 {
            return (nil, errors::new("inconsistent CRT parameters"))
        }
        let mutable lcm = (&big::Int {}).mul(p_minus1, q_minus1)
        lcm.div(lcm, gcd)
        let mutable d = (&big::Int {}).mul(x, p_minus1)
        d.mul(d, diff).div(d, gcd)
        d.add(d, d_p).mod(d, lcm)
        let mutable dkm: [byte] = nil
        let err: Error = nil
        if e_bytes.length() < 32 / 8 or (e_bytes.length() == 32 / 8 and e_bytes[0] < 0x80) {
            let padded_e = ([byte])::with_length(4)
            padded_e[4 - e_bytes.length()..].copy_from(e_bytes)
            let e = binary::big_endian.uint32(padded_e) as integer
            let (priv, mutable err) = rsa::new_private_key_with_precomputation(n_bytes, e, d.bytes(), p_bytes, q_bytes, dmp1_bytes, dmq1_bytes, iqmp_bytes)
            if err != nil {
                return (nil, fmt::errorf("failed to create private key: %v", err))
            }
            (dkm, err) = rsa::decrypt_oaep(h(), h(), priv, c_bytes, nil)
        } else {
            let (priv, mutable err) = rsa::testing_only_new_large_exponent_private_key_with_precomputation(n_bytes, e_bytes, d.bytes(), p_bytes, q_bytes, dmp1_bytes, dmq1_bytes, iqmp_bytes)
            if err != nil {
                return (nil, fmt::errorf("failed to create private key: %v", err))
            }
            (dkm, err) = rsa::testing_only_large_exponent_decrypt_oaep(h(), h(), priv, c_bytes, nil)
        }
        if err != nil {
            return (nil, fmt::errorf("OAEP decryption failed: %v", err))
        }
        return ([dkm], nil)
    } }
}
