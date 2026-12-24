// CLBG benchmark: regex-redux (X language)

import regex

function main() {
    let raw: string = read_stdin_all()
    let raw_length = raw.length()
    let sequence = regex.replace(">[^\n]*\n|\n", raw, "")
    let sequence_length = sequence.length()

    let patterns = [
        "agggtaaa|tttaccct",
        "[cgt]gggtaaa|tttaccc[acg]",
        "a[act]ggtaaa|tttacc[agt]t",
        "ag[act]gtaaa|tttac[agt]ct",
        "agg[act]taaa|ttta[agt]cct",
        "aggg[acg]aaa|ttt[cgt]ccct",
        "agggt[cgt]aa|tt[acg]accct",
        "agggta[cgt]a|t[acg]taccct",
        "agggtaa[cgt]|[acg]ttaccct",
    ]

    for pattern in patterns {
        let count = regex.count(pattern, sequence)
        print("{pattern} {count}")
    }

    let step1 = regex.replace("tHa[Nt]", sequence, "<4>")
    let step2 = regex.replace("aND|caN|Ha[DS]|WaS", step1, "<3>")
    let step3 = regex.replace("a[NSt]|BY", step2, "<2>")
    let step4 = regex.replace("<[^>]*>", step3, "|")
    let step5 = regex.replace("\\|[^|][^|]*\\|", step4, "-")

    print("")
    print(raw_length)
    print(sequence_length)
    print(step5.length())
}
