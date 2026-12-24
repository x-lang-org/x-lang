// CLBG benchmark: reverse-complement (Go, single-threaded, standard library)

package main

import (
	"bufio"
	"os"
)

var complement [256]byte

func init() {
	for i := 0; i < 256; i++ {
		complement[i] = byte(i)
	}
	from := "ACGTUMRWSYKVHDBNacgtumrwsykvhdbn"
	to := "TGCAAKYWSRMBDHVNTGCAAKYWSRMBDHVN"
	for i := 0; i < len(from); i++ {
		complement[from[i]] = to[i]
	}
}

func writeSequence(w *bufio.Writer, seq []byte) {
	line := make([]byte, 0, 61)
	for i := len(seq); i > 0; {
		col := 0
		for i > 0 && col < 60 {
			i--
			line = append(line, complement[seq[i]])
			col++
		}
		line = append(line, '\n')
		if len(line) >= 1<<16 {
			w.Write(line)
			line = line[:0]
		}
	}
	if len(line) > 0 {
		w.Write(line)
	}
}

func main() {
	in := bufio.NewScanner(os.Stdin)
	in.Buffer(make([]byte, 64*1024), 1<<20)
	out := bufio.NewWriterSize(os.Stdout, 1<<20)
	seq := make([]byte, 0, 1<<20)
	haveSeq := false

	for in.Scan() {
		line := in.Bytes()
		if len(line) > 0 && line[len(line)-1] == '\r' {
			line = line[:len(line)-1]
		}
		if len(line) > 0 && line[0] == '>' {
			if haveSeq {
				writeSequence(out, seq)
				seq = seq[:0]
			}
			out.Write(line)
			out.WriteByte('\n')
			haveSeq = true
		} else if haveSeq {
			seq = append(seq, line...)
		}
	}
	if haveSeq {
		writeSequence(out, seq)
	}
	out.Flush()
}
