// CLBG benchmark: pidigits (Go, single-threaded, standard library math/big)
//
// Gibbons' unbounded spigot algorithm (extract(3) / extract(4)) using math/big.

package main

import (
	"bufio"
	"fmt"
	"math/big"
	"os"
	"strconv"
)

func extractDigit(nth int64, num, acc, den, tmp1, tmp2 *big.Int) int64 {
	tmp2.SetInt64(nth)
	tmp1.Mul(num, tmp2)
	tmp1.Add(tmp1, acc)
	tmp1.Quo(tmp1, den)
	return tmp1.Int64()
}

func main() {
	n := 30
	if len(os.Args) > 1 {
		if v, err := strconv.Atoi(os.Args[1]); err == nil {
			n = v
		}
	}

	var acc, den, num big.Int
	var tmp1, tmp2 big.Int
	var kbig, k2big big.Int
	acc.SetInt64(0)
	den.SetInt64(1)
	num.SetInt64(1)

	out := bufio.NewWriterSize(os.Stdout, 1<<16)
	i, k := 0, 0
	for i < n {
		k++
		k2 := int64(2*k + 1)

		tmp1.Lsh(&num, 1) // 2 * num
		acc.Add(&acc, &tmp1)
		k2big.SetInt64(k2)
		acc.Mul(&acc, &k2big)
		den.Mul(&den, &k2big)
		kbig.SetInt64(int64(k))
		num.Mul(&num, &kbig)

		if num.Cmp(&acc) > 0 {
			continue
		}
		d3 := extractDigit(3, &num, &acc, &den, &tmp1, &tmp2)
		d4 := extractDigit(4, &num, &acc, &den, &tmp1, &tmp2)
		if d3 != d4 {
			continue
		}
		d := d3
		out.WriteByte(byte('0' + d))
		i++
		if i%10 == 0 {
			fmt.Fprintf(out, "\t:%d\n", i)
		}
		tmp2.SetInt64(d)
		tmp1.Mul(&den, &tmp2)
		acc.Sub(&acc, &tmp1)
		tmp2.SetInt64(10)
		acc.Mul(&acc, &tmp2)
		num.Mul(&num, &tmp2)
	}
	if i%10 != 0 {
		fmt.Fprintf(out, "\t:%d\n", i)
	}
	out.Flush()
}
