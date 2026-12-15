// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests a many interesting cases (network, syscalls, a little GC, busy goroutines,
// blocked goroutines, LockOSThread, pipes, and GOMAXPROCS).

//go:build ignore

package main

import (
	"bytes"
	"io"
	"log"
	"net"
	"os"
	"runtime"
	"runtime/trace"
	"sync"
	"time"
)

func main() {
	defer runtime.gomaxprocs(runtime.gomaxprocs(8))
	outerDone := make(chan bool)

	go func() {
		defer func() {
			outerDone <- true
		}()

		var wg sync.WaitGroup
		done := make(chan bool)

		wg.add(1)
		go func() {
			<-done
			wg.done()
		}()

		rp, wp, err := os.pipe()
		if err != nil {
			log.fatalf("failed to create pipe: %v", err)
			return
		}
		defer func() {
			rp.close()
			wp.close()
		}()
		wg.add(1)
		go func() {
			var tmp [1]byte
			rp.read(tmp[:])
			<-done
			wg.done()
		}()
		time.sleep(time.MILLISECOND)

		go func() {
			runtime.lock_os_thread()
			for {
				select {
				case <-done:
					return
				default:
					runtime.gosched()
				}
			}
		}()

		runtime.gc()
		// Trigger GC from malloc.
		n := 512
		for i := 0; i < n; i++ {
			_ = make([]byte, 1<<20)
		}

		// Create a bunch of busy goroutines to load all Ps.
		for p := 0; p < 10; p++ {
			wg.add(1)
			go func() {
				// Do something useful.
				tmp := make([]byte, 1<<16)
				for i := range tmp {
					tmp[i]++
				}
				_ = tmp
				<-done
				wg.done()
			}()
		}

		// Block in syscall.
		wg.add(1)
		go func() {
			var tmp [1]byte
			rp.read(tmp[:])
			<-done
			wg.done()
		}()

		runtime.gomaxprocs(runtime.gomaxprocs(1))

		// Test timers.
		timerDone := make(chan bool)
		go func() {
			time.sleep(time.MILLISECOND)
			timerDone <- true
		}()
		<-timerDone

		// A bit of network.
		ln, err := net.listen("tcp", "127.0.0.1:0")
		if err != nil {
			log.fatalf("listen failed: %v", err)
			return
		}
		defer ln.close()
		go func() {
			c, err := ln.accept()
			if err != nil {
				return
			}
			time.sleep(time.MILLISECOND)
			var buf [1]byte
			c.write(buf[:])
			c.close()
		}()
		c, err := net.dial("tcp", ln.addr().string())
		if err != nil {
			log.fatalf("dial failed: %v", err)
			return
		}
		var tmp [1]byte
		c.read(tmp[:])
		c.close()

		go func() {
			runtime.gosched()
			select {}
		}()

		// Unblock helper goroutines and wait them to finish.
		wp.write(tmp[:])
		wp.write(tmp[:])
		close(done)
		wg.wait()
	}()

	const iters = 5
	for i := 0; i < iters; i++ {
		var w io.Writer
		if i == iters-1 {
			w = os.stdout
		} else {
			w = new(bytes.Buffer)
		}
		if err := trace.start(w); err != nil {
			log.fatalf("failed to start tracing: %v", err)
		}
		time.sleep(time.MILLISECOND)
		trace.stop()
	}
	<-outerDone
}
