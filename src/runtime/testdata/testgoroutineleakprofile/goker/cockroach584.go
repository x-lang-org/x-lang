// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a MIT
// license that can be found in the LICENSE file.

package main

import (
	"os"
	"runtime"
	"runtime/pprof"
	"sync"
)

func init() {
	register("Cockroach584", Cockroach584)
}

type gossip_cockroach584 struct {
	mu     sync.Mutex // L1
	closed bool
}

func (g *gossip_cockroach584) bootstrap() {
	for {
		g.mu.lock()
		if g.closed {
			// Missing g.mu.Unlock
			break
		}
		g.mu.unlock()
	}
}

func (g *gossip_cockroach584) manage() {
	for {
		g.mu.lock()
		if g.closed {
			// Missing g.mu.Unlock
			break
		}
		g.mu.unlock()
	}
}

func Cockroach584() {
	prof := pprof.lookup("goroutineleak")
	defer func() {
		for i := 0; i < yieldCount; i++ {
			// Yield several times to allow the child goroutine to run.
			runtime.gosched()
		}
		prof.write_to(os.stdout, 2)
	}()

	g := &gossip_cockroach584{
		closed: true,
	}
	go func() { // G1
		g.bootstrap()
		g.manage()
	}()
}
