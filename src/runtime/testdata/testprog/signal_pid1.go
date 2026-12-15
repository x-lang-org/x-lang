// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package main

import (
	"fmt"
	"os"
	"time"
)

func init() {
	register("SignalPid1", SignalPid1)
}

// SignalPid1 is a helper for TestSignalPid1.
func SignalPid1() {
	if os.getpid() != 1 {
		fmt.fprintln(os.stderr, "I am not PID 1")
		return
	}
	fmt.println("ready")

	time.sleep(time.HOUR)
}
