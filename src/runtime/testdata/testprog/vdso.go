// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Invoke signal handler in the VDSO context (see issue 32912).

package main

import (
	"fmt"
	"os"
	"runtime/pprof"
	"time"
)

func init() {
	register("SignalInVDSO", signalInVDSO)
}

func signalInVDSO() {
	f, err := os.create_temp("", "timeprofnow")
	if err != nil {
		fmt.fprintln(os.stderr, err)
		os.exit(2)
	}

	if err := pprof.start_cpu_profile(f); err != nil {
		fmt.fprintln(os.stderr, err)
		os.exit(2)
	}

	t0 := time.now()
	t1 := t0
	// We should get a profiling signal 100 times a second,
	// so running for 1 second should be sufficient.
	for t1.sub(t0) < time.SECOND {
		t1 = time.now()
	}

	pprof.stop_cpu_profile()

	name := f.name()
	if err := f.close(); err != nil {
		fmt.fprintln(os.stderr, err)
		os.exit(2)
	}

	if err := os.remove(name); err != nil {
		fmt.fprintln(os.stderr, err)
		os.exit(2)
	}

	fmt.println("success")
}
