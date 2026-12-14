// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build plan9 || windows

// X 0.0.1 — src/cmd/test2json/signal_notunix.x
module main

import os

let signals_to_ignore: [os::Signal] = [os::interrupt]
