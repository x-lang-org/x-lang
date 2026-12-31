// X standard library: Windows/POSIX syscall constants, ABI records and helpers
// (module syscall)
//
// Constants and record layouts mirror the Go syscall package surface for
// windows/amd64 (Go 1.27), extracted from the Go documentation/ABI.  The
// runtime-backed helpers delegate to the portable X platform modules.

module syscall

import bytes
import errors
import filesystem
import os
import strings
import sync
import thread
import time
import utf8
import winffi

// Constants
constant SYSCALL_AF_INET = 2
constant SYSCALL_AF_INET6 = 23
constant SYSCALL_AF_NETBIOS = 17
constant SYSCALL_AF_UNIX = 1
constant SYSCALL_AF_UNSPEC = 0
constant SYSCALL_AI_CANONNAME = 2
constant SYSCALL_AI_NUMERICHOST = 4
constant SYSCALL_AI_PASSIVE = 1
constant SYSCALL_APPLICATION_ERROR = 536870912
constant SYSCALL_AUTHTYPE_CLIENT = 1
constant SYSCALL_AUTHTYPE_SERVER = 2
constant SYSCALL_BASE_PROTOCOL = 1
constant SYSCALL_CERT_CHAIN_POLICY_AUTHENTICODE = 2
constant SYSCALL_CERT_CHAIN_POLICY_AUTHENTICODE_TS = 3
constant SYSCALL_CERT_CHAIN_POLICY_BASE = 1
constant SYSCALL_CERT_CHAIN_POLICY_BASIC_CONSTRAINTS = 5
constant SYSCALL_CERT_CHAIN_POLICY_EV = 8
constant SYSCALL_CERT_CHAIN_POLICY_MICROSOFT_ROOT = 7
constant SYSCALL_CERT_CHAIN_POLICY_NT_AUTH = 6
constant SYSCALL_CERT_CHAIN_POLICY_SSL = 4
constant SYSCALL_CERT_E_CN_NO_MATCH = 2148204815
constant SYSCALL_CERT_E_EXPIRED = 2148204801
constant SYSCALL_CERT_E_PURPOSE = 2148204806
constant SYSCALL_CERT_E_ROLE = 2148204803
constant SYSCALL_CERT_E_UNTRUSTEDROOT = 2148204809
constant SYSCALL_CERT_STORE_ADD_ALWAYS = 4
constant SYSCALL_CERT_STORE_DEFER_CLOSE_UNTIL_LAST_FREE_FLAG = 4
constant SYSCALL_CERT_STORE_PROV_MEMORY = 2
constant SYSCALL_CERT_TRUST_HAS_EXCLUDED_NAME_CONSTRAINT = 32768
constant SYSCALL_CERT_TRUST_HAS_NOT_DEFINED_NAME_CONSTRAINT = 8192
constant SYSCALL_CERT_TRUST_HAS_NOT_PERMITTED_NAME_CONSTRAINT = 16384
constant SYSCALL_CERT_TRUST_HAS_NOT_SUPPORTED_CRITICAL_EXT = 134217728
constant SYSCALL_CERT_TRUST_HAS_NOT_SUPPORTED_NAME_CONSTRAINT = 4096
constant SYSCALL_CERT_TRUST_INVALID_BASIC_CONSTRAINTS = 1024
constant SYSCALL_CERT_TRUST_INVALID_EXTENSION = 256
constant SYSCALL_CERT_TRUST_INVALID_NAME_CONSTRAINTS = 2048
constant SYSCALL_CERT_TRUST_INVALID_POLICY_CONSTRAINTS = 512
constant SYSCALL_CERT_TRUST_IS_CYCLIC = 128
constant SYSCALL_CERT_TRUST_IS_EXPLICIT_DISTRUST = 67108864
constant SYSCALL_CERT_TRUST_IS_NOT_SIGNATURE_VALID = 8
constant SYSCALL_CERT_TRUST_IS_NOT_TIME_VALID = 1
constant SYSCALL_CERT_TRUST_IS_NOT_VALID_FOR_USAGE = 16
constant SYSCALL_CERT_TRUST_IS_OFFLINE_REVOCATION = 16777216
constant SYSCALL_CERT_TRUST_IS_REVOKED = 4
constant SYSCALL_CERT_TRUST_IS_UNTRUSTED_ROOT = 32
constant SYSCALL_CERT_TRUST_NO_ERROR = 0
constant SYSCALL_CERT_TRUST_NO_ISSUANCE_CHAIN_POLICY = 33554432
constant SYSCALL_CERT_TRUST_REVOCATION_STATUS_UNKNOWN = 64
constant SYSCALL_CREATE_ALWAYS = 2
constant SYSCALL_CREATE_NEW = 1
constant SYSCALL_CREATE_NEW_PROCESS_GROUP = 512
constant SYSCALL_CREATE_UNICODE_ENVIRONMENT = 1024
constant SYSCALL_CRYPT_DEFAULT_CONTAINER_OPTIONAL = 128
constant SYSCALL_CRYPT_DELETEKEYSET = 16
constant SYSCALL_CRYPT_MACHINE_KEYSET = 32
constant SYSCALL_CRYPT_NEWKEYSET = 8
constant SYSCALL_CRYPT_SILENT = 64
constant SYSCALL_CRYPT_VERIFYCONTEXT = 4026531840
constant SYSCALL_CTRL_BREAK_EVENT = 1
constant SYSCALL_CTRL_CLOSE_EVENT = 2
constant SYSCALL_CTRL_C_EVENT = 0
constant SYSCALL_CTRL_LOGOFF_EVENT = 5
constant SYSCALL_CTRL_SHUTDOWN_EVENT = 6
constant SYSCALL_DNS_INFO_NO_RECORDS = 9501
constant SYSCALL_DNS_TYPE_A = 1
constant SYSCALL_DNS_TYPE_A6 = 38
constant SYSCALL_DNS_TYPE_AAAA = 28
constant SYSCALL_DNS_TYPE_ADDRS = 248
constant SYSCALL_DNS_TYPE_AFSDB = 18
constant SYSCALL_DNS_TYPE_ALL = 255
constant SYSCALL_DNS_TYPE_ANY = 255
constant SYSCALL_DNS_TYPE_ATMA = 34
constant SYSCALL_DNS_TYPE_AXFR = 252
constant SYSCALL_DNS_TYPE_CERT = 37
constant SYSCALL_DNS_TYPE_CNAME = 5
constant SYSCALL_DNS_TYPE_DHCID = 49
constant SYSCALL_DNS_TYPE_DNAME = 39
constant SYSCALL_DNS_TYPE_DNSKEY = 48
constant SYSCALL_DNS_TYPE_DS = 43
constant SYSCALL_DNS_TYPE_EID = 31
constant SYSCALL_DNS_TYPE_GID = 102
constant SYSCALL_DNS_TYPE_GPOS = 27
constant SYSCALL_DNS_TYPE_HINFO = 13
constant SYSCALL_DNS_TYPE_ISDN = 20
constant SYSCALL_DNS_TYPE_IXFR = 251
constant SYSCALL_DNS_TYPE_KEY = 25
constant SYSCALL_DNS_TYPE_KX = 36
constant SYSCALL_DNS_TYPE_LOC = 29
constant SYSCALL_DNS_TYPE_MAILA = 254
constant SYSCALL_DNS_TYPE_MAILB = 253
constant SYSCALL_DNS_TYPE_MB = 7
constant SYSCALL_DNS_TYPE_MD = 3
constant SYSCALL_DNS_TYPE_MF = 4
constant SYSCALL_DNS_TYPE_MG = 8
constant SYSCALL_DNS_TYPE_MINFO = 14
constant SYSCALL_DNS_TYPE_MR = 9
constant SYSCALL_DNS_TYPE_MX = 15
constant SYSCALL_DNS_TYPE_NAPTR = 35
constant SYSCALL_DNS_TYPE_NBSTAT = 65281
constant SYSCALL_DNS_TYPE_NIMLOC = 32
constant SYSCALL_DNS_TYPE_NS = 2
constant SYSCALL_DNS_TYPE_NSAP = 22
constant SYSCALL_DNS_TYPE_NSAPPTR = 23
constant SYSCALL_DNS_TYPE_NSEC = 47
constant SYSCALL_DNS_TYPE_NULL = 10
constant SYSCALL_DNS_TYPE_NXT = 30
constant SYSCALL_DNS_TYPE_OPT = 41
constant SYSCALL_DNS_TYPE_PTR = 12
constant SYSCALL_DNS_TYPE_PX = 26
constant SYSCALL_DNS_TYPE_RP = 17
constant SYSCALL_DNS_TYPE_RRSIG = 46
constant SYSCALL_DNS_TYPE_RT = 21
constant SYSCALL_DNS_TYPE_SIG = 24
constant SYSCALL_DNS_TYPE_SINK = 40
constant SYSCALL_DNS_TYPE_SOA = 6
constant SYSCALL_DNS_TYPE_SRV = 33
constant SYSCALL_DNS_TYPE_TEXT = 16
constant SYSCALL_DNS_TYPE_TKEY = 249
constant SYSCALL_DNS_TYPE_TSIG = 250
constant SYSCALL_DNS_TYPE_UID = 101
constant SYSCALL_DNS_TYPE_UINFO = 100
constant SYSCALL_DNS_TYPE_UNSPEC = 103
constant SYSCALL_DNS_TYPE_WINS = 65281
constant SYSCALL_DNS_TYPE_WINSR = 65282
constant SYSCALL_DNS_TYPE_WKS = 11
constant SYSCALL_DNS_TYPE_X25 = 19
constant SYSCALL_DUPLICATE_CLOSE_SOURCE = 1
constant SYSCALL_DUPLICATE_SAME_ACCESS = 2
constant SYSCALL_DNSSECTIONADDITIONAL = 3
constant SYSCALL_DNSSECTIONANSWER = 1
constant SYSCALL_DNSSECTIONAUTHORITY = 2
constant SYSCALL_DNSSECTIONQUESTION = 0
constant SYSCALL_E2BIG = 536870912
constant SYSCALL_EACCES = 536870913
constant SYSCALL_EADDRINUSE = 536870914
constant SYSCALL_EADDRNOTAVAIL = 536870915
constant SYSCALL_EADV = 536870916
constant SYSCALL_EAFNOSUPPORT = 536870917
constant SYSCALL_EAGAIN = 536870918
constant SYSCALL_EALREADY = 536870919
constant SYSCALL_EBADE = 536870920
constant SYSCALL_EBADF = 536870921
constant SYSCALL_EBADFD = 536870922
constant SYSCALL_EBADMSG = 536870923
constant SYSCALL_EBADR = 536870924
constant SYSCALL_EBADRQC = 536870925
constant SYSCALL_EBADSLT = 536870926
constant SYSCALL_EBFONT = 536870927
constant SYSCALL_EBUSY = 536870928
constant SYSCALL_ECANCELED = 536870929
constant SYSCALL_ECHILD = 536870930
constant SYSCALL_ECHRNG = 536870931
constant SYSCALL_ECOMM = 536870932
constant SYSCALL_ECONNABORTED = 536870933
constant SYSCALL_ECONNREFUSED = 536870934
constant SYSCALL_ECONNRESET = 536870935
constant SYSCALL_EDEADLK = 536870936
constant SYSCALL_EDEADLOCK = 536870937
constant SYSCALL_EDESTADDRREQ = 536870938
constant SYSCALL_EDOM = 536870939
constant SYSCALL_EDOTDOT = 536870940
constant SYSCALL_EDQUOT = 536870941
constant SYSCALL_EEXIST = 536870942
constant SYSCALL_EFAULT = 536870943
constant SYSCALL_EFBIG = 536870944
constant SYSCALL_EHOSTDOWN = 536870945
constant SYSCALL_EHOSTUNREACH = 536870946
constant SYSCALL_EIDRM = 536870947
constant SYSCALL_EILSEQ = 536870948
constant SYSCALL_EINPROGRESS = 536870949
constant SYSCALL_EINTR = 536870950
constant SYSCALL_EINVAL = 536870951
constant SYSCALL_EIO = 536870952
constant SYSCALL_EISCONN = 536870953
constant SYSCALL_EISDIR = 536870954
constant SYSCALL_EISNAM = 536870955
constant SYSCALL_EKEYEXPIRED = 536870956
constant SYSCALL_EKEYREJECTED = 536870957
constant SYSCALL_EKEYREVOKED = 536870958
constant SYSCALL_EL2HLT = 536870959
constant SYSCALL_EL2NSYNC = 536870960
constant SYSCALL_EL3HLT = 536870961
constant SYSCALL_EL3RST = 536870962
constant SYSCALL_ELIBACC = 536870963
constant SYSCALL_ELIBBAD = 536870964
constant SYSCALL_ELIBEXEC = 536870965
constant SYSCALL_ELIBMAX = 536870966
constant SYSCALL_ELIBSCN = 536870967
constant SYSCALL_ELNRNG = 536870968
constant SYSCALL_ELOOP = 536870969
constant SYSCALL_EMEDIUMTYPE = 536870970
constant SYSCALL_EMFILE = 536870971
constant SYSCALL_EMLINK = 536870972
constant SYSCALL_EMSGSIZE = 536870973
constant SYSCALL_EMULTIHOP = 536870974
constant SYSCALL_ENAMETOOLONG = 536870975
constant SYSCALL_ENAVAIL = 536870976
constant SYSCALL_ENETDOWN = 536870977
constant SYSCALL_ENETRESET = 536870978
constant SYSCALL_ENETUNREACH = 536870979
constant SYSCALL_ENFILE = 536870980
constant SYSCALL_ENOANO = 536870981
constant SYSCALL_ENOBUFS = 536870982
constant SYSCALL_ENOCSI = 536870983
constant SYSCALL_ENODATA = 536870984
constant SYSCALL_ENODEV = 536870985
constant SYSCALL_ENOENT = 2
constant SYSCALL_ENOEXEC = 536870986
constant SYSCALL_ENOKEY = 536870987
constant SYSCALL_ENOLCK = 536870988
constant SYSCALL_ENOLINK = 536870989
constant SYSCALL_ENOMEDIUM = 536870990
constant SYSCALL_ENOMEM = 536870991
constant SYSCALL_ENOMSG = 536870992
constant SYSCALL_ENONET = 536870993
constant SYSCALL_ENOPKG = 536870994
constant SYSCALL_ENOPROTOOPT = 536870995
constant SYSCALL_ENOSPC = 536870996
constant SYSCALL_ENOSR = 536870997
constant SYSCALL_ENOSTR = 536870998
constant SYSCALL_ENOSYS = 536870999
constant SYSCALL_ENOTBLK = 536871000
constant SYSCALL_ENOTCONN = 536871001
constant SYSCALL_ENOTDIR = 3
constant SYSCALL_ENOTEMPTY = 536871002
constant SYSCALL_ENOTNAM = 536871003
constant SYSCALL_ENOTRECOVERABLE = 536871004
constant SYSCALL_ENOTSOCK = 536871005
constant SYSCALL_ENOTSUP = 536871006
constant SYSCALL_ENOTTY = 536871007
constant SYSCALL_ENOTUNIQ = 536871008
constant SYSCALL_ENXIO = 536871009
constant SYSCALL_EOPNOTSUPP = 536871010
constant SYSCALL_EOVERFLOW = 536871011
constant SYSCALL_EOWNERDEAD = 536871012
constant SYSCALL_EPERM = 536871013
constant SYSCALL_EPFNOSUPPORT = 536871014
constant SYSCALL_EPIPE = 536871015
constant SYSCALL_EPROTO = 536871016
constant SYSCALL_EPROTONOSUPPORT = 536871017
constant SYSCALL_EPROTOTYPE = 536871018
constant SYSCALL_ERANGE = 536871019
constant SYSCALL_EREMCHG = 536871020
constant SYSCALL_EREMOTE = 536871021
constant SYSCALL_EREMOTEIO = 536871022
constant SYSCALL_ERESTART = 536871023
constant SYSCALL_EROFS = 536871024
constant SYSCALL_ERROR_ACCESS_DENIED = 5
constant SYSCALL_ERROR_ALREADY_EXISTS = 183
constant SYSCALL_ERROR_BROKEN_PIPE = 109
constant SYSCALL_ERROR_BUFFER_OVERFLOW = 111
constant SYSCALL_ERROR_DIR_NOT_EMPTY = 145
constant SYSCALL_ERROR_ENVVAR_NOT_FOUND = 203
constant SYSCALL_ERROR_FILE_EXISTS = 80
constant SYSCALL_ERROR_FILE_NOT_FOUND = 2
constant SYSCALL_ERROR_HANDLE_EOF = 38
constant SYSCALL_ERROR_INSUFFICIENT_BUFFER = 122
constant SYSCALL_ERROR_IO_PENDING = 997
constant SYSCALL_ERROR_MOD_NOT_FOUND = 126
constant SYSCALL_ERROR_MORE_DATA = 234
constant SYSCALL_ERROR_NETNAME_DELETED = 64
constant SYSCALL_ERROR_NOT_FOUND = 1168
constant SYSCALL_ERROR_NO_MORE_FILES = 18
constant SYSCALL_ERROR_OPERATION_ABORTED = 995
constant SYSCALL_ERROR_PATH_NOT_FOUND = 3
constant SYSCALL_ERROR_PRIVILEGE_NOT_HELD = 1314
constant SYSCALL_ERROR_PROC_NOT_FOUND = 127
constant SYSCALL_ESHUTDOWN = 536871025
constant SYSCALL_ESOCKTNOSUPPORT = 536871026
constant SYSCALL_ESPIPE = 536871027
constant SYSCALL_ESRCH = 536871028
constant SYSCALL_ESRMNT = 536871029
constant SYSCALL_ESTALE = 536871030
constant SYSCALL_ESTRPIPE = 536871031
constant SYSCALL_ETIME = 536871032
constant SYSCALL_ETIMEDOUT = 536871033
constant SYSCALL_ETOOMANYREFS = 536871034
constant SYSCALL_ETXTBSY = 536871035
constant SYSCALL_EUCLEAN = 536871036
constant SYSCALL_EUNATCH = 536871037
constant SYSCALL_EUSERS = 536871038
constant SYSCALL_EWINDOWS = 536871042
constant SYSCALL_EWOULDBLOCK = 536871039
constant SYSCALL_EXDEV = 536871040
constant SYSCALL_EXFULL = 536871041
constant SYSCALL_FILE_ACTION_ADDED = 1
constant SYSCALL_FILE_ACTION_MODIFIED = 3
constant SYSCALL_FILE_ACTION_REMOVED = 2
constant SYSCALL_FILE_ACTION_RENAMED_NEW_NAME = 5
constant SYSCALL_FILE_ACTION_RENAMED_OLD_NAME = 4
constant SYSCALL_FILE_APPEND_DATA = 4
constant SYSCALL_FILE_ATTRIBUTE_ARCHIVE = 32
constant SYSCALL_FILE_ATTRIBUTE_DIRECTORY = 16
constant SYSCALL_FILE_ATTRIBUTE_HIDDEN = 2
constant SYSCALL_FILE_ATTRIBUTE_NORMAL = 128
constant SYSCALL_FILE_ATTRIBUTE_READONLY = 1
constant SYSCALL_FILE_ATTRIBUTE_REPARSE_POINT = 1024
constant SYSCALL_FILE_ATTRIBUTE_SYSTEM = 4
constant SYSCALL_FILE_BEGIN = 0
constant SYSCALL_FILE_CURRENT = 1
constant SYSCALL_FILE_END = 2
constant SYSCALL_FILE_FLAG_BACKUP_SEMANTICS = 33554432
constant SYSCALL_FILE_FLAG_OPEN_REPARSE_POINT = 2097152
constant SYSCALL_FILE_FLAG_OVERLAPPED = 1073741824
constant SYSCALL_FILE_LIST_DIRECTORY = 1
constant SYSCALL_FILE_MAP_COPY = 1
constant SYSCALL_FILE_MAP_EXECUTE = 32
constant SYSCALL_FILE_MAP_READ = 4
constant SYSCALL_FILE_MAP_WRITE = 2
constant SYSCALL_FILE_NOTIFY_CHANGE_ATTRIBUTES = 4
constant SYSCALL_FILE_NOTIFY_CHANGE_CREATION = 64
constant SYSCALL_FILE_NOTIFY_CHANGE_DIR_NAME = 2
constant SYSCALL_FILE_NOTIFY_CHANGE_FILE_NAME = 1
constant SYSCALL_FILE_NOTIFY_CHANGE_LAST_ACCESS = 32
constant SYSCALL_FILE_NOTIFY_CHANGE_LAST_WRITE = 16
constant SYSCALL_FILE_NOTIFY_CHANGE_SIZE = 8
constant SYSCALL_FILE_SHARE_DELETE = 4
constant SYSCALL_FILE_SHARE_READ = 1
constant SYSCALL_FILE_SHARE_WRITE = 2
constant SYSCALL_FILE_SKIP_COMPLETION_PORT_ON_SUCCESS = 1
constant SYSCALL_FILE_SKIP_SET_EVENT_ON_HANDLE = 2
constant SYSCALL_FILE_TYPE_CHAR = 2
constant SYSCALL_FILE_TYPE_DISK = 1
constant SYSCALL_FILE_TYPE_PIPE = 3
constant SYSCALL_FILE_TYPE_REMOTE = 32768
constant SYSCALL_FILE_TYPE_UNKNOWN = 0
constant SYSCALL_FILE_WRITE_ATTRIBUTES = 256
constant SYSCALL_FORMAT_MESSAGE_ALLOCATE_BUFFER = 256
constant SYSCALL_FORMAT_MESSAGE_ARGUMENT_ARRAY = 8192
constant SYSCALL_FORMAT_MESSAGE_FROM_HMODULE = 2048
constant SYSCALL_FORMAT_MESSAGE_FROM_STRING = 1024
constant SYSCALL_FORMAT_MESSAGE_FROM_SYSTEM = 4096
constant SYSCALL_FORMAT_MESSAGE_IGNORE_INSERTS = 512
constant SYSCALL_FORMAT_MESSAGE_MAX_WIDTH_MASK = 255
constant SYSCALL_FSCTL_GET_REPARSE_POINT = 589992
constant SYSCALL_GENERIC_ALL = 268435456
constant SYSCALL_GENERIC_EXECUTE = 536870912
constant SYSCALL_GENERIC_READ = 2147483648
constant SYSCALL_GENERIC_WRITE = 1073741824
constant SYSCALL_GETFILEEXINFOSTANDARD = 0
constant SYSCALL_GETFILEEXMAXINFOLEVEL = 1
constant SYSCALL_HANDLE_FLAG_INHERIT = 1
constant SYSCALL_HKEY_CLASSES_ROOT = 2147483648
constant SYSCALL_HKEY_CURRENT_CONFIG = 2147483653
constant SYSCALL_HKEY_CURRENT_USER = 2147483649
constant SYSCALL_HKEY_DYN_DATA = 2147483654
constant SYSCALL_HKEY_LOCAL_MACHINE = 2147483650
constant SYSCALL_HKEY_PERFORMANCE_DATA = 2147483652
constant SYSCALL_HKEY_USERS = 2147483651
constant SYSCALL_IFF_BROADCAST = 2
constant SYSCALL_IFF_LOOPBACK = 4
constant SYSCALL_IFF_MULTICAST = 16
constant SYSCALL_IFF_POINTTOPOINT = 8
constant SYSCALL_IFF_UP = 1
constant SYSCALL_IGNORE = 0
constant SYSCALL_INFINITE = 4294967295
constant SYSCALL_INVALID_FILE_ATTRIBUTES = 4294967295
constant SYSCALL_IOC_IN = 2147483648
constant SYSCALL_IOC_INOUT = 3221225472
constant SYSCALL_IOC_OUT = 1073741824
constant SYSCALL_IOC_VENDOR = 402653184
constant SYSCALL_IOC_WS2 = 134217728
constant SYSCALL_IO_REPARSE_TAG_SYMLINK = 2684354572
constant SYSCALL_IPPROTO_IP = 0
constant SYSCALL_IPPROTO_IPV6 = 41
constant SYSCALL_IPPROTO_TCP = 6
constant SYSCALL_IPPROTO_UDP = 17
constant SYSCALL_IPV6_JOIN_GROUP = 12
constant SYSCALL_IPV6_LEAVE_GROUP = 13
constant SYSCALL_IPV6_MULTICAST_HOPS = 10
constant SYSCALL_IPV6_MULTICAST_IF = 9
constant SYSCALL_IPV6_MULTICAST_LOOP = 11
constant SYSCALL_IPV6_UNICAST_HOPS = 4
constant SYSCALL_IPV6_V6ONLY = 27
constant SYSCALL_IP_ADD_MEMBERSHIP = 12
constant SYSCALL_IP_DROP_MEMBERSHIP = 13
constant SYSCALL_IP_MULTICAST_IF = 9
constant SYSCALL_IP_MULTICAST_LOOP = 11
constant SYSCALL_IP_MULTICAST_TTL = 10
constant SYSCALL_IP_TOS = 3
constant SYSCALL_IP_TTL = 4
constant SYSCALL_IMPLEMENTSGETWD = true
constant SYSCALL_KEY_ALL_ACCESS = 983103
constant SYSCALL_KEY_CREATE_LINK = 32
constant SYSCALL_KEY_CREATE_SUB_KEY = 4
constant SYSCALL_KEY_ENUMERATE_SUB_KEYS = 8
constant SYSCALL_KEY_EXECUTE = 131097
constant SYSCALL_KEY_NOTIFY = 16
constant SYSCALL_KEY_QUERY_VALUE = 1
constant SYSCALL_KEY_READ = 131097
constant SYSCALL_KEY_SET_VALUE = 2
constant SYSCALL_KEY_WOW64_32KEY = 512
constant SYSCALL_KEY_WOW64_64KEY = 256
constant SYSCALL_KEY_WRITE = 131078
constant SYSCALL_LANG_ENGLISH = 9
constant SYSCALL_LAYERED_PROTOCOL = 0
constant SYSCALL_MAXIMUM_REPARSE_DATA_BUFFER_SIZE = 16384
constant SYSCALL_MAXLEN_IFDESCR = 256
constant SYSCALL_MAXLEN_PHYSADDR = 8
constant SYSCALL_MAX_ADAPTER_ADDRESS_LENGTH = 8
constant SYSCALL_MAX_ADAPTER_DESCRIPTION_LENGTH = 128
constant SYSCALL_MAX_ADAPTER_NAME_LENGTH = 256
constant SYSCALL_MAX_COMPUTERNAME_LENGTH = 15
constant SYSCALL_MAX_INTERFACE_NAME_LEN = 256
constant SYSCALL_MAX_LONG_PATH = 32768
constant SYSCALL_MAX_PATH = 260
constant SYSCALL_MAX_PROTOCOL_CHAIN = 7
constant SYSCALL_MAXTOKENINFOCLASS = 29
constant SYSCALL_NAMECANONICAL = 7
constant SYSCALL_NAMECANONICALEX = 9
constant SYSCALL_NAMEDISPLAY = 3
constant SYSCALL_NAMEDNSDOMAIN = 12
constant SYSCALL_NAMEFULLYQUALIFIEDDN = 1
constant SYSCALL_NAMESAMCOMPATIBLE = 2
constant SYSCALL_NAMESERVICEPRINCIPAL = 10
constant SYSCALL_NAMEUNIQUEID = 6
constant SYSCALL_NAMEUNKNOWN = 0
constant SYSCALL_NAMEUSERPRINCIPAL = 8
constant SYSCALL_NETSETUPDOMAINNAME = 3
constant SYSCALL_NETSETUPUNJOINED = 1
constant SYSCALL_NETSETUPUNKNOWNSTATUS = 0
constant SYSCALL_NETSETUPWORKGROUPNAME = 2
constant SYSCALL_OPEN_ALWAYS = 4
constant SYSCALL_OPEN_EXISTING = 3
constant SYSCALL_O_APPEND = 1024
constant SYSCALL_O_ASYNC = 8192
constant SYSCALL_O_CLOEXEC = 524288
constant SYSCALL_O_CREAT = 64
constant SYSCALL_O_EXCL = 128
constant SYSCALL_O_NOCTTY = 256
constant SYSCALL_O_NONBLOCK = 2048
constant SYSCALL_O_RDONLY = 0
constant SYSCALL_O_RDWR = 2
constant SYSCALL_O_SYNC = 4096
constant SYSCALL_O_TRUNC = 512
constant SYSCALL_O_WRONLY = 1
constant SYSCALL_PAGE_EXECUTE_READ = 32
constant SYSCALL_PAGE_EXECUTE_READWRITE = 64
constant SYSCALL_PAGE_EXECUTE_WRITECOPY = 128
constant SYSCALL_PAGE_READONLY = 2
constant SYSCALL_PAGE_READWRITE = 4
constant SYSCALL_PAGE_WRITECOPY = 8
constant SYSCALL_PFL_HIDDEN = 4
constant SYSCALL_PFL_MATCHES_PROTOCOL_ZERO = 8
constant SYSCALL_PFL_MULTIPLE_PROTO_ENTRIES = 1
constant SYSCALL_PFL_NETWORKDIRECT_PROVIDER = 16
constant SYSCALL_PFL_RECOMMENDED_PROTO_ENTRY = 2
constant SYSCALL_PKCS_7_ASN_ENCODING = 65536
constant SYSCALL_PROCESS_QUERY_INFORMATION = 1024
constant SYSCALL_PROCESS_TERMINATE = 1
constant SYSCALL_PROV_DH_SCHANNEL = 18
constant SYSCALL_PROV_DSS = 3
constant SYSCALL_PROV_DSS_DH = 13
constant SYSCALL_PROV_EC_ECDSA_FULL = 16
constant SYSCALL_PROV_EC_ECDSA_SIG = 14
constant SYSCALL_PROV_EC_ECNRA_FULL = 17
constant SYSCALL_PROV_EC_ECNRA_SIG = 15
constant SYSCALL_PROV_FORTEZZA = 4
constant SYSCALL_PROV_INTEL_SEC = 22
constant SYSCALL_PROV_MS_EXCHANGE = 5
constant SYSCALL_PROV_REPLACE_OWF = 23
constant SYSCALL_PROV_RNG = 21
constant SYSCALL_PROV_RSA_AES = 24
constant SYSCALL_PROV_RSA_FULL = 1
constant SYSCALL_PROV_RSA_SCHANNEL = 12
constant SYSCALL_PROV_RSA_SIG = 2
constant SYSCALL_PROV_SPYRUS_LYNKS = 20
constant SYSCALL_PROV_SSL = 6
constant SYSCALL_REG_BINARY = 3
constant SYSCALL_REG_DWORD = 4
constant SYSCALL_REG_DWORD_BIG_ENDIAN = 5
constant SYSCALL_REG_DWORD_LITTLE_ENDIAN = 4
constant SYSCALL_REG_EXPAND_SZ = 2
constant SYSCALL_REG_FULL_RESOURCE_DESCRIPTOR = 9
constant SYSCALL_REG_LINK = 6
constant SYSCALL_REG_MULTI_SZ = 7
constant SYSCALL_REG_NONE = 0
constant SYSCALL_REG_QWORD = 11
constant SYSCALL_REG_QWORD_LITTLE_ENDIAN = 11
constant SYSCALL_REG_RESOURCE_LIST = 8
constant SYSCALL_REG_RESOURCE_REQUIREMENTS_LIST = 10
constant SYSCALL_REG_SZ = 1
constant SYSCALL_SHUT_RD = 0
constant SYSCALL_SHUT_RDWR = 2
constant SYSCALL_SHUT_WR = 1
constant SYSCALL_SIGABRT = 6
constant SYSCALL_SIGALRM = 14
constant SYSCALL_SIGBUS = 7
constant SYSCALL_SIGFPE = 8
constant SYSCALL_SIGHUP = 1
constant SYSCALL_SIGILL = 4
constant SYSCALL_SIGINT = 2
constant SYSCALL_SIGKILL = 9
constant SYSCALL_SIGPIPE = 13
constant SYSCALL_SIGQUIT = 3
constant SYSCALL_SIGSEGV = 11
constant SYSCALL_SIGTERM = 15
constant SYSCALL_SIGTRAP = 5
constant SYSCALL_SIO_GET_EXTENSION_FUNCTION_POINTER = 3355443206
constant SYSCALL_SIO_GET_INTERFACE_LIST = 1074033791
constant SYSCALL_SIO_KEEPALIVE_VALS = 2550136836
constant SYSCALL_SIO_UDP_CONNRESET = 2550136844
constant SYSCALL_SOCK_DGRAM = 2
constant SYSCALL_SOCK_RAW = 3
constant SYSCALL_SOCK_SEQPACKET = 5
constant SYSCALL_SOCK_STREAM = 1
constant SYSCALL_SOL_SOCKET = 65535
constant SYSCALL_SOMAXCONN = 2147483647
constant SYSCALL_SO_BROADCAST = 32
constant SYSCALL_SO_DONTROUTE = 16
constant SYSCALL_SO_KEEPALIVE = 8
constant SYSCALL_SO_LINGER = 128
constant SYSCALL_SO_RCVBUF = 4098
constant SYSCALL_SO_REUSEADDR = 4
constant SYSCALL_SO_SNDBUF = 4097
constant SYSCALL_SO_UPDATE_ACCEPT_CONTEXT = 28683
constant SYSCALL_SO_UPDATE_CONNECT_CONTEXT = 28688
constant SYSCALL_STANDARD_RIGHTS_ALL = 2031616
constant SYSCALL_STANDARD_RIGHTS_EXECUTE = 131072
constant SYSCALL_STANDARD_RIGHTS_READ = 131072
constant SYSCALL_STANDARD_RIGHTS_REQUIRED = 983040
constant SYSCALL_STANDARD_RIGHTS_WRITE = 131072
constant SYSCALL_STARTF_USESHOWWINDOW = 1
constant SYSCALL_STARTF_USESTDHANDLES = 256
constant SYSCALL_STD_ERROR_HANDLE = -12
constant SYSCALL_STD_INPUT_HANDLE = -10
constant SYSCALL_STD_OUTPUT_HANDLE = -11
constant SYSCALL_SUBLANG_ENGLISH_US = 1
constant SYSCALL_SW_FORCEMINIMIZE = 11
constant SYSCALL_SW_HIDE = 0
constant SYSCALL_SW_MAXIMIZE = 3
constant SYSCALL_SW_MINIMIZE = 6
constant SYSCALL_SW_NORMAL = 1
constant SYSCALL_SW_RESTORE = 9
constant SYSCALL_SW_SHOW = 5
constant SYSCALL_SW_SHOWDEFAULT = 10
constant SYSCALL_SW_SHOWMAXIMIZED = 3
constant SYSCALL_SW_SHOWMINIMIZED = 2
constant SYSCALL_SW_SHOWMINNOACTIVE = 7
constant SYSCALL_SW_SHOWNA = 8
constant SYSCALL_SW_SHOWNOACTIVATE = 4
constant SYSCALL_SW_SHOWNORMAL = 1
constant SYSCALL_SYMBOLIC_LINK_FLAG_DIRECTORY = 1
constant SYSCALL_SYNCHRONIZE = 1048576
constant SYSCALL_S_IFBLK = 24576
constant SYSCALL_S_IFCHR = 8192
constant SYSCALL_S_IFDIR = 16384
constant SYSCALL_S_IFIFO = 4096
constant SYSCALL_S_IFLNK = 40960
constant SYSCALL_S_IFMT = 126976
constant SYSCALL_S_IFREG = 32768
constant SYSCALL_S_IFSOCK = 49152
constant SYSCALL_S_IRUSR = 256
constant SYSCALL_S_ISGID = 1024
constant SYSCALL_S_ISUID = 2048
constant SYSCALL_S_ISVTX = 512
constant SYSCALL_S_IWRITE = 128
constant SYSCALL_S_IWUSR = 128
constant SYSCALL_S_IXUSR = 64
constant SYSCALL_SIDTYPEALIAS = 4
constant SYSCALL_SIDTYPECOMPUTER = 9
constant SYSCALL_SIDTYPEDELETEDACCOUNT = 6
constant SYSCALL_SIDTYPEDOMAIN = 3
constant SYSCALL_SIDTYPEGROUP = 2
constant SYSCALL_SIDTYPEINVALID = 7
constant SYSCALL_SIDTYPELABEL = 10
constant SYSCALL_SIDTYPEUNKNOWN = 8
constant SYSCALL_SIDTYPEUSER = 1
constant SYSCALL_SIDTYPEWELLKNOWNGROUP = 5
constant SYSCALL_TCP_NODELAY = 1
constant SYSCALL_TF_DISCONNECT = 1
constant SYSCALL_TF_REUSE_SOCKET = 2
constant SYSCALL_TF_USE_DEFAULT_WORKER = 0
constant SYSCALL_TF_USE_KERNEL_APC = 32
constant SYSCALL_TF_USE_SYSTEM_THREAD = 16
constant SYSCALL_TF_WRITE_BEHIND = 4
constant SYSCALL_TH32CS_INHERIT = 2147483648
constant SYSCALL_TH32CS_SNAPALL = 15
constant SYSCALL_TH32CS_SNAPHEAPLIST = 1
constant SYSCALL_TH32CS_SNAPMODULE = 8
constant SYSCALL_TH32CS_SNAPMODULE32 = 16
constant SYSCALL_TH32CS_SNAPPROCESS = 2
constant SYSCALL_TH32CS_SNAPTHREAD = 4
constant SYSCALL_TIME_ZONE_ID_DAYLIGHT = 2
constant SYSCALL_TIME_ZONE_ID_STANDARD = 1
constant SYSCALL_TIME_ZONE_ID_UNKNOWN = 0
constant SYSCALL_TOKEN_ADJUST_DEFAULT = 128
constant SYSCALL_TOKEN_ADJUST_GROUPS = 64
constant SYSCALL_TOKEN_ADJUST_PRIVILEGES = 32
constant SYSCALL_TOKEN_ADJUST_SESSIONID = 256
constant SYSCALL_TOKEN_ASSIGN_PRIMARY = 1
constant SYSCALL_TOKEN_DUPLICATE = 2
constant SYSCALL_TOKEN_EXECUTE = 131072
constant SYSCALL_TOKEN_IMPERSONATE = 4
constant SYSCALL_TOKEN_QUERY = 8
constant SYSCALL_TOKEN_QUERY_SOURCE = 16
constant SYSCALL_TOKEN_READ = 131080
constant SYSCALL_TRUNCATE_EXISTING = 5
constant SYSCALL_TOKENACCESSINFORMATION = 22
constant SYSCALL_TOKENAUDITPOLICY = 16
constant SYSCALL_TOKENDEFAULTDACL = 6
constant SYSCALL_TOKENELEVATION = 20
constant SYSCALL_TOKENELEVATIONTYPE = 18
constant SYSCALL_TOKENGROUPS = 2
constant SYSCALL_TOKENGROUPSANDPRIVILEGES = 13
constant SYSCALL_TOKENHASRESTRICTIONS = 21
constant SYSCALL_TOKENIMPERSONATIONLEVEL = 9
constant SYSCALL_TOKENINTEGRITYLEVEL = 25
constant SYSCALL_TOKENLINKEDTOKEN = 19
constant SYSCALL_TOKENLOGONSID = 28
constant SYSCALL_TOKENMANDATORYPOLICY = 27
constant SYSCALL_TOKENORIGIN = 17
constant SYSCALL_TOKENOWNER = 4
constant SYSCALL_TOKENPRIMARYGROUP = 5
constant SYSCALL_TOKENPRIVILEGES = 3
constant SYSCALL_TOKENRESTRICTEDSIDS = 11
constant SYSCALL_TOKENSANDBOXINERT = 15
constant SYSCALL_TOKENSESSIONID = 12
constant SYSCALL_TOKENSESSIONREFERENCE = 14
constant SYSCALL_TOKENSOURCE = 7
constant SYSCALL_TOKENSTATISTICS = 10
constant SYSCALL_TOKENTYPE = 8
constant SYSCALL_TOKENUIACCESS = 26
constant SYSCALL_TOKENUSER = 1
constant SYSCALL_TOKENVIRTUALIZATIONALLOWED = 23
constant SYSCALL_TOKENVIRTUALIZATIONENABLED = 24
constant SYSCALL_UNIX_PATH_MAX = 108
constant SYSCALL_USAGE_MATCH_TYPE_AND = 0
constant SYSCALL_USAGE_MATCH_TYPE_OR = 1
constant SYSCALL_WAIT_ABANDONED = 128
constant SYSCALL_WAIT_FAILED = 4294967295
constant SYSCALL_WAIT_OBJECT_0 = 0
constant SYSCALL_WAIT_TIMEOUT = 258
constant SYSCALL_WSADESCRIPTION_LEN = 256
constant SYSCALL_WSAEACCES = 10013
constant SYSCALL_WSAECONNABORTED = 10053
constant SYSCALL_WSAECONNRESET = 10054
constant SYSCALL_WSAENOPROTOOPT = 10042
constant SYSCALL_WSAPROTOCOL_LEN = 255
constant SYSCALL_WSASYS_STATUS_LEN = 128
constant SYSCALL_X509_ASN_ENCODING = 1
constant SYSCALL_XP1_CONNECTIONLESS = 1
constant SYSCALL_XP1_CONNECT_DATA = 128
constant SYSCALL_XP1_DISCONNECT_DATA = 256
constant SYSCALL_XP1_EXPEDITED_DATA = 64
constant SYSCALL_XP1_GRACEFUL_CLOSE = 32
constant SYSCALL_XP1_GUARANTEED_DELIVERY = 2
constant SYSCALL_XP1_GUARANTEED_ORDER = 4
constant SYSCALL_XP1_IFS_HANDLES = 131072
constant SYSCALL_XP1_MESSAGE_ORIENTED = 8
constant SYSCALL_XP1_MULTIPOINT_CONTROL_PLANE = 2048
constant SYSCALL_XP1_MULTIPOINT_DATA_PLANE = 4096
constant SYSCALL_XP1_PARTIAL_MESSAGE = 262144
constant SYSCALL_XP1_PSEUDO_STREAM = 16
constant SYSCALL_XP1_QOS_SUPPORTED = 8192
constant SYSCALL_XP1_SAN_SUPPORT_SDP = 524288
constant SYSCALL_XP1_SUPPORT_BROADCAST = 512
constant SYSCALL_XP1_SUPPORT_MULTIPOINT = 1024
constant SYSCALL_XP1_UNI_RECV = 65536
constant SYSCALL_XP1_UNI_SEND = 32768

// ABI records and aliases
record AddrinfoW {
    flags: integer,
    family: integer,
    socktype: integer,
    protocol: integer,
    addrlen: integer,
    canonname: integer,
    addr: integer,
    next: integer,
}
record Filetime {
    lowdatetime: integer,
    highdatetime: integer,
}
record ByHandleFileInformation {
    fileattributes: integer,
    creationtime: Filetime,
    lastaccesstime: Filetime,
    lastwritetime: Filetime,
    volumeserialnumber: integer,
    filesizehigh: integer,
    filesizelow: integer,
    numberoflinks: integer,
    fileindexhigh: integer,
    fileindexlow: integer,
}
record CertTrustStatus {
    errorstatus: integer,
    infostatus: integer,
}
record CertInfo {
}
record CertContext {
    encodingtype: integer,
    encodedcert: integer,
    length: integer,
    certinfo: integer,
    store: integer,
}
record CertRevocationCrlInfo {
}
record CertRevocationInfo {
    size: integer,
    revocationresult: integer,
    revocationoid: integer,
    oidspecificinfo: integer,
    hasfreshnesstime: integer,
    freshnesstime: integer,
    crlinfo: integer,
}
record CertEnhKeyUsage {
    length: integer,
    usageidentifiers: integer,
}
record CertChainElement {
    size: integer,
    certcontext: integer,
    truststatus: CertTrustStatus,
    revocationinfo: integer,
    issuanceusage: integer,
    applicationusage: integer,
    extendederrorinfo: integer,
}
record CertTrustListInfo {
}
record CertSimpleChain {
    size: integer,
    truststatus: CertTrustStatus,
    numelements: integer,
    elements: integer,
    trustlistinfo: integer,
    hasrevocationfreshnesstime: integer,
    revocationfreshnesstime: integer,
}
record CertChainContext {
    size: integer,
    truststatus: CertTrustStatus,
    chaincount: integer,
    chains: integer,
    lowerqualitychaincount: integer,
    lowerqualitychains: integer,
    hasrevocationfreshnesstime: integer,
    revocationfreshnesstime: integer,
}
record CertUsageMatch {
    type_field: integer,
    usage: CertEnhKeyUsage,
}
record CertChainPara {
    size: integer,
    requestedusage: CertUsageMatch,
    requstedissuancepolicy: CertUsageMatch,
    urlretrievaltimeout: integer,
    checkrevocationfreshnesstime: integer,
    revocationfreshnesstime: integer,
    cacheresync: integer,
}
record CertChainPolicyPara {
    size: integer,
    flags: integer,
    extrapolicypara: integer,
}
record CertChainPolicyStatus {
    size: integer,
    error: integer,
    chainindex: integer,
    elementindex: integer,
    extrapolicystatus: integer,
}
record DLL {
    name: string,
    handle: integer,
}
record DLLError {
    err: integer,
    objname: string,
    msg: string,
}
record DNSMXData {
    nameexchange: integer,
    preference: integer,
    pad: integer,
}
record DNSPTRData {
    host: integer,
}
record DNSRecord {
    next: integer,
    name: integer,
    type_field: integer,
    length: integer,
    dw: integer,
    ttl: integer,
    reserved: integer,
    data: Bytes,
}
record DNSSRVData {
    target: integer,
    priority: integer,
    weight: integer,
    port: integer,
    pad: integer,
}
record DNSTXTData {
    stringcount: integer,
    stringarray: [integer],
}
record FileNotifyInformation {
    nextentryoffset: integer,
    action: integer,
    filenamelength: integer,
    filename: integer,
}
record GUID {
    data1: integer,
    data2: integer,
    data3: integer,
    data4: Bytes,
}
record Hostent {
    name: integer,
    aliases: integer,
    addrtype: integer,
    length: integer,
    addrlist: integer,
}
record IPMreq {
    multiaddr: Bytes,
    interface_field: Bytes,
}
record IPv6Mreq {
    multiaddr: Bytes,
    interface_field: integer,
}
record InterfaceInfo {
    flags: integer,
    address: Bytes,
    broadcastaddress: Bytes,
    netmask: Bytes,
}
record IpAddressString {
    string: Bytes,
}
record IpAddrString {
    next: integer,
    ipaddress: IpAddressString,
    ipmask: IpAddressString,
    context: integer,
}
record IpAdapterInfo {
    next: integer,
    comboindex: integer,
    adaptername: integer,
    description: integer,
    addresslength: integer,
    address: integer,
    index: integer,
    type_field: integer,
    dhcpenabled: integer,
    currentipaddress: integer,
    ipaddresslist: IpAddrString,
    gatewaylist: IpAddrString,
    dhcpserver: IpAddrString,
    havewins: boolean,
    primarywinsserver: IpAddrString,
    secondarywinsserver: IpAddrString,
    leaseobtained: integer,
    leaseexpires: integer,
}
record LazyDLL {
    name: string,
    handle: integer,
    loaded: boolean,
}
record LazyProc {
    name: string,
    dll_name: string,
    handle: integer,
    address: integer,
    resolved: boolean,
}
record Linger {
    onoff: integer,
    linger: integer,
}
record MibIfRow {
    name: integer,
    index: integer,
    type_field: integer,
    mtu: integer,
    speed: integer,
    physaddrlen: integer,
    physaddr: integer,
    adminstatus: integer,
    operstatus: integer,
    lastchange: integer,
    inoctets: integer,
    inucastpkts: integer,
    innucastpkts: integer,
    indiscards: integer,
    inerrors: integer,
    inunknownprotos: integer,
    outoctets: integer,
    outucastpkts: integer,
    outnucastpkts: integer,
    outdiscards: integer,
    outerrors: integer,
    outqlen: integer,
    descrlen: integer,
    descr: integer,
}
record Overlapped {
    internal: integer,
    internalhigh: integer,
    offset: integer,
    offsethigh: integer,
    hevent: integer,
}
record Proc {
    dll: integer,
    name: string,
}
record SecurityAttributes {
    length: integer,
    securitydescriptor: integer,
    inherithandle: integer,
}
record SysProcAttr {
    hidewindow: boolean,
    cmdline: string,
    creationflags: integer,
    token: integer,
    processattributes: integer,
    threadattributes: integer,
    noinherithandles: boolean,
    additionalinheritedhandles: [integer],
    parentprocess: integer,
}
record ProcAttr {
    dir: string,
    env: [string],
    files: [integer],
    sys: integer,
}
record ProcessEntry32 {
    size: integer,
    usage: integer,
    processid: integer,
    defaultheapid: integer,
    moduleid: integer,
    threads: integer,
    parentprocessid: integer,
    priclassbase: integer,
    flags: integer,
    exefile: integer,
}
record ProcessInformation {
    process: integer,
    thread: integer,
    processid: integer,
    threadid: integer,
}
record Protoent {
    name: integer,
    aliases: integer,
    proto: integer,
}
record RawSockaddr {
    family: integer,
    data: Bytes,
}
record RawSockaddrAny {
    addr: RawSockaddr,
    pad: Bytes,
}
record RawSockaddrInet4 {
    family: integer,
    port: integer,
    addr: Bytes,
    zero: Bytes,
}
record RawSockaddrInet6 {
    family: integer,
    port: integer,
    flowinfo: integer,
    addr: Bytes,
    scope_id: integer,
}
record RawSockaddrUnix {
    family: integer,
    path: integer,
}
record Rusage {
    creationtime: Filetime,
    exittime: Filetime,
    kerneltime: Filetime,
    usertime: Filetime,
}
record SIDAndAttributes {
    sid: integer,
    attributes: integer,
}
record SSLExtraCertChainPolicyPara {
    size: integer,
    authtype: integer,
    checks: integer,
    servername: integer,
}
record Servent {
    name: integer,
    aliases: integer,
    proto: integer,
    port: integer,
}
record SockaddrInet4 {
    port: integer,
    addr: Bytes,
}
record SockaddrInet6 {
    port: integer,
    zoneid: integer,
    addr: Bytes,
}
record SockaddrUnix {
    name: string,
}
record StartupInfo {
    cb: integer,
    desktop: integer,
    title: integer,
    x: integer,
    y: integer,
    xsize: integer,
    ysize: integer,
    xcountchars: integer,
    ycountchars: integer,
    fillattribute: integer,
    flags: integer,
    showwindow: integer,
    stdinput: integer,
    stdoutput: integer,
    stderr: integer,
}
record Systemtime {
    year: integer,
    month: integer,
    dayofweek: integer,
    day: integer,
    hour: integer,
    minute: integer,
    second: integer,
    milliseconds: integer,
}
record TCPKeepalive {
    onoff: integer,
    time: integer,
    interval: integer,
}
record Timespec {
    sec: integer,
    nsec: integer,
}
record Timeval {
    sec: integer,
    usec: integer,
}
record Timezoneinformation {
    bias: integer,
    standardname: [integer],
    standarddate: Systemtime,
    standardbias: integer,
    daylightname: [integer],
    daylightdate: Systemtime,
    daylightbias: integer,
}
record Tokenprimarygroup {
    primarygroup: integer,
}
record Tokenuser {
    user: SIDAndAttributes,
}
record TransmitFileBuffers {
    head: integer,
    headlength: integer,
    tail: integer,
    taillength: integer,
}
record UserInfo10 {
    name: integer,
    comment: integer,
    usrcomment: integer,
    fullname: integer,
}
record WSABuf {
    len: integer,
    buf: integer,
}
record WSAData {
    version: integer,
    highversion: integer,
    maxsockets: integer,
    maxudpdg: integer,
    vendorinfo: integer,
    description: integer,
    systemstatus: integer,
}
record WSAProtocolChain {
    chainlen: integer,
    chainentries: integer,
}
record WSAProtocolInfo {
    serviceflags1: integer,
    serviceflags2: integer,
    serviceflags3: integer,
    serviceflags4: integer,
    providerflags: integer,
    providerid: GUID,
    catalogentryid: integer,
    protocolchain: WSAProtocolChain,
    version: integer,
    addressfamily: integer,
    maxsockaddr: integer,
    minsockaddr: integer,
    sockettype: integer,
    protocol: integer,
    protocolmaxoffset: integer,
    networkbyteorder: integer,
    securityscheme: integer,
    messagesize: integer,
    providerreserved: integer,
    protocolname: integer,
}
record WaitStatus {
    exitcode: integer,
}
record Win32FileAttributeData {
    fileattributes: integer,
    creationtime: Filetime,
    lastaccesstime: Filetime,
    lastwritetime: Filetime,
    filesizehigh: integer,
    filesizelow: integer,
}
record Win32finddata {
    fileattributes: integer,
    creationtime: Filetime,
    lastaccesstime: Filetime,
    lastwritetime: Filetime,
    filesizehigh: integer,
    filesizelow: integer,
    reserved0: integer,
    reserved1: integer,
    filename: integer,
    alternatefilename: [integer],
}

alias Handle = integer
alias Errno = integer
alias Token = integer
alias Pointer = integer


// Portable helpers and data conversions mirroring Go's syscall package.

constant SYSCALL_ERRNO_BAD_NETPATH = 53
constant SYSCALL_ERRNO_NOT_SUPPORTED = 50
constant SYSCALL_ERRNO_CALL_NOT_IMPLEMENTED = 120

function syscall_escape_arg(argument: string) -> string {
    if argument.length() == 0 then {
        return "\"\""
    }
    let length = argument.length()
    let mutable special = false
    let mutable index = 0
    while index < length {
        let ch = argument[index]
        if ch == ' ' or ch == '\t' or ch == '\n' or ch == '\v' or ch == '"' then {
            special = true
        }
        index += 1
    }
    if not special then {
        return argument
    }
    let mutable out = "\""
    index = 0
    while index < length {
        let mutable slashes = 0
        while index < length and argument[index] == '\\' {
            slashes += 1
            index += 1
        }
        if index == length then {
            out = out + strings.repeat("\\", slashes * 2)
            index = length
        } else if argument[index] == '"' then {
            out = out + strings.repeat("\\", slashes * 2 + 1) + "\""
            index += 1
        } else {
            out = out + strings.repeat("\\", slashes) + argument[from index until index + 1]
            index += 1
        }
    }
    return out + "\""
}

function syscall_byte_slice_from_string(text: string) -> Result<Bytes, Error> {
    let data = bytes.from_string(text)
    let length = bytes.length(data)
    let mutable index = 0
    while index < length {
        when bytes.get(data, index) is {
            Option.some(value: byte) => {
                if byte == 0 then {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.invalid_input,
                        message: "syscall.ByteSliceFromString: string contains NUL byte"))
                }
            }
            Option.none => { }
        }
        index += 1
    }
    bytes.append(data, 0)
    return Result.ok(value: data)
}

function syscall_ntohs(value: integer) -> integer {
    return ((value & 255) * 256) + ((value / 256) & 255)
}

function syscall_nsec_to_filetime(nsec: integer) -> Filetime {
    let ticks = nsec / 100 + 116444736000000000
    let low = ticks & 4294967295
    let high = (ticks >> 32) & 4294967295
    return Filetime(lowdatetime: low, highdatetime: high)
}

function syscall_filetime_nanoseconds(ft: Filetime) -> integer {
    let ticks = ft.highdatetime * 4294967296 + ft.lowdatetime
    return (ticks - 116444736000000000) * 100
}

function syscall_nsec_to_timespec(nsec: integer) -> Timespec {
    let mutable sec = nsec / 1000000000
    let mutable rem = nsec % 1000000000
    if rem < 0 then {
        rem += 1000000000
        sec -= 1
        return Timespec(sec: sec, nsec: rem)
    }
    return Timespec(sec: sec, nsec: rem)
}

function syscall_nsec_to_timeval(nsec: integer) -> Timeval {
    let mutable sec = nsec / 1000000000
    let mutable rem = nsec % 1000000000
    if rem < 0 then {
        rem += 1000000000
        sec -= 1
    }
    let mutable usec = (rem + 999) / 1000
    if usec >= 1000000 then {
        usec -= 1000000
        sec += 1
    }
    return Timeval(sec: sec, usec: usec)
}

function syscall_timespec_unix(ts: Timespec) -> integer {
    return ts.sec
}

function syscall_timespec_nano(ts: Timespec) -> integer {
    return ts.sec * 1000000000 + ts.nsec
}

function syscall_timeval_unix(tv: Timeval) -> integer {
    return tv.sec
}

function syscall_timeval_nano(tv: Timeval) -> integer {
    return tv.sec * 1000000000 + tv.usec * 1000
}

function syscall_wait_status_exited(status: WaitStatus) -> boolean {
    return true
}

function syscall_wait_status_exit_status(status: WaitStatus) -> integer {
    return status.exitcode
}

function syscall_wait_status_signal(status: WaitStatus) -> integer {
    return -1
}

function syscall_wait_status_core_dump(status: WaitStatus) -> boolean {
    return false
}

function syscall_wait_status_stopped(status: WaitStatus) -> boolean {
    return false
}

function syscall_wait_status_continued(status: WaitStatus) -> boolean {
    return false
}

function syscall_wait_status_stop_signal(status: WaitStatus) -> integer {
    return -1
}

function syscall_wait_status_signaled(status: WaitStatus) -> boolean {
    return false
}

function syscall_wait_status_trap_cause(status: WaitStatus) -> integer {
    return -1
}

function syscall_errno_is(errno: integer, target: Error) -> boolean {
    let code = errors.kind_code(target.kind)
    if code == errors.kind_code(ErrorKind.permission_denied) then {
        return errno == SYSCALL_ERROR_ACCESS_DENIED or errno == SYSCALL_EACCES or errno == SYSCALL_EPERM
    }
    if code == errors.kind_code(ErrorKind.already_exists) then {
        return errno == SYSCALL_ERROR_ALREADY_EXISTS or errno == SYSCALL_ERROR_DIR_NOT_EMPTY or errno == SYSCALL_ERROR_FILE_EXISTS or errno == SYSCALL_EEXIST or errno == SYSCALL_ENOTEMPTY
    }
    if code == errors.kind_code(ErrorKind.not_found) then {
        return errno == SYSCALL_ERROR_FILE_NOT_FOUND or errno == SYSCALL_ERRNO_BAD_NETPATH or errno == SYSCALL_ERROR_PATH_NOT_FOUND or errno == SYSCALL_ENOENT
    }
    if code == errors.kind_code(ErrorKind.unsupported) then {
        return errno == SYSCALL_ERRNO_NOT_SUPPORTED or errno == SYSCALL_ERRNO_CALL_NOT_IMPLEMENTED or errno == SYSCALL_ENOSYS or errno == SYSCALL_ENOTSUP or errno == SYSCALL_EOPNOTSUPP or errno == SYSCALL_EWINDOWS
    }
    if code == errors.kind_code(ErrorKind.interrupted) then {
        return errno == SYSCALL_EINTR
    }
    if code == errors.kind_code(ErrorKind.would_block) then {
        return errno == SYSCALL_EAGAIN or errno == SYSCALL_EWOULDBLOCK
    }
    if code == errors.kind_code(ErrorKind.io_failure) then {
        return errno == SYSCALL_EIO
    }
    if code == errors.kind_code(ErrorKind.invalid_input) then {
        return errno == SYSCALL_EINVAL
    }
    if code == errors.kind_code(ErrorKind.out_of_range) then {
        return errno == SYSCALL_ERANGE or errno == SYSCALL_EOVERFLOW or errno == SYSCALL_ENAMETOOLONG
    }
    return false
}

function syscall_errno_timeout(errno: integer) -> boolean {
    return errno == SYSCALL_EAGAIN or errno == SYSCALL_EWOULDBLOCK or errno == SYSCALL_ETIMEDOUT
}

function syscall_errno_temporary(errno: integer) -> boolean {
    return errno == SYSCALL_EINTR or errno == SYSCALL_EMFILE or syscall_errno_timeout(errno)
}

function syscall_signal_string(sig: integer) -> string {
    if sig == 1 then { return "hangup" }
    if sig == 2 then { return "interrupt" }
    if sig == 3 then { return "quit" }
    if sig == 4 then { return "illegal instruction" }
    if sig == 5 then { return "trace/breakpoint trap" }
    if sig == 6 then { return "aborted" }
    if sig == 7 then { return "bus error" }
    if sig == 8 then { return "floating point exception" }
    if sig == 9 then { return "killed" }
    if sig == 10 then { return "user defined signal 1" }
    if sig == 11 then { return "segmentation fault" }
    if sig == 12 then { return "user defined signal 2" }
    if sig == 13 then { return "broken pipe" }
    if sig == 14 then { return "alarm clock" }
    if sig == 15 then { return "terminated" }
    if sig == 16 then { return "stack fault" }
    if sig == 17 then { return "child exited" }
    if sig == 18 then { return "continued" }
    if sig == 19 then { return "stopped (signal)" }
    if sig == 20 then { return "stopped" }
    if sig == 21 then { return "stopped (tty input)" }
    if sig == 22 then { return "stopped (tty output)" }
    if sig == 23 then { return "urgent I/O condition" }
    if sig == 24 then { return "CPU time limit exceeded" }
    if sig == 25 then { return "file size limit exceeded" }
    if sig == 26 then { return "virtual timer expired" }
    if sig == 27 then { return "profiling timer expired" }
    if sig == 28 then { return "window changed" }
    if sig == 29 then { return "I/O possible" }
    if sig == 30 then { return "power failure" }
    if sig == 31 then { return "bad system call" }
    return "signal " + string(sig)
}

function syscall_get_system_time_as_filetime() -> Filetime {
    let dt = time.now_utc()
    let converted = time.datetime_to_unix_nanoseconds(dt)
    let mutable nsec = 0
    when converted is {
        Result.ok(value: value) => { nsec = value }
        Result.error(problem: ignored) => { nsec = 0 }
    }
    return syscall_nsec_to_filetime(nsec)
}

function syscall_timeval_nanoseconds(tv: Timeval) -> integer {
    return (tv.sec * 1000000 + tv.usec) * 1000
}

function syscall_timespec_to_nsec(ts: Timespec) -> integer {
    return ts.sec * 1000000000 + ts.nsec
}

function syscall_utf16_from_string(text: string) -> Result<[integer], Error> {
    let raw = bytes.from_string(text)
    let length = bytes.length(raw)
    let mutable index = 0
    while index < length {
        when bytes.get(raw, index) is {
            Option.some(value: byte) => {
                if byte == 0 then {
                    return Result.error(problem: errors.new(
                        kind: ErrorKind.invalid_input,
                        message: "syscall.UTF16FromString: string contains NUL byte"))
                }
            }
            Option.none => { }
        }
        index += 1
    }
    let converted = utf8.to_utf16(text)
    let mutable units: [integer] = []
    index = 0
    while index < converted.length() {
        units.push(converted[index])
        index += 1
    }
    units.push(0)
    return Result.ok(value: units)
}

function syscall_utf16_to_string(units: [integer]) -> string {
    let count = units.length()
    let mutable out = new_string_builder()
    let mutable index = 0
    while index < count {
        let unit = units[index]
        if unit == 0 then {
            index = count
        } else if unit < 55296 or unit > 57343 then {
            out.append_char(unit as character)
            index += 1
        } else if unit >= 55296 and unit <= 56319 and index + 1 < count and units[index + 1] >= 56320 and units[index + 1] <= 57343 then {
            let code = 65536 + ((unit - 55296) << 10) + (units[index + 1] - 56320)
            out.append_char(code as character)
            index += 2
        } else {
            out.append_char(utf8.replacement_character())
            index += 1
        }
    }
    return out.to_string()
}

function syscall_string_to_utf16(text: string) -> [integer] {
    let converted = syscall_utf16_from_string(text)
    when converted is {
        Result.ok(value: units) => { return units }
        Result.error(problem: e) => { errors.panic(e.message) }
    }
}


// ---- dynamic library loading (portable winffi FFI wrappers) ----

function syscall_load_library(name: string) -> Result<integer, Error> {
    when winffi.load(name) is {
        Result.ok(value: handle) => { return Result.ok(value: handle) }
        Result.error(problem: _) => {
            return Result.error(problem: errors.new(
                kind: ErrorKind.not_found,
                message: "LoadLibrary: {name}: the specified module could not be found"))
        }
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.not_found,
        message: "LoadLibrary: {name}: the specified module could not be found"))
}

function syscall_free_library(handle: integer) -> Result<unit, Error> {
    if handle == 0 then {
        return Result.ok(value: ())
    }
    when winffi.close(handle) is {
        Result.ok(value: payload) => { return Result.ok(value: payload) }
        Result.error(problem: _) => {
            return Result.error(problem: errors.new(
                kind: ErrorKind.invalid_input,
                message: "FreeLibrary: invalid library handle"))
        }
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.invalid_input,
        message: "FreeLibrary: invalid library handle"))
}

function syscall_get_proc_address(handle: integer, name: string) -> Result<integer, Error> {
    if handle == 0 then {
        return Result.error(problem: errors.new(
            kind: ErrorKind.invalid_input,
            message: "GetProcAddress: invalid library handle"))
    }
    when winffi.lookup(handle, name) is {
        Result.ok(value: address) => { return Result.ok(value: address) }
        Result.error(problem: _) => {
            return Result.error(problem: errors.new(
                kind: ErrorKind.not_found,
                message: "GetProcAddress: procedure {name} could not be located"))
        }
    }
    return Result.error(problem: errors.new(
        kind: ErrorKind.not_found,
        message: "GetProcAddress: procedure {name} could not be located"))
}

function syscall_load_dll(name: string) -> Result<DLL, Error> {
    let loaded = syscall_load_library(name)
    when loaded is {
        Result.ok(value: handle) => {
            return Result.ok(value: DLL(name: name, handle: handle))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function syscall_must_load_dll(name: string) -> DLL {
    let loaded = syscall_load_dll(name)
    when loaded is {
        Result.ok(value: dll) => { return dll }
        Result.error(problem: e) => { errors.panic(e.message) }
    }
}

function syscall_dll_find_proc(dll: DLL, name: string) -> Result<Proc, Error> {
    let found = syscall_get_proc_address(dll.handle, name)
    when found is {
        Result.ok(value: address) => {
            return Result.ok(value: Proc(dll: dll.handle, name: name))
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function syscall_dll_must_find_proc(dll: DLL, name: string) -> Proc {
    let found = syscall_dll_find_proc(dll, name)
    when found is {
        Result.ok(value: proc) => { return proc }
        Result.error(problem: e) => { errors.panic(e.message) }
    }
}

function syscall_dll_release(dll: DLL) -> Result<unit, Error> {
    return syscall_free_library(dll.handle)
}

function syscall_proc_addr(proc: Proc) -> integer {
    let found = syscall_get_proc_address(proc.dll, proc.name)
    when found is {
        Result.ok(value: address) => { return address }
        Result.error(problem: e) => { errors.panic(e.message) }
    }
}

function syscall_proc_find(proc: Proc) -> Result<unit, Error> {
    let found = syscall_get_proc_address(proc.dll, proc.name)
    when found is {
        Result.ok(value: address) => { return Result.ok(value: ()) }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function syscall_new_lazy_dll(name: string) -> LazyDLL {
    return LazyDLL(name: name, handle: 0, loaded: false)
}

function syscall_lazy_dll_load(mutable dll: LazyDLL) -> Result<unit, Error> {
    if dll.loaded and dll.handle != 0 then {
        return Result.ok(value: ())
    }
    let loaded = syscall_load_library(dll.name)
    when loaded is {
        Result.ok(value: handle) => {
            dll.handle = handle
            dll.loaded = true
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function syscall_lazy_dll_handle(mutable dll: LazyDLL) -> integer {
    let loaded = syscall_lazy_dll_load(dll)
    when loaded is {
        Result.ok(value: _) => { return dll.handle }
        Result.error(problem: e) => { errors.panic(e.message) }
    }
}

function syscall_lazy_dll_new_proc(dll: LazyDLL, name: string) -> LazyProc {
    return LazyProc(
        name: name,
        dll_name: dll.name,
        handle: dll.handle,
        address: 0,
        resolved: false)
}

function syscall_lazy_proc_find(mutable proc: LazyProc) -> Result<unit, Error> {
    if proc.resolved and proc.address != 0 then {
        return Result.ok(value: ())
    }
    let mutable handle = proc.handle
    if handle == 0 then {
        let loaded = syscall_load_library(proc.dll_name)
        when loaded is {
            Result.ok(value: opened) => {
                handle = opened
                proc.handle = opened
            }
            Result.error(problem: e) => { return Result.error(problem: e) }
        }
    }
    let found = syscall_get_proc_address(handle, proc.name)
    when found is {
        Result.ok(value: address) => {
            proc.address = address
            proc.resolved = true
            return Result.ok(value: ())
        }
        Result.error(problem: e) => { return Result.error(problem: e) }
    }
}

function syscall_lazy_proc_addr(mutable proc: LazyProc) -> integer {
    let found = syscall_lazy_proc_find(proc)
    when found is {
        Result.ok(value: _) => { return proc.address }
        Result.error(problem: e) => { errors.panic(e.message) }
    }
}

function syscall_errno_error(errno: integer) -> string {
    if errno == 0 then { return "The operation completed successfully." }
    if syscall_errno_is(errno, errors.new(kind: ErrorKind.not_found, message: "")) then {
        return "The system cannot find the file specified."
    }
    if syscall_errno_is(errno, errors.new(kind: ErrorKind.permission_denied, message: "")) then {
        return "Access is denied."
    }
    if syscall_errno_is(errno, errors.new(kind: ErrorKind.already_exists, message: "")) then {
        return "The file exists."
    }
    if errno == SYSCALL_EINVAL then { return "The parameter is incorrect." }
    if errno == SYSCALL_EINTR then { return "The operation was interrupted." }
    if errno == SYSCALL_ETIMEDOUT then { return "The operation timed out." }
    if errno == SYSCALL_EAGAIN or errno == SYSCALL_EWOULDBLOCK then { return "The operation would block." }
    if errno == SYSCALL_EIO then { return "The I/O operation failed." }
    if errno == SYSCALL_ENOSPC then { return "There is not enough space on the disk." }
    if errno == SYSCALL_EPIPE then { return "The pipe has been ended." }
    if errno == SYSCALL_ENOMEM then { return "Not enough memory resources are available to process this command." }
    if errno == SYSCALL_EMFILE then { return "Too many open files." }
    if errno == SYSCALL_EBADF then { return "The handle is invalid." }
    if errno == SYSCALL_ENOTDIR then { return "The directory name is invalid." }
    if errno == SYSCALL_EISDIR then { return "The directory is not a file." }
    if errno == SYSCALL_ENAMETOOLONG then { return "The file name is too long." }
    if errno == SYSCALL_ERANGE or errno == SYSCALL_EOVERFLOW then { return "The data area passed to a system call is too small." }
    if syscall_errno_is(errno, errors.new(kind: ErrorKind.unsupported, message: "")) then {
        return "The operation is not supported."
    }
    return "errno {errno}"
}

function syscall_dll_error_error(problem: DLLError) -> string {
    if problem.msg.length() > 0 then {
        return "{problem.objname}: {problem.msg}"
    }
    return "{problem.objname}: {syscall_errno_error(problem.err)}"
}

function syscall_dll_error_unwrap(problem: DLLError) -> Error {
    return errors.new(
        kind: ErrorKind.other,
        message: syscall_dll_error_error(problem),
        code: problem.err)
}

// ---- platform constants and process helpers ----

constant SYSCALL_INVALID_HANDLE = -1
constant SYSCALL_TOKEN_ALL_ACCESS = 983551
constant SYSCALL_TOKEN_WRITE = 131296

function syscall_oid_pkix_kp_server_auth() -> Bytes {
    return bytes.from_string("1.3.6.1.5.5.7.3.1\x00")
}

function syscall_oid_server_gated_crypto() -> Bytes {
    return bytes.from_string("1.3.6.1.4.1.311.10.3.3\x00")
}

function syscall_oid_sgc_netscape() -> Bytes {
    return bytes.from_string("2.16.840.1.113730.4.1\x00")
}

record SyscallForkState {
    lock: Option<SyncRwLock>,
}

constant SYSCALL_FORK_STATE = SyscallForkState(lock: Option.none)

function syscall_fork_state_store(mutable state: SyscallForkState, value: SyncRwLock) {
    state.lock = Option.some(value: value)
}

function syscall_fork_lock() -> SyncRwLock {
    when SYSCALL_FORK_STATE.lock is {
        Option.some(value: existing) => { return existing }
        Option.none => {
            let created = sync.rwlock()
            syscall_fork_state_store(SYSCALL_FORK_STATE, created)
            return created
        }
    }
}

function syscall_seek(handle: integer, offset: integer, whence: integer) -> Result<integer, Error> {
    return filesystem.file_seek(File(handle: handle), offset, whence)
}
