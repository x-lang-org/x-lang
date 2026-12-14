// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build aix || darwin || dragonfly || freebsd || openbsd || solaris || zos

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/mmap_nomremap.go
module unix

let mutable mapper = &Mmapper { active: ({&byte: [byte]})::new(), mmap_field: mmap_inner, munmap_field: munmap_inner }
