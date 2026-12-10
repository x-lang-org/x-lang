// LangArena: Json::ParseMapping (port of the LangArena C reference, MIT).
// Same kernel as ParseDom over a 25,000-coordinate document; the reference
// skips the numeric type checks (all generated values are numbers).
import json_common

function main() -> integer {
    helper_reset()
    jc_generate(25000)
    let iterations = 100
    let warmup = (iterations * 2) / 10
    let mutable result = 0
    let mutable run = 0
    while run < warmup + iterations {
        result = (result + jc_parse(25000)) & 4294967295
        run = run + 1
    }
    print_checksum(result)
    return 0
}
