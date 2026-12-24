// X standard library: ASCII character class tables and hex escapes (module asctab)
//
// Companion tables for the ASCII standard: character-class charset strings
// and \xNN escaping helpers.  Individual character classification and
// single-character escaping live in the ascii_char module.

module asctab

constant ASCTAB_LETTERS = "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ"
constant ASCTAB_LOWERCASE = "abcdefghijklmnopqrstuvwxyz"
constant ASCTAB_UPPERCASE = "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
constant ASCTAB_WHITESPACE = " \t\n\r\u000B\u000C"

function asctab_hex_escape(byte: integer, uppercase: boolean = false) -> string {
    let digits = "0123456789abcdef"
    let upper_digits = "0123456789ABCDEF"
    let mutable value = byte
    if value < 0 then {
        value = 0
    }
    if value > 255 then {
        value = 255
    }
    let high = value / 16
    let low = value % 16
    if uppercase then {
        return "\\x" + (upper_digits[high] as string) + (upper_digits[low] as string)
    }
    return "\\x" + (digits[high] as string) + (digits[low] as string)
}
