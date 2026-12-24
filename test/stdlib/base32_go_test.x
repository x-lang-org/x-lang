import base32
import bytes
import errors
import testing

function expect_ok(enc: Base32Encoding, text: string, expected: string) {
    let result = base32.decode(enc, text)
    when result is {
        Result.ok(value: raw) => {
            when bytes.to_string(raw) is {
                Result.ok(value: s) => { testing.equal(s, expected, "decode " + text) }
                Result.error(problem: e) => { testing.fail("bytes.to_string: " + e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail("expected ok for [" + text + "]: " + e.message) }
    }
}

function expect_corrupt(enc: Base32Encoding, text: string, want_offset: integer, want_partial: string) {
    let result = base32.decode(enc, text)
    when result is {
        Result.ok(value: _) => { testing.fail("expected error for " + text) }
        Result.error(problem: e) => {
            testing.equal(e.code, want_offset, "offset for " + text)
            testing.equal(e.message, "illegal base32 data at input byte " + string(want_offset), "message for " + text)
            testing.is_true(errors.is_kind(result, ErrorKind.invalid_data), "kind for " + text)
        }
    }
    let (partial, offset) = base32.decode_partial(enc, text)
    testing.equal(offset, want_offset, "partial offset for " + text)
    let text_result = bytes.to_string(partial)
    testing.equal(errors.value_or(text_result, ""), want_partial, "partial bytes for " + text)
}

function main() {
    let std = base32.std_encoding()
    let np = base32.with_padding(std, base32.NO_PADDING)
    let fun = base32.with_padding(std, 64)
    // Encoding vectors and lengths.
    testing.equal(base32.encode(std, bytes.from_string("")), "")
    testing.equal(base32.encode(std, bytes.from_string("f")), "MY======")
    testing.equal(base32.encode(std, bytes.from_string("fo")), "MZXQ====")
    testing.equal(base32.encode(std, bytes.from_string("foo")), "MZXW6===")
    testing.equal(base32.encode(std, bytes.from_string("foob")), "MZXW6YQ=")
    testing.equal(base32.encode(std, bytes.from_string("fooba")), "MZXW6YTB")
    testing.equal(base32.encode(std, bytes.from_string("foobar")), "MZXW6YTBOI======")
    testing.equal(base32.encode(std, bytes.from_string("hello")), "NBSWY3DP")
    testing.equal(base32.encode(np, bytes.from_string("f")), "MY")
    testing.equal(base32.encode(np, bytes.from_string("foo")), "MZXW6")
    testing.equal(base32.encode(fun, bytes.from_string("foo")), "MZXW6@@@")
    testing.equal(base32.encode(fun, bytes.from_string("f")), "MY@@@@@@")
    testing.equal(base32.encoded_len(std, 0), 0)
    testing.equal(base32.encoded_len(std, 1), 8)
    testing.equal(base32.encoded_len(std, 4), 8)
    testing.equal(base32.encoded_len(std, 5), 8)
    testing.equal(base32.encoded_len(std, 6), 16)
    testing.equal(base32.encoded_len(np, 1), 2)
    testing.equal(base32.encoded_len(np, 4), 7)
    testing.equal(base32.encoded_len(np, 5), 8)
    testing.equal(base32.encoded_len(np, 6), 10)
    testing.equal(base32.decoded_len(std, 8), 5)
    testing.equal(base32.decoded_len(std, 4), 0)
    testing.equal(base32.decoded_len(np, 0), 0)
    testing.equal(base32.decoded_len(np, 4), 2)
    testing.equal(base32.decoded_len(np, 5), 3)
    testing.equal(base32.decoded_len(np, 7), 4)
    testing.equal(base32.decoded_len(np, 8), 5)
    testing.equal(base32.decoded_len(np, 10), 6)

    // Go encoding/base32 decode vectors (padded standard encoding).
    expect_ok(std, "", "")
    expect_ok(std, "MY======", "f")
    expect_ok(std, "MZXW6===", "foo")
    expect_ok(std, "MZXW6======", "foo")
    expect_ok(std, "MZXW6YT=", "foob")
    expect_ok(std, "MZXW6YTBOI======", "foobar")
    expect_ok(std, "MZXW6\nYTBOI======\r\n", "foobar")
    expect_ok(std, "MZXW6YTBOI=\r\n=====", "foobar")
    expect_ok(std, "NBSWY3DPO5XXE3DE", "helloworld")
    expect_corrupt(std, "MZXW6===MZXW6===", 5, "")
    expect_corrupt(std, "MZXW6Y=", 7, "")
    expect_corrupt(std, "M=", 1, "")
    expect_corrupt(std, "MZ=", 3, "")
    expect_corrupt(std, "MZX=====", 3, "")
    expect_corrupt(std, "====", 0, "")
    expect_corrupt(std, "A", 0, "")
    expect_corrupt(std, "MZXW6YB!", 7, "")
    expect_corrupt(std, "MZXW6", 0, "")
    expect_corrupt(std, "MZXW6YT", 0, "")
    expect_corrupt(std, "MZXW6YTBOI", 8, "fooba")
    expect_corrupt(std, "NBSWY3DPO5XXE3DEZZ", 16, "helloworld")
    expect_corrupt(std, "NBSWY3DPO5XXE3DEZZY", 16, "helloworld")

    // Unpadded decoding (WithPadding(NoPadding)).
    expect_ok(np, "MZXW6", "foo")
    expect_ok(np, "MZXW6Y", "")
    expect_ok(np, "MZXW6YT", "foob")
    expect_ok(np, "M", "")
    expect_ok(np, "MZXW6YTBOI", "foobar")
    expect_corrupt(np, "MZXW6===", 5, "")
    expect_corrupt(np, "MZXW6======", 5, "")
    expect_corrupt(np, "MZXW6YTBOI======", 10, "fooba")

    // Custom padding '@'.
    expect_ok(fun, "MZXW6@@@", "foo")
    expect_ok(fun, "MY@@@@@@", "f")
    expect_ok(fun, "MZXW6@@@@", "foo")
    expect_corrupt(fun, "MZXW6===", 5, "")
    expect_corrupt(fun, "MZXW6", 0, "")

    // Custom alphabet (NewEncoding) and hex alphabet.
    let custom_result = base32.new_encoding("0123456789abcdefghijklmnopqrstuv")
    let mutable custom = std
    when custom_result is {
        Result.ok(value: enc) => { custom = enc }
        Result.error(problem: e) => { testing.fail("custom encoding: " + e.message) }
    }
    testing.equal(base32.encode(custom, bytes.from_string("hello")), "d1imor3f")
    expect_ok(custom, "d1imor3f", "hello")
    let hex = base32.hex_encoding()
    testing.equal(base32.encode(hex, bytes.from_string("foobar")), "CPNMUOJ1E8======")
    expect_ok(hex, "CPNMUOJ1E8======", "foobar")
    // Malformed new_encoding inputs are invalid_input errors.
    testing.is_true(errors.is_kind(base32.new_encoding("short"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(base32.new_encoding("ABCDEFGHIJKLMNOPQRSTUVWXYZ23456\n"), ErrorKind.invalid_input))
    testing.is_true(errors.is_kind(base32.new_encoding("AACDEFGHIJKLMNOPQRSTUVWXYZ23456"), ErrorKind.invalid_input))

    // AppendDecode preserves partial output on corruption.
    let out = bytes.from_string("lead")
    let bad = base32.append_decode(std, out, "MZXW6YTBOI")
    testing.is_true(errors.is_error(bad))
    testing.equal(errors.value_or(bytes.to_string(out), ""), "leadfooba")

    // Streaming encoder: complete 5-byte groups are emitted on write, the
    // remainder only on close (Go NewEncoder buffering).
    let enc = base32.new_encoder(std)
    when base32.encoder_write(enc, bytes.from_string("hello")) is {
        Result.ok(value: n) => { testing.equal(n, 5) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.equal(enc.output, "NBSWY3DP")
    when base32.encoder_write(enc, bytes.from_string("a")) is {
        Result.ok(value: n) => { testing.equal(n, 1) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when base32.encoder_close(enc) is {
        Result.ok(value: text) => { testing.equal(text, "NBSWY3DPME======") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Streaming decoder: complete padded groups emit on read; the final padded
    // group is emitted when the remaining input arrives.
    let dec = base32.new_decoder(std)
    let _ = base32.decoder_write(dec, bytes.from_string("NBSWY3DP"))
    when base32.decoder_read(dec) is {
        Result.ok(value: part) => { testing.equal(errors.value_or(bytes.to_string(part), ""), "hello") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let _ = base32.decoder_write(dec, bytes.from_string("ME======"))
    when base32.decoder_close(dec) is {
        Result.ok(value: rest) => { testing.equal(errors.value_or(bytes.to_string(rest), ""), "a") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    // Go decoding is case-sensitive.
    expect_corrupt(std, "mzxw6===", 0, "")
    // Large round-trip.
    let big = bytes.new()
    let mutable i = 0
    while i < 777 {
        bytes.append(big, (i * 53 + 7) & 255)
        i += 1
    }
    let encoded_big = base32.encode(std, big)
    testing.equal(encoded_big.length(), base32.encoded_len(std, 777))
    when base32.decode(std, encoded_big) is {
        Result.ok(value: decoded) => { testing.is_true(bytes.equal(decoded, big)) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    write_string("base32 go test ok\n")
}
