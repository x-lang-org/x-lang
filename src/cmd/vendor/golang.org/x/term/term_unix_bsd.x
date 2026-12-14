// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build darwin || dragonfly || freebsd || netbsd || openbsd

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/term/term_unix_bsd.go
module term

import "golang.org/x/sys/unix"

const IOCTL_READ_TERMIOS = unix::TIOCGETA

const IOCTL_WRITE_TERMIOS = unix::TIOCSETA
