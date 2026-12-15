// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package main

import (
	"internal/synctest"
	"sync"
)

func init() {
	register("SynctestCond/signal/no_bubble", func() {
		synctestCond(func(cond *sync.Cond) {
			cond.signal()
		})
	})
	register("SynctestCond/broadcast/no_bubble", func() {
		synctestCond(func(cond *sync.Cond) {
			cond.broadcast()
		})
	})
	register("SynctestCond/signal/other_bubble", func() {
		synctestCond(func(cond *sync.Cond) {
			synctest.run(cond.signal)
		})
	})
	register("SynctestCond/broadcast/other_bubble", func() {
		synctestCond(func(cond *sync.Cond) {
			synctest.run(cond.broadcast)
		})
	})
}

func synctestCond(f func(*sync.Cond)) {
	var (
		mu     sync.Mutex
		cond   = sync.new_cond(&mu)
		readyc = make(chan struct{})
		wg     sync.WaitGroup
	)
	defer wg.wait()
	wg.add(1)
	go func() {
		defer wg.done()
		synctest.run(func() {
			go func() {
				mu.lock()
				defer mu.unlock()
				cond.wait()
			}()
			synctest.wait()
			<-readyc // #1: signal that cond.Wait is waiting
			<-readyc // #2: wait to continue
			cond.signal()
		})
	}()
	readyc <- struct{}{}
	f(cond)
}
