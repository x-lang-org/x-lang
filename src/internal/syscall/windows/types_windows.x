// Copyright 2024 The Go Authors. All rights reserved.
// Use of this source code is governed by a BSD-style
// license that can be found in the LICENSE file.

// Translated from go1.27.5 src/internal/syscall/windows/types_windows.go
module windows

import internal.runtime.syscall.windows
import syscall
import unsafe

export const TCP_KEEPIDLE = 0x03

export const TCP_KEEPCNT = 0x10

export const TCP_KEEPINTVL = 0x11

export const SIO_UDP_NETRESET = syscall::IOC_IN | syscall::IOC_VENDOR | 15

export const FILE_READ_DATA = 0x00000001

export const FILE_READ_ATTRIBUTES = 0x00000080

export const FILE_READ_EA = 0x00000008

export const FILE_WRITE_DATA = 0x00000002

export const FILE_WRITE_ATTRIBUTES = 0x00000100

export const FILE_WRITE_EA = 0x00000010

export const FILE_APPEND_DATA = 0x00000004

export const FILE_EXECUTE = 0x00000020

export const FILE_GENERIC_READ = STANDARD_RIGHTS_READ | FILE_READ_DATA | FILE_READ_ATTRIBUTES | FILE_READ_EA | SYNCHRONIZE

export const FILE_GENERIC_WRITE = STANDARD_RIGHTS_WRITE | FILE_WRITE_DATA | FILE_WRITE_ATTRIBUTES | FILE_WRITE_EA | FILE_APPEND_DATA | SYNCHRONIZE

export const FILE_GENERIC_EXECUTE = STANDARD_RIGHTS_EXECUTE | FILE_READ_ATTRIBUTES | FILE_EXECUTE | SYNCHRONIZE

export const FILE_LIST_DIRECTORY = 0x00000001

export const FILE_TRAVERSE = 0x00000020

export const FILE_SHARE_READ = 0x00000001

export const FILE_SHARE_WRITE = 0x00000002

export const FILE_SHARE_DELETE = 0x00000004

export const FILE_ATTRIBUTE_READONLY = 0x00000001

export const FILE_ATTRIBUTE_HIDDEN = 0x00000002

export const FILE_ATTRIBUTE_SYSTEM = 0x00000004

export const FILE_ATTRIBUTE_DIRECTORY = 0x00000010

export const FILE_ATTRIBUTE_ARCHIVE = 0x00000020

export const FILE_ATTRIBUTE_DEVICE = 0x00000040

export const FILE_ATTRIBUTE_NORMAL = 0x00000080

export const FILE_ATTRIBUTE_TEMPORARY = 0x00000100

export const FILE_ATTRIBUTE_SPARSE_FILE = 0x00000200

export const FILE_ATTRIBUTE_REPARSE_POINT = 0x00000400

export const FILE_ATTRIBUTE_COMPRESSED = 0x00000800

export const FILE_ATTRIBUTE_OFFLINE = 0x00001000

export const FILE_ATTRIBUTE_NOT_CONTENT_INDEXED = 0x00002000

export const FILE_ATTRIBUTE_ENCRYPTED = 0x00004000

export const FILE_ATTRIBUTE_INTEGRITY_STREAM = 0x00008000

export const FILE_ATTRIBUTE_VIRTUAL = 0x00010000

export const FILE_ATTRIBUTE_NO_SCRUB_DATA = 0x00020000

export const FILE_ATTRIBUTE_RECALL_ON_OPEN = 0x00040000

export const FILE_ATTRIBUTE_RECALL_ON_DATA_ACCESS = 0x00400000

export const INVALID_FILE_ATTRIBUTES = 0xffffffff

// https://learn.microsoft.com/en-us/windows/win32/secauthz/access-mask
export type ACCESS_MASK = uint32

export const DELETE = 0x00010000

export const READ_CONTROL = 0x00020000

export const WRITE_DAC = 0x00040000

export const WRITE_OWNER = 0x00080000

export const SYNCHRONIZE = 0x00100000

export const STANDARD_RIGHTS_REQUIRED = 0x000F0000

export const STANDARD_RIGHTS_READ = READ_CONTROL

export const STANDARD_RIGHTS_WRITE = READ_CONTROL

export const STANDARD_RIGHTS_EXECUTE = READ_CONTROL

export const STANDARD_RIGHTS_ALL = 0x001F0000

export const SPECIFIC_RIGHTS_ALL = 0x0000FFFF

export const ACCESS_SYSTEM_SECURITY = 0x01000000

export const MAXIMUM_ALLOWED = 0x02000000

export const GENERIC_READ = 0x80000000

export const GENERIC_WRITE = 0x40000000

export const GENERIC_EXECUTE = 0x20000000

export const GENERIC_ALL = 0x10000000

// https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/wdm/ns-wdm-_acl
export struct ACL {
    export acl_revision: byte,
    export sbz1: byte,
    export acl_size: uint16,
    export ace_count: uint16,
    export sbz2: uint16,
}

// https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/wdm/ns-wdm-_io_status_block
export struct IO_STATUS_BLOCK {
    export status: NTStatus,
    export information: uintptr,
}

// https://learn.microsoft.com/en-us/windows/win32/api/ntdef/ns-ntdef-_object_attributes
export struct OBJECT_ATTRIBUTES {
    export length: uint32,
    export root_directory: syscall::Handle,
    export object_name: &NTUnicodeString,
    export attributes: uint32,
    export security_descriptor: &SECURITY_DESCRIPTOR,
    export security_qo_s: &SECURITY_QUALITY_OF_SERVICE,
}

// OBJECT_ATTRIBUTES.init sets o's RootDirectory, ObjectName, and Length.
function (mutable o: &OBJECT_ATTRIBUTES).init(root: syscall::Handle, mutable name: string) -> Error {
    if name == "." {
        name = ""
    }
    let (object_name, err) = new_nt_unicode_string(name)
    if err != nil {
        return err
    }
    o.object_name = object_name
    if root != syscall::INVALID_HANDLE {
        o.root_directory = root
    }
    o.length = unsafe::sizeof(*o) as uint32
    return nil
}

export const OBJ_INHERIT = 0x00000002

export const OBJ_PERMANENT = 0x00000010

export const OBJ_EXCLUSIVE = 0x00000020

export const OBJ_CASE_INSENSITIVE = 0x00000040

export const OBJ_OPENIF = 0x00000080

export const OBJ_OPENLINK = 0x00000100

export const OBJ_KERNEL_HANDLE = 0x00000200

export const OBJ_FORCE_ACCESS_CHECK = 0x00000400

export const OBJ_IGNORE_IMPERSONATED_DEVICEMAP = 0x00000800

export const OBJ_DONT_REPARSE = 0x00001000

export const OBJ_VALID_ATTRIBUTES = 0x00001FF2

// https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/ntifs/ns-ntifs-_security_descriptor
export struct SECURITY_DESCRIPTOR {
    revision: byte,
    sbz1: byte,
    control: SECURITY_DESCRIPTOR_CONTROL,
    owner: &syscall::SID,
    group: &syscall::SID,
    sacl: &ACL,
    dacl: &ACL,
}

// https://learn.microsoft.com/en-us/windows-hardware/drivers/ifs/security-descriptor-control
export type SECURITY_DESCRIPTOR_CONTROL = uint16

// https://learn.microsoft.com/en-us/windows/win32/api/winnt/ns-winnt-security_quality_of_service
export struct SECURITY_QUALITY_OF_SERVICE {
    export length: uint32,
    export impersonation_level: uint32,
    export context_tracking_mode: byte,
    export effective_only: byte,
}

export const O_FILE_FLAG_OPEN_NO_RECALL = 0x00100000

export const O_FILE_FLAG_OPEN_REPARSE_POINT = 0x00200000

export const O_FILE_FLAG_SESSION_AWARE = 0x00800000

export const O_FILE_FLAG_POSIX_SEMANTICS = 0x01000000

export const O_FILE_FLAG_BACKUP_SEMANTICS = 0x02000000

export const O_FILE_FLAG_DELETE_ON_CLOSE = 0x04000000

export const O_FILE_FLAG_SEQUENTIAL_SCAN = 0x08000000

export const O_FILE_FLAG_RANDOM_ACCESS = 0x10000000

export const O_FILE_FLAG_NO_BUFFERING = 0x20000000

export const O_FILE_FLAG_OVERLAPPED = 0x40000000

export const O_FILE_FLAG_WRITE_THROUGH = 0x80000000

// CreateDisposition flags for NtCreateFile and NtCreateNamedPipeFile.
export const FILE_SUPERSEDE = 0x00000000

export const FILE_OPEN = 0x00000001

export const FILE_CREATE = 0x00000002

export const FILE_OPEN_IF = 0x00000003

export const FILE_OVERWRITE = 0x00000004

export const FILE_OVERWRITE_IF = 0x00000005

export const FILE_MAXIMUM_DISPOSITION = 0x00000005

// CreateOptions flags for NtCreateFile and NtCreateNamedPipeFile.
export const FILE_DIRECTORY_FILE = 0x00000001

export const FILE_WRITE_THROUGH = 0x00000002

export const FILE_SEQUENTIAL_ONLY = 0x00000004

export const FILE_NO_INTERMEDIATE_BUFFERING = 0x00000008

export const FILE_SYNCHRONOUS_IO_ALERT = 0x00000010

export const FILE_SYNCHRONOUS_IO_NONALERT = 0x00000020

export const FILE_NON_DIRECTORY_FILE = 0x00000040

export const FILE_CREATE_TREE_CONNECTION = 0x00000080

export const FILE_COMPLETE_IF_OPLOCKED = 0x00000100

export const FILE_NO_EA_KNOWLEDGE = 0x00000200

export const FILE_OPEN_REMOTE_INSTANCE = 0x00000400

export const FILE_RANDOM_ACCESS = 0x00000800

export const FILE_DELETE_ON_CLOSE = 0x00001000

export const FILE_OPEN_BY_FILE_ID = 0x00002000

export const FILE_OPEN_FOR_BACKUP_INTENT = 0x00004000

export const FILE_NO_COMPRESSION = 0x00008000

export const FILE_OPEN_REQUIRING_OPLOCK = 0x00010000

export const FILE_DISALLOW_EXCLUSIVE = 0x00020000

export const FILE_SESSION_AWARE = 0x00040000

export const FILE_RESERVE_OPFILTER = 0x00100000

export const FILE_OPEN_REPARSE_POINT = 0x00200000

export const FILE_OPEN_NO_RECALL = 0x00400000

export const FILE_OPEN_FOR_FREE_SPACE_QUERY = 0x00800000

// https://learn.microsoft.com/en-us/windows/win32/api/winbase/ns-winbase-file_disposition_info
export struct FILE_DISPOSITION_INFO {
    export delete_file: byte,
}

// https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/ntddk/ns-ntddk-_file_disposition_information
export struct FILE_DISPOSITION_INFORMATION {
    export delete_file: byte,
}

// https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/ntddk/ns-ntddk-_file_disposition_information_ex
export struct FILE_DISPOSITION_INFORMATION_EX {
    export flags: uint32,
}

export const FILE_DISPOSITION_DO_NOT_DELETE = 0x00000000

export const FILE_DISPOSITION_DELETE = 0x00000001

export const FILE_DISPOSITION_POSIX_SEMANTICS = 0x00000002

export const FILE_DISPOSITION_FORCE_IMAGE_SECTION_CHECK = 0x00000004

export const FILE_DISPOSITION_ON_CLOSE = 0x00000008

export const FILE_DISPOSITION_IGNORE_READONLY_ATTRIBUTE = 0x00000010

export const FILE_RENAME_REPLACE_IF_EXISTS = 0x00000001

export const FILE_RENAME_POSIX_SEMANTICS = 0x00000002

// https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/ntifs/ns-ntifs-_file_rename_information
export struct FILE_RENAME_INFORMATION {
    export replace_if_exists: byte,
    export root_directory: syscall::Handle,
    export file_name_length: uint32,
    export file_name: [uint16; syscall::MAX_PATH],
}

// https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/ntifs/ns-ntifs-_file_rename_information
export struct FILE_RENAME_INFORMATION_EX {
    export flags: uint32,
    export root_directory: syscall::Handle,
    export file_name_length: uint32,
    export file_name: [uint16; syscall::MAX_PATH],
}

// https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/ntifs/ns-ntifs-_file_link_information
export struct FILE_LINK_INFORMATION {
    export replace_if_exists: byte,
    export root_directory: syscall::Handle,
    export file_name_length: uint32,
    export file_name: [uint16; syscall::MAX_PATH],
}

export const FILE_IO_COMPLETION_NOTIFICATION_INFORMATION_inner = 41

export const FILE_REPLACE_COMPLETION_INFORMATION = 61

export struct FILE_IO_COMPLETION_NOTIFICATION_INFORMATION {
    export flags: uint32,
}

// https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/ntifs/ns-ntifs-_file_completion_information
export struct FILE_COMPLETION_INFORMATION {
    export port: syscall::Handle,
    export key: uintptr,
}

// https://learn.microsoft.com/en-us/windows/win32/api/winnt/ns-winnt-osversioninfoexa
// https://learn.microsoft.com/en-us/windows-hardware/drivers/ddi/wdm/ns-wdm-_osversioninfoexw
export const VER_NT_WORKSTATION = 0x0000001

export alias MemoryBasicInformation = windows::MemoryBasicInformation

export alias Context = windows::Context

export const FILE_FLAGS_MASK = 0xFFF00000

export const VALID_FILE_FLAGS_MASK = O_FILE_FLAG_OPEN_REPARSE_POINT | O_FILE_FLAG_BACKUP_SEMANTICS | O_FILE_FLAG_OVERLAPPED | O_FILE_FLAG_OPEN_NO_RECALL | O_FILE_FLAG_SESSION_AWARE | O_FILE_FLAG_POSIX_SEMANTICS | O_FILE_FLAG_DELETE_ON_CLOSE | O_FILE_FLAG_SEQUENTIAL_SCAN | O_FILE_FLAG_NO_BUFFERING | O_FILE_FLAG_RANDOM_ACCESS | O_FILE_FLAG_WRITE_THROUGH

// https://msdn.microsoft.com/en-us/library/windows/desktop/aa379636.aspx
export struct TRUSTEE {
    export multiple_trustee: &TRUSTEE,
    export multiple_trustee_operation: uint32,
    export trustee_form: uint32,
    export trustee_type: uint32,
    export name: uintptr,
}

export const TRUSTEE_IS_SID = 0x0

export const TRUSTEE_IS_NAME = 0x1

export const TRUSTEE_BAD_FORM = 0x2

export const TRUSTEE_IS_OBJECTS_AND_SID = 0x3

export const TRUSTEE_IS_OBJECTS_AND_NAME = 0x4

// https://msdn.microsoft.com/en-us/library/windows/desktop/aa446627.aspx
export struct EXPLICIT_ACCESS {
    export access_permissions: uint32,
    export access_mode: uint32,
    export inheritance: uint32,
    export trustee: TRUSTEE,
}

export const NOT_USED_ACCESS = 0x0

export const GRANT_ACCESS = 0x1

export const SET_ACCESS = 0x2

export const DENY_ACCESS = 0x3

export const REVOKE_ACCESS = 0x4

export const SET_AUDIT_SUCCESS = 0x5

export const SET_AUDIT_FAILURE = 0x6

export const NO_INHERITANCE = 0x0

export const SUB_OBJECTS_ONLY_INHERIT = 0x1

export const SUB_CONTAINERS_ONLY_INHERIT = 0x2

export const SUB_CONTAINERS_AND_OBJECTS_INHERIT = 0x3

export const INHERIT_NO_PROPAGATE = 0x4

export const INHERIT_ONLY = 0x8

export const SE_UNKNOWN_OBJECT_TYPE = 0x0

export const SE_FILE_OBJECT = 0x1

export const SE_SERVICE = 0x2

export const SE_PRINTER = 0x3

export const SE_REGISTRY_KEY = 0x4

export const SE_LMSHARE = 0x5

export const SE_KERNEL_OBJECT = 0x6

export const SE_WINDOW_OBJECT = 0x7

export const SE_DS_OBJECT = 0x8

export const SE_DS_OBJECT_ALL = 0x9

export const SE_PROVIDER_DEFINED_OBJECT = 0xa

export const SE_WMIGUID_OBJECT = 0xb

export const SE_REGISTRY_WOW64_32_KEY = 0xc

export const SE_REGISTRY_WOW64_64_KEY = 0xd

export const OWNER_SECURITY_INFORMATION = 0x00000001

export const GROUP_SECURITY_INFORMATION = 0x00000002

export const DACL_SECURITY_INFORMATION = 0x00000004

export const SACL_SECURITY_INFORMATION = 0x00000008

export const LABEL_SECURITY_INFORMATION = 0x00000010

export const UNPROTECTED_SACL_SECURITY_INFORMATION = 0x10000000

export const UNPROTECTED_DACL_SECURITY_INFORMATION = 0x20000000

export const PROTECTED_SACL_SECURITY_INFORMATION = 0x40000000

export const PROTECTED_DACL_SECURITY_INFORMATION = 0x80000000

export const ATTRIBUTE_SECURITY_INFORMATION = 0x00000020

export const SCOPE_SECURITY_INFORMATION = 0x00000040

export const PROCESS_TRUST_LABEL_SECURITY_INFORMATION = 0x00000080

export const BACKUP_SECURITY_INFORMATION = 0x00010000

export const PF_ARM_64_BIT_LOADSTORE_ATOMIC = 25

export const PF_ARM_DIVIDE_INSTRUCTION_AVAILABLE = 24

export const PF_ARM_EXTERNAL_CACHE_AVAILABLE = 26

export const PF_ARM_FMAC_INSTRUCTIONS_AVAILABLE = 27

export const PF_ARM_VFP_32_REGISTERS_AVAILABLE = 18

export const PF_3_DNOW_INSTRUCTIONS_AVAILABLE = 7

export const PF_CHANNELS_ENABLED = 16

export const PF_COMPARE_EXCHANGE_DOUBLE = 2

export const PF_COMPARE_EXCHANGE128 = 14

export const PF_COMPARE64_EXCHANGE128 = 15

export const PF_FASTFAIL_AVAILABLE = 23

export const PF_FLOATING_POINT_EMULATED = 1

export const PF_FLOATING_POINT_PRECISION_ERRATA = 0

export const PF_MMX_INSTRUCTIONS_AVAILABLE = 3

export const PF_NX_ENABLED = 12

export const PF_PAE_ENABLED = 9

export const PF_RDTSC_INSTRUCTION_AVAILABLE = 8

export const PF_RDWRFSGSBASE_AVAILABLE = 22

export const PF_SECOND_LEVEL_ADDRESS_TRANSLATION = 20

export const PF_SSE3_INSTRUCTIONS_AVAILABLE = 13

export const PF_SSSE3_INSTRUCTIONS_AVAILABLE = 36

export const PF_SSE4_1_INSTRUCTIONS_AVAILABLE = 37

export const PF_SSE4_2_INSTRUCTIONS_AVAILABLE = 38

export const PF_AVX_INSTRUCTIONS_AVAILABLE = 39

export const PF_AVX2_INSTRUCTIONS_AVAILABLE = 40

export const PF_AVX512_F_INSTRUCTIONS_AVAILABLE = 41

export const PF_VIRT_FIRMWARE_ENABLED = 21

export const PF_XMMI_INSTRUCTIONS_AVAILABLE = 6

export const PF_XMMI64_INSTRUCTIONS_AVAILABLE = 10

export const PF_XSAVE_ENABLED = 17

export const PF_ARM_V8_INSTRUCTIONS_AVAILABLE = 29

export const PF_ARM_V8_CRYPTO_INSTRUCTIONS_AVAILABLE = 30

export const PF_ARM_V8_CRC32_INSTRUCTIONS_AVAILABLE = 31

export const PF_ARM_V81_ATOMIC_INSTRUCTIONS_AVAILABLE = 34

export const PF_ARM_V82_DP_INSTRUCTIONS_AVAILABLE = 43

export const PF_ARM_V83_JSCVT_INSTRUCTIONS_AVAILABLE = 44

export const PF_ARM_V83_LRCPC_INSTRUCTIONS_AVAILABLE = 45

export const PF_ARM_SVE_INSTRUCTIONS_AVAILABLE = 46

export const PF_ARM_SVE2_INSTRUCTIONS_AVAILABLE = 47

export const PF_ARM_SVE2_1_INSTRUCTIONS_AVAILABLE = 48

export const PF_ARM_SVE_AES_INSTRUCTIONS_AVAILABLE = 49

export const PF_ARM_SVE_PMULL128_INSTRUCTIONS_AVAILABLE = 50

export const PF_ARM_SVE_BITPERM_INSTRUCTIONS_AVAILABLE = 51

export const PF_ARM_SVE_BF16_INSTRUCTIONS_AVAILABLE = 52

export const PF_ARM_SVE_EBF16_INSTRUCTIONS_AVAILABLE = 53

export const PF_ARM_SVE_B16_B16_INSTRUCTIONS_AVAILABLE = 54

export const PF_ARM_SVE_SHA3_INSTRUCTIONS_AVAILABLE = 55

export const PF_ARM_SVE_SM4_INSTRUCTIONS_AVAILABLE = 56

export const PF_ARM_SVE_I8_MM_INSTRUCTIONS_AVAILABLE = 57

export const PF_ARM_SVE_F32_MM_INSTRUCTIONS_AVAILABLE = 58

export const PF_ARM_SVE_F64_MM_INSTRUCTIONS_AVAILABLE = 59

export const PF_BMI2_INSTRUCTIONS_AVAILABLE = 60

export const PF_MOVDIR64_B_INSTRUCTION_AVAILABLE = 61

export const PF_ARM_LSE2_AVAILABLE = 62

export const PF_ARM_SHA3_INSTRUCTIONS_AVAILABLE = 64

export const PF_ARM_SHA512_INSTRUCTIONS_AVAILABLE = 65

export const PF_ARM_V82_I8_MM_INSTRUCTIONS_AVAILABLE = 66

export const PF_ARM_V82_FP16_INSTRUCTIONS_AVAILABLE = 67

export const PF_ARM_V86_BF16_INSTRUCTIONS_AVAILABLE = 68

export const PF_ARM_V86_EBF16_INSTRUCTIONS_AVAILABLE = 69

export const PF_ARM_SME_INSTRUCTIONS_AVAILABLE = 70

export const PF_ARM_SME2_INSTRUCTIONS_AVAILABLE = 71

export const PF_ARM_SME2_1_INSTRUCTIONS_AVAILABLE = 72

export const PF_ARM_SME2_2_INSTRUCTIONS_AVAILABLE = 73

export const PF_ARM_SME_AES_INSTRUCTIONS_AVAILABLE = 74

export const PF_ARM_SME_SBITPERM_INSTRUCTIONS_AVAILABLE = 75

export const PF_ARM_SME_SF8_MM4_INSTRUCTIONS_AVAILABLE = 76

export const PF_ARM_SME_SF8_MM8_INSTRUCTIONS_AVAILABLE = 77

export const PF_ARM_SME_SF8_DP2_INSTRUCTIONS_AVAILABLE = 78

export const PF_ARM_SME_SF8_DP4_INSTRUCTIONS_AVAILABLE = 79

export const PF_ARM_SME_SF8_FMA_INSTRUCTIONS_AVAILABLE = 80

export const PF_ARM_SME_F8_F32_INSTRUCTIONS_AVAILABLE = 81

export const PF_ARM_SME_F8_F16_INSTRUCTIONS_AVAILABLE = 82

export const PF_ARM_SME_F16_F16_INSTRUCTIONS_AVAILABLE = 83

export const PF_ARM_SME_B16_B16_INSTRUCTIONS_AVAILABLE = 84

export const PF_ARM_SME_F64_F64_INSTRUCTIONS_AVAILABLE = 85

export const PF_ARM_SME_I16_I64_INSTRUCTIONS_AVAILABLE = 86

export const PF_ARM_SME_LU_TV2_INSTRUCTIONS_AVAILABLE = 87

export const PF_ARM_SME_FA64_INSTRUCTIONS_AVAILABLE = 88

export const PF_UMONITOR_INSTRUCTION_AVAILABLE = 89
