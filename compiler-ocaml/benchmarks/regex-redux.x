// Regex-redux benchmark (Computer Language Benchmarks Game).
// Matcher semantics mirror tests/benchmarks_game/c/regex-redux.c: a
// pattern is split on top-level '|'; each alternative is a fixed-length
// sequence of literals and [...] character classes. Counts sum over
// alternatives (non-overlapping within each); replacements apply the
// eleven ambiguity-code substitutions in order.

function alt_len(alt: string) -> integer {
    let plen = alt.length
    let mutable p = 0
    let mutable n = 0
    while p < plen {
        if alt[p] == '[' {
            while p < plen && alt[p] != ']' {
                p = p + 1
            }
        }
        p = p + 1
        n = n + 1
    }
    n
}

function match_at(text: string, pos: integer, alt: string) -> boolean {
    let tlen = text.length
    let plen = alt.length
    let mutable i = pos
    let mutable p = 0
    let mutable ok = true
    while p < plen && ok {
        if i >= tlen {
            ok = false
        } else if alt[p] == '[' {
            p = p + 1
            let mutable found = false
            while p < plen && alt[p] != ']' {
                if alt[p] == text[i] {
                    found = true
                }
                p = p + 1
            }
            if !found {
                ok = false
            }
            p = p + 1
            i = i + 1
        } else {
            if alt[p] != text[i] {
                ok = false
            }
            p = p + 1
            i = i + 1
        }
    }
    ok
}

function split_alts(pattern: string) {
    let mutable alts = []
    let plen = pattern.length
    let mutable start = 0
    let mutable i = 0
    while i <= plen {
        if i == plen || pattern[i] == '|' {
            if i > start {
                let mutable alt = ""
                let mutable j = start
                while j < i {
                    alt = alt + (pattern[j] as string)
                    j = j + 1
                }
                alts.push(alt)
            }
            start = i + 1
        }
        i = i + 1
    }
    alts
}

function count_one(text: string, pattern: string) -> integer {
    let alts = split_alts(pattern)
    let tlen = text.length
    let mutable total = 0
    let mutable a = 0
    while a < alts.length {
        let alt = alts[a]
        let n = alt_len(alt)
        if n > 0 {
            let mutable i = 0
            while i + n <= tlen {
                if match_at(text, i, alt) {
                    total = total + 1
                    i = i + n
                } else {
                    i = i + 1
                }
            }
        }
        a = a + 1
    }
    total
}

function replace_all(text: string, pattern: string, replacement: string) -> string {
    let alts = split_alts(pattern)
    let tlen = text.length
    let mutable out = ""
    let mutable i = 0
    while i < tlen {
        let mutable matched = false
        let mutable a = 0
        while a < alts.length && !matched {
            let alt = alts[a]
            let n = alt_len(alt)
            if n > 0 && match_at(text, i, alt) {
                out = out + replacement
                i = i + n
                matched = true
            }
            a = a + 1
        }
        if !matched {
            out = out + (text[i] as string)
            i = i + 1
        }
    }
    out
}

function main() -> integer {
    let mutable seq = ""
    let mutable initial_len = 0
    let mutable line = read_line()
    while line != "" {
        initial_len = initial_len + line.length + 1
        if line[0] != '>' {
            seq = seq + line
        }
        line = read_line()
    }
    let clean_len = seq.length

    println("agggtaaa|tttaccct " + (count_one(seq, "agggtaaa|tttaccct") as string))
    println("[cgt]gggtaaa|tttaccc[acg] " + (count_one(seq, "[cgt]gggtaaa|tttaccc[acg]") as string))
    println("a[act]ggtaaa|tttacc[agt]t " + (count_one(seq, "a[act]ggtaaa|tttacc[agt]t") as string))
    println("ag[act]gtaaa|tttac[agt]ct " + (count_one(seq, "ag[act]gtaaa|tttac[agt]ct") as string))
    println("agg[act]taaa|ttta[agt]cct " + (count_one(seq, "agg[act]taaa|ttta[agt]cct") as string))
    println("aggg[acg]aaa|ttt[cgt]ccct " + (count_one(seq, "aggg[acg]aaa|ttt[cgt]ccct") as string))
    println("agggt[cgt]aa|tt[acg]accct " + (count_one(seq, "agggt[cgt]aa|tt[acg]accct") as string))
    println("agggta[cgt]a|t[acg]taccct " + (count_one(seq, "agggta[cgt]a|t[acg]taccct") as string))
    println("agggtaa[cgt]|[acg]ttaccct " + (count_one(seq, "agggtaa[cgt]|[acg]ttaccct") as string))

    let mutable replaced = seq
    replaced = replace_all(replaced, "B", "(c|g|t)")
    replaced = replace_all(replaced, "D", "(a|g|t)")
    replaced = replace_all(replaced, "H", "(a|c|t)")
    replaced = replace_all(replaced, "K", "(g|t)")
    replaced = replace_all(replaced, "M", "(a|c)")
    replaced = replace_all(replaced, "N", "(a|c|g|t)")
    replaced = replace_all(replaced, "R", "(a|g)")
    replaced = replace_all(replaced, "S", "(c|g)")
    replaced = replace_all(replaced, "V", "(a|c|g)")
    replaced = replace_all(replaced, "W", "(a|t)")
    replaced = replace_all(replaced, "Y", "(c|t)")

    println("")
    println(initial_len as string)
    println(clean_len as string)
    println(replaced.length as string)
    0
}
