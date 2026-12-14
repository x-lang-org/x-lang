// compile
// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — test/fixedbugs/issue19555.x
module p

export struct NodeLink {}

// A role our end of NodeLink is intended to play
export type LinkRole = int64

export const LINK_SERVER: LinkRole = 0

export const LINK_CLIENT: LinkRole = 1

// for testing:
const LINK_NO_RECV_SEND: LinkRole = 1 << 16

const LINK_FLAGS_MASK: LinkRole = ((1 << 32) - 1) << 16

export function new_node_link(role: LinkRole) -> &NodeLink {
    let mutable next_conn_id: uint32 = 0
    when role & ~LINK_FLAGS_MASK is {
        LINK_SERVER => {
            next_conn_id = 0
        }
        LINK_CLIENT => {
            next_conn_id = 1
        }
        _ => {
            panic("invalid conn role")
        }
    }
    _ = next_conn_id
    return nil
}
