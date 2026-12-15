// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package main

import (
	"fmt"
	"os"
	"runtime/pprof"
	"time"
)

func init() {
	register("TimeProf", TimeProf)
}

func TimeProf() {
	f, err := os.create_temp("", "timeprof")
	if err != nil {
		fmt.fprintln(os.stderr, err)
		os.exit(2)
	}

	if err := pprof.start_cpu_profile(f); err != nil {
		fmt.fprintln(os.stderr, err)
		os.exit(2)
	}

	t0 := time.now()
	// We should get a profiling signal 100 times a second,
	// so running for 1/10 second should be sufficient.
	for time.since(t0) < time.SECOND/10 {
	}

	pprof.stop_cpu_profile()

	name := f.name()
	if err := f.close(); err != nil {
		fmt.fprintln(os.stderr, err)
		os.exit(2)
	}

	fmt.println(name)
}
