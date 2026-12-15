// Copyright 2017 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// X 0.0.1 — src/internal/poll/fd_windows.x
module poll

import errors
import internal.race
import internal.syscall.windows
import io
import runtime
import sync
import syscall
import unicode.utf16
import unicode.utf8
import unsafe

//x:linkname init_err internal/poll.initErr
let mutable init_err: Error

//x:linkname io_sync internal/poll.ioSync
let mutable io_sync: uint64

//x:linkname ifs_handles_only internal/poll.ifsHandlesOnly
// ifs_handles_only returns true if the system only has IFS handles for TCP sockets.
// See https://support.microsoft.com/kb/2568167 for details.
let ifs_handles_only = sync::once_value(function() -> boolean {
    let mutable protos = ([int32; 2]) { syscall::IPPROTO_TCP, 0 }
    let mutable buf: [syscall::WSAProtocolInfo; 32] = ([syscall::WSAProtocolInfo; 32])::zero()
    let mutable len = unsafe::sizeof(buf) as uint32
    let (n, err) = syscall::wsa_enum_protocols(&protos[0], &buf[0], &len)
    if err != nil {
        return false
    }
    {
        let mutable i: int32 = 0
        while i < n {
            if buf[i].service_flags1 & syscall::XP1_IFS_HANDLES == 0 {
                return false
            }
            i += 1
        }
    }
    return true
})

//x:linkname can_skip_completion_port_on_success internal/poll.canSkipCompletionPortOnSuccess
// can_skip_completion_port_on_success returns true if we use FILE_SKIP_COMPLETION_PORT_ON_SUCCESS for the given handle.
// See https://support.microsoft.com/kb/2568167 for details.
function can_skip_completion_port_on_success(h: syscall::Handle, is_socket: boolean) -> boolean {
    if not is_socket {
        return true
    }
    if ifs_handles_only() {
        return true
    }
    let mutable info = syscall::WSAProtocolInfo {}
    let mutable size = unsafe::sizeof(info) as int32
    if syscall::getsockopt(h, syscall::SOL_SOCKET, windows::SO_PROTOCOL_INFOW, (&info) as unsafe::Pointer as &byte, &size) != nil {
        return false
    }
    return info.service_flags1 & syscall::XP1_IFS_HANDLES != 0
}

//x:linkname init_wsa internal/poll.InitWSA
// init_wsa initiates the use of the Winsock DLL by the current process.
// It is called from the net package at init time to avoid
// loading ws2_32.dll when net is not used.
export let init_wsa = sync::once_func(function() {
    let mutable d = syscall::WSAData {}
    let e = syscall::wsa_startup(0x202 as uint32, &d)
    if e != nil {
        init_err = e
    }
})

// Operation contains superset of data necessary to perform all async IO.
struct Operation {
    o: syscall::Overlapped,
    runtime_ctx: uintptr,
    mode: int32,
}

function (mutable o: &Operation).set_offset(off: int64) {
    o.o.offset_high = (off >> 32) as uint32
    o.o.offset = off as uint32
}

function (fd: &FD).overlapped(mutable o: &Operation) -> &syscall::Overlapped {
    if fd.is_blocking {
        return nil
    }
    return &o.o
}

//x:linkname new_wsa_buf internal/poll.newWsaBuf
function new_wsa_buf(b: [byte]) -> &syscall::WSABuf {
    return &syscall::WSABuf { buf: unsafe::slice_data(b), len: b.length() as uint32 }
}

//x:linkname wsa_bufs_pool internal/poll.wsaBufsPool
let mutable wsa_bufs_pool = sync::Pool { new: function() -> any {
    let mutable buf = ([syscall::WSABuf])::with_capacity(16)
    return &buf
} }

//x:linkname new_wsa_bufs internal/poll.newWSABufs
function new_wsa_bufs(buf: &[[byte]]) -> &[syscall::WSABuf] {
    let mutable bufs_ptr = assert_as<&[syscall::WSABuf]>(wsa_bufs_pool.get())
    *bufs_ptr = (*bufs_ptr)[..<0]
    for b in *buf {
        if b.length() == 0 {
            *bufs_ptr = (*bufs_ptr).appending(syscall::WSABuf {})
            continue
        }
        while b.length() > MAX_RW {
            *bufs_ptr = (*bufs_ptr).appending(syscall::WSABuf { len: MAX_RW, buf: &b[0] })
            b = b[MAX_RW..]
        }
        if b.length() > 0 {
            *bufs_ptr = (*bufs_ptr).appending(syscall::WSABuf { len: b.length() as uint32, buf: &b[0] })
        }
    }
    return bufs_ptr
}

//x:linkname free_wsa_bufs internal/poll.freeWSABufs
function free_wsa_bufs(mutable bufs_ptr: &[syscall::WSABuf]) {
    let mutable bufs = *bufs_ptr
    for i in 0..<bufs.length() {
        bufs[i].buf = nil
    }
    if (*bufs_ptr).capacity() > 128 {
        *bufs_ptr = nil
    }
    wsa_bufs_pool.put(bufs_ptr)
}

//x:linkname wsa_msg_pool internal/poll.wsaMsgPool
// wsa_msg_pool is a pool of WSAMsg structures that can only hold a single WSABuf.
let mutable wsa_msg_pool = sync::Pool { new: function() -> any {
    return &windows::WSAMsg { buffers: &syscall::WSABuf {}, buffer_count: 1 }
} }

//x:linkname new_wsa_msg internal/poll.newWSAMsg
// new_wsa_msg creates a new WSAMsg with the provided parameters.
// Use `free_wsa_msg` to free it.
function new_wsa_msg(p: [byte], oob: [byte], flags: integer, mutable rsa: &WsaRsa) -> &windows::WSAMsg {
    let mutable msg = assert_as<&windows::WSAMsg>(wsa_msg_pool.get())
    msg.buffers.len = p.length() as uint32
    msg.buffers.buf = unsafe::slice_data(p)
    if oob.length() > 0 {
        msg.control = syscall::WSABuf { len: oob.length() as uint32, buf: unsafe::slice_data(oob) }
    }
    msg.flags = flags as uint32
    if rsa != nil {
        msg.name = &rsa.name
        msg.namelen = rsa.namelen
    }
    return msg
}

//x:linkname free_wsa_msg internal/poll.freeWSAMsg
function free_wsa_msg(mutable msg: &windows::WSAMsg) {
    msg.name = nil
    msg.namelen = 0
    msg.buffers.len = 0
    msg.buffers.buf = nil
    msg.control.len = 0
    msg.control.buf = nil
    wsa_msg_pool.put(msg)
}

// WsaRsa bundles a `syscall::RawSockaddrAny` with its length for efficient caching.
// When used by WSARecvFrom, wsaRsa must be on the heap. See
// https://learn.microsoft.com/en-us/windows/win32/api/winsock2/nf-winsock2-wsarecvfrom.
struct WsaRsa {
    name: syscall::RawSockaddrAny,
    namelen: int32,
}

//x:linkname wsa_rsa_pool internal/poll.wsaRsaPool
let mutable wsa_rsa_pool = sync::Pool { new: function() -> any {
    return &WsaRsa {}
} }

//x:linkname new_wsa_rsa internal/poll.newWSARsa
function new_wsa_rsa() -> &WsaRsa {
    let mutable rsa = assert_as<&WsaRsa>(wsa_rsa_pool.get())
    rsa.name = syscall::RawSockaddrAny {}
    rsa.namelen = unsafe::sizeof(syscall::RawSockaddrAny {}) as int32
    return rsa
}

//x:linkname operation_pool internal/poll.operationPool
let mutable operation_pool = sync::Pool { new: function() -> any {
    return &Operation {}
} }

// FD.wait_io waits for the IO operation to complete,
// handling cancellation if necessary.
function (mutable fd: &FD).wait_io(mutable o: &Operation) -> Error {
    if o.o.h_event != 0 {
        let (_, err) = syscall::wait_for_single_object(o.o.h_event, syscall::INFINITE)
        return err
    }
    let err = fd.pd.wait(o.mode as integer, fd.is_file)
    when err is {
        nil => {
        }
        err_net_closing | err_file_closing | err_deadline_exceeded => {
            {
                let err = syscall::cancel_io_ex(fd.sysfd, &o.o)
                if err != nil and err != syscall::ERROR_NOT_FOUND {
                    panic(err)
                }
            }
            fd.pd.wait_canceled(o.mode as integer)
        }
        _ => {
            panic("unexpected runtime.netpoll error: " + err.error())
        }
    }
    return err
}

// FD.exec_io executes a single IO operation o.
// It supports both synchronous and asynchronous IO.
// pinPtrs is a list of pointers that will be pinned to a fixed location in memory
// during the lifetime of the operation.
function (mutable fd: &FD).exec_io(mode: integer, submit: (&Operation) -> (uint32, Error), pin_ptrs: [any]...) -> (integer, Error) {
    let mutable err = fd.pd.prepare(mode, fd.is_file)
    if err != nil {
        return (0, err)
    }
    let mutable o = assert_as<&Operation>(operation_pool.get())
    defer operation_pool.put(o)
    *o = Operation { runtime_ctx: fd.pd.runtime_ctx, mode: mode as int32 }
    o.set_offset(fd.offset)
    if not fd.is_blocking {
        let mutable pinner: &runtime::Pinner = nil
        if mode == 'r' {
            pinner = &fd.read_pinner
        } else {
            pinner = &fd.write_pinner
        }
        defer pinner.unpin()
        pinner.pin(o)
        for ptr in pin_ptrs {
            pinner.pin(ptr)
        }
        if not fd.associated {
            let (h, err) = windows::create_event(nil, 0, 0, nil)
            if err != nil {
                panic(err)
            }
            o.o.h_event = h | 1
            defer syscall::close_handle(h)
        }
    }
    let (mutable qty, _re_0_1) = submit(o)
    err = _re_0_1
    let mutable wait_err: Error = nil
    if not fd.is_blocking and (err == syscall::ERROR_IO_PENDING or (err == nil and fd.wait_on_success)) {
        wait_err = fd.wait_io(o)
        if fd.is_file {
            err = windows::get_overlapped_result(fd.sysfd, &o.o, &qty, false)
        } else {
            let mutable flags: uint32 = 0
            err = windows::wsa_get_overlapped_result(fd.sysfd, &o.o, &qty, false, &flags)
        }
    }
    when err is {
        syscall::ERROR_OPERATION_ABORTED => {
            if wait_err != nil {
                err = wait_err
            } else if fd.kind == KIND_PIPE and fd.closing() {
                err = err_closing(fd.is_file)
            }
        }
        windows::ERROR_IO_INCOMPLETE => {
            if wait_err != nil {
                err = wait_err
            }
        }
    }
    return (qty as integer, err)
}

// FD is a file descriptor. The net and os packages embed this type in
// a larger type representing a network connection or OS file.
export struct FD {
    fdmu: FdMutex,
    export sysfd: syscall::Handle,
    pd: PollDesc,
    offset: int64,
    lastbits: [byte],
    readuint16: [uint16],
    readbyte: [byte],
    readbyte_offset: integer,
    csema: uint32,
    wait_on_success: boolean,
    export is_stream: boolean,
    export zero_read_is_eof: boolean,
    export keep_file_completion_modes: boolean,
    is_file: boolean,
    kind: FileKind,
    is_blocking: boolean,
    associated: boolean,
    read_pinner: runtime::Pinner,
    write_pinner: runtime::Pinner,
}

// FD.set_offset sets the offset fields of the overlapped object
// to the given offset. The fd read/write lock must be held.
// Overlapped IO operations don't update the offset fields
// of the overlapped object nor the file pointer automatically,
// so we do that manually here.
// Note that this is a best effort that only works if the file
// pointer is completely owned by this operation. We could
// call seek to allow other processes or other operations on the
// same file to see the updated offset. That would be inefficient
// and won't work for concurrent operations anyway. If concurrent
// operations are needed, then the caller should serialize them
// using an external mechanism.
function (mutable fd: &FD).set_offset(off: int64) {
    fd.offset = off
}

// FD.add_offset adds the given offset to the current offset.
function (mutable fd: &FD).add_offset(off: integer) {
    fd.offset += off as int64
}

// FileKind describes the kind of file.
type FileKind = byte

const KIND_NET: FileKind = 0

const KIND_FILE: FileKind = 1

const KIND_CONSOLE: FileKind = 2

const KIND_PIPE: FileKind = 3

// FD.init initializes the FD. The Sysfd field should already be set.
// This can be called multiple times on a single FD.
// The net argument is a network name from the net package (e.g., "tcp"),
// or "file" or "console" or "dir".
// Set pollable to true if fd should be managed by runtime netpoll.
// Pollable must be set to true for overlapped fds.
export function (mutable fd: &FD).init(net: string, pollable: boolean) -> Error {
    if init_err != nil {
        return init_err
    }
    when net is {
        "file" => {
            fd.kind = KIND_FILE
        }
        "console" => {
            fd.kind = KIND_CONSOLE
        }
        "pipe" => {
            fd.kind = KIND_PIPE
        }
        _ => {
            fd.kind = KIND_NET
        }
    }
    fd.is_file = fd.kind != KIND_NET
    fd.is_blocking = not pollable
    if not pollable {
        return nil
    }
    fd.wait_on_success = true
    if fd.keep_file_completion_modes {
        let mutable info = windows::FILE_IO_COMPLETION_NOTIFICATION_INFORMATION {}
        {
            let err = windows::nt_query_information_file(fd.sysfd, &windows::IO_STATUS_BLOCK {}, (&info) as unsafe::Pointer, unsafe::sizeof(info) as uint32, windows::FILE_IO_COMPLETION_NOTIFICATION_INFORMATION_inner)
            if err != nil {
                fd.wait_on_success = false
                return nil
            }
        }
        fd.wait_on_success = info.flags & syscall::FILE_SKIP_COMPLETION_PORT_ON_SUCCESS == 0
    }
    let err = fd.pd.init(fd)
    if err != nil {
        return err
    }
    fd.associated = true
    if not fd.keep_file_completion_modes {
        let mutable modes = syscall::FILE_SKIP_SET_EVENT_ON_HANDLE as uint8
        if can_skip_completion_port_on_success(fd.sysfd, fd.kind == KIND_NET) {
            modes |= syscall::FILE_SKIP_COMPLETION_PORT_ON_SUCCESS
        }
        if syscall::set_file_completion_notification_modes(fd.sysfd, modes) == nil {
            if modes & syscall::FILE_SKIP_COMPLETION_PORT_ON_SUCCESS != 0 {
                fd.wait_on_success = false
            }
        }
    }
    return nil
}

// FD.disassociate_iocp disassociates the file handle from the IOCP.
// The disassociate operation will not succeed if there is any
// in-progress I/O operation on the file handle.
export function (mutable fd: &FD).disassociate_iocp() -> Error {
    {
        let (ok, mutable err) = fd.try_read_write_lock()
        if err != nil or not ok {
            if err == nil {
                err = errors::new("can't disassociate the handle while there is in-progress I/O")
            }
            return err
        }
    }
    defer fd.read_write_unlock()
    if not fd.associated {
        return nil
    }
    let mutable info = windows::FILE_COMPLETION_INFORMATION {}
    {
        let err = windows::nt_set_information_file(fd.sysfd, &windows::IO_STATUS_BLOCK {}, (&info) as unsafe::Pointer, unsafe::sizeof(info) as uint32, windows::FILE_REPLACE_COMPLETION_INFORMATION)
        if err != nil {
            return err
        }
    }
    fd.associated = false
    return nil
}

function (mutable fd: &FD).destroy() -> Error {
    if fd.sysfd == syscall::INVALID_HANDLE {
        return syscall::EINVAL
    }
    fd.pd.close()
    let mutable err: Error = nil
    when fd.kind is {
        KIND_NET => {
            err = close_func(fd.sysfd)
        }
        _ => {
            err = syscall::close_handle(fd.sysfd)
        }
    }
    fd.sysfd = syscall::INVALID_HANDLE
    runtime_semrelease(&fd.csema)
    return err
}

// FD.close closes the FD. The underlying file descriptor is closed by
// the destroy method when there are no remaining references.
export function (mutable fd: &FD).close() -> Error {
    if not fd.fdmu.incref_and_close() {
        return err_closing(fd.is_file)
    }
    if fd.kind == KIND_PIPE {
        syscall::cancel_io_ex(fd.sysfd, nil)
    }
    fd.pd.evict()
    let err = fd.decref()
    runtime_semacquire(&fd.csema)
    return err
}

// Windows ReadFile and WSARecv use DWORD (uint32) parameter to pass buffer length.
// This prevents us reading blocks larger than 4GB.
// See golang.org/issue/26923.
const MAX_RW = 1 << 30

//x:linkname pin_ptrs_from_buf internal/poll.pinPtrsFromBuf
function pin_ptrs_from_buf(buf: [byte]) -> [any] {
    if buf.length() == 0 {
        return nil
    }
    return [unsafe::slice_data(buf)]
}

// FD.read implements io.Reader.
export function (mutable fd: &FD).read(mutable buf: [byte]) -> (integer, Error) {
    if fd.kind == KIND_FILE {
        {
            let err = fd.read_write_lock()
            if err != nil {
                return (0, err)
            }
        }
        defer fd.read_write_unlock()
    } else {
        {
            let err = fd.read_lock()
            if err != nil {
                return (0, err)
            }
        }
        defer fd.read_unlock()
    }
    if buf.length() > MAX_RW {
        buf = buf[..<MAX_RW]
    }
    let mutable n: integer = 0
    let mutable err: Error = nil
    when fd.kind is {
        KIND_CONSOLE => {
            (n, err) = fd.read_console(buf)
        }
        KIND_FILE | KIND_PIPE => {
            (n, err) = fd.exec_io('r', function(o: &Operation) -> (uint32, Error) {
                let mutable qty: uint32 = 0
                let mutable err: Error = nil
                err = syscall::read_file(fd.sysfd, buf, &qty, fd.overlapped(o))
                return (qty, err)
            }, pin_ptrs_from_buf(buf)...)
            fd.add_offset(n)
            when err is {
                syscall::ERROR_HANDLE_EOF => {
                    err = io::eof
                }
                syscall::ERROR_BROKEN_PIPE => {
                    if fd.kind == KIND_PIPE {
                        err = io::eof
                    }
                }
            }
        }
        KIND_NET => {
            (n, err) = fd.exec_io('r', function(mutable o: &Operation) -> (uint32, Error) {
                let mutable qty: uint32 = 0
                let mutable err: Error = nil
                let mutable flags: uint32 = 0
                err = syscall::wsa_recv(fd.sysfd, new_wsa_buf(buf), 1, &qty, &flags, &o.o, nil)
                return (qty, err)
            }, pin_ptrs_from_buf(buf)...)
            if race::ENABLED {
                race::acquire((&io_sync) as unsafe::Pointer)
            }
        }
    }
    if buf.length() != 0 {
        err = fd.eof_error_inner(n, err)
    }
    return (n, err)
}

//x:linkname read_console internal/poll.ReadConsole
export let read_console = syscall::read_console

// FD.read_console reads utf16 characters from console File,
// encodes them into utf8 and stores them in buffer b.
// It returns the number of utf8 bytes read and an error, if any.
function (mutable fd: &FD).read_console(mutable b: [byte]) -> (integer, Error) {
    if b.length() == 0 {
        return (0, nil)
    }
    if fd.readuint16 == nil {
        fd.readuint16 = ([uint16])::with_capacity(10000)
        fd.readbyte = ([byte])::with_capacity(4 * fd.readuint16.capacity())
    }
    while fd.readbyte_offset >= fd.readbyte.length() {
        let mutable n = fd.readuint16.capacity() - fd.readuint16.length()
        if n > b.length() {
            n = b.length()
        }
        let mutable nw: uint32 = 0
        let err = read_console(fd.sysfd, &fd.readuint16[..<fd.readuint16.length() + 1][fd.readuint16.length()], n as uint32, &nw, nil)
        if err != nil {
            return (0, err)
        }
        let uint16s = fd.readuint16[..<fd.readuint16.length() + (nw as integer)]
        fd.readuint16 = fd.readuint16[..<0]
        let mutable buf = fd.readbyte[..<0]
        {
            let mutable i = 0
            while i < uint16s.length() {
                let mutable r = uint16s[i] as character
                if utf16::is_surrogate(r) {
                    if i + 1 == uint16s.length() {
                        if nw > 0 {
                            fd.readuint16 = fd.readuint16[..<1]
                            fd.readuint16[0] = r as uint16
                            break
                        }
                        r = utf8::RUNE_ERROR
                    } else {
                        r = utf16::decode_rune(r, uint16s[i + 1] as character)
                        if r != utf8::RUNE_ERROR {
                            i += 1
                        }
                    }
                }
                buf = utf8::append_rune(buf, r)
                i += 1
            }
        }
        fd.readbyte = buf
        fd.readbyte_offset = 0
        if nw == 0 {
            break
        }
    }
    let src = fd.readbyte[fd.readbyte_offset..]
    let mutable i: integer = 0
    {
        i = 0
        while i < src.length() and i < b.length() {
            let x = src[i]
            if x == 0x1A {
                if i == 0 {
                    fd.readbyte_offset += 1
                }
                break
            }
            b[i] = x
            i += 1
        }
    }
    fd.readbyte_offset += i
    return (i, nil)
}

// FD.pread emulates the Unix pread system call.
export function (mutable fd: &FD).pread(mutable buf: [byte], off: int64) -> (integer, Error) {
    if fd.kind == KIND_PIPE {
        return (0, syscall::ESPIPE)
    }
    {
        let err = fd.read_write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.read_write_unlock()
    if buf.length() > MAX_RW {
        buf = buf[..<MAX_RW]
    }
    let (n, mutable err) = fd.exec_io('r', function(mutable o: &Operation) -> (uint32, Error) {
        let mutable qty: uint32 = 0
        let mutable err: Error = nil
        if fd.is_blocking {
            let (curoffset, err) = syscall::seek(fd.sysfd, 0, io::SEEK_CURRENT)
            if err != nil {
                return (0, err)
            }
            defer syscall::seek(fd.sysfd, curoffset, io::SEEK_START)
        }
        o.set_offset(off)
        err = syscall::read_file(fd.sysfd, buf, &qty, &o.o)
        return (qty, err)
    }, pin_ptrs_from_buf(buf)...)
    if err == syscall::ERROR_HANDLE_EOF {
        err = io::eof
    }
    if buf.length() != 0 {
        err = fd.eof_error_inner(n, err)
    }
    return (n, err)
}

// FD.read_from wraps the recvfrom network call.
export function (mutable fd: &FD).read_from(mutable buf: [byte]) -> (integer, syscall::Sockaddr, Error) {
    if buf.length() == 0 {
        return (0, nil, nil)
    }
    if buf.length() > MAX_RW {
        buf = buf[..<MAX_RW]
    }
    {
        let err = fd.read_lock()
        if err != nil {
            return (0, nil, err)
        }
    }
    defer fd.read_unlock()
    let mutable rsa = new_wsa_rsa()
    defer wsa_rsa_pool.put(rsa)
    let (n, mutable err) = fd.exec_io('r', function(mutable o: &Operation) -> (uint32, Error) {
        let mutable qty: uint32 = 0
        let mutable err: Error = nil
        let mutable flags: uint32 = 0
        err = syscall::wsa_recv_from(fd.sysfd, new_wsa_buf(buf), 1, &qty, &flags, &rsa.name, &rsa.namelen, &o.o, nil)
        return (qty, err)
    }, unsafe::slice_data(buf), rsa)
    err = fd.eof_error_inner(n, err)
    if err != nil {
        return (n, nil, err)
    }
    let (sa, _) = rsa.name.sockaddr()
    return (n, sa, nil)
}

// FD.read_from_inet4 wraps the recvfrom network call for IPv4.
export function (mutable fd: &FD).read_from_inet4(mutable buf: [byte], sa4: &syscall::SockaddrInet4) -> (integer, Error) {
    if buf.length() == 0 {
        return (0, nil)
    }
    if buf.length() > MAX_RW {
        buf = buf[..<MAX_RW]
    }
    {
        let err = fd.read_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.read_unlock()
    let mutable rsa = new_wsa_rsa()
    defer wsa_rsa_pool.put(rsa)
    let (n, mutable err) = fd.exec_io('r', function(mutable o: &Operation) -> (uint32, Error) {
        let mutable qty: uint32 = 0
        let mutable err: Error = nil
        let mutable flags: uint32 = 0
        err = syscall::wsa_recv_from(fd.sysfd, new_wsa_buf(buf), 1, &qty, &flags, &rsa.name, &rsa.namelen, &o.o, nil)
        return (qty, err)
    }, unsafe::slice_data(buf), rsa)
    err = fd.eof_error_inner(n, err)
    if err != nil {
        return (n, err)
    }
    raw_to_sockaddr_inet4(&rsa.name, sa4)
    return (n, err)
}

// FD.read_from_inet6 wraps the recvfrom network call for IPv6.
export function (mutable fd: &FD).read_from_inet6(mutable buf: [byte], sa6: &syscall::SockaddrInet6) -> (integer, Error) {
    if buf.length() == 0 {
        return (0, nil)
    }
    if buf.length() > MAX_RW {
        buf = buf[..<MAX_RW]
    }
    {
        let err = fd.read_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.read_unlock()
    let mutable rsa = new_wsa_rsa()
    defer wsa_rsa_pool.put(rsa)
    let (n, mutable err) = fd.exec_io('r', function(mutable o: &Operation) -> (uint32, Error) {
        let mutable qty: uint32 = 0
        let mutable err: Error = nil
        let mutable flags: uint32 = 0
        err = syscall::wsa_recv_from(fd.sysfd, new_wsa_buf(buf), 1, &qty, &flags, &rsa.name, &rsa.namelen, &o.o, nil)
        return (qty, err)
    }, unsafe::slice_data(buf), rsa)
    err = fd.eof_error_inner(n, err)
    if err != nil {
        return (n, err)
    }
    raw_to_sockaddr_inet6(&rsa.name, sa6)
    return (n, err)
}

// FD.write implements io.Writer.
export function (mutable fd: &FD).write(buf: [byte]) -> (integer, Error) {
    if fd.kind == KIND_FILE {
        {
            let err = fd.read_write_lock()
            if err != nil {
                return (0, err)
            }
        }
        defer fd.read_write_unlock()
    } else {
        {
            let err = fd.write_lock()
            if err != nil {
                return (0, err)
            }
        }
        defer fd.write_unlock()
    }
    let mutable ntotal: integer = 0
    loop {
        let mutable max = buf.length()
        if max - ntotal > MAX_RW {
            max = ntotal + MAX_RW
        }
        let b = buf[ntotal..<max]
        let mutable n: integer = 0
        let mutable err: Error = nil
        when fd.kind is {
            KIND_CONSOLE => {
                (n, err) = fd.write_console(b)
            }
            KIND_PIPE | KIND_FILE => {
                (n, err) = fd.exec_io('w', function(o: &Operation) -> (uint32, Error) {
                    let mutable qty: uint32 = 0
                    let mutable err: Error = nil
                    err = syscall::write_file(fd.sysfd, b, &qty, fd.overlapped(o))
                    return (qty, err)
                }, pin_ptrs_from_buf(b)...)
                fd.add_offset(n)
            }
            KIND_NET => {
                if race::ENABLED {
                    race::release_merge((&io_sync) as unsafe::Pointer)
                }
                (n, err) = fd.exec_io('w', function(mutable o: &Operation) -> (uint32, Error) {
                    let mutable qty: uint32 = 0
                    let mutable err: Error = nil
                    err = syscall::wsa_send(fd.sysfd, new_wsa_buf(b), 1, &qty, 0, &o.o, nil)
                    return (qty, err)
                }, pin_ptrs_from_buf(b)...)
            }
        }
        ntotal += n
        if ntotal == buf.length() or err != nil {
            return (ntotal, err)
        }
        if n == 0 {
            return (ntotal, io::err_unexpected_eof)
        }
    }
}

// FD.write_console writes b.length() bytes to the console File.
// It returns the number of bytes written and an error, if any.
function (mutable fd: &FD).write_console(mutable b: [byte]) -> (integer, Error) {
    let n = b.length()
    let mutable runes = ([character])::with_capacity(256)
    if fd.lastbits.length() > 0 {
        b = fd.lastbits.extend(b)
        fd.lastbits = nil
    }
    while b.length() >= utf8::UTF_MAX or utf8::full_rune(b) {
        let (r, l) = utf8::decode_rune(b)
        runes = runes.appending(r)
        b = b[l..]
    }
    if b.length() > 0 {
        fd.lastbits = ([byte])::with_length(b.length())
        fd.lastbits.copy_from(b)
    }
    // syscall.WriteConsole seems to fail, if given large buffer.
    // So limit the buffer to 16000 characters. This number was
    // discovered by experimenting with syscall.WriteConsole.
    const MAX_WRITE = 16000
    while runes.length() > 0 {
        let mutable m = runes.length()
        if m > MAX_WRITE {
            m = MAX_WRITE
        }
        let chunk = runes[..<m]
        runes = runes[m..]
        let mutable uint16s = utf16::encode(chunk)
        while uint16s.length() > 0 {
            let mutable written: uint32 = 0
            let err = syscall::write_console(fd.sysfd, &uint16s[0], uint16s.length() as uint32, &written, nil)
            if err != nil {
                return (0, err)
            }
            uint16s = uint16s[written..]
        }
    }
    return (n, nil)
}

// FD.pwrite emulates the Unix pwrite system call.
export function (mutable fd: &FD).pwrite(buf: [byte], off: int64) -> (integer, Error) {
    if fd.kind == KIND_PIPE {
        return (0, syscall::ESPIPE)
    }
    {
        let err = fd.read_write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.read_write_unlock()
    let mutable ntotal: integer = 0
    loop {
        let mutable max = buf.length()
        if max - ntotal > MAX_RW {
            max = ntotal + MAX_RW
        }
        let b = buf[ntotal..<max]
        let (n, err) = fd.exec_io('w', function(mutable o: &Operation) -> (uint32, Error) {
            let mutable qty: uint32 = 0
            let mutable err: Error = nil
            if fd.is_blocking {
                let (curoffset, err) = syscall::seek(fd.sysfd, 0, io::SEEK_CURRENT)
                if err != nil {
                    return (0, err)
                }
                defer syscall::seek(fd.sysfd, curoffset, io::SEEK_START)
            }
            o.set_offset(off + (ntotal as int64))
            err = syscall::write_file(fd.sysfd, b, &qty, &o.o)
            return (qty, err)
        }, pin_ptrs_from_buf(b)...)
        if n > 0 {
            ntotal += n
        }
        if ntotal == buf.length() or err != nil {
            return (ntotal, err)
        }
        if n == 0 {
            return (ntotal, io::err_unexpected_eof)
        }
    }
}

// FD.writev emulates the Unix writev system call.
export function (mutable fd: &FD).writev(buf: &[[byte]]) -> (int64, Error) {
    if (*buf).length() == 0 {
        return (0, nil)
    }
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.write_unlock()
    if race::ENABLED {
        race::release_merge((&io_sync) as unsafe::Pointer)
    }
    let mutable bufs = new_wsa_bufs(buf)
    defer free_wsa_bufs(bufs)
    let (n, err) = fd.exec_io('w', function(mutable o: &Operation) -> (uint32, Error) {
        let mutable qty: uint32 = 0
        let mutable err: Error = nil
        err = syscall::wsa_send(fd.sysfd, &(*bufs)[0], (*bufs).length() as uint32, &qty, 0, &o.o, nil)
        return (qty, err)
    })
    test_hook_did_writev(n)
    consume_inner(buf, n as int64)
    return (n as int64, err)
}

// FD.write_to wraps the sendto network call.
export function (mutable fd: &FD).write_to(mutable buf: [byte], sa: syscall::Sockaddr) -> (integer, Error) {
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.write_unlock()
    if buf.length() == 0 {
        let (n, err) = fd.exec_io('w', function(mutable o: &Operation) -> (uint32, Error) {
            let mutable qty: uint32 = 0
            let mutable err: Error = nil
            err = syscall::wsa_sendto(fd.sysfd, &syscall::WSABuf {}, 1, &qty, 0, sa, &o.o, nil)
            return (qty, err)
        })
        return (n, err)
    }
    let mutable ntotal = 0
    while buf.length() > 0 {
        let mutable b = buf
        if b.length() > MAX_RW {
            b = b[..<MAX_RW]
        }
        let (n, err) = fd.exec_io('w', function(mutable o: &Operation) -> (uint32, Error) {
            let mutable qty: uint32 = 0
            let mutable err: Error = nil
            err = syscall::wsa_sendto(fd.sysfd, new_wsa_buf(b), 1, &qty, 0, sa, &o.o, nil)
            return (qty, err)
        }, unsafe::slice_data(b))
        ntotal += n as integer
        if err != nil {
            return (ntotal, err)
        }
        buf = buf[n..]
    }
    return (ntotal, nil)
}

// FD.write_to_inet4 is WriteTo, specialized for syscall.SockaddrInet4.
export function (mutable fd: &FD).write_to_inet4(mutable buf: [byte], sa4: &syscall::SockaddrInet4) -> (integer, Error) {
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.write_unlock()
    if buf.length() == 0 {
        let (n, err) = fd.exec_io('w', function(mutable o: &Operation) -> (uint32, Error) {
            let mutable qty: uint32 = 0
            let mutable err: Error = nil
            err = windows::wsa_sendto_inet4(fd.sysfd, &syscall::WSABuf {}, 1, &qty, 0, sa4, &o.o, nil)
            return (qty, err)
        })
        return (n, err)
    }
    let mutable ntotal = 0
    while buf.length() > 0 {
        let mutable b = buf
        if b.length() > MAX_RW {
            b = b[..<MAX_RW]
        }
        let (n, err) = fd.exec_io('w', function(mutable o: &Operation) -> (uint32, Error) {
            let mutable qty: uint32 = 0
            let mutable err: Error = nil
            err = windows::wsa_sendto_inet4(fd.sysfd, new_wsa_buf(b), 1, &qty, 0, sa4, &o.o, nil)
            return (qty, err)
        }, unsafe::slice_data(b))
        ntotal += n as integer
        if err != nil {
            return (ntotal, err)
        }
        buf = buf[n..]
    }
    return (ntotal, nil)
}

// FD.write_to_inet6 is WriteTo, specialized for syscall.SockaddrInet6.
export function (mutable fd: &FD).write_to_inet6(mutable buf: [byte], sa6: &syscall::SockaddrInet6) -> (integer, Error) {
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.write_unlock()
    if buf.length() == 0 {
        let (n, err) = fd.exec_io('w', function(mutable o: &Operation) -> (uint32, Error) {
            let mutable qty: uint32 = 0
            let mutable err: Error = nil
            err = windows::wsa_sendto_inet6(fd.sysfd, &syscall::WSABuf {}, 1, &qty, 0, sa6, &o.o, nil)
            return (qty, err)
        })
        return (n, err)
    }
    let mutable ntotal = 0
    while buf.length() > 0 {
        let mutable b = buf
        if b.length() > MAX_RW {
            b = b[..<MAX_RW]
        }
        let (n, err) = fd.exec_io('w', function(mutable o: &Operation) -> (uint32, Error) {
            let mutable qty: uint32 = 0
            let mutable err: Error = nil
            err = windows::wsa_sendto_inet6(fd.sysfd, new_wsa_buf(b), 1, &qty, 0, sa6, &o.o, nil)
            return (qty, err)
        }, unsafe::slice_data(b))
        ntotal += n as integer
        if err != nil {
            return (ntotal, err)
        }
        buf = buf[n..]
    }
    return (ntotal, nil)
}

// Call ConnectEx. This doesn't need any locking, since it is only
// called when the descriptor is first created. This is here rather
// than in the net package so that it can use fd.wop.
export function (mutable fd: &FD).connect_ex(ra: syscall::Sockaddr) -> Error {
    let (_, err) = fd.exec_io('w', function(mutable o: &Operation) -> (uint32, Error) {
        return (0, connect_ex_func(fd.sysfd, ra, nil, 0, nil, &o.o))
    })
    return err
}

function (mutable fd: &FD).accept_one(s: syscall::Handle, mutable rawsa: [syscall::RawSockaddrAny]) -> (string, Error) {
    let rsan = unsafe::sizeof(rawsa[0]) as uint32
    let (_, mutable err) = fd.exec_io('r', function(mutable o: &Operation) -> (uint32, Error) {
        let mutable qty: uint32 = 0
        let mutable err: Error = nil
        err = accept_func(fd.sysfd, s, (&rawsa[0]) as unsafe::Pointer as &byte, 0, rsan, rsan, &qty, &o.o)
        return (qty, err)
    })
    if err != nil {
        close_func(s)
        return ("acceptex", err)
    }
    err = syscall::setsockopt(s, syscall::SOL_SOCKET, syscall::SO_UPDATE_ACCEPT_CONTEXT, (&fd.sysfd) as unsafe::Pointer as &byte, unsafe::sizeof(fd.sysfd) as int32)
    if err != nil {
        close_func(s)
        return ("setsockopt", err)
    }
    return ("", nil)
}

// FD.accept handles accepting a socket. The sysSocket parameter is used
// to allocate the net socket.
export function (mutable fd: &FD).accept(sys_socket: () -> (syscall::Handle, Error)) -> (syscall::Handle, [syscall::RawSockaddrAny], uint32, string, Error) {
    {
        let err = fd.read_lock()
        if err != nil {
            return (syscall::INVALID_HANDLE, nil, 0, "", err)
        }
    }
    defer fd.read_unlock()
    let rawsa: [syscall::RawSockaddrAny; 2] = ([syscall::RawSockaddrAny; 2])::zero()
    loop {
        let (s, mutable err) = sys_socket()
        if err != nil {
            return (syscall::INVALID_HANDLE, nil, 0, "", err)
        }
        let (errcall, _re_1_1) = fd.accept_one(s, rawsa[..])
        err = _re_1_1
        if err == nil {
            return (s, rawsa[..], unsafe::sizeof(rawsa[0]) as uint32, "", nil)
        }
        let (errno, ok) = try_as<syscall::Errno>(err)
        if not ok {
            return (syscall::INVALID_HANDLE, nil, 0, errcall, err)
        }
        when errno is {
            syscall::ERROR_NETNAME_DELETED | syscall::WSAECONNRESET => {
            }
            _ => {
                return (syscall::INVALID_HANDLE, nil, 0, errcall, err)
            }
        }
    }
}

// FD.seek wraps syscall.Seek.
export function (mutable fd: &FD).seek(offset: int64, whence: integer) -> (int64, Error) {
    if fd.kind == KIND_PIPE {
        return (0, syscall::ESPIPE)
    }
    {
        let err = fd.read_write_lock()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.read_write_unlock()
    if not fd.is_blocking {
        let mutable new_offset: int64 = 0
        when whence is {
            io::SEEK_START => {
                new_offset = offset
            }
            io::SEEK_CURRENT => {
                new_offset = fd.offset + offset
            }
            io::SEEK_END => {
                let mutable size: int64 = 0
                {
                    let err = windows::get_file_size_ex(fd.sysfd, &size)
                    if err != nil {
                        return (0, err)
                    }
                }
                new_offset = size + offset
            }
            _ => {
                return (0, windows::ERROR_INVALID_PARAMETER)
            }
        }
        if new_offset < 0 {
            return (0, windows::ERROR_NEGATIVE_SEEK)
        }
        fd.set_offset(new_offset)
        return (new_offset, nil)
    }
    let (n, err) = syscall::seek(fd.sysfd, offset, whence)
    fd.set_offset(n)
    return (n, err)
}

// FD.fchmod updates syscall.ByHandleFileInformation.Fileattributes when needed.
export function (mutable fd: &FD).fchmod(mode: uint32) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    let mutable d = syscall::ByHandleFileInformation {}
    {
        let err = syscall::get_file_information_by_handle(fd.sysfd, &d)
        if err != nil {
            return err
        }
    }
    let mutable attrs = d.file_attributes
    if mode & syscall::S_IWRITE != 0 {
        attrs &= ~(syscall::FILE_ATTRIBUTE_READONLY as uint32)
    } else {
        attrs |= syscall::FILE_ATTRIBUTE_READONLY
    }
    if attrs == d.file_attributes {
        return nil
    }
    let mutable du = windows::FILE_BASIC_INFO {}
    du.file_attributes = attrs
    return windows::set_file_information_by_handle(fd.sysfd, windows::FILE_BASIC_INFO_inner, (&du) as unsafe::Pointer, unsafe::sizeof(du) as uint32)
}

// FD.fchdir wraps syscall.Fchdir.
export function (mutable fd: &FD).fchdir() -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return syscall::fchdir(fd.sysfd)
}

// FD.get_file_type wraps syscall.GetFileType.
export function (mutable fd: &FD).get_file_type() -> (uint32, Error) {
    {
        let err = fd.incref()
        if err != nil {
            return (0, err)
        }
    }
    defer fd.decref()
    return syscall::get_file_type(fd.sysfd)
}

// FD.get_file_information_by_handle wraps GetFileInformationByHandle.
export function (mutable fd: &FD).get_file_information_by_handle(data: &syscall::ByHandleFileInformation) -> Error {
    {
        let err = fd.incref()
        if err != nil {
            return err
        }
    }
    defer fd.decref()
    return syscall::get_file_information_by_handle(fd.sysfd, data)
}

// FD.raw_read invokes the user-defined function f for a read operation.
export function (mutable fd: &FD).raw_read(f: (uintptr) -> boolean) -> Error {
    {
        let err = fd.read_lock()
        if err != nil {
            return err
        }
    }
    defer fd.read_unlock()
    loop {
        if f(fd.sysfd as uintptr) {
            return nil
        }
        let (_, err) = fd.exec_io('r', function(mutable o: &Operation) -> (uint32, Error) {
            let mutable qty: uint32 = 0
            let mutable err: Error = nil
            let mutable flags: uint32 = 0
            if not fd.is_stream {
                flags |= windows::MSG_PEEK
            }
            err = syscall::wsa_recv(fd.sysfd, &syscall::WSABuf {}, 1, &qty, &flags, &o.o, nil)
            return (qty, err)
        })
        if err == windows::WSAEMSGSIZE {
        } else if err != nil {
            return err
        }
    }
}

// FD.raw_write invokes the user-defined function f for a write operation.
export function (mutable fd: &FD).raw_write(f: (uintptr) -> boolean) -> Error {
    {
        let err = fd.write_lock()
        if err != nil {
            return err
        }
    }
    defer fd.write_unlock()
    if f(fd.sysfd as uintptr) {
        return nil
    }
    return syscall::EWINDOWS
}

//x:linkname sockaddr_inet4_to_raw internal/poll.sockaddrInet4ToRaw
function sockaddr_inet4_to_raw(mutable rsa: &syscall::RawSockaddrAny, sa: &syscall::SockaddrInet4) -> int32 {
    *rsa = syscall::RawSockaddrAny {}
    let mutable raw = rsa as unsafe::Pointer as &syscall::RawSockaddrInet4
    raw.family = syscall::AF_INET
    let mutable p = (&raw.port) as unsafe::Pointer as &[byte; 2]
    p[0] = (sa.port >> 8) as byte
    p[1] = sa.port as byte
    raw.addr = sa.addr
    return unsafe::sizeof(*raw) as int32
}

//x:linkname sockaddr_inet6_to_raw internal/poll.sockaddrInet6ToRaw
function sockaddr_inet6_to_raw(mutable rsa: &syscall::RawSockaddrAny, sa: &syscall::SockaddrInet6) -> int32 {
    *rsa = syscall::RawSockaddrAny {}
    let mutable raw = rsa as unsafe::Pointer as &syscall::RawSockaddrInet6
    raw.family = syscall::AF_INET6
    let mutable p = (&raw.port) as unsafe::Pointer as &[byte; 2]
    p[0] = (sa.port >> 8) as byte
    p[1] = sa.port as byte
    raw.scope_id = sa.zone_id
    raw.addr = sa.addr
    return unsafe::sizeof(*raw) as int32
}

//x:linkname raw_to_sockaddr_inet4 internal/poll.rawToSockaddrInet4
function raw_to_sockaddr_inet4(rsa: &syscall::RawSockaddrAny, mutable sa: &syscall::SockaddrInet4) {
    let mutable pp = rsa as unsafe::Pointer as &syscall::RawSockaddrInet4
    let p = (&pp.port) as unsafe::Pointer as &[byte; 2]
    sa.port = ((p[0] as integer) << 8) + (p[1] as integer)
    sa.addr = pp.addr
}

//x:linkname raw_to_sockaddr_inet6 internal/poll.rawToSockaddrInet6
function raw_to_sockaddr_inet6(rsa: &syscall::RawSockaddrAny, mutable sa: &syscall::SockaddrInet6) {
    let mutable pp = rsa as unsafe::Pointer as &syscall::RawSockaddrInet6
    let p = (&pp.port) as unsafe::Pointer as &[byte; 2]
    sa.port = ((p[0] as integer) << 8) + (p[1] as integer)
    sa.zone_id = pp.scope_id
    sa.addr = pp.addr
}

//x:linkname sockaddr_to_raw internal/poll.sockaddrToRaw
function sockaddr_to_raw(rsa: &syscall::RawSockaddrAny, sa: syscall::Sockaddr) -> (int32, Error) {
    when sa is {
        &syscall::SockaddrInet4 as sa => {
            let sz = sockaddr_inet4_to_raw(rsa, sa)
            return (sz, nil)
        }
        &syscall::SockaddrInet6 as sa => {
            let sz = sockaddr_inet6_to_raw(rsa, sa)
            return (sz, nil)
        }
        _ => {
            return (0, syscall::EWINDOWS)
        }
    }
}

// FD.read_msg wraps the WSARecvMsg network call.
export function (mutable fd: &FD).read_msg(mutable p: [byte], oob: [byte], flags: integer) -> (integer, integer, integer, syscall::Sockaddr, Error) {
    {
        let err = fd.read_lock()
        if err != nil {
            return (0, 0, 0, nil, err)
        }
    }
    defer fd.read_unlock()
    if p.length() > MAX_RW {
        p = p[..<MAX_RW]
    }
    let rsa = new_wsa_rsa()
    defer wsa_rsa_pool.put(rsa)
    let mutable msg = new_wsa_msg(p, oob, flags, rsa)
    defer free_wsa_msg(msg)
    let (n, mutable err) = fd.exec_io('r', function(mutable o: &Operation) -> (uint32, Error) {
        let mutable qty: uint32 = 0
        let mutable err: Error = nil
        err = windows::wsa_recv_msg(fd.sysfd, msg, &qty, &o.o, nil)
        return (qty, err)
    }, rsa, msg)
    err = fd.eof_error_inner(n, err)
    let mutable sa: syscall::Sockaddr = nil
    if err == nil {
        (sa, err) = msg.name.sockaddr()
    }
    return (n, msg.control.len as integer, msg.flags as integer, sa, err)
}

// FD.read_msg_inet4 is ReadMsg, but specialized to return a syscall.SockaddrInet4.
export function (mutable fd: &FD).read_msg_inet4(mutable p: [byte], oob: [byte], flags: integer, sa4: &syscall::SockaddrInet4) -> (integer, integer, integer, Error) {
    {
        let err = fd.read_lock()
        if err != nil {
            return (0, 0, 0, err)
        }
    }
    defer fd.read_unlock()
    if p.length() > MAX_RW {
        p = p[..<MAX_RW]
    }
    let rsa = new_wsa_rsa()
    defer wsa_rsa_pool.put(rsa)
    let msg = new_wsa_msg(p, oob, flags, rsa)
    defer free_wsa_msg(msg)
    let (n, mutable err) = fd.exec_io('r', function(mutable o: &Operation) -> (uint32, Error) {
        let mutable qty: uint32 = 0
        let mutable err: Error = nil
        err = windows::wsa_recv_msg(fd.sysfd, msg, &qty, &o.o, nil)
        return (qty, err)
    }, rsa, msg)
    err = fd.eof_error_inner(n, err)
    if err == nil {
        raw_to_sockaddr_inet4(msg.name, sa4)
    }
    return (n, msg.control.len as integer, msg.flags as integer, err)
}

// FD.read_msg_inet6 is ReadMsg, but specialized to return a syscall.SockaddrInet6.
export function (mutable fd: &FD).read_msg_inet6(mutable p: [byte], oob: [byte], flags: integer, sa6: &syscall::SockaddrInet6) -> (integer, integer, integer, Error) {
    {
        let err = fd.read_lock()
        if err != nil {
            return (0, 0, 0, err)
        }
    }
    defer fd.read_unlock()
    if p.length() > MAX_RW {
        p = p[..<MAX_RW]
    }
    let rsa = new_wsa_rsa()
    defer wsa_rsa_pool.put(rsa)
    let msg = new_wsa_msg(p, oob, flags, rsa)
    defer free_wsa_msg(msg)
    let (n, mutable err) = fd.exec_io('r', function(mutable o: &Operation) -> (uint32, Error) {
        let mutable qty: uint32 = 0
        let mutable err: Error = nil
        err = windows::wsa_recv_msg(fd.sysfd, msg, &qty, &o.o, nil)
        return (qty, err)
    }, rsa, msg)
    err = fd.eof_error_inner(n, err)
    if err == nil {
        raw_to_sockaddr_inet6(msg.name, sa6)
    }
    return (n, msg.control.len as integer, msg.flags as integer, err)
}

// FD.write_msg wraps the WSASendMsg network call.
export function (mutable fd: &FD).write_msg(p: [byte], oob: [byte], sa: syscall::Sockaddr) -> (integer, integer, Error) {
    if p.length() > MAX_RW {
        return (0, 0, errors::new("packet is too large (only 1GB is allowed)"))
    }
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, 0, err)
        }
    }
    defer fd.write_unlock()
    let mutable rsa: &WsaRsa = nil
    if sa != nil {
        rsa = new_wsa_rsa()
        defer wsa_rsa_pool.put(rsa)
        let mutable err: Error = nil
        (rsa.namelen, err) = sockaddr_to_raw(&rsa.name, sa)
        if err != nil {
            return (0, 0, err)
        }
    }
    let msg = new_wsa_msg(p, oob, 0, rsa)
    defer free_wsa_msg(msg)
    let (n, err) = fd.exec_io('w', function(mutable o: &Operation) -> (uint32, Error) {
        let mutable qty: uint32 = 0
        let mutable err: Error = nil
        err = windows::wsa_send_msg(fd.sysfd, msg, 0, &qty, &o.o, nil)
        return (qty, err)
    }, rsa, msg)
    return (n, msg.control.len as integer, err)
}

// FD.write_msg_inet4 is WriteMsg specialized for syscall.SockaddrInet4.
export function (mutable fd: &FD).write_msg_inet4(p: [byte], oob: [byte], sa: &syscall::SockaddrInet4) -> (integer, integer, Error) {
    if p.length() > MAX_RW {
        return (0, 0, errors::new("packet is too large (only 1GB is allowed)"))
    }
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, 0, err)
        }
    }
    defer fd.write_unlock()
    let mutable rsa: &WsaRsa = nil
    if sa != nil {
        rsa = new_wsa_rsa()
        defer wsa_rsa_pool.put(rsa)
        rsa.namelen = sockaddr_inet4_to_raw(&rsa.name, sa)
    }
    let msg = new_wsa_msg(p, oob, 0, rsa)
    defer free_wsa_msg(msg)
    let (n, err) = fd.exec_io('w', function(mutable o: &Operation) -> (uint32, Error) {
        let mutable qty: uint32 = 0
        let mutable err: Error = nil
        err = windows::wsa_send_msg(fd.sysfd, msg, 0, &qty, &o.o, nil)
        return (qty, err)
    }, rsa, msg)
    return (n, msg.control.len as integer, err)
}

// FD.write_msg_inet6 is WriteMsg specialized for syscall.SockaddrInet6.
export function (mutable fd: &FD).write_msg_inet6(p: [byte], oob: [byte], sa: &syscall::SockaddrInet6) -> (integer, integer, Error) {
    if p.length() > MAX_RW {
        return (0, 0, errors::new("packet is too large (only 1GB is allowed)"))
    }
    {
        let err = fd.write_lock()
        if err != nil {
            return (0, 0, err)
        }
    }
    defer fd.write_unlock()
    let mutable rsa: &WsaRsa = nil
    if sa != nil {
        rsa = new_wsa_rsa()
        defer wsa_rsa_pool.put(rsa)
        rsa.namelen = sockaddr_inet6_to_raw(&rsa.name, sa)
    }
    let msg = new_wsa_msg(p, oob, 0, rsa)
    defer free_wsa_msg(msg)
    let (n, err) = fd.exec_io('w', function(mutable o: &Operation) -> (uint32, Error) {
        let mutable qty: uint32 = 0
        let mutable err: Error = nil
        err = windows::wsa_send_msg(fd.sysfd, msg, 0, &qty, &o.o, nil)
        return (qty, err)
    }, rsa, msg)
    return (n, msg.control.len as integer, err)
}

//x:linkname dup_close_on_exec internal/poll.DupCloseOnExec
export function dup_close_on_exec(fd: integer) -> (integer, string, Error) {
    let (proc, err) = syscall::get_current_process()
    if err != nil {
        return (0, "GetCurrentProcess", err)
    }
    let mutable nfd: syscall::Handle = 0
    const INHERIT = false
    {
        let err = syscall::duplicate_handle(proc, fd as syscall::Handle, proc, &nfd, 0, INHERIT, syscall::DUPLICATE_SAME_ACCESS)
        if err != nil {
            return (0, "DuplicateHandle", err)
        }
    }
    return (nfd as integer, "", nil)
}
