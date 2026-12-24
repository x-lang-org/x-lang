// CLBG benchmark: fannkuch-redux (Go, single-threaded)

package main

import (
	"fmt"
	"os"
	"strconv"
)

func maxInt(a, b int) int {
	if a > b {
		return a
	}
	return b
}

func fannkuch(n int) (int, int) {
	perm := make([]int, n)
	perm1 := make([]int, n)
	count := make([]int, n)
	for i := 0; i < n; i++ {
		perm1[i] = i
	}
	maxFlipsCount := 0
	permCount := 0
	checksum := 0
	r := n

	for {
		for r != 1 {
			count[r-1] = r
			r--
		}
		copy(perm, perm1)
		flipsCount := 0
		k := perm[0]
		for k != 0 {
			k2 := (k + 1) >> 1
			for i := 0; i < k2; i++ {
				perm[i], perm[k-i] = perm[k-i], perm[i]
			}
			flipsCount++
			k = perm[0]
		}
		maxFlipsCount = maxInt(maxFlipsCount, flipsCount)
		if permCount%2 == 0 {
			checksum += flipsCount
		} else {
			checksum -= flipsCount
		}

		for {
			if r == n {
				return checksum, maxFlipsCount
			}
			perm0 := perm1[0]
			for i := 0; i < r; i++ {
				perm1[i] = perm1[i+1]
			}
			perm1[r] = perm0
			count[r]--
			if count[r] > 0 {
				break
			}
			r++
		}
		permCount++
	}
}

func main() {
	n := 10
	if len(os.Args) > 1 {
		if v, err := strconv.Atoi(os.Args[1]); err == nil {
			n = v
		}
	}
	checksum, maxFlips := fannkuch(n)
	fmt.Printf("%d\nPfannkuchen(%d) = %d\n", checksum, n, maxFlips)
}
