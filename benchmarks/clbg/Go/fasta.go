// CLBG benchmark: fasta (Go, single-threaded)

package main

import (
	"bufio"
	"os"
	"strconv"
)

const (
	im         = 139968
	ia         = 3877
	ic         = 29573
	lineLength = 60
)

var last int64 = 42

func genRandom(max float64) float64 {
	last = (last*ia + ic) % im
	return max * float64(last) / float64(im)
}

type aminoAcid struct {
	c byte
	p float64
}

func makeCumulative(genelist []aminoAcid) {
	cp := 0.0
	for i := range genelist {
		cp += genelist[i].p
		genelist[i].p = cp
	}
}

func selectRandom(genelist []aminoAcid) byte {
	r := genRandom(1.0)
	if r < genelist[0].p {
		return genelist[0].c
	}
	lo := 0
	hi := len(genelist) - 1
	for hi > lo+1 {
		i := (hi + lo) / 2
		if r < genelist[i].p {
			hi = i
		} else {
			lo = i
		}
	}
	return genelist[hi].c
}

func makeRandomFasta(id, desc string, genelist []aminoAcid, n int, out *bufio.Writer) {
	out.WriteString(">")
	out.WriteString(id)
	out.WriteByte(' ')
	out.WriteString(desc)
	out.WriteByte('\n')
	for todo := n; todo > 0; todo -= lineLength {
		m := lineLength
		if todo < lineLength {
			m = todo
		}
		for i := 0; i < m; i++ {
			out.WriteByte(selectRandom(genelist))
		}
		out.WriteByte('\n')
	}
}

func makeRepeatFasta(id, desc, s string, n int, out *bufio.Writer) {
	out.WriteString(">")
	out.WriteString(id)
	out.WriteByte(' ')
	out.WriteString(desc)
	out.WriteByte('\n')
	slen := len(s)
	pos := 0
	for produced := 0; produced < n; {
		m := lineLength
		if n-produced < lineLength {
			m = n - produced
		}
		for i := 0; i < m; i++ {
			out.WriteByte(s[pos])
			pos++
			if pos == slen {
				pos = 0
			}
		}
		out.WriteByte('\n')
		produced += m
	}
}

const alu = "GGCCGGGCGCGGTGGCTCACGCCTGTAATCCCAGCACTTTGGGAGGCCGAGGCGGGCGGATCACCTGAGGTCAGGAGTTCGAGACCAGCCTGGCCAACATGGTGAAACCCCGTCTCTACTAAAAATACAAAAATTAGCCGGGCGTGGTGGCGCGCGCCTGTAATCCCAGCTACTCGGGAGGCTGAGGCAGGAGAATCGCTTGAACCCGGGAGGCGGAGGTTGCAGTGAGCCGAGATCGCGCCACTGCACTCCAGCCTGGGCGACAGAGCGAGACTCCGTCTCAAAAA"

func main() {
	n := 1000000
	if len(os.Args) > 1 {
		if v, err := strconv.Atoi(os.Args[1]); err == nil {
			n = v
		}
	}
	iub := []aminoAcid{
		{'a', 0.27}, {'c', 0.12}, {'g', 0.12}, {'t', 0.27},
		{'B', 0.02}, {'D', 0.02}, {'H', 0.02}, {'K', 0.02},
		{'M', 0.02}, {'N', 0.02}, {'R', 0.02}, {'S', 0.02},
		{'V', 0.02}, {'W', 0.02}, {'Y', 0.02},
	}
	homo := []aminoAcid{
		{'a', 0.3029549426680},
		{'c', 0.1979883004921},
		{'g', 0.1975473066391},
		{'t', 0.3015094502008},
	}
	makeCumulative(iub)
	makeCumulative(homo)

	out := bufio.NewWriterSize(os.Stdout, 1<<16)
	makeRepeatFasta("ONE", "Homo sapiens alu", alu, n*2, out)
	makeRandomFasta("TWO", "IUB ambiguity codes", iub, n*3, out)
	makeRandomFasta("THREE", "Homo sapiens frequency", homo, n*5, out)
	out.Flush()
}
