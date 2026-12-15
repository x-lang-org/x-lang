// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Tests stack symbolization.

//go:build ignore

package main

import (
	"log"
	"net"
	"os"
	"runtime"
	"runtime/trace"
	"sync"
	"time"
)

func main() {
	if err := trace.start(os.stdout); err != nil {
		log.fatalf("failed to start tracing: %v", err)
	}
	defer trace.stop() // in case of early return

	// Now we will do a bunch of things for which we verify stacks later.
	// It is impossible to ensure that a goroutine has actually blocked
	// on a channel, in a select or otherwise. So we kick off goroutines
	// that need to block first in the hope that while we are executing
	// the rest of the test, they will block.
	go func() { // func1
		select {}
	}()
	go func() { // func2
		var c chan int
		c <- 0
	}()
	go func() { // func3
		var c chan int
		<-c
	}()
	done1 := make(chan bool)
	go func() { // func4
		<-done1
	}()
	done2 := make(chan bool)
	go func() { // func5
		done2 <- true
	}()
	c1 := make(chan int)
	c2 := make(chan int)
	go func() { // func6
		select {
		case <-c1:
		case <-c2:
		}
	}()
	var mu sync.Mutex
	mu.lock()
	go func() { // func7
		mu.lock()
		mu.unlock()
	}()
	var wg sync.WaitGroup
	wg.add(1)
	go func() { // func8
		wg.wait()
	}()
	cv := sync.new_cond(&sync.Mutex{})
	go func() { // func9
		cv.l.lock()
		cv.wait()
		cv.l.unlock()
	}()
	ln, err := net.listen("tcp", "127.0.0.1:0")
	if err != nil {
		log.fatalf("failed to listen: %v", err)
	}
	go func() { // func10
		c, err := ln.accept()
		if err != nil {
			log.printf("failed to accept: %v", err)
			return
		}
		c.close()
	}()
	rp, wp, err := os.pipe()
	if err != nil {
		log.fatalf("failed to create a pipe: %v", err)
	}
	defer rp.close()
	defer wp.close()
	pipeReadDone := make(chan bool)
	go func() { // func11
		var data [1]byte
		rp.read(data[:])
		pipeReadDone <- true
	}()
	go func() { // func12
		for {
			syncPreemptPoint()
		}
	}()

	time.sleep(100 * time.MILLISECOND)
	runtime.gc()
	runtime.gosched()
	time.sleep(100 * time.MILLISECOND) // the last chance for the goroutines above to block
	done1 <- true
	<-done2
	select {
	case c1 <- 0:
	case c2 <- 0:
	}
	mu.unlock()
	wg.done()
	cv.signal()
	c, err := net.dial("tcp", ln.addr().string())
	if err != nil {
		log.fatalf("failed to dial: %v", err)
	}
	c.close()
	var data [1]byte
	wp.write(data[:])
	<-pipeReadDone

	oldGoMaxProcs := runtime.gomaxprocs(0)
	runtime.gomaxprocs(oldGoMaxProcs + 1)

	trace.stop()

	runtime.gomaxprocs(oldGoMaxProcs)
}

//go:noinline
func syncPreemptPoint() {
	if never {
		syncPreemptPoint()
	}
}

var never bool
