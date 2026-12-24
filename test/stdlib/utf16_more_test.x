import bytes
import testing
import utf8

function main() {
    testing.is_true(utf8.utf16_is_high_surrogate(55296))
    testing.is_true(utf8.utf16_is_high_surrogate(56319))
    testing.is_false(utf8.utf16_is_high_surrogate(56320))
    testing.is_true(utf8.utf16_is_low_surrogate(56320))
    testing.is_true(utf8.utf16_is_low_surrogate(57343))
    testing.is_false(utf8.utf16_is_low_surrogate(55296))
    when utf8.utf16_decode_pair(55357, 56832) is {
        Result.ok(value: ch) => { testing.equal(ch as integer, 128512) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    when utf8.utf16_decode_pair(65, 66) is {
        Result.ok(value: _) => { testing.fail("expected error") }
        Result.error(problem: _) => { }
    }
    let units = utf8.utf16_encode_scalar('A')
    testing.equal(units.length(), 1)
    testing.equal(units[0], 65)
    let emoji_char = 128512 as character
    let emoji_text = utf8.encode_scalar(emoji_char)
    let emoji = utf8.utf16_encode_scalar(emoji_char)
    testing.equal(emoji.length(), 2)
    testing.equal(emoji[0], 55357)
    testing.equal(emoji[1], 56832)
    let mutable collected: [integer] = []
    utf8.utf16_append(collected, 'A')
    utf8.utf16_append(collected, emoji_char)
    testing.equal(collected.length(), 3)
    let input = "A" + emoji_text
    let encoded = utf8.utf16_le_encode(input)
    testing.equal(encoded.length(), 6)
    when utf8.utf16_le_decode(encoded) is {
        Result.ok(value: text) => { testing.equal(text, input) }
        Result.error(problem: e) => { testing.fail(e.message) }
    }
    let odd = bytes.new()
    bytes.append(odd, 65)
    when utf8.utf16_le_decode(odd) is {
        Result.ok(value: _) => { testing.fail("expected error") }
        Result.error(problem: _) => { }
    }
    print("utf16 extras ok")
}
