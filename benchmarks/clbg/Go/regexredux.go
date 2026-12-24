// CLBG benchmark: regex-redux (Go, single-threaded, standard library regexp)

package main

import (
	"fmt"
	"io"
	"os"
	"regexp"
)

func main() {
	patterns := []string{
		"agggtaaa|tttaccct",
		"[cgt]gggtaaa|tttaccc[acg]",
		"a[act]ggtaaa|tttacc[agt]t",
		"ag[act]gtaaa|tttac[agt]ct",
		"agg[act]taaa|ttta[agt]cct",
		"aggg[acg]aaa|ttt[cgt]ccct",
		"agggt[cgt]aa|tt[acg]accct",
		"agggta[cgt]a|t[acg]taccct",
		"agggtaa[cgt]|[acg]ttaccct",
	}
	magicPatterns := []string{
		"tHa[Nt]",
		"aND|caN|Ha[DS]|WaS",
		"a[NSt]|BY",
		"<[^>]*>",
		`\|[^|][^|]*\|`,
	}
	magicReplacements := []string{"<4>", "<3>", "<2>", "|", "-"}

	raw, err := io.ReadAll(os.Stdin)
	if err != nil {
		panic(err)
	}
	rawLen := len(raw)
	seq := string(raw)
	raw = nil

	remove := regexp.MustCompile(">[^\n]*\n|\n")
	seq = remove.ReplaceAllString(seq, "")
	seqLen := len(seq)

	compiled := make([]*regexp.Regexp, len(patterns))
	for i, p := range patterns {
		compiled[i] = regexp.MustCompile(p)
	}
	counts := make([]int, len(patterns))
	for i, re := range compiled {
		counts[i] = len(re.FindAllStringIndex(seq, -1))
	}

	for i, p := range magicPatterns {
		re := regexp.MustCompile(p)
		seq = re.ReplaceAllLiteralString(seq, magicReplacements[i])
	}

	for i, p := range patterns {
		fmt.Printf("%s %d\n", p, counts[i])
	}
	fmt.Printf("\n%d\n%d\n%d\n", rawLen, seqLen, len(seq))
}
