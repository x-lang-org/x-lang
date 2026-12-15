// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/crypto/tls/ech_test.x
module tls

import bytes
import encoding.hex
import strings
import testing
import "golang.org/x/crypto/cryptobyte"

export function test_decode_ech_config_lists(mutable t: &testing::T) {
    for tc in (([struct { list: string, num_configs: integer }]) { struct { list: string, num_configs: integer } { list: "0045fe0d0041590020002092a01233db2218518ccbbbbc24df20686af417b37388de6460e94011974777090004000100010012636c6f7564666c6172652d6563682e636f6d0000", num_configs: 1 }, struct { list: string, num_configs: integer } { list: "0105badd00050504030201fe0d0066000010004104e62b69e2bf659f97be2f1e0d948a4cd5976bb7a91e0d46fbdda9a91e9ddcba5a01e7d697a80a18f9c3c4a31e56e27c8348db161a1cf51d7ef1942d4bcf7222c1000c000100010001000200010003400e7075626c69632e6578616d706c650000fe0d003d00002000207d661615730214aeee70533366f36a609ead65c0c208e62322346ab5bcd8de1c000411112222400e7075626c69632e6578616d706c650000fe0d004d000020002085bd6a03277c25427b52e269e0c77a8eb524ba1eb3d2f132662d4b0ac6cb7357000c000100010001000200010003400e7075626c69632e6578616d706c650008aaaa000474657374", num_configs: 3 } }) {
        let (b, mutable err) = hex::decode_string(tc.list)
        if err != nil {
            t.fatal(err)
        }
        let (configs, _re_0_1) = parse_ech_config_list(b)
        err = _re_0_1
        if err != nil {
            t.fatal(err)
        }
        if configs.length() != tc.num_configs {
            t.fatalf("unexpected number of configs parsed: got %d want %d", configs.length(), tc.num_configs)
        }
    }
}

export function test_skip_bad_configs(mutable t: &testing::T) {
    let (b, mutable err) = hex::decode_string("00c8badd00050504030201fe0d0029006666000401020304000c000100010001000200010003400e7075626c69632e6578616d706c650000fe0d003d000020002072e8a23b7aef67832bcc89d652e3870a60f88ca684ec65d6eace6b61f136064c000411112222400e7075626c69632e6578616d706c650000fe0d004d00002000200ce95810a81d8023f41e83679bc92701b2acd46c75869f95c72bc61c6b12297c000c000100010001000200010003400e7075626c69632e6578616d706c650008aaaa000474657374")
    if err != nil {
        t.fatal(err)
    }
    let (configs, _re_1_1) = parse_ech_config_list(b)
    err = _re_1_1
    if err != nil {
        t.fatal(err)
    }
    let (config, _, _, _) = pick_ech_config(configs)
    if config != nil {
        t.fatal("pickECHConfig picked an invalid config")
    }
}

export function test_pick_ech_config_with_invalid_aeadid(mutable t: &testing::T) {
    let (b, mutable err) = hex::decode_string("0045fe0d0041590020002092a01233db2218518ccbbbbc24df20686af417b37388de6460e94011974777090004000100010012636c6f7564666c6172652d6563682e636f6d0000")
    if err != nil {
        t.fatal(err)
    }
    let buf = bytes::replace(b, [0x00, 0x01, 0x00, 0x01], [0x00, 0x01, 0xFF, 0xFF], 1)
    let (configs, _re_2_1) = parse_ech_config_list(buf)
    err = _re_2_1
    if err != nil {
        t.fatal(err)
    }
    {
        let (config, _, _, _) = pick_ech_config(configs)
        if config != nil {
            t.fatalf("got %v, want nil", config)
        }
    }
}

export function test_ech_padding(mutable t: &testing::T) {
    const MAX_NAME_LENGTH = 64
    for tc in (([struct { name: string, server_name: string }]) { struct { name: string, server_name: string } { name: "Short", server_name: "a.test" }, struct { name: string, server_name: string } { name: "Medium", server_name: strings::repeat("a", 30) + ".test" }, struct { name: string, server_name: string } { name: "MaxLength", server_name: strings::repeat("a", MAX_NAME_LENGTH) + ".test" }, struct { name: string, server_name: string } { name: "NoSNI", server_name: "" } }) {
        t.run(tc.name, function(mutable t: &testing::T) {
            let inner = &ClientHelloMsg {
                vers: VERSION_TLS13,
                random: ([byte])::with_length(32),
                server_name: tc.server_name,
                cipher_suites: [TLS_AES_128_GCM_SHA256],
                compression_methods: [0],
                supported_versions: [VERSION_TLS13],
            }
            let (encoded, err) = encode_inner_client_hello(inner, MAX_NAME_LENGTH)
            if err != nil {
                t.fatal(err)
            }
            if encoded.length() % 32 != 0 {
                t.errorf("got %d, want multiple of 32", encoded.length())
            }
        })
    }
    t.run("SetSizeReduction", function(mutable t: &testing::T) {
        let mutable sizes = ({integer: struct {}})::new()
        {
            let mutable sni_len = 1
            while sni_len <= MAX_NAME_LENGTH {
                let inner = &ClientHelloMsg {
                    vers: VERSION_TLS13,
                    random: ([byte])::with_length(32),
                    server_name: strings::repeat("a", sni_len) + ".test",
                    cipher_suites: [TLS_AES_128_GCM_SHA256],
                    compression_methods: [0],
                    supported_versions: [VERSION_TLS13],
                }
                let (encoded, err) = encode_inner_client_hello(inner, MAX_NAME_LENGTH)
                if err != nil {
                    t.fatal(err)
                }
                sizes[encoded.length()] = struct {}
                sni_len += 1
            }
        }
        if sizes.length() > 4 {
            t.errorf("got %d distinct encoded sizes for SNI lengths 1..%d, want <= 4", sizes.length(), MAX_NAME_LENGTH)
        }
    })
}

export function test_decode_inner_client_hello_outer_extensions(mutable t: &testing::T) {
    let mutable outer = &ClientHelloMsg {
        vers: VERSION_TLS12,
        random: ([byte])::with_length(32),
        cipher_suites: [TLS_AES_128_GCM_SHA256],
        compression_methods: [COMPRESSION_NONE],
        ocsp_stapling: true,
        supported_curves: [CURVE_P256],
        encrypted_client_hello: [INNER_ECH_EXT as byte],
    }
    outer.original = must_marshal(t, outer)
    let encode_inner = function(build_exts: (&cryptobyte::Builder) -> unit) -> [byte] {
        let mutable b = cryptobyte::Builder {}
        b.add_uint16(VERSION_TLS12)
        b.add_bytes(([byte])::with_length(32))
        b.add_uint8(0)
        b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_uint16(TLS_AES_128_GCM_SHA256)
        })
        b.add_uint8_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_uint8(COMPRESSION_NONE)
        })
        b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            build_exts(b)
            b.add_uint16(EXTENSION_ENCRYPTED_CLIENT_HELLO)
            b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                b.add_uint8(INNER_ECH_EXT as uint8)
            })
            b.add_uint16(EXTENSION_SUPPORTED_VERSIONS)
            b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                b.add_uint8_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                    b.add_uint16(VERSION_TLS13)
                })
            })
        })
        return b.bytes_or_panic()
    }
    let outer_exts = function(mutable b: &cryptobyte::Builder, ext_types: [uint16]...) {
        b.add_uint16(EXTENSION_ECH_OUTER_EXTENSIONS)
        b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_uint8_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                for ext_type in ext_types {
                    b.add_uint16(ext_type)
                }
            })
        })
    }
    for tc in (([struct { name: string, build_exts: (&cryptobyte::Builder) -> unit, want_err: string }]) { struct { name: string, build_exts: (&cryptobyte::Builder) -> unit, want_err: string } { name: "valid order", build_exts: function(b: &cryptobyte::Builder) {
        outer_exts(b, EXTENSION_STATUS_REQUEST, EXTENSION_SUPPORTED_CURVES)
    } }, struct { name: string, build_exts: (&cryptobyte::Builder) -> unit, want_err: string } { name: "duplicate reference", build_exts: function(b: &cryptobyte::Builder) {
        outer_exts(b, EXTENSION_STATUS_REQUEST, EXTENSION_STATUS_REQUEST)
    }, want_err: "tls: invalid outer extensions" }, struct { name: string, build_exts: (&cryptobyte::Builder) -> unit, want_err: string } { name: "references encrypted_client_hello", build_exts: function(b: &cryptobyte::Builder) {
        outer_exts(b, EXTENSION_ENCRYPTED_CLIENT_HELLO)
    }, want_err: "tls: invalid outer extensions" }, struct { name: string, build_exts: (&cryptobyte::Builder) -> unit, want_err: string } { name: "references ech_outer_extensions", build_exts: function(b: &cryptobyte::Builder) {
        outer_exts(b, EXTENSION_ECH_OUTER_EXTENSIONS)
    }, want_err: "tls: invalid outer extensions" }, struct { name: string, build_exts: (&cryptobyte::Builder) -> unit, want_err: string } { name: "multiple ech_outer_extensions", build_exts: function(b: &cryptobyte::Builder) {
        outer_exts(b, EXTENSION_STATUS_REQUEST)
        outer_exts(b, EXTENSION_SUPPORTED_CURVES)
    }, want_err: "tls: invalid outer extensions" }, struct { name: string, build_exts: (&cryptobyte::Builder) -> unit, want_err: string } { name: "odd-length reference list", build_exts: function(mutable b: &cryptobyte::Builder) {
        b.add_uint16(EXTENSION_ECH_OUTER_EXTENSIONS)
        b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_uint8_length_prefixed(function(mutable b: &cryptobyte::Builder) {
                b.add_uint8(0)
            })
        })
    }, want_err: "tls: invalid inner client hello" }, struct { name: string, build_exts: (&cryptobyte::Builder) -> unit, want_err: string } { name: "empty reference list", build_exts: function(mutable b: &cryptobyte::Builder) {
        b.add_uint16(EXTENSION_ECH_OUTER_EXTENSIONS)
        b.add_uint16_length_prefixed(function(mutable b: &cryptobyte::Builder) {
            b.add_uint8(0)
        })
    }, want_err: "tls: invalid inner client hello" } }) {
        t.run(tc.name, function(mutable t: &testing::T) {
            let encoded = encode_inner(tc.build_exts)
            let (_, err) = decode_inner_client_hello(outer, encoded)
            if tc.want_err == "" {
                if err != nil {
                    t.fatalf("decodeInnerClientHello returned %v, want nil", err)
                }
            } else if err == nil or err.error() != tc.want_err {
                t.fatalf("decodeInnerClientHello returned %v, want %q", err, tc.want_err)
            }
        })
    }
}
