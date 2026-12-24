// X standard library compatibility layer: Zig 0.17 misc declarations (module zigotherdecl)
//
// Generated declaration surface: records, enum choices, aliases and
// constants extracted from the Zig 0.17.1 standard library.

module zigotherdecl

record ZigOtherDecl_Node {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Node_2 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Handle {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_HexEscape {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Base64Decoder {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Base64DecoderWithIgnore {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Base64Encoder {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Codecs {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_path {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_path_ComponentIterator_Component {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_path_PathType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_path_Win32PathType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_path_WindowsPath_Kind {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Level {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_ScopeLevel {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_pdqContext {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_KV {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Leapsecond {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Timetype {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Transition {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Tz {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_AtomicsOpcode {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_BlockType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_ExternalKind {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_InitExpression {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Memory {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_MiscOpcode {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_NameSubsection {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Opcode {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_RefType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Section {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_SimdOpcode {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigOtherDecl_Valtype {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

choice ZigOtherChoice_SpawnConfig {
    default_stack_size
}

choice ZigOtherChoice_control_code {
    ack,
    bel,
    bs,
    can,
    cr,
    dc1,
    dc2,
    dc3,
    dc4,
    del,
    dle,
    em,
    enq,
    eot,
    esc,
    etb,
    etx,
    ff,
    fs,
    gs,
    ht,
    lf,
    nak,
    nul,
    rs,
    si,
    so,
    soh,
    stx,
    sub,
    syn,
    us,
    vt,
    xoff,
    xon
}

choice ZigOtherChoice_path_WindowsPath {
    kind
}

choice ZigOtherChoice_Limits {
    flags
}

alias ZigOtherAlias_Mode = integer

alias ZigOtherAlias_Limits_Flags = integer

constant ZIGOTHERDECL_POP = 0
constant ZIGOTHERDECL_FILEPERMISSIONS = 0
constant ZIGOTHERDECL_CWD = 0
constant ZIGOTHERDECL_DEBUG_IO = 0
constant ZIGOTHERDECL_DEBUG_THREADED_IO = 0
constant ZIGOTHERDECL_LOGTERMINALMODE = 0
constant ZIGOTHERDECL_CPUCOUNTERROR = 0
constant ZIGOTHERDECL_GETNAMEERROR = 0
constant ZIGOTHERDECL_SETNAMEERROR = 0
constant ZIGOTHERDECL_SPAWNCONFIG_DEFAULT_STACK_SIZE = 16777216
constant ZIGOTHERDECL_SPAWNERROR = 0
constant ZIGOTHERDECL_THREADHANDLE = 32
constant ZIGOTHERDECL_YIELDERROR = 0
constant ZIGOTHERDECL_MAX_NAME_LEN = 0
constant ZIGOTHERDECL_USE_PTHREADS = 0
constant ZIGOTHERDECL_HEXESCAPE_LOWER_CHARSET = 0
constant ZIGOTHERDECL_HEXESCAPE_UPPER_CHARSET = 0
constant ZIGOTHERDECL_CONTROL_CODE_XOFF = 3
constant ZIGOTHERDECL_CONTROL_CODE_XON = 1
constant ZIGOTHERDECL_ERROR = 0
constant ZIGOTHERDECL_STANDARD = 0
constant ZIGOTHERDECL_STANDARD_ALPHABET_CHARS = 0
constant ZIGOTHERDECL_STANDARD_NO_PAD = 0
constant ZIGOTHERDECL_URL_SAFE = 0
constant ZIGOTHERDECL_URL_SAFE_ALPHABET_CHARS = 0
constant ZIGOTHERDECL_URL_SAFE_NO_PAD = 0
constant ZIGOTHERDECL_BASE64_ALPHABET = 0
constant ZIGOTHERDECL_PATH_NATIVECOMPONENTITERATOR = 0
constant ZIGOTHERDECL_PATH_DELIMITER = 0
constant ZIGOTHERDECL_PATH_DELIMITER_POSIX = 58
constant ZIGOTHERDECL_PATH_DELIMITER_WINDOWS = 0
constant ZIGOTHERDECL_PATH_FMTASUTF8LOSSY = 8
constant ZIGOTHERDECL_PATH_FMTWTF16LEASUTF8LOSSY = 0
constant ZIGOTHERDECL_PATH_RELATIVE = 0
constant ZIGOTHERDECL_PATH_RELATIVEPOSIX = 0
constant ZIGOTHERDECL_PATH_RELATIVEWINDOWS = 0
constant ZIGOTHERDECL_PATH_SEP = 0
constant ZIGOTHERDECL_PATH_SEP_POSIX = 47
constant ZIGOTHERDECL_PATH_SEP_STR = 0
constant ZIGOTHERDECL_PATH_SEP_STR_POSIX = 0
constant ZIGOTHERDECL_PATH_SEP_STR_WINDOWS = 0
constant ZIGOTHERDECL_PATH_SEP_WINDOWS = 0
constant ZIGOTHERDECL_DEBUG = 0
constant ZIGOTHERDECL_DEFAULT = 0
constant ZIGOTHERDECL_DEFAULT_LEVEL = 0
constant ZIGOTHERDECL_DEFAULT_LOG_SCOPE = 0
constant ZIGOTHERDECL_ERR = 0
constant ZIGOTHERDECL_INFO = 0
constant ZIGOTHERDECL_TERMINALMODE = 0
constant ZIGOTHERDECL_WARN = 0
constant ZIGOTHERDECL_ELEMENT_TYPE = 112
constant ZIGOTHERDECL_FUNCTION_TYPE = 96
constant ZIGOTHERDECL_MAGIC = 0
constant ZIGOTHERDECL_PAGE_SIZE = 65536
constant ZIGOTHERDECL_RESULT_TYPE = 64
constant ZIGOTHERDECL_VERSION = 0

// Package-root namespace markers for std.* module declarations.
record ZigOtherRoot_ArrayHashMapUnmanaged {
    value: integer,
}
record ZigOtherRoot_ArrayList {
    value: integer,
}
record ZigOtherRoot_ArrayListAligned {
    value: integer,
}
record ZigOtherRoot_ArrayListAlignedUnmanaged {
    value: integer,
}
record ZigOtherRoot_ArrayListUnmanaged {
    value: integer,
}
record ZigOtherRoot_AutoArrayHashMapUnmanaged {
    value: integer,
}
record ZigOtherRoot_AutoHashMap {
    value: integer,
}
record ZigOtherRoot_AutoHashMapUnmanaged {
    value: integer,
}
record ZigOtherRoot_BitStack {
    value: integer,
}
record ZigOtherRoot_BufMap {
    value: integer,
}
record ZigOtherRoot_BufSet {
    value: integer,
}
record ZigOtherRoot_Deque {
    value: integer,
}
record ZigOtherRoot_DoublyLinkedList {
    value: integer,
}
record ZigOtherRoot_DynLib {
    value: integer,
}
record ZigOtherRoot_DynamicBitSet {
    value: integer,
}
record ZigOtherRoot_DynamicBitSetUnmanaged {
    value: integer,
}
record ZigOtherRoot_EnumArray {
    value: integer,
}
record ZigOtherRoot_EnumMap {
    value: integer,
}
record ZigOtherRoot_EnumSet {
    value: integer,
}
record ZigOtherRoot_HashMap {
    value: integer,
}
record ZigOtherRoot_HashMapUnmanaged {
    value: integer,
}
record ZigOtherRoot_MultiArrayList {
    value: integer,
}
record ZigOtherRoot_Options {
    value: integer,
}
record ZigOtherRoot_PriorityDequeue {
    value: integer,
}
record ZigOtherRoot_PriorityQueue {
    value: integer,
}
record ZigOtherRoot_SemanticVersion {
    value: integer,
}
record ZigOtherRoot_SemanticVersion_Range {
    value: integer,
}
record ZigOtherRoot_SinglyLinkedList {
    value: integer,
}
record ZigOtherRoot_StaticBitSet {
    value: integer,
}
record ZigOtherRoot_StaticStringMap {
    value: integer,
}
record ZigOtherRoot_StaticStringMapWithEql {
    value: integer,
}
record ZigOtherRoot_StringArrayHashMapUnmanaged {
    value: integer,
}
record ZigOtherRoot_StringHashMap {
    value: integer,
}
record ZigOtherRoot_StringHashMapUnmanaged {
    value: integer,
}
record ZigOtherRoot_Thread {
    value: integer,
}
record ZigOtherRoot_Treap {
    value: integer,
}
record ZigOtherRoot_Uri {
    value: integer,
}
record ZigOtherRoot_ascii {
    value: integer,
}
record ZigOtherRoot_atomic {
    value: integer,
}
record ZigOtherRoot_base64 {
    value: integer,
}
record ZigOtherRoot_builtin {
    value: integer,
}
record ZigOtherRoot_c {
    value: integer,
}
record ZigOtherRoot_coff {
    value: integer,
}
record ZigOtherRoot_dwarf {
    value: integer,
}
record ZigOtherRoot_elf {
    value: integer,
}
record ZigOtherRoot_leb {
    value: integer,
}
record ZigOtherRoot_macho {
    value: integer,
}
record ZigOtherRoot_options {
    value: integer,
}
record ZigOtherRoot_os {
    value: integer,
}
record ZigOtherRoot_pdb {
    value: integer,
}
record ZigOtherRoot_pie {
    value: integer,
}
record ZigOtherRoot_posix {
    value: integer,
}
record ZigOtherRoot_simd {
    value: integer,
}
record ZigOtherRoot_sort {
    value: integer,
}
record ZigOtherRoot_start {
    value: integer,
}
record ZigOtherRoot_static_string_map {
    value: integer,
}
record ZigOtherRoot_tar {
    value: integer,
}
record ZigOtherRoot_wasm {
    value: integer,
}
