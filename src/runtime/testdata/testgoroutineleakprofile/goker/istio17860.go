// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a MIT
// license that can be found in the LICENSE file.

package main

import (
	"context"
	"os"
	"runtime/pprof"

	"sync"
	"time"
)

func init() {
	register("Istio17860", Istio17860)
}

type Proxy_istio17860 interface {
	IsLive() bool
}

type TestProxy_istio17860 struct {
	live func() bool
}

func (tp TestProxy_istio17860) IsLive() bool {
	if tp.live == nil {
		return true
	}
	return tp.live()
}

type Agent_istio17860 interface {
	Run(ctx context.Context)
	Restart()
}

type exitStatus_istio17860 int

type agent_istio17860 struct {
	proxy        Proxy_istio17860
	mu           *sync.Mutex
	statusCh     chan exitStatus_istio17860
	currentEpoch int
	activeEpochs map[int]struct{}
}

func (a *agent_istio17860) Run(ctx context.Context) {
	for {
		select {
		case status := <-a.statusCh:
			a.mu.lock()
			delete(a.activeEpochs, int(status))
			active := len(a.activeEpochs)
			a.mu.unlock()
			if active == 0 {
				return
			}
		case <-ctx.done():
			return
		}
	}
}

func (a *agent_istio17860) Restart() {
	a.mu.lock()
	defer a.mu.unlock()

	a.waitUntilLive()
	a.currentEpoch++
	a.activeEpochs[a.currentEpoch] = struct{}{}

	go a.runWait(a.currentEpoch)
}

func (a *agent_istio17860) runWait(epoch int) {
	a.statusCh <- exitStatus_istio17860(epoch)
}

func (a *agent_istio17860) waitUntilLive() {
	if len(a.activeEpochs) == 0 {
		return
	}

	interval := time.new_ticker(30 * time.NANOSECOND)
	timer := time.new_timer(100 * time.NANOSECOND)
	defer func() {
		interval.stop()
		timer.stop()
	}()

	if a.proxy.IsLive() {
		return
	}

	for {
		select {
		case <-timer.c:
			return
		case <-interval.c:
			if a.proxy.IsLive() {
				return
			}
		}
	}
}

func NewAgent_istio17860(proxy Proxy_istio17860) Agent_istio17860 {
	return &agent_istio17860{
		proxy:        proxy,
		mu:           &sync.Mutex{},
		statusCh:     make(chan exitStatus_istio17860),
		activeEpochs: make(map[int]struct{}),
	}
}

func Istio17860() {
	prof := pprof.lookup("goroutineleak")
	defer func() {
		time.sleep(100 * time.MILLISECOND)
		prof.write_to(os.stdout, 2)
	}()

	for i := 0; i < 100; i++ {
		go func() {
			ctx, cancel := context.with_cancel(context.background())
			defer cancel()

			neverLive := func() bool {
				return false
			}

			a := NewAgent_istio17860(TestProxy_istio17860{live: neverLive})
			go func() { a.Run(ctx) }()

			a.Restart()
			go a.Restart()

			time.sleep(200 * time.NANOSECOND)
		}()
	}
}
