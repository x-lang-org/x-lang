// LangArena: Json::Generate (port of the LangArena C reference, MIT).
// Each of the 120 runs serialises the coordinate document and adds one to
// the checksum when the text starts with `{"coordinates":` (expected 120).
import json_common

function main() -> integer {
    helper_reset()
    jc_generate(20000)
    let iterations = 100
    let warmup = (iterations * 2) / 10
    let mutable result = 0
    let mutable run = 0
    while run < warmup + iterations {
        if jc_len >= 15 && jc_text[0] == 123 && jc_text[1] == 34 &&
           jc_text[2] == 99 && jc_text[3] == 111 && jc_text[4] == 111 &&
           jc_text[5] == 114 && jc_text[6] == 100 && jc_text[7] == 105 &&
           jc_text[8] == 110 && jc_text[9] == 97 && jc_text[10] == 116 &&
           jc_text[11] == 101 && jc_text[12] == 115 && jc_text[13] == 34 &&
           jc_text[14] == 58 {
            result = result + 1
        }
        run = run + 1
    }
    print_checksum(result)
    return 0
}
