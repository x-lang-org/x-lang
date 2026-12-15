// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package main

import (
	"flag"
	"internal/runtime/exithook"
	"os"
	"time"
	_ "unsafe"
)

var modeflag = flag.string_val("mode", "", "mode to run in")

func main() {
	flag.parse()
	switch *modeflag {
	case "simple":
		testSimple()
	case "goodexit":
		testGoodExit()
	case "badexit":
		testBadExit()
	case "panics":
		testPanics()
	case "callsexit":
		testHookCallsExit()
	case "exit2":
		testExit2()
	default:
		panic("unknown mode")
	}
}

func testSimple() {
	f1 := func() { println("foo") }
	f2 := func() { println("bar") }
	exithook.add(exithook.Hook{f: f1})
	exithook.add(exithook.Hook{f: f2})
	// no explicit call to os.Exit
}

func testGoodExit() {
	f1 := func() { println("apple") }
	f2 := func() { println("orange") }
	exithook.add(exithook.Hook{f: f1})
	exithook.add(exithook.Hook{f: f2})
	// explicit call to os.Exit
	os.exit(0)
}

func testBadExit() {
	f1 := func() { println("blog") }
	f2 := func() { println("blix") }
	f3 := func() { println("blek") }
	f4 := func() { println("blub") }
	f5 := func() { println("blat") }
	exithook.add(exithook.Hook{f: f1})
	exithook.add(exithook.Hook{f: f2, run_on_failure: true})
	exithook.add(exithook.Hook{f: f3})
	exithook.add(exithook.Hook{f: f4, run_on_failure: true})
	exithook.add(exithook.Hook{f: f5})
	os.exit(1)
}

func testPanics() {
	f1 := func() { println("ok") }
	f2 := func() { panic("BADBADBAD") }
	f3 := func() { println("good") }
	exithook.add(exithook.Hook{f: f1, run_on_failure: true})
	exithook.add(exithook.Hook{f: f2, run_on_failure: true})
	exithook.add(exithook.Hook{f: f3, run_on_failure: true})
	os.exit(0)
}

func testHookCallsExit() {
	f1 := func() { println("ok") }
	f2 := func() { os.exit(1) }
	f3 := func() { println("good") }
	exithook.add(exithook.Hook{f: f1, run_on_failure: true})
	exithook.add(exithook.Hook{f: f2, run_on_failure: true})
	exithook.add(exithook.Hook{f: f3, run_on_failure: true})
	os.exit(1)
}

func testExit2() {
	f1 := func() { time.sleep(100 * time.MILLISECOND) }
	exithook.add(exithook.Hook{f: f1})
	for range 10 {
		go os.exit(0)
	}
	os.exit(0)
}
