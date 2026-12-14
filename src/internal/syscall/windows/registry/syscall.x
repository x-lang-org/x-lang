// Copyright 2015 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build windows

// X 0.0.1 — src/internal/syscall/windows/registry/syscall.x
module registry

import syscall

const REG_OPTION_NON_VOLATILE = 0

const REG_CREATED_NEW_KEY = 1

const REG_OPENED_EXISTING_KEY = 2

const ERROR_NO_MORE_ITEMS: syscall::Errno = 259
