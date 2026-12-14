// Copyright 2010 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/crypto/tls/conn_test.go
module tls

import bytes
import io
import net
import testing
import time

export function test_round_up(mutable t: &testing::T) {
    if round_up(0, 16) != 0 or round_up(1, 16) != 16 or round_up(15, 16) != 16 or round_up(16, 16) != 16 or round_up(17, 16) != 32 {
        t.common.error("roundUp broken")
    }
}

// will be initialized with {0, 255, 255, ..., 255}
let mutable padding255_bad = ([byte; 256])::zero()

// will be initialized with {255, 255, 255, ..., 255}
let mutable padding255_good: [byte; 256] = [255]

let padding_tests: [struct { in: [byte], good: boolean, expected_len: integer }] = [
    struct { in: [byte], good: boolean, expected_len: integer } { in: [1, 2, 3, 4, 0], good: true, expected_len: 4 },
    struct { in: [byte], good: boolean, expected_len: integer } { in: [1, 2, 3, 4, 0, 1], good: false, expected_len: 0 },
    struct { in: [byte], good: boolean, expected_len: integer } { in: [1, 2, 3, 4, 99, 99], good: false, expected_len: 0 },
    struct { in: [byte], good: boolean, expected_len: integer } { in: [1, 2, 3, 4, 1, 1], good: true, expected_len: 4 },
    struct { in: [byte], good: boolean, expected_len: integer } { in: [1, 2, 3, 2, 2, 2], good: true, expected_len: 3 },
    struct { in: [byte], good: boolean, expected_len: integer } { in: [1, 2, 3, 3, 3, 3], good: true, expected_len: 2 },
    struct { in: [byte], good: boolean, expected_len: integer } { in: [1, 2, 3, 4, 3, 3], good: false, expected_len: 0 },
    struct { in: [byte], good: boolean, expected_len: integer } { in: [1, 4, 4, 4, 4, 4], good: true, expected_len: 1 },
    struct { in: [byte], good: boolean, expected_len: integer } { in: [5, 5, 5, 5, 5, 5], good: true, expected_len: 0 },
    struct { in: [byte], good: boolean, expected_len: integer } { in: [6, 6, 6, 6, 6, 6], good: false, expected_len: 0 },
    struct { in: [byte], good: boolean, expected_len: integer } { in: padding255_bad[..], good: false, expected_len: 0 },
    struct { in: [byte], good: boolean, expected_len: integer } { in: padding255_good[..], good: true, expected_len: 0 }
]

export function test_remove_padding(mutable t: &testing::T) {
    {
        let mutable i = 1
        while i < padding255_bad.length() {
            padding255_bad[i] = 255
            padding255_good[i] = 255
            i += 1
        }
    }
    for (i, test) in padding_tests {
        let (padding_len, good) = extract_padding(test.in)
        let mutable expected_good = 255 as byte
        if not test.good {
            expected_good = 0
        }
        if good != expected_good {
            t.common.errorf("#%d: wrong validity, want:%d got:%d", i, expected_good, good)
        }
        if good == 255 and test.in.length() - padding_len != test.expected_len {
            t.common.errorf("#%d: got %d, want %d", i, test.in.length() - padding_len, test.expected_len)
        }
    }
}

export function test_certificate_selection(mutable t: &testing::T) {
    let cert_example_com = "308201713082011ba003020102021005a75ddf21014d5f417083b7a010ba2e300d06092a864886f70d01010b050030123110300e060355040a130741636d6520436f301e170d3136303831373231343135335a170d3137303831373231343135335a30123110300e060355040a130741636d6520436f305c300d06092a864886f70d0101010500034b003048024100b37f0fdd67e715bf532046ac34acbd8fdc4dabe2b598588f3f58b1f12e6219a16cbfe54d2b4b665396013589262360b6721efa27d546854f17cc9aeec6751db10203010001a34d304b300e0603551d0f0101ff0404030205a030130603551d25040c300a06082b06010505070301300c0603551d130101ff0402300030160603551d11040f300d820b6578616d706c652e636f6d300d06092a864886f70d01010b050003410059fc487866d3d855503c8e064ca32aac5e9babcece89ec597f8b2b24c17867f4a5d3b4ece06e795bfc5448ccbd2ffca1b3433171ebf3557a4737b020565350a0"
    let cert_wildcard_example_com = "308201743082011ea003020102021100a7aa6297c9416a4633af8bec2958c607300d06092a864886f70d01010b050030123110300e060355040a130741636d6520436f301e170d3136303831373231343231395a170d3137303831373231343231395a30123110300e060355040a130741636d6520436f305c300d06092a864886f70d0101010500034b003048024100b105afc859a711ee864114e7d2d46c2dcbe392d3506249f6c2285b0eb342cc4bf2d803677c61c0abde443f084745c1a6d62080e5664ef2cc8f50ad8a0ab8870b0203010001a34f304d300e0603551d0f0101ff0404030205a030130603551d25040c300a06082b06010505070301300c0603551d130101ff0402300030180603551d110411300f820d2a2e6578616d706c652e636f6d300d06092a864886f70d01010b0500034100af26088584d266e3f6566360cf862c7fecc441484b098b107439543144a2b93f20781988281e108c6d7656934e56950e1e5f2bcf38796b814ccb729445856c34"
    let cert_foo_example_com = "308201753082011fa00302010202101bbdb6070b0aeffc49008cde74deef29300d06092a864886f70d01010b050030123110300e060355040a130741636d6520436f301e170d3136303831373231343234345a170d3137303831373231343234345a30123110300e060355040a130741636d6520436f305c300d06092a864886f70d0101010500034b003048024100f00ac69d8ca2829f26216c7b50f1d4bbabad58d447706476cd89a2f3e1859943748aa42c15eedc93ac7c49e40d3b05ed645cb6b81c4efba60d961f44211a54eb0203010001a351304f300e0603551d0f0101ff0404030205a030130603551d25040c300a06082b06010505070301300c0603551d130101ff04023000301a0603551d1104133011820f666f6f2e6578616d706c652e636f6d300d06092a864886f70d01010b0500034100a0957fca6d1e0f1ef4b247348c7a8ca092c29c9c0ecc1898ea6b8065d23af6d922a410dd2335a0ea15edd1394cef9f62c9e876a21e35250a0b4fe1ddceba0f36"
    let mutable config = Config { certificates: [Certificate { certificate: [from_hex(cert_example_com)] }, Certificate { certificate: [from_hex(cert_wildcard_example_com)] }, Certificate { certificate: [from_hex(cert_foo_example_com)] }] }
    config.build_name_to_certificate()
    let pointer_to_index = function(c: &Certificate) -> integer {
        for i in 0..<config.certificates.length() {
            if c == &config.certificates[i] {
                return i
            }
        }
        return -1
    }
    let certificate_for_name = function(name: string) -> &Certificate {
        let client_hello = &ClientHelloInfo { server_name: name }
        {
            let (cert, err) = config.get_certificate(client_hello)
            if err != nil {
                t.common.errorf("unable to get certificate for name '%s': %s", name, err)
                return nil
            } else {
                return cert
            }
        }
    }
    {
        let n = pointer_to_index(certificate_for_name("example.com"))
        if n != 0 {
            t.common.errorf("example.com returned certificate %d, not 0", n)
        }
    }
    {
        let n = pointer_to_index(certificate_for_name("bar.example.com"))
        if n != 1 {
            t.common.errorf("bar.example.com returned certificate %d, not 1", n)
        }
    }
    {
        let n = pointer_to_index(certificate_for_name("foo.example.com"))
        if n != 2 {
            t.common.errorf("foo.example.com returned certificate %d, not 2", n)
        }
    }
    {
        let n = pointer_to_index(certificate_for_name("foo.bar.example.com"))
        if n != 0 {
            t.common.errorf("foo.bar.example.com returned certificate %d, not 0", n)
        }
    }
}

// test_broken_certificate_skipped checks that a Certificate in Config.Certificates
// whose leaf doesn't parse as X.509 doesn't prevent the next, valid certificate
// from being selected. It exercises both the legacy BuildNameToCertificate path
// and the SupportsCertificate-based selection.
export function test_broken_certificate_skipped(mutable t: &testing::T) {
    let broken_cert = Certificate { certificate: ["not a valid X.509 certificate" as [byte]] }
    for test in [struct { name: string, build_index: boolean } { name: "BuildNameToCertificate", build_index: true }, struct { name: string, build_index: boolean } { name: "SupportsCertificate", build_index: false }] {
        t.run(test.name, function(mutable t: &testing::T) {
            let mutable server_config = test_config_server.clone()
            server_config.certificates = [broken_cert, test_ecdsap256_cert]
            if test.build_index {
                server_config.build_name_to_certificate()
            }
            let client_config = test_config_client.clone()
            let (_, mutable cs, err) = test_handshake(t, client_config, server_config)
            if err != nil {
                t.common.fatalf("handshake failed: %v", err)
            }
            if not cs.peer_certificates[0].equal(test_ecdsap256_cert.leaf) {
                t.common.fatalf("handshake succeeded but wrong certificate was used")
            }
        })
    }
}

// Run with multiple crypto configs to test the logic for computing TLS record overheads.
function run_dynamic_record_sizing_test(mutable t: &testing::T, mutable server_config: &Config) {
    let (client_conn, server_conn) = local_pipe(t)
    server_config = server_config.clone()
    server_config.dynamic_record_sizing_disabled = false
    let mutable tls_conn = server(server_conn, server_config)
    let mutable client_config = test_config_client.clone()
    client_config.min_version = server_config.min_version
    client_config.max_version = server_config.max_version
    client_config.cipher_suites = server_config.cipher_suites
    let handshake_done = Channel<struct {}>::new()
    let record_sizes_chan = Channel<[integer]>::new(1)
    defer function() {
        record_sizes_chan.receive()
    }()
    concurrently { function() {
        defer record_sizes_chan.close()
        defer client_conn.close()
        let mutable tls_conn = client(client_conn, client_config)
        {
            let err = tls_conn.handshake()
            if err != nil {
                t.common.errorf("Error from client handshake: %v", err)
                return
            }
        }
        handshake_done.close()
        let record_header: [byte; 5] = ([byte; 5])::zero()
        let mutable record: [byte] = nil
        let mutable record_sizes: [integer] = nil
        loop {
            let (mutable n, mutable err) = io::read_full(client_conn, record_header[..])
            if err == io::eof {
                break
            }
            if err != nil or n != record_header.length() {
                t.common.errorf("io.ReadFull = %d, %v", n, err)
                return
            }
            let length = ((record_header[3] as integer) << 8) | (record_header[4] as integer)
            if record.length() < length {
                record = ([byte])::with_length(length)
            }
            (n, err) = io::read_full(client_conn, record[..<length])
            if err != nil or n != length {
                t.common.errorf("io.ReadFull = %d, %v", n, err)
                return
            }
            record_sizes = record_sizes.appending(RECORD_HEADER_LEN + length)
        }
        record_sizes_chan.send(record_sizes)
    }() }
    {
        let err = tls_conn.handshake()
        if err != nil {
            t.common.fatalf("Error from server handshake: %s", err)
        }
    }
    handshake_done.receive()
    let plaintext = bytes::join([bytes::repeat("x" as [byte], RECORD_SIZE_BOOST_THRESHOLD), bytes::repeat("y" as [byte], MAX_PLAINTEXT * 2), bytes::repeat("z" as [byte], MAX_PLAINTEXT)], nil)
    {
        let (_, err) = tls_conn.write(plaintext)
        if err != nil {
            t.common.fatalf("Error from server write: %s", err)
        }
    }
    {
        let err = tls_conn.close()
        if err != nil {
            t.common.fatalf("Error from server close: %s", err)
        }
    }
    let mutable record_sizes = record_sizes_chan.receive()
    if record_sizes == nil {
        t.common.fatalf("Client encountered an error")
    }
    record_sizes = record_sizes[..<record_sizes.length() - 2]
    let mutable seen_large_record = false
    for (i, size) in record_sizes {
        if not seen_large_record {
            if size > (i + 1) * TCP_MSS_ESTIMATE {
                t.common.fatalf("Record #%d has size %d, which is too large too soon", i, size)
            }
            if size >= MAX_PLAINTEXT {
                seen_large_record = true
            }
        } else if size <= MAX_PLAINTEXT {
            t.common.fatalf("Record #%d has size %d but should be full sized", i, size)
        }
    }
    if not seen_large_record {
        t.common.fatalf("No large records observed")
    }
}

export function test_dynamic_record_sizing_with_stream_cipher(t: &testing::T) {
    skip_fips(t)
    let mutable config = test_config_server.clone()
    config.max_version = VERSION_TLS12
    config.cipher_suites = [TLS_RSA_WITH_RC4_128_SHA]
    run_dynamic_record_sizing_test(t, config)
}

export function test_dynamic_record_sizing_with_cbc(t: &testing::T) {
    skip_fips(t)
    let mutable config = test_config_server.clone()
    config.max_version = VERSION_TLS12
    config.cipher_suites = [TLS_RSA_WITH_AES_256_CBC_SHA]
    run_dynamic_record_sizing_test(t, config)
}

export function test_dynamic_record_sizing_with_aead(t: &testing::T) {
    let mutable config = test_config_server.clone()
    config.max_version = VERSION_TLS12
    config.cipher_suites = [TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256]
    run_dynamic_record_sizing_test(t, config)
}

export function test_dynamic_record_sizing_with_tl_sv13(t: &testing::T) {
    let config = test_config_server.clone()
    run_dynamic_record_sizing_test(t, config)
}

// HairpinConn is a net.Conn that makes a “hairpin” call when closed, back into
// the tls.Conn which is calling it.
struct HairpinConn {
    export conn: net::Conn,
    tls_conn: &Conn,
}

export function (self_recv: HairpinConn).local_addr() -> net::Addr {
    return self_recv.conn.local_addr()
}

export function (self_recv: HairpinConn).read(b: [byte]) -> (integer, Error) {
    return self_recv.conn.read(b)
}

export function (self_recv: HairpinConn).remote_addr() -> net::Addr {
    return self_recv.conn.remote_addr()
}

export function (self_recv: HairpinConn).set_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_deadline(t)
}

export function (self_recv: HairpinConn).set_read_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_read_deadline(t)
}

export function (self_recv: HairpinConn).set_write_deadline(t: time::Time) -> Error {
    return self_recv.conn.set_write_deadline(t)
}

export function (self_recv: HairpinConn).write(b: [byte]) -> (integer, Error) {
    return self_recv.conn.write(b)
}

export function (mutable conn: &HairpinConn).close() -> Error {
    conn.tls_conn.connection_state()
    return nil
}

export function test_hairpin_in_close(t: &testing::T) {
    let (client, server) = local_pipe(t)
    defer server.close()
    defer client.close()
    let mutable conn = &HairpinConn { conn: client, tls_conn: nil }
    let mutable tls_conn = server(conn, &Config { get_certificate: function(_: &ClientHelloInfo) -> (&Certificate, Error) {
        panic("unreachable")
    } })
    conn.tls_conn = tls_conn
    tls_conn.close()
}

export function test_record_bad_version_tls13(mutable t: &testing::T) {
    let (client, server) = local_pipe(t)
    defer server.close()
    defer client.close()
    let mutable client_config = test_config_client.clone()
    (client_config.min_version, client_config.max_version) = (VERSION_TLS13, VERSION_TLS13)
    let mutable server_config = test_config_server.clone()
    (server_config.min_version, server_config.max_version) = (VERSION_TLS13, VERSION_TLS13)
    concurrently { function() {
        let mutable tls_conn = client(client, client_config)
        {
            let err = tls_conn.handshake()
            if err != nil {
                t.common.errorf("Error from client handshake: %v", err)
                return
            }
        }
        tls_conn.vers = 0x1111
        tls_conn.write([1])
    }() }
    let mutable tls_conn = server(server, server_config)
    {
        let err = tls_conn.handshake()
        if err != nil {
            t.common.errorf("Error from client handshake: %v", err)
            return
        }
    }
    let expected_err = "tls: received record with version 1111 when expecting version 303"
    let (_, err) = tls_conn.read(([byte])::with_length(10))
    if err.error() != expected_err {
        t.common.fatalf("unexpected error: got %q, want %q", err, expected_err)
    }
}

// test_key_update_spam_post_handshake_tls13 tests that TLS 1.3 KeyUpdate messages do
// not count as a state-advancing message after a handshake has been completed.
export function test_key_update_spam_post_handshake_tls13(mutable t: &testing::T) {
    let (client, server) = local_pipe(t)
    defer server.close()
    defer client.close()
    concurrently { function() {
        let mutable c = client(client, test_config_client.clone())
        {
            let err = c.handshake()
            if err != nil {
                t.common.error(err)
                return
            }
        }
        let (ku, err) = (&KeyUpdateMsg {}).marshal()
        if err != nil {
            t.common.error(err)
            return
        }
        let mutable cs = cipher_suite_tls13_by_id(c.cipher_suite)
        {
            let mutable i = 0
            while i <= MAX_USELESS_RECORDS {
                c.write_record_locked(RECORD_TYPE_HANDSHAKE, ku)
                c.set_write_traffic_secret(cs, QUIC_ENCRYPTION_LEVEL_INITIAL, cs.next_traffic_secret(c.out.traffic_secret))
                i += 1
            }
        }
    }() }
    let mutable s = server(server, test_config_server.clone())
    {
        let err = s.handshake()
        if err != nil {
            t.common.fatal(err)
        }
    }
    let expected_err = "tls: too many non-advancing records"
    {
        let (_, err) = s.read(([byte])::with_length(1))
        if err == nil or err.error() != expected_err {
            t.common.fatalf("unexpected error: got %v, want %q", err, expected_err)
        }
    }
}
