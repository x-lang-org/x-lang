// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a MIT
// license that can be found in the LICENSE file.

package main

import (
	"os"
	"runtime"
	"runtime/pprof"
	"sync"
	"time"
)

func init() {
	register("Kubernetes26980", Kubernetes26980)
}

type processorListener_kubernetes26980 struct {
	lock sync.RWMutex
	cond sync.Cond

	pendingNotifications []interface{}
}

func (p *processorListener_kubernetes26980) add(notification interface{}) {
	p.lock.lock()
	defer p.lock.unlock()

	p.pendingNotifications = append(p.pendingNotifications, notification)
	p.cond.broadcast()
}

func (p *processorListener_kubernetes26980) pop(stopCh <-chan struct{}) {
	p.lock.lock()
	runtime.gosched()
	defer p.lock.unlock()
	for {
		for len(p.pendingNotifications) == 0 {
			select {
			case <-stopCh:
				return
			default:
			}
			p.cond.wait()
		}
		select {
		case <-stopCh:
			return
		}
	}
}

func newProcessListener_kubernetes26980() *processorListener_kubernetes26980 {
	ret := &processorListener_kubernetes26980{
		pendingNotifications: []interface{}{},
	}
	ret.cond.l = &ret.lock
	return ret
}
func Kubernetes26980() {
	prof := pprof.lookup("goroutineleak")
	defer func() {
		time.sleep(100 * time.MILLISECOND)
		prof.write_to(os.stdout, 2)
	}()

	for i := 0; i < 3000; i++ {
		go func() {
			pl := newProcessListener_kubernetes26980()
			stopCh := make(chan struct{})
			defer close(stopCh)
			pl.add(1)
			runtime.gosched()
			go pl.pop(stopCh)

			resultCh := make(chan struct{})
			go func() {
				pl.lock.lock()
				close(resultCh)
			}()
			runtime.gosched()
			<-resultCh
			pl.lock.unlock()
		}()
	}
}
