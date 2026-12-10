// LangArena: Calculator::Ast (port of the LangArena C reference, MIT).
// The generated program has operations+11 assignments; each run re-parses
// the whole text and adds (expression count + djb2 of the last variable
// name) to a uint32 checksum.  100 measured + 20 warm-up runs, expected
// 1670614456.
import helper
import calc_common

function main() -> integer {
    let operations = 11000
    cc_gen(operations)
    let iterations = 100
    let warmup = (iterations * 2) / 10
    let mutable total = 0
    let mutable run = 0
    while run < warmup + iterations {
        let count = cc_count_exprs()
        let name = "v" + to_string_u32(cc_assign_n)
        total = u32(total + count + checksum_string(name))
        run = run + 1
    }
    print_checksum(total)
    return 0
}
