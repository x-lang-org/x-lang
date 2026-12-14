// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/internal/fips140test/sshkdf_test.go
module fipstest

import bytes
import crypto.internal.fips140.ssh
import crypto.sha256
import testing

export function test_sshacvp_vector(mutable t: &testing::T) {
    let k = decode_hex(t, "0000010100E534CD9780786AF19994DD68C3FD7FE1E1F77C3938B2005C49B080CF88A63A44079774A36F23BA4D73470CB318C30524854D2F36BAB9A45AD73DBB3BC5DD39A547F62BC921052E102E37F3DD0CD79A04EB46ACC14B823B326096A89E33E8846624188BB3C8F16B320E7BB8F5EB05F080DCEE244A445DBED3A9F3BA8C373D8BE62CDFE2FC5876F30F90F01F0A55E5251B23E0DBBFCFB1450715E329BB00FB222E850DDB11201460B8AEF3FC8965D3B6D3AFBB885A6C11F308F10211B82EA2028C7A84DD0BB8D5D6AC3A48D0C2B93609269C585E03889DB3621993E7F7C09A007FB6B5C06FFA532B0DBF11F71F740D9CD8FAD2532E21B9423BF3D85EE4E396BE32")
    let h = decode_hex(t, "8FB22F0864960DA5679FD377248E41C2D0390E5AB3BB7955A3B6C588FB75B20D")
    let session_id = decode_hex(t, "269A512E7B560E13396E0F3F56BDA730E23EE122EE6D59C91C58FB07872BCCCC")
    let initial_iv_client = decode_hex(t, "82321D9FE2ACD958D3F55F4D3FF5C79D")
    let initial_iv_server = decode_hex(t, "03F336F61311770BD5346B41E04CDB1F")
    let encryption_key_client = decode_hex(t, "20E55008D0120C400F42E5D2E148AB75")
    let encryption_key_server = decode_hex(t, "8BF4DEBEC96F4ADBBE5BB43828D56E6D")
    let integrity_key_client = decode_hex(t, "15F53BCCE2645D0AD1C539C09BF9054AA3A4B10B71E96B9E3A15672405341BB5")
    let integrity_key_server = decode_hex(t, "00BB773FD63AC7B7281A7B54C130CCAD363EE8928104E67CA5A3211EE3BBAB93")
    let (got_iv_client, got_key_client, got_integrity_client) = ssh::keys(sha256::new, ssh::client_keys, k, h, session_id, 16, 16, 32)
    let (got_iv_server, got_key_server, got_integrity_server) = ssh::keys(sha256::new, ssh::server_keys, k, h, session_id, 16, 16, 32)
    if not bytes::equal(got_iv_client, initial_iv_client) {
        t.common.errorf("got IV client %x, want %x", got_iv_client, initial_iv_client)
    }
    if not bytes::equal(got_key_client, encryption_key_client) {
        t.common.errorf("got key client %x, want %x", got_key_client, encryption_key_client)
    }
    if not bytes::equal(got_integrity_client, integrity_key_client) {
        t.common.errorf("got integrity key client %x, want %x", got_integrity_client, integrity_key_client)
    }
    if not bytes::equal(got_iv_server, initial_iv_server) {
        t.common.errorf("got IV server %x, want %x", got_iv_server, initial_iv_server)
    }
    if not bytes::equal(got_key_server, encryption_key_server) {
        t.common.errorf("got key server %x, want %x", got_key_server, encryption_key_server)
    }
    if not bytes::equal(got_integrity_server, integrity_key_server) {
        t.common.errorf("got integrity key server %x, want %x", got_integrity_server, integrity_key_server)
    }
}
