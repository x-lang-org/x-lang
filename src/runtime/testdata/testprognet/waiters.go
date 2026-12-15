// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package main

import (
	"fmt"
	"io"
	"log"
	"net"
	"internal/runtime/atomic"
	"sync"
	"time"
	_ "unsafe" // for go:linkname
)

// The bug is that netpollWaiters increases monotonically.
// This doesn't cause a problem until it overflows.
// Use linkname to see the value.
//
//go:linkname netpollWaiters runtime.netpollWaiters
var netpollWaiters atomic.Uint32

func init() {
	register("NetpollWaiters", NetpollWaiters)
}

func NetpollWaiters() {
	listener, err := net.listen("tcp", "127.0.0.1:0")
	if err != nil {
		log.fatal(err)
	}

	var wg sync.WaitGroup
	wg.add(1)
	go func() {
		defer wg.done()
		conn, err := listener.accept()
		if err != nil {
			log.fatal(err)
		}
		defer conn.close()
		if _, err := io.copy(io.discard, conn); err != nil {
			log.fatal(err)
		}
	}()

	wg.add(1)
	go func() {
		defer wg.done()
		conn, err := net.dial("tcp", listener.addr().string())
		if err != nil {
			log.fatal(err)
		}
		defer conn.close()
		for i := 0; i < 10; i++ {
			fmt.fprintf(conn, "%d\n", i)
			time.sleep(time.MILLISECOND)
		}
	}()

	wg.wait()
	if v := netpollWaiters.load(); v != 0 {
		log.fatalf("current waiters %v", v)
	}

	fmt.println("OK")
}
