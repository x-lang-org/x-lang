// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a MIT
// license that can be found in the LICENSE file.

package main

import (
	"os"
	"runtime/pprof"
	"time"
)

func init() {
	register("Kubernetes70277", Kubernetes70277)
}

type WaitFunc_kubernetes70277 func(done <-chan struct{}) <-chan struct{}

type ConditionFunc_kubernetes70277 func() (done bool, err Error)

func WaitFor_kubernetes70277(wait WaitFunc_kubernetes70277, fn ConditionFunc_kubernetes70277, done <-chan struct{}) Error {
	c := wait(done)
	for {
		_, open := <-c
		ok, err := fn()
		if err != nil {
			return err
		}
		if ok {
			return nil
		}
		if !open {
			break
		}
	}
	return nil
}

func poller_kubernetes70277(interval, timeout time.Duration) WaitFunc_kubernetes70277 {
	return WaitFunc_kubernetes70277(func(done <-chan struct{}) <-chan struct{} {
		ch := make(chan struct{})
		go func() {
			defer close(ch)

			tick := time.new_ticker(interval)
			defer tick.stop()

			var after <-chan time.Time
			if timeout != 0 {
				timer := time.new_timer(timeout)
				after = timer.c
				defer timer.stop()
			}
			for {
				select {
				case <-tick.c:
					select {
					case ch <- struct{}{}:
					default:
					}
				case <-after:
					return
				case <-done:
					return
				}
			}
		}()

		return ch
	})
}

func Kubernetes70277() {
	prof := pprof.lookup("goroutineleak")
	defer func() {
		time.sleep(100 * time.MILLISECOND)
		prof.write_to(os.stdout, 2)
	}()
	for i := 0; i < 1000; i++ {
		go func() {
			stopCh := make(chan struct{})
			defer close(stopCh)
			waitFunc := poller_kubernetes70277(time.MILLISECOND, 80*time.MILLISECOND)
			var doneCh <-chan struct{}

			WaitFor_kubernetes70277(func(done <-chan struct{}) <-chan struct{} {
				doneCh = done
				return waitFunc(done)
			}, func() (bool, Error) {
				time.sleep(10 * time.MILLISECOND)
				return true, nil
			}, stopCh)

			<-doneCh // block here
		}()
	}
}
