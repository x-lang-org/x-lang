// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/x509/x509_test.go
module x509

import bytes
import crypto
import crypto.dsa
import crypto.ecdh
import crypto.ecdsa
import crypto.ed25519
import crypto.elliptic
import crypto.fips140
import crypto.internal.cryptotest
import crypto.mldsa
import crypto.rand
import crypto.rsa
import crypto.sha256 as _
import crypto.sha512 as _
import crypto.x509.pkix
import encoding.asn1
import encoding.base64
import encoding.gob
import encoding.hex
import encoding.pem
import errors
import fmt
import internal.testenv
import io
import math
import math.big
import net
import net.url
import reflect
import runtime
import slices
import strings
import testing
import time

export function test_parse_pkcs1_private_key(mutable t: &testing::T) {
    let (block, _) = pem::decode(pem_private_key as [byte])
    let (mutable priv, mutable err) = parse_pkcs1_private_key(block.bytes)
    if err != nil {
        t.common.errorf("Failed to parse private key: %s", err)
        return
    }
    if priv.public_key.n.cmp(rsa_private_key.public_key.n) != 0 or priv.public_key.e != rsa_private_key.public_key.e or priv.d.cmp(rsa_private_key.d) != 0 or priv.primes[0].cmp(rsa_private_key.primes[0]) != 0 or priv.primes[1].cmp(rsa_private_key.primes[1]) != 0 {
        t.common.errorf("got:%+v want:%+v", priv, rsa_private_key)
    }
    let data = "0\x16\x02\x00\x02\x02\u007f\x00\x02\x0200\x02\x0200\x02\x02\x00\x01\x02\x02\u007f\x00" as [byte]
    {
        let (_, err) = parse_pkcs1_private_key(data)
        if err == nil {
            t.common.errorf("parsing invalid private key did not result in an error")
        }
    }
    let (b, _) = asn1::marshal(struct { export version: integer, export n: &big::Int, export e: integer, export d: &big::Int, export p: &big::Int, export q: &big::Int } {
        n: priv.public_key.n,
        e: priv.public_key.e,
        d: priv.d,
        p: priv.primes[0],
        q: priv.primes[1],
    })
    let mutable p2: &rsa::PrivateKey = nil
    (p2, err) = parse_pkcs1_private_key(b)
    if err != nil {
        t.common.fatalf("parsing partial private key resulted in an error: %v", err)
    }
    if not p2.equal(priv) {
        t.common.errorf("partial private key did not match original key")
    }
    if p2.precomputed.dp == nil or p2.precomputed.dq == nil or p2.precomputed.qinv == nil {
        t.common.errorf("precomputed values not recomputed")
    }
}

export function test_pkcs1_mismatch_public_key_format(mutable t: &testing::T) {
    const PKIX_PUBLIC_KEY = "30820122300d06092a864886f70d01010105000382010f003082010a0282010100dd5a0f37d3ca5232852ccc0e81eebec270e2f2c6c44c6231d852971a0aad00aa7399e9b9de444611083c59ea919a9d76c20a7be131a99045ec19a7bb452d647a72429e66b87e28be9e8187ed1d2a2a01ef3eb2360706bd873b07f2d1f1a72337aab5ec94e983e39107f52c480d404915e84d75a3db2cfd601726a128cb1d7f11492d4bdb53272e652276667220795c709b8a9b4af6489cbf48bb8173b8fb607c834a71b6e8bf2d6aab82af3c8ad7ce16d8dcf58373a6edc427f7484d09744d4c08f4e19ed07adbf6cb31243bc5d0d1145e77a08a6fc5efd208eca67d6abf2d6f38f58b6fdd7c28774fb0cc03fc4935c6e074842d2e1479d3d8787249258719f90203010001"
    const ERROR_CONTAINS = "use ParsePKIXPublicKey instead"
    let (der_bytes, _) = hex::decode_string(PKIX_PUBLIC_KEY)
    let (_, err) = parse_pkcs1_public_key(der_bytes)
    if not strings::contains(err.error(), ERROR_CONTAINS) {
        t.common.errorf("expected error containing %q, got %s", ERROR_CONTAINS, err)
    }
}

export function test_marshal_invalid_public_key(mutable t: &testing::T) {
    let (_, mutable err) = marshal_pkix_public_key(&ecdsa::PublicKey {})
    if err == nil {
        t.common.errorf("expected error, got MarshalPKIXPublicKey success")
    }
    (_, err) = marshal_pkix_public_key(&ecdsa::PublicKey { curve: elliptic::p256(), x: big::new_int(1), y: big::new_int(2) })
    if err == nil {
        t.common.errorf("expected error, got MarshalPKIXPublicKey success")
    }
}

function test_parse_pkix_public_key_inner(mutable t: &testing::T, pem_bytes: string) -> any {
    let mutable pub: any = nil
    let (block, _) = pem::decode(pem_bytes as [byte])
    let mutable err: Error = nil
    (pub, err) = parse_pkix_public_key(block.bytes)
    if err != nil {
        t.common.fatalf("Failed to parse public key: %s", err)
    }
    let mutable pub_bytes2: [byte] = nil
    (pub_bytes2, err) = marshal_pkix_public_key(pub)
    if err != nil {
        t.common.errorf("Failed to marshal public key for the second time: %s", err)
        return pub
    }
    if not bytes::equal(pub_bytes2, block.bytes) {
        t.common.errorf("Reserialization of public key didn't match. got %x, want %x", pub_bytes2, block.bytes)
    }
    return pub
}

export function test_parse_pkix_public_key(mutable t: &testing::T) {
    t.run("RSA", function(mutable t: &testing::T) {
        let pub = test_parse_pkix_public_key_inner(t, pem_public_key)
        let (_, ok) = try_as<&rsa::PublicKey>(pub)
        if not ok {
            t.common.errorf("Value returned from ParsePKIXPublicKey was not an RSA public key")
        }
    })
    t.run("Ed25519", function(mutable t: &testing::T) {
        let pub = test_parse_pkix_public_key_inner(t, pem_ed25519_key)
        let (_, ok) = try_as<ed25519::PublicKey>(pub)
        if not ok {
            t.common.errorf("Value returned from ParsePKIXPublicKey was not an Ed25519 public key")
        }
    })
    t.run("X25519", function(mutable t: &testing::T) {
        let pub = test_parse_pkix_public_key_inner(t, pem_x25519_key)
        let (mutable k, ok) = try_as<&ecdh::PublicKey>(pub)
        if not ok or k.curve() != ecdh::x25519() {
            t.common.errorf("Value returned from ParsePKIXPublicKey was not an X25519 public key")
        }
    })
}

let pem_public_key = "-----BEGIN PUBLIC KEY-----\nMIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEA3VoPN9PKUjKFLMwOge6+\nwnDi8sbETGIx2FKXGgqtAKpzmem53kRGEQg8WeqRmp12wgp74TGpkEXsGae7RS1k\nenJCnma4fii+noGH7R0qKgHvPrI2Bwa9hzsH8tHxpyM3qrXslOmD45EH9SxIDUBJ\nFehNdaPbLP1gFyahKMsdfxFJLUvbUycuZSJ2ZnIgeVxwm4qbSvZInL9Iu4FzuPtg\nfINKcbbovy1qq4KvPIrXzhbY3PWDc6btxCf3SE0JdE1MCPThntB62/bLMSQ7xdDR\nFF53oIpvxe/SCOymfWq/LW849Ytv3Xwod0+wzAP8STXG4HSELS4UedPYeHJJJYcZ\n+QIDAQAB\n-----END PUBLIC KEY-----\n"

let pem_private_key = testing_key("\n-----BEGIN RSA TESTING KEY-----\nMIICXAIBAAKBgQCxoeCUW5KJxNPxMp+KmCxKLc1Zv9Ny+4CFqcUXVUYH69L3mQ7v\nIWrJ9GBfcaA7BPQqUlWxWM+OCEQZH1EZNIuqRMNQVuIGCbz5UQ8w6tS0gcgdeGX7\nJ7jgCQ4RK3F/PuCM38QBLaHx988qG8NMc6VKErBjctCXFHQt14lerd5KpQIDAQAB\nAoGAYrf6Hbk+mT5AI33k2Jt1kcweodBP7UkExkPxeuQzRVe0KVJw0EkcFhywKpr1\nV5eLMrILWcJnpyHE5slWwtFHBG6a5fLaNtsBBtcAIfqTQ0Vfj5c6SzVaJv0Z5rOd\n7gQF6isy3t3w9IF3We9wXQKzT6q5ypPGdm6fciKQ8RnzREkCQQDZwppKATqQ41/R\nvhSj90fFifrGE6aVKC1hgSpxGQa4oIdsYYHwMzyhBmWW9Xv/R+fPyr8ZwPxp2c12\n33QwOLPLAkEA0NNUb+z4ebVVHyvSwF5jhfJxigim+s49KuzJ1+A2RaSApGyBZiwS\nrWvWkB471POAKUYt5ykIWVZ83zcceQiNTwJBAMJUFQZX5GDqWFc/zwGoKkeR49Yi\nMTXIvf7Wmv6E++eFcnT461FlGAUHRV+bQQXGsItR/opIG7mGogIkVXa3E1MCQARX\nAAA7eoZ9AEHflUeuLn9QJI/r0hyQQLEtrpwv6rDT1GCWaLII5HJ6NUFVf4TTcqxo\n6vdM4QGKTJoO+SaCyP0CQFdpcxSAuzpFcKv0IlJ8XzS/cy+mweCMwyJ1PFEc4FX6\nwg/HcAJWY60xZTJDFN+Qfx8ZQvBEin6c2/h+zZi5IVY=\n-----END RSA TESTING KEY-----\n")

// pem_ed25519_key is the example from RFC 8410, Section 4.
let pem_ed25519_key = "\n-----BEGIN PUBLIC KEY-----\nMCowBQYDK2VwAyEAGb9ECWmEzf6FQbrBZ9w7lshQhqowtrbLDFw4rXAxZuE=\n-----END PUBLIC KEY-----\n"

// pem_x25519_key was generated from pemX25519Key with "openssl pkey -pubout".
let pem_x25519_key = "\n-----BEGIN PUBLIC KEY-----\nMCowBQYDK2VuAyEA5yGXrH/6OzxuWEhEWS01/f4OP+Of3Yrddy6/J1kDTVM=\n-----END PUBLIC KEY-----\n"

export function test_pkix_mismatch_public_key_format(mutable t: &testing::T) {
    const PKCS1_PUBLIC_KEY = "308201080282010100817cfed98bcaa2e2a57087451c7674e0c675686dc33ff1268b0c2a6ee0202dec710858ee1c31bdf5e7783582e8ca800be45f3275c6576adc35d98e26e95bb88ca5beb186f853b8745d88bc9102c5f38753bcda519fb05948d5c77ac429255ff8aaf27d9f45d1586e95e2e9ba8a7cb771b8a09dd8c8fed3f933fd9b439bc9f30c475953418ef25f71a2b6496f53d94d39ce850aa0cc75d445b5f5b4f4ee4db78ab197a9a8d8a852f44529a007ac0ac23d895928d60ba538b16b0b087a7f903ed29770e215019b77eaecc360f35f7ab11b6d735978795b2c4a74e5bdea4dc6594cd67ed752a108e666729a753ab36d6c4f606f8760f507e1765be8cd744007e629020103"
    const ERROR_CONTAINS = "use ParsePKCS1PublicKey instead"
    let (der_bytes, _) = hex::decode_string(PKCS1_PUBLIC_KEY)
    let (_, err) = parse_pkix_public_key(der_bytes)
    if not strings::contains(err.error(), ERROR_CONTAINS) {
        t.common.errorf("expected error containing %q, got %s", ERROR_CONTAINS, err)
    }
}

let mutable test_private_key: &rsa::PrivateKey = nil

function init() {
    let (block, _) = pem::decode(pem_private_key as [byte])
    let mutable err: Error = nil
    {
        (test_private_key, err) = parse_pkcs1_private_key(block.bytes)
        if err != nil {
            panic("Failed to parse private key: " + err.error())
        }
    }
}

function big_from_string(s: string) -> &big::Int {
    let mutable ret = &big::Int {}
    ret.set_string(s, 10)
    return ret
}

function from_base10(base10: string) -> &big::Int {
    let mutable i = &big::Int {}
    i.set_string(base10, 10)
    return i
}

function big_from_hex_string(s: string) -> &big::Int {
    let mutable ret = &big::Int {}
    ret.set_string(s, 16)
    return ret
}

let mutable rsa_private_key = &rsa::PrivateKey { public_key: rsa::PublicKey { n: big_from_string("124737666279038955318614287965056875799409043964547386061640914307192830334599556034328900586693254156136128122194531292927142396093148164407300419162827624945636708870992355233833321488652786796134504707628792159725681555822420087112284637501705261187690946267527866880072856272532711620639179596808018872997"), e: 65537 }, d: big_from_string("69322600686866301945688231018559005300304807960033948687567105312977055197015197977971637657636780793670599180105424702854759606794705928621125408040473426339714144598640466128488132656829419518221592374964225347786430566310906679585739468938549035854760501049443920822523780156843263434219450229353270690889"), primes: [big_from_string("11405025354575369741595561190164746858706645478381139288033759331174478411254205003127028642766986913445391069745480057674348716675323735886284176682955723"), big_from_string("10937079261204603443118731009201819560867324167189758120988909645641782263430128449826989846631183550578761324239709121189827307416350485191350050332642639")] }

export function test_marshal_rsa_private_key(mutable t: &testing::T) {
    let mutable priv = &rsa::PrivateKey { public_key: rsa::PublicKey { n: from_base10("16346378922382193400538269749936049106320265317511766357599732575277382844051791096569333808598921852351577762718529818072849191122419410612033592401403764925096136759934497687765453905884149505175426053037420486697072448609022753683683718057795566811401938833367954642951433473337066311978821180526439641496973296037000052546108507805269279414789035461158073156772151892452251106173507240488993608650881929629163465099476849643165682709047462010581308719577053905787496296934240246311806555924593059995202856826239801816771116902778517096212527979497399966526283516447337775509777558018145573127308919204297111496233"), e: 3 }, d: from_base10("10897585948254795600358846499957366070880176878341177571733155050184921896034527397712889205732614568234385175145686545381899460748279607074689061600935843283397424506622998458510302603922766336783617368686090042765718290914099334449154829375179958369993407724946186243249568928237086215759259909861748642124071874879861299389874230489928271621259294894142840428407196932444474088857746123104978617098858619445675532587787023228852383149557470077802718705420275739737958953794088728369933811184572620857678792001136676902250566845618813972833750098806496641114644760255910789397593428910198080271317419213080834885003"), primes: [from_base10("1025363189502892836833747188838978207017355117492483312747347695538428729137306368764177201532277413433182799108299960196606011786562992097313508180436744488171474690412562218914213688661311117337381958560443"), from_base10("3467903426626310123395340254094941045497208049900750380025518552334536945536837294961497712862519984786362199788654739924501424784631315081391467293694361474867825728031147665777546570788493758372218019373"), from_base10("4597024781409332673052708605078359346966325141767460991205742124888960305710298765592730135879076084498363772408626791576005136245060321874472727132746643162385746062759369754202494417496879741537284589047")] }
    let der_bytes = marshal_pkcs1_private_key(priv)
    let (priv2, err) = parse_pkcs1_private_key(der_bytes)
    if err != nil {
        t.common.errorf("error parsing serialized key: %s", err)
        return
    }
    if priv.public_key.n.cmp(priv2.public_key.n) != 0 or priv.public_key.e != priv2.public_key.e or priv.d.cmp(priv2.d) != 0 or priv2.primes.length() != 3 or priv.primes[0].cmp(priv2.primes[0]) != 0 or priv.primes[1].cmp(priv2.primes[1]) != 0 or priv.primes[2].cmp(priv2.primes[2]) != 0 {
        t.common.errorf("wrong priv:\ngot  %+v\nwant %+v", priv2, priv)
    }
    if priv.precomputed.dp == nil {
        t.common.fatalf("Precomputed.Dp is nil")
    }
}

export function test_marshal_rsa_private_key_invalid(mutable t: &testing::T) {
    let (block, _) = pem::decode(strings::replace_all("-----BEGIN RSA TESTING KEY-----\nMIIEowIBAAKCAQEAsPnoGUOnrpiSqt4XynxA+HRP7S+BSObI6qJ7fQAVSPtRkqso\ntWxQYLEYzNEx5ZSHTGypibVsJylvCfuToDTfMul8b/CZjP2Ob0LdpYrNH6l5hvFE\n89FU1nZQF15oVLOpUgA7wGiHuEVawrGfey92UE68mOyUVXGweJIVDdxqdMoPvNNU\nl86BU02vlBiESxOuox+dWmuVV7vfYZ79Toh/LUK43YvJh+rhv4nKuF7iHjVjBd9s\nB6iDjj70HFldzOQ9r8SRI+9NirupPTkF5AKNe6kUhKJ1luB7S27ZkvB3tSTT3P59\n3VVJvnzOjaA1z6Cz+4+eRvcysqhrRgFlwI9TEwIDAQABAoIBAEEYiyDP29vCzx/+\ndS3LqnI5BjUuJhXUnc6AWX/PCgVAO+8A+gZRgvct7PtZb0sM6P9ZcLrweomlGezI\nFrL0/6xQaa8bBr/ve/a8155OgcjFo6fZEw3Dz7ra5fbSiPmu4/b/kvrg+Br1l77J\naun6uUAs1f5B9wW+vbR7tzbT/mxaUeDiBzKpe15GwcvbJtdIVMa2YErtRjc1/5B2\nBGVXyvlJv0SIlcIEMsHgnAFOp1ZgQ08aDzvilLq8XVMOahAhP1O2A3X8hKdXPyrx\nIVWE9bS9ptTo+eF6eNl+d7htpKGEZHUxinoQpWEBTv+iOoHsVunkEJ3vjLP3lyI/\nfY0NQ1ECgYEA3RBXAjgvIys2gfU3keImF8e/TprLge1I2vbWmV2j6rZCg5r/AS0u\npii5CvJ5/T5vfJPNgPBy8B/yRDs+6PJO1GmnlhOkG9JAIPkv0RBZvR0PMBtbp6nT\nY3yo1lwamBVBfY6rc0sLTzosZh2aGoLzrHNMQFMGaauORzBFpY5lU50CgYEAzPHl\nu5DI6Xgep1vr8QvCUuEesCOgJg8Yh1UqVoY/SmQh6MYAv1I9bLGwrb3WW/7kqIoD\nfj0aQV5buVZI2loMomtU9KY5SFIsPV+JuUpy7/+VE01ZQM5FdY8wiYCQiVZYju9X\nWz5LxMNoz+gT7pwlLCsC4N+R8aoBk404aF1gum8CgYAJ7VTq7Zj4TFV7Soa/T1eE\nk9y8a+kdoYk3BASpCHJ29M5R2KEA7YV9wrBklHTz8VzSTFTbKHEQ5W5csAhoL5Fo\nqoHzFFi3Qx7MHESQb9qHyolHEMNx6QdsHUn7rlEnaTTyrXh3ifQtD6C0yTmFXUIS\nCW9wKApOrnyKJ9nI0HcuZQKBgQCMtoV6e9VGX4AEfpuHvAAnMYQFgeBiYTkBKltQ\nXwozhH63uMMomUmtSG87Sz1TmrXadjAhy8gsG6I0pWaN7QgBuFnzQ/HOkwTm+qKw\nAsrZt4zeXNwsH7QXHEJCFnCmqw9QzEoZTrNtHJHpNboBuVnYcoueZEJrP8OnUG3r\nUjmopwKBgAqB2KYYMUqAOvYcBnEfLDmyZv9BTVNHbR2lKkMYqv5LlvDaBxVfilE0\n2riO4p6BaAdvzXjKeRrGNEKoHNBpOSfYCOM16NjL8hIZB1CaV3WbT5oY+jp7Mzd5\n7d56RZOE+ERK2uz/7JX9VSsM/LbH9pJibd4e8mikDS9ntciqOH/3\n-----END RSA TESTING KEY-----", "TESTING KEY", "PRIVATE KEY") as [byte])
    let (test_rsa2048, _) = parse_pkcs1_private_key(block.bytes)
    let mutable broken = *test_rsa2048
    broken.precomputed.dp = (&big::Int {}).set_uint64(42)
    let (mutable parsed, mutable err) = parse_pkcs1_private_key(marshal_pkcs1_private_key(&broken))
    if err == nil {
        t.common.errorf("expected error, got success")
    }
    t.setenv("GODEBUG", "x509rsacrt=0")
    (parsed, err) = parse_pkcs1_private_key(marshal_pkcs1_private_key(&broken))
    if err != nil {
        t.common.fatalf("expected success, got error: %v", err)
    }
    if parsed.precomputed.dp.cmp(test_rsa2048.precomputed.dp) != 0 {
        t.common.errorf("Dp recomputation failed: got %v, want %v", parsed.precomputed.dp, test_rsa2048.precomputed.dp)
    }
}

export function test_marshal_rsa_public_key(mutable t: &testing::T) {
    let mutable pub = &rsa::PublicKey { n: from_base10("16346378922382193400538269749936049106320265317511766357599732575277382844051791096569333808598921852351577762718529818072849191122419410612033592401403764925096136759934497687765453905884149505175426053037420486697072448609022753683683718057795566811401938833367954642951433473337066311978821180526439641496973296037000052546108507805269279414789035461158073156772151892452251106173507240488993608650881929629163465099476849643165682709047462010581308719577053905787496296934240246311806555924593059995202856826239801816771116902778517096212527979497399966526283516447337775509777558018145573127308919204297111496233"), e: 3 }
    let der_bytes = marshal_pkcs1_public_key(pub)
    let (pub2, mutable err) = parse_pkcs1_public_key(der_bytes)
    if err != nil {
        t.common.errorf("ParsePKCS1PublicKey: %s", err)
    }
    if pub.n.cmp(pub2.n) != 0 or pub.e != pub2.e {
        t.common.errorf("ParsePKCS1PublicKey = %+v, want %+v", pub, pub2)
    }
    let mutable der_bytes2: [byte] = nil
    (der_bytes2, err) = asn1::marshal(*pub)
    if err != nil {
        t.common.errorf("Marshal(rsa.PublicKey): %v", err)
    } else if not bytes::equal(der_bytes, der_bytes2) {
        t.common.errorf("Marshal(rsa.PublicKey) = %x, want %x", der_bytes2, der_bytes)
    }
    let pub3 = &rsa::PublicKey {}
    let mutable rest: [byte] = nil
    (rest, err) = asn1::unmarshal(der_bytes, pub3)
    if err != nil {
        t.common.errorf("Unmarshal(rsa.PublicKey): %v", err)
    }
    if rest.length() != 0 or pub.n.cmp(pub3.n) != 0 or pub.e != pub3.e {
        t.common.errorf("Unmarshal(rsa.PublicKey) = %+v, %q want %+v, %q", pub, rest, pub2, nil as [byte])
    }
    let public_keys: [struct { der_bytes: [byte], expected_err_substr: string }] = [
        struct { der_bytes: [byte], expected_err_substr: string } { der_bytes: [0x30, 6, 0x02, 1, 17, 0x02, 1, 3] },
        struct { der_bytes: [byte], expected_err_substr: string } { der_bytes: [0x30, 6, 0x02, 1, 0xff, 0x02, 1, 3], expected_err_substr: "zero or negative" },
        struct { der_bytes: [byte], expected_err_substr: string } { der_bytes: [0x30, 6, 0x02, 1, 17, 0x02, 1, 0xff], expected_err_substr: "zero or negative" },
        struct { der_bytes: [byte], expected_err_substr: string } { der_bytes: [0x30, 6, 0x02, 1, 17, 0x02, 1, 3, 1], expected_err_substr: "trailing data" },
        struct { der_bytes: [byte], expected_err_substr: string } { der_bytes: [0x30, 9, 0x02, 1, 17, 0x02, 4, 0x7f, 0xff, 0xff, 0xff] },
        struct { der_bytes: [byte], expected_err_substr: string } { der_bytes: [0x30, 10, 0x02, 1, 17, 0x02, 5, 0x00, 0x80, 0x00, 0x00, 0x00], expected_err_substr: "large" }
    ]
    for (i, test) in public_keys {
        let should_fail = test.expected_err_substr.length() > 0
        let (pub, err) = parse_pkcs1_public_key(test.der_bytes)
        if should_fail {
            if err == nil {
                t.common.errorf("#%d: unexpected success, got %#v", i, pub)
            } else if not strings::contains(err.error(), test.expected_err_substr) {
                t.common.errorf("#%d: expected error containing %q, got %s", i, test.expected_err_substr, err)
            }
        } else {
            if err != nil {
                t.common.errorf("#%d: unexpected failure: %s", i, err)
                continue
            }
            let reserialized = marshal_pkcs1_public_key(pub)
            if not bytes::equal(reserialized, test.der_bytes) {
                t.common.errorf("#%d: failed to reserialize: got %x, expected %x", i, reserialized, test.der_bytes)
            }
        }
    }
}

struct MatchHostnamesTest {
    pattern: string,
    host: string,
    ok: boolean,
}

let match_hostnames_tests: [MatchHostnamesTest] = [
    MatchHostnamesTest { pattern: "a.b.c", host: "a.b.c", ok: true },
    MatchHostnamesTest { pattern: "a.b.c", host: "b.b.c", ok: false },
    MatchHostnamesTest { pattern: "", host: "b.b.c", ok: false },
    MatchHostnamesTest { pattern: "a.b.c", host: "", ok: false },
    MatchHostnamesTest { pattern: "example.com", host: "example.com", ok: true },
    MatchHostnamesTest { pattern: "example.com", host: "www.example.com", ok: false },
    MatchHostnamesTest { pattern: "*.example.com", host: "example.com", ok: false },
    MatchHostnamesTest { pattern: "*.example.com", host: "www.example.com", ok: true },
    MatchHostnamesTest { pattern: "*.example.com", host: "www.example.com.", ok: true },
    MatchHostnamesTest { pattern: "*.example.com", host: "xyz.www.example.com", ok: false },
    MatchHostnamesTest { pattern: "*.example.com", host: "https://www.example.com", ok: false },
    MatchHostnamesTest { pattern: "*.example..com", host: "www.example..com", ok: false },
    MatchHostnamesTest { pattern: "www.example..com", host: "www.example..com", ok: true },
    MatchHostnamesTest { pattern: "*.*.example.com", host: "xyz.www.example.com", ok: false },
    MatchHostnamesTest { pattern: "*.www.*.com", host: "xyz.www.example.com", ok: false },
    MatchHostnamesTest { pattern: "*bar.example.com", host: "foobar.example.com", ok: false },
    MatchHostnamesTest { pattern: "f*.example.com", host: "foobar.example.com", ok: false },
    MatchHostnamesTest { pattern: "www.example.com", host: "*.example.com", ok: false },
    MatchHostnamesTest { pattern: "", host: ".", ok: false },
    MatchHostnamesTest { pattern: ".", host: "", ok: false },
    MatchHostnamesTest { pattern: ".", host: ".", ok: false },
    MatchHostnamesTest { pattern: "example.com", host: "example.com.", ok: true },
    MatchHostnamesTest { pattern: "example.com.", host: "example.com", ok: false },
    MatchHostnamesTest { pattern: "example.com.", host: "example.com.", ok: true },
    MatchHostnamesTest { pattern: "*.com.", host: "example.com.", ok: false },
    MatchHostnamesTest { pattern: "*.com.", host: "example.com", ok: false },
    MatchHostnamesTest { pattern: "*.com", host: "example.com", ok: true },
    MatchHostnamesTest { pattern: "*.com", host: "example.com.", ok: true },
    MatchHostnamesTest { pattern: "foo:bar", host: "foo:bar", ok: true },
    MatchHostnamesTest { pattern: "*.foo:bar", host: "xxx.foo:bar", ok: false },
    MatchHostnamesTest { pattern: "*.2.3.4", host: "1.2.3.4", ok: false },
    MatchHostnamesTest { pattern: "*.2.3.4", host: "[1.2.3.4]", ok: false },
    MatchHostnamesTest { pattern: "*:4860:4860::8888", host: "2001:4860:4860::8888", ok: false },
    MatchHostnamesTest { pattern: "*:4860:4860::8888", host: "[2001:4860:4860::8888]", ok: false },
    MatchHostnamesTest { pattern: "2001:4860:4860::8888", host: "2001:4860:4860::8888", ok: false },
    MatchHostnamesTest { pattern: "2001:4860:4860::8888", host: "[2001:4860:4860::8888]", ok: false },
    MatchHostnamesTest { pattern: "[2001:4860:4860::8888]", host: "2001:4860:4860::8888", ok: false },
    MatchHostnamesTest { pattern: "[2001:4860:4860::8888]", host: "[2001:4860:4860::8888]", ok: false }
]

export function test_match_hostnames(mutable t: &testing::T) {
    for (i, test) in match_hostnames_tests {
        let mutable c = &Certificate { dns_names: [test.pattern] }
        let r = c.verify_hostname(test.host) == nil
        if r != test.ok {
            t.common.errorf("#%d mismatch got: %t want: %t when matching '%s' against '%s'", i, r, test.ok, test.host, test.pattern)
        }
    }
}

export function test_match_ip(mutable t: &testing::T) {
    let mutable c = &Certificate { dns_names: ["*.foo.bar.baz"], subject: pkix::Name { common_name: "*.foo.bar.baz" } }
    let mutable err = c.verify_hostname("quux.foo.bar.baz")
    if err != nil {
        t.common.fatalf("VerifyHostname(quux.foo.bar.baz): %v", err)
    }
    c = &Certificate { dns_names: ["*.2.3.4"], subject: pkix::Name { common_name: "*.2.3.4" } }
    err = c.verify_hostname("1.2.3.4")
    if err == nil {
        t.common.fatalf("VerifyHostname(1.2.3.4) should have failed, did not")
    }
    c = &Certificate { ip_addresses: [net::parse_ip("127.0.0.1"), net::parse_ip("::1")] }
    err = c.verify_hostname("127.0.0.1")
    if err != nil {
        t.common.fatalf("VerifyHostname(127.0.0.1): %v", err)
    }
    err = c.verify_hostname("::1")
    if err != nil {
        t.common.fatalf("VerifyHostname(::1): %v", err)
    }
    err = c.verify_hostname("[::1]")
    if err != nil {
        t.common.fatalf("VerifyHostname([::1]): %v", err)
    }
}

export function test_certificate_parse(mutable t: &testing::T) {
    let (s, _) = base64::std_encoding.decode_string(cert_bytes)
    let (mutable certs, mutable err) = parse_certificates(s)
    if err != nil {
        t.common.error(err)
    }
    if certs.length() != 2 {
        t.common.errorf("Wrong number of certs: got %d want 2", certs.length())
        return
    }
    err = certs[0].check_signature_from(certs[1])
    if err != nil {
        t.common.error(err)
    }
    {
        let err = certs[0].verify_hostname("mail.google.com")
        if err != nil {
            t.common.error(err)
        }
    }
    const EXPECTED_EXTENSIONS = 10
    {
        let n = certs[0].extensions.length()
        if n != EXPECTED_EXTENSIONS {
            t.common.errorf("want %d extensions, got %d", EXPECTED_EXTENSIONS, n)
        }
    }
}

export function test_certificate_equal_on_nil(mutable t: &testing::T) {
    let mutable c_non_nil = &Certificate {}
    let mutable c_nil1: &Certificate = nil
    let mutable c_nil2: &Certificate = nil
    if not c_nil1.equal(c_nil2) {
        t.common.error("Nil certificates: cNil1 is not equal to cNil2")
    }
    if not c_nil2.equal(c_nil1) {
        t.common.error("Nil certificates: cNil2 is not equal to cNil1")
    }
    if c_nil1.equal(c_non_nil) {
        t.common.error("Unexpectedly cNil1 is equal to cNonNil")
    }
    if c_non_nil.equal(c_nil1) {
        t.common.error("Unexpectedly cNonNil is equal to cNil1")
    }
}

export function test_mismatched_signature_algorithm(mutable t: &testing::T) {
    let (der, _) = pem::decode(rsa_pss_self_signed_pem as [byte])
    if der == nil {
        t.common.fatal("Failed to find PEM block")
    }
    let (mutable cert, mutable err) = parse_certificate(der.bytes)
    if err != nil {
        t.common.fatal(err)
    }
    {
        err = cert.check_signature(ECDSA_WITH_SHA256, nil, nil)
        if err == nil {
            t.common.fatal("CheckSignature unexpectedly return no error")
        }
    }
    const EXPECTED_SUBSTRING = " but have public key of type "
    if not strings::contains(err.error(), EXPECTED_SUBSTRING) {
        t.common.errorf("Expected error containing %q, but got %q", EXPECTED_SUBSTRING, err)
    }
}

let cert_bytes = "MIIE0jCCA7qgAwIBAgIQWcvS+TTB3GwCAAAAAGEAWzANBgkqhkiG9w0BAQsFADBCMQswCQYD" + "VQQGEwJVUzEeMBwGA1UEChMVR29vZ2xlIFRydXN0IFNlcnZpY2VzMRMwEQYDVQQDEwpHVFMg" + "Q0EgMU8xMB4XDTIwMDQwMTEyNTg1NloXDTIwMDYyNDEyNTg1NlowaTELMAkGA1UEBhMCVVMx" + "EzARBgNVBAgTCkNhbGlmb3JuaWExFjAUBgNVBAcTDU1vdW50YWluIFZpZXcxEzARBgNVBAoT" + "Ckdvb2dsZSBMTEMxGDAWBgNVBAMTD21haWwuZ29vZ2xlLmNvbTBZMBMGByqGSM49AgEGCCqG" + "SM49AwEHA0IABO+dYiPnkFl+cZVf6mrWeNp0RhQcJSBGH+sEJxjvc+cYlW3QJCnm57qlpFdd" + "pz3MPyVejvXQdM6iI1mEWP4C2OujggJmMIICYjAOBgNVHQ8BAf8EBAMCB4AwEwYDVR0lBAww" + "CgYIKwYBBQUHAwEwDAYDVR0TAQH/BAIwADAdBgNVHQ4EFgQUI6pZhnQ/lQgmPDwSKR2A54G7" + "AS4wHwYDVR0jBBgwFoAUmNH4bhDrz5vsYJ8YkBug630J/SswZAYIKwYBBQUHAQEEWDBWMCcG" + "CCsGAQUFBzABhhtodHRwOi8vb2NzcC5wa2kuZ29vZy9ndHMxbzEwKwYIKwYBBQUHMAKGH2h0" + "dHA6Ly9wa2kuZ29vZy9nc3IyL0dUUzFPMS5jcnQwLAYDVR0RBCUwI4IPbWFpbC5nb29nbGUu" + "Y29tghBpbmJveC5nb29nbGUuY29tMCEGA1UdIAQaMBgwCAYGZ4EMAQICMAwGCisGAQQB1nkC" + "BQMwLwYDVR0fBCgwJjAkoCKgIIYeaHR0cDovL2NybC5wa2kuZ29vZy9HVFMxTzEuY3JsMIIB" + "AwYKKwYBBAHWeQIEAgSB9ASB8QDvAHYAsh4FzIuizYogTodm+Su5iiUgZ2va+nDnsklTLe+L" + "kF4AAAFxNgmxKgAABAMARzBFAiEA12/OHdTGXQ3qHHC3NvYCyB8aEz/+ZFOLCAI7lhqj28sC" + "IG2/7Yz2zK6S6ai+dH7cTMZmoFGo39gtaTqtZAqEQX7nAHUAXqdz+d9WwOe1Nkh90EngMnqR" + "mgyEoRIShBh1loFxRVgAAAFxNgmxTAAABAMARjBEAiA7PNq+MFfv6O9mBkxFViS2TfU66yRB" + "/njcebWglLQjZQIgOyRKhxlEizncFRml7yn4Bg48ktXKGjo+uiw6zXEINb0wDQYJKoZIhvcN" + "AQELBQADggEBADM2Rh306Q10PScsolYMxH1B/K4Nb2WICvpY0yDPJFdnGjqCYym196TjiEvs" + "R6etfeHdyzlZj6nh82B4TVyHjiWM02dQgPalOuWQcuSy0OvLh7F1E7CeHzKlczdFPBTOTdM1" + "RDTxlvw1bAqc0zueM8QIAyEy3opd7FxAcGQd5WRIJhzLBL+dbbMOW/LTeW7cm/Xzq8cgCybN" + "BSZAvhjseJ1L29OlCTZL97IfnX0IlFQzWuvvHy7V2B0E3DHlzM0kjwkkCKDUUp/wajv2NZKC" + "TkhEyERacZRKc9U0ADxwsAzHrdz5+5zfD2usEV/MQ5V6d8swLXs+ko0X6swrd4YCiB8wggRK" + "MIIDMqADAgECAg0B47SaoY2KqYElaVC4MA0GCSqGSIb3DQEBCwUAMEwxIDAeBgNVBAsTF0ds" + "b2JhbFNpZ24gUm9vdCBDQSAtIFIyMRMwEQYDVQQKEwpHbG9iYWxTaWduMRMwEQYDVQQDEwpH" + "bG9iYWxTaWduMB4XDTE3MDYxNTAwMDA0MloXDTIxMTIxNTAwMDA0MlowQjELMAkGA1UEBhMC" + "VVMxHjAcBgNVBAoTFUdvb2dsZSBUcnVzdCBTZXJ2aWNlczETMBEGA1UEAxMKR1RTIENBIDFP" + "MTCCASIwDQYJKoZIhvcNAQEBBQADggEPADCCAQoCggEBANAYz0XUi83TnORA73603WkhG8nP" + "PI5MdbkPMRmEPZ48Ke9QDRCTbwWAgJ8qoL0SSwLhPZ9YFiT+MJ8LdHdVkx1L903hkoIQ9lGs" + "DMOyIpQPNGuYEEnnC52DOd0gxhwt79EYYWXnI4MgqCMS/9Ikf9Qv50RqW03XUGawr55CYwX7" + "4BzEY2Gvn2oz/2KXvUjZ03wUZ9x13C5p6PhteGnQtxAFuPExwjsk/RozdPgj4OxrGYoWxuPN" + "pM0L27OkWWA4iDutHbnGjKdTG/y82aSrvN08YdeTFZjugb2P4mRHIEAGTtesl+i5wFkSoUkl" + "I+TtcDQspbRjfPmjPYPRzW0krAcCAwEAAaOCATMwggEvMA4GA1UdDwEB/wQEAwIBhjAdBgNV" + "HSUEFjAUBggrBgEFBQcDAQYIKwYBBQUHAwIwEgYDVR0TAQH/BAgwBgEB/wIBADAdBgNVHQ4E" + "FgQUmNH4bhDrz5vsYJ8YkBug630J/SswHwYDVR0jBBgwFoAUm+IHV2ccHsBqBt5ZtJot39wZ" + "hi4wNQYIKwYBBQUHAQEEKTAnMCUGCCsGAQUFBzABhhlodHRwOi8vb2NzcC5wa2kuZ29vZy9n" + "c3IyMDIGA1UdHwQrMCkwJ6AloCOGIWh0dHA6Ly9jcmwucGtpLmdvb2cvZ3NyMi9nc3IyLmNy" + "bDA/BgNVHSAEODA2MDQGBmeBDAECAjAqMCgGCCsGAQUFBwIBFhxodHRwczovL3BraS5nb29n" + "L3JlcG9zaXRvcnkvMA0GCSqGSIb3DQEBCwUAA4IBAQAagD42efvzLqlGN31eVBY1rsdOCJn+" + "vdE0aSZSZgc9CrpJy2L08RqO/BFPaJZMdCvTZ96yo6oFjYRNTCBlD6WW2g0W+Gw7228EI4hr" + "OmzBYL1on3GO7i1YNAfw1VTphln9e14NIZT1jMmo+NjyrcwPGvOap6kEJ/mjybD/AnhrYbrH" + "NSvoVvpPwxwM7bY8tEvq7czhPOzcDYzWPpvKQliLzBYhF0C8otZm79rEFVvNiaqbCSbnMtIN" + "bmcgAlsQsJAJnAwfnq3YO+qh/GzoEFwIUhlRKnG7rHq13RXtK8kIKiyKtKYhq2P/11JJUNCJ" + "t63yr/tQri/hlQ3zRq2dnPXK"

function parse_cidr(s: string) -> &net::IPNet {
    let (_, net, err) = net::parse_cidr(s)
    if err != nil {
        panic(err)
    }
    return net
}

function parse_uri(s: string) -> &url::URL {
    let (uri, err) = url::parse(s)
    if err != nil {
        panic(err)
    }
    return uri
}

export function test_create_self_signed_certificate(mutable t: &testing::T) {
    let random = rand::reader
    let (mutable ecdsa_priv, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatalf("Failed to generate ECDSA key: %s", err)
    }
    let mutable ed25519_pub: ed25519::PublicKey = nil
    let mutable ed25519_priv: ed25519::PrivateKey = nil
    (ed25519_pub, ed25519_priv, err) = ed25519::generate_key(random)
    if err != nil {
        t.common.fatalf("Failed to generate Ed25519 key: %s", err)
    }
    struct Test {
        name: string,
        pub: any,
        priv: any,
        check_sig: boolean,
        sig_algo: SignatureAlgorithm,
    }
    let mutable tests: [Test] = [Test {
        name: "RSA/RSA",
        pub: &test_private_key.public_key,
        priv: test_private_key,
        check_sig: true,
        sig_algo: SHA384_WITH_RSA,
    }, Test {
        name: "RSA/ECDSA",
        pub: &test_private_key.public_key,
        priv: ecdsa_priv,
        check_sig: false,
        sig_algo: ECDSA_WITH_SHA384,
    }, Test {
        name: "ECDSA/RSA",
        pub: &ecdsa_priv.public_key,
        priv: test_private_key,
        check_sig: false,
        sig_algo: SHA256_WITH_RSA,
    }, Test {
        name: "ECDSA/ECDSA",
        pub: &ecdsa_priv.public_key,
        priv: ecdsa_priv,
        check_sig: true,
        sig_algo: ECDSA_WITH_SHA256,
    }, Test {
        name: "RSAPSS/RSAPSS",
        pub: &test_private_key.public_key,
        priv: test_private_key,
        check_sig: true,
        sig_algo: SHA256_WITH_RSAPSS,
    }, Test {
        name: "ECDSA/RSAPSS",
        pub: &ecdsa_priv.public_key,
        priv: test_private_key,
        check_sig: false,
        sig_algo: SHA256_WITH_RSAPSS,
    }, Test {
        name: "RSAPSS/ECDSA",
        pub: &test_private_key.public_key,
        priv: ecdsa_priv,
        check_sig: false,
        sig_algo: ECDSA_WITH_SHA384,
    }, Test { name: "Ed25519", pub: ed25519_pub, priv: ed25519_priv, check_sig: true, sig_algo: PURE_ED25519 }]
    if fips140::version() != "v1.0.0" {
        let (mutable mldsa_priv, err) = mldsa::generate_key(mldsa::mldsa44())
        if err != nil {
            t.common.fatalf("Failed to generate ML-DSA-44 key: %s", err)
        }
        tests = tests.appending(Test { name: "ML-DSA-44", pub: mldsa_priv.public_key(), priv: mldsa_priv, check_sig: true, sig_algo: MLDSA44 })
    }
    let test_ext_key_usage: [ExtKeyUsage] = [EXT_KEY_USAGE_CLIENT_AUTH, EXT_KEY_USAGE_SERVER_AUTH]
    let test_unknown_ext_key_usage: [asn1::ObjectIdentifier] = [[1, 2, 3], [2, 59, 1]]
    let extra_extension_data = "extra extension" as [byte]
    for test in tests {
        let common_name = "test.example.com"
        let mutable template = Certificate {
            serial_number: big::new_int(1),
            subject: pkix::Name {
                common_name: common_name,
                organization: ["Σ Acme Co"],
                country: ["US"],
                extra_names: [pkix::AttributeTypeAndValue { type: [2, 5, 4, 42], value: "Gopher" }, pkix::AttributeTypeAndValue { type: [2, 5, 4, 6], value: "NL" }],
            },
            not_before: time::unix(1000, 0),
            not_after: time::unix(100000, 0),
            signature_algorithm: test.sig_algo,
            subject_key_id: [1, 2, 3, 4],
            key_usage: KEY_USAGE_CERT_SIGN,
            ext_key_usage: test_ext_key_usage,
            unknown_ext_key_usage: test_unknown_ext_key_usage,
            basic_constraints_valid: true,
            is_ca: true,
            ocsp_server: ["http://ocsp.example.com"],
            issuing_certificate_url: ["http://crt.example.com/ca1.crt"],
            dns_names: ["test.example.com"],
            email_addresses: ["gopher@golang.org"],
            ip_addresses: [net::i_pv4(127, 0, 0, 1).to4(), net::parse_ip("2001:4860:0:2001::68")],
            ur_is: [parse_uri("https://foo.com/wibble#foo")],
            policies: [must_new_oid_from_ints([1, 2, 3, math::MAX_UINT32, math::MAX_UINT64])],
            permitted_dns_domains: [".example.com", "example.com"],
            excluded_dns_domains: ["bar.example.com"],
            permitted_ip_ranges: [parse_cidr("192.168.1.1/16"), parse_cidr("1.2.3.4/8")],
            excluded_ip_ranges: [parse_cidr("2001:db8::/48")],
            permitted_email_addresses: ["foo@example.com"],
            excluded_email_addresses: [".example.com", "example.com"],
            permitted_uri_domains: [".bar.com", "bar.com"],
            excluded_uri_domains: [".bar2.com", "bar2.com"],
            crl_distribution_points: ["http://crl1.example.com/ca1.crl", "http://crl2.example.com/ca1.crl"],
            extra_extensions: [pkix::Extension { id: [1, 2, 3, 4], value: extra_extension_data }, pkix::Extension { id: oid_extension_subject_key_id, critical: false, value: [0x04, 0x04, 4, 3, 2, 1] }],
        }
        let (der_bytes, mutable err) = create_certificate(random, &template, &template, test.pub, test.priv)
        if err != nil {
            t.common.errorf("%s: failed to create certificate: %s", test.name, err)
            continue
        }
        let mutable cert: &Certificate = nil
        (cert, err) = parse_certificate(der_bytes)
        if err != nil {
            t.common.errorf("%s: failed to parse certificate: %s", test.name, err)
            continue
        }
        if cert.policies.length() != 1 or not cert.policies[0].equal(template.policies[0]) {
            t.common.errorf("%s: failed to parse policy identifiers: got:%#v want:%#v", test.name, cert.policy_identifiers, template.policies)
        }
        if cert.permitted_dns_domains.length() != 2 or cert.permitted_dns_domains[0] != ".example.com" or cert.permitted_dns_domains[1] != "example.com" {
            t.common.errorf("%s: failed to parse name constraints: %#v", test.name, cert.permitted_dns_domains)
        }
        if cert.excluded_dns_domains.length() != 1 or cert.excluded_dns_domains[0] != "bar.example.com" {
            t.common.errorf("%s: failed to parse name constraint exclusions: %#v", test.name, cert.excluded_dns_domains)
        }
        if cert.permitted_ip_ranges.length() != 2 or cert.permitted_ip_ranges[0].string() != "192.168.0.0/16" or cert.permitted_ip_ranges[1].string() != "1.0.0.0/8" {
            t.common.errorf("%s: failed to parse IP constraints: %#v", test.name, cert.permitted_ip_ranges)
        }
        if cert.excluded_ip_ranges.length() != 1 or cert.excluded_ip_ranges[0].string() != "2001:db8::/48" {
            t.common.errorf("%s: failed to parse IP constraint exclusions: %#v", test.name, cert.excluded_ip_ranges)
        }
        if cert.permitted_email_addresses.length() != 1 or cert.permitted_email_addresses[0] != "foo@example.com" {
            t.common.errorf("%s: failed to parse permitted email addresses: %#v", test.name, cert.permitted_email_addresses)
        }
        if cert.excluded_email_addresses.length() != 2 or cert.excluded_email_addresses[0] != ".example.com" or cert.excluded_email_addresses[1] != "example.com" {
            t.common.errorf("%s: failed to parse excluded email addresses: %#v", test.name, cert.excluded_email_addresses)
        }
        if cert.permitted_uri_domains.length() != 2 or cert.permitted_uri_domains[0] != ".bar.com" or cert.permitted_uri_domains[1] != "bar.com" {
            t.common.errorf("%s: failed to parse permitted URIs: %#v", test.name, cert.permitted_uri_domains)
        }
        if cert.excluded_uri_domains.length() != 2 or cert.excluded_uri_domains[0] != ".bar2.com" or cert.excluded_uri_domains[1] != "bar2.com" {
            t.common.errorf("%s: failed to parse excluded URIs: %#v", test.name, cert.excluded_uri_domains)
        }
        if cert.subject.common_name != common_name {
            t.common.errorf("%s: subject wasn't correctly copied from the template. Got %s, want %s", test.name, cert.subject.common_name, common_name)
        }
        if cert.subject.country.length() != 1 or cert.subject.country[0] != "NL" {
            t.common.errorf("%s: ExtraNames didn't override Country", test.name)
        }
        for ext in cert.extensions {
            if ext.id.equal(oid_extension_subject_alt_name) {
                if ext.critical {
                    t.common.fatal("SAN extension is marked critical")
                }
            }
        }
        let mutable found = false
        for atv in cert.subject.names {
            if atv.type.equal([2, 5, 4, 42]) {
                found = true
                break
            }
        }
        if not found {
            t.common.errorf("%s: Names didn't contain oid 2.5.4.42 from ExtraNames", test.name)
        }
        if cert.issuer.common_name != common_name {
            t.common.errorf("%s: issuer wasn't correctly copied from the template. Got %s, want %s", test.name, cert.issuer.common_name, common_name)
        }
        if cert.signature_algorithm != test.sig_algo {
            t.common.errorf("%s: SignatureAlgorithm wasn't copied from template. Got %v, want %v", test.name, cert.signature_algorithm, test.sig_algo)
        }
        if not slices::equal(cert.ext_key_usage, test_ext_key_usage) {
            t.common.errorf("%s: extkeyusage wasn't correctly copied from the template. Got %v, want %v", test.name, cert.ext_key_usage, test_ext_key_usage)
        }
        if not slices::equal_func(cert.unknown_ext_key_usage, test_unknown_ext_key_usage, asn1::ObjectIdentifier::equal) {
            t.common.errorf("%s: unknown extkeyusage wasn't correctly copied from the template. Got %v, want %v", test.name, cert.unknown_ext_key_usage, test_unknown_ext_key_usage)
        }
        if not slices::equal(cert.ocsp_server, template.ocsp_server) {
            t.common.errorf("%s: OCSP servers differ from template. Got %v, want %v", test.name, cert.ocsp_server, template.ocsp_server)
        }
        if not slices::equal(cert.issuing_certificate_url, template.issuing_certificate_url) {
            t.common.errorf("%s: Issuing certificate URLs differ from template. Got %v, want %v", test.name, cert.issuing_certificate_url, template.issuing_certificate_url)
        }
        if not slices::equal(cert.dns_names, template.dns_names) {
            t.common.errorf("%s: SAN DNS names differ from template. Got %v, want %v", test.name, cert.dns_names, template.dns_names)
        }
        if not slices::equal(cert.email_addresses, template.email_addresses) {
            t.common.errorf("%s: SAN emails differ from template. Got %v, want %v", test.name, cert.email_addresses, template.email_addresses)
        }
        if cert.ur_is.length() != 1 or cert.ur_is[0].string() != "https://foo.com/wibble#foo" {
            t.common.errorf("%s: URIs differ from template. Got %v, want %v", test.name, cert.ur_is, template.ur_is)
        }
        if not slices::equal_func(cert.ip_addresses, template.ip_addresses, net::IP::equal) {
            t.common.errorf("%s: SAN IPs differ from template. Got %v, want %v", test.name, cert.ip_addresses, template.ip_addresses)
        }
        if not slices::equal(cert.crl_distribution_points, template.crl_distribution_points) {
            t.common.errorf("%s: CRL distribution points differ from template. Got %v, want %v", test.name, cert.crl_distribution_points, template.crl_distribution_points)
        }
        if not bytes::equal(cert.subject_key_id, [4, 3, 2, 1]) {
            t.common.errorf("%s: ExtraExtensions didn't override SubjectKeyId", test.name)
        }
        if not bytes::contains(der_bytes, extra_extension_data) {
            t.common.errorf("%s: didn't find extra extension in DER output", test.name)
        }
        if test.check_sig {
            err = cert.check_signature_from(cert)
            if err != nil {
                t.common.errorf("%s: signature verification failed: %s", test.name, err)
            }
        }
    }
}

// Self-signed certificate using ECDSA with SHA1 & secp256r1
let ecdsa_sha1_cert_pem = "\n-----BEGIN CERTIFICATE-----\nMIICDjCCAbUCCQDF6SfN0nsnrjAJBgcqhkjOPQQBMIGPMQswCQYDVQQGEwJVUzET\nMBEGA1UECAwKQ2FsaWZvcm5pYTEWMBQGA1UEBwwNTW91bnRhaW4gVmlldzEVMBMG\nA1UECgwMR29vZ2xlLCBJbmMuMRcwFQYDVQQDDA53d3cuZ29vZ2xlLmNvbTEjMCEG\nCSqGSIb3DQEJARYUZ29sYW5nLWRldkBnbWFpbC5jb20wHhcNMTIwNTIwMjAyMDUw\nWhcNMjIwNTE4MjAyMDUwWjCBjzELMAkGA1UEBhMCVVMxEzARBgNVBAgMCkNhbGlm\nb3JuaWExFjAUBgNVBAcMDU1vdW50YWluIFZpZXcxFTATBgNVBAoMDEdvb2dsZSwg\nSW5jLjEXMBUGA1UEAwwOd3d3Lmdvb2dsZS5jb20xIzAhBgkqhkiG9w0BCQEWFGdv\nbGFuZy1kZXZAZ21haWwuY29tMFkwEwYHKoZIzj0CAQYIKoZIzj0DAQcDQgAE/Wgn\nWQDo5+bz71T0327ERgd5SDDXFbXLpzIZDXTkjpe8QTEbsF+ezsQfrekrpDPC4Cd3\nP9LY0tG+aI8IyVKdUjAJBgcqhkjOPQQBA0gAMEUCIGlsqMcRqWVIWTD6wXwe6Jk2\nDKxL46r/FLgJYnzBEH99AiEA3fBouObsvV1R3oVkb4BQYnD4/4LeId6lAT43YvyV\na/A=\n-----END CERTIFICATE-----\n"

// Self-signed certificate using ECDSA with SHA256 & secp256r1
let ecdsa_sha256p256_cert_pem = "\n-----BEGIN CERTIFICATE-----\nMIICDzCCAbYCCQDlsuMWvgQzhTAKBggqhkjOPQQDAjCBjzELMAkGA1UEBhMCVVMx\nEzARBgNVBAgMCkNhbGlmb3JuaWExFjAUBgNVBAcMDU1vdW50YWluIFZpZXcxFTAT\nBgNVBAoMDEdvb2dsZSwgSW5jLjEXMBUGA1UEAwwOd3d3Lmdvb2dsZS5jb20xIzAh\nBgkqhkiG9w0BCQEWFGdvbGFuZy1kZXZAZ21haWwuY29tMB4XDTEyMDUyMTAwMTkx\nNloXDTIyMDUxOTAwMTkxNlowgY8xCzAJBgNVBAYTAlVTMRMwEQYDVQQIDApDYWxp\nZm9ybmlhMRYwFAYDVQQHDA1Nb3VudGFpbiBWaWV3MRUwEwYDVQQKDAxHb29nbGUs\nIEluYy4xFzAVBgNVBAMMDnd3dy5nb29nbGUuY29tMSMwIQYJKoZIhvcNAQkBFhRn\nb2xhbmctZGV2QGdtYWlsLmNvbTBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABPMt\n2ErhxAty5EJRu9yM+MTy+hUXm3pdW1ensAv382KoGExSXAFWP7pjJnNtHO+XSwVm\nYNtqjcAGFKpweoN//kQwCgYIKoZIzj0EAwIDRwAwRAIgIYSaUA/IB81gjbIw/hUV\n70twxJr5EcgOo0hLp3Jm+EYCIFDO3NNcgmURbJ1kfoS3N/0O+irUtoPw38YoNkqJ\nh5wi\n-----END CERTIFICATE-----\n"

// Self-signed certificate using ECDSA with SHA256 & secp384r1
let ecdsa_sha256p384_cert_pem = "\n-----BEGIN CERTIFICATE-----\nMIICSjCCAdECCQDje/no7mXkVzAKBggqhkjOPQQDAjCBjjELMAkGA1UEBhMCVVMx\nEzARBgNVBAgMCkNhbGlmb3JuaWExFjAUBgNVBAcMDU1vdW50YWluIFZpZXcxFDAS\nBgNVBAoMC0dvb2dsZSwgSW5jMRcwFQYDVQQDDA53d3cuZ29vZ2xlLmNvbTEjMCEG\nCSqGSIb3DQEJARYUZ29sYW5nLWRldkBnbWFpbC5jb20wHhcNMTIwNTIxMDYxMDM0\nWhcNMjIwNTE5MDYxMDM0WjCBjjELMAkGA1UEBhMCVVMxEzARBgNVBAgMCkNhbGlm\nb3JuaWExFjAUBgNVBAcMDU1vdW50YWluIFZpZXcxFDASBgNVBAoMC0dvb2dsZSwg\nSW5jMRcwFQYDVQQDDA53d3cuZ29vZ2xlLmNvbTEjMCEGCSqGSIb3DQEJARYUZ29s\nYW5nLWRldkBnbWFpbC5jb20wdjAQBgcqhkjOPQIBBgUrgQQAIgNiAARRuzRNIKRK\njIktEmXanNmrTR/q/FaHXLhWRZ6nHWe26Fw7Rsrbk+VjGy4vfWtNn7xSFKrOu5ze\nqxKnmE0h5E480MNgrUiRkaGO2GMJJVmxx20aqkXOk59U8yGA4CghE6MwCgYIKoZI\nzj0EAwIDZwAwZAIwBZEN8gvmRmfeP/9C1PRLzODIY4JqWub2PLRT4mv9GU+yw3Gr\nPU9A3CHMdEcdw/MEAjBBO1lId8KOCh9UZunsSMfqXiVurpzmhWd6VYZ/32G+M+Mh\n3yILeYQzllt/g0rKVRk=\n-----END CERTIFICATE-----\n"

// Self-signed certificate using ECDSA with SHA384 & secp521r1
let ecdsa_sha384p521_cert_pem = "\n-----BEGIN CERTIFICATE-----\nMIICljCCAfcCCQDhp1AFD/ahKjAKBggqhkjOPQQDAzCBjjELMAkGA1UEBhMCVVMx\nEzARBgNVBAgMCkNhbGlmb3JuaWExFjAUBgNVBAcMDU1vdW50YWluIFZpZXcxFDAS\nBgNVBAoMC0dvb2dsZSwgSW5jMRcwFQYDVQQDDA53d3cuZ29vZ2xlLmNvbTEjMCEG\nCSqGSIb3DQEJARYUZ29sYW5nLWRldkBnbWFpbC5jb20wHhcNMTIwNTIxMTUwNDI5\nWhcNMjIwNTE5MTUwNDI5WjCBjjELMAkGA1UEBhMCVVMxEzARBgNVBAgMCkNhbGlm\nb3JuaWExFjAUBgNVBAcMDU1vdW50YWluIFZpZXcxFDASBgNVBAoMC0dvb2dsZSwg\nSW5jMRcwFQYDVQQDDA53d3cuZ29vZ2xlLmNvbTEjMCEGCSqGSIb3DQEJARYUZ29s\nYW5nLWRldkBnbWFpbC5jb20wgZswEAYHKoZIzj0CAQYFK4EEACMDgYYABACqx9Rv\nIssRs1LWYcNN+WffwlHw4Tv3y8/LIAA9MF1ZScIonU9nRMxt4a2uGJVCPDw6JHpz\nPaYc0E9puLoE9AfKpwFr59Jkot7dBg55SKPEFkddoip/rvmN7NPAWjMBirOwjOkm\n8FPthvPhGPqsu9AvgVuHu3PosWiHGNrhh379pva8MzAKBggqhkjOPQQDAwOBjAAw\ngYgCQgEHNmswkUdPpHqrVxp9PvLVl+xxPuHBkT+75z9JizyxtqykHQo9Uh6SWCYH\nBF9KLolo01wMt8DjoYP5Fb3j5MH7xwJCAbWZzTOp4l4DPkIvAh4LeC4VWbwPPyqh\nkBg71w/iEcSY3wUKgHGcJJrObZw7wys91I5kENljqw/Samdr3ka+jBJa\n-----END CERTIFICATE-----\n"

let ecdsa_tests: [struct { sig_algo: SignatureAlgorithm, pem_cert: string }] = [struct { sig_algo: SignatureAlgorithm, pem_cert: string } { sig_algo: ECDSA_WITH_SHA256, pem_cert: ecdsa_sha256p256_cert_pem }, struct { sig_algo: SignatureAlgorithm, pem_cert: string } { sig_algo: ECDSA_WITH_SHA256, pem_cert: ecdsa_sha256p384_cert_pem }, struct { sig_algo: SignatureAlgorithm, pem_cert: string } { sig_algo: ECDSA_WITH_SHA384, pem_cert: ecdsa_sha384p521_cert_pem }]

export function test_ecdsa(mutable t: &testing::T) {
    for (i, test) in ecdsa_tests {
        let (pem_block, _) = pem::decode(test.pem_cert as [byte])
        let (mutable cert, mutable err) = parse_certificate(pem_block.bytes)
        if err != nil {
            t.common.errorf("%d: failed to parse certificate: %s", i, err)
            continue
        }
        {
            let sa = cert.signature_algorithm
            if sa != test.sig_algo {
                t.common.errorf("%d: signature algorithm is %v, want %v", i, sa, test.sig_algo)
            }
        }
        {
            let (parsed_key, ok) = try_as<&ecdsa::PublicKey>(cert.public_key)
            if not ok {
                t.common.errorf("%d: wanted an ECDSA public key but found: %#v", i, parsed_key)
            }
        }
        {
            let pka = cert.public_key_algorithm
            if pka != ECDSA {
                t.common.errorf("%d: public key algorithm is %v, want ECDSA", i, pka)
            }
        }
        {
            err = cert.check_signature_from(cert)
            if err != nil {
                t.common.errorf("%d: certificate verification failed: %s", i, err)
            }
        }
    }
}

// Self-signed certificate using DSA with SHA1
let dsa_cert_pem = "-----BEGIN CERTIFICATE-----\nMIIEDTCCA82gAwIBAgIJALHPghaoxeDhMAkGByqGSM44BAMweTELMAkGA1UEBhMC\nVVMxCzAJBgNVBAgTAk5DMQ8wDQYDVQQHEwZOZXd0b24xFDASBgNVBAoTC0dvb2ds\nZSwgSW5jMRIwEAYDVQQDEwlKb24gQWxsaWUxIjAgBgkqhkiG9w0BCQEWE2pvbmFs\nbGllQGdvb2dsZS5jb20wHhcNMTEwNTE0MDMwMTQ1WhcNMTEwNjEzMDMwMTQ1WjB5\nMQswCQYDVQQGEwJVUzELMAkGA1UECBMCTkMxDzANBgNVBAcTBk5ld3RvbjEUMBIG\nA1UEChMLR29vZ2xlLCBJbmMxEjAQBgNVBAMTCUpvbiBBbGxpZTEiMCAGCSqGSIb3\nDQEJARYTam9uYWxsaWVAZ29vZ2xlLmNvbTCCAbcwggEsBgcqhkjOOAQBMIIBHwKB\ngQC8hLUnQ7FpFYu4WXTj6DKvXvz8QrJkNJCVMTpKAT7uBpobk32S5RrPKXocd4gN\n8lyGB9ggS03EVlEwXvSmO0DH2MQtke2jl9j1HLydClMf4sbx5V6TV9IFw505U1iW\njL7awRMgxge+FsudtJK254FjMFo03ZnOQ8ZJJ9E6AEDrlwIVAJpnBn9moyP11Ox5\nAsc/5dnjb6dPAoGBAJFHd4KVv1iTVCvEG6gGiYop5DJh28hUQcN9kul+2A0yPUSC\nX93oN00P8Vh3eYgSaCWZsha7zDG53MrVJ0Zf6v/X/CoZNhLldeNOepivTRAzn+Rz\nkKUYy5l1sxYLHQKF0UGNCXfFKZT0PCmgU+PWhYNBBMn6/cIh44vp85ideo5CA4GE\nAAKBgFmifCafzeRaohYKXJgMGSEaggCVCRq5xdyDCat+wbOkjC4mfG01/um3G8u5\nLxasjlWRKTR/tcAL7t0QuokVyQaYdVypZXNaMtx1db7YBuHjj3aP+8JOQRI9xz8c\nbp5NDJ5pISiFOv4p3GZfqZPcqckDt78AtkQrmnal2txhhjF6o4HeMIHbMB0GA1Ud\nDgQWBBQVyyr7hO11ZFFpWX50298Sa3V+rzCBqwYDVR0jBIGjMIGggBQVyyr7hO11\nZFFpWX50298Sa3V+r6F9pHsweTELMAkGA1UEBhMCVVMxCzAJBgNVBAgTAk5DMQ8w\nDQYDVQQHEwZOZXd0b24xFDASBgNVBAoTC0dvb2dsZSwgSW5jMRIwEAYDVQQDEwlK\nb24gQWxsaWUxIjAgBgkqhkiG9w0BCQEWE2pvbmFsbGllQGdvb2dsZS5jb22CCQCx\nz4IWqMXg4TAMBgNVHRMEBTADAQH/MAkGByqGSM44BAMDLwAwLAIUPtn/5j8Q1jJI\n7ggOIsgrhgUdjGQCFCsmDq1H11q9+9Wp9IMeGrTSKHIM\n-----END CERTIFICATE-----\n"

export function test_parse_certificate_with_dsa_public_key(mutable t: &testing::T) {
    let mutable expected_key = &dsa::PublicKey { parameters: dsa::Parameters { p: big_from_hex_string("00BC84B52743B169158BB85974E3E832AF5EFCFC42B264349095313A4A013EEE069A1B937D92E51ACF297A1C77880DF25C8607D8204B4DC45651305EF4A63B40C7D8C42D91EDA397D8F51CBC9D0A531FE2C6F1E55E9357D205C39D395358968CBEDAC11320C607BE16CB9DB492B6E78163305A34DD99CE43C64927D13A0040EB97"), q: big_from_hex_string("009A67067F66A323F5D4EC7902C73FE5D9E36FA74F"), g: big_from_hex_string("009147778295BF5893542BC41BA806898A29E43261DBC85441C37D92E97ED80D323D44825FDDE8374D0FF15877798812682599B216BBCC31B9DCCAD527465FEAFFD7FC2A193612E575E34E7A98AF4D10339FE47390A518CB9975B3160B1D0285D1418D0977C52994F43C29A053E3D685834104C9FAFDC221E38BE9F3989D7A8E42") }, y: big_from_hex_string("59A27C269FCDE45AA2160A5C980C19211A820095091AB9C5DC8309AB7EC1B3A48C2E267C6D35FEE9B71BCBB92F16AC8E559129347FB5C00BEEDD10BA8915C90698755CA965735A32DC7575BED806E1E38F768FFBC24E41123DC73F1C6E9E4D0C9E692128853AFE29DC665FA993DCA9C903B7BF00B6442B9A76A5DADC6186317A") }
    let (pem_block, _) = pem::decode(dsa_cert_pem as [byte])
    let (cert, err) = parse_certificate(pem_block.bytes)
    if err != nil {
        t.common.fatalf("Failed to parse certificate: %s", err)
    }
    if cert.public_key_algorithm != DSA {
        t.common.errorf("Parsed key algorithm was not DSA")
    }
    let (parsed_key, ok) = try_as<&dsa::PublicKey>(cert.public_key)
    if not ok {
        t.common.fatalf("Parsed key was not a DSA key: %s", err)
    }
    if expected_key.y.cmp(parsed_key.y) != 0 or expected_key.parameters.p.cmp(parsed_key.parameters.p) != 0 or expected_key.parameters.q.cmp(parsed_key.parameters.q) != 0 or expected_key.parameters.g.cmp(parsed_key.parameters.g) != 0 {
        t.common.fatal("Parsed key differs from expected key")
    }
}

export function test_parse_certificate_with_dsa_signature_algorithm(mutable t: &testing::T) {
    let (pem_block, _) = pem::decode(dsa_cert_pem as [byte])
    let (cert, err) = parse_certificate(pem_block.bytes)
    if err != nil {
        t.common.fatalf("Failed to parse certificate: %s", err)
    }
    if cert.signature_algorithm != DSA_WITH_SHA1 {
        t.common.errorf("Parsed signature algorithm was not DSAWithSHA1")
    }
}

export function test_verify_certificate_with_dsa_signature(mutable t: &testing::T) {
    let (pem_block, _) = pem::decode(dsa_cert_pem as [byte])
    let (mutable cert, mutable err) = parse_certificate(pem_block.bytes)
    if err != nil {
        t.common.fatalf("Failed to parse certificate: %s", err)
    }
    {
        err = cert.check_signature_from(cert)
        if err == nil {
            t.common.fatalf("Expected error verifying DSA certificate")
        }
    }
}

let rsa_pss_self_signed_pem = "-----BEGIN CERTIFICATE-----\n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\n-----END CERTIFICATE-----"

// openssl req -newkey rsa:2048 -keyout test.key -sha256 -sigopt \
// rsa_padding_mode:pss -sigopt rsa_pss_saltlen:32 -sigopt rsa_mgf1_md:sha256 \
// -x509 -days 3650 -nodes -subj '/C=US/ST=CA/L=SF/O=Test/CN=Test' -out \
// test.pem
let rsa_pss_self_signed_open_ssl110_pem = "-----BEGIN CERTIFICATE-----\nMIIDwDCCAnigAwIBAgIJAM9LAMHTE5xpMD0GCSqGSIb3DQEBCjAwoA0wCwYJYIZI\nAWUDBAIBoRowGAYJKoZIhvcNAQEIMAsGCWCGSAFlAwQCAaIDAgEgMEUxCzAJBgNV\nBAYTAlVTMQswCQYDVQQIDAJDQTELMAkGA1UEBwwCU0YxDTALBgNVBAoMBFRlc3Qx\nDTALBgNVBAMMBFRlc3QwHhcNMTgwMjIyMjIxMzE4WhcNMjgwMjIwMjIxMzE4WjBF\nMQswCQYDVQQGEwJVUzELMAkGA1UECAwCQ0ExCzAJBgNVBAcMAlNGMQ0wCwYDVQQK\nDARUZXN0MQ0wCwYDVQQDDARUZXN0MIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIB\nCgKCAQEA4Zrsydod+GoTAJLLutWNF87qhhVPBsK1zB1Gj+NAAe4+VbrZ1E41H1wp\nqITx7DA8DRtJEf+NqrTAnAdZWBG/tAOA5LfXVax0ZSQtLnYLSeylLoMtDyY3eFAj\nTmuTOoyVy6raktowCnHCh01NsstqqTfrx6SbmzOmDmKTkq/I+7K0MCVsn41xRDVM\n+ShD0WGFGioEGoiWnFSWupxJDA3Q6jIDEygVwNKHwnhv/2NgG2kqZzrZSQA67en0\niKAXtoDNPpmyD5oS9YbEJ+2Nbm7oLeON30i6kZvXKIzJXx+UWViazHZqnsi5rQ8G\nRHF+iVFXsqd0MzDKmkKOT5FDhrsbKQIDAQABo1MwUTAdBgNVHQ4EFgQU9uFY/nlg\ngLH00NBnr/o7QvpN9ugwHwYDVR0jBBgwFoAU9uFY/nlggLH00NBnr/o7QvpN9ugw\nDwYDVR0TAQH/BAUwAwEB/zA9BgkqhkiG9w0BAQowMKANMAsGCWCGSAFlAwQCAaEa\nMBgGCSqGSIb3DQEBCDALBglghkgBZQMEAgGiAwIBIAOCAQEAhJzpwxBNGKvzKWDe\nWLqv6RMrl/q4GcH3b7M9wjxe0yOm4F+Tb2zJ7re4h+D39YkJf8cX1NV9UQVu6z4s\nFvo2kmlR0qZOXAg5augmCQ1xS0WHFoF6B52anNzHkZQbAIYJ3kGoFsUHzs7Sz7F/\n656FsRpHA9UzJQ3avPPMrA4Y4aoJ7ANJ6XIwTrdWrhULOVuvYRLCl4CdTVztVFX6\nwxX8nS1ISYd8jXPUMgsBKVbWufvLoIymMJW8CZbpprVZel5zFn0bmPrON8IHS30w\nGs+ITJjKEnZgXmAQ25SLKVzkZkBcGANs2GsdHNJ370Puisy0FIPD2NXR5uASAf7J\n+w9fjQ==\n-----END CERTIFICATE-----"

export function test_rsapss_self_signed(mutable t: &testing::T) {
    for (i, pem_block) in [rsa_pss_self_signed_pem, rsa_pss_self_signed_open_ssl110_pem] {
        let (der, _) = pem::decode(pem_block as [byte])
        if der == nil {
            t.common.errorf("#%d: failed to find PEM block", i)
            continue
        }
        let (mutable cert, mutable err) = parse_certificate(der.bytes)
        if err != nil {
            t.common.errorf("#%d: failed to parse: %s", i, err)
            continue
        }
        {
            err = cert.check_signature_from(cert)
            if err != nil {
                t.common.errorf("#%d: signature check failed: %s", i, err)
                continue
            }
        }
    }
}

const ED25519_CERTIFICATE = "\nCertificate:\n    Data:\n        Version: 3 (0x2)\n        Serial Number:\n            0c:83:d8:21:2b:82:cb:23:98:23:63:e2:f7:97:8a:43:5b:f3:bd:92\n        Signature Algorithm: ED25519\n        Issuer: CN = Ed25519 test certificate\n        Validity\n            Not Before: May  6 17:27:16 2019 GMT\n            Not After : Jun  5 17:27:16 2019 GMT\n        Subject: CN = Ed25519 test certificate\n        Subject Public Key Info:\n            Public Key Algorithm: ED25519\n                ED25519 Public-Key:\n                pub:\n                    36:29:c5:6c:0d:4f:14:6c:81:d0:ff:75:d3:6a:70:\n                    5f:69:cd:0f:4d:66:d5:da:98:7e:82:49:89:a3:8a:\n                    3c:fa\n        X509v3 extensions:\n            X509v3 Subject Key Identifier:\n                09:3B:3A:9D:4A:29:D8:95:FF:68:BE:7B:43:54:72:E0:AD:A2:E3:AE\n            X509v3 Authority Key Identifier:\n                keyid:09:3B:3A:9D:4A:29:D8:95:FF:68:BE:7B:43:54:72:E0:AD:A2:E3:AE\n\n            X509v3 Basic Constraints: critical\n                CA:TRUE\n    Signature Algorithm: ED25519\n         53:a5:58:1c:2c:3b:2a:9e:ac:9d:4e:a5:1d:5f:5d:6d:a6:b5:\n         08:de:12:82:f3:97:20:ae:fa:d8:98:f4:1a:83:32:6b:91:f5:\n         24:1d:c4:20:7f:2c:e2:4d:da:13:3b:6d:54:1a:d2:a8:28:dc:\n         60:b9:d4:f4:78:4b:3c:1c:91:00\n-----BEGIN CERTIFICATE-----\nMIIBWzCCAQ2gAwIBAgIUDIPYISuCyyOYI2Pi95eKQ1vzvZIwBQYDK2VwMCMxITAf\nBgNVBAMMGEVkMjU1MTkgdGVzdCBjZXJ0aWZpY2F0ZTAeFw0xOTA1MDYxNzI3MTZa\nFw0xOTA2MDUxNzI3MTZaMCMxITAfBgNVBAMMGEVkMjU1MTkgdGVzdCBjZXJ0aWZp\nY2F0ZTAqMAUGAytlcAMhADYpxWwNTxRsgdD/ddNqcF9pzQ9NZtXamH6CSYmjijz6\no1MwUTAdBgNVHQ4EFgQUCTs6nUop2JX/aL57Q1Ry4K2i464wHwYDVR0jBBgwFoAU\nCTs6nUop2JX/aL57Q1Ry4K2i464wDwYDVR0TAQH/BAUwAwEB/zAFBgMrZXADQQBT\npVgcLDsqnqydTqUdX11tprUI3hKC85cgrvrYmPQagzJrkfUkHcQgfyziTdoTO21U\nGtKoKNxgudT0eEs8HJEA\n-----END CERTIFICATE-----"

export function test_ed25519_self_signed(mutable t: &testing::T) {
    let (der, _) = pem::decode(ED25519_CERTIFICATE as [byte])
    if der == nil {
        t.common.fatalf("Failed to find PEM block")
    }
    let (mutable cert, mutable err) = parse_certificate(der.bytes)
    if err != nil {
        t.common.fatalf("Failed to parse: %s", err)
    }
    if cert.public_key_algorithm != ED25519 {
        t.common.fatalf("Parsed key algorithm was not Ed25519")
    }
    let (parsed_key, ok) = try_as<ed25519::PublicKey>(cert.public_key)
    if not ok {
        t.common.fatalf("Parsed key was not an Ed25519 key: %s", err)
    }
    if parsed_key.length() != ed25519::PUBLIC_KEY_SIZE {
        t.common.fatalf("Invalid Ed25519 key")
    }
    {
        err = cert.check_signature_from(cert)
        if err != nil {
            t.common.fatalf("Signature check failed: %s", err)
        }
    }
}

const PEM_CERTIFICATE = "-----BEGIN CERTIFICATE-----\nMIIDATCCAemgAwIBAgIRAKQkkrFx1T/dgB/Go/xBM5swDQYJKoZIhvcNAQELBQAw\nEjEQMA4GA1UEChMHQWNtZSBDbzAeFw0xNjA4MTcyMDM2MDdaFw0xNzA4MTcyMDM2\nMDdaMBIxEDAOBgNVBAoTB0FjbWUgQ28wggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAw\nggEKAoIBAQDAoJtjG7M6InsWwIo+l3qq9u+g2rKFXNu9/mZ24XQ8XhV6PUR+5HQ4\njUFWC58ExYhottqK5zQtKGkw5NuhjowFUgWB/VlNGAUBHtJcWR/062wYrHBYRxJH\nqVXOpYKbIWwFKoXu3hcpg/CkdOlDWGKoZKBCwQwUBhWE7MDhpVdQ+ZljUJWL+FlK\nyQK5iRsJd5TGJ6VUzLzdT4fmN2DzeK6GLeyMpVpU3sWV90JJbxWQ4YrzkKzYhMmB\nEcpXTG2wm+ujiHU/k2p8zlf8Sm7VBM/scmnMFt0ynNXop4FWvJzEm1G0xD2t+e2I\n5Utr04dOZPCgkm++QJgYhtZvgW7ZZiGTAgMBAAGjUjBQMA4GA1UdDwEB/wQEAwIF\noDATBgNVHSUEDDAKBggrBgEFBQcDATAMBgNVHRMBAf8EAjAAMBsGA1UdEQQUMBKC\nEHRlc3QuZXhhbXBsZS5jb20wDQYJKoZIhvcNAQELBQADggEBADpqKQxrthH5InC7\nX96UP0OJCu/lLEMkrjoEWYIQaFl7uLPxKH5AmQPH4lYwF7u7gksR7owVG9QU9fs6\n1fK7II9CVgCd/4tZ0zm98FmU4D0lHGtPARrrzoZaqVZcAvRnFTlPX5pFkPhVjjai\n/mkxX9LpD8oK1445DFHxK5UjLMmPIIWd8EOi+v5a+hgGwnJpoW7hntSl8kHMtTmy\nfnnktsblSUV4lRCit0ymC7Ojhe+gzCCwkgs5kDzVVag+tnl/0e2DloIjASwOhpbH\nKVcg7fBd484ht/sS+l0dsB4KDOSpd8JzVDMF8OZqlaydizoJO0yWr9GbCN1+OKq5\nEhLrEqU=\n-----END CERTIFICATE-----"

const ED25519_CRL_CERTIFICATE = "\nCertificate:\nData:\n\tVersion: 3 (0x2)\n\tSerial Number:\n\t\t7a:07:a0:9d:14:04:16:fc:1f:d8:e5:fe:d1:1d:1f:8d\n\tSignature Algorithm: ED25519\n\tIssuer: CN = Ed25519 CRL Test CA\n\tValidity\n\t\tNot Before: Oct 30 01:20:20 2019 GMT\n\t\tNot After : Dec 31 23:59:59 9999 GMT\n\tSubject: CN = Ed25519 CRL Test CA\n\tSubject Public Key Info:\n\t\tPublic Key Algorithm: ED25519\n\t\t\tED25519 Public-Key:\n\t\t\tpub:\n\t\t\t\t95:73:3b:b0:06:2a:31:5a:b6:a7:a6:6e:ef:71:df:\n\t\t\t\tac:6f:6b:39:03:85:5e:63:4b:f8:a6:0f:68:c6:6f:\n\t\t\t\t75:21\n\tX509v3 extensions:\n\t\tX509v3 Key Usage: critical\n\t\t\tDigital Signature, Certificate Sign, CRL Sign\n\t\tX509v3 Extended Key Usage:\n\t\t\tTLS Web Client Authentication, TLS Web Server Authentication, OCSP Signing\n\t\tX509v3 Basic Constraints: critical\n\t\t\tCA:TRUE\n\t\tX509v3 Subject Key Identifier:\n\t\t\tB7:17:DA:16:EA:C5:ED:1F:18:49:44:D3:D2:E3:A0:35:0A:81:93:60\n\t\tX509v3 Authority Key Identifier:\n\t\t\tkeyid:B7:17:DA:16:EA:C5:ED:1F:18:49:44:D3:D2:E3:A0:35:0A:81:93:60\n\nSignature Algorithm: ED25519\n\t fc:3e:14:ea:bb:70:c2:6f:38:34:70:bc:c8:a7:f4:7c:0d:1e:\n\t 28:d7:2a:9f:22:8a:45:e8:02:76:84:1e:2d:64:2d:1e:09:b5:\n\t 29:71:1f:95:8a:4e:79:87:51:60:9a:e7:86:40:f6:60:c7:d1:\n\t ee:68:76:17:1d:90:cc:92:93:07\n-----BEGIN CERTIFICATE-----\nMIIBijCCATygAwIBAgIQegegnRQEFvwf2OX+0R0fjTAFBgMrZXAwHjEcMBoGA1UE\nAxMTRWQyNTUxOSBDUkwgVGVzdCBDQTAgFw0xOTEwMzAwMTIwMjBaGA85OTk5MTIz\nMTIzNTk1OVowHjEcMBoGA1UEAxMTRWQyNTUxOSBDUkwgVGVzdCBDQTAqMAUGAytl\ncAMhAJVzO7AGKjFatqembu9x36xvazkDhV5jS/imD2jGb3Uho4GNMIGKMA4GA1Ud\nDwEB/wQEAwIBhjAnBgNVHSUEIDAeBggrBgEFBQcDAgYIKwYBBQUHAwEGCCsGAQUF\nBwMJMA8GA1UdEwEB/wQFMAMBAf8wHQYDVR0OBBYEFLcX2hbqxe0fGElE09LjoDUK\ngZNgMB8GA1UdIwQYMBaAFLcX2hbqxe0fGElE09LjoDUKgZNgMAUGAytlcANBAPw+\nFOq7cMJvODRwvMin9HwNHijXKp8iikXoAnaEHi1kLR4JtSlxH5WKTnmHUWCa54ZA\n9mDH0e5odhcdkMySkwc=\n-----END CERTIFICATE-----"

let ed25519_crl_key = testing_key("-----BEGIN TEST KEY-----\nMC4CAQAwBQYDK2VwBCIEINdKh2096vUBYu4EIFpjShsUSh3vimKya1sQ1YTT4RZG\n-----END TEST KEY-----")

export function test_crl_creation(mutable t: &testing::T) {
    let (mutable block, _) = pem::decode(pem_private_key as [byte])
    let (priv_rsa, _) = parse_pkcs1_private_key(block.bytes)
    (block, _) = pem::decode(PEM_CERTIFICATE as [byte])
    let (cert_rsa, _) = parse_certificate(block.bytes)
    (block, _) = pem::decode(ed25519_crl_key as [byte])
    let (priv_ed25519, _) = parse_pkcs8_private_key(block.bytes)
    (block, _) = pem::decode(ED25519_CRL_CERTIFICATE as [byte])
    let (cert_ed25519, _) = parse_certificate(block.bytes)
    let tests: [struct { name: string, priv: any, cert: &Certificate }] = [struct { name: string, priv: any, cert: &Certificate } { name: "RSA CA", priv: priv_rsa, cert: cert_rsa }, struct { name: string, priv: any, cert: &Certificate } { name: "Ed25519 CA", priv: priv_ed25519, cert: cert_ed25519 }]
    let loc = time::fixed_zone("Oz/Atlantis", (2 * time::HOUR).seconds() as integer)
    let now = time::unix(1000, 0).in(loc)
    let now_utc = now.utc()
    let expiry = time::unix(10000, 0)
    let revoked_certs: [pkix::RevokedCertificate] = [pkix::RevokedCertificate { serial_number: big::new_int(1), revocation_time: now_utc }, pkix::RevokedCertificate { serial_number: big::new_int(42), revocation_time: now }]
    let expected_certs: [pkix::RevokedCertificate] = [pkix::RevokedCertificate { serial_number: big::new_int(1), revocation_time: now_utc }, pkix::RevokedCertificate { serial_number: big::new_int(42), revocation_time: now_utc }]
    for test in tests {
        let (crl_bytes, mutable err) = test.cert.create_crl(rand::reader, test.priv, revoked_certs, now, expiry)
        if err != nil {
            t.common.errorf("%s: error creating CRL: %s", test.name, err)
            continue
        }
        let mutable parsed_crl: &pkix::CertificateList = nil
        (parsed_crl, err) = parse_dercrl(crl_bytes)
        if err != nil {
            t.common.errorf("%s: error reparsing CRL: %s", test.name, err)
            continue
        }
        if not reflect::deep_equal(parsed_crl.tbs_cert_list.revoked_certificates, expected_certs) {
            t.common.errorf("%s: RevokedCertificates mismatch: got %v; want %v.", test.name, parsed_crl.tbs_cert_list.revoked_certificates, expected_certs)
        }
    }
}

function from_base64(in: string) -> [byte] {
    let out = ([byte])::with_length(base64::std_encoding.decoded_len(in.length()))
    let (n, err) = base64::std_encoding.decode(out, in as [byte])
    if err != nil {
        panic("failed to base64 decode")
    }
    return out[..<n]
}

export function test_parse_dercrl(mutable t: &testing::T) {
    let der_bytes = from_base64(DER_CRL_BASE64)
    let (mutable cert_list, err) = parse_dercrl(der_bytes)
    if err != nil {
        t.common.errorf("error parsing: %s", err)
        return
    }
    let num_certs = cert_list.tbs_cert_list.revoked_certificates.length()
    let expected = 88
    if num_certs != expected {
        t.common.errorf("bad number of revoked certificates. got: %d want: %d", num_certs, expected)
    }
    if cert_list.has_expired(time::unix(1302517272, 0)) {
        t.common.errorf("CRL has expired (but shouldn't have)")
    }
}

export function test_crl_without_expiry(mutable t: &testing::T) {
    let der_bytes = from_base64("MIHYMIGZMAkGByqGSM44BAMwEjEQMA4GA1UEAxMHQ2FybERTUxcNOTkwODI3MDcwMDAwWjBpMBMCAgDIFw05OTA4MjIwNzAwMDBaMBMCAgDJFw05OTA4MjIwNzAwMDBaMBMCAgDTFw05OTA4MjIwNzAwMDBaMBMCAgDSFw05OTA4MjIwNzAwMDBaMBMCAgDUFw05OTA4MjQwNzAwMDBaMAkGByqGSM44BAMDLwAwLAIUfmVSdjP+NHMX0feW+aDU2G1cfT0CFAJ6W7fVWxjBz4fvftok8yqDnDWh")
    let (cert_list, err) = parse_dercrl(der_bytes)
    if err != nil {
        t.common.fatal(err)
    }
    if not cert_list.tbs_cert_list.next_update.is_zero() {
        t.common.errorf("NextUpdate is not the zero value")
    }
}

export function test_parse_pemcrl(mutable t: &testing::T) {
    let pem_bytes = from_base64(PEM_CRL_BASE64)
    let (mutable cert_list, err) = parse_crl(pem_bytes)
    if err != nil {
        t.common.errorf("error parsing: %s", err)
        return
    }
    let num_certs = cert_list.tbs_cert_list.revoked_certificates.length()
    let expected = 2
    if num_certs != expected {
        t.common.errorf("bad number of revoked certificates. got: %d want: %d", num_certs, expected)
    }
    if cert_list.has_expired(time::unix(1302517272, 0)) {
        t.common.errorf("CRL has expired (but shouldn't have)")
    }
}

export function test_imports(mutable t: &testing::T) {
    if testing::short() {
        t.common.skip("skipping in -short mode")
    }
    {
        let (out, err) = testenv::command(t, testenv::go_tool_path(t), "run", "x509_test_import.go").combined_output()
        if err != nil {
            t.common.errorf("failed to run x509_test_import.go: %s\n%s", err, out)
        }
    }
}

const DER_CRL_BASE64 = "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"

const PEM_CRL_BASE64 = "LS0tLS1CRUdJTiBYNTA5IENSTC0tLS0tDQpNSUlCOWpDQ0FWOENBUUV3RFFZSktvWklodmNOQVFFRkJRQXdiREVhTUJnR0ExVUVDaE1SVWxOQklGTmxZM1Z5DQphWFI1SUVsdVl5NHhIakFjQmdOVkJBTVRGVkpUUVNCUWRXSnNhV01nVW05dmRDQkRRU0IyTVRFdU1Dd0dDU3FHDQpTSWIzRFFFSkFSWWZjbk5oYTJWdmJuSnZiM1J6YVdkdVFISnpZWE5sWTNWeWFYUjVMbU52YlJjTk1URXdNakl6DQpNVGt5T0RNd1doY05NVEV3T0RJeU1Ua3lPRE13V2pDQmpEQktBaEVBckRxb2g5RkhKSFhUN09QZ3V1bjQrQmNODQpNRGt4TVRBeU1UUXlOekE1V2pBbU1Bb0dBMVVkRlFRRENnRUpNQmdHQTFVZEdBUVJHQTh5TURBNU1URXdNakUwDQpNalExTlZvd1BnSVJBTEd6blowOTVQQjVhQU9MUGc1N2ZNTVhEVEF5TVRBeU16RTBOVEF4TkZvd0dqQVlCZ05WDQpIUmdFRVJnUE1qQXdNakV3TWpNeE5EVXdNVFJhb0RBd0xqQWZCZ05WSFNNRUdEQVdnQlQxVERGNlVRTS9MTmVMDQpsNWx2cUhHUXEzZzltekFMQmdOVkhSUUVCQUlDQUlRd0RRWUpLb1pJaHZjTkFRRUZCUUFEZ1lFQUZVNUFzNk16DQpxNVBSc2lmYW9iUVBHaDFhSkx5QytNczVBZ2MwYld5QTNHQWR4dXI1U3BQWmVSV0NCamlQL01FSEJXSkNsQkhQDQpHUmNxNXlJZDNFakRrYUV5eFJhK2k2N0x6dmhJNmMyOUVlNks5cFNZd2ppLzdSVWhtbW5Qclh0VHhsTDBsckxyDQptUVFKNnhoRFJhNUczUUE0Q21VZHNITnZicnpnbUNZcHZWRT0NCi0tLS0tRU5EIFg1MDkgQ1JMLS0tLS0NCg0K"

export function test_create_certificate_request(mutable t: &testing::T) {
    let random = rand::reader
    let (ecdsa256_priv, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatalf("Failed to generate ECDSA key: %s", err)
    }
    let mutable ecdsa384_priv: &ecdsa::PrivateKey = nil
    (ecdsa384_priv, err) = ecdsa::generate_key(elliptic::p384(), rand::reader)
    if err != nil {
        t.common.fatalf("Failed to generate ECDSA key: %s", err)
    }
    let mutable ecdsa521_priv: &ecdsa::PrivateKey = nil
    (ecdsa521_priv, err) = ecdsa::generate_key(elliptic::p521(), rand::reader)
    if err != nil {
        t.common.fatalf("Failed to generate ECDSA key: %s", err)
    }
    let mutable ed25519_priv: ed25519::PrivateKey = nil
    (_, ed25519_priv, err) = ed25519::generate_key(random)
    if err != nil {
        t.common.fatalf("Failed to generate Ed25519 key: %s", err)
    }
    struct Test {
        name: string,
        priv: any,
        sig_algo: SignatureAlgorithm,
    }
    let mutable tests: [Test] = [
        Test { name: "RSA", priv: test_private_key, sig_algo: SHA256_WITH_RSA },
        Test { name: "RSA-PSS-SHA256", priv: test_private_key, sig_algo: SHA256_WITH_RSAPSS },
        Test { name: "ECDSA-256", priv: ecdsa256_priv, sig_algo: ECDSA_WITH_SHA256 },
        Test { name: "ECDSA-384", priv: ecdsa384_priv, sig_algo: ECDSA_WITH_SHA256 },
        Test { name: "ECDSA-521", priv: ecdsa521_priv, sig_algo: ECDSA_WITH_SHA256 },
        Test { name: "Ed25519", priv: ed25519_priv, sig_algo: PURE_ED25519 }
    ]
    if fips140::version() != "v1.0.0" {
        let (mldsa_priv, err) = mldsa::generate_key(mldsa::mldsa44())
        if err != nil {
            t.common.fatalf("Failed to generate ML-DSA-44 key: %s", err)
        }
        tests = tests.appending(Test { name: "ML-DSA-44", priv: mldsa_priv, sig_algo: MLDSA44 })
    }
    for test in tests {
        let mutable template = CertificateRequest {
            subject: pkix::Name { common_name: "test.example.com", organization: ["Σ Acme Co"] },
            signature_algorithm: test.sig_algo,
            dns_names: ["test.example.com"],
            email_addresses: ["gopher@golang.org"],
            ip_addresses: [net::i_pv4(127, 0, 0, 1).to4(), net::parse_ip("2001:4860:0:2001::68")],
        }
        let (der_bytes, mutable err) = create_certificate_request(random, &template, test.priv)
        if err != nil {
            t.common.errorf("%s: failed to create certificate request: %s", test.name, err)
            continue
        }
        let mutable out: &CertificateRequest = nil
        (out, err) = parse_certificate_request(der_bytes)
        if err != nil {
            t.common.errorf("%s: failed to create certificate request: %s", test.name, err)
            continue
        }
        err = out.check_signature()
        if err != nil {
            t.common.errorf("%s: failed to check certificate request signature: %s", test.name, err)
            continue
        }
        if out.subject.common_name != template.subject.common_name {
            t.common.errorf("%s: output subject common name and template subject common name don't match", test.name)
        } else if out.subject.organization.length() != template.subject.organization.length() {
            t.common.errorf("%s: output subject organisation and template subject organisation don't match", test.name)
        } else if out.dns_names.length() != template.dns_names.length() {
            t.common.errorf("%s: output DNS names and template DNS names don't match", test.name)
        } else if out.email_addresses.length() != template.email_addresses.length() {
            t.common.errorf("%s: output email addresses and template email addresses don't match", test.name)
        } else if out.ip_addresses.length() != template.ip_addresses.length() {
            t.common.errorf("%s: output IP addresses and template IP addresses names don't match", test.name)
        }
    }
}

function marshal_and_parse_csr(mutable t: &testing::T, template: &CertificateRequest) -> &CertificateRequest {
    t.common.helper()
    let (der_bytes, mutable err) = create_certificate_request(rand::reader, template, test_private_key)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable csr: &CertificateRequest = nil
    (csr, err) = parse_certificate_request(der_bytes)
    if err != nil {
        t.common.fatal(err)
    }
    return csr
}

export function test_certificate_request_overrides(mutable t: &testing::T) {
    let (san_contents, mutable err) = marshal_sa_ns(["foo.example.com"], nil, nil, nil)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable template = CertificateRequest { subject: pkix::Name { common_name: "test.example.com", organization: ["Σ Acme Co"] }, dns_names: ["test.example.com"], extra_extensions: [pkix::Extension { id: oid_extension_subject_alt_name, value: san_contents, critical: true }] }
    let mutable csr = marshal_and_parse_csr(t, &template)
    if csr.dns_names.length() != 1 or csr.dns_names[0] != "foo.example.com" {
        t.common.errorf("Extension did not override template. Got %v\n", csr.dns_names)
    }
    if csr.extensions.length() != 1 or not csr.extensions[0].id.equal(oid_extension_subject_alt_name) or not csr.extensions[0].critical {
        t.common.errorf("SAN extension was not faithfully copied, got %#v", csr.extensions)
    }
    template.attributes = [pkix::AttributeTypeAndValueSET { type: oid_extension_request, value: [[pkix::AttributeTypeAndValue { type: oid_extension_authority_info_access, value: "foo" as [byte] }]] }]
    csr = marshal_and_parse_csr(t, &template)
    {
        let l = csr.attributes.length()
        if l != 1 {
            t.common.errorf("incorrect number of attributes: %d\n", l)
        }
    }
    if not csr.attributes[0].type.equal(oid_extension_request) or csr.attributes[0].value.length() != 1 or csr.attributes[0].value[0].length() != 2 {
        t.common.errorf("bad attributes: %#v\n", csr.attributes)
    }
    let mutable san_contents2: [byte] = nil
    (san_contents2, err) = marshal_sa_ns(["foo2.example.com"], nil, nil, nil)
    if err != nil {
        t.common.fatal(err)
    }
    template.attributes[0].value[0] = template.attributes[0].value[0].appending(pkix::AttributeTypeAndValue { type: oid_extension_subject_alt_name, value: san_contents2 })
    csr = marshal_and_parse_csr(t, &template)
    if csr.dns_names.length() != 1 or csr.dns_names[0] != "foo2.example.com" {
        t.common.errorf("Attributes did not override ExtraExtensions. Got %v\n", csr.dns_names)
    }
}

export function test_parse_certificate_request(mutable t: &testing::T) {
    for csr_base64 in csr_base64_array {
        let csr_bytes = from_base64(csr_base64)
        let (csr, err) = parse_certificate_request(csr_bytes)
        if err != nil {
            t.common.fatalf("failed to parse CSR: %s", err)
        }
        if csr.email_addresses.length() != 1 or csr.email_addresses[0] != "gopher@golang.org" {
            t.common.errorf("incorrect email addresses found: %v", csr.email_addresses)
        }
        if csr.dns_names.length() != 1 or csr.dns_names[0] != "test.example.com" {
            t.common.errorf("incorrect DNS names found: %v", csr.dns_names)
        }
        if csr.subject.country.length() != 1 or csr.subject.country[0] != "AU" {
            t.common.errorf("incorrect Subject name: %v", csr.subject)
        }
        let mutable found = false
        for e in csr.extensions {
            if e.id.equal(oid_extension_basic_constraints) {
                found = true
                break
            }
        }
        if not found {
            t.common.errorf("basic constraints extension not found in CSR")
        }
    }
}

export function test_critical_flag_in_csr_requested_extensions(mutable t: &testing::T) {
    // This CSR contains an extension request where the extensions have a
    // critical flag in them. In the past we failed to handle this.
    const CSR_BASE64 = "MIICrTCCAZUCAQIwMzEgMB4GA1UEAwwXU0NFUCBDQSBmb3IgRGV2ZWxlciBTcmwxDzANBgNVBAsMBjQzNTk3MTCCASIwDQYJKoZIhvcNAQEBBQADggEPADCCAQoCggEBALFMAJ7Zy9YyfgbNlbUWAW0LalNRMPs7aXmLANsCpjhnw3lLlfDPaLeWyKh1nK5I5ojaJOW6KIOSAcJkDUe3rrE0wR0RVt3UxArqs0R/ND3u5Q+bDQY2X1HAFUHzUzcdm5JRAIA355v90teMckaWAIlkRQjDE22Lzc6NAl64KOd1rqOUNj8+PfX6fSo20jm94Pp1+a6mfk3G/RUWVuSm7owO5DZI/Fsi2ijdmb4NUar6K/bDKYTrDFkzcqAyMfP3TitUtBp19Mp3B1yAlHjlbp/r5fSSXfOGHZdgIvp0WkLuK2u5eQrX5l7HMB/5epgUs3HQxKY6ljhh5wAjDwz//LsCAwEAAaA1MDMGCSqGSIb3DQEJDjEmMCQwEgYDVR0TAQH/BAgwBgEB/wIBADAOBgNVHQ8BAf8EBAMCAoQwDQYJKoZIhvcNAQEFBQADggEBAAMq3bxJSPQEgzLYR/yaVvgjCDrc3zUbIwdOis6Go06Q4RnjH5yRaSZAqZQTDsPurQcnz2I39VMGEiSkFJFavf4QHIZ7QFLkyXadMtALc87tm17Ej719SbHcBSSZayR9VYJUNXRLayI6HvyUrmqcMKh+iX3WY3ICr59/wlM0tYa8DYN4yzmOa2Onb29gy3YlaF5A2AKAMmk003cRT9gY26mjpv7d21czOSSeNyVIoZ04IR9ee71vWTMdv0hu/af5kSjQ+ZG5/Qgc0+mnECLz/1gtxt1srLYbtYQ/qAY8oX1DCSGFS61tN/vl+4cxGMD/VGcGzADRLRHSlVqy2Qgss6Q="
    let csr_bytes = from_base64(CSR_BASE64)
    let (csr, err) = parse_certificate_request(csr_bytes)
    if err != nil {
        t.common.fatalf("failed to parse CSR: %s", err)
    }
    let expected: [struct { export id: asn1::ObjectIdentifier, export value: [byte] }] = [struct { export id: asn1::ObjectIdentifier, export value: [byte] } { id: oid_extension_basic_constraints, value: from_base64("MAYBAf8CAQA=") }, struct { export id: asn1::ObjectIdentifier, export value: [byte] } { id: oid_extension_key_usage, value: from_base64("AwIChA==") }]
    {
        let n = csr.extensions.length()
        if n != expected.length() {
            t.common.fatalf("expected to find %d extensions but found %d", expected.length(), n)
        }
    }
    for (i, extension) in csr.extensions {
        if not extension.id.equal(expected[i].id) {
            t.common.fatalf("extension #%d has unexpected type %v (expected %v)", i, extension.id, expected[i].id)
        }
        if not bytes::equal(extension.value, expected[i].value) {
            t.common.fatalf("extension #%d has unexpected contents %x (expected %x)", i, extension.value, expected[i].value)
        }
    }
}

// serialise_and_parse generates a self-signed certificate from template and
// returns a parsed version of it.
function serialise_and_parse(mutable t: &testing::T, template: &Certificate) -> &Certificate {
    t.common.helper()
    let (der_bytes, mutable err) = create_certificate(rand::reader, template, template, &test_private_key.public_key, test_private_key)
    if err != nil {
        t.common.fatalf("failed to create certificate: %s", err)
        return nil
    }
    let mutable cert: &Certificate = nil
    (cert, err) = parse_certificate(der_bytes)
    if err != nil {
        t.common.fatalf("failed to parse certificate: %s", err)
        return nil
    }
    return cert
}

export function test_max_path_len_not_ca(mutable t: &testing::T) {
    let mutable template = &Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "Σ Acme Co" },
        not_before: time::unix(1000, 0),
        not_after: time::unix(100000, 0),
        basic_constraints_valid: true,
        is_ca: false,
    }
    {
        let m = serialise_and_parse(t, template).max_path_len
        if m != -1 {
            t.common.errorf("MaxPathLen should be -1 when IsCa is false, got %d", m)
        }
    }
    template.max_path_len = -1
    {
        let m = serialise_and_parse(t, template).max_path_len
        if m != -1 {
            t.common.errorf("MaxPathLen should be -1 when IsCa is false and MaxPathLen set to -1, got %d", m)
        }
    }
    template.max_path_len = 5
    {
        let (_, err) = create_certificate(rand::reader, template, template, &test_private_key.public_key, test_private_key)
        if err == nil {
            t.common.error("specifying a MaxPathLen when IsCA is false should fail")
        }
    }
    template.max_path_len = 0
    template.max_path_len_zero = true
    {
        let (_, err) = create_certificate(rand::reader, template, template, &test_private_key.public_key, test_private_key)
        if err == nil {
            t.common.error("setting MaxPathLenZero when IsCA is false should fail")
        }
    }
    template.basic_constraints_valid = false
    {
        let m = serialise_and_parse(t, template).max_path_len
        if m != 0 {
            t.common.errorf("Bad MaxPathLen should be ignored if BasicConstraintsValid is false, got %d", m)
        }
    }
}

export function test_max_path_len(mutable t: &testing::T) {
    let mutable template = &Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "Σ Acme Co" },
        not_before: time::unix(1000, 0),
        not_after: time::unix(100000, 0),
        basic_constraints_valid: true,
        is_ca: true,
    }
    let cert1 = serialise_and_parse(t, template)
    {
        let m = cert1.max_path_len
        if m != -1 {
            t.common.errorf("Omitting MaxPathLen didn't turn into -1, got %d", m)
        }
    }
    if cert1.max_path_len_zero {
        t.common.errorf("Omitting MaxPathLen resulted in MaxPathLenZero")
    }
    template.max_path_len = 1
    let cert2 = serialise_and_parse(t, template)
    {
        let m = cert2.max_path_len
        if m != 1 {
            t.common.errorf("Setting MaxPathLen didn't work. Got %d but set 1", m)
        }
    }
    if cert2.max_path_len_zero {
        t.common.errorf("Setting MaxPathLen resulted in MaxPathLenZero")
    }
    template.max_path_len = 0
    template.max_path_len_zero = true
    let cert3 = serialise_and_parse(t, template)
    {
        let m = cert3.max_path_len
        if m != 0 {
            t.common.errorf("Setting MaxPathLenZero didn't work, got %d", m)
        }
    }
    if not cert3.max_path_len_zero {
        t.common.errorf("Setting MaxPathLen to zero didn't result in MaxPathLenZero")
    }
}

export function test_no_authority_key_id_in_self_signed_cert(mutable t: &testing::T) {
    let mutable template = &Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "Σ Acme Co" },
        not_before: time::unix(1000, 0),
        not_after: time::unix(100000, 0),
        basic_constraints_valid: true,
        is_ca: true,
        subject_key_id: [1, 2, 3, 4],
    }
    {
        let cert = serialise_and_parse(t, template)
        if cert.authority_key_id.length() != 0 {
            t.common.fatalf("self-signed certificate contained default authority key id")
        }
    }
    template.authority_key_id = [1, 2, 3, 4]
    {
        let cert = serialise_and_parse(t, template)
        if cert.authority_key_id.length() == 0 {
            t.common.fatalf("self-signed certificate erased explicit authority key id")
        }
    }
}

export function test_no_subject_key_id_in_cert(mutable t: &testing::T) {
    let mutable template = &Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "Σ Acme Co" },
        not_before: time::unix(1000, 0),
        not_after: time::unix(100000, 0),
        basic_constraints_valid: true,
        is_ca: true,
    }
    {
        let cert = serialise_and_parse(t, template)
        if cert.subject_key_id.length() == 0 {
            t.common.fatalf("self-signed certificate did not generate subject key id using the public key")
        }
    }
    template.is_ca = false
    {
        let cert = serialise_and_parse(t, template)
        if cert.subject_key_id.length() != 0 {
            t.common.fatalf("self-signed certificate generated subject key id when it isn't a CA")
        }
    }
    template.subject_key_id = [1, 2, 3, 4]
    {
        let cert = serialise_and_parse(t, template)
        if cert.subject_key_id.length() == 0 {
            t.common.fatalf("self-signed certificate erased explicit subject key id")
        }
    }
}

export function test_asn1_bit_length(mutable t: &testing::T) {
    let tests: [struct { bytes: [byte], bit_len: integer }] = [
        struct { bytes: [byte], bit_len: integer } { bytes: nil, bit_len: 0 },
        struct { bytes: [byte], bit_len: integer } { bytes: [0x00], bit_len: 0 },
        struct { bytes: [byte], bit_len: integer } { bytes: [0x00, 0x00], bit_len: 0 },
        struct { bytes: [byte], bit_len: integer } { bytes: [0xf0], bit_len: 4 },
        struct { bytes: [byte], bit_len: integer } { bytes: [0x88], bit_len: 5 },
        struct { bytes: [byte], bit_len: integer } { bytes: [0xff], bit_len: 8 },
        struct { bytes: [byte], bit_len: integer } { bytes: [0xff, 0x80], bit_len: 9 },
        struct { bytes: [byte], bit_len: integer } { bytes: [0xff, 0x81], bit_len: 16 }
    ]
    for (i, test) in tests {
        {
            let got = asn1_bit_length(test.bytes)
            if got != test.bit_len {
                t.common.errorf("#%d: calculated bit-length of %d for %x, wanted %d", i, got, test.bytes, test.bit_len)
            }
        }
    }
}

export function test_verify_empty_certificate(mutable t: &testing::T) {
    {
        let (_, err) = (&Certificate {}).verify(VerifyOptions {})
        if err != err_not_parsed {
            t.common.errorf("Verifying empty certificate resulted in unexpected error: %q (wanted %q)", err, err_not_parsed)
        }
    }
}

export function test_insecure_algorithm_error_string(mutable t: &testing::T) {
    let tests: [struct { sa: SignatureAlgorithm, want: string }] = [
        struct { sa: SignatureAlgorithm, want: string } { sa: MD5_WITH_RSA, want: "x509: cannot verify signature: insecure algorithm MD5-RSA" },
        struct { sa: SignatureAlgorithm, want: string } { sa: SHA1_WITH_RSA, want: "x509: cannot verify signature: insecure algorithm SHA1-RSA" },
        struct { sa: SignatureAlgorithm, want: string } { sa: ECDSA_WITH_SHA1, want: "x509: cannot verify signature: insecure algorithm ECDSA-SHA1" },
        struct { sa: SignatureAlgorithm, want: string } { sa: MD2_WITH_RSA, want: "x509: cannot verify signature: insecure algorithm 1" },
        struct { sa: SignatureAlgorithm, want: string } { sa: -1, want: "x509: cannot verify signature: insecure algorithm -1" },
        struct { sa: SignatureAlgorithm, want: string } { sa: 0, want: "x509: cannot verify signature: insecure algorithm 0" },
        struct { sa: SignatureAlgorithm, want: string } { sa: 9999, want: "x509: cannot verify signature: insecure algorithm 9999" }
    ]
    for (i, tt) in tests {
        {
            let got = fmt::sprint(tt.sa as InsecureAlgorithmError)
            if got != tt.want {
                t.common.errorf("%d. mismatch.\n got: %s\nwant: %s\n", i, got, tt.want)
            }
        }
    }
}

// These CSR was generated with OpenSSL:
// openssl req -out CSR.csr -new -sha256 -nodes -keyout privateKey.key -config openssl.cnf
// With openssl.cnf containing the following sections:
// [ v3_req ]
// basicConstraints = CA:FALSE
// keyUsage = nonRepudiation, digitalSignature, keyEncipherment
// subjectAltName = email:gopher@golang.org,DNS:test.example.com
// [ req_attributes ]
// challengePassword = ignored challenge
// unstructuredName  = ignored unstructured name
let csr_base64_array: [string; 2] = ["MIIDHDCCAgQCAQAwfjELMAkGA1UEBhMCQVUxEzARBgNVBAgMClNvbWUtU3RhdGUxITAfBgNVBAoMGEludGVybmV0IFdpZGdpdHMgUHR5IEx0ZDEUMBIGA1UEAwwLQ29tbW9uIE5hbWUxITAfBgkqhkiG9w0BCQEWEnRlc3RAZW1haWwuYWRkcmVzczCCASIwDQYJKoZIhvcNAQEBBQADggEPADCCAQoCggEBAK1GY4YFx2ujlZEOJxQVYmsjUnLsd5nFVnNpLE4cV+77sgv9NPNlB8uhn3MXt5leD34rm/2BisCHOifPucYlSrszo2beuKhvwn4+2FxDmWtBEMu/QA16L5IvoOfYZm/gJTsPwKDqvaR0tTU67a9OtxwNTBMI56YKtmwd/o8d3hYv9cg+9ZGAZ/gKONcg/OWYx/XRh6bd0g8DMbCikpWgXKDsvvK1Nk+VtkDO1JxuBaj4Lz/p/MifTfnHoqHxWOWl4EaTs4Ychxsv34/rSj1KD1tJqorIv5Xv2aqv4sjxfbrYzX4kvS5SC1goIovLnhj5UjmQ3Qy8u65eow/LLWw+YFcCAwEAAaBZMFcGCSqGSIb3DQEJDjFKMEgwCQYDVR0TBAIwADALBgNVHQ8EBAMCBeAwLgYDVR0RBCcwJYERZ29waGVyQGdvbGFuZy5vcmeCEHRlc3QuZXhhbXBsZS5jb20wDQYJKoZIhvcNAQELBQADggEBAB6VPMRrchvNW61Tokyq3ZvO6/NoGIbuwUn54q6l5VZW0Ep5Nq8juhegSSnaJ0jrovmUgKDN9vEo2KxuAtwG6udS6Ami3zP+hRd4k9Q8djJPb78nrjzWiindLK5Fps9U5mMoi1ER8ViveyAOTfnZt/jsKUaRsscY2FzE9t9/o5moE6LTcHUS4Ap1eheR+J72WOnQYn3cifYaemsA9MJuLko+kQ6xseqttbh9zjqd9fiCSh/LNkzos9c+mg2yMADitaZinAh+HZi50ooEbjaT3erNq9O6RqwJlgD00g6MQdoz9bTAryCUhCQfkIaepmQ7BxS0pqWNW3MMwfDwx/Snz6g=", "MIIDaTCCAlECAQAwfjELMAkGA1UEBhMCQVUxEzARBgNVBAgMClNvbWUtU3RhdGUxITAfBgNVBAoMGEludGVybmV0IFdpZGdpdHMgUHR5IEx0ZDEUMBIGA1UEAwwLQ29tbW9uIE5hbWUxITAfBgkqhkiG9w0BCQEWEnRlc3RAZW1haWwuYWRkcmVzczCCASIwDQYJKoZIhvcNAQEBBQADggEPADCCAQoCggEBAK1GY4YFx2ujlZEOJxQVYmsjUnLsd5nFVnNpLE4cV+77sgv9NPNlB8uhn3MXt5leD34rm/2BisCHOifPucYlSrszo2beuKhvwn4+2FxDmWtBEMu/QA16L5IvoOfYZm/gJTsPwKDqvaR0tTU67a9OtxwNTBMI56YKtmwd/o8d3hYv9cg+9ZGAZ/gKONcg/OWYx/XRh6bd0g8DMbCikpWgXKDsvvK1Nk+VtkDO1JxuBaj4Lz/p/MifTfnHoqHxWOWl4EaTs4Ychxsv34/rSj1KD1tJqorIv5Xv2aqv4sjxfbrYzX4kvS5SC1goIovLnhj5UjmQ3Qy8u65eow/LLWw+YFcCAwEAAaCBpTAgBgkqhkiG9w0BCQcxEwwRaWdub3JlZCBjaGFsbGVuZ2UwKAYJKoZIhvcNAQkCMRsMGWlnbm9yZWQgdW5zdHJ1Y3R1cmVkIG5hbWUwVwYJKoZIhvcNAQkOMUowSDAJBgNVHRMEAjAAMAsGA1UdDwQEAwIF4DAuBgNVHREEJzAlgRFnb3BoZXJAZ29sYW5nLm9yZ4IQdGVzdC5leGFtcGxlLmNvbTANBgkqhkiG9w0BAQsFAAOCAQEAgxe2N5O48EMsYE7o0rZBB0wi3Ov5/yYfnmmVI22Y3sP6VXbLDW0+UWIeSccOhzUCcZ/G4qcrfhhx6gTZTeA01nP7TdTJURvWAH5iFqj9sQ0qnLq6nEcVHij3sG6M5+BxAIVClQBk6lTCzgphc835Fjj6qSLuJ20XHdL5UfUbiJxx299CHgyBRL+hBUIPfz8p+ZgamyAuDLfnj54zzcRVyLlrmMLNPZNll1Q70RxoU6uWvLH8wB8vQe3Q/guSGubLyLRTUQVPh+dw1L4t8MKFWfX/48jwRM4gIRHFHPeAAE9D9YAoqdIvj/iFm/eQ++7DP8MDwOZWsXeB6jjwHuLmkQ=="]

let md5cert = "\n-----BEGIN CERTIFICATE-----\nMIIB4TCCAUoCCQCfmw3vMgPS5TANBgkqhkiG9w0BAQQFADA1MQswCQYDVQQGEwJB\nVTETMBEGA1UECBMKU29tZS1TdGF0ZTERMA8GA1UEChMITUQ1IEluYy4wHhcNMTUx\nMjAzMTkyOTMyWhcNMjkwODEyMTkyOTMyWjA1MQswCQYDVQQGEwJBVTETMBEGA1UE\nCBMKU29tZS1TdGF0ZTERMA8GA1UEChMITUQ1IEluYy4wgZ8wDQYJKoZIhvcNAQEB\nBQADgY0AMIGJAoGBANrq2nhLQj5mlXbpVX3QUPhfEm/vdEqPkoWtR/jRZIWm4WGf\nWpq/LKHJx2Pqwn+t117syN8l4U5unyAi1BJSXjBwPZNd7dXjcuJ+bRLV7FZ/iuvs\ncfYyQQFTxan4TaJMd0x1HoNDbNbjHa02IyjjYE/r3mb/PIg+J2t5AZEh80lPAgMB\nAAEwDQYJKoZIhvcNAQEEBQADgYEAjGzp3K3ey/YfKHohf33yHHWd695HQxDAP+wY\ncs9/TAyLR+gJzJP7d18EcDDLJWVi7bhfa4EAD86di05azOh9kWSn4b3o9QYRGCSw\nGNnI3Zk0cwNKA49hZntKKiy22DhRk7JAHF01d6Bu3KkHkmENrtJ+zj/+159WAnUa\nqViorq4=\n-----END CERTIFICATE-----\n"

export function test_md5(mutable t: &testing::T) {
    let (pem_block, _) = pem::decode(md5cert as [byte])
    let (mutable cert, mutable err) = parse_certificate(pem_block.bytes)
    if err != nil {
        t.common.fatalf("failed to parse certificate: %s", err)
    }
    {
        let sa = cert.signature_algorithm
        if sa != MD5_WITH_RSA {
            t.common.errorf("signature algorithm is %v, want %v", sa, MD5_WITH_RSA)
        }
    }
    {
        err = cert.check_signature_from(cert)
        if err == nil {
            t.common.fatalf("certificate verification succeeded incorrectly")
        }
    }
    {
        let (_, ok) = try_as<InsecureAlgorithmError>(err)
        if not ok {
            t.common.fatalf("certificate verification returned %v (%T), wanted InsecureAlgorithmError", err, err)
        }
    }
}

export function test_sha1(mutable t: &testing::T) {
    let (pem_block, _) = pem::decode(ecdsa_sha1_cert_pem as [byte])
    let (mutable cert, mutable err) = parse_certificate(pem_block.bytes)
    if err != nil {
        t.common.fatalf("failed to parse certificate: %s", err)
    }
    {
        let sa = cert.signature_algorithm
        if sa != ECDSA_WITH_SHA1 {
            t.common.errorf("signature algorithm is %v, want %v", sa, ECDSA_WITH_SHA1)
        }
    }
    {
        err = cert.check_signature_from(cert)
        if err == nil {
            t.common.fatalf("certificate verification succeeded incorrectly")
        }
    }
    {
        let (_, ok) = try_as<InsecureAlgorithmError>(err)
        if not ok {
            t.common.fatalf("certificate verification returned %v (%T), wanted InsecureAlgorithmError", err, err)
        }
    }
}

// CERT_MISSING_RSANULL contains an RSA public key where the AlgorithmIdentifier
// parameters are omitted rather than being an ASN.1 NULL.
const CERT_MISSING_RSANULL = "\n-----BEGIN CERTIFICATE-----\nMIIB7TCCAVigAwIBAgIBADALBgkqhkiG9w0BAQUwJjEQMA4GA1UEChMHQWNtZSBD\nbzESMBAGA1UEAxMJMTI3LjAuMC4xMB4XDTExMTIwODA3NTUxMloXDTEyMTIwNzA4\nMDAxMlowJjEQMA4GA1UEChMHQWNtZSBDbzESMBAGA1UEAxMJMTI3LjAuMC4xMIGc\nMAsGCSqGSIb3DQEBAQOBjAAwgYgCgYBO0Hsx44Jk2VnAwoekXh6LczPHY1PfZpIG\nhPZk1Y/kNqcdK+izIDZFI7Xjla7t4PUgnI2V339aEu+H5Fto5OkOdOwEin/ekyfE\nARl6vfLcPRSr0FTKIQzQTW6HLlzF0rtNS0/Otiz3fojsfNcCkXSmHgwa2uNKWi7e\nE5xMQIhZkwIDAQABozIwMDAOBgNVHQ8BAf8EBAMCAKAwDQYDVR0OBAYEBAECAwQw\nDwYDVR0jBAgwBoAEAQIDBDALBgkqhkiG9w0BAQUDgYEANh+zegx1yW43RmEr1b3A\np0vMRpqBWHyFeSnIyMZn3TJWRSt1tukkqVCavh9a+hoV2cxVlXIWg7nCto/9iIw4\nhB2rXZIxE0/9gzvGnfERYraL7KtnvshksBFQRlgXa5kc0x38BvEO5ZaoDPl4ILdE\nGFGNEH5PlGffo05wc46QkYU=\n-----END CERTIFICATE-----"

export function test_rsa_missing_null_parameters(mutable t: &testing::T) {
    let (block, _) = pem::decode(CERT_MISSING_RSANULL as [byte])
    {
        let (_, err) = parse_certificate(block.bytes)
        if err == nil {
            t.common.error("unexpected success when parsing certificate with missing RSA NULL parameter")
        } else if not strings::contains(err.error(), "missing NULL") {
            t.common.errorf("unrecognised error when parsing certificate with missing RSA NULL parameter: %s", err)
        }
    }
}

const CERT_ISOOID = "-----BEGIN CERTIFICATE-----\nMIIB5TCCAVKgAwIBAgIQNwyL3RPWV7dJQp34HwZG9DAJBgUrDgMCHQUAMBExDzAN\nBgNVBAMTBm15dGVzdDAeFw0xNjA4MDkyMjExMDVaFw0zOTEyMzEyMzU5NTlaMBEx\nDzANBgNVBAMTBm15dGVzdDCBnzANBgkqhkiG9w0BAQEFAAOBjQAwgYkCgYEArzIH\nGsyDB3ohIGkkvijF2PTRUX1bvOtY1eUUpjwHyu0twpAKSuaQv2Ha+/63+aHe8O86\nBT+98wjXFX6RFSagtAujo80rIF2dSm33BGt18pDN8v6zp93dnAm0jRaSQrHJ75xw\n5O+S1oEYR1LtUoFJy6qB104j6aINBAgOiLIKiMkCAwEAAaNGMEQwQgYDVR0BBDsw\nOYAQVuYVQ/WDjdGSkZRlTtJDNKETMBExDzANBgNVBAMTBm15dGVzdIIQtwyL3RPW\nV7dJQp34HwZG9DAJBgUrDgMCHQUAA4GBABngrSkH7vG5lY4sa4AZF59lAAXqBVJE\nJ4TBiKC62hCdZv18rBleP6ETfhbPg7pTs8p4ebQbpmtNxRS9Lw3MzQ8Ya5Ybwzj2\nNwBSyCtCQl7mrEg4nJqJl4A2EUhnET/oVxU0oTV/SZ3ziGXcY1oG1s6vidV7TZTu\nMCRtdSdaM7g3\n-----END CERTIFICATE-----"

export function test_isooid_in_certificate(mutable t: &testing::T) {
    let (block, _) = pem::decode(CERT_ISOOID as [byte])
    {
        let (cert, err) = parse_certificate(block.bytes)
        if err != nil {
            t.common.errorf("certificate with ISO OID failed to parse: %s", err)
        } else if cert.signature_algorithm == UNKNOWN_SIGNATURE_ALGORITHM {
            t.common.errorf("ISO OID not recognised in certificate")
        }
    }
}

// CERT_MULTIPLE_RDN contains a RelativeDistinguishedName with two elements (the
// common name and serial number). This particular certificate was the first
// such certificate in the “Pilot” Certificate Transparency log.
const CERT_MULTIPLE_RDN = "\n-----BEGIN CERTIFICATE-----\nMIIFRzCCBC+gAwIBAgIEOl59NTANBgkqhkiG9w0BAQUFADA9MQswCQYDVQQGEwJz\naTEbMBkGA1UEChMSc3RhdGUtaW5zdGl0dXRpb25zMREwDwYDVQQLEwhzaWdvdi1j\nYTAeFw0xMjExMTYxMDUyNTdaFw0xNzExMTYxMjQ5MDVaMIGLMQswCQYDVQQGEwJz\naTEbMBkGA1UEChMSc3RhdGUtaW5zdGl0dXRpb25zMRkwFwYDVQQLExB3ZWItY2Vy\ndGlmaWNhdGVzMRAwDgYDVQQLEwdTZXJ2ZXJzMTIwFAYDVQQFEw0xMjM2NDg0MDEw\nMDEwMBoGA1UEAxMTZXBvcnRhbC5tc3MuZWR1cy5zaTCCASIwDQYJKoZIhvcNAQEB\nBQADggEPADCCAQoCggEBAMrNkZH9MPuBTjMGNk3sJX8V+CkFx/4ru7RTlLS6dlYM\n098dtSfJ3s2w0p/1NB9UmR8j0yS0Kg6yoZ3ShsSO4DWBtcQD8820a6BYwqxxQTNf\nHSRZOc+N/4TQrvmK6t4k9Aw+YEYTMrWOU4UTeyhDeCcUsBdh7HjfWsVaqNky+2sv\noic3zP5gF+2QfPkvOoHT3FLR8olNhViIE6Kk3eFIEs4dkq/ZzlYdLb8pHQoj/sGI\nzFmA5AFvm1HURqOmJriFjBwaCtn8AVEYOtQrnUCzJYu1ex8azyS2ZgYMX0u8A5Z/\ny2aMS/B2W+H79WcgLpK28vPwe7vam0oFrVytAd+u65ECAwEAAaOCAf4wggH6MA4G\nA1UdDwEB/wQEAwIFoDBABgNVHSAEOTA3MDUGCisGAQQBr1kBAwMwJzAlBggrBgEF\nBQcCARYZaHR0cDovL3d3dy5jYS5nb3Yuc2kvY3BzLzAfBgNVHREEGDAWgRRwb2Rw\nb3JhLm1pemtzQGdvdi5zaTCB8QYDVR0fBIHpMIHmMFWgU6BRpE8wTTELMAkGA1UE\nBhMCc2kxGzAZBgNVBAoTEnN0YXRlLWluc3RpdHV0aW9uczERMA8GA1UECxMIc2ln\nb3YtY2ExDjAMBgNVBAMTBUNSTDM5MIGMoIGJoIGGhldsZGFwOi8veDUwMC5nb3Yu\nc2kvb3U9c2lnb3YtY2Esbz1zdGF0ZS1pbnN0aXR1dGlvbnMsYz1zaT9jZXJ0aWZp\nY2F0ZVJldm9jYXRpb25MaXN0P2Jhc2WGK2h0dHA6Ly93d3cuc2lnb3YtY2EuZ292\nLnNpL2NybC9zaWdvdi1jYS5jcmwwKwYDVR0QBCQwIoAPMjAxMjExMTYxMDUyNTda\ngQ8yMDE3MTExNjEyNDkwNVowHwYDVR0jBBgwFoAUHvjUU2uzgwbpBAZXAvmlv8ZY\nPHIwHQYDVR0OBBYEFGI1Duuu+wTGDZka/xHNbwcbM69ZMAkGA1UdEwQCMAAwGQYJ\nKoZIhvZ9B0EABAwwChsEVjcuMQMCA6gwDQYJKoZIhvcNAQEFBQADggEBAHny0K1y\nBQznrzDu3DDpBcGYguKU0dvU9rqsV1ua4nxkriSMWjgsX6XJFDdDW60I3P4VWab5\nag5fZzbGqi8kva/CzGgZh+CES0aWCPy+4Gb8lwOTt+854/laaJvd6kgKTER7z7U9\n9C86Ch2y4sXNwwwPJ1A9dmrZJZOcJjS/WYZgwaafY2Hdxub5jqPE5nehwYUPVu9R\nuH6/skk4OEKcfOtN0hCnISOVuKYyS4ANARWRG5VGHIH06z3lGUVARFRJ61gtAprd\nLa+fgSS+LVZ+kU2TkeoWAKvGq8MAgDq4D4Xqwekg7WKFeuyusi/NI5rm40XgjBMF\nDF72IUofoVt7wo0=\n-----END CERTIFICATE-----"

export function test_multiple_rdn(mutable t: &testing::T) {
    let (block, _) = pem::decode(CERT_MULTIPLE_RDN as [byte])
    let (cert, err) = parse_certificate(block.bytes)
    if err != nil {
        t.common.fatalf("certificate with two elements in an RDN failed to parse: %v", err)
    }
    {
        let want = "eportal.mss.edus.si"
        if cert.subject.common_name != want {
            t.common.errorf("got common name of %q, but want %q", cert.subject.common_name, want)
        }
    }
    {
        let want = "1236484010010"
        if cert.subject.serial_number != want {
            t.common.errorf("got serial number of %q, but want %q", cert.subject.serial_number, want)
        }
    }
}

export function test_system_cert_pool(mutable t: &testing::T) {
    if runtime::GOOS == "windows" or runtime::GOOS == "darwin" or runtime::GOOS == "ios" {
        t.common.skip("not implemented on Windows (Issue 16736, 18609) or darwin (Issue 46287)")
    }
    let (a, mutable err) = system_cert_pool()
    if err != nil {
        t.common.fatal(err)
    }
    let mutable b: &CertPool = nil
    (b, err) = system_cert_pool()
    if err != nil {
        t.common.fatal(err)
    }
    if not cert_pool_equal(a, b) {
        t.common.fatal("two calls to SystemCertPool had different results")
    }
    {
        let ok = b.append_certs_from_pem("\n-----BEGIN CERTIFICATE-----\nMIIDBjCCAe6gAwIBAgIRANXM5I3gjuqDfTp/PYrs+u8wDQYJKoZIhvcNAQELBQAw\nEjEQMA4GA1UEChMHQWNtZSBDbzAeFw0xODAzMjcxOTU2MjFaFw0xOTAzMjcxOTU2\nMjFaMBIxEDAOBgNVBAoTB0FjbWUgQ28wggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAw\nggEKAoIBAQDK+9m3rjsO2Djes6bIYQZ3eV29JF09ZrjOrEHLtaKrD6/acsoSoTsf\ncQr+rzzztdB5ijWXCS64zo/0OiqBeZUNZ67jVdToa9qW5UYe2H0Y+ZNdfA5GYMFD\nyk/l3/uBu3suTZPfXiW2TjEi27Q8ruNUIZ54DpTcs6y2rBRFzadPWwn/VQMlvRXM\njrzl8Y08dgnYmaAHprxVzwMXcQ/Brol+v9GvjaH1DooHqkn8O178wsPQNhdtvN01\nIXL46cYdcUwWrE/GX5u+9DaSi+0KWxAPQ+NVD5qUI0CKl4714yGGh7feXMjJdHgl\nVG4QJZlJvC4FsURgCHJT6uHGIelnSwhbAgMBAAGjVzBVMA4GA1UdDwEB/wQEAwIF\noDATBgNVHSUEDDAKBggrBgEFBQcDATAMBgNVHRMBAf8EAjAAMCAGA1UdEQQZMBeC\nFVRlc3RTeXN0ZW1DZXJ0UG9vbC5nbzANBgkqhkiG9w0BAQsFAAOCAQEAwuSRx/VR\nBKh2ICxZjL6jBwk/7UlU1XKbhQD96RqkidDNGEc6eLZ90Z5XXTurEsXqdm5jQYPs\n1cdcSW+fOSMl7MfW9e5tM66FaIPZl9rKZ1r7GkOfgn93xdLAWe8XHd19xRfDreub\nYC8DVqgLASOEYFupVSl76ktPfxkU5KCvmUf3P2PrRybk1qLGFytGxfyice2gHSNI\ngify3K/+H/7wCkyFW4xYvzl7WW4mXxoqPRPjQt1J423DhnnQ4G1P8V/vhUpXNXOq\nN9IEPnWuihC09cyx/WMQIUlWnaQLHdfpPS04Iez3yy2PdfXJzwfPrja7rNE+skK6\npa/O1nF0AfWOpw==\n-----END CERTIFICATE-----\n\t" as [byte])
        if not ok {
            t.common.fatal("AppendCertsFromPEM failed")
        }
    }
    if reflect::deep_equal(a, b) {
        t.common.fatal("changing one pool modified the other")
    }
}

const EMPTY_NAME_CONSTRAINTS_PEM = "\n-----BEGIN CERTIFICATE-----\nMIIC1jCCAb6gAwIBAgICEjQwDQYJKoZIhvcNAQELBQAwKDEmMCQGA1UEAxMdRW1w\ndHkgbmFtZSBjb25zdHJhaW50cyBpc3N1ZXIwHhcNMTMwMjAxMDAwMDAwWhcNMjAw\nNTMwMTA0ODM4WjAhMR8wHQYDVQQDExZFbXB0eSBuYW1lIGNvbnN0cmFpbnRzMIIB\nIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAwriElUIt3LCqmJObs+yDoWPD\nF5IqgWk6moIobYjPfextZiYU6I3EfvAwoNxPDkN2WowcocUZMJbEeEq5ebBksFnx\nf12gBxlIViIYwZAzu7aFvhDMyPKQI3C8CG0ZSC9ABZ1E3umdA3CEueNOmP/TChNq\nCl23+BG1Qb/PJkpAO+GfpWSVhTcV53Mf/cKvFHcjGNrxzdSoq9fyW7a6gfcGEQY0\nLVkmwFWUfJ0wT8kaeLr0E0tozkIfo01KNWNzv6NcYP80QOBRDlApWu9ODmEVJHPD\nblx4jzTQ3JLa+4DvBNOjVUOp+mgRmjiW0rLdrxwOxIqIOwNjweMCp/hgxX/hTQID\nAQABoxEwDzANBgNVHR4EBjAEoAChADANBgkqhkiG9w0BAQsFAAOCAQEAWG+/zUMH\nQhP8uNCtgSHyim/vh7wminwAvWgMKxlkLBFns6nZeQqsOV1lABY7U0Zuoqa1Z5nb\n6L+iJa4ElREJOi/erLc9uLwBdDCAR0hUTKD7a6i4ooS39DTle87cUnj0MW1CUa6H\nv5SsvpYW+1XleYJk/axQOOTcy4Es53dvnZsjXH0EA/QHnn7UV+JmlE3rtVxcYp6M\nLYPmRhTioROA/drghicRkiu9hxdPyxkYS16M5g3Zj30jdm+k/6C6PeNtN9YmOOga\nnCOSyFYfGhqOANYzpmuV+oIedAsPpIbfIzN8njYUs1zio+1IoI4o8ddM9sCbtPU8\no+WoY6IsCKXV/g==\n-----END CERTIFICATE-----"

export function test_empty_name_constraints(mutable t: &testing::T) {
    let (block, _) = pem::decode(EMPTY_NAME_CONSTRAINTS_PEM as [byte])
    let (_, err) = parse_certificate(block.bytes)
    if err == nil {
        t.common.fatal("unexpected success")
    }
    const EXPECTED = "empty name constraints"
    {
        let str = err.error()
        if not strings::contains(str, EXPECTED) {
            t.common.errorf("expected %q in error but got %q", EXPECTED, str)
        }
    }
}

export function test_pkix_name_string(mutable t: &testing::T) {
    let (der, mutable err) = base64::std_encoding.decode_string(cert_bytes)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable certs: [&Certificate] = nil
    (certs, err) = parse_certificates(der)
    if err != nil {
        t.common.fatal(err)
    }
    let mutable rdns = pkix::Name { locality: ["Gophertown"], extra_names: [pkix::AttributeTypeAndValue { type: [1, 2, 3, 4, 5] as asn1::ObjectIdentifier, value: "golang.org" }] }.to_rdn_sequence()
    let mutable nn = pkix::Name {}
    nn.fill_from_rdn_sequence(&rdns)
    let extra: [pkix::AttributeTypeAndValue] = [pkix::AttributeTypeAndValue { type: [1, 2, 3, 4, 5] as asn1::ObjectIdentifier, value: "backing array" }]
    let extra_not_nil = pkix::Name { locality: ["Gophertown"], extra_names: extra[..<0], names: [pkix::AttributeTypeAndValue { type: [1, 2, 3, 4, 5] as asn1::ObjectIdentifier, value: "golang.org" }] }
    let tests: [struct { dn: pkix::Name, want: string }] = [struct { dn: pkix::Name, want: string } { dn: nn, want: "L=Gophertown,1.2.3.4.5=golang.org" }, struct { dn: pkix::Name, want: string } { dn: extra_not_nil, want: "L=Gophertown" }, struct { dn: pkix::Name, want: string } { dn: pkix::Name {
        common_name: "Steve Kille",
        organization: ["Isode Limited"],
        organizational_unit: ["RFCs"],
        locality: ["Richmond"],
        province: ["Surrey"],
        street_address: ["The Square"],
        postal_code: ["TW9 1DT"],
        serial_number: "RFC 2253",
        country: ["GB"],
    }, want: "SERIALNUMBER=RFC 2253,CN=Steve Kille,OU=RFCs,O=Isode Limited,POSTALCODE=TW9 1DT,STREET=The Square,L=Richmond,ST=Surrey,C=GB" }, struct { dn: pkix::Name, want: string } { dn: certs[0].subject, want: "CN=mail.google.com,O=Google LLC,L=Mountain View,ST=California,C=US" }, struct { dn: pkix::Name, want: string } { dn: pkix::Name { organization: ["#Google, Inc. \n-> 'Alphabet\" "], country: ["US"] }, want: "O=\\#Google\\, Inc. \n-\\> 'Alphabet\\\"\\ ,C=US" }, struct { dn: pkix::Name, want: string } { dn: pkix::Name { common_name: "foo.com", organization: ["Gopher Industries"], extra_names: [pkix::AttributeTypeAndValue { type: [2, 5, 4, 3] as asn1::ObjectIdentifier, value: "bar.com" }] }, want: "CN=bar.com,O=Gopher Industries" }, struct { dn: pkix::Name, want: string } { dn: pkix::Name { locality: ["Gophertown"], extra_names: [pkix::AttributeTypeAndValue { type: [1, 2, 3, 4, 5] as asn1::ObjectIdentifier, value: "golang.org" }] }, want: "1.2.3.4.5=golang.org,L=Gophertown" }, struct { dn: pkix::Name, want: string } { dn: pkix::Name { locality: ["Gophertown"], names: [pkix::AttributeTypeAndValue { type: [1, 2, 3, 4, 5] as asn1::ObjectIdentifier, value: "golang.org" }] }, want: "L=Gophertown,1.2.3.4.5=golang.org" }, struct { dn: pkix::Name, want: string } { dn: pkix::Name { locality: ["Gophertown"], extra_names: [pkix::AttributeTypeAndValue { type: [1, 2, 3, 4, 5] as asn1::ObjectIdentifier, value: "golang.org" }], names: [pkix::AttributeTypeAndValue { type: [1, 2, 3, 4, 6] as asn1::ObjectIdentifier, value: "example.com" }] }, want: "1.2.3.4.5=golang.org,L=Gophertown" }, struct { dn: pkix::Name, want: string } { dn: pkix::Name { common_name: "foobar", extra_names: [pkix::AttributeTypeAndValue { type: [1, 2, 3, 4] as asn1::ObjectIdentifier, value: 42 }] }, want: "1.2.3.4=#02012a,CN=foobar" }, struct { dn: pkix::Name, want: string } { dn: pkix::Name { common_name: "foobar", extra_names: [pkix::AttributeTypeAndValue { type: [2, 3, 4, 5] as asn1::ObjectIdentifier, value: "Lučić" }] }, want: "2.3.4.5=Lučić,CN=foobar" }, struct { dn: pkix::Name, want: string } { dn: pkix::Name { common_name: "foobar", extra_names: [pkix::AttributeTypeAndValue { type: [2, 3, 4, 5] as asn1::ObjectIdentifier, value: "#abcdef" }] }, want: "2.3.4.5=\\#abcdef,CN=foobar" }, struct { dn: pkix::Name, want: string } { dn: pkix::Name { common_name: "foobar", extra_names: [pkix::AttributeTypeAndValue { type: [2, 3, 4, 5] as asn1::ObjectIdentifier, value: "abcdef,GHI" }] }, want: "2.3.4.5=abcdef\\,GHI,CN=foobar" }, struct { dn: pkix::Name, want: string } { dn: pkix::Name { common_name: "foobar", extra_names: [pkix::AttributeTypeAndValue { type: [2, 3, 4, 5] as asn1::ObjectIdentifier, value: "   abcdef " }] }, want: "2.3.4.5=\\   abcdef\\ ,CN=foobar" }]
    for (i, test) in tests {
        {
            let got = test.dn.string()
            if got != test.want {
                t.common.errorf("#%d: String() = \n%s\n, want \n%s", i, got, test.want)
            }
        }
    }
    if extra[0].value != "backing array" {
        t.common.errorf("the backing array of an empty ExtraNames got modified by String")
    }
}

export function test_rdn_sequence_string(mutable t: &testing::T) {
    let oid_country = [2, 5, 4, 6]
    let oid_organization = [2, 5, 4, 10]
    let oid_organizational_unit = [2, 5, 4, 11]
    let oid_common_name = [2, 5, 4, 3]
    let tests: [struct { seq: pkix::RDNSequence, want: string }] = [struct { seq: pkix::RDNSequence, want: string } { seq: [[pkix::AttributeTypeAndValue { type: oid_country, value: "US" }], [pkix::AttributeTypeAndValue { type: oid_organization, value: "Widget Inc." }], [pkix::AttributeTypeAndValue { type: oid_organizational_unit, value: "Sales" }, pkix::AttributeTypeAndValue { type: oid_common_name, value: "J. Smith" }]], want: "OU=Sales+CN=J. Smith,O=Widget Inc.,C=US" }]
    for (i, test) in tests {
        {
            let got = test.seq.string()
            if got != test.want {
                t.common.errorf("#%d: String() = \n%s\n, want \n%s", i, got, test.want)
            }
        }
    }
}

const CRITICAL_NAME_CONSTRAINT_WITH_UNKNOWN_TYPE_PEM = "\n-----BEGIN CERTIFICATE-----\nMIIC/TCCAeWgAwIBAgICEjQwDQYJKoZIhvcNAQELBQAwKDEmMCQGA1UEAxMdRW1w\ndHkgbmFtZSBjb25zdHJhaW50cyBpc3N1ZXIwHhcNMTMwMjAxMDAwMDAwWhcNMjAw\nNTMwMTA0ODM4WjAhMR8wHQYDVQQDExZFbXB0eSBuYW1lIGNvbnN0cmFpbnRzMIIB\nIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAwriElUIt3LCqmJObs+yDoWPD\nF5IqgWk6moIobYjPfextZiYU6I3EfvAwoNxPDkN2WowcocUZMJbEeEq5ebBksFnx\nf12gBxlIViIYwZAzu7aFvhDMyPKQI3C8CG0ZSC9ABZ1E3umdA3CEueNOmP/TChNq\nCl23+BG1Qb/PJkpAO+GfpWSVhTcV53Mf/cKvFHcjGNrxzdSoq9fyW7a6gfcGEQY0\nLVkmwFWUfJ0wT8kaeLr0E0tozkIfo01KNWNzv6NcYP80QOBRDlApWu9ODmEVJHPD\nblx4jzTQ3JLa+4DvBNOjVUOp+mgRmjiW0rLdrxwOxIqIOwNjweMCp/hgxX/hTQID\nAQABozgwNjA0BgNVHR4BAf8EKjAooCQwIokgIACrzQAAAAAAAAAAAAAAAP////8A\nAAAAAAAAAAAAAAChADANBgkqhkiG9w0BAQsFAAOCAQEAWG+/zUMHQhP8uNCtgSHy\nim/vh7wminwAvWgMKxlkLBFns6nZeQqsOV1lABY7U0Zuoqa1Z5nb6L+iJa4ElREJ\nOi/erLc9uLwBdDCAR0hUTKD7a6i4ooS39DTle87cUnj0MW1CUa6Hv5SsvpYW+1Xl\neYJk/axQOOTcy4Es53dvnZsjXH0EA/QHnn7UV+JmlE3rtVxcYp6MLYPmRhTioROA\n/drghicRkiu9hxdPyxkYS16M5g3Zj30jdm+k/6C6PeNtN9YmOOganCOSyFYfGhqO\nANYzpmuV+oIedAsPpIbfIzN8njYUs1zio+1IoI4o8ddM9sCbtPU8o+WoY6IsCKXV\n/g==\n-----END CERTIFICATE-----"

export function test_critical_name_constraint_with_unknown_type(mutable t: &testing::T) {
    let (block, _) = pem::decode(CRITICAL_NAME_CONSTRAINT_WITH_UNKNOWN_TYPE_PEM as [byte])
    let (cert, err) = parse_certificate(block.bytes)
    if err != nil {
        t.common.fatalf("unexpected parsing failure: %s", err)
    }
    {
        let l = cert.unhandled_critical_extensions.length()
        if l != 1 {
            t.common.fatalf("expected one unhandled critical extension, but found %d", l)
        }
    }
}

const BAD_IP_MASK_PEM = "\n-----BEGIN CERTIFICATE-----\nMIICzzCCAbegAwIBAgICEjQwDQYJKoZIhvcNAQELBQAwHTEbMBkGA1UEAxMSQmFk\nIElQIG1hc2sgaXNzdWVyMB4XDTEzMDIwMTAwMDAwMFoXDTIwMDUzMDEwNDgzOFow\nFjEUMBIGA1UEAxMLQmFkIElQIG1hc2swggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAw\nggEKAoIBAQDCuISVQi3csKqYk5uz7IOhY8MXkiqBaTqagihtiM997G1mJhTojcR+\n8DCg3E8OQ3ZajByhxRkwlsR4Srl5sGSwWfF/XaAHGUhWIhjBkDO7toW+EMzI8pAj\ncLwIbRlIL0AFnUTe6Z0DcIS5406Y/9MKE2oKXbf4EbVBv88mSkA74Z+lZJWFNxXn\ncx/9wq8UdyMY2vHN1Kir1/JbtrqB9wYRBjQtWSbAVZR8nTBPyRp4uvQTS2jOQh+j\nTUo1Y3O/o1xg/zRA4FEOUCla704OYRUkc8NuXHiPNNDcktr7gO8E06NVQ6n6aBGa\nOJbSst2vHA7Eiog7A2PB4wKn+GDFf+FNAgMBAAGjIDAeMBwGA1UdHgEB/wQSMBCg\nDDAKhwgBAgME//8BAKEAMA0GCSqGSIb3DQEBCwUAA4IBAQBYb7/NQwdCE/y40K2B\nIfKKb++HvCaKfAC9aAwrGWQsEWezqdl5Cqw5XWUAFjtTRm6iprVnmdvov6IlrgSV\nEQk6L96stz24vAF0MIBHSFRMoPtrqLiihLf0NOV7ztxSePQxbUJRroe/lKy+lhb7\nVeV5gmT9rFA45NzLgSznd2+dmyNcfQQD9AeeftRX4maUTeu1XFxinowtg+ZGFOKh\nE4D92uCGJxGSK72HF0/LGRhLXozmDdmPfSN2b6T/oLo942031iY46BqcI5LIVh8a\nGo4A1jOma5X6gh50Cw+kht8jM3yeNhSzXOKj7Uigjijx10z2wJu09Tyj5ahjoiwI\npdX+\n-----END CERTIFICATE-----"

export function test_bad_ip_mask(mutable t: &testing::T) {
    let (block, _) = pem::decode(BAD_IP_MASK_PEM as [byte])
    let (_, err) = parse_certificate(block.bytes)
    if err == nil {
        t.common.fatalf("unexpected success")
    }
    const EXPECTED = "contained invalid mask"
    if not strings::contains(err.error(), EXPECTED) {
        t.common.fatalf("expected %q in error but got: %s", EXPECTED, err)
    }
}

const ADDITIONAL_GENERAL_SUBTREE_PEM = "\n-----BEGIN CERTIFICATE-----\nMIIG4TCCBMmgAwIBAgIRALss+4rLw2Ia7tFFhxE8g5cwDQYJKoZIhvcNAQELBQAw\nbjELMAkGA1UEBhMCTkwxIDAeBgNVBAoMF01pbmlzdGVyaWUgdmFuIERlZmVuc2ll\nMT0wOwYDVQQDDDRNaW5pc3RlcmllIHZhbiBEZWZlbnNpZSBDZXJ0aWZpY2F0aWUg\nQXV0b3JpdGVpdCAtIEcyMB4XDTEzMDMwNjEyMDM0OVoXDTEzMTEzMDEyMDM1MFow\nbDELMAkGA1UEBhMCVVMxFjAUBgNVBAoTDUNlcnRpUGF0aCBMTEMxIjAgBgNVBAsT\nGUNlcnRpZmljYXRpb24gQXV0aG9yaXRpZXMxITAfBgNVBAMTGENlcnRpUGF0aCBC\ncmlkZ2UgQ0EgLSBHMjCCASIwDQYJKoZIhvcNAQEBBQADggEPADCCAQoCggEBANLW\n4kXiRqvwBhJfN9uz12FA+P2D34MPxOt7TGXljm2plJ2CLzvaH8/ymsMdSWdJBS1M\n8FmwvNL1w3A6ZuzksJjPikAu8kY3dcp3mrkk9eCPORDAwGtfsXwZysLiuEaDWpbD\ndHOaHnI6qWU0N6OI+hNX58EjDpIGC1WQdho1tHOTPc5Hf5/hOpM/29v/wr7kySjs\nZ+7nsvkm5rNhuJNzPsLsgzVaJ5/BVyOplZy24FKM8Y43MjR4osZm+a2e0zniqw6/\nrvcjcGYabYaznZfQG1GXoyf2Vea+CCgpgUhlVafgkwEs8izl8rIpvBzXiFAgFQuG\nItuoy92PJbDs430fA/cCAwEAAaOCAnowggJ2MEUGCCsGAQUFBwEBBDkwNzA1Bggr\nBgEFBQcwAoYpaHR0cDovL2NlcnRzLmNhLm1pbmRlZi5ubC9taW5kZWYtY2EtMi5w\nN2MwHwYDVR0jBBgwFoAUzln9WSPz2M64Rl2HYf2/KD8StmQwDwYDVR0TAQH/BAUw\nAwEB/zCB6QYDVR0gBIHhMIHeMEgGCmCEEAGHawECBQEwOjA4BggrBgEFBQcCARYs\naHR0cDovL2Nwcy5kcC5jYS5taW5kZWYubmwvbWluZGVmLWNhLWRwLWNwcy8wSAYK\nYIQQAYdrAQIFAjA6MDgGCCsGAQUFBwIBFixodHRwOi8vY3BzLmRwLmNhLm1pbmRl\nZi5ubC9taW5kZWYtY2EtZHAtY3BzLzBIBgpghBABh2sBAgUDMDowOAYIKwYBBQUH\nAgEWLGh0dHA6Ly9jcHMuZHAuY2EubWluZGVmLm5sL21pbmRlZi1jYS1kcC1jcHMv\nMDkGA1UdHwQyMDAwLqAsoCqGKGh0dHA6Ly9jcmxzLmNhLm1pbmRlZi5ubC9taW5k\nZWYtY2EtMi5jcmwwDgYDVR0PAQH/BAQDAgEGMEYGA1UdHgEB/wQ8MDqhODA2pDEw\nLzELMAkGA1UEBhMCTkwxIDAeBgNVBAoTF01pbmlzdGVyaWUgdmFuIERlZmVuc2ll\ngQFjMF0GA1UdIQRWMFQwGgYKYIQQAYdrAQIFAQYMKwYBBAGBu1MBAQECMBoGCmCE\nEAGHawECBQIGDCsGAQQBgbtTAQEBAjAaBgpghBABh2sBAgUDBgwrBgEEAYG7UwEB\nAQIwHQYDVR0OBBYEFNDCjBM3M3ZKkag84ei3/aKc0d0UMA0GCSqGSIb3DQEBCwUA\nA4ICAQAQXFn9jF90/DNFf15JhoGtta/0dNInb14PMu3PAjcdrXYCDPpQZOArTUng\n5YT1WuzfmjnXiTsziT3my0r9Mxvz/btKK/lnVOMW4c2q/8sIsIPnnW5ZaRGrsANB\ndNDZkzMYmeG2Pfgvd0AQSOrpE/TVgWfu/+MMRWwX9y6VbooBR7BLv7zMuVH0WqLn\n6OMFth7fqsThlfMSzkE/RDSaU6n3wXAWT1SIqBITtccRjSUQUFm/q3xrb2cwcZA6\n8vdS4hzNd+ttS905ay31Ks4/1Wrm1bH5RhEfRSH0VSXnc0b+z+RyBbmiwtVZqzxE\nu3UQg/rAmtLDclLFEzjp8YDTIRYSLwstDbEXO/0ArdGrQm79HQ8i/3ZbP2357myW\ni15qd6gMJIgGHS4b8Hc7R1K8LQ9Gm1aLKBEWVNGZlPK/cpXThpVmoEyslN2DHCrc\nfbMbjNZpXlTMa+/b9z7Fa4X8dY8u/ELzZuJXJv5Rmqtg29eopFFYDCl0Nkh1XAjo\nQejEoHHUvYV8TThHZr6Z6Ib8CECgTehU4QvepkgDXNoNrKRZBG0JhLjkwxh2whZq\nnvWBfALC2VuNOM6C0rDY+HmhMlVt0XeqnybD9MuQALMit7Z00Cw2CIjNsBI9xBqD\nxKK9CjUb7gzRUWSpB9jGHsvpEMHOzIFhufvH2Bz1XJw+Cl7khw==\n-----END CERTIFICATE-----"

export function test_addition_fields_in_general_subtree(mutable t: &testing::T) {
    let (block, _) = pem::decode(ADDITIONAL_GENERAL_SUBTREE_PEM as [byte])
    {
        let (_, err) = parse_certificate(block.bytes)
        if err != nil {
            t.common.fatalf("failed to parse certificate: %s", err)
        }
    }
}

export function test_empty_serial_number(mutable t: &testing::T) {
    let mutable template = Certificate { dns_names: ["example.com"] }
    for _ in 0..<100 {
        let (der_bytes, mutable err) = create_certificate(rand::reader, &template, &template, &test_private_key.public_key, test_private_key)
        if err != nil {
            t.common.fatalf("failed to create certificate: %s", err)
        }
        let mutable cert: &Certificate = nil
        (cert, err) = parse_certificate(der_bytes)
        if err != nil {
            t.common.fatalf("failed to parse certificate: %s", err)
        }
        {
            let sign = cert.serial_number.sign()
            if sign != 1 {
                t.common.fatalf("generated a non positive serial, sign: %d", sign)
            }
        }
        let mutable b: [byte] = nil
        (b, err) = asn1::marshal(cert.serial_number)
        if err != nil {
            t.common.fatalf("failed to marshal generated serial number: %s", err)
        }
        {
            let l = b.length() - 2
            if l > 20 {
                t.common.fatalf("generated serial number larger than 20 octets when encoded: %d", l)
            }
        }
    }
}

export function test_empty_subject(mutable t: &testing::T) {
    let mutable template = Certificate { serial_number: big::new_int(1), dns_names: ["example.com"] }
    let (der_bytes, mutable err) = create_certificate(rand::reader, &template, &template, &test_private_key.public_key, test_private_key)
    if err != nil {
        t.common.fatalf("failed to create certificate: %s", err)
    }
    let mutable cert: &Certificate = nil
    (cert, err) = parse_certificate(der_bytes)
    if err != nil {
        t.common.fatalf("failed to parse certificate: %s", err)
    }
    for ext in cert.extensions {
        if ext.id.equal(oid_extension_subject_alt_name) {
            if not ext.critical {
                t.common.fatal("SAN extension is not critical")
            }
            return
        }
    }
    t.common.fatal("SAN extension is missing")
}

// MULTIPLE_UR_LS_IN_CRLDPPEM contains two URLs in a single CRL DistributionPoint
// structure. It is taken from https://crt.sh/?id=12721534.
const MULTIPLE_UR_LS_IN_CRLDPPEM = "\n-----BEGIN CERTIFICATE-----\nMIIF4TCCBMmgAwIBAgIQc+6uFePfrahUGpXs8lhiTzANBgkqhkiG9w0BAQsFADCB\n8zELMAkGA1UEBhMCRVMxOzA5BgNVBAoTMkFnZW5jaWEgQ2F0YWxhbmEgZGUgQ2Vy\ndGlmaWNhY2lvIChOSUYgUS0wODAxMTc2LUkpMSgwJgYDVQQLEx9TZXJ2ZWlzIFB1\nYmxpY3MgZGUgQ2VydGlmaWNhY2lvMTUwMwYDVQQLEyxWZWdldSBodHRwczovL3d3\ndy5jYXRjZXJ0Lm5ldC92ZXJhcnJlbCAoYykwMzE1MDMGA1UECxMsSmVyYXJxdWlh\nIEVudGl0YXRzIGRlIENlcnRpZmljYWNpbyBDYXRhbGFuZXMxDzANBgNVBAMTBkVD\nLUFDQzAeFw0xNDA5MTgwODIxMDBaFw0zMDA5MTgwODIxMDBaMIGGMQswCQYDVQQG\nEwJFUzEzMDEGA1UECgwqQ09OU09SQ0kgQURNSU5JU1RSQUNJTyBPQkVSVEEgREUg\nQ0FUQUxVTllBMSowKAYDVQQLDCFTZXJ2ZWlzIFDDumJsaWNzIGRlIENlcnRpZmlj\nYWNpw7MxFjAUBgNVBAMMDUVDLUNpdXRhZGFuaWEwggEiMA0GCSqGSIb3DQEBAQUA\nA4IBDwAwggEKAoIBAQDFkHPRZPZlXTWZ5psJhbS/Gx+bxcTpGrlVQHHtIkgGz77y\nTA7UZUFb2EQMncfbOhR0OkvQQn1aMvhObFJSR6nI+caf2D+h/m/InMl1MyH3S0Ak\nYGZZsthnyC6KxqK2A/NApncrOreh70ULkQs45aOKsi1kR1W0zE+iFN+/P19P7AkL\nRl3bXBCVd8w+DLhcwRrkf1FCDw6cEqaFm3cGgf5cbBDMaVYAweWTxwBZAq2RbQAW\njE7mledcYghcZa4U6bUmCBPuLOnO8KMFAvH+aRzaf3ws5/ZoOVmryyLLJVZ54peZ\nOwnP9EL4OuWzmXCjBifXR2IAblxs5JYj57tls45nAgMBAAGjggHaMIIB1jASBgNV\nHRMBAf8ECDAGAQH/AgEAMA4GA1UdDwEB/wQEAwIBBjAdBgNVHQ4EFgQUC2hZPofI\noxUa4ECCIl+fHbLFNxUwHwYDVR0jBBgwFoAUoMOLRKo3pUW/l4Ba0fF4opvpXY0w\ngdYGA1UdIASBzjCByzCByAYEVR0gADCBvzAxBggrBgEFBQcCARYlaHR0cHM6Ly93\nd3cuYW9jLmNhdC9DQVRDZXJ0L1JlZ3VsYWNpbzCBiQYIKwYBBQUHAgIwfQx7QXF1\nZXN0IGNlcnRpZmljYXQgw6lzIGVtw6hzIMO6bmljYSBpIGV4Y2x1c2l2YW1lbnQg\nYSBFbnRpdGF0cyBkZSBDZXJ0aWZpY2FjacOzLiBWZWdldSBodHRwczovL3d3dy5h\nb2MuY2F0L0NBVENlcnQvUmVndWxhY2lvMDMGCCsGAQUFBwEBBCcwJTAjBggrBgEF\nBQcwAYYXaHR0cDovL29jc3AuY2F0Y2VydC5jYXQwYgYDVR0fBFswWTBXoFWgU4Yn\naHR0cDovL2Vwc2NkLmNhdGNlcnQubmV0L2NybC9lYy1hY2MuY3JshihodHRwOi8v\nZXBzY2QyLmNhdGNlcnQubmV0L2NybC9lYy1hY2MuY3JsMA0GCSqGSIb3DQEBCwUA\nA4IBAQChqFTjlAH5PyIhLjLgEs68CyNNC1+vDuZXRhy22TI83JcvGmQrZosPvVIL\nPsUXx+C06Pfqmh48Q9S89X9K8w1SdJxP/rZeGEoRiKpwvQzM4ArD9QxyC8jirxex\n3Umg9Ai/sXQ+1lBf6xw4HfUUr1WIp7pNHj0ZWLo106urqktcdeAFWme+/klis5fu\nlabCSVPuT/QpwakPrtqOhRms8vgpKiXa/eLtL9ZiA28X/Mker0zlAeTA7Z7uAnp6\noPJTlZu1Gg1ZDJueTWWsLlO+P+Wzm3MRRIbcgdRzm4mdO7ubu26SzX/aQXDhuih+\neVxXDTCfs7GUlxnjOp5j559X/N0A\n-----END CERTIFICATE-----\n"

export function test_multiple_ur_ls_in_crldp(mutable t: &testing::T) {
    let (block, _) = pem::decode(MULTIPLE_UR_LS_IN_CRLDPPEM as [byte])
    let (cert, err) = parse_certificate(block.bytes)
    if err != nil {
        t.common.fatalf("failed to parse certificate: %s", err)
    }
    let want = ["http://epscd.catcert.net/crl/ec-acc.crl", "http://epscd2.catcert.net/crl/ec-acc.crl"]
    {
        let got = cert.crl_distribution_points
        if not slices::equal(got, want) {
            t.common.errorf("CRL distribution points = %#v, want #%v", got, want)
        }
    }
}

const HEX_PKCS1_TEST_PKCS8_KEY = "30820278020100300d06092a864886f70d0101010500048202623082025e02010002818100cfb1b5bf9685ffa97b4f99df4ff122b70e59ac9b992f3bc2b3dde17d53c1a34928719b02e8fd17839499bfbd515bd6ef99c7a1c47a239718fe36bfd824c0d96060084b5f67f0273443007a24dfaf5634f7772c9346e10eb294c2306671a5a5e719ae24b4de467291bc571014b0e02dec04534d66a9bb171d644b66b091780e8d020301000102818100b595778383c4afdbab95d2bfed12b3f93bb0a73a7ad952f44d7185fd9ec6c34de8f03a48770f2009c8580bcd275e9632714e9a5e3f32f29dc55474b2329ff0ebc08b3ffcb35bc96e6516b483df80a4a59cceb71918cbabf91564e64a39d7e35dce21cb3031824fdbc845dba6458852ec16af5dddf51a8397a8797ae0337b1439024100ea0eb1b914158c70db39031dd8904d6f18f408c85fbbc592d7d20dee7986969efbda081fdf8bc40e1b1336d6b638110c836bfdc3f314560d2e49cd4fbde1e20b024100e32a4e793b574c9c4a94c8803db5152141e72d03de64e54ef2c8ed104988ca780cd11397bc359630d01b97ebd87067c5451ba777cf045ca23f5912f1031308c702406dfcdbbd5a57c9f85abc4edf9e9e29153507b07ce0a7ef6f52e60dcfebe1b8341babd8b789a837485da6c8d55b29bbb142ace3c24a1f5b54b454d01b51e2ad03024100bd6a2b60dee01e1b3bfcef6a2f09ed027c273cdbbaf6ba55a80f6dcc64e4509ee560f84b4f3e076bd03b11e42fe71a3fdd2dffe7e0902c8584f8cad877cdc945024100aa512fa4ada69881f1d8bb8ad6614f192b83200aef5edf4811313d5ef30a86cbd0a90f7b025c71ea06ec6b34db6306c86b1040670fd8654ad7291d066d06d031"

const HEX_PKCS1_TEST_EC_KEY = "3081a40201010430bdb9839c08ee793d1157886a7a758a3c8b2a17a4df48f17ace57c72c56b4723cf21dcda21d4e1ad57ff034f19fcfd98ea00706052b81040022a16403620004feea808b5ee2429cfcce13c32160e1c960990bd050bb0fdf7222f3decd0a55008e32a6aa3c9062051c4cba92a7a3b178b24567412d43cdd2f882fa5addddd726fe3e208d2c26d733a773a597abb749714df7256ead5105fa6e7b3650de236b50"

let pkcs1_mismatch_key_tests: [struct { hex_key: string, error_contains: string }] = [struct { hex_key: string, error_contains: string } { hex_key: HEX_PKCS1_TEST_PKCS8_KEY, error_contains: "use ParsePKCS8PrivateKey instead" }, struct { hex_key: string, error_contains: string } { hex_key: HEX_PKCS1_TEST_EC_KEY, error_contains: "use ParseECPrivateKey instead" }]

export function test_pkcs1_mismatch_key_format(mutable t: &testing::T) {
    for (i, test) in pkcs1_mismatch_key_tests {
        let (der_bytes, _) = hex::decode_string(test.hex_key)
        let (_, err) = parse_pkcs1_private_key(der_bytes)
        if not strings::contains(err.error(), test.error_contains) {
            t.common.errorf("#%d: expected error containing %q, got %s", i, test.error_contains, err)
        }
    }
}

export function test_create_revocation_list(mutable t: &testing::T) {
    let (ec256_priv, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatalf("Failed to generate ECDSA P256 key: %s", err)
    }
    let mutable ed25519_priv: ed25519::PrivateKey = nil
    (_, ed25519_priv, err) = ed25519::generate_key(rand::reader)
    if err != nil {
        t.common.fatalf("Failed to generate Ed25519 key: %s", err)
    }
    let utf8_ca_str = "MIIEITCCAwmgAwIBAgIUXHXy7NdtDv+ClaHvIvlwCYiI4a4wDQYJKoZIhvcNAQELBQAwgZoxCzAJBgNVBAYTAlVTMRMwEQYDVQQIDApDYWxpZm9ybmlhMRYwFAYDVQQHDA1TYW4gRnJhbmNpc2NvMR8wHQYDVQQKDBZJbnRlcm5ldCBXaWRnZXRzLCBJbmMuMQwwCgYDVQQLDANXV1cxDTALBgNVBAMMBFJvb3QxIDAeBgkqhkiG9w0BCQEWEWFkbWluQGV4YW1wbGUuY29tMB4XDTIyMDcwODE1MzgyMFoXDTIzMDcwODE1MzgyMFowgZoxCzAJBgNVBAYTAlVTMRMwEQYDVQQIDApDYWxpZm9ybmlhMRYwFAYDVQQHDA1TYW4gRnJhbmNpc2NvMR8wHQYDVQQKDBZJbnRlcm5ldCBXaWRnZXRzLCBJbmMuMQwwCgYDVQQLDANXV1cxDTALBgNVBAMMBFJvb3QxIDAeBgkqhkiG9w0BCQEWEWFkbWluQGV4YW1wbGUuY29tMIIBIjANBgkqhkiG9w0BAQEFAAOCAQ8AMIIBCgKCAQEAmXvp0WNjsZzySWT7Ce5zewQNKq8ujeZGphJ44Vdrwut/b6TcC4iYENds5+7/3PYwBllp3K5TRpCcafSxdhJsvA7/zWlHHNRcJhJLNt9qsKWP6ukI2Iw6OmFMg6kJQ8f67RXkT8HR3v0UqE+lWrA0g+oRuj4erLtfOtSpnl4nsE/Rs2qxbELFWAf7F5qMqH4dUyveWKrNT8eI6YQN+wBg0MAjoKRvDJnBhuo+IvvXX8Aq1QWUcBGPK3or/Ehxy5f/gEmSUXyEU1Ht/vATt2op+eRaEEpBdGRvO+DrKjlcQV2XMN18A9LAX6hCzH43sGye87dj7RZ9yj+waOYNaM7kFQIDAQABo10wWzAdBgNVHQ4EFgQUtbSlrW4hGL2kNjviM6wcCRwvOEEwHwYDVR0jBBgwFoAUtbSlrW4hGL2kNjviM6wcCRwvOEEwDAYDVR0TBAUwAwEB/zALBgNVHQ8EBAMCAbYwDQYJKoZIhvcNAQELBQADggEBAAko82YNNI2n/45L3ya21vufP6nZihIOIxgcRPUMX+IDJZk16qsFdcLgH3KAP8uiVLn8sULuCj35HpViR4IcAk2d+DqfG11l8kY+e5P7nYsViRfy0AatF59/sYlWf+3RdmPXfL70x4mE9OqlMdDm0kR2obps8rng83VLDNvj3R5sBnQwdw6LKLGzaE+RiCTmkH0+P6vnbOJ33su9+9al1+HvJUg3UM1Xq5Bw7TE8DQTetMV3c2Q35RQaJB9pQ4blJOnW9hfnt8yQzU6TU1bU4mRctTm1o1f8btPqUpi+/blhi5MUJK0/myj1XD00pmyfp8QAFl1EfqmTMIBMLg633A0="
    let (utf8_ca_bytes, _) = base64::std_encoding.decode_string(utf8_ca_str)
    let (utf8_ca, _) = parse_certificate(utf8_ca_bytes)
    let utf8_key_str = "MIIEvQIBADANBgkqhkiG9w0BAQEFAASCBKcwggSjAgEAAoIBAQCZe+nRY2OxnPJJZPsJ7nN7BA0qry6N5kamEnjhV2vC639vpNwLiJgQ12zn7v/c9jAGWWncrlNGkJxp9LF2Emy8Dv/NaUcc1FwmEks232qwpY/q6QjYjDo6YUyDqQlDx/rtFeRPwdHe/RSoT6VasDSD6hG6Ph6su1861KmeXiewT9GzarFsQsVYB/sXmoyofh1TK95Yqs1Px4jphA37AGDQwCOgpG8MmcGG6j4i+9dfwCrVBZRwEY8reiv8SHHLl/+ASZJRfIRTUe3+8BO3ain55FoQSkF0ZG874OsqOVxBXZcw3XwD0sBfqELMfjewbJ7zt2PtFn3KP7Bo5g1ozuQVAgMBAAECggEAIscjKiD9PAe2Fs9c2tk/LYazfRKI1/pv072nylfGwToffCq8+ZgP7PEDamKLc4QNScME685MbFbkOlYJyBlQriQv7lmGlY/A+Zd3l410XWaGf9IiAP91Sjk13zd0M/micApf23qtlXt/LMwvSadXnvRw4+SjirxCTdBWRt5K2/ZAN550v7bHFk1EZc3UBF6sOoNsjQWh9Ek79UmQYJBPiZDBHO7O2fh2GSIbUutTma+Tb2i1QUZzg+AG3cseF3p1i3uhNrCh+p+01bJSzGTQsRod2xpD1tpWwR3kIftCOmD1XnhpaBQi7PXjEuNbfucaftnoYj2ShDdmgD5RkkbTAQKBgQC8Ghu5MQ/yIeqXg9IpcSxuWtUEAEfK33/cC/IvuntgbNEnWQm5Lif4D6a9zjkxiCS+9HhrUu5U2EV8NxOyaqmtub3Np1Z5mPuI9oiZ119bjUJd4X+jKOTaePWvOv/rL/pTHYqzXohVMrXy+DaTIq4lOcv3n72SuhuTcKU95rhKtQKBgQDQ4t+HsRZd5fJzoCgRQhlNK3EbXQDv2zXqMW3GfpF7GaDP18I530inRURSJa++rvi7/MCFg/TXVS3QC4HXtbzTYTqhE+VHzSr+/OcsqpLE8b0jKBDv/SBkz811PUJDs3LsX31DT3K0zUpMpNSd/5SYTyJKef9L6mxmwlC1S2Yv4QKBgQC57SiYDdnQIRwrtZ2nXvlm/xttAAX2jqJoU9qIuNA4yHaYaRcGVowlUvsiw9OelQ6VPTpGA0wWy0src5lhkrKzSFRHEe+U89U1VVJCljLoYKFIAJvUH5jOJh/am/vYca0COMIfeAJUDHLyfcwb9XyiyRVGZzvP62tUelSq8gIZvQKBgCAHeaDzzWsudCO4ngwvZ3PGwnwgoaElqrmzRJLYG3SVtGvKOJTpINnNLDGwZ6dEaw1gLyEJ38QY4oJxEULDMiXzVasXQuPkmMAqhUP7D7A1JPw8C4TQ+mOa3XUppHx/CpMl/S4SA5OnmsnvyE5Fv0IveCGVXUkFtAN5rihuXEfhAoGANUkuGU3A0Upk2mzv0JTGP4H95JFG93cqnyPNrYs30M6RkZNgTW27yyr+Nhs4/cMdrg1AYTB0+6ItQWSDmYLs7JEbBE/8L8fdD1irIcygjIHE9nJh96TgZCt61kVGLE8758lOdmoB2rZOpGwi16QIhdQb+IyozYqfX+lQUojL/W0="
    let (utf8_key_bytes, _) = base64::std_encoding.decode_string(utf8_key_str)
    let (utf8_key_raw, _) = parse_pkcs8_private_key(utf8_key_bytes)
    let utf8_key = assert_as<crypto::Signer>(utf8_key_raw)
    struct Test {
        name: string,
        key: crypto::Signer,
        issuer: &Certificate,
        template: &RevocationList,
        expected_error: string,
    }
    let mutable tests: [Test] = [Test {
        name: "nil template",
        key: ec256_priv,
        issuer: nil,
        template: nil,
        expected_error: "x509: template can not be nil",
    }, Test {
        name: "nil issuer",
        key: ec256_priv,
        issuer: nil,
        template: &RevocationList {},
        expected_error: "x509: issuer can not be nil",
    }, Test {
        name: "issuer doesn't have crlSign key usage bit set",
        key: ec256_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CERT_SIGN },
        template: &RevocationList {},
        expected_error: "x509: issuer must have the crlSign key usage bit set",
    }, Test {
        name: "issuer missing SubjectKeyId",
        key: ec256_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN },
        template: &RevocationList {},
        expected_error: "x509: issuer certificate doesn't contain a subject key identifier",
    }, Test {
        name: "nextUpdate before thisUpdate",
        key: ec256_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "testing" }, subject_key_id: [1, 2, 3] },
        template: &RevocationList { this_update: time::Time {}.add(time::HOUR), next_update: time::Time {} },
        expected_error: "x509: template.ThisUpdate is after template.NextUpdate",
    }, Test {
        name: "nil Number",
        key: ec256_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "testing" }, subject_key_id: [1, 2, 3] },
        template: &RevocationList { this_update: time::Time {}.add(time::HOUR * 24), next_update: time::Time {}.add(time::HOUR * 48) },
        expected_error: "x509: template contains nil Number field",
    }, Test {
        name: "long Number",
        key: ec256_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "testing" }, subject_key_id: [1, 2, 3] },
        template: &RevocationList { this_update: time::Time {}.add(time::HOUR * 24), next_update: time::Time {}.add(time::HOUR * 48), number: big::new_int(0).set_bytes([1].extend(([byte])::with_length(20))) },
        expected_error: "x509: CRL number exceeds 20 octets",
    }, Test {
        name: "long Number (20 bytes, MSB set)",
        key: ec256_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "testing" }, subject_key_id: [1, 2, 3] },
        template: &RevocationList { this_update: time::Time {}.add(time::HOUR * 24), next_update: time::Time {}.add(time::HOUR * 48), number: big::new_int(0).set_bytes([255].extend(([byte])::with_length(19))) },
        expected_error: "x509: CRL number exceeds 20 octets",
    }, Test {
        name: "invalid signature algorithm",
        key: ec256_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "testing" }, subject_key_id: [1, 2, 3] },
        template: &RevocationList {
            signature_algorithm: SHA256_WITH_RSA,
            revoked_certificates: [pkix::RevokedCertificate { serial_number: big::new_int(2), revocation_time: time::Time {}.add(time::HOUR) }],
            number: big::new_int(5),
            this_update: time::Time {}.add(time::HOUR * 24),
            next_update: time::Time {}.add(time::HOUR * 48),
        },
        expected_error: "x509: requested SignatureAlgorithm does not match private key type",
    }, Test {
        name: "valid",
        key: ec256_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "testing" }, subject_key_id: [1, 2, 3] },
        template: &RevocationList {
            revoked_certificate_entries: [RevocationListEntry { serial_number: big::new_int(2), revocation_time: time::Time {}.add(time::HOUR) }],
            number: big::new_int(5),
            this_update: time::Time {}.add(time::HOUR * 24),
            next_update: time::Time {}.add(time::HOUR * 48),
        },
    }, Test {
        name: "valid, reason code",
        key: ec256_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "testing" }, subject_key_id: [1, 2, 3] },
        template: &RevocationList {
            revoked_certificate_entries: [RevocationListEntry { serial_number: big::new_int(2), revocation_time: time::Time {}.add(time::HOUR), reason_code: 1 }],
            number: big::new_int(5),
            this_update: time::Time {}.add(time::HOUR * 24),
            next_update: time::Time {}.add(time::HOUR * 48),
        },
    }, Test {
        name: "valid, extra entry extension",
        key: ec256_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "testing" }, subject_key_id: [1, 2, 3] },
        template: &RevocationList {
            revoked_certificate_entries: [RevocationListEntry { serial_number: big::new_int(2), revocation_time: time::Time {}.add(time::HOUR), extra_extensions: [pkix::Extension { id: [2, 5, 29, 99], value: [5, 0] }] }],
            number: big::new_int(5),
            this_update: time::Time {}.add(time::HOUR * 24),
            next_update: time::Time {}.add(time::HOUR * 48),
        },
    }, Test {
        name: "valid, Ed25519 key",
        key: ed25519_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "testing" }, subject_key_id: [1, 2, 3] },
        template: &RevocationList {
            revoked_certificate_entries: [RevocationListEntry { serial_number: big::new_int(2), revocation_time: time::Time {}.add(time::HOUR) }],
            number: big::new_int(5),
            this_update: time::Time {}.add(time::HOUR * 24),
            next_update: time::Time {}.add(time::HOUR * 48),
        },
    }, Test {
        name: "valid, non-default signature algorithm",
        key: ec256_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "testing" }, subject_key_id: [1, 2, 3] },
        template: &RevocationList {
            signature_algorithm: ECDSA_WITH_SHA512,
            revoked_certificate_entries: [RevocationListEntry { serial_number: big::new_int(2), revocation_time: time::Time {}.add(time::HOUR) }],
            number: big::new_int(5),
            this_update: time::Time {}.add(time::HOUR * 24),
            next_update: time::Time {}.add(time::HOUR * 48),
        },
    }, Test {
        name: "valid, extra extension",
        key: ec256_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "testing" }, subject_key_id: [1, 2, 3] },
        template: &RevocationList {
            revoked_certificate_entries: [RevocationListEntry { serial_number: big::new_int(2), revocation_time: time::Time {}.add(time::HOUR) }],
            number: big::new_int(5),
            this_update: time::Time {}.add(time::HOUR * 24),
            next_update: time::Time {}.add(time::HOUR * 48),
            extra_extensions: [pkix::Extension { id: [2, 5, 29, 99], value: [5, 0] }],
        },
    }, Test {
        name: "valid, deprecated entries with extension",
        key: ec256_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "testing" }, subject_key_id: [1, 2, 3] },
        template: &RevocationList {
            revoked_certificates: [pkix::RevokedCertificate { serial_number: big::new_int(2), revocation_time: time::Time {}.add(time::HOUR), extensions: [pkix::Extension { id: [2, 5, 29, 99], value: [5, 0] }] }],
            number: big::new_int(5),
            this_update: time::Time {}.add(time::HOUR * 24),
            next_update: time::Time {}.add(time::HOUR * 48),
        },
    }, Test {
        name: "valid, empty list",
        key: ec256_priv,
        issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "testing" }, subject_key_id: [1, 2, 3] },
        template: &RevocationList { number: big::new_int(5), this_update: time::Time {}.add(time::HOUR * 24), next_update: time::Time {}.add(time::HOUR * 48) },
    }, Test {
        name: "valid CA with utf8 Subject fields including Email, empty list",
        key: utf8_key,
        issuer: utf8_ca,
        template: &RevocationList { number: big::new_int(5), this_update: time::Time {}.add(time::HOUR * 24), next_update: time::Time {}.add(time::HOUR * 48) },
    }]
    if fips140::version() != "v1.0.0" {
        let (mldsa_priv, err) = mldsa::generate_key(mldsa::mldsa44())
        if err != nil {
            t.common.fatalf("Failed to generate ML-DSA-44 key: %s", err)
        }
        tests = tests.appending(Test {
            name: "valid, ML-DSA-44 key",
            key: mldsa_priv,
            issuer: &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "testing" }, subject_key_id: [1, 2, 3] },
            template: &RevocationList {
                revoked_certificate_entries: [RevocationListEntry { serial_number: big::new_int(2), revocation_time: time::Time {}.add(time::HOUR) }],
                number: big::new_int(5),
                this_update: time::Time {}.add(time::HOUR * 24),
                next_update: time::Time {}.add(time::HOUR * 48),
            },
        })
    }
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (crl, mutable err) = create_revocation_list(rand::reader, tc.template, tc.issuer, tc.key)
            if err != nil and tc.expected_error == "" {
                t.common.fatalf("CreateRevocationList failed unexpectedly: %s", err)
            } else if err != nil and tc.expected_error != err.error() {
                t.common.fatalf("CreateRevocationList failed unexpectedly, wanted: %s, got: %s", tc.expected_error, err)
            } else if err == nil and tc.expected_error != "" {
                t.common.fatalf("CreateRevocationList didn't fail, expected: %s", tc.expected_error)
            }
            if tc.expected_error != "" {
                return
            }
            let mutable parsed_crl: &RevocationList = nil
            (parsed_crl, err) = parse_revocation_list(crl)
            if err != nil {
                t.common.fatalf("Failed to parse generated CRL: %s", err)
            }
            if tc.template.signature_algorithm != UNKNOWN_SIGNATURE_ALGORITHM and parsed_crl.signature_algorithm != tc.template.signature_algorithm {
                t.common.fatalf("SignatureAlgorithm mismatch: got %v; want %v.", parsed_crl.signature_algorithm, tc.template.signature_algorithm)
            }
            if tc.template.revoked_certificates.length() > 0 {
                if not reflect::deep_equal(parsed_crl.revoked_certificates, tc.template.revoked_certificates) {
                    t.common.fatalf("RevokedCertificates mismatch: got %v; want %v.", parsed_crl.revoked_certificates, tc.template.revoked_certificates)
                }
            } else {
                if parsed_crl.revoked_certificate_entries.length() != tc.template.revoked_certificate_entries.length() {
                    t.common.fatalf("RevokedCertificateEntries length mismatch: got %d; want %d.", parsed_crl.revoked_certificate_entries.length(), tc.template.revoked_certificate_entries.length())
                }
                for (i, rce) in parsed_crl.revoked_certificate_entries {
                    let expected = tc.template.revoked_certificate_entries[i]
                    if rce.serial_number.cmp(expected.serial_number) != 0 {
                        t.common.fatalf("RevocationListEntry serial mismatch: got %d; want %d.", rce.serial_number, expected.serial_number)
                    }
                    if not rce.revocation_time.equal(expected.revocation_time) {
                        t.common.fatalf("RevocationListEntry revocation time mismatch: got %v; want %v.", rce.revocation_time, expected.revocation_time)
                    }
                    if rce.reason_code != expected.reason_code {
                        t.common.fatalf("RevocationListEntry reason code mismatch: got %d; want %d.", rce.reason_code, expected.reason_code)
                    }
                }
            }
            if parsed_crl.extensions.length() != 2 + tc.template.extra_extensions.length() {
                t.common.fatalf("Generated CRL has wrong number of extensions, wanted: %d, got: %d", 2 + tc.template.extra_extensions.length(), parsed_crl.extensions.length())
            }
            let mutable expected_aki: [byte] = nil
            (expected_aki, err) = asn1::marshal(AuthKeyId { id: tc.issuer.subject_key_id })
            if err != nil {
                t.common.fatalf("asn1.Marshal failed: %s", err)
            }
            let aki_ext = pkix::Extension { id: oid_extension_authority_key_id, value: expected_aki }
            if not reflect::deep_equal(parsed_crl.extensions[0], aki_ext) {
                t.common.fatalf("Unexpected first extension: got %v, want %v", parsed_crl.extensions[0], aki_ext)
            }
            let mutable expected_num: [byte] = nil
            (expected_num, err) = asn1::marshal(tc.template.number)
            if err != nil {
                t.common.fatalf("asn1.Marshal failed: %s", err)
            }
            let crl_ext = pkix::Extension { id: oid_extension_crl_number, value: expected_num }
            if not reflect::deep_equal(parsed_crl.extensions[1], crl_ext) {
                t.common.fatalf("Unexpected second extension: got %v, want %v", parsed_crl.extensions[1], crl_ext)
            }
            if tc.issuer.raw_subject.length() > 0 {
                let (issuer_subj, err) = subject_bytes(tc.issuer)
                if err != nil {
                    t.common.fatalf("failed to get issuer subject: %s", err)
                }
                if not bytes::equal(issuer_subj, parsed_crl.raw_issuer) {
                    t.common.fatalf("Unexpected issuer subject; wanted: %v, got: %v", hex::encode_to_string(issuer_subj), hex::encode_to_string(parsed_crl.raw_issuer))
                }
            } else {
                let mutable issuer_rdn = tc.issuer.subject.to_rdn_sequence()
                let mutable ca_issuer = pkix::Name {}
                ca_issuer.fill_from_rdn_sequence(&issuer_rdn)
                if not reflect::deep_equal(ca_issuer, parsed_crl.issuer) {
                    t.common.fatalf("Expected issuer.Subject, parsedCRL.Issuer to be the same; wanted: %#v, got: %#v", ca_issuer, parsed_crl.issuer)
                }
            }
            if parsed_crl.extensions[2..].length() == 0 and tc.template.extra_extensions.length() == 0 {
                return
            }
            if not reflect::deep_equal(parsed_crl.extensions[2..], tc.template.extra_extensions) {
                t.common.fatalf("Extensions mismatch: got %v; want %v.", parsed_crl.extensions[2..], tc.template.extra_extensions)
            }
            if tc.template.number != nil and parsed_crl.number == nil {
                t.common.fatalf("Generated CRL missing Number: got nil, want %s", tc.template.number.string())
            }
            if tc.template.number != nil and tc.template.number.cmp(parsed_crl.number) != 0 {
                t.common.fatalf("Generated CRL has wrong Number: got %s, want %s", parsed_crl.number.string(), tc.template.number.string())
            }
            if not bytes::equal(parsed_crl.authority_key_id, tc.issuer.subject_key_id) {
                t.common.fatalf("Generated CRL has wrong AuthorityKeyId: got %x, want %x", parsed_crl.authority_key_id, tc.issuer.subject_key_id)
            }
        })
    }
}

export function test_rsapsa_parameters(mutable t: &testing::T) {
    let generate_params = function(hash_func: crypto::Hash) -> [byte] {
        let mutable hash_oid: asn1::ObjectIdentifier = nil
        when hash_func is {
            crypto::SHA256 => {
                hash_oid = oid_sha256
            }
            crypto::SHA384 => {
                hash_oid = oid_sha384
            }
            crypto::SHA512 => {
                hash_oid = oid_sha512
            }
        }
        let mutable params = PssParameters {
            hash: pkix::AlgorithmIdentifier { algorithm: hash_oid, parameters: asn1::null_raw_value },
            mgf: pkix::AlgorithmIdentifier { algorithm: oid_mgf1 },
            salt_length: hash_func.size(),
            trailer_field: 1,
        }
        let mgf1_params = pkix::AlgorithmIdentifier { algorithm: hash_oid, parameters: asn1::null_raw_value }
        let mutable err: Error = nil
        (params.mgf.parameters.full_bytes, err) = asn1::marshal(mgf1_params)
        if err != nil {
            t.common.fatalf("failed to marshal MGF parameters: %s", err)
        }
        let mutable serialized: [byte] = nil
        (serialized, err) = asn1::marshal(params)
        if err != nil {
            t.common.fatalf("failed to marshal parameters: %s", err)
        }
        return serialized
    }
    for detail in signature_algorithm_details {
        if not detail.is_rsapss {
            continue
        }
        let generated = generate_params(detail.hash)
        if not bytes::equal(detail.params.full_bytes, generated) {
            t.common.errorf("hardcoded parameters for %s didn't match generated parameters: got (generated) %x, wanted (hardcoded) %x", detail.hash, generated, detail.params.full_bytes)
        }
    }
}

export function test_unknown_ext_key(mutable t: &testing::T) {
    const ERROR_CONTAINS = "unknown extended key usage"
    let template = &Certificate { serial_number: big::new_int(10), dns_names: ["foo"], ext_key_usage: [(-1) as ExtKeyUsage] }
    let (_, err) = create_certificate(rand::reader, template, template, test_private_key.public(), test_private_key)
    if not strings::contains(err.error(), ERROR_CONTAINS) {
        t.common.errorf("expected error containing %q, got %s", ERROR_CONTAINS, err)
    }
}

export function test_ia5_san_enforcement(mutable t: &testing::T) {
    let (mutable k, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatalf("ecdsa.GenerateKey failed: %s", err)
    }
    let mutable test_url: &url::URL = nil
    (test_url, err) = url::parse("https://example.com/")
    if err != nil {
        t.common.fatalf("url.Parse failed: %s", err)
    }
    test_url.raw_query = "∞"
    let marshal_tests: [struct { name: string, template: &Certificate, expected_error: string }] = [struct { name: string, template: &Certificate, expected_error: string } { name: "marshal: unicode dNSName", template: &Certificate { serial_number: big::new_int(0), dns_names: ["∞"] }, expected_error: "x509: \"∞\" cannot be encoded as an IA5String" }, struct { name: string, template: &Certificate, expected_error: string } { name: "marshal: unicode rfc822Name", template: &Certificate { serial_number: big::new_int(0), email_addresses: ["∞"] }, expected_error: "x509: \"∞\" cannot be encoded as an IA5String" }, struct { name: string, template: &Certificate, expected_error: string } { name: "marshal: unicode uniformResourceIdentifier", template: &Certificate { serial_number: big::new_int(0), ur_is: [test_url] }, expected_error: "x509: \"https://example.com/?∞\" cannot be encoded as an IA5String" }]
    for tc in marshal_tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (_, err) = create_certificate(rand::reader, tc.template, tc.template, k.public(), k)
            if err == nil {
                t.common.errorf("expected CreateCertificate to fail with template: %v", tc.template)
            } else if err.error() != tc.expected_error {
                t.common.errorf("unexpected error: got %q, want %q", err.error(), tc.expected_error)
            }
        })
    }
    let unmarshal_tests: [struct { name: string, cert: string, expected_error: string }] = [struct { name: string, cert: string, expected_error: string } { name: "unmarshal: unicode dNSName", cert: "308201083081aea003020102020100300a06082a8648ce3d04030230003022180f30303031303130313030303030305a180f30303031303130313030303030305a30003059301306072a8648ce3d020106082a8648ce3d0301070342000424bcc48180d8d9db794028f2575ebe3cac79f04d7b0d0151c5292e588aac3668c495f108c626168462e0668c9705e08a211dd103a659d2684e0adf8c2bfd47baa315301330110603551d110101ff040730058203e2889e300a06082a8648ce3d04030203490030460221008ac7827ac326a6ee0fa70b2afe99af575ec60b975f820f3c25f60fff43fbccd0022100bffeed93556722d43d13e461d5b3e33efc61f6349300327d3a0196cb6da501c2", expected_error: "x509: SAN dNSName is malformed" }, struct { name: string, cert: string, expected_error: string } { name: "unmarshal: unicode rfc822Name", cert: "308201083081aea003020102020100300a06082a8648ce3d04030230003022180f30303031303130313030303030305a180f30303031303130313030303030305a30003059301306072a8648ce3d020106082a8648ce3d0301070342000405cb4c4ba72aac980f7b11b0285191425e29e196ce7c5df1c83f56886566e517f196657cc1b73de89ab84ce503fd634e2f2af88fde24c63ca536dc3a5eed2665a315301330110603551d110101ff040730058103e2889e300a06082a8648ce3d0403020349003046022100ed1431cd4b9bb03d88d1511a0ec128a51204375764c716280dc36e2a60142c8902210088c96d25cfaf97eea851ff17d87bb6fe619d6546656e1739f35c3566051c3d0f", expected_error: "x509: SAN rfc822Name is malformed" }, struct { name: string, cert: string, expected_error: string } { name: "unmarshal: unicode uniformResourceIdentifier", cert: "3082011b3081c3a003020102020100300a06082a8648ce3d04030230003022180f30303031303130313030303030305a180f30303031303130313030303030305a30003059301306072a8648ce3d020106082a8648ce3d03010703420004ce0a79b511701d9188e1ea76bcc5907f1db51de6cc1a037b803f256e8588145ca409d120288bfeb4e38f3088104674d374b35bb91fc80d768d1d519dbe2b0b5aa32a302830260603551d110101ff041c301a861868747470733a2f2f6578616d706c652e636f6d2f3fe2889e300a06082a8648ce3d0403020347003044022044f4697779fd1dae1e382d2452413c5c5ca67851e267d6bc64a8d164977c172c0220505015e657637aa1945d46e7650b6f59b968fc1508ca8b152c99f782446dfc81", expected_error: "x509: SAN uniformResourceIdentifier is malformed" }]
    for tc in unmarshal_tests {
        let (der, mutable err) = hex::decode_string(tc.cert)
        if err != nil {
            t.common.fatalf("failed to decode test cert: %s", err)
        }
        (_, err) = parse_certificate(der)
        if err == nil {
            t.common.error("expected CreateCertificate to fail")
        } else if err.error() != tc.expected_error {
            t.common.errorf("unexpected error: got %q, want %q", err.error(), tc.expected_error)
        }
    }
}

export function benchmark_create_certificate(mutable b: &testing::B) {
    let template = &Certificate { serial_number: big::new_int(10), dns_names: ["example.com"] }
    let tests: [struct { name: string, gen: () -> crypto::Signer }] = [struct { name: string, gen: () -> crypto::Signer } { name: "RSA 2048", gen: function() -> crypto::Signer {
        let (k, err) = rsa::generate_key(rand::reader, 2048)
        if err != nil {
            b.common.fatalf("failed to generate test key: %s", err)
        }
        return k
    } }, struct { name: string, gen: () -> crypto::Signer } { name: "ECDSA P256", gen: function() -> crypto::Signer {
        let (k, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
        if err != nil {
            b.common.fatalf("failed to generate test key: %s", err)
        }
        return k
    } }]
    for tc in tests {
        let k = tc.gen()
        b.reset_timer()
        b.run(tc.name, function(mutable b: &testing::B) {
            {
                let mutable i = 0
                while i < b.n {
                    let (_, err) = create_certificate(rand::reader, template, template, k.public(), k)
                    if err != nil {
                        b.common.fatalf("failed to create certificate: %s", err)
                    }
                    i += 1
                }
            }
        })
    }
}

struct BrokenSigner {
    pub: crypto::PublicKey,
}

export function (bs: &BrokenSigner).public() -> crypto::PublicKey {
    return bs.pub
}

export function (bs: &BrokenSigner).sign(_: io::Reader, _: [byte], _: crypto::SignerOpts) -> ([byte], Error) {
    return ([1, 2, 3], nil)
}

export function test_create_certificate_broken_signer(mutable t: &testing::T) {
    let template = &Certificate { serial_number: big::new_int(10), dns_names: ["example.com"] }
    let expected_err = "signature returned by signer is invalid"
    let (_, err) = create_certificate(rand::reader, template, template, test_private_key.public(), &BrokenSigner { pub: test_private_key.public() })
    if err == nil {
        t.common.fatal("expected CreateCertificate to fail with a broken signer")
    } else if not strings::contains(err.error(), expected_err) {
        t.common.fatalf("CreateCertificate returned an unexpected error: got %q, want %q", err, expected_err)
    }
}

export function test_mismatched_template_signature_algorithm(mutable t: &testing::T) {
    let rsa_priv = test_private_key
    let (ecdsa_priv, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatalf("Failed to generate ECDSA key: %s", err)
    }
    let mutable ed25519_priv: ed25519::PrivateKey = nil
    (_, ed25519_priv, err) = ed25519::generate_key(rand::reader)
    if err != nil {
        t.common.fatalf("Failed to generate Ed25519 key: %s", err)
    }
    let mutable mldsa44_priv: crypto::Signer = nil
    let mutable mldsa87_priv: crypto::Signer = nil
    if fips140::version() != "v1.0.0" {
        let (mutable k, mutable err) = mldsa::generate_key(mldsa::mldsa44())
        if err != nil {
            t.common.fatalf("Failed to generate ML-DSA-44 key: %s", err)
        }
        mldsa44_priv = k
        (k, err) = mldsa::generate_key(mldsa::mldsa87())
        if err != nil {
            t.common.fatalf("Failed to generate ML-DSA-87 key: %s", err)
        }
        mldsa87_priv = k
    }
    const MISMATCH_ERR = "x509: requested SignatureAlgorithm does not match private key type"
    const MLDSA_PARAMS_ERR = "x509: requested SignatureAlgorithm does not match ML-DSA parameters"
    struct Test {
        name: string,
        key: crypto::Signer,
        sig_algo: SignatureAlgorithm,
        want_err: string,
        want_algo: SignatureAlgorithm,
    }
    let mutable tests: [Test] = [Test { name: "RSA-key/ECDSA-algo", key: rsa_priv, sig_algo: ECDSA_WITH_SHA256, want_err: MISMATCH_ERR, want_algo: 0 }, Test { name: "RSA-key/Ed25519-algo", key: rsa_priv, sig_algo: PURE_ED25519, want_err: MISMATCH_ERR, want_algo: 0 }, Test { name: "ECDSA-key/RSA-algo", key: ecdsa_priv, sig_algo: SHA256_WITH_RSA, want_err: MISMATCH_ERR, want_algo: 0 }, Test {
        name: "ECDSA-key/RSAPSS-algo",
        key: ecdsa_priv,
        sig_algo: SHA256_WITH_RSAPSS,
        want_err: MISMATCH_ERR,
        want_algo: 0,
    }, Test { name: "ECDSA-key/Ed25519-algo", key: ecdsa_priv, sig_algo: PURE_ED25519, want_err: MISMATCH_ERR, want_algo: 0 }, Test {
        name: "Ed25519-key/ECDSA-algo",
        key: ed25519_priv,
        sig_algo: ECDSA_WITH_SHA256,
        want_err: MISMATCH_ERR,
        want_algo: 0,
    }, Test {
        name: "Ed25519-key/RSA-algo",
        key: ed25519_priv,
        sig_algo: SHA256_WITH_RSA,
        want_err: MISMATCH_ERR,
        want_algo: 0,
    }, Test {
        name: "RSA-key/PKCS1v15-algo",
        key: rsa_priv,
        sig_algo: SHA256_WITH_RSA,
        want_err: "",
        want_algo: SHA256_WITH_RSA,
    }, Test {
        name: "RSA-key/PSS-algo",
        key: rsa_priv,
        sig_algo: SHA256_WITH_RSAPSS,
        want_err: "",
        want_algo: SHA256_WITH_RSAPSS,
    }]
    if mldsa44_priv != nil {
        tests = tests.appending_all([Test {
            name: "MLDSA-key/ECDSA-algo",
            key: mldsa44_priv,
            sig_algo: ECDSA_WITH_SHA256,
            want_err: MISMATCH_ERR,
            want_algo: 0,
        }, Test { name: "ECDSA-key/MLDSA-algo", key: ecdsa_priv, sig_algo: MLDSA44, want_err: MISMATCH_ERR, want_algo: 0 }, Test {
            name: "MLDSA44-key/MLDSA87-algo",
            key: mldsa44_priv,
            sig_algo: MLDSA87,
            want_err: MLDSA_PARAMS_ERR,
            want_algo: 0,
        }, Test {
            name: "MLDSA87-key/MLDSA44-algo",
            key: mldsa87_priv,
            sig_algo: MLDSA44,
            want_err: MLDSA_PARAMS_ERR,
            want_algo: 0,
        }, Test { name: "MLDSA44-key/MLDSA44-algo", key: mldsa44_priv, sig_algo: MLDSA44, want_err: "", want_algo: MLDSA44 }, Test { name: "MLDSA87-key/MLDSA87-algo", key: mldsa87_priv, sig_algo: MLDSA87, want_err: "", want_algo: MLDSA87 }])
    }
    let check = function(mutable t: &testing::T, op: string, err: Error, want_err: string) {
        t.common.helper()
        if want_err == "" {
            if err != nil {
                t.common.errorf("%s: unexpected error: %v", op, err)
            }
            return
        }
        if err == nil {
            t.common.errorf("%s: expected error containing %q, got nil", op, want_err)
            return
        }
        if not strings::contains(err.error(), want_err) {
            t.common.errorf("%s: error = %q, want substring %q", op, err, want_err)
        }
    }
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let cert_tmpl = &Certificate { serial_number: big::new_int(1), subject: pkix::Name { common_name: "test" }, signature_algorithm: tc.sig_algo }
            let (cert_der, mutable err) = create_certificate(rand::reader, cert_tmpl, cert_tmpl, tc.key.public(), tc.key)
            check(t, "CreateCertificate", err, tc.want_err)
            if tc.want_err == "" and err == nil {
                let (cert, err) = parse_certificate(cert_der)
                if err != nil {
                    t.common.fatalf("ParseCertificate: %v", err)
                }
                if cert.signature_algorithm != tc.want_algo {
                    t.common.errorf("Certificate.SignatureAlgorithm = %v, want %v", cert.signature_algorithm, tc.want_algo)
                }
            }
            let csr_tmpl = &CertificateRequest { subject: pkix::Name { common_name: "test" }, signature_algorithm: tc.sig_algo }
            let mutable csr_der: [byte] = nil
            (csr_der, err) = create_certificate_request(rand::reader, csr_tmpl, tc.key)
            check(t, "CreateCertificateRequest", err, tc.want_err)
            if tc.want_err == "" and err == nil {
                let (csr, err) = parse_certificate_request(csr_der)
                if err != nil {
                    t.common.fatalf("ParseCertificateRequest: %v", err)
                }
                if csr.signature_algorithm != tc.want_algo {
                    t.common.errorf("CertificateRequest.SignatureAlgorithm = %v, want %v", csr.signature_algorithm, tc.want_algo)
                }
            }
            let crl_issuer = &Certificate { key_usage: KEY_USAGE_CRL_SIGN, subject: pkix::Name { common_name: "test" }, subject_key_id: [1, 2, 3] }
            let crl_tmpl = &RevocationList {
                signature_algorithm: tc.sig_algo,
                number: big::new_int(1),
                this_update: time::Time {}.add(time::HOUR * 24),
                next_update: time::Time {}.add(time::HOUR * 48),
            }
            let mutable crl_der: [byte] = nil
            (crl_der, err) = create_revocation_list(rand::reader, crl_tmpl, crl_issuer, tc.key)
            check(t, "CreateRevocationList", err, tc.want_err)
            if tc.want_err == "" and err == nil {
                let (crl, err) = parse_revocation_list(crl_der)
                if err != nil {
                    t.common.fatalf("ParseRevocationList: %v", err)
                }
                if crl.signature_algorithm != tc.want_algo {
                    t.common.errorf("RevocationList.SignatureAlgorithm = %v, want %v", crl.signature_algorithm, tc.want_algo)
                }
            }
        })
    }
}

export function test_create_certificate_legacy(mutable t: &testing::T) {
    let sig_alg = MD5_WITH_RSA
    let template = &Certificate { serial_number: big::new_int(10), dns_names: ["example.com"], signature_algorithm: sig_alg }
    let (_, err) = create_certificate(rand::reader, template, template, test_private_key.public(), &BrokenSigner { pub: test_private_key.public() })
    if err == nil {
        t.common.fatal("CreateCertificate didn't fail when SignatureAlgorithm = MD5WithRSA")
    }
}

function (s: &CertPool).must_cert(mutable t: &testing::T, n: integer) -> &Certificate {
    let (c, err) = s.lazy_certs[n].get_cert()
    if err != nil {
        t.common.fatalf("failed to load cert %d: %v", n, err)
    }
    return c
}

function all_certs(t: &testing::T, mutable p: &CertPool) -> [&Certificate] {
    let mutable all = ([&Certificate])::with_length(p.len())
    for i in 0..<all.length() {
        all[i] = p.must_cert(t, i)
    }
    return all
}

// cert_pool_equal reports whether a and b are equal, except for the
// function pointers.
function cert_pool_equal(a: &CertPool, b: &CertPool) -> boolean {
    if (a != nil) != (b != nil) {
        return false
    }
    if a == nil {
        return true
    }
    if not reflect::deep_equal(a.by_name, b.by_name) or a.lazy_certs.length() != b.lazy_certs.length() {
        return false
    }
    for i in 0..<a.lazy_certs.length() {
        let la = a.lazy_certs[i]
        let lb = b.lazy_certs[i]
        if not bytes::equal(la.raw_subject, lb.raw_subject) {
            return false
        }
        let (mutable ca, mutable err) = la.get_cert()
        if err != nil {
            panic(err)
        }
        let mutable cb: &Certificate = nil
        (cb, err) = la.get_cert()
        if err != nil {
            panic(err)
        }
        if not ca.equal(cb) {
            return false
        }
    }
    return true
}

export function test_certificate_request_roundtrip_fields(mutable t: &testing::T) {
    let (url_a, mutable err) = url::parse("https://example.com/_")
    if err != nil {
        t.common.fatal(err)
    }
    let mutable url_b: &url::URL = nil
    (url_b, err) = url::parse("https://example.org/_")
    if err != nil {
        t.common.fatal(err)
    }
    let in = &CertificateRequest {
        dns_names: ["example.com", "example.org"],
        email_addresses: ["a@example.com", "b@example.com"],
        ip_addresses: [net::i_pv4(192, 0, 2, 0), net::i_pv6loopback],
        ur_is: [url_a, url_b],
    }
    let out = marshal_and_parse_csr(t, in)
    if not slices::equal(in.dns_names, out.dns_names) {
        t.common.fatalf("Unexpected DNSNames: got %v, want %v", out.dns_names, in.dns_names)
    }
    if not slices::equal(in.email_addresses, out.email_addresses) {
        t.common.fatalf("Unexpected EmailAddresses: got %v, want %v", out.email_addresses, in.email_addresses)
    }
    if in.ip_addresses.length() != out.ip_addresses.length() or not in.ip_addresses[0].equal(out.ip_addresses[0]) or not in.ip_addresses[1].equal(out.ip_addresses[1]) {
        t.common.fatalf("Unexpected IPAddresses: got %v, want %v", out.ip_addresses, in.ip_addresses)
    }
    if not reflect::deep_equal(in.ur_is, out.ur_is) {
        t.common.fatalf("Unexpected URIs: got %v, want %v", out.ur_is, in.ur_is)
    }
}

export function benchmark_parse_certificate(mutable b: &testing::B) {
    let cases: [struct { name: string, pem: string }] = [struct { name: string, pem: string } { name: "ecdsa leaf", pem: "-----BEGIN CERTIFICATE-----\nMIIINjCCBx6gAwIBAgIQHdQ6oBMoe/MJAAAAAEHzmTANBgkqhkiG9w0BAQsFADBG\nMQswCQYDVQQGEwJVUzEiMCAGA1UEChMZR29vZ2xlIFRydXN0IFNlcnZpY2VzIExM\nQzETMBEGA1UEAxMKR1RTIENBIDFDMzAeFw0yMDEyMDgwOTExMzZaFw0yMTAzMDIw\nOTExMzVaMBcxFTATBgNVBAMMDCouZ29vZ2xlLmNvbTBZMBMGByqGSM49AgEGCCqG\nSM49AwEHA0IABEFYegyHh1AHRS1nar5+zYJgMACcsIQMtg0YMyK/59ml8ERIt/JF\nkXM3XIvQuCJhghUawZrrAcAs8djZF1U9M4mjggYYMIIGFDAOBgNVHQ8BAf8EBAMC\nB4AwEwYDVR0lBAwwCgYIKwYBBQUHAwEwDAYDVR0TAQH/BAIwADAdBgNVHQ4EFgQU\n6SWWF36XBsmXJ6iV0EHPXUFoMbwwHwYDVR0jBBgwFoAUinR/r4XN7pXNPZzQ4kYU\n83E1HScwagYIKwYBBQUHAQEEXjBcMCcGCCsGAQUFBzABhhtodHRwOi8vb2NzcC5w\na2kuZ29vZy9ndHMxYzMwMQYIKwYBBQUHMAKGJWh0dHA6Ly9wa2kuZ29vZy9yZXBv\nL2NlcnRzL2d0czFjMy5kZXIwggTCBgNVHREEggS5MIIEtYIMKi5nb29nbGUuY29t\ngg0qLmFuZHJvaWQuY29tghYqLmFwcGVuZ2luZS5nb29nbGUuY29tggkqLmJkbi5k\nZXaCEiouY2xvdWQuZ29vZ2xlLmNvbYIYKi5jcm93ZHNvdXJjZS5nb29nbGUuY29t\nghgqLmRhdGFjb21wdXRlLmdvb2dsZS5jb22CBiouZy5jb4IOKi5nY3AuZ3Z0Mi5j\nb22CESouZ2NwY2RuLmd2dDEuY29tggoqLmdncGh0LmNugg4qLmdrZWNuYXBwcy5j\nboIWKi5nb29nbGUtYW5hbHl0aWNzLmNvbYILKi5nb29nbGUuY2GCCyouZ29vZ2xl\nLmNsgg4qLmdvb2dsZS5jby5pboIOKi5nb29nbGUuY28uanCCDiouZ29vZ2xlLmNv\nLnVrgg8qLmdvb2dsZS5jb20uYXKCDyouZ29vZ2xlLmNvbS5hdYIPKi5nb29nbGUu\nY29tLmJygg8qLmdvb2dsZS5jb20uY2+CDyouZ29vZ2xlLmNvbS5teIIPKi5nb29n\nbGUuY29tLnRygg8qLmdvb2dsZS5jb20udm6CCyouZ29vZ2xlLmRlggsqLmdvb2ds\nZS5lc4ILKi5nb29nbGUuZnKCCyouZ29vZ2xlLmh1ggsqLmdvb2dsZS5pdIILKi5n\nb29nbGUubmyCCyouZ29vZ2xlLnBsggsqLmdvb2dsZS5wdIISKi5nb29nbGVhZGFw\naXMuY29tgg8qLmdvb2dsZWFwaXMuY26CESouZ29vZ2xlY25hcHBzLmNughQqLmdv\nb2dsZWNvbW1lcmNlLmNvbYIRKi5nb29nbGV2aWRlby5jb22CDCouZ3N0YXRpYy5j\nboINKi5nc3RhdGljLmNvbYISKi5nc3RhdGljY25hcHBzLmNuggoqLmd2dDEuY29t\nggoqLmd2dDIuY29tghQqLm1ldHJpYy5nc3RhdGljLmNvbYIMKi51cmNoaW4uY29t\nghAqLnVybC5nb29nbGUuY29tghMqLndlYXIuZ2tlY25hcHBzLmNughYqLnlvdXR1\nYmUtbm9jb29raWUuY29tgg0qLnlvdXR1YmUuY29tghYqLnlvdXR1YmVlZHVjYXRp\nb24uY29tghEqLnlvdXR1YmVraWRzLmNvbYIHKi55dC5iZYILKi55dGltZy5jb22C\nGmFuZHJvaWQuY2xpZW50cy5nb29nbGUuY29tggthbmRyb2lkLmNvbYIbZGV2ZWxv\ncGVyLmFuZHJvaWQuZ29vZ2xlLmNughxkZXZlbG9wZXJzLmFuZHJvaWQuZ29vZ2xl\nLmNuggRnLmNvgghnZ3BodC5jboIMZ2tlY25hcHBzLmNuggZnb28uZ2yCFGdvb2ds\nZS1hbmFseXRpY3MuY29tggpnb29nbGUuY29tgg9nb29nbGVjbmFwcHMuY26CEmdv\nb2dsZWNvbW1lcmNlLmNvbYIYc291cmNlLmFuZHJvaWQuZ29vZ2xlLmNuggp1cmNo\naW4uY29tggp3d3cuZ29vLmdsggh5b3V0dS5iZYILeW91dHViZS5jb22CFHlvdXR1\nYmVlZHVjYXRpb24uY29tgg95b3V0dWJla2lkcy5jb22CBXl0LmJlMCEGA1UdIAQa\nMBgwCAYGZ4EMAQIBMAwGCisGAQQB1nkCBQMwNQYDVR0fBC4wLDAqoCigJoYkaHR0\ncDovL2NybC5wa2kuZ29vZy9ndHNyMS9ndHMxYzMuY3JsMBMGCisGAQQB1nkCBAMB\nAf8EAgUAMA0GCSqGSIb3DQEBCwUAA4IBAQAlDQm5zY7JcPxcJ9ulfTGsWV/m6Pro\ngLYmAlBUPGKy313aetT4Zjz44ZseVtUOKsXVHh4avPA9O+ta1FgkASlbkgJ05ivb\nj/+MMqkrLemdMv9Svvx3CNaAq2jJ2E+8GdrA1RzMkiNthJCiRafaPnXnN6hOHGNr\nGtqYfMHsvrRHW8J2IPHW0/MUHmJ/NDu/vNchxke2OEfCPLtseo3hJt8l8HbH+yE8\nDFrt8YVRi1CLomEyuPJDF4og3O3ZsoXuxcPd9UPxULOCxycdolRw8Iv/Xgr082j3\nsvXC3HUd3apM2Yy3xJAlk/mUkzVXfdJZ+Zy1huNsUoJ+gM8rmpyGhYyx\n-----END CERTIFICATE-----" }, struct { name: string, pem: string } { name: "rsa leaf", pem: "-----BEGIN CERTIFICATE-----\nMIIJXjCCCEagAwIBAgIRAPYaTUsjP4iRBQAAAACHSSgwDQYJKoZIhvcNAQELBQAw\nQjELMAkGA1UEBhMCVVMxHjAcBgNVBAoTFUdvb2dsZSBUcnVzdCBTZXJ2aWNlczET\nMBEGA1UEAxMKR1RTIENBIDFPMTAeFw0yMTAxMjYwODQ2MzRaFw0yMTA0MjAwODQ2\nMzNaMGYxCzAJBgNVBAYTAlVTMRMwEQYDVQQIEwpDYWxpZm9ybmlhMRYwFAYDVQQH\nEw1Nb3VudGFpbiBWaWV3MRMwEQYDVQQKEwpHb29nbGUgTExDMRUwEwYDVQQDDAwq\nLmdvb2dsZS5jb20wggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAwggEKAoIBAQC76xx0\nUdZ36/41rZNPfQ/yQ05vsBLUO0d+3uMOhvDlpst+XvIsG6L+vLDgf3RiQRFlei0h\nKqqLOtWLDc/y0+OmaaC+8ft1zljBYdvQlAYoZrT79Cc5pAIDq7G1OZ7cC4ahDno/\nn46FHjT/UTUAMYa8cKWBaMPneMIsKvn8nMdZzHkfO2nUd6OEecn90XweMvNmx8De\n6h5AlIgG3m66hkD/UCSdxn7yJHBQVdHgkfTqzv3sz2YyBQGNi288F1bn541f6khE\nfYti1MvXRtkky7yLCQNUG6PtvuSU4cKaNvRklHigf5i1nVdGEuH61gAElZIklSia\nOVK46UyU4DGtbdWNAgMBAAGjggYpMIIGJTAOBgNVHQ8BAf8EBAMCBaAwEwYDVR0l\nBAwwCgYIKwYBBQUHAwEwDAYDVR0TAQH/BAIwADAdBgNVHQ4EFgQU8zCvllLd3jhB\nk//+Wdjo40Q+T3gwHwYDVR0jBBgwFoAUmNH4bhDrz5vsYJ8YkBug630J/SswaAYI\nKwYBBQUHAQEEXDBaMCsGCCsGAQUFBzABhh9odHRwOi8vb2NzcC5wa2kuZ29vZy9n\ndHMxbzFjb3JlMCsGCCsGAQUFBzAChh9odHRwOi8vcGtpLmdvb2cvZ3NyMi9HVFMx\nTzEuY3J0MIIE1wYDVR0RBIIEzjCCBMqCDCouZ29vZ2xlLmNvbYINKi5hbmRyb2lk\nLmNvbYIWKi5hcHBlbmdpbmUuZ29vZ2xlLmNvbYIJKi5iZG4uZGV2ghIqLmNsb3Vk\nLmdvb2dsZS5jb22CGCouY3Jvd2Rzb3VyY2UuZ29vZ2xlLmNvbYIYKi5kYXRhY29t\ncHV0ZS5nb29nbGUuY29tghMqLmZsYXNoLmFuZHJvaWQuY29tggYqLmcuY2+CDiou\nZ2NwLmd2dDIuY29tghEqLmdjcGNkbi5ndnQxLmNvbYIKKi5nZ3BodC5jboIOKi5n\na2VjbmFwcHMuY26CFiouZ29vZ2xlLWFuYWx5dGljcy5jb22CCyouZ29vZ2xlLmNh\nggsqLmdvb2dsZS5jbIIOKi5nb29nbGUuY28uaW6CDiouZ29vZ2xlLmNvLmpwgg4q\nLmdvb2dsZS5jby51a4IPKi5nb29nbGUuY29tLmFygg8qLmdvb2dsZS5jb20uYXWC\nDyouZ29vZ2xlLmNvbS5icoIPKi5nb29nbGUuY29tLmNvgg8qLmdvb2dsZS5jb20u\nbXiCDyouZ29vZ2xlLmNvbS50coIPKi5nb29nbGUuY29tLnZuggsqLmdvb2dsZS5k\nZYILKi5nb29nbGUuZXOCCyouZ29vZ2xlLmZyggsqLmdvb2dsZS5odYILKi5nb29n\nbGUuaXSCCyouZ29vZ2xlLm5sggsqLmdvb2dsZS5wbIILKi5nb29nbGUucHSCEiou\nZ29vZ2xlYWRhcGlzLmNvbYIPKi5nb29nbGVhcGlzLmNughEqLmdvb2dsZWNuYXBw\ncy5jboIUKi5nb29nbGVjb21tZXJjZS5jb22CESouZ29vZ2xldmlkZW8uY29tggwq\nLmdzdGF0aWMuY26CDSouZ3N0YXRpYy5jb22CEiouZ3N0YXRpY2NuYXBwcy5jboIK\nKi5ndnQxLmNvbYIKKi5ndnQyLmNvbYIUKi5tZXRyaWMuZ3N0YXRpYy5jb22CDCou\ndXJjaGluLmNvbYIQKi51cmwuZ29vZ2xlLmNvbYITKi53ZWFyLmdrZWNuYXBwcy5j\nboIWKi55b3V0dWJlLW5vY29va2llLmNvbYINKi55b3V0dWJlLmNvbYIWKi55b3V0\ndWJlZWR1Y2F0aW9uLmNvbYIRKi55b3V0dWJla2lkcy5jb22CByoueXQuYmWCCyou\neXRpbWcuY29tghphbmRyb2lkLmNsaWVudHMuZ29vZ2xlLmNvbYILYW5kcm9pZC5j\nb22CG2RldmVsb3Blci5hbmRyb2lkLmdvb2dsZS5jboIcZGV2ZWxvcGVycy5hbmRy\nb2lkLmdvb2dsZS5jboIEZy5jb4IIZ2dwaHQuY26CDGdrZWNuYXBwcy5jboIGZ29v\nLmdsghRnb29nbGUtYW5hbHl0aWNzLmNvbYIKZ29vZ2xlLmNvbYIPZ29vZ2xlY25h\ncHBzLmNughJnb29nbGVjb21tZXJjZS5jb22CGHNvdXJjZS5hbmRyb2lkLmdvb2ds\nZS5jboIKdXJjaGluLmNvbYIKd3d3Lmdvby5nbIIIeW91dHUuYmWCC3lvdXR1YmUu\nY29tghR5b3V0dWJlZWR1Y2F0aW9uLmNvbYIPeW91dHViZWtpZHMuY29tggV5dC5i\nZTAhBgNVHSAEGjAYMAgGBmeBDAECAjAMBgorBgEEAdZ5AgUDMDMGA1UdHwQsMCow\nKKAmoCSGImh0dHA6Ly9jcmwucGtpLmdvb2cvR1RTMU8xY29yZS5jcmwwEwYKKwYB\nBAHWeQIEAwEB/wQCBQAwDQYJKoZIhvcNAQELBQADggEBAHh9/ozYUGRd+W5akWlM\n4WvX808TK2oUISnagbxCCFZ2trpg2oi03CJf4o4o3Je5Qzzz10s22oQY6gPHAR0B\nQHzrpqAveQw9D5vd8xjgtQ/SAujPzPKNQee5511rS7/EKW9I83ccd5XhhoEyx8A1\n/65RTS+2hKpJKTMkr0yHBPJV7kUW+n/KIef5YaSOA9VYK7hyH0niDpvm9EmoqvWS\nU5xAFAe/Xrrq3sxTuDJPQA8alk6h/ql5Klkw6dL53csiPka/MevDqdifWkzuT/6n\nYK/ePeJzPD17FA9V+N1rcuF3Wk29AZvCOSasdIkIuE82vGr3dfNrsrn9E9lWIbCr\nQc4=\n-----END CERTIFICATE-----" }]
    for c in cases {
        b.run(c.name, function(mutable b: &testing::B) {
            let (pem_block, _) = pem::decode(c.pem as [byte])
            b.report_allocs()
            b.reset_timer()
            {
                let mutable i = 0
                while i < b.n {
                    let (_, err) = parse_certificate(pem_block.bytes)
                    if err != nil {
                        b.common.fatal(err)
                    }
                    i += 1
                }
            }
        })
    }
}

export function test_raw_signature_algorithm(mutable t: &testing::T) {
    let check_ai = function(mutable t: &testing::T, raw: [byte], want_oid: asn1::ObjectIdentifier) {
        t.common.helper()
        if raw.length() == 0 {
            t.common.fatal("RawSignatureAlgorithm is empty")
        }
        let mutable ai = pkix::AlgorithmIdentifier {}
        let (rest, err) = asn1::unmarshal(raw, &ai)
        if err != nil {
            t.common.fatalf("failed to unmarshal RawSignatureAlgorithm: %s", err)
        }
        if rest.length() != 0 {
            t.common.fatalf("trailing data after RawSignatureAlgorithm: %x", rest)
        }
        if not ai.algorithm.equal(want_oid) {
            t.common.fatalf("unexpected OID: got %v, want %v", ai.algorithm, want_oid)
        }
    }
    t.run("Certificate", function(mutable t: &testing::T) {
        let (p, _) = pem::decode(PEM_CERTIFICATE as [byte])
        let (cert, err) = parse_certificate(p.bytes)
        if err != nil {
            t.common.fatalf("failed to parse certificate: %s", err)
        }
        check_ai(t, cert.raw_signature_algorithm, oid_signature_sha256_with_rsa)
    })
    let (mutable priv, err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatalf("failed to generate key: %s", err)
    }
    t.run("CertificateRequest", function(mutable t: &testing::T) {
        let (csr_der, mutable err) = create_certificate_request(rand::reader, &CertificateRequest {}, priv)
        if err != nil {
            t.common.fatalf("failed to create CSR: %s", err)
        }
        let mutable csr: &CertificateRequest = nil
        (csr, err) = parse_certificate_request(csr_der)
        if err != nil {
            t.common.fatalf("failed to parse CSR: %s", err)
        }
        check_ai(t, csr.raw_signature_algorithm, oid_signature_ecdsa_with_sha256)
    })
    t.run("RevocationList", function(mutable t: &testing::T) {
        let issuer_tmpl = &Certificate {
            serial_number: big::new_int(1),
            subject: pkix::Name { common_name: "issuer" },
            not_before: time::now(),
            not_after: time::now().add(time::HOUR),
            key_usage: KEY_USAGE_CRL_SIGN,
            is_ca: true,
            basic_constraints_valid: true,
        }
        let (issuer_der, mutable err) = create_certificate(rand::reader, issuer_tmpl, issuer_tmpl, priv.public(), priv)
        if err != nil {
            t.common.fatalf("failed to create issuer: %s", err)
        }
        let mutable issuer: &Certificate = nil
        (issuer, err) = parse_certificate(issuer_der)
        if err != nil {
            t.common.fatalf("failed to parse issuer: %s", err)
        }
        let mutable crl_der: [byte] = nil
        (crl_der, err) = create_revocation_list(rand::reader, &RevocationList { number: big::new_int(1), this_update: time::now(), next_update: time::now().add(time::HOUR) }, issuer, priv)
        if err != nil {
            t.common.fatalf("failed to create CRL: %s", err)
        }
        let mutable crl: &RevocationList = nil
        (crl, err) = parse_revocation_list(crl_der)
        if err != nil {
            t.common.fatalf("failed to parse CRL: %s", err)
        }
        check_ai(t, crl.raw_signature_algorithm, oid_signature_ecdsa_with_sha256)
    })
}

export function test_parse_certificate_raw_equals(mutable t: &testing::T) {
    let (p, _) = pem::decode(PEM_CERTIFICATE as [byte])
    let (cert, err) = parse_certificate(p.bytes)
    if err != nil {
        t.common.fatalf("failed to parse certificate: %s", err)
    }
    if not bytes::equal(p.bytes, cert.raw) {
        t.common.fatalf("unexpected Certificate.Raw\ngot: %x\nwant: %x\n", cert.raw, p.bytes)
    }
}

// MISMATCHING_SIG_ALG_IDPEM contains a certificate where the Certificate
// signatureAlgorithm and the TBSCertificate signature contain
// mismatching OIDs
const MISMATCHING_SIG_ALG_IDPEM = "-----BEGIN CERTIFICATE-----\nMIIBBzCBrqADAgECAgEAMAoGCCqGSM49BAMCMAAwIhgPMDAwMTAxMDEwMDAwMDBa\nGA8wMDAxMDEwMTAwMDAwMFowADBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABOqV\nEDuVXxwZgIU3+dOwv1SsMu0xuV48hf7xmK8n7sAMYgllB+96DnPqBeboJj4snYnx\n0AcE0PDVQ1l4Z3YXsQWjFTATMBEGA1UdEQEB/wQHMAWCA2FzZDAKBggqhkjOPQQD\nAwNIADBFAiBi1jz/T2HT5nAfrD7zsgR+68qh7Erc6Q4qlxYBOgKG4QIhAOtjIn+Q\ntA+bq+55P3ntxTOVRq0nv1mwnkjwt9cQR9Fn\n-----END CERTIFICATE-----"

// MISMATCHING_SIG_ALG_PARAM_PEM contains a certificate where the Certificate
// signatureAlgorithm and the TBSCertificate signature contain
// mismatching parameters
const MISMATCHING_SIG_ALG_PARAM_PEM = "-----BEGIN CERTIFICATE-----\nMIIBCTCBrqADAgECAgEAMAoGCCqGSM49BAMCMAAwIhgPMDAwMTAxMDEwMDAwMDBa\nGA8wMDAxMDEwMTAwMDAwMFowADBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABOqV\nEDuVXxwZgIU3+dOwv1SsMu0xuV48hf7xmK8n7sAMYgllB+96DnPqBeboJj4snYnx\n0AcE0PDVQ1l4Z3YXsQWjFTATMBEGA1UdEQEB/wQHMAWCA2FzZDAMBggqhkjOPQQD\nAgUAA0gAMEUCIGLWPP9PYdPmcB+sPvOyBH7ryqHsStzpDiqXFgE6AobhAiEA62Mi\nf5C0D5ur7nk/ee3FM5VGrSe/WbCeSPC31xBH0Wc=\n-----END CERTIFICATE-----"

export function test_sig_alg_mismatch(mutable t: &testing::T) {
    for cert_pem in [MISMATCHING_SIG_ALG_IDPEM, MISMATCHING_SIG_ALG_PARAM_PEM] {
        let (b, _) = pem::decode(cert_pem as [byte])
        if b == nil {
            t.common.fatalf("couldn't decode test certificate")
        }
        let (_, err) = parse_certificate(b.bytes)
        if err == nil {
            t.common.fatalf("expected ParseCertificate to fail")
        }
        let expected = "x509: inner and outer signature algorithm identifiers don't match"
        if err.error() != expected {
            t.common.errorf("unexpected error from ParseCertificate: got %q, want %q", err.error(), expected)
        }
    }
}

const OPTIONAL_AUTH_KEY_IDPEM = "-----BEGIN CERTIFICATE-----\nMIIFEjCCBHugAwIBAgICAQwwDQYJKoZIhvcNAQEFBQAwgbsxJDAiBgNVBAcTG1Zh\nbGlDZXJ0IFZhbGlkYXRpb24gTmV0d29yazEXMBUGA1UEChMOVmFsaUNlcnQsIElu\nYy4xNTAzBgNVBAsTLFZhbGlDZXJ0IENsYXNzIDIgUG9saWN5IFZhbGlkYXRpb24g\nQXV0aG9yaXR5MSEwHwYDVQQDExhodHRwOi8vd3d3LnZhbGljZXJ0LmNvbS8xIDAe\nBgkqhkiG9w0BCQEWEWluZm9AdmFsaWNlcnQuY29tMB4XDTA0MDYyOTE3MzkxNloX\nDTI0MDYyOTE3MzkxNlowaDELMAkGA1UEBhMCVVMxJTAjBgNVBAoTHFN0YXJmaWVs\nZCBUZWNobm9sb2dpZXMsIEluYy4xMjAwBgNVBAsTKVN0YXJmaWVsZCBDbGFzcyAy\nIENlcnRpZmljYXRpb24gQXV0aG9yaXR5MIIBIDANBgkqhkiG9w0BAQEFAAOCAQ0A\nMIIBCAKCAQEAtzLI/ulxpgSFrQwRZN/OTe/IAxiHP6Gr+zymn/DDodrU2G4rU5D7\nJKQ+hPCe6F/s5SdE9SimP3ve4CrwyK9TL57KBQGTHo9mHDmnTfpatnMEJWbrd3/n\nWcZKmSUUVOsmx/N/GdUwcI+vsEYq/63rKe3Xn6oEh6PU+YmlNF/bQ5GCNtlmPLG4\nuYL9nDo+EMg77wZlZnqbGRg9/3FRPDAuX749d3OyXQZswyNWmiuFJpIcpwKz5D8N\nrwh5grg2Peqc0zWzvGnK9cyd6P1kjReAM25eSl2ZyR6HtJ0awNVuEzUjXt+bXz3v\n1vd2wuo+u3gNHEJnawTY+Nbab4vyRKABqwIBA6OCAfMwggHvMB0GA1UdDgQWBBS/\nX7fRzt0fhvRbVazc1xDCDqmI5zCB0gYDVR0jBIHKMIHHoYHBpIG+MIG7MSQwIgYD\nVQQHExtWYWxpQ2VydCBWYWxpZGF0aW9uIE5ldHdvcmsxFzAVBgNVBAoTDlZhbGlD\nZXJ0LCBJbmMuMTUwMwYDVQQLEyxWYWxpQ2VydCBDbGFzcyAyIFBvbGljeSBWYWxp\nZGF0aW9uIEF1dGhvcml0eTEhMB8GA1UEAxMYaHR0cDovL3d3dy52YWxpY2VydC5j\nb20vMSAwHgYJKoZIhvcNAQkBFhFpbmZvQHZhbGljZXJ0LmNvbYIBATAPBgNVHRMB\nAf8EBTADAQH/MDkGCCsGAQUFBwEBBC0wKzApBggrBgEFBQcwAYYdaHR0cDovL29j\nc3Auc3RhcmZpZWxkdGVjaC5jb20wSgYDVR0fBEMwQTA/oD2gO4Y5aHR0cDovL2Nl\ncnRpZmljYXRlcy5zdGFyZmllbGR0ZWNoLmNvbS9yZXBvc2l0b3J5L3Jvb3QuY3Js\nMFEGA1UdIARKMEgwRgYEVR0gADA+MDwGCCsGAQUFBwIBFjBodHRwOi8vY2VydGlm\naWNhdGVzLnN0YXJmaWVsZHRlY2guY29tL3JlcG9zaXRvcnkwDgYDVR0PAQH/BAQD\nAgEGMA0GCSqGSIb3DQEBBQUAA4GBAKVi8afCXSWlcD284ipxs33kDTcdVWptobCr\nmADkhWBKIMuh8D1195TaQ39oXCUIuNJ9MxB73HZn8bjhU3zhxoNbKXuNSm8uf0So\nGkVrMgfHeMpkksK0hAzc3S1fTbvdiuo43NlmouxBulVtWmQ9twPMHOKRUJ7jCUSV\nFxdzPcwl\n-----END CERTIFICATE-----"

export function test_auth_key_id_optional(mutable t: &testing::T) {
    let (b, _) = pem::decode(OPTIONAL_AUTH_KEY_IDPEM as [byte])
    if b == nil {
        t.common.fatalf("couldn't decode test certificate")
    }
    let (_, err) = parse_certificate(b.bytes)
    if err != nil {
        t.common.fatalf("ParseCertificate to failed to parse certificate with optional authority key identifier fields: %s", err)
    }
}

const LARGE_OIDPEM = "\nCertificate:\n    Data:\n        Version: 3 (0x2)\n        Serial Number:\n            da:ba:53:19:1b:09:4b:82:b2:89:26:7d:c7:6f:a0:02\n        Signature Algorithm: sha256WithRSAEncryption\n        Issuer: O = Acme Co\n        Validity\n            Not Before: Dec 21 16:59:27 2021 GMT\n            Not After : Dec 21 16:59:27 2022 GMT\n        Subject: O = Acme Co\n        Subject Public Key Info:\n            Public Key Algorithm: rsaEncryption\n                RSA Public-Key: (2048 bit)\n                Modulus:\n                    00:bf:17:16:d8:bc:29:9c:16:e5:76:b4:93:15:78:\n                    ad:6e:45:c5:4a:63:46:a1:b2:76:71:65:51:9c:14:\n                    c4:ea:74:13:e4:34:df:2f:2c:65:11:e8:56:52:69:\n                    11:f9:0e:fc:77:bb:63:a8:7c:1a:c6:a1:7b:6e:6c:\n                    e7:18:25:25:c9:e8:fb:06:7f:a2:a9:98:fe:2a:bc:\n                    8a:b3:75:b6:b8:7d:b6:c9:6b:29:08:32:22:10:cb:\n                    8d:d6:60:c8:83:ad:f5:58:91:d6:11:e8:55:56:fb:\n                    8f:a3:a2:9f:48:cb:79:e4:65:4a:8c:a6:52:64:9f:\n                    99:38:35:d4:d5:ac:6f:cf:a0:cb:42:8c:07:eb:21:\n                    17:31:3a:eb:91:7b:62:43:a4:75:5f:ef:a7:2f:94:\n                    f8:69:0b:d4:ec:09:e6:00:c0:8c:dd:07:63:0b:e4:\n                    77:aa:60:18:3c:a0:e0:ae:0a:ea:0e:52:3b:b4:fa:\n                    6a:30:1b:50:62:21:73:53:33:01:60:a1:6b:99:58:\n                    00:f3:77:c6:0f:46:19:ca:c2:5d:cd:f5:e2:52:4d:\n                    84:94:23:d3:32:2f:ae:5f:da:43:a1:19:95:d2:17:\n                    dd:49:14:b4:d9:48:1c:08:13:93:8e:d5:09:43:21:\n                    b6:ce:52:e8:87:bb:d2:60:0d:c6:4e:bf:c5:93:6a:\n                    c6:bf\n                Exponent: 65537 (0x10001)\n        X509v3 extensions:\n            X509v3 Key Usage: critical\n                Digital Signature, Key Encipherment\n            X509v3 Extended Key Usage:\n                TLS Web Server Authentication\n            X509v3 Basic Constraints: critical\n                CA:FALSE\n            X509v3 Subject Alternative Name:\n                DNS:longOID.example\n            X509v3 Certificate Policies:\n                Policy: 1.3.6.1.4.1.311.21.8.1492336001\n\n    Signature Algorithm: sha256WithRSAEncryption\n         72:77:8b:de:48:fb:6d:9a:94:b1:be:d4:90:7d:4c:e6:d3:79:\n         fa:fb:fc:3e:d5:3d:e9:a0:ce:28:2b:2f:94:77:3f:87:f8:9c:\n         9f:91:1c:f3:f6:58:91:15:6b:24:b9:ca:ae:9f:ee:ca:c8:31:\n         db:1a:3d:bb:6b:83:6d:bc:81:8b:a1:79:d5:3e:bb:dd:93:fe:\n         35:3e:b7:99:e0:d6:eb:58:0c:fd:42:73:dc:49:da:e2:b7:ae:\n         15:ee:e6:cc:aa:ef:91:41:9a:18:46:8d:4a:39:65:a2:85:3c:\n         7f:0c:41:f8:0b:9c:e8:1f:35:36:60:8d:8c:e0:8e:18:b1:06:\n         57:d0:4e:c4:c3:cd:8f:6f:e7:76:02:52:da:03:43:61:2b:b3:\n         bf:19:fd:73:0d:6a:0b:b4:b6:cb:a9:6f:70:4e:53:2a:54:07:\n         b3:74:fd:85:49:57:5b:23:8d:8c:6b:53:2b:09:e8:41:a5:80:\n         3f:69:1b:11:d1:6b:13:35:2e:f9:d6:50:15:d9:91:38:42:43:\n         e9:17:af:67:d9:96:a4:d1:6a:4f:cc:b4:a7:8e:48:1f:00:72:\n         69:de:4d:f1:73:a4:47:12:67:e9:f9:07:3e:79:75:90:42:b8:\n         d4:b5:fd:d1:7e:35:04:f7:00:04:cf:f1:36:be:0f:27:81:1f:\n         a6:ba:88:6c\n-----BEGIN CERTIFICATE-----\nMIIDHTCCAgWgAwIBAgIRANq6UxkbCUuCsokmfcdvoAIwDQYJKoZIhvcNAQELBQAw\nEjEQMA4GA1UEChMHQWNtZSBDbzAeFw0yMTEyMjExNjU5MjdaFw0yMjEyMjExNjU5\nMjdaMBIxEDAOBgNVBAoTB0FjbWUgQ28wggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAw\nggEKAoIBAQC/FxbYvCmcFuV2tJMVeK1uRcVKY0ahsnZxZVGcFMTqdBPkNN8vLGUR\n6FZSaRH5Dvx3u2OofBrGoXtubOcYJSXJ6PsGf6KpmP4qvIqzdba4fbbJaykIMiIQ\ny43WYMiDrfVYkdYR6FVW+4+jop9Iy3nkZUqMplJkn5k4NdTVrG/PoMtCjAfrIRcx\nOuuRe2JDpHVf76cvlPhpC9TsCeYAwIzdB2ML5HeqYBg8oOCuCuoOUju0+mowG1Bi\nIXNTMwFgoWuZWADzd8YPRhnKwl3N9eJSTYSUI9MyL65f2kOhGZXSF91JFLTZSBwI\nE5OO1QlDIbbOUuiHu9JgDcZOv8WTasa/AgMBAAGjbjBsMA4GA1UdDwEB/wQEAwIF\noDATBgNVHSUEDDAKBggrBgEFBQcDATAMBgNVHRMBAf8EAjAAMBoGA1UdEQQTMBGC\nD2xvbmdPSUQuZXhhbXBsZTAbBgNVHSAEFDASMBAGDisGAQQBgjcVCIXHzPsBMA0G\nCSqGSIb3DQEBCwUAA4IBAQByd4veSPttmpSxvtSQfUzm03n6+/w+1T3poM4oKy+U\ndz+H+JyfkRzz9liRFWskucqun+7KyDHbGj27a4NtvIGLoXnVPrvdk/41PreZ4Nbr\nWAz9QnPcSdrit64V7ubMqu+RQZoYRo1KOWWihTx/DEH4C5zoHzU2YI2M4I4YsQZX\n0E7Ew82Pb+d2AlLaA0NhK7O/Gf1zDWoLtLbLqW9wTlMqVAezdP2FSVdbI42Ma1Mr\nCehBpYA/aRsR0WsTNS751lAV2ZE4QkPpF69n2Zak0WpPzLSnjkgfAHJp3k3xc6RH\nEmfp+Qc+eXWQQrjUtf3RfjUE9wAEz/E2vg8ngR+muohs\n-----END CERTIFICATE-----"

export function test_large_oid(mutable t: &testing::T) {
    let (b, _) = pem::decode(LARGE_OIDPEM as [byte])
    if b == nil {
        t.common.fatalf("couldn't decode test certificate")
    }
    let (_, err) = parse_certificate(b.bytes)
    if err != nil {
        t.common.fatalf("ParseCertificate to failed to parse certificate with large OID: %s", err)
    }
}

const UNIQUE_IDPEM = "-----BEGIN CERTIFICATE-----\nMIIFsDCCBJigAwIBAgIILOyC1ydafZMwDQYJKoZIhvcNAQEFBQAwgY4xgYswgYgG\nA1UEAx6BgABNAGkAYwByAG8AcwBvAGYAdAAgAEYAbwByAGUAZgByAG8AbgB0ACAA\nVABNAEcAIABIAFQAVABQAFMAIABJAG4AcwBwAGUAYwB0AGkAbwBuACAAQwBlAHIA\ndABpAGYAaQBjAGEAdABpAG8AbgAgAEEAdQB0AGgAbwByAGkAdAB5MB4XDTE0MDEx\nODAwNDEwMFoXDTE1MTExNTA5Mzc1NlowgZYxCzAJBgNVBAYTAklEMRAwDgYDVQQI\nEwdqYWthcnRhMRIwEAYDVQQHEwlJbmRvbmVzaWExHDAaBgNVBAoTE3N0aG9ub3Jl\naG90ZWxyZXNvcnQxHDAaBgNVBAsTE3N0aG9ub3JlaG90ZWxyZXNvcnQxJTAjBgNV\nBAMTHG1haWwuc3Rob25vcmVob3RlbHJlc29ydC5jb20wggEiMA0GCSqGSIb3DQEB\nAQUAA4IBDwAwggEKAoIBAQCvuu0qpI+Ko2X84Twkf84cRD/rgp6vpgc5Ebejx/D4\nPEVON5edZkazrMGocK/oQqIlRxx/lefponN/chlGcllcVVPWTuFjs8k+Aat6T1qp\n4iXxZekAqX+U4XZMIGJD3PckPL6G2RQSlF7/LhGCsRNRdKpMWSTbou2Ma39g52Kf\ngsl3SK/GwLiWpxpcSkNQD1hugguEIsQYLxbeNwpcheXZtxbBGguPzQ7rH8c5vuKU\nBkMOzaiNKLzHbBdFSrua8KWwCJg76Vdq/q36O9GlW6YgG3i+A4pCJjXWerI1lWwX\nKtk5V+SvUHGey1bkDuZKJ6myMk2pGrrPWCT7jP7WskChAgMBAAGBCQBCr1dgEleo\ncKOCAfswggH3MIHDBgNVHREEgbswgbiCHG1haWwuc3Rob25vcmVob3RlbHJlc29y\ndC5jb22CIGFzaGNoc3ZyLnN0aG9ub3JlaG90ZWxyZXNvcnQuY29tgiRBdXRvRGlz\nY292ZXIuc3Rob25vcmVob3RlbHJlc29ydC5jb22CHEF1dG9EaXNjb3Zlci5ob3Rl\nbHJlc29ydC5jb22CCEFTSENIU1ZSghdzdGhvbm9yZWhvdGVscmVzb3J0LmNvbYIP\naG90ZWxyZXNvcnQuY29tMCEGCSsGAQQBgjcUAgQUHhIAVwBlAGIAUwBlAHIAdgBl\nAHIwHQYDVR0OBBYEFMAC3UR4FwAdGekbhMgnd6lMejtbMAsGA1UdDwQEAwIFoDAT\nBgNVHSUEDDAKBggrBgEFBQcDATAJBgNVHRMEAjAAMIG/BgNVHQEEgbcwgbSAFGfF\n6xihk+gJJ5TfwvtWe1UFnHLQoYGRMIGOMYGLMIGIBgNVBAMegYAATQBpAGMAcgBv\nAHMAbwBmAHQAIABGAG8AcgBlAGYAcgBvAG4AdAAgAFQATQBHACAASABUAFQAUABT\nACAASQBuAHMAcABlAGMAdABpAG8AbgAgAEMAZQByAHQAaQBmAGkAYwBhAHQAaQBv\nAG4AIABBAHUAdABoAG8AcgBpAHQAeYIIcKhXEmBXr0IwDQYJKoZIhvcNAQEFBQAD\nggEBABlSxyCMr3+ANr+WmPSjyN5YCJBgnS0IFCwJAzIYP87bcTye/U8eQ2+E6PqG\nQ7Huj7nfHEw9qnGo+HNyPp1ad3KORzXDb54c6xEoi+DeuPzYHPbn4c3hlH49I0aQ\neWW2w4RslSWpLvO6Y7Lboyz2/Thk/s2kd4RHxkkWpH2ltPqJuYYg3X6oM5+gIFHJ\nWGnh+ojZ5clKvS5yXh3Wkj78M6sb32KfcBk0Hx6NkCYPt60ODYmWtvqwtw6r73u5\nTnTYWRNvo2svX69TriL+CkHY9O1Hkwf2It5zHl3gNiKTJVaak8AuEz/CKWZneovt\nyYLwhUhg3PX5Co1VKYE+9TxloiE=\n-----END CERTIFICATE-----"

export function test_parse_unique_id(mutable t: &testing::T) {
    let (b, _) = pem::decode(UNIQUE_IDPEM as [byte])
    if b == nil {
        t.common.fatalf("couldn't decode test certificate")
    }
    let (cert, err) = parse_certificate(b.bytes)
    if err != nil {
        t.common.fatalf("ParseCertificate to failed to parse certificate with unique identifier id: %s", err)
    }
    if cert.extensions.length() != 7 {
        t.common.fatalf("unexpected number of extensions (probably because the extension section was not parsed): got %d, want 7", cert.extensions.length())
    }
}

export function test_disable_sha1_for_cert_only(mutable t: &testing::T) {
    t.setenv("GODEBUG", "")
    let tmpl = &Certificate {
        serial_number: big::new_int(1),
        not_before: time::now().add(-time::HOUR),
        not_after: time::now().add(time::HOUR),
        signature_algorithm: SHA1_WITH_RSA,
        basic_constraints_valid: true,
        is_ca: true,
        key_usage: KEY_USAGE_CERT_SIGN | KEY_USAGE_CRL_SIGN,
    }
    let (cert_der, mutable err) = create_certificate(rand::reader, tmpl, tmpl, rsa_private_key.public(), rsa_private_key)
    if err != nil {
        t.common.fatalf("failed to generate test cert: %s", err)
    }
    let mutable cert: &Certificate = nil
    (cert, err) = parse_certificate(cert_der)
    if err != nil {
        t.common.fatalf("failed to parse test cert: %s", err)
    }
    err = cert.check_signature_from(cert)
    if err == nil {
        t.common.error("expected CheckSignatureFrom to fail")
    } else {
        {
            let (_, ok) = try_as<InsecureAlgorithmError>(err)
            if not ok {
                t.common.errorf("expected InsecureAlgorithmError error, got %T", err)
            }
        }
    }
    let mutable crl_der: [byte] = nil
    (crl_der, err) = create_revocation_list(rand::reader, &RevocationList {
        signature_algorithm: SHA1_WITH_RSA,
        number: big::new_int(1),
        this_update: time::now().add(-time::HOUR),
        next_update: time::now().add(time::HOUR),
    }, cert, rsa_private_key)
    if err != nil {
        t.common.fatalf("failed to generate test CRL: %s", err)
    }
    let mutable crl: &RevocationList = nil
    (crl, err) = parse_revocation_list(crl_der)
    if err != nil {
        t.common.fatalf("failed to parse test CRL: %s", err)
    }
    {
        err = crl.check_signature_from(cert)
        if err != nil {
            t.common.errorf("unexpected error: %s", err)
        }
    }
    let ocsp_tbs_hex = "30819fa2160414884451ff502a695e2d88f421bad90cf2cecbea7c180f32303133303631383037323434335a30743072304a300906052b0e03021a0500041448b60d38238df8456e4ee5843ea394111802979f0414884451ff502a695e2d88f421bad90cf2cecbea7c021100f78b13b946fc9635d8ab49de9d2148218000180f32303133303631383037323434335aa011180f32303133303632323037323434335a"
    let mutable ocsp_tbs: [byte] = nil
    (ocsp_tbs, err) = hex::decode_string(ocsp_tbs_hex)
    if err != nil {
        t.common.fatalf("failed to decode OCSP response TBS hex: %s", err)
    }
    err = cert.check_signature(SHA1_WITH_RSA, ocsp_tbs, nil)
    if err != rsa::err_verification {
        t.common.errorf("unexpected error: %s", err)
    }
}

export function test_parse_revocation_list(mutable t: &testing::T) {
    let der_bytes = from_base64(DER_CRL_BASE64)
    let (cert_list, err) = parse_revocation_list(der_bytes)
    if err != nil {
        t.common.errorf("error parsing: %s", err)
        return
    }
    let num_certs = cert_list.revoked_certificate_entries.length()
    let num_certs_deprecated = cert_list.revoked_certificate_entries.length()
    let expected = 88
    if num_certs != expected or num_certs_deprecated != expected {
        t.common.errorf("bad number of revoked certificates. got: %d want: %d", num_certs, expected)
    }
}

export function test_revocation_list_check_signature_from(mutable t: &testing::T) {
    let (mutable good_key, mutable err) = ecdsa::generate_key(elliptic::p224(), rand::reader)
    if err != nil {
        t.common.fatalf("failed to generate test key: %s", err)
    }
    let mutable bad_key: &ecdsa::PrivateKey = nil
    (bad_key, err) = ecdsa::generate_key(elliptic::p224(), rand::reader)
    if err != nil {
        t.common.fatalf("failed to generate test key: %s", err)
    }
    let tests: [struct { name: string, issuer: &Certificate, err: string }] = [struct { name: string, issuer: &Certificate, err: string } { name: "valid", issuer: &Certificate {
        version: 3,
        basic_constraints_valid: true,
        is_ca: true,
        public_key_algorithm: ECDSA,
        public_key: good_key.public(),
    } }, struct { name: string, issuer: &Certificate, err: string } { name: "valid, key usage set", issuer: &Certificate {
        version: 3,
        basic_constraints_valid: true,
        is_ca: true,
        public_key_algorithm: ECDSA,
        public_key: good_key.public(),
        key_usage: KEY_USAGE_CRL_SIGN,
    } }, struct { name: string, issuer: &Certificate, err: string } { name: "invalid issuer, wrong key usage", issuer: &Certificate {
        version: 3,
        basic_constraints_valid: true,
        is_ca: true,
        public_key_algorithm: ECDSA,
        public_key: good_key.public(),
        key_usage: KEY_USAGE_CERT_SIGN,
    }, err: "x509: invalid signature: parent certificate cannot sign this kind of certificate" }, struct { name: string, issuer: &Certificate, err: string } { name: "invalid issuer, no basic constraints/ca", issuer: &Certificate { version: 3, public_key_algorithm: ECDSA, public_key: good_key.public() }, err: "x509: invalid signature: parent certificate cannot sign this kind of certificate" }, struct { name: string, issuer: &Certificate, err: string } { name: "invalid issuer, unsupported public key type", issuer: &Certificate {
        version: 3,
        basic_constraints_valid: true,
        is_ca: true,
        public_key_algorithm: UNKNOWN_PUBLIC_KEY_ALGORITHM,
        public_key: good_key.public(),
    }, err: "x509: cannot verify signature: algorithm unimplemented" }, struct { name: string, issuer: &Certificate, err: string } { name: "wrong key", issuer: &Certificate {
        version: 3,
        basic_constraints_valid: true,
        is_ca: true,
        public_key_algorithm: ECDSA,
        public_key: bad_key.public(),
    }, err: "x509: ECDSA verification failure" }]
    let crl_issuer = &Certificate {
        basic_constraints_valid: true,
        is_ca: true,
        public_key_algorithm: ECDSA,
        public_key: good_key.public(),
        key_usage: KEY_USAGE_CRL_SIGN,
        subject_key_id: [1, 2, 3],
    }
    for tc in tests {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (crl_der, mutable err) = create_revocation_list(rand::reader, &RevocationList { number: big::new_int(1) }, crl_issuer, good_key)
            if err != nil {
                t.common.fatalf("failed to generate CRL: %s", err)
            }
            let mutable crl: &RevocationList = nil
            (crl, err) = parse_revocation_list(crl_der)
            if err != nil {
                t.common.fatalf("failed to parse test CRL: %s", err)
            }
            err = crl.check_signature_from(tc.issuer)
            if err != nil and err.error() != tc.err {
                t.common.errorf("unexpected error: got %s, want %s", err, tc.err)
            } else if err == nil and tc.err != "" {
                t.common.errorf("CheckSignatureFrom did not fail: want %s", tc.err)
            }
        })
    }
}

export function test_omit_empty_extensions(mutable t: &testing::T) {
    let (mutable k, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let tmpl = &Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: ":)" },
        not_after: time::now().add(time::HOUR),
        not_before: time::now().add(-time::HOUR),
    }
    let mutable der: [byte] = nil
    (der, err) = create_certificate(rand::reader, tmpl, tmpl, k.public(), k)
    if err != nil {
        t.common.fatal(err)
    }
    let empty_ext_seq: [byte] = [0xA3, 0x02, 0x30, 0x00]
    if bytes::contains(der, empty_ext_seq) {
        t.common.error("DER encoding contains the an empty extensions SEQUENCE")
    }
}

let negative_serial_cert = "-----BEGIN CERTIFICATE-----\nMIIBBTCBraADAgECAgH/MAoGCCqGSM49BAMCMA0xCzAJBgNVBAMTAjopMB4XDTIy\nMDQxNDIzNTYwNFoXDTIyMDQxNTAxNTYwNFowDTELMAkGA1UEAxMCOikwWTATBgcq\nhkjOPQIBBggqhkjOPQMBBwNCAAQ9ezsIsj+q17K87z/PXE/rfGRN72P/Wyn5d6oo\n5M0ZbSatuntMvfKdX79CQxXAxN4oXk3Aov4jVSG12AcDI8ShMAoGCCqGSM49BAMC\nA0cAMEQCIBzfBU5eMPT6m5lsR6cXaJILpAaiD9YxOl4v6dT3rzEjAiBHmjnHmAss\nRqUAyJKFzqZxOlK2q4j2IYnuj5+LrLGbQA==\n-----END CERTIFICATE-----"

export function test_parse_negative_serial(mutable t: &testing::T) {
    let (pem_block, _) = pem::decode(negative_serial_cert as [byte])
    let (_, err) = parse_certificate(pem_block.bytes)
    if err == nil {
        t.common.fatal("parsed certificate with negative serial")
    }
}

export function test_create_negative_serial(mutable t: &testing::T) {
    let (mutable k, mutable err) = ecdsa::generate_key(elliptic::p256(), rand::reader)
    if err != nil {
        t.common.fatal(err)
    }
    let tmpl = &Certificate {
        serial_number: big::new_int(-1),
        subject: pkix::Name { common_name: ":)" },
        not_after: time::now().add(time::HOUR),
        not_before: time::now().add(-time::HOUR),
    }
    let expected_err = "x509: serial number must be positive"
    (_, err) = create_certificate(rand::reader, tmpl, tmpl, k.public(), k)
    if err == nil or err.error() != expected_err {
        t.common.errorf("CreateCertificate returned unexpected error: want %q, got %q", expected_err, err)
    }
}

const DUP_EXT_CERT = "-----BEGIN CERTIFICATE-----\nMIIBrjCCARegAwIBAgIBATANBgkqhkiG9w0BAQsFADAPMQ0wCwYDVQQDEwR0ZXN0\nMCIYDzAwMDEwMTAxMDAwMDAwWhgPMDAwMTAxMDEwMDAwMDBaMA8xDTALBgNVBAMT\nBHRlc3QwgZ8wDQYJKoZIhvcNAQEBBQADgY0AMIGJAoGBAMiFchnHms9l9NninAIz\nSkY9acwl9Bk2AtmJrNCenFpiA17AcOO5q8DJYwdXi6WPKlVgcyH+ysW8XMWkq+CP\nyhtF/+LMzl9odaUF2iUy3vgTC5gxGLWH5URVssx21Und2Pm2f4xyou5IVxbS9dxy\njLvV9PEY9BIb0H+zFthjhihDAgMBAAGjFjAUMAgGAioDBAIFADAIBgIqAwQCBQAw\nDQYJKoZIhvcNAQELBQADgYEAlhQ4TQQKIQ8GUyzGiN/75TCtQtjhMGemxc0cNgre\nd9rmm4DjydH0t7/sMCB56lQrfhJNplguzsbjFW4l245KbNKHfLiqwEGUgZjBNKur\not6qX/skahLtt0CNOaFIge75HVKe/69OrWQGdp18dkay/KS4Glu8YMKIjOhfrUi1\nNZA=\n-----END CERTIFICATE-----"

export function test_duplicate_extensions_cert(mutable t: &testing::T) {
    let (b, _) = pem::decode(DUP_EXT_CERT as [byte])
    if b == nil {
        t.common.fatalf("couldn't decode test certificate")
    }
    let (_, err) = parse_certificate(b.bytes)
    if err == nil {
        t.common.fatal("ParseCertificate should fail when parsing certificate with duplicate extensions")
    }
}

const DUP_EXT_CSR = "-----BEGIN CERTIFICATE REQUEST-----\nMIIBczCB3QIBADAPMQ0wCwYDVQQDEwR0ZXN0MIGfMA0GCSqGSIb3DQEBAQUAA4GN\nADCBiQKBgQC5PbxMGVJ8aLF9lq/EvGObXTRMB7ieiZL9N+DJZg1n/ECCnZLIvYrr\nZmmDV7YZsClgxKGfjJB0RQFFyZElFM9EfHEs8NJdidDKCRdIhDXQWRyhXKevHvdm\nCQNKzUeoxvdHpU/uscSkw6BgUzPyLyTx9A6ye2ix94z8Y9hGOBO2DQIDAQABoCUw\nIwYJKoZIhvcNAQkOMRYwFDAIBgIqAwQCBQAwCAYCKgMEAgUAMA0GCSqGSIb3DQEB\nCwUAA4GBAHROEsE7URk1knXmBnQtIHwoq663vlMcX3Hes58pUy020rWP8QkocA+X\nVF18/phg3p5ILlS4fcbbP2bEeV0pePo2k00FDPsJEKCBAX2LKxbU7Vp2OuV2HM2+\nVLOVx0i+/Q7fikp3hbN1JwuMTU0v2KL/IKoUcZc02+5xiYrnOIt5\n-----END CERTIFICATE REQUEST-----"

export function test_duplicate_extensions_csr(mutable t: &testing::T) {
    let (b, _) = pem::decode(DUP_EXT_CSR as [byte])
    if b == nil {
        t.common.fatalf("couldn't decode test CSR")
    }
    let (_, err) = parse_certificate_request(b.bytes)
    if err == nil {
        t.common.fatal("ParseCertificateRequest should fail when parsing CSR with duplicate extensions")
    }
}

const DUP_ATT_CSR = "-----BEGIN CERTIFICATE REQUEST-----\nMIIBbDCB1gIBADAPMQ0wCwYDVQQDEwR0ZXN0MIGfMA0GCSqGSIb3DQEBAQUAA4GN\nADCBiQKBgQCj5Po3PKO/JNuxr+B+WNfMIzqqYztdlv+mTQhT0jOR5rTkUvxeeHH8\nYclryES2dOISjaUOTmOAr5GQIIdQl4Ql33Cp7ZR/VWcRn+qvTak0Yow+xVsDo0n4\n7IcvvP6CJ7FRoYBUakVczeXLxCjLwdyK16VGJM06eRzDLykPxpPwLQIDAQABoB4w\nDQYCKgMxBwwFdGVzdDEwDQYCKgMxBwwFdGVzdDIwDQYJKoZIhvcNAQELBQADgYEA\nUJ8hsHxtnIeqb2ufHnQFJO+wEJhx2Uxm/BTuzHOeffuQkwATez4skZ7SlX9exgb7\n6jRMRilqb4F7f8w+uDoqxRrA9zc8mwY16zPsyBhRet+ZGbj/ilgvGmtZ21qZZ/FU\n0pJFJIVLM3l49Onr5uIt5+hCWKwHlgE0nGpjKLR3cMg=\n-----END CERTIFICATE REQUEST-----"

export function test_duplicate_attributes_csr(mutable t: &testing::T) {
    let (b, _) = pem::decode(DUP_ATT_CSR as [byte])
    if b == nil {
        t.common.fatalf("couldn't decode test CSR")
    }
    let (_, err) = parse_certificate_request(b.bytes)
    if err != nil {
        t.common.fatal("ParseCertificateRequest should succeed when parsing CSR with duplicate attributes")
    }
}

export function test_certificate_oid_policies_godebug(mutable t: &testing::T) {
    t.setenv("GODEBUG", "x509usepolicies=0")
    let mutable template = Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "Cert" },
        not_before: time::unix(1000, 0),
        not_after: time::unix(100000, 0),
        policy_identifiers: [[1, 2, 3]],
    }
    let expect_policy_identifiers: [asn1::ObjectIdentifier] = [[1, 2, 3]]
    let expect_policies: [OID] = [must_new_oid_from_ints([1, 2, 3])]
    let (cert_der, mutable err) = create_certificate(rand::reader, &template, &template, rsa_private_key.public(), rsa_private_key)
    if err != nil {
        t.common.fatalf("CreateCertificate() unexpected error: %v", err)
    }
    let mutable cert: &Certificate = nil
    (cert, err) = parse_certificate(cert_der)
    if err != nil {
        t.common.fatalf("ParseCertificate() unexpected error: %v", err)
    }
    if not slices::equal_func(cert.policy_identifiers, expect_policy_identifiers, slices::equal) {
        t.common.errorf("cert.PolicyIdentifiers = %v, want: %v", cert.policy_identifiers, expect_policy_identifiers)
    }
    if not slices::equal_func(cert.policies, expect_policies, OID::equal) {
        t.common.errorf("cert.Policies = %v, want: %v", cert.policies, expect_policies)
    }
}

export function test_certificate_policies(mutable t: &testing::T) {
    if x509usepolicies.value() == "0" {
        t.common.skip("test relies on default x509usepolicies GODEBUG")
    }
    let mutable template = Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "Cert" },
        not_before: time::unix(1000, 0),
        not_after: time::unix(100000, 0),
        policy_identifiers: [[1, 2, 3]],
        policies: [must_new_oid_from_ints([1, 2, math::MAX_UINT32 + 1])],
    }
    let mutable expect_policies: [OID] = [must_new_oid_from_ints([1, 2, math::MAX_UINT32 + 1])]
    let (mutable cert_der, mutable err) = create_certificate(rand::reader, &template, &template, rsa_private_key.public(), rsa_private_key)
    if err != nil {
        t.common.fatalf("CreateCertificate() unexpected error: %v", err)
    }
    let mutable cert: &Certificate = nil
    (cert, err) = parse_certificate(cert_der)
    if err != nil {
        t.common.fatalf("ParseCertificate() unexpected error: %v", err)
    }
    if not slices::equal_func(cert.policies, expect_policies, OID::equal) {
        t.common.errorf("cert.Policies = %v, want: %v", cert.policies, expect_policies)
    }
    t.setenv("GODEBUG", "x509usepolicies=1")
    expect_policies = [must_new_oid_from_ints([1, 2, math::MAX_UINT32 + 1])]
    (cert_der, err) = create_certificate(rand::reader, &template, &template, rsa_private_key.public(), rsa_private_key)
    if err != nil {
        t.common.fatalf("CreateCertificate() unexpected error: %v", err)
    }
    (cert, err) = parse_certificate(cert_der)
    if err != nil {
        t.common.fatalf("ParseCertificate() unexpected error: %v", err)
    }
    if not slices::equal_func(cert.policies, expect_policies, OID::equal) {
        t.common.errorf("cert.Policies = %v, want: %v", cert.policies, expect_policies)
    }
}

export function test_gob(mutable t: &testing::T) {
    let cert = &Certificate {}
    let err = gob::new_encoder(io::discard).encode(cert)
    if err != nil {
        t.common.fatal(err)
    }
}

export function test_reject_critical_aki(mutable t: &testing::T) {
    let mutable template = Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "Cert" },
        not_before: time::unix(1000, 0),
        not_after: time::unix(100000, 0),
        extra_extensions: [pkix::Extension { id: [2, 5, 29, 35], critical: true, value: [1, 2, 3] }],
    }
    let (cert_der, mutable err) = create_certificate(rand::reader, &template, &template, rsa_private_key.public(), rsa_private_key)
    if err != nil {
        t.common.fatalf("CreateCertificate() unexpected error: %v", err)
    }
    let expected_err = "x509: authority key identifier incorrectly marked critical"
    (_, err) = parse_certificate(cert_der)
    if err == nil or err.error() != expected_err {
        t.common.fatalf("ParseCertificate() unexpected error: %v, want: %s", err, expected_err)
    }
}

export function test_reject_critical_aia(mutable t: &testing::T) {
    let mutable template = Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "Cert" },
        not_before: time::unix(1000, 0),
        not_after: time::unix(100000, 0),
        extra_extensions: [pkix::Extension { id: [1, 3, 6, 1, 5, 5, 7, 1, 1], critical: true, value: [1, 2, 3] }],
    }
    let (cert_der, mutable err) = create_certificate(rand::reader, &template, &template, rsa_private_key.public(), rsa_private_key)
    if err != nil {
        t.common.fatalf("CreateCertificate() unexpected error: %v", err)
    }
    let expected_err = "x509: authority info access incorrectly marked critical"
    (_, err) = parse_certificate(cert_der)
    if err == nil or err.error() != expected_err {
        t.common.fatalf("ParseCertificate() unexpected error: %v, want: %s", err, expected_err)
    }
}

export function test_reject_critical_ski(mutable t: &testing::T) {
    let mutable template = Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "Cert" },
        not_before: time::unix(1000, 0),
        not_after: time::unix(100000, 0),
        extra_extensions: [pkix::Extension { id: [2, 5, 29, 14], critical: true, value: [1, 2, 3] }],
    }
    let (cert_der, mutable err) = create_certificate(rand::reader, &template, &template, rsa_private_key.public(), rsa_private_key)
    if err != nil {
        t.common.fatalf("CreateCertificate() unexpected error: %v", err)
    }
    let expected_err = "x509: subject key identifier incorrectly marked critical"
    (_, err) = parse_certificate(cert_der)
    if err == nil or err.error() != expected_err {
        t.common.fatalf("ParseCertificate() unexpected error: %v, want: %s", err, expected_err)
    }
}

struct MessageSigner {}

export function (ms: &MessageSigner).public() -> crypto::PublicKey {
    return rsa_private_key.public()
}

export function (ms: &MessageSigner).sign(rand: io::Reader, digest: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
    return (nil, errors::new("unimplemented"))
}

export function (ms: &MessageSigner).sign_message(rand: io::Reader, msg: [byte], opts: crypto::SignerOpts) -> ([byte], Error) {
    {
        let (_, ok) = try_as<&rsa::PSSOptions>(opts)
        if ok {
            return (nil, errors::new("PSSOptions passed instead of hash"))
        }
    }
    let h = opts.hash_func().new()
    h.write(msg)
    let tbs = h.sum(nil)
    return rsa::sign_pkcs1v15(rand, rsa_private_key, opts.hash_func(), tbs)
}

export function test_message_signer(mutable t: &testing::T) {
    let mutable template = Certificate {
        signature_algorithm: SHA256_WITH_RSA,
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "Cert" },
        not_before: time::unix(1000, 0),
        not_after: time::unix(100000, 0),
        basic_constraints_valid: true,
        is_ca: true,
    }
    let (cert_der, mutable err) = create_certificate(rand::reader, &template, &template, rsa_private_key.public(), &MessageSigner {})
    if err != nil {
        t.common.fatalf("CreateCertificate failed: %s", err)
    }
    let mutable cert: &Certificate = nil
    (cert, err) = parse_certificate(cert_der)
    if err != nil {
        t.common.fatalf("ParseCertificate failed: %s", err)
    }
    {
        let err = cert.check_signature_from(cert)
        if err != nil {
            t.common.fatalf("CheckSignatureFrom failed: %s", err)
        }
    }
}

export function test_create_certificate_negative_max_path_length(mutable t: &testing::T) {
    let mutable template = Certificate {
        serial_number: big::new_int(1),
        subject: pkix::Name { common_name: "TEST" },
        not_before: time::unix(1000, 0),
        not_after: time::unix(100000, 0),
        basic_constraints_valid: true,
        is_ca: true,
        max_path_len: -1,
    }
    let (_, mutable err) = create_certificate(rand::reader, &template, &template, rsa_private_key.public(), rsa_private_key)
    if err != nil {
        t.common.fatalf("CreateCertificate() unexpected error: %v", err)
    }
    template.max_path_len = -2
    (_, err) = create_certificate(rand::reader, &template, &template, rsa_private_key.public(), rsa_private_key)
    if err == nil or err.error() != "x509: invalid MaxPathLen, must be greater or equal to -1" {
        t.common.fatalf("CreateCertificate() = %v; want = \"x509: invalid MaxPathLen, must be greater or equal to -1\"", err)
    }
}

export function test_ekuoids(mutable t: &testing::T) {
    for eku in ext_key_usage_oi_ds {
        let oid = eku.ext_key_usage.oid()
        if not oid.equal_asn1_oid(eku.oid) {
            t.common.errorf("extKeyUsage %v: expected OID %v, got %v", eku.ext_key_usage, eku.oid, oid)
        }
    }
}

export function test_mldsa(mutable t: &testing::T) {
    cryptotest::must_minimum_fips140_module_version(t, "v1.26.0")
    t.run("ML-DSA-44", function(t: &testing::T) {
        test_mldsa_inner(t, rfc9881_example_private_key_mldsa44, rfc9881_example_public_key_mldsa44, rfc9881_example_certificate_mldsa44)
    })
    t.run("ML-DSA-65", function(t: &testing::T) {
        test_mldsa_inner(t, rfc9881_example_private_key_mldsa65, rfc9881_example_public_key_mldsa65, rfc9881_example_certificate_mldsa65)
    })
    t.run("ML-DSA-87", function(t: &testing::T) {
        test_mldsa_inner(t, rfc9881_example_private_key_mldsa87, rfc9881_example_public_key_mldsa87, rfc9881_example_certificate_mldsa87)
    })
    let (mutable key, mutable err) = parse_pkcs8_private_key(pem_decode(t, rfc9881_example_private_key_mldsa44_expanded))
    if key != nil or err == nil or not strings::contains(err.error(), "supported") {
        t.common.fatalf("ParsePKCS8PrivateKey should fail when parsing expanded ML-DSA-44 private key: got key %v, err %v", key, err)
    }
    (key, err) = parse_pkcs8_private_key(pem_decode(t, rfc9881_example_private_key_mldsa44_both))
    if key != nil or err == nil or not strings::contains(err.error(), "openssl") {
        t.common.fatalf("ParsePKCS8PrivateKey should fail when parsing ML-DSA-44 private key with both seed and expanded: got key %v, err %v", key, err)
    }
}

function test_mldsa_inner(mutable t: &testing::T, private_key_pem: string, public_key_pem: string, cert_pem: string) {
    let (priv_key, mutable err) = parse_pkcs8_private_key(pem_decode(t, private_key_pem))
    if err != nil {
        t.common.fatalf("ParsePKCS8PrivateKey failed: %s", err)
    }
    {
        let (_, ok) = try_as<&mldsa::PrivateKey>(priv_key)
        if not ok {
            t.common.fatalf("ParsePKCS8PrivateKey returned wrong type: got %T, want *mldsa.PrivateKey", priv_key)
        }
    }
    if hex::encode_to_string((assert_as<&mldsa::PrivateKey>(priv_key)).bytes()) != "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f" {
        t.common.fatal("ParsePKCS8PrivateKey returned wrong private key value")
    }
    let mutable got: [byte] = nil
    (got, err) = marshal_pkcs8_private_key(priv_key)
    if err != nil {
        t.common.fatalf("MarshalPKCS8PrivateKey failed: %s", err)
    }
    if not bytes::equal(got, pem_decode(t, private_key_pem)) {
        t.common.fatal("MarshalPKCS8PrivateKey did not return original DER bytes")
    }
    let mutable pub_key: any = nil
    (pub_key, err) = parse_pkix_public_key(pem_decode(t, public_key_pem))
    if err != nil {
        t.common.fatalf("ParsePKIXPublicKey failed: %s", err)
    }
    {
        let (_, ok) = try_as<&mldsa::PublicKey>(pub_key)
        if not ok {
            t.common.fatalf("ParsePKIXPublicKey returned wrong type: got %T, want *mldsa.PublicKey", pub_key)
        }
    }
    if not (assert_as<&mldsa::PublicKey>(pub_key)).equal((assert_as<&mldsa::PrivateKey>(priv_key)).public_key()) {
        t.common.fatal("ParsePKIXPublicKey returned public key that does not match private key")
    }
    (got, err) = marshal_pkix_public_key(pub_key)
    if err != nil {
        t.common.fatalf("MarshalPKIXPublicKey failed: %s", err)
    }
    if not bytes::equal(got, pem_decode(t, public_key_pem)) {
        t.common.fatal("MarshalPKIXPublicKey did not return original DER bytes")
    }
    let mutable cert: &Certificate = nil
    (cert, err) = parse_certificate(pem_decode(t, cert_pem))
    if err != nil {
        t.common.fatalf("ParseCertificate failed: %s", err)
    }
    if not (assert_as<&mldsa::PublicKey>(cert.public_key)).equal((assert_as<&mldsa::PrivateKey>(priv_key)).public_key()) {
        t.common.fatal("ParseCertificate returned certificate with public key that does not match private key")
    }
    if cert.public_key_algorithm != MLDSA {
        t.common.fatalf("ParseCertificate returned certificate with wrong public key algorithm: got %v, want MLDSA", cert.public_key_algorithm)
    }
    when (assert_as<&mldsa::PublicKey>(pub_key)).parameters() is {
        mldsa::mldsa44() => {
            if cert.signature_algorithm != MLDSA44 {
                t.common.fatalf("ParseCertificate returned certificate with wrong signature algorithm: got %v, want MLDSA44", cert.signature_algorithm)
            }
        }
        mldsa::mldsa65() => {
            if cert.signature_algorithm != MLDSA65 {
                t.common.fatalf("ParseCertificate returned certificate with wrong signature algorithm: got %v, want MLDSA65", cert.signature_algorithm)
            }
        }
        mldsa::mldsa87() => {
            if cert.signature_algorithm != MLDSA87 {
                t.common.fatalf("ParseCertificate returned certificate with wrong signature algorithm: got %v, want MLDSA87", cert.signature_algorithm)
            }
        }
        _ => {
            t.common.fatal("ParseCertificate returned certificate with unknown MLDSA parameters")
        }
    }
    {
        let err = cert.check_signature_from(cert)
        if err != nil {
            t.common.fatalf("CheckSignatureFrom failed: %s", err)
        }
    }
    (got, err) = create_certificate(rand::reader, cert, cert, (assert_as<&mldsa::PrivateKey>(priv_key)).public_key(), priv_key)
    if err != nil {
        t.common.fatalf("CreateCertificate failed: %s", err)
    }
    let mutable cert2: &Certificate = nil
    (cert2, err) = parse_certificate(got)
    if err != nil {
        t.common.fatalf("ParseCertificate failed: %s", err)
    }
    if not (assert_as<&mldsa::PublicKey>(cert2.public_key)).equal((assert_as<&mldsa::PrivateKey>(priv_key)).public_key()) {
        t.common.fatal("ParseCertificate returned certificate with public key that does not match private key")
    }
    if cert2.signature_algorithm != cert.signature_algorithm {
        t.common.fatalf("ParseCertificate returned certificate with wrong signature algorithm: got %v, want %v", cert2.signature_algorithm, cert.signature_algorithm)
    }
    {
        let err = cert2.check_signature_from(cert2)
        if err != nil {
            t.common.fatalf("CheckSignatureFrom failed: %s", err)
        }
    }
    let msg = "test message" as [byte]
    let mutable sig: [byte] = nil
    (sig, err) = (assert_as<&mldsa::PrivateKey>(priv_key)).sign(rand::reader, msg, 0 as crypto::Hash)
    if err != nil {
        t.common.fatalf("Sign failed: %s", err)
    }
    let cert_params = (assert_as<&mldsa::PublicKey>(cert.public_key)).parameters()
    for tc in [struct { algo: SignatureAlgorithm, params: mldsa::Parameters, name: string } { algo: MLDSA44, params: mldsa::mldsa44(), name: "ML-DSA-44" }, struct { algo: SignatureAlgorithm, params: mldsa::Parameters, name: string } { algo: MLDSA65, params: mldsa::mldsa65(), name: "ML-DSA-65" }, struct { algo: SignatureAlgorithm, params: mldsa::Parameters, name: string } { algo: MLDSA87, params: mldsa::mldsa87(), name: "ML-DSA-87" }] {
        let err = cert.check_signature(tc.algo, msg, sig)
        if tc.params == cert_params {
            if err != nil {
                t.common.errorf("CheckSignature(%v): got %v, want nil", tc.algo, err)
            }
        } else {
            if err == nil or not strings::contains(err.error(), tc.name) {
                t.common.errorf("CheckSignature(%v) on %v key: got %v, want parameter mismatch error mentioning %v", tc.algo, cert_params, err, tc.name)
            }
        }
    }
}

function pem_decode(mutable t: &testing::T, pem_str: string) -> [byte] {
    let (b, _) = pem::decode(pem_str as [byte])
    if b == nil {
        t.common.fatalf("couldn't decode PEM string")
    }
    return b.bytes
}

let rfc9881_example_private_key_mldsa44 = testing_key("\n-----BEGIN TESTING KEY-----\nMDQCAQAwCwYJYIZIAWUDBAMRBCKAIAABAgMEBQYHCAkKCwwNDg8QERITFBUWFxgZ\nGhscHR4f\n-----END TESTING KEY-----\n")

let rfc9881_example_private_key_mldsa44_expanded = testing_key("\n-----BEGIN TESTING KEY-----\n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\n-----END TESTING KEY-----\n")

let rfc9881_example_private_key_mldsa44_both = testing_key("\n-----BEGIN TESTING KEY-----\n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\n-----END TESTING KEY-----\n")

let rfc9881_example_private_key_mldsa65 = testing_key("\n-----BEGIN TESTING KEY-----\nMDQCAQAwCwYJYIZIAWUDBAMSBCKAIAABAgMEBQYHCAkKCwwNDg8QERITFBUWFxgZ\nGhscHR4f\n-----END TESTING KEY-----\n")

let rfc9881_example_private_key_mldsa87 = testing_key("\n-----BEGIN TESTING KEY-----\nMDQCAQAwCwYJYIZIAWUDBAMTBCKAIAABAgMEBQYHCAkKCwwNDg8QERITFBUWFxgZ\nGhscHR4f\n-----END TESTING KEY-----\n")

let rfc9881_example_public_key_mldsa44 = "\n-----BEGIN PUBLIC KEY-----\nMIIFMjALBglghkgBZQMEAxEDggUhANeytHJUquDbReeTDUqY0sl9jxOX0Xidr6Fw\nJLMW6b7JT8mUbULxm3mnQTu6oz5xSctC7VEVaTrAQfrLmIretf4OHYYxGEmVtZLD\nl9IpTi4U+QqkFLo4JomaxD9MzKy8JumoMrlRGNXLQzy++WYLABOOCBf2HnYsonTD\natVU6yKqwRYuSrAay6HjjE79j4C2WzM9D3LlXf5xzpweu5iJ58VhBsD9c4A6Kuz+\nr97XqjyyztpU0SvYzTanjPl1lDtHq9JeiArEUuV0LtHo0agq+oblkMdYwVrk0oQN\nkryhpQkPQElll/yn2LlRPxob2m6VCqqY3kZ1B9Sk9aTwWZIWWCw1cvYu2okFqzWB\nZwxKAnd6M+DKcpX9j0/20aCjp2g9ZfX19/xg2gI+gmxfkhRMAvfRuhB1mHVT6pNn\n/NdtmQt/qZzUWv24g21D5Fn1GH3wWEeXCaAepoNZNfpwRgmQzT3BukAbqUurHd5B\nrGerMxncrKBgSNTE7vJ+4TqcF9BTj0MPLWQtwkFWYN54h32NirxyUjl4wELkKF9D\nGYRsRBJiQpdoRMEOVWuiFbWnGeWdDGsqltOYWQcf3MLN51JKe+2uVOhbMY6FTo/i\nsvPt+slxkSgnCq/R5QRMOk/a/Z/zH5B4S46ORZYUSg2vWGUR09mWK56pWvGXtOX8\nYPKx7RXeOlvvX4m9x52RBR2bKBbnT6VFMe/cHL501EiFf0drzVjyHAtlOzt2pOB2\nplWaMCcYVVzGP3SFmqurkl8COGHKjND3utsocfZ9VTJtdFETWtRfShumkRj7ssij\nDuyTku8/l3Bmya3VxxDMZHsVFNIX2VjHAXw+kP0gwE5nS5BIbpNwoxoAHTL0c5ee\nSQZ0nn5Hf6C3RQj4pfI3gxK4PCW9OIygsP/3R4uvQrcWZ+2qyXxGsSlkPlhuWwVa\nDCEZRtTzbmdb7Vhg+gQqMV2YJhZNapI3w1pfv0lUkKW9TfJIuVxKrneEtgVnMWas\nQkW1tLCCoJ6TI+YvIHjFt2eDRG3v1zatOjcC1JsImESQCmGDM5e8RBmzDXqXoLOH\nwZEUdMTUG1PjKpd6y28Op122W7OeWecB52lX3vby1EVZwxp3EitSBOO1whnxaIsU\n7QvAuAGz5ugtzUPpwOn0F0TNmBW9G8iCDYuxI/BPrNGxtoXdWisbjbvz7ZM2cPCV\noYC08ZLQixC4+rvfzCskUY4y7qCl4MkEyoRHgAg/OwzS0Li2r2e8NVuUlAJdx7Cn\nj6gOOi2/61EyiFHWB4GY6Uk2Ua54fsAlH5Irow6fUd9iptcnhM890gU5MXbfoySl\nEr2Ulwo23TSlFKhnkfDrNvAUWwmrZGUbSgMTsplhGiocSIkWJ1mHaKMRQGC6RENI\nbfUVIqHOiLMJhcIW+ObtF43VZ7MEoNTK+6iCooNC8XqaomrljbYwCD0sNY/fVmw/\nXWKkKFZ7yeqM6VyqDzVHSwv6jzOaJQq0388gg76O77wQVeGP4VNw7ssmBWbYP/Br\nIRquxDyim1TM0A+IFaJGXvC0ZRXMfkHzEk8J7/9zkwmrWLKaFFmgC85QOOk4yWeP\ncusOTuX9quZtn4Vz/Jf8QrSVn0v4th14Qz6GsDNdbpGRxNi/SHs5BcEIz9asJLDO\nt9y3z1H4TQ7Wh7lerrHFM8BvDZcCPZKnCCWDe1m6bLfU5WsKh8IDhiro8xW6WSXo\n7e+meTaaIgJ2YVHxapZfn4Hs52zAcLVYaeTbl4TPBcgwsyQsgxI=\n-----END PUBLIC KEY-----\n"

let rfc9881_example_public_key_mldsa65 = "\n-----BEGIN PUBLIC KEY-----\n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\nHgLy6ERP\n-----END PUBLIC KEY-----\n"

let rfc9881_example_public_key_mldsa87 = "\n-----BEGIN PUBLIC KEY-----\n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\n5VvgYiIvi6kKl0BzMmsxISrs4KNKYA==\n-----END PUBLIC KEY-----\n"

let rfc9881_example_certificate_mldsa44 = "\n-----BEGIN CERTIFICATE-----\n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\nAAAAABcmOEM=\n-----END CERTIFICATE-----\n"

let rfc9881_example_certificate_mldsa65 = "\n-----BEGIN CERTIFICATE-----\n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\nIA==\n-----END CERTIFICATE-----\n"

let rfc9881_example_certificate_mldsa87 = "\n-----BEGIN CERTIFICATE-----\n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\n-----END CERTIFICATE-----\n"

const IPV4_MAPPED_SAN_CERT = "308201a33082010ca003020102020101300d06092a864886f70d01010b05003000301e170d3236303431393135353233345a170d3236303432313135353233345a300030819f300d06092a864886f70d010101050003818d0030818902818100b1a1e0945b9289c4d3f1329f8a982c4a2dcd59bfd372fb8085a9c517554607ebd2f7990eef216ac9f4605f71a03b04f42a5255b158cf8e0844191f5119348baa44c35056e20609bcf9510f30ead4b481c81d7865fb27b8e0090e112b717f3ee08cdfc4012da1f1f7cf2a1bc34c73a54a12b06372d09714742dd7895eadde4aa50203010001a32d302b30290603551d110101ff041f301d82096c6f63616c686f7374871000000000000000000000ffffc0000201300d06092a864886f70d01010b0500038181002d2cdad074598049ad1c119711adbb0616495c5f27eb22e0df54fe9b35c3c4d379e27bf65b47c4ecd46eda09019dd0e57311ce13cd88a0fbff0d056a39ab69c6665303fd1e754777d86b57d12491be9f9200b4067ca1d5fc1988c3f09a4fe950c69e924b7bfd167b4c38ead525471ba9b1852ba6f5d783c4ca34a93aa70c23bf"

const IPV4_MAPPED_CONSTRAINT_CERT = "308201c23082012ba003020102020101300d06092a864886f70d01010b05003000301e170d3236303431393135333435315a170d3236303432313135333435315a300030819f300d06092a864886f70d010101050003818d0030818902818100b1a1e0945b9289c4d3f1329f8a982c4a2dcd59bfd372fb8085a9c517554607ebd2f7990eef216ac9f4605f71a03b04f42a5255b158cf8e0844191f5119348baa44c35056e20609bcf9510f30ead4b481c81d7865fb27b8e0090e112b717f3ee08cdfc4012da1f1f7cf2a1bc34c73a54a12b06372d09714742dd7895eadde4aa50203010001a34c304a30170603551d110101ff040d300b82096c6f63616c686f7374302f0603551d1e04283026a1243022872000000000000000000000ffffc0000201ffffffffffffffffffffffffffffffff300d06092a864886f70d01010b050003818100973c4ba96f538b2fbd38a71be95e9953777b949f93ea6e4de09aeef6d19bb20cf07daf2896d4662f22ca8cfb239df6ab723b8cb0b80486ff1242124b61d5eca92824aa8cc2b8bf58e2a237cbf4db43ebfd01c4960dc546f5e139612db0059c9c413c565facc191af601ef968c17acd9476e5393778656c51a0979d66508e77e6"

export function test_i_pv4_mapped_i_ps_parse(mutable t: &testing::T) {
    for tc in [struct { name: string, der: string } { name: "SAN", der: IPV4_MAPPED_SAN_CERT }, struct { name: string, der: string } { name: "constraint", der: IPV4_MAPPED_CONSTRAINT_CERT }] {
        t.run(tc.name, function(mutable t: &testing::T) {
            let (der, mutable err) = hex::decode_string(tc.der)
            if err != nil {
                t.common.fatalf("hex.DecodeString() unexpected error: %v", err)
            }
            let expected_err_suffix = "IPv4-mapped IPv6 address"
            (_, err) = parse_certificate(der)
            if err == nil {
                t.common.fatal("expected error when parsing certificate containing IPv4-mapped IPv6 address")
            } else if not strings::contains(err.error(), expected_err_suffix) {
                t.common.fatalf("unexpected error: %v, want suffix: %s", err, expected_err_suffix)
            }
        })
    }
}

export function test_i_pv4_mapped_i_ps_san_create(mutable t: &testing::T) {
    let mutable tmpl = Certificate {
        serial_number: big::new_int(1),
        not_before: time::now().add(-24 * time::HOUR),
        not_after: time::now().add(24 * time::HOUR),
        dns_names: ["localhost"],
        ip_addresses: [net::parse_ip("::ffff:192.0.2.1")],
    }
    let (der, mutable err) = create_certificate(rand::reader, &tmpl, &tmpl, rsa_private_key.public(), rsa_private_key)
    if err != nil {
        t.common.fatalf("unexpected error creating certificate: %v", err)
    }
    let mutable cert: &Certificate = nil
    (cert, err) = parse_certificate(der)
    if err != nil {
        t.common.fatalf("unexpected error parsing certificate: %v", err)
    }
    if cert.ip_addresses.length() != 1 {
        t.common.fatalf("unexpected number of IP addresses in parsed certificate, got %d, want 1", cert.ip_addresses.length())
    }
    if cert.ip_addresses[0].length() != net::I_PV4LEN {
        t.common.fatalf("unexpected IP address length in parsed certificate, got %d, want %d", cert.ip_addresses[0].length(), net::I_PV4LEN)
    }
}

export function test_i_pv4_mapped_i_ps_constraint_create(mutable t: &testing::T) {
    let (_, mapped_network, _) = net::parse_cidr("::ffff:192.0.2.1/128")
    let mutable tmpl = Certificate {
        serial_number: big::new_int(1),
        not_before: time::now().add(-24 * time::HOUR),
        not_after: time::now().add(24 * time::HOUR),
        dns_names: ["localhost"],
        permitted_ip_ranges: [mapped_network],
    }
    let (_, err) = create_certificate(rand::reader, &tmpl, &tmpl, rsa_private_key.public(), rsa_private_key)
    if err == nil {
        t.common.fatalf("unexpected success creating certificate with IPv4-mapped IPv6 address constraint")
    }
}
