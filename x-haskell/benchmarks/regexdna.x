// regexdna (regex-redux) -- The Computer Language Benchmarks Game

let input: string = read_all_input()
let ilen: integer = string_length(input)

let seq0: string = regex_replace_all(input, ">.*\n|\n", "")
let clen: integer = string_length(seq0)

let variants: [string] = [
    "agggtaaa|tttaccct",
    "[cgt]gggtaaa|tttaccc[acg]",
    "a[act]ggtaaa|tttacc[agt]t",
    "ag[act]gtaaa|tttac[agt]ct",
    "agg[act]taaa|ttta[agt]cct",
    "aggg[acg]aaa|ttt[cgt]ccct",
    "agggt[cgt]aa|tt[acg]accct",
    "agggta[cgt]a|t[acg]taccct",
    "agggtaa[cgt]|[acg]ttaccct"
]

let mutable vi: integer = 0
while vi < 9 {
    println(variants[vi] + " " + count_regex(seq0, variants[vi]))
    vi += 1
}

let subst_letters: [string] = ["B", "D", "H", "K", "M", "N", "R", "S", "V", "W", "Y"]
let subst_res: [string] = [
    "(c|g|t)", "(a|g|t)", "(a|c|t)", "(g|t)", "(a|c)", "(a|c|g|t)",
    "(a|g)", "(c|g)", "(a|c|g)", "(a|t)", "(c|t)"
]

let mutable seq: string = seq0
let mutable si: integer = 0
while si < 11 {
    seq = regex_replace_all(seq, subst_letters[si], subst_res[si])
    si += 1
}

println("")
println(ilen)
println(clen)
println(string_length(seq))
