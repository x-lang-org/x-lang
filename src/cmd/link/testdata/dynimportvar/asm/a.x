// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// This is a separate package because we cannot have Go
// assembly code and cx code in the same package.

//x:build darwin

module asm

// load mach_task_self_ from assembly code
extern export function mach_task_self() -> uint32
