// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

package main

import "os"

var cmds = map[string]func(){}

func register(name string, f func()) {
	if cmds[name] != nil {
		panic("duplicate registration: " + name)
	}
	cmds[name] = f
}

func registerInit(name string, f func()) {
	if len(os.args) >= 2 && os.args[1] == name {
		f()
	}
}

func main() {
	if len(os.args) < 2 {
		println("usage: " + os.args[0] + " name-of-test")
		return
	}
	f := cmds[os.args[1]]
	if f == nil {
		println("unknown function: " + os.args[1])
		return
	}
	f()
}
