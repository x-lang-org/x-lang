// Copyright 2011 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/syscall/types_windows.go
module syscall

import unsafe

// Windows errors.
export const ERROR_FILE_NOT_FOUND: Errno = 2

export const ERROR_PATH_NOT_FOUND: Errno = 3

export const ERROR_ACCESS_DENIED: Errno = 5

export const ERROR_NO_MORE_FILES: Errno = 18

export const ERROR_HANDLE_EOF: Errno = 38

export const ERROR_NETNAME_DELETED: Errno = 64

export const ERROR_FILE_EXISTS: Errno = 80

export const ERROR_BROKEN_PIPE: Errno = 109

export const ERROR_BUFFER_OVERFLOW: Errno = 111

export const ERROR_INSUFFICIENT_BUFFER: Errno = 122

export const ERROR_MOD_NOT_FOUND: Errno = 126

export const ERROR_PROC_NOT_FOUND: Errno = 127

export const ERROR_DIR_NOT_EMPTY: Errno = 145

export const ERROR_ALREADY_EXISTS: Errno = 183

export const ERROR_ENVVAR_NOT_FOUND: Errno = 203

export const ERROR_MORE_DATA: Errno = 234

export const ERROR_OPERATION_ABORTED: Errno = 995

export const ERROR_IO_PENDING: Errno = 997

export const ERROR_NOT_FOUND: Errno = 1168

export const ERROR_PRIVILEGE_NOT_HELD: Errno = 1314

export const WSAEACCES: Errno = 10013

export const WSAENOPROTOOPT: Errno = 10042

export const WSAECONNABORTED: Errno = 10053

export const WSAECONNRESET: Errno = 10054

const ERROR_INVALID_PARAMETER: Errno = 87

// Invented values to support what package os expects.
export const O_RDONLY = 0x00000

export const O_WRONLY = 0x00001

export const O_RDWR = 0x00002

export const O_CREAT = 0x00040

export const O_EXCL = 0x00080

export const O_NOCTTY = 0x00100

export const O_TRUNC = 0x00200

export const O_NONBLOCK = 0x00800

export const O_APPEND = 0x00400

export const O_SYNC = 0x01000

export const O_ASYNC = 0x02000

const O_DIRECTORY = 0x04000

export const O_CLOEXEC = 0x80000

const O_NOFOLLOW_ANY = 0x200000000

const O_WRITE_ATTRS = 0x800000000

// More invented values for signals
export const SIGHUP = 0x1 as Signal

export const SIGINT = 0x2 as Signal

export const SIGQUIT = 0x3 as Signal

export const SIGILL = 0x4 as Signal

export const SIGTRAP = 0x5 as Signal

export const SIGABRT = 0x6 as Signal

export const SIGBUS = 0x7 as Signal

export const SIGFPE = 0x8 as Signal

export const SIGKILL = 0x9 as Signal

export const SIGSEGV = 0xb as Signal

export const SIGPIPE = 0xd as Signal

export const SIGALRM = 0xe as Signal

export const SIGTERM = 0xf as Signal

let signals = ([string; 16]) { "", "hangup", "interrupt", "quit", "illegal instruction", "trace/breakpoint trap", "aborted", "bus error", "floating point exception", "killed", "user defined signal 1", "segmentation fault", "user defined signal 2", "broken pipe", "alarm clock", "terminated" }

const FILE_FLAGS_MASK = 0xFFF00000

const VALID_FILE_FLAGS_MASK = FILE_FLAG_OPEN_REPARSE_POINT | FILE_FLAG_BACKUP_SEMANTICS | FILE_FLAG_OVERLAPPED | FILE_FLAG_OPEN_NO_RECALL | FILE_FLAG_SESSION_AWARE | FILE_FLAG_POSIX_SEMANTICS | FILE_FLAG_DELETE_ON_CLOSE | FILE_FLAG_SEQUENTIAL_SCAN | FILE_FLAG_NO_BUFFERING | FILE_FLAG_RANDOM_ACCESS | FILE_FLAG_WRITE_THROUGH

export const GENERIC_READ = 0x80000000

export const GENERIC_WRITE = 0x40000000

export const GENERIC_EXECUTE = 0x20000000

export const GENERIC_ALL = 0x10000000

export const FILE_LIST_DIRECTORY = 0x00000001

export const FILE_APPEND_DATA = 0x00000004

const FILE_WRITE_EA = 0x00000010

export const FILE_WRITE_ATTRIBUTES = 0x00000100

export const FILE_SHARE_READ = 0x00000001

export const FILE_SHARE_WRITE = 0x00000002

export const FILE_SHARE_DELETE = 0x00000004

export const FILE_ATTRIBUTE_READONLY = 0x00000001

export const FILE_ATTRIBUTE_HIDDEN = 0x00000002

export const FILE_ATTRIBUTE_SYSTEM = 0x00000004

export const FILE_ATTRIBUTE_DIRECTORY = 0x00000010

export const FILE_ATTRIBUTE_ARCHIVE = 0x00000020

export const FILE_ATTRIBUTE_NORMAL = 0x00000080

export const FILE_ATTRIBUTE_REPARSE_POINT = 0x00000400

export const INVALID_FILE_ATTRIBUTES = 0xffffffff

export const CREATE_NEW = 1

export const CREATE_ALWAYS = 2

export const OPEN_EXISTING = 3

export const OPEN_ALWAYS = 4

export const TRUNCATE_EXISTING = 5

// The following flags are supported by `open`
// and exported in [golang.org/x/sys/windows].
const FILE_FLAG_OPEN_NO_RECALL = 0x00100000

export const FILE_FLAG_OPEN_REPARSE_POINT = 0x00200000

const FILE_FLAG_SESSION_AWARE = 0x00800000

const FILE_FLAG_POSIX_SEMANTICS = 0x01000000

export const FILE_FLAG_BACKUP_SEMANTICS = 0x02000000

const FILE_FLAG_DELETE_ON_CLOSE = 0x04000000

const FILE_FLAG_SEQUENTIAL_SCAN = 0x08000000

const FILE_FLAG_RANDOM_ACCESS = 0x10000000

const FILE_FLAG_NO_BUFFERING = 0x20000000

export const FILE_FLAG_OVERLAPPED = 0x40000000

const FILE_FLAG_WRITE_THROUGH = 0x80000000

export const HANDLE_FLAG_INHERIT = 0x00000001

export const STARTF_USESTDHANDLES = 0x00000100

export const STARTF_USESHOWWINDOW = 0x00000001

export const DUPLICATE_CLOSE_SOURCE = 0x00000001

export const DUPLICATE_SAME_ACCESS = 0x00000002

export const STD_INPUT_HANDLE = -10

export const STD_OUTPUT_HANDLE = -11

export const STD_ERROR_HANDLE = -12

export const FILE_BEGIN = 0

export const FILE_CURRENT = 1

export const FILE_END = 2

export const LANG_ENGLISH = 0x09

export const SUBLANG_ENGLISH_US = 0x01

export const FORMAT_MESSAGE_ALLOCATE_BUFFER = 256

export const FORMAT_MESSAGE_IGNORE_INSERTS = 512

export const FORMAT_MESSAGE_FROM_STRING = 1024

export const FORMAT_MESSAGE_FROM_HMODULE = 2048

export const FORMAT_MESSAGE_FROM_SYSTEM = 4096

export const FORMAT_MESSAGE_ARGUMENT_ARRAY = 8192

export const FORMAT_MESSAGE_MAX_WIDTH_MASK = 255

export const MAX_PATH = 260

export const MAX_LONG_PATH = 32768

export const MAX_COMPUTERNAME_LENGTH = 15

export const TIME_ZONE_ID_UNKNOWN = 0

export const TIME_ZONE_ID_STANDARD = 1

export const TIME_ZONE_ID_DAYLIGHT = 2

export const IGNORE = 0

export const INFINITE = 0xffffffff

export const WAIT_TIMEOUT = 258

export const WAIT_ABANDONED = 0x00000080

export const WAIT_OBJECT_0 = 0x00000000

export const WAIT_FAILED = 0xFFFFFFFF

export const CREATE_NEW_PROCESS_GROUP = 0x00000200

export const CREATE_UNICODE_ENVIRONMENT = 0x00000400

export const PROCESS_TERMINATE = 1

export const PROCESS_QUERY_INFORMATION = 0x00000400

export const SYNCHRONIZE = 0x00100000

export const PAGE_READONLY = 0x02

export const PAGE_READWRITE = 0x04

export const PAGE_WRITECOPY = 0x08

export const PAGE_EXECUTE_READ = 0x20

export const PAGE_EXECUTE_READWRITE = 0x40

export const PAGE_EXECUTE_WRITECOPY = 0x80

export const FILE_MAP_COPY = 0x01

export const FILE_MAP_WRITE = 0x02

export const FILE_MAP_READ = 0x04

export const FILE_MAP_EXECUTE = 0x20

export const CTRL_C_EVENT = 0

export const CTRL_BREAK_EVENT = 1

export const CTRL_CLOSE_EVENT = 2

export const CTRL_LOGOFF_EVENT = 5

export const CTRL_SHUTDOWN_EVENT = 6

// flags for CreateToolhelp32Snapshot
export const TH32_CS_SNAPHEAPLIST = 0x01

export const TH32_CS_SNAPPROCESS = 0x02

export const TH32_CS_SNAPTHREAD = 0x04

export const TH32_CS_SNAPMODULE = 0x08

export const TH32_CS_SNAPMODULE32 = 0x10

export const TH32_CS_SNAPALL = TH32_CS_SNAPHEAPLIST | TH32_CS_SNAPMODULE | TH32_CS_SNAPPROCESS | TH32_CS_SNAPTHREAD

export const TH32_CS_INHERIT = 0x80000000

// do not reorder
export const FILE_NOTIFY_CHANGE_FILE_NAME = 1

export const FILE_NOTIFY_CHANGE_DIR_NAME = 2

export const FILE_NOTIFY_CHANGE_ATTRIBUTES = 4

export const FILE_NOTIFY_CHANGE_SIZE = 8

export const FILE_NOTIFY_CHANGE_LAST_WRITE = 16

export const FILE_NOTIFY_CHANGE_LAST_ACCESS = 32

export const FILE_NOTIFY_CHANGE_CREATION = 64

// do not reorder
export const FILE_ACTION_ADDED = 1

export const FILE_ACTION_REMOVED = 2

export const FILE_ACTION_MODIFIED = 3

export const FILE_ACTION_RENAMED_OLD_NAME = 4

export const FILE_ACTION_RENAMED_NEW_NAME = 5

// wincrypt.h
export const PROV_RSA_FULL = 1

export const PROV_RSA_SIG = 2

export const PROV_DSS = 3

export const PROV_FORTEZZA = 4

export const PROV_MS_EXCHANGE = 5

export const PROV_SSL = 6

export const PROV_RSA_SCHANNEL = 12

export const PROV_DSS_DH = 13

export const PROV_EC_ECDSA_SIG = 14

export const PROV_EC_ECNRA_SIG = 15

export const PROV_EC_ECDSA_FULL = 16

export const PROV_EC_ECNRA_FULL = 17

export const PROV_DH_SCHANNEL = 18

export const PROV_SPYRUS_LYNKS = 20

export const PROV_RNG = 21

export const PROV_INTEL_SEC = 22

export const PROV_REPLACE_OWF = 23

export const PROV_RSA_AES = 24

export const CRYPT_VERIFYCONTEXT = 0xF0000000

export const CRYPT_NEWKEYSET = 0x00000008

export const CRYPT_DELETEKEYSET = 0x00000010

export const CRYPT_MACHINE_KEYSET = 0x00000020

export const CRYPT_SILENT = 0x00000040

export const CRYPT_DEFAULT_CONTAINER_OPTIONAL = 0x00000080

export const USAGE_MATCH_TYPE_AND = 0

export const USAGE_MATCH_TYPE_OR = 1

export const X509_ASN_ENCODING = 0x00000001

export const PKCS_7_ASN_ENCODING = 0x00010000

export const CERT_STORE_PROV_MEMORY = 2

export const CERT_STORE_ADD_ALWAYS = 4

export const CERT_STORE_DEFER_CLOSE_UNTIL_LAST_FREE_FLAG = 0x00000004

export const CERT_TRUST_NO_ERROR = 0x00000000

export const CERT_TRUST_IS_NOT_TIME_VALID = 0x00000001

export const CERT_TRUST_IS_REVOKED = 0x00000004

export const CERT_TRUST_IS_NOT_SIGNATURE_VALID = 0x00000008

export const CERT_TRUST_IS_NOT_VALID_FOR_USAGE = 0x00000010

export const CERT_TRUST_IS_UNTRUSTED_ROOT = 0x00000020

export const CERT_TRUST_REVOCATION_STATUS_UNKNOWN = 0x00000040

export const CERT_TRUST_IS_CYCLIC = 0x00000080

export const CERT_TRUST_INVALID_EXTENSION = 0x00000100

export const CERT_TRUST_INVALID_POLICY_CONSTRAINTS = 0x00000200

export const CERT_TRUST_INVALID_BASIC_CONSTRAINTS = 0x00000400

export const CERT_TRUST_INVALID_NAME_CONSTRAINTS = 0x00000800

export const CERT_TRUST_HAS_NOT_SUPPORTED_NAME_CONSTRAINT = 0x00001000

export const CERT_TRUST_HAS_NOT_DEFINED_NAME_CONSTRAINT = 0x00002000

export const CERT_TRUST_HAS_NOT_PERMITTED_NAME_CONSTRAINT = 0x00004000

export const CERT_TRUST_HAS_EXCLUDED_NAME_CONSTRAINT = 0x00008000

export const CERT_TRUST_IS_OFFLINE_REVOCATION = 0x01000000

export const CERT_TRUST_NO_ISSUANCE_CHAIN_POLICY = 0x02000000

export const CERT_TRUST_IS_EXPLICIT_DISTRUST = 0x04000000

export const CERT_TRUST_HAS_NOT_SUPPORTED_CRITICAL_EXT = 0x08000000

export const CERT_CHAIN_POLICY_BASE = 1

export const CERT_CHAIN_POLICY_AUTHENTICODE = 2

export const CERT_CHAIN_POLICY_AUTHENTICODE_TS = 3

export const CERT_CHAIN_POLICY_SSL = 4

export const CERT_CHAIN_POLICY_BASIC_CONSTRAINTS = 5

export const CERT_CHAIN_POLICY_NT_AUTH = 6

export const CERT_CHAIN_POLICY_MICROSOFT_ROOT = 7

export const CERT_CHAIN_POLICY_EV = 8

export const CERT_E_EXPIRED = 0x800B0101

export const CERT_E_ROLE = 0x800B0103

export const CERT_E_PURPOSE = 0x800B0106

export const CERT_E_UNTRUSTEDROOT = 0x800B0109

export const CERT_E_CN_NO_MATCH = 0x800B010F

export const AUTHTYPE_CLIENT = 1

export const AUTHTYPE_SERVER = 2

//go:linkname oid_pkix_kp_server_auth syscall.OID_PKIX_KP_SERVER_AUTH
export let oid_pkix_kp_server_auth = "1.3.6.1.5.5.7.3.1\x00" as [byte]

//go:linkname oid_server_gated_crypto syscall.OID_SERVER_GATED_CRYPTO
export let oid_server_gated_crypto = "1.3.6.1.4.1.311.10.3.3\x00" as [byte]

//go:linkname oid_sgc_netscape syscall.OID_SGC_NETSCAPE
export let oid_sgc_netscape = "2.16.840.1.113730.4.1\x00" as [byte]

// Pointer represents a pointer to an arbitrary Windows type.
// Pointer-typed fields may point to one of many different types. It's
// up to the caller to provide a pointer to the appropriate type, cast
// to Pointer. The caller must obey the unsafe.Pointer rules while
// doing so.
export type Pointer = &struct {}

// Invented values to support what package os expects.
export struct Timeval {
    export sec: int32,
    export usec: int32,
}

export function (tv: &Timeval).nanoseconds() -> int64 {
    return ((tv.sec as int64) * 1e6 + (tv.usec as int64)) * 1e3
}

//go:linkname nsec_to_timeval syscall.NsecToTimeval
export function nsec_to_timeval(nsec: int64) -> Timeval {
    let mutable tv = Timeval {}
    tv.sec = (nsec / 1e9) as int32
    tv.usec = (nsec % 1e9 / 1e3) as int32
    return tv
}

export struct SecurityAttributes {
    export length: uint32,
    export security_descriptor: uintptr,
    export inherit_handle: uint32,
}

export struct Overlapped {
    export internal: uintptr,
    export internal_high: uintptr,
    export offset: uint32,
    export offset_high: uint32,
    export h_event: Handle,
}

export struct FileNotifyInformation {
    export next_entry_offset: uint32,
    export action: uint32,
    export file_name_length: uint32,
    export file_name: uint16,
}

export struct Filetime {
    export low_date_time: uint32,
    export high_date_time: uint32,
}

// Filetime.nanoseconds returns Filetime ft in nanoseconds
// since Epoch (00:00:00 UTC, January 1, 1970).
export function (ft: &Filetime).nanoseconds() -> int64 {
    let mutable nsec = ((ft.high_date_time as int64) << 32) + (ft.low_date_time as int64)
    nsec -= 116444736000000000
    nsec *= 100
    return nsec
}

//go:linkname nsec_to_filetime syscall.NsecToFiletime
export function nsec_to_filetime(mutable nsec: int64) -> Filetime {
    let mutable ft = Filetime {}
    nsec /= 100
    nsec += 116444736000000000
    ft.low_date_time = (nsec & 0xffffffff) as uint32
    ft.high_date_time = ((nsec >> 32) & 0xffffffff) as uint32
    return ft
}

export struct Win32finddata {
    export file_attributes: uint32,
    export creation_time: Filetime,
    export last_access_time: Filetime,
    export last_write_time: Filetime,
    export file_size_high: uint32,
    export file_size_low: uint32,
    export reserved0: uint32,
    export reserved1: uint32,
    export file_name: [uint16; MAX_PATH - 1],
    export alternate_file_name: [uint16; 13],
}

// This is the actual system call structure.
// Win32finddata is what we committed to in Go 1.
struct Win32finddata1 {
    export file_attributes: uint32,
    export creation_time: Filetime,
    export last_access_time: Filetime,
    export last_write_time: Filetime,
    export file_size_high: uint32,
    export file_size_low: uint32,
    export reserved0: uint32,
    export reserved1: uint32,
    export file_name: [uint16; MAX_PATH],
    export alternate_file_name: [uint16; 14],
}

//go:linkname copy_find_data syscall.copyFindData
function copy_find_data(mutable dst: &Win32finddata, src: &Win32finddata1) {
    dst.file_attributes = src.file_attributes
    dst.creation_time = src.creation_time
    dst.last_access_time = src.last_access_time
    dst.last_write_time = src.last_write_time
    dst.file_size_high = src.file_size_high
    dst.file_size_low = src.file_size_low
    dst.reserved0 = src.reserved0
    dst.reserved1 = src.reserved1
    dst.file_name[..].copy_from(src.file_name[..])
    dst.alternate_file_name[..].copy_from(src.alternate_file_name[..])
}

export struct ByHandleFileInformation {
    export file_attributes: uint32,
    export creation_time: Filetime,
    export last_access_time: Filetime,
    export last_write_time: Filetime,
    export volume_serial_number: uint32,
    export file_size_high: uint32,
    export file_size_low: uint32,
    export number_of_links: uint32,
    export file_index_high: uint32,
    export file_index_low: uint32,
}

export const GET_FILE_EX_INFO_STANDARD = 0

export const GET_FILE_EX_MAX_INFO_LEVEL = 1

export struct Win32FileAttributeData {
    export file_attributes: uint32,
    export creation_time: Filetime,
    export last_access_time: Filetime,
    export last_write_time: Filetime,
    export file_size_high: uint32,
    export file_size_low: uint32,
}

// winuser.h
export const SW_HIDE = 0

export const SW_NORMAL = 1

export const SW_SHOWNORMAL = 1

export const SW_SHOWMINIMIZED = 2

export const SW_SHOWMAXIMIZED = 3

export const SW_MAXIMIZE = 3

export const SW_SHOWNOACTIVATE = 4

export const SW_SHOW = 5

export const SW_MINIMIZE = 6

export const SW_SHOWMINNOACTIVE = 7

export const SW_SHOWNA = 8

export const SW_RESTORE = 9

export const SW_SHOWDEFAULT = 10

export const SW_FORCEMINIMIZE = 11

export struct StartupInfo {
    export cb: uint32,
    _pad0: &uint16,
    export desktop: &uint16,
    export title: &uint16,
    export x: uint32,
    export y: uint32,
    export x_size: uint32,
    export y_size: uint32,
    export x_count_chars: uint32,
    export y_count_chars: uint32,
    export fill_attribute: uint32,
    export flags: uint32,
    export show_window: uint16,
    _uint16_1: uint16,
    _pad2: &byte,
    export std_input: Handle,
    export std_output: Handle,
    export std_err: Handle,
}

// PROC_THREAD_ATTRIBUTE_LIST is a placeholder type to represent a the opaque PROC_THREAD_ATTRIBUTE_LIST.
// Manipulate this type only through `ProcThreadAttributeListContainer` to ensure proper handling of the
// underlying memory. See https://g.dev/issue/73170.
struct PROC_THREAD_ATTRIBUTE_LIST {}

struct ProcThreadAttributeListContainer {
    data: &PROC_THREAD_ATTRIBUTE_LIST,
    pointers: [unsafe::Pointer],
}

const PROC_THREAD_ATTRIBUTE_PARENT_PROCESS = 0x00020000

const PROC_THREAD_ATTRIBUTE_HANDLE_LIST = 0x00020002

struct STARTUPINFOEXW {
    export startup_info: StartupInfo,
    export proc_thread_attribute_list: &PROC_THREAD_ATTRIBUTE_LIST,
}

const EXTENDED_STARTUPINFO_PRESENT = 0x00080000

export struct ProcessInformation {
    export process: Handle,
    export thread: Handle,
    export process_id: uint32,
    export thread_id: uint32,
}

export struct ProcessEntry32 {
    export size: uint32,
    export usage: uint32,
    export process_id: uint32,
    export default_heap_id: uintptr,
    export module_id: uint32,
    export threads: uint32,
    export parent_process_id: uint32,
    export pri_class_base: int32,
    export flags: uint32,
    export exe_file: [uint16; MAX_PATH],
}

export struct Systemtime {
    export year: uint16,
    export month: uint16,
    export day_of_week: uint16,
    export day: uint16,
    export hour: uint16,
    export minute: uint16,
    export second: uint16,
    export milliseconds: uint16,
}

export struct Timezoneinformation {
    export bias: int32,
    export standard_name: [uint16; 32],
    export standard_date: Systemtime,
    export standard_bias: int32,
    export daylight_name: [uint16; 32],
    export daylight_date: Systemtime,
    export daylight_bias: int32,
}

export const AF_UNSPEC = 0

export const AF_UNIX = 1

export const AF_INET = 2

export const AF_INET6 = 23

export const AF_NETBIOS = 17

export const SOCK_STREAM = 1

export const SOCK_DGRAM = 2

export const SOCK_RAW = 3

export const SOCK_SEQPACKET = 5

export const IPPROTO_IP = 0

export const IPPROTO_IPV6 = 0x29

export const IPPROTO_TCP = 6

export const IPPROTO_UDP = 17

export const SOL_SOCKET = 0xffff

export const SO_REUSEADDR = 4

export const SO_KEEPALIVE = 8

export const SO_DONTROUTE = 16

export const SO_BROADCAST = 32

export const SO_LINGER = 128

export const SO_RCVBUF = 0x1002

export const SO_SNDBUF = 0x1001

export const SO_UPDATE_ACCEPT_CONTEXT = 0x700b

export const SO_UPDATE_CONNECT_CONTEXT = 0x7010

export const IOC_OUT = 0x40000000

export const IOC_IN = 0x80000000

export const IOC_VENDOR = 0x18000000

export const IOC_INOUT = IOC_IN | IOC_OUT

export const IOC_WS2 = 0x08000000

export const SIO_GET_EXTENSION_FUNCTION_POINTER = IOC_INOUT | IOC_WS2 | 6

export const SIO_KEEPALIVE_VALS = IOC_IN | IOC_VENDOR | 4

export const SIO_UDP_CONNRESET = IOC_IN | IOC_VENDOR | 12

export const IP_TOS = 0x3

export const IP_TTL = 0x4

export const IP_MULTICAST_IF = 0x9

export const IP_MULTICAST_TTL = 0xa

export const IP_MULTICAST_LOOP = 0xb

export const IP_ADD_MEMBERSHIP = 0xc

export const IP_DROP_MEMBERSHIP = 0xd

export const IPV6_V6_ONLY = 0x1b

export const IPV6_UNICAST_HOPS = 0x4

export const IPV6_MULTICAST_IF = 0x9

export const IPV6_MULTICAST_HOPS = 0xa

export const IPV6_MULTICAST_LOOP = 0xb

export const IPV6_JOIN_GROUP = 0xc

export const IPV6_LEAVE_GROUP = 0xd

export const SOMAXCONN = 0x7fffffff

export const TCP_NODELAY = 1

export const SHUT_RD = 0

export const SHUT_WR = 1

export const SHUT_RDWR = 2

export const WSADESCRIPTION_LEN = 256

export const WSASYS_STATUS_LEN = 128

export struct WSABuf {
    export len: uint32,
    export buf: &byte,
}

export const S_IFMT = 0x1f000

export const S_IFIFO = 0x1000

export const S_IFCHR = 0x2000

export const S_IFDIR = 0x4000

export const S_IFBLK = 0x6000

export const S_IFREG = 0x8000

export const S_IFLNK = 0xa000

export const S_IFSOCK = 0xc000

export const S_ISUID = 0x800

export const S_ISGID = 0x400

export const S_ISVTX = 0x200

export const S_IRUSR = 0x100

export const S_IWRITE = 0x80

export const S_IWUSR = 0x80

export const S_IXUSR = 0x40

export const FILE_TYPE_CHAR = 0x0002

export const FILE_TYPE_DISK = 0x0001

export const FILE_TYPE_PIPE = 0x0003

export const FILE_TYPE_REMOTE = 0x8000

export const FILE_TYPE_UNKNOWN = 0x0000

export struct Hostent {
    export name: &byte,
    export aliases: &&byte,
    export addr_type: uint16,
    export length: uint16,
    export addr_list: &&byte,
}

export struct Protoent {
    export name: &byte,
    export aliases: &&byte,
    export proto: uint16,
}

export const DNS_TYPE_A = 0x0001

export const DNS_TYPE_NS = 0x0002

export const DNS_TYPE_MD = 0x0003

export const DNS_TYPE_MF = 0x0004

export const DNS_TYPE_CNAME = 0x0005

export const DNS_TYPE_SOA = 0x0006

export const DNS_TYPE_MB = 0x0007

export const DNS_TYPE_MG = 0x0008

export const DNS_TYPE_MR = 0x0009

export const DNS_TYPE_NULL = 0x000a

export const DNS_TYPE_WKS = 0x000b

export const DNS_TYPE_PTR = 0x000c

export const DNS_TYPE_HINFO = 0x000d

export const DNS_TYPE_MINFO = 0x000e

export const DNS_TYPE_MX = 0x000f

export const DNS_TYPE_TEXT = 0x0010

export const DNS_TYPE_RP = 0x0011

export const DNS_TYPE_AFSDB = 0x0012

export const DNS_TYPE_X25 = 0x0013

export const DNS_TYPE_ISDN = 0x0014

export const DNS_TYPE_RT = 0x0015

export const DNS_TYPE_NSAP = 0x0016

export const DNS_TYPE_NSAPPTR = 0x0017

export const DNS_TYPE_SIG = 0x0018

export const DNS_TYPE_KEY = 0x0019

export const DNS_TYPE_PX = 0x001a

export const DNS_TYPE_GPOS = 0x001b

export const DNS_TYPE_AAAA = 0x001c

export const DNS_TYPE_LOC = 0x001d

export const DNS_TYPE_NXT = 0x001e

export const DNS_TYPE_EID = 0x001f

export const DNS_TYPE_NIMLOC = 0x0020

export const DNS_TYPE_SRV = 0x0021

export const DNS_TYPE_ATMA = 0x0022

export const DNS_TYPE_NAPTR = 0x0023

export const DNS_TYPE_KX = 0x0024

export const DNS_TYPE_CERT = 0x0025

export const DNS_TYPE_A6 = 0x0026

export const DNS_TYPE_DNAME = 0x0027

export const DNS_TYPE_SINK = 0x0028

export const DNS_TYPE_OPT = 0x0029

export const DNS_TYPE_DS = 0x002B

export const DNS_TYPE_RRSIG = 0x002E

export const DNS_TYPE_NSEC = 0x002F

export const DNS_TYPE_DNSKEY = 0x0030

export const DNS_TYPE_DHCID = 0x0031

export const DNS_TYPE_UINFO = 0x0064

export const DNS_TYPE_UID = 0x0065

export const DNS_TYPE_GID = 0x0066

export const DNS_TYPE_UNSPEC = 0x0067

export const DNS_TYPE_ADDRS = 0x00f8

export const DNS_TYPE_TKEY = 0x00f9

export const DNS_TYPE_TSIG = 0x00fa

export const DNS_TYPE_IXFR = 0x00fb

export const DNS_TYPE_AXFR = 0x00fc

export const DNS_TYPE_MAILB = 0x00fd

export const DNS_TYPE_MAILA = 0x00fe

export const DNS_TYPE_ALL = 0x00ff

export const DNS_TYPE_ANY = 0x00ff

export const DNS_TYPE_WINS = 0xff01

export const DNS_TYPE_WINSR = 0xff02

export const DNS_TYPE_NBSTAT = 0xff01

export const DNS_INFO_NO_RECORDS = 0x251D

// flags inside DNSRecord.Dw
export const DNS_SECTION_QUESTION = 0x0000

export const DNS_SECTION_ANSWER = 0x0001

export const DNS_SECTION_AUTHORITY = 0x0002

export const DNS_SECTION_ADDITIONAL = 0x0003

export struct DNSSRVData {
    export target: &uint16,
    export priority: uint16,
    export weight: uint16,
    export port: uint16,
    export pad: uint16,
}

export struct DNSPTRData {
    export host: &uint16,
}

export struct DNSMXData {
    export name_exchange: &uint16,
    export preference: uint16,
    export pad: uint16,
}

export struct DNSTXTData {
    export string_count: uint16,
    export string_array: [&uint16; 1],
}

export struct DNSRecord {
    export next: &DNSRecord,
    export name: &uint16,
    export type: uint16,
    export length: uint16,
    export dw: uint32,
    export ttl: uint32,
    export reserved: uint32,
    export data: [byte; 40],
}

export const TF_DISCONNECT = 1

export const TF_REUSE_SOCKET = 2

export const TF_WRITE_BEHIND = 4

export const TF_USE_DEFAULT_WORKER = 0

export const TF_USE_SYSTEM_THREAD = 16

export const TF_USE_KERNEL_APC = 32

export struct TransmitFileBuffers {
    export head: uintptr,
    export head_length: uint32,
    export tail: uintptr,
    export tail_length: uint32,
}

export const IFF_UP = 1

export const IFF_BROADCAST = 2

export const IFF_LOOPBACK = 4

export const IFF_POINTTOPOINT = 8

export const IFF_MULTICAST = 16

export const SIO_GET_INTERFACE_LIST = 0x4004747F

export type SockaddrGen = [byte; 24]

export struct InterfaceInfo {
    export flags: uint32,
    export address: SockaddrGen,
    export broadcast_address: SockaddrGen,
    export netmask: SockaddrGen,
}

export struct IpAddressString {
    export string: [byte; 16],
}

export type IpMaskString = IpAddressString

export struct IpAddrString {
    export next: &IpAddrString,
    export ip_address: IpAddressString,
    export ip_mask: IpMaskString,
    export context: uint32,
}

export const MAX_ADAPTER_NAME_LENGTH = 256

export const MAX_ADAPTER_DESCRIPTION_LENGTH = 128

export const MAX_ADAPTER_ADDRESS_LENGTH = 8

export struct IpAdapterInfo {
    export next: &IpAdapterInfo,
    export combo_index: uint32,
    export adapter_name: [byte; MAX_ADAPTER_NAME_LENGTH + 4],
    export description: [byte; MAX_ADAPTER_DESCRIPTION_LENGTH + 4],
    export address_length: uint32,
    export address: [byte; MAX_ADAPTER_ADDRESS_LENGTH],
    export index: uint32,
    export type: uint32,
    export dhcp_enabled: uint32,
    export current_ip_address: &IpAddrString,
    export ip_address_list: IpAddrString,
    export gateway_list: IpAddrString,
    export dhcp_server: IpAddrString,
    export have_wins: boolean,
    export primary_wins_server: IpAddrString,
    export secondary_wins_server: IpAddrString,
    export lease_obtained: int64,
    export lease_expires: int64,
}

export const MAXLEN_PHYSADDR = 8

export const MAX_INTERFACE_NAME_LEN = 256

export const MAXLEN_IFDESCR = 256

export struct MibIfRow {
    export name: [uint16; MAX_INTERFACE_NAME_LEN],
    export index: uint32,
    export type: uint32,
    export mtu: uint32,
    export speed: uint32,
    export phys_addr_len: uint32,
    export phys_addr: [byte; MAXLEN_PHYSADDR],
    export admin_status: uint32,
    export oper_status: uint32,
    export last_change: uint32,
    export in_octets: uint32,
    export in_ucast_pkts: uint32,
    export in_n_ucast_pkts: uint32,
    export in_discards: uint32,
    export in_errors: uint32,
    export in_unknown_protos: uint32,
    export out_octets: uint32,
    export out_ucast_pkts: uint32,
    export out_n_ucast_pkts: uint32,
    export out_discards: uint32,
    export out_errors: uint32,
    export out_q_len: uint32,
    export descr_len: uint32,
    export descr: [byte; MAXLEN_IFDESCR],
}

export struct CertInfo {}

export struct CertContext {
    export encoding_type: uint32,
    export encoded_cert: &byte,
    export length: uint32,
    export cert_info: &CertInfo,
    export store: Handle,
}

export struct CertChainContext {
    export size: uint32,
    export trust_status: CertTrustStatus,
    export chain_count: uint32,
    export chains: &&CertSimpleChain,
    export lower_quality_chain_count: uint32,
    export lower_quality_chains: &&CertChainContext,
    export has_revocation_freshness_time: uint32,
    export revocation_freshness_time: uint32,
}

export struct CertTrustListInfo {}

export struct CertSimpleChain {
    export size: uint32,
    export trust_status: CertTrustStatus,
    export num_elements: uint32,
    export elements: &&CertChainElement,
    export trust_list_info: &CertTrustListInfo,
    export has_revocation_freshness_time: uint32,
    export revocation_freshness_time: uint32,
}

export struct CertChainElement {
    export size: uint32,
    export cert_context: &CertContext,
    export trust_status: CertTrustStatus,
    export revocation_info: &CertRevocationInfo,
    export issuance_usage: &CertEnhKeyUsage,
    export application_usage: &CertEnhKeyUsage,
    export extended_error_info: &uint16,
}

export struct CertRevocationCrlInfo {}

export struct CertRevocationInfo {
    export size: uint32,
    export revocation_result: uint32,
    export revocation_oid: &byte,
    export oid_specific_info: Pointer,
    export has_freshness_time: uint32,
    export freshness_time: uint32,
    export crl_info: &CertRevocationCrlInfo,
}

export struct CertTrustStatus {
    export error_status: uint32,
    export info_status: uint32,
}

export struct CertUsageMatch {
    export type: uint32,
    export usage: CertEnhKeyUsage,
}

export struct CertEnhKeyUsage {
    export length: uint32,
    export usage_identifiers: &&byte,
}

export struct CertChainPara {
    export size: uint32,
    export requested_usage: CertUsageMatch,
    export requsted_issuance_policy: CertUsageMatch,
    export url_retrieval_timeout: uint32,
    export check_revocation_freshness_time: uint32,
    export revocation_freshness_time: uint32,
    export cache_resync: &Filetime,
}

export struct CertChainPolicyPara {
    export size: uint32,
    export flags: uint32,
    export extra_policy_para: Pointer,
}

export struct SSLExtraCertChainPolicyPara {
    export size: uint32,
    export auth_type: uint32,
    export checks: uint32,
    export server_name: &uint16,
}

export struct CertChainPolicyStatus {
    export size: uint32,
    export error: uint32,
    export chain_index: uint32,
    export element_index: uint32,
    export extra_policy_status: Pointer,
}

// do not reorder
export const HKEY_CLASSES_ROOT = 2147483648

export const HKEY_CURRENT_USER = 2147483649

export const HKEY_LOCAL_MACHINE = 2147483650

export const HKEY_USERS = 2147483651

export const HKEY_PERFORMANCE_DATA = 2147483652

export const HKEY_CURRENT_CONFIG = 2147483653

export const HKEY_DYN_DATA = 2147483654

export const KEY_QUERY_VALUE = 1

export const KEY_SET_VALUE = 2

export const KEY_CREATE_SUB_KEY = 4

export const KEY_ENUMERATE_SUB_KEYS = 8

export const KEY_NOTIFY = 16

export const KEY_CREATE_LINK = 32

export const KEY_WRITE = 0x20006

export const KEY_EXECUTE = 0x20019

export const KEY_READ = 0x20019

export const KEY_WOW64_64_KEY = 0x0100

export const KEY_WOW64_32_KEY = 0x0200

export const KEY_ALL_ACCESS = 0xf003f

// do not reorder
export const REG_NONE = 0

export const REG_SZ = 1

export const REG_EXPAND_SZ = 2

export const REG_BINARY = 3

export const REG_DWORD_LITTLE_ENDIAN = 4

export const REG_DWORD_BIG_ENDIAN = 5

export const REG_LINK = 6

export const REG_MULTI_SZ = 7

export const REG_RESOURCE_LIST = 8

export const REG_FULL_RESOURCE_DESCRIPTOR = 9

export const REG_RESOURCE_REQUIREMENTS_LIST = 10

export const REG_QWORD_LITTLE_ENDIAN = 11

export const REG_DWORD = REG_DWORD_LITTLE_ENDIAN

export const REG_QWORD = REG_QWORD_LITTLE_ENDIAN

export struct AddrinfoW {
    export flags: int32,
    export family: int32,
    export socktype: int32,
    export protocol: int32,
    export addrlen: uintptr,
    export canonname: &uint16,
    export addr: Pointer,
    export next: &AddrinfoW,
}

export const AI_PASSIVE = 1

export const AI_CANONNAME = 2

export const AI_NUMERICHOST = 4

export struct GUID {
    export data1: uint32,
    export data2: uint16,
    export data3: uint16,
    export data4: [byte; 8],
}

//go:linkname wsaid_connectex syscall.WSAID_CONNECTEX
export let mutable wsaid_connectex = GUID {
    data1: 0x25a207b9,
    data2: 0xddf3,
    data3: 0x4660,
    data4: ([byte; 8]) { 0x8e, 0xe9, 0x76, 0xe5, 0x8c, 0x74, 0x06, 0x3e },
}

export const FILE_SKIP_COMPLETION_PORT_ON_SUCCESS = 1

export const FILE_SKIP_SET_EVENT_ON_HANDLE = 2

export const WSAPROTOCOL_LEN = 255

export const MAX_PROTOCOL_CHAIN = 7

export const BASE_PROTOCOL = 1

export const LAYERED_PROTOCOL = 0

export const XP1_CONNECTIONLESS = 0x00000001

export const XP1_GUARANTEED_DELIVERY = 0x00000002

export const XP1_GUARANTEED_ORDER = 0x00000004

export const XP1_MESSAGE_ORIENTED = 0x00000008

export const XP1_PSEUDO_STREAM = 0x00000010

export const XP1_GRACEFUL_CLOSE = 0x00000020

export const XP1_EXPEDITED_DATA = 0x00000040

export const XP1_CONNECT_DATA = 0x00000080

export const XP1_DISCONNECT_DATA = 0x00000100

export const XP1_SUPPORT_BROADCAST = 0x00000200

export const XP1_SUPPORT_MULTIPOINT = 0x00000400

export const XP1_MULTIPOINT_CONTROL_PLANE = 0x00000800

export const XP1_MULTIPOINT_DATA_PLANE = 0x00001000

export const XP1_QOS_SUPPORTED = 0x00002000

export const XP1_UNI_SEND = 0x00008000

export const XP1_UNI_RECV = 0x00010000

export const XP1_IFS_HANDLES = 0x00020000

export const XP1_PARTIAL_MESSAGE = 0x00040000

export const XP1_SAN_SUPPORT_SDP = 0x00080000

export const PFL_MULTIPLE_PROTO_ENTRIES = 0x00000001

export const PFL_RECOMMENDED_PROTO_ENTRY = 0x00000002

export const PFL_HIDDEN = 0x00000004

export const PFL_MATCHES_PROTOCOL_ZERO = 0x00000008

export const PFL_NETWORKDIRECT_PROVIDER = 0x00000010

export struct WSAProtocolInfo {
    export service_flags1: uint32,
    export service_flags2: uint32,
    export service_flags3: uint32,
    export service_flags4: uint32,
    export provider_flags: uint32,
    export provider_id: GUID,
    export catalog_entry_id: uint32,
    export protocol_chain: WSAProtocolChain,
    export version: int32,
    export address_family: int32,
    export max_sock_addr: int32,
    export min_sock_addr: int32,
    export socket_type: int32,
    export protocol: int32,
    export protocol_max_offset: int32,
    export network_byte_order: int32,
    export security_scheme: int32,
    export message_size: uint32,
    export provider_reserved: uint32,
    export protocol_name: [uint16; WSAPROTOCOL_LEN + 1],
}

export struct WSAProtocolChain {
    export chain_len: int32,
    export chain_entries: [uint32; MAX_PROTOCOL_CHAIN],
}

export struct TCPKeepalive {
    export on_off: uint32,
    export time: uint32,
    export interval: uint32,
}

struct SymbolicLinkReparseBuffer {
    export substitute_name_offset: uint16,
    export substitute_name_length: uint16,
    export print_name_offset: uint16,
    export print_name_length: uint16,
    export flags: uint32,
    export path_buffer: [uint16; 1],
}

struct MountPointReparseBuffer {
    export substitute_name_offset: uint16,
    export substitute_name_length: uint16,
    export print_name_offset: uint16,
    export print_name_length: uint16,
    export path_buffer: [uint16; 1],
}

struct ReparseDataBuffer {
    export reparse_tag: uint32,
    export reparse_data_length: uint16,
    export reserved: uint16,
    reparse_buffer: byte,
}

export const FSCTL_GET_REPARSE_POINT = 0x900A8

export const MAXIMUM_REPARSE_DATA_BUFFER_SIZE = 16 * 1024

const IO_REPARSE_TAG_MOUNT_POINT = 0xA0000003

export const IO_REPARSE_TAG_SYMLINK = 0xA000000C

export const SYMBOLIC_LINK_FLAG_DIRECTORY = 0x1

const SYMLINK_FLAG_RELATIVE = 1

export const UNIX_PATH_MAX = 108
