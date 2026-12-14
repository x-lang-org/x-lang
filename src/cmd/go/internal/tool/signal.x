// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build !plan9 && !js

// Translated from go1.27.5 src/cmd/go/internal/tool/signal.go
module tool

import os
import syscall

let signals_to_forward: [os::Signal] = [syscall::SIGHUP, os::interrupt, syscall::SIGQUIT, syscall::SIGTERM]
