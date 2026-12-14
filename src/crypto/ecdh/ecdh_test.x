// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/ecdh/ecdh_test.go
module ecdh_test

import bytes
import crypto
import crypto.cipher
import crypto.ecdh
import crypto.rand
import crypto.sha256
import encoding.hex
import fmt
import internal.testenv
import io
import os
import path.filepath
import regexp
import strings
import testing
import "golang.org/x/crypto/chacha20"

export function test_ecdh(t: &testing::T) {
    test_all_curves(t, function(mutable t: &testing::T, curve: ecdh::Curve) {
        let (mutable alice_key, mutable err) = curve.generate_key(rand::reader)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable bob_key: &ecdh::PrivateKey = nil
        (bob_key, err) = curve.generate_key(rand::reader)
        if err != nil {
            t.common.fatal(err)
        }
        let mutable alice_pub_key: &ecdh::PublicKey = nil
        (alice_pub_key, err) = curve.new_public_key(alice_key.public_key().bytes())
        if err != nil {
            t.common.error(err)
        }
        if not bytes::equal(alice_key.public_key().bytes(), alice_pub_key.bytes()) {
            t.common.error("encoded and decoded public keys are different")
        }
        if not alice_key.public_key().equal(alice_pub_key) {
            t.common.error("encoded and decoded public keys are different")
        }
        let mutable alice_priv_key: &ecdh::PrivateKey = nil
        (alice_priv_key, err) = curve.new_private_key(alice_key.bytes())
        if err != nil {
            t.common.error(err)
        }
        if not bytes::equal(alice_key.bytes(), alice_priv_key.bytes()) {
            t.common.error("encoded and decoded private keys are different")
        }
        if not alice_key.equal(alice_priv_key) {
            t.common.error("encoded and decoded private keys are different")
        }
        let mutable bob_secret: [byte] = nil
        (bob_secret, err) = bob_key.ecdh(alice_key.public_key())
        if err != nil {
            t.common.fatal(err)
        }
        let mutable alice_secret: [byte] = nil
        (alice_secret, err) = alice_key.ecdh(bob_key.public_key())
        if err != nil {
            t.common.fatal(err)
        }
        if not bytes::equal(bob_secret, alice_secret) {
            t.common.error("two ECDH computations came out different")
        }
    })
}

struct CountingReader {
    r: io::Reader,
    n: integer,
}

export function (mutable r: &CountingReader).read(p: [byte]) -> (integer, Error) {
    let (n, err) = r.r.read(p)
    r.n += n
    return (n, err)
}

export function test_generate_key(t: &testing::T) {
    test_all_curves(t, function(mutable t: &testing::T, curve: ecdh::Curve) {
        let r = &CountingReader { r: rand::reader }
        let (mutable k, err) = curve.generate_key(r)
        if err != nil {
            t.common.fatal(err)
        }
        {
            let got = r.n
            let expected = k.bytes().length() + 1
            if got > expected {
                t.common.errorf("expected GenerateKey to consume at most %v bytes, got %v", expected, got)
            }
        }
    })
}

let vectors = {
    ecdh::p256(): struct { export private_key: string, export public_key: string, export peer_public_key: string, export shared_secret: string } {
        private_key: "7d7dc5f71eb29ddaf80d6214632eeae03d9058af1fb6d22ed80badb62bc1a534",
        public_key: "04ead218590119e8876b29146ff89ca61770c4edbbf97d38ce385ed281d8a6b230" + "28af61281fd35e2fa7002523acc85a429cb06ee6648325389f59edfce1405141",
        peer_public_key: "04700c48f77f56584c5cc632ca65640db91b6bacce3a4df6b42ce7cc838833d287" + "db71e509e3fd9b060ddb20ba5c51dcc5948d46fbf640dfe0441782cab85fa4ac",
        shared_secret: "46fc62106420ff012e54a434fbdd2d25ccc5852060561e68040dd7778997bd7b",
    },
    ecdh::p384(): struct { export private_key: string, export public_key: string, export peer_public_key: string, export shared_secret: string } {
        private_key: "3cc3122a68f0d95027ad38c067916ba0eb8c38894d22e1b15618b6818a661774ad463b205da88cf699ab4d43c9cf98a1",
        public_key: "049803807f2f6d2fd966cdd0290bd410c0190352fbec7ff6247de1302df86f25d34fe4a97bef60cff548355c015dbb3e5f" + "ba26ca69ec2f5b5d9dad20cc9da711383a9dbe34ea3fa5a2af75b46502629ad54dd8b7d73a8abb06a3a3be47d650cc99",
        peer_public_key: "04a7c76b970c3b5fe8b05d2838ae04ab47697b9eaf52e764592efda27fe7513272734466b400091adbf2d68c58e0c50066" + "ac68f19f2e1cb879aed43a9969b91a0839c4c38a49749b661efedf243451915ed0905a32b060992b468c64766fc8437a",
        shared_secret: "5f9d29dc5e31a163060356213669c8ce132e22f57c9a04f40ba7fcead493b457e5621e766c40a2e3d4d6a04b25e533f1",
    },
    ecdh::p521(): struct { export private_key: string, export public_key: string, export peer_public_key: string, export shared_secret: string } {
        private_key: "017eecc07ab4b329068fba65e56a1f8890aa935e57134ae0ffcce802735151f4eac6564f6ee9974c5e6887a1fefee5743ae2241bfeb95d5ce31ddcb6f9edb4d6fc47",
        public_key: "0400602f9d0cf9e526b29e22381c203c48a886c2b0673033366314f1ffbcba240ba42f4ef38a76174635f91e6b4ed34275eb01c8467d05ca80315bf1a7bbd945f550a5" + "01b7c85f26f5d4b2d7355cf6b02117659943762b6d1db5ab4f1dbc44ce7b2946eb6c7de342962893fd387d1b73d7a8672d1f236961170b7eb3579953ee5cdc88cd2d",
        peer_public_key: "0400685a48e86c79f0f0875f7bc18d25eb5fc8c0b07e5da4f4370f3a9490340854334b1e1b87fa395464c60626124a4e70d0f785601d37c09870ebf176666877a2046d" + "01ba52c56fc8776d9e8f5db4f0cc27636d0b741bbe05400697942e80b739884a83bde99e0f6716939e632bc8986fa18dccd443a348b6c3e522497955a4f3c302f676",
        shared_secret: "005fc70477c3e63bc3954bd0df3ea0d1f41ee21746ed95fc5e1fdf90930d5e136672d72cc770742d1711c3c3a4c334a0ad9759436a4d3c5bf6e74b9578fac148c831",
    },
    ecdh::x25519(): struct { export private_key: string, export public_key: string, export peer_public_key: string, export shared_secret: string } {
        private_key: "77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a",
        public_key: "8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a",
        peer_public_key: "de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f",
        shared_secret: "4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742",
    },
}

export function test_vectors(t: &testing::T) {
    test_all_curves(t, function(mutable t: &testing::T, curve: ecdh::Curve) {
        let v = vectors[curve]
        let (mutable key, mutable err) = curve.new_private_key(hex_decode(t, v.private_key))
        if err != nil {
            t.common.fatal(err)
        }
        if not bytes::equal(key.public_key().bytes(), hex_decode(t, v.public_key)) {
            t.common.error("public key derived from the private key does not match")
        }
        let mutable peer: &ecdh::PublicKey = nil
        (peer, err) = curve.new_public_key(hex_decode(t, v.peer_public_key))
        if err != nil {
            t.common.fatal(err)
        }
        let mutable secret: [byte] = nil
        (secret, err) = key.ecdh(peer)
        if err != nil {
            t.common.fatal(err)
        }
        if not bytes::equal(secret, hex_decode(t, v.shared_secret)) {
            t.common.errorf("shared secret does not match: %x %x %s %x", secret, sha256::sum256(secret), v.shared_secret, sha256::sum256(hex_decode(t, v.shared_secret)))
        }
    })
}

function hex_decode(mutable t: &testing::T, s: string) -> [byte] {
    let (b, err) = hex::decode_string(s)
    if err != nil {
        t.common.fatal("invalid hex string:", s)
    }
    return b
}

export function test_string(t: &testing::T) {
    test_all_curves(t, function(mutable t: &testing::T, curve: ecdh::Curve) {
        let s = fmt::sprintf("%s", curve)
        if s[..<1] != "P" and s[..<1] != "X" {
            t.common.errorf("unexpected Curve string encoding: %q", s)
        }
    })
}

export function test_x25519_failure(mutable t: &testing::T) {
    let identity = hex_decode(t, "0000000000000000000000000000000000000000000000000000000000000000")
    let low_order_point = hex_decode(t, "e0eb7a7c3b41b8ae1656e3faf19fc46ada098deb9c32b1fd866205165f49b800")
    let random_scalar = ([byte])::with_length(32)
    rand::read(random_scalar)
    t.run("identity point", function(t: &testing::T) {
        test_x25519_failure_inner(t, random_scalar, identity)
    })
    t.run("low order point", function(t: &testing::T) {
        test_x25519_failure_inner(t, random_scalar, low_order_point)
    })
}

function test_x25519_failure_inner(mutable t: &testing::T, private: [byte], public: [byte]) {
    let (mutable priv, mutable err) = ecdh::x25519().new_private_key(private)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable pub: &ecdh::PublicKey = nil
    (pub, err) = ecdh::x25519().new_public_key(public)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable secret: [byte] = nil
    (secret, err) = priv.ecdh(pub)
    if err == nil {
        t.common.error("expected ECDH error")
    }
    if secret != nil {
        t.common.errorf("unexpected ECDH output: %x", secret)
    }
}

let invalid_private_keys = {
    ecdh::p256(): [
        "", "01", "01010101010101010101010101010101010101010101010101010101010101",
        "000101010101010101010101010101010101010101010101010101010101010101",
        strings::repeat("01", 200),
        "0000000000000000000000000000000000000000000000000000000000000000",
        "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632551",
        "ffffffff00000000ffffffffffffffffbce6faada7179e84f3b9cac2fc632552",
        "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"
    ],
    ecdh::p384(): [
        "", "01",
        "0101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101",
        "00010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101",
        strings::repeat("01", 200),
        "000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
        "ffffffffffffffffffffffffffffffffffffffffffffffffc7634d81f4372ddf581a0db248b0a77aecec196accc52973",
        "ffffffffffffffffffffffffffffffffffffffffffffffffc7634d81f4372ddf581a0db248b0a77aecec196accc52974",
        "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff"
    ],
    ecdh::p521(): [
        "", "01",
        "0101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101",
        "00010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101010101",
        strings::repeat("01", 200),
        "000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
        "01fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffa51868783bf2f966b7fcc0148f709a5d03bb5c9b8899c47aebb6fb71e91386409",
        "01fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffa51868783bf2f966b7fcc0148f709a5d03bb5c9b8899c47aebb6fb71e9138640a",
        "11fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffa51868783bf2f966b7fcc0148f709a5d03bb5c9b8899c47aebb6fb71e91386409",
        "03fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff4a30d0f077e5f2cd6ff980291ee134ba0776b937113388f5d76df6e3d2270c812"
    ],
    ecdh::x25519(): [
        "", "01", "01010101010101010101010101010101010101010101010101010101010101",
        "000101010101010101010101010101010101010101010101010101010101010101",
        strings::repeat("01", 200)
    ],
}

export function test_new_private_key(t: &testing::T) {
    test_all_curves(t, function(mutable t: &testing::T, curve: ecdh::Curve) {
        for input in invalid_private_keys[curve] {
            let (k, err) = curve.new_private_key(hex_decode(t, input))
            if err == nil {
                t.common.errorf("unexpectedly accepted %q", input)
            } else if k != nil {
                t.common.error("PrivateKey was not nil on error")
            } else if strings::contains(err.error(), "boringcrypto") {
                t.common.errorf("boringcrypto error leaked out: %v", err)
            }
        }
    })
}

let invalid_public_keys = {
    ecdh::p256(): [
        "", "04", strings::repeat("04", 200), "00",
        "036b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c296",
        "02e2534a3532d08fbba02dde659ee62bd0031fe2db785596ef509302446b030852",
        "046b17d1f2e12c4247f8bce6e563a440f277037d812deb33a0f4a13945d898c2964fe342e2fe1a7f9b8ee7eb4a7c0f9e162bce33576b315ececbb6406837bf51f6",
        "0400000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
        "04ffffffff00000001000000000000000000000001000000000000000000000004ba6dbc4555a7e7fa016ec431667e8521ee35afc49b265c3accbea3f7cdb70433"
    ],
    ecdh::p384(): [
        "", "04", strings::repeat("04", 200), "00",
        "03aa87ca22be8b05378eb1c71ef320ad746e1d3b628ba79b9859f741e082542a385502f25dbf55296c3a545e3872760ab7",
        "0208d999057ba3d2d969260045c55b97f089025959a6f434d651d207d19fb96e9e4fe0e86ebe0e64f85b96a9c75295df61",
        "04aa87ca22be8b05378eb1c71ef320ad746e1d3b628ba79b9859f741e082542a385502f25dbf55296c3a545e3872760ab73617de4a96262c6f5d9e98bf9292dc29f8f41dbd289a147ce9da3113b5f0b8c00a60b1ce1d7e819d7a431d7c90ea0e60",
        "04000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
        "04fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffeffffffff000000000000000100000001732152442fb6ee5c3e6ce1d920c059bc623563814d79042b903ce60f1d4487fccd450a86da03f3e6ed525d02017bfdb3"
    ],
    ecdh::p521(): [
        "", "04", strings::repeat("04", 200), "00",
        "030035b5df64ae2ac204c354b483487c9070cdc61c891c5ff39afc06c5d55541d3ceac8659e24afe3d0750e8b88e9f078af066a1d5025b08e5a5e2fbc87412871902f3",
        "0200c6858e06b70404e9cd9e3ecb662395b4429c648139053fb521f828af606b4d3dbaa14b5e77efe75928fe1dc127a2ffa8de3348b3c1856a429bf97e7e31c2e5bd66",
        "0400c6858e06b70404e9cd9e3ecb662395b4429c648139053fb521f828af606b4d3dbaa14b5e77efe75928fe1dc127a2ffa8de3348b3c1856a429bf97e7e31c2e5bd66011839296a789a3bc0045c8a5fb42c7d1bd998f54449579b446817afbd17273e662c97ee72995ef42640c550b9013fad0761353c7086a272c24088be94769fd16651",
        "04000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000",
        "0402000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000100d9254fdf800496acb33790b103c5ee9fac12832fe546c632225b0f7fce3da4574b1a879b623d722fa8fc34d5fc2a8731aad691a9a8bb8b554c95a051d6aa505acf"
    ],
    ecdh::x25519(): [],
}

export function test_new_public_key(t: &testing::T) {
    test_all_curves(t, function(mutable t: &testing::T, curve: ecdh::Curve) {
        for input in invalid_public_keys[curve] {
            let (k, err) = curve.new_public_key(hex_decode(t, input))
            if err == nil {
                t.common.errorf("unexpectedly accepted %q", input)
            } else if k != nil {
                t.common.error("PublicKey was not nil on error")
            } else if strings::contains(err.error(), "boringcrypto") {
                t.common.errorf("boringcrypto error leaked out: %v", err)
            }
        }
    })
}

function test_all_curves(mutable t: &testing::T, f: (&testing::T, ecdh::Curve) -> unit) {
    t.run("P256", function(t: &testing::T) {
        f(t, ecdh::p256())
    })
    t.run("P384", function(t: &testing::T) {
        f(t, ecdh::p384())
    })
    t.run("P521", function(t: &testing::T) {
        f(t, ecdh::p521())
    })
    t.run("X25519", function(t: &testing::T) {
        f(t, ecdh::x25519())
    })
}

export function benchmark_ecdh(b: &testing::B) {
    benchmark_all_curves(b, function(mutable b: &testing::B, curve: ecdh::Curve) {
        let (c, mutable err) = chacha20::new_unauthenticated_cipher(([byte])::with_length(32), ([byte])::with_length(12))
        if err != nil {
            b.common.fatal(err)
        }
        let rand = cipher::StreamReader { s: c, r: zero_reader }
        let mutable peer_key: &ecdh::PrivateKey = nil
        (peer_key, err) = curve.generate_key(rand)
        if err != nil {
            b.common.fatal(err)
        }
        let peer_share = peer_key.public_key().bytes()
        b.reset_timer()
        b.report_allocs()
        let mutable allocations_sink: byte = 0
        {
            let mutable i = 0
            while i < b.n {
                let (mutable key, mutable err) = curve.generate_key(rand)
                if err != nil {
                    b.common.fatal(err)
                }
                let share = key.public_key().bytes()
                let mutable peer_pub_key: &ecdh::PublicKey = nil
                (peer_pub_key, err) = curve.new_public_key(peer_share)
                if err != nil {
                    b.common.fatal(err)
                }
                let mutable secret: [byte] = nil
                (secret, err) = key.ecdh(peer_pub_key)
                if err != nil {
                    b.common.fatal(err)
                }
                allocations_sink ^= secret[0] ^ share[0]
                i += 1
            }
        }
    })
}

function benchmark_all_curves(mutable b: &testing::B, f: (&testing::B, ecdh::Curve) -> unit) {
    b.run("P256", function(b: &testing::B) {
        f(b, ecdh::p256())
    })
    b.run("P384", function(b: &testing::B) {
        f(b, ecdh::p384())
    })
    b.run("P521", function(b: &testing::B) {
        f(b, ecdh::p521())
    })
    b.run("X25519", function(b: &testing::B) {
        f(b, ecdh::x25519())
    })
}

struct Zr {}

// Zr.read replaces the contents of dst with zeros. It is safe for concurrent use.
export function (Zr).read(dst: [byte]) -> (integer, Error) {
    dst.clear()
    return (dst.length(), nil)
}

let zero_reader = Zr {}

const LINKER_TEST_PROGRAM = "\npackage main\nimport \"crypto/ecdh\"\nimport \"crypto/rand\"\nfunc main() {\n\t// Use P-256, since that's what the always-enabled CAST uses.\n\tcurve := ecdh.P256()\n\tkey, err := curve.GenerateKey(rand.Reader)\n\tif err != nil { panic(err) }\n\t_, err = curve.NewPublicKey(key.PublicKey().Bytes())\n\tif err != nil { panic(err) }\n\t_, err = curve.NewPrivateKey(key.Bytes())\n\tif err != nil { panic(err) }\n\t_, err = key.ECDH(key.PublicKey())\n\tif err != nil { panic(err) }\n\tprintln(\"OK\")\n}\n"

// test_linker ensures that using one curve does not bring all other
// implementations into the binary. This also guarantees that govulncheck can
// avoid warning about a curve-specific vulnerability if that curve is not used.
export function test_linker(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("test requires running 'go build'")
    }
    let dir = t.common.temp_dir()
    let hello = filepath::join(dir, "hello.go")
    let err = os::write_file(hello, LINKER_TEST_PROGRAM as [byte], 0o664)
    if err != nil {
        t.common.fatal(err)
    }
    let run = function(args: [string]...) -> string {
        let mutable cmd = testenv::command(t, args[0], args[1..]...)
        cmd.dir = dir
        let (out, err) = testenv::clean_cmd_env(cmd).combined_output()
        if err != nil {
            t.common.fatalf("%v: %v\n%s", args, err, out as string)
        }
        return out as string
    }
    run(testenv::go_tool_path(t), "build", "-o", "hello.exe", "hello.go")
    {
        let out = run("./hello.exe")
        if out != "OK\n" {
            t.common.error("unexpected output:", out)
        }
    }
    let mutable consistent: boolean = false
    let nm = run(testenv::go_tool_path(t), "tool", "nm", "hello.exe")
    for match in regexp::must_compile("(?m)T (crypto/.*)$").find_all_string_submatch(nm, -1) {
        let symbol = strings::to_lower(match[1])
        if strings::contains(symbol, "p256") {
            consistent = true
        }
        if strings::contains(symbol, "p224") or strings::contains(symbol, "p384") or strings::contains(symbol, "p521") {
            t.common.errorf("unexpected symbol in program using only ecdh.P256: %s", match[1])
        }
    }
    if not consistent {
        t.common.error("no P256 symbols found in program using ecdh.P256, test is broken")
    }
}

export function test_mismatched_curves(mutable t: &testing::T) {
    let curves: [struct { name: string, curve: ecdh::Curve }] = [struct { name: string, curve: ecdh::Curve } { name: "P256", curve: ecdh::p256() }, struct { name: string, curve: ecdh::Curve } { name: "P384", curve: ecdh::p384() }, struct { name: string, curve: ecdh::Curve } { name: "P521", curve: ecdh::p521() }, struct { name: string, curve: ecdh::Curve } { name: "X25519", curve: ecdh::x25519() }]
    for priv_curve in curves {
        let (mutable priv, err) = priv_curve.curve.generate_key(rand::reader)
        if err != nil {
            t.common.fatalf("failed to generate test key: %s", err)
        }
        for pub_curve in curves {
            if priv_curve == pub_curve {
                continue
            }
            t.run(fmt::sprintf("%s/%s", priv_curve.name, pub_curve.name), function(mutable t: &testing::T) {
                let (mutable pub, mutable err) = pub_curve.curve.generate_key(rand::reader)
                if err != nil {
                    t.common.fatalf("failed to generate test key: %s", err)
                }
                let expected = "crypto/ecdh: private key and public key curves do not match"
                (_, err) = priv.ecdh(pub.public_key())
                if err.error() != expected {
                    t.common.fatalf("unexpected error: want %q, got %q", expected, err)
                }
            })
        }
    }
}
