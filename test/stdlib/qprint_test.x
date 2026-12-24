import bytes
import qprint
import testing

function main() {
    let encoded = qprint.encode(bytes.from_string("hello = world " + "\n" + "caf\u00e9"), false)
    let mutable text = ""
    let converted = bytes.to_string(encoded)
    when converted is {
        Result.ok(value: t) => { text = t }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    testing.is_true(text.length() > 10)
    let decoded = qprint.decode(encoded)
    when decoded is {
        Result.ok(value: raw) => {
            let back = bytes.to_string(raw)
            when back is {
                Result.ok(value: s) => { testing.equal(s, "hello = world \ncaf\u00e9") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let soft = qprint.decode(bytes.from_string("abc=\ndef"))
    when soft is {
        Result.ok(value: raw) => {
            let back = bytes.to_string(raw)
            when back is {
                Result.ok(value: s) => { testing.equal(s, "abcdef") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let hex = qprint.decode(bytes.from_string("=48=65=6C=6C=6F"))
    when hex is {
        Result.ok(value: raw) => {
            let back = bytes.to_string(raw)
            when back is {
                Result.ok(value: s) => { testing.equal(s, "Hello") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let cr = qprint.encode(bytes.from_string("\r"), false)
    when bytes.to_string(cr) is {
        Result.ok(value: s) => { testing.equal(s, "=0D", "encode lone CR") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when qprint.decode(cr) is {
        Result.ok(value: raw) => {
            when bytes.to_string(raw) is {
                Result.ok(value: s) => { testing.equal(s, "\r", "decode lone CR") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let cr_a = qprint.encode(bytes.from_string("\rA"), false)
    when bytes.to_string(cr_a) is {
        Result.ok(value: s) => { testing.equal(s, "=0DA", "encode CR then A") }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when qprint.decode(cr_a) is {
        Result.ok(value: raw) => {
            when bytes.to_string(raw) is {
                Result.ok(value: s) => { testing.equal(s, "\rA", "decode CR then A") }
                Result.error(problem: e) => { testing.fail(e.message) }
            }
        }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    write_string("qprint_test ok\n")
}
