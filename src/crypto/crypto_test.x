// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/crypto_test.go
module crypto_test

import bytes
import crypto
import crypto.rand
import crypto.rsa
import crypto.sha256
import crypto.x509
import encoding.pem
import errors
import fmt
import internal.testenv
import io
import io.fs
import os
import path.filepath
import regexp
import strings
import testing

struct MessageSignerOnly {
    k: &rsa::PrivateKey,
}

export function (mutable s: &MessageSignerOnly).public() -> crypto::PublicKey {
    return s.k.public()
}

export function (s: &MessageSignerOnly).sign(_: io::Reader, _: [byte], _: crypto::SignerOpts) -> ([byte], Error) {
    return (nil, errors::new("unimplemented"))
}

export function (mutable s: &MessageSignerOnly).sign_message(rand: io::Reader, msg: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
    let h = opts.hash_func().new()
    h.write(msg)
    let digest = h.sum(nil)
    return s.k.sign(rand, digest, opts)
}

export function test_sign_message(mutable t: &testing::T) {
    let (block, _) = pem::decode(strings::replace_all("-----BEGIN RSA TESTING KEY-----\nMIIEowIBAAKCAQEAsPnoGUOnrpiSqt4XynxA+HRP7S+BSObI6qJ7fQAVSPtRkqso\ntWxQYLEYzNEx5ZSHTGypibVsJylvCfuToDTfMul8b/CZjP2Ob0LdpYrNH6l5hvFE\n89FU1nZQF15oVLOpUgA7wGiHuEVawrGfey92UE68mOyUVXGweJIVDdxqdMoPvNNU\nl86BU02vlBiESxOuox+dWmuVV7vfYZ79Toh/LUK43YvJh+rhv4nKuF7iHjVjBd9s\nB6iDjj70HFldzOQ9r8SRI+9NirupPTkF5AKNe6kUhKJ1luB7S27ZkvB3tSTT3P59\n3VVJvnzOjaA1z6Cz+4+eRvcysqhrRgFlwI9TEwIDAQABAoIBAEEYiyDP29vCzx/+\ndS3LqnI5BjUuJhXUnc6AWX/PCgVAO+8A+gZRgvct7PtZb0sM6P9ZcLrweomlGezI\nFrL0/6xQaa8bBr/ve/a8155OgcjFo6fZEw3Dz7ra5fbSiPmu4/b/kvrg+Br1l77J\naun6uUAs1f5B9wW+vbR7tzbT/mxaUeDiBzKpe15GwcvbJtdIVMa2YErtRjc1/5B2\nBGVXyvlJv0SIlcIEMsHgnAFOp1ZgQ08aDzvilLq8XVMOahAhP1O2A3X8hKdXPyrx\nIVWE9bS9ptTo+eF6eNl+d7htpKGEZHUxinoQpWEBTv+iOoHsVunkEJ3vjLP3lyI/\nfY0NQ1ECgYEA3RBXAjgvIys2gfU3keImF8e/TprLge1I2vbWmV2j6rZCg5r/AS0u\npii5CvJ5/T5vfJPNgPBy8B/yRDs+6PJO1GmnlhOkG9JAIPkv0RBZvR0PMBtbp6nT\nY3yo1lwamBVBfY6rc0sLTzosZh2aGoLzrHNMQFMGaauORzBFpY5lU50CgYEAzPHl\nu5DI6Xgep1vr8QvCUuEesCOgJg8Yh1UqVoY/SmQh6MYAv1I9bLGwrb3WW/7kqIoD\nfj0aQV5buVZI2loMomtU9KY5SFIsPV+JuUpy7/+VE01ZQM5FdY8wiYCQiVZYju9X\nWz5LxMNoz+gT7pwlLCsC4N+R8aoBk404aF1gum8CgYAJ7VTq7Zj4TFV7Soa/T1eE\nk9y8a+kdoYk3BASpCHJ29M5R2KEA7YV9wrBklHTz8VzSTFTbKHEQ5W5csAhoL5Fo\nqoHzFFi3Qx7MHESQb9qHyolHEMNx6QdsHUn7rlEnaTTyrXh3ifQtD6C0yTmFXUIS\nCW9wKApOrnyKJ9nI0HcuZQKBgQCMtoV6e9VGX4AEfpuHvAAnMYQFgeBiYTkBKltQ\nXwozhH63uMMomUmtSG87Sz1TmrXadjAhy8gsG6I0pWaN7QgBuFnzQ/HOkwTm+qKw\nAsrZt4zeXNwsH7QXHEJCFnCmqw9QzEoZTrNtHJHpNboBuVnYcoueZEJrP8OnUG3r\nUjmopwKBgAqB2KYYMUqAOvYcBnEfLDmyZv9BTVNHbR2lKkMYqv5LlvDaBxVfilE0\n2riO4p6BaAdvzXjKeRrGNEKoHNBpOSfYCOM16NjL8hIZB1CaV3WbT5oY+jp7Mzd5\n7d56RZOE+ERK2uz/7JX9VSsM/LbH9pJibd4e8mikDS9ntciqOH/3\n-----END RSA TESTING KEY-----", "TESTING KEY", "PRIVATE KEY") as [byte])
    let (mutable k, _) = x509::parse_pkcs1_private_key(block.bytes)
    let msg = "hello :)" as [byte]
    let h = crypto::SHA256.new()
    h.write(msg)
    let digest = h.sum(nil)
    let (mutable sig, mutable err) = crypto::sign_message(k, rand::reader, msg, &rsa::PSSOptions { hash: crypto::SHA256 })
    if err != nil {
        t.common.fatalf("SignMessage failed with Signer: %s", err)
    }
    {
        let err = rsa::verify_pss(&k.public_key, crypto::SHA256, digest, sig, nil)
        if err != nil {
            t.common.errorf("VerifyPSS failed for Signer signature: %s", err)
        }
    }
    (sig, err) = crypto::sign_message(&MessageSignerOnly { k: k }, rand::reader, msg, &rsa::PSSOptions { hash: crypto::SHA256 })
    if err != nil {
        t.common.fatalf("SignMessage failed with MessageSigner: %s", err)
    }
    {
        let err = rsa::verify_pss(&k.public_key, crypto::SHA256, digest, sig, nil)
        if err != nil {
            t.common.errorf("VerifyPSS failed for MessageSigner signature: %s", err)
        }
    }
}

export function test_disallowed_assembly_instructions(mutable t: &testing::T) {
    let boring_sig_path = filepath::join("internal", "boring", "sig")
    let (mutable matcher, err) = regexp::compile("(^|;)\\s(BYTE|WORD)\\s")
    if err != nil {
        t.common.fatal(err)
    }
    {
        let err = filepath::walk_dir(filepath::join(testenv::goroot(t), "src/crypto"), function(path: string, d: fs::DirEntry, mutable err: Error) -> Error {
            if err != nil {
                t.common.fatal(err)
            }
            if d.is_dir() or not strings::has_suffix(path, ".s") {
                return nil
            }
            if strings::contains(path, boring_sig_path) {
                return nil
            }
            let mutable f: [byte] = nil
            (f, err) = os::read_file(path)
            if err != nil {
                t.common.fatal(err)
            }
            let mutable i = 1
            for line in bytes::lines(f) {
                if matcher.match(line) {
                    t.common.errorf("%s:%d assembly contains BYTE or WORD instruction (%q)", path, i, line as string)
                }
                i += 1
            }
            return nil
        })
        if err != nil {
            t.common.fatal(err)
        }
    }
}

export function test_register_hash_limits(mutable t: &testing::T) {
    for h in [0, 21, crypto::MLDSA_MU] {
        t.run(fmt::sprintf("h=%d", h), function(mutable t: &testing::T) {
            defer function() {
                {
                    let r = recover()
                    if r == nil {
                        t.common.errorf("RegisterHash did not panic for %v", h)
                    }
                }
            }()
            crypto::register_hash(h, sha256::new)
        })
    }
}

export function test_mldsa_mu(mutable t: &testing::T) {
    let h = crypto::MLDSA_MU
    {
        let got = h.size()
        if got != 64 {
            t.common.errorf("MLDSAMu.Size() = %d, want 64", got)
        }
    }
    {
        let got = h.string()
        if got != "ML-DSA μ message representative" {
            t.common.errorf("MLDSAMu.String() = %q", got)
        }
    }
    if h.available() {
        t.common.errorf("MLDSAMu.Available() = true, want false")
    }
    {
        let got = h.hash_func()
        if got != h {
            t.common.errorf("MLDSAMu.HashFunc() = %v, want itself", got)
        }
    }
    function() {
        defer function() {
            {
                let r = recover()
                if r == nil {
                    t.common.errorf("MLDSAMu.New() did not panic")
                }
            }
        }()
        _ = h.new()
    }()
}
