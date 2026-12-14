// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/ecdsa/ecdsa_test.go
module ecdsa_test

import bufio
import bytes
import compress.bzip2
import crypto
import crypto.ecdsa as .
import crypto.elliptic
import crypto.internal.cryptotest
import crypto.internal.fips140.ecdsa
import crypto.rand
import crypto.sha1
import crypto.sha256
import crypto.sha512
import crypto.x509
import encoding.hex
import encoding.json
import fmt
import hash
import io
import math.big
import os
import strings
import testing
import "golang.org/x/crypto/cryptobyte"
import "golang.org/x/crypto/cryptobyte/asn1"
import crypto.ecdh

function test_all_curves(t: &testing::T, f: (&testing::T, elliptic::Curve) -> unit) {
    let mutable tests: [struct { name: string, curve: elliptic::Curve }] = [
        struct { name: string, curve: elliptic::Curve } { name: "P256", curve: elliptic::p256() },
        struct { name: string, curve: elliptic::Curve } { name: "P224", curve: elliptic::p224() },
        struct { name: string, curve: elliptic::Curve } { name: "P384", curve: elliptic::p384() },
        struct { name: string, curve: elliptic::Curve } { name: "P521", curve: elliptic::p521() },
        struct { name: string, curve: elliptic::Curve } { name: "P256/Generic", curve: generic_params_for_curve(elliptic::p256()) }
    ]
    if testing::short() {
        tests = tests[..<1]
    }
    for test in tests {
        let curve = test.curve
        cryptotest::test_all_implementations(t, "ecdsa", function(mutable t: &testing::T) {
            t.run(test.name, function(mutable t: &testing::T) {
                t.parallel()
                f(t, curve)
            })
        })
    }
}

// generic_params_for_curve returns the dereferenced CurveParams for
// the specified curve. This is used to avoid the logic for
// upgrading a curve to its specific implementation, forcing
// usage of the generic implementation.
function generic_params_for_curve(c: elliptic::Curve) -> &elliptic::CurveParams {
    let mutable d = *c.params()
    return &d
}

export function test_key_generation(t: &testing::T) {
    test_all_curves(t, test_key_generation_inner)
}

function test_key_generation_inner(mutable t: &testing::T, c: elliptic::Curve) {
    let (priv, err) = generate_key(c, rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    if not c.is_on_curve(priv.public_key.x, priv.public_key.y) {
        t.common.errorf("public key invalid: %s", err)
    }
}

export function test_sign_and_verify(t: &testing::T) {
    test_all_curves(t, test_sign_and_verify_inner)
}

function test_sign_and_verify_inner(mutable t: &testing::T, c: elliptic::Curve) {
    let (mutable priv, _) = generate_key(c, rand::reader)
    let mutable hashed = "testing" as [byte]
    let (r, s, err) = sign(rand::reader, priv, hashed)
    if err != nil {
        t.common.errorf("error signing: %s", err)
        return
    }
    if not verify(&priv.public_key, hashed, r, s) {
        t.common.errorf("Verify failed")
    }
    hashed[0] ^= 0xff
    if verify(&priv.public_key, hashed, r, s) {
        t.common.errorf("Verify always works!")
    }
}

export function test_sign_and_verify_asn1(t: &testing::T) {
    test_all_curves(t, test_sign_and_verify_asn1_inner)
}

export function test_empty_hash_rejection(t: &testing::T) {
    test_all_curves(t, test_empty_hash_rejection_inner)
}

function test_empty_hash_rejection_inner(mutable t: &testing::T, c: elliptic::Curve) {
    let (mutable priv, err) = generate_key(c, rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    t.run("SignASN1", function(mutable t: &testing::T) {
        let (_, mutable err) = sign_asn1(rand::reader, priv, nil)
        if err == nil {
            t.common.fatal("SignASN1 with nil hash should fail")
        }
        if not strings::contains(err.error(), "cannot be empty") {
            t.common.errorf("unexpected error: %v", err)
        }
        (_, err) = sign_asn1(rand::reader, priv, [])
        if err == nil {
            t.common.fatal("SignASN1 with empty hash should fail")
        }
        if not strings::contains(err.error(), "cannot be empty") {
            t.common.errorf("unexpected error: %v", err)
        }
    })
    t.run("Sign", function(mutable t: &testing::T) {
        let (_, mutable err) = priv.sign(rand::reader, nil, nil)
        if err == nil {
            t.common.fatal("Sign with nil hash should fail")
        }
        if not strings::contains(err.error(), "cannot be empty") {
            t.common.errorf("unexpected error: %v", err)
        }
        (_, err) = priv.sign(rand::reader, [], nil)
        if err == nil {
            t.common.fatal("Sign with empty hash should fail")
        }
        if not strings::contains(err.error(), "cannot be empty") {
            t.common.errorf("unexpected error: %v", err)
        }
    })
    t.run("SignDeterministic", function(mutable t: &testing::T) {
        {
            let (_, err) = priv.sign(nil, nil, nil)
            if err == nil {
                t.common.error("deterministic Sign with nil hash should fail")
            }
        }
        {
            let (_, err) = priv.sign(nil, [], nil)
            if err == nil {
                t.common.error("deterministic Sign with empty hash should fail")
            }
        }
    })
    t.run("VerifyASN1", function(mutable t: &testing::T) {
        let hash = "test hash" as [byte]
        let (sig, err) = sign_asn1(rand::reader, priv, hash)
        if err != nil {
            t.common.fatal(err)
        }
        if verify_asn1(&priv.public_key, nil, sig) {
            t.common.error("VerifyASN1 with nil hash should return false")
        }
        if verify_asn1(&priv.public_key, [], sig) {
            t.common.error("VerifyASN1 with empty hash should return false")
        }
    })
}

function test_sign_and_verify_asn1_inner(mutable t: &testing::T, c: elliptic::Curve) {
    let (mutable priv, _) = generate_key(c, rand::reader)
    let mutable hashed = "testing" as [byte]
    let (sig, err) = sign_asn1(rand::reader, priv, hashed)
    if err != nil {
        t.common.errorf("error signing: %s", err)
        return
    }
    if not verify_asn1(&priv.public_key, hashed, sig) {
        t.common.errorf("VerifyASN1 failed")
    }
    hashed[0] ^= 0xff
    if verify_asn1(&priv.public_key, hashed, sig) {
        t.common.errorf("VerifyASN1 always works!")
    }
}

export function test_sign_hash_length(t: &testing::T) {
    test_all_curves(t, test_sign_hash_length_inner)
}

function test_sign_hash_length_inner(mutable t: &testing::T, c: elliptic::Curve) {
    let (mutable priv, err) = generate_key(c, rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let digest = sha256::sum256("message" as [byte])
    {
        let (_, err) = priv.sign(rand::reader, digest[..], nil)
        if err != nil {
            t.common.errorf("Sign with nil opts: %v", err)
        }
    }
    {
        let (_, err) = priv.sign(rand::reader, digest[..], crypto::SHA256)
        if err != nil {
            t.common.errorf("Sign with matching hash: %v", err)
        }
    }
    {
        let (_, err) = priv.sign(rand::reader, digest[..], crypto::SHA384)
        if err == nil {
            t.common.error("Sign with mismatched hash length should fail")
        }
    }
    {
        let (_, err) = priv.sign(rand::reader, digest[..<digest.length() - 1], crypto::SHA256)
        if err == nil {
            t.common.error("Sign with short digest should fail")
        }
    }
    {
        let (_, err) = priv.sign(rand::reader, nil, crypto::SHA256)
        if err == nil {
            t.common.error("Sign with empty digest should fail")
        }
    }
    {
        let (_, err) = priv.sign(rand::reader, digest[..], 0 as crypto::Hash)
        if err == nil {
            t.common.error("Sign with crypto.Hash(0) should fail")
        }
    }
}

export function test_nonce_safety(t: &testing::T) {
    test_all_curves(t, test_nonce_safety_inner)
}

function test_nonce_safety_inner(mutable t: &testing::T, c: elliptic::Curve) {
    let (priv, _) = generate_key(c, rand::reader)
    let mutable hashed = "testing" as [byte]
    let (mutable r0, mutable s0, mutable err) = sign(zero_reader, priv, hashed)
    if err != nil {
        t.common.errorf("error signing: %s", err)
        return
    }
    hashed = "testing..." as [byte]
    let mutable r1: &big::Int = nil
    let mutable s1: &big::Int = nil
    (r1, s1, err) = sign(zero_reader, priv, hashed)
    if err != nil {
        t.common.errorf("error signing: %s", err)
        return
    }
    if s0.cmp(s1) == 0 {
        t.common.errorf("the signatures on two different messages were the same")
    }
    if r0.cmp(r1) == 0 {
        t.common.errorf("the nonce used for two different messages was the same")
    }
}

type ReaderFunc = ([byte]) -> (integer, Error)

export function (f: ReaderFunc).read(b: [byte]) -> (integer, Error) {
    return f(b)
}

let zero_reader = function(b: [byte]) -> (integer, Error) {
    b.clear()
    return (b.length(), nil)
} as ReaderFunc

export function test_indcca(t: &testing::T) {
    test_all_curves(t, test_indcca_inner)
}

function test_indcca_inner(mutable t: &testing::T, c: elliptic::Curve) {
    let (priv, _) = generate_key(c, rand::reader)
    let hashed = "testing" as [byte]
    let (mutable r0, mutable s0, mutable err) = sign(rand::reader, priv, hashed)
    if err != nil {
        t.common.errorf("error signing: %s", err)
        return
    }
    let mutable r1: &big::Int = nil
    let mutable s1: &big::Int = nil
    (r1, s1, err) = sign(rand::reader, priv, hashed)
    if err != nil {
        t.common.errorf("error signing: %s", err)
        return
    }
    if s0.cmp(s1) == 0 {
        t.common.errorf("two signatures of the same message produced the same result")
    }
    if r0.cmp(r1) == 0 {
        t.common.errorf("two signatures of the same message produced the same nonce")
    }
}

function from_hex(s: string) -> &big::Int {
    let (r, ok) = (&big::Int {}).set_string(s, 16)
    if not ok {
        panic("bad hex")
    }
    return r
}

export function test_vectors(t: &testing::T) {
    cryptotest::test_all_implementations(t, "ecdsa", test_vectors_inner)
}

function test_vectors_inner(mutable t: &testing::T) {
    if testing::short() {
        return
    }
    let (f, err) = os::open("testdata/SigVer.rsp.bz2")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable buf = bufio::new_reader(bzip2::new_reader(f))
    let mutable line_no = 1
    let mutable h: hash::Hash = nil
    let mutable msg: [byte] = nil
    let hashed: [byte] = nil
    let mutable r: &big::Int = nil
    let mutable s: &big::Int = nil
    let mutable pub = &PublicKey {}
    loop {
        let (mutable line, mutable err) = buf.read_string('\n')
        if line.length() == 0 {
            if err == io::eof {
                break
            }
            t.common.fatalf("error reading from input: %s", err)
        }
        line_no += 1
        if not strings::has_suffix(line, "\r\n") {
            t.common.fatalf("bad line ending (expected \\r\\n) on line %d", line_no)
        }
        line = line[..<line.length() - 2]
        if line.length() == 0 or line[0] == '#' {
            continue
        }
        if line[0] == '[' {
            line = line[1..<line.length() - 1]
            let (curve, hash, _) = strings::cut(line, ",")
            when curve is {
                "P-224" => {
                    pub.curve = elliptic::p224()
                }
                "P-256" => {
                    pub.curve = elliptic::p256()
                }
                "P-384" => {
                    pub.curve = elliptic::p384()
                }
                "P-521" => {
                    pub.curve = elliptic::p521()
                }
                _ => {
                    pub.curve = nil
                }
            }
            when hash is {
                "SHA-1" => {
                    h = sha1::new()
                }
                "SHA-224" => {
                    h = sha256::new224()
                }
                "SHA-256" => {
                    h = sha256::new()
                }
                "SHA-384" => {
                    h = sha512::new384()
                }
                "SHA-512" => {
                    h = sha512::new()
                }
                _ => {
                    h = nil
                }
            }
            continue
        }
        if h == nil or pub.curve == nil {
            continue
        }
        when {
            strings::has_prefix(line, "Msg = ") => {
                {
                    (msg, err) = hex::decode_string(line[6..])
                    if err != nil {
                        t.common.fatalf("failed to decode message on line %d: %s", line_no, err)
                    }
                }
            }
            strings::has_prefix(line, "Qx = ") => {
                pub.x = from_hex(line[5..])
            }
            strings::has_prefix(line, "Qy = ") => {
                pub.y = from_hex(line[5..])
            }
            strings::has_prefix(line, "R = ") => {
                r = from_hex(line[4..])
            }
            strings::has_prefix(line, "S = ") => {
                s = from_hex(line[4..])
            }
            strings::has_prefix(line, "Result = ") => {
                let expected = line[9] == 'P'
                h.reset()
                h.write(msg)
                let hashed = h.sum(hashed[..<0])
                if verify(pub, hashed, r, s) != expected {
                    t.common.fatalf("incorrect result on line %d", line_no)
                }
            }
            _ => {
                t.common.fatalf("unknown variable on line %d: %s", line_no, line)
            }
        }
    }
}

export function test_negative_inputs(t: &testing::T) {
    test_all_curves(t, test_negative_inputs_inner)
}

function test_negative_inputs_inner(mutable t: &testing::T, curve: elliptic::Curve) {
    let (mutable key, err) = generate_key(curve, rand::reader)
    if err != nil {
        t.common.errorf("failed to generate key")
    }
    let hash: [byte; 32] = ([byte; 32])::zero()
    let mutable r = (&big::Int {}).set_int64(1)
    r.lsh(r, 550)
    r.neg(r)
    if verify(&key.public_key, hash[..], r, r) {
        t.common.errorf("bogus signature accepted")
    }
}

export function test_zero_hash_signature(t: &testing::T) {
    test_all_curves(t, test_zero_hash_signature_inner)
}

function test_zero_hash_signature_inner(mutable t: &testing::T, curve: elliptic::Curve) {
    let zero_hash = ([byte])::with_length(64)
    let (mutable priv_key, mutable err) = generate_key(curve, rand::reader)
    if err != nil {
        panic(err)
    }
    let mutable r: &big::Int = nil
    let mutable s: &big::Int = nil
    (r, s, err) = sign(rand::reader, priv_key, zero_hash)
    if err != nil {
        panic(err)
    }
    if not verify(&priv_key.public_key, zero_hash, r, s) {
        t.common.errorf("zero hash signature verify failed for %T", curve)
    }
}

export function test_zero_signature(t: &testing::T) {
    test_all_curves(t, test_zero_signature_inner)
}

function test_zero_signature_inner(mutable t: &testing::T, curve: elliptic::Curve) {
    let (mutable priv_key, err) = generate_key(curve, rand::reader)
    if err != nil {
        panic(err)
    }
    if verify(&priv_key.public_key, ([byte])::with_length(64), big::new_int(0), big::new_int(0)) {
        t.common.errorf("Verify with r,s=0 succeeded: %T", curve)
    }
}

export function test_negative_signature(t: &testing::T) {
    test_all_curves(t, test_negative_signature_inner)
}

function test_negative_signature_inner(mutable t: &testing::T, curve: elliptic::Curve) {
    let zero_hash = ([byte])::with_length(64)
    let (mutable priv_key, mutable err) = generate_key(curve, rand::reader)
    if err != nil {
        panic(err)
    }
    let mutable r: &big::Int = nil
    let mutable s: &big::Int = nil
    (r, s, err) = sign(rand::reader, priv_key, zero_hash)
    if err != nil {
        panic(err)
    }
    r = r.neg(r)
    if verify(&priv_key.public_key, zero_hash, r, s) {
        t.common.errorf("Verify with r=-r succeeded: %T", curve)
    }
}

export function test_r_plus_n_signature(t: &testing::T) {
    test_all_curves(t, test_r_plus_n_signature_inner)
}

function test_r_plus_n_signature_inner(mutable t: &testing::T, curve: elliptic::Curve) {
    let zero_hash = ([byte])::with_length(64)
    let (mutable priv_key, mutable err) = generate_key(curve, rand::reader)
    if err != nil {
        panic(err)
    }
    let mutable r: &big::Int = nil
    let mutable s: &big::Int = nil
    (r, s, err) = sign(rand::reader, priv_key, zero_hash)
    if err != nil {
        panic(err)
    }
    r = r.add(r, curve.params().n)
    if verify(&priv_key.public_key, zero_hash, r, s) {
        t.common.errorf("Verify with r=r+n succeeded: %T", curve)
    }
}

export function test_r_minus_n_signature(t: &testing::T) {
    test_all_curves(t, test_r_minus_n_signature_inner)
}

function test_r_minus_n_signature_inner(mutable t: &testing::T, curve: elliptic::Curve) {
    let zero_hash = ([byte])::with_length(64)
    let (mutable priv_key, mutable err) = generate_key(curve, rand::reader)
    if err != nil {
        panic(err)
    }
    let mutable r: &big::Int = nil
    let mutable s: &big::Int = nil
    (r, s, err) = sign(rand::reader, priv_key, zero_hash)
    if err != nil {
        panic(err)
    }
    r = r.sub(r, curve.params().n)
    if verify(&priv_key.public_key, zero_hash, r, s) {
        t.common.errorf("Verify with r=r-n succeeded: %T", curve)
    }
}

export function test_rfc6979(mutable t: &testing::T) {
    t.run("P-224", function(t: &testing::T) {
        test_rfc6979_inner(t, elliptic::p224(), "F220266E1105BFE3083E03EC7A3A654651F45E37167E88600BF257C1", "00CF08DA5AD719E42707FA431292DEA11244D64FC51610D94B130D6C", "EEAB6F3DEBE455E3DBF85416F7030CBD94F34F2D6F232C69F3C1385A", "sample", "61AA3DA010E8E8406C656BC477A7A7189895E7E840CDFE8FF42307BA", "BC814050DAB5D23770879494F9E0A680DC1AF7161991BDE692B10101")
        test_rfc6979_inner(t, elliptic::p224(), "F220266E1105BFE3083E03EC7A3A654651F45E37167E88600BF257C1", "00CF08DA5AD719E42707FA431292DEA11244D64FC51610D94B130D6C", "EEAB6F3DEBE455E3DBF85416F7030CBD94F34F2D6F232C69F3C1385A", "test", "AD04DDE87B84747A243A631EA47A1BA6D1FAA059149AD2440DE6FBA6", "178D49B1AE90E3D8B629BE3DB5683915F4E8C99FDF6E666CF37ADCFD")
    })
    t.run("P-256", function(t: &testing::T) {
        test_rfc6979_inner(t, elliptic::p256(), "C9AFA9D845BA75166B5C215767B1D6934E50C3DB36E89B127B8A622B120F6721", "60FED4BA255A9D31C961EB74C6356D68C049B8923B61FA6CE669622E60F29FB6", "7903FE1008B8BC99A41AE9E95628BC64F2F1B20C2D7E9F5177A3C294D4462299", "wv[vnX", "EFD9073B652E76DA1B5A019C0E4A2E3FA529B035A6ABB91EF67F0ED7A1F21234", "3DB4706C9D9F4A4FE13BB5E08EF0FAB53A57DBAB2061C83A35FA411C68D2BA33")
        test_rfc6979_inner(t, elliptic::p256(), "C9AFA9D845BA75166B5C215767B1D6934E50C3DB36E89B127B8A622B120F6721", "60FED4BA255A9D31C961EB74C6356D68C049B8923B61FA6CE669622E60F29FB6", "7903FE1008B8BC99A41AE9E95628BC64F2F1B20C2D7E9F5177A3C294D4462299", "sample", "EFD48B2AACB6A8FD1140DD9CD45E81D69D2C877B56AAF991C34D0EA84EAF3716", "F7CB1C942D657C41D436C7A1B6E29F65F3E900DBB9AFF4064DC4AB2F843ACDA8")
        test_rfc6979_inner(t, elliptic::p256(), "C9AFA9D845BA75166B5C215767B1D6934E50C3DB36E89B127B8A622B120F6721", "60FED4BA255A9D31C961EB74C6356D68C049B8923B61FA6CE669622E60F29FB6", "7903FE1008B8BC99A41AE9E95628BC64F2F1B20C2D7E9F5177A3C294D4462299", "test", "F1ABB023518351CD71D881567B1EA663ED3EFCF6C5132B354F28D3B0B7D38367", "019F4113742A2B14BD25926B49C649155F267E60D3814B4C0CC84250E46F0083")
    })
    t.run("P-384", function(t: &testing::T) {
        test_rfc6979_inner(t, elliptic::p384(), "6B9D3DAD2E1B8C1C05B19875B6659F4DE23C3B667BF297BA9AA47740787137D896D5724E4C70A825F872C9EA60D2EDF5", "EC3A4E415B4E19A4568618029F427FA5DA9A8BC4AE92E02E06AAE5286B300C64DEF8F0EA9055866064A254515480BC13", "8015D9B72D7D57244EA8EF9AC0C621896708A59367F9DFB9F54CA84B3F1C9DB1288B231C3AE0D4FE7344FD2533264720", "sample", "21B13D1E013C7FA1392D03C5F99AF8B30C570C6F98D4EA8E354B63A21D3DAA33BDE1E888E63355D92FA2B3C36D8FB2CD", "F3AA443FB107745BF4BD77CB3891674632068A10CA67E3D45DB2266FA7D1FEEBEFDC63ECCD1AC42EC0CB8668A4FA0AB0")
        test_rfc6979_inner(t, elliptic::p384(), "6B9D3DAD2E1B8C1C05B19875B6659F4DE23C3B667BF297BA9AA47740787137D896D5724E4C70A825F872C9EA60D2EDF5", "EC3A4E415B4E19A4568618029F427FA5DA9A8BC4AE92E02E06AAE5286B300C64DEF8F0EA9055866064A254515480BC13", "8015D9B72D7D57244EA8EF9AC0C621896708A59367F9DFB9F54CA84B3F1C9DB1288B231C3AE0D4FE7344FD2533264720", "test", "6D6DEFAC9AB64DABAFE36C6BF510352A4CC27001263638E5B16D9BB51D451559F918EEDAF2293BE5B475CC8F0188636B", "2D46F3BECBCC523D5F1A1256BF0C9B024D879BA9E838144C8BA6BAEB4B53B47D51AB373F9845C0514EEFB14024787265")
    })
    t.run("P-521", function(t: &testing::T) {
        test_rfc6979_inner(t, elliptic::p521(), "0FAD06DAA62BA3B25D2FB40133DA757205DE67F5BB0018FEE8C86E1B68C7E75CAA896EB32F1F47C70855836A6D16FCC1466F6D8FBEC67DB89EC0C08B0E996B83538", "1894550D0785932E00EAA23B694F213F8C3121F86DC97A04E5A7167DB4E5BCD371123D46E45DB6B5D5370A7F20FB633155D38FFA16D2BD761DCAC474B9A2F5023A4", "0493101C962CD4D2FDDF782285E64584139C2F91B47F87FF82354D6630F746A28A0DB25741B5B34A828008B22ACC23F924FAAFBD4D33F81EA66956DFEAA2BFDFCF5", "sample", "1511BB4D675114FE266FC4372B87682BAECC01D3CC62CF2303C92B3526012659D16876E25C7C1E57648F23B73564D67F61C6F14D527D54972810421E7D87589E1A7", "04A171143A83163D6DF460AAF61522695F207A58B95C0644D87E52AA1A347916E4F7A72930B1BC06DBE22CE3F58264AFD23704CBB63B29B931F7DE6C9D949A7ECFC")
        test_rfc6979_inner(t, elliptic::p521(), "0FAD06DAA62BA3B25D2FB40133DA757205DE67F5BB0018FEE8C86E1B68C7E75CAA896EB32F1F47C70855836A6D16FCC1466F6D8FBEC67DB89EC0C08B0E996B83538", "1894550D0785932E00EAA23B694F213F8C3121F86DC97A04E5A7167DB4E5BCD371123D46E45DB6B5D5370A7F20FB633155D38FFA16D2BD761DCAC474B9A2F5023A4", "0493101C962CD4D2FDDF782285E64584139C2F91B47F87FF82354D6630F746A28A0DB25741B5B34A828008B22ACC23F924FAAFBD4D33F81EA66956DFEAA2BFDFCF5", "test", "00E871C4A14F993C6C7369501900C4BC1E9C7B0B4BA44E04868B30B41D8071042EB28C4C250411D0CE08CD197E4188EA4876F279F90B3D8D74A3C76E6F1E4656AA8", "0CD52DBAA33B063C3A6CD8058A1FB0A46A4754B034FCC644766CA14DA8CA5CA9FDE00E88C1AD60CCBA759025299079D7A427EC3CC5B619BFBC828E7769BCD694E86")
    })
}

function test_rfc6979_inner(mutable t: &testing::T, curve: elliptic::Curve, d: string, x: string, y: string, msg: string, r: string, s: string) {
    let mutable priv = &PrivateKey { d: from_hex(d), public_key: PublicKey { curve: curve, x: from_hex(x), y: from_hex(y) } }
    let h = sha256::sum256(msg as [byte])
    let (sig, mutable err) = priv.sign(nil, h[..], crypto::SHA256)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable expected: [byte] = nil
    (expected, err) = encode_signature(from_hex(r).bytes(), from_hex(s).bytes())
    if err != nil {
        t.common.fatal(err)
    }
    if not bytes::equal(sig, expected) {
        t.common.errorf("signature mismatch:\n got: %x\nwant: %x", sig, expected)
    }
}

function encode_signature(r: [byte], s: [byte]) -> ([byte], Error) {
    let mutable b = cryptobyte::Builder {}
    b.add_asn1(asn1::SEQUENCE, function(b: &cryptobyte::Builder) {
        add_asn1_int_bytes(b, r)
        add_asn1_int_bytes(b, s)
    })
    return b.bytes()
}

function add_asn1_int_bytes(mutable b: &cryptobyte::Builder, mutable bytes: [byte]) {
    while bytes.length() > 0 and bytes[0] == 0 {
        bytes = bytes[1..]
    }
    b.add_asn1(asn1::INTEGER, function(mutable c: &cryptobyte::Builder) {
        if bytes[0] & 0x80 != 0 {
            c.add_uint8(0)
        }
        c.add_bytes(bytes)
    })
}

export function test_parse_and_bytes_round_trip(t: &testing::T) {
    test_all_curves(t, test_parse_and_bytes_round_trip_inner)
}

function test_parse_and_bytes_round_trip_inner(mutable t: &testing::T, curve: elliptic::Curve) {
    if strings::has_suffix(t.common.name(), "/Generic") {
        t.common.skip("these methods don't support generic curves")
    }
    let (mutable priv, _) = generate_key(curve, rand::reader)
    let (b, mutable err) = priv.public_key.bytes()
    if err != nil {
        t.common.fatalf("failed to serialize private key's public key: %v", err)
    }
    if b[0] != 4 {
        t.common.fatalf("public key bytes doesn't start with 0x04 (uncompressed format)")
    }
    let mutable p: &ecdsa::PublicKey = nil
    (p, err) = parse_uncompressed_public_key(curve, b)
    if err != nil {
        t.common.fatalf("failed to parse private key's public key: %v", err)
    }
    if not priv.public_key.equal(p) {
        t.common.errorf("parsed private key's public key doesn't match original")
    }
    let mutable bk: [byte] = nil
    (bk, err) = priv.bytes()
    if err != nil {
        t.common.fatalf("failed to serialize private key: %v", err)
    }
    let mutable k: &ecdsa::PrivateKey = nil
    (k, err) = parse_raw_private_key(curve, bk)
    if err != nil {
        t.common.fatalf("failed to parse private key: %v", err)
    }
    if not priv.equal(k) {
        t.common.errorf("parsed private key doesn't match original")
    }
    if curve != elliptic::p224() {
        let (mutable priv_ecdh, mutable err) = priv.ecdh()
        if err != nil {
            t.common.fatalf("failed to convert private key to ECDH: %v", err)
        }
        let mutable pp: &ecdh::PublicKey = nil
        (pp, err) = priv_ecdh.curve().new_public_key(b)
        if err != nil {
            t.common.fatalf("failed to parse with ECDH: %v", err)
        }
        if not priv_ecdh.public_key().equal(pp) {
            t.common.errorf("parsed ECDH public key doesn't match original")
        }
        if not bytes::equal(b, pp.bytes()) {
            t.common.errorf("encoded ECDH public key doesn't match Bytes")
        }
        let mutable kk: &ecdh::PrivateKey = nil
        (kk, err) = priv_ecdh.curve().new_private_key(bk)
        if err != nil {
            t.common.fatalf("failed to parse with ECDH: %v", err)
        }
        if not priv_ecdh.equal(kk) {
            t.common.errorf("parsed ECDH private key doesn't match original")
        }
        if not bytes::equal(bk, kk.bytes()) {
            t.common.errorf("encoded ECDH private key doesn't match Bytes")
        }
    }
}

export function test_invalid_public_keys(t: &testing::T) {
    test_all_curves(t, test_invalid_public_keys_inner)
}

function test_invalid_public_keys_inner(mutable t: &testing::T, curve: elliptic::Curve) {
    t.run("Infinity", function(mutable t: &testing::T) {
        let mutable k = &PublicKey { curve: curve, x: big::new_int(0), y: big::new_int(0) }
        {
            let (_, err) = k.bytes()
            if err == nil {
                t.common.errorf("PublicKey.Bytes accepted infinity")
            }
        }
        let mutable b: [byte] = [0]
        {
            let (_, err) = parse_uncompressed_public_key(curve, b)
            if err == nil {
                t.common.errorf("ParseUncompressedPublicKey accepted infinity")
            }
        }
        b = ([byte])::with_length(1 + 2 * (curve.params().bit_size + 7) / 8)
        b[0] = 4
        {
            let (_, err) = parse_uncompressed_public_key(curve, b)
            if err == nil {
                t.common.errorf("ParseUncompressedPublicKey accepted infinity")
            }
        }
    })
    t.run("NotOnCurve", function(mutable t: &testing::T) {
        let (mutable k, _) = generate_key(curve, rand::reader)
        k.public_key.x = k.public_key.x.add(k.public_key.x, big::new_int(1))
        {
            let (_, err) = k.bytes()
            if err == nil {
                t.common.errorf("PublicKey.Bytes accepted not on curve")
            }
        }
        let mutable b = ([byte])::with_length(1 + 2 * (curve.params().bit_size + 7) / 8)
        b[0] = 4
        k.public_key.x.fill_bytes(b[1..<1 + b.length() / 2])
        k.public_key.y.fill_bytes(b[1 + b.length() / 2..])
        {
            let (_, err) = parse_uncompressed_public_key(curve, b)
            if err == nil {
                t.common.errorf("ParseUncompressedPublicKey accepted not on curve")
            }
        }
    })
    t.run("Compressed", function(mutable t: &testing::T) {
        let (k, _) = generate_key(curve, rand::reader)
        let b = elliptic::marshal_compressed(curve, k.public_key.x, k.public_key.y)
        {
            let (_, err) = parse_uncompressed_public_key(curve, b)
            if err == nil {
                t.common.errorf("ParseUncompressedPublicKey accepted compressed key")
            }
        }
    })
}

export function test_invalid_private_keys(t: &testing::T) {
    test_all_curves(t, test_invalid_private_keys_inner)
}

function test_invalid_private_keys_inner(mutable t: &testing::T, curve: elliptic::Curve) {
    t.run("Zero", function(mutable t: &testing::T) {
        let mutable k = &PrivateKey { public_key: PublicKey { curve: curve, x: big::new_int(0), y: big::new_int(0) }, d: big::new_int(0) }
        {
            let (_, err) = k.bytes()
            if err == nil {
                t.common.errorf("PrivateKey.Bytes accepted zero key")
            }
        }
        let b = ([byte])::with_length((curve.params().bit_size + 7) / 8)
        {
            let (_, err) = parse_raw_private_key(curve, b)
            if err == nil {
                t.common.errorf("ParseRawPrivateKey accepted zero key")
            }
        }
    })
    t.run("Overflow", function(mutable t: &testing::T) {
        let mutable d = (&big::Int {}).add(curve.params().n, big::new_int(5))
        let (x, y) = curve.scalar_base_mult(d.bytes())
        let mutable k = &PrivateKey { public_key: PublicKey { curve: curve, x: x, y: y }, d: d }
        {
            let (_, err) = k.bytes()
            if err == nil {
                t.common.errorf("PrivateKey.Bytes accepted overflow key")
            }
        }
        let b = ([byte])::with_length((curve.params().bit_size + 7) / 8)
        k.d.fill_bytes(b)
        {
            let (_, err) = parse_raw_private_key(curve, b)
            if err == nil {
                t.common.errorf("ParseRawPrivateKey accepted overflow key")
            }
        }
    })
    t.run("Length", function(mutable t: &testing::T) {
        let mutable b: [byte] = [1, 2, 3]
        {
            let (_, err) = parse_raw_private_key(curve, b)
            if err == nil {
                t.common.errorf("ParseRawPrivateKey accepted short key")
            }
        }
        b = ([byte])::with_length((curve.params().bit_size + 7) / 8)
        b = b.extend([1, 2, 3])
        {
            let (_, err) = parse_raw_private_key(curve, b)
            if err == nil {
                t.common.errorf("ParseRawPrivateKey accepted long key")
            }
        }
    })
}

// test_key_generation_vectors tests GenerateKey with the deterministic keygen
// vectors of c2sp.org/det-keygen by replacing the default random source with
// the specified DRBG.
export function test_key_generation_vectors(mutable t: &testing::T) {
    let mutable vectors: [struct { export curve: string, export seed: [byte], export pkcs8: [byte] }] = nil
    let (mutable f, err) = os::open("testdata/det-keygen.json")
    if err != nil {
        t.common.fatalf("failed to open det-keygen.json: %v", err)
    }
    defer f.close()
    {
        let err = json::new_decoder(f).decode(&vectors)
        if err != nil {
            t.common.fatalf("failed to decode keygen.json: %v", err)
        }
    }
    for (i, v) in vectors {
        t.run(fmt::sprintf("%s-%d", v.curve, i), function(mutable t: &testing::T) {
            t.setenv("GODEBUG", "cryptocustomrand=1")
            let mutable pers: [byte] = nil
            let mutable curve: elliptic::Curve = nil
            when v.curve is {
                "secp224r1" => {
                    curve = elliptic::p224()
                    pers = "det ECDSA key gen P-224" as [byte]
                }
                "secp256r1" => {
                    curve = elliptic::p256()
                    pers = "det ECDSA key gen P-256" as [byte]
                }
                "secp384r1" => {
                    curve = elliptic::p384()
                    pers = "det ECDSA key gen P-384" as [byte]
                }
                "secp521r1" => {
                    curve = elliptic::p521()
                    pers = "det ECDSA key gen P-521" as [byte]
                }
                _ => {
                    t.common.fatalf("unknown curve: %q", v.curve)
                }
            }
            let mutable drbg = ecdsa::testing_only_new_drbg(sha256::new, v.seed, nil, pers)
            let rng = &KeyGenTestReader { next: function(p: [byte]) -> Error {
                drbg.generate(p)
                return nil
            } }
            let (priv, mutable err) = generate_key(curve, rng)
            if err != nil {
                t.common.fatalf("GenerateKey: %v", err)
            }
            let mutable der: [byte] = nil
            (der, err) = x509::marshal_pkcs8_private_key(priv)
            if err != nil {
                t.common.fatalf("MarshalPKCS8PrivateKey: %v", err)
            }
            if not bytes::equal(der, v.pkcs8) {
                t.common.errorf("PKCS8 mismatch:\n%s\nvs\n\n%s", hex::dump(der), hex::dump(v.pkcs8))
            }
        })
    }
}

struct KeyGenTestReader {
    next: ([byte]) -> Error,
}

export function (r: &KeyGenTestReader).read(p: [byte]) -> (integer, Error) {
    if p.length() == 1 {
        return (1, nil)
    }
    {
        let err = r.next(p)
        if err != nil {
            return (0, err)
        }
    }
    return (p.length(), nil)
}

function benchmark_all_curves(mutable b: &testing::B, f: (&testing::B, elliptic::Curve) -> unit) {
    let tests: [struct { name: string, curve: elliptic::Curve }] = [struct { name: string, curve: elliptic::Curve } { name: "P256", curve: elliptic::p256() }, struct { name: string, curve: elliptic::Curve } { name: "P384", curve: elliptic::p384() }, struct { name: string, curve: elliptic::Curve } { name: "P521", curve: elliptic::p521() }]
    for test in tests {
        let curve = test.curve
        b.run(test.name, function(b: &testing::B) {
            f(b, curve)
        })
    }
}

export function benchmark_sign(b: &testing::B) {
    benchmark_all_curves(b, function(mutable b: &testing::B, curve: elliptic::Curve) {
        let r = bufio::new_reader_size(rand::reader, 1 << 15)
        let (priv, err) = generate_key(curve, r)
        if err != nil {
            b.common.fatal(err)
        }
        let mutable hashed = "testing" as [byte]
        b.report_allocs()
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                let (sig, err) = sign_asn1(r, priv, hashed)
                if err != nil {
                    b.common.fatal(err)
                }
                hashed[0] = sig[0]
                i += 1
            }
        }
    })
}

export function benchmark_verify(b: &testing::B) {
    benchmark_all_curves(b, function(mutable b: &testing::B, curve: elliptic::Curve) {
        let r = bufio::new_reader_size(rand::reader, 1 << 15)
        let (mutable priv, mutable err) = generate_key(curve, r)
        if err != nil {
            b.common.fatal(err)
        }
        let hashed = "testing" as [byte]
        let mutable sig: [byte] = nil
        (sig, err) = sign_asn1(r, priv, hashed)
        if err != nil {
            b.common.fatal(err)
        }
        b.report_allocs()
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                if not verify_asn1(&priv.public_key, hashed, sig) {
                    b.common.fatal("verify failed")
                }
                i += 1
            }
        }
    })
}

export function benchmark_generate_key(b: &testing::B) {
    benchmark_all_curves(b, function(mutable b: &testing::B, curve: elliptic::Curve) {
        let r = bufio::new_reader_size(rand::reader, 1 << 15)
        b.report_allocs()
        b.reset_timer()
        {
            let mutable i = 0
            while i < b.n {
                {
                    let (_, err) = generate_key(curve, r)
                    if err != nil {
                        b.common.fatal(err)
                    }
                }
                i += 1
            }
        }
    })
}
