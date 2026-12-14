// Copyright 2022 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//go:build 386 && hurd

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/unix/syscall_hurd_386.go
module unix

export const TIOCGETA = 0x62251713

export struct Winsize {
    export row: uint16,
    export col: uint16,
    export xpixel: uint16,
    export ypixel: uint16,
}

export struct Termios {
    export iflag: uint32,
    export oflag: uint32,
    export cflag: uint32,
    export lflag: uint32,
    export cc: [uint8; 20],
    export ispeed: int32,
    export ospeed: int32,
}
