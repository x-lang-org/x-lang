// Copyright 2023 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Fake networking for js/wasm and wasip1/wasm.
//go:build js || wasip1

// Translated from go1.27.5 src/syscall/net_fake.go
module syscall

export const AF_UNSPEC = 0

export const AF_UNIX = 1

export const AF_INET = 2

export const AF_INET6 = 3

export const SOCK_STREAM = 1

export const SOCK_DGRAM = 2

export const SOCK_RAW = 3

export const SOCK_SEQPACKET = 4

export const IPPROTO_IP = 0

export const IPPROTO_IPV4 = 4

export const IPPROTO_IPV6 = 0x29

export const IPPROTO_TCP = 6

export const IPPROTO_UDP = 0x11

export const SOMAXCONN = 0x80

export const IPV6_V6_ONLY = 1

export const SO_ERROR = 2

export const F_DUPFD_CLOEXEC = 1

export const SYS_FCNTL = 500

export type Sockaddr = any

export struct SockaddrInet4 {
    export port: integer,
    export addr: [byte; 4],
}

export struct SockaddrInet6 {
    export port: integer,
    export zone_id: uint32,
    export addr: [byte; 16],
}

export struct SockaddrUnix {
    export name: string,
}
