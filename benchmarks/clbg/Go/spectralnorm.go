// CLBG benchmark: spectral-norm (Go, single-threaded)

package main

import (
	"fmt"
	"math"
	"os"
	"strconv"
)

func evalA(i, j int) int {
	return (i+j)*(i+j+1)/2 + i + 1
}

func multAv(v, out []float64, n int) {
	for i := 0; i < n; i++ {
		sum := 0.0
		for j := 0; j < n; j++ {
			sum += v[j] / float64(evalA(i, j))
		}
		out[i] = sum
	}
}

func multAtv(v, out []float64, n int) {
	for i := 0; i < n; i++ {
		sum := 0.0
		for j := 0; j < n; j++ {
			sum += v[j] / float64(evalA(j, i))
		}
		out[i] = sum
	}
}

func multAtAv(v, out, tmp []float64, n int) {
	multAv(v, tmp, n)
	multAtv(tmp, out, n)
}

func dot(a, b []float64, n int) float64 {
	sum := 0.0
	for i := 0; i < n; i++ {
		sum += a[i] * b[i]
	}
	return sum
}

func main() {
	n := 1000
	if len(os.Args) > 1 {
		if v, err := strconv.Atoi(os.Args[1]); err == nil {
			n = v
		}
	}
	u := make([]float64, n)
	v := make([]float64, n)
	tmp := make([]float64, n)
	for i := range u {
		u[i] = 1.0
	}
	for i := 0; i < 10; i++ {
		multAtAv(u, v, tmp, n)
		multAtAv(v, u, tmp, n)
	}
	fmt.Printf("%.9f\n", math.Sqrt(dot(u, v, n)/dot(v, v, n)))
}
