// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140test/acvp_test.go
module fipstest

import bufio
import bytes
import crypto.elliptic
import crypto.internal.cryptotest
import crypto.internal.fips140
import crypto.internal.fips140.aes
import crypto.internal.fips140.aes.gcm
import crypto.internal.fips140.bigmod
import crypto.internal.fips140.drbg
import crypto.internal.fips140.ecdh
import crypto.internal.fips140.ecdsa
import crypto.internal.fips140.ed25519
import crypto.internal.fips140.edwards25519
import crypto.internal.fips140.hkdf
import crypto.internal.fips140.hmac
import crypto.internal.fips140.mlkem
import crypto.internal.fips140.pbkdf2
import crypto.internal.fips140.rsa
import crypto.internal.fips140.sha256
import crypto.internal.fips140.sha3
import crypto.internal.fips140.sha512
import crypto.internal.fips140.ssh
import crypto.internal.fips140.subtle
import crypto.internal.fips140.tls12
import crypto.internal.fips140.tls13
import crypto.internal.impl
import crypto.rand
import embed as _
import encoding.binary
import errors
import fmt
import hash
import internal.testenv
import io
import math.big
import os
import path.filepath
import strings
import testing
import "crypto/internal/entropy/v1.0.0" as entropy

let no_paapai = os::getenv("GONOPAAPAI") == "1"

// Use the capabilities, configuration and commands for the entropy source.
// This is used to test the separate entropy source in crypto/internal/entropy
// since the algorithm name alone can't indicate which to test.
let entropy_testing = os::getenv("GOENTROPYSOURCEACVP") == "1"

export function test_main(mutable m: &testing::M) {
    if no_paapai {
        for p in impl::packages() {
            impl::select(p, "")
        }
    }
    if os::getenv("ACVP_WRAPPER") == "1" {
        wrapper_main()
    } else {
        os::exit(m.run())
    }
}

function wrapper_main() {
    if not fips140::enabled {
        fmt::fprintln(os::stderr, "ACVP wrapper must be run with GODEBUG=fips140=on")
        os::exit(2)
    }
    {
        let err = processing_loop(bufio::new_reader(os::stdin), os::stdout)
        if err != nil {
            fmt::fprintf(os::stderr, "processing error: %v\n", err)
            os::exit(1)
        }
    }
}

struct Request {
    name: string,
    args: [[byte]],
}

type CommandHandler = ([[byte]]) -> ([[byte]], Error)

struct Command {
    required_args: integer,
    handler: CommandHandler,
}

type EcdsaSigType = integer

const ECDSA_SIG_TYPE_NORMAL: EcdsaSigType = 0

const ECDSA_SIG_TYPE_DETERMINISTIC: EcdsaSigType = 1

type AesDirection = integer

const AES_ENCRYPT: AesDirection = 0

const AES_DECRYPT: AesDirection = 1

// Separate capabilities specific to testing the entropy source's SHA2-384 implementation.
// This implementation differs from the FIPS module's SHA2-384 in its supported input sizes.
// Set the GOENTROPYSOURCEACVP environment variable to use these capabilities in place of
// capabilitiesJson
//go:embed acvp_capabilities.entropy.json
let mutable entropy_capabilities_json: [byte] = nil

// commands should reflect what config says we support. E.g. adding a command here will be a NOP
// unless the configuration/acvp_capabilities.json indicates the command's associated algorithm
// is supported.
let mutable commands = {
    "getConfig": cmd_get_config(),
    "SHA2-224": cmd_hash_aft(sha256::new224()),
    "SHA2-224/MCT": cmd_hash_mct(sha256::new224()),
    "SHA2-256": cmd_hash_aft(sha256::new()),
    "SHA2-256/MCT": cmd_hash_mct(sha256::new()),
    "SHA2-384": cmd_hash_aft(sha512::new384()),
    "SHA2-384/MCT": cmd_hash_mct(sha512::new384()),
    "SHA2-512": cmd_hash_aft(sha512::new()),
    "SHA2-512/MCT": cmd_hash_mct(sha512::new()),
    "SHA2-512/224": cmd_hash_aft(sha512::new512_224()),
    "SHA2-512/224/MCT": cmd_hash_mct(sha512::new512_224()),
    "SHA2-512/256": cmd_hash_aft(sha512::new512_256()),
    "SHA2-512/256/MCT": cmd_hash_mct(sha512::new512_256()),
    "SHA3-256": cmd_hash_aft(sha3::new256()),
    "SHA3-256/MCT": cmd_sha3_mct(sha3::new256()),
    "SHA3-224": cmd_hash_aft(sha3::new224()),
    "SHA3-224/MCT": cmd_sha3_mct(sha3::new224()),
    "SHA3-384": cmd_hash_aft(sha3::new384()),
    "SHA3-384/MCT": cmd_sha3_mct(sha3::new384()),
    "SHA3-512": cmd_hash_aft(sha3::new512()),
    "SHA3-512/MCT": cmd_sha3_mct(sha3::new512()),
    "SHA2-384/ENTROPY": cmd_entropy_hash_entropy_sha384_aft(),
    "SHA2-384/MCT/ENTROPY": cmd_entropy_hash_entropy_sha384_mct(),
    "SHAKE-128": cmd_shake_aft_vot(sha3::new_shake128()),
    "SHAKE-128/VOT": cmd_shake_aft_vot(sha3::new_shake128()),
    "SHAKE-128/MCT": cmd_shake_mct(sha3::new_shake128()),
    "SHAKE-256": cmd_shake_aft_vot(sha3::new_shake256()),
    "SHAKE-256/VOT": cmd_shake_aft_vot(sha3::new_shake256()),
    "SHAKE-256/MCT": cmd_shake_mct(sha3::new_shake256()),
    "cSHAKE-128": cmd_c_shake_aft(function(n: [byte], s: [byte]) -> &sha3::SHAKE {
        return sha3::new_c_shake128(n, s)
    }),
    "cSHAKE-128/MCT": cmd_c_shake_mct(function(n: [byte], s: [byte]) -> &sha3::SHAKE {
        return sha3::new_c_shake128(n, s)
    }),
    "cSHAKE-256": cmd_c_shake_aft(function(n: [byte], s: [byte]) -> &sha3::SHAKE {
        return sha3::new_c_shake256(n, s)
    }),
    "cSHAKE-256/MCT": cmd_c_shake_mct(function(n: [byte], s: [byte]) -> &sha3::SHAKE {
        return sha3::new_c_shake256(n, s)
    }),
    "HMAC-SHA2-224": cmd_hmac_aft(function() -> hash::Hash {
        return sha256::new224()
    }),
    "HMAC-SHA2-256": cmd_hmac_aft(function() -> hash::Hash {
        return sha256::new()
    }),
    "HMAC-SHA2-384": cmd_hmac_aft(function() -> hash::Hash {
        return sha512::new384()
    }),
    "HMAC-SHA2-512": cmd_hmac_aft(function() -> hash::Hash {
        return sha512::new()
    }),
    "HMAC-SHA2-512/224": cmd_hmac_aft(function() -> hash::Hash {
        return sha512::new512_224()
    }),
    "HMAC-SHA2-512/256": cmd_hmac_aft(function() -> hash::Hash {
        return sha512::new512_256()
    }),
    "HMAC-SHA3-224": cmd_hmac_aft(function() -> hash::Hash {
        return sha3::new224()
    }),
    "HMAC-SHA3-256": cmd_hmac_aft(function() -> hash::Hash {
        return sha3::new256()
    }),
    "HMAC-SHA3-384": cmd_hmac_aft(function() -> hash::Hash {
        return sha3::new384()
    }),
    "HMAC-SHA3-512": cmd_hmac_aft(function() -> hash::Hash {
        return sha3::new512()
    }),
    "HKDF/SHA2-224": cmd_hkdf_aft(function() -> hash::Hash {
        return sha256::new224()
    }),
    "HKDF/SHA2-256": cmd_hkdf_aft(function() -> hash::Hash {
        return sha256::new()
    }),
    "HKDF/SHA2-384": cmd_hkdf_aft(function() -> hash::Hash {
        return sha512::new384()
    }),
    "HKDF/SHA2-512": cmd_hkdf_aft(function() -> hash::Hash {
        return sha512::new()
    }),
    "HKDF/SHA2-512/224": cmd_hkdf_aft(function() -> hash::Hash {
        return sha512::new512_224()
    }),
    "HKDF/SHA2-512/256": cmd_hkdf_aft(function() -> hash::Hash {
        return sha512::new512_256()
    }),
    "HKDF/SHA3-224": cmd_hkdf_aft(function() -> hash::Hash {
        return sha3::new224()
    }),
    "HKDF/SHA3-256": cmd_hkdf_aft(function() -> hash::Hash {
        return sha3::new256()
    }),
    "HKDF/SHA3-384": cmd_hkdf_aft(function() -> hash::Hash {
        return sha3::new384()
    }),
    "HKDF/SHA3-512": cmd_hkdf_aft(function() -> hash::Hash {
        return sha3::new512()
    }),
    "HKDFExtract/SHA2-256": cmd_hkdf_extract_aft(function() -> hash::Hash {
        return sha256::new()
    }),
    "HKDFExtract/SHA2-384": cmd_hkdf_extract_aft(function() -> hash::Hash {
        return sha512::new384()
    }),
    "HKDFExpandLabel/SHA2-256": cmd_hkdf_expand_label_aft(function() -> hash::Hash {
        return sha256::new()
    }),
    "HKDFExpandLabel/SHA2-384": cmd_hkdf_expand_label_aft(function() -> hash::Hash {
        return sha512::new384()
    }),
    "PBKDF": cmd_pbkdf(),
    "ML-KEM-768/keyGen": cmd_ml_kem768_key_gen_aft(),
    "ML-KEM-768/encap": cmd_ml_kem768_encap_aft(),
    "ML-KEM-768/decap": cmd_ml_kem768_decap_aft(),
    "ML-KEM-1024/keyGen": cmd_ml_kem1024_key_gen_aft(),
    "ML-KEM-1024/encap": cmd_ml_kem1024_encap_aft(),
    "ML-KEM-1024/decap": cmd_ml_kem1024_decap_aft(),
    "hmacDRBG/SHA2-224": cmd_hmac_drbg_aft(function() -> hash::Hash {
        return sha256::new224()
    }),
    "hmacDRBG/SHA2-256": cmd_hmac_drbg_aft(function() -> hash::Hash {
        return sha256::new()
    }),
    "hmacDRBG/SHA2-384": cmd_hmac_drbg_aft(function() -> hash::Hash {
        return sha512::new384()
    }),
    "hmacDRBG/SHA2-512": cmd_hmac_drbg_aft(function() -> hash::Hash {
        return sha512::new()
    }),
    "hmacDRBG/SHA2-512/224": cmd_hmac_drbg_aft(function() -> hash::Hash {
        return sha512::new512_224()
    }),
    "hmacDRBG/SHA2-512/256": cmd_hmac_drbg_aft(function() -> hash::Hash {
        return sha512::new512_256()
    }),
    "hmacDRBG/SHA3-224": cmd_hmac_drbg_aft(function() -> hash::Hash {
        return sha3::new224()
    }),
    "hmacDRBG/SHA3-256": cmd_hmac_drbg_aft(function() -> hash::Hash {
        return sha3::new256()
    }),
    "hmacDRBG/SHA3-384": cmd_hmac_drbg_aft(function() -> hash::Hash {
        return sha3::new384()
    }),
    "hmacDRBG/SHA3-512": cmd_hmac_drbg_aft(function() -> hash::Hash {
        return sha3::new512()
    }),
    "EDDSA/keyGen": cmd_eddsa_key_gen_aft(),
    "EDDSA/keyVer": cmd_eddsa_key_ver_aft(),
    "EDDSA/sigGen": cmd_eddsa_sig_gen_aft_bft(),
    "EDDSA/sigVer": cmd_eddsa_sig_ver_aft(),
    "ECDSA/keyGen": cmd_ecdsa_key_gen_aft(),
    "ECDSA/keyVer": cmd_ecdsa_key_ver_aft(),
    "ECDSA/sigGen": cmd_ecdsa_sig_gen_aft(ECDSA_SIG_TYPE_NORMAL),
    "ECDSA/sigVer": cmd_ecdsa_sig_ver_aft(),
    "DetECDSA/sigGen": cmd_ecdsa_sig_gen_aft(ECDSA_SIG_TYPE_DETERMINISTIC),
    "AES-CBC/encrypt": cmd_aes_cbc(AES_ENCRYPT),
    "AES-CBC/decrypt": cmd_aes_cbc(AES_DECRYPT),
    "AES-CTR/encrypt": cmd_aes_ctr(AES_ENCRYPT),
    "AES-CTR/decrypt": cmd_aes_ctr(AES_DECRYPT),
    "AES-GCM/seal": cmd_aes_gcm_seal(false),
    "AES-GCM/open": cmd_aes_gcm_open(false),
    "AES-GCM-randnonce/seal": cmd_aes_gcm_seal(true),
    "AES-GCM-randnonce/open": cmd_aes_gcm_open(true),
    "CMAC-AES": cmd_cmac_aes_aft(),
    "CMAC-AES/verify": cmd_cmac_aes_verify_aft(),
    "TLSKDF/1.2/SHA2-256": cmd_tls_kdf12_aft(function() -> hash::Hash {
        return sha256::new()
    }),
    "TLSKDF/1.2/SHA2-384": cmd_tls_kdf12_aft(function() -> hash::Hash {
        return sha512::new384()
    }),
    "TLSKDF/1.2/SHA2-512": cmd_tls_kdf12_aft(function() -> hash::Hash {
        return sha512::new()
    }),
    "SSHKDF/SHA2-224/client": cmd_ssh_kdf_aft(function() -> hash::Hash {
        return sha256::new224()
    }, ssh::client_keys),
    "SSHKDF/SHA2-224/server": cmd_ssh_kdf_aft(function() -> hash::Hash {
        return sha256::new224()
    }, ssh::server_keys),
    "SSHKDF/SHA2-256/client": cmd_ssh_kdf_aft(function() -> hash::Hash {
        return sha256::new()
    }, ssh::client_keys),
    "SSHKDF/SHA2-256/server": cmd_ssh_kdf_aft(function() -> hash::Hash {
        return sha256::new()
    }, ssh::server_keys),
    "SSHKDF/SHA2-384/client": cmd_ssh_kdf_aft(function() -> hash::Hash {
        return sha512::new384()
    }, ssh::client_keys),
    "SSHKDF/SHA2-384/server": cmd_ssh_kdf_aft(function() -> hash::Hash {
        return sha512::new384()
    }, ssh::server_keys),
    "SSHKDF/SHA2-512/client": cmd_ssh_kdf_aft(function() -> hash::Hash {
        return sha512::new()
    }, ssh::client_keys),
    "SSHKDF/SHA2-512/server": cmd_ssh_kdf_aft(function() -> hash::Hash {
        return sha512::new()
    }, ssh::server_keys),
    "ECDH/P-224": cmd_ecdh_aft_val(ecdh::p224()),
    "ECDH/P-256": cmd_ecdh_aft_val(ecdh::p256()),
    "ECDH/P-384": cmd_ecdh_aft_val(ecdh::p384()),
    "ECDH/P-521": cmd_ecdh_aft_val(ecdh::p521()),
    "ctrDRBG/AES-256": cmd_ctr_drbg_aft(),
    "ctrDRBG-reseed/AES-256": cmd_ctr_drbg_reseed_aft(),
    "RSA/keyGen": cmd_rsa_key_gen_aft(),
    "RSA/sigGen/SHA2-224/pkcs1v1.5": cmd_rsa_sig_gen_aft(function() -> hash::Hash {
        return sha256::new224()
    }, "SHA-224", false),
    "RSA/sigGen/SHA2-256/pkcs1v1.5": cmd_rsa_sig_gen_aft(function() -> hash::Hash {
        return sha256::new()
    }, "SHA-256", false),
    "RSA/sigGen/SHA2-384/pkcs1v1.5": cmd_rsa_sig_gen_aft(function() -> hash::Hash {
        return sha512::new384()
    }, "SHA-384", false),
    "RSA/sigGen/SHA2-512/pkcs1v1.5": cmd_rsa_sig_gen_aft(function() -> hash::Hash {
        return sha512::new()
    }, "SHA-512", false),
    "RSA/sigGen/SHA2-224/pss": cmd_rsa_sig_gen_aft(function() -> hash::Hash {
        return sha256::new224()
    }, "SHA-224", true),
    "RSA/sigGen/SHA2-256/pss": cmd_rsa_sig_gen_aft(function() -> hash::Hash {
        return sha256::new()
    }, "SHA-256", true),
    "RSA/sigGen/SHA2-384/pss": cmd_rsa_sig_gen_aft(function() -> hash::Hash {
        return sha512::new384()
    }, "SHA-384", true),
    "RSA/sigGen/SHA2-512/pss": cmd_rsa_sig_gen_aft(function() -> hash::Hash {
        return sha512::new()
    }, "SHA-512", true),
    "RSA/sigVer/SHA2-224/pkcs1v1.5": cmd_rsa_sig_ver_aft(function() -> hash::Hash {
        return sha256::new224()
    }, "SHA-224", false),
    "RSA/sigVer/SHA2-256/pkcs1v1.5": cmd_rsa_sig_ver_aft(function() -> hash::Hash {
        return sha256::new()
    }, "SHA-256", false),
    "RSA/sigVer/SHA2-384/pkcs1v1.5": cmd_rsa_sig_ver_aft(function() -> hash::Hash {
        return sha512::new384()
    }, "SHA-384", false),
    "RSA/sigVer/SHA2-512/pkcs1v1.5": cmd_rsa_sig_ver_aft(function() -> hash::Hash {
        return sha512::new()
    }, "SHA-512", false),
    "RSA/sigVer/SHA2-224/pss": cmd_rsa_sig_ver_aft(function() -> hash::Hash {
        return sha256::new224()
    }, "SHA-224", true),
    "RSA/sigVer/SHA2-256/pss": cmd_rsa_sig_ver_aft(function() -> hash::Hash {
        return sha256::new()
    }, "SHA-256", true),
    "RSA/sigVer/SHA2-384/pss": cmd_rsa_sig_ver_aft(function() -> hash::Hash {
        return sha512::new384()
    }, "SHA-384", true),
    "RSA/sigVer/SHA2-512/pss": cmd_rsa_sig_ver_aft(function() -> hash::Hash {
        return sha512::new()
    }, "SHA-512", true),
    "KDF-counter": cmd_kdf_counter_aft(),
    "KDF-feedback": cmd_kdf_feedback_aft(),
    "OneStepNoCounter/HMAC-SHA2-224": cmd_one_step_no_counter_hmac_aft(function() -> hash::Hash {
        return sha256::new224()
    }),
    "OneStepNoCounter/HMAC-SHA2-256": cmd_one_step_no_counter_hmac_aft(function() -> hash::Hash {
        return sha256::new()
    }),
    "OneStepNoCounter/HMAC-SHA2-384": cmd_one_step_no_counter_hmac_aft(function() -> hash::Hash {
        return sha512::new384()
    }),
    "OneStepNoCounter/HMAC-SHA2-512": cmd_one_step_no_counter_hmac_aft(function() -> hash::Hash {
        return sha512::new()
    }),
    "OneStepNoCounter/HMAC-SHA2-512/224": cmd_one_step_no_counter_hmac_aft(function() -> hash::Hash {
        return sha512::new512_224()
    }),
    "OneStepNoCounter/HMAC-SHA2-512/256": cmd_one_step_no_counter_hmac_aft(function() -> hash::Hash {
        return sha512::new512_256()
    }),
    "OneStepNoCounter/HMAC-SHA3-224": cmd_one_step_no_counter_hmac_aft(function() -> hash::Hash {
        return sha3::new224()
    }),
    "OneStepNoCounter/HMAC-SHA3-256": cmd_one_step_no_counter_hmac_aft(function() -> hash::Hash {
        return sha3::new256()
    }),
    "OneStepNoCounter/HMAC-SHA3-384": cmd_one_step_no_counter_hmac_aft(function() -> hash::Hash {
        return sha3::new384()
    }),
    "OneStepNoCounter/HMAC-SHA3-512": cmd_one_step_no_counter_hmac_aft(function() -> hash::Hash {
        return sha3::new512()
    }),
    "KTS-IFC/SHA2-224/initiator": cmd_kts_ifc_initiator_aft(function() -> hash::Hash {
        return sha256::new224()
    }),
    "KTS-IFC/SHA2-224/responder": cmd_kts_ifc_responder_aft(function() -> hash::Hash {
        return sha256::new224()
    }),
    "KTS-IFC/SHA2-256/initiator": cmd_kts_ifc_initiator_aft(function() -> hash::Hash {
        return sha256::new()
    }),
    "KTS-IFC/SHA2-256/responder": cmd_kts_ifc_responder_aft(function() -> hash::Hash {
        return sha256::new()
    }),
    "KTS-IFC/SHA2-384/initiator": cmd_kts_ifc_initiator_aft(function() -> hash::Hash {
        return sha512::new384()
    }),
    "KTS-IFC/SHA2-384/responder": cmd_kts_ifc_responder_aft(function() -> hash::Hash {
        return sha512::new384()
    }),
    "KTS-IFC/SHA2-512/initiator": cmd_kts_ifc_initiator_aft(function() -> hash::Hash {
        return sha512::new()
    }),
    "KTS-IFC/SHA2-512/responder": cmd_kts_ifc_responder_aft(function() -> hash::Hash {
        return sha512::new()
    }),
    "KTS-IFC/SHA2-512/224/initiator": cmd_kts_ifc_initiator_aft(function() -> hash::Hash {
        return sha512::new512_224()
    }),
    "KTS-IFC/SHA2-512/224/responder": cmd_kts_ifc_responder_aft(function() -> hash::Hash {
        return sha512::new512_224()
    }),
    "KTS-IFC/SHA2-512/256/initiator": cmd_kts_ifc_initiator_aft(function() -> hash::Hash {
        return sha512::new512_256()
    }),
    "KTS-IFC/SHA2-512/256/responder": cmd_kts_ifc_responder_aft(function() -> hash::Hash {
        return sha512::new512_256()
    }),
    "KTS-IFC/SHA3-224/initiator": cmd_kts_ifc_initiator_aft(function() -> hash::Hash {
        return sha3::new224()
    }),
    "KTS-IFC/SHA3-224/responder": cmd_kts_ifc_responder_aft(function() -> hash::Hash {
        return sha3::new224()
    }),
    "KTS-IFC/SHA3-256/initiator": cmd_kts_ifc_initiator_aft(function() -> hash::Hash {
        return sha3::new256()
    }),
    "KTS-IFC/SHA3-256/responder": cmd_kts_ifc_responder_aft(function() -> hash::Hash {
        return sha3::new256()
    }),
    "KTS-IFC/SHA3-384/initiator": cmd_kts_ifc_initiator_aft(function() -> hash::Hash {
        return sha3::new384()
    }),
    "KTS-IFC/SHA3-384/responder": cmd_kts_ifc_responder_aft(function() -> hash::Hash {
        return sha3::new384()
    }),
    "KTS-IFC/SHA3-512/initiator": cmd_kts_ifc_initiator_aft(function() -> hash::Hash {
        return sha3::new512()
    }),
    "KTS-IFC/SHA3-512/responder": cmd_kts_ifc_responder_aft(function() -> hash::Hash {
        return sha3::new512()
    }),
}

function processing_loop(reader: io::Reader, writer: io::Writer) -> Error {
    loop {
        let (mutable req, mutable err) = read_request(reader)
        if errors::is(err, io::eof) {
            break
        } else if err != nil {
            return fmt::errorf("reading request: %w", err)
        }
        if entropy_testing and strings::has_prefix(req.name, "SHA2-384") {
            req.name = fmt::sprintf("%s/ENTROPY", req.name)
        }
        let (cmd, exists) = commands[req.name]
        if not exists {
            return fmt::errorf("unknown command: %q", req.name)
        }
        {
            let got_args = req.args.length()
            if got_args != cmd.required_args {
                return fmt::errorf("command %q expected %d args, got %d", req.name, cmd.required_args, got_args)
            }
        }
        let mutable response: [[byte]] = nil
        (response, err) = cmd.handler(req.args)
        if err != nil {
            return fmt::errorf("command %q failed: %w", req.name, err)
        }
        {
            err = write_response(writer, response)
            if err != nil {
                return fmt::errorf("command %q response failed: %w", req.name, err)
            }
        }
    }
    return nil
}

function read_request(reader: io::Reader) -> (&Request, Error) {
    let mutable num_args: uint32 = 0
    {
        let err = binary::read(reader, binary::little_endian, &num_args)
        if err != nil {
            return (nil, err)
        }
    }
    if num_args == 0 {
        return (nil, errors::new("invalid request: zero args"))
    }
    let (args, err) = read_args(reader, num_args)
    if err != nil {
        return (nil, err)
    }
    return (&Request { name: args[0] as string, args: args[1..] }, nil)
}

function read_args(reader: io::Reader, required_args: uint32) -> ([[byte]], Error) {
    let mutable arg_lengths = ([uint32])::with_length(required_args)
    let mutable args = ([[byte]])::with_length(required_args)
    for i in 0..<arg_lengths.length() {
        {
            let err = binary::read(reader, binary::little_endian, &arg_lengths[i])
            if err != nil {
                return (nil, fmt::errorf("invalid request: failed to read %d-th arg len: %w", i, err))
            }
        }
    }
    for (i, length) in arg_lengths {
        let buf = ([byte])::with_length(length)
        {
            let (_, err) = io::read_full(reader, buf)
            if err != nil {
                return (nil, fmt::errorf("invalid request: failed to read %d-th arg data: %w", i, err))
            }
        }
        args[i] = buf
    }
    return (args, nil)
}

function write_response(writer: io::Writer, args: [[byte]]) -> Error {
    let num_args = args.length() as uint32
    {
        let err = binary::write(writer, binary::little_endian, num_args)
        if err != nil {
            return fmt::errorf("writing arg count: %w", err)
        }
    }
    for (i, arg) in args {
        {
            let err = binary::write(writer, binary::little_endian, arg.length() as uint32)
            if err != nil {
                return fmt::errorf("writing %d-th arg length: %w", i, err)
            }
        }
    }
    for (i, b) in args {
        {
            let (_, err) = writer.write(b)
            if err != nil {
                return fmt::errorf("writing %d-th arg data: %w", i, err)
            }
        }
    }
    return nil
}

// "All implementations must support the getConfig command
// which takes no arguments and returns a single byte string
// which is a JSON blob of ACVP algorithm configuration."
function cmd_get_config() -> Command {
    let mutable capabilities: [[byte]] = [capabilities_json]
    if entropy_testing {
        capabilities = [entropy_capabilities_json]
    }
    return Command { handler: function(args: [[byte]]) -> ([[byte]], Error) {
        return (capabilities, nil)
    } }
}

// cmd_hash_aft returns a command handler for the specified hash
// algorithm for algorithm functional test (AFT) test cases.
// This shape of command expects a message as the sole argument,
// and writes the resulting digest as a response.
// See https://pages.nist.gov/ACVP/draft-celi-acvp-sha.html
function cmd_hash_aft(h: hash::Hash) -> Command {
    return Command { required_args: 1, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        h.reset()
        h.write(args[0])
        let mutable digest = ([byte])::with_capacity(h.size())
        digest = h.sum(digest)
        return ([digest], nil)
    } }
}

// cmd_hash_mct returns a command handler for the specified hash
// algorithm for monte carlo test (MCT) test cases.
// This shape of command expects a seed as the sole argument,
// and writes the resulting digest as a response. It implements
// the "standard" flavour of the MCT, not the "alternative".
// This algorithm was ported from `HashMCT` in BSSL's `modulewrapper.cc`
// Note that it differs slightly from the upstream NIST MCT[0] algorithm
// in that it does not perform the outer 100 iterations itself. See
// footnote #1 in the ACVP.md docs[1], the acvptool handles this.
// [0]: https://pages.nist.gov/ACVP/draft-celi-acvp-sha.html#section-6.2
// [1]: https://boringssl.googlesource.com/boringssl/+/refs/heads/master/util/fipstools/acvp/ACVP.md#testing-other-fips-modules
function cmd_hash_mct(h: hash::Hash) -> Command {
    return Command { required_args: 1, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let h_size = h.size()
        let seed = args[0]
        {
            let seed_len = seed.length()
            if seed_len != h_size {
                return (nil, fmt::errorf("invalid seed size: expected %d got %d", h_size, seed_len))
            }
        }
        let mutable digest = ([byte])::with_capacity(h_size)
        let mutable buf = ([byte])::with_capacity(3 * h_size)
        buf = buf.extend(seed)
        buf = buf.extend(seed)
        buf = buf.extend(seed)
        {
            let mutable i = 0
            while i < 1000 {
                h.reset()
                h.write(buf)
                digest = h.sum(digest[..<0])
                buf.copy_from(buf[h_size..])
                buf[2 * h_size..].copy_from(digest)
                i += 1
            }
        }
        return ([buf[h_size * 2..]], nil)
    } }
}

// cmd_entropy_hash_entropy_sha384_aft returns a command handler that tests the
// entropy package's SHA2-384 digest for AFT inputs.
function cmd_entropy_hash_entropy_sha384_aft() -> Command {
    return Command { required_args: 1, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let digest = entropy::testing_only_sha384(args[0])
        return ([digest[..]], nil)
    } }
}

// cmd_entropy_hash_entropy_sha384_mct returns a command handler that tests the
// entropy package's SHA2-384 digest for MCT inputs.
function cmd_entropy_hash_entropy_sha384_mct() -> Command {
    return Command { required_args: 1, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let h_size = 48
        let seed = args[0]
        let mutable digest = ([byte])::with_capacity(h_size)
        let mutable buf = ([byte])::with_capacity(3 * h_size)
        buf = buf.extend(seed)
        buf = buf.extend(seed)
        buf = buf.extend(seed)
        {
            let mutable i = 0
            while i < 1000 {
                let digest_raw = entropy::testing_only_sha384(buf)
                digest = digest_raw[..<h_size]
                buf.copy_from(buf[h_size..])
                buf[2 * h_size..].copy_from(digest)
                i += 1
            }
        }
        return ([buf[h_size * 2..]], nil)
    } }
}

// cmd_sha3_mct returns a command handler for the specified hash
// algorithm for SHA-3 monte carlo test (MCT) test cases.
// This shape of command expects a seed as the sole argument,
// and writes the resulting digest as a response. It implements
// the "standard" flavour of the MCT, not the "alternative".
// This algorithm was ported from the "standard" MCT algorithm
// specified in  draft-celi-acvp-sha3[0]. Note this differs from
// the SHA2-* family of MCT tests handled by cmdHashMct. However,
// like that handler it does not perform the outer 100 iterations.
// [0]: https://pages.nist.gov/ACVP/draft-celi-acvp-sha3.html#section-6.2.1
function cmd_sha3_mct(h: hash::Hash) -> Command {
    return Command { required_args: 1, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let seed = args[0]
        let mutable md = ([[byte]])::with_length(1001)
        md[0] = seed
        {
            let mutable i = 1
            while i <= 1000 {
                h.reset()
                h.write(md[i - 1])
                md[i] = h.sum(nil)
                i += 1
            }
        }
        return ([md[1000]], nil)
    } }
}

function cmd_shake_aft_vot(mutable h: &sha3::SHAKE) -> Command {
    return Command { required_args: 2, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let msg = args[0]
        let out_len_bytes = binary::little_endian.uint32(args[1])
        let digest = ([byte])::with_length(out_len_bytes)
        h.reset()
        h.write(msg)
        h.read(digest)
        return ([digest], nil)
    } }
}

function cmd_shake_mct(mutable h: &sha3::SHAKE) -> Command {
    return Command { required_args: 4, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let mutable md = args[0]
        let min_out_bytes = binary::little_endian.uint32(args[1])
        let max_out_bytes = binary::little_endian.uint32(args[2])
        let mutable output_len_bytes = binary::little_endian.uint32(args[3])
        if output_len_bytes < 2 {
            return (nil, fmt::errorf("invalid output length: %d", output_len_bytes))
        }
        let range_bytes = max_out_bytes - min_out_bytes + 1
        if range_bytes == 0 {
            return (nil, fmt::errorf("invalid maxOutBytes and minOutBytes: %d, %d", max_out_bytes, min_out_bytes))
        }
        {
            let mutable i = 0
            while i < 1000 {
                let boundary = min(md.length(), 16)
                let msg = ([byte])::with_length(16)
                msg.copy_from(md[..<boundary])
                h.reset()
                h.write(msg)
                let digest = ([byte])::with_length(output_len_bytes)
                h.read(digest)
                md = digest
                let rightmost_output = ((md[output_len_bytes - 2] as uint32) << 8) | (md[output_len_bytes - 1] as uint32)
                output_len_bytes = min_out_bytes + rightmost_output % range_bytes
                i += 1
            }
        }
        let encoded_output_len_bytes = ([byte])::with_length(4)
        binary::little_endian.put_uint32(encoded_output_len_bytes, output_len_bytes)
        return ([md, encoded_output_len_bytes], nil)
    } }
}

function cmd_c_shake_aft(h_fn: ([byte], [byte]) -> &sha3::SHAKE) -> Command {
    return Command { required_args: 4, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let msg = args[0]
        let out_len_bytes = binary::little_endian.uint32(args[1])
        let function_name = args[2]
        let customization = args[3]
        let mutable h = h_fn(function_name, customization)
        h.write(msg)
        let out = ([byte])::with_length(out_len_bytes)
        h.read(out)
        return ([out], nil)
    } }
}

function cmd_c_shake_mct(h_fn: ([byte], [byte]) -> &sha3::SHAKE) -> Command {
    return Command { required_args: 6, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let mutable message = args[0]
        let min_out_len_bytes = binary::little_endian.uint32(args[1])
        let max_out_len_bytes = binary::little_endian.uint32(args[2])
        let mutable output_len_bytes = binary::little_endian.uint32(args[3])
        let increment_bytes = binary::little_endian.uint32(args[4])
        let mutable customization = args[5]
        if output_len_bytes < 2 {
            return (nil, fmt::errorf("invalid output length: %d", output_len_bytes))
        }
        let range_bits = max_out_len_bytes * 8 - min_out_len_bytes * 8 + 1
        if range_bits == 0 {
            return (nil, fmt::errorf("invalid maxOutLenBytes and minOutLenBytes: %d, %d", max_out_len_bytes, min_out_len_bytes))
        }
        {
            let mutable i = 0
            while i < 1000 {
                let boundary = min(message.length(), 16)
                let inner_msg = ([byte])::with_length(16)
                inner_msg.copy_from(message[..<boundary])
                let mutable h = h_fn(nil, customization)
                h.write(inner_msg)
                let digest = ([byte])::with_length(output_len_bytes)
                h.read(digest)
                message = digest
                let rightmost_output = digest[output_len_bytes - 2..]
                let rightmost_output_be = binary::big_endian.uint16(rightmost_output)
                let increment_bits = increment_bytes * 8
                let output_len_bits = min_out_len_bytes * 8 + (rightmost_output_be as uint32) % range_bits / increment_bits * increment_bits
                output_len_bytes = output_len_bits / 8
                let msg_with_bits = inner_msg.extend(rightmost_output)
                customization = ([byte])::with_length(msg_with_bits.length())
                for (i, b) in msg_with_bits {
                    customization[i] = b % 26 + 65
                }
                i += 1
            }
        }
        let encoded_output_len_bytes = ([byte])::with_length(4)
        binary::little_endian.put_uint32(encoded_output_len_bytes, output_len_bytes)
        return ([message, encoded_output_len_bytes, customization], nil)
    } }
}

function cmd_hmac_aft(h: () -> hash::Hash) -> Command {
    return Command { required_args: 2, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let msg = args[0]
        let key = args[1]
        let mutable mac = hmac::new(h, key)
        mac.write(msg)
        return ([mac.sum(nil)], nil)
    } }
}

function cmd_hkdf_aft(h: () -> hash::Hash) -> Command {
    return Command { required_args: 4, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let key = args[0]
        let salt = args[1]
        let info = args[2]
        let key_len = binary::little_endian.uint32(args[3]) as integer
        return ([hkdf::key(h, key, salt, info as string, key_len)], nil)
    } }
}

function cmd_hkdf_extract_aft(h: () -> hash::Hash) -> Command {
    return Command { required_args: 2, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let secret = args[0]
        let salt = args[1]
        return ([hkdf::extract(h, secret, salt)], nil)
    } }
}

function cmd_hkdf_expand_label_aft(h: () -> hash::Hash) -> Command {
    return Command { required_args: 4, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let key_len = binary::little_endian.uint32(args[0]) as integer
        let secret = args[1]
        let label = args[2]
        let transcript_hash = args[3]
        return ([tls13::expand_label(h, secret, label as string, transcript_hash, key_len)], nil)
    } }
}

function cmd_pbkdf() -> Command {
    return Command { required_args: 5, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let (h, mutable err) = lookup_hash(args[0] as string)
        if err != nil {
            return (nil, fmt::errorf("PBKDF2 failed: %w", err))
        }
        let key_len = binary::little_endian.uint32(args[1]) / 8
        let salt = args[2]
        let password = args[3]
        let iteration_count = binary::little_endian.uint32(args[4])
        let mutable derived_key: [byte] = nil
        (derived_key, err) = pbkdf2::key(h, password as string, salt, iteration_count as integer, key_len as integer)
        if err != nil {
            return (nil, fmt::errorf("PBKDF2 failed: %w", err))
        }
        return ([derived_key], nil)
    } }
}

function cmd_eddsa_key_gen_aft() -> Command {
    return Command { required_args: 1, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        if args[0] as string != "ED-25519" {
            return (nil, fmt::errorf("unsupported EDDSA curve: %q", args[0]))
        }
        let (mutable sk, err) = ed25519::generate_key()
        if err != nil {
            return (nil, fmt::errorf("generating EDDSA keypair: %w", err))
        }
        return ([sk.seed(), sk.public_key()], nil)
    } }
}

function cmd_eddsa_key_ver_aft() -> Command {
    return Command { required_args: 2, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        if args[0] as string != "ED-25519" {
            return (nil, fmt::errorf("unsupported EDDSA curve: %q", args[0]))
        }
        {
            let (_, err) = (&edwards25519::Point {}).set_bytes(args[1])
            if err != nil {
                return ([[0]], nil)
            }
        }
        return ([[1]], nil)
    } }
}

function cmd_eddsa_sig_gen_aft_bft() -> Command {
    return Command { required_args: 5, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        if args[0] as string != "ED-25519" {
            return (nil, fmt::errorf("unsupported EDDSA curve: %q", args[0]))
        }
        let (sk, mutable err) = ed25519::new_private_key_from_seed(args[1])
        if err != nil {
            return (nil, fmt::errorf("error creating private key: %w", err))
        }
        let mutable msg = args[2]
        let prehash = args[3]
        let context = args[4] as string
        let mutable sig: [byte] = nil
        if prehash[0] == 1 {
            let mutable h = sha512::new()
            h.write(msg)
            msg = h.sum(nil)
            (sig, err) = ed25519::sign_ph(sk, msg, context)
            if err != nil {
                return (nil, fmt::errorf("error signing message: %w", err))
            }
        } else {
            sig = ed25519::sign(sk, msg)
        }
        return ([sig], nil)
    } }
}

function cmd_eddsa_sig_ver_aft() -> Command {
    return Command { required_args: 5, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        if args[0] as string != "ED-25519" {
            return (nil, fmt::errorf("unsupported EDDSA curve: %q", args[0]))
        }
        let mutable msg = args[1]
        let (pk, mutable err) = ed25519::new_public_key(args[2])
        if err != nil {
            return (nil, fmt::errorf("invalid public key: %w", err))
        }
        let sig = args[3]
        let prehash = args[4]
        if prehash[0] == 1 {
            let mutable h = sha512::new()
            h.write(msg)
            msg = h.sum(nil)
            err = ed25519::verify_ph(pk, msg, sig, "")
        } else {
            err = ed25519::verify(pk, msg, sig)
        }
        if err != nil {
            return ([[0]], nil)
        }
        return ([[1]], nil)
    } }
}

function cmd_ecdsa_key_gen_aft() -> Command {
    return Command { required_args: 1, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let (curve, mutable err) = lookup_curve(args[0] as string)
        if err != nil {
            return (nil, err)
        }
        let mutable sk: &ecdsa::PrivateKey = nil
        when curve.params() is {
            elliptic::p224().params() => {
                (sk, err) = ecdsa::generate_key(ecdsa::p224(), rand::reader)
            }
            elliptic::p256().params() => {
                (sk, err) = ecdsa::generate_key(ecdsa::p256(), rand::reader)
            }
            elliptic::p384().params() => {
                (sk, err) = ecdsa::generate_key(ecdsa::p384(), rand::reader)
            }
            elliptic::p521().params() => {
                (sk, err) = ecdsa::generate_key(ecdsa::p521(), rand::reader)
            }
            _ => {
                return (nil, fmt::errorf("unsupported curve: %v", curve))
            }
        }
        if err != nil {
            return (nil, err)
        }
        let pub_bytes = sk.public_key().bytes()
        let byte_len = (curve.params().bit_size + 7) / 8
        return ([sk.bytes(), pub_bytes[1..<1 + byte_len], pub_bytes[1 + byte_len..]], nil)
    } }
}

function cmd_ecdsa_key_ver_aft() -> Command {
    return Command { required_args: 3, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let (curve, err) = lookup_curve(args[0] as string)
        if err != nil {
            return (nil, err)
        }
        let x = (&big::Int {}).set_bytes(args[1])
        let y = (&big::Int {}).set_bytes(args[2])
        if curve.is_on_curve(x, y) {
            return ([[1]], nil)
        }
        return ([[0]], nil)
    } }
}

// point_from_affine is used to convert the PublicKey to a nistec SetBytes input.
// Duplicated from crypto/ecdsa.go's pointFromAffine.
function point_from_affine(curve: elliptic::Curve, mutable x: &big::Int, mutable y: &big::Int) -> ([byte], Error) {
    let bit_size = curve.params().bit_size
    if x.sign() < 0 or y.sign() < 0 {
        return (nil, errors::new("negative coordinate"))
    }
    if x.bit_len() > bit_size or y.bit_len() > bit_size {
        return (nil, errors::new("overflowing coordinate"))
    }
    let byte_len = (bit_size + 7) / 8
    let mutable buf = ([byte])::with_length(1 + 2 * byte_len)
    buf[0] = 4
    x.fill_bytes(buf[1..<1 + byte_len])
    y.fill_bytes(buf[1 + byte_len..<1 + 2 * byte_len])
    return (buf, nil)
}

function sign_ecdsa<P: ecdsa::Point<P>, H: hash::Hash>(c: &ecdsa::Curve<P>, h: () -> H, sig_type: EcdsaSigType, q: [byte], sk: [byte], digest: [byte]) -> (&ecdsa::Signature, Error) {
    let (priv, mutable err) = ecdsa::new_private_key(c, sk, q)
    if err != nil {
        return (nil, fmt::errorf("invalid private key: %w", err))
    }
    let mutable sig: &ecdsa::Signature = nil
    when sig_type is {
        ECDSA_SIG_TYPE_NORMAL => {
            (sig, err) = ecdsa::sign(c, h, priv, rand::reader, digest)
        }
        ECDSA_SIG_TYPE_DETERMINISTIC => {
            (sig, err) = ecdsa::sign_deterministic(c, h, priv, digest)
        }
        _ => {
            return (nil, fmt::errorf("unsupported signature type: %v", sig_type))
        }
    }
    if err != nil {
        return (nil, fmt::errorf("signing failed: %w", err))
    }
    return (sig, nil)
}

function cmd_ecdsa_sig_gen_aft(sig_type: EcdsaSigType) -> Command {
    return Command { required_args: 4, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let (curve, mutable err) = lookup_curve(args[0] as string)
        if err != nil {
            return (nil, err)
        }
        let sk = args[1]
        let mutable new_h: () -> hash::Hash = nil
        (new_h, err) = lookup_hash(args[2] as string)
        if err != nil {
            return (nil, err)
        }
        let msg = args[3]
        let hash_func = new_h()
        hash_func.write(msg)
        let digest = hash_func.sum(nil)
        let mutable d = (&big::Int {}).set_bytes(sk)
        let (x, y) = curve.scalar_base_mult(d.bytes())
        let mutable q: [byte] = nil
        (q, err) = point_from_affine(curve, x, y)
        if err != nil {
            return (nil, err)
        }
        let mutable sig: &ecdsa::Signature = nil
        when curve.params() is {
            elliptic::p224().params() => {
                (sig, err) = sign_ecdsa(ecdsa::p224(), new_h, sig_type, q, sk, digest)
            }
            elliptic::p256().params() => {
                (sig, err) = sign_ecdsa(ecdsa::p256(), new_h, sig_type, q, sk, digest)
            }
            elliptic::p384().params() => {
                (sig, err) = sign_ecdsa(ecdsa::p384(), new_h, sig_type, q, sk, digest)
            }
            elliptic::p521().params() => {
                (sig, err) = sign_ecdsa(ecdsa::p521(), new_h, sig_type, q, sk, digest)
            }
            _ => {
                return (nil, fmt::errorf("unsupported curve: %v", curve))
            }
        }
        if err != nil {
            return (nil, err)
        }
        return ([sig.r, sig.s], nil)
    } }
}

function cmd_ecdsa_sig_ver_aft() -> Command {
    return Command { required_args: 7, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let (curve, mutable err) = lookup_curve(args[0] as string)
        if err != nil {
            return (nil, err)
        }
        let mutable new_h: () -> hash::Hash = nil
        (new_h, err) = lookup_hash(args[1] as string)
        if err != nil {
            return (nil, err)
        }
        let msg = args[2]
        let hash_func = new_h()
        hash_func.write(msg)
        let digest = hash_func.sum(nil)
        let x = args[3]
        let y = args[4]
        let mutable q: [byte] = nil
        (q, err) = point_from_affine(curve, (&big::Int {}).set_bytes(x), (&big::Int {}).set_bytes(y))
        if err != nil {
            return (nil, fmt::errorf("invalid x/y coordinates: %v", err))
        }
        let signature = &ecdsa::Signature { r: args[5], s: args[6] }
        when curve.params() is {
            elliptic::p224().params() => {
                err = verify_ecdsa(ecdsa::p224(), q, digest, signature)
            }
            elliptic::p256().params() => {
                err = verify_ecdsa(ecdsa::p256(), q, digest, signature)
            }
            elliptic::p384().params() => {
                err = verify_ecdsa(ecdsa::p384(), q, digest, signature)
            }
            elliptic::p521().params() => {
                err = verify_ecdsa(ecdsa::p521(), q, digest, signature)
            }
            _ => {
                return (nil, fmt::errorf("unsupported curve: %v", curve))
            }
        }
        if err == nil {
            return ([[1]], nil)
        }
        return ([[0]], nil)
    } }
}

function verify_ecdsa<P: ecdsa::Point<P>>(c: &ecdsa::Curve<P>, q: [byte], digest: [byte], sig: &ecdsa::Signature) -> Error {
    let (pub, err) = ecdsa::new_public_key(c, q)
    if err != nil {
        return fmt::errorf("invalid public key: %w", err)
    }
    return ecdsa::verify(c, pub, digest, sig)
}

function lookup_hash(name: string) -> (() -> hash::Hash, Error) {
    let mutable h: () -> hash::Hash = nil
    when name is {
        "SHA2-224" => {
            h = function() -> hash::Hash {
                return sha256::new224()
            }
        }
        "SHA2-256" => {
            h = function() -> hash::Hash {
                return sha256::new()
            }
        }
        "SHA2-384" => {
            h = function() -> hash::Hash {
                return sha512::new384()
            }
        }
        "SHA2-512" => {
            h = function() -> hash::Hash {
                return sha512::new()
            }
        }
        "SHA2-512/224" => {
            h = function() -> hash::Hash {
                return sha512::new512_224()
            }
        }
        "SHA2-512/256" => {
            h = function() -> hash::Hash {
                return sha512::new512_256()
            }
        }
        "SHA3-224" => {
            h = function() -> hash::Hash {
                return sha3::new224()
            }
        }
        "SHA3-256" => {
            h = function() -> hash::Hash {
                return sha3::new256()
            }
        }
        "SHA3-384" => {
            h = function() -> hash::Hash {
                return sha3::new384()
            }
        }
        "SHA3-512" => {
            h = function() -> hash::Hash {
                return sha3::new512()
            }
        }
        _ => {
            return (nil, fmt::errorf("unknown hash name: %q", name))
        }
    }
    return (h, nil)
}

function cmd_ml_kem768_key_gen_aft() -> Command {
    return Command { required_args: 1, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let seed = args[0]
        let (mutable dk, err) = mlkem::new_decapsulation_key768(seed)
        if err != nil {
            return (nil, fmt::errorf("generating ML-KEM 768 decapsulation key: %w", err))
        }
        return ([dk.encapsulation_key().bytes(), mlkem::testing_only_expanded_bytes768(dk)], nil)
    } }
}

function cmd_ml_kem768_encap_aft() -> Command {
    return Command { required_args: 2, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let pk = args[0]
        let entropy = args[1]
        let (mutable ek, err) = mlkem::new_encapsulation_key768(pk)
        if err != nil {
            return (nil, fmt::errorf("generating ML-KEM 768 encapsulation key: %w", err))
        }
        if entropy.length() != 32 {
            return (nil, fmt::errorf("wrong entropy length: got %d, want 32", entropy.length()))
        }
        let (shared_key, ct) = ek.encapsulate_internal(entropy[..<32] as &[byte; 32])
        return ([ct, shared_key], nil)
    } }
}

function cmd_ml_kem768_decap_aft() -> Command {
    return Command { required_args: 2, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let pk = args[0]
        let ct = args[1]
        let (mutable dk, mutable err) = mlkem::testing_only_new_decapsulation_key768(pk)
        if err != nil {
            return (nil, fmt::errorf("generating ML-KEM 768 decapsulation key: %w", err))
        }
        let mutable shared_key: [byte] = nil
        (shared_key, err) = dk.decapsulate(ct)
        if err != nil {
            return (nil, fmt::errorf("decapsulating ML-KEM 768 ciphertext: %w", err))
        }
        return ([shared_key], nil)
    } }
}

function cmd_ml_kem1024_key_gen_aft() -> Command {
    return Command { required_args: 1, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let seed = args[0]
        let (mutable dk, err) = mlkem::new_decapsulation_key1024(seed)
        if err != nil {
            return (nil, fmt::errorf("generating ML-KEM 1024 decapsulation key: %w", err))
        }
        return ([dk.encapsulation_key().bytes(), mlkem::testing_only_expanded_bytes1024(dk)], nil)
    } }
}

function cmd_ml_kem1024_encap_aft() -> Command {
    return Command { required_args: 2, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let pk = args[0]
        let entropy = args[1]
        let (mutable ek, err) = mlkem::new_encapsulation_key1024(pk)
        if err != nil {
            return (nil, fmt::errorf("generating ML-KEM 1024 encapsulation key: %w", err))
        }
        if entropy.length() != 32 {
            return (nil, fmt::errorf("wrong entropy length: got %d, want 32", entropy.length()))
        }
        let (shared_key, ct) = ek.encapsulate_internal(entropy[..<32] as &[byte; 32])
        return ([ct, shared_key], nil)
    } }
}

function cmd_ml_kem1024_decap_aft() -> Command {
    return Command { required_args: 2, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let pk = args[0]
        let ct = args[1]
        let (mutable dk, mutable err) = mlkem::testing_only_new_decapsulation_key1024(pk)
        if err != nil {
            return (nil, fmt::errorf("generating ML-KEM 1024 decapsulation key: %w", err))
        }
        let mutable shared_key: [byte] = nil
        (shared_key, err) = dk.decapsulate(ct)
        if err != nil {
            return (nil, fmt::errorf("decapsulating ML-KEM 1024 ciphertext: %w", err))
        }
        return ([shared_key], nil)
    } }
}

function lookup_curve(name: string) -> (elliptic::Curve, Error) {
    let mutable c: elliptic::Curve = nil
    when name is {
        "P-224" => {
            c = elliptic::p224()
        }
        "P-256" => {
            c = elliptic::p256()
        }
        "P-384" => {
            c = elliptic::p384()
        }
        "P-521" => {
            c = elliptic::p521()
        }
        _ => {
            return (nil, fmt::errorf("unknown curve name: %q", name))
        }
    }
    return (c, nil)
}

function cmd_aes_cbc(direction: AesDirection) -> Command {
    return Command { required_args: 4, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        if direction != AES_ENCRYPT and direction != AES_DECRYPT {
            panic("invalid AES direction")
        }
        let key = args[0]
        let input = args[1]
        let iv = args[2]
        let num_iterations = binary::little_endian.uint32(args[3])
        let (mutable block_cipher, err) = aes::new(key)
        if err != nil {
            return (nil, fmt::errorf("creating AES block cipher with key len %d: %w", key.length(), err))
        }
        if input.length() % block_cipher.block_size() != 0 or input.length() == 0 {
            return (nil, fmt::errorf("invalid ciphertext/plaintext size %d: not a multiple of block size %d", input.length(), block_cipher.block_size()))
        }
        if block_cipher.block_size() != iv.length() {
            return (nil, fmt::errorf("invalid IV size: expected %d, got %d", block_cipher.block_size(), iv.length()))
        }
        let result = ([byte])::with_length(input.length())
        let prev_result = ([byte])::with_length(input.length())
        let prev_input = ([byte])::with_length(input.length())
        {
            let mutable i = 0 as uint32
            while i < num_iterations {
                prev_result.copy_from(result)
                if i > 0 {
                    if direction == AES_ENCRYPT {
                        iv.copy_from(result)
                    } else {
                        iv.copy_from(prev_input)
                    }
                }
                if direction == AES_ENCRYPT {
                    let mutable cbc_enc = aes::new_cbc_encrypter(block_cipher, iv as [byte; 16])
                    cbc_enc.crypt_blocks(result, input)
                } else {
                    let mutable cbc_dec = aes::new_cbc_decrypter(block_cipher, iv as [byte; 16])
                    cbc_dec.crypt_blocks(result, input)
                }
                if direction == AES_DECRYPT {
                    prev_input.copy_from(input)
                }
                if i == 0 {
                    input.copy_from(iv)
                } else {
                    input.copy_from(prev_result)
                }
                i += 1
            }
        }
        return ([result, prev_result], nil)
    } }
}

function cmd_aes_ctr(direction: AesDirection) -> Command {
    return Command { required_args: 4, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        if direction != AES_ENCRYPT and direction != AES_DECRYPT {
            panic("invalid AES direction")
        }
        let key = args[0]
        let input = args[1]
        let iv = args[2]
        let num_iterations = binary::little_endian.uint32(args[3])
        if num_iterations != 1 {
            return (nil, fmt::errorf("invalid num iterations: expected 1, got %d", num_iterations))
        }
        if iv.length() != aes::BLOCK_SIZE {
            return (nil, fmt::errorf("invalid IV size: expected %d, got %d", aes::BLOCK_SIZE, iv.length()))
        }
        let (block_cipher, err) = aes::new(key)
        if err != nil {
            return (nil, fmt::errorf("creating AES block cipher with key len %d: %w", key.length(), err))
        }
        let result = ([byte])::with_length(input.length())
        let mutable stream = aes::new_ctr(block_cipher, iv)
        stream.xor_key_stream(result, input)
        return ([result], nil)
    } }
}

function cmd_aes_gcm_seal(rand_nonce: boolean) -> Command {
    return Command { required_args: 5, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let tag_len = binary::little_endian.uint32(args[0])
        let key = args[1]
        let plaintext = args[2]
        let nonce = args[3]
        let additional_data = args[4]
        let (block_cipher, mutable err) = aes::new(key)
        if err != nil {
            return (nil, fmt::errorf("creating AES block cipher with key len %d: %w", key.length(), err))
        }
        let mutable aes_gcm: &gcm::GCM = nil
        (aes_gcm, err) = gcm::new(block_cipher, 12, tag_len as integer)
        if err != nil {
            return (nil, fmt::errorf("creating AES-GCM with tag len %d: %w", tag_len, err))
        }
        let mutable ct: [byte] = nil
        if not rand_nonce {
            ct = aes_gcm.seal(nil, nonce, plaintext, additional_data)
        } else {
            let internal_nonce: [byte; 12] = ([byte; 12])::zero()
            ct = ([byte])::with_length(plaintext.length() + 16)
            gcm::seal_with_random_nonce(aes_gcm, internal_nonce[..], ct, plaintext, additional_data)
            ct = ct.extend(internal_nonce[..])
        }
        return ([ct], nil)
    } }
}

function cmd_aes_gcm_open(rand_nonce: boolean) -> Command {
    return Command { required_args: 5, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let tag_len = binary::little_endian.uint32(args[0])
        let key = args[1]
        let mutable ciphertext = args[2]
        let mutable nonce = args[3]
        let additional_data = args[4]
        let (block_cipher, mutable err) = aes::new(key)
        if err != nil {
            return (nil, fmt::errorf("creating AES block cipher with key len %d: %w", key.length(), err))
        }
        let mutable aes_gcm: &gcm::GCM = nil
        (aes_gcm, err) = gcm::new(block_cipher, 12, tag_len as integer)
        if err != nil {
            return (nil, fmt::errorf("creating AES-GCM with tag len %d: %w", tag_len, err))
        }
        if rand_nonce {
            nonce = ciphertext[ciphertext.length() - 12..]
            ciphertext = ciphertext[..<ciphertext.length() - 12]
        }
        let mutable pt: [byte] = nil
        (pt, err) = aes_gcm.open(nil, nonce, ciphertext, additional_data)
        if err != nil {
            return ([[0], nil], nil)
        }
        return ([[1], pt], nil)
    } }
}

function cmd_cmac_aes_aft() -> Command {
    return Command { required_args: 3, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let output_len = binary::little_endian.uint32(args[0]) as integer
        let key = args[1]
        let message = args[2]
        let (block_cipher, err) = aes::new(key)
        if err != nil {
            return (nil, fmt::errorf("creating AES block cipher with key len %d: %w", key.length(), err))
        }
        let mutable cmac = gcm::new_cmac(block_cipher)
        let tag = cmac.mac(message)
        if output_len > tag.length() {
            return (nil, fmt::errorf("invalid output length: expected %d, got %d", output_len, tag.length()))
        }
        return ([tag[..<output_len]], nil)
    } }
}

function cmd_cmac_aes_verify_aft() -> Command {
    return Command { required_args: 3, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let key = args[0]
        let message = args[1]
        let claimed_mac = args[2]
        let (block_cipher, err) = aes::new(key)
        if err != nil {
            return (nil, fmt::errorf("creating AES block cipher with key len %d: %w", key.length(), err))
        }
        let mutable cmac = gcm::new_cmac(block_cipher)
        let tag = cmac.mac(message)
        if subtle::constant_time_compare(tag[..<claimed_mac.length()], claimed_mac) != 1 {
            return ([[0]], nil)
        }
        return ([[1]], nil)
    } }
}

function cmd_tls_kdf12_aft(h: () -> hash::Hash) -> Command {
    return Command { required_args: 5, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let output_len = binary::little_endian.uint32(args[0])
        let secret = args[1]
        let label = args[2] as string
        let seed1 = args[3]
        let seed2 = args[4]
        return ([tls12::prf(h, secret, label, seed1.extend(seed2), output_len as integer)], nil)
    } }
}

function cmd_ssh_kdf_aft(h_func: () -> hash::Hash, direction: ssh::Direction) -> Command {
    return Command { required_args: 4, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let k = args[0]
        let h = args[1]
        let session_id = args[2]
        let cipher = args[3] as string
        let mutable key_len: integer = 0
        when cipher is {
            "AES-128" => {
                key_len = 16
            }
            "AES-192" => {
                key_len = 24
            }
            "AES-256" => {
                key_len = 32
            }
            _ => {
                return (nil, fmt::errorf("unsupported cipher: %q", cipher))
            }
        }
        let (iv_key, enc_key, int_key) = ssh::keys(h_func, direction, k, h, session_id, 16, key_len, h_func().size())
        return ([iv_key, enc_key, int_key], nil)
    } }
}

function cmd_ecdh_aft_val<P: ecdh::Point<P>>(curve: &ecdh::Curve<P>) -> Command {
    return Command { required_args: 3, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let peer_x = args[0]
        let peer_y = args[1]
        let raw_sk = args[2]
        let uncompressed_pk = [4].extend(peer_x.extend(peer_y))
        let (pk, mutable err) = ecdh::new_public_key(curve, uncompressed_pk)
        if err != nil {
            return (nil, fmt::errorf("invalid peer public key x,y: %v", err))
        }
        let mutable sk: &ecdh::PrivateKey = nil
        if raw_sk.length() > 0 {
            (sk, err) = ecdh::new_private_key(curve, raw_sk)
        } else {
            (sk, err) = ecdh::generate_key(curve, rand::reader)
        }
        if err != nil {
            return (nil, fmt::errorf("private key error: %v", err))
        }
        let pub_bytes = sk.public_key().bytes()
        let coord_len = (pub_bytes.length() - 1) / 2
        let x = pub_bytes[1..<1 + coord_len]
        let y = pub_bytes[1 + coord_len..]
        let mutable secret: [byte] = nil
        (secret, err) = ecdh::ecdh(curve, sk, pk)
        if err != nil {
            return (nil, fmt::errorf("key agreement failed: %v", err))
        }
        return ([x, y, secret], nil)
    } }
}

function cmd_hmac_drbg_aft(h: () -> hash::Hash) -> Command {
    return Command { required_args: 6, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let out_len = binary::little_endian.uint32(args[0])
        let entropy = args[1]
        let personalization = args[2]
        let ad1 = args[3]
        let ad2 = args[4]
        let nonce = args[5]
        if ad1.length() != 0 or ad2.length() != 0 {
            return (nil, errors::new("additional data not supported"))
        }
        let out = ([byte])::with_length(out_len)
        let mutable drbg = ecdsa::testing_only_new_drbg(h, entropy, nonce, personalization)
        drbg.generate(out)
        drbg.generate(out)
        return ([out], nil)
    } }
}

function cmd_ctr_drbg_aft() -> Command {
    return Command { required_args: 6, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        return AcvpCtrDrbg {
            out_len: binary::little_endian.uint32(args[0]),
            entropy: args[1],
            personalization: args[2],
            ad1: args[3],
            ad2: args[4],
            nonce: args[5],
        }.process()
    } }
}

function cmd_ctr_drbg_reseed_aft() -> Command {
    return Command { required_args: 8, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        return AcvpCtrDrbg {
            out_len: binary::little_endian.uint32(args[0]),
            entropy: args[1],
            personalization: args[2],
            reseed_ad: args[3],
            reseed_entropy: args[4],
            ad1: args[5],
            ad2: args[6],
            nonce: args[7],
        }.process()
    } }
}

struct AcvpCtrDrbg {
    out_len: uint32,
    entropy: [byte],
    personalization: [byte],
    ad1: [byte],
    ad2: [byte],
    nonce: [byte],
    reseed_ad: [byte],
    reseed_entropy: [byte],
}

function (args: AcvpCtrDrbg).process() -> ([[byte]], Error) {
    if args.personalization.length() > 0 {
        return (nil, errors::new("personalization string not supported"))
    }
    if args.nonce.length() > 0 {
        return (nil, errors::new("unexpected nonce value"))
    }
    let (entropy, mutable err) = require48_bytes(args.entropy)
    if err != nil {
        return (nil, fmt::errorf("entropy: %w", err))
    }
    let mutable ad1: &[byte; 48] = nil
    (ad1, err) = require48_bytes(args.ad1)
    if err != nil {
        return (nil, fmt::errorf("AD1: %w", err))
    }
    let mutable ad2: &[byte; 48] = nil
    (ad2, err) = require48_bytes(args.ad2)
    if err != nil {
        return (nil, fmt::errorf("AD2: %w", err))
    }
    let with_reseed = args.reseed_ad.length() > 0
    let mutable reseed_ad: &[byte; 48] = nil
    let mutable reseed_entropy: &[byte; 48] = nil
    if with_reseed {
        {
            (reseed_ad, err) = require48_bytes(args.reseed_ad)
            if err != nil {
                return (nil, fmt::errorf("reseed AD: %w", err))
            }
        }
        {
            (reseed_entropy, err) = require48_bytes(args.reseed_entropy)
            if err != nil {
                return (nil, fmt::errorf("reseed entropy: %w", err))
            }
        }
    }
    let out = ([byte])::with_length(args.out_len)
    let mutable ctr_drbg = drbg::new_counter(entropy)
    if with_reseed {
        ctr_drbg.reseed(reseed_entropy, reseed_ad)
    }
    ctr_drbg.generate(out, ad1)
    ctr_drbg.generate(out, ad2)
    return ([out], nil)
}

// Verify input is 48 byte slice, and cast it to a pointer to a fixed-size array
// of 48 bytes, or return an error.
function require48_bytes(input: [byte]) -> (&[byte; 48], Error) {
    {
        let input_len = input.length()
        if input_len != 48 {
            return (nil, fmt::errorf("invalid length: %d", input_len))
        }
    }
    return (input as &[byte; 48], nil)
}

function cmd_kdf_counter_aft() -> Command {
    return Command { required_args: 5, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let output_bytes = binary::little_endian.uint32(args[0])
        let prf = args[1]
        let counter_location = args[2]
        let key = args[3]
        let counter_bits = binary::little_endian.uint32(args[4])
        if output_bytes != 32 {
            return (nil, fmt::errorf("KDF received unsupported output length %d bytes", output_bytes))
        }
        if not bytes::equal(prf, "CMAC-AES128" as [byte]) and not bytes::equal(prf, "CMAC-AES192" as [byte]) and not bytes::equal(prf, "CMAC-AES256" as [byte]) {
            return (nil, fmt::errorf("KDF received unsupported PRF %q", prf as string))
        }
        if not bytes::equal(counter_location, "before fixed data" as [byte]) {
            return (nil, fmt::errorf("KDF received unsupported counter location %q", counter_location as string))
        }
        if key.length() == 0 {
            return (nil, errors::new("deferred test cases are not supported"))
        }
        if counter_bits != 16 {
            return (nil, fmt::errorf("KDF received unsupported counter length %d", counter_bits))
        }
        let (block, err) = aes::new(key)
        if err != nil {
            return (nil, fmt::errorf("failed to create cipher: %v", err))
        }
        let mutable kdf = gcm::new_counter_kdf(block)
        let label: byte = 0
        let context: [byte; 12] = ([byte; 12])::zero()
        rand::reader.read(context[..])
        let result = kdf.derive_key(label, context)
        let mutable fixed_data = ([byte])::with_length(1 + 1 + 12)
        fixed_data[0] = label
        fixed_data[2..].copy_from(context[..])
        return ([key, fixed_data, result[..]], nil)
    } }
}

function cmd_kdf_feedback_aft() -> Command {
    return Command { required_args: 5, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let output_bytes = binary::little_endian.uint32(args[0]) as integer
        let mutable prf = args[1] as string
        let counter_location = args[2]
        let key = args[3]
        let counter_bits = binary::little_endian.uint32(args[4])
        if not strings::has_prefix(prf, "HMAC-") {
            return (nil, fmt::errorf("feedback KDF received unsupported PRF %q", prf))
        }
        prf = prf["HMAC-".length()..]
        let (h, err) = lookup_hash(prf)
        if err != nil {
            return (nil, fmt::errorf("feedback KDF received unsupported PRF %q: %w", prf, err))
        }
        if not bytes::equal(counter_location, "after fixed data" as [byte]) {
            return (nil, fmt::errorf("feedback KDF received unsupported counter location %q", counter_location as string))
        }
        if key.length() == 0 {
            return (nil, errors::new("deferred test cases are not supported"))
        }
        if counter_bits != 8 {
            return (nil, fmt::errorf("feedback KDF received unsupported counter length %d", counter_bits))
        }
        let context: [byte; 12] = ([byte; 12])::zero()
        rand::reader.read(context[..])
        let fixed_data = ([byte])::with_length(1 + 1 + 12)
        fixed_data[2..].copy_from(context[..])
        let result = hkdf::expand(h, key, fixed_data[..] as string, output_bytes)
        return ([key, fixed_data[..], result[..]], nil)
    } }
}

function cmd_rsa_key_gen_aft() -> Command {
    return Command { required_args: 1, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let bit_size = binary::little_endian.uint32(args[0])
        let (mutable key, err) = get_rsa_key(bit_size as integer)
        if err != nil {
            return (nil, fmt::errorf("generating RSA key: %w", err))
        }
        let (n, e, d, p, q, _, _, _) = key.export()
        let e_bytes = ([byte])::with_length(4)
        binary::big_endian.put_uint32(e_bytes, e as uint32)
        return ([e_bytes, p, q, n, d], nil)
    } }
}

function cmd_rsa_sig_gen_aft(hash_func: () -> hash::Hash, hash_name: string, pss: boolean) -> Command {
    return Command { required_args: 2, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let bit_size = binary::little_endian.uint32(args[0])
        let msg = args[1]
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
            (sig, err) = rsa::sign_pss(rand::reader, key, hash_func(), digest, h.size())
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

function cmd_rsa_sig_ver_aft(hash_func: () -> hash::Hash, hash_name: string, pss: boolean) -> Command {
    return Command { required_args: 4, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let n_bytes = args[0]
        let e_bytes = args[1]
        let msg = args[2]
        let sig = args[3]
        let padded_e = ([byte])::with_length(4)
        padded_e[4 - e_bytes.length()..].copy_from(e_bytes)
        let e = binary::big_endian.uint32(padded_e) as integer
        let (n, mutable err) = bigmod::new_modulus(n_bytes)
        if err != nil {
            return (nil, fmt::errorf("invalid RSA modulus: %w", err))
        }
        let pub = &rsa::PublicKey { n: n, e: e }
        let h = hash_func()
        h.write(msg)
        let digest = h.sum(nil)
        if not pss {
            err = rsa::verify_pkcs1v15(pub, hash_name, digest, sig)
        } else {
            err = rsa::verify_pss(pub, hash_func(), digest, sig)
        }
        if err != nil {
            return ([[0]], nil)
        }
        return ([[1]], nil)
    } }
}

// rsa_key_cache caches generated keys by modulus bit-size.
let mutable rsa_key_cache = ({integer: &rsa::PrivateKey})::new()

// get_rsa_key returns a cached RSA private key with the specified modulus bit-size
// or generates one if necessary.
function get_rsa_key(bits: integer) -> (&rsa::PrivateKey, Error) {
    {
        let (key, exists) = rsa_key_cache[bits]
        if exists {
            return (key, nil)
        }
    }
    let (key, err) = rsa::generate_key(rand::reader, bits)
    if err != nil {
        return (nil, err)
    }
    rsa_key_cache[bits] = key
    return (key, nil)
}

function cmd_one_step_no_counter_hmac_aft(h: () -> hash::Hash) -> Command {
    return Command { required_args: 4, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let key = args[0]
        let info = args[1]
        let salt = args[2]
        let out_bytes = binary::little_endian.uint32(args[3])
        let mutable mac = hmac::new(h, salt)
        mac.size()
        if out_bytes != mac.size() as uint32 {
            return (nil, fmt::errorf("invalid output length: got %d, want %d", out_bytes, mac.size()))
        }
        let mutable data = ([byte])::with_capacity(key.length() + info.length())
        data = data.extend(key)
        data = data.extend(info)
        mac.write(data)
        let out = mac.sum(nil)
        return ([out], nil)
    } }
}

function cmd_kts_ifc_initiator_aft(h: () -> hash::Hash) -> Command {
    return Command { required_args: 3, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let output_bytes = binary::little_endian.uint32(args[0])
        let n_bytes = args[1]
        let e_bytes = args[2]
        let (n, mutable err) = bigmod::new_modulus(n_bytes)
        if err != nil {
            return (nil, fmt::errorf("invalid RSA modulus: %w", err))
        }
        let padded_e = ([byte])::with_length(4)
        padded_e[4 - e_bytes.length()..].copy_from(e_bytes)
        let e = binary::big_endian.uint32(padded_e) as integer
        if e != 0x10001 {
            return (nil, errors::new("e must be 0x10001"))
        }
        let pub = &rsa::PublicKey { n: n, e: e }
        let dkm = ([byte])::with_length(output_bytes)
        {
            let (_, err) = rand::read(dkm)
            if err != nil {
                return (nil, fmt::errorf("failed to generate random DKM: %v", err))
            }
        }
        let mutable iut_c: [byte] = nil
        (iut_c, err) = rsa::encrypt_oaep(h(), h(), rand::reader, pub, dkm, nil)
        if err != nil {
            return (nil, fmt::errorf("OAEP encryption failed: %v", err))
        }
        return ([iut_c, dkm], nil)
    } }
}

function cmd_kts_ifc_responder_aft(h: () -> hash::Hash) -> Command {
    return Command { required_args: 6, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let n_bytes = args[0]
        let e_bytes = args[1]
        let p_bytes = args[2]
        let q_bytes = args[3]
        let d_bytes = args[4]
        let c_bytes = args[5]
        let padded_e = ([byte])::with_length(4)
        padded_e[4 - e_bytes.length()..].copy_from(e_bytes)
        let e = binary::big_endian.uint32(padded_e) as integer
        if e != 0x10001 {
            return (nil, errors::new("e must be 0x10001"))
        }
        let (priv, mutable err) = rsa::new_private_key(n_bytes, e as integer, d_bytes, p_bytes, q_bytes)
        if err != nil {
            return (nil, fmt::errorf("failed to create private key: %v", err))
        }
        let mutable dkm: [byte] = nil
        (dkm, err) = rsa::decrypt_oaep(h(), h(), priv, c_bytes, nil)
        if err != nil {
            return (nil, fmt::errorf("OAEP decryption failed: %v", err))
        }
        return ([dkm], nil)
    } }
}

export function test_acvp(mutable t: &testing::T) {
    testenv::skip_if_short_and_slow(t)
    const BSSL_MODULE = "boringssl.googlesource.com/boringssl.git"
    const BSSL_VERSION = "v0.0.0-20260422110153-4ccbe2adaf4f"
    const GO_ACVP_MODULE = "github.com/geomys/acvp-testdata"
    const GO_ACVP_VERSION = "v0.0.0-20260526143807-16992c4b1561"
    {
        let (_, err) = os::stat(test_config_file)
        if err != nil {
            t.common.fatalf("failed to stat config file: %s", err)
        }
    }
    let bssl_dir = cryptotest::fetch_module(t, BSSL_MODULE, BSSL_VERSION)
    t.common.log("building acvptool")
    let tool_path = filepath::join(t.common.temp_dir(), "acvptool.exe")
    let mutable cmd = testenv::command(t, testenv::go_tool_path(t), "build", "-o", tool_path, "./util/fipstools/acvp/acvptool")
    cmd.dir = bssl_dir
    {
        let (out, err) = cmd.combined_output()
        if err != nil {
            t.common.fatalf("failed to build acvptool: %s\n%s", err, out)
        }
    }
    let data_dir = cryptotest::fetch_module(t, GO_ACVP_MODULE, GO_ACVP_VERSION)
    let (cwd, mutable err) = os::getwd()
    if err != nil {
        t.common.fatalf("failed to fetch cwd: %s", err)
    }
    let config_path = filepath::join(cwd, test_config_file)
    t.common.logf("running check_expected.go\ncwd: %q\ndata_dir: %q\nconfig: %q\ntool: %q\nmodule-wrapper: %q\n", cwd, data_dir, config_path, tool_path, testenv::executable(t))
    let args = [
        "run", filepath::join(bssl_dir, "util/fipstools/acvp/acvptool/test/check_expected.go"),
        "-tool", tool_path, "-module-wrappers", "go:" + testenv::executable(t), "-tests",
        config_path
    ]
    cmd = testenv::command(t, testenv::go_tool_path(t), args...)
    cmd.dir = data_dir
    cmd.env = os::environ().appending_all(["ACVP_WRAPPER=1", "GODEBUG=fips140=on"])
    let mutable out: [byte] = nil
    (out, err) = cmd.combined_output()
    t.common.logf("\n%s", out)
    if err != nil {
        t.common.fatalf("failed to run acvp tests: %s", err)
    }
}

export function test_too_few_args(mutable t: &testing::T) {
    commands["test"] = Command { required_args: 1, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        {
            let got_args = args.length()
            if got_args != 1 {
                return (nil, fmt::errorf("expected 1 args, got %d", got_args))
            }
        }
        return (nil, nil)
    } }
    let mutable output = bytes::Buffer {}
    let err = processing_loop(mock_request(t, "test", nil), &output)
    if err == nil {
        t.common.fatalf("expected error, got nil")
    }
    let expected_err = "expected 1 args, got 0"
    if not strings::contains(err.error(), expected_err) {
        t.common.errorf("expected error to contain %q, got %v", expected_err, err)
    }
}

export function test_too_many_args(mutable t: &testing::T) {
    commands["test"] = Command { required_args: 1, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        {
            let got_args = args.length()
            if got_args != 1 {
                return (nil, fmt::errorf("expected 1 args, got %d", got_args))
            }
        }
        return (nil, nil)
    } }
    let mutable output = bytes::Buffer {}
    let err = processing_loop(mock_request(t, "test", ["one" as [byte], "two" as [byte]]), &output)
    if err == nil {
        t.common.fatalf("expected error, got nil")
    }
    let expected_err = "expected 1 args, got 2"
    if not strings::contains(err.error(), expected_err) {
        t.common.errorf("expected error to contain %q, got %v", expected_err, err)
    }
}

export function test_get_config(mutable t: &testing::T) {
    let mutable output = bytes::Buffer {}
    let err = processing_loop(mock_request(t, "getConfig", nil), &output)
    if err != nil {
        t.common.errorf("unexpected error: %v", err)
    }
    let resp_args = read_response(t, &output)
    if resp_args.length() != 1 {
        t.common.fatalf("expected 1 response arg, got %d", resp_args.length())
    }
    if not bytes::equal(resp_args[0], capabilities_json) {
        t.common.errorf("expected config %q, got %q", capabilities_json as string, resp_args[0] as string)
    }
}

export function test_sha2256(mutable t: &testing::T) {
    let test_message = "gophers eat grass" as [byte]
    let expected_digest: [byte] = [
        188, 142, 10, 214, 48, 236, 72, 143, 70, 216, 223, 205, 219, 69, 53, 29, 205, 207, 162, 6,
        14, 70, 113, 60, 251, 170, 201, 236, 119, 39, 141, 172
    ]
    let mutable output = bytes::Buffer {}
    let err = processing_loop(mock_request(t, "SHA2-256", [test_message]), &output)
    if err != nil {
        t.common.errorf("unexpected error: %v", err)
    }
    let resp_args = read_response(t, &output)
    if resp_args.length() != 1 {
        t.common.fatalf("expected 1 response arg, got %d", resp_args.length())
    }
    if not bytes::equal(resp_args[0], expected_digest) {
        t.common.errorf("expected digest %v, got %v", expected_digest, resp_args[0])
    }
}

function mock_request(mutable t: &testing::T, cmd: string, args: [[byte]]) -> io::Reader {
    t.common.helper()
    let msg_data = [cmd as [byte]].extend(args)
    let mutable buf = bytes::Buffer {}
    {
        let err = write_response(&buf, msg_data)
        if err != nil {
            t.common.fatalf("writeResponse error: %v", err)
        }
    }
    return &buf
}

function read_response(mutable t: &testing::T, reader: io::Reader) -> [[byte]] {
    let mutable num_args: uint32 = 0
    {
        let err = binary::read(reader, binary::little_endian, &num_args)
        if err != nil {
            t.common.fatalf("failed to read response args count: %v", err)
        }
    }
    let (args, err) = read_args(reader, num_args)
    if err != nil {
        t.common.fatalf("failed to read %d response args: %v", num_args, err)
    }
    return args
}
