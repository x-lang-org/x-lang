import unicode
import testing
import limits

function main() {
    let cps = [0, 1, 8, 9, 10, 11, 12, 13, 32, 33, 48, 57, 65, 90, 91, 97, 122, 127, 128, 133, 160, 161, 181, 192, 223, 255, 256, 304, 305, 376, 383, 391, 913, 945, 962, 8232, 8233, 8239, 8287, 12288, 19990, 65533, 128512, 1114111, 0x10FFFF, 0x1F600, 0x0301, 0x200D, 0x2028, 0x3001]
    let mutable i = 0
    while i < cps.length() {
        let cp = cps[i]
        let ch = cp as character
        testing.equal(unicode.category_code(ch), _runtime_unicode_category(cp), "cat " + string(cp))
        testing.equal(unicode.is_whitespace(ch), _runtime_unicode_is_whitespace(cp), "ws " + string(cp))
        testing.equal(unicode.to_upper(ch) as integer, _runtime_unicode_to_upper(cp), "up " + string(cp))
        testing.equal(unicode.to_lower(ch) as integer, _runtime_unicode_to_lower(cp), "low " + string(cp))
        i += 1
    }
    // Sweep every scalar in assorted ranges for category/ws/upper/lower.
    let starts = [0, 64, 127, 160, 0x200, 0x370, 0x400, 0x530, 0x590, 0x600, 0x700, 0x900, 0x1E00, 0x2000, 0x2C00, 0x3000, 0xA000, 0xFB00, 0xFF00, 0x10000, 0x1F000, 0x1F600, 0x1F900, 0x20000, 0x30000, 0xE0000, 0xF0000, 0x100000]
    let ends = [63, 126, 127, 161, 0x2FF, 0x3FF, 0x4FF, 0x58F, 0x5FF, 0x6FF, 0x8FF, 0xAFF, 0x1EFF, 0x206F, 0x2FFF, 0x33FF, 0xA4CF, 0xFB4F, 0xFFFF, 0x1007F, 0x1F0FF, 0x1F64F, 0x1FAFF, 0x2A6DF, 0x3FFFF, 0xE01EF, 0xFFFFD, 0x10FFFF]
    let mutable r = 0
    while r < ends.length() {
        let mutable cp = starts[r]
        let stop = ends[r]
        let mutable step = 1
        if stop - cp > 600 then { step = 7 }
        while cp <= stop {
            let ch = cp as character
            testing.equal(unicode.category_code(ch), _runtime_unicode_category(cp), "scat " + string(cp))
            testing.equal(unicode.is_whitespace(ch), _runtime_unicode_is_whitespace(cp), "sws " + string(cp))
            testing.equal(unicode.to_upper(ch) as integer, _runtime_unicode_to_upper(cp), "sup " + string(cp))
            testing.equal(unicode.to_lower(ch) as integer, _runtime_unicode_to_lower(cp), "slow " + string(cp))
            cp += step
        }
        r += 1
    }
    let texts = ["", "abc", "straße", "İSTANBUL", "Σίσυφος", "ǅungla", "ﬃ", "Straße", "A世B", "🙂ab", "\u0301x", "ﬁf"]
    let mutable t = 0
    while t < texts.length() {
        let text = texts[t]
        testing.equal(unicode.to_upper_text(text), _runtime_unicode_upper_text(text), "up text " + text)
        testing.equal(unicode.to_lower_text(text), _runtime_unicode_lower_text(text), "low text " + text)
        testing.equal(unicode.case_fold(text), _runtime_unicode_case_fold_text(text), "fold text " + text)
        t += 1
    }
    write_string("unicode diff ok\n")
}
