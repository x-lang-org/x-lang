// X standard library compatibility layer: Zig 0.17 process declarations (std.process) (module zigprocessdecl)
//
// Generated declaration surface: records, enum choices, aliases and
// constants extracted from the Zig 0.17.1 standard library.

module zigprocessdecl

record ZigProcessDecl_ArgExpansion {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Args {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Args_Iterator {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Args_Iterator_InitError {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Args_Iterator_Posix {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Args_Iterator_Wasi {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Args_Iterator_Windows {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Args_IteratorGeneralOptions {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Child {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Child_Cwd {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Child_ResourceUsageStatistics {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Child_Term {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Environ {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Environ_CreatePosixBlockOptions {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Environ_CreateWindowsBlockOptions {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Environ_GlobalBlock {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Environ_Map {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Environ_Map_EnvNameHashContext {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Environ_PosixBlock {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Environ_PosixBlock_View {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Environ_WindowsBlock {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Environ_WindowsBlock_View {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Init_Minimal {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_LockMemoryAllOptions {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_LockMemoryOptions {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_MemoryProtection {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Preopens {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_Preopens_Resource {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_ReplaceOptions_Exe {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_RunOptions {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_RunResult {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_SpawnOptions_StdIo {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigProcessDecl_UserInfo {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

choice ZigProcessChoice_Init {
    minimal
}

choice ZigProcessChoice_ReplaceOptions {
    exe
}

choice ZigProcessChoice_SpawnOptions {
    stdio
}

choice ZigProcessChoice_WindowsExtension {
    max_len
}

constant ZIGPROCESSDECL_ARGS_ITERATOR_POSIX_INITERROR = 0
constant ZIGPROCESSDECL_ARGS_ITERATOR_WASI_INITERROR = 0
constant ZIGPROCESSDECL_ARGS_ITERATOR_WINDOWS_INITERROR = 0
constant ZIGPROCESSDECL_ARGS_ITERATORGENERAL_INITERROR = 0
constant ZIGPROCESSDECL_ARGS_TOSLICEERROR = 0
constant ZIGPROCESSDECL_CHILD_ID = 0
constant ZIGPROCESSDECL_CHILD_WAITERROR = 0
constant ZIGPROCESSDECL_CURRENTPATHALLOCERROR = 0
constant ZIGPROCESSDECL_CURRENTPATHERROR = 0
constant ZIGPROCESSDECL_ENVIRON_BLOCK = 0
constant ZIGPROCESSDECL_ENVIRON_CONTAINSERROR = 0
constant ZIGPROCESSDECL_ENVIRON_CREATEMAPERROR = 0
constant ZIGPROCESSDECL_ENVIRON_GETALLOCERROR = 0
constant ZIGPROCESSDECL_ENVIRON_GLOBALBLOCK_EMPTY = 0
constant ZIGPROCESSDECL_ENVIRON_GLOBALBLOCK_GLOBAL = 0
constant ZIGPROCESSDECL_ENVIRON_MAP_SIZE = 0
constant ZIGPROCESSDECL_ENVIRON_POSIXBLOCK_EMPTY = 0
constant ZIGPROCESSDECL_ENVIRON_WINDOWSBLOCK_EMPTY = 0
constant ZIGPROCESSDECL_ENVIRON_EMPTY = 0
constant ZIGPROCESSDECL_EXECUTABLEPATHALLOCERROR = 0
constant ZIGPROCESSDECL_EXECUTABLEPATHBASEERROR = 0
constant ZIGPROCESSDECL_EXECUTABLEPATHERROR = 0
constant ZIGPROCESSDECL_LOCKMEMORYERROR = 0
constant ZIGPROCESSDECL_OPENEXECUTABLEERROR = 0
constant ZIGPROCESSDECL_PREOPENS_INITERROR = 0
constant ZIGPROCESSDECL_PREOPENS_MAP = 0
constant ZIGPROCESSDECL_PREOPENS_EMPTY = 0
constant ZIGPROCESSDECL_PROTECTMEMORYERROR = 0
constant ZIGPROCESSDECL_REPLACEERROR = 0
constant ZIGPROCESSDECL_RUNERROR = 0
constant ZIGPROCESSDECL_SETCURRENTDIRERROR = 0
constant ZIGPROCESSDECL_SETCURRENTPATHERROR = 0
constant ZIGPROCESSDECL_SPAWNERROR = 0
constant ZIGPROCESSDECL_TOTALSYSTEMMEMORYERROR = 0
constant ZIGPROCESSDECL_UNLOCKMEMORYERROR = 0
constant ZIGPROCESSDECL_WINDOWSEXTENSION_MAX_LEN = 3
constant ZIGPROCESSDECL_CAN_REPLACE = 0
constant ZIGPROCESSDECL_CAN_SPAWN = 0
