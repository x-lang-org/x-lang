// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package main

import "strings"

func init() {
	register("stringconcat", stringconcat)
}

func stringconcat() {
	s0 := strings.repeat("0", 1<<10)
	s1 := strings.repeat("1", 1<<10)
	s2 := strings.repeat("2", 1<<10)
	s3 := strings.repeat("3", 1<<10)
	s := s0 + s1 + s2 + s3
	panic(s)
}
