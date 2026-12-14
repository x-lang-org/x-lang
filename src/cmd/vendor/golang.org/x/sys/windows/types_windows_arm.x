// Copyright 2018 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/cmd/vendor/golang.org/x/sys/windows/types_windows_arm.go
module windows

export struct WSAData {
    export version: uint16,
    export high_version: uint16,
    export description: [byte; WSADESCRIPTION_LEN + 1],
    export system_status: [byte; WSASYS_STATUS_LEN + 1],
    export max_sockets: uint16,
    export max_udp_dg: uint16,
    export vendor_info: &byte,
}

export struct Servent {
    export name: &byte,
    export aliases: &&byte,
    export port: uint16,
    export proto: &byte,
}

export struct JOBOBJECT_BASIC_LIMIT_INFORMATION {
    export per_process_user_time_limit: int64,
    export per_job_user_time_limit: int64,
    export limit_flags: uint32,
    export minimum_working_set_size: uintptr,
    export maximum_working_set_size: uintptr,
    export active_process_limit: uint32,
    export affinity: uintptr,
    export priority_class: uint32,
    export scheduling_class: uint32,
    _uint32: uint32,
}
