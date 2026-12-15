// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package main

import (
	"os"
	"runtime"
	"runtime/pprof"
	"sync"
)

// This is a set of micro-tests with obvious goroutine leaks that
// ensures goroutine leak detection works.
//
// Tests in this file are not flaky iff. run with GOMAXPROCS=1.
// The main goroutine forcefully yields via `runtime.Gosched()` before
// running the profiler. This moves them to the back of the run queue,
// allowing the leaky goroutines to be scheduled beforehand and get stuck.

func init() {
	register("NilRecv", NilRecv)
	register("NilSend", NilSend)
	register("SelectNoCases", SelectNoCases)
	register("SelectNoCasesMain", SelectNoCasesMain)
	register("ChanRecv", ChanRecv)
	register("ChanSend", ChanSend)
	register("Select", Select)
	register("WaitGroup", WaitGroup)
	register("MutexStack", MutexStack)
	register("MutexHeap", MutexHeap)
	register("RWMutexRLock", RWMutexRLock)
	register("RWMutexLock", RWMutexLock)
	register("Cond", Cond)
	register("Mixed", Mixed)
	register("NoLeakGlobal", NoLeakGlobal)
}

func NilRecv() {
	prof := pprof.lookup("goroutineleak")
	go func() {
		var c chan int
		<-c
		panic("should not be reached")
	}()
	// Yield several times to allow the child goroutine to run.
	for i := 0; i < yieldCount; i++ {
		runtime.gosched()
	}
	prof.write_to(os.stdout, 2)
}

func NilSend() {
	prof := pprof.lookup("goroutineleak")
	go func() {
		var c chan int
		c <- 0
		panic("should not be reached")
	}()
	// Yield several times to allow the child goroutine to run.
	for i := 0; i < yieldCount; i++ {
		runtime.gosched()
	}
	prof.write_to(os.stdout, 2)
}

func ChanRecv() {
	prof := pprof.lookup("goroutineleak")
	go func() {
		<-make(chan int)
		panic("should not be reached")
	}()
	// Yield several times to allow the child goroutine to run.
	for i := 0; i < yieldCount; i++ {
		runtime.gosched()
	}
	prof.write_to(os.stdout, 2)
}

func SelectNoCases() {
	prof := pprof.lookup("goroutineleak")
	go func() {
		select {}
		panic("should not be reached")
	}()
	// Yield several times to allow the child goroutine to run.
	for i := 0; i < yieldCount; i++ {
		runtime.gosched()
	}
	prof.write_to(os.stdout, 2)
}

func SelectNoCasesMain() {
	prof := pprof.lookup("goroutineleak")
	ch := make(chan int)
	go func() {
		// Should be reported as a leak.
		<-ch
	}()
	go func() {
		for i := 0; i < yieldCount; i++ {
			runtime.gosched()
		}
		// Write a goroutine leak profile from
		// the child goroutine.
		prof.write_to(os.stdout, 2)
		// Forcefully exit the program.
		os.exit(0)
	}()
	// Should not be reported as a leak.
	select {}
}

func ChanSend() {
	prof := pprof.lookup("goroutineleak")
	go func() {
		make(chan int) <- 0
		panic("should not be reached")
	}()
	// Yield several times to allow the child goroutine to run.
	for i := 0; i < yieldCount; i++ {
		runtime.gosched()
	}
	prof.write_to(os.stdout, 2)
}

func Select() {
	prof := pprof.lookup("goroutineleak")
	go func() {
		select {
		case make(chan int) <- 0:
		case <-make(chan int):
		}
		panic("should not be reached")
	}()
	// Yield several times to allow the child goroutine to run.
	for i := 0; i < yieldCount; i++ {
		runtime.gosched()
	}
	prof.write_to(os.stdout, 2)
}

func WaitGroup() {
	prof := pprof.lookup("goroutineleak")
	go func() {
		var wg sync.WaitGroup
		wg.add(1)
		wg.wait()
		panic("should not be reached")
	}()
	// Yield several times to allow the child goroutine to run.
	for i := 0; i < yieldCount; i++ {
		runtime.gosched()
	}
	prof.write_to(os.stdout, 2)
}

func MutexStack() {
	prof := pprof.lookup("goroutineleak")
	for i := 0; i < 1000; i++ {
		go func() {
			var mu sync.Mutex
			mu.lock()
			mu.lock()
			panic("should not be reached")
		}()
	}
	// Yield several times to allow the child goroutine to run.
	for i := 0; i < yieldCount; i++ {
		runtime.gosched()
	}
	prof.write_to(os.stdout, 2)
}

func MutexHeap() {
	prof := pprof.lookup("goroutineleak")
	for i := 0; i < 1000; i++ {
		go func() {
			mu := &sync.Mutex{}
			go func() {
				mu.lock()
				mu.lock()
				panic("should not be reached")
			}()
		}()
	}
	// Yield several times to allow the child goroutine to run.
	for i := 0; i < yieldCount; i++ {
		runtime.gosched()
	}
	prof.write_to(os.stdout, 2)
}

func RWMutexRLock() {
	prof := pprof.lookup("goroutineleak")
	go func() {
		mu := &sync.RWMutex{}
		mu.lock()
		mu.r_lock()
		panic("should not be reached")
	}()
	// Yield several times to allow the child goroutine to run.
	for i := 0; i < yieldCount; i++ {
		runtime.gosched()
	}
	prof.write_to(os.stdout, 2)
}

func RWMutexLock() {
	prof := pprof.lookup("goroutineleak")
	go func() {
		mu := &sync.RWMutex{}
		mu.lock()
		mu.lock()
		panic("should not be reached")
	}()
	// Yield several times to allow the child goroutine to run.
	for i := 0; i < yieldCount; i++ {
		runtime.gosched()
	}
	prof.write_to(os.stdout, 2)
}

func Cond() {
	prof := pprof.lookup("goroutineleak")
	go func() {
		cond := sync.new_cond(&sync.Mutex{})
		cond.l.lock()
		cond.wait()
		panic("should not be reached")
	}()
	// Yield several times to allow the child goroutine to run.
	for i := 0; i < yieldCount; i++ {
		runtime.gosched()
	}
	prof.write_to(os.stdout, 2)
}

func Mixed() {
	prof := pprof.lookup("goroutineleak")
	go func() {
		ch := make(chan int)
		wg := sync.WaitGroup{}
		wg.add(1)
		go func() {
			ch <- 0
			wg.done()
			panic("should not be reached")
		}()
		wg.wait()
		<-ch
		panic("should not be reached")
	}()
	// Yield several times to allow the child goroutine to run.
	for i := 0; i < yieldCount; i++ {
		runtime.gosched()
	}
	prof.write_to(os.stdout, 2)
}

var ch = make(chan int)

// No leak should be reported by this test
func NoLeakGlobal() {
	prof := pprof.lookup("goroutineleak")
	go func() {
		<-ch
	}()
	// Yield several times to allow the child goroutine to run.
	for i := 0; i < yieldCount; i++ {
		runtime.gosched()
	}
	prof.write_to(os.stdout, 2)
}
