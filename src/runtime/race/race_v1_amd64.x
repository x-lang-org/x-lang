// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build (linux && !amd64.v3) || darwin || freebsd || netbsd || openbsd || windows

// X 0.0.3 — src/runtime/race/race_v1_amd64.x
module race

import runtime.race.internal.amd64v1 as _
