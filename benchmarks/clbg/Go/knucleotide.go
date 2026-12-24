// CLBG benchmark: k-nucleotide (Go, single-threaded, standard library map)

package main

import (
	"bufio"
	"bytes"
	"fmt"
	"os"
	"sort"
)

var baseCode [256]byte

func init() {
	for i := range baseCode {
		baseCode[i] = 3
	}
	baseCode['A'], baseCode['a'] = 0, 0
	baseCode['C'], baseCode['c'] = 1, 1
	baseCode['G'], baseCode['g'] = 2, 2
	baseCode['T'], baseCode['t'] = 3, 3
}

func encodeTarget(target string) uint64 {
	var key uint64
	for i := 0; i < len(target); i++ {
		key = (key << 2) | uint64(baseCode[target[i]])
	}
	return key
}

func buildCounts(seq []byte, k int) map[uint64]uint32 {
	counts := make(map[uint64]uint32)
	mask := (uint64(1) << (2 * k)) - 1
	var key uint64
	for i, b := range seq {
		key = ((key << 2) & mask) | uint64(b)
		if i+1 >= k {
			counts[key]++
		}
	}
	return counts
}

type entry struct {
	key   uint64
	count uint32
}

func frequenciesOutput(counts map[uint64]uint32, k int, total int) string {
	entries := make([]entry, 0, len(counts))
	for kk, vv := range counts {
		entries = append(entries, entry{kk, vv})
	}
	sort.Slice(entries, func(i, j int) bool {
		if entries[i].count != entries[j].count {
			return entries[i].count > entries[j].count
		}
		return entries[i].key < entries[j].key
	})
	var out bytes.Buffer
	oligo := make([]byte, k)
	for _, e := range entries {
		x := e.key
		for j := k - 1; j >= 0; j-- {
			oligo[j] = "ACGT"[x&3]
			x >>= 2
		}
		fmt.Fprintf(&out, "%s %.3f\n", oligo, 100.0*float64(e.count)/float64(total-k+1))
	}
	return out.String()
}

func main() {
	in := bufio.NewScanner(os.Stdin)
	in.Buffer(make([]byte, 64*1024), 1<<20)
	seq := make([]byte, 0, 1<<20)
	inThree := false

	for in.Scan() {
		line := in.Bytes()
		if len(line) > 0 && line[0] == '>' {
			if inThree {
				break
			}
			if bytes.HasPrefix(line, []byte(">THREE")) {
				inThree = true
			}
			continue
		}
		if !inThree {
			continue
		}
		for _, ch := range line {
			if ch != '\r' {
				seq = append(seq, baseCode[ch])
			}
		}
	}

	targets := []string{"GGT", "GGTA", "GGTATT", "GGTATTTTAATT", "GGTATTTTAATTTATAGT"}
	lengths := []int{3, 4, 6, 12, 18}

	out := bufio.NewWriterSize(os.Stdout, 1<<16)
	count1 := buildCounts(seq, 1)
	out.WriteString(frequenciesOutput(count1, 1, len(seq)))
	out.WriteString("\n")
	count2 := buildCounts(seq, 2)
	out.WriteString(frequenciesOutput(count2, 2, len(seq)))
	out.WriteString("\n")
	for i, target := range targets {
		counts := buildCounts(seq, lengths[i])
		count := counts[encodeTarget(target)]
		fmt.Fprintf(out, "%d\t%s\n", count, target)
	}
	out.Flush()
}
