// X standard library: std.Io declaration records (module zigiodecl)
//
// Record declarations for std.Io option/error/result/handle types whose full
// async runtime representation is not provided by the pure-X Io backend.
// Error types carry a message; value types carry a value and numeric code.

module zigiodecl

record ZigIoDecl_AnyFuture {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Batch {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Batch_AwaitConcurrentError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Batch_Completion {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_CancelProtection {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Cancelable {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Clock {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Clock_ResolutionError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_ConcurrentError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Condition {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_AccessError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_AccessOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_CopyFileError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_CopyFileOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_CreateDirError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_CreateDirPathError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_CreateDirPathOpenError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_CreateDirPathOpenOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_CreateFileAtomicError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_CreatePathStatus {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_DeleteDirError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_DeleteFileError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_DeleteTreeError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_Handle {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_HardLinkError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_Iterator {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_Iterator_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_OpenError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_OpenFileOptions_Mode {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_OpenOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_PathNameError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_Permissions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_PrevStatus {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_ReadFileAllocError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_ReadFileError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_ReadLinkError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_Reader {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_Reader_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_Reader_State {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_RealPathError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_RealPathFileAllocError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_RealPathFileError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_RenameError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_RenamePreserveError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_SelectiveWalker {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_SelectiveWalker_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_SetFileOwnerError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_SetFileOwnerOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_SetFilePermissionsError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_SetFilePermissionsOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_SetOwnerError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_SetPermissionsError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_SetTimestampsError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_StatError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_StatFileError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_SymLinkError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_SymLinkFlags {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_UpdateFileError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_Walker {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_Walker_Entry {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dir_WriteFileError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dispatch {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Dispatch_InitOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Event {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Evented {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Atomic {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Atomic_InitError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Atomic_LinkError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Atomic_ReplaceError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_BlockSize {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_DowngradeLockError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_EnableAnsiEscapeCodesError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Flags {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Gid {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Handle {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_HardLinkError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_HardLinkOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_INode {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_LengthError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Lock {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_LockError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_MemoryMap {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_MemoryMap_CreateError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_MemoryMap_CreateOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_MemoryMap_Section {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_MemoryMap_SetLengthError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_MultiReader_Buffer {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_MultiReader_Context {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_MultiReader_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_MultiReader_FillError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_MultiReader_Streams {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_MultiReader_UnendingError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_NLink {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_OpenError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_ReadPositionalError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_ReadStreamingError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Reader_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Reader_Mode {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Reader_SeekError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Reader_SizeError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_RealPathError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_SeekError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_SetLengthError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_SetOwnerError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_SetPermissionsError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_SetTimestamp {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_SetTimestampsError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_SetTimestampsOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_StatError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_SyncError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Uid {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_WriteFilePositionalError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_WritePositionalError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Writer_EndError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Writer_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Writer_Mode {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Writer_SeekError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_File_Writer_WriteFileError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Future {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Group {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_InheritParentHandleError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Kqueue {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Kqueue_CreateFileDescriptorError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Kqueue_InitError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Kqueue_InitOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Kqueue_KEventError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Limit {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_LockedStderr {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Mutex_State {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_OperateTimeoutError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_DeviceIoControl {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_DeviceIoControl_Result {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_FileReadStreaming {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_FileReadStreaming_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_FileReadStreaming_Result {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_FileReadStreaming_UnendingError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_FileWriteStreaming {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_FileWriteStreaming_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_FileWriteStreaming_Result {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_List {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_List_DoubleNode {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_List_SingleNode {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_NetRead {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_NetRead_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_NetRead_Result {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_NetReceive {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_NetReceive_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_NetReceive_Result {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_NetSend {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_NetSend_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_NetSend_Result {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_NetWrite {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_NetWrite_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_NetWrite_Result {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_OptionalIndex {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_Result {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_Storage {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_Storage_Completion {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_Storage_Pending {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_Storage_Pending_Userdata {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_Storage_Submission {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Operation_Tag {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Queue {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_QueueClosedError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_RandomSecureError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_AppendExactError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_DelimiterError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_DiscardDelimiterLimitError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_Hashed {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_Limited {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_LimitedAllocError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_ReadAllocError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_RebaseError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_ShortError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_StreamDelimiterLimitError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_StreamError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_StreamRemainingError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_TakeEnumError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_TakeLeb128Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_UnlimitedAllocError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Reader_VTable {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Select {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Select_Field {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Select_Union {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Semaphore {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Terminal {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Terminal_Color {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Terminal_Mode {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Terminal_Mode_WindowsApi {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Terminal_SetColorError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_Argv0 {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_ChdirError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_CreatePipeOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_CreatePipeOptions_End {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_Csprng {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_DupError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_Environ {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_Environ_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_Environ_Exist {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_Environ_String {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_FchdirError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_Filter {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_GetFinalPathNameByHandle {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_GetFinalPathNameByHandleError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_GetFinalPathNameByHandleFormat {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_InitOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_NullFile {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_Pid {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_PipeError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_PipeFile {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_PosixAddress {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_QueryObjectName {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_QueryObjectNameError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_RandomFile {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_UseCopyFileRange {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_UseFchmodat2 {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_UseFcopyfile {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_UseSendfile {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_WindowsPathSpace {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Threaded_Wtf8ToPrefixedFileWError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Timeout_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_TypeErasedQueue {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_UnexpectedError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Uring {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Uring_DupError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Uring_InitOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Uring_PipeError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_VTable {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Writer {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Writer_ByteSizeUnits {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Writer_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Writer_FileAllError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Writer_FileError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Writer_FileReadingError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Writer_Hashed {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Writer_Hashing {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_Writer_VTable {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_fiber {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_fiber_Context {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_fiber_Switch {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_futexWait {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_futexWaitTimeout {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_futexWaitUncancelable {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_futexWake {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_lockStderr {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_HostName_ConnectError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_HostName_DnsRecord {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_HostName_DnsResponse {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_HostName_DnsResponse_Answer {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_HostName_DnsResponse_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_HostName_ExpandError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_HostName_FromUriError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_HostName_LookupError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_HostName_LookupOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_HostName_LookupResult {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_HostName_ResolvConf {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_HostName_ValidateError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_IncomingMessage {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_IncomingMessage_Flags {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Interface_NameError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Interface_Name_ResolveError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Ip4Address_ParseError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Ip6Address_FormatError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Ip6Address_ParseError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Ip6Address_Policy {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Ip6Address_ResolveError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Ip6Address_Unresolved {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Ip6Address_Unresolved_Parsed {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_IpAddress_BindError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_IpAddress_BindOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_IpAddress_ConnectError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_IpAddress_ConnectOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_IpAddress_Family {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_IpAddress_ListenError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_IpAddress_ListenOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_IpAddress_ParseLiteralError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_OutgoingMessage {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Protocol {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_ReceiveFlags {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_SendFlags {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Server {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Server_AcceptError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Server_AcceptOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_ShutdownError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_ShutdownHow {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Socket {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Socket_CreatePairError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Socket_CreatePairOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Socket_Handle {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Socket_Mode {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Socket_ReceiveError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Socket_ReceiveTimeoutError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Socket_SendError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Socket_SendTimeoutError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Stream_ReadResult {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Stream_Reader {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Stream_Reader_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Stream_Writer {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Stream_Writer_Error {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_Stream_Writer_WriteFileError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_UnixAddress_ConnectError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_UnixAddress_InitError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_UnixAddress_ListenError {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_UnixAddress_ListenOptions {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_cmsg_Iterator {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_net_cmsg_Iterator_Message {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_operateTimeout {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_recancel {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_swapCancelProtection {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_tryLockStderr {
    value: string,
    code: integer,
    message: string,
}
record ZigIoDecl_unlockStderr {
    value: string,
    code: integer,
    message: string,
}
