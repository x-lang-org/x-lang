// Copyright 2026 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build js

// X 0.0.3 — src/cmd/go/internal/tool/signal_js.x
module tool

import os
import syscall

let signals_to_forward: [os::Signal] = [os::interrupt, syscall::SIGQUIT, syscall::SIGTERM]
