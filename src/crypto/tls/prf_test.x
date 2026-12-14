// Copyright 2009 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/prf_test.go
module tls

import encoding.hex
import testing

struct TestSplitPreMasterSecretTest {
    in: string,
    out1: string,
    out2: string,
}

let test_split_pre_master_secret_tests: [TestSplitPreMasterSecretTest] = [
    TestSplitPreMasterSecretTest { in: "", out1: "", out2: "" },
    TestSplitPreMasterSecretTest { in: "00", out1: "00", out2: "00" },
    TestSplitPreMasterSecretTest { in: "0011", out1: "00", out2: "11" },
    TestSplitPreMasterSecretTest { in: "001122", out1: "0011", out2: "1122" },
    TestSplitPreMasterSecretTest { in: "00112233", out1: "0011", out2: "2233" }
]

export function test_split_pre_master_secret(mutable t: &testing::T) {
    for (i, test) in test_split_pre_master_secret_tests {
        let (in, _) = hex::decode_string(test.in)
        let (out1, out2) = split_pre_master_secret(in)
        let s1 = hex::encode_to_string(out1)
        let s2 = hex::encode_to_string(out2)
        if s1 != test.out1 or s2 != test.out2 {
            t.common.errorf("#%d: got: (%s, %s) want: (%s, %s)", i, s1, s2, test.out1, test.out2)
        }
    }
}

struct TestKeysFromTest {
    version: uint16,
    suite: &CipherSuite_inner,
    pre_master_secret: string,
    client_random: string,
    server_random: string,
    master_secret: string,
    client_mac: string,
    server_mac: string,
    client_key: string,
    server_key: string,
    mac_len: integer,
    key_len: integer,
    context_keying_material: string,
    no_context_keying_material: string,
}

export function test_keys_from_pre_master_secret(mutable t: &testing::T) {
    for (i, test) in test_keys_from_tests {
        let (in, _) = hex::decode_string(test.pre_master_secret)
        let (client_random, _) = hex::decode_string(test.client_random)
        let (server_random, _) = hex::decode_string(test.server_random)
        let master_secret = master_from_pre_master_secret(test.version, test.suite, in, client_random, server_random)
        {
            let s = hex::encode_to_string(master_secret)
            if s != test.master_secret {
                t.common.errorf("#%d: bad master secret %s, want %s", i, s, test.master_secret)
                continue
            }
        }
        let (client_mac, server_mac, client_key, server_key, _, _) = keys_from_master_secret(test.version, test.suite, master_secret, client_random, server_random, test.mac_len, test.key_len, 0)
        let client_mac_string = hex::encode_to_string(client_mac)
        let server_mac_string = hex::encode_to_string(server_mac)
        let client_key_string = hex::encode_to_string(client_key)
        let server_key_string = hex::encode_to_string(server_key)
        if client_mac_string != test.client_mac or server_mac_string != test.server_mac or client_key_string != test.client_key or server_key_string != test.server_key {
            t.common.errorf("#%d: got: (%s, %s, %s, %s) want: (%s, %s, %s, %s)", i, client_mac_string, server_mac_string, client_key_string, server_key_string, test.client_mac, test.server_mac, test.client_key, test.server_key)
        }
        let ekm = ekm_from_master_secret(test.version, test.suite, master_secret, client_random, server_random)
        let (context_keying_material, mutable err) = ekm("label", "context" as [byte], 32)
        if err != nil {
            t.common.fatalf("ekmFromMasterSecret failed: %v", err)
        }
        let mutable no_context_keying_material: [byte] = nil
        (no_context_keying_material, err) = ekm("label", nil, 32)
        if err != nil {
            t.common.fatalf("ekmFromMasterSecret failed: %v", err)
        }
        if hex::encode_to_string(context_keying_material) != test.context_keying_material or hex::encode_to_string(no_context_keying_material) != test.no_context_keying_material {
            t.common.errorf("#%d: got keying material: (%s, %s) want: (%s, %s)", i, context_keying_material, no_context_keying_material, test.context_keying_material, test.no_context_keying_material)
        }
    }
}

// These test vectors were generated from GnuTLS using `gnutls-cli --insecure -d 9 `
let test_keys_from_tests: [TestKeysFromTest] = [TestKeysFromTest {
    version: VERSION_TLS10,
    suite: cipher_suite_by_id(TLS_RSA_WITH_RC4_128_SHA),
    pre_master_secret: "0302cac83ad4b1db3b9ab49ad05957de2a504a634a386fc600889321e1a971f57479466830ac3e6f468e87f5385fa0c5",
    client_random: "4ae66303755184a3917fcb44880605fcc53baa01912b22ed94473fc69cebd558",
    server_random: "4ae663020ec16e6bb5130be918cfcafd4d765979a3136a5d50c593446e4e44db",
    master_secret: "3d851bab6e5556e959a16bc36d66cfae32f672bfa9ecdef6096cbb1b23472df1da63dbbd9827606413221d149ed08ceb",
    client_mac: "805aaa19b3d2c0a0759a4b6c9959890e08480119",
    server_mac: "2d22f9fe519c075c16448305ceee209fc24ad109",
    client_key: "d50b5771244f850cd8117a9ccafe2cf1",
    server_key: "e076e33206b30507a85c32855acd0919",
    mac_len: 20,
    key_len: 16,
    context_keying_material: "4d1bb6fc278c37d27aa6e2a13c2e079095d143272c2aa939da33d88c1c0cec22",
    no_context_keying_material: "93fba89599b6321ae538e27c6548ceb8b46821864318f5190d64a375e5d69d41",
}, TestKeysFromTest {
    version: VERSION_TLS10,
    suite: cipher_suite_by_id(TLS_RSA_WITH_RC4_128_SHA),
    pre_master_secret: "03023f7527316bc12cbcd69e4b9e8275d62c028f27e65c745cfcddc7ce01bd3570a111378b63848127f1c36e5f9e4890",
    client_random: "4ae66364b5ea56b20ce4e25555aed2d7e67f42788dd03f3fee4adae0459ab106",
    server_random: "4ae66363ab815cbf6a248b87d6b556184e945e9b97fbdf247858b0bdafacfa1c",
    master_secret: "7d64be7c80c59b740200b4b9c26d0baaa1c5ae56705acbcf2307fe62beb4728c19392c83f20483801cce022c77645460",
    client_mac: "97742ed60a0554ca13f04f97ee193177b971e3b0",
    server_mac: "37068751700400e03a8477a5c7eec0813ab9e0dc",
    client_key: "207cddbc600d2a200abac6502053ee5c",
    server_key: "df3f94f6e1eacc753b815fe16055cd43",
    mac_len: 20,
    key_len: 16,
    context_keying_material: "2c9f8961a72b97cbe76553b5f954caf8294fc6360ef995ac1256fe9516d0ce7f",
    no_context_keying_material: "274f19c10291d188857ad8878e2119f5aa437d4da556601cf1337aff23154016",
}, TestKeysFromTest {
    version: VERSION_TLS10,
    suite: cipher_suite_by_id(TLS_RSA_WITH_RC4_128_SHA),
    pre_master_secret: "832d515f1d61eebb2be56ba0ef79879efb9b527504abb386fb4310ed5d0e3b1f220d3bb6b455033a2773e6d8bdf951d278a187482b400d45deb88a5d5a6bb7d6a7a1decc04eb9ef0642876cd4a82d374d3b6ff35f0351dc5d411104de431375355addc39bfb1f6329fb163b0bc298d658338930d07d313cd980a7e3d9196cac1",
    client_random: "4ae663b2ee389c0de147c509d8f18f5052afc4aaf9699efe8cb05ece883d3a5e",
    server_random: "4ae664d503fd4cff50cfc1fb8fc606580f87b0fcdac9554ba0e01d785bdf278e",
    master_secret: "1aff2e7a2c4279d0126f57a65a77a8d9d0087cf2733366699bec27eb53d5740705a8574bb1acc2abbe90e44f0dd28d6c",
    client_mac: "3c7647c93c1379a31a609542aa44e7f117a70085",
    server_mac: "0d73102994be74a575a3ead8532590ca32a526d4",
    client_key: "ac7581b0b6c10d85bbd905ffbf36c65e",
    server_key: "ff07edde49682b45466bd2e39464b306",
    mac_len: 20,
    key_len: 16,
    context_keying_material: "678b0d43f607de35241dc7e9d1a7388a52c35033a1a0336d4d740060a6638fe2",
    no_context_keying_material: "f3b4ac743f015ef21d79978297a53da3e579ee047133f38c234d829c0f907dab",
}]
