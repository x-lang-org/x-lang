import bytes
import compression
import errors
import hex
import strings
import testing

function bytes_of(text: string) -> Bytes {
    return bytes.from_string(text)
}

function expect_text(result: Result<Bytes, Error>, expected: string) {
    when result is {
        Result.ok(value: data) => {
            let text_result = bytes.to_string(data)
            when text_result is {
                Result.ok(value: text) => { testing.equal(text, expected) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
}

function main() {
    let sample = "hello hello hello hello compression hello hello"
    let data = bytes_of(sample)
    let mutable raw_result = compression.deflate(data, 6)
    let mutable raw_data = bytes.new()
    when raw_result is {
        Result.ok(value: raw) => {
            raw_data = raw
            testing.is_true(bytes.length(raw) < bytes.length(data))
            expect_text(compression.inflate(raw), sample)
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let stored = compression.deflate(data, 0)
    when stored is {
        Result.ok(value: raw) => { expect_text(compression.inflate(raw), sample) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let empty = bytes.new()
    let levels = [0, 1, 6, 9]
    let mutable level_index = 0
    while level_index < levels.length() {
        let compressed = compression.deflate(data, levels[level_index])
        when compressed is {
            Result.ok(value: raw) => { expect_text(compression.inflate(raw), sample) }
            Result.error(problem: e) => { testing.fail(e.message) }
        }
        level_index += 1
    }
    let bad_level = compression.deflate(data, 10)
    testing.is_true(errors.is_kind(bad_level, ErrorKind.invalid_input))
    let empty_deflate = compression.deflate(empty, 6)
    when empty_deflate is {
        Result.ok(value: raw) => {
            let inflated = compression.inflate(raw)
            when inflated is {
                Result.ok(value: out) => { testing.equal(bytes.length(out), 0) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let zlib_result = compression.zlib_compress(data, 6)
    when zlib_result is {
        Result.ok(value: raw) => { expect_text(compression.zlib_decompress(raw), sample) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let gzip_result = compression.gzip_compress(data, 6)
    when gzip_result is {
        Result.ok(value: raw) => { expect_text(compression.gzip_decompress(raw), sample) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let empty_zlib = compression.zlib_compress(empty)
    when empty_zlib is {
        Result.ok(value: raw) => {
            let inflated = compression.zlib_decompress(raw)
            when inflated is {
                Result.ok(value: out) => { testing.equal(bytes.length(out), 0) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let empty_gzip = compression.gzip_compress(empty)
    when empty_gzip is {
        Result.ok(value: raw) => {
            let inflated = compression.gzip_decompress(raw)
            when inflated is {
                Result.ok(value: out) => { testing.equal(bytes.length(out), 0) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Static zlib/gzip vectors produced by a standard zlib implementation.
    let hello_zlib = hex.decode("789ccb48cdc9c90700062c0215")
    when hello_zlib is {
        Result.ok(value: raw) => { expect_text(compression.zlib_decompress(raw), "hello") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let empty_zlib_vector = hex.decode("789c030000000001")
    when empty_zlib_vector is {
        Result.ok(value: raw) => {
            let inflated = compression.zlib_decompress(raw)
            when inflated is {
                Result.ok(value: out) => { testing.equal(bytes.length(out), 0) }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let hello_gzip = hex.decode("1f8b08000000000002ffcb48cdc9c9070086a6103605000000")
    when hello_gzip is {
        Result.ok(value: raw) => { expect_text(compression.gzip_decompress(raw), "hello") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let phrase = strings.repeat("The quick brown fox jumps over the lazy dog. ", 3)
    let phrase_gzip = hex.decode("1f8b08000000000002ff0bc94855282ccd4cce56482aca2fcf5348cbaf50c82acd2d2856c82f4b2d5228014ae72456552aa4e4a7eb2984d04c310058001e0087000000")
    when phrase_gzip is {
        Result.ok(value: raw) => { expect_text(compression.gzip_decompress(raw), phrase) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }

    // Corrupt input, bounds and checksum failures.
    let reserved_block = bytes.new()
    bytes.append(reserved_block, 7)
    testing.is_true(errors.is_kind(compression.inflate(reserved_block), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(compression.inflate(bytes.slice(raw_data, 0, 2)), ErrorKind.invalid_data))
    let limit_result = compression.inflate(raw_data, 4)
    testing.is_true(errors.is_kind(limit_result, ErrorKind.out_of_range))
    let short_zlib = compression.zlib_decompress(bytes.new())
    testing.is_true(errors.is_kind(short_zlib, ErrorKind.invalid_data))
    when compression.zlib_compress(data, 6) is {
        Result.ok(value: good) => {
            let tampered = bytes.copy(good)
            let last = bytes.length(tampered) - 1
            let value = _runtime_bytes_get(tampered, last)
            bytes.set(tampered, last, value ^ 1)
            testing.is_true(errors.is_kind(compression.zlib_decompress(tampered), ErrorKind.invalid_data))
            let truncated = bytes.slice(good, 0, bytes.length(good) - 1)
            testing.is_true(errors.is_error(compression.zlib_decompress(truncated)))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when compression.gzip_compress(data, 6) is {
        Result.ok(value: good) => {
            let tampered = bytes.copy(good)
            let last = bytes.length(tampered) - 8
            let value = _runtime_bytes_get(tampered, last)
            bytes.set(tampered, last, value ^ 1)
            testing.is_true(errors.is_kind(compression.gzip_decompress(tampered), ErrorKind.invalid_data))
            let bad_magic = bytes.copy(good)
            bytes.set(bad_magic, 0, 0)
            testing.is_true(errors.is_kind(compression.gzip_decompress(bad_magic), ErrorKind.invalid_data))
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("compression ok")
}
