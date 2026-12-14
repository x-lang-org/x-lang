// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !fips140v1.0

// Translated from go1.27.5 src/crypto/internal/fips140test/acvp_mldsa_test.go
module fipstest

import crypto.internal.fips140.mldsa
import fmt

function init() {
    commands["ML-DSA-44/keyGen"] = cmd_ml_dsa_key_gen_aft(mldsa::new_private_key44)
    commands["ML-DSA-65/keyGen"] = cmd_ml_dsa_key_gen_aft(mldsa::new_private_key65)
    commands["ML-DSA-87/keyGen"] = cmd_ml_dsa_key_gen_aft(mldsa::new_private_key87)
    commands["ML-DSA-44/sigGen"] = cmd_ml_dsa_sig_gen_aft()
    commands["ML-DSA-65/sigGen"] = cmd_ml_dsa_sig_gen_aft()
    commands["ML-DSA-87/sigGen"] = cmd_ml_dsa_sig_gen_aft()
    commands["ML-DSA-44/sigVer"] = cmd_ml_dsa_sig_ver_aft(mldsa::new_public_key44)
    commands["ML-DSA-65/sigVer"] = cmd_ml_dsa_sig_ver_aft(mldsa::new_public_key65)
    commands["ML-DSA-87/sigVer"] = cmd_ml_dsa_sig_ver_aft(mldsa::new_public_key87)
}

function cmd_ml_dsa_key_gen_aft(key_gen: ([byte]) -> (&mldsa::PrivateKey, Error)) -> Command {
    return Command { required_args: 1, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let seed = args[0]
        let (mutable sk, err) = key_gen(seed)
        if err != nil {
            return (nil, fmt::errorf("generating ML-DSA 44 private key: %w", err))
        }
        return ([sk.public_key().bytes(), mldsa::testing_only_private_key_semi_expanded_bytes(sk)], nil)
    } }
}

function cmd_ml_dsa_sig_gen_aft() -> Command {
    return Command { required_args: 5, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let sk_smi_expanded = args[0]
        let message = args[1]
        let randomizer = args[2]
        let context = args[3] as string
        let mu = args[4]
        let (sk, mutable err) = mldsa::testing_only_new_private_key_from_semi_expanded(sk_smi_expanded)
        if err != nil {
            return (nil, fmt::errorf("making ML-DSA private key from semi-expanded form: %w", err))
        }
        let have_message = message.length() != 0
        let have_randomizer = randomizer.length() != 0
        let have_mu = mu.length() != 0
        let mutable sig: [byte] = nil
        if have_message and not have_randomizer and not have_mu {
            (sig, err) = mldsa::sign_deterministic(sk, message, context)
        } else if have_message and have_randomizer and not have_mu {
            (sig, err) = mldsa::testing_only_sign_with_random(sk, message, context, randomizer)
        } else if not have_message and not have_randomizer and have_mu {
            (sig, err) = mldsa::sign_external_mu_deterministic(sk, mu)
        } else if not have_message and have_randomizer and have_mu {
            (sig, err) = mldsa::testing_only_sign_external_mu_with_random(sk, mu, randomizer)
        } else {
            return (nil, fmt::errorf("unsupported ML-DSA sigGen args: have message=%v have randomizer=%v haveMu=%v haveContext=%v", have_message, have_randomizer, have_mu, context.length() != 0))
        }
        if err != nil {
            return (nil, fmt::errorf("creating deterministic ML-DSA signature: %w", err))
        }
        return ([sig], nil)
    } }
}

function cmd_ml_dsa_sig_ver_aft(pub_key: ([byte]) -> (&mldsa::PublicKey, Error)) -> Command {
    return Command { required_args: 5, handler: function(args: [[byte]]) -> ([[byte]], Error) {
        let pk_raw = args[0]
        let message = args[1]
        let signature = args[2]
        let context = args[3] as string
        let mu = args[4]
        let (pk, mutable err) = pub_key(pk_raw)
        if err != nil {
            return (nil, fmt::errorf("loading ML-DSA public key: %w", err))
        }
        let have_message = message.length() != 0
        let have_mu = mu.length() != 0
        if have_message and not have_mu {
            err = mldsa::verify(pk, message, signature, context)
        } else if not have_message and have_mu {
            err = mldsa::verify_external_mu(pk, mu, signature)
        } else {
            return (nil, fmt::errorf("unsupported ML-DSA sigVer args: have message=%v haveMu=%v haveContext=%v", have_message, have_mu, context.length() != 0))
        }
        if err != nil {
            return ([[0]], nil)
        }
        return ([[1]], nil)
    } }
}
