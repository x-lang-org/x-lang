import bstr
import bytes
import errors
import testing

function bytes_text(data: Bytes) -> string {
    let converted = bytes.to_string(data)
    when converted is {
        Result.ok(value: value) => { return value }
        Result.error(problem: e) => { testing.fail("to_string failed"); return "" }
    }
}

function main() {
    let data = bytes.from_string("abcd")
    bstr.insert_byte(data, 2, 88)
    testing.equal(bytes_text(data), "abXcd")
    let removed = bstr.remove_byte(data, 1)
    when removed is {
        Option.some(value: value) => { testing.equal(value, 98) }
        Option.none => { testing.fail("remove expected") }
    }
    testing.equal(bytes_text(data), "aXcd")
    let popped = bstr.pop_byte(data)
    when popped is {
        Option.some(value: value) => { testing.equal(value, 100) }
        Option.none => { testing.fail("pop expected") }
    }
    testing.equal(bytes_text(data), "aXc")
    bstr.resize_bytes(data, 4, 46)
    testing.equal(bytes_text(data), "aXc.")
    let drained = bstr.drain_bytes(data, 1, 2)
    testing.equal(bytes_text(drained), "X")
    testing.equal(bytes_text(data), "ac.")
    bstr.retain_bytes(data, function(v: integer) -> boolean { return v == 46 })
    testing.equal(bytes_text(data), ".")
    let split = bstr.split_at_bytes(data, 1)
    let (split_left, split_right) = split
    testing.equal(bytes_text(split_left), ".")
    testing.is_true(bstr.is_ascii_bytes(bytes.from_string("ok")))
    let trimmed = bstr.strip_circumfix(bytes.from_string("(hi)"), bytes.from_string("("), bytes.from_string(")"))
    when trimmed is {
        Option.some(value: value) => { testing.equal(bytes_text(value), "hi") }
        Option.none => { testing.fail("circumfix expected") }
    }
    testing.equal(bstr.match_indices_text("abab", "ab").length(), 2)
    testing.equal(bstr.rmatch_indices_text("abab", "ab").length(), 2)
}
