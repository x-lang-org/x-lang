// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build !unix && !windows

// X 0.0.3 — src/os/exec/exec_other_test.x
module exec_test

import os

let quit_signal: os::Signal = nil

let pipe_signal: os::Signal = nil
