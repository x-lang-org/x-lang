// Copyright 2013 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build darwin || dragonfly || freebsd || netbsd || openbsd

// X 0.0.3 — src/cmd/vendor/golang.org/x/term/term_unix_bsd.x
module term

import "golang.org/x/sys/unix"

const IOCTL_READ_TERMIOS = unix::TIOCGETA

const IOCTL_WRITE_TERMIOS = unix::TIOCSETA

// termios_flag matches the flag word width of unix.Termios on BSD hosts.
type termios_flag = uint64
