import testing
import ziguniapi
import utf8
function main() {
    testing.is_true(ziguniapi.utf16_is_high_surrogate(55357))
    testing.is_false(ziguniapi.utf16_is_low_surrogate(55357))
    testing.equal(ziguniapi.utf16_codepoint_sequence_length(55357), 2)
    testing.equal(ziguniapi.utf8_byte_sequence_length(228), 3)
    testing.equal(ziguniapi.utf8_codepoint_sequence_length('a'), 1)
    let bytes = ziguniapi.utf8_to_utf16_le("hi")
    testing.equal(bytes.length(), 4)
    let back = ziguniapi.utf16_le_to_utf8(bytes)
    when back is {
        Result.ok(value: s) => { testing.equal(s, "hi") }
        Result.error(problem: e) => { testing.is_true(false) }
    }
    print("ziguniapi probe ok")
}
