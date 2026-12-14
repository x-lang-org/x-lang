// Copyright 2025 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.
// Architecture-independent definitions.

// Translated from go1.27.5 src/internal/runtime/syscall/windows/defs_windows.go
module windows

export const CURRENT_PROCESS = ~(0 as uintptr)

export const CURRENT_THREAD = ~(1 as uintptr)

export const INVALID_HANDLE_VALUE = ~(0 as uintptr)

export const DWORD_MAX = 0xffffffff

export const PROT_NONE = 0

export const PROT_READ = 1

export const PROT_WRITE = 2

export const PROT_EXEC = 4

export const MAP_ANON = 1

export const MAP_PRIVATE = 2

export const DUPLICATE_SAME_ACCESS = 0x2

export const THREAD_PRIORITY_HIGHEST = 0x2

export const SIGINT = 0x2

export const SIGTERM = 0xF

export const CTRL_C_EVENT = 0x0

export const CTRL_BREAK_EVENT = 0x1

export const CTRL_CLOSE_EVENT = 0x2

export const CTRL_LOGOFF_EVENT = 0x5

export const CTRL_SHUTDOWN_EVENT = 0x6

export const EXCEPTION_ACCESS_VIOLATION = 0xc0000005

export const EXCEPTION_IN_PAGE_ERROR = 0xc0000006

export const EXCEPTION_BREAKPOINT = 0x80000003

export const EXCEPTION_ILLEGAL_INSTRUCTION = 0xc000001d

export const EXCEPTION_FLT_DENORMAL_OPERAND = 0xc000008d

export const EXCEPTION_FLT_DIVIDE_BY_ZERO = 0xc000008e

export const EXCEPTION_FLT_INEXACT_RESULT = 0xc000008f

export const EXCEPTION_FLT_OVERFLOW = 0xc0000091

export const EXCEPTION_FLT_UNDERFLOW = 0xc0000093

export const EXCEPTION_INT_DIVIDE_BY_ZERO = 0xc0000094

export const EXCEPTION_INT_OVERFLOW = 0xc0000095

export const ERROR_ACCESS_DENIED = 5

export const SEM_FAILCRITICALERRORS = 0x0001

export const SEM_NOGPFAULTERRORBOX = 0x0002

export const SEM_NOOPENFILEERRORBOX = 0x8000

export const WER_FAULT_REPORTING_NO_UI = 0x0020

export const INFINITE = 0xffffffff

export const WAIT_TIMEOUT = 258

export const FAIL_FAST_GENERATE_EXCEPTION_ADDRESS = 0x1

export const EXCEPTION_CONTINUE_EXECUTION = -0x1

export const EXCEPTION_CONTINUE_SEARCH = 0x0

export const EXCEPTION_CONTINUE_SEARCH_SEH = 0x1

export const CREATE_WAITABLE_TIMER_HIGH_RESOLUTION = 0x00000002

export const SYNCHRONIZE = 0x00100000

export const TIMER_QUERY_STATE = 0x0001

export const TIMER_MODIFY_STATE = 0x0002

export const STATUS_SUCCESS = 0x00000000

export const STATUS_PENDING = 0x00000103

export const STATUS_CANCELLED = 0xC0000120

// https://learn.microsoft.com/en-us/windows/win32/api/sysinfoapi/ns-sysinfoapi-system_info
export struct SystemInfo {
    export processor_architecture: uint16,
    export reserved: uint16,
    export page_size: uint32,
    export minimum_application_address: &byte,
    export maximum_application_address: &byte,
    export active_processor_mask: uintptr,
    export number_of_processors: uint32,
    export processor_type: uint32,
    export allocation_granularity: uint32,
    export processor_level: uint16,
    export processor_revision: uint16,
}

// https://learn.microsoft.com/en-us/windows/win32/api/winnt/ns-winnt-exception_pointers
export struct ExceptionPointers {
    export record: &ExceptionRecord,
    export context: &Context,
}

// https://learn.microsoft.com/en-us/windows/win32/api/winnt/ns-winnt-exception_record
export struct ExceptionRecord {
    export exception_code: uint32,
    export exception_flags: uint32,
    export exception_record: &ExceptionRecord,
    export exception_address: uintptr,
    export number_parameters: uint32,
    export exception_information: [uintptr; 15],
}

export type Handle = uintptr

// https://learn.microsoft.com/en-us/windows/win32/api/minwinbase/ns-minwinbase-overlapped
export struct Overlapped {
    export internal: uintptr,
    export internal_high: uintptr,
    export offset: uint32,
    export offset_high: uint32,
    export h_event: Handle,
}

// https://learn.microsoft.com/en-us/windows/win32/api/winnt/ns-winnt-memory_basic_information
export struct MemoryBasicInformation {
    export base_address: uintptr,
    export allocation_base: uintptr,
    export allocation_protect: uint32,
    export partition_id: uint16,
    export region_size: uintptr,
    export state: uint32,
    export protect: uint32,
    export type: uint32,
}

// https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/wdm/ns-wdm-_osversioninfow
export struct OSVERSIONINFOW {
    export os_version_info_size: uint32,
    export major_version: uint32,
    export minor_version: uint32,
    export build_number: uint32,
    export platform_id: uint32,
    export csd_version: [uint16; 128],
}
