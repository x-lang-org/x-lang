import ascii85
import bytes
import errors
import testing
function main() {
    testing.equal(ascii85.encode(bytes.from_string("")), "")
    testing.equal(ascii85.encode(bytes.from_string("Man ")), "9jqo^")
    testing.equal(ascii85.encode(bytes.from_string("hello world")), "BOu!rD]j7BEbo7")
    testing.equal(ascii85.encode(bytes.from_string("sure.")), "F*2M7/c")
    // all-zero group uses z shorthand
    let zeros = bytes.new()
    let mutable i = 0
    while i < 4 { bytes.append(zeros, 0); i += 1 }
    testing.equal(ascii85.encode(zeros), "z")
    testing.equal(ascii85.max_encoded_len(0), 0)
    testing.equal(ascii85.max_encoded_len(1), 5)
    testing.equal(ascii85.max_encoded_len(4), 5)
    testing.equal(ascii85.max_encoded_len(5), 10)
    when ascii85.decode("9jqo^") is {
        Result.ok(value: b) => {
            when bytes.to_string(b) is {
                Result.ok(value: s) => { testing.equal(s, "Man ") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ascii85.decode("F*2M7") is {
        Result.ok(value: b) => { testing.equal(bytes.length(b), 4) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ascii85.decode("F*2M7/c") is {
        Result.ok(value: b) => { testing.equal(bytes.length(b), 5) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when ascii85.decode("z") is {
        Result.ok(value: b) => { testing.equal(bytes.length(b), 4) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(errors.is_kind(ascii85.decode("!!!!!v"), ErrorKind.invalid_data))
    testing.is_true(errors.is_kind(ascii85.decode("~"), ErrorKind.invalid_data))
    // roundtrip
    let src = bytes.from_string("The quick brown fox jumps over the lazy dog")
    let enc = ascii85.encode(src)
    when ascii85.decode(enc) is {
        Result.ok(value: b) => {
            when bytes.to_string(b) is {
                Result.ok(value: s) => { testing.equal(s, "The quick brown fox jumps over the lazy dog") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    print("ascii85 ok")
}
