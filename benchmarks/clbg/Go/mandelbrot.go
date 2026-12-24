// CLBG benchmark: mandelbrot (Go, single-threaded)

package main

import (
	"bufio"
	"fmt"
	"os"
	"strconv"
)

func main() {
	n := 2000
	if len(os.Args) > 1 {
		if v, err := strconv.Atoi(os.Args[1]); err == nil {
			n = v
		}
	}
	w, h := n, n
	const maxIter = 50
	const limit2 = 4.0

	out := bufio.NewWriterSize(os.Stdout, 1<<16)
	fmt.Fprintf(out, "P4\n%d %d\n", w, h)

	bitNum := 0
	var byteAcc byte
	for y := 0; y < h; y++ {
		ci := 2.0*float64(y)/float64(h) - 1.0
		for x := 0; x < w; x++ {
			cr := 2.0*float64(x)/float64(w) - 1.5
			zr, zi, tr, ti := 0.0, 0.0, 0.0, 0.0
			for i := 0; i < maxIter && tr+ti <= limit2; i++ {
				zi = 2.0*zr*zi + ci
				zr = tr - ti + cr
				tr = zr * zr
				ti = zi * zi
			}
			byteAcc <<= 1
			if tr+ti <= limit2 {
				byteAcc |= 1
			}
			bitNum++
			if bitNum == 8 {
				out.WriteByte(byteAcc)
				byteAcc = 0
				bitNum = 0
			} else if x == w-1 {
				byteAcc <<= uint(8 - w%8)
				out.WriteByte(byteAcc)
				byteAcc = 0
				bitNum = 0
			}
		}
	}
	out.Flush()
}
