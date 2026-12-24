// X standard library compatibility layer: Zig 0.17 std.pdb declarations (module zigpdbdecl)
//
// Generated declaration surface: records, enum choices, aliases and
// constants extracted from the Zig 0.17.1 standard library.

module zigpdbdecl

record ZigPdbDecl_BinaryAnnotationOpcode {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_ColumnNumberEntry {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_DbiStreamHeader {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_DebugSubsectionHeader {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_DebugSubsectionKind {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_FileChecksumEntryHeader {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_InlineSiteSym {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_InlineSiteSym2 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_InlineeSourceLine {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_InlineeSourceLineEx {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_InlineeSourceLineSignature {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_IpiStreamHeader {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_IpiStreamVersion {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_LfFuncId {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_LfMFuncId {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_LfRecordKind {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_LfRecordPrefix {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_LineBlockFragmentHeader {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_LineFlags {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_LineFragmentHeader {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_ModInfo {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_ProcSym {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_ProcSymFlags {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_RecordPrefix {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_SectionContrSubstreamVersion {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_SectionContribEntry {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_SectionMapEntry {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_SectionMapHeader {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_StreamType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_StringTableHeader {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigPdbDecl_SymbolKind {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

choice ZigPdbChoice_LineNumberEntry {
    flags
}

choice ZigPdbChoice_SuperBlock {
    expect_magic
}

alias ZigPdbAlias_LineNumberEntry_Flags = integer

constant ZIGPDBDECL_SUPERBLOCK_EXPECT_MAGIC = 0
constant ZIGPDBDECL_TYPEINDEX = 0
