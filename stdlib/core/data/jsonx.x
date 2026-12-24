// X standard library: JSON lexical helpers (module jsonx)
//
// Low-level JSON number syntax checks used by streaming JSON scanners,
// complementing the JSON parser/serializer in the json module.

module jsonx

function jsonx_is_digit(ch: character) -> boolean {
    let code = ch as integer
    return code >= 48 and code <= 57
}

// Reports whether text is a single JSON number written as an integer:
// optional minus sign followed by "0" or a non-zero digit sequence.
function jsonx_is_number_formatted_like_integer(text: string) -> boolean {
    let length = text.length()
    if length == 0 then {
        return false
    }
    let mutable pos = 0
    if text[0] == '-' then {
        pos = 1
    }
    if pos >= length then {
        return false
    }
    if text[pos] == '0' then {
        return pos + 1 == length
    }
    if not jsonx_is_digit(text[pos]) then {
        return false
    }
    let mutable i = pos
    while i < length {
        if not jsonx_is_digit(text[i]) then {
            return false
        }
        i += 1
    }
    return true
}
