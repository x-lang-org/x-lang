// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build (linux && !amd64.v3) || darwin || freebsd || netbsd || openbsd || windows

// Translated from go1.27.5 src/runtime/race/race_v1_amd64.go
module race

import runtime.race.internal.amd64v1 as _
