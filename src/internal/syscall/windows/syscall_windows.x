// Copyright 2014 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/windows/syscall_windows.go
module windows

import sync
import syscall
import unsafe

// can_use_long_paths is true when the OS supports opting into
// proper long path handling without the need for fixups.
//go:linkname can_use_long_paths internal/syscall/windows.CanUseLongPaths
export let mutable can_use_long_paths: boolean

//go:linkname utf16_ptr_to_string internal/syscall/windows.UTF16PtrToString
// utf16_ptr_to_string is like UTF16ToString, but takes *uint16
// as a parameter instead of []uint16.
export function utf16_ptr_to_string(p: &uint16) -> string {
    if p == nil {
        return ""
    }
    let mutable end = p as unsafe::Pointer
    let mutable n = 0
    while *(end as &uint16) != 0 {
        end = ((end as uintptr) + unsafe::sizeof(*p)) as unsafe::Pointer
        n += 1
    }
    return syscall::utf16_to_string(unsafe::slice(p, n))
}

export const ERROR_INVALID_HANDLE: syscall::Errno = 6

export const ERROR_BAD_LENGTH: syscall::Errno = 24

export const ERROR_SHARING_VIOLATION: syscall::Errno = 32

export const ERROR_LOCK_VIOLATION: syscall::Errno = 33

export const ERROR_NOT_SUPPORTED: syscall::Errno = 50

export const ERROR_CALL_NOT_IMPLEMENTED: syscall::Errno = 120

export const ERROR_INVALID_NAME: syscall::Errno = 123

export const ERROR_NEGATIVE_SEEK: syscall::Errno = 131

export const ERROR_LOCK_FAILED: syscall::Errno = 167

export const ERROR_IO_INCOMPLETE: syscall::Errno = 996

export const ERROR_NO_TOKEN: syscall::Errno = 1008

export const ERROR_NO_UNICODE_TRANSLATION: syscall::Errno = 1113

export const ERROR_CANT_ACCESS_FILE: syscall::Errno = 1920

export const GAA_FLAG_INCLUDE_PREFIX = 0x00000010

export const GAA_FLAG_INCLUDE_GATEWAYS = 0x0080

export const IF_TYPE_OTHER = 1

export const IF_TYPE_ETHERNET_CSMACD = 6

export const IF_TYPE_ISO88025_TOKENRING = 9

export const IF_TYPE_PPP = 23

export const IF_TYPE_SOFTWARE_LOOPBACK = 24

export const IF_TYPE_ATM = 37

export const IF_TYPE_IEEE80211 = 71

export const IF_TYPE_TUNNEL = 131

export const IF_TYPE_IEEE1394 = 144

export struct SocketAddress {
    export sockaddr: &syscall::RawSockaddrAny,
    export sockaddr_length: int32,
}

export struct IpAdapterUnicastAddress {
    export length: uint32,
    export flags: uint32,
    export next: &IpAdapterUnicastAddress,
    export address: SocketAddress,
    export prefix_origin: int32,
    export suffix_origin: int32,
    export dad_state: int32,
    export valid_lifetime: uint32,
    export preferred_lifetime: uint32,
    export lease_lifetime: uint32,
    export on_link_prefix_length: uint8,
}

export struct IpAdapterAnycastAddress {
    export length: uint32,
    export flags: uint32,
    export next: &IpAdapterAnycastAddress,
    export address: SocketAddress,
}

export struct IpAdapterMulticastAddress {
    export length: uint32,
    export flags: uint32,
    export next: &IpAdapterMulticastAddress,
    export address: SocketAddress,
}

export struct IpAdapterDnsServerAdapter {
    export length: uint32,
    export reserved: uint32,
    export next: &IpAdapterDnsServerAdapter,
    export address: SocketAddress,
}

export struct IpAdapterPrefix {
    export length: uint32,
    export flags: uint32,
    export next: &IpAdapterPrefix,
    export address: SocketAddress,
    export prefix_length: uint32,
}

export struct IpAdapterWinsServerAddress {
    export length: uint32,
    export reserved: uint32,
    export next: &IpAdapterWinsServerAddress,
    export address: SocketAddress,
}

export struct IpAdapterGatewayAddress {
    export length: uint32,
    export reserved: uint32,
    export next: &IpAdapterGatewayAddress,
    export address: SocketAddress,
}

export struct IpAdapterAddresses {
    export length: uint32,
    export if_index: uint32,
    export next: &IpAdapterAddresses,
    export adapter_name: &byte,
    export first_unicast_address: &IpAdapterUnicastAddress,
    export first_anycast_address: &IpAdapterAnycastAddress,
    export first_multicast_address: &IpAdapterMulticastAddress,
    export first_dns_server_address: &IpAdapterDnsServerAdapter,
    export dns_suffix: &uint16,
    export description: &uint16,
    export friendly_name: &uint16,
    export physical_address: [byte; syscall::MAX_ADAPTER_ADDRESS_LENGTH],
    export physical_address_length: uint32,
    export flags: uint32,
    export mtu: uint32,
    export if_type: uint32,
    export oper_status: uint32,
    export ipv6_if_index: uint32,
    export zone_indices: [uint32; 16],
    export first_prefix: &IpAdapterPrefix,
    export transmit_link_speed: uint64,
    export receive_link_speed: uint64,
    export first_wins_server_address: &IpAdapterWinsServerAddress,
    export first_gateway_address: &IpAdapterGatewayAddress,
}

export struct SecurityAttributes {
    export length: uint16,
    export security_descriptor: uintptr,
    export inherit_handle: boolean,
}

export struct FILE_BASIC_INFO {
    export creation_time: int64,
    export last_access_time: int64,
    export last_write_time: int64,
    export changed_time: int64,
    export file_attributes: uint32,
    _uint32: uint32,
}

export const IF_OPER_STATUS_UP = 1

export const IF_OPER_STATUS_DOWN = 2

export const IF_OPER_STATUS_TESTING = 3

export const IF_OPER_STATUS_UNKNOWN = 4

export const IF_OPER_STATUS_DORMANT = 5

export const IF_OPER_STATUS_NOT_PRESENT = 6

export const IF_OPER_STATUS_LOWER_LAYER_DOWN = 7

// flags for CreateToolhelp32Snapshot
export const TH32_CS_SNAPMODULE = 0x08

export const TH32_CS_SNAPMODULE32 = 0x10

export const MAX_MODULE_NAME32 = 255

export struct ModuleEntry32 {
    export size: uint32,
    export module_id: uint32,
    export process_id: uint32,
    export glblcnt_usage: uint32,
    export proccnt_usage: uint32,
    export mod_base_addr: uintptr,
    export mod_base_size: uint32,
    export module_handle: syscall::Handle,
    export module: [uint16; MAX_MODULE_NAME32 + 1],
    export exe_path: [uint16; syscall::MAX_PATH],
}

export const SIZEOF_MODULE_ENTRY32 = unsafe::sizeof(ModuleEntry32 {})

export const WSA_FLAG_OVERLAPPED = 0x01

export const WSA_FLAG_NO_HANDLE_INHERIT = 0x80

export const WSAEINVAL: syscall::Errno = 10022

export const WSAEMSGSIZE: syscall::Errno = 10040

export const WSAEAFNOSUPPORT: syscall::Errno = 10047

export const MSG_PEEK = 0x2

export const MSG_TRUNC = 0x0100

export const MSG_CTRUNC = 0x0200

const SOCKET_ERROR = (~(0 as uint32)) as uintptr

//go:linkname wsaid_wsasendmsg internal/syscall/windows.WSAID_WSASENDMSG
export let mutable wsaid_wsasendmsg = syscall::GUID {
    data1: 0xa441e712,
    data2: 0x754f,
    data3: 0x43ca,
    data4: ([byte; 8]) { 0x84, 0xa7, 0x0d, 0xee, 0x44, 0xcf, 0x60, 0x6d },
}

//go:linkname wsaid_wsarecvmsg internal/syscall/windows.WSAID_WSARECVMSG
export let mutable wsaid_wsarecvmsg = syscall::GUID {
    data1: 0xf689d7c8,
    data2: 0x6f1f,
    data3: 0x436b,
    data4: ([byte; 8]) { 0x8a, 0x53, 0xe5, 0x4f, 0xe3, 0x51, 0xc3, 0x22 },
}

//go:linkname send_recv_msg_func internal/syscall/windows.sendRecvMsgFunc
let mutable send_recv_msg_func: struct { once: sync::Once, send_addr: uintptr, recv_addr: uintptr, err: Error }

export struct WSAMsg {
    export name: &syscall::RawSockaddrAny,
    export namelen: int32,
    export buffers: &syscall::WSABuf,
    export buffer_count: uint32,
    export control: syscall::WSABuf,
    export flags: uint32,
}

//go:linkname load_wsa_send_recv_msg internal/syscall/windows.loadWSASendRecvMsg
function load_wsa_send_recv_msg() -> Error {
    send_recv_msg_func.once.do(function() {
        let mutable s: syscall::Handle = 0
        (s, send_recv_msg_func.err) = syscall::socket(syscall::AF_INET, syscall::SOCK_DGRAM, syscall::IPPROTO_UDP)
        if send_recv_msg_func.err != nil {
            return
        }
        defer syscall::close_handle(s)
        let mutable n: uint32 = 0
        send_recv_msg_func.err = syscall::wsa_ioctl(s, syscall::SIO_GET_EXTENSION_FUNCTION_POINTER, (&wsaid_wsarecvmsg) as unsafe::Pointer as &byte, unsafe::sizeof(wsaid_wsarecvmsg) as uint32, (&send_recv_msg_func.recv_addr) as unsafe::Pointer as &byte, unsafe::sizeof(send_recv_msg_func.recv_addr) as uint32, &n, nil, 0)
        if send_recv_msg_func.err != nil {
            return
        }
        send_recv_msg_func.err = syscall::wsa_ioctl(s, syscall::SIO_GET_EXTENSION_FUNCTION_POINTER, (&wsaid_wsasendmsg) as unsafe::Pointer as &byte, unsafe::sizeof(wsaid_wsasendmsg) as uint32, (&send_recv_msg_func.send_addr) as unsafe::Pointer as &byte, unsafe::sizeof(send_recv_msg_func.send_addr) as uint32, &n, nil, 0)
    })
    return send_recv_msg_func.err
}

//go:linkname wsa_send_msg internal/syscall/windows.WSASendMsg
export function wsa_send_msg(fd: syscall::Handle, msg: &WSAMsg, flags: uint32, bytes_sent: &uint32, overlapped: &syscall::Overlapped, croutine: &byte) -> Error {
    let mutable err = load_wsa_send_recv_msg()
    if err != nil {
        return err
    }
    let (r1, _, e1) = syscall::syscall6(send_recv_msg_func.send_addr, 6, fd as uintptr, msg as unsafe::Pointer as uintptr, flags as uintptr, bytes_sent as unsafe::Pointer as uintptr, overlapped as unsafe::Pointer as uintptr, croutine as unsafe::Pointer as uintptr)
    if r1 == SOCKET_ERROR {
        if e1 != 0 {
            err = errno_err(e1)
        } else {
            err = syscall::EINVAL
        }
    }
    return err
}

//go:linkname wsa_recv_msg internal/syscall/windows.WSARecvMsg
export function wsa_recv_msg(fd: syscall::Handle, msg: &WSAMsg, bytes_received: &uint32, overlapped: &syscall::Overlapped, croutine: &byte) -> Error {
    let mutable err = load_wsa_send_recv_msg()
    if err != nil {
        return err
    }
    let (r1, _, e1) = syscall::syscall6(send_recv_msg_func.recv_addr, 5, fd as uintptr, msg as unsafe::Pointer as uintptr, bytes_received as unsafe::Pointer as uintptr, overlapped as unsafe::Pointer as uintptr, croutine as unsafe::Pointer as uintptr, 0)
    if r1 == SOCKET_ERROR {
        if e1 != 0 {
            err = errno_err(e1)
        } else {
            err = syscall::EINVAL
        }
    }
    return err
}

export const COMPUTER_NAME_NET_BIOS = 0

export const COMPUTER_NAME_DNS_HOSTNAME = 1

export const COMPUTER_NAME_DNS_DOMAIN = 2

export const COMPUTER_NAME_DNS_FULLY_QUALIFIED = 3

export const COMPUTER_NAME_PHYSICAL_NET_BIOS = 4

export const COMPUTER_NAME_PHYSICAL_DNS_HOSTNAME = 5

export const COMPUTER_NAME_PHYSICAL_DNS_DOMAIN = 6

export const COMPUTER_NAME_PHYSICAL_DNS_FULLY_QUALIFIED = 7

export const COMPUTER_NAME_MAX = 8

export const MOVEFILE_REPLACE_EXISTING = 0x1

export const MOVEFILE_COPY_ALLOWED = 0x2

export const MOVEFILE_DELAY_UNTIL_REBOOT = 0x4

export const MOVEFILE_WRITE_THROUGH = 0x8

export const MOVEFILE_CREATE_HARDLINK = 0x10

export const MOVEFILE_FAIL_IF_NOT_TRACKABLE = 0x20

//go:linkname rename internal/syscall/windows.Rename
export function rename(oldpath: string, newpath: string) -> Error {
    let (from, mutable err) = syscall::utf16_ptr_from_string(oldpath)
    if err != nil {
        return err
    }
    let mutable to: &uint16 = nil
    (to, err) = syscall::utf16_ptr_from_string(newpath)
    if err != nil {
        return err
    }
    return move_file_ex(from, to, MOVEFILE_REPLACE_EXISTING)
}

export const LOCKFILE_FAIL_IMMEDIATELY = 0x00000001

export const LOCKFILE_EXCLUSIVE_LOCK = 0x00000002

export const MB_ERR_INVALID_CHARS = 8

export const STYPE_DISKTREE = 0x00

export const STYPE_TEMPORARY = 0x40000000

export struct SHARE_INFO_2 {
    export netname: &uint16,
    export type: uint32,
    export remark: &uint16,
    export permissions: uint32,
    export max_uses: uint32,
    export current_uses: uint32,
    export path: &uint16,
    export passwd: &uint16,
}

export const FILE_NAME_NORMALIZED = 0x0

export const FILE_NAME_OPENED = 0x8

export const VOLUME_NAME_DOS = 0x0

export const VOLUME_NAME_GUID = 0x1

export const VOLUME_NAME_NONE = 0x4

export const VOLUME_NAME_NT = 0x2

//go:linkname error_loading_get_temp_path2 internal/syscall/windows.ErrorLoadingGetTempPath2
export function error_loading_get_temp_path2() -> Error {
    return proc_get_temp_path2_w.find()
}

export struct FILE_ID_BOTH_DIR_INFO {
    export next_entry_offset: uint32,
    export file_index: uint32,
    export creation_time: syscall::Filetime,
    export last_access_time: syscall::Filetime,
    export last_write_time: syscall::Filetime,
    export change_time: syscall::Filetime,
    export end_of_file: uint64,
    export allocation_size: uint64,
    export file_attributes: uint32,
    export file_name_length: uint32,
    export ea_size: uint32,
    export short_name_length: uint32,
    export short_name: [uint16; 12],
    export file_id: uint64,
    export file_name: [uint16; 1],
}

export struct FILE_FULL_DIR_INFO {
    export next_entry_offset: uint32,
    export file_index: uint32,
    export creation_time: syscall::Filetime,
    export last_access_time: syscall::Filetime,
    export last_write_time: syscall::Filetime,
    export change_time: syscall::Filetime,
    export end_of_file: uint64,
    export allocation_size: uint64,
    export file_attributes: uint32,
    export file_name_length: uint32,
    export ea_size: uint32,
    export file_name: [uint16; 1],
}

export struct RUNTIME_FUNCTION {
    export begin_address: uint32,
    export end_address: uint32,
    export unwind_data: uint32,
}

export struct SERVICE_STATUS {
    export service_type: uint32,
    export current_state: uint32,
    export controls_accepted: uint32,
    export win32_exit_code: uint32,
    export service_specific_exit_code: uint32,
    export check_point: uint32,
    export wait_hint: uint32,
}

export const SERVICE_RUNNING = 4

export const SERVICE_QUERY_STATUS = 4

//go:linkname final_path internal/syscall/windows.FinalPath
export function final_path(h: syscall::Handle, flags: uint32) -> (string, Error) {
    let mutable buf = ([uint16])::with_length(100)
    loop {
        let (n, err) = get_final_path_name_by_handle(h, &buf[0], buf.length() as uint32, flags)
        if err != nil {
            return ("", err)
        }
        if n < buf.length() as uint32 {
            break
        }
        buf = ([uint16])::with_length(n)
    }
    return (syscall::utf16_to_string(buf), nil)
}

// query_performance_counter retrieves the current value of performance counter.
//go:linkname query_performance_counter internal/syscall/windows.QueryPerformanceCounter
export extern function query_performance_counter() -> int64

// query_performance_frequency retrieves the frequency of the performance counter.
// The returned value is represented as counts per second.
//go:linkname query_performance_frequency internal/syscall/windows.QueryPerformanceFrequency
export extern function query_performance_frequency() -> int64

export const PIPE_ACCESS_INBOUND = 0x00000001

export const PIPE_ACCESS_OUTBOUND = 0x00000002

export const PIPE_ACCESS_DUPLEX = 0x00000003

export const PIPE_TYPE_BYTE = 0x00000000

export const PIPE_TYPE_MESSAGE = 0x00000004

export const PIPE_READMODE_BYTE = 0x00000000

export const PIPE_READMODE_MESSAGE = 0x00000002

// NTStatus corresponds with NTSTATUS, error values returned by ntdll.dll and
// other native functions.
export type NTStatus = uint32

export function (s: NTStatus).errno() -> syscall::Errno {
    return rtl_nt_status_to_dos_error_no_teb(s)
}

//go:linkname lang_id internal/syscall/windows.langID
function lang_id(pri: uint16, sub: uint16) -> uint32 {
    return ((sub as uint32) << 10) | (pri as uint32)
}

export function (s: NTStatus).error() -> string {
    return s.errno().error()
}

export const STATUS_OBJECT_NAME_COLLISION: NTStatus = 0xC0000035

export const STATUS_FILE_IS_A_DIRECTORY: NTStatus = 0xC00000BA

export const STATUS_DIRECTORY_NOT_EMPTY: NTStatus = 0xC0000101

export const STATUS_NOT_A_DIRECTORY: NTStatus = 0xC0000103

export const STATUS_CANNOT_DELETE: NTStatus = 0xC0000121

export const STATUS_REPARSE_POINT_ENCOUNTERED: NTStatus = 0xC000050B

export const STATUS_NOT_SUPPORTED: NTStatus = 0xC00000BB

export const STATUS_INVALID_PARAMETER: NTStatus = 0xC000000D

export const STATUS_INVALID_INFO_CLASS: NTStatus = 0xC0000003

export const STATUS_ACCESS_DENIED: NTStatus = 0xC0000022

export const FILE_MODE_INFORMATION_inner = 16

// https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/ntifs/ns-ntifs-_file_mode_information
export struct FILE_MODE_INFORMATION {
    export mode: uint32,
}
