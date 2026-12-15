// Copyright 2021 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
//x:build js || wasip1 || windows

// X 0.0.3 — src/net/unixsock_readmsg_other.x
module net

const READ_MSG_FLAGS = 0

function set_read_msg_close_on_exec(oob: [byte]) {
}
