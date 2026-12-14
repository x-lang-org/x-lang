// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/mlkem/mlkem_wycheproof_test.go
module mlkem_test

import bytes
import crypto.internal.cryptotest.wycheproof
import crypto.internal.fips140.mlkem
import crypto.mlkem as .
import crypto.mlkem.mlkemtest
import testing

export function test_key_gen_wycheproof(mutable t: &testing::T) {
    for file in ["mlkem_768_keygen_seed_test.json", "mlkem_1024_keygen_seed_test.json"] {
        let mutable testdata = wycheproof::MlkemKeygenSeedTestSchemaJson {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    run_key_gen_test(t, tg.parameter_set, tv)
                })
            }
        }
    }
}

function run_key_gen_test(mutable t: &testing::T, param_set: wycheproof::MLKEMKeyGenTestGroupParameterSet, tv: wycheproof::MLKEMKeyGenTestGroupTestsElem) {
    t.common.helper()
    let seed = wycheproof::must_decode_hex(tv.seed)
    let expected_ek = wycheproof::must_decode_hex(tv.ek)
    let expected_dk = wycheproof::must_decode_hex(tv.dk)
    when param_set is {
        wycheproof::MLKEM_KEY_GEN_TEST_GROUP_PARAMETER_SET_MLKEM768 => {
            let (mutable dk, mutable err) = mlkem::new_decapsulation_key768(seed)
            if err != nil {
                if tv.result == "valid" {
                    t.common.fatalf("NewDecapsulationKey768: %v", err)
                }
                return
            }
            if not bytes::equal(dk.bytes(), seed) {
                t.common.errorf("decapsulation key seed roundtrip mismatch")
            }
            let mutable ek = dk.encapsulation_key()
            if not bytes::equal(ek.bytes(), expected_ek) {
                t.common.errorf("encapsulation key mismatch")
            }
            if not bytes::equal(mlkem::testing_only_expanded_bytes768(dk), expected_dk) {
                t.common.errorf("expanded decapsulation key mismatch")
            }
            let mutable ek2: &mlkem::EncapsulationKey768 = nil
            (ek2, err) = mlkem::new_encapsulation_key768(expected_ek)
            if err != nil {
                t.common.fatalf("NewEncapsulationKey768: %v", err)
            }
            if not bytes::equal(ek2.bytes(), expected_ek) {
                t.common.errorf("encapsulation key roundtrip mismatch")
            }
            let (k, c) = ek.encapsulate()
            let mutable k2: [byte] = nil
            (k2, err) = dk.decapsulate(c)
            if err != nil {
                t.common.fatalf("Decapsulate: %v", err)
            }
            if not bytes::equal(k, k2) {
                t.common.errorf("encaps/decaps roundtrip key mismatch")
            }
        }
        wycheproof::MLKEM_KEY_GEN_TEST_GROUP_PARAMETER_SET_MLKEM1024 => {
            let (mutable dk, mutable err) = mlkem::new_decapsulation_key1024(seed)
            if err != nil {
                if tv.result == "valid" {
                    t.common.fatalf("NewDecapsulationKey1024: %v", err)
                }
                return
            }
            if not bytes::equal(dk.bytes(), seed) {
                t.common.errorf("decapsulation key seed roundtrip mismatch")
            }
            let mutable ek = dk.encapsulation_key()
            if not bytes::equal(ek.bytes(), expected_ek) {
                t.common.errorf("encapsulation key mismatch")
            }
            if not bytes::equal(mlkem::testing_only_expanded_bytes1024(dk), expected_dk) {
                t.common.errorf("expanded decapsulation key mismatch")
            }
            let mutable ek2: &mlkem::EncapsulationKey1024 = nil
            (ek2, err) = mlkem::new_encapsulation_key1024(expected_ek)
            if err != nil {
                t.common.fatalf("NewEncapsulationKey1024: %v", err)
            }
            if not bytes::equal(ek2.bytes(), expected_ek) {
                t.common.errorf("encapsulation key roundtrip mismatch")
            }
            let (k, c) = ek.encapsulate()
            let mutable k2: [byte] = nil
            (k2, err) = dk.decapsulate(c)
            if err != nil {
                t.common.fatalf("Decapsulate: %v", err)
            }
            if not bytes::equal(k, k2) {
                t.common.errorf("encaps/decaps roundtrip key mismatch")
            }
        }
        _ => {
            t.common.fatalf("parameter set %s unsupported", param_set)
        }
    }
}

export function test_mlkem_encaps_wycheproof(mutable t: &testing::T) {
    for file in ["mlkem_768_encaps_test.json", "mlkem_1024_encaps_test.json"] {
        let mutable testdata = wycheproof::MlkemEncapsTestSchemaJson {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    run_encaps_test(t, tg.parameter_set, tv)
                })
            }
        }
    }
}

function run_encaps_test(mutable t: &testing::T, param_set: wycheproof::MLKEMEncapsTestGroupParameterSet, tv: wycheproof::MLKEMEncapsTestGroupTestsElem) {
    t.common.helper()
    let should_pass = wycheproof::should_pass(t, tv.result, tv.flags, nil)
    let ek_bytes = wycheproof::must_decode_hex(tv.ek)
    let m = wycheproof::must_decode_hex(tv.m)
    let expected_c = wycheproof::must_decode_hex(tv.c)
    let expected_k = wycheproof::must_decode_hex(tv.k)
    when param_set is {
        wycheproof::MLKEM_ENCAPS_TEST_GROUP_PARAMETER_SET_MLKEM768 => {
            let (mutable ek, mutable err) = new_encapsulation_key768(ek_bytes)
            if err != nil {
                if should_pass {
                    t.common.fatalf("NewEncapsulationKey768: %v", err)
                }
                return
            }
            if not bytes::equal(ek.bytes(), ek_bytes) {
                t.common.errorf("encapsulation key roundtrip mismatch")
            }
            let mutable k: [byte] = nil
            let mutable c: [byte] = nil
            (k, c, err) = mlkemtest::encapsulate768(ek, m)
            if err != nil {
                if should_pass {
                    t.common.fatalf("Encapsulate768: %v", err)
                }
                return
            }
            if not should_pass {
                t.common.errorf("Encapsulate768 unexpectedly succeeded")
                return
            }
            if not bytes::equal(c, expected_c) {
                t.common.errorf("ciphertext mismatch")
            }
            if not bytes::equal(k, expected_k) {
                t.common.errorf("shared key mismatch")
            }
        }
        wycheproof::MLKEM_ENCAPS_TEST_GROUP_PARAMETER_SET_MLKEM1024 => {
            let (mutable ek, mutable err) = new_encapsulation_key1024(ek_bytes)
            if err != nil {
                if should_pass {
                    t.common.fatalf("NewEncapsulationKey1024: %v", err)
                }
                return
            }
            if not bytes::equal(ek.bytes(), ek_bytes) {
                t.common.errorf("encapsulation key roundtrip mismatch")
            }
            let mutable k: [byte] = nil
            let mutable c: [byte] = nil
            (k, c, err) = mlkemtest::encapsulate1024(ek, m)
            if err != nil {
                if should_pass {
                    t.common.fatalf("Encapsulate1024: %v", err)
                }
                return
            }
            if not should_pass {
                t.common.errorf("Encapsulate1024 unexpectedly succeeded")
                return
            }
            if not bytes::equal(c, expected_c) {
                t.common.errorf("ciphertext mismatch")
            }
            if not bytes::equal(k, expected_k) {
                t.common.errorf("shared key mismatch")
            }
        }
        _ => {
            t.common.fatalf("parameter set %s unsupported", param_set)
        }
    }
}

export function test_mlkem_decaps_wycheproof(mutable t: &testing::T) {
    for file in ["mlkem_768_test.json", "mlkem_1024_test.json"] {
        let mutable testdata = wycheproof::MlkemTestSchemaJson {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    run_decaps_test(t, tg.parameter_set, tv)
                })
            }
        }
    }
}

function run_decaps_test(mutable t: &testing::T, param_set: wycheproof::MLKEMTestGroupParameterSet, tv: wycheproof::MLKEMTestGroupTestsElem) {
    t.common.helper()
    let should_pass = wycheproof::should_pass(t, tv.result, tv.flags, nil)
    let seed = wycheproof::must_decode_hex(tv.seed)
    let ciphertext = wycheproof::must_decode_hex(tv.c)
    let expected_k = wycheproof::must_decode_hex(tv.k)
    when param_set is {
        wycheproof::MLKEM_TEST_GROUP_PARAMETER_SET_MLKEM768 => {
            let (mutable dk, mutable err) = new_decapsulation_key768(seed)
            if err != nil {
                if should_pass {
                    t.common.fatalf("NewDecapsulationKey768: %v", err)
                }
                return
            }
            if not bytes::equal(dk.bytes(), seed) {
                t.common.errorf("decapsulation key seed roundtrip mismatch")
            }
            if tv.ek != nil {
                let expected_ek = wycheproof::must_decode_hex(*tv.ek)
                if not bytes::equal(dk.encapsulation_key().bytes(), expected_ek) {
                    t.common.errorf("encapsulation key mismatch")
                }
            }
            let mutable k: [byte] = nil
            (k, err) = dk.decapsulate(ciphertext)
            if err != nil {
                if should_pass {
                    t.common.fatalf("Decapsulate: %v", err)
                }
                return
            }
            if should_pass {
                if not bytes::equal(k, expected_k) {
                    t.common.errorf("shared key mismatch: got %x, want %x", k, expected_k)
                }
                let (k_fresh, c_fresh) = dk.encapsulation_key().encapsulate()
                let (k_rt, err) = dk.decapsulate(c_fresh)
                if err != nil {
                    t.common.fatalf("Decapsulate of fresh ciphertext: %v", err)
                }
                if not bytes::equal(k_fresh, k_rt) {
                    t.common.errorf("encaps/decaps roundtrip key mismatch")
                }
            }
        }
        wycheproof::MLKEM_TEST_GROUP_PARAMETER_SET_MLKEM1024 => {
            let (mutable dk, mutable err) = new_decapsulation_key1024(seed)
            if err != nil {
                if should_pass {
                    t.common.fatalf("NewDecapsulationKey1024: %v", err)
                }
                return
            }
            if not bytes::equal(dk.bytes(), seed) {
                t.common.errorf("decapsulation key seed roundtrip mismatch")
            }
            if tv.ek != nil {
                let expected_ek = wycheproof::must_decode_hex(*tv.ek)
                if not bytes::equal(dk.encapsulation_key().bytes(), expected_ek) {
                    t.common.errorf("encapsulation key mismatch")
                }
            }
            let mutable k: [byte] = nil
            (k, err) = dk.decapsulate(ciphertext)
            if err != nil {
                if should_pass {
                    t.common.fatalf("Decapsulate: %v", err)
                }
                return
            }
            if should_pass {
                if not bytes::equal(k, expected_k) {
                    t.common.errorf("shared key mismatch: got %x, want %x", k, expected_k)
                }
                let (k_fresh, c_fresh) = dk.encapsulation_key().encapsulate()
                let (k_rt, err) = dk.decapsulate(c_fresh)
                if err != nil {
                    t.common.fatalf("Decapsulate of fresh ciphertext: %v", err)
                }
                if not bytes::equal(k_fresh, k_rt) {
                    t.common.errorf("encaps/decaps roundtrip key mismatch")
                }
            }
        }
        _ => {
            t.common.fatalf("parameter set %s unsupported", param_set)
        }
    }
}

export function test_mlkem_semi_expanded_decaps_wycheproof(mutable t: &testing::T) {
    for file in ["mlkem_768_semi_expanded_decaps_test.json", "mlkem_1024_semi_expanded_decaps_test.json"] {
        let mutable testdata = wycheproof::MlkemSemiExpandedDecapsTestSchemaJson {}
        wycheproof::load_vector_file(t, file, &testdata)
        for tg in testdata.test_groups {
            for tv in tg.tests {
                t.run(wycheproof::test_name(file, tv), function(mutable t: &testing::T) {
                    t.parallel()
                    run_semi_expanded_decaps_test(t, tg.parameter_set, tv)
                })
            }
        }
    }
}

function run_semi_expanded_decaps_test(mutable t: &testing::T, param_set: wycheproof::MLKEMDecapsTestGroupParameterSet, tv: wycheproof::MLKEMDecapsTestGroupTestsElem) {
    t.common.helper()
    let should_pass = wycheproof::should_pass(t, tv.result, tv.flags, nil)
    let dk_bytes = wycheproof::must_decode_hex(tv.dk)
    let ciphertext = wycheproof::must_decode_hex(tv.c)
    when param_set is {
        wycheproof::MLKEM_DECAPS_TEST_GROUP_PARAMETER_SET_MLKEM768 => {
            let (mutable dk, mutable err) = mlkem::testing_only_new_decapsulation_key768(dk_bytes)
            if err != nil {
                if should_pass {
                    t.common.fatalf("TestingOnlyNewDecapsulationKey768: %v", err)
                }
                return
            }
            if not bytes::equal(mlkem::testing_only_expanded_bytes768(dk), dk_bytes) {
                t.common.errorf("expanded decapsulation key roundtrip mismatch")
            }
            {
                let want = wycheproof::must_decode_hex(tv.ek)
                if not bytes::equal(dk.encapsulation_key().bytes(), want) {
                    t.common.errorf("encapsulation key mismatch:\n got: %x\nwant: %x", dk.encapsulation_key().bytes(), want)
                }
            }
            let mutable k: [byte] = nil
            (k, err) = dk.decapsulate(ciphertext)
            if err != nil {
                if should_pass {
                    t.common.fatalf("Decapsulate: %v", err)
                }
                return
            }
            if not should_pass {
                t.common.errorf("Decapsulate unexpectedly succeeded")
                return
            }
            if tv.k == nil {
                t.common.fatalf("Decapsulate succeeded but test vector has no expected K")
            }
            {
                let want = wycheproof::must_decode_hex(*tv.k)
                if not bytes::equal(k, want) {
                    t.common.errorf("shared key mismatch:\n got: %x\nwant: %x", k, want)
                }
            }
        }
        wycheproof::MLKEM_DECAPS_TEST_GROUP_PARAMETER_SET_MLKEM1024 => {
            let (mutable dk, mutable err) = mlkem::testing_only_new_decapsulation_key1024(dk_bytes)
            if err != nil {
                if should_pass {
                    t.common.fatalf("TestingOnlyNewDecapsulationKey1024: %v", err)
                }
                return
            }
            if not bytes::equal(mlkem::testing_only_expanded_bytes1024(dk), dk_bytes) {
                t.common.errorf("expanded decapsulation key roundtrip mismatch")
            }
            {
                let want = wycheproof::must_decode_hex(tv.ek)
                if not bytes::equal(dk.encapsulation_key().bytes(), want) {
                    t.common.errorf("encapsulation key mismatch:\n got: %x\nwant: %x", dk.encapsulation_key().bytes(), want)
                }
            }
            let mutable k: [byte] = nil
            (k, err) = dk.decapsulate(ciphertext)
            if err != nil {
                if should_pass {
                    t.common.fatalf("Decapsulate: %v", err)
                }
                return
            }
            if not should_pass {
                t.common.errorf("Decapsulate unexpectedly succeeded")
                return
            }
            if tv.k == nil {
                t.common.fatalf("Decapsulate succeeded but test vector has no expected K")
            }
            {
                let want = wycheproof::must_decode_hex(*tv.k)
                if not bytes::equal(k, want) {
                    t.common.errorf("shared key mismatch:\n got: %x\nwant: %x", k, want)
                }
            }
        }
        _ => {
            t.common.fatalf("parameter set %s unsupported", param_set)
        }
    }
}
