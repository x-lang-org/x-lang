// CLBG benchmark: binary-trees (Go, single-threaded)

package main

import (
	"fmt"
	"os"
	"strconv"
)

type Node struct {
	left, right *Node
}

func bottomUpTree(depth int) *Node {
	if depth > 0 {
		return &Node{bottomUpTree(depth - 1), bottomUpTree(depth - 1)}
	}
	return &Node{}
}

func itemCheck(n *Node) int {
	if n.left == nil {
		return 1
	}
	return 1 + itemCheck(n.left) + itemCheck(n.right)
}

func main() {
	n := 18
	if len(os.Args) > 1 {
		if v, err := strconv.Atoi(os.Args[1]); err == nil {
			n = v
		}
	}
	minDepth := 4
	maxDepth := 4
	if minDepth+2 > n {
		maxDepth = minDepth + 2
	} else {
		maxDepth = n
	}
	stretchDepth := maxDepth + 1

	stretch := bottomUpTree(stretchDepth)
	fmt.Printf("stretch tree of depth %d\t check: %d\n", stretchDepth, itemCheck(stretch))

	longLived := bottomUpTree(maxDepth)

	for depth := minDepth; depth <= maxDepth; depth += 2 {
		iterations := 1 << uint(maxDepth-depth+minDepth)
		check := 0
		for i := 1; i <= iterations; i++ {
			temp := bottomUpTree(depth)
			check += itemCheck(temp)
		}
		fmt.Printf("%d\t trees of depth %d\t check: %d\n", iterations, depth, check)
	}
	fmt.Printf("long lived tree of depth %d\t check: %d\n", maxDepth, itemCheck(longLived))
}
