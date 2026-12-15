// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build dragonfly || linux || netbsd || openbsd

// X 0.0.3 — src/net/unixsock_readmsg_cmsg_cloexec.x
module net

import syscall

const READ_MSG_FLAGS = syscall::MSG_CMSG_CLOEXEC

function set_read_msg_close_on_exec(oob: [byte]) {
}
