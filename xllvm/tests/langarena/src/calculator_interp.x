// LangArena: Calculator::Interpreter (port of the LangArena C reference,
// MIT).  Evaluates the generated program with a fresh variable map per run
// and accumulates the final assignment's value as a uint32.  100 measured +
// 20 warm-up runs, expected 38749936.
import helper
import calc_common

function main() -> integer {
    let operations = 35000
    cc_gen(operations)
    let iterations = 100
    let warmup = (iterations * 2) / 10
    let mutable total = 0
    let mutable run = 0
    while run < warmup + iterations {
        let result = cc_run_all()
        total = u32(total + result)
        run = run + 1
    }
    print_checksum(total)
    return 0
}
