// LangArena: Json::ParseDom (port of the LangArena C reference, MIT).
// Parses a 10,000-coordinate document, accumulates the x/y/z column sums
// and adds djb2("%.7f") of each average per run (120 runs).
import json_common

function main() -> integer {
    helper_reset()
    jc_generate(10000)
    let iterations = 100
    let warmup = (iterations * 2) / 10
    let mutable result = 0
    let mutable run = 0
    while run < warmup + iterations {
        result = (result + jc_parse(10000)) & 4294967295
        run = run + 1
    }
    print_checksum(result)
    return 0
}
