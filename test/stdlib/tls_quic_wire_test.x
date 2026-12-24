import bytes
import hex
import testing
import tls
import tls_quic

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

function cat(left: Bytes, right: Bytes) -> Bytes {
    let out = bytes.new()
    bytes.append_bytes(out, left)
    bytes.append_bytes(out, right)
    return out
}

function encode_varint_or_fail(value: integer, label: string) -> Bytes {
    when tls_quic.varint_encode(value) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return bytes.new()
}

function expect_varint_error(value: integer, label: string) {
    when tls_quic.varint_encode(value) is {
        Result.ok(value: _) => { testing.fail(label + ": expected encode error") }
        Result.error(problem: _) => { }
    }
}

function expect_varint_decode_error(data: Bytes, offset: integer, label: string) {
    when tls_quic.varint_decode_at(data, offset) is {
        Result.ok(value: v) => { testing.fail(label + ": expected decode error") }
        Result.error(problem: _) => { }
    }
}

function check_varint_hex(value: integer, expected_hex: string, label: string) {
    let encoded = encode_varint_or_fail(value, label)
    testing.equal(to_hex(encoded), expected_hex, label + " encode")
    when tls_quic.varint_decode(encoded) is {
        Result.ok(value: decoded) => {
            testing.equal(decoded.value, value, label + " decode value")
            testing.equal(decoded.length, bytes.length(encoded), label + " decode length")
        }
        Result.error(problem: e) => { testing.fail(label + " decode failed: " + e.message) }
    }
    testing.equal(tls_quic.varint_length(value), bytes.length(encoded), label + " length helper")
}

function encode_frame_or_fail(frame: TlsQUICFrame, label: string) -> Bytes {
    when tls_quic.frame_encode(frame) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return bytes.new()
}

function parse_frame_or_fail(data: Bytes, label: string) -> TlsQUICFrame {
    when tls_quic.frame_parse(data) is {
        Result.ok(value: frame) => { return frame }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return tls_quic.frame_ping()
}

function expect_frame_encode_error(frame: TlsQUICFrame, label: string) {
    when tls_quic.frame_encode(frame) is {
        Result.ok(value: _) => { testing.fail(label + ": expected encode error") }
        Result.error(problem: _) => { }
    }
}

function expect_frame_parse_error(data: Bytes, label: string) {
    when tls_quic.frame_parse(data) is {
        Result.ok(value: _) => { testing.fail(label + ": expected parse error") }
        Result.error(problem: _) => { }
    }
}

function check_frame_hex(frame: TlsQUICFrame, expected_hex: string, label: string) {
    let encoded = encode_frame_or_fail(frame, label)
    testing.equal(to_hex(encoded), expected_hex, label + " encode")
    let parsed = parse_frame_or_fail(encoded, label)
    let reencoded = encode_frame_or_fail(parsed, label + " reencode")
    testing.is_true(bytes.equal(encoded, reencoded), label + " roundtrip")
}

function decode_params_or_fail(data: Bytes, label: string) -> TlsQUICTransportParameters {
    when tls_quic.decode_transport_parameters(data) is {
        Result.ok(value: params) => { return params }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return tls_quic.transport_parameters_new()
}

function encode_params_or_fail(params: TlsQUICTransportParameters, label: string) -> Bytes {
    when tls_quic.encode_transport_parameters(params) is {
        Result.ok(value: data) => { return data }
        Result.error(problem: e) => { testing.fail(label + ": " + e.message) }
    }
    return bytes.new()
}

function expect_params_decode_error(data: Bytes, label: string) {
    when tls_quic.decode_transport_parameters(data) is {
        Result.ok(value: _) => { testing.fail(label + ": expected decode error") }
        Result.error(problem: _) => { }
    }
}

function expect_params_encode_error(params: TlsQUICTransportParameters, label: string) {
    when tls_quic.encode_transport_parameters(params) is {
        Result.ok(value: _) => { testing.fail(label + ": expected encode error") }
        Result.error(problem: _) => { }
    }
}

function expect_option_int(value: Option<integer>, expected: integer, label: string) {
    when value is {
        Option.some(value: v) => { testing.equal(v, expected, label) }
        Option.none => { testing.fail(label + ": missing integer") }
    }
}

function expect_option_bytes(value: Option<Bytes>, expected: Bytes, label: string) {
    when value is {
        Option.some(value: v) => { testing.is_true(bytes.equal(v, expected), label) }
        Option.none => { testing.fail(label + ": missing bytes") }
    }
}

function option_has_value<T>(value: Option<T>) -> boolean {
    when value is {
        Option.some(value: _) => { return true }
        Option.none => { return false }
    }
    return false
}

function make_param(id: integer, value: Bytes) -> Bytes {
    let out = bytes.new()
    bytes.append_bytes(out, encode_varint_or_fail(id, "param id"))
    bytes.append_bytes(out, encode_varint_or_fail(bytes.length(value), "param length"))
    bytes.append_bytes(out, value)
    return out
}

function make_varint_param(id: integer, value: integer) -> Bytes {
    return make_param(id, encode_varint_or_fail(value, "param value"))
}

function test_varints() {
    // RFC 9000 Section 16 sample values.
    check_varint_hex(37, "25", "varint 37")
    check_varint_hex(15293, "7bbd", "varint 15293")
    check_varint_hex(494878333, "9d7f3e7d", "varint 494878333")
    check_varint_hex(151288809941952652, "c2197c5eff14e88c", "varint rfc 8-byte")
    check_varint_hex(0, "00", "varint 0")
    check_varint_hex(63, "3f", "varint 1-byte max")
    check_varint_hex(64, "4040", "varint 2-byte min")
    check_varint_hex(16383, "7fff", "varint 2-byte max")
    check_varint_hex(16384, "80004000", "varint 4-byte min")
    check_varint_hex(1073741823, "bfffffff", "varint 4-byte max")
    check_varint_hex(1073741824, "c000000040000000", "varint 8-byte min")
    check_varint_hex(4611686018427387903, "ffffffffffffffff", "varint 8-byte max")

    expect_varint_error(-1, "negative varint")
    expect_varint_error(4611686018427387904, "varint above max")

    // Decode with a trailing remainder and nonzero offset.
    when tls_quic.varint_decode(cat(from_hex("7bbd"), from_hex("0102"))) is {
        Result.ok(value: decoded) => {
            testing.equal(decoded.value, 15293, "varint trailing decode value")
            testing.equal(decoded.length, 2, "varint trailing decode length")
        }
        Result.error(problem: e) => { testing.fail("varint trailing decode: " + e.message) }
    }
    when tls_quic.varint_decode_at(from_hex("aa7bbdbb"), 1) is {
        Result.ok(value: decoded) => {
            testing.equal(decoded.value, 15293, "varint offset decode value")
            testing.equal(decoded.length, 2, "varint offset decode length")
        }
        Result.error(problem: e) => { testing.fail("varint offset decode: " + e.message) }
    }

    // Non-minimal encodings are rejected.
    expect_varint_decode_error(from_hex("4000"), 0, "non-minimal 2-byte zero")
    expect_varint_decode_error(from_hex("403f"), 0, "non-minimal 2-byte 63")
    expect_varint_decode_error(from_hex("80000000"), 0, "non-minimal 4-byte zero")
    expect_varint_decode_error(from_hex("80003fff"), 0, "non-minimal 4-byte 16383")
    expect_varint_decode_error(from_hex("c000000000000000"), 0, "non-minimal 8-byte zero")
    expect_varint_decode_error(from_hex("c00000003fffffff"), 0, "non-minimal 8-byte 2^30-1")

    // Truncated and out-of-bounds input.
    expect_varint_decode_error(bytes.new(), 0, "empty varint")
    expect_varint_decode_error(from_hex("40"), 0, "truncated 2-byte varint")
    expect_varint_decode_error(from_hex("800040"), 0, "truncated 4-byte varint")
    expect_varint_decode_error(from_hex("c0000000400000"), 0, "truncated 8-byte varint")
    expect_varint_decode_error(from_hex("25"), 1, "offset at end")
    expect_varint_decode_error(from_hex("25"), -1, "negative offset")

    // Exact varint decoding rejects trailing bytes.
    when tls_quic.decode_exact_varint(from_hex("25")) is {
        Result.ok(value: v) => { testing.equal(v, 37, "exact varint") }
        Result.error(problem: e) => { testing.fail("exact varint: " + e.message) }
    }
    when tls_quic.decode_exact_varint(from_hex("2500")) is {
        Result.ok(value: _) => { testing.fail("exact varint accepted trailing byte") }
        Result.error(problem: _) => { }
    }
    when tls_quic.decode_exact_varint(bytes.new()) is {
        Result.ok(value: _) => { testing.fail("exact varint accepted empty input") }
        Result.error(problem: _) => { }
    }
}

function test_frames_basic() {
    check_frame_hex(tls_quic.frame_padding(), "00", "PADDING")
    check_frame_hex(tls_quic.frame_ping(), "01", "PING")
    check_frame_hex(tls_quic.frame_handshake_done(), "1e", "HANDSHAKE_DONE")

    // ACK with two ranges and ECN.
    let mutable mut_ranges: [TlsQUICACKRange] = []
    mut_ranges.push(TlsQUICACKRange(gap: 2, length: 3))
    mut_ranges.push(TlsQUICACKRange(gap: 0, length: 1))
    let ack = tls_quic.frame_ack(100, 25, 10, mut_ranges)
    check_frame_hex(ack, "02406419020a02030001", "ACK")
    let parsed_ack = parse_frame_or_fail(from_hex("02406419020a02030001"), "ACK parse")
    testing.equal(parsed_ack.kind, 0x02, "ACK kind")
    testing.equal(parsed_ack.largest_acknowledged, 100, "ACK largest")
    testing.equal(parsed_ack.ack_delay, 25, "ACK delay")
    testing.equal(parsed_ack.ack_first_range, 10, "ACK first range")
    testing.equal(parsed_ack.ack_ranges.length(), 2, "ACK range count")
    testing.equal(parsed_ack.ack_ranges[0].gap, 2, "ACK gap 0")
    testing.equal(parsed_ack.ack_ranges[0].length, 3, "ACK length 0")
    testing.equal(parsed_ack.ack_ranges[1].gap, 0, "ACK gap 1")
    testing.equal(parsed_ack.ack_ranges[1].length, 1, "ACK length 1")

    let empty_ranges: [TlsQUICACKRange] = []
    let ack_ecn = tls_quic.frame_ack_ecn(5, 0, 5, empty_ranges, 1, 2, 3)
    check_frame_hex(ack_ecn, "0305000005010203", "ACK ECN")
    let parsed_ecn = parse_frame_or_fail(from_hex("0305000005010203"), "ACK ECN parse")
    testing.equal(parsed_ecn.kind, 0x03, "ACK ECN kind")
    testing.equal(parsed_ecn.ecn_ect0_count, 1, "ACK ECN ect0")
    testing.equal(parsed_ecn.ecn_ect1_count, 2, "ACK ECN ect1")
    testing.equal(parsed_ecn.ecn_ce_count, 3, "ACK ECN ce")

    // ACK error cases.
    expect_frame_encode_error(tls_quic.frame_ack(5, 0, 6, empty_ranges), "ACK first range > largest")
    let mutable mut_bad_gap: [TlsQUICACKRange] = []
    mut_bad_gap.push(TlsQUICACKRange(gap: 20, length: 0))
    expect_frame_encode_error(tls_quic.frame_ack(5, 0, 5, mut_bad_gap), "ACK gap underflow")
    let mutable mut_bad_len: [TlsQUICACKRange] = []
    mut_bad_len.push(TlsQUICACKRange(gap: 0, length: 5))
    expect_frame_encode_error(tls_quic.frame_ack(5, 0, 5, mut_bad_len), "ACK range length underflow")
    expect_frame_parse_error(from_hex("02050a0605"), "ACK parse first range > largest")
    expect_frame_parse_error(from_hex("02"), "ACK truncated")

    check_frame_hex(tls_quic.frame_reset_stream(4, 256, 1000), "0404410043e8", "RESET_STREAM")
    let parsed_reset = parse_frame_or_fail(from_hex("0404410043e8"), "RESET_STREAM parse")
    testing.equal(parsed_reset.stream_id, 4, "RESET_STREAM id")
    testing.equal(parsed_reset.error_code, 256, "RESET_STREAM error")
    testing.equal(parsed_reset.final_size, 1000, "RESET_STREAM final size")

    check_frame_hex(tls_quic.frame_stop_sending(4, 7), "050407", "STOP_SENDING")
    let parsed_stop = parse_frame_or_fail(from_hex("050407"), "STOP_SENDING parse")
    testing.equal(parsed_stop.stream_id, 4, "STOP_SENDING id")
    testing.equal(parsed_stop.error_code, 7, "STOP_SENDING error")

    let payload = bytes.from_string("hello")
    check_frame_hex(tls_quic.frame_crypto(1000, payload), "0643e80568656c6c6f", "CRYPTO")
    let parsed_crypto = parse_frame_or_fail(from_hex("0643e80568656c6c6f"), "CRYPTO parse")
    testing.equal(parsed_crypto.offset, 1000, "CRYPTO offset")
    testing.is_true(bytes.equal(parsed_crypto.data, payload), "CRYPTO data")
    expect_frame_parse_error(from_hex("060005"), "CRYPTO truncated data")
    expect_frame_parse_error(from_hex("06"), "CRYPTO truncated header")

    let token = bytes.from_string("token-bytes")
    let parsed_token_frame = parse_frame_or_fail(encode_frame_or_fail(tls_quic.frame_new_token(token), "NEW_TOKEN"), "NEW_TOKEN parse")
    testing.is_true(bytes.equal(parsed_token_frame.token, token), "NEW_TOKEN token")
    check_frame_hex(tls_quic.frame_new_token(bytes.from_string("t")), "070174", "NEW_TOKEN one byte")
    expect_frame_encode_error(tls_quic.frame_new_token(bytes.new()), "NEW_TOKEN empty encode")
    expect_frame_parse_error(from_hex("0700"), "NEW_TOKEN empty parse")
    expect_frame_parse_error(from_hex("0705aabb"), "NEW_TOKEN truncated")
}

function test_frames_stream_and_flow() {
    let payload = bytes.from_string("abc")
    check_frame_hex(tls_quic.frame_stream(4, 0, payload, false), "0a0403616263", "STREAM len")
    check_frame_hex(tls_quic.frame_stream(4, 10, payload, true), "0f040a03616263", "STREAM off len fin")
    check_frame_hex(tls_quic.frame_stream_raw(0x09, 2, 0, payload, true), "0902616263", "STREAM fin no len")
    check_frame_hex(tls_quic.frame_stream_raw(0x0c, 2, 10, payload, false), "0c020a616263", "STREAM off no len")

    let parsed_stream = parse_frame_or_fail(from_hex("0f040a03616263"), "STREAM parse")
    testing.equal(parsed_stream.kind, 0x0f, "STREAM kind")
    testing.equal(parsed_stream.stream_id, 4, "STREAM id")
    testing.equal(parsed_stream.offset, 10, "STREAM offset")
    testing.is_true(parsed_stream.fin, "STREAM fin")
    testing.is_true(bytes.equal(parsed_stream.data, payload), "STREAM data")

    expect_frame_encode_error(tls_quic.frame_stream_raw(0x08, 1, 5, payload, false), "STREAM offset without flag")
    expect_frame_encode_error(tls_quic.frame_stream_raw(0x08, 1, 0, payload, true), "STREAM fin mismatch")
    expect_frame_parse_error(from_hex("0a04056162"), "STREAM truncated data")
    expect_frame_parse_error(from_hex("0a04"), "STREAM missing length")
    expect_frame_parse_error(from_hex("0a"), "STREAM missing stream id")

    check_frame_hex(tls_quic.frame_max_data(999999), "10800f423f", "MAX_DATA")
    let parsed_max = parse_frame_or_fail(from_hex("10800f423f"), "MAX_DATA parse")
    testing.equal(parsed_max.value, 999999, "MAX_DATA value")

    check_frame_hex(tls_quic.frame_max_stream_data(8, 4294967295), "1108c0000000ffffffff", "MAX_STREAM_DATA")
    let parsed_msd = parse_frame_or_fail(from_hex("1108c0000000ffffffff"), "MAX_STREAM_DATA parse")
    testing.equal(parsed_msd.stream_id, 8, "MAX_STREAM_DATA id")
    testing.equal(parsed_msd.value, 4294967295, "MAX_STREAM_DATA value")

    check_frame_hex(tls_quic.frame_max_streams(100, true), "124064", "MAX_STREAMS bidi")
    check_frame_hex(tls_quic.frame_max_streams(5, false), "1305", "MAX_STREAMS uni")
    let max_bidi = parse_frame_or_fail(from_hex("124064"), "MAX_STREAMS bidi parse")
    testing.equal(max_bidi.kind, 0x12, "MAX_STREAMS bidi kind")
    testing.equal(max_bidi.value, 100, "MAX_STREAMS value")
    let max_uni = parse_frame_or_fail(from_hex("1305"), "MAX_STREAMS uni parse")
    testing.equal(max_uni.kind, 0x13, "MAX_STREAMS uni kind")
    expect_frame_encode_error(tls_quic.frame_max_streams(1152921504606846977, true), "MAX_STREAMS above 2^60")
    check_frame_hex(tls_quic.frame_max_streams(1152921504606846976, true), "12d000000000000000", "MAX_STREAMS 2^60")
    expect_frame_parse_error(from_hex("12d000000000000001"), "MAX_STREAMS parse above 2^60")

    check_frame_hex(tls_quic.frame_data_blocked(500), "1441f4", "DATA_BLOCKED")
    check_frame_hex(tls_quic.frame_stream_data_blocked(6, 500), "150641f4", "STREAM_DATA_BLOCKED")
    let parsed_sdb = parse_frame_or_fail(from_hex("150641f4"), "STREAM_DATA_BLOCKED parse")
    testing.equal(parsed_sdb.stream_id, 6, "STREAM_DATA_BLOCKED id")
    testing.equal(parsed_sdb.value, 500, "STREAM_DATA_BLOCKED value")

    check_frame_hex(tls_quic.frame_streams_blocked(77, true), "16404d", "STREAMS_BLOCKED bidi")
    check_frame_hex(tls_quic.frame_streams_blocked(77, false), "17404d", "STREAMS_BLOCKED uni")
    let sb = parse_frame_or_fail(from_hex("17404d"), "STREAMS_BLOCKED parse")
    testing.equal(sb.kind, 0x17, "STREAMS_BLOCKED uni kind")
    testing.equal(sb.value, 77, "STREAMS_BLOCKED value")
    expect_frame_encode_error(tls_quic.frame_streams_blocked(1152921504606846977, false), "STREAMS_BLOCKED above 2^60")
    expect_frame_parse_error(from_hex("16d000000000000001"), "STREAMS_BLOCKED parse above 2^60")
}

function test_frames_ids_close_and_lists() {
    let cid = from_hex("0102030405060708")
    let token = from_hex("000102030405060708090a0b0c0d0e0f")
    let nci = tls_quic.frame_new_connection_id(3, 1, cid, token)
    check_frame_hex(nci, "180301080102030405060708000102030405060708090a0b0c0d0e0f", "NEW_CONNECTION_ID")
    let parsed_nci = parse_frame_or_fail(from_hex("180301080102030405060708000102030405060708090a0b0c0d0e0f"), "NEW_CONNECTION_ID parse")
    testing.equal(parsed_nci.sequence_number, 3, "NEW_CONNECTION_ID seq")
    testing.equal(parsed_nci.retire_prior_to, 1, "NEW_CONNECTION_ID retire")
    testing.is_true(bytes.equal(parsed_nci.connection_id, cid), "NEW_CONNECTION_ID cid")
    testing.is_true(bytes.equal(parsed_nci.reset_token, token), "NEW_CONNECTION_ID token")

    expect_frame_encode_error(tls_quic.frame_new_connection_id(1, 2, cid, token), "NEW_CONNECTION_ID retire > seq")
    expect_frame_encode_error(tls_quic.frame_new_connection_id(1, 0, bytes.new(), token), "NEW_CONNECTION_ID empty cid")
    let cid21 = from_hex("000102030405060708090a0b0c0d0e0f1011121314")
    expect_frame_encode_error(tls_quic.frame_new_connection_id(1, 0, cid21, token), "NEW_CONNECTION_ID cid too long")
    expect_frame_encode_error(tls_quic.frame_new_connection_id(1, 0, cid, from_hex("000102030405060708090a0b0c0d0e")), "NEW_CONNECTION_ID token short")
    expect_frame_parse_error(from_hex("18010000"), "NEW_CONNECTION_ID truncated cid len")
    expect_frame_parse_error(from_hex("180100200001"), "NEW_CONNECTION_ID parse cid len 0")
    expect_frame_parse_error(from_hex("18010015000102030405060708090a0b0c0d0e0f1011121314000102030405060708090a0b0c0d0e0f"), "NEW_CONNECTION_ID parse cid too long")
    expect_frame_parse_error(from_hex("180102010102030405060708000102030405060708090a0b0c0d0e0f"), "NEW_CONNECTION_ID parse retire > seq")
    expect_frame_parse_error(from_hex("1801000101020304050607080001020304050607"), "NEW_CONNECTION_ID parse token truncated")

    check_frame_hex(tls_quic.frame_retire_connection_id(9), "1909", "RETIRE_CONNECTION_ID")
    check_frame_hex(tls_quic.frame_retire_connection_id(64), "194040", "RETIRE_CONNECTION_ID varint")

    let path = from_hex("1122334455667788")
    check_frame_hex(tls_quic.frame_path_challenge(path), "1a1122334455667788", "PATH_CHALLENGE")
    check_frame_hex(tls_quic.frame_path_response(path), "1b1122334455667788", "PATH_RESPONSE")
    let parsed_challenge = parse_frame_or_fail(from_hex("1a1122334455667788"), "PATH_CHALLENGE parse")
    testing.is_true(bytes.equal(parsed_challenge.path_data, path), "PATH_CHALLENGE data")
    expect_frame_encode_error(tls_quic.frame_path_challenge(from_hex("11223344556677")), "PATH_CHALLENGE short")
    expect_frame_encode_error(tls_quic.frame_path_response(from_hex("112233445566778899")), "PATH_RESPONSE long")
    expect_frame_parse_error(from_hex("1a11223344556677"), "PATH_CHALLENGE parse short")

    let reason = bytes.from_string("oops")
    check_frame_hex(tls_quic.frame_connection_close(10, 6, reason, false), "1c0a06046f6f7073", "CONNECTION_CLOSE transport")
    let parsed_close = parse_frame_or_fail(from_hex("1c0a06046f6f7073"), "CONNECTION_CLOSE parse")
    testing.equal(parsed_close.kind, 0x1c, "CONNECTION_CLOSE kind")
    testing.equal(parsed_close.error_code, 10, "CONNECTION_CLOSE error")
    testing.equal(parsed_close.frame_type, 6, "CONNECTION_CLOSE frame type")
    testing.is_true(bytes.equal(parsed_close.reason, reason), "CONNECTION_CLOSE reason")

    check_frame_hex(tls_quic.frame_connection_close(7, 0, bytes.from_string("bye"), true), "1d0703627965", "CONNECTION_CLOSE application")
    let parsed_app = parse_frame_or_fail(from_hex("1d0703627965"), "CONNECTION_CLOSE app parse")
    testing.equal(parsed_app.kind, 0x1d, "CONNECTION_CLOSE app kind")
    testing.equal(parsed_app.frame_type, 0, "CONNECTION_CLOSE app frame type")
    testing.is_true(bytes.equal(parsed_app.reason, bytes.from_string("bye")), "CONNECTION_CLOSE app reason")

    let long_reason = bytes.new()
    let mutable i = 0
    while i < 1024 {
        bytes.append(long_reason, 65)
        i += 1
    }
    expect_frame_encode_error(tls_quic.frame_connection_close(0, 0, long_reason, false), "CONNECTION_CLOSE reason too long")
    let too_long_bytes = cat(from_hex("1c0000"), cat(encode_varint_or_fail(1024, "reason len"), long_reason))
    expect_frame_parse_error(too_long_bytes, "CONNECTION_CLOSE parse reason too long")
    let max_reason = bytes.new()
    let mutable j = 0
    while j < 1023 {
        bytes.append(max_reason, 65)
        j += 1
    }
    let max_close = encode_frame_or_fail(tls_quic.frame_connection_close(0, 0, max_reason, false), "CONNECTION_CLOSE max reason")
    let parsed_max_close = parse_frame_or_fail(max_close, "CONNECTION_CLOSE max parse")
    testing.equal(bytes.length(parsed_max_close.reason), 1023, "CONNECTION_CLOSE max reason len")

    // Unknown and malformed frames.
    expect_frame_encode_error(tls_quic.frame_new(0x1f), "unknown frame encode")
    expect_frame_parse_error(from_hex("1f"), "unknown frame parse")
    expect_frame_parse_error(from_hex("4001"), "non-minimal frame type")
    expect_frame_parse_error(bytes.new(), "empty frame parse")
    expect_frame_parse_error(from_hex("01ff"), "trailing bytes after frame")

    // Multiple frames in one datagram.
    let datagram = cat(from_hex("0100"), cat(
        encode_frame_or_fail(tls_quic.frame_max_data(9), "multi max data"),
        encode_frame_or_fail(tls_quic.frame_stream(4, 0, bytes.from_string("xy"), false), "multi stream")))
    when tls_quic.frames_parse(datagram) is {
        Result.ok(value: frames) => {
            testing.equal(frames.length(), 4, "frames_parse count")
            testing.equal(frames[0].kind, 0x01, "frames_parse ping")
            testing.equal(frames[1].kind, 0x00, "frames_parse padding")
            testing.equal(frames[2].kind, 0x10, "frames_parse max data")
            testing.equal(frames[2].value, 9, "frames_parse max data value")
            testing.equal(frames[3].kind, 0x0a, "frames_parse stream")
            testing.is_true(bytes.equal(frames[3].data, bytes.from_string("xy")), "frames_parse stream data")
        }
        Result.error(problem: e) => { testing.fail("frames_parse failed: " + e.message) }
    }
    when tls_quic.frame_parse_at(datagram, 2) is {
        Result.ok(value: parsed_at) => {
            testing.equal(parsed_at.length, 2, "frame_parse_at length")
            testing.equal(parsed_at.frame.kind, 0x10, "frame_parse_at kind")
        }
        Result.error(problem: e) => { testing.fail("frame_parse_at failed: " + e.message) }
    }
    expect_frame_parse_error(from_hex("0102"), "frames_parse truncated")
}

function test_transport_parameters_roundtrip() {
    // Empty parameters.
    let empty = tls_quic.transport_parameters_new()
    testing.equal(to_hex(encode_params_or_fail(empty, "empty params")), "", "empty params encode")
    let decoded_empty = decode_params_or_fail(bytes.new(), "empty params decode")
    testing.is_false(decoded_empty.disable_active_migration, "empty params disable migration")
    testing.is_false(option_has_value(decoded_empty.initial_source_connection_id), "empty params no cid")

    // Single-parameter known encodings.
    let mutable one = tls_quic.transport_parameters_new()
    one.max_idle_timeout = Option.some(value: 0)
    testing.equal(to_hex(encode_params_or_fail(one, "max_idle_timeout 0")), "010100", "max_idle_timeout 0 encode")
    let mutable two = tls_quic.transport_parameters_new()
    two.max_idle_timeout = Option.some(value: 30000)
    testing.equal(to_hex(encode_params_or_fail(two, "max_idle_timeout 30000")), "010480007530", "max_idle_timeout 30000 encode")
    let mutable disable = tls_quic.transport_parameters_new()
    disable.disable_active_migration = true
    testing.equal(to_hex(encode_params_or_fail(disable, "disable_active_migration")), "0c00", "disable_active_migration encode")

    // Full parameter set covering every defined parameter.
    let cid_od = from_hex("a1a2a3a4a5a6a7a8")
    let cid_init = from_hex("b1b2b3b4b5b6b7b8")
    let cid_retry = from_hex("c1c2c3c4c5c6c7c8")
    let reset = from_hex("000102030405060708090a0b0c0d0e0f")
    let ipv6 = from_hex("00000000000000000000000000000001")
    let preferred_cid = from_hex("d1d2d3d4")
    let pa = TlsQUICPreferredAddress(
        ipv4: from_hex("7f000001"),
        ipv4_port: 4433,
        ipv6: ipv6,
        ipv6_port: 443,
        connection_id: preferred_cid,
        stateless_reset_token: reset)
    let mutable full = tls_quic.transport_parameters_new()
    full.original_destination_connection_id = Option.some(value: cid_od)
    full.max_idle_timeout = Option.some(value: 30000)
    full.stateless_reset_token = Option.some(value: reset)
    full.max_udp_payload_size = Option.some(value: 1452)
    full.initial_max_data = Option.some(value: 1000000)
    full.initial_max_stream_data_bidi_local = Option.some(value: 256)
    full.initial_max_stream_data_bidi_remote = Option.some(value: 512)
    full.initial_max_stream_data_uni = Option.some(value: 1024)
    full.initial_max_streams_bidi = Option.some(value: 100)
    full.initial_max_streams_uni = Option.some(value: 3)
    full.ack_delay_exponent = Option.some(value: 20)
    full.max_ack_delay = Option.some(value: 16383)
    full.disable_active_migration = true
    full.preferred_address = Option.some(value: pa)
    full.active_connection_id_limit = Option.some(value: 2)
    full.initial_source_connection_id = Option.some(value: cid_init)
    full.retry_source_connection_id = Option.some(value: cid_retry)

    let encoded = encode_params_or_fail(full, "full params")
    let decoded = decode_params_or_fail(encoded, "full params decode")
    expect_option_bytes(decoded.original_destination_connection_id, cid_od, "full original_destination_connection_id")
    expect_option_int(decoded.max_idle_timeout, 30000, "full max_idle_timeout")
    expect_option_bytes(decoded.stateless_reset_token, reset, "full stateless_reset_token")
    expect_option_int(decoded.max_udp_payload_size, 1452, "full max_udp_payload_size")
    expect_option_int(decoded.initial_max_data, 1000000, "full initial_max_data")
    expect_option_int(decoded.initial_max_stream_data_bidi_local, 256, "full stream data bidi local")
    expect_option_int(decoded.initial_max_stream_data_bidi_remote, 512, "full stream data bidi remote")
    expect_option_int(decoded.initial_max_stream_data_uni, 1024, "full stream data uni")
    expect_option_int(decoded.initial_max_streams_bidi, 100, "full max streams bidi")
    expect_option_int(decoded.initial_max_streams_uni, 3, "full max streams uni")
    expect_option_int(decoded.ack_delay_exponent, 20, "full ack_delay_exponent")
    expect_option_int(decoded.max_ack_delay, 16383, "full max_ack_delay")
    testing.is_true(decoded.disable_active_migration, "full disable_active_migration")
    testing.is_true(option_has_value(decoded.preferred_address), "full preferred_address present")
    when decoded.preferred_address is {
        Option.some(value: decoded_pa) => {
            testing.is_true(bytes.equal(decoded_pa.ipv4, from_hex("7f000001")), "full preferred ipv4")
            testing.equal(decoded_pa.ipv4_port, 4433, "full preferred ipv4 port")
            testing.is_true(bytes.equal(decoded_pa.ipv6, ipv6), "full preferred ipv6")
            testing.equal(decoded_pa.ipv6_port, 443, "full preferred ipv6 port")
            testing.is_true(bytes.equal(decoded_pa.connection_id, preferred_cid), "full preferred cid")
            testing.is_true(bytes.equal(decoded_pa.stateless_reset_token, reset), "full preferred token")
        }
        Option.none => { testing.fail("full preferred_address missing after decode") }
    }
    expect_option_int(decoded.active_connection_id_limit, 2, "full active_connection_id_limit")
    expect_option_bytes(decoded.initial_source_connection_id, cid_init, "full initial_source_connection_id")
    expect_option_bytes(decoded.retry_source_connection_id, cid_retry, "full retry_source_connection_id")

    // Re-encoding the decoded parameters must be byte-identical.
    let reencoded = encode_params_or_fail(decoded, "full params reencode")
    testing.is_true(bytes.equal(encoded, reencoded), "full params reencode identical")

    // Verify parameter IDs are strictly increasing in the wire encoding.
    let mutable cursor = TlsQUICCursor(data: encoded, pos: 0)
    let mutable last_seen = -1
    let mutable count = 0
    while cursor.pos < bytes.length(encoded) {
        let id_res = tls_quic.cursor_read_varint(cursor)
        when id_res is {
            Result.ok(value: id) => {
                testing.is_true(id > last_seen, "parameter IDs ascending")
                last_seen = id
                let len_res = tls_quic.cursor_read_varint(cursor)
                when len_res is {
                    Result.ok(value: plen) => {
                        let value_res = tls_quic.cursor_read_bytes(cursor, plen)
                        when value_res is {
                            Result.ok(value: _) => { }
                            Result.error(problem: e) => { testing.fail("cursor skip failed: " + e.message) }
                        }
                    }
                    Result.error(problem: e) => { testing.fail("cursor len failed: " + e.message) }
                }
            }
            Result.error(problem: e) => { testing.fail("cursor id failed: " + e.message) }
        }
        count += 1
    }
    testing.equal(count, 17, "full params contains all 17 parameters")

    // Preferred address with a 20-byte connection ID is accepted.
    let cid20 = from_hex("000102030405060708090a0b0c0d0e0f10111213")
    let pa20 = TlsQUICPreferredAddress(
        ipv4: from_hex("00000000"),
        ipv4_port: 0,
        ipv6: from_hex("00000000000000000000000000000000"),
        ipv6_port: 0,
        connection_id: cid20,
        stateless_reset_token: reset)
    let mutable mut_pa20 = tls_quic.transport_parameters_new()
    mut_pa20.preferred_address = Option.some(value: pa20)
    let decoded_pa20 = decode_params_or_fail(encode_params_or_fail(mut_pa20, "preferred cid20"), "preferred cid20 decode")
    when decoded_pa20.preferred_address is {
        Option.some(value: p) => {
            testing.equal(bytes.length(p.connection_id), 20, "preferred cid20 length")
            testing.is_true(bytes.equal(p.connection_id, cid20), "preferred cid20 value")
        }
        Option.none => { testing.fail("preferred cid20 missing") }
    }
}

function test_transport_parameter_validation() {
    let cid = from_hex("0102030405060708")
    let token = from_hex("000102030405060708090a0b0c0d0e0f")

    // Unknown parameters are ignored, but ordering and duplicate rules still apply.
    let unknown = make_param(0x1f, from_hex("010203"))
    let decoded_unknown = decode_params_or_fail(unknown, "unknown param")
    testing.is_false(option_has_value(decoded_unknown.initial_source_connection_id), "unknown param ignored")
    let duplicate_unknown = cat(unknown, unknown)
    expect_params_decode_error(duplicate_unknown, "duplicate unknown param")

    // Duplicate and out-of-order parameters are rejected.
    let p1 = make_varint_param(0x01, 10)
    let p4 = make_varint_param(0x04, 20)
    expect_params_decode_error(cat(p1, p1), "duplicate param id 1")
    expect_params_decode_error(cat(p4, p1), "out-of-order params")

    // Truncated parameter headers/values.
    expect_params_decode_error(from_hex("01"), "truncated param length")
    expect_params_decode_error(from_hex("0102"), "truncated param value")
    expect_params_decode_error(from_hex("4001"), "non-minimal param id")
    expect_params_decode_error(from_hex("010200"), "varint param with trailing bytes")
    expect_params_decode_error(from_hex("0100"), "empty varint param")

    // max_udp_payload_size bounds (>= 1200).
    expect_params_decode_error(make_varint_param(0x03, 1199), "max_udp_payload_size 1199 decode")
    let mutable udp_ok = tls_quic.transport_parameters_new()
    udp_ok.max_udp_payload_size = Option.some(value: 1200)
    let decoded_udp = decode_params_or_fail(encode_params_or_fail(udp_ok, "max_udp_payload_size 1200"), "max_udp_payload_size 1200 decode")
    expect_option_int(decoded_udp.max_udp_payload_size, 1200, "max_udp_payload_size boundary")
    let mutable udp_bad = tls_quic.transport_parameters_new()
    udp_bad.max_udp_payload_size = Option.some(value: 1199)
    expect_params_encode_error(udp_bad, "max_udp_payload_size 1199 encode")

    // Stream limit bounds (<= 2^60).
    let mutable streams_ok = tls_quic.transport_parameters_new()
    streams_ok.initial_max_streams_bidi = Option.some(value: 1152921504606846976)
    let decoded_streams = decode_params_or_fail(encode_params_or_fail(streams_ok, "max streams 2^60"), "max streams 2^60 decode")
    expect_option_int(decoded_streams.initial_max_streams_bidi, 1152921504606846976, "initial_max_streams_bidi 2^60")
    let mutable streams_bad = tls_quic.transport_parameters_new()
    streams_bad.initial_max_streams_bidi = Option.some(value: 1152921504606846977)
    expect_params_encode_error(streams_bad, "initial_max_streams_bidi above 2^60")
    streams_bad.initial_max_streams_bidi = Option.none
    streams_bad.initial_max_streams_uni = Option.some(value: 1152921504606846977)
    expect_params_encode_error(streams_bad, "initial_max_streams_uni above 2^60")
    expect_params_decode_error(make_varint_param(0x08, 1152921504606846977), "initial_max_streams_bidi decode above 2^60")
    expect_params_decode_error(make_varint_param(0x09, 1152921504606846977), "initial_max_streams_uni decode above 2^60")

    // ack_delay_exponent bounds (<= 20).
    let mutable ack_exp_ok = tls_quic.transport_parameters_new()
    ack_exp_ok.ack_delay_exponent = Option.some(value: 20)
    let decoded_ack_exp = decode_params_or_fail(encode_params_or_fail(ack_exp_ok, "ack exponent 20"), "ack exponent 20 decode")
    expect_option_int(decoded_ack_exp.ack_delay_exponent, 20, "ack_delay_exponent boundary")
    let mutable ack_exp_bad = tls_quic.transport_parameters_new()
    ack_exp_bad.ack_delay_exponent = Option.some(value: 21)
    expect_params_encode_error(ack_exp_bad, "ack_delay_exponent 21 encode")
    expect_params_decode_error(make_varint_param(0x0a, 21), "ack_delay_exponent 21 decode")

    // max_ack_delay bounds (<= 16383).
    let mutable max_ack_ok = tls_quic.transport_parameters_new()
    max_ack_ok.max_ack_delay = Option.some(value: 16383)
    let decoded_max_ack = decode_params_or_fail(encode_params_or_fail(max_ack_ok, "max_ack_delay 16383"), "max_ack_delay 16383 decode")
    expect_option_int(decoded_max_ack.max_ack_delay, 16383, "max_ack_delay boundary")
    let mutable max_ack_bad = tls_quic.transport_parameters_new()
    max_ack_bad.max_ack_delay = Option.some(value: 16384)
    expect_params_encode_error(max_ack_bad, "max_ack_delay 16384 encode")
    expect_params_decode_error(make_varint_param(0x0b, 16384), "max_ack_delay 16384 decode")

    // active_connection_id_limit bounds (>= 2).
    let mutable active_ok = tls_quic.transport_parameters_new()
    active_ok.active_connection_id_limit = Option.some(value: 2)
    let decoded_active = decode_params_or_fail(encode_params_or_fail(active_ok, "active limit 2"), "active limit 2 decode")
    expect_option_int(decoded_active.active_connection_id_limit, 2, "active_connection_id_limit boundary")
    let mutable active_bad = tls_quic.transport_parameters_new()
    active_bad.active_connection_id_limit = Option.some(value: 1)
    expect_params_encode_error(active_bad, "active_connection_id_limit 1 encode")
    expect_params_decode_error(make_varint_param(0x0e, 1), "active_connection_id_limit 1 decode")

    // disable_active_migration must have an empty value.
    expect_params_decode_error(from_hex("0c0100"), "disable_active_migration nonempty")

    // Connection ID lengths (<= 20) and stateless reset token length (16).
    let cid21 = from_hex("000102030405060708090a0b0c0d0e0f1011121314")
    let mutable cid_bad = tls_quic.transport_parameters_new()
    cid_bad.original_destination_connection_id = Option.some(value: cid21)
    expect_params_encode_error(cid_bad, "original_destination_connection_id too long")
    cid_bad.original_destination_connection_id = Option.none
    cid_bad.initial_source_connection_id = Option.some(value: cid21)
    expect_params_encode_error(cid_bad, "initial_source_connection_id too long")
    cid_bad.initial_source_connection_id = Option.none
    cid_bad.retry_source_connection_id = Option.some(value: cid21)
    expect_params_encode_error(cid_bad, "retry_source_connection_id too long")
    expect_params_decode_error(make_param(0x0f, cid21), "initial_source_connection_id decode too long")
    expect_params_decode_error(make_param(0x10, cid21), "retry_source_connection_id decode too long")

    let mutable token_bad = tls_quic.transport_parameters_new()
    token_bad.stateless_reset_token = Option.some(value: from_hex("000102030405060708090a0b0c0d0e"))
    expect_params_encode_error(token_bad, "stateless_reset_token short encode")
    expect_params_decode_error(make_param(0x02, from_hex("000102030405060708090a0b0c0d0e")), "stateless_reset_token short decode")

}

function test_transport_parameter_preferred_address() {
    let cid = from_hex("0102030405060708")
    let token = from_hex("000102030405060708090a0b0c0d0e0f")
    let pa_ok = TlsQUICPreferredAddress(
        ipv4: from_hex("7f000001"),
        ipv4_port: 443,
        ipv6: from_hex("00000000000000000000000000000001"),
        ipv6_port: 8443,
        connection_id: cid,
        stateless_reset_token: token)
    let mutable params = tls_quic.transport_parameters_new()
    params.preferred_address = Option.some(value: pa_ok)
    let encoded = encode_params_or_fail(params, "preferred address params")
    let decoded = decode_params_or_fail(encoded, "preferred address params decode")
    testing.is_true(option_has_value(decoded.preferred_address), "preferred address present")
    when decoded.preferred_address is {
        Option.some(value: p) => {
            testing.is_true(bytes.equal(p.ipv4, pa_ok.ipv4), "preferred address ipv4")
            testing.equal(p.ipv4_port, 443, "preferred address ipv4 port")
            testing.is_true(bytes.equal(p.ipv6, pa_ok.ipv6), "preferred address ipv6")
            testing.equal(p.ipv6_port, 8443, "preferred address ipv6 port")
            testing.is_true(bytes.equal(p.connection_id, cid), "preferred address cid")
            testing.is_true(bytes.equal(p.stateless_reset_token, token), "preferred address token")
        }
        Option.none => { testing.fail("preferred address missing") }
    }

    let cid21 = from_hex("000102030405060708090a0b0c0d0e0f1011121314")
    let bad_cid = TlsQUICPreferredAddress(
        ipv4: pa_ok.ipv4, ipv4_port: 443, ipv6: pa_ok.ipv6, ipv6_port: 8443,
        connection_id: cid21, stateless_reset_token: token)
    let mutable mut_bad = tls_quic.transport_parameters_new()
    mut_bad.preferred_address = Option.some(value: bad_cid)
    expect_params_encode_error(mut_bad, "preferred address cid too long")
    let short_ipv4 = TlsQUICPreferredAddress(
        ipv4: from_hex("7f0000"), ipv4_port: 443, ipv6: pa_ok.ipv6, ipv6_port: 8443,
        connection_id: cid, stateless_reset_token: token)
    mut_bad.preferred_address = Option.some(value: short_ipv4)
    expect_params_encode_error(mut_bad, "preferred address ipv4 short")
    let bad_token = TlsQUICPreferredAddress(
        ipv4: pa_ok.ipv4, ipv4_port: 443, ipv6: pa_ok.ipv6, ipv6_port: 8443,
        connection_id: cid, stateless_reset_token: from_hex("0001"))
    mut_bad.preferred_address = Option.some(value: bad_token)
    expect_params_encode_error(mut_bad, "preferred address token short")
    let bad_port = TlsQUICPreferredAddress(
        ipv4: pa_ok.ipv4, ipv4_port: 70000, ipv6: pa_ok.ipv6, ipv6_port: 8443,
        connection_id: cid, stateless_reset_token: token)
    mut_bad.preferred_address = Option.some(value: bad_port)
    expect_params_encode_error(mut_bad, "preferred address port range")

    // Decode preferred address malformed values.
    let pa_wire = bytes.new()
    bytes.append_bytes(pa_wire, pa_ok.ipv4)
    tls_quic.append_u16(pa_wire, pa_ok.ipv4_port)
    bytes.append_bytes(pa_wire, pa_ok.ipv6)
    tls_quic.append_u16(pa_wire, pa_ok.ipv6_port)
    bytes.append(pa_wire, bytes.length(pa_ok.connection_id))
    bytes.append_bytes(pa_wire, pa_ok.connection_id)
    bytes.append_bytes(pa_wire, pa_ok.stateless_reset_token)
    testing.equal(bytes.length(pa_wire), 4 + 2 + 16 + 2 + 1 + 8 + 16, "preferred address wire length")
    let valid_pref = make_param(0x0d, pa_wire)
    let decoded_pref = decode_params_or_fail(valid_pref, "manual preferred address")
    testing.is_true(option_has_value(decoded_pref.preferred_address), "manual preferred address decoded")
    expect_params_decode_error(make_param(0x0d, bytes.slice(pa_wire, 0, 40)), "preferred address truncated")
    expect_params_decode_error(make_param(0x0d, cat(pa_wire, from_hex("00"))), "preferred address trailing byte")
    // CID length field says 21.
    let bad_len_wire = bytes.new()
    bytes.append_bytes(bad_len_wire, bytes.slice(pa_wire, 0, 24))
    bytes.append(bad_len_wire, 21)
    bytes.append_bytes(bad_len_wire, from_hex("000102030405060708090a0b0c0d0e0f1011121314"))
    bytes.append_bytes(bad_len_wire, token)
    expect_params_decode_error(make_param(0x0d, bad_len_wire), "preferred address cid len 21")
}

function test_transport_parameter_roles_and_integration() {
    let cid = from_hex("0102030405060708")
    let odcid = from_hex("1112131415161718")

    // Client-sent parameters: must include initial_source_connection_id.
    let mutable mut_client = tls_quic.transport_parameters_new()
    mut_client.initial_source_connection_id = Option.some(value: cid)
    when tls_quic.transport_parameters_validate(mut_client, true) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("valid client params rejected: " + e.message) }
    }
    let mutable missing_client = tls_quic.transport_parameters_new()
    when tls_quic.transport_parameters_validate(missing_client, true) is {
        Result.ok(value: _) => { testing.fail("client params missing initial_source_connection_id accepted") }
        Result.error(problem: _) => { }
    }

    // Client must not send server-only parameters.
    let mutable mut_forbidden = tls_quic.transport_parameters_new()
    mut_forbidden.initial_source_connection_id = Option.some(value: cid)
    mut_forbidden.original_destination_connection_id = Option.some(value: odcid)
    when tls_quic.transport_parameters_validate(mut_forbidden, true) is {
        Result.ok(value: _) => { testing.fail("client original_destination_connection_id accepted") }
        Result.error(problem: _) => { }
    }
    mut_forbidden.original_destination_connection_id = Option.none
    mut_forbidden.stateless_reset_token = Option.some(value: from_hex("000102030405060708090a0b0c0d0e0f"))
    when tls_quic.transport_parameters_validate(mut_forbidden, true) is {
        Result.ok(value: _) => { testing.fail("client stateless_reset_token accepted") }
        Result.error(problem: _) => { }
    }
    mut_forbidden.stateless_reset_token = Option.none
    mut_forbidden.retry_source_connection_id = Option.some(value: cid)
    when tls_quic.transport_parameters_validate(mut_forbidden, true) is {
        Result.ok(value: _) => { testing.fail("client retry_source_connection_id accepted") }
        Result.error(problem: _) => { }
    }
    mut_forbidden.retry_source_connection_id = Option.none
    mut_forbidden.preferred_address = Option.some(value: TlsQUICPreferredAddress(
        ipv4: from_hex("7f000001"), ipv4_port: 443,
        ipv6: from_hex("00000000000000000000000000000001"), ipv6_port: 443,
        connection_id: cid, stateless_reset_token: from_hex("000102030405060708090a0b0c0d0e0f")))
    when tls_quic.transport_parameters_validate(mut_forbidden, true) is {
        Result.ok(value: _) => { testing.fail("client preferred_address accepted") }
        Result.error(problem: _) => { }
    }

    // Server-sent parameters: must include original_destination_connection_id and initial_source_connection_id.
    let mutable mut_server = tls_quic.transport_parameters_new()
    mut_server.initial_source_connection_id = Option.some(value: cid)
    mut_server.original_destination_connection_id = Option.some(value: odcid)
    mut_server.retry_source_connection_id = Option.some(value: cid)
    when tls_quic.transport_parameters_validate(mut_server, false) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("valid server params rejected: " + e.message) }
    }
    let mutable missing_odcid = tls_quic.transport_parameters_new()
    missing_odcid.initial_source_connection_id = Option.some(value: cid)
    when tls_quic.transport_parameters_validate(missing_odcid, false) is {
        Result.ok(value: _) => { testing.fail("server params missing original_destination_connection_id accepted") }
        Result.error(problem: _) => { }
    }

    // ClientHello builder wires the transport parameter codec into the handshake extension.
    let cfg = tls.default_config("localhost")
    let random = from_hex("000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f")
    let pubkey = from_hex("202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f")
    when tls_quic.build_client_hello_quic(cfg, random, pubkey, mut_client) is {
        Result.ok(value: message) => {
            testing.equal(tls_quic.message_type(message), tls.HANDSHAKE_CLIENT_HELLO, "ClientHello message type")
            let body = bytes.slice(message, 4, bytes.length(message))
            when tls.parse_client_hello(body) is {
                Result.ok(value: parsed) => {
                    testing.is_true(parsed.transport_parameters_present, "ClientHello contains transport parameters")
                    let expected = encode_params_or_fail(mut_client, "ClientHello expected params")
                    testing.is_true(bytes.equal(parsed.transport_parameters, expected), "ClientHello transport parameters match codec")
                }
                Result.error(problem: e) => { testing.fail("parse ClientHello failed: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("build ClientHello failed: " + e.message) }
    }

    // Connection helpers encode/decode peer parameters.
    let mutable q = tls_quic.quic_client(tls_quic.quic_config(tls.insecure_config("localhost")))
    testing.is_false(q.started, "new QUIC client not started")
    when tls_quic.quic_conn_set_transport_parameters_from_struct(q, mut_client) is {
        Result.ok(value: _) => { }
        Result.error(problem: e) => { testing.fail("set typed transport parameters failed: " + e.message) }
    }
    testing.is_true(q.has_transport_params, "typed setter sets has_transport_params")
    testing.is_true(bytes.equal(q.transport_params, encode_params_or_fail(mut_client, "typed setter bytes")), "typed setter stores encoded bytes")
    when tls_quic.quic_conn_peer_transport_parameters(q) is {
        Result.ok(value: _) => { testing.fail("peer params accepted before receipt") }
        Result.error(problem: _) => { }
    }
    q.peer_transport_params = encode_params_or_fail(mut_server, "peer server params")
    q.peer_transport_params_received = true
    when tls_quic.quic_conn_peer_transport_parameters(q) is {
        Result.ok(value: peer) => {
            expect_option_bytes(peer.initial_source_connection_id, cid, "peer params initial_source_connection_id")
            expect_option_bytes(peer.original_destination_connection_id, odcid, "peer params original_destination_connection_id")
        }
        Result.error(problem: e) => { testing.fail("peer transport parameters decode failed: " + e.message) }
    }
}

function main() {
    test_varints()
    test_frames_basic()
    test_frames_stream_and_flow()
    test_frames_ids_close_and_lists()
    test_transport_parameters_roundtrip()
    test_transport_parameter_validation()
    test_transport_parameter_preferred_address()
    test_transport_parameter_roles_and_integration()
    print("tls quic wire ok")
}
