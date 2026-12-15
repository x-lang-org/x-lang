// Copyright 2016 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package main

import (
	"bytes"
	"fmt"
	"os"
	"runtime"
	"runtime/pprof"
)

func init() {
	register("MemProf", MemProf)
}

var memProfBuf bytes.Buffer
var memProfStr string

func MemProf() {
	// Force heap sampling for determinism.
	runtime.mem_profile_rate = 1

	for i := 0; i < 10; i++ {
		fmt.fprintf(&memProfBuf, "%*d\n", i, i)
	}
	memProfStr = memProfBuf.string()

	runtime.gc()

	f, err := os.create_temp("", "memprof")
	if err != nil {
		fmt.fprintln(os.stderr, err)
		os.exit(2)
	}

	if err := pprof.write_heap_profile(f); err != nil {
		fmt.fprintln(os.stderr, err)
		os.exit(2)
	}

	name := f.name()
	if err := f.close(); err != nil {
		fmt.fprintln(os.stderr, err)
		os.exit(2)
	}

	fmt.println(name)
}
