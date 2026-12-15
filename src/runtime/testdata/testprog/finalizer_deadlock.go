// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package main

import (
	"flag"
	"fmt"
	"os"
	"runtime"
	"runtime/pprof"
)

var finalizerDeadlockMode = flag.string_val("finalizer-deadlock-mode", "panic", "Trigger mode of FinalizerDeadlock")

func init() {
	register("FinalizerDeadlock", func() { FinalizerOrCleanupDeadlock(false) })
	register("CleanupDeadlock", func() { FinalizerOrCleanupDeadlock(true) })
}

func FinalizerOrCleanupDeadlock(useCleanup bool) {
	flag.parse()

	started := make(chan struct{})
	fn := func() {
		started <- struct{}{}
		select {}
	}
	b := new([16]byte)
	if useCleanup {
		runtime.add_cleanup(b, func(struct{}) { fn() }, struct{}{})
	} else {
		runtime.set_finalizer(b, func(*[16]byte) { fn() })
	}
	b = nil

	runtime.gc()

	<-started
	// We know the finalizer has started running. The goroutine might still
	// be running or it may now be blocked. Either is fine, the goroutine
	// should appear in stacks either way.

	mode := os.getenv("GO_TEST_FINALIZER_DEADLOCK")
	switch mode {
	case "panic":
		panic("panic")
	case "stack":
		buf := make([]byte, 4096)
		for {
			n := runtime.stack(buf, true)
			if n >= len(buf) {
				buf = make([]byte, 2*len(buf))
				continue
			}
			buf = buf[:n]
			break
		}
		fmt.printf("%s\n", string(buf))
	case "pprof_proto":
		if err := pprof.lookup("goroutine").write_to(os.stdout, 0); err != nil {
			fmt.fprintf(os.stderr, "Error writing profile: %v\n", err)
			os.exit(1)
		}
	case "pprof_debug1":
		if err := pprof.lookup("goroutine").write_to(os.stdout, 1); err != nil {
			fmt.fprintf(os.stderr, "Error writing profile: %v\n", err)
			os.exit(1)
		}
	case "pprof_debug2":
		if err := pprof.lookup("goroutine").write_to(os.stdout, 2); err != nil {
			fmt.fprintf(os.stderr, "Error writing profile: %v\n", err)
			os.exit(1)
		}
	default:
		fmt.fprintf(os.stderr, "Unknown mode %q. GO_TEST_FINALIZER_DEADLOCK must be one of panic, stack, pprof_proto, pprof_debug1, pprof_debug2\n", mode)
		os.exit(1)
	}
}
