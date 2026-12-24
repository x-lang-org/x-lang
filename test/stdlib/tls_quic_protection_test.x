import bytes
import crypto
import hex
import testing
import tls
import tls_quic

constant SUITE_AES128 = 4865
constant SUITE_CHACHA = 4867
constant PT_INITIAL = 0
constant PT_HANDSHAKE = 2
constant PT_SHORT = -1
constant MAX_PN = 4611686018427387903

// RFC 9001 Appendix A.1 / A.2 / A.3 values.
constant RFC_DCID = "8394c8f03e515708"
constant RFC_CLIENT_KEY = "1f369613dd76d5467730efcbe3b1a22d"
constant RFC_CLIENT_IV = "fa044b2f42a3fd3b46fb255c"
constant RFC_CLIENT_HP = "9f50449e04a0e810283a1e9933adedd2"
constant RFC_SERVER_KEY = "cf3a5331653c364c88f0f379b6067e37"
constant RFC_SERVER_IV = "0ac1493ca1905853b0bba03e"
constant RFC_SERVER_HP = "c206b8d9b9f0f37644430b490eeaa314"
constant RFC_A2_PAYLOAD = "060040f1010000ed0303ebf8fa56f12939b9584a3896472ec40bb863cfd3e86804fe3a47f06a2b69484c00000413011302010000c000000010000e00000b6578616d706c652e636f6dff01000100000a00080006001d0017001800100007000504616c706e000500050100000000003300260024001d00209370b2c9caa47fbabaf4559fedba753de171fa71f50f1ce15d43e994ec74d748002b0003020304000d0010000e0403050306030203080408050806002d00020101001c00024001003900320408ffffffffffffffff05048000ffff07048000ffff0801100104800075300901100f088394c8f03e51570806048000ffff"
constant RFC_A2_PACKET_SHA256 = "73fa0210cb4a5a17dc10b9dc98e5cc359ba1c20fe7c0e93a9e1dcb473c37e097"
constant RFC_A2_HEADER = "c300000001088394c8f03e5157080000449e00000002"
constant RFC_A3_PAYLOAD = "02000000000600405a020000560303eefce7f7b37ba1d1632e96677825ddf73988cfc79825df566dc5430b9a045a1200130100002e00330024001d00209d3c940d89690b84d08a60993c144eca684d1081287c834d5311bcf32bb9da1a002b00020304"
constant RFC_A3_HEADER = "c1000000010008f067a5502a4262b50040750001"
constant RFC_A3_PACKET = "cf000000010008f067a5502a4262b5004075c0d95a482cd0991cd25b0aac406a5816b6394100f37a1c69797554780bb38cc5a99f5ede4cf73c3ec2493a1839b3dbcba3f6ea46c5b7684df3548e7ddeb9c3bf9c73cc3f3bded74b562bfb19fb84022f8ef4cdd93795d77d06edbb7aaf2f58891850abbdca3d20398c276456cbc42158407dd074ee"
constant RFC_A4_RETRY_WITHOUT_TAG = "ff000000010008f067a5502a4262b5746f6b656e"
constant RFC_A4_TAG = "04a265ba2eff4d829058fb3f0f2496ba"
constant RFC_A4_RETRY = "ff000000010008f067a5502a4262b5746f6b656e04a265ba2eff4d829058fb3f0f2496ba"
constant RFC_A5_SECRET = "9ac312a7f877468ebe69422748ad00a15443f18203a07d6060f688f30f21632b"
constant RFC_A5_KEY = "c6d98ff3441c3fe1b2182094f69caa2ed4b716b65488960a7a984979fb23e1c8"
constant RFC_A5_IV = "e0459b3474bdd0e44a41c144"
constant RFC_A5_HP = "25a282b9e82f06f21f488917a4fc8f1b73573685608597d0efcb076b0ab7a7a4"
constant RFC_A5_KU = "1223504755036d556342ee9361d253421a826c9ecdf3c7148684b36b714881f9"
constant RFC_A5_PACKET = "4cfe4189655e5cd55c41f69080575d7999c25a5bfb"
constant RFC_A5_HEADER = "4200bff4"

function from_hex(text: string) -> Bytes {
    when hex.decode(text) is {
        Result.ok(value: b) => { return b }
        Result.error(problem: e) => { testing.fail("hex decode failed: " + e.message) }
    }
    return bytes.new()
}

function to_hex(data: Bytes) -> string {
    return hex.encode(data)
}

function expect_hex(actual: Bytes, expected: string, label: string) {
    testing.equal(to_hex(actual), expected, label)
}

function cat(left: Bytes, right: Bytes) -> Bytes {
    let out = bytes.new()
    bytes.append_bytes(out, left)
    bytes.append_bytes(out, right)
    return out
}

function zeros(count: integer) -> Bytes {
    let out = bytes.new()
    let mutable i = 0
    while i < count {
        bytes.append(out, 0)
        i += 1
    }
    return out
}

function padded_payload(prefix: Bytes, total: integer) -> Bytes {
    let out = bytes.new()
    bytes.append_bytes(out, prefix)
    while bytes.length(out) < total {
        bytes.append(out, 0)
    }
    return out
}

function flip_byte(data: Bytes, index: integer, mask: integer) -> Bytes {
    let out = bytes.copy(data)
    let current = _runtime_bytes_get(out, index) & 255
    bytes.set(out, index, (current ^ mask) & 255)
    return out
}

function truncate_bytes(data: Bytes, count: integer) -> Bytes {
    return bytes.slice(data, 0, count)
}

function keys_or_fail(secret: Bytes, suite: integer, label: string) -> TlsQUICTrafficKeys {
    when tls_quic.derive_traffic_keys(secret, suite) is {
        Result.ok(value: keys) => { return keys }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return TlsQUICTrafficKeys(suite: suite, secret: secret, key: bytes.new(), iv: bytes.new(), hp: bytes.new(), key_phase: false)
}

function initial_keys_or_fail(dcid: Bytes, is_client: boolean, label: string) -> TlsQUICTrafficKeys {
    when tls_quic.initial_keys(dcid, is_client) is {
        Result.ok(value: keys) => { return keys }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return TlsQUICTrafficKeys(suite: SUITE_AES128, secret: bytes.new(), key: bytes.new(), iv: bytes.new(), hp: bytes.new(), key_phase: false)
}

function decrypt_or_fail(keys: TlsQUICTrafficKeys, packet: Bytes, short_dcid_len: integer, largest_pn: integer, label: string) -> TlsQUICDecryptedPacket {
    when tls_quic.packet_unprotect(keys, packet, short_dcid_len, largest_pn) is {
        Result.ok(value: decoded) => { return decoded }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return TlsQUICDecryptedPacket(
        is_long: false,
        packet_type: 0,
        version: 0,
        dcid: bytes.new(),
        scid: bytes.new(),
        token: bytes.new(),
        packet_number: 0,
        packet_number_length: 0,
        key_phase: false,
        header_length: 0,
        header: bytes.new(),
        payload: bytes.new())
}

function test_initial_secrets_rfc9001() {
    let dcid = from_hex(RFC_DCID)
    when tls_quic.initial_secrets(dcid) is {
        Result.ok(value: secrets) => {
            expect_hex(secrets.initial_secret, "7db5df06e7a69e432496adedb00851923595221596ae2ae9fb8115c1e9ed0a44", "initial_secret")
            expect_hex(secrets.client_secret, "c00cf151ca5be075ed0ebfb5c80323c42d6b7db67881289af4008f1f6c357aea", "client_initial_secret")
            expect_hex(secrets.server_secret, "3c199828fd139efd216c155ad844cc81fb82fa8d7446fa7d78be803acdda951b", "server_initial_secret")

            let client = keys_or_fail(secrets.client_secret, SUITE_AES128, "client initial keys")
            expect_hex(client.key, RFC_CLIENT_KEY, "client initial key")
            expect_hex(client.iv, RFC_CLIENT_IV, "client initial iv")
            expect_hex(client.hp, RFC_CLIENT_HP, "client initial hp")
            testing.equal(client.suite, SUITE_AES128, "client initial suite")
            testing.is_false(client.key_phase, "client initial key phase false")

            let server = keys_or_fail(secrets.server_secret, SUITE_AES128, "server initial keys")
            expect_hex(server.key, RFC_SERVER_KEY, "server initial key")
            expect_hex(server.iv, RFC_SERVER_IV, "server initial iv")
            expect_hex(server.hp, RFC_SERVER_HP, "server initial hp")
        }
        Result.error(problem: e) => { testing.fail("initial secrets failed: " + e.message) }
    }

    let client_direct = initial_keys_or_fail(dcid, true, "initial_keys client")
    expect_hex(client_direct.key, RFC_CLIENT_KEY, "initial_keys client key")
    let server_direct = initial_keys_or_fail(dcid, false, "initial_keys server")
    expect_hex(server_direct.key, RFC_SERVER_KEY, "initial_keys server key")

    when tls_quic.initial_secrets_for_version(1, dcid) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("version 1 initial secrets rejected: " + e.message) }
    }
    when tls_quic.initial_secrets_for_version(2, dcid) is {
        Result.ok(value: _) => { testing.fail("version 2 initial secrets accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.initial_keys_for_version(1, dcid, true) is {
        Result.ok(value: keys) => { expect_hex(keys.key, RFC_CLIENT_KEY, "versioned initial key") }
        Result.error(problem: e) => { testing.fail("version 1 initial keys rejected: " + e.message) }
    }
    when tls_quic.initial_keys_for_version(2, dcid, true) is {
        Result.ok(value: _) => { testing.fail("version 2 initial keys accepted") }
        Result.error(problem: _) => { }
    }

    testing.is_true(tls_quic.version_supported(1), "version 1 supported")
    testing.is_false(tls_quic.version_supported(0), "version 0 unsupported")
    testing.is_false(tls_quic.version_supported(2), "version 2 unsupported")

    // DCID length gates.
    when tls_quic.initial_secrets(from_hex("8394c8f03e5157")) is {
        Result.ok(value: _) => { testing.fail("short initial DCID accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.initial_secrets(zeros(21)) is {
        Result.ok(value: _) => { testing.fail("oversized initial DCID accepted") }
        Result.error(problem: _) => { }
    }
    // Derivation validation.
    when tls_quic.derive_traffic_keys(zeros(31), SUITE_AES128) is {
        Result.ok(value: _) => { testing.fail("short traffic secret accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.derive_traffic_keys(zeros(32), 4866) is {
        Result.ok(value: _) => { testing.fail("unsupported cipher suite accepted") }
        Result.error(problem: _) => { }
    }
}

function check_nonce(iv_hex: string, pn: integer, expected_hex: string, label: string) {
    when tls_quic.nonce(from_hex(iv_hex), pn) is {
        Result.ok(value: nonce) => { expect_hex(nonce, expected_hex, label) }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
}

function check_pn_length(pn: integer, largest: integer, expected: integer, label: string) {
    when tls_quic.packet_number_length(pn, largest) is {
        Result.ok(value: n) => { testing.equal(n, expected, label) }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
}

function check_pn_encode(pn: integer, length: integer, expected_hex: string, label: string) {
    when tls_quic.packet_number_encode(pn, length) is {
        Result.ok(value: encoded) => { expect_hex(encoded, expected_hex, label) }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
}

function check_pn_decode(encoded_hex: string, largest: integer, expected: integer, label: string) {
    when tls_quic.packet_number_decode(from_hex(encoded_hex), largest) is {
        Result.ok(value: pn) => { testing.equal(pn, expected, label) }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
}

function test_nonce_and_packet_numbers() {
    // RFC 9001 Appendix A.2: client IV with packet number 2.
    check_nonce(RFC_CLIENT_IV, 2, "fa044b2f42a3fd3b46fb255e", "RFC A.2 nonce")
    // RFC 9001 Appendix A.5: ChaCha20 short header nonce.
    check_nonce(RFC_A5_IV, 654360564, "e0459b3474bdd0e46d417eb0", "RFC A.5 nonce")
    check_nonce("000102030405060708090a0b", 0x01020304, "0001020304050607090b090f", "nonce XOR multi-byte")
    check_nonce("000000000000000000000000", 0, "000000000000000000000000", "nonce zero pn")

    when tls_quic.nonce(zeros(11), 0) is {
        Result.ok(value: _) => { testing.fail("11-byte IV accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.nonce(zeros(13), 0) is {
        Result.ok(value: _) => { testing.fail("13-byte IV accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.nonce(zeros(12), -1) is {
        Result.ok(value: _) => { testing.fail("negative packet number accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.nonce(zeros(12), MAX_PN + 1) is {
        Result.ok(value: _) => { testing.fail("oversized packet number accepted") }
        Result.error(problem: _) => { }
    }

    check_pn_encode(0x12345678, 4, "12345678", "encode pn 4 bytes")
    check_pn_encode(0x123456, 2, "3456", "encode pn truncated 2 bytes")
    check_pn_encode(0xac5c02, 3, "ac5c02", "encode pn 3 bytes")
    check_pn_encode(0x42, 1, "42", "encode pn 1 byte")
    check_pn_encode(0, 1, "00", "encode pn zero")
    when tls_quic.packet_number_encode(0, 0) is {
        Result.ok(value: _) => { testing.fail("zero pn length accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_number_encode(0, 5) is {
        Result.ok(value: _) => { testing.fail("five-byte pn length accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_number_encode(-1, 1) is {
        Result.ok(value: _) => { testing.fail("negative pn accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_number_encode(MAX_PN + 1, 4) is {
        Result.ok(value: _) => { testing.fail("oversized pn accepted") }
        Result.error(problem: _) => { }
    }

    check_pn_length(0, -1, 1, "pn length first packet")
    check_pn_length(255, 0, 1, "pn length 255")
    check_pn_length(256, 0, 2, "pn length 256")
    check_pn_length(65535, 0, 2, "pn length 65535")
    check_pn_length(65536, 0, 3, "pn length 65536")
    check_pn_length(16777215, 0, 3, "pn length 2^24-1")
    check_pn_length(16777216, 0, 4, "pn length 2^24")
    check_pn_length(100, 100, 1, "pn length equal largest")
    when tls_quic.packet_number_length(5, 10) is {
        Result.ok(value: _) => { testing.fail("largest acked > pn accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_number_length(-1, 0) is {
        Result.ok(value: _) => { testing.fail("negative pn length accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_number_length(0, -2) is {
        Result.ok(value: _) => { testing.fail("largest acked -2 accepted") }
        Result.error(problem: _) => { }
    }

    check_pn_decode("00000002", -1, 2, "RFC A.2 decode pn")
    check_pn_decode("00bff4", 654360563, 654360564, "RFC A.5 decode pn")
    check_pn_decode("00", 255, 256, "decode wrap forward")
    check_pn_decode("ff", 511, 511, "decode wrap backward")
    check_pn_decode("7f", 0, 127, "decode half window low")
    check_pn_decode("80", 0, 128, "decode half window high")

    when tls_quic.packet_number_decode(bytes.new(), 0) is {
        Result.ok(value: _) => { testing.fail("empty pn encoding accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_number_decode(from_hex("0102030405"), 0) is {
        Result.ok(value: _) => { testing.fail("five-byte pn encoding accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_number_decode(from_hex("00"), -2) is {
        Result.ok(value: _) => { testing.fail("largest_pn -2 accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_number_decode(from_hex("00"), MAX_PN + 1) is {
        Result.ok(value: _) => { testing.fail("largest_pn above max accepted") }
        Result.error(problem: _) => { }
    }

    // Roundtrip for every truncated length against the immediately preceding PN.
    let mutable lengths = [1, 2, 3, 4]
    let mutable sample_pns = [0, 1, 42, 255, 256, 0x123456, 0x12345678, MAX_PN]
    let mutable li = 0
    while li < lengths.length() {
        let length = lengths[li]
        let mutable pi = 0
        while pi < sample_pns.length() {
            let pn = sample_pns[pi]
            let largest = pn - 1
            when tls_quic.packet_number_encode(pn, length) is {
                Result.ok(value: enc) => {
                    when tls_quic.packet_number_decode(enc, largest) is {
                        Result.ok(value: dec) => { testing.equal(dec, pn, "pn roundtrip") }
                        Result.error(problem: e) => { testing.fail("pn roundtrip decode failed: " + e.message) }
                    }
                }
                Result.error(problem: e) => { testing.fail("pn roundtrip encode failed: " + e.message) }
            }
            pi += 1
        }
        li += 1
    }
}

function test_key_derivation_and_update() {
    let secret = from_hex(RFC_A5_SECRET)
    let keys = keys_or_fail(secret, SUITE_CHACHA, "A.5 keys")
    expect_hex(keys.key, RFC_A5_KEY, "A.5 key")
    expect_hex(keys.iv, RFC_A5_IV, "A.5 iv")
    expect_hex(keys.hp, RFC_A5_HP, "A.5 hp")
    testing.is_false(keys.key_phase, "A.5 key phase false")

    when tls_quic.update_traffic_secret(secret, SUITE_CHACHA) is {
        Result.ok(value: ku) => { expect_hex(ku, RFC_A5_KU, "A.5 ku") }
        Result.error(problem: e) => { testing.fail("update secret failed: " + e.message) }
    }
    when tls_quic.update_traffic_secret(zeros(31), SUITE_CHACHA) is {
        Result.ok(value: _) => { testing.fail("short update secret accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.update_traffic_secret(secret, 4866) is {
        Result.ok(value: _) => { testing.fail("unsupported update suite accepted") }
        Result.error(problem: _) => { }
    }

    when tls_quic.next_traffic_keys(keys) is {
        Result.ok(value: next) => {
            testing.is_true(next.key_phase, "next keys toggle key phase")
            expect_hex(next.secret, RFC_A5_KU, "next keys secret")
            let expected = keys_or_fail(from_hex(RFC_A5_KU), SUITE_CHACHA, "expected next keys")
            expect_hex(next.key, to_hex(expected.key), "next keys key")
            expect_hex(next.iv, to_hex(expected.iv), "next keys iv")
            expect_hex(next.hp, to_hex(expected.hp), "next keys hp")
            testing.is_false(bytes.equal(next.key, keys.key), "updated key differs")
        }
        Result.error(problem: e) => { testing.fail("next keys failed: " + e.message) }
    }

    // Invalid traffic key material gates.
    let bad_secret = TlsQUICTrafficKeys(suite: SUITE_CHACHA, secret: zeros(31), key: keys.key, iv: keys.iv, hp: keys.hp, key_phase: false)
    let bad_key = TlsQUICTrafficKeys(suite: SUITE_CHACHA, secret: keys.secret, key: zeros(16), iv: keys.iv, hp: keys.hp, key_phase: false)
    let bad_iv = TlsQUICTrafficKeys(suite: SUITE_CHACHA, secret: keys.secret, key: keys.key, iv: zeros(11), hp: keys.hp, key_phase: false)
    let bad_hp = TlsQUICTrafficKeys(suite: SUITE_CHACHA, secret: keys.secret, key: keys.key, iv: keys.iv, hp: zeros(16), key_phase: false)
    let bad_suite = TlsQUICTrafficKeys(suite: 4866, secret: keys.secret, key: keys.key, iv: keys.iv, hp: keys.hp, key_phase: false)
    let empty_aad = bytes.new()

    when tls_quic.aead_encrypt(bad_secret, 0, empty_aad, bytes.new()) is {
        Result.ok(value: _) => { testing.fail("bad secret accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.aead_encrypt(bad_key, 0, empty_aad, bytes.new()) is {
        Result.ok(value: _) => { testing.fail("bad key accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.aead_encrypt(bad_iv, 0, empty_aad, bytes.new()) is {
        Result.ok(value: _) => { testing.fail("bad iv accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.aead_encrypt(bad_hp, 0, empty_aad, bytes.new()) is {
        Result.ok(value: _) => { testing.fail("bad hp accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.aead_encrypt(bad_suite, 0, empty_aad, bytes.new()) is {
        Result.ok(value: _) => { testing.fail("bad suite accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.next_traffic_keys(bad_key) is {
        Result.ok(value: _) => { testing.fail("next keys accepted bad key") }
        Result.error(problem: _) => { }
    }
}

function test_aead_roundtrip_and_tamper() {
    let secret = from_hex(RFC_A5_SECRET)
    let suites = [SUITE_AES128, SUITE_CHACHA]
    let mutable si = 0
    while si < suites.length() {
        let suite = suites[si]
        let keys = keys_or_fail(secret, suite, "aead keys")
        let aad = from_hex("0011223344556677")
        let plaintext = from_hex("deadbeef0102030405060708")
        when tls_quic.aead_encrypt(keys, 42, aad, plaintext) is {
            Result.ok(value: sealed) => {
                testing.equal(bytes.length(sealed), bytes.length(plaintext) + 16, "aead ciphertext length")
                when tls_quic.aead_decrypt(keys, 42, aad, sealed) is {
                    Result.ok(value: opened) => { expect_hex(opened, to_hex(plaintext), "aead roundtrip") }
                    Result.error(problem: e) => { testing.fail("aead decrypt failed: " + e.message) }
                }
                // Wrong nonce (packet number) fails.
                when tls_quic.aead_decrypt(keys, 43, aad, sealed) is {
                    Result.ok(value: _) => { testing.fail("aead wrong pn accepted") }
                    Result.error(problem: _) => { }
                }
                // Wrong AAD fails.
                let bad_aad = flip_byte(aad, 0, 1)
                when tls_quic.aead_decrypt(keys, 42, bad_aad, sealed) is {
                    Result.ok(value: _) => { testing.fail("aead wrong aad accepted") }
                    Result.error(problem: _) => { }
                }
                // Tag tamper fails.
                let tampered = flip_byte(sealed, bytes.length(sealed) - 1, 1)
                when tls_quic.aead_decrypt(keys, 42, aad, tampered) is {
                    Result.ok(value: _) => { testing.fail("aead tampered tag accepted") }
                    Result.error(problem: _) => { }
                }
                // Ciphertext tamper fails.
                let tampered_body = flip_byte(sealed, 0, 0x80)
                when tls_quic.aead_decrypt(keys, 42, aad, tampered_body) is {
                    Result.ok(value: _) => { testing.fail("aead tampered ciphertext accepted") }
                    Result.error(problem: _) => { }
                }
                // Truncated ciphertext (< tag) fails.
                when tls_quic.aead_decrypt(keys, 42, aad, zeros(15)) is {
                    Result.ok(value: _) => { testing.fail("aead short ciphertext accepted") }
                    Result.error(problem: _) => { }
                }
            }
            Result.error(problem: e) => { testing.fail("aead encrypt failed: " + e.message) }
        }
        // Empty plaintext roundtrip yields a 16-byte tag.
        when tls_quic.aead_encrypt(keys, 0, bytes.new(), bytes.new()) is {
            Result.ok(value: tag_only) => {
                testing.equal(bytes.length(tag_only), 16, "aead empty plaintext tag length")
                when tls_quic.aead_decrypt(keys, 0, bytes.new(), tag_only) is {
                    Result.ok(value: opened) => { testing.equal(bytes.length(opened), 0, "aead empty plaintext roundtrip") }
                    Result.error(problem: e) => { testing.fail("aead empty decrypt failed: " + e.message) }
                }
            }
            Result.error(problem: e) => { testing.fail("aead empty encrypt failed: " + e.message) }
        }
        si += 1
    }
}

function test_header_protection_vectors() {
    let sample_a2 = from_hex("d1b1c98dd7689fb8ec11d242b123dc9b")
    when tls_quic.header_protection_mask(SUITE_AES128, from_hex(RFC_CLIENT_HP), sample_a2) is {
        Result.ok(value: mask) => { expect_hex(mask, "437b9aec36", "RFC A.2 hp mask") }
        Result.error(problem: e) => { testing.fail("A.2 hp mask failed: " + e.message) }
    }
    let sample_a3 = from_hex("2cd0991cd25b0aac406a5816b6394100")
    when tls_quic.header_protection_mask(SUITE_AES128, from_hex(RFC_SERVER_HP), sample_a3) is {
        Result.ok(value: mask) => { expect_hex(mask, "2ec0d8356a", "RFC A.3 hp mask") }
        Result.error(problem: e) => { testing.fail("A.3 hp mask failed: " + e.message) }
    }
    let sample_a5 = from_hex("5e5cd55c41f69080575d7999c25a5bfb")
    when tls_quic.header_protection_mask(SUITE_CHACHA, from_hex(RFC_A5_HP), sample_a5) is {
        Result.ok(value: mask) => { expect_hex(mask, "aefefe7d03", "RFC A.5 hp mask") }
        Result.error(problem: e) => { testing.fail("A.5 hp mask failed: " + e.message) }
    }

    // Mask validation gates.
    when tls_quic.header_protection_mask(SUITE_AES128, zeros(15), sample_a2) is {
        Result.ok(value: _) => { testing.fail("short AES hp key accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.header_protection_mask(SUITE_CHACHA, zeros(16), sample_a5) is {
        Result.ok(value: _) => { testing.fail("short ChaCha hp key accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.header_protection_mask(SUITE_AES128, from_hex(RFC_CLIENT_HP), zeros(15)) is {
        Result.ok(value: _) => { testing.fail("short sample accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.header_protection_mask(SUITE_AES128, from_hex(RFC_CLIENT_HP), zeros(17)) is {
        Result.ok(value: _) => { testing.fail("long sample accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.header_protection_mask(4866, zeros(16), sample_a2) is {
        Result.ok(value: _) => { testing.fail("unsupported hp suite accepted") }
        Result.error(problem: _) => { }
    }

    // Low-level long header remove/apply (RFC A.3).
    let server_packet = from_hex(RFC_A3_PACKET)
    let server_hp = from_hex(RFC_SERVER_HP)
    when tls_quic.header_protection_remove(SUITE_AES128, server_hp, server_packet, 18) is {
        Result.ok(value: removal) => {
            testing.equal(removal.first_byte, 0xc1, "A.3 unprotected first byte")
            testing.equal(removal.pn_offset, 18, "A.3 pn offset")
            testing.equal(removal.pn_length, 2, "A.3 pn length")
            expect_hex(removal.packet_number_bytes, "0001", "A.3 pn bytes")
            testing.is_false(removal.key_phase, "A.3 long header key phase false")
            testing.equal(removal.reserved_bits, 0, "A.3 reserved bits")
            expect_hex(bytes.slice(removal.packet, 0, 20), RFC_A3_HEADER, "A.3 unprotected header")
            when tls_quic.header_protection_apply(SUITE_AES128, server_hp, removal.packet, 18, 2) is {
                Result.ok(value: reapplied) => {
                    testing.is_true(bytes.equal(reapplied, server_packet), "A.3 hp apply roundtrip")
                }
                Result.error(problem: e) => { testing.fail("A.3 hp apply failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("A.3 hp remove failed: " + e.message) }
    }

    // Low-level short header remove/apply (RFC A.5).
    let chacha_packet = from_hex(RFC_A5_PACKET)
    let chacha_hp = from_hex(RFC_A5_HP)
    when tls_quic.header_protection_remove(SUITE_CHACHA, chacha_hp, chacha_packet, 1) is {
        Result.ok(value: removal) => {
            testing.equal(removal.first_byte, 0x42, "A.5 unprotected first byte")
            testing.equal(removal.pn_length, 3, "A.5 pn length")
            expect_hex(removal.packet_number_bytes, "00bff4", "A.5 pn bytes")
            testing.is_false(removal.key_phase, "A.5 key phase false")
            testing.equal(removal.reserved_bits, 0, "A.5 reserved bits")
            expect_hex(bytes.slice(removal.packet, 0, 4), RFC_A5_HEADER, "A.5 unprotected header")
            when tls_quic.header_protection_apply(SUITE_CHACHA, chacha_hp, removal.packet, 1, 3) is {
                Result.ok(value: reapplied) => {
                    testing.is_true(bytes.equal(reapplied, chacha_packet), "A.5 hp apply roundtrip")
                }
                Result.error(problem: e) => { testing.fail("A.5 hp apply failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("A.5 hp remove failed: " + e.message) }
    }
}

function test_header_protection_validation() {
    let keys = initial_keys_or_fail(from_hex(RFC_DCID), true, "hp validation keys")
    // Apply gates.
    when tls_quic.header_protection_apply(SUITE_AES128, keys.hp, bytes.new(), 0, 1) is {
        Result.ok(value: _) => { testing.fail("empty packet apply accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.header_protection_apply(SUITE_AES128, keys.hp, from_hex(RFC_A5_PACKET), 1, 0) is {
        Result.ok(value: _) => { testing.fail("zero pn length apply accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.header_protection_apply(SUITE_AES128, keys.hp, from_hex(RFC_A5_PACKET), 1, 5) is {
        Result.ok(value: _) => { testing.fail("five-byte pn length apply accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.header_protection_apply(SUITE_AES128, keys.hp, from_hex(RFC_A5_PACKET), -1, 1) is {
        Result.ok(value: _) => { testing.fail("negative pn offset accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.header_protection_apply(SUITE_AES128, keys.hp, from_hex(RFC_A5_PACKET), 100, 1) is {
        Result.ok(value: _) => { testing.fail("out-of-bounds pn offset accepted") }
        Result.error(problem: _) => { }
    }
    // Apply expects an unprotected header: fixed bit zero and nonzero
    // reserved bits are rejected on the input header byte.
    let bad_fixed = flip_byte(from_hex(RFC_A5_PACKET), 0, 0x40)
    when tls_quic.header_protection_apply(SUITE_AES128, keys.hp, bad_fixed, 1, 3) is {
        Result.ok(value: _) => { testing.fail("fixed bit zero apply accepted") }
        Result.error(problem: _) => { }
    }
    let bad_reserved_short = zeros(40)
    bytes.set(bad_reserved_short, 0, 0x48)
    when tls_quic.header_protection_apply(SUITE_AES128, keys.hp, bad_reserved_short, 1, 3) is {
        Result.ok(value: _) => { testing.fail("short reserved bits apply accepted") }
        Result.error(problem: _) => { }
    }
    let bad_reserved_long = zeros(40)
    bytes.set(bad_reserved_long, 0, 0xc4)
    when tls_quic.header_protection_apply(SUITE_AES128, keys.hp, bad_reserved_long, 18, 2) is {
        Result.ok(value: _) => { testing.fail("long reserved bits apply accepted") }
        Result.error(problem: _) => { }
    }
    // Packet shorter than header protection sample.
    when tls_quic.header_protection_apply(SUITE_AES128, keys.hp, from_hex("4200bff4"), 1, 3) is {
        Result.ok(value: _) => { testing.fail("short sample apply accepted") }
        Result.error(problem: _) => { }
    }

    // Remove gates.
    let chacha_keys = keys_or_fail(from_hex(RFC_A5_SECRET), SUITE_CHACHA, "chacha validation keys")
    let chacha_packet = from_hex(RFC_A5_PACKET)
    when tls_quic.header_protection_remove(SUITE_CHACHA, chacha_keys.hp, bytes.new(), 0) is {
        Result.ok(value: _) => { testing.fail("empty packet remove accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.header_protection_remove(SUITE_CHACHA, chacha_keys.hp, chacha_packet, -1) is {
        Result.ok(value: _) => { testing.fail("negative offset remove accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.header_protection_remove(SUITE_CHACHA, chacha_keys.hp, chacha_packet, 21) is {
        Result.ok(value: _) => { testing.fail("offset at end remove accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.header_protection_remove(SUITE_CHACHA, chacha_keys.hp, truncate_bytes(chacha_packet, 10), 1) is {
        Result.ok(value: _) => { testing.fail("truncated sample remove accepted") }
        Result.error(problem: _) => { }
    }
    // Tampered protected header: reserved bit becomes nonzero after unmasking.
    let bad_reserved_removal = flip_byte(chacha_packet, 0, 0x08)
    when tls_quic.header_protection_remove(SUITE_CHACHA, chacha_keys.hp, bad_reserved_removal, 1) is {
        Result.ok(value: _) => { testing.fail("tampered reserved bit remove accepted") }
        Result.error(problem: _) => { }
    }
    // Tampered protected header: fixed bit becomes zero after unmasking.
    let bad_fixed_removal = flip_byte(chacha_packet, 0, 0x40)
    when tls_quic.header_protection_remove(SUITE_CHACHA, chacha_keys.hp, bad_fixed_removal, 1) is {
        Result.ok(value: _) => { testing.fail("tampered fixed bit remove accepted") }
        Result.error(problem: _) => { }
    }
}

function test_rfc9001_client_initial() {
    let dcid = from_hex(RFC_DCID)
    let client_keys = initial_keys_or_fail(dcid, true, "client initial keys")
    let payload = padded_payload(from_hex(RFC_A2_PAYLOAD), 1162)
    testing.equal(bytes.length(payload), 1162, "A.2 padded payload length")

    when tls_quic.packet_protect(client_keys, PT_INITIAL, dcid, bytes.new(), bytes.new(), 2, 4, payload) is {
        Result.ok(value: packet) => {
            testing.equal(bytes.length(packet), 1200, "A.2 protected packet length")
            expect_hex(bytes.slice(packet, 0, 32), "c000000001088394c8f03e5157080000449e7b9aec34d1b1c98dd7689fb8ec11", "A.2 protected prefix")
            testing.equal(to_hex(crypto.sha256(packet)), RFC_A2_PACKET_SHA256, "A.2 protected packet sha256")

            let decoded = decrypt_or_fail(client_keys, packet, 0, 1, "A.2 decrypt")
            testing.is_true(decoded.is_long, "A.2 packet is long")
            testing.equal(decoded.packet_type, PT_INITIAL, "A.2 packet type")
            testing.equal(decoded.version, 1, "A.2 version")
            expect_hex(decoded.dcid, RFC_DCID, "A.2 dcid")
            testing.equal(bytes.length(decoded.scid), 0, "A.2 empty scid")
            testing.equal(bytes.length(decoded.token), 0, "A.2 empty token")
            testing.equal(decoded.packet_number, 2, "A.2 packet number")
            testing.equal(decoded.packet_number_length, 4, "A.2 packet number length")
            testing.is_false(decoded.key_phase, "A.2 key phase")
            expect_hex(decoded.header, RFC_A2_HEADER, "A.2 unprotected header")
            testing.is_true(bytes.equal(decoded.payload, payload), "A.2 decrypted payload")

            // Tamper and truncation gates.
            let tampered_tag = flip_byte(packet, bytes.length(packet) - 1, 1)
            when tls_quic.packet_unprotect(client_keys, tampered_tag, 0, 1) is {
                Result.ok(value: _) => { testing.fail("A.2 tampered tag accepted") }
                Result.error(problem: _) => { }
            }
            let tampered_body = flip_byte(packet, 30, 1)
            when tls_quic.packet_unprotect(client_keys, tampered_body, 0, 1) is {
                Result.ok(value: _) => { testing.fail("A.2 tampered ciphertext accepted") }
                Result.error(problem: _) => { }
            }
            let tampered_dcid = flip_byte(packet, 8, 1)
            when tls_quic.packet_unprotect(client_keys, tampered_dcid, 0, 1) is {
                Result.ok(value: _) => { testing.fail("A.2 tampered dcid accepted") }
                Result.error(problem: _) => { }
            }
            when tls_quic.packet_unprotect(client_keys, truncate_bytes(packet, bytes.length(packet) - 1), 0, 1) is {
                Result.ok(value: _) => { testing.fail("A.2 truncated packet accepted") }
                Result.error(problem: _) => { }
            }
            when tls_quic.packet_unprotect(client_keys, cat(packet, from_hex("00")), 0, 1) is {
                Result.ok(value: _) => { testing.fail("A.2 packet with trailing byte accepted") }
                Result.error(problem: _) => { }
            }
        }
        Result.error(problem: e) => { testing.fail("A.2 protect failed: " + e.message) }
    }
}

function test_rfc9001_server_initial() {
    let dcid = from_hex(RFC_DCID)
    let server_keys = initial_keys_or_fail(dcid, false, "server initial keys")
    let packet = from_hex(RFC_A3_PACKET)

    let decoded = decrypt_or_fail(server_keys, packet, 0, 0, "A.3 decrypt")
    testing.is_true(decoded.is_long, "A.3 packet is long")
    testing.equal(decoded.packet_type, PT_INITIAL, "A.3 packet type")
    testing.equal(decoded.version, 1, "A.3 version")
    testing.equal(bytes.length(decoded.dcid), 0, "A.3 empty dcid")
    expect_hex(decoded.scid, "f067a5502a4262b5", "A.3 scid")
    testing.equal(bytes.length(decoded.token), 0, "A.3 empty token")
    testing.equal(decoded.packet_number, 1, "A.3 packet number")
    testing.equal(decoded.packet_number_length, 2, "A.3 pn length")
    testing.is_false(decoded.key_phase, "A.3 key phase")
    expect_hex(decoded.header, RFC_A3_HEADER, "A.3 unprotected header")
    expect_hex(decoded.payload, RFC_A3_PAYLOAD, "A.3 payload")

    when tls_quic.packet_protect(server_keys, PT_INITIAL, bytes.new(), decoded.scid, bytes.new(), 1, 2, decoded.payload) is {
        Result.ok(value: protected) => {
            testing.is_true(bytes.equal(protected, packet), "A.3 re-protect matches RFC packet")
        }
        Result.error(problem: e) => { testing.fail("A.3 protect failed: " + e.message) }
    }

    // Tamper, truncation, length and version validation.
    when tls_quic.packet_unprotect(server_keys, flip_byte(packet, bytes.length(packet) - 1, 1), 0, 0) is {
        Result.ok(value: _) => { testing.fail("A.3 tampered tag accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_unprotect(server_keys, flip_byte(packet, 10, 1), 0, 0) is {
        Result.ok(value: _) => { testing.fail("A.3 tampered scid accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_unprotect(server_keys, flip_byte(packet, 30, 1), 0, 0) is {
        Result.ok(value: _) => { testing.fail("A.3 tampered ciphertext accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_unprotect(server_keys, truncate_bytes(packet, 100), 0, 0) is {
        Result.ok(value: _) => { testing.fail("A.3 truncated packet accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_unprotect(server_keys, truncate_bytes(packet, bytes.length(packet) - 1), 0, 0) is {
        Result.ok(value: _) => { testing.fail("A.3 missing tag byte accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_unprotect(server_keys, cat(packet, from_hex("00")), 0, 0) is {
        Result.ok(value: _) => { testing.fail("A.3 trailing byte accepted") }
        Result.error(problem: _) => { }
    }
    // Version field is not header-protected.
    let version2 = flip_byte(packet, 4, 0x03)
    when tls_quic.packet_unprotect(server_keys, version2, 0, 0) is {
        Result.ok(value: _) => { testing.fail("A.3 version 2 accepted") }
        Result.error(problem: _) => { }
    }
}

function test_rfc9001_chacha_short_header() {
    let secret = from_hex(RFC_A5_SECRET)
    let keys = keys_or_fail(secret, SUITE_CHACHA, "A.5 keys")
    let packet = from_hex(RFC_A5_PACKET)
    let payload = from_hex("01")
    let pn = 654360564

    when tls_quic.packet_protect(keys, PT_SHORT, bytes.new(), bytes.new(), bytes.new(), pn, 3, payload) is {
        Result.ok(value: protected) => {
            expect_hex(protected, RFC_A5_PACKET, "A.5 protect matches RFC packet")
        }
        Result.error(problem: e) => { testing.fail("A.5 protect failed: " + e.message) }
    }

    let decoded = decrypt_or_fail(keys, packet, 0, pn - 1, "A.5 decrypt")
    testing.is_false(decoded.is_long, "A.5 short header")
    testing.equal(decoded.packet_type, PT_SHORT, "A.5 packet type")
    testing.equal(decoded.version, 0, "A.5 short header version")
    testing.equal(bytes.length(decoded.dcid), 0, "A.5 empty dcid")
    testing.equal(bytes.length(decoded.scid), 0, "A.5 empty scid")
    testing.equal(bytes.length(decoded.token), 0, "A.5 empty token")
    testing.equal(decoded.packet_number, pn, "A.5 packet number")
    testing.equal(decoded.packet_number_length, 3, "A.5 pn length")
    testing.is_false(decoded.key_phase, "A.5 key phase")
    expect_hex(decoded.header, RFC_A5_HEADER, "A.5 unprotected header")
    expect_hex(decoded.payload, "01", "A.5 payload")

    // Tamper tag, ciphertext and key phase bit.
    when tls_quic.packet_unprotect(keys, flip_byte(packet, bytes.length(packet) - 1, 1), 0, pn - 1) is {
        Result.ok(value: _) => { testing.fail("A.5 tampered tag accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_unprotect(keys, flip_byte(packet, 5, 1), 0, pn - 1) is {
        Result.ok(value: _) => { testing.fail("A.5 tampered ciphertext accepted") }
        Result.error(problem: _) => { }
    }
    // Flipping protected first-byte bit 2 toggles the unprotected key phase bit.
    when tls_quic.packet_unprotect(keys, flip_byte(packet, 0, 0x04), 0, pn - 1) is {
        Result.ok(value: _) => { testing.fail("A.5 key phase mismatch accepted") }
        Result.error(problem: _) => { }
    }
    // Truncated short packets.
    when tls_quic.packet_unprotect(keys, truncate_bytes(packet, 20), 0, pn - 1) is {
        Result.ok(value: _) => { testing.fail("A.5 truncated packet accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_unprotect(keys, truncate_bytes(packet, 4), 0, pn - 1) is {
        Result.ok(value: _) => { testing.fail("A.5 header-only packet accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_unprotect(keys, packet, 1, pn - 1) is {
        Result.ok(value: _) => { testing.fail("A.5 wrong short DCID length accepted") }
        Result.error(problem: _) => { }
    }

    // Key phase handling: new keys epoch toggles bit and old epoch rejects.
    when tls_quic.next_traffic_keys(keys) is {
        Result.ok(value: next_keys) => {
            testing.is_true(next_keys.key_phase, "next keys key phase true")
            when tls_quic.packet_protect(next_keys, PT_SHORT, bytes.new(), bytes.new(), bytes.new(), 7, 3, from_hex("010203")) is {
                Result.ok(value: next_packet) => {
                    let next_decoded = decrypt_or_fail(next_keys, next_packet, 0, 6, "next keys decrypt")
                    testing.is_true(next_decoded.key_phase, "decoded next epoch key phase")
                    testing.equal(next_decoded.packet_number, 7, "decoded next epoch pn")
                    expect_hex(next_decoded.payload, "010203", "decoded next epoch payload")
                    when tls_quic.packet_unprotect(keys, next_packet, 0, 6) is {
                        Result.ok(value: _) => { testing.fail("old epoch accepted new key phase") }
                        Result.error(problem: _) => { }
                    }
                }
                Result.error(problem: e) => { testing.fail("next epoch protect failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("next keys failed: " + e.message) }
    }

    // Explicit key_phase flag controls the short header bit.
    let phase_one = TlsQUICTrafficKeys(suite: keys.suite, secret: keys.secret, key: keys.key, iv: keys.iv, hp: keys.hp, key_phase: true)
    when tls_quic.packet_protect(phase_one, PT_SHORT, bytes.new(), bytes.new(), bytes.new(), pn, 3, payload) is {
        Result.ok(value: phase_packet) => {
            let phase_decoded = decrypt_or_fail(phase_one, phase_packet, 0, pn - 1, "phase one decrypt")
            testing.is_true(phase_decoded.key_phase, "phase one decoded key phase")
            expect_hex(phase_decoded.payload, "01", "phase one payload")
            when tls_quic.packet_unprotect(keys, phase_packet, 0, pn - 1) is {
                Result.ok(value: _) => { testing.fail("phase one packet accepted with phase zero keys") }
                Result.error(problem: _) => { }
            }
        }
        Result.error(problem: e) => { testing.fail("phase one protect failed: " + e.message) }
    }
}

function test_short_and_long_packet_variants() {
    let keys = initial_keys_or_fail(from_hex(RFC_DCID), true, "variant keys")
    let dcid = from_hex("01020304")
    let scid = from_hex("050607")
    let token = from_hex("aabbcc")
    let payload = from_hex("0102030405060708090a0b0c")

    // Initial with token, non-empty DCID/SCID and 1-byte packet number.
    when tls_quic.packet_protect(keys, PT_INITIAL, dcid, scid, token, 0, 1, payload) is {
        Result.ok(value: packet) => {
            let decoded = decrypt_or_fail(keys, packet, 0, -1, "initial token decrypt")
            testing.equal(decoded.packet_type, PT_INITIAL, "initial token type")
            expect_hex(decoded.dcid, "01020304", "initial token dcid")
            expect_hex(decoded.scid, "050607", "initial token scid")
            expect_hex(decoded.token, "aabbcc", "initial token value")
            testing.equal(decoded.packet_number, 0, "initial token pn")
            testing.equal(decoded.packet_number_length, 1, "initial token pn len")
            expect_hex(decoded.payload, to_hex(payload), "initial token payload")
        }
        Result.error(problem: e) => { testing.fail("initial token protect failed: " + e.message) }
    }

    // Handshake packet without token.
    when tls_quic.packet_protect(keys, PT_HANDSHAKE, dcid, scid, bytes.new(), 10, 2, payload) is {
        Result.ok(value: packet) => {
            let decoded = decrypt_or_fail(keys, packet, 0, 9, "handshake decrypt")
            testing.equal(decoded.packet_type, PT_HANDSHAKE, "handshake type")
            testing.equal(decoded.packet_number, 10, "handshake pn")
            testing.equal(decoded.packet_number_length, 2, "handshake pn len")
            expect_hex(decoded.payload, to_hex(payload), "handshake payload")
        }
        Result.error(problem: e) => { testing.fail("handshake protect failed: " + e.message) }
    }
    // Handshake must reject a token, and Retry/0-RTT are not AEAD-protected here.
    when tls_quic.packet_protect(keys, PT_HANDSHAKE, dcid, scid, token, 10, 2, payload) is {
        Result.ok(value: _) => { testing.fail("handshake token accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_protect(keys, 1, dcid, scid, bytes.new(), 10, 2, payload) is {
        Result.ok(value: _) => { testing.fail("0-RTT protect accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_protect(keys, 3, dcid, scid, bytes.new(), 10, 2, payload) is {
        Result.ok(value: _) => { testing.fail("Retry protect accepted") }
        Result.error(problem: _) => { }
    }

    // Short header with non-empty DCID and minimal payload that still has a sample.
    when tls_quic.packet_protect(keys, PT_SHORT, dcid, bytes.new(), bytes.new(), 3, 1, from_hex("010203")) is {
        Result.ok(value: packet) => {
            let decoded = decrypt_or_fail(keys, packet, 4, 2, "short dcid decrypt")
            testing.equal(decoded.packet_type, PT_SHORT, "short dcid type")
            expect_hex(decoded.dcid, "01020304", "short dcid value")
            testing.equal(decoded.packet_number, 3, "short dcid pn")
            expect_hex(decoded.payload, "010203", "short dcid payload")
            when tls_quic.packet_unprotect(keys, packet, 3, 2) is {
                Result.ok(value: _) => { testing.fail("short DCID mismatch accepted") }
                Result.error(problem: _) => { }
            }
        }
        Result.error(problem: e) => { testing.fail("short dcid protect failed: " + e.message) }
    }
    // A 1-byte packet number needs at least 3 plaintext bytes for a 16-byte sample.
    when tls_quic.packet_protect(keys, PT_SHORT, bytes.new(), bytes.new(), bytes.new(), 0, 1, from_hex("01")) is {
        Result.ok(value: _) => { testing.fail("short sample padding accepted") }
        Result.error(problem: _) => { }
    }

    // Protect validation gates.
    when tls_quic.packet_protect(keys, PT_INITIAL, zeros(21), scid, bytes.new(), 0, 1, payload) is {
        Result.ok(value: _) => { testing.fail("oversized dcid protect accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_protect(keys, PT_INITIAL, dcid, zeros(21), bytes.new(), 0, 1, payload) is {
        Result.ok(value: _) => { testing.fail("oversized scid protect accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_protect(keys, PT_SHORT, dcid, bytes.new(), bytes.new(), -1, 1, payload) is {
        Result.ok(value: _) => { testing.fail("negative pn protect accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_protect(keys, PT_SHORT, dcid, bytes.new(), bytes.new(), 0, 0, payload) is {
        Result.ok(value: _) => { testing.fail("zero pn length protect accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_protect(keys, PT_SHORT, dcid, bytes.new(), bytes.new(), 0, 5, payload) is {
        Result.ok(value: _) => { testing.fail("five-byte pn length protect accepted") }
        Result.error(problem: _) => { }
    }
}

function test_retry_integrity() {
    let odcid = from_hex(RFC_DCID)
    let retry_without_tag = from_hex(RFC_A4_RETRY_WITHOUT_TAG)
    let expected_tag = RFC_A4_TAG

    when tls_quic.retry_pseudo_packet(odcid, retry_without_tag) is {
        Result.ok(value: pseudo) => {
            testing.equal(bytes.length(pseudo), 1 + 8 + 20, "Retry pseudo-packet length")
            expect_hex(bytes.slice(pseudo, 0, 9), "088394c8f03e515708", "Retry pseudo packet ODCID prefix")
        }
        Result.error(problem: e) => { testing.fail("Retry pseudo packet failed: " + e.message) }
    }
    when tls_quic.retry_integrity_tag(odcid, retry_without_tag) is {
        Result.ok(value: tag) => { expect_hex(tag, expected_tag, "RFC A.4 Retry tag") }
        Result.error(problem: e) => { testing.fail("Retry tag failed: " + e.message) }
    }
    when tls_quic.retry_packet_with_tag(odcid, retry_without_tag) is {
        Result.ok(value: packet) => {
            expect_hex(packet, RFC_A4_RETRY, "RFC A.4 Retry packet")
            when tls_quic.retry_integrity_validate(odcid, packet) is {
                Result.ok(value: _) => { }
                Result.error(problem: e) => { testing.fail("valid Retry rejected: " + e.message) }
            }
            // Tag tamper.
            when tls_quic.retry_integrity_validate(odcid, flip_byte(packet, bytes.length(packet) - 1, 1)) is {
                Result.ok(value: _) => { testing.fail("tampered Retry tag accepted") }
                Result.error(problem: _) => { }
            }
            // Token tamper.
            when tls_quic.retry_integrity_validate(odcid, flip_byte(packet, 18, 1)) is {
                Result.ok(value: _) => { testing.fail("tampered Retry token accepted") }
                Result.error(problem: _) => { }
            }
            // Wrong ODCID.
            when tls_quic.retry_integrity_validate(from_hex("0000000000000000"), packet) is {
                Result.ok(value: _) => { testing.fail("wrong ODCID Retry accepted") }
                Result.error(problem: _) => { }
            }
            // Truncated tag.
            when tls_quic.retry_integrity_validate(odcid, truncate_bytes(packet, bytes.length(packet) - 1)) is {
                Result.ok(value: _) => { testing.fail("truncated Retry tag accepted") }
                Result.error(problem: _) => { }
            }
        }
        Result.error(problem: e) => { testing.fail("Retry packet build failed: " + e.message) }
    }

    // Structural validation gates.
    when tls_quic.retry_integrity_tag(odcid, from_hex("ff000000010008f067a5502a4262b5")) is {
        Result.ok(value: _) => { testing.fail("empty Retry token accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.retry_integrity_tag(odcid, flip_byte(retry_without_tag, 0, 0x10)) is {
        Result.ok(value: _) => { testing.fail("non-Retry first byte accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.retry_integrity_tag(odcid, flip_byte(retry_without_tag, 4, 0x03)) is {
        Result.ok(value: _) => { testing.fail("Retry version 2 accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.retry_integrity_tag(odcid, truncate_bytes(retry_without_tag, 5)) is {
        Result.ok(value: _) => { testing.fail("truncated Retry accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.retry_integrity_tag(from_hex("00112233445566"), retry_without_tag) is {
        Result.ok(value: _) => { testing.fail("short ODCID accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.retry_integrity_tag(zeros(21), retry_without_tag) is {
        Result.ok(value: _) => { testing.fail("oversized ODCID accepted") }
        Result.error(problem: _) => { }
    }
}

function test_header_parse_and_limits() {
    // Header parse gates.
    when tls_quic.parse_packet_header(bytes.new(), 0) is {
        Result.ok(value: _) => { testing.fail("empty header accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.parse_packet_header(from_hex("40"), 0) is {
        Result.ok(value: _) => { testing.fail("short header with no payload accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.parse_packet_header(from_hex("40"), -1) is {
        Result.ok(value: _) => { testing.fail("negative short DCID length accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.parse_packet_header(from_hex("40"), 21) is {
        Result.ok(value: _) => { testing.fail("oversized short DCID length accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.parse_packet_header(from_hex("4001"), 1) is {
        Result.ok(value: _) => { testing.fail("truncated short DCID accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.parse_packet_header(from_hex("c0000000020000"), 0) is {
        Result.ok(value: _) => { testing.fail("unsupported version parsed") }
        Result.error(problem: _) => { }
    }
    // Long header fixed bit zero.
    when tls_quic.parse_packet_header(from_hex("800000000100"), 0) is {
        Result.ok(value: _) => { testing.fail("long fixed bit zero parsed") }
        Result.error(problem: _) => { }
    }
    // DCID length > 20.
    when tls_quic.parse_packet_header(cat(from_hex("c00000000115"), zeros(21)), 0) is {
        Result.ok(value: _) => { testing.fail("long oversized DCID parsed") }
        Result.error(problem: _) => { }
    }
    // SCID length > 20: first c0, version 1, dcid len 0, scid len 21.
    when tls_quic.parse_packet_header(cat(from_hex("c0000000010015"), zeros(21)), 0) is {
        Result.ok(value: _) => { testing.fail("long oversized SCID parsed") }
        Result.error(problem: _) => { }
    }
    // Truncated DCID/SCID.
    when tls_quic.parse_packet_header(from_hex("c000000001040102"), 0) is {
        Result.ok(value: _) => { testing.fail("truncated DCID parsed") }
        Result.error(problem: _) => { }
    }
    when tls_quic.parse_packet_header(from_hex("c00000000100040102"), 0) is {
        Result.ok(value: _) => { testing.fail("truncated SCID parsed") }
        Result.error(problem: _) => { }
    }
    // Initial token length varint truncated / extends past packet.
    when tls_quic.parse_packet_header(from_hex("c0000000010000"), 0) is {
        Result.ok(value: _) => { testing.fail("missing token length parsed") }
        Result.error(problem: _) => { }
    }
    when tls_quic.parse_packet_header(from_hex("c000000001000005010203"), 0) is {
        Result.ok(value: _) => { testing.fail("truncated token parsed") }
        Result.error(problem: _) => { }
    }
    // Missing length field / truncated payload.
    when tls_quic.parse_packet_header(from_hex("c000000001000000"), 0) is {
        Result.ok(value: _) => { testing.fail("missing length field parsed") }
        Result.error(problem: _) => { }
    }
    when tls_quic.parse_packet_header(from_hex("c0000000010000000501"), 0) is {
        Result.ok(value: _) => { testing.fail("truncated long payload parsed") }
        Result.error(problem: _) => { }
    }
    // Valid minimal parse outcomes.
    when tls_quic.parse_packet_header(from_hex("40010203"), 1) is {
        Result.ok(value: header) => {
            testing.is_false(header.is_long, "short header parse is_long")
            testing.equal(header.packet_type, PT_SHORT, "short header parse type")
            testing.equal(header.pn_offset, 2, "short header parse pn offset")
            testing.equal(header.payload_length, 2, "short header parse payload length")
            expect_hex(header.dcid, "01", "short header parse dcid")
        }
        Result.error(problem: e) => { testing.fail("short header parse failed: " + e.message) }
    }
    when tls_quic.parse_packet_header(from_hex("c0000000010000000400000000"), 0) is {
        Result.ok(value: header) => {
            testing.is_true(header.is_long, "long header parse is_long")
            testing.equal(header.packet_type, PT_INITIAL, "long header parse type")
            testing.equal(header.version, 1, "long header parse version")
            testing.equal(header.pn_offset, 9, "long header parse pn offset")
            testing.equal(header.payload_length, 4, "long header parse payload length")
        }
        Result.error(problem: e) => { testing.fail("long header parse failed: " + e.message) }
    }
}

function test_aead_and_key_phase_edges() {
    // Unsupported packet number / key material checks via decrypt path.
    let keys = initial_keys_or_fail(from_hex(RFC_DCID), true, "edge keys")
    let packet = from_hex(RFC_A3_PACKET)
    let server_keys = initial_keys_or_fail(from_hex(RFC_DCID), false, "edge server keys")
    when tls_quic.packet_unprotect(keys, packet, 0, 0) is {
        Result.ok(value: _) => { testing.fail("client keys decrypted server packet") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_unprotect(server_keys, packet, 0, -2) is {
        Result.ok(value: _) => { testing.fail("largest_pn -2 accepted") }
        Result.error(problem: _) => { }
    }
    when tls_quic.packet_unprotect(server_keys, packet, 0, MAX_PN + 1) is {
        Result.ok(value: _) => { testing.fail("largest_pn above max accepted") }
        Result.error(problem: _) => { }
    }
    // Header parse sees a Retry packet; AEAD unprotect rejects it explicitly.
    let retry = from_hex(RFC_A4_RETRY)
    when tls_quic.packet_unprotect(keys, retry, 0, -1) is {
        Result.ok(value: _) => { testing.fail("Retry AEAD unprotect accepted") }
        Result.error(problem: _) => { }
    }
    // Handshake packet with token field is rejected at the wire level by the
    // protected payload check (AAD/tag length or reserved/handshake token gate).
    // Craft a valid Handshake packet, then change its type bits to Initial and
    // observe that the header no longer parses with the same length field path.
    let payload = from_hex("000102030405060708090a0b0c0d0e0f")
    when tls_quic.packet_protect(keys, PT_HANDSHAKE, bytes.new(), bytes.new(), bytes.new(), 0, 1, payload) is {
        Result.ok(value: handshake_packet) => {
            let decoded = decrypt_or_fail(keys, handshake_packet, 0, -1, "handshake minimal decrypt")
            testing.equal(decoded.packet_type, PT_HANDSHAKE, "handshake minimal type")
            // Flip the protected first-byte type bit? Type bits are not header
            // protected for long headers: changing Initial<->Handshake changes
            // the header layout (token field), so decryption must fail.
            let changed_type = flip_byte(handshake_packet, 0, 0x20)
            when tls_quic.packet_unprotect(keys, changed_type, 0, -1) is {
                Result.ok(value: _) => { testing.fail("type-changed packet accepted") }
                Result.error(problem: _) => { }
            }
        }
        Result.error(problem: e) => { testing.fail("handshake minimal protect failed: " + e.message) }
    }
}

function main() {
    test_initial_secrets_rfc9001()
    test_nonce_and_packet_numbers()
    test_key_derivation_and_update()
    test_aead_roundtrip_and_tamper()
    test_header_protection_vectors()
    test_header_protection_validation()
    test_rfc9001_client_initial()
    test_rfc9001_server_initial()
    test_rfc9001_chacha_short_header()
    test_short_and_long_packet_variants()
    test_retry_integrity()
    test_header_parse_and_limits()
    test_aead_and_key_phase_edges()
    print("tls quic protection ok")
}
