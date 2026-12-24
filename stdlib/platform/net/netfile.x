// X standard library: os.File to net connection conversions (module netfile)
//
// Implements Go net.FileConn, net.FileListener and net.FilePacketConn by
// duplicating the socket descriptor behind a filesystem.File handle and
// wrapping it in the matching TCP/UDP/Unix/raw-IP connection record.

module netfile

import errors
import filesystem
import net
import netconn
import netraw
import netunix
import network
import netsock
import time

choice NetfileConn {
    tcp(value: NetfinalTCPConn),
    udp(value: NetfinalUDPConn),
    unix(value: NetfinalUnixConn),
    ip(value: NetfinalIPConn),
}

choice NetfileListener {
    tcp(value: NetfinalTCPListener),
    unix(value: NetfinalUnixListener),
}

choice NetfilePacketConn {
    udp(value: NetfinalUDPConn),
    unix(value: NetfinalUnixConn),
}

function netfile_invalid(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function netfile_fd_from_file(file: File) -> Result<integer, Error> {
    let (status, payload) = _runtime_io_fd(file.handle)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function netfile_duplicate_socket(fd: integer) -> Result<integer, Error> {
    let (status, payload) = _runtime_socket_dup(fd)
    if status != 0 then {
        return Result.error(problem: errors.from_runtime(status, payload))
    }
    return Result.ok(value: payload)
}

function netfile_socket_type(fd: integer) -> Result<integer, Error> {
    return netsock.get_option_int(fd, "socket", "type")
}

function netfile_unix_remote(fd: integer, network_name: string, connected: boolean) -> NetUnixAddr {
    if connected then {
        when netsock.get_addr(fd, true) is {
            Result.ok(value: info) => {
                return NetUnixAddr(name: info.path, net: network_name)
            }
            Result.error(problem: _) => {}
        }
    }
    return NetUnixAddr(name: "", net: network_name)
}

function netfile_file_conn(file: File) -> Result<NetfileConn, Error> {
    let fd_result = netfile_fd_from_file(file)
    let mutable base_fd = 0
    when fd_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { base_fd = value }
    }
    let dup_result = netfile_duplicate_socket(base_fd)
    let mutable fd = 0
    when dup_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { fd = value }
    }
    let type_result = netfile_socket_type(fd)
    let mutable socket_type = 0
    when type_result is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: value) => { socket_type = value }
    }
    let local_result = netsock.get_addr(fd, false)
    let mutable local_info = NetsockSockAddr(family_code: 0, host: "", port: 0, path: "")
    when local_result is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: info) => { local_info = info }
    }
    let mutable connected = false
    let mutable peer_info = NetsockSockAddr(family_code: 0, host: "", port: 0, path: "")
    when netsock.get_addr(fd, true) is {
        Result.ok(value: info) => {
            connected = true
            peer_info = info
        }
        Result.error(problem: _) => {}
    }
    let is_unix = local_info.family_code == 1
    if socket_type == 1 then {
        if is_unix then {
            let local_addr = NetUnixAddr(name: local_info.path, net: "unix")
            let remote_addr = netfile_unix_remote(fd, "unix", connected)
            return Result.ok(value: NetfileConn.unix(value: NetfinalUnixConn(
                fd: fd,
                local: local_addr,
                remote: remote_addr,
                network_name: "unix",
                connected: true,
                closed: [false],
                unlink_on_close: [false],
                bound_path: "")))
        }
        when netconn.tcp_conn_from_fd(fd, "tcp", false) is {
            Result.error(problem: e) => {
                let ignored = netconn.socket_close(fd)
                return Result.error(problem: e)
            }
            Result.ok(value: conn) => { return Result.ok(value: NetfileConn.tcp(value: conn)) }
        }
    }
    if socket_type == 5 then {
        if is_unix then {
            let local_addr = NetUnixAddr(name: local_info.path, net: "unixpacket")
            let remote_addr = netfile_unix_remote(fd, "unixpacket", connected)
            return Result.ok(value: NetfileConn.unix(value: NetfinalUnixConn(
                fd: fd,
                local: local_addr,
                remote: remote_addr,
                network_name: "unixpacket",
                connected: true,
                closed: [false],
                unlink_on_close: [false],
                bound_path: "")))
        }
        let ignored = netconn.socket_close(fd)
        return Result.error(problem: netfile_invalid("net: file is not a supported connection socket"))
    }
    if socket_type == 2 then {
        if is_unix then {
            let local_addr = NetUnixAddr(name: local_info.path, net: "unixgram")
            let remote_addr = netfile_unix_remote(fd, "unixgram", connected)
            return Result.ok(value: NetfileConn.unix(value: NetfinalUnixConn(
                fd: fd,
                local: local_addr,
                remote: remote_addr,
                network_name: "unixgram",
                connected: connected,
                closed: [false],
                unlink_on_close: [false],
                bound_path: "")))
        }
        when netconn.udp_conn_from_fd(fd, "udp", connected) is {
            Result.error(problem: e) => { return Result.error(problem: e) }
            Result.ok(value: conn) => { return Result.ok(value: NetfileConn.udp(value: conn)) }
        }
    }
    if socket_type == 3 and not is_unix then {
        let local_addr = netconn.ip_addr_from_info(local_info)
        let mutable remote_addr = NetIPAddr(ip: NetIP(address: network.ip("0.0.0.0", IpFamily.ipv4)), zone: "")
        if connected then { remote_addr = netconn.ip_addr_from_info(peer_info) }
        return Result.ok(value: NetfileConn.ip(value: NetfinalIPConn(
            fd: fd,
            local: local_addr,
            remote: remote_addr,
            network_name: "ip",
            connected: connected,
            closed: [false])))
    }
    let ignored = netconn.socket_close(fd)
    return Result.error(problem: netfile_invalid("net: file is not a connection socket"))
}

function netfile_file_listener(file: File) -> Result<NetfileListener, Error> {
    let fd_result = netfile_fd_from_file(file)
    let mutable base_fd = 0
    when fd_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { base_fd = value }
    }
    let dup_result = netfile_duplicate_socket(base_fd)
    let mutable fd = 0
    when dup_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { fd = value }
    }
    let type_result = netfile_socket_type(fd)
    let mutable socket_type = 0
    when type_result is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: value) => { socket_type = value }
    }
    let local_result = netsock.get_addr(fd, false)
    let mutable local_info = NetsockSockAddr(family_code: 0, host: "", port: 0, path: "")
    when local_result is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: info) => { local_info = info }
    }
    let is_unix = local_info.family_code == 1
    if socket_type == 1 or socket_type == 5 then {
        if is_unix then {
            let mutable label = "unix"
            if socket_type == 5 then { label = "unixpacket" }
            return Result.ok(value: NetfileListener.unix(value: NetfinalUnixListener(
                fd: fd,
                local: NetUnixAddr(name: local_info.path, net: label),
                network_name: label,
                unlink_on_close: [false],
                closed: [false])))
        }
        if socket_type == 1 then {
            when netconn.tcp_listener_from_fd(fd, "tcp", false, time.nanoseconds(0), netconn.keepalive_config_new()) is {
                Result.error(problem: e) => { return Result.error(problem: e) }
                Result.ok(value: listener) => { return Result.ok(value: NetfileListener.tcp(value: listener)) }
            }
        }
    }
    let ignored = netconn.socket_close(fd)
    return Result.error(problem: netfile_invalid("net: file is not a listener socket"))
}

function netfile_file_packet_conn(file: File) -> Result<NetfilePacketConn, Error> {
    let fd_result = netfile_fd_from_file(file)
    let mutable base_fd = 0
    when fd_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { base_fd = value }
    }
    let dup_result = netfile_duplicate_socket(base_fd)
    let mutable fd = 0
    when dup_result is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: value) => { fd = value }
    }
    let type_result = netfile_socket_type(fd)
    let mutable socket_type = 0
    when type_result is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: value) => { socket_type = value }
    }
    if socket_type != 2 then {
        let ignored = netconn.socket_close(fd)
        return Result.error(problem: netfile_invalid("net: file is not a packet connection socket"))
    }
    let local_result = netsock.get_addr(fd, false)
    let mutable local_info = NetsockSockAddr(family_code: 0, host: "", port: 0, path: "")
    when local_result is {
        Result.error(problem: e) => {
            let ignored = netconn.socket_close(fd)
            return Result.error(problem: e)
        }
        Result.ok(value: info) => { local_info = info }
    }
    let mutable connected = false
    let mutable peer_info = NetsockSockAddr(family_code: 0, host: "", port: 0, path: "")
    when netsock.get_addr(fd, true) is {
        Result.ok(value: info) => {
            connected = true
            peer_info = info
        }
        Result.error(problem: _) => {}
    }
    if local_info.family_code == 1 then {
        let local_addr = NetUnixAddr(name: local_info.path, net: "unixgram")
        let remote_addr = netfile_unix_remote(fd, "unixgram", connected)
        return Result.ok(value: NetfilePacketConn.unix(value: NetfinalUnixConn(
            fd: fd,
            local: local_addr,
            remote: remote_addr,
            network_name: "unixgram",
            connected: connected,
            closed: [false],
            unlink_on_close: [false],
            bound_path: "")))
    }
    let ignored_peer = peer_info
    when netconn.udp_conn_from_fd(fd, "udp", connected) is {
        Result.error(problem: e) => { return Result.error(problem: e) }
        Result.ok(value: conn) => { return Result.ok(value: NetfilePacketConn.udp(value: conn)) }
    }
}
