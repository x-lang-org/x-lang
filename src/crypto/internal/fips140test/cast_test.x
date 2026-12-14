// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140test/cast_test.go
module fipstest

import crypto
import crypto.internal.fips140
import crypto.rand
import fmt
import internal.testenv
import io.fs
import os
import regexp
import slices
import strings
import testing
import crypto.internal.cryptotest
import crypto.internal.fips140.aes as _
import crypto.internal.fips140.aes.gcm as _
import crypto.internal.fips140.drbg as _
import crypto.internal.fips140.ecdh
import crypto.internal.fips140.ecdsa
import crypto.internal.fips140.ed25519
import crypto.internal.fips140.hkdf as _
import crypto.internal.fips140.hmac as _
import crypto.internal.fips140.mlkem
import crypto.internal.fips140.rsa
import crypto.internal.fips140.sha256
import crypto.internal.fips140.sha3 as _
import crypto.internal.fips140.sha512 as _
import crypto.internal.fips140.tls12 as _
import crypto.internal.fips140.tls13 as _

let mutable all_cas_ts = [
    "AES-CBC", "CTR_DRBG", "CounterKDF", "DetECDSA P-256 SHA2-512 sign", "ECDH PCT",
    "ECDSA P-256 SHA2-512 sign and verify", "ECDSA PCT", "Ed25519 sign and verify",
    "Ed25519 sign and verify PCT", "HKDF-SHA2-256", "HMAC-SHA2-256", "KAS-ECC-SSC P-256",
    "ML-DSA sign and verify PCT", "ML-DSA-44", "ML-KEM PCT", "ML-KEM PCT", "ML-KEM-768",
    "PBKDF2", "RSA sign and verify PCT", "RSASSA-PKCS-v1.5 2048-bit sign and verify",
    "SHA2-256", "SHA2-512", "TLSv1.2-SHA2-256", "TLSv1.3-SHA2-256", "cSHAKE128"
]

function init() {
    if fips140::version() == "v1.0.0" {
        all_cas_ts = slices::delete_func(all_cas_ts, function(s: string) -> boolean {
            return strings::has_prefix(s, "ML-DSA")
        })
    }
}

export function test_all_cas_ts(mutable t: &testing::T) {
    testenv::must_have_source(t)
    let cmd = testenv::command(t, testenv::go_tool_path(t), "list", "-f", "{{.Dir}}", "crypto/internal/fips140")
    let (out, err) = testenv::clean_cmd_env(cmd).combined_output()
    if err != nil {
        t.common.fatalf("go list: %v\n%s", err, out)
    }
    let fips_dir = strings::trim_space(out as string)
    t.common.logf("FIPS module directory: %s", fips_dir)
    let mutable found_cas_ts: [string] = nil
    let mutable cast_re = regexp::must_compile("fips140\\.(CAST|PCT)\\(\"([^\"]+)\"")
    {
        let err = fs::walk_dir(os::dir_fs(fips_dir), ".", function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
            if err != nil {
                return err
            }
            if d.is_dir() or not strings::has_suffix(path, ".go") {
                return nil
            }
            let mutable data: [byte] = nil
            (data, err) = os::read_file(fips_dir + "/" + path)
            if err != nil {
                return err
            }
            for m in cast_re.find_all_submatch(data, -1) {
                found_cas_ts = found_cas_ts.appending(m[2] as string)
            }
            return nil
        })
        if err != nil {
            t.common.fatalf("WalkDir: %v", err)
        }
    }
    slices::sort(found_cas_ts)
    if not slices::equal(found_cas_ts, all_cas_ts) {
        t.common.errorf("AllCASTs is out of date. Found CASTs: %#v", found_cas_ts)
    }
}

// test_conditionals causes the conditional CASTs and PCTs to be invoked.
export function test_conditionals(mutable t: &testing::T) {
    fips140v126_conditionals()
    let (mutable k_mlkem, mutable err) = mlkem::generate_key768()
    if err != nil {
        t.common.error(err)
    } else {
        k_mlkem.encapsulation_key().encapsulate()
    }
    let mutable k_dh: &ecdh::PrivateKey = nil
    (k_dh, err) = ecdh::generate_key(ecdh::p256(), rand::reader)
    if err != nil {
        t.common.error(err)
    } else {
        ecdh::ecdh(ecdh::p256(), k_dh, k_dh.public_key())
    }
    let mutable k_dsa: &ecdsa::PrivateKey = nil
    (k_dsa, err) = ecdsa::generate_key(ecdsa::p256(), rand::reader)
    if err != nil {
        t.common.error(err)
    } else {
        ecdsa::sign_deterministic(ecdsa::p256(), sha256::new, k_dsa, ([byte])::with_length(32))
    }
    let mutable k25519: &ed25519::PrivateKey = nil
    (k25519, err) = ed25519::generate_key()
    if err != nil {
        t.common.error(err)
    } else {
        ed25519::sign(k25519, ([byte])::with_length(32))
    }
    let mutable k_rsa: &rsa::PrivateKey = nil
    (k_rsa, err) = rsa::generate_key(rand::reader, 2048)
    if err != nil {
        t.common.error(err)
    } else {
        rsa::sign_pkcs1v15(k_rsa, crypto::SHA256.string(), ([byte])::with_length(32))
    }
    t.common.log("completed successfully")
}

export function test_cast_passes(mutable t: &testing::T) {
    module_status(t)
    cryptotest::must_support_fips140(t)
    let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^TestConditionals$", "-test.v")
    cmd.env = cmd.environ().appending("GODEBUG=fips140=debug")
    let (out, err) = cmd.combined_output()
    t.common.logf("running with GODEBUG=fips140=debug:\n%s", out)
    if err != nil or not strings::contains(out as string, "completed successfully") {
        t.common.errorf("TestConditionals did not complete successfully")
    }
    for name in all_cas_ts {
        t.run(name, function(mutable t: &testing::T) {
            if not strings::contains(out as string, fmt::sprintf("passed: %s\n", name)) {
                t.common.errorf("CAST/PCT %s success was not logged", name)
            } else {
                t.common.logf("CAST/PCT succeeded: %s", name)
            }
        })
    }
}

export function test_cast_failures(mutable t: &testing::T) {
    module_status(t)
    cryptotest::must_support_fips140(t)
    for name in all_cas_ts {
        t.run(name, function(mutable t: &testing::T) {
            if not testing::verbose() {
                t.parallel()
            }
            t.common.logf("Testing CAST/PCT failure...")
            let mutable cmd = testenv::command(t, testenv::executable(t), "-test.run=^TestConditionals$", "-test.v")
            let godebug = fmt::sprintf("GODEBUG=failfipscast=%s,fips140=on", name)
            cmd.env = cmd.environ().appending(godebug)
            let (out, err) = cmd.combined_output()
            t.common.logf("running with %s:\n%s", godebug, out)
            if err == nil {
                t.common.fatal("test did not fail as expected")
            }
            if strings::contains(out as string, "completed successfully") {
                t.common.errorf("CAST/PCT %s failure did not stop the program", name)
            } else if not strings::contains(out as string, "self-test failed: " + name) {
                t.common.errorf("CAST/PCT %s failure did not log the expected message", name)
            } else {
                t.common.logf("CAST/PCT %s failed as expected and caused the program to exit", name)
            }
        })
    }
}
