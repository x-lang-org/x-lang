// X standard library compatibility layer: Zig 0.17 compression/archive declarations (std.compress, std.tar, std.zip) (module zigcompressdecl)
//
// Generated declaration surface: records, enum choices, aliases and
// constants extracted from the Zig 0.17.1 standard library.

module zigcompressdecl

record ZigCompressDecl_flate {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_flate_Compress {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_flate_Compress_Dynamic {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_flate_Compress_Huffman {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_flate_Compress_Raw {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_flate_Container {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_flate_Container_Hasher {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_flate_Container_Metadata {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_flate_Decompress {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_flate_Decompress_Symbol {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_lzma {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_lzma_Decode {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_lzma_Decode_CircularBuffer {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_lzma_Decode_LenDecoder {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_lzma_Decode_Options {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_lzma_Decode_Params {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_lzma_Decode_Properties {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_lzma_Decode_Vec2d {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_lzma_Decompress {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_lzma_RangeDecoder {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_lzma2 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_lzma2_AccumBuffer {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_lzma2_Decode {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_xz {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_xz_Decompress {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_xz_Decompress_Check {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_Frame {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_Frame_Kind {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_Frame_Magic {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_Frame_Skippable_Header {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_Frame_Zstandard_Block_Header {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_Frame_Zstandard_Block_Type {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_Frame_Zstandard_Decode {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_Frame_Zstandard_Header {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_Frame_Zstandard_Header_Descriptor {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_LiteralsSection {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_LiteralsSection_BlockType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_LiteralsSection_Header {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_LiteralsSection_HuffmanTree {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_LiteralsSection_HuffmanTree_PrefixedSymbol {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_LiteralsSection_HuffmanTree_Result {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_LiteralsSection_StreamCount {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_LiteralsSection_Streams {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_Options {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_SequencesSection_Header {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_Table {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_Decompress_Table_Fse {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_literals_length_code_table {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_zstd_match_length_code_table {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_Diagnostics {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_Diagnostics_Error {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_FileKind {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_Iterator {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_Iterator_File {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_Iterator_Options {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_PaxIterator {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_PipeOptions {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_Writer {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_Writer_Header {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_Writer_Header_FileType {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_Writer_Options {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_CentralDirectoryFileHeader {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_CompressionMethod {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_Diagnostics_2 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_EndLocator64 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_EndRecord {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_EndRecord64 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_ExtraHeader {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_ExtractOptions {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_Iterator_2 {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_Iterator_Entry {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

record ZigCompressDecl_LocalFileHeader {
    value: integer,
    code: integer,
    handle: integer,
    ptr: integer,
    size: integer,
    message: string,
}

choice ZigCompressChoice_flate_Compress_Options {
    best,
    default,
    fastest,
    level_1,
    level_2,
    level_3,
    level_4,
    level_5,
    level_6,
    level_7,
    level_8,
    level_9
}

choice ZigCompressChoice_zstd_Decompress_Frame_Skippable {
    header,
    magic_max,
    magic_min
}

choice ZigCompressChoice_zstd_Decompress_Frame_Zstandard {
    block,
    decode,
    header,
    magic
}

choice ZigCompressChoice_zstd_Decompress_Frame_Zstandard_Block {
    header,
    type
}

choice ZigCompressChoice_zstd_Decompress_SequencesSection {
    header
}

choice ZigCompressChoice_zstd_default_accuracy_log {
    literal,
    match,
    offset
}

choice ZigCompressChoice_zstd_table_accuracy_log_max {
    literal,
    match,
    offset
}

choice ZigCompressChoice_zstd_table_size_max {
    literal,
    match,
    offset
}

choice ZigCompressChoice_zstd_table_symbol_count_max {
    literal,
    match,
    offset
}

choice ZigCompressChoice_ExtractOptions {
    modemode
}

alias ZigCompressAlias_lzma_Decode_UnpackedSize = integer

alias ZigCompressAlias_xz_Decompress_StreamFlags = integer

alias ZigCompressAlias_zstd_Decompress_SequencesSection_Header_Mode = integer

alias ZigCompressAlias_ExtractOptions_ModeMode = integer

constant ZIGCOMPRESSDECL_FLATE_COMPRESS_HUFFMAN_INIT = 0
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_INDEX = 16
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_OPTIONS_BEST = 9
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_OPTIONS_DEFAULT = 6
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_OPTIONS_FASTEST = 1
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_OPTIONS_LEVEL_1 = 1
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_OPTIONS_LEVEL_2 = 2
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_OPTIONS_LEVEL_3 = 3
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_OPTIONS_LEVEL_4 = 4
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_OPTIONS_LEVEL_5 = 5
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_OPTIONS_LEVEL_6 = 6
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_OPTIONS_LEVEL_7 = 7
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_OPTIONS_LEVEL_8 = 8
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_OPTIONS_LEVEL_9 = 9
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_EMPTY = 0
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_NULL_BIT = 32768
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_REBASE_MIN_PRESERVE = 32768
constant ZIGCOMPRESSDECL_FLATE_COMPRESS_REBASE_RESERVED_CAPACITY = 262
constant ZIGCOMPRESSDECL_FLATE_CONTAINER_ERROR = 0
constant ZIGCOMPRESSDECL_FLATE_CONTAINER_LIST = 0
constant ZIGCOMPRESSDECL_FLATE_DECOMPRESS_CODEGENDECODER = 7
constant ZIGCOMPRESSDECL_FLATE_DECOMPRESS_DISTANCEDECODER = 9
constant ZIGCOMPRESSDECL_FLATE_DECOMPRESS_ERROR = 0
constant ZIGCOMPRESSDECL_FLATE_DECOMPRESS_LITERALDECODER = 9
constant ZIGCOMPRESSDECL_FLATE_HISTORY_LEN = 32768
constant ZIGCOMPRESSDECL_FLATE_MAX_WINDOW_LEN = 65536
constant ZIGCOMPRESSDECL_LZMA_DECOMPRESS_ERROR = 0
constant ZIGCOMPRESSDECL_XZ_DECOMPRESS_ERROR = 0
constant ZIGCOMPRESSDECL_XZ_DECOMPRESS_INITERROR = 0
constant ZIGCOMPRESSDECL_ZSTD_DECOMPRESS_ERROR = 0
constant ZIGCOMPRESSDECL_ZSTD_DECOMPRESS_FRAME_SKIPPABLE_MAGIC_MAX = 407710303
constant ZIGCOMPRESSDECL_ZSTD_DECOMPRESS_FRAME_SKIPPABLE_MAGIC_MIN = 407710288
constant ZIGCOMPRESSDECL_ZSTD_DECOMPRESS_FRAME_ZSTANDARD_DECODE_PREPAREERROR = 0
constant ZIGCOMPRESSDECL_ZSTD_DECOMPRESS_FRAME_ZSTANDARD_HEADER_DECODEERROR = 0
constant ZIGCOMPRESSDECL_ZSTD_DECOMPRESS_FRAME_ZSTANDARD_MAGIC = 4247762216
constant ZIGCOMPRESSDECL_ZSTD_DECOMPRESS_LITERALSSECTION_DECODEERROR = 0
constant ZIGCOMPRESSDECL_ZSTD_DECOMPRESS_LITERALSSECTION_HUFFMANTREE_DECODEERROR = 0
constant ZIGCOMPRESSDECL_ZSTD_DECOMPRESS_SEQUENCESSECTION_HEADER_DECODEERROR = 0
constant ZIGCOMPRESSDECL_ZSTD_DECOMPRESS_TABLE_PREDEFINED_LITERAL = 0
constant ZIGCOMPRESSDECL_ZSTD_DECOMPRESS_TABLE_PREDEFINED_MATCH = 0
constant ZIGCOMPRESSDECL_ZSTD_DECOMPRESS_TABLE_PREDEFINED_OFFSET = 0
constant ZIGCOMPRESSDECL_ZSTD_BLOCK_SIZE_MAX = 131072
constant ZIGCOMPRESSDECL_ZSTD_DEFAULT_ACCURACY_LOG_LITERAL = 6
constant ZIGCOMPRESSDECL_ZSTD_DEFAULT_ACCURACY_LOG_MATCH = 6
constant ZIGCOMPRESSDECL_ZSTD_DEFAULT_ACCURACY_LOG_OFFSET = 5
constant ZIGCOMPRESSDECL_ZSTD_DEFAULT_WINDOW_LEN = 8388608
constant ZIGCOMPRESSDECL_ZSTD_LITERALS_LENGTH_DEFAULT_DISTRIBUTION = 0
constant ZIGCOMPRESSDECL_ZSTD_MATCH_LENGTHS_DEFAULT_DISTRIBUTION = 0
constant ZIGCOMPRESSDECL_ZSTD_OFFSET_CODES_DEFAULT_DISTRIBUTION = 0
constant ZIGCOMPRESSDECL_ZSTD_START_REPEATED_OFFSET_1 = 1
constant ZIGCOMPRESSDECL_ZSTD_START_REPEATED_OFFSET_2 = 4
constant ZIGCOMPRESSDECL_ZSTD_START_REPEATED_OFFSET_3 = 8
constant ZIGCOMPRESSDECL_ZSTD_TABLE_ACCURACY_LOG_MAX_LITERAL = 9
constant ZIGCOMPRESSDECL_ZSTD_TABLE_ACCURACY_LOG_MAX_MATCH = 9
constant ZIGCOMPRESSDECL_ZSTD_TABLE_ACCURACY_LOG_MAX_OFFSET = 8
constant ZIGCOMPRESSDECL_ZSTD_TABLE_SIZE_MAX_LITERAL = 512
constant ZIGCOMPRESSDECL_ZSTD_TABLE_SIZE_MAX_MATCH = 512
constant ZIGCOMPRESSDECL_ZSTD_TABLE_SIZE_MAX_OFFSET = 256
constant ZIGCOMPRESSDECL_ZSTD_TABLE_SYMBOL_COUNT_MAX_LITERAL = 36
constant ZIGCOMPRESSDECL_ZSTD_TABLE_SYMBOL_COUNT_MAX_MATCH = 53
constant ZIGCOMPRESSDECL_ZSTD_TABLE_SYMBOL_COUNT_MAX_OFFSET = 32
constant ZIGCOMPRESSDECL_WRITER_WRITEFILEERROR = 0
constant ZIGCOMPRESSDECL_WRITER_WRITEFILESTREAMERROR = 0
constant ZIGCOMPRESSDECL_PIPETOFILESYSTEM = 0
constant ZIGCOMPRESSDECL_ENDRECORD_FINDBUFFERERROR = 0
constant ZIGCOMPRESSDECL_ENDRECORD_FINDFILEERROR = 0
constant ZIGCOMPRESSDECL_CENTRAL_FILE_HEADER_SIG = 0
constant ZIGCOMPRESSDECL_END_LOCATOR64_SIG = 0
constant ZIGCOMPRESSDECL_END_RECORD64_SIG = 0
constant ZIGCOMPRESSDECL_END_RECORD_SIG = 0
constant ZIGCOMPRESSDECL_LOCAL_FILE_HEADER_SIG = 0
