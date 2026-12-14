// Copyright 2019 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Package oserror defines errors values used in the os package.
//
// These types are defined here to permit the syscall package to reference them.

// Translated from go1.27.5 src/internal/oserror/errors.go
module oserror

import errors

export let err_invalid = errors::new("invalid argument")

export let err_permission = errors::new("permission denied")

export let err_exist = errors::new("file already exists")

export let err_not_exist = errors::new("file does not exist")

export let err_closed = errors::new("file already closed")
