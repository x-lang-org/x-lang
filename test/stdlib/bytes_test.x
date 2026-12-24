import bytes
import errors
import testing
import utf8

function expect_scalar(result: Result<Utf8Scalar, Error>) -> Utf8Scalar {
    when result is {
        Result.ok(value: item) => { return item }
        Result.error(problem: e) => {
            testing.fail("unexpected error: {e.message}")
            return Utf8Scalar(character: 'A', next_offset: 0)
        }
    }
}

function make_bytes(values: [integer]) -> Bytes {
    let out = bytes.new(values.length())
    let mutable index = 0
    while index < values.length() {
        bytes.append(out, values[index])
        index += 1
    }
    return out
}

function text_of(data: Bytes) -> string {
    let converted = bytes.to_string(data)
    when converted is {
        Result.ok(value: value) => { return value }
        Result.error(problem: e) => {
            testing.fail("bytes.to_string failed: {e.message}")
            return ""
        }
    }
}

function main() {
    let data = bytes.new(2)
    testing.equal(bytes.length(data), 0)
    testing.is_true(bytes.is_empty(data))
    bytes.append(data, 65)
    bytes.append_string(data, "BC")
    bytes.append_bytes(data, bytes.from_string("D"))
    testing.equal(bytes.length(data), 4)
    testing.is_false(bytes.is_empty(data))
    testing.equal(text_of(data), "ABCD")

    let first = bytes.get(data, 0)
    when first is {
        Option.some(value: value) => { testing.equal(value, 65) }
        Option.none => { testing.fail("bytes.get should find index 0") }
    }
    testing.is_none(bytes.get(data, 4))
    testing.is_none(bytes.get(data, -1))

    bytes.set(data, 1, 122)
    testing.equal(text_of(data), "AzCD")

    let part = bytes.slice(data, 1, 3)
    testing.equal(text_of(part), "zC")
    bytes.set(part, 0, 90)
    testing.equal(text_of(part), "ZC")
    testing.equal(text_of(data), "AzCD")

    let clone = bytes.copy(data)
    testing.is_true(bytes.equal(clone, data))
    bytes.append(clone, 33)
    testing.is_false(bytes.equal(clone, data))
    testing.equal(bytes.length(data), 4)
    testing.equal(bytes.length(clone), 5)
    testing.equal(text_of(clone), "AzCD!")
    bytes.clear(clone)
    testing.equal(bytes.length(clone), 0)
    testing.is_true(bytes.is_empty(clone))

    let repeated = bytes.from_string("ab")
    bytes.append_bytes(repeated, repeated)
    testing.equal(text_of(repeated), "abab")

    let haystack = bytes.from_string("ABAB")
    let found = bytes.find(haystack, bytes.from_string("BA"))
    when found is {
        Option.some(value: index) => { testing.equal(index, 1) }
        Option.none => { testing.fail("bytes.find should find BA") }
    }
    let missing = bytes.find(haystack, bytes.from_string("Z"))
    testing.is_none(missing)
    let at_start = bytes.find(haystack, bytes.from_string("AB"))
    when at_start is {
        Option.some(value: index) => { testing.equal(index, 0) }
        Option.none => { testing.fail("bytes.find should find AB") }
    }
    let empty_needle = bytes.find(haystack, bytes.new())
    when empty_needle is {
        Option.some(value: index) => { testing.equal(index, 0) }
        Option.none => { testing.fail("bytes.find empty needle should succeed") }
    }
    testing.is_none(bytes.find(bytes.from_string("ab"), bytes.from_string("abc")))

    testing.equal(bytes.compare(bytes.from_string("abc"), bytes.from_string("abc")), 0)
    testing.equal(bytes.compare(bytes.from_string("abc"), bytes.from_string("abd")), -1)
    testing.equal(bytes.compare(bytes.from_string("abd"), bytes.from_string("abc")), 1)
    testing.equal(bytes.compare(bytes.from_string("ab"), bytes.from_string("abc")), -1)
    testing.equal(bytes.compare(bytes.from_string("abc"), bytes.from_string("ab")), 1)
    testing.equal(bytes.compare(make_bytes([255]), make_bytes([1])), 1)

    let text = bytes.from_string("Hello, 世界!")
    let converted = bytes.to_string(text)
    when converted is {
        Result.ok(value: value) => { testing.equal(value, "Hello, 世界!") }
        Result.error(problem: e) => { testing.fail("bytes.to_string valid failed") }
    }
    let invalid = bytes.to_string(make_bytes([255]))
    testing.is_true(errors.is_kind(invalid, ErrorKind.invalid_data))
    let truncated = bytes.to_string(make_bytes([228, 184]))
    testing.is_true(errors.is_kind(truncated, ErrorKind.invalid_data))

    testing.is_true(utf8.is_valid(text))
    testing.is_true(errors.is_ok(utf8.validate(text)))
    testing.is_true(errors.is_ok(utf8.validate_text("世界")))
    let scalar_count = utf8.scalar_count(text)
    when scalar_count is {
        Result.ok(value: count) => { testing.equal(count, 10) }
        Result.error(problem: e) => { testing.fail("utf8.scalar_count failed") }
    }

    testing.equal(utf8.encode_scalar('A'), "A")
    testing.equal(utf8.encode_scalar('é'), "é")
    testing.equal(utf8.encode_scalar('世'), "世")
    testing.equal(utf8.encode_scalar('😀'), "😀")
    let encoded = bytes.from_string(utf8.encode_scalar('世'))
    testing.equal(bytes.length(encoded), 3)

    let scalars = bytes.from_string("Aé世😀")
    let a = expect_scalar(utf8.decode_scalar(scalars, 0))
    testing.equal(a.character, 'A')
    testing.equal(a.next_offset, 1)
    let e_acute = expect_scalar(utf8.decode_scalar(scalars, 1))
    testing.equal(e_acute.character, 'é')
    testing.equal(e_acute.next_offset, 3)
    let world = expect_scalar(utf8.decode_scalar(scalars, 3))
    testing.equal(world.character, '世')
    testing.equal(world.next_offset, 6)
    let emoji = expect_scalar(utf8.decode_scalar(scalars, 6))
    testing.equal(emoji.character, '😀')
    testing.equal(emoji.next_offset, 10)
    let out_of_range = utf8.decode_scalar(scalars, 10)
    testing.is_true(errors.is_kind(out_of_range, ErrorKind.out_of_range))
    let negative_offset = utf8.decode_scalar(scalars, -1)
    testing.is_true(errors.is_kind(negative_offset, ErrorKind.out_of_range))

    let invalid_sequences: [[integer]] = [
        [128],
        [192, 128],
        [194],
        [224, 128, 128],
        [237, 160, 128],
        [240, 128, 128, 128],
        [244, 144, 128, 128],
        [245, 128, 128, 128],
        [228, 184],
        [240, 159, 152],
    ]
    let mutable sequence_index = 0
    while sequence_index < invalid_sequences.length() {
        let sample = make_bytes(invalid_sequences[sequence_index])
        testing.is_false(utf8.is_valid(sample))
        testing.is_true(errors.is_kind(utf8.validate(sample), ErrorKind.invalid_data))
        testing.is_true(errors.is_kind(utf8.scalar_count(sample), ErrorKind.invalid_data))
        testing.is_true(errors.is_kind(utf8.decode_scalar(sample, 0), ErrorKind.invalid_data))
        sequence_index += 1
    }
    let trailing_bad = make_bytes([65, 194])
    testing.is_false(utf8.is_valid(trailing_bad))
    testing.is_true(errors.is_kind(utf8.validate(trailing_bad), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(utf8.scalar_count(trailing_bad), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(utf8.decode_scalar(trailing_bad, 1), ErrorKind.invalid_data))
    let prefix_ok = expect_scalar(utf8.decode_scalar(trailing_bad, 0))
    testing.equal(prefix_ok.character, 'A')
    testing.equal(prefix_ok.next_offset, 1)
    print("bytes/utf8 ok")
}
