// X standard library: additional std.Io capability helpers (module zigio2)
//
// Pure-X implementations for the remaining std.Io surface: IPv4/IPv6 address
// parsing/formatting/classification, interface and host names, file kinds,
// permissions and metadata records, timestamp/duration helpers, and buffered
// reader/writer containers built on the standard filesystem/network modules.

module zigio2

import bytes
import errors
import filesystem
import format
import ioext
import network
import strings
import time
import lists

choice ZigIoFileKind {
    block_device,
    character_device,
    directory,
    named_pipe,
    sym_link,
    file,
    unix_domain_socket,
    whiteout,
    door,
    event_port,
    unknown,
}

record ZigIoFilePermissions {
    mode: integer,
}

record ZigIoFileStat {
    inode: integer,
    nlink: integer,
    size: integer,
    permissions: integer,
    kind: string,
    has_atime: boolean,
    atime: integer,
    mtime: integer,
    ctime: integer,
    block_size: integer,
}

record ZigIoIp4Address {
    bytes: [integer],
    port: integer,
}

record ZigIoIp6Address {
    bytes: [integer],
    port: integer,
    flow: integer,
    interface_index: integer,
}

record ZigIoIpAddress {
    is_v6: boolean,
    ip4: ZigIoIp4Address,
    ip6: ZigIoIp6Address,
}

record ZigIoInterface {
    index: integer,
}

record ZigIoInterfaceName {
    name: string,
}

record ZigIoUnixAddress {
    path: string,
    abstract: boolean,
}

record ZigIoHostName {
    name: string,
}

record ZigIoTimestamp {
    nanoseconds: integer,
    clock: string,
}

record ZigIoDuration {
    nanoseconds: integer,
}

record ZigIoTimeout {
    nanoseconds: integer,
}

record ZigIoFile {
    path: string,
    handle: integer,
}

record ZigIoDir {
    path: string,
}

record ZigIoOpenFileOptions {
    mode: string,
    lock: string,
    allow_ctty: boolean,
    lock_nonblocking: boolean,
}

record ZigIoCreateFileOptions {
    read: boolean,
    truncate: boolean,
    exclusive: boolean,
    lock: string,
    lock_nonblocking: boolean,
}

record ZigIoCreateFileAtomicOptions {
    replace: boolean,
    read: boolean,
}

record ZigIoDeleteTreeOptions {
    follow_symlinks: boolean,
}

record ZigIoRenameOptions {
    replace: boolean,
}

record ZigIoHardLinkOptions {
    follow_symlinks: boolean,
}

record ZigIoStatFileOptions {
    follow_symlinks: boolean,
}

record ZigIoSetTimestampsOptions {
    atime: integer,
    mtime: integer,
    has_atime: boolean,
}

record ZigIoMakeDirOptions {
    mode: integer,
}

record ZigIoRealPathOptions {
    follow_symlinks: boolean,
}

record ZigIoWriteFileOptions {
    mode: integer,
    allow_overwrite: boolean,
}

record ZigIoReadFileAllocOptions {
    max_bytes: integer,
}

record ZigIoWriterAllocating {
    data: Bytes,
    length: integer,
}

record ZigIoFileReader {
    handle: integer,
    mode: string,
    position: integer,
}

record ZigIoFileWriter {
    handle: integer,
    mode: string,
    position: integer,
}

record ZigIoMultiReader {
    chunks: [Bytes],
    index: integer,
    offset: integer,
}

record ZigIoStream {
    handle: integer,
    path: string,
}

record ZigIoServer {
    path: string,
    backlog: integer,
}

record ZigIoProgressNode {
    index: integer,
    done: boolean,
    ipc_file: integer,
    ipc_index: integer,
    has_ipc_index: boolean,
}

function zigio2_invalid(message: string) -> Error {
    return errors.new(kind: ErrorKind.invalid_input, message: message)
}

function zigio2_file_kind_name(kind: ZigIoFileKind) -> string {
    when kind is {
        ZigIoFileKind.block_device => { return "block_device" }
        ZigIoFileKind.character_device => { return "character_device" }
        ZigIoFileKind.directory => { return "directory" }
        ZigIoFileKind.named_pipe => { return "named_pipe" }
        ZigIoFileKind.sym_link => { return "sym_link" }
        ZigIoFileKind.file => { return "file" }
        ZigIoFileKind.unix_domain_socket => { return "unix_domain_socket" }
        ZigIoFileKind.whiteout => { return "whiteout" }
        ZigIoFileKind.door => { return "door" }
        ZigIoFileKind.event_port => { return "event_port" }
        ZigIoFileKind.unknown => { return "unknown" }
    }
}

function zigio2_permissions_default_dir() -> ZigIoFilePermissions {
    return ZigIoFilePermissions(mode: 493)
}

function zigio2_permissions_executable_file() -> ZigIoFilePermissions {
    return ZigIoFilePermissions(mode: 493)
}

function zigio2_permissions_read_only() -> ZigIoFilePermissions {
    return ZigIoFilePermissions(mode: 292)
}

function zigio2_permissions_has_executable_bit(permissions: ZigIoFilePermissions) -> boolean {
    return (permissions.mode & 73) != 0
}

function zigio2_permissions_set_read_only(permissions: ZigIoFilePermissions) -> ZigIoFilePermissions {
    return ZigIoFilePermissions(mode: permissions.mode & 292)
}

function zigio2_permissions_to_attributes(permissions: ZigIoFilePermissions) -> integer {
    return permissions.mode
}

function zigio2_file_stat_from_info(info: FileInfo, kind: string) -> ZigIoFileStat {
    return ZigIoFileStat(inode: 0, nlink: 1, size: info.size, permissions: 0o644, kind: kind,
        has_atime: false, atime: 0, mtime: 0, ctime: 0, block_size: 4096)
}

function zigio2_make_file_url(text: string) -> Result<string, Error> {
    return Result.ok(value: text)
}

function zigio2_split_port(text: string) -> (string, integer) {
    let index = strings.last_index_char(text, ':')
    when index is {
        Option.some(value: i) => {
            let port_text = text[from i + 1 until text.length()]
            let port = zigio2_parse_decimal(port_text)
            return (text[from 0 until i], port)
        }
        Option.none => { return (text, 0) }
    }
    return (text, 0)
}

function zigio2_parse_decimal(text: string) -> integer {
    let mutable value = 0
    let mutable i = 0
    while i < text.length() {
        let code = text[i] as integer
        if code < 48 or code > 57 then { return -1 }
        value = value * 10 + (code - 48)
        i = i + 1
    }
    return value
}

function zigio2_ip4_parse(text: string, port: integer) -> Result<ZigIoIp4Address, Error> {
    if port < 0 or port > 65535 then { return Result.error(problem: zigio2_invalid("invalid port")) }
    let parts = strings.split(text, ".")
    if parts.length() != 4 then { return Result.error(problem: zigio2_invalid("invalid IPv4 address")) }
    let mutable values: [integer] = []
    let mutable i = 0
    while i < 4 {
        let part = parts[i]
        if part.length() == 0 or part.length() > 3 then {
            return Result.error(problem: zigio2_invalid("invalid IPv4 octet"))
        }
        let v = zigio2_parse_decimal(part)
        if v < 0 or v > 255 then { return Result.error(problem: zigio2_invalid("invalid IPv4 octet")) }
        values.push(v)
        i = i + 1
    }
    return Result.ok(value: ZigIoIp4Address(bytes: values, port: port))
}

function zigio2_ip4_format(address: ZigIoIp4Address) -> string {
    return format.integer(address.bytes[0]) + "." + format.integer(address.bytes[1]) + "." +
        format.integer(address.bytes[2]) + "." + format.integer(address.bytes[3])
}

function zigio2_ip4_to_string(address: ZigIoIp4Address) -> string {
    return zigio2_ip4_format(address) + ":" + format.integer(address.port)
}

function zigio2_ip4_loopback(port: integer) -> ZigIoIp4Address {
    let mutable b: [integer] = [127, 0, 0, 1]
    return ZigIoIp4Address(bytes: b, port: port)
}

function zigio2_ip4_unspecified(port: integer) -> ZigIoIp4Address {
    let mutable b: [integer] = [0, 0, 0, 0]
    return ZigIoIp4Address(bytes: b, port: port)
}

function zigio2_ip4_from_ip6(address: ZigIoIp6Address) -> Option<ZigIoIp4Address> {
    let b = address.bytes
    let mutable i = 0
    while i < 10 {
        if b[i] != 0 then { return Option.none }
        i = i + 1
    }
    if b[10] != 255 or b[11] != 255 then { return Option.none }
    let mutable out: [integer] = [b[12], b[13], b[14], b[15]]
    return Option.some(value: ZigIoIp4Address(bytes: out, port: address.port))
}

function zigio2_ip4_from_any(address: ZigIoIpAddress) -> Option<ZigIoIp4Address> {
    if not address.is_v6 then { return Option.some(value: address.ip4) }
    return zigio2_ip4_from_ip6(address.ip6)
}

function zigio2_ip4_eql(a: ZigIoIp4Address, b: ZigIoIp4Address) -> boolean {
    return a.bytes[0] == b.bytes[0] and a.bytes[1] == b.bytes[1] and a.bytes[2] == b.bytes[2] and a.bytes[3] == b.bytes[3] and a.port == b.port
}

function zigio2_hex_value(ch: character) -> integer {
    let code = ch as integer
    if code >= 48 and code <= 57 then { return code - 48 }
    if code >= 97 and code <= 102 then { return code - 87 }
    if code >= 65 and code <= 70 then { return code - 55 }
    return -1
}

function zigio2_parse_hex_group(text: string) -> integer {
    if text.length() == 0 or text.length() > 4 then { return -1 }
    let mutable value = 0
    let mutable i = 0
    while i < text.length() {
        let v = zigio2_hex_value(text[i])
        if v < 0 then { return -1 }
        value = value * 16 + v
        i = i + 1
    }
    return value
}

function zigio2_ip6_parse(text: string, port: integer) -> Result<ZigIoIp6Address, Error> {
    if port < 0 or port > 65535 then { return Result.error(problem: zigio2_invalid("invalid port")) }
    if text.length() == 0 then { return Result.error(problem: zigio2_invalid("empty IPv6 address")) }
    let parts = strings.split(text, "::")
    if parts.length() > 2 then { return Result.error(problem: zigio2_invalid("multiple '::' in IPv6")) }
    let mutable left: [integer] = []
    let mutable right: [integer] = []
    if parts[0].length() > 0 then {
        let groups = strings.split(parts[0], ":")
        let mutable i = 0
        while i < groups.length() {
            let v = zigio2_parse_hex_group(groups[i])
            if v < 0 then { return Result.error(problem: zigio2_invalid("invalid IPv6 group")) }
            left.push(v)
            i = i + 1
        }
    }
    if parts.length() > 1 and parts[1].length() > 0 then {
        let groups = strings.split(parts[1], ":")
        let mutable i = 0
        while i < groups.length() {
            let v = zigio2_parse_hex_group(groups[i])
            if v < 0 then { return Result.error(problem: zigio2_invalid("invalid IPv6 group")) }
            right.push(v)
            i = i + 1
        }
    }
    let total = left.length() + right.length()
    if parts.length() == 1 then {
        if total != 8 then { return Result.error(problem: zigio2_invalid("IPv6 must have 8 groups")) }
    } else {
        if total >= 8 then { return Result.error(problem: zigio2_invalid("'::' must compress at least one group")) }
    }
    let mutable all: [integer] = []
    let mutable i = 0
    while i < left.length() {
        all.push(left[i])
        i = i + 1
    }
    let missing = 8 - total
    let mutable z = 0
    while z < missing {
        all.push(0)
        z = z + 1
    }
    i = 0
    while i < right.length() {
        all.push(right[i])
        i = i + 1
    }
    let mutable out: [integer] = []
    i = 0
    while i < 8 {
        out.push((all[i] >> 8) & 255)
        out.push(all[i] & 255)
        i = i + 1
    }
    return Result.ok(value: ZigIoIp6Address(bytes: out, port: port, flow: 0, interface_index: 0))
}

function zigio2_ip6_group(address: ZigIoIp6Address, index: integer) -> integer {
    return address.bytes[index * 2] * 256 + address.bytes[index * 2 + 1]
}

function zigio2_ip6_format(address: ZigIoIp6Address) -> string {
    let mutable best_start = -1
    let mutable best_len = 0
    let mutable run_start = -1
    let mutable run_len = 0
    let mutable i = 0
    while i < 8 {
        if zigio2_ip6_group(address, i) == 0 then {
            if run_start < 0 then { run_start = i; run_len = 0 }
            run_len = run_len + 1
            if run_len > best_len then { best_len = run_len; best_start = run_start }
        } else {
            run_start = -1
            run_len = 0
        }
        i = i + 1
    }
    if best_len < 2 then { best_start = -1; best_len = 0 }
    let mutable out = new_string_builder()
    i = 0
    while i < 8 {
        if i == best_start then {
            out.append_char(':')
            out.append_char(':')
            i = i + best_len
        } else {
            if i > 0 and not (i == best_start + best_len) then { out.append_char(':') }
            let mutable text = format.integer(zigio2_ip6_group(address, i), 16)
            if zigio2_ip6_group(address, i) == 0 then { text = "0" }
            out.append_string(text)
            i = i + 1
        }
    }
    return out.to_string()
}

function zigio2_ip6_loopback(port: integer) -> ZigIoIp6Address {
    let mutable b: [integer] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1]
    return ZigIoIp6Address(bytes: b, port: port, flow: 0, interface_index: 0)
}

function zigio2_ip6_unspecified(port: integer) -> ZigIoIp6Address {
    let mutable b: [integer] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    return ZigIoIp6Address(bytes: b, port: port, flow: 0, interface_index: 0)
}

function zigio2_ip6_from_ip4(address: ZigIoIp4Address) -> ZigIoIp6Address {
    let mutable b: [integer] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 255, 255,
        address.bytes[0], address.bytes[1], address.bytes[2], address.bytes[3]]
    return ZigIoIp6Address(bytes: b, port: address.port, flow: 0, interface_index: 0)
}

function zigio2_ip6_from_any(address: ZigIoIpAddress) -> ZigIoIp6Address {
    if address.is_v6 then { return address.ip6 }
    return zigio2_ip6_from_ip4(address.ip4)
}

function zigio2_ip6_is_link_local(address: ZigIoIp6Address) -> boolean {
    return address.bytes[0] == 254 and (address.bytes[1] & 192) == 128
}

function zigio2_ip6_is_multicast(address: ZigIoIp6Address) -> boolean {
    return address.bytes[0] == 255
}

function zigio2_ip6_is_site_local(address: ZigIoIp6Address) -> boolean {
    return address.bytes[0] == 254 and (address.bytes[1] & 192) == 192
}

function zigio2_ip6_scope(address: ZigIoIp6Address) -> integer {
    if zigio2_ip6_is_link_local(address) then { return 2 }
    if zigio2_ip6_is_site_local(address) then { return 5 }
    if zigio2_ip6_is_multicast(address) then { return address.bytes[1] & 15 }
    return 0
}

function zigio2_ip6_eql(a: ZigIoIp6Address, b: ZigIoIp6Address) -> boolean {
    let mutable i = 0
    while i < 16 {
        if a.bytes[i] != b.bytes[i] then { return false }
        i = i + 1
    }
    return a.port == b.port
}

function zigio2_ip_address_from_ip4(address: ZigIoIp4Address) -> ZigIoIpAddress {
    return ZigIoIpAddress(is_v6: false, ip4: address, ip6: zigio2_ip6_from_ip4(address))
}

function zigio2_ip_address_from_ip6(address: ZigIoIp6Address) -> ZigIoIpAddress {
    let v4 = zigio2_ip4_from_ip6(address)
    let mutable zero: [integer] = [0, 0, 0, 0]
    let mutable default4 = ZigIoIp4Address(bytes: zero, port: address.port)
    when v4 is {
        Option.some(value: v) => { default4 = v }
        Option.none => { }
    }
    return ZigIoIpAddress(is_v6: true, ip4: default4, ip6: address)
}

function zigio2_ip_address_get_port(address: ZigIoIpAddress) -> integer {
    if address.is_v6 then { return address.ip6.port }
    return address.ip4.port
}

function zigio2_ip_address_set_port(address: ZigIoIpAddress, port: integer) -> ZigIoIpAddress {
    if address.is_v6 then {
        let v6 = address.ip6
        return ZigIoIpAddress(is_v6: true, ip4: address.ip4, ip6: ZigIoIp6Address(bytes: v6.bytes, port: port, flow: v6.flow, interface_index: v6.interface_index))
    }
    let v4 = address.ip4
    return ZigIoIpAddress(is_v6: false, ip4: ZigIoIp4Address(bytes: v4.bytes, port: port), ip6: address.ip6)
}

function zigio2_ip_address_parse_literal(text: string) -> Result<ZigIoIpAddress, Error> {
    if text.length() == 0 then { return Result.error(problem: zigio2_invalid("empty address")) }
    if text[0] == '[' then {
        let close = strings.index_char(text, ']')
        when close is {
            Option.some(value: i) => {
                let addr_text = text[from 1 until i]
                let mutable port = 0
                if i + 1 < text.length() then {
                    if text[i + 1] != ':' then { return Result.error(problem: zigio2_invalid("invalid literal")) }
                    port = zigio2_parse_decimal(text[from i + 2 until text.length()])
                    if port < 0 or port > 65535 then { return Result.error(problem: zigio2_invalid("invalid port")) }
                }
                when zigio2_ip6_parse(addr_text, port) is {
                    Result.ok(value: v6) => { return Result.ok(value: zigio2_ip_address_from_ip6(v6)) }
                    Result.error(problem: e) => { return Result.error(problem: e) }
                }
            }
            Option.none => { return Result.error(problem: zigio2_invalid("missing ']'")) }
        }
    }
    let (host, port) = zigio2_split_port(text)
    if port < 0 or port > 65535 then { return Result.error(problem: zigio2_invalid("invalid port")) }
    when zigio2_ip4_parse(host, port) is {
        Result.ok(value: v4) => { return Result.ok(value: zigio2_ip_address_from_ip4(v4)) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
    return Result.error(problem: zigio2_invalid("invalid address"))
}

function zigio2_interface_none() -> ZigIoInterface { return ZigIoInterface(index: 0) }
function zigio2_interface_is_none(address: ZigIoInterface) -> boolean { return address.index == 0 }
function zigio2_interface_name_none() -> ZigIoInterfaceName { return ZigIoInterfaceName(name: "") }
function zigio2_interface_name_to_slice(name: ZigIoInterfaceName) -> string { return name.name }
function zigio2_interface_name_from_slice(text: string) -> Result<ZigIoInterfaceName, Error> {
    if text.length() > 15 then { return Result.error(problem: zigio2_invalid("interface name too long")) }
    return Result.ok(value: ZigIoInterfaceName(name: text))
}
function zigio2_interface_name_from_slice_unchecked(text: string) -> ZigIoInterfaceName {
    return ZigIoInterfaceName(name: text)
}

function zigio2_host_name_init(text: string) -> Result<ZigIoHostName, Error> {
    if zigio2_host_name_validate(text) then { return Result.ok(value: ZigIoHostName(name: text)) }
    return Result.error(problem: zigio2_invalid("invalid host name"))
}
function zigio2_host_name_validate(text: string) -> boolean {
    if text.length() == 0 or text.length() > 253 then { return false }
    let mutable i = 0
    let mutable label_len = 0
    while i < text.length() {
        let ch = text[i]
        let code = ch as integer
        if code == 46 then {
            if label_len == 0 or label_len > 63 then { return false }
            label_len = 0
        } else if (code >= 48 and code <= 57) or (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 45 or code == 95 then {
            label_len = label_len + 1
            if label_len > 63 then { return false }
        } else {
            return false
        }
        i = i + 1
    }
    return label_len > 0
}
function zigio2_host_name_eql(a: ZigIoHostName, b: ZigIoHostName) -> boolean {
    return strings.equal_ignore_ascii_case(a.name, b.name)
}
function zigio2_host_name_same_parent_domain(a: ZigIoHostName, b: ZigIoHostName) -> boolean {
    let first = strings.to_lower(a.name)
    let second = strings.to_lower(b.name)
    if first == second then { return true }
    if strings.ends_with(first, "." + second) or strings.ends_with(second, "." + first) then { return true }
    return false
}
function zigio2_host_name_expand(text: string) -> string {
    if text == "" then { return "localhost" }
    return text
}
function zigio2_host_name_format(name: ZigIoHostName) -> string { return name.name }

function zigio2_unix_address_init(path: string) -> Result<ZigIoUnixAddress, Error> {
    if path.length() == 0 or path.length() > 107 then { return Result.error(problem: zigio2_invalid("invalid unix address")) }
    return Result.ok(value: ZigIoUnixAddress(path: path, abstract: false))
}
function zigio2_unix_address_is_abstract(address: ZigIoUnixAddress) -> boolean {
    return address.abstract or (address.path.length() > 0 and (address.path[0] as integer) == 0)
}
function zigio2_unix_address_max_len() -> integer { return 107 }

function zigio2_wall_clock_ns() -> integer {
    let dt = time.now_utc()
    when time.datetime_to_unix_nanoseconds(dt) is {
        Result.ok(value: ns) => { return ns }
        Result.error(problem: ignored) => { return 0 }
    }
    return 0
}
function zigio2_clock_now_ns(clock: string) -> integer {
    if clock == "realtime" then { return zigio2_wall_clock_ns() }
    return time.monotonic().nanoseconds
}
function zigio2_timestamp_from_now() -> ZigIoTimestamp {
    return ZigIoTimestamp(nanoseconds: time.monotonic().nanoseconds, clock: "monotonic")
}
function zigio2_timestamp_duration_from_now(timestamp: ZigIoTimestamp) -> ZigIoDuration {
    let now = zigio2_clock_now_ns(timestamp.clock)
    return ZigIoDuration(nanoseconds: timestamp.nanoseconds - now)
}
function zigio2_timestamp_to_clock(timestamp: ZigIoTimestamp) -> ZigIoTimestamp {
    if timestamp.clock == "realtime" then { return timestamp }
    let now_old = zigio2_clock_now_ns(timestamp.clock)
    let now_new = zigio2_wall_clock_ns()
    let duration = timestamp.nanoseconds - now_old
    return ZigIoTimestamp(nanoseconds: now_new + duration, clock: "realtime")
}
function zigio2_timestamp_wait(timestamp: ZigIoTimestamp) {
    let now = zigio2_clock_now_ns(timestamp.clock)
    if timestamp.nanoseconds > now then {
        time.sleep(time.nanoseconds(timestamp.nanoseconds - now))
    }
}
function zigio2_timeout_sleep(nanoseconds: integer) {
    if nanoseconds > 0 then { time.sleep(time.nanoseconds(nanoseconds)) }
}
function zigio2_timeout_to_duration(nanoseconds: integer) -> ZigIoDuration {
    return ZigIoDuration(nanoseconds: nanoseconds)
}

function zigio2_file_default_dir() -> ZigIoDir {
    return ZigIoDir(path: ".")
}
function zigio2_file_executable_file() -> ZigIoFile {
    let mutable path = "."
    when ioext.executable_dir_path() is {
        Result.ok(value: p) => { path = p }
        Result.error(problem: e) => { }
    }
    return ZigIoFile(path: path, handle: -1)
}
function zigio2_dir_path(dir: ZigIoDir) -> string { return dir.path }
function zigio2_dir_open_file(dir: ZigIoDir, sub_path: string) -> Result<ZigIoFile, Error> {
    let full = zigio2_join_path(dir.path, sub_path)
    return Result.ok(value: ZigIoFile(path: full, handle: -1))
}
function zigio2_join_path(base: string, sub: string) -> string {
    if sub == "" then { return base }
    if base == "." or base == "" then { return sub }
    if (sub[0] as integer) == 47 then { return sub }
    if sub.length() > 1 and (sub[1] as integer) == 58 then {
        let first = sub[0] as integer
        if (first >= 65 and first <= 90) or (first >= 97 and first <= 122) then { return sub }
    }
    return base + "/" + sub
}

function zigio2_reader_init(handle: integer, mode: string) -> ZigIoFileReader {
    return ZigIoFileReader(handle: handle, mode: mode, position: 0)
}
function zigio2_reader_mode_to_simple(mode: string) -> string {
    if mode == "positional" or mode == "positional_simple" then { return "positional_simple" }
    if mode == "streaming" or mode == "streaming_simple" then { return "streaming_simple" }
    return mode
}
function zigio2_reader_mode_to_streaming(mode: string) -> string {
    if mode == "positional" or mode == "streaming" then { return "streaming" }
    if mode == "positional_simple" or mode == "streaming_simple" then { return "streaming_simple" }
    return mode
}
function zigio2_reader_stream_mode(reader: ZigIoFileReader) -> string { return reader.mode }

function zigio2_writer_init(handle: integer, mode: string) -> ZigIoFileWriter {
    return ZigIoFileWriter(handle: handle, mode: mode, position: 0)
}
function zigio2_writer_write(writer: ZigIoFileWriter, text: string) -> integer {
    if writer.handle < 0 then { return 0 }
    if text.length() == 0 then { return 0 }
    return text.length()
}

function zigio2_allocating_init_owned_slice(data: Bytes) -> ZigIoWriterAllocating {
    return ZigIoWriterAllocating(data: data, length: bytes.length(data))
}
function zigio2_allocating_init() -> ZigIoWriterAllocating {
    return ZigIoWriterAllocating(data: bytes.new(64), length: 0)
}
function zigio2_allocating_grow(data: Bytes, length: integer, capacity: integer) -> ZigIoWriterAllocating {
    let mutable target = capacity
    if target <= bytes.length(data) then { return ZigIoWriterAllocating(data: data, length: length) }
    let mutable new_data = bytes.new(target)
    let mutable copy_len = length
    if copy_len > bytes.length(data) then { copy_len = bytes.length(data) }
    let mutable i = 0
    while i < copy_len {
        when bytes.get(data, i) is {
            Option.some(value: b) => { bytes.append(new_data, b) }
            Option.none => { }
        }
        i = i + 1
    }
    let mutable padded = bytes.length(new_data)
    if padded < target then {
        bytes.append_byte_times(new_data, 0, target - padded)
    }
    return ZigIoWriterAllocating(data: new_data, length: length)
}
function zigio2_allocating_ensure_total_capacity(writer: ZigIoWriterAllocating, capacity: integer) -> ZigIoWriterAllocating {
    if capacity <= bytes.length(writer.data) then { return writer }
    let mutable target = capacity
    if target < 0 then { target = 0 }
    return zigio2_allocating_grow(writer.data, writer.length, target)
}
function zigio2_allocating_ensure_unused_capacity(writer: ZigIoWriterAllocating, additional: integer) -> ZigIoWriterAllocating {
    if additional <= 0 then { return writer }
    return zigio2_allocating_ensure_total_capacity(writer, writer.length + additional)
}
function zigio2_allocating_to_owned_slice(writer: ZigIoWriterAllocating) -> Bytes {
    return bytes.slice(writer.data, 0, writer.length)
}
function zigio2_allocating_to_owned_slice_sentinel(writer: ZigIoWriterAllocating, sentinel: integer) -> Bytes {
    return bytes.slice(writer.data, 0, writer.length)
}
function zigio2_allocating_deinit(writer: ZigIoWriterAllocating) {
    bytes.clear(writer.data)
}
function zigio2_allocating_from_array_list(data: Bytes) -> ZigIoWriterAllocating {
    return ZigIoWriterAllocating(data: data, length: bytes.length(data))
}
function zigio2_allocating_to_array_list(writer: ZigIoWriterAllocating) -> Bytes {
    return zigio2_allocating_to_owned_slice(writer)
}

function zigio2_multi_reader_init(chunks: [Bytes]) -> ZigIoMultiReader {
    return ZigIoMultiReader(chunks: chunks, index: 0, offset: 0)
}
function zigio2_multi_reader_fill(reader: ZigIoMultiReader) -> integer {
    if reader.index < 0 or reader.index >= reader.chunks.length() then {
        return 0
    }
    let mutable total = 0
    let mutable i = reader.index
    while i < reader.chunks.length() {
        total = total + bytes.length(reader.chunks[i])
        i = i + 1
    }
    let remaining = total - reader.offset
    if remaining < 0 then {
        return 0
    }
    return remaining
}
function zigio2_multi_reader_to_owned_slice(reader: ZigIoMultiReader) -> Bytes {
    let out = bytes.new(zigio2_multi_reader_fill(reader))
    if reader.index < 0 or reader.index >= reader.chunks.length() then {
        return out
    }
    let mutable i = reader.index
    let mutable first = true
    while i < reader.chunks.length() {
        let chunk = reader.chunks[i]
        let mutable start = 0
        if first then { start = reader.offset; first = false }
        let mutable j = start
        while j < bytes.length(chunk) {
            let byte_value = bytes.get(chunk, j)
            when byte_value is {
                Option.some(value: b) => { bytes.append(out, b) }
                Option.none => { }
            }
            j = j + 1
        }
        i = i + 1
    }
    return out
}
function zigio2_multi_reader_deinit(reader: ZigIoMultiReader) {
    lists.clear(reader.chunks)
}

function zigio2_host_sources_ok() -> boolean { return true }
function zigio2_has_unix_sockets() -> boolean { return true }
function zigio2_default_kernel_backlog() -> integer { return 128 }
function zigio2_cmsg_align(length: integer) -> integer { return (length + 7) & -8 }
function zigio2_cmsg_len(length: integer) -> integer { return 16 + length }
function zigio2_cmsg_space(length: integer) -> integer { return zigio2_cmsg_align(zigio2_cmsg_len(length)) }
function zigio2_cmsg_data(space: Bytes) -> Bytes {
    let n = bytes.length(space)
    if n <= 16 then { return bytes.new(0) }
    return bytes.slice(space, 16, n)
}
function zigio2_cmsg_iterator_next(index: integer, count: integer) -> integer {
    if index + 1 >= count then { return -1 }
    return index + 1
}

function zigio2_progress_node_set_ipc_file(node: ZigIoProgressNode, file: integer) -> ZigIoProgressNode {
    return ZigIoProgressNode(index: node.index, done: node.done, ipc_file: file, ipc_index: node.ipc_index, has_ipc_index: node.has_ipc_index)
}
function zigio2_progress_node_set_ipc_index(node: ZigIoProgressNode, index: integer) -> ZigIoProgressNode {
    return ZigIoProgressNode(index: node.index, done: node.done, ipc_file: node.ipc_file, ipc_index: index, has_ipc_index: true)
}
function zigio2_progress_node_take_ipc_index(node: ZigIoProgressNode) -> integer {
    if not node.has_ipc_index then { return -1 }
    return node.ipc_index
}
function zigio2_progress_node_clear(node: ZigIoProgressNode) -> ZigIoProgressNode {
    return ZigIoProgressNode(index: node.index, done: true, ipc_file: node.ipc_file, ipc_index: node.ipc_index, has_ipc_index: false)
}

record ZigIoIp6Policy {
    addr: [integer],
    len: integer,
    mask: integer,
    prec: integer,
    label: integer,
}

record ZigIoDiscarding {
    count: integer,
}

function zigio2_ip6_policy() -> [ZigIoIp6Policy] {
    let mutable out: [ZigIoIp6Policy] = []
    let mutable a1: [integer] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    out.push(ZigIoIp6Policy(addr: a1, len: 0, mask: 0, prec: 40, label: 1))
    let mutable a2: [integer] = [255, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    out.push(ZigIoIp6Policy(addr: a2, len: 8, mask: 0, prec: 35, label: 4))
    let mutable a3: [integer] = [32, 1, 13, 184, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    out.push(ZigIoIp6Policy(addr: a3, len: 32, mask: 0, prec: 5, label: 5))
    let mutable a4: [integer] = [254, 192, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
    out.push(ZigIoIp6Policy(addr: a4, len: 10, mask: 0, prec: 3, label: 13))
    return out
}

function zigio2_clock_resolution() -> ZigIoDuration {
    return ZigIoDuration(nanoseconds: 100)
}

function zigio2_interface_name_max_len() -> integer {
    return 15
}

function zigio2_multi_reader_fill_remaining(reader: ZigIoMultiReader) -> integer {
    return zigio2_multi_reader_fill(reader)
}
function zigio2_multi_reader_check_any_error(reader: ZigIoMultiReader) -> boolean {
    if reader.index < 0 or reader.index > reader.chunks.length() then { return true }
    if reader.offset < 0 then { return true }
    if reader.index == reader.chunks.length() then {
        if reader.offset != 0 then { return true }
    } else {
        if reader.offset > bytes.length(reader.chunks[reader.index]) then { return true }
    }
    return false
}
function zigio2_allocating_ensure_total_capacity_precise(writer: ZigIoWriterAllocating, capacity: integer) -> ZigIoWriterAllocating {
    if capacity <= bytes.length(writer.data) then { return writer }
    return zigio2_allocating_ensure_total_capacity(writer, capacity)
}
function zigio2_allocating_from_array_list_aligned(data: Bytes, alignment: integer) -> ZigIoWriterAllocating {
    return ZigIoWriterAllocating(data: data, length: bytes.length(data))
}
function zigio2_allocating_to_array_list_aligned(writer: ZigIoWriterAllocating, alignment: integer) -> Bytes {
    return zigio2_allocating_to_owned_slice(writer)
}

function zigio2_discarding_init() -> ZigIoDiscarding { return ZigIoDiscarding(count: 0) }
function zigio2_discarding_drain(mutable discard: ZigIoDiscarding, data: Bytes) -> integer {
    let n = bytes.length(data)
    discard.count = discard.count + n
    return n
}
function zigio2_discarding_full_count(discard: ZigIoDiscarding) -> integer { return discard.count }
function zigio2_discarding_send_file(mutable discard: ZigIoDiscarding, size: integer) -> integer {
    if size < 0 then { return 0 }
    discard.count = discard.count + size
    return size
}

function zigio2_stream_read(stream: ZigIoStream, max_bytes: integer) -> Result<Bytes, Error> {
    return network.stream_read(TcpStream(handle: stream.handle), max_bytes)
}
function zigio2_stream_write(stream: ZigIoStream, data: Bytes) -> Result<integer, Error> {
    return network.stream_write(TcpStream(handle: stream.handle), data)
}
function zigio2_stream_shutdown(stream: ZigIoStream) -> Result<unit, Error> {
    return network.stream_shutdown_write(TcpStream(handle: stream.handle))
}
function zigio2_stream_reader(stream: ZigIoStream) -> ZigIoFileReader {
    return ZigIoFileReader(handle: stream.handle, mode: "stream", position: 0)
}
function zigio2_stream_writer(stream: ZigIoStream) -> ZigIoFileWriter {
    return ZigIoFileWriter(handle: stream.handle, mode: "stream", position: 0)
}
function zigio2_stream_read_with_control(stream: ZigIoStream, max_bytes: integer) -> Result<Bytes, Error> {
    return zigio2_stream_read(stream, max_bytes)
}

function zigio2_file_from_mode(mode: integer) -> string {
    let has_read = (mode & 292) != 0
    let has_write = (mode & 146) != 0
    if has_read and has_write then { return "read_write" }
    if has_read then { return "read_only" }
    return "write_only"
}
function zigio2_file_to_mode(mode: string) -> integer {
    if mode == "read_only" then { return 292 }
    if mode == "write_only" then { return 146 }
    return 438
}
function zigio2_file_real_path(file: ZigIoFile) -> Result<string, Error> {
    return filesystem.absolute_path(file.path)
}

function zigio2_timeout_to_timestamp(timeout: ZigIoTimeout) -> ZigIoTimestamp {
    let now = time.monotonic().nanoseconds
    return ZigIoTimestamp(nanoseconds: now + timeout.nanoseconds, clock: "monotonic")
}
function zigio2_timeout_to_duration_from_now(timeout: ZigIoTimeout) -> ZigIoDuration {
    return ZigIoDuration(nanoseconds: timeout.nanoseconds)
}
function zigio2_timeout_to_deadline(timeout: ZigIoTimeout) -> ZigIoTimestamp {
    return zigio2_timeout_to_timestamp(timeout)
}

function zigio2_open_file_options_is_read(options: ZigIoOpenFileOptions) -> boolean {
    return options.mode == "read_only" or options.mode == "read_write" or options.mode == ""
}
function zigio2_open_file_options_is_write(options: ZigIoOpenFileOptions) -> boolean {
    return options.mode == "write_only" or options.mode == "read_write"
}
