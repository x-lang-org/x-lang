// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/key_schedule_test.go
module tls

import bytes
import crypto.internal.fips140.tls13
import crypto.sha256
import encoding.hex
import strings
import testing
import unicode

export function test_acvp_vectors(mutable t: &testing::T) {
    let psk = from_hex("56288B726C73829F7A3E47B103837C8139ACF552E7530C7A710B35ED41191698")
    let dhe = from_hex("EFFE9EC26AA29FD750DFA6A10B944D74071595B27EE88887D5E11C84590B5CC3")
    let hello_client_random = from_hex("E9137679E582BA7C1DB41CF725F86C6D09C8C05F297BAD9A65B552EAF524FDE4")
    let hello_server_random = from_hex("23ECCFD030790748C8F8D8A656FD98D717F1B62AF3712F97211D2070B499F98A")
    let finished_client_random = from_hex("62A62FA75563ED4FDCAA0BC16567B314871C304ACF06B0FFC3F08C1797594D43")
    let finished_server_random = from_hex("C750EDA6696CD101B142BD79E00E6AC8C5F2C0ABC78DD64F4D991326659E9299")
    let client_early_traffic_secret = from_hex("3272189698C3594D18F58EFA3F12B638A249515099BE7A2FA9836BABE74F0111")
    let early_exporter_master_secret = from_hex("88E078F562CDC930219F6A5E98A1CE8C6E5F3DAC5AC516459A96F2EF8F114C66")
    let client_handshake_traffic_secret = from_hex("B32306C3CE9932C460A1FE6C0F060593974842036B96FA45049B7352E71C2AD2")
    let server_handshake_traffic_secret = from_hex("22787F8CA269D34BC549AC8BA19F2040938A3AA370D7CC9D60F720882B88D01B")
    let client_application_traffic_secret = from_hex("47D7EA08397B5871154B0FE85584BCC30A87C69E84D69B56007C5B21F76493BA")
    let server_application_traffic_secret = from_hex("EFBDB0C873C0480DA57307083839A8984BE25B9A8545E4FCA029940FE2800565")
    let exporter_master_secret = from_hex("8A43D787EE3804EAD4A2A5B32972F9896B696295645D7222E1FD081DDD939834")
    let resumption_master_secret = from_hex("5F4C961329C91044011ACBECB0B289282E0E3FED045CB3EA924DFFE5FE654B3D")
    let transcript = sha256::new()
    let mutable es = tls13::new_early_secret(sha256::new, psk)
    transcript.write(hello_client_random)
    {
        let got = es.client_early_traffic_secret(transcript)
        if not bytes::equal(got, client_early_traffic_secret) {
            t.common.errorf("clientEarlyTrafficSecret = %x, want %x", got, client_early_traffic_secret)
        }
    }
    {
        let got = tls13::testing_only_exporter_secret(es.early_exporter_master_secret(transcript))
        if not bytes::equal(got, early_exporter_master_secret) {
            t.common.errorf("earlyExporterMasterSecret = %x, want %x", got, early_exporter_master_secret)
        }
    }
    let mutable hs = es.handshake_secret(dhe)
    transcript.write(hello_server_random)
    {
        let got = hs.client_handshake_traffic_secret(transcript)
        if not bytes::equal(got, client_handshake_traffic_secret) {
            t.common.errorf("clientHandshakeTrafficSecret = %x, want %x", got, client_handshake_traffic_secret)
        }
    }
    {
        let got = hs.server_handshake_traffic_secret(transcript)
        if not bytes::equal(got, server_handshake_traffic_secret) {
            t.common.errorf("serverHandshakeTrafficSecret = %x, want %x", got, server_handshake_traffic_secret)
        }
    }
    let mutable ms = hs.master_secret()
    transcript.write(finished_server_random)
    {
        let got = ms.client_application_traffic_secret(transcript)
        if not bytes::equal(got, client_application_traffic_secret) {
            t.common.errorf("clientApplicationTrafficSecret = %x, want %x", got, client_application_traffic_secret)
        }
    }
    {
        let got = ms.server_application_traffic_secret(transcript)
        if not bytes::equal(got, server_application_traffic_secret) {
            t.common.errorf("serverApplicationTrafficSecret = %x, want %x", got, server_application_traffic_secret)
        }
    }
    {
        let got = tls13::testing_only_exporter_secret(ms.exporter_master_secret(transcript))
        if not bytes::equal(got, exporter_master_secret) {
            t.common.errorf("exporterMasterSecret = %x, want %x", got, exporter_master_secret)
        }
    }
    transcript.write(finished_client_random)
    {
        let got = ms.resumption_master_secret(transcript)
        if not bytes::equal(got, resumption_master_secret) {
            t.common.errorf("resumptionMasterSecret = %x, want %x", got, resumption_master_secret)
        }
    }
}

function parse_vector(mutable v: string) -> [byte] {
    v = strings::map(function(c: character) -> character {
        if unicode::is_space(c) {
            return -1
        }
        return c
    }, v)
    let parts = strings::split(v, ":")
    v = parts[parts.length() - 1]
    let (res, err) = hex::decode_string(v)
    if err != nil {
        panic(err)
    }
    return res
}

export function test_traffic_key(mutable t: &testing::T) {
    let traffic_secret = parse_vector("PRK (32 octets):  b6 7b 7d 69 0c c1 6c 4e 75 e5 42 13 cb 2d 37 b4\n\t\te9 c9 12 bc de d9 10 5d 42 be fd 59 d3 91 ad 38")
    let want_key = parse_vector("key expanded (16 octets):  3f ce 51 60 09 c2 17 27 d0 f2 e4 e8 6e\n\t\te4 03 bc")
    let want_iv = parse_vector("iv expanded (12 octets):  5d 31 3e b2 67 12 76 ee 13 00 0b 30")
    let mutable c = cipher_suites_tls13[0]
    let (got_key, got_iv) = c.traffic_key(traffic_secret)
    if not bytes::equal(got_key, want_key) {
        t.common.errorf("cipherSuiteTLS13.trafficKey() gotKey = % x, want % x", got_key, want_key)
    }
    if not bytes::equal(got_iv, want_iv) {
        t.common.errorf("cipherSuiteTLS13.trafficKey() gotIV = % x, want % x", got_iv, want_iv)
    }
}
